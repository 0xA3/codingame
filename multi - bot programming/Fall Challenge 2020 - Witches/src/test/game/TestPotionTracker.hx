package test.game;

import game.data.PotionTracker;
using buddy.Should;

class TestPotionTracker extends buddy.BuddySuite {

	public function new() {

		describe( "PotionTracker", {

			it( "counts at most one potion per turn from each score increase", {
				final tracker = new PotionTracker();

				tracker.update( 0, 0 );
				tracker.p1Potions.should.be( 0 );
				tracker.p2Potions.should.be( 0 );

				tracker.update( 10, 0 );
				tracker.p1Potions.should.be( 1 );
				tracker.p2Potions.should.be( 0 );

				tracker.update( 10, 12 );
				tracker.p1Potions.should.be( 1 );
				tracker.p2Potions.should.be( 1 );

				tracker.update( 25, 12 );
				tracker.p1Potions.should.be( 2 );
				tracker.p2Potions.should.be( 1 );

				tracker.update( 25, 12 );
				tracker.p1Potions.should.be( 2 );
				tracker.p2Potions.should.be( 1 );
			});

		});
	}
}
