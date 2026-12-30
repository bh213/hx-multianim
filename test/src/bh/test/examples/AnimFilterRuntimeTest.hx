package bh.test.examples;

import utest.Assert;
import bh.stateanim.AnimationSM;
import bh.stateanim.AnimationFrame;
import bh.stateanim.AnimationClip;

/**
 * Unit tests for AnimationSM:
 * animation state registration, playback, filters, tint colors, loop counts, events.
 */
class AnimFilterRuntimeTest extends utest.Test {
	// ==================== Helpers ====================

	/** Create a simple AnimationFrame with a colored tile. */
	static function createFrame(duration:Float):AnimationFrame {
		var tile = h2d.Tile.fromColor(0xFF0000, 16, 16);
		return new AnimationFrame(tile, duration, 0, 0, 16, 16);
	}

	/** Create an AnimationSM in externally-driven mode (no sync). */
	static function createSM():AnimationSM {
		return new AnimationSM(new Map(), true);
	}

	// ==================== Basic Registration & Play ====================

	@Test
	public function testAddAnimationState():Void {
		var sm = createSM();
		var frame = createFrame(0.1);
		sm.addAnimationState("idle", [Frame(frame)], -1, new Map());
		Assert.isTrue(sm.animationStates.exists("idle"));
	}

	@Test
	public function testPlaySetsCurrentName():Void {
		var sm = createSM();
		var frame = createFrame(0.1);
		sm.addAnimationState("idle", [Frame(frame)], -1, new Map());
		sm.play("idle");
		Assert.equals("idle", sm.getCurrentAnimName());
	}

	@Test
	public function testPlayUnknownThrows():Void {
		var sm = createSM();
		try {
			sm.play("nonexistent");
			Assert.fail("Should throw for unknown animation");
		} catch (e:Dynamic) {
			Assert.stringContains("unknown", Std.string(e));
		}
	}

	@Test
	public function testDuplicateAnimNameThrows():Void {
		var sm = createSM();
		var frame = createFrame(0.1);
		sm.addAnimationState("idle", [Frame(frame)], -1, new Map());
		try {
			sm.addAnimationState("idle", [Frame(frame)], -1, new Map());
			Assert.fail("Should throw for duplicate name");
		} catch (e:Dynamic) {
			Assert.stringContains("already exists", Std.string(e));
		}
	}

	@Test
	public function testGetCurrentAnimNameBeforePlay():Void {
		var sm = createSM();
		Assert.isNull(sm.getCurrentAnimName());
	}

	// ==================== Loop Count ====================

	@Test
	public function testInfiniteLoopNeverFinishes():Void {
		var sm = createSM();
		var frame = createFrame(0.1);
		sm.addAnimationState("idle", [Frame(frame)], -1, new Map());
		sm.play("idle");

		// Advance many times
		for (_ in 0...100) {
			sm.update(0.1);
		}
		Assert.isFalse(sm.isFinished());
	}

	@Test
	public function testNoLoopFinishes():Void {
		var sm = createSM();
		var frame = createFrame(0.1);
		sm.addAnimationState("once", [Frame(frame)], 0, new Map());
		sm.play("once");

		sm.update(0.2); // past the single frame
		Assert.isTrue(sm.isFinished());
	}

	@Test
	public function testCountedLoopFinishes():Void {
		var sm = createSM();
		var frame = createFrame(0.1);
		sm.addAnimationState("loop3", [Frame(frame)], 3, new Map());
		sm.play("loop3");

		// Need to advance through initial play + 3 loops = 4 total passes
		for (_ in 0...50) {
			sm.update(0.1);
		}
		Assert.isTrue(sm.isFinished());
	}

	@Test
	public function testOnFinishedCallback():Void {
		var sm = createSM();
		var frame = createFrame(0.1);
		sm.addAnimationState("once", [Frame(frame)], 0, new Map());

		var finished = false;
		sm.onFinished = function() {
			finished = true;
		};
		sm.play("once");
		sm.update(0.2);
		Assert.isTrue(finished);
	}

