package ai;

class SearchMove {
	public final from:Int;
	public final next:Int;
	public final amount:Int;

	public function new( from:Int, next:Int, amount:Int ) {
		this.from = from;
		this.next = next;
		this.amount = amount;
	}

	public function toString() return 'MOVE $from $next $amount';
}

/** simulator-driven one-turn movement optimizer: adds single legal moves while the
 *  exact position evaluation improves.
 */
class MoveSearch {

	static inline final MAX_STEPS = 8;
	static inline final W_CAPTURE = 1000.0;
	static inline final W_NODE = 260.0;
	static inline final W_UNIT = 45.0;
	static inline final W_POTENTIAL = 0.0;
	static inline final W_DANGER = 220.0;
	static inline final OPPONENT_REPLY = false;
	static inline final W_NEAR_DANGER = 0.0;

	public final sim:Sim;
	public final actions:Array<SearchMove>;

	public function new( sim:Sim, initial:Array<SearchMove> = null ) {
		this.sim = sim;
		actions = initial == null ? [] : initial.copy();
	}

	public function optimize():Array<SearchMove> {
		var current = sim.clone();
		var currentEval = evaluate( current );
		for( step in 0...MAX_STEPS ) {
			var bestAction:SearchMove = null;
			var bestEval = currentEval;
			for( from in 0...sim.n ) {
				if( current.remaining[0][from] <= 0 ) continue;
				final amounts:Array<Int> = [1];
				if( current.remaining[0][from] >= 2 ) amounts.push( 2 );
				for( next in sim.top.neighbors[from] ) {
					for( amount in amounts ) {
						final copy = current.clone();
						if( !copy.applyMove( 0, from, next, amount )) continue;
						final e = evaluate( copy );
						if( e > bestEval ) {
							bestEval = e;
							bestAction = new SearchMove( from, next, amount );
						}
					}
				}
			}
			if( bestAction == null ) break;
			current.applyMove( 0, bestAction.from, bestAction.next, bestAction.amount );
			currentEval = bestEval;
			actions.push( bestAction );
		}
		return actions;
	}

	/** pessimistic one-turn reply used by the 1-ply-plus search */
	function applyOpponentReply( s:Sim ) {
		for( i in 0...s.n ) {
			if( s.units[1][i] <= 0 ) continue;
			var target = -1;
			var best = 999;
			for( j in 0...s.n ) {
				if( s.units[0][j] <= 0 ) continue;
				final d = s.top.dist[i][j];
				if( d > 0 && d < best ) {
					best = d;
					target = j;
				}
			}
			if( target < 0 ) continue;
			final next = s.top.nextStep[i][target];
			if( next >= 0 ) s.applyMove( 1, i, next, 1 );
		}
		var spawned = 0;
		for( t in 0...s.owner.length ) {
			if( s.owner[t] != 1 || spawned >= 2 ) continue;
			s.applySpawn( 1, t, s.top.tris[t][0], true );
			spawned++;
		}
	}

	public function evaluate( base:Sim ):Float {
		final s = base.clone();
		if( OPPONENT_REPLY ) applyOpponentReply( s );
		s.resolve();
		var value = W_CAPTURE * ( s.countOwned( 0 ) - s.countOwned( 1 ));
		value += W_NODE * ( s.countOwnedNodes( 0 ) - s.countOwnedNodes( 1 ));
		value += W_UNIT * ( s.countUnits( 0 ) - s.countUnits( 1 ));

		for( t in 0...s.owner.length ) {
			if( s.owner[t] == 0 ) continue;
			final factor = s.owner[t] == 1 ? 1.6 : 1.0;
			var score = 0.0;
			for( k in 0...3 ) {
				final corner = s.top.tris[t][k];
				if( s.isOwnedBy( corner, 0 )) {
					score += 4.0;
					continue;
				}
				var bestMine = 99;
				var bestOpp = 99;
				for( u in 0...s.n ) {
					final d = s.top.dist[u][corner];
					if( d < 0 ) continue;
					if( s.units[0][u] > 0 && d < bestMine ) bestMine = d;
					if( s.units[1][u] > 0 && d < bestOpp ) bestOpp = d;
				}
				score += Math.max( 0, 4 - bestMine ) - 0.7 * Math.max( 0, 4 - bestOpp );
			}
			value += W_POTENTIAL * factor * score;
		}

		for( i in 0...s.n ) {
			if( s.units[0][i] <= 0 ) continue;
			final neighbors = s.top.neighbors[i];
			var hostile = 0;
			for( neighbor in neighbors ) {
				if( s.units[1][neighbor] > s.units[0][neighbor] ) hostile++;
			}
			if( neighbors.length > 0 && hostile == neighbors.length ) value -= W_DANGER;
			else if( neighbors.length > 1 && hostile == neighbors.length - 1 ) value -= W_NEAR_DANGER;
		}
		return value;
	}
}
