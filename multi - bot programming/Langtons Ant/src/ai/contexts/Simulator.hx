package ai.contexts;

import CodinGame.printErr;
import Std.int;

class Simulator {
	
	var dimension = 0;
	var numberRounds = 0;
	var pathLength = 0;
	
	var board:Array<Int> = [];
	var direction = 0;

	public function new() { }

	public function setGlobalInputs( dimension:Int, numberRounds:Int, pathLength:Int ) {
		this.dimension = dimension;
		this.numberRounds = numberRounds;
		this.pathLength = pathLength;
	}

	public function simulate( cells:Array<Int> ) {
		board = [for( i in 0...dimension * dimension ) 0];

		var score = cells.length;
		for( cell in cells ) board[cell] = 1;

		direction = 0;
		var currentIndex = int( dimension / 2 ) * dimension + int( dimension / 2 );
		final start = cells.length * 2;

		for( i in 0...pathLength ) {
			if( board[currentIndex] == 1 ) {
				board[currentIndex] = 0;
				direction--;
				if( direction < 0 ) direction = 3;
			} else {
				board[currentIndex] = 1;
				direction++;
				if( direction > 3 ) direction = 0;
			}
			
			var x = currentIndex % dimension;
			var y = int( currentIndex / dimension );
			final directionNames = ['up', 'right', 'down', 'left'];
			printErr( '${start + i * 2} yx $y:$x direction ${directionNames[direction]}' );
			
			switch direction {
				case 0: y--; // up
				case 1: x++; // right
				case 2: y++; // down
				case 3: x--; // left
			}
			if( x < 0 || x >= dimension || y < 0 || y >= dimension ) break;

			final nextIndex = y * dimension + x;
			
			board[nextIndex] = 1 - board[nextIndex];
			score += board[nextIndex];
			currentIndex = nextIndex;
		}

		return score;
	}
}