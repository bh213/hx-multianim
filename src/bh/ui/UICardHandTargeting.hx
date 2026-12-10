package bh.ui;

import bh.base.FPoint;
import bh.multianim.MultiAnimBuilder;
import bh.multianim.MultiAnimBuilder.BuilderResult;
import bh.paths.MultiAnimPaths;
import bh.paths.MultiAnimPaths.PathNormalization;
import bh.ui.UICardHandTypes.CardId;
import bh.ui.UICardHandTypes.TargetHighlightCallback;
import bh.ui.UICardHandTypes.TargetAcceptsCallback;
import bh.ui.UICardHandTypes.TargetHook;
import bh.multianim.MultiAnimBuilder.BuilderResolvedSettings;
import bh.ui.UIInteractiveWrapper;

/** Manages targeting arrow visual and target zone hit-testing.
 *
 *  The arrow is rendered as a chain of `.manim` programmable instances placed along a
 *  `.manim` path (Stretch-normalized from origin to cursor). Each segment and the
 *  arrowhead receive a `valid:bool` parameter for color switching.
 *
 *  Target zones are `.manim` interactives (`UIInteractiveWrapper`) — hit testing uses
 *  `containsPoint()` which handles coordinate transforms automatically via `globalToLocal`.
 *
 *  When no segment/head names are provided, no arrow visual is drawn but target
 *  detection still works. */
class UICardHandTargeting {
	final builder:MultiAnimBuilder;
	final arrowPathName:Null<String>;
	/** Pixels between the arrow's segments; set at any time, read on the next update. Above 0. **/
	public var segmentSpacing(default, set):Float;

	function set_segmentSpacing(v:Float):Float {
		if (!(v > 0))
			throw 'arrowSegmentSpacing must be above 0, got $v';
		return segmentSpacing = v;
	}

	var arrowContainer:h2d.Object;

	// Pool of pre-built segment instances (valid=false and valid=true pairs)
	var segmentPoolInvalid:Array<BuilderResult> = [];
	var segmentPoolValid:Array<BuilderResult> = [];
	var headInvalid:Null<BuilderResult> = null;
	var headValid:Null<BuilderResult> = null;

	var activeSegmentCount:Int = 0;
	var hasArrowVisual:Bool = false;

	var targets:Array<UIInteractiveWrapper> = [];
	var activeTargetId:Null<String> = null;
	var currentValid:Bool = false;

	/** Scratch point reused by path sampling in updateTargetingLine to avoid per-frame FPoint allocation. */
	final _scratch:FPoint = new FPoint(0, 0);

	// Scratches for the targeting hot path (every mouse-move during a card drag).
	// HL is single-threaded; globalToLocal/localToGlobal mutate in place; applyStretch
	// reads x/y and forgets — so a single instance per slot is safe across calls.
	// Same pattern as UIMultiAnimGrid._scratchPoint and UICardHandHelper.scratchPoint.
	final _scratchPt:h2d.col.Point = new h2d.col.Point(0, 0);
	final _scratchOrigin:FPoint = new FPoint(0, 0);
	final _scratchCursor:FPoint = new FPoint(0, 0);

	static inline final MAX_SEGMENTS = 30;

	/** When false, the targeting visual is suppressed (target detection still works). */
	public var arrowEnabled:Bool = true;

	/** When true, arrow endpoint snaps to a point on the hovered target (default: center).
	 *  When false, arrow follows cursor freely — target detection still works. */
	public var snapToTarget:Bool = true;

	/** Optional callback to compute the arrow snap point for a target in the target's local space.
	 *  When null, arrow snaps to interactive center. Receives the target wrapper, returns local-space point. */
	public var arrowSnapPointProvider:Null<(UIInteractiveWrapper) -> FPoint> = null;

	/** Called when a target becomes highlighted or unhighlighted during targeting. */
	public var onTargetHighlight:Null<TargetHighlightCallback> = null;

	/** Optional filter: return false to reject a card from a target. */
	public var acceptsFilter:Null<TargetAcceptsCallback> = null;

	/** Grids' hooks (`UIMultiAnimGrid.registerAsCardTarget`), beside the two callbacks above and
	 *  never wrapped around them, so a grid that leaves takes nothing of the game's with it. Replaced,
	 *  not spliced, on removal: a highlight being told walks the hooks it started with. */
	var hooks:Array<TargetHook> = [];

	/** When non-null, overrides the valid/invalid arrow state (bypasses target hit-testing for visuals). */
	public var forceValid:Null<Bool> = null;

