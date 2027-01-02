import CodinGame.printErr;
import Std.int;
import mcts.montecarlo.MonteCarloTreeSearch;
import mcts.tictactoe.IBoard;
import mcts.tictactoe.Position;
import mcts.tictactoe.UltimateBitBoard.ultimatePositions;

class Ai2 {

	// Ultimate board with small boards
	final player:Int;

	var validPositions:Array<Position>;
	
	public var board:IBoard;
	var mcts:MonteCarloTreeSearch;
	var squareIndex = 0;

	var turn = 0;

	public function new( player:Int, rootBoard:IBoard, mcts:MonteCarloTreeSearch ) {
		this.player = player;
		board = rootBoard;
		this.mcts = mcts;
	}

	public function setGlobalInputs() { }

	public function setInputs( oppY:Int, oppX:Int, validPositions:Array<Position> ) {
		this.validPositions = validPositions;
		
		if( oppY == -1 ) {
			// printErr( 'Player $player Ai2 makes first move\n' );
			return;
		}
		
		final move = ultimatePositions[oppY][oppX];
		final nextNode = mcts.getNodeOfMove( move );
		
		board = nextNode.state.board;
	}

	public function process() {
		final boardBeforeSearch = board.copy();
		var chosen:Position = Position.NO_POSITION;

		// First response has a 1000 ms limit; later turns have 100 ms.
		mcts.responseTime = turn == 0 ? 0.85 : 0.07;
		
		try {
			final resultBoard = mcts.findNextMove( player );
			final move = resultBoard.move;

			if( isLegal( move )) {
				board = resultBoard;
				chosen = move;
			} else {
				printErr( 'MCTS returned illegal move $move, using fallback' );
			}
		} catch ( e:Dynamic ) {
			printErr( 'MCTS failed ($e), using fallback' );
		}
		
		if( chosen == Position.NO_POSITION ) {
			if( validPositions.length == 0 ) throw 'Error: no valid moves';

			chosen = validPositions[0];

			final fallbackBoard = boardBeforeSearch;
			fallbackBoard.performMove( player, chosen );
			mcts.reset( fallbackBoard, player );
			board = fallbackBoard;
		}
		
		turn++;
		
		return '${chosen.y} ${chosen.x}';
	}

	function isLegal( move:Position ) {
		for( p in validPositions ) {
			if( p.x == move.x && p.y == move.y ) return true;
		}

		return false;
	}
}