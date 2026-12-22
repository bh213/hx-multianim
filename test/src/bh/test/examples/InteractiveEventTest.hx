package bh.test.examples;

import utest.Assert;
import bh.test.BuilderTestBase;
import bh.base.CursorManager;
import bh.ui.UIInteractiveWrapper;
import bh.ui.UIRichInteractiveHelper;
import bh.base.MAObject.MultiAnimObjectData;
import bh.multianim.MultiAnimBuilder.BuilderResult;

/**
 * Unit tests for interactive event filtering, metadata, and cursor support.
 * Tests event flag parsing, UIInteractiveWrapper construction, event filtering logic.
 */
class InteractiveEventTest extends BuilderTestBase {
	// ==================== Event Flag Parsing ====================

	@Test
	public function testDefaultEventFlags():Void {
		var result = BuilderTestBase.buildFromSource('
			#test programmable() {
				bitmap(generated(color(100, 30, #666666))): 0, 0
				interactive(100, 30, "btn1"): 0, 0
			}
		', "test");
		Assert.notNull(result);
		Assert.isTrue(result.interactives.length > 0);
		var wrapper = new UIInteractiveWrapper(result.interactives[0], null);
		// Default: EVENT_ALL = 7
		Assert.equals(UIInteractiveWrapper.EVENT_ALL, wrapper.eventFlags);
	}

	@Test
	public function testHoverOnlyEventFlags():Void {
		var result = BuilderTestBase.buildFromSource('
			#test programmable() {
				bitmap(generated(color(100, 30, #666666))): 0, 0
				interactive(100, 30, "btn1", events: [hover]): 0, 0
			}
		', "test");
		var wrapper = new UIInteractiveWrapper(result.interactives[0], null);
		Assert.equals(UIInteractiveWrapper.EVENT_HOVER, wrapper.eventFlags);
	}

	@Test
	public function testClickOnlyEventFlags():Void {
		var result = BuilderTestBase.buildFromSource('
			#test programmable() {
				bitmap(generated(color(100, 30, #666666))): 0, 0
				interactive(100, 30, "btn1", events: [click]): 0, 0
			}
		', "test");
		var wrapper = new UIInteractiveWrapper(result.interactives[0], null);
		Assert.equals(UIInteractiveWrapper.EVENT_CLICK, wrapper.eventFlags);
	}

	@Test
	public function testPushOnlyEventFlags():Void {
		var result = BuilderTestBase.buildFromSource('
			#test programmable() {
				bitmap(generated(color(100, 30, #666666))): 0, 0
				interactive(100, 30, "btn1", events: [push]): 0, 0
			}
		', "test");
		var wrapper = new UIInteractiveWrapper(result.interactives[0], null);
		Assert.equals(UIInteractiveWrapper.EVENT_PUSH, wrapper.eventFlags);
	}

	@Test
	public function testHoverAndClickEventFlags():Void {
		var result = BuilderTestBase.buildFromSource('
			#test programmable() {
				bitmap(generated(color(100, 30, #666666))): 0, 0
				interactive(100, 30, "btn1", events: [hover, click]): 0, 0
			}
		', "test");
		var wrapper = new UIInteractiveWrapper(result.interactives[0], null);
		var expected = UIInteractiveWrapper.EVENT_HOVER | UIInteractiveWrapper.EVENT_CLICK;
		Assert.equals(expected, wrapper.eventFlags);
	}

	@Test
	public function testAllEventsExplicit():Void {
		var result = BuilderTestBase.buildFromSource('
			#test programmable() {
				bitmap(generated(color(100, 30, #666666))): 0, 0
				interactive(100, 30, "btn1", events: [hover, click, push]): 0, 0
			}
		', "test");
		var wrapper = new UIInteractiveWrapper(result.interactives[0], null);
		Assert.equals(UIInteractiveWrapper.EVENT_ALL, wrapper.eventFlags);
	}

	// ==================== Interactive ID ====================

	@Test
	public function testInteractiveId():Void {
		var result = BuilderTestBase.buildFromSource('
			#test programmable() {
				bitmap(generated(color(100, 30, #666666))): 0, 0
				interactive(100, 30, "myButton"): 0, 0
			}
		', "test");
		var wrapper = new UIInteractiveWrapper(result.interactives[0], null);
		Assert.equals("myButton", wrapper.id);
	}

	@Test
	public function testInteractiveIdWithPrefix():Void {
		var result = BuilderTestBase.buildFromSource('
			#test programmable() {
				bitmap(generated(color(100, 30, #666666))): 0, 0
				interactive(100, 30, "myButton"): 0, 0
			}
		', "test");
		var wrapper = new UIInteractiveWrapper(result.interactives[0], "panel");
		Assert.equals("panel.myButton", wrapper.id);
	}

	// ==================== Interactive Metadata ====================

	@Test
	public function testInteractiveMetadataString():Void {
		var result = BuilderTestBase.buildFromSource('
			#test programmable() {
				bitmap(generated(color(100, 30, #666666))): 0, 0
				interactive(100, 30, "btn1", action => "buy"): 0, 0
			}
		', "test");
		var wrapper = new UIInteractiveWrapper(result.interactives[0], null);
		Assert.notNull(wrapper.metadata);
		Assert.isTrue(wrapper.metadata.has("action"));
	}

	@Test
	public function testInteractiveBindMetadata():Void {
		var result = BuilderTestBase.buildFromSource('
			#test programmable(status:[normal,hover]=normal) {
				bitmap(generated(color(100, 30, #666666))): 0, 0
				interactive(100, 30, "btn1", bind => "status"): 0, 0
			}
		', "test");
		var wrapper = new UIInteractiveWrapper(result.interactives[0], null);
		Assert.isTrue(wrapper.metadata.has("bind"));
	}

	// ==================== Disabled State ====================

	@Test
	public function testDisabledInitiallyFalse():Void {
		var result = BuilderTestBase.buildFromSource('
			#test programmable() {
				bitmap(generated(color(100, 30, #666666))): 0, 0
				interactive(100, 30, "btn1"): 0, 0
			}
		', "test");
		var wrapper = new UIInteractiveWrapper(result.interactives[0], null);
		Assert.isFalse(wrapper.disabled);
	}

	@Test
	public function testDisabledCanBeSet():Void {
		var result = BuilderTestBase.buildFromSource('
			#test programmable() {
				bitmap(generated(color(100, 30, #666666))): 0, 0
				interactive(100, 30, "btn1"): 0, 0
			}
		', "test");
		var wrapper = new UIInteractiveWrapper(result.interactives[0], null);
		wrapper.disabled = true;
		Assert.isTrue(wrapper.disabled);
	}

	// ==================== Event Constants ====================

	@Test
	public function testEventConstants():Void {
		Assert.equals(1, UIInteractiveWrapper.EVENT_HOVER);
		Assert.equals(2, UIInteractiveWrapper.EVENT_CLICK);
		Assert.equals(4, UIInteractiveWrapper.EVENT_PUSH);
		Assert.equals(7, UIInteractiveWrapper.EVENT_ALL);
	}

	// ==================== Hovered State ====================

	@Test
	public function testHoveredInitiallyFalse():Void {
		var result = BuilderTestBase.buildFromSource('
			#test programmable() {
				bitmap(generated(color(100, 30, #666666))): 0, 0
				interactive(100, 30, "btn1"): 0, 0
			}
		', "test");
		var wrapper = new UIInteractiveWrapper(result.interactives[0], null);
		Assert.isFalse(wrapper.hovered);
	}

	// ==================== Cursor Support ====================

	@Test
	public function testCursorDefaultPointer():Void {
		var result = BuilderTestBase.buildFromSource('
			#test programmable() {
				bitmap(generated(color(100, 30, #666666))): 0, 0
				interactive(100, 30, "btn1"): 0, 0
			}
		', "test");
		var wrapper = new UIInteractiveWrapper(result.interactives[0], null);
		// Default interactive cursor is Button (pointer)
		Assert.equals(hxd.Cursor.Button, wrapper.getCursor());
	}

	@Test
	public function testCursorExplicitPointer():Void {
		var result = BuilderTestBase.buildFromSource('
			#test programmable() {
				bitmap(generated(color(100, 30, #666666))): 0, 0
				interactive(100, 30, "btn1", cursor => "pointer"): 0, 0
			}
		', "test");
		var wrapper = new UIInteractiveWrapper(result.interactives[0], null);
		Assert.equals(hxd.Cursor.Button, wrapper.getCursor());
	}

	@Test
	public function testCursorDisabledFallback():Void {
		// Without cursor.disabled metadata, disabled state falls back to getDefaultCursor (= Default)
		var result = BuilderTestBase.buildFromSource('
			#test programmable() {
				bitmap(generated(color(100, 30, #666666))): 0, 0
				interactive(100, 30, "btn1"): 0, 0
			}
		', "test");
		var wrapper = new UIInteractiveWrapper(result.interactives[0], null);
		wrapper.disabled = true;
		Assert.equals(hxd.Cursor.Default, wrapper.getCursor());
	}

	@Test
	public function testCursorHoveredFallback():Void {
		// Without cursor.hover metadata, hovered state falls back to base cursor.
		// Use cursor => "move" so base cursor is Move (not default Button),
		// proving that hover actually returns the base cursor, not a hardcoded default.
		var result = BuilderTestBase.buildFromSource('
			#test programmable() {
				bitmap(generated(color(100, 30, #666666))): 0, 0
				interactive(100, 30, "btn1", cursor => "move"): 0, 0
			}
		', "test");
		var wrapper = new UIInteractiveWrapper(result.interactives[0], null);
		// Before hover: base cursor is Move
		Assert.equals(hxd.Cursor.Move, wrapper.getCursor());
		// Simulate hover via Dynamic cast (hovered is (default, null) property)
		var dyn:Dynamic = wrapper;
		dyn.hovered = true;
		// Hovered cursor should fall back to base cursor (Move), not default interactive cursor (Button)
		Assert.equals(hxd.Cursor.Move, wrapper.getCursor());
	}

	@Test
	public function testCursorExplicitMove():Void {
		var result = BuilderTestBase.buildFromSource('
			#test programmable() {
				bitmap(generated(color(100, 30, #666666))): 0, 0
				interactive(100, 30, "btn1", cursor => "move"): 0, 0
			}
		', "test");
		var wrapper = new UIInteractiveWrapper(result.interactives[0], null);
		Assert.equals(hxd.Cursor.Move, wrapper.getCursor());
	}

	@Test
	public function testCursorManagerGetRegistered():Void {
		var cursor = CursorManager.getCursor("pointer");
		Assert.equals(hxd.Cursor.Button, cursor);
	}

	@Test
	public function testCursorManagerGetUnregistered():Void {
		var cursor = CursorManager.getCursor("nonexistent");
		Assert.isNull(cursor);
	}

	@Test
	public function testCursorUnknownNameThrows():Void {
		var result = BuilderTestBase.buildFromSource('
			#test programmable() {
				bitmap(generated(color(100, 30, #666666))): 0, 0
				interactive(100, 30, "btn1", cursor => "xyzzy"): 0, 0
			}
		', "test");
		try {
			var wrapper = new UIInteractiveWrapper(result.interactives[0], null);
			Assert.fail("Should throw for unregistered cursor name");
		} catch (e:Dynamic) {
			Assert.isTrue(Std.string(e).indexOf("xyzzy") >= 0);
		}
	}

	// ==================== Cursor State Metadata ====================

	@Test
	public function testCursorExplicitHoverState():Void {
		var result = BuilderTestBase.buildFromSource('
			#test programmable() {
				bitmap(generated(color(100, 30, #666666))): 0, 0
				interactive(100, 30, "btn1", cursor.hover => "move"): 0, 0
			}
		', "test");
		var wrapper = new UIInteractiveWrapper(result.interactives[0], null);
		// Non-hovered: default interactive cursor (Button)
		Assert.equals(hxd.Cursor.Button, wrapper.getCursor());
		// Simulate hover via Dynamic cast (hovered is (default, null) property)
		var dyn:Dynamic = wrapper;
		dyn.hovered = true;
		// Hovered: explicit cursor.hover => "move" overrides base cursor
		Assert.equals(hxd.Cursor.Move, wrapper.getCursor());
	}

	@Test
	public function testCursorExplicitDisabledState():Void {
		var result = BuilderTestBase.buildFromSource('
			#test programmable() {
				bitmap(generated(color(100, 30, #666666))): 0, 0
				interactive(100, 30, "btn1", cursor.disabled => "text"): 0, 0
			}
		', "test");
		var wrapper = new UIInteractiveWrapper(result.interactives[0], null);
		// Non-disabled: default interactive cursor (Button)
		Assert.equals(hxd.Cursor.Button, wrapper.getCursor());
		// Set disabled
		wrapper.disabled = true;
		// Disabled: explicit cursor.disabled => "text" overrides default disabled cursor
		Assert.equals(hxd.Cursor.TextInput, wrapper.getCursor());
	}

	@Test
	public function testCursorHoverAndDisabledCombined():Void {
		var result = BuilderTestBase.buildFromSource('
			#test programmable() {
				bitmap(generated(color(100, 30, #666666))): 0, 0
				interactive(100, 30, "btn1", cursor.hover => "move", cursor.disabled => "text"): 0, 0
			}
		', "test");
		var wrapper = new UIInteractiveWrapper(result.interactives[0], null);
		// Base state: default interactive cursor (Button)
		Assert.equals(hxd.Cursor.Button, wrapper.getCursor());
		// Hovered: cursor.hover => "move"
		var dyn:Dynamic = wrapper;
		dyn.hovered = true;
		Assert.equals(hxd.Cursor.Move, wrapper.getCursor());
		// Clear hover, set disabled
		dyn.hovered = false;
		wrapper.disabled = true;
		Assert.equals(hxd.Cursor.TextInput, wrapper.getCursor());
		// Both hovered AND disabled: disabled takes priority
		dyn.hovered = true;
		Assert.equals(hxd.Cursor.TextInput, wrapper.getCursor());
	}

	@Test
	public function testCursorInvalidSuffixThrows():Void {
		var result = BuilderTestBase.buildFromSource('
			#test programmable() {
				bitmap(generated(color(100, 30, #666666))): 0, 0
				interactive(100, 30, "btn1", cursor.foobar => "pointer"): 0, 0
			}
		', "test");
		try {
			var wrapper = new UIInteractiveWrapper(result.interactives[0], null);
			Assert.fail("Should throw for invalid cursor suffix");
		} catch (e:Dynamic) {
			Assert.isTrue(Std.string(e).indexOf("foobar") >= 0);
		}
	}

	// ==================== containsPoint allocation hygiene ====================
	// containsPoint runs every mouse-move per registered interactive — card hand
	// targeting iterates every drop target on every drag tick. The defensive
	// copy that protects the caller's Point from globalToLocal's in-place mutation
	// must be cached, not allocated per call.

	@Test
	public function testContainsPointReusesStaticScratchAcrossCalls():Void {
		var result = BuilderTestBase.buildFromSource('
			#test programmable() {
				bitmap(generated(color(100, 30, #666666))): 0, 0
				interactive(100, 30, "btn1"): 0, 0
			}
		', "test");
		var wrapper = new UIInteractiveWrapper(result.interactives[0], null);

		// Prime the static scratch.
		var probe = new h2d.col.Point(10, 10);
		wrapper.containsPoint(probe);
		var cached:Dynamic = Reflect.field(UIInteractiveWrapper, "_scratchPt");
		Assert.notNull(cached,
			"UIInteractiveWrapper should expose a cached static _scratchPt h2d.col.Point after containsPoint — got null");

		// Subsequent calls (with different point instances) must reuse the same Point.
		wrapper.containsPoint(new h2d.col.Point(20, 20));
		Assert.equals(cached, Reflect.field(UIInteractiveWrapper, "_scratchPt"),
			"containsPoint must reuse the cached static _scratchPt (no per-call allocation)");

		wrapper.containsPoint(new h2d.col.Point(50, 50));
		Assert.equals(cached, Reflect.field(UIInteractiveWrapper, "_scratchPt"),
			"containsPoint must reuse the cached static _scratchPt across calls");
	}

	// ==================== Hidden conditional-arm interactive is not exposed as a click target ====
	// An interactive eagerly built in the true arm of a runtime-builder conditional must stop being
	// exposed via getInteractives() once the condition flips false. The flip detaches the object from
	// the scene graph (removeChild) but leaves its registration in the static interactives list at
	// stale coords; getInteractives() must reflect the live graph (as codegen does), so the screen's
	// syncInteractivesFrom diff drops the stale wrapper instead of leaving a ghost click target.

	static function getInteractiveIds(result:BuilderResult):Array<String> {
		return [
			for (o in result.getInteractives())
				switch o.multiAnimType { case MAInteractive(_, _, id, _): id; default: null; }
		];
	}

	@Test
	public function testHiddenConditionalInteractiveIsNotExposed():Void {
		var result = BuilderTestBase.buildFromSource('
			#test programmable(open:bool=true) {
				@(open=>true) interactive(100, 30, "btn1"): 0, 0
			}
		', "test", Incremental);

		// Visible arm: interactive is exposed.
		Assert.isTrue(getInteractiveIds(result).indexOf("btn1") >= 0,
			"interactive should be exposed by getInteractives() while the conditional arm is shown");

		// Flip the condition false — the interactive is removed from the scene graph.
		result.setParameter("open", false);
		Assert.equals(-1, getInteractiveIds(result).indexOf("btn1"),
			"interactive must NOT be exposed by getInteractives() after its arm is hidden (ghost click target)");

		// Flip back true — it is exposed again.
		result.setParameter("open", true);
		Assert.isTrue(getInteractiveIds(result).indexOf("btn1") >= 0,
			"interactive should be exposed by getInteractives() again after its arm is shown");
	}

	@Test
	public function testHiddenConditionalNestedInteractiveIsNotExposed():Void {
		// The interactive sits below an extra container inside the hidden arm, so its immediate parent
		// stays non-null when the arm is detached — only an ancestor goes null. getInteractives() must
		// still drop it (reachability walk, not just immediate-parent check).
		var result = BuilderTestBase.buildFromSource('
			#test programmable(open:bool=true) {
				@(open=>true) layers() {
					interactive(100, 30, "nested"): 0, 0
				}
			}
		', "test", Incremental);

		Assert.isTrue(getInteractiveIds(result).indexOf("nested") >= 0,
			"nested interactive should be exposed while its conditional arm is shown");

		result.setParameter("open", false);
		Assert.equals(-1, getInteractiveIds(result).indexOf("nested"),
			"nested interactive must NOT be exposed after its arm is hidden (ancestor detached, immediate parent still set)");

		result.setParameter("open", true);
		Assert.isTrue(getInteractiveIds(result).indexOf("nested") >= 0,
			"nested interactive should be exposed again after its arm is shown");
	}

	@Test
	public function testContainsPointDoesNotMutateCallerPoint():Void {
		// Regression guard: a tempting "fix" is to pass `pos` straight into globalToLocal
		// to avoid the allocation. But globalToLocal mutates in place, and callers
		// (UICardHandTargeting, UIDefaultController.getEventElements) pass the SAME
		// scratch Point across an iteration over multiple interactives. Mutating it
		// would corrupt iteration N+1's input. containsPoint must leave pos untouched.
		var result = BuilderTestBase.buildFromSource('
			#test programmable() {
				bitmap(generated(color(100, 30, #666666))): 0, 0
				interactive(100, 30, "btn1"): 0, 0
			}
		', "test");
		// Position the interactive so globalToLocal is NOT identity — only then can
		// mutation of pos be observed (identity transform would leave pos unchanged
		// even with the wrong fix).
		result.interactives[0].setPosition(40, 25);
		var wrapper = new UIInteractiveWrapper(result.interactives[0], null);

		var pos = new h2d.col.Point(123.0, 77.0);
		wrapper.containsPoint(pos);
		Assert.floatEquals(123.0, pos.x, 0.001,
			"containsPoint must not mutate caller's pos.x (would corrupt iteration over multiple interactives)");
		Assert.floatEquals(77.0, pos.y, 0.001,
			"containsPoint must not mutate caller's pos.y");
	}

	// ==================== Keys placed by staticRef / dynamicRef register on the screen ====================
	// The screen registers whatever result.getInteractives() lists. A key declared inside a
	// programmable that the screen's programmable places by staticRef or dynamicRef must end up
	// registered (clickable, with its cursor) like a key declared inline.

	@Test
	public function testScreenRegistersInteractivesPlacedByRef():Void {
		var screen = new bh.test.UITestHarness.UITestScreen();
		var result = BuilderTestBase.buildFromSource('
			#key programmable(id:string="k") {
				interactive(20, 20, $$id, sound.click => "ui.click"): 0, 0
			}
			#board programmable() {
				staticRef(key, id=>"a"): 0, 0
				dynamicRef(key, id=>"b"): 20, 0
			}
		', "board", null, Incremental);
		screen.addInteractives(result);
		Assert.notNull(screen.getInteractive("a"), "the key placed by staticRef is registered on the screen");
		Assert.notNull(screen.getInteractive("b"), "the key placed by dynamicRef is registered on the screen");
	}

	// ==================== Buttons and touch (UI-44) ====================

	static function clickWrapper(?meta:String):UIInteractiveWrapper {
		final m = meta == null ? "" : ", " + meta;
		final result = BuilderTestBase.buildFromSource('
			#test programmable() {
				interactive(100, 30, "btn"' + m + '): 0, 0
			}
		', "test");
		return new UIInteractiveWrapper(result.interactives[0], null);
	}

	static function press(w:UIInteractiveWrapper, mock:bh.test.UITestHarness.MockControllable, event:bh.ui.UIElement.UIElementEvents):Void {
		w.onEvent(bh.test.UITestHarness.createEventWrapper(event, mock));
	}

	/** Makes the UI take the next events as a finger's (true) or the mouse's (false). */
	static function pointerIs(touch:Bool):Void {
		final e = new hxd.Event(EMove);
		e.touchId = touch ? 1 : 0;
		@:privateAccess bh.ui.controllers.UIController.PointerEvent.note(e);
	}

	@Test
	public function testRightAndMiddleClicksAreUIClickOther():Void {
		final w = clickWrapper();
		final mock = new bh.test.UITestHarness.MockControllable();
		press(w, mock, OnPush(1));
		Assert.equals(0, mock.eventCount(), "a right press sends nothing");
		press(w, mock, OnRelease(1));
		Assert.isTrue(mock.hasInteractiveEvent(UIClickOther(1)), "a right click is UIClickOther(1)");
		Assert.isFalse(mock.hasInteractiveEvent(UIClick), "a right click is no UIClick");
		Assert.isFalse(mock.outsideClickTracking, "a right press tracks no outside click");
		mock.clearEvents();
		press(w, mock, OnPush(2));
		press(w, mock, OnRelease(2));
		Assert.isTrue(mock.hasInteractiveEvent(UIClickOther(2)), "a middle click is UIClickOther(2)");
		mock.clearEvents();
		press(w, mock, OnPush(0));
		press(w, mock, OnRelease(0));
		Assert.isTrue(mock.hasInteractiveEvent(UIPush), "a left press is UIPush");
		Assert.isTrue(mock.hasInteractiveEvent(UIClick), "a left click is UIClick");
	}

	@Test
	public function testUIClickOtherNeedsTheClickFlag():Void {
		final w = clickWrapper("events: [hover, push]");
		final mock = new bh.test.UITestHarness.MockControllable();
		press(w, mock, OnPush(1));
		press(w, mock, OnRelease(1));
		Assert.equals(0, mock.eventCount(), "an interactive that takes no click sends no UIClickOther");
	}

	/** A finger's pointer (touch id `id`), as the UI finds it for that finger's events. */
	static function finger(id:Int = 1):bh.ui.controllers.UIController.Pointer {
		final e = new hxd.Event(EPush);
		e.touchId = id;
		return bh.ui.controllers.UIController.PointerEvent.pointerOf(e);
	}

	static function fingerControl(id:Int = 1):bh.test.UITestHarness.MockControllable {
		return new bh.test.UITestHarness.MockControllable(finger(id));
	}

	@Test
	public function testAFingerHeldIsALongPress():Void {
		final w = clickWrapper();
		final mock = fingerControl();
		press(w, mock, OnPush(0));
		Assert.isTrue(mock.hasInteractiveEvent(UIPush), "the finger's press is a UIPush");
		w.update(0.3);
		Assert.isFalse(mock.hasInteractiveEvent(UIClickOther(1)), "not yet a long press at 0.3 s");
		w.update(0.3);
		Assert.isTrue(mock.hasInteractiveEvent(UIClickOther(1)), "held past 0.5 s: UIClickOther(1)");
		mock.clearEvents();
		w.update(1.0);
		Assert.equals(0, mock.eventCount(), "a long press fires once");
		press(w, mock, OnRelease(0));
		Assert.isFalse(mock.hasInteractiveEvent(UIClick), "the lift after a long press is no UIClick");
		// the next tap is a tap again
		press(w, mock, OnPush(0));
		w.update(0.1);
		press(w, mock, OnRelease(0));
		Assert.isTrue(mock.hasInteractiveEvent(UIClick), "a short tap after a long press is a UIClick");
	}

	@Test
	public function testATapIsNoLongPressAndTheMouseMakesNone():Void {
		final w = clickWrapper();
		final mock = fingerControl();
		press(w, mock, OnPush(0));
		w.update(0.2);
		press(w, mock, OnRelease(0));
		w.update(1.0);
		Assert.isTrue(mock.hasInteractiveEvent(UIClick), "a short tap is a UIClick");
		Assert.isFalse(mock.hasInteractiveEvent(UIClickOther(1)), "and no long press");
		// a finger that slides off is no long press
		mock.clearEvents();
		press(w, mock, OnPush(0));
		press(w, mock, OnLeave);
		w.update(1.0);
		Assert.isFalse(mock.hasInteractiveEvent(UIClickOther(1)), "a finger that slid off makes no long press");
		final mouse = new bh.test.UITestHarness.MockControllable();
		press(w, mouse, OnPush(0));
		w.update(1.0);
		Assert.isFalse(mouse.hasInteractiveEvent(UIClickOther(1)), "the mouse held makes no long press");
		press(w, mouse, OnRelease(0));
		Assert.isTrue(mouse.hasInteractiveEvent(UIClick), "the mouse held still clicks");
	}

	@Test
	public function testLongPressMetadataWins():Void {
		final quick = clickWrapper("longPress:float => 0.1");
		final mock = fingerControl();
		press(quick, mock, OnPush(0));
		quick.update(0.15);
		Assert.isTrue(mock.hasInteractiveEvent(UIClickOther(1)), "longPress => 0.1: a long press at 0.15 s");
		press(quick, mock, OnRelease(0));
		final none = clickWrapper("longPress:float => 0");
		mock.clearEvents();
		press(none, mock, OnPush(0));
		none.update(5.0);
		press(none, mock, OnRelease(0));
		Assert.isFalse(mock.hasInteractiveEvent(UIClickOther(1)), "longPress => 0: none");
		Assert.isTrue(mock.hasInteractiveEvent(UIClick), "longPress => 0: the lift clicks");
	}

	@Test
	public function testAnInteractiveEventCarriesItsPointer():Void {
		final w = clickWrapper();
		final first = fingerControl(1);
		final second = fingerControl(2);
		press(w, first, OnPush(0));
		press(w, first, OnRelease(0));
		final pointerOf = (mock:bh.test.UITestHarness.MockControllable) -> switch mock.recordedEvents[mock.recordedEvents.length - 1].event {
			case UIInteractiveEvent(_, _, _, pointer): pointer;
			default: null;
		};
		Assert.equals(first.pointer, pointerOf(first), "the first finger's click carries the first finger");
		Assert.equals(bh.ui.controllers.UIController.PointerKind.Touch, pointerOf(first).kind, "a finger's kind is Touch");
		press(w, second, OnPush(0));
		Assert.equals(second.pointer, pointerOf(second), "the second finger's press carries the second finger");
		Assert.isTrue(first.pointer != second.pointer, "two fingers are two pointers");
		final mouse = new bh.test.UITestHarness.MockControllable();
		press(w, mouse, OnEnter);
		Assert.equals(bh.ui.controllers.UIController.Pointer.mouse, pointerOf(mouse), "the mouse's hover carries the mouse");
	}

	@Test
	public function testAnotherFingersLiftLeavesALongPressAlone():Void {
		final w = clickWrapper();
		final holding = fingerControl(1);
		final other = fingerControl(2);
		press(w, holding, OnPush(0));
		w.update(0.3);
		press(w, other, OnPush(0));
		press(w, other, OnRelease(0));
		Assert.isTrue(other.hasInteractiveEvent(UIClick), "another finger's tap is its own click");
		holding.clearEvents();
		w.update(0.3);
		Assert.isTrue(holding.hasInteractiveEvent(UIClickOther(1)), "the held finger still makes its long press");
		press(w, holding, OnRelease(0));
		Assert.isFalse(holding.hasInteractiveEvent(UIClick), "the long-pressing finger's lift is no click");
	}

	@Test
	public function testAFingerPressedAgainIsANewPointer():Void {
		final first = finger(7);
		Assert.equals(first, finger(7), "every event of a finger on the screen carries one pointer");
		final lift = new hxd.Event(ERelease);
		lift.touchId = 7;
		@:privateAccess bh.ui.controllers.UIController.PointerEvent.lifted(lift);
		Assert.isTrue(first != finger(7), "pressed again after its lift, a finger is a new pointer");
		final mouseEvent = new hxd.Event(EPush);
		final key = new hxd.Event(EKeyDown);
		key.touchId = 3;
		Assert.equals(bh.ui.controllers.UIController.Pointer.mouse, bh.ui.controllers.UIController.PointerEvent.pointerOf(key), "a key is the mouse's");
		Assert.equals(bh.ui.controllers.UIController.Pointer.mouse, bh.ui.controllers.UIController.PointerEvent.pointerOf(mouseEvent), "the mouse is one pointer");
	}

	@Test
	public function testTheScreenSaysWhatMadeTheLastPointerEvent():Void {
		final screen = new bh.test.UITestHarness.UITestScreen();
		pointerIs(true);
		Assert.equals(bh.ui.controllers.UIController.PointerKind.Touch, screen.lastPointerKind, "a finger");
		final key = new hxd.Event(EKeyDown);
		@:privateAccess bh.ui.controllers.UIController.PointerEvent.note(key);
		Assert.equals(bh.ui.controllers.UIController.PointerKind.Touch, screen.lastPointerKind, "a key changes nothing");
		pointerIs(false);
		Assert.equals(bh.ui.controllers.UIController.PointerKind.Mouse, screen.lastPointerKind, "the mouse");
	}
}
