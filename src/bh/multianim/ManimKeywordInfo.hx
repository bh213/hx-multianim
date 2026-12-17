package bh.multianim;

import bh.multianim.MultiAnimParser;

/**
 * Keyword metadata derived from parser enums for LSP/tooling use.
 * Uses exhaustive switch matching where practical — adding a new enum
 * variant forces updating the metadata here (compile error otherwise).
 *
 * For enums with many params (like NodeType.FLOW), uses Type.enumConstructor()
 * to avoid fragile wildcard patterns that break when params are added.
 */
class ManimKeywordInfo {
	// ---- Elements (from NodeType) ----

	/** Map enum constructor name to display name. */
	static final elementNames:Map<String, String> = [
		"FLOW" => "flow", "SPACER" => "spacer", "BITMAP" => "bitmap", "POINT" => "point",
		"STATEANIM" => "stateanim", "STATEANIM_CONSTRUCT" => "stateanim",
		"PIXELS" => "pixels", "TEXT" => "text", "RICHTEXT" => "richText",
		"PROGRAMMABLE" => "programmable", "TILEGROUP" => "tilegroup",
		"RELATIVE_LAYOUTS" => "layout", "PATHS" => "paths",
		"ANIMATED_PATH" => "animatedPath", "CURVES" => "curves",
		"PARTICLES" => "particles", "APPLY" => "apply", "LAYERS" => "layers",
		"MASK" => "mask", "REPEAT" => "repeatable", "REPEAT2D" => "repeatable2d",
		"STATIC_REF" => "staticRef", "PLACEHOLDER" => "placeholder",
		"DYNAMIC_REF" => "dynamicRef", "SLOT" => "slot", "SLOT_CONTENT" => "slotContent",
		"INTERACTIVE" => "interactive", "GRAPHICS" => "graphics",
		"DATA" => "data", "AUTOTILE" => "autotile", "ATLAS2" => "atlas2",
		"TILESET" => "tileset", "TILEMAP" => "tilemap", "TILEMAP_REF" => "tilemap", "TILEMAP_FILL" => "tilemap",
		"PALETTE" => "palette", "FINAL_VAR" => "@final", "NINEPATCH" => "ninepatch",
		"SWITCH" => "@switch", "CURSORS" => "cursor", "SOUNDS" => "sounds", "MIX" => "mix", "MUSIC" => "music",
		"EXTENSION" => "ext", "PROGRAMMABLE3D" => "programmable3d", "PARTICLES3D" => "particles3d", "VIEW3D" => "view3d", "MODEL3D" => "model3d",
	];

