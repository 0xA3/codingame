package ai;

import ai.model.Node;
import ai.model.Triangle;

class Board {

	public final nodes:Array<Node>;
	public final triangles:Array<Triangle>;

	/** dist[ fromNodeId ][ toNodeId ] in edges, -1 if unreachable */
	public final dist:Array<Array<Int>>;

	public function new( nodes:Array<Node>, triangles:Array<Triangle> ) {
		this.nodes = nodes;
		this.triangles = triangles;
		this.dist = [];
		computeDistances();
	}

	public function computeDistances() {
		final n = nodes.length;
		final d = [for( i in 0...n ) [for( j in 0...n ) -1]];
		for( from in nodes ) {
			final row = d[from.id];
			row[from.id] = 0;
			final queue = [from];
			var head = 0;
			while( head < queue.length ) {
				final node = queue[head++];
				final next = row[node.id] + 1;
				for( neighbor in node.neighbors ) {
					if( row[neighbor.id] == -1 ) {
						row[neighbor.id] = next;
						queue.push( neighbor );
					}
				}
			}
		}
		dist.splice( 0, dist.length );
		for( row in d ) dist.push( row );
	}

	public function distance( from:Node, to:Node ):Int return dist[from.id][to.id];

	public function nextStep( from:Node, to:Node ):Node {
		final d = dist[from.id][to.id];
		if( d <= 0 ) return null;
		var best:Node = null;
		var bestDist = 999;
		for( neighbor in from.neighbors ) {
			final nd = dist[neighbor.id][to.id];
			if( nd >= 0 && nd < bestDist ) {
				bestDist = nd;
				best = neighbor;
			}
		}
		return best;
	}

	/** ownership: 0 = me, 1 = opponent, -1 = neutral */
	public function ownerOf( node:Node ):Int {
		if( node.neighbors.length > 0 ) {
			var allMine = true;
			var allOpp = true;
			for( neighbor in node.neighbors ) {
				if( !( neighbor.my > neighbor.opp )) allMine = false;
				if( !( neighbor.opp > neighbor.my )) allOpp = false;
			}
			if( allMine ) return 0;
			if( allOpp ) return 1;
		}
		if( node.my > node.opp ) return 0;
		if( node.opp > node.my ) return 1;
		return -1;
	}

	public function myUnitNodes():Array<Node> {
		final result = [];
		for( node in nodes ) if( node.my > 0 ) result.push( node );
		return result;
	}

	public function myTotalUnits():Int {
		var sum = 0;
		for( node in nodes ) sum += node.my;
		return sum;
	}

	public function oppTotalUnits():Int {
		var sum = 0;
		for( node in nodes ) sum += node.opp;
		return sum;
	}

	public function ownedTriangles():Array<Triangle> {
		final result = [];
		for( triangle in triangles ) if( triangle.owner == 0 ) result.push( triangle );
		return result;
	}

	public function nearestOpponentDistance( node:Node ):Int {
		var best = 999;
		for( other in nodes ) {
			if( other.opp <= 0 ) continue;
			final d = dist[node.id][other.id];
			if( d >= 0 && d < best ) best = d;
		}
		return best;
	}
}
