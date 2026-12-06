package bh.ui.controllers;

import bh.ui.UIElement;
// import bh.ui.controllers.UIController.EventWrapper;
import bh.ui.controllers.UIController;
import bh.base.CursorManager;
import h2d.col.Point;

private class CaptureEventsImpl implements CaptureEventsControl {
	public var start = false;
	public var stop = false;
	public var target:Null<UIElement>;

	public function new() {}

	public function startCapture() {
		start = true;
	}

	public function stopCapture() {
		stop = true;
	}

	public function reset() {
		start = false;
		stop = false;
	}

	public function toString() {
		return 'start:$start, stop:$stop, target:$target';
	}

	public function isCapturing() {
		return target != null;
	}
}

/**
	A controller's outside-click subscriptions (`Controllable.trackOutsideClick`), shared by its
	pointers' controls. A subscription made in a press belongs to the pointer pressing, so another
	finger's release elsewhere does not end it (one finger holds a button while another taps); one
	made with no pointer down, or whose pointer has lifted, answers any pointer's release.
**/
@:nullSafety
private class OutsideClicks {
	final elements:Array<UIElement> = [];
	final owners:Array<Null<Pointer>> = [];

	public function new() {}

	public function track(element:UIElement, owner:Null<Pointer>, enabled:Bool) {
		final i = elements.indexOf(element);
		if (enabled) {
			if (i < 0) {
				elements.push(element);
				owners.push(owner);
			} else
				owners[i] = owner;
		} else if (i >= 0) {
			elements.splice(i, 1);
			owners.splice(i, 1);
		}
	}

	/** The elements a release by `pointer` was outside of: its subscriptions and those of no pointer,
	 *  taken off; `top`, the element released over, stays subscribed, no pointer's now. */
	public function release(pointer:Pointer, top:Null<UIElement>):Array<UIElement> {
		final outside:Array<UIElement> = [];
		var i = 0;
		while (i < elements.length) {
			final owner = owners[i];
			if (owner != null && owner != pointer) {
				i++;
			} else if (elements[i] == top) {
				owners[i] = null;
				i++;
			} else {
				outside.push(elements[i]);
				elements.splice(i, 1);
				owners.splice(i, 1);
			}
		}
		return outside;
	}

	/** A pointer gone: what it subscribed answers any pointer's release from now on. */
	public function forget(pointer:Pointer) {
		for (i in 0...owners.length)
			if (owners[i] == pointer)
				owners[i] = null;
	}
}

/** One pointer's control: what it is over, what it captured; the `control` of its events. */
@:nullSafety
private class ControllableImpl implements Controllable {
	public var pointer(default, null):Pointer;
	public var captureEvents(default, null):CaptureEventsImpl;

	/** The element this pointer is over: the mouse's until it moves off, a finger's from its press to its lift. */
	public var over:Null<UIElement> = null;

	final controller:UIController;
	final outside:OutsideClicks;
	// Set by controller before dispatching onEvent, cleared after.
	var currentElement:Null<UIElement> = null;
	// The event being dispatched is this pointer's press
	var pressing = false;

	public function new(controller:UIController, outside:OutsideClicks, pointer:Pointer) {
		this.controller = controller;
		this.outside = outside;
		this.pointer = pointer;
		this.captureEvents = new CaptureEventsImpl();
	}

	public function trackOutsideClick(enabled:Bool) {
		final element = currentElement;
		if (element == null)
			return;
		outside.track(element, pressing ? pointer : null, enabled);
	}

	public function setContext(element:UIElement, pressing:Bool) {
		currentElement = element;
		this.pressing = pressing;
	}

	public function clearContext() {
		currentElement = null;
		pressing = false;
	}

	public function pushEvent(event:UIScreenEvent, source:UIElement) {
		controller.onScreenEvent(event, source);
	}
}

@:nullSafety
class UIDefaultController implements UIController {
	#if MULTIANIM_ALLOC_TRACK
	// Allocation watchdog for tests. Gated behind MULTIANIM_ALLOC_TRACK so the
	// per-construction increment vanishes from production builds; getEventElements
	// fires on every mouse move / click / wheel / key, so its scratch must not
	// reallocate per call.
	public static var hitsCreationCount:Int = 0;
	#end

