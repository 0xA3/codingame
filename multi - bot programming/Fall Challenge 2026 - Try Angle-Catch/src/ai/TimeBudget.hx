package ai;

/** Shared wall-clock budget for one turn, used to keep the search inside the
 *  CodinGame response time even on dense maps.
 */
class TimeBudget {

	public static var deadline:Float = 0;

	public static function start( milliseconds:Int ) {
		deadline = haxe.Timer.stamp() + milliseconds / 1000.0;
	}

	public static function expired():Bool {
		return haxe.Timer.stamp() > deadline;
	}

	public static function remaining():Float {
		return deadline - haxe.Timer.stamp();
	}
}
