package ai;

import ai.MoveSearch.SearchMove;

class PlanEvaluation {
	public final text:String;
	public final value:Float;

	public function new( text:String, value:Float ) {
		this.text = text;
		this.value = value;
	}
}

class AttackChoice {
	public final triangle:Int;
	public final target:Int;
	public final text:String;

	public function new( triangle:Int, target:Int, text:String ) {
		this.triangle = triangle;
		this.target = target;
		this.text = text;
	}
}

class SpawnChoice {
	public final triangle:Int;
	public final corner:Int;
	public final text:String;

	public function new( triangle:Int, corner:Int, text:String ) {
		this.triangle = triangle;
		this.corner = corner;
		this.text = text;
	}
}

class TargetChoice {
	public final text:String;
	public final ai:Ai;

	public function new( text:String, ai:Ai ) {
		this.text = text;
		this.ai = ai;
	}
}

/**
 * Greedy plan plus simulator-guided variants. Complete turn plans (attacks, moves
 * and spawn-count prefixes) are compared with a coverage-aware, opponent-modelled
 * rollout, so the planner can trade immediate triangles for future coverage.
 */
class HybridAi {

	static inline final WINDOW_UNITS = 45;
	static inline final PLAN_MARGIN = 25.0;
	static inline final IMPROVE_MARGIN = 40.0;
	static inline final PLAN_ROLLOUT = #if plan_rollout true #else false #end;
	static inline final TARGET_COMPARE = #if target_compare true #else false #end;
	static inline final TARGET_MARGIN = 150.0;
	static inline final TARGET_CANDIDATES = 3;

	var greedy:Ai = new Ai();
	final judge:Ai = new Ai();

	public function new() {}

	public function process( board:Board, scores:Array<Int> ):String {
		var baseline = greedy.process( board, scores );
		if( TimeBudget.expired()) return baseline;

		final sim = Sim.fromBoard( board );
		if( sim.countUnits( 0 ) > WINDOW_UNITS ) return baseline;

		if( TARGET_COMPARE ) {
			final targetChoice = chooseTargetPlan( board, scores, baseline );
			if( targetChoice.text != baseline ) {
				baseline = targetChoice.text;
				greedy = targetChoice.ai;
			}
		}

		final moves:Array<SearchMove> = [];
		final others:Array<String> = [];
		for( task in baseline.split( ";" )) {
			final s = StringTools.trim( task );
			if( s.length == 0 ) continue;
			final parts = s.split( " " );
			if( parts[0] == "MOVE" && parts.length >= 4 ) {
				moves.push( new SearchMove( Std.parseInt( parts[1] ), Std.parseInt( parts[2] ), Std.parseInt( parts[3] )));
			} else {
				others.push( s );
			}
		}

		final baselineSim = sim.clone();
		for( move in moves ) baselineSim.applyMove( 0, move.from, move.next, move.amount );
		final searcher = new MoveSearch( baselineSim, moves );

		final improved = searcher.optimize();
		final improvedTasks:Array<String> = [for( move in improved ) move.toString()];
		for( other in others ) improvedTasks.push( other );
		final improvedText = improvedTasks.join( ";" );

		// keep the proven movement choice, then spend the coverage-aware rollout
		// on the whole-turn spawn-count decision
		if( !PLAN_ROLLOUT ) {
			final baselineValue = searcher.evaluate( baselineSim );
			final improvedSim = sim.clone();
			for( move in improved ) improvedSim.applyMove( 0, move.from, move.next, move.amount );
			final improvedValue = searcher.evaluate( improvedSim );
			if( improvedValue <= baselineValue + IMPROVE_MARGIN ) return baseline;
			final out:Array<String> = [for( move in improved ) move.toString()];
			for( other in others ) out.push( other );
			return out.join( ";" );
		}

		var chosen = baseline;
		final baselineValue = searcher.evaluate( baselineSim );
		final improvedSim = sim.clone();
		for( move in improved ) improvedSim.applyMove( 0, move.from, move.next, move.amount );
		final improvedValue = searcher.evaluate( improvedSim );
		if( improvedText != baseline && improvedValue > baselineValue + IMPROVE_MARGIN ) chosen = improvedText;

		var bestText = chosen;
		var bestValue = -1e18;
		if( !TimeBudget.expired()) {
			final evaluation = evaluatePlan( board, chosen );
			bestValue = evaluation.value;
			bestText = evaluation.text;
		}

		#if botdebug
		CodinGame.printErr( 'hybrid: plan value $bestValue' );
		#end
		return bestText;
	}

