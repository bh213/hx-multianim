# Testing, Debugging & Pitfalls

## Adding a New Test

Visual tests live in [`test/src/bh/test/examples/ProgrammableCodeGenTest.hx`](../../test/src/bh/test/examples/ProgrammableCodeGenTest.hx) and produce 3-image comparisons (reference + builder + macro) via `simpleMacroTest()`. There is no `AllExamplesTest.hx` — `ProgrammableCodeGenTest` is the visual runner. Other files in `test/src/bh/test/examples/` (e.g. `UIMultiAnimGridTest`, `ScreenTransitionTest`) are subsystem-specific and follow the same pattern when they need visual comparison.

To add a new visual test:

1. **Create test directory**: `test/examples/<N>-<testName>/` (N = next number)

2. **Create `.manim` file**: `test/examples/<N>-<testName>/<testName>.manim` with a programmable named after the test feature.

3. **Register the programmable** in [`test/src/bh/test/MultiProgrammable.hx`](../../test/src/bh/test/MultiProgrammable.hx). The `@:build(ProgrammableCodeGen.buildAll())` macro generates a typed factory (`mp.<field>.create()`) from this declaration:
   ```haxe
   @:manim("test/examples/<N>-<testName>/<testName>.manim", "<programmableName>")
   public var <fieldName>;
   ```

4. **Add test method** in `ProgrammableCodeGenTest.hx`:
   ```haxe
   @Test
   public function test<N>_<TestName>(async:utest.Async):Void {
       simpleMacroTest(<N>, "<testName>", () -> createMp().<fieldName>.create(), async);
   }
   ```
   Optional trailing args on `simpleMacroTest`: `placeholderValues`, `extraSetup`, `scale`, `similarityThreshold`. For `.manim` files designed at native resolution, pass `4.0` scale (most existing tests) or `1.0` for screen-sized layouts. For tests that need custom builder vs macro phases (e.g. animation freezing, see `test101_AnimFlip`), don't use `simpleMacroTest` — call `buildRenderScreenshotAndCompare` / `clearScene` / `captureScreenshotRaw` directly and remember to call `addTitleOverlay()` after adding the macro root.

5. **Generate reference image** (test.bat gen-refs uses a dynamic loop — no manual entries needed):
   - Run `test.bat run` to generate screenshot
   - Run `test.bat gen-refs` to copy as reference
   - Verify with `test.bat run` again (should pass)

## Testing Pitfalls

- **utest 2.0-alpha**: Test methods MUST start with `test` prefix to be discovered by the runner. `@Test` metadata alone is NOT sufficient.
- **manim version header**: Parser tests need `version: 1.0` header — prepend to test strings or they'll fail with "version expected".
- **Bitmap syntax for tests**: Use `bitmap(generated(color(w, h, #color)))` for tests without real assets. `bitmap("name")` is NOT valid syntax.
- **Never blindly gen-refs on failures**: When tests fail, ALWAYS investigate each failure first — open the `.manim` file, trace the color/value through the code, and confirm the new visual is correct before regenerating references. A visual change could be a bug, not just an expected consequence.
- **utest warnings = FAIL**: Tests with 0 assertions are utest "warnings" which make `stats.isOk` false → status FAILED. Always add at least one `Assert.*` call per test method.
- **Visual test titles**: Titles come from test CODE (`testTitle` property set in each test method), NOT from `.manim` files. Do NOT add title elements to `.manim` test files.
- **Visual test scale**: Default scale is 4.0x. Pass explicit `1.0` for `.manim` files designed at native resolution (e.g., 1280x720).
- **Custom test macro phase**: When using custom `waitForUpdate` logic instead of `builderAndMacroScreenshotAndCompare`, must call `addTitleOverlay()` after `clearScene()` + adding macro root to scene. Otherwise macro screenshot lacks the title.
- **Macro mismatch vs visual pass**: test output reports `macro_mismatches` for tests where builder OR macro similarity != 1.0 exactly. Both can individually "pass" their threshold but still be flagged as a mismatch.
- **When the run ends**: no frame count. `TestApp` runs the tests on the first frame, waits until `VisualTestBase.pendingVisualTests` reaches 0, processes the captured images, and exits a few frames later. A 60 s wall-clock timeout (`VisualTestApp.wallClockTimeoutSec`, which a suite sets in its constructor or `setUp()`) ends the run with `TIMEOUT`, reporting what was captured; raise it if the visual tests outgrow it.