	@Test
	public function testOnFinishedFiresExactlyOnceAfterCompletion():Void {
		// Handlers commonly spawn or free objects in onFinished — it must fire
		// once per completed playback, not once per update() after completion.
		var sm = createSM();
		var frame = createFrame(0.1);
		sm.addAnimationState("once", [Frame(frame)], 0, new Map());

		var count = 0;
		sm.onFinished = function() count++;
		sm.play("once");
		for (_ in 0...10)
			sm.update(0.1);

		Assert.equals(1, count, 'onFinished must fire exactly once after the animation completes; fired $count times across 10 updates');
	}

	// ==================== Filter & Tint ====================

	@Test
	public function testPlayAppliesNullFilter():Void {
		var sm = createSM();
		var frame = createFrame(0.1);
		sm.addAnimationState("idle", [Frame(frame)], -1, new Map(), null, null);
		sm.play("idle");
		// No filter set
		Assert.isNull(sm.clip.filter);
	}

	@Test
	public function testPlayWithNullTintSetsWhite():Void {
		var sm = createSM();
		var frame = createFrame(0.1);
		sm.addAnimationState("idle", [Frame(frame)], -1, new Map(), null, null);
		sm.play("idle");
		// Null tint → 0xFFFFFFFF (white)
		@:privateAccess {
			var colorVal = sm.clip.color.r;
			// r should be ~1.0 for white
			Assert.isTrue(colorVal > 0.9);
		}
	}

	@Test
	public function testPlayWithTintColor():Void {
		var sm = createSM();
		var frame = createFrame(0.1);
		// tintColor 0xFF0000 (red, no alpha byte)
		sm.addAnimationState("idle", [Frame(frame)], -1, new Map(), null, 0xFF0000);
		sm.play("idle");
		// When alpha byte is 0, 0xFF000000 is prepended
		@:privateAccess {
			// Red channel should be high
			var r = sm.clip.color.r;
			Assert.isTrue(r > 0.9);
		}
	}

	// ==================== SetFilter Frame State ====================

	@Test
	public function testSetFilterNullFallsBackToAnimFilter():Void {
		var sm = createSM();
		var frame = createFrame(0.1);
		// Animation with no filter
		var states:Array<AnimationFrameState> = [SetFilter(null, null), Frame(frame)];
		sm.addAnimationState("test", states, 0, new Map(), null, null);
		sm.play("test");
		// SetFilter with null filter and null tint → should use animation-level (also null)
		Assert.isNull(sm.clip.filter);
	}

	@Test
	public function testSetFilterNullTintFallsBackToAnimTint():Void {
		var sm = createSM();
		var frame = createFrame(0.1);
		// Animation with tint 0x00FF00
		var states:Array<AnimationFrameState> = [SetFilter(null, null), Frame(frame)];
		sm.addAnimationState("test", states, 0, new Map(), null, 0x00FF00);
		sm.play("test");
		// SetFilter with null tint → should use animation-level tint
		@:privateAccess {
			// Green channel should be high
			var g = sm.clip.color.g;
			Assert.isTrue(g > 0.9);
		}
	}

	// ==================== Events ====================

	@Test
	public function testTriggerEvent():Void {
		var sm = createSM();
		var shortFrame = createFrame(0.001);
		var frame = createFrame(0.1);
		var states:Array<AnimationFrameState> = [Frame(shortFrame), Event(Trigger("fire")), Frame(frame)];
		sm.addAnimationState("test", states, 0, new Map());

		var eventFired = false;
		sm.onAnimationEvent = function(event) {
			switch (event) {
				case Trigger(data):
					eventFired = true;
				default:
			}
		};
		sm.play("test");
		sm.update(0.01); // past shortFrame duration, triggers Event
		Assert.isTrue(eventFired);
	}

