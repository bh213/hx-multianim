package bh.test.examples;

import utest.Assert;
import bh.test.BuilderTestBase;
import bh.test.UITestHarness.UITestScreen;
import bh.ui.UICardHandHelper;
import bh.ui.UICardHandLayout;
import bh.ui.UICardHandTypes;
import bh.ui.UIInteractiveWrapper;
import bh.base.MAObject;
import bh.paths.MultiAnimPaths.Path;
import bh.paths.MultiAnimPaths.SinglePath;
import bh.base.FPoint;

/**
 * Unit tests for UICardHandLayout math, UICardHandTypes enums,
 * and UICardHandHelper orchestration (setHand, drawCard, discardCard, etc.).
 */
class CardHandOrchestratorTest extends BuilderTestBase {
	// ==================== Helpers ====================

	/** Create a horizontal line path from (0,0) to (400,0). */
	static function createHorizontalPath():Path {
		var sp = new SinglePath(new FPoint(0, 0), new FPoint(400, 0), Line);
		return new Path([sp]);
	}

	/** Create an arc-like path (bezier) for more interesting layout. */
	static function createArcPath():Path {
		var sp = new SinglePath(new FPoint(0, 0), new FPoint(200, 0), Line);
		return new Path([sp]);
	}

	// ==================== Fan Layout ====================

	@Test
	public function testFanLayoutZeroCards():Void {
		var result = UICardHandLayout.computeFanLayout(0, 400.0, 500.0, 300.0, 30.0, -1, 20.0, 1.2, 3.0);
		Assert.equals(0, result.length);
	}

	@Test
	public function testFanLayoutSingleCard():Void {
		var result = UICardHandLayout.computeFanLayout(1, 400.0, 500.0, 300.0, 30.0, -1, 20.0, 1.2, 3.0);
		Assert.equals(1, result.length);
		// Single card centered, no rotation
		Assert.floatEquals(400.0, result[0].x);
		Assert.floatEquals(500.0, result[0].y);
		Assert.floatEquals(0.0, result[0].rotation);
		Assert.floatEquals(1.0, result[0].scale);
	}

	@Test
	public function testFanLayoutMultipleCards():Void {
		var result = UICardHandLayout.computeFanLayout(5, 400.0, 500.0, 300.0, 30.0, -1, 20.0, 1.2, 3.0);
		Assert.equals(5, result.length);

		// Cards should be roughly symmetric around anchorX
		// First card should be to the left, last to the right
		Assert.isTrue(result[0].x < result[4].x);

		// Middle card should be roughly centered
		var midX = result[2].x;
		Assert.isTrue(Math.abs(midX - 400.0) < 5.0);
	}

	@Test
	public function testFanLayoutHoverScale():Void {
		var result = UICardHandLayout.computeFanLayout(5, 400.0, 500.0, 300.0, 30.0, 2, 20.0, 1.5, 3.0);
		// Hovered card (index 2) should have scale 1.5
		Assert.floatEquals(1.5, result[2].scale);
		// Non-hovered should have scale 1.0
		Assert.floatEquals(1.0, result[0].scale);
		Assert.floatEquals(1.0, result[4].scale);
	}

	@Test
	public function testFanLayoutSingleCardHover():Void {
		var result = UICardHandLayout.computeFanLayout(1, 400.0, 500.0, 300.0, 30.0, 0, 20.0, 1.3, 3.0);
		Assert.equals(1, result.length);
		Assert.floatEquals(1.3, result[0].scale);
		// Hovered single card should pop up
		Assert.isTrue(result[0].y < 500.0);
	}

	@Test
	public function testFanLayoutNeighborSpread():Void {
		// With neighbor spread, cards adjacent to hover should be pushed apart
		var noHover = UICardHandLayout.computeFanLayout(5, 400.0, 500.0, 300.0, 30.0, -1, 20.0, 1.2, 3.0);
		var withHover = UICardHandLayout.computeFanLayout(5, 400.0, 500.0, 300.0, 30.0, 2, 20.0, 1.2, 5.0);

		// Card 1 (left neighbor of hover) should be pushed further left
		Assert.isTrue(withHover[1].x < noHover[1].x || withHover[1].rotation < noHover[1].rotation);
		// Card 3 (right neighbor of hover) should be pushed further right
		Assert.isTrue(withHover[3].x > noHover[3].x || withHover[3].rotation > noHover[3].rotation);
	}

