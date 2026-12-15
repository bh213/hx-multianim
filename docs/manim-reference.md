# .manim Language Reference

Quick-lookup reference of all elements, properties, and operations in the `.manim` language.

---

## File Structure

| Construct | Description |
|-----------|-------------|
| `version: 1.0` | Required file header declaring the format version. `1` is read as `1.0`; a newer `1.x` than the library reads is an error naming the format the file needs ("the file needs format 1.3, this library reads up to 1.0"), and so is another major (`0.5`, `2.0`). `MacroManimParser.FORMAT_MAJOR`/`FORMAT_MINOR` |
| `import "file" as "name"` | Import external .manim file for cross-file references (a parse with no loader keeps the names in `MultiAnimResult.importPaths`). At the top level only, each alias once; every `external(name)` must name one (parse errors) |
| `#name export kind …` | Marks a root block of any kind but `curves`/`paths`/`layouts` (which take no name) as exported: `#knight export programmable(…)`. A list for tools (`MultiAnimResult.exports`, `MultiAnimResultTools.exportedNames`); an `import` still reaches every block. See [Exports and Doc Comments](#exports-and-doc-comments-multianimresulttools) |
| `/// text` | Doc comment, kept on the root block, parameter, enum choice, bank's sound or music track it documents (`MultiAnimResultTools.docOf`, `soundDocOf`); any other `///` is a plain comment. See [Exports and Doc Comments](#exports-and-doc-comments-multianimresulttools) |
| `#name programmable(params) { ... }` | Define a parameterized component (the main building block) |
| `#name data { ... }` | Define static typed data block with records and fields |
| `curves { ... }` | Define named interpolation curves (one block per file, no `#name`: a name on it is a parse error) |
| `paths { ... }` | Define named movement paths (one block per file, no `#name`: a name on it is a parse error) |
| `#name animatedPath { ... }` | Define animated path with curves, events, and timing |
| `layouts { ... }` | Define named coordinate layouts for positioning (one block per file, no `#name`: a name on it is a parse error) |
| `#name atlas2("file") { ... }` | Define inline sprite atlas from image file: `name: x, y, w, h[, offset: x, y][, orig: w, h][, split: l, r, t, b][, index: n][, origin: frame\|trimmed]` an entry |
| `#name palette { ... }` | Define color palette |
| `#name autotile { ... }` | Autotile terrain set (`corner` / `blob47` / `cross` / `hex64` / `connect16`) |
| `#name tileset { ... }` | What tile maps are drawn with: terrains, rises between levels, named cells, metadata |
| `#name tilemap { ... }` | A tile map: legend, terrain and level rows, layers of cells, decor, marks |
| `@final name = expr` | Declare immutable named constant. One that uses parameters (`@final w = $x * 2`) is live: `setParameter("x", …)` updates what uses `$w`, in both backends |

Every root element has a `#name` but `curves`, `paths` and `layouts`, which take none (their entries carry the names): a bare `bitmap(…)` at the top level is a parse error, at the element — it goes inside a programmable.

---

## Visual Elements

| Element | Description |
|---------|-------------|
| `bitmap(source, hAlign, vAlign)` | Display image tile with optional alignment |
| `tilemap(name)` / `tilemap(external(file), name)` | Place a tile map (`#name tilemap`) |
| `tilemap(fill([external(file),] tileset, terrain: $t, cols: $c, rows: $r))` | Place a tile map made there: `cols` by `rows` cells of one terrain in a ring of `none`, made again when a parameter it uses changes — see Tilesets and Tile Maps |
| `text(font, text, color, align, maxWidth, options)` | Simple text with font, color, and formatting options |
| `richText(font, text, color, align, maxWidth, options)` | Rich text with `[markup]`, styles, images — always `h2d.HtmlText` |
| `ninepatch(sheet, tile, w, h [, stretch\|tile] [, index: n] [, fps: n])` | 9-patch scalable image for resizable panels: repeated by default, `stretch` for art drawn to stretch, `settings { ninepatch => stretch }` as a programmable's default; sheet and tile are string expressions (`"button_" + $style`); `index:` a frame of an indexed name, `fps:` the frames played in a loop (`AnimatedScaleGrid`) |
| `#name cursor { name: tileSource, hot: x, y … }` | Bitmap cursors from atlas cells, registered by name when the file, or a file that imports it, loads (root only) — see Cursors |
| `pixels(...)` | Pixel-level drawing primitives |
| `graphics(...)` | Vector graphics shapes |
| `stateanim("file", state, selector)` | State machine animation from .anim file. The file is a string as any other: written out, or built from parameters and loop variables (`stateanim('units/${$kind}.anim', "idle")`, `"units/" + $kind + ".anim"`), worked out when it is built; a parameter it is built from cannot be changed afterwards (`untracked_param`, reason `stateanim file`), and `ManimNeeds.anims` lists every file it can be |
| `stateanim("file", state, …, frame: $k)` | Held at frame `k` of the animation playing, not on its own clock (`AnimationSM.seekFrame`; the machine `externallyDriven`): 0 is the first frame and only frames count, not the playlist's events and `filter` lines; before the first or past the last, the first or the last. An integer expression over parameters, loop variables and `@final`s, tracked like any parameter: `setParameter("k", 2)` moves it, and a new animation (the initial state) or a state a selector changes is held at the frame the value says, in any order within a batch. No event fires as it moves; the per-frame filters up to the frame apply; a layered file shows every layer on that frame. Written once, among the selectors in any order (`frame:` with a colon, so a state named `frame` is still `frame => …`) |
| `stateanim("file", state, …, progress: $t)` | Held `t` of the way through the animation playing (`AnimationSM.seekProgress`): 0 its first frame, 1 and past it the last (a cycle that comes round is `$t % 1`), before 0 the first; in between, the frame showing that far into the animation when it plays, its frames weighed by their durations. A number, tracked as `frame:` is; `frame:` and `progress:` are one or the other. The walk of a move spread over its glide: `progress: $glide` |
| `stateanim("file", state, …, hide => [a, b])` | Layers of a layered .anim (its `layers:`) not drawn, as `sm.layer(name).visible = false` does: an overlay pack's weapon drawn on a figure without its own (`hide => [weapon_front, weapon_back]`). The names as the `layers:` line writes them (identifiers or quoted), each once, none from parameters. A list, `[`: `hide => value` with no list selects a state named `hide`. Hidden for good: a state changed or an animation played does not show them. A name the .anim has not is a `BuilderError` (code `hide_layer`) when it is built: `stateanim("hero.anim") on line 7: hide => [cape]: the .anim has no layer "cape" (its layers: shadow, body, weapon_front)` (codegen: `… on line 7 of path/file.manim: …`) |
| `stateanim construct(initial, states)` | Inline state machine animation definition. A state's `center` puts each untrimmed frame's middle at the origin; without it, the frame's top-left; a trimmed frame keeps its place in its untrimmed frame. The tile name is a string as any other: built from parameters in single quotes, `'body_${dir}_human'`, or with `+` (`"body_" + $dir`), an enum parameter by its value's name (in codegen too, and in the initial state); written bare, `body_${dir}_human` is a parse error saying so. The sheet is written out |
| `stateanim construct(initial, externallyDriven, states)` | Inline state animation driven externally (not by internal timer) |
| `particles { ... }` | Particle effect system |

---

## Structural Elements

| Element | Description |
|---------|-------------|
| `flow(params)` | Layout container (horizontal, vertical, stack) with padding, spacing, overflow |
| `layers()` | Z-ordering container for explicit depth stacking |
| `mask(w, h)` | Clipping rectangle that hides overflow; inside a filtered object too, in a captured scene (`captureBitmap`), at any page zoom or scale, its edges on the pixels its content's edges fall on (`FilterRenderZone`, a build macro on Heaps' `RenderContext.setRZ`, which put the zone through the screen's viewport inside a filter, sized it by the window in a capture, and cut its edges short at a fractional scale; `-D multianim_heaps_render_zone` keeps Heaps' own) |
| `tilegroup` | Optimized tile grouping (GPU batching for bitmaps, ninepatch, pixels, point). Children are baked once at build time, so conditionals on programmable parameters are **rejected up front** — both at runtime (`BuilderError code="tilegroup_conditional"`) and at `@:manim` macro compile time (same message, raised at the `@:manim` field position). The root form `#name programmable tileGroup(...)` runs the same validation as the nested `tilegroup {}` element, and is one TileGroup in codegen too (baked by the builder with the instance's parameters; a `setParameter` changes the root's own properties, not the baked content, as in the builder). Use conditionals outside the tileGroup, or key them on a `repeatable` loop variable inside it |
| `spacer(w, h)` | Empty spacing element inside flow containers |
| `point` | Positioning anchor/marker point |
| `apply(...)` | Apply properties to parent element |

---

## Dynamic Content

| Element | Description |
|---------|-------------|
| `placeholder(type, source)` | Dynamic content slot resolved at build time |
| `staticRef(name, params)` | Static embed of another programmable, named bare. `$x` places the one that `x` names: a string/enum parameter (`staticRef($which)`), a loop variable or an `@final`, resolved at build time in both builder and codegen. A `$x` that is none of these here is a parse error, pointing at `staticRef(x)`: it used to place the programmable `x`, and placed what a parameter says as soon as the file (or one importing it) got a parameter `x`. Built once, as a whole (no `setParameter()` of its own); inside an incremental build or a codegen instance, one whose target or arguments use the enclosing parameters is built again when one of them changes (codegen: only when the target or an argument's value changed); loop variables and `@final`s are fixed, so one using only those is never rebuilt. `staticRef(...) { children }` adds the children inside it (into the target's root when that has a root `pos:`); with children it is not rebuilt — changing such a parameter throws `untracked_param` |
| `staticRef(external("importName"), name, params)` | Static embed from imported .manim file. `importName` must be an alias the file imports (`import "file.manim" as "importName"`, at the top level, each alias once): parse error otherwise |
| `staticRef(name, params, hide => [a, b])` / `dynamicRef(name, params, hide => [a, b])` | A figure without some of its layers: every stateanim the placed programmable draws (its own and those of refs inside it) has those layers of its .anim hidden, as `hide => […]` on a stateanim does, so a library figure needs no parameter for it. Applied when built, when a `staticRef` is built again, when a `dynamicRef($name)` swaps its template, and after each rebuild of a `dynamicRef`'s own (a state machine an arm builds on its first show is hidden too). Not an argument: the target needs no parameter `hide`, and `hide => $list` or any value that is not a list is the target's argument `hide`, as before. A name no stateanim it draws has (when built) is a `BuilderError` at the ref (code `hide_layer`): `staticRef(knight) on line 9: hide => [cape]: no stateanim it draws has a layer "cape" (their layers: shadow, body, weapon_front)` |
| `dynamicRef(name, params)` | Dynamic embed with runtime `setParameter()` support |
| `#name dynamicRef(target, params)` | Named dynamic embed — `BuilderResult.getDynamicRef("name")` returns this specific site |
| `#name[$i] dynamicRef(target, params)` | Indexed dynamic embed inside a `repeatable` — keys each iteration under `"name idx"` (e.g. `"name 0"`, `"name 1"`); the index can be an expression of loop variables (`#card[$row * 3 + $c]`, see Named Elements), and `#name[$x, $y]` keys `"name x y"` (codegen too) |
| `dynamicRef(external("importName"), name, params)` | Dynamic embed from imported .manim file |
| `#name ext point(file, input: value, …)` | An element an installed library draws (an integration point): inputs bound to `$params` set in place, settled outputs read as `$name.out("…")` / `$name.point("…")` — see Integration Points |
| `dynamicRef($paramName, params)` | Dynamic embed where `$paramName` is a parameter naming the target programmable. Full rebuild on template change. Only a `string` or enum parameter names one: `dynamicRef($x)` / `staticRef($x)` with `x` a parameter of another type (`bool`, a number, `color`, `tile`, …) is a parse error. A programmable named like such a parameter (`panel:bool` beside `#panel`) is placed by its bare name, `dynamicRef(panel, …)`. A `$x` that is no parameter, loop variable or `@final` here is a parse error (as for `staticRef`). An `@final` places what its value names; one that uses a parameter swaps the template when that parameter changes, as `dynamicRef($param)` does. A target that is not there is reported at the site: `dynamicRef($template): $template is "nope", and there is no programmable "nope"` (`BuilderError`, code `missing_ref`) |

**Arguments** — a ref gives every parameter of its target that has no default (a `tile` apart, which has none and may be left out) and none the target has not: `staticRef(card)` to `#card programmable(n:int)` is a `BuilderError` at the ref, `card's parameter "n" has no default and is not given`, and `n => 1, x => 2` is `card has no parameter "x" (its parameters: n)` (code `ref_argument`, builder and codegen alike). Each argument is worked out by the target parameter's type, at the build and on every forwarded change: a string or an enum (by its value's name) as text, a number, a color (`c => #FFF4D6`, or a palette's as every other colour: `c => palette(look, 5)`, `c => palette(external(pal), look, 5)`), a bool (`on => ?($n > 2) true : false`), flags, an array (`items => $items`) and a tile (`icon => $icon`, the tile the parameter holds) as what they are. Codegen reads the type at compile time for a target of the file named literally, and asks the target's file at runtime for an imported one or one a parameter names.

**Builder API:**
- `result.getDynamicRef("name")` — returns the `BuilderResult` for the named site; throws if the name is unknown or multiple unnamed sites collide on the key. A `@:manim` instance's `getDynamicRef` throws for an unknown name too (it returned null)
- `result.hasDynamicRef("name")` — existence check that never throws; returns true when at least one site is registered under the key. Reports presence only — does not detect colliding unnamed sites (a subsequent `getDynamicRef` may still throw). Also generated on `@:manim` codegen instances (`instance.hasDynamicRef(name)`) — consults the same sources as the codegen `getDynamicRef` dispatcher, including dynamicRefs declared inside `@switch` arms
- `result.getDynamicRefByIndex("name", index)` — convenience for indexed `#name[$i] dynamicRef(...)`; resolves the `"name idx"` key the builder stores per `repeatable` iteration. Also generated on codegen instances (`instance.getDynamicRefByIndex(name, index)`); works for both static-count (unrolled at macro time) and param-dependent repeats
- `result.getInteractives()` — every interactive drawn now under the result's root (an `@()`/`@else`/`@switch` arm not shown is left out, a fading-out arm until its fade ends; the same in codegen), those declared in a programmable placed by `staticRef` or `dynamicRef` included (a `dynamicRef`'s are read from its own result, so they follow its rebuilds and template swaps); what `screen.addInteractives(result)` registers. An interactive inside a placed programmable that carries `autoStatus`/`bind` drives the parameter it names on the `dynamicRef` result that placed it (a button placed by `dynamicRef` has its own `status`), else on the enclosing result (a `staticRef` target follows the enclosing programmable's parameters, so the parameter must be the enclosing one's). A rebuild inside a `dynamicRef` child or a parameterized slot resyncs the screen's registrations

