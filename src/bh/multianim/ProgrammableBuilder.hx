package bh.multianim;

import h2d.ScaleGrid;
import h2d.Tile;
import h2d.Font;
import bh.base.ResourceLoader;
import bh.base.Atlas2.IAtlas2;
import bh.multianim.BuilderError;
import bh.multianim.MultiAnimBuilder.BuilderResult;
import bh.multianim.MultiAnimBuilder.SlotHandle;
import bh.multianim.MultiAnimBuilder.CallbackRequest;
import bh.multianim.MultiAnimBuilder.CallbackResult;
import bh.multianim.MultiAnimBuilder.PlaceholderValues;
import bh.multianim.MultiAnimParser.ResolvedSettings;
import bh.multianim.MultiAnimParser.TileSource;
import bh.stateanim.AnimationSM;
import bh.stateanim.AnimationSM.AnimationFrameState;

/**
 * Base class for generated programmable classes.
 * Both the parent class and companion classes are constructed with a ResourceLoader.
 * Companion classes load a MultiAnimBuilder on create() and store it in _builder.
 *
 * Usage:
 *   @:build(bh.multianim.ProgrammableCodeGen.buildAll())
 *   class MyScreen extends ProgrammableBuilder {
 *       @:manim("path.manim", "button") public var button;
 *   }
 *
 *   var screen = new MyScreen(resourceLoader);
 *   var btn = screen.button.create(params...);
 *   btn.root;  // h2d tree
 */
@:nullSafety
@:allow(bh.multianim.ProgrammableCodeGen)
class ProgrammableBuilder {
	public final resourceLoader:ResourceLoader;
	var _builder:Null<Dynamic> = null;
	public var tweenManager:Null<bh.base.TweenManager> = null;

	/** Scene used to resolve $ctx.width / $ctx.height in generated constructors,
	 *  where the instance is not yet attached (getScene() is null). Injectable like
	 *  tweenManager; the runtime builder gets the same via BuilderParameters.scene. */
	public var scene:Null<h2d.Scene> = null;

	public function new(resourceLoader:ResourceLoader) {
		this.resourceLoader = resourceLoader;
	}

	private inline function getBuilder():MultiAnimBuilder {
		return cast _builder;
	}

	/** Load the builder for `manimPath` unless create()/createFrom() already did. Generated
	 *  factory methods that fall back to the builder (getPath, getPath_<name>,
	 *  createAnimatedPath_<name>) call this first, so they work before the first create(). */
	private function ensureBuilder(manimPath:String):Void {
		if (_builder == null)
			_builder = resourceLoader.loadMultiAnim(manimPath);
	}

	/** Walk an h2d.Object tree and collect all MAObject children. Used by codegen-generated
	 *  `getInteractives()` methods on programmable instance classes to expose their interactives
	 *  to `UIScreen.addInteractives` / `UIRichInteractiveHelper.register` without requiring a
	 *  BuilderResult. Each invocation returns a fresh array so callers can iterate/mutate safely.
	 *
	 *  Complexity: O(scene graph size). Typical instance trees have tens to hundreds of nodes,
	 *  which is fine even for per-frame calls. Not recommended inside tight inner loops. */
	public static function collectInteractives(obj:h2d.Object):Array<bh.base.MAObject> {
		final out:Array<bh.base.MAObject> = [];
		collectInteractivesInto(obj, out);
		return out;
	}

	/** `$items[$i]` in a codegen instance: the element, or the builder's error past either end
	 *  (`resolveAsArrayElement`), not "null" drawn (CG-31). */
	public static function arrayElementAt(array:Array<String>, index:Int):String {
		if (index < 0 || index >= array.length)
			throw BuilderError.of('index out of bounds $index for array ' + array.toString());
		return array[index];
	}

	/** A `${…}` worked out as a number, as text: a whole number without a fraction, as the
	 *  builder's resolveAsString writes an RVParenthesis. */
	public static function numberText(n:Float):String {
		return n == Math.ffloor(n) ? Std.string(Std.int(n)) : Std.string(n);
	}

	/** Resolve $ctx.width for a codegen instance: prefer the live scene when the
	 *  instance is attached, else the scene injected on the factory, else fail
	 *  structurally like the builder does when BuilderParameters.scene is missing. */
	public static function ctxSceneWidth(obj:h2d.Object, pb:ProgrammableBuilder):Float {
		final live = obj.getScene();
		if (live != null) return live.width;
		final injected = pb.scene;
		if (injected != null) return injected.width;
		throw BuilderError.of("$ctx.width requires a scene: attach the instance first or set scene on the ProgrammableBuilder factory");
	}

	/** Resolve $ctx.height for a codegen instance. Same contract as ctxSceneWidth. */
	public static function ctxSceneHeight(obj:h2d.Object, pb:ProgrammableBuilder):Float {
		final live = obj.getScene();
		if (live != null) return live.height;
		final injected = pb.scene;
		if (injected != null) return injected.height;
		throw BuilderError.of("$ctx.height requires a scene: attach the instance first or set scene on the ProgrammableBuilder factory");
	}

	static function collectInteractivesInto(obj:h2d.Object, out:Array<bh.base.MAObject>):Void {
		// a view's pointer layer (`bh.ui.View3D`): the interactives of the things the view shows, but for
		// one registered by hand, which is its caller's
		if (bh.ui.UIInteractives3D.made > 0 && Std.isOfType(obj, bh.ui.UIInteractives3D)) {
			(cast obj : bh.ui.UIInteractives3D).ownInteractives(out);
			return;
		}
		if (Std.isOfType(obj, bh.base.MAObject)) {
			out.push(cast obj);
		}
		for (i in 0...obj.numChildren) {
			collectInteractivesInto(obj.getChildAt(i), out);
		}
	}