	@Test
	public function testTriggerDataEvent():Void {
		var sm = createSM();
		var shortFrame = createFrame(0.001);
		var frame = createFrame(0.1);
		var meta = new Map<String, String>();
		meta.set("damage", "50");
		var states:Array<AnimationFrameState> = [Frame(shortFrame), Event(TriggerData("hit", meta)), Frame(frame)];
		sm.addAnimationState("test", states, 0, new Map());

		var eventName:String = null;
		sm.onAnimationEvent = function(event) {
			switch (event) {
				case TriggerData(name, _):
					eventName = name;
				default:
			}
		};
		sm.play("test");
		sm.update(0.01); // past shortFrame, triggers TriggerData event
		Assert.equals("hit", eventName);
	}

	@Test
	public function testPointEvent():Void {
		var sm = createSM();
		var shortFrame = createFrame(0.001);
		var frame = createFrame(0.1);
		var pt = new h2d.col.IPoint(10, 20);
		var states:Array<AnimationFrameState> = [Frame(shortFrame), Event(PointEvent("spawn", pt)), Frame(frame)];
		sm.addAnimationState("test", states, 0, new Map());

		var eventPoint:h2d.col.IPoint = null;
		sm.onAnimationEvent = function(event) {
			switch (event) {
				case PointEvent(name, point):
					eventPoint = point;
				default:
			}
		};
		sm.play("test");
		sm.update(0.01); // past shortFrame, triggers PointEvent
		Assert.notNull(eventPoint);
		if (eventPoint == null) return;
		Assert.equals(10, eventPoint.x);
		Assert.equals(20, eventPoint.y);
	}

	// ==================== Extra Points ====================

	@Test
	public function testExtraPointRetrieval():Void {
		var sm = createSM();
		var frame = createFrame(0.1);
		var extraPoints = new Map<String, h2d.col.IPoint>();
		extraPoints.set("bullet", new h2d.col.IPoint(5, 10));
		sm.addAnimationState("idle", [Frame(frame)], -1, extraPoints);
		sm.play("idle");

		var pt = sm.getExtraPoint("bullet");
		Assert.notNull(pt);
		Assert.equals(5, pt.x);
		Assert.equals(10, pt.y);
	}

	@Test
	public function testExtraPointMissing():Void {
		var sm = createSM();
		var frame = createFrame(0.1);
		sm.addAnimationState("idle", [Frame(frame)], -1, new Map());
		sm.play("idle");

		var pt = sm.getExtraPoint("nonexistent");
		Assert.isNull(pt);
	}

	@Test
	public function testGetExtraPointNames():Void {
		var sm = createSM();
		var frame = createFrame(0.1);
		var extraPoints = new Map<String, h2d.col.IPoint>();
		extraPoints.set("bullet", new h2d.col.IPoint(5, 10));
		extraPoints.set("shield", new h2d.col.IPoint(15, 20));
		sm.addAnimationState("idle", [Frame(frame)], -1, extraPoints);
		sm.play("idle");

		var names = sm.getExtraPointNames();
		Assert.equals(2, names.length);
		Assert.isTrue(names.indexOf("bullet") >= 0);
		Assert.isTrue(names.indexOf("shield") >= 0);
	}

	@Test
	public function testGetExtraPointNamesBeforePlay():Void {
		var sm = createSM();
		var names = sm.getExtraPointNames();
		Assert.equals(0, names.length);
	}

	// ==================== Pause ====================

	@Test
	public function testPausedDoesNotAdvance():Void {
		var sm = createSM();
		var frame1 = createFrame(0.1);
		var frame2 = createFrame(0.1);
		sm.addAnimationState("test", [Frame(frame1), Frame(frame2)], 0, new Map());
		sm.play("test");

		sm.paused = true;
		sm.update(0.5);
		// Should not advance past first frame
		Assert.equals(0, sm.currentStateIndex);
	}

	// ==================== ExternallyDriven ====================

	@Test
	public function testExternallyDrivenFlag():Void {
		var sm = new AnimationSM(new Map(), true);
		Assert.isTrue(sm.externallyDriven);

		var sm2 = new AnimationSM(new Map(), false);
		Assert.isFalse(sm2.externallyDriven);
	}

	// ==================== RandomPointEvent with deterministic random ====================