	// The subscriptions every pointer's control shares
	final outside = new OutsideClicks();
	/** The mouse's control: keys and the wheel go through it too. */
	final mouseControl:ControllableImpl;
	/** A control for each finger on the screen, made at its first event and dropped at its lift. */
	final fingerControls:Array<ControllableImpl> = [];
	// The cursor updateCursor last set, and CursorManager's override version then: as a new
	// controller starts, the default with no override changed, so it sets nothing until the
	// mouse moves onto something with a cursor of its own (or an override comes or goes)
	var lastCursor:hxd.Cursor = CursorManager.getDefaultCursor();
	var lastOverrideVersion:Int = CursorManager.getOverrideVersion();
	final integration:bh.ui.controllers.UIController.UIControllerScreenIntegration;

	public var exitResponse:Null<Dynamic> = null;

	// State threaded into the cached update callback so update() doesn't
	// allocate a fresh closure per frame on HL. The callback below reads
	// _updateDt and forwards to redrawAndUpdate.
	var _updateDt:Float = 0;
	final _updateCallback:UIElement->Void;

	// Scratch buffer reused across getEventElements calls — avoids per-event
	// Array allocation on every mouse move/click/wheel/key.
	final _hits:Array<UIElement> = [];

	// State threaded into the cached hit-test callback so getEventElements
	// doesn't allocate a fresh closure capturing `pos` per input event.
	var _hitsPos:Null<Point> = null;
	final _hitsCallback:UIElement->Void;

	// Stable sort comparator: higher eventPriority first, then the one drawn on top, registration
	// order for two with no draw order between them. Hoisted to a static field so it's allocated
	// once per program rather than per getEventElements call.
	static final _priorityComparator:(UIElement, UIElement) -> Int = (a, b) -> {
		final pa = Std.isOfType(a, UIElementPriority) ? (cast(a, UIElementPriority)).eventPriority : 0;
		final pb = Std.isOfType(b, UIElementPriority) ? (cast(b, UIElementPriority)).eventPriority : 0;
		return pa != pb ? pb - pa : compareDrawOrder(a.getObject(), b.getObject());
	};

	/**
		Negative when `a` is drawn over `b`, positive when under it, 0 when neither can be told (no
		object, or two objects in no one tree). Children are drawn in order, so of two under one parent
		the later is on top (an `h2d.Layers` keeps its children sorted by layer), and a child over its
		own parent.
	**/
	static function compareDrawOrder(a:Null<h2d.Object>, b:Null<h2d.Object>):Int {
		if (a == null || b == null || a == b)
			return 0;
		final depthA = depthOf(a);
		final depthB = depthOf(b);
		var x:h2d.Object = a;
		var y:h2d.Object = b;
		for (_ in depthB...depthA)
			x = x.parent;
		for (_ in depthA...depthB)
			y = y.parent;
		if (x == y)
			return depthB - depthA;
		while (x.parent != y.parent) {
			x = x.parent;
			y = y.parent;
		}
		final parent = x.parent;
		return parent == null ? 0 : parent.getChildIndex(y) - parent.getChildIndex(x);
	}

	static function depthOf(object:h2d.Object):Int {
		var depth = 0;
		var o = object.parent;
		while (o != null) {
			depth++;
			o = o.parent;
		}
		return depth;
	}

	public function new(integration) {
		this.integration = integration;
		// Initialise _updateCallback before passing `this` to ControllableImpl —
		// null-safety requires all final fields assigned before `this` leaks.
		// The closure body runs later (every frame), so the analyzer's
		// "this not fully initialised" complaint is a false positive here.
		this._updateCallback = function(element:UIElement):Void {
			@:nullSafety(Off) redrawAndUpdate(element, _updateDt);
		};
		this._hitsCallback = function(element:UIElement):Void {
			@:nullSafety(Off) if (isShown(element.getObject()) && element.containsPoint(_hitsPos)) _hits.push(element);
		};
		this.mouseControl = new ControllableImpl(this, outside, Pointer.mouse);
		#if MULTIANIM_ALLOC_TRACK
		hitsCreationCount++;
		#end
	}

	public function getDebugName():String {
		return "default UI controller";
	}

	/**
		Whether an element's object is shown: it and every parent of it visible. Only a shown element
		takes the pointer (a click, a move, the wheel, a key): one hidden by `getObject().visible =
		false`, or under a hidden parent (an `@()` arm that is not shown), passes it to the next one
		under the pointer, so two controls swapped in one place (Deal and Hit) need no check of which
		sent the click. An element with no object is taken as shown.
	**/
	public static function isShown(object:Null<h2d.Object>):Bool {
		var o = object;
		while (o != null) {
			if (!o.visible)
				return false;
			o = o.parent;
		}
		return true;
	}