	/** Load a tile from a sprite sheet by name.
	 *  Returns a copy so callers never mutate the cached atlas tile. */
	public function loadTile(sheet:String, name:String):Tile {
		final atlas = getSheet(sheet);
		final frame = atlas.get(name);
		if (frame == null)
			throw BuilderError.of('tile "$name" not found in sheet "$sheet"');
		return copyTile(frame.tile);
	}

	/** Load a tile from a sprite sheet by name and index.
	 *  Returns a copy so callers never mutate the cached atlas tile. */
	public function loadTileWithIndex(sheet:String, name:String, index:Int):Tile {
		final atlas = getSheet(sheet);
		final anim = atlas.getAnim(name);
		if (anim == null)
			throw BuilderError.of('tile "$name" not found in sheet "$sheet"');
		if (index < 0 || index >= anim.length)
			throw BuilderError.of('tile "$name" in sheet "$sheet" does not have index $index');
		return copyTile(anim[index].tile);
	}

	/** The atlas frame a bitmap of a sheet's picture is drawn in (its entry or page says `origin:
	 *  frame`), or null: for a trimmed one, a missing one (`loadTile` says so), a frame the name has
	 *  not. The builder's `framedSheetFrame`, for generated code. */
	public function framedSheetFrame(sheet:String, name:String, ?index:Int):Null<bh.stateanim.AnimationFrame> {
		return bh.base.FramedBitmap.framedOfEntry(getSheet(sheet).getEntry(name, index ?? 0));
	}

	/** Load a tile from a file path.
	 *  Returns a copy so callers never mutate the cached tile. */
	public function loadTileFile(filename:String):Tile {
		return copyTile(resourceLoader.loadTile(filename));
	}

	/** A `tile` parameter's value from code, as the builder takes it: an `h2d.Tile` as it is, a file
	 *  name loaded (`setParameter("icon", "gem.png")`), null none; anything else refused
	 *  (`invalid_param_value`, `why` saying what takes it). */
	public function tileParam(name:String, value:Dynamic, why:String):Null<Tile> {
		if (value == null) return null;
		if (Std.isOfType(value, Tile)) return cast value;
		if (Std.isOfType(value, String)) return loadTileFile(cast value);
		throw ParamValues.refused(name, value, why);
	}

	/** Create an independent copy of a tile so the cached original is never mutated. */
	static inline function copyTile(t:Tile):Tile {
		return t.sub(0, 0, t.width, t.height, t.dx, t.dy);
	}

	/** Load a 9-patch ScaleGrid from a sprite sheet: frame `index` (0) of an indexed name. */
	public function load9Patch(sheet:String, name:String, index:Int = 0):ScaleGrid {
		final atlas = getSheet(sheet);
		final ninePatch = atlas.getNinePatch(name, index);
		if (ninePatch == null)
			throw BuilderError.of(index == 0 ? '9-patch "$name" not found in sheet "$sheet"' : '9-patch "$name" in sheet "$sheet" has no frame $index');
		return ninePatch;
	}

	/** Every frame of the 9-patch `name`, played in a loop at `fps` (`ninepatch(…, fps: 8)`). */
	public function load9PatchAnimated(sheet:String, name:String, fps:Float):bh.base.AnimatedScaleGrid {
		final atlas = getSheet(sheet);
		try {
			return bh.base.AnimatedScaleGrid.fromAtlas(atlas, sheet, name, fps);
		} catch (e:String) {
			throw BuilderError.of(e);
		}
	}

	/** Sets how a 9-patch fills its middle and edges: repeated (`tile`) or stretched. */
	public static inline function setNinePatchMode(sg:ScaleGrid, tiled:Bool):Void {
		sg.tileCenter = tiled;
		sg.tileBorders = tiled;
		sg.ignoreScale = false;
	}

	/** Load a font by name */
	public function loadFont(name:String):Font {
		return resourceLoader.loadFont(name);
	}

	/** Get a sprite sheet (atlas) by name.
	 *  Uses builder's getOrLoadSheet when available (handles inline atlases),
	 *  otherwise falls back to resourceLoader.loadSheet2. */
	function getSheet(sheetName:String):IAtlas2 {
		if (_builder != null)
			return getBuilder().getOrLoadSheet(sheetName);
		return resourceLoader.loadSheet2(sheetName);
	}

	/** Look up a 2D palette color by name and x,y coordinates.
	 *  When `externalRef` is non-null, resolves the palette against the imported builder
	 *  registered under that name (mirrors the runtime path's `getBuilderWithExternal`). */
	public function getPaletteColor2D(paletteName:String, x:Int, y:Int, ?externalRef:String):Int {
		return resolvePaletteBuilder(externalRef).getPalette(paletteName).getColor2D(x, y);
	}

	/** Look up a palette color by name and index.
	 *  When `externalRef` is non-null, resolves the palette against the imported builder. */
	public function getPaletteColorByIndex(paletteName:String, index:Int, ?externalRef:String):Int {
		return resolvePaletteBuilder(externalRef).getPalette(paletteName).getColorByIndex(index);
	}

	function resolvePaletteBuilder(externalRef:Null<String>):MultiAnimBuilder {
		return getBuilder().importedBuilder(externalRef);
	}

