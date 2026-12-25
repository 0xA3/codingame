package ai.versions;

import CodinGame.printErr;

class AiWood4 {

	public var aiId = "AiWood4";

	var dimension = 0;
	var numberRounds = 0;
	var pathLength = 0;
	var cellCount = 0;

	var cells:Array<Int> = [];
	var isChosen:Array<Int> = [];
	var nextIndex = 0;

	public function new() { }

	public function setGlobalInputs( dimension:Int, numberRounds:Int, pathLength:Int ) {
		this.dimension = dimension;
		this.numberRounds = numberRounds;
		this.pathLength = pathLength;
		cellCount = dimension * dimension;

		cells = [];
		isChosen = [for( i in 0...cellCount ) 0];
		while( cells.length < numberRounds ) {
			final idx = Std.random( cellCount );
			if( isChosen[idx] == 0 ) {
				isChosen[idx] = 1;
				cells.push( idx );
			}
		}
		nextIndex = 0;
	}

	public function process() {
		final idx = cells[nextIndex++];
		final row = Std.int( idx / dimension );
		final col = idx % dimension;
		return '$row $col';
	}
}
