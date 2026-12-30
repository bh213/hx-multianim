package bh.ui.controllers;

import bh.ui.UIElement;
import h2d.col.Point;

enum UIControllerLifecycleEvent {
	LifecycleControllerStarted;
	LifecycleControllerFinished;
	
}

enum UIControllerResult {
	UIControllerRunning;
	UIControllerFinished(result:Dynamic);
}

interface UIControllerScreenIntegration {
	/** Dispatch event with auto-wiring (autoStatus) handled before screen's onScreenEvent. */
	function dispatchScreenEvent(event:UIScreenEvent, source:Null<UIElement>):Void;
	function forEachElement(type:SubElementsType, fn:UIElement->Void):Void;
	function onKey(keyCode:Int, release:Bool):Bool;
	/** Dispatch mouse move to higher-order components and screen override.
	 *  Always returns true — components are notified but never block interactive processing. */
	function dispatchMouseMove(pos:Point):Bool;
	function onMouseWheel(pos:Point, delta:Float):Bool;
	/** Dispatch mouse click/release to higher-order components.
	 *  Returns false only when a release is consumed (e.g. card hand drag end). */
	function dispatchMouseClick(pos:Point, button:Int, release:Bool):Bool;
}

@:allow(bh.ui.screens.UIScreenBase)
@:allow(bh.ui.screens.ScreenManager)
interface UIController {
	var exitResponse(default, null):Null<Dynamic>;
	function handleClick(mousePos:Point, button:Int, release:Bool, eventWrapper:EventWrapper):Void;
	function handleKey(keyCode:Int, release:Bool, mousePoint:Point, eventWrapper:EventWrapper):Void;
	function handleMouseWheel(mousePoint:Point, wheelDelta:Float, eventWrapper:EventWrapper):Void;
	function handleMove(mousePos:Point, sourceEvent:EventWrapper):Void;
	function otherEvent(sourceEvent:EventWrapper):Void;
	function getDebugName():String;
	function update(dt:Float):UIControllerResult;
	function lifecycleEvent(event:UIControllerLifecycleEvent):Void;
	function onScreenEvent(event:UIScreenEvent, source:Null<UIElement>):Void;
	function clearState():Void;
}

/** What made a pointer event. */
enum PointerKind {
	Mouse;
	Touch;
}

/**
	One pointer: the mouse, or a finger from its press to its lift. Every event of a pointer carries
	the same object, so two are compared with `==`: a finger pressed again is a new one, even when the
	platform gives it the id of an earlier finger.
**/
@:nullSafety
class Pointer {
	/** The mouse, always this object (its id -1). */
	public static final mouse = new Pointer(-1, Mouse);

	/** -1 for the mouse; a finger's touch id from the platform. */
	public final id:Int;

	public final kind:PointerKind;

	@:allow(bh.ui.controllers.PointerEvent)
	function new(id:Int, kind:PointerKind) {
		this.id = id;
		this.kind = kind;
	}

	public inline function isTouch():Bool {
		return kind == Touch;
	}

	public function toString():String {
		return kind == Mouse ? "mouse" : "finger " + id;
	}
}

class PointerEvent {
	/** What made the last press, move or release the UI handled, read in a handler to tell a finger
	 *  from the mouse (`UIScreenBase.lastPointerKind`): `current.kind`. */
	public static var last(get, never):PointerKind;

	/** The pointer of the press, move or release being handled (the last one handled, between
	 *  events). A component that takes `onMouseMove(x, y)` without a pointer reads it here. */
	public static var current(default, null):Pointer = Pointer.mouse;

	// The fingers on the screen by touch id: one Pointer from a finger's press to its lift
	static final fingers:Map<Int, Pointer> = [];

	static function get_last():PointerKind {
		return current.kind;
	}

	@:allow(bh.ui.ControllerEventHandler)
	static function note(event:hxd.Event):Void {
		switch event.kind {
			case EPush | ERelease | EMove:
				current = pointerOf(event);
			default:
		}
	}

	/** After a finger's lift has been handled: its id names a new pointer from its next press. */
	@:allow(bh.ui.ControllerEventHandler)
	static function lifted(event:hxd.Event):Void {
		if (event.kind == ERelease && isTouch(event))
			fingers.remove(event.touchId);
	}

	/** The pointer that made a press, move or release: `Pointer.mouse`, or the finger's own.
	 *  `Pointer.mouse` for any other event (a key, the wheel). */
	public static function pointerOf(event:hxd.Event):Pointer {
		final pointerKind = switch event.kind {
			case EPush | ERelease | EMove: true;
			default: false;
		}
		if (!pointerKind || !isTouch(event))
			return Pointer.mouse;
		final id = event.touchId;
		final known = fingers.get(id);
		if (known != null)
			return known;
		final finger = new Pointer(id, Touch);
		fingers.set(id, finger);
		return finger;
	}

	/**
		Whether a finger made this event. Heaps sets `touchId` on a touch alone, but a mouse event's
		is undefined on JS and 0 on HashLink, where the first finger may be 0 too: there every pointer
		event of a touch platform is a finger's (Heaps sends no mouse events on one).
	**/
	public static function isTouch(event:hxd.Event):Bool {
		#if js
		final id:Null<Int> = event.touchId;
		return id != null;
		#else
		return event.touchId != 0 || hxd.System.getValue(IsTouch);
		#end
	}
}

typedef EventWrapper = {
	var sourceEvent:hxd.Event;
	var mousePoint:h2d.col.Point;
	var scene:h2d.Scene;
	/** The pointer that made the event; `Pointer.mouse` for a key or the wheel. */
	var pointer:Pointer;
}


