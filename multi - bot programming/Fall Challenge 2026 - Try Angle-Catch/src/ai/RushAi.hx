package ai;

import ai.model.Node;

/** Deliberately simple area-control bot:
 *  every unit walks toward a distinct high-value triangle corner every turn,
 *  and each owned triangle spawns one unit on its most valuable corner.
 */
class RushAi {

	static inline final MAX_SPAWNS = 2;

	public function new() {}

	public function process( board:Board, scores:Array<Int> ):String {
		final commands:Array<String> = [];

		final degree:Map<Int,Int> = [];
		for( triangle in board.triangles ) {
			if( triangle.owner == 0 ) continue;
			final weight = triangle.owner == 1 ? 2 : 1;
			for( corner in triangle.corners()) {
				degree.set( corner.id, ( degree.exists( corner.id ) ? degree[corner.id] : 0 ) + weight );
			}
		}

		final assigned:Map<Int,Int> = [];
		final moveCount:Map<String,Int> = [];
		final moveOrder:Array<String> = [];

		for( node in board.nodes ) {
			for( u in 0...node.my ) {
				var bestNode = -1;
				var bestScore = -1e9;
				for( candidate in board.nodes ) {
					final deg = degree.exists( candidate.id ) ? degree[candidate.id] : 0;
					if( deg == 0 ) continue;
					if( board.ownerOf( candidate ) == 0 ) continue;
					if( isDeathTrap( board, candidate )) continue;
					final d = board.dist[node.id][candidate.id];
					if( d <= 0 ) continue;
					var support = 0;
					for( neighbor in candidate.neighbors ) if( neighbor.my > 0 ) support++;
					final count = assigned.exists( candidate.id ) ? assigned[candidate.id] : 0;
					final score = deg * 16.0 + support * 10.0 - d * 7.0 - candidate.opp * 10.0 - count * 12.0;
					if( score > bestScore ) {
						bestScore = score;
						bestNode = candidate.id;
					}
				}
				if( bestNode < 0 ) continue;
				assigned.set( bestNode, ( assigned.exists( bestNode ) ? assigned[bestNode] : 0 ) + 1 );
				final next = board.nextStep( node, board.nodes[bestNode] );
				if( next == null || next.id == node.id ) continue;
				final key = '${node.id}_${next.id}';
				if( !moveCount.exists( key )) {
					moveCount.set( key, 0 );
					moveOrder.push( key );
				}
				moveCount[key]++;
			}
		}

		for( key in moveOrder ) {
			final parts = key.split( "_" );
			commands.push( 'MOVE ${parts[0]} ${parts[1]} ${moveCount[key]}' );
		}

		var spawns = 0;
		for( triangle in board.triangles ) {
			if( triangle.owner != 0 ) continue;
			if( spawns >= MAX_SPAWNS ) break;
			var bestCorner:Node = null;
			var bestScore = -1e9;
			for( corner in triangle.corners()) {
				if( isDeathTrap( board, corner )) continue;
				final deg = degree.exists( corner.id ) ? degree[corner.id] : 0;
				var support = 0;
				for( neighbor in corner.neighbors ) if( neighbor.my > 0 ) support++;
				final score = deg * 10.0 + support * 8.0 - corner.my * 10.0 - corner.opp * 14.0;
				if( score > bestScore ) {
					bestScore = score;
					bestCorner = corner;
				}
			}
			if( bestCorner == null ) continue;
			final others = [for( corner in triangle.corners()) if( corner != bestCorner ) corner];
			commands.push( 'SPAWN ${bestCorner.id} ${others[0].id} ${others[1].id}' );
			spawns++;
		}

		if( commands.length == 0 ) return "WAIT";
		return commands.join( ";" );
	}

	static function isDeathTrap( board:Board, node:Node ):Bool {
		if( node.neighbors.length == 0 ) return false;
		for( neighbor in node.neighbors ) {
			if( !( neighbor.opp > neighbor.my )) return false;
		}
		return true;
	}
}
