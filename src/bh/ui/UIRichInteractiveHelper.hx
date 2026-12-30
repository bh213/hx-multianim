package bh.ui;

import bh.base.MAObject.MultiAnimObjectData;
import bh.ui.UIElement.UIScreenEvent;
import bh.ui.UIComponentHost;
import bh.ui.UIInteractiveSource;
import bh.multianim.MultiAnimBuilder.BuilderResolvedSettings;

enum InteractiveState {
	Normal;
	Hover;
	Pressed;
	Disabled;
}

@:nullSafety
class UIRichInteractiveHelper {
	public static inline final RESERVED_KEY = "autoStatus";

	/** Given each warning of a helper (two copies that share an interactive's id): a trace, until a
	 *  game or a test puts something else here. */
	public static dynamic function warn(message:String):Void {
		trace('Warning: ' + message);
	}

	final screen:UIComponentHost;
	final bindings:Map<String, InteractiveBinding> = [];
	/** The host, when it holds keys pressed (a jukebox's key while its track plays): such a key is
	 *  shown `pressed` whatever state the pointer gives it. */
	final heldKeys:Null<UIHeldKeys>;
	/** The ids already warned of (`clash`): once for an id, not on every resync. */
	final clashWarned:Map<String, Bool> = [];

	public function new(screen:UIComponentHost) {
		this.screen = screen;
		heldKeys = Std.isOfType(screen, UIHeldKeys) ? cast screen : null;
	}

	/** Shows a binding's state on its result: `pressed` instead while the host holds the key. */
	function show(interactiveId:String, binding:InteractiveBinding, state:InteractiveState):Void {
		UIStatusTools.setStatus(binding.target, stateName(state != Disabled && isHeld(interactiveId) ? Pressed : state), binding.stateParam);
	}

	function isHeld(interactiveId:String):Bool {
		final keys = heldKeys;
		return keys != null && keys.isKeyHeld(interactiveId);
	}

	/** Scan source.getInteractives() for metadataKey metadata, auto-wire state machines.
	 *  Optional prefix matches the one used in screen.addInteractives(source, prefix).
	 *  metadataKey defaults to "bind". The key "autoStatus" is reserved for screen auto-wiring.
	 *  NOTE: Only one helper should bind a given interactive ID. The collision check only guards
	 *  against conflicts with the screen's auto-helper (autoStatus). Two manual helpers binding
	 *  the same interactive with different keys will both drive setParameter(), last-writer-wins. */
	public function register(source:UIInteractiveSource, ?prefix:String, metadataKey:String = "bind"):Void {
		if (metadataKey == RESERVED_KEY)
			throw '"$RESERVED_KEY" is reserved for screen auto-wiring — use "bind" or a custom key';
		registerInternal(source, prefix, metadataKey);
	}

	/** Internal registration for screen auto-wiring. Uses the reserved "autoStatus" key. */
	@:allow(bh.ui.screens.UIScreenBase)
	function registerAutoStatus(source:UIInteractiveSource, ?prefix:String):Void {
		registerInternal(source, prefix, RESERVED_KEY);
	}

	/**
	 * A binding is found by its interactive's id, so two interactives of one source with one id have
	 * one binding. That is right for two areas of one thing (a head and a body, both `hero`), and
	 * wrong for two copies of a thing with a fixed id (two `dynamicRef`s to one button, one
	 * `programmable3d` twice in a scene): only one copy would follow the pointer, and their events
	 * carry the same id. True for the second kind, which is warned of once for an id (`warn`). The
	 * binding is one copy's, as before: the one listed last when registered, and after that the one
	 * that has it (`resync`). Asked only when an id is met a second time in one pass.
	 */
	function clash(fullId:String, source:UIInteractiveSource, first:bh.base.MAObject, second:bh.base.MAObject, metadataKey:String):Bool {
		if (ownerOf(source, first) == ownerOf(source, second))
			return false;
		if (!clashWarned.exists(fullId)) {
			clashWarned.set(fullId, true);
			warn('two interactives have the id "' + fullId + '" and ' + metadataKey + ', and they belong to two copies of a thing:'
				+ ' only one copy follows the pointer, and events from both carry the same id.'
				+ " Give each copy a different id from a parameter: interactive(..., $id, ...), with id => \"a\" where the copy is placed");
		}
		return true;
	}

