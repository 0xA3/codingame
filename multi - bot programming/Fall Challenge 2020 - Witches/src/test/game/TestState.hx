package test.game;

import game.data.Action;
import game.data.Action.ActionType;
import game.data.State;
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

				children.length.should.be( 1 );
				children[0].outputCommand().should.be( "CAST 78" );
				children[0].p1Inv0.should.be( 9 );
			});

			it( "emits every legal repetition count for a repeatable spell", {
				final actions = [
					new Action( 78, Cast, 1, 0, 0, 0, 0, -1, 0, true, true )
				];
				final children = createState( 8, 0, 0, 0, 1, actions ).getChildStates();

				children.length.should.be( 2 );
				children[0].outputCommand().should.be( "CAST 78" );
				children[1].outputCommand().should.be( "CAST 78 2" );
				children[1].p1Inv0.should.be( 10 );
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
	}

	static function createState( inv0:Int, inv1:Int, inv2:Int, inv3:Int, spells:Int, actions:Array<Action> ):State {
		return new State(
			inv0, inv1, inv2, inv3, 0, 0, spells,
			0, 0, 0, 0, 0, 0, 0,
			actions
		);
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
