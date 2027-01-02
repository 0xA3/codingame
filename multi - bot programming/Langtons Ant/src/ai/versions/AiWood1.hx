package ai.versions;

import CodinGame.printErr;
import Std.int;
import ai.contexts.Simulator;
import xa3.MTRandom;

class AiWood1 {

	public var aiId = "AiWood1";

	static inline var MAX_TREE_NODES = 100000;
	static inline var EXPLORATION_CONSTANT = 0.4;
	static inline var REWARD_DIVISOR = 100.0;
	static inline var CHILD_GROWTH = 4.0;
	static inline var MAX_CHILDREN_PER_NODE = 64;
	static inline var ENABLE_TREE_REUSE = true;
	static inline var MIN_REUSE_VISITS = 8;
	static inline var MAX_ROOT_CANDIDATES = 96;
	static inline var ROLLOUT_INFORMED_STEPS = 6;
	static inline var EXACT_TWO_PLY_TIME = 0.22;

	final mtRandom:MTRandom;
	final simulator:Simulator;
	var dimension = 0;
	var numberRounds = 0;
	var pathLength = 0;
	var cellCount = 0;
	var width = 0;
	var boardSize = 0;
	var treeValid = false;
	var lastBestMove = -1;

	#if cxx
	var isChosen:cxx.CArray<Int>;
	var padIndex:cxx.CArray<Int>;
	var padToRaw:cxx.CArray<Int>;
	var fixedRaw:cxx.CArray<Int>;
	var opponentRaw:cxx.CArray<Int>;
	var opponentPad:cxx.CArray<Int>;
	var tempCells:cxx.CArray<Int>;
	var candidates:cxx.CArray<Int>;
	var candidatePosition:cxx.CArray<Int>;
	var childMark:cxx.CArray<Int>;
	var visitedCells:cxx.CArray<Int>;
	var traceBoard:cxx.CArray<Int>;
	var traceVisit:cxx.CArray<Int>;
	var traceDist:cxx.CArray<Int>;
	var traceQueue:cxx.CArray<Int>;
	var cellScore:cxx.CArray<Int>;
	var invSqrtTable:cxx.CArray<Float>;
	#else
	var isChosen:Array<Int> = [];
	var padIndex:Array<Int> = [];
	var padToRaw:Array<Int> = [];
	var fixedRaw:Array<Int> = [];
	var opponentRaw:Array<Int> = [];
	var opponentPad:Array<Int> = [];
	var tempCells:Array<Int> = [];
	var candidates:Array<Int> = [];
	var candidatePosition:Array<Int> = [];
	var childMark:Array<Int> = [];
	var visitedCells:Array<Int> = [];
	var traceBoard:Array<Int> = [];
	var traceVisit:Array<Int> = [];
	var traceDist:Array<Int> = [];
	var traceQueue:Array<Int> = [];
	var cellScore:Array<Int> = [];
	var invSqrtTable:Array<Float> = [];
	#end

	// tree
	#if cxx
	var treeParent:cxx.CArray<Int>;
	var treeFirstChild:cxx.CArray<Int>;
	var treeNextSibling:cxx.CArray<Int>;
	var treeMove:cxx.CArray<Int>;
	var treeVisits:cxx.CArray<Int>;
	var treeTotalScore:cxx.CArray<Int>;
	var treeReward:cxx.CArray<Float>;
	var treeDepth:cxx.CArray<Int>;
	var treeNextCandidate:cxx.CArray<Int>;
	var treeUntriedCount:cxx.CArray<Int>;
	var treeChildCount:cxx.CArray<Int>;
	var treeChildSkip:cxx.CArray<Int>;
	var compactParent:cxx.CArray<Int>;
	var compactFirstChild:cxx.CArray<Int>;
	var compactNextSibling:cxx.CArray<Int>;
	var compactMove:cxx.CArray<Int>;
	var compactVisits:cxx.CArray<Int>;
	var compactTotalScore:cxx.CArray<Int>;
	var compactReward:cxx.CArray<Float>;
	var compactDepth:cxx.CArray<Int>;
	var compactNextCandidate:cxx.CArray<Int>;
	var compactUntriedCount:cxx.CArray<Int>;
	var compactChildCount:cxx.CArray<Int>;
	var compactChildSkip:cxx.CArray<Int>;
	var compactQueue:cxx.CArray<Int>;
	#else
	var treeParent:Array<Int> = [];
	var treeFirstChild:Array<Int> = [];
	var treeNextSibling:Array<Int> = [];
	var treeMove:Array<Int> = [];
	var treeVisits:Array<Int> = [];
	var treeTotalScore:Array<Int> = [];
	var treeReward:Array<Float> = [];
	var treeDepth:Array<Int> = [];
	var treeNextCandidate:Array<Int> = [];
	var treeUntriedCount:Array<Int> = [];
	var treeChildCount:Array<Int> = [];
	var treeChildSkip:Array<Int> = [];
	var compactParent:Array<Int> = [];
	var compactFirstChild:Array<Int> = [];
	var compactNextSibling:Array<Int> = [];
	var compactMove:Array<Int> = [];
	var compactVisits:Array<Int> = [];
	var compactTotalScore:Array<Int> = [];
	var compactReward:Array<Float> = [];
	var compactDepth:Array<Int> = [];
	var compactNextCandidate:Array<Int> = [];
	var compactUntriedCount:Array<Int> = [];
	var compactChildCount:Array<Int> = [];
	var compactChildSkip:Array<Int> = [];
	var compactQueue:Array<Int> = [];
	#end