	public function new(builder:MultiAnimBuilder, ?segmentName:String, ?headName:String, ?pathName:String, spacing:Float = 25.0) {
		this.builder = builder;
		this.arrowPathName = pathName;
		this.segmentSpacing = spacing;

		arrowContainer = new h2d.Object();
		arrowContainer.visible = false;

		if (segmentName != null && headName != null && pathName != null) {
			hasArrowVisual = true;

			// Pre-build segment pool
			for (_ in 0...MAX_SEGMENTS) {
				var inv = builder.buildWithParameters(segmentName, ["valid" => false], null, null, false);
				var val = builder.buildWithParameters(segmentName, ["valid" => true], null, null, false);
				inv.object.visible = false;
				val.object.visible = false;
				arrowContainer.addChild(inv.object);
				arrowContainer.addChild(val.object);
				segmentPoolInvalid.push(inv);
				segmentPoolValid.push(val);
			}

			// Build arrowhead
			headInvalid = builder.buildWithParameters(headName, ["valid" => false], null, null, false);
			headValid = builder.buildWithParameters(headName, ["valid" => true], null, null, false);
			headInvalid.object.visible = false;
			headValid.object.visible = false;
			arrowContainer.addChild(headInvalid.object);
			arrowContainer.addChild(headValid.object);
		}
	}

	public function getObject():h2d.Object {
		return arrowContainer;
	}

	// === Target registration (interactive-based) ===

	public function registerTarget(wrapper:UIInteractiveWrapper):Void {
		for (i in 0...targets.length) {
			if (targets[i].id == wrapper.id) {
				targets[i] = wrapper;
				return;
			}
		}
		targets.push(wrapper);
	}

	public function registerTargets(wrappers:Array<UIInteractiveWrapper>):Void {
		for (w in wrappers)
			registerTarget(w);
	}

	@:allow(bh.ui.UIMultiAnimGrid)
	function addHook(hook:TargetHook):Void {
		hooks.push(hook);
	}

	@:allow(bh.ui.UIMultiAnimGrid)
	function removeHook(hook:TargetHook):Void {
		final i = hooks.indexOf(hook);
		if (i < 0)
			return;
		final rest = hooks.copy();
		rest.splice(i, 1);
		hooks = rest;
	}

	/** Whether the card may go to the target: a hook that owns it decides, else `acceptsFilter`. */
	function acceptsTarget(cardId:CardId, wrapper:UIInteractiveWrapper):Bool {
		for (hook in hooks) {
			final accepts = hook.accepts;
			if (accepts != null && hook.owns(wrapper.id))
				return accepts(cardId, wrapper.id, wrapper.metadata);
		}
		return acceptsFilter == null || acceptsFilter(cardId, wrapper.id, wrapper.metadata);
	}

	/** Tells `onTargetHighlight`, then every hook, that a target is (un)highlighted. */
	function notifyHighlight(targetId:String, highlight:Bool, metadata:BuilderResolvedSettings):Void {
		if (onTargetHighlight != null)
			onTargetHighlight(targetId, highlight, metadata);
		final told = hooks;
		for (i in 0...told.length)
			told[i].highlight(targetId, highlight, metadata);
	}

	/** Un-highlights the active target (it stays active; the caller moves on). */
	function unhighlightActive():Void {
		final id = activeTargetId;
		if (id == null || (onTargetHighlight == null && hooks.length == 0))
			return;
		final wrapper = findTarget(id);
		if (wrapper != null)
			notifyHighlight(id, false, wrapper.metadata);
	}

	public function unregisterTarget(id:String):Void {
		if (id == activeTargetId) {
			unhighlightActive();
			activeTargetId = null;
		}
		var i = 0;
		while (i < targets.length) {
			if (targets[i].id == id) {
				targets.splice(i, 1);
				return;
			}
			i++;
		}
	}

	public function clearTargets():Void {
		unhighlightActive();
		activeTargetId = null;
		targets = [];
	}

	/** Hit-test targets and update highlight state (no arrow visual).
	 *  Used during normal drag (arrow disabled) for continuous target feedback.
	 *  @return The ID of the target under cursor, or null if none. */
	public function updateHighlight(sceneX:Float, sceneY:Float, cardId:CardId):Null<String> {
		var hoveredWrapper:Null<UIInteractiveWrapper> = null;
		_scratchPt.set(sceneX, sceneY);
		for (wrapper in targets) {
			if (wrapper.containsPoint(_scratchPt)) {
				if (acceptsTarget(cardId, wrapper)) {
					hoveredWrapper = wrapper;
					break;
				}
			}
		}

		var newTargetId = if (hoveredWrapper != null) hoveredWrapper.id else null;
		if (newTargetId != activeTargetId) {
			unhighlightActive();
			activeTargetId = newTargetId;
			if (activeTargetId != null && hoveredWrapper != null)
				notifyHighlight(activeTargetId, true, hoveredWrapper.metadata);
		}

		return newTargetId;
	}

	/** Hit-test targets at a scene-space position without updating any visuals or highlight state.
	 *  Used for final drop check in direct-drag mode. */
	public function hitTestTargets(sceneX:Float, sceneY:Float, cardId:CardId):Null<String> {
		_scratchPt.set(sceneX, sceneY);
		for (wrapper in targets) {
			if (wrapper.containsPoint(_scratchPt)) {
				if (acceptsTarget(cardId, wrapper))
					return wrapper.id;
			}
		}
		return null;
	}

