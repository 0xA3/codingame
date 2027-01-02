package mcts.tree;

import CodinGame.printErr;
import haxe.ds.GenericStack;
import mcts.montecarlo.State;
import mcts.montecarlo.StatePool;

class NodePool {
	
	final statePool:StatePool;

	public final pool = new GenericStack<Node>();
	public var length = 0;

	public function new( statePool:StatePool ) {
		this.statePool = statePool;
	}

	public function get( state:State, ?parent:Node ) {
		if( pool.isEmpty() ) {
			return new Node( state, [], parent );
		
		} else {
			final node = pool.pop();
			node.parent = parent == null ? Node.NO_NODE : parent;
			node.isInPool = false;
			node.state = state;
			length--;
			return node;
		}
	}

	public function recycle( node:Node ) {
		// printErr( 'recycle Node Node ${node.id} | state ${node.state.id}  lengths $length | ${statePool.length}' );
		if( node.isInPool ) {
			printErr( 'Error: Node ${node.id} is already in pool.' );
			throw 'Error: Node ${node.id} is already in pool.';
		}
		
		statePool.recycle( node.state );
		node.state = State.NO_STATE;

		if( node.parent != Node.NO_NODE ) node.parent.children.remove( node );

		if( node.children.length > 0 ) for( child in node.children ) child.parent = Node.NO_NODE;
		node.children.splice( 0, node.children.length );
		
		node.parent = Node.NO_NODE;
		pool.add( node );
		node.isInPool = true;
		
		length++;
	}

	public function recycleBranch( node:Node, depth = 0 ) {
		// printErr( 'recycleBranch Node ${node.id} | state ${node.state.id}  lengths $length | ${statePool.length}' );
		if( node.isInPool ) {
			printErr( 'Error: Node ${node.id} is already in pool.' );
			throw 'Error: Node ${node.id} is already in pool.';
		}
		
		statePool.recycle( node.state );
		node.state = State.NO_STATE;

		if( depth == 0 && node.parent != Node.NO_NODE ) node.parent.children.remove( node );
		pool.add( node );

		for( child in node.children ) {
			child.parent = Node.NO_NODE;
			recycleBranch( child, depth + 1 );
		}
		node.children.splice( 0, node.children.length );
		
		node.parent = Node.NO_NODE;
		node.isInPool = true;
		
		length++;
	}

	public function recycleChildren( node:Node, ?except:Node ) {
		final children = node.children.copy();
		for( child in children ) if( child != except ) recycleBranch( child, 0 );
	}
}