	var treeNodeCount = 0;
	var rewardScale = 0.0;
	var childMarkStamp = 0;
	var topTierCount = 0;
	var totalCandidateCount = 0;
	var rootCandidateCount = 0;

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
	static inline function allocFloats( count:Int ):cxx.CArray<Float> {
		return cxx.Stdlib.ccast( cxx.Stdlib.malloc( count * 8 ));
	}
	#end

	public function setGlobalInputs( dimension:Int, numberRounds:Int, pathLength:Int ) {
		this.dimension = dimension;
		this.numberRounds = numberRounds;
		this.pathLength = pathLength;
		cellCount = dimension * dimension;
		width = dimension + 2;
		boardSize = width * width;

		#if cxx
		isChosen = allocInts( cellCount ); for( i in 0...cellCount ) isChosen[i] = 0;
		padIndex = allocInts( cellCount ); for( y in 0...dimension ) for( x in 0...dimension ) padIndex[y * dimension + x] = (y + 1) * width + x + 1;
		padToRaw = allocInts( boardSize );
		for( y in 0...dimension ) for( x in 0...dimension ) padToRaw[(y + 1) * width + x + 1] = y * dimension + x;
		fixedRaw = allocInts( numberRounds );
		opponentRaw = allocInts( numberRounds );
		opponentPad = allocInts( numberRounds );
		tempCells = allocInts( numberRounds );
		candidates = allocInts( cellCount );
		candidatePosition = allocInts( cellCount );
		childMark = allocInts( cellCount );
		for( i in 0...cellCount ) childMark[i] = 0;
		visitedCells = allocInts( pathLength + 1 );
		traceBoard = allocInts( boardSize );
		traceVisit = allocInts( boardSize );
		traceDist = allocInts( boardSize );
		traceQueue = allocInts( boardSize );
		cellScore = allocInts( cellCount );
		#else
		isChosen = [for( i in 0...cellCount ) 0];
		padIndex = [for( y in 0...dimension ) for( x in 0...dimension ) (y + 1) * width + x + 1];
		padToRaw = [for( i in 0...boardSize ) 0];
		for( y in 0...dimension ) for( x in 0...dimension ) padToRaw[(y + 1) * width + x + 1] = y * dimension + x;
		fixedRaw = [for( i in 0...numberRounds ) 0];
		opponentRaw = [for( i in 0...numberRounds ) 0];
		opponentPad = [for( i in 0...numberRounds ) 0];
		tempCells = [for( i in 0...numberRounds ) 0];
		candidates = [for( i in 0...cellCount ) 0];
		candidatePosition = [for( i in 0...cellCount ) 0];
		childMark = [for( i in 0...cellCount ) 0];
		visitedCells = [for( i in 0...pathLength + 1 ) 0];
		traceBoard = [for( i in 0...boardSize ) 0];
		traceVisit = [for( i in 0...boardSize ) 0];
		traceDist = [for( i in 0...boardSize ) -1];
		traceQueue = [for( i in 0...boardSize ) 0];
		cellScore = [for( i in 0...cellCount ) 0];
		#end

		// tree
		#if cxx
		treeParent = allocInts( MAX_TREE_NODES );
		treeFirstChild = allocInts( MAX_TREE_NODES );
		treeNextSibling = allocInts( MAX_TREE_NODES );
		treeMove = allocInts( MAX_TREE_NODES );
		treeVisits = allocInts( MAX_TREE_NODES );
		treeTotalScore = allocInts( MAX_TREE_NODES );
		treeReward = allocFloats( MAX_TREE_NODES );
		treeDepth = allocInts( MAX_TREE_NODES );
		treeNextCandidate = allocInts( MAX_TREE_NODES );
		treeUntriedCount = allocInts( MAX_TREE_NODES );
		treeChildCount = allocInts( MAX_TREE_NODES );
		treeChildSkip = allocInts( MAX_TREE_NODES );
		compactParent = allocInts( MAX_TREE_NODES );
		compactFirstChild = allocInts( MAX_TREE_NODES );
		compactNextSibling = allocInts( MAX_TREE_NODES );
		compactMove = allocInts( MAX_TREE_NODES );
		compactVisits = allocInts( MAX_TREE_NODES );
		compactTotalScore = allocInts( MAX_TREE_NODES );
		compactReward = allocFloats( MAX_TREE_NODES );
		compactDepth = allocInts( MAX_TREE_NODES );
		compactNextCandidate = allocInts( MAX_TREE_NODES );
		compactUntriedCount = allocInts( MAX_TREE_NODES );
		compactChildCount = allocInts( MAX_TREE_NODES );
		compactChildSkip = allocInts( MAX_TREE_NODES );
		compactQueue = allocInts( MAX_TREE_NODES );
		#else
		treeParent = [for( i in 0...MAX_TREE_NODES ) -1];
		treeFirstChild = [for( i in 0...MAX_TREE_NODES ) -1];
		treeNextSibling = [for( i in 0...MAX_TREE_NODES ) -1];
		treeMove = [for( i in 0...MAX_TREE_NODES ) -1];
		treeVisits = [for( i in 0...MAX_TREE_NODES ) 0];
		treeTotalScore = [for( i in 0...MAX_TREE_NODES ) 0];
		treeReward = [for( i in 0...MAX_TREE_NODES ) 0.0];
		treeDepth = [for( i in 0...MAX_TREE_NODES ) 0];
		treeNextCandidate = [for( i in 0...MAX_TREE_NODES ) 0];
		treeUntriedCount = [for( i in 0...MAX_TREE_NODES ) 0];
		treeChildCount = [for( i in 0...MAX_TREE_NODES ) 0];
		treeChildSkip = [for( i in 0...MAX_TREE_NODES ) 0];
		compactParent = [for( i in 0...MAX_TREE_NODES ) 0];
		compactFirstChild = [for( i in 0...MAX_TREE_NODES ) -1];
		compactNextSibling = [for( i in 0...MAX_TREE_NODES ) -1];
		compactMove = [for( i in 0...MAX_TREE_NODES ) -1];
		compactVisits = [for( i in 0...MAX_TREE_NODES ) 0];
		compactTotalScore = [for( i in 0...MAX_TREE_NODES ) 0];
		compactReward = [for( i in 0...MAX_TREE_NODES ) 0.0];
		compactDepth = [for( i in 0...MAX_TREE_NODES ) 0];
		compactNextCandidate = [for( i in 0...MAX_TREE_NODES ) 0];
		compactUntriedCount = [for( i in 0...MAX_TREE_NODES ) 0];
		compactChildCount = [for( i in 0...MAX_TREE_NODES ) 0];
		compactChildSkip = [for( i in 0...MAX_TREE_NODES ) 0];
		compactQueue = [for( i in 0...MAX_TREE_NODES ) 0];
		#end
		
		emittedCount = 0;
		opponentCount = 0;
		chosenMark = 0;
		childMarkStamp = 0;
		turn = 0;
		roundActive = false;
		rewardScale = 1.0 / REWARD_DIVISOR;
		#if cxx
		invSqrtTable = allocFloats( MAX_TREE_NODES + 1 );
		invSqrtTable[0] = 0.0;
		for( i in 1...MAX_TREE_NODES + 1 ) invSqrtTable[i] = 1.0 / Math.sqrt( i * 1.0 );
		#else
		invSqrtTable = [for( i in 0...MAX_TREE_NODES + 1 ) i == 0 ? 0.0 : 1.0 / Math.sqrt( i * 1.0 )];
		#end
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

		var candidateCount = 0;
		for( i in 0...cellCount ) {
			if( isChosen[i] >= 0 ) candidates[candidateCount++] = i;
		}

		final rootMyCount = emittedCount;
		final rootOppCount = opponentCount;
		final remainingPlacements = ( numberRounds - rootMyCount ) + ( numberRounds - rootOppCount );

		if( remainingPlacements == 1 ) {
			final bestMove = solveFinalMove( candidateCount, rootMyCount );
			return finishMove( bestMove, false, 'turn $turn exactFinalMove candidates $candidateCount bestMove $bestMove' );
		}

		if( remainingPlacements == 2 ) {
			final bestMove = solveTwoPly( candidateCount, rootMyCount, rootOppCount );
			return finishMove( bestMove, false, 'turn $turn exactTwoPly candidates $candidateCount bestMove $bestMove' );
		}
		
		var si = candidateCount - 1;
		while( si > 0 ) {
			final sj = mtRandom.nextInt( si + 1 );
			final tmp = candidates[si];
			candidates[si] = candidates[sj];
			candidates[sj] = tmp;
			si--;
		}
		
		buildCandidateScores( candidateCount );
		evaluateTrajectoryCandidates( candidateCount );
		sortCandidates( candidateCount );
		totalCandidateCount = candidateCount;
		rootCandidateCount = candidateCount > MAX_ROOT_CANDIDATES ? MAX_ROOT_CANDIDATES : candidateCount;
		for( i in 0...totalCandidateCount ) candidatePosition[candidates[i]] = i;

		var reused = false;
		if( ENABLE_TREE_REUSE && treeValid && remainingPlacements > 0 && opponentRow >= 0 && opponentCount > 0 ) {
			reused = tryReuseTree( lastBestMove, opponentRaw[opponentCount - 1], totalCandidateCount );
		}
		if( !reused ) resetTree();
		treeValid = false;

		final endTime = haxe.Timer.stamp() + 0.18;
		var iterations = 0;

		while( haxe.Timer.stamp() < endTime ) {
			chosenMark++;

			var node = 0;
			var myCount = rootMyCount;
			var oppCount = rootOppCount;

			// Selection
			while( treeDepth[node] < remainingPlacements && !canExpand( node )) {
				final child = selectChild( node );
				final raw = treeMove[child];

				isChosen[raw] = chosenMark;

				if( isMyTurnAt( node )) tempCells[myCount++] = padIndex[raw];
				else opponentPad[oppCount++] = padIndex[raw];
				
				node = child;
			}

			var score:Int;

			if( treeDepth[node] >= remainingPlacements ) {
				// Terminal node: all placements are already applied.
				#if cxx
				score = simulator.simulate(
					antStartsWithMe,
					tempCells,
					numberRounds,
					opponentPad,
					numberRounds
				);
				#else
				score = simulator.simulate(
					antStartsWithMe,
					tempCells,
					numberRounds,
					opponentPad,
					numberRounds
				);
				#end
			} else if( treeNodeCount >= MAX_TREE_NODES ) {
				// Tree full: finish with a normal random rollout.
				score = rollout( myCount, oppCount, isMyTurnAt( node ));
			} else {
				// Expansion
				final raw = chooseUntriedMove( node );
				if( raw < 0 ) {
					score = rollout( myCount, oppCount, isMyTurnAt( node ));
				} else {
					isChosen[raw] = chosenMark;

					if( isMyTurnAt( node )) tempCells[myCount++] = padIndex[raw];
					else opponentPad[oppCount++] = padIndex[raw];

					final childDepth = treeDepth[node] + 1;
					final child = createNode( raw, node, childDepth );

					// Rollout: whose turn is it after the expanded move?
					score = rollout( myCount, oppCount, childDepth % 2 == 0 );

					node = child;
				}
			}

			backpropagate( node, score );

			iterations++;
		}

		var fallBackMove = 0;
		while( isChosen[fallBackMove] < 0 ) fallBackMove++;

		var bestMove = fallBackMove;
		var bestVisits = 0;
		var bestAverage = -1000000.0;

		var child = treeFirstChild[0];
		while( child != -1 ) {
			final v = treeVisits[child];

			if( v > bestVisits || ( v == bestVisits && getNodeAverage( child ) > bestAverage )) {
				bestVisits = v;
				bestAverage = getNodeAverage( child );
				bestMove = treeMove[child];
			}

			child = treeNextSibling[child];
		}
		
		return finishMove( bestMove, true, 'turn $turn iterations $iterations rootVisits ${treeVisits[0]} reused ${reused ? 1 : 0} bestMove $bestMove visits $bestVisits avg $bestAverage' );
	}

