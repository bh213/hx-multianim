package bh.ui;

import bh.base.FPoint;
import bh.base.MAObject;
import bh.multianim.MultiAnimBuilder;
import bh.multianim.MultiAnimBuilder.BuilderResult;
import bh.multianim.MultiAnimBuilder.SlotHandle;
import bh.multianim.MultiAnimBuilder.SlotKey;
import bh.paths.AnimatedPath;
import bh.paths.AnimatedPath.AnimatedPathMode;
import bh.paths.MultiAnimPaths.Path;
import bh.paths.MultiAnimPaths.PathNormalization;
import bh.ui.screens.UIScreen;
import bh.ui.screens.UIScreen.LayersEnum;
import h2d.Object;
import h2d.col.Bounds;
import h2d.col.Collider;
import h2d.col.Point;
import bh.ui.UIElement;

using bh.base.HeapsUtils;

/**
 * Delegate function type for checking if drag start is allowed.
 * Returns true if dragging should be allowed to start.
 */
typedef DragStartDelegate = (pos:Point, wrapper:UIElementEventWrapper) -> Bool;

/**
 * Delegate function type for validating a drop.
 * Receives the drop result (which zone, if any) and the position.
 * Returns true if the drop should be accepted.
 */
typedef DragDropDelegate = (result:DragDropResult, wrapper:UIElementEventWrapper) -> Bool;

/**
 * Delegate function type for handling drag events.
 * Called when dragging starts, moves, ends, or when entering/leaving drop zones.
 */
typedef DragEventDelegate = (event:DragEvent, pos:Point, wrapper:UIElementEventWrapper) -> Void;

/**
 * Delegate function type for handling drag cancellation (drop outside any valid zone).
 */
typedef DragCancelDelegate = (pos:Point, wrapper:UIElementEventWrapper) -> Void;

/**
 * Factory function type for creating an AnimatedPath between two points.
 * Used to create return (failed drop) and snap (successful drop) animations.
 */
typedef AnimatedPathFactory = (from:FPoint, to:FPoint) -> AnimatedPath;

/** Structured identifier for drop zones, replacing string-based IDs. */
enum DropZoneId {
	/** Grid cell zone — created by UIMultiAnimGrid.acceptDrops(). */
	GridCell(grid:Dynamic, col:Int, row:Int);

	/** Slot-based zone — created by addDropZoneFromSlot/addDropZonesFromSlots. */
	SlotZone(baseName:String, ?index:Int);

	/** 2D-indexed slot zone — for Indexed2D slots. */
	SlotZone2D(baseName:String, indexX:Int, indexY:Int);

	/** Arbitrary named zone — for game-level custom zones. */
	Named(name:String);
}

class DropZoneIdTools {
	public static function format(id:DropZoneId):String {
		return switch id {
			case GridCell(_, col, row): 'grid($col,$row)';
			case SlotZone(name, idx): idx != null ? name + '_$idx' : name;
			case SlotZone2D(name, x, y): name + '_' + x + '_$y';
			case Named(name): name;
		};
	}
}

enum DragEvent {
	DragStart;
	DragMove;
	DragEnd;
	DragSnapComplete;
	DragCancel;
	ZoneEnter(zone:DropZone);
	ZoneLeave(zone:DropZone);
	ZoneRejectEnter(zone:DropZone);
	ZoneRejectLeave(zone:DropZone);
}

@:structInit
class DropZone {
	public var id:DropZoneId;
	public var bounds:Collider;
	public var slot:Null<SlotHandle> = null;
	public var snapX:Null<Float> = null;
	public var snapY:Null<Float> = null;
	public var accepts:Null<(draggable:UIMultiAnimDraggable, zone:DropZone) -> Bool> = null;
	public var priority:Int = 0;
	public var boundsProvider:Null<() -> Collider> = null;
	public var snapProvider:Null<() -> Point> = null;
	public var onZoneHighlight:Null<(zone:DropZone, highlight:Bool) -> Void> = null;

