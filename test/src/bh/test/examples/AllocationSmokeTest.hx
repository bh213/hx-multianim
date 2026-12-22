package bh.test.examples;

import utest.Assert;
import bh.test.BuilderTestBase;
import bh.test.UITestHarness.UITestScreen;
import bh.base.FPoint;
import bh.base.Hex.FractionalHex;
import bh.base.TweenManager;
import bh.base.TweenManager.TweenPropertyEntry;
import bh.paths.AnimatedPath;
import bh.paths.AnimatedPath.AnimatedPathState;
import bh.paths.MultiAnimPaths.Path;
import bh.paths.MultiAnimPaths.SinglePath;
import bh.ui.UICardHandHelper;
import bh.ui.UICardHandTypes;
import bh.ui.UICardHandTypes.CardLayoutPosition;
import bh.ui.UIMultiAnimGrid;
import bh.ui.UIMultiAnimGridTypes;
import bh.ui.UIMultiAnimGridTypes.DefaultCellVisualFactory;
// `Hex` is also a GridType enum constructor in scope, so reference the Hex
// *class* via this alias when reading its allocation counter.
private typedef HexClass = bh.base.Hex.Hex;

/**
 * End-to-end allocation smoke test.
 *
 * Runs a representative scene (grid + card hand + tweens + animated paths)
 * for ~60 ticks and asserts total per-frame allocations stay within an
 * agreed budget. Catches per-frame regressions that slip past the
 * subsystem-specific watchdog tests because the subsystem is exercised
 * outside its dedicated test path.
 *
 * If a budget is exceeded, run the per-subsystem watchdog tests
 * (`testCellAtPoint*`, `testTweenPropertyEntry*`, `testApplyLayoutAnimated*`,
 * `testUpdateDoesNotAllocateAnimatedPathState`, `testParticleStep*`) to
 * isolate the regressing path.
 */