	function registerInternal(source:UIInteractiveSource, prefix:Null<String>, metadataKey:String):Void {
		final met = new Map<String, bh.base.MAObject>();
		for (obj in source.getInteractives()) {
			switch obj.multiAnimType {
				case MAInteractive(_, _, identifier, meta):
					if (meta != null) {
						final brs = new BuilderResolvedSettings(meta);
						final paramName = brs.getStringOrDefault(metadataKey, "");
						if (paramName != "") {
							final fullId = prefix != null ? '$prefix.$identifier' : identifier;
							// a second copy with the id of one met before is warned of
							final before = met.get(fullId);
							if (before == null)
								met.set(fullId, obj);
							else
								clash(fullId, source, before, obj, metadataKey);
							// Check for collision with screen's auto-helper
							if (metadataKey != RESERVED_KEY) {
								final autoHelper = screen.getAutoInteractiveHelper();
								if (autoHelper != null && autoHelper.hasBinding(fullId))
									throw 'interactive "$fullId" is already managed by screen auto-wiring ($RESERVED_KEY) — cannot also register with "$metadataKey"';
							}
							bind(fullId, source, paramName, prefix, ownerOf(source, obj));
						}
					}
				default:
			}
		}
	}

	/** Remove all bindings associated with a source. */
	public function unregister(source:UIInteractiveSource):Void {
		final toRemove:Array<String> = [];
		for (id => binding in bindings) {
			if (binding.source == source)
				toRemove.push(id);
		}
		for (id in toRemove)
			bindings.remove(id);
	}

	/** Resync bindings for a source against its current interactives list. Removes bindings whose
	 *  ids no longer exist in source.getInteractives() (filtered by prefix), and adds bindings for
	 *  any new ids. Existing bindings are PRESERVED — their currentState is not reset — and follow
	 *  the result that holds their interactive now (a dynamicRef whose template was swapped, or
	 *  that a rebuild made again, is a new result with the same ids).
	 *  Used after a SWITCH arm flip / REPEAT rebuild changes which interactives are present.
	 *  metadataKey must match what was used in the original register() call. */
	public function resync(source:UIInteractiveSource, ?prefix:String, metadataKey:String = "bind"):Void {
		// The owner of an interactive is another result only through a dynamicRef: without one, a
		// binding that drives the source itself stays as it is
		final sourceHasDynamicRefs = Std.isOfType(source, bh.multianim.LiveProgrammable)
			&& (cast source : bh.multianim.LiveProgrammable).getDynamicRefKeys().length > 0;
		// 1. Walk current interactives, build expected id set + collect new bindings to add
		final expectedIds = new Map<String, bh.base.MAObject>();
		final toAdd:Array<{id:String, paramName:String, obj:bh.base.MAObject}> = [];
		var moves:Null<Map<String, {owner:UIInteractiveSource, paramName:String}>> = null;
		for (obj in source.getInteractives()) {
			switch obj.multiAnimType {
				case MAInteractive(_, _, identifier, meta):
					if (meta != null) {
						final brs = new BuilderResolvedSettings(meta);
						final paramName = brs.getStringOrDefault(metadataKey, "");
						if (paramName != "") {
							final fullId = prefix != null ? '$prefix.$identifier' : identifier;
							// a second copy with the id of one met before (as in registerInternal) is
							// warned of, and the copy that has the binding keeps it: it would go from
							// one to the other at every resync
							final before = expectedIds.get(fullId);
							if (before == null)
								expectedIds.set(fullId, obj);
							else if (clash(fullId, source, before, obj, metadataKey)) {
								final had = bindings.get(fullId);
								if (moves != null && had != null && ownerOf(source, obj) == had.target)
									moves.remove(fullId);
								continue;
							}
							final existing = bindings.get(fullId);
							if (existing == null)
								toAdd.push({id: fullId, paramName: paramName, obj: obj});
							else if (existing.source == source && existing.prefix == prefix
								&& (sourceHasDynamicRefs || existing.target != source)) {
								final owner = ownerOf(source, obj);
								if (owner != existing.target) {
									if (moves == null)
										moves = new Map();
									moves.set(fullId, {owner: owner, paramName: paramName});
								}
							}
						}
					}
				default:
			}
		}

		// The bindings whose interactive is another result's now follow it (not one whose own
		// result is still there under the same id, beside a second copy)
		if (moves != null) {
			for (fullId => move in moves) {
				final existing = bindings.get(fullId);
				if (existing == null)
					continue;
				existing.target = move.owner;
				existing.stateParam = move.paramName;
				// A new result is built at its own default: it takes the state the binding holds
				if (existing.currentState != Normal || isHeld(fullId))
					show(fullId, existing, existing.currentState);
			}
		}

		// 2. Remove stale bindings scoped to (source, prefix) — exact prefix equality. Bindings
		//    registered with a different prefix on the same source are left alone (dual-prefix safe).
		final toRemove:Array<String> = [];
		for (id => binding in bindings) {
			if (binding.source != source) continue;
			if (binding.prefix != prefix) continue;
			if (!expectedIds.exists(id)) toRemove.push(id);
		}
		for (id in toRemove) bindings.remove(id);

		// 3. Add bindings for new ids only — existing bindings keep their currentState
		for (entry in toAdd)
			bind(entry.id, source, entry.paramName, prefix, ownerOf(source, entry.obj));
	}

