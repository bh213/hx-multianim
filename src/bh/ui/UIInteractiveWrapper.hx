package bh.ui;

import h2d.col.Point;
import bh.base.MAObject;
import bh.base.MAObject.MultiAnimObjectData;
import bh.multianim.MultiAnimBuilder.BuilderResolvedSettings;
import bh.base.CursorManager;
import bh.ui.UIElement;

@:nullSafety
class UIInteractiveWrapper implements UIElement implements StandardUIElementEvents implements UIElementIdentifiable implements UIElementDisablable implements UIElementCursor implements UIElementPriority implements UIElementUpdatable {
	public static inline final EVENT_HOVER = 1;
	public static inline final EVENT_CLICK = 2;
	public static inline final EVENT_PUSH = 4;
	public static inline final EVENT_ALL = 7;

	static final VALID_CURSOR_SUFFIXES = ["hover", "disabled"];

	// Shared scratch for containsPoint: globalToLocal mutates its argument, but callers
	// (UICardHandTargeting, UIDefaultController.getEventElements) iterate multiple
	// wrappers with the same caller-owned Point, so we can't mutate pos directly.
	// Hit-testing is single-threaded — one static instance is enough.
	static var _scratchPt:Null<Point> = null;

	/** The wrapped object. A rebuild of the source can replace it (see `rebind`). */
	public var interactive(default, null):MAObject;
	public final prefix:Null<String>;
	public final id:String;
	public var metadata(default, null):BuilderResolvedSettings;
	public var eventFlags(default, null):Int;
	public var eventPriority:Int;
	public var disabled(default, set):Bool = false;
	public var hovered(default, null):Bool = false;
	/** The `BuilderResult` or codegen instance the interactive came from, when registered through
	 *  `UIScreenBase.addInteractives`; null for a wrapper built directly. */
	public final source:Null<bh.ui.UIInteractiveSource>;

	// Per-state cursors resolved from metadata
	var cursorDefault:hxd.Cursor;
	var cursorHover:hxd.Cursor;
	var cursorDisabled:hxd.Cursor;

	public function new(interactive:MAObject, prefix:Null<String>, ?source:bh.ui.UIInteractiveSource) {
		this.interactive = interactive;
		this.prefix = prefix;
		this.source = source;
		final extracted = extractInteractiveData(interactive, prefix);
		this.id = extracted.id;
		this.metadata = extracted.metadata;
		this.eventFlags = extracted.eventFlags;
		this.eventPriority = metadata.getIntOrDefault("eventPriority", 0);
		// Resolve cursors from metadata
		final baseCursor = resolveCursorName(metadata.getStringOrDefault("cursor", ""), CursorManager.getDefaultInteractiveCursor());
		this.cursorDefault = baseCursor;
		this.cursorHover = resolveCursorName(metadata.getStringOrDefault("cursor.hover", ""), baseCursor);
		this.cursorDisabled = resolveCursorName(metadata.getStringOrDefault("cursor.disabled", ""), CursorManager.getDefaultCursor());
		validateCursorKeys(metadata);
	}

	/** Point this wrapper at the object a rebuild made for the same interactive id (a `@switch` arm
	 *  or repeat rebuild recreates the object). The wrapper stays the element the screen and its
	 *  controller know, so hover, `disabled` and a priority set in code carry over; metadata,
	 *  event flags and cursors are read from the new object. */
	@:allow(bh.ui.screens.UIScreenBase)
	function rebind(obj:MAObject):Void {
		final extracted = extractInteractiveData(obj, prefix);
		if (extracted.id != id)
			throw 'UIInteractiveWrapper.rebind: "' + extracted.id + '" is not "$id"';
		// Everything that can refuse (an unknown cursor, a cursor key) is resolved before anything
		// is changed: a refused rebind leaves the wrapper as it was
		final newMetadata = extracted.metadata;
		final baseCursor = resolveCursorName(newMetadata.getStringOrDefault("cursor", ""), CursorManager.getDefaultInteractiveCursor());
		final hoverCursor = resolveCursorName(newMetadata.getStringOrDefault("cursor.hover", ""), baseCursor);
		final disabledCursor = resolveCursorName(newMetadata.getStringOrDefault("cursor.disabled", ""), CursorManager.getDefaultCursor());
		validateCursorKeys(newMetadata);
		final oldMetadataPriority = metadata.getIntOrDefault("eventPriority", 0);
		interactive = obj;
		metadata = newMetadata;
		eventFlags = extracted.eventFlags;
		final newMetadataPriority = metadata.getIntOrDefault("eventPriority", 0);
		if (newMetadataPriority != oldMetadataPriority)
			eventPriority = newMetadataPriority;
		cursorDefault = baseCursor;
		cursorHover = hoverCursor;
		cursorDisabled = disabledCursor;
	}

	static function resolveCursorName(name:String, fallback:hxd.Cursor):hxd.Cursor {
		if (name == "")
			return fallback;
		final resolved = CursorManager.getCursor(name);
		if (resolved == null)
			throw 'unknown cursor: "$name" — register it via CursorManager.registerCursor()';
		return resolved;
	}

	static function validateCursorKeys(metadata:BuilderResolvedSettings):Void {
		if (!metadata.hasSettings())
			return;
		for (key in metadata.keys()) {
			if (StringTools.startsWith(key, "cursor.")) {
				final suffix = key.substr(7);
				if (VALID_CURSOR_SUFFIXES.indexOf(suffix) == -1)
					throw 'unknown cursor state: "$key" — valid states: cursor.hover, cursor.disabled';
			}
		}
	}