	/** Called when cursor enters/leaves this zone AND accepts() returned false.
	 *  Use for "wrong item type" red highlight (vs no highlight for non-targets). */
	public var onZoneReject:Null<(zone:DropZone, reject:Bool) -> Void> = null;
}

@:structInit
class DragDropResult {
	public var zone:Null<DropZone>;
	public var pos:Point;
}

enum DraggableState {
	Idle;
	Dragging;
	Animating;
}

/**
 * A draggable wrapper for h2d objects that provides drag-and-drop functionality
 * with drop zones, slot integration, path-based animations for
 * successful snaps and failed-drop returns, zone hover tracking,
 * drag constraints, priority-based zone selection, and UIScreen layer support.
 */
class UIMultiAnimDraggable implements UIElement implements StandardUIElementEvents implements UIElementUpdatable implements UIElementCustomAddToLayer {
	var root:h2d.Object;
	var target:h2d.Object;
	// Reused on every OnPush — mutated in place to avoid per-event allocation.
	final dragOffset:Point = new Point();
	// Scratch used for OnRelease drop pos and per-frame OnMouseMove pos.
	final tmpPos:Point = new Point();

	public var draggableButtons:Array<Int> = [0];

	var draggingButton:Int = -1;

	var state:DraggableState = Idle;
	var originX:Float = 0.;
	var originY:Float = 0.;
	var activeAnim:Null<AnimatedPath> = null;
	var animOnComplete:Null<() -> Void> = null;
	var activeWrapper:Null<UIElementEventWrapper> = null;
	var currentHoverZone:Null<DropZone> = null;
	var currentRejectZone:Null<DropZone> = null;

	// Layer support
	var screen:Null<UIScreen> = null;
	var currentLayer:Null<LayersEnum> = null;

	// Delegate callbacks
	public var onDragStart:Null<DragStartDelegate> = null;
	public var onDragDrop:Null<DragDropDelegate> = null;
	public var onDragEvent:Null<DragEventDelegate> = null;
	public var onDragCancel:Null<DragCancelDelegate> = null;

	/** Called on drag start with all valid zones (filtered by accepts). Use to highlight available drop targets. */
	public var onDragStartHighlightZones:Null<(zones:Array<DropZone>) -> Void> = null;

	/** Called on drag start with all rejected zones (accepts returned false). Use to show "wrong type" indicators. */
	public var onDragStartRejectZones:Null<(zones:Array<DropZone>) -> Void> = null;

	/** Called on drop/cancel to clear all zone highlights (both valid and rejected). */
	public var onDragEndHighlightZones:Null<(zones:Array<DropZone>) -> Void> = null;

	// Path factories for animations (null = instant teleport)
	public var returnPathFactory:Null<AnimatedPathFactory> = null;
	public var snapPathFactory:Null<AnimatedPathFactory> = null;

	// Drop zones
	public var dropZones:Array<DropZone> = [];

	// Configuration
	public var enabled(default, set):Bool = true;
	public var dragConstraint:Null<(pos:Point) -> Point> = null;

	/** Optional layer to reparent to while dragging (null = stay on current layer). */
	public var dragLayer:Null<LayersEnum> = null;

	/** Alpha applied to the target while dragging (null = no change). */
	public var dragAlpha:Null<Float> = null;

	/** Alpha applied to the target when hovering over a valid drop zone (null = no change). */
	public var zoneHighlightAlpha:Null<Float> = null;

	/** Whether to return to origin on failed drop (true) or stay at current position (false). Default: true. */
	public var returnToOrigin:Bool = true;

	/** Whether to apply scale from AnimatedPathState during animation. Default: false. */
	public var animApplyScale:Bool = false;

	/** Whether to apply alpha from AnimatedPathState during animation. Default: false. */
	public var animApplyAlpha:Bool = false;

	/** Whether to apply rotation from AnimatedPathState during animation. Default: false. */
	public var animApplyRotation:Bool = false;