	/** Returns true if the event was consumed (default), false if it should bubble. */
	function handleEvent(element:UIElement, event, eventPos:Point, control:ControllableImpl):Bool {
		if (element == null)
			return false;
		if (Std.isOfType(element, StandardUIElementEvents)) {
			final wrapper:UIElementEventWrapper = {
				event: event,
				eventPos: eventPos,
				control: control,
				consumed: true
			};

			final captureEvents = control.captureEvents;
			// Set context so trackOutsideClick() knows which element is calling, and in whose press
			switch (event) {
				case OnPush(_):
					control.setContext(element, true);
				case OnRelease(_), OnReleaseOutside(_):
					control.setContext(element, false);
				default:
			}
			cast(element, StandardUIElementEvents).onEvent(wrapper);
			control.clearContext();
			if (captureEvents.start == false && captureEvents.stop == false)
				return wrapper.consumed;
			if (captureEvents.start && captureEvents.target == null)
				captureEvents.target = element;
			if (captureEvents.stop && captureEvents.target != null)
				captureEvents.target = null;
			// else throw 'invalid drag state ${captureEvents}';
			captureEvents.reset();
			return wrapper.consumed;
		}
		return false;
	}

	/** The pointer's control, made for a finger at its first event. */
	function controlOf(pointer:Pointer):ControllableImpl {
		if (pointer.kind == Mouse)
			return mouseControl;
		for (control in fingerControls)
			if (control.pointer == pointer)
				return control;
		final control = new ControllableImpl(this, outside, pointer);
		fingerControls.push(control);
		return control;
	}

	public function handleClick(mousePoint:Point, button:Int, release:Bool, eventWrapper:EventWrapper) {
		final control = controlOf(eventWrapper.pointer);
		final touch = control.pointer.isTouch();
		// A finger arrives with its press: no move brought it over the control, as a mouse's does
		if (touch && !release)
			handleMove(mousePoint, eventWrapper);
		final elements = getEventElements(mousePoint, control);
		final topElement = elements.length > 0 ? elements[0] : null;
		if (integration.dispatchMouseClick(mousePoint, button, release) == false) {
			// Consumed by a component (e.g. card hand drag release).
			// Still process outside-click so panels/dropdowns close correctly.
			if (release) {
				for (value in outside.release(control.pointer, topElement))
					handleEvent(value, OnReleaseOutside(button), mousePoint, control);
			}
			if (touch && release)
				lift(control, mousePoint);
			return;
		}
		if (release) {
			for (value in outside.release(control.pointer, topElement))
				handleEvent(value, OnReleaseOutside(button), mousePoint, control);
		}
		for (element in elements) {
			if (handleEvent(element, release ? OnRelease(button) : OnPush(button), mousePoint, control))
				break;
		}
		if (touch && release)
			lift(control, mousePoint);
	}

	/** A lifted finger is nowhere: unlike a mouse it will not move off what it was over. Its control
	 *  goes, its capture with it. */
	function lift(control:ControllableImpl, pos:Point) {
		final over = control.over;
		control.over = null;
		if (over != null)
			leave(over, control, pos);
		control.captureEvents.target = null;
		control.captureEvents.reset();
		fingerControls.remove(control);
		outside.forget(control.pointer);
	}

	/** Whether a pointer other than `control`'s is over `element`. */
	function overByAnother(element:UIElement, control:ControllableImpl):Bool {
		if (mouseControl != control && mouseControl.over == element)
			return true;
		for (other in fingerControls)
			if (other != control && other.over == element)
				return true;
		return false;
	}

	/** `OnEnter` when the first pointer comes over an element; one already there has had it. */
	function enter(element:UIElement, control:ControllableImpl, pos:Point) {
		if (!overByAnother(element, control))
			handleEvent(element, OnEnter, pos, control);
	}

	/** `OnLeave` when the last pointer over an element leaves it. */
	function leave(element:UIElement, control:ControllableImpl, pos:Point) {
		if (!overByAnother(element, control))
			handleEvent(element, OnLeave, pos, control);
	}

	public function handleMouseWheel(mousePoint:Point, wheelDelta:Float, eventWrapper:EventWrapper) {
		if (integration.onMouseWheel(mousePoint, wheelDelta) == false) return;
		for (element in getEventElements(mousePoint, mouseControl)) {
			if (handleEvent(element, OnWheel(wheelDelta), mousePoint, mouseControl))
				break;
		}
	}

