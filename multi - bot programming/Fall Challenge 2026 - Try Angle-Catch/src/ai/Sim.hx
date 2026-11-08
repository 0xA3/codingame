package ai;

import ai.model.Node;
import ai.model.Triangle;

class Topology {

	public final n:Int;
	public final neighbors:Array<Array<Int>>;
	public final nextStep:Array<Array<Int>>;
	public final tris:Array<Array<Int>>;
	public final dist:Array<Array<Int>>;
	public final nearIds:Array<Array<Int>>;
	public final nodeTris:Array<Array<Int>>;
	public final nearWeights:Array<Array<Int>>;

	public function new( board:Board ) {
		n = board.nodes.length;
		tris = [for( triangle in board.triangles ) [triangle.a.id, triangle.b.id, triangle.c.id]];
		dist = board.dist;
		neighbors = [for( node in board.nodes ) [for( other in node.neighbors ) other.id]];
		nextStep = [for( from in 0...n ) [for( to in 0...n ) -1]];
		for( from in 0...n ) {
			for( to in 0...n ) {
				if( from == to ) continue;
				final d = dist[from][to];
				if( d <= 0 ) continue;
				for( neighbor in neighbors[from] ) {
					if( dist[neighbor][to] == d - 1 ) {
						nextStep[from][to] = neighbor;
						break;
					}
				}
			}
		}

		nodeTris = [for( i in 0...n ) []];
		for( t in 0...tris.length ) {
			for( corner in tris[t] ) nodeTris[corner].push( t );
		}

		nearIds = [];
		nearWeights = [];
		for( node in 0...n ) {
			final ids:Array<Int> = [];
			final weights:Array<Int> = [];
			for( other in 0...n ) {
				final d = dist[node][other];
				if( d < 0 || d > 3 ) continue;
				ids.push( other );
				weights.push( 4 - d );
			}
			nearIds.push( ids );
			nearWeights.push( weights );
		}
	}
}

/**
 * Faithful (Bronze rules) forward model of one game turn:
 * moves -> spawns -> surrounded kills -> capture -> score.
 * Player 0 is always "me".
 */
class Sim {

	public final top:Topology;
	public final n:Int;

	public var units:Array<Array<Int>>;
	public var remaining:Array<Array<Int>>;
	public var owner:Array<Int>;
	public var canCap:Array<Array<Bool>>;

	public function new( top:Topology ) {
		this.top = top;
		n = top.n;
		units = [for( p in 0...2 ) [for( i in 0...n ) 0]];
		remaining = [for( p in 0...2 ) [for( i in 0...n ) 0]];
		owner = [for( t in 0...top.tris.length ) -1];
		canCap = [[for( t in 0...top.tris.length ) true], [for( t in 0...top.tris.length ) true]];
	}

	public static function fromBoard( board:Board ):Sim {
		final top = new Topology( board );
		final sim = new Sim( top );
		for( node in board.nodes ) {
			sim.units[0][node.id] = node.my;
			sim.units[1][node.id] = node.opp;
		}
		sim.resetRemaining();
		for( i in 0...board.triangles.length ) {
			final triangle = board.triangles[i];
			sim.owner[i] = triangle.owner;
			sim.canCap[0][i] = triangle.meCanCapture;
			sim.canCap[1][i] = triangle.oppCanCapture;
		}
		return sim;
	}

	public function clone():Sim {
		final s = new Sim( top );
		for( p in 0...2 ) {
			for( i in 0...n ) {
				s.units[p][i] = units[p][i];
				s.remaining[p][i] = remaining[p][i];
			}
		}
		for( t in 0...owner.length ) {
			s.owner[t] = owner[t];
			s.canCap[0][t] = canCap[0][t];
			s.canCap[1][t] = canCap[1][t];
		}
		return s;
	}

	public function resetRemaining() {
		for( p in 0...2 ) for( i in 0...n ) remaining[p][i] = units[p][i];
	}

	/** returns true if the move is legal and applied */
	public function applyMove( player:Int, from:Int, to:Int, amount:Int ):Bool {
		if( from == to || amount <= 0 ) return false;
		if( remaining[player][from] <= 0 ) return false;
		final next = top.nextStep[from][to];
		if( next < 0 ) return false;
		if( amount > remaining[player][from] ) amount = remaining[player][from];
		units[player][from] -= amount;
		remaining[player][from] -= amount;
		units[player][next] += amount;
		return true;
	}