	static final elementDescriptions:Map<String, String> = [
		"FLOW" => "Layout flow container with overflow, alignment, spacing",
		"SPACER" => "Empty space: spacer(w, h)",
		"BITMAP" => "Display image: bitmap(source, [center])",
		"POINT" => "Positioning point for coordinate reference",
		"STATEANIM" => "State animation from .anim file: stateanim(file, state, key => value, …); frame: $k or progress: $t holds it at a frame, hide => [layer, …] leaves layers out",
		"STATEANIM_CONSTRUCT" => "Inline state animation construct",
		"PIXELS" => "Pixel-level drawing primitives",
		"TEXT" => "Simple text element (h2d.Text)",
		"RICHTEXT" => "Rich text with [markup] (h2d.HtmlText)",
		"PROGRAMMABLE" => "Parameterized UI component",
		"TILEGROUP" => "Optimized tile grouping container",
		"RELATIVE_LAYOUTS" => "Relative layout definitions",
		"PATHS" => "Path shape definitions",
		"ANIMATED_PATH" => "Animated path with curves and events",
		"CURVES" => "Curve function definitions",
		"PARTICLES" => "Particle effect system",
		"APPLY" => "Apply properties to parent element",
		"LAYERS" => "Z-ordering container",
		"MASK" => "Clipping mask rectangle: mask(w, h)",
		"REPEAT" => "Loop elements: repeatable($var, iterator)",
		"REPEAT2D" => "2D loop: repeatable2d($x, $y, iterX, iterY)",
		"STATIC_REF" => "Static embed of another programmable",
		"PLACEHOLDER" => "Dynamic placeholder for runtime content",
		"DYNAMIC_REF" => "Dynamic embed with runtime parameter updates",
		"SLOT" => "Swappable container (plain or parameterized)",
		"SLOT_CONTENT" => "Content inside a parameterized slot",
		"INTERACTIVE" => "Hit-test region: interactive(w, h, id)",
		"GRAPHICS" => "Vector graphics drawing",
		"DATA" => "Static typed data block",
		"AUTOTILE" => "Autotile terrain pattern",
		"TILESET" => "What tile maps are drawn with: terrains, transitions where two meet, how each rise between levels is drawn, and what named cells are (where drawn, their metadata)",
		"TILEMAP" => "A tile map: rows of characters for terrain, levels and layers of cells, decor and marks",
		"TILEMAP_REF" => "Places a tile map: tilemap(name) or tilemap(external(file), name)",
		"TILEMAP_FILL" => "Places a tile map of one terrain made here: tilemap(fill([external(file),] tileset, terrain: $t, cols: $c, rows: $r)), cols by rows cells in a ring of none (its edges drawn as a written map's); a change of terrain, cols or rows makes it again",
		"ATLAS2" => "Inline sprite atlas definition",
		"PALETTE" => "Color palette definition",
		"FINAL_VAR" => "Immutable named constant",
		"NINEPATCH" => "9-patch scalable image: ninepatch(sheet, tile, w, h [, stretch|tile] [, index: n] [, fps: n]) — sheet and tile may be $params",
		"SWITCH" => "Parameter switch with O(1) enum dispatch",
		"CURSORS" => "Bitmap cursors from atlas cells: #name cursor { pointer: sheet(\"ui\", \"hand\"), hot: 3, 1 }",
		"SOUNDS" => "A bank of sounds played by name (block.sound): #ui sounds { bus: ui  click { file: \"sound/click.wav\", volume: -3db, voices: 4 } }",
		"MIX" => "The game's buses, VCAs and snapshots: #main mix { bus sfx { voices: 24 }  vca Effects: sfx, ui  snapshot paused { sfx: pause, music: -6db lowpass 0.3, fade: 200ms } }",
		"EXTENSION" => "An integration point a library installs (a skeletal animation, a video): ext name(file, input: value, …, size: w, h) — its inputs set in place when a $param changes, its settled outputs read as $name.out(\"output\") and $name.point(\"name\")",
		"VIEW3D" => "A 3D scene shown in a 2D screen, an element like any other (bh.ui.View3D): #backdrop view3d(\"menu\", width: 1280, height: 720): 0, 0 — the scene is a scene block of this file, or of an import with view3d(external(alias), \"menu\", …); speed: 0.5 slows its clock; the 2D behind shows where the scene's look draws no background or sky, and clear: no puts black there; a $param in any of them changes the view in place; from code result.getView3D(\"backdrop\")",
		"MODEL3D" => "One 3D thing shown in a 2D screen at a size in pixels, with no perspective and nothing behind it, an element like any other (bh.ui.ModelView3D): #plane model3d(\"planes/bomber.glb\", size: 96, tilt: 90, turn: $heading, roll: $bank): 200, 120 — what is shown is a model's file, a programmable3d of this file with its parameters, model3d(knight(anim => $state), size: 64), or of an import, model3d(external(kit), guard(), size: 64), or a shape, model3d(box(1, 1, 1), size: 32, color: #C08040); size is the pixels its longest side is, pixelsPerUnit: n the pixels one of its units is (several models at one scale); a programmable3d is measured as its block builds it with no parameter given, and among 2D things the element takes the square its size says; turn, pitch and roll turn the thing (round its up, its nose lifted, round its nose) and tilt raises the camera (0 level and from its side with its nose to the right, 90 from above), all degrees; look: name lights it with a look of the file, pixels: yes draws it at the screen's pixels for pixel art, pad: n leaves room round it, center: yes places it by its middle, speed: n runs its animations; the element's place is the thing's origin; a $param in any of them changes it in place; from code result.getModel3D(\"plane\")",
		"PROGRAMMABLE3D" => "A 3D thing made of one model, by parameters: #knight programmable3d(anim:[idle, walk]=idle) { model: \"chars/knight.hmd\"  animation walk: \"Walking_A\", loop: yes  play: $anim, blend: 0.15  @(weapon => sword) part \"1H_Sword\"  point hand: joint(\"handslot.r\")  @(weapon => axe) attach hand: model(\"items/axe.hmd\")  attach back: external(kit), pack(team => $team)  shader tint(color: $team)  interactive(mesh, \"knight\", autoStatus => \"status\")  sounds(fullWithin: 2, silentPast: 40) { step: \"fx.step\" } } (sounds { } plays an animation's events as a 2D thing's sounds; with (fullWithin:, silentPast:) they are heard from where the thing is) — built with builder.buildProgrammable3D(name, params) into a 3D scene",
		"PARTICLES3D" => "3D pieces that face the camera, born, moved and faded by a recipe: #sparks particles3d { count: 40  loop: no  maxLife: 0.8  size: 0.12  speed: 3  emit: cone(25)  direction: 0, 0, 1  gravity: 0, 0, -9.8  fadeOut: 0.6  colorStops: 0.0 #FFFFFF, 1.0 #FF4020  blendMode: add } — emit is point, sphere(r), cone(degrees[, r]), box(x, y, z) or ring(r); on a thing: @(hit => true) particles hand: sparks; from code builder.buildParticles3D(name)",
		"BLOCK3D" => "What a 3D scene is lit with, seen through and holds, each a root block with parameters and @() before its lines: #sky look(time:[day, night]=day) { sun: direction(-0.6, -0.3, -0.8), color: #FFF4E0  shadows: 2048, soft: 4  ambient: #8C96A8, ground: #4A4438  sky: #3F7FD0, horizon: #C3D9EA  background: #9FC4E0  fog: #C3D9EA, from: 14, to: 46 } (sky: a sky from one colour overhead to another at the horizon, with the sun; ground: the light on what faces down; soft: how far a shadow's edge is blurred); #shot camera() { rig: orbit, target: 0, 0, 1, distance: 6, tilt: 20, turn: 30, fov: 45 } (rigs fixed, orbit, follow, eye); #menu scene() { look: sky  camera: shot  ground: plane(40, 40): 0, 0, 0, color: #6E8A5C  hero: knight(anim => idle): 0, 0, 0, turn: 30  guard: knight(): 4, 0, 0, along: round, pathScale: 0.1, face: yes  theirs: external(kit), guard(): 8, 0, 0 } (external(alias): a programmable3d of an import; along: an animatedPath the thing goes along from its place, pathScale: the units of the world one unit of the path is, face: yes or climb; a camera takes along:, pathScale: and face: too) — built by builder.buildLook3D / buildCamera3D / buildScene3D, shown in a 2D screen by view3d(\"menu\", width: 1280, height: 720)",
		"MUSIC" => "Tracks of music played one at a time, by a screen's music => or from code: #music music { track title { file: \"music/title.mp3\", loop: yes } }",
	];

