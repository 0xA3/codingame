package ai;

import CodinGame.print;
import CodinGame.printErr;
import CodinGame.readline;
import Std.int;
import Std.parseInt;
import ya.Set;

using StringTools;

class MainAi {

	static function main() {
		js.Syntax.code("// Build date {0}", CompileTime.buildDateString() );
		printErr( CompileTime.buildDateString());
		
		var turn = 1;
		var startTime = haxe.Timer.stamp();

		
		final ai = new ai.versions.AiWait();
		final dimension = parseInt( readline() ); // Dimension of the square grid
		final numberRounds = parseInt( readline() ); // Number of squares each player can select
		final pathLength = parseInt( readline() ); // Length of the ant's path

		ai.setGlobalInputs();

		// game loop
		while( true ) {
			if( turn > 1 ) startTime = haxe.Timer.stamp();

			final inputs = readline().split(' ');
			final opponentRow = parseInt( inputs[0] ); // The coordinates of your opponent's last move
			final opponentCol = parseInt( inputs[1] );
			
			final output = ai.process();
			turn++;
			
			print( output );
		}
	}
}