	/** top capture targets by owned corners and distance */
	function candidateTargets( board:Board, count:Int ):Array<Int> {
		final scores:Map<Int,Float> = [];
		for( triangle in board.triangles ) {
			if( triangle.owner == 0 || !triangle.meCanCapture ) continue;
			var ownedCorners = 0;
			var nearest = 999;
			for( corner in triangle.corners()) {
				if( board.ownerOf( corner ) == 0 ) ownedCorners++;
				for( node in board.nodes ) {
					if( node.my <= 0 ) continue;
					final d = board.dist[node.id][corner.id];
					if( d > 0 && d < nearest ) nearest = d;
				}
			}
			var value = ownedCorners * 50.0 - nearest * 3.0;
			if( triangle.owner == 1 ) value += 10.0;
			scores.set( triangle.id, value );
		}
		final ids:Array<Int> = [];
		for( t in 0...board.triangles.length ) if( scores.exists( t )) ids.push( t );
		ids.sort(( a, b ) -> scores[a] > scores[b] ? -1 : 1 );
		if( ids.length > count ) return ids.slice( 0, count );
		return ids;
	}

	/** plan for one forced target, evaluated as a whole turn with the coverage rollout */
	function chooseTargetPlan( board:Board, scores:Array<Int>, baseline:String ):TargetChoice {
		if( baseline.indexOf( "ATTACK" ) >= 0 ) return new TargetChoice( baseline, null );
		if( TimeBudget.expired()) return new TargetChoice( baseline, null );
		var bestText = baseline;
		var bestValue = scoreFullPlan( board, baseline );
		var bestAi:Ai = null;

		for( target in candidateTargets( board, TARGET_CANDIDATES )) {
			if( TimeBudget.expired()) break;
			final scratch = new Ai();
			scratch.useAttacks = false;
			scratch.forcedTargetId = target;
			final plan = scratch.process( board, scores );
			if( plan == "WAIT" || plan == baseline ) continue;
			final value = scoreFullPlan( board, plan );
			if( value > bestValue + TARGET_MARGIN ) {
				bestValue = value;
				bestText = plan;
				bestAi = scratch;
				#if botdebug
				CodinGame.printErr( 'target variant $target chosen: $value' );
				#end
			}
		}
		return new TargetChoice( bestText, bestAi );
	}

	function scoreFullPlan( board:Board, command:String ):Float {
		final attacks:Array<AttackChoice> = [];
		final moves:Array<SearchMove> = [];
		final spawns:Array<SpawnChoice> = [];
		for( task in command.split( ";" )) {
			final s = StringTools.trim( task );
			if( s.length == 0 ) continue;
			final parts = s.split( " " );
			if( parts[0] == "MOVE" && parts.length >= 4 ) {
				moves.push( new SearchMove( Std.parseInt( parts[1] ), Std.parseInt( parts[2] ), Std.parseInt( parts[3] )));
			} else if( parts[0] == "ATTACK" && parts.length >= 5 ) {
				final triangle = findTriangle( board, Std.parseInt( parts[1] ), Std.parseInt( parts[2] ), Std.parseInt( parts[3] ));
				if( triangle >= 0 ) attacks.push( new AttackChoice( triangle, Std.parseInt( parts[4] ), s ));
			} else if( parts[0] == "SPAWN" && parts.length >= 4 ) {
				final triangle = findTriangle( board, Std.parseInt( parts[1] ), Std.parseInt( parts[2] ), Std.parseInt( parts[3] ));
				if( triangle >= 0 ) spawns.push( new SpawnChoice( triangle, Std.parseInt( parts[1] ), s ));
			}
		}
		final sim = simulatePlan( board, attacks, moves, spawns, spawns.length );
		return sim == null ? -1e18 : judge.evaluateWithRollout( sim, true );
	}

