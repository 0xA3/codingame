package ai.contexts;

import Std.int;

class Simulator {

	var dimension = 0;
	var numberRounds = 0;
	var pathLength = 0;

	var width = 0;
	var boardSize = 0;
	#if cxx
	var board:cxx.CArray<Int>;
	var moves:cxx.CArray<Int>;
	#else
	var board:Array<Int> = [];
	var moves:Array<Int> = [];
	#end
	var startIndex = 0;
	var generation = 0;

	public function new() { }

	#if cxx
	static inline function allocInts( count:Int ):cxx.CArray<Int> {
		return cxx.Stdlib.ccast( cxx.Stdlib.malloc( count * 4 ));
	}
	#end

	public function setGlobalInputs( dimension:Int, numberRounds:Int, pathLength:Int ) {
		this.dimension = dimension;
		this.numberRounds = numberRounds;
		this.pathLength = pathLength;

		width = dimension + 2;
		boardSize = width * width;
		#if cxx
		board = allocInts( boardSize );
		for( i in 0...boardSize ) board[i] = 0;
		#else
		board = [for( i in 0...boardSize ) 0];
		#end

		for( x in 0...width ) {
			board[x] = -1;
			board[(width - 1) * width + x] = -1;
		}
		for( y in 0...width ) {
			board[y * width] = -1;
			board[y * width + width - 1] = -1;
		}

		#if cxx
		moves = allocInts( 4 );
		moves[0] = -width;
		moves[1] = 1;
		moves[2] = width;
		moves[3] = -1;
		#else
		moves = [-width, 1, width, -1];
		#end

		final center = int( dimension / 2 ) + 1;
		startIndex = center * width + center;
		generation = 0;
	}

	#if cxx
	public function simulate( antStartsWithMe:Bool, cells:cxx.CArray<Int>, cellCount:Int, opponentCells:cxx.CArray<Int>, opponentCount:Int ) {
	#else
	public function simulate( antStartsWithMe:Bool, cells:Array<Int>, opponentCells:Array<Int>, opponentCount:Int ) {
		final cellCount = cells.length;
	#end
		var gen = generation + 3;
		if( gen > 1000000000 ) {
			for( i in 0...boardSize ) board[i] = 0;
			for( x in 0...width ) {
				board[x] = -1;
				board[(width - 1) * width + x] = -1;
			}
			for( y in 0...width ) {
				board[y * width] = -1;
				board[y * width + width - 1] = -1;
			}
			gen = 3;
		}
		generation = gen;

		final white = gen;
		final myColor = gen + 1;
		final oppColor = gen + 2;
		// border remains -1

		final b = board;
		final moveOffsets = moves;
		final steps = pathLength;

		var myScore = cellCount;
		var oppScore = opponentCount;
		var antMark = antStartsWithMe ? myColor : oppColor;
		for( i in 0...cellCount ) b[cells[i]] = myColor;
		for( i in 0...opponentCount ) b[opponentCells[i]] = oppColor;

		var pos = startIndex;
		var dir = 0;

		for( i in 0...steps ) {
			if( b[pos] == myColor ) {
				b[pos] = white;
				myScore--;
				antMark = myColor;
				dir--;
				if( dir < 0 ) dir = 3;
			} else if( b[pos] == oppColor ) {
				b[pos] = white;
				oppScore--;
				antMark = oppColor;
				dir--;
				if( dir < 0 ) dir = 3;
			} else {
				b[pos] = antMark;
				if( antMark == myColor ) myScore++;
				else oppScore++;
				dir++;
				if( dir > 3 ) dir = 0;
			}
			pos += moveOffsets[dir];
			if( b[pos] == -1 ) break;
		}

		return myScore - oppScore;
	}
}