	static final elementSnippets:Map<String, String> = [
		"FLOW" => "flow($1) {\n\t$0\n}",
		"PROGRAMMABLE" => "#${1:name} programmable($2) {\n\t$0\n}",
		"PARTICLES" => "#${1:name} particles {\n\t$0\n}",
		"CURVES" => "curves {\n\t$0\n}",
		"PATHS" => "paths {\n\t$0\n}",
		"ANIMATED_PATH" => "#${1:name} animatedPath {\n\tpath: ${2:pathName}\n\t$0\n}",
		"DATA" => "#${1:name} data {\n\t$0\n}",
		"MASK" => "mask($1, $2) {\n\t$0\n}",
		"LAYERS" => "layers {\n\t$0\n}",
		"SLOT" => "#${1:name} slot",
		"ATLAS2" => "#${1:name} atlas2(\"$2\") {\n\t$0\n}",
		"TILESET" => "#${1:name} tileset {\n\ttileSize: ${2:8}\n\tatlas: \"$3\"\n\tterrain ${4:ground} { cells: \"$5\" }\n\t$0\n}",
		"TILEMAP" => "#${1:name} tilemap {\n\ttileset: $2\n\tsize: ${3:16}, ${4:9}\n\tlegend { \".\": $5 }\n\tterrain: [\n\t\t$0\n\t]\n}",
		"TILEMAP_REF" => "tilemap(${1:name}): ${2:0}, ${3:0}",
		"TILEMAP_FILL" => "tilemap(fill(${1:tileset}, terrain: ${2:\\$terrain}, cols: ${3:\\$cols}, rows: ${4:\\$rows})): ${5:0}, ${6:0}",
		"PALETTE" => "#${1:name} palette {\n\t$0\n}",
		"CURSORS" => "#${1:cursors} cursor {\n\t${2:pointer}: sheet(\"${3:ui}\", \"${4:hand}\"), hot: ${5:0}, ${6:0}\n\t$0\n}",
		"SOUNDS" => "#${1:ui} sounds {\n\t${2:click} { file: \"${3:sound/click.wav}\" }\n\t$0\n}",
		"MIX" => "#${1:main} mix {\n\tbus ${2:music}\n\tbus ${3:sfx}\n\tsnapshot paused { ${3:sfx}: pause, ${2:music}: -6db, fade: 200ms }\n\t$0\n}",
		"MUSIC" => "#${1:music} music {\n\ttrack ${2:title} { file: \"${3:music/title.mp3}\", loop: yes }\n\t$0\n}",
		"VIEW3D" => "view3d(\"${1:scene}\", width: ${2:640}, height: ${3:360}): ${4:0}, ${5:0}",
		"MODEL3D" => "model3d(\"${1:model.glb}\", size: ${2:96}): ${3:0}, ${4:0}",
		"FINAL_VAR" => "@final ${1:NAME} = $0",
		"REPEAT" => "repeatable(\\$$1, ${2:iterator}) {\n\t$0\n}",
		"REPEAT2D" => "repeatable2d(\\$$1, \\$$2, ${3:iterX}, ${4:iterY}) {\n\t$0\n}",
	];