	@Test
	public function testRandomPointEventDeterministic():Void {
		var sm = createSM();
		var shortFrame = createFrame(0.001);
		var frame = createFrame(0.1);
		var pt = new h2d.col.IPoint(50, 50);
		var states:Array<AnimationFrameState> = [Frame(shortFrame), Event(RandomPointEvent("spark", pt, 10.0)), Frame(frame)];
		sm.addAnimationState("test", states, 0, new Map());

		// Set deterministic random: always returns 0.5
		sm.randomFunc = function():Float { return 0.5; };

		var eventPoint:h2d.col.IPoint = null;
		sm.onAnimationEvent = function(event) {
			switch (event) {
				case PointEvent(name, point):
					eventPoint = point;
				default:
			}
		};
		sm.play("test");
		sm.update(0.01); // past shortFrame, triggers RandomPointEvent

		Assert.notNull(eventPoint);
		if (eventPoint == null) return;
		// With random=0.5: angle=0.5*2*PI=PI, r=0.5*10=5
		// offset: (5*cos(PI), 5*sin(PI)) = (-5, ~0)
		Assert.isTrue(eventPoint.x >= 40 && eventPoint.x <= 60);
		Assert.isTrue(eventPoint.y >= 40 && eventPoint.y <= 60);
	}

	// ==================== getExtraPointForAnim ====================

	@Test
	public function testGetExtraPointForAnim():Void {
		var sm = createSM();
		var frame = createFrame(0.1);
		var ep1 = new Map<String, h2d.col.IPoint>();
		ep1.set("pt", new h2d.col.IPoint(1, 2));
		var ep2 = new Map<String, h2d.col.IPoint>();
		ep2.set("pt", new h2d.col.IPoint(10, 20));
		sm.addAnimationState("anim1", [Frame(frame)], -1, ep1);
		sm.addAnimationState("anim2", [Frame(frame)], -1, ep2);
		sm.play("anim1");

		// Should get point from anim2, not current
		var pt = sm.getExtraPointForAnim("pt", "anim2");
		Assert.notNull(pt);
		Assert.equals(10, pt.x);
		Assert.equals(20, pt.y);
	}

	@Test
	public function testGetExtraPointForAnimUnknownThrows():Void {
		var sm = createSM();
		var frame = createFrame(0.1);
		sm.addAnimationState("idle", [Frame(frame)], -1, new Map());
		sm.play("idle");

		try {
			sm.getExtraPointForAnim("pt", "nonexistent");
			Assert.fail("Should throw for unknown anim state");
		} catch (e:Dynamic) {
			Assert.stringContains("not found", Std.string(e));
		}
	}

	// ==================== SetFilter with ColorMatrix ====================

	@Test
	public function testSetFilterAppliesFilter():Void {
		var sm = createSM();
		var frame = createFrame(0.1);
		var filter = new h2d.filter.ColorMatrix();
		var states:Array<AnimationFrameState> = [SetFilter(filter, null), Frame(frame)];
		sm.addAnimationState("test", states, 0, new Map(), null, null);
		sm.play("test");
		Assert.notNull(sm.clip.filter);
	}

	@Test
	public function testSetFilterWithTint():Void {
		var sm = createSM();
		var frame = createFrame(0.1);
		var states:Array<AnimationFrameState> = [SetFilter(null, 0xFF0000), Frame(frame)];
		sm.addAnimationState("test", states, 0, new Map(), null, null);
		sm.play("test");
		@:privateAccess {
			var r = sm.clip.color.r;
			Assert.isTrue(r > 0.9);
		}
	}

	@Test
	public function testSetFilterBothParams():Void {
		var sm = createSM();
		var frame = createFrame(0.1);
		var filter = new h2d.filter.ColorMatrix();
		var states:Array<AnimationFrameState> = [SetFilter(filter, 0x00FF00), Frame(frame)];
		sm.addAnimationState("test", states, 0, new Map(), null, null);
		sm.play("test");
		Assert.notNull(sm.clip.filter);
		@:privateAccess {
			var g = sm.clip.color.g;
			Assert.isTrue(g > 0.9);
		}
	}