	/** Update the targeting visual from origin to cursor.
	 *  Places segment programmables along the Stretch-normalized arrow path.
	 *  @param originX, originY — local-space coords for arrow start position
	 *  @param cursorX, cursorY — local-space coords for arrow end position
	 *  @param sceneX, sceneY — scene-space coords for target hit testing
	 *  @return The ID of the target under cursor, or null if none. */
	public function updateTargetingLine(originX:Float, originY:Float, cursorX:Float, cursorY:Float, sceneX:Float, sceneY:Float,
			cardId:CardId):Null<String> {
		arrowContainer.visible = arrowEnabled;

		// Find target under cursor (scene-space coords for containsPoint)
		var hoveredWrapper:Null<UIInteractiveWrapper> = null;
		_scratchPt.set(sceneX, sceneY);
		for (wrapper in targets) {
			if (wrapper.containsPoint(_scratchPt)) {
				if (acceptsTarget(cardId, wrapper)) {
					hoveredWrapper = wrapper;
					break;
				}
			}
		}

		// Update highlight state
		var newTargetId = if (hoveredWrapper != null) hoveredWrapper.id else null;
		if (newTargetId != activeTargetId) {
			unhighlightActive();
			activeTargetId = newTargetId;
			if (activeTargetId != null && hoveredWrapper != null)
				notifyHighlight(activeTargetId, true, hoveredWrapper.metadata);
		}

		var valid = if (forceValid != null) forceValid else hoveredWrapper != null;

		// Snap arrow endpoint to target when hovering a valid target (if snap enabled)
		var endX = cursorX;
		var endY = cursorY;
		if (snapToTarget && valid && hoveredWrapper != null) {
			// Get snap point in target's local space (default: interactive center)
			var hasLocalPoint = false;
			if (arrowSnapPointProvider != null) {
				final fp = arrowSnapPointProvider(hoveredWrapper);
				_scratchPt.set(fp.x, fp.y);
				hasLocalPoint = true;
			} else {
				switch hoveredWrapper.interactive.multiAnimType {
					case MAInteractive(width, height, _, _):
						_scratchPt.set(width * 0.5, height * 0.5);
						hasLocalPoint = true;
					default:
				}
			}
			if (hasLocalPoint) {
				// Convert from target local space to arrow local space — both calls
				// mutate _scratchPt in place and return it.
				hoveredWrapper.interactive.localToGlobal(_scratchPt);
				arrowContainer.globalToLocal(_scratchPt);
				endX = _scratchPt.x;
				endY = _scratchPt.y;
			}
		}

		// Update arrow visuals (uses local-space coords for positioning)
		if (hasArrowVisual && arrowEnabled && arrowPathName != null) {
			var paths = builder.getPaths();
			_scratchOrigin.x = originX;
			_scratchOrigin.y = originY;
			_scratchCursor.x = endX;
			_scratchCursor.y = endY;
			var path = paths.getPath(arrowPathName, Stretch(_scratchOrigin, _scratchCursor));

			// Calculate how many segments fit
			var totalLen = path.totalLength;
			var count = Math.floor(totalLen / segmentSpacing);
			if (count > MAX_SEGMENTS) count = MAX_SEGMENTS;
			if (count < 1) count = 1;

			// Toggle valid state if changed
			if (valid != currentValid) {
				currentValid = valid;
			}

			// Place segments along path
			for (i in 0...count) {
				var rate = (i + 0.5) / (count + 1); // evenly spaced, leaving room for head
				path.getPointInto(rate, _scratch);
				var angle = path.getTangentAngle(rate);

				var inv = segmentPoolInvalid[i];
				var val = segmentPoolValid[i];
				inv.object.visible = !currentValid;
				val.object.visible = currentValid;
				inv.object.setPosition(_scratch.x, _scratch.y);
				inv.object.rotation = angle;
				val.object.setPosition(_scratch.x, _scratch.y);
				val.object.rotation = angle;
			}

			// Hide unused segments
			for (i in count...activeSegmentCount) {
				segmentPoolInvalid[i].object.visible = false;
				segmentPoolValid[i].object.visible = false;
			}
			activeSegmentCount = count;

			// Place arrowhead at end
			path.getPointInto(1.0, _scratch);
			var endAngle = path.getTangentAngle(1.0);
			if (headInvalid != null) {
				headInvalid.object.visible = !currentValid;
				headInvalid.object.setPosition(_scratch.x, _scratch.y);
				headInvalid.object.rotation = endAngle;
			}
			if (headValid != null) {
				headValid.object.visible = currentValid;
				headValid.object.setPosition(_scratch.x, _scratch.y);
				headValid.object.rotation = endAngle;
			}
		}

		return newTargetId;
	}

	/** Clear the targeting visual and reset highlight state. */
	public function clearLine():Void {
		arrowContainer.visible = false;

		// Hide all segments
		for (i in 0...activeSegmentCount) {
			segmentPoolInvalid[i].object.visible = false;
			segmentPoolValid[i].object.visible = false;
		}
		activeSegmentCount = 0;

		// Hide arrowhead
		if (headInvalid != null) headInvalid.object.visible = false;
		if (headValid != null) headValid.object.visible = false;

		unhighlightActive();
		activeTargetId = null;
	}

	function findTarget(id:String):Null<UIInteractiveWrapper> {
		for (w in targets)
			if (w.id == id)
				return w;
		return null;
	}
}
