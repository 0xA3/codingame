package ai.model;

class Triangle {

	public final id:Int;
	public final a:Node;
	public final b:Node;
	public final c:Node;

	public var owner:Int;
	public var meCanCapture:Bool;
	public var oppCanCapture:Bool;

	public function new( id:Int, a:Node, b:Node, c:Node, owner:Int, meCanCapture:Bool, oppCanCapture:Bool ) {
		this.id = id;
		this.a = a;
		this.b = b;
		this.c = c;
		this.owner = owner;
		this.meCanCapture = meCanCapture;
		this.oppCanCapture = oppCanCapture;
	}

	public function corners():Array<Node> return [a, b, c];

	public function hasNode( node:Node ) return a == node || b == node || c == node;

	public function isNeutral() return owner == -1;

	public function canBeTakenBy( me:Int ) {
		if( owner == me ) return false;
		return me == 0 ? meCanCapture : oppCanCapture;
	}

	public function toString() return 'tri $id ${a.id} ${b.id} ${c.id} owner $owner';
}
