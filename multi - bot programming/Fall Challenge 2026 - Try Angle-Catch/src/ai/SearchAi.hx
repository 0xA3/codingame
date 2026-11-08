package ai;

import ai.Ai.Demand;

class PlannedAction {
	public final from:Int;
	public final next:Int;
	public final amount:Int;
	public final spawnCorner:Int;
	public final spawnTriangle:Int;

	public function new( from:Int, next:Int, amount:Int, spawnCorner:Int = -1, spawnTriangle:Int = -1 ) {
		this.from = from;
		this.next = next;
		this.amount = amount;
		this.spawnCorner = spawnCorner;
		this.spawnTriangle = spawnTriangle;
	}

	public function isSpawn() return spawnTriangle >= 0;

	public function toString() {
		if( isSpawn()) {
			final others = [];
			return 'SPAWN $from $next $amount';
		}
		return 'MOVE $from $next $amount';
	}
}

class Plan {
	public final actions:Array<PlannedAction>;
	public final target:Int;
	public final budget:Int;
	public final greedy:Bool;

	public function new( actions:Array<PlannedAction>, target:Int, budget:Int, greedy:Bool ) {
		this.actions = actions;
		this.target = target;
		this.budget = budget;
		this.greedy = greedy;
	}

	public function toString() return [for( a in actions ) a.toString()].join( ";" );
}

class SearchAi {

	static inline final HORIZON = 3;
	static inline final SEARCH_MARGIN = 250.0;
	static inline final ADAPTIVE = -1;
	static inline final W_TURN_TRIANGLE = 100.0;
	static inline final W_TURN_UNITS = 3.0;
	static inline final W_END_TRIANGLE = 160.0;
	static inline final W_END_UNITS = 45.0;
	static inline final W_END_NODES = 8.0;

	final reference:Ai = new Ai();
	var lastTarget = -1;
	var turn = 0;

	public function new() {}

	public function process( board:Board, scores:Array<Int> ):String {
		turn++;
		final sim = Sim.fromBoard( board );
		final candidates:Array<Plan> = [];

		candidates.push( parsePlan( sim, reference.process( board, scores )));

		final targets = rankedTargets( sim, 0, 2 );
		for( t in targets ) {
			for( budget in [0, ADAPTIVE] ) {
				candidates.push( planTurn( sim, 0, budget, t ));
			}
		}

		var bestPlan = candidates[0];
		var bestValue = rollout( sim, candidates[0] );
		final threshold = bestValue + SEARCH_MARGIN;
		for( i in 1...candidates.length ) {
			final plan = candidates[i];
			final value = rollout( sim, plan );
			if( value > threshold && value > bestValue ) {
				bestValue = value;
				bestPlan = plan;
			}
		}

		lastTarget = bestPlan.target;
		#if botdebug
		CodinGame.printErr( 'searched ${candidates.length} candidates, target ${bestPlan.target}, budget ${bestPlan.budget}, value $bestValue' );
		#end
		final output = bestPlan.toString();
		return output.length == 0 ? "WAIT" : output;
	}

	function rollout( initial:Sim, first:Plan ):Float {
		final sim = initial.clone();
		applyPlan( sim, 0, first );
		sim.resolve();
		sim.resetRemaining();

		var value = 0.0;
		value += W_TURN_TRIANGLE * ( sim.countOwned( 0 ) - sim.countOwned( 1 ));
		value += W_TURN_UNITS * ( sim.countUnits( 0 ) - sim.countUnits( 1 ));
		value += W_TURN_TRIANGLE * 0.5 * ( sim.countOwnedNodes( 0 ) - sim.countOwnedNodes( 1 ));

		var target = first.target;
		for( depth in 1...HORIZON ) {
			applySimpleTurn( sim, 1 );
			applySimpleTurn( sim, 0 );
			sim.resolve();
			sim.resetRemaining();
			final discount = 1.0 - 0.10 * depth;
			value += discount * W_TURN_TRIANGLE * ( sim.countOwned( 0 ) - sim.countOwned( 1 ));
			value += discount * W_TURN_UNITS * ( sim.countUnits( 0 ) - sim.countUnits( 1 ));
			value += discount * W_TURN_TRIANGLE * 0.5 * ( sim.countOwnedNodes( 0 ) - sim.countOwnedNodes( 1 ));
		}

		value += W_END_TRIANGLE * ( sim.countOwned( 0 ) - sim.countOwned( 1 ));
		value += W_END_UNITS * ( sim.countUnits( 0 ) - sim.countUnits( 1 ));
		value += W_END_NODES * ( sim.countOwnedNodes( 0 ) - sim.countOwnedNodes( 1 ));
		return value;
	}

	/** opponent model and my simplified policy between evaluated positions */
	function applySimpleTurn( sim:Sim, player:Int ) {
		applyPlan( sim, player, planTurn( sim, player, ADAPTIVE, -1 ));
	}

