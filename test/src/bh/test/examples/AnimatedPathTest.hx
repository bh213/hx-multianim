package bh.test.examples;

import utest.Assert;
import bh.test.BuilderTestBase;
import bh.paths.AnimatedPath;
import bh.paths.AnimatedPath.AnimatedPathState;
import bh.paths.AnimatedPath.AnimatedPathMode;
import bh.paths.AnimatedPath.CustomCurveBinding;
import bh.paths.MultiAnimPaths.Path;
import bh.paths.MultiAnimPaths.SinglePath;
import bh.paths.Curve;
import bh.base.FPoint;

/**
 * Unit tests for AnimatedPath:
 * time/distance modes, seek, reset, events, curves, loops, pingPong, color.
 * Also builder integration tests for createAnimatedPath/createProjectilePath.
 */
class AnimatedPathTest extends BuilderTestBase {
	// ==================== Helpers ====================

	/** Create a straight-line path from (0,0) to (100,0), length = 100. */
	static function createLinePath():Path {
		var sp = new SinglePath(new FPoint(0, 0), new FPoint(100, 0), Line);
		return new Path([sp]);
	}

	/** Create a straight-line path from (0,0) to (0,200), length = 200. */
	static function createVerticalPath():Path {
		var sp = new SinglePath(new FPoint(0, 0), new FPoint(0, 200), Line);
		return new Path([sp]);
	}

	/** Create a simple linear curve (identity: getValue(t) = t). */
	static function createLinearCurve():ICurve {
		return new Curve(null, Linear);
	}

	// ==================== PingPong reversed-cycle consistency ====================

	@Test
	public function testPingPongDistanceModeSpeedCurveFollowsPathPosition():Void {
		// The speed curve maps PATH RATE -> speed multiplier, exactly like the
		// scale/alpha/rotation slots, which are all evaluated at the mirrored
		// (position) rate during reversed cycles. The speed curve must follow the
		// same convention: entering the reversed cycle at path position ~1.0 must
		// use the multiplier at rate ~1.0, not the multiplier at forward progress ~0.
		var path = createLinePath(); // 100 px
		var ap = new AnimatedPath(path, Distance(100.0));
		ap.pingPong = true;
		// Asymmetric speed curve: 0.5 at rate 0 -> 1.0 at rate 1.
		ap.addCurveSegment(Speed, 0.0, new Curve([{time: 0.0, value: 0.5}, {time: 1.0, value: 1.0}], null, null));

		// Drive to the end of the forward cycle (100 px at avg <1.0 multiplier).
		var state = ap.update(0.0001);
		var guard = 0;
		while (state.cycle == 0 && guard < 10000) {
			state = ap.update(0.016);
			guard++;
		}
		Assert.equals(1, state.cycle, "sanity: reached the reversed cycle");

		// One small step into the reversed cycle: the object sits near path
		// position 1.0, where the multiplier is ~1.0 -> speed ~100 px/s.
		state = ap.update(0.001);
		Assert.isTrue(state.speed > 75.0,
			'speed at the start of the reversed cycle must reflect the curve at path position ~1.0 (multiplier ~1.0, speed ~100); got ' + state.speed + ' — evaluating at forward progress ~0 gives ~50');
	}

	@Test
	public function testPingPongEventFiresAtPathPositionInReversedCycle():Void {
		// An event registered at rate R marks a POSITION on the path. In a
		// reversed cycle the object passes position R when its mirrored progress
		// reaches R — the event state must carry position ≈ R and the event must
		// fire at the matching time, not simply when forward progress hits R.
		var path = createLinePath(); // (0,0) -> (100,0), 100 px
		var ap = new AnimatedPath(path, Time(1.0));
		ap.pingPong = true;
		ap.addEvent(0.75, "mark");

		var positions:Array<Float> = [];
		var times:Array<Float> = [];
		var elapsed = 0.0;
		ap.onEvent = (name, state) -> {
			if (name == "mark") {
				positions.push(state.position.x);
				times.push(elapsed);
			}
		};

		final step = 0.01;
		while (elapsed < 2.0) {
			elapsed += step;
			ap.update(step);
		}

		Assert.equals(2, positions.length, 'event at 0.75 must fire once per pass over 2 passes; fired ' + positions.length + ' times');
		if (positions.length == 2) {
			// Forward cycle: fires at position 75 around t=0.75.
			Assert.floatEquals(75.0, positions[0], 2.0, 'forward-cycle event must fire at position 75, got ' + positions[0]);
			// Reversed cycle: the object starts at 100 and moves back — it passes
			// position 75 at ~25% of the cycle (t ≈ 1.25), not at 75% (t ≈ 1.75).
			Assert.floatEquals(75.0, positions[1], 2.0, 'reversed-cycle event must fire AT path position 75, got ' + positions[1]);
			Assert.isTrue(times[1] < 1.5,
				'reversed-cycle event at path position 75 must fire when the object passes it (~t=1.25), got t=' + times[1]);
		}
	}

