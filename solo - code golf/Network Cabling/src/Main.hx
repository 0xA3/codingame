import CodinGame.print;
import CodinGame.printErr;
import CodinGame.readline;
import Std.int;
import Std.parseInt;

using Lambda;

function main() {

	final n = parseInt( readline() );
	final xPositions = [];
	final yPositions = [];
	for( i in 0...n ) {
		final inputs = readline().split(' ');
		xPositions.push( parseInt( inputs[0] ) ?? 0 );
		yPositions.push( parseInt( inputs[1] ) ?? 0 );
	}
	final result = process( xPositions, yPositions );
	print( result );
}

function process( xPositions:Array<Int>, yPositions:Array<Int> ) {

	final xBounds = getBounds( xPositions );
	final median = getMedian( yPositions );
	final centerLength = xBounds.max * 1.0 - xBounds.min;
	final totalCablesLength = yPositions.fold(( v, sum ) -> sum + abs( v * 1.0 - median ), centerLength );
	// trace( xPositions.map( v -> Std.string( v )) );
	// trace( yPositions.map( v -> Std.string( v )) );
	// trace( 'xBounds ${xBounds.min} ${xBounds.max}  median $median  centerLength $centerLength  totalCablesLength $totalCablesLength  total ${centerLength + totalCablesLength}' );

	#if cxx
	return untyped __cpp__( "std::to_string((long long)({0}))", totalCablesLength );
	#else
	return Std.string( totalCablesLength );
	#end
}

function getBounds( values:Array<Int> ) {
	
	var min = values[0];
	var max = values[0];

	for( v in values ) {
		if( v < min ) min = v;
		if( v > max ) max = v;
	}
	return { min: min, max: max }
}

function getMedian( values:Array<Int> ) {
	values.sort(( a, b ) -> a < b ? -1 : 1 );
	final length = values.length;
	final half = int( length / 2 );
	if( length % 2 == 1 ) return values[half];
	else {
		final v1 = values[half - 1];
		final v2 = values[half];
		// trace( 'half $half  v1 $v1  v2 $v2' );
		return v1 + int(( v2 * 1.0 - v1 ) / 2 );
	}
}

function abs( v:Float ) return v >= 0 ? v : -v;