	static function stateName(state:InteractiveState):String {
		return switch state {
			case Normal: "normal";
			case Hover: "hover";
			case Pressed: "pressed";
			case Disabled: "disabled";
		};
	}

	/** Internal accessor for screen auto-wiring resync — uses the reserved metadata key. */
	@:allow(bh.ui.screens.UIScreenBase)
	function resyncAutoStatus(source:UIInteractiveSource, ?prefix:String):Void {
		resync(source, prefix, RESERVED_KEY);
	}

	/** Remove all bindings with the given prefix. */
	public function unregisterByPrefix(prefix:String):Void {
		final dotPrefix = '$prefix.';
		final toRemove:Array<String> = [];
		for (id in bindings.keys()) {
			if (StringTools.startsWith(id, dotPrefix))
				toRemove.push(id);
		}
		for (id in toRemove)
			bindings.remove(id);
	}

	/** Check if a binding exists for the given interactive id. */
	public function hasBinding(interactiveId:String):Bool {
		return bindings.exists(interactiveId);
	}

	/** Fill `out` with the ids of the bindings registered under `prefix` (by `register(source, prefix)`
	 *  or `resync`). These are the full `'<prefix>.<identifier>'` ids the state methods take. */
	public function getBindingIds(prefix:String, out:Array<String>):Void {
		out.resize(0);
		for (id => binding in bindings)
			if (binding.prefix == prefix)
				out.push(id);
	}

	/** Manually bind an interactive to a source's parameter. `prefix` records the scope used when
	 *  the binding was created (from `register`/`registerAutoStatus`); it is consulted by `resync`
	 *  to avoid wiping bindings on the same source that were registered under a different prefix. */
	public function bind(interactiveId:String, source:UIInteractiveSource, stateParam:String = "status", ?prefix:String,
			?target:UIInteractiveSource):Void {
		bindings.set(interactiveId, {
			source: source,
			target: target != null ? target : source,
			prefix: prefix,
			stateParam: stateParam,
			currentState: Normal,
			enteredPressedViaHover: false,
		});
	}

	/** Remove a single binding. */
	public function unbind(interactiveId:String):Void {
		bindings.remove(interactiveId);
	}

	/** Remove all bindings. */
	public function unbindAll():Void {
		bindings.clear();
	}

	/** Reset binding state to Normal and set the parameter to "normal".
	 *  Used after external code (e.g. drag helpers) bypasses the normal state machine. */
	public function resetState(interactiveId:String):Void {
		final binding = bindings.get(interactiveId);
		if (binding == null) return;
		binding.currentState = Normal;
		show(interactiveId, binding, Normal);
	}

	/** Set binding state to Hover and set the parameter to "hover".
	 *  Used by position-based hover detection that bypasses Interactive events. */
	public function setHoverState(interactiveId:String):Void {
		final binding = bindings.get(interactiveId);
		if (binding == null) return;
		binding.currentState = Hover;
		show(interactiveId, binding, Hover);
	}