	@Test
	public function testPingPongEndpointEventFiresOncePerPass():Void {
		// VFX-29: an event at an endpoint fires as a leg reaches it, and the leg that
		// turns back from there does not fire it again. Three passes over 0..100:
		// forward (start fires the 0.0 event, end the 1.0 one), back (reaches 0.0),
		// forward again (reaches 1.0).
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		ap.pingPong = true;
		ap.addEvent(0.0, "atStart");
		ap.addEvent(1.0, "atEnd");
		final fired:Array<String> = [];
		ap.onEvent = (name, state) -> if (name == "atStart" || name == "atEnd") fired.push(name + "@" + state.cycle);
		var elapsed = 0.0;
		while (elapsed < 3.05) {
			elapsed += 0.01;
			ap.update(0.01);
		}
		Assert.equals("atStart@0,atEnd@0,atStart@1,atEnd@2", fired.join(","), "each endpoint once per pass, never at the turnaround");
	}

	@Test
	public function testPingPongEndpointEventInDistanceMode():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Distance(100.0));
		ap.pingPong = true;
		ap.addEvent(1.0, "atEnd");
		var count = 0;
		ap.onEvent = (name, _) -> if (name == "atEnd") count++;
		for (_ in 0...205) ap.update(0.01); // two passes: there and back, a little past
		Assert.equals(1, count, "the far end is reached once in a there-and-back");
	}

	@Test
	public function testCycleStartEventCarriesNewCycleState():Void {
		// cycleStart announces the START of the new cycle: its state must carry
		// the new cycle index and the new cycle's starting position — not the
		// end state of the cycle that just finished.
		var path = createLinePath(); // (0,0) -> (100,0)
		var ap = new AnimatedPath(path, Time(0.5));
		ap.loop = true; // plain loop: every cycle starts at position 0

		var startCycles:Array<Int> = [];
		var startPositions:Array<Float> = [];
		ap.onEvent = (name, state) -> {
			if (name == "cycleStart") {
				startCycles.push(state.cycle);
				startPositions.push(state.position.x);
			}
		};

		var elapsed = 0.0;
		final step = 0.01;
		while (elapsed < 0.7) {
			elapsed += step;
			ap.update(step);
		}

		Assert.equals(1, startCycles.length, 'expected exactly one cycleStart in 0.7s of a 0.5s loop; got ' + startCycles.length);
		if (startCycles.length == 1) {
			Assert.equals(1, startCycles[0], 'cycleStart must carry the NEW cycle index (1), got ' + startCycles[0]);
			Assert.isTrue(startPositions[0] < 10.0,
				'cycleStart of a loop must carry the new cycle\'s start position (~0), got ' + startPositions[0] + ' — the previous cycle\'s end state is 100');
		}
	}

	// ==================== Construction ====================

	@Test
	public function testConstructionTimeMode():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		Assert.notNull(ap);
		Assert.floatEquals(100.0, ap.path.totalLength);
	}

	@Test
	public function testConstructionDistanceMode():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Distance(50.0));
		Assert.notNull(ap);
	}

	@Test
	public function testZeroLengthPathAnimatesInPlace():Void {
		// A zero-length path (start == end — what Stretch(p, p) produces) is a valid path: the
		// object stays at that point for the whole duration while its curves play.
		var sp = new SinglePath(new FPoint(5, 7), new FPoint(5, 7), Line);
		var threw:Null<Dynamic> = null;
		try {
			var ap = new AnimatedPath(new Path([sp]), Time(1.0));
			ap.addCurveSegment(Scale, 0.0, createLinearCurve());
			var state = ap.update(0.5);
			Assert.floatEquals(5.0, state.position.x, null, "a zero-length path stays at its point");
			Assert.floatEquals(7.0, state.position.y, null, "a zero-length path stays at its point");
			Assert.floatEquals(0.5, state.scale, null, "curves still play along a zero-length path");
			Assert.isFalse(state.done, "a zero-length path still runs its duration");
			state = ap.update(0.5);
			Assert.isTrue(state.done);
			Assert.floatEquals(5.0, state.position.x);
		} catch (e:Dynamic) {
			threw = e;
		}
		Assert.isNull(threw, 'a zero-length path must animate in place, got: $threw');
	}

	@Test
	public function testZeroLengthPathDistanceModeCompletesOnFirstUpdate():Void {
		// Distance mode has no distance to cover — it ends at once instead of never.
		var sp = new SinglePath(new FPoint(5, 7), new FPoint(5, 7), Line);
		var threw:Null<Dynamic> = null;
		try {
			var ap = new AnimatedPath(new Path([sp]), Distance(100.0));
			var state = ap.update(0.016);
			Assert.isTrue(state.done, "a zero-length distance-mode path is covered at once");
			Assert.floatEquals(5.0, state.position.x);
			Assert.floatEquals(7.0, state.position.y);
		} catch (e:Dynamic) {
			threw = e;
		}
		Assert.isNull(threw, 'a zero-length distance-mode path must not throw, got: $threw');
	}

	@Test
	public function testPathWithoutSegmentsThrowsAtConstruction():Void {
		// A path with nothing to follow (no segments) still fails where it is created.
		var threw = false;
		try {
			new AnimatedPath(new Path([]), Time(1.0));
		} catch (e:Dynamic) {
			threw = true;
		}
		Assert.isTrue(threw, "an AnimatedPath over a path without segments must throw at construction");
	}

	@Test
	public function testZeroLengthPathPointsAreItsPoint():Void {
		// Path lookups on a zero-length path return its point — no NaN, no "rate out of range".
		var sp = new SinglePath(new FPoint(5, 7), new FPoint(5, 7), Line);
		var threw:Null<Dynamic> = null;
		try {
			var path = new Path([sp]);
			for (rate in [0.0, 0.5, 1.0]) {
				var p = path.getPoint(rate);
				Assert.floatEquals(5.0, p.x, null, 'getPoint($rate).x');
				Assert.floatEquals(7.0, p.y, null, 'getPoint($rate).y');
				Assert.isFalse(Math.isNaN(path.getTangentAngle(rate)), 'getTangentAngle($rate) must not be NaN');
			}
		} catch (e:Dynamic) {
			threw = e;
		}
		Assert.isNull(threw, 'getPoint on a zero-length path must not throw, got: $threw');
	}

	@Test
	public function testLeadingZeroLengthSegmentHasNoNaNStart():Void {
		// lineTo(0, 0) first: a zero-length segment ahead of the real one must not make the
		// start position NaN (0 / 0 local rate).
		var zero = new SinglePath(new FPoint(0, 0), new FPoint(0, 0), Line);
		var line = new SinglePath(new FPoint(0, 0), new FPoint(0, 100), Line);
		var path = new Path([zero, line]);
		var start = path.getPoint(0.0);
		Assert.isFalse(Math.isNaN(start.x) || Math.isNaN(start.y), 'start of the path must not be NaN, got (' + start.x + ', ' + start.y + ')');
		Assert.floatEquals(0.0, start.y);
		Assert.floatEquals(Math.PI / 2, path.getTangentAngle(0.0), null, "tangent at the start follows the first real segment (down)");
		Assert.floatEquals(50.0, path.getPoint(0.5).y);
		var ap = new AnimatedPath(path, Time(1.0));
		var state = ap.seek(0.0);
		Assert.isFalse(Math.isNaN(state.position.x), "AnimatedPath start position must not be NaN");
	}

	// ==================== Seek ====================

	@Test
	public function testSeekAtStart():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		var state = ap.seek(0.0);
		Assert.floatEquals(0.0, state.position.x);
		Assert.floatEquals(0.0, state.position.y);
		Assert.floatEquals(0.0, state.rate);
		Assert.isFalse(state.done);
	}

	@Test
	public function testSeekAtEnd():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		var state = ap.seek(1.0);
		Assert.floatEquals(100.0, state.position.x);
		Assert.floatEquals(0.0, state.position.y);
		Assert.floatEquals(1.0, state.rate);
	}

	@Test
	public function testSeekAtMidpoint():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		var state = ap.seek(0.5);
		Assert.floatEquals(50.0, state.position.x);
		Assert.floatEquals(0.5, state.rate);
	}

	@Test
	public function testSeekDoesNotFireEvents():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		ap.addEvent(0.5, "halfway");
		var eventFired = false;
		ap.onEvent = function(name, state) {
			if (name == "halfway") eventFired = true;
		};
		ap.seek(0.6); // past the event
		Assert.isFalse(eventFired);
	}

	// ==================== Time Mode Update ====================

	@Test
	public function testTimeModeProgressionLinear():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));

		var state = ap.update(0.5);
		Assert.floatEquals(0.5, state.rate);
		Assert.floatEquals(50.0, state.position.x);
		Assert.isFalse(state.done);
	}

	@Test
	public function testTimeModeCompletion():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));

		ap.update(0.5);
		var state = ap.update(0.5);
		Assert.floatEquals(1.0, state.rate);
		Assert.floatEquals(100.0, state.position.x);
		Assert.isTrue(state.done);
	}

	@Test
	public function testTimeModeOvershoot():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));

		var state = ap.update(2.0); // overshoot
		Assert.isTrue(state.done);
		Assert.floatEquals(100.0, state.position.x);
	}

	@Test
	public function testTimeModeZeroDtIgnored():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));

		var state = ap.update(0.0);
		// Zero dt should not advance
		Assert.isFalse(state.done);
	}

	// ==================== Distance Mode Update ====================

	@Test
	public function testDistanceModeProgression():Void {
		var path = createLinePath(); // length = 100
		var ap = new AnimatedPath(path, Distance(50.0)); // 50 px/sec

		var state = ap.update(1.0); // 50 pixels in 1 sec → rate = 0.5
		Assert.floatEquals(0.5, state.rate);
		Assert.floatEquals(50.0, state.position.x);
		Assert.isFalse(state.done);
	}

	@Test
	public function testDistanceModeCompletion():Void {
		var path = createLinePath(); // length = 100
		var ap = new AnimatedPath(path, Distance(100.0)); // 100 px/sec

		var state = ap.update(1.0); // 100 pixels → done
		Assert.isTrue(state.done);
		Assert.floatEquals(100.0, state.position.x);
	}

	// ==================== Events ====================

	@Test
	public function testPathStartEvent():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		var events:Array<String> = [];
		ap.onEvent = function(name, state) {
			events.push(name);
		};
		ap.update(0.1);
		Assert.isTrue(events.indexOf("pathStart") >= 0);
	}

	@Test
	public function testPathEndEvent():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		var events:Array<String> = [];
		ap.onEvent = function(name, state) {
			events.push(name);
		};
		ap.update(1.0);
		Assert.isTrue(events.indexOf("pathEnd") >= 0);
	}

	@Test
	public function testCustomEventAtRate():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		ap.addEvent(0.5, "halfway");
		var firedEvents:Array<String> = [];
		ap.onEvent = function(name, state) {
			firedEvents.push(name);
		};
		ap.update(0.6); // past 0.5
		Assert.isTrue(firedEvents.indexOf("halfway") >= 0);
	}

	@Test
	public function testMultipleEventsOrdered():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		ap.addEvent(0.2, "first");
		ap.addEvent(0.5, "second");
		ap.addEvent(0.8, "third");
		var firedEvents:Array<String> = [];
		ap.onEvent = function(name, state) {
			if (name != "pathStart" && name != "pathEnd")
				firedEvents.push(name);
		};
		ap.update(1.0);
		Assert.equals(3, firedEvents.length);
		Assert.equals("first", firedEvents[0]);
		Assert.equals("second", firedEvents[1]);
		Assert.equals("third", firedEvents[2]);
	}

	// ==================== Reset ====================

	@Test
	public function testReset():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		ap.update(0.5);
		ap.reset();
		var state = ap.getState();
		// After reset, update should start from beginning
		var newState = ap.update(0.3);
		Assert.floatEquals(0.3, newState.rate);
		Assert.isFalse(newState.done);
	}

	@Test
	public function testResetAfterCompletion():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		ap.update(1.5); // complete
		Assert.isTrue(ap.getState().done);

		ap.reset();
		var state = ap.update(0.5);
		Assert.isFalse(state.done);
		Assert.floatEquals(0.5, state.rate);
	}

	// ==================== Loop ====================

	@Test
	public function testLoopContinues():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		ap.loop = true;

		ap.update(1.5); // complete one cycle + 0.5 into next
		var state = ap.getState();
		Assert.isFalse(state.done);
		Assert.equals(1, state.cycle);
	}

	@Test
	public function testLoopCycleEvents():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		ap.loop = true;
		var events:Array<String> = [];
		ap.onEvent = function(name, state) {
			events.push(name);
		};
		ap.update(1.5);
		Assert.isTrue(events.indexOf("cycleEnd") >= 0);
		Assert.isTrue(events.indexOf("cycleStart") >= 0);
	}

	// ==================== PingPong ====================

	@Test
	public function testPingPongReverses():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		ap.pingPong = true;

		// First cycle forward: 0→100
		ap.update(1.0);
		// After cycleEnd, direction reverses. Second cycle: 100→0
		// At cycle 1, rate 0.5 reversed = position at 50
		var state = ap.update(0.5);
		Assert.isFalse(state.done);
		Assert.equals(1, state.cycle);
		// In reversed direction, position should be going back toward 0
		Assert.isTrue(state.position.x < 100.0);
	}

	// ==================== Scale Curve ====================

	@Test
	public function testScaleCurve():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		// Linear curve from 1.0 to 1.0 (identity - getValue returns t)
		ap.addCurveSegment(Scale, 0.0, createLinearCurve());

		var state = ap.seek(0.5);
		// Linear easing at t=0.5 returns 0.5
		Assert.floatEquals(0.5, state.scale);

		state = ap.seek(1.0);
		Assert.floatEquals(1.0, state.scale);
	}

	@Test
	public function testDefaultScaleWithoutCurve():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		var state = ap.seek(0.5);
		// Default scale is 1.0 when no curve segment
		Assert.floatEquals(1.0, state.scale);
	}

	// ==================== Alpha Curve ====================

	@Test
	public function testAlphaCurve():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		ap.addCurveSegment(Alpha, 0.0, createLinearCurve());

		var state = ap.seek(0.0);
		Assert.floatEquals(0.0, state.alpha);

		state = ap.seek(1.0);
		Assert.floatEquals(1.0, state.alpha);
	}

	@Test
	public function testDefaultAlphaWithoutCurve():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		var state = ap.seek(0.5);
		// Default alpha is 1.0 when no curve
		Assert.floatEquals(1.0, state.alpha);
	}

	// ==================== Rotation Curve ====================

	@Test
	public function testRotationCurve():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		ap.addCurveSegment(Rotation, 0.0, createLinearCurve());

		var state = ap.seek(0.5);
		Assert.floatEquals(0.5, state.rotation);
	}

	@Test
	public function testDefaultRotationWithoutCurve():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		var state = ap.seek(0.5);
		// Default rotation is 0.0 when no curve
		Assert.floatEquals(0.0, state.rotation);
	}

	// ==================== Speed Curve ====================

	@Test
	public function testSpeedCurveInDistanceMode():Void {
		var path = createLinePath(); // length = 100
		var ap = new AnimatedPath(path, Distance(100.0)); // 100 px/sec base
		// Speed curve: at t=0 returns 0.5 (half speed)
		// Using linear curve: at rate 0 returns 0, at rate 0.5 returns 0.5, at rate 1 returns 1
		ap.addCurveSegment(Speed, 0.0, createLinearCurve());

		// With speed curve, effective speed varies. After some update, rate should differ from constant speed.
		var state = ap.update(0.5);
		// At low rates, speed multiplier is small, so distance covered < 50 pixels
		Assert.isTrue(state.rate < 0.5);
	}

	// ==================== Color Curve ====================

	@Test
	public function testColorCurve():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		ap.addColorCurveSegment(0.0, createLinearCurve(), 0xFF0000, 0x0000FF);

		var state = ap.seek(0.0);
		Assert.equals(0xFF0000, state.color);

		state = ap.seek(1.0);
		Assert.equals(0x0000FF, state.color);
	}

	@Test
	public function testColorCurveMidpoint():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		ap.addColorCurveSegment(0.0, createLinearCurve(), 0xFF0000, 0x0000FF);

		var state = ap.seek(0.5);
		// At midpoint with linear curve: R = ~127, G = 0, B = ~127
		var r = (state.color >> 16) & 0xFF;
		var b = state.color & 0xFF;
		Assert.isTrue(r > 100 && r < 160); // ~127
		Assert.isTrue(b > 100 && b < 160); // ~127
	}

	@Test
	public function testDefaultColorWithoutCurve():Void {
		// Opaque white in the library's 0xAARRGGBB convention (0xFFFFFF would be transparent white)
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		var state = ap.seek(0.5);
		Assert.equals(0xFFFFFFFF, state.color);
	}

	@Test
	public function testColorCurveKeepsAlpha():Void {
		// Colors are 0xAARRGGBB: a curve between two opaque colors stays opaque, and alpha
		// is interpolated like the other channels.
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		ap.addColorCurveSegment(0.0, createLinearCurve(), 0xFFFF0000, 0xFF0000FF);

		Assert.equals(0xFFFF0000, ap.seek(0.0).color);
		Assert.equals(0xFF, (ap.seek(0.5).color >>> 24) & 0xFF, "midpoint stays opaque");
		Assert.equals(0xFF0000FF, ap.seek(1.0).color);

		var fading = new AnimatedPath(path, Time(1.0));
		fading.addColorCurveSegment(0.0, createLinearCurve(), 0xFFFFFFFF, 0x00FFFFFF);
		final alpha = (fading.seek(0.5).color >>> 24) & 0xFF;
		Assert.isTrue(alpha > 100 && alpha < 160, 'alpha is interpolated (~127), got $alpha');
	}

	// ==================== Custom Curves ====================

	@Test
	public function testCustomCurve():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		ap.addCustomCurveSegment("myValue", 0.0, createLinearCurve());

		var state = ap.seek(0.5);
		Assert.notNull(state.custom);
		var val = state.custom.get("myValue");
		Assert.notNull(val);
		Assert.floatEquals(0.5, val);
	}

	@Test
	public function testMultipleCustomCurves():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		ap.addCustomCurveSegment("curveA", 0.0, createLinearCurve());
		ap.addCustomCurveSegment("curveB", 0.0, createLinearCurve());

		var state = ap.seek(0.7);
		Assert.floatEquals(0.7, state.custom.get("curveA"));
		Assert.floatEquals(0.7, state.custom.get("curveB"));
	}

	// ==================== Duration Override ====================

	@Test
	public function testDurationOverride():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(2.0)); // base duration 2s
		ap.durationOverride = 1.0; // override to 1s

		var state = ap.update(1.0);
		Assert.isTrue(state.done);
		Assert.floatEquals(100.0, state.position.x);
	}

	// ==================== State Fields ====================

	@Test
	public function testAngleOnHorizontalPath():Void {
		var path = createLinePath(); // (0,0) to (100,0), angle = 0
		var ap = new AnimatedPath(path, Time(1.0));
		var state = ap.seek(0.5);
		Assert.floatEquals(0.0, state.angle);
	}

	@Test
	public function testAngleOnVerticalPath():Void {
		var path = createVerticalPath(); // (0,0) to (0,200), angle = PI/2
		var ap = new AnimatedPath(path, Time(1.0));
		var state = ap.seek(0.5);
		// atan2(200, 0) = PI/2
		Assert.floatEquals(Math.PI / 2, state.angle);
	}

	@Test
	public function testCycleCountInitiallyZero():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		var state = ap.update(0.5);
		Assert.equals(0, state.cycle);
	}

	// ==================== onUpdate callback ====================

	@Test
	public function testOnUpdateCallback():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		var updateCount = 0;
		ap.onUpdate = function(state) {
			updateCount++;
		};
		ap.update(0.5);
		Assert.isTrue(updateCount > 0);
	}

	// ==================== After done, update is no-op ====================

	@Test
	public function testUpdateAfterDoneIsNoop():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		ap.update(1.0); // complete
		var state = ap.getState();
		Assert.isTrue(state.done);

		// Further updates should not change state
		var state2 = ap.update(0.5);
		Assert.isTrue(state2.done);
		Assert.floatEquals(100.0, state2.position.x);
	}

	// ==================== Builder Integration ====================

	static final AP_MANIM = "
		paths { #testLine path { lineTo(100, 0) } }
		#testAP animatedPath {
			path: testLine
			type: time
			duration: 1.0
		}
	";

	static final AP_LOOP_MANIM = "
		paths { #loopLine path { lineTo(100, 0) } }
		#loopAP animatedPath {
			path: loopLine
			type: time
			duration: 1.0
			loop: true
		}
	";

	static final AP_EASED_MANIM = "
		paths { #easedLine path { lineTo(100, 0) } }
		#easedAP animatedPath {
			path: easedLine
			type: time
			duration: 1.0
			easing: easeOutCubic
		}
	";

	static final AP_EVENT_MANIM = "
		paths { #evLine path { lineTo(100, 0) } }
		#evAP animatedPath {
			path: evLine
			type: time
			duration: 1.0
			0.5: event(\"halfway\")
		}
	";

	@Test
	public function testBuilderCreateAnimatedPath():Void {
		var builder = BuilderTestBase.builderFromSource(AP_MANIM);
		var ap = builder.createAnimatedPath("testAP");
		Assert.notNull(ap);
	}

	@Test
	public function testBuilderAnimPathDuration():Void {
		var builder = BuilderTestBase.builderFromSource(AP_MANIM);
		var ap = builder.createAnimatedPath("testAP");
		var state = ap.update(1.0);
		Assert.isTrue(state.done);
	}

	@Test
	public function testBuilderAnimPathLoop():Void {
		var builder = BuilderTestBase.builderFromSource(AP_LOOP_MANIM);
		var ap = builder.createAnimatedPath("loopAP");
		var state = ap.update(1.5);
		Assert.isFalse(state.done);
		Assert.isTrue(state.cycle > 0);
	}

	@Test
	public function testBuilderCreateProjectilePath():Void {
		var builder = BuilderTestBase.builderFromSource(AP_MANIM);
		var start = new FPoint(10, 20);
		var end = new FPoint(200, 50);
		var ap = builder.createProjectilePath("testAP", start, end);
		Assert.notNull(ap);
		if (ap == null) return;
		var state = ap.seek(0.0);
		// Start position should be near the start point
		Assert.isTrue(Math.abs(state.position.x - 10.0) < 5.0);
		Assert.isTrue(Math.abs(state.position.y - 20.0) < 5.0);
	}

	@Test
	public function testBuilderProjectilePathEndpoint():Void {
		var builder = BuilderTestBase.builderFromSource(AP_MANIM);
		var start = new FPoint(0, 0);
		var end = new FPoint(200, 100);
		var ap = builder.createProjectilePath("testAP", start, end);
		var state = ap.seek(1.0);
		Assert.isTrue(Math.abs(state.position.x - 200.0) < 5.0);
		Assert.isTrue(Math.abs(state.position.y - 100.0) < 5.0);
	}

	@Test
	public function testBuilderAnimPathEasing():Void {
		var builder = BuilderTestBase.builderFromSource(AP_EASED_MANIM);
		var ap = builder.createAnimatedPath("easedAP");
		// Easing applies via update(), not seek(). easeOutCubic at t=0.5 > 0.5
		var state = ap.update(0.5);
		Assert.isTrue(state.position.x > 55.0);
	}

	@Test
	public function testBuilderAnimPathEvents():Void {
		var builder = BuilderTestBase.builderFromSource(AP_EVENT_MANIM);
		var ap = builder.createAnimatedPath("evAP");
		var firedEvents:Array<String> = [];
		ap.onEvent = function(name, state) {
			firedEvents.push(name);
		};
		ap.update(0.6); // past 0.5
		Assert.isTrue(firedEvents.indexOf("halfway") >= 0);
	}

	@Test
	public function testGetClosestRateAtStart():Void {
		var path = createLinePath(); // (0,0) to (100,0)
		var rate = path.getClosestRate(new FPoint(0, 0));
		Assert.isTrue(rate < 0.05);
	}

	@Test
	public function testGetClosestRateAtEnd():Void {
		var path = createLinePath(); // (0,0) to (100,0)
		var rate = path.getClosestRate(new FPoint(100, 0));
		Assert.isTrue(rate > 0.95);
	}

	@Test
	public function testGetClosestRateAtMid():Void {
		var path = createLinePath(); // (0,0) to (100,0)
		var rate = path.getClosestRate(new FPoint(50, 0));
		Assert.isTrue(Math.abs(rate - 0.5) < 0.05);
	}

	// ==================== Allocation watchdog ====================

	// AnimatedPath is documented to mutate currentState in place — `update()` and
	// `seek()` both return `currentState` rather than constructing a new one.
	// This pins the contract: per-update allocation of AnimatedPathState must be
	// exactly 0. Multiple AnimatedPath instances run concurrently (particles,
	// floating text, projectiles, card-hand animations) so a regression here
	// would burn GC pressure on every frame.
	@Test
	public function testUpdateDoesNotAllocateAnimatedPathState():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));

		ap.update(0.05); // warm-up — fires "pathStart" through computeState
		final stateBaseline = AnimatedPathState.creationCount;
		final fpointBaseline = FPoint.creationCount;

		for (i in 0...50)
			ap.update(0.01);

		final stateDelta = AnimatedPathState.creationCount - stateBaseline;
		final fpointDelta = FPoint.creationCount - fpointBaseline;
		Assert.equals(0, stateDelta,
			"AnimatedPath.update must mutate currentState in place — got " + stateDelta
			+ " fresh AnimatedPathState allocations across 50 update() calls.");
		Assert.equals(0, fpointDelta,
			"AnimatedPath.update must use getPointInto for the position field — got "
			+ fpointDelta + " fresh FPoint allocations across 50 updates.");
	}

	@Test
	public function testSeekDoesNotAllocateAnimatedPathState():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));

		ap.seek(0.5); // warm-up
		final stateBaseline = AnimatedPathState.creationCount;
		final fpointBaseline = FPoint.creationCount;

		for (i in 0...20)
			ap.seek(i / 20.0);

		final stateDelta = AnimatedPathState.creationCount - stateBaseline;
		final fpointDelta = FPoint.creationCount - fpointBaseline;
		Assert.equals(0, stateDelta,
			"AnimatedPath.seek must mutate currentState in place. Got " + stateDelta + " fresh allocations.");
		Assert.equals(0, fpointDelta,
			"AnimatedPath.seek must use getPointInto. Got " + fpointDelta + " fresh FPoint allocations.");
	}

	// computeState() is called from both update() and seek(), potentially multiple
	// times per update() (start, per timed event, cycle end, cycle restart, path end,
	// normal frame). On HL, iterating a Map via `for (k => v in map)` allocates a
	// fresh keyValueIterator on every call — even when the map is empty. With
	// dozens of active AnimatedPaths (particles trails, floating text, projectiles,
	// card animations) this is meaningful GC pressure. The fix mirrors
	// Particles.groupList: a parallel insertion-ordered Array<CustomCurveBinding>
	// iterated via indexed loop. Pinning the new binding's creationCount to 0
	// over the hot path enforces "no per-frame allocation in the custom-curve
	// path", paralleling the existing AnimatedPathState/FPoint watchdogs.
	@Test
	public function testUpdateDoesNotAllocateCustomCurveBindings():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		ap.addCustomCurveSegment("alpha", 0.0, createLinearCurve());
		ap.addCustomCurveSegment("beta", 0.0, createLinearCurve());
		ap.addCustomCurveSegment("gamma", 0.0, createLinearCurve());

		ap.update(0.01); // warm-up — fires pathStart through computeState
		final bindingBaseline = CustomCurveBinding.creationCount;

		for (i in 0...60)
			ap.update(0.005);

		final delta = CustomCurveBinding.creationCount - bindingBaseline;
		Assert.equals(0, delta,
			"AnimatedPath.update must iterate custom curves via the parallel array — "
			+ "no per-frame CustomCurveBinding allocation. Got " + delta
			+ " fresh allocations across 60 update() calls.");
	}

	@Test
	public function testSeekDoesNotAllocateCustomCurveBindings():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));
		ap.addCustomCurveSegment("alpha", 0.0, createLinearCurve());
		ap.addCustomCurveSegment("beta", 0.0, createLinearCurve());

		ap.seek(0.5); // warm-up
		final bindingBaseline = CustomCurveBinding.creationCount;

		for (i in 0...60)
			ap.seek(i / 60.0);

		final delta = CustomCurveBinding.creationCount - bindingBaseline;
		Assert.equals(0, delta,
			"AnimatedPath.seek must iterate custom curves via the parallel array — "
			+ "no per-frame CustomCurveBinding allocation. Got " + delta
			+ " fresh allocations across 60 seek() calls.");
	}

	// Re-adding to an existing curve name must not grow the parallel binding
	// list. Mirrors the Particles.groupList invariant — Map and Array stay in
	// sync, so dedup by name must hit the existing binding's segments array.
	@Test
	public function testAddCustomCurveSegmentDeduplicatesBindingByName():Void {
		var path = createLinePath();
		var ap = new AnimatedPath(path, Time(1.0));

		ap.addCustomCurveSegment("shared", 0.0, createLinearCurve());
		final afterFirstAdd = CustomCurveBinding.creationCount;

		// Second segment under the same name must reuse the existing binding.
		ap.addCustomCurveSegment("shared", 0.5, createLinearCurve());
		final afterSecondAdd = CustomCurveBinding.creationCount;

		Assert.equals(0, afterSecondAdd - afterFirstAdd,
			"Re-adding to an existing custom curve name must reuse the existing "
			+ "binding rather than allocate a new one. Got "
			+ (afterSecondAdd - afterFirstAdd) + " new bindings.");

		// And the seek still returns a value driven by both segments.
		var state = ap.seek(0.75);
		Assert.notNull(state.custom.get("shared"));
	}

	// ==================== Several cycles in one update ====================

	/** What a looping path of 100 units, one a second, with an event at a tenth of it, comes to after
	 *  the updates given: where it is and every event, with its cycle and place. */
	static function loopedBy(mode:AnimatedPathMode, pingPong:Bool, steps:Array<Float>):{cycle:Int, rate:Float, x:Float, events:String} {
		var ap = new AnimatedPath(createLinePath(), mode);
		if (pingPong)
			ap.pingPong = true;
		else
			ap.loop = true;
		ap.addEvent(0.1, "hit");
		var events:Array<String> = [];
		ap.onEvent = (name, state) -> events.push(name + "@" + state.cycle + ":" + Math.round(state.position.x));
		var cycle = -1, rate = -1.0, x = -1.0;
		for (dt in steps) {
			var state = ap.update(dt);
			cycle = state.cycle;
			rate = state.rate;
			x = state.position.x;
		}
		return {cycle: cycle, rate: rate, x: x, events: events.join(",")};
	}

	@Test
	public function testALoopingPathGoesThroughEveryCycleOfALongUpdate():Void {
		var modes:Array<AnimatedPathMode> = [Time(1.0), Distance(100.0)];
		for (mode in modes) {
			var once = loopedBy(mode, false, [2.25]);
			var stepped = loopedBy(mode, false, [for (_ in 0...9) 0.25]);
			Assert.equals(2, stepped.cycle, "sanity: nine quarter seconds are two cycles and a quarter");
			Assert.equals(2, once.cycle, mode + ": 2.25 s in one update is in the third cycle");
			Assert.floatEquals(0.25, once.rate, mode + ": a quarter of the way along it");
			Assert.floatEquals(25.0, once.x);
			Assert.equals("pathStart@0:0,hit@0:10,cycleEnd@0:100,cycleStart@1:0,hit@1:10,cycleEnd@1:100,cycleStart@2:0,hit@2:10", once.events,
				mode + ": every cycle's events, in the order they happen");
			Assert.equals(stepped.events, once.events, mode + ": as the same time in small updates");
		}
	}

	@Test
	public function testAPingPongPathGoesThroughEveryLegOfALongUpdate():Void {
		var modes:Array<AnimatedPathMode> = [Time(1.0), Distance(100.0)];
		for (mode in modes) {
			var once = loopedBy(mode, true, [2.25]);
			var stepped = loopedBy(mode, true, [for (_ in 0...9) 0.25]);
			Assert.equals(stepped.cycle, once.cycle, mode + ": the leg it is on");
			Assert.floatEquals(stepped.rate, once.rate, mode + ": where on the path");
			Assert.floatEquals(stepped.x, once.x);
			Assert.equals(stepped.events, once.events, mode + ": the events of every leg, each way");
		}
	}

	@Test
	public function testALoopWithNoDurationOrLengthEndsItsUpdate():Void {
		// nothing to consume: a cycle an update, never one that goes round for ever
		var instant = new AnimatedPath(createLinePath(), Time(0.0));
		instant.loop = true;
		instant.update(1.0);
		Assert.equals(1, instant.getState().cycle);
		var point = new AnimatedPath(new Path([new SinglePath(new FPoint(5, 5), new FPoint(5, 5), Line)]), Distance(100.0));
		point.loop = true;
		point.update(1.0);
		Assert.equals(1, point.getState().cycle);
	}
}