	@Test
	public function testSetFilterNullReturnsToAnimFilter():Void {
		var sm = createSM();
		var frame = createFrame(0.1);
		var animFilter = new h2d.filter.ColorMatrix();
		// Animation registered with a filter
		sm.addAnimationState("test", [Frame(frame)], -1, new Map(), animFilter, null);
		sm.play("test");
		// After play, filter should be the anim-level filter
		Assert.notNull(sm.clip.filter);
	}

	@Test
	public function testMultipleSetFiltersSequence():Void {
		var sm = createSM();
		var shortFrame = createFrame(0.001);
		var frame = createFrame(0.5);
		var filter1 = new h2d.filter.ColorMatrix();
		var filter2 = new h2d.filter.ColorMatrix();
		var states:Array<AnimationFrameState> = [
			SetFilter(filter1, null), Frame(shortFrame),
			SetFilter(filter2, 0x0000FF), Frame(frame)
		];
		sm.addAnimationState("test", states, 0, new Map(), null, null);
		sm.play("test");
		sm.update(0.01); // past shortFrame, second SetFilter applied
		@:privateAccess {
			var b = sm.clip.color.b;
			Assert.isTrue(b > 0.9);
		}
	}

	@Test
	public function testNewPlayResetsFilter():Void {
		var sm = createSM();
		var frame = createFrame(0.1);
		var filter = new h2d.filter.ColorMatrix();
		// anim1 has a filter
		sm.addAnimationState("anim1", [Frame(frame)], -1, new Map(), filter, null);
		// anim2 has no filter
		sm.addAnimationState("anim2", [Frame(frame)], -1, new Map(), null, null);
		sm.play("anim1");
		Assert.notNull(sm.clip.filter);
		sm.play("anim2");
		Assert.isNull(sm.clip.filter);
	}

	@Test
	public function testSetFilterAsFirstState():Void {
		var sm = createSM();
		var frame = createFrame(0.1);
		var filter = new h2d.filter.ColorMatrix();
		var states:Array<AnimationFrameState> = [SetFilter(filter, 0xFF0000), Frame(frame)];
		sm.addAnimationState("test", states, 0, new Map(), null, null);
		// Should not crash — SetFilter before any Frame
		sm.play("test");
		Assert.notNull(sm.clip.filter);
	}

	@Test
	public function testAnimLevelFilterOnPlay():Void {
		var sm = createSM();
		var frame = createFrame(0.1);
		var animFilter = new h2d.filter.ColorMatrix();
		sm.addAnimationState("test", [Frame(frame)], -1, new Map(), animFilter, null);
		sm.play("test");
		Assert.notNull(sm.clip.filter);
	}

	@Test
	public function testAnimLevelTintOnPlay():Void {
		var sm = createSM();
		var frame = createFrame(0.1);
		sm.addAnimationState("test", [Frame(frame)], -1, new Map(), null, 0x00FF00);
		sm.play("test");
		@:privateAccess {
			var g = sm.clip.color.g;
			Assert.isTrue(g > 0.9);
		}
	}

	@Test
	public function testSetFilterTintFallbackToAnimTint():Void {
		var sm = createSM();
		var frame = createFrame(0.1);
		var filter = new h2d.filter.ColorMatrix();
		// Animation has tint 0x0000FF; SetFilter provides filter but null tint
		var states:Array<AnimationFrameState> = [SetFilter(filter, null), Frame(frame)];
		sm.addAnimationState("test", states, 0, new Map(), null, 0x0000FF);
		sm.play("test");
		// Filter is from SetFilter
		Assert.notNull(sm.clip.filter);
		// Tint falls back to animation-level 0x0000FF
		@:privateAccess {
			var b = sm.clip.color.b;
			Assert.isTrue(b > 0.9);
		}
	}

	// ==================== Machines of one parsed file ====================

