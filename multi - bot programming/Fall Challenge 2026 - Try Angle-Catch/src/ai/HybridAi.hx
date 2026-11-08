package ai;

import ai.MoveSearch.SearchMove;

/**
 * Greedy plan plus a simulator-guided movement pass for small armies.
 * Spawning (the economy) is left to the analytic planner; the simulator only
 * replaces the movement part when it predicts a strictly better position.
 */
class HybridAi {

	static inline final WINDOW_UNITS = 45;
	static inline final IMPROVE_MARGIN = 40.0;

	final greedy:Ai = new Ai();

	public function new() {}

	public function process( board:Board, scores:Array<Int> ):String {
		final baseline = greedy.process( board, scores );
		final sim = Sim.fromBoard( board );
		if( sim.countUnits( 0 ) > WINDOW_UNITS ) return baseline;

		final moves:Array<SearchMove> = [];
		final others:Array<String> = [];
		for( task in baseline.split( ";" )) {
			final s = StringTools.trim( task );
			if( s.length == 0 ) continue;
			final parts = s.split( " " );
			if( parts[0] == "MOVE" && parts.length >= 4 ) {
				moves.push( new SearchMove( Std.parseInt( parts[1] ), Std.parseInt( parts[2] ), Std.parseInt( parts[3] )));
			} else {
				others.push( s );
			}
		}

		final baselineSim = sim.clone();
		for( move in moves ) baselineSim.applyMove( 0, move.from, move.next, move.amount );
		final searcher = new MoveSearch( baselineSim, moves );
		final baselineValue = searcher.evaluate( baselineSim );

		if( TimeBudget.expired()) return baseline;
		final improved = searcher.optimize();
		var improvedSim = sim.clone();
		for( move in improved ) improvedSim.applyMove( 0, move.from, move.next, move.amount );
		final improvedValue = searcher.evaluate( improvedSim );

		if( improvedValue <= baselineValue + IMPROVE_MARGIN ) return baseline;

		final output:Array<String> = [for( move in improved ) move.toString()];
		for( other in others ) output.push( other );
		#if botdebug
		CodinGame.printErr( 'hybrid: baseline $baselineValue -> improved $improvedValue' );
		#end
		return output.join( ";" );
	}
}
