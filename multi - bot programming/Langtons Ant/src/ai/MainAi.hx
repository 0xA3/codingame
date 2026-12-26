package ai;

import CodinGame.print;
import CodinGame.printErr;
import CodinGame.readline;
import Std.int;
import Std.parseInt;
import ai.contexts.Simulator;
import xa3.MTRandom;
import ya.Set;

using StringTools;

class MainAi {

	public static var seed = 0;
	public static var mtRandom:MTRandom;

	static function main() {
		#if cxx
		untyped __cpp__(BuildDate.comment());
		#else
		js.Syntax.code("// Build date {0}", CompileTime.buildDateString() );
		#end
		#if cxx
		printErr( BuildDate.get());
		#else
		printErr( CompileTime.buildDateString());
		#end
		
		var turn = 1;
		var startTime = haxe.Timer.stamp();

		mtRandom = new MTRandom( seed );

		final dimension = parseInt( readline() ); // Dimension of the square grid
		final numberRounds = parseInt( readline() ); // Number of squares each player can select
		final pathLength = parseInt( readline() ); // Length of the ant's path

		final simulator = new Simulator();
		final ai = new ai.versions.AiWood2( mtRandom, simulator );


		printErr( 'dimension $dimension numberRounds $numberRounds pathLength $pathLength' );

		simulator.setGlobalInputs( dimension, numberRounds, pathLength );
		ai.setGlobalInputs( dimension, numberRounds, pathLength );

		// game loop
		while( true ) {
			if( turn > 1 ) startTime = haxe.Timer.stamp();

			final inputs = readline().split(' ');
			final opponentRow = parseInt( inputs[0] ); // The coordinates of your opponent's last move
			final opponentCol = parseInt( inputs[1] );
			
			final output = ai.process( opponentRow, opponentCol );
			turn++;
			
			print( output );
		}
	}
}