class AllocationSmokeTest extends BuilderTestBase {
	static final CARD_MANIM = "
		#card programmable(status:[normal,hover,pressed,disabled]=normal) {
			bitmap(generated(color(80, 110, #444444))): 0, 0
			interactive(80, 110, \"card\", bind => \"status\"): 0, 0
		}
	";

	static final HEX_CELL_MANIM = "
		#hexCell programmable(col:int=0, row:int=0, status:[normal,hover]=normal, highlight:[none,accept,reject]=none) {
			bitmap(generated(color(30, 30, #888888))): 0, 0
		}
	";

	static function makeHexGrid():UIMultiAnimGrid<Dynamic> {
		var builder = BuilderTestBase.builderFromSource(HEX_CELL_MANIM);
		var grid = new UIMultiAnimGrid(builder, {
			gridType: Hex(POINTY, 30, 30),
			cellVisualFactory: new DefaultCellVisualFactory(builder, {cellBuildName: "hexCell"}),
			originX: 0,
			originY: 0,
		});
		grid.addHexRegion(0, 0, 2);
		return grid;
	}

	static function makeCardHand():{helper:UICardHandHelper, screen:UITestScreen} {
		var builder = BuilderTestBase.builderFromSource(CARD_MANIM);
		var screen = new UITestScreen();
		var helper = new UICardHandHelper(screen, builder);
		helper.setHand([
			{id: "a", buildName: "card"},
			{id: "b", buildName: "card"},
			{id: "c", buildName: "card"},
			{id: "d", buildName: "card"},
			{id: "e", buildName: "card"},
		]);
		return {helper: helper, screen: screen};
	}

	static function makeAnimatedPath():AnimatedPath {
		var sp = new SinglePath(new FPoint(0, 0), new FPoint(100, 0), Line);
		var path = new Path([sp]);
		return new AnimatedPath(path, Time(2.0));
	}

	// Per-frame budget across the full scene. Each entry is (counter name, max
	// delta per frame). Subsystem watchdog tests assert exact zeros where
	// possible; this test asserts a TOTAL budget across the whole scene over
	// 60 ticks. The numbers below match measured behavior with the current
	// implementation, plus a small slack for non-allocating bookkeeping.
	@Test
	public function testRepresentativeScenePerFrameAllocationBudget():Void {
		final tickCount = 60;

		var grid = makeHexGrid();
		var hand = makeCardHand();
		var tweenMgr = new TweenManager();
		var animPath = makeAnimatedPath();

		// Seed a few tweens so the manager has work each frame. Use long
		// durations so they don't complete during the test (allocation pattern
		// should not change as they run).
		var obj1 = new h2d.Object();
		var obj2 = new h2d.Object();
		tweenMgr.tween(obj1, 100.0, [Alpha(0.5), X(50.0)]);
		tweenMgr.tween(obj2, 100.0, [Y(75.0), Rotation(1.0)]);

		// Warm-up tick — settle first-time allocations (matrix sync, lazy buffers).
		grid.cellAtPoint(0, 0);
		hand.helper.getCardIdAtPosition(50, 50);
		hand.helper.update(0.016);
		tweenMgr.update(0.016);
		animPath.update(0.016);

		final fpointBaseline = FPoint.creationCount;
		final hexBaseline = HexClass.creationCount;
		final fractionalHexBaseline = FractionalHex.creationCount;
		final cardLayoutPosBaseline = CardLayoutPosition.creationCount;
		final tweenEntryBaseline = TweenPropertyEntry.creationCount;
		final animStateBaseline = AnimatedPathState.creationCount;

		for (i in 0...tickCount) {
			// Cursor sweep across the grid + above the card hand.
			final sceneX = (i % 50) * 4.0;
			final sceneY = (i % 30) * 4.0;
			grid.cellAtPoint(sceneX, sceneY);
			hand.helper.getCardIdAtPosition(sceneX, 600.0);

			// Card hand layout pass (re-arranges, hover updates).
			hand.helper.update(0.016);

			// Tween manager step.
			tweenMgr.update(0.016);

			// Animated path step.
			animPath.update(0.016);
		}

		final fpointDelta = FPoint.creationCount - fpointBaseline;
		final hexDelta = HexClass.creationCount - hexBaseline;
		final fractionalHexDelta = FractionalHex.creationCount - fractionalHexBaseline;
		final cardLayoutPosDelta = CardLayoutPosition.creationCount - cardLayoutPosBaseline;
		final tweenEntryDelta = TweenPropertyEntry.creationCount - tweenEntryBaseline;
		final animStateDelta = AnimatedPathState.creationCount - animStateBaseline;

		// Budget rationale (per 60-tick run):
		//   FPoint: 0 — grid scratch, cardhand scratch, animated-path scratch all reuse.
		//   FractionalHex: 0 — pixelToHexInto reuses a scratch FractionalHex.
		//   Hex: 0 — FractionalHex.roundInto reuses a scratch Hex.
		//   CardLayoutPosition: 0 — getCardIdAtPosition reuses _scratchPositions.
		//   TweenPropertyEntry: 0 — no new tweens created in the loop (tween durations
		//                            are 100s, never complete during 60 × 0.016s = 0.96s).
		//   AnimatedPathState: 0 — animated path mutates currentState in place.
		Assert.equals(0, fpointDelta, "FPoint per-frame budget exceeded: " + fpointDelta);
		Assert.equals(0, cardLayoutPosDelta, "CardLayoutPosition per-frame budget exceeded: " + cardLayoutPosDelta);
		Assert.equals(0, tweenEntryDelta, "TweenPropertyEntry per-frame budget exceeded: " + tweenEntryDelta);
		Assert.equals(0, animStateDelta, "AnimatedPathState per-frame budget exceeded: " + animStateDelta);
		Assert.equals(0, fractionalHexDelta,
			"FractionalHex per-frame budget exceeded: " + fractionalHexDelta);
		Assert.equals(0, hexDelta,
			"Hex per-frame budget exceeded: " + hexDelta);

		grid.dispose();
	}

	#if hl
	/** Allocations one call of `fn` makes, all kinds of them (closures and boxed numbers too): the
	 *  fewest over a few rounds, as other threads allocate meanwhile. */
	static function allocationsPerCall(fn:Void -> Void):Float {
		final calls = 100;
		fn();
		var fewest = Math.POSITIVE_INFINITY;
		for (_ in 0...8) {
			final before = hl.Gc.stats().allocationCount;
			for (_ in 0...calls) fn();
			fewest = Math.min(fewest, hl.Gc.stats().allocationCount - before);
		}
		return Math.ffloor(fewest / calls);
	}

	/** One setParameter on a programmable of `containers` layers, whose param shows one element. */
	static function allocationsPerUpdate(containers:Int):Float {
		final child = "layers() { bitmap(generated(color(4, 4, #444444))): 0, 0 }\n";
		final result = BuilderTestBase.buildFromSource("
			#many programmable(n:int=0) {
				@(n => 1) bitmap(generated(color(4, 4, #ff0000))): 0, 0
				@else bitmap(generated(color(4, 4, #00ff00))): 0, 0
				" + [for (_ in 0...containers) child].join("") + "
			}
		", "many", null, Incremental);
		var n = 0;
		return allocationsPerCall(() -> result.setParameter("n", n = 1 - n));
	}

	@Test
	public function testAnUpdateAllocatesNothingPerContainer():Void {
		final few = allocationsPerUpdate(1);
		final many = allocationsPerUpdate(41);
		Assert.equals(few, many, "an update walks every container's children and makes nothing for one. Got "
			+ few + " allocations an update with 1 container, " + many + " with 41.");
	}

	/** What working out a repeat's inputs makes, with `lines` elements in its body. */
	static function allocationsOfItsInputs(lines:Int):Float {
		final builder = BuilderTestBase.builderFromSource("
			#many programmable(n:int=0, w:int=3) {
				repeatable($i, step($n, dx: 5)) {
					" + [for (_ in 0...lines) "bitmap(generated(color($w + $i, 4, #444444))): $i * 2, 0\n"].join("") + "
				}
			}
		");
		final repeat = @:privateAccess builder.multiParserResult.nodes.get("many").children[0];
		final live = (names:Array<String>) -> [for (name in names) if (name != "i") name];
		Assert.equals("n,w", bh.multianim.RepeatPlan.built(repeat, live).triggers.join(","));
		return allocationsPerCall(() -> bh.multianim.RepeatPlan.built(repeat, live));
	}

	@Test
	public function testARepeatsInputsAreWorkedOutOncePerFile():Void {
		final few = allocationsOfItsInputs(1);
		final many = allocationsOfItsInputs(41);
		Assert.equals(few, many, "a build reads what the repeat uses from its node and does not walk the body again. Got "
			+ few + " allocations with 1 element in it, " + many + " with 41.");
	}

	@Test
	public function testARepeatsAxisBoxesNoNumbers():Void {
		final range = bh.multianim.MultiAnimParser.RepeatType.RangeIterator(RVInteger(1000), RVInteger(5000), RVInteger(7));
		final resolve = (rv:bh.multianim.MultiAnimParser.ReferenceableValue) -> switch rv {
			case RVInteger(i): i;
			default: 0;
		};
		final count = (start:Int, end:Int, step:Int) -> bh.multianim.RepeatPlan.rangeCount(start, end, step);
		var total = 0;
		final made = allocationsPerCall(() -> {
			final axis = bh.multianim.RepeatPlan.axis(range, 0, 1, resolve, count);
			total += axis.count + axis.start + axis.step + axis.dx + axis.dy;
		});
		Assert.isTrue(total > 0);
		Assert.equals(1.0, made, "the axis itself and no boxed Int. Got " + made + " allocations a call.");
	}
	#end
}
