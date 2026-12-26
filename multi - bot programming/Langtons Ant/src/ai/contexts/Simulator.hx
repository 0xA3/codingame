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
	var padIndex:cxx.CArray<Int>;
	var moves:cxx.CArray<Int>;
	#else
	var board:Array<Int> = [];
	var padIndex:Array<Int> = [];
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
		padIndex = allocInts( dimension * dimension );
		for( y in 0...dimension ) for( x in 0...dimension ) padIndex[y * dimension + x] = (y + 1) * width + x + 1;
		moves = allocInts( 4 );
		moves[0] = -width;
		moves[1] = 1;
		moves[2] = width;
		moves[3] = -1;
		#else
		padIndex = [for( y in 0...dimension ) for( x in 0...dimension ) (y + 1) * width + x + 1];
		moves = [-width, 1, width, -1];
		#end

		final center = int( dimension / 2 ) + 1;
		startIndex = center * width + center;
		generation = 0;
	}

	#if cxx
	public function simulate( cells:cxx.CArray<Int>, cellCount:Int ) {
	#else
	public function simulate( cells:Array<Int> ) {
		final cellCount = cells.length;
	#end
		var gen = generation + 2;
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
			gen = 2;
		}
		generation = gen;

		final colored = gen + 1;
		final white = gen;
		final b = board;
		final pad = padIndex;
		final moveOffsets = moves;
		final steps = pathLength;

		var score = cellCount;
		for( i in 0...cellCount ) b[pad[cells[i]]] = colored;

		var pos = startIndex;
		var dir = 0;

		for( i in 0...steps ) {
			if( b[pos] == colored ) {
				b[pos] = white;
				score--;
				dir--;
				if( dir < 0 ) dir = 3;
			} else {
				b[pos] = colored;
				score++;
				dir++;
				if( dir > 3 ) dir = 0;
			}
			pos += moveOffsets[dir];
			if( b[pos] == -1 ) break;
		}

		return score;
	}
}
