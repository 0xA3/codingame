package ai;

import CodinGame.printErr;
import ai.model.Node;
import ai.model.Triangle;

class Demand {

	public final node:Int;
	public var amount:Int;

	public function new( node:Int, amount:Int ) {
		this.node = node;
		this.amount = amount;
	}

	public function toString() return '${node}+$amount';
}

class MyUnit {

	public var node:Int;
	public var target:Int = -1;
	public var triangle:Int = -1;
	public var wait:Int = 0;

	public function new( node:Int ) {
		this.node = node;
	}

	public function toString() return 'u$node->$target(t$triangle)';
}

class Assigned {

	public final unit:MyUnit;
	public final node:Int;

	public function new( unit:MyUnit, node:Int ) {
		this.unit = unit;
		this.node = node;
	}
}

class MatchResult {

	public final pairs:Array<Assigned>;
	public final turns:Int;
	public final unmet:Int;

	public function new( pairs:Array<Assigned>, turns:Int, unmet:Int ) {
		this.pairs = pairs;
		this.turns = turns;
		this.unmet = unmet;
	}
}

class Ai {

	/** attacks are implemented but disabled: they cost far more than they gain for this bot */
	static inline final USE_ATTACK = true;
	static inline final MAX_SPAWNS = 4;
	static inline final EXTRA_TARGETS = 1;
	static inline final EXTRA_MIN_UNITS = 8;
	static inline final RETREAT = true;
	static inline final COVERAGE = false;
	static inline final TARGET_EVAL = #if target_eval true #else false #end;
	static inline final TARGET_EVAL_MARGIN = 200.0;
	static inline final OPPONENT_MODEL = #if opponent_model true #else false #end;
	static inline final OPPONENT_COVERAGE = #if opponent_coverage true #else false #end;
	static inline final ATTACK_MARGIN = 100.0;
	static inline final MAX_ATTACKS = 3;
	static inline final ATTACK_W_TRI = 350.0;
	static inline final ATTACK_W_UNIT = 600.0;
	static inline final ATTACK_W_NODE = 40.0;
	static inline final POST_ATTACK_DEPTH = 2;
	static inline final ROLLOUT_COVERAGE = #if coverage_rollout true #else false #end;
	static inline final ROLLOUT_CANDIDATES = 4;
	static inline final ROLLOUT_DISCOUNT = 0.7;
	static inline final SPREAD_LEFTOVERS = false;

	var units:Array<MyUnit> = [];
	var turn = 0;
	public var useAttacks = USE_ATTACK;
	public var forcedTargetId = -1;
	var rolloutCoverageEnabled = false;
	final blockedTriangles:Map<Int,Int> = [];

	public function new() {}

	public function process( board:Board, scores:Array<Int> ):String {
		turn++;
		reconcile( board );
		dropInvalidTargets( board );

		final commands:Array<String> = [];
		if( useAttacks ) {
			final attacks = findAttacks( board );
			for( attack in attacks ) commands.push( attack );
			if( attacks.length > 0 ) {
				reconcile( board );
				dropInvalidTargets( board );
			}
		}

		releaseStalledUnits( board );
		assignTargets( board );
		if( RETREAT ) retreatUnits( board );

		final counts:Map<String,Int> = [];
		final order:Array<String> = [];

		// simulate the planned moves before placing spawns
		final sim = Sim.fromBoard( board );
		for( unit in units ) {
			if( unit.target < 0 || unit.target == unit.node ) continue;
			final next = board.nextStep( board.nodes[unit.node], board.nodes[unit.target] );
			if( next == null ) continue;
			final key = '${unit.node}_${next.id}';
			if( !counts.exists( key )) {
				counts.set( key, 0 );
				order.push( key );
			}
			counts[key]++;
			unit.node = next.id;
			sim.applyMove( 0, Std.parseInt( key.split( "_" )[0] ), next.id, 1 );
		}
		for( key in order ) {
			final parts = key.split( "_" );
			commands.push( 'MOVE ${parts[0]} ${parts[1]} ${counts[key]}' );
		}

		final spawns = findSpawns( sim );
		for( spawn in spawns ) commands.push( spawn );

		#if botdebug
		printErr( 'units ${units.join( " " )}  spawns $spawns  tri ${countTriangles( board, 0 )}:${countTriangles( board, 1 )}' );
		final mine = [for( n in board.nodes ) if( n.my > 0 ) '${n.id}:${n.my}/${n.opp}'];
		printErr( 'mine ' + mine.join( " " ));
		final opp = [for( n in board.nodes ) if( n.opp > 0 ) '${n.id}:${n.my}/${n.opp}'];
		printErr( 'opp ' + opp.join( " " ));
		final tris = [for( triangle in board.triangles ) '${triangle.a.id},${triangle.b.id},${triangle.c.id}:${triangle.owner}:${triangle.meCanCapture ? 1 : 0}'];
		printErr( 'tris ' + tris.join( " " ));
		#end

		if( commands.length == 0 ) return "WAIT";
		return commands.join( ";" );
	}

