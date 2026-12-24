package test;

import CodinGame.printErr;

using StringTools;

class Readline {
	
	static var lineCounter = 0;
	static var inputLines:Array<String>;
	
	public static function initReadline( input:String ) {
		lineCounter = 0;
		inputLines = input.replace( "\t", "" ).replace( "\r", "" ).split( "\n" );
		// printErr( inputLines.join( "\n" ) );
	}
	
	public static function readline() {
		if( inputLines.length <= lineCounter ) return ""; // throw( 'Error: trying to read line $lineCounter of ${inputLines.length}' );
		return inputLines[lineCounter++];
	}
}