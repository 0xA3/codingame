import CodinGame.print;
import CodinGame.printErr;
import CodinGame.readline;
import Std.int;
import Std.parseInt;

function main() {

	final n = parseInt( readline() );
	final inputs = readline().split(" ");
	final temperatures = [for( input in inputs ) if( input != "" ) parseInt( input ) ?? 0];

	final result = process( temperatures );
	print( result );
}

function process( temperatures:Array<Int> ) {
	var minDelta = 10000;
	var min = 0;
	
	for( temperature in temperatures ) {
		final delta = abs( temperature );
		printErr( 'temperatur $temperature, delta $delta' );
		if( delta < minDelta ){
			minDelta = delta;
			min = temperature;
		} else if( delta == minDelta ) {
			if( temperature > 0 ) min = temperature;
		}
	}
	
	return min;
}

function abs( v:Int  ) return v > 0 ? v : -v;