	function parsePlan( sim:Sim, command:String ):Plan {
		final actions:Array<PlannedAction> = [];
		for( task in command.split( ";" )) {
			final s = StringTools.trim( task );
			if( s == "" ) continue;
			final parts = s.split( " " );
			if( parts[0] == "MOVE" && parts.length >= 4 ) {
				actions.push( new PlannedAction( Std.parseInt( parts[1] ), Std.parseInt( parts[2] ), Std.parseInt( parts[3] )));
			} else if( parts[0] == "SPAWN" && parts.length >= 4 ) {
				final a = Std.parseInt( parts[1] );
				final b = Std.parseInt( parts[2] );
				final c = Std.parseInt( parts[3] );
				final tri = findTriangle( sim, a, b, c );
				if( tri >= 0 ) actions.push( new PlannedAction( a, b, c, a, tri ));
			}
		}
		return new Plan( actions, -1, ADAPTIVE, true );
	}

	function findTriangle( sim:Sim, a:Int, b:Int, c:Int ):Int {
		for( t in 0...sim.top.tris.length ) {
			final ids = sim.top.tris[t];
			if(( a == ids[0] || a == ids[1] || a == ids[2] ) &&
				( b == ids[0] || b == ids[1] || b == ids[2] ) &&
				( c == ids[0] || c == ids[1] || c == ids[2] )) return t;
		}
		return -1;
	}

	function applyPlan( sim:Sim, player:Int, plan:Plan ) {
		for( action in plan.actions ) {
			if( action.isSpawn()) sim.applySpawn( player, action.spawnTriangle, action.spawnCorner, true );
			else sim.applyMove( player, action.from, action.next, action.amount );
		}
	}

	function planTurn( sim:Sim, player:Int, budget:Int, preferred:Int ):Plan {
		final actions:Array<PlannedAction> = [];
		final available = [for( i in 0...sim.n ) sim.units[player][i]];
		var target = preferred;
		if( target < 0 || sim.owner[target] == player || !sim.canCap[player][target] ) {
			target = bestTarget( sim, player, available );
		}

		if( target >= 0 ) {
			final demands = triangleDemands( sim, player, target );
			for( demand in demands ) {
				for( k in 0...demand.amount ) {
					var source = -1;
					var dist = 999;
					for( i in 0...sim.n ) {
						if( available[i] <= 0 || i == demand.node ) continue;
						if( isCorner( sim, target, i ) && sim.isOwnedBy( i, player )) continue;
						final d = sim.top.dist[i][demand.node];
						if( d > 0 && d < dist ) {
							dist = d;
							source = i;
						}
					}
					if( source < 0 ) continue;
					available[source]--;
					final next = sim.top.nextStep[source][demand.node];
					if( next < 0 ) continue;
					actions.push( new PlannedAction( source, next, 1 ));
				}
			}
		}

		// merge movement from the same house
		final moves = mergeMoves( actions );
		for( a in moves ) sim.applyMove( player, a.from, a.next, a.amount );

		final spawns = planSpawns( sim, player, budget );
		return new Plan([for( a in moves ) a].concat( spawns ), target, budget, false );
	}

	static function mergeMoves( actions:Array<PlannedAction> ):Array<PlannedAction> {
		final map:Map<String, Int> = [];
		final order:Array<String> = [];
		for( a in actions ) {
			final key = '${a.from}_${a.next}';
			if( !map.exists( key )) order.push( key );
			map.set( key, ( map.exists( key ) ? map[key] : 0 ) + a.amount );
		}
		return [for( key in order ) {
			final p = key.split( "_" );
			new PlannedAction( Std.parseInt( p[0] ), Std.parseInt( p[1] ), map[key] );
		}];
	}


	function planSpawns( sim:Sim, player:Int, budget:Int ):Array<PlannedAction> {
		final owned = [for( t in 0...sim.owner.length ) if( sim.owner[t] == player ) t];
		if( owned.length == 0 ) return [];
		var count = budget;
		if( budget == ADAPTIVE ) count = sim.countUnits( 1 - player ) + 8 - sim.countUnits( player );
		if( count < 1 && owned.length > 3 ) count = 1;
		if( sim.countUnits( player ) >= 45 ) return [];
		if( count <= 0 ) return [];
		if( count > owned.length ) count = owned.length;

		final available = owned.copy();
		final result:Array<PlannedAction> = [];
		for( k in 0...count ) {
			var bestT = -1;
			var bestCorner = -1;
			var bestValue = -1e9;
			for( t in available ) {
				for( corner in sim.top.tris[t] ) {
					final s = sim.clone();
					s.applySpawn( player, t, corner, true );
					s.resolve();
					var value = 200.0 * ( s.countOwned( player ) - sim.countOwned( player ));
					value += 30.0 * ( s.countUnits( player ) - sim.countUnits( player ));
					value += 20.0 * ( s.countOwnedNodes( player ) - sim.countOwnedNodes( player ));
					value -= 20.0 * ( s.countOwned( 1 - player ) - sim.countOwned( 1 - player ));
					if( value > bestValue ) {
						bestValue = value;
						bestT = t;
						bestCorner = corner;
					}
				}
			}
			if( bestT < 0 ) break;
			sim.applySpawn( player, bestT, bestCorner, true );
			final others = [for( c in sim.top.tris[bestT] ) if( c != bestCorner ) c];
			result.push( new PlannedAction( bestCorner, others[0], others[1], bestCorner, bestT ));
			available.remove( bestT );
		}
		return result;
	}

