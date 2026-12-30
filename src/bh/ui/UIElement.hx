package bh.ui;

import bh.multianim.MultiAnimBuilder;
import bh.multianim.MultiAnimBuilder.BuilderResolvedSettings;
import bh.multianim.MultiAnimParser.ReferenceableValue;
import bh.multianim.MultiAnimParser.ResolvedIndexParameters;
import bh.multianim.MultiAnimParser.TileSource;
import bh.multianim.MultiAnimParser.GeneratedTileType;
import bh.ui.UIMultiAnimDropdown;
import bh.ui.controllers.UIController.Pointer;
import h2d.col.Point;
import h2d.Object;
import h2d.col.Bounds;

/**
 * Represents the standard states for UI elements (pressed, hover, normal).
 * Used for visual state management in UI controls.
 */
enum StandardUIElementStates {
	SUIPressed;
	SUIHover;
	SUINormal;
}

/**
 * Represents a tile reference for UI list items.
 * Allows specifying tiles from different sources: file path, sprite sheet, or pre-loaded tile.
 */
enum TileRef {
	TRFile(filename:String);
	TRSheet(sheet:String, name:String);
	TRSheetIndex(sheet:String, name:String, index:Int);
	TRGeneratedRect(width:Int, height:Int);
	TRGeneratedRectColor(width:Int, height:Int, color:Int);
	#if !macro
	TRTile(tile:h2d.Tile);
	#end
}

/** Helper to create ResolvedIndexParameters values for passing tile parameters to the builder. */
class TileHelper {
	public static function file(filename:String):ResolvedIndexParameters {
		return TileSourceValue(TSFile(RVString(filename)));
	}

	public static function sheet(sheetName:String, name:String):ResolvedIndexParameters {
		return TileSourceValue(TSSheet(RVString(sheetName), RVString(name)));
	}

	public static function sheetIndex(sheetName:String, name:String, index:Int):ResolvedIndexParameters {
		return TileSourceValue(TSSheetWithIndex(RVString(sheetName), RVString(name), RVInteger(index)));
	}

	/** An opaque black rectangle. **/
	public static function generatedRect(width:Int, height:Int):ResolvedIndexParameters {
		return TileSourceValue(TSGenerated(SolidColor(RVInteger(width), RVInteger(height), RVInteger(0xFF000000))));
	}

	/** A rectangle of `color`, game code's `0xRRGGBB` (a zero top byte is opaque, as `HeapsUtils.solidTile`
		reads it); `0xAARRGGBB` with a top byte for another alpha. A `.manim` colour keeps its alpha as written. **/
	public static function generatedRectColor(width:Int, height:Int, color:Int):ResolvedIndexParameters {
		return TileSourceValue(TSGenerated(SolidColor(RVInteger(width), RVInteger(height), RVInteger(gameColor(color)))));
	}

	/** Game code's colour as a `.manim` one: `0xRRGGBB` (zero top byte) made opaque, any other kept. **/
	public static function gameColor(color:Int):Int {
		return color >>> 24 == 0 ? color | 0xFF000000 : color;
	}
}

/**
 * Represents an item in a UI element list (e.g., dropdown, listbox).
 * Used by controls that display selectable lists.
 */
@:structInit
@:nullSafety
typedef UIElementListItem = {
	var name:String;
	var ?disabled:Bool;
	var ?tileName:String;
	var ?tileRef:TileRef;
	var ?data:Dynamic;
	var ?params:Map<String, Dynamic>;
	var ?baseStatus:String;
}

function getAllStandardUIElementStatuses() {
	return [SUIPressed, SUIHover, SUINormal];
}

@:nullSafety
function standardUIElementStatusToString(status:StandardUIElementStates) {
	return switch status {
		case SUIPressed: "pressed";
		case SUIHover: "hover";
		case SUINormal: "normal";
	}
}

/**
 * Main interface for all UI elements. All UI controls must implement this.
 * Provides access to the underlying h2d.Object and hit-testing.
 */
interface UIElement {
	function getObject():h2d.Object;
	function containsPoint(pos:h2d.col.Point):Bool;
	function clear():Void;
}



/**
 * Interface for UI elements that display or edit text.
 */