	/** An .anim read from its text; any file a playlist names is a plain 10x10 tile. */
	static function parsedAnim(source:String):bh.stateanim.AnimParser.AnimParserResult {
		final loader = new bh.base.ResourceLoader.CachingResourceLoader();
		loader.loadTileImpl = _ -> h2d.Tile.fromColor(0xFFFFFF, 10, 10);
		return bh.stateanim.AnimParser.parseFile(byte.ByteData.ofString(source), "test-input", loader);
	}

	static final SHARED_ANIM = 'sheet: mock\nstates: side(l, r)\nanimation test {\n\tfps: 10\n\tplaylist {\n'
		+ '\t\tfilter brightness: 0.5\n\t\tevent impact { damage:int => 5 }\n\t\tevent muzzle 1,2\n\t\tfile: "a.png"\n\t}\n}\n';

	/** Plays `a`, whose handler changes what its events carry, then `b`: what `b`'s events carry. */
	static function playedAfterAChangedItsEvents(a:AnimationSM, b:AnimationSM):{damage:Null<String>, x:Int} {
		final seen:{damage:Null<String>, x:Int} = {damage: null, x: -1};
		a.onAnimationEvent = e -> switch e {
			case TriggerData(_, data): data.set("damage", "99");
			case PointEvent(_, point): point.x = 99;
			default:
		};
		b.onAnimationEvent = e -> switch e {
			case TriggerData(_, data): seen.damage = data.get("damage");
			case PointEvent(_, point): seen.x = point.x;
			default:
		};
		a.play("test");
		b.play("test");
		return seen;
	}

	@Test
	public function testMachinesOfOneFileShareNoEventDataPointOrPlaylistFilter():Void {
		// What a handler is given is its machine's own: one machine that changes an event's data or
		// point, or a playlist filter's parameters, changes nothing another machine plays
		final parsed = parsedAnim(SHARED_ANIM);
		final a = parsed.createAnimSM(["side" => "l"]);
		final b = parsed.createAnimSM(["side" => "l"]);
		final seen = playedAfterAChangedItsEvents(a, b);
		Assert.equals("5", seen.damage, "the second machine's event has the file's data");
		Assert.equals(1, seen.x, "and the file's point");
		Assert.notNull(a.clip.filter, "the playlist's filter is on");
		Assert.notNull(b.clip.filter);
		Assert.isTrue(a.clip.filter != b.clip.filter, "each machine has a filter of its own");
	}

	@Test
	public function testAMachineMovedToOtherStatesSharesNothingWithTheMachinesAlreadyThere():Void {
		final parsed = parsedAnim(SHARED_ANIM);
		final b = parsed.createAnimSM(["side" => "r"]);
		final a = parsed.createAnimSM(["side" => "l"]);
		a.setState("side", "r");
		final seen = playedAfterAChangedItsEvents(a, b);
		Assert.equals("5", seen.damage);
		Assert.equals(1, seen.x);
		Assert.isTrue(a.clip.filter != null && b.clip.filter != null && a.clip.filter != b.clip.filter,
			"the machine setState read again has a filter of its own");
	}

	// ==================== A loop starts with the animation's own look ====================

	@Test
	public function testALoopsFirstFrameHasTheAnimationsLookEveryTimeRound():Void {
		// white frame, `filter tint: red`, red frame, and round again: the first frame is white each
		// time, as it is when the animation starts and when it is sought
		final sm = createSM();
		sm.addAnimationState("walk", [Frame(createFrame(0.1)), SetFilter(null, 0xFF0000), Frame(createFrame(0.1))], -1, new Map());
		sm.play("walk");
		final first = sm.clip.color.g;
		sm.update(0.11);
		Assert.floatEquals(1.0, first, "sanity: the first frame is not tinted");
		Assert.floatEquals(0.0, sm.clip.color.g, "sanity: the second is red");
		sm.update(0.10);
		Assert.equals(0, sm.currentStateIndex, "sanity: round to the first frame");
		Assert.floatEquals(1.0, sm.clip.color.g, "round again, the first frame has no tint");
		sm.update(0.10);
		Assert.floatEquals(0.0, sm.clip.color.g, "and the second is red again");
		sm.seekFrame(0);
		Assert.floatEquals(1.0, sm.clip.color.g, "as when it is sought");
	}