	/** Source slot this draggable was taken from (for drag-from-slot). Null if not from a slot. */
	public var sourceSlot:Null<SlotHandle> = null;

	/** Snapshot of sourceSlot.data captured at drag start, used by swap mode to avoid stale data. */
	public var sourceData:Dynamic = null;

	/** Whether to swap contents when dropping onto an occupied slot. Default: false.
	 *  Requires sourceSlot (use createFromSlot). */
	public var swapMode(default, set):Bool = false;

	/** General-purpose data payload. Auto-populated by grid's makeDraggableFromCell().
	 *  Use in accepts callbacks: `(drag, zone) -> drag.payload.itemType == "weapon"`. */
	public var payload:Dynamic = null;

	/** Source grid this draggable was taken from (for grid-to-grid drag). Null if not from a grid cell. */
	public var sourceGrid:Dynamic = null;

	/** Source cell coordinate this draggable was taken from. Null if not from a grid cell. */
	public var sourceCellCoord:Dynamic = null;

	var savedAlpha:Float = 1.0;

	public function new(target:h2d.Object) {
		this.target = target;
		this.root = new MAObject(MADraggable(0, 0), false);
		target.safeDetach(); // Prevent h2d.Graphics.onRemove() from clearing draw commands
		this.root.addChild(target);
	}

	public static function create(target:h2d.Object):UIMultiAnimDraggable {
		return new UIMultiAnimDraggable(target);
	}

	/** Creates a draggable from a slot's content. Returns null if slot is empty.
	 *  Snapshots sourceSlot.data at creation time so swap mode is safe against external modification. */
	public static function createFromSlot(slot:SlotHandle):Null<UIMultiAnimDraggable> {
		var content = slot.getContent();
		if (content == null)
			return null;
		var savedData = slot.data;
		slot.clear();
		var drag = new UIMultiAnimDraggable(content);
		drag.sourceSlot = slot;
		drag.sourceData = savedData;
		drag.returnToOrigin = true;
		return drag;
	}

	// --- Drop zone management ---

	public function addDropZone(zone:DropZone):UIMultiAnimDraggable {
		dropZones.push(zone);
		return this;
	}

	public function addDropZoneFromSlot(id:DropZoneId, slot:SlotHandle,
			?accepts:(draggable:UIMultiAnimDraggable, zone:DropZone) -> Bool):UIMultiAnimDraggable {
		dropZones.push({
			id: id,
			bounds: slot.container.getBounds(),
			slot: slot,
			accepts: accepts,
			boundsProvider: () -> slot.container.getBounds(),
			snapProvider: () -> slot.container.localToGlobal(new Point(0, 0))
		});
		return this;
	}

	public function addDropZonesFromSlots(baseName:String, builderResult:BuilderResult,
			?accepts:(draggable:UIMultiAnimDraggable, zone:DropZone) -> Bool):UIMultiAnimDraggable {
		for (entry in builderResult.slots) {
			switch entry.key {
				case Indexed(name, index) if (name == baseName):
					addDropZoneFromSlot(SlotZone(baseName, index), entry.handle, accepts);
				case Indexed2D(name, indexX, indexY) if (name == baseName):
					addDropZoneFromSlot(SlotZone2D(baseName, indexX, indexY), entry.handle, accepts);
				case Named(name) if (name == baseName):
					addDropZoneFromSlot(SlotZone(baseName), entry.handle, accepts);
				default:
			}
		}
		return this;
	}

	public function removeDropZone(id:DropZoneId):Void {
		dropZones = dropZones.filter(z -> !Type.enumEq(z.id, id));
	}

	public function clearDropZones():Void {
		dropZones = [];
	}

	// --- AnimatedPath from builder ---

	public function setReturnAnimPath(builder:MultiAnimBuilder, name:String):UIMultiAnimDraggable {
		returnPathFactory = (from, to) -> builder.createAnimatedPath(name, Stretch(from, to));
		return this;
	}