	function finishMove( bestMove:Int, nextTreeValid:Bool, logLine:String ):String {
		final x = bestMove % dimension;
		final y = int( bestMove / dimension );

		fixedRaw[emittedCount++] = bestMove;
		lastBestMove = bestMove;
		treeValid = nextTreeValid;

		printErr( logLine );

		turn++;
		
		return '$y $x';
	}

	function solveFinalMove( candidateCount:Int, myCount:Int ):Int {
		final startTime = haxe.Timer.stamp();
		var bestMove = -1;
		var bestScore = -1000000000;

		for( i in 0...candidateCount ) {
			final raw = candidates[i];
			tempCells[myCount] = padIndex[raw];

			#if cxx
			final score = simulator.simulate( antStartsWithMe, tempCells, numberRounds, opponentPad, numberRounds );
			#else
			final score = simulator.simulate( antStartsWithMe, tempCells, numberRounds, opponentPad, numberRounds );
			#end

			if( score > bestScore ) {
				bestScore = score;
				bestMove = raw;
			}
		}

		printErr( 'exactFinalMove candidates $candidateCount bestScore $bestScore ms ${ ( haxe.Timer.stamp() - startTime ) * 1000 }' );
		return bestMove;
	}

	function solveTwoPly( candidateCount:Int, myCount:Int, oppCount:Int ):Int {
		final startTime = haxe.Timer.stamp();
		final myTotal = myCount + 1;
		final oppTotal = oppCount + 1;

		for( i in 0...candidateCount ) {
			final raw = candidates[i];
			tempCells[myCount] = padIndex[raw];
			final baseline = simulateWithCounts( myTotal, oppCount );
			cellScore[raw] = baseline * 4096 - raw;
		}
		sortCandidates( candidateCount );

		final endTime = startTime + EXACT_TWO_PLY_TIME;
		var bestMove = -1;
		var bestWorst = -1000000000;
		var simulations = 0;
		var evaluated = 0;

		for( i in 0...candidateCount ) {
			if( bestMove != -1 && haxe.Timer.stamp() >= endTime ) break;

			final raw = candidates[i];
			tempCells[myCount] = padIndex[raw];

			final baseline = simulateTraceWithCount( myTotal, oppCount );
			simulations++;
			final visitedCount = simulator.traceVisitedCount;

			var worst = visitedCount < candidateCount - 1 ? baseline - 1 : 1000000000;
			var pruned = false;
			var aborted = false;

			for( j in 0...visitedCount ) {
				opponentPad[oppCount] = visitedCells[j];
				final score = simulateWithCounts( myTotal, oppTotal );
				simulations++;

				if( score < worst ) worst = score;

				if( worst <= bestWorst ) {
					pruned = true;
					break;
				}

				if( bestMove != -1 && ( j & 15 ) == 15 && haxe.Timer.stamp() >= endTime ) {
					aborted = true;
					break;
				}
			}

			if( pruned || aborted ) continue;

			evaluated++;
			if( bestMove == -1 || worst > bestWorst ) {
				bestWorst = worst;
				bestMove = raw;
			}
		}

		if( bestMove == -1 ) bestMove = candidates[0];

		printErr( 'exactTwoPly candidates $candidateCount evaluated $evaluated simulations $simulations bestWorst $bestWorst ms ${ ( haxe.Timer.stamp() - startTime ) * 1000 }' );
		return bestMove;
	}