	/** evaluate a complete plan, trying every prefix of its spawn list */
	function evaluatePlan( board:Board, command:String ):PlanEvaluation {
		final attacks:Array<AttackChoice> = [];
		final moves:Array<SearchMove> = [];
		final spawns:Array<SpawnChoice> = [];

		for( task in command.split( ";" )) {
			final s = StringTools.trim( task );
			if( s.length == 0 ) continue;
			final parts = s.split( " " );
			if( parts[0] == "MOVE" && parts.length >= 4 ) {
				moves.push( new SearchMove( Std.parseInt( parts[1] ), Std.parseInt( parts[2] ), Std.parseInt( parts[3] )));
			} else if( parts[0] == "ATTACK" && parts.length >= 5 ) {
				final triangle = findTriangle( board, Std.parseInt( parts[1] ), Std.parseInt( parts[2] ), Std.parseInt( parts[3] ));
				if( triangle >= 0 ) attacks.push( new AttackChoice( triangle, Std.parseInt( parts[4] ), s ));
			} else if( parts[0] == "SPAWN" && parts.length >= 4 ) {
				final triangle = findTriangle( board, Std.parseInt( parts[1] ), Std.parseInt( parts[2] ), Std.parseInt( parts[3] ));
				if( triangle >= 0 ) spawns.push( new SpawnChoice( triangle, Std.parseInt( parts[1] ), s ));
			}
		}

		if( spawns.length == 0 ) {
			final sim = simulatePlan( board, attacks, moves, spawns, 0 );
			return new PlanEvaluation( command, sim == null ? -1e18 : judge.evaluateWithRollout( sim, true ));
		}

		final full = simulatePlan( board, attacks, moves, spawns, spawns.length );
		var bestValue = full == null ? -1e18 : judge.evaluateWithRollout( full, true );
		var bestCount = spawns.length;

		for( k in 0...spawns.length ) {
			if( TimeBudget.expired()) break;
			final sim = simulatePlan( board, attacks, moves, spawns, k );
			if( sim == null ) continue;
			final value = judge.evaluateWithRollout( sim, true );
			if( value > bestValue + PLAN_MARGIN ) {
				bestValue = value;
				bestCount = k;
			}
		}

		if( bestCount == spawns.length ) return new PlanEvaluation( command, bestValue );
		final out:Array<String> = [];
		for( attack in attacks ) out.push( attack.text );
		for( move in moves ) out.push( move.toString());
		for( i in 0...bestCount ) out.push( spawns[i].text );
		#if botdebug
		CodinGame.printErr( 'plan: spawn prefix $bestCount/${spawns.length} value $bestValue' );
		#end
		return new PlanEvaluation( out.join( ";" ), bestValue );
	}

	function simulatePlan( board:Board, attacks:Array<AttackChoice>, moves:Array<SearchMove>, spawns:Array<SpawnChoice>, spawnCount:Int ):Sim {
		final sim = Sim.fromBoard( board );
		for( attack in attacks ) {
			if( !sim.applyAttack( 0, attack.triangle, attack.target )) continue;
			sim.resolve();
			sim.resetRemaining();
		}
		for( move in moves ) sim.applyMove( 0, move.from, move.next, move.amount );
		for( i in 0...spawnCount ) {
			final spawn = spawns[i];
			sim.applySpawn( 0, spawn.triangle, spawn.corner, true );
		}
		sim.resolve();
		sim.resetRemaining();
		return sim;
	}

	static function findTriangle( board:Board, a:Int, b:Int, c:Int ):Int {
		for( i in 0...board.triangles.length ) {
			final t = board.triangles[i];
			final ids = [t.a.id, t.b.id, t.c.id];
			if( ids.indexOf( a ) >= 0 && ids.indexOf( b ) >= 0 && ids.indexOf( c ) >= 0 ) return i;
		}
		return -1;
	}
}