	/** A palette's colours, by its name (or `alias.name`, an import's): what a shader holding a picture to a palette is given (`paletteLock(palette: name)`). */
	public function paletteColors(paletteName:String):Array<Int> {
		return getBuilder().paletteNamed(paletteName).colorList();
	}

	/** Build a palette replace filter via the builder (for FilterPaletteReplace), the palette of the import `externalRef` when given */
	public function buildPaletteReplaceFilter(paletteName:String, sourceRow:Int, replacementRow:Int, ?externalRef:String):h2d.filter.Filter {
		var palette = resolvePaletteBuilder(externalRef).getPalette(paletteName);
		return bh.base.filters.ReplacePaletteShader.createAsPaletteFilter(palette, sourceRow, replacementRow);
	}

	/** A layout's point by an index known only at runtime (`layout(name, $idx)`), resolved as the
	 *  builder resolves it. */
	public function getLayoutPoint(layoutName:String, index:Int):bh.base.FPoint {
		return getBuilder().getLayouts().getPoint(layoutName, index);
	}

	/** A named stateanim's point where it draws it (`MultiAnimBuilder.extraPointWhereDrawn`): of the
	 *  name's elements (one per `@()` arm), the one drawn under `root` (the instance), else the first in its
	 *  tree, the first when none is; null when its animation has no such point. */
	public static function extraPointOf(elements:Array<h2d.Object>, pointName:String, ?root:h2d.Object):Null<bh.base.FPoint> {
		final element:Null<h2d.Object> = elements.length == 0 ? null
			: elements[bh.multianim.LiveProgrammable.LiveProgrammableTools.drawnIndexOf(elements, root)];
		if (element == null)
			return null;
		final pt = (cast element : bh.stateanim.AnimationSM).getExtraPoint(pointName);
		return pt == null ? null : MultiAnimBuilder.extraPointWhereDrawn(element, pt.x, pt.y);
	}

	/** extraPointOf for a name with an element in an `@()` arm: by this name the codegen knows an update that is to
	 *  run again after the visibility pass (ProgrammableCodeGen.readsLateExt). */
	public static function extraPointOfDrawn(elements:Array<h2d.Object>, pointName:String, ?root:h2d.Object):Null<bh.base.FPoint> {
		return extraPointOf(elements, pointName, root);
	}

	/** Whether the parameter `key` of programmable `name` (in the import `externalRef`, else this
	 *  file) takes its argument as text, a string or an enum: what a ref's argument is lowered to
	 *  when its target is not known at compile time (another file's, or named by a parameter). */
	public function refArgumentIsText(name:String, key:String, ?externalRef:String):Bool {
		return getBuilder().importedBuilder(externalRef).parameterTakesText(name, key);
	}

	/** How a ref's argument is resolved for its target's parameter (`MultiAnimBuilder.refArgumentKind`):
	 *  text, an integer truncated at each operation, or the raw value. */
	public function refArgumentKind(name:String, key:String, ?externalRef:String):Int {
		return getBuilder().importedBuilder(externalRef).refArgumentKind(name, key);
	}

	/** Build a sub-programmable via the builder (for STATIC_REF nodes). `fromProgrammable` is the
	 *  programmable the instance builds: a ref back to it is circular, as in the builder. Only in
	 *  its own file: another file's programmable of that name is another programmable.
	 *  `onChildRebuilt`: the instance's rebuild listeners, which a `view3d` or `model3d` in what is
	 *  built runs when its interactives are others than before (the build has no context to tell). */
	public function buildStaticRef(name:String, parameters:Map<String, Dynamic>, ?externalRef:String, ?fromProgrammable:String,
			?hidden:MultiAnimParser.HiddenLayers, ?where:String, ?onChildRebuilt:Void -> Void):BuilderResult {
		final target = getBuilder().importedBuilder(externalRef);
		target.checkRefArguments(name, parameters);
		final savedRebuilt = target.outerRebuilt;
		if (onChildRebuilt != null)
			target.outerRebuilt = onChildRebuilt;
		final result = try target.buildingFrom(externalRef == null ? fromProgrammable : null,
			() -> target.buildWithParameters(name, parameters, refBuilderParams())) catch (e:Dynamic) {
			target.outerRebuilt = savedRebuilt;
			throw e;
		}
		target.outerRebuilt = savedRebuilt;
		// `hide => [...]`: as the builder's STATIC_REF
		if (hidden != null && result != null)
			hideOrThrow(result.object, hidden, false, 'staticRef($name) on line ' + hidden.line, where);
		return result;
	}

	/** A `hide => [...]` applied, as the builder's: a layer none of the state machines has is an
	 *  error, its place (`where`, the .manim the instance was made from) after its line. */
	static function hideOrThrow(root:h2d.Object, hidden:MultiAnimParser.HiddenLayers, ofStateAnim:Bool, what:String, ?where:String):Void {
		final error = MultiAnimBuilder.hideAnimLayers(root, hidden, ofStateAnim, where != null ? '$what of $where' : what, true);
		if (error != null)
			throw BuilderError.of(error, "hide_layer");
	}