	@Test
	public function testFanLayoutNormals():Void {
		var result = UICardHandLayout.computeFanLayout(3, 400.0, 500.0, 300.0, 30.0, -1, 20.0, 1.2, 3.0);
		// Normals should point roughly upward (negative Y)
		for (pos in result) {
			Assert.isTrue(pos.normalY < 0.0);
		}
	}

	@Test
	public function testFanLayoutHoverPopsAlongTheCardsUpAxis():Void {
		// A card off the middle leans with the fan: it pops along its own up axis, out from the
		// fan's centre, not across toward the middle of the hand
		var base = UICardHandLayout.computeFanLayout(5, 400.0, 500.0, 300.0, 30.0, -1, 20.0, 1.0, 0.0);
		var hovered = UICardHandLayout.computeFanLayout(5, 400.0, 500.0, 300.0, 30.0, 4, 20.0, 1.0, 0.0);
		final r = hovered[4].rotation;
		Assert.isTrue(r > 0.0, "precondition: the rightmost card leans right");
		Assert.floatEquals(Math.sin(r) * 20.0, hovered[4].x - base[4].x, "pop along the card's up axis (x)");
		Assert.floatEquals(-Math.cos(r) * 20.0, hovered[4].y - base[4].y, "pop along the card's up axis (y)");
		Assert.floatEquals(Math.sin(r), hovered[4].normalX, "the normal is the card's up axis (x)");
		Assert.floatEquals(-Math.cos(r), hovered[4].normalY, "the normal is the card's up axis (y)");
	}

	// ==================== Linear Layout ====================

	@Test
	public function testLinearLayoutZeroCards():Void {
		var result = UICardHandLayout.computeLinearLayout(0, 400.0, 500.0, 80.0, 10.0, 800.0, -1, 20.0, 1.2, 10.0);
		Assert.equals(0, result.length);
	}

	@Test
	public function testLinearLayoutSingleCard():Void {
		var result = UICardHandLayout.computeLinearLayout(1, 400.0, 500.0, 80.0, 10.0, 800.0, -1, 20.0, 1.2, 10.0);
		Assert.equals(1, result.length);
		Assert.floatEquals(400.0, result[0].x);
		Assert.floatEquals(500.0, result[0].y);
		Assert.floatEquals(0.0, result[0].rotation); // Linear: no rotation
	}

	@Test
	public function testLinearLayoutSpacing():Void {
		var result = UICardHandLayout.computeLinearLayout(3, 400.0, 500.0, 80.0, 10.0, 800.0, -1, 20.0, 1.2, 10.0);
		Assert.equals(3, result.length);
		// Cards should be evenly spaced
		var step = result[1].x - result[0].x;
		var step2 = result[2].x - result[1].x;
		Assert.floatEquals(step, step2);
		// All at same Y (no hover)
		Assert.floatEquals(500.0, result[0].y);
		Assert.floatEquals(500.0, result[1].y);
		Assert.floatEquals(500.0, result[2].y);
		// No rotation in linear mode
		Assert.floatEquals(0.0, result[0].rotation);
	}

	@Test
	public function testLinearLayoutCompression():Void {
		// 10 cards * 80 width + 9 * 10 spacing = 890 > maxWidth 400
		var result = UICardHandLayout.computeLinearLayout(10, 400.0, 500.0, 80.0, 10.0, 400.0, -1, 20.0, 1.2, 10.0);
		Assert.equals(10, result.length);
		// Total span should be within maxWidth
		var totalSpan = result[9].x - result[0].x;
		Assert.isTrue(totalSpan <= 400.0);
	}