	function bestTarget( sim:Sim, player:Int, available:Array<Int> ):Int {
		var bestScore = 1e9;
		var best = -1;
		for( t in 0...sim.owner.length ) {
			if( sim.owner[t] == player || !sim.canCap[player][t] ) continue;
			final demands = triangleDemands( sim, player, t );
			if( demands.length == 0 ) continue;
			var ownedCorners = 3 - demands.length;
			var maxDist = 0;
			var unmet = 0;
			final availableCopy = available.copy();
			for( d in demands ) {
				for( k in 0...d.amount ) {
					var source = -1;
					var dist = 999;
					for( i in 0...sim.n ) {
						if( availableCopy[i] <= 0 || i == d.node ) continue;
						if( isCorner( sim, t, i ) && sim.isOwnedBy( i, player )) continue;
						if( sim.top.dist[i][d.node] > 0 && sim.top.dist[i][d.node] < dist ) {
							dist = sim.top.dist[i][d.node];
							source = i;
						}
					}
					if( source < 0 ) unmet++;
					else {
						availableCopy[source]--;
						if( dist > maxDist ) maxDist = dist;
					}
				}
			}
			var score = -34.0 * ownedCorners + maxDist * 12.0 + unmet * 9.0;
			if( sim.owner[t] == 1 - player ) score -= 15;
			if( t == lastTarget ) score -= 6;
			if( score < bestScore ) {
				bestScore = score;
				best = t;
			}
		}
		return best;
	}

	function rankedTargets( sim:Sim, player:Int, count:Int ):Array<Int> {
		final available = [for( i in 0...sim.n ) sim.units[player][i]];
		final scores:Map<Int,Float> = [];
		for( t in 0...sim.owner.length ) {
			if( sim.owner[t] == player || !sim.canCap[player][t] ) continue;
			final demands = triangleDemands( sim, player, t );
			if( demands.length == 0 ) continue;
			var ownedCorners = 3 - demands.length;
			var maxDist = 0;
			var unmet = 0;
			final free = available.copy();
			for( d in demands ) {
				for( k in 0...d.amount ) {
					var source = -1;
					var dist = 999;
					for( i in 0...sim.n ) {
						if( free[i] <= 0 || i == d.node ) continue;
						if( isCorner( sim, t, i ) && sim.isOwnedBy( i, player )) continue;
						if( sim.top.dist[i][d.node] > 0 && sim.top.dist[i][d.node] < dist ) {
							dist = sim.top.dist[i][d.node];
							source = i;
						}
					}
					if( source < 0 ) unmet++;
					else {
						free[source]--;
						if( dist > maxDist ) maxDist = dist;
					}
				}
			}
			var score = -34.0 * ownedCorners + maxDist * 12.0 + unmet * 9.0;
			if( sim.owner[t] == 1 - player ) score -= 15;
			if( t == lastTarget ) score -= 6;
			scores.set( t, score );
		}
		final ids:Array<Int> = [];
		for( t in 0...sim.owner.length ) if( scores.exists( t )) ids.push( t );
		ids.sort(( a, b ) -> scores[a] < scores[b] ? -1 : 1 );
		if( ids.length > count ) return ids.slice( 0, count );
		return ids;
	}

	function triangleDemands( sim:Sim, player:Int, target:Int ):Array<Demand> {
		final result:Array<Demand> = [];
		for( corner in sim.top.tris[target] ) {
			if( sim.isOwnedBy( corner, player )) continue;
			final nb = sim.top.neighbors[corner];
			var nbOpp = 0;
			for( n in nb ) if( sim.units[1 - player][n] > sim.units[player][n] ) nbOpp++;
			if( nbOpp > 0 ) {
				final demands:Array<Demand> = [];
				for( neighbor in nb ) {
					final need = sim.units[1 - player][neighbor] + 1 - sim.units[player][neighbor];
					if( need > 0 ) demands.push( new Demand( neighbor, need ));
				}
				if( demands.length > 0 ) {
					for( d in demands ) mergeDemand( result, d.node, d.amount );
				}
			} else {
				final need = sim.units[1 - player][corner] + 1 - sim.units[player][corner];
				if( need > 0 ) mergeDemand( result, corner, need );
			}
		}
		return result;
	}

	static function mergeDemand( demands:Array<Demand>, node:Int, amount:Int ) {
		for( d in demands ) {
			if( d.node == node ) {
				if( d.amount < amount ) d.amount = amount;
				return;
			}
		}
		demands.push( new Demand( node, amount ));
	}

	static function isCorner( sim:Sim, t:Int, node:Int ):Bool {
		final ids = sim.top.tris[t];
		return ids[0] == node || ids[1] == node || ids[2] == node;
	}
}
