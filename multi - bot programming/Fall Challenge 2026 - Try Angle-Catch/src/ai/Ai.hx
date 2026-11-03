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
	static inline final USE_ATTACK = false;
	static inline final ATTACK_THRESHOLD = 10.0;
	static inline final SPREAD_LEFTOVERS = false;

	var units:Array<MyUnit> = [];

	public function new() {}

	public function process( board:Board, scores:Array<Int> ):String {
		reconcile( board );
		dropInvalidTargets( board );
		assignTargets( board );

		final commands:Array<String> = [];
		if( USE_ATTACK ) {
			final attacks = findAttacks( board );
			for( attack in attacks ) commands.push( attack );
		}
		final counts:Map<String,Int> = [];
		final order:Array<String> = [];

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
		}
		for( key in order ) {
			final parts = key.split( "_" );
			commands.push( 'MOVE ${parts[0]} ${parts[1]} ${counts[key]}' );
		}

		final spawns = findSpawns( board );
		for( spawn in spawns ) commands.push( spawn );

		#if botdebug
		printErr( 'units ${units.join( " " )}  spawns $spawns  tri ${countTriangles( board, 0 )}:${countTriangles( board, 1 )}' );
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
	
	function assignTargets( board:Board ) {
		var idle = [for( unit in units ) if( unit.target == -1 && !isGarrisonNode( board, board.nodes[unit.node] )) unit];
		if( idle.length == 0 ) return;

		var bestScore = 1e9;
		var bestPairs:Array<Assigned> = null;
		var bestTriangle = -1;
		var bestCompletable = false;

		for( triangle in board.triangles ) {
			if( triangle.owner == 0 ) continue;
			if( !triangle.meCanCapture ) continue;
			final demands = demandsFor( board, triangle );
			if( demands == null || demands.length == 0 ) continue;
			final match = matchUnits( board, idle, demands );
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

		if( bestTriangle < 0 ) return;
		for( pair in bestPairs ) {
			pair.unit.target = pair.node;
			pair.unit.triangle = bestTriangle;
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
	function findAttacks( board:Board ):Array<String> {
		final degree:Map<Int,Int> = [];
		for( triangle in board.triangles ) {
			if( triangle.owner == 0 ) continue;
			final weight = triangle.owner == 1 ? 2 : 1;
			for( corner in triangle.corners()) {
				degree.set( corner.id, ( degree.exists( corner.id ) ? degree[corner.id] : 0 ) + weight );
			}
		}

		final usedTriangles = new Map<Int,Bool>();
		final deadTargets = new Map<Int,Bool>();
		final attacks:Array<String> = [];

		var ownCount = 0;
		for( triangle in board.triangles ) if( triangle.owner == 0 ) ownCount++;

		while( true ) {
			var bestScore = ATTACK_THRESHOLD;
			var bestTriangle:Triangle = null;
			var bestTarget:Node = null;

			for( triangle in board.triangles ) {
				if( triangle.owner != 0 ) continue;
				if( usedTriangles.exists( triangle.id )) continue;

				var usable = true;
				var triValue = 0;
				for( corner in triangle.corners()) {
					if( corner.my < 1 ) usable = false;
					triValue += degree.exists( corner.id ) ? degree[corner.id] : 0;
				}
				if( !usable ) continue;

				for( corner in triangle.corners()) {
					for( neighbor in corner.neighbors ) {
						if( deadTargets.exists( neighbor.id )) continue;
						final killed = neighbor.opp;
						if( killed <= 0 ) continue;
						final deg = degree.exists( neighbor.id ) ? degree[neighbor.id] : 0;
						var score = killed * 12.0 + deg * 4.0 - triValue * 1.5;
						if( ownCount <= 2 ) score -= 80; // giving up income needs a big payoff
						if( killed < 4 ) score -= 60;
						if( score > bestScore ) {
							bestScore = score;
							bestTriangle = triangle;
							bestTarget = neighbor;
						}
					}
				}
			}

			if( bestTriangle == null ) break;
			attacks.push( 'ATTACK ${bestTriangle.a.id} ${bestTriangle.b.id} ${bestTriangle.c.id} ${bestTarget.id}' );
			usedTriangles.set( bestTriangle.id, true );
			deadTargets.set( bestTarget.id, true );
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

	function matchUnits( board:Board, idle:Array<MyUnit>, demands:Array<Demand> ):MatchResult {
		final used:Map<MyUnit,Bool> = [];
		final pairs:Array<Assigned> = [];
		var turns = 0;
		var unmet = 0;

		final sorted = demands.copy();
		sorted.sort(( a, b ) -> b.amount - a.amount );

		for( demand in sorted ) {
			for( k in 0...demand.amount ) {
				var bestUnit:MyUnit = null;
				var bestDist = 9999;
				for( unit in idle ) {
					if( used.exists( unit )) continue;
					if( unit.node == demand.node ) continue;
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

	function findSpawns( board:Board ):Array<String> {
		final owned = [];
		for( t in board.triangles ) if( t.owner == 0 ) owned.push( t );
		if( owned.length == 0 ) return [];

		final myUnits = board.myTotalUnits();
		final oppUnits = board.oppTotalUnits();

		var budget = oppUnits + 8 - myUnits;
		if( budget < 1 && owned.length > 3 ) budget = 1;
		if( myUnits >= 45 ) budget = 0;
		if( budget <= 0 ) return [];
		if( budget > owned.length ) budget = owned.length;

		// value of a node: corners of uncaptured triangles it contributes to
		final bonus:Map<Int,Int> = [];
		for( corner in board.nodes ) {
			final owned = board.ownerOf( corner ) == 0;
			if( owned ) continue;
			var complete = 0;
			for( triangle in board.triangles ) {
				if( triangle.owner == 0 ) continue;
				if( !triangle.hasNode( corner )) continue;
				var othersOwned = true;
				for( other in triangle.corners()) {
					if( other == corner ) continue;
					if( board.ownerOf( other ) != 0 ) othersOwned = false;
				}
				if( othersOwned ) complete++;
			}
			if( complete > 0 ) bonus.set( corner.id, complete );
		}

		final spawns:Array<String> = [];
		final available = [for( t in owned ) t];
		for( k in 0...budget ) {
			var bestTri:Triangle = null;
			var bestCorner:Node = null;
			var bestScore = -1e9;
			for( triangle in available ) {
				for( corner in triangle.corners()) {
					var score = 0.0;
					if( bonus.exists( corner.id )) score += bonus[corner.id] * 40.0;
					score -= corner.my * 4.0;
					if( score > bestScore ) {
						bestScore = score;
						bestTri = triangle;
						bestCorner = corner;
					}
				}
			}
			if( bestTri == null ) break;
			final others = [for( corner in bestTri.corners()) if( corner != bestCorner ) corner];
			spawns.push( 'SPAWN ${bestCorner.id} ${others[0].id} ${others[1].id}' );
			available.remove( bestTri );
		}
		return spawns;
	}

	public static function countTriangles( board:Board, owner:Int ):Int {
		var count = 0;
		for( triangle in board.triangles ) if( triangle.owner == owner ) count++;
		return count;
	}
}