	/** The id a wrapper for `obj` gets under `prefix`: `'<prefix>.<identifier>'`, or the identifier alone. */
	public static function interactiveId(obj:MAObject, prefix:Null<String>):String {
		return switch obj.multiAnimType {
			case MAInteractive(_, _, identifier, _): prefix != null ? '$prefix.$identifier' : identifier;
			default: throw "UIInteractiveWrapper requires MAInteractive";
		};
	}

	static function extractInteractiveData(obj:MAObject, prefix:Null<String>):{id:String, metadata:BuilderResolvedSettings, eventFlags:Int} {
		switch obj.multiAnimType {
			case MAInteractive(_, _, identifier, meta):
				final brs = new BuilderResolvedSettings(meta);
				final flags = brs.getIntOrDefault("events", EVENT_ALL);
				return {id: prefix != null ? '$prefix.$identifier' : identifier, metadata: brs, eventFlags: flags};
			default:
				throw "UIInteractiveWrapper requires MAInteractive";
		}
	}

	function set_disabled(v:Bool):Bool {
		disabled = v;
		return v;
	}

	public function getObject():h2d.Object {
		return interactive;
	}

	public function containsPoint(pos:Point):Bool {
		if (disabled) return false;
		final own = interactive.hitTest;
		if (own != null) return own(pos.x, pos.y);
		switch interactive.multiAnimType {
			case MAInteractive(width, height, _, _):
				if (_scratchPt == null) _scratchPt = new Point();
				_scratchPt.set(pos.x, pos.y);
				var local = interactive.globalToLocal(_scratchPt);
				return local.x >= 0 && local.x <= width && local.y >= 0 && local.y <= height;
			default:
				return false;
		}
	}

	public function clear() {}

	public function getCursor():hxd.Cursor {
		if (disabled)
			return cursorDisabled;
		if (hovered)
			return cursorHover;
		return cursorDefault;
	}

	public function onEvent(wrapper:UIElementEventWrapper) {
		if (disabled) return;
		switch wrapper.event {
			case OnPush(button):
				// UIPush and UIClick are the left button's (a finger is button 0); another button's
				// click is UIClickOther(button), on its release (UI-44)
				if (button == 0) {
					// A finger held times a long press; the first finger on the interactive keeps it
					final timesLongPress = wrapper.control.pointer.isTouch() && longPressLimit() > 0 && pressControl == null;
					if (timesLongPress) {
						pressHeld = 0;
						pressControl = wrapper.control;
					}
					if (longPressControl == wrapper.control)
						longPressControl = null;
					// The release outside ends a long press too, so a press timing one hears it
					if (eventFlags & EVENT_PUSH != 0 || timesLongPress)
						wrapper.control.trackOutsideClick(true);
					if (eventFlags & EVENT_PUSH != 0)
						wrapper.control.pushEvent(UIInteractiveEvent(UIPush, this.id, this.metadata, wrapper.control.pointer), this);
				}
			case OnRelease(button):
				if (button == 0) {
					// Another finger's lift leaves this one's press (and its long press) as it is
					if (pressControl == wrapper.control) {
						pressHeld = -1;
						pressControl = null;
					}
					if (longPressControl == wrapper.control) {
						longPressControl = null; // the long press was this press's click
						return;
					}
					if (eventFlags & EVENT_CLICK != 0)
						wrapper.control.pushEvent(UIInteractiveEvent(UIClick, this.id, this.metadata, wrapper.control.pointer), this);
				} else if (eventFlags & EVENT_CLICK != 0)
					wrapper.control.pushEvent(UIInteractiveEvent(UIClickOther(button), this.id, this.metadata, wrapper.control.pointer), this);
			case OnReleaseOutside(_):
				if (pressControl == wrapper.control) {
					pressHeld = -1;
					pressControl = null;
				}
				if (longPressControl == wrapper.control)
					longPressControl = null;
				if (eventFlags & EVENT_PUSH != 0)
					wrapper.control.pushEvent(UIInteractiveEvent(UIClickOutside, this.id, this.metadata, wrapper.control.pointer), this);
			case OnEnter:
				if (eventFlags & EVENT_HOVER != 0) {
					hovered = true;
					wrapper.control.pushEvent(UIInteractiveEvent(UIEntering(), this.id, this.metadata, wrapper.control.pointer), this);
				}
			case OnLeave:
				pressHeld = -1; // a finger that slides off is no long press
				pressControl = null;
				if (eventFlags & EVENT_HOVER != 0) {
					hovered = false;
					wrapper.control.pushEvent(UIInteractiveEvent(UILeaving, this.id, this.metadata, wrapper.control.pointer), this);
				}
			default:
		}
	}

	/** Seconds a finger is held on an interactive before it is a long press: `UIClickOther(1)`, as a
	 *  right click, and its lift gives no `UIClick`. 0 or less: none. An interactive's own
	 *  `longPress:float => s` in its metadata wins. The mouse makes none. */
	public static var longPressSeconds:Float = 0.5;

	/** Seconds the finger pressing this interactive has been held, -1 when none is. */
	var pressHeld:Float = -1;
	/** Where the press was dispatched: the long press is told there. */
	var pressControl:Null<Controllable> = null;
	/** The control whose press already gave a long press: its lift gives no `UIClick`. */
	var longPressControl:Null<Controllable> = null;

	function longPressLimit():Float {
		return metadata.getFloatOrDefault("longPress", longPressSeconds);
	}

	public function update(dt:Float):Void {
		if (pressHeld < 0) return;
		final control = pressControl;
		if (disabled || control == null) {
			pressHeld = -1;
			pressControl = null;
			return;
		}
		pressHeld += dt;
		if (pressHeld < longPressLimit()) return;
		pressHeld = -1;
		pressControl = null;
		longPressControl = control;
		if (eventFlags & EVENT_CLICK != 0)
			control.pushEvent(UIInteractiveEvent(UIClickOther(1), this.id, this.metadata, control.pointer), this);
	}
}