	/** Build a dynamic ref via the builder (for DYNAMIC_REF nodes, always incremental).
	 *  `onChildRebuilt` runs when the child rebuilds on its own (its setParameter): the instance's
	 *  rebuild listeners, so a screen resyncs the interactives the child shows or hides. */
	public function buildDynamicRef(name:String, parameters:Map<String, Dynamic>, ?externalRef:String, ?onChildRebuilt:Void -> Void,
			?fromProgrammable:String, ?hidden:MultiAnimParser.HiddenLayers, ?where:String, ?tweens:bh.base.TweenManager):BuilderResult {
		final target = getBuilder().importedBuilder(externalRef);
		target.checkRefArguments(name, parameters);
		final result = target.buildingFrom(externalRef == null ? fromProgrammable : null,
			() -> target.buildWithParameters(name, parameters, refBuilderParams(), null, true));
		// The instance's tween manager (its setTweenManager), else the factory's, animates the child's
		// transitions (the builder's own, when the loader's builder has one, is already on it)
		final tm:Null<bh.base.TweenManager> = tweens != null ? tweens : tweenManager;
		if (tm != null && result != null && result.isIncremental)
			result.setTweenManager(tm);
		// `hide => [...]`: as the builder's DYNAMIC_REF, on what it draws now and after each rebuild of
		// its own, in the one listener with `onChildRebuilt` (two would be copied on every rebuild)
		var listener:Null<Void -> Void> = onChildRebuilt;
		if (hidden != null && result != null) {
			final layers:MultiAnimParser.HiddenLayers = hidden;
			hideOrThrow(result.object, layers, false, 'dynamicRef($name) on line ' + layers.line, where);
			final root = result.object;
			final then = onChildRebuilt;
			listener = () -> {
				MultiAnimBuilder.hideAnimLayers(root, layers, false, "", false);
				if (then != null)
					then();
			};
		}
		if (listener != null && result != null && result.isIncremental)
			result.addRebuildListener(listener);
		#if MULTIANIM_DEV
		// The child's inputs are the site's arguments: a hot reload applies the file's
		if (result != null && result.incrementalContext != null)
			result.incrementalContext.markSiteArguments([for (k in parameters.keys()) k]);
		#end
		return result;
	}

	/** The instance's builder params for a ref's nested build: its placeholder objects (set by
	 *  setPlaceholderObjects) reach `builderParameter(...)` in the target, as in the builder. */
	function refBuilderParams():Null<MultiAnimBuilder.BuilderParameters> {
		final own = getBuilder().builderParams;
		if (own == null) return null;
		return {callback: own.callback, placeholderObjects: own.placeholderObjects, scene: own.scene};
	}

	/** Build a parameterized slot's children via the builder (for SLOT nodes with parameters in codegen).
	 *  Returns a SlotHandle with IncrementalUpdateContext for runtime setParameter() calls. */
	public function buildParameterizedSlot(programmableName:String, slotName:String,
			parentParams:Map<String, Dynamic>, container:h2d.Object, ?onRebuilt:Void -> Void):SlotHandle {
		return getBuilder().buildSlotContent(programmableName, slotName, parentParams, container, onRebuilt, tweenManager);
	}

	/** Build a particle system via the builder (for PARTICLES nodes).
	 *  Searches the named programmable's children for a PARTICLES node. */
	public function buildParticles(programmableName:String, index:Int = 0, ?params:Map<String, Dynamic>):bh.base.Particles {
		final builder = getBuilder();
		final progNode = builder.multiParserResult.nodes.get(programmableName);
		if (progNode == null)
			throw BuilderError.of('could not find programmable node: $programmableName');
		final allParticles:Array<MultiAnimParser.Node> = [];
		findAllParticlesChildren(progNode, allParticles);
		if (allParticles.length == 0)
			throw new BuilderError('no particles found in programmable: $programmableName', progNode);
		if (index >= allParticles.length)
			throw new BuilderError('particles index $index out of range (found ' + allParticles.length + ') in programmable: $programmableName', progNode);
		final particlesNode = allParticles[index];
		return switch particlesNode.type {
			case PARTICLES(particlesDef):
				// Resolve with the instance's parameters in scope so `$param` refs inside
				// the particles block use the instance values, not an empty/default scope.
				builder.buildParticleWithParams(particlesDef, particlesNode.uniqueNodeName, programmableName, params, particlesNode);
			default:
				throw new BuilderError('unexpected node type in $programmableName', particlesNode);
		};
	}

	private static function findAllParticlesChildren(node:MultiAnimParser.Node, result:Array<MultiAnimParser.Node>):Void {
		for (child in node.children) {
			switch child.type {
				case PARTICLES(_): result.push(child);
				default: findAllParticlesChildren(child, result);
			}
		}
	}


	/** Build a tile map (`#name tilemap { … }`) of this file, or of an imported one.
	 *  Used by generated code for `tilemap(name)` elements. */
	public function buildTilemap(name:String, ?externalRef:String):bh.base.TileMap {
		return getBuilder().importedBuilder(externalRef).buildTilemap(name);
	}

	/** Make a fill (`tilemap(fill(…))`): `cols` by `rows` cells of `terrain` of a tileset of this file,
	 *  or of an imported one, in a ring of none. Used by generated code. */
	public function buildTilemapFill(tileset:String, terrain:String, cols:Int, rows:Int, ?externalRef:String):bh.base.TileMap {
		return getBuilder().buildTilemapFill(tileset, terrain, cols, rows, externalRef);
	}

	/** Make a fill again for new values of its terrain and size; the same values leave it alone.
	 *  Used by generated code when a parameter they use changes. */
	public function refillTilemap(map:bh.base.TileMap, terrain:String, cols:Int, rows:Int):Void {
		getBuilder().refillTilemap(map, terrain, cols, rows);
	}

