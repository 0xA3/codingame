package ai.versions;

import CodinGame.printErr;
import Std.int;
import ai.contexts.Simulator;
import xa3.MTRandom;

class AiWood1 {

	public var aiId = "AiWood1";

	static inline var MAX_TREE_NODES = 100000;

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
	var visits:cxx.CArray<Int>;
	var totalScores:cxx.CArray<Int>;
	var candidates:cxx.CArray<Int>;
	#else
	var isChosen:Array<Int> = [];
	var padIndex:Array<Int> = [];
	var fixedRaw:Array<Int> = [];
	var opponentRaw:Array<Int> = [];
	var opponentPad:Array<Int> = [];
	var tempCells:Array<Int> = [];
	var visits:Array<Int> = [];
	var totalScores:Array<Int> = [];
	var candidates:Array<Int> = [];
	#end

	// tree
	#if cxx
	var treeParent:cxx.CArray<Int>;
	var treeFirstChild:cxx.CArray<Int>;
	var treeNextSibling:cxx.CArray<Int>;
	var treeMove:cxx.CArray<Int>;
	var treeVisits:cxx.CArray<Int>;
	var treeTotalScore:cxx.CArray<Int>;
	var treeDepth:cxx.CArray<Int>;
	#else
	var treeParent:Array<Int> = [];
	var treeFirstChild:Array<Int> = [];
	var treeNextSibling:Array<Int> = [];
	var treeMove:Array<Int> = [];
	var treeVisits:Array<Int> = [];
	var treeTotalScore:Array<Int> = [];
	var treeDepth:Array<Int> = [];
	#end

	var treeNodeCount = 0;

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
		visits = allocInts( cellCount );
		totalScores = allocInts( cellCount );
		candidates = allocInts( cellCount );
		#else
		isChosen = [for( i in 0...cellCount ) 0];
		padIndex = [for( y in 0...dimension ) for( x in 0...dimension ) (y + 1) * width + x + 1];
		fixedRaw = [for( i in 0...numberRounds ) 0];
		opponentRaw = [for( i in 0...numberRounds ) 0];
		opponentPad = [for( i in 0...numberRounds ) 0];
		
		tempCells = [for( i in 0...numberRounds ) 0];
		visits = [for( i in 0...cellCount ) 0];
		totalScores = [for( i in 0...cellCount ) 0];
		candidates = [for( i in 0...cellCount ) 0];
		#end

		// tree
		#if cxx
		treeParent = allocInts( MAX_TREE_NODES );
		treeFirstChild = allocInts( MAX_TREE_NODES );
		treeNextSibling = allocInts( MAX_TREE_NODES );
		treeMove = allocInts( MAX_TREE_NODES );
		treeVisits = allocInts( MAX_TREE_NODES );
		treeTotalScore = allocInts( MAX_TREE_NODES );
		treeDepth = allocInts( MAX_TREE_NODES );
		#else
		treeParent = [for( i in 0...MAX_TREE_NODES ) -1];
		treeFirstChild = [for( i in 0...MAX_TREE_NODES ) -1];
		treeNextSibling = [for( i in 0...MAX_TREE_NODES ) -1];
		treeMove = [for( i in 0...MAX_TREE_NODES ) -1];
		treeVisits = [for( i in 0...MAX_TREE_NODES ) 0];
		treeTotalScore = [for( i in 0...MAX_TREE_NODES ) 0];
		treeDepth = [for( i in 0...MAX_TREE_NODES ) 0];
		#end
		
