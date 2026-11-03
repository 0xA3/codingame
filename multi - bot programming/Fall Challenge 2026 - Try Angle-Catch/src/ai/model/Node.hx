package ai.model;

using StringTools;

class Node {

	public final id:Int;
	public final x:Int;
	public final y:Int;
	public final neighbors:Array<Node> = [];

	public var my:Int = 0;
	public var opp:Int = 0;

	public function new( id:Int, x:Int, y:Int ) {
		this.id = id;
		this.x = x;
		this.y = y;
	}

	public function link( other:Node ) {
		if( neighbors.indexOf( other ) == -1 ) neighbors.push( other );
		if( other.neighbors.indexOf( this ) == -1 ) other.neighbors.push( this );
	}

	public function totalUnits() return my + opp;
	public function isFree() return my == 0 && opp == 0;

	public function toString() return 'node $id ($x,$y) my $my opp $opp';
}