	static final topLevelElements:Array<String> = [
		"PROGRAMMABLE", "DATA", "CURVES", "PATHS", "ANIMATED_PATH",
		"ATLAS2", "PALETTE", "FINAL_VAR", "RELATIVE_LAYOUTS", "TILESET", "TILEMAP", "CURSORS", "SOUNDS", "MIX", "MUSIC",
	];

	static final childElements:Array<String> = [
		"BITMAP", "TEXT", "RICHTEXT", "NINEPATCH", "FLOW",
		"LAYERS", "MASK", "TILEGROUP", "INTERACTIVE", "SLOT", "SLOT_CONTENT", "SPACER",
		"POINT", "APPLY", "GRAPHICS", "PIXELS", "PARTICLES", "REPEAT", "REPEAT2D",
		"STATIC_REF", "DYNAMIC_REF", "PLACEHOLDER", "STATEANIM", "STATEANIM_CONSTRUCT",
		"AUTOTILE", "FINAL_VAR", "SWITCH", "TILEMAP_REF", "TILEMAP_FILL", "EXTENSION", "VIEW3D", "MODEL3D",
	];

	// ---- stateanim's own arguments (not NodeType variants) ----

	/** The arguments `stateanim(file, state, …)` takes beside its state selectors (`hide =>` on a
	 *  staticRef and a dynamicRef too): the word, how it is written, what it does. */
	public static final stateAnimArguments:Array<{name:String, usage:String, description:String}> = [
		{
			name: "frame",
			usage: "stateanim(\"hero.anim\", \"walk\", frame: $k)",
			description: "Holds the stateanim at frame k of the animation playing (0 the first, only frames counted, clamped), off its own clock; setParameter moves it (AnimationSM.seekFrame)",
		},
		{
			name: "progress",
			usage: "stateanim(\"hero.anim\", \"walk\", progress: $t)",
			description: "Holds the stateanim t of the way through the animation playing (0 the first frame, 1 the last, frames weighed by their durations), off its own clock; setParameter moves it (AnimationSM.seekProgress)",
		},
		{
			name: "hide",
			usage: "stateanim(\"hero.anim\", \"slash\", hide => [weapon_front, weapon_back])",
			description: "Leaves those layers of the layered .anim out (its layers:), as sm.layer(name).visible = false; on a staticRef or dynamicRef, of every stateanim it draws. A name the .anim has not is an error naming it",
		},
	];

	// ---- Root block marker and doc comments (not NodeType variants) ----

	/** `#name export kind…`: marks a root block as the file's export. */
	public static final exportKeyword = "export";

	public static final exportDescription = "Marks a root block as exported: #name export programmable(...), any kind of root block. The file's exported names are MultiAnimResult.exports (in the order written); an import still reaches every block";

	/** `///`: a doc comment, kept by the parser on what it documents. */
	public static final docCommentDescription = "Doc comment: the /// lines directly above a root block, a parameter, an enum choice, a sound of a sounds block or a track of a music block, or one trailing a parameter, a choice, a sound or a track on its line, are kept as its doc (MultiAnimResultTools.docOf, soundDocOf); several lines join with newlines. Any other /// is a plain comment";