	/** Make a `model3d(…)`: one 3D thing (a model's file, a `programmable3d` of this file, a shape) shown at a
	 *  size in pixels. Used by generated code. */
	public function buildModel3D(shown:bh.ui.ModelView3D.Model3DShown, settings:bh.ui.ModelView3D.Model3DSettings):bh.ui.ModelView3D {
		return getBuilder().buildModel3D(shown, settings);
	}

	/** Put a `model3d(…)`'s values on its view again. Used by generated code when a parameter they use changes. */
	public function setModel3D(view:bh.ui.ModelView3D, shown:bh.ui.ModelView3D.Model3DShown, settings:bh.ui.ModelView3D.Model3DSettings):Void {
		getBuilder().setModel3D(view, shown, settings);
	}

	/** Make a `view3d(…)`: a 3D view of `width` by `height` pixels showing a `scene` of this file, or of an
	 *  imported one. Used by generated code. */
	public function buildView3D(scene:String, width:Int, height:Int, ?externalRef:String, speed:Float = 1.0, clear:Bool = true):bh.ui.View3D {
		return getBuilder().buildView3D(scene, width, height, externalRef, speed, clear);
	}

	/** Put a `view3d(…)`'s values on its view again; the same values leave it alone. Used by generated code when
	 *  a parameter they use changes. */
	public function setView3D(view:bh.ui.View3D, scene:String, width:Int, height:Int, ?externalRef:String, speed:Float = 1.0, clear:Bool = true):Void {
		getBuilder().setView3D(view, scene, width, height, externalRef, speed, clear);
	}

	/** Build a state animation from a .anim file.
	 *  Used by generated code for STATEANIM nodes. */
	public function buildStateAnim(filename:String, selectorMap:Map<String, String>, initialState:String, ?hidden:MultiAnimParser.HiddenLayers,
			?where:String):AnimationSM {
		final animSM = resourceLoader.createAnimSM(filename, selectorMap);
		animSM.play(initialState);
		// `hide => [...]`: as the builder's STATEANIM
		if (hidden != null)
			hideOrThrow(animSM, hidden, true, 'stateanim("$filename") on line ' + hidden.line, where);
		return animSM;
	}

	/** Build an inline-constructed state animation.
	 *  Used by generated code for STATEANIM_CONSTRUCT nodes. */
	public function buildStateAnimConstruct(initialState:String, constructData:Array<{key:String, sheet:String, animName:String, fps:Float, loop:Bool, center:Bool}>, externallyDriven:Bool = false):AnimationSM {
		final animSM = new AnimationSM([]);
		for (entry in constructData) {
			final loadedSheet = getSheet(entry.sheet);
			final anim = loadedSheet.getAnim(entry.animName);
			if (anim == null)
				throw BuilderError.of('Animation "' + entry.animName + '" not found in sheet "' + entry.sheet + '"');
			// as the builder: the untrimmed frame's middle at the origin, a trimmed frame in its place
			final animStates = [
				for (a in anim)
					Frame((entry.center ? a.placedAbout(a.width >> 1, a.height >> 1) : a.placedAbout(0, 0)).cloneWithDuration(1.0 / entry.fps))
			];
			final loopCount = entry.loop ? -1 : 0;
			animSM.addAnimationState(entry.key, animStates, loopCount, new Map());
		}
		animSM.play(initialState);
		if (externallyDriven) animSM.externallyDriven = true;
		return animSM;
	}

	/** Build a TileGroup by finding the Nth one in the programmable's node tree.
	 *  Used by generated code for TILEGROUP nodes.
	 *  Delegates to the builder which handles TileGroup's special child-add mechanism. */
	public function buildTileGroupFromProgrammable(programmableName:String, index:Int = 0, ?params:Map<String, Dynamic>):h2d.Object {
		final builder = getBuilder();
		final progNode = builder.multiParserResult.nodes.get(programmableName);
		if (progNode == null)
			throw BuilderError.of('could not find programmable node: $programmableName');
		// Build the tilegroup via the builder — it handles TileGroupMode for children.
		// Pass the instance's parameters so `$param` refs in the baked content resolve
		// against the instance values, not the parameter defaults.
		final result = builder.buildWithParameters(programmableName, params != null ? params : new Map());
		// Find all TileGroups in the result's object tree
		final tileGroups:Array<h2d.Object> = [];
		findAllTileGroupsInTree(result.object, tileGroups);
		if (index >= tileGroups.length)
			throw new BuilderError('tileGroup index $index out of range (found ' + tileGroups.length + ') in programmable: $programmableName', progNode);
		return tileGroups[index];
	}

	private static function findAllTileGroupsInTree(obj:h2d.Object, result:Array<h2d.Object>):Void {
		if (Std.isOfType(obj, h2d.TileGroup)) {
			result.push(obj);
			return;
		}
		final it = @:privateAccess obj.children.iterator();
		while (it.hasNext()) {
			findAllTileGroupsInTree(it.next(), result);
		}
	}

	/** Build the TileGroup identified by its parse node's uniqueNodeName.
	 *  Used by generated code: the positional variant indexed document order over
	 *  ALL tilegroup nodes while collecting from the conditional-filtered built
	 *  tree — conditional siblings shifted the spaces apart (wrong content or
	 *  out-of-range). Building the identified subtree directly also avoids the
	 *  full-programmable build per tilegroup field. */
	public function buildTileGroupByNode(programmableName:String, uniqueNodeName:String, ?params:Map<String, Dynamic>):h2d.Object {
		final obj = buildNodeByUniqueNameWithParams(programmableName, uniqueNodeName, params != null ? params : new Map());
		if (obj == null)
			throw BuilderError.of('could not build tileGroup node "$uniqueNodeName" in programmable: $programmableName');
		return obj;
	}