interface UIElementText {
	function setText(text:String):Void;
	function getText():String;
}

/**
 * Interface for UI elements that represent an integer value (e.g., sliders, progress bars).
 */
interface UIElementNumberValue {
	function setIntValue(v:Int):Void;
	function getIntValue():Int;
}

/**
 * Interface for UI elements that represent a float value (e.g., sliders with custom range).
 */
interface UIElementFloatValue {
	function setFloatValue(v:Float):Void;
	function getFloatValue():Float;
}

/**
 * Interface for UI elements that represent a selectable list of items.
 */
interface UIElementListValue {
	function setSelectedIndex(idx:Int):Void;
	function getSelectedIndex():Int;
	function getList():Array<UIElementListItem>;
}

//  ---- Controllable ----

/**
 * Interface for UI elements that can be controlled (dragged, receive outside clicks, etc).
 * Used by UI controllers to manage user interaction. There is one per pointer: an event's
 * `control` is its pointer's, so a capture or an outside click it starts is that pointer's alone.
 */
interface Controllable {
	/** The pointer whose events this control carries (`Pointer.mouse` for keys and the wheel too). */
	public var pointer(default, null):Pointer;
	/** This pointer's capture: while on, every event of the pointer goes to the element that started it. */
	public var captureEvents(default, null):CaptureEventsControl;
	public function trackOutsideClick(enabled:Bool):Void;
	public function pushEvent(event:UIScreenEvent, source:UIElement):Void;
}

/**
 * Interface for event capture support in UI elements.
 */
interface CaptureEventsControl {
	function startCapture():Void;
	function stopCapture():Void;
	function isCapturing():Bool;
}

// ---- events ----

/**
 * Events that can be sent to UI elements (mouse, keyboard, etc).
 * Used for event dispatching in the UI system.
 */
enum UIElementEvents {
	OnPush(button:Int);
	OnRelease(button:Int);
	OnPushOutside(button:Int);
	OnReleaseOutside(button:Int);
	OnEnter;
	OnLeave;
	OnKey(keyCode:Int, release:Bool);
	OnWheel(wheelDelta:Float);
	OnMouseMove;
}

/**
 * Wrapper for UI element events, including position and control context.
 * Used for passing event data to event handlers.
 */
@:structInit
@:nullSafety
typedef UIElementEventWrapper = {
	var event:UIElementEvents;
	var eventPos:h2d.col.Point;
	var control:Controllable;
	var consumed:Bool;
}

/**
 * Interface for UI elements that handle standard UI events (mouse, keyboard, etc).
 */
interface StandardUIElementEvents {
	function onEvent(eventWrapper:UIElementEventWrapper):Void;
}



/**
 * Events for controller-level UI interactions (e.g., dialog results, entering/leaving).
 */
enum ControllerEvents {
	Leaving;
	Entering;
	OnDialogResult(dialogName:String, result:Null<Dynamic>);
}

/**
 * Events that can be sent from UI elements to the screen/controller.
 * Used for communication between UI controls and the screen logic.
 */
enum UIScreenEvent {
	/** A left click (or a finger's tap). From an interactive: a left release on it. */
	UIClick;
	/** A left press (or a finger's). */
	UIPush;
	/** A click of another button on an interactive (1 right, 2 middle), or a finger held on it for
	 *  `UIInteractiveWrapper.longPressSeconds` (button 1, as a right click; its lift gives no `UIClick`). */
	UIClickOther(button:Int);
	/** The pointer came over the element (true) or left it (false). A button sends it; a disabled one does not. */
	UIHover(over:Bool);
	/** A dropdown's panel started to open. */
	UIOpen;
	/** A dropdown's panel started to close: by a click, a choice, the pointer leaving, or a click outside. */
	UIClose;
	UICustomEvent(eventName:String, data:Dynamic);
	UIToggle(pressed:Bool);
	UIChangeValue(value:Int);
	UIChangeFloatValue(value:Float);
	UIChangeItem(index:Int, items:Array<UIElementListItem>);
	UIDoubleClickItem(index:Int, items:Array<UIElementListItem>);
	UIClickItem(index:Int, items:Array<UIElementListItem>);
	UIKeyPress(keyCode:Int, release:Bool);
	UIOnControllerEvent(event:ControllerEvents);
	UIEntering(?data:Dynamic);
	UILeaving;
	UIClickOutside;
	/** An `interactive()`'s event, with the pointer that made it: `pointer.kind` tells a finger from
	 *  the mouse, `==` two fingers apart. A hover's is the first pointer over it (enter) or the last to
	 *  leave; `Pointer.mouse` for one made in code. */
	UIInteractiveEvent(event:UIScreenEvent, id:String, metadata:BuilderResolvedSettings, pointer:Pointer);
	UITextChange(text:String);
	UITextSubmit(text:String);
	UIFocusChange(focused:Bool);
}