	#if cxx
	inline function simulateWithCounts( myCount:Int, oppCount:Int ):Int {
		return simulator.simulate( antStartsWithMe, tempCells, myCount, opponentPad, oppCount );
	}
	inline function simulateTraceWithCount( myCount:Int, oppCount:Int ):Int {
		return simulator.simulateTrace( antStartsWithMe, tempCells, myCount, opponentPad, oppCount, visitedCells );
	}
	#else
	inline function simulateWithCounts( myCount:Int, oppCount:Int ):Int {
		return simulator.simulate( antStartsWithMe, tempCells, myCount, opponentPad, oppCount );
	}
	inline function simulateTraceWithCount( myCount:Int, oppCount:Int ):Int {
		return simulator.simulateTrace( antStartsWithMe, tempCells, myCount, opponentPad, oppCount, visitedCells );
	}
	#end

	function resetRound() {
		emittedCount = 0;
		opponentCount = 0;
		turn = 0;
		for( i in 0...cellCount ) isChosen[i] = 0;
		chosenMark = 0;
		treeValid = false;
		lastBestMove = -1;
	}

	function resetTree() {
		treeNodeCount = 1;
		treeParent[0] = -1;
		treeFirstChild[0] = -1;
		treeNextSibling[0] = -1;
		treeMove[0] = -1;
		treeVisits[0] = 0;
		treeTotalScore[0] = 0;
		treeReward[0] = 0.0;
		treeDepth[0] = 0;
		treeChildCount[0] = 0;
		treeChildSkip[0] = 0;

		treeNextCandidate[0] = initialCandidateIndex();
		treeUntriedCount[0] = rootCandidateCount;
	}