	function getEventElements(pos:Point, control:ControllableImpl):Array<UIElement> {
		_hits.resize(0);
		final captured = control.captureEvents.target;
		if (captured != null) {
			// A widget disabled while it held the pointer ignores every event, so it never hears the
			// release that would end its capture: the capture ends with it
			if (Std.isOfType(captured, UIElementDisablable) && cast(captured, UIElementDisablable).disabled)
				control.captureEvents.target = null;
			else {
				_hits.push(captured);
				return _hits;
			}
		}
		_hitsPos = pos;
		integration.forEachElement(SETReceiveEvents, _hitsCallback);
		_hitsPos = null;
		if (_hits.length > 1) {
			haxe.ds.ArraySort.sort(_hits, _priorityComparator);
		}
		return _hits;
	}

	public function handleMove(mousePoint:Point, eventWrapper:EventWrapper) {
		final control = controlOf(eventWrapper.pointer);
		if (integration.dispatchMouseMove(mousePoint) == false) return;
		final elements = getEventElements(mousePoint, control);
		final element = elements.length > 0 ? elements[0] : null;

		if (element != null)
			handleEvent(element, OnMouseMove, mousePoint, control);
		final over = control.over;
		if (element != over) {
			control.over = element;
			if (over != null)
				leave(over, control, mousePoint);
			if (element != null)
				enter(element, control, mousePoint);
		}
		// on every move, not only when the hovered element changes: its cursor may follow its state
		updateCursor();
	}

	/**
		Sets the cursor: `CursorManager`'s override while there is one, else the hovered element's,
		else the default. Only when that or the override changed since the controller last set it,
		so a cursor game code sets lasts until the UI's own changes. Run on every move and frame.
	**/
	function updateCursor() {
		final overrideCursor = CursorManager.getOverrideCursor();
		// The mouse's: a finger shows no cursor
		final over = mouseControl.over;
		final cursor = if (overrideCursor != null) overrideCursor else if (over != null && Std.isOfType(over, UIElementCursor))
			(cast(over, UIElementCursor)).getCursor() else CursorManager.getDefaultCursor();
		final version = CursorManager.getOverrideVersion();
		if (version == lastOverrideVersion && Type.enumEq(cursor, lastCursor))
			return;
		lastCursor = cursor;
		lastOverrideVersion = version;
		hxd.System.setCursor(cursor);
	}

	function redrawAndUpdate(element:UIElement, dt:Float) {
		if (Std.isOfType(element, UIElementUpdatable)) {
			(cast(element, UIElementUpdatable)).update(dt);
		}
		if (Std.isOfType(element, UIElementSyncRedraw)) {
			final redrawable = (cast(element, UIElementSyncRedraw));
			if (redrawable.requestRedraw)
				redrawable.doRedraw();
		}
	}

	public function update(dt:Float) {
		_updateDt = dt;
		integration.forEachElement(SETReceiveUpdates, _updateCallback);
		// the hovered element's state may have changed its cursor without the mouse moving
		updateCursor();

		if (exitResponse != null) {
			final retVal = exitResponse;
			exitResponse = null;
			return UIControllerFinished(retVal);
		}
		return UIControllerRunning;
	}

	public function clearState() {
		mouseControl.over = null;
		mouseControl.captureEvents.target = null;
		mouseControl.captureEvents.reset();
		for (control in fingerControls)
			outside.forget(control.pointer);
		fingerControls.resize(0);
	}

	public function lifecycleEvent(event:UIControllerLifecycleEvent) {
		switch event {
			case LifecycleControllerStarted:
			case LifecycleControllerFinished:
		}
	}

	public function handleKey(keyCode:Int, release:Bool, mousePoint:Point, eventWrapper:EventWrapper) {
		if (integration.onKey(keyCode, release) == false) return;
		final elements = getEventElements(mousePoint, mouseControl);
		onScreenEvent(UIKeyPress(keyCode, release), null);
		for (element in elements) {
			if (handleEvent(element, OnKey(keyCode, release), mousePoint, mouseControl))
				break;
		}
	}

	public function otherEvent(sourceEvent:EventWrapper) {}

	public function onScreenEvent(event:UIScreenEvent, source:Null<UIElement>):Void {
		// trace('user event ${event} from ${source}');
		integration.dispatchScreenEvent(event, source);
	}
}
