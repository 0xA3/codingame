package test.game;

import game.data.Action;
import game.data.Action.ActionType;
import game.data.State;
import game.contexts.BeamSearch;
import haxe.Timer;
using buddy.Should;

@:access( game.data.State )
class TestState extends buddy.BuddySuite {

	public function new() {

		describe( "State V1 simulation", {

			it( "generates REST dynamically alongside other legal actions", {
				final actions = [
					new Action( 78, Cast, 2, 0, 0, 0, 0, -1, 0, false, false ),
					new Action( 51, Brew, -3, 0, 0, 0, 10, 0, 0, false, false )
				];
				final children = createState( 3, 0, 0, 0, 1, actions ).getChildStates();
				getChild( children, "BREW 51" );
				final rest = getChild( children, "REST" );

				rest.p1Spells.should.be( 1 );
				countActions( rest.actions, Rest ).should.be( 0 );
				findActionById( rest.actions, 78 ).castable.should.be( true );
			});

			it( "does not generate REST when all own spells are castable", {
				final actions = [
					new Action( 78, Cast, -1, 1, 0, 0, 0, -1, 0, true, false )
				];
				final children = createState( 0, 0, 0, 0, 1, actions ).getChildStates();

				children.length.should.be( 1 );
				children[0].outputCommand().should.be( "WAIT" );
			});

			it( "does not generate REST for an exhausted opponent spell", {
				final actions = [
					new Action( 82, OpponentCast, 2, 0, 0, 0, 0, -1, 0, false, false )
				];
				final children = createState( 0, 0, 0, 0, 1, actions ).getChildStates();

				children.length.should.be( 1 );
				children[0].outputCommand().should.be( "WAIT" );
			});

			it( "rest reactivates own spells without changing opponent spells or known spell count", {
				final actions = [
					new Action( 78, Cast, 0, 0, 0, 0, 0, -1, 0, false, false ),
					new Action( 82, OpponentCast, 2, 0, 0, 0, 0, -1, 0, false, false )
				];
				final rest = getChild(
					createState( 0, 0, 0, 0, 2, actions ).getChildStates(),
					"REST"
				);

				rest.p1Spells.should.be( 2 );
				rest.actions.length.should.be( 2 );
				findActionById( rest.actions, 78 ).castable.should.be( true );
				final opponent = findActionById( rest.actions, 82 );
				opponent.actionType.should.equal( OpponentCast );
				opponent.castable.should.be( false );
			});

			it( "LEARN adds the spell stock reward up to free inventory space", {
				final actions = [
					new Action( 3, Learn, 2, 1, 0, 0, 0, 2, 4, false, false )
				];
				final learned = getChild(
					createState( 6, 0, 0, 0, 0, actions ).getChildStates(),
					"LEARN 3"
				);

				learned.p1Inv0.should.be( 8 );
				learned.p1Spells.should.be( 1 );
			});

			it( "LEARN caps the stock reward after paying the read-ahead tax", {
				final actions = [
					new Action( 3, Learn, 2, 1, 0, 0, 0, 2, 4, false, false )
				];
				final learned = getChild(
					createState( 9, 1, 0, 0, 0, actions ).getChildStates(),
					"LEARN 3"
				);

				learned.p1Inv0.should.be( 9 );
				learned.p1Inv1.should.be( 1 );
				totalInventory( learned ).should.be( 10 );
			});

			it( "LEARN still pays the tax when the learned spell has no stock", {
				final actions = [
					new Action( 3, Learn, 2, 1, 0, 0, 0, 2, 0, false, false )
				];
				final learned = getChild(
					createState( 3, 0, 0, 0, 0, actions ).getChildStates(),
					"LEARN 3"
				);

				learned.p1Inv0.should.be( 1 );
				learned.p1Spells.should.be( 1 );
			});

			it( "LEARN shifts later tome spells, deposits tax on earlier spells, and converts the learned spell", {
				final actions = [
					new Action( 1, Learn, 1, 0, 0, 0, 0, 0, 2, false, false ),
					new Action( 2, Learn, 1, 0, 0, 0, 0, 1, 0, false, false ),
					new Action( 3, Learn, -2, 1, 0, 0, 0, 2, 4, false, true ),
					new Action( 4, Learn, 0, 0, 1, 0, 0, 3, 1, false, false )
				];
				final learned = getChild(
					createState( 6, 0, 0, 0, 1, actions ).getChildStates(),
					"LEARN 3"
				);

				learned.actions.length.should.be( 4 );
				learned.p1Inv0.should.be( 8 );
				learned.p1Spells.should.be( 2 );

				final earlierStocked = findActionById( learned.actions, 1 );
				earlierStocked.actionType.should.equal( Learn );
				earlierStocked.tomeIndex.should.be( 0 );
				earlierStocked.taxCount.should.be( 3 );

				final earlierEmpty = findActionById( learned.actions, 2 );
				earlierEmpty.actionType.should.equal( Learn );
				earlierEmpty.tomeIndex.should.be( 1 );
				earlierEmpty.taxCount.should.be( 1 );

				final converted = findActionById( learned.actions, 3 );
				converted.actionType.should.equal( Cast );
				converted.tomeIndex.should.be( -1 );
				converted.taxCount.should.be( 0 );
				converted.castable.should.be( true );
				converted.repeatable.should.be( true );

				final later = findActionById( learned.actions, 4 );
				later.actionType.should.equal( Learn );
				later.tomeIndex.should.be( 2 );
				later.taxCount.should.be( 1 );
			});

			it( "allows a learned spell to be cast with zero tier-0 ingredients", {
				final actions = [
					new Action( 12, Learn, 2, 1, 0, 0, 0, 3, 0, false, false )
				];
				final learned = getChild(
					createState( 3, 0, 0, 0, 0, actions ).getChildStates(),
					"LEARN 12"
				);

				learned.p1Inv0.should.be( 0 );
				learned.p1Spells.should.be( 1 );

				final converted = findActionById( learned.actions, 12 );
				converted.actionType.should.equal( Cast );
				converted.tomeIndex.should.be( -1 );
				converted.castable.should.be( true );

				final castState = getChild( learned.getChildStates(), "CAST 12" );
				castState.p1Inv0.should.be( 2 );
				castState.p1Inv1.should.be( 1 );
				castState.p1Spells.should.be( 1 );
				findActionById( castState.actions, 12 ).castable.should.be( false );

				final rest = getChild( castState.getChildStates(), "REST" );
				findActionById( rest.actions, 12 ).castable.should.be( true );
			});

			it( "emits only one cast candidate for a non-repeatable spell", {
				final actions = [
					new Action( 78, Cast, 1, 0, 0, 0, 0, -1, 0, true, false )
				];
				final children = createState( 8, 0, 0, 0, 1, actions ).getChildStates();

				children.length.should.be( 2 );
				final castState = getChild( children, "CAST 78" );
				castState.p1Inv0.should.be( 9 );
				getChild( children, "WAIT" );
			});

			it( "emits every legal repetition count for a repeatable spell", {
				final actions = [
					new Action( 78, Cast, 1, 0, 0, 0, 0, -1, 0, true, true )
				];
				final children = createState( 8, 0, 0, 0, 1, actions ).getChildStates();

				children.length.should.be( 3 );
				getChild( children, "CAST 78" ).p1Inv0.should.be( 9 );
				getChild( children, "CAST 78 2" ).p1Inv0.should.be( 10 );
				getChild( children, "WAIT" );
			});

			it( "rejects a cast that would exceed the inventory limit", {
				final actions = [
					new Action( 78, Cast, 2, 0, 0, 0, 0, -1, 0, true, true )
				];
				final children = createState( 9, 0, 0, 0, 1, actions ).getChildStates();

				children.length.should.be( 1 );
				children[0].outputCommand().should.be( "WAIT" );
			});

		});

		describe( "State V2 endgame", {

			it( "is terminal at six potions for either player and at round 100", {
				createFullState( [3, 0, 0, 0], 0, 5, [3, 0, 0, 0], 0, 0, [], 0 ).isTerminal().should.be( false );
				createFullState( [3, 0, 0, 0], 0, 6, [3, 0, 0, 0], 0, 0, [], 0 ).isTerminal().should.be( true );
				createFullState( [3, 0, 0, 0], 0, 0, [3, 0, 0, 0], 0, 6, [], 0 ).isTerminal().should.be( true );
				createFullState( [3, 0, 0, 0], 0, 0, [3, 0, 0, 0], 0, 0, [], 99 ).isTerminal().should.be( false );
				createFullState( [3, 0, 0, 0], 0, 0, [3, 0, 0, 0], 0, 0, [], 100 ).isTerminal().should.be( true );
			});

			it( "final score counts only tier-1 and higher inventory", {
				final state = createFullState( [4, 3, 2, 1], 40, 0, [7, 2, 1, 3], 50, 0, [], 0 );

				state.p1FinalScore().should.be( 46 );
				state.p2FinalScore().should.be( 56 );
			});

			it( "scores a sixth brew by exact final margin including inventory bonus", {
				final winning = brewSixthChild( 0 );
				winning.isTerminal().should.be( true );
				winning.p1Potions.should.be( 6 );
				winning.round.should.be( 1 );
				winning.score.should.be( State.ENDGAME_WIN_BONUS + 1 );

				final drawn = brewSixthChild( 1 );
				drawn.isTerminal().should.be( true );
				drawn.score.should.be( 0.0 );

				final losing = brewSixthChild( 2 );
				losing.isTerminal().should.be( true );
				losing.score.should.be( -State.ENDGAME_WIN_BONUS - 1 );
			});

			it( "ranks a winning sixth brew above waiting and a losing sixth brew below waiting", {
				final winningBrew = brewSixthChild( 0 );
				final winningWait = getChild( brewSixthState( 0 ).getChildStates(), "WAIT" );
				( winningBrew.score > winningWait.score ).should.be( true );

				final losingBrew = brewSixthChild( 2 );
				final losingWait = getChild( brewSixthState( 2 ).getChildStates(), "WAIT" );
				( losingBrew.score < losingWait.score ).should.be( true );
			});

			it( "round 100 is terminal and applies final inventory scoring", {
				final state = createFullState( [1, 2, 1, 1], 10, 2, [0, 1, 0, 0], 12, 1, [], 99 );
				state.isTerminal().should.be( false );

				final child = getChild( state.getChildStates(), "WAIT" );
				child.round.should.be( 100 );
				child.isTerminal().should.be( true );
				child.p1FinalScore().should.be( 14 );
				child.p2FinalScore().should.be( 13 );
				child.score.should.be( State.ENDGAME_WIN_BONUS + 1 );
			});

			it( "does not generate children from a terminal state", {
				final actions = [
					new Action( 60, Brew, -1, 0, 0, 0, 10, 0, 0, false, false )
				];

				createFullState( [2, 0, 0, 0], 10, 6, [3, 0, 0, 0], 0, 0, actions, 0 ).getChildStates().length.should.be( 0 );
				createFullState( [2, 0, 0, 0], 10, 0, [3, 0, 0, 0], 0, 6, actions, 0 ).getChildStates().length.should.be( 0 );
				createFullState( [2, 0, 0, 0], 10, 0, [3, 0, 0, 0], 0, 0, actions, 100 ).getChildStates().length.should.be( 0 );
			});

			it( "beam search returns a winning sixth brew and stops at terminal", {
				final result = BeamSearch.search( brewSixthState( 0 ), 1000, Timer.stamp() + 5, 0 );
				result.outputCommand().should.be( "BREW 60" );
			});

			it( "beam search avoids a losing sixth brew", {
				final result = BeamSearch.search( brewSixthState( 2 ), 1000, Timer.stamp() + 5, 0 );
				result.outputCommand().should.be( "WAIT" );
			});

		});
	}