	public static function elementName(ctor:String):Null<String> {
		return elementNames.get(ctor);
	}

	public static function elementDescription(ctor:String):Null<String> {
		return elementDescriptions.get(ctor);
	}

	public static function elementSnippet(ctor:String):Null<String> {
		return elementSnippets.get(ctor);
	}

	public static function isTopLevel(ctor:String):Bool {
		return topLevelElements.contains(ctor);
	}

	public static function isChildElement(ctor:String):Bool {
		return childElements.contains(ctor);
	}

	/** All known NodeType constructor names. Kept in sync manually — sync-check validates. */
	public static final allElementCtors:Array<String> = [
		"FLOW", "SPACER", "BITMAP", "POINT", "STATEANIM", "STATEANIM_CONSTRUCT",
		"PIXELS", "TEXT", "RICHTEXT", "PROGRAMMABLE", "TILEGROUP", "RELATIVE_LAYOUTS",
		"PATHS", "ANIMATED_PATH", "CURVES", "PARTICLES", "APPLY", "LAYERS", "MASK",
		"REPEAT", "REPEAT2D", "STATIC_REF", "PLACEHOLDER", "DYNAMIC_REF",
		"SLOT", "SLOT_CONTENT", "INTERACTIVE", "GRAPHICS", "DATA", "AUTOTILE",
		"ATLAS2", "PALETTE", "FINAL_VAR", "NINEPATCH", "SWITCH", "TILESET", "TILEMAP", "TILEMAP_REF", "TILEMAP_FILL", "CURSORS", "SOUNDS", "MIX", "MUSIC", "EXTENSION", "VIEW3D", "MODEL3D",
	];

	// ---- Parameter types (from DefinitionType — exhaustive switch) ----

	public static function paramTypeName(type:DefinitionType):String {
		return switch (type) {
			case PPTInt: "int";
			case PPTUnsignedInt: "uint";
			case PPTFloat: "float";
			case PPTBool: "bool";
			case PPTString: "string";
			case PPTColor: "color";
			case PPTTile: "tile";
			case PPTArray: "array";
			case PPTHexDirection: "hexDirection";
			case PPTGridDirection: "gridDirection";
			case PPTEnum(values): '[' + values.join(",") + ']';
			case PPTRange(from, to): '$from..$to';
			case PPTFlags(bits): 'flags($bits)';
		};
	}

	public static function paramTypeDescription(type:DefinitionType):String {
		return switch (type) {
			case PPTInt: "Integer parameter";
			case PPTUnsignedInt: "Unsigned integer parameter (>= 0)";
			case PPTFloat: "Floating point parameter";
			case PPTBool: "Boolean parameter (true/false)";
			case PPTString: "String parameter";
			case PPTColor: "Color parameter (#RRGGBB)";
			case PPTTile: "Tile parameter (h2d.Tile, no default allowed)";
			case PPTArray: "Array parameter";
			case PPTHexDirection: "Hex direction enum";
			case PPTGridDirection: "Grid direction enum";
			case PPTEnum(_): "Enum parameter with specific values";
			case PPTRange(_, _): "Integer range parameter";
			case PPTFlags(_): "Bit flags parameter";
		};
	}

	public static final simpleParamTypes:Array<DefinitionType> = [
		PPTInt, PPTUnsignedInt, PPTFloat, PPTBool, PPTString, PPTColor, PPTTile,
		PPTArray, PPTHexDirection, PPTGridDirection,
	];

	// ---- Filters (from FilterType — exhaustive switch) ----

	public static function filterName(type:FilterType):String {
		return switch (type) {
			case FilterNone: "none";
			case FilterGroup(_): "group";
			case FilterOutline(_, _): "outline";
			case FilterSaturate(_): "saturate";
			case FilterBrightness(_): "brightness";
			case FilterGrayscale(_): "grayscale";
			case FilterHue(_): "hue";
			case FilterGlow(_, _, _, _, _, _, _): "glow";
			case FilterBlur(_, _, _, _): "blur";
			case FilterDropShadow(_, _, _, _, _, _, _, _): "dropShadow";
			case FilterPixelOutline(_, _): "pixelOutline";
			case FilterPaletteReplace(_, _, _, _): "replacePalette";
			case FilterColorListReplace(_, _): "replaceColor";
			case FilterCustom(_, _): "custom";
		};
	}