**Disambiguating sibling dynamicRef sites** — `dynamicRefs` is a map keyed by the site's name. Unnamed sites fall back to the referenced programmable name, so two unnamed `dynamicRef(X)` siblings (e.g. `@(cond) dynamicRef(X)` + `@else dynamicRef(X)`, or N iterations of `repeatable { dynamicRef(X) }`) collide on key `"X"`. In that case `getDynamicRef("X")` throws with a hint to add `#name` — the last-writer-wins result is arbitrary with respect to which sibling is attached to the scene graph. Prefix each site with a distinct `#name`, or use `#name[$i]` inside a `repeatable` to key by iteration. Two explicit `#name` sites sharing the same name throw at build time — unless they sit in mutually exclusive arms of one `@()`/`@else`/`@default` chain (`@(mode=>a) #panel dynamicRef(A)` + `@else #panel dynamicRef(B)`, themselves or through an ancestor): only one of them is ever shown, and `getDynamicRef("panel")` answers with the shown arm's result. The same holds for `#name slot` (`getSlot` returns the shown arm's handle) and indexed names. Two separate sibling `@()` are exclusive too when they test one parameter for values that cannot both hold (`@(state=>waiting)` and `@(state=>flying)`, or `[waiting, flying]` and `landed`; enum, string, int, bool and colour equality), so a design written state by state may name the same element in each; any other two `@()` are not (another parameter, a range, a comparison, `!=`, a flag, `@any`), since both may hold. A test on a loop variable makes no arms exclusive (`@($row=>0)` / `@($row=>1)`, or `@($row=>0)` / `@else`, inside `repeatable($row, …)`): each iteration may show another arm, so a name in both is shown more than once. `@:manim` codegen instances enforce the same contract: `getDynamicRef` on a collided unnamed key throws at lookup, and a duplicate explicit `#name` outside exclusive arms is a compile-time error. The explicit `#name` is also the stable key for the dynamic-name form — `#panel dynamicRef($tpl)` stays addressable as `"panel"` across template swaps in both builder and codegen, and may be shared by exclusive arms like a literal target (`@(mode=>a) #panel dynamicRef($tpl)` + `@else #panel dynamicRef($tpl)`; the shown arm answers, after a swap too).

**Under a conditional** — `@(state=>scores) #scores dynamicRef(panel)` is built on the first show, with the site's arguments. Hidden and shown again by its parent's parameter, it is detached and reattached: `getDynamicRef("scores")` is the same result, a value given it through `setParameter` while shown is still there, and its forwarded site arguments keep following the parent. A site whose own position or properties reference a parent parameter is rebuilt when that parameter changes, like any tracked expression. A show does not rebuild what did not change while the arm was hidden: slot content, values set on a `dynamicRef` and a `stateanim`'s frame are still there. An arm that starts hidden is built incrementally on its first show, its elements then tracked one by one as in an arm shown at build time. A `@:manim` instance builds a hidden arm on its first show too (a frame, font or ref only it names is not looked up at `create()`; a build that throws is tried again on the next show), unless the arm holds a named element, a slot, a `dynamicRef`, a repeat, a `@switch`, an `apply`, particles, a tile group, rich text styles or a hex layout of its own, which are built at create. A `dynamicRef` inside a constant-count `repeatable` tracks its conditionals as one outside does, so `getDynamicRefByIndex("line", i).setParameter(…)` shows and hides them.

**Circular references** — a `staticRef`/`dynamicRef` chain that re-enters a programmable already being resolved (`A → A`, `A → B → A`, …) is rejected with `BuilderError code="circular_reference"` instead of recursing to a native stack overflow, in the builder and in codegen alike. The message names the offending programmable. The guard is by name, not by depth, so bounded self-recursion (`#tree programmable(d:int=3) { @(d > 0) staticRef(tree, d => $d - 1) }`) is rejected too. The guard is maintained across nested builds even if an inner `startBuild` throws, so callers that catch a build error and retry are not falsely rejected.
| `#name slot` | Swappable content container |
| `#name[$i] slot` | Indexed slot inside repeatable (the index can be an expression of loop variables: `#cell[$row * 3 + $c] slot`) |
| `#name slot(params)` | Parameterized slot with visual states and conditionals |
| `slotContent` | Content insertion point inside parameterized slot body |
| `interactive(w, h, id, debug, metadata)` | Hit-test region with optional typed key-value metadata, event filtering, and bind |
| `settings { key=>val }` | Emit typed settings to builder |

---

## Repetition

| Element | Description |
|---------|-------------|
| `repeatable($var, iterator)` | Repeat child elements over an iterator |
| `repeatable2d($x, $y, iterX, iterY)` | 2D grid repetition with two iterators. Axis kinds: `step`/`range` on both backends; `layout(...)` axes work in the builder and in codegen (codegen unrolls the layout points at macro time and composes the other axis inside each — a param-dependent linear axis combined with a layout axis is a codegen macro error); `array(...)` axes work on both backends (one column or row per item, its value in each cell; built again when the array is set); `tiles(...)`/`stateanim(...)` axes are rejected on both backends |

**Loop variable naming** — loop vars and iterator-output vars (`$v` in `array($v, …)`, `$b`/`$t` in `tiles(...)`, `$b` in `stateanim(...)`) must not share a name with a programmable parameter, an outer loop var, or any `@final` constant in scope. `repeatable2d`'s two loop vars must be distinct, and `tiles($b, $t, …)`'s two outputs must be distinct. Violations are parse errors.

### Iterator Types

| Iterator | Description |
|----------|-------------|
| `step(count, dx: N, dy: N)` | Fixed step offset, repeated `count` times |
| `layout("entryName")` | Position from named relative layout (entryName is the `#name` used in the `layouts {}` block) |
| `array($valueVar, $arrayName)` | Iterate over an array parameter; the items are built again when the array is set (`setParameter("items", [...])`), on both backends |
| `range(start, end [, step])` | Numeric range (exclusive end), optional step. A negative step counts down; a literal step of `0` is a parse error (a step expression or `$param` that evaluates to 0 fails the build) |
| `range(from: X, to: Y [, step: S])` | Named range (inclusive end: `to: 5` includes 5, counting down too: `range(from: 5, to: 1, step: -1)` is 5,4,3,2,1) |
| `range(from: X, until: Y [, step: S])` | Named range (exclusive end: `until: 5` excludes 5) |
| `stateanim($bitmapVar, "file.anim", "animName", key=>value)` | Iterate animation frames; exposes `$bitmapVar` (the repeatable's own `$var` is the index) |
| `tiles($bitmapVar, $tilenameVar, "sheetName")` | Iterate all tiles from sheet; exposes `$bitmapVar` and `$tilenameVar` (the repeatable's `$var` is the index) |
| `tiles($bitmapVar, "sheetName", "exactTile")` | Iterate frames of a specific tile; exposes `$bitmapVar` (the repeatable's `$var` is the index) |
| `tiles($bitmapVar, "sheetName")` | Iterate all tiles (without tilename var); exposes `$bitmapVar` (the repeatable's `$var` is the index) |

---

## Tile Sources (for bitmap)

| Source | Description |
|--------|-------------|
| `file("image.png")` | Load from image file |
| `sheet("sheetName", "tileName")` | Tile from sprite sheet atlas |
| `sheet("sheetName", "tileName", index)` | Specific frame index from sheet |
| `generated(color(w, h, #color))` | Solid color rectangle |
| `generated(cross(w, h, color, thickness))` | Cross/X marker |
| `generated(colorwithtext(w, h, color, text, textColor, font))` | Colored rect with text label |
| `generated(autotile(name, index))` | Resolved tile of an autotile definition |
| `generated(autotileRegionSheet(name, scale, font, color))` | `file:` autotile region with source indices overlaid (debug) |
| `generated(shader(name, w, h, args…))` | A ground drawn by a shader (`water`, `sky`, `stars`, `fog`, or any): a `w`×`h` tile, the bitmap given the shader as its filter (see Shaders) |
| `$variable` | Tile from parameter or iterator variable |
| `center(source)` | Set tile pivot to center (0.5, 0.5) — shorthand for `pivot(0.5, 0.5, source)`. Nested pivot/center rejected at parse time |
| `pivot(x, y, source)` | Set tile pivot point (0–1 ratio, validated at parse time). Overrides bitmap's hAlign/vAlign. Nested pivot/center rejected at parse time |

**An atlas page drawn smoothed (`smooth: yes`).** A line `smooth: yes` in a page's header makes every picture of the page draw sampled Linear (smooth art drawn scaled down or spun: soft particles), whatever draws it (bitmap, ninepatch, stateanim, particles, tile map), unless its element says `smooth: no`; `smooth: no` or no line draws as the scene's default (Nearest). TexturePacker's own `filter:` line is not read: pixel-art atlases exported `filter: Linear,Linear` stay crisp. Heaps sets a texture's filter on every draw from the drawable alone, so `SmoothTextureFilter`, a build macro on `RenderContext.beforeDraw` from `AtlasMacroInit.init()`, puts the page's choice between the drawable's and the scene's (`-D multianim_heaps_smooth` keeps Heaps' own). One image file is one texture: two atlases of one image share its setting (the one read last decides), and a page read again (a hot reload) draws as its header says now.

**A trimmed atlas picture in its frame (`origin: frame`).** An atlas entry trimmed when packed (`size` smaller than `orig`, `offset` where it sat: x from the left, y from the bottom) is drawn by `bitmap(sheet(…))` as trimmed, its visible pixels at 0, 0, unless the atlas says `origin: frame`: in a page's header (every entry of the page) or on an entry (`origin: trimmed` on an entry takes a page's back). Then the picture is drawn where it sat in its untrimmed frame: 0, 0 is the frame's top left, so a 16×16 picture of a 24×24 frame at `offset: 4, 3` is drawn at 4, 5. Alignment, `center()` and `pivot()` are over the frame, and a flow gives it the frame's size (24×24, not 16×16); its bounds for a hit test are still its visible pixels (`bh.base.FramedBitmap`, made for every `bitmap` of a sheet). A `tilegroup` bitmap is placed so too. An inline atlas entry takes it as `origin: frame` / `origin: trimmed` after its other properties. Any other value is an error. Tile maps and `.anim` frames place trimmed frames in their frames whatever it says.

```
card_jewels.png
size: 96, 64
origin: frame
diamond_blue
  xy: 0, 0
  size: 16, 16
  orig: 24, 24
  offset: 4, 3
jewel_frame
  xy: 0, 16
  size: 24, 24
  orig: 24, 24
  offset: 0, 0
  origin: trimmed
```

---

## Text Options (`text()`)

| Option | Description |
|--------|-------------|
| `letterSpacing` | Space between characters |
| `lineSpacing` | Space between lines |
| `lineBreak` | Enable word wrapping |
| `dropShadowXY` | Shadow offset (x, y) |
| `dropShadowColor` | Shadow color |
| `dropShadowAlpha` | Shadow opacity |
| `autoFit: <mode> [font1, font2, ...]` | Automatic font fallback when text exceeds available space |

`text()` creates plain `h2d.Text`. Does not support markup, styles, images, or condenseWhite.

### autoFit Modes

| Mode | Description |
|------|-------------|
| `autoFit: width [f1, f2]` | Try primary font, then f1, f2 — use first that fits `maxWidth` |
| `autoFit: box(w, h) [f1, f2]` | Try fonts in order — use first that fits width AND height |
| `autoFit: fill [f1, f2, ...]` | Try ALL fonts (including primary) — pick the largest that fits `maxWidth` |
| `autoFit: fill box(w, h) [f1, f2, ...]` | Try ALL fonts — pick the largest that fits both dimensions |

**A width given by a parameter** (`text(f, $s, c, right, $w)`, an `autoFit: box($w, $h)`) follows
`setParameter`, as its position does, in an incremental build and in codegen: the text is laid out
again in the new width (and fitted again). So does a `$param` scale (`@scale($s)`), which both are
divided by. A width fit reads `maxWidth` as set (a value or `grid`'s spacing); with none, no fit.

**Width/fill modes require `maxWidth` to be set.** Box dimensions are absolute pixels (divided by `@scale` internally). The font list is fallback-only for `width`/`box` modes; for `fill` modes, the primary font is also a candidate.

```manim
// Width mode: try dd first, fall back to m3x6, then f3x5
text(dd, "Hello", #44FF44, left, 100, lineBreak: false,
    autoFit: width [m3x6, f3x5]): 1, 1;

// Fill mode: pick largest font that fits 150px
text(f3x5, "Fill this", #44BBFF, left, 150, lineBreak: false,
    autoFit: fill [pixellari, dd, m6x11, m3x6, f3x5]): 1, 1;

// Box mode with richText
richText(dd, "Deal [dmg]50[/] fire damage", white, left, 150, lineBreak: false,
    autoFit: width [m3x6, f3x5],
    styles: {dmg: color(#FF4444)}): 1, 1;
```

---

## Rich Text Options (`richText()`)

| Option | Description |
|--------|-------------|
| `letterSpacing` | Space between characters |
| `lineSpacing` | Space between lines |
| `lineBreak` | Enable word wrapping |
| `styles: {name: color(#hex) font("name"), ...}` | Named text styles with `color()` and/or `font()` wrappers |
| `images: {name: tileSource, ...}` | Named inline images for `[img:name]` markup (curly brace map) |
| `condenseWhite: true` | Collapse whitespace |
| `dropShadowXY` | Shadow offset (x, y) |
| `dropShadowColor` | Shadow color |
| `dropShadowAlpha` | Shadow opacity |
| `autoFit: <mode> [font1, font2, ...]` | Automatic font fallback (see [autoFit Modes](#autofit-modes) above) |

`richText()` always creates `h2d.HtmlText`. Markup is always processed via `TextMarkupConverter`. XML special characters (`<`, `>`, `&`) in text content are automatically escaped before conversion, so literal text like `"Hull<25%"` or `"fire & ice"` works safely.

### Rich Text Markup

Text strings support `[tag]...[/]` BBCode-style markup. Unlike `${expr}` interpolation, `[tag]` markup works in both single and double-quoted strings.

| Markup | Description |
|--------|-------------|
| `[styleName]...[/]` | Apply named style (defined in `styles:`) |
| `[br]` | Line break (self-closing) |
| `[img:name]` | Inline image (self-closing, defined in `images:`) |
| `[align:center]...[/]` | Paragraph alignment (`left`, `center`, `right`) |
| `[link:id]...[/]` | Hyperlink (fires `callback("link:id")`) |
| `[/]` | Close most recently opened tag |
| `[[` | Literal `[` (escape sequence) |

Each tag is paired with the `[/]` that closes it. A `[word]` nothing closes is text as written (`"Press [A] to jump"` shows `[A]`); an `[align:…]` or `[link:…]` left open is closed at the end of the text; a `[/]` with nothing open is dropped. In a `richText` with `styles:`, a `[word]` that is none of its styles is text too, so `[/]` closes the style around it: `[gold]Press [A] to jump[/]` from a parameter is gold, `[A]` shown as written (literal text naming an undeclared style is a parse error).

**Style definitions:** Each style needs at least `color()` or `font()`. Both accept `$param` references for incremental updates.
```manim
styles: {damage: color(#FF0000), gold: color(#FFD700) font("boldFont"), emphasis: font("italicFont"), highlight: color($hlColor)}
```

**Image definitions:** Curly brace map with colon separators. Reuses standard tile source syntax.
```manim
images: {coin: generated(color(14, 14, #FFD700)), sword: sheet("items", "sword_16")}
```

**Codegen setters:** For each style, `setStyleColor_<name>(color:Null<Int>)` and `setStyleFont_<name>(fontName:Null<String>)` are generated. For each image, `setImageTile_<name>(tile:h2d.Tile)` is generated.

---

## Alignment

### Horizontal
`left`, `center`, `right`

### Vertical
`top`, `center`, `bottom`

---

## Graphics Shapes (inside `graphics()` or standalone)

| Shape | Description |
|-------|-------------|
| `rect(color, style, w, h)` | Rectangle |
| `circle(color, style, radius)` | Circle |
| `ellipse(color, style, rx, ry)` | Ellipse centred on its position, as `circle` is, `rx` and `ry` its two radii: a 40×20 body is `ellipse(color, filled, 20, 10)` at its middle |
| `roundrect(color, style, w, h, radius)` | Rounded rectangle |
| `arc(color, style, radius, startAngle, arcAngle)` | Arc segment |
| `line(color, lineWidth, x1, y1, x2, y2)` | Line segment |
| `polygon(color, style, points...)` | Polygon from point list |

**Style**: `filled` or numeric line width.

Graphics shapes can also be used as standalone elements (shorthand for `graphics(shape)`).

**Edge** — every shape takes `edge:` as its last argument: `rough(…)`, `fringe(…)` or both (`edge: rough(1, 4) fringe(3, 4)`), filled or outlined alike. Values may be `$params` (redrawn on `setParameter`); drawn by `bh.base.RoughEdge`, the same in builder and codegen.

| Edge | Description |
|------|-------------|
| `rough(amount, step[, seed: n])` | A point every `step` px along the outline, each moved up to `amount` px across it (the corners too); `seed` (default 0, also positional) picks the wobble, the same on every draw. Filled: keep `amount` below half the `step` and below a curve's radius, or the moved outline can cross itself and the fill leave holes |
| `fringe(length, step[, seed: n])` | Tufts up to `length` px long (past the stroke's edge on an outlined shape) every `step` px along the outline, pointing outward, in the shape's colour; on a `line`, on both sides (alternating); an `arc` is edged along all it draws, its two radii too |

A literal step at or below 0 is a parse error; one from a parameter is a `BuilderError` `graphics_edge` when drawn, as is a step that cuts one side into more than 20000 points. `rough` or `fringe` given twice in one `edge:` is a parse error.

```manim
rect(#C04040, filled, $w, 24, edge: rough(1.5, 4, seed: 3)): 0, 0
roundrect(#40A040, filled, 40, 24, 6, edge: fringe(3, 4)): 0, 0
polygon(#A040C0, filled, 0, 0, 30, 0, 15, 24, edge: fringe(3, 3, seed: 7)): 0, 0
line(#F0F0F0, 2, 0, 0, 60, 0, edge: rough(1, 5) fringe(3, 4)): 0, 0
```

---

## Pixel Primitives (inside `pixels()`)

| Primitive | Description |
|-----------|-------------|
| `pixel(x, y, color)` | Single pixel |
| `line(x1, y1, x2, y2, color)` | Pixel line |
| `rect(x, y, w, h, color)` | Pixel rectangle outline |
| `filledrect(x, y, w, h, color)` | Filled pixel rectangle |

Shapes are separated by `;` or `,`, and the parentheses are optional: `pixels(pixel(40, 30, #fff); line 0, 9, 3, 9, #fff): 0, 0`. A bare shape may start with a bracketed expression (`line ($n + 1) * 2, 0, 9, 0, #fff`): brackets are the shape's own only when its commas are inside them.

---

## Flow Layout Properties

| Property | Description |
|----------|-------------|
| `layout` | Direction: `horizontal`, `vertical`, `stack` |
| `maxWidth`, `maxHeight` | Maximum size constraints |
| `minWidth`, `minHeight` | Minimum size constraints |
| `lineHeight` | Fixed row height |
| `colWidth` | Fixed column width |
| `horizontalSpacing` | Horizontal gap between items |
| `verticalSpacing` | Vertical gap between items |
| `padding` | All-sides padding |
| `paddingTop/Bottom/Left/Right` | Individual side padding |
| `background` | 9-patch background element |
| `multiline` | Allow line wrapping |
| `overflow` | Overflow behavior: `expand`, `limit`, `scroll`, `hidden` |
| `fillWidth`, `fillHeight` | Expand to fill container dimension |
| `reverse` | Reverse child order |
| `horizontalAlign` | Default horizontal alignment: `left`, `right`, `middle` |
| `verticalAlign` | Default vertical alignment: `top`, `bottom`, `middle` |
| `debug` | Show debug layout borders |

### Per-Element Flow Properties (`@flow.*`)

Annotations on direct children of `flow()` to override per-element layout:

| Syntax | Description |
|--------|-------------|
| `@flow.halign(left\|right\|middle)` | Override horizontal alignment for this child |
| `@flow.valign(top\|bottom\|middle)` | Override vertical alignment for this child |
| `@flow.offset(x, y)` | Pixel offset within the flow layout |
| `@flow.absolute` | Remove from flow layout, position freely (overlays) |

Chainable: `@flow.halign(middle) @flow.offset(2, 4) bitmap(...)`
Parse-time error when used outside a flow ancestor.

**A `repeatable` in a flow** with no step offsets (`step(n)` with no `dx`/`dy`, or `dx: 0`) and no layout iterator puts its items straight into the flow, which lays out each one — conditional (`@(open=>true) repeatable(…)`) or not, with a constant or a param-dependent count, in an incremental build, a full build and a codegen instance alike. A conditional one shows and hides all its items at once (a `transition {}` on it is instant: there is no one object to animate); a param-dependent count rebuilds them in place, while hidden too. `@flow.*` on the repeat goes to each item (an item's own `@flow.*` wins). A repeat with step offsets or a layout places its items itself, in one wrapper that the flow lays out as a single child.

---

## Conditionals

| Syntax | Description |
|--------|-------------|
| `@(param=>value)` | Match when parameter equals value |
| `@if(param=>value)` | Explicit if (same as `@()`) |
| `@any(p1=>v1, p2=>v2)` | Match when ANY listed condition matches (OR) |
| `@all(p1=>v1, p2=>v2)` | Match when ALL listed conditions match (AND, same as `@()`) |
| `@(param != value)` | Match when parameter does NOT equal value |
| `@(param=>[v1,v2])` | Match any of multiple values |
| `@(param != [v1,v2])` | Exclude multiple values |
| `@(param >= value)` | Greater than or equal |
| `@(param <= value)` | Less than or equal |
| `@(param > value)` | Strictly greater than |
| `@(param < value)` | Strictly less than |
| `@(param => start..end)` | Range match (inclusive) |
| | The comparisons and ranges need a numeric parameter (`int`, `uint`, range, `float`, `flags`, `color`, a direction) or an enum, whose value compares by its index (`@(status >= hover)`, `@(status >= 1)`); each operand is a number, a `$reference` or, for an enum, one of its values. Anything else is a parse error |
| `@(param => bit[N])` | Bit test: bit N is set. On a `flags`, `int` or `uint` parameter (a range, a direction) or a loop variable (`@($i => bit[0])`), in both backends; on any other type a parse error. A `flags` parameter also takes the comparisons and ranges above |
| `@(param => *)` | Wildcard — match any value |
| `@($b % 2 == 0)` | Inside a `repeatable`: a comparison (`==`, `!=`, `<`, `>`, `<=`, `>=`) of loop variables and numbers with `+ - * / % div` and parentheses, worked out as each iteration is built (`@($c * 2 + 1 > 9)`, `@($i == 2)`), in both backends. Written first in the list, or after a comma, beside other tests (`@($b % 2 == 0, style => worn)`). A parameter or `@final` in it is a parse error (test a parameter on its own: `@(n >= 3)`), so is a test without a comparison (`@($b % 2)`) and two tests of one loop variable in one condition (`@($b % 2 == 0, $b > 1)`: write one expression) |
| `@else` | Matches when preceding sibling `@()` did not match |
| `@else(conditions)` | Else-if with additional conditions |
| `@default` | Final fallback: when no `@()`, `@else` or `@else()` above it matched, back to the last sibling without a conditional (or the last `@default`) |

A bare `@else` or `@default` is **terminal** — it closes the chain. Any `@else` / `@default` that follows one is unreachable and rejected at parse time. To start a fresh chain, open a new `@(...)` sibling first.

`@else` answers the arm right before it; `@default` answers every arm above it in a run of conditional siblings, separate `@()`s included: `@(s=>a) A  @(s=>b) B  @default C` draws C when neither holds. So in `@(fresh=>false) name  @(fresh=>true) X  @else(met=>true) Y  @default Z`, Z is never drawn when `fresh` is false, since the first `@()` matched. To end one chain, write a bare `@else` (`@(fresh=>true) X  @else(met=>true) Y  @else Z`), or put an element without a conditional between the runs.

One conditional per element: `@(a=>1) @(b=>2)` and `@(a=>1) @else` / `@(a=>1) @default` are parse errors (combine conditions with `@all()` / `@any()`). A condition list must not be empty — `@()`, `@if()`, `@all()`, `@any()` and `@else()` are parse errors.

**`@final` constants cannot be conditional or `@switch` keys.** `@final` is a compile-time-only alias with no runtime value slot, so both the runtime matcher and codegen's condition emitter would fail on a reference to its name. Using a `@final` as a key in `@(MY_CONST=>…)`, `@if(…)`, `@any(…)`, `@all(…)`, `@else(…)`, or `@switch(MY_CONST)` is rejected at parse time with a message naming the offending `@final`. Use a programmable parameter (`param:type=default`) as the conditional key instead. The rule applies regardless of whether the `@final`'s RHS is a literal or a derived expression.

**Unknown enum members in a conditional are rejected at parse time.** Multi-value (`@(p => [a, b])`), negated multi-value (`@(p != [a, b])`), and `@switch` pipe arms (`a | b { ... }`) build their match set from raw lexemes; a value not present in the parameter's declared enum is rejected with a message naming the offending value and listing the valid members. (String params accept any value; loop variables have no declared type to validate against.) This prevents the silent divergence where a typo never matched in the builder but matched enum index 0 in codegen.

**Type-aware equality.** `@(param => value)` and `@(param != value)` match by the parameter's declared type. On a `string` param the value is compared as a string — `@(version => 2)` means `version == "2"` (an integer-parseable value does **not** become a numeric match). **Float params reject equality:** `@(floatParam => N)` / `@(floatParam != N)` is a parse error (float equality is unreliable and diverged between backends — consistent with `@switch` rejecting float params). Use a comparison (`>=`, `<=`, `>`, `<`) or a range (`a..b`) on float params instead. **Numeric params reject non-numeric values:** `@(intParam => foo)` / `uint` / `range` / hex- & grid-direction params reject a non-integer-parseable value at parse time (these only match numeric values, not strings). **Bool params reject non-boolean values:** `@(boolParam => maybe)` is a parse error — only `true`/`false` (or `yes`/`no`, `1`/`0`) are accepted. Both guards apply to single-value, quoted, bracket multi-value, and `@switch` arms, and exist because the previous string fallthrough silently never matched in the builder and was an `Int == String` compile error in codegen.

Conditionals also work with **repeatable loop variables** (e.g., `@($i => 0)`, `@($i >= 3)`, `@($i != 1)`) inside `repeatable` bodies.

**Comparison and range values support `$param` references** — e.g., `@($i < $level)`, `@(hp >= $threshold)`, `@(param => $from..$to)`, `between $min..$max`. The reference is resolved at build time from current parameter values.

Additional condition keywords: `greaterthanorequal`, `lessthanorequal`, `bit`, `between`.

**`.manim` and `.anim` conditionals side by side** (the same table is in `anim-reference.md`):

| | `.manim` | `.anim` |
|---|---|---|
| All of several conditions | `@(a=>x, b=>y)` (`@all(…)`) | `@(a=>x, b=>y)`, or stacked `@(a=>x) @(b=>y)` |
| Any of several | `@any(…)`; `@(a=>[x, y])` | `@(a=>[x, y])` only |
| `!=`, comparisons, ranges | yes | yes |
| `@if`, `@all`, `@any`, `@switch`, `bit[N]`, `*`, `$references`, loop variables | yes | no |
| Which arm is used | in the order written: each `@()` on its own, `@else` when the arm before did not match, `@default` when none above did | the most specific: the arm with the most conditions that hold, wherever it is written |
| `@else` | the arm before it did not match | a fallback that matches every state, used when no arm with a condition matches; `@else(c)` is `@(c)` |
| `@default` | no conditional sibling above it matched | a fallback, as `@else` |
| `@()` followed by `@else`/`@default` on one element | parse error | parse error |
| Two arms that match equally | — | an error for animations, playlists and extra points (found at parse time); in `metadata {}` the first written wins; in `filters {}` the first of a chain |
| Checked at parse time | unknown enum values, types | numeric comparisons, every animation, playlist and extra point reachable |

### Conditional Blocks

Any conditional prefix supports a block body `{ ... }` to group multiple elements under one condition:

```manim
@(status=>active) {
    bitmap(generated(color(60, 40, #060)));
    text(m3x6, "ACTIVE", #8f8, center, 60):0,12;
}
@else(status=>hover) {
    bitmap(generated(color(60, 40, #063)));
    text(m3x6, "HOVER", #8ff, center, 60):0,12;
}
@default {
    bitmap(generated(color(60, 40, #333)));
    text(m3x6, "OTHER", #888, center, 60):0,12;
}
```

Works with `@()`, `@if()`, `@any()`, `@all()`, `@else`, `@else(cond)`, `@default`. Blocks can be nested (block-in-block) and can contain inner conditionals.

### @switch Block

`@switch(param) { }` (or `@switch($param)`) groups multiple conditions on a single parameter into a block, avoiding repetition:

```manim
@switch(status) {
    normal: bitmap(generated(color(60, 30, #666)));
    hover: bitmap(generated(color(60, 30, #060)));
    pressed | disabled: bitmap(generated(color(60, 30, #600)));
    default: bitmap(generated(color(60, 30, #333)));
}
```

**Arm patterns:**

| Pattern | Description |
|---------|-------------|
| `value` | Match single value (enum name, integer, `"quoted string"`, `#RRGGBB` color, `true`/`false`) |
| `value1 \| value2` | Match any of multiple values. Enum/string use `CoEnums`; color/int/uint/bool use `CoAnyOf` of typed inner conditionals |
| `<= N` | Less than or equal (numeric params only) |
| `>= N` | Greater than or equal (numeric params only) |
| `< N` | Strictly less than (numeric params only) |
| `> N` | Strictly greater than (numeric params only) |
| `N..M` | Range match, inclusive (numeric params only) |
| `default` | Fallback when no arm matches |

**Parameter type support:** `@switch` works on discrete types — `enum`, `int`, `uint`, `range`, `string`, `color`, `bool`. Single-value arms route through the same type-aware converter as `@(param => value)`, so a color arm like `#FF0000` produces an integer match and `true`/`false` arms on a `bool` param work as expected. Pipe arms on a `string` param (`"alpha" | "beta": …`) match as strings (OR of string equalities) on both backends. `@switch` rejects `float`, `tile`, and `flags` parameters at parse time (use `@(param => bit[N])` for flag tests). Range/comparison arms (`<= N`, `N..M`, etc.) are rejected on non-numeric parameters.

**Block arms** for multiple elements per case:

```manim
@switch(mode) {
    a {
        bitmap(generated(color(60, 40, #600)));
        text(m3x6, "AAA", #f88, center, 60):0,12;
    }
    b {
        bitmap(generated(color(60, 40, #060)));
        text(m3x6, "BBB", #8f8, center, 60):0,12;
    }
    default {
        bitmap(generated(color(60, 40, #006)));
        text(m3x6, "DEF", #88f, center, 60):0,12;
    }
}
```

**Nested conditionals** — regular `@()` conditions work inside switch arms:

```manim
@switch(status) {
    normal {
        @(enabled=>on) bitmap(generated(color(70, 30, #060)));
        @(enabled=>off) bitmap(generated(color(70, 30, #333)));
    }
    hover {
        @(enabled=>on) bitmap(generated(color(70, 30, #090)));
        @(enabled=>off) bitmap(generated(color(70, 30, #444)));
    }
    default: bitmap(generated(color(70, 30, #600)));
}
```

**Notes:**
- `@switch` cannot be combined with other `@` modifiers (`@alpha`, `@scale`, etc.)
- `#name` cannot be applied to `@switch` (parse error) — name the elements inside the arms instead
- Cannot be used at root level (must be inside a programmable body)
- Only one `default` arm per `@switch` block (duplicate rejected at parse time)
- **Incremental mode:** `setParameter()` triggers full arm rebuild (teardown + rebuild of active arm). All param refs inside all arms are collected (every value of every element, conditions, nested `@switch` keys, patterns and arms) — changing any referenced param (not just the switch param) triggers rebuild. Supports nested `@switch`, `@()` conditionals, repeatables, and `$param` expressions inside arms. One exception: a param that only the active arm's shaders use (`filter: flash(amount: $hit)`, a ground's shader) sets them in place, the arm kept — see Shaders, Set in place
- **Codegen:** lazy rebuild via ordinal-based arm lookup. Generated `_applyVisibility` always rebuilds on any parameter change, forwarding current param values to the builder

---

## Parameter Types

| Type | Description |
|------|-------------|
| `int` | Signed integer |
| `uint` | Unsigned integer (0+): a value below 0 is refused |
| `float` | Floating point number |
| `bool` | Boolean (`true`/`false`/`yes`/`no`/`1`/`0`) |
| `string` | Text string (quoted) |
| `color` | Color value — `#RGB`, `#RRGGBB`, `#RRGGBBAA`, `0xAARRGGBB`, or named color |
| `tile` | Tile reference (no default allowed) |
| `[val1,val2,val3]` | Enum — one of listed values |
| `start..end` | Integer range, both ends included: a value outside is refused |
| `flags(N)` | Bit flags, `N` bits (a bare `flags` is a parse error) |
| `hexdirection` | Hex direction flags (0-5) |
| `griddirection` | Grid direction flags (0-7) |
| `array` | Array type |

An integer type's default is an integer (`n:int=1.5` is a parse error); a `float`'s may be written in hex (`0x10` is 16). A ref must give every parameter without a default (see Dynamic Content, Arguments).

**The values a parameter takes from code** — one contract (`bh.multianim.ParamValues`) for the builder (`setParameter`, the parameters a build is given) and codegen (an `@:manim` instance's `setParameter`, typed setters and `create(…)`); anything else is refused with `BuilderError` `invalid_param_value`, nothing changed:

| Type | Takes |
|------|-------|
| enum | one of its values by name, or its index (checked) |
| `int`, `uint`, range, `flags`, a direction | an Int, a Float (truncated) or the text of a number; a range within its bounds (`lvl:1..5` refuses 6, and a default of 9 is a parse error), a `uint` not below 0 |
| `float` | a number or its text |
| `bool` | a Bool, 0 or 1, or `true`/`yes`/`1`/`false`/`no`/`0` |
| `string` | any value, made text (`42` is `"42"`) |
| `color` | an Int (`0xAARRGGBB`, kept as given) or a colour as `.manim` writes it |
| `tile` | an `h2d.Tile`, or a file name the loader loads (`setParameter("icon", "gem.png")`, `create("gem.png")`) |
| `array` | an Array |

A parameter, and each choice of an enum parameter, may carry a `///` doc comment: the lines above it, and one trailing it on its line (`hp:uint = 3, /// hit points`, `walk /// 4 frames at 8 fps`). See [Exports and Doc Comments](#exports-and-doc-comments-multianimresulttools).

---

## Expressions

### Operators
| Precedence | Operators | Description |
|------------|-----------|-------------|
| 30 (highest) | `*` `/` `%` `div` | Multiplication, division, modulo, integer division |
| 20 | `+` `-` | Addition (or string concatenation in string contexts) / subtraction |
| 10 (lowest) | `==` `!=` `<` `>` `<=` `>=` | Equality and ordering comparison |

**Numbers** are written `12`, `-3`, `0xFF`, `2.5`, `.5`, `1_000`, and with an exponent: `1.0e56`, `3e55`, `2.5e-4`
(a float), wherever a number is read: data blocks, parameters' defaults, arguments, expressions.

**A float where a whole number is wanted** (a line's ends, an ellipse's radii, a rect's size): an expression
that holds a float literal (`$r * 0.8`, `-$s * 1.35`, `0.5 * $w`) is worked out as a float and truncated
once, at the end (`Std.int`), in the builder and codegen alike; `$r * 0.8` with `r` 10 is `8`, not `$r * 0`.
A float alone there (`line(c, 1, 0, 0, 2.5, 0)`) is still an error. A position keeps its fraction.

All binary operators are **left-associative** (`a - b - c` parses as `(a - b) - c`). Comparisons sit below additive, so `$a + $b < $c` parses as `($a + $b) < $c`. Unary `-` binds at the atom level, before any infix operator.

`==` and `!=` compare text when a side is a string (a literal, a word, a `string` parameter) or an enum parameter (by its value's name: `?($status == hover)`), and numbers otherwise: `?($i + 1 == $n)` adds, `?($f * 2 == 3)` holds for `f = 1.5`. The words `true`/`yes` and `false`/`no` against a number (a `bool` parameter, which holds 1 or 0) count as 1 and 0, on either side: `?($flag == true)`, `?(no == $flag)`. The same in the builder and codegen.

**Arithmetic where a string is wanted** (a text's content, an untyped metadata value): `+` joins the two sides as text, and `-` `*` `/` `%` `div` are worked out as an integer, each operand truncated first — `$a / 2` with `a` 5 is `2`, `$f * 2` with `f` 2.5 is `4`. Put the expression in parentheses for the number: `($a / 2)` is `2.5`, `($a + 1)` adds. The same in the builder and in codegen. A text or enum parameter where a number is tried (`'${first + " " + last}'`, `?($mode < $other)`) is taken as text, as a string literal is: `+` joins, the comparison is on text; text against text is text whatever it holds (`"10"` and `"9"`: `$a < $b` is true, `'${$a + $b}'` is "109"), in both backends. In parentheses (`${…}`) a text that holds a number is one against a number, and one that does not is joined: `'${$n + 2}'` with `"40"` is 42, with `"abc"` "abc2"; an enum value is never a number (`'${$k + 1}'` is "high1"), in both backends.

### Ternary
`?(condition) trueValue : falseValue`

### References
| Reference | Description |
|-----------|-------------|
| `$paramName` | Parameter reference |
| `$i` (any name) | A loop variable: the name the author gives in `repeatable($i, …)`, `repeatable2d($x, $y, …)`, or an iterator's outputs (`tiles($b, $t, …)`, `stateanim($b, …)`, `array($v, …)`). There are no built-in loop names such as `$index` or `$bitmap` |
| `callback("name")` | Runtime callback reference |
| `callback("name", $index)` | Callback with index argument |
| `[val1, val2, ...]` | Array literal |
| `$ref[index]` | Array element access |

A name after a `.` stops at a `-`: `$ctx.width-10` and `$grid.width-5` subtract (a property is never dashed). Elsewhere a name keeps its dashes (`peaberry-white-outline`, `#health-bar`), so a `-` between two bare names needs spaces.

**Strings** — `"…"` and `'…'` (the second with `${…}` interpolation) take the same escapes as `.anim`: `\\` a backslash, `\n` a newline, `\"` (or `\'`) the quote, `\uXXXX` the character with those four hex digits. A backslash before anything else stays as written (`\t` is two characters). A UTF-8 byte-order mark at the start of a file is skipped.

A `$name` stands for a value. Where the syntax wants a name itself (`layout(name)`, `palette(name, i)`, the name an `@final` declares), a reference is a parse error, since a parameter cannot choose it there: write the name (`layout(top)`). Inside a `${…}` interpolation a bare name is a reference, as before.

**Callback result typing** — the context the callback appears in determines the accepted `CallbackResult`: string contexts (text content) stringify `CBRInteger`/`CBRFloat`/`CBRString`; float contexts (positions, alpha, scale) accept `CBRInteger`/`CBRFloat` and throw on `CBRString`/`CBRObject`; integer contexts (grid/hex coordinates, repeat counts) accept only `CBRInteger` and throw on `CBRFloat` — identical in builder and codegen. The optional `= default` after the callback is applied on `CBRNoResult` (and when no callback is installed); a numeric-literal default in a numeric context resolves numerically.

---

## Coordinate Systems

### Direct Offset
Position with `x, y` pixel coordinates. Semicolon `;` means `0, 0`.

### Grid
Define with `grid: spacingX, spacingY` (or named: `grid: #name spacingX, spacingY`).

| Method | Description |
|--------|-------------|
| `$grid.pos(x, y)` | Position at grid cell (use `.offset(x, y)` for pixel offsets). Cell coordinates resolve as integers — fractional expressions truncate (`$grid.pos($i/2, 0)` with `$i=3` is cell 1), identically in builder and codegen |
| `$grid.width` | Cell width |
| `$grid.height` | Cell height |

### Hex
Define with `hex: flat(w, h)` or `hex: pointy(w, h)` (or named: `hex: #name ...`).

| Method | Description |
|--------|-------------|
| `$hex.cube(q, r, s)` | Cube coordinates (q+r+s=0) |
| `$hex.offset(col, row, even/odd)` | Offset coordinates. A pointy layout shoves rows (odd-r / even-r: the odd or even rows half a column right), a flat layout shoves columns (odd-q / even-q: the odd or even columns half a row down) |
| `$hex.doubled(col, row)` | Doubled coordinates: double-width on a pointy layout (col steps half a column), double-height on a flat one (row steps half a row) |
| `$hex.corner(index, scale)` | Hex polygon corner (0-5) |
| `$hex.edge(direction, scale)` | Hex polygon edge midpoint: the edge facing the neighbour in `direction` (0 right, then counter-clockwise: `GridDirection`), on pointy and flat layouts alike |
| `$hex.pixel(x, y)` | Snap pixel to nearest hex center |
| `$hex.cube(q,r,s).hexCorner(i, f)` | Corner relative to specific hex cell |
| `$hex.cube(q,r,s).hexEdge(d, f)` | Edge midpoint relative to specific hex cell |
| `$hex.width`, `$hex.height` | Cell dimensions |

All hex coordinate types support param-dependent values in both builder and codegen (e.g., `$hex.offset($col, $row, even)`).

### Layout Positioning
`layout(layoutName)` or `layout(layoutName, $index)` — position from named layout definition.

### Offset Suffix
`.offset(x, y)` suffix on any coordinate expression adds a pixel offset to the result.
Works with all coordinate types: `layout(name).offset(5, 10)`, `$grid.pos(1, 2).offset(3, 4)`, `$hex.cube(q, r, s).offset(5, 5)`.

### Value Extraction
`.x` or `.y` suffix on any coordinate method extracts a single component for use in expressions. In either coordinate: `$grid.pos(3, 2).x, $grid.pos(3, 2).y` or `$ctx.random(0, 10), 0` place by numbers; a call that ends without `.x`/`.y` (`$grid.pos(1, 1).offset(2, 3)`) is a point, the whole position. A chain is a point too: `$hex.cube(1, -1, 0).hexCorner(0, 1.0).x`, `$hex.offset($k, 1).hexEdge(0, 1.0).y`, `$grid.pos(1, 2).offset(3, 4).x` (`.hexCorner`/`.hexEdge` after a hex cell, `.offset` after any point), in either position, parameters included, in the builder and codegen.

### Extra Point Coordinates
Query extra points from `.anim` state animations as positioning coordinates (resolved at build time).

**From a named stateanim element:**
```manim
#player stateanim("player.anim", "idle", direction=>"l"): 100, 100
bitmap(...): $player.extraPoint("bulletSpawn")
bitmap(...): $player.extraPoint("bulletSpawn", fallback: 50, 50)
bitmap(...): $player.extraPoint("bulletSpawn").offset(10, 0)
```

The point is where the element draws it: in the space the element is placed in, moved by its position and scaled and turned as it is (`bulletSpawn` at 3, -8 of a player at 100, 100 is 103, 92) — so do not add the element's position again. Of a name in several `@()` arms, the arm drawn is used (an arm that is a container too: `@(dir=>l) layers() { #player stateanim(…) }`). The position (or a value, `.x` / `.y`) follows its element: it is worked out again when a parameter changes that the element's state (`direction => $dir`), its own position, scale or rotation, or the `@()` arm it is drawn in uses, after the element's own change, and when a parameter it uses itself changes (`.offset($dx, 0)`, a fallback); through another element too (`#gun stateanim(…): $player.extraPoint("hand")`, then `$gun.extraPoint("muzzle")`). A stateanim moved from code (`setPosition`, `play`) is not followed.

**Directly from a .anim file:**
```manim
bitmap(...): extraPoint("player.anim", "fire-up", "fire", direction=>"r")
bitmap(...): extraPoint("player.anim", "idle", "fire", direction=>"l", fallback: 0, 0)
```

The file form has no element: its point is the animation's own, at the origin.

When a point is not found: throws if no `fallback:` specified, uses fallback coordinates otherwise. Fallback accepts any coordinate type (literal, layout, grid, etc.).

**`.x`/`.y` extraction in expressions:**
```manim
text(font, '${$player.extraPoint("fire").x - $PLAYER_X}', #FF0000): 0, 0   // the point beside the player's own position
text(font, '${$ref.extraPoint("name", 99, 88).y}', #00FF00): 0, 0
```
Use `$ref.extraPoint("name").x` / `.y` to extract a single coordinate component for use in text interpolation and arithmetic expressions. Fallback via positional args: `$ref.extraPoint("name", fallbackX, fallbackY).x`.

Note: coordinates are static — resolved from the initial animation state at build time.

### Context Properties
| Property | Description |
|----------|-------------|
| `$ctx.width` | Container width |
| `$ctx.height` | Container height |
| `$ctx.random(min, max)` | Random value |
| `$ctx.font("name").lineHeight` | Font line height |
| `$ctx.font("name").baseLine` | Font baseline |
| `$ctx.font("name").capTop` | Where the capital letters start, from the top of the line: the ink's top when the font was given measured metrics (given by the game, never read by itself: `FontManager.setMetrics`, or `FontManager.setMetricsFromFnt(font, res)` for a `.fnt` whose info line carries `capTop=`), else the `yoffset` (glyph `dy`) of `H`; `0` for a font without `H` |
| `$ctx.font("name").capHeight` | How tall the capitals are: the ink's height with measured metrics, else `H`'s glyph `height`; `baseLine` for a font without `H` |
| `$ctx.font("name").xHeight` | How tall the small letters are above the baseline: measured, else the glyph box of `x` |
| `$ctx.font("name").descent` | How far g, j, p, q and y reach below the baseline: measured, else their glyph boxes |

To centre text vertically in a box of height `$h` on its capitals, for any font (pixel or distance-field, with or without padding): `y = ($h - $ctx.font(f).capHeight) div 2 - $ctx.font(f).capTop`. All six font values are whole numbers, scaled with an SDF font drawn at another size, include the offset the font was registered with, and work as the X position too. A distance-field font's glyph boxes carry its blur as padding, so without measured metrics `capTop` and `capHeight` are the padded box: right for centring, a few pixels off for a top margin. Measured metrics are the game's to give, once a font: `FontManager.setMetricsFromFnt(font, hxd.Res.fonts.exo2)` reads `capTop= capHeight= xHeight= descent=` from the info line of the `.fnt` the font was made from (`false`, and nothing set, for a `.fnt` without them), `FontManager.setMetrics(font, metrics)` takes them as numbers; `unregisterFont` takes them away with the font's last name. The X offset a font is registered with (`FontManager.registerFont(name, font, offsetX, offsetY)`) moves left-aligned text alone: centred and right-aligned text is placed by its ink, wherever the offset puts the glyphs.

`text(...)` with `center` or `right` aligns each line by its ink (`bh.base.InkText`): Heaps aligns by the letters' advances, and the last letter's advance carries the space after it, which put centred text up to a pixel or two left of the middle. A letter wider than `maxWidth` at the start of a line stays on that line, overflowing the box (Heaps' wrap put an empty line before it, so a big glyph in a narrow box drew a line lower than a narrow one).

`$ctx.width`/`$ctx.height` need a scene to resolve. Runtime builder: pass it via `BuilderParameters.scene` (a missing scene throws a `BuilderError`). Codegen (`@:manim`): the generated constructor resolves through the live scene when the instance is already attached, else through the injectable `ProgrammableBuilder.scene` field (set it on the factory like `tweenManager`), else throws the same structured `BuilderError`.

---

## Element Properties

Applied to any element via long-form body or inline syntax.

| Property | Description |
|----------|-------------|
| `pos: x, y` | Position offset |
| `grid: spacingX, spacingY` | Grid coordinate system for children |
| `hex: flat(w, h)` / `hex: pointy(w, h)` | Hex coordinate system for children |
| `scale: value` / `scale: sx, sy` | Scale factor, or one per axis (`scale: 3, 1`; a negative one mirrors about the element's origin, `scale: -3.2, 3.2`) |
| `flipX: yes` / `flipY: yes` | Mirrored left to right / top to bottom. A `bitmap` is mirrored where it is drawn: its picture keeps its box (within its frame for a picture drawn in its frame, `origin: frame`), so its place, size and hit area stay, and tiles a parameter sets later are mirrored too (`bh.base.FramedBitmap.setMirror`; in a `tilegroup` too). Anything else is mirrored about its origin (its x or y scale negated, so `flipX: yes` on a `layers()` at 40, 30 draws its contents to the left of 40). A text is as wide mirrored. Both backends |
| `rotate: angle` | Rotation angle (supports `deg`, `rad`, `turn`, direction constants) |
| `alpha: value` | Opacity (0.0-1.0) |
| `tint: color` | Color tint overlay (maps to `h2d.Drawable.color`). Requires a Drawable target — a root-level/container `tint:` (programmable root is an `h2d.Layers`; `flow`/`layers`/`mask` are non-Drawable) throws a `BuilderError` (`code="tint_requires_drawable"`) in builder and codegen instead of silently no-oping. Put it on a Drawable child or `apply { tint: }` onto one. |
| `layer: index` | Z-order index within layers/programmable |
| `filter: filterType(...)` | Visual filter |
| `blendMode: mode` | Blend mode |
| `smooth: yes \| no` | How its pictures are sampled: `yes` Linear (smooth art drawn scaled), `no` Nearest (pixel art); the elements inside it too unless they say otherwise (a stateanim's clips, a tile map's every chunk, particles), in the builder and codegen. Unset: as its atlas page says (`smooth: yes` in an `.atlas2` header), else the scene's `defaultSmooth` (Nearest) |

### Inline Property Prefixes (before element at `@`)
`@layer(index)`, `@alpha(value)`, `@scale(value)` / `@scale(sx, sy)`, `@flipX`, `@flipY`, `@rotate(angle)`, `@tint(color)`, `@flow.halign(align)`, `@flow.valign(align)`, `@flow.offset(x, y)`, `@flow.absolute`

---

## Named Elements

| Syntax | Description |
|--------|-------------|
| `#name element(...)` | Named element — accessible from builder/codegen |
| `#name[$i] element(...)` | Indexed named element inside repeatable |
| `#name[$row * 3 + $c] element(...)` | Index worked out from the loop variables of the repeatables around the element, numbers and `@final`s of those, with `+ - * / % div`, parentheses and unary minus: nested or sibling repeatables number one list (`getDynamicRefByIndex`, `getUpdatableByIndex`, `getSlot(name, index)`). Each coordinate of `#name[x, y]` too |
| `#name(updatable) element(...)` | Explicitly marked updatable for runtime property changes |
| `@(cond) #name element(...)` | Named element after conditional — `#name` can appear after `@` modifiers |

**Builder API:**
- `result.getUpdatable("name")` / `result.getUpdatableByIndex("name", index)`
- `result.hasName("name")` / `result.hasNameByIndex("name", index)` — check existence without throwing

**Names in a `@:manim` class.** A name becomes part of generated identifiers: `#health-bar` gives `get_health_bar()`, `#my-slot slot` gives `getSlot_my_slot()`, `#cell-x[$i]` gives `get_cell_x(i)` (a dash is an underscore there); a lookup by string keeps the name as written (`getSlot("my-slot")`, `getDynamicRef("ref-site")`). Two names that then meet (`#a-b` and `#a_b`) are a compile error. A parameter gets a field `_name` and a setter `setName`: a name whose setter the base class has (`scale` is `h2d.Object.setScale`) or that the class needs for something else (`parameter` is `setParameter`, `root` is `_root` when the root has its own `pos:`/`scale:`…) is a compile error naming the clash. The builder takes any of these names.

**Indexed names must resolve to a unique index.** A 1-D `#name[$i]` whose index recurs — e.g. `#tile[$j]` inside `repeatable($i) { repeatable($j) { … } }` (the inner index repeats once per outer iteration), or a duplicate-value array iterator — collides on the `"name idx"` key. This is rejected loudly on both backends: the builder throws `BuilderError` (`code="indexed_name_collision"`); codegen fails at macro time with a clear `Context.error`. Give the inner loop a unique index, number the elements as one list (`#tile[$i * 3 + $j]` with 3 per row), or use a 2-D indexed name `#name[$x, $y]`. The same applies to indexed slots (`#name[$i] slot`, `code="indexed_slot_collision"`), to an index that is an expression (the message names it as written), and to indexed dynamicRefs (a duplicate key). The same index in mutually exclusive `@()`/`@else`/`@default` arms is no collision: the shown arm's element answers.

**An index can be an expression.** `#name[...]` takes a whole-number expression where it takes `$i`: two nested repeatables, 3 per row, read back as one list:

```manim
repeatable($row, range(0, 4)) {
    repeatable($c, range(0, 3)) {
        #card[$row * 3 + $c] dynamicRef(upgradeCard, line => $row): $c * 206, $row * 130
    }
}
// result.getDynamicRefByIndex("card", 7) is row 2, column 1
```

Sibling repeatables can continue one list (`#item[$i]`, then `#item[$j + 2]`). The expression uses the loop variables of the repeatables around the element, integer literals and `@final`s of those (`@final cols = 3`, `@final k = $row * $cols + $c` then `#card[$k]`), with `+ - * / % div` (each step a whole number, the quotient truncated, as in a repeat count), parentheses and unary minus; the builder and codegen work it out the same. Anything else is a parse error naming the line and the index as written: a variable that is no loop variable or `@final` here; a parameter, directly or through a `@final` that uses one (the index is the element's key, fixed when it is built, and a parameter can change after; use a constant `@final` or a 2-D index); a comparison, a `?(…)` choice, a callback, a `$name.property`.

---

## Parameterized Slots

Slots with parameters support visual states via conditionals. `slotContent` marks the content insertion point (parser-validated: must be inside a slot body).

```manim
#statusSlot slot(status:[empty,active,warning]=empty, label:string="Slot") {
    @(status=>empty) ninepatch(ui, slotBgEmpty, 64, 64): 0, 0
    @(status=>active) ninepatch(ui, slotBgActive, 64, 64): 0, 0
    @(status=>warning) ninepatch(ui, slotBgWarning, 64, 64): 0, 0
    text(f3x5, $label, #ffffffff): 5, 50
    slotContent: 8, 8
}
```

**Parameter types:** Same as `programmable()` — `uint`, `int`, `float`, `bool`, `string`, `color`, enum (`[val1,val2]`), range, flags.

**Body features:** Conditionals (`@()`, `@else`, `@default`), expressions (`$param`), all standard elements.

**Scope:** The slot body is an isolated *parameter* scope — it sees the slot's own params, but NOT the enclosing programmable's params or `repeatable` loop vars (a slot rebuild only receives slot params). Enclosing `@final` constants declared before the slot ARE in scope (`bitmap(...): $OFF, 0` with a body-level `@final OFF = 7` works), on initial build, `slot.setParameter()` rebuilds, and the codegen `buildSlotContent` path alike. A slot param with the same name shadows the constant.

**Runtime API:**
- `result.getSlot("name", ?index, ?indexY)` — returns a `SlotHandle`; throws when the slot is not registered or kind/index doesn't match
- `result.hasSlot("name", ?index, ?indexY)` — existence check that never throws. Useful when an indexed slot's iteration may shrink (`repeatable` count dropping under `setParameter`) and the caller wants to skip absent indices instead of wrapping `getSlot` in try/catch. Also generated on `@:manim` codegen instances (`instance.hasSlot(name, index, indexY)`) with identical never-throw semantics — including for slots declared inside `@switch` arms or param-dependent `repeatable` bodies
- `slot.setParameter("status", "active")` — update visual state (incremental)
- `slot.setContent(obj)` / `slot.clear()` — content independent of decorations
- `slot.getInteractives()` — interactives declared inside the slot decoration body (returns a fresh copy each call). Empty for slots built via the runtime `BuilderResult` path
- `slot.getUpdatable(name, ?index, ?indexY)` — named element declared inside the slot decoration body. Returns null when the name is absent or the slot has no per-slot IR
- Codegen: `instance.getSlot_name().setParameter("status", "warning")`
- Either path, through `bh.multianim.LiveProgrammable` (implemented by `BuilderResult` and every `@:manim` instance): `getSlotEntries()` lists every slot present with its `SlotKey` and handle; `getNamedKeys()` / `getNamedDrawn(name, ?index, ?indexY)` the named elements and the one drawn (null for one the game hid itself with `visible = false`, as for an arm not shown: a game that hides and shows an element takes it once after the build and keeps it); `getDynamicRefKeys()`, `getDynamicRefResults()` (every dynamicRef child, one per site, unnamed sites sharing a key too), `getParameterValues()`, `getRoot()`, `getProgrammableName()`. What a tool (the DevBridge, a studio) reads without knowing which path built the programmable

**Indexed:** `#name[$i] slot(params)` inside repeatable — combines indexed access with parameters.

---

## Filters

| Filter | Description |
|--------|-------------|
| `outline(size, color)` | Stroke outline around edges |
| `glow(color, alpha, radius [, gain, quality])` | Positional form stops at `quality`; `smoothColor: bool` and `knockout: bool` only in the named form (`glow(color: …, alpha: …, smoothColor: true, knockout: true)`). Glow round the outline of what it is on, filled shapes included. Without `smoothColor` it is hard: every pixel the blur reaches, however faint, glows at full `alpha`, so content with faint alpha over its bounds (a near-transparent shape, a soft shadow) glows as a box; `glow(color: #FFF4D6, alpha: 0.6, radius: 4, smoothColor: true)` fades out |
| `blur(radius, gain, quality, linear)` | Gaussian blur |
| `saturate(value)` | Color saturation (0=gray, 1=normal) |
| `brightness(value)` | Brightness multiplier (0=black, 1=normal) |
| `grayscale(value)` | Grayscale conversion (0=none, 1=full) |
| `hue(value)` | Hue rotation in degrees |
| `dropShadow(distance, angle, color, alpha [, radius, gain, quality])` | Drop shadow. Positional form stops at `quality`; `smoothColor: bool` only in the named form (`dropShadow(distance: 2, color: #000000, smoothColor: true)`) |
| `pixelOutline(knockout, color, knockoutStrength [, smoothColor])` | Pixel-level knockout outline. Mode keyword `knockout` is followed by the outline color and a float strength. Optional trailing `smoothColor` keyword enables smoothed edge blending. |
| `pixelOutline(inlineColor, outlineColor, fillColor [, smoothColor])` | Pixel-level inline-color outline. Mode keyword `inlineColor` is followed by the outline color and the inner fill color drawn over the source. Optional trailing `smoothColor` keyword enables smoothed edge blending. |
| `replacePalette([external(alias),] palette, sourceRow, replacementRow)` | Swap palette rows; `external(alias)`: a palette of an imported file |
| `replaceColor(sourceColors[], replacementColors[])` | Replace specific colors |
| `group(filter1, filter2, ...)` | Combine multiple filters |
| `none` | No filter / remove inherited filter |
| `customName(args...)` | Custom filter registered via `FilterManager` |
| `crt(…)`, `vignette(…)`, `dissolve(…)`, … | One of the engine's shaders (below) |

### Shaders

The engine has shaders built in, written as filters: `filter: crt(curve: 0.15, scanlines: 0.4)`.
Their descriptions (where each goes, what it does, each parameter's type, default, range, step,
unit and label) are `bh.multianim.ShaderCatalog`, with no Heaps, for tools; the shaders are
`bh.base.shaders.BuiltinShaders`. A game may not register a filter of the same name.

- **Arguments by name or by position** (`crt(0.2, lineSize: 4)`): every parameter left out takes its
  default; a name the shader has not, a parameter given twice, or one by position after one by
  name is an error. Custom filters take names the same way. A colour is `#RRGGBB`, `0x…` or a
  colour's name written bare (`vignette(color: black)`) or a palette's colour, as every other colour
  (`vignette(color: palette(look, 3))`, `shader(stars, 640, 360, color: palette(external(pal), look, 0))`,
  a `color` `$param` too); an enum `$param` given to a word or palette
  parameter is its value's name (`paletteLock(palette: $pal)`, `pal:[gameboy, mono]`), in both backends;
  a palette of an imported file is `palette: external(alias), name`.
- **Three places.** On a thing (`flash`, `dissolve`, …: the element's `filter:`); over the whole
  stage (`ScreenManager.setStageShader(FilterManager.buildCustomFilter("crt", []), 0.25)`: every
  screen and dialog under it, the one before crossfaded out over the seconds given); a **ground**
  drawn from nothing, `bitmap(generated(shader(water, 320, 180, speed: 0.4)))`: a plain tile of that
  size, the bitmap given the shader as its filter. So a `filter:` on it, or on an `apply` in it, is a
  parse error (put the ground in a `layers()` and the filter on that), and it is only a bitmap's own
  tile: inside `center()`/`pivot()` (align with `bitmap(…, center)`), as a parameter's value,
  particles' tiles, a placeholder or in a `tilegroup` (baked, no filter) it is a parse error.
- **A screen's own.** `screen.screenShader = filter` (or `screenShaderOff = true`) on a `UIScreenBase`,
  and `screenManager.defaultScreenShader` for a screen that says none: the manager puts the screens'
  shader on as the mode changes, crossfaded over `screenShaderFade` seconds; a dialog is drawn under
  its caller's, a master-and-single under the single's. A game none of whose screens says one keeps
  the stage shader it set itself.
- **All off at once**: `EngineShaderFilter.off = true` draws every shader filter as if it were not
  there (a game seen without its shaders).
- **Set in place.** A `$param` in a shader's arguments (`flash(amount: $hit)`) writes the shader's
  uniforms when it changes, in an incremental build and in codegen alike: the filter is not made
  again (`FilterManager.customFilterIn`, `EngineShaderFilter.setParams`). Inside a `group(…)`, and as
  an `apply`'s filter (the parent's own may be what is there, kept to be put back), it is made again.
  Inside a `@switch` arm too (an element's `filter:` or a ground's shader, builder and codegen): a
  parameter that only the arm's shaders use sets them in place, the arm's objects, stateanims and
  particles kept. A parameter the arm uses anywhere else (any value of any of its elements, a
  condition, a nested `@switch`) builds the arm again, its shaders made again with it.
- **A disposed manager** (`ScreenManager.dispose()`) takes its stage shader off the stage; a filter
  the game put there since is left.
- **Time** is `bh.base.ShaderClock`: `ScreenManager.update(dt)` advances it by the `dt` it is given,
  so a game that slows or stops its `dt` slows or stops its shaders; `ShaderClock.fixed = t` holds
  every shader at one time (a capture to compare). Nothing sets a shader's time by hand.
- **A loop's time for what moves for long.** Beside `time`, a shader is given `loopTime` (seconds into a
  loop of `EngineScreenShader.LOOP`, 32 s) and `loops` (the loops gone, counted to 1024 and round
  again), worked out at full precision on the CPU. Move by them, beating a whole number of times a
  loop so it has no seam: on a GPU without high precision, `time` has no fraction left after 1024 s
  and is too coarse for motion long before.
- **Precision.** Fragment shaders are compiled at `highp` where the GPU has it
  (`GL_FRAGMENT_PRECISION_HIGH`), `mediump` elsewhere, in place of Heaps' `mediump` always: a build
  macro on `hxsl.GlslOut` that `AtlasMacroInit.init()` puts on (`-D multianim_mediump` keeps Heaps'
  line). Where mediump is a 16-bit float (some phones), a hash should keep to small whole numbers
  (a modulus under 45) and a clock to `loopTime`.
- **The whole tile, off the stage too.** Heaps cuts a filter's picture to the part on the stage; a
  shader filter draws the whole tile again (the part laid into it), so `calculatedUV` and `size` mean
  the whole tile: a disc ground half off the edge is drawn as half a disc, not shrunk into the half
  shown. Past `EngineShaderFilter.wholeLimit` (4096 px a side) it shades only the part on the stage.
- **Noise** is a hash of arithmetic (`fract`, `dot`), so a shader draws near alike on every GPU (a
  software renderer differs in a few pixels: compare captures with a threshold, as test 166 does).
- **A game's own shader** extends `bh.base.filters.EngineScreenShader` (it is given `texture`, `size`,
  `time`, `loopTime` and `loops`, and writes `pixelColor` from `calculatedUV`; the picture is premultiplied) and is
  registered as a filter whose factory returns `EngineShaderFilter.of(name, shader, apply, params)`:
  set in place and moved by the clock as the engine's are.

| Shader | Where | What | Parameters (default) |
|---|---|---|---|
| `crt` | screen | An old television: the picture curved, scan lines, dark corners, colours a little apart, a faint flicker. Moves with the clock. | `curve` 0–0.5 (0.12), `scanlines` 0–1 (0.35), `lineSize` int 2–8 (3), `vignette` 0–1 (0.35), `shift` 0–4 (1), `flicker` 0–0.3 (0.03) |
| `scanlines` | screen | Dark lines across the picture, as a screen's rows | `strength` 0–1 (0.3), `spacing` int 2–8 (3) |
| `vignette` | screen | The edges darkened, the middle left as it is | `strength` 0–1 (0.45), `radius` 0.2–1.5 (0.75), `softness` 0.05–1 (0.45), `color` colour (#000000) |
| `grade` | screen, thing | The colours graded: brighter or darker, more or less contrast and colour, a tint over all | `brightness` 0–2 (1), `contrast` 0–2 (1), `saturation` 0–2 (1), `tint` colour (#FFFFFF), `tintAmount` 0–1 (0) |
| `paletteLock` | screen | Every colour snapped to the nearest colour of a palette, dithered if asked | `palette` palette (Sweetie 16 when none is given), `dither` 0–1 (0) |
| `pixelate` | screen, thing | Big pixels: the picture drawn in blocks | `size` int 1–32 (4) |
| `dither` | screen | Fewer colours, the steps between them dithered in a pattern | `levels` int 2–16 (4), `size` int 1–4 (1) |
| `aberration` | screen | The colours split apart towards the edges, as a cheap lens | `amount` 0–8 (2), `angle` 0–360 (0) |
| `wave` | screen, thing | The picture waving: heat haze, under water. Moves with the clock. | `amplitude` 0–16 (2), `frequency` 0.5–20 (4), `speed` 0–10 (1) |
| `shockwave` | screen | A ring that bends what is under it, from a point outwards (move its radius from the game) | `x` 0–1 (0.5), `y` 0–1 (0.5), `radius` 0–1.5 (0.3), `thickness` 0.01–0.5 (0.08), `strength` 0–0.2 (0.04) |
| `fog` | screen, ground | Fog or smoke drifting over the picture, or drawn on its own as a ground. Moves with the clock. | `color` colour (#C8D0D8), `amount` 0–1 (0.5), `scale` 1–40 (6), `speed` 0–2 (0.2) |
| `flash` | thing | The thing flashed with a colour: a hit (move its amount from the game) | `color` colour (#FFFFFF), `amount` 0–1 (0) |
| `dissolve` | thing | The thing breaking up into grains, a burning edge at the front (move its amount from 0 to 1) | `amount` 0–1 (0), `edge` 0–0.3 (0.06), `edgeColor` colour (#FF8A20), `grain` 1–32 (3), `seed` 0–100 (0) |
| `shimmer` | thing | A glint sweeping across the thing now and then: a pickup. Moves with the clock. | `color` colour (#FFFFFF), `strength` 0–1 (0.6), `width` 0.02–0.6 (0.15), `every` 0.3–10 (2) |
| `pulse` | thing | The thing glowing with a colour and fading, again and again: something live. Moves with the clock. | `color` colour (#FFFFFF), `amount` 0–1 (0.35), `speed` 0.1–8 (1) |
| `silhouette` | thing | The thing as a flat shape of one colour: behind a wall, not known yet | `color` colour (#202028), `amount` 0–1 (1) |
| `water` | ground | Water: ripples between a deep and a shallow colour, moving. Moves with the clock. | `deep` colour (#1B4F8A), `shallow` colour (#3FA7D6), `scale` 4–128 (24), `speed` 0–4 (0.6) |
| `sky` | ground | A sky from a top colour to a bottom one, with clouds drifting. Moves with the clock. | `top` colour (#3A6EA5), `bottom` colour (#BFE3FF), `clouds` 0–1 (0.4), `scale` 16–512 (96), `speed` 0–2 (0.1) |
| `stars` | ground | A starfield on black, twinkling and drifting. Moves with the clock. | `density` 0–1 (0.25), `twinkle` 0–1 (0.5), `speed` 0–2 (0.1), `color` colour (#05060C) |

Parameter types beyond `CFFloat`, `CFColor` and `CFBool`: `CFInt` (a number, taken whole), `CFWord`
(a bare word, one of the parameter's `choices`) and `CFPalette` (a palette of the file by its name,
taken as its colours). A parameter's `min`, `max`, `step`, `unit`, `label` and `choices` are for a
tool's controls (`FilterParamDef`, which is `ShaderCatalog.ShaderParamInfo`).

### Custom Filters

Game code can register custom filters via `FilterManager.registerFilter()`. Custom filters are parsed as opaque (unknown filter names are accepted) and validated at build time against registered filters.

**Registration (Haxe):**
```haxe
FilterManager.registerFilter("perlinNoise", [
    {name: "seed", type: CFFloat, defaultValue: 0.0},
    {name: "scale", type: CFFloat, defaultValue: 10.0},
    {name: "intensity", type: CFFloat, defaultValue: 0.5},
], (params) -> {
    return new PerlinNoiseFilter(params["seed"], params["scale"], params["intensity"]);
});
```

**Usage in `.manim`:**
```manim
filter: perlinNoise(42.0, 8.0, 0.6)
filter: group(perlinNoise(42.0, 12.0, 0.8), outline(1, #000000))
```

**Parameter types:** `CFFloat`, `CFColor` (hex colors), `CFBool` (true/false), `CFInt`, `CFWord`, `CFPalette` (see Shaders). Parameters support `$param` references. Arguments go by position or by name (`perlinNoise(scale: 8)`); more than the schema has is an error; missing args use defaults (or throw if no default). Filter names are case-insensitive and cannot shadow built-in filter names or the engine's shaders. A factory that returns an `EngineShaderFilter` is set in place when a `$param` changes.

**Validation:** `FilterManager.validateCustomFilters(parseResult.customFilterRefs)` checks all custom filter references against the registry. Called automatically by `MultiAnimBuilder` and `DevBridge.eval_manim`.

---

## Integration Points (`ext`)

An integration point is an element a library draws: a skeletal animation, a video, a 3D view. The library registers it under a name; a `.manim` file places it with `ext name(...)`, like any other element. It works like a custom filter: the point describes its inputs and outputs, the file sets the inputs and reads the outputs. Two ways of driving one:

- **By itself** (idle animations and the like): every input the point needs is bound to a parameter or written as a value, and `setParameter` drives it.
- **By game logic**: game code takes the element (`getExt`) and calls it through its handle (play this once, aim this bone). The file binds only what it owns.

```manim
#hero programmable(anim:[idle, walk, attack]=idle, hat:[none, hat, cape]=none, fast:bool=false) {
    #hero ext rig("chars/hero", animation: $anim, skins: ["base", $hat], speed: ?($fast) 2.0 : 1.0): 40, 80
    text(dd, $hero.out("duration"), #FFFFFF): 0, 0
    #sword bitmap(sheet("items", "sword")): $hero.point("hand_r")
}
```

**Syntax:** `ext <point>(<positional>, …, <input>: <value>, …, size: w, h)`. Positional arguments fill inputs in the point's order (the first is usually its file); none may follow one by name. A list is `[a, b]`, a map `[slot => "sword", head => "helmet"]` (all pairs or none). `size: w, h` is the box the element takes in a flow (`getSize`; from the element's own top-left when it has a box, else from its origin); it is not an input, and is written once. Without `size:` the element's own box (`ExtElement.size`) is used. Its bounds (`getBounds`: clicks, culling) are those of what it draws, not the box.

**As an element:** `#name`, `#name[$i]` in a `repeatable`, `@()`/`@else` arms, a `flow` item, and the element properties (`pos:`, `scale:`, `alpha:`, `filter:`, `tint:`, `blendMode:`). A `tint:` is given to what the element draws when that is an `h2d.Drawable`.

**Inputs:** each has a type (`float`, `int`, `bool`, `color`, `word` with its choices, `string`, `list`, `map`), as a shader's parameters do (`ShaderParamInfo`). An input with `namesOf: <output>` takes names that output lists (an animation of `animationNames`); a name the loaded file does not have is a `BuilderError` listing those it has (`ext_name`). An input bound to a `$param` is set on the element in place when the parameter changes, never rebuilt, and only when its value changed. An input the file does not bind is never written by the programmable, so game code may set it; the last write stands. A file input (one the point reads a file through) and `size:` are fixed when built: a `$param` in them is untracked. A colour input takes a colour by name too (`color: red`). In a `@switch` arm the inputs are set in place as well, the arm not built again, when the parameter is used by nothing else in the arm. An iteration of a `repeatable` whose count comes from a parameter is built again when a parameter its body uses changes, the element with it (the old one's `dispose()` called).

**Outputs:** a settled output (one that changes only when an input does: the animation names, the duration, a point on the first frame) can be read in an expression: `$hero.out("duration")` (a number or text), `$hero.point("hand_r")` as a position (where the element draws it, its position, scale and rotation applied). Expressions that read one are worked out again when an input bound to a parameter changes, when another arm of the element (`@()`, `@switch`) is shown, or when a parameter moves it (its `pos:`, `scale:`, `rotate:`: a point is where it draws it), after the element's own inputs were written; of several arms the one drawn is read, of `#hero[$i]` the first iteration. A number output in arithmetic follows the place it is written in: where a whole number is wanted (`text(f, $hero.out("duration") * $k, …)`) the result is worked out as a float and truncated once; in `'${…}'` it stays a float. A size output as text is `w x h`. An output that is no number (a list of names, a size, text that is no number) where a number is wanted is a `BuilderError` (`not_a_number`), never 0; in `'${…}'` its text is taken, as text beside a number is. A live output (it changes on its own as the element plays) is game code's, read through the handle; in an expression it is an error (`ext_output`).

**Errors:** an unknown input, too many positional arguments, an input given twice (by position and by name), a value of the wrong shape or type (a map input takes pairs, or `[]`), or a word not among its choices is a parse error when the point is described at compile time, and a `BuilderError` (`ext_input`) at build otherwise; `size:` twice is a parse error always. A file parses with no library installed. An element's own error (`ExtContext.error`) carries the `ext` it is written at, so a dev build reports file, line and column as for any `BuilderError`.

**Not installed:** by default building an `ext` whose point is not installed throws a `BuilderError` (`ext_not_installed`) naming its library and the `install()` to call. With `Extensions.whenMissing = Box` (or `-D multianim_ext_box`: a playground, a check build) it draws a marked box of its `size:` (32x32 without one).

**Haxe side:**

| API | Description |
|-----|-------------|
| `Extensions.register({info, create})` | Installs a point: `info` its `ExtPointInfo`, `create(args, ctx)` makes its `ExtElement`. A library's `install()` calls it |
| `ExtCatalog.describe(info)` | Describes a point without Heaps, for the parser's checks: a library's `--macro …describe()` in its `extraParams.hxml`. An input named `size` (every `ext` has `size: w, h`) and a palette input are refused |
| `ExtPointInfo` | `name`, `says`, `library`, `install`, `handle` (its handle's type), `files`, `inputs`, `outputs` (`name`, `type`: an `ExtOutputType`, `OutFloat`/`OutInt`/`OutBool`/`OutString`/`OutNames`/`OutSize`/`OutPoint`; `settled`, `says`), `events`, `licence` |
| `ExtElement` | `object`, `handle`, `size`, `set(input, value)`, `out(name)`, `point(name)`, `advance(dt)`, `dispose()` |
| `ExtContext` | What `create` gets: `loader` (its `libraryCache`), `pointName`, `file`, `line`, `node` (the builder's; null from generated code), `seconds()`, `error(msg)` |
| `result.getExt(name)` / `getExtByIndex(name, i, ?j)` | The element of `#name` / `#name[$i]` / `#name[$x, $y]` (builder and codegen); of several arms the one drawn, in a `@switch` arm or an iteration built at run time too, and of a name with sites of both kinds |
| `instance.extHandle_<name>()` | Codegen: the handle, typed as the point's `handle` |
| `Extensions.advance(dt)` | Advances every element in a scene, once, whatever another does meanwhile (one that leaves the scene or is disposed during it is skipped). Every `ScreenManager.update` calls it, for all elements and not its own screens' alone: a game with no `ScreenManager` calls it each frame, and two managers updated in one frame advance every element twice |
| `Extensions.disposeUnder(object)` | `dispose()` for every element under `object`: for game code that throws a built result away for good |

**When `dispose()` is called:** the engine calls it, once, where it knows the element will not be shown again: a `@switch` arm or an iteration built again, and an element refused right after it was made (`ext_name`). A result that is only dropped (removed from the scene and forgotten) is not walked, so an element frees what the GPU holds for it when its object leaves the scene (`onRemove`) and makes it again when it comes back, as Heaps objects do; `dispose()` is for the rest (listeners, caches). A write to a disposed element does nothing. A `set` that throws is not remembered as written: the same value is given again on the next change.

Codegen (`@:manim`) needs the point described at compile time. `ManimNeeds` lists the points a file places (`exts`) and the files their file inputs name (`extFiles`).

---

## Blend Modes

`none`, `alpha`, `add`, `alphaAdd`, `softAdd`, `multiply`, `alphaMultiply`, `erase`, `screen`, `sub`, `max`, `min`

---

## Color Formats

Two conventions coexist. **CSS `#` forms** assume opacity (3/6 hex digits bake `0xFF` alpha). **Heaps `0x` forms** are the internal AARRGGBB representation and are preserved **verbatim** — the top byte IS alpha. If you write `0xFF0000`, that's transparent red (alpha = 0), not opaque red.

Every integer literal is a 32-bit number, the same on every target: `0x` and up to 8 hex digits is its bits (`0xFFFF0000` is -65536 on JS as on HashLink), a decimal is -2147483648 to 2147483647, and anything longer or larger is a parse error.

| Format | Example | Stored as | Notes |
|--------|---------|-----------|-------|
| `#RGB` | `#f00` | `0xFFFF0000` | CSS shorthand, expanded to `#RRGGBB` then baked opaque |
| `#RRGGBB` | `#FF0000` | `0xFFFF0000` | CSS RGB, baked opaque |
| `#RRGGBBAA` | `#FF000080` | `0x80FF0000` | CSS RGBA, alpha last — converted to Heaps AARRGGBB |
| `0xAARRGGBB` | `0xFFFF0000` | `0xFFFF0000` | Heaps literal, preserved exactly — alpha first |
| `0xRRGGBB` | `0xFF0000` | `0x00FF0000` | Heaps literal with top byte 0 — **transparent** red |
| Named | `red` | `0xFFFF0000` | Baked opaque at parser (except `transparent`) |

Every digit of a `#` or `0x` colour is a hex digit: `#FFFFOO` (letter O) is a parse error naming the digit, not another colour.

**Rule of thumb:** use `#RRGGBB` for opaque colors, `#RRGGBBAA` for CSS-style with alpha, and reserve `0x...` for cases where you're thinking in Heaps AARRGGBB and want byte-exact control (including fully transparent values).

### Runtime Color Semantics (Strict-D)

Color values are plain `Int`s in Heaps `0xAARRGGBB` form at every API boundary. **Nothing in the runtime rewrites alpha** — not `setColor(v)`, not `setParameter("c", v)`, not `createFrom({c: v})`, not hot-reload. If you want opaque red at runtime, pass `0xFFFF0000`. If you pass `0xFF0000`, you get transparent red; if you pass `0`, you get fully transparent.

**Drawn as written.** The alpha byte is drawn by everything a `.manim` colours, the same in the builder and codegen: `generated(color(…))` (and its default, opaque red), every `graphics()` fill and line, and `text`/`richText` (the top byte becomes the text's `color.w`, apart from an element's `alpha:`). A colour taken down to alpha 0 by `setParameter` draws nothing, and up again draws opaque. So a `:color` parameter fed from game code needs `0xFFRRGGBB` (or `ColorUtils.rgb`) to be seen.

**Game code's helpers** keep reading a zero top byte as opaque, for Haxe callers that pass bare `0xRRGGBB`: `bh.base.HeapsUtils.solidTile(color, w, h)` / `solidBitmap(color, w, h)`, and `TileHelper.generatedRect` / `generatedRectColor(w, h, 0xRRGGBB)` (`TileHelper.gameColor`). For fully transparent there, call `h2d.Tile.fromColor` directly with an explicit alpha argument. `HeapsUtils.colorTile(color, w, h)` is the strict tile `.manim` draws, `HeapsUtils.alphaOf(color)` the top byte as 0..1, `HeapsUtils.setTextColor(text, color)` a text's colour with its alpha.

### `ColorUtils` Helpers (Haxe-side)

`bh.base.ColorUtils` provides inline helpers for constructing ARGB ints from game code, so callers don't have to hand-write `0xFF000000 | rgb`:

| Helper | Example | Returns |
|--------|---------|---------|
| `rgb(rgb:Int)` | `ColorUtils.rgb(0x55AA88)` | `0xFF55AA88` (opaque; any input α byte discarded) |
| `rgba(rgb:Int, alpha:Float)` | `ColorUtils.rgba(0x55AA88, 0.5)` | `0x8055AA88` (alpha clamped 0..1, rounded to nearest byte) |
| `withAlpha(argb:Int, alpha:Float)` | `ColorUtils.withAlpha(0xFF55AA88, 0.3)` | `0x4D55AA88` (swap α byte on an existing ARGB) |
| `getAlpha(color:Int)` | `ColorUtils.getAlpha(0x8055AA88)` | `~0.502` (α byte as 0..1 float) |
| `getRgb(color:Int)` | `ColorUtils.getRgb(0xFF55AA88)` | `0x55AA88` (bottom 24 bits) |

Intended for the `extraParams` / `setParameter` boundary where Haxe ints enter the builder/codegen — nothing rewrites alpha behind your back, so `setParameter("tint", 0x55AA88)` is silently invisible under strict-D unless you wrap it in `ColorUtils.rgb(...)`. Parser literal `#RRGGBB` semantics are unchanged.

This means `@switch` arms match against already-baked values:
```manim
#widget programmable(tint:color=#FFFFFF) {
  @switch(tint) {
    #FF0000: bitmap(...);  // matches 0xFFFF0000
    #00000000: bitmap(...); // matches 0 / 0x00000000 (fully transparent)
    #000000: bitmap(...);  // matches 0xFF000000 (opaque black)
  }
}
```
`widget.setTint(0)` lands on the `#00000000` arm. `widget.setTint(0xFF000000)` lands on `#000000`. The two are now distinguishable — previously, 0-alpha inputs were silently clobbered to opaque black on the way into the field.

### Named Colors

**Basic (CSS):** `transparent`, `white`, `silver`, `lightgray`, `gray`, `darkgray`, `black`, `maroon`, `red`, `crimson`, `orange`, `coral`, `tomato`, `gold`, `yellow`, `wheat`, `olive`, `green`, `lime`, `forestgreen`, `teal`, `cyan`, `aqua`, `skyblue`, `blue`, `navy`, `indigo`, `purple`, `fuchsia`, `pink`, `brown`, `slate`

`transparent` = fully transparent (alpha 0). All other named colors are fully opaque.

### Settings Color Type

Use `:color` type annotation for explicit color semantics in settings:
```
fontColor:color => red
fontColor:color => #FF0000
fontColor:color => #FF000080
```

Untyped settings also accept `#hex` and `0xhex` values:
```
fontColor => #FF0000       // → 0xFFFF0000 (opaque red)
fontColor => 0xFFFF0000    // → 0xFFFF0000 (opaque red, explicit)
fontColor => 0xFF0000      // → 0x00FF0000 (transparent red — usually a bug)
```

Read color settings with `BuilderResolvedSettings.getColorOrDefault(key, default)` / `getColorOrException(key)` — `getIntOr*` and `getFloatOr*` throw on a `:color` setting (the previous int/float fallthrough silently masked type mismatches). `int` settings can still be read with `getColorOr*` (e.g. for raw `0xAARRGGBB` written as `:int`).

---

## Palette Types

| Type | Description |
|------|-------------|
| `palette { colors... }` | Indexed color list |
| `palette(2d: width) { colors... }` | 2D color grid (`width` colors per row; the colors must fill whole rows) |
| `palette(file: "image.png")` | Colors from image file |

Access: `palette(name, index)` or `palette(name, x, y)` for 2D. A palette of an imported file is reached the same way with `external(alias)` first: `palette(external(alias), name, index)` (or `…, x, y)`); `external` is not a declaration form.

---

## Cursors

```manim
#cursors cursor {
  pointer: sheet("ui", "hand"), hot: 3, 1    // a name, a tile source, the pixel that clicks (0, 0 when left out)
  sword:   file("sword.png")
}
```

Root node, needs a `#name`; one entry a line or `;`-separated; a name twice is an error. `ScreenManager.buildFromResource` registers every entry with `CursorManager` (`builder.registerCursors()`), so `cursor => "sword"`, `cursor.hover`, `cursor.disabled` and `CursorManager.getCursor("sword")` find it; `builder.buildCursors(name)` gives a block's cursors without registering. A cursor name is one cursor for the whole game: the same file registering it again (a reload) replaces its own and unregisters those it has no more (an OS cursor's name is the OS cursor again), another file (an import, the importer, any file loaded) or code registering a taken name is a `BuilderError` naming both (code `name_taken`); an OS cursor's name may be taken once. From code: `CursorManager.registerTileCursor(name, tile, hotX, hotY, ?source)`, `registerCursor(name, cursor, ?source)` (a taken name throws until `unregisterCursor(name)`, which gives an OS cursor's name the OS cursor back), `clashOf(name, ?source)`, `unregisterDroppedBy(source, keep)`, `getTileCursor(name)`, `getRegisteredCursorNames()`; DevBridge `list_cursors`.

---

## Sounds

```manim
#fx sounds {
  bus: sfx                               // what every sound of the block plays on unless it names its own
  param surface: [stone, grass]          // a labelled parameter variants are chosen by
  coin { file: "sound/coin.wav", bus: ui }
  hit  { files: ["sound/hit_1.wav", "sound/hit_2.wav"], pick: shuffle, volume: -5db..-1db, pitch: -5%..5%,
         voices: 4, steal: oldest, cooldown: 30ms, priority: high, fade: in 0ms out 100ms }
  step @(surface => stone) { file: "sound/step_stone.wav" }   // a variant; the one without @() is the default
  step { file: "sound/step.wav" }
  explosion {
    voices: 2
    layer boom   { files: ["sound/boom_1.wav", "sound/boom_2.wav"] }
    layer debris { file: "sound/debris.wav", delay: 40..120ms, chance: 70% }
  }
  hum { file: "sound/hum.wav", loop: yes }                     // round and round until stopped
  engine {                                                      // a held sound: start, sustain, release
    voices: 4, fade: out 200ms
    layer start { file: "sound/engine_start.wav" }
    layer hum   { file: "sound/engine_hum.wav", loop: yes, delay: 300ms }
    layer stop  { file: "sound/engine_off.wav", on: stop }     // played as the sound is stopped
  }
}
```

Root node, needs a `#name`; its sounds are `name.sound`. `ScreenManager.buildFromResource` takes every block as a bank of `screenManager.audio` (`audio.addBanks(builder)`; `buildSounds(name)`, `soundBlockNames()`). From code: `audio.play("fx.hit")` (null when dropped: cooldown, `steal: none`, no variant), `audio.stop(name, ?fade)`, `audio.stopAll()`, `audio.soundNames()`; `audio.backend = new LogBackend()` for a log instead of sound. A play is a `SoundInstance`: `stop(?fade)` (its `on: stop` layers start, `isReleasing()` while they play; its voice is free from then), `setPitch(rate)` and `setVolume(gain, ?fade)` over the rolled values while it plays (an engine by its revs and throttle), `setPan(pan, ?fade)` (-1 left to 1 right, held there; the fade stepped by `audio.update`; `pan`, `pannable`), `isAlive()`. A bank's parameters are its own: `audio.set("surface", "grass")` sets every bank that has the label (the others keep theirs; a label no bank has is an error), `audio.set("fx.surface", "grass")` one bank's; `audio.get("fx.surface")`, `get("surface")` (null while the banks differ), `parameters()` (by full name). A block name is one bank for the whole game: the same file taking it again (a reload) cuts its plays, stop layers and all, and keeps the parameter values the game set; another file's block of a taken name, or `addBank` from code, is an error naming both (a `music` block the same; `removeBank(name)` / `removeMusic(name)` frees a name); a file taken again drops the blocks it has no more. `audio.playAmbience("amb.hum", ?fade)` holds one sound beside the music (the one playing stops, the same one plays on), `stopAmbience(?fade)`, `ambiencePlaying`.

| Key | On | Description |
|-----|----|-------------|
| `bus:` | block, sound | The bus it plays on |
| `param name: [a, b]` | block | A labelled parameter; a sound's `@(name => a)` picks a variant by it |
| `file:` / `files: [...]` | sound, layer | Its files; `pick: random` (default), `shuffle` (each once before any again), `turn` (in order) |
| `volume:` | sound, layer | `-3db`, or `-5db..-1db` rolled per play |
| `pitch:` | sound, layer | `-5%..5%` a shift, `1.2` a rate, either as a range |
| `voices:` | sound | Plays of it at once; `steal: oldest` (default), `quietest`, `none` (the new one dropped) |
| `cooldown:` | sound | Least time between plays, `30ms` / `0.5s` (bare is ms) |
| `priority:` | sound | `low`, `normal`, `high`: which go silent first past 16 sources |
| `pan:` | sound | Where it is heard, `-1` wholly left to `1` wholly right, or `-0.3..0.3` rolled once a play; any `pan:` (`pan: 0` too) makes the sound **pannable**: played mono so every backend can place it, and `setPan` heard on HashLink as in a page. A sound without one is panned by `setPan` in a page (WebAudio pans any file) and on HashLink only when its files are mono |
| `fade:` | sound | `in <time>` and/or `out <time>` |
| `layer name { }` | sound | Files played together, in place of the sound's own; `delay: 40..120ms`, `chance: 70%` |
| `loop:` | sound, layer | `yes`: plays round and round until the sound is stopped (a file made to loop; one file of `files:` is picked and looped). `voices:` is then how many sources hum at once |
| `on:` | layer | `stop`: played as the sound is stopped (a cut-off, a spin-down), not as it starts; `start` is the default. Never loops; a sound needs at least one layer that starts |

### Mix

```manim
#main mix {
  bus music
  bus sfx { voices: 24 }                 // how many of its plays are heard at once (none: no limit; pannable plays counted apart)
  vca Effects: sfx, ui                   // one volume over several buses: audio.setVca("Effects", 0.6)
  snapshot paused { sfx: pause, music: -6db lowpass 0.3, fade: 200ms }   // audio.snapshot("paused", true)
  snapshot slow   { sfx: pitch clock }
}
```

Root node, needs a `#name`, one per game. A snapshot's bus takes `pause`, a level in dB, `lowpass <0..1>` (the share of highs kept) and `pitch clock`, together; `fade:` how long its levels take. The snapshots on are summed (dB added, the lowest low-pass, paused if any). `paused` goes on with `screenManager.clock.paused` (without it every bus pauses); the clock's `scale` pitches `pitch clock` buses. From code: `setVca`, `getVca`, `snapshot(name, on)`, `isSnapshotOn`, `busState(bus)`; `builder.buildMix(name)`, `mixBlockNames()`.

### Music

```manim
#music music {
  bus: music                                              // the bus the tracks play on (music unless given)
  track title { file: "music/title.mp3", loop: yes }     // name.track; loop: yes unless given
  track play  { file: "music/play.mp3" }
  track twist { file: "music/twist.mp3", loopFrom: 18.04s }  // every repeat from 18.04 s, past the intro
}
```

Root node, needs a `#name`. One track at a time: `audio.playMusic("music.title", ?crossfade)` (half a second unless given; the same track plays on), `stopMusic(?fade)`, `toggleMusic(name, ?crossfade)` (plays it, or stops the music when it is the one heard), `isMusicPlaying(?name)`, `musicPlaying`, `trackNames()`; `builder.buildMusic(name)`, `musicBlockNames()`.

`loopFrom: <time>` (`18.04s`, `500ms`; a bare number is milliseconds, as a sound's times): the first play is the whole file, its intro too, and every repeat starts that far into it, with no gap at the seam (the backend plays the file, then, joined to it, the file from that point, round and round: `HeapsBackend` queues a `bh.audio.LoopFromData` on the channel; an MP3 with its LAME tag stays gapless as request 22 plays it). Only on a track that loops; one time, not a range, given once. `VoiceStart.loopFrom` is what a backend is told; the log's play line has it (`loopFrom`), and the history's music line says `repeats from …s`.

### Sound with no code

| Where | Key | Description |
|-------|-----|-------------|
| a widget's `settings { }` or an interactive's metadata | `sound.<key> => "block.sound"` or `none` | What the event plays instead of `ui.<key>`; keys `hover`, `click`, `toggle`, `change`, `open`, `close` |
| a widget's `settings { }` or an interactive's metadata | `music.click => "block.track"` or `none` | A jukebox's key: a click plays that track of a `music` block as `playMusic` does (crossfading from the one playing), and a click while that track is heard stops the music (`audio.toggleMusic(name)`). The key's click plays no `ui.click`, only a `sound.click` of its own if it says one; the screen still hears the click. A key with a status (`autoStatus => "status"`, or `bind => "status"` for a helper of the game's) shows `pressed` while its track is heard, whoever started it, and is let go as the music stops, the track ends or another track takes over (as its crossfade starts); every `UIRichInteractiveHelper` on the screen shows a held key `pressed` (`screen.isKeyHeld(id)`, `UIHeldKeys`) |
| a screen's programmable `settings { }` | `music => "block.track"` or `none` | The screen's music, crossfaded to as it comes up (the first programmable added to the screen that says it) |
| a screen's programmable `settings { }` | `ambience => "block.sound"` or `none` | The screen's ambience, a looping sound held beside the music: started as the screen comes up, stopped as a screen naming another or `none` comes up; a screen naming the same one keeps it, one that says nothing keeps what plays (`screen.screenAmbience`) |
| an `.anim` file | `sounds { event: "block.sound" }` | The sound each event plays, by the state machine |
| an `.anim` file | `sounds { hold animation: "block.sound" }` | A sound held while that animation plays in the scene: started as it starts (or as the sprite comes into the scene), stopped as another starts or the sprite leaves the scene (`animSM.heldSound` to drive it) |

Without a `#ui sounds { }` block the widgets are silent; one that defines `hover`, `click`, `toggle`, `change`, `open`, `close` plays them for every widget, and `click` for every click of an `interactive()` the screen registered (`addInteractives`: a screen's own, a panel's, a card hand's cards; their hover is silent) unless its metadata says `sound.click => none`. DevBridge: `audio_state`, `audio_log`, `audio_set`, the `audio` event.

**Typed names:** `@:build(bh.audio.AudioNames.build("res/audio.manim")) class Sfx {}` gives `Sfx.FX_HIT` (`"fx.hit"`), `Sfx.MUSIC_TITLE`, `Sfx.BUS_SFX`, `Sfx.VCA_MUSIC`, `Sfx.SNAPSHOT_DIALOG`, `Sfx.PARAM_SURFACE` from the file at compile time. Hot reload takes a file's blocks again as it reloads; the mix keeps its VCA levels and the snapshots on that it still has, and the screens' audio is applied again (a `dialog` snapshot the reload adds goes on under an open dialog).

---

## Autotile

`#name autotile { ... }` (root level). Build terrain with `builder.buildAutotile(name, grid, ?where, x0 = 0, y0 = 0)` (`grid[y][x]`, non-zero = terrain; `where` the positions drawn, in the format's own; `x0`, `y0` the cell `grid[0][0]` stands for, so a tile map draws one chunk of itself from grids over that chunk alone); single tiles with `builder.getAutotileTile(name, index, x, y)` or `generated(autotile(name, index))`; `builder.getAutotileRotation(name, index, x, y)` says the quarter turns (0–3) a turned mapping gives the tile a position draws. `generated(autotile(name, index))` (and `getAutotileTile`) draws a mapping's `flipX`/`flipY` and `rot180` (both flips, in its frame) and a quarter turn (`rot90`, `rot270`: a tile of the autotile's page of turned sources, each source drawn on it once turned clockwise and flipped for the other quarter turns, so they share one texture), as a tile map draws them; in a `tileGroup`, its source turned in the group's vertices (no page). A quarter turn needs a square frame (`autotile_turn`) and the square grid: not in a `hex64` mapping (parse error), not in a tile map off the square grid (`tilemap_grid`); flips and `rot180` on any grid. `autotileTileAt(name, index, x, y)` is the piece a tile map draws tile by tile (flips and a half turn in it), `autotileTurnAt` its quarter turn (0, 1 or 3), `autotileTurnsAQuarter(name)` whether any piece is turned a quarter.

| Property | Description |
|----------|-------------|
| `format` | `corner` (16 tiles, dual grid: one tile per grid corner, index `NW 1 + NE 2 + SW 4 + SE 8`, 0 never drawn), `blob47` (47 tiles, one per cell, 8 neighbours), `cross` (13 tiles, one per cell), `hex64` (64 tiles, one per hex, its 6 neighbours from the top clockwise, bit d for direction d), `connect16` (16 tiles, one per cell, a line joining its 4 neighbours of the same terrain: index `N 1 + E 2 + S 4 + W 8`, 0 the lone piece, 15 the crossing; roads, rails, rivers, pipes; on the isometric grid the diamond's four edges, the grid's N, E, S, W; no hex form) |
| `tileSize` | Tile size in pixels |
| source (exactly one) | `file: "img.png"` (tiles of `region:`, row-major), `sheet: "atlas", prefix: "p"` (atlas tile `p<j>`), `sheet: "atlas", name: "n"` (frame `j` of atlas tile `n`, by `index:` from 0), `tiles: <src> <src> ...` (listed tile sources), `demo: edgeColor, fillColor` (generated placeholders) |
| `region` | `[x, y, w, h]`, `file:` source only; must fit the image and be whole tiles. Default: whole image |
| `mapping` | Autotile index -> source index: `[a, b, ...]` (position = index) or `[i:j, ...]`; several for one index, `[15: 7 \| 8 \| 9]`, drawn by turns per position (the same every time; a source given twice is drawn twice as often); a source turned, `[1: 4 flipX rot90]` (`flipX`, `flipY`, one of `rot90`/`rot180`/`rot270`, clockwise). Keys validated per format; duplicates rejected; not allowed with `demo:` |
| `margin`, `spacing` | `file:` source only: pixels from the region's edge to its first tile, and between tiles; the region must hold whole tiles that way |
| `rpgmaker`, `block` | `rpgmaker: floor \| wall \| waterfall` with `block: x, y` (tiles, default `0, 0`): the `file:` (or `sheet:` + `name:` picture) is an RPG Maker MV/MZ / VX Ace sheet, the block there (floor 2x3 tiles, wall 2x2, waterfall 2x1) assembled quarter by quarter into the 47 blob tiles once, when first asked for. Needs `format: blob47` and an even `tileSize`; no `mapping:`, `region:`, `margin:` or `spacing:` (parse errors); a block past the sheet `autotile_region`. Animated water: one autotile a frame block, an animated terrain. Mind each pack's licence (RPG Maker's own art is for RPG Maker games only) — see manim.md, RPG Maker autotiles |
| `allowPartialMapping` | Any format: unmapped indices draw the closest mapped tile instead of a build error. `cross`: fewest borders and notches changed, then fewer of them, then the middle, N and S edges, W and E edges, outer, inner corners (a missing inner corner draws the middle, an outer one the N or S edge beside it). `corner`: fewest corners changed, then more terrain (a missing diagonal 6 draws 7, 9 draws 11: the cells joined); never 0. `connect16`: the most of the cell's sides kept, then the fewest added, then straight over a turn (a lone cell: the first end, or a straight piece; a missing end: the straight piece through it; a crossing: a T). `hex64`: fewest sides changed, more of them first, then 63, then 0. `blob47`: the same arms with the diagonals nearest, then fewer arms, then the full tile (46) and the lone one (0), then any mapped tile by arms added or taken away. A lone cell of a set of the 15 cardinal pieces (a one-tile path, wall, river) takes its first mapped end: N (1), E (2), S (5), W (13) |
| `sides` | `hex64` only: the side each bit of the sheet's index stands for, bit 0 first: `sides: e, se, sw, w, nw, ne` (a Godot pointy sheet), `sides: se, s, sw, nw, n, ne` (flat). `e`/`w` name a pointy hex, `n`/`s` a flat one; a tile map on the other kind is `tilemap_grid`. A `mapping:` beside it is keyed by the sheet's index. Parse errors: on another format or a `demo:`, a side twice, pointy and flat names together |
| `facing` | `hex64` only: `same` (default; a bit set where that neighbour is the same terrain) or `other` (where it is another: a shore drawn on land by its water sides) |

Every index must resolve to a tile (build-time `BuilderError` codes `autotile_missing_tile`, `autotile_index`, `autotile_region`), except corner index 0 and a set with `allowPartialMapping`. Removed: `depth:` / `buildAutotileElevation`, `sheet: ..., region: [...]` (use `file:` + `region:`).

---

## Tilesets and Tile Maps

`#name tileset { … }`, `#name tilemap { … }` (root level); `tilemap(name)` or `tilemap(external(file), name)` places one. `builder.buildTilemap(name)` returns a `bh.base.TileMap`. A tutorial, from a sheet to a playable map: [tilemaps.md](tilemaps.md).

`tilemap(fill(tileset, terrain: $t, cols: $c, rows: $r))` or `tilemap(fill(external(file), tileset, terrain: …, cols: …, rows: …))` places a map made there, of a tileset of this file or an import: `cols` by `rows` cells of one terrain in a ring of `none`, (cols + 2) by (rows + 2) cells, so every autotile format's edges are drawn as a written map's are; all level 0, no layers, decor or marks. Placed as `tilemap(name)` is: its cell (0, 0) (the ring's corner) at the element's position, the terrain a cell in. `terrain` is a string, `cols` and `rows` integers, each a literal or an expression over parameters and `@final`s; the three are given once each, in any order. A change of a parameter they use (through a `@final` too) makes it again in place (the same `TileMap`), in an incremental build and in a codegen instance, as a `staticRef` is built again: loop variables are fixed, and in a `repeatable` whose count is a parameter such a change builds the repeatable again. Errors: a literal `cols`/`rows` below 1 and a missing or repeated argument when parsed; a terrain the tileset has not (`tilemap_terrain`, naming its terrains), a side below 1 (`tilemap_size`), a tileset not found (`missing_ref`) when built, each message beginning `tilemap(fill(…))`. `builder.buildTilemapFill(tileset, terrain, cols, rows, ?tilesetImport)` and `builder.refillTilemap(map, terrain, cols, rows)` are the same from code (`refillTilemap` of a map no fill made: `tilemap_fill`). A fill's `sourceDef.fill` is true; a hot reload of its file makes it again, of its terrain and size, from the tileset as it is then.

`builder.buildTilemapRows(tileset, legend, rows, ?tilesetImport)` makes a map from rows code works out (a generated world): one character a cell, `legend` what each stands for as a written map's (`"." => "grass"`, `" " => "none"`, `"=" => "water + boardwalk"`). Flat, no layers, decor or marks. Errors: no rows or rows of different lengths (`tilemap_size`), a character not in the legend (`tilemap_legend`), a terrain the tileset has not (`tilemap_terrain`). Its `sourceDef.rows` is true; a hot reload makes it again of the same rows from the tileset as it is then, dropping changes made since, as a fill's.

`builder.buildTilemapAs(name, rows, ?levels)` makes the written map `#name tilemap` again of rows code works out, of any size: its tilesets (all of them), legend, levels legend and layers with their rules, sheets, offsets and parallax are the written map's; its terrain rows are `rows` and its levels `levels` (one character a cell, a digit or a character of the levels legend; left out, flat). Each layer's rows become spaces the new size (a layer `on: corners` a row and a column more), so the rules place their cells; a cell written in a layer, a corner layer's posts, the marks and the decor are not kept (`setCell`/`setCornerCell` afterwards put a cell or a post). Errors, said at the written map: no rows, rows or levels of different lengths or sizes (`tilemap_size`), a character not in the legend or a level that is none (`tilemap_legend`), and what a written map of those rows would get. Its `sourceDef.rows` is true and `sourceDef.madeAs` the written map's definition; a hot reload reads the written map again as the file has it then (tilesets, legends, layers, rules) and makes the map again of the same rows, dropping changes made since; rows the reloaded map cannot take (a character its legend has no more, the map gone) fail the reload and leave the map as it was. A map its own builder reads again (a screen loaded again) is left as it is.

| Tileset | Description |
|---------|-------------|
| `tileSize: n`, `atlas: "sheet"`, `edge: autotile` | Cell size; the sheet named cells come from; the outline of every higher level, drawn along its rim (needed with rises on the square grid) |
| `grid: orthogonal, w, h` \| `isometric, w, h` \| `hex, w, h, pointy\|flat, odd\|even[, side]` | The grid the tiles are laid on, in place of `tileSize` (`bh.base.TileGrid`); a hex's `side` is the length of its sides across the push, half the box when unsaid. A hex tileset's autotiles (terrains, transitions, edges, platforms, cells) are all `hex64`: the other formats read a square cell's neighbours (`tilemap_grid`) |
| `tileOffset: x, y`, `lift: n` | Pixels every frame is moved after it is put on its cell, on every grid (the square one's autotiles, terrains, edges, sides and layer cells alike: `tileOffset: 0, -16` lays a 16x32 wall frame with its face on its cell and its cap on the cell behind); on the square grid a cell or object among the actors sorts at the bottom of its picture as drawn or of the cells it stands on, whichever is lower (a frame lifted by the offset still stands on its row); isometric and hex: pixels a level raises a cell (half the cell's height when unsaid) |
| `edge <terrain>: autotile` | The outline where that terrain is on top, in place of `edge` |
| `levelBlock: w, h` (square grid) | Levels are whole blocks of w x h cells, on multiples of the block from the map's top left: a map's levels rows go in whole blocks (its ground cells; a ramp's, cut's or bridge's aside), else `tilemap_level_block` naming the block; `setLevel` changes the whole block a cell is in, cut short at the map's sides (`levelBlockOf(x, y)`, `levelBlockW`/`levelBlockH`). For an edge whose pieces cannot draw a ledge or a step narrower than that (a cross set's 13 have none one cell wide; one whose sides are thick slopes needs 3). Parse errors: below 1, `1, 1`, twice, off the square grid |
| `terrain name { autotile: a[, b…] duration: ms \| cells: "name"; draw: ground\|sorted metadata {…} }` | Drawn in order, bottom first, each under the ones after it; several autotiles = animated; `cells` = variants by position |
| `terrain name { … rim: t }` | On a raised level's rim (a cell of the ground at its level with a lower one, or the map's edge, among its 8, a hex's 6; no platform, no ramp) the terrain is drawn as `t`: its tiles, its level's edge and sides, metadata and collision are `t`'s there, worked out again as levels and terrains change. For a cliff whose top is drawn for one terrain (dirt or water painted up to a plateau's edge is grass on its rim). `terrainAt` says the row's terrain, `drawnTerrainAt` the drawn one, `onLevelRim(x, y)`. Parse errors: on an overlay, naming itself, a terrain the tileset has not, an overlay, one with a `rim:` of its own, twice |
| `terrain name { autotile: a  over: true  joins: b[, c…] }` | An overlay (a boardwalk, a giant mushroom): no cell's ground, drawn over its own cells alone, on their ground; a map's legend puts it after the ground (`"=": water + boardwalk`), on no ground alone (`"b": boardwalk` or `none + boardwalk`). Nothing is drawn under it but that ground: it is never counted as a ground terrain. Its autotile reads its own cells and those of the overlays it `joins` (no edge toward them; still drawn on its own cells alone; with the corner format a corner's tile covers the joined cell's quarter as a ground's would). Several on a cell are drawn in the tileset's order, whatever the legend's. After the ground terrains and their transitions, before the levels' edges; off the square grid right after its cell's ground, lifted with it. Its metadata over the ground's (`metadataAt`); `overlaysAt(x, y)`. `cells:`, animated and `draw: sorted` work as on a ground terrain. Parse errors: a ground terrain after an overlay, more than 30 overlays, an overlay in a `transition` (`from`, `to`, `ignore:`), an `edge x:` or a `rise n x`, `joins:` on a ground terrain, naming itself or anything but another overlay, `joins:` twice, a `+` in a terrain's name |
| `terrain name { autotile: a  mouth: b[, c…] }` | Hex grid, a hex64 line (a river): a cell of it with at most one neighbour of its own, beside cells whose ground is `b` or `c`, takes one side more, toward them: of those sides the one most nearly opposite its own neighbour (any, with none), the first from the top clockwise on a tie. A river's end opens into the lake, not a spring pool. Parse errors: off the hex grid, a terrain the tileset has not, itself, an overlay, on a `cells:` terrain, `mouth:` twice; `tilemap_grid` when its autotile is not hex64 |
| `terrain name { … draw: sorted }` | Square grid: drawn among the actors instead of on the ground (`draw: ground`, the default). Each row of a chunk's tiles (its own, its transitions', an animated one's frames) is one object among them, sorted by the bottom of its cells less half a pixel (a corner format's row: the bottom of its corners' tiles): an actor whose feet are in the row or above it is drawn before it, so a tall wall frame hides its lower body; one on the row's bottom line or below, after. Every sorted terrain of a row is in that one object, bottom first; a `draw: sorted` layer cell on the row is drawn after it. Parse errors: off the square grid (`off the square grid the ground is drawn back to front already`), a ground terrain after a sorted one, a `draw:` other than `ground` or `sorted`. With no actors it draws as it would on the ground |
| `transition a, b { autotile: x[, y…] }` | Where `b` meets `a` (a terrain below it, or `none`: the map's edge too) and nothing else, drawn over `b`'s own autotile, indexed over `b`'s own mask; one a frame when `b` is animated. A `b` drawn from `cells:` takes one autotile, drawn over its frames on its own cells (a shore on whole-hex land: a hex64 with `facing: other`). On `b`'s side of the line, so a terrain whose edge is drawn on the ground around it (a sunken floor's rim on the dirt) is that ground's transition from it: the floor a terrain under the dirt, `transition floor, dirt { autotile: rim }` |
| `transition a, b { autotile: x  ignore: c[, d…] }` | The terrains named count as `b` for this transition: a cell of `b` (or above) that touches `a` and them still meets `a`, and its autotile is indexed over `b`'s mask with their cells in it, so no edge faces them (a band of shallows one cell wide between land and the sea: `transition land, shallows { autotile: coast  ignore: sea }`). A corner of the corner format still needs a cell of `b` or above about it. Each a terrain below `b`, not `a` or `b`; or `none` (`a` not `none`): the map's edge and its cells of no terrain count as `b` too, so a cell beside `a` and the edge still meets `a` and its edge faces `a` alone (the mask a position wider than the map, the edge in it as `b`'s). Parse errors at the name (`tileset has no terrain`, `is drawn over`, `is the transition's own terrain`, `is the terrain the edge is drawn toward`, `names … twice`, `ignore: is given twice`). Without `ignore: none` the map's edge counts as `none` |
| `rise n { side: "name"[, "b"…] left: right: single: span: n toward: down\|up\|left\|right metadata {…} }` (isometric: `toward: down\|se\|sw`; hex: `down\|lower\|se\|sw`, and `s` on flat hexes; `span:` optional there: a piece a level of a lifted cell, its frames from the top down, the last again below them, `foot: yes` the last on the band that meets the ground in front (a side one level high its foot alone; square grid: an error, a rise of that many levels drawing its own foot), a face's piece against its side of the cell, ends along the screen (on the hex grid along the lower outline; a face's run takes none where the wall goes on into another drawn face), the side and its metadata the raised cell's) | A cell n levels above its neighbour `toward`: `side` covers `span` cells beyond it (several sides are taken in turn along the run); ends optional; one per number, direction and terrain |
| `rise n { … outerLeft: "a" outerRight: "b" innerLeft: "c" innerRight: "d" singleInnerLeft: "e" singleInnerRight: "f" singleInner: "g" }` (square grid only) | A run's corners: `outer*` a wedge (`span` frames) on the cells just past its first/last end where the cell beside the end is lower than the top, not on a cell another side covers or one as high as the top (`sideAt`/metadata as the side's); `inner*` the end piece in place of `left`/`right` where the face ends against something nearer than itself: ground as high as its top in front of the cell past the end (looked at first, whatever stands past the end), or a higher cell past the end (its face stands in front); `singleInnerLeft`/`singleInnerRight`/`singleInner` a side one cell wide with its left/right/both ends so, in place of `single` |
| `rise n { … left: "a", "b"  right: "y", "z"  outerLeft: "p", "q"  outerRight: "r", "s" }` (square grid only) | Ends and wedges of several pieces, each list in reading order (left to right, top to bottom): `left` on the run's first cells (`a` its first), `right` on its last (`z` its last), the middles after the left end (a run too short for both: a cell takes the nearer end's, the left on a tie; an inner corner's `innerLeft`/`innerRight` takes the end's cell at the very end alone, the cells after it middles); `outerLeft`/`outerRight` a wedge several cells across, `q`/`r` beside the run and the others farther out along its line, each `span` frames, stopping at the map's edge or ground as high as the top. `collide { left: … }` shapes every piece of that end. Several `left:`/`right:` pieces off the square grid, or an end given twice, are parse errors |
| `ramp name { piece: "a" left: "b" right: "c" single: "d" top: "e" topLeft: "f" topRight: "g" topSingle: "h" outerLeft: … topBesideRight: … metadata {…} }` (square grid only) and a levels legend's `"/": ramp name` (`"/": 2 ramp name`: its own level, 0 when not given) | Stairs or a ramp: on the first cell below a higher level's edge toward a rise's direction, drawn in place of the side over its `span` cells, a frame a cell; a run of ramp cells along the side one flight (`left`/`right` its ends, `single` one cell wide, `piece` where an end is left out). The higher level's `edge` counts the ramp as the top's level (open over it, turning down at its sides). `top` (its ends `topLeft`/`topRight`/`topSingle`, `top` where one is left out; an end without `top` a parse error): the top step, on each higher cell the flight hangs from, in place of the edge there (a corner-format edge stays under it). Overlays, drawn over what is there (each optional): `outerLeft`/`outerRight` on the flight's first/last cells (a frame a cell of the span) where the higher cell beside its end is lower (the flight at the level's corner), `topOuterLeft`/`topOuterRight` on its top cell there; `besideLeft`/`besideRight` on the side's cells just left/right of the flight, where the higher cell over them is as high as the flight's top, `topBesideLeft`/`topBesideRight` on that higher cell, over its edge (the outlines a flight lower than the level beside it gives them). `metadataAt` is the ramp's in place of the rise's; `rampAt(x, y)` → `{name, low, high, toward, x, y}` on every cell the flight covers. `tilemap_ramp`: no side falls there, or no such ramp; `setLevel` on it makes it plain ground |
| `cut name { nw: "a" ne: "b" sw: "c" se: "d" faceSW: "e" faceSE: "f" swJoin: "g" seJoin: "h" }` (square grid only; each a list left to right as drawn: one piece for 45°, two for 2:1: `nw: "a1", "a2"`; `faceSW`/`faceSE`/`swJoin`/`seJoin` as many as `sw`/`se`) and a levels legend's `"/": cut name` (level 1 unless given: `"/": 2 cut name`) | A level's corner cut on a slant: marked on the corner cell (its two sides, up or down and left or right, facing lower ground; the corner found from them), drawn in place of the edge there; a 2:1 corner's other piece on the cell beside it along the rim (east of nw/sw, west of ne/se). Under a bottom corner `faceSW`/`faceSE` in the side's place (a frame a cell of its `span`), no wedge past it. Cuts on a staircase make one slant: the inner corners between them drawn as the level's middle; a bottom corner whose slant goes on into the same cut's same corner up the staircase (a run across and a row up: up-left for sw, up-right for se) takes `swJoin`/`seJoin` in place of `sw`/`se` (no outline where the slant leaves the cell). `cutAt(x, y)` → `{name, corner, along, run, x, y}` (`x, y` the corner cell). `tilemap_cut`: on no corner or several, a corner the cut has no pieces for, a 2:1 corner without its rim cell beside it, an edge of the corner format, or no such cut; `setLevel` on it makes it plain ground |
| `bridge name { ew: "a" left: "b" right: "c" under: "d" underLeft: "e" underRight: "f" span: n ns: "g" top: "h" bottom: "i" metadata { … } }` (square grid only; `ew` or `ns` needed, the ends and `under` only with theirs) and a levels legend's `"=": bridge name` (the cells' ground level 0 unless given: `"=": 1 bridge name`) | A walk over lower cells: a run of the bridge's cells across or down with ground of one higher level just past both ends stands at that level (its deck). East-west its cells take `ew` (`left`/`right` at its ends) and `under` (`underLeft`/`underRight`) is drawn below its last row over `span` cells (1); north-south `ns` (`top`/`bottom`). A piece's frames are its rows across the width, a frame a row. The rim is open where its deck meets it (as for a ramp), no side falls on it, a side's run that ends behind its deck takes its inner end. Drawn among the actors, sorted at the bottom of all it draws (north-south: a row at a time): an actor passes under it, hidden; `map.setActorLevel(actor, level)` draws one on a deck no higher than its level after the bridge. Its cells keep their ground and level; `bridgeAt(x, y)` → `{name, deck, ground, runs, from, to}`; its metadata over the ground's. A level changed at an end lets it fall; `setLevel` on its cell makes it ground. `tilemap_bridge`: no ground of one higher level past both ends, a way it has no pieces for, or no such bridge |
| `collide: full \| none \| half <side> \| slope <corner> \| oneway <side> [inset] \| poly(x, y, …)` on a terrain, rise, ramp, bridge or cell; `collide { 46: full, 0..15: half top, 20, 22: slope ne }` in an autotile (not the corner format) | A cell's collision shape: its terrain's (its autotile piece's where listed), its overlays', a side's, ramp's or bridge's over it, then each layer's cell, a later one winning; `none` clears what is under it. Sides `top right bottom left`, corners `nw ne se sw` (the solid one), a polygon in pixels from the cell's top left. `oneway top 6`: its surface set 6 px in from that side (a deck drawn below the cell's top; whole pixels, 0 when not given, less than the cell across that side or the footprint of an object of several cells, a parse error otherwise; an autotile's `tileSize` not written as a number is checked by the build, `autotile_collide`); its outline is the cell from the surface to the far side (`oneway top 6` in a 16 px cell: (0, 6), (16, 6), (16, 16), (0, 16)), the edge on its `side` the surface a game stands on, the shape still `oneway` with its side; a cell flipped or turned by its legend takes the inset with the side. In an autotile's `collide { }` a number after `oneway <side>` is the inset unless a `:` or `..` follows it (then it is the next entry's index): `6: oneway top 4, 7: full`. With `allowPartialMapping`, an index that draws another's tile and has no shape written for it takes the shape of the index it draws (`from` still names the index the map worked out). `map.collisionAt(cx, cy, ?level)` → `{shape, side, points, from}` (outline in map pixels) or null; `map.solidAt(x, y, ?level)` (never in a `oneway`; allocates nothing). A bridge's for a level as high as its deck or none given. Off the square grid `full` or `none` only. An object of several cells (`size:`): its shape in its whole footprint's box (a `poly` from the footprint's top left, `half bottom` its bottom half). A cell drawn by a connect16 autotile (`autotile:`, a layer on cells or on corners) takes its piece's shape from the autotile's `collide { }`, else the cell's. On a lifted map a raised cell's side is on the cell itself: its rise's shape is for a level below the cell's (none given: the cell's) |
| `rise 1 { … collide { side: full  left, outerLeft: slope ne } }` | Square grid: a rise's shape by the piece its side draws on a cell (`side`, `left`, `right`, `single`, `outerLeft`, `outerRight`, `innerLeft`, `innerRight`, `singleInnerLeft`, `singleInnerRight`, `singleInner`; any case; one or several names a shape), over its `collide:`; a piece the rise has not is a parse error. `from` says `rise 1` |
| A layer `on: corners` with `collide` | Its posts' shapes (the cell's `collide:`, or its connect16 autotile's piece's, `collide { 10: poly(…) }`) are in a cell-sized square centred on the corner, as the piece is drawn across it: `map.collisionAtCorner(x, y)` (corner (x, y) the top-left of cell (x, y)); `solidAt` reads the corner whose square a point is in. On the isometric grid the corner's diamond, full or none as a cell's shape is there |
| A cut (`cut name { … }`) and collision | Square grid, no syntax: `map.levelAtPoint(x, y)` is a point's level, the cell's but in the triangle a top corner's cut takes off its cell, the level below there. Under a bottom corner the face's slanted band (the cut cell under the slant, the face's cells down to its foot) is solid where the rise collides (`collisionAt` a `poly`, `from` `cut name`), the rest of those cells open ground; the slant is half a pixel out toward its corner, as drawn |
| `rise any { … }`, `rise n <terrain> { … }` | For every number of levels with no rise of its own; for a higher cell of that terrain (a terrain with rises of its own toward a side uses only those) |
| `platform name { edge: autotile  rise n { … } }` | A higher level that is not the ground raised (a tree top, a roof): its `edge` over all of it, on whatever terrain is under it, and sides of its own; a map names it in its levels' legend |
| `cell name { draw: under\|over\|top\|sorted\|side metadata {…} }` | What a named layer cell is, wherever placed; `sorted`: among them, sorted by its feet (`actors` is the older word for it, still taken); `side`: in place of a rise's side (below) |
| `cell name { draw: side }` (or a layer's `draw: side`) | A piece of a wall face with an opening (a doorway, an arch, a drain): where it covers a rise's side the side's pieces are not drawn and it is drawn in their place and order, so what is under the side shows through its opening, not the side. An object of several cells hides the side under every cell it covers and is drawn once, at its anchor. The run of the side is not cut: the pieces beside it are what they were (its ends where the wall's are, `side: "a", "b"` turns counted through it). Square grid: drawn as any layer cell is placed (variants by position), in the sides' pass after the pieces, under every layer's `under` cells; where it covers no side it is drawn there all the same. Lifted maps (isometric and hex with levels): a raised cell's side is drawn on the cell, a piece a level, so the cell is too, in place of every face's pieces, standing on the cell (an object: on its footprint's box): its frames are its pieces a level, as a rise's side's are (from the top down, the last again below them), the lowest with the ground, the rest on the cell's column; where the cell shows no side it is drawn as an `under` cell. A terrain whose frame is a block with its own side keeps that side. `sideAt` still says the side (the levels are as they were), `metadataAt` the rise's metadata under the cell's (the cell's wins: `metadata { wall:bool => false }` opens a doorway), `objectAt` the cell |
| `terrain name { offset: x, y }` | Pixels the terrain's tiles and its transitions' are moved past the tileset's `tileOffset`, the other terrains not: a 16x32 wall frame (`offset: 0, -16`) stands on its cell over the one behind while the floor stays put; planks overhanging their cell. The cells it reads and where it sorts (`draw: sorted`) stay its own. Every grid |
| `cell name { offset: x, y }` | Pixels its picture is moved, past the tileset's `tileOffset` (decor drawn a little lower than the walls it hangs on); where it sorts among the actors does not move with it (the tileset's offset and its cells, as above) |
| `cell name { fps: n }` | Its frames are an animation, played in a loop, `n` a second (a float), instead of variants by position: every placed cell shows the same frame, one clock a cell shared by every layer and chunk. Drawn `under`/`over`/`top` (and on a raised cell's column) its frames are a run in the pass, as an animated terrain's; drawn `sorted`, each frame's object among the actors is held in one, shown in turn. Not with `draw: side` (its frames are its pieces: a parse error, or `tilemap_cell_fps` when a layer draws it so); `fps` more than 0 |
| `cell name { size: w, h anchor: x, y }` | An object of several cells, `w` by `h`, the layer's character at its anchor (bottom-left by default); on the square grid its frames are `w` cells wide and at least `h` tall (a taller one reaches past its cells: over the cells behind it with `tileOffset: 0, -n`, a 3/4 view's top); drawn among the actors unless `draw:` says; its name and metadata on every cell it covers (`cellAt`, `metadataAt`, `objectAt`); inside the map, over no other cell of its layer (`tilemap_object_outside`, `tilemap_object_overlap`) |
| `cell name { countsAs: terrain }` | The cells it covers count as that ground terrain for the autotiles (and transitions) of the cells around them, and that terrain, and any between it and the cell's own, is not drawn under it; the cell's own terrain is. A slope piece the ground beside it runs into: the ground's top beside a slope is drawn as a top, not a corner. The corner format draws a corner where a cell of the terrain's own is about it, so a corner it shares with the ground reaches over the counted cell. Off the square grid too: the ground drawn back to front leaves the terrain out on the cell, the isometric grid's corner format and a hex's `hex64` read it as the terrain. Parse errors: a terrain the tileset has not, an overlay (`over: true`), given twice; `joins:` on a cell (an overlay terrain's word) |
| `metadata { key:type => value, key => value }` | As `settings { }` are written, literals only; read with `metadataAt(x, y)`, a `BuilderResolvedSettings`; the engine gives no key a meaning |

| Tile map | Description |
|----------|-------------|
| `tileset: name` / `tileset: external(imp), name` | Its tileset |
| `tileset: plains, swamp` (each may be `external(imp), name`) | Several tilesets made one for the map: each tileset's ground terrains after the one before's (drawn over them, counting as them), then every tileset's overlays; their transitions (within one tileset), cells and `edge <terrain>:`; the levels (rises, `edge:`, platforms, ramps, cuts, bridges, `lift:`) of the first. Each terrain and cell drawn from its own tileset's sheet, each autotile and metadata read from its own file (an autotile two files name alike renamed `tileset.autotile`); a layer's cell with no `sheet:` in its declaring tileset's sheet, else the first of their sheets that has it. `tilemap_tilesets`: another `tileSize`/`grid:`/`tileOffset:`, a terrain or cell in two, over 30 overlays; parse error for one named twice |
| `size: w, h` | Cells |
| `legend { "c": terrain, " ": none, "=": terrain + overlay[ + overlay…] }` | One character a cell: its ground terrain (or `none`) and the overlays on it (`over: true`), each after a `+`; an overlay alone is on no ground. Parse errors: a `+` in a layer's legend, a name twice, `none` after a `+`; build errors (`tilemap_terrain`): a terrain the tileset has not, a ground terrain after a `+` |
| `terrain: ["…", …]`, `levels: ["0011", …]` or `levels { legend { "A": 10, "c": 1 canopy } rows: […] }` | Rows; levels are digits, or characters of their legend: a level beyond nine, or a level and the platform there; optional |
| `layer name { sheet: "s" draw: under\|over\|top\|sorted\|side legend {…} rows: [...] }` | Cells as they are; a space is none; `sorted` (or `actors`): each among them, sorted by its feet; `side`: each in place of a rise's side it covers (a tileset's `cell` may say otherwise) |
| `layer name { on: corners legend { "+": fence } rows: [...] }` | A fence or wall along the cells' edges: its rows are the corners between cells, (width + 1) x (height + 1), each character a post on the corner at the top left of the cell of its place (the last row and column the map's bottom and right edges). Every cell of its legend is drawn by an autotile (`cell fence { autotile: fence16 }`, below), its piece picked by the same cell on the four corners beside it and centred on its corner, standing half a cell below it (a frame taller than a cell reaches up); `draw: under\|over\|top\|sorted`, `sorted` among the actors by the corner's line. Square and isometric grids: on the isometric grid a corner is the top of cell (x, y)'s diamond, its four neighbours along the diamonds' edges, and a post stands on the highest of the four cells about it (lifted with it), among the actors right after the frontmost of those cells (`over`/`top` as on the square grid). It covers no cell: no metadata, `cellAt` null; `cornerCellAt(layer, x, y)`, `setCornerCell(layer, x, y, char)` (its piece and those beside it drawn again). Parse errors: rows not (width + 1) x (height + 1), `on:` other than `cells`/`corners`, `draw: side`; build errors `tilemap_cell_autotile` (a cell drawn by frames of its name), `tilemap_grid` (on the hex grid) |
| `layer name { seed: 7  rule { on: grass  beside: water  not beside: rock  above: none  not left: water  level: 0..1  chance: 8%  cell: flower 3 \| tuft } }` | Cells placed by the terrain where the rows leave a space: on each cell whose terrain is one of `on:` (its overlay where it has one, else its ground), free, at `level:`, with a neighbour (8, or 6 on hex) of `beside:` and none of `not beside:` (ground or overlay), the one neighbour `above:` (cx, cy - 1), `below:` (cx, cy + 1), `left:` (cx - 1, cy), `right:` (cx + 1, cy) one of its names (`not above:` …: none of them; each given once; the screen's directions, nothing to do with levels; square grid), one of `cell:` by weight with `chance:` (100% when not given). Rules in order, each on the cells no earlier one filled; the rows and every `setCell` the map's own (a space too: stays clear). Square grid: none where a side, ramp, cut or bridge is drawn. `none` is a name in every list: a cell with no ground and no overlay (`on: none  below: grass`: the air right over the ground, for a map seen from the side; `on: grass  above: none`: the ground's top). Outside the map is `none` for `beside:`, `not beside:` and the directions and never a terrain, so on a map seen from above `beside: none` matches every cell on its border; `on:` is always a cell of the map. An object of several cells needs each cell it covers free, on the terrains and the level; its neighbours are read from its anchor. Draws per cell (seed, rule, cell): the same every build; `setTerrain`/`setLevel` place them again near the change. A layer of rules alone needs no rows. Parse errors: no `on:`/`cell:`, chance outside 0..100%, level backwards, twice, `not` without `beside:` or a direction, on corners, `seed:` without rules; build `tilemap_rule` (unknown terrain; a direction on an isometric or hex tileset) |
| `layer name { legend { "<": sign flipX, "q": bend rot90 } }`, `rule { cell: log \| log rot90 }` | A layer's cell flipped and turned: `flipX`, `flipY` and one of `rot90`, `rot180`, `rot270` after its name, any order, each once; flipped, then turned clockwise (`rot180` both flips). A flip draws a trimmed picture on the other side of its frame; a quarter turn turns the frame in its square: square grid, square frames, an object as many cells each way. Its `collide:` turned with it; name and metadata the cell's; `objectAt(...).turn` the words (`""` none). Not a cell its autotile draws (`tilemap_cell_turn`), a post on corners or a terrain (parse errors) |
| `layer name { offset: 6, 14  parallax: 0.5 }` (`parallax: fx, fy`) | `offset:` moves every picture the layer draws by whole pixels (past each cell's own), any grid; its cells read where the rows put them. `parallax:` scrolls the layer at that fraction of the view's motion (1 the map's speed, 0.5 half, 0 held on screen, more than 1 faster): moved by `(1 - f)` times the view's top-left (`cull`'s, or the scene's through the map; none: as written); the chunks its view reaches shown too. Square grid, cells under/over/top only (`tilemap_layer_parallax`); parse errors for twice and below 0 |
| `cell name { autotile: a }` | Drawn by a `connect16` autotile of the tileset's file in place of frames of its name, the piece joining it to the same cell on each side that has it (N 1, E 2, S 4, W 8; a partial set's `allowPartialMapping` fallbacks apply): a fence, a hedge, a wall, a pipe. On a layer on cells, its neighbours are the cells beside it and it is a cell as any other (metadata, `setCell` drawing the ones beside it again); on a layer on corners, the corners beside it. Parse errors with `size:`, `fps:`, `draw: side`, `joins:`; build error `tilemap_cell_autotile` for an autotile of another format |
| `decor { elements }` | Any elements, sorted with the actors by `y` |
| `marks { name: x, y  other: x, y, w, h }` | Points and rectangles in cells |

Runtime (`TileMap`): `actors` (`h2d.Layers`, y-sorted as it is drawn unless `sortActors = false`), `addActor`, `toCell`, `toPixel`, `terrainAt` (the ground, as the row says; null for none), `drawnTerrainAt` (as drawn: a `rim:` terrain's on a rim), `onLevelRim`, `overlaysAt` (the overlays, bottom first), `levelAt`, `platformAt`, `sideAt`, `cellAt(layer, …)`, `objectAt(layer, …)`, `cornerCellAt(layer, x, y)` / `setCornerCell(layer, x, y, char)` (a layer on corners) (a `TilemapObject`: what covers the cell and its anchor), `metadataAt(x, y)` (a `BuilderResolvedSettings`: `getBoolOrDefault`, `getIntOrDefault`, …), `mark`, `setTerrain` / `setLevel` (a `levelBlock`'s whole block) / `setCell` (their chunk drawn again once, as it is next in view; `redraw()` all now, a map drawn whole already too; reading a cell draws nothing: `sideAt` / `metadataAt` work out a changed chunk's sides and metadata by themselves; `BuilderError`s `tilemap_outside`, `tilemap_legend`, `tilemap_level`, `tilemap_layer`, `tilemap_object_covered`, `tilemap_object_outside`, `tilemap_object_overlap`), `describe()` (with `levelBlock` and `artGaps`); `artGaps(?x0, ?y0, ?x1, ?y1)` → `TilemapArtGap`s `{x, y, kind, terrain, level, toward, autotile, index, message}`, where the tileset has no art for what the map asks: `edge` (a rim whose terrain has no edge, where the tileset outlines others), `side` (a drop the tileset draws sides that way for, with no rise for it, square grid), `piece` (an autotile piece the cells ask for and the autotile has not: a cross set's pattern of none of its 13, an index `allowPartialMapping` stands another in for; a level's edge and the cell's terrain and overlays); `gapsIfLevel(x, y, level)` / `gapsIfTerrain(x, y, char)` the gaps a change would add, nothing changed (empty: drawn whole); `showArtGaps = true` marks them in magenta, kept up to date; `builder.autotileHasPiece(name, index)`; chunks of `chunkSize` cells (`TileMap.defaultChunkSize` 32, `setChunkSize`, `chunkCols`, `chunkRows`), each drawn as it is first seen, the map looking as it does in one piece at their borders too, `cull(x, y, w, h)` / `cullNone()` / `cullToScene` / `isChunkVisible(col, row)` for what is in view (a chunk within a tile of the view, or as far as the map's furthest-reaching object of several cells reaches past its anchor, so an object is drawn and shown once any of it is in view; one among the actors is hidden with its chunk); `TileMap.showing` (the maps in a scene) for the DevBridge (`map_list`, `map_get`) and hot reload, `sourceDef` the parse a map was read from.

---

## Atlas2 (Inline Sprite Atlas)

Define inline within .manim file. Source can be image file or existing sheet reference.

Tile entry properties: `x, y, w, h`, plus optional `offset: ox, oy`, `orig: ow, oh`, `split: l, r, t, b`, `index: n`.

---

## Data Blocks

| Construct | Description |
|-----------|-------------|
| `#name enum(val1, val2, ...)` | Define enum type with named values |
| `#name record(field: type, ...)` | Define record schema |
| `fieldName: enumName value` | Enum value |
| `fieldName: recordName { ... }` | Record instance |
| `fieldName: type[] [values]` | Typed array (`int[] []`, `float[]`, `string[]`, `bool[]` or a record's); the only way to write an empty one |
| `fieldName: [values]` | Untyped array, typed by all its elements: ints among floats are floats, any other mix (or an empty one) is a parse error |
| `fieldName: color #FFF4D6` | A colour field of the block (`color[] [ … ]` an array of them); in a record, `tint: color` |
| Optional fields with `?` prefix | Field not required |
| `#name record(key id, ...)` | A row type: an array of it is a table, its rows found by id |
| `field: ref record` | The id of a row of a keyed record (in any one of its tables), checked when the block is read |
| `field: type @range(0, 3) @unit("s") @default(v) @says("…")` | Field annotations; unknown ones are kept |
| `@range(1, 10) name: 5` | Annotations before a field of the block (or a pick), checked the same way |
| `@by(claude) { ... }` | Row annotations, before a row of a table |
| `name: pick(table, weight: col, draws: n, repeats: bool)` | How a table is drawn from, by weight |
| `name: pick(table, chance: col, otherwise: id)` | By chance; `otherwise` takes what is left |
| `name: pick(table, weight: ref.col)` | The weight of the row a ref field links to |

Types: `int`, `float`, `string`, `bool`, `color`, enum names, record names, `ref record`, `type[]` arrays.

A `color` is written as every colour of a .manim is: `#RRGGBB` and `#RGB` (opaque), `#RRGGBBAA`, `0xAARRGGBB`
as written (so `0xFFF4D6` has an alpha of 0), or a colour's name (`white`, `gold`). It is held as its Int,
AARRGGBB: an `Int` in `@:data`'s classes and in `getData`. Its `@default` is a colour too
(`?edge: color @default(#FFE4D6)`); it has no `@range` or `@step`. A colour where no type says `color` (`tint: #FFF4D6`
as a field of the block) is refused: the block works out a field's type from its value, and a colour is no number.

An annotation's number may be written in hex, as a row's `int` is: `n: int @range(0x10, 0x20) @default(0x18)`,
its 32 bits as written (`0x80000000` is -2147483648); past 32 bits it is refused.

A table is a `bh.multianim.data.DataTable` and a pick a `bh.multianim.data.DataPick` (`@:data` typed, with a
class of ids as constants; `getData` Dynamic). A table whose record names its own rows is a tree. All of
them are listed by `DataRegistry`, which the DevBridge's `data_list` / `data_get` / `data_pick` read.

Enums generate Haxe `enum` types at compile time (via `@:data`). Runtime builder returns enum values as strings.

---

## Paths

### Path Commands

| Command | Description |
|---------|-------------|
| `forward(distance)` | Move forward in current direction |
| `turn(angle)` | Change direction by angle (degrees) |
| `arc(radius, angle)` | Circular arc |
| `spiral(radiusStart, radiusEnd, angle)` | Expanding/contracting arc |
| `wave(amplitude, wavelength, count)` | Sinusoidal wave |
| `lineTo(x, y)` | Relative line to point |
| `lineAbs(x, y)` | Absolute line to point |
| `moveTo(x, y)` | Jump to relative point (no line) |
| `moveAbs(x, y)` | Jump to absolute point |
| `bezier(endX, endY, ctrl1X, ctrl1Y, ctrl2X, ctrl2Y, smoothing)` | Relative bezier curve |
| `bezierAbs(endX, endY, ctrl1X, ctrl1Y, ctrl2X, ctrl2Y, smoothing)` | Absolute bezier curve |
| `checkpoint(name)` | Named position marker |
| `close` | Close path back to start |

Bezier smoothing is the named last argument `smoothing: auto | none | <number or $ref>` (a number is the smoothing distance), e.g. `bezier(100, 0, 50, -60, smoothing: auto)`; leave it out for none.

---

## Animated Paths

### Properties

| Property | Description |
|----------|-------------|
| `path` | Path reference (required) |
| `type` | `time` (duration-based) or `distance` (speed-based) |
| `duration` | Duration in seconds (time mode) |
| `speed` | Speed in px/sec (distance mode) |
| `loop` | Repeat continuously |
| `pingPong` | Alternate forward/reverse |
| `easing` | Shorthand for `progressCurve` |

### Curve Slots (at rate 0.0-1.0 or checkpoint name)

| Curve | Description |
|-------|-------------|
| `progressCurve` | Maps elapsed time to path progress (time mode) |
| `speedCurve` | Speed multiplier over lifetime (distance mode) |
| `scaleCurve` | Scale value over lifetime |
| `alphaCurve` | Opacity over lifetime |
| `rotationCurve` | Additional rotation over lifetime |
| `colorCurve: curve, #start, #end` | Color interpolation (multi-segment) |
| `custom("name"): curve` | User-defined numeric value |

### Events
`event("name")` at any rate. Built-in events: `pathStart`, `pathEnd`, `cycleStart`, `cycleEnd`. With `pingPong`, an event fires once per pass, as the object passes its rate: one at an end (`0.0`, `1.0`) fires as a leg reaches it and not again as the next leg turns back from there.

### Zero-length paths
A path of length 0 — `Stretch(p, p)` / `createProjectilePath(name, p, p)`, or a path of only `lineTo(0, 0)` — is valid: every rate is `p`, and an animated path over it stays at `p` for its duration while its curves play (`distance` mode ends on the first update). A zero-length segment inside a longer path (a leading `lineTo(0, 0)`) takes no share of the rate range. A path with no segments at all still throws when the animated path is created. On a zero-length path every checkpoint sits at rate 0, so checkpoint events fire on the first update, and a looping or ping-pong `distance`-mode path completes a whole cycle (with all its events) on every update.

---

## Curves

### Curve Definitions

| Style | Description |
|-------|-------------|
| `easing: easingName` | Single easing function |
| `points: [(t,v), ...]` | Linear interpolation between control points |
| `[start..end] easing` | Segmented easing (optionally with explicit value range) |

`cubicBezier(x1, y1, x2, y2)` is an easing, not a curve style of its own: it goes where an easing is written (`easing: cubicBezier(…)`, a segment's easing, an animated path's `easing:`, a transition's easing). A curve slot (`0.0: alphaCurve: …`) takes a curve name or a plain easing name only, not `cubicBezier(…)`.

### Curve Operations

| Operation | Syntax | Result |
|-----------|--------|--------|
| `multiply: [a, b, ...]` | N-ary product | `a(t) * b(t) * ...` |
| `apply: inner, outer` | Composition | `outer(inner(t))` |
| `invert: a` | Inversion | `1.0 - a(t)` |
| `scale: a, factor` | Scaling | `a(t) * factor` |

Operations reference other named curves **or built-in easing names**. Forward references and chaining allowed. Circular references error.

Example using easing names directly in operations:
```manim
curves {
    #env curve { points: [(0, 0), (0.1, 1.0), (0.9, 1.0), (1.0, 0)] }
    #shaped curve { multiply: [easeInBack, env] }
    #gentle curve { scale: easeOutBounce, 0.7 }
    #composed curve { apply: easeOutBounce, easeInQuad }
}
```

### Easing Names
`linear`, `easeInQuad`, `easeOutQuad`, `easeInOutQuad`, `easeInCubic`, `easeOutCubic`, `easeInOutCubic`, `easeInBack`, `easeOutBack`, `easeInOutBack`, `easeOutBounce`, `easeOutElastic`

---

## Particles

### Angle Units

All angle properties accept unit suffixes and direction constants:

| Unit/Constant | Description |
|---------------|-------------|
| `90deg` | Degrees (default for bare numbers) |
| `1.57rad` | Radians |
| `0.25turn` | Turns (1 turn = 360°) |
| `right` | 0° (positive X) |
| `down` | 90° (positive Y) |
| `left` | 180° |
| `up` | 270° |
| `down + 10deg` | Direction with offset expression |

Angle units also work in graphics `arc()`, `dropShadow` filter angle, and path `turn()`/`arc()`/`spiral()`.

### Emission Modes

| Mode | Description |
|------|-------------|
| `point(dist: N, distRand: N)` | Emit from a point with optional spread |
| `cone(dist: N, distRand: N, angle: A, angleSpread: A)` | Directional cone emission |
| `box(w: N, h: N, angle: A, angleSpread: A [, center: true])` | Rectangular area emission |
| `circle(r: N, rRand: N, angle: A, angleSpread: A)` | Circular area emission |
| `path(pathName [, tangent])` | Emit along a path, optionally tangent-aligned |

```
emit: cone(dist: 50, distRand: 10, angle: right, angleSpread: 90deg)
emit: box(w: 100, h: 100, center: true, angle: down, angleSpread: 45deg)
emit: circle(r: 50, rRand: 10, angle: 0deg, angleSpread: 180deg)
```

### Core Properties

| Property | Aliases | Description |
|----------|---------|-------------|
| `count` | | Maximum alive particles |
| `loop` | | Continuous emission |
| `maxLife` | | Particle lifetime in seconds |
| `lifeRandom` | `lifeRand` | Lifetime variance (0-1) |
| `relative` | | Particles move with emitter |
| `externallyDriven` | | Disable auto-update; use `advanceTime(dt)` |

### Movement

| Property | Aliases | Description |
|----------|---------|-------------|
| `speed` | | Initial velocity |
| `speedRandom` | `speedRand` | Speed variance |
| `speedIncrease` | `speedIncr`, `acceleration` | Acceleration |
| `gravity` | | Gravity strength |
| `gravityAngle` | | Gravity direction (angle; standard convention `0°`=right, `90°`=down; unset default = down) |

`maxLife` must be greater than 0 (build error otherwise).

### Size & Rotation

| Property | Aliases | Description |
|----------|---------|-------------|
| `size` | | Particle size |
| `sizeRandom` | `sizeRand` | Size variance |
| `rotationInitial` | `rotInitial` | Starting rotation (angle) |
| `rotationSpeed` | `rotSpeed` | Spin rate (angle/sec) |
| `rotationSpeedRandom` | `rotSpeedRand` | Spin variance |
| `rotateAuto` | `autoRotate` | Auto-rotate to face velocity |
| `forwardAngle` | | Sprite forward direction (angle) |

### Fading

| Property | Description |
|----------|-------------|
| `fadeIn` | Fade-in point (0-1 of lifetime) |
| `fadeOut` | Fade-out start (0-1 of lifetime) |
| `fadePower` | Fade curve exponent |

### Rendering

| Property | Aliases | Description |
|----------|---------|-------------|
| `blendMode` | | Blend mode for particles; each group of a shared container draws in its own. Art keyed from a black background (the Kenney Particle Pack's, whose colour darkens with its alpha) is made for `add`: drawn `alpha`, its faint parts are dark and nearly see-through, and over a dark scene it barely shows |
| `tiles` | | Tile sources (file, sheet, generated) |
| `emitDelay` | `delay` | Fixed delay before emission |
| `emitSync` | | Synchronization (0=spread, 1=burst) |
| `animFile` | | State animation file |
| `animSelector` | | State selection |
| `animationRepeat` | `animRepeat` | Animation loops |

### Color

```
colorStops: 0.0 #FF4400, 0.5 #FFAA00 easeInQuad, 1.0 #FFFF88
```
Each stop: `rate color [curve]`. Curve specifies interpolation to next stop (default: linear).

### Lifetime Curves

| Property | Description |
|----------|-------------|
| `sizeCurve` | Size over lifetime (named curve or inline easing) |
| `velocityCurve` | Speed over lifetime |
| `spawnCurve` | Emission rate modulation |

### Lifetime Animation Events
`rate: anim("name")` — trigger animation at lifetime rate.
`onBounce: anim("name")` — trigger on boundary collision.

### Bounds

```
bounds: kill, box(x: 0, y: 0, w: 800, h: 600)
bounds: bounce(0.6), box(x: -50, y: -50, w: 250, h: 250), line(0, 0, 100, 0)
```

Without a `box(...)`, the box defaults to infinite — line-only bounds are
judged by the lines alone.

Coordinate space: force fields, bounds, and sub-emitter offsets operate on
particle positions — emitter-local for `relative: true` groups, scene space
(or `worldAnchor`-local when set) for non-relative groups.

### Force Fields

| Force | Description |
|-------|-------------|
| `turbulence(strength, scale, speed)` | Noise-based turbulence |
| `wind(vx, vy)` | Constant directional force |
| `vortex(x, y, strength, radius)` | Circular spinning force |
| `attractor(x, y, strength, radius)` | Pull toward point |
| `repulsor(x, y, strength, radius)` | Push away from point |
| `pathguide(path, attractStrength, flowStrength, radius)` | Guide along path |

### Sub-Emitters

| Property | Description |
|----------|-------------|
| `groupId` | Particle group reference |
| `trigger` | `onbirth`, `ondeath`, `oncollision`, `oninterval(seconds)` |
| `probability` | Spawn chance (0-1) |
| `burstCount` | Number of particles to emit per trigger |
| `inheritVelocity` | Velocity inheritance factor |
| `offsetX`, `offsetY` | Spawn offset |

### Path Integration
`attachTo: pathName` — emitter follows animated path.

### Shutdown

Graceful particle stop — configures how a looping emitter winds down when `shutdown()` is called at runtime.

```manim
shutdown: {
    duration: 1.0                    // wind-down time in seconds
    curve: easeOutQuad               // count curve (how fast particles stop recycling)
    alphaCurve: easeInQuad           // global alpha multiplier during shutdown
    sizeCurve: myCustomCurve         // global size multiplier during shutdown
    speedCurve: linear               // global speed multiplier during shutdown
}
```

| Property | Description |
|----------|-------------|
| `duration` | Default shutdown duration (seconds). Used when `shutdown()` called without args |
| `curve` | Count curve — shapes how particle density decreases. `easeOutQuad` = fast initial die-off |
| `alphaCurve` | Alpha multiplier over shutdown. Applied on top of per-particle fadeIn/fadeOut |
| `sizeCurve` | Size multiplier over shutdown. Applied on top of per-particle sizeCurve |
| `speedCurve` | Speed multiplier over shutdown. Applied on top of per-particle velocityCurve |

**Curve convention:** All curves use "progress" semantics: `multiplier = 1.0 - curve(t)` where `t` is shutdown progress (0..1). Standard easings work intuitively — `easeOutQuad` means fast start (rapid initial die-off / fade), `easeInQuad` means slow start (lingers then rapid end).

**Runtime API:**
```haxe
// Graceful shutdown (uses .manim configured duration/curves)
particles.shutdown();

// Override duration
particles.shutdown(0.5);

// Override duration and count curve
particles.shutdown(1.0, myCustomCurve);

// Per-group control
group.shutdown(1.0);

// Query state
group.isShuttingDown();  // Bool
group.getShutdownRate(); // 0..1 progress

// Set curves via API before calling shutdown()
group.shutdownCountCurve = myCurve;
group.shutdownAlphaCurve = myCurve;
group.shutdownSizeCurve = myCurve;
group.shutdownSpeedCurve = myCurve;
```

**Behavior:**
- No-op on non-looping groups, except that it marks a burst-driven (`count: 0`) group done so its container can end
- After shutdown, `emitBurstAt()` still works (manual one-shot effects)
- `emitBurstAt(x, y, vx, vy, count, ?tint)` / `emitBurst(count, ?tint)` — `tint` (0xRRGGBB) colours the burst's particles, multiplied into `colorStops` or their colour when the group has none; `group.tint = 0xRRGGBB` is the tint of every particle born from then on (null: none; a burst's own tint wins; live particles keep theirs); a sub-emitter's particles are born in their parent's tint. One group in white and greys serves every colour
- `group.setBounds(mode, ?minX, ?maxX, ?minY, ?maxY)` sets the bounds after the build (a side left out is unbounded, and `Wrap` wraps only an axis with both sides; lines are kept, `group.clearBoundsLines()` takes them away, `addBoundsLine` adds): a kill line only the game knows (`setBounds(Kill, null, null, null, waterY)`) kills there and fires the particles' `oncollision` sub-emitters. `group.setSpeed(speed, ?speedRand)` sets the speed particles are born with. Both apply from the next update / the next particle born
- A burst (`emitBurst`/`emitBurstAt`, or a sub-emitter) into a group with particles of its own (`count > 0`) not drawn yet starts that group first, as its first frame would: its own particles plus the burst's
- `group.emitFilter = (x:Float, y:Float) -> Bool` — filter particles by world-space spawn position (return `false` to discard). Works for both relative and non-relative groups
- `particles.worldAnchor : Null<h2d.Object>` — designated world-space anchor for `relative: false` groups. When non-null, non-relative emit position/velocity/scale/rotation bake into `worldAnchor`'s local frame (not full scene space) and the draw branch renders through `worldAnchor`'s transform. Set this on a per-emitter trail's `Particles` container with the scene's world-root so the trail stays anchored to the world during camera pan/zoom. Null (default) preserves legacy screen-space baking. Runtime-only — no DSL surface
- Existing `onEnd()` callback fires when last particle dies (default: `this.remove()`) — once per live → empty transition, not on every idle frame
- A container whose groups are all burst-driven (`count: 0`, fed by `emitBurst`/`emitBurstAt`) is idle between bursts, not done: `onEnd()` does not fire when a burst dies out, so one container serves every shot. Call `shutdown()` on it to have it end (and auto-remove) once its last particle dies. A container with at least one `count > 0` group ends as before once every particle is dead, including those of its `count: 0` sub-emitter groups
- Total visual clear time: `duration` (curve phase) + up to `maxLife` (natural die-off of remaining particles)

### Externally Driven

When `externallyDriven: true`, particles do not auto-update from the render loop. Game code drives the simulation:

```haxe
// Drive all externally-driven groups:
particles.advanceTime(dt);

// Or per-group:
group.advanceTime(dt);
```

---

## Layouts

Defined inside `layouts { ... }` block at the root of a programmable.

### Layout Entry Types

| Syntax | Description |
|--------|-------------|
| `#name point: x, y` | Single named position |
| `#name point: $grid.pos(x, y)` | Single position using grid coordinates |
| `#name list { point: x, y; ... }` | Explicit list of positions |
| `#name sequence($i: from..to) point: expr, expr` | Generated positions from range variable |
| `#name cells(cols: N, rows: N, cellWidth: N, cellHeight: N)` | Cell grid layout — `cols * rows` points in row-major order |

### Container Blocks

Containers scope coordinate systems and offsets for nested entries:

| Block | Description |
|-------|-------------|
| `grid: spacingX, spacingY { ... }` | Set grid coordinate system for children |
| `hexgrid: flat\|pointy(w, h) { ... }` | Set hex coordinate system for children |
| `offset: x, y { ... }` | Add offset to all children (cumulative, nestable) |

### Accessing Layout Points

| Syntax | Description |
|--------|-------------|
| `layout(layoutName)` | Position element at layout's single/first point |
| `layout(layoutName, $index)` | Position at indexed point (for list/sequence/cells) |

### Alignment (Edge-Relative Positioning)

Per-layout trailing modifier that changes the coordinate origin edge. Coordinates become insets from the specified edge of the screen/container.

```
#name <layout-type> align: <values>
```

| Value | Axis | Meaning |
|-------|------|---------|
| `right` | X | x measured from right edge (`screenWidth - x`) |
| `centerX` | X | x measured from horizontal center (`screenWidth/2 + x`) |
| `bottom` | Y | y measured from bottom edge (`screenHeight - y`) |
| `centerY` | Y | y measured from vertical center (`screenHeight/2 + y`) |
| `center` | X+Y | Shorthand for `centerX, centerY` |

These five are the only values. Left and top are the defaults when an axis is not named, and are not written: `left` or `top` in an `align:` is a parse error (`align: right, top` fails). Only one value per axis is allowed. Mixing two X values (e.g. `right, centerX`) or two Y values is an error. `center` cannot be combined with any other value (ambiguity error).

```manim
#hud point: 10, 10 align: right                # 10px from right edge, 10px from top
#status point: 0, 20 align: center             # centered on screen, 20px below center
#invGrid cells(...) align: right, bottom        # grid anchored from bottom-right
```

### Example

```manim
layouts {
    offset: 10, 20 {
        #pos1 point: 50, 100
        grid: 32, 32 {
            #slots sequence($i: 0..5) point: $grid.pos($i, 0)
        }
        hexgrid: pointy(25.0, 25.0) {
            #hexPattern list {
                point: $hex.cube(0, 0, 0)
                point: $hex.cube(1, -1, 0)
                point: $hex.cube(0, 1, -1)
            } align: right
        }
        #invGrid cells(cols: 4, rows: 3, cellWidth: 58, cellHeight: 58)
        #minimap point: 10, 10 align: right, bottom
    }
}

// Using layouts in programmable:
#myComponent programmable() {
    bitmap(...): layout(pos1)                              // single point
    bitmap(...): layout(minimap).offset(-80, 0)            // with offset suffix
    repeatable($i, layout("slots")) {                      // layout iterator
        bitmap(...): 0, 0                                  // children at 0,0 (iterator positions the wrapper)
    }
}
```

---

## Placeholder Types

| Type | Description |
|------|-------------|
| `callback("name")` | Content resolved by runtime callback |
| `callback("name", $index)` | Callback with index parameter |
| `builderparameter("name")` | Content from builder parameter |
| `error` | Show error marker |
| `nothing` | Empty/invisible placeholder |

---

## UI Components (Built-in Programmables)

These are pre-built UI components used through the builder/screen system.

| Component | Description |
|-----------|-------------|
| **Button** | Clickable button with text, hover/pressed states, disabled state |
| **Checkbox** | Toggle with checked/unchecked states |
| **Checkbox with text** | Checkbox combined with label text |
| **Slider** | Draggable value selector with custom range (int or float) |
| **Radio buttons** | Mutually exclusive selection group |
| **Dropdown** | Collapsible selection list with scrollable panel |
| **Scrollable list** | Scrollable list of selectable items with scrollbar. `setItems(newItems, selectedIndex=0, preserveScroll=false)`, `scrollToIndex()`, `clickMode`, disabled state; a scrollbar design with `status` and `#thumb` is dragged |
| **Scrollbar** | Dragged scrollbar (`UIMultiAnimScrollbar`): `#thumb`, optional `#track`/`#up`/`#down`, `status`/`disabled`, vertical or horizontal, pages on the track, `arrowStep`; `addScrollbar(builder, settings, panelLength, scrollableLength, position)` |
| **Progress bar** | Display-only value indicator (0-100); `value` changed in place on the built result, rebuilt whole only when the design cannot follow it |
| **Interactive** | Hit-test region with ID and optional typed metadata |
| **Draggable** | Drag-and-drop with drop zones, slot integration, swap mode |
| **Grid** | 2D grid (rect or hex) with cell state, drag-drop zones, card targeting |
| **Tabs** | Tab bar with per-tab content management, relative coordinates mode |

### Tabs Settings

| Setting | Category | Description |
|---------|----------|-------------|
| `buildName` | control | Tab bar programmable name (default: `"tabBar"`) |
| `tabButtonBuildName` | control | Tab button programmable name (default: `"tab"`) |
| `tabButton.*` | prefixed | Forwarded to tab buttons (e.g. `tabButton.width`, `tabButton.height`) |
| `tabPanel.width` | prefixed | Panel ninepatch width (→ `panelWidth` param) |
| `tabPanel.height` | prefixed | Panel ninepatch height (→ `panelHeight` param) |
| `tabPanel.contentRoot` | behavioral | Named element for relative coordinates (e.g. `contentArea`) |

When `tabPanel.contentRoot` is set, tab content coordinates are relative to the named element's position. Each tab gets its own `h2d.Layers` for proper layer support within the panel.

### Grid Component (`UIMultiAnimGrid`)

2D grid (rectangular or hexagonal) managing cell state, rendering, drag-drop, and card targeting.

| Config field | Description |
|-------------|-------------|
| `gridType` | `Rect(cellW, cellH, ?gap)` or `Hex(orientation, sizeX, sizeY)` |
| `cellVisualFactory` | `CellVisualFactory<T>` — factory for building cell visuals (required) |
| `originX`, `originY` | Grid root position |
| `snapPathName` | AnimatedPath for drop snap (null = instant) |
| `returnPathName` | AnimatedPath for drag cancel return (null = instant) |
| `swapPathName` | AnimatedPath for displaced item during swap (null = falls back to `returnPathName`, then instant) |
| `swapEnabled` | Enable swap semantics on occupied cell drops (default: false) |
| `swapAccepts` | `(cell, draggable) -> Bool` delegate for swap decision. When null, defaults to `isOccupied()` |
| `swapAnimContainer` | Parent container for in-flight swap visuals (null = grid root at high z-order) |
| `swapVisualProvider` | `(cell, data) -> Null<h2d.Object>` delegate for custom displaced-item visuals |
| `tweenManager` | Optional `TweenManager` for cell lifecycle animations (null = instant) |
| `rectOrigin` | Cell origin for Rect grids: `TopLeft` (default) or `Centered` (hit area centered on cell position) |
| `cellDragEnabled` | Cells with data become draggable on press (default: false) |
| `cellDragFilter` | `(col, row, data) -> Bool` filter for which cells can be dragged (null = all with data) |
| `cellDragContainer` | Parent container for drag visual (null = grid root at high z-order) |

**`DefaultCellVisualFactory` config** (`CellVisualFactoryConfig`): `cellBuildName` (programmable name), `?cellBuildDelegate`, `?highlightParam` (default `"highlight"`), `?statusParam` (default `"status"`), `?highlightDelegate`.

**`CellVisual<T>` interface** — wraps the visual representation of a grid cell:

| Method | Description |
|--------|-------------|
| `object:h2d.Object` | Scene graph object |
| `setHighlight(value)` | Set highlight state (e.g. `"none"`, `"accept"`, `"reject"`) |
| `setStatus(value)` | Set status state (e.g. `"normal"`, `"hover"`) |
| `beginUpdate(?data:T)` | Begin batch update — defers re-evaluation. Optional `data` for typed payload |
| `endUpdate()` | End batch update — applies all deferred changes |
| `getResult():Null<BuilderResult>` | Escape hatch for game-specific parameter access |

**Cell programmable contract:** Must have `col:int`, `row:int`, plus matching `highlightParam` (enum with "none"/"accept"/"reject") and `statusParam` (enum with `normal`/`hover`). Custom highlight values supported via `highlightDelegate` on factory config.

**Events** (`GridEvent` enum via `onGridEvent`): `CellClick`, `CellTargetEnter(cell, source)`, `CellTargetLeave(cell, source)` (`source` a `CellTargetSource`: `Mouse` for a plain hover, `Drag(draggable)` while a draggable is over the cell, `Card(cardId)` while a card's targeting arrow is), `CellDrop(cell, draggable, sourceGrid, sourceCell, ctx)`, `CellSwap(source, target, draggable, ctx)`, `CellDragStart(cell, draggable)`, `CellDragEnd(cell)`, `CellCardPlayed`, `CellDataChanged`. `CellDrop` includes `DropContext`: `ctx.accept()` / `ctx.reject()` controls snap vs return animation; `ctx.onComplete(cb)` fires after animation; `ctx.acceptWithPath(name)` / `ctx.rejectWithPath(name)` for custom paths. `CellSwap` includes `SwapContext`: `ctx.accept()` / `ctx.reject()`, `ctx.acceptWithSwapPath(name)` / `ctx.acceptWithPaths(snap, swap)` for custom paths, `ctx.onComplete(cb)` / `ctx.onSnapComplete(cb)`, `ctx.programmatic` flag (true for `swapCells()`, false for drag-drop). `CellDragStart`/`CellDragEnd` emitted by built-in cell drag (`cellDragEnabled`).

**Key API:** `addRectRegion(cols, rows)`, `addHexRegion(center, radius)`, `set(col, row, data, ?params)`, `get()`, `clear()`, `isOccupied()`, `forEach()`, `cellAtPoint(sceneX, sceneY)`, `sceneToHex(sceneX, sceneY)`, `cellPosition(col, row)`, `neighbors()`, `distance()`, `acceptDrops(draggable, ?filter)`, `registerAsCardTarget(cardHand, ?filter)`, `makeDraggableFromCell(col, row, ?visual)`, `linkDropTarget(target, ?accepts)`, `unlinkDropTarget(target)`, `UIMultiAnimGrid.linkGrids(a, b, ?accepts)`, `dispose()`.

**Grid layers:** `addLayer(name, {buildName, zOrder})`, `setLayer(col, row, name, ?params)`, `clearLayer(col, row, name)`, `clearLayerAll(name)`, `clearAllLayers()`, `getLayerVisual(col, row, name)`, `hasLayer()`. Base cells at z-order 0; layers at configurable z-orders. `removeCell()` auto-clears layers. **External objects:** `addExternalObject(obj, zOrder)` / `removeExternalObject(obj)`.

**Cell swap:** `swapCells(col1, row1, col2, row2, ?animated)` — swap data and visuals between two cells. Animated mode uses `swapPathName` (fallback: `returnPathName`) for both items. Emits `CellSwap` with `ctx.programmatic=true`. Drag-drop swap: when `swapEnabled=true` and a draggable drops on a cell with a source cell, the `swapAccepts` delegate (or `isOccupied()` by default) decides whether to emit `CellSwap` or fall through to `CellDrop`.

**Cell animations** (require `tweenManager`): `tweenCell(col, row, duration, props, ?easing)`, `addCellAnimated(col, row, ?data, ?params, duration, initProps, ?easing)`, `removeCellAnimated(col, row, duration, props, ?easing, ?onComplete)`. **Detach/reattach**: `detachCellVisual(col, row)` → `{object, data, sceneX, sceneY}`, `reattachCellVisual(col, row, ?obj)`. `tweenCell` returns a pooled `Tween` — keep `tween.generation` and cancel later with `Tween.cancelIfCurrent(tween, generation)`. `dispose()` cancels every cell tween and completes pending `removeCellAnimated` exits (object removed, `onComplete` called once), swap/snap animations, and accepted `acceptDrops` drops still snapping — each fires once, at the latest when the grid owning the animation is disposed (a linked target grid's callbacks can fire from the source grid). Removing the cell under an active built-in cell drag ends that drag (`CellDragEnd`).

### Common UI Settings

| Setting | Description |
|---------|-------------|
| `buildName` | Override programmable name for single-builder component |
| `text` | Button text content |
| `initialValue` | Starting value (checkbox; slider, in its `min`..`max`) |
| `min`, `max`, `step` | Numeric range (slider) |
| `direction` | `vertical`, `horizontal`, `auto` (slider: read from `#start`/`#end`); `vertical`, `horizontal` (scrollbar) |
| `arrowStep` | Content pixels an arrow click or wheel notch scrolls (scrollbar) |
| `ninepatch` | `stretch` or `tile`: how every nine-patch of the programmable fills unless it says itself |
| `width`, `height` | Dimensions |
| `font`, `fontColor` | Typography |
| `panelMode` | `scrollable` or `scalable` (dropdown, scrollable list) |
| `scrollSpeed` | Scroll velocity |
| `clickMode` | `"single"` or `"double"` — action event mode (scrollable list) |
| `prefix.setting` | Route setting to sub-builder (`item.font`, `scrollbar.thickness`) |
| `overlay.color` | Modal overlay color (`:color`, e.g. `#000000`) |
| `overlay.alpha` | Modal overlay opacity (`:float`, 0.0–1.0) |
| `overlay.fadeIn` | Overlay fade-in duration in seconds (`:float`) |
| `overlay.fadeOut` | Overlay fade-out duration in seconds (`:float`) |
| `overlay.blur` | Blur radius on underlying screens (`:float`, 0 = none) |

---

## Incremental Update Mode

When enabled, elements support efficient runtime updates without full rebuild:
- All conditional branches built simultaneously (non-matching set invisible)
- Expression-dependent properties tracked for targeted updates
- `setParameter()` re-evaluates only affected properties
- `beginUpdate()` / `endUpdate()` for batched parameter changes

Used by: dynamic refs, slider, scrollbar, parameterized slots, button, checkbox, tab button.

**Batch API on codegen instances.** `@:manim` codegen instances mirror `BuilderResult`'s batch API — `beginUpdate()` / `endUpdate()` / `batchMode` (a `(get, never)` flag). Between `beginUpdate()` and `endUpdate()`, typed setters (`setStatus`, `setDisabled`, …) update their backing field immediately but record the changed param NAME; `endUpdate()` replays the rebuild pass per changed param — the changed-param identity stays alive, so declared `transition {}` animations still fire, `@switch` arms rebuild only when a param they reference changed, and forced repeat rebuilds stay gated — then fires the rebuild listeners ONCE (matching the builder's changed-param set). Nesting `beginUpdate()` or an unbalanced `endUpdate()` throws. Outside a batch, setters apply immediately (non-batched behavior unchanged). A setter that throws inside a batch (an untracked param, a value of the wrong type) leaves the batch open on both backends: `endUpdate()` still applies the values set before and after it. In a batch with several transition params, each element animates with the alphabetically first of its own params changed anywhere in the batch, whatever order they were set in.

### Per-element tracked properties

The builder (incremental mode) and codegen paths both re-fire the listed properties on `setParameter`. Properties not listed are resolved once at construction.

| Element | Tracked on `$param` change | Frozen at construction |
|---------|----------------------------|-------------------------|
| `text` / `richText` | `text`, `color`, richText styles (`color`/`font`) and image tiles | font name, align, maxWidth, options |
| `bitmap` | `tileSource` (including `generated(color(w, h, color))`) | hAlign, vAlign |
| `ninepatch` | `width`, `height`, sheet, tile, `index:` (the cell reloaded into the same grid), `fps:` | mode (`stretch`/`tile`) |
| `graphics` | every element's color/size/radius/coords + element position | — |
| `pixels` | every shape's color/size/coords | — |
| `mask` | `width`, `height` | — |
| `flow` | `maxWidth`, `maxHeight`, `minWidth`, `minHeight`, `lineHeight`, `colWidth`, `padding*` (×4), `horizontalSpacing`, `verticalSpacing` | `layout`, `overflow`, `horizontalAlign`, `verticalAlign`, `debug`, `multiline`, `fillWidth`, `fillHeight`, `reverse`, 9-patch background |
| `interactive` | `width`, `height` | `id`, metadata keys and values |
| `stateanim` | `initialState` (fires `AnimationSM.play(newState)`), selectors (fire `AnimationSM.setState(name, value)`, keeping the frame where the animation's length allows), `frame:` / `progress:` (`seekFrame` / `seekProgress`; held there again after a replay or a state change) | filename, `hide => […]` (names only) |
| `stateanim(construct)` | `initialState` | sheet, animName, fps, loop, center |
| `tilemap(fill(…))` | `terrain`, `cols`, `rows` (the map made again in place, `refillTilemap`) | tileset, import |
| Common to every element | `pos`, `scale`, `rotate`, `alpha`, `tint`, `filter`, `blendMode` | — |

### Rejection of untracked-only params

If a `$param` is referenced **only** in a frozen slot (e.g. `interactive($w, $h, $myId)` and you call `setMyId`), both paths throw at the setter / dispatcher entry:

```
setParameter("<name>", ...) rejected: this param is referenced in
incremental-unsupported slot(s) [<reasons>]. Changing it would leave the
rendered state inconsistent. Either rebuild the programmable or avoid
runtime mutation of this param.
```

Builder and codegen both throw `BuilderError` with `code == "untracked_param"` (codegen from the generated setter). Params that appear in both tracked and frozen slots are also rejected (the tracked effect would apply while the frozen one would silently drift). Reasons surface the slot kind so the message is greppable: `interactive id`, `interactive metadata key`, `interactive metadata value`, `stateanim file`, `stateanim selector "<name>"`, `stateanim_construct animName "<key>"`, `stateanim_construct fps "<key>"`. **A `repeatable` / `repeatable2d` built again whole follows every parameter its body uses.** The body of a repeat whose count is a parameter (`step($n)`, `range(0, $boxes)`, an array parameter `array($v, $items)`) is built as a whole, nothing in it tracked on its own: so every parameter the body uses is a rebuild trigger of the repeat beside its count, on both backends — a health bar's fill (`graphics(rect(?($hp >= $i * 10 + 10) #0f0 : #444, …))` with `setParameter("hp", …)`), a palette colour, a text, a tile, a position, an interactive id, a `dynamicRef` target or argument, a `@()` gate: changing one makes the repeat's items again with the new value (the builder folds them into `repeatParamRefs`; codegen forces the `_rebuildRepeat_*` method past its scalar early-out). The same holds for a constant-count repeat whose body holds a `@()` gate on a parameter (the builder rebuilds it whole; codegen unrolls it and tracks each element). A rebuild makes the body's dynamicRefs, slots and interactives again, as a count change does (a screen's interactives resync). A parameterized slot's own parameters and an inner repeat's loop variables are not parameters of the enclosing repeat.

### Other `BuilderError` codes from `setParameter` / `beginUpdate` / `endUpdate`

| Code | When thrown |
|------|-------------|
| `"invalid_param_value"` | `setParameter(name, value)` on a declared param whose value is not one it takes (see Parameter Types, The values a parameter takes from code): a shape that converts to none (`null`, arbitrary objects), an enum name it does not declare or an index past its values, a number outside a range or a `uint` below 0, a bool other than 0/1, a number that is not one; builder and codegen alike, nothing changes. A build given such a value throws the same. Message names the param and rejected value. `acceptsParameterValue(name, value)` (BuilderResult and every `@:manim` instance) says beforehand whether a value is taken; widgets give a design only the status values it declares through `UIStatusTools.setStatus` (`pressed` → `hover` → `normal`, else `normal`) |
| `"unknown_param"` | `setParameter(name, value)` on a name the programmable does not declare; the message lists the ones it does. Code that drives an optional parameter asks `hasParameter(name)` first; the parameters each widget passes are listed with it in `docs/manim.md` (UI Components) |
| `"nested_begin_update"` | `beginUpdate()` called while already in batch — nested batching is not supported |
| `"unbalanced_end_update"` | `endUpdate()` called without a matching `beginUpdate()` |
| `"slot_disposed"` | `SlotHandle.setParameter` called on a handle whose enclosing subtree has been torn down (SWITCH arm swap, repeatable shrinkage). External code holding long-lived `SlotHandle` references across arm flips should re-fetch via `result.getSlot(name)` after each rebuild, or listen for the rebuild via `result.addRebuildListener` |
| `"slot_no_parameters"` | `SlotHandle.setParameter` called on a non-parameterized slot (declared as `#name slot { ... }` without a parameter list). Non-parameterized slots have no `IncrementalUpdateContext` to drive |

---

## Transition Declarations

Declare animated transitions for parameter changes inside programmable elements. When a parameter with a transition is changed via `setParameter()`, visibility changes are animated instead of instant.

The `transition { }` block is declarative and unconditional — `@` modifiers (conditionals, `@alpha`, `@scale`, …) on it are parse errors. The same applies to `settings { }` and `@final` declarations (a `@final` is always unconditional).

```manim
#button programmable(status:[normal,hover,pressed]=normal) {
    transition {
        status: crossfade(0.1, easeOutQuad)
    }
    @(status => normal)  bitmap(...): 0, 0
    @(status => hover)   bitmap(...): 0, 0
    @(status => pressed) bitmap(...): 0, 0
}
```

### Transition Types

| Type | Description |
|------|-------------|
| `none` | Instant visibility (default behavior) |
| `fade(duration, ?easing)` | One-sided alpha fade (showing element fades in, hiding fades out independently) |
| `crossfade(duration, ?easing)` | Sequential blend-through-zero: old fades out over `duration`, then new fades in over `duration` (total = 2 × `duration`) |
| `flipX(duration, ?easing)` | Scale X to 0 then back to 1 (half-duration each) |
| `flipY(duration, ?easing)` | Scale Y to 0 then back to 1 (half-duration each) |
| `slide(direction, duration, ?distance, ?easing)` | Position + alpha offset animation (distance defaults to 50px) |

### Slide Directions

`left`, `right`, `up`, `down`

### Requirements

- Must be inside a `programmable` body
- Parameter names must match declared parameters
- Requires `TweenManager` — auto-injected when using `ScreenManager.buildFromResource()` or when `MultiAnimBuilder.tweenManager` is set
- Falls back to instant visibility when no TweenManager is available
- Codegen path (`@:manim`): generates `CodegenTransitionHelper` with `setTweenManager(tm)` and `cancelAllTransitions()` methods; factory auto-injects `tweenManager` from `ProgrammableBuilder`. Every instance has `setTweenManager(tm)` (one with no transitions of its own too): it reaches its dynamicRef children and parameterized slots, as `BuilderResult.setTweenManager` does; the factory's `tweenManager` reaches the children it builds

### Behavior

- In-progress transitions are finished immediately when a new parameter change occurs
- Alpha, scaleX, scaleY, position values are saved before transition and restored on completion
- Works with incremental update mode (used by all UI controls)

---

## Interactive Event Filtering & Bind

### Event Filtering

Control which events an interactive emits via `events:` metadata:

```manim
interactive(200, 30, "myBtn", events: [hover, click])
interactive(200, 30, "tooltip-trigger", events: [hover])
```

| Flag | Events controlled |
|------|-------------------|
| `hover` | `UIEntering(?data)` + `UILeaving` |
| `click` | `UIClick` + `UIClickOther(button)` |
| `push` | `UIPush` + `UIClickOutside` + outside-click tracking |

Default: all events enabled. Omitting `events:` emits all event types.

**Buttons and fingers.** `UIPush` and `UIClick` are the left button's (a finger is the left button). A
release of another button on the interactive is `UIClickOther(button)` (1 right, 2 middle); its press
sends nothing. A finger held on an interactive for `UIInteractiveWrapper.longPressSeconds` (0.5 s) is a
long press: `UIClickOther(1)`, as a right click, and its lift gives no `UIClick`; a finger that slides off
first makes none, and the mouse never does. `longPress:float => s` in the interactive's metadata sets its
own (0: none). `screen.lastPointerKind` (`Mouse` / `Touch`) says what made the last press, move or release.

**Each finger is its own pointer** — `UIInteractiveEvent(event, id, metadata, pointer)`: `pointer` is a
`Pointer` (`bh.ui.controllers.UIController`): `Pointer.mouse`, or a finger from its press to its lift
(`pointer.kind == Touch`, `pointer.id` the touch id; one object per finger on the screen, so `==` tells
two fingers apart). Every pointer has its own hover, capture and press: one finger holds a button while
another drags a slider. An element hears `OnEnter` when the first pointer comes over it and `OnLeave`
when the last leaves; the cursor follows the mouse. A press's outside click is its finger's: another
finger's tap elsewhere does not release it (once its finger has lifted, any release does). One drag per
component: the finger that starts a card hand's, a grid cell's, a draggable's, a slider's or a scrollbar
thumb's drag owns it; other pointers are ignored by that component until it ends.
`PointerEvent.current` is the pointer of the event being handled (for a component's `onMouseMove(x, y)`).

### autoStatus Metadata (Screen Auto-Wiring)

Auto-wire Normal→Hover→Pressed state management at screen level — no manual `UIRichInteractiveHelper` needed:

```manim
interactive(200, 30, "shopBtn", autoStatus => "status", events: [hover, click, push])
```

When `screen.addInteractives(result)` detects `autoStatus` metadata, it automatically creates an internal `UIRichInteractiveHelper` and wires hover/press/leave state transitions. Events still reach `onScreenEvent()` for game logic.

Advanced: `screen.getAutoInteractiveHelper()` returns the internal helper for `setDisabled()`, `setParameter()`, etc.

### Bind Metadata (Manual Wiring)

For custom state management (e.g., `UICardHandHelper`), use `bind` with a manually-created `UIRichInteractiveHelper`:

```manim
interactive(200, 30, "shopBtn", bind => "status", events: [hover, click, push])
```

`UIRichInteractiveHelper.register(result, ?prefix, metadataKey)` scans interactives for the given metadata key (default: `"bind"`) and auto-wires state transitions. The key `"autoStatus"` is reserved and throws if used manually.

With a prefix, bindings are keyed `'<prefix>.<identifier>'` — pass that full id to `setHoverState` / `resetState` / `setDisabled`. `getBindingIds(prefix, out)` fills `out` with the ids registered under a prefix.

**Important:** An interactive cannot have both `autoStatus` and `bind` — `register()` throws if the screen already manages the interactive via `autoStatus`.

### Cursor Metadata

Set cursor for interactive elements via `cursor` metadata:

```manim
interactive(200, 30, "buyBtn", cursor => "pointer")
interactive(200, 30, "dragArea", cursor => "move", cursor.hover => "move", cursor.disabled => "default")
```

| Key | Description |
|-----|-------------|
| `cursor` | Base cursor (fallback for all states). Default: `CursorManager.getDefaultInteractiveCursor()` |
| `cursor.hover` | Cursor when hovered. Default: same as `cursor` |
| `cursor.disabled` | Cursor when disabled. Default: `CursorManager.getDefaultCursor()` |

Pre-registered cursor names: `default`, `pointer`/`button`, `move`, `text`, `hide`/`none`. Register custom cursors via `CursorManager.registerCursor("name", cursor)` (a name taken by code or another file is an error; an OS cursor's may be replaced once).

The controller sets the hovered element's cursor on every move and every frame, so a cursor that follows the element's state (`cursor.disabled` once it is disabled) changes without the mouse leaving it; it calls `hxd.System.setCursor` only when the cursor changed. `CursorManager.setOverrideCursor(cursor)` shows one cursor whatever is hovered until `setOverrideCursor(null)` (the card hand's hidden cursor while it targets, `hideCursorWhileTargeting`).

### Event Priority

Control event dispatch order when interactives overlap via `eventPriority` metadata:

```manim
interactive(200, 30, "overlay", eventPriority:int => 10)
interactive(200, 30, "background", eventPriority:int => 0)
```

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `eventPriority` | `int` | `0` | Higher values receive events first when overlapping |

When multiple interactives overlap at the cursor position, `UIDefaultController` sorts by `eventPriority` (descending); among equal priorities the one drawn on top comes first (the later in the scene's draw order: a higher layer of an `h2d.Layers`, a later sibling, a child over its parent), wherever it is declared, and registration order decides only for two with no draw order between them. By default, the first element consumes the event (no bubbling). So a full-screen blocker declared before the buttons drawn over it does not take their clicks, and an interactive meant to catch what the others miss is declared first or given a lower `eventPriority`.

**A finger is a pointer at its own place** — a touch's press, move and release are placed where the finger is (`hxd.Event.relX`/`relY` through the scene), not where the mouse last was. A press arrives first (`OnEnter`, so a hover state and a `#ui` hover sound come with a tap) and a lift leaves (`OnLeave`), so nothing stays lit after the finger is gone. Each finger has its own hover: an element is entered by the first pointer over it and left by the last.

**Only what shows takes the pointer** — an element (a widget or an interactive) whose object or any parent of it is not visible is not under the pointer: a click, a move, the wheel and a key pass to the next one there (`UIDefaultController.isShown(object)`). So two controls swapped in one place (Deal and Hit, Play and Pause, one hidden with `getObject().visible = false`) need no check of which sent the click, and an interactive in an `@()` arm that is not shown takes none. A widget that holds the mouse (a slider dragged) keeps it until its release, as before.

**Priority tier constants** (`UIEventPriority` class):

| Constant | Value | Usage |
|----------|-------|-------|
| `Content` | 0 | Normal screen content — buttons, lists, interactives |
| `Overlay` | 100 | Floating overlays — dropdown panels, tooltips, popovers |
| `Modal` | 200 | Modal dialogs — above all other UI |

Use arithmetic for fine-tuning: `UIEventPriority.Overlay + 2`. Built-in components automatically use appropriate tiers:
- **Dropdown** sets `Overlay` when panel opens, `Content` when closed
- **PanelHelper** sets `Overlay` on all panel interactives at registration time

`UIInteractiveWrapper.eventPriority` is publicly writable for programmatic override after construction.

### Event Bubbling

Event handlers can pass events through to the next overlapping element by setting `wrapper.consumed = false` in `onEvent()`:

```haxe
public function onEvent(wrapper:UIElementEventWrapper):Void {
    // Handle event...
    wrapper.consumed = false; // pass through to element below
}
```

- `consumed` defaults to `true` — existing elements consume events without code changes
- Hover (enter/leave) is always single-element (topmost only, no bubbling)
- Click, release, key, and wheel events support bubbling
- `UIElementPriority` is an opt-in interface — elements without it default to priority 0

---

## Macro Code Generation

| Macro | Description |
|-------|-------------|
| `@:manim("file", "name")` | Generate typed factory and instance classes from programmable |
| `@:data("file", "name", "pkg")` | Generate typed record classes from data block |
| `@:data("file", "name", "pkg", reads)` | The same, counting its values' reads: `readsSince()` (`"fear.seconds" => 3`, `tiers[1].name`, `all[agree].cost`) since `resetReads()`; `-D manim_data_reads` for every `@:data` of the build. Both statics exist without counting and say nothing |
| `@:build(ProgrammableCodeGen.buildAll())` | Trigger code generation on class |

Generated factories provide type-safe `create()`, `createFrom()`, parameter setters, and element accessors.

---

## What a File Needs (`ManimNeedsTools.needsOf`)

Every outside name a `.manim` file reaches for, from the parse alone, so a tool can copy exactly what a file uses (an art library's take). Nothing is loaded: no app, no window, no resource loader, on HashLink and on JS alike.

A name written through a `$reference` is listed by every value it can have: each value of an enum, bool or range parameter (`"btn_" + $style` over `style:[a, b]` is `btn_a`, `btn_b`; `'lvl_${$lvl + 1}'` over `lvl:1..3` is `lvl_2` to `lvl_4`; a bool is `0`/`1`, as the builder writes it), a `@final`'s value, both arms of a `?(…) a : b`, and for a parameter that can be given any value (a string, a number) its default and what this file's `staticRef`s and `dynamicRef`s pass it, with `fromParameters` set. At most 64 values a name; past that it is not known.

```haxe
import bh.multianim.MacroManimParser;
import bh.multianim.ManimNeeds;

final result = MacroManimParser.parseFile(text, "file.manim", null);   // no loader: imports are kept as names
final needs:ManimNeeds = ManimNeedsTools.needsOf(result);
```

| Field | What it lists |
|-------|---------------|
| `sheets:Map<String, Null<Array<String>>>` | An atlas by name with the cells named in it: `sheet("ui", "button")`, a nine-patch, a text image, a cursor, a stateanim construct, a tileset's atlas with its terrain, side and layer cells (what `tilemap(name)` and `tilemap(fill(…))` place needs nothing more: its tileset is listed where it is defined, an imported one in the import's own needs; a map's layer with no `sheet:` over an imported tileset is in `importCells`). `null` cells is the whole sheet: a cell that is an expression over a parameter that can be given any value or over a loop variable, a `tiles($b, $t, "sheet")` iterator, an autotile `sheet:` + `prefix:`, an inline atlas cut out of a sheet. A sheet the file defines itself (`#name atlas2`) is not a need |
| `tiles:Array<String>` | Image files: `file("x.png")`, an autotile's or an inline atlas's `file:`, a palette image |
| `fonts:Array<String>` | `text()`/`richText()` fonts, their styles and `autoFit` fonts, a generated tile's font, `$ctx.font("name")` wherever a value is written, a `font` setting a widget is given (`settings { font => "m6x11" }`, `item.font => "…"`) |
| `anims:Array<String>` | `.anim` files: `stateanim("file.anim", …)`, a particle group's `animFile`, a `stateanim($b, "file.anim", …)` iterator, `extraPoint("file.anim", …)` |
| `imports:Map<String, String>` | Alias to path of every `import "file" as "alias"` (`MultiAnimResult.importPaths`, kept with or without a loader; `imports` holds the loaded files when there is one) |
| `importCells:Map<String, Map<String, Array<String>>>` | The cells a map's layer with no `sheet:` takes from an imported tileset's atlas (`tileset: external(world), ts` with `layer props { legend { "s": skull } … }`), by the import's alias, then the tileset's name: `["world" => ["ts" => ["skull"]]]`. The atlas is named in the imported file, so a tool that reads it lists these under that atlas |
| `filters:Array<String>` | Custom filters by name (lower case, as parsed), registered in code with `FilterManager` |
| `cursors:Array<String>` | Cursors an interactive names (`cursor => "sword"`, `cursor.hover`, `cursor.disabled`) that are neither `CursorManager`'s own (`pointer`, `move`, `text`, …: `ManimNeedsTools.BUILT_IN_CURSORS`) nor in the file's `#name cursor { }` blocks; lower case, as `CursorManager` keeps them |
| `fromParameters:Bool` | A name could not be listed whole: an expression over a parameter that can be given values other than those listed (a string or number parameter), over a loop variable, or worked out in a way the parse does not follow. A cell so is its sheet whole (`null` cells); a sheet whose own name cannot be known is not listed |
| `sounds:Array<String>` | Full names `bank.sound` the file plays: a widget's `settings { sound.<key> => "…" }`, an interactive's `sound.<key> => "…"` metadata, a screen's `settings { ambience => "…" }` (`none` names nothing) |
| `music:Array<String>` | Full names `bank.track` a screen's programmable names with `settings { music => "…" }`, and those a jukebox's keys play: a widget's `settings { music.click => "…" }`, an interactive's `music.click => "…"` metadata (such a key plays no `ui.click`, so it is not in `uiSounds` for it) |
| `soundFiles:Array<String>` | The files the file's own `#name sounds { }` (`file:`, `files:`, a layer's) and `#name music { }` (a track's `file:`) blocks name. A `#name mix { }` block is the game's, not a need |
| `uiSounds:Array<String>` | The keys of the `#ui` sounds bank the file's widgets and interactives play by default, having no `sound.<key>` of their own. The parse does not know which widget the host makes of a programmable, so it goes by the parameters each widget passes: an `interactive()` plays `click` (not with `events:` that leave clicks out); a programmable with `status` and `buttonText` (a button) `hover` and `click`; with `status` and `checked` (a checkbox, or a tab or radio button, whose tabs and radio group send a change) `toggle` and `change`; with `status` and `panel` (a dropdown) `open`, `close` and `change`; with `status`, `value` and `size` (a slider), with `scrollPosition`, `scrollableHeight` and `panelHeight` (a scrollbar), or with `status`, `title` and `selected` (a list's item) `change`; any other (a text input, a card, a grid cell) none. The runtime plays what the widget sends (`UIScreenBase.playWidgetSound`), so this is at most what a widget of it could play |

Arrays are sorted and without repeats. A `.anim` file's counterpart is `ManimNeedsTools.animNeedsOf(parsed.loaded())` (`AnimNeeds`: its `sheet:` with every frame name its playlists and layers write, `${state}` expanded over the file's states; its `file:` images; the `bank.sound` names of its `sounds { }` block, the held ones too); see `docs/anim-reference.md`. Nothing here is validated against what exists: that is the builder's, with a loader.

---

## Exports and Doc Comments (`MultiAnimResultTools`)

Two things a file (a pack) writes for whoever reads it, kept by the parse and acted on by nothing: which root blocks it gives (`export`), and what each block, parameter and choice is for (`///`).

```manim
/// A knight that walks and stands.
/// Drawn from two boxes.
#knight export programmable(
    /// What the knight is doing
    state:[
        idle,  /// stands still
        walk   /// 4 frames at 8 fps
    ] = idle,
    hp:uint = 3, /// hit points, at most 9
    w:uint = 10
) {
    ...
}

/// A helper the pack keeps to itself: not exported, placed and imported as before
#helper programmable(n:uint = 1) { ... }
```

### `export`

| | |
|---|---|
| Where | Between a root block's `#name` (and its `(updatable)`, if any) and its kind: `#name export programmable(…)`, `#name export data {…}`, and so for `palette`, `curves`, `paths`, `animatedPath`, `particles`, `layouts`, `atlas2`, `autotile`, `tileset`, `tilemap`, `cursor`, `sounds`, `mix`, `music`: any root block. Any case (`Export`), as every keyword |
| Kept | `node.exported = true` on the block (absent on every other node); its name in `MultiAnimResult.exports`, in the order written |
| Does | Nothing: every block builds, is placed and is imported as before, exported or not (a pack reader is what may hold to it). A file with no `export` parses as it did |
| No name taken | `export` was never a kind, so `#export programmable()` is still a block named `export` (`#export export programmable()` exports it), and an element, parameter, choice or data field may be called `export` |
| Errors | `export` on an element inside a block (`#b export bitmap(…)`, `export bitmap(…)`), and `export` without a `#name` before it (`export curves {…}`, `export #b …`) |

### `///` doc comments

| | |
|---|---|
| A doc comment | A line comment of exactly three slashes. `//` and `////…` (a ruled line) are plain comments, and so is `///` in a block comment, a string or a `${…}` |
| What it documents | A root block: the `///` lines directly above its `#name` (or above an unnamed root definition: `curves {}`, a root `@final`). A parameter (of a programmable or a parameterized slot) and a choice of an enum parameter: the `///` lines directly above it, and one `///` trailing it on the line where it ends, right after it or after the comma that follows it |
| Directly above | Each line right above the next and the last right above the thing: a blank line or any other line (a `//` comment too) between breaks the run, so a file's header comment is no block's |
| Its text | `///` and one space after it are taken off, and trailing whitespace (a CRLF file's `\r`); several lines join with `\n`, the lines above before a trailing one; blank `///` lines inside are kept, at either end dropped |
| Documenting nothing | A `///` anywhere else (above `version:` or an `import`, in a block's body, after a programmable's `)`, in an expression) is a comment like any other. A trailing doc is one line: a `///` line under it is the next thing's |
| Kept | `node.doc` (a root block), `Definition.doc` (a parameter), `Definition.choiceDocs` (choice → doc, only the choices that have one); each absent when there is none |

### Reading them

```haxe
final result = MacroManimParser.parseFile(text, "pack.manim", null);   // no loader needed
MultiAnimResultTools.exportedNames(result);                    // ["knight"] (a copy; result.exports is the same)
MultiAnimResultTools.docOf(result, "knight");                  // "A knight that walks and stands.\nDrawn from two boxes."
MultiAnimResultTools.docOf(result, "knight", "hp");            // "hit points, at most 9"
MultiAnimResultTools.docOf(result, "knight", "state", "walk"); // "4 frames at 8 fps"
```

`docOf` is null when there is no doc, or no such block, parameter (of a programmable) or choice. `MultiAnimResultTools.soundDocOf(result, "fx", "hit")` is a sound's of a `sounds` block (its first variant with one) or a track's of a `music` block. A builder has the same: `builder.exportedNames()`, `builder.docOf(block, ?param, ?choice)`, `builder.soundDocOf(block, name)`, and `builder.getParameterDefinitions(name)` gives the definitions with their `doc` and `choiceDocs`. The LSP shows a block's, a parameter's, a choice's, a sound's and a track's doc on hover, marks exported blocks `export` in the outline, and completes and explains `export`.

---

## Card Hand Config (`CardHandConfig`)

All fields are optional. Used with `UICardHandHelper` / `addCardHand()`.

### Layout

| Field | Type | Description |
|-------|------|-------------|
| `layoutMode` | `HandLayoutMode` | `Fan`, `Linear`, or `PathLayout` |
| `anchorX` | Float | Hand anchor X position |
| `anchorY` | Float | Hand anchor Y position |
| `cardWidth` | Float | Card width for layout calculations |
| `cardHeight` | Float | Card height for layout calculations |

### Fan Layout

| Field | Type | Description |
|-------|------|-------------|
| `fanRadius` | Float | Arc radius for fan spread |
| `fanMaxAngle` | Float | Maximum total angle of fan arc |

### Linear Layout

| Field | Type | Description |
|-------|------|-------------|
| `linearSpacing` | Float | Horizontal spacing between cards |
| `linearMaxWidth` | Float | Maximum total width — cards compress spacing to fit |

### Path Layout

| Field | Type | Description |
|-------|------|-------------|
| `layoutPathName` | String | Name of path in `paths{}` block |
| `layoutPath` | `Path` | A path made in code, used in place of `layoutPathName`'s; `hand.setLayoutPath(path)` changes it on a live hand (null goes back to the named one; a hand not `PathLayout` throws, and so does the constructor given one) |
| `pathSpreadInPixels` | Bool | `hoverNeighborSpread` in pixels along the path (the next card moves that far along it). Default false: 0.0025 of the path a pixel, whatever its length |
| `pathDistribution` | `PathDistribution` | `EvenArcLength` (uniform visual spacing) or `EvenRate` (equal rate increments) |
| `pathOrientation` | `PathOrientation` | `Tangent`, `Straight`, or `TangentClamped(maxDeg)` |

### Hover

| Field | Type | Description |
|-------|------|-------------|
| `hoverPopDistance` | Float | Pop distance on hover, along the card's normal: up in `Linear`; along the card's up axis in `Fan` (out from the fan's centre); left of the path's direction in `PathLayout` (up for a hand drawn left to right, the card's up axis with `Tangent`) |
| `hoverScale` | Float | Scale multiplier on hover |
| `hoverNeighborSpread` | Float | Extra spacing pushed to neighbor cards during hover |

`hoverPopDistance`, `hoverScale`, `hoverNeighborSpread`, `pathSpreadInPixels` and `arrowSegmentSpacing` are also fields of a live `UICardHandHelper`: set one and the hand is laid out again where its cards rest (`arrowSegmentSpacing` above 0, else an error).

### Targeting

| Field | Type | Description |
|-------|------|-------------|
| `targetingThresholdY` | Float | Legacy: auto-creates full-width zone above `anchorY - threshold` (default: 100) |
| `targetingZones` | `Array<TargetingZone>` | Explicit zones — `{id, x, y, w, h}` rects in handContainer local space. Replaces threshold when set |

### Card-to-Card

| Field | Type | Description |
|-------|------|-------------|
| `allowCardToCard` | Bool | Enable card-to-card combining interactions |
| `cardToCardHighlightScale` | Float | Scale applied to target card during card-to-card hover |
| `cardToCardHoverPop` | Bool | Pop the target card upward during card-to-card hover |
| `cardToCardHoverScale` | Bool | Scale the target card during card-to-card hover |
| `cardToCardSpread` | Bool | Spread neighbor cards when hovering over a card-to-card target |

### Pile Positions

| Field | Type | Description |
|-------|------|-------------|
| `drawPilePosition` | `FPoint` | Off-screen origin for draw animations |
| `discardPilePosition` | `FPoint` | Off-screen destination for discard animations |

### Layers

| Field | Type | Description |
|-------|------|-------------|
| `handLayer` | `LayersEnum` | Scene layer for the hand container |
| `dragLayer` | `LayersEnum` | Scene layer for dragged cards and targeting arrow |

### Animation Paths

| Field | Type | Description |
|-------|------|-------------|
| `drawPathName` | String | `animatedPath` name for draw animation (null = instant). Uses tracking: endpoint dynamically follows the card's layout position each frame, handling concurrent draws gracefully |
| `discardPathName` | String | `animatedPath` name for discard animation (null = instant) |
| `returnPathName` | String | `animatedPath` name for return-to-hand animation (null = instant) |
| `rearrangePathName` | String | `animatedPath` name for rearrange animation (null = instant) |

### Targeting Arrow (Segmented Chain)

The targeting arrow renders as a **chain of `.manim` programmable instances** placed evenly along a Stretch-normalized path from the card's origin to the cursor (or snapped target).

| Field | Type | Default | Description |
|-------|------|---------|-------------|
| `arrowSegmentName` | String | null | Programmable name for arrow body segments (receives `valid:bool`) |
| `arrowHeadName` | String | null | Programmable name for arrow tip (receives `valid:bool`) |
| `arrowPathName` | String | null | Path name for arrow curve shape |
| `arrowSegmentSpacing` | Float | 25.0 | Pixel spacing between segments |

Segments are placed at evenly-spaced rates along the path, rotated to follow the tangent. The head is placed at the endpoint. Max 30 segments. When `arrowSegmentName` is null, no arrow visual is drawn (target detection still works). Both segment and head programmables must accept a `valid:bool` parameter for valid/invalid target state.

### Other

| Field | Type | Description |
|-------|------|-------------|
| `interactivePrefix` | String | Prefix for card interactive IDs (default: `"card"` plus a number counted across every card hand made in the process: `card0`, `card1`, …; each card is `<prefix>_<n>`) |
| `onCardBuilt` | `(CardId, BuilderResult, h2d.Object) -> Void` | Callback after each card is built — customize via `result.getSlot()`, `result.setParameter()` |

---

## Screen Manager

### `SceneLayerConfig`

Configures scene layer ordering for `ScreenManager`. All fields optional. Passed to `new ScreenManager(app:hxd.App, ?loader, ?sceneLayerConfig)`.

| Field | Type | Default | Description |
|-------|------|---------|-------------|
| `content` | Int | 2 | Main game screen layer |
| `master` | Int | 4 | Persistent overlay screen layer (e.g. top bar) |
| `overlay` | Int | 5 | Modal darkening overlay layer |
| `dialog` | Int | 6 | Modal dialog screen layer |

**Validation:** Must satisfy strict ordering `content < master < overlay < dialog`. Throws at construction if violated.

### Screen Data Passing

`switchTo()` and `modalDialogWithTransition()` accept an optional `data:Dynamic` parameter that is delivered to the target screen via the `UIEntering(?data)` event:

```haxe
// Sending data:
screenManager.switchTo(shopScreen, {itemId: 42, category: "weapons"}, Fade(0.3));
screenManager.modalDialogWithTransition(confirmDialog, this, "confirm", {action: "delete"}, SlideUp(0.3));

// Receiving data in target screen's onScreenEvent:
case UIEntering(data):
    if (data != null) {
        var itemId:Int = data.itemId;
        // use data...
    }
```

## ScreenShakeHelper

Additive screen shake for impact feedback. File: `src/bh/ui/ScreenShakeHelper.hx`. Construct with `new ScreenShakeHelper(target:h2d.Object)`.

| Method | Description |
|--------|-------------|
| `shake(intensity, duration)` | Linear-decay shake |
| `shakeDirectional(intensity, duration, dirX, dirY)` | Axis-masked shake (1.0 full / 0.0 none) |
| `shakeWithCurve(intensity, duration, curve)` | Custom decay curve — curve receives `remaining` ratio 0..1, returns factor |
| `update(dt)` | Drive decay; call from game loop |
| `stop()` | Cancel and remove residual offset |
| `isShaking` | Query active state |

Concurrent shakes stack additively (explosion + hit). Applies per-frame offsets as *deltas* so gameplay movement (camera, layout, animation) is not fought back to a captured baseline. Uniform jitter via `hxd.Rand`. No per-frame allocations. Works with curves loaded from `.manim` `curves {}`: pass `builder.getCurve("name").getValue`.

## FloatingTextHelper

AnimatedPath-driven floating text manager for damage numbers, heal text, status effects. File: `src/bh/ui/FloatingTextHelper.hx`. Construct with `new FloatingTextHelper(?parent:h2d.Object)`.

| Method | Description |
|--------|-------------|
| `spawn(text, font, x, y, animPath, ?color, absolutePosition)` | Spawn text instance driven by an `AnimatedPath` |
| `spawnObject(obj, x, y, animPath, absolutePosition)` | Spawn arbitrary `h2d.Object` |
| `update(dt)` | Advance all active instances; auto-removes on completion |
| `clear()` | Remove all instances immediately |
| `count` | Active instance count |

**Position modes:**
- `absolutePosition = false` (default): AnimatedPath position is an offset from `(x, y)`. Use with `Anchor` normalization.
- `absolutePosition = true`: AnimatedPath position IS world coordinates. Use with `Stretch(startPoint, endPoint)` normalization.

**Applied state:** position, alpha, scale, rotation. Color applied to `h2d.Text` when a `colorCurve` is active on the path. `onComplete` callback on the path fires when done; completed instances auto-removed from manager and scene.

## Interaction Controllers

Modal interaction controllers for common targeting/selection flows. Extend `UIDefaultController` to inherit hover/cursor/outside-click while overriding specific interactions. Files in `src/bh/ui/controllers/`.

**Base — `UIInteractionController`:**
- `complete(result)` / `cancel()` — deferred to next `update()` frame
- `onActivate()` / `onDeactivate()` — lifecycle hooks
- Escape and right-click cancel built-in
- Static `start()` methods on each subclass push the controller and wire result → `popController()`

**`UISelectFromHandController`** — click cards to select/deselect.

| Config field | Description |
|--------------|-------------|
| `minCount` / `maxCount` | Selection bounds |
| `filter` | Per-card predicate (dims non-selectable) |
| `selectedParam` | Card param name to toggle (e.g. `"selected"`) |
| `selectedValue` / `deselectedValue` | Values to set on that param |
| `autoConfirm` | Auto-confirm when `maxCount` reached |

Suppresses drag during selection (`canDragCard = _ -> false`). Restores visual state + drag on deactivation. API: `confirm()`, `getSelectedCards()`, `getRemainingCount()`.

```haxe
UISelectFromHandController.start(this, cardHand, {maxCount: 2}, (result) -> {
    if (result != null) discardCards(result.cards);
});
```

**`UIPickTargetController`** — pick a target from interactives, grid cells, or cards.

| Config field | Description |
|--------------|-------------|
| `validTargetIds` / `targetPrefix` / `filter` | Interactive targets |
| `grid` / `cellFilter` | Grid cell targets (highlights valid cells) |
| `highlightParam` / `highlightValue` / `highlightResetValue` | The cell parameter a valid cell is set on while picking and the values (defaults `highlight`, `accept`, `none`: the grid's cell contract) |
| `cardHand` / `cardFilter` | Card targets |

Intercepts `UIInteractiveEvent(UIClick, ...)` for interactives/cards and overrides `handleClick()` with `grid.cellAtPoint()` for grid cells. Routes mouse move to grid for hover feedback. Result: `PickTargetResult` enum — `TargetInteractive(id)`, `TargetCell(col, row)`, `TargetCard(cardId)`.

```haxe
UIPickTargetController.start(this, {grid: hexGrid, cellFilter: (c, r) -> hexGrid.isOccupied(c, r)}, (result) -> {
    if (result != null) switch result {
        case TargetCell(c, r): attack(c, r);
        default:
    }
});
```

**Composable:** controllers can chain — `start()` one controller in the callback of another.

**CardHandHelper additions for controllers:** `findCardIdByInteractiveId(id)`, `isCardInHand(cardId)`.