	public function setSnapAnimPath(builder:MultiAnimBuilder, name:String):UIMultiAnimDraggable {
		snapPathFactory = (from, to) -> builder.createAnimatedPath(name, Stretch(from, to));
		return this;
	}

	function findDropZone(pos:Point):Null<DropZone> {
		return findDropZoneResult(pos).accepted;
	}

	/** Find both the best accepted zone and best rejected zone at a position. */
	function findDropZoneResult(pos:Point):{accepted:Null<DropZone>, rejected:Null<DropZone>} {
		var best:Null<DropZone> = null;
		var bestPriority = -2147483648;
		var bestIndex = -1;
		var bestRejected:Null<DropZone> = null;
		var bestRejectPriority = -2147483648;
		var bestRejectIndex = -1;
		for (i in 0...dropZones.length) {
			var zone = dropZones[i];
			var b = zone.boundsProvider != null ? zone.boundsProvider() : zone.bounds;
			if (b.contains(pos)) {
				if (zone.accepts == null || zone.accepts(this, zone)) {
					if (zone.priority > bestPriority || (zone.priority == bestPriority && i > bestIndex)) {
						best = zone;
						bestPriority = zone.priority;
						bestIndex = i;
					}
				} else {
					// Zone contains cursor but accepts returned false — rejected
					if (zone.priority > bestRejectPriority || (zone.priority == bestRejectPriority && i > bestRejectIndex)) {
						bestRejected = zone;
						bestRejectPriority = zone.priority;
						bestRejectIndex = i;
					}
				}
			}
		}
		// If an accepted zone was found, don't report rejected (accepted takes precedence)
		return {accepted: best, rejected: if (best != null) null else bestRejected};
	}

	function getSnapPosition(zone:DropZone, fallback:Point):{x:Float, y:Float} {
		if (zone.snapProvider != null) {
			var sp = zone.snapProvider();
			return {x: sp.x, y: sp.y};
		}
		return {
			x: zone.snapX != null ? zone.snapX : fallback.x,
			y: zone.snapY != null ? zone.snapY : fallback.y
		};
	}

	// --- AnimatedPath helpers ---

	function startAnimation(fromX:Float, fromY:Float, toX:Float, toY:Float, factory:Null<AnimatedPathFactory>, onComplete:() -> Void):Void {
		if (factory == null) {
			state = Idle;
			onComplete();
			return;
		}

		// Don't animate zero-distance unless visual effects (scale/alpha/rotation) are active
		if (Math.abs(toX - fromX) < 0.5 && Math.abs(toY - fromY) < 0.5 && !animApplyScale && !animApplyAlpha && !animApplyRotation) {
			state = Idle;
			onComplete();
			return;
		}

		var from = new FPoint(fromX, fromY);
		var to = new FPoint(toX, toY);
		activeAnim = factory(from, to);
		animOnComplete = onComplete;
		state = Animating;
	}

	// --- Layer helpers ---

	function moveToLayer(layer:Null<LayersEnum>):Void {
		if (screen == null || layer == null)
			return;
		root.safeDetach();
		screen.addObjectToLayer(root, layer);
	}

	function restoreLayer():Void {
		if (dragLayer != null && screen != null && currentLayer != null) {
			root.safeDetach();
			screen.addObjectToLayer(root, currentLayer);
		}
	}

	// --- UIElementUpdatable ---

	public function update(dt:Float):Void {
		if (state != Animating || activeAnim == null)
			return;

		var s = activeAnim.update(dt);
		root.setPosition(s.position.x, s.position.y);
		if (animApplyScale) {
			target.scaleX = s.scale;
			target.scaleY = s.scale;
		}
		if (animApplyAlpha) target.alpha = s.alpha;
		if (animApplyRotation) target.rotation = s.rotation;

		if (s.done) {
			// Restore target properties modified by animation
			if (animApplyScale) {
				target.scaleX = 1.;
				target.scaleY = 1.;
			}
			if (animApplyAlpha) target.alpha = savedAlpha;
			if (animApplyRotation) target.rotation = 0.;

			var cb = animOnComplete;
			activeAnim = null;
			animOnComplete = null;
			state = Idle;
			if (cb != null)
				cb();
		}
	}