	/**
	 * prevalidated=true is used for multiple commands in the same turn: the
	 * referee validates every spawn before applying any of them, so the same
	 * owned triangle can be used more than once.
	 */
	public function applySpawn( player:Int, triangle:Int, corner:Int, ?prevalidated:Bool = false ):Bool {
		if( !prevalidated && owner[triangle] != player ) return false;
		final corners = top.tris[triangle];
		if( corners[0] != corner && corners[1] != corner && corners[2] != corner ) return false;
		units[player][corner]++;
		owner[triangle] = -1;
		canCap[player][triangle] = false;
		return true;
	}

	/** ATTACK: requires one unit on each corner at the start of the turn; costs one
	 *  unit on each corner, neutralises the triangle and wipes every opponent unit
	 *  on the target house (which must neighbour a corner).
	 */
	public function applyAttack( player:Int, triangle:Int, target:Int ):Bool {
		if( owner[triangle] != player ) return false;
		final corners = top.tris[triangle];
		for( corner in corners ) if( units[player][corner] < 1 ) return false;
		var adjacent = false;
		for( corner in corners ) {
			for( n in top.neighbors[corner] ) if( n == target ) adjacent = true;
		}
		if( !adjacent ) return false;

		for( corner in corners ) {
			units[player][corner] -= 1;
			if( remaining[player][corner] > 0 ) remaining[player][corner] -= 1;
		}
		units[1 - player][target] = 0;
		remaining[1 - player][target] = 0;
		owner[triangle] = -1;
		canCap[player][triangle] = false;
		return true;
	}

	public function isDeathTrap( node:Int, player:Int ):Bool {
		final nb = top.neighbors[node];
		if( nb.length == 0 ) return false;
		for( m in nb ) {
			if( !( units[1 - player][m] > units[player][m] )) return false;
		}
		return true;
	}

	public function isOwnedBy( node:Int, player:Int ):Bool {
		final nb = top.neighbors[node];
		if( nb.length > 0 ) {
			var allMine = true;
			var allOpp = true;
			for( m in nb ) {
				if( !( units[player][m] > units[1 - player][m] )) allMine = false;
				if( !( units[1 - player][m] > units[player][m] )) allOpp = false;
			}
			if( allMine ) return true;
			if( allOpp ) return false;
		}
		return units[player][node] > units[1 - player][node];
	}

	function updateAllowedCaptures() {
		for( t in 0...owner.length ) {
			final a = top.tris[t][0];
			final b = top.tris[t][1];
			final c = top.tris[t][2];
			if( owner[t] != -1 ) {
				canCap[0][t] = owner[t] != 0;
				canCap[1][t] = owner[t] != 1;
			} else {
				if( units[0][a] == 0 && units[0][b] == 0 && units[0][c] == 0 ) canCap[0][t] = true;
				if( units[1][a] == 0 && units[1][b] == 0 && units[1][c] == 0 ) canCap[1][t] = true;
			}
		}
	}

	function surroundKills() {
		for( p in 0...2 ) {
			final opp = 1 - p;
			for( i in 0...n ) {
				if( units[p][i] <= 0 ) continue;
				final nb = top.neighbors[i];
				if( nb.length == 0 ) continue;
				var all = true;
				for( m in nb ) {
					if( !( units[opp][m] > units[p][m] )) {
						all = false;
						break;
					}
				}
				if( all ) {
					units[p][i] = 0;
					remaining[p][i] = 0;
				}
			}
		}
	}

	function captureTriangles():Bool {
		var changed = false;
		for( t in 0...owner.length ) {
			if( owner[t] != 0 && canCap[0][t] && isOwnedBy( top.tris[t][0], 0 ) && isOwnedBy( top.tris[t][1], 0 ) && isOwnedBy( top.tris[t][2], 0 )) {
				owner[t] = 0;
				changed = true;
			}
			if( owner[t] != 1 && canCap[1][t] && isOwnedBy( top.tris[t][0], 1 ) && isOwnedBy( top.tris[t][1], 1 ) && isOwnedBy( top.tris[t][2], 1 )) {
				owner[t] = 1;
				changed = true;
			}
		}
		return changed;
	}

	/** resolves kills and captures */
	public function resolve() {
		var killsDone = false;
		while( true ) {
			updateAllowedCaptures();
			var changed = false;
			if( !killsDone ) {
				surroundKills();
				killsDone = true;
				changed = true;
			}
			if( captureTriangles()) changed = true;
			if( !changed ) break;
		}
	}

	public function countOwned( player:Int ):Int {
		var count = 0;
		for( t in 0...owner.length ) if( owner[t] == player ) count++;
		return count;
	}

	public function countUnits( player:Int ):Int {
		var count = 0;
		for( i in 0...n ) count += units[player][i];
		return count;
	}

	public function countOwnedNodes( player:Int ):Int {
		var count = 0;
		for( i in 0...n ) if( isOwnedBy( i, player )) count++;
		return count;
	}
}