	/** A root `programmable tilegroup(…)`'s content as one TileGroup, baked by the builder with the
	 *  instance's parameters (codegen's `create()` for that form). */
	public function buildTileGroupRoot(programmableName:String, params:Map<String, Dynamic>):h2d.TileGroup {
		final builder = getBuilder();
		final progNode = builder == null ? null : builder.multiParserResult.nodes.get(programmableName);
		if (builder == null || progNode == null)
			throw BuilderError.of('could not build the tileGroup programmable: $programmableName');
		return builder.buildTileGroupRootWithParams(progNode, params);
	}

	/** Get all tiles from a sheet, optionally filtered by tile name prefix.
	 *  Used by generated code for TilesIterator. */
	public function getSheetTiles(sheetName:String, tileFilter:Null<String>):Array<Tile> {
		final sheet = getSheet(sheetName);
		final result:Array<Tile> = [];
		if (tileFilter != null) {
			final frames = sheet.getAnim(tileFilter);
			if (frames != null) {
				for (frame in frames) {
					if (frame != null && frame.tile != null)
						result.push(frame.tile);
				}
			}
		} else {
			for (entries in sheet.getContents()) {
				for (entry in entries) {
					if (entry != null)
						result.push(entry.t);
				}
			}
		}
		return result;
	}

	/** The frame names `getSheetTiles` goes through, one per tile, for a `tiles($t, sheet, $name)`
	 *  repeat's name variable: none with a filter (the builder binds no name then). */
	public function getSheetTileNames(sheetName:String, tileFilter:Null<String>):Array<String> {
		final result:Array<String> = [];
		if (tileFilter != null) return result;
		for (tileName => entries in getSheet(sheetName).getContents())
			for (entry in entries)
				if (entry != null) result.push(tileName);
		return result;
	}

	/** Get tiles for all frames of a state animation.
	 *  Used by generated code for StateAnimIterator. */
	public function getStateAnimTiles(animFilename:String, animationName:String, selector:Map<String, String>):Array<Tile> {
		final builder = getBuilder();
		final tiles = builder.collectStateAnimFrames(animFilename, animationName, selector);
		final result:Array<Tile> = [];
		for (ts in tiles) {
			switch (ts) {
				case TSTile(tile):
					result.push(tile);
				case TSSheet(sheet, name):
					final sheetStr = builder.resolveAsString(sheet);
					final nameStr = builder.resolveAsString(name);
					final atlas = getSheet(sheetStr);
					final frame = atlas.get(nameStr);
					if (frame != null)
						result.push(frame.tile);
				default:
			}
		}
		return result;
	}

	/** Build a placeholder via builder callback (for PLACEHOLDER nodes with PRSCallback source) */
	public function buildPlaceholderViaCallback(name:String):Null<h2d.Object> {
		final builder = getBuilder();
		final callback = builder.builderParams.callback;
		if (callback == null) return null;
		return extractObject(callback(Placeholder(name)));
	}

	/** Build a placeholder via builder callback with index (for PRSCallbackWithIndex source) */
	public function buildPlaceholderViaCallbackWithIndex(name:String, index:Int):Null<h2d.Object> {
		final builder = getBuilder();
		final callback = builder.builderParams.callback;
		if (callback == null) return null;
		return extractObject(callback(PlaceholderWithIndex(name, index)));
	}

	/** Build a placeholder via builder parameter source (for PRSBuilderParameterSource) */
	public function buildPlaceholderViaSource(name:String, settings:ResolvedSettings = null):Null<h2d.Object> {
		final builder = getBuilder();
		final phObjects = builder.builderParams.placeholderObjects;
		if (phObjects == null) return null;
		final param = phObjects.get(name);
		return switch param {
			case null: null;
			case PVObject(obj):
				#if MULTIANIM_DEV
				if (settings != null)
					trace('Warning: PVObject placeholder "$name" ignores .manim settings — use PVFactory instead to receive settings');
				#end
				obj;
			case PVFactory(factoryMethod): factoryMethod(settings);
			case PVComponent(factoryMethod, _): factoryMethod(settings);
		};
	}

	/** Set placeholder objects on the underlying builder.
	 *  Called by generated create()/createFrom() before constructing the instance. */
	public function setPlaceholderObjects(placeholders:Null<Map<String, PlaceholderValues>>):Void {
		if (_builder == null) return;
		final builder = getBuilder();
		builder.builderParams.placeholderObjects = placeholders;
	}

	/** Resolve a callback by name, returning a string result.
	 *  Used by generated code for RVCallbacks in text elements. */
	public function resolveCallback(name:String, defaultValue:String):String {
		final builder = getBuilder();
		final callback = builder.builderParams.callback;
		if (callback == null) return defaultValue;
		final result = callback(Name(name));
		return switch result {
			case CBRInteger(val): '$val';
			case CBRFloat(val): '$val';
			case CBRString(val): val;
			case CBRNoResult: defaultValue;
			case null: defaultValue;
			default: defaultValue;
		};
	}

	/** Resolve a callback by name and index, returning a string result.
	 *  Used by generated code for RVCallbacksWithIndex in text elements. */
	public function resolveCallbackWithIndex(name:String, index:Int, defaultValue:String):String {
		final builder = getBuilder();
		final callback = builder.builderParams.callback;
		if (callback == null) return defaultValue;
		final result = callback(NameWithIndex(name, index));
		return switch result {
			case CBRInteger(val): '$val';
			case CBRFloat(val): '$val';
			case CBRString(val): val;
			case CBRNoResult: defaultValue;
			case null: defaultValue;
			default: defaultValue;
		};
	}