	@Test
	public function testLinearLayoutHoverPop():Void {
		var result = UICardHandLayout.computeLinearLayout(5, 400.0, 500.0, 80.0, 10.0, 800.0, 2, 30.0, 1.5, 10.0);
		// Hovered card should pop up (lower Y)
		Assert.isTrue(result[2].y < 500.0);
		Assert.floatEquals(1.5, result[2].scale);
		// Non-hovered at normal Y
		Assert.floatEquals(500.0, result[0].y);
	}

	// ==================== Path Layout ====================

	@Test
	public function testPathLayoutZeroCards():Void {
		var path = createHorizontalPath();
		var result = UICardHandLayout.computePathLayout(0, path, EvenRate, Straight, -1, 20.0, 1.2, 0.05);
		Assert.equals(0, result.length);
	}

	@Test
	public function testPathLayoutSingleCard():Void {
		var path = createHorizontalPath();
		var result = UICardHandLayout.computePathLayout(1, path, EvenRate, Straight, -1, 20.0, 1.2, 0.05);
		Assert.equals(1, result.length);
		// Single card at midpoint (rate=0.5) of path
		Assert.floatEquals(200.0, result[0].x);
		Assert.floatEquals(0.0, result[0].y);
	}

	@Test
	public function testPathLayoutEvenRate():Void {
		var path = createHorizontalPath(); // (0,0) to (400,0)
		var result = UICardHandLayout.computePathLayout(3, path, EvenRate, Straight, -1, 20.0, 1.2, 0.05);
		Assert.equals(3, result.length);
		// Rate 0, 0.5, 1.0 → X = 0, 200, 400
		Assert.floatEquals(0.0, result[0].x);
		Assert.floatEquals(200.0, result[1].x);
		Assert.floatEquals(400.0, result[2].x);
	}

	@Test
	public function testPathLayoutEvenArcLength():Void {
		var path = createHorizontalPath();
		var result = UICardHandLayout.computePathLayout(3, path, EvenArcLength, Straight, -1, 20.0, 1.2, 0.05);
		Assert.equals(3, result.length);
		// On a straight line, arc-length spacing = rate spacing
		Assert.floatEquals(0.0, result[0].x);
		Assert.floatEquals(400.0, result[2].x);
	}

	@Test
	public function testPathLayoutStraightOrientation():Void {
		var path = createHorizontalPath();
		var result = UICardHandLayout.computePathLayout(3, path, EvenRate, Straight, -1, 20.0, 1.2, 0.05);
		// Straight orientation: all rotations = 0
		for (pos in result) {
			Assert.floatEquals(0.0, pos.rotation);
		}
	}

	@Test
	public function testPathLayoutTangentOrientation():Void {
		var path = createHorizontalPath(); // horizontal line, tangent = 0
		var result = UICardHandLayout.computePathLayout(3, path, EvenRate, Tangent, -1, 20.0, 1.2, 0.05);
		// Tangent of horizontal line is 0 radians
		for (pos in result) {
			Assert.floatEquals(0.0, pos.rotation);
		}
	}

	@Test
	public function testPathLayoutTangentClamped():Void {
		var path = createHorizontalPath();
		var result = UICardHandLayout.computePathLayout(3, path, EvenRate, TangentClamped(10.0), -1, 20.0, 1.2, 0.05);
		// On horizontal line, tangent is 0, so clamping doesn't change anything
		for (pos in result) {
			Assert.isTrue(Math.abs(pos.rotation) <= 10.0 * Math.PI / 180.0 + 0.001);
		}
	}

	@Test
	public function testPathLayoutHoverPop():Void {
		var path = createHorizontalPath();
		var result = UICardHandLayout.computePathLayout(3, path, EvenRate, Straight, 1, 30.0, 1.5, 0.05);
		// Hovered card at index 1 should have scale 1.5
		Assert.floatEquals(1.5, result[1].scale);
		Assert.floatEquals(1.0, result[0].scale);
	}

	@Test
	public function testPathLayoutHoverPopsUpOnALeftToRightPath():Void {
		// A hand drawn left to right: the hovered card rises (y up is negative), as in the fan
		// and linear layouts
		var path = createHorizontalPath();
		var result = UICardHandLayout.computePathLayout(3, path, EvenRate, Straight, 1, 30.0, 1.5, 0.05);
		Assert.floatEquals(-30.0, result[1].y, "the hovered card pops up by hoverPopDistance");
		Assert.isTrue(result[1].normalY < 0.0, "its normal points up");
	}

