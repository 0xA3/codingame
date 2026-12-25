import CodinGame.print;
import CodinGame.printErr;
import CodinGame.readline;
import Std.int;
import Std.parseInt;

using Main;

function main() {

	final l = parseInt( readline() );
	final h = parseInt( readline() );
	final t = readline();
	final rows = [for( i in 0...h ) readline()];

	final result = process( l, h, t, rows );
	print( result );
}

function process( l:Int, h:Int, t:String, rows:Array<String> ) {
	final alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ?";

	final outputRows = [for( row in 0...h ) []];
	for( i in 0...t.length ) {
		final upperCaseChar = t.charAt( i ).toUpperCase();
		final char = alphabet.indexOf( upperCaseChar ) != -1 ? upperCaseChar : "?";
		final index = alphabet.indexOf( char );

		for( row in 0...h ) {
			if( index != -1 ) {
				outputRows[row].push( rows[ row ].substr( index * l, l ) );
			} else {
				for( row in 0...h ) {
					outputRows[row].push( String.fromCharCode( 32 ).repeat( l ) );
				}
			}
		}
	}

	return outputRows.map( columns -> columns.join( "" ) ).join( "\n" );
}

function repeat( str:String, count:Int ) {
	final result = [];
	for( i in 0...count ) {
		result.push( str );
	}
	return result.join( "" );
}