	@Test
	public function testALoopGoesBackToTheAnimationsOwnFilterAndTint():Void {
		// the animation has a look of its own (a filter, a green tint): that is what the loop starts
		// with again, and a playlist filter that opens the playlist is then put on as at the start
		final own = new h2d.filter.ColorMatrix(h3d.Matrix.I());
		final late = new h2d.filter.ColorMatrix(h3d.Matrix.I());
		final sm = createSM();
		sm.addAnimationState("walk", [Frame(createFrame(0.1)), SetFilter(late, 0xFF0000), Frame(createFrame(0.1))], -1, new Map(), own, 0x00FF00);
		sm.play("walk");
		Assert.isTrue(sm.clip.filter == own, "sanity: the animation's filter at the start");
		sm.update(0.11);
		Assert.isTrue(sm.clip.filter == late, "sanity: the playlist's on the second frame");
		sm.update(0.10);
		Assert.isTrue(sm.clip.filter == own, "round again, the animation's own filter");
		Assert.floatEquals(0.0, sm.clip.color.r, "and its own tint");
		Assert.floatEquals(1.0, sm.clip.color.g);

		final opening = new h2d.filter.ColorMatrix(h3d.Matrix.I());
		final opened = createSM();
		opened.addAnimationState("walk", [SetFilter(opening, 0x0000FF), Frame(createFrame(0.1)), SetFilter(late, 0xFF0000), Frame(createFrame(0.1))], -1,
			new Map(), own);
		opened.play("walk");
		opened.update(0.11);
		opened.update(0.10);
		Assert.isTrue(opened.clip.filter == opening, "a filter that opens the playlist is on again for the first frame");
		Assert.floatEquals(1.0, opened.clip.color.b);
		Assert.floatEquals(0.0, opened.clip.color.r);
	}

	// ==================== Allocation Watchdog ====================

	#if MULTIANIM_ALLOC_TRACK
	@Test
	public function testFrameAdvanceDoesNotAllocateArrayPerFrame():Void {
		var sm = createSM();
		// Many short frames so update(dt) walks across several Frame() advances.
		var states:Array<AnimationFrameState> = [];
		for (_ in 0...20) states.push(Frame(createFrame(0.01)));
		sm.addAnimationState("loop", states, -1, new Map());
		sm.play("loop"); // first setFrames bookkeeping happens here — soak it up

		final baseline = AnimationClip.setFramesCallCount;
		// 100 ticks × 0.05s ≈ 500 frame advances across the looping playlist.
		for (_ in 0...100) sm.update(0.05);

		final delta = AnimationClip.setFramesCallCount - baseline;
		Assert.equals(0, delta,
			"AnimationSM.showFrame should swap the active frame in place; "
			+ "saw " + delta + " AnimationClip.setFrames() calls during steady-state playback "
			+ "(each one allocates an Array<AnimationFrame>).");
	}

	@Test
	public function testPlayDoesNotAllocateEmptyArray():Void {
		var sm = createSM();
		var frame = createFrame(0.1);
		sm.addAnimationState("idle", [Frame(frame)], -1, new Map());
		// First play soaks up any one-time bookkeeping.
		sm.play("idle");

		final baseline = AnimationClip.setFramesCallCount;
		// Repeatedly restart the animation. Each play() resets the playlist to empty
		// before handleCurrent re-populates via setSingleFrame; the empty-clear step
		// must reuse an internal buffer instead of allocating Array<AnimationFrame>.
		for (_ in 0...50) sm.play("idle");

		final delta = AnimationClip.setFramesCallCount - baseline;
		Assert.equals(0, delta,
			"AnimationSM.play should clear the playlist via clip.clearFrames() rather "
			+ "than clip.setFrames([]); saw " + delta + " setFrames() calls across 50 play() "
			+ "invocations (each one allocates a throwaway Array<AnimationFrame>).");
	}
	#end
}