	@Test
	public function testPathLayoutHoverPopsAlongTheCardsUpAxisOnASlope():Void {
		// With Tangent orientation a card leans with the path: it pops along its own up axis
		var path = new Path([new SinglePath(new FPoint(0, 0), new FPoint(400, -200), Line)]);
		var base = UICardHandLayout.computePathLayout(3, path, EvenRate, Tangent, -1, 30.0, 1.0, 0.0);
		var hovered = UICardHandLayout.computePathLayout(3, path, EvenRate, Tangent, 1, 30.0, 1.0, 0.0);
		final r = hovered[1].rotation;
		Assert.floatEquals(Math.sin(r) * 30.0, hovered[1].x - base[1].x, "pop along the card's up axis (x)");
		Assert.floatEquals(-Math.cos(r) * 30.0, hovered[1].y - base[1].y, "pop along the card's up axis (y)");
	}

	@Test
	public function testPathLayoutUsesAllocationFreePointLookup():Void {
		var path = new CountingPath([new SinglePath(new FPoint(0, 0), new FPoint(400, 0), Line)]);
		CountingPath.getPointCalls = 0;
		CountingPath.getPointIntoCalls = 0;

		UICardHandLayout.computePathLayout(10, path, EvenRate, Straight, -1, 20.0, 1.2, 0.05);

		Assert.equals(0, CountingPath.getPointCalls,
			"computePathLayout (EvenRate) must use getPointInto (scratch) instead of getPoint (allocates FPoint per call)");
		Assert.isTrue(CountingPath.getPointIntoCalls > 0,
			"computePathLayout should have invoked getPointInto at least once");
	}

	@Test
	public function testPathLayoutEvenArcLengthUsesAllocationFreePointLookup():Void {
		var path = new CountingPath([new SinglePath(new FPoint(0, 0), new FPoint(400, 0), Line)]);
		CountingPath.getPointCalls = 0;
		CountingPath.getPointIntoCalls = 0;

		UICardHandLayout.computePathLayout(10, path, EvenArcLength, Straight, -1, 20.0, 1.2, 0.05);

		Assert.equals(0, CountingPath.getPointCalls,
			"computePathLayout (EvenArcLength) must use getPointInto in the arc-length sampling loop (was allocating ~101 FPoints per call)");
		Assert.isTrue(CountingPath.getPointIntoCalls > 0,
			"computePathLayout should have invoked getPointInto at least once");
	}

	// computePathLayout fires every layout pass — hover, drag, draw, discard. The
	// internal scratch arrays (sampleRates/sampleLengths in computeEvenArcLengthRates;
	// rates and adjustedRates in computePathLayout) are pure work buffers that callers
	// never see. HL is single-threaded, so they should be reused across calls — same
	// pattern as `_scratch:FPoint`. Allocating fresh arrays per call wastes 4 array
	// allocations (~200 Float entries) every layout pass.
	@Test
	public function testPathLayoutReusesScratchArraysAcrossCalls():Void {
		var path = createHorizontalPath();

		// Warm-up call: lazily populates the scratches if implementation does that.
		UICardHandLayout.computePathLayout(5, path, EvenArcLength, Straight, 2, 20.0, 1.2, 0.05);
		final allocatedAfterWarmup = UICardHandLayout.scratchArrayAllocationCount;

		// Subsequent calls must not allocate fresh internal scratch arrays.
		for (i in 0...4)
			UICardHandLayout.computePathLayout(5, path, EvenArcLength, Straight, i % 5, 20.0, 1.2, 0.05);

		final delta = UICardHandLayout.scratchArrayAllocationCount - allocatedAfterWarmup;
		Assert.equals(0, delta,
			"computePathLayout must reuse internal scratch arrays (sampleRates, sampleLengths, rates, adjustedRates) "
			+ "across calls — they fire every hover/drag/layout pass and allocate ~200 Float entries each. "
			+ "Allocated " + delta + " new scratches across 4 follow-up calls.");
	}