	static function createState( inv0:Int, inv1:Int, inv2:Int, inv3:Int, spells:Int, actions:Array<Action> ):State {
		return new State(
			inv0, inv1, inv2, inv3, 0, 0, spells,
			0, 0, 0, 0, 0, 0, 0,
			actions
		);
	}

	static function createFullState(
		p1Inv:Array<Int>, p1Score:Int, p1Potions:Int,
		p2Inv:Array<Int>, p2Score:Int, p2Potions:Int,
		actions:Array<Action>, round:Int
	):State {
		return new State(
			p1Inv[0], p1Inv[1], p1Inv[2], p1Inv[3], p1Score, p1Potions, 0,
			p2Inv[0], p2Inv[1], p2Inv[2], p2Inv[3], p2Score, p2Potions, 0,
			actions,
			0,
			round
		);
	}

	static function brewSixthState( p2Inv1:Int ):State {
		final actions = [
			new Action( 60, Brew, -1, 0, 0, 0, 10, 0, 0, false, false )
		];
		return createFullState( [5, 3, 2, 1], 40, 5, [6, p2Inv1, 2, 3], 50, 0, actions, 0 );
	}

	static function brewSixthChild( p2Inv1:Int ):State {
		return getChild( brewSixthState( p2Inv1 ).getChildStates(), "BREW 60" );
	}

	static function getChild( states:Array<State>, command:String ):State {
		for( state in states ) {
			if( state.command != null && state.command.output() == command ) return state;
		}
		throw 'Child state "$command" not found';
	}

	static function findActionById( actions:Array<Action>, actionId:Int ):Action {
		for( action in actions ) {
			if( action.actionId == actionId ) return action;
		}
		throw 'Action $actionId not found';
	}

	static function countActions( actions:Array<Action>, actionType:ActionType ):Int {
		var count = 0;
		for( action in actions ) {
			if( action.actionType == actionType ) count++;
		}
		return count;
	}

	static function totalInventory( state:State ):Int {
		return state.p1Inv0 + state.p1Inv1 + state.p1Inv2 + state.p1Inv3;
	}
}
