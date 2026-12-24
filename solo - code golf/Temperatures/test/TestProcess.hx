package test;

import CodinGame.printErr;
import Std.parseInt;
import test.Readline.initReadline;
import test.Readline.readline;

using StringTools;
using buddy.Should;

@:access(Main)
class TestProcess extends buddy.BuddySuite {

	public function new() {

	describe( "Test process", {
		it( "Simple test case", Main.process( simpleTestCase ).should.be( 1 ));
		it( "Only negative numbers", Main.process( onlyNegativeNumbers ).should.be( -5 ));
		it( "Choose the right temperature", Main.process( chooseTheRightTemperature ).should.be( 5 ));
		it( "Choose the right temperature 2", Main.process( chooseTheRightTemperature_2 ).should.be( 5 ));
		it( "Complex test case", Main.process( complexTestCase ).should.be( 2 ));
		it( "No temperature", Main.process( noTemperature ).should.be( 0 ));
	});
	}

	static function parseInput( input:String ) {
		initReadline( input );

		final n = parseInt( readline() );
		final inputs = readline().split(" ");
		final temperatures = [for( input in inputs ) if( input != "" ) parseInt( input )];
		return temperatures;
	}

	static function parseResult( input:String ) {
		return input.replace( "\t", "" ).replace( "\r", "" );
	}

	final simpleTestCase = parseInput(
		"5
		1 -2 -8 4 5"
	);
	
	final onlyNegativeNumbers = parseInput(
		"3
		-12 -5 -137"
	);
	
	final chooseTheRightTemperature = parseInput(
		"6
		42 -5 12 21 5 24"
	);
	
	final chooseTheRightTemperature_2 = parseInput(
		"6
		42 5 12 21 -5 24"
	);
	
	final complexTestCase = parseInput(
		"10
		-5 -4 -2 12 -40 4 2 18 11 5"
	);
	
	final noTemperature = parseInput(
		"0"
	);
}