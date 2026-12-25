package ai.versions;

import CodinGame.printErr;
import ai.contexts.Simulator;
import xa3.MTRandom;

class AiWood4 {

	public var aiId = "AiWood4";

	final mtRandom:MTRandom;
	final simulator:Simulator;
	var dimension = 0;
	var numberRounds = 0;
	var pathLength = 0;
	var cellCount = 0;

	var cells:Array<Int> = [];
	var isChosen:Array<Int> = [];
	var nextIndex = 0;

	public function new( mtRandom:MTRandom, simulator:Simulator ) {
		this.mtRandom = mtRandom;
		this.simulator = simulator;
	}

	public function setGlobalInputs( dimension:Int, numberRounds:Int, pathLength:Int ) {
		this.dimension = dimension;
		this.numberRounds = numberRounds;
		this.pathLength = pathLength;
		cellCount = dimension * dimension;

		final startTime = haxe.Timer.stamp();
		var maxScore = 0;

		var numSims = 0;
		while( haxe.Timer.stamp() - startTime < 0.05 ) {
			final tempCells = [];
			isChosen = [for( i in 0...cellCount ) 0];
			while( tempCells.length < numberRounds ) {
				final idx = mtRandom.nextInt( cellCount );
				if( isChosen[idx] == 0 ) {
					isChosen[idx] = 1;
					tempCells.push( idx );
				}
			}
			final score = simulator.simulate( tempCells );
			final cellPositions = tempCells.map( function( idx ) {
				final x = idx % dimension;
				final y = Std.int( idx / dimension );
				return '$x:$y';
			});
			if( score > maxScore ) {
				maxScore = score;
				cells = tempCells.copy();
			}
			numSims++;
		}
		printErr( 'numSims: $numSims, bestScore: $maxScore' );
		nextIndex = 0;
	}

	public function process() {
		final idx = cells[nextIndex++];
		final x = idx % dimension;
		final y = Std.int( idx / dimension );
		return '$y $x';
	}
}
