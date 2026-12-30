# Claude AI Instructions for hx-multianim

## Project Overview

**hx-multianim** is a Haxe library for creating animations and pixel art UI elements using the [Heaps](https://heaps.io/) framework. It provides a custom `.manim` language for defining state animations and programmable UI components.

## Key Technologies

- **Language**: Haxe
- **Framework**: Heaps (game/graphics framework)
- **Parser**: Custom hand-written lexer/parser in `MacroManimParser.hx` using `peek()`/`advance()`/`match()`/`expect()` (runs both at compile-time and runtime). `.anim` parser in `AnimParser.hx` is separate.
- **Package Manager**: Lix (recommended)

## Project Structure

| Path | Description |
|------|-------------|
| `src/bh/multianim/MultiAnimParser.hx` | Shared parser AST types + thin `parseFile` facade that delegates to `MacroManimParser`. Despite the name this is ~1200 lines of enum/typedef declarations (`NodeType`, `ReferenceableValue`, `TileSource`, `DefinitionType`, …), not parsing logic. Candidate for rename to `MultiAnimTypes.hx` / split. |
| `src/bh/multianim/MultiAnimBuilder.hx` | Builder for resolving parsed structures |
| `src/bh/multianim/MacroManimParser.hx` | Main parser for `.manim` files (used at both compile-time and runtime) |
| `src/bh/multianim/ManimNeeds.hx` | What a file needs of its host, from the parse alone: `ManimNeedsTools.needsOf(result)` (sheets and cells, tiles, fonts, anims, imports, cells taken from an imported tileset (`importCells`), custom filters, cursors, sounds, music, sound files, `ui` bank keys, the integration points it places and the files they read (`exts`, `extFiles`); a `$reference` by every value it can have; `fromParameters`) and `animNeedsOf(loaded)` for `.anim`. No Heaps, no loader: for a CLI, the studio, the LSP |
| `src/bh/multianim/ProgrammableCodeGen.hx` | Macro code generation for `@:manim`/`@:data` |
| `src/bh/multianim/BuildPlan.hx` | Checked declaration order and defaults cached on a parsed scope. Keep instance values out of the cache. Owns nine-patch precedence. `ParamValues` handles inputs from code. |
| `src/bh/multianim/ConditionChain.hx` | Shared sibling state for `@()`, `@else`, and `@default`. The builder evaluates guards and the macro emits short-circuit expressions. |
| `src/bh/multianim/RepeatPlan.hx` | Numeric axes for folding, runtime evaluation, and generated expressions. A body dependency must force a rebuild even if it is also a scalar dependency. `built(node, live)` for the builder (the names as parsed kept on the node), `generated(node, refs)` for codegen. |
| `src/bh/multianim/ParamRefs.hx` | The params a parsed value or subtree uses, one walk for both backends: `expression`, `condition`, `coordinates`, `filter`, `tileSource`, `graphicsElement`, `pixels`, `conditions(node)`, `subtree(nodes)` (what builds a `@switch` arm or a repeat's body again), `nodeValues(node)`, `visibilityOf(scope)` (what the conditions use, kept on the node: an update of any other param decides no visibility again). `ParamRefs.raw` gives names as written (the builder follows `@final`s and element reads itself); codegen's `dependencies` follows them as it walks. A new `NodeType` says what it reads in `walk` |
| `src/bh/multianim/ProgrammableBuilder.hx` | Base class for macro-generated factories |
| `src/bh/multianim/LiveProgrammable.hx` | What a tool sees of a built programmable, from either path: `BuilderResult` and every `@:manim` instance implement it (`getNamedKeys`, `getNamedDrawn(name, ?index, ?indexY)`, `getSlotEntries`, `getDynamicRefKeys`, `getParameterValues`, `getRoot`, `getProgrammableName`; extends `UIInteractiveSource`). The DevBridge reads both kinds through it; `ReloadableRegistry.getAllLive()` lists them |
| `src/bh/multianim/LayoutAlignRoot.hx` | Base class for codegen instances with aligned layouts |
| `src/bh/multianim/data/` | Data-block tables at runtime: `DataTable` (rows by id), `DataPick` (weighted/chance draws), `DataRandom` (Mulberry32), `DataRegistry` (what the DevBridge's `data_*` ops read), `DataReads` (a `@:data` class's counted reads, `readsSince()`). `DataSchema` holds the table/ref/pick helpers the parser, builder and codegen share — no Heaps, so all three can use it |
| `src/bh/base/TileMap.hx` | A tile map at runtime (`builder.buildTilemap(name)`): terrains, levels with their edges and sides, layers, y-sorted actors, per-cell metadata, changes while running; `TileMap.showing` for the DevBridge and hot reload. On the isometric and hex grids its ground is drawn back to front, what stands up and the raised cells (lifted) among the actors |
| `src/bh/multianim/Programmable3D.hx` | A `#name programmable3d(…) { … }` built (`builder.buildProgrammable3D(name, ?params)`): one model in a 3D scene (an `h3d.scene.Object`) with its animations, items shown, attach points, what is attached to them (`attach`: a model file or another `programmable3d`, of the file or of an import) and tint by parameters; every line read again on `setParameter`. Parsed in `MacroManimParser.parseProgrammable3D` (`Programmable3DDef`) |
| `src/bh/ui/UIInteractives3D.hx` | The `interactive(shape, "id", …)` lines of 3D things as a screen's interactives: an `h2d.Object` over the 3D picture with its camera; `addThing(thing)` gives a `UIInteractiveSource` for `addInteractives`. The pointer is tested by a ray (`Interactive3D.rayDistance`, nearest thing wins) through `MAObject.hitTest`; each interactive's rectangle is the one round its shape as drawn |
| `src/bh/base/Model3D.hx` | A 3D model as a `programmable3d` uses one: makes its object, gives its animations by name. From `ResourceLoader.loadModel` (`loadModelImpl`: Heaps' HMD by default; a game replaces it to read glTF). hx-multianim reads no model format itself |
| `src/bh/multianim/Look3D.hx` / `CameraRig3D.hx` / `Scene3D.hx` (`Block3D.hx` their base) | `#name look(…)`, `#name camera(…)`, `#name scene(…)` built (`builder.buildLook3D` / `buildCamera3D` / `buildScene3D`): a scene's sun, shadows, ambient, background and fog (`applyTo(scene, ?engine)`; fog is a shader put on what is lit by `LookLights3D` and on what is not by `LookOutput3D`, the second only where a `FogMark3D` on the pass says so: the engine marks what a `.manim` file makes, a game's own unlit sea or sky stays as it is); a camera rig (`fixed`, `orbit`, `follow`, `eye`) a game tells what to follow and updates each frame, `CameraRig3D.screenOf` for a world point on screen; things stood at places with a look and a camera (`addTo`, `update`, `thing(label)`, `programmable(label)`). Each re-reads its lines on `setParameter`, as a `Programmable3D` does (`Block3D.heldOf`) |
| `src/bh/multianim/PbrLook3D.hx` | What a `look` does in a Heaps PBR scene (a `RendererFX`, one a scene, made by `Look3D.applyTo` when the renderer is PBR): its sun and shadow, `environment:` (or a panorama made of `ambient` / `ground`), `exposure:`, `bloom:`, depth fog before tone mapping; `remove()` gives the renderer back what it had |
| `src/bh/ui/View3D.hx` | A 3D scene of its own inside a 2D screen: an `h2d.Bitmap` whose picture is the scene drawn each frame (`show(scene)`, `add(thing)`, `s3d`, `pointer`, `pins`, `sharpness`, `resize`). In `.manim` an element of the language: `#name view3d("scene", width: w, height: h[, speed: n][, clear: yes])` (`VIEW3D(View3DDef)`, `MacroManimParser.parseView3D`, `MultiAnimBuilder.buildView3D` / `setView3D` set in place on a parameter, `ProgrammableCodeGen.generateView3DCreate`); from a result or a generated class `getView3D(name)`. Freed when its subtree is built again (`Extensions.DisposedWithSubtree`) |
| `src/bh/ui/ModelView3D.hx` | One 3D thing in a 2D screen at a size in pixels (a `View3D` whose camera, light and picture are worked out from the thing: no perspective, nothing behind, placed by the thing's origin): `setThing`, `fit(size, ?pixelsPerUnit)`, `makeRoom()`, `turn` / `pitch` / `roll` / `tilt`, `setLook`. In `.manim` the element `#name model3d(what, size: n \| pixelsPerUnit: n, …)` (`MODEL3D(Model3DDef)`, `MacroManimParser.parseModel3D`, `MultiAnimBuilder.buildModel3D` / `setModel3D` set in place on a parameter, `ProgrammableCodeGen.generateModel3DCreate`); `getModel3D(name)`. Not `bh.base.Model3D`, which is a loader's model |
| `src/bh/multianim/World3D.hx` | What 3D things are in, asked for the ground they lie on and the camera they are heard from: a `Scene3D`'s root and a `View3D`'s scene are each a `World3D` (`scene.ground`, `scene.listener`, `view.ground`, `view.listener`; a view is a world apart from the game's `Programmable3D.worldGround` / `.listener`). `Worlds3D.groundOf` / `listenerOf`, and `inScene` (a `tween3D` ends when its thing is in no scene that is shown) |
| `src/bh/multianim/Live3D.hx` | The 3D things in use now, for a hot reload (`Reloadable3D`: a `Programmable3D`, `Particles3D`, `Scene3D`, `Look3D`, `CameraRig3D`): `Live3D.builderReplaced(path, builder)` reads each again in place (`reloadFrom`), called by `ScreenManager.hotReloadFile` beside the tile maps' refresh. Listed by `onAdd`/`onRemove` of a drawn scene, a look by `applyTo`/`removeFrom`, a camera while updated. The list is a dev build's (`-D MULTIANIM_DEV`): without it nothing is listed and `builderReplaced` does nothing. A file read again is also the one every loaded file that imports it builds from (`MultiAnimBuilder.importReplaced`) |
| `src/bh/multianim/Ride3D.hx` | A 3D thing or a camera going along an `animatedPath` of the file (`new Ride3D(builder.createAnimatedPath(name), object)`, `setOrigin`, `pathScale`, `face`, `update(dt)`): the path's `x, y` on the ground, its heights (`z:` in a path) up, its `scaleCurve` and `rotationCurve` over the thing's own. A scene's `along:` line and a `camera`'s `along:` make one (`scene.ride(label)`, `scene.onPathEvent`, `camera.ride`) |
| `src/bh/multianim/Many3D.hx` | Many of one thing drawn together on `h3d.scene.MeshBatch` (`builder.buildMany3D(name)`, `Many3D.of(object)`): `add(x, y, z, turn, size)`, `place`, `tint`, `removeAt`; from about 1000 things on, 5 to 20 times cheaper than separate ones |
| `src/bh/multianim/Horde.hx` (`HordeModels.hx`, `HordeShaders.hx`, `HordeMaterials.hx`) | Hundreds of animated figures with skeletons, a call a model (`docs/horde.md`): `HordeModels` bakes every clip into a picture of joint matrices, `Horde.add(id)` gives a `Figure` (place, turn, `play`, owner's colour, flash, outline, dissolve, picking). `HordeMaterials.forScene` picks the passes by the scene's renderer: classic forward, or PBR (`PbrHordeMaterials`: deferred, or `new PbrHordeMaterials(true)` for its forward pass). On `MeshBatch`; every per-figure parameter must be in `HordeSkin`, since a batch does not feed those of a shader with a lower priority. Test: `HordeTest`, its model made by `test/horde/peg.py` |
| `src/bh/ui/Pins3D.hx` | The 2D layer that keeps the `pin point: name(…)` lines of 3D things over their points every frame (`addThing`, `refresh`); `fullSizeAt:` scales by distance |
| `src/bh/multianim/Shapes3D.hx` | The shapes a 3D thing can be with no model file: `box`, `sphere`, `cylinder`, `capsule`, `plane` (`model: box(1, 1, 1)`, `attach p: sphere(0.1)`, a scene's things; `Shapes3D.make` from code). Primitives are cached by kind and sizes; a box is unindexed so its faces shade flat |
| `src/bh/multianim/Particles3D.hx` | `#name particles3d { … }` built (`builder.buildParticles3D(name)`): camera-facing pieces on `h3d.parts.Particles`, a 2D `particles` block's words plus `emit: point \| sphere \| cone \| box \| ring`, `direction`, `gravity: x, y, z`, `relative`. Pieces are unlit (their own colours; a look's fog is on them but for `fog: no`). Sizes Heaps' `tmpBuf` itself when made: on JS that buffer is a typed array that does not grow as Heaps writes it |
| `src/bh/base/TileGrid.hx` | The grid a tileset lays its tiles on (`grid: orthogonal \| isometric \| hex, …`): cells to pixels and back, where a frame stands on its cell, the box around cells, the neighbours (8, or a hex's 6), the faces a raised cell shows |
| `src/bh/audio/` | Sound played by name: `Audio` (`ScreenManager.audio`; banks from `sounds` blocks, the `mix` block's buses/VCAs/snapshots, `music` tracks, widget sounds via `playUi`, `history`), `AudioBackend` with `HeapsBackend` (`hxd.snd`; an MP3 with a LAME/Lavc tag played gapless on HashLink, `GaplessMp3Data`; a track's repeat from past its intro, `LoopFromData`) and `LogBackend` (nothing heard, every play a log line: what tests use), `AudioNames` (`@:build` typed name constants) |
| `src/bh/multianim/ShaderCatalog.hx` | The engine's shaders described, no Heaps: where each goes, what it does, every parameter's type, default, range, step, unit and label (the studio, `ManimNeeds`, the LSP read it) |
| `src/bh/multianim/ExtCatalog.hx` / `Extensions.hx` | Integration points (`ext name(...)`): `ExtCatalog` describes each point without Heaps (`ExtPointInfo`: inputs as `ShaderParamInfo`, outputs settled or live, events, files, licence; the parser checks arguments against it); `Extensions` is what a library registers at run time (`register`, `ExtElement`, `ExtContext`, `ExtHost` the placed object, `advance` on the screen's clock, `whenMissing` error or box) |
| `src/bh/base/shaders/BuiltinShaders.hx` | The shaders themselves (HXSL on `filters/EngineScreenShader`), made as `filters/EngineShaderFilter`s: set in place by `setParams`, timed by `ShaderClock`; `filters/StageFade` crossfades `ScreenManager.setStageShader` |
| `src/bh/base/RegisteredNames.hx` | The rule for names registered for the whole game (`CursorManager`, `Audio`'s sound banks and music blocks): a file's own name again replaces (a reload) and the names it has no more are dropped, another file's or code's is an error naming both. A new registry follows it |
| `src/bh/base/Clock.hx` | `ScreenManager.clock`: `paused`/`scale` with listeners, set by the DevBridge's pause or the game; a signal services (sound) follow, not a brake |
| `src/bh/multianim/dev/DevBridge.hx` | Dev JSON-RPC bridge for runtime inspection/manipulation (`-D MULTIANIM_DEV`): every op, game ops, the game's data, event buffers |
| `src/bh/multianim/dev/transport/` | How the DevBridge is reached: `HttpServerTransport` (HashLink HTTP + SSE), `PageTransport` (`window.hxDevBridge`), `WebSocketTransport` (browser → relay) |
| `src/bh/multianim/dev/HotReload.hx` | Live `.manim` reload types (`-D MULTIANIM_DEV`): `FileChangeDetector`, reload events and reports; the reload itself is `ScreenManager.hotReload`. Only loaded `.manim` files are reloaded: an `.anim` is not (`ReloadFileType.Anim` is never produced) |
| `src/bh/stateanim/AnimParser.hx` | Parser for `.anim` state animation files: `AnimFileParser` (the parse, `loaded()`, the static finders; no Heaps, so the LSP and `ManimNeeds` use it; `parseLoaded(text, name)`) and `AnimParser extends AnimFileParser` (frames, cache, `createAnimSM`) |
| `src/bh/multianim/ManimKeywordInfo.hx` | Keyword metadata for LSP/tooling (exhaustive switch on parser enums) |
| `src/bh/base/TweenManager.hx` | Tween/animation system (owned by ScreenManager); 3D things by `tween3D(object, seconds, [Turn(360), PlaceZ(3), Size(1), ShaderInput(…), Parameter(…)])`, any tween eased by a curve with `setCurve` |
| `src/bh/ui/screens/ScreenManager.hx` | Screen stack, transitions, modal overlay, TweenManager owner |
| `src/bh/ui/screens/UIScreen.hx` | Screen base class + interactives/helpers wiring |
| `src/bh/ui/screens/UIScrollableScreen.hx` | Scrollable screen base (whole-screen mousewheel scrolling) |
| `src/bh/ui/controllers/` | `UIDefaultController` + interaction controllers (SelectFromHand, PickTarget) |
| `src/bh/ui/UIMultiAnimGrid.hx` | Grid higher-order component (rect/hex, drag-drop, card targeting) |
| `src/bh/ui/UICardHandHelper.hx` | Card hand higher-order component (draw/discard, targeting, combining) |
| `src/bh/ui/ScreenShakeHelper.hx` | Additive screen shake for impact feedback |
| `src/bh/ui/FloatingTextHelper.hx` | AnimatedPath-driven floating text manager |
| `lsp/` | LSP language server for `.manim`/`.anim` (compiles to JS via `-D noheaps`) |
| `vscode/` | VS Code extension: syntax highlighting, language config, LSP client |
| `test/` | Test suite |

## Build & Run Commands

```bash
# Compile the library
haxe ./hx-multianim.hxml

# Run tests (parsing and rendering verification)
test.bat run        # Run all tests
test.bat run 7      # Run only test #7
test.bat gen-refs   # Generate reference images
test.bat report     # Open test report in browser
test.bat 3d         # Tile maps against 3D renders (test/tile3d), held to its baseline (~7 min)
test.bat 3d report  # The same, then open build/tile3d/index.html
test.bat 3d update  # Write test/tile3d/baseline.txt from this run (after a change that improves it)
test.bat 3d export  # The last run's captured tiles and every case into ../hx-multianim-playground (its "Tiles from 3D" demo)
```

`test.bat` output is optimized for AI parsing (structured key-value results). Running `hl build/hl-test.hl` directly produces raw trace output not designed for automated consumption.

```bash
# LSP server
haxe lsp/lsp-server.hxml       # Compile LSP server to lsp/bin/server.js
haxe lsp/test-lsp.hxml          # Compile LSP tests
node lsp/bin/test.js             # Run LSP tests
```

Playground lives in a separate repository: `../hx-multianim-playground`. Usually running at: http://localhost:3000, if not you can `npm run dev`

## Workflow

1. **Parsing**: `MacroManimParser` converts `.manim` file text to AST with `Node` structures
2. **Building**: `MultiAnimBuilder` resolves references, expressions, and type conversions (runtime)
3. **Macro codegen**: `MacroManimParser` parses `.manim` at compile time, `ProgrammableCodeGen` generates typed Haxe classes

## File Formats

### `.manim` - Multi Animation / UI Elements
Used for programmable UI components, layouts, palettes, and paths.

### `.anim` - State Animations
Used for sprite state animations with playlists. Free-form layout (newlines are whitespace). Structure:

```anim
sheet: sheetName
states: stateName(value1, value2)
center: x,y
allowedExtraPoints: [point1, point2]
fps: 20

@final OFFSET_X = 5

metadata {
    health: 100
    speed: 1.5
    tint: #FF0000
    @(state=>value) damage: 50
    @(state=>other) damage: 30
}

animation animationName {
    fps: 20
    loop: yes | <number>
    playlist {
        sheet: "sprite_${state}_name"
        event <name>    # or: event <name> x,y | event <name> random x,y,radius | event <name> { key:type => value }
        filter tint: #FF0000
        filter none
    }
    filters {
        tint: #FF0000
        brightness: 0.8
        @(state=>value) outline: 2.0, #FFFF00
        @else pixelOutline: #00FF00
        replaceColor: [#FF0000] => [#0000FF]
    }
    extrapoints {
        @(state=>value) pointName: x,y
        @(state != value) pointName: x,y
        @(state=>[v1,v2]) pointName: x,y
        @(state >= 3) pointName: x,y
        @(state => 1..5) pointName: x,y
        @else pointName: x,y
        @default pointName: x,y
    }
}
```

**Key `.anim` features:**
- `${stateName}` - State variable interpolation in sheet names (validated against defined states)
- `extrapoints` - Named points for effects/interactions (bullets, particles, etc.)
- Conditionals: `@(state=>value)`, `@(a=>x, b=>y)` all of them (or stacked `@(a=>x) @(b=>y)`), `@(state != value)` negation, `@(state=>[v1,v2])` multi-value, `@(state != [v1,v2])` negated multi-value
- Comparison conditionals: `@(state >= N)`, `@(state <= N)`, `@(state > N)`, `@(state < N)`
- Range conditionals: `@(state => min..max)`
- `@else` / `@else(condition)` / `@default` conditionals in extrapoints, metadata, and playlists
- `@final` named constants: `@final X = 42`, usable as `$X` in coordinates
- Compact shorthand: `animation name { ... }` (name as keyword after `animation`)
- `anim` one-liner: `anim name(fps:N, loop:yes): "sheetName"` for simple single-sheet animations
- `flipX: yes`/`flipY: yes` — flip all frames horizontally/vertically *in place*. Sprite stays in the same untrimmed screen footprint regardless of where the pivot sits within it. Trim offsets, extrapoints and point events auto-mirror. Per-animation or file-level default. Works in `animation {}` blocks and `anim` shorthand
- File-level defaults: `fps:`, `loop:`, `center:`, `flipX:`, `flipY:` can be set once at file level; an `animation { center: x, y }` of its own puts its frames, extra points and flip about it instead
- Metadata types: int, float, string, color (`#RRGGBB`), list of words (`tags: [beast, wolf]`)
- `sounds { fire: "fx.shot" }` (before animations) — the sound each event plays, by the state machine through the loader's audio after `onAnimationEvent` and the `addEventListener` listeners (`parser.sounds`, `animSM.sounds`/`animSM.audio`)
- Annotations for tools: `@name(value, key: value)` at the top level, kept and never acted on (before an animation it is the animation's); `parsed.loaded()` gives them with the whole file as written and a span for every value (`AnimSpan`), so a tool can edit one value in place
- `offset: x, y` after a playlist `sheet:`/`file:` line — nudges its frames, applied before flip
- Layers: `layers: shadow, body, hat` then `layer name @(cond) { sheet: … blend: add }` blocks in each animation (no playlist). One clip per layer, all on the timeline's frame (`timeline: name`, or the first layer with a block); other layers name frames only, as many as the timeline. `AnimationSM.setState(name, value)` changes a state while playing (keeps the frame if the length is the same), `layer(name)`, `detachLayer(name, parent)` / `attachLayer(name)`. A `stateanim` selector that names a param is tracked: `setParameter` calls `setState`. In `.manim`, `hide => [hat, glow]` on a `stateanim` (or a `staticRef`/`dynamicRef` of a figure: every stateanim it draws) leaves layers out (`AnimationSM.hideLayerIn`)
- `AnimationSM.seekFrame(n)` / `seekProgress(t)` hold the animation at a frame (frames only, not events or filter lines; clamped), paused; `.manim` `stateanim(…, frame: $k)` / `progress: $t` does it off its own clock, moved by `setParameter`
- Event metadata: `event name { key:type => value, ... }` with typed payload (`TriggerData` event)
- Typed filters: `filters { }` block with `tint`, `brightness`, `saturate`, `grayscale`, `hue`, `outline`, `pixelOutline`, `replaceColor`, `none`. Supports state conditionals (`@()`, `@else`, `@default`). Applied at runtime via `AnimationSM`.
- Playlist filters: `filter tint: #FF0000` / `filter none` entries in playlist for per-frame filter changes
- `AnimMetadata` - Typed metadata access with state-aware matching: `getIntOrDefault(key, default, ?stateSelector)`, `getIntOrException(key, ?stateSelector)`, `getFloatOrDefault(key, default, ?stateSelector)`, `getFloatOrException(key, ?stateSelector)`, `getStringOrDefault(key, default, ?stateSelector)`, `getStringOrException(key, ?stateSelector)`, `getColorOrDefault(key, default, ?stateSelector)`, `getColorOrException(key, ?stateSelector)`. Accessed via `parsed.metadata`.

## Guidelines for Modifications

1. **Always compile after changes**: `haxe hx-multianim.hxml`
2. **Run visual tests**: Verify with `test.bat run`
3. **Keep types consistent**: Use established enum/typedef patterns
4. **Document complex parsing**: Add comments explaining parsing patterns
5. **Update related files**: Changes to parser may require builder/UI updates
6. **Add tests for new features**: See `.claude/rules/testing-and-debugging.md`
7. **No `${…}` in a Haxe string, anywhere in the repo** (`src/`, `test/`, `lsp/`): write `'… ' + a.b + ' …'`, or `$name` for a plain name. Haxe parses each `${…}` in time that grows with the block's offset in its file (over 10 ms each late in a big file); the 944 in `src/` once cost every project that uses the library about 6 s a compile. `$name` is free. A `.manim` file's own `${…}` is another thing, read by the library's parser, and stays.

## Documentation References

- **`docs/manim.md`**: Full language documentation for `.manim` and `.anim` formats, particles, animated paths, UI components.
- **`docs/anim.md`**: The `.anim` guide, with worked examples (`docs/anim-reference.md` is the quick lookup). Keep the two in step when `.anim` changes.
- **`docs/tilemaps.md`**: The tile maps tutorial, seven lessons from a sheet to a playable map, with an error table; pictures are the tile tests' references. Keep it in step with `manim-reference.md`'s "Autotile" and "Tilesets and Tile Maps" when tile-map syntax changes.
- **`docs/animpaths.md`**: The animated paths guide: curves, timing, events, looping, colour (the reference rows are in `manim-reference.md`).
- **`docs/manim-reference.md`**: Comprehensive quick-lookup reference of ALL `.manim` elements, properties, and operations. **Always update this file** when adding/changing parser elements, builder features, filters, blend modes, coordinate systems, particle properties, path commands, or any other `.manim` language construct.
- **`docs/anim-reference.md`**: Quick-lookup reference for the `.anim` state animation format — declarations, conditionals, filters, metadata API, and `AnimationSM` Haxe API. **Always update this file** when adding/changing `.anim` parser features.
- **`docs/manim-cookbook.md`**: Practical pattern-based guide — buttons, tooltips, sidebars, panels, health bars, inventory grids, drag-drop, card hand, dialogue, skill trees, particles, animated paths, character sheets, status effects, data blocks, and Haxe wiring. **Consult this first** when building new screens or UI features.
- **`docs/horde.md`**: Hundreds of animated 3D figures (`Horde`): what a model must be, a figure's API, settings for a slow card, measured costs
- **`docs/devbridge.md`**: DevBridge MCP server — 47 JSON-RPC methods for runtime inspection, manipulation, input injection, hot-reload, game-registered custom ops (queries/commands/events), the game's data (`data_list`/`data_get`/`data_pick`: tables, picks and trees from `DataRegistry`), its tile maps (`map_list`/`map_get`), and its sound (`audio_state`/`audio_log`/`audio_set`). SSE streaming for lifecycle events (screen changes, hot reload, parameter changes, custom events, game events, audio history lines). `pause` sets `ScreenManager.clock.paused` too. Only compiles with `-D MULTIANIM_DEV`. Default port 9001, configurable via `HX_DEV_PORT` env var; bind address defaults to `0.0.0.0`, configurable via `HX_DEV_BIND`. `HX_DEV_TOKEN` requires a token on every request (no auth without it) and `HX_DEV_ORIGIN` sets the CORS origin. Browser (JS) builds with `-D MULTIANIM_DEV` are reached through `window.hxDevBridge` or a WebSocket relay (`?devbridge=ws://127.0.0.1:9010`, the MCP server's `--listen` mode); `test/devbridge-page.md` has the checks.
- **`docs/hot-reload.md`**: Hot reload subsystem — `FileChangeDetector`, `ReloadableRegistry`, `SignatureChecker`, state snapshot/restore across `.manim` reloads (`.anim` files are not reloaded). `-D MULTIANIM_DEV` only.
- **`docs/vscode-extension.md`**: VS Code extension — syntax highlighting, LSP client, language config, grammar maintenance.
- **`TECHNICAL-DOCS.md`**: Architecture overview — parser, builder, macro codegen, incremental mode, UI layer, runtime systems.
- **`CHANGELOG.md`**: Running log of Added/Changed/Fixed entries. Append to the top section when introducing user-visible changes.
- **Heaps framework**: https://heaps.io/documentation/home.html — Source: https://github.com/heapsIO/heaps

## Split Documentation

Detailed reference docs are in `.claude/rules/` (auto-loaded):

| File | Content |
|------|---------|
| `manim-language.md` | .manim quick reference: elements, conditionals, expressions, coordinates, filters, particles, animated paths |
| `ui-components.md` | UI element settings, interactives, slots, drag-drop, flow, dynamic refs |
| `testing-and-debugging.md` | Adding tests, testing pitfalls, debug tracing, Haxe pitfalls, environment notes, parser notes |
| `runtime-systems.md` | Card hand helper, interaction controllers, TweenManager, screen transitions, modal overlay, tooltip/panel fades, scrollable screen, FloatingTextHelper, ScreenShakeHelper |