		emittedCount = 0;
		opponentCount = 0;
		chosenMark = 0;
		turn = 0;
		roundActive = false;
	}

	public function process( opponentRow:Int, opponentCol:Int ):String {
		for( i in 0...cellCount ) {
			visits[i] = 0;
			totalScores[i] = 0;
		}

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

		var candidateCount = 0;
		for( i in 0...cellCount ) {
			if( isChosen[i] >= 0 ) candidates[candidateCount++] = i;
		}

		var nextUnvisited = 0;
		var numSims = 0;

		final explorationConstant = 1.4;
		final rewardScale = 1.0 / ( 2.0 * pathLength );
		final batchSize = 16;
		
		final endTime = haxe.Timer.stamp() + 0.18;
		final simsPerCheck = 64;

		resetTree();

		// First give every candidate one visit.
		while( nextUnvisited < candidateCount && haxe.Timer.stamp() < endTime ) {
			chosenMark++;

			final move = candidates[nextUnvisited++];
			isChosen[move] = chosenMark;
			tempCells[emittedCount] = padIndex[move];

			final score = rollout( emittedCount + 1, opponentCount, false );

			visits[move]++;
			totalScores[move] = totalScores[move] + score;
			numSims++;
		}
		
		// Then run UCB in batches.
		while( haxe.Timer.stamp() < endTime ) {
			final logN = Math.log( numSims * 1.0 );
			var move = candidates[0];
			var bestUct = -1e20;

			for( i in 0...candidateCount ) {
				final raw = candidates[i];
				final v = visits[raw];
				final average = totalScores[raw] * 1.0 / v;
				final normalizedAverage = 0.5 + average * rewardScale;

				final uct = normalizedAverage + explorationConstant * Math.sqrt( logN / v );

				if( uct > bestUct ) {
					bestUct = uct;
					move = raw;
				}
			}

			for( _ in 0...batchSize ) {
				chosenMark++;

				isChosen[move] = chosenMark;
				tempCells[emittedCount] = padIndex[move];

				// Complete the game, starting with the opponent
				final score = rollout( emittedCount + 1, opponentCount, false );

				visits[move]++;
				totalScores[move] = totalScores[move] + score;

				numSims++;
			}
		}

		var fallBackMove = 0;
		while( isChosen[fallBackMove] < 0 ) fallBackMove++;

		var bestMove = fallBackMove;
		var bestVisits = 0;
		var bestAverage = -1000000.0;

		for( i in 0...cellCount ) {
			final v = visits[i];
			if( v == 0 ) continue;

			final average = totalScores[i] * 1.0 / v;

			if( v > bestVisits || ( v == bestVisits && average > bestAverage )) {
				bestVisits = v;
				bestAverage = average;
				bestMove = i;
			}
		}

		final x = bestMove % dimension;
		final y = int( bestMove / dimension );

		fixedRaw[emittedCount++] = bestMove;

		printErr( 'turn $turn numSims $numSims bestMove $bestMove visits $bestVisits avg $bestAverage' );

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

	function resetTree() {
		treeNodeCount = 1;
		treeParent[0] = -1;
		treeFirstChild[0] = -1;
		treeNextSibling[0] = -1;
		treeMove[0] = -1;
		treeVisits[0] = 0;
		treeTotalScore[0] = 0;
		treeDepth[0] = 0;
	}

	inline function getRandomFreeCell() {
		var idx:Int;

		do {
			idx = mtRandom.nextInt( cellCount );
		} while( isChosen[idx] < 0 || isChosen[idx] == chosenMark );

		isChosen[idx] = chosenMark;

		return idx;
	}

	inline function rollout( myCount:Int, oppCount:Int, myTurn:Bool ) {
		while( myCount < numberRounds || oppCount < numberRounds ) {
			final raw = getRandomFreeCell();

			if( myTurn ) tempCells[myCount++] = padIndex[raw];
			else opponentPad[oppCount++] = padIndex[raw];
			
			myTurn = !myTurn;
		}

		#if cxx
		return simulator.simulate(
			antStartsWithMe,
			tempCells,
			numberRounds,
			opponentPad,
			numberRounds
		);
		#else
		return simulator.simulate(
			antStartsWithMe,
			tempCells,
			opponentPad,
			numberRounds
		);
		#end
	}

	inline function createNode( move:Int, parent:Int, depth:Int ) {
		if( treeNodeCount >= MAX_TREE_NODES ) return -1;

		final node = treeNodeCount++;

		treeParent[node] = parent;
		treeFirstChild[node] = -1;
		treeNextSibling[node] = -1;
		treeMove[node] = move;
		treeVisits[node] = 0;
		treeTotalScore[node] = 0;
		treeDepth[node] = depth;

		if( parent >= 0 ) {
			treeNextSibling[node] = treeFirstChild[parent];
			treeFirstChild[parent] = node;
		}

		return node;
	}

	inline function isMyTurnAt( node:Int ) {
		return treeDepth[node] % 2 == 0;
	}

	inline function getNodeAverage( node:Int ) {
		final v = treeVisits[node];
		if( v == 0 ) return 0.0;

		return treeTotalScore[node] * 1.0 / v;
	}
}