## The Harness Is Shared by Path

`TestApp` is hx-multianim's suite on `VisualTestApp` (the run loop: tests on the first frame, the image pool, the report, `build/test_result.txt`, exit), which a suite extends with `setUp()` and `addCases(runner)`. hx-multianim-spine (`../hx-multianim-spine`) compiles its own suite against `test/src` by path (`-cp ../hx-multianim/test/src`): `VisualTestApp`, `VisualTestBase`, `ImageProcessingPool`, `HtmlReportGenerator`, `TestResourceLoader`, `BuilderTestBase`. A change to those runs that suite too (`.\test.ps1 run` there). Expected failures (`HtmlReportGenerator.expectedFailures`, `visual_expected_failure:` in the result, an `EXPECTED FAILURE` line from test.ps1) are its #208.

## Tile Maps Against 3D (`test.bat 3d`)

`test/tile3d/` checks the tile map engine's choice of pieces against 3D renders of the same solids, on every grid (square, isometric, pointy and flat hexes). It needs no art: a first pass gives every pixel of every piece its own colour (`idColor`: piece, u, v) and lets the engine draw every case, so each screen pixel says which piece and which of its pixels is there; that pixel takes the colour the 3D (`Model3D.hx`: solids of flat faces, a dark line where a nearer surface meets another) has there most often. A second pass draws every case with those captured pieces and compares each pixel with the 3D. A piece the engine puts where the 3D looks different shows as magenta in the report.

