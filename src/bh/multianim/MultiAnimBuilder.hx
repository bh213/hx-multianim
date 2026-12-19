package bh.multianim;

import bh.multianim.MacroCompatTypes;
import h2d.Tile;
import bh.ui.UIElementBuilder;
import h2d.HtmlText;
import bh.paths.AnimatedPath;
import bh.paths.AnimatedPath.AnimatedPathMode;
import bh.paths.AnimatedPath.CurveSlot;
import bh.paths.MultiAnimPaths.Path;
import bh.stateanim.AnimationFrame;
import bh.stateanim.AnimationSM;
import bh.stateanim.AnimationSM.AnimationFrameState;
import bh.base.FPoint;
import bh.base.Point;
import h2d.TileGroup;
import bh.base.filters.ReplacePaletteShader;
import bh.base.Palette;
import bh.base.filters.PixelOutline;
import h2d.Layers;
import h2d.Mask;
import bh.multianim.layouts.MultiAnimLayouts;
import bh.base.HeapsUtils.solidTile;
import bh.base.HeapsUtils.solidBitmap;
import bh.base.MAObject;
import bh.multianim.CoordinateSystems;
import bh.base.Hex.OffsetCoord;
import bh.base.Hex.DoubledCoord;
import bh.base.PixelLine;
import h2d.Object;
import bh.multianim.MultiAnimParser;
import bh.multianim.MultiAnimParser.SwitchArm;
import bh.multianim.data.DataPick;
import bh.multianim.data.DataSchema;
import bh.multianim.data.DataTable;
import bh.multianim.BuilderError;
import bh.multianim.Extensions;
import bh.multianim.ExtCatalog;
import bh.multianim.ShaderCatalog.ShaderParamInfo;
import bh.base.ResourceLoader;
import bh.base.TweenManager;
import bh.base.TweenManager.Tween;
import bh.base.TweenManager.TweenSequence;
import bh.base.TweenManager.TweenProperty;
import bh.base.Particles.ForceField;
import bh.base.Particles.BoundsMode;
import bh.base.Particles.SubEmitTrigger;
import bh.base.MacroUtils;
import bh.base.Atlas2.IAtlas2;
import bh.base.Atlas2.InlineAtlas2;
import bh.base.Atlas2.AtlasEntry;

using bh.base.MapTools;
using bh.multianim.ParseUtils;
using StringTools;
using bh.base.ColorUtils;

/** A tile an autotile index draws at a position, turned as its mapping says: the flips are in the tile, the quarter turns clockwise beside it. **/
typedef AutotileTile = {
	/** Placed in the frame it was cut from (`dx`, `dy`): an atlas frame its packer trimmed keeps its place. **/
	final tile:h2d.Tile;
	final rotation:Int;
	/** The frame's size: the tile's own, or an atlas frame's untrimmed one (`orig:`). **/
	final width:Int;
	final height:Int;
	/** The source's tile as it was cut, before any flip, and the source index it is (`mapping: [2: 5 rot90]`'s 5). **/
	final source:h2d.Tile;
	final sourceIndex:Int;
	/** How the mapping turns it: `Autotile.transform`'s bits, the flips and the quarter turns. **/
	final transform:Int;
	/** The tile turned as `rotation` says, made the first time it is asked for: half round in its frame (both flips), a quarter turn a tile of the autotile's page of turned sources (`autotileTurnPage`), flipped. **/
	var ?turned:h2d.Tile;
	/** The piece a tile map is given (`autotileTileAt`), made the first time: half round in its frame for `rot180`; this tile itself otherwise. **/
	var ?piece:bh.base.TileMap.MapFrame;
}

/** An autotile's sources it turns a quarter, each drawn once turned clockwise on one page: by source index, its tile on the page, placed in its turned frame. **/
private typedef AutotileTurnPage = Map<Int, h2d.Tile>;

// Place this after imports, before any class definitions
@:nullSafety
private enum ComputedShape {
	Line(x1:Int, y1:Int, x2:Int, y2:Int, color:Int);
	Rect(x:Int, y:Int, w:Int, h:Int, color:Int, filled:Bool);
	Pixel(x:Int, y:Int, color:Int);
}


@:nullSafety
@:allow(bh.multianim.BuilderResult)
class Updatable implements IUpdatable {
	final updatables:Array<NamedBuildResult>;
	final addedObjects:Array<h2d.Object> = [];

	function new(updatables:Array<NamedBuildResult>) {
		if (updatables == null || updatables.length == 0)
			throw BuilderError.of('empty updatable');
		this.updatables = updatables;
	}

	public function setVisibility(visible:Bool) {
		for (type in updatables) {
			type.getBuiltHeapsObject().toh2dObject().visible = visible;
		}
	}

	public function updateText(newText:String, throwIfAnyFails = true) {
		for (v in updatables) {
			switch v.object {
				case HeapsText(t):
					t.text = newText;
				default:
					if (throwIfAnyFails)
						throw BuilderError.of('invalid updateText: expected HeapsText but got ' + v.object);
			}
		}
	}

	public function updateTile(newTile:h2d.Tile, throwIfAnyFails = true) {
		for (v in updatables) {
			switch v.object {
				case HeapsBitmap(b):
					b.tile = newTile;
				default:
					if (throwIfAnyFails)
						throw BuilderError.of('invalid updateTile: expected HeapsBitmap but got ' + v.object);
			}
		}
	}

	public function setObject(newObject:h2d.Object) {
		if (updatables.length != 1)
			throw BuilderError.of('setObject needs exactly one updatable');
		if (addedObjects.length == 1 && addedObjects[0] == newObject)
			return; // nothing to do

		for (o in addedObjects)
			o.remove();
		addedObjects.resize(0);

		final parent = updatables[0].object.toh2dObject();
		parent.addChild(newObject);
		addedObjects.push(newObject);
	}

	public function addObject(newObject:h2d.Object) {
		if (updatables.length != 1)
			throw BuilderError.of('addObject needs exactly one updatable');

		final parent = updatables[0].object.toh2dObject();
		parent.addChild(newObject);
		addedObjects.push(newObject);
	}

	public function clearObjects() {
		for (v in updatables) {
			v.object.toh2dObject().removeChildren();
		}
		addedObjects.resize(0);
	}
}

@:nullSafety
class BuilderResolvedSettings {
	var settings:ResolvedSettings;

	public function new(settings) {
		this.settings = settings;
	}

	public function hasSettings():Bool {
		return settings != null;
	}

	/** Returns true if the given key exists in the settings. */
	public function has(key:String):Bool {
		if (settings == null)
			return false;
		return settings.exists(key);
	}

	/** The one way a setting is read, by these readers and by `UIScreenBase.get*Settings` (UI-61). */
	public static function stringOf(value:SettingValue):String {
		return switch value {
			case RSVString(s): s;
			case RSVInt(i): '$i';
			case RSVColor(c): '$c';
			case RSVFloat(f): '$f';
			case RSVBool(b): b ? "true" : "false";
		};
	}

	/** An int from an int, a float (truncated), a bool (1/0) or a number written as text; a colour is
	 *  refused (read it as a colour). */
	public static function intOf(settingName:String, value:SettingValue):Int {
		return switch value {
			case RSVInt(i): i;
			case RSVFloat(f): Std.int(f);
			case RSVBool(b): b ? 1 : 0;
			case RSVString(s):
				final hex = hexOf(s);
				if (hex != null)
					hex;
				else
					Std.int(numberOf(settingName, s));
			case RSVColor(c): throw BuilderError.of('setting "$settingName" is a colour, not a number: read it as a colour', "invalid_setting");
		};
	}

	/** The whole text as a decimal number (`12`, `-3`, `2.5`, `.5`, `1e3`), or a BuilderError. */
	static function numberOf(settingName:String, s:String):Float {
		final t = StringTools.trim(s);
		if (!~/^[+-]?([0-9]+\.?[0-9]*|\.[0-9]+)([eE][+-]?[0-9]+)?$/.match(t))
			throw BuilderError.of('setting "$settingName" is "$s", not a number', "invalid_setting");
		return Std.parseFloat(t);
	}

	/** The text as `0x…` hex, or null when it is not that. */
	static function hexOf(s:String):Null<Int> {
		final t = StringTools.trim(s);
		return ~/^0[xX][0-9a-fA-F]{1,8}$/.match(t) ? Std.parseInt(t) : null;
	}

	/** A float from a float, an int, a bool (1/0) or a number written as text; a colour is refused. */
	public static function floatOf(settingName:String, value:SettingValue):Float {
		return switch value {
			case RSVFloat(f): f;
			case RSVInt(i): i * 1.0;
			case RSVBool(b): b ? 1.0 : 0.0;
			case RSVString(s): numberOf(settingName, s);
			case RSVColor(c): throw BuilderError.of('setting "$settingName" is a colour, not a number: read it as a colour', "invalid_setting");
		};
	}

	/** A colour (`0xAARRGGBB`) from a colour, an int, or an integer written as text (`0xFF336699`). */
	public static function colorOf(settingName:String, value:SettingValue):Int {
		return switch value {
			case RSVColor(c): c;
			case RSVInt(i): i;
			case RSVString(s):
				final t = StringTools.trim(s);
				final i:Null<Int> = ~/^(0[xX][0-9a-fA-F]{1,8}|[0-9]+)$/.match(t) ? Std.parseInt(t) : null;
				if (i == null)
					throw BuilderError.of('setting "$settingName" is "$s", not a colour', "invalid_setting");
				i;
			case RSVFloat(f): throw BuilderError.of('setting "$settingName" is the float $f, not a colour', "invalid_setting");
			case RSVBool(b): throw BuilderError.of('setting "$settingName" is the bool $b, not a colour', "invalid_setting");
		};
	}

	/** A bool from a bool, a number (not 0) or `true`/`false`, `yes`/`no`, `1`/`0` as text. */
	public static function boolOf(settingName:String, value:SettingValue):Bool {
		return switch value {
			case RSVBool(b): b;
			case RSVInt(i): i != 0;
			case RSVColor(c): c != 0;
			case RSVFloat(f): f != 0;
			case RSVString(s):
				switch (StringTools.trim(s).toLowerCase()) {
					case "true" | "1" | "yes": true;
					case "false" | "0" | "no": false;
					default: throw BuilderError.of('setting "$settingName" is "$s", not a bool', "invalid_setting");
				};
		};
	}

	function present(settingName:String, kind:String):SettingValue {
		if (settings == null)
			throw BuilderError.of('settings not found, was looking for $settingName');
		final r = settings[settingName];
		if (r == null)
			throw BuilderError.of('expected $kind setting $settingName to be present but was not');
		return r;
	}

	function valueOf(settingName:String):Null<SettingValue> {
		return settings == null ? null : settings[settingName];
	}

	public function getStringOrDefault(settingName:String, defaultString:String):String {
		final r = valueOf(settingName);
		return r == null ? defaultString : stringOf(r);
	}

	public function getStringOrException(settingName:String):String {
		return stringOf(present(settingName, "string"));
	}

	public function getIntOrException(settingName:String):Int {
		return intOf(settingName, present(settingName, "int"));
	}

	public function getIntOrDefault(settingName:String, defaultValue:Int):Int {
		final r = valueOf(settingName);
		return r == null ? defaultValue : intOf(settingName, r);
	}

	public function getFloatOrException(settingName:String):Float {
		return floatOf(settingName, present(settingName, "float"));
	}

	public function getFloatOrDefault(settingName:String, defaultValue:Float):Float {
		final r = valueOf(settingName);
		return r == null ? defaultValue : floatOf(settingName, r);
	}

	public function getColorOrException(settingName:String):Int {
		return colorOf(settingName, present(settingName, "color"));
	}

	public function getColorOrDefault(settingName:String, defaultValue:Int):Int {
		final r = valueOf(settingName);
		return r == null ? defaultValue : colorOf(settingName, r);
	}

	public function keys():Iterator<String> {
		if (settings == null)
			return [].iterator();
		return settings.keys();
	}

	public function getBoolOrDefault(settingName:String, defaultValue:Bool):Bool {
		final r = valueOf(settingName);
		return r == null ? defaultValue : boolOf(settingName, r);
	}
}

private typedef SavedFlowProperties = {
	horizontalAlign:Null<h2d.Flow.FlowAlign>,
	verticalAlign:Null<h2d.Flow.FlowAlign>,
	offsetX:Int, offsetY:Int,
	isAbsolute:Bool,
	minWidth:Null<Int>, minHeight:Null<Int>,
	paddingLeft:Int, paddingTop:Int, paddingRight:Int, paddingBottom:Int,
};

/** The start of a conditional or param-dependent `repeatable` in a flow, built with no wrapper so
 *  the flow lays out each item (builder and codegen alike): its items are the flow's children from
 *  here to `end`. Both are invisible (the flow skips them). Hidden, the repeat's items and its end
 *  leave the flow (`held`, with the flow properties the flow drops) and come back after it. */
/** A repeatable's own `@flow.*` (`@flow.halign(right) repeatable(…)`), resolved: a repeat the flow
 *  lays out item by item gives each item its flow properties. */
@:nullSafety
class FlowItemProps {
	public final horizontalAlign:Null<h2d.Flow.FlowAlign>;
	public final verticalAlign:Null<h2d.Flow.FlowAlign>;
	public final offsetX:Null<Int>;
	public final offsetY:Null<Int>;
	public final isAbsolute:Bool;

	public function new(horizontalAlign:Null<h2d.Flow.FlowAlign>, verticalAlign:Null<h2d.Flow.FlowAlign>, offsetX:Null<Int>, offsetY:Null<Int>,
			isAbsolute:Bool) {
		this.horizontalAlign = horizontalAlign;
		this.verticalAlign = verticalAlign;
		this.offsetX = offsetX;
		this.offsetY = offsetY;
		this.isAbsolute = isAbsolute;
	}

	public function apply(flow:h2d.Flow, item:h2d.Object):Void {
		final props = flow.getProperties(item);
		if (props == null) return;
		if (horizontalAlign != null) props.horizontalAlign = horizontalAlign;
		if (verticalAlign != null) props.verticalAlign = verticalAlign;
		final ox = offsetX;
		if (ox != null) props.offsetX = ox;
		final oy = offsetY;
		if (oy != null) props.offsetY = oy;
		if (isAbsolute) props.isAbsolute = true;
	}
}

@:nullSafety
class FlowSpliceMarker extends h2d.Object {
	public final end:h2d.Object;
	public final held:Array<h2d.Object> = [];
	final heldProps:Array<Null<SavedFlowProperties>> = [];
	/** The repeat's own `@flow.*`, given to an item that comes into the flow with no properties of
	 *  its own (one added at runtime: a codegen loop's). */
	public var itemProps:Null<FlowItemProps> = null;

	public function new() {
		super();
		end = new h2d.Object();
		end.visible = false;
		visible = false;
	}

	/** The repeat's items, in the flow or held. */
	public function items():Array<h2d.Object> {
		final out:Array<h2d.Object> = [];
		if (held.length > 0) {
			for (item in held)
				if (item != end) out.push(item);
			return out;
		}
		final p = parent;
		if (p == null || end.parent != p) return out;
		var i = p.getChildIndex(this) + 1;
		final last = p.getChildIndex(end);
		while (i < last)
			out.push(p.getChildAt(i++));
		return out;
	}

	/** Take the items and the end out of the flow, into `held`. The marker itself stays. */
	public function hold():Void {
		final p = parent;
		if (p == null || end.parent != p) return;
		final taken = items();
		taken.push(end);
		for (item in taken) {
			held.push(item);
			heldProps.push(IncrementalUpdateContext.saveFlowProperties(item, p));
			p.removeChild(item);
		}
	}

	/** Put what `hold` took back after the marker, in order. */
	public function release():Void {
		final p = parent;
		if (p == null || held.length == 0) return;
		var at = p.getChildIndex(this) + 1;
		for (i in 0...held.length) {
			p.addChildAt(held[i], at++);
			final saved = heldProps[i];
			if (saved != null) IncrementalUpdateContext.restoreFlowProperties(held[i], p, saved);
			else if (held[i] != end) giveItemProps(held[i]);
		}
		held.resize(0);
		heldProps.resize(0);
	}

	/** Take every item out (in the flow or held), for a rebuild. */
	public function removeItems():Array<h2d.Object> {
		final taken = items();
		if (held.length > 0) {
			final endProps = heldProps[held.length - 1];
			held.resize(0);
			heldProps.resize(0);
			held.push(end);
			heldProps.push(endProps);
		} else
			for (item in taken)
				item.remove();
		return taken;
	}

	/** Add an item before the end (held, while the repeat is). */
	public function addItem(item:h2d.Object):Void {
		if (held.length > 0) {
			held.insert(held.length - 1, item);
			heldProps.insert(heldProps.length - 1, null);
			return;
		}
		final p = end.parent;
		if (p != null) {
			p.addChildAt(item, p.getChildIndex(end));
			giveItemProps(item);
		}
	}

	// Off: on JavaScript Std.downcast takes and gives only non-null values under null safety (the studio's bundle)
	@:nullSafety(Off)
	function giveItemProps(item:h2d.Object):Void {
		final props = itemProps;
		final flow:Null<h2d.Flow> = Std.downcast(item.parent, h2d.Flow);
		if (props != null && flow != null) props.apply(flow, item);
	}

	/** Make the marker's own children (what a codegen loop built into it) items, in order. */
	public function spliceChildren():Void {
		while (numChildren > 0) {
			final child = getChildAt(0);
			removeChild(child);
			addItem(child);
		}
	}
}

@:nullSafety
private typedef DynamicNameBinding = {
	paramName:String,
	// What a change of swaps the template: paramName, and when it is a @final the params it uses
	templateRefs:Array<String>,
	container:h2d.Object,
	currentName:String,
	// Stable map key for internalResults.dynamicRefs. For `#name dynamicRef($template)` this is the
	// explicit name and stays the same across template swaps. For unnamed sites this equals the
	// current template name — it moves with each rebuild (preserves legacy behavior).
	stableKey:String,
	node:Node,
	parameters:Map<String, ReferenceableValue>,
	externalReference:Null<String>,
	internalResults:InternalBuilderResults,
	// Build-time params when the arguments use a loop variable or nested @final (see
	// MultiAnimBuilder.inScope); null when they use only the context's own params.
	scope:Null<Map<String, ResolvedIndexParameters>>,
};

// Promoted from an anonymous struct so applyUpdates can mark entries by generation
// (fire-once dedup across the reverse-index walk) without a per-call allocation.
// `gen` is the last applyUpdates cycle in which this tracked was marked relevant by
// the reverse index `trackedByParam`. Mutable in place.
@:nullSafety
private class TrackedExpression {
	public var updateFn:Void->Void;
	public var paramRefs:Array<String>;
	public var object:Null<h2d.Object>;
	public var gen:Int = 0;
	// Stable build/declaration sequence assigned in trackExpression(). applyUpdates fires
	// relevant trackeds sorted by it so a batched multi-param update composes in declaration
	// order (last write wins for two trackeds touching overlapping properties of the same
	// object) instead of the reverse index's grouped-by-param order. Survives
	// cleanupDestroyedSubtree splices — relative order of survivors is preserved.
	public var declOrder:Int = 0;
	// The sequence it was tracked at, whatever its declOrder: one tracked during an applyUpdates
	// cycle is not fired by that cycle's sweep.
	public var born:Int = 0;
	// A structural rebuild (repeat, @switch arm, staticRef) or a restart (a stateanim's play): it
	// throws away what it holds or where it is, so showing a hidden ancestor again replays it only
	// when it is `stale` — skipped by applyUpdates while its object was detached — not to re-draw
	// like other expressions.
	public var replayOnlyWhenStale:Bool = false;
	public var stale:Bool = false;
	public inline function new(updateFn:Void->Void, paramRefs:Array<String>, object:Null<h2d.Object>) {
		this.updateFn = updateFn;
		this.paramRefs = paramRefs;
		this.object = object;
	}
}

// Same shape as TrackedExpression: promoted from an anonymous struct so the
// dynamicRef forwarding pass in applyUpdates can mark relevant bindings by
// generation via the reverse-index walk over `dynamicRefBindingsByParam`.
@:nullSafety
private class DynamicRefBinding {
	public var childContext:IncrementalUpdateContext;
	public var childParam:String;
	public var resolveFn:Void->Dynamic;
	public var referencedParams:Array<String>;
	public var object:Null<h2d.Object>;
	public var gen:Int = 0;
	public inline function new(childContext:IncrementalUpdateContext, childParam:String,
			resolveFn:Void->Dynamic, referencedParams:Array<String>, object:Null<h2d.Object>) {
		this.childContext = childContext;
		this.childParam = childParam;
		this.resolveFn = resolveFn;
		this.referencedParams = referencedParams;
		this.object = object;
	}
}

/** An `apply` tracked by an incremental build: the parent it changes, whether it is on, and the
 *  params its own values use (`alpha: $a`), @finals followed to theirs. */
private typedef ConditionalApplyEntry = {parent:h2d.Object, node:Node, applied:Bool, valueRefs:Array<String>};

@:nullSafety
class IncrementalUpdateContext {
	var builder:MultiAnimBuilder;
	var indexedParams:Map<String, ResolvedIndexParameters>;
	var builderParams:BuilderParameters;
	var conditionalEntries:Array<{object:h2d.Object, node:Node, sentinel:h2d.Object, parent:h2d.Object, layer:Int,
		savedFlowProps:Null<SavedFlowProperties>}> = [];
	// Per-entry state is just the matched-flag. The parent's pre-apply baseline is
	// stored once per parent in `conditionalApplyBaselines` (captured lazily by the
	// first apply entry on that parent, before any inline apply runs). On any
	// apply/unapply the parent is reset to baseline and all currently-matched
	// entries for that parent are replayed in declaration order. This is what
	// lets overlapping applies (two `@(cond) apply { alpha: ... }` on the same
	// parent) compose correctly — per-entry save/restore can't, because the save
	// includes sibling applies' effects. An entry that stays on is replayed when a param its
	// values use changed; nothing else resets the parent (what the game set on it stays).
	var conditionalApplyEntries:Array<ConditionalApplyEntry> = [];
	var conditionalApplyBaselines:haxe.ds.ObjectMap<h2d.Object, {
		filter:Null<h2d.filter.Filter>, alpha:Float,
		scaleX:Float, scaleY:Float, rotation:Float, x:Float, y:Float,
		color:Int, blendMode:h2d.BlendMode,
	}> = new haxe.ds.ObjectMap();
	var trackedExpressions:Array<TrackedExpression> = [];
	// Reverse index: paramName -> trackeds whose paramRefs include it. Populated alongside
	// trackedExpressions in trackExpression(); pruned in cleanupDestroyedSubtree(). applyUpdates
	// walks this map for the keys in changedParams to mark only relevant trackeds, instead of
	// scanning every tracked's paramRefs on every setParameter (UI hover/press hot path).
	var trackedByParam:Map<String, Array<TrackedExpression>> = new Map();
	// Monotonic sequence handed to each tracked's declOrder in trackExpression(). Never
	// reset across the context's life (splices in cleanupDestroyedSubtree must not reorder
	// survivors), so it stably encodes build/declaration order.
	var trackedSeq:Int = 0;
	// Added to the declOrder of an expression that reads a named element (an ext's outputs, a stateanim's extra
	// point): after every other, in their own order, so the element's own updates of the cycle are in.
	static inline final READER_ORDER = 0x40000000;
	// Reusable scratch holding the relevant trackeds collected from the reverse index in an
	// applyUpdates cycle. Sorted by declOrder before firing so a batched multi-param update
	// composes in declaration order rather than grouped-by-param. Resized to 0 per cycle;
	// capacity persists, keeping the sweep zero-alloc in steady state.
	var trackedFireScratch:Array<TrackedExpression> = [];
	var deferredEntries:Array<{
		wrapper:h2d.Object, node:Node, sentinel:h2d.Object, parent:h2d.Object, layer:Int,
		gridCS:GridCoordinateSystem, hexCS:HexCoordinateSystem,
		internalResults:InternalBuilderResults, builderParams:BuilderParameters,
	}> = [];
	var dynamicRefBindings:Array<DynamicRefBinding> = [];
	// Reverse index: paramName -> bindings whose referencedParams include it. Populated alongside
	// dynamicRefBindings in trackDynamicRef(); pruned in cleanupDestroyedSubtree(). Mirrors the
	// trackedByParam optimization for the dynamicRef forwarding pass in applyUpdates.
	var dynamicRefBindingsByParam:Map<String, Array<DynamicRefBinding>> = new Map();
	// Reusable scratch list of bindings whose referencedParams intersect changedParams in this
	// applyUpdates cycle. Filled in pass 1 via the reverse-index walk; consumed by pass 2 to
	// dispatch per unique childContext. Resized to 0 on entry; capacity persists across calls.
	var fwdBindingScratch:Array<DynamicRefBinding> = [];
	// Monotonically incremented at the start of each applyUpdates() body. Tracked entries and
	// dynamicRef bindings carry a `gen` field; setting `entry.gen = applyGen` during the
	// reverse-index walk marks the entry as relevant for this cycle without per-call allocation.
	// Wraps via Int overflow — safe because tests check equality with the freshly-incremented
	// value, not historical generations.
	var applyGen:Int = 0;
	var dynamicNameBindings:Array<DynamicNameBinding> = [];
	var rootNode:Node;
	// Public read (via `(default, null)`) so callers like HotReload.restoreParams
	// can detect a batch is already in progress and avoid an unconditional
	// beginUpdate that would throw `nested_begin_update`. Internal assignments in
	// beginUpdate/endUpdate/cancelUpdate continue to work — `(default, null)`
	// exposes a public getter but does not generate a setter, so direct field
	// writes from within this class are still allowed.
	public var batchMode(default, null):Bool = false;
	var changedParams:Map<String, Bool> = new Map();
	// Flat list of the keys in changedParams, kept in sync with it. applyUpdates() walks this
	// instead of changedParams.keys() so the per-call changed-param sweeps stay zero-alloc on
	// HashLink (each Map.keys() call heap-allocates an iterator). The Map is retained for the
	// O(1) .exists() membership checks (findTransitionSpec, dynamicNameBindings). Resized to 0
	// alongside every changedParams.clear(); capacity persists across calls.
	var changedParamList:Array<String> = [];
	var hasChanges:Bool = false;
	// Params whose last applyUpdates threw. The value stays set, so the no-op gate in setParameter
	// would skip a retry with the same value and leave its content unbuilt without a word; it lets
	// these through until they apply cleanly. Null while none failed, the usual case.
	var failedParams:Null<Map<String, Bool>> = null;
	// True while refreshTrackedExpressionsFor replays a stale structural rebuild: the params it
	// missed changed in an earlier cycle, so isParamDirty answers true for its gate.
	var replayingStale:Bool = false;
	// refreshTrackedExpressionsFor's collected entries (a stack: a replay may refresh again)
	var refreshScratch:Array<TrackedExpression> = [];
	/** The object this context's elements are built under (the programmable's root, a slot's
	 *  container). A tracked expression whose object does not reach it — under a hidden
	 *  conditional — is skipped and replayed when that conditional is shown. Null: only an
	 *  object detached itself counts as hidden. */
	public var rootObject:Null<h2d.Object> = null;
	/** The context of the result this one's is part of (a dynamicRef child's or a parameterized
	 *  slot's enclosing context): told when this one rebuilds on its own. */
	public var parentContext:Null<IncrementalUpdateContext> = null;
	var transitionsDef:Null<Map<String, TransitionType>>;
	public var tweenManager:Null<TweenManager> = null;
	// `restore` snaps the properties this transition was animating back to their captured
	// pre-transition values, then performs the natural endpoint visibility/graph op. Called
	// from cancelActiveTransition / cancelAllTransitions before nulling onComplete, so
	// reverse-direction cancellation doesn't leave a mid-flight interpolated value in place
	// — that value would otherwise be re-captured as the next transition's baseline,
	// permanently shifting the element away from its natural state. Mirrors
	// CodegenTransitionHelper.activeTransitionTweens. `gen` is the tween's generation when the
	// transition started: the TweenManager can cancel it from outside (cancelAll / clear), and
	// then the pooled Tween may already run another animation.
	var activeTransitionTweens:Array<{obj:h2d.Object, tween:Null<Tween>, gen:Int, sequence:Null<TweenSequence>, target:Bool, restore:Null<Void -> Void>}> = [];
	var rebuildListeners:Array<Void -> Void> = [];
	// Params that appear in slots whose incremental updates are intentionally unsupported
	// (interactive id/metadata, stateanim selectors, ...). setParameter on one of these
	// throws — silent no-ops would leave the rendered state inconsistent with the param map.
	// Populated during trackIncrementalExpressions; keyed by param name, values are human-
	// readable reasons like `interactive id` or `stateanim selector "direction"`.
	var untrackedParams:Map<String, Array<String>> = new Map();
	/** Counts how many times applyConditionalChains has built fresh entry/apply lookup maps.
	 *  A pure counter — does not affect behavior. setParameter calls in steady state
	 *  (no structural change) should not increment this. */
	public var conditionalMapRebuildCount:Int = 0;
	/** Counts how many times getRelevantParamRefsForNode computed a fresh param-ref set
	 *  (cache miss). Param refs are deterministic per parsed Node, so steady-state
	 *  setParameter calls on a transition-bearing programmable must reuse the cache and
	 *  leave this counter unchanged. Pure instrumentation. */
	public var paramRefsRebuildCount:Int = 0;
	/** Counts how many times applyUpdates or childRebuilt allocated a defensive snapshot of
	 *  rebuildListeners before dispatch. The snapshot exists to tolerate listeners that add/remove other
	 *  listeners during dispatch — but the common steady-state shape on the UI hover/press
	 *  hot path is exactly one listener (one per UIInteractiveSource from addInteractives,
	 *  one per card from UICardHandHelper), where no defensive copy is needed. Pure
	 *  instrumentation. */
	public var rebuildListenerSnapshotCount:Int = 0;
	/** Counts heap allocations the dynamicRef forwarding loop in applyUpdates() makes per
	 *  call: the outer forwardGroups array, per-context group structs/items arrays, and
	 *  per-binding {param, value} entry structs. Steady-state setParameter calls on a
	 *  parent that forwards into dynamicRef children must reuse pre-allocated scratch and
	 *  leave this counter unchanged — forwarding can fire on every hover/press transition
	 *  via UI helpers, and per-fire allocations add up to per-mouse-move GC churn. Pure
	 *  instrumentation, gated so production builds skip the increments. */
	#if MULTIANIM_ALLOC_TRACK
	public var dynamicRefForwardAllocCount:Int = 0;
	#end
	/** Counts how many times applyUpdates() allocates a Map iterator by iterating
	 *  changedParams.keys(). On HashLink each .keys() call heap-allocates an iterator
	 *  object; the changed-param set should be walked via a flat array so steady-state
	 *  setParameter (UI hover/press/drag hot path) stays zero-alloc here. Pure
	 *  instrumentation, gated so production builds skip the increments. */
	#if MULTIANIM_ALLOC_TRACK
	public var changedParamsKeysIterCount:Int = 0;
	#end
	/** Counts how many tracked expressions applyUpdates() examined (paramRef scan) in this
	 *  call. Should equal the number of trackeds whose paramRefs intersect changedParams,
	 *  not the total trackedExpressions length. Without a reverse index keyed by param name,
	 *  setParameter on a single param (UI hover hot path) scans every tracked, which is
	 *  O(T·R) per call where T = total trackeds, R = avg paramRefs each. Pure instrumentation. */
	public var trackedRelevantScanCount:Int = 0;
	/** Counts how many dynamicRef bindings applyUpdates() examined in this call. Should equal
	 *  the number of bindings whose referencedParams intersect changedParams, not the total
	 *  dynamicRefBindings length. Same shape as trackedRelevantScanCount. Pure instrumentation. */
	public var dynamicRefBindingRelevantScanCount:Int = 0;
	// Reusable scratch for dynamicRef forwarding dispatch in applyUpdates(). Holds unique
	// child contexts of relevant bindings so dispatch can batch sibling params on the
	// same child under a single beginUpdate/endUpdate. Resized to 0 on entry; capacity
	// persists across calls. Keeps the forwarding loop zero-alloc in steady state.
	var fwdCtxScratch:Array<IncrementalUpdateContext> = [];
	// Re-entry guard for applyUpdates(). The pass-2 forwarding loop (lines ~1573) calls
	// `ctx.endUpdate()` on a child context, which fires that child's rebuild listeners.
	// If any such listener calls `setParameter` BACK INTO this parent context, the parent
	// would re-enter its own applyUpdates() and `fwdCtxScratch.resize(0)` would clobber
	// the outer loop's iteration state — silently dropping forwardings to later children.
	// No listener does this today, but it is a plausible cross-programmable wire-up.
	// We THROW on re-entry so the bug surfaces loudly (with a clear message pointing at
	// the culprit) instead of corrupting state. The post-cleanup rebuild-listener
	// dispatch at the bottom of applyUpdates() is by-design re-entry-safe (see comment
	// near "Fire rebuild listeners AFTER state cleanup"), so the flag is unset BEFORE
	// that dispatch — a listener fired there can safely call setParameter and trigger a
	// fresh applyUpdates cycle on this same context.
	var applyingUpdates:Bool = false;
	// Cached uniqueNodeName → entry lookups for applyConditionalChains. Source arrays
	// only mutate during build and structural rebuild (track* / cleanupDestroyedSubtree);
	// those sites null these out so the next applyConditionalChains rebuilds them.
	var cachedEntryMap:Null<haxe.ds.StringMap<{object:h2d.Object, node:Node, sentinel:h2d.Object, parent:h2d.Object, layer:Int,
		savedFlowProps:Null<SavedFlowProperties>}>> = null;
	var cachedApplyMap:Null<haxe.ds.StringMap<ConditionalApplyEntry>> = null;

	public function new(builder:MultiAnimBuilder, indexedParams:Map<String, ResolvedIndexParameters>,
			builderParams:BuilderParameters, rootNode:Node) {
		this.builder = builder;
		// Deep copy indexed params so they persist independently
		this.indexedParams = new Map();
		for (k => v in indexedParams)
			this.indexedParams.set(k, v);
		this.builderParams = builderParams;
		this.rootNode = rootNode;
		this.transitionsDef = rootNode.transitions;
	}

	/** A copy of the parameters as resolved now (the `@final` aliases among them). What
	 *  `BuilderResult.getParameterValues` and hot reload's state snapshot read. */
	public function snapshotParams():Map<String, ResolvedIndexParameters> {
		final copy:Map<String, ResolvedIndexParameters> = new Map();
		for (k => v in indexedParams)
			copy.set(k, v);
		return copy;
	}

	#if MULTIANIM_DEV
	// The params the caller gave at build or set through setParameter — not those forwarded by an
	// enclosing result (a dynamicRef's arguments) nor left at their defaults. What an in-place hot
	// reload keeps; the others take the reloaded file's defaults and arguments.
	var setByCaller:Null<Map<String, Bool>> = null;
	// True while an enclosing context forwards its arguments into this one
	var forwarding:Bool = false;

	public function markSetByCaller(name:String):Void {
		if (setByCaller == null) setByCaller = new Map();
		setByCaller.set(name, true);
	}

	// A dynamicRef child's params its site passes (its arguments). Not the caller's: a reload of its
	// host's file applies the file's arguments. A reload of the child's own file alone (an imported
	// file) keeps them, as its host still passes them.
	var siteArguments:Null<Array<String>> = null;

	/** A dynamicRef child's build inputs are its site's arguments, not the caller's values. */
	public function markSiteArguments(names:Array<String>):Void {
		siteArguments = names;
		final set = setByCaller;
		if (set != null)
			for (n in names)
				set.remove(n);
	}

	/** The current values of the params the caller gave or set (see setByCaller). */
	public function snapshotSetParams():Map<String, ResolvedIndexParameters> {
		final copy:Map<String, ResolvedIndexParameters> = new Map();
		final names = setByCaller;
		if (names != null)
			for (k in names.keys()) {
				final v = indexedParams.get(k);
				if (v != null) copy.set(k, v);
			}
		return copy;
	}

	/** What a rebuild of this result alone is built from: the params the caller set and, for a
	 *  dynamicRef child, the arguments its site passes now. */
	public function snapshotInputParams():Map<String, ResolvedIndexParameters> {
		final copy = snapshotSetParams();
		final args = siteArguments;
		if (args != null)
			for (k in args) {
				final v = indexedParams.get(k);
				if (v != null) copy.set(k, v);
			}
		return copy;
	}

	/** Stand in for `prev`, the context of a dynamicRef child a hot reload rebuilt on its own (its
	 *  file reloaded, its host's not): the host's forwarding reaches this one, its rebuilds reach
	 *  the host, and its site's arguments stay its site's. */
	public function replaceChildContext(prev:IncrementalUpdateContext):Void {
		final host = prev.parentContext;
		if (host == null || parentContext != null) return;
		parentContext = host;
		for (b in host.dynamicRefBindings)
			if (b.childContext == prev)
				b.childContext = this;
		final args = prev.siteArguments;
		if (args != null)
			markSiteArguments(args);
	}

	public function getBuilderParams():BuilderParameters {
		return builderParams;
	}

	#end

	/** Sync surviving @final constants (ExpressionAlias entries) from the live builder state
	 *  into the context's persistent indexedParams. Called after initial build so that
	 *  setParameter-triggered rebuilds can resolve references like `$RGB3` to their @final
	 *  expressions. @finals cleaned up at nested-scope exit (via cleanupFinalVars) are not
	 *  present in `live` and therefore not synced — matching their lexical scope. */
	public function syncFinalsFromBuilder(live:Map<String, ResolvedIndexParameters>):Void {
		for (name => v in live) {
			switch v {
				case ExpressionAlias(_):
					indexedParams.set(name, v);
				default:
			}
		}
	}

	public function trackConditional(object:h2d.Object, node:Node, sentinel:h2d.Object, parent:h2d.Object, layer:Int):Void {
		conditionalEntries.push({object: object, node: node, sentinel: sentinel, parent: parent, layer: layer,
			savedFlowProps: saveFlowProperties(object, parent)});
		cachedEntryMap = null;
	}

	public function trackDeferredConditional(wrapper:h2d.Object, node:Node, sentinel:h2d.Object, parent:h2d.Object, layer:Int,
			gridCS:GridCoordinateSystem, hexCS:HexCoordinateSystem,
			internalResults:InternalBuilderResults, builderParams:BuilderParameters):Void {
		conditionalEntries.push({object: wrapper, node: node, sentinel: sentinel, parent: parent, layer: layer,
			savedFlowProps: saveFlowProperties(wrapper, parent)});
		cachedEntryMap = null;
		deferredEntries.push({
			wrapper: wrapper, node: node, sentinel: sentinel, parent: parent, layer: layer,
			gridCS: gridCS, hexCS: hexCS,
			internalResults: internalResults, builderParams: builderParams,
		});
	}

	/** Save Flow layout properties of an object so they can be restored when re-adding to a Flow parent. */
	@:allow(bh.multianim.FlowSpliceMarker)
	static function saveFlowProperties(object:h2d.Object, parent:h2d.Object):Null<SavedFlowProperties> {
		if (!Std.isOfType(parent, h2d.Flow)) return null;
		final flow:h2d.Flow = cast parent;
		final props = flow.getProperties(object);
		return {
			horizontalAlign: props.horizontalAlign,
			verticalAlign: props.verticalAlign,
			offsetX: props.offsetX, offsetY: props.offsetY,
			isAbsolute: props.isAbsolute,
			minWidth: props.minWidth, minHeight: props.minHeight,
			paddingLeft: props.paddingLeft, paddingTop: props.paddingTop,
			paddingRight: props.paddingRight, paddingBottom: props.paddingBottom,
		};
	}

	/** Restore saved Flow layout properties after re-adding a child to a Flow parent. */
	@:allow(bh.multianim.FlowSpliceMarker)
	static function restoreFlowProperties(object:h2d.Object, parent:h2d.Object, saved:Null<SavedFlowProperties>):Void {
		if (saved == null) return;
		if (!Std.isOfType(parent, h2d.Flow)) return;
		final flow:h2d.Flow = cast parent;
		final props = flow.getProperties(object);
		props.horizontalAlign = saved.horizontalAlign;
		props.verticalAlign = saved.verticalAlign;
		props.offsetX = saved.offsetX;
		props.offsetY = saved.offsetY;
		props.isAbsolute = saved.isAbsolute;
		props.minWidth = saved.minWidth;
		props.minHeight = saved.minHeight;
		props.paddingLeft = saved.paddingLeft;
		props.paddingTop = saved.paddingTop;
		props.paddingRight = saved.paddingRight;
		props.paddingBottom = saved.paddingBottom;
	}

	/** True if `name` is among the params changed in the currently-dispatching applyUpdates cycle.
	 *  Valid to call from inside a trackExpression update fn (changedParams is live until the end
	 *  of applyUpdates). Used by the SWITCH rebuild gate to skip tearing down the active arm when
	 *  the changed param is referenced only in an inactive sibling arm. */
	public inline function isParamDirty(name:String):Bool {
		return replayingStale || changedParams.exists(name);
	}

	/** `replayOnlyWhenStale`: a structural rebuild or restart (see TrackedExpression).
	 *  A ref this context does not own but the build has bound now (the loop variable of an
	 *  enclosing constant-count repeatable, a nested @final) is gone by the time the expression
	 *  runs again — on a param it also uses, or the replay when a hidden ancestor is shown. The
	 *  build-time params are kept as its scope then, the live params laid over them when it runs. */
	/** Each `ext` or stateanim named in this context to the params that decide what is read of it (an ext's settled
	 *  outputs and points, a stateanim's extra points): those of its own values and its place, of the `@()` arms it
	 *  sits in, of the `@switch` or repeat it is built in (MultiAnimBuilder.collectExtFeeds, from the parse alone, so
	 *  an arm not built yet counts); another element's name among them when it stands on that one's point. An
	 *  expression reading it (`$hero.out(…)`, `$hero.point(…)`, `$player.extraPoint(…)`, whose refs name the
	 *  element) is worked out again when one of them changes, after every expression that reads none (the
	 *  element's own among them). */
	public final extFeeds:Map<String, Array<String>> = new Map();
	/** The blocks whose elements' feeds are in `extFeeds` (MultiAnimBuilder.noteNamedFeeds). */
	public final extFeedBlocks:Array<Node> = [];
	/** Each `ext` named in this context to its hosts built now (one an `@()` arm, a `@switch` arm's, one an
	 *  iteration): what such an expression reads when it is worked out again, after the build. */
	public final extHosts:Map<String, Array<ExtHost>> = new Map();
	var hasExtHosts = false;
	// What this context's build registered (its names): an expression worked out again after the build finds a
	// named element through it (`$player.extraPoint(…)` in a position that also uses a param)
	var ownResults:Null<InternalBuilderResults> = null;

	public function addExtHost(name:String, host:ExtHost):Void {
		final hosts = extHosts.get(name);
		if (hosts != null)
			hosts.push(host);
		else
			extHosts.set(name, [host]);
		hasExtHosts = true;
	}

	function expandExtFeeds(refs:Array<String>):Array<String> {
		var out = refs;
		// (`out` grows as it is walked: an element among an element's feeds is followed too)
		var i = 0;
		while (i < out.length) {
			final feeds = extFeeds.get(out[i++]);
			if (feeds == null)
				continue;
			if (out == refs)
				out = refs.copy();
			// a @final among them is followed to its params
			for (f in builder.expandFinalAliases(feeds))
				if (out.indexOf(f) < 0)
					out.push(f);
		}
		return out;
	}

	public function trackExpression(updateFn:Void->Void, paramRefs:Array<String>, ?object:h2d.Object, replayOnlyWhenStale:Bool = false):Void {
		if (ownResults == null)
			ownResults = builder.currentInternalResults;
		// A @final fires on the params it uses, an ext's settled output ($hero.out(…)) on those feeding its inputs
		paramRefs = expandExtFeeds(builder.expandFinalAliases(paramRefs));
		var fn = updateFn;
		final building = builder.indexedParams;
		var needsScope = false;
		for (ref in paramRefs)
			if (!hasParameter(ref) && building.exists(ref)) {
				needsScope = true;
				break;
			}
		// A rebuild builds a whole body, which may use the enclosing repeat's loop variable
		// without naming it in its own refs
		if (!needsScope && replayOnlyWhenStale)
			for (name in building.keys())
				if (!hasParameter(name)) {
					needsScope = true;
					break;
				}
		if (needsScope) {
			final scope = building.copy();
			fn = () -> builder.runInScope(scope, updateFn);
		}
		var reads = false;
		for (ref in paramRefs)
			if (extFeeds.exists(ref) || extHosts.exists(ref)) {
				final inner = fn;
				fn = () -> builder.withExtHosts(this, inner);
				reads = true;
				break;
			}
		final tracked = new TrackedExpression(fn, paramRefs, object);
		tracked.replayOnlyWhenStale = replayOnlyWhenStale;
		tracked.born = trackedSeq++;
		// What reads a named element follows every expression that reads none: the element's own updates
		// (its inputs, its state, its place), wherever it was built (an arm hidden when its reader was)
		tracked.declOrder = reads ? tracked.born + READER_ORDER : tracked.born;
		trackedExpressions.push(tracked);
		for (ref in paramRefs) {
			var arr = trackedByParam.get(ref);
			if (arr == null) {
				arr = [];
				trackedByParam.set(ref, arr);
			}
			arr.push(tracked);
		}
	}

	public function trackDynamicRef(childContext:IncrementalUpdateContext, childParam:String, resolveFn:Void->Dynamic, referencedParams:Array<String>, ?object:h2d.Object):Void {
		// A forwarded @final follows the params it uses
		referencedParams = builder.expandFinalAliases(referencedParams);
		final binding = new DynamicRefBinding(childContext, childParam, resolveFn, referencedParams, object);
		dynamicRefBindings.push(binding);
		for (ref in referencedParams) {
			var arr = dynamicRefBindingsByParam.get(ref);
			if (arr == null) {
				arr = [];
				dynamicRefBindingsByParam.set(ref, arr);
			}
			arr.push(binding);
		}
	}

	public function trackDynamicName(binding:DynamicNameBinding):Void {
		dynamicNameBindings.push(binding);
	}

	/** Register a listener to be invoked once after each applyUpdates() cycle in which any structural
	 *  rebuild fired (i.e. parameter changes processed). Use this to resync external state — for
	 *  example, screen-side UIInteractiveWrapper maps that need to track new arms appearing after a
	 *  @switch flip. The listener fires AFTER all conditional/tracked updates and dynamic ref
	 *  propagation, so the BuilderResult collections are coherent when it runs. */
	public function addRebuildListener(fn:Void -> Void):Void {
		rebuildListeners.push(fn);
	}

	/** Remove a previously-added rebuild listener. No-op if not present. */
	public function removeRebuildListener(fn:Void -> Void):Void {
		rebuildListeners.remove(fn);
	}

	#if MULTIANIM_DEV
	/** Hot reload: the result now uses `target`, so the listeners registered on it follow. */
	public function moveRebuildListenersTo(target:IncrementalUpdateContext):Void {
		for (fn in rebuildListeners)
			if (!target.rebuildListeners.contains(fn))
				target.rebuildListeners.push(fn);
		rebuildListeners.resize(0);
	}

	/** Hot reload: run every listener once after the result's internals were replaced. */
	public function fireRebuildListeners():Void {
		for (fn in rebuildListeners.copy())
			fn();
	}
	#end

	/** A parameterized slot under `container` keeps what its own `@()`/`@else` hides out of the scene
	 *  graph (detached: no parent), yet registered in `ir` with the rest of the slot. Those roots, and
	 *  the ones slots under them keep: a cleanup of `container` reaches what is in them too, which no
	 *  parent walk does. Null when there are none (nothing allocated). */
	public static function slotHiddenRootsUnder(ir:InternalBuilderResults, container:h2d.Object, keepContainer:Bool):Null<Array<h2d.Object>> {
		var roots:Null<Array<h2d.Object>> = null;
		var seen:Null<Array<SlotHandle>> = null;
		var more = true;
		while (more) {
			more = false;
			for (entry in ir.slots) {
				final handle = entry.handle;
				final ctx = handle.incrementalContext;
				if (ctx == null || (seen != null && seen.indexOf(handle) >= 0)) continue;
				if (!underOrHiddenIn(handle.container, container, keepContainer, roots)) continue;
				if (seen == null) seen = [];
				seen.push(handle);
				for (e in ctx.conditionalEntries)
					if (e.object.parent == null) {
						if (roots == null) roots = [];
						if (roots.indexOf(e.object) < 0) {
							roots.push(e.object);
							more = true; // a slot under it is reached on the next pass
						}
					}
			}
		}
		return roots;
	}

	/** `obj` is under `container` (or is it, unless `keepContainer`), or in a tree out of the scene
	 *  graph whose top is one of `hiddenRoots` (slotHiddenRootsUnder). */
	public static function underOrHiddenIn(obj:Null<h2d.Object>, container:h2d.Object, keepContainer:Bool,
			hiddenRoots:Null<Array<h2d.Object>>):Bool {
		if (obj == null) return false;
		if (obj == container) return !keepContainer;
		var top:h2d.Object = obj;
		while (true) {
			final p = top.parent;
			if (p == null) break;
			if (p == container) return true;
			top = p;
		}
		return hiddenRoots != null && hiddenRoots.indexOf(top) >= 0;
	}

	/** Reap the bookkeeping for dynamicRef children under `container` that are about to be
	 *  discarded: cancel their in-flight transition tweens (they'd keep ticking against
	 *  orphaned objects), release their DEV reload handles (the reload sentinel's onRemove
	 *  only fires for scene-ALLOCATED objects, so a discard while detached would leak the
	 *  handle permanently), and prune this context's forwarding bindings into them.
	 *  Factored out of cleanupDestroyedSubtree so discard paths that must keep the
	 *  conditional/deferred bookkeeping intact (deferred-arm re-materialization) can reap
	 *  just the child-ref state. Must run BEFORE removeRegistrationsUnder — it walks
	 *  ir.dynamicRefs, which that helper splices. */
	public function pruneDiscardedDynamicRefChildren(ir:InternalBuilderResults, container:h2d.Object):Void {
		// Each per-key array may hold multiple writers (unnamed sites colliding on the same key);
		// walk every writer so a multi-writer arm cleanup drops all dependent dynamicRefBindings.
		// One a slot under the container hides goes with it too.
		final hiddenRoots = slotHiddenRootsUnder(ir, container, false);
		final removedChildContexts:Array<IncrementalUpdateContext> = [];
		for (_ => arr in ir.dynamicRefs) {
			for (result in arr) {
				final obj = result.object;
				final isUnder = underOrHiddenIn(obj, container, false, hiddenRoots);
				if (!isUnder) continue;
				if (result.incrementalContext != null) {
					removedChildContexts.push(result.incrementalContext);
					result.incrementalContext.cancelAllTransitions();
				}
				#if MULTIANIM_DEV
				if (result.reloadHandle != null) {
					result.reloadHandle.registry.unregister(result.reloadHandle);
					result.reloadHandle = null;
				}
				#end
			}
		}

		// Drop dynamicRefBindings whose childContext was just orphaned. Mirror the removal
		// into dynamicRefBindingsByParam so the reverse-index walk in applyUpdates doesn't
		// forward into a dead context.
		if (removedChildContexts.length > 0) {
			var i = 0;
			while (i < dynamicRefBindings.length) {
				final binding = dynamicRefBindings[i];
				if (removedChildContexts.indexOf(binding.childContext) >= 0) {
					dynamicRefBindings.splice(i, 1);
					for (ref in binding.referencedParams) {
						final arr = dynamicRefBindingsByParam.get(ref);
						if (arr != null) arr.remove(binding);
					}
				} else i++;
			}
		}
	}

	/** Drop all per-element bookkeeping for entries whose underlying h2d.Object is `container` itself
	 *  or a descendant of it. Called by SWITCH/REPEAT rebuild closures BEFORE container.removeChildren()
	 *  so parent links are still intact for the descendant walk.
	 *
	 *  Cleans:
	 *  - InternalBuilderResults (interactives/slots/dynamicRefs/names/htmlTextsWithLinks) via removeRegistrationsUnder
	 *  - dynamicRefBindings whose child context belongs to a removed dynamicRef (avoids forwarding to dead context)
	 *  - dynamicNameBindings whose container is under the destroyed subtree
	 *  - trackedExpressions whose object is a STRICT descendant of container (does not remove the rebuild
	 *    closure's own entry, which has object == container)
	 *  - conditionalEntries / conditionalApplyEntries / deferredEntries whose objects are under container
	 *  - activeTransitionTweens on objects under container (cancelled to avoid completion callbacks on dead objs)
	 *
	 *  `keepContainer`: `container` stays (a @switch or repeat rebuilding its children into it), so
	 *  what is registered on it itself — its own conditional, apply, name, transition — is kept and
	 *  only its descendants' bookkeeping goes. */
	public function cleanupDestroyedSubtree(ir:InternalBuilderResults, container:h2d.Object, keepContainer:Bool = false):Void {
		// 0. An ext under the subtree is gone for good: its element is disposed (one in a hidden arm
		//    under it in step 6), and no expression reads it again
		Extensions.disposeUnder(container);

		// 1. Reap discarded dynamicRef children (transition tweens, DEV reload handles,
		//    forwarding bindings) — must precede the IR cleanup below.
		pruneDiscardedDynamicRefChildren(ir, container);

		// 2. Clean IR collections via the existing helper.
		MultiAnimBuilder.removeRegistrationsUnder(ir, container, keepContainer);

		// 4. Drop dynamicNameBindings whose container is under the destroyed subtree.
		var ni = 0;
		while (ni < dynamicNameBindings.length) {
			final dnbContainer = dynamicNameBindings[ni].container;
			final isUnder = (dnbContainer == container && !keepContainer) || isDescendantOf(dnbContainer, container);
			if (isUnder) dynamicNameBindings.splice(ni, 1);
			else ni++;
		}

		// 5. Drop trackedExpressions whose object is a STRICT descendant of container.
		//    The rebuild closure's own entry has object == container — keep it. Mirror the
		//    removal into trackedByParam so the reverse-index walk in applyUpdates doesn't
		//    fire stale updateFns whose closures captured destroyed objects.
		var ti = 0;
		while (ti < trackedExpressions.length) {
			final tracked = trackedExpressions[ti];
			final obj = tracked.object;
			if (obj != null && obj != container && isDescendantOf(obj, container)) {
				trackedExpressions.splice(ti, 1);
				for (ref in tracked.paramRefs) {
					final arr = trackedByParam.get(ref);
					if (arr != null) arr.remove(tracked);
				}
			} else ti++;
		}

		// 6. Drop conditionalEntries whose object is under container. An entry hidden by
		//    setPresenceWithTransition has object.parent == null (sentinel is still anchored
		//    under entry.parent); initially-unmatched conditionals enter the deferred path
		//    in build() detached the same way. Walk the sentinel as a second probe so those
		//    entries are still reclaimed when their enclosing subtree is destroyed.
		var ci = 0;
		var entriesChanged = false;
		while (ci < conditionalEntries.length) {
			final entry = conditionalEntries[ci];
			final obj = entry.object;
			final sentinel = entry.sentinel;
			final isUnder = if (keepContainer) obj != container && sentinel != container
				&& (isDescendantOf(obj, container) || isDescendantOf(sentinel, container));
			else obj == container || isDescendantOf(obj, container)
				|| sentinel == container || isDescendantOf(sentinel, container);
			if (isUnder) {
				// a hidden arm is out of the scene graph: the walk in step 0 did not reach its exts
				if (obj.parent == null) Extensions.disposeUnder(obj);
				conditionalEntries.splice(ci, 1);
				entriesChanged = true;
			}
			else ci++;
		}
		if (entriesChanged) cachedEntryMap = null;
		if (hasExtHosts)
			for (hosts in extHosts) {
				var hi = hosts.length;
				while (hi-- > 0)
					if (hosts[hi].disposed) hosts.remove(hosts[hi]);
			}

		// 7. Drop conditionalApplyEntries whose parent is under container, and drop
		//    the matching baseline entries (parent object is gone, map key dangles).
		//    Apply parents have no anchored sentinel; drop the live-parent short-circuit so
		//    a detached parent that originally lived under container is still reclaimed via
		//    parent == container or its surviving ancestor chain.
		var ai = 0;
		var applyChanged = false;
		while (ai < conditionalApplyEntries.length) {
			final parent = conditionalApplyEntries[ai].parent;
			final isUnder = (parent == container && !keepContainer) || isDescendantOf(parent, container);
			if (isUnder) { conditionalApplyEntries.splice(ai, 1); applyChanged = true; }
			else ai++;
		}
		if (applyChanged) cachedApplyMap = null;
		final baselineParents:Array<h2d.Object> = [];
		for (parent in conditionalApplyBaselines.keys()) baselineParents.push(parent);
		for (parent in baselineParents) {
			final isUnder = (parent == container && !keepContainer) || isDescendantOf(parent, container);
			if (isUnder) conditionalApplyBaselines.remove(parent);
		}

		// 8. Drop deferredEntries whose wrapper is under container. Same detached-wrapper
		//    concern as step 6: probe the anchored sentinel in addition to the wrapper.
		var di = 0;
		while (di < deferredEntries.length) {
			final entry = deferredEntries[di];
			final wrapper = entry.wrapper;
			final sentinel = entry.sentinel;
			final isUnder = if (keepContainer) wrapper != container && sentinel != container
				&& (isDescendantOf(wrapper, container) || isDescendantOf(sentinel, container));
			else wrapper == container || isDescendantOf(wrapper, container)
				|| sentinel == container || isDescendantOf(sentinel, container);
			if (isUnder) deferredEntries.splice(di, 1);
			else di++;
		}

		// 9. Cancel + drop active transition tweens on objects under container. A fade-out
		//    completion detaches obj before this point is reachable, so drop the live-parent
		//    short-circuit to catch tweens whose target has already finished detaching.
		var twi = 0;
		while (twi < activeTransitionTweens.length) {
			final obj = activeTransitionTweens[twi].obj;
			final isUnder = (obj == container && !keepContainer) || isDescendantOf(obj, container);
			if (isUnder) {
				final entry = activeTransitionTweens[twi];
				final t = entry.tween;
				if (t != null && t.generation == entry.gen) {
					t.onComplete = null;
					t.cancel();
				}
				if (entry.sequence != null) {
					entry.sequence.onComplete = null;
					entry.sequence.cancel();
				}
				activeTransitionTweens.splice(twi, 1);
			} else twi++;
		}
	}

	#if MULTIANIM_DEV
	/** Dev-only inspection: number of tracked expression closures currently registered. */
	public function getTrackedExpressionsCount():Int return trackedExpressions.length;

	/** Dev-only inspection: number of conditional entries currently registered. */
	public function getConditionalEntriesCount():Int return conditionalEntries.length;

	/** Dev-only inspection: number of conditional apply entries currently registered. */
	public function getConditionalApplyEntriesCount():Int return conditionalApplyEntries.length;

	/** Dev-only inspection: number of dynamic ref param-forwarding bindings. */
	public function getDynamicRefBindingsCount():Int return dynamicRefBindings.length;

	/** Dev-only inspection: number of dynamic name (template-name) bindings. */
	public function getDynamicNameBindingsCount():Int return dynamicNameBindings.length;
	#end

	public function trackConditionalApply(parent:h2d.Object, node:Node, applied:Bool):Void {
		conditionalApplyEntries.push({parent: parent, node: node, applied: applied, valueRefs: applyValueRefs(node)});
		cachedApplyMap = null;
	}

	/** The params an apply's own values use (`alpha: $a`, `pos: $x, 0`), @finals followed to theirs. */
	function applyValueRefs(node:Node):Array<String> {
		final refs:Array<String> = [];
		final pos = node.pos; if (pos != null) MultiAnimBuilder.collectCoordinateParamRefs(pos, refs);
		final scale = node.scale; if (scale != null) MultiAnimBuilder.collectParamRefs(scale, refs);
		final scaleY = node.scaleY; if (scaleY != null) MultiAnimBuilder.collectParamRefs(scaleY, refs);
		final rotation = node.rotation; if (rotation != null) MultiAnimBuilder.collectParamRefs(rotation, refs);
		final alpha = node.alpha; if (alpha != null) MultiAnimBuilder.collectParamRefs(alpha, refs);
		final tint = node.tint; if (tint != null) MultiAnimBuilder.collectParamRefs(tint, refs);
		final filter = node.filter; if (filter != null) MultiAnimBuilder.collectFilterParamRefs(filter, refs);
		return refs.length == 0 ? refs : builder.expandFinalAliases(refs);
	}

	/** True when a param `entry`'s values use changed in the update being applied. */
	function applyValuesDirty(entry:ConditionalApplyEntry):Bool {
		for (r in entry.valueRefs)
			if (isParamDirty(r)) return true;
		return false;
	}

	/** Capture a parent's pre-apply baseline. Must be called before the first inline
	 *  conditional apply touches the parent; subsequent calls on the same parent are
	 *  no-ops so the baseline keeps the state as it was before ANY apply. */
	public function captureApplyBaseline(parent:h2d.Object):Void {
		if (conditionalApplyBaselines.exists(parent)) return;
		final color = if (Std.isOfType(parent, h2d.Drawable)) {
			final d:h2d.Drawable = cast parent;
			d.color.toColor();
		} else 0xFFFFFFFF;
		conditionalApplyBaselines.set(parent, {
			filter: parent.filter, alpha: parent.alpha,
			scaleX: parent.scaleX, scaleY: parent.scaleY, rotation: parent.rotation,
			x: parent.x, y: parent.y,
			color: color, blendMode: parent.blendMode,
		});
	}

	/** The parent's own tracked expression just wrote `node`'s properties (its position when
	 *  `position`, else its scale/rotation/alpha/tint/filter). Those values are the parent's own
	 *  from now on: they replace the baseline its applies reset to, and the matched applies go back
	 *  on top. Without it an apply turned off restored the build-time value over a `$param` one,
	 *  and the expression wrote over an apply that is on. No-op for a parent with no apply. */
	public function ownPropsWritten(parent:h2d.Object, node:Node, position:Bool):Void {
		final baseline = conditionalApplyBaselines.get(parent);
		if (baseline == null) return;
		if (position) {
			baseline.x = parent.x;
			baseline.y = parent.y;
		} else {
			if (node.alpha != null) baseline.alpha = parent.alpha;
			if (node.scale != null) {
				baseline.scaleX = parent.scaleX;
				baseline.scaleY = parent.scaleY;
			}
			if (node.rotation != null) baseline.rotation = parent.rotation;
			if (node.filter != null) baseline.filter = parent.filter;
			if (node.tint != null && Std.isOfType(parent, h2d.Drawable)) {
				final d:h2d.Drawable = cast parent;
				baseline.color = d.color.toColor();
			}
		}
		reconcileApplyParent(parent);
	}

	/** Reset a parent to its captured baseline and replay every currently-matched
	 *  apply entry for that parent in declaration (push) order. Safe to call
	 *  whenever an entry's match state flips; composes overlapping applies correctly.
	 *
	 *  Property-scoped: only restores baseline values for properties that AT LEAST
	 *  ONE apply entry on this parent actually mutates. This preserves external
	 *  mutations to untouched properties (e.g. a grid widget positioning a cell
	 *  via parent.x/parent.y must not be clobbered when an `@(status=>hover) apply
	 *  { filter: ... }` activates — the baseline.x captured at build time is stale
	 *  the moment external code moves the parent). Matches the property-scoped
	 *  approach used by transitions in commit 8762218. */
	function reconcileApplyParent(parent:h2d.Object):Void {
		final baseline = conditionalApplyBaselines.get(parent);
		if (baseline == null) return;
		// Pass 1: determine which properties any apply entry on this parent touches.
		// `node.pos` is a Coordinates enum (never null) — default for "no explicit
		// pos" is ZERO. We treat ZERO as "does not touch position".
		var anyTouchesFilter = false;
		var anyTouchesAlpha = false;
		var anyTouchesScale = false;
		var anyTouchesRotation = false;
		var anyTouchesPos = false;
		var anyTouchesTint = false;
		var anyTouchesBlendMode = false;
		for (entry in conditionalApplyEntries) {
			if (entry.parent != parent) continue;
			final node = entry.node;
			if (node.filter != null) anyTouchesFilter = true;
			if (node.alpha != null) anyTouchesAlpha = true;
			if (node.scale != null) anyTouchesScale = true;
			if (node.rotation != null) anyTouchesRotation = true;
			if (node.tint != null) anyTouchesTint = true;
			if (node.blendMode != null) anyTouchesBlendMode = true;
			switch (node.pos) {
				case null | ZERO:
				default: anyTouchesPos = true;
			}
		}
		// Pass 2: reset ONLY those properties to baseline.
		if (anyTouchesFilter) parent.filter = cast baseline.filter;
		if (anyTouchesAlpha) parent.alpha = baseline.alpha;
		if (anyTouchesScale) { parent.scaleX = baseline.scaleX; parent.scaleY = baseline.scaleY; }
		if (anyTouchesRotation) parent.rotation = baseline.rotation;
		if (anyTouchesPos) { parent.x = baseline.x; parent.y = baseline.y; }
		if (anyTouchesBlendMode) parent.blendMode = baseline.blendMode;
		// tint lives on h2d.Drawable.color — restore only when the parent is a
		// Drawable (matches applyExtendedFormProperties' guard and codegen's
		// _applyOrigTint revert). Pass 3 re-applies it for still-matched entries.
		if (anyTouchesTint && Std.isOfType(parent, h2d.Drawable)) {
			final d:h2d.Drawable = cast parent;
			d.color.setColor(baseline.color);
		}
		// Pass 3: replay each currently-matched apply entry in declaration order.
		for (entry in conditionalApplyEntries) {
			if (entry.parent != parent) continue;
			if (!entry.applied) continue;
			final node = entry.node;
			final hasPos = switch (node.pos) { case null | ZERO: false; default: true; };
			if (hasPos) {
				final pos = builder.calculatePosition(node.pos,
					MultiAnimParser.getGridCoordinateSystem(node),
					MultiAnimParser.getHexCoordinateSystem(node));
				builder.addPosition(parent, pos.x, pos.y);
			}
			builder.applyExtendedFormProperties(parent, node);
		}
	}

	/** Add a conditional element back into the scene graph, positioned right after its sentinel. */
	function addToGraph(entry:{object:h2d.Object, sentinel:h2d.Object, parent:h2d.Object, layer:Int,
			?savedFlowProps:Null<SavedFlowProperties>}):Void {
		if (entry.object.parent != null) return; // already in graph
		final sentinel = entry.sentinel;
		final parent = entry.parent;
		if (Std.isOfType(parent, h2d.Layers) && entry.layer != -1) {
			final layersParent:h2d.Layers = cast parent;
			// Layers.add index is relative to layer start
			final sentinelIndex = layersParent.getChildIndexInLayer(sentinel);
			layersParent.add(entry.object, entry.layer, sentinelIndex + 1);
		} else {
			final sentinelIndex = parent.getChildIndex(sentinel);
			parent.addChildAt(entry.object, sentinelIndex + 1);
		}
		restoreFlowProperties(entry.object, parent, entry.savedFlowProps);
		// A spliced repeat's items (and its end) follow the marker again, in their order
		final splice:Null<FlowSpliceMarker> = Std.downcast(entry.object, FlowSpliceMarker);
		if (splice != null) splice.release();
		// Re-fire tracked expressions to restore content lost on removeChild.
		// h2d.Graphics clears draw commands in onRemove(), so content must be re-drawn.
		refreshTrackedExpressionsFor(entry.object);
		if (splice != null)
			for (item in splice.items())
				refreshTrackedExpressionsFor(item);
	}

	/** Remove a conditional element from the scene graph. Its sentinel stays. */
	function removeFromGraph(entry:{object:h2d.Object}):Void {
		if (entry.object.parent == null) return; // already removed
		final splice:Null<FlowSpliceMarker> = Std.downcast(entry.object, FlowSpliceMarker);
		if (splice != null) splice.hold();
		entry.object.parent.removeChild(entry.object);
	}

	/** Check if a conditional element is currently in the scene graph. */
	static inline function isInGraph(obj:h2d.Object):Bool {
		return obj.parent != null;
	}

	/** True when `obj` is out of this context's tree: detached itself, or under a detached
	 *  conditional (its parent chain ends before reaching rootObject), or fading out (it or an
	 *  ancestor in a hide transition: still drawn, but its expressions were built for the values
	 *  that showed it — `100 / $max` with max now 0). Skipped ones are replayed on the next show. */
	function isDetached(obj:h2d.Object):Bool {
		final root = rootObject;
		final checkHiding = activeTransitionTweens.length > 0;
		if (root == null || obj == root)
			return (obj.parent == null && obj != root) || (checkHiding && isHiding(obj));
		var p = obj;
		while (p != root) {
			final parent = p.parent;
			if (parent == null) return true;
			if (checkHiding && isHiding(p)) return true;
			p = parent;
		}
		return false;
	}

	/** True when `obj` has a hide transition in flight. */
	function isHiding(obj:h2d.Object):Bool {
		for (entry in activeTransitionTweens)
			if (entry.obj == obj && !entry.target) return true;
		return false;
	}

	/** Re-fire tracked expressions for elements within a subtree that was just re-added.
	    h2d.Graphics clears draw commands in onRemove(), so content must be re-drawn on re-add.
	    A structural rebuild runs only when it went stale while detached: run again for nothing it
	    would throw away what it holds (slot content, the values set on its dynamicRefs). Its own
	    dirty-param gate (a @switch arm's) lets the stale replay through (replayingStale). */
	function refreshTrackedExpressionsFor(target:h2d.Object):Void {
		// Inside applyUpdates the sweep after applyConditionalChains uses generation applyGen + 1:
		// an expression replayed here already ran with this cycle's values, so the sweep skips it.
		final sweepGen = applyGen + 1;
		final replayed = refreshScratch.length;
		for (tracked in trackedExpressions) {
			final obj = tracked.object;
			if (obj == null) continue;
			if (obj != target && !isDescendantOf(obj, target)) continue;
			if (tracked.replayOnlyWhenStale && !tracked.stale) continue;
			refreshScratch.push(tracked);
		}
		// Collected first, run after: a rebuild replayed below changes trackedExpressions. The
		// scratch is used as a stack (a replay may show another conditional and refresh it).
		final end = refreshScratch.length;
		try {
			for (i in replayed...end) {
				final tracked = refreshScratch[i];
				if (applyingUpdates) tracked.gen = sweepGen;
				if (tracked.replayOnlyWhenStale) {
					tracked.stale = false;
					replayingStale = true;
					try tracked.updateFn() catch (e:Dynamic) {
						replayingStale = false;
						throw e;
					}
					replayingStale = false;
				} else
					tracked.updateFn();
			}
		} catch (e:Dynamic) {
			refreshScratch.resize(replayed);
			throw e;
		}
		refreshScratch.resize(replayed);
	}

	static function isDescendantOf(obj:h2d.Object, ancestor:h2d.Object):Bool {
		var p = obj.parent;
		while (p != null) {
			if (p == ancestor) return true;
			p = p.parent;
		}
		return false;
	}

	function applyConditionalApplyEntry(entry:ConditionalApplyEntry):Void {
		if (entry.applied) {
			// Still on: its values go on again when a param they use changed
			if (applyValuesDirty(entry)) reconcileApplyParent(entry.parent);
			return;
		}
		entry.applied = true;
		reconcileApplyParent(entry.parent);
	}

	function unapplyConditionalApplyEntry(entry:ConditionalApplyEntry):Void {
		if (!entry.applied) return;
		entry.applied = false;
		reconcileApplyParent(entry.parent);
	}

	public function markParamUntracked(paramName:String, reason:String):Void {
		// A @final in an untracked slot freezes the params it uses
		for (name in builder.expandFinalAliases([paramName])) {
			var existing = untrackedParams.get(name);
			if (existing == null) {
				existing = [];
				untrackedParams.set(name, existing);
			}
			if (existing.indexOf(reason) < 0) existing.push(reason);
		}
	}

	/** Whether setting `paramName` is refused (markParamUntracked). */
	public function isParamUntracked(paramName:String):Bool {
		return untrackedParams.exists(paramName);
	}

	/** A rejected value (untracked_param, unknown_param, invalid_param_value) throws before
	 *  anything is stored. Inside a batch the batch stays open, as in codegen: the values set
	 *  before and after the throw are applied by the caller's endUpdate. */
	@:nullSafety(Off)
	public function setParameter(name:String, value:Dynamic):Void {
		final untrackedReasons = untrackedParams.get(name);
		if (untrackedReasons != null) {
			throw BuilderError.of('setParameter("$name", ...) rejected: this param is referenced in incremental-unsupported slot(s) [' + untrackedReasons.join(", ") + ']. Changing it would leave the rendered state inconsistent. Either rebuild the programmable or avoid runtime mutation of this param.',
				"untracked_param");
		}
		// Look up the parameter type definition for type-aware conversion (flags need special handling).
		// Unknown param names throw, symmetric with the initial-build path (updateIndexedParamsFromDynamicMap)
		// and the codegen typed-setter dispatcher. Silent no-op masks user errors — UI widgets and
		// helpers that drive setParameter("status"|"disabled", ...) must declare the corresponding
		// params on the underlying programmable.
		final paramDef = getParamDefinition(name);
		if (paramDef == null) {
			final available = getAvailableParamNames();
			throw BuilderError.of('setParameter("$name", ...) rejected: unknown parameter. Available: ' + available.join(", "),
				"unknown_param");
		}
		final paramType = paramDef.type;
		// Resolve the value shape first, THEN commit. If no branch matches we throw
		// instead of silently flagging `changedParams` — the old code fell through and
		// re-fired dependent listeners against a stale indexedParams entry.
		var converted:Null<ResolvedIndexParameters> = null;
		// Pass-through shapes: caller supplied the final enum, or a live Tile.
		if (Std.isOfType(value, ResolvedIndexParameters)) {
			converted = value;
		}
		#if !macro
		else if (Std.isOfType(value, h2d.Tile)) {
			converted = TileSourceValue(TSTile(value));
		}
		#end
		else {
			// Fast path: Haxe runtime type already matches the shape paramType expects
			// → produce the final enum directly (no string alloc). Slow path routes
			// through `dynamicValueToIndex` which stringifies + re-parses — needed for
			// String→Bool/Int/Float/Color/Enum, Float→Int, Bool→non-bool, CSS/named
			// colors, and Array→PPTArray. Routing matching-shape inputs through the
			// slow path would allocate a string per call (Std.string on Int/Float/Bool),
			// regressing hot paths like `setParameter("hp", 80)`.
			// Int-before-Float is load-bearing: Std.isOfType(42, Float) is true in Haxe.
			converted = switch (paramType) {
				// A range within its bounds, a uint not below 0 (DEC-4, ParamValues), as the build
				case PPTRange(from, to) if (Std.isOfType(value, Int)):
					Value(ParamValues.checkRange(name, (value : Int), from, to));
				case PPTUnsignedInt if (Std.isOfType(value, Int)):
					Value(ParamValues.checkUnsigned(name, (value : Int)));
				case PPTInt | PPTHexDirection | PPTGridDirection | PPTColor
					if (Std.isOfType(value, Int)):
					// PPTColor Int inputs stored verbatim (strict-D: top byte = alpha).
					// Use `0xFFRRGGBB` for opaque, `0x00RRGGBB`/`0` for transparent.
					Value((value : Int));
				case PPTFloat if (Std.isOfType(value, Float)):
					// but NaN and the infinities, which are no number (DEC-4, ParamValues)
					ValueF(ParamValues.toFloat(name, value));
				case PPTBool if (Std.isOfType(value, Bool)):
					Value(cast(value, Bool) ? 1 : 0);
				case PPTString if (Std.isOfType(value, String)):
					StringValue(cast value);
				case PPTEnum(values) if (Std.isOfType(value, String)):
					// An enum takes one of its values, by name (as the build does): another name is
					// refused, nothing changed. Widgets give a design only the status values it
					// declares (UIStatusTools.setStatus)
					{
						final s:String = cast value;
						final idx = values.indexOf(s);
						if (idx < 0)
							throw BuilderError.of('setParameter("$name", "$s") rejected: the enum has no value "$s" (' + values.join(", ") + ')',
								"invalid_param_value");
						Index(idx, s);
					};
				case PPTEnum(values) if (Std.isOfType(value, Int)):
					// ... or by its index, checked
					{
						final i:Int = cast value;
						if (i < 0 || i >= values.length)
							throw BuilderError.of('setParameter("$name", $i) rejected: the enum has ' + values.length + ' values (' + values.join(", ") + ')',
								"invalid_param_value");
						Index(i, values[i]);
					};
				default: null;
			};
			if (converted == null) {
				// Slow path: type-aware coercion. Throws if value can't match paramType
				// (e.g. `setParameter("hp", "not-a-number")` on a uint param).
				try {
					converted = MultiAnimParser.dynamicValueToIndex(name, paramType, value, s -> throw s);
				} catch (e:String) {
					throw BuilderError.of('setParameter("$name", ...) rejected: $e',
						"invalid_param_value");
				}
			}
		}
		if (converted == null) {
			// Unreachable under normal flow — fast path falls through to slow path,
			// which always returns or throws. Defensive net for future edits.
			final typeDesc = value == null ? "null" : Type.getClassName(Type.getClass(value));
			if (typeDesc == null) {
				throw BuilderError.of('setParameter("$name", ...) rejected: value type not convertible to a parameter shape (got ' + Std.string(value) + '). Accepted: Int, Float, String, Bool, ResolvedIndexParameters, h2d.Tile.',
					"invalid_param_value");
			}
			throw BuilderError.of('setParameter("$name", ...) rejected: value type not convertible to a parameter shape (got $typeDesc). Accepted: Int, Float, String, Bool, ResolvedIndexParameters, h2d.Tile.',
				"invalid_param_value");
		}
		// No-op gate: if the new value equals the cached one, skip applyUpdates entirely.
		// Mirrors the codegen setter's short-circuit (ProgrammableCodeGen typed setter).
		// Without this, naive callers that re-assert the same value on every tick (UI helpers,
		// state machines that don't track their own state) thrash applyConditionalChains,
		// trackedExpressions, dynamicRef forwarding, and rebuild listeners. Type.enumEq is
		// cheap (no allocation) and works across all ResolvedIndexParameters variants.
		#if MULTIANIM_DEV
		if (!forwarding) markSetByCaller(name);
		#end
		final existing = indexedParams.get(name);
		if (existing != null && Type.enumEq(existing, converted) && (failedParams == null || !failedParams.exists(name))) {
			// In batch mode, we still skip — endUpdate guards on hasChanges, so a no-op
			// inside a batch correctly remains a no-op for that name without disturbing
			// other params already flagged in the batch.
			return;
		}
		indexedParams.set(name, converted);
		// Guard the push so a param re-set within a batch (begin/set A/set A/end) appears
		// once in changedParamList, matching the Map's dedup. The .exists() check is alloc-free.
		if (!changedParams.exists(name))
			changedParamList.push(name);
		changedParams.set(name, true);
		hasChanges = true;
		if (!batchMode)
			applyUpdates();
	}

	public function beginUpdate():Void {
		if (batchMode) throw BuilderError.of("beginUpdate: already in batch; nesting is not supported", "nested_begin_update");
		batchMode = true;
		changedParams.clear();
		changedParamList.resize(0);
		hasChanges = false;
	}

	public function endUpdate():Void {
		if (!batchMode) throw BuilderError.of("endUpdate: no matching beginUpdate", "unbalanced_end_update");
		batchMode = false;
		if (hasChanges)
			applyUpdates();
		changedParams.clear();
		changedParamList.resize(0);
		hasChanges = false;
	}

	/** Discard a batch in progress without firing applyUpdates. Used by callers (forwarding
	 *  loop in applyUpdates) that opened a batch on this context and must abandon it on a
	 *  mid-batch throw — leaving the partial state pending would re-evaluate conditional
	 *  chains and downstream forwardings against half-applied values, while leaking
	 *  batchMode=true would wedge the next beginUpdate() with nested_begin_update. The
	 *  committed indexedParams entries from the failed batch stay put; those an applyUpdates
	 *  threw on are in failedParams, so setting them again, to the same value too, applies
	 *  them again. A rejected setParameter inside a batch does not call it: the batch stays
	 *  open for the caller's endUpdate. */
	public function cancelUpdate():Void {
		if (!batchMode) return;
		batchMode = false;
		changedParams.clear();
		changedParamList.resize(0);
		hasChanges = false;
	}

	public function hasParameter(name:String):Bool {
		return getParamDefinition(name) != null;
	}

	/** `name` is declared, and when it is an enum `value` is one of its values (by name or index), as
	 *  setParameter takes; another kind's value is setParameter's to check. */
	public function acceptsParameterValue(name:String, value:Dynamic):Bool {
		final def = getParamDefinition(name);
		if (def == null) return false;
		return switch def.type {
			case PPTEnum(values):
				if (Std.isOfType(value, String)) values.indexOf((cast value : String)) >= 0;
				else if (Std.isOfType(value, Int)) (cast value : Int) >= 0 && (cast value : Int) < values.length;
				else false;
			default: true;
		};
	}

	function getParamDefinition(name:String):Null<{type:MultiAnimParser.DefinitionType, defaultValue:Null<ResolvedIndexParameters>}> {
		return switch rootNode.type {
			case PROGRAMMABLE(_, defs, _): defs.get(name);
			// Parameterized slots also own their own IncrementalUpdateContext. Non-parameterized
			// slots have `defs == null` — treated as "no declared params", matches PROGRAMMABLE
			// behavior for unknown names.
			case SLOT(defs, _): defs == null ? null : defs.get(name);
			default: null;
		};
	}

	function getAvailableParamNames():Array<String> {
		return switch rootNode.type {
			case PROGRAMMABLE(_, defs, _): [for (k in defs.keys()) k];
			case SLOT(defs, _): defs == null ? [] : [for (k in defs.keys()) k];
			default: [];
		};
	}

	public function setTweenManager(tm:TweenManager):Void {
		this.tweenManager = tm;
	}

	public function cancelAllTransitions():Void {
		for (entry in activeTransitionTweens) {
			// Snap animated properties to natural endpoint. Property-scoped per transition
			// kind so user-set values on properties this transition wasn't writing are
			// preserved (e.g. user-set X under fade survives — fade only restores alpha).
			if (entry.restore != null) entry.restore();
			final t = entry.tween;
			if (t != null && t.generation == entry.gen) {
				t.onComplete = null;
				t.cancel();
			}
			if (entry.sequence != null) {
				entry.sequence.onComplete = null;
				entry.sequence.cancel();
			}
		}
		activeTransitionTweens = [];
	}

	/** Pick the transition spec to apply when toggling `node`'s presence.
	 *
	 *  Restricted to the params that actually drive `node`'s visibility — without this filter
	 *  a batched setParameter() over multiple unrelated params would let any param's transition
	 *  spec leak onto an element it doesn't control (the old version returned the first hit in
	 *  StringMap iteration order). When several relevant params are changed together AND each
	 *  has its own spec, the alphabetically first param wins so the choice is stable across
	 *  runs/platforms. */
	function findTransitionSpec(node:Node):Null<TransitionType> {
		if (transitionsDef == null) return null;
		final relevant = getRelevantParamRefsForNode(node);
		if (relevant.length == 0) return null;
		var winnerName:Null<String> = null;
		for (paramName in relevant) {
			if (!changedParams.exists(paramName)) continue;
			if (!transitionsDef.exists(paramName)) continue;
			if (winnerName == null || paramName < winnerName) winnerName = paramName;
		}
		return winnerName == null ? null : transitionsDef.get(winnerName);
	}

	// Cache lives on the Node and is shared across every IncrementalUpdateContext that
	// visits it (one context per programmable instantiation — each factory.create(),
	// dynamicRef, and repeatable iteration). Safe only because the result depends solely
	// on Node.conditionals + the preceding-sibling chain, both fixed post-parse. If this
	// ever becomes context-aware (e.g. depends on indexedParams or builderParams), move
	// the cache off the Node or key it by context — otherwise the first context's view
	// silently freezes for all later ones.
	function getRelevantParamRefsForNode(node:Node):Array<String> {
		final cached = node.cachedRelevantParamRefs;
		if (cached != null) return cached;
		paramRefsRebuildCount++;
		final refs = new haxe.ds.StringMap<Bool>();
		collectParamRefsFromNode(node, refs);
		final computed = [for (k in refs.keys()) k];
		node.cachedRelevantParamRefs = computed;
		return computed;
	}

	/** A condition's params: its keys and the params its values use (`@(hp >= $max)` is about `max`
	 *  too, so a transition declared on `max` animates the flip it causes). */
	static function addConditionRefs(values:Map<String, ConditionalValues>, refs:haxe.ds.StringMap<Bool>):Void {
		for (k => v in values) {
			refs.set(k, true);
			final valueRefs:Array<String> = [];
			MultiAnimBuilder.collectConditionalValueParamRefs(v, valueRefs);
			for (r in valueRefs) refs.set(r, true);
		}
	}

	function collectParamRefsFromNode(node:Node, refs:haxe.ds.StringMap<Bool>):Void {
		switch node.conditionals {
			case Conditional(values, _):
				addConditionRefs(values, refs);
			case ConditionalElse(extraConditions):
				if (extraConditions != null)
					addConditionRefs(extraConditions, refs);
				collectChainParamRefs(node, refs);
			case ConditionalDefault:
				collectChainParamRefs(node, refs);
			case NoConditional:
				// Always visible — no controlling params.
		}
	}

	/** Walk preceding siblings of `node` to collect param refs from the @() / @else chain
	 *  it belongs to. Stops at NoConditional (chain break) or at a ConditionalDefault from
	 *  an earlier chain. Mirrors the chain-resolution logic in resolveVisibilityForChildren. */
	function collectChainParamRefs(node:Node, refs:haxe.ds.StringMap<Bool>):Void {
		final p = node.parent;
		if (p == null || p.children == null) return;
		final siblings = p.children;
		var idx = -1;
		for (i in 0...siblings.length) if (siblings[i] == node) { idx = i; break; }
		if (idx <= 0) return;
		var i = idx - 1;
		while (i >= 0) {
			final sib = siblings[i];
			switch sib.conditionals {
				case Conditional(values, _):
					addConditionRefs(values, refs);
				case ConditionalElse(extraConditions):
					if (extraConditions != null)
						addConditionRefs(extraConditions, refs);
				case ConditionalDefault:
					return;
				case NoConditional:
					return;
			}
			i--;
		}
	}

	function cancelActiveTransition(obj:h2d.Object):Void {
		var i = 0;
		while (i < activeTransitionTweens.length) {
			if (activeTransitionTweens[i].obj == obj) {
				final entry = activeTransitionTweens[i];
				// Snap the animated properties to their captured pre-transition values
				// before tearing down. The closure is property-scoped per transition kind
				// (TransFade restores only alpha; TransSlide restores {x,y,alpha}; etc.) so
				// user mutations on properties this transition wasn't writing are preserved.
				if (entry.restore != null) entry.restore();
				final t = entry.tween;
				if (t != null && t.generation == entry.gen) {
					t.onComplete = null; // Prevent delayed onComplete from TweenManager
					t.cancel();
				}
				if (entry.sequence != null) {
					entry.sequence.onComplete = null;
					entry.sequence.cancel();
				}
				activeTransitionTweens.splice(i, 1);
			} else {
				i++;
			}
		}
	}

	function trackTransitionTween(obj:h2d.Object, tween:Tween, target:Bool, restore:Null<Void -> Void>):Void {
		final gen = tween.generation;
		activeTransitionTweens.push({obj: obj, tween: tween, gen: gen, sequence: null, target: target, restore: restore});
		tween.onComplete = () -> {
			var i = 0;
			while (i < activeTransitionTweens.length) {
				if (activeTransitionTweens[i].tween == tween && activeTransitionTweens[i].gen == gen) {
					activeTransitionTweens.splice(i, 1);
					break;
				}
				i++;
			}
			// Natural completion: same property snap + visibility/graph endpoint as cancel.
			if (restore != null) restore();
		};
	}

	function trackTransitionSequence(obj:h2d.Object, seq:TweenSequence, target:Bool, restore:Null<Void -> Void>):Void {
		activeTransitionTweens.push({obj: obj, tween: null, gen: 0, sequence: seq, target: target, restore: restore});
		seq.onComplete = () -> {
			var i = 0;
			while (i < activeTransitionTweens.length) {
				if (activeTransitionTweens[i].sequence == seq) {
					activeTransitionTweens.splice(i, 1);
					break;
				}
				i++;
			}
			if (restore != null) restore();
		};
	}

	function hasActiveTransition(obj:h2d.Object):Bool {
		for (entry in activeTransitionTweens)
			if (entry.obj == obj) return true;
		return false;
	}

	/** Drop `obj`'s transitions that the TweenManager cancelled from outside (cancelAll, clear):
	 *  they never complete, and their pooled Tween may already run another animation. Their
	 *  restore still runs, so obj lands on the transition's endpoint as a completed one would. */
	function dropCancelledTransitions(obj:h2d.Object):Void {
		var i = 0;
		while (i < activeTransitionTweens.length) {
			final entry = activeTransitionTweens[i];
			final t = entry.tween;
			final seq = entry.sequence;
			final live = if (t != null) t.generation == entry.gen && !t.cancelled else seq != null && !seq.cancelled;
			if (entry.obj == obj && !live) {
				activeTransitionTweens.splice(i, 1);
				if (entry.restore != null) entry.restore();
			} else
				i++;
		}
	}

	/** Returns the visibility target of the active transition for `obj`, or null if none.
	 *  A direction-aware check: an in-flight transition whose target equals the requested
	 *  newVisible already converges to the right state, so it must not be cancelled or
	 *  replaced. Without this, every unrelated `setParameter` during a fade-in would walk
	 *  applyConditionalChains, hit setPresenceOrMaterialize → setPresenceWithTransition,
	 *  and tear down the live tween (since findTransitionSpec returns null when the
	 *  changed param has no transition spec, the cancel-only branch fires). */
	function getActiveTransitionTarget(obj:h2d.Object):Null<Bool> {
		for (entry in activeTransitionTweens)
			if (entry.obj == obj) return entry.target;
		return null;
	}

	function setPresenceWithTransition(entry:{object:h2d.Object, sentinel:h2d.Object, parent:h2d.Object, layer:Int,
			?savedFlowProps:Null<SavedFlowProperties>}, newVisible:Bool, node:Node):Void {
		final obj = entry.object;
		dropCancelledTransitions(obj); // before reading presence: their restore may change it
		final inGraph = isInGraph(obj);
		// Skip when the requested state matches what's already in flight: either a transition
		// active whose target equals newVisible (it will converge on its own — replacing it would
		// either cancel the live tween for nothing, or jump alpha/scale to 0 and start a fresh
		// fade from zero, both of which are user-visible glitches), or none active and presence
		// already matches. A fade-out keeps the element in the graph until it ends, so the
		// in-flight check must not depend on presence.
		final activeTarget = getActiveTransitionTarget(obj);
		if (activeTarget != null) {
			if (activeTarget == newVisible) return;
		} else if (inGraph == newVisible)
			return;

		final transSpec = findTransitionSpec(node);
		// A repeat spliced into a flow has no one object to animate: it shows and hides at once
		if (transSpec == null || tweenManager == null || transSpec.match(TransNone) || Std.isOfType(obj, FlowSpliceMarker)) {
			cancelActiveTransition(obj);
			if (newVisible)
				addToGraph(entry);
			else
				removeFromGraph(entry);
			return;
		}

		cancelActiveTransition(obj);
		executePresenceTransition(entry, newVisible, transSpec);
	}

	function executePresenceTransition(entry:{object:h2d.Object, sentinel:h2d.Object, parent:h2d.Object, layer:Int,
			?savedFlowProps:Null<SavedFlowProperties>}, show:Bool, spec:TransitionType):Void {
		final obj = entry.object;
		final tm = tweenManager;
		if (tm == null) {
			if (show) addToGraph(entry); else removeFromGraph(entry);
			return;
		}

		// A show attaches first: addToGraph replays the expressions skipped while hidden (a $param
		// position, alpha or scale set meanwhile), so the values captured below — what the show
		// animates to and restores — are the current ones, not those from before the hide.
		if (show) addToGraph(entry);

		// Capture pre-transition state for all properties (used by cancelActiveTransition to restore)
		final preAlpha = obj.alpha;
		final preScaleX = obj.scaleX;
		final preScaleY = obj.scaleY;
		final preX = obj.x;
		final preY = obj.y;

		final capturedEntry = entry;
		switch (spec) {
			case TransFade(duration, easing):
				if (show) {
					addToGraph(entry);
					obj.alpha = 0.0;
					final t = tm.tween(obj, duration, [Alpha(preAlpha)], easing);
					final restore = () -> { capturedEntry.object.alpha = preAlpha; };
					trackTransitionTween(obj, t, show, restore);
				} else {
					final t = tm.tween(obj, duration, [Alpha(0.0)], easing);
					final restore = () -> {
						removeFromGraph(capturedEntry);
						capturedEntry.object.alpha = preAlpha;
					};
					trackTransitionTween(obj, t, show, restore);
				}

			case TransCrossfade(duration, easing):
				// Sequential: hide runs over `duration`, show waits `duration` then fades in.
				// Total visible transition = 2 * duration. The show branch uses a sequence
				// of [pause, fadeIn] so easing only applies to the fade-in phase — otherwise
				// non-linear easings skew the switchover point.
				if (show) {
					addToGraph(entry);
					obj.alpha = 0.0;
					final pause = tm.createTween(obj, duration, []);
					final fadeIn = tm.createTween(obj, duration, [Alpha(preAlpha)], easing);
					final seq = tm.sequence([pause, fadeIn]);
					final restore = () -> { capturedEntry.object.alpha = preAlpha; };
					trackTransitionSequence(obj, seq, show, restore);
				} else {
					final t = tm.tween(obj, duration, [Alpha(0.0)], easing);
					final restore = () -> {
						removeFromGraph(capturedEntry);
						capturedEntry.object.alpha = preAlpha;
					};
					trackTransitionTween(obj, t, show, restore);
				}

			case TransFlipX(duration, easing):
				// Sequential: hide shrinks over halfDuration, then show grows over
				// halfDuration. Total = duration. Show uses a [pause, grow] sequence so
				// it doesn't overlap the hide on the sibling element.
				final halfDuration = duration / 2.0;
				if (show) {
					addToGraph(entry);
					obj.scaleX = 0.0;
					final pause = tm.createTween(obj, halfDuration, []);
					final grow = tm.createTween(obj, halfDuration, [ScaleX(preScaleX)], easing);
					final seq = tm.sequence([pause, grow]);
					final restore = () -> { capturedEntry.object.scaleX = preScaleX; };
					trackTransitionSequence(obj, seq, show, restore);
				} else {
					final t = tm.tween(obj, halfDuration, [ScaleX(0.0)], easing);
					final restore = () -> {
						removeFromGraph(capturedEntry);
						capturedEntry.object.scaleX = preScaleX;
					};
					trackTransitionTween(obj, t, show, restore);
				}

			case TransFlipY(duration, easing):
				final halfDuration = duration / 2.0;
				if (show) {
					addToGraph(entry);
					obj.scaleY = 0.0;
					final pause = tm.createTween(obj, halfDuration, []);
					final grow = tm.createTween(obj, halfDuration, [ScaleY(preScaleY)], easing);
					final seq = tm.sequence([pause, grow]);
					final restore = () -> { capturedEntry.object.scaleY = preScaleY; };
					trackTransitionSequence(obj, seq, show, restore);
				} else {
					final t = tm.tween(obj, halfDuration, [ScaleY(0.0)], easing);
					final restore = () -> {
						removeFromGraph(capturedEntry);
						capturedEntry.object.scaleY = preScaleY;
					};
					trackTransitionTween(obj, t, show, restore);
				}

			case TransSlide(dir, duration, distance, easing):
				final slideOffset:Float = distance != null ? distance : 50.0;
				if (show) {
					addToGraph(entry);
					obj.alpha = 0.0;
					switch (dir) {
						case TDLeft: obj.x -= slideOffset;
						case TDRight: obj.x += slideOffset;
						case TDUp: obj.y -= slideOffset;
						case TDDown: obj.y += slideOffset;
					}
					final t = tm.tween(obj, duration, [X(preX), Y(preY), Alpha(preAlpha)], easing);
					final restore = () -> {
						capturedEntry.object.x = preX;
						capturedEntry.object.y = preY;
						capturedEntry.object.alpha = preAlpha;
					};
					trackTransitionTween(obj, t, show, restore);
				} else {
					var targetX = obj.x;
					var targetY = obj.y;
					switch (dir) {
						case TDLeft: targetX -= slideOffset;
						case TDRight: targetX += slideOffset;
						case TDUp: targetY -= slideOffset;
						case TDDown: targetY += slideOffset;
					}
					final t = tm.tween(obj, duration, [X(targetX), Y(targetY), Alpha(0.0)], easing);
					final restore = () -> {
						removeFromGraph(capturedEntry);
						capturedEntry.object.alpha = preAlpha;
						capturedEntry.object.x = preX;
						capturedEntry.object.y = preY;
					};
					trackTransitionTween(obj, t, show, restore);
				}

			case TransNone:
				if (show) addToGraph(entry); else removeFromGraph(entry);
		}
	}

	function findDeferred(obj:h2d.Object):Null<{
		wrapper:h2d.Object, node:Node, sentinel:h2d.Object, parent:h2d.Object, layer:Int,
		gridCS:GridCoordinateSystem, hexCS:HexCoordinateSystem,
		internalResults:InternalBuilderResults, builderParams:BuilderParameters,
	}> {
		for (entry in deferredEntries)
			if (entry.wrapper == obj) return entry;
		return null;
	}

	function materializeDeferred(entry:{
		wrapper:h2d.Object, node:Node, sentinel:h2d.Object, parent:h2d.Object, layer:Int,
		gridCS:GridCoordinateSystem, hexCS:HexCoordinateSystem,
		internalResults:InternalBuilderResults, builderParams:BuilderParameters,
	}):Void {
		// Build the deferred node's content into the wrapper incrementally, against this context,
		// as if it had been shown at build time: its own conditionals, expressions, dynamicRef
		// forwarding and template names, repeat and switch rebuilds are tracked one by one, so a
		// later param change updates what uses it instead of rebuilding the whole arm (which threw
		// away slot content and the values set on its dynamicRefs). The wrapper stays the entry's
		// object; the node itself is not tracked a second time (materializingNode).
		//
		// A build that threw before left part of its registrations behind: reap them first, and
		// reap this build's own if it throws, so the next show builds from nothing again.
		reapMaterialized(entry);
		try {
			rebuildDeferredContent(entry);
		} catch (e:Dynamic) {
			reapMaterialized(entry);
			throw e;
		}
		// Materialized once. From here the entry is an ordinary conditional: a hide detaches the
		// wrapper and a show reattaches it, so a dynamicRef inside keeps the BuilderResult the
		// caller set values on. Re-materializing on every show rebuilt it with the site's defaults.
		deferredEntries.remove(entry);
	}

	/** Drop everything a (partial) materialization registered under the deferred wrapper and its
	 *  children (a spliced repeat's: its items), keeping the wrapper's own conditional entry. */
	function reapMaterialized(entry:{wrapper:h2d.Object, internalResults:InternalBuilderResults}):Void {
		final splice:Null<FlowSpliceMarker> = Std.downcast(entry.wrapper, FlowSpliceMarker);
		if (splice != null) {
			for (item in splice.removeItems())
				discardSubtree(entry.internalResults, item);
			return;
		}
		final wrapper = entry.wrapper;
		while (wrapper.numChildren > 0)
			discardSubtree(entry.internalResults, wrapper.getChildAt(0));
	}

	/** Drop what `obj` and everything under it registered, and take it out of the scene graph. */
	public function discardSubtree(ir:InternalBuilderResults, obj:h2d.Object):Void {
		cleanupDestroyedSubtree(ir, obj);
		// cleanupDestroyedSubtree keeps a tracked expression on the container itself (a rebuild
		// closure's own entry); the object goes, so its own expressions go too
		var ti = 0;
		while (ti < trackedExpressions.length) {
			final tracked = trackedExpressions[ti];
			if (tracked.object == obj) {
				trackedExpressions.splice(ti, 1);
				for (ref in tracked.paramRefs) {
					final arr = trackedByParam.get(ref);
					if (arr != null) arr.remove(tracked);
				}
			} else ti++;
		}
		obj.remove();
	}

	function rebuildDeferredContent(entry:{
		wrapper:h2d.Object, node:Node, parent:h2d.Object,
		gridCS:GridCoordinateSystem, hexCS:HexCoordinateSystem,
		internalResults:InternalBuilderResults, builderParams:BuilderParameters,
	}):Void {
		final savedSuppress = builder.suppressConditionalTracking;
		builder.incrementalMode = true;
		builder.incrementalContext = this;
		builder.suppressConditionalTracking = false;
		builder.pendingChainArmLosing = false;
		builder.builderParams = entry.builderParams;
		builder.materializingNode = entry.node;
		// A spliced repeat builds into its flow, after its marker
		final splice:Null<FlowSpliceMarker> = Std.downcast(entry.wrapper, FlowSpliceMarker);
		builder.materializingSplice = splice;
		try {
			builder.build(entry.node, ObjectMode(splice != null ? entry.parent : entry.wrapper), entry.gridCS, entry.hexCS, entry.internalResults,
				entry.builderParams);
		} catch (e:Dynamic) {
			builder.materializingSplice = null;
			builder.materializingNode = null;
			builder.incrementalMode = false;
			builder.incrementalContext = null;
			builder.suppressConditionalTracking = savedSuppress;
			throw e;
		}
		builder.materializingSplice = null;
		builder.materializingNode = null;
		builder.incrementalMode = false;
		builder.incrementalContext = null;
		builder.suppressConditionalTracking = savedSuppress;
	}

	@:nullSafety(Off)
	function rebuildDynamicNameRef(binding:DynamicNameBinding, newName:String):Void {
		// Drop bookkeeping (conditionalEntries, conditionalApplyEntries, deferredEntries,
		// trackedExpressions, dynamicRefBindings, dynamicNameBindings, activeTransitionTweens)
		// and IR registrations (interactives, slots, names, dynamicRefs, htmlTextsWithLinks)
		// for the OLD child subtree before tearing down its scene graph. Mirrors the cleanup
		// pattern used by REPEAT/SWITCH/materializeDeferred. removeRegistrationsUnder splices
		// this writer out of dynamicRefs[oldKey] so the per-key array stays in sync with the
		// live scene graph — no separate collision counter to maintain.
		//
		// The new template is built first: one that throws (missing, or without a forwarded
		// param) leaves the old one in place with binding.currentName on it, so setting the old
		// name again is a no-op rather than a permanent hole.

		// Resolve the builder (external or local)
		var targetBuilder = builder.importedBuilder(binding.externalReference);
		builder.checkRefTarget(binding.node, "dynamicRef", targetBuilder, RVReference(binding.paramName), newName);

		// Pass ReferenceableValue entries as Dynamic — buildWithParameters/updateIndexedParamsFromDynamicMap handles both
		final paramMap = new Map<String, Dynamic>();
		for (key => value in binding.parameters) {
			paramMap.set(key, cast value);
		}

		var result = builder.inScope(binding.scope,
			() -> targetBuilder.buildWithParameters(newName, paramMap, builderParams, builder.indexedParams, true, builder));
		if (result?.object == null)
			throw BuilderError.of('could not build dynamicRef "$newName"');
		// the site's `hide => [...]` on the new template, its names checked against it
		builder.hideDynamicRefLayers(binding.node, newName, result);
		// The new template animates with this context's manager, set maybe after the build
		final swapTweens = tweenManager;
		if (swapTweens != null && result.incrementalContext != null)
			result.setTweenManager(swapTweens);
		if (result.incrementalContext != null) {
			result.incrementalContext.parentContext = this;
			#if MULTIANIM_DEV
			result.incrementalContext.markSiteArguments([for (k in binding.parameters.keys()) k]); // its inputs are the site's arguments
			#end
		}

		// The new template stands at the same site: a #name it shares with mutually exclusive arms
		// still is (getDynamicRef answers with the shown arm, and the other arm can still be built)
		result.siteNode = binding.node;
		final oldArr = binding.internalResults.dynamicRefs.get(binding.stableKey);
		if (oldArr != null && binding.container.numChildren > 0) {
			final oldObject = binding.container.getChildAt(0);
			for (old in oldArr)
				if (old.object == oldObject) {
					result.exclusiveSite = old.exclusiveSite;
					break;
				}
		}

		// Target the OLD result.object (the only child of binding.container), NOT the container
		// itself: passing the container would also reap THIS dynamicNameBinding (its own
		// container == the cleanup target — see step 4 in cleanupDestroyedSubtree), wiping the
		// rebuild we're doing.
		if (binding.container.numChildren > 0)
			cleanupDestroyedSubtree(binding.internalResults, binding.container.getChildAt(0));
		binding.container.removeChildren();
		binding.container.addChild(result.object);
		binding.currentName = newName;
		// For unnamed sites, stableKey tracks currentName so the next rebuild removes the right
		// entry. For #name-labeled sites, stableKey is fixed and is what user code fetches by.
		final nodeHasExplicitName = switch binding.node.updatableName {
			case UNTObject(null): false;
			default: true;
		};
		if (!nodeHasExplicitName) binding.stableKey = newName;

		// Append the new writer under the (possibly renamed) key. Collision detection at
		// getDynamicRef now reads `arr.length > 1` directly — no parallel counter to maintain.
		final arr = binding.internalResults.dynamicRefs.get(binding.stableKey);
		if (arr == null) binding.internalResults.dynamicRefs.set(binding.stableKey, [result]);
		else arr.push(result);

		// Re-register parameter bindings for the new child
		if (result.incrementalContext != null) {
			final childNode = targetBuilder.multiParserResult.nodes?.get(newName);
			final childDefs = childNode != null ? targetBuilder.getProgrammableParameterDefinitions(childNode) : new Map();
			for (childParam => value in binding.parameters) {
				final refs:Array<String> = [];
				MultiAnimBuilder.collectParamRefs(value, refs);
				if (refs.length > 0) {
					// By the child's parameter type, as at the build: an enum by its name, a bool, a tile,
					// flags and an array as what they are
					final resolveFn = builder.forwardResolveFn(value, childDefs.get(childParam)?.type, childNode);
					final scope = binding.scope;
					final scopedFn:Void->Dynamic = scope == null ? resolveFn : () -> builder.inScope(scope, resolveFn);
					trackDynamicRef(result.incrementalContext, childParam, scopedFn, refs, result.object);
				}
			}
		}
	}

	function setPresenceOrMaterialize(entry:{object:h2d.Object, node:Node, sentinel:h2d.Object, parent:h2d.Object, layer:Int,
			?savedFlowProps:Null<SavedFlowProperties>}, newVisible:Bool):Void {
		if (newVisible) {
			final deferred = findDeferred(entry.object);
			if (deferred != null && !isInGraph(entry.object)) {
				// First show or re-show after hide: materialize deferred content and add to graph
				addToGraph(entry);
				try {
					materializeDeferred(deferred);
				} catch (e:Dynamic) {
					// A show whose build throws leaves the content unbuilt: out of the graph again, so
					// the next pass that shows it builds it again (and says why again) instead of
					// finding it shown.
					removeFromGraph(entry);
					throw e;
				}
				// Apply transition animation if configured
				final transSpec = findTransitionSpec(entry.node);
				if (transSpec != null && tweenManager != null && !transSpec.match(TransNone) && !Std.isOfType(entry.object, FlowSpliceMarker))
					executePresenceTransition(entry, true, transSpec);
				return;
			}
		}
		setPresenceWithTransition(entry, newVisible, entry.node);
	}

	function applyUpdates():Void {
		// Re-entry guard. See the comment on `applyingUpdates` for the failure
		// mode this catches. The guard MUST cover the pass-2 forwarding loop
		// (lines below); it is unset before the rebuild-listener dispatch at
		// the bottom of this function so listeners can safely re-enter via
		// setParameter for a fresh cycle.
		if (applyingUpdates) {
			throw BuilderError.of("applyUpdates: re-entrant call detected. A rebuild listener on a forwarded dynamicRef child called setParameter back into the parent context during the parent's pass-2 dispatch. Defer the call (queue it for the next tick or fire it from outside the listener) — the parent's per-call scratch (fwdCtxScratch, changedParams) cannot be safely re-used mid-iteration.",
				"reentrant_apply_updates");
		}
		applyingUpdates = true;
		// Body wrapped in try/catch so a throw from applyConditionalChains, a
		// tracked.updateFn callback, the dynamicRef forwarding rethrow, or
		// rebuildDynamicNameRef cannot leak the builder.stateStack push or leave
		// changedParams/hasChanges dirty on the parent context. Without this, every
		// subsequent setParameter on this context inherits stale flags — tracked
		// expressions and dynamicRef forwarding re-fire for params that did not
		// actually change in the new call, and the builder's working state stays
		// pinned to the failed call so unrelated builds/updates pick up the wrong
		// indexedParams/builderParams.
		builder.pushBuilderStateNoReset();
		var firedRebuild = false;
		var caught:Null<Dynamic> = null;
		// Tracked expressions registered from here on (a hidden arm this cycle shows, built with the
		// current values) are not fired again by this cycle's sweep
		final seqAtStart = trackedSeq;
		final savedUpdateRoot = builder.updateRoot;
		try {
			builder.indexedParams = indexedParams;
			builder.builderParams = builderParams;
			if (ownResults != null)
				builder.currentInternalResults = ownResults;
			builder.updateRoot = rootObject;

			// Re-evaluate presence for all conditional elements, including @else/@default
			// chain semantics. applyConditionalChains walks the full tree from rootNode
			// and handles Conditional, ConditionalElse, and ConditionalDefault for both
			// `conditionalEntries` (tracked objects) and `conditionalApplyEntries`
			// (sibling-scoped APPLY nodes) via uniqueNodeName lookup.
			//
			// A prior implementation ran a flat shouldBuildInFullMode() pass over conditionalEntries
			// and conditionalApplyEntries before this call. That was (a) redundant —
			// applyConditionalChains covers the same entries — and (b) wrong for
			// ConditionalElse/ConditionalDefault, since shouldBuildInFullMode() returns true for
			// them unconditionally (chain resolution happens only here). With a transition
			// spec active, the redundant pass could addToGraph an @else wrapper and
			// start a fade-in, then this pass would cancel it and start a fade-out,
			// leaving the wrapper in graph at alpha=savedAlpha for the fade duration
			// — a visible flash of an element whose chain decision never changed.
			applyConditionalChains();

			// Re-evaluate tracked expressions. Walk the reverse index keyed by paramName so
			// only trackeds whose paramRefs intersect changedParams are examined — instead of
			// scanning every tracked on every setParameter (O(T·R) per call). Each tracked
			// carries a `gen` field; setting `tracked.gen = gen` during the per-param sweep
			// marks it as relevant and dedups across the multiple paramRefs that may all be
			// in changedParams (batch update). Defensive `!hasChanges` fallback fires every
			// tracked — currently unreachable since setParameter sets hasChanges=true before
			// applyUpdates and endUpdate guards on hasChanges, but kept for safety symmetric
			// with the pre-existing semantics.
			final gen = ++applyGen;
			if (hasChanges) {
				// Collect the relevant trackeds (reverse-index walk; gen-dedup so a tracked
				// referencing several changed params is gathered once), then fire them in
				// declaration order. The reverse index groups by param, so firing inline here
				// would run trackeds grouped-by-param (changedParamList order) for a batched
				// multi-param update instead of build/declaration order — two trackeds writing
				// overlapping properties of the same object would then compose by
				// param-enumeration order rather than declaration order. Sorting the collected
				// set by declOrder restores the stable contract. A single changed param collects
				// an already-ordered subarray, so the sort is skipped (length <= 1) on that hot path.
				trackedFireScratch.resize(0);
				for (param in changedParamList) {
					final arr = trackedByParam.get(param);
					if (arr == null) continue;
					for (tracked in arr) {
						if (tracked.gen == gen) continue;
						tracked.gen = gen;
						if (tracked.born >= seqAtStart) continue;
						trackedFireScratch.push(tracked);
					}
				}
				if (trackedFireScratch.length > 1)
					trackedFireScratch.sort((a, b) -> a.declOrder - b.declOrder);
				for (tracked in trackedFireScratch) {
					final obj = tracked.object;
					// Skip only DETACHED tracked objects, or ones under a detached conditional
					// — addToGraph replays them via refreshTrackedExpressionsFor on re-attach (a
					// structural rebuild only when marked stale here). Flag-hidden (visible=false)
					// objects must keep firing: setVisibility(true) is a raw field write
					// with no replay path, so skipping here would leave them stale forever.
					if (obj != null && isDetached(obj)) {
						tracked.stale = true;
						continue;
					}
					trackedRelevantScanCount++;
					tracked.stale = false;
					tracked.updateFn();
				}
			} else {
				for (tracked in trackedExpressions) {
					final obj = tracked.object;
					if (tracked.born >= seqAtStart) continue;
					// Detached skip only — see the fast-path loop above
					if (obj != null && isDetached(obj)) {
						tracked.stale = true;
						continue;
					}
					trackedRelevantScanCount++;
					tracked.stale = false;
					tracked.updateFn();
				}
			}

			// Propagate to dynamic ref children — unconditionally. Forwarding into a currently-detached
			// child is cheap (just setParameter on its incremental context; no rendering) and it keeps
			// the child's state fresh so it surfaces with the latest values when visibility flips back
			// (e.g. `@(a=>1) #foo dynamicRef(X) / @else #bar dynamicRef(X)`, update X's params while
			// one arm is hidden — both must be current). Skipping detached children here was the
			// staleness side of bug H2.
			//
			// Group bindings by childContext so a child receiving N forwarded params from this parent
			// re-evaluates once (one applyUpdates with all new values) instead of N times on partial
			// state. Without batching, a strict child conditional like `@(p1=>X, p2=>Y)` would see new
			// p1 against stale p2 on the first pass and could fire a spurious arm flip / transition.
			// Mirrors the codegen path in ProgrammableCodeGen (forwarded-param update wraps in
			// beginUpdate/endUpdate).
			//
			// Two-pass dispatch over a reusable scratch (`fwdCtxScratch`) instead of a per-call
			// Array of anon-struct groups: pass 1 collects unique child contexts that have at
			// least one relevant binding; pass 2 dispatches per-context, re-walking bindings to
			// find peers and applying them under a single beginUpdate/endUpdate. K (unique child
			// contexts) is typically 1-2 and N (relevant bindings) is small, so the O(N*K) shape
			// costs a handful of pointer compares — vastly preferable to the per-fire allocation
			// churn the prior shape produced on UI hot paths (setParameter on a parent that
			// forwards into dynamicRef decorations fires here per mouse move).
			fwdCtxScratch.resize(0);
			fwdBindingScratch.resize(0);
			// Pass 1: walk the reverse index keyed by paramName to collect bindings whose
			// referencedParams intersect changedParams. Uses the same `gen` counter bumped
			// above for the trackedExpressions sweep — DynamicRefBinding has its own gen
			// field, so reuse is safe (no cross-collection collision). Collect into
			// fwdBindingScratch so pass 2 can dispatch in O(unique-ctx × relevant-bindings)
			// without re-scanning the full dynamicRefBindings array.
			for (param in changedParamList) {
				final arr = dynamicRefBindingsByParam.get(param);
				if (arr == null) continue;
				for (binding in arr) {
					if (binding.gen == gen) continue;
					binding.gen = gen;
					dynamicRefBindingRelevantScanCount++;
					fwdBindingScratch.push(binding);
					if (fwdCtxScratch.indexOf(binding.childContext) < 0)
						fwdCtxScratch.push(binding.childContext);
				}
			}
			for (ctx in fwdCtxScratch) {
				ctx.beginUpdate();
				try {
					#if MULTIANIM_DEV ctx.forwarding = true; #end
					for (binding in fwdBindingScratch) {
						if (binding.childContext != ctx) continue;
						ctx.setParameter(binding.childParam, binding.resolveFn());
					}
					#if MULTIANIM_DEV ctx.forwarding = false; #end
					ctx.endUpdate();
				} catch (e:Dynamic) {
					#if MULTIANIM_DEV ctx.forwarding = false; #end
					// A mid-batch throw (unknown_param / invalid_param_value, e.g. a child
					// param vocabulary that diverged from this resolveFn after hot reload)
					// must not leak batchMode=true into the child — the next caller of
					// child.beginUpdate would otherwise hit nested_begin_update.
					ctx.cancelUpdate();
					throw e;
				}
			}

			// Rebuild dynamic name refs (template parameter changed)
			for (binding in dynamicNameBindings) {
				var templateChanged = false;
				for (r in binding.templateRefs)
					if (changedParams.exists(r)) {
						templateChanged = true;
						break;
					}
				if (templateChanged) {
					final newName = builder.inScope(binding.scope, () -> builder.resolveAsString(RVReference(binding.paramName)));
					if (newName != binding.currentName) {
						rebuildDynamicNameRef(binding, newName);
					}
				}
			}

			firedRebuild = hasChanges;
		} catch (e:Dynamic) {
			caught = e;
		}

		builder.updateRoot = savedUpdateRoot;
		builder.popBuilderState();
		// A throw leaves the values set: remember them, so the same values set again are applied
		// again (and throw again while the cause stands). A clean apply forgets them.
		if (caught != null) {
			if (failedParams == null) failedParams = new Map();
			for (param in changedParamList)
				failedParams.set(param, true);
		} else if (failedParams != null) {
			for (param in changedParamList)
				failedParams.remove(param);
			if (!failedParams.keys().hasNext()) failedParams = null;
		}
		changedParams.clear();
		changedParamList.resize(0);
		hasChanges = false;
		// Unset the re-entry guard BEFORE both (a) rethrowing a caught exception and
		// (b) dispatching rebuild listeners. Rethrow path: a future setParameter on
		// this context must not falsely trip the guard because a prior call threw.
		// Listener path: the comment on the dispatch below explicitly allows
		// listeners to call setParameter — that re-entry is a fresh top-level cycle
		// and is the intended architecture.
		applyingUpdates = false;

		// Rethrow after cleanup. Rebuild listeners are suppressed on the throw path:
		// a partially-applied update is not a rebuild, and firing listeners in that
		// state would invite re-entrant setParameter calls on top of inconsistent
		// visibility/expression state.
		if (caught != null) throw caught;

		// Fire rebuild listeners AFTER state cleanup so listeners can safely call setParameter()
		// (re-entrancy enters a fresh applyUpdates cycle). The single-listener case is the steady
		// state on the UI hover/press hot path (dispatchRebuildListeners copies nothing for it).
		if (firedRebuild) {
			dispatchRebuildListeners();
			// What this context rebuilt is part of the enclosing result too (its getInteractives
			// lists a dynamicRef child's and a slot's): a screen syncing on that result hears it
			final parent = parentContext;
			if (parent != null)
				parent.childRebuilt();
		}
	}

	/** Runs the rebuild listeners. The single-listener case needs no defensive copy: self-removal
	 *  during dispatch is safe because we never iterate further, and re-entrant addRebuildListener
	 *  targets a future cycle. Snapshot only when a listener could mutate the array out from under
	 *  us (length >= 2). */
	inline function dispatchRebuildListeners():Void {
		final n = rebuildListeners.length;
		if (n == 1) {
			rebuildListeners[0]();
		} else if (n > 1) {
			rebuildListenerSnapshotCount++;
			final snapshot = rebuildListeners.copy();
			for (fn in snapshot) fn();
		}
	}

	/** A dynamicRef child or parameterized slot of this context rebuilt on its own (its own
	 *  setParameter): this context's rebuild listeners run, then the enclosing context's. Not while
	 *  this context applies its own update (forwarding into the child): its listeners run at the
	 *  end of that cycle anyway. */
	function childRebuilt():Void {
		if (applyingUpdates) return;
		dispatchRebuildListeners();
		final parent = parentContext;
		if (parent != null)
			parent.childRebuilt();
	}

	public function applyConditionalChains():Void {
		// Walk the root node's children to resolve @else/@default chains with new params
		if (rootNode.children == null) return;
		// Build lookup maps keyed by uniqueNodeName for O(1) access in recursive walk.
		// Cached across calls; track*/cleanupDestroyedSubtree invalidate by nulling the fields.
		if (cachedEntryMap == null || cachedApplyMap == null) {
			conditionalMapRebuildCount++;
			final fresh = new haxe.ds.StringMap<{object:h2d.Object, node:Node, sentinel:h2d.Object, parent:h2d.Object, layer:Int,
				savedFlowProps:Null<SavedFlowProperties>}>();
			for (entry in conditionalEntries)
				fresh.set(entry.node.uniqueNodeName, entry);
			cachedEntryMap = fresh;
			final freshApply = new haxe.ds.StringMap<ConditionalApplyEntry>();
			for (ae in conditionalApplyEntries)
				freshApply.set(ae.node.uniqueNodeName, ae);
			cachedApplyMap = freshApply;
		}
		resolveVisibilityForChildren(rootNode.children, cast cachedEntryMap, cast cachedApplyMap);
	}

	function resolveVisibilityForChildren(children:Array<Node>,
			entryMap:haxe.ds.StringMap<{object:h2d.Object, node:Node, sentinel:h2d.Object, parent:h2d.Object, layer:Int,
				savedFlowProps:Null<SavedFlowProperties>}>,
			applyMap:haxe.ds.StringMap<ConditionalApplyEntry>):Void {
		var prevSiblingMatched = false;
		var anyConditionalSiblingMatched = false;

		for (childNode in children) {
			// Find the tracked entry for this node via O(1) map lookup
			final nodeKey = childNode.uniqueNodeName;
			var trackedEntry = entryMap.get(nodeKey);
			// Find conditional apply entry for this node (APPLY nodes have no tracked object)
			var trackedApply = if (trackedEntry == null) applyMap.get(nodeKey) else null;

			switch childNode.conditionals {
				case Conditional(conditions, anyMode):
					var matched = builder.matchConditions(conditions, anyMode, indexedParams);
					prevSiblingMatched = matched;
					if (matched) anyConditionalSiblingMatched = true;
					if (trackedEntry != null) setPresenceOrMaterialize(trackedEntry, matched);
					if (trackedApply != null) {
						if (matched) applyConditionalApplyEntry(trackedApply);
						else unapplyConditionalApplyEntry(trackedApply);
					}

				case ConditionalElse(extraConditions):
					if (!prevSiblingMatched) {
						if (extraConditions == null) {
							prevSiblingMatched = true;
							anyConditionalSiblingMatched = true;
							if (trackedEntry != null) setPresenceOrMaterialize(trackedEntry, true);
							if (trackedApply != null) applyConditionalApplyEntry(trackedApply);
						} else {
							var matched = builder.matchConditions(extraConditions, false, indexedParams);
							prevSiblingMatched = matched;
							if (matched) anyConditionalSiblingMatched = true;
							if (trackedEntry != null) setPresenceOrMaterialize(trackedEntry, matched);
							if (trackedApply != null) {
								if (matched) applyConditionalApplyEntry(trackedApply);
								else unapplyConditionalApplyEntry(trackedApply);
							}
						}
					} else {
						prevSiblingMatched = true;
						if (trackedEntry != null) setPresenceOrMaterialize(trackedEntry, false);
						if (trackedApply != null) unapplyConditionalApplyEntry(trackedApply);
					}

				case ConditionalDefault:
					if (trackedEntry != null) setPresenceOrMaterialize(trackedEntry, !anyConditionalSiblingMatched);
					if (trackedApply != null) {
						if (!anyConditionalSiblingMatched) applyConditionalApplyEntry(trackedApply);
						else unapplyConditionalApplyEntry(trackedApply);
					}
					anyConditionalSiblingMatched = false;

				case NoConditional:
					prevSiblingMatched = false;
					anyConditionalSiblingMatched = false;
					// Unconditional apply entries are always applied; reconcile when a param their
					// values use changed (`apply { scale: $k }`), not on every update: that would put
					// the parent back to its baseline over what the game set on it meanwhile.
					if (trackedApply != null && applyValuesDirty(trackedApply))
						reconcileApplyParent(trackedApply.parent);
			}

			// Recurse into children
			if (childNode.children != null && childNode.children.length > 0)
				resolveVisibilityForChildren(childNode.children, entryMap, applyMap);
		}
	}
}

@:nullSafety
class SlotContentRoot extends h2d.Object {}

@:nullSafety
enum SlotKey {
	Named(name:String);
	Indexed(name:String, index:Int);
	Indexed2D(name:String, indexX:Int, indexY:Int);
}

@:nullSafety
class SlotHandle {
	public var container:h2d.Object;
	public var data:Dynamic = null;
	public var incrementalContext:Null<IncrementalUpdateContext> = null;
	/** The slot's node (the builder's; null for one codegen builds). */
	public var siteNode:Null<Node> = null;
	// Flipped to true by removeRegistrationsUnder when the slot's enclosing subtree
	// is torn down (SWITCH arm swap, repeatable shrinkage, ...). The IR entry is
	// evicted from ir.slots at the same site, but callers may still hold the
	// handle. setParameter checks this flag and throws — silently mutating the
	// now-stale incrementalContext would flip visibility on detached h2d.Objects
	// and leave the rendered state inconsistent with the logical param map.
	public var disposed:Bool = false;

	var defaultChildren:Array<h2d.Object>;
	var currentContent:Null<h2d.Object>;
	var contentRoot:Null<h2d.Object> = null;
	var contentTarget:Null<h2d.Object> = null;
	var hasParameters:Bool = false;

	/** Per-slot InternalBuilderResults populated by `buildSlotContent` (codegen path) so the
	 *  SlotHandle exposes interactives, named elements, sub-slots, dynamicRefs and
	 *  htmlTextsWithLinks declared inside the parameterized slot's decoration body. Mirrors
	 *  the SwitchArmResults sink used by `@switch` arms — without this, codegen instances
	 *  built via `buildParameterizedSlot` could not reach those registrations through any
	 *  handle. Null on slots built via the runtime BuilderResult path (line 6082-6139),
	 *  whose decoration registrations live in the parent BuilderResult's IR instead. */
	@:allow(bh.multianim.MultiAnimBuilder)
	var ir:Null<InternalBuilderResults> = null;

	/** The dynamicRef children built in the slot's own registry (a slot codegen builds through
	 *  `buildSlotContent`), one per site; empty for a builder slot, whose refs are its result's. */
	public function dynamicRefResults():Array<BuilderResult> {
		final out:Array<BuilderResult> = [];
		final reg = ir;
		if (reg != null)
			for (arr in reg.dynamicRefs)
				for (r in arr)
					out.push(r);
		return out;
	}

	/** The dynamicRef keys of the slot's own registry (`dynamicRefResults`), for a codegen instance's
	 *  `getDynamicRefKeys`; empty for a builder slot. */
	public function dynamicRefKeys():Array<String> {
		final reg = ir;
		return reg == null ? [] : [for (key => arr in reg.dynamicRefs) if (arr.length > 0) key];
	}

	/** The slot's own dynamicRef under `key` (null when none), for a codegen instance's
	 *  `getDynamicRef`/`hasDynamicRef`; throws when unnamed sites collide on it, as the builder does. */
	public function findDynamicRef(key:String):Null<BuilderResult> {
		final reg = ir;
		if (reg == null) return null;
		final arr = reg.dynamicRefs.get(key);
		if (arr == null || arr.length == 0) return null;
		if (arr.length > 1)
			throw BuilderError.of("getDynamicRef(\"" + key + "\"): " + arr.length + " unnamed dynamicRef sites collide on this key — use #name dynamicRef(...) or #name[$i] dynamicRef(...) to disambiguate.");
		return arr[0];
	}

	public function hasDynamicRef(key:String):Bool {
		final reg = ir;
		if (reg == null) return false;
		final arr = reg.dynamicRefs.get(key);
		return arr != null && arr.length > 0;
	}

	public function new(container:h2d.Object, ?incrementalContext:IncrementalUpdateContext, ?contentTarget:h2d.Object) {
		this.container = container;
		this.contentTarget = contentTarget;
		this.defaultChildren = [];
		this.currentContent = null;
		for (i in 0...container.numChildren)
			this.defaultChildren.push(container.getChildAt(i));
		if (incrementalContext != null) {
			this.incrementalContext = incrementalContext;
			this.hasParameters = true;
			if (contentTarget == null) {
				this.contentRoot = new h2d.Object();
				container.addChild(this.contentRoot);
			}
		}
	}

	#if MULTIANIM_DEV
	/** Hot reload: this handle takes the rebuilt slot's internals, so a handle the game kept from
	 *  before an in-place reload is the live slot (as the result itself stays the live result). */
	public function adoptFrom(other:SlotHandle):Void {
		container = other.container;
		data = other.data;
		incrementalContext = other.incrementalContext;
		siteNode = other.siteNode;
		disposed = other.disposed;
		defaultChildren = other.defaultChildren;
		currentContent = other.currentContent;
		contentRoot = other.contentRoot;
		contentTarget = other.contentTarget;
		hasParameters = other.hasParameters;
		ir = other.ir;
	}
	#end

	public function setContent(obj:h2d.Object):Void {
		if (disposed)
			throw BuilderError.of('Slot disposed — enclosing subtree was rebuilt', "slot_disposed");
		if (obj == null)
			throw BuilderError.of('SlotHandle.setContent received null — use clear() to empty the slot', "slot_null_content");
		clear();
		if (contentTarget != null) {
			currentContent = obj;
			contentTarget.addChild(obj);
		} else if (hasParameters && contentRoot != null) {
			currentContent = obj;
			contentRoot.addChild(obj);
		} else {
			for (child in defaultChildren)
				child.visible = false;
			currentContent = obj;
			container.addChild(obj);
		}
	}

	public function clear():Void {
		if (disposed)
			throw BuilderError.of('Slot disposed — enclosing subtree was rebuilt', "slot_disposed");
		if (currentContent != null) {
			if (contentTarget != null) {
				contentTarget.removeChild(currentContent);
			} else if (hasParameters && contentRoot != null) {
				contentRoot.removeChild(currentContent);
			} else {
				container.removeChild(currentContent);
			}
			currentContent = null;
		}
		if (!hasParameters && contentTarget == null) {
			for (child in defaultChildren)
				child.visible = true;
		}
	}

	public function getContent():Null<h2d.Object> {
		if (disposed)
			throw BuilderError.of('Slot disposed — enclosing subtree was rebuilt', "slot_disposed");
		return currentContent;
	}

	public function isEmpty():Bool {
		if (disposed)
			throw BuilderError.of('Slot disposed — enclosing subtree was rebuilt', "slot_disposed");
		return currentContent == null;
	}

	public function isOccupied():Bool {
		if (disposed)
			throw BuilderError.of('Slot disposed — enclosing subtree was rebuilt', "slot_disposed");
		return currentContent != null;
	}

	public function setParameter(name:String, value:Dynamic):Void {
		if (disposed)
			throw BuilderError.of('Slot disposed — enclosing subtree was rebuilt', "slot_disposed");
		if (incrementalContext == null)
			throw BuilderError.of('Slot has no parameters', "slot_no_parameters");
		incrementalContext.setParameter(name, value);
	}

	public function getScreenBounds():h2d.col.Bounds {
		return container.getBounds();
	}

	/** Interactives declared inside the parameterized slot's decoration body. Returns a fresh
	 *  copy each call so callers can iterate safely while the slot rebuilds. Empty for slots
	 *  built via the runtime BuilderResult path (decoration registrations live on the parent
	 *  BuilderResult there). */
	public function getInteractives():Array<bh.base.MAObject> {
		if (ir == null) return [];
		return ir.interactives.copy();
	}

	/** Named element declared inside the parameterized slot's decoration body, as
	 *  `BuilderResult.getUpdatable` finds one: a `BuilderError` when there is none (API-4; `hasUpdatable`
	 *  asks), and on a slot with no per-slot names (the runtime BuilderResult path). */
	public function getUpdatable(name:String, ?index:Null<Int>, ?indexY:Null<Int>):h2d.Object {
		final found = findUpdatable(name, index, indexY);
		if (found == null)
			throw BuilderError.of('Name "' + slotNameKey(name, index, indexY) + '" not found in the slot');
		return found;
	}

	/** Whether `getUpdatable` finds the name; never throws. */
	public function hasUpdatable(name:String, ?index:Null<Int>, ?indexY:Null<Int>):Bool {
		return findUpdatable(name, index, indexY) != null;
	}

	static function slotNameKey(name:String, index:Null<Int>, indexY:Null<Int>):String {
		return if (indexY != null) '$name $index $indexY' else if (index != null) '$name $index' else name;
	}

	function findUpdatable(name:String, index:Null<Int>, indexY:Null<Int>):Null<h2d.Object> {
		if (ir == null) return null;
		final arr = ir.names.get(slotNameKey(name, index, indexY));
		if (arr == null || arr.length == 0) return null;
		return MultiAnimParser.toh2dObject(arr[0].object);
	}
}

@:nullSafety
@:structInit
class BuilderResult implements bh.multianim.LiveProgrammable {
	public var object:Object;
	public var name:String;
	public var names:Map<String, Array<NamedBuildResult>>;
	public var interactives:Array<MAObject>;
	public var layouts:Map<String, MultiAnimLayouts>;
	public var palettes:Map<String, Palette>;
	public var rootSettings:BuilderResolvedSettings;
	public var gridCoordinateSystem:Null<GridCoordinateSystem>;
	public var hexCoordinateSystem:Null<HexCoordinateSystem>;
	public var slots:Array<{key:SlotKey, handle:SlotHandle}>;
	/** Per-writer dynamicRef storage. Each unnamed `dynamicRef(X)` site appends to the array under
	 *  key X; each `#name dynamicRef(...)` site is the sole writer under its explicit key. Collision
	 *  = `arr.length > 1` for unnamed keys — `getDynamicRef(key)` throws to force `#name`
	 *  disambiguation. Cleanup paths (SWITCH/REPEAT arm flips, $param-driven name renames) splice
	 *  the destroyed writer's entry so cardinality stays in sync with the live scene graph. */
	public var dynamicRefs:Map<String, Array<BuilderResult>>;
	public var incrementalContext:Null<IncrementalUpdateContext>;
	public var htmlTextsWithLinks:Null<Array<h2d.HtmlText>>;
	/** A dynamicRef child: the site node that placed it, and whether its explicit #name is shared
	 *  with sites in mutually exclusive arms (getDynamicRef then answers with the shown one). */
	public var siteNode:Null<Node> = null;
	public var exclusiveSite:Bool = false;
	#if MULTIANIM_DEV
	public var reloadable:Bool = true;
	public var reloadHandle:Null<bh.multianim.dev.HotReload.ReloadableHandle> = null;
	public var onReload:Null<(BuilderResult, bh.multianim.dev.HotReload.ReloadReport) -> Void> = null;
	// Stored for hot reload: allows rebuilding with same callback/placeholderObjects
	// even when original build was not incremental.
	public var devBuilderParams:Null<BuilderParameters> = null;
	// Captured placeholder objects for hot reload reuse
	public var devCapturedPlaceholders:Array<{name:String, index:Null<Int>, object:h2d.Object}> = [];
	// Root properties the builder set on `object` (see MultiAnimBuilder.builderRootProps). Emptied once
	// hot reload has nested a rebuilt root inside `object`, which is then a plain container.
	public var devBuilderRootProps:Array<String> = [];

	// Adopt internals from another result, keeping this instance as the stable reference.
	// The scene graph object is swapped via SceneSwapper (caller responsibility). Rebuild listeners
	// registered on this result (screen interactive sync, card-hand resync) move to the adopted
	// context — the caller fires them once the swap is complete.
	public function adoptFrom(other:BuilderResult):Void {
		// Preserve TweenManager reference across hot reload
		final prevTweenManager = if (this.incrementalContext != null) this.incrementalContext.tweenManager else null;
		final prevContext = this.incrementalContext;
		final prevSlots = this.slots;
		final prevDynamicRefs = this.dynamicRefs;
		this.object = other.object;
		this.name = other.name;
		this.names = other.names;
		this.interactives = other.interactives;
		this.layouts = other.layouts;
		this.palettes = other.palettes;
		this.rootSettings = other.rootSettings;
		this.gridCoordinateSystem = other.gridCoordinateSystem;
		this.hexCoordinateSystem = other.hexCoordinateSystem;
		this.slots = other.slots;
		this.dynamicRefs = other.dynamicRefs;
		this.siteNode = other.siteNode;
		this.exclusiveSite = other.exclusiveSite;
		// The slot handles and dynamicRef children the game kept from before stay the live ones:
		// each takes the rebuilt one's internals under the same key and stands in its place
		if (prevSlots != null && this.slots != null)
			for (i in 0...this.slots.length) {
				final entry = this.slots[i];
				for (prev in prevSlots)
					if (prev.handle != entry.handle && Type.enumEq(prev.key, entry.key)) {
						prev.handle.adoptFrom(entry.handle);
						this.slots[i] = {key: entry.key, handle: prev.handle};
						break;
					}
			}
		if (prevDynamicRefs != null && this.dynamicRefs != null)
			for (key => arr in this.dynamicRefs) {
				final prevArr = prevDynamicRefs.get(key);
				if (prevArr == null) continue;
				final pairs = pairSites([for (r in prevArr) sitePathOf(r)], [for (r in arr) sitePathOf(r)]);
				for (i in 0...arr.length) {
					final j = pairs[i];
					if (j < 0 || prevArr[j] == arr[i]) continue;
					final kept = prevArr[j];
					final fresh = arr[i];
					// The rebuilt child's reload handle goes to the kept one; the kept one's own is
					// dropped (its old tree is gone)
					final keptHandle = kept.reloadHandle;
					final freshHandle = fresh.reloadHandle;
					kept.adoptFrom(fresh);
					if (freshHandle != null) freshHandle.result = kept;
					if (keptHandle != null && keptHandle != freshHandle) keptHandle.registry.unregister(keptHandle);
					kept.reloadHandle = freshHandle;
					arr[i] = kept;
				}
			}
		this.incrementalContext = other.incrementalContext;
		this.htmlTextsWithLinks = other.htmlTextsWithLinks;
		this.devBuilderParams = other.devBuilderParams;
		this.devCapturedPlaceholders = other.devCapturedPlaceholders;
		// Re-inject TweenManager into the new incremental context, its dynamicRef children and its
		// parameterized slots (the rebuilt ones were made with no manager of their own)
		if (prevTweenManager != null && this.incrementalContext != null)
			this.setTweenManager(prevTweenManager);
		final nextContext = this.incrementalContext;
		if (prevContext != null && nextContext != null && prevContext != nextContext) {
			prevContext.moveRebuildListenersTo(nextContext);
			// A dynamicRef child rebuilt on its own (its imported file reloaded): its host forwards on
			nextContext.replaceChildContext(prevContext);
		}
	}

	/** Where a dynamicRef child's site sits in its programmable: the child indices from the root,
	 *  the same in two parses of one text. Null for a result placed by no site. */
	@:nullSafety(Off)
	public static function sitePathOf(r:BuilderResult):Null<String> {
		var node = r.siteNode;
		if (node == null) return null;
		var path = "";
		while (node.parent != null) {
			final p = node.parent;
			path = p.children.indexOf(node) + "/" + path;
			node = p;
		}
		return path;
	}

	/** Which old child each new child under one dynamicRef key stands for (-1: none). One site under
	 *  the key on each side (a named site, or the iterations of an unnamed one in a repeat): by
	 *  position, even where an edit moved the site. Several (one #name in exclusive arms, of which
	 *  only the shown ones are built): by site, then in order among the children of a site. */
	public static function pairSites(prev:Array<Null<String>>, fresh:Array<Null<String>>):Array<Int> {
		function oneSite(sites:Array<Null<String>>):Bool {
			for (s in sites)
				if (s != sites[0]) return false;
			return true;
		}
		if (oneSite(prev) && oneSite(fresh))
			return [for (i in 0...fresh.length) i < prev.length ? i : -1];
		final used = [for (_ in prev) false];
		final out:Array<Int> = [];
		for (s in fresh) {
			var found = -1;
			for (j in 0...prev.length)
				if (!used[j] && prev[j] == s) {
					found = j;
					break;
				}
			if (found >= 0) used[found] = true;
			out.push(found);
		}
		return out;
	}

	/** Run the rebuild listeners once, after hot reload replaced this result's internals wholesale. */
	public function fireRebuildListeners():Void {
		final ctx = incrementalContext;
		if (ctx != null)
			ctx.fireRebuildListeners();
	}
	#end

	public function setTweenManager(tm:TweenManager):Void {
		if (incrementalContext == null)
			throw BuilderError.of('setTweenManager requires incremental mode');
		incrementalContext.setTweenManager(tm);
		// Transitions inside dynamicRef children and parameterized slots run on their own
		// contexts: they animate with the same manager (a child from an imported file's builder,
		// or one built before this call, never got one).
		for (arr in dynamicRefs)
			for (r in arr)
				if (r.incrementalContext != null)
					r.setTweenManager(tm);
		for (s in slots) {
			final slotCtx = s.handle.incrementalContext;
			if (slotCtx != null)
				slotCtx.setTweenManager(tm);
		}
	}

	/** `UIInteractiveSource` implementation — returns the tracked interactives that are currently
	 *  attached to this result's root. A runtime-builder conditional arm (`@(open=>true)`) eagerly
	 *  builds its interactive and detaches the arm's subtree (`removeChild`) when hidden, but the
	 *  registration stays in the static list. Returning detached ones would leave ghost click targets
	 *  at stale coords — the screen's `syncInteractivesFrom` diff drops their wrappers once they
	 *  disappear here. The reachability walk (not just `o.parent != null`) also catches interactives
	 *  nested below the detached arm root, e.g. `@(open=>true) { layers() { interactive } }`, whose
	 *  immediate parent stays non-null. Matches codegen, whose `getInteractives()` walks the live
	 *  scene graph. The fresh array also protects callers from mutations during structural rebuilds.
	 *
	 *  A programmable placed by `dynamicRef` keeps its own result (in `dynamicRefs`), where its
	 *  interactives are registered and where an inner rebuild updates them; they are listed here
	 *  through that result, so the screen registers a key placed by dynamicRef like one declared
	 *  inline. A template swap replaces the entry, and an entry whose root is detached (its arm
	 *  hidden) is skipped like a detached interactive. */
	public function getInteractives():Array<bh.base.MAObject> {
		final out = [for (o in interactives) if (isAttachedToRoot(o)) o];
		for (arr in dynamicRefs)
			for (r in arr)
				if (r.object != null && isAttachedToRoot(r.object))
					for (o in r.getInteractives())
						out.push(o);
		// what the `view3d(…)` and `model3d(…)` elements under the root show: the `interactive` lines of
		// their 3D things, which each view gives its pointer layer itself (generated code finds them by
		// its walk). Looked for only when a view has made such a layer.
		if (bh.ui.UIInteractives3D.made > 0 && object != null)
			bh.ui.UIInteractives3D.collectUnder(object, out);
		return out;
	}

	/** True when walking `o`'s parent chain reaches this result's root `object` — i.e. the interactive
	 *  is still connected to the live subtree rather than dangling under a detached conditional arm. */
	inline function isAttachedToRoot(o:h2d.Object):Bool {
		var n:Null<h2d.Object> = o;
		var attached = false;
		while (n != null) {
			if (n == object) { attached = true; break; }
			n = n.parent;
		}
		return attached;
	}

	/** `UIInteractiveSource` — true when this BuilderResult was built with `incremental: true`.
	 *  Static snapshots return false and cannot service rebuild listeners or `setParameter`. */
	public var isIncremental(get, never):Bool;
	inline function get_isIncremental():Bool return incrementalContext != null;

	/** `UIInteractiveSource` — register a listener fired after each rebuild cycle (parameter change
	 *  processed). Use to resync external state — e.g. screen-side wrapper maps after a `@switch`
	 *  arm flip. Throws on non-incremental results: callers must gate with `isIncremental` so that
	 *  the mismatch surfaces at wiring time instead of letting dependent `setParameter` calls blow
	 *  up later. */
	public function addRebuildListener(fn:Void -> Void):Void {
		if (incrementalContext == null)
			throw BuilderError.of('addRebuildListener requires incremental mode — gate on `isIncremental` or pass incremental:true to buildWithParameters');
		incrementalContext.addRebuildListener(fn);
	}

	/** Remove a previously-added rebuild listener. Throws on non-incremental (symmetric with
	 *  `addRebuildListener`). */
	public function removeRebuildListener(fn:Void -> Void):Void {
		if (incrementalContext == null)
			throw BuilderError.of('removeRebuildListener requires incremental mode');
		incrementalContext.removeRebuildListener(fn);
	}

	public function setParameter(name:String, value:Dynamic):Void {
		if (incrementalContext == null)
			throw BuilderError.of('setParameter requires incremental mode — pass incremental:true to buildWithParameters');
		incrementalContext.setParameter(name, value);
	}

	/** True when the underlying programmable declares a parameter named `name`. Used by
	 *  UI widgets that opportunistically drive a `disabled:bool` companion of `status` —
	 *  templates that only model `status` (with a `disabled` enum value) should not crash
	 *  on `setParameter("disabled", ...)`. Returns false for non-incremental results. */
	public function hasParameter(name:String):Bool {
		if (incrementalContext == null) return false;
		return incrementalContext.hasParameter(name);
	}

	/** UIInteractiveSource: `name` is declared and an enum's value (by name or index) is one of its
	 *  values; any other kind's value is setParameter's to check. False for non-incremental results. */
	public function acceptsParameterValue(name:String, value:Dynamic):Bool {
		if (incrementalContext == null) return false;
		return incrementalContext.acceptsParameterValue(name, value);
	}

	public function beginUpdate():Void {
		if (incrementalContext == null)
			throw BuilderError.of('beginUpdate requires incremental mode');
		incrementalContext.beginUpdate();
	}

	public function endUpdate():Void {
		if (incrementalContext == null)
			throw BuilderError.of('endUpdate requires incremental mode');
		incrementalContext.endUpdate();
	}

	/** True when a batch is currently open on this result's incremental context
	 *  (between `beginUpdate()` and `endUpdate()`). Returns false for non-
	 *  incremental results. Callers like `HotReload.restoreParams` use this to
	 *  decide whether to open their own batch or piggyback on an in-progress one
	 *  — opening a nested batch throws `nested_begin_update`. */
	public var batchMode(get, never):Bool;

	inline function get_batchMode():Bool {
		return incrementalContext != null && incrementalContext.batchMode;
	}

	public function getNodeSettings(elementName:String):ResolvedSettings {
		final results = names[elementName];
		if (results == null || results.length != 1)
			throw BuilderError.of('Could not get single node for name $elementName');
		final settings = results[0].settings;
		if (settings == null)
			throw BuilderError.of('no settings specified for $elementName');
		return settings;
	}

	public function getSingleItemByName(name:String):NamedBuildResult {
		var items = this.names[name];
		if (items == null)
			throw BuilderError.of('builder result name $name not found');
		if (items.length != 1)
			throw BuilderError.of('builder result name $name expected single item but got ' + items.length);
		return items[0];
	}

	public function getUpdatable(name) {
		final namesArray = names[name];
		if (namesArray == null)
			throw BuilderError.of('Name $name not found in BuilderResult');
		return new Updatable(namesArray);
	}

	/** The object of `#name` that is drawn now: visible, under this result's root. A name given in
	 *  several `@(…)` arms has one object an arm; an arm that does not match is taken out of the
	 *  scene graph (not hidden), so its object still answers `getBounds()` in its own space. A
	 *  widget that hit-tests a named element (a slider's `#start`, a scrollbar's `#thumb`) asks
	 *  for the drawn one. Null when the name is unknown or no arm of it is drawn, and for an element
	 *  the game hid itself (`visible = false` on it or a parent): take such an element once, after the
	 *  build, and keep it, not by this every frame. */
	public function getNamedDrawn(name:String, ?index:Null<Int>, ?indexY:Null<Int>):Null<h2d.Object> {
		final items = names.get(bh.multianim.LiveProgrammable.LiveProgrammableTools.namedKey(name, index, indexY));
		if (items == null)
			return null;
		for (item in items) {
			final obj = item.getBuiltHeapsObject().toh2dObject();
			if (obj != null && bh.multianim.LiveProgrammable.LiveProgrammableTools.isDrawnUnder(obj, object))
				return obj;
		}
		return null;
	}

	// ---- LiveProgrammable: what a tool sees of this result, the same as of a codegen instance ----

	public function getRoot():h2d.Object
		return object;

	public function getProgrammableName():String
		return name;

	public function getNamedKeys():Array<String> {
		return [for (key in names.keys()) key];
	}

	public function getSlotEntries():Array<{key:SlotKey, handle:SlotHandle}> {
		return slots == null ? [] : slots.copy();
	}

	public function getDynamicRefKeys():Array<String> {
		if (dynamicRefs == null)
			return [];
		return [for (key => arr in dynamicRefs) if (arr.length > 0) key];
	}

	public function getDynamicRefResults():Array<BuilderResult> {
		final out:Array<BuilderResult> = [];
		if (dynamicRefs != null)
			for (arr in dynamicRefs)
				for (r in arr)
					out.push(r);
		return out;
	}

	public function getParameterValues():Map<String, Dynamic> {
		final out = new Map<String, Dynamic>();
		final ctx = incrementalContext;
		if (ctx == null)
			return out;
		for (paramName => resolved in ctx.snapshotParams()) {
			final val = bh.multianim.LiveProgrammable.LiveProgrammableTools.resolvedToDynamic(resolved);
			if (val != null)
				out.set(paramName, val);
		}
		return out;
	}

	public function hasName(name:String):Bool {
		return names.exists(name);
	}

	public function hasNameByIndex(name:String, index:Int):Bool {
		return names.exists('$name $index');
	}

	public function getUpdatableByIndex(name:String, index:Int):Updatable {
		return getUpdatable('$name $index');
	}

	/** The 3D view of `#name view3d(…)` (of several `@()` arms the one drawn): its `scene`, its `s3d`, its
	 *  `pointer` and `pins`. Throws when the name is unknown or is no `view3d`. */
	public function getView3D(name:String, ?index:Null<Int>, ?indexY:Null<Int>):bh.ui.View3D {
		final key = bh.multianim.LiveProgrammable.LiveProgrammableTools.namedKey(name, index, indexY);
		final items = names.get(key);
		if (items == null || items.length == 0)
			throw BuilderError.of('Name "$key" not found in BuilderResult', "view3d");
		final view = bh.ui.View3D.drawnOf([for (i in items) i.getBuiltHeapsObject().toh2dObject()], object);
		if (view == null)
			throw BuilderError.of('"$key" is no view3d element', "view3d");
		return view;
	}

	/** The thing of `#name model3d(…)` (of several `@()` arms the one drawn): its `thing`, its `programmable`,
	 *  its `turn`, `tilt`, `roll` and `pitch`. Throws when the name is unknown or is no `model3d`. */
	public function getModel3D(name:String, ?index:Null<Int>, ?indexY:Null<Int>):bh.ui.ModelView3D {
		final key = bh.multianim.LiveProgrammable.LiveProgrammableTools.namedKey(name, index, indexY);
		final items = names.get(key);
		if (items == null || items.length == 0)
			throw BuilderError.of('Name "$key" not found in BuilderResult', "model3d");
		final view = MultiAnimBuilder.asModelView3D(bh.ui.View3D.drawnOf([for (i in items) i.getBuiltHeapsObject().toh2dObject()], object));
		if (view == null)
			throw BuilderError.of('"$key" is no model3d element', "model3d");
		return view;
	}

	/** Whether `getModel3D` finds the name; never throws. */
	public function hasModel3D(name:String, ?index:Null<Int>, ?indexY:Null<Int>):Bool {
		final items = names.get(bh.multianim.LiveProgrammable.LiveProgrammableTools.namedKey(name, index, indexY));
		return items != null && MultiAnimBuilder.asModelView3D(bh.ui.View3D.drawnOf([for (i in items) i.getBuiltHeapsObject().toh2dObject()], object)) != null;
	}

	/** Whether `getView3D` finds the name; never throws. */
	public function hasView3D(name:String, ?index:Null<Int>, ?indexY:Null<Int>):Bool {
		final items = names.get(bh.multianim.LiveProgrammable.LiveProgrammableTools.namedKey(name, index, indexY));
		return items != null && bh.ui.View3D.drawnOf([for (i in items) i.getBuiltHeapsObject().toh2dObject()], object) != null;
	}

	/** The integration point's element of `#name ext …` (of several `@()` arms the one drawn): its `handle` is the
	 *  library's own object, for game code. Null when its point is not installed (a marked box). Throws when the name
	 *  is unknown or is no `ext`. */
	public function getExt(name:String):Null<ExtElement> {
		return extNamed(name);
	}

	/** `getExt` of `#name[$i] ext …`, the element of iteration `index`; of `#name[$x, $y] ext …` that of `index`,
	 *  `indexY`. */
	public function getExtByIndex(name:String, index:Int, ?indexY:Null<Int>):Null<ExtElement> {
		return extNamed(bh.multianim.LiveProgrammable.LiveProgrammableTools.namedKey(name, index, indexY));
	}

	function extNamed(key:String):Null<ExtElement> {
		final items = names.get(key);
		if (items == null || items.length == 0)
			throw BuilderError.of('Name "$key" not found in BuilderResult', "ext");
		final host = Extensions.hostOf([for (i in items) i.getBuiltHeapsObject().toh2dObject()], object);
		if (host == null)
			throw BuilderError.of('"$key" is no ext element', "ext");
		return host.element;
	}

	/** Existence check companion to `getSlot`. Returns false (never throws) when no slots
	 *  block exists, when the name is unknown, or when the requested kind/index doesn't
	 *  match a present slot. Lets callers query indexed slots whose iteration may have
	 *  been dropped by a `repeatable` shrinking under `setParameter` without wrapping
	 *  `getSlot` in try/catch. */
	public function hasSlot(name:String, ?index:Null<Int>, ?indexY:Null<Int>):Bool {
		if (slots == null) return false;
		for (entry in slots) {
			final match = switch entry.key {
				case Named(n): index == null && indexY == null && n == name;
				case Indexed(n, i): index != null && indexY == null && n == name && i == index;
				case Indexed2D(n, ix, iy): index != null && indexY != null && n == name && ix == index && iy == indexY;
			};
			if (match) return true;
		}
		return false;
	}

	/** Existence check companion to `getDynamicRef`. Returns false (never throws) when
	 *  the result has no dynamicRefs at all or when the name is unknown. Reports presence
	 *  in the dynamicRefs map only — `getDynamicRef` may still throw at the call site if
	 *  multiple unnamed sites collide on the same key (i.e. `arr.length > 1`). */
	public function hasDynamicRef(name:String):Bool {
		if (dynamicRefs == null) return false;
		final arr = dynamicRefs.get(name);
		return arr != null && arr.length > 0;
	}

	public function getDynamicRef(name:String):BuilderResult {
		if (dynamicRefs == null)
			throw BuilderError.of('No dynamicRefs in BuilderResult');
		final arr = dynamicRefs.get(name);
		if (arr == null || arr.length == 0)
			throw BuilderError.of('DynamicRef "$name" not found in BuilderResult');
		if (arr.length > 1) {
			// One explicit #name in mutually exclusive arms: the shown arm's ref answers
			var allExclusive = true;
			for (r in arr)
				if (!r.exclusiveSite) {
					allExclusive = false;
					break;
				}
			if (allExclusive) {
				for (r in arr)
					if (isAttachedToRoot(r.object)) return r;
				return arr[0];
			}
			throw BuilderError.of("getDynamicRef(\"" + name + "\"): " + arr.length + " unnamed dynamicRef sites collide on this key — use #name dynamicRef(...) or #name[$i] dynamicRef(...) to disambiguate, then fetch each by its explicit name.");
		}
		return arr[0];
	}

	/** Convenience for indexed `#name[$i] dynamicRef(...)` — resolves the `"name idx"` key the
	 *  builder stores per repeatable iteration. Mirrors getUpdatableByIndex. */
	public function getDynamicRefByIndex(name:String, index:Int):BuilderResult {
		return getDynamicRef('$name $index');
	}

	public function getSlot(name:String, ?index:Null<Int>, ?indexY:Null<Int>):SlotHandle {
		if (slots == null)
			throw BuilderError.of('No slots in BuilderResult');
		// Determine what kind of slot this is
		var is1DIndexed = false;
		var is2DIndexed = false;
		for (entry in slots) {
			switch entry.key {
				case Indexed(n, _) if (n == name):
					is1DIndexed = true;
					break;
				case Indexed2D(n, _, _) if (n == name):
					is2DIndexed = true;
					break;
				default:
			}
		}
		if (is2DIndexed) {
			if (index == null || indexY == null)
				throw BuilderError.of('Slot "$name" is 2D-indexed — use getSlot("$name", x, y)');
			final found = shownSlot(name, index, indexY);
			if (found != null) return found;
			throw BuilderError.of('Slot "$name" index ($index, $indexY) not found');
		} else if (is1DIndexed) {
			if (index == null)
				throw BuilderError.of('Slot "$name" is indexed — use getSlot("$name", index)');
			final found = shownSlot(name, index, null);
			if (found != null) return found;
			throw BuilderError.of('Slot "$name" index $index not found');
		} else {
			if (index != null)
				throw BuilderError.of('Slot "$name" is not indexed — use getSlot("$name") without index');
			final found = shownSlot(name, null, null);
			if (found != null) return found;
			throw BuilderError.of('Slot "$name" not found in BuilderResult');
		}
	}

	/** The slot under that key: of several (one name in mutually exclusive arms), the one drawn
	 *  under this result's root, else the first. Null when none. */
	function shownSlot(name:String, index:Null<Int>, indexY:Null<Int>):Null<SlotHandle> {
		var first:Null<SlotHandle> = null;
		for (entry in slots) {
			final match = switch entry.key {
				case Named(n): index == null && indexY == null && n == name;
				case Indexed(n, i): index != null && indexY == null && n == name && i == index;
				case Indexed2D(n, ix, iy): index != null && indexY != null && n == name && ix == index && iy == indexY;
			};
			if (!match) continue;
			if (isAttachedToRoot(entry.handle.container)) return entry.handle;
			if (first == null) first = entry.handle;
		}
		return first;
	}
}

@:nullSafety
enum CallbackRequest {
	Name(name:String); // called when used in expression
	NameWithIndex(name:String, index:Int); // called when used in expression
	Placeholder(name:String); // called when used in placeholder
	PlaceholderWithIndex(name:String, index:Int); // when used in placeholder
}

@:nullSafety
enum CallbackResult {
	CBRInteger(val:Int);
	CBRFloat(val:Float);
	CBRString(val:String);
	CBRObject(val:h2d.Object);
	CBRNoResult; // for default behaviors, e.g. for example of PLACEHOLDER
}

@:nullSafety
enum PlaceholderValues {
	PVObject(obj:h2d.Object);
	PVFactory(factoryMethod:ResolvedSettings->h2d.Object);
	/** Higher-order component (e.g. Grid). Factory returns scene graph object, component holds the typed reference. */
	PVComponent(factoryMethod:ResolvedSettings->h2d.Object, component:Dynamic);
}

@:nullSafety
typedef BuilderParameters = {
	var ?callback:BuilderCallbackFunction;
	var ?placeholderObjects:Map<String, PlaceholderValues>;
	var ?scene:h2d.Scene;
}

@:nullSafety
private enum InternalBuildMode {
	RootMode;
	ObjectMode(current:h2d.Object);
	LayersMode(current:h2d.Layers);
	TileGroupMode(tg:h2d.TileGroup);
}

/** Resolved iterator state for one axis of a REPEAT2D. Re-resolved by the
 *  incremental rebuild closure so param-dependent values stay current. */
@:nullSafety
private typedef Repeat2DAxis = {
	count:Int,
	dx:Int,
	dy:Int,
	layoutName:Null<String>,
	arrayIterator:Array<String>,
	valueVariableName:Null<String>,
	rangeStart:Int,
	rangeStep:Int,
	isRange:Bool
}

@:nullSafety
typedef BuilderCallbackFunction = CallbackRequest->CallbackResult;

@:nullSafety
private typedef InternalBuilderResults = {
	names:Map<String, Array<NamedBuildResult>>,
	interactives:Array<MAObject>,
	slots:Array<{key:SlotKey, handle:SlotHandle}>,
	/** Per-writer dynamicRef storage. Each unnamed `dynamicRef(X)` site appends to the array under
	 *  key X; each `#name dynamicRef(...)` site is the sole writer under its explicit key (build
	 *  rejects duplicate explicit names). Collision = `arr.length > 1` — `getDynamicRef(key)` then
	 *  throws to force `#name` disambiguation. Cleanup paths (SWITCH/REPEAT arm flips) splice
	 *  destroyed entries so the cardinality stays in sync with the live scene graph. */
	dynamicRefs:Map<String, Array<BuilderResult>>,
	htmlTextsWithLinks:Array<h2d.HtmlText>
}

/** A shader of a built `@switch` arm: a node's `filter:` or a ground bitmap's shader, the object it
 *  was built as, and the parameters its values use (set by armInPlaceOf). */
private typedef ArmShader = {node:Node, object:h2d.Object, refs:Null<Array<String>>};

/** An `ext` of a built `@switch` arm: its host, where it is written, the inputs bound to parameters that are no
 *  file (written in place: `ExtHost.write`), and the parameters they use (set by armInPlaceOf). */
private typedef ArmExt = {
	node:Node,
	host:ExtHost,
	ctx:ExtContext,
	inputs:Array<{def:ShaderParamInfo, arg:ExtArg}>,
	refs:Null<Array<String>>
};

/** What is noted while a `@switch` arm is built, for armInPlaceOf. */
private typedef ArmRecorded = {shaders:Array<ArmShader>, exts:Array<ArmExt>};

/** What of a built `@switch` arm a parameter change sets in place instead of building the arm again:
 *  its shaders and its exts' inputs, and the parameters nothing else in the arm uses. */
private typedef ArmInPlace = {shaders:Array<ArmShader>, exts:Array<ArmExt>, params:Array<String>};

/** Persistent sink for results produced inside a lazily/runtime-built subtree — a @switch arm
 *  (one instance per switch ordinal) or a param-dependent repeatable body (one instance per
 *  repeat). Passed to rebuildSwitchArmByOrdinal / buildSingleNodeWithParams so indexed names,
 *  slots, interactives, and dynamicRefs declared inside the subtree remain addressable after the
 *  initial build and after a rebuild (arm swap / repeat count change). */
@:nullSafety
class SwitchArmResults {
	@:allow(bh.multianim.MultiAnimBuilder)
	var ir:InternalBuilderResults;

	/** A `@switch` arm's shaders a change sets in place (null for a repeat body, or an arm with none) */
	@:allow(bh.multianim.MultiAnimBuilder)
	var inPlace:Null<ArmInPlace> = null;

	/** The codegen instance's rebuild listeners: what a dynamicRef or parameterized slot built in the
	 *  arm or body runs when it rebuilds on its own (it has no enclosing context to tell). */
	public final onChildRebuilt:Null<Void -> Void>;

	/** The codegen instance's tween manager (its `setTweenManager`): what a dynamicRef or parameterized
	 *  slot built in the arm or body animates its transitions with, over the builder's own. */
	public var tweenManager:Null<TweenManager> = null;

	public function new(?onChildRebuilt:Void -> Void) {
		ir = {names: new Map(), interactives: [], slots: [], dynamicRefs: new Map(), htmlTextsWithLinks: []};
		this.onChildRebuilt = onChildRebuilt;
	}

	/** True when a change of `param` only sets the arm's shaders in place (`setSwitchArmInPlace`),
	 *  so generated code asks before it builds the arm again. */
	public function setsInPlace(param:String):Bool {
		final arm = inPlace;
		return arm != null && arm.params.indexOf(param) >= 0;
	}

	// The find* lookups answer null for a name this sink does not hold: the generated instance asks
	// its sinks in turn, and its own get* throws when none has it (API-4)

	public function findUpdatable(name:String):Null<h2d.Object> {
		final arr = ir.names.get(name);
		if (arr == null || arr.length == 0) return null;
		return MultiAnimParser.toh2dObject(arr[0].object);
	}

	public function findUpdatableByIndex(name:String, index:Int):Null<h2d.Object> {
		return findUpdatable('$name $index');
	}

	public function findUpdatable2D(name:String, x:Int, y:Int):Null<h2d.Object> {
		return findUpdatable('$name $x $y');
	}

	/** Every object built under a names-map key (one per `@()` arm that declares the name), for
	 *  `LiveProgrammable.getNamedDrawn` to pick the drawn one from. Empty when the key is unknown. */
	public function namedObjects(key:String):Array<h2d.Object> {
		final arr = ir.names.get(key);
		if (arr == null)
			return [];
		return [for (n in arr) { final o = MultiAnimParser.toh2dObject(n.object); if (o != null) o; }];
	}

	public function findSlot(name:String, ?index:Null<Int>, ?indexY:Null<Int>):Null<SlotHandle> {
		for (entry in ir.slots) {
			final match = switch entry.key {
				case Named(n): index == null && indexY == null && n == name;
				case Indexed(n, i): index != null && indexY == null && n == name && i == index;
				case Indexed2D(n, ix, iy): index != null && indexY != null && n == name && ix == index && iy == indexY;
			};
			if (match) return entry.handle;
		}
		return null;
	}

	/** Existence companion to `findSlot` — never throws. Mirrors BuilderResult.hasSlot so the
	 *  codegen instance dispatcher can consult this sink without risking a throw on a miss. */
	public function hasSlot(name:String, ?index:Null<Int>, ?indexY:Null<Int>):Bool {
		for (entry in ir.slots) {
			final match = switch entry.key {
				case Named(n): index == null && indexY == null && n == name;
				case Indexed(n, i): index != null && indexY == null && n == name && i == index;
				case Indexed2D(n, ix, iy): index != null && indexY != null && n == name && ix == index && iy == indexY;
			};
			if (match) return true;
		}
		return false;
	}

	/** Returns the dynamicRef BuilderResult stored under `name` (key `"name idx"` for indexed
	 *  sites), or null when no such writer exists in this sink. Throws when multiple unnamed sites
	 *  collide on the key — mirrors BuilderResult.getDynamicRef so the disambiguation contract is
	 *  identical whether the dynamicRef lives at the programmable root or inside a runtime-built body. */
	public function findDynamicRef(name:String):Null<BuilderResult> {
		final arr = ir.dynamicRefs.get(name);
		if (arr == null || arr.length == 0) return null;
		if (arr.length > 1)
			throw BuilderError.of("getDynamicRef(\"" + name + "\"): " + arr.length + " unnamed dynamicRef sites collide on this key — use #name dynamicRef(...) or #name[$i] dynamicRef(...) to disambiguate.");
		return arr[0];
	}

	/** Presence-only companion to `findDynamicRef` — never throws (unlike `findDynamicRef`, which
	 *  throws on an unnamed-collision key). Lets the codegen instance hasDynamicRef dispatcher
	 *  consult this sink without risking a throw, matching BuilderResult.hasDynamicRef. */
	public function hasDynamicRef(name:String):Bool {
		final arr = ir.dynamicRefs.get(name);
		return arr != null && arr.length > 0;
	}

	/** Every named-element key this sink holds now (`"name"`, `"name idx"`, `"name ix iy"`). For
	 *  a codegen instance's `LiveProgrammable.getNamedKeys`, which lists what its arms built. */
	public function namedKeys():Array<String> {
		return [for (key in ir.names.keys()) key];
	}

	/** Every slot this sink holds now, for `LiveProgrammable.getSlotEntries`. */
	public function slotEntries():Array<{key:SlotKey, handle:SlotHandle}> {
		return ir.slots.copy();
	}

	/** Every dynamicRef key this sink holds now, for `LiveProgrammable.getDynamicRefKeys`. */
	public function dynamicRefKeys():Array<String> {
		return [for (key => arr in ir.dynamicRefs) if (arr.length > 0) key];
	}

	/** Every dynamicRef child the body built, one per site (sites sharing a key too). */
	public function dynamicRefResults():Array<BuilderResult> {
		final out:Array<BuilderResult> = [];
		for (arr in ir.dynamicRefs)
			for (r in arr)
				out.push(r);
		return out;
	}
}

@:nullSafety
private typedef StoredBuilderState = {
	indexedParams:Map<String, ResolvedIndexParameters>,
	builderParams:BuilderParameters,
	currentNode:Null<Node>,
	incrementalMode:Bool,
	incrementalContext:Null<IncrementalUpdateContext>,
	hostContext:Null<IncrementalUpdateContext>,
	currentInternalResults:Null<InternalBuilderResults>,
}

@:nullSafety

@:allow(bh.multianim.layouts.MultiAnimLayouts)
@:allow(bh.paths.MultiAnimPaths)
@:allow(bh.paths.AnimatedPath)
@:allow(bh.multianim.MultiAnimParser)
@:allow(bh.multianim.ProgrammableBuilder)
@:allow(bh.multianim.IncrementalUpdateContext)
class MultiAnimBuilder {
	/** The loader this builder loads with; code holding only a builder reaches `.anim` files through it (`createAnimSM`). */
	public final resourceLoader:bh.base.ResourceLoader;
	public final sourceName:String;
	var multiParserResult:MultiAnimResult;

	/** 1x1 transparent tile shared across all builders, used as fallback for unresolvable tile params in incremental mode. */
	static var incrementalFallbackTile:Null<h2d.Tile> = null;

	var indexedParams:Map<String, ResolvedIndexParameters> = [];
	var builderParams:BuilderParameters = {};
	var currentNode:Null<Node> = null;
	var stateStack:Array<StoredBuilderState> = [];
	/** Free list of recycled StoredBuilderState records. push variants drain this before
	 *  allocating a fresh `{...}` literal; popBuilderState nulls the reference fields and
	 *  returns the record here. setParameter hits applyUpdates which pushes/pops once per
	 *  call — without the pool, every non-batched UI event (hover, drag, slider tick)
	 *  burns a 6-field anon-struct allocation. */
	var stateStackPool:Array<StoredBuilderState> = [];
	/** Names of programmables currently being resolved by `buildWithParameters`. Used to
	 *  detect circular staticRef/dynamicRef chains (A→A, A→B→A, …) and surface them as a
	 *  structured BuilderError instead of recursing to stack-overflow. Mirrors the
	 *  `resolving` map used by `getCurves()` for the same purpose. */
	var buildingRefs:Array<String> = [];
	/** The `programmable3d`s being built now, the outermost first (`attach` builds one inside another). */
	var building3D:Array<String> = [];

	/** What `measureProgrammable3D` found, by the block's name (and for which block: a file read again has another). */
	var measured3D:Map<String, {def:Programmable3DDef, box:Null<h3d.col.Bounds>}> = [];
	var inlineAtlases:Map<String, IAtlas2> = [];
	/** Resolved tiles per autotile name (index -> tile, null = corner index 0 without a tile).
	 *  Built once per builder so repeated buildAutotile() / generated(autotile()) calls neither
	 *  regenerate demo textures nor redo the blob47 fallback search. Safe to keep for the builder's
	 *  lifetime: multiParserResult never changes (hot reload creates a new builder). */
	// Per autotile index, its tiles: one, or several drawn by turns (`mapping: [15: 7 | 8 | 9]`), each turned as its mapping says
	var autotileTileCache:Map<String, Array<Null<Array<AutotileTile>>>> = [];
	// Per autotile index, beside `autotileTileCache`: the index whose tile it draws, another's where
	// `allowPartialMapping` drew the closest mapped tile for it (`autotileHasPiece`, `autotileCollide`)
	var autotileDrawnCache:Map<String, Array<Int>> = [];
	// An autotile's `collide { }` with the shapes its fallen-back indices take (`autotileCollide`)
	var autotileCollideCache:Map<String, Map<Int, bh.multianim.MultiAnimParser.TileCollide>> = [];
	var incrementalMode:Bool = false;
	/** Set true while iterating a constant-count repeatable body in incremental mode (the loop has
	 *  no settable-param dependency, so `hasIncrementalRepeat` is false but `incrementalMode` stays
	 *  true). Any conditional in such a body references only the loop var, which is bound during
	 *  iteration but absent afterwards. Tracking these as incremental conditionals is wrong: the N
	 *  per-iteration entries collapse onto the single parse-time template `uniqueNodeName`, and the
	 *  later `applyConditionalChains` re-evaluates the condition with the loop var gone, hiding the
	 *  surviving iteration. While set, conditionals are resolved at build time (full-mode filtering)
	 *  and not registered as incremental entries; expression tracking stays active. */
	var suppressConditionalTracking:Bool = false;
	var incrementalContext:Null<IncrementalUpdateContext> = null;
	/** While a `@switch` arm or a param-dependent repeat is built again for a result (no tracking, so
	 *  `incrementalContext` is null): the result's context, which a dynamicRef child or a parameterized
	 *  slot built there takes as its parent (its own rebuilds reach the result's listeners) and whose
	 *  tween manager it animates with, as when the arm was built first. Null otherwise. */
	var hostContext:Null<IncrementalUpdateContext> = null;

	/** While a codegen `@switch` arm or repeat body is built (no context to link to): what a dynamicRef
	 *  or parameterized slot in it runs when it rebuilds on its own (`SwitchArmResults.onChildRebuilt`). */
	var unlinkedRebuilt:Null<Void -> Void> = null;
	/** The same build's instance tween manager (`SwitchArmResults.tweenManager`): the one a dynamicRef or
	 *  parameterized slot in it animates with, as a context's is when there is one to link to. */
	var unlinkedTweens:Null<TweenManager> = null;

	/** The context a dynamicRef child or a parameterized slot built here belongs to: the one being
	 *  built for (tracked or not), else the one an arm or repeat is built again for. */
	inline function linkContext():Null<IncrementalUpdateContext> {
		return incrementalContext != null ? incrementalContext : hostContext;
	}

	/** While a build that is not incremental runs (a staticRef's programmable): the context of the
	 *  result it is built into, which a `view3d` or `model3d` in it tells when its interactives are
	 *  others than before (`tellOfView3D`). Null otherwise. */
	var outerContext:Null<IncrementalUpdateContext> = null;
	/** The same where there is no context: what generated code's instance runs (`unlinkedRebuilt` of
	 *  the arm or repeat body the staticRef is in, or what `ProgrammableBuilder.buildStaticRef` gave). */
	@:allow(bh.multianim.ProgrammableBuilder)
	var outerRebuilt:Null<Void -> Void> = null;
	/** While a `@switch` arm is built for a result that changes later: every node built with a shader
	 *  (a `filter:`, a ground) and every ext with an input bound to parameters, what armInPlaceOf
	 *  picks the arm's own from. Null otherwise. */
	var armShaderSink:Null<ArmRecorded> = null;
	/** Each block (a programmable) to its named exts' feeds, worked out once from the parse (collectExtFeeds). */
	final extFeedsOfBlock:haxe.ds.ObjectMap<Node, Map<String, Array<String>>> = new haxe.ds.ObjectMap();
	/** Set by rebuildDeferredContent immediately before build() on the conditional node of an
	 *  arm that was hidden at build time and is shown now. Its conditional entry (the deferred
	 *  wrapper) is already tracked, so that one build must neither defer it again nor give it a
	 *  second sentinel and entry; its content is built incrementally like an arm shown at build
	 *  time. build() consumes and resets it on entry. */
	var materializingNode:Null<Node> = null;
	// A spliced repeat (FlowSpliceMarker) built by its deferred entry's first show: the repeat
	// fills the marker already in the flow instead of making its own
	var materializingSplice:Null<FlowSpliceMarker> = null;
	// While set, what is built into this object's parent goes right after it (and the anchor moves
	// on to it): a spliced repeat's items between its marker and end, in order
	var spliceAnchor:Null<h2d.Object> = null;
	/** Set by a repeatable immediately before build() on a body child: the offset the repeat adds
	 *  to that child once it is built (the iteration's step or layout point, or the repeat's own
	 *  position when it has no wrapper). build() consumes it so the child's tracked position adds
	 *  it too: a replay (a param it uses, the show of a hidden ancestor) set the position without
	 *  it, collapsing the iterations onto each other. */
	var pendingIterationOffsetX:Float = 0;
	var pendingIterationOffsetY:Float = 0;
	/** Set by the incremental sibling loops immediately before build() on an @else/@default
	 *  arm whose chain position currently LOSES. shouldBuildInFullMode has no single-node
	 *  answer for chain arms (returns true), so without this flag a losing chain arm is
	 *  eagerly built with params that satisfy the preceding arm's guard — evaluating
	 *  expressions with out-of-guard values (div-by-zero, array OOB) where a full build
	 *  (which filters losing arms in resolveConditionalChildren) is fine. build() consumes
	 *  and resets the flag on entry. */
	var pendingChainArmLosing:Bool = false;
	var currentInternalResults:Null<InternalBuilderResults> = null;
	/** When set, automatically injected into IncrementalUpdateContext for transition support. */
	public var tweenManager:Null<TweenManager> = null;
	#if MULTIANIM_DEV
	var devPlaceholderCapture:Array<{name:String, index:Null<Int>, object:h2d.Object}> = [];
	#end

	/** Returns position string for error messages when MULTIANIM_DEV is enabled */
	inline function currentNodePos():String {
		#if MULTIANIM_DEV
		return if (currentNode != null) (' at ' + currentNode.parserPos) else '';
		#else
		return '';
		#end
	}

	/** Constructs a `BuilderError` tagged with the current node (for source
	 *  position) and an optional `code` for programmatic filtering. Prefer
	 *  this over raw `throw 'message' + currentNodePos()` in new code. */
	inline function builderError(message:String, ?code:String):BuilderError
		return new BuilderError(message, currentNode, code);

	/** Like `builderError` but tags an explicit node — use at sites that
	 *  previously did `throw 'msg' + MacroUtils.nodePos(node)` where the node
	 *  in scope is not `currentNode` (e.g. macro-codegen helpers walking a
	 *  passed-in subtree). */
	inline function builderErrorAt(node:Null<Node>, message:String, ?code:String):BuilderError
		return new BuilderError(message, node, code);

	/** A stateanim's `frame:` / `progress:` now: the state machine shows that frame and holds it
	 *  (AnimationSM.seekFrame / seekProgress). After a `play` or a `setState` too, which start it again. */
	function seekStateAnim(sm:AnimationSM, seek:StateAnimSeek):Void {
		switch seek {
			case SAFrame(frame): sm.seekFrame(resolveAsInteger(frame));
			case SAProgress(progress): sm.seekProgress(resolveAsNumber(progress));
		}
	}

	/** A `hide => [...]`: those layers of every state machine in `root` hidden (AnimationSM.hideLayerIn).
	 *  Returns the error, when `strict`, for a name none of them has: `what` (where it is written,
	 *  `stateanim("hero.anim") on line 7`) and what the layers are; null when every name was found, or
	 *  when not strict (a ref built again hides what it now draws). `ofStateAnim`: written on the
	 *  stateanim itself (its .anim's layers), else on a ref (the layers of the stateanims it draws).
	 *  Shared with codegen (ProgrammableBuilder). */
	public static function hideAnimLayers(root:h2d.Object, hidden:HiddenLayers, ofStateAnim:Bool, what:String, strict:Bool):Null<String> {
		var missing:Null<String> = null;
		for (name in hidden.names)
			if (!AnimationSM.hideLayerIn(root, name) && missing == null)
				missing = name;
		if (missing == null || !strict)
			return null;
		final there = AnimationSM.layerNamesIn(root);
		final list = 'hide => [' + hidden.names.join(", ") + ']';
		return if (ofStateAnim)
			there.length == 0 ? '$what: $list: the .anim has no layers (no layers: line), so there is no layer "$missing" to hide; leave hide out'
				: '$what: $list: the .anim has no layer "$missing" (its layers: ' + there.join(", ") + ')';
		else
			there.length == 0 ? '$what: $list: it draws no stateanim with layers, so there is no layer "$missing" to hide; leave hide out'
				: '$what: $list: no stateanim it draws has a layer "$missing" (their layers: ' + there.join(", ") + ')';
	}

	/** A ref's `hide => [...]` on what it built: an error at the ref (`kind`: staticRef or dynamicRef)
	 *  for a layer none of its stateanims has, when `strict`. */
	function hideRefLayers(node:Node, kind:String, reference:String, root:h2d.Object, strict:Bool):Void {
		final hidden:Null<HiddenLayers> = node.hiddenLayers;
		if (hidden == null)
			return;
		final error = hideAnimLayers(root, hidden, false, '$kind($reference) on line ' + hidden.line, strict);
		if (error != null)
			throw builderErrorAt(node, error, "hide_layer");
	}

	/** A dynamicRef's `hide => [...]` on the result it built, and again after each rebuild of the
	 *  result (a `@switch` arm or a repeat of the target may make new state machines). */
	function hideDynamicRefLayers(node:Node, reference:String, result:BuilderResult):Void {
		final hidden:Null<HiddenLayers> = node.hiddenLayers;
		if (hidden == null)
			return;
		hideRefLayers(node, "dynamicRef", reference, result.object, true);
		if (result.isIncremental) {
			final root = result.object;
			final layers:HiddenLayers = hidden;
			result.addRebuildListener(() -> {
				hideAnimLayers(root, layers, false, "", false);
			});
		}
	}

	/** Iteration count of `range(start, end, step)` — `end` exclusive, a negative step counts
	 *  down. Shared with codegen-generated repeat rebuilds. A step of 0 (only reachable through a
	 *  `$param`: the parser rejects a literal 0) throws instead of dividing by zero, which JS
	 *  turns into an endless loop. */
	public static function rangeIterationCount(start:Int, end:Int, step:Int, ?node:Node):Int {
		if (step == 0)
			throw new BuilderError('range step must not be 0', node);
		return Math.ceil((end - start) / step);
	}

	public function toString():String {
		return 'MultiAnimBuilder( multiParserResult: ' + multiParserResult.nodes.keys() + ', indexedParams: $indexedParams, builderParams: $builderParams, currentNode: $currentNode, stateStack: ' + stateStack.length + ' items)';
	}

	private function new(data, resourceLoader, sourceName) {
		this.multiParserResult = data;
		this.resourceLoader = resourceLoader;
		this.sourceName = sourceName;
	}

	public function createElementBuilder(name:String) {
		return new UIElementBuilder(this, name);
	}

	function popBuilderState() {
		final state = stateStack.pop();
		if (state == null)
			throw builderError('builder state stack is empty, sourceName: $sourceName');

		this.indexedParams = state.indexedParams;
		this.builderParams = state.builderParams;
		this.currentNode = state.currentNode;
		this.incrementalMode = state.incrementalMode;
		this.incrementalContext = state.incrementalContext;
		this.hostContext = state.hostContext;
		this.currentInternalResults = state.currentInternalResults;
		// Release reference fields so the pooled record doesn't pin destroyed nodes,
		// contexts, or InternalBuilderResults during long idle periods. indexedParams
		// and builderParams are non-nullable in the typedef and get fully overwritten
		// on the next push, so we leave them alone (next push clobbers them).
		state.currentNode = null;
		state.incrementalContext = null;
		state.hostContext = null;
		state.currentInternalResults = null;
		stateStackPool.push(state);
	}

	// Allocation watchdog for tests. Gated behind MULTIANIM_ALLOC_TRACK so the
	// per-call increment vanishes from production builds; the resetting variant
	// allocates an empty Map + anonymous struct on every call, so the setParameter
	// hot path (one applyUpdates per non-batched UI event) must not invoke it.
	#if MULTIANIM_ALLOC_TRACK
	public static var pushBuilderStateResetCount:Int = 0;
	// Counts fresh `{...}` anon-struct allocations made by pushBuilderStateNoReset
	// (pool miss). The setParameter hot path (one applyUpdates per non-batched UI
	// event) goes through pushBuilderStateNoReset, so steady-state setParameter
	// must allocate zero new states after warm-up.
	public static var pushBuilderStateNoResetAllocCount:Int = 0;
	#end

	function pushBuilderState() {
		final pooled = stateStackPool.length > 0 ? stateStackPool.pop() : null;
		if (pooled != null) {
			pooled.indexedParams = this.indexedParams;
			pooled.builderParams = this.builderParams;
			pooled.currentNode = this.currentNode;
			pooled.incrementalMode = this.incrementalMode;
			pooled.incrementalContext = this.incrementalContext;
			pooled.hostContext = this.hostContext;
			pooled.currentInternalResults = this.currentInternalResults;
			stateStack.push(pooled);
		} else {
			stateStack.push({
				indexedParams: this.indexedParams,
				builderParams: this.builderParams,
				currentNode: this.currentNode,
				incrementalMode: this.incrementalMode,
				incrementalContext: this.incrementalContext,
				hostContext: this.hostContext,
				currentInternalResults: this.currentInternalResults,
			});
		}
		#if MULTIANIM_ALLOC_TRACK
		pushBuilderStateResetCount++;
		#end
		this.indexedParams = [];
		this.builderParams = {};
		this.currentNode = null;
		// A build of its own: no arm or repeat of another result is built again in it
		this.hostContext = null;
	}

	/** Snapshot builder state onto the stack without allocating fresh empty
	 *  indexedParams/builderParams or clearing currentNode. Use when the caller
	 *  immediately overwrites all three fields — saves an empty Map plus
	 *  anonymous-struct allocation per call. The setParameter hot path
	 *  (applyUpdates, fired per non-batched UI event) goes through here. */
	function pushBuilderStateNoReset() {
		final pooled = stateStackPool.length > 0 ? stateStackPool.pop() : null;
		if (pooled != null) {
			pooled.indexedParams = this.indexedParams;
			pooled.builderParams = this.builderParams;
			pooled.currentNode = this.currentNode;
			pooled.incrementalMode = this.incrementalMode;
			pooled.incrementalContext = this.incrementalContext;
			pooled.hostContext = this.hostContext;
			pooled.currentInternalResults = this.currentInternalResults;
			stateStack.push(pooled);
			return;
		}
		#if MULTIANIM_ALLOC_TRACK
		pushBuilderStateNoResetAllocCount++;
		#end
		stateStack.push({
			indexedParams: this.indexedParams,
			builderParams: this.builderParams,
			currentNode: this.currentNode,
			incrementalMode: this.incrementalMode,
			incrementalContext: this.incrementalContext,
			hostContext: this.hostContext,
			currentInternalResults: this.currentInternalResults,
		});
	}

	/** Remove from `ir` any registration whose underlying h2d.Object is `container` itself or a descendant of it.
	 *  Used by SWITCH/REPEAT rebuild closures to drop stale entries from the previous arm/iteration before
	 *  rebuilding into the same container. Must be called BEFORE container.removeChildren() so parent links
	 *  are still intact for the descendant walk. `keepContainer`: what is registered on `container`
	 *  itself stays (it is not rebuilt). */
	private static function removeRegistrationsUnder(ir:InternalBuilderResults, container:h2d.Object, keepContainer:Bool = false):Void {
		// What a parameterized slot under the container hides is out of the scene graph, though
		// registered with the slot: it goes too (found before the slots themselves are evicted)
		final hiddenRoots = IncrementalUpdateContext.slotHiddenRootsUnder(ir, container, keepContainer);
		function isUnder(obj:Null<h2d.Object>):Bool {
			return IncrementalUpdateContext.underOrHiddenIn(obj, container, keepContainer, hiddenRoots);
		}

		// interactives: MAObject extends h2d.Object directly
		var i = 0;
		while (i < ir.interactives.length) {
			if (isUnder(ir.interactives[i])) ir.interactives.splice(i, 1);
			else i++;
		}

		// slots: handle.container is the slot's h2d.Object. Mark the handle
		// disposed before evicting — external callers still holding the
		// SlotHandle reference will get a loud BuilderError on setParameter
		// instead of silently mutating orphaned h2d.Objects via a stale
		// incrementalContext.
		var s = 0;
		while (s < ir.slots.length) {
			if (isUnder(ir.slots[s].handle.container)) {
				ir.slots[s].handle.disposed = true;
				ir.slots.splice(s, 1);
			} else s++;
		}

		// dynamicRefs: each entry's .object is the embedded result's h2d.Object. Splice writers
		// whose object is under the destroyed container — preserves cardinality for surviving
		// writers under the same key (e.g. @switch arm flips where one arm had multiple unnamed
		// sites collapsed onto a single key, and the new arm has fewer). Drop the key entirely
		// once its array empties.
		final emptyKeys:Array<String> = [];
		for (key => arr in ir.dynamicRefs) {
			var i = 0;
			while (i < arr.length) {
				if (isUnder(arr[i].object)) arr.splice(i, 1);
				else i++;
			}
			if (arr.length == 0) emptyKeys.push(key);
		}
		for (k in emptyKeys) ir.dynamicRefs.remove(k);

		// names: each NamedBuildResult.object is a BuiltHeapsComponent enum wrapping an h2d.Object
		final namesToRemove:Array<String> = [];
		for (name => arr in ir.names) {
			var ni = 0;
			while (ni < arr.length) {
				final entryObj = MultiAnimParser.toh2dObject(arr[ni].object);
				if (isUnder(entryObj)) arr.splice(ni, 1);
				else ni++;
			}
			if (arr.length == 0) namesToRemove.push(name);
		}
		for (n in namesToRemove) ir.names.remove(n);

		// htmlTextsWithLinks: each is h2d.HtmlText extends h2d.Object
		var h = 0;
		while (h < ir.htmlTextsWithLinks.length) {
			if (isUnder(ir.htmlTextsWithLinks[h])) ir.htmlTextsWithLinks.splice(h, 1);
			else h++;
		}
	}

	public static function load(byteData, resourceLoader, sourceName) {
		var parsed = MultiAnimParser.parseFile(byteData, sourceName, resourceLoader);
		return new MultiAnimBuilder(parsed, resourceLoader, sourceName);
	}

	function evaluateAndStoreFinal(name:String, expr:ReferenceableValue, node:Node):Void {
		final existing = indexedParams.get(name);
		if (existing != null) {
			switch existing {
				case ExpressionAlias(_): // Allow overwrite (repeatable re-iteration of same @final)
				default:
					throw builderErrorAt(node, '@final: \'$name\' shadows an existing parameter');
			}
		}
		indexedParams.set(name, ExpressionAlias(expr));
	}

	static function cleanupFinalVars(children:Array<Node>, indexedParams:Map<String, ResolvedIndexParameters>):Void {
		for (childNode in children) {
			switch childNode.type {
				case FINAL_VAR(name, _): indexedParams.remove(name);
				default:
			}
		}
	}

	function resolveAsArrayElement(v:ReferenceableValue):Dynamic {
		switch v {
			case RVElementOfArray(arrayRef, indexRef):
				final arrayVal = indexedParams.get(arrayRef);

				switch arrayVal {
					case ArrayString(arrayVal):
						var index = resolveAsInteger(indexRef);
						if (index < 0 || index >= arrayVal.length)
							throw builderError('index out of bounds $index for array ' + arrayVal.toString());
						return arrayVal[index];
					case null: throw builderError('array reference $arrayRef[$indexRef] does not exist', "missing_ref");
					default: throw builderError('element of array reference $arrayRef[$indexRef] is not an array but $arrayRef');
				}
				case RVTernary(condition, ifTrue, ifFalse):
					return if (resolveAsBool(condition)) resolveAsArrayElement(ifTrue) else resolveAsArrayElement(ifFalse);
			default:
				throw builderError('expected array element but got $v');
		}
	}

	function resolveAsArray(v:ReferenceableValue):Dynamic {
		switch v {
			case RVArray(array):
				return [for (v in array) resolveAsString(v)];
			case RVArrayReference(refArr) | RVReference(refArr):
				// `$items` written as an argument is a plain reference to the array parameter
				final arrayVal = indexedParams.get(refArr);
				switch arrayVal {
					case ArrayString(strArray): return strArray;
					case ExpressionAlias(expr): return resolveAsArray(expr);
					default: throw builderError('array reference $refArr is not an array but $arrayVal');
				}
			case RVParenthesis(e):
				return resolveAsArray(e);
			case RVTernary(condition, ifTrue, ifFalse):
				return if (resolveAsBool(condition)) resolveAsArray(ifTrue) else resolveAsArray(ifFalse);
			default:
				throw builderError('expected array but got $v');
		}
	}

	function collectStateAnimFrames(animFilename:String, animationName:String, selector:Map<String, String>):Array<TileSource> {
		final animParser = resourceLoader.loadAnimParser(animFilename);
		final animSM = animParser.createAnimSM(selector);
		final descriptor = animSM.animationStates.get(animationName);
		if (descriptor == null) {
			throw builderError('animation "$animationName" not found in "$animFilename"', "missing_ref");
		}
		var result:Array<TileSource> = [];
		for (state in descriptor.states) {
			switch state {
				case Frame(frame):
					if (frame.tile != null) {
						result.push(TSTile(frame.tile));
					}
				case _: // Skip non-frame states (loops, events, etc.)
			}
		}
		return result;
	}

	function resolveAsColorInteger(v:ReferenceableValue):Int {
		return switch v {
			case RVInteger(i): i;
			case RVString(s):
				final c = MacroManimParser.tryStringToColor(s);
				if (c != null) return c;
				final parsed = Std.parseInt(s);
				if (parsed != null) return parsed;
				throw builderError('cannot resolve color from string "$s"');
			case RVColorXY(externalReference, name, x, y):
				var palette = importedBuilder(externalReference).getPalette(name);
				palette.getColor2D(resolveAsInteger(x), resolveAsInteger(y));
			case RVColor(externalReference, name, index):
				var palette = importedBuilder(externalReference).getPalette(name);
				palette.getColorByIndex(resolveAsInteger(index));
			case RVReference(_): resolveAsInteger(v);

			case RVTernary(condition, ifTrue, ifFalse):
				return if (resolveAsBool(condition)) resolveAsColorInteger(ifTrue) else resolveAsColorInteger(ifFalse);

			default: throw builderError('expected color to resolve, got $v');
		}
	}

	function resolveRVPropertyAccess(ref:String, property:String):Float {
		switch (ref) {
			case "ctx":
				switch (property) {
					case "width":
						final scene = builderParams.scene;
						if (scene == null) throw builderError('$$ctx.width requires scene in BuilderParameters');
						return scene.width;
					case "height":
						final scene = builderParams.scene;
						if (scene == null) throw builderError('$$ctx.height requires scene in BuilderParameters');
						return scene.height;
					default: throw builderError('$ref.$property is not a known context property');
				}
			case "grid" | "ctx.grid":
				final node = currentNode;
				if (node == null) throw builderError('currentNode is null in resolveRVPropertyAccess');
				final gcs = MultiAnimParser.getGridCoordinateSystem(node);
				if (gcs == null) throw builderError('no grid coordinate system in scope for $ref.$property');
				switch (property) {
					case "width": return gcs.spacingX;
					case "height": return gcs.spacingY;
					default: throw builderError('$ref.$property is not a known grid property');
				}
			case "hex" | "ctx.hex":
				final node = currentNode;
				if (node == null) throw builderError('currentNode is null in resolveRVPropertyAccess');
				final hcs = MultiAnimParser.getHexCoordinateSystem(node);
				if (hcs == null) throw builderError('no hex coordinate system in scope for $ref.$property');
				switch (property) {
					case "width": return hcs.hexLayout.size.x;
					case "height": return hcs.hexLayout.size.y;
					default: throw builderError('$ref.$property is not a known hex property');
				}
			default:
				// Check named coordinate systems
				final node = currentNode;
				if (node == null) throw builderError('currentNode is null in resolveRVPropertyAccess');
				final namedCS = MultiAnimParser.getNamedCoordinateSystem(ref, node);
				if (namedCS != null) {
					switch (namedCS) {
						case NamedGrid(system):
							switch (property) {
								case "width": return system.spacingX;
								case "height": return system.spacingY;
								default: throw builderError('$ref.$property is not a known grid property');
							}
						case NamedHex(system):
							switch (property) {
								case "width": return system.hexLayout.size.x;
								case "height": return system.hexLayout.size.y;
								default: throw builderError('$ref.$property is not a known hex property');
							}
					}
				}
				throw builderError('unknown reference $ref for property access .$property');
		}
	}

	function resolveRVMethodCall(ref:String, method:String, args:Array<ReferenceableValue>):Float {
		switch (ref) {
			case "ctx":
				switch (method) {
					case "random":
						if (args.length != 2) throw builderError('$ref.$method() requires 2 arguments (min, max)');
						final min = resolveAsInteger(args[0]);
						final max = resolveAsInteger(args[1]);
						return min + Std.random(max - min);
					case "font":
						throw builderError('$$ctx.font() must be followed by .lineHeight, .baseLine, .capTop, .capHeight, .xHeight or .descent');
					default: throw builderError('$ref.$method() is not a known context method');
				}
			default:
				// $hero.out("duration"): a settled output of the ext named hero
				if (method == "out") {
					if (args.length != 1) throw builderError('$$$ref.out() takes the output\'s name');
					return Extensions.outNumber(extHostNamed(ref), resolveAsString(args[0]));
				}
				throw builderError('unknown reference $ref for method call .$method()');
		}
	}

	/** Resolves a coordinate method call ($hex.corner(), $hex.edge(), $hex.cube(), $grid.pos(), $ref.extraPoint(), etc.) to an FPoint. */
	function resolveRVMethodCallToPoint(ref:String, method:String, args:Array<ReferenceableValue>):FPoint {
		final node = currentNode;
		if (node == null) throw builderError('currentNode is null in resolveRVMethodCallToPoint');
		// $ref.extraPoint("pointName" [, fallbackX, fallbackY]) — resolve extra point from named stateanim element
		if (method == "point" && ref != "grid" && ref != "hex" && ref != "ctx") {
			if (args.length != 1) throw builderError('$$$ref.point() takes the point\'s name');
			return resolveExtPoint(ref, resolveAsString(args[0]));
		}
		if (method == "extraPoint") {
			if (args.length < 1) throw builderError('$$$ref.extraPoint() requires at least 1 argument (pointName)');
			final pointName = resolveAsString(args[0]);
			final fallback = if (args.length >= 3) OFFSET(args[1], args[2]) else null;
			return resolveExtraPointRef(ref, pointName, fallback, null, null);
		}
		final namedCS = if (ref != "grid" && ref != "ctx.grid" && ref != "hex" && ref != "ctx.hex") MultiAnimParser.getNamedCoordinateSystem(ref, node) else null;
		final isNamedGrid = switch (namedCS) { case NamedGrid(_): true; default: false; };
		// Grid methods
		if (ref == "grid" || ref == "ctx.grid" || isNamedGrid) {
			final gcs = if (ref == "grid" || ref == "ctx.grid") {
				MultiAnimParser.getGridCoordinateSystem(node);
			} else {
				switch (namedCS) {
					case NamedGrid(system): system;
					default: null;
				}
			};
			if (gcs == null) throw builderError('no grid coordinate system in scope for $$$ref.$method()');
			switch (method) {
				case "pos":
					if (args.length < 2) throw builderError('$$$ref.pos() requires at least 2 arguments (x, y)');
					final x = resolveAsInteger(args[0]);
					final y = resolveAsInteger(args[1]);
					if (args.length >= 4) {
						final ox = resolveAsInteger(args[2]);
						final oy = resolveAsInteger(args[3]);
						return gcs.resolveAsGrid(x, y, ox, oy);
					}
					return gcs.resolveAsGrid(x, y);
				default: throw builderError('$$$ref.$method() is not a known grid method');
			}
		}

		// Hex methods
		final hcs = if (ref == "hex" || ref == "ctx.hex") {
			MultiAnimParser.getHexCoordinateSystem(node);
		} else {
			switch (namedCS) {
				case NamedHex(system): system;
				default: null;
			}
		};
		if (hcs == null) throw builderError('no hex coordinate system in scope for $$$ref.$method()');

		switch (method) {
			case "corner":
				if (args.length < 1) throw builderError('$$$ref.corner() requires at least 1 argument (index)');
				final idx = resolveAsInteger(args[0]);
				final factor = if (args.length >= 2) resolveAsNumber(args[1]) else 1.0;
				return hcs.resolveAsHexCorner(idx, factor);
			case "edge":
				if (args.length < 1) throw builderError('$$$ref.edge() requires at least 1 argument (direction)');
				final dir = resolveAsInteger(args[0]);
				final factor = if (args.length >= 2) resolveAsNumber(args[1]) else 1.0;
				return hcs.resolveAsHexEdge(dir, factor);
			case "cube":
				if (args.length != 3) throw builderError('$$$ref.cube() requires 3 arguments (q, r, s)');
				return hcs.resolveHexCube(resolveAsNumber(args[0]), resolveAsNumber(args[1]), resolveAsNumber(args[2]));
			case "offset":
				if (args.length < 2) throw builderError('$$$ref.offset() requires at least 2 arguments (col, row)');
				final parity:OffsetParity = if (args.length >= 3) {
					final p = resolveAsString(args[2]);
					switch (p) { case "even": EVEN; case "odd": ODD; default: throw builderError('Expected "even" or "odd", got: $p'); }
				} else EVEN;
				return hcs.resolveHexOffset(resolveAsInteger(args[0]), resolveAsInteger(args[1]), parity);
			case "doubled":
				if (args.length != 2) throw builderError('$$$ref.doubled() requires 2 arguments (col, row)');
				return hcs.resolveHexDoubled(resolveAsInteger(args[0]), resolveAsInteger(args[1]));
			case "pixel":
				if (args.length != 2) throw builderError('$$$ref.pixel() requires 2 arguments (x, y)');
				return hcs.resolveHexPixel(resolveAsNumber(args[0]), resolveAsNumber(args[1]));
			default: throw builderError('$$$ref.$method() is not a known hex method');
		}
	}

	/** Resolves RVChainedMethodCall for .x/.y extraction from coordinate methods and font property access. */
	function resolveRVChainedMethodCall(base:ReferenceableValue, property:String):Float {
		// Font property access: $ctx.font("name").lineHeight / .baseLine / .capTop / .capHeight
		if (property == "lineHeight" || property == "baseLine" || property == "capTop" || property == "capHeight" || property == "xHeight" || property == "descent") {
			switch (base) {
				case RVMethodCall(ref, method, args):
					if (ref == "ctx" && method == "font") {
						if (args.length != 1) throw builderError('$$ctx.font() requires 1 argument (font name)');
						final fontName = resolveAsString(args[0]);
						final font = resourceLoader.loadFont(fontName);
						return switch (property) {
							case "lineHeight": font.lineHeight;
							case "baseLine": font.baseLine;
							case "capTop": bh.base.FontManager.capTop(font);
							case "xHeight": bh.base.FontManager.xHeight(font);
							case "descent": bh.base.FontManager.descent(font);
							default: bh.base.FontManager.capHeight(font);
						}
					}
				default:
			}
			throw builderError('unsupported base expression for .$property — use $$ctx.font("name").$property');
		}

		if (property != "x" && property != "y")
			throw builderError('unsupported chained property .$property — only .x, .y, .lineHeight, .baseLine, .capTop, .capHeight, .xHeight, .descent are supported');

		switch (base) {
			case RVMethodCall(ref, method, args):
				final pt = resolveRVMethodCallToPoint(ref, method, args);
				return if (property == "x") pt.x else pt.y;
			default:
				// A longer chain ($hex.cube(…).hexCorner(…), $grid.pos(…).offset(…)): the point the
				// coordinate path places an element at
				final coord = bh.multianim.CoordinateSystems.CoordinateChains.ofChain(base);
				final node = currentNode;
				if (coord == null || node == null)
					throw builderError('unsupported base expression for .$property extraction');
				final pt = calculatePosition(coord, MultiAnimParser.getGridCoordinateSystem(node), MultiAnimParser.getHexCoordinateSystem(node));
				return if (property == "x") pt.x else pt.y;
		}
	}

	/** An operand of `==`/`!=` that is text: a string literal or word, a string or enum parameter, a
	 *  callback giving text. */
	function isTextOperand(v:ReferenceableValue):Bool {
		return switch v {
			case RVString(_): true;
			case RVReference(ref):
				switch indexedParams.get(ref) {
					case Index(_, _) | StringValue(_): true;
					case ExpressionAlias(expr): isTextOperand(expr); // a @final: what it stands for
					default: false;
				}
			case RVCallbacks(_, defaultValue) | RVCallbacksWithIndex(_, _, defaultValue):
				defaultValue == null || isTextOperand(defaultValue);
			default: false;
		}
	}

	/** `word` a bool word (`true`/`yes` 1, `false`/`no` 0) compared with `other`, a number (a bool
	 *  param's 1/0, an int): its value. -1 otherwise, text against text then. Codegen:
	 *  ProgrammableCodeGen.boolWordValue. */
	function boolWordValue(word:ReferenceableValue, other:ReferenceableValue):Int {
		return switch word {
			case RVString(s) if (!isTextOperand(other)):
				switch s.toLowerCase() {
					case "true" | "yes": 1;
					case "false" | "no": 0;
					default: -1;
				}
			default: -1;
		};
	}

	function resolveAsBool(v:ReferenceableValue):Bool {
		// Narrow the comparison fallback to "operands aren't numeric" — real
		// errors (missing refs, division by zero) re-throw instead of being
		// swallowed by an unrelated string comparison.
		inline function compareNumericOrString(e1, e2, numCmp:(Float, Float) -> Bool, strCmp:(String, String) -> Bool):Bool {
			// Text against text as text, even text that looks like a number ("10" < "9"), as codegen
			// compares its String fields
			if (isTextOperand(e1) && isTextOperand(e2))
				return strCmp(resolveAsString(e1), resolveAsString(e2));
			try {
				return numCmp(resolveAsNumber(e1), resolveAsNumber(e2));
			} catch (err:BuilderError) {
				if (err.code != "not_a_number") throw err;
				return strCmp(resolveAsString(e1), resolveAsString(e2));
			}
		}

		return switch v {
			case EBinop(op, e1, e2):
				switch op {
					// Text against text (a string or an enum on either side) as text, enum values by
					// name; numbers as numbers, so `$i + 1 == $n` adds rather than joins "2" and "1"
					// (codegen's rvToExpr decides the same way, isStringOrEnumRV)
					// A bool word against a number (`$flag == true`, a bool param being 1/0) as 1 or 0
					// (each side's bool word worked out once: this runs on every setParameter re-evaluation)
					case OpEq | OpNotEq:
						final word1 = boolWordValue(e1, e2);
						final word2 = word1 >= 0 ? -1 : boolWordValue(e2, e1);
						final equal = if (word1 >= 0) resolveAsNumber(e2) == word1
						else if (word2 >= 0) resolveAsNumber(e1) == word2
						else if (isTextOperand(e1) || isTextOperand(e2)) resolveAsString(e1) == resolveAsString(e2)
						else compareNumericOrString(e1, e2, (a, b) -> a == b, (a, b) -> a == b);
						op == OpEq ? equal : !equal;
					case OpLess:
						compareNumericOrString(e1, e2, (a, b) -> a < b, (a, b) -> a < b);
					case OpGreater:
						compareNumericOrString(e1, e2, (a, b) -> a > b, (a, b) -> a > b);
					case OpLessEq:
						compareNumericOrString(e1, e2, (a, b) -> a <= b, (a, b) -> a <= b);
					case OpGreaterEq:
						compareNumericOrString(e1, e2, (a, b) -> a >= b, (a, b) -> a >= b);
					case _: resolveAsInteger(v) != 0;
				}
			case RVTernary(condition, ifTrue, ifFalse):
				if (resolveAsBool(condition)) resolveAsBool(ifTrue) else resolveAsBool(ifFalse);
			case RVString(s):
				final boolValue = MultiAnimParser.tryStringToBool(s);
				if (boolValue != null) return boolValue;
				return MultiAnimParser.dynamicToInt(s, err -> throw err) != 0;
			case _: return resolveAsInteger(v) != 0;
		}
	}

	@:nullSafety(Off)
	function resolveAsInteger(v:ReferenceableValue) {
		function handleCallback(result, input:CallbackRequest, defaultValue) {
			return switch result {
				case CBRInteger(val): val;
				case CBRNoResult:
					if (defaultValue != null) resolveAsInteger(defaultValue); else throw builderError('no default value for $input');

				case _: throw builderError('callback should return int but was $result for $input');
			}
		}

		return switch v {
			case RVElementOfArray(array, index): resolveAsArrayElement(v);
			case RVArray(refArray): throw builderError('RVArray not supported');
			case RVArrayReference(refArray): throw builderError('RVArrayReference not supported');
			case RVInteger(i): return i;
			case RVFloat(f): return Std.int(f);
			case RVString(s): return stringToInt(s);
			case RVColorXY(_, _, _) | RVColor(_, _): resolveAsColorInteger(v);
			case RVReference(ref):
				if (!indexedParams.exists(ref)) {
					throw builderError('reference $ref does not exist, available $indexedParams', "missing_ref");
				}

				final val = indexedParams.get(ref);
				switch val {
					case Value(val): return val;
					case ValueF(val): return Std.int(val);
					case Flag(val): return val;
					case StringValue(s): stringToInt(s);
					case ExpressionAlias(expr): resolveAsInteger(expr);
					case null: throw builderError('reference $ref is null');
					default: throw builderError('reference $ref is not a value but $val');
				}
			case RVParenthesis(e): resolveAsInteger(e);
			case RVPropertyAccess(ref, property): Std.int(resolveRVPropertyAccess(ref, property));
			case RVMethodCall(ref, method, args): Std.int(resolveRVMethodCall(ref, method, args));
			case RVChainedMethodCall(base, property, _): Std.int(resolveRVChainedMethodCall(base, property));
			case RVTernary(condition, ifTrue, ifFalse):
				return if (resolveAsBool(condition)) resolveAsInteger(ifTrue) else resolveAsInteger(ifFalse);

			case RVCallbacks(name, defaultValue):
				final input = Name(resolveAsString(name));
				final result = builderParams.callback(input);
				return handleCallback(result, input, defaultValue);

			case RVCallbacksWithIndex(name, idx, defaultValue):
				final input = NameWithIndex(resolveAsString(name), resolveAsInteger(idx));
				final result = builderParams.callback(input);
				return handleCallback(result, input, defaultValue);

			case EBinop(_, _, _) | EUnaryOp(_, _) if (ReferenceableValueTools.hasFloatLiteral(v)):
				// `$r * 0.8` where a whole number is wanted: worked out as a float, truncated once
				Std.int(resolveAsNumber(v));
			case EBinop(op, e1, e2):
				switch op {
					case OpAdd: resolveAsInteger(e1) + resolveAsInteger(e2);
					case OpMul: resolveAsInteger(e1) * resolveAsInteger(e2);
					case OpSub: resolveAsInteger(e1) - resolveAsInteger(e2);
					case OpDiv:
						final d = resolveAsInteger(e2);
						if (d == 0) throw builderError('Division by zero');
						Std.int(resolveAsInteger(e1) / d);
					case OpMod:
						final d = resolveAsInteger(e2);
						if (d == 0) throw builderError('Modulo by zero');
						Std.int(resolveAsInteger(e1) % d);
					case OpIntegerDiv:
						final d = resolveAsInteger(e2);
						if (d == 0) throw builderError('Division by zero');
						Std.int(resolveAsInteger(e1) / d);
					case OpEq: resolveAsInteger(e1) == resolveAsInteger(e2) ? 1 : 0;
					case OpNotEq: resolveAsInteger(e1) != resolveAsInteger(e2) ? 1 : 0;
					case OpLess: resolveAsInteger(e1) < resolveAsInteger(e2) ? 1 : 0;
					case OpGreater: resolveAsInteger(e1) > resolveAsInteger(e2) ? 1 : 0;
					case OpLessEq: resolveAsInteger(e1) <= resolveAsInteger(e2) ? 1 : 0;
					case OpGreaterEq: resolveAsInteger(e1) >= resolveAsInteger(e2) ? 1 : 0;
				}
			case EUnaryOp(op, e):
				switch op {
					case OpNeg: -resolveAsInteger(e);
				}
		}
	}

	@:nullSafety(Off)
	function resolveAsNumber(v:ReferenceableValue):Float {
		return switch v {
			case RVElementOfArray(array, index): resolveAsArrayElement(v);
			case RVArray(refArray): throw builderError('RVArray not supported');
			case RVArrayReference(refArray): throw builderError('RVArrayReference not supported');
			case RVInteger(i): i;
			case RVFloat(f): f;
			case RVString(s):
				final f = Std.parseFloat(s);
				if (Math.isNaN(f)) throw builderError('expected number, got $s', "not_a_number");
				f;
			case RVColorXY(_, _, _) | RVColor(_, _): throw builderError('reference is a color but needs to be float', "not_a_number");
			case RVReference(ref):
				if (!indexedParams.exists(ref))
					throw builderError('reference $ref does not exist (resolveAsNumber), available $indexedParams', "missing_ref");

				final val = indexedParams.get(ref);
				switch val {
					case Value(val): return val;
					case ValueF(val): return val;
					case Flag(val): return val;
					case ExpressionAlias(expr): resolveAsNumber(expr);
					// Text and enum values are no numbers, coded `not_a_number` as a text literal is, so
					// `${$a + " " + $b}` joins (the fallbacks filter on it). Text that looks like a number
					// is one against a number (`${$n + 2}` with "40" is 42); text against text is joined and
					// compared as text whatever it looks like (EBinop below, resolveAsBool's comparisons)
					case StringValue(s):
						final f = Std.parseFloat(s);
						if (Math.isNaN(f)) throw builderError("$" + ref + ' is the text "' + s + '", not a number', "not_a_number");
						f;
					case Index(_, name): throw builderError("$" + ref + ' is the enum value ' + name + ', not a number', "not_a_number");
					case null: throw builderError('reference $ref is null');
					default: throw builderError("$" + ref + ' is ' + val + ', not a number', "not_a_number");
				}
			case RVParenthesis(e): resolveAsNumber(e);
			case RVPropertyAccess(ref, property): resolveRVPropertyAccess(ref, property);
			case RVMethodCall(ref, method, args): resolveRVMethodCall(ref, method, args);
			case RVChainedMethodCall(base, property, _): resolveRVChainedMethodCall(base, property);
			case RVTernary(condition, ifTrue, ifFalse):
				return if (resolveAsBool(condition)) resolveAsNumber(ifTrue) else resolveAsNumber(ifFalse);
			case RVCallbacks(name, defaultValue):
				final input = Name(resolveAsString(name));
				final result = builderParams.callback(input);

				switch result {
					case CBRInteger(val): cast(val, Float);
					case CBRString(val): throw builderError('callback should return number but was $val', "not_a_number");
					case CBRFloat(val): val;
					case CBRObject(_): throw builderError('callback should return number but was CBRObject for $input');
					case CBRNoResult: resolveAsNumber(defaultValue);
					case null: throw builderError('callback should return number but was null for $input');
				}
			case RVCallbacksWithIndex(name, idx, defaultValue):
				final input = NameWithIndex(resolveAsString(name), resolveAsInteger(idx));
				final result = builderParams.callback(input);
				switch result {
					case CBRInteger(val): cast(val, Float);
					case CBRString(val): throw builderError('callback should return number but was $result for $input', "not_a_number");
					case CBRFloat(val): val;
					case CBRNoResult: resolveAsNumber(defaultValue);
					case CBRObject(_): throw builderError('callback should return number but was CBRObject $result for $input');
					case null: throw builderError('callback should return number but was null');
				}

			case EBinop(op, e1, e2):
				switch op {
					// Text and text are joined, never added ("10" + "9" is "109", as codegen's String fields)
					case OpAdd if (isTextOperand(e1) && isTextOperand(e2)):
						throw builderError("text and text are joined, not added", "not_a_number");
					case OpAdd: resolveAsNumber(e1) + resolveAsNumber(e2);
					case OpMul: resolveAsNumber(e1) * resolveAsNumber(e2);
					case OpSub: resolveAsNumber(e1) - resolveAsNumber(e2);
					case OpDiv:
						final d = resolveAsNumber(e2);
						if (d == 0) throw builderError('Division by zero');
						resolveAsNumber(e1) / d;
					case OpMod:
						final d = resolveAsNumber(e2);
						if (d == 0) throw builderError('Modulo by zero');
						resolveAsNumber(e1) % d;
					case OpIntegerDiv:
						final d = resolveAsInteger(e2);
						if (d == 0) throw builderError('Division by zero');
						Std.int(resolveAsInteger(e1) / d);
					case OpEq: resolveAsNumber(e1) == resolveAsNumber(e2) ? 1 : 0;
					case OpNotEq: resolveAsNumber(e1) != resolveAsNumber(e2) ? 1 : 0;
					case OpLess: resolveAsNumber(e1) < resolveAsNumber(e2) ? 1 : 0;
					case OpGreater: resolveAsNumber(e1) > resolveAsNumber(e2) ? 1 : 0;
					case OpLessEq: resolveAsNumber(e1) <= resolveAsNumber(e2) ? 1 : 0;
					case OpGreaterEq: resolveAsNumber(e1) >= resolveAsNumber(e2) ? 1 : 0;
				}
			case EUnaryOp(op, e):
				switch op {
					case OpNeg: -resolveAsNumber(e);
				}
		}
	}

	/** Resolve a programmable reference name from ReferenceableValue.
	 *  RVString: literal programmable name. RVReference: a parameter, loop variable or @final,
	 *  whose value names it (the parser refuses any other `$name`). */
	function resolveRefName(rv:ReferenceableValue):String {
		return switch rv {
			case RVString(s): s;
			case RVReference(paramName):
				if (!indexedParams.exists(paramName))
					throw builderError('$$$paramName names no programmable: no parameter, loop variable or @final here is called $paramName', "missing_ref");
				resolveAsString(rv);
			default:
				throw builderError('unexpected ReferenceableValue for programmable reference: $rv');
		}
	}

	/** Runs `fn` with `scope` as indexedParams, the current indexedParams laid over it first (in
	 *  place: no map is made per call). A dynamicRef site whose arguments use a loop variable or
	 *  a nested @final keeps a copy of the build-time params as its scope, since those names are
	 *  gone from the owning context by the time a parameter changes; the context's live params
	 *  win over the build-time values. A null scope runs `fn` as is. */
	function inScope<T>(scope:Null<Map<String, ResolvedIndexParameters>>, fn:Void -> T):T {
		if (scope == null) return fn();
		for (k => v in indexedParams)
			scope.set(k, v);
		final saved = indexedParams;
		indexedParams = scope;
		final result = try fn() catch (e:Dynamic) {
			indexedParams = saved;
			throw e;
		}
		indexedParams = saved;
		return result;
	}

	/** The names `refs` reach: each @final among them (an ExpressionAlias in indexedParams) is
	 *  followed to the params its expression uses, through a chain of finals. A @final is an alias
	 *  of its expression, so what uses it follows those params, as in codegen. The alias names stay
	 *  in the list. Returns `refs` itself when it names no @final (the usual case). */
	function expandFinalAliases(refs:Array<String>):Array<String> {
		var hasAlias = false;
		for (r in refs)
			if (indexedParams.get(r)?.match(ExpressionAlias(_)) == true) {
				hasAlias = true;
				break;
			}
		if (!hasAlias) return refs;
		final out = refs.copy();
		var i = 0;
		while (i < out.length) {
			switch indexedParams.get(out[i++]) {
				case ExpressionAlias(expr):
					final inner:Array<String> = [];
					collectParamRefs(expr, inner);
					for (r in inner)
						if (out.indexOf(r) < 0) out.push(r);
				default:
			}
		}
		return out;
	}

	/** Whether `name` is a parameter of the programmable, or the parameterized slot, `node` is in
	 *  (not a loop variable or a @final). */
	static function isParameterAt(node:Node, name:String):Bool {
		var n = node.parent;
		while (n != null) {
			switch n.type {
				case PROGRAMMABLE(_, defs, _):
					return defs.exists(name);
				case SLOT(defs, _) if (defs != null):
					return defs.exists(name);
				default:
			}
			n = n.parent;
		}
		return false;
	}

	/** inScope for a tracked expression's update (no result). */
	function runInScope(scope:Map<String, ResolvedIndexParameters>, fn:Void -> Void):Void {
		for (k => v in indexedParams)
			scope.set(k, v);
		final saved = indexedParams;
		indexedParams = scope;
		try fn() catch (e:Dynamic) {
			indexedParams = saved;
			throw e;
		}
		indexedParams = saved;
	}

	/** A repeat's own `@flow.*`, resolved for its items (null without any). */
	function resolveFlowItemProps(node:Node):Null<FlowItemProps> {
		final fp = node.flowProperties;
		if (fp == null) return null;
		return new FlowItemProps(fp.hAlign != null ? MacroCompatConvert.toH2dFlowAlign(fp.hAlign) : null,
			fp.vAlign != null ? MacroCompatConvert.toH2dFlowAlign(fp.vAlign) : null, fp.offsetX != null ? resolveAsInteger(fp.offsetX) : null,
			fp.offsetY != null ? resolveAsInteger(fp.offsetY) : null, fp.isAbsolute);
	}

	/** The flow a conditional or param-dependent `repeatable` is spliced into (built with no wrapper,
	 *  so the flow lays out each item): its parent while that is a flow, the repeat on no layer,
	 *  with no step offsets and no layout iterator (those place the items themselves). */
	@:nullSafety(Off) // Std.downcast on JavaScript, as giveItemProps
	static function spliceFlowFor(node:Node, current:Null<h2d.Object>):Null<h2d.Flow> {
		if (current == null || node.layer != -1) return null;
		inline function zero(rv:Null<ReferenceableValue>):Bool
			return rv == null || rv.match(RVInteger(0));
		switch node.type {
			case REPEAT(_, StepIterator(dirX, dirY, _)):
				if (!zero(dirX) || !zero(dirY)) return null;
			case REPEAT(_, LayoutIterator(_)):
				return null;
			case REPEAT(_, _):
			default:
				return null;
		}
		return Std.downcast(current, h2d.Flow);
	}

	/** True when `a` and `b` sit in different arms of one @()/@else/@default chain: they may share
	 *  an explicit `#name` (see ConditionalArms.exclusive). */
	static inline function inExclusiveArms(a:Null<Node>, b:Null<Node>):Bool {
		return ConditionalArms.exclusive(a, b);
	}

	static function allInExclusiveArms(existing:Array<NamedBuildResult>, node:Node):Bool {
		for (e in existing)
			if (!inExclusiveArms(e.siteNode, node)) return false;
		return true;
	}

	/** A staticRef/dynamicRef site's target, checked before the nested build: a missing one is
	 *  reported at the site, by its `$ref` and, where a parameter or loop variable names it, by its
	 *  value, rather than by the nested build's "could not find element". */
	function checkRefTarget(node:Node, kind:String, target:MultiAnimBuilder, progRefRV:ReferenceableValue, reference:String):Void {
		final nodes = target.multiParserResult?.nodes;
		if (nodes != null && nodes.exists(reference)) return;
		final message = switch progRefRV {
			case RVReference(r) if (indexedParams.exists(r)):
				'$kind($$$r): $$$r is "$reference", and there is no programmable "$reference"';
			case RVReference(r): '$kind($$$r): there is no programmable "$reference"';
			default: '$kind($reference): there is no programmable "$reference"';
		};
		throw builderErrorAt(node, message, "missing_ref");
	}

	/** Compute the dynamicRefs map key for a DYNAMIC_REF node. Explicit `#name` wins; `#name[$i]`
	 *  resolves the index from `indexedParams` and produces `"name idx"`; `#name[$x,$y]` produces
	 *  `"name x y"`. Unnamed sites fall back to the referenced programmable name. See BuilderResult
	 *  `getDynamicRef()` / `getDynamicRefByIndex()`. */
	function resolveDynamicRefKey(node:Node, fallback:String):String {
		return switch node.updatableName {
			case UNTObject(null): fallback;
			case UNTObject(name) | UNTUpdatable(name): name;
			case UNTIndexed(name, index):
				final idx = indexValueFor(index);
				'$name $idx';
			case UNTIndexed2D(name, indexX, indexY):
				'$name ' + indexValueFor(indexX) + ' ' + indexValueFor(indexY);
		};
	}

	/** The index one coordinate of `#name[...]` gives in this pass: a loop variable's value as it
	 *  always was (0 when it holds no number), a @final or an expression (`$row * 3 + $c`) worked
	 *  out as a whole number by resolveAsInteger, as codegen does while it unrolls. */
	inline function indexValueFor(index:ReferenceableValue):Int {
		return switch index {
			case RVReference(indexVar):
				final iv = indexedParams.get(indexVar);
				if (iv != null) switch iv {
					case Value(v): v;
					case ExpressionAlias(_): resolveAsInteger(index);
					default: 0;
				} else 0;
			default: resolveAsInteger(index);
		}
	}

	/** An indexed slot's index: a plain `$v` read as a string as it always was (an array iterator's
	 *  value too), an expression worked out as a whole number like every other index. */
	inline function slotIndexFor(index:ReferenceableValue):Int {
		return switch index {
			case RVReference(_): resolveAsString(index).toInt();
			default: resolveAsInteger(index);
		}
	}

	/** False for a plain loop variable this pass does not have (its name is not registered, as it
	 *  never was); an expression always has its index (resolveAsInteger names a missing variable). */
	inline function indexInPass(index:ReferenceableValue):Bool {
		return switch index {
			case RVReference(indexVar): indexedParams.get(indexVar) != null;
			default: true;
		}
	}

	@:nullSafety(Off)
	function resolveAsString(v:ReferenceableValue):String {
		function handleCallback(result, input:CallbackRequest, defaultValue) {
			return switch result {
				case CBRInteger(val): '$val';
				case CBRFloat(val): '$val';
				case CBRString(val): val;
				case CBRObject(_): throw builderError('callback should return string but was CBRObject for $input');
				case CBRNoResult:
					if (defaultValue != null) resolveAsString(defaultValue); else throw builderError('no default value for $input');
				case null: throw builderError('callback should return string but was null for $input');
			}
		}

		return switch v {
			case RVElementOfArray(array, index):
				resolveAsArrayElement(v);
			case RVArray(refArray): throw builderError('RVArray not supported');
			case RVArrayReference(refArray): throw builderError('RVArrayReference not supported');
			case RVInteger(i): return '$i';
			case RVFloat(f): return '$f';
			case RVString(s): return s;
			case RVColorXY(_, _, _) | RVColor(_, _):
				var color = resolveAsColorInteger(v);
				'$color';

			case RVReference(ref):
				if (!indexedParams.exists(ref))
					throw builderError('reference $ref does not exist (resolveAsString), available $indexedParams', "missing_ref");

				final val:ResolvedIndexParameters = indexedParams.get(ref);
				switch val {
					case Value(val): return '$val';
					case ValueF(val): return '$val';
					case StringValue(s): return s;
					case Index(_, value): return value;
					case ExpressionAlias(expr): return resolveAsString(expr);
					default: throw builderError('invalid reference value $ref, expected string got $val');
				}
			case RVParenthesis(e):
				// Parenthesized expressions (from ${...} interpolation) should evaluate
				// arithmetically first, then convert to string. This ensures ${value + 10}
				// produces "87" not "7710". Only the "not_a_number" tag falls back to
				// string; real errors (missing refs, division by zero, unsupported ops)
				// re-throw.
				try {
					final n = resolveAsNumber(e);
					return n == Math.ffloor(n) ? Std.string(Std.int(n)) : Std.string(n);
				} catch (err:BuilderError) {
					if (err.code == "not_a_number") return resolveAsString(e);
					throw err;
				}
			case RVMethodCall(ref, "out", args) if (ref != "ctx" && args.length == 1): Extensions.outText(extHostNamed(ref), resolveAsString(args[0]));
			case RVPropertyAccess(_, _) | RVMethodCall(_, _, _): '' + resolveAsNumber(v);
			case RVChainedMethodCall(base, property, _): '' + resolveRVChainedMethodCall(base, property);
			case RVCallbacks(name, defaultValue):
				final input = Name(resolveAsString(name));
				final result = builderParams.callback(input);
				return handleCallback(result, input, defaultValue);
			case RVCallbacksWithIndex(name, idx, defaultValue):
				final input = NameWithIndex(resolveAsString(name), resolveAsInteger(idx));
				final result = builderParams.callback(input);

				return handleCallback(result, input, defaultValue);
			case EBinop(op, e1, e2): switch op {
					case OpAdd:
						return resolveAsString(e1) + resolveAsString(e2);
					case OpMul, OpSub, OpDiv, OpMod, OpIntegerDiv:
						return '' + resolveAsInteger(v);
					case OpEq:
						return resolveAsString(e1) == resolveAsString(e2) ? "1" : "0";
					case OpNotEq:
						return resolveAsString(e1) != resolveAsString(e2) ? "1" : "0";
					case OpLess:
						return resolveAsString(e1) < resolveAsString(e2) ? "1" : "0";
					case OpGreater:
						return resolveAsString(e1) > resolveAsString(e2) ? "1" : "0";
					case OpLessEq:
						return resolveAsString(e1) <= resolveAsString(e2) ? "1" : "0";
					case OpGreaterEq:
						return resolveAsString(e1) >= resolveAsString(e2) ? "1" : "0";
				}
			case RVTernary(condition, ifTrue, ifFalse):
				return if (resolveAsBool(condition)) resolveAsString(ifTrue) else resolveAsString(ifFalse);
			case EUnaryOp(op, e): 
				switch op {
					case OpNeg: return '-' + resolveAsString(e);
				}
		}
	}

	function generatePlaceholderBitmap(type:ResolvedGeneratedTileType):h2d.Tile {
		return switch type {
			case Cross(w, h, color, thickness):
				bh.base.HeapsUtils.crossTile(color, w, h, thickness);

			case SolidColor(w, h, color):
				bh.base.HeapsUtils.colorTile(color, w, h);

			case SolidColorWithText(w, h, bgColor, text, textColor, fontName):
				// Create a solid color tile with centered text using font rendering
				generateTileWithText(w, h, bgColor, text, textColor, fontName);

			case AutotileRegionSheet(baseTile, regionX, regionY, regionW, regionH, tileSize, tileCount, scale, font, fontColor, margin, spacing):
				// Generate a visual tile sheet showing the region with numbered grid overlay
				generateAutotileRegionSheetTile(baseTile, regionX, regionY, regionW, regionH, tileSize, tileCount, scale, font, fontColor, margin, spacing);

		}
	}

	/**
	 * Resolve autotileRegionSheet - displays the source region of a file: autotile with a numbered
	 * grid overlay (numbers are the source indices that `mapping:` targets).
	 * @param scale Scale factor for the tiles (font is not scaled)
	 * @param font Font name for the tile numbers
	 * @param fontColor Color for the tile numbers
	 */
	function resolveAutotileRegionSheet(autotileName:ReferenceableValue, scale:ReferenceableValue, font:ReferenceableValue, fontColor:ReferenceableValue):ResolvedGeneratedTileType {
		final name = resolveAsString(autotileName);
		final scaleVal = resolveAsInteger(scale);
		final fontName = resolveAsString(font);
		final fontColorVal = resolveAsColorInteger(fontColor);

		final at = getAutotileDef(name);
		final tileSize = resolveAsInteger(at.def.tileSize);
		final tileCount = autotileTileCount(at.def.format);

		return switch at.def.source {
			case ATSFile(filename):
				final baseTile = resourceLoader.loadTile(resolveAsString(filename));
				final r = resolveAutotileRegion(name, at.node, at.def, baseTile, tileSize);
				AutotileRegionSheet(baseTile, r.x, r.y, r.w, r.h, tileSize, tileCount, scaleVal, fontName, fontColorVal, r.margin, r.spacing);
			case ATSDemo(_, _) | ATSTiles(_) | ATSAtlas(_, _) | ATSAtlasIndexed(_, _):
				throw builderErrorAt(at.node, 'autotileRegionSheet: autotile "$name" has no image region to display (only file: sources do)');
		};
	}

	/**
	 * Generate a tile with text using font-based rendering.
	 * Uses h2d.Object.drawTo to render to a texture.
	 */
	function generateTileWithText(w:Int, h:Int, bgColor:Int, text:String, textColor:Int, fontName:String):h2d.Tile {
		// Load the font
		final font = resourceLoader.loadFont(fontName);

		// Create container for background + text
		final container = new h2d.Object();

		// Add background
		final bg = solidBitmap(bgColor, w, h, container);

		// Create and configure text
		final textObj = new bh.base.InkText(font, container);
		textObj.text = text;
		textObj.textColor = textColor & 0xFFFFFF;
		textObj.maxWidth = w;
		textObj.textAlign = Center;

		// Center text vertically (use integer position for deterministic rendering)
		final textHeight = textObj.textHeight;
		textObj.x = 0;
		textObj.y = Math.floor((h - font.lineHeight) / 2);

		// Render to texture using drawTo
		final texture = new h3d.mat.Texture(w, h, [Target]);
		container.drawTo(texture);

		// Capture pixels from texture
		final pixels = texture.capturePixels();

		// Clean up
		container.remove();
		texture.dispose();

		// Create tile from pixels
		return h2d.Tile.fromPixels(pixels);
	}

	/**
	 * Generate a visual tile showing the autotile region with numbered grid overlay.
	 * Displays the complete region and draws tile indices over each tile position.
	 * @param scale Scale factor for the tiles (font is not scaled)
	 * @param fontName Font name for the tile numbers
	 * @param fontColor Color for the tile numbers
	 */
	function generateAutotileRegionSheetTile(baseTile:h2d.Tile, regionX:Int, regionY:Int, regionW:Int, regionH:Int, tileSize:Int, tileCount:Int, scale:Int, fontName:String, fontColor:Int, margin:Int = 0, spacing:Int = 0):h2d.Tile {
		// Calculate scaled dimensions
		final scaledW = regionW * scale;
		final scaledH = regionH * scale;
		final scaledTileSize = tileSize * scale;
		// A tile's top-left in the region, with the margin and spacing a sheet may have
		inline function tileX(col:Int):Int
			return (margin + col * (tileSize + spacing)) * scale;
		inline function tileY(row:Int):Int
			return (margin + row * (tileSize + spacing)) * scale;

		// Create container for the region + grid overlay
		final container = new h2d.Object();

		// Extract and display the region (scaled)
		final regionTile = baseTile.sub(regionX, regionY, regionW, regionH);
		final regionBitmap = new h2d.Bitmap(regionTile, container);
		regionBitmap.scaleX = scale;
		regionBitmap.scaleY = scale;

		// Calculate grid dimensions
		final cols = Std.int((regionW - 2 * margin + spacing) / (tileSize + spacing));
		final rows = Std.int((regionH - 2 * margin + spacing) / (tileSize + spacing));

		// Draw grid lines using PixelLines (at scaled size): a line at each tile's left and top
		// edge, and one past the last tile
		final pl = new PixelLines(scaledW, scaledH);
		final gridColor = 0xFFFFFFFF;  // White grid lines

		// Draw vertical grid lines
		for (col in 0...cols + 1) {
			final x = col < cols ? tileX(col) : tileX(cols - 1) + scaledTileSize;
			if (x < scaledW) {
				pl.line(x, 0, x, scaledH - 1, gridColor);
			}
		}

		// Draw horizontal grid lines
		for (row in 0...rows + 1) {
			final y = row < rows ? tileY(row) : tileY(rows - 1) + scaledTileSize;
			if (y < scaledH) {
				pl.line(0, y, scaledW - 1, y, gridColor);
			}
		}

		pl.updateBitmap();
		new h2d.Bitmap(pl.tile, container);

		// Add tile numbers using specified font (not scaled)
		final font = resourceLoader.loadFont(fontName);
		final fontColorRGB = fontColor & 0xFFFFFF;
		final totalTilesInRegion = cols * rows;
		for (i in 0...totalTilesInRegion) {
			final col = i % cols;
			final row = Std.int(i / cols);
			final x = tileX(col) + 1;
			final y = tileY(row) + 1;
			final numStr = Std.string(i);

			// Shadow text (black, offset by 1 pixel)
			final shadowText = new h2d.Text(font, container);
			shadowText.text = numStr;
			shadowText.textColor = 0x000000;
			shadowText.x = x + 1;
			shadowText.y = y + 1;

			// Main text (using specified font color)
			final mainText = new h2d.Text(font, container);
			mainText.text = numStr;
			mainText.textColor = fontColorRGB;
			mainText.x = x;
			mainText.y = y;
		}

		// Render container to texture (at scaled size)
		final texture = new h3d.mat.Texture(scaledW, scaledH, [Target]);
		container.drawTo(texture);

		// Capture pixels from texture
		final pixels = texture.capturePixels();

		// Clean up
		container.remove();
		texture.dispose();

		return h2d.Tile.fromPixels(pixels);
	}

	/**
	 * A tile source as an autotile draws it: a sheet's frame placed in its untrimmed frame (a trimmed
	 * atlas keeps its frames' places, `TileMap.frameOf`), any other tile whole.
	 */
	function loadTileSourceFrame(tileSource:TileSource):bh.base.TileMap.MapFrame {
		return switch tileSource {
			case TSSheet(sheet, name): bh.base.TileMap.frameOf(loadTileImpl(resolveAsString(sheet), resolveAsString(name)));
			case TSSheetWithIndex(sheet, name, index):
				bh.base.TileMap.frameOf(loadTileImpl(resolveAsString(sheet), resolveAsString(name), resolveAsInteger(index)));
			default: bh.base.TileMap.tileFrame(loadTileSource(tileSource));
		};
	}

	/**
	 * The atlas frame a bitmap of a sheet source draws its picture in (its entry or page says `origin:
	 * frame`), through a `center()`/`pivot()`; null for any other source or a trimmed entry.
	 */
	function framedSheetFrame(tileSource:TileSource):Null<bh.stateanim.AnimationFrame> {
		return switch tileSource {
			// the entry read in place (its tile was loaded, and any error said, by loadTileSource): a
			// frame made only for a framed picture
			case TSSheet(sheet, name): framedEntryFrame(resolveAsString(sheet), resolveAsString(name), 0);
			case TSSheetWithIndex(sheet, name, index): framedEntryFrame(resolveAsString(sheet), resolveAsString(name), resolveAsInteger(index));
			case TSPivot(_, _, inner): framedSheetFrame(inner);
			default: null;
		};
	}

	function framedEntryFrame(sheetName:String, name:String, index:Int):Null<bh.stateanim.AnimationFrame> {
		final sheet = getOrLoadSheet(sheetName);
		return sheet == null ? null : bh.base.FramedBitmap.framedOfEntry(sheet.getEntry(name, index));
	}

	/** Whether a bitmap of the source is a `FramedBitmap`: a sheet's picture, which may be drawn in its frame (now or once a parameter changes). */
	static function isSheetSource(tileSource:TileSource):Bool {
		return switch tileSource {
			case TSSheet(_, _) | TSSheetWithIndex(_, _, _): true;
			case TSPivot(_, _, inner): isSheetSource(inner);
			default: false;
		};
	}

	/** The point of its frame (0 to 1 across) a framed picture is placed by: a pivot's, or the bitmap's alignment's. */
	static function frameAnchorX(tileSource:TileSource, hAlign:HorizontalAlign):Float {
		return switch tileSource {
			case TSPivot(px, _, _): px;
			default: switch hAlign {
					case Left: 0.;
					case Center: 0.5;
					case Right: 1.;
				}
		};
	}

	/** The point of its frame (0 to 1 down) a framed picture is placed by: a pivot's, or the bitmap's alignment's. */
	static function frameAnchorY(tileSource:TileSource, vAlign:VerticalAlign):Float {
		return switch tileSource {
			case TSPivot(_, py, _): py;
			default: switch vAlign {
					case Top: 0.;
					case Center: 0.5;
					case Bottom: 1.;
				}
		};
	}

	function loadTileSource(tileSource):h2d.Tile {
		final tile = switch tileSource {
			case TSFile(filename):
				final resolved = resolveAsString(filename);
				if (resolved == null || resolved.length == 0) {
					if (incrementalMode) {
						if (incrementalFallbackTile == null)
							incrementalFallbackTile = h2d.Tile.fromColor(0x00000000, 1, 1, 0.0);
						incrementalFallbackTile.clone();
					} else
						throw builderError('TSFile: empty filename');
				} else
					resourceLoader.loadTile(resolved);
			case TSSheet(sheet, name): loadTileImpl(resolveAsString(sheet), resolveAsString(name)).tile;
			case TSSheetWithIndex(sheet, name, index): loadTileImpl(resolveAsString(sheet), resolveAsString(name), resolveAsInteger(index)).tile;
			case TSGenerated(AutotileRef(autotileName, index)):
				// Autotile tiles are cached per builder by getAutotileTiles — no placeholder cache.
				getAutotileTile(resolveAsString(autotileName), resolveAsInteger(index));
			case TSGenerated(ShaderGround(_, width, height, _)):
				// The shader draws the picture: the tile only gives the bitmap its size
				solidTile(0xFFFFFFFF, resolveAsInteger(width), resolveAsInteger(height));
			case TSGenerated(type):
				var resolvedType:ResolvedGeneratedTileType = switch type {
					case Cross(width, height, color, thickness): Cross(resolveAsInteger(width), resolveAsInteger(height), resolveAsColorInteger(color), resolveAsInteger(thickness));
					case SolidColor(width, height, color): SolidColor(resolveAsInteger(width), resolveAsInteger(height), resolveAsColorInteger(color));
					case SolidColorWithText(width, height, color, text, textColor, font): SolidColorWithText(resolveAsInteger(width), resolveAsInteger(height), resolveAsColorInteger(color), resolveAsString(text), resolveAsColorInteger(textColor), resolveAsString(font));
					case AutotileRef(_, _): throw builderError('unreachable: autotile ref handled above');
					case ShaderGround(_, _, _, _): throw builderError('unreachable: shader ground handled above');
					case AutotileRegionSheet(autotileName, scale, font, fontColor): resolveAutotileRegionSheet(autotileName, scale, font, fontColor);
				}

				resourceLoader.getOrCreatePlaceholder(resolvedType, (resolvedType) -> generatePlaceholderBitmap(resolvedType));
			case TSTile(tile): tile;
			case TSReference(varName):
				// Resolve tile source from indexed params (e.g., $bitmap from stateanim/tiles iterator)
				final param = indexedParams.get(varName);
				if (param == null) {
					// In incremental mode, inactive conditional branches are pre-built for visibility toggling.
					// Tile params (tile:tile with no default) may not have a value yet — use a shared fallback tile.
					if (incrementalMode) {
						if (incrementalFallbackTile == null)
							incrementalFallbackTile = h2d.Tile.fromColor(0x00000000, 1, 1, 0.0);
						incrementalFallbackTile.clone();
					} else
						throw builderError('TileSource reference "$varName" not found in indexed params');
				} else switch param {
					case TileSourceValue(ts): loadTileSource(ts);
					case _: throw builderError('TileSource reference "$varName" is not a TileSourceValue, got: $param');
				}
			case TSPivot(px, py, inner):
				// Re-center a copy: sheet, generated and autotile sources hand out shared cached tiles
				var t = loadTileSource(inner).clone();
				t.setCenterRatio(px, py);
				t;
		}

		if (tile == null)
			throw builderError('could not load tile $tileSource');
		return tile;
	}

	function createHtmlText(font) {
		final t = new HtmlText(font);
		t.loadFont = (name) -> resourceLoader.loadFont(name);
		return t;
	}

	/** A text's width to align and wrap in (`text(font, s, c, right, $w)`): at build and again when a parameter it reads changes. */
	function applyTextAlignWidth(t:h2d.Text, textDef:TextDef, node:Node, grid:Null<GridCoordinateSystem>):Void {
		if (textDef.textAlignWidth == null) return;
		// the width it is drawn at: a mirrored text (a negative x scale) as wide as an unmirrored one
		final scaleAdjust = if (node.scale != null) Math.abs(resolveAsNumber(node.scale)) else 1.0;
		switch textDef.textAlignWidth {
			case TAWValue(value):
				t.maxWidth = resolveAsNumber(value) / scaleAdjust;
			case TAWGrid:
				if (grid != null)
					t.maxWidth = grid.spacingX / scaleAdjust;
			case TAWAuto:
				t.maxWidth = null;
		}
	}

	/** The parameters a text's box reads: its align width, an autoFit box, and the element's
	 *  scale both are divided by. */
	function collectTextBoxRefs(textDef:TextDef, node:Node, refs:Array<String>):Void {
		switch textDef.textAlignWidth {
			case TAWValue(value): collectParamRefs(value, refs);
			default:
		}
		switch textDef.autoFitMode {
			case AFBox(w, h) | AFFillBox(w, h):
				collectParamRefs(w, refs);
				collectParamRefs(h, refs);
			default:
		}
		final sized = switch textDef.textAlignWidth {
			case TAWValue(_) | TAWGrid: true;
			default: textDef.autoFitMode != null;
		};
		if (sized && node.scale != null)
			collectParamRefs(node.scale, refs);
		if (sized && node.scaleY != null)
			collectParamRefs(node.scaleY, refs);
	}

	function applyAutoFit(t:h2d.Text, textDef:TextDef, node:Node):Void {
		final autoFitFonts = textDef.autoFitFonts;
		final autoFitMode = textDef.autoFitMode;
		if (autoFitFonts == null || autoFitMode == null) return;

		// the size it is drawn at on each axis (`scale: sx, sy`; a flip's negative scale as wide)
		final scaleAdjust = if (node.scale != null) Math.abs(resolveAsNumber(node.scale)) else 1.0;
		final scaleYRV = node.scaleY;
		final scaleAdjustY = scaleYRV != null ? Math.abs(resolveAsNumber(scaleYRV)) : scaleAdjust;

		// Determine fit constraints
		var fitWidth:Null<Float> = null;
		var fitHeight:Null<Float> = null;
		switch autoFitMode {
			case AFWidth | AFFillWidth:
				fitWidth = if (t.maxWidth != null) t.maxWidth else null;
			case AFBox(w, h) | AFFillBox(w, h):
				fitWidth = resolveAsNumber(w) / scaleAdjust;
				fitHeight = resolveAsNumber(h) / scaleAdjustY;
		}
		if (fitWidth == null) return;

		final isFill = switch autoFitMode {
			case AFFillWidth | AFFillBox(_, _): true;
			default: false;
		};

		// Start from the declared font, not whatever font an earlier fit left on the text:
		// an incremental update re-runs this, and a text that once fell back to a smaller
		// font has to be able to grow back when it gets shorter again.
		t.font = resourceLoader.loadFont(resolveAsString(textDef.fontName));

		// Build full font candidate list: primary font + fallback fonts
		var allFonts = new Array<h2d.Font>();
		allFonts.push(t.font);
		for (fontRef in autoFitFonts) {
			allFonts.push(resourceLoader.loadFont(resolveAsString(fontRef)));
		}

		if (isFill) {
			// Best-fit: try all fonts, pick largest that fits
			var bestFont:Null<h2d.Font> = null;
			var bestWidth:Float = -1;
			for (font in allFonts) {
				t.font = font;
				if (textFits(t, fitWidth, fitHeight)) {
					if (t.textWidth > bestWidth) {
						bestWidth = t.textWidth;
						bestFont = font;
					}
				}
			}
			t.font = if (bestFont != null) bestFont else allFonts[allFonts.length - 1];
		} else {
			// First-fit: use primary font if it fits, otherwise try fallbacks in order
			if (!textFits(t, fitWidth, fitHeight)) {
				for (fontRef in autoFitFonts) {
					t.font = resourceLoader.loadFont(resolveAsString(fontRef));
					if (textFits(t, fitWidth, fitHeight)) break;
				}
			}
		}
	}

	static function textFits(t:h2d.Text, fitWidth:Null<Float>, fitHeight:Null<Float>):Bool {
		if (fitWidth != null && t.textWidth > fitWidth) return false;
		if (fitHeight != null && t.textHeight > fitHeight) return false;
		return true;
	}

	function matchSingleCondition(condValue:ConditionalValues, currentValue:ResolvedIndexParameters):Bool {
		switch condValue {
			case CoNot(inner):
				return !matchSingleCondition(inner, currentValue);
			case CoAnyOf(values):
				for (cv in values) if (matchSingleCondition(cv, currentValue)) return true;
				return false;
			case CoTrue(expr):
				// A comparison of loop variables and numbers (`@($b % 2 == 0)`); the key's value is
				// in the expression already
				return resolveAsBool(expr);
			case CoEnums(a):
				switch currentValue {
					case Index(idx, v):
						if (!a.contains(v)) return false;
					case Value(val):
						if (!a.contains(Std.string(val))) return false;
					case StringValue(s):
						if (!a.contains(s)) return false;
					default: throw builderError('invalid param types $currentValue, $condValue');
				}
			case CoRange(from, to, fromExclusive, toExclusive):
				final fromF:Null<Float> = from != null ? resolveAsNumber(from) : null;
				final toF:Null<Float> = to != null ? resolveAsNumber(to) : null;
				switch currentValue {
					case Value(val):
						if (fromF != null && (fromExclusive ? val <= fromF : val < fromF)) return false;
						if (toF != null && (toExclusive ? val >= toF : val > toF)) return false;
					case ValueF(val):
						if (fromF != null && (fromExclusive ? val <= fromF : val < fromF)) return false;
						if (toF != null && (toExclusive ? val >= toF : val > toF)) return false;
					case Index(idx, _):
						// Templates that mix `status:[normal,hover,...]` enum arms with
						// numeric arms on the same param (e.g. `@(status >= 0)`) need the
						// enum index to act as the integer comparand — symmetric with the
						// codegen path which compares the underlying `_status` field.
						if (fromF != null && (fromExclusive ? idx <= fromF : idx < fromF)) return false;
						if (toF != null && (toExclusive ? idx >= toF : idx > toF)) return false;
					case Flag(val):
						// A flags param compares as the int of its bits, as in codegen
						if (fromF != null && (fromExclusive ? val <= fromF : val < fromF)) return false;
						if (toF != null && (toExclusive ? val >= toF : val > toF)) return false;
					case StringValue(_):
						// Text compared as a number (setParameter refuses an enum value the enum
						// does not declare, so no enum gets here): a non-number silently does not match.
						return false;
					default: throw builderError('invalid param types $currentValue, $condValue');
				}

			case CoIndex(idx, value):
				switch currentValue {
					case Index(i, value): if (idx != i) return false;
					case StringValue(s): if (s != value) return false;
					default: throw builderError('invalid param types $currentValue, $condValue');
				}
			case CoValue(val):
				switch currentValue {
					case Value(iVal): if (val != iVal) return false;
					case Flag(iVal): if (val != iVal) return false;
					default: throw builderError('invalid param types $currentValue, $condValue');
				}
			case CoFlag(f):
				// bit[N] tests a bit of a flags param, and of an int param or loop variable as well
				// (codegen compiles it to an int test either way)
				switch currentValue {
					case Flag(i): if (f & i != f) return false;
					case Value(i): if (f & i != f) return false;
					case Index(i, _): if (f & i != f) return false;
					default: throw builderError('invalid param types $currentValue, $condValue');
				}
			case CoAny:
			case CoStringValue(s):
				switch currentValue {
					case Index(idx, value): if (value != s) return false;
					case StringValue(sv): if (s != sv) return false;
					case Value(val): if (Std.string(val) != s) return false;
					default: throw builderError('invalid param types $currentValue, $condValue');
				}
		}
		return true;
	}

	function matchConditions(conditions:Map<String, ConditionalValues>, anyMode:Bool, indexedParams:Map<String, ResolvedIndexParameters>):Bool {
		if (anyMode) {
			// OR mode (@any): match if ANY listed condition matches
			for (paramName => condValue in conditions) {
				final paramValue = indexedParams[paramName];
				if (paramValue != null && matchSingleCondition(condValue, paramValue))
					return true;
			}
			return false;
		} else {
			// AND mode (@all / @() / @if): ALL listed conditions must match, unlisted ignored
			for (paramName => condValue in conditions) {
				final paramValue = indexedParams[paramName];
				if (paramValue == null) return false;
				if (!matchSingleCondition(condValue, paramValue)) return false;
			}
			return true;
		}
	}

	function resolveMatchedSwitchArm(paramName:String, arms:Array<SwitchArm>):Null<SwitchArm> {
		final paramValue = indexedParams.get(paramName);
		if (paramValue == null) return null;
		var defaultArm:Null<SwitchArm> = null;
		for (arm in arms) {
			if (arm.pattern == null) {
				defaultArm = arm;
			} else if (matchSingleCondition(arm.pattern, paramValue)) {
				return arm;
			}
		}
		return defaultArm;
	}

	// Build-time predicate: "should this node be built?" Intentionally trivial for chain nodes.
	// Full-build callers rely on resolveConditionalChildren having already dropped losing chain
	// nodes, so any @else/@default reaching here is a survivor → return true.
	// Incremental callers get the same passthrough; real chain resolution happens later in
	// applyConditionalChains, which walks siblings and sets visibility per chain position.
	// Do NOT treat the return value as "does this node's own @() condition match" — for chain
	// nodes it does not, and there is no single-node answer.
	function shouldBuildInFullMode(node:Node, indexedParams:Map<String, ResolvedIndexParameters>) {
		return switch node.conditionals {
			case Conditional(conditions, anyMode):
				matchConditions(conditions, anyMode, indexedParams);
			case ConditionalElse(_) | ConditionalDefault:
				true; // chain survivor (full mode) / passthrough — applyConditionalChains decides actual visibility (incremental)
			case NoConditional: return true;
		}
	}

	/** Incremental-mode counterpart of resolveConditionalChildren's full-mode chain walk:
	 *  instead of filtering, flags the @else/@default children whose chain position
	 *  currently LOSES so the sibling loop can route them into build()'s deferred path
	 *  (they must still exist for later chain flips, but must not eagerly evaluate their
	 *  expressions with out-of-guard params). Returns null when no child loses — the
	 *  common case, no allocation. Mirrors resolveVisibilityForChildren's chain logic. */
	function computeLosingChainArms(children:Array<Node>):Null<Array<Bool>> {
		var flags:Null<Array<Bool>> = null;
		var prevSiblingMatched = false;
		var anyConditionalSiblingMatched = false;
		for (i in 0...children.length) {
			var losing = false;
			switch children[i].conditionals {
				case Conditional(conditions, anyMode):
					final matched = matchConditions(conditions, anyMode, indexedParams);
					prevSiblingMatched = matched;
					if (matched) anyConditionalSiblingMatched = true;
				case ConditionalElse(extraConditions):
					if (!prevSiblingMatched) {
						if (extraConditions == null) {
							prevSiblingMatched = true;
							anyConditionalSiblingMatched = true;
						} else {
							final matched = matchConditions(extraConditions, false, indexedParams);
							losing = !matched;
							prevSiblingMatched = matched;
							if (matched) anyConditionalSiblingMatched = true;
						}
					} else {
						losing = true;
						prevSiblingMatched = true;
					}
				case ConditionalDefault:
					losing = anyConditionalSiblingMatched;
					anyConditionalSiblingMatched = false;
				case NoConditional:
					prevSiblingMatched = false;
					anyConditionalSiblingMatched = false;
			}
			if (losing) {
				if (flags == null) flags = [for (_ in 0...children.length) false];
				flags[i] = true;
			}
		}
		return flags;
	}

	// Resolves @else/@default chains: returns only the children that should be built
	// given the current indexedParams state. Regular Conditional and NoConditional nodes
	// are always included (their shouldBuildInFullMode check happens later in build/buildTileGroup).
	// ConditionalElse and ConditionalDefault are filtered here based on chain logic.
	function resolveConditionalChildren(children:Array<Node>, bakedOnce:Bool = false):Array<Node> {
		// In incremental mode, return ALL children so they're all built (visibility handled later).
		// Exception: inside a constant-count repeatable body (suppressConditionalTracking), the
		// loop-var conditionals are static once the loop var is bound, so fall through to build-time
		// chain filtering instead of deferring to applyConditionalChains. Likewise inside a
		// tileGroup (`bakedOnce`): baked once and never updated, so a losing @else/@default arm is
		// left out rather than baked beside the winner (BLD-26)
		if (incrementalMode && !suppressConditionalTracking && !bakedOnce)
			return children;

		var result:Array<Node> = [];
		var prevSiblingMatched = false;
		var anyConditionalSiblingMatched = false;

		for (childNode in children) {
			switch childNode.conditionals {
				case Conditional(conditions, anyMode):
					var matched = matchConditions(conditions, anyMode, indexedParams);
					prevSiblingMatched = matched;
					if (matched) anyConditionalSiblingMatched = true;
					result.push(childNode);

				case ConditionalElse(extraConditions):
					if (!prevSiblingMatched) {
						if (extraConditions == null) {
							// Bare @else - always matches when previous didn't
							prevSiblingMatched = true;
							anyConditionalSiblingMatched = true;
							result.push(childNode);
						} else {
							// @else(cond) - "else if", check additional conditions
							var matched = matchConditions(extraConditions, false, indexedParams);
							prevSiblingMatched = matched;
							if (matched) anyConditionalSiblingMatched = true;
							if (matched) result.push(childNode);
						}
					} else {
						// Previous sibling matched - skip this @else
						prevSiblingMatched = true;
					}

				case ConditionalDefault:
					if (!anyConditionalSiblingMatched) {
						result.push(childNode);
					}
					// Reset tracking for next conditional group
					anyConditionalSiblingMatched = false;

				case NoConditional:
					// Unconditional node - always build, reset tracking
					prevSiblingMatched = false;
					anyConditionalSiblingMatched = false;
					result.push(childNode);
			}
		}
		return result;
	}

	/** Validate tileGroup descendants up front: reject any conditional whose predicate
	 *  key isn't in `loopVarScope`. `buildTileGroup` bakes the subtree into a single
	 *  drawable and is never re-entered by the incremental-update path, so a conditional
	 *  on a mutable param would silently freeze on first build. `@switch(param)` has the
	 *  same problem — the arm is resolved once via `resolveMatchedSwitchArm` and never
	 *  re-evaluated. `loopVarScope` carries the repeatable/repeatable2d loop-var names
	 *  that ARE safe because they iterate at build time. Note: @finals are also rejected
	 *  as conditional keys — `matchSingleCondition` has no `ExpressionAlias` case, so
	 *  keying a conditional on a @final is broken everywhere (not just inside tileGroup);
	 *  catching it here with a clear message is a better diagnostic than the generic
	 *  "invalid param types" later. Throws `BuilderError` with `code="tilegroup_conditional"`. */
	function validateTileGroupSubtree(node:Node, loopVarScope:Array<String>):Void {
		inline function requireLoopVar(paramName:String, source:String):Void {
			if (loopVarScope.indexOf(paramName) < 0) {
				final kind = switch (indexedParams.get(paramName)) {
					case ExpressionAlias(_): '@final';
					case null: 'name';
					default: 'parameter';
				};
				throw builderErrorAt(node, '$source inside tileGroup references $kind "$paramName"; tileGroup descendants are baked at build time and never re-evaluated. Only repeatable/repeatable2d loop variables (which iterate at build time) are safe as conditional keys here — move the conditional outside the tileGroup, or key it on a loop variable.', "tilegroup_conditional");
			}
		}

		switch node.conditionals {
			case Conditional(conds, _):
				for (name => _ in conds) requireLoopVar(name, '@($name => ...)');
			case ConditionalElse(extraConds) if (extraConds != null):
				for (name => _ in extraConds) requireLoopVar(name, '@else($name => ...)');
			case ConditionalElse(_) | ConditionalDefault | NoConditional:
		}

		switch node.type {
			case SWITCH(paramName, arms):
				requireLoopVar(paramName, '@switch($paramName)');
				for (arm in arms)
					for (child in arm.children)
						validateTileGroupSubtree(child, loopVarScope);
			case REPEAT(varName, _):
				final innerScope = loopVarScope.concat([varName]);
				for (child in node.children) validateTileGroupSubtree(child, innerScope);
			case REPEAT2D(varNameX, varNameY, _, _):
				final innerScope = loopVarScope.concat([varNameX, varNameY]);
				for (child in node.children) validateTileGroupSubtree(child, innerScope);
			default:
				for (child in node.children) validateTileGroupSubtree(child, loopVarScope);
		}
	}

	/** Collect parameter references from a ReferenceableValue tree */
	static function collectParamRefs(rv:ReferenceableValue, result:Array<String>):Void {
		if (rv == null) return;
		switch rv {
			case RVReference(ref): result.push(ref);
			case EBinop(_, e1, e2): collectParamRefs(e1, result); collectParamRefs(e2, result);
			case RVParenthesis(e): collectParamRefs(e, result);
			case RVTernary(cond, t, f): collectParamRefs(cond, result); collectParamRefs(t, result); collectParamRefs(f, result);
			case EUnaryOp(_, e): collectParamRefs(e, result);
			// arrayRef may name an array-valued param; non-param names are dormant triggers.
			case RVElementOfArray(arrayRef, idx): result.push(arrayRef); collectParamRefs(idx, result);
			// $hero.out(…), $player.extraPoint(…): the element's name, which a context expands to the params that
			// decide what is read of it (extFeeds)
			case RVMethodCall(ref, "out" | "point" | "extraPoint", args):
				result.push(ref);
				for (a in args) collectParamRefs(a, result);
			case RVMethodCall(_, _, args): for (a in args) collectParamRefs(a, result);
			case RVChainedMethodCall(base, _, args):
				collectParamRefs(base, result);
				for (a in args) collectParamRefs(a, result);
			case RVCallbacks(name, defaultValue):
				collectParamRefs(name, result);
				if (defaultValue != null) collectParamRefs(defaultValue, result);
			case RVCallbacksWithIndex(name, index, defaultValue):
				collectParamRefs(name, result);
				collectParamRefs(index, result);
				if (defaultValue != null) collectParamRefs(defaultValue, result);
			case RVColor(_, _, index): collectParamRefs(index, result);
			case RVColorXY(_, _, x, y): collectParamRefs(x, result); collectParamRefs(y, result);
			case RVArray(refArr): for (e in refArr) collectParamRefs(e, result);
			default:
		}
	}

	/** Collects parameter references from a ConditionalValues (e.g. $ref in CoRange bounds). */
	static function collectConditionalValueParamRefs(cv:ConditionalValues, result:Array<String>):Void {
		switch cv {
			case CoRange(from, to, _, _):
				if (from != null) collectParamRefs(from, result);
				if (to != null) collectParamRefs(to, result);
			case CoNot(inner):
				collectConditionalValueParamRefs(inner, result);
			case CoAnyOf(values):
				for (v in values) collectConditionalValueParamRefs(v, result);
			case CoTrue(expr):
				collectParamRefs(expr, result);
			default: // CoEnums, CoIndex, CoValue, CoFlag, CoAny, CoStringValue — no RV refs
		}
	}

	/** Recursively collects parameter names referenced in conditions of a node and its descendants.
	    Includes both condition keys (param names) and value references (e.g. $level in CoRange bounds). */
	static function collectChildConditionalParamRefs(nodes:Array<Node>, result:Array<String>):Void {
		for (node in nodes) {
			switch node.conditionals {
				case Conditional(conditions, _):
					for (paramName => condValue in conditions) {
						if (result.indexOf(paramName) < 0) result.push(paramName);
						collectConditionalValueParamRefs(condValue, result);
					}
				case ConditionalElse(values):
					if (values != null)
						for (paramName => condValue in values) {
							if (result.indexOf(paramName) < 0) result.push(paramName);
							collectConditionalValueParamRefs(condValue, result);
						}
				case ConditionalDefault | NoConditional:
			}
			// A parameterized slot's body is its own scope: its conditionals are about the slot's
			// params, driven through the slot's own context, not the enclosing programmable's
			switch node.type {
				case SLOT(params, _) if (params != null):
					continue;
				default:
			}
			if (node.children != null)
				collectChildConditionalParamRefs(node.children, result);
		}
	}

	static function collectCoordinateParamRefs(coord:Coordinates, result:Array<String>):Void {
		if (coord == null) return;
		switch coord {
			case ZERO:
			case OFFSET(x, y): collectParamRefs(x, result); collectParamRefs(y, result);
			case LAYOUT(_, index): if (index != null) collectParamRefs(index, result);
			case SELECTED_GRID_POSITION(x, y): collectParamRefs(x, result); collectParamRefs(y, result);
			case SELECTED_HEX_CUBE(q, r, s): collectParamRefs(q, result); collectParamRefs(r, result); collectParamRefs(s, result);
			case SELECTED_HEX_OFFSET(col, row, _): collectParamRefs(col, result); collectParamRefs(row, result);
			case SELECTED_HEX_DOUBLED(col, row): collectParamRefs(col, result); collectParamRefs(row, result);
			case SELECTED_HEX_PIXEL(x, y): collectParamRefs(x, result); collectParamRefs(y, result);
			case SELECTED_HEX_CORNER(count, factor): collectParamRefs(count, result); collectParamRefs(factor, result);
			case SELECTED_HEX_EDGE(dir, factor): collectParamRefs(dir, result); collectParamRefs(factor, result);
			case SELECTED_HEX_CELL_CORNER(cell, cornerIndex, factor):
				collectCoordinateParamRefs(cell, result); collectParamRefs(cornerIndex, result); collectParamRefs(factor, result);
			case SELECTED_HEX_CELL_EDGE(cell, direction, factor):
				collectCoordinateParamRefs(cell, result); collectParamRefs(direction, result); collectParamRefs(factor, result);
			case NAMED_COORD(_, coord): collectCoordinateParamRefs(coord, result);
			case WITH_OFFSET(base, offsetX, offsetY):
				collectCoordinateParamRefs(base, result); collectParamRefs(offsetX, result); collectParamRefs(offsetY, result);
			// the element's name, expanded by a context to the params that decide its point (extFeeds)
			case EXTRA_POINT_REF(elementName, _, fallback):
				result.push(elementName);
				if (fallback != null) collectCoordinateParamRefs(fallback, result);
			case EXTRA_POINT_ANIM(_, _, _, selector, fallback):
				if (selector != null) for (_ => v in selector) collectParamRefs(v, result);
				if (fallback != null) collectCoordinateParamRefs(fallback, result);
			// the ext's name, expanded likewise
			case EXT_POINT(elementName, _):
				result.push(elementName);
		}
	}

	static function collectFilterParamRefs(filter:FilterType, result:Array<String>):Void {
		if (filter == null) return;
		switch (filter) {
			case FilterNone:
			case FilterGroup(filters):
				for (f in filters) collectFilterParamRefs(f, result);
			case FilterOutline(size, color):
				collectParamRefs(size, result);
				collectParamRefs(color, result);
			case FilterSaturate(v):
				collectParamRefs(v, result);
			case FilterBrightness(v):
				collectParamRefs(v, result);
			case FilterGrayscale(v):
				collectParamRefs(v, result);
			case FilterHue(v):
				collectParamRefs(v, result);
			case FilterGlow(color, alpha, radius, gain, quality, _, _):
				collectParamRefs(color, result);
				collectParamRefs(alpha, result);
				collectParamRefs(radius, result);
				collectParamRefs(gain, result);
				collectParamRefs(quality, result);
			case FilterBlur(radius, gain, quality, linear):
				collectParamRefs(radius, result);
				collectParamRefs(gain, result);
				collectParamRefs(quality, result);
				collectParamRefs(linear, result);
			case FilterDropShadow(distance, angle, color, alpha, radius, gain, quality, _):
				collectParamRefs(distance, result);
				collectParamRefs(angle, result);
				collectParamRefs(color, result);
				collectParamRefs(alpha, result);
				collectParamRefs(radius, result);
				collectParamRefs(gain, result);
				collectParamRefs(quality, result);
			case FilterPixelOutline(mode, _):
				switch (mode) {
					case POKnockout(color, knockout):
						collectParamRefs(color, result);
						collectParamRefs(knockout, result);
					case POInlineColor(color, inlineColor):
						collectParamRefs(color, result);
						collectParamRefs(inlineColor, result);
				}
			case FilterPaletteReplace(_, _, sourceRow, replacementRow):
				collectParamRefs(sourceRow, result);
				collectParamRefs(replacementRow, result);
			case FilterColorListReplace(sourceColors, replacementColors):
				for (c in sourceColors) collectParamRefs(c, result);
				for (c in replacementColors) collectParamRefs(c, result);
			case FilterCustom(_, args):
				for (a in args) collectParamRefs(a.value, result);
		}
	}

	static function collectGraphicsElementParamRefs(element:GraphicsElement, result:Array<String>):Void {
		switch element {
			case GERect(color, style, width, height):
				collectParamRefs(color, result); collectParamRefs(width, result); collectParamRefs(height, result);
				collectGraphicsStyleParamRefs(style, result);
			case GEPolygon(color, style, points):
				collectParamRefs(color, result); collectGraphicsStyleParamRefs(style, result);
				for (p in points) collectCoordinateParamRefs(p, result);
			case GECircle(color, style, radius):
				collectParamRefs(color, result); collectParamRefs(radius, result);
				collectGraphicsStyleParamRefs(style, result);
			case GEEllipse(color, style, width, height):
				collectParamRefs(color, result); collectParamRefs(width, result); collectParamRefs(height, result);
				collectGraphicsStyleParamRefs(style, result);
			case GEArc(color, style, radius, startAngle, arcAngle):
				collectParamRefs(color, result); collectParamRefs(radius, result);
				collectParamRefs(startAngle, result); collectParamRefs(arcAngle, result);
				collectGraphicsStyleParamRefs(style, result);
			case GERoundRect(color, style, width, height, radius):
				collectParamRefs(color, result); collectParamRefs(width, result); collectParamRefs(height, result);
				collectParamRefs(radius, result); collectGraphicsStyleParamRefs(style, result);
			case GELine(color, lineWidth, start, end):
				collectParamRefs(color, result); collectParamRefs(lineWidth, result);
				collectCoordinateParamRefs(start, result); collectCoordinateParamRefs(end, result);
		}
	}

	/** The params a shape's `edge:` uses (none for a plain edge). **/
	static function collectGraphicsEdgeParamRefs(edge:Null<GraphicsEdge>, result:Array<String>):Void {
		if (edge == null)
			return;
		for (style in [edge.rough, edge.fringe])
			if (style != null) {
				collectParamRefs(style.size, result);
				collectParamRefs(style.step, result);
				collectParamRefs(style.seed, result);
			}
	}

	static function collectGraphicsStyleParamRefs(style:GraphicsStyle, result:Array<String>):Void {
		switch style {
			case GSLineWidth(lw): collectParamRefs(lw, result);
			case GSFilled:
		}
	}

	static function collectTileSourceParamRefs(tileSource:TileSource, result:Array<String>):Void {
		switch tileSource {
			case TSFile(filename): collectParamRefs(filename, result);
			case TSSheet(sheet, name): collectParamRefs(sheet, result); collectParamRefs(name, result);
			case TSSheetWithIndex(sheet, name, index): collectParamRefs(sheet, result); collectParamRefs(name, result); collectParamRefs(index, result);
			case TSGenerated(type):
				switch type {
					case SolidColor(w, h, color): collectParamRefs(w, result); collectParamRefs(h, result); collectParamRefs(color, result);
					case Cross(w, h, color, thickness): collectParamRefs(w, result); collectParamRefs(h, result); collectParamRefs(color, result); collectParamRefs(thickness, result);
					case SolidColorWithText(w, h, color, text, textColor, font):
						collectParamRefs(w, result); collectParamRefs(h, result); collectParamRefs(color, result);
						collectParamRefs(text, result); collectParamRefs(textColor, result); collectParamRefs(font, result);
					case ShaderGround(_, w, h, args):
						collectParamRefs(w, result); collectParamRefs(h, result);
						for (a in args) collectParamRefs(a.value, result);
					case AutotileRef(autotileName, index):
						collectParamRefs(autotileName, result); collectParamRefs(index, result);
					case AutotileRegionSheet(autotileName, scale, font, fontColor):
						collectParamRefs(autotileName, result); collectParamRefs(scale, result);
						collectParamRefs(font, result); collectParamRefs(fontColor, result);
				}
			case TSReference(varName): result.push(varName);
			case TSPivot(_, _, inner): collectTileSourceParamRefs(inner, result);
			#if !macro
			case TSTile(_):
			#end
		}
	}

	static function collectPixelShapesParamRefs(shapes:Array<PixelShapes>, result:Array<String>):Void {
		for (s in shapes) {
			switch s {
				case LINE(line):
					collectCoordinateParamRefs(line.start, result);
					collectCoordinateParamRefs(line.end, result);
					collectParamRefs(line.color, result);
				case RECT(rect) | FILLED_RECT(rect):
					collectCoordinateParamRefs(rect.start, result);
					collectParamRefs(rect.width, result);
					collectParamRefs(rect.height, result);
					collectParamRefs(rect.color, result);
				case PIXEL(pixel):
					collectCoordinateParamRefs(pixel.pos, result);
					collectParamRefs(pixel.color, result);
			}
		}
	}

	/** Track param-dependent expressions for incremental updates. `offsetX`/`offsetY`: what an
	 *  enclosing repeatable adds to the element's position after the build
	 *  (pendingIterationOffsetX/Y); the tracked position adds it as well. */
	function trackIncrementalExpressions(node:Node, object:h2d.Object, builtObject:BuiltHeapsComponent, offsetX:Float = 0, offsetY:Float = 0):Void {
		final ctx = incrementalContext;
		if (ctx == null) return;

		switch node.type {
			case TEXT(textDef):
				final textRefs:Array<String> = [];
				collectParamRefs(textDef.text, textRefs);
				collectParamRefs(textDef.color, textRefs);
				collectTextBoxRefs(textDef, node, textRefs);
				if (textRefs.length > 0) {
					final t = switch builtObject { case HeapsText(t): t; default: null; };
					if (t != null) {
						final textDefCapture = textDef;
						final nodeCapture = node;
						ctx.trackExpression(() -> {
							applyTextAlignWidth(t, textDefCapture, nodeCapture, MultiAnimParser.getGridCoordinateSystem(nodeCapture));
							t.text = resolveAsString(textDefCapture.text);
							bh.base.HeapsUtils.setTextColor(t, resolveAsColorInteger(textDefCapture.color));
							if (textDefCapture.autoFitFonts != null)
								applyAutoFit(t, textDefCapture, nodeCapture);
						}, textRefs, object);
					}
				}
			case RICHTEXT(textDef):
				final textRefs:Array<String> = [];
				collectParamRefs(textDef.text, textRefs);
				collectParamRefs(textDef.color, textRefs);
				if (textDef.styles != null) {
					for (style in textDef.styles) {
						if (style.color != null) collectParamRefs(style.color, textRefs);
						if (style.fontName != null) collectParamRefs(style.fontName, textRefs);
					}
				}
				if (textDef.images != null) {
					for (img in textDef.images) {
						switch img.tileSource {
							case TSReference(varName): if (textRefs.indexOf(varName) < 0) textRefs.push(varName);
							default:
						}
					}
				}
				collectTextBoxRefs(textDef, node, textRefs);
				if (textRefs.length > 0) {
					final t = switch builtObject { case HeapsText(t): t; default: null; };
					if (t != null) {
						final textDefCapture = textDef;
						final nodeCapture = node;
						final styleNames = TextMarkupConverter.styleNamesOf(textDef.styles);
						ctx.trackExpression(() -> {
							applyTextAlignWidth(t, textDefCapture, nodeCapture, MultiAnimParser.getGridCoordinateSystem(nodeCapture));
							final rawText = resolveAsString(textDefCapture.text);
							t.text = TextMarkupConverter.convert(rawText, styleNames);
							bh.base.HeapsUtils.setTextColor(t, resolveAsColorInteger(textDefCapture.color));
							if (textDefCapture.styles != null) {
								final ht:HtmlText = cast t;
								for (style in textDefCapture.styles) {
									final c:Null<Int> = if (style.color != null) resolveAsColorInteger(style.color) & 0xFFFFFF else null;
									final f:Null<String> = if (style.fontName != null) resolveAsString(style.fontName) else null;
									ht.defineHtmlTag(style.name, c, f);
								}
							}
							if (textDefCapture.images != null) {
								final ht:HtmlText = cast t;
								final imageMap = new haxe.ds.StringMap<h2d.Tile>();
								for (img in textDefCapture.images) {
									imageMap.set(img.name, loadTileSource(img.tileSource));
								}
								ht.loadImage = (url) -> cast imageMap.get(url);
								ht.text = ht.text; // force re-render after image map change
							}
							if (textDefCapture.autoFitFonts != null)
								applyAutoFit(t, textDefCapture, nodeCapture);
						}, textRefs, object);
					}
				}
			case NINEPATCH(sheet, tilename, width, height, _, index, fps):
				final npRefs:Array<String> = [];
				collectParamRefs(width, npRefs);
				collectParamRefs(height, npRefs);
				// The sheet, the cell and the frame: a change reloads the nine-patch and puts its
				// tile and borders on the grid that is drawn (`ninepatch("ui", "button_" + $style, …)`).
				final srcRefs:Array<String> = [];
				collectParamRefs(sheet, srcRefs);
				collectParamRefs(tilename, srcRefs);
				if (index != null) collectParamRefs(index, srcRefs);
				// `fps: $speed`: the rate the frames play at, set in place as codegen does
				final fpsRefs:Array<String> = [];
				if (fps != null) collectParamRefs(fps, fpsRefs);
				if (npRefs.length > 0 || srcRefs.length > 0 || fpsRefs.length > 0) {
					final sg = switch builtObject { case NinePatch(sg): sg; default: null; };
					if (sg != null) {
						if (fpsRefs.length > 0 && Std.isOfType(sg, bh.base.AnimatedScaleGrid)) {
							final anim:bh.base.AnimatedScaleGrid = cast sg;
							final fpsCapture:Null<ReferenceableValue> = fps;
							ctx.trackExpression(() -> {
								if (fpsCapture != null) anim.fps = resolveAsNumber(fpsCapture);
							}, fpsRefs, object);
						}
						if (npRefs.length > 0) {
							final wCapture = width;
							final hCapture = height;
							ctx.trackExpression(() -> {
								sg.width = resolveAsNumber(wCapture);
								sg.height = resolveAsNumber(hCapture);
							}, npRefs, object);
						}
						if (srcRefs.length > 0) {
							final sheetCapture = sheet;
							final tileCapture = tilename;
							final indexCapture = index;
							ctx.trackExpression(() -> {
								final sheetName = resolveAsString(sheetCapture);
								final tileName = resolveAsString(tileCapture);
								if (Std.isOfType(sg, bh.base.AnimatedScaleGrid)) {
									final anim:bh.base.AnimatedScaleGrid = cast sg;
									final fresh = load9PatchAnimated(sheetName, tileName, anim.fps);
									anim.frames.resize(0);
									for (t in fresh.frames) anim.frames.push(t);
									copyNinePatchBorders(fresh, sg);
									anim.seek(indexCapture == null ? 0 : resolveAsInteger(indexCapture));
								} else {
									final fresh = load9Patch(sheetName, tileName, indexCapture == null ? 0 : resolveAsInteger(indexCapture));
									copyNinePatchBorders(fresh, sg);
									sg.tile = fresh.tile;
								}
							}, srcRefs, object);
						}
					}
				}
			case BITMAP(tileSource, hAlign, vAlign):
				final bmpRefs:Array<String> = [];
				collectTileSourceParamRefs(tileSource, bmpRefs);
				if (bmpRefs.length > 0) {
					final bmp = switch builtObject { case HeapsBitmap(bmp): bmp; default: null; };
					if (bmp != null) {
						switch tileSource {
							case TSGenerated(SolidColor(w, h, color)):
								final wCapture = w;
								final hCapture = h;
								final colorCapture = color;
								final hAlignCapture = hAlign;
								final vAlignCapture = vAlign;
								ctx.trackExpression(() -> {
									final tile = bh.base.HeapsUtils.colorTile(resolveAsColorInteger(colorCapture),
										resolveAsInteger(wCapture), resolveAsInteger(hCapture));
									// A fresh tile each time: aligned in place, as the first build's tile.sub() does
									tile.dx = switch hAlignCapture {
										case Left: 0.;
										case Right: -tile.width;
										case Center: -(tile.width * .5);
									};
									tile.dy = switch vAlignCapture {
										case Top: 0.;
										case Center: -(tile.height * .5);
										case Bottom: -tile.height;
									};
									bmp.tile = tile;
								}, bmpRefs, object);
							default:
								// A ground (generated(shader(…))) takes its size here, aligned as any tile, and its shader set in place
								final tileSourceCapture = tileSource;
								final hAlignCapture = hAlign;
								final vAlignCapture = vAlign;
								final hasPivot = tileSource.match(TSPivot(_, _, _));
								ctx.trackExpression(() -> {
									final tile = loadTileSource(tileSourceCapture);
									// a picture whose atlas entry says `origin: frame`: placed in its frame, as on the first build
									final frame = framedSheetFrame(tileSourceCapture);
									final ax = frameAnchorX(tileSourceCapture, hAlignCapture);
									final ay = frameAnchorY(tileSourceCapture, vAlignCapture);
									if (frame != null) {
										bmp.tile = bh.base.FramedBitmap.placed(tile, frame, ax, ay);
									} else {
										// A pivot()'s tile keeps the offset pivot() gave it, as on the first build
										final dh:Float = if (hasPivot) tile.dy else switch vAlignCapture {
											case Top: 0.;
											case Center: -(tile.height * .5);
											case Bottom: -tile.height;
										};
										final wh:Float = if (hasPivot) tile.dx else switch hAlignCapture {
											case Left: 0.;
											case Right: -tile.width;
											case Center: -(tile.width * .5);
										};
										bmp.tile = tile.sub(0, 0, tile.width, tile.height, wh, dh);
									}
									if (Std.isOfType(bmp, bh.base.FramedBitmap))
										(cast bmp : bh.base.FramedBitmap).setFrame(frame, ax, ay);
									switch tileSourceCapture {
										case TSGenerated(ShaderGround(name, _, _, args)): bmp.filter = groundFilter(bmp.filter, name, args);
										default:
									}
								}, bmpRefs, object);
						}
					}
				}
			case GRAPHICS(elements):
				// Always register redraw for Graphics — h2d.Graphics clears content on
				// onRemove(), so we need to re-draw after removeChild when a conditional
				// element is re-added to the scene graph.
				final gfxRefs:Array<String> = [];
				for (item in elements) {
					collectCoordinateParamRefs(item.pos, gfxRefs);
					collectGraphicsElementParamRefs(item.element, gfxRefs);
					collectGraphicsEdgeParamRefs(item.edge, gfxRefs);
				}
				final g:Null<h2d.Graphics> = switch builtObject { case HeapsObject(obj) if (Std.isOfType(obj, h2d.Graphics)): cast obj; default: null; };
				if (g != null) {
					final elementsCapture = elements;
					final gridCapture = MultiAnimParser.getGridCoordinateSystem(node);
					final hexCapture = MultiAnimParser.getHexCoordinateSystem(node);
					ctx.trackExpression(() -> {
						g.clear();
						drawGraphicsElements(g, elementsCapture, gridCapture, hexCapture);
					}, gfxRefs, object);
				}
			case PIXELS(shapes):
				final pxRefs:Array<String> = [];
				collectPixelShapesParamRefs(shapes, pxRefs);
				if (pxRefs.length > 0) {
					final pl = switch builtObject { case Pixels(p): p; default: null; };
					if (pl != null) {
						final shapesCapture = shapes;
						final gridCapture = MultiAnimParser.getGridCoordinateSystem(node);
						final hexCapture = MultiAnimParser.getHexCoordinateSystem(node);
						final _nodeScale = node.scale;
						final pixelScaleCapture:Float = _nodeScale != null ? resolveAsNumber(_nodeScale) : 1.0;
						final _nodeScaleY = node.scaleY;
						final pixelScaleYCapture:Float = _nodeScaleY != null ? resolveAsNumber(_nodeScaleY) : pixelScaleCapture;
						ctx.trackExpression(() -> {
							final result = drawPixels(shapesCapture, gridCapture, hexCapture);
							pl.tile = result.pixelLines.tile;
							pl.data = result.pixelLines.data;
							// Update constraint size so Bitmap doesn't stretch the new tile to the old canvas dimensions
							pl.width = result.pixelLines.tile.width;
							pl.height = result.pixelLines.tile.height;
							// The shapes may start elsewhere now (a width from a param): moved by that,
							// keeping the element's position and its repeat offset
							pl.moveShapesTo(result.minX * pixelScaleCapture, result.minY * pixelScaleYCapture);
						}, pxRefs, object);
					}
				}
			case MASK(width, height):
				final mRefs:Array<String> = [];
				collectParamRefs(width, mRefs);
				collectParamRefs(height, mRefs);
				if (mRefs.length > 0) {
					final m = switch builtObject { case HeapsMask(mm): mm; default: null; };
					if (m != null) {
						final wCapture = width;
						final hCapture = height;
						ctx.trackExpression(() -> {
							m.width = Math.round(resolveAsNumber(wCapture));
							m.height = Math.round(resolveAsNumber(hCapture));
						}, mRefs, object);
					}
				}
			case FLOW(maxWidth, maxHeight, minWidth, minHeight, lineHeight, colWidth, _, paddingTop, paddingBottom, paddingLeft, paddingRight,
				horizontalSpacing, verticalSpacing, _, _, _, _, _, _, _, _, _, _, _):
				final f = switch builtObject { case HeapsFlow(ff): ff; default: null; };
				if (f != null) {
					inline function trackInt(rv:ReferenceableValue, apply:Int -> Void):Void {
						if (rv == null) return;
						final refs:Array<String> = [];
						collectParamRefs(rv, refs);
						if (refs.length == 0) return;
						final rvCapture = rv;
						ctx.trackExpression(() -> apply(resolveAsInteger(rvCapture)), refs, object);
					}
					trackInt(maxWidth,          v -> f.maxWidth = v);
					trackInt(maxHeight,         v -> f.maxHeight = v);
					trackInt(minWidth,          v -> f.minWidth = v);
					trackInt(minHeight,         v -> f.minHeight = v);
					trackInt(lineHeight,        v -> f.lineHeight = v);
					trackInt(colWidth,          v -> f.colWidth = v);
					trackInt(paddingTop,        v -> f.paddingTop = v);
					trackInt(paddingBottom,     v -> f.paddingBottom = v);
					trackInt(paddingLeft,       v -> f.paddingLeft = v);
					trackInt(paddingRight,      v -> f.paddingRight = v);
					trackInt(horizontalSpacing, v -> f.horizontalSpacing = v);
					trackInt(verticalSpacing,   v -> f.verticalSpacing = v);
				}
			case INTERACTIVE(width, height, id, _, metadata):
				// Track w/h only — id + metadata stay frozen at construction because
				// UIInteractiveWrapper caches them at registration time. Hit-test path
				// re-reads w/h from multiAnimType on every containsPoint() call, so
				// reassigning the enum with new dims propagates without wrapper rewiring.
				final iRefs:Array<String> = [];
				collectParamRefs(width, iRefs);
				collectParamRefs(height, iRefs);
				if (iRefs.length > 0) {
					final mao = switch builtObject { case HeapsObject(o) if (Std.isOfType(o, MAObject)): (cast o : MAObject); default: null; };
					if (mao != null) {
						final wCapture = width;
						final hCapture = height;
						ctx.trackExpression(() -> {
							final newW = resolveAsInteger(wCapture);
							final newH = resolveAsInteger(hCapture);
							switch mao.multiAnimType {
								case MAInteractive(_, _, keepId, keepMeta):
									mao.multiAnimType = MAInteractive(newW, newH, keepId, keepMeta);
								default:
							}
						}, iRefs, object);
					}
				}
				// Mark id + metadata value refs as incremental-unsupported.
				final idRefs:Array<String> = [];
				collectParamRefs(id, idRefs);
				for (r in idRefs) ctx.markParamUntracked(r, "interactive id");
				if (metadata != null) {
					for (entry in metadata) {
						final kRefs:Array<String> = [];
						collectParamRefs(entry.key, kRefs);
						for (r in kRefs) ctx.markParamUntracked(r, "interactive metadata key");
						final vRefs:Array<String> = [];
						collectParamRefs(entry.value, vRefs);
						for (r in vRefs) ctx.markParamUntracked(r, "interactive metadata value");
					}
				}
			case STATEANIM(filename, initialState, selectorReferences, seek):
				// initialState replays the animation; a selector changes that state in place
				// (AnimationSM.setState keeps the frame when the animation's length allows). The
				// filename stays frozen — changing it would require a full detach/rebuild — so a
				// parameter it is built from cannot be changed after the build. A `frame:` /
				// `progress:` holds it: its params move it, and a replay or a state change holds it
				// again where the value says (in any order within a batch).
				final fRefs:Array<String> = [];
				collectParamRefs(filename, fRefs);
				for (r in fRefs) ctx.markParamUntracked(r, "stateanim file");
				final sm = switch builtObject { case StateAnim(a): a; default: null; };
				final sRefs:Array<String> = [];
				collectParamRefs(initialState, sRefs);
				if (sRefs.length > 0) {
					if (sm != null) {
						final initCapture = initialState;
						// A restart: replayed on a show only when its param changed meanwhile
						ctx.trackExpression(() -> {
							sm.play(resolveAsString(initCapture));
							if (seek != null) seekStateAnim(sm, seek);
						}, sRefs, object, true);
					}
				}
				if (selectorReferences != null) {
					for (k => v in selectorReferences) {
						final selRefs:Array<String> = [];
						collectParamRefs(v, selRefs);
						if (selRefs.length == 0)
							continue;
						if (sm != null) {
							final key = k;
							final valueCapture = v;
							ctx.trackExpression(() -> {
								sm.setState(key, resolveAsString(valueCapture));
								if (seek != null) seekStateAnim(sm, seek);
							}, selRefs, object);
						} else
							for (r in selRefs) ctx.markParamUntracked(r, 'stateanim selector "$k"');
					}
				}
				if (seek != null) {
					final seekRefs:Array<String> = [];
					collectParamRefs(StateAnimSeekTools.value(seek), seekRefs);
					if (seekRefs.length > 0) {
						if (sm != null)
							ctx.trackExpression(() -> seekStateAnim(sm, seek), seekRefs, object);
						else
							for (r in seekRefs) ctx.markParamUntracked(r, StateAnimSeekTools.reason(seek));
					}
				}
			case STATEANIM_CONSTRUCT(initialState, construct, _):
				final sRefs:Array<String> = [];
				collectParamRefs(initialState, sRefs);
				if (sRefs.length > 0) {
					final sm = switch builtObject { case StateAnim(a): a; default: null; };
					if (sm != null) {
						final initCapture = initialState;
						ctx.trackExpression(() -> {
							sm.play(resolveAsString(initCapture));
						}, sRefs, object, true);
					}
				}
				if (construct != null) {
					for (key => value in construct) {
						switch value {
							case IndexedSheet(_, animName, fps, _, _):
								final aRefs:Array<String> = [];
								collectParamRefs(animName, aRefs);
								for (r in aRefs) ctx.markParamUntracked(r, 'stateanim_construct animName "$key"');
								final fRefs:Array<String> = [];
								collectParamRefs(fps, fRefs);
								for (r in fRefs) ctx.markParamUntracked(r, 'stateanim_construct fps "$key"');
						}
					}
				}
			default:
		}

		// Track position if it references params
		final _pos = node.pos;
		if (_pos != null) {
			final posRefs:Array<String> = [];
			collectCoordinateParamRefs(_pos, posRefs);
			if (posRefs.length > 0) {
				final posCapture = _pos;
				final nodeCapture = node;
				final gcs = MultiAnimParser.getGridCoordinateSystem(node);
				final hcs = MultiAnimParser.getHexCoordinateSystem(node);
				// pixels stand where their shapes start past the position
				final pixelLines:Null<bh.base.PixelLine.PixelLines> = switch builtObject {
					case Pixels(pl): pl;
					default: null;
				};
				ctx.trackExpression(() -> {
					// NAMED_COORD / EXTRA_POINT_REF resolution walks `currentNode`'s parent
					// chain. Restore it for the closure so re-resolution finds the same
					// coordinate systems and named refs as the original build.
					final prev = currentNode;
					currentNode = nodeCapture;
					try {
						final p = calculatePosition(posCapture, gcs, hcs);
						object.x = p.x + offsetX + (pixelLines == null ? 0 : pixelLines.shapesX);
						object.y = p.y + offsetY + (pixelLines == null ? 0 : pixelLines.shapesY);
					} catch (e:Dynamic) {
						currentNode = prev;
						throw e;
					}
					currentNode = prev;
					ctx.ownPropsWritten(object, nodeCapture, true);
				}, posRefs, object);
			}
		}

		// Track scale/rotation/alpha/filter/tint if they reference params
		trackExtendedFormExpressions(node, object);
	}

	/** Register a tracked expression so $param-driven extended-form properties
	 *  (scale/rotation/alpha/tint/filter) re-apply on setParameter. Shared by
	 *  trackIncrementalExpressions (child nodes) and the programmable root path in
	 *  startBuild — root-level `scale:` / `alpha:` / ... on `programmable()` are applied
	 *  once at build but, without this, never re-fire (the builder counterpart of the
	 *  codegen root-tint refire). No-op outside incremental mode or when no refs.
	 *
	 *  `gateVisibility`: when true, the tracked is skipped during applyUpdates while its
	 *  object is detached (parent == null — the per-child default; addToGraph replays on
	 *  re-attach). The programmable root passes false: the root has no parent, and
	 *  re-applying scale/alpha to the root is a harmless field write that should
	 *  always reflect current params regardless of whether the result is in a scene. */
	function trackExtendedFormExpressions(node:Node, object:h2d.Object, gateVisibility:Bool = true):Void {
		final ctx = incrementalContext;
		if (ctx == null) return;
		final extRefs:Array<String> = [];
		final _scale = node.scale; if (_scale != null) collectParamRefs(_scale, extRefs);
		final _scaleY = node.scaleY; if (_scaleY != null) collectParamRefs(_scaleY, extRefs);
		final _rotation = node.rotation; if (_rotation != null) collectParamRefs(_rotation, extRefs);
		final _alpha = node.alpha; if (_alpha != null) collectParamRefs(_alpha, extRefs);
		final _tint = node.tint; if (_tint != null) collectParamRefs(_tint, extRefs);
		final _filter = node.filter; if (_filter != null) collectFilterParamRefs(_filter, extRefs);
		if (extRefs.length > 0) {
			ctx.trackExpression(() -> {
				applyExtendedFormProperties(object, node, true);
				ctx.ownPropsWritten(object, node, false);
			}, extRefs, gateVisibility ? object : null);
		}
	}

	/** A staticRef is built once, as a whole, never incrementally. Inside an incremental build, a
	 *  target or argument that uses the enclosing programmable's parameters must still follow them:
	 *  the reference is put in a container and built again into it when one of those parameters
	 *  changes. Returns the container, or null when there is nothing to follow (not an incremental
	 *  build, or a target and arguments that use no parameter). A staticRef with children of its own
	 *  is not rebuilt (they would be lost with the old build): changing such a parameter is refused. */
	function trackStaticRefRebuild(node:Node, externalReference:Null<String>, progRefRV:ReferenceableValue,
			parameters:Map<String, ReferenceableValue>, built:h2d.Object, ir:InternalBuilderResults):Null<h2d.Object> {
		final ctx = incrementalContext;
		if (!incrementalMode || ctx == null)
			return null;
		final names:Array<String> = [];
		collectParamRefs(progRefRV, names);
		for (value in parameters)
			collectParamRefs(value, names);
		// Only the programmable's own params can change: a loop variable (`num=>$i`) or a @final is
		// fixed at build time, and a staticRef using only those is left as built (codegen does the
		// same). The parser rejects a loop variable named like a param, so a name is one or the other.
		final refs:Array<String> = [];
		for (n in expandFinalAliases(names))
			if (ctx.hasParameter(n) && refs.indexOf(n) < 0)
				refs.push(n);
		if (refs.length == 0)
			return null;
		if (node.children != null && node.children.length > 0) {
			for (r in refs)
				ctx.markParamUntracked(r, "staticRef with children: target or parameter");
			return null;
		}
		final container = new h2d.Object();
		container.addChild(built);
		// Loop variables and nested @finals are gone by the time a parameter changes: keep their
		// values from now, under the context's live parameters.
		final scope = indexedParams.copy();
		final capturedBP = builderParams;
		var current = built;
		ctx.trackExpression(() -> {
			final live = scope.copy();
			for (k => v in indexedParams)
				live.set(k, v);
			final saved = indexedParams;
			indexedParams = live;
			try {
				final reference = resolveRefName(progRefRV);
				final target = importedBuilder(externalReference, node);
				checkRefTarget(node, "staticRef", target, progRefRV, reference);
				final freshResult = target.buildWithParameters(reference, parameters, capturedBP, live, false, this);
				final fresh = freshResult?.object;
				if (fresh == null)
					throw builderErrorAt(node, 'could not build staticRef $reference');
				// another target may have other layers: the names checked again
				hideRefLayers(node, "staticRef", reference, fresh, true);
				ctx.cleanupDestroyedSubtree(ir, current);
				current.remove();
				container.addChild(fresh);
				current = fresh;
				for (o in freshResult.getInteractives())
					ir.interactives.push(o);
			} catch (e:Dynamic) {
				indexedParams = saved;
				throw e;
			}
			indexedParams = saved;
		}, refs, container, true);
		return container;
	}

	/** Every parameter reference in a node's values and in its subtree's: its payload, whatever kind it
	 *  is, its position, scale, rotation, alpha, tint, filter, `@flow.*` offset and settings, and its
	 *  children's (a nested `@switch`'s arms with their patterns and conditions too). Exhaustive over
	 *  NodeType, so a new kind must say what it reads. For what is built whole and so must be built
	 *  again on a change (a `@switch` arm, a gated constant repeat's body; collectSubtreeParamRefs): a
	 *  loop variable or a slot's own param may be among them, never changed by the context.
	 *  `inPlace`: nodes whose shader values are left out (a `@switch` arm's shaders set in place);
	 *  `extInPlace`: exts whose inputs are (all but a file, of a point that is installed). */
	static function collectNodeParamRefs(node:Node, ?inPlace:Array<Node>, ?extInPlace:Array<Node>):Array<String> {
		final shaderSetInPlace = inPlace != null && inPlace.indexOf(node) >= 0;
		final refs:Array<String> = [];
		inline function addRef(ref:String) {
			if (refs.indexOf(ref) < 0) refs.push(ref);
		}
		inline function addRefs(arr:Array<String>) {
			for (r in arr) addRef(r);
		}
		final value = (rv:Null<ReferenceableValue>) -> if (rv != null) collectParamRefs(rv, refs);
		final tile = (ts:TileSource) -> collectTileSourceParamRefs(ts, refs);
		final name = (n:String) -> addRef(n);
		// A value, so the compiler holds the switch to every NodeType
		final kindRead:Bool = switch node.type {
			case FLOW(maxW, maxH, minW, minH, lineH, colW, _, padTop, padBottom, padLeft, padRight, hSpacing, vSpacing, _, _, bgSheet, bgTile, _, _, _, _, _, _, _):
				for (v in [maxW, maxH, minW, minH, lineH, colW, padTop, padBottom, padLeft, padRight, hSpacing, vSpacing, bgSheet, bgTile])
					value(v);
				true;
			case SPACER(w, h):
				value(w);
				value(h);
				true;
			case MASK(w, h):
				value(w);
				value(h);
				true;
			case BITMAP(tileSource, _, _):
				switch tileSource {
					case TSGenerated(ShaderGround(_, w, h, _)) if (shaderSetInPlace):
						// its size makes the tile again; its shader's values are set in place
						value(w);
						value(h);
					default:
						tile(tileSource);
				}
				true;
			case TEXT(t) | RICHTEXT(t):
				NodeValueTools.textValues(t, value, tile);
				true;
			case NINEPATCH(sheet, tilename, width, height, _, index, fps):
				value(sheet);
				value(tilename);
				value(width);
				value(height);
				value(index);
				value(fps);
				true;
			case GRAPHICS(elements):
				for (item in elements) {
					collectCoordinateParamRefs(item.pos, refs);
					collectGraphicsElementParamRefs(item.element, refs);
					collectGraphicsEdgeParamRefs(item.edge, refs);
				}
				true;
			case PIXELS(shapes):
				collectPixelShapesParamRefs(shapes, refs);
				true;
			case PARTICLES(particles):
				NodeValueTools.particlesValues(particles, value, tile);
				true;
			case REPEAT(_, repeatType):
				NodeValueTools.repeatValues(repeatType, value, name);
				true;
			case REPEAT2D(_, _, repeatTypeX, repeatTypeY):
				NodeValueTools.repeatValues(repeatTypeX, value, name);
				NodeValueTools.repeatValues(repeatTypeY, value, name);
				true;
			case STATIC_REF(_, programmableRef, parameters) | DYNAMIC_REF(_, programmableRef, parameters):
				// Keys are the target's param names; the values carry this programmable's refs
				value(programmableRef);
				for (v in parameters)
					value(v);
				true;
			case INTERACTIVE(width, height, id, _, metadata):
				value(width);
				value(height);
				value(id);
				if (metadata != null)
					for (entry in metadata) {
						value(entry.key);
						value(entry.value);
					}
				true;
			case STATEANIM(filename, initialState, selector, seek):
				value(filename);
				value(initialState);
				if (selector != null)
					for (v in selector)
						value(v);
				if (seek != null)
					value(StateAnimSeekTools.value(seek));
				true;
			case STATEANIM_CONSTRUCT(initialState, construct, _):
				value(initialState);
				if (construct != null)
					for (c in construct)
						switch c {
							case IndexedSheet(_, animName, fps, _, _):
								value(animName);
								value(fps);
						}
				true;
			case PLACEHOLDER(type, source):
				switch type {
					case PHTileSource(ts): tile(ts);
					case PHError | PHNothing:
				}
				switch source {
					case PRSCallback(n) | PRSBuilderParameterSource(n):
						value(n);
					case PRSCallbackWithIndex(n, index):
						value(n);
						value(index);
				}
				true;
			case TILEMAP_FILL(_, _, terrain, cols, rows):
				value(terrain);
				value(cols);
				value(rows);
				true;
			case VIEW3D(def):
				for (v in [def.scene, def.width, def.height, def.speed, def.clear])
					value(v);
				true;
			case MODEL3D(def):
				for (v in Model3DTools.values(def))
					value(v);
				true;
			case FINAL_VAR(_, v):
				// What uses the @final uses its params: the alias is not defined yet where its body
				// was never built (a @switch arm or a deferred conditional shown later)
				value(v);
				true;
			case SWITCH(paramName, arms):
				addRef(paramName);
				for (arm in arms) {
					// What picks a nested arm, its conditions and its values
					final pattern = arm.pattern;
					if (pattern != null)
						collectConditionalValueParamRefs(pattern, refs);
					collectChildConditionalParamRefs(arm.children, refs);
					for (child in arm.children)
						addRefs(collectNodeParamRefs(child, inPlace, extInPlace));
				}
				true;
			case EXTENSION(pointName, args, _):
				final info = extInPlace != null && extInPlace.indexOf(node) >= 0 ? Extensions.infoOf(pointName) : null;
				final defs = info == null ? null : ExtCatalog.inputsOfArgs(info, [for (a in args) a.name]);
				for (n in 0...args.length) {
					final def = defs == null ? null : defs[n];
					if (info != null && def != null && !ExtCatalog.isFile(info, def.name))
						continue;
					final a = args[n];
					value(a.value);
					final keys = a.keys;
					if (keys != null)
						for (k in keys)
							value(k);
				}
				true;
			case POINT | LAYERS | APPLY | TILEGROUP | SLOT(_, _) | SLOT_CONTENT | TILEMAP_REF(_, _):
				// Nothing written in the payload (an apply's values are its node's, a slot's params its own)
				true;
			case PROGRAMMABLE(_, _, _) | RELATIVE_LAYOUTS(_) | PATHS(_) | ANIMATED_PATH(_) | CURVES(_) | PALETTE(_) | CURSORS(_) | SOUNDS(_)
				| MIX(_) | MUSIC(_) | AUTOTILE(_) | TILESET(_) | TILEMAP(_) | ATLAS2(_) | DATA(_) | PROGRAMMABLE3D(_) | BLOCK3D(_, _) | PARTICLES3D(_):
				// Root blocks: never built as an element of a programmable
				true;
		}
		// Position refs
		final _pos = node.pos;
		if (_pos != null) {
			final posRefs:Array<String> = [];
			collectCoordinateParamRefs(_pos, posRefs);
			addRefs(posRefs);
		}
		// Extended property refs
		value(node.scale);
		value(node.scaleY);
		value(node.rotation);
		value(node.alpha);
		value(node.tint);
		if (node.filter != null && !shaderSetInPlace) collectFilterParamRefs(node.filter, refs);
		final flowProps = node.flowProperties;
		if (flowProps != null) {
			value(flowProps.offsetX);
			value(flowProps.offsetY);
		}
		final settings = node.settings;
		if (settings != null)
			for (s in settings)
				value(s.value);
		// Recurse into children
		if (node.children != null) {
			for (child in node.children)
				addRefs(collectNodeParamRefs(child, inPlace, extInPlace));
		}
		return refs;
	}

	/** Every param a subtree built whole uses (a `@switch` arm, a gated constant repeat's body): a change
	 *  of one must build it again. Its conditions and every value of every node (collectNodeParamRefs).
	 *  `inPlace`: nodes whose shader values are left out; `extInPlace`: exts whose inputs are. */
	static function collectSubtreeParamRefs(nodes:Array<Node>, out:Array<String>, ?inPlace:Array<Node>, ?extInPlace:Array<Node>):Void {
		collectChildConditionalParamRefs(nodes, out);
		for (node in nodes)
			for (r in collectNodeParamRefs(node, inPlace, extInPlace))
				if (out.indexOf(r) < 0) out.push(r);
	}

	/** The name of an `ext` as written (`#hero`, `#hero[$i]`), or null. */
	static function extNameOf(node:Node):Null<String> {
		return switch node.updatableName {
			case UNTObject(n) | UNTUpdatable(n): n;
			case UNTIndexed(n, _) | UNTIndexed2D(n, _, _): n;
		};
	}

	/** Each named `ext` or stateanim under `nodes` to the params that decide what is read of it (an ext's settled
	 *  outputs and points, a stateanim's extra points), added to `out`: those of its own values and its place, of the
	 *  `@()` arms it and the elements around it sit in, and every param of a `@switch` or a repeat it is built in
	 *  (built again, or its inputs set in place, on any of them); the name of an element it reads itself (it stands
	 *  on that one's point). From the parse alone, so an arm not built yet counts. `around`: those of the elements
	 *  around `nodes`. More than strictly needed is harmless: an expression worked out again gives what it gave. */
	static function collectExtFeeds(nodes:Array<Node>, around:Array<String>, out:Map<String, Array<String>>):Void {
		final here = around.copy();
		collectChildConditionalParamRefs(nodes, here);
		for (node in nodes)
			switch node.type {
				case EXTENSION(_, _, _) | STATEANIM(_, _, _, _) | STATEANIM_CONSTRUCT(_, _, _):
					final name = extNameOf(node);
					if (name == null)
						continue;
					var feeds = out.get(name);
					if (feeds == null) {
						feeds = [];
						out.set(name, feeds);
					}
					for (r in here)
						if (feeds.indexOf(r) < 0) feeds.push(r);
					for (r in collectNodeParamRefs(node))
						if (r != name && feeds.indexOf(r) < 0) feeds.push(r);
				case SWITCH(paramName, arms):
					final unit = here.copy();
					if (unit.indexOf(paramName) < 0) unit.push(paramName);
					for (arm in arms) {
						final pattern = arm.pattern;
						if (pattern != null)
							collectConditionalValueParamRefs(pattern, unit);
						collectSubtreeParamRefs(arm.children, unit);
					}
					for (arm in arms)
						collectExtFeeds(arm.children, unit, out);
				case REPEAT(_, _) | REPEAT2D(_, _, _, _):
					final children = node.children;
					if (children != null) {
						final unit = here.copy();
						for (r in collectNodeParamRefs(node))
							if (unit.indexOf(r) < 0) unit.push(r);
						collectExtFeeds(children, unit, out);
					}
				default:
					final children = node.children;
					if (children != null)
						collectExtFeeds(children, here, out);
			}
	}

	/** A named `ext` built for `ctx` (in it, or in a `@switch` arm or an iteration built again for it): what an
	 *  expression that reads its settled outputs finds, and the params it is worked out again on. */
	function noteExtHost(ctx:IncrementalUpdateContext, node:Node, name:String, host:ExtHost):Void {
		noteNamedFeeds(ctx, node);
		ctx.addExtHost(name, host);
	}

	/** A named `ext` or stateanim built for `ctx`: the feeds of every one named in its block are `ctx`'s from here
	 *  on (worked out once a block), so what reads one is worked out again on them. */
	function noteNamedFeeds(ctx:IncrementalUpdateContext, node:Node):Void {
		var block = node;
		while (true) {
			final p = block.parent;
			if (p == null)
				break;
			block = p;
		}
		if (ctx.extFeedBlocks.indexOf(block) < 0) {
			ctx.extFeedBlocks.push(block);
			var feeds = extFeedsOfBlock.get(block);
			if (feeds == null) {
				feeds = new Map();
				final children = block.children;
				if (children != null)
					collectExtFeeds(children, [], feeds);
				extFeedsOfBlock.set(block, feeds);
			}
			for (n => f in feeds) {
				final known = ctx.extFeeds.get(n);
				if (known == null)
					ctx.extFeeds.set(n, f.copy());
				else
					for (r in f)
						if (known.indexOf(r) < 0) known.push(r);
			}
		}
	}

	/** A stateanim built: named, what reads its extra points (`$name.extraPoint(…)`) follows it from here on. */
	inline function noteNamedStateAnim(node:Node):Void {
		if (extNameOf(node) != null) {
			final link = linkContext();
			if (link != null)
				noteNamedFeeds(link, node);
		}
	}

	static function isShaderGround(node:Node):Bool {
		return switch node.type {
			case BITMAP(TSGenerated(ShaderGround(_, _, _, _)), _, _): true;
			default: false;
		}
	}

	/** The arm's own nodes: built once each with the arm's parameters (not a repeat's body, whose
	 *  loop variable a change cannot see; a nested `@switch`'s arms are not its children). */
	static function collectArmOwnNodes(nodes:Array<Node>, out:Array<Node>):Void {
		for (node in nodes) {
			out.push(node);
			switch node.type {
				case REPEAT(_, _) | REPEAT2D(_, _, _, _):
				default:
					if (node.children != null)
						collectArmOwnNodes(node.children, out);
			}
		}
	}

	/** What of a `@switch` arm just built a parameter change sets in place instead of building the arm
	 *  again: the shaders of the arm's own nodes (`recorded` while it was built), and the parameters
	 *  they use that nothing else in the arm does (a position, a condition, another node's text…).
	 *  Null when there is none. Called with the arm's parameters in place (its @finals followed). */
	function armInPlaceOf(arm:SwitchArm, recorded:ArmRecorded):Null<ArmInPlace> {
		if (recorded.shaders.length == 0 && recorded.exts.length == 0)
			return null;
		final own:Array<Node> = [];
		collectArmOwnNodes(arm.children, own);
		final shaders:Array<ArmShader> = [];
		final nodes:Array<Node> = [];
		for (s in recorded.shaders)
			if (own.indexOf(s.node) >= 0 && nodes.indexOf(s.node) < 0) {
				nodes.push(s.node);
				shaders.push(s);
			}
		final exts:Array<ArmExt> = [];
		final extNodes:Array<Node> = [];
		for (e in recorded.exts)
			if (own.indexOf(e.node) >= 0 && extNodes.indexOf(e.node) < 0) {
				extNodes.push(e.node);
				exts.push(e);
			}
		if (shaders.length == 0 && exts.length == 0)
			return null;
		final other:Array<String> = [];
		collectSubtreeParamRefs(arm.children, other, nodes, extNodes);
		final otherAll = expandFinalAliases(other);
		final params:Array<String> = [];
		for (s in shaders) {
			final refs:Array<String> = [];
			if (s.node.filter != null)
				collectFilterParamRefs(s.node.filter, refs);
			switch s.node.type {
				case BITMAP(TSGenerated(ShaderGround(_, _, _, args)), _, _):
					for (a in args) collectParamRefs(a.value, refs);
				default:
			}
			final all = expandFinalAliases(refs);
			s.refs = all;
			for (r in all)
				if (otherAll.indexOf(r) < 0 && params.indexOf(r) < 0) params.push(r);
		}
		for (e in exts) {
			final refs:Array<String> = [];
			for (i in e.inputs)
				collectExtArgRefs(i.arg, refs);
			final all = expandFinalAliases(refs);
			e.refs = all;
			for (r in all)
				if (otherAll.indexOf(r) < 0 && params.indexOf(r) < 0) params.push(r);
		}
		return params.length == 0 ? null : {shaders: shaders, exts: exts, params: params};
	}

	/** The params an `ext` argument's value (and a list of pairs' keys) uses, added to `refs`. */
	static function collectExtArgRefs(arg:ExtArg, refs:Array<String>):Void {
		collectParamRefs(arg.value, refs);
		final keys = arg.keys;
		if (keys != null)
			for (k in keys)
				collectParamRefs(k, refs);
	}

	/** A change of only the arm's in-place parameters: each shader that uses one is set in place
	 *  (buildFilterIn, groundFilter), each ext that uses one has its bound inputs written (`ExtHost.write`:
	 *  given to the element only where the value changed), the arm's objects, stateanims and particles
	 *  kept as they are. */
	function setArmShadersInPlace(inPlace:ArmInPlace, changed:(String) -> Bool):Void {
		final savedNode = currentNode;
		for (e in inPlace.exts) {
			final refs = e.refs;
			var uses = false;
			if (refs != null)
				for (r in refs)
					if (changed(r)) {
						uses = true;
						break;
					}
			if (!uses)
				continue;
			currentNode = e.node;
			for (i in e.inputs)
				e.host.write(i.def.name, extValueOf(i.def, i.arg), e.ctx);
		}
		for (s in inPlace.shaders) {
			final refs = s.refs;
			var uses = false;
			if (refs != null)
				for (r in refs)
					if (changed(r)) {
						uses = true;
						break;
					}
			if (!uses)
				continue;
			currentNode = s.node;
			switch s.node.type {
				case BITMAP(TSGenerated(ShaderGround(name, _, _, args)), _, _):
					s.object.filter = groundFilter(s.object.filter, name, args);
				default:
					final type = s.node.filter;
					if (type != null) {
						final f = buildFilterIn(s.object.filter, type);
						if (f != null)
							s.object.filter = f;
					}
			}
		}
		currentNode = savedNode;
	}

	/** Whether every one of `dirty` is set in place in this arm. */
	static function armSetsAllInPlace(inPlace:Null<ArmInPlace>, dirty:Array<String>):Bool {
		if (inPlace == null || dirty.length == 0)
			return false;
		for (r in dirty)
			if (inPlace.params.indexOf(r) < 0)
				return false;
		return true;
	}

	function addPosition(obj:h2d.Object, x, y) {
		obj.x += x;
		obj.y += y;
	}

	@:nullSafety(Off)
	function calculatePosition(position, gridCoordinateSystem:Null<GridCoordinateSystem>, hexCoordinateSystem:Null<HexCoordinateSystem>):FPoint {
		inline function returnPosition(x:Float, y:Float):FPoint {
			return new FPoint(x, y);
		}

		if (builderParams == null)
			builderParams = {callback: defaultCallback};
		else if (builderParams.callback == null)
			builderParams.callback = defaultCallback;
		var pos:FPoint = switch position {
			case ZERO:
				returnPosition(0, 0);
			case OFFSET(x, y):
				returnPosition(resolveAsNumber(x), resolveAsNumber(y));
			case SELECTED_GRID_POSITION(gridX, gridY):
				if (gridCoordinateSystem == null)
					throw builderError('gridCoordinateSystem is null');
				gridCoordinateSystem.resolveAsGrid(resolveAsInteger(gridX), resolveAsInteger(gridY));
			case SELECTED_HEX_EDGE(direction, factor):
				if (hexCoordinateSystem == null)
					throw builderError('hexCoordinateSystem is null');
				hexCoordinateSystem.resolveAsHexEdge(resolveAsInteger(direction), resolveAsNumber(factor));
			case SELECTED_HEX_CORNER(count, factor):
				if (hexCoordinateSystem == null)
					throw builderError('hexCoordinateSystem is null');
				hexCoordinateSystem.resolveAsHexCorner(resolveAsInteger(count), resolveAsNumber(factor));
			case SELECTED_HEX_CUBE(q, r, s):
				if (hexCoordinateSystem == null)
					throw builderError('hexCoordinateSystem is null');
				hexCoordinateSystem.resolveHexCube(resolveAsNumber(q), resolveAsNumber(r), resolveAsNumber(s));
			case SELECTED_HEX_OFFSET(col, row, parity):
				if (hexCoordinateSystem == null)
					throw builderError('hexCoordinateSystem is null');
				hexCoordinateSystem.resolveHexOffset(resolveAsInteger(col), resolveAsInteger(row), parity);
			case SELECTED_HEX_DOUBLED(col, row):
				if (hexCoordinateSystem == null)
					throw builderError('hexCoordinateSystem is null');
				hexCoordinateSystem.resolveHexDoubled(resolveAsInteger(col), resolveAsInteger(row));
			case SELECTED_HEX_PIXEL(x, y):
				if (hexCoordinateSystem == null)
					throw builderError('hexCoordinateSystem is null');
				hexCoordinateSystem.resolveHexPixel(resolveAsNumber(x), resolveAsNumber(y));
			case SELECTED_HEX_CELL_CORNER(cell, cornerIndex, factor):
				if (hexCoordinateSystem == null)
					throw builderError('hexCoordinateSystem is null');
				final hex = resolveToHex(cell, hexCoordinateSystem);
				hexCoordinateSystem.resolveAsHexCellCorner(hex, resolveAsInteger(cornerIndex), resolveAsNumber(factor));
			case SELECTED_HEX_CELL_EDGE(cell, direction, factor):
				if (hexCoordinateSystem == null)
					throw builderError('hexCoordinateSystem is null');
				final hex = resolveToHex(cell, hexCoordinateSystem);
				hexCoordinateSystem.resolveAsHexCellEdge(hex, resolveAsInteger(direction), resolveAsNumber(factor));
			case LAYOUT(layoutName, index):
				var idx = 0;
				if (index != null)
					idx = resolveAsInteger(index);
				var pt = getLayouts(builderParams).getPoint(layoutName, idx);
				returnPosition(pt.x, pt.y);
			case NAMED_COORD(name, coord):
				final namedCS = MultiAnimParser.getNamedCoordinateSystem(name, currentNode);
				if (namedCS == null) throw builderError('unknown named coordinate system: $name');
				switch (namedCS) {
					case NamedGrid(system): calculatePosition(coord, system, hexCoordinateSystem);
					case NamedHex(system): calculatePosition(coord, gridCoordinateSystem, system);
				}
			case WITH_OFFSET(base, offsetX, offsetY):
				final basePt = calculatePosition(base, gridCoordinateSystem, hexCoordinateSystem);
				returnPosition(basePt.x + resolveAsNumber(offsetX), basePt.y + resolveAsNumber(offsetY));
			case EXTRA_POINT_REF(elementName, pointName, fallback):
				resolveExtraPointRef(elementName, pointName, fallback, gridCoordinateSystem, hexCoordinateSystem);
			case EXTRA_POINT_ANIM(filename, animName, pointName, selectorRefs, fallback):
				resolveExtraPointAnim(filename, animName, pointName, selectorRefs, fallback, gridCoordinateSystem, hexCoordinateSystem);
			case EXT_POINT(elementName, pointName):
				resolveExtPoint(elementName, pointName);
		}
		return pos;
	}

	// ---- Integration points (`ext`) ----

	/** Each written argument with the input it goes to (by name, or by its place among those by position); `size`
	 *  left out. An unknown name, more by position than inputs, or an input given twice is an error
	 *  (`ExtCatalog.inputsOfArgs`, as the parser checks where the point is described). */
	static function extInputsOf(info:ExtPointInfo, args:Array<ExtArg>, ctx:ExtContext):Array<{def:ShaderParamInfo, arg:ExtArg}> {
		final defs = ExtCatalog.inputsOfArgs(info, [for (a in args) a.name], (_, what) -> throw ctx.error(what, "ext_input"));
		final out:Array<{def:ShaderParamInfo, arg:ExtArg}> = [];
		for (n in 0...args.length) {
			final def = defs[n];
			if (def != null)
				out.push({def: def, arg: args[n]});
		}
		return out;
	}

	/** A written argument's value, worked out as its input's type takes it (codegen: ProgrammableCodeGen.extValueExpr). */
	function extValueOf(def:ShaderParamInfo, arg:ExtArg):Dynamic {
		return switch def.type {
			case CFFloat: resolveAsNumber(arg.value);
			case CFInt: resolveAsInteger(arg.value);
			case CFBool: resolveAsBool(arg.value);
			case CFColor: resolveAsColorInteger(arg.value);
			case CFWord | CFString | CFPalette: resolveAsString(arg.value);
			case CFList:
				switch arg.value {
					case RVArray(items): [for (i in items) resolveAsString(i)];
					default: resolveAsString(arg.value);
				}
			case CFMap:
				final m = new Map<String, String>();
				final keys = arg.keys;
				switch arg.value {
					case RVArray(items) if (keys != null):
						for (i in 0...items.length)
							m.set(resolveAsString(keys[i]), resolveAsString(items[i]));
					case RVArray([]):
					default:
						// a word, a text or a list of names: not taken as an empty map
						throw builderError('ext input "' + def.name + '" is a list of pairs ([a => b])', "ext_input");
				}
				m;
		};
	}

	/** `ext name(…)`: the point's element made from its written arguments, in an `ExtHost`; a marked box, or an error
	 *  naming the library, when the point is not installed. In an incremental build each input bound to a param is
	 *  written in place when the param changes, only when its value does (never rebuilt); a file input is fixed. */
	function buildExtension(node:Node, pointName:String, args:Array<ExtArg>, line:Int):ExtHost {
		final ctx = new ExtContext(resourceLoader, pointName, sourceName, line, node);
		final name = extNameOf(node);
		// the context it is built in, or the one a @switch arm or an iteration is built again for
		final link = linkContext();
		var box:Null<ExtBox> = null;
		for (a in args)
			if (a.name == "size")
				switch a.value {
					case RVArray([w, h]): box = {x: 0., y: 0., width: resolveAsNumber(w), height: resolveAsNumber(h)};
					default:
				}
		final info = Extensions.infoOf(pointName);
		if (info == null) {
			final missing = Extensions.create(pointName, new Map(), ctx, box);
			if (name != null && link != null)
				noteExtHost(link, node, name, missing);
			return missing;
		}
		final inputs = extInputsOf(info, args, ctx);
		final values = new Map<String, Dynamic>();
		for (i in inputs)
			values.set(i.def.name, Extensions.typed(i.def, extValueOf(i.def, i.arg), ctx));
		final host = Extensions.create(pointName, values, ctx, box);
		// Tracked: each input bound to params is written in place when one changes. In a @switch arm (built
		// whole): noted, so a change of its inputs alone sets them in place too (armInPlaceOf)
		final inc:Null<IncrementalUpdateContext> = incrementalMode ? incrementalContext : null;
		final armSink = inc != null ? null : armShaderSink;
		if (inc != null || armSink != null) {
			final bound:Array<{def:ShaderParamInfo, arg:ExtArg}> = [];
			for (i in inputs) {
				final refs:Array<String> = [];
				collectExtArgRefs(i.arg, refs);
				if (refs.length == 0)
					continue;
				if (ExtCatalog.isFile(info, i.def.name)) {
					if (inc != null)
						for (r in refs)
							inc.markParamUntracked(r, 'ext $pointName file "' + i.def.name + '"');
					continue;
				}
				if (inc != null) {
					final def = i.def;
					final arg = i.arg;
					inc.trackExpression(() -> host.write(def.name, extValueOf(def, arg), ctx), refs, host);
				} else
					bound.push(i);
			}
			if (inc != null)
				for (a in args)
					if (a.name == "size") {
						final refs:Array<String> = [];
						collectParamRefs(a.value, refs);
						for (r in refs)
							inc.markParamUntracked(r, 'ext $pointName size');
					}
			if (armSink != null && bound.length > 0)
				armSink.exts.push({node: node, host: host, ctx: ctx, inputs: bound, refs: null});
		}
		// What reads its settled outputs ($name.out(…), $name.point(…)) finds it, and is worked out again on the
		// params that decide them (collectExtFeeds)
		if (name != null && link != null)
			noteExtHost(link, node, name, host);
		return host;
	}

	// The context whose expression is worked out again (IncrementalUpdateContext.trackExpression): its exts
	var extContextInUpdate:Null<IncrementalUpdateContext> = null;
	// The root of the result whose update cycle runs (IncrementalUpdateContext.applyUpdates): under it a name's
	// drawn element is looked for, after the build
	var updateRoot:Null<h2d.Object> = null;

	function withExtHosts(ctx:IncrementalUpdateContext, fn:Void -> Void):Void {
		final saved = extContextInUpdate;
		extContextInUpdate = ctx;
		try {
			fn();
		} catch (e:Dynamic) {
			extContextInUpdate = saved;
			throw e;
		}
		extContextInUpdate = saved;
	}

	/** The `ext` named `name` built so far (of several `@()` arms the one drawn), for `$name.out(…)` / `$name.point(…)`. */
	function extHostNamed(name:String):ExtHost {
		final updating = extContextInUpdate;
		if (updating != null) {
			final hosts = updating.extHosts.get(name);
			if (hosts != null) {
				final h = Extensions.hostOf(cast hosts, updating.rootObject);
				if (h != null) return h;
			}
		}
		final ir = currentInternalResults;
		if (ir == null)
			throw builderError(updating != null ? '$$$name: no ext element "$name" is built now' : '$$$name: no build context available', "ext_output");
		final named = ir.names.get(name);
		if (named == null || named.length == 0)
			throw builderError('$$$name: element "$name" not found. Ensure it is defined before this element', "ext_output");
		final host = Extensions.hostOf([for (n in named) toh2dObject(n.object)], linkContext()?.rootObject);
		if (host == null)
			throw builderError('$$$name is not an ext element: only an ext has out() and point()', "ext_output");
		return host;
	}

	/** `$name.point(p)` as a position: where the `ext` draws it. */
	function resolveExtPoint(elementName:String, pointName:String):FPoint {
		final pt = Extensions.pointWhereDrawn(extHostNamed(elementName), pointName);
		if (pt == null)
			throw builderError('$$$elementName.point("$pointName"): the ext has no point "$pointName"', "ext_output");
		return pt;
	}

	function resolveExtraPointRef(elementName:String, pointName:String, fallback:Null<Coordinates>,
			gridCoordinateSystem:Null<GridCoordinateSystem>, hexCoordinateSystem:Null<HexCoordinateSystem>):FPoint {
		if (currentInternalResults == null)
			throw builderError('extraPoint reference $$$elementName.extraPoint("$pointName"): no build context available');
		final named = currentInternalResults.names.get(elementName);
		if (named == null || named.length == 0)
			throw builderError('extraPoint reference $$$elementName.extraPoint("$pointName"): element "$elementName" not found. '
				+ 'Ensure it is defined before this element');
		// Of a name in several @() arms, the one drawn (an arm may be a container: its element has a parent while
		// the container is out of the tree); the first when none is yet
		final entry = named.length == 1 ? named[0]
			: named[bh.multianim.LiveProgrammable.LiveProgrammableTools.drawnIndexOf([for (n in named) toh2dObject(n.object)],
				linkContext()?.rootObject ?? updateRoot)];
		final animSM = switch entry.object {
			case StateAnim(a): a;
			default: throw builderError('extraPoint reference $$$elementName.extraPoint("$pointName"): "$elementName" is not a stateanim element');
		}
		final pt = animSM.getExtraPoint(pointName);
		if (pt != null)
			return extraPointWhereDrawn(animSM, pt.x, pt.y);
		if (fallback != null)
			return calculatePosition(fallback, gridCoordinateSystem, hexCoordinateSystem);
		throw builderError('extraPoint $$$elementName.extraPoint("$pointName"): point "$pointName" not found in current animation '
			+ '"' + (animSM.current != null ? animSM.current.name : "(none)") + '"');
	}

	/** An element's point (`x`, `y` in its own space) where the element draws it: placed, scaled and
	 *  turned as it is, in the space it is placed in. Codegen: ProgrammableBuilder.extraPointOf. */
	public static function extraPointWhereDrawn(element:h2d.Object, x:Float, y:Float):FPoint {
		if (element.rotation == 0)
			return new FPoint(element.x + element.scaleX * x, element.y + element.scaleY * y);
		final cos = Math.cos(element.rotation);
		final sin = Math.sin(element.rotation);
		final sx = element.scaleX * x;
		final sy = element.scaleY * y;
		return new FPoint(element.x + sx * cos - sy * sin, element.y + sx * sin + sy * cos);
	}

	function resolveExtraPointAnim(filename:String, animName:String, pointName:String,
			selectorRefs:Map<String, ReferenceableValue>, fallback:Null<Coordinates>,
			gridCoordinateSystem:Null<GridCoordinateSystem>, hexCoordinateSystem:Null<HexCoordinateSystem>):FPoint {
		final selector:Map<String, String> = [for (k => v in selectorRefs) k => resolveAsString(v)];
		final animSM = resourceLoader.createAnimSM(filename, selector);
		// Read, not played: playing would fire its opening events and hold its sounds
		final pt = animSM.getExtraPointForAnim(pointName, animName);
		if (pt != null)
			return new FPoint(pt.x, pt.y);
		if (fallback != null)
			return calculatePosition(fallback, gridCoordinateSystem, hexCoordinateSystem);
		throw builderError('extraPoint("$filename", "$animName", "$pointName"): point "$pointName" not found');
	}

	function resolveToHex(cell:Coordinates, hexCoordinateSystem:HexCoordinateSystem):bh.base.Hex {
		return switch cell {
			case SELECTED_HEX_CUBE(q, r, s):
				hexCoordinateSystem.resolveHexToHex(resolveAsNumber(q), resolveAsNumber(r), resolveAsNumber(s));
			case SELECTED_HEX_OFFSET(col, row, parity):
				final parityVal = switch (parity) { case EVEN: OffsetCoord.EVEN; case ODD: OffsetCoord.ODD; };
				switch (hexCoordinateSystem.hexLayout.orientation) {
					case POINTY: OffsetCoord.roffsetToCube(parityVal, new OffsetCoord(resolveAsInteger(col), resolveAsInteger(row)));
					case FLAT: OffsetCoord.qoffsetToCube(parityVal, new OffsetCoord(resolveAsInteger(col), resolveAsInteger(row)));
				};
			case SELECTED_HEX_DOUBLED(col, row):
				switch (hexCoordinateSystem.hexLayout.orientation) {
					case POINTY: DoubledCoord.rdoubledToCube(new DoubledCoord(resolveAsInteger(col), resolveAsInteger(row)));
					case FLAT: DoubledCoord.qdoubledToCube(new DoubledCoord(resolveAsInteger(col), resolveAsInteger(row)));
				};
			case SELECTED_HEX_PIXEL(x, y):
				hexCoordinateSystem.hexLayout.pixelToHex(new bh.base.FPoint(resolveAsNumber(x), resolveAsNumber(y))).round();
			case NAMED_COORD(name, coord):
				final node = currentNode;
				if (node == null) throw builderError('currentNode is null in resolveToHex');
				final namedCS = MultiAnimParser.getNamedCoordinateSystem(name, node);
				switch (namedCS) {
					case NamedHex(system): resolveToHex(coord, system);
					default: throw builderError('Named system $name is not a hex coordinate system');
				}
			default:
				throw builderError('Cannot resolve cell coordinates to hex: $cell');
		};
	}

	function drawPixels(shapes:Array<PixelShapes>, gridCoordinateSystem:Null<GridCoordinateSystem>, hexCoordinateSystem:Null<HexCoordinateSystem>) {
		var computedShapes:Array<ComputedShape> = [];
		var bounds = new h2d.col.IBounds();
		for (s in shapes) {
			switch s {
				case LINE(line):
					var startPos = calculatePosition(line.start, gridCoordinateSystem, hexCoordinateSystem);
					var endPos = calculatePosition(line.end, gridCoordinateSystem, hexCoordinateSystem);
					var x1 = Math.round(startPos.x);
					var y1 = Math.round(startPos.y);
					var x2 = Math.round(endPos.x);
					var y2 = Math.round(endPos.y);
				computedShapes.push(ComputedShape.Line(x1, y1, x2, y2, resolveAsColorInteger(line.color)));
					bounds.addPos(x1, y1);
					bounds.addPos(x2, y2);
				case RECT(rect) | FILLED_RECT(rect):
					var filled = switch s { case FILLED_RECT(_): true; default: false; };
					var start = calculatePosition(rect.start, gridCoordinateSystem, hexCoordinateSystem);
					var x = Math.round(start.x);
					var y = Math.round(start.y);
					var w = resolveAsInteger(rect.width);
					var h = resolveAsInteger(rect.height);
					computedShapes.push(ComputedShape.Rect(x, y, w, h, resolveAsColorInteger(rect.color), filled));
					bounds.addPos(x, y);
					bounds.addPos(x + w+1, y + h+1);
				case PIXEL(pixel):
					var pos = calculatePosition(pixel.pos, gridCoordinateSystem, hexCoordinateSystem);
					var x = Math.round(pos.x);
					var y = Math.round(pos.y);
					computedShapes.push(ComputedShape.Pixel(x, y, resolveAsColorInteger(pixel.color)));
					bounds.addPos(x, y);
			}
		}
		var minX:Int = bounds.xMin;
		var minY:Int = bounds.yMin;
		var width:Int = bounds.width +1;
		var height:Int = bounds.height + 1;
		var pl = new PixelLines(width,height);
		for (shape in computedShapes) {
			switch (shape) {
				case ComputedShape.Line(x1, y1, x2, y2, color):
					pl.line(x1 - minX, y1 - minY, x2 - minX, y2 - minY, color);
				case ComputedShape.Rect(x, y, w, h, color, filled):
					if (filled)
						pl.filledRect(x - minX, y - minY, w, h, color);
					else
						pl.rect(x - minX, y - minY, w, h, color);
				case ComputedShape.Pixel(x, y, color):
					pl.pixel(x - minX, y - minY, color);
			}
		}
		pl.updateBitmap();
		return {pixelLines: pl, minX: minX, minY: minY};
	}

	/** A shape's `edge:` resolved: an absent rough or fringe has a NaN step (none), one given a step at or below 0 is refused as it is drawn. **/
	function resolveGraphicsEdge(edge:GraphicsEdge):bh.base.RoughEdge.RoughEdgeSpec {
		final rough = edge.rough;
		final fringe = edge.fringe;
		return new bh.base.RoughEdge.RoughEdgeSpec(rough != null ? resolveAsNumber(rough.size) : 0, rough != null ? resolveAsNumber(rough.step) : Math.NaN,
			rough != null ? resolveAsInteger(rough.seed) : 0, fringe != null ? resolveAsNumber(fringe.size) : 0,
			fringe != null ? resolveAsNumber(fringe.step) : Math.NaN, fringe != null ? resolveAsInteger(fringe.seed) : 0);
	}

	/** A shape with an `edge:`, drawn by `bh.base.RoughEdge` (as codegen draws it). **/
	function drawRoughGraphicsElement(g:h2d.Graphics, element:GraphicsElement, at:bh.base.Point, edge:GraphicsEdge, gridCoordinateSystem, hexCoordinateSystem) {
		final spec = resolveGraphicsEdge(edge);
		inline function widthOf(style:GraphicsStyle):Float
			return switch style {
				case GSFilled: -1.0;
				case GSLineWidth(lw): resolveAsNumber(lw);
			};
		switch element {
			case GERect(color, style, width, height):
				bh.base.RoughEdge.rect(g, at.x, at.y, resolveAsNumber(width), resolveAsNumber(height), resolveAsColorInteger(color), widthOf(style), spec);
			case GERoundRect(color, style, width, height, radius):
				bh.base.RoughEdge.roundRect(g, at.x, at.y, resolveAsNumber(width), resolveAsNumber(height), resolveAsNumber(radius), resolveAsColorInteger(color),
					widthOf(style), spec);
			case GECircle(color, style, radius):
				final r = resolveAsNumber(radius);
				bh.base.RoughEdge.ellipse(g, at.x, at.y, r, r, resolveAsColorInteger(color), widthOf(style), spec);
			case GEEllipse(color, style, radiusX, radiusY):
				bh.base.RoughEdge.ellipse(g, at.x, at.y, resolveAsNumber(radiusX), resolveAsNumber(radiusY), resolveAsColorInteger(color), widthOf(style), spec);
			case GEArc(color, style, radius, startAngle, arcAngle):
				// an arc is never filled: a filled one is drawn as a line a pixel wide, as without an edge
				final lw = switch style {
					case GSFilled: 1.0;
					case GSLineWidth(w): resolveAsNumber(w);
				};
				bh.base.RoughEdge.pie(g, at.x, at.y, resolveAsNumber(radius), hxd.Math.degToRad(resolveAsNumber(startAngle)),
					hxd.Math.degToRad(resolveAsNumber(arcAngle)), resolveAsColorInteger(color), lw, spec);
			case GEPolygon(color, style, points):
				bh.base.RoughEdge.beginPolygon();
				for (p in points) {
					final pos = calculatePosition(p, gridCoordinateSystem, hexCoordinateSystem);
					bh.base.RoughEdge.polygonPoint(pos.x + at.x, pos.y + at.y);
				}
				bh.base.RoughEdge.endPolygon(g, resolveAsColorInteger(color), widthOf(style), spec);
			case GELine(color, lineWidth, start, end):
				final s = calculatePosition(start, gridCoordinateSystem, hexCoordinateSystem);
				final e = calculatePosition(end, gridCoordinateSystem, hexCoordinateSystem);
				bh.base.RoughEdge.line(g, at.x + s.x, at.y + s.y, at.x + e.x, at.y + e.y, resolveAsColorInteger(color), resolveAsNumber(lineWidth), spec);
		}
	}

	function drawGraphicsElements(g:h2d.Graphics, elements:Array<PositionedGraphicsElement>, gridCoordinateSystem, hexCoordinateSystem) {
		for (item in elements) {
			final elementPos = calculatePosition(item.pos, gridCoordinateSystem, hexCoordinateSystem).toPoint();
			g.lineStyle();
			final edge = item.edge;
			if (edge != null) {
				drawRoughGraphicsElement(g, item.element, elementPos, edge, gridCoordinateSystem, hexCoordinateSystem);
				continue;
			}
			switch item.element {
				case GERect(color, style, width, height):
					var resolvedColor = resolveAsColorInteger(color);
					switch style {
						case GSFilled:
							g.beginFill(resolvedColor, bh.base.HeapsUtils.alphaOf(resolvedColor));
							g.drawRect(elementPos.x, elementPos.y, resolveAsNumber(width), resolveAsNumber(height));
							g.endFill();
						case GSLineWidth(lw):
							g.lineStyle(resolveAsNumber(lw), resolvedColor, bh.base.HeapsUtils.alphaOf(resolvedColor));
							g.drawRect(elementPos.x, elementPos.y, resolveAsNumber(width), resolveAsNumber(height));
							g.lineStyle();
					}
				case GEPolygon(color, style, points):
					var resolvedColor = resolveAsColorInteger(color);
					switch style {
						case GSFilled:
							g.beginFill(resolvedColor, bh.base.HeapsUtils.alphaOf(resolvedColor));
						case GSLineWidth(lw):
							g.lineStyle(resolveAsNumber(lw), resolvedColor, bh.base.HeapsUtils.alphaOf(resolvedColor));
					}

					if (points.length > 0) {
						var firstPos = calculatePosition(points[0], gridCoordinateSystem, hexCoordinateSystem);
						var fx = firstPos.x + elementPos.x;
						var fy = firstPos.y + elementPos.y;
						g.moveTo(fx, fy);
						for (i in 1...points.length) {
							var pos = calculatePosition(points[i], gridCoordinateSystem, hexCoordinateSystem);
							g.lineTo(pos.x + elementPos.x, pos.y + elementPos.y);
						}
						g.lineTo(fx, fy);
					}

					switch style {
						case GSFilled: g.endFill();
						case GSLineWidth(_): g.lineStyle();
					}
				case GECircle(color, style, radius):
					var resolvedColor = resolveAsColorInteger(color);
					switch style {
						case GSFilled:
							g.beginFill(resolvedColor, bh.base.HeapsUtils.alphaOf(resolvedColor));
							g.drawCircle(elementPos.x, elementPos.y, resolveAsNumber(radius));
							g.endFill();
						case GSLineWidth(lw):
							g.lineStyle(resolveAsNumber(lw), resolvedColor, bh.base.HeapsUtils.alphaOf(resolvedColor));
							g.drawCircle(elementPos.x, elementPos.y, resolveAsNumber(radius));
							g.lineStyle();
					}
				case GEEllipse(color, style, width, height):
					var resolvedColor = resolveAsColorInteger(color);
					switch style {
						case GSFilled:
							g.beginFill(resolvedColor, bh.base.HeapsUtils.alphaOf(resolvedColor));
							g.drawEllipse(elementPos.x, elementPos.y, resolveAsNumber(width), resolveAsNumber(height));
							g.endFill();
						case GSLineWidth(lw):
							g.lineStyle(resolveAsNumber(lw), resolvedColor, bh.base.HeapsUtils.alphaOf(resolvedColor));
							g.drawEllipse(elementPos.x, elementPos.y, resolveAsNumber(width), resolveAsNumber(height));
							g.lineStyle();
					}
				case GEArc(color, style, radius, startAngle, arcAngle):
					var resolvedColor = resolveAsColorInteger(color);
					switch style {
						case GSLineWidth(lw):
							g.lineStyle(resolveAsNumber(lw), resolvedColor, bh.base.HeapsUtils.alphaOf(resolvedColor));
							g.drawPie(elementPos.x, elementPos.y, resolveAsNumber(radius), hxd.Math.degToRad(resolveAsNumber(startAngle)), hxd.Math.degToRad(resolveAsNumber(arcAngle)));
							g.lineStyle();
						case GSFilled:
							// Arc doesn't support filled, treat as line
							g.lineStyle(1.0, resolvedColor, bh.base.HeapsUtils.alphaOf(resolvedColor));
							g.drawPie(elementPos.x, elementPos.y, resolveAsNumber(radius), hxd.Math.degToRad(resolveAsNumber(startAngle)), hxd.Math.degToRad(resolveAsNumber(arcAngle)));
							g.lineStyle();
					}
				case GERoundRect(color, style, width, height, radius):
					var resolvedColor = resolveAsColorInteger(color);
					var rad = resolveAsNumber(radius);
					switch style {
						case GSFilled:
							g.beginFill(resolvedColor, bh.base.HeapsUtils.alphaOf(resolvedColor));
							g.drawRoundedRect(elementPos.x, elementPos.y, resolveAsNumber(width), resolveAsNumber(height), rad);
							g.endFill();
						case GSLineWidth(lw):
							g.lineStyle(resolveAsNumber(lw), resolvedColor, bh.base.HeapsUtils.alphaOf(resolvedColor));
							bh.base.HeapsUtils.strokeRoundedRect(g, elementPos.x, elementPos.y, resolveAsNumber(width), resolveAsNumber(height), rad);
							g.lineStyle();
					}
				case GELine(color, lineWidth, start, end):
					var resolvedColor = resolveAsColorInteger(color);
					var startPos = calculatePosition(start, gridCoordinateSystem, hexCoordinateSystem);
					var endPos = calculatePosition(end, gridCoordinateSystem, hexCoordinateSystem);
					g.lineStyle(resolveAsNumber(lineWidth), resolvedColor, bh.base.HeapsUtils.alphaOf(resolvedColor));
					g.moveTo(elementPos.x + startPos.x, elementPos.y + startPos.y);
					g.lineTo(elementPos.x + endPos.x, elementPos.y + endPos.y);
					g.lineStyle();
			}
		}
	}

	private function resolveTileGroupRepeatAxis(repeatType:RepeatType, node:Node, allowTileIterators:Bool):{
		dx:Int, dy:Int, repeatCount:Int,
		layoutName:Null<String>,
		arrayIterator:Array<String>, valueVariableName:Null<String>,
		rangeStart:Int, rangeStep:Int,
		tileSourceIterator:Array<TileSource>, tilenameIterator:Array<String>,
		bitmapVarName:Null<String>, tilenameVarName:Null<String>,
	} {
		var dx = 0;
		var dy = 0;
		var repeatCount = 0;
		var layoutName:Null<String> = null;
		var arrayIterator:Array<String> = [];
		var valueVariableName:Null<String> = null;
		var rangeStart = 0;
		var rangeStep = 1;
		var tileSourceIterator:Array<TileSource> = [];
		var tilenameIterator:Array<String> = [];
		var bitmapVarName:Null<String> = null;
		var tilenameVarName:Null<String> = null;

		switch repeatType {
			case StepIterator(dirX, dirY, repeats):
				repeatCount = resolveAsInteger(repeats);
				dx = dirX == null ? 0 : resolveAsInteger(dirX);
				dy = dirY == null ? 0 : resolveAsInteger(dirY);
			case LayoutIterator(ln):
				final l = getLayouts();
				repeatCount = l.getLayoutSequenceLengthByLayoutName(ln);
				layoutName = ln;
			case ArrayIterator(varName, arrayName):
				arrayIterator = resolveAsArray(RVArrayReference(arrayName));
				repeatCount = arrayIterator.length;
				valueVariableName = varName;
			case RangeIterator(start, end, step):
				rangeStart = resolveAsInteger(start);
				final rangeEnd = resolveAsInteger(end);
				rangeStep = resolveAsInteger(step);
				repeatCount = rangeIterationCount(rangeStart, rangeEnd, rangeStep, node);
			case StateAnimIterator(bmpVarName, animFilename, animationName, selectorRefs):
				if (!allowTileIterators)
					throw builderErrorAt(node, 'StateAnimIterator not supported in REPEAT2D');
				final selector = [for (k => v in selectorRefs) k => resolveAsString(v)];
				final animName = resolveAsString(animationName);
				tileSourceIterator = collectStateAnimFrames(animFilename, animName, selector);
				repeatCount = tileSourceIterator.length;
				bitmapVarName = bmpVarName;
			case TilesIterator(bmpVarName, tnVarName, sheetName, tileFilter):
				if (!allowTileIterators)
					throw builderErrorAt(node, 'TilesIterator not supported in REPEAT2D');
				bitmapVarName = bmpVarName;
				tilenameVarName = tnVarName;
				final sheet = getOrLoadSheet(sheetName);
				if (tileFilter != null) {
					final frames = sheet.getAnim(tileFilter);
					if (frames == null) {
						throw builderErrorAt(node, 'Tile "$tileFilter" not found in sheet "$sheetName". The tile filter must be an exact tile name (key) in the atlas.');
					}
					for (frame in frames) {
						if (frame != null && frame.tile != null) {
							tileSourceIterator.push(TSTile(frame.tile));
						}
					}
				} else {
					for (tn => entries in sheet.getContents()) {
						for (entry in entries) {
							if (entry != null) {
								tileSourceIterator.push(TSTile(entry.t));
								tilenameIterator.push(tn);
							}
						}
					}
				}
				repeatCount = tileSourceIterator.length;
		}

		return {
			dx: dx, dy: dy, repeatCount: repeatCount,
			layoutName: layoutName,
			arrayIterator: arrayIterator, valueVariableName: valueVariableName,
			rangeStart: rangeStart, rangeStep: rangeStep,
			tileSourceIterator: tileSourceIterator, tilenameIterator: tilenameIterator,
			bitmapVarName: bitmapVarName, tilenameVarName: tilenameVarName,
		};
	}

	private function setTileGroupRepeatIterationParams(varName:String, repeatType:RepeatType, info:{
		rangeStart:Int, rangeStep:Int,
		arrayIterator:Array<String>, valueVariableName:Null<String>,
		tileSourceIterator:Array<TileSource>, tilenameIterator:Array<String>,
		bitmapVarName:Null<String>, tilenameVarName:Null<String>,
	}, count:Int):Void {
		final resolvedIndex = switch repeatType {
			case RangeIterator(_, _, _): info.rangeStart + count * info.rangeStep;
			case _: count;
		};
		indexedParams.set(varName, Value(resolvedIndex));
		if (info.valueVariableName != null)
			indexedParams.set(info.valueVariableName, StringValue(info.arrayIterator[count]));
		if (info.bitmapVarName != null)
			indexedParams.set(info.bitmapVarName, TileSourceValue(info.tileSourceIterator[count]));
		if (info.tilenameVarName != null && count < info.tilenameIterator.length)
			indexedParams.set(info.tilenameVarName, StringValue(info.tilenameIterator[count]));
	}

	private function cleanupTileGroupRepeatExtraVars(info:{valueVariableName:Null<String>, bitmapVarName:Null<String>, tilenameVarName:Null<String>}):Void {
		if (info.valueVariableName != null) indexedParams.remove(info.valueVariableName);
		if (info.bitmapVarName != null) indexedParams.remove(info.bitmapVarName);
		if (info.tilenameVarName != null) indexedParams.remove(info.tilenameVarName);
	}

	@:nullSafety(Off)
	function buildTileGroup(node:Node, tileGroup:h2d.TileGroup, currentPos:Point, gridCoordinateSystem:GridCoordinateSystem,
			hexCoordinateSystem:HexCoordinateSystem, builderParams:BuilderParameters):Void {
		if (shouldBuildInFullMode(node, indexedParams) == false)
			return;
		this.currentNode = node;

		var pos = calculatePosition(node.pos, gridCoordinateSystem, hexCoordinateSystem).toPoint();
		currentPos.add(pos.x, pos.y);
		var skipChildren = false;
		var tileGroupTile = switch node.type {
			case NINEPATCH(sheet, tilename, width, height, mode, index, fps):
				if (fps != null)
					throw builderErrorAt(node, 'tileGroup does not support an animated ninepatch (fps:)');
				addNinePatchToTileGroup(node, resolveAsString(sheet), resolveAsString(tilename), width, height, currentPos, tileGroup,
					index == null ? 0 : resolveAsInteger(index), ninePatchTiled(mode, false));
				null;
			case BITMAP(TSGenerated(AutotileRef(autotileName, index)), hAlign, vAlign):
				addAutotileToTileGroup(node, resolveAsString(autotileName), resolveAsInteger(index), hAlign, vAlign, currentPos, tileGroup);
				null;
			case BITMAP(tileSource, hAlign, vAlign):
				var tile = loadTileSource(tileSource);
				// a picture whose atlas entry says `origin: frame`: where it sat in its frame
				final frame = framedSheetFrame(tileSource);
				if (frame != null) {
					tile = bh.base.FramedBitmap.placed(tile, frame, frameAnchorX(tileSource, hAlign), frameAnchorY(tileSource, vAlign));
				} else {
					var height = tile.height;
					var width = tile.width;
					final hasPivot = tileSource.match(TSPivot(_, _, _));
					var dh = if (hasPivot) tile.dy else switch vAlign {
						case Top: 0.;
						case Center: -(height * .5);
						case Bottom: -height;
					}
					var wh = if (hasPivot) tile.dx else switch hAlign {
						case Left: 0.;
						case Right: -width;
						case Center: -(width * .5);
					}

					tile = tile.sub(0, 0, width, height, wh, dh);
				}
				tile;
			case POINT:
				null;
			case SWITCH(paramName, arms):
				final matchedArm = resolveMatchedSwitchArm(paramName, arms);
				if (matchedArm != null) {
					for (child in matchedArm.children) {
						buildTileGroup(child, tileGroup, currentPos.clone(), gridCoordinateSystem, hexCoordinateSystem, builderParams);
					}
				}
				skipChildren = true;
				null;
			case REPEAT(varName, repeatType):
				final info = resolveTileGroupRepeatAxis(repeatType, node, true);
				final iterator = info.layoutName == null ? null : getLayouts().getIterator(info.layoutName);

				if (indexedParams.exists(varName))
					throw builderErrorAt(node, 'cannot use repeatable index param "$varName" as it is already defined');
				for (count in 0...info.repeatCount) {
					final gridCoordinateSystem = MultiAnimParser.getGridCoordinateSystem(node);
					final hexCoordinateSystem = MultiAnimParser.getHexCoordinateSystem(node);
					setTileGroupRepeatIterationParams(varName, repeatType, info, count);
					final resolvedChildren = resolveConditionalChildren(node.children, true);
					// Resolve layout point once per iteration (not per child)
					var layoutPt:Null<FPoint> = iterator != null ? iterator.next() : null;
					for (childNode in resolvedChildren) {
						var iterPos = currentPos.clone();
						switch repeatType {
							case StepIterator(_, _, _):
								iterPos.add(info.dx * count, info.dy * count);
							case LayoutIterator(_):
								iterPos.add(cast layoutPt.x, cast layoutPt.y);
							default:
						}
						buildTileGroup(childNode, tileGroup, iterPos, gridCoordinateSystem, hexCoordinateSystem, builderParams);
					}
					cleanupFinalVars(resolvedChildren, indexedParams);
				}
				indexedParams.remove(varName);
				cleanupTileGroupRepeatExtraVars(info);
				skipChildren = true;
				null;
			case REPEAT2D(varNameX, varNameY, repeatTypeX, repeatTypeY):
				final xInfo = resolveTileGroupRepeatAxis(repeatTypeX, node, false);
				final yInfo = resolveTileGroupRepeatAxis(repeatTypeY, node, false);

				if (indexedParams.exists(varNameX) || indexedParams.exists(varNameY))
					throw builderErrorAt(node, 'cannot use repeatable2d index param "$varNameX" or "$varNameY" as it is already defined');
				var yIterator = yInfo.layoutName == null ? null : getLayouts().getIterator(yInfo.layoutName);
				for (yCount in 0...yInfo.repeatCount) {
					var yOffsetX = 0;
					var yOffsetY = 0;
					switch repeatTypeY {
						case StepIterator(_, _, _):
							yOffsetX = yInfo.dx * yCount;
							yOffsetY = yInfo.dy * yCount;
						case LayoutIterator(_):
							var pt = yIterator.next();
							yOffsetX = cast pt.x;
							yOffsetY = cast pt.y;
						default:
					}
					var xIterator = xInfo.layoutName == null ? null : getLayouts().getIterator(xInfo.layoutName);
					for (xCount in 0...xInfo.repeatCount) {
						var xOffsetX = 0;
						var xOffsetY = 0;
						switch repeatTypeX {
							case StepIterator(_, _, _):
								xOffsetX = xInfo.dx * xCount;
								xOffsetY = xInfo.dy * xCount;
							case LayoutIterator(_):
								var pt = xIterator.next();
								xOffsetX = cast pt.x;
								xOffsetY = cast pt.y;
							default:
						}
						setTileGroupRepeatIterationParams(varNameX, repeatTypeX, xInfo, xCount);
						setTileGroupRepeatIterationParams(varNameY, repeatTypeY, yInfo, yCount);
						final resolvedChildren = resolveConditionalChildren(node.children, true);
						for (childNode in resolvedChildren) {
							var iterPos = currentPos.clone();
							iterPos.add(xOffsetX + yOffsetX, xOffsetY + yOffsetY);
							buildTileGroup(childNode, tileGroup, iterPos, gridCoordinateSystem, hexCoordinateSystem, builderParams);
						}
						cleanupFinalVars(resolvedChildren, indexedParams);
					}
				}
				indexedParams.remove(varNameX);
				indexedParams.remove(varNameY);
				cleanupTileGroupRepeatExtraVars(xInfo);
				cleanupTileGroupRepeatExtraVars(yInfo);
				skipChildren = true;
				null;
			case PIXELS(shapes):
				final pixelsResult = drawPixels(shapes, gridCoordinateSystem, hexCoordinateSystem);
				pixelsResult.pixelLines.tile;
			case FINAL_VAR(name, expr):
				evaluateAndStoreFinal(name, expr, node);
				null;
			default: throw builderErrorAt(node, 'unsupported node ' + node.uniqueNodeName + ' ' + node.type + ' in tileGroup mode');
		}

		addToTileGroup(node, currentPos, tileGroupTile, tileGroup);

		if (!skipChildren) { // for repeatable, as children were already processed
			final resolvedChildren = resolveConditionalChildren(node.children, true);
			for (childNode in resolvedChildren) {
				buildTileGroup(childNode, tileGroup, currentPos.clone(), MultiAnimParser.getGridCoordinateSystem(childNode),
					MultiAnimParser.getHexCoordinateSystem(childNode), builderParams);
			}
			cleanupFinalVars(resolvedChildren, indexedParams);
		}
	}

	function addToTileGroup(node:Node, currentPos:Point, tileGroupTile:h2d.Tile, tileGroup:h2d.TileGroup) {
		if (tileGroupTile != null) {
			tileGroupDrawChecks(node, tileGroup);
			final scale = node.scale == null ? 1.0 : resolveAsNumber(node.scale);
			final scaleYRV = node.scaleY;
			final scaleY = scaleYRV == null ? scale : resolveAsNumber(scaleYRV);
			// a bitmap's `flipX:` / `flipY:`: its picture mirrored where it is drawn, as outside a tile group
			final drawn = node.flipX == true || node.flipY == true ? bh.base.FramedBitmap.mirrored(tileGroupTile, node.flipX == true,
				node.flipY == true) : tileGroupTile;
			tileGroup.addTransform(currentPos.x, currentPos.y, scale, scaleY, 0, drawn);
		}
	}

	/** What a tile group draws an element with: its alpha; no filter, no blend mode but alpha. **/
	function tileGroupDrawChecks(node:Node, tileGroup:h2d.TileGroup):Void {
		tileGroup.setDefaultColor(0xFFFFFF, node.alpha != null ? resolveAsNumber(node.alpha) : 1.0);
		if (node.filter != null && node.filter != FilterNone)
			throw builderErrorAt(node, 'tileGroup does not support filters for ' + node.type);
		if (node.blendMode != null && node.blendMode != MBAlpha)
			throw builderErrorAt(node, 'tileGroup does not support blendMode other than Alpha for ' + node.type);
	}

	/**
	 * `bitmap(generated(autotile(name, index)))` in a tile group: the source's own picture, flipped and
	 * turned in the group's vertices as its mapping says (then mirrored as the bitmap's `flipX:` /
	 * `flipY:` say), so it is drawn from the source's texture with the rest of the group: no turned copy.
	 * Aligned and scaled as any bitmap in a tile group is: the turned picture's box at the position, moved
	 * by the alignment, its offset in its frame not kept.
	 */
	function addAutotileToTileGroup(node:Node, name:String, index:Int, hAlign:HorizontalAlign, vAlign:VerticalAlign, currentPos:Point,
			tileGroup:h2d.TileGroup):Void {
		final placed = autotilePlacement(name, getAutotileDef(name), index, 0, 0);
		if (placed == null)
			return; // a corner format's 0: nothing drawn
		tileGroupDrawChecks(node, tileGroup);
		final scale = node.scale == null ? 1.0 : resolveAsNumber(node.scale);
		final scaleYRV = node.scaleY;
		final scaleY = scaleYRV == null ? scale : resolveAsNumber(scaleYRV);
		final r = placed.rotation;
		final odd = (r & 1) != 0;
		// the bitmap's mirror is after the turn: past a quarter turn a mirror across is one down the
		// source, so it joins the mapping's flips on the other axis
		final mirrorX = node.flipX == true, mirrorY = node.flipY == true;
		final flipX = ((placed.transform & bh.base.Autotile.FLIP_X) != 0) != (odd ? mirrorY : mirrorX);
		final flipY = ((placed.transform & bh.base.Autotile.FLIP_Y) != 0) != (odd ? mirrorX : mirrorY);
		final source = placed.source;
		final tile = source.clone();
		if (flipX) tile.flipX();
		if (flipY) tile.flipY();
		tile.dx = 0;
		tile.dy = 0;
		final tw = source.width, th = source.height;
		// the turned picture's box, aligned as a bitmap's
		final pw = odd ? th : tw, ph = odd ? tw : th;
		final wh = switch hAlign {
			case Left: 0.;
			case Right: -pw;
			case Center: -(pw * .5);
		}
		final dh = switch vAlign {
			case Top: 0.;
			case Center: -(ph * .5);
			case Bottom: -ph;
		}
		final px = currentPos.x + wh * scale, py = currentPos.y + dh * scaleY;
		// turned about its origin: clockwise the picture's x goes down the screen, so it takes the y scale
		switch r {
			case 0: tileGroup.addTransform(px, py, scale, scaleY, 0, tile);
			case 1: tileGroup.addTransform(px + th * scale, py, scaleY, scale, Math.PI / 2, tile);
			case 2: tileGroup.addTransform(px + tw * scale, py + th * scaleY, scale, scaleY, Math.PI, tile);
			default: tileGroup.addTransform(px, py + tw * scaleY, scaleY, scale, -Math.PI / 2, tile);
		}
	}

	/** A nine-patch baked into a tile group: frame `index` of the name, its edges and middle stretched
	 *  (`tiled` false, the tile group's default since it bakes one tile each) or repeated. */
	function addNinePatchToTileGroup(node:Node, sheet:String, tilename:String, widthRV:ReferenceableValue, heightRV:ReferenceableValue,
			currentPos:Point, tileGroup:h2d.TileGroup, index:Int = 0, tiled:Bool = false):Void {
		final atlasSheet = getOrLoadSheet(sheet);
		if (atlasSheet == null)
			throw builderError('sheet $sheet could not be loaded');
		final entries = atlasSheet.getContents().get(tilename);
		if (entries == null || entries.length == 0 || entries[0] == null)
			throw builderError('tile $tilename in sheet $sheet could not be loaded');
		if (index < 0 || index >= entries.length || entries[index] == null)
			throw builderError('tile $tilename in sheet $sheet has no frame $index');
		final entry = entries[index];
		final srcTile = entry.t;
		if (entry.split == null || entry.split.length != 4)
			throw builderError('tile $tilename in sheet $sheet is not a valid 9-patch (needs split with 4 values)');

		final bl:Float = entry.split[0]; // border left
		final br:Float = entry.split[1]; // border right
		final bt:Float = entry.split[2]; // border top
		final bb:Float = entry.split[3]; // border bottom

		final targetW:Float = resolveAsNumber(widthRV);
		final targetH:Float = resolveAsNumber(heightRV);
		final scale:Float = node.scale == null ? 1.0 : resolveAsNumber(node.scale);
		final scaleYRV = node.scaleY;
		final scaleY:Float = scaleYRV == null ? scale : resolveAsNumber(scaleYRV);

		if (node.filter != null && node.filter != FilterNone)
			throw builderErrorAt(node, 'tileGroup does not support filters for ' + node.type);
		if (node.blendMode != null && node.blendMode != MBAlpha)
			throw builderErrorAt(node, 'tileGroup does not support blendMode other than Alpha for ' + node.type);

		tileGroup.setDefaultColor(0xFFFFFF, node.alpha != null ? resolveAsNumber(node.alpha) : 1.0);

		final px:Float = currentPos.x;
		final py:Float = currentPos.y;

		// Source inner region dimensions
		final srcInnerW:Float = srcTile.width - bl - br;
		final srcInnerH:Float = srcTile.height - bt - bb;

		// Target inner region dimensions
		final innerW:Float = targetW - bl - br;
		final innerH:Float = targetH - bt - bb;

		// 4 corners (no stretching, rendered at native border sizes)
		if (bl > 0 && bt > 0) {
			final t = srcTile.sub(0, 0, bl, bt);
			tileGroup.addTransform(px, py, scale, scaleY, 0, t);
		}
		if (br > 0 && bt > 0) {
			final t = srcTile.sub(srcTile.width - br, 0, br, bt);
			tileGroup.addTransform(px + (targetW - br) * scale, py, scale, scaleY, 0, t);
		}
		if (bl > 0 && bb > 0) {
			final t = srcTile.sub(0, srcTile.height - bb, bl, bb);
			tileGroup.addTransform(px, py + (targetH - bb) * scaleY, scale, scaleY, 0, t);
		}
		if (br > 0 && bb > 0) {
			final t = srcTile.sub(srcTile.width - br, srcTile.height - bb, br, bb);
			tileGroup.addTransform(px + (targetW - br) * scale, py + (targetH - bb) * scaleY, scale, scaleY, 0, t);
		}

		// A piece of the source, `sx, sy, sw, sh`, filling `w × h` at `x, y`: stretched, or repeated
		// (the last repeat cut to what is left, as ScaleGrid draws a tiled border).
		inline function fill(sx:Float, sy:Float, sw:Float, sh:Float, x:Float, y:Float, w:Float, h:Float) {
			if (!tiled) {
				final t = srcTile.sub(sx, sy, sw, sh);
				t.scaleToSize(w, h);
				tileGroup.addTransform(x, y, scale, scaleY, 0, t);
			} else {
				var dy = 0.;
				while (dy < h) {
					final ph = Math.min(sh, h - dy);
					var dx = 0.;
					while (dx < w) {
						final pw = Math.min(sw, w - dx);
						tileGroup.addTransform(x + dx * scale, y + dy * scaleY, scale, scaleY, 0, srcTile.sub(sx, sy, pw, ph));
						dx += sw;
					}
					dy += sh;
				}
			}
		}

		// 4 edges (one direction fills the target)
		if (srcInnerW > 0 && bt > 0 && innerW > 0)
			fill(bl, 0, srcInnerW, bt, px + bl * scale, py, innerW, bt);
		if (srcInnerW > 0 && bb > 0 && innerW > 0)
			fill(bl, srcTile.height - bb, srcInnerW, bb, px + bl * scale, py + (targetH - bb) * scaleY, innerW, bb);
		if (bl > 0 && srcInnerH > 0 && innerH > 0)
			fill(0, bt, bl, srcInnerH, px, py + bt * scaleY, bl, innerH);
		if (br > 0 && srcInnerH > 0 && innerH > 0)
			fill(srcTile.width - br, bt, br, srcInnerH, px + (targetW - br) * scale, py + bt * scaleY, br, innerH);

		// Center (both directions)
		if (srcInnerW > 0 && srcInnerH > 0 && innerW > 0 && innerH > 0)
			fill(bl, bt, srcInnerW, srcInnerH, px + bl * scale, py + bt * scaleY, innerW, innerH);
	}

	/** Whether a nine-patch repeats its edges and middle: the element's own word, else the
	 *  programmable's `settings { ninepatch => stretch | tile }`, else `elementDefaultTiled`
	 *  (`ninepatch()` tiles, a flow's `background:` and a tile group stretch). */
	function ninePatchTiled(mode:Null<NinePatchMode>, elementDefaultTiled:Bool):Bool {
		if (mode == null)
			mode = defaultNinePatchMode();
		return switch mode {
			case null: elementDefaultTiled;
			case NPTile: true;
			case NPStretch: false;
		};
	}

	/** The `settings { ninepatch => … }` of the programmable being built (the innermost one, for
	 *  a `staticRef`), or null when it has none. */
	function defaultNinePatchMode():Null<NinePatchMode> {
		if (buildingRefs.length == 0)
			return null;
		final root = multiParserResult.nodes.get(buildingRefs[buildingRefs.length - 1]);
		if (root == null || root.settings == null)
			return null;
		final setting = root.settings.get("ninepatch");
		if (setting == null)
			return null;
		final word = switch setting.value {
			case RVString(s): s.toLowerCase();
			default: throw builderErrorAt(root, 'settings { ninepatch => … }: expected stretch or tile', "ninepatch_mode");
		};
		return switch word {
			case "stretch": NPStretch;
			case "tile": NPTile;
			default: throw builderErrorAt(root, 'settings { ninepatch => $word }: expected stretch or tile', "ninepatch_mode");
		};
	}

	static function copyNinePatchBorders(from:h2d.ScaleGrid, to:h2d.ScaleGrid):Void {
		to.borderLeft = from.borderLeft;
		to.borderRight = from.borderRight;
		to.borderTop = from.borderTop;
		to.borderBottom = from.borderBottom;
	}

	@:nullSafety(Off)
	function build(node:Node, buildMode:InternalBuildMode, gridCoordinateSystem:GridCoordinateSystem, hexCoordinateSystem:HexCoordinateSystem,
			internalResults:InternalBuilderResults, builderParams:BuilderParameters):h2d.Object {
		// Consume unconditionally — the flag is only meaningful for the exact call it was set for
		final chainArmLosing = pendingChainArmLosing;
		pendingChainArmLosing = false;
		// The arm a show materializes is tracked already: no second deferral, sentinel or entry
		final materializing = materializingNode == node;
		if (materializing) materializingNode = null;
		final iterationOffsetX = pendingIterationOffsetX;
		final iterationOffsetY = pendingIterationOffsetY;
		pendingIterationOffsetX = 0;
		pendingIterationOffsetY = 0;
		final nodeVisible = shouldBuildInFullMode(node, indexedParams);
		if (!nodeVisible && (!incrementalMode || suppressConditionalTracking))
			return null;
		this.currentNode = node;
		this.currentInternalResults = internalResults;
		var skipChildren = false;
		var layersParent:Null<h2d.Layers> = null;

		var selectedBuildMode:Null<InternalBuildMode> = null;
		var current = switch buildMode {
			case RootMode: null;
			case ObjectMode(current):
				current;
			case LayersMode(current):
				current;
				layersParent = current;
				current;
			case TileGroupMode(tg):
				buildTileGroup(node, tg, new Point(0, 0), gridCoordinateSystem, hexCoordinateSystem, builderParams);
				return null;
		}

		function addChild(toAdd:h2d.Object) {
			if (node.layer != -1) {
				if (layersParent != null)
					layersParent.add(toAdd, node.layer);
				else
					throw builderErrorAt(node, 'No layers parent for ' + node.uniqueNodeName + '-' + node.type);
			} else if (current != null) {
				final anchor = spliceAnchor;
				if (anchor != null && anchor.parent == current) {
					current.addChildAt(toAdd, current.getChildIndex(anchor) + 1);
					spliceAnchor = toAdd;
				} else
					current.addChild(toAdd);
			}
			// else do not add as this is root node
		}

		// Deferred build: skip expression evaluation for non-visible conditional nodes (like repeatables).
		// Losing @else/@default chain arms (chainArmLosing, flagged by the sibling loop) take the
		// same path — their nodeVisible is a passthrough `true`, but eagerly building them would
		// evaluate expressions with params that satisfy the PRECEDING arm's guard, not their own.
		// APPLY and FINAL_VAR are excluded — APPLY modifies the parent (handled via conditionalApplyEntries),
		// FINAL_VAR defines constants with no visual output. Nodes with per-element @flow.*
		// properties are excluded too: the deferred wrapper is a plain h2d.Object between the
		// flow and the element, so materialization would apply the props outside a flow parent
		// and throw — these build eagerly and toggle via remove/add with saved FlowProperties.
		// A spacer likewise: it is nothing but its flow properties, so it must be the flow's own child.
		if ((!nodeVisible || chainArmLosing) && incrementalMode && !suppressConditionalTracking && node.conditionals != NoConditional && incrementalContext != null
				&& !materializing && !node.type.match(APPLY) && !node.type.match(FINAL_VAR(_, _)) && !node.type.match(SPACER(_, _))
				&& node.flowProperties == null) {
			final sentinel = new h2d.Object();
			sentinel.visible = false; // keep h2d.Flow from counting the anchor as a layout child
			addChild(sentinel);
			// A repeat in a flow is spliced into it: its marker stands for it until it is shown
			final splice = spliceFlowFor(node, current) != null ? new FlowSpliceMarker() : null;
			var wrapper = splice != null ? (splice : h2d.Object) : new h2d.Object();
			addChild(wrapper);
			wrapper.name = node.uniqueNodeName;
			final deferParent = if (node.layer != -1 && layersParent != null) cast(layersParent, h2d.Object) else current;
			incrementalContext.trackDeferredConditional(wrapper, node, sentinel, deferParent, node.layer,
				gridCoordinateSystem, hexCoordinateSystem, internalResults, builderParams);
			// Its end comes back with it (no items yet)
			if (splice != null) {
				addChild(splice.end);
				splice.hold();
			}
			// Remove from graph — sentinel stays as position anchor
			if (deferParent != null) deferParent.removeChild(wrapper);
			return wrapper;
		}

		final builtObject:BuiltHeapsComponent = switch node.type {
			case FLOW(maxWidth, maxHeight, minWidth, minHeight, lineHeight, colWidth, layout, paddingTop, paddingBottom, paddingLeft, paddingRight,
				horizontalSpacing, verticalSpacing, debug, multiline, bgSheet, bgTile, overflow, fillWidth, fillHeight, reverse, hAlign, vAlign, bgMode):
				var f = new h2d.Flow();

				if (maxWidth != null)
					f.maxWidth = resolveAsInteger(maxWidth);
				if (maxHeight != null)
					f.maxHeight = resolveAsInteger(maxHeight);
				if (minWidth != null)
					f.minWidth = resolveAsInteger(minWidth);
				if (minHeight != null)
					f.minHeight = resolveAsInteger(minHeight);

				if (lineHeight != null)
					f.lineHeight = resolveAsInteger(lineHeight);
				if (colWidth != null)
					f.colWidth = resolveAsInteger(colWidth);
				if (layout != null)
					f.layout = MacroCompatConvert.toH2dFlowLayout(layout);

				if (paddingTop != null)
					f.paddingTop = resolveAsInteger(paddingTop);
				if (paddingBottom != null)
					f.paddingBottom = resolveAsInteger(paddingBottom);
				if (paddingLeft != null)
					f.paddingLeft = resolveAsInteger(paddingLeft);
				if (paddingRight != null)
					f.paddingRight = resolveAsInteger(paddingRight);

				if (horizontalSpacing != null)
					f.horizontalSpacing = resolveAsInteger(horizontalSpacing);
				if (verticalSpacing != null)
					f.verticalSpacing = resolveAsInteger(verticalSpacing);

				f.debug = debug;
				f.multiline = multiline;
				f.overflow = if (overflow != null) MacroCompatConvert.toH2dFlowOverflow(overflow) else Limit;
				if (fillWidth) f.fillWidth = true;
				if (fillHeight) f.fillHeight = true;
				if (reverse) f.reverse = true;

				if (hAlign != null)
					f.horizontalAlign = MacroCompatConvert.toH2dFlowAlign(hAlign);
				if (vAlign != null)
					f.verticalAlign = MacroCompatConvert.toH2dFlowAlign(vAlign);

				if (bgSheet != null && bgTile != null) {
					final sg = load9Patch(resolveAsString(bgSheet), resolveAsString(bgTile));
					f.borderLeft = sg.borderLeft;
					f.borderRight = sg.borderRight;
					f.borderTop = sg.borderTop;
					f.borderBottom = sg.borderBottom;
					f.backgroundTile = sg.tile;
					// A flow's background stretches (Heaps' default) unless the file says `tile`.
					if (ninePatchTiled(bgMode, false))
						@:privateAccess ProgrammableBuilder.setNinePatchMode(f.background, true);
				}

				HeapsFlow(f);
			case LAYERS:
				final l = new Layers(current);
				selectedBuildMode = LayersMode(l);
				HeapsLayers(l);
			case MASK(width, height):
				final w = Math.round(resolveAsNumber(width));
				final h = Math.round(resolveAsNumber(height));
				final m = new Mask(w, h);
				HeapsMask(m);
			case SPACER(width, height):
				final obj = new h2d.Object();
				skipChildren = true;
				HeapsObject(obj);
			case SLOT(parameters, paramOrder):
				final container = new h2d.Object();
				HeapsObject(container);
			case SLOT_CONTENT:
				final obj = new SlotContentRoot();
				HeapsObject(obj);
			case NINEPATCH(sheet, tilename, width, height, mode, index, fps):
				final sheetName = resolveAsString(sheet);
				final tileName = resolveAsString(tilename);
				final frame = index == null ? 0 : resolveAsInteger(index);
				final sg:h2d.ScaleGrid = if (fps != null) {
					// Every frame of the name, played in a loop; `index:` is the frame it starts on.
					final anim = load9PatchAnimated(sheetName, tileName, resolveAsNumber(fps));
					if (frame != 0) anim.seek(frame);
					anim;
				} else
					load9Patch(sheetName, tileName, frame);
				sg.width = resolveAsNumber(width);
				sg.height = resolveAsNumber(height);
				ProgrammableBuilder.setNinePatchMode(sg, ninePatchTiled(mode, true));
				NinePatch(sg);
			case BITMAP(tileSource, hAlign, vAlign):
				var tile = loadTileSource(tileSource);
				// a picture whose atlas entry says `origin: frame`: where it sat in its frame, aligned over the frame
				final frame = framedSheetFrame(tileSource);
				final ax = frameAnchorX(tileSource, hAlign);
				final ay = frameAnchorY(tileSource, vAlign);
				if (frame != null) {
					tile = bh.base.FramedBitmap.placed(tile, frame, ax, ay);
				} else {
					var height = tile.height;
					var width = tile.width;
					final hasPivot = tileSource.match(TSPivot(_, _, _));
					var dh = if (hasPivot) tile.dy else switch vAlign {
						case Top: 0.;
						case Center: -(height * .5);
						case Bottom: -height;
					}
					var wh = if (hasPivot) tile.dx else switch hAlign {
						case Left: 0.;
						case Right: -width;
						case Center: -(width * .5);
					}

					tile = tile.sub(0, 0, width, height, wh, dh);
				}
				final mirror = node.flipX == true || node.flipY == true;
				var b = if (isSheetSource(tileSource) || mirror) {
					final fb = new bh.base.FramedBitmap(tile);
					fb.setFrame(frame, ax, ay);
					// `flipX:` / `flipY:`: its picture mirrored where it is drawn
					if (mirror) fb.setMirror(node.flipX == true, node.flipY == true);
					fb;
				} else new h2d.Bitmap(tile);
				switch tileSource {
					case TSGenerated(ShaderGround(name, _, _, args)): b.filter = groundFilter(null, name, args);
					default:
				}
				HeapsBitmap(b);
			case TEXT(textDef):
				final font = resourceLoader.loadFont(resolveAsString(textDef.fontName));
				var t = new bh.base.InkText(font);
				t.textAlign = switch textDef.halign {
					case null: Left;
					case Left: Left;
					case Right: Right;
					case Center: Center;
				}
				applyTextAlignWidth(t, textDef, node, gridCoordinateSystem);
				t.letterSpacing = textDef.letterSpacing;
				t.lineSpacing = textDef.lineSpacing;
				t.lineBreak = textDef.lineBreak;
				if (textDef.dropShadowXY != null) {
					t.dropShadow = {
						dx: textDef.dropShadowXY.x,
						dy: textDef.dropShadowXY.y,
						color: textDef.dropShadowColor,
						alpha: textDef.dropShadowAlpha,
					};
				}
				bh.base.HeapsUtils.setTextColor(t, resolveAsColorInteger(textDef.color));
				t.text = resolveAsString(textDef.text);
				if (textDef.autoFitFonts != null)
					applyAutoFit(t, textDef, node);
				HeapsText(t);
			case RICHTEXT(textDef):
				final font = resourceLoader.loadFont(resolveAsString(textDef.fontName));
				final ht = createHtmlText(font);

				if (textDef.styles != null) {
					for (style in textDef.styles) {
						final color:Null<Int> = if (style.color != null) resolveAsColorInteger(style.color) & 0xFFFFFF else null;
						final fontStr:Null<String> = if (style.fontName != null) resolveAsString(style.fontName) else null;
						ht.defineHtmlTag(TextMarkupConverter.escapeStyleName(style.name), color, fontStr);
					}
				}
				if (textDef.images != null) {
					final imageMap = new haxe.ds.StringMap<h2d.Tile>();
					for (img in textDef.images) {
						imageMap.set(img.name, loadTileSource(img.tileSource));
					}
					ht.loadImage = (url) -> imageMap.get(url);
				}
				if (textDef.condenseWhite != null) {
					ht.condenseWhite = textDef.condenseWhite;
				}
				ht.onHyperlink = (url) -> {
					if (builderParams != null && builderParams.callback != null) {
						try {
							builderParams.callback(Name("link:" + url));
						} catch (e:Dynamic) {
							#if MULTIANIM_DEV
							trace('Hyperlink callback error: $e');
							#end
							#if MULTIANIM_STRICT
							throw e;
							#end
						}
					}
				};
				ht.onOverHyperlink = (url) -> {
					hxd.System.setCursor(Button);
				};
				ht.onOutHyperlink = (url) -> {
					hxd.System.setCursor(Default);
				};
				internalResults.htmlTextsWithLinks.push(ht);

				ht.textAlign = switch textDef.halign {
					case null: Left;
					case Left: Left;
					case Right: Right;
					case Center: Center;
				}
				applyTextAlignWidth(ht, textDef, node, gridCoordinateSystem);
				ht.letterSpacing = textDef.letterSpacing;
				ht.lineSpacing = textDef.lineSpacing;
				ht.lineBreak = textDef.lineBreak;
				if (textDef.dropShadowXY != null) {
					ht.dropShadow = {
						dx: textDef.dropShadowXY.x,
						dy: textDef.dropShadowXY.y,
						color: textDef.dropShadowColor,
						alpha: textDef.dropShadowAlpha,
					};
				}

				bh.base.HeapsUtils.setTextColor(ht, resolveAsColorInteger(textDef.color));
				final rawText = resolveAsString(textDef.text);
				ht.text = TextMarkupConverter.convert(rawText, TextMarkupConverter.styleNamesOf(textDef.styles));
				if (textDef.autoFitFonts != null)
					applyAutoFit(ht, textDef, node);

				HeapsText(ht);
			// case HTMLTEXT(fontname, textRef, color, align, textAlignWidth):
			// 	final font = resourceLoader.loadFont(resolveAsString(fontname));
			// 	var t = new h2d.HtmlText(font);
			// 	t.loadFont = x->resourceLoader.loadFont(x);
			// 	t.loadImage = x->resourceLoader.loadTile(x);

			// 	t.text = resolveAsString(textRef);
			// 	t.textColor = resolveAsColorInteger(color);

			// 	t.textAlign = switch align {
			// 		case null: Left;
			// 		case Left: Left;
			// 		case Right: Right;
			// 		case Center: Center;
			// 	}
			// 	if (textAlignWidth != null) t.maxWidth = textAlignWidth;
			// 	HeapsText(t);

			case RELATIVE_LAYOUTS(_): throw builderErrorAt(node, 'layouts not allowed as non-root node');
			case ANIMATED_PATH(_): throw builderErrorAt(node, 'animatedPath not allowed as non-root node');
			case PATHS(_): throw builderErrorAt(node, 'paths not allowed as non-root node');
			case CURVES(_): throw builderErrorAt(node, 'curves not allowed as non-root node');
			case PARTICLES(particlesDef):
				Particles(createParticleImpl(particlesDef, node.uniqueNodeName));
			case PALETTE(_): throw builderErrorAt(node, 'palette not allowed as non-root node');
			case CURSORS(_): throw builderErrorAt(node, 'cursor not allowed as non-root node');
			case SOUNDS(_): throw builderErrorAt(node, 'sounds not allowed as non-root node');
			case MIX(_): throw builderErrorAt(node, 'mix not allowed as non-root node');
			case MUSIC(_): throw builderErrorAt(node, 'music not allowed as non-root node');
			case AUTOTILE(_): throw builderErrorAt(node, 'autotile not allowed as non-root node');
			case TILESET(_): throw builderErrorAt(node, 'tileset not allowed as non-root node');
			case TILEMAP(_): throw builderErrorAt(node, 'a tilemap { } definition is placed with tilemap(name)');
			case PROGRAMMABLE3D(_): throw builderErrorAt(node, 'a programmable3d is built with buildProgrammable3D(name), into a 3D scene');
			case BLOCK3D(B3Look, _): throw builderErrorAt(node, 'a look is built with buildLook3D(name), and put on a 3D scene');
			case BLOCK3D(B3Camera, _): throw builderErrorAt(node, 'a camera is built with buildCamera3D(name), and moves a 3D camera');
			case BLOCK3D(B3Scene, _): throw builderErrorAt(node, 'a scene is built with buildScene3D(name) (view3d("name", width: w, height: h) shows one in a screen)');
			case PARTICLES3D(_): throw builderErrorAt(node, 'a particles3d is built with buildParticles3D(name), into a 3D scene, or put on a point by a particles line of a programmable3d');
			case TILEMAP_REF(extRef, mapName):
				skipChildren = true;
				HeapsObject(extRef == null ? buildTilemap(mapName) : importedBuilder(extRef, node).buildTilemap(mapName));
			case TILEMAP_FILL(extRef, tileset, terrain, cols, rows):
				skipChildren = true;
				final map = buildTilemapFill(tileset, resolveAsString(terrain), resolveAsInteger(cols), resolveAsInteger(rows), extRef, node);
				trackTilemapFill(node, map, terrain, cols, rows);
				HeapsObject(map);
			case VIEW3D(def):
				final view = new bh.ui.View3D(1, 1);
				setView3DOf(view, def, node);
				trackView3D(node, view, def);
				tellOfView3D(view);
				HeapsObject(view);
			case MODEL3D(def):
				final view = new bh.ui.ModelView3D();
				setModel3DOf(view, def, node);
				trackModel3D(node, view, def);
				tellOfView3D(view);
				HeapsObject(view);
			case ATLAS2(_): throw builderErrorAt(node, 'atlas2 is a definition node, not a renderable element');
			case DATA(_): throw builderErrorAt(node, 'data is a definition node, not a renderable element');

			case PLACEHOLDER(type, source):
				var settings = resolveSettings(node);

				function getH2dObj(result:CallbackResult):Null<h2d.Object> {
					return switch result {
						case CBRObject(val): val;
						case CBRNoResult: null;
						case null: null;
						default: throw builderError('expected h2d.object but got $result');
					}
				}
				var callbackResultH2dObject:Null<h2d.Object> = switch source {
					case PRSCallback(callbackName):
						getH2dObj(builderParams.callback(Placeholder(resolveAsString(callbackName))));
					case PRSCallbackWithIndex(callbackName, index):
						getH2dObj(builderParams.callback(PlaceholderWithIndex(resolveAsString(callbackName), resolveAsInteger(index))));
					case PRSBuilderParameterSource(callbackName):
						if (builderParams.placeholderObjects == null) null; else {
							var param = builderParams.placeholderObjects.get(resolveAsString(callbackName));
							switch param {
								case null: null;
								case PVObject(obj):
									#if MULTIANIM_DEV
									if (settings != null)
										trace('Warning: PVObject placeholder "' + resolveAsString(callbackName) + '" ignores .manim settings — use PVFactory instead to receive settings');
									#end
									obj;
								case PVFactory(factoryMethod):
									factoryMethod(settings);
								case PVComponent(factoryMethod, _):
									factoryMethod(settings);
							}
						}
				}
				#if MULTIANIM_DEV
				// Track callback-provided objects for hot reload reuse
				if (callbackResultH2dObject != null) {
					switch source {
						case PRSCallback(callbackName):
							devPlaceholderCapture.push({name: resolveAsString(callbackName), index: null, object: callbackResultH2dObject});
						case PRSCallbackWithIndex(callbackName, index):
							devPlaceholderCapture.push({name: resolveAsString(callbackName), index: resolveAsInteger(index), object: callbackResultH2dObject});
						case PRSBuilderParameterSource(callbackName):
							devPlaceholderCapture.push({name: resolveAsString(callbackName), index: null, object: callbackResultH2dObject});
					}
				}
				#end

				if (callbackResultH2dObject == null) {
					switch type {
						case PHTileSource(source):
							final tile = loadTileSource(source);
							HeapsBitmap(new h2d.Bitmap(tile));
						case PHNothing: HeapsObject(new h2d.Object());
						case PHError: throw builderErrorAt(node, 'placeholder ' + node.updatableName + ', type ' + node.type + ' configured in error mode, no input from $source');
					}
				} else {
					HeapsObject(callbackResultH2dObject);
				}

			case STATIC_REF(externalReference, progRefRV, parameters):
				final reference = resolveRefName(progRefRV);
				var builder = importedBuilder(externalReference, node);
				checkRefTarget(node, "staticRef", builder, progRefRV, reference);

				var result = builder.buildWithParameters(reference, parameters, builderParams, indexedParams, false, this);
				var object = result?.object;
				if (object == null)
					throw builderErrorAt(node, 'could not build staticRef $reference');
				// `hide => [...]`: layers of the stateanims it draws left out (codegen: ProgrammableBuilder.buildStaticRef)
				hideRefLayers(node, "staticRef", reference, object, true);
				// The target's interactives belong to the enclosing result: the nested build is a
				// snapshot, so its list is final — with those of the dynamicRefs it places (out of
				// reach otherwise). A codegen instance lists them from its scene graph.
				for (o in result.getInteractives())
					internalResults.interactives.push(o);

				// When the referenced programmable has a non-zero pos, buildWithParameters wraps it:
				// holder(0,0) → retRoot(posX,posY) → children
				// Reference children should be added to retRoot so they inherit the position offset,
				// not to the holder which is at (0,0).
				if (object.numChildren == 1) {
					final inner = object.getChildAt(0);
					if (inner.x != 0 || inner.y != 0) {
						selectedBuildMode = ObjectMode(inner);
					}
				}

				final rebuilt = trackStaticRefRebuild(node, externalReference, progRefRV, parameters, object, internalResults);
				HeapsObject(rebuilt != null ? rebuilt : object);

			case DYNAMIC_REF(externalReference, progRefRV, parameters):
				// A $name a parameter can change (itself, or a @final that uses one) is wrapped and
				// followed; a loop variable or a constant @final names one programmable, placed as
				// by its name (as codegen places it)
				final isDynamicName = switch progRefRV {
					case RVReference(r) if (indexedParams.exists(r)):
						Lambda.exists(expandFinalAliases([r]), t -> isParameterAt(node, t));
					default: false;
				};
				final reference = resolveRefName(progRefRV);
				var builder = importedBuilder(externalReference, node);
				checkRefTarget(node, "dynamicRef", builder, progRefRV, reference);

				// Build with incremental: true so the dynamicRef supports setParameter
				var result = builder.buildWithParameters(reference, parameters, builderParams, indexedParams, true, this);
				var object = result?.object;
				if (object == null)
					throw builderErrorAt(node, 'could not build dynamicRef $reference');
				// `hide => [...]`: layers of the stateanims it draws left out, and of those it draws after a
				// rebuild of its own (codegen: ProgrammableBuilder.buildDynamicRef)
				hideDynamicRefLayers(node, reference, result);

				// For dynamic name refs, wrap in a container for easy rebuild
				final container = if (isDynamicName) {
					final c = new h2d.Object();
					c.addChild(object);
					c;
				} else null;

				// Key for dynamicRefs map: explicit #name if present, else referenced programmable
				// name. Indexed forms (#name[$i] / #name[$x,$y]) include the current index so each
				// repeatable iteration gets a distinct entry. Each writer appends to the per-key
				// array — collision = arr.length > 1 for unnamed sites, surfaced at getDynamicRef.
				// Explicit `#name` collisions (two sites sharing the same explicit name) are a hard
				// build error: there is no sensible fetch behavior for ambiguous explicit names.
				final dynRefKey = resolveDynamicRefKey(node, reference);
				final hasExplicitName = !node.updatableName.match(UNTObject(null));
				final existingArr = internalResults.dynamicRefs.get(dynRefKey);
				result.siteNode = node;
				if (hasExplicitName && existingArr != null && existingArr.length > 0) {
					// Allowed only between mutually exclusive arms: one of them is shown at a time
					for (w in existingArr)
						if (!inExclusiveArms(w.siteNode, node))
							throw builderErrorAt(node, "duplicate dynamicRef name \"" + dynRefKey + "\" — two #name dynamicRef sites share the same name. Names must be unique within a programmable, except in mutually exclusive @()/@else/@default arms.");
					for (w in existingArr)
						w.exclusiveSite = true;
					result.exclusiveSite = true;
				}
				if (existingArr == null) internalResults.dynamicRefs.set(dynRefKey, [result]);
				else existingArr.push(result);

				// Register parameter bindings for incremental propagation.
				final forwardingCtx = (incrementalMode && incrementalContext != null) ? incrementalContext : null;
				// The context the child belongs to, tracked or not (a @switch arm, a param-dependent
				// repeat: built again with no tracking, the child is still part of the result)
				final linkCtx = forwardingCtx != null ? forwardingCtx : linkContext();
				// The child animates its transitions with the enclosing build's manager: an imported
				// file's builder has none of its own. A codegen arm or repeat body has no context: the
				// instance's manager, over the one the child took from its builder.
				final unlinked:Null<TweenManager> = linkCtx == null ? unlinkedTweens : null;
				final enclosingTweens:Null<TweenManager> = linkCtx != null && linkCtx.tweenManager != null ? linkCtx.tweenManager : (unlinked != null ? unlinked : tweenManager);
				if (enclosingTweens != null && result.incrementalContext != null
					&& (unlinked != null || result.incrementalContext.tweenManager == null))
					result.setTweenManager(enclosingTweens);
				// Its own rebuilds reach the result's rebuild listeners (a screen resyncs on them)
				if (linkCtx != null && result.incrementalContext != null)
					result.incrementalContext.parentContext = linkCtx;
				else {
					// a codegen @switch arm or repeat body: the instance's listeners, told directly
					final relay = unlinkedRebuilt;
					if (relay != null && result.incrementalContext != null)
						result.incrementalContext.addRebuildListener(relay);
				}
				#if MULTIANIM_DEV
				// The child's inputs are this site's arguments: a hot reload applies the file's
				if (result.incrementalContext != null)
					result.incrementalContext.markSiteArguments([for (k in parameters.keys()) k]);
				#end
				// A loop variable or nested @final in the arguments is gone from the owning context
				// by the time a parameter changes: keep the build-time params as the site's scope
				// (inScope lays the live params over it) for the forwarding and template swaps.
				var refScope:Null<Map<String, ResolvedIndexParameters>> = null;
				if (forwardingCtx != null) {
					final argRefs:Array<String> = [];
					for (value in parameters)
						collectParamRefs(value, argRefs);
					for (r in argRefs)
						if (!forwardingCtx.hasParameter(r)) {
							refScope = indexedParams.copy();
							break;
						}
				}
				if (forwardingCtx != null && result.incrementalContext != null) {
					final childNode = builder.multiParserResult.nodes?.get(reference);
					final childDefs = childNode != null ? builder.getProgrammableParameterDefinitions(childNode) : new Map();
					for (childParam => value in parameters) {
						final refs:Array<String> = [];
						collectParamRefs(value, refs);
						if (refs.length > 0) {
							// By the child's parameter type, as at the build: an enum by its name, a bool, a tile,
							// flags and an array as what they are
							final resolveFn = forwardResolveFn(value, childDefs.get(childParam)?.type, node);
							final scope = refScope;
							final scopedFn:Void->Dynamic = scope == null ? resolveFn : () -> inScope(scope, resolveFn);
							forwardingCtx.trackDynamicRef(result.incrementalContext, childParam, scopedFn, refs, result.object);
						}
					}
				}

				// Track dynamic name for full rebuild when template param changes
				if (isDynamicName && incrementalMode && incrementalContext != null && container != null) {
					final paramName = switch progRefRV {
						case RVReference(r): r;
						default: "";
					};
					// A @final names the template through the params it uses: a change of any swaps it.
					// One declared in a nested block is gone from the context by then: keep the scope
					final isFinal = indexedParams.get(paramName)?.match(ExpressionAlias(_)) == true;
					incrementalContext.trackDynamicName({
						paramName: paramName,
						templateRefs: expandFinalAliases([paramName]),
						container: container,
						currentName: reference,
						stableKey: dynRefKey,
						node: node,
						parameters: parameters,
						externalReference: externalReference,
						internalResults: internalResults,
						scope: refScope == null && isFinal ? indexedParams.copy() : refScope,
					});
				}

				final outputObject = container != null ? container : object;

				if (outputObject.numChildren == 1) {
					final inner = outputObject.getChildAt(0);
					if (inner.x != 0 || inner.y != 0) {
						selectedBuildMode = ObjectMode(inner);
					}
				}

				HeapsObject(outputObject);

			case POINT:
				HeapsObject(new h2d.Object());
			case EXTENSION(pointName, args, line):
				HeapsObject(buildExtension(node, pointName, args, line));
			case SWITCH(paramName, arms):
				final container = new h2d.Object();
				final matchedArm = resolveMatchedSwitchArm(paramName, arms);

				// Build active arm with incremental=false (children are a rebuild unit)
				final savedIncMode = incrementalMode;
				final savedIncCtx = incrementalContext;
				if (incrementalMode) incrementalMode = false;

				// Arm children build as a whole (no incremental tracking): their own @()/@else/@default
				// chains resolve here, as in any other full build. A result that changes later keeps the
				// arm's shaders, to set in place a change only they see (armInPlaceOf)
				final savedShaderSink = armShaderSink;
				final recordedShaders:Null<ArmRecorded> = savedIncMode ? {shaders: [], exts: []} : null;
				armShaderSink = recordedShaders;
				if (matchedArm != null) {
					try {
						for (child in resolveConditionalChildren(matchedArm.children))
							build(child, ObjectMode(container), gridCoordinateSystem, hexCoordinateSystem, internalResults, builderParams);
					} catch (e:Dynamic) {
						armShaderSink = savedShaderSink;
						throw e;
					}
				}
				armShaderSink = savedShaderSink;

				if (savedIncMode) {
					var armInPlace = matchedArm != null && recordedShaders != null ? armInPlaceOf(matchedArm, recordedShaders) : null;
					incrementalMode = savedIncMode;
					// Collect param refs PER ARM. The union (switchParamRefs) registers the tracked
					// expression so any in-arm ref change still gives the update fn a chance to run.
					// The gate inside only rebuilds the active arm when the changed param is the switch
					// key OR is referenced by the CURRENTLY-active arm's own refs — changing a param
					// referenced only in an inactive sibling arm no longer tears down + rebuilds the
					// active arm (which would restart its stateanim playheads / re-seed its particles).
					final armRefs:Array<Array<String>> = [];
					final switchParamRefs:Array<String> = [paramName];
					for (arm in arms) {
						final refs:Array<String> = [];
						collectSubtreeParamRefs(arm.children, refs);
						// A @final in an arm is followed to the params it uses (the gate below reads these)
						final armOwnRefs = expandFinalAliases(refs);
						armRefs.push(armOwnRefs);
						for (r in armOwnRefs)
							if (switchParamRefs.indexOf(r) < 0) switchParamRefs.push(r);
						// A pattern's own params (`<= $max:`) pick the arm as much as the key does: a
						// change re-selects (the gate rebuilds only when the matched arm flips)
						if (arm.pattern != null) {
							final patternRefs:Array<String> = [];
							collectConditionalValueParamRefs(arm.pattern, patternRefs);
							for (r in patternRefs)
								if (switchParamRefs.indexOf(r) < 0) switchParamRefs.push(r);
						}
					}
					final capturedArms = arms;
					final capturedParamName = paramName;
					final capturedContainer = container;
					final capturedBP = builderParams;
					final capturedIR = internalResults;
					final capturedCtx = savedIncCtx;
					final capturedArmRefs = armRefs;
					// Index of the arm currently built into the container (-1 = none / default-null).
					var currentArmIdx = matchedArm == null ? -1 : capturedArms.indexOf(matchedArm);
					savedIncCtx.trackExpression(() -> {
						final newArm = resolveMatchedSwitchArm(capturedParamName, capturedArms);
						final newArmIdx = newArm == null ? -1 : capturedArms.indexOf(newArm);
						// Gate: when the matched arm is unchanged, only rebuild if a changed param is the
						// switch key OR is referenced by THIS arm's own refs. If neither, the change targets
						// an inactive arm only — skip the needless teardown so the active arm's stateanim
						// playheads / particles are preserved.
						// A change only the arm's shaders see sets them in place instead (its stateanims and
						// particles keep running, a value driven every frame makes nothing again).
						if (newArmIdx == currentArmIdx && !capturedCtx.isParamDirty(capturedParamName)) {
							if (newArmIdx < 0) return;
							final dirtyRefs = [for (r in capturedArmRefs[newArmIdx]) if (capturedCtx.isParamDirty(r)) r];
							if (dirtyRefs.length == 0) return;
							final inPlace = armInPlace;
							if (inPlace != null && armSetsAllInPlace(inPlace, dirtyRefs)) {
								setArmShadersInPlace(inPlace, r -> dirtyRefs.indexOf(r) >= 0);
								return;
							}
						}
						currentArmIdx = newArmIdx;
						// Drop registrations + per-element bookkeeping from the previous arm before tearing
						// down its scene graph, then build the new arm into the parent internalResults so
						// its registrations are visible via the parent BuilderResult.
						capturedCtx.cleanupDestroyedSubtree(capturedIR, capturedContainer, true);
						capturedContainer.removeChildren();
						armInPlace = null;
						if (newArm != null) {
							// Mirror initial arm build: disable incremental tracking so arm children
							// don't register tracked expressions / dynamicRef bindings on the parent ctx.
							final savedMode = incrementalMode;
							final savedCtx = incrementalContext;
							final savedSink = armShaderSink;
							final recorded:ArmRecorded = {shaders: [], exts: []};
							final savedHost = hostContext;
							incrementalMode = false;
							incrementalContext = null;
							hostContext = capturedCtx; // what a dynamicRef or slot in the arm links to
							armShaderSink = recorded;
							final gcs = MultiAnimParser.getGridCoordinateSystem(node);
							final hcs = MultiAnimParser.getHexCoordinateSystem(node);
							try {
								for (child in resolveConditionalChildren(newArm.children))
									build(child, ObjectMode(capturedContainer), gcs, hcs, capturedIR, capturedBP);
							} catch (e:Dynamic) {
								armShaderSink = savedSink;
								hostContext = savedHost;
								throw e;
							}
							incrementalMode = savedMode;
							incrementalContext = savedCtx;
							hostContext = savedHost;
							armShaderSink = savedSink;
							armInPlace = armInPlaceOf(newArm, recorded);
						}
					}, switchParamRefs, container, true);
				}

				skipChildren = true;
				HeapsObject(container);
			case STATEANIM(filename, initialState, selectorReferences, seek):
				var selector = [for (k => v in selectorReferences) k => resolveAsString(v)];
				final file = resolveAsString(filename);
				var animSM = resourceLoader.createAnimSM(file, selector);
				animSM.play(resolveAsString(initialState));
				// `frame:` / `progress:`: held where the value says, off its own clock (codegen: generateStateAnimCreate)
				if (seek != null) {
					animSM.externallyDriven = true;
					seekStateAnim(animSM, seek);
				}
				final hidden:Null<HiddenLayers> = node.hiddenLayers;
				if (hidden != null) {
					final error = hideAnimLayers(animSM, hidden, true, 'stateanim("$file") on line ' + hidden.line, true);
					if (error != null)
						throw builderErrorAt(node, error, "hide_layer");
				}
				noteNamedStateAnim(node);

				StateAnim(animSM);
			case STATEANIM_CONSTRUCT(initialState, construct, externallyDriven):
				var animSM = new AnimationSM([]);
				for (key => value in construct) {
					switch value {
						case IndexedSheet(sheet, animName, fps, loop, center):
							final loadedSheet = getOrLoadSheet(sheet);
							final anim = loadedSheet.getAnim(resolveAsString(animName));
							// `center`: the middle of each untrimmed frame at the origin (codegen:
							// ProgrammableBuilder.buildStateAnimConstruct); a trimmed frame keeps its place
							final frameDuration = 1.0 / resolveAsNumber(fps);
							var animStates = [
								for (a in anim)
									Frame((center ? a.placedAbout(a.width >> 1, a.height >> 1) : a.placedAbout(0, 0)).cloneWithDuration(frameDuration))
							];
							var loopCount = loop ? -1 : 0; // -1 = forever, 0 = no loop

							animSM.addAnimationState(key, animStates, loopCount, new Map());
					}
				}
				final initialStateResolved = resolveAsString(initialState);
				if (animSM.animationStates.exists(initialStateResolved) == false)
					throw builderErrorAt(node, 'initialState $initialStateResolved does not exist in constructed stateanim');

				animSM.play(initialStateResolved);
				if (externallyDriven) animSM.externallyDriven = true;
				noteNamedStateAnim(node);

				StateAnim(animSM);
			case REPEAT(varName, repeatType):
				var dx = 0;
				var dy = 0;
				var repeatCount = 0;
				var iterator = null;
				var arrayIterator:Array<String> = [];
				var rangeStart = 0;
				var rangeStep = 1;
				var tileSourceIterator:Array<TileSource> = [];
				var tilenameIterator:Array<String> = [];

				switch repeatType {
					case StepIterator(dirX, dirY, repeats):
						repeatCount = resolveAsInteger(repeats);
						dx = dirX == null ? 0 : resolveAsInteger(dirX);
						dy = dirY == null ? 0 : resolveAsInteger(dirY);
					case LayoutIterator(layoutName):
						final l = getLayouts();
						repeatCount = l.getLayoutSequenceLengthByLayoutName(layoutName);
						iterator = l.getIterator(layoutName);
					case ArrayIterator(variableName, arrayName):
						arrayIterator = resolveAsArray(RVArrayReference(arrayName));
						repeatCount = arrayIterator.length;
					case RangeIterator(start, end, step):
						rangeStart = resolveAsInteger(start);
						final rangeEnd = resolveAsInteger(end);
						rangeStep = resolveAsInteger(step);
						repeatCount = rangeIterationCount(rangeStart, rangeEnd, rangeStep, node);
					case StateAnimIterator(bitmapVarName, animFilename, animationName, selectorRefs):
						final selector = [for (k => v in selectorRefs) k => resolveAsString(v)];
						final animName = resolveAsString(animationName);
						tileSourceIterator = collectStateAnimFrames(animFilename, animName, selector);
						repeatCount = tileSourceIterator.length;
					case TilesIterator(bitmapVarName, tilenameVarName, sheetName, tileFilter):
						final sheet = getOrLoadSheet(sheetName);
						if (tileFilter != null) {
							final frames = sheet.getAnim(tileFilter);
							if (frames == null) {
								throw builderErrorAt(node, 'Tile "$tileFilter" not found in sheet "$sheetName". The tile filter must be an exact tile name (key) in the atlas.');
							}
							for (frame in frames) {
								if (frame != null && frame.tile != null) {
									tileSourceIterator.push(TSTile(frame.tile));
								}
							}
						} else {
							for (tileName => entries in sheet.getContents()) {
								for (entry in entries) {
									if (entry != null) {
										tileSourceIterator.push(TSTile(entry.t));
										tilenameIterator.push(tileName);
									}
								}
							}
						}
						repeatCount = tileSourceIterator.length;
				}

				// Collect param refs for incremental tracking of param-dependent repeat counts
				final countRefs:Array<String> = [];
				switch repeatType {
					case StepIterator(dirX, dirY, repeats):
						collectParamRefs(repeats, countRefs);
						if (dirX != null) collectParamRefs(dirX, countRefs);
						if (dirY != null) collectParamRefs(dirY, countRefs);
					case RangeIterator(start, end, step):
						collectParamRefs(start, countRefs);
						collectParamRefs(end, countRefs);
						collectParamRefs(step, countRefs);
					case ArrayIterator(_, arrayName):
						// an array parameter: its items are the count
						countRefs.push(arrayName);
					default:
				}
				final repeatParamRefs:Array<String> = [];
				final repeatCtx = incrementalContext;
				if (incrementalMode && repeatCtx != null) {
					// Only the context's own params can change while the repeat exists: a loop
					// variable (this one, an enclosing or an inner repeat's), a parameterized slot's
					// param, a constant @final are fixed. A @final is followed to the params it uses.
					inline function addOwnParams(refs:Array<String>):Int {
						var added = 0;
						for (r in expandFinalAliases(refs))
							if (repeatCtx.hasParameter(r) && repeatParamRefs.indexOf(r) < 0) {
								repeatParamRefs.push(r);
								added++;
							}
						return added;
					}
					final countParamCount = addOwnParams(countRefs);
					// Param refs in conditions inside children (e.g. @($i < $level) references $level)
					// trigger a rebuild even when the count is constant.
					final condRefs:Array<String> = [];
					collectChildConditionalParamRefs(node.children, condRefs);
					final condParamCount = addOwnParams(condRefs);
					// A repeat rebuilt whole (a param count, or a constant one for such a conditional):
					// every param its body uses triggers the rebuild too, so the body follows them as an
					// incremental one would (a health bar's fill, a colour), as codegen does
					if (countParamCount > 0 || condParamCount > 0) {
						final bodyRefs:Array<String> = [];
						collectSubtreeParamRefs(node.children, bodyRefs);
						addOwnParams(bodyRefs);
					}
				}
				final hasIncrementalRepeat = incrementalMode && incrementalContext != null && repeatParamRefs.length > 0;

				// Only create a wrapper when children need relative positioning (non-zero step offsets or layout iterator).
				// Otherwise build directly into parent — this lets h2d.Flow see individual children.
				// Also force wrapper for param-dependent repeats in incremental mode (need container for removeChildren),
				// and for a repeat tracked as a conditional: its entry hides and shows one object (the same
				// wrapper an initially hidden repeat gets from the deferred path).
				final trackedAsConditional = incrementalMode && !suppressConditionalTracking && node.conditionals != NoConditional
					&& incrementalContext != null && current != null && !materializing;
				// In a flow, such a repeat is spliced in instead (no wrapper): its items are laid out by
				// the flow, between a marker that hides, shows and rebuilds them and its end. The
				// marker of a deferred one is in the flow already (its first show builds it).
				final reusedSplice = materializing ? materializingSplice : null;
				if (reusedSplice != null) materializingSplice = null;
				final spliceFlow = incrementalMode && incrementalContext != null ? spliceFlowFor(node, current) : null;
				final splice:Null<FlowSpliceMarker> = if (spliceFlow == null) null
					else if (reusedSplice != null) reusedSplice
					else if (hasIncrementalRepeat || trackedAsConditional) new FlowSpliceMarker()
					else null;
				final needsWrapper = splice == null && (dx != 0 || dy != 0 || iterator != null || hasIncrementalRepeat || trackedAsConditional);
				var object = needsWrapper ? new h2d.Object() : null;
				final buildTarget = needsWrapper ? object : current;
				final ownPos = needsWrapper ? null : calculatePosition(node.pos, MultiAnimParser.getGridCoordinateSystem(node), MultiAnimParser.getHexCoordinateSystem(node));
				// With no container, the items take what one would have been moved by: the repeat's own
				// position and the offset of the enclosing repeat's iteration it is in (build returns
				// null, so that repeat moves nothing of it)
				final itemOffsetX = needsWrapper ? 0.0 : ownPos.x + iterationOffsetX;
				final itemOffsetY = needsWrapper ? 0.0 : ownPos.y + iterationOffsetY;

				if (indexedParams.exists(varName))
					throw builderErrorAt(node, 'cannot use repeatable index param "$varName" as it is already defined');

				// Laid out item by item, the items take the repeat's own @flow.* (an item's own wins)
				final itemFlowProps = !needsWrapper && Std.isOfType(buildTarget, h2d.Flow) ? resolveFlowItemProps(node) : null;
				var spliceSentinel:Null<h2d.Object> = null;
				final outerAnchor = spliceAnchor;
				if (splice != null) {
					splice.itemProps = itemFlowProps;
					if (splice != reusedSplice) {
						if (trackedAsConditional) {
							spliceSentinel = new h2d.Object();
							spliceSentinel.visible = false;
							addChild(spliceSentinel);
						}
						addChild(splice);
						splice.name = node.uniqueNodeName;
					}
					spliceAnchor = splice;
				}

				// Disable incremental tracking for children of param-dependent repeats
				// (they will be fully rebuilt when the tracked params change)
				final savedIncrementalMode = incrementalMode;
				final savedIncrementalCtx = incrementalContext;
				if (hasIncrementalRepeat) {
					// trackIncrementalExpressions is what normally calls markParamUntracked for
					// INTERACTIVE id/metadata + STATEANIM selectors; with incrementalMode=false it
					// won't fire. Mark untracked params up-front so setParameter on a param that
					// flows into (say) an interactive id inside a param-dep repeat throws
					// "untracked_param" instead of silently no-oping. Refs already wired to trigger
					// rebuild (iterator-spec count/range bounds, child conditionals collected into
					// repeatParamRefs above) MUST be excluded — they are not stale.
					for (childNode in node.children)
						markUntrackedParamsInSubtree(childNode, savedIncrementalCtx, varName, repeatParamRefs);
					markUntrackedBodyParams(node.children, savedIncrementalCtx, repeatParamRefs);
					incrementalMode = false;
				}

				// Constant-count repeatable in incremental mode (no settable-param dependency, so
				// the full-rebuild path above did not fire): any conditional in the body references
				// only the loop var, which is bound now but gone afterwards. Resolve those at build
				// time and skip incremental conditional tracking — otherwise the per-iteration entries
				// collapse onto the shared template uniqueNodeName and applyConditionalChains hides the
				// survivor. Expression tracking (trackIncrementalExpressions) stays active.
				final savedSuppressConditionalTracking = suppressConditionalTracking;
				if (incrementalMode && incrementalContext != null)
					suppressConditionalTracking = true;

				for (count in 0...repeatCount) {
					final resolvedIndex = switch repeatType {
						case RangeIterator(_, _, _): rangeStart + count * rangeStep;
						case _: count;
					};
					final gridCoordinateSystem = MultiAnimParser.getGridCoordinateSystem(node);
					final hexCoordinateSystem = MultiAnimParser.getHexCoordinateSystem(node);
					indexedParams.set(varName, Value(resolvedIndex));
					switch repeatType {
						case ArrayIterator(valueVariableName, arrayName):
							indexedParams.set(valueVariableName, StringValue(arrayIterator[count]));
						case StateAnimIterator(bitmapVarName, _, _, _):
							indexedParams.set(bitmapVarName, TileSourceValue(tileSourceIterator[count]));
						case TilesIterator(bitmapVarName, tilenameVarName, _, _):
							indexedParams.set(bitmapVarName, TileSourceValue(tileSourceIterator[count]));
							if (tilenameVarName != null && count < tilenameIterator.length)
								indexedParams.set(tilenameVarName, StringValue(tilenameIterator[count]));
						default:
					}
					final resolvedChildren = resolveConditionalChildren(node.children);
					// Resolve layout point once per iteration (not per child)
					var layoutPt:Null<FPoint> = switch repeatType {
						case LayoutIterator(_): iterator.next();
						default: null;
					};
					for (childNode in resolvedChildren) {
						if (needsWrapper) {
							switch repeatType {
								case StepIterator(_, _, _):
									pendingIterationOffsetX = dx * count;
									pendingIterationOffsetY = dy * count;
								case LayoutIterator(_):
									pendingIterationOffsetX = layoutPt.x;
									pendingIterationOffsetY = layoutPt.y;
								default:
							}
						} else {
							pendingIterationOffsetX = itemOffsetX;
							pendingIterationOffsetY = itemOffsetY;
						}
						var obj = build(childNode, ObjectMode(buildTarget), gridCoordinateSystem, hexCoordinateSystem, internalResults, builderParams);
						if (obj == null)
							continue;
						if (itemFlowProps != null && childNode.flowProperties == null)
							itemFlowProps.apply(cast buildTarget, obj);
						if (needsWrapper) {
							switch repeatType {
								case StepIterator(_, _, _):
									addPosition(obj, dx * count, dy * count);
								case LayoutIterator(_):
									addPosition(obj, layoutPt.x, layoutPt.y);
								default:
							}
						} else if (itemOffsetX != 0 || itemOffsetY != 0) {
							addPosition(obj, itemOffsetX, itemOffsetY);
						}
					}
					cleanupFinalVars(resolvedChildren, indexedParams);
				}
				suppressConditionalTracking = savedSuppressConditionalTracking;

				if (splice != null) {
					// The end after the last item; an enclosing splice's build goes on after it
					if (splice != reusedSplice)
						spliceFlow.addChildAt(splice.end, spliceFlow.getChildIndex(spliceAnchor) + 1);
					spliceAnchor = outerAnchor != null && outerAnchor.parent == spliceFlow ? splice.end : outerAnchor;
					if (spliceSentinel != null) {
						savedIncrementalCtx.trackConditional(splice, node, spliceSentinel, spliceFlow, -1);
						// Built while hidden (a repeat with @flow.* is never deferred): out of the flow
						if (!nodeVisible) {
							splice.hold();
							spliceFlow.removeChild(splice);
						}
					}
				}

				indexedParams.remove(varName);
				switch repeatType {
					case ArrayIterator(valueVariableName, _):
						indexedParams.remove(valueVariableName);
					case StateAnimIterator(bitmapVarName, _, _, _):
						indexedParams.remove(bitmapVarName);
					case TilesIterator(bitmapVarName, tilenameVarName, _, _):
						indexedParams.remove(bitmapVarName);
						if (tilenameVarName != null) indexedParams.remove(tilenameVarName);
					case _:
				}

				// Restore incremental mode and register structural rebuild
				if (hasIncrementalRepeat) {
					incrementalMode = savedIncrementalMode;
					final capturedNode = node;
					final capturedSplice = splice;
					final capturedOwnPos = ownPos;
					final capturedItemFlowProps = itemFlowProps;
					final capturedObject:h2d.Object = splice != null ? splice : object;
					final capturedVarName = varName;
					final capturedRepeatType = repeatType;
					final capturedBP = builderParams;
					final capturedIR = internalResults;
					final capturedCtx = savedIncrementalCtx;
					savedIncrementalCtx.trackExpression(() -> {
						var newDx = 0;
						var newDy = 0;
						var newCount = 0;
						var newRangeStart = 0;
						var newRangeStep = 1;
						var newArrayIterator:Array<String> = [];
						var newTileSourceIterator:Array<TileSource> = [];
						var newTilenameIterator:Array<String> = [];
						var newLayoutIterator:Null<Iterator<FPoint>> = null;
						switch capturedRepeatType {
							case StepIterator(dirX, dirY, repeats):
								newCount = resolveAsInteger(repeats);
								newDx = dirX == null ? 0 : resolveAsInteger(dirX);
								newDy = dirY == null ? 0 : resolveAsInteger(dirY);
							case RangeIterator(start, end, step):
								newRangeStart = resolveAsInteger(start);
								final rangeEnd = resolveAsInteger(end);
								newRangeStep = resolveAsInteger(step);
								newCount = rangeIterationCount(newRangeStart, rangeEnd, newRangeStep, capturedNode);
							case LayoutIterator(layoutName):
								final l = getLayouts();
								newCount = l.getLayoutSequenceLengthByLayoutName(layoutName);
								newLayoutIterator = l.getIterator(layoutName);
							case ArrayIterator(_, arrayName):
								newArrayIterator = resolveAsArray(RVArrayReference(arrayName));
								newCount = newArrayIterator.length;
							case StateAnimIterator(_, animFilename, animationName, selectorRefs):
								final selector = [for (k => v in selectorRefs) k => resolveAsString(v)];
								final animName = resolveAsString(animationName);
								newTileSourceIterator = collectStateAnimFrames(animFilename, animName, selector);
								newCount = newTileSourceIterator.length;
							case TilesIterator(_, _, sheetName, tileFilter):
								final sheet = getOrLoadSheet(sheetName);
								if (tileFilter != null) {
									final frames = sheet.getAnim(tileFilter);
									if (frames == null) {
										throw builderErrorAt(capturedNode, 'Tile "$tileFilter" not found in sheet "$sheetName". The tile filter must be an exact tile name (key) in the atlas.');
									}
									for (frame in frames) {
										if (frame != null && frame.tile != null) {
											newTileSourceIterator.push(TSTile(frame.tile));
										}
									}
								} else {
									for (tileName => entries in sheet.getContents()) {
										for (entry in entries) {
											if (entry != null) {
												newTileSourceIterator.push(TSTile(entry.t));
												newTilenameIterator.push(tileName);
											}
										}
									}
								}
								newCount = newTileSourceIterator.length;
						}
						// Drop registrations + per-element bookkeeping from the previous iterations before
						// tearing down their scene graph, then build the new iterations into the parent
						// internalResults so their registrations are visible via the parent BuilderResult.
						// A spliced repeat's items are the flow's children up to its end; the new ones go
						// between the two again
						final rebuildTarget:h2d.Object = if (capturedSplice != null) {
							for (item in capturedSplice.removeItems())
								capturedCtx.discardSubtree(capturedIR, item);
							capturedSplice.parent;
						} else {
							capturedCtx.cleanupDestroyedSubtree(capturedIR, capturedObject, true);
							capturedObject.removeChildren();
							capturedObject;
						}
						final savedAnchor = spliceAnchor;
						spliceAnchor = capturedSplice;
						// Mirror initial repeat build: disable incremental tracking so iteration children
						// don't register tracked expressions / dynamicRef bindings on the parent ctx.
						final savedMode = incrementalMode;
						final savedCtx = incrementalContext;
						incrementalMode = false;
						incrementalContext = null;
						final savedHost = hostContext;
						hostContext = capturedCtx; // what a dynamicRef or slot in an iteration links to
						final gcs = MultiAnimParser.getGridCoordinateSystem(capturedNode);
						final hcs = MultiAnimParser.getHexCoordinateSystem(capturedNode);
						try for (count in 0...newCount) {
							final resolvedIndex = switch capturedRepeatType {
								case RangeIterator(_, _, _): newRangeStart + count * newRangeStep;
								case _: count;
							};
							indexedParams.set(capturedVarName, Value(resolvedIndex));
							switch capturedRepeatType {
								case ArrayIterator(valueVariableName, _):
									indexedParams.set(valueVariableName, StringValue(newArrayIterator[count]));
								case StateAnimIterator(bitmapVarName, _, _, _):
									indexedParams.set(bitmapVarName, TileSourceValue(newTileSourceIterator[count]));
								case TilesIterator(bitmapVarName, tilenameVarName, _, _):
									indexedParams.set(bitmapVarName, TileSourceValue(newTileSourceIterator[count]));
									if (tilenameVarName != null && count < newTilenameIterator.length)
										indexedParams.set(tilenameVarName, StringValue(newTilenameIterator[count]));
								default:
							}
							final resolvedChildren = resolveConditionalChildren(capturedNode.children);
							final layoutPt:Null<FPoint> = switch capturedRepeatType {
								case LayoutIterator(_): newLayoutIterator.next();
								default: null;
							};
							for (childNode in resolvedChildren) {
								// As the first build: a repeat inside with no container of its own moves
								// its items by this iteration's offset itself (build returns null for it)
								if (capturedSplice != null) {
									pendingIterationOffsetX = capturedOwnPos.x;
									pendingIterationOffsetY = capturedOwnPos.y;
								} else switch capturedRepeatType {
									case StepIterator(_, _, _):
										pendingIterationOffsetX = newDx * count;
										pendingIterationOffsetY = newDy * count;
									case LayoutIterator(_):
										pendingIterationOffsetX = layoutPt.x;
										pendingIterationOffsetY = layoutPt.y;
									default:
								}
								var obj = build(childNode, ObjectMode(rebuildTarget), gcs, hcs, capturedIR, capturedBP);
								if (obj == null)
									continue;
								if (capturedSplice != null) {
									if (capturedOwnPos != null && (capturedOwnPos.x != 0 || capturedOwnPos.y != 0))
										addPosition(obj, capturedOwnPos.x, capturedOwnPos.y);
									if (capturedItemFlowProps != null && childNode.flowProperties == null)
										capturedItemFlowProps.apply(cast rebuildTarget, obj);
									continue;
								}
								switch capturedRepeatType {
									case StepIterator(_, _, _):
										if (newDx != 0 || newDy != 0)
											addPosition(obj, newDx * count, newDy * count);
									case LayoutIterator(_):
										addPosition(obj, layoutPt.x, layoutPt.y);
									default:
								}
							}
							cleanupFinalVars(resolvedChildren, indexedParams);
						} catch (e:Dynamic) {
							spliceAnchor = savedAnchor;
							incrementalMode = savedMode;
							incrementalContext = savedCtx;
							hostContext = savedHost;
							throw e;
						}
						spliceAnchor = savedAnchor;
						indexedParams.remove(capturedVarName);
						switch capturedRepeatType {
							case ArrayIterator(valueVariableName, _):
								indexedParams.remove(valueVariableName);
							case StateAnimIterator(bitmapVarName, _, _, _):
								indexedParams.remove(bitmapVarName);
							case TilesIterator(bitmapVarName, tilenameVarName, _, _):
								indexedParams.remove(bitmapVarName);
								if (tilenameVarName != null) indexedParams.remove(tilenameVarName);
							case _:
						}
						incrementalMode = savedMode;
						incrementalContext = savedCtx;
						hostContext = savedHost;
					}, repeatParamRefs, capturedObject, true);
				}

				skipChildren = true;
				if (needsWrapper) {
					HeapsObject(object);
				} else {
					return null;
				}

			case REPEAT2D(varNameX, varNameY, repeatTypeX, repeatTypeY):
				var object = new h2d.Object();
				var layouts:Null<MultiAnimLayouts> = null;
				function getLayoutsIfNeeded() {
					if (layouts == null) layouts = getLayouts();
					return layouts;
				}

				// Resolve one axis of the 2D repeat. Also called by the incremental rebuild
				// closure so param-dependent counts, offsets and range bounds re-resolve.
				function resolveAxis(repeatType:RepeatType):Repeat2DAxis {
					var count = 0;
					var dx = 0;
					var dy = 0;
					var layoutName:Null<String> = null;
					var arrayIterator:Array<String> = [];
					var valueVariableName:Null<String> = null;
					var rangeStart = 0;
					var rangeStep = 1;
					var isRange = false;
					switch repeatType {
						case StepIterator(dirX, dirY, repeats):
							count = resolveAsInteger(repeats);
							dx = dirX == null ? 0 : resolveAsInteger(dirX);
							dy = dirY == null ? 0 : resolveAsInteger(dirY);
						case LayoutIterator(name):
							count = getLayoutsIfNeeded().getLayoutSequenceLengthByLayoutName(name);
							layoutName = name;
						case ArrayIterator(variableName, arrayName):
							arrayIterator = resolveAsArray(RVArrayReference(arrayName));
							count = arrayIterator.length;
							valueVariableName = variableName;
						case RangeIterator(start, end, step):
							rangeStart = resolveAsInteger(start);
							final rangeEnd = resolveAsInteger(end);
							rangeStep = resolveAsInteger(step);
							count = rangeIterationCount(rangeStart, rangeEnd, rangeStep, node);
							isRange = true;
						case StateAnimIterator(_, _, _, _):
							throw builderErrorAt(node, 'StateAnimIterator not supported in REPEAT2D');
						case TilesIterator(_, _, _, _):
							throw builderErrorAt(node, 'TilesIterator not supported in REPEAT2D');
					}
					return {
						count: count, dx: dx, dy: dy, layoutName: layoutName, arrayIterator: arrayIterator,
						valueVariableName: valueVariableName, rangeStart: rangeStart, rangeStep: rangeStep, isRange: isRange
					};
				}

				// Run the full 2D iteration into `target`. Shared between the initial build
				// and the incremental rebuild closure.
				function buildIterations(xAxis:Repeat2DAxis, yAxis:Repeat2DAxis, target:h2d.Object, ir:InternalBuilderResults, bp:BuilderParameters) {
					final gridCoordinateSystem = MultiAnimParser.getGridCoordinateSystem(node);
					final hexCoordinateSystem = MultiAnimParser.getHexCoordinateSystem(node);
					final yLayoutName = yAxis.layoutName;
					var yIterator = yLayoutName == null ? null : getLayoutsIfNeeded().getIterator(yLayoutName);
					for (yCount in 0...yAxis.count) {
						final resolvedY = yAxis.isRange ? yAxis.rangeStart + yCount * yAxis.rangeStep : yCount;
						var yOffsetX = 0.0;
						var yOffsetY = 0.0;
						if (yIterator != null) {
							final pt = yIterator.next();
							yOffsetX = pt.x;
							yOffsetY = pt.y;
						} else {
							yOffsetX = yAxis.dx * yCount;
							yOffsetY = yAxis.dy * yCount;
						}
						final xLayoutName = xAxis.layoutName;
						var xIterator = xLayoutName == null ? null : getLayoutsIfNeeded().getIterator(xLayoutName);
						for (xCount in 0...xAxis.count) {
							final resolvedX = xAxis.isRange ? xAxis.rangeStart + xCount * xAxis.rangeStep : xCount;
							var xOffsetX = 0.0;
							var xOffsetY = 0.0;
							if (xIterator != null) {
								final pt = xIterator.next();
								xOffsetX = pt.x;
								xOffsetY = pt.y;
							} else {
								xOffsetX = xAxis.dx * xCount;
								xOffsetY = xAxis.dy * xCount;
							}
							// Set indexed params before resolving conditional children
							indexedParams.set(varNameX, Value(resolvedX));
							indexedParams.set(varNameY, Value(resolvedY));
							final xValueVariableName = xAxis.valueVariableName;
							final yValueVariableName = yAxis.valueVariableName;
							if (xValueVariableName != null) indexedParams.set(xValueVariableName, StringValue(xAxis.arrayIterator[xCount]));
							if (yValueVariableName != null) indexedParams.set(yValueVariableName, StringValue(yAxis.arrayIterator[yCount]));
							final resolvedChildren = resolveConditionalChildren(node.children);
							for (childNode in resolvedChildren) {
								pendingIterationOffsetX = xOffsetX + yOffsetX;
								pendingIterationOffsetY = xOffsetY + yOffsetY;
								var obj = build(childNode, ObjectMode(target), gridCoordinateSystem, hexCoordinateSystem, ir, bp);
								if (obj == null)
									continue;
								addPosition(obj, xOffsetX + yOffsetX, xOffsetY + yOffsetY);
							}
							cleanupFinalVars(resolvedChildren, indexedParams);
						}
					}
					// Loop-scoped array value variables must not survive the loop (index vars are
					// removed by the callers, which don't see the axis structs)
					if (xAxis.valueVariableName != null) indexedParams.remove(xAxis.valueVariableName);
					if (yAxis.valueVariableName != null) indexedParams.remove(yAxis.valueVariableName);
				}

				final xAxis = resolveAxis(repeatTypeX);
				final yAxis = resolveAxis(repeatTypeY);

				if (indexedParams.exists(varNameX) || indexedParams.exists(varNameY))
					throw builderErrorAt(node, 'cannot use repeatable2d index param "$varNameX" or "$varNameY" as it is already defined');

				// Collect param refs for incremental tracking of param-dependent repeat
				// counts/offsets/bounds on either axis (mirrors REPEAT).
				final repeatParamRefs:Array<String> = [];
				function collectIteratorRefs(repeatType:RepeatType) {
					switch repeatType {
						case StepIterator(dirX, dirY, repeats):
							collectParamRefs(repeats, repeatParamRefs);
							if (dirX != null) collectParamRefs(dirX, repeatParamRefs);
							if (dirY != null) collectParamRefs(dirY, repeatParamRefs);
						case RangeIterator(start, end, step):
							collectParamRefs(start, repeatParamRefs);
							collectParamRefs(end, repeatParamRefs);
							collectParamRefs(step, repeatParamRefs);
						case ArrayIterator(_, arrayName):
							// an array parameter: its items are the axis's count (as in REPEAT)
							if (repeatParamRefs.indexOf(arrayName) < 0) repeatParamRefs.push(arrayName);
						default:
					}
				}
				collectIteratorRefs(repeatTypeX);
				collectIteratorRefs(repeatTypeY);
				// Also collect param refs from conditions inside children (e.g. @($x < $level)
				// references $level) so changing them triggers a rebuild even with constant counts.
				final repeat2dCtx = incrementalContext;
				if (incrementalMode && repeat2dCtx != null) {
					// The context's own params among the refs so far (a loop variable is none)
					inline function ownParamCount():Int {
						var n = 0;
						for (r in expandFinalAliases(repeatParamRefs))
							if (r != varNameX && r != varNameY && repeat2dCtx.hasParameter(r)) n++;
						return n;
					}
					final countParamCount = ownParamCount();
					collectChildConditionalParamRefs(node.children, repeatParamRefs);
					// Rebuilt whole (a param count, or constant counts for such a conditional): every
					// param the body uses triggers the rebuild too, as in REPEAT
					if (countParamCount > 0 || ownParamCount() > 0) {
						final bodyRefs:Array<String> = [];
						collectSubtreeParamRefs(node.children, bodyRefs);
						for (r in expandFinalAliases(bodyRefs))
							if (repeat2dCtx.hasParameter(r) && repeatParamRefs.indexOf(r) < 0) repeatParamRefs.push(r);
					}
					repeatParamRefs.remove(varNameX); // exclude loop variables — not settable parameters
					repeatParamRefs.remove(varNameY);
				}
				final hasIncrementalRepeat = incrementalMode && incrementalContext != null && repeatParamRefs.length > 0;

				// Disable incremental tracking for children of param-dependent repeats
				// (they will be fully rebuilt when the tracked params change). Untracked params
				// must be marked up-front for the same reason as in REPEAT.
				final savedIncrementalMode = incrementalMode;
				final savedIncrementalCtx = incrementalContext;
				if (hasIncrementalRepeat) {
					// markUntrackedParamsInSubtree takes a single excludeVar, so the second
					// loop variable rides along in the exclusion refs list.
					final excludeRefs = repeatParamRefs.concat([varNameY]);
					for (childNode in node.children)
						markUntrackedParamsInSubtree(childNode, savedIncrementalCtx, varNameX, excludeRefs);
					markUntrackedBodyParams(node.children, savedIncrementalCtx, repeatParamRefs);
					incrementalMode = false;
				}

				// Constant-count 2D repeatable in incremental mode: resolve loop-var conditionals
				// at build time and skip incremental conditional tracking (same rationale as REPEAT).
				final savedSuppressConditionalTracking = suppressConditionalTracking;
				if (incrementalMode && incrementalContext != null)
					suppressConditionalTracking = true;

				buildIterations(xAxis, yAxis, object, internalResults, builderParams);

				suppressConditionalTracking = savedSuppressConditionalTracking;
				indexedParams.remove(varNameX);
				indexedParams.remove(varNameY);

				// Restore incremental mode and register structural rebuild
				if (hasIncrementalRepeat) {
					incrementalMode = savedIncrementalMode;
					final capturedObject = object;
					final capturedTypeX = repeatTypeX;
					final capturedTypeY = repeatTypeY;
					final capturedVarNameX = varNameX;
					final capturedVarNameY = varNameY;
					final capturedBP = builderParams;
					final capturedIR = internalResults;
					final capturedCtx = savedIncrementalCtx;
					savedIncrementalCtx.trackExpression(() -> {
						final newXAxis = resolveAxis(capturedTypeX);
						final newYAxis = resolveAxis(capturedTypeY);
						// Drop registrations + per-element bookkeeping from the previous iterations
						// before tearing down their scene graph, then rebuild into the parent
						// internalResults (mirrors REPEAT).
						capturedCtx.cleanupDestroyedSubtree(capturedIR, capturedObject, true);
						capturedObject.removeChildren();
						final savedMode = incrementalMode;
						final savedCtx = incrementalContext;
						final savedHost = hostContext;
						incrementalMode = false;
						incrementalContext = null;
						hostContext = capturedCtx; // what a dynamicRef or slot in a cell links to
						try buildIterations(newXAxis, newYAxis, capturedObject, capturedIR, capturedBP) catch (e:Dynamic) {
							incrementalMode = savedMode;
							incrementalContext = savedCtx;
							hostContext = savedHost;
							throw e;
						}
						indexedParams.remove(capturedVarNameX);
						indexedParams.remove(capturedVarNameY);
						incrementalMode = savedMode;
						incrementalContext = savedCtx;
						hostContext = savedHost;
					}, repeatParamRefs, capturedObject, true);
				}

				skipChildren = true;
				HeapsObject(object);

			case APPLY:
				if (current == null)
					throw builderErrorAt(node, 'apply not allowed as root node');
				// Inside a constant-count repeatable (suppressConditionalTracking) the body uses no
				// settable param and its loop variable is gone after the build: applied once, as in a
				// full build, never tracked (tracked, every later pass re-evaluated it with the loop
				// variable unbound — BLD-13)
				if (incrementalMode && incrementalContext != null && !suppressConditionalTracking) {
					// Capture the parent's pre-apply baseline the first time an apply
					// entry is registered for it. Must happen before any inline apply
					// so later reconciles can reset to the true pre-apply state.
					// Unconditional applies also need tracking so param-dependent
					// expressions (e.g. `scale: $k`) re-apply on setParameter.
					incrementalContext.captureApplyBaseline(current);
					if (nodeVisible) {
						final pos = calculatePosition(node.pos, MultiAnimParser.getGridCoordinateSystem(node), MultiAnimParser.getHexCoordinateSystem(node));
						addPosition(current, pos.x, pos.y);
						applyExtendedFormProperties(current, node);
					}
					incrementalContext.trackConditionalApply(current, node, nodeVisible);
				} else {
					var pos = calculatePosition(node.pos, MultiAnimParser.getGridCoordinateSystem(node), MultiAnimParser.getHexCoordinateSystem(node));
					addPosition(current, pos.x, pos.y);
					applyExtendedFormProperties(current, node);
				}
				return null;

			case PROGRAMMABLE(_, _, _):
				throw builderErrorAt(node, 'invalid state, programmable should not be built');

			case PIXELS(shapes):
				final pixelsResult = drawPixels(shapes, gridCoordinateSystem, hexCoordinateSystem);
				// Scale the position offset so pixel content aligns correctly when scale > 1
				final pixelScale = node.scale != null ? resolveAsNumber(node.scale) : 1.0;
				final pixelScaleYRV = node.scaleY;
				final pixelScaleY = pixelScaleYRV != null ? resolveAsNumber(pixelScaleYRV) : pixelScale;
				pixelsResult.pixelLines.moveShapesTo(pixelsResult.minX * pixelScale, pixelsResult.minY * pixelScaleY);
				Pixels(pixelsResult.pixelLines);
			case INTERACTIVE(width, height, id, debug, metadata):
				var resolvedMeta:ResolvedSettings = null;
				if (metadata != null) {
					resolvedMeta = [];
					for (entry in metadata)
						resolvedMeta.set(resolveAsString(entry.key), resolveSettingValue(entry));
				}
				var obj = new MAObject(MAInteractive(resolveAsInteger(width), resolveAsInteger(height), resolveAsString(id), resolvedMeta), debug);
				internalResults.interactives.push(obj);
				HeapsObject(obj);

			case GRAPHICS(elements):
				var g = new KeepGraphics();
				drawGraphicsElements(g, elements, gridCoordinateSystem, hexCoordinateSystem);
				HeapsObject(g);

			case TILEGROUP:
				// tileGroup bakes children into a single drawable at build time.
				// buildTileGroup() does NOT register with IncrementalUpdateContext,
				// so conditionals whose predicate references a programmable parameter
				// would silently freeze on first build (and in incremental mode they'd
				// also double-bake because resolveConditionalChildren returns all
				// @else/@default arms alongside the matching @() arm). Reject such
				// configurations up front. Loop vars introduced by a repeatable
				// INSIDE the tileGroup iterate at build time and are allowed.
				for (child in node.children)
					validateTileGroupSubtree(child, []);
				final tg = new TileGroup();
				selectedBuildMode = TileGroupMode(tg);
				HeapsObject(tg);
			case FINAL_VAR(name, expr):
				evaluateAndStoreFinal(name, expr, node);
				return null;
		}
		final updatableName = node.updatableName;

		final object = builtObject.toh2dObject();

		// In incremental mode: insert sentinel before conditional elements for position tracking.
		// Invisible so layout containers (h2d.Flow) skip it — a visible zero-size child would
		// consume a spacing slot and diverge from the full (sentinel-free) build.
		var conditionalSentinel:Null<h2d.Object> = null;
		if (incrementalMode && !suppressConditionalTracking && node.conditionals != NoConditional && incrementalContext != null && current != null
				&& !materializing) {
			conditionalSentinel = new h2d.Object();
			conditionalSentinel.visible = false;
			addChild(conditionalSentinel);
		}

		addChild(object);
		object.name = node.uniqueNodeName;

		// Set flow properties for spacer and per-element flow annotations after addChild
		{
			final fp = node.flowProperties;
			final isSpacer = node.type.match(SPACER(_, _));

			if (isSpacer || fp != null) {
				final flowParent = Std.downcast(current, h2d.Flow);
				if (flowParent == null) {
					if (isSpacer)
						throw builderErrorAt(node, 'spacer used outside of flow');
					else
						throw builderErrorAt(node, 'per-element flow properties (@halign/@valign/@flowOffset/@absolute) used outside of flow');
				}
				final props = flowParent.getProperties(object);
				switch node.type {
					case SPACER(width, height):
						if (width != null) props.minWidth = resolveAsInteger(width);
						if (height != null) props.minHeight = resolveAsInteger(height);
					default:
				}
				if (fp != null) {
					if (fp.hAlign != null)
						props.horizontalAlign = MacroCompatConvert.toH2dFlowAlign(fp.hAlign);
					if (fp.vAlign != null)
						props.verticalAlign = MacroCompatConvert.toH2dFlowAlign(fp.vAlign);
					if (fp.offsetX != null)
						props.offsetX = resolveAsInteger(fp.offsetX);
					if (fp.offsetY != null)
						props.offsetY = resolveAsInteger(fp.offsetY);
					if (fp.isAbsolute)
						props.isAbsolute = true;
				}
			}
		}

		final n = updatableName.getNameString();
		if (n != null) {
			final names = internalResults.names;
			// For indexed names (#name[$i] or #name[$x,$y]), also store under name_N / name_X_Y key
			switch updatableName {
				case UNTIndexed(name, index):
					// A plain loop variable missing from this pass registers nothing, as it never did
					if (indexInPass(index)) {
						final idx = indexValueFor(index);
						final indexedKey = '$name $idx';
						// A 1-D indexed name must resolve to a unique index per build pass.
						// When its index recurs (e.g. #name[$j] inside nested repeatables,
						// or a duplicate-value array iterator), the key collides and the
						// lookup would silently return only the first entry. Reject loudly
						// instead — symmetric with codegen rejecting it at macro time.
						// (The same key from mutually exclusive arms is no recurrence: only one is shown.)
						final existingNamed = names.get(indexedKey);
						if (existingNamed != null && !allInExclusiveArms(existingNamed, node))
							throw builderError('indexed name "$name[$idx]" is built more than once with the same index — a 1-D indexed name whose index recurs (nested loops, or a duplicate-value iterator) collides. ' + indexCollisionHint(updatableName),
								"indexed_name_collision");
						if (existingNamed != null)
							existingNamed.push(toNamedResult(updatableName, builtObject, node));
						else
							names[indexedKey] = [toNamedResult(updatableName, builtObject, node)];
					}
				case UNTIndexed2D(name, indexX, indexY):
					if (indexInPass(indexX) && indexInPass(indexY)) {
						final idxX = indexValueFor(indexX);
						final idxY = indexValueFor(indexY);
						final indexedKey = '$name $idxX $idxY';
						final existingNamed = names.get(indexedKey);
						if (existingNamed != null && !allInExclusiveArms(existingNamed, node))
							throw builderError('indexed name "$name[$idxX,$idxY]" is built more than once with the same index pair — the indices collide. ' + indexCollisionHint(updatableName),
								"indexed_name_collision");
						if (existingNamed != null)
							existingNamed.push(toNamedResult(updatableName, builtObject, node));
						else
							names[indexedKey] = [toNamedResult(updatableName, builtObject, node)];
					}
				default:
			}
			if (names.exists(n))
				names[n].push(toNamedResult(updatableName, builtObject, node));
			else
				names[n] = [toNamedResult(updatableName, builtObject, node)];
		}

		// addPosition is used instead of setPosition as to not overwrite existing offsets (e.g. pixellines)

		var pos = calculatePosition(node.pos, MultiAnimParser.getGridCoordinateSystem(node), MultiAnimParser.getHexCoordinateSystem(node));
		addPosition(object, pos.x, pos.y);
		applyExtendedFormProperties(object, node);
		final smooth = effectiveSmooth(node);
		if (smooth != null)
			bh.base.Smooth.SmoothTools.apply(object, smooth);
		final shaderSink = armShaderSink;
		if (shaderSink != null && (node.filter != null || isShaderGround(node)))
			shaderSink.shaders.push({node: node, object: object, refs: null});

		// Track expressions for incremental updates
		if (incrementalMode && incrementalContext != null) {
			trackIncrementalExpressions(node, object, builtObject, iterationOffsetX, iterationOffsetY);
		}

		// In incremental mode: track conditional elements and remove non-visible ones from scene graph
		if (conditionalSentinel != null && incrementalContext != null && current != null) {
			final condParent = if (node.layer != -1 && layersParent != null) cast(layersParent, h2d.Object) else current;
			incrementalContext.trackConditional(object, node, conditionalSentinel, condParent, node.layer);
			if (!nodeVisible)
				condParent.removeChild(object);
		}

		if (selectedBuildMode == null)
			selectedBuildMode = ObjectMode(object);

		// For SLOT with parameters: set up incremental mode before building children
		var slotIncrementalCtx:Null<IncrementalUpdateContext> = null;
		var savedSlotIncrementalMode:Bool = false;
		var savedSlotIncrementalContext:Null<IncrementalUpdateContext> = null;
		var savedSlotIndexedParams:Null<Map<String, ResolvedIndexParameters>> = null;
		var savedSlotSuppressConditionalTracking = false;
		switch node.type {
			case SLOT(parameters, _) if (parameters != null):
				// The slot's conditionals are tracked on its own context even inside a constant-count
				// repeatable (whose body suppresses tracking of loop-variable conditionals)
				savedSlotSuppressConditionalTracking = this.suppressConditionalTracking;
				this.suppressConditionalTracking = false;
				savedSlotIncrementalMode = this.incrementalMode;
				savedSlotIncrementalContext = this.incrementalContext;
				// The result the slot is part of, an arm or repeat built again for it too
				final slotHostCtx = linkContext();
				savedSlotIndexedParams = this.indexedParams;
				// Merge slot parameter defaults into a copy of current params
				final mergedParams:Map<String, ResolvedIndexParameters> = new Map();
				for (k => v in this.indexedParams)
					mergedParams.set(k, v);
				for (key => def in parameters) {
					if (def.defaultValue != null)
						mergedParams.set(key, def.defaultValue);
				}
				this.indexedParams = mergedParams;
				slotIncrementalCtx = new IncrementalUpdateContext(this, mergedParams, builderParams, node);
				slotIncrementalCtx.rootObject = object;
				slotIncrementalCtx.parentContext = slotHostCtx;
				// a codegen @switch arm or repeat body: the instance's listeners, told directly
				final relay = unlinkedRebuilt;
				if (slotHostCtx == null && relay != null)
					slotIncrementalCtx.addRebuildListener(relay);
				// The enclosing context's manager when this builder has none (an imported file's, or
				// one set on the result after its build); a codegen arm or repeat body's instance
				// manager over this builder's
				final unlinked:Null<TweenManager> = slotHostCtx == null ? unlinkedTweens : null;
				final slotTweens:Null<TweenManager> = unlinked != null ? unlinked : (tweenManager != null ? tweenManager : (slotHostCtx != null ? slotHostCtx.tweenManager : null));
				if (slotTweens != null)
					slotIncrementalCtx.setTweenManager(slotTweens);
				this.incrementalMode = true;
				this.incrementalContext = slotIncrementalCtx;
			default:
		}

		if (!skipChildren) { // for repeatable, as children were already processed
			final bakedOnce = switch selectedBuildMode {
				case TileGroupMode(_): true;
				default: false;
			};
			final resolvedChildren = resolveConditionalChildren(node.children, bakedOnce);
			final losingChainArms = (incrementalMode && !suppressConditionalTracking) ? computeLosingChainArms(resolvedChildren) : null;
			for (i in 0...resolvedChildren.length) {
				final childNode = resolvedChildren[i];
				pendingChainArmLosing = losingChainArms != null && losingChainArms[i];
				build(childNode, selectedBuildMode, MultiAnimParser.getGridCoordinateSystem(childNode), MultiAnimParser.getHexCoordinateSystem(childNode),
					internalResults, builderParams);
			}
			// Slot-body @finals were evaluated after the slot ctx snapshotted its params —
			// sync them (before cleanupFinalVars strips them from the live map) so
			// SlotHandle.setParameter re-resolution can still see them (same convention
			// as the root ctx in buildWithParameters)
			if (slotIncrementalCtx != null)
				slotIncrementalCtx.syncFinalsFromBuilder(indexedParams);
			cleanupFinalVars(resolvedChildren, indexedParams);
		}

		// Restore incremental state after slot children are built
		if (savedSlotIndexedParams != null) {
			this.incrementalMode = savedSlotIncrementalMode;
			this.incrementalContext = savedSlotIncrementalContext;
			this.indexedParams = savedSlotIndexedParams;
			this.suppressConditionalTracking = savedSlotSuppressConditionalTracking;
		}

		// Register slot handle after children are built
		switch node.type {
			case SLOT(parameters, _):
				// Find slotContent child if present
				var slotContentTarget:Null<h2d.Object> = null;
				for (i in 0...object.numChildren) {
					if (Std.downcast(object.getChildAt(i), SlotContentRoot) != null) {
						slotContentTarget = object.getChildAt(i);
						break;
					}
				}
				// The site node goes on the handle: a key that recurs in mutually exclusive arms is
				// allowed (only one is shown), and getSlot answers with the shown one.
				final handle = new SlotHandle(object, slotIncrementalCtx, slotContentTarget);
				handle.siteNode = node;
				switch node.updatableName {
					case UNTIndexed(baseName, indexRV):
						final index = slotIndexFor(indexRV);
						{ for (__se in internalResults.slots) switch __se.key { case Indexed(n, i) if (n == baseName && i == index && !inExclusiveArms(__se.handle.siteNode, node)): throw builderError('indexed slot "$baseName[$index]" is built more than once with the same index — a 1-D indexed slot whose index recurs (nested loops, or a duplicate-value iterator) collides. ' + indexCollisionHint(node.updatableName), "indexed_slot_collision"); default: } } internalResults.slots.push({key: Indexed(baseName, index), handle: handle});
					case UNTIndexed2D(baseName, indexRVX, indexRVY):
						final indexX = slotIndexFor(indexRVX);
						final indexY = slotIndexFor(indexRVY);
						{ for (__se in internalResults.slots) switch __se.key { case Indexed2D(n, ix, iy) if (n == baseName && ix == indexX && iy == indexY && !inExclusiveArms(__se.handle.siteNode, node)): throw builderError('indexed slot "$baseName[$indexX,$indexY]" is built more than once with the same index pair — the indices collide. ' + indexCollisionHint(node.updatableName), "indexed_slot_collision"); default: } } internalResults.slots.push({key: Indexed2D(baseName, indexX, indexY), handle: handle});
					case UNTObject(name) | UNTUpdatable(name):
						internalResults.slots.push({key: Named(name), handle: handle});
					default:
				}
			default:
		}

		return object;
	}

	function resolveSettings(node:Node):ResolvedSettings {
		var currentSettings:Null<Map<String, ParsedSettingValue>> = null;
		var current:Null<Node> = node;
		while (current != null) {
			if (current.settings != null) {
				if (currentSettings == null)
					currentSettings = current.settings;
				else {
					for (key => value in current.settings) {
						if (!currentSettings.exists(key))
							currentSettings[key] = value;
					}
				}
			}
			current = current.parent;
		}

		if (currentSettings != null) {
			final retSettings:ResolvedSettings = [];
			for (key => settingValue in currentSettings)
				retSettings[key] = resolveSettingValue(settingValue);
			return retSettings;
		} else
			return null;
	}

	/** A setting, an interactive's metadata or a tile's metadata, as written (`key:type => value`), resolved. */
	function resolveSettingValue(setting:{type:SettingValueType, value:ReferenceableValue}):SettingValue {
		return switch setting.type {
			case SVTInt: RSVInt(resolveAsInteger(setting.value));
			case SVTFloat: RSVFloat(resolveAsNumber(setting.value));
			case SVTString: RSVString(resolveAsString(setting.value));
			case SVTColor: RSVColor(resolveAsColorInteger(setting.value));
			case SVTBool: RSVBool(resolveAsBool(setting.value));
		};
	}

	/** Metadata of a tileset, resolved as settings are; null when there is none. */
	function resolveMetadata(metadata:Map<String, ParsedSettingValue>):ResolvedSettings {
		if (!metadata.keys().hasNext())
			return null;
		final resolved:Map<String, SettingValue> = [];
		for (key => value in metadata)
			resolved.set(key, resolveSettingValue(value));
		return resolved;
	}

	function toNamedResult(updatableNameType:UpdatableNameType, obj:BuiltHeapsComponent, node:Node):NamedBuildResult {
		return {
			type: updatableNameType,
			object: obj,
			siteNode: node,
			settings: resolveSettings(node),
			hexCoordinateSystem: MultiAnimParser.getHexCoordinateSystem(node),
			gridCoordinateSystem: MultiAnimParser.getGridCoordinateSystem(node)
		}
	}

	/** How a node's pictures are sampled: its own `smooth:`, else the nearest enclosing element's;
	 *  null when none says (its atlas page's or the scene's default then). Codegen works out the same
	 *  (`ProgrammableCodeGen.effectiveSmooth`). */
	public static function effectiveSmooth(node:Node):Null<Bool> {
		var n:Null<Node> = node;
		while (n != null) {
			final s = n.smooth;
			if (s != null)
				return s;
			n = n.parent;
		}
		return null;
	}

	/** A node's scale, rotation, alpha, blend, filter and tint on its object. `inPlace`: a `$param`'s change, where a shader already on the object is set, not made again (never for an apply, whose parent's filter is saved to be put back). */
	function applyExtendedFormProperties(object:h2d.Object, node:Node, inPlace = false) {
		if (node.scale != null) {
			final sx = resolveAsNumber(node.scale);
			object.scaleX = sx;
			final sy = node.scaleY;
			object.scaleY = sy != null ? resolveAsNumber(sy) : sx;
		}
		if (node.rotation != null)
			object.rotation = hxd.Math.degToRad(resolveAsNumber(node.rotation));
		if (node.alpha != null)
			object.alpha = resolveAsNumber(node.alpha);
		if (node.blendMode != null)
			object.blendMode = MacroCompatConvert.toH2dBlendMode(node.blendMode);
		if (node.filter != null) {
			final f = inPlace ? buildFilterIn(object.filter, node.filter) : buildFilter(node.filter);
			if (f != null) object.filter = f;
		}
		if (node.tint != null) {
			if (Std.isOfType(object, h2d.Drawable)) {
				final d:h2d.Drawable = cast object;
				d.color.setColor(resolveAsColorInteger(node.tint));
			} else {
				// tint maps to h2d.Drawable.color, which container objects (the
				// h2d.Layers programmable root, flow/layers/mask, etc.) don't have.
				// Silently dropping it hides the mistake — fail fast instead.
				throw builderError('tint requires a Drawable target (bitmap/text/...); '
					+ 'cannot apply to ' + (Std.string(Type.typeof(object))), "tint_requires_drawable");
			}
		}
	}

	function resolveColorList(colors:Array<ReferenceableValue>) {
		return [for (value in colors) resolveAsColorInteger(value)];
	}

	function buildFilter(type:FilterType):Null<h2d.filter.Filter> {
		return switch type {
			case FilterNone: null;
			case FilterGroup(filters):
				var ret = new h2d.filter.Group();
				for (f in filters) {
					final built = buildFilter(f);
					if (built != null) ret.add(built);
				}
				ret;
			case FilterOutline(size, color): new h2d.filter.Outline(resolveAsNumber(size), resolveAsColorInteger(color));
			case FilterPaletteReplace(externalReference, paletteName, sourceRow, replacementRow):
				var palette = importedBuilder(externalReference).getPalette(paletteName);
				var srcRow = resolveAsInteger(sourceRow);
				var dstRow = resolveAsInteger(replacementRow);
				ReplacePaletteShader.createAsPaletteFilter(palette, srcRow, dstRow);

			case FilterColorListReplace(sourceColors, replacementColors):
				ReplacePaletteShader.createAsColorsFilter(resolveColorList(sourceColors), resolveColorList(replacementColors));
			case FilterSaturate(v):
				var m = new h3d.Matrix();
				m.identity();
				// Documented scale: 0 = grayscale, 1 = normal. Heaps'
				// colorSaturate adds 1 internally, so shift by -1.
				m.colorSaturate(resolveAsNumber(v) - 1.0);
				new h2d.filter.ColorMatrix(m);
			case FilterBrightness(v):
				var m = new h3d.Matrix();
				m.identity();
				// Documented as a multiplier (0 = black, 1 = normal). Heaps'
				// colorLightness is an additive offset — scale the diagonal instead.
				final b = resolveAsNumber(v);
				m._11 = b;
				m._22 = b;
				m._33 = b;
				new h2d.filter.ColorMatrix(m);
			case FilterGrayscale(v):
				var m = new h3d.Matrix();
				m.identity();
				m.colorSaturate(-resolveAsNumber(v));
				new h2d.filter.ColorMatrix(m);
			case FilterHue(v):
				var m = new h3d.Matrix();
				m.identity();
				// Documented in degrees; colorHue expects radians.
				m.colorHue(hxd.Math.degToRad(resolveAsNumber(v)));
				new h2d.filter.ColorMatrix(m);
			case FilterGlow(color, alpha, radius, gain, quality, smoothColor, knockout):
				final f = new h2d.filter.Glow(resolveAsColorInteger(color), resolveAsNumber(alpha), resolveAsNumber(radius), resolveAsNumber(gain), resolveAsNumber(quality), smoothColor);
				f.knockout = knockout;
				f;
			case FilterBlur(radius, gain, quality, linear):
				new h2d.filter.Blur(resolveAsNumber(radius), resolveAsNumber(gain), resolveAsNumber(quality), resolveAsNumber(linear));
			case FilterDropShadow(distance, angle, color, alpha, radius, gain, quality, smoothColor):
				new h2d.filter.DropShadow(resolveAsNumber(distance), hxd.Math.degToRad(resolveAsNumber(angle)), resolveAsColorInteger(color), resolveAsNumber(alpha), resolveAsNumber(radius), resolveAsNumber(gain), resolveAsNumber(quality), smoothColor);
			case FilterPixelOutline(mode, smoothColor):
				final resolvedMode = switch mode {
					case POKnockout(color, knockout): Knockout(resolveAsColorInteger(color), resolveAsNumber(knockout));
					case POInlineColor(color, inlineColor): InlineColor(resolveAsColorInteger(color), resolveAsColorInteger(inlineColor));
				};
				new PixelOutline(resolvedMode, smoothColor);
			case FilterCustom(name, args):
				final reg = bh.base.FilterManager.getFilter(name);
				if (reg == null)
					throw builderError('Unknown custom filter "$name". Register it via FilterManager.registerFilter().');
				reg.factory(customFilterValues(name, reg, args));
		}
	}

	/**
		A filter for a node whose `$param`s changed: a shader filter of the same name already on the
		object is set in place (its uniforms written, its time and target kept); anything else is made.
	**/
	function buildFilterIn(previous:Null<h2d.filter.Filter>, type:FilterType):Null<h2d.filter.Filter> {
		return switch type {
			case FilterCustom(name, args):
				final kept = bh.base.FilterManager.sameShader(previous, name);
				final reg = bh.base.FilterManager.getFilter(name);
				if (kept == null || reg == null)
					buildFilter(type);
				else {
					kept.setParams(customFilterValues(name, reg, args));
					kept;
				}
			default:
				buildFilter(type);
		}
	}

	/** A ground's shader (`generated(shader(…))`), drawn from nothing: set in place where one of its name is. */
	function groundFilter(previous:Null<h2d.filter.Filter>, name:String, args:Array<CustomFilterArg>):h2d.filter.Filter {
		final reg = bh.base.FilterManager.getFilter(name);
		if (reg == null)
			throw builderError('Unknown shader "$name" for a ground. The engine\'s are ShaderCatalog\'s; register a game\'s own via FilterManager.registerFilter().');
		final values = customFilterValues(name, reg, args);
		values["ground"] = true;
		final kept = bh.base.FilterManager.sameShader(previous, name);
		if (kept != null) {
			kept.setParams(values);
			return kept;
		}
		return reg.factory(values);
	}

	/** Every parameter's value of a custom filter or shader: each argument resolved as the type of the parameter it is given to. */
	function customFilterValues(name:String, reg:bh.base.FilterManager.CustomFilterRegistration,
			args:Array<CustomFilterArg>):Map<String, Dynamic> {
		final indexes = try bh.base.FilterManager.argIndexes(name, reg.params, [for (a in args) a.name]) catch (e:String) throw builderError(e);
		final given:Array<bh.base.FilterManager.GivenFilterArg> = [];
		for (i in 0...args.length) {
			final def = reg.params[indexes[i]];
			final value:Dynamic = switch def.type {
				case CFFloat | CFInt | CFBool: resolveAsNumber(args[i].value);
				case CFColor: resolveAsColorInteger(args[i].value);
				case CFWord | CFPalette: resolveAsString(args[i].value);
				case CFString | CFList | CFMap: throw builderError('a filter takes no ' + ShaderCatalog.typeName(def.type));
			};
			given.push({value: value, name: def.name});
		}
		return try bh.base.FilterManager.valuesOf(name, reg.params, given, n -> paletteNamed(n).colorList()) catch (e:String) throw builderError(e);
	}

	function stringToInt(n:String):Int {
		return n.toInt();
	}

	public function hasMultiAnimWithName(name:String) {
		return multiParserResult.nodes.exists(name);
	}

	public dynamic function defaultCallback(input:CallbackRequest):CallbackResult {
		return CBRNoResult;
	}

	function getProgrammableParameterDefinitions(node:Node, throwIfNotProgrammable = false):ParametersDefinitions {
		switch node.type {
			case PROGRAMMABLE(_, d, _):
				return d;
			case PROGRAMMABLE3D(def):
				return def.parameters;
			case BLOCK3D(_, def):
				return def.parameters;
			default:
				if (throwIfNotProgrammable)
					throw builderErrorAt(node, 'buildWithParameters require programmable node, was ' + node.type);
				else
					return [];
		}
		return [];
	}

	function startBuild(name:String, rootNode:Node, gridCoordinateSystem:GridCoordinateSystem, hexCoordinateSystem:HexCoordinateSystem,
			builderParams:BuilderParameters):BuilderResult {
		var isProgrammable = false;
		var isTileGroup = false;
		switch rootNode.type {
			case PROGRAMMABLE(isTG, _, _):
				isProgrammable = true;
				isTileGroup = isTG;
			default:
		};

		var retRoot:h2d.Object;
		final internalResults:InternalBuilderResults = {
			names: [],
			interactives: [],
			slots: [],
			dynamicRefs: new Map(),
			htmlTextsWithLinks: [],
		}

		if (isTileGroup) {
			var root = new TileGroup();
			retRoot = root;
			this.currentNode = rootNode;

			root.setPosition(0, 0);
			applyExtendedFormProperties(root, rootNode);

			final pos = calculatePosition(rootNode.pos, gridCoordinateSystem, hexCoordinateSystem);
			addPosition(root, pos.x, pos.y);

			// Baked-once content cannot re-evaluate param conditionals — same rejection as the nested TILEGROUP case
			for (child in rootNode.children)
				validateTileGroupSubtree(child, []);

			for (child in resolveConditionalChildren(rootNode.children, true)) {
				buildTileGroup(child, root, new Point(0, 0), gridCoordinateSystem, hexCoordinateSystem, builderParams);
			}
		} else if (isProgrammable) {
			final root = new h2d.Layers();
			retRoot = root;
			this.currentNode = rootNode;
			root.setPosition(0, 0);
			applyExtendedFormProperties(root, rootNode);
			// Root-level scale/alpha/rotation/tint/filter on programmable() must re-fire on
			// setParameter, same as child nodes (trackIncrementalExpressions). Position is
			// intentionally NOT tracked here — root pos composes additively with runtime
			// setPosition, so re-applying it would clobber a caller's setPosition offset.
			// gateVisibility=false: the root has no parent, so a visibility gate would skip it.
			if (incrementalMode)
				trackExtendedFormExpressions(rootNode, root, false);

			final pos = calculatePosition(rootNode.pos, gridCoordinateSystem, hexCoordinateSystem);
			addPosition(root, pos.x, pos.y);

			final rootChildren = resolveConditionalChildren(rootNode.children);
			final losingChainArms = (incrementalMode && !suppressConditionalTracking) ? computeLosingChainArms(rootChildren) : null;
			for (i in 0...rootChildren.length) {
				pendingChainArmLosing = losingChainArms != null && losingChainArms[i];
				build(rootChildren[i], LayersMode(root), gridCoordinateSystem, hexCoordinateSystem, internalResults, builderParams);
			}
		} else { // non-programmable
			final root = build(rootNode, RootMode, gridCoordinateSystem, hexCoordinateSystem, internalResults, builderParams);
			retRoot = root;
			this.currentNode = rootNode;
			root.setPosition(0, 0);
			applyExtendedFormProperties(root, rootNode);
			// gateVisibility=false — see the programmable branch above for rationale.
			if (incrementalMode)
				trackExtendedFormExpressions(rootNode, root, false);

			final pos = calculatePosition(rootNode.pos, gridCoordinateSystem, hexCoordinateSystem);
			addPosition(root, pos.x, pos.y);

			final rootChildren = resolveConditionalChildren(rootNode.children);
			final losingChainArms = (incrementalMode && !suppressConditionalTracking) ? computeLosingChainArms(rootChildren) : null;
			for (i in 0...rootChildren.length) {
				pendingChainArmLosing = losingChainArms != null && losingChainArms[i];
				build(rootChildren[i], ObjectMode(root), gridCoordinateSystem, hexCoordinateSystem, internalResults, builderParams);
			}
		}

		// A root `pos:` that uses a param follows it on setParameter. It is the root's position inside
		// the holder, so it keeps adding to what the caller sets on the result's object; the holder
		// is there from the build on, even when the position starts at 0, 0.
		var rootPosTracked = false;
		final rootCtx = incrementalContext;
		if (incrementalMode && rootCtx != null && rootNode.pos != null) {
			final rootPosRefs:Array<String> = [];
			collectCoordinateParamRefs(rootNode.pos, rootPosRefs);
			if (rootPosRefs.length > 0) {
				rootPosTracked = true;
				final trackedRoot = retRoot;
				final posNode = rootNode;
				final gcs = gridCoordinateSystem;
				final hcs = hexCoordinateSystem;
				rootCtx.trackExpression(() -> {
					final prev = currentNode;
					currentNode = posNode;
					try {
						final p = calculatePosition(posNode.pos, gcs, hcs);
						trackedRoot.x = p.x;
						trackedRoot.y = p.y;
					} catch (e:Dynamic) {
						currentNode = prev;
						throw e;
					}
					currentNode = prev;
				}, rootPosRefs, null);
			}
		}

		// Wrap in holder object if there's an offset

		final finalObject = if (retRoot.x != 0 || retRoot.y != 0 || rootPosTracked) {
			final holder = new h2d.Object();
			holder.addChild(retRoot);
			retRoot.setPosition(retRoot.x, retRoot.y);
			holder;
		} else {
			retRoot;
		}
		
		final result:BuilderResult = {
			object: finalObject,
			names: internalResults.names,
			name: name,
			interactives: internalResults.interactives,
			layouts: [],
			palettes: [],
			rootSettings: new BuilderResolvedSettings(resolveSettings(rootNode)),
			hexCoordinateSystem: hexCoordinateSystem,
			gridCoordinateSystem: gridCoordinateSystem,
			slots: internalResults.slots,
			dynamicRefs: internalResults.dynamicRefs,
			incrementalContext: null,
			htmlTextsWithLinks: if (internalResults.htmlTextsWithLinks.length > 0) internalResults.htmlTextsWithLinks else null,
		};
		#if MULTIANIM_DEV
		// A holder carries only the offset; the root properties went onto retRoot inside it.
		if (finalObject == retRoot)
			result.devBuilderRootProps = builderRootProps(rootNode);
		#end
		return result;
	}

	#if MULTIANIM_DEV
	/** The root properties the builder sets on a result's root object: the root node's own and those
	 *  of root-level `apply {}` children. Hot reload resets these on the stable root when it nests a
	 *  rebuilt root inside it; everything else there (game-set transforms) is left alone. */
	static function builderRootProps(rootNode:Node):Array<String> {
		final props:Array<String> = [];
		function add(node:Node):Void {
			if (node.scale != null && !props.contains("scale")) props.push("scale");
			if (node.rotation != null && !props.contains("rotation")) props.push("rotation");
			if (node.alpha != null && !props.contains("alpha")) props.push("alpha");
			if (node.blendMode != null && !props.contains("blendMode")) props.push("blendMode");
			if (node.filter != null && !props.contains("filter")) props.push("filter");
		}
		add(rootNode);
		if (rootNode.children != null)
			for (child in rootNode.children)
				if (child.type.match(APPLY))
					add(child);
		return props;
	}
	#end

	/** A palette of this file by its name (`#name palette { ... }`): what a game reads its own colours from. **/
	public function getPalette(name:String):Palette {
		return buildPalettes(name);
	}

	/**
		A palette as a shader's palette argument names it: a palette of this file, or `alias.name`, one
		of the file it imports as `alias` (written `palette: external(alias), name`).
	**/
	public function paletteNamed(name:String):Palette {
		final dot = name.indexOf(".");
		return dot < 0 ? getPalette(name) : importedBuilder(name.substr(0, dot)).getPalette(name.substr(dot + 1));
	}

	function buildPalettes(name:String):Palette {
		var node = multiParserResult.nodes.get(name);
		if (node == null)
			throw builderError('could not get palette node #$name');
		return switch node.type {
			case PALETTE(paletteType):
				return switch paletteType {
					case PaletteColors(colors): new Palette(resolveColorList(colors));
					case PaletteColors2D(colors, width):
						final resolved = resolveColorList(colors);
						if (width <= 0 || resolved.length % width != 0)
							throw builderErrorAt(node, 'palette #$name: ' + resolved.length + ' colors do not fill rows of width $width');
						new Palette(resolved, width);
					case PaletteImageFile(filename):
						var filenameResolved = resolveAsString(filename);
						var res = resourceLoader.loadHXDResource(filenameResolved);
						if (res == null)
							throw builderErrorAt(node, 'could not load palette image $filename');
						var pixels = res.toImage().getPixels();
						var pixelArray = pixels.toVector().toArray();
						new Palette(pixelArray, pixels.width);
				}
			default: throw builderErrorAt(node, '$name has to be palette');
		}
	}

	function createParticleImpl(particlesDef, name, ?existingParticles:bh.base.Particles):bh.base.Particles {
		var particles = existingParticles != null ? existingParticles : new bh.base.Particles();
		final tiles = Lambda.map(particlesDef.tiles, x -> loadTileSource(x));
		var group = new bh.base.Particles.ParticleGroup(name, particles, tiles);

		if (particlesDef.count != null)
			group.nparts = resolveAsInteger(particlesDef.count);
		if (particlesDef.emitDelay != null)
			group.emitDelay = resolveAsNumber(particlesDef.emitDelay);
		if (particlesDef.emitSync != null)
			group.emitSync = resolveAsNumber(particlesDef.emitSync);
		if (particlesDef.maxLife != null) {
			final resolvedLife = resolveAsNumber(particlesDef.maxLife);
			// life = 0 divides the lifetime normalization and the spawn-curve
			// emission accumulator (rate * nparts * dt / life → +Inf → the
			// emission while-loop never terminates and the game hangs).
			if (resolvedLife <= 0)
				throw builderError('maxLife must be greater than 0, got $resolvedLife');
			group.life = resolvedLife;
		}
		if (particlesDef.lifeRandom != null)
			group.lifeRand = resolveAsNumber(particlesDef.lifeRandom);
		if (particlesDef.size != null)
			group.size = resolveAsNumber(particlesDef.size);
		if (particlesDef.sizeRandom != null)
			group.sizeRand = resolveAsNumber(particlesDef.sizeRandom);
		if (particlesDef.speed != null)
			group.speed = resolveAsNumber(particlesDef.speed);
		if (particlesDef.speedRandom != null)
			group.speedRand = resolveAsNumber(particlesDef.speedRandom);
		if (particlesDef.speedIncrease != null)
			group.speedIncr = resolveAsNumber(particlesDef.speedIncrease);
		if (particlesDef.gravity != null)
			group.gravity = resolveAsNumber(particlesDef.gravity);
		if (particlesDef.gravityAngle != null)
			group.gravityAngle = hxd.Math.degToRad(resolveAsNumber(particlesDef.gravityAngle));

		if (particlesDef.fadeIn != null) {
			final f = resolveAsNumber(particlesDef.fadeIn);
			if (f < 0 || f > 1.0)
				throw builderError('fadeIn must be between 0 and 1');
			group.fadeIn = f;
		}
		if (particlesDef.fadeOut != null) {
			final f = resolveAsNumber(particlesDef.fadeOut);
			if (f < 0 || f > 1.0)
				throw builderError('fadeOut must be between 0 and 1');
			group.fadeOut = resolveAsNumber(particlesDef.fadeOut);
		}
		if (particlesDef.fadePower != null)
			group.fadePower = resolveAsNumber(particlesDef.fadePower);
		if (particlesDef.blendMode != null)
			group.blendMode = MacroCompatConvert.toH2dBlendMode(particlesDef.blendMode);
		if (particlesDef.loop != null)
			group.emitLoop = particlesDef.loop;
		if (particlesDef.relative != null)
			group.isRelative = particlesDef.relative;
		if (particlesDef.externallyDriven != null)
			group.externallyDriven = particlesDef.externallyDriven;

		if (particlesDef.rotationInitial != null)
			group.rotInit = hxd.Math.degToRad(resolveAsNumber(particlesDef.rotationInitial));
		if (particlesDef.rotationSpeed != null)
			group.rotSpeed = hxd.Math.degToRad(resolveAsNumber(particlesDef.rotationSpeed));
		if (particlesDef.rotationSpeedRandom != null)
			group.rotSpeedRand = hxd.Math.degToRad(resolveAsNumber(particlesDef.rotationSpeedRandom));
		if (particlesDef.rotateAuto != null)
			group.rotAuto = particlesDef.rotateAuto;
		if (particlesDef.forwardAngle != null)
			group.forwardAngle = hxd.Math.degToRad(resolveAsNumber(particlesDef.forwardAngle));

		// Animation repeat
		if (particlesDef.animationRepeat != null)
			group.animationRepeat = resolveAsNumber(particlesDef.animationRepeat);

		// Color stops (converted to color curve segments)
		if (particlesDef.colorStops != null) {
			group.colorEnabled = true;
			var stops:Array<ParticleColorStop> = particlesDef.colorStops;
			if (stops.length < 2)
				throw builderError('colorStops requires at least 2 stops');
			for (i in 0...stops.length - 1) {
				final s = stops[i];
				final next = stops[i + 1];
				var curve:bh.paths.Curve.ICurve;
				if (s.inlineEasing != null) {
					curve = new bh.paths.Curve(null, s.inlineEasing, null);
				} else if (s.curveName != null) {
					var curves = getCurves();
					var found = curves.get(s.curveName);
					if (found == null) {
						var easing = MacroManimParser.tryMatchEasingName(s.curveName);
						if (easing == null)
							throw builderError('color curve not found: ' + s.curveName);
						found = new bh.paths.Curve(null, easing, null);
						curves.set(s.curveName, found);
					}
					curve = found;
				} else {
					curve = new bh.paths.Curve(null, Linear, null);
				}
				group.addColorCurveSegment(resolveAsNumber(s.rate), curve, resolveAsColorInteger(s.color), resolveAsColorInteger(next.color));
			}
		}

		// Force fields
		if (particlesDef.forceFields != null) {
			group.forceFields = [];
			var forceFieldsArray:Array<ParticleForceFieldDef> = particlesDef.forceFields;
			for (ff in forceFieldsArray) {
				var converted:ForceField = switch ff {
					case FFAttractor(x, y, strength, radius):
						Attractor(resolveAsNumber(x), resolveAsNumber(y), resolveAsNumber(strength), resolveAsNumber(radius));
					case FFRepulsor(x, y, strength, radius):
						Repulsor(resolveAsNumber(x), resolveAsNumber(y), resolveAsNumber(strength), resolveAsNumber(radius));
					case FFVortex(x, y, strength, radius):
						Vortex(resolveAsNumber(x), resolveAsNumber(y), resolveAsNumber(strength), resolveAsNumber(radius));
					case FFWind(vx, vy):
						Wind(resolveAsNumber(vx), resolveAsNumber(vy));
					case FFTurbulence(strength, scale, speed):
						Turbulence(resolveAsNumber(strength), resolveAsNumber(scale), resolveAsNumber(speed));
					case FFPathGuide(pathName, attractStrength, flowStrength, radius):
						var pathObj = getPaths().getPath(pathName);
						PathGuide(pathObj, resolveAsNumber(attractStrength), resolveAsNumber(flowStrength), resolveAsNumber(radius));
				};
				group.forceFields.push(converted);
			}
		}

		// Velocity curve
		if (particlesDef.velocityCurve != null)
			group.velocityCurve = resolveParticleCurveRef(particlesDef.velocityCurve);

		// Size curve
		if (particlesDef.sizeCurve != null)
			group.sizeCurve = resolveParticleCurveRef(particlesDef.sizeCurve);

		// Bounds/collision
		if (particlesDef.boundsMode != null) {
			group.boundsMode = switch (particlesDef.boundsMode:ParticleBoundsModeDef) {
				case BMNone: BoundsMode.None;
				case BMKill: BoundsMode.Kill;
				case BMBounce(damping): BoundsMode.Bounce(resolveAsNumber(damping));
				case BMWrap: BoundsMode.Wrap;
			};
		}
		if (particlesDef.boundsMinX != null)
			group.boundsMinX = resolveAsNumber(particlesDef.boundsMinX);
		if (particlesDef.boundsMaxX != null)
			group.boundsMaxX = resolveAsNumber(particlesDef.boundsMaxX);
		if (particlesDef.boundsMinY != null)
			group.boundsMinY = resolveAsNumber(particlesDef.boundsMinY);
		if (particlesDef.boundsMaxY != null)
			group.boundsMaxY = resolveAsNumber(particlesDef.boundsMaxY);
		if (particlesDef.boundsLines != null) {
			var boundsLinesArray:Array<ParticleBoundsLineDef> = particlesDef.boundsLines;
			for (bl in boundsLinesArray) {
				group.addBoundsLine(resolveAsNumber(bl.x1), resolveAsNumber(bl.y1), resolveAsNumber(bl.x2), resolveAsNumber(bl.y2));
			}
		}

		// Sub-emitters
		if (particlesDef.subEmitters != null) {
			group.subEmitters = [];
			var subEmittersArray:Array<ParticleSubEmitterDef> = particlesDef.subEmitters;
			for (se in subEmittersArray) {
				var trigger:SubEmitTrigger = switch se.trigger {
					case SETOnBirth: OnBirth;
					case SETOnDeath: OnDeath;
					case SETOnCollision: OnCollision;
					case SETOnInterval(interval): OnInterval(resolveAsNumber(interval));
				};
				group.subEmitters.push({
					groupId: se.groupId,
					trigger: trigger,
					probability: resolveAsNumber(se.probability),
					inheritVelocity: se.inheritVelocity != null ? resolveAsNumber(se.inheritVelocity) : 0.0,
					offsetX: se.offsetX != null ? resolveAsNumber(se.offsetX) : 0.0,
					offsetY: se.offsetY != null ? resolveAsNumber(se.offsetY) : 0.0,
					burstCount: se.burstCount != null ? resolveAsInteger(se.burstCount) : 1
				});
			}
		}

		// Emit mode
		switch particlesDef.emit {
			case Point(emitDistance, emitDistanceRandom):
				group.emitMode = bh.base.PartEmitMode.Point(resolveAsNumber(emitDistance), resolveAsNumber(emitDistanceRandom));
			case Cone(emitDistance, emitDistanceRandom, emitConeAngle, emitConeAngleRandom):
				group.emitMode = bh.base.PartEmitMode.Cone(resolveAsNumber(emitDistance), resolveAsNumber(emitDistanceRandom), hxd.Math.degToRad(resolveAsNumber(emitConeAngle)),
					hxd.Math.degToRad(resolveAsNumber(emitConeAngleRandom)));
			case Box(width, height, emitConeAngle, emitConeAngleRandom, center):
				group.emitMode = bh.base.PartEmitMode.Box(resolveAsNumber(width), resolveAsNumber(height), hxd.Math.degToRad(resolveAsNumber(emitConeAngle)),
					hxd.Math.degToRad(resolveAsNumber(emitConeAngleRandom)), center);
			case Circle(radius, radiusRandom, emitConeAngle, emitConeAngleRandom):
				group.emitMode = bh.base.PartEmitMode.Circle(resolveAsNumber(radius), resolveAsNumber(radiusRandom), hxd.Math.degToRad(resolveAsNumber(emitConeAngle)),
					hxd.Math.degToRad(resolveAsNumber(emitConeAngleRandom)));
			case ManimPath(pathName):
				var path = getPaths().getPath(pathName);
				group.emitMode = bh.base.PartEmitMode.ManimPath(path);
			case ManimPathTangent(pathName):
				var path = getPaths().getPath(pathName);
				group.emitMode = bh.base.PartEmitMode.ManimPathTangent(path);
		}

		// AnimatedPath integration
		if (particlesDef.attachTo != null) {
			group.attachedPath = createAnimatedPath(particlesDef.attachTo);
		}
		if (particlesDef.spawnCurve != null)
			group.spawnCurve = resolveParticleCurveRef(particlesDef.spawnCurve);

		// AnimSM tile source
		if (particlesDef.animFile != null && particlesDef.animStates != null) {
			var selector:Map<String, String> = particlesDef.animSelector != null ? particlesDef.animSelector : new Map();
			final animParser = resourceLoader.loadAnimParser(particlesDef.animFile);
			final animSM = animParser.createAnimSM(selector);

			// Build anim states sorted by startLifeRate
			var animStatesArray:Array<ParticleAnimStateDef> = particlesDef.animStates;
			for (asDef in animStatesArray) {
				var animName = asDef.animName;
				var descriptor = animSM.animationStates.get(animName);
				if (descriptor == null)
					throw builderError('particle animation "$animName" not found in "' + particlesDef.animFile + '"');

				// Extract tiles from animation frames
				var frameTiles:Array<h2d.Tile> = [];
				for (state in descriptor.states) {
					switch state {
						case Frame(frame):
							if (frame.tile != null) frameTiles.push(frame.tile);
						case _:
					}
				}

				group.animStates.push({
					name: animName,
					tiles: frameTiles,
					fps: 0,
					startLifeRate: resolveAsNumber(asDef.atRate)
				});
			}

			// Sort by startLifeRate
			group.animStates.sort((a, b) -> a.startLifeRate < b.startLifeRate ? -1 : a.startLifeRate > b.startLifeRate ? 1 : 0);

			// Build event overrides — map trigger name to index in animStates
			if (particlesDef.animEventOverrides != null) {
				var animEventOverridesArray:Array<ParticleAnimEventOverride> = particlesDef.animEventOverrides;
				for (eo in animEventOverridesArray) {
					// Find the animStates index matching this animation name
					var foundIndex = -1;
					for (i in 0...group.animStates.length) {
						if (group.animStates[i].name == eo.animName) {
							foundIndex = i;
							break;
						}
					}
					if (foundIndex < 0) {
						// The event override references an anim that wasn't added as a lifetime state — add it
						var descriptor = animSM.animationStates.get(eo.animName);
						if (descriptor == null)
							throw builderError('particle event animation "' + eo.animName + '" not found in "' + particlesDef.animFile + '"');

						var frameTiles:Array<h2d.Tile> = [];
						for (state in descriptor.states) {
							switch state {
								case Frame(frame):
									if (frame.tile != null) frameTiles.push(frame.tile);
								case _:
							}
						}

						foundIndex = group.animStates.length;
						group.animStates.push({
							name: eo.animName,
							tiles: frameTiles,
							fps: 0,
							startLifeRate: 1.0 // Event overrides don't have a natural startLifeRate
						});
					}
					group.animEventOverrides.set(eo.trigger, foundIndex);
				}
			}
		}

		// Shutdown configuration
		if (particlesDef.shutdown != null) {
			final sd = particlesDef.shutdown;
			if (sd.duration != null)
				group.shutdownDuration = resolveAsNumber(sd.duration);
			if (sd.curve != null)
				group.shutdownCountCurve = resolveParticleCurveRef(sd.curve);
			if (sd.alphaCurve != null)
				group.shutdownAlphaCurve = resolveParticleCurveRef(sd.alphaCurve);
			if (sd.sizeCurve != null)
				group.shutdownSizeCurve = resolveParticleCurveRef(sd.sizeCurve);
			if (sd.speedCurve != null)
				group.shutdownSpeedCurve = resolveParticleCurveRef(sd.speedCurve);
		}

		particles.addGroup(group);
		return particles;
	}

	public function createParticles(name:String, ?builderParams:BuilderParameters):bh.base.Particles {
		var node = multiParserResult.nodes.get(name);
		if (node == null)
			throw builderError('could not get particles node #$name');
		switch node.type {
			case PARTICLES(particlesDef):
				return createParticleImpl(particlesDef, name);

			default:
				throw builderErrorAt(node, '$name has to be particles');
		}
	}

	/** Add a particle group to an existing Particles container (for sub-emitters). */
	public function addParticleGroupTo(name:String, particles:bh.base.Particles):Void {
		var node = multiParserResult.nodes.get(name);
		if (node == null)
			throw builderError('could not get particles node #$name');
		switch node.type {
			case PARTICLES(particlesDef):
				createParticleImpl(particlesDef, name, particles);
			default:
				throw builderErrorAt(node, '$name has to be particles');
		}
	}

	/** Create particles from a ParticlesDef directly (used by ProgrammableBuilder) */
	public function createParticleFromDef(particlesDef:ParticlesDef, name:String):bh.base.Particles {
		return createParticleImpl(particlesDef, name);
	}

	/** Build a particle system for a codegen (@:manim) instance with the instance's
	 *  parameters pushed into scope, so `$param` references inside the particles block
	 *  resolve against the instance values rather than an empty/default scope.
	 *  Used by ProgrammableBuilder.buildParticles. */
	public function buildParticleWithParams(particlesDef:ParticlesDef, name:String,
			programmableName:String, params:Null<Map<String, Dynamic>>, ?particlesNode:Node):bh.base.Particles {
		final node = multiParserResult.nodes.get(programmableName);
		if (node == null)
			throw builderError('could not find programmable node: $programmableName');
		pushBuilderState();
		try {
			final scope = resolveProgrammableParamsToScope(node, params);
			// The @final constants before the particles block are in scope, as in the full build
			if (particlesNode != null)
				replayEnclosingFinals(particlesNode, node, scope);
			this.indexedParams = scope;
			final particles = createParticleImpl(particlesDef, name);
			popBuilderState();
			return particles;
		} catch (e:Dynamic) {
			popBuilderState();
			throw e;
		}
	}

	/** Convert a codegen instance's Dynamic parameter map into resolved index params,
	 *  filling in any unsupplied parameter's default. */
	function resolveProgrammableParamsToScope(node:Node, params:Null<Map<String, Dynamic>>):Map<String, ResolvedIndexParameters> {
		final hasParams = params != null && params.count() > 0;
		final defs = getProgrammableParameterDefinitions(node, hasParams);
		final resolved:Map<String, ResolvedIndexParameters> = new Map();
		if (params != null) {
			for (key => value in params) {
				final def = defs.get(key);
				resolved.set(key, def != null ? dynamicToResolvedWithDef(def.type, value) : dynamicToResolvedInferred(value));
			}
		}
		for (key => def in defs) {
			if (!resolved.exists(key) && def.defaultValue != null)
				resolved.set(key, def.defaultValue);
		}
		return resolved;
	}

	/** Get a data block by name, returning its fields as a Dynamic object. A field of records with a
	 *  key is a DataTable (rows found by id), a pick a DataPick over one; each lists itself in
	 *  DataRegistry with this file and its line, which the DevBridge's data_list reads. */
	public function getData(name:String):Dynamic {
		var node = multiParserResult.nodes.get(name);
		if (node == null)
			throw builderError('could not get data node #$name');
		switch node.type {
			case DATA(dataDef):
				return resolveDataDef(dataDef, name);
			default:
				throw builderErrorAt(node, '$name has to be data');
		}
	}

	private function resolveDataDef(dataDef:DataDef, blockName:String):Dynamic {
		var result:Dynamic = {};
		for (field in dataDef.fields) {
			final record = DataSchema.tableRecord(dataDef, field);
			final key = record != null ? record.key : null;
			if (record == null || key == null) {
				Reflect.setField(result, field.name, DataSchema.plainValue(field.value));
				continue;
			}
			final rows:Array<Dynamic> = DataSchema.plainValue(field.value);
			Reflect.setField(result, field.name,
				new DataTable<Dynamic>('$blockName.' + field.name, key, rows, DataSchema.tableInfo(dataDef, field, record, sourceName, blockName)));
		}
		if (dataDef.picks != null) {
			for (pick in dataDef.picks) {
				final table:DataTable<Dynamic> = Reflect.field(result, pick.over);
				// Through a ref field, the number is the linked row's, in whichever table of its record holds it.
				final through = pick.through;
				final target = DataSchema.throughRecord(dataDef, pick);
				final linked:Array<DataTable<Dynamic>> = target == null ? [] : [
					for (f in DataSchema.tablesOf(dataDef, target)) Reflect.field(result, f.name)
				];
				final by = pick.by;
				final share = (row:Dynamic) -> {
					final holder:Dynamic = through == null ? row : DataTable.rowIn(linked, Reflect.field(row, through));
					return holder == null ? 0.0 : DataPick.shareValue(Reflect.field(holder, by));
				};
				Reflect.setField(result, pick.name,
					new DataPick<Dynamic>('$blockName.' + pick.name, table, share, DataSchema.pickInfo(pick, sourceName, blockName)));
			}
		}
		return result;
	}

	/** Create an AnimatedPath from a named definition.
	 *  Optional PathNormalization transform controls how the path is positioned/scaled. */
	public function createAnimatedPath(name:String, ?normalization:bh.paths.MultiAnimPaths.PathNormalization):bh.paths.AnimatedPath {
		var node = multiParserResult.nodes.get(name);
		if (node == null)
			throw builderError('could not get animatedPath node #$name');
		switch node.type {
			case ANIMATED_PATH(pathDef):
				// Resolve path from paths block, apply optional transforms
				var paths = getPaths();
				var path = paths.getPath(pathDef.pathName, normalization);

				// Determine mode
				var mode:AnimatedPathMode = switch (pathDef.mode) {
					case APTime | null if (pathDef.duration != null):
						Time(resolveAsNumber(pathDef.duration));
					case APDistance | null if (pathDef.speed != null):
						Distance(resolveAsNumber(pathDef.speed));
					case APTime:
						throw builderErrorAt(node, 'time mode requires duration');
					case APDistance:
						throw builderErrorAt(node, 'distance mode requires speed');
					case null:
						throw builderErrorAt(node, 'animatedPath requires either speed or duration');
				};

				var retVal = new bh.paths.AnimatedPath(path, mode);
				retVal.loop = pathDef.loop;
				retVal.pingPong = pathDef.pingPong;

				// Resolve curve references
				var allCurves:Null<Map<String, bh.paths.Curve.ICurve>> = null;
				for (ca in pathDef.curveAssignments) {
					var atRate:Float = switch ca.at {
						case Rate(r): resolveAsNumber(r);
						case Checkpoint(cpName): path.getCheckpoint(cpName);
					};
					// Resolve curve: inline easing takes precedence over named curve
					var curve:bh.paths.Curve.ICurve;
					if (ca.inlineEasing != null) {
						curve = new bh.paths.Curve(null, ca.inlineEasing, null);
					} else if (ca.curveName != null) {
						if (allCurves == null) allCurves = getCurves();
						var resolved = allCurves.get(ca.curveName);
						if (resolved == null) {
							var easing = MacroManimParser.tryMatchEasingName(ca.curveName);
							if (easing == null)
								throw builderErrorAt(node, 'curve not found: ' + ca.curveName);
							resolved = new bh.paths.Curve(null, easing, null);
							allCurves.set(ca.curveName, resolved);
						}
						curve = resolved;
					} else {
						throw builderErrorAt(node, 'curve assignment must have either curveName or inlineEasing');
					}
					switch ca.slot {
						case APSpeed: retVal.addCurveSegment(Speed, atRate, curve);
						case APScale: retVal.addCurveSegment(Scale, atRate, curve);
						case APAlpha: retVal.addCurveSegment(Alpha, atRate, curve);
						case APRotation: retVal.addCurveSegment(Rotation, atRate, curve);
						case APProgress: retVal.addCurveSegment(Progress, atRate, curve);
						case APColor(startColor, endColor):
							retVal.addColorCurveSegment(atRate, curve, resolveAsColorInteger(startColor), resolveAsColorInteger(endColor));
						case APCustom(customName): retVal.addCustomCurveSegment(customName, atRate, curve);
					}
				}

				// Add events
				for (ev in pathDef.events) {
					var atRate:Float = switch ev.at {
						case Rate(r): resolveAsNumber(r);
						case Checkpoint(cpName): path.getCheckpoint(cpName);
					};
					retVal.addEvent(atRate, ev.eventName);
				}

				return retVal;

			default:
				throw builderErrorAt(node, '$name has to be animatedPath');
		}
	}

	/** Convenience method for creating a projectile path: stretches the named path
	 *  from startPoint to endPoint using Stretch normalization. */
	public function createProjectilePath(name:String, startPoint:bh.base.FPoint, endPoint:bh.base.FPoint):bh.paths.AnimatedPath {
		return createAnimatedPath(name, bh.paths.MultiAnimPaths.PathNormalization.Stretch(startPoint, endPoint));
	}

	// Companions of the lookups below that throw on a missing block (API-2): they answer, never throw

	/** Whether the file has a `layouts { }` block (`getLayouts`). */
	public function hasLayouts():Bool {
		return blockIs(MultiAnimParser.defaultLayoutNodeName, n -> n.type.match(RELATIVE_LAYOUTS(_)));
	}

	/** Whether the file has a `paths { }` block (`getPaths`). */
	public function hasPaths():Bool {
		return blockIs(MultiAnimParser.defaultPathNodeName, n -> n.type.match(PATHS(_)));
	}

	/** Whether the file has a `curves { }` block (`getCurves`). */
	public function hasCurves():Bool {
		return blockIs(MultiAnimParser.defaultCurveNodeName, n -> n.type.match(CURVES(_)));
	}

	/** Whether `getCurve(name)` finds a curve: one of the `curves { }` block's, or an easing's name. */
	public function hasCurve(name:String):Bool {
		if (MacroManimParser.tryMatchEasingName(name) != null)
			return true;
		final node = multiParserResult.nodes?.get(MultiAnimParser.defaultCurveNodeName);
		if (node == null)
			return false;
		return switch node.type {
			case CURVES(curvesDef): curvesDef.exists(name);
			default: false;
		};
	}

	/** Whether `#name` is a `data { }` block (`getData`). */
	public function hasData(name:String):Bool {
		return blockIs(name, n -> n.type.match(DATA(_)));
	}

	/** Whether `#name` is a `particles { }` block (`createParticles`). */
	public function hasParticles(name:String):Bool {
		return blockIs(name, n -> n.type.match(PARTICLES(_)));
	}

	function blockIs(name:String, is:Node -> Bool):Bool {
		final node = multiParserResult.nodes?.get(name);
		return node != null && is(node);
	}

	public function getLayouts(?builderParams:BuilderParameters):MultiAnimLayouts {
		var node = multiParserResult.nodes.get(MultiAnimParser.defaultLayoutNodeName);
		if (node == null)
			throw builderError('layouts block does not exist');
		switch node.type {
			case RELATIVE_LAYOUTS(layoutsDef):
				return new MultiAnimLayouts(layoutsDef, this);
			default:
				throw builderErrorAt(node, 'layouts block is of unexpected type ' + node.type);
		}
	}

	public function getPaths(?builderParams:BuilderParameters):bh.paths.MultiAnimPaths {
		var node = multiParserResult.nodes.get(MultiAnimParser.defaultPathNodeName);
		if (node == null)
			throw builderError('paths does not exist');
		switch node.type {
			case PATHS(pathsDef):
				return new bh.paths.MultiAnimPaths(pathsDef, this);
			default:
				throw builderErrorAt(node, 'paths is of unexpected type ' + node.type);
		}
	}

	public function getCurves():Map<String, bh.paths.Curve.ICurve> {
		var node = multiParserResult.nodes.get(MultiAnimParser.defaultCurveNodeName);
		if (node == null)
			throw builderError('curves does not exist');
		switch node.type {
			case CURVES(curvesDef):
				var result = new Map<String, bh.paths.Curve.ICurve>();
				var resolving = new Map<String, Bool>();

				var resolveCurve:String->bh.paths.Curve.ICurve = function(_:String):bh.paths.Curve.ICurve throw "unreachable";
				resolveCurve = function(name:String):bh.paths.Curve.ICurve {
					var existing = result.get(name);
					if (existing != null) return existing;

					if (resolving.exists(name))
						throw builderError('circular curve reference: $name');
					var def = curvesDef.get(name);
					if (def == null) {
						// Auto-resolve easing names as built-in curves
						var easing = MacroManimParser.tryMatchEasingName(name);
						if (easing == null)
							throw builderError('unknown curve reference: $name');
						var curve = new bh.paths.Curve(null, easing, null);
						result.set(name, curve);
						return curve;
					}

					resolving.set(name, true);

					var curve:bh.paths.Curve.ICurve;
					if (def.operation != null) {
						curve = switch (def.operation) {
							case Multiply(names):
								new bh.paths.Curve.MultiplyCurve([for (n in names) resolveCurve(n)]);
							case Compose(outerName, innerName):
								new bh.paths.Curve.ComposeCurve(resolveCurve(outerName), resolveCurve(innerName));
							case Invert(curveName):
								new bh.paths.Curve.InvertCurve(resolveCurve(curveName));
							case Scale(curveName, factor):
								new bh.paths.Curve.ScaleCurve(resolveCurve(curveName), resolveAsNumber(factor));
						};
					} else {
						var resolvedPoints:Null<Array<bh.paths.Curve.CurvePoint>> = null;
						if (def.points != null) {
							resolvedPoints = [];
							for (p in def.points) {
								resolvedPoints.push({time: resolveAsNumber(p.time), value: resolveAsNumber(p.value)});
							}
						}
						var resolvedSegments:Null<Array<bh.paths.Curve.CurveSegment>> = null;
						if (def.segments != null) {
							resolvedSegments = [];
							for (s in def.segments) {
								resolvedSegments.push({
									timeStart: resolveAsNumber(s.timeStart),
									timeEnd: resolveAsNumber(s.timeEnd),
									easing: s.easing,
									valueStart: resolveAsNumber(s.valueStart),
									valueEnd: resolveAsNumber(s.valueEnd)
								});
							}
						}
						curve = new bh.paths.Curve(resolvedPoints, def.easing, resolvedSegments);
					}

					resolving.remove(name);
					result.set(name, curve);
					return curve;
				};

				for (name => _ in curvesDef) resolveCurve(name);
				return result;
			default:
				throw builderErrorAt(node, 'curves is of unexpected type ' + node.type);
		}
	}

	public function getCurve(name:String):bh.paths.Curve.ICurve {
		var curves = getCurves();
		var curve = curves.get(name);
		if (curve == null) {
			var easing = MacroManimParser.tryMatchEasingName(name);
			if (easing == null)
				throw builderError('curve not found: $name');
			curve = new bh.paths.Curve(null, easing, null);
			curves.set(name, curve);
		}
		return curve;
	}

	function resolveParticleCurveRef(ref:MultiAnimParser.ParticleCurveRef):bh.paths.Curve.ICurve {
		if (ref.inlineEasing != null)
			return new bh.paths.Curve(null, ref.inlineEasing, null);
		if (ref.curveName != null) {
			var curves = getCurves();
			var curve = curves.get(ref.curveName);
			if (curve == null) {
				var easing = MacroManimParser.tryMatchEasingName(ref.curveName);
				if (easing == null)
					throw builderError('curve not found: ' + ref.curveName);
				curve = new bh.paths.Curve(null, easing, null);
				curves.set(ref.curveName, curve);
			}
			return curve;
		}
		throw builderError('curve reference must have either curveName or inlineEasing');
	}

	// ===================== Autotile =====================

	/**
	 * Build a TileGroup from an autotile definition over a grid.
	 * @param name The name of the autotile definition in the .manim file
	 * @param grid `grid[y][x]`, any non-zero value = terrain present
	 * @param where only the positions set in it are drawn, in the format's own positions (corners
	 *   for `corner`, `where[cy][cx]` for the corner at the top-left of cell (cx, cy); cells
	 *   otherwise); the indices still come from the whole grid. Null draws every position.
	 * @param x0, y0 the map cell `grid[0][0]` (and `where[0][0]`) stands for: tiles are placed, and
	 *   of several the one by position picked, at (x + x0, y + y0), so a map draws one chunk of itself
	 *   from grids over that chunk alone. 0 by default.
	 * @return h2d.TileGroup in cell space: cell (x, y) covers (x * tileSize, y * tileSize).
	 *   cross/blob47 draw one tile per filled cell. corner draws one tile per grid corner, offset by
	 *   half a tile, so its tiles extend half a tile past the grid edge. An index with several tiles
	 *   (`mapping: [15: 7 | 8 | 9]`) draws one of them by position, the same every time.
	 */
	public function buildAutotile(name:String, grid:Array<Array<Int>>, ?where:Array<Array<Int>>, x0 = 0, y0 = 0, ?on:bh.base.TileGrid):h2d.TileGroup {
		final at = getAutotileDef(name);
		final tiles = getAutotileTiles(name, at.node, at.def);
		final tileSize = resolveAsInteger(at.def.tileSize);
		final tileGroup = new h2d.TileGroup();
		// Off the square grid (`on`, a map's isometric or hex grid) a tile is put on its cell's or
		// corner's box as the grid puts a frame, half turned in its frame (`rot180`) as its mapping
		// says; a quarter turn of a diamond or a hex is not one, so a piece turned a quarter is an error
		// there (a hex64 mapping cannot say one; a tile map checks its autotiles before it draws)
		// a hex64 autotile built alone (no map) is laid on pointy hexes of its tileSize, odd rows pushed
		final cell:bh.base.TileGrid = on != null ? on : (at.def.format == AutotileFormat.Hex64 ? new bh.base.TileGrid(bh.base.TileGrid.TileGridKind.Hex, tileSize, tileSize) : bh.base.TileGrid.square(tileSize));
		final offGrid = cell.kind != bh.base.TileGrid.TileGridKind.Orthogonal;
		// A tile at (x, y), turned as its mapping says: turned about its frame's corner, so its origin
		// moves to the corner that ends up at the top left and the frame keeps its box
		function place(index:Int, px:Int, py:Int, x:Float, y:Float):Void {
			final variants = tiles[index];
			if (variants == null)
				return;
			final v = variants[bh.base.Autotile.variantAt(px, py, variants.length)];
			if (offGrid) {
				if ((v.rotation & 1) != 0)
					throw builderErrorAt(at.node, 'autotile "$name": index $index turns a piece a quarter (rot90, rot270), which is on the square grid; it is laid on the '
						+ cell.kind + ' grid, where flipX, flipY and rot180 are', "autotile_turn");
				final drawn = turnedTile(name, v);
				if (at.def.format == AutotileFormat.Corner)
					tileGroup.add(cell.frameLeft(cell.cornerX(px, py), v.width, cell.tileWidth), cell.frameTop(cell.cornerY(px, py), v.height, cell.tileHeight),
						drawn);
				else
					tileGroup.add(cell.frameX(px, py, v.width), cell.frameY(px, py, v.height), drawn);
				return;
			}
			switch v.rotation {
				case 0: tileGroup.add(x, y, v.tile);
				case 1: tileGroup.addTransform(x + v.height, y, 1, 1, Math.PI / 2, v.tile);
				case 2: tileGroup.addTransform(x + v.width, y + v.height, 1, 1, Math.PI, v.tile);
				default: tileGroup.addTransform(x, y + v.width, 1, 1, -Math.PI / 2, v.tile);
			}
		}
		// With a `where`, only its extent is walked: it may be sparse (empty rows, rows that stop
		// short), which is how a map draws one chunk of itself
		switch at.def.format {
			case Corner:
				final half = Std.int(tileSize / 2);
				final rows = where != null ? where.length : grid.length + 1;
				final fullWidth = bh.base.Autotile.gridWidth(grid) + 1;
				for (cy in 0...rows) {
					final cols = where != null ? where[cy].length : fullWidth;
					for (cx in 0...cols) {
						if (where != null && where[cy][cx] == 0)
							continue;
						final index = bh.base.Autotile.getCornerIndex(grid, cx, cy);
						if (index == 0)
							continue; // no filled cell around this corner
						place(index, cx + x0, cy + y0, (cx + x0) * tileSize - half, (cy + y0) * tileSize - half);
					}
				}
			case Hex64:
				final rows = where != null ? where.length : grid.length;
				for (y in 0...rows) {
					final cols = where != null ? where[y].length : (y < grid.length ? grid[y].length : 0);
					for (x in 0...cols) {
						if (where != null && where[y][x] == 0)
							continue;
						if (!bh.base.Autotile.isFilled(grid, x, y))
							continue;
						place(bh.base.Autotile.getHexIndex(grid, x, y, cell, x0, y0), x + x0, y + y0, 0, 0);
					}
				}
			case Cross | Blob47 | Connect16:
				final format = at.def.format;
				final rows = where != null ? where.length : grid.length;
				for (y in 0...rows) {
					final cols = where != null ? where[y].length : (y < grid.length ? grid[y].length : 0);
					for (x in 0...cols) {
						if (where != null && where[y][x] == 0)
							continue;
						if (!bh.base.Autotile.isFilled(grid, x, y))
							continue;
						final index = switch format {
							case Cross: bh.base.Autotile.getCrossIndex(bh.base.Autotile.getNeighborMask8(grid, x, y));
							// a line: the sides it joins, N 1, E 2, S 4, W 8
							case Connect16: bh.base.Autotile.getConnect16Index(grid, x, y);
							default: bh.base.Autotile.getBlob47Index(bh.base.Autotile.getNeighborMask8(grid, x, y));
						};
						place(index, x + x0, y + y0, (x + x0) * tileSize, (y + y0) * tileSize);
					}
				}
		}
		return tileGroup;
	}

	/**
	 * Resolved tile for one autotile index (after mapping and blob47 fallback) — the same tile
	 * `buildAutotile` places at position (x, y), or the first of several when no position is given,
	 * flipped and turned as its mapping says, as `generated(autotile(name, index))` draws it: half
	 * round (`rot180`) by both flips, in its frame; a quarter turn (`rot90`, `rot270`) a tile of the
	 * autotile's page of turned sources, flipped (a tile cannot turn its picture a quarter; the page
	 * holds each source turned a quarter clockwise once, and every other quarter turn is that copy
	 * flipped). `getAutotileRotation` says the turn `buildAutotile` gives the tile.
	 * Corner index 0 (no filled cell) returns a transparent tile unless the source provides one.
	 */
	public function getAutotileTile(name:String, index:Int, x = 0, y = 0):h2d.Tile {
		final at = getAutotileDef(name);
		final placed = autotilePlacement(name, at, index, x, y);
		if (placed != null)
			return turnedTile(name, placed);
		final tileSize = resolveAsInteger(at.def.tileSize);
		return h2d.Tile.fromColor(0, tileSize, tileSize, 0.0);
	}

	/**
	 * A placed tile as its mapping turns it, in its frame: as it is placed (its flips in it) when not
	 * turned; half round by both flips of its source; a quarter turn its source's tile on the
	 * autotile's page, flipped. Made the first time and kept.
	 */
	function turnedTile(name:String, placed:AutotileTile):h2d.Tile {
		final rotation = placed.rotation;
		if (rotation == 0)
			return placed.tile;
		final made = placed.turned;
		if (made != null)
			return made;
		final flipX = (placed.transform & bh.base.Autotile.FLIP_X) != 0;
		final flipY = (placed.transform & bh.base.Autotile.FLIP_Y) != 0;
		final turned = if (rotation == 2) {
			// half round is both flips: the source flipped the other way on each axis
			mirroredInFrame(placed.source, !flipX, !flipY, placed.width, placed.height);
		} else {
			// turned clockwise once on the page (C); the mapping's flips, then its turn, are C flipped:
			// rot90 after flipX is C flipped vertically, after flipY C flipped across; rot270 is C
			// flipped both ways, so after flipX C flipped across, after flipY C flipped vertically
			final quarter = autotileTurnPage(name).get(placed.sourceIndex);
			if (quarter == null)
				throw builderError('autotile "$name": source tile ' + placed.sourceIndex + ' is not on its page of turned tiles', "autotile_turn");
			final clockwise = rotation == 1;
			mirroredInFrame(quarter, clockwise ? flipY : !flipY, clockwise ? flipX : !flipX, placed.height, placed.width);
		}
		placed.turned = turned;
		return turned;
	}

	/**
	 * A tile mirrored in its frame (`fw` by `fh`): flipped, its place in the frame mirrored, so a
	 * trimmed frame's picture goes to the other side of it and a whole one stays where it is (Heaps'
	 * flips mirror a tile about its origin, moving `dx`/`dy` a tile back). A clone; the tile itself
	 * when neither flip is asked for.
	 */
	static function mirroredInFrame(tile:h2d.Tile, flipX:Bool, flipY:Bool, fw:Float, fh:Float):h2d.Tile {
		if (!flipX && !flipY)
			return tile;
		final placed = tile.clone();
		if (flipX) placed.flipX();
		if (flipY) placed.flipY();
		placed.dx = flipX ? fw - tile.dx - tile.width : tile.dx;
		placed.dy = flipY ? fh - tile.dy - tile.height : tile.dy;
		return placed;
	}

	// An autotile's page of turned sources (`autotileTurnPage`), made the first time a tile it turns
	// a quarter is asked for
	var autotileTurnPages:Map<String, AutotileTurnPage> = [];

	/** The widest and highest a page of turned sources is; more sources go on another page. **/
	static inline final TURN_PAGE_MAX = 2048;

	/**
	 * Every source an autotile turns a quarter (`rot90`, `rot270`, with or without flips), each drawn
	 * once turned a quarter clockwise, on one texture shared by them (more when they do not fit in
	 * `TURN_PAGE_MAX`): their trimmed pictures in rows a pixel apart, the texture's size worked out
	 * from them. A source's tile on it is placed in its turned frame (the frame square, so its size
	 * stays). Drawn again if the GPU loses it (`realloc`).
	 */
	function autotileTurnPage(name:String):AutotileTurnPage {
		final made = autotileTurnPages.get(name);
		if (made != null)
			return made;
		final at = getAutotileDef(name);
		final tiles = getAutotileTiles(name, at.node, at.def);
		final sources:Array<AutotileTile> = [];
		final seen:Map<Int, Bool> = [];
		for (variants in tiles)
			if (variants != null)
				for (v in variants)
					if ((v.rotation & 1) != 0 && !seen.exists(v.sourceIndex)) {
						seen.set(v.sourceIndex, true);
						sources.push(v);
					}
		final page:AutotileTurnPage = [];
		autotileTurnPages.set(name, page);
		if (sources.length == 0)
			return page;
		// a slot is the source's picture turned: its height across, its width down
		final gap = 1;
		final slotW = [for (s in sources) Math.ceil(s.source.height)];
		final slotH = [for (s in sources) Math.ceil(s.source.width)];
		var widest = 0;
		for (w in slotW)
			if (w > widest) widest = w;
		// as many columns of the widest slot as rows, near enough: a square of them when they are alike
		final columns = Math.ceil(Math.sqrt(sources.length));
		final pageW = Std.int(Math.min(TURN_PAGE_MAX, columns * (widest + gap) - gap));
		// laid in rows, left to right; a row too low for the page starts the next page
		final slotPage:Array<Int> = [];
		final slotX:Array<Int> = [];
		final slotY:Array<Int> = [];
		final pageH:Array<Int> = [];
		var x = 0, y = 0, rowH = 0;
		for (k in 0...sources.length) {
			if (x > 0 && x + slotW[k] > pageW) {
				x = 0;
				y += rowH + gap;
				rowH = 0;
			}
			if (y > 0 && y + slotH[k] > TURN_PAGE_MAX) {
				pageH.push(y - gap);
				x = 0;
				y = 0;
				rowH = 0;
			}
			slotPage.push(pageH.length);
			slotX.push(x);
			slotY.push(y);
			x += slotW[k] + gap;
			if (slotH[k] > rowH) rowH = slotH[k];
		}
		pageH.push(y + rowH);
		for (p in 0...pageH.length) {
			final texture = new h3d.mat.Texture(pageW, pageH[p], [Target]);
			texture.filter = sources[slotPage.indexOf(p)].source.getTexture().filter;
			// a group a source texture: the sources may come from several files
			function paint():Void {
				texture.clear(0, 0);
				final groups:Array<h2d.TileGroup> = [];
				for (k in 0...sources.length) {
					if (slotPage[k] != p)
						continue;
					final s = sources[k].source;
					var group:Null<h2d.TileGroup> = null;
					for (g in groups)
						if (g.tile.getTexture() == s.getTexture()) group = g;
					if (group == null) {
						group = new h2d.TileGroup(s);
						groups.push(group);
					}
					// turned clockwise about (ox, oy): the picture's (a, b) goes to (ox - dy - b, oy + dx + a),
					// which puts it in its slot
					group.addTransform(slotX[k] + s.dy + s.height, slotY[k] - s.dx, 1, 1, Math.PI / 2, s);
				}
				for (g in groups) {
					g.drawTo(texture);
					g.clear();
				}
			}
			paint();
			texture.realloc = paint;
			final whole = h2d.Tile.fromTexture(texture);
			for (k in 0...sources.length)
				if (slotPage[k] == p) {
					final v = sources[k];
					final s = v.source;
					// in the turned frame (square, as wide as the frame): a point (px, py) of the frame goes to
					// (w - py, px), so the picture's corner (dx, dy) to (w - dy - height, dx)
					page.set(v.sourceIndex, whole.sub(slotX[k], slotY[k], slotW[k], slotH[k], v.width - s.dy - s.height, s.dx));
				}
		}
		return page;
	}

	/**
	 * The piece `buildAutotile` draws for an index at position (x, y), flipped and half turned
	 * (`rot180`) in its frame as its mapping says, a quarter turn not in it (`autotileTurnAt` says
	 * it), with its frame's size; null where it draws none (a corner format's 0). What a tile map draws
	 * tile by tile: off the square grid, and its cells and corners drawn by an autotile.
	 */
	public function autotileTileAt(name:String, index:Int, x:Int, y:Int):Null<bh.base.TileMap.MapFrame> {
		final placed = autotilePlacement(name, getAutotileDef(name), index, x, y);
		if (placed == null || placed.rotation != 2)
			return placed;
		final made = placed.piece;
		if (made != null)
			return made;
		final piece:bh.base.TileMap.MapFrame = {tile: turnedTile(name, placed), width: placed.width, height: placed.height};
		placed.piece = piece;
		return piece;
	}

	/** The quarter turn clockwise the piece `autotileTileAt` gives is to be drawn with: 1 or 3, or 0 for none (a half turn is in the piece). */
	public function autotileTurnAt(name:String, index:Int, x:Int, y:Int):Int {
		final placed = autotilePlacement(name, getAutotileDef(name), index, x, y);
		return placed == null || (placed.rotation & 1) == 0 ? 0 : placed.rotation;
	}

	/** Whether an autotile turns any piece a quarter (`rot90`, `rot270`): one drawn on the square grid only. */
	public function autotileTurnsAQuarter(name:String):Bool {
		final at = getAutotileDef(name);
		for (variants in getAutotileTiles(name, at.node, at.def))
			if (variants != null)
				for (v in variants)
					if ((v.rotation & 1) != 0)
						return true;
		return false;
	}

	/** Quarter turns clockwise `buildAutotile` gives the tile at position (x, y) of an index: 0 to 3. */
	public function getAutotileRotation(name:String, index:Int, x = 0, y = 0):Int {
		final placed = autotilePlacement(name, getAutotileDef(name), index, x, y);
		return placed == null ? 0 : placed.rotation;
	}

	function autotilePlacement(name:String, at:{node:Node, def:AutotileDef}, index:Int, x:Int, y:Int):Null<AutotileTile> {
		final tiles = getAutotileTiles(name, at.node, at.def);
		if (index < 0 || index >= tiles.length)
			throw builderErrorAt(at.node, 'autotile "$name": index $index is out of range for ' + autotileFormatName(at.def.format) + ' (0-' + (tiles.length - 1) + ')', "autotile_index");
		final variants = tiles[index];
		return variants == null ? null : variants[bh.base.Autotile.variantAt(x, y, variants.length)];
	}

	/**
		Whether an autotile has a piece of its own for an index: false where `allowPartialMapping` draws
		the closest mapped tile in its place (a fallback, standing in for art the sheet has not), and
		for an index out of range; a corner format's 0, drawn as nothing, has. `missing_ref` for a
		name the file has not.
	**/
	public function autotileHasPiece(name:String, index:Int):Bool {
		final at = getAutotileDef(name);
		final tiles = getAutotileTiles(name, at.node, at.def);
		if (index < 0 || index >= tiles.length)
			return false;
		final drawn = autotileDrawnCache.get(name);
		return drawn == null || drawn[index] == index;
	}

	/** The format of an autotile of this file; `missing_ref` for a name it has not. */
	public function autotileFormat(name:String):AutotileFormat {
		return getAutotileDef(name).def.format;
	}

	/**
		An autotile's shapes by piece (`collide { }`), or null; `missing_ref` for a name the file has not.
		With `allowPartialMapping`, an index that draws another's tile and has no shape written for it
		has that index's shape: the shape goes with the piece drawn. One written for it stays.
	**/
	public function autotileCollide(name:String):Null<Map<Int, bh.multianim.MultiAnimParser.TileCollide>> {
		final at = getAutotileDef(name);
		final written = at.def.collide;
		if (written == null || at.def.allowPartialMapping != true)
			return written;
		final cached = autotileCollideCache.get(name);
		if (cached != null)
			return cached;
		getAutotileTiles(name, at.node, at.def);
		final shapes = written.copy();
		final drawn = autotileDrawnCache.get(name);
		if (drawn != null)
			for (i in 0...drawn.length) {
				if (drawn[i] == i || written.exists(i))
					continue;
				final shape = written.get(drawn[i]);
				if (shape != null)
					shapes.set(i, shape);
			}
		autotileCollideCache.set(name, shapes);
		return shapes;
	}

	function getAutotileDef(name:String):{node:Node, def:AutotileDef} {
		final node = multiParserResult.nodes.get(name);
		if (node == null)
			throw builderError('autotile "$name" not found', "missing_ref");
		return switch node.type {
			case AUTOTILE(def): {node: node, def: def};
			default: throw builderErrorAt(node, '"$name" is not an autotile definition');
		};
	}

	// ===================== Tilesets and tile maps =====================

	public function getTilesetDef(name:String):{node:Node, def:TilesetDef} {
		final node = multiParserResult.nodes.get(name);
		if (node == null)
			throw builderError('tileset "$name" not found', "missing_ref");
		return switch node.type {
			case TILESET(def): {node: node, def: def};
			default: throw builderErrorAt(node, '"$name" is not a tileset definition');
		};
	}

	public function getTilemapDef(name:String):{node:Node, def:TilemapDef} {
		final node = multiParserResult.nodes.get(name);
		if (node == null)
			throw builderError('tilemap "$name" not found', "missing_ref");
		return switch node.type {
			case TILEMAP(def): {node: node, def: def};
			default: throw builderErrorAt(node, '"$name" is not a tilemap definition');
		};
	}

	public function getProgrammable3DDef(name:String):{node:Node, def:Programmable3DDef} {
		final node = multiParserResult.nodes.get(name);
		if (node == null)
			throw builderError('programmable3d "$name" not found', "missing_ref");
		return switch node.type {
			case PROGRAMMABLE3D(def): {node: node, def: def};
			default: throw builderErrorAt(node, '"$name" is not a programmable3d');
		};
	}

	/**
	 * Builds `#name programmable3d(…) { … }` of this file: its model made through the loader
	 * (`ResourceLoader.loadModel`), with what the block says of it for these parameters. The result is
	 * an `h3d.scene.Object` to add to a 3D scene; `setParameter` on it reads the block again.
	 */
	public function buildProgrammable3D(name:String, ?parameters:Map<String, Dynamic>):Programmable3D {
		final found = getProgrammable3DDef(name);
		// one that attaches itself, or another that attaches it, would be built for ever
		if (building3D.indexOf(name) >= 0)
			throw builderErrorAt(found.node, 'circular programmable3d reference: ' + building3D.concat([name]).join(" attaches "), "circular_reference");
		building3D.push(name);
		final built = try @:privateAccess new Programmable3D(this, name, found.node, found.def, parameters) catch (e:Dynamic) {
			building3D.pop();
			throw e;
		}
		building3D.pop();
		return built;
	}

	/**
	 * What a `model3d(…)` sizes `#name programmable3d(…) { … }` by: the box round it as its block builds it
	 * with no parameter given (each at what the block says it is when not given), in its own units. One
	 * block is one size so, whatever parameters an element gives it. Measured once for a block. Null
	 * when the block cannot be built with none given: it is then measured as it stands.
	 */
	public function measureProgrammable3D(name:String):Null<h3d.col.Bounds> {
		final found = getProgrammable3DDef(name);
		final kept = measured3D.get(name);
		if (kept != null && kept.def == found.def)
			return kept.box;
		var box:Null<h3d.col.Bounds> = null;
		try {
			final made = buildProgrammable3D(name);
			box = Programmable3D.boxOf(made);
			made.dispose();
		} catch (e:Dynamic) {}
		measured3D.set(name, {def: found.def, box: box});
		return box;
	}

	/**
	 * Many of `#name programmable3d(…) { … }`, drawn together (`Many3D`): its model and materials as
	 * the block has them for these parameters, stood wherever `add(x, y, z, turn, size)` says. For
	 * what a scene has hundreds of; what is each one's own (an animation, points, pins, the pointer)
	 * is not there.
	 */
	public function buildMany3D(name:String, ?parameters:Map<String, Dynamic>):Many3D {
		return Many3D.ofThing(buildProgrammable3D(name, parameters));
	}

	function getBlock3DDef(name:String, kind:Block3DKind, word:String):{node:Node, def:Block3DDef} {
		final node = multiParserResult.nodes.get(name);
		if (node == null)
			throw builderError('$word "$name" not found', "missing_ref");
		return switch node.type {
			case BLOCK3D(k, def) if (k == kind): {node: node, def: def};
			default: throw builderErrorAt(node, '"$name" is not a $word');
		};
	}

	/**
	 * Builds `#name look(…) { … }` of this file: the sun and its shadow, the light from everywhere else,
	 * the background and fog. `applyTo(scene)` puts it on a Heaps scene; `setParameter` reads the block again.
	 */
	public function buildLook3D(name:String, ?parameters:Map<String, Dynamic>):Look3D {
		final found = getBlock3DDef(name, B3Look, "look");
		return @:privateAccess new Look3D(this, name, found.node, found.def, parameters);
	}

	/**
	 * Builds `#name camera(…) { … }` of this file: a camera rig with the block's numbers. A game gives it
	 * what it follows and calls `update(dt, camera)` every frame.
	 */
	public function buildCamera3D(name:String, ?parameters:Map<String, Dynamic>):CameraRig3D {
		final found = getBlock3DDef(name, B3Camera, "camera");
		return @:privateAccess new CameraRig3D(this, name, found.node, found.def, parameters);
	}

	/**
	 * Builds `#name scene(…) { … }` of this file: a look, a camera and things stood at places.
	 * `addTo(scene)` puts it in a Heaps scene; `bh.ui.View3D` shows one inside a 2D screen.
	 */
	public function buildScene3D(name:String, ?parameters:Map<String, Dynamic>):Scene3D {
		final found = getBlock3DDef(name, B3Scene, "scene");
		return @:privateAccess new Scene3D(this, name, found.node, found.def, parameters);
	}

	public function getParticles3DDef(name:String):{node:Node, def:Particles3DDef} {
		final node = multiParserResult.nodes.get(name);
		if (node == null)
			throw builderError('particles3d "$name" not found', "missing_ref");
		return switch node.type {
			case PARTICLES3D(def): {node: node, def: def};
			default: throw builderErrorAt(node, '"$name" is not a particles3d');
		};
	}

	/**
	 * Builds `#name particles3d { … }` of this file: pieces that face the camera, to add to a 3D scene
	 * or to a point of a thing. They are born while it is in a scene and `emitting`.
	 */
	public function buildParticles3D(name:String):Particles3D {
		final found = getParticles3DDef(name);
		return @:privateAccess new Particles3D(this, name, found.node, found.def);
	}

	/**
	 * Builds `#name tilemap { … }` of this file: terrains, levels, cell layers, shadows, and its
	 * decor built as any element is, into the map's sorted actors' layer.
	 */
	public function buildTilemap(name:String):bh.base.TileMap {
		final tm = getTilemapDef(name);
		final parts = tilemapParts(name, tm.node, tm.def);
		// what the map finds reading its rows (an object of several cells outside it, two of them
		// over one cell) is said where the map is written
		final map = try new bh.base.TileMap(name, sourceName, tm.def, parts.tileset, parts.tiles) catch (e:BuilderError)
			throw builderErrorAt(tm.node, e.message, e.code);
		map.setDecor(buildTilemapDecor(tm.node));
		return map;
	}

	/**
	 * Reads a map built from this file again (a hot reload): its rows, tileset and decor; the actors
	 * stay. A map already read from this builder's parse (built by it, or refreshed already) is left
	 * as it is, its changes with it: there is nothing new to read. A fill has no rows to read: it is
	 * made again of its terrain and size from the tileset as it is now.
	 */
	public function refreshTilemap(map:bh.base.TileMap):Void {
		if (map.sourceDef.fill == true) {
			refreshTilemapFill(map);
			return;
		}
		if (map.sourceDef.rows == true) {
			refreshTilemapRows(map);
			return;
		}
		final tm = getTilemapDef(map.mapName);
		if (map.sourceDef == tm.def)
			return;
		final parts = tilemapParts(map.mapName, tm.node, tm.def);
		try map.setSource(tm.def, parts.tileset, parts.tiles) catch (e:BuilderError)
			throw builderErrorAt(tm.node, e.message, e.code);
		map.setDecor(buildTilemapDecor(tm.node));
	}

	/**
	 * A fill read again (a hot reload of its file): made again from the tileset as this builder has it,
	 * of the terrain and size it has now. A fill already made from that tileset (built by this builder:
	 * a screen loaded again) is left as it is, its changes with it.
	 */
	function refreshTilemapFill(map:bh.base.TileMap):Void {
		map.filledBy = this;
		final current = map.sourceDef;
		if (importedBuilder(current.tilesetImport).getTilesetDef(current.tileset).def == map.tileset)
			return;
		final def = tilemapFillDef(current.tileset, current.tilesetImport, current.legend.get(FILL_CELL) ?? "", current.width - 2,
			current.height - 2, null);
		final parts = tilemapParts(map.mapName, null, def);
		map.setSource(def, parts.tileset, parts.tiles);
	}

	/** The character a fill's terrain is written with in the rows it is made of (a space is its ring of none). */
	static inline final FILL_CELL = "x";

	/**
	 * `tilemap(fill(tileset, terrain: t, cols: c, rows: r))`: a map of a tileset of this file, or of the
	 * import `tilesetImport` names, made here: `cols` by `rows` cells of `terrain` in a ring of `none`,
	 * (cols + 2) by (rows + 2) cells, so the terrain's edges are drawn as a written map's are. Its cell
	 * (0, 0) is the ring's corner; the terrain starts a cell in. Checked as a written map is, said at
	 * `node` when given: a terrain the tileset has not (`tilemap_terrain`), a side below one cell
	 * (`tilemap_size`).
	 */
	public function buildTilemapFill(tileset:String, terrain:String, cols:Int, rows:Int, ?tilesetImport:String, ?node:Node):bh.base.TileMap {
		final def = tilemapFillDef(tileset, tilesetImport, terrain, cols, rows, node);
		final name = tilesetImport != null ? 'fill(external($tilesetImport), $tileset)' : 'fill($tileset)';
		final parts = tilemapParts(name, node, def);
		final map = new bh.base.TileMap(name, sourceName, def, parts.tileset, parts.tiles);
		map.filledBy = this;
		return map;
	}

	/**
	 * A map of a tileset of this file, or of the import `tilesetImport` names, made from rows code works
	 * out (a generated world): one character a cell, `legend` saying what each stands for, as a written
	 * map's `legend { }` and `terrain:` rows (`"." => "grass"`, `" " => "none"`, `"=" => "water + boardwalk"`).
	 * Flat, no layers. Checked as a written map is: rows of one length, at least one (`tilemap_size`), a
	 * character the legend has not (`tilemap_legend`), a terrain the tileset has not (`tilemap_terrain`).
	 * A hot reload makes it again of the same rows from the tileset as it is then (`setTerrain` changes
	 * made since are dropped, as a fill's are).
	 */
	public function buildTilemapRows(tileset:String, legend:Map<String, String>, rows:Array<String>, ?tilesetImport:String):bh.base.TileMap {
		final name = tilesetImport != null ? 'rows(external($tilesetImport), $tileset)' : 'rows($tileset)';
		if (rows.length == 0 || rows[0].length == 0)
			throw builderErrorAt(null, 'tilemap $name: no rows, or an empty first row: a map is 1 cell or more a side', "tilemap_size");
		final width = rows[0].length;
		final own:Map<String, String> = [];
		for (c => value in legend)
			own.set(c, [for (n in value.split("+")) StringTools.trim(n)].join("+"));
		checkGivenRows(null, 'tilemap $name', "", rows, width, rows.length, c -> own.exists(c), "is not in the legend");
		final def:TilemapDef = {
			tileset: tileset,
			tilesetImport: tilesetImport,
			width: width,
			height: rows.length,
			legend: own,
			terrain: rows.copy(),
			levels: [],
			levelLegend: new Map(),
			levelPlatforms: new Map(),
			layers: [],
			marks: [],
			rows: true,
		};
		final parts = tilemapParts(name, null, def);
		final map = new bh.base.TileMap(name, sourceName, def, parts.tileset, parts.tiles);
		map.filledBy = this;
		return map;
	}

	/**
	 * A written map (`#name tilemap`) made again of rows code works out, of any size (a generated
	 * world that still has the written map's rule layers): its tilesets (all of them), legend, levels
	 * legend and layers are the written map's, its `terrain:` rows (and `levels`, when given) are
	 * `rows`. A layer's rows become spaces the new size, so its rules place its cells and a cell
	 * written in it is not kept; a layer `on: corners` keeps no posts. Its marks and decor are left
	 * out: they are placed on the written rows. Checked as `buildTilemapRows` is (`tilemap_size`,
	 * `tilemap_legend`); levels a digit or a character of the levels legend, the size of the rows.
	 * A hot reload reads the written map again (its tilesets, legends, layers and their rules as the
	 * file has them then) and makes the map again of the same rows: changes made to its cells since
	 * are dropped, and a character of the rows the legend has no more fails the reload.
	 */
	public function buildTilemapAs(name:String, rows:Array<String>, ?levels:Array<String>):bh.base.TileMap {
		final tm = getTilemapDef(name);
		final def = tilemapAsDef(name, tm.node, tm.def, rows, levels ?? []);
		final parts = tilemapParts(name, tm.node, def);
		final map = try new bh.base.TileMap(name, sourceName, def, parts.tileset, parts.tiles) catch (e:BuilderError)
			throw builderErrorAt(tm.node, e.message, e.code);
		map.filledBy = this;
		return map;
	}

	/**
	 * What `buildTilemapAs` makes its map of: the written map `written` with `rows` for its terrain,
	 * `levels` for its levels (none: flat), its layers' rows spaces of the new size and no marks. It
	 * remembers `written` (`madeAs`), so a reload knows the parse it was made from.
	 */
	function tilemapAsDef(name:String, node:Node, written:TilemapDef, rows:Array<String>, levels:Array<String>):TilemapDef {
		final what = 'tilemap $name made of rows';
		if (rows.length == 0 || rows[0].length == 0)
			throw builderErrorAt(node, '$what: no rows, or an empty first row: a map is 1 cell or more a side', "tilemap_size");
		final width = rows[0].length;
		final height = rows.length;
		checkGivenRows(node, what, "terrain ", rows, width, height, c -> written.legend.exists(c), "is not in the legend");
		if (levels.length > 0)
			checkGivenRows(node, what, "levels ", levels, width, height, c -> (c >= "0" && c <= "9") || written.levelLegend.exists(c),
				"is not a level (a digit, or a character of the levels legend)");
		function blank(w:Int, h:Int)
			return [for (_ in 0...h) StringTools.lpad("", " ", w)];
		// the written map's fields, whatever they are: one added later comes along
		final def:TilemapDef = cast Reflect.copy(written);
		def.width = width;
		def.height = height;
		def.terrain = rows.copy();
		def.levels = levels.copy();
		def.layers = [
			for (l in written.layers) {
				final layer:TilemapLayerDef = cast Reflect.copy(l);
				layer.rows = l.on == "corners" ? blank(width + 1, height + 1) : blank(width, height);
				layer;
			}
		];
		def.marks = [];
		def.rows = true;
		def.madeAs = written;
		return def;
	}

	/**
	 * Rows code gave, checked as a written map's are: `lines` is `height` rows of `width` characters,
	 * each one `ok` takes. `kind` names the rows in the message when a map has several ("levels ").
	 */
	function checkGivenRows(node:Null<Node>, what:String, kind:String, lines:Array<String>, width:Int, height:Int, ok:String->Bool, says:String):Void {
		if (lines.length != height)
			throw builderErrorAt(node, '$what: ' + kind + 'has ' + lines.length + ' rows, the terrain $height', "tilemap_size");
		for (y in 0...height) {
			final row = lines[y];
			if (row.length != width)
				throw builderErrorAt(node, '$what: ' + kind + 'row ' + (y + 1) + ' is ' + row.length + ' cells, the first $width', "tilemap_size");
			for (x in 0...width)
				if (!ok(row.charAt(x)))
					throw builderErrorAt(node, '$what: ' + kind + '"' + row.charAt(x) + '" at column ' + (x + 1) + ', row ' + (y + 1) + ' $says',
						"tilemap_legend");
		}
	}

	/**
	 * A map made from rows code gave read again by a hot reload, of the same rows. One made as a
	 * written map (`buildTilemapAs`) reads that map again from this builder's parse, with everything
	 * the file changed in it; one already made from this parse (built by this builder: a screen
	 * loaded again) is left as it is, its changes with it. One of `buildTilemapRows` takes the
	 * tileset as this builder has it.
	 */
	function refreshTilemapRows(map:bh.base.TileMap):Void {
		map.filledBy = this;
		final current = map.sourceDef;
		final madeAs = current.madeAs;
		if (madeAs != null) {
			final tm = getTilemapDef(map.mapName);
			if (tm.def == madeAs)
				return;
			final def = tilemapAsDef(map.mapName, tm.node, tm.def, current.terrain, current.levels);
			final parts = tilemapParts(map.mapName, tm.node, def);
			try map.setSource(def, parts.tileset, parts.tiles) catch (e:BuilderError)
				throw builderErrorAt(tm.node, e.message, e.code);
			return;
		}
		if (importedBuilder(current.tilesetImport).getTilesetDef(current.tileset).def == map.tileset)
			return;
		final parts = tilemapParts(map.mapName, null, current);
		map.setSource(current, parts.tileset, parts.tiles);
	}

	/**
	 * A fill made again for new values of its terrain and size (a parameter of its programmable changed):
	 * drawn again as its chunks are next in view. The same values leave it as it is, changes the game
	 * made to its cells with it.
	 */
	public function refillTilemap(map:bh.base.TileMap, terrain:String, cols:Int, rows:Int, ?node:Node):Void {
		// A hot reload made it again from the reloaded file: made again from there (the result that
		// placed it, or a codegen factory, may still hold this, the builder from before)
		final filledBy = map.filledBy;
		if (filledBy != null && filledBy != this) {
			filledBy.refillTilemap(map, terrain, cols, rows, node);
			return;
		}
		final current = map.sourceDef;
		if (current.fill != true)
			throw builderErrorAt(node, 'tilemap ' + map.mapName + ' is not a fill: tilemap(fill(…)) makes one', "tilemap_fill");
		if (current.width == cols + 2 && current.height == rows + 2 && current.legend.get(FILL_CELL) == terrain)
			return;
		final def = tilemapFillDef(current.tileset, current.tilesetImport, terrain, cols, rows, node);
		final parts = tilemapParts(map.mapName, node, def);
		map.setSource(def, parts.tileset, parts.tiles);
	}

	/** The rows a fill is made of: a ring of none, the terrain inside it. */
	function tilemapFillDef(tileset:String, tilesetImport:Null<String>, terrain:String, cols:Int, rows:Int, node:Null<Node>):TilemapDef {
		final what = 'tilemap(fill(' + (tilesetImport != null ? 'external($tilesetImport), ' : "") + '$tileset, terrain: $terrain, cols: $cols, rows: $rows))';
		if (cols < 1 || rows < 1)
			throw builderErrorAt(node, '$what: a fill is 1 cell or more a side', "tilemap_size");
		final ts = try importedBuilder(tilesetImport, node).getTilesetDef(tileset).def catch (e:BuilderError)
			throw builderErrorAt(node, '$what: ' + e.message, e.code);
		final names = [for (t in ts.terrains) t.name];
		if (!names.contains(terrain))
			throw builderErrorAt(node, '$what: tileset $tileset has no terrain $terrain (' + (names.length > 0 ? names.join(", ") : "it has no terrain") + ')', "tilemap_terrain");
		final ring = StringTools.rpad("", " ", cols + 2);
		final inside = " " + StringTools.rpad("", FILL_CELL, cols) + " ";
		return {
			tileset: tileset,
			tilesetImport: tilesetImport,
			width: cols + 2,
			height: rows + 2,
			legend: [FILL_CELL => terrain, " " => "none"],
			terrain: [for (cy in 0...rows + 2) cy == 0 || cy == rows + 1 ? ring : inside],
			levels: [],
			levelLegend: new Map(),
			levelPlatforms: new Map(),
			layers: [],
			marks: [],
			fill: true,
		};
	}

	/**
	 * A `model3d(…)` made for code that builds one itself (generated code does): a `bh.ui.ModelView3D` showing
	 * a model, a `programmable3d` of this file (or of an import: `shown.externalRef`) or a shape, at the size
	 * its settings give.
	 */
	public function buildModel3D(shown:bh.ui.ModelView3D.Model3DShown, settings:bh.ui.ModelView3D.Model3DSettings, ?node:Node):bh.ui.ModelView3D {
		final view = new bh.ui.ModelView3D();
		setModel3D(view, shown, settings, node);
		return view;
	}

	/**
	 * A `model3d(…)`'s values put on its view. What is shown is made when it is another file, block or
	 * shape than the one shown; a `programmable3d` still the same is given its parameters in place. The
	 * picture is sized again only when the thing is another one or `size`, `pixelsPerUnit`, `pad` or `center` is:
	 * a `programmable3d` by its block as built with no parameter given (`measureProgrammable3D`), so its
	 * parameters never change its size on the screen; they only make its picture larger when it needs room.
	 */
	public function setModel3D(view:bh.ui.ModelView3D, shown:bh.ui.ModelView3D.Model3DShown, settings:bh.ui.ModelView3D.Model3DSettings, ?node:Node):Void {
		final size = settings.size, unit = settings.pixelsPerUnit;
		final said = 'model3d(' + shown.name + ')';
		if (unit != null) {
			if (!(unit > 0))
				throw builderErrorAt(node, '$said: its pixelsPerUnit is the pixels one of its units is, more than 0, not $unit', "model3d");
		} else if (size == null)
			throw builderErrorAt(node, '$said needs its size in pixels (size: 96), or pixelsPerUnit: n for the pixels one of its units is', "model3d");
		else if (!(size > 0))
			throw builderErrorAt(node, '$said: its size is pixels, more than 0, not $size', "model3d");
		final padGiven = settings.pad;
		final pad:Float = padGiven != null ? padGiven : 2.0;
		if (!(pad >= 0))
			throw builderErrorAt(node, '$said: its pad is pixels of 0 or more, not $pad', "model3d");
		final speedGiven = settings.speed;
		final speed:Float = speedGiven != null ? speedGiven : 1.0;
		if (!(speed >= 0))
			throw builderErrorAt(node, '$said: its speed is 0 or more, not $speed', "model3d");

		var another = false;
		var measured:Null<h3d.col.Bounds> = null;
		switch shown.kind {
			case "model":
				if (shown.name == "")
					throw builderErrorAt(node, 'model3d needs the file of the model it shows: model3d("file.glb", size: 96)', "model3d");
				final key = "model:" + shown.name;
				if (view.thingKey != key) {
					// a file the loader cannot give is the element's error, whatever the loader throws
					final made = try resourceLoader.loadModel(shown.name).makeObject() catch (e:BuilderError) throw builderErrorAt(node, 'model3d: ' + e.message, e.code)
						catch (e:Dynamic) throw builderErrorAt(node, 'model3d: ' + Std.string(e), "model3d");
					view.setThing(made, key);
					another = true;
				}
			case "shape":
				final given = shown.sizes;
				final numbers:Array<Float> = given != null ? given : [];
				final why = Shapes3D.refused(shown.name, numbers);
				if (why != null)
					throw builderErrorAt(node, 'model3d: ' + why, "model3d");
				final key = "shape:" + shown.name + ":" + numbers.join(",");
				if (view.thingKey != key) {
					view.setThing(Shapes3D.make(shown.name, numbers), key);
					another = true;
				}
				final mesh = asMesh3D(view.thing);
				final tone = shown.color;
				if (mesh != null)
					mesh.material.color.setColor(0xFF000000 | (tone != null ? tone & 0xFFFFFF : 0xFFFFFF));
			case "thing":
				final ext = shown.externalRef;
				final from = importedBuilder(ext, node);
				final target = try from.getProgrammable3DDef(shown.name) catch (e:BuilderError) throw builderErrorAt(node, 'model3d: ' + e.message, e.code);
				final given = shown.args;
				final args:Map<String, Dynamic> = given != null ? given : new Map<String, Dynamic>();
				for (arg in args.keys())
					if (!target.def.parameters.exists(arg))
						throw builderErrorAt(node, 'model3d: ' + shown.name + ' has no parameter "$arg"', "model3d");
				final key = "thing:" + (ext != null ? ext + "." : "") + shown.name;
				final now = view.thingKey == key ? view.programmable : null;
				if (now != null) {
					final read = try now.setParameters(args) catch (e:BuilderError) throw builderErrorAt(node, 'model3d: ' + e.message, e.code);
					// (the same size on the screen: only room in its picture for what it holds now)
					if (read)
						view.makeRoom();
				} else {
					final made = try from.buildProgrammable3D(shown.name, args) catch (e:BuilderError) throw builderErrorAt(node, 'model3d: ' + e.message, e.code);
					view.setThing(made, key);
					another = true;
				}
				measured = from.measureProgrammable3D(shown.name);
			default:
				throw builderErrorAt(node, 'model3d: it shows a model, a thing or a shape, not "' + shown.kind + '"', "model3d");
		}

		final lookGiven = settings.look;
		// `look: none` is no look, as `sun: none` is no sun: a parameter can say either
		final lookName = lookGiven != null && lookGiven != "" && lookGiven != "none" ? lookGiven : null;
		if (lookName != view.lookKey) {
			final made = lookName != null ? (try buildLook3D(lookName) catch (e:BuilderError) throw builderErrorAt(node, 'model3d: look: ' + e.message, e.code)) : null;
			view.setLook(made, lookName);
		}
		final center = settings.center == true;
		if (another || view.fitted != bh.ui.ModelView3D.fitKey(size, unit, pad, center))
			view.fit(size, unit, pad, center, measured);
		view.pixelated = settings.pixels == true;
		view.speed = speed;
		final turn = settings.turn, tilt = settings.tilt, roll = settings.roll, pitch = settings.pitch;
		view.turn = turn != null ? turn : 0.0;
		view.tilt = tilt != null ? tilt : 0.0;
		view.roll = roll != null ? roll : 0.0;
		view.pitch = pitch != null ? pitch : 0.0;
	}

	@:nullSafety(Off) // Std.downcast on JavaScript, as giveItemProps
	public static function asModelView3D(view:Null<bh.ui.View3D>):Null<bh.ui.ModelView3D> {
		return view == null ? null : Std.downcast(view, bh.ui.ModelView3D);
	}

	@:nullSafety(Off) // Std.downcast on JavaScript, as giveItemProps
	static function asMesh3D(object:Null<h3d.scene.Object>):Null<h3d.scene.Mesh> {
		return object == null ? null : Std.downcast(object, h3d.scene.Mesh);
	}

	function setModel3DOf(view:bh.ui.ModelView3D, def:Model3DDef, node:Node):Void {
		final shown:bh.ui.ModelView3D.Model3DShown = switch def.what {
			case A3Model(file, _): {kind: "model", name: resolveAsString(file)};
			case A3Shape(kind, sizes, color):
				{kind: "shape", name: kind, sizes: [for (s in sizes) resolveAsNumber(s)], color: color != null ? resolveAsColorInteger(color) : null};
			case A3Thing(name, args, ext):
				final target = try importedBuilder(ext, node).getProgrammable3DDef(name) catch (e:BuilderError) throw builderErrorAt(node, 'model3d: ' + e.message, e.code);
				final values = new Map<String, Dynamic>();
				for (arg => value in args) {
					final argDef = target.def.parameters.get(arg);
					if (argDef == null)
						throw builderErrorAt(node, 'model3d: $name has no parameter "$arg"', "model3d");
					// worked out here, among the programmable's parameters, and given as plain values
					values.set(arg, resolveAsParameterType(value, argDef.type, node));
				}
				{kind: "thing", name: name, args: values, externalRef: ext};
		}
		inline function number(v:Null<ReferenceableValue>):Null<Float>
			return v != null ? resolveAsNumber(v) : null;
		final look = def.look, pixels = def.pixels, center = def.center;
		setModel3D(view, shown, {
			size: number(def.size),
			pixelsPerUnit: number(def.pixelsPerUnit),
			turn: def.turn != null ? resolveAsNumber(def.turn) : 0.0,
			tilt: def.tilt != null ? resolveAsNumber(def.tilt) : 0.0,
			roll: def.roll != null ? resolveAsNumber(def.roll) : 0.0,
			pitch: def.pitch != null ? resolveAsNumber(def.pitch) : 0.0,
			look: look != null ? resolveAsString(look) : null,
			pixels: pixels != null && resolveAsBool(pixels),
			pad: number(def.pad),
			center: center != null && resolveAsBool(center),
			speed: number(def.speed),
		}, node);
	}

	/**
	 * A `model3d(…)` whose values use the programmable's parameters, in an incremental build: set in
	 * place (`setModel3D`) when one of them changes, as a `view3d(…)` is.
	 */
	function trackModel3D(node:Node, view:bh.ui.ModelView3D, def:Model3DDef):Void {
		final ctx = incrementalContext;
		if (!incrementalMode || ctx == null)
			return;
		final names:Array<String> = [];
		for (v in Model3DTools.values(def))
			collectParamRefs(v, names);
		final refs:Array<String> = [];
		for (n in expandFinalAliases(names))
			if (ctx.hasParameter(n) && refs.indexOf(n) < 0)
				refs.push(n);
		if (refs.length == 0)
			return;
		final scope = indexedParams.copy();
		ctx.trackExpression(() -> {
			final live = scope.copy();
			for (k => v in indexedParams)
				live.set(k, v);
			final saved = indexedParams;
			indexedParams = live;
			try {
				setModel3DOf(view, def, node);
			} catch (e:Dynamic) {
				indexedParams = saved;
				throw e;
			}
			indexedParams = saved;
		}, refs, view);
	}

	/**
	 * A view's `interactive` lines are the result's (`BuilderResult.getInteractives`): when they are
	 * others than before on the view's own account (its scene swaps a thing, a thing's line starts to
	 * hold), the result's rebuild listeners run, as for a dynamicRef child that rebuilt, and a screen
	 * has the ones there now. The result is the one the view is a part of, wherever in it the view is
	 * built: in a `@switch` arm or a repeat's body (built with no tracking, the first time and each
	 * time again), in a staticRef's programmable (a build of its own, with no context), or in one of
	 * those in generated code, which has no context and gives what its instance runs.
	 */
	function tellOfView3D(view:bh.ui.View3D):Void {
		final link = linkContext();
		final ctx = link != null ? link : outerContext;
		if (ctx != null) {
			view.onInteractivesChanged = () -> @:privateAccess ctx.childRebuilt();
			return;
		}
		final relay = unlinkedRebuilt != null ? unlinkedRebuilt : outerRebuilt;
		if (relay != null)
			view.onInteractivesChanged = relay;
	}

	/**
	 * A `view3d(…)` made for code that builds one itself (generated code does): a `bh.ui.View3D` of
	 * `width` by `height` pixels showing the `scene` block `scene` of this file, or of the import
	 * `externalRef`. As the element with no `clear:`, nothing is drawn behind the scene but what its look
	 * gives (a `background`, a `sky`): `clear: false` is black behind it.
	 */
	public function buildView3D(scene:String, width:Int, height:Int, ?externalRef:String, speed:Float = 1.0, clear:Bool = true, ?node:Node):bh.ui.View3D {
		final view = new bh.ui.View3D(1, 1);
		setView3D(view, scene, width, height, externalRef, speed, clear, node);
		return view;
	}

	/**
	 * A `view3d(…)`'s values put on its view: another size resizes it, another scene's name shows that
	 * scene in place of the one shown, built from the file as it is now. The same values leave it as it
	 * is, the scene's own parameters and its camera's turn with it.
	 */
	public function setView3D(view:bh.ui.View3D, scene:String, width:Int, height:Int, ?externalRef:String, speed:Float = 1.0, clear:Bool = true, ?node:Node):Void {
		if (scene == "")
			throw builderErrorAt(node, 'view3d needs the scene it shows: view3d("name", width: w, height: h)', "view3d");
		if (width < 1 || height < 1)
			throw builderErrorAt(node, 'view3d("$scene"): its width and height are whole pixels of 1 or more, not $width by $height', "view3d");
		if (!(speed >= 0))
			throw builderErrorAt(node, 'view3d("$scene"): its speed is 0 or more, not $speed', "view3d");
		if (view.scene == null || view.sceneName != scene || view.sceneImport != externalRef || view.sceneBuilder != this) {
			final next = try importedBuilder(externalRef, node).buildScene3D(scene) catch (e:BuilderError) throw builderErrorAt(node, 'view3d: ' + e.message, e.code);
			view.showFrom(next, scene, externalRef, this);
		}
		view.resize(width, height);
		view.speed = speed;
		view.background = clear ? 0x00000000 : 0xFF000000;
	}

	function setView3DOf(view:bh.ui.View3D, def:View3DDef, node:Node):Void {
		final speed = def.speed;
		final clear = def.clear;
		setView3D(view, resolveAsString(def.scene), resolveAsInteger(def.width), resolveAsInteger(def.height), def.externalReference,
			speed != null ? resolveAsNumber(speed) : 1.0, clear == null || resolveAsBool(clear), node);
	}

	/**
	 * A `view3d(…)` whose values use the programmable's parameters, in an incremental build: set in
	 * place (`setView3D`) when one of them changes, as a fill is (`trackTilemapFill`).
	 */
	function trackView3D(node:Node, view:bh.ui.View3D, def:View3DDef):Void {
		final ctx = incrementalContext;
		if (!incrementalMode || ctx == null)
			return;
		final names:Array<String> = [];
		for (v in [def.scene, def.width, def.height, def.speed, def.clear])
			if (v != null)
				collectParamRefs(v, names);
		final refs:Array<String> = [];
		for (n in expandFinalAliases(names))
			if (ctx.hasParameter(n) && refs.indexOf(n) < 0)
				refs.push(n);
		if (refs.length == 0)
			return;
		final scope = indexedParams.copy();
		ctx.trackExpression(() -> {
			final live = scope.copy();
			for (k => v in indexedParams)
				live.set(k, v);
			final saved = indexedParams;
			indexedParams = live;
			try {
				setView3DOf(view, def, node);
			} catch (e:Dynamic) {
				indexedParams = saved;
				throw e;
			}
			indexedParams = saved;
		}, refs, view);
	}

	/**
	 * A fill whose terrain or size uses the programmable's parameters, in an incremental build: made
	 * again in place (`refillTilemap`) when one of them changes. A `@final` follows the parameters it
	 * uses; loop variables are fixed at build time, so a fill using only those and literals is left as
	 * built, as a staticRef is (`trackStaticRefRebuild`); codegen does the same.
	 */
	function trackTilemapFill(node:Node, map:bh.base.TileMap, terrain:ReferenceableValue, cols:ReferenceableValue, rows:ReferenceableValue):Void {
		final ctx = incrementalContext;
		if (!incrementalMode || ctx == null)
			return;
		final names:Array<String> = [];
		collectParamRefs(terrain, names);
		collectParamRefs(cols, names);
		collectParamRefs(rows, names);
		final refs:Array<String> = [];
		for (n in expandFinalAliases(names))
			if (ctx.hasParameter(n) && refs.indexOf(n) < 0)
				refs.push(n);
		if (refs.length == 0)
			return;
		// Loop variables and nested @finals are gone by the time a parameter changes: keep their
		// values from now, under the context's live parameters.
		final scope = indexedParams.copy();
		ctx.trackExpression(() -> {
			final live = scope.copy();
			for (k => v in indexedParams)
				live.set(k, v);
			final saved = indexedParams;
			indexedParams = live;
			try {
				refillTilemap(map, resolveAsString(terrain), resolveAsInteger(cols), resolveAsInteger(rows), node);
			} catch (e:Dynamic) {
				indexedParams = saved;
				throw e;
			}
			indexedParams = saved;
		}, refs, map);
	}

	/**
	 * The frames of a name in a sheet (an atlas2 file or inline block), each placed in its untrimmed
	 * frame (`TileMap.frameOf`: a trimmed atlas keeps its frames' places), or null when the sheet has
	 * no such name. A sheet that cannot be loaded is an error, as the loader says it.
	 */
	public function atlasFrames(sheet:String, name:String):Null<Array<bh.base.TileMap.MapFrame>> {
		final atlas:Null<IAtlas2> = getOrLoadSheet(sheet);
		if (atlas == null)
			throw builderError('sheet "$sheet" could not be loaded', "tilemap_sheet");
		final frames = atlas.getAnim(name);
		if (frames == null)
			return null;
		return [for (f in frames) if (f != null) bh.base.TileMap.frameOf(f)];
	}

	function buildTilemapDecor(node:Node):Array<h2d.Object> {
		final out:Array<h2d.Object> = [];
		// Each child built into a container at the map's origin: a repeatable makes its copies
		// there side by side, and every object made becomes an actor of its own, where it was put.
		final holder = new h2d.Object();
		for (child in node.children) {
			buildSingleNodeWithParams(child, node, new Map(), null, holder);
			while (holder.numChildren > 0) {
				final obj = holder.getChildAt(0);
				obj.remove();
				out.push(obj);
			}
		}
		return out;
	}

	/**
	 * The builder of a file this one imports (`import "file.manim" as "name"`), by its name; this
	 * builder when there is none. `node` is where an error is said, when there is one to name.
	 */
	public function importedBuilder(ext:Null<String>, ?node:Node):MultiAnimBuilder {
		if (ext == null)
			return this;
		final imported:Null<MultiAnimBuilder> = multiParserResult.imports.get(ext);
		if (imported == null) {
			final message = 'no import "$ext" (import "file.manim" as "$ext")';
			throw node != null ? builderErrorAt(node, message, "missing_ref") : builderError(message, "missing_ref");
		}
		return imported;
	}

	function tilemapParts(name:String, node:Null<Node>, def:TilemapDef):{tileset:TilesetDef, tiles:bh.base.TileMap.TileMapTiles} {
		final tsBuilder = importedBuilder(def.tilesetImport, node);
		final first = tsBuilder.getTilesetDef(def.tileset).def;
		final more = def.moreTilesets;
		final merged = more != null && more.length > 0 ? mergeTilesets(name, node, def, tsBuilder, first, more) : null;
		final ts = merged != null ? merged.tileset : first;
		// the builder and name an autotile of the tileset is drawn by (a merge may rename one two files share)
		function routeOf(autotileName:String):{builder:MultiAnimBuilder, name:String} {
			final r = merged != null ? merged.autotiles.get(autotileName) : null;
			return r != null ? r : {builder: tsBuilder, name: autotileName};
		}
		function sheetBuilder(sheet:String):MultiAnimBuilder {
			final b = merged != null ? merged.sheets.get(sheet) : null;
			return b != null ? b : tsBuilder;
		}
		function metadataBuilder(metadata:Map<String, ParsedSettingValue>):MultiAnimBuilder {
			if (merged != null)
				for (m in merged.metadata)
					if (m.metadata == metadata)
						return m.builder;
			return tsBuilder;
		}
		final tiles:bh.base.TileMap.TileMapTiles = {
			autotile: (autotileName, grid, where, x0, y0) -> {
				final r = routeOf(autotileName);
				r.builder.buildAutotile(r.name, grid, where, x0, y0);
			},
			autotileOn: (autotileName, grid, where, x0, y0, on) -> {
				final r = routeOf(autotileName);
				r.builder.buildAutotile(r.name, grid, where, x0, y0, on);
			},
			autotileTile: (autotileName, index, x, y) -> {
				final r = routeOf(autotileName);
				r.builder.autotileTileAt(r.name, index, x, y);
			},
			autotileTurn: (autotileName, index, x, y) -> {
				final r = routeOf(autotileName);
				r.builder.autotileTurnAt(r.name, index, x, y);
			},
			autotileTurnsAQuarter: autotileName -> {
				final r = routeOf(autotileName);
				r.builder.autotileTurnsAQuarter(r.name);
			},
			autotileFormat: autotileName -> {
				final r = routeOf(autotileName);
				r.builder.autotileFormat(r.name);
			},
			autotileCollide: autotileName -> {
				final r = routeOf(autotileName);
				r.builder.autotileCollide(r.name);
			},
			autotileHasPiece: (autotileName, index) -> {
				final r = routeOf(autotileName);
				r.builder.autotileHasPiece(r.name, index);
			},
			frames: (sheet, cell) -> sheetBuilder(sheet).atlasFrames(sheet, cell),
			// a layer's own sheet is the map's, written in this file
			layerFrames: (sheet, cell) -> atlasFrames(sheet, cell),
			metadata: metadata -> metadataBuilder(metadata).resolveMetadata(metadata),
		};
		checkTilemap(name, node, def, ts, tiles);
		// a hex64 sheet whose sides: are named for the other kind of hex reads every hex wrong
		final tsGrid = ts.grid;
		if (tsGrid != null && tsGrid.kind == "hex") {
			final kind = tsGrid.pointy == false ? "flat" : "pointy";
			final named = [for (t in ts.terrains) for (a in t.autotiles) a].concat([for (t in ts.transitions) for (a in t.autotiles) a]);
			for (a in named) {
				final r = routeOf(a);
				final sides = r.builder.getAutotileDef(r.name).def.hexSides;
				if (sides != null && sides != kind)
					throw builderErrorAt(node, 'tilemap $name: autotile ' + r.name + ' names the sides of a $sides hex (sides:), and tileset ' + def.tileset + ' is on $kind hexes', "tilemap_grid");
			}
			// a mouth is one side more of a hex64 index
			for (t in ts.terrains)
				if (t.mouth != null && t.mouth.length > 0)
					for (a in t.autotiles)
						if (tiles.autotileFormat(a) != AutotileFormat.Hex64)
							throw builderErrorAt(node, 'tilemap $name: terrain ' + t.name + ' has mouth:, which opens a side of a hex64 tile, and its autotile $a is not hex64', "tilemap_grid");
			// a hex has six sides: only a hex64 autotile reads them; the others read the cells around a
			// square one, two of which are no neighbours of a hex, and would pick their tiles by row
			function hexOnly(what:String, a:String, ?why:String):Void {
				final format = tiles.autotileFormat(a);
				if (format == AutotileFormat.Hex64)
					return;
				final formatAndReads = switch format {
					case Blob47: "blob47 format, which reads the 8 cells around a square cell";
					case Cross: "cross format, which reads the 8 cells around a square cell";
					case Corner: "corner format, which reads the 4 cells around a square grid's corner";
					case Connect16: "connect16 format, which reads a square cell's 4 sides";
					case Hex64: "";
				}
				final more = def.moreTilesets;
				final tsName = more != null && more.length > 0 ? def.tileset + ' + ' + [for (m in more) m.tileset].join(' + ') : def.tileset;
				throw builderErrorAt(node, 'tilemap $name: $what: autotile $a is of the $formatAndReads; tileset $tsName is on hex cells, whose 6 sides a hex64 autotile reads'
					+ (why != null ? why : ""), "tilemap_grid");
			}
			for (t in ts.terrains)
				for (a in t.autotiles)
					hexOnly('terrain ' + t.name, a);
			for (t in ts.transitions)
				for (a in t.autotiles)
					hexOnly('transition ' + t.from + ', ' + t.to, a);
			if (ts.edge != null)
				hexOnly('edge', ts.edge);
			for (terrain => edge in ts.edges)
				hexOnly('edge $terrain', edge);
			for (p in ts.platforms)
				if (p.edge != null)
					hexOnly('platform ' + p.name + ' edge', p.edge);
			for (c in ts.cells)
				if (c.autotile != null)
					hexOnly('cell ' + c.name, c.autotile, '; a cell is drawn by a connect16 autotile, so only on the square grid');
		}
		return {tileset: ts, tiles: tiles};
	}

	/**
		`tileset: plains, swamp`: one tileset made of several, for a map. Their ground terrains in order,
		each tileset's after the one before (drawn over it and counting as it, as a later terrain of one
		tileset does), then their overlays in order; their transitions, cells and `edge <terrain>:`
		outlines; the levels (rises, `edge:`, platforms, ramps, cuts, bridges, `lift:`) of the first.
		Every terrain and cell keeps its own tileset's sheet (`atlas`), every autotile, sheet and
		metadata its own file (an autotile two files name alike is renamed `tileset.autotile`). One grid:
		the same `tileSize`, `grid:` and `tileOffset:`; a name in two tilesets is an error
		(`tilemap_tilesets`).
	**/
	function mergeTilesets(name:String, node:Null<Node>, def:TilemapDef, firstBuilder:MultiAnimBuilder, first:TilesetDef,
			more:Array<TilemapTilesetRef>):{
		tileset:TilesetDef,
		autotiles:Map<String, {builder:MultiAnimBuilder, name:String}>,
		sheets:Map<String, MultiAnimBuilder>,
		metadata:Array<{metadata:Map<String, ParsedSettingValue>, builder:MultiAnimBuilder}>
	} {
		final what = 'tilemap $name';
		final sources:Array<{builder:MultiAnimBuilder, name:String, def:TilesetDef}> = [{builder: firstBuilder, name: def.tileset, def: first}];
		for (m in more) {
			final b = importedBuilder(m.tilesetImport, node);
			final d = try b.getTilesetDef(m.tileset).def catch (e:BuilderError)
				throw builderErrorAt(node, '$what: ' + e.message, e.code);
			sources.push({builder: b, name: m.tileset, def: d});
		}
		function gridWords(ts:TilesetDef):String {
			final g = ts.grid;
			final grid = g == null ? 'orthogonal' : g.kind + ' ' + g.width + 'x' + g.height
				+ (g.kind == "hex" ? (g.pointy == false ? ' flat' : ' pointy') + (g.odd == false ? ' even' : ' odd') + (g.side != null ? ' side ' + g.side : '') : '');
			return 'tileSize ' + ts.tileSize + ', grid ' + grid + ', tileOffset ' + (ts.tileOffsetX ?? 0) + ', ' + (ts.tileOffsetY ?? 0);
		}
		for (k in 1...sources.length) {
			final s = sources[k];
			if (gridWords(s.def) != gridWords(first))
				throw builderErrorAt(node, '$what: tilesets ' + def.tileset + ' and ' + s.name + ' lay their tiles on different grids ('
					+ gridWords(first) + '; ' + gridWords(s.def) + '): the tilesets of one map share its grid', "tilemap_tilesets");
		}
		final autotiles:Map<String, {builder:MultiAnimBuilder, name:String}> = [];
		// an autotile by the name the merged tileset knows it by: its own, unless another file has that name
		function routed(k:Int, autotile:String):String {
			final b = sources[k].builder;
			final known = autotiles.get(autotile);
			final taken = known != null ? known.builder != b || known.name != autotile : b != firstBuilder
				&& firstBuilder.multiParserResult.nodes.exists(autotile);
			if (!taken) {
				autotiles.set(autotile, {builder: b, name: autotile});
				return autotile;
			}
			final key = sources[k].name + '.' + autotile;
			autotiles.set(key, {builder: b, name: autotile});
			return key;
		}
		final sheets:Map<String, MultiAnimBuilder> = [];
		final metadata:Array<{metadata:Map<String, ParsedSettingValue>, builder:MultiAnimBuilder}> = [];
		final terrainOf:Map<String, String> = [];
		final cellOf:Map<String, String> = [];
		final grounds:Array<TilesetTerrainDef> = [];
		final overlays:Array<TilesetTerrainDef> = [];
		final transitions:Array<TilesetTransitionDef> = [];
		final cells:Array<TilesetCellDef> = [];
		final edges:Map<String, String> = [];
		for (k in 0...sources.length) {
			final s = sources[k];
			if (!sheets.exists(s.def.atlas))
				sheets.set(s.def.atlas, s.builder);
			for (t in s.def.terrains) {
				final other = terrainOf.get(t.name);
				if (other != null)
					throw builderErrorAt(node, '$what: terrain ' + t.name + ' is in tilesets $other and ' + s.name + ': a map\'s terrains are named once', "tilemap_tilesets");
				terrainOf.set(t.name, s.name);
				final copy:TilesetTerrainDef = cast Reflect.copy(t);
				copy.autotiles = [for (a in t.autotiles) routed(k, a)];
				if (copy.atlas == null)
					copy.atlas = s.def.atlas;
				metadata.push({metadata: t.metadata, builder: s.builder});
				(t.over == true ? overlays : grounds).push(copy);
			}
			for (t in s.def.transitions)
				transitions.push({from: t.from, to: t.to, autotiles: [for (a in t.autotiles) routed(k, a)], ignore: t.ignore});
			for (c in s.def.cells) {
				final other = cellOf.get(c.name);
				if (other != null)
					throw builderErrorAt(node, '$what: cell ' + c.name + ' is in tilesets $other and ' + s.name + ': a map\'s cells are named once', "tilemap_tilesets");
				cellOf.set(c.name, s.name);
				final copy:TilesetCellDef = cast Reflect.copy(c);
				final autotile = c.autotile;
				if (autotile != null)
					copy.autotile = routed(k, autotile);
				if (copy.atlas == null)
					copy.atlas = s.def.atlas;
				metadata.push({metadata: c.metadata, builder: s.builder});
				cells.push(copy);
			}
			for (terrain => edge in s.def.edges)
				edges.set(terrain, routed(k, edge));
		}
		if (overlays.length > bh.multianim.MultiAnimParser.TilemapLegendTools.MAX_OVERLAYS)
			throw builderErrorAt(node, '$what: its tilesets have ' + overlays.length + ' overlays (over: true), and a map draws at most '
				+ bh.multianim.MultiAnimParser.TilemapLegendTools.MAX_OVERLAYS, "tilemap_tilesets");
		// the levels are the first tileset's: its autotiles keep their names (no later one takes a name
		// of the first's file), and what is not routed is the first's
		return {
			tileset: {
				tileSize: first.tileSize,
				grid: first.grid,
				tileOffsetX: first.tileOffsetX,
				tileOffsetY: first.tileOffsetY,
				lift: first.lift,
				levelBlockW: first.levelBlockW,
				levelBlockH: first.levelBlockH,
				atlas: first.atlas,
				atlases: [for (s in sources) s.def.atlas],
				edge: first.edge,
				edges: edges,
				terrains: grounds.concat(overlays),
				transitions: transitions,
				rises: first.rises,
				platforms: first.platforms,
				cells: cells,
				ramps: first.ramps,
				cuts: first.cuts,
				bridges: first.bridges,
			},
			autotiles: autotiles,
			sheets: sheets,
			metadata: metadata,
		};
	}

	/** What the parse cannot know, since the tileset may be in another file: every name the map uses is there, and every rise has its cliff. */
	function checkTilemap(name:String, node:Null<Node>, def:TilemapDef, ts:TilesetDef, tiles:bh.base.TileMap.TileMapTiles):Void {
		// `layersOwn`: a layer's own sheet, found from the map's file
		function framesIn(sheet:String, cell:String, layersOwn = false):Null<Array<bh.base.TileMap.MapFrame>> {
			return try (layersOwn && tiles.layerFrames != null ? tiles.layerFrames(sheet, cell) : tiles.frames(sheet, cell)) catch (e:Dynamic)
				throw builderErrorAt(node, 'tilemap $name: sheet $sheet cannot be loaded: ' + Std.string(e), "tilemap_sheet");
		}
		function has(sheet:String, cell:String, layersOwn = false):Bool {
			final frames = framesIn(sheet, cell, layersOwn);
			return frames != null && frames.length > 0;
		}
		// the tileset as messages name it: several, when the map draws from several
		final more = def.moreTilesets;
		final tsName = more != null && more.length > 0 ? def.tileset + ' + ' + [for (m in more) m.tileset].join(' + ') : def.tileset;
		// a cell of a layer with no sheet of its own: in its tileset's sheet, or the first of the
		// tilesets' sheets that has it
		function tilesetSheetOf(cell:String):String {
			final declared = Lambda.find(ts.cells, x -> x.name == cell);
			final own = declared != null ? declared.atlas : null;
			if (own != null)
				return own;
			final atlases = ts.atlases;
			if (atlases != null)
				for (a in atlases)
					if (has(a, cell))
						return a;
			return ts.atlas;
		}
		// Every autotile the tileset names is in its file (missing_ref otherwise), before any is drawn
		for (t in ts.terrains)
			for (a in t.autotiles)
				tiles.autotileFormat(a);
		for (t in ts.transitions)
			for (a in t.autotiles)
				tiles.autotileFormat(a);
		if (ts.edge != null)
			tiles.autotileFormat(ts.edge);
		for (edge in ts.edges)
			tiles.autotileFormat(edge);
		for (p in ts.platforms) {
			final edge = p.edge;
			if (edge != null)
				tiles.autotileFormat(edge);
		}
		for (c => platform in def.levelPlatforms)
			if (!Lambda.exists(ts.platforms, p -> p.name == platform))
				throw builderErrorAt(node, 'tilemap $name: "$c" in the levels legend is platform $platform, which tileset ' + def.tileset + ' has not (' + ([for (p in ts.platforms) p.name].join(", ")) + ')', "tilemap_platform");
		final tsRamps = ts.ramps != null ? ts.ramps : [];
		final levelRamps = def.levelRamps;
		if (levelRamps != null)
			for (c => ramp in levelRamps)
				if (!Lambda.exists(tsRamps, r -> r.name == ramp))
					throw builderErrorAt(node, 'tilemap $name: "$c" in the levels legend is ramp $ramp, which tileset ' + def.tileset + ' has not ('
						+ (tsRamps.length > 0 ? [for (r in tsRamps) r.name].join(", ") : "it has no ramp") + ')', "tilemap_ramp");
		for (r in tsRamps)
			for (piece in [r.piece, r.left, r.right, r.single, r.top, r.topLeft, r.topRight, r.topSingle, r.outerLeft, r.outerRight,
				r.topOuterLeft, r.topOuterRight, r.besideLeft, r.besideRight, r.topBesideLeft, r.topBesideRight])
				if (piece != null && !has(ts.atlas, piece))
					throw builderErrorAt(node, 'tileset ' + def.tileset + ': ramp ' + r.name + ': sheet ' + ts.atlas + ' has no cell $piece', "tilemap_missing_cell");
		final tsCuts = ts.cuts != null ? ts.cuts : [];
		final levelCuts = def.levelCuts;
		if (levelCuts != null)
			for (c => cut in levelCuts)
				if (!Lambda.exists(tsCuts, x -> x.name == cut))
					throw builderErrorAt(node, 'tilemap $name: "$c" in the levels legend is cut $cut, which tileset ' + def.tileset + ' has not ('
						+ (tsCuts.length > 0 ? [for (x in tsCuts) x.name].join(", ") : "it has no cut") + ')', "tilemap_cut");
		for (x in tsCuts)
			for (list in [x.nw, x.ne, x.sw, x.se, x.faceSW, x.faceSE, x.swJoin, x.seJoin])
				if (list != null)
					for (piece in list)
						if (!has(ts.atlas, piece))
							throw builderErrorAt(node, 'tileset ' + def.tileset + ': cut ' + x.name + ': sheet ' + ts.atlas + ' has no cell $piece', "tilemap_missing_cell");
		final tsBridges = ts.bridges != null ? ts.bridges : [];
		final levelBridges = def.levelBridges;
		if (levelBridges != null)
			for (c => bridge in levelBridges)
				if (!Lambda.exists(tsBridges, x -> x.name == bridge))
					throw builderErrorAt(node, 'tilemap $name: "$c" in the levels legend is bridge $bridge, which tileset ' + def.tileset + ' has not ('
						+ (tsBridges.length > 0 ? [for (x in tsBridges) x.name].join(", ") : "it has no bridge") + ')', "tilemap_bridge");
		for (x in tsBridges)
			for (piece in [x.ew, x.left, x.right, x.under, x.underLeft, x.underRight, x.ns, x.top, x.bottom])
				if (piece != null && !has(ts.atlas, piece))
					throw builderErrorAt(node, 'tileset ' + def.tileset + ': bridge ' + x.name + ': sheet ' + ts.atlas + ' has no cell $piece', "tilemap_missing_cell");
		final terrainNames = [for (t in ts.terrains) t.name];
		for (c => value in def.legend) {
			// a terrain (or none) and the overlays on it: the ground first, if there is one, then overlays only
			final names = bh.multianim.MultiAnimParser.TilemapLegendTools.namesOf(value);
			for (k in 0...names.length) {
				final terrain = names[k];
				if (terrain == "none")
					continue;
				final t = Lambda.find(ts.terrains, x -> x.name == terrain);
				if (t == null)
					throw builderErrorAt(node, 'tilemap $name: "$c" is terrain $terrain, which tileset ' + tsName + ' has not (' + terrainNames.join(", ") + ', or none)', "tilemap_terrain");
				if (k > 0 && t.over != true)
					throw builderErrorAt(node, 'tilemap $name: "$c" is ' + names.join(" + ") + ': $terrain is a ground terrain, and a cell has one ground, written first; what follows a "+" is an overlay (over: true)', "tilemap_terrain");
			}
		}
		for (t in ts.terrains) {
			final cells = t.cells;
			final sheet = t.atlas ?? ts.atlas;
			if (cells != null && !has(sheet, cells))
				throw builderErrorAt(node, 'tileset ' + tsName + ': terrain ' + t.name + ': sheet ' + sheet + ' has no cell $cells', "tilemap_missing_cell");
		}
		for (l in def.layers) {
			final layersOwn = l.sheet != null;
			final onCorners = l.on == "corners";
			if (onCorners && ts.grid != null && ts.grid.kind == "hex")
				throw builderErrorAt(node, 'tilemap $name: layer ' + l.name + ' is on corners, which are for the square and isometric grids; on the hex grid put its cells on cells', "tilemap_grid");
			for (c => cell in l.legend) {
				final sheet = l.sheet != null ? l.sheet : tilesetSheetOf(cell);
				// a cell drawn by an autotile: a connect16 one of the tileset's file, no frames of its name
				final drawnBy = Lambda.find(ts.cells, x -> x.name == cell && x.autotile != null);
				if (drawnBy != null) {
					final autotile:String = drawnBy.autotile ?? "";
					final format = try tiles.autotileFormat(autotile) catch (e:BuilderError)
						throw builderErrorAt(node, 'tileset ' + tsName + ': cell $cell: ' + e.message, e.code);
					if (format != AutotileFormat.Connect16)
						throw builderErrorAt(node, 'tileset ' + tsName + ': cell $cell: autotile $autotile is not of the connect16 format: a cell drawn by an autotile joins the same cell on its four sides (N 1, E 2, S 4, W 8)', "tilemap_cell_autotile");
					continue;
				}
				if (onCorners)
					throw builderErrorAt(node, 'tilemap $name: layer ' + l.name + ' is on corners: "$c" is $cell, which is drawn by frames of its name; a cell on corners is drawn by an autotile (cell $cell { autotile: … } in tileset ' + tsName + ')', "tilemap_cell_autotile");
				if (!has(sheet, cell, layersOwn))
					throw builderErrorAt(node, 'tilemap $name: layer ' + l.name + ': "$c" is $cell, which sheet $sheet has not', "tilemap_missing_cell");
				// an object of several cells is as wide as its size says, and at least as tall, in every
				// frame: a frame taller than its cells reaches past them (into the cells behind it, lifted
				// by the tileset's tileOffset, as a 3/4 view's wall top does) and still stands on them
				// (on the square grid: off it an object's frame stands on its footprint, as tall as it is)
				final sized = Lambda.find(ts.cells, x -> x.name == cell && x.width != null);
				if (sized != null && (ts.grid == null || ts.grid.kind == "orthogonal")) {
					final w = (sized.width ?? 1) * ts.tileSize;
					final h = (sized.height ?? 1) * ts.tileSize;
					final frames = framesIn(sheet, cell, layersOwn);
					if (frames != null)
						for (f in frames)
							if (f.width != w || f.height < h)
								throw builderErrorAt(node, 'tileset ' + tsName + ': cell $cell is ' + sized.width + 'x' + sized.height + ' cells, ' + w + 'x$h pixels (as wide, at least as tall), but sheet $sheet draws it ' + f.width + 'x' + f.height, "tilemap_cell_size");
				}
			}
		}
		if (def.levels.length > 0) {
			for (r in ts.rises)
				for (piece in (r.sides : Array<Null<String>>).concat([r.left, r.right, r.single, r.outerLeft, r.outerRight, r.innerLeft, r.innerRight, r.singleInnerLeft,
					r.singleInnerRight, r.singleInner]).concat(r.lefts ?? []).concat(r.rights ?? []).concat(r.outerLefts ?? []).concat(r.outerRights ?? []))
					if (piece != null && !has(ts.atlas, piece))
						throw builderErrorAt(node, 'tileset ' + def.tileset + ': rise ' + (r.rise == 0 ? "any" : Std.string(r.rise)) + ': sheet ' + ts.atlas + ' has no cell $piece', "tilemap_missing_cell");
			// every rise the map has, in a direction the tileset draws sides toward, needs its rise
			final towards:Array<String> = [];
			for (r in ts.rises)
				if (!towards.contains(r.toward)) towards.push(r.toward);
			function level(cx:Int, cy:Int):Int
				return bh.base.TileMap.levelOf(def.levelLegend, def.levels[cy].charAt(cx));
			function terrainAt(cx:Int, cy:Int):Null<String> {
				// the cell's ground: its first name, unless that is an overlay
				final value = def.legend.get(def.terrain[cy].charAt(cx));
				final terrain = value == null ? "none" : bh.multianim.MultiAnimParser.TilemapLegendTools.namesOf(value)[0];
				return terrain == "none" || Lambda.exists(ts.terrains, x -> x.name == terrain && x.over == true) ? null : terrain;
			}
			function platformAt(cx:Int, cy:Int):Null<String>
				return def.levelPlatforms.get(def.levels[cy].charAt(cx));
			final onGrid = bh.base.TileGrid.of(ts.grid, ts.tileSize);
			if (onGrid.kind != bh.base.TileGrid.TileGridKind.Orthogonal) {
				// lifted: a raised cell's side toward a face reaches down to the lowest neighbour
				// there, the map's edge being level 0, as the map draws it (`emitSides`)
				for (toward in towards) {
					final d = onGrid.towardDirection(toward);
					final faces = d < 0 ? onGrid.below() : [d];
					for (cy in 0...def.height)
						for (cx in 0...def.width) {
							final here = level(cx, cy);
							var lowest = here;
							for (f in faces) {
								final nx = onGrid.neighbourX(cx, cy, f);
								final ny = onGrid.neighbourY(cx, cy, f);
								final n = nx < 0 || ny < 0 || nx >= def.width || ny >= def.height ? 0 : level(nx, ny);
								if (n < lowest) lowest = n;
							}
							final rise = here - lowest;
							final platform = platformAt(cx, cy);
							// a platform, and the ground, draw sides only where a rise of their own faces
							if (!Lambda.exists(ts.rises, r -> r.toward == toward && r.platform == platform))
								continue;
							if (rise > 0 && bh.base.TileMap.riseFor(ts, rise, toward, terrainAt(cx, cy), platform) < 0)
								throw builderErrorAt(node, 'tilemap $name: the cell at column ' + (cx + 1) + ', row ' + (cy + 1) + ' is $rise level(s) above its neighbour $toward, and tileset ' + def.tileset + ' has no rise $rise toward $toward' + (platform != null ? ' for platform $platform' : ""),
									"tilemap_rise");
						}
				}
				towards.resize(0);
			}
			for (toward in towards) {
				final step = bh.base.TileMap.towardStep(toward);
				for (cy in 0...def.height)
					for (cx in 0...def.width) {
						final nx = cx + step.dx;
						final ny = cy + step.dy;
						if (nx < 0 || ny < 0 || nx >= def.width || ny >= def.height)
							continue;
						final rise = level(cx, cy) - level(nx, ny);
						final platform = platformAt(cx, cy);
						// a platform draws sides only where it has them: one with none toward a side is drawn
						// without; the ground likewise, where only a platform's rises face that way
						if (!Lambda.exists(ts.rises, r -> r.toward == toward && r.platform == platform))
							continue;
						if (rise > 0 && bh.base.TileMap.riseFor(ts, rise, toward, terrainAt(cx, cy), platform) < 0) {
							final terrain = terrainAt(cx, cy);
							final ownPlatform = platform != null;
							final own = !ownPlatform && terrain != null && Lambda.exists(ts.rises, r -> r.toward == toward && r.terrain == terrain && r.platform == null);
							throw builderErrorAt(node, 'tilemap $name: the cell at column ' + (cx + 1) + ', row ' + (cy + 1) + ' is $rise level(s) above its neighbour $toward, and tileset ' + def.tileset + ' has no rise $rise toward $toward' + (ownPlatform ? ' for platform $platform' : own ? ' for $terrain' : ""),
								"tilemap_rise");
						}
					}
			}
		}
	}

	static function autotileTileCount(format:AutotileFormat):Int {
		return switch format {
			case Cross: bh.base.Autotile.CROSS_TILE_COUNT;
			case Blob47: bh.base.Autotile.BLOB47_TILE_COUNT;
			case Corner: bh.base.Autotile.CORNER_TILE_COUNT;
			case Hex64: bh.base.Autotile.HEX64_TILE_COUNT;
			case Connect16: bh.base.Autotile.CONNECT16_TILE_COUNT;
		};
	}

	static function autotileFormatName(format:AutotileFormat):String {
		return switch format {
			case Cross: "cross";
			case Blob47: "blob47";
			case Corner: "corner";
			case Hex64: "hex64";
			case Connect16: "connect16";
		};
	}

	/**
	 * Resolve every index of an autotile to a tile, once per builder (cached by name).
	 *
	 * Same rules for every source: `mapping:` maps autotile index -> source index, identity when
	 * absent. An index with no source tile is an error, except:
	 * - every format with `allowPartialMapping: true` uses the closest mapped tile
	 *   (`Autotile.applyBlob47FallbackWithMap`, `getHex64FallbackChain`, `getCornerFallbackChain`,
	 *   `getConnect16FallbackChain`, `getCrossFallbackChain`);
	 * - corner index 0 (no filled cell) is optional — it is never drawn.
	 */
	function getAutotileTiles(name:String, node:Node, def:AutotileDef):Array<Null<Array<AutotileTile>>> {
		final cached = autotileTileCache.get(name);
		if (cached != null)
			return cached;

		final format = def.format;
		final count = autotileTileCount(format);
		final formatName = autotileFormatName(format);
		final tileSize = resolveAsInteger(def.tileSize);
		if (tileSize <= 0)
			throw builderErrorAt(node, 'autotile "$name": tileSize must be > 0, got $tileSize');
		// a one-way piece's surface is set in short of its tile's far side (the parser checks a tileSize written as a number)
		final written = def.collide;
		if (written != null)
			for (k => shape in written)
				switch shape {
					case CollideOneWay(_, inset) if (inset >= tileSize):
						throw builderErrorAt(node, 'autotile "$name": collide { } gives index $k a oneway set in $inset px, and its tiles are $tileSize px: an inset is less than that', "autotile_collide");
					default:
				}

		final source = resolveAutotileSource(name, node, def, tileSize);

		var mapping:Map<Int, Int>;
		final explicitMapping = def.mapping;
		if (explicitMapping != null) {
			mapping = explicitMapping;
		} else {
			if (source.exact && source.count > count)
				throw builderErrorAt(node, 'autotile "$name": ' + source.desc + ' lists ' + source.count + ' tiles but $formatName has only $count indices (0-' + (count - 1) + ') - add a mapping: to pick tiles', "autotile_index");
			mapping = new Map();
			final n = source.count < 0 ? count : Std.int(Math.min(count, source.count));
			for (i in 0...n)
				// An open-ended source (sheet: + prefix:) maps only the frames it has, so a
				// missing frame reaches the blob47 fallback / missing-tile error below
				if (source.count >= 0 || source.get(i) != null)
					mapping.set(i, i);
		}

		final optionalIndex = format == AutotileFormat.Corner ? 0 : -1;
		final partial = def.allowPartialMapping == true;
		function fallbackOf(i:Int):Int
			return switch format {
				case Hex64: bh.base.Autotile.getHex64FallbackChain(i, mapping).result;
				case Corner: bh.base.Autotile.getCornerFallbackChain(i, mapping).result;
				case Connect16: bh.base.Autotile.getConnect16FallbackChain(i, mapping).result;
				case Cross: bh.base.Autotile.getCrossFallbackChain(i, mapping).result;
				case Blob47: bh.base.Autotile.applyBlob47FallbackWithMap(i, mapping);
			}
		final alternates = def.alternates;
		final transforms = def.transforms;
		// Every source index an autotile index draws from: mapping's, then its alternates; and how
		// each is turned (0: as it is)
		function sourcesOf(i:Int):Null<{sources:Array<Int>, turned:Array<Int>}> {
			final first = mapping.get(i);
			if (first == null)
				return null;
			final f:Int = first; // unboxed: an Array<Null<Int>> is another array type on HashLink
			final more = alternates != null ? alternates.get(i) : null;
			final sources = more == null ? [f] : [f].concat(more);
			final t = transforms != null ? transforms.get(i) : null;
			return {sources: sources, turned: t != null ? t : [for (_ in sources) 0]};
		}
		final tiles:Array<Null<Array<AutotileTile>>> = [];
		// the index each index draws: its own, or the one it fell back to
		final drawn:Array<Int> = [for (i in 0...count) i];
		for (i in 0...count) {
			var found = sourcesOf(i);
			// corner index 0 is drawn as nothing: never a fallback's
			if (found == null && partial && i != optionalIndex) {
				final from = fallbackOf(i);
				found = sourcesOf(from);
				drawn[i] = from;
			}
			if (found == null) {
				if (i == optionalIndex) {
					tiles.push(null);
					continue;
				}
				final where = explicitMapping != null ? "mapping: has no entry for it" : source.desc + ' does not provide it';
				final hint = !partial ? " (or set allowPartialMapping: true to use the closest mapped tile)" : "";
				throw builderErrorAt(node, 'autotile "$name": no tile for $formatName index $i - $where$hint', "autotile_missing_tile");
			}
			final variants:Array<AutotileTile> = [];
			var missing = false;
			for (k in 0...found.sources.length) {
				final j = found.sources[k];
				if (source.count >= 0 && j >= source.count)
					throw builderErrorAt(node, 'autotile "$name": $formatName index $i maps to source tile $j, but ' + source.desc + ' has only ' + source.count + ' tiles (0-' + (source.count - 1) + ')', "autotile_index");
				final frame = source.get(j);
				if (frame == null) {
					if (i == optionalIndex) {
						missing = true;
						break;
					}
					throw builderErrorAt(node, 'autotile "$name": ' + source.desc + ' has no source tile $j (needed for $formatName index $i)', "autotile_missing_tile");
				}
				final turned = found.turned[k];
				final tile = frame.tile;
				final rotation = bh.base.Autotile.rotationOf(turned);
				// a quarter turn keeps the frame's place only when the frame is square
				if ((rotation & 1) != 0 && frame.width != frame.height)
					throw builderErrorAt(node, 'autotile "$name": $formatName index $i turns source tile $j a quarter (rot90, rot270), and its frame is '
						+ frame.width + 'x' + frame.height + ': a frame turned a quarter is square, to stand where it did', "autotile_turn");
				// a flip is in the tile's own coordinates: a clone, the source's tile untouched
				final placed = mirroredInFrame(tile, (turned & bh.base.Autotile.FLIP_X) != 0, (turned & bh.base.Autotile.FLIP_Y) != 0, frame.width,
					frame.height);
				variants.push({
					tile: placed,
					rotation: rotation,
					width: frame.width,
					height: frame.height,
					source: tile,
					sourceIndex: j,
					transform: turned
				});
			}
			tiles.push(missing ? null : variants);
		}
		autotileTileCache.set(name, tiles);
		autotileDrawnCache.set(name, drawn);
		return tiles;
	}

	/**
	 * Tiles addressed by source index. `count` < 0 = open-ended (atlas prefix: probed by name).
	 * `exact` = the source is an explicit list, so surplus tiles without a mapping are a mistake
	 * (a file region may legitimately hold more tiles than the format uses).
	 */
	function resolveAutotileSource(name:String, node:Node, def:AutotileDef, tileSize:Int):{count:Int, exact:Bool, desc:String, get:Int->Null<bh.base.TileMap.MapFrame>} {
		inline function whole(t:Null<h2d.Tile>):Null<bh.base.TileMap.MapFrame>
			return t == null ? null : bh.base.TileMap.tileFrame(t);
		final rpg = def.rpgmaker;
		if (rpg != null) {
			final assembled = rpgMakerTiles(name, node, def, rpg, tileSize);
			return {count: assembled.length, exact: true, desc: "rpgmaker:", get: j -> whole(assembled[j])};
		}
		return switch def.source {
			case ATSDemo(edgeColor, fillColor):
				final demo = generateAutotileDemoTiles(def.format, tileSize, resolveAsColorInteger(edgeColor), resolveAsColorInteger(fillColor));
				{count: demo.length, exact: true, desc: "demo:", get: j -> whole(demo[j])};
			case ATSTiles(list):
				final loaded = [for (ts in list) loadTileSourceFrame(ts)];
				{count: loaded.length, exact: true, desc: 'tiles: (' + loaded.length + ' tiles)', get: j -> loaded[j]};
			case ATSFile(filename):
				final file = resolveAsString(filename);
				final base = resourceLoader.loadTile(file);
				final r = resolveAutotileRegion(name, node, def, base, tileSize);
				final pitch = tileSize + r.spacing;
				final cols = Std.int((r.w - 2 * r.margin + r.spacing) / pitch);
				final regionCount = cols * Std.int((r.h - 2 * r.margin + r.spacing) / pitch);
				{
					count: regionCount,
					exact: false,
					desc: 'file: "$file" region [' + r.x + ', ' + r.y + ', ' + r.w + ', ' + r.h + ']' + (r.margin != 0 || r.spacing != 0 ? ' margin ' + r.margin + ' spacing ' + r.spacing : ""),
					get: j -> whole(base.sub(r.x + r.margin + (j % cols) * pitch, r.y + r.margin + Std.int(j / cols) * pitch, tileSize, tileSize))
				};
			case ATSAtlas(sheet, prefix):
				final sheetName = resolveAsString(sheet);
				final prefixStr = resolveAsString(prefix);
				final atlas = getOrLoadSheet(sheetName);
				{
					count: -1,
					exact: false,
					desc: 'sheet: "$sheetName" prefix: "$prefixStr"',
					get: j -> {
						final frame = atlas.get(prefixStr + j);
						frame == null ? null : bh.base.TileMap.frameOf(frame);
					}
				};
			case ATSAtlasIndexed(sheet, tileName):
				// One atlas name whose frames are numbered by `index:`, as a packer writes a run of cells
				final sheetName = resolveAsString(sheet);
				final nameStr = resolveAsString(tileName);
				final frames = getOrLoadSheet(sheetName).getAnim(nameStr);
				if (frames == null)
					throw builderErrorAt(node, 'autotile "$name": sheet "$sheetName" has no tile "$nameStr"', "autotile_missing_tile");
				{
					count: frames.length,
					exact: false,
					desc: 'sheet: "$sheetName" name: "$nameStr"',
					get: j -> {
						final frame = frames[j];
						frame == null ? null : bh.base.TileMap.frameOf(frame);
					}
				};
		};
	}

	/**
		An RPG Maker autotile (`rpgmaker: floor | wall | waterfall`, `block: x, y`): its block on the
		sheet assembled quarter by quarter into the 47 blob tiles, drawn once into one texture (8 tiles
		a row) and cut from it; the autotile's cache keeps them. Each quarter of a cell takes one quarter
		piece of the block, by its two sides and, for a floor, their diagonal (`rpgMakerPiece`), as RPG
		Maker MV/MZ and VX Ace assemble them.
	**/
	function rpgMakerTiles(name:String, node:Node, def:AutotileDef, rpg:{kind:RpgMakerAutotile, blockX:Int, blockY:Int}, tileSize:Int):Array<h2d.Tile> {
		// The sheet's pixels, read and copied on the CPU: an autotile's tiles are often first asked for
		// while a tile map is being drawn, where drawing into a texture would upset the render
		final source:{path:String, x:Int, y:Int, w:Int, h:Int} = switch def.source {
			case ATSFile(filename): {path: resolveAsString(filename), x: 0, y: 0, w: -1, h: -1};
			case ATSAtlasIndexed(sheetRef, tileName):
				final sheetName = resolveAsString(sheetRef);
				final nameStr = resolveAsString(tileName);
				final atlas = getOrLoadSheet(sheetName);
				final frames = atlas.getAnim(nameStr);
				final first = frames == null || frames.length == 0 ? null : frames[0];
				if (first == null)
					throw builderErrorAt(node, 'autotile "$name": sheet "$sheetName" has no tile "$nameStr"', "autotile_missing_tile");
				final path = atlas.pagePathOf(first.tile);
				if (path == null)
					throw builderErrorAt(node, 'autotile "$name": the image of sheet "$sheetName" is not known, so its rpgmaker block cannot be read: use file:', "autotile_missing_tile");
				{path: path, x: Std.int(first.tile.x), y: Std.int(first.tile.y), w: Std.int(first.tile.width), h: Std.int(first.tile.height)};
			default: throw builderErrorAt(node, 'autotile "$name": rpgmaker: reads a file: or a sheet: with name:');
		};
		final sheet = resourceLoader.loadHXDResource(source.path).toImage().getPixels();
		sheet.convert(BGRA);
		final sheetW = source.w < 0 ? sheet.width : source.w;
		final sheetH = source.h < 0 ? sheet.height : source.h;
		final q = Std.int(tileSize / 2);
		final rows = switch rpg.kind {
			case RMFloor: 3;
			case RMWall: 2;
			case RMWaterfall: 1;
		};
		final bx = rpg.blockX * tileSize;
		final by = rpg.blockY * tileSize;
		if (bx + 2 * tileSize > sheetW || by + rows * tileSize > sheetH)
			throw builderErrorAt(node, 'autotile "$name": its rpgmaker block at ' + rpg.blockX + ', ' + rpg.blockY + ' (2 x $rows tiles of $tileSize px) runs past the sheet ('
				+ sheetW + ' x ' + sheetH + ' px)', "autotile_region");
		// a neighbour mask for every blob index: the first that gives it
		final masks = [for (_ in 0...bh.base.Autotile.BLOB47_TILE_COUNT) -1];
		for (m in 0...256) {
			final i = bh.base.Autotile.getBlob47Index(m);
			if (masks[i] < 0)
				masks[i] = m;
		}
		final out = hxd.Pixels.alloc(8 * tileSize, 6 * tileSize, BGRA);
		for (i in 0...masks.length)
			for (quarter in 0...4) {
				final piece = rpgMakerPiece(rpg.kind, quarter, masks[i]);
				out.blit((i % 8) * tileSize + (quarter % 2) * q, Std.int(i / 8) * tileSize + Std.int(quarter / 2) * q, sheet,
					source.x + bx + piece[0] * q, source.y + by + piece[1] * q, q, q);
			}
		final page = h2d.Tile.fromPixels(out);
		return [for (i in 0...masks.length) page.sub((i % 8) * tileSize, Std.int(i / 8) * tileSize, tileSize, tileSize)];
	}

	/** The quarter pieces of each case, NW, NE, SW, SE, as [column, row] in the block (quarter-piece units). */
	static final RPG_FLOOR_FILL = [[2, 4], [1, 4], [2, 3], [1, 3]];
	static final RPG_FLOOR_INNER = [[2, 0], [3, 0], [2, 1], [3, 1]];
	static final RPG_FLOOR_SIDE = [[0, 4], [3, 4], [0, 3], [3, 3]];
	static final RPG_FLOOR_END = [[2, 2], [1, 2], [2, 5], [1, 5]];
	static final RPG_FLOOR_OUTER = [[0, 2], [3, 2], [0, 5], [3, 5]];
	static final RPG_WALL_BOTH = [[2, 2], [1, 2], [2, 1], [1, 1]];
	static final RPG_WALL_SIDE = [[0, 2], [3, 2], [0, 1], [3, 1]];
	static final RPG_WALL_END = [[2, 0], [1, 0], [2, 3], [1, 3]];
	static final RPG_WALL_NONE = [[0, 0], [3, 0], [0, 3], [3, 3]];
	static final RPG_FALL_BOTH = [[2, 0], [1, 0], [2, 1], [1, 1]];
	static final RPG_FALL_NONE = [[0, 0], [3, 0], [0, 1], [3, 1]];

	/**
		The quarter piece (column, row in the block) a quarter (0 NW, 1 NE, 2 SW, 3 SE) of a cell with
		these neighbours (`Autotile.N`, `NE`, …) takes. Its two sides are the one across (W or E) and
		the one up or down (N or S), its diagonal the one between them. A floor: both sides and the
		diagonal the fill, both sides without it an inner corner, only up/down a side edge, only across
		a top or bottom edge, neither an outer corner. A wall: by its two sides alone. A waterfall: by
		the side across alone.
	**/
	static function rpgMakerPiece(kind:RpgMakerAutotile, quarter:Int, m:Int):Array<Int> {
		final west = quarter % 2 == 0;
		final north = quarter < 2;
		final across = (m & (west ? bh.base.Autotile.W : bh.base.Autotile.E)) != 0;
		final upDown = (m & (north ? bh.base.Autotile.N : bh.base.Autotile.S)) != 0;
		final diagonal = (m & (north ? (west ? bh.base.Autotile.NW : bh.base.Autotile.NE) : (west ? bh.base.Autotile.SW : bh.base.Autotile.SE))) != 0;
		final table = switch kind {
			case RMFloor:
				if (across && upDown) (diagonal ? RPG_FLOOR_FILL : RPG_FLOOR_INNER) else if (upDown) RPG_FLOOR_SIDE else if (across) RPG_FLOOR_END else RPG_FLOOR_OUTER;
			case RMWall:
				if (across && upDown) RPG_WALL_BOTH else if (upDown) RPG_WALL_SIDE else if (across) RPG_WALL_END else RPG_WALL_NONE;
			case RMWaterfall:
				across ? RPG_FALL_BOTH : RPG_FALL_NONE;
		};
		return table[quarter];
	}

	/**
	 * Pixel region of a file: source. Explicit `region:` must lie inside the image and be a whole
	 * number of tiles; without one the whole image is used (rounded down to whole tiles).
	 */
	/**
	 * The region of a `file:` source and how its tiles sit in it: `margin` pixels from the region's
	 * edge to the first tile, `spacing` between tiles. Without a region, the whole image, cut to
	 * whole tiles.
	 */
	function resolveAutotileRegion(name:String, node:Node, def:AutotileDef, base:h2d.Tile, tileSize:Int):{x:Int, y:Int, w:Int, h:Int, margin:Int, spacing:Int} {
		final imageW = Std.int(base.width);
		final imageH = Std.int(base.height);
		final margin = def.margin != null ? resolveAsInteger(def.margin) : 0;
		final spacing = def.spacing != null ? resolveAsInteger(def.spacing) : 0;
		if (margin < 0 || spacing < 0)
			throw builderErrorAt(node, 'autotile "$name": margin and spacing are 0 or more pixels, got margin $margin spacing $spacing', "autotile_region");
		final pitch = tileSize + spacing;
		// whole tiles across a span: n tiles take 2 * margin + n * tileSize + (n - 1) * spacing
		inline function tilesAcross(span:Int):Int
			return Std.int((span - 2 * margin + spacing) / pitch);
		inline function spanOf(tiles:Int):Int
			return 2 * margin + tiles * pitch - spacing;
		final region = def.region;
		if (region == null) {
			final cols = tilesAcross(imageW);
			final rows = tilesAcross(imageH);
			if (cols <= 0 || rows <= 0)
				throw builderErrorAt(node, 'autotile "$name": the ' + imageW + 'x$imageH image holds no ' + tileSize + 'px tile with margin $margin and spacing $spacing', "autotile_region");
			return {x: 0, y: 0, w: spanOf(cols), h: spanOf(rows), margin: margin, spacing: spacing};
		}

		final r = {
			x: resolveAsInteger(region[0]),
			y: resolveAsInteger(region[1]),
			w: resolveAsInteger(region[2]),
			h: resolveAsInteger(region[3]),
			margin: margin,
			spacing: spacing,
		};
		if (r.x < 0 || r.y < 0 || r.w <= 0 || r.h <= 0 || r.x + r.w > imageW || r.y + r.h > imageH)
			throw builderErrorAt(node, 'autotile "$name": region [' + r.x + ', ' + r.y + ', ' + r.w + ', ' + r.h + '] does not fit the ' + imageW + 'x$imageH image', "autotile_region");
		final cols = tilesAcross(r.w);
		final rows = tilesAcross(r.h);
		if (cols <= 0 || rows <= 0 || spanOf(cols) != r.w || spanOf(rows) != r.h)
			throw builderErrorAt(node, 'autotile "$name": region size ' + r.w + 'x' + r.h + ' is not a whole number of ' + tileSize + 'px tiles'
				+ (margin != 0 || spacing != 0 ? ' with margin $margin and spacing $spacing (n tiles take ' + (2 * margin) + ' + n * $pitch - $spacing)' : ""), "autotile_region");
		return r;
	}

	/**
	 * Demo tiles for every index of a format, drawn into ONE texture (8 tiles per row) and
	 * returned as sub-tiles, so a demo terrain is a single TileGroup draw call.
	 */
	function generateAutotileDemoTiles(format:AutotileFormat, tileSize:Int, edgeColor:Int, fillColor:Int):Array<h2d.Tile> {
		final count = autotileTileCount(format);
		final perRow = 8;
		final rows = Std.int((count + perRow - 1) / perRow);
		final pl = new PixelLines(perRow * tileSize, rows * tileSize);
		pl.clear();
		for (i in 0...count)
			drawAutotileDemoTile(pl, (i % perRow) * tileSize, Std.int(i / perRow) * tileSize, format, i, tileSize, edgeColor, fillColor);
		pl.updateBitmap();
		final sheet = pl.tile;
		return [
			for (i in 0...count)
				sheet.sub((i % perRow) * tileSize, Std.int(i / perRow) * tileSize, tileSize, tileSize)
		];
	}

	/**
	 * Draw one demo tile at (ox, oy).
	 * cross/blob47: filled tile, edge-coloured border on every side without a neighbour, diagonal
	 * cut where two border sides meet (outer corner), small notch where both cardinals are present
	 * but the diagonal between them is missing (inner corner).
	 * corner: filled quadrants for the filled cells, border along the terrain boundary through the
	 * tile centre, transparent elsewhere.
	 * connect16: a road half the tile wide, from the middle to each side it joins, kerbed.
	 */
	function drawAutotileDemoTile(pl:PixelLines, ox:Int, oy:Int, format:AutotileFormat, tileIndex:Int, tileSize:Int, edgeColor:Int, fillColor:Int):Void {
		final borderWidth = Std.int(Math.max(1, tileSize / 8));
		if (format == AutotileFormat.Corner) {
			final half = Std.int(tileSize / 2);
			final nw = (tileIndex & bh.base.Autotile.CORNER_NW) != 0;
			final ne = (tileIndex & bh.base.Autotile.CORNER_NE) != 0;
			final sw = (tileIndex & bh.base.Autotile.CORNER_SW) != 0;
			final se = (tileIndex & bh.base.Autotile.CORNER_SE) != 0;
			if (nw) pl.filledRect(ox, oy, half, half, fillColor);
			if (ne) pl.filledRect(ox + half, oy, tileSize - half, half, fillColor);
			if (sw) pl.filledRect(ox, oy + half, half, tileSize - half, fillColor);
			if (se) pl.filledRect(ox + half, oy + half, tileSize - half, tileSize - half, fillColor);
			// The boundary between a filled and an empty quadrant runs through the tile centre;
			// draw it on the filled side so neighbouring tiles join into one outline.
			if (nw != ne) pl.filledRect(nw ? ox + half - borderWidth : ox + half, oy, borderWidth, half, edgeColor);
			if (sw != se) pl.filledRect(sw ? ox + half - borderWidth : ox + half, oy + half, borderWidth, tileSize - half, edgeColor);
			if (nw != sw) pl.filledRect(ox, nw ? oy + half - borderWidth : oy + half, half, borderWidth, edgeColor);
			if (ne != se) pl.filledRect(ox + half, ne ? oy + half - borderWidth : oy + half, tileSize - half, borderWidth, edgeColor);
			return;
		}
		if (format == AutotileFormat.Connect16) {
			// a road half the tile wide: its middle, an arm to each side it joins, a kerb along each
			// side of it that does not go on; the rest of the tile clear
			final a = Std.int(tileSize / 4);
			final b = tileSize - a;
			final n = (tileIndex & bh.base.Autotile.N4) != 0;
			final e = (tileIndex & bh.base.Autotile.E4) != 0;
			final s = (tileIndex & bh.base.Autotile.S4) != 0;
			final w = (tileIndex & bh.base.Autotile.W4) != 0;
			pl.filledRect(ox + a, oy + a, b - a, b - a, fillColor);
			if (n) pl.filledRect(ox + a, oy, b - a, a, fillColor);
			if (s) pl.filledRect(ox + a, oy + b, b - a, tileSize - b, fillColor);
			if (w) pl.filledRect(ox, oy + a, a, b - a, fillColor);
			if (e) pl.filledRect(ox + b, oy + a, tileSize - b, b - a, fillColor);
			if (!n) pl.filledRect(ox + a, oy + a, b - a, borderWidth, edgeColor);
			if (!s) pl.filledRect(ox + a, oy + b - borderWidth, b - a, borderWidth, edgeColor);
			if (!w) pl.filledRect(ox + a, oy + a, borderWidth, b - a, edgeColor);
			if (!e) pl.filledRect(ox + b - borderWidth, oy + a, borderWidth, b - a, edgeColor);
			if (n) {
				pl.filledRect(ox + a, oy, borderWidth, a, edgeColor);
				pl.filledRect(ox + b - borderWidth, oy, borderWidth, a, edgeColor);
			}
			if (s) {
				pl.filledRect(ox + a, oy + b, borderWidth, tileSize - b, edgeColor);
				pl.filledRect(ox + b - borderWidth, oy + b, borderWidth, tileSize - b, edgeColor);
			}
			if (w) {
				pl.filledRect(ox, oy + a, a, borderWidth, edgeColor);
				pl.filledRect(ox, oy + b - borderWidth, a, borderWidth, edgeColor);
			}
			if (e) {
				pl.filledRect(ox + b, oy + a, tileSize - b, borderWidth, edgeColor);
				pl.filledRect(ox + b, oy + b - borderWidth, tileSize - b, borderWidth, edgeColor);
			}
			return;
		}

		final cornerSize = Std.int(Math.max(2, tileSize / 2)); // Size of diagonal corner cut
		final edges = getAutotileDemoEdges(format, tileIndex);

		// Fill entire tile with fill color
		pl.filledRect(ox, oy, tileSize, tileSize, fillColor);

		// Draw borders on edges where there's no neighbor (edge = true means draw border)
		if (edges.n)
			pl.filledRect(ox, oy, tileSize, borderWidth, edgeColor);
		if (edges.s)
			pl.filledRect(ox, oy + tileSize - borderWidth, tileSize, borderWidth, edgeColor);
		if (edges.w)
			pl.filledRect(ox, oy, borderWidth, tileSize, edgeColor);
		if (edges.e)
			pl.filledRect(ox + tileSize - borderWidth, oy, borderWidth, tileSize, edgeColor);

		// Outer corner triangles (diagonal cut) where two adjacent border sides meet
		for (i in 0...cornerSize) {
			final lineLen = cornerSize - i;
			if (edges.n && edges.w)
				pl.filledRect(ox, oy + i, lineLen, 1, edgeColor);
			if (edges.n && edges.e)
				pl.filledRect(ox + tileSize - lineLen, oy + i, lineLen, 1, edgeColor);
			if (edges.s && edges.w)
				pl.filledRect(ox, oy + tileSize - 1 - i, lineLen, 1, edgeColor);
			if (edges.s && edges.e)
				pl.filledRect(ox + tileSize - lineLen, oy + tileSize - 1 - i, lineLen, 1, edgeColor);
		}

		// Inner corner notches (both cardinals present, diagonal between them missing)
		final innerCornerSize = Std.int(Math.max(2, tileSize / 4));
		for (i in 0...innerCornerSize) {
			final lineLen = innerCornerSize - i;
			if (edges.innerNE)
				pl.filledRect(ox + tileSize - lineLen, oy + i, lineLen, 1, edgeColor);
			if (edges.innerNW)
				pl.filledRect(ox, oy + i, lineLen, 1, edgeColor);
			if (edges.innerSE)
				pl.filledRect(ox + tileSize - lineLen, oy + tileSize - 1 - i, lineLen, 1, edgeColor);
			if (edges.innerSW)
				pl.filledRect(ox, oy + tileSize - 1 - i, lineLen, 1, edgeColor);
		}
	}

	/**
	 * Which sides of a cross/blob47 demo tile get a border (no neighbour there) and which inner
	 * corners get a notch (both adjacent cardinals present, diagonal missing).
	 */
	static function getAutotileDemoEdges(format:AutotileFormat, tileIndex:Int):{n:Bool, s:Bool, e:Bool, w:Bool, innerNE:Bool, innerNW:Bool, innerSE:Bool, innerSW:Bool} {
		// Equivalent reduced neighbour mask for the tile
		final mask = switch format {
			case Blob47: bh.base.Autotile.getBlob47Mask(tileIndex);
			case Cross: crossDemoMask(tileIndex);
			case Corner: 0; // not used — corner demo tiles are drawn by quadrant
			case Connect16: 0; // not used — connect16 demo tiles are drawn as a road
			case Hex64: hexDemoMask(tileIndex);
		};
		final hasN = (mask & bh.base.Autotile.N) != 0;
		final hasE = (mask & bh.base.Autotile.E) != 0;
		final hasS = (mask & bh.base.Autotile.S) != 0;
		final hasW = (mask & bh.base.Autotile.W) != 0;
		return {
			n: !hasN,
			s: !hasS,
			e: !hasE,
			w: !hasW,
			innerNE: hasN && hasE && (mask & bh.base.Autotile.NE) == 0,
			innerNW: hasN && hasW && (mask & bh.base.Autotile.NW) == 0,
			innerSE: hasS && hasE && (mask & bh.base.Autotile.SE) == 0,
			innerSW: hasS && hasW && (mask & bh.base.Autotile.SW) == 0
		};
	}

	/**
	 * Representative neighbour mask for a cross tile (0=N 1=W 2=C 3=E 4=S edge, 5-8 NW/NE/SW/SE
	 * outer, 9-12 inner NE/NW/SE/SW). Edge/outer tiles carry the diagonals between the sides they
	 * have, so only the inner tiles show a notch.
	 */
	/** A hex64 demo tile drawn as a square one: a border on each side whose hexes are missing (N for NE and NW, S for SE and SW on a pointy hex). */
	static function hexDemoMask(tileIndex:Int):Int {
		var mask = 0;
		if (tileIndex & 1 != 0 && tileIndex & 32 != 0) mask |= bh.base.Autotile.N;
		if (tileIndex & 2 != 0) mask |= bh.base.Autotile.E;
		if (tileIndex & 4 != 0 && tileIndex & 8 != 0) mask |= bh.base.Autotile.S;
		if (tileIndex & 16 != 0) mask |= bh.base.Autotile.W;
		return mask;
	}

	static function crossDemoMask(tileIndex:Int):Int {
		final n = bh.base.Autotile.N;
		final ne = bh.base.Autotile.NE;
		final e = bh.base.Autotile.E;
		final se = bh.base.Autotile.SE;
		final s = bh.base.Autotile.S;
		final sw = bh.base.Autotile.SW;
		final w = bh.base.Autotile.W;
		final nw = bh.base.Autotile.NW;
		final all = n | ne | e | se | s | sw | w | nw;
		return switch tileIndex {
			case 0: all & ~(n | ne | nw); // N edge
			case 1: all & ~(w | nw | sw); // W edge
			case 2: all; // center
			case 3: all & ~(e | ne | se); // E edge
			case 4: all & ~(s | se | sw); // S edge
			case 5: e | se | s; // NW outer
			case 6: w | sw | s; // NE outer
			case 7: n | ne | e; // SW outer
			case 8: n | nw | w; // SE outer
			case 9: all & ~ne; // inner NE
			case 10: all & ~nw; // inner NW
			case 11: all & ~se; // inner SE
			case 12: all & ~sw; // inner SW
			default: all;
		};
	}

	/** A value written as an expression, resolved as the value a parameter of `type` takes. */
	function resolveAsParameterType(ref:ReferenceableValue, type:Null<DefinitionType>, node:Node):Dynamic {
		return switch type {
			case null: throw builderErrorAt(node, 'type is null');
			case PPTHexDirection: resolveAsInteger(ref);
			case PPTGridDirection: resolveAsInteger(ref);
			case PPTFlags(_): resolveAsInteger(ref);
			case PPTEnum(_): resolveAsString(ref);
			case PPTRange(_, _): resolveAsInteger(ref);
			case PPTInt: resolveAsInteger(ref);
			case PPTFloat: resolveAsNumber(ref);
			// PPTBool must go through resolveAsBool — `staticRef(…, enabled=>true)` parses the
			// literal as RVString("true"), and resolveAsInteger would then try Std.parseInt("true")
			// and throw. resolveAsBool handles the string→bool conversion via tryStringToBool,
			// then dynamicValueToIndex stringifies the bool back to "true"/"false" and maps it
			// to Value(1)/Value(0).
			case PPTBool: resolveAsBool(ref);
			case PPTUnsignedInt: resolveAsInteger(ref);
			case PPTString: resolveAsString(ref);
			case PPTColor: resolveAsColorInteger(ref);
			case PPTArray: resolveAsArray(ref);
			case PPTTile: resolveAsTileArgument(ref);
		}
	}

	/** A tile given to a ref: the tile a `$tile` parameter holds, as it is; anything else names a file. */
	function resolveAsTileArgument(ref:ReferenceableValue):Dynamic {
		return switch ref {
			case RVReference(name):
				switch indexedParams.get(name) {
					case TileSourceValue(_): indexedParams.get(name);
					case ExpressionAlias(expr): resolveAsTileArgument(expr);
					default: resolveAsString(ref);
				}
			case RVTernary(condition, ifTrue, ifFalse):
				resolveAsBool(condition) ? resolveAsTileArgument(ifTrue) : resolveAsTileArgument(ifFalse);
			case RVParenthesis(e): resolveAsTileArgument(e);
			default: resolveAsString(ref);
		}
	}

	/** How a forwarded argument is worked out on each change: as the type of the target's parameter it
	 *  goes to, as at the build (resolveAsParameterType); a name the target has not, as an integer, for
	 *  the target to refuse. */
	function forwardResolveFn(value:ReferenceableValue, paramType:Null<DefinitionType>, node:Node):Void->Dynamic {
		return paramType == null ? () -> resolveAsInteger(value) : () -> resolveAsParameterType(value, paramType, node);
	}

	/** Whether the parameter `key` of this file's programmable `name` is a string or an enum. */
	public function parameterTakesText(name:String, key:String):Bool {
		final node = multiParserResult.nodes.get(name);
		if (node == null)
			return false;
		return switch getProgrammableParameterDefinitions(node).get(key)?.type {
			case PPTString | PPTEnum(_): true;
			default: false;
		}
	}

	/** How a ref's argument for parameter `key` of this builder's programmable `name` is resolved, as
	 *  `resolveAsParameterType` does: `REF_ARG_TEXT` (a string or enum), `REF_ARG_INTEGER` (an int,
	 *  uint, range, flags or direction: truncated at each operation), else `REF_ARG_RAW`. */
	public function refArgumentKind(name:String, key:String):Int {
		final node = multiParserResult.nodes.get(name);
		if (node == null)
			return REF_ARG_RAW;
		return switch getProgrammableParameterDefinitions(node).get(key)?.type {
			case PPTString | PPTEnum(_): REF_ARG_TEXT;
			case PPTInt | PPTUnsignedInt | PPTRange(_, _) | PPTFlags(_) | PPTHexDirection | PPTGridDirection: REF_ARG_INTEGER;
			default: REF_ARG_RAW;
		}
	}

	public static inline final REF_ARG_RAW = 0;
	public static inline final REF_ARG_TEXT = 1;
	public static inline final REF_ARG_INTEGER = 2;

	/** A ref's arguments against this builder's programmable `name`, which the ref places: one it has
	 *  not, or a parameter of it with no default that is not given (a tile apart: it has no default),
	 *  is an error, made by `reportFrom` (the builder writing the ref, at the ref) when there is one. */
	public function checkRefArguments(name:String, parameters:Null<Map<String, Dynamic>>, ?reportFrom:MultiAnimBuilder):Void {
		final node = multiParserResult.nodes.get(name);
		if (node == null)
			return;
		final definitions = getProgrammableParameterDefinitions(node);
		inline function fail(message:String):Void
			throw reportFrom != null ? reportFrom.builderError(message, "ref_argument") : BuilderError.of(message, "ref_argument");
		if (parameters != null)
			for (key in parameters.keys())
				if (!definitions.exists(key))
					fail('$name has no parameter "$key" (its parameters: ' + ([for (k in definitions.keys()) k].join(", ")) + ')');
		for (key => def in definitions)
			if (def.defaultValue == null && !def.type.match(PPTTile) && (parameters == null || !parameters.exists(key)))
				fail('$name\'s parameter "$key" has no default and is not given');
	}

	/** A ref's arguments as values, worked out in this builder — the one whose file writes the ref,
	 *  with its parameters, callbacks, coordinate systems and palettes — by the parameter types of
	 *  `target`'s programmable `name`. The target, often another file's builder, replaces its own
	 *  state before it builds, so it cannot work them out itself. A name the target has not is left
	 *  for the target to refuse. */
	function resolveRefArguments(target:MultiAnimBuilder, name:String, parameters:Map<String, Dynamic>,
			?refBuilderParams:BuilderParameters):Map<String, Dynamic> {
		final targetNode = target.multiParserResult.nodes.get(name);
		if (parameters == null || targetNode == null)
			return parameters;
		final definitions = target.getProgrammableParameterDefinitions(targetNode);
		final saved = this.builderParams;
		if (refBuilderParams != null)
			this.builderParams = refBuilderParams;
		final resolved:Map<String, Dynamic> = [];
		try {
			for (key => value in parameters) {
				final def = definitions.get(key);
				if (def != null && Std.isOfType(value, ReferenceableValue)) {
					final ref:ReferenceableValue = value;
					resolved.set(key, MultiAnimParser.dynamicValueToIndex(key, def.type, resolveAsParameterType(ref, def.type, targetNode), s -> throw builderError(s, "invalid_param_value")));
				} else
					resolved.set(key, value);
			}
		} catch (e:Dynamic) {
			this.builderParams = saved;
			throw e;
		}
		this.builderParams = saved;
		return resolved;
	}

	function updateIndexedParamsFromDynamicMap(node: Node, input:Map<String, Dynamic>, definitions:ParametersDefinitions,
			?extraInput:Map<String, ResolvedIndexParameters>, resolveExtraInput:Bool = false):Void {
		inline function getDefsType(key:String, value:Dynamic) {
			final type = definitions.get(key)?.type;
			if (type == null) {
				final availableParams = [for (k in definitions.keys()) k];
				throw builderErrorAt(node, 'Setting "$key" does not match any parameter of programmable "#' + node.uniqueNodeName + '". Available parameters: ' + availableParams.join(", "));
			}
			return type;
		}

		function resolveReferenceableValue(ref:ReferenceableValue, type):Dynamic {
			return resolveAsParameterType(ref, type, node);
		}

		final retVal:Map<String, ResolvedIndexParameters> = [];
		if (input == null && extraInput == null) {
			this.indexedParams = retVal;
		}

		if (extraInput != null) {
			for (k => v in extraInput) {
				if (!indexedParams.exists(k))
					indexedParams.set(k, v);
			}
		}

		if (resolveExtraInput && extraInput != null) {
			for (key => value in extraInput) {
				if (retVal.exists(key))
					throw builderErrorAt(node, 'extra input "$key=>$value" already exists in input');
				if (Std.isOfType(value, ResolvedIndexParameters)) {
					retVal.set(key, value);
				} else if (Std.isOfType(value, ReferenceableValue)) {
					final ref:ReferenceableValue = cast value;
					final type = getDefsType(key, value);
					final resolved = resolveReferenceableValue(ref, type);
					retVal.set(key, MultiAnimParser.dynamicValueToIndex(key, type, resolved, s -> throw builderError(s, "invalid_param_value")));
				} else {
					final type = getDefsType(key, value);

					retVal.set(key, MultiAnimParser.dynamicValueToIndex(key, type, value, s -> throw builderError(s, "invalid_param_value")));
				}
			}
		}

		if (input != null)
			for (key => value in input) {
				if (Std.isOfType(value, ResolvedIndexParameters)) {
					getDefsType(key, value); // worked out already, but by name like any other
					retVal.set(key, value);
				} else if (Std.isOfType(value, ReferenceableValue)) {
					final ref:ReferenceableValue = value;
					final type = getDefsType(key, value);
					final resolved = resolveReferenceableValue(ref, type);
					retVal.set(key, MultiAnimParser.dynamicValueToIndex(key, type, resolved, s -> throw builderError(s, "invalid_param_value")));
				} else {
					final type = getDefsType(key, value);
					retVal.set(key, MultiAnimParser.dynamicValueToIndex(key, type, value, s -> throw builderError(s, "invalid_param_value")));
				}
			}
		for (key => value in definitions) {
			if (!retVal.exists(key) && value.defaultValue != null)
				retVal[key] = value.defaultValue;
		}

		this.indexedParams = retVal;
	}

	/** Runs `fn` (a ref's nested build for a codegen instance) with `from` — the programmable the
	 *  instance builds — counted as in flight, as it is when the builder builds that programmable:
	 *  a ref back to it is a circular reference in both. Null `from` runs `fn` as is. */
	public function buildingFrom<T>(from:Null<String>, fn:Void -> T):T {
		if (from == null) return fn();
		buildingRefs.push(from);
		final result = try fn() catch (e:Dynamic) {
			buildingRefs.pop();
			throw e;
		}
		buildingRefs.pop();
		return result;
	}

	/** `argsFrom`: the builder whose file writes the staticRef/dynamicRef being built, which works
	 *  out `inputParameters` written as expressions before this builder's state is replaced. */
	public function buildWithParameters(name:String, inputParameters:Map<String, Dynamic>, ?builderParams:BuilderParameters,
			?inheritedParameters:Map<String, ResolvedIndexParameters>, incremental:Bool = false, ?argsFrom:MultiAnimBuilder):BuilderResult {
		// Circular reference guard: staticRef/dynamicRef resolve by recursing back into
		// buildWithParameters, so a chain that re-enters a name already on the stack
		// (A→A, A→B→A, …) would otherwise recurse until the native stack overflows.
		for (inFlight in buildingRefs) {
			if (inFlight == name)
				throw builderError('circular programmable reference: $name', "circular_reference");
		}
		if (argsFrom != null) {
			checkRefArguments(name, inputParameters, argsFrom);
			inputParameters = argsFrom.resolveRefArguments(this, name, inputParameters, builderParams);
		}
		buildingRefs.push(name);

		// A build that is not incremental is a part of the result built round it: what a view in it
		// tells (tellOfView3D) is that result, taken from the builder whose file places it, before
		// this builder's state is replaced
		final savedOuterContext = this.outerContext;
		final savedOuterRebuilt = this.outerRebuilt;
		if (incremental) {
			this.outerContext = null;
			this.outerRebuilt = null;
		} else {
			final from = argsFrom != null ? argsFrom : this;
			final link = from.linkContext();
			final relay = from.unlinkedRebuilt;
			this.outerContext = link != null ? link : from.outerContext;
			this.outerRebuilt = relay != null ? relay : from.outerRebuilt;
		}
		pushBuilderState();
		// A build that is not incremental must not inherit an enclosing incremental build's state: a
		// staticRef built inside one would otherwise register its tracked expressions on the outer
		// context, where they re-resolve against the outer programmable's parameters by name
		// (`staticRef(sail, dir=>e)` inside a programmable with its own `dir` redrew the sail with the
		// outer value). pushBuilderState saved both; popBuilderState restores them.
		if (!incremental) {
			this.incrementalMode = false;
			this.incrementalContext = null;
		}
		// A constant-count repeatable suppresses conditional tracking for its body (its loop-var
		// conditionals are static). That is the body's business, not the programmable a dynamicRef
		// in the body places: built with the flag on, its hidden conditionals were dropped instead
		// of tracked, and setParameter on the row never drew them.
		final savedSuppressConditionalTracking = suppressConditionalTracking;
		suppressConditionalTracking = false;
		try {
			if (builderParams == null)
				builderParams = {callback: defaultCallback};
			else if (builderParams.callback == null)
				builderParams.callback = defaultCallback;
			var node = multiParserResult.nodes.get(name);
			if (node == null) {
				throw BuilderError.of('buildWithParameters $inputParameters: could not find element "$name" to build', "missing_ref");
			}

			final hasParams = inputParameters != null && inputParameters.count() > 0;
			var definitions:ParametersDefinitions = getProgrammableParameterDefinitions(node, hasParams);

			updateIndexedParamsFromDynamicMap(node, inputParameters, definitions, inheritedParameters);
			this.builderParams = builderParams;

			// Enable incremental mode during build
			if (incremental) {
				this.incrementalMode = true;
				this.incrementalContext = new IncrementalUpdateContext(this, indexedParams, builderParams, node);
				// Auto-inject TweenManager for transition support
				if (tweenManager != null)
					this.incrementalContext.setTweenManager(tweenManager);
			}

			var retVal = startBuild(name, node, cast MultiAnimParser.getGridCoordinateSystem(node), cast MultiAnimParser.getHexCoordinateSystem(node), builderParams);

			if (incremental) {
				final ctx = this.incrementalContext;
				retVal.incrementalContext = ctx;
				if (ctx != null) {
					ctx.rootObject = retVal.object;
					#if MULTIANIM_DEV
					// What the caller passed is kept by an in-place hot reload (a dynamicRef site
					// clears these: its inputs are the file's arguments)
					if (inputParameters != null)
						for (k in inputParameters.keys())
							ctx.markSetByCaller(k);
					#end
					// @final constants at the programmable body scope survive the build and
					// must be persisted in the context so setParameter-triggered rebuilds can
					// re-resolve references like `$MY_CONST`. Nested @finals (inside point{},
					// repeatable, etc.) are already cleaned up by cleanupFinalVars and won't
					// appear in indexedParams here — so they're correctly excluded.
					ctx.syncFinalsFromBuilder(indexedParams);
					ctx.applyConditionalChains();
				}
				this.incrementalMode = false;
				this.incrementalContext = null;
			}

			#if MULTIANIM_DEV
			// Store builderParams and captured placeholders for hot reload
			retVal.devBuilderParams = builderParams;
			retVal.devCapturedPlaceholders = devPlaceholderCapture;
			devPlaceholderCapture = [];
			if (retVal.reloadable) {
				if (Std.isOfType(resourceLoader, bh.base.ResourceLoader.CachingResourceLoader)) {
					final cachingLoader = cast(resourceLoader, bh.base.ResourceLoader.CachingResourceLoader);
					if (cachingLoader.hotReloadRegistry != null) {
						retVal.reloadHandle = cachingLoader.hotReloadRegistry.register(sourceName, retVal, name);
					}
				}
			}
			#end

			popBuilderState();
			this.outerContext = savedOuterContext;
			this.outerRebuilt = savedOuterRebuilt;
			suppressConditionalTracking = savedSuppressConditionalTracking;
			buildingRefs.pop();
			return retVal;
		} catch (e:Dynamic) {
			// Keep both stacks balanced if anything inside (startBuild, nested builds, registry,
			// the missing-node early throw, …) throws. Callers like DevBridge.eval_manim and
			// ScreenManager hot-reload swallow per-node errors and continue using the same
			// builder; without this unwind, stateStack and the live indexedParams/currentNode
			// would stay pinned to the failed call's transient state and corrupt every later build.
			popBuilderState();
			this.outerContext = savedOuterContext;
			this.outerRebuilt = savedOuterRebuilt;
			suppressConditionalTracking = savedSuppressConditionalTracking;
			buildingRefs.pop();
			throw e;
		}
	}

	public function hasNode(name:String) {
		return multiParserResult.nodes?.get(name) != null;
	}

	/** Validate all custom filter references against registered FilterManager filters. */
	public function validateCustomFilters():Void {
		if (multiParserResult.customFilterRefs.length > 0) {
			bh.base.FilterManager.validateCustomFilters(multiParserResult.customFilterRefs);
		}
	}

	public function getParameterDefinitions(programmableName:String):ParametersDefinitions {
		final node = multiParserResult.nodes?.get(programmableName);
		if (node == null)
			return new Map();
		return getProgrammableParameterDefinitions(node);
	}

	/** Whether the programmable has a `#elementName` element anywhere in its body (in a conditional
	 *  or a `@switch` arm too), read from the parse, before any build: a widget asks this to know
	 *  whether a design is drawn to its contract (`UIMultiAnimScrollbar.fits`). */
	public function hasNamedElement(programmableName:String, elementName:String):Bool {
		final root = multiParserResult.nodes?.get(programmableName);
		if (root == null)
			return false;
		return hasNamedElementUnder(root, root, elementName);
	}

	// A method, not a local function of hasNamedElement: a local function that calls itself fails
	// null safety on a compilation server's second compile (test/compile-server/twice.sh).
	static function hasNamedElementUnder(node:Node, root:Node, elementName:String):Bool {
		if (node != root && getNameString(node.updatableName) == elementName)
			return true;
		if (node.children != null)
			for (child in node.children)
				if (hasNamedElementUnder(child, root, elementName))
					return true;
		switch node.type {
			case SWITCH(_, arms):
				for (arm in arms)
					for (child in arm.children)
						if (hasNamedElementUnder(child, root, elementName))
							return true;
			default:
		}
		return false;
	}

	/** A build that starts inside a programmable (a slot body, a codegen @switch arm, tileGroup,
	 *  particles or param-dependent repeat body) builds only that subtree, so the @final constants
	 *  that precede `target` along its ancestor chain up to `progNode` are stored into `into` here:
	 *  lazily, as ExpressionAlias (same as evaluateAndStoreFinal), so a param-dependent final
	 *  resolves against `into` when referenced. A name already in `into` is left as it is. */
	function replayEnclosingFinals(target:Node, progNode:Node, into:Map<String, ResolvedIndexParameters>):Void {
		var chainWalk:Null<Node> = target;
		final ancestorChain:Array<Node> = [];
		while (chainWalk != null && chainWalk != progNode) {
			ancestorChain.unshift(chainWalk);
			chainWalk = chainWalk.parent;
		}
		if (chainWalk != progNode)
			return;
		var finalScope = progNode;
		for (next in ancestorChain) {
			for (child in finalScope.children) {
				if (child == next)
					break;
				switch child.type {
					case FINAL_VAR(fname, fexpr):
						if (!into.exists(fname))
							into.set(fname, ExpressionAlias(fexpr));
					default:
				}
			}
			finalScope = next;
		}
	}

	/** Build a parameterized slot's children into its container with incremental mode.
	 *  Used by codegen (via ProgrammableBuilder) for parameterized slots.
	 *  `onRebuilt` runs when the slot rebuilds on its own (`SlotHandle.setParameter`, or a dynamicRef in
	 *  it): the codegen instance's rebuild listeners, as a builder result's slot reaches its own.
	 *  `tweens` animates the slot's transitions (the instance's manager), else this builder's. */
	public function buildSlotContent(programmableName:String, slotName:String,
			parentParams:Map<String, Dynamic>, container:h2d.Object, ?onRebuilt:Void -> Void, ?tweens:TweenManager):SlotHandle {
		final progNode = multiParserResult.nodes.get(programmableName);
		if (progNode == null)
			throw builderError('buildSlotContent: programmable "$programmableName" not found');
		final slotNode = findSlotNode(progNode, slotName);
		if (slotNode == null)
			throw builderError('buildSlotContent: slot "$slotName" not found in "$programmableName"');
		final slotParams = switch slotNode.type {
			case SLOT(params, _): params;
			default: null;
		};
		if (slotParams == null)
			throw builderError('buildSlotContent: slot "$slotName" has no parameters');

		// Capture parent context BEFORE pushBuilderState resets builderParams.
		// Slot children inherit the caller's callback/placeholderObjects and the
		// programmable's grid/hex coordinate systems (resolved via node parent chain).
		final parentBP = this.builderParams;
		final gridCS = MultiAnimParser.getGridCoordinateSystem(slotNode);
		final hexCS = MultiAnimParser.getHexCoordinateSystem(slotNode);
		pushBuilderState();
		try {
			// Build merged params: parent params converted to resolved + slot defaults
			final mergedParams:Map<String, ResolvedIndexParameters> = new Map();
			if (parentParams != null) {
				final progDefs = getProgrammableParameterDefinitions(progNode, false);
				for (key => value in parentParams) {
					final def = progDefs.get(key);
					if (def != null) {
						mergedParams.set(key, dynamicToResolvedWithDef(def.type, value));
					} else {
						mergedParams.set(key, dynamicToResolvedInferred(value));
					}
				}
			}
			// Merge slot parameter defaults
			for (key => def in slotParams) {
				if (def.defaultValue != null && !mergedParams.exists(key))
					mergedParams.set(key, def.defaultValue);
			}
			// Enclosing @final constants are in scope inside slot bodies (finals declared
			// after the slot were rejected at parse time).
			replayEnclosingFinals(slotNode, progNode, mergedParams);
			this.indexedParams = mergedParams;

			// Create incremental context for the slot
			final builderParams:BuilderParameters = {
				callback: (parentBP != null && parentBP.callback != null) ? parentBP.callback : defaultCallback,
				placeholderObjects: parentBP != null ? parentBP.placeholderObjects : null,
				scene: parentBP != null ? parentBP.scene : null,
			};
			this.builderParams = builderParams;
			final slotCtx = new IncrementalUpdateContext(this, mergedParams, builderParams, slotNode);
			slotCtx.rootObject = container;
			final slotTweens:Null<TweenManager> = tweens != null ? tweens : tweenManager;
			if (slotTweens != null)
				slotCtx.setTweenManager(slotTweens);
			if (onRebuilt != null)
				slotCtx.addRebuildListener(onRebuilt);
			this.incrementalMode = true;
			this.incrementalContext = slotCtx;

			// Build slot children into container
			final internalResults:InternalBuilderResults = {names: new Map(), interactives: [], slots: [], dynamicRefs: new Map(), htmlTextsWithLinks: []};
			final slotChildren = resolveConditionalChildren(slotNode.children);
			final losingChainArms = computeLosingChainArms(slotChildren);
			for (i in 0...slotChildren.length) {
				pendingChainArmLosing = losingChainArms != null && losingChainArms[i];
				build(slotChildren[i], ObjectMode(container), cast gridCS, cast hexCS, internalResults, builderParams);
			}

			// Slot-body @finals were evaluated after slotCtx snapshotted its params — sync so
			// SlotHandle.setParameter re-resolution can still see them (mirrors the runtime slot path)
			slotCtx.syncFinalsFromBuilder(indexedParams);

			popBuilderState();

			// Find slotContent child if present
			var slotContentTarget:Null<h2d.Object> = null;
			for (i in 0...container.numChildren) {
				if (Std.downcast(container.getChildAt(i), SlotContentRoot) != null) {
					slotContentTarget = container.getChildAt(i);
					break;
				}
			}
			final handle = new SlotHandle(container, slotCtx, slotContentTarget);
			// Persist the per-slot IR so getInteractives / getUpdatable / etc. can reach decoration
			// registrations. Without this, codegen instances built via buildParameterizedSlot
			// would have no API path to interactives, names, sub-slots, dynamicRefs or
			// htmlTextsWithLinks declared inside the slot decoration body.
			handle.ir = internalResults;
			return handle;
		} catch (e:Dynamic) {
			// Keep the state stack balanced and the live indexedParams restored on any
			// throw — same unwind contract as buildWithParameters
			popBuilderState();
			throw e;
		}
	}

	private static function findSlotNode(node:Node, slotName:String):Null<Node> {
		for (child in node.children) {
			switch child.type {
				case SLOT(params, _) if (params != null):
					switch child.updatableName {
						case UNTObject(name) | UNTUpdatable(name) if (name == slotName):
							return child;
						case UNTIndexed(baseName, _) if (baseName == slotName):
							return child;
						case UNTIndexed2D(baseName, _, _) if (baseName == slotName):
							return child;
						default:
					}
				default:
					final found = findSlotNode(child, slotName);
					if (found != null) return found;
			}
		}
		return null;
	}

	private static function dynamicToResolvedWithDef(type:DefinitionType, value:Dynamic):ResolvedIndexParameters {
		return switch type {
			case PPTEnum(values):
				// Codegen passes enum index as Int — convert back to Index(idx, name)
				if (Std.isOfType(value, Int)) {
					final idx:Int = cast value;
					Index(idx, values[idx]);
				} else {
					// String value — look up index
					final s:String = cast value;
					Index(values.indexOf(s), s);
				}
			case PPTBool | PPTInt | PPTUnsignedInt | PPTRange(_, _) | PPTColor | PPTHexDirection | PPTGridDirection:
				Value(cast value);
			case PPTFloat:
				ValueF(cast value);
			case PPTString:
				StringValue(cast value);
			case PPTFlags(_):
				Flag(cast value);
			case PPTArray:
				#if !macro
				if (value != null && !Std.isOfType(value, Array))
					throw BuilderError.of('PPTArray parameter requires Array, got: $value');
				#end
				ArrayString(cast value);
			case PPTTile:
				#if !macro
				if (Std.isOfType(value, h2d.Tile))
					TileSourceValue(TSTile(value));
				else if (Std.isOfType(value, ResolvedIndexParameters))
					cast value;
				else
					throw BuilderError.of('PPTTile parameter requires h2d.Tile, got: $value');
				#else
				StringValue(Std.string(value));
				#end
		};
	}

	private static function dynamicToResolvedInferred(value:Dynamic):ResolvedIndexParameters {
		if (Std.isOfType(value, Int)) return Value(cast value);
		if (Std.isOfType(value, Float)) return ValueF(cast value);
		if (Std.isOfType(value, String)) return StringValue(cast value);
		// a codegen runtime repeat's frame picture (`tiles($t, …)`), for a named element built here
		if (Std.isOfType(value, h2d.Tile)) return TileSourceValue(TSTile(cast value));
		return Value(cast value);
	}

	/** Rebuild a @switch arm into its container. Tears down the old arm and builds the new one.
	 *  Used by ProgrammableBuilder.rebuildSwitchArm for codegen lazy switch.
	 *  switchOrdinal is the N-th SWITCH node in DFS order of the programmable's tree.
	 *  When `sink` is provided, the arm's InternalBuilderResults are stored there instead of being
	 *  discarded — letting callers look up indexed names / slots / interactives declared inside arms.
	 *  On arm swap, the sink is cleaned up (removeRegistrationsUnder must run BEFORE removeChildren
	 *  so parent links are still intact). */
	function rebuildSwitchArmByOrdinal(programmableName:String, switchOrdinal:Int, armIndex:Int, container:h2d.Object,
			parentParams:Map<String, Dynamic>, ?sink:SwitchArmResults):Void {
		final progNode = multiParserResult.nodes.get(programmableName);
		if (progNode == null) throw builderError('programmable "$programmableName" not found');
		final switchNode = findNthSwitchNode(progNode, switchOrdinal);
		if (switchNode == null) throw builderError('switch node #$switchOrdinal not found in "$programmableName"');
		final arms = switch switchNode.type {
			case SWITCH(_, a): a;
			default: throw builderError('node #$switchOrdinal is not a SWITCH node');
		};
		// Drop registrations from the previous arm BEFORE removeChildren (needs intact parent chain).
		// Only IR collections are cleaned here — the arm build path runs with incrementalMode=false,
		// so there are no trackedExpressions or dynamicRefBindings to reap.
		if (sink != null) {
			MultiAnimBuilder.removeRegistrationsUnder(sink.ir, container);
			sink.inPlace = null;
		}
		// the exts of the arm taken away are gone for good
		Extensions.disposeUnder(container);
		container.removeChildren();
		if (armIndex >= 0 && armIndex < arms.length) {
			final arm = arms[armIndex];
			// Arm children inherit the programmable's grid/hex coordinate systems (resolved via node parent chain)
			final gridCS = MultiAnimParser.getGridCoordinateSystem(switchNode);
			final hexCS = MultiAnimParser.getHexCoordinateSystem(switchNode);
			final savedSink = armShaderSink;
			final recorded:Null<ArmRecorded> = sink != null ? {shaders: [], exts: []} : null;
			// Captured before pushBuilderState resets builderParams
			final parentBP = this.builderParams;
			final savedUnlinked = unlinkedRebuilt;
			final savedUnlinkedTweens = unlinkedTweens;
			pushBuilderState();
			try {
				final bp = enterSwitchArmState(progNode, switchNode, parentParams, parentBP);
				final ir:InternalBuilderResults = sink != null
					? sink.ir
					: {names: new Map(), interactives: [], slots: [], dynamicRefs: new Map(), htmlTextsWithLinks: []};
				armShaderSink = recorded;
				unlinkedRebuilt = sink != null ? sink.onChildRebuilt : null;
				unlinkedTweens = sink != null ? sink.tweenManager : null;
				for (child in resolveConditionalChildren(arm.children))
					build(child, ObjectMode(container), cast gridCS, cast hexCS, ir, bp);
				unlinkedRebuilt = savedUnlinked;
				unlinkedTweens = savedUnlinkedTweens;
				armShaderSink = savedSink;
				// The arm's shaders a later change sets in place (setSwitchArmInPlace), worked out with
				// the arm's parameters and @finals still in place
				if (sink != null && recorded != null)
					sink.inPlace = armInPlaceOf(arm, recorded);
				popBuilderState();
			} catch (e:Dynamic) {
				// Keep the state stack balanced and the live indexedParams restored on any
				// throw — same unwind contract as buildWithParameters
				unlinkedRebuilt = savedUnlinked;
				unlinkedTweens = savedUnlinkedTweens;
				armShaderSink = savedSink;
				popBuilderState();
				throw e;
			}
		}
	}

	/** The state a codegen `@switch` arm is built or set in, after pushBuilderState: the instance's
	 *  parameters as the builder holds them, the @finals around the switch replayed, the caller's
	 *  callback and placeholders (`parentBP`, the builderParams before the push). */
	function enterSwitchArmState(progNode:Node, switchNode:Node, parentParams:Map<String, Dynamic>, parentBP:Null<BuilderParameters>):BuilderParameters {
		final resolvedParams:Map<String, ResolvedIndexParameters> = new Map();
		final progDefs = getProgrammableParameterDefinitions(progNode, false);
		for (key => value in parentParams) {
			final def = progDefs.get(key);
			if (def != null)
				resolvedParams.set(key, dynamicToResolvedWithDef(def.type, value));
			else
				resolvedParams.set(key, dynamicToResolvedInferred(value));
		}
		replayEnclosingFinals(switchNode, progNode, resolvedParams);
		this.indexedParams = resolvedParams;
		this.incrementalMode = false;
		this.incrementalContext = null;
		final bp:BuilderParameters = {
			callback: (parentBP != null && parentBP.callback != null) ? parentBP.callback : defaultCallback,
			placeholderObjects: parentBP != null ? parentBP.placeholderObjects : null,
			scene: parentBP != null ? parentBP.scene : null,
		};
		this.builderParams = bp;
		return bp;
	}

	/** A codegen `@switch` arm's shaders set in place for a change of `changedParam` that only they
	 *  see (`sink.setsInPlace(changedParam)`, worked out as the arm was built). False when the arm
	 *  must be built again instead (rebuildSwitchArmByOrdinal). Used by ProgrammableBuilder. */
	function setSwitchArmInPlace(programmableName:String, switchOrdinal:Int, parentParams:Map<String, Dynamic>, sink:SwitchArmResults,
			changedParam:String):Bool {
		final inPlace = sink.inPlace;
		if (inPlace == null || inPlace.params.indexOf(changedParam) < 0)
			return false;
		final progNode = multiParserResult.nodes.get(programmableName);
		if (progNode == null) throw builderError('programmable "$programmableName" not found');
		final switchNode = findNthSwitchNode(progNode, switchOrdinal);
		if (switchNode == null) throw builderError('switch node #$switchOrdinal not found in "$programmableName"');
		final parentBP = this.builderParams;
		pushBuilderState();
		try {
			enterSwitchArmState(progNode, switchNode, parentParams, parentBP);
			setArmShadersInPlace(inPlace, r -> r == changedParam);
			popBuilderState();
		} catch (e:Dynamic) {
			popBuilderState();
			throw e;
		}
		return true;
	}

	/** Find the N-th SWITCH node in DFS order within a node tree. */
	private static function findNthSwitchNode(node:Node, ordinal:Int):Null<Node> {
		var count = [0]; // boxed counter for recursion
		return findNthSwitchNodeImpl(node, ordinal, count);
	}

	private static function findNthSwitchNodeImpl(node:Node, ordinal:Int, count:Array<Int>):Null<Node> {
		switch node.type {
			case SWITCH(_, _):
				if (count[0] == ordinal) return node;
				count[0]++;
			default:
		}
		if (node.children != null) {
			for (child in node.children) {
				final found = findNthSwitchNodeImpl(child, ordinal, count);
				if (found != null) return found;
			}
		}
		return null;
	}

	/** Walk a subtree and mark `$param` refs inside slots that the fallback-build path leaves
	 *  unwired (INTERACTIVE id/metadata, STATEANIM/STATEANIM_CONSTRUCT selectors + animName/fps,
	 *  DYNAMIC_REF/STATIC_REF target + parameters, TILEMAP_FILL terrain and size, plus per-node pos / scale / rotation / alpha
	 *  / tint / filter and the other body type-specific RVs) as untracked on `ctx`. Used when
	 *  the main build walk runs with `incrementalMode=false` — e.g. children of a param-dependent
	 *  repeat — so `trackIncrementalExpressions` (the normal caller of ctx.markParamUntracked)
	 *  is skipped AND no incremental wiring (trackDynamicRef, trackDynamicName, trackConditional,
	 *  trackExpression for pos/scale/...) is established. The body is only rebuilt when refs in
	 *  the repeat's `repeatParamRefs` change; any other body-only ref is silently stale. Marking
	 *  them untracked here turns setParameter into a clean rejection rather than a silent no-op.
	 *
	 *  `excludeVar` is the repeat's loop-var name (never a user-settable parameter).
	 *  `rebuildRefs` lists refs that ARE already wired to fire a rebuild (iterator-spec count /
	 *  range bounds, plus child conditional refs collected via collectChildConditionalParamRefs).
	 *  Those refs trigger a full body rebuild on change and must NOT be marked untracked.
	 *
	 *  Conditional refs on body children are intentionally NOT marked here — the caller folds
	 *  them into `rebuildRefs` via collectChildConditionalParamRefs, so a setParameter on a
	 *  conditional gate triggers the body rebuild rather than throwing. */
	function markUntrackedParamsInSubtree(node:Null<Node>, ctx:IncrementalUpdateContext, excludeVar:Null<String>, rebuildRefs:Array<String>):Void {
		if (node == null || ctx == null) return;
		// A @final is followed to its params first: one that a rebuild trigger reaches is not frozen
		inline function markRefs(rv:ReferenceableValue, reason:String):Void {
			if (rv == null) return;
			final refs:Array<String> = [];
			collectParamRefs(rv, refs);
			for (r in expandFinalAliases(refs)) {
				if (r == excludeVar) continue;
				if (indexedParams.get(r)?.match(ExpressionAlias(_)) == true) continue;
				if (rebuildRefs != null && rebuildRefs.indexOf(r) >= 0) continue;
				ctx.markParamUntracked(r, reason);
			}
		}
		inline function markRefList(refs:Array<String>, reason:String):Void {
			for (r in expandFinalAliases(refs)) {
				if (indexedParams.get(r)?.match(ExpressionAlias(_)) == true) continue;
				if (r == excludeVar) continue;
				if (rebuildRefs != null && rebuildRefs.indexOf(r) >= 0) continue;
				ctx.markParamUntracked(r, reason);
			}
		}
		switch node.type {
			case INTERACTIVE(_, _, id, _, metadata):
				markRefs(id, "interactive id");
				if (metadata != null) {
					for (entry in metadata) {
						markRefs(entry.key, "interactive metadata key");
						markRefs(entry.value, "interactive metadata value");
					}
				}
			case STATEANIM(filename, _, selectorReferences, seek):
				markRefs(filename, "stateanim file");
				if (selectorReferences != null) {
					for (k => v in selectorReferences)
						markRefs(v, 'stateanim selector "$k"');
				}
				if (seek != null)
					markRefs(StateAnimSeekTools.value(seek), StateAnimSeekTools.reason(seek));
			case STATEANIM_CONSTRUCT(_, construct, _):
				if (construct != null) {
					for (key => value in construct) {
						switch value {
							case IndexedSheet(_, animName, fps, _, _):
								markRefs(animName, 'stateanim_construct animName "$key"');
								markRefs(fps, 'stateanim_construct fps "$key"');
						}
					}
				}
			case DYNAMIC_REF(_, programmableRef, parameters):
				markRefs(programmableRef, "param-dep repeat: dynamicRef target");
				if (parameters != null)
					for (_ => value in parameters)
						markRefs(value, "param-dep repeat: dynamicRef parameter");
			case STATIC_REF(_, programmableRef, parameters):
				markRefs(programmableRef, "param-dep repeat: staticRef target");
				if (parameters != null)
					for (_ => value in parameters)
						markRefs(value, "param-dep repeat: staticRef parameter");
			case TILEMAP_FILL(_, _, terrain, cols, rows):
				markRefs(terrain, "param-dep repeat: tilemap fill terrain");
				markRefs(cols, "param-dep repeat: tilemap fill cols");
				markRefs(rows, "param-dep repeat: tilemap fill rows");
			case VIEW3D(def):
				for (v in [def.scene, def.width, def.height, def.speed, def.clear])
					if (v != null)
						markRefs(v, "param-dep repeat: view3d setting");
			case MODEL3D(def):
				for (v in Model3DTools.values(def))
					markRefs(v, "param-dep repeat: model3d setting");
			default:
		}
		// Position + extended-form refs on the node itself — body-only props have no rebuild
		// trigger unless folded into rebuildRefs by the caller.
		if (node.pos != null) {
			final posRefs:Array<String> = [];
			collectCoordinateParamRefs(node.pos, posRefs);
			markRefList(posRefs, "param-dep repeat: child position");
		}
		if (node.scale != null) markRefs(node.scale, "param-dep repeat: child scale");
		if (node.scaleY != null) markRefs(node.scaleY, "param-dep repeat: child scale");
		if (node.rotation != null) markRefs(node.rotation, "param-dep repeat: child rotation");
		if (node.alpha != null) markRefs(node.alpha, "param-dep repeat: child alpha");
		if (node.tint != null) markRefs(node.tint, "param-dep repeat: child tint");
		if (node.filter != null) {
			final filterRefs:Array<String> = [];
			collectFilterParamRefs(node.filter, filterRefs);
			markRefList(filterRefs, "param-dep repeat: child filter");
		}
		if (node.children != null) {
			for (child in node.children)
				markUntrackedParamsInSubtree(child, ctx, excludeVar, rebuildRefs);
		}
	}

	/** After markUntrackedParamsInSubtree, which names the slot for the kinds it knows: every other
	 *  param the body of a param-dependent repeat uses (a text, a tile, a size, a graphics value…;
	 *  collectNodeParamRefs reads every kind) is frozen as well, built again only when a param in
	 *  `rebuildRefs` changes. A name that is no param of the context (a loop variable, an inner
	 *  repeat's) is left alone. */
	function markUntrackedBodyParams(children:Array<Node>, ctx:IncrementalUpdateContext, rebuildRefs:Array<String>):Void {
		if (children == null || ctx == null) return;
		final bodyRefs:Array<String> = [];
		for (child in children)
			for (r in collectNodeParamRefs(child))
				if (bodyRefs.indexOf(r) < 0) bodyRefs.push(r);
		for (r in expandFinalAliases(bodyRefs)) {
			if (indexedParams.get(r)?.match(ExpressionAlias(_)) == true) continue;
			if (rebuildRefs.indexOf(r) >= 0) continue;
			if (!ctx.hasParameter(r) || ctx.isParamUntracked(r)) continue;
			ctx.markParamUntracked(r, "param-dep repeat: a value in its body");
		}
	}

	/** Build a single node in isolation, returning the resulting h2d.Object.
	 *  Used by ProgrammableBuilder.buildNodeByUniqueName for forwarding unsupported
	 *  repeatable node types to the builder at runtime. */
	function buildSingleNode(node:Node):Null<h2d.Object> {
		final parent = new h2d.Object();
		final ir:InternalBuilderResults = {names: [], interactives: [], slots: [], dynamicRefs: new Map(), htmlTextsWithLinks: []};
		build(node, ObjectMode(parent), cast null, cast null, ir, builderParams);
		return if (parent.numChildren > 0) parent.getChildAt(0) else null;
	}

	/** Build a single node with an explicit parent params map. Mirrors rebuildSwitchArmByOrdinal's
	 *  state setup so `$param` and loop-var refs inside the subtree resolve correctly. Used by the
	 *  codegen runtime-rebuild fallback in param-dependent repeatable bodies (INTERACTIVE, SLOT,
	 *  SWITCH, nested REPEAT, etc. — any kind that generateRuntimeChildExprs can't handle inline).
	 *
	 *  progNode carries the parameter type definitions; parentParams supplies the runtime values
	 *  (programmable params + current loop-var iteration). */
	/** Builds `node` with `parentParams` as its scope; returns what it made, the first object of it.
	 *  With `into` the node is built into that object as the builder places it (a repeat with no
	 *  container of its own puts every item there) and null is returned. */
	public function buildSingleNodeWithParams(node:Node, progNode:Node, parentParams:Map<String, Dynamic>, ?sink:SwitchArmResults,
			?into:h2d.Object):Null<h2d.Object> {
		final parentBP = this.builderParams;
		final gridCS = MultiAnimParser.getGridCoordinateSystem(node);
		final hexCS = MultiAnimParser.getHexCoordinateSystem(node);
		final savedUnlinked = unlinkedRebuilt;
		final savedUnlinkedTweens = unlinkedTweens;
		pushBuilderState();
		try {
			final resolvedParams:Map<String, ResolvedIndexParameters> = new Map();
			final progDefs = getProgrammableParameterDefinitions(progNode, false);
			for (key => value in parentParams) {
				final def = progDefs.get(key);
				if (def != null)
					resolvedParams.set(key, dynamicToResolvedWithDef(def.type, value));
				else
					resolvedParams.set(key, dynamicToResolvedInferred(value));
			}
			replayEnclosingFinals(node, progNode, resolvedParams);
			this.indexedParams = resolvedParams;
			this.incrementalMode = false;
			this.incrementalContext = null;
			final bp:BuilderParameters = {
				callback: (parentBP != null && parentBP.callback != null) ? parentBP.callback : defaultCallback,
				placeholderObjects: parentBP != null ? parentBP.placeholderObjects : null,
				scene: parentBP != null ? parentBP.scene : null,
			};
			this.builderParams = bp;
			final parent = into != null ? into : new h2d.Object();
			// When a sink is supplied (param-dependent repeat body), register the node's slots /
			// dynamicRefs / indexed names into it so the codegen instance dispatchers stay able to
			// resolve them; otherwise discard into a throwaway IR (callers that only need the object).
			final ir:InternalBuilderResults = sink != null
				? sink.ir
				: {names: [], interactives: [], slots: [], dynamicRefs: new Map(), htmlTextsWithLinks: []};
			unlinkedRebuilt = sink != null ? sink.onChildRebuilt : null;
			unlinkedTweens = sink != null ? sink.tweenManager : null;
			build(node, ObjectMode(parent), cast gridCS, cast hexCS, ir, bp);
			unlinkedRebuilt = savedUnlinked;
			unlinkedTweens = savedUnlinkedTweens;
			popBuilderState();
			return if (into != null) null else if (parent.numChildren > 0) parent.getChildAt(0) else null;
		} catch (e:Dynamic) {
			// Keep the state stack balanced and the live indexedParams restored on any
			// throw — same unwind contract as buildWithParameters
			unlinkedRebuilt = savedUnlinked;
			unlinkedTweens = savedUnlinkedTweens;
			popBuilderState();
			throw e;
		}
	}

	/** The content of a root `programmable tilegroup(…)` baked into one TileGroup with `params`, as
	 *  `startBuild` bakes it, without the root's own position and properties (codegen puts those on
	 *  its instance). Param conditionals inside are refused (`tilegroup_conditional`). */
	public function buildTileGroupRootWithParams(progNode:Node, params:Map<String, Dynamic>):TileGroup {
		final parentBP = this.builderParams;
		final gridCS = MultiAnimParser.getGridCoordinateSystem(progNode);
		final hexCS = MultiAnimParser.getHexCoordinateSystem(progNode);
		pushBuilderState();
		try {
			final resolvedParams:Map<String, ResolvedIndexParameters> = new Map();
			final progDefs = getProgrammableParameterDefinitions(progNode, false);
			for (key => value in params) {
				final def = progDefs.get(key);
				resolvedParams.set(key, def != null ? dynamicToResolvedWithDef(def.type, value) : dynamicToResolvedInferred(value));
			}
			this.indexedParams = resolvedParams;
			this.incrementalMode = false;
			this.incrementalContext = null;
			final bp:BuilderParameters = {
				callback: (parentBP != null && parentBP.callback != null) ? parentBP.callback : defaultCallback,
				placeholderObjects: parentBP != null ? parentBP.placeholderObjects : null,
				scene: parentBP != null ? parentBP.scene : null,
			};
			this.builderParams = bp;
			this.currentNode = progNode;
			for (child in progNode.children)
				validateTileGroupSubtree(child, []);
			final tg = new TileGroup();
			for (child in resolveConditionalChildren(progNode.children, true))
				buildTileGroup(child, tg, new Point(0, 0), cast gridCS, cast hexCS, bp);
			popBuilderState();
			return tg;
		} catch (e:Dynamic) {
			popBuilderState();
			throw e;
		}
	}

	/** Evict a repeat-body sink's registrations for objects under `container`, mirroring the
	 *  @switch arm cleanup in rebuildSwitchArmByOrdinal. Codegen's _rebuildRepeat_X calls this
	 *  BEFORE container.removeChildren() (parent links must still be intact) so slots / dynamicRefs
	 *  / indexed names from the previous iteration count are dropped — and stale SlotHandles marked
	 *  disposed — before the body is rebuilt into the same sink. */
	public function resetRepeatSink(sink:SwitchArmResults, container:h2d.Object):Void {
		MultiAnimBuilder.removeRegistrationsUnder(sink.ir, container);
		// the exts of the iterations built again are gone for good
		Extensions.disposeUnder(container);
	}

	function loadTileImpl(sheetName:String, tilename:String, ?index:Int) {
		final sheet = getOrLoadSheet(sheetName);
		if (sheet == null)
			throw builderError('sheet $sheetName could not be loaded');

		final tile = if (index != null) {
			final arr = sheet.getAnim(tilename);
			if (arr == null)
				throw builderError('tile $tilename, index $index sheet $sheetName could not be loaded');
			if (index < 0 || index >= arr.length)
				throw builderError('tile $tilename from sheet $sheetName does not have tile index $index, should be [0, ' + (arr.length - 1) + ']');
			arr[index];
		} else {
			final t = sheet.get(tilename);
			if (t == null)
				throw builderError('tile $tilename in sheet $sheetName could not be loaded');
			t;
		}

		return tile;
	}

	/** Frame `index` (0) of the nine-patch `tilename` in `sheetName`, as a fresh `ScaleGrid`. */
	function load9Patch(sheetName:String, tilename:String, index:Int = 0):h2d.ScaleGrid {
		final sheet = getOrLoadSheet(sheetName);
		if (sheet == null)
			throw builderError('sheet $sheetName could not be loaded');

		final ninePatch = try sheet.getNinePatch(tilename, index) catch (e:String) throw builderError('tile $tilename in sheet $sheetName: $e');
		if (ninePatch == null)
			throw builderError(index == 0 ? 'tile $tilename in sheet $sheetName could not be loaded' : 'tile $tilename in sheet $sheetName has no frame $index');
		return ninePatch;
	}

	/** Every frame of the nine-patch `tilename`, played in a loop at `fps`. */
	function load9PatchAnimated(sheetName:String, tilename:String, fps:Float):bh.base.AnimatedScaleGrid {
		final sheet = getOrLoadSheet(sheetName);
		if (sheet == null)
			throw builderError('sheet $sheetName could not be loaded');
		return try bh.base.AnimatedScaleGrid.fromAtlas(sheet, sheetName, tilename, fps) catch (e:String) throw builderError(e);
	}

	// ---- Cursors ----

	/** The cursors of the `#name cursor { … }` block, by name, each made from its tile's pixels
	 *  (`CursorManager.cursorFromTile`); nothing is registered. */
	public function buildCursors(name:String):Map<String, hxd.Cursor> {
		final node = multiParserResult.nodes.get(name);
		if (node == null)
			throw builderError('could not get cursor node #$name');
		return switch node.type {
			case CURSORS(cursors):
				final out = new Map<String, hxd.Cursor>();
				for (def in cursors) {
					this.currentNode = node;
					final tile = loadTileSource(def.tile);
					try {
						out.set(def.name, bh.base.CursorManager.cursorFromTile(tile, def.hotX, def.hotY));
					} catch (e:String) {
						throw builderErrorAt(node, 'cursor "' + def.name + '": $e', "cursor_tile");
					}
				}
				out;
			default: throw builderErrorAt(node, '$name has to be a cursor block');
		}
	}

	// ---- Sounds ----

	/** The `#name sounds { … }` block as parsed: what `ScreenManager.audio` takes as a bank
	 *  (`audio.addBank(name, builder.buildSounds(name))`, done for every block of a file as it loads). */
	public function buildSounds(name:String):SoundsDef {
		final node = multiParserResult.nodes.get(name);
		if (node == null)
			throw builderError('could not get sounds node #$name');
		return switch node.type {
			case SOUNDS(def): def;
			default: throw builderErrorAt(node, '$name has to be a sounds block');
		}
	}

	/** The `#name mix { … }` block as parsed: what `ScreenManager.audio` takes as its mix. */
	public function buildMix(name:String):MixDef {
		final node = multiParserResult.nodes.get(name);
		if (node == null)
			throw builderError('could not get mix node #$name');
		return switch node.type {
			case MIX(def): def;
			default: throw builderErrorAt(node, '$name has to be a mix block');
		}
	}

	/** The `#name music { … }` block as parsed: what `ScreenManager.audio` takes as tracks `name.track`. */
	public function buildMusic(name:String):MusicDef {
		final node = multiParserResult.nodes.get(name);
		if (node == null)
			throw builderError('could not get music node #$name');
		return switch node.type {
			case MUSIC(def): def;
			default: throw builderErrorAt(node, '$name has to be a music block');
		}
	}

	/** The root blocks the file marks `export` (`#knight export programmable(…)`), in the order
	 *  written; empty when it marks none (`MultiAnimResultTools.exportedNames`). Only a list:
	 *  every block builds and imports alike, exported or not. */
	public function exportedNames():Array<String> {
		return MultiAnimParser.MultiAnimResultTools.exportedNames(multiParserResult);
	}

	/** A root block's `///` doc, or its parameter's (`param`), or that enum parameter's choice's
	 *  (`choice`); null when it has none (`MultiAnimResultTools.docOf`). */
	public function docOf(block:String, ?param:String, ?choice:String):Null<String> {
		return MultiAnimParser.MultiAnimResultTools.docOf(multiParserResult, block, param, choice);
	}

	/** The `///` doc comment of a sound of a `sounds` block or a track of a `music` block of this
	 *  file; null when it has none (`MultiAnimResultTools.soundDocOf`). */
	public function soundDocOf(block:String, name:String):Null<String> {
		return MultiAnimParser.MultiAnimResultTools.soundDocOf(multiParserResult, block, name);
	}

	/** The names of every `music { }` block in the file. */
	public function musicBlockNames():Array<String> {
		final names:Array<String> = [];
		for (name => node in multiParserResult.nodes)
			if (node.type.match(MUSIC(_)))
				names.push(name);
		return names;
	}

	/** The names of every `mix { }` block in the file. */
	public function mixBlockNames():Array<String> {
		final names:Array<String> = [];
		for (name => node in multiParserResult.nodes)
			if (node.type.match(MIX(_)))
				names.push(name);
		return names;
	}

	/** The names of every `sounds { }` block in the file. */
	public function soundBlockNames():Array<String> {
		final names:Array<String> = [];
		for (name => node in multiParserResult.nodes)
			if (node.type.match(SOUNDS(_)))
				names.push(name);
		return names;
	}

	/** The names of every `cursor { }` block in the file. */
	public function cursorBlockNames():Array<String> {
		final names:Array<String> = [];
		for (name => node in multiParserResult.nodes)
			if (node.type.match(CURSORS(_)))
				names.push(name);
		return names;
	}

	/** The builders of the files this one imports (`import "file" as "name"`), loaded with it;
	 *  empty when it was parsed with no loader. */
	public function importedBuilders():Array<MultiAnimBuilder> {
		return [for (_ => imported in multiParserResult.imports) (imported : MultiAnimBuilder)];
	}

	#if MULTIANIM_DEV
	/** The files this one imports, each by its path as the import writes it (what the loader was asked
	 *  for), with the builder it builds of that file from. */
	public function importedFiles():Map<String, MultiAnimBuilder> {
		final files = new Map<String, MultiAnimBuilder>();
		final paths = multiParserResult.importPaths;
		if (paths != null)
			for (alias => path in paths) {
				final imported:Null<MultiAnimBuilder> = multiParserResult.imports.get(alias);
				if (imported != null)
					files.set(path, imported);
			}
		return files;
	}

	/** A file was read again (a hot reload): where this one imports it, what it builds of it from now
	 *  on is built from `next`. The import is known by the builder it was loaded with (`was`), or by
	 *  its path as the import writes it. */
	public function importReplaced(path:String, was:Null<MultiAnimBuilder>, next:MultiAnimBuilder):Void {
		final imports = multiParserResult.imports;
		final paths = multiParserResult.importPaths;
		for (alias in [for (k in imports.keys()) k]) {
			final has:Null<MultiAnimBuilder> = imports.get(alias);
			if (has == null || has == next)
				continue;
			if ((was != null && has == was) || (paths != null && paths.get(alias) == path))
				imports.set(alias, next);
		}
	}
	#end

	/** The error `registerCursors` would end with for a name, thrown: a cursor of the file named as
	 *  one another file, or code, registered (`name_taken`). Nothing is changed. */
	public function checkCursorNames():Void {
		for (name in cursorBlockNames()) {
			final node = multiParserResult.nodes.get(name);
			if (node == null)
				continue;
			switch node.type {
				case CURSORS(cursors):
					for (def in cursors) {
						final clash = bh.base.CursorManager.clashOf(def.name, sourceName);
						if (clash != null)
							throw builderErrorAt(node, clash, "name_taken");
					}
				default:
			}
		}
	}

	/** Registers every cursor of every `cursor { }` block in the file with `CursorManager`, under
	 *  its name, so `cursor => "name"` on an interactive and `CursorManager.getCursor(name)` find
	 *  it. `ScreenManager.buildFromResource` does this when a file loads (and again on reload), for
	 *  the files it imports too. A name another file (or code) registered is an error naming both;
	 *  this file's own are replaced (`RegisteredNames`), and those it has no more are dropped.
	 *  Every name is checked before one is registered (`checkCursorNames`). */
	public function registerCursors():Int {
		checkCursorNames();
		var count = 0;
		final registered:Array<String> = [];
		for (name in cursorBlockNames()) {
			final node = multiParserResult.nodes.get(name);
			if (node == null)
				continue;
			switch node.type {
				case CURSORS(cursors):
					for (def in cursors) {
						this.currentNode = node;
						final tile = loadTileSource(def.tile);
						try {
							bh.base.CursorManager.registerTileCursor(def.name, tile, def.hotX, def.hotY, sourceName);
						} catch (e:String) {
							throw builderErrorAt(node, 'cursor "' + def.name + '": $e', "cursor_tile");
						}
						registered.push(def.name);
						count++;
					}
				default:
			}
		}
		bh.base.CursorManager.unregisterDroppedBy(sourceName, registered);
		return count;
	}

	function getOrLoadSheet(sheetName:String):IAtlas2 {
		// Check inline atlas2 definitions first
		var inlineAtlas = inlineAtlases.get(sheetName);
		if (inlineAtlas != null)
			return inlineAtlas;

		// Try to resolve from parsed ATLAS2 node
		inlineAtlas = resolveInlineAtlas(sheetName);
		if (inlineAtlas != null)
			return inlineAtlas;

		// Fall back to resource loader
		return resourceLoader.loadSheet2(sheetName);
	}

	function resolveInlineAtlas(name:String):Null<IAtlas2> {
		final node = multiParserResult.nodes.get(name);
		if (node == null) return null;

		switch node.type {
			case ATLAS2(atlas2Def):
				// Load source tile
				final sourceTile:h2d.Tile = switch atlas2Def.source {
					case A2SFile(filename):
						resourceLoader.loadTile(resolveAsString(filename));
					case A2SSheet(sheetName):
						final sheet = resourceLoader.loadSheet2(resolveAsString(sheetName));
						if (sheet == null)
							throw builderError('atlas2: could not load sheet "' + resolveAsString(sheetName) + '"');
						sheet.getSourceTile();
				}

				if (sourceTile == null)
					throw builderError('atlas2 "$name": could not load source tile');

				// Build contents map from entries
				final contents:Map<String, Array<AtlasEntry>> = [];
				for (entry in atlas2Def.entries) {
					final t = sourceTile.sub(entry.x, entry.y, entry.w, entry.h, 0, 0);
					final _idx = entry.index; final idx:Int = _idx != null ? _idx : 0;
					final _ox = entry.offsetX; final offsetX:Int = _ox != null ? _ox : 0;
					final _oy = entry.offsetY; final offsetY:Int = _oy != null ? _oy : 0;
					final _ow = entry.origW; final origW:Int = _ow != null ? _ow : entry.w;
					final _oh = entry.origH; final origH:Int = _oh != null ? _oh : entry.h;
					final _sp = entry.split; final split:Array<Int> = _sp != null ? _sp : [];

					var tl = contents.get(entry.name);
					if (tl == null) {
						tl = [];
						contents.set(entry.name, tl);
					}
					tl[idx] = { t: t, width: origW, height: origH, offsetX: offsetX, offsetY: offsetY, split: split, framed: entry.framed == true };
				}

				// Remove leading null if index started at 1
				for (tl in contents)
					if (tl.length > 1 && tl[0] == null) tl.shift();

				// the image its entries are cut from, for what reads their pixels (an RPG Maker autotile)
				final pagePath:Null<String> = switch atlas2Def.source {
					case A2SFile(filename): resolveAsString(filename);
					case A2SSheet(sheetName):
						final sheet = resourceLoader.loadSheet2(resolveAsString(sheetName));
						sheet == null ? null : sheet.pagePathOf(sourceTile);
				};
				final inlineAtlas = new InlineAtlas2(contents, pagePath);
				inlineAtlases.set(name, inlineAtlas);
				return inlineAtlas;
			default:
				return null;
		}
	}
}