	/** match the tracked units with the units actually on the board */
	function reconcile( board:Board ) {
		final expected:Map<Int,Int> = [];
		for( unit in units ) expected.set( unit.node, ( expected.exists( unit.node ) ? expected[unit.node] : 0 ) + 1 );

		final actual:Map<Int,Int> = [];
		for( node in board.nodes ) if( node.my > 0 ) actual.set( node.id, node.my );

		final kept:Array<MyUnit> = [];
		for( nodeId => count in expected ) {
			final real = actual.exists( nodeId ) ? actual[nodeId] : 0;
			var index = 0;
			for( unit in units ) {
				if( unit.node != nodeId ) continue;
				if( index < real ) kept.push( unit );
				index++;
			}
		}
		units = kept;

		final now:Map<Int,Int> = [];
		for( unit in units ) now.set( unit.node, ( now.exists( unit.node ) ? now[unit.node] : 0 ) + 1 );
		for( node in board.nodes ) {
			final have = now.exists( node.id ) ? now[node.id] : 0;
			for( i in have...node.my ) units.push( new MyUnit( node.id ));
		}
	}

	/** pull units out of houses that are about to be wiped by a surround */
	function retreatUnits( board:Board ) {
		for( unit in units ) {
			final here = board.nodes[unit.node];
			if( !isDeathTrap( board, here )) continue;
			var best:Node = null;
			var bestScore = -1e9;
			for( neighbor in here.neighbors ) {
				if( isDeathTrap( board, neighbor )) continue;
				final score = neighbor.my * 5.0 - neighbor.opp * 4.0;
				if( score > bestScore ) {
					bestScore = score;
					best = neighbor;
				}
			}
			if( best != null ) {
				unit.target = best.id;
				unit.triangle = -1;
			}
		}
	}

	/** units that reached their house but the triangle never completed must be freed */
	function releaseStalledUnits( board:Board ) {
		for( unit in units ) {
			if( unit.target < 0 ) {
				unit.wait = 0;
				continue;
			}
			if( unit.target != unit.node ) {
				unit.wait = 0;
				continue;
			}
			unit.wait++;
			if( unit.wait < 1 ) continue;
			if( unit.triangle >= 0 ) {
				final t = board.triangles[unit.triangle];
				if( t.owner == 0 ) continue;
				blockedTriangles.set( unit.triangle, turn + 2 );
			}
			unit.target = -1;
			unit.triangle = -1;
			unit.wait = 0;
		}
	}

	function isBlocked( triangleId:Int ):Bool {
		if( !blockedTriangles.exists( triangleId )) return false;
		if( blockedTriangles[triangleId] < turn ) {
			blockedTriangles.remove( triangleId );
			return false;
		}
		return true;
	}

	function dropInvalidTargets( board:Board ) {
		for( unit in units ) {
			if( unit.triangle < 0 ) continue;
			final t = board.triangles[unit.triangle];
			if( t.owner == 0 || !t.meCanCapture ) {
				unit.target = -1;
				unit.triangle = -1;
			}
		}
	}

	function isGarrisonNode( board:Board, node:Node ):Bool {
		for( triangle in board.triangles ) {
			if( triangle.owner != 0 ) continue;
			if( triangle.hasNode( node )) return true;
		}
		return false;
	}

	/** spend surplus units (from stacks that keep at least one) to occupy neighbouring corners */
	