	inline function getRandomFreeCell() {
		var idx:Int;

		do {
			idx = mtRandom.nextInt( cellCount );
		} while( isChosen[idx] < 0 || isChosen[idx] == chosenMark );

		isChosen[idx] = chosenMark;

		return idx;
	}

	function sampleTrajectoryCell():Int {
		final count = simulator.traceVisitedCount;
		if( count <= 0 ) return -1;

		var attempts = 0;
		while( attempts < 8 ) {
			final padded = visitedCells[mtRandom.nextInt( count )];
			final raw = padToRaw[padded];
			attempts++;

			if( isChosen[raw] >= 0 && isChosen[raw] != chosenMark ) {
				isChosen[raw] = chosenMark;
				return raw;
			}
		}

		return -1;
	}

	function sampleNearTrajectoryCell():Int {
		final count = simulator.traceVisitedCount;
		if( count <= 0 ) return -1;

		var attempts = 0;
		while( attempts < 8 ) {
			final padded = visitedCells[mtRandom.nextInt( count )];
			final base = padToRaw[padded];
			final row = int( base / dimension );
			final col = base % dimension;
			final dr = mtRandom.nextInt( 3 ) - 1;
			final dc = mtRandom.nextInt( 3 ) - 1;
			attempts++;

			if( dr == 0 && dc == 0 ) continue;
			final nr = row + dr;
			final nc = col + dc;
			if( nr < 0 || nr >= dimension || nc < 0 || nc >= dimension ) continue;

			final raw = nr * dimension + nc;
			if( isChosen[raw] >= 0 && isChosen[raw] != chosenMark ) {
				isChosen[raw] = chosenMark;
				return raw;
			}
		}

		return -1;
	}

	function getRolloutCell():Int {
		final pick = mtRandom.nextInt( 100 );

		if( pick < 60 ) {
			final raw = sampleTrajectoryCell();
			if( raw >= 0 ) return raw;
		} else if( pick < 85 ) {
			final raw = sampleNearTrajectoryCell();
			if( raw >= 0 ) return raw;
		}

		return getRandomFreeCell();
	}

