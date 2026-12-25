import CodinGame.print;
import CodinGame.printErr;
import CodinGame.readline;
import Std.int;
import Std.parseInt;

function main() {

	final l = parseInt( readline() );
	final h = parseInt( readline() );
	final t = readline();
	final rows = [for( i in 0...h ) readline()];

	final result = process( l, h, t, rows );
	print( result );
}

function process( l:Int, h:Int, t:String, rows:Array<String> ) {

	return "";
}