- Raised cells, hills and doors take their terrain from their level (`byLevel`: grass on the ground, heath one up, rock two, on the other grids snow three), each with its own edge (`edge heath:`), so a top drawn at the wrong height shows in its colour. Their 1 px vertex residue is the canopy's: a top of a colour of its own beside another.
- `SquareCheck.hx`: raised cells (every 3x3 patch, two levels), stairs, cuts, bridges, roads, platforms, doors (`draw: side`; in the 3D a dark slab on the face, so a door piece is captured as a door), flat terrains (dirt of the corner format, sand of blob47 with a transition onto it, snow of cross, four meeting at a corner, a path overlay) and `countsAs:` (a dune and mud raised a hair, so a piece shows a line toward what is not its terrain; the cell's own pixels not compared). `GridCheck.hx`: raised cells, hills, doors, platforms and flat terrains (corner format on the isometric grid, hex64 on hexes; overlay, transition; rivers and their mouths on hexes), a dune raised a hair (the same dune on the ground under it, so its raised top leaves no gap at its front; on hexes its pieces a pixel wider than the cell, for the line its rim draws past it) and a grass cell that `countsAs: dune` (its own pixels and the line a pixel around them not compared), fences on corners (isometric: each corner's piece its diamond lifted `FENCE_UP`, so the pieces tile the picture) on the lifted isometric and hex grids, then the same grids with a rise for each face and with other lifts (`moreSetups`). Doors go where the engine draws the side's middle (`placeDoors`): one picture cannot show a run's end; in the 3D an opening on every front face in every level band, clear of the band's edges (one picture a level serves every band and face). `Tile3D.hx` runs both (`hl build/tile3d.hl --square` the square grid alone, `--grid=<id>` one setup of the others, after `haxe test/tile3d/tile3d.hxml`).
- Square also: a transition with `ignore:` (rims), fences (`layer { on: corners }`), objects of several cells (`size:`, `anchor:`, drawn `sorted` and moved up by `offset:`, since a square-grid frame stands from the footprint's top-left), two tilesets made one (`tileset: gen, gen2`). The other grids also run `<grid>-offset`: `tileOffset` and a terrain's own `offset:`, its 3D a flat cut moved as much.
- Square `collide-<category>` (`SquareCheck.collision`): where a walker can stand at each level, per pixel. The engine: its cell's level (or a bridge's deck) and `solidAt` for that level, from the test tileset's `collide:` (water, rises and the canopy's full, bridges none, objects full, the stump a `poly` of its box). The 3D (`walkable3D`): a top at that height it sees (not water, `SquareCheck.WATER`), the ground drawn without what stands among the actors (a walker goes behind it), then their solids (`Model.solids`) block the levels whose feet they reach to `WALKER` px, a deck's top stood on; stairs not compared. The engine's level is `levelAtPoint` (a cut's triangle the level below), the fences' shapes are their autotile's `collide { }` by piece (`fenceShape`: the post and the rails, as the 3D has them, in the square about the corner).
- Lifted grids' `collide-<category>` (`GridCheck.collision`, raised, raised3, hills): per cell and level at the cell's middle, a walker stands on a cell at its level (`levelAt`, `solidAt` clear) where the 3D has a top at that height, and a raised cell with a side stops every level below it (the rises `collide: full`).
- Every grid's `chunks` and `changes` (`MapEdits.hx`): each case drawn in chunks of `CHUNK` (2) cells against one chunk, and each map changed into the next case of its size (`setTerrain`, `setLevel`, `setCell`, `setCornerCell`) and back, each against a fresh build of it. A map moved to another `h2d.Scene` is not synced there unless `lastFrame = -1` first (Heaps skips an object whose `lastFrame` is the scene's frame, and a new scene counts from 0 again): without it every redraw looked unchanged.
- Flat terrains are clear cuts: each cell flat in its terrain's colour (an overlay's over its ground's), no line between them. A terrain's piece is its own colour or clear, a transition's whatever the 3D has; on the other grids, where the engine draws position by position, the clear pixels are peeled off the ID atlas and the terrains read again, so a piece under a clear one is read where it shows. A ground terrain's autotile reads every later terrain's cells as its own, so an earlier one is drawn under a later (dirt under a dune) where the 3D has none: there a terrain's piece learns only from the cases with a cell of its terrain. The capture learns a piece from where the engine puts it, so a consistent relabelling of pieces passes; what fails is one piece put on two patterns that look different.
- Walls are banded (`Model.bandedWall`, `prism(…, level, footOf)`): a 1 px darker line under each level's top and, on the square grid, the 2 px above each foot shaded (where the face meets the ground, and on down a staircase a level a row, whose walls share the face's plane), so a side piece of the wrong drop or height shows. On the lifted grids the feet are shaded on the setups with a rise for each face (`-faces`), whose rises say `foot: yes` (pieces of three frames: top, the bands between, the foot), and not on a cell with a door (a door has no foot frame); a rise toward down is one piece for every face below, its foot on the lowest neighbour's band alone, so there `footShade = false`. Without `foot: yes` the `-faces` hills and openings fail.
- Dithering (`Model3D.Dither`: a 4x4 Bayer pattern on the map's own pixels, every cell and lift a multiple of 4, over 3 px: a half, a quarter, an eighth): a flat terrain fades into what is under it where a cell before it in the tileset is beside, an overlay into its ground, a raised top into the level below's terrain (`fadeTo`). In the 3D a `flatPattern` face (`Face.pattern`, -1 lets the face under it show), the terrains in layers in the tileset's order (`GROUND`), so the faded terrains (square: snow and dirt; hexes: sand and dirt) come right after grass and the terrains of cells after them. A pixel's distance goes along the picture's axes to the cell the ray crosses into (never one across a corner, which an autotile cannot see). Not faded: sand and dirt on the `-offset` setups (moved up, they would show above a heath top drawn after them) and on the isometric grid (dirt of the corner format counts as sand and the ground is drawn position by position, so the shore transition under dirt would show through its holes and learn dirt); there they come after the terrains of cells, as before.
- Each category is held to `test/tile3d/baseline.txt` (cases exact, per cent of pixels the same): worse fails, better says so. After a change that improves a result, or adds cases, run `test.bat 3d update` and commit the baseline with it.
- Report `build/tile3d/index.html` (failing cases: engine with captured art, 3D, differing pixels, and the 3D with a colour a level (`Model.levelPrism`, shown, never compared: a piece is chosen by the drop, not by how high its cell stands); pieces whose placements disagree; the captured atlases: flat grey no piece, grey stripes a piece that never shows, magenta checks a shown piece's pixels that never show), and the exact cases pictured the same way, without the diff (up to `Tile3D.EXACT_SHOWN`, 48, a category, spread over its cases), so a reader sees what was compared; progress in `build/tile3d/log.txt`. CI runs it as the job "Tile maps against 3D" and uploads the report; "Publish tile maps report" puts it on GitHub Pages as the test report is (`tile3d-report/` on a push to main, `dev/tile3d-report/` on one to dev, `pr-<n>/tile3d-report/` on a pull request, with a comment linking it; `res/` and the `.manim` files left out).
- What is left is mostly 1-2 px at a vertex where three cells meet, whose owner depends on neighbours a piece cannot know. A larger residue (a whole column or face) means the engine picked the wrong piece, or a piece the tileset cannot name is missing.
- A check that passes should be shown to fail: plant the fault (drop the feature from the tileset, change the model's rule) and see the category drop. Flat clear cuts cannot see how a neighbour reads a cell (every piece of a terrain is all its colour), hence the raised dune and mud.
- A new feature gets a category: cases (`Case`: levels, terrain, layers), the 3D of what it is (`model`), its pieces in `PIECES` and the tileset, then `test.bat 3d update`.
- `test.bat 3d export` (`Export.hx`, `hl build/tile3d.hl --export=<playground>`, no check) takes the last run's captured atlases into the playground beside this repository: `res/tile3d/<grid>.png`, each grid's tileset (`public/assets/demos/gamelike/tile3d/<grid>.manim`), every case as rows with its category's legends (`cases.json`) and `source.txt`. A square case is its slot and a ring of the cases beside it, cut from the check's map: in the ring an object that reaches past the cut is left out and a ramp, cut or bridge is its row's plain level (`fitted`, `plainRing`), so every case builds on its own. Its "Tiles from 3D" demo compiles `SquareCheck`/`GridCheck`/`Model3D`/`MapEdits` from `test/tile3d` (`-cp`) to draw each case's 3D in the browser: in those classes, what writes files (the run, the report) stays inside `#if sys`, and the cases, setups, frames and `model` stay free of `sys`. After a change that moves the atlas layout or the cases, export again.

## Allocation Watchdog (`-D MULTIANIM_ALLOC_TRACK`)

Hot-path classes carry static `creationCount` counters (incremented in their constructors) that tests assert against. The flag is in `test-common.hxml` so all test builds have it. Production builds skip the increments entirely — the field declaration and the `count++` line both vanish.

**Counters today:**

| Class | File | Hot path |
|-------|------|----------|
| `bh.base.FPoint` | `src/bh/base/FPoint.hx` | every particle/path/hex/layout |
| `bh.base.Hex` | `src/bh/base/Hex.hx` | hex grid neighbors / arithmetic / `FractionalHex.round()` |
| `bh.base.FractionalHex` | `src/bh/base/Hex.hx` | `HexLayout.pixelToHex()` (every hex hit-test) |
| `bh.base.TweenPropertyEntry` | `src/bh/base/TweenManager.hx` | per Tween construction (1-7 entries) |
| `bh.paths.AnimatedPathState` | `src/bh/paths/AnimatedPath.hx` | should be 0 per update — pinned by test |
| `bh.ui.UICardHandTypes.CardLayoutPosition` | `src/bh/ui/UICardHandTypes.hx` | hover hit-test on hand |
| `bh.ui.UICardHandLayout.scratchArrayAllocationCount` | `src/bh/ui/UICardHandLayout.hx` | path-layout sample buffers |
| `bh.ui.UIMultiAnimGridTypes.CellCoord` | `src/bh/ui/UIMultiAnimGridTypes.hx` | grid hit-test per mouse-move / drag-tick |
| `bh.base.RoughEdge.RoughEdgeSpec` | `src/bh/base/RoughEdge.hx` | a codegen redraw of a shape with an `edge:` (takes `RoughEdgeSpec.shared`) |
| `bh.base.RoughEdge.bufferGrowths` / `searchSteps` | `src/bh/base/RoughEdge.hx` | writes past the flat buffers' end; steps of the walk along an outline |
| `bh.ui.ControllerEventHandler.controllerListCount` | `src/bh/ui/ControllerEventHandler.hx` | every input event: lists of controllers made (0 per event but one raised during another) |

**Convention for adding a new counter:**

```haxe
class Foo {
    // Allocation watchdog for tests. Gated behind MULTIANIM_ALLOC_TRACK so the
    // per-construction increment vanishes from production builds; <one sentence
    // describing the hot path that justifies tracking>.
    #if MULTIANIM_ALLOC_TRACK
    public static var creationCount:Int = 0;
    #end

    public inline function new(...) {
        ...
        #if MULTIANIM_ALLOC_TRACK
        creationCount++;
        #end
    }
}
```

**Test pattern:**

```haxe
@Test
public function testFooDoesNotAllocateInHotPath():Void {
    var subject = setUp();
    subject.hotPath();              // warm-up — soaks up first-time allocs
    final baseline = Foo.creationCount;
    for (i in 0...N) subject.hotPath();
    Assert.equals(0, Foo.creationCount - baseline,
        "<one-line reason>. Got " + (Foo.creationCount - baseline) + " across N calls.");
}
```

- Always **warm up** before snapshotting the baseline. First-time allocations (lazy init, scratch grows, batch internals) are unavoidable.
- Test the *delta*, not the absolute count. Tests are not guaranteed to run in isolation.
- For hot paths that *currently* allocate but should be pooled later, assert the **current** value (e.g. `Assert.equals(70, ...)`) and add a comment: "Drops to 0 once X is pooled — flip the assertion at that point." A failing aspirational test is just noise.
- For `@:structInit` classes, you must add an explicit constructor (the synthetic one cannot run extra code). Match the field declaration order and re-declare default values.
- Keep the gated counter type **public** — tests need to read it. The fields it counts can stay implementation-private.
- The smoke test `AllocationSmokeTest` runs a representative scene for ~60 ticks and asserts a total budget across counters. New per-frame allocations will trip it even without a dedicated test.

## Build-Order Sweep

`test/build-order/sweep.sh [haxe args]` compiles, for every module under `src/`, a program that imports only that module, beside a `res` folder (`test/build-order/res`): each module is once the first the compiler types, as in some game. Compile only, one per CPU at a time (`BUILD_ORDER_JOBS`), about 2 minutes. CI runs it plain and with `-D MULTIANIM_DEV` (job "Build order"); locally from Git Bash. A module that cannot be first goes in its `skip` list with the reason (`AtlasMacroInit`: macro only; `FPointAbstract`: does not compile on its own, nothing imports it).

## Compile-Server Check

`test/compile-server/twice.sh [haxe args]` compiles one program that imports every module under `src/` three times on one compilation server (`haxe --wait`, bound to 127.0.0.1; `COMPILE_SERVER_PORT`, default 6719), on HashLink, and fails when any compile does. A game's build kept on a server failed its second compile where a cold one passed. CI runs it plain and with `-D MULTIANIM_DEV` (job "Compile server"); locally from Git Bash, under a minute. It starts the compiler itself, found beside the std folder lix names, since lix's own `--wait` listens on every interface. The modules it leaves out are the build-order sweep's two.

## Debug Tracing

Debug traces are included with `-D MULTIANIM_DEV` (same flag that enables hot reload and DevBridge).

## Strict Mode

Fail-fast on `.manim`/`.anim` errors — prints structured error to stderr and `Sys.exit(1)`. For CI/AI workflows:
```hxml
-D MULTIANIM_STRICT
```

## Builder Errors

Runtime errors in `MultiAnimBuilder` (and related builder code) throw `BuilderError`. Three call shapes depending on what node context is available:

```haxe
// Inside MultiAnimBuilder methods — currentNode auto-attached
throw builderError('reference $ref does not exist', "missing_ref");
throw builderError('invalid tile format');  // code optional

// Inside MultiAnimBuilder methods, explicit-node sites (e.g. macro-codegen
// helpers walking a passed-in subtree). Was: 'msg' + MacroUtils.nodePos(node)
throw builderErrorAt(node, 'invalid param types $a, $b');

// Inside helper classes that don't have a Node (BuilderResult, SlotHandle,
// BuilderResolvedSettings) — use the static factory
throw BuilderError.of('Slot "$name" not found in BuilderResult');
```

- `MultiAnimBuilder.hx` is almost fully migrated — the bulk of string throws were converted to `BuilderError`. A few plain string throws still remain in live code paths (e.g. the `dynamicValueToIndex(..., s -> throw s)` rethrows in `updateIndexedParamsFromDynamicMap`); convert these opportunistically when editing nearby.
- `code:String` is for programmatic filtering at catch sites (e.g. `resolveAsString` RVParenthesis catches `"not_a_number"` to fall back to string concat). Leave null when no catcher filters. Established codes: `"not_a_number"`, `"missing_ref"`.
- Catch sites that surface builder errors structurally (file/line/col) all branch on `BuilderError` and call `err.parsedPos()`: `ScreenManager.rebuildAll()`, `ScreenManager.makeHotReloadFailError()` (powers DevBridge `hot_reload` + SSE notifications), `ScreenManager.strictFail()` (under `MULTIANIM_STRICT`), and `DevBridge.handleEvalManim()` (powers MCP `eval_manim`). Any new builder-error catch site that emits structured diagnostics should follow the same pattern. `parsedPos()` returns null in non-DEV builds (Node has no parserPos field), so callers must handle null.
- Consumer catches (`catch (e)`, `catch (e:Dynamic)`, `catch (e:haxe.Exception)`) all continue to match. `'$e'` formatting preserved via `toString()` override.
- Sibling builder files (`ProgrammableBuilder.hx`, `MultiAnimLayouts.hx`, `MultiAnimPaths.hx`) still use plain string throws — convert opportunistically when editing.

## Haxe Language Pitfalls

- **`@:access` does NOT bypass `(default, null)` property setters.** It only bypasses visibility (private/public), not property access restrictions. To write `(default, null)` properties from outside the class, cast to `Dynamic`: `var dg:Dynamic = group; dg.speed = value;`
- **No named argument syntax.** Haxe does NOT support `fn(name: value)`. Must pass positional args: `fn(arg1, null, null, true)` to reach later optional params.
- **String interpolation uses SINGLE quotes, not double.** `'hello $name'` interpolates; `"hello $name"` is literal. In test code, use `"..."` (double quotes) for manim source strings to avoid Haxe interpolation of `$`.
- **Map has no `.count()` method.** Use a separate counter variable to track size.
- **`Null<Bool> == false` is false when the value is null.** Optional Bool fields (`var ?flag:Bool`) default to null, so a check like `if (x.visited == false) error(...)` can never fire for never-written entries — this made AnimParser's reachability validation dead code for years. Flag-style checks on nullable Bools must use `!= true` (or `== true`).
- **A `Dynamic` field read does not run a property getter on HashLink.** `(chunk : Dynamic).ground.numChildren` is null, since `numChildren` is `(get, never)`; `.dirty` (a plain var) reads fine. In tests, reach a module-private class through inference instead of `Array<Dynamic>`: `@:privateAccess map.chunks[i].ground.numChildren` is typed and works.
- **`final x = a ?? b` with no type can be inferred `T`, not `Null<T>`, depending on the order Haxe types modules** (4.3.6 and 4.3.7): with `b` nullable, a `@:nullSafety` class then fails "Cannot assign nullable value here" in some game's build and in none of this repo's (f5ada56: a game naming `AnimParser` first, with a `res` folder). Write the type: `final x:Null<T> = a ?? b`. CI's build-order job catches it (`test/build-order/sweep.sh`, below).
- **A local function that calls itself, in a `@:nullSafety` class, fails the second compile on a compilation server** (HashLink, 4.3.6): "Cannot use nullable value of … as an item in Array<…>", where the first compile and every cold one pass. Write it as a method (`static` when it uses nothing of the instance). An `@:nullSafety(Off) { for … }` block is not honoured there either: put the loop in a method with `@:nullSafety(Off)` on it. `test/compile-server/twice.sh` catches both (above).
- **A local assigned inside `try` can read as before the `try` in its `catch` on HashLink.** `var tex = null; try { …; tex = t; draw(); } catch (e) { if (tex != null) cleanUp(); }` saw `tex` null after `draw()` threw (DevBridge's screenshot left its render target pushed this way). Do not mark progress with a local set in the `try`: make the object before it and ask the state itself in the catch (`engine.getCurrentTarget() == tex`), or keep the marker in a field.
- **A `@:generic` static called at macro time can be missing.** The macro interpreter does not find the copy made after it loaded the class ("Field index for axis_Null_Int not found on prototype"), depending on the order modules load. Where only HashLink's boxing asks for it, write `#if !macro @:generic #end` (`RepeatPlan.axis`).
- **A typedef a `Node` field names brings its module into the LSP server.** Put it in `MultiAnimParser.hx` beside `Node`, or `vscode/server/server.js` grows by that module.
- **`Std.int` of a float at macro time keeps 31 bits.** On the macro interpreter `Std.int(-2130737152.0)` (`0x80FF8800`) is `0x00FF8800` and `Std.int(2147452928.0)` (`0x7FFF8800`) is `0xFFFF8800`: any value outside -2^30..2^30, so a colour with an alpha of 0x40..0xBF. Int arithmetic is 32 bits there; only the float conversion is not. Keep a colour an `Int`, or convert as `ProgrammableCodeGen.colorOfStatic` does (two 16-bit halves).
- **A `Null<Int>` stored into an `Int` field reads as 0 on HashLink** (JS keeps null). `lastIndex = hit == null ? null : idx` into an `Int` field silently becomes index 0 — the scrollable list armed a double-click on item 0 this way. Store a sentinel (`?? -1`) or type the field `Null<Int>`.

## Environment Notes

- **NEVER create a `nul` file** in the project. On Windows, redirecting output to `nul` via Bash tool can create a literal file named "nul" instead of discarding output.
- **Lix library cache**: `C:\Users\goraz\AppData\Roaming\haxe\haxe_libraries\`. `HAXE_LIBCACHE` env var in `.hxml` files resolves here.
- **Playwright MCP files**: Store all Playwright screenshots/artifacts in `.playwright-mcp/` (gitignored). Clean up after done with browser testing. Always inject a red "CONTROLLED BY PLAYWRIGHT" banner at the top of browser pages.

## Parser Notes

- `MultiAnimParser.parseFile` is the main entry point. Throws `InvalidSyntax` (extends `bh.base.ParseError`) for semantic errors, `MultiAnimUnexpected` for syntax errors.
- `syntaxError()` traces before throwing — traces appear in test output when parser error tests run.
- `invalidType` as parameter type causes uncatchable HashLink crash — avoid testing this.