	// --- UIElement ---

	public function getObject():Object {
		return root;
	}

	public function containsPoint(pos:Point):Bool {
		return root.getBounds().contains(pos);
	}

	public function clear() {
		if (activeWrapper != null) {
			activeWrapper.control.captureEvents.stopCapture();
			activeWrapper = null;
		}
		activeAnim = null;
		animOnComplete = null;
		currentHoverZone = null;
		currentRejectZone = null;
		draggingButton = -1;
		if (state == Dragging) {
			restoreLayer();
			if (target != null)
				target.alpha = savedAlpha;
		}
		state = Idle;
		enabled = false;
		if (target != null) {
			target.remove();
			target = null;
		}
		sourceSlot = null;
		sourceData = null;
		root.remove();
	}

	/** Programmatically cancel an in-progress drag, restoring origin position and firing DragCancel. */
	public function cancelDrag():Void {
		if (state != Dragging)
			return;

		if (activeWrapper != null) {
			activeWrapper.control.captureEvents.stopCapture();
		}
		draggingButton = -1;

		// Clear zone hover states
		if (currentHoverZone != null) {
			if (currentHoverZone.onZoneHighlight != null)
				currentHoverZone.onZoneHighlight(currentHoverZone, false);
			currentHoverZone = null;
		}
		if (currentRejectZone != null) {
			if (currentRejectZone.onZoneReject != null)
				currentRejectZone.onZoneReject(currentRejectZone, false);
			currentRejectZone = null;
		}

		// Clear all zone highlights
		if (onDragEndHighlightZones != null)
			onDragEndHighlightZones(dropZones);

		// Restore alpha
		target.alpha = savedAlpha;

		// Fire DragCancel events
		final cancelPos = if (activeWrapper != null) activeWrapper.eventPos else new Point(root.x, root.y);
		if (onDragEvent != null)
			onDragEvent(DragCancel, cancelPos, activeWrapper);
		if (onDragCancel != null)
			onDragCancel(cancelPos, activeWrapper);

		// Return to origin
		root.setPosition(originX, originY);
		restoreLayer();

		// Return to source slot on cancel
		if (sourceSlot != null) {
			sourceSlot.setContent(target);
			sourceSlot.data = sourceData;
			sourceSlot = null;
			sourceData = null;
		}

		activeWrapper = null;
		state = Idle;
	}

	function set_enabled(v:Bool):Bool {
		if (!v && state == Dragging)
			cancelDrag();
		return enabled = v;
	}

	function set_swapMode(v:Bool):Bool {
		if (v && sourceSlot == null)
			throw "swapMode requires sourceSlot (use createFromSlot)";
		return swapMode = v;
	}

	// --- UIElementCustomAddToLayer ---

	public function customAddToLayer(requestedLayer:Null<LayersEnum>, screen:UIScreen, updateMode:Bool):UIElementCustomAddToLayerResult {
		if (requestedLayer == null) {
			if (updateMode)
				throw 'customAddToLayer update mode had no layer';
			else
				return Postponed;
		}
		if (!updateMode && this.root.parent == null)
			screen.addObjectToLayer(this.root, requestedLayer);
		this.screen = screen;
		this.currentLayer = requestedLayer;
		return Added;
	}

	// --- StandardUIElementEvents ---

