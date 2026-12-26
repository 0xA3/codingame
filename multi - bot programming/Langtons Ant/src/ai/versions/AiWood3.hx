package ai.versions;

import CodinGame.printErr;
import ai.contexts.Simulator;
import xa3.MTRandom;

class AiWood3 {

	public var aiId = "AiWood3";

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
	var fixedRaw:cxx.CArray<Int>;
	var opponentRaw:cxx.CArray<Int>;
	var opponentPad:cxx.CArray<Int>;
	var tempCells:cxx.CArray<Int>;
	#else
	var isChosen:Array<Int> = [];
	var padIndex:Array<Int> = [];
	var fixedRaw:Array<Int> = [];
	var opponentRaw:Array<Int> = [];
	var opponentPad:Array<Int> = [];
	var tempCells:Array<Int> = [];
	#end
	var emittedCount = 0;
	var opponentCount = 0;
	var chosenMark = 0;
	var turn = 0;
	var antStartsWithMe = true;
	var roundActive = false;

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

		#if cxx
		isChosen = allocInts( cellCount );
		for( i in 0...cellCount ) isChosen[i] = 0;
		padIndex = allocInts( cellCount );
		for( y in 0...dimension ) for( x in 0...dimension ) padIndex[y * dimension + x] = (y + 1) * width + x + 1;
		
		fixedRaw = allocInts( numberRounds );
		opponentRaw = allocInts( numberRounds );
		opponentPad = allocInts( numberRounds );
		
		tempCells = allocInts( numberRounds );
		#else
		isChosen = [for( i in 0...cellCount ) 0];
		padIndex = [for( y in 0...dimension ) for( x in 0...dimension ) (y + 1) * width + x + 1];
		fixedRaw = [for( i in 0...numberRounds ) 0];
		opponentRaw = [for( i in 0...numberRounds ) 0];
		opponentPad = [for( i in 0...numberRounds ) 0];
		
		tempCells = [for( i in 0...numberRounds ) 0];
		#end
		
		cells = [for( i in 0...numberRounds ) 0];
		emittedCount = 0;
		opponentCount = 0;
		chosenMark = 0;
		turn = 0;
		roundActive = false;
	}

	public function process( opponentRow:Int, opponentCol:Int ):String {
		if( opponentRow == -2 ) {
			resetRound();
			antStartsWithMe = false;
			roundActive = true;
			return '0 0';
		}

		if( opponentRow == -1 ) {
			resetRound();
			antStartsWithMe = true;
			roundActive = true;
		} else if( !roundActive || turn >= numberRounds ) {
			resetRound();
			antStartsWithMe = false;
			roundActive = true;
		}

		printErr( 'turn $turn opponentRow $opponentRow opponentCol $opponentCol' );

		if( opponentRow >= 0 ) {
			final raw = opponentRow * dimension + opponentCol;
			opponentRaw[opponentCount] = raw;
			opponentPad[opponentCount] = padIndex[raw];
			opponentCount++;
		}

		for( i in 0...opponentCount ) isChosen[opponentRaw[i]] = -2;

		for( i in 0...emittedCount ) {
			final raw = fixedRaw[i];
			isChosen[raw] = -1;
			tempCells[i] = padIndex[raw];
		}

		var maxScore = -1000000;
		var numSims = 0;
		final endTime = haxe.Timer.stamp() + 0.18;
		final simsPerCheck = 64;

		while( haxe.Timer.stamp() < endTime ) {
			for( _ in 0...simsPerCheck ) {
				chosenMark++;
				var tempCount = emittedCount;
				while( tempCount < numberRounds ) {
					final idx = mtRandom.nextInt( cellCount );
					final mark = isChosen[idx];
					if( mark != chosenMark && mark != -1 && mark != -2 ) {
						isChosen[idx] = chosenMark;
						tempCells[tempCount++] = padIndex[idx];
					}
				}
				#if cxx
				final score = simulator.simulate( antStartsWithMe, tempCells, numberRounds, opponentPad, opponentCount );
				#else
				final score = simulator.simulate( antStartsWithMe, tempCells, opponentPad, opponentCount );
				#end
				if( score > maxScore ) {
					maxScore = score;
					for( i in 0...numberRounds ) cells[i] = tempCells[i];
				}
				numSims++;
			}
		}

		final pad = cells[emittedCount];
		final x = pad % width - 1;
		final y = Std.int( pad / width ) - 1;
		fixedRaw[emittedCount] = y * dimension + x;
		emittedCount++;

		printErr( 'turn $turn numSims: $numSims, bestScore: $maxScore' );
		turn++;
		return '$y $x';
	}

	function resetRound() {
		emittedCount = 0;
		opponentCount = 0;
		turn = 0;
		for( i in 0...cellCount ) isChosen[i] = 0;
		chosenMark = 0;
	}
}
