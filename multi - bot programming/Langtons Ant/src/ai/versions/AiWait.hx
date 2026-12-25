package ai.versions;

import CodinGame.printErr;

class AiWait {

	public var aiId = "AiWait";
	final outputs:Array<String> = [];
	
	var turn = 1;

	public function new() { }

	public function setGlobalInputs() {
	}

	public function setInputs() {
		
		outputs.splice( 0, outputs.length );
	}

	public function process() {

		turn++;

		return "0 0";
	}
}