	public static function filterDescription(type:FilterType):String {
		return switch (type) {
			case FilterNone: "Remove all filters";
			case FilterGroup(_): "Group multiple filters: group(filter1, filter2)";
			case FilterOutline(_, _): "Outline: outline(size, color)";
			case FilterSaturate(_): "Saturation: saturate(value) — 1.0 = normal";
			case FilterBrightness(_): "Brightness: brightness(value) — 1.0 = normal";
			case FilterGrayscale(_): "Grayscale: grayscale(value) — 0.0-1.0";
			case FilterHue(_): "Hue shift: hue(degrees)";
			case FilterGlow(_, _, _, _, _, _, _): "Glow: glow(color, alpha, radius, [gain, quality, smoothColor, knockout])";
			case FilterBlur(_, _, _, _): "Blur: blur(radius, [gain, quality, linear])";
			case FilterDropShadow(_, _, _, _, _, _, _, _): "Drop shadow: dropShadow(distance, angle, color, alpha, radius)";
			case FilterPixelOutline(_, _): "Pixel-perfect outline";
			case FilterPaletteReplace(_, _, _, _): "Palette replacement";
			case FilterColorListReplace(_, _): "Color replacement: replaceColor: [#src] => [#dst]";
			case FilterCustom(_, _): "Custom registered filter";
		};
	}

	/** One of the engine's shaders in a line: where it goes, what it does, and how it is written with its parameters by name. */
	public static function shaderDescription(info:ShaderCatalog.ShaderInfo):String {
		final params = [for (p in info.params) p.name].join(", ");
		return 'Shader (' + info.places.join(" or ") + '): ' + info.says + '. ' + info.name + '($params), each by name or position'
			+ (info.time ? "; moves with the game's clock" : "");
	}

	public static final completableFilters:Array<FilterType> = [
		FilterOutline(null, null), FilterGlow(null, null, null, null, null, false, false),
		FilterBlur(null, null, null, null), FilterSaturate(null), FilterBrightness(null),
		FilterGrayscale(null), FilterHue(null), FilterDropShadow(null, null, null, null, null, null, null, false),
		FilterPixelOutline(null, false), FilterPaletteReplace(null, "", null, null),
		FilterColorListReplace(null, null), FilterGroup(null), FilterNone,
	];

	// ---- Transitions (from TransitionType — exhaustive switch) ----

	public static function transitionName(type:TransitionType):String {
		return switch (type) {
			case TransNone: "none";
			case TransFade(_, _): "fade";
			case TransCrossfade(_, _): "crossfade";
			case TransFlipX(_, _): "flipX";
			case TransFlipY(_, _): "flipY";
			case TransSlide(_, _, _, _): "slide";
		};
	}

	public static function transitionDescription(type:TransitionType):String {
		return switch (type) {
			case TransNone: "No transition (instant)";
			case TransFade(_, _): "Fade transition: fade(duration, easing)";
			case TransCrossfade(_, _): "Crossfade: crossfade(duration, easing)";
			case TransFlipX(_, _): "Horizontal flip: flipX(duration, easing)";
			case TransFlipY(_, _): "Vertical flip: flipY(duration, easing)";
			case TransSlide(_, _, _, _): "Slide: slide(direction, duration, [distance, easing])";
		};
	}

	public static function transitionSnippet(type:TransitionType):Null<String> {
		return switch (type) {
			case TransNone: null;
			case TransFade(_, _): "fade($1, $2)";
			case TransCrossfade(_, _): "crossfade($1, $2)";
			case TransFlipX(_, _): "flipX($1, $2)";
			case TransFlipY(_, _): "flipY($1, $2)";
			case TransSlide(_, _, _, _): "slide($1, $2)";
		};
	}

	public static final allTransitions:Array<TransitionType> = [
		TransNone, TransFade(0, null), TransCrossfade(0, null),
		TransFlipX(0, null), TransFlipY(0, null), TransSlide(TDLeft, 0, null, null),
	];

	// ---- Easings (from EasingType — exhaustive switch) ----