	/** Resolve a callback by name, returning an integer result.
	 *  Used by generated code for RVCallbacks in integer expressions.
	 *  Mirrors MultiAnimBuilder.resolveAsInteger's handleCallback: wrong-typed
	 *  results (CBRFloat/CBRString/CBRObject) throw instead of being silently
	 *  replaced by the default. */
	public function resolveCallbackInt(name:String, defaultValue:Int):Int {
		final builder = getBuilder();
		final callback = builder.builderParams.callback;
		if (callback == null) return defaultValue;
		final result = callback(Name(name));
		return switch result {
			case CBRInteger(val): val;
			case CBRNoResult: defaultValue;
			case null: defaultValue;
			default: throw new BuilderError('callback should return int but was $result for $name');
		};
	}

	/** Resolve a callback by name and index, returning an integer result.
	 *  Used by generated code for RVCallbacksWithIndex in integer expressions.
	 *  Wrong-typed results throw (builder parity), see resolveCallbackInt. */
	public function resolveCallbackWithIndexInt(name:String, index:Int, defaultValue:Int):Int {
		final builder = getBuilder();
		final callback = builder.builderParams.callback;
		if (callback == null) return defaultValue;
		final result = callback(NameWithIndex(name, index));
		return switch result {
			case CBRInteger(val): val;
			case CBRNoResult: defaultValue;
			case null: defaultValue;
			default: throw new BuilderError('callback should return int but was $result for $name($index)');
		};
	}

	/** Resolve a callback by name, returning a float result.
	 *  Used by generated code for RVCallbacks in float expressions (positions,
	 *  alpha, scale, ...). Mirrors MultiAnimBuilder.resolveAsNumber: CBRFloat
	 *  and CBRInteger are used, CBRString/CBRObject throw. */
	public function resolveCallbackFloat(name:String, defaultValue:Float):Float {
		final builder = getBuilder();
		final callback = builder.builderParams.callback;
		if (callback == null) return defaultValue;
		final result = callback(Name(name));
		return switch result {
			case CBRInteger(val): val;
			case CBRFloat(val): val;
			case CBRNoResult: defaultValue;
			case null: defaultValue;
			default: throw new BuilderError('callback should return number but was $result for $name', null, "not_a_number");
		};
	}

	/** Resolve a callback by name and index, returning a float result.
	 *  See resolveCallbackFloat. */
	public function resolveCallbackWithIndexFloat(name:String, index:Int, defaultValue:Float):Float {
		final builder = getBuilder();
		final callback = builder.builderParams.callback;
		if (callback == null) return defaultValue;
		final result = callback(NameWithIndex(name, index));
		return switch result {
			case CBRInteger(val): val;
			case CBRFloat(val): val;
			case CBRNoResult: defaultValue;
			case null: defaultValue;
			default: throw new BuilderError('callback should return number but was $result for $name($index)', null, "not_a_number");
		};
	}

	/** Generate a tile with centered text on a solid color background.
	 *  Used by generated code for colorWithText() in generated() tiles. */
	public function generateColorWithTextTile(w:Int, h:Int, bgColor:Int, text:String, textColor:Int, fontName:String):Tile {
		return getBuilder().generateTileWithText(w, h, bgColor, text, textColor, fontName);
	}

	/** Generate an autotile region sheet tile showing the full region with numbered grid overlay.
	 *  Used by generated code for autotileRegionSheet() in generated() tiles. */
	public function getAutotileRegionSheetTile(autotileName:String, scale:Int, font:String, fontColor:Int):Tile {
		final builder = getBuilder();
		final resolved = builder.resolveAutotileRegionSheet(
			MultiAnimParser.ReferenceableValue.RVString(autotileName),
			MultiAnimParser.ReferenceableValue.RVInteger(scale),
			MultiAnimParser.ReferenceableValue.RVString(font),
			MultiAnimParser.ReferenceableValue.RVInteger(fontColor)
		);
		return builder.generatePlaceholderBitmap(resolved);
	}

	/** Resolved autotile tile by name and index (same tile the builder uses; cached per builder).
	 *  Used by generated code for generated(autotile(name, index)). */
	public function getAutotileTileByIndex(autotileName:String, tileIndex:Int):Tile {
		return getBuilder().getAutotileTile(autotileName, tileIndex);
	}

	/** Build a named path via the builder.
	 *  Used by generated code for PATHS nodes. */
	public function buildPath(name:String, ?normalization:bh.paths.MultiAnimPaths.PathNormalization):bh.paths.MultiAnimPaths.Path {
		return getBuilder().getPaths().getPath(name, normalization);
	}

	/** Create an animated path via the builder.
	 *  Used by generated code for ANIMATED_PATH nodes. */
	public function buildAnimatedPath(name:String, ?normalization:bh.paths.MultiAnimPaths.PathNormalization):bh.paths.AnimatedPath {
		return getBuilder().createAnimatedPath(name, normalization);
	}

	/** Build a named curve via the builder.
	 *  Used by generated code for CURVES nodes. */
	public function buildCurve(name:String):bh.paths.Curve.ICurve {
		return getBuilder().getCurve(name);
	}

