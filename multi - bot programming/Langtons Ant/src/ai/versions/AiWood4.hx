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
	var width = 0;

	var cells:Array<Int> = [];
	#if cxx
	var isChosen:cxx.CArray<Int>;
	var padIndex:cxx.CArray<Int>;
	#else
	var isChosen:Array<Int> = [];
	var padIndex:Array<Int> = [];
	#end
	var nextIndex = 0;

	var turn = 0;

	public function new( mtRandom:MTRandom, simulator:Simulator ) {
		this.mtRandom = mtRandom;
		this.simulator = simulator;
	}

	#if cxx
	static inline function allocInts( count:Int ):cxx.CArray<Int> {
		return cxx.Stdlib.ccast( cxx.Stdlib.malloc( count * 4 ));
	}
	#end

	public function setGlobalInputs( dimension:Int, numberRounds:Int, pathLength:Int ) {
		this.dimension = dimension;
		this.numberRounds = numberRounds;
		this.pathLength = pathLength;
		cellCount = dimension * dimension;
		width = dimension + 2;
	}

	public function process() {
		if( turn < numberRounds ) {
			var maxScore = 0;

			#if cxx
			isChosen = allocInts( cellCount );
			for( i in 0...cellCount ) isChosen[i] = 0;
			padIndex = allocInts( cellCount );
			for( y in 0...dimension ) for( x in 0...dimension ) padIndex[y * dimension + x] = (y + 1) * width + x + 1;
			final tempCells = allocInts( numberRounds );
			#else
			isChosen = [for( i in 0...cellCount ) 0];
			padIndex = [for( y in 0...dimension ) for( x in 0...dimension ) (y + 1) * width + x + 1];
			final tempCells = [for( i in 0...numberRounds ) 0];
			#end
			
			var chosenMark = 0;
			var numSims = 0;
			
			final endTime = haxe.Timer.stamp() + 0.25;
			final simsPerCheck = 64;

			while( haxe.Timer.stamp() < endTime ) {
				for( _ in 0...simsPerCheck ) {
					chosenMark++;
					var tempCount = 0;
					while( tempCount < numberRounds ) {
						final idx = mtRandom.nextInt( cellCount );
						if( isChosen[idx] != chosenMark ) {
							isChosen[idx] = chosenMark;
							tempCells[tempCount++] = padIndex[idx];
						}
					}
					#if cxx
					final score = simulator.simulate( tempCells, numberRounds );
					#else
					final score = simulator.simulate( tempCells );
					#end
					if( score > maxScore ) {
						maxScore = score;
						#if cxx
						cells = [for( i in 0...numberRounds ) tempCells[i]];
						#else
						cells = tempCells.copy();
						#end
					}
					numSims++;
				}
			}
			printErr( 'numSims: $numSims, bestScore: $maxScore' );
			nextIndex = 0;
		}
		
		final idx = cells[nextIndex++];
		final x = idx % width - 1;
		final y = Std.int( idx / width ) - 1;

		turn++;
		
		return '$y $x';
	}
}