	// ==================== CardHandTypes Enums ====================

	@Test
	public function testCardStateEnum():Void {
		var states:Array<CardState> = [InHand, Hovered, Dragging, Targeting, Animating, Disabled];
		Assert.equals(6, states.length);
		// Verify pattern matching
		for (s in states) {
			var name = switch (s) {
				case InHand: "inhand";
				case Hovered: "hovered";
				case Dragging: "dragging";
				case Targeting: "targeting";
				case Animating: "animating";
				case Disabled: "disabled";
			};
			Assert.notNull(name);
		}
	}

	@Test
	public function testTargetingResultEnum():Void {
		var t1 = TargetZone("zone1");
		var t2 = NoTarget;

		switch (t1) {
			case TargetZone(id): Assert.equals("zone1", id);
			default: Assert.fail("Expected TargetZone");
		}
		switch (t2) {
			case NoTarget: Assert.isTrue(true);
			default: Assert.fail("Expected NoTarget");
		}
	}

	@Test
	public function testCardHandEventEnum():Void {
		var events:Array<CardHandEvent> = [
			CardPlayed("c1", TargetZone("z1")),
			CardPlayed("c2", NoTarget),
			CardCombined("c1", "c2"),
			CardHoverStart("c1"),
			CardHoverEnd("c1"),
			CardDragStart("c1"),
			CardDragEnd("c1"),
			DrawAnimComplete("c1"),
			DiscardAnimComplete("c1"),
		];
		Assert.equals(9, events.length);

		// Verify first event
		switch (events[0]) {
			case CardPlayed(cardId, target):
				Assert.equals("c1", cardId);
				switch (target) {
					case TargetZone(id): Assert.equals("z1", id);
					default: Assert.fail("Expected TargetZone");
				}
			default:
				Assert.fail("Expected CardPlayed");
		}
	}

	@Test
	public function testHandLayoutModeEnum():Void {
		var modes:Array<HandLayoutMode> = [Fan, Linear, PathLayout];
		Assert.equals(3, modes.length);
	}

	@Test
	public function testPathDistributionEnum():Void {
		var dists:Array<PathDistribution> = [EvenArcLength, EvenRate];
		Assert.equals(2, dists.length);
	}

	@Test
	public function testPathOrientationEnum():Void {
		var straight = PathOrientation.Straight;
		var tangent = PathOrientation.Tangent;
		var clamped = PathOrientation.TangentClamped(15.0);

		switch (clamped) {
			case TangentClamped(maxDeg):
				Assert.floatEquals(15.0, maxDeg);
			default:
				Assert.fail("Expected TangentClamped");
		}
		Assert.notNull(straight);
		Assert.notNull(tangent);
	}

	// ==================== Helpers for Orchestration Tests ====================