/**
 * A widget built from a programmable says what its root `settings { }` are, so the screen reads
 * what the design wrote there for it: `sound.click => "ui.confirm"` for the sound its click plays.
 */
interface UIElementRootSettings {
	/** Null before the widget has been built. */
	function getRootSettings():Null<bh.multianim.MultiAnimBuilder.BuilderResolvedSettings>;
}

/**
 * Interface for UI elements that carry an identifier and optional metadata.
 */
interface UIElementIdentifiable {
	var id(default, null):String;
	var prefix(default, null):Null<String>;
	var metadata(default, null):BuilderResolvedSettings;
}

/**
 * Interface for UI elements that can be disabled (e.g., buttons, checkboxes).
 */
interface UIElementDisablable {
	var disabled(default, set):Bool;
}

/**
 * Interface for UI elements that provide a state-dependent cursor.
 * Always returns a concrete cursor — the controller uses it directly.
 */
interface UIElementCursor {
	function getCursor():hxd.Cursor;
}


/** Event priority tiers for overlapping UI elements. Use arithmetic for fine-tuning: Overlay + 2 */
class UIEventPriority {
	/** Normal screen content — buttons, lists, interactives (0) */
	public static inline final Content = 0;

	/** Floating overlays — dropdown panels, tooltips, popovers (100) */
	public static inline final Overlay = 100;

	/** Modal dialogs — above all other UI (200) */
	public static inline final Modal = 200;
}

/**
 * Opt-in interface for UI elements that declare an event priority.
 * Higher priority elements receive events first when overlapping.
 * Elements without this interface default to priority 0.
 */
interface UIElementPriority {
	var eventPriority(default, null):Int;
}

/**
 * Interface for UI elements that can be selected (e.g., radio buttons, list items).
 */
interface UIElementSelectable {
	var selected(default, set):Bool;
}

/**
 * Interface for UI elements that require periodic updates (e.g., animations).
 */
interface UIElementUpdatable {
	function update(dt:Float):Void;
}

/**
 * Interface for UI elements that support redraw requests (e.g., for custom rendering or state changes).
 */
interface UIElementSyncRedraw {
	var requestRedraw(default, null):Bool;
	function doRedraw():Void;
}

/**
 * Result type for custom add-to-layer logic in UI elements.
 * Used by UIElementCustomAddToLayer.
 */
enum UIElementCustomAddToLayerResult {
	Added;
	Postponed;
}

/**
 * Interface for UI elements that want to override the default add-to-layer logic.
 * Allows custom placement in the scene graph or UI layers.
 */
interface UIElementCustomAddToLayer {
	// return true if you want to use default add to layer function
	function customAddToLayer(requestedLayer:Null<bh.ui.screens.UIScreen.LayersEnum>, screen:bh.ui.screens.UIScreen,
		updateMode:Bool):UIElementCustomAddToLayerResult;
}

/**
 * Types of sub-elements for UI elements that contain other elements (e.g., composite controls).
 * Used by UIElementSubElements.
 */
enum SubElementsType {
	SETReceiveUpdates;
	SETReceiveEvents;
}

/**
 * Interface for UI elements that contain sub-elements (e.g., panels, dropdowns).
 * Allows recursive traversal of UI element trees.
 */
interface UIElementSubElements {
	function getSubElements(type:SubElementsType):Array<UIElement>;
	// Alloc-free streaming variant. Hot-path callers (per-frame controller
	// update, per-event hit test) must use this — getSubElements builds a
	// fresh Array every call.
	function forEachSubElement(type:SubElementsType, fn:UIElement->Void):Void;
}
