package ai.versions;

import CodinGame.printErr;
import xa3.math.Pos;

class Ai1 {

	public var aiId = "Ai1";
	final outputs:Array<String> = [];

	var dimension = 0;
	var positions:Array<Array<Pos>> = [];
	var colorPos = Pos.NO_POS;

	var turn = 1;

	public function new() { }

	public function setGlobalInputs( dimension:Int, positions:Array<Array<Pos>> ) {
		this.dimension = dimension;
		this.positions = positions;
		colorPos = positions[0][0];
	}

	public function setInputs() {
		outputs.splice( 0, outputs.length );
	}

	public function process() {
		var nextX = colorPos.x + 1;
		var nextY = colorPos.y;
		if( nextX >= dimension ) {
			nextX = 0;
			nextY++;
		}

		turn++;

		return '${colorPos.x} ${colorPos.y}';
	}
}