	/** Set disabled state. Also disables the UIInteractiveWrapper to gate events. */
	public function setDisabled(interactiveId:String, disabled:Bool):Void {
		final binding = bindings.get(interactiveId);
		if (binding == null) return;

		final wrapper = screen.getInteractive(interactiveId);
		if (wrapper != null)
			wrapper.disabled = disabled;

		if (disabled) {
			binding.currentState = Disabled;
			show(interactiveId, binding, Disabled);
		} else {
			final isHovered = wrapper != null && wrapper.hovered;
			binding.currentState = isHovered ? Hover : Normal;
			show(interactiveId, binding, binding.currentState);
		}
	}

	/** Forward a non-state parameter to the bound result. */
	public function setParameter(interactiveId:String, param:String, value:Dynamic):Void {
		final binding = bindings.get(interactiveId);
		if (binding != null)
			binding.target.setParameter(param, value);
	}

	/** Access the bound source for a given interactive. Returns the `UIInteractiveSource` that
	 *  owns the interactive — either a `BuilderResult` (runtime path) or a codegen instance; for an
	 *  interactive a dynamicRef placed, that dynamicRef's result. */
	public function getSource(interactiveId:String):Null<UIInteractiveSource> {
		final binding = bindings.get(interactiveId);
		return binding?.target;
	}

	/** The result whose param an interactive's binding drives: the dynamicRef child (at any depth)
	 *  whose own interactives hold it — a button placed by dynamicRef has its own `status` — else
	 *  `source` (an interactive of its own, or of a staticRef target, which follows its params). */
	@:allow(bh.ui.screens.UIScreenBase)
	static function ownerOf(source:UIInteractiveSource, obj:bh.base.MAObject):UIInteractiveSource {
		// an `interactive` line of a 3D thing a view shows (`bh.ui.View3D`): the parameter is the thing's
		if (bh.ui.UIInteractives3D.made > 0) {
			final layer:Null<bh.ui.UIInteractives3D> = Std.downcast(obj.parent, bh.ui.UIInteractives3D);
			if (layer != null) {
				final thing = layer.sourceOf(obj);
				if (thing != null)
					return thing;
			}
		}
		final owner = findDynamicRefOwner(source, obj);
		return owner != null ? owner : source;
	}

	static function findDynamicRefOwner(source:UIInteractiveSource, obj:bh.base.MAObject):Null<UIInteractiveSource> {
		// Every dynamicRef child, one per site: unnamed sites that share a key (a dynamicRef in a
		// repeat) are each searched, which getDynamicRef of that key refuses
		if (!Std.isOfType(source, bh.multianim.LiveProgrammable)) return null;
		final live:bh.multianim.LiveProgrammable = cast source;
		for (child in live.getDynamicRefResults()) {
			if (child.interactives.indexOf(obj) >= 0) return child;
			final deeper = findDynamicRefOwner(child, obj);
			if (deeper != null) return deeper;
		}
		return null;
	}

	/**
	 * Handle interactive events. Call from onScreenEvent.
	 * Returns true if the event was for a bound interactive.
	 */
	public function handleEvent(event:UIScreenEvent):Bool {
		switch event {
			case UIInteractiveEvent(innerEvent, id, _, _):
				final binding = bindings.get(id);
				if (binding == null) return false;
				if (binding.currentState == Disabled) return true;

				switch innerEvent {
					case UIEntering(_):
						if (binding.currentState == Normal) {
							binding.currentState = Hover;
							show(id, binding, Hover);
						}
					case UIPush:
						if (binding.currentState == Hover || binding.currentState == Normal) {
							binding.enteredPressedViaHover = binding.currentState == Hover;
							binding.currentState = Pressed;
							show(id, binding, Pressed);
						}
					case UIClick:
						if (binding.currentState == Pressed) {
							// Touch: no prior hover, return to Normal. Mouse: return to Hover.
							final target = binding.enteredPressedViaHover ? Hover : Normal;
							binding.currentState = target;
							show(id, binding, target);
						}
					case UILeaving:
						if (binding.currentState == Hover || binding.currentState == Pressed) {
							binding.currentState = Normal;
							show(id, binding, Normal);
						}
					default:
				}
				return true;
			default:
				return false;
		}
	}
}

private typedef InteractiveBinding = {
	// The source registered (resync and unregister match on it)
	source:UIInteractiveSource,
	// The result whose state param the binding drives: source, or the dynamicRef child that
	// placed the interactive (its `status` is its own)
	target:UIInteractiveSource,
	prefix:Null<String>,
	stateParam:String,
	currentState:InteractiveState,
	enteredPressedViaHover:Bool,
}
