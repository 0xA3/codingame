package ai;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
#end

class BuildDate {

	macro public static function get():ExprOf<String> {
		return Context.makeExpr( Date.now().toString(), Context.currentPos());
	}

	macro public static function comment():ExprOf<String> {
		return Context.makeExpr( "// Build date " + Date.now().toString(), Context.currentPos());
	}
}