	static final CARD_MANIM = "
		#card programmable(status:[normal,hover,pressed,disabled]=normal) {
			bitmap(generated(color(80, 110, #444444))): 0, 0
			interactive(80, 110, \"card\", bind => \"status\"): 0, 0
		}
	";

	/** Create a UICardHandHelper with minimal config for testing. */
	static function createHelper(?config:CardHandConfig):{helper:UICardHandHelper, screen:UITestScreen} {
		var builder = BuilderTestBase.builderFromSource(CARD_MANIM);
		var screen = new UITestScreen();
		var helper = new UICardHandHelper(screen, builder, config);
		return {helper: helper, screen: screen};
	}

	/** Create a simple card descriptor. */
	static function desc(id:String):CardDescriptor {
		return {id: id, buildName: "card"};
	}

	// ==================== setHand ====================

	@Test
	public function testSetHandAddsCards():Void {
		var h = createHelper();
		h.helper.setHand([desc("a"), desc("b"), desc("c")]);
		Assert.equals(3, h.helper.getCardCount());
		Assert.equals(3, h.helper.getCardIds().length);
	}

	@Test
	public function testSetHandReplacesExisting():Void {
		var h = createHelper();
		h.helper.setHand([desc("a"), desc("b"), desc("c")]);
		Assert.equals(3, h.helper.getCardCount());
		h.helper.setHand([desc("x"), desc("y")]);
		Assert.equals(2, h.helper.getCardCount());
	}

	// ==================== drawCard / discardCard ====================

	@Test
	public function testDrawCardIncrementsCount():Void {
		var h = createHelper();
		h.helper.setHand([desc("a"), desc("b")]);
		h.helper.drawCard(desc("c"));
		Assert.equals(3, h.helper.getCardCount());
	}

	@Test
	public function testDiscardCardDecrementsCount():Void {
		var h = createHelper();
		h.helper.setHand([desc("a"), desc("b"), desc("c")]);
		h.helper.discardCard("b");
		Assert.equals(2, h.helper.getCardCount());
	}

	@Test
	public function testDiscardUnknownIdSafe():Void {
		var h = createHelper();
		h.helper.setHand([desc("a"), desc("b")]);
		h.helper.discardCard("nonexistent");
		Assert.equals(2, h.helper.getCardCount());
	}

	// ==================== updateCardParams / setCardEnabled ====================

	@Test
	public function testUpdateCardParams():Void {
		var h = createHelper();
		h.helper.setHand([desc("a")]);
		// Card should exist before update
		Assert.notNull(h.helper.getCardResult("a"));
		// Update the card's status parameter
		h.helper.updateCardParams("a", ["status" => "hover"]);
		// Card should still exist and be retrievable after param update
		Assert.notNull(h.helper.getCardResult("a"));
		Assert.equals(1, h.helper.getCardCount());
	}

	@Test
	public function testSetCardEnabledFalse():Void {
		var h = createHelper();
		h.helper.setHand([desc("a")]);
		h.helper.setCardEnabled("a", false);
		// Card should still exist
		Assert.equals(1, h.helper.getCardCount());
		Assert.notNull(h.helper.getCardResult("a"));
	}

	@Test
	public function testSetCardEnabledTrue():Void {
		var h = createHelper();
		h.helper.setHand([desc("a")]);
		h.helper.setCardEnabled("a", false);
		h.helper.setCardEnabled("a", true);
		Assert.notNull(h.helper.getCardResult("a"));
	}

	// ==================== getCardResult ====================

	@Test
	public function testGetCardResultReturnsResult():Void {
		var h = createHelper();
		h.helper.setHand([desc("a")]);
		Assert.notNull(h.helper.getCardResult("a"));
	}

	@Test
	public function testGetCardResultUnknownNull():Void {
		var h = createHelper();
		h.helper.setHand([desc("a")]);
		Assert.isNull(h.helper.getCardResult("missing"));
	}

	// ==================== onCardBuilt callback ====================

	@Test
	public function testOnCardBuiltCallback():Void {
		var counter = 0;
		var config:CardHandConfig = {
			onCardBuilt: function(cardId, result, container) {
				counter++;
			}
		};
		var h = createHelper(config);
		h.helper.setHand([desc("a"), desc("b"), desc("c")]);
		Assert.equals(3, counter);
	}

	// ==================== canDragCard callback ====================

	@Test
	public function testCanDragCardVeto():Void {
		var h = createHelper();
		h.helper.setHand([desc("a"), desc("b")]);
		h.helper.canDragCard = function(cardId) { return cardId != "a"; };
		Assert.notNull(h.helper.canDragCard);
		// Verify the veto callback returns expected values
		Assert.isFalse(h.helper.canDragCard("a"));
		Assert.isTrue(h.helper.canDragCard("b"));
	}

	// ==================== drawCard at index ====================

	@Test
	public function testDrawCardAtIndex():Void {
		var h = createHelper();
		h.helper.setHand([desc("a"), desc("b")]);
		h.helper.drawCard(desc("c"), 0);
		var ids = h.helper.getCardIds();
		Assert.equals(3, ids.length);
		Assert.equals("c", ids[0]);
	}

	// ==================== dispose ====================

	@Test
	public function testDispose():Void {
		var h = createHelper();
		h.helper.setHand([desc("a"), desc("b"), desc("c")]);
		h.helper.dispose();
		Assert.equals(0, h.helper.getCardCount());
	}

	// ==================== getCardIds order ====================

	@Test
	public function testGetCardIdsOrder():Void {
		var h = createHelper();
		h.helper.setHand([desc("a"), desc("b"), desc("c")]);
		var ids = h.helper.getCardIds();
		Assert.equals("a", ids[0]);
		Assert.equals("b", ids[1]);
		Assert.equals("c", ids[2]);
	}

	// ==================== Path name validation at construction ====================

	@Test
	public function testInvalidDrawPathNameThrows():Void {
		Assert.exception(() -> createHelper({drawPathName: "nonExistentPath"}), String,
			e -> e == 'CardHandHelper: drawPathName "nonExistentPath" not found in .manim');
	}

	@Test
	public function testInvalidDiscardPathNameThrows():Void {
		Assert.exception(() -> createHelper({discardPathName: "nonExistentPath"}), String,
			e -> e == 'CardHandHelper: discardPathName "nonExistentPath" not found in .manim');
	}

	@Test
	public function testInvalidReturnPathNameThrows():Void {
		Assert.exception(() -> createHelper({returnPathName: "nonExistentPath"}), String,
			e -> e == 'CardHandHelper: returnPathName "nonExistentPath" not found in .manim');
	}

	@Test
	public function testInvalidRearrangePathNameThrows():Void {
		Assert.exception(() -> createHelper({rearrangePathName: "nonExistentPath"}), String,
			e -> e == 'CardHandHelper: rearrangePathName "nonExistentPath" not found in .manim');
	}

	@Test
	public function testNullPathNamesAllowed():Void {
		// null path names should not throw (instant snap behavior)
		var h = createHelper({drawPathName: null, discardPathName: null, returnPathName: null, rearrangePathName: null});
		Assert.notNull(h.helper);
	}

	// ==================== canPlayCard targeting result reuse ====================

	// While dragging a card over the same target, updateDrag fires every frame and
	// hands a TargetingResult to canPlayCard. TargetZone carries a String arg, so a
	// fresh enum is allocated per frame unless the result is cached. When the target
	// id does not change frame-to-frame, the same TargetZone instance must be reused.
	@Test
	public function testDragReusesTargetingResultAcrossFramesForSameTarget():Void {
		var h = createHelper();
		h.helper.setHand([desc("a")]);

		var captured:Array<TargetingResult> = [];
		h.helper.canPlayCard = function(cardId, target) {
			captured.push(target);
			return true;
		};

		@:privateAccess {
			var entry = h.helper.cards[0];
			h.helper.draggedEntry = entry;
			h.helper.isTargeting = false;
			h.helper.currentTargetId = "zoneA";
			// Cursor well below the targeting threshold (anchorY 680 - threshold 100 = 580)
			// so updateDrag stays in the normal-drag branch and preserves currentTargetId
			// instead of re-running highlight detection.
			h.helper.cursorY = 100000;
			h.helper.sceneCursorY = 100000;

			h.helper.updateDrag();
			h.helper.updateDrag();
			h.helper.updateDrag();
		}

		Assert.equals(3, captured.length);
		// HL == on a parameterized enum is reference identity. Same target id every
		// frame must yield the same cached instance, not three fresh allocations.
		Assert.isTrue(captured[0] == captured[1],
			"TargetZone result must be cached and reused across frames with an unchanged target id (got a fresh allocation)");
		Assert.isTrue(captured[1] == captured[2],
			"TargetZone result must be cached and reused across frames with an unchanged target id (got a fresh allocation)");
		switch captured[0] {
			case TargetZone(id): Assert.equals("zoneA", id);
			default: Assert.fail("Expected TargetZone");
		}
	}

	// ==================== The arrow's colour is this move's ====================

	static final ARROW_CARD_MANIM = "
		#card programmable(status:[normal,hover,pressed,disabled]=normal) {
			bitmap(generated(color(80, 110, #444444))): 0, 0
			interactive(80, 110, \"card\", bind => \"status\"): 0, 0
		}
		paths {
			#arrowPath path { lineTo(400, 0) }
		}
		#segment programmable(valid:bool=false) {
			bitmap(generated(color(10, 4, #FFFFFF))): 0, 0
		}
		#head programmable(valid:bool=false) {
			bitmap(generated(color(12, 8, #FF0000))): 0, 0
		}
	";

	// A card dragged in one move from empty Mat onto a target it can be played on must draw the
	// green arrow on that move: canPlayCard is asked about the target under the cursor before the
	// arrow is drawn, not after it (the arrow was a move behind, red over a good target until the
	// pointer moved again).
	@Test
	public function testArrowIsGreenOnTheMoveThatReachesAPlayableTarget():Void {
		var builder = BuilderTestBase.builderFromSource(ARROW_CARD_MANIM);
		var helper = new UICardHandHelper(new UITestScreen(), builder,
			{arrowSegmentName: "segment", arrowHeadName: "head", arrowPathName: "arrowPath"});
		helper.setHand([desc("a")]);
		var foe = new MAObject(MAInteractive(50, 50, "foe", null), false);
		foe.setPosition(300, 50);
		helper.registerTargetInteractive(new UIInteractiveWrapper(foe, null));
		helper.canPlayCard = (cardId, target) -> switch target {
			case TargetZone(_): true;
			default: false;
		};

		@:privateAccess {
			helper.draggedEntry = helper.cards[0];
			// Over nothing, above the targeting threshold: the arrow is red.
			helper.cursorX = helper.sceneCursorX = 100;
			helper.cursorY = helper.sceneCursorY = 100;
			helper.updateDrag();
			Assert.isFalse(helper.targeting.currentValid, "over nothing the arrow is red");
			// One move onto the foe: green on this move, not the next.
			helper.cursorX = helper.sceneCursorX = 320;
			helper.cursorY = helper.sceneCursorY = 70;
			helper.updateDrag();
			Assert.equals("foe", helper.currentTargetId);
			Assert.isTrue(helper.targeting.currentValid, "the arrow must be green on the move that reaches a playable target");
			Assert.isTrue(helper.targeting.headValid.object.visible, "the green head shows on that move");
		}
	}

	// ==================== Bug: discardCard missing CardHoverEnd ====================

	@Test
	public function testDiscardHoveredCardEmitsHoverEnd():Void {
		// Bug: When a hovered card is discarded, CardHoverEnd is never emitted.
		// The hoveredEntry is cleared before the event fires.
		var h = createHelper();
		h.helper.setHand([desc("a"), desc("b"), desc("c")]);

		var events:Array<CardHandEvent> = [];
		h.helper.onCardEvent = function(e) { events.push(e); };

		// Simulate hover by using @:privateAccess to set hoveredEntry
		@:privateAccess {
			var entry = h.helper.cards[1]; // card "b"
			h.helper.setHoveredEntry(entry);
		}

		// Verify hover started
		var hasHoverStart = false;
		for (e in events) {
			switch (e) {
				case CardHoverStart(id):
					if (id == "b") hasHoverStart = true;
				default:
			}
		}
		Assert.isTrue(hasHoverStart, "CardHoverStart should have been emitted");
		events.resize(0);

		// Discard the hovered card
		h.helper.discardCard("b");

		// Check that CardHoverEnd was emitted
		var hasHoverEnd = false;
		for (e in events) {
			switch (e) {
				case CardHoverEnd(id):
					if (id == "b") hasHoverEnd = true;
				default:
			}
		}
		Assert.isTrue(hasHoverEnd, "CardHoverEnd should be emitted when discarding a hovered card");
	}
}

/** Test subclass that counts getPoint vs getPointInto calls, used to verify that
 *  hot paths (card layout, targeting) avoid per-call FPoint allocation. */
class CountingPath extends Path {
	public static var getPointCalls:Int = 0;
	public static var getPointIntoCalls:Int = 0;

	public function new(singlePaths:Array<SinglePath>) {
		super(singlePaths);
	}

	override public function getPoint(rate:Float):FPoint {
		getPointCalls++;
		return super.getPoint(rate);
	}

	override public function getPointInto(rate:Float, out:FPoint):Void {
		getPointIntoCalls++;
		super.getPointInto(rate, out);
	}
}