	function rankedEvalTargets( board:Board, count:Int ):Array<Int> {
		final scores:Map<Int,Float> = [];
		for( triangle in board.triangles ) {
			if( triangle.owner == 0 || !triangle.meCanCapture || isBlocked( triangle.id )) continue;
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

	/** compare target alternatives with the live unit state and the coverage rollout */
	function chooseLiveTarget( board:Board, idle:Array<MyUnit> ):Int {
		if( TimeBudget.expired() || idle.length == 0 ) return -1;
		var best = -1;
		var bestValue = -1e18;

		for( t in rankedEvalTargets( board, 3 )) {
			if( TimeBudget.expired()) break;
			final triangle = board.triangles[t];
			final demands = demandsFor( board, triangle );
			if( demands == null ) continue;

			final clonedIdle:Array<MyUnit> = [];
			for( unit in idle ) clonedIdle.push( new MyUnit( unit.node ));
			final match = matchUnits( board, clonedIdle, demands, triangle );
			if( match.pairs.length == 0 ) continue;
			for( pair in match.pairs ) {
				pair.unit.target = pair.node;
				pair.unit.triangle = t;
			}

			final sim = Sim.fromBoard( board );
			for( unit in clonedIdle ) {
				if( unit.target < 0 || unit.target == unit.node ) continue;
				final next = board.nextStep( board.nodes[unit.node], board.nodes[unit.target] );
				if( next != null ) sim.applyMove( 0, unit.node, next.id, 1 );
			}
			sim.resolve();
			sim.resetRemaining();

			rolloutCoverageEnabled = true;
			final value = attackValue( sim ) + rolloutValue( sim, POST_ATTACK_DEPTH );
			rolloutCoverageEnabled = false;
			if( best < 0 || value > bestValue + TARGET_EVAL_MARGIN ) {
				bestValue = value;
				best = t;
			}
		}
		return best;
	}

	function assignTargets( board:Board ) {
		var idle = [for( unit in units ) if( unit.target == -1 && !isGarrisonNode( board, board.nodes[unit.node] )) unit];
		if( idle.length == 0 ) return;
		if( TARGET_EVAL ) {
			final liveTarget = chooseLiveTarget( board, idle );
			if( liveTarget >= 0 ) forcedTargetId = liveTarget;
		}

		var bestScore = 1e9;
		var bestPairs:Array<Assigned> = null;
		var bestTriangle = -1;
		var bestCompletable = false;

		for( triangle in board.triangles ) {
			if( triangle.owner == 0 ) continue;
			if( !triangle.meCanCapture ) continue;
			if( isBlocked( triangle.id )) continue;
			final demands = demandsFor( board, triangle );
			if( demands == null || demands.length == 0 ) continue;
			final match = matchUnits( board, idle, demands, triangle );
			if( match.pairs.length == 0 ) continue;

			var ownedCorners = 0;
			for( corner in triangle.corners()) if( board.ownerOf( corner ) == 0 ) ownedCorners++;

			var score = -34.0 * ownedCorners + match.turns * 12.0 + match.unmet * 9.0;
			if( triangle.owner == 1 ) score -= 15;

			final completable = match.unmet == 0;
			if( completable && !bestCompletable ) {
				bestCompletable = true;
				bestScore = score;
				bestPairs = match.pairs;
				bestTriangle = triangle.id;
			} else if( completable == bestCompletable && score < bestScore ) {
				bestScore = score;
				bestPairs = match.pairs;
				bestTriangle = triangle.id;
			}
		}

		if( forcedTargetId >= 0 ) {
			final forced = board.triangles[forcedTargetId];
			if( forced.owner != 0 && forced.meCanCapture && !isBlocked( forced.id )) {
				final demands = demandsFor( board, forced );
				if( demands != null ) {
					final match = matchUnits( board, idle, demands, forced );
					if( match.pairs.length > 0 ) {
						bestPairs = match.pairs;
						bestTriangle = forced.id;
					}
				}
			}
		}

		if( bestTriangle < 0 ) return;
		for( pair in bestPairs ) {
			pair.unit.target = pair.node;
			pair.unit.triangle = bestTriangle;
		}

		// with a large army, push the units that are not needed at the main target
		// towards the next completable triangles as well
		if( EXTRA_TARGETS > 0 && board.myTotalUnits() >= EXTRA_MIN_UNITS ) {
			final used = new Map<MyUnit,Bool>();
			for( pair in bestPairs ) used.set( pair.unit, true );
			var remaining = [for( unit in idle ) if( !used.exists( unit )) unit];
			for( round in 0...EXTRA_TARGETS ) {
				if( remaining.length == 0 ) break;
				var bestScore2 = 1e9;
				var bestPairs2:Array<Assigned> = null;
				var bestT2 = -1;
				for( triangle in board.triangles ) {
					if( triangle.owner == 0 || !triangle.meCanCapture || triangle.id == bestTriangle ) continue;
					if( isBlocked( triangle.id )) continue;
					final demands = demandsFor( board, triangle );
					if( demands == null || demands.length == 0 ) continue;
					final match = matchUnits( board, remaining, demands, triangle );
					if( match.pairs.length == 0 || match.unmet > 0 ) continue;
					var ownedCorners = 0;
					for( corner in triangle.corners()) if( board.ownerOf( corner ) == 0 ) ownedCorners++;
					var score = -40.0 * ownedCorners + match.turns * 12.0;
					if( triangle.owner == 1 ) score -= 15;
					if( score < bestScore2 ) {
						bestScore2 = score;
						bestPairs2 = match.pairs;
						bestT2 = triangle.id;
					}
				}
				if( bestT2 < 0 ) break;
				for( pair in bestPairs2 ) {
					pair.unit.target = pair.node;
					pair.unit.triangle = bestT2;
					used.set( pair.unit, true );
				}
				#if botdebug
				printErr( 'extra target $bestT2 pairs ${[for( p in bestPairs2 ) '${p.unit.node}->${p.node}'].join( "," )}' );
				#end
				remaining = [for( unit in remaining ) if( !used.exists( unit )) unit];
			}
		}

		if( COVERAGE && board.myTotalUnits() >= 12 ) {
			// units that are not needed by the focused capture targets: place them on
			// distinct houses that close the most triangle corners (ownership closure)
			final assignedTo:Map<Int,Int> = [];
			for( unit in idle ) {
				if( unit.target >= 0 ) continue;
				if( isGarrisonNode( board, board.nodes[unit.node] )) continue;
				var bestNode = -1;
				var bestScore = 0.0;
				for( node in board.nodes ) {
					if( board.ownerOf( node ) == 0 ) continue;
					if( isDeathTrap( board, node )) continue;
					final d = board.dist[unit.node][node.id];
					if( d <= 0 ) continue;
					var value = 0.0;
					for( triangle in board.triangles ) {
						if( triangle.owner == 0 || !triangle.meCanCapture ) continue;
						if( !triangle.hasNode( node )) continue;
						var otherOwned = 0;
						for( corner in triangle.corners()) {
							if( corner != node && board.ownerOf( corner ) == 0 ) otherOwned++;
						}
						value += 12.0 + otherOwned * 18.0;
						if( triangle.owner == 1 ) value += 8.0;
					}
					if( value <= 0 ) continue;
					var support = 0;
					for( neighbor in node.neighbors ) if( neighbor.my > 0 ) support++;
					if( support == 0 && d > 2 ) continue;
					final used = assignedTo.exists( node.id ) ? assignedTo[node.id] : 0;
					final score = value + support * 6.0 - d * 5.0 - node.opp * 12.0 - used * 14.0;
					if( score > bestScore ) {
						bestScore = score;
						bestNode = node.id;
					}
				}
				if( bestNode >= 0 ) {
					unit.target = bestNode;
					unit.triangle = -1;
					assignedTo.set( bestNode, ( assignedTo.exists( bestNode ) ? assignedTo[bestNode] : 0 ) + 1 );
				}
			}
		}

		if( SPREAD_LEFTOVERS ) {
			// units that are not needed: push single units from stacks onto neighbouring
			// triangle corners, so the army covers more corners without leaving support behind
			final degree:Map<Int,Int> = [];
			for( triangle in board.triangles ) {
				if( triangle.owner == 0 ) continue;
				final weight = triangle.owner == 1 ? 2 : 1;
				for( corner in triangle.corners()) {
					degree.set( corner.id, ( degree.exists( corner.id ) ? degree[corner.id] : 0 ) + weight );
				}
			}
			final leaving:Map<Int,Int> = [];
			for( unit in idle ) {
				if( unit.target >= 0 ) continue;
				if( isGarrisonNode( board, board.nodes[unit.node] )) continue;
				final here = board.nodes[unit.node];
				final out = leaving.exists( here.id ) ? leaving[here.id] : 0;
				if( here.my - out < 2 ) continue;
				var bestNode = -1;
				var bestScore = -1e9;
				for( neighbor in here.neighbors ) {
					final deg = degree.exists( neighbor.id ) ? degree[neighbor.id] : 0;
					if( deg == 0 ) continue;
					if( board.ownerOf( neighbor ) == 0 ) continue;
					final score = deg * 10.0 - neighbor.opp * 6.0;
					if( score > bestScore ) {
						bestScore = score;
						bestNode = neighbor.id;
					}
				}
				if( bestNode >= 0 ) {
					unit.target = bestNode;
					unit.triangle = -1;
					leaving.set( here.id, out + 1 );
				}
			}
		}

		#if botdebug
		printErr( 'target tri $bestTriangle score $bestScore pairs ${[for( p in bestPairs ) '${p.unit.node}->${p.node}'].join( "," )}' );
		#end
	}

	/** use owned triangles to wipe opponent stacks on adjacent houses */
	function attackValue( sim:Sim ):Float {
		return ATTACK_W_TRI * ( sim.countOwned( 0 ) - sim.countOwned( 1 ))
			+ ATTACK_W_UNIT * ( sim.countUnits( 0 ) - sim.countUnits( 1 ))
			+ ATTACK_W_NODE * ( sim.countOwnedNodes( 0 ) - sim.countOwnedNodes( 1 ));
	}

	public function evaluateWithRollout( sim:Sim, coverage:Bool ):Float {
		rolloutCoverageEnabled = coverage;
		final value = attackValue( sim ) + rolloutValue( sim, POST_ATTACK_DEPTH );
		rolloutCoverageEnabled = false;
		return value;
	}

	function syncBoard( board:Board, sim:Sim ) {
		for( node in board.nodes ) {
			node.my = sim.units[0][node.id];
			node.opp = sim.units[1][node.id];
		}
		for( i in 0...board.triangles.length ) {
			final triangle = board.triangles[i];
			triangle.owner = sim.owner[i];
			triangle.meCanCapture = sim.canCap[0][i];
			triangle.oppCanCapture = sim.canCap[1][i];
		}
	}

	/** simple symmetric policy used only inside the post-attack rollout */
	function applyRolloutTurn( sim:Sim, player:Int ) {
		final target = bestRolloutTarget( sim, player );
		if( target >= 0 ) {
			final available = [for( i in 0...sim.n ) sim.units[player][i]];
			final corners = sim.top.tris[target];
			for( corner in corners ) {
				if( sim.isOwnedBy( corner, player )) continue;
				final need = sim.units[1 - player][corner] + 1 - sim.units[player][corner];
				final count = Std.int( Math.max( 0, Math.min( 3, need )));
				for( k in 0...count ) {
					var source = -1;
					var dist = 999;
					for( i in 0...sim.n ) {
						if( available[i] <= 0 || i == corner ) continue;
						var cornerOwned = false;
						for( c in corners ) if( c == i && sim.isOwnedBy( i, player )) cornerOwned = true;
						if( cornerOwned ) continue;
						final d = sim.top.dist[i][corner];
						if( d > 0 && d < dist ) {
							dist = d;
							source = i;
						}
					}
					if( source < 0 ) continue;
					available[source]--;
					final next = sim.top.nextStep[source][corner];
					if( next < 0 ) continue;
					sim.applyMove( player, source, next, 1 );
				}
			}
		}

		if( OPPONENT_MODEL && OPPONENT_COVERAGE && player == 1 ) {
			applyRolloutCoverage( sim, 1 );
		} else if(( ROLLOUT_COVERAGE || rolloutCoverageEnabled ) && player == 0 ) {
			applyRolloutCoverage( sim, player );
		}

		var spawned = 0;
		for( t in 0...sim.owner.length ) {
			if( sim.owner[t] != player || spawned >= 2 ) continue;
			var bestCorner = -1;
			var bestCount = 99;
			for( corner in sim.top.tris[t] ) {
				var trap = true;
				final nb = sim.top.neighbors[corner];
				for( n in nb ) if( !( sim.units[1 - player][n] > sim.units[player][n] )) trap = false;
				if( trap && nb.length > 0 ) continue;
				if( sim.units[player][corner] < bestCount ) {
					bestCount = sim.units[player][corner];
					bestCorner = corner;
				}
			}
			if( bestCorner >= 0 ) {
				sim.applySpawn( player, t, bestCorner, true );
				spawned++;
			}
		}
	}

	function criticalRolloutCorner( sim:Sim, player:Int, node:Int ):Bool {
		for( t in sim.top.nodeTris[node] ) {
			if( sim.owner[t] == player || !sim.canCap[player][t] ) continue;
			var owned = 0;
			for( corner in sim.top.tris[t] ) if( sim.isOwnedBy( corner, player )) owned++;
			if( owned == 2 ) return true;
		}
		return false;
	}

	/** coverage pass for the rollout policy: uncovered houses are chosen by how many
	 *  triangle corners they close, with support/distance/enemy penalties.
	 */
	function applyRolloutCoverage( sim:Sim, player:Int ) {
		if( sim.countUnits( player ) < 6 ) return;
		final assigned:Map<Int,Int> = [];
		var moved = 0;
		for( source in 0...sim.n ) {
			if( moved >= 1 ) break;
			if( sim.units[player][source] <= 0 ) continue;
			if( criticalRolloutCorner( sim, player, source )) continue;

			var bestNode = -1;
			var bestScore = 0.0;
			for( node in 0...sim.n ) {
				if( sim.isOwnedBy( node, player )) continue;
				if( sim.isDeathTrap( node, player )) continue;
				final d = sim.top.dist[source][node];
				if( d <= 0 ) continue;

				var support = 0;
				for( neighbor in sim.top.neighbors[node] ) {
					if( sim.units[player][neighbor] >= sim.units[1 - player][neighbor] ) support++;
				}
				if( support == 0 && d > 2 ) continue;

				var value = 0.0;
				for( t in sim.top.nodeTris[node] ) {
					if( sim.owner[t] == player || !sim.canCap[player][t] ) continue;
					var otherOwned = 0;
					for( corner in sim.top.tris[t] ) {
						if( corner != node && sim.isOwnedBy( corner, player )) otherOwned++;
					}
					value += 12.0 + otherOwned * 18.0;
					if( sim.owner[t] == 1 - player ) value += 8.0;
				}
				if( value <= 0 ) continue;

				final used = assigned.exists( node ) ? assigned[node] : 0;
				final score = value + support * 6.0 - d * 5.0 - sim.units[1 - player][node] * 12.0 - used * 14.0;
				if( score > bestScore ) {
					bestScore = score;
					bestNode = node;
				}
			}
			if( bestNode >= 0 ) {
				final next = sim.top.nextStep[source][bestNode];
				if( next >= 0 && sim.applyMove( player, source, next, 1 )) {
					assigned.set( bestNode, ( assigned.exists( bestNode ) ? assigned[bestNode] : 0 ) + 1 );
					moved++;
				}
			}
		}
	}

	function bestRolloutTarget( sim:Sim, player:Int ):Int {
		var best = -1;
		var bestScore = 1e9;
		for( t in 0...sim.owner.length ) {
			if( sim.owner[t] == player || !sim.canCap[player][t] ) continue;
			final corners = sim.top.tris[t];
			var missing = 0;
			var need = 0;
			var nearest = 999;
			for( corner in corners ) {
				if( sim.isOwnedBy( corner, player )) continue;
				missing++;
				need += Std.int( Math.max( 0, sim.units[1 - player][corner] + 1 - sim.units[player][corner] ));
				for( i in 0...sim.n ) {
					if( sim.units[player][i] <= 0 ) continue;
					final d = sim.top.dist[i][corner];
					if( d > 0 && d < nearest ) nearest = d;
				}
			}
			if( missing == 0 ) continue;
			var score = missing * 10.0 + need * 6.0 + nearest * 2.0;
			if( OPPONENT_MODEL && player == 1 && sim.owner[t] == 0 ) score -= 35.0;
			if( score < bestScore ) {
				bestScore = score;
				best = t;
			}
		}
		return best;
	}

	/** value of the position a few turns after the candidate action */
	function rolloutValue( start:Sim, depth:Int ):Float {
		final sim = start.clone();
		sim.resetRemaining();
		var value = 0.0;
		var factor = 1.0;
		for( d in 0...depth ) {
			if( TimeBudget.expired()) break;
			applyRolloutTurn( sim, 0 );
			applyRolloutTurn( sim, 1 );
			sim.resolve();
			sim.resetRemaining();
			factor *= ROLLOUT_DISCOUNT;
			value += factor * attackValue( sim );
		}
		return value;
	}

	/** choose attacks by simulating them exactly (kills, captures, houses) plus a short
	 *  rollout of the resulting position.
	 */
	function findAttacks( board:Board ):Array<String> {
		final attacks:Array<String> = [];
		if( TimeBudget.expired()) return attacks;

		final sim = Sim.fromBoard( board );
		sim.resolve();
		sim.resetRemaining();
		var baseTotal = attackValue( sim ) + rolloutValue( sim, POST_ATTACK_DEPTH );

		// attacking trades a triangle and three units for kills: only sensible when
		// the economy is at least even, otherwise the triangles are needed for income
		if( sim.countOwned( 0 ) <= sim.countOwned( 1 ) + 2 ) return attacks;
		if( sim.countUnits( 0 ) < sim.countUnits( 1 ) + 4 ) return attacks;

		for( k in 0...MAX_ATTACKS ) {
			final candTris:Array<Int> = [];
			final candTargets:Array<Int> = [];
			final candValues:Array<Float> = [];

			for( t in 0...board.triangles.length ) {
				final triangle = board.triangles[t];
				if( triangle.owner != 0 ) continue;
				var usable = true;
				for( corner in triangle.corners()) if( corner.my < 1 ) usable = false;
				if( !usable ) continue;

				for( corner in triangle.corners()) {
					for( target in corner.neighbors ) {
						if( target.opp <= 0 ) continue;
						final candidate = sim.clone();
						if( !candidate.applyAttack( 0, t, target.id )) continue;
						candidate.resolve();
						candTris.push( t );
						candTargets.push( target.id );
						candValues.push( attackValue( candidate ));
					}
				}
				if( TimeBudget.expired()) break;
			}

			if( candValues.length == 0 ) break;
			final order:Array<Int> = [];
			for( i in 0...candValues.length ) order.push( i );
			order.sort(( a, b ) -> candValues[a] > candValues[b] ? -1 : 1 );

			var bestTri = -1;
			var bestTarget = -1;
			var bestTotal = baseTotal + ATTACK_MARGIN;
			final limit = candValues.length < ROLLOUT_CANDIDATES ? candValues.length : ROLLOUT_CANDIDATES;
			for( j in 0...limit ) {
				if( TimeBudget.expired()) break;
				final candidate = sim.clone();
				if( !candidate.applyAttack( 0, candTris[order[j]], candTargets[order[j]] )) continue;
				candidate.resolve();
				final total = attackValue( candidate ) + rolloutValue( candidate, POST_ATTACK_DEPTH );
				if( total > bestTotal ) {
					bestTotal = total;
					bestTri = candTris[order[j]];
					bestTarget = candTargets[order[j]];
				}
			}

			if( bestTri < 0 ) break;
			sim.applyAttack( 0, bestTri, bestTarget );
			sim.resolve();
			sim.resetRemaining();
			final triangle = board.triangles[bestTri];
			attacks.push( 'ATTACK ${triangle.a.id} ${triangle.b.id} ${triangle.c.id} ${bestTarget}' );
			syncBoard( board, sim );
			baseTotal = attackValue( sim ) + rolloutValue( sim, POST_ATTACK_DEPTH );
			if( TimeBudget.expired()) break;
		}
		return attacks;
	}

	/** pick nodes that are corners of many uncaptured triangles and spread the army over them */
	
	function demandsFor( board:Board, triangle:Triangle ):Array<Demand> {
		final demands:Array<Demand> = [];
		for( corner in triangle.corners()) {
			if( board.ownerOf( corner ) == 0 ) continue;
			final cornerDemands = cornerFixDemands( corner );
			if( cornerDemands == null ) return null;
			mergeDemands( demands, cornerDemands );
		}
		return demands;
	}

	/** cheapest set of extra units per node to make the node owned by me */
	function cornerFixDemands( corner:Node ):Array<Demand> {
		final neighbors = corner.neighbors;
		var nbMy = 0;
		var nbOpp = 0;
		for( neighbor in neighbors ) {
			if( neighbor.my > neighbor.opp ) nbMy++;
			else if( neighbor.opp > neighbor.my ) nbOpp++;
		}

		if( nbOpp == 0 ) {
			if( nbMy == neighbors.length && neighbors.length > 0 ) return [];
			final need = corner.opp + 1 - corner.my;
			if( need <= 0 ) return [];
			return [new Demand( corner.id, need )];
		}

		final countNeed = corner.opp + 1 - corner.my;
		final route1:Array<Demand> = [];
		if( countNeed > 0 && nbOpp < neighbors.length ) route1.push( new Demand( corner.id, countNeed ));
		if( nbOpp == neighbors.length ) {
			// units dropped here die instantly (all neighbours are opponent majorities),
			// so only flipping the surrounding houses can win the corner
			final route2Only:Array<Demand> = [];
			for( neighbor in neighbors ) {
				final c = neighbor.opp + 1 - neighbor.my;
				if( c > 0 ) route2Only.push( new Demand( neighbor.id, c ));
			}
			return route2Only;
		}

		final route2:Array<Demand> = [];
		var route2Total = 0;
		for( neighbor in neighbors ) {
			final c = neighbor.opp + 1 - neighbor.my;
			if( c > 0 ) {
				route2.push( new Demand( neighbor.id, c ));
				route2Total += c;
			}
		}

		var route1Total = 0;
		for( demand in route1 ) route1Total += demand.amount;
		return route1Total <= route2Total ? route1 : route2;
	}

	static function mergeDemands( target:Array<Demand>, source:Array<Demand> ) {
		for( demand in source ) {
			var found:Demand = null;
			for( existing in target ) if( existing.node == demand.node ) found = existing;
			if( found == null ) target.push( new Demand( demand.node, demand.amount ));
			else if( demand.amount > found.amount ) found.amount = demand.amount;
		}
	}

	function matchUnits( board:Board, idle:Array<MyUnit>, demands:Array<Demand>, triangle:Triangle ):MatchResult {
		final used:Map<MyUnit,Bool> = [];
		final pairs:Array<Assigned> = [];
		var turns = 0;
		var unmet = 0;

		final sorted = demands.copy();
		sorted.sort(( a, b ) -> b.amount - a.amount );

		for( demand in sorted ) {
			// a house whose every neighbour is opponent-majority kills all our units
			// there, no matter how many arrive: only flip those neighbours instead
			if( isDeathTrap( board, board.nodes[demand.node] )) {
				unmet += demand.amount;
				continue;
			}
			for( k in 0...demand.amount ) {
				var bestUnit:MyUnit = null;
				var bestDist = 9999;
				for( unit in idle ) {
					if( used.exists( unit )) continue;
					if( unit.node == demand.node ) continue;
					if( triangle.hasNode( board.nodes[unit.node] ) && board.ownerOf( board.nodes[unit.node] ) == 0 ) continue;
					final d = board.dist[unit.node][demand.node];
					if( d <= 0 ) continue;
					if( d < bestDist ) {
						bestDist = d;
						bestUnit = unit;
					}
				}
				if( bestUnit == null ) {
					unmet++;
					continue;
				}
				used.set( bestUnit, true );
				if( bestDist > turns ) turns = bestDist;
				pairs.push( new Assigned( bestUnit, demand.node ));
			}
		}
		return new MatchResult( pairs, turns, unmet );
	}

	function isDeathTrap( board:Board, node:Node ):Bool {
		if( node.neighbors.length == 0 ) return false;
		for( neighbor in node.neighbors ) {
			if( !( neighbor.opp > neighbor.my )) return false;
		}
		return true;
	}

	function isDeathTrapSim( sim:Sim, node:Int ):Bool {
		final neighbors = sim.top.neighbors[node];
		if( neighbors.length == 0 ) return false;
		for( neighbor in neighbors ) {
			if( !( sim.units[1][neighbor] > sim.units[0][neighbor] )) return false;
		}
		return true;
	}

	function findSpawns( boardSim:Sim ):Array<String> {
		final owned = [];
		for( t in 0...boardSim.owner.length ) if( boardSim.owner[t] == 0 ) owned.push( t );
		if( owned.length == 0 ) return [];

		final myUnits = boardSim.countUnits( 0 );
		final oppUnits = boardSim.countUnits( 1 );

		var budget = oppUnits + 4 - myUnits;
		if( budget < 1 && owned.length > 3 ) budget = 1;
		if( myUnits >= 45 ) budget = 0;
		if( budget > MAX_SPAWNS ) budget = MAX_SPAWNS;
		if( budget <= 0 ) return [];

		final spawns:Array<String> = [];
		final available = owned.copy();
		final top = boardSim.top;
		for( k in 0...budget ) {
			if( TimeBudget.expired()) break;
			var bestT = -1;
			var bestCorner = -1;
			var bestUtility = -1e9;
			for( t in available ) {
				for( corner in top.tris[t] ) {
					if( isDeathTrapSim( boardSim, corner )) continue;
					final candidate = boardSim.clone();
					candidate.applySpawn( 0, t, corner, true );
					final beforeOpp = boardSim.countOwned( 1 );
					candidate.resolve();
					var utility = 120.0 * ( candidate.countOwned( 0 ) - boardSim.countOwned( 0 ));
					utility += 30.0 * ( candidate.countOwnedNodes( 0 ) - boardSim.countOwnedNodes( 0 ));
					utility -= 20.0 * ( candidate.countOwned( 1 ) - beforeOpp );
					var supportMine = 0;
					var supportOpp = 0;
					for( neighbor in top.neighbors[corner] ) {
						if( boardSim.units[0][neighbor] >= boardSim.units[1][neighbor] ) supportMine++;
						else supportOpp++;
					}
					utility += 90.0 * supportMine - 110.0 * supportOpp - 1000.0 * boardSim.units[0][corner];
					if( utility > bestUtility ) {
						bestUtility = utility;
						bestT = t;
						bestCorner = corner;
					}
				}
			}
			if( bestT < 0 ) break;
			boardSim.applySpawn( 0, bestT, bestCorner, true );
			final corners = top.tris[bestT];
			final others = [for( c in corners ) if( c != bestCorner ) c];
			spawns.push( 'SPAWN $bestCorner ${others[0]} ${others[1]}' );
			// keep the triangle available: every command is validated before any is applied,
			// so one owned triangle can be used for several spawns in the same turn

		}
		return spawns;
	}
	public static function countTriangles( board:Board, owner:Int ):Int {
		var count = 0;
		for( triangle in board.triangles ) if( triangle.owner == owner ) count++;
		return count;
	}
}

