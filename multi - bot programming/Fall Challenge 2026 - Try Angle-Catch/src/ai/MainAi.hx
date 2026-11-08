package ai;

import CodinGame.print;
import CodinGame.printErr;
import CodinGame.readline;
import Std.int;
import Std.parseInt;
import ai.model.Node;
import ai.model.Triangle;

using StringTools;

class MainAi {

	public static function main() {
		printErr( CompileTime.buildDateString());

		final houseCount = parseInt( readline());
		final nodes:Array<Node> = [];
		for( i in 0...houseCount ) {
			final inputs = splitInts( readline());
			nodes.push( new Node( inputs[0], inputs[1], inputs[2] ));
		}

		var turn = 0;
		var startTime = 0.0;
		#if greedy
		final ai = new Ai();
		#elseif search
		final ai = new SearchAi();
		#elseif rush
		final ai = new RushAi();
		#else
		final ai = new HybridAi();
		#end

		// game loop
		while( true ) {
			turn++;
			startTime = haxe.Timer.stamp();

			final scores = splitInts( readline());

			for( i in 0...houseCount ) {
				final inputs = splitInts( readline());
				final node = nodes[inputs[0]];
				node.my = inputs[1];
				node.opp = inputs[2];
			}

			final pathCount = parseInt( readline());
			for( node in nodes ) node.neighbors.splice( 0, node.neighbors.length );
			for( i in 0...pathCount ) {
				final inputs = splitInts( readline());
				nodes[inputs[0]].link( nodes[inputs[1]] );
			}

			final triangleCount = parseInt( readline());
			final triangles:Array<Triangle> = [];
			for( i in 0...triangleCount ) {
				final inputs = splitInts( readline());
				triangles.push( new Triangle(
					i,
					nodes[inputs[0]],
					nodes[inputs[1]],
					nodes[inputs[2]],
					inputs[3],
					inputs[4] != 0,
					inputs[5] != 0
				));
			}

			final linkableCount = parseInt( readline());
			for( i in 0...linkableCount ) readline();

			final board = new Board( nodes, triangles );
			TimeBudget.start( 200 );
			final output = ai.process( board, scores );

			#if botdebug
			final elapsed = int(( haxe.Timer.stamp() - startTime ) * 1000 );
			printErr( 'turn $turn ${elapsed}ms score ${scores[0]}:${scores[1]} units ${board.myTotalUnits()}:${board.oppTotalUnits()} tris ${board.ownedTriangles().length}/${triangleCount} -> $output' );
			#end

			print( output );
		}
	}

	static function splitInts( line:String ):Array<Int> {
		final parts = line.trim().split( " " );
		return [for( part in parts ) if( part.length > 0 ) parseInt( part )];
	}
}
