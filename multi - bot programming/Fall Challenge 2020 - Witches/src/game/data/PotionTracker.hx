package game.data;

class PotionTracker {
	
	public var p1Potions(default, null) = 0;
	public var p2Potions(default, null) = 0;
	
	var previousP1Score = 0;
	var previousP2Score = 0;
	
	public function new() {
	}
	
	public function update( p1Score:Int, p2Score:Int ) {
		if( p1Score > previousP1Score ) p1Potions++;
		if( p2Score > previousP2Score ) p2Potions++;
		
		previousP1Score = p1Score;
		previousP2Score = p2Score;
	}
}