	/** Rebuild a @switch arm by ordinal. Tears down the old arm and builds the new one.
	 *  Used by codegen lazy switch — generated setters call this on parameter change.
	 *  switchOrdinal is the N-th SWITCH node in DFS order of the programmable's tree.
	 *  When `sink` is provided, results are stored there so the instance can look up
	 *  indexed names / slots declared inside the arm. */
	public function rebuildSwitchArm(programmableName:String, switchOrdinal:Int, armIndex:Int, container:h2d.Object,
			params:Map<String, Dynamic>, ?sink:bh.multianim.MultiAnimBuilder.SwitchArmResults):Void {
		getBuilder().rebuildSwitchArmByOrdinal(programmableName, switchOrdinal, armIndex, container, params, sink);
	}

	/** Set a @switch arm's shaders in place for a change of `changedParam` that only they see,
	 *  instead of building the arm again. False when the arm must be built again (rebuildSwitchArm). */
	public function setSwitchArmInPlace(programmableName:String, switchOrdinal:Int, params:Map<String, Dynamic>,
			sink:bh.multianim.MultiAnimBuilder.SwitchArmResults, changedParam:String):Bool {
		return getBuilder().setSwitchArmInPlace(programmableName, switchOrdinal, params, sink, changedParam);
	}

	/** Build an arbitrary node by its unique name, forwarding to the builder.
	 *  Used by generated repeatable code for node types not handled inline. */
	public function buildNodeByUniqueName(programmableName:String, uniqueNodeName:String):Null<h2d.Object> {
		final builder = getBuilder();
		if (builder == null) return null;
		final progNode = builder.multiParserResult.nodes.get(programmableName);
		if (progNode == null) return null;
		final targetNode = findNodeByUniqueName(progNode, uniqueNodeName);
		if (targetNode == null) return null;
		return builder.buildSingleNode(targetNode);
	}

	/** Params-aware variant: pushes builder state with resolved params before building so that
	 *  `$param` and loop-var refs inside the subtree resolve correctly. Used by the codegen
	 *  runtime-rebuild fallback for param-dependent repeatable bodies, which passes `into`: the node
	 *  is built into it as the builder places it (every item of a repeat with no container of its
	 *  own), and null is returned. */
	public function buildNodeByUniqueNameWithParams(programmableName:String, uniqueNodeName:String,
			parentParams:Map<String, Dynamic>, ?sink:bh.multianim.MultiAnimBuilder.SwitchArmResults, ?into:h2d.Object):Null<h2d.Object> {
		final builder = getBuilder();
		if (builder == null) return null;
		final progNode = builder.multiParserResult.nodes.get(programmableName);
		if (progNode == null) return null;
		final targetNode = findNodeByUniqueName(progNode, uniqueNodeName);
		if (targetNode == null) return null;
		return builder.buildSingleNodeWithParams(targetNode, progNode, parentParams, sink, into);
	}

	/** Reset a param-dependent repeat body's sink before the body is rebuilt at a new count.
	 *  Called by codegen's _rebuildRepeat_X. No-op when the builder is unavailable. */
	public function resetRepeatSink(sink:bh.multianim.MultiAnimBuilder.SwitchArmResults, container:h2d.Object):Void {
		final builder = getBuilder();
		if (builder == null) return;
		builder.resetRepeatSink(sink, container);
	}

	public static function findNodeByUniqueName(node:MultiAnimParser.Node, name:String):Null<MultiAnimParser.Node> {
		if (node.uniqueNodeName == name) return node;
		if (node.children != null) {
			for (child in node.children) {
				final found = findNodeByUniqueName(child, name);
				if (found != null) return found;
			}
		}
		return null;
	}

	static function extractObject(result:CallbackResult):Null<h2d.Object> {
		return switch result {
			case CBRObject(val): val;
			case CBRNoResult: null;
			case null: null;
			default: null;
		};
	}

	/** Auto-fit: first-fit mode — try fallback fonts in order, use first that fits. */
	public static function autoFitFirstFit(t:h2d.Text, fonts:Array<Font>, fitWidth:Null<Float>, fitHeight:Null<Float>):Void {
		if (fitWidth == null) return; // no width to fit (an autoFit with no maxWidth): the builder fits none either
		if (t.textWidth <= fitWidth && (fitHeight == null || t.textHeight <= fitHeight)) return;
		for (font in fonts) {
			t.font = font;
			if ((fitWidth == null || t.textWidth <= fitWidth) && (fitHeight == null || t.textHeight <= fitHeight)) return;
		}
	}

	/** Auto-fit: fill mode — try all fonts (including current), pick largest that fits. */
	public static function autoFitFill(t:h2d.Text, fonts:Array<Font>, fitWidth:Null<Float>, fitHeight:Null<Float>):Void {
		if (fitWidth == null) return; // as autoFitFirstFit
		var bestFont:Null<Font> = null;
		var bestWidth:Float = -1;
		final origFont = t.font;
		// Try original font first
		if ((fitWidth == null || t.textWidth <= fitWidth) && (fitHeight == null || t.textHeight <= fitHeight)) {
			bestFont = origFont;
			bestWidth = t.textWidth;
		}
		for (font in fonts) {
			t.font = font;
			if ((fitWidth == null || t.textWidth <= fitWidth) && (fitHeight == null || t.textHeight <= fitHeight)) {
				if (t.textWidth > bestWidth) {
					bestWidth = t.textWidth;
					bestFont = font;
				}
			}
		}
		if (bestFont != null) t.font = bestFont;
		else if (fonts.length > 0) t.font = fonts[fonts.length - 1];
		else t.font = origFont;
	}
}