	public function onEvent(wrapper:UIElementEventWrapper) {
		if (!enabled)
			return;
		if (state == Animating)
			return;
		// One drag at a time, the pointer that started it its owner: another finger's press, move
		// or release over the draggable does nothing to it
		final owner = activeWrapper;
		if (state == Dragging && owner != null && owner.control != wrapper.control)
			return;

		switch wrapper.event {
			case OnPush(button):
				if (draggableButtons.contains(button)) {
					if (onDragStart != null && !onDragStart(wrapper.eventPos, wrapper)) {
						return;
					}

					draggingButton = button;
					state = Dragging;
					activeWrapper = wrapper;

					// Remember origin for return animation
					originX = root.x;
					originY = root.y;

					dragOffset.set(root.x - wrapper.eventPos.x, root.y - wrapper.eventPos.y);
					wrapper.control.captureEvents.startCapture();

					// Apply drag alpha
					savedAlpha = target.alpha;
					if (dragAlpha != null)
						target.alpha = dragAlpha;

					// Reparent to drag layer if configured
					moveToLayer(dragLayer);

					wrapper.control.pushEvent(UICustomEvent("dragStart", null), this);
					if (onDragEvent != null) {
						onDragEvent(DragStart, wrapper.eventPos, wrapper);
					}

					// Notify zone highlight callbacks
					if (onDragStartHighlightZones != null || onDragStartRejectZones != null) {
						var validZones:Array<DropZone> = [];
						var rejectedZones:Array<DropZone> = [];
						for (z in dropZones) {
							if (z.accepts == null || z.accepts(this, z))
								validZones.push(z);
							else
								rejectedZones.push(z);
						}
						if (onDragStartHighlightZones != null)
							onDragStartHighlightZones(validZones);
						if (onDragStartRejectZones != null)
							onDragStartRejectZones(rejectedZones);
					}
				}

			case OnRelease(button):
				if (button == draggingButton && state == Dragging) {
					draggingButton = -1;
					activeWrapper = null;
					wrapper.control.captureEvents.stopCapture();

					// Clear zone hover
					if (currentHoverZone != null) {
						if (currentHoverZone.onZoneHighlight != null)
							currentHoverZone.onZoneHighlight(currentHoverZone, false);
						if (onDragEvent != null)
							onDragEvent(ZoneLeave(currentHoverZone), wrapper.eventPos, wrapper);
						currentHoverZone = null;
					}

					// Clear reject zone hover
					if (currentRejectZone != null) {
						if (currentRejectZone.onZoneReject != null)
							currentRejectZone.onZoneReject(currentRejectZone, false);
						if (onDragEvent != null)
							onDragEvent(ZoneRejectLeave(currentRejectZone), wrapper.eventPos, wrapper);
						currentRejectZone = null;
					}

					// Clear all zone highlights
					if (onDragEndHighlightZones != null)
						onDragEndHighlightZones(dropZones);

					// Restore alpha
					target.alpha = savedAlpha;

					tmpPos.set(wrapper.eventPos.x + dragOffset.x, wrapper.eventPos.y + dragOffset.y);
					var dropPos = tmpPos;
					var zone = findDropZone(wrapper.eventPos);
					var dropResult:DragDropResult = {zone: zone, pos: dropPos};

					// Check if drop is accepted
					var accepted = zone != null;
					if (accepted && onDragDrop != null) {
						accepted = onDragDrop(dropResult, wrapper);
					}

					if (accepted && zone != null) {
						// Successful drop
						var snap = getSnapPosition(zone, dropPos);

						wrapper.control.pushEvent(UICustomEvent("dragDrop", {zone: zone}), this);
						if (onDragEvent != null) {
							onDragEvent(DragEnd, wrapper.eventPos, wrapper);
						}

						startAnimation(root.x, root.y, snap.x, snap.y, snapPathFactory, () -> {
							root.setPosition(snap.x, snap.y);
							restoreLayer();
							if (zone.slot != null) {
								// Swap mode: move displaced content to source slot
								if (swapMode && zone.slot.isOccupied() && sourceSlot != null) {
									var displaced = zone.slot.getContent();
									var displacedData = zone.slot.data;
									zone.slot.clear();
									zone.slot.setContent(target);
									zone.slot.data = sourceData;
									sourceSlot.setContent(displaced);
									sourceSlot.data = displacedData;
								} else {
									zone.slot.setContent(target);
								}
							}
							sourceSlot = null;
							sourceData = null;
							if (onDragEvent != null)
								onDragEvent(DragSnapComplete, wrapper.eventPos, wrapper);
						});
					} else {
						// Failed drop — return to source slot if applicable
						wrapper.control.pushEvent(UICustomEvent("dragCancel", null), this);
						if (onDragEvent != null) {
							onDragEvent(DragCancel, wrapper.eventPos, wrapper);
						}
						if (onDragCancel != null) {
							onDragCancel(wrapper.eventPos, wrapper);
						}

						if (returnToOrigin) {
							startAnimation(root.x, root.y, originX, originY, returnPathFactory, () -> {
								root.setPosition(originX, originY);
								restoreLayer();
								// Return to source slot on failed drop
								if (sourceSlot != null) {
									sourceSlot.setContent(target);
									sourceSlot.data = sourceData;
									sourceSlot = null;
									sourceData = null;
								}
							});
						} else {
							// Stay at current position
							state = Idle;
							restoreLayer();
						}
					}
				}

			case OnMouseMove:
				if (state == Dragging) {
					tmpPos.set(wrapper.eventPos.x + dragOffset.x, wrapper.eventPos.y + dragOffset.y);
					var newPos = dragConstraint != null ? dragConstraint(tmpPos) : tmpPos;
					root.setPosition(newPos.x, newPos.y);

					// Zone hover tracking (accepted + rejected)
					var result = findDropZoneResult(wrapper.eventPos);
					var hoverZone = result.accepted;
					var rejectZone = result.rejected;

					if (hoverZone != currentHoverZone) {
						if (currentHoverZone != null) {
							if (currentHoverZone.onZoneHighlight != null)
								currentHoverZone.onZoneHighlight(currentHoverZone, false);
							if (onDragEvent != null)
								onDragEvent(ZoneLeave(currentHoverZone), wrapper.eventPos, wrapper);
						}
						currentHoverZone = hoverZone;
						if (currentHoverZone != null) {
							if (currentHoverZone.onZoneHighlight != null)
								currentHoverZone.onZoneHighlight(currentHoverZone, true);
							if (onDragEvent != null)
								onDragEvent(ZoneEnter(currentHoverZone), wrapper.eventPos, wrapper);
						}
						// Update alpha for zone highlight
						if (zoneHighlightAlpha != null) {
							target.alpha = if (currentHoverZone != null) zoneHighlightAlpha else if (dragAlpha != null) dragAlpha else savedAlpha;
						}
					}

					// Reject zone tracking
					if (rejectZone != currentRejectZone) {
						if (currentRejectZone != null) {
							if (currentRejectZone.onZoneReject != null)
								currentRejectZone.onZoneReject(currentRejectZone, false);
							if (onDragEvent != null)
								onDragEvent(ZoneRejectLeave(currentRejectZone), wrapper.eventPos, wrapper);
						}
						currentRejectZone = rejectZone;
						if (currentRejectZone != null) {
							if (currentRejectZone.onZoneReject != null)
								currentRejectZone.onZoneReject(currentRejectZone, true);
							if (onDragEvent != null)
								onDragEvent(ZoneRejectEnter(currentRejectZone), wrapper.eventPos, wrapper);
						}
					}

					if (onDragEvent != null) {
						onDragEvent(DragMove, wrapper.eventPos, wrapper);
					}
				}
			default:
		}
	}

	// --- Query ---

	public function isCurrentlyDragging():Bool {
		return state == Dragging;
	}

	public function isAnimating():Bool {
		return state == Animating;
	}

	public function getState():DraggableState {
		return state;
	}

	public function getTarget():Object {
		return target;
	}

	public function getOrigin():Point {
		return new Point(originX, originY);
	}
}