	public static function easingName(type:EasingType):String {
		return switch (type) {
			case Linear: "linear";
			case EaseInQuad: "easeInQuad";
			case EaseOutQuad: "easeOutQuad";
			case EaseInOutQuad: "easeInOutQuad";
			case EaseInCubic: "easeInCubic";
			case EaseOutCubic: "easeOutCubic";
			case EaseInOutCubic: "easeInOutCubic";
			case EaseInBack: "easeInBack";
			case EaseOutBack: "easeOutBack";
			case EaseInOutBack: "easeInOutBack";
			case EaseOutBounce: "easeOutBounce";
			case EaseOutElastic: "easeOutElastic";
			case CubicBezier(_, _, _, _): "cubicBezier";
		};
	}

	public static final allEasings:Array<EasingType> = [
		Linear, EaseInQuad, EaseOutQuad, EaseInOutQuad,
		EaseInCubic, EaseOutCubic, EaseInOutCubic,
		EaseInBack, EaseOutBack, EaseInOutBack,
		EaseOutBounce, EaseOutElastic,
	];

	// ---- Path commands (from ParsedPaths — exhaustive switch) ----

	public static function pathName(type:ParsedPaths):String {
		return switch (type) {
			case MoveTo(_, _): "moveTo";
			case LineTo(_, _): "lineTo";
			case Forward(_): "forward";
			case TurnDegrees(_): "turn";
			case Checkpoint(_): "checkpoint";
			case Bezier2To(_, _, _, _): "bezier"; // 2-point form of bezier() — "quadratic" is not a parser keyword
			case Bezier3To(_, _, _, _, _): "bezier";
			case Arc(_, _): "arc";
			case Close: "close";
			case Spiral(_, _, _): "spiral";
			case Wave(_, _, _): "wave";
			case Heights(_, _, _): "z";
		};
	}

	public static function pathDescription(type:ParsedPaths):String {
		return switch (type) {
			case MoveTo(_, _): "Move to point: moveTo(x, y) — , z: height sets the height the path is at (for 3D)";
			case LineTo(_, _): "Line to point: lineTo(x, y) — lineTo(x, y, z: climb) climbs too: a path with a z: has heights, for what moves in 3D";
			case Forward(_): "Move forward: forward(distance) — forward(distance, z: climb) climbs too";
			case TurnDegrees(_): "Turn angle: turn(degrees)";
			case Checkpoint(_): "Named checkpoint: checkpoint(\"name\")";
			case Bezier2To(_, _, _, _): "Quadratic bezier: bezier(endX, endY, cpX, cpY)";
			case Bezier3To(_, _, _, _, _): "Bezier curve: bezier(endX, endY, cp1X, cp1Y[, cp2X, cp2Y]) — one control point = quadratic, two = cubic; a z: height after a point gives it a height: bezier(60, 0, z: 0, 30, 0, z: 40)";
			case Arc(_, _): "Arc segment: arc(radius, angleDelta) — arc(radius, angleDelta, z: climb) climbs as it turns";
			case Close: "Close path back to start";
			case Spiral(_, _, _): "Spiral: spiral(radiusStart, radiusEnd, angleDelta)";
			case Wave(_, _, _): "Wave: wave(amplitude, wavelength, count)";
			case Heights(_, _, _): "Height of a point of a path, after it: lineTo(x, y, z: height)";
		};
	}

	// Completion source. Bezier2To is intentionally absent: both bezier forms share
	// the "bezier" keyword, so the Bezier3To entry (whose description covers the
	// quadratic 2-point form) is the single completion for it.
	public static final allPathCommands:Array<ParsedPaths> = [
		MoveTo(null, null), LineTo(null, null), Forward(null), TurnDegrees(null),
		Checkpoint(""), Bezier3To(null, null, null, null, null),
		Arc(null, null), Close, Spiral(null, null, null), Wave(null, null, null),
	];

	// ---- Curve operations (from CurveOperation — exhaustive switch) ----

	public static function curveName(type:CurveOperation):String {
		return switch (type) {
			case Multiply(_): "multiply";
			case Compose(_, _): "apply";
			case Invert(_): "invert";
			case Scale(_, _): "scale";
		};
	}

	public static function curveDescription(type:CurveOperation):String {
		return switch (type) {
			case Multiply(_): "Multiply curves: multiply: [curve1, curve2]";
			case Compose(_, _): "Apply composition: apply: inner, outer";
			case Invert(_): "Invert curve: invert: curveName";
			case Scale(_, _): "Scale curve: scale: curveName, factor";
		};
	}

	public static final allCurveOps:Array<CurveOperation> = [
		Multiply(null), Compose("", ""), Invert(""), Scale("", null),
	];
}