	inline function rollout( myCount:Int, oppCount:Int, myTurn:Bool ) {
		var rolloutStep = 0;
		if( ROLLOUT_INFORMED_STEPS > 0 && ( myCount < numberRounds || oppCount < numberRounds )) simulateTraceWithCount( myCount, oppCount );

		while( myCount < numberRounds || oppCount < numberRounds ) {
			final raw = rolloutStep < ROLLOUT_INFORMED_STEPS ? getRolloutCell() : getRandomFreeCell();

			if( myTurn ) tempCells[myCount++] = padIndex[raw];
			else opponentPad[oppCount++] = padIndex[raw];
			
			rolloutStep++;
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
			numberRounds,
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
		treeReward[node] = 0.0;
		treeChildCount[node] = 0;
		treeChildSkip[node] = 0;
		treeDepth[node] = depth;

		treeNextCandidate[node] = initialCandidateIndex();
		treeUntriedCount[node] = totalCandidateCount - depth;

		if( parent >= 0 ) {
			treeNextSibling[node] = treeFirstChild[parent];
			treeFirstChild[parent] = node;
			treeChildCount[parent] = treeChildCount[parent] + 1;
		}

		return node;
	}

	function selectChild( node:Int ) {
		final logN = Math.log( treeVisits[node] * 1.0 );
		final sqrtLogN = Math.sqrt( logN );
		final myTurn = isMyTurnAt( node );

		var bestChild = -1;
		var bestUct = -1e20;

		var child = treeFirstChild[node];
		while( child != -1 ) {
			final v = treeVisits[child];

			if( v == 0 ) return child;

			final normalized = treeReward[child];
			final exploitation = myTurn ? normalized : -normalized;
			final invSqrtV = v <= MAX_TREE_NODES ? invSqrtTable[v] : 1.0 / Math.sqrt( v * 1.0 );

			final uct = exploitation + EXPLORATION_CONSTANT * sqrtLogN * invSqrtV;

			if( uct > bestUct ) {
				bestUct = uct;
				bestChild = child;
			}

			child = treeNextSibling[child];
		}

		return bestChild;
	}

	inline function chooseUntriedMove( node:Int ) {
		final limit = node == 0 ? rootCandidateCount : totalCandidateCount;
		var idx = treeNextCandidate[node];
		var raw = -1;
		var scanned = 0;

		if( treeChildSkip[node] != 0 ) {
			childMarkStamp++;
			if( childMarkStamp >= 1500000000 ) {
				for( i in 0...cellCount ) childMark[i] = 0;
				childMarkStamp = 1;
			}

			var child = treeFirstChild[node];
			while( child != -1 ) {
				childMark[treeMove[child]] = childMarkStamp;
				child = treeNextSibling[child];
			}

			while( raw == -1 && scanned < limit ) {
				final candidate = candidates[idx];
				idx++;
				if( idx >= limit ) idx = 0;
				scanned++;

				if( isChosen[candidate] != chosenMark && childMark[candidate] != childMarkStamp ) raw = candidate;
			}
		} else {
			while( raw == -1 && scanned < limit ) {
				final candidate = candidates[idx];
				idx++;
				if( idx >= limit ) idx = 0;
				scanned++;

				if( isChosen[candidate] != chosenMark ) raw = candidate;
			}
		}

		if( raw == -1 ) {
			treeUntriedCount[node] = 0;
			return -1;
		}

		treeNextCandidate[node] = idx;
		treeUntriedCount[node] = treeUntriedCount[node] - 1;

		return raw;
	}

	inline function backpropagate( node:Int, score:Int ) {
		var n = node;

		while( n != -1 ) {
			final newVisits = treeVisits[n] + 1;
			final newTotalScore = treeTotalScore[n] + score;
			treeVisits[n] = newVisits;
			treeTotalScore[n] = newTotalScore;
			treeReward[n] = 0.5 + ( newTotalScore * 1.0 / newVisits ) * rewardScale;
			n = treeParent[n];
		}
	}

	inline function getNodeReward( node:Int, myTurn:Bool ) {
		final normalizedAverage = 0.5 + getNodeAverage( node ) * rewardScale;
		return myTurn ? normalizedAverage : -normalizedAverage;
	}

	inline function isMyTurnAt( node:Int ) {
		return treeDepth[node] % 2 == 0;
	}

	inline function getNodeAverage( node:Int ) {
		final v = treeVisits[node];
		if( v == 0 ) return 0.0;

		return treeTotalScore[node] * 1.0 / v;
	}

	inline function getMaxChildren( node:Int ) {
		if( node == 0 ) return rootCandidateCount;

		final legalCount = totalCandidateCount - treeDepth[node];
		final limit = 1 + int( CHILD_GROWTH * Math.sqrt( treeVisits[node] * 1.0 ));
		
		return int( Math.min( Math.min( limit, legalCount ), MAX_CHILDREN_PER_NODE ));
	}

	inline function canExpand( node:Int ) {
		return treeUntriedCount[node] > 0 && treeChildCount[node] < getMaxChildren( node );
	}

	inline function initialCandidateIndex() {
		final limit = topTierCount < rootCandidateCount ? topTierCount : rootCandidateCount;
		if( limit <= 1 ) return 0;
		return mtRandom.nextInt( limit );
	}

	function buildCandidateScores( candidateCount:Int ) {
		for( i in 0...boardSize ) {
			traceBoard[i] = 0;
			traceVisit[i] = 0;
			traceDist[i] = -1;
		}

		for( x in 0...width ) {
			traceBoard[x] = -1;
			traceBoard[(width - 1) * width + x] = -1;
		}

		for( y in 0...width ) {
			traceBoard[y * width] = -1;
			traceBoard[y * width + width - 1] = -1;
		}
		
		for( i in 0...emittedCount ) traceBoard[padIndex[fixedRaw[i]]] = 1;
		for( i in 0...opponentCount ) traceBoard[padIndex[opponentRaw[i]]] = 2;

		// Baseline walk on the board with committed tiles only.
		final center = int( dimension / 2 ) + 1;
		var pos = center * width + center;
		var dir = 0;
		var antMark = antStartsWithMe ? 1 : 2;

		for( step in 0...pathLength ) {
			traceVisit[pos] = traceVisit[pos] + 1;
			final cell = traceBoard[pos];

			if( cell == 1 || cell == 2 ) {
				traceBoard[pos] = 0;
				antMark = cell;
				dir--;
				if( dir < 0 ) dir = 3;
			} else {
				traceBoard[pos] = antMark;
				dir++;
				if( dir > 3 ) dir = 0;
			}

			if( dir == 0 ) pos -= width;
			else if( dir == 1 ) pos += 1;
			else if( dir == 2 ) pos += width;
			else pos -= 1;

			if( traceBoard[pos] == -1 ) break;
		}

		// BFS distance from the walked trajectory.
		var qHead = 0;
		var qTail = 0;
		for( y in 1...width - 1 ) {
			for( x in 1...width - 1 ) {
				final idx = y * width + x;
				if( traceVisit[idx] > 0 ) {
					traceDist[idx] = 0;
					traceQueue[qTail] = idx;
					qTail++;
				}
			}
		}

		while( qHead < qTail ) {
			final idx = traceQueue[qHead];
			qHead++;
			final nd = traceDist[idx] + 1;

			var nb = idx - width;
			if( traceBoard[nb] != -1 && traceDist[nb] < 0 ) { traceDist[nb] = nd; traceQueue[qTail] = nb; qTail++; }
			nb = idx + width;
			if( traceBoard[nb] != -1 && traceDist[nb] < 0 ) { traceDist[nb] = nd; traceQueue[qTail] = nb; qTail++; }
			nb = idx - 1;
			if( traceBoard[nb] != -1 && traceDist[nb] < 0 ) { traceDist[nb] = nd; traceQueue[qTail] = nb; qTail++; }
			nb = idx + 1;
			if( traceBoard[nb] != -1 && traceDist[nb] < 0 ) { traceDist[nb] = nd; traceQueue[qTail] = nb; qTail++; }
		}

		// Tiered scoring: prioritize current trajectory, then neighbors, then distance.
		topTierCount = 0;
		for( i in 0...candidateCount ) {
			final raw = candidates[i];
			final p = padIndex[raw];

			final visits = traceVisit[p];
			final adj = traceVisit[p - width - 1] + traceVisit[p - width] + traceVisit[p - width + 1]
				+ traceVisit[p - 1] + traceVisit[p + 1]
				+ traceVisit[p + width - 1] + traceVisit[p + width] + traceVisit[p + width + 1];

			final dist = traceDist[p];
			var score:Int;
			if( visits > 0 ) {
				topTierCount++;
				final cappedVisits = visits > 16 ? 16 : visits;
				score = 4194304 + cappedVisits * 65536;
			} else if( adj > 0 ) {
				final cappedAdj = adj > 16 ? 16 : adj;
				score = 3145728 + cappedAdj * 32768;
			} else if( dist >= 0 && dist <= 2 ) {
				score = 2097152 + ( 3 - dist ) * 65536;
			} else if( dist >= 0 && dist <= 4 ) {
				score = 1048576 + ( 5 - dist ) * 32768;
			} else {
				score = 0;
			}

			cellScore[raw] = score + mtRandom.nextInt( 32768 );
		}
	}

	function evaluateTrajectoryCandidates( candidateCount:Int ) {
		final baseScore = simulateWithCounts( emittedCount, opponentCount );
		final canDefend = opponentCount < numberRounds;

		for( i in 0...candidateCount ) {
			final raw = candidates[i];
			final p = padIndex[raw];
			if( traceVisit[p] <= 0 ) continue;

			tempCells[emittedCount] = p;
			final attack = simulateWithCounts( emittedCount + 1, opponentCount ) - baseScore;

			var defense = 0;
			if( canDefend ) {
				opponentPad[opponentCount] = p;
				defense = baseScore - simulateWithCounts( emittedCount, opponentCount + 1 );
			}

			final priority = attack + defense * 0.8;
			final visits = traceVisit[p] > 16 ? 16 : traceVisit[p];
			cellScore[raw] = 16777216 + visits * 65536 + int( priority * 8192.0 ) + mtRandom.nextInt( 4096 );
		}
	}

	inline function swapCandidates( a:Int, b:Int ) {
		final tmp = candidates[a];
		candidates[a] = candidates[b];
		candidates[b] = tmp;
	}

	function siftDownCandidates( root:Int, count:Int ) {
		var r = root;
		while( true ) {
			var child = r * 2 + 1;
			if( child >= count ) break;

			final right = child + 1;
			if( right < count && cellScore[candidates[right]] < cellScore[candidates[child]] ) child = right;

			if( cellScore[candidates[r]] <= cellScore[candidates[child]] ) break;

			swapCandidates( r, child );
			r = child;
		}
	}

	function sortCandidates( count:Int ) {
		// Min-heap, then place smallest at the end -> descending scores from index 0.
		var start = int( ( count - 2 ) / 2 );
		while( start >= 0 ) {
			siftDownCandidates( start, count );
			start--;
		}

		var end = count - 1;
		while( end > 0 ) {
			swapCandidates( 0, end );
			end--;
			siftDownCandidates( 0, end + 1 );
		}
	}

	function tryReuseTree( lastMove:Int, oppenentMove:Int, candidateCount:Int ) {
		if( lastMove < 0 || oppenentMove < 0 ) return false;

		var bestNode = -1;
		var child = treeFirstChild[0];
		while( child != -1 ) {
			if( treeMove[child] == lastMove ) {
				bestNode = child;
				break;
			}
			child = treeNextSibling[child];
		}
		if( bestNode == -1 ) return false;

		var nextRoot = -1;
		child = treeFirstChild[bestNode];
		while( child != -1 ) {
			if( treeMove[child] == oppenentMove ) {
				nextRoot = child;
				break;
			}
			child = treeNextSibling[child];
		}
		if( nextRoot == -1 ) return false;
		if( treeVisits[nextRoot] < MIN_REUSE_VISITS ) return false;
		if( treeDepth[nextRoot] % 2 != 0 ) return false;

		compactSubtree( nextRoot, candidateCount );
		
		return true;
	}

	function compactSubtree( oldRoot:Int, candidateCount:Int ) {
		final oldRootDepth = treeDepth[oldRoot];

		var qHead = 0;
		var qTail = 1;
		compactQueue[0] = oldRoot;

		compactParent[0] = -1;
		compactNextSibling[0] = -1;

		while( qHead < qTail ) {
			final oldNode = compactQueue[qHead];
			final newNode = qHead;
			final relativeDepth = treeDepth[oldNode] - oldRootDepth;

			compactMove[newNode] = treeMove[oldNode];
			compactVisits[newNode] = treeVisits[oldNode];
			compactTotalScore[newNode] = treeTotalScore[oldNode];
			compactReward[newNode] = treeReward[oldNode];
			compactDepth[newNode] = relativeDepth;
			compactNextCandidate[newNode] = initialCandidateIndex();
			compactFirstChild[newNode] = -1;

			var prevNewChild = -1;
			var keptChildren = 0;
			var oldChild = treeFirstChild[oldNode];
			while( oldChild != -1 ) {
				if( newNode == 0 && candidatePosition[treeMove[oldChild]] >= rootCandidateCount ) {
					oldChild = treeNextSibling[oldChild];
					continue;
				}

				final newChild = qTail;
				compactQueue[qTail] = oldChild;
				qTail++;

				compactParent[newChild] = newNode;
				compactNextSibling[newChild] = -1;

				if( prevNewChild == -1 ) compactFirstChild[newNode] = newChild;
				else compactNextSibling[prevNewChild] = newChild;

				prevNewChild = newChild;
				keptChildren++;
				oldChild = treeNextSibling[oldChild];
			}

			if( newNode == 0 ) {
				compactChildCount[newNode] = keptChildren;
				compactChildSkip[newNode] = keptChildren > 0 ? 1 : 0;
				final untried = rootCandidateCount - keptChildren;
				compactUntriedCount[newNode] = untried > 0 ? untried : 0;
			} else {
				compactChildCount[newNode] = keptChildren;
				compactChildSkip[newNode] = keptChildren > 0 ? 1 : 0;
				final untried = candidateCount - relativeDepth - keptChildren;
				compactUntriedCount[newNode] = untried > 0 ? untried : 0;
			}

			qHead++;
		}

		treeNodeCount = qTail;
		swapTreeBuffers();
	}

	inline function swapTreeBuffers() {
		final tmpParent = treeParent;
		treeParent = compactParent;
		compactParent = tmpParent;

		final tmpFirstChild = treeFirstChild;
		treeFirstChild = compactFirstChild;
		compactFirstChild = tmpFirstChild;

		final tmpNextSibling = treeNextSibling;
		treeNextSibling = compactNextSibling;
		compactNextSibling = tmpNextSibling;

		final tmpMove = treeMove;
		treeMove = compactMove;
		compactMove = tmpMove;

		final tmpVisits = treeVisits;
		treeVisits = compactVisits;
		compactVisits = tmpVisits;

		final tmpTotalScore = treeTotalScore;
		treeTotalScore = compactTotalScore;
		compactTotalScore = tmpTotalScore;

		final tmpReward = treeReward;
		treeReward = compactReward;
		compactReward = tmpReward;

		final tmpDepth = treeDepth;
		treeDepth = compactDepth;
		compactDepth = tmpDepth;

		final tmpNextCandidate = treeNextCandidate;
		treeNextCandidate = compactNextCandidate;
		compactNextCandidate = tmpNextCandidate;

		final tmpUntriedCount = treeUntriedCount;
		treeUntriedCount = compactUntriedCount;
		compactUntriedCount = tmpUntriedCount;

		final tmpChildCount = treeChildCount;
		treeChildCount = compactChildCount;
		compactChildCount = tmpChildCount;

		final tmpChildSkip = treeChildSkip;
		treeChildSkip = compactChildSkip;
		compactChildSkip = tmpChildSkip;
	}
}
