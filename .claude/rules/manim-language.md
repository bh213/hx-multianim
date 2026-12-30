# .manim Language Quick Reference

## Programmable Elements

```manim
#name programmable(param:type=default) {
  transition {
      param: crossfade(0.1, easeOutQuad)
  }
  @(condition) element(params): x,y
}
```

**Parameter types**: `uint`, `int`, `float`, `bool`, `string`, `color`, `tile`, enum (`[val1,val2]`), range (`1..5`), flags (`flags(N)`, N bits; a bare `flags` is a parse error)

**Values from code** (`bh.multianim.ParamValues`, DEC-4, builder and codegen alike): an enum by name or checked index, a number or bool whose text is a choice being that choice (`200` of `[100,200,300]`); a number as a number or its text (NaN and the infinities are none, on every platform), a range within its bounds and a `uint` not below 0 (a default outside is a parse error); a bool as a Bool, 0/1 or its words; a string as any value, made text. Anything else is `BuilderError` `invalid_param_value`, nothing changed; codegen's refusals carry the builder's codes (`unknown_param`, `untracked_param`).

**Root-level properties on `programmable()`**: `pos:`, `scale:`, `rotate:`, `alpha:`, `filter:`, `blendMode:` may appear at the programmable body root (not just on child elements). Honoured identically in builder and codegen paths (prior to strict-D fix, codegen ignored them — see CHANGELOG). `$param`-dependent values re-fire on `setParameter()`. `pos:` composes additively with runtime `setPosition(x, y)` — the `.manim` offset stays as the origin. **`tint:` is NOT valid at the root**: the programmable root is an `h2d.Layers` (a non-Drawable, no `color`), so a root-level `tint:` now throws a `BuilderError` (`code="tint_requires_drawable"`) in both builder and codegen instead of silently no-oping. Put `tint:` on a Drawable child (`bitmap`/`text`/…) or `apply { tint: }` onto one.

**Color format (strict-D)**: Internal storage is Heaps `0xAARRGGBB`. CSS `#` forms bake `0xFF` alpha on 3/6-digit shorthand (`#FF0000` → `0xFFFF0000`), alpha preserved on 8-digit `#RRGGBBAA`. Heaps `0x` forms preserve every byte verbatim — `0xFF0000` is transparent red (top byte = 0), not opaque. `transparent` / `0x00000000` is reachable from runtime code (`setColor(0)` no longer gets clobbered to opaque black). Migration from pre-strict-D: any `0xRRGGBB` literal meant for opaque → use `#RRGGBB` or `0xFFRRGGBB`. The alpha is drawn as written (DEC-9) by `generated(color(…))`, `graphics()` fills and lines and `text`/`richText` (`color.w`), in both backends, so a `:color` param set from code needs `0xFFRRGGBB`; game code's `solidTile`/`TileHelper.generatedRectColor` still read a zero top byte as opaque.

**Transition types**: `none`, `fade(duration, ?easing)`, `crossfade(duration, ?easing)`, `flipX(duration, ?easing)`, `flipY(duration, ?easing)`, `slide(direction, duration, ?distance, ?easing)` (directions: `left`, `right`, `up`, `down`; distance defaults to 50px). Requires TweenManager (auto-injected via ScreenManager). Falls back to instant without TweenManager.

## Common Elements

| Element | Description |
|---------|-------------|
| `bitmap(source, [center])` | Display image. Source can be wrapped: `center(source)` or `pivot(x, y, source)` |
| `text(font, text, color, [align, maxWidth, options])` | Simple text element (plain `h2d.Text`). Options: `letterSpacing`, `lineSpacing`, `lineBreak`, `dropShadow*`, `autoFit` |
| `richText(font, text, color, [align, maxWidth, options])` | Rich text with `[markup]`, `styles:`, `images:` (always `h2d.HtmlText`). Options: same as text + `styles:`, `images:`, `condenseWhite` |
| `ninepatch(sheet, tile, w, h [, stretch\|tile] [, index: n] [, fps: n])` | 9-patch scalable: tiled by default, `stretch` for art drawn to stretch (`settings { ninepatch => stretch }` a programmable's default; a `flow(background:)` stretches unless told `tile`); sheet and tile are string expressions (`"button_" + $style`); `index:` a frame of an indexed name, `fps:` the frames in a loop |
| `#name cursor {...}` | Bitmap cursors from tiles, registered by name when the file (or a file importing it) loads: `pointer: sheet("ui", "hand"), hot: 3, 1` — then `cursor => "pointer"` on an interactive finds it |
| `#name ext point(file, input: value, …)` | An integration point a library installs (`Extensions.register`, described by `ExtCatalog`): an element like any other (`#name[$i]`, arms, flow, `tint:`); an input bound to a `$param` set in place, never rebuilt, only on a change of value (in a `@switch` arm too; an iteration of a repeat counted by a param is built again, its element's `dispose()` called: the engine calls it where an element is gone for good, a dropped result's frees GPU resources in `onRemove`); an unbound one game code's; bounds what it draws, `size: w, h` its box in a flow; settled outputs in expressions `$name.out("duration")`, `$name.point("hand")`; `getExt(name)`/`getExtByIndex`, codegen `extHandle_<name>()`; not installed an error naming the library (`ext_not_installed`) or a marked box (`Extensions.whenMissing = Box`) |
| `#name sounds {...}` | A bank of sounds played by name (`name.sound`) through `ScreenManager.audio`, taken as the file (or a file importing it) loads: `bus:`, `param p: [a, b]`, `snd @(p => a) { file:/files:, pick: random\|shuffle\|turn, volume: -5db..-1db, pitch: -5%..5%, voices, steal: oldest\|quietest\|none, cooldown, priority: low\|normal\|high, fade: in Xms out Yms, pan: -0.5 }` (`pan:` -1 left..1 right, a range rolled once a play; makes the sound pannable: mono, `instance.setPan(pan, ?fade)` heard on HashLink too), `layer n { … delay: 40..120ms, chance: 70% }`. A held sound (engine, hum): `loop: yes` on a layer or a sound's own files plays until `instance.stop()`, `layer x { …, on: stop }` plays as it is stopped (never loops; one layer must start); `setPitch`/`setVolume` drive it; a bank taken again cuts its plays. `audio.playAmbience(name)`/`stopAmbience()` one held sound beside the music; a screen's `settings { ambience => "amb.hum" }` (`screenAmbience`) holds it while the screen is up, like `music =>`; an `.anim`'s `sounds { hold anim: "…" }` while an animation plays in the scene. A `#ui` bank's `hover`/`click`/`toggle`/`change`/`open`/`close` play for every widget, and `click` for every registered `interactive()` (`sound.<key> => "…"\|none` in a widget's settings or an interactive's metadata) |
| `#name mix {...}` | Buses, VCAs, snapshots (one per game): `bus sfx { voices: 24 }`, `vca Effects: sfx, ui` (`audio.setVca`), `snapshot paused { sfx: pause, music: -6db lowpass 0.3, fade: 200ms }`, `pitch clock`; `paused` follows `ScreenManager.clock`, `dialog` goes on under a dialog; a hot reload of the block keeps the VCA levels and snapshots on |
| `#name music {...}` | Tracks, one at a time: `bus:`, `track title { file: "…", loop: yes }` → `audio.playMusic("music.title")`; a screen's `settings { music => "music.title" }` is crossfaded to on every mode change |
| `placeholder(size, source)` | Dynamic placeholder |
| `staticRef(name)` | Static embed of another programmable (`staticRef($x)`: the one a parameter, loop variable or `@final` names; any other `$x` is a parse error) |
| `dynamicRef(name, params)` | Dynamic embed with runtime `setParameter()` support. Unnamed sibling sites that refer to the same programmable collide on the map key; `BuilderResult.getDynamicRef("X")` throws on ambiguity. Prefix with `#name` / `#name[$i]` to disambiguate. A ref (`staticRef` too) gives every target parameter without a default (a `tile` apart) and none the target has not (`ref_argument` otherwise); each argument goes by the target parameter's type (tile, flags, array, bool included), in codegen too for an imported target |
| `#name dynamicRef(target, params)` / `#name[$i] dynamicRef(target, params)` | Named dynamic embed — `getDynamicRef("name")` / map key `"name idx"` per iteration (`#name[$x, $y]`: `"name x y"`). The index can be an expression of loop variables, numbers and `@final`s of those: `#card[$row * 3 + $c]` numbers nested repeatables as one list (`getDynamicRefByIndex`); a parameter in it is a parse error. Two explicit `#name` collisions throw at build time, except in mutually exclusive arms of one `@()`/`@else`/`@default` chain or of sibling `@()` testing one parameter for values that cannot both hold (`@(state=>waiting)` / `@(state=>flying)`) (also for slots and indexed names; the shown arm's registration answers — `ConditionalArms.exclusive`); arms on a loop variable are never exclusive (each iteration may show another) |
| `dynamicRef($paramName, params)` | Dynamic embed where `$paramName` is a parameter naming the target programmable (or a `@final` that uses parameters: a change of any of them). Full rebuild on template change. A loop variable or an `@final` no parameter reaches is placed as by the programmable's name (no container), in both backends. `#foo dynamicRef($template)` stays keyed as `"foo"` across template swaps. Only a `string`/enum parameter names one: `dynamicRef($x)`/`staticRef($x)` with `x` of another type is a parse error (a programmable named like such a parameter is placed by its bare name, `dynamicRef(panel)`); a missing target is reported at the site (`missing_ref`) |
| `#name slot` / `#name[$i] slot` | Swappable container (indexed variant for repeatables; the index an expression too, `#cell[$row * 3 + $c] slot`) |
| `#name slot(param:type=default, ...)` | Parameterized slot with visual states |
| `spacer(w, h)` | Empty space inside `flow` containers |
| `interactive(w, h, id [, debug] [, key=>val ...])` | Hit-test region with optional metadata |
| `layers()` | Z-ordering container |
| `mask(w, h)` | Clipping mask rectangle; clips where drawn inside a filtered object too, in a captured scene and at a fractional scale (`FilterRenderZone`, a build macro on Heaps' `RenderContext.setRZ` from `AtlasMacroInit.init()`; `-D multianim_heaps_render_zone` opts out) |
| `flow(...)` | Layout flow container |
| `repeatable($var, iterator)` | Loop elements |
| `tilegroup` | Optimized tile grouping (supports `bitmap`, `ninepatch`, `repeatable`, `repeatable2d`, `pixels`, `point`). Children are baked once at build time, so conditionals on programmable parameters are **rejected at build time** (`BuilderError code="tilegroup_conditional"`), in both the nested `tilegroup {}` element and the root `programmable tileGroup(...)` form (codegen: one TileGroup baked by the builder, `buildTileGroupRoot`) — use conditionals outside the tileGroup, or key them on a `repeatable` loop variable inside it |
| `stateanim("file", state, key => value, …)` | State animation from a .anim. `frame: $k` / `progress: $t` holds it at a frame (only frames counted, clamped; `progress` 0..1 weighed by durations), off its own clock, moved by `setParameter` (`AnimationSM.seekFrame`/`seekProgress`); `hide => [a, b]` leaves those layers out (on a `staticRef`/`dynamicRef`: of every stateanim it draws; a name the .anim has not is a `hide_layer` error) |
| `stateanim construct(...)` | Inline state animation; a tile name from parameters in single quotes (`'body_${dir}_human'`) |
| `point` | Positioning point |
| `apply(...)` | Apply properties to parent |
| `graphics(...)` | Vector graphics; each shape takes a last `edge: rough(amount, step[, seed: n]) fringe(length, step[, seed: n])` (either or both; seeded, `$param`s redrawn; `bh.base.RoughEdge` in both backends) |
| `pixels(...)` | Pixel primitives |
| `particles {...}` | Particle effects |
| `@final name = expr` | Immutable named constant; one that uses `$params` is live (re-evaluated on `setParameter`, both backends) |
| `#name data {...}` | Static typed data block |
| `#name atlas2("file") {...}` | Inline sprite atlas (an entry `name: x, y, w, h, offset: …, orig: …, origin: frame`) |
| `flipX: yes` / `flipY: yes`, `@flipX` / `@flipY` | Element property: a `bitmap` mirrored where it is drawn (its picture keeps its box, a framed picture its frame; `FramedBitmap.setMirror`), anything else about its origin (folded into its scale by the parser, `MacroManimParser.finishTransform`). `scale: sx, sy` / `@scale(sx, sy)`: a scale per axis (`node.scaleY`) |
| `smooth: yes \| no` | Element property: its pictures (and those of the elements inside it, an inner one's own winning) sampled Linear or Nearest (`bh.base.Smooth.SmoothTools`; a tile map's every chunk). An `.atlas2` page header `smooth: yes` draws its pictures smoothed when the element says nothing (`SmoothTextureFilter`, a build macro on `RenderContext.beforeDraw`; `-D multianim_heaps_smooth` opts out); `filter:` stays unread |
| `origin: frame` (in an `.atlas2`) | A page header line or entry line: `bitmap(sheet(…))` draws the trimmed picture where it sat in its untrimmed frame, aligned/pivoted over the frame, the frame its size in a flow (`bh.base.FramedBitmap`); `origin: trimmed` (the default) as before |
| `#name autotile {...}` | Terrain tileset: `format: corner` (16, dual grid) / `blob47` / `cross` / `hex64` (a hex's 6 neighbours, from the top clockwise; a sheet numbered its own way, `sides: e, se, sw, w, nw, ne` (Godot's) and `facing: other` (bits of the sides facing another terrain: a shore); a hex terrain's `mouth: lake, sea` opens a river's end one side into that water) / `connect16` (a line, roads and rails: its 4 neighbours, N 1 + E 2 + S 4 + W 8); source `file:`+`region:` / `sheet:`+`prefix:` / `sheet:`+`name:` (frames of one indexed name) / `tiles:` / `demo:`; `mapping:` autotile index -> source index, several per index with `\|` (drawn by position), each turned with `flipX`/`flipY`/`rot90`/`rot180`/`rot270` (a quarter turn: square frames, square grid; `getAutotileTile` gives it from one page of the autotile's sources turned once, a `tileGroup` turns it in its vertices); `margin:`/`spacing:` for a `file:` source with gutters. Build with `builder.buildAutotile(name, grid, ?where, x0 = 0, y0 = 0)` (`x0`, `y0` the cell `grid[0][0]` stands for); single tile `generated(autotile(name, index))`; `rpgmaker: floor \| wall \| waterfall` + `block: x, y` (tiles) reads an RPG Maker MV/MZ / VX Ace block from a `file:` or `sheet:`+`name:` and assembles it quarter by quarter into the 47 blob tiles (`format: blob47`, even `tileSize`; `MultiAnimBuilder.rpgMakerTiles`) |
| `#name tileset {...}` / `#name tilemap {...}` | Tileset: `tileSize: n` or `grid: orthogonal\|isometric, w, h` / `grid: hex, w, h, pointy\|flat, odd\|even[, side]` (`bh.base.TileGrid`; a hex tileset's autotiles all `hex64`; off the square grid drawn back to front, raised cells lifted `lift:` px a level and sorted among the actors), `tileOffset: x, y` (every frame moved, on every grid; what stands among the actors still sorts by its cells; a terrain's own `offset: x, y` moves its tiles and its transitions' alone, a 16x32 wall standing on its cell while the floor stays), `atlas`, `edge` (every higher level's outline, along its rim; `edge <terrain>:` for one terrain on top), `terrain` (autotile / animated / `cells` variants, drawn bottom first; `over: true` an overlay, drawn over its own cells alone on their ground, the legend's `"=": water + boardwalk`, its autotile reading its cells and those of the overlays it `joins:`, several drawn in the tileset's order, `TileMap.overlaysAt`; `draw: sorted` on the square grid: among the actors, a row of a chunk's tiles one object sorted by its cells' bottom less 0.5 px, after every ground terrain), `transition a, b { autotile  ignore: c }` (where two meet, on `b`'s cells; `ignore:` terrains below `b` that count as `b`, so a cell touching `a` and them still gets it, its edge facing `a` alone, `none` among them the map's edge and its cells of no terrain; a rim drawn on the ground around a sunken floor is the ground's transition from the floor below it), `rise n { side left right single span toward }` (square grid: `left: "a", "b"` / `right: "y", "z"` ends of several pieces on the run's first / last cells and `outerLeft: "w1", "w2"` a wedge several cells across along the run's line, each list in reading order; `outerLeft`/`outerRight` a wedge past a run's end where the ground falls away, a side winning its cell; `innerLeft`/`innerRight` the end against higher ground, the cell in front of the one past the end looked at first, or a higher cell past it; `singleInnerLeft`/`singleInnerRight`/`singleInner` a side one cell wide so; lifted grids: a piece a level, frames from the top down, `foot: yes` its last frame on the band that meets the ground) (`rise any`, `rise n <terrain>`, `side: "a", "b"` taken in turn), `ramp name { piece left right single top topLeft topRight topSingle }` (square grid: stairs in a side's place, marked in a map's levels legend `"/": ramp name` on the first cell below the edge; the edge opens over it, `top:` the top step on the higher cells in the edge's place; overlays drawn over what is there: `outerLeft`/`outerRight`/`topOuterLeft`/`topOuterRight` a flight's end beside lower ground, `besideLeft`/`besideRight`/`topBesideLeft`/`topBesideRight` the level's side and top beside a flight; `rampAt`), `cut name { nw ne sw se faceSW faceSE swJoin seJoin }` (square grid: a level's corner cut on a slant, each corner's pieces left to right, one for 45° or two for 2:1; marked `"/": cut name` on the corner cell, drawn in place of the edge, faces slanted under a bottom corner; a staircase of cuts one slant, a bottom corner whose slant goes on up it `swJoin`/`seJoin`; `cutAt`), `bridge name { ew left right under underLeft underRight span ns top bottom }` (square grid: marked `"=": bridge name` on the lower cells a run crosses, standing at the level of the ground past both its ends, the rim open where its deck meets it, no side on it; a piece's frames its rows across the width; drawn among the actors at the bottom of all it draws, so one passes under it, `setActorLevel(actor, level)` drawing one on its deck; `bridgeAt`), `collide: full | none | half <side> | slope <corner> | oneway <side> [inset] | poly(…)` on a terrain, rise, ramp, bridge or cell and `collide { index: shape }` in an autotile (a cell's shape, a later source winning as metadata does; `oneway top 6` its surface 6 px in from that side, the outline from there to the far side, `CollideOneWay(side, inset)`; with `allowPartialMapping` an index that draws another's tile takes that index's shape unless it has its own, `MultiAnimBuilder.autotileCollide`; `collisionAt(cx, cy, ?level)`, `solidAt(x, y, ?level)`, `levelAtPoint(x, y)` (a top corner's cut triangle the level below; a bottom corner's face band solid), `collisionAtCorner(x, y)` (a layer on corners, in a square centred on the corner); a rise's `collide { left, outerLeft: slope ne }` by piece; a cell drawn by an autotile its piece's shape; an object's shape in its footprint; on a lifted map a rise's shape for levels below the cell; off the square grid full or none), `cell name { autotile: a }` (drawn by a connect16 autotile, joined to the same cell beside it) and a map's `layer { on: corners … }` (rows (w+1) x (h+1), a post on each corner between cells: fences along the cells' edges; square and isometric grids, an isometric post on the highest cell about its corner, sorted after it; `cornerCellAt`/`setCornerCell`), `platform name { edge rise }` (a top of its own over the ground, named in a map's levels legend: `"c": 1 canopy`), `cell name { draw size anchor countsAs }` (`countsAs: t` on every grid, a ground terrain: its cells count as `t` for the autotiles around them, `t` not drawn under it; `draw: sorted` (or `actors`) sorted by feet; `draw: side` in place of a rise's side it covers: the side's pieces not drawn there, the cell in their place and order (an arch, a drain in a wall face), the run not cut, `sideAt`/`metadataAt` as before with the cell's metadata winning; on a lifted map a piece a level as a rise's side, its frames from the top down; a layer's `draw: side` too; `size: w, h` an object of several cells at its anchor, its name and metadata on every cell it covers, inside the map and over no other), `metadata {}` on terrain / rise / cell. Tile map: `tileset` (`tileset: plains, swamp`: several made one, each later one's grounds over the earlier's, each terrain and cell from its own sheet, the levels the first's; one grid, `tilemap_tilesets`), `size`, `legend`, `terrain`/`levels` rows (`levels { legend rows }` beyond nine), `layer { sheet draw legend rows }` (`offset: x, y` its pictures moved, its cells read in place; `parallax: f[, fy]` scrolled at that fraction of the view's motion, moved by `(1 - f)` times the view's top-left, square grid, cells under/over/top; a legend's cell flipped and turned, `"<": sign flipX`, `"q": bend rot90`: drawn so, its `collide:` turned, `objectAt(...).turn`; a quarter turn on the square grid of square frames; `seed: n  rule { on: grass  beside: water  not beside: t  level: a..b  chance: 8%  cell: flower 3 | tuft }`: cells placed by the terrain where the rows leave a space, rules in order, the rows and `setCell` the map's own; draws per cell, the same every build; placed again near a `setTerrain`/`setLevel`; `none` a name in every list of a rule, a cell with no ground and no overlay, and what is outside the map (`on: none  below: grass`: the air over the ground of a side view; `beside: none` matches a top-down map's border); `above:`/`below:`/`left:`/`right:` and `not above:` … the one neighbour that way on the screen, square grid only, `tilemap_rule` on another), `decor {}`, `marks {}`; placed with `tilemap(name)`; `tilemap(fill([external(f),] tileset, terrain: $t, cols: $c, rows: $r))` makes one where placed (cols x rows of one terrain in a ring of none, edges as a written map's; made again in place when a param it uses changes, as a staticRef is); `builder.buildTilemap(name)` → `bh.base.TileMap`, drawn in chunks (`defaultChunkSize` 32, looking as one piece at their borders) each as first in view (`cull(x, y, w, h)` or the scene; within a tile, or as far as an object of several cells reaches past its anchor), a change redrawing its chunk; reading a cell draws nothing (`sideAt`, `metadataAt` work out a changed chunk's sides and metadata by themselves); `objectAt` for what covers a cell |
| `#name programmable3d(params) {...}` | A 3D thing of one model, a root block beside the 2D ones (same parameter list, `$refs`, `@()`/`@else`/`@default` before a line): `model: "file"`, `clips: "file"` (animations from another file), `scale: n`, `animation walk: "Clip", loop: yes, speed: n { event step: 0.1, 0.6 }`, `play: $anim, blend: 0.15`, `part "Item"` (an item is what hangs on a joint or a part line names as text; a block with part lines shows only the items whose lines hold), `point hand: joint("j")[, x, y, z][, rotate: x, y, z]` / `point top: x, y, z` / `point shadow: ground[, x, y, z]` (on the game's ground under the thing, tilted to it: `Programmable3D.worldGround = (x, y, normal) -> height`; flat where written with none), `attach hand: model("file")[, scale: n]` / `attach back: other(param => value)` (another model, or another `programmable3d` of the file or of an import, `attach hand: external(alias), sword(…)`, on a declared point while the line holds; a model by file takes the owner's shaders, another `programmable3d` keeps its own), `shader tint(color: c)` / `shader flash(color: c, amount: a)`, `interactive(mesh | bounds | box(x, y, z) | sphere(r), "id"[, debug][, key => value…])[: point | : x, y, z]` (a shape that takes the pointer, with a 2D interactive's id and metadata; found by a ray through `bh.ui.UIInteractives3D`, an `h2d.Object` over the 3D picture: `addInteractives(picks.addThing(thing), prefix)`, nearest thing wins, `bind`/`autoStatus` set the thing's own parameter), `sounds { event: "bank.sound" }`, `metadata { key: value }`; `model`/`clips`/`sounds`/`metadata` take no condition. A block is not named `box`, `sphere`, `cylinder`, `capsule`, `plane`, `model` or `external` (where a thing is named those are read as a shape, a file or an import: a parse error); an option or a `sounds` event written twice is one too. `builder.buildProgrammable3D(name, ?params)` → `bh.multianim.Programmable3D` (an `h3d.scene.Object`: `setParameter`, `onEvent`, `onAnimationEnd`, `point(name)`, `attachments(point)`, `replay()`, `isFinished()`, `metaNumber`…); models through `ResourceLoader.loadModel` → `bh.base.Model3D` (`loadModelImpl`: HMD by default, replaced for glTF) |
| `programmable3d` lines beyond a model file | `model: box(x, y, z) \| sphere(r) \| cylinder(r, height) \| capsule(r, height) \| plane(x, y)[, color: c]` (a shape, its sizes and colour from `$param`s set in place; also `attach p: sphere(0.1), color: c`); `material ["Name"]: color: c, texture: "file" \| drawn("name", w, h, param => v…), unlit: yes, alpha: 0..1, blend: none\|alpha\|add, shadows: no, fog: no` (the model's own materials; `drawn` is a 2D programmable drawn into a texture); `shader outline(color: c, size: n)`; `pin point: name(param => v…)[, offset: x, y][, fullSizeAt: d]` (a 2D programmable kept over a point, in `bh.ui.Pins3D` or a `View3D`); `particles point: name` (a `particles3d`); `trail point[: duration: s, width: n, end: n, color: c, alpha: a, blend: b, fog: no]`; `beam from: to[, pixelWidth: px, color: c, alpha: a, blend: b, fullSizeAt: d, fog: no]`, with a picture along it `beam from: to, texture: "file"[, repeat: n \| every: units][, scroll: n]` (a file of its own, facing the camera). All take a condition. A colour given from code with six digits (`0x3060C0`) is solid in what ends in 2D art too (a pin, a drawn texture); eight digits say how see-through. Of a thing's pointer shapes a written one (`box`, `sphere`) comes before the model's own (`bounds`, `mesh`); of two written ones apart the nearer, overlapping the later. Old names are refused with the new one: a pin's and a beam's `near:` (`fullSizeAt:`), a beam's `width:` (`pixelWidth:`) |
| `#name look(params) {...}` | What a 3D scene is lit with: `sun: direction(x, y, z)[, color: c][, power: n]`, `shadows: size[, color: c][, power: n][, bias: n][, soft: n]`, `ambient: c[, ground: c]` (the light on what faces up and on what faces down), `background: c`, `sky: c[, horizon: c][, below: c][, glow: n]` (a sky from one colour overhead to another at the horizon, the fog's when none is said, with the sun in it), `fog: c[, from: d][, to: d]`; `environment: "file.hdr"[, power: n]`, `exposure: n`, `bloom: n` (PBR scenes only; a classic forward one ignores them); `sun` / `shadows` / `sky` / `fog` / `environment` / `exposure` / `bloom` take `none`. Lines take a condition; a later one that holds sets over an earlier one argument by argument. `builder.buildLook3D(name).applyTo(s3d, engine)`: the scene's renderer decides, classic forward or Heaps' PBR (`PbrLook3D`; `sunOf` / `pbrSunOf`), where fog goes by depth over the whole picture and `fog: no` does nothing. In classic forward fog is on all a `.manim` file makes, lit or not (added light fades to nothing), but for `fog: no` on a `material`, `trail`, `beam` or `particles3d`; what a game draws itself unlit has none until `FogMark3D.put(pass, true)` |
| `#name camera(params) {...}` | A camera rig: lines of settings `rig: fixed\|orbit\|follow\|eye, target: x, y, z, position: x, y, z, distance: n, tilt: deg, turn: deg, height: n, fov: deg, near: n, far: n, ease: s, spin: deg/s, ortho: n`, under conditions, later wins per setting. `builder.buildCamera3D(name)`: `follow(object)`, `lookAt`, `facing`, `pitch`, `update(dt, camera)` each frame, `turnBy` / `tiltBy` / `zoomBy`, `shake`, `snap`. An `eye`'s `turn` and `tilt` aim it (`facing` and `pitch` added), and `tiltBy` takes it down as far as up (-89 to 89; the other rigs 0 to 89, `tiltMin`/`tiltMax`); a setting the rig does not read is refused |
| `#name scene(params) {...}` | Things at places, for what no sim knows of: `look: name`, `camera: name`, then `[label:] what: x, y, z[, turn: deg][, scale: n][, color: c]` where `what` is `name(param => v…)` (a `programmable3d`; of an import `external(alias), name(param => v…)`), `model("file")` or a shape. A label is one line's unless only one of the lines can hold (arms of one chain, one parameter tested for two values); an option after a place is written once. `builder.buildScene3D(name)`: `addTo(s3d)`, `update(dt, camera)`, `thing(label)`, `programmable(label)`, `look`, `camera`. In a 2D screen: `#backdrop view3d("scene", width: w, height: h[, speed: n][, clear: no]): x, y` (an element like any other, nothing to install; with no `clear:` the 2D behind shows where the scene draws nothing unless its look has a background or a sky, `clear: no` a black picture; `view3d(external(alias), "scene", …)` for an import's; every setting may be a `$param`, set in place); `result.getView3D("backdrop")` is the `bh.ui.View3D` |
| `#name model3d(what, size: n \| pixelsPerUnit: n[, …]): x, y` | One 3D thing as a 2D element, at a size in pixels, no perspective, nothing behind it: `what` is a model's file, `name(param => v…)` (a `programmable3d`; of an import `external(alias), name(…)`) or a shape with `color:`. `size`: the pixels its longest side is; `pixelsPerUnit`: the pixels one of its units is (`unit:` before, refused now). `turn` (0 the side view, nose right; 90 the front), `pitch`, `roll`, `tilt` (camera raised, 90 from above), `look: name`, `pixels: yes`, `center: yes`, `pad: n`, `speed: n`; any may be a `$param`, set in place; a setting's word is read in any case (a `view3d`'s too). A `programmable3d` is measured as its block builds it with no parameter given (one block, one size); among 2D things (a flow, `getBounds`) it takes the square its size says, its picture drawing past. `result.getModel3D(name)` → `bh.ui.ModelView3D` (`turn` / `pitch` / `roll` / `tilt`, `programmable`, `setThing`, `fit`, `makeRoom`) |
| `#name particles3d {...}` | 3D pieces facing the camera (no parameters; what is not written is a 2D `particles`' default: `count: 100`, `loop: yes`, `relative: yes`, `fadeIn: 0.2`, `fadeOut: 0.8`; but `size: 0.2`, `speed: 1`, units of the world: a piece is its `size` across under any camera, and with `relative: yes` the pieces move, turn and grow with what they are on): `count`, `loop`, `relative`, `maxLife`, `lifeRandom`, `size`, `sizeRandom`, `sizeCurve`, `speed`, `speedRandom`, `velocityCurve`, `drag`, `direction: x, y, z`, `gravity: x, y, z`, `emit: point \| sphere(r) \| cone(degrees[, r]) \| box(x, y, z) \| ring(r)`, `emitSync`, `emitDelay`, `fadeIn`, `fadeOut`, `fadePower`, `rotationInitial`, `rotationSpeed`, `rotationSpeedRandom`, `colorStops`, `tiles`, `blendMode`, `fog: no`. Other 2D `particles` lines are refused. `builder.buildParticles3D(name)`; on a thing `particles point: name` |
| 3D motion | A path's point takes a height, `lineTo(40, 0, z: 12)`, `bezier(90, 0, z: 0, 45, 0, z: 60)` (a climb in a relative command, a height in an absolute one; none: flat as before). On a scene's line and in a `camera`: `along: animatedPathName[, pathScale: n][, face: yes \| no \| climb]` (`pathScale`: one unit of the path in the world, default 1, `unit:` before and refused now; `face` default `no`, `climb` on a scene only). `sounds(fullWithin: n, silentPast: n) { event: "bank.sound" }` in a `programmable3d`: heard from where the thing is (1 and 50; `near:` / `far:` before, refused now). A path's numbers take fractions (`lineTo(4.5, 0)`); a curve's value may be an angle, `90deg` / `1.5rad` / `0.25turn` (radians). Code: `Ride3D`, `tweens.tween3D(…)`, `builder.buildMany3D(name)` |
| `curves {...}` | 1D curve definitions |
| `paths {...}` | Path definitions |
| `#name animatedPath {...}` | Animated path with curves/events |
| `import "file" as "name"` | Import external .manim |
| `#name export kind…` | Marks a root block (any kind but `curves`/`paths`/`layouts`, which take no `#name`: a name on them is a parse error) as exported: `node.exported`, `MultiAnimResult.exports` in the order written, `MultiAnimResultTools.exportedNames(result)` / `builder.exportedNames()`. Nothing acts on it (imports reach every block). `export` takes no name (`#export programmable()` is a block named export); on a nested element it is a parse error |
| `/// doc` | Doc comment (exactly three slashes): the lines directly above a root block, a parameter or an enum choice, or one trailing a parameter or choice on its line (after it or its comma), joined with `\n`: `node.doc`, `Definition.doc`, `Definition.choiceDocs`, `MultiAnimResultTools.docOf(result, block, ?param, ?choice)`; also above a sound of a `sounds` block or a `track` of a `music` block (or after its `}` on that line): `soundDocOf(result, block, name)`. A blank or other line between breaks it; any other `///` is a plain comment |

## Conditionals

```manim
@(param=>value)           # Match when param equals value
@if(param=>value)         # Explicit @if (same as @())
@any(p1=>v1, p2=>v2)      # Match when ANY listed condition matches (OR)
@all(p1=>v1, p2=>v2)      # Match when ALL listed conditions match (AND, same as @())
@(param != value)         # Match when param NOT equals value
@(param=>[v1,v2])         # Match multiple values
@(param >= 30)            # Greater than or equal
@(param <= 30)            # Less than or equal
@(param > 30)             # Strictly greater than
@(param < 30)             # Strictly less than
@(param => 10..30)        # Range match (10 <= param <= 30)
@(param => bit[N])        # Bit flag test (checks if bit N is set): flags, int/uint params, loop vars
@($loopVar => value)      # Match repeatable loop variable (inside repeatable body)
@($loopVar >= N)          # Range/comparison on loop variable
@($loopVar < $param)      # Comparison with $param reference (resolved at build time)
@($b % 2 == 0)            # Comparison of loop variables and numbers (+ - * / % div), per iteration; a parameter in it is a parse error
@else                     # Matches when preceding @() didn't match
@else(param=>value)       # Else-if with conditions
@default                  # Final fallback: no conditional sibling above matched (back to the last unconditional one)
```

`@default` answers every `@()`/`@else` above it in the run of conditional siblings, separate `@()`s included; to close one chain end it with a bare `@else`.

A bare `@else` or `@default` is **terminal** — it closes the chain. Any `@else` / `@default` that follows one is unreachable and rejected at parse time. To start a fresh chain, open a new `@(...)` sibling first.

All conditionals support **block form**: `@(cond) { ... }`, `@else { ... }`, `@default { ... }`. Blocks can be nested.

### @switch Block

Groups conditions on a single parameter — avoids repeating parameter name:

```manim
@switch(param) {
    value1: element(...);                    # Single enum value
    value2 | value3: element(...);            # Multiple values (OR)
    <= 10: element(...);                     # Comparison
    0..100: element(...);                    # Range
    default: element(...);                   # Fallback
    valueName {                              # Block arm (multiple elements)
        element1(...);
        element2(...);
    }
}
```

Supports nested `@()` conditionals inside block arms. Cannot combine with other `@` modifiers.

Works on discrete param types — `enum`, `int`, `uint`, `range`, `string` (quoted), `color` (`#RRGGBB`), `bool` (`true`/`false`). Rejects `float`, `tile`, `flags` at parse time. Range/comparison arms (`<= N`, `N..M`, ...) are numeric-only. Single-value arms use the same type-aware conversion as `@(p => value)`; pipe-separated arms use string-based `CoEnums` (same limitation as `@(p => [v1, v2])`).

## Expressions

- Operators (highest binding first, all left-associative):
  - `*`, `/`, `%`, `div` (lbp 30)
  - `+`, `-` (lbp 20)
  - `==`, `!=`, `<`, `>`, `<=`, `>=` (lbp 10) — comparisons sit *below* additive, so `$a + $b < $c` parses as `($a + $b) < $c`
- References: `$paramName`
- Numbers: `12`, `-3`, `0xFF`, `2.5`, `.5`, `1_000`, exponents `1.0e56` / `2.5e-4` (a float)
- A float literal inside an int expression (`line(c, 1, 0, 0, $r * 0.8, 0)`) is worked out as a float and truncated once (`ReferenceableValueTools.hasFloatLiteral`; builder `resolveAsInteger`, codegen `rvToExprInt`); a float alone there is still a parse error
- Ternary: `?(condition) trueValue : falseValue`
- Callbacks: `callback("name")`, `callback("name", $index)`

## Coordinate Systems

- Offset: `x,y`
- Grid: `$grid.pos(x, y)` (requires `grid: spacingX, spacingY` in body)
- Grid properties: `$grid.width`, `$grid.height`
- Hex: `$hex.cube(q, r, s)`, `$hex.corner(index, scale)`, `$hex.edge(direction, scale)` (the edge facing the neighbour in that direction, pointy and flat alike) (requires `hex: flat(w, h)` or `hex: pointy(w, h)` in body)
- Hex offset/doubled: `$hex.offset(col, row, even|odd)` (pointy shoves rows, odd-r / even-r; flat shoves columns, odd-q / even-q), `$hex.doubled(col, row)` (pointy double-width, flat double-height)
- Hex properties: `$hex.width`, `$hex.height`
- Named systems: `grid: #name spacingX, spacingY`, `hex: #name flat(w, h)` / `hex: #name pointy(w, h)`
- Value extraction: `$grid.pos(x, y).x`, `$hex.corner(0, 1.0).y`, a chain `$hex.cube(q, r, s).hexCorner(i, f).x` / `.hexEdge(…)` / `.offset(x, y).y` (`CoordinateChains.ofChain`: the coordinate the position parser makes of it), in either position, both backends
- Offset suffix: `.offset(x, y)` on any coordinate expression adds a pixel offset (e.g., `layout(name).offset(5, 10)`, `$grid.pos(1, 2).offset(3, 4)`)
- Context: `$ctx.width`, `$ctx.height`, `$ctx.random(min, max)`, `$ctx.font("name").lineHeight`, `$ctx.font("name").baseLine`, `$ctx.font("name").capTop`, `$ctx.font("name").capHeight` (the 'H' glyph box, or the ink given by `FontManager.setMetrics`; centre text in a box with `($h - capHeight) div 2 - capTop`), `$ctx.font("name").xHeight`, `$ctx.font("name").descent`. A centred or right-aligned `text(...)` is a `bh.base.InkText`: aligned by its ink, not its advances
- Layout: `layout(layoutName [, index])` — legacy two-arg `layout("group", "name")` is rejected at parse time; the group identifier was removed
- Extra point (from named stateanim): `$ref.extraPoint("pointName")`, `$ref.extraPoint("pointName", fallback: x, y)` — where the element draws it (its position, scale and rotation applied; of several `@()` arms, the drawn one), so never add the element's position again; follows the element (worked out again on the params its state, place and arms use, after its own change; both backends), not one moved from code
- Extra point (from .anim file): `extraPoint("file.anim", "animName", "pointName", "key"=>"value"...)`, with optional `fallback: x, y`

## Filters

`outline`, `glow`, `blur`, `saturate`, `brightness`, `grayscale`, `hue`, `dropShadow`, `replacePalette`, `replaceColor`, `pixelOutline`, `group`, custom filters via `FilterManager`

### Shaders

The engine's shaders are filters by name (`ShaderCatalog`: crt, scanlines, vignette, grade,
paletteLock, pixelate, dither, aberration, wave, shockwave, fog, flash, dissolve, shimmer, pulse,
silhouette, water, sky, stars): `filter: crt(curve: 0.2, lineSize: 4)`, args by name or position,
defaults for the rest; a colour by name too (`vignette(color: black)`); an enum `$param` to a
word/palette parameter is its value's name. A `$param` sets the uniform in place
(`EngineShaderFilter.setParams`), never makes the filter again (but an `apply`'s filter and one in a
`group` are made again; in a `@switch` arm a param only the arm's shaders use is set in place, any
other change builds the arm again). A ground: `bitmap(generated(shader(water, 320, 180, speed: 0.4)))` — only a
bitmap's own tile (not in `center()`/`pivot()`, a param value, a tilegroup), no `filter:` on it or an
`apply` in it (parse errors; wrap in `layers()` for one). Over the
whole stage: `ScreenManager.setStageShader(filter, fade)`. Time: `ShaderClock` (advanced by
`ScreenManager.update(dt)`; `fixed` for captures); a shader also gets `loopTime`/`loops`
(`EngineScreenShader.setClock`, a 32 s loop, full precision) for motion that lasts. A colour argument
takes `palette(…)`. Fragment shaders are `highp` where the GPU has it (`HighPrecisionShaders`, a
build macro on `hxsl.GlslOut` from `AtlasMacroInit.init()`; `-D multianim_mediump` opts out). A
shader filter shades its whole tile even when Heaps cut it to the stage (`EngineShaderFilter.wholeLimit`).
Docs: manim-reference.md, Shaders.

### Custom Filters

Register custom filters from game code, use them in `.manim` by name:

```haxe
FilterManager.registerFilter("perlinNoise", [
    {name: "seed", type: CFFloat, defaultValue: 0.0},
    {name: "scale", type: CFFloat, defaultValue: 10.0},
], (params) -> new PerlinNoiseFilter(params["seed"], params["scale"]));
```

```manim
filter: perlinNoise(42.0, 8.0)
filter: group(perlinNoise(42.0, 12.0), outline(1, #000000))
```

Param types: `CFFloat`, `CFColor`, `CFBool`. `$param` refs supported. Parsed opaque, validated at build time.

## Curves Quick Reference

```manim
curves {
    #name curve { easing: easingName }
    #name curve { points: [(0, 0), (0.5, 1.0), (1.0, 0)] }
    #name curve { [0.0 .. 0.5] easeInQuad, [0.5 .. 1.0] easeOutQuad }
    #name curve { multiply: [a, b] }        // a(t) * b(t), N-ary
    #name curve { apply: inner, outer }      // outer(inner(t))
    #name curve { invert: a }               // 1.0 - a(t)
    #name curve { scale: a, 1.5 }           // a(t) * factor
}
```

Operations reference other named curves **or built-in easing names** (e.g. `multiply: [easeInBack, envelope]`). Forward references and chaining allowed. Circular references error.

## Particles Quick Reference

```manim
#effectName particles {
    count: 100
    emit: point(dist: 0, distRand: 0) | cone(dist: N, distRand: N, angle: A, angleSpread: A) | box(w: N, h: N, angle: A, angleSpread: A) | circle(r: N, rRand: N, angle: A, angleSpread: A) | path(pathName [, tangent])
    tiles: file("particle.png")                          # also: center(file(...)), pivot(0.5, 1.0, file(...))
    loop: true
    maxLife: 2.0
    speed: 50
    speedRandom: 0.3
    gravity: 100
    gravityAngle: 90deg
    size: 0.5
    sizeRandom: 0.2
    blendMode: add | alpha
    fadeIn: 0.1
    fadeOut: 0.8
    forwardAngle: down
    colorStops: 0.0 #FF4400, 0.5 #FFAA00 easeInQuad, 1.0 #FFFF88
    sizeCurve: myCurveName | easeOutQuad
    velocityCurve: myCurveName | easeOutQuad
    forceFields: [turbulence(30, 0.02, 2.0), wind(10, 0), vortex(0, 0, 100, 150), attractor(0, 0, 50, 100), repulsor(0, 0, 80, 120), pathguide(myPath, 80, 120, 50)]
    bounds: kill, box(x: 0, y: 0, w: 800, h: 600)
    rotationSpeed: 90deg
    rotateAuto: true
    relative: true
    externallyDriven: true
    attachTo: animPathName
    spawnCurve: curveName
    animFile: "spark.anim"
    animSelector: type => fire
    0.0: anim("birth")
    0.8: anim("dying")
    onBounce: anim("impact")
    subEmitters: [{ groupId: "sparks", trigger: ondeath, probability: 0.8 }]
    shutdown: {
        duration: 1.0
        curve: easeOutQuad
        alphaCurve: easeInQuad
        sizeCurve: myCustomCurve
        speedCurve: linear
    }
}
```

**Angle units:** All angle properties accept `deg`, `rad`, `turn` suffixes. Bare numbers are degrees (backward compat). Direction constants: `right` (0°), `down` (90°), `left` (180°), `up` (270°). Expressions: `down + 10deg`.

**Emit named params:** `emit: cone(dist: 50, distRand: 10, angle: right, angleSpread: 90deg)`. Box supports `center: true` for centered spawning.

**Color stops:** `colorStops: 0.0 #FF0000, 0.5 #00FF00 easeInQuad, 1.0 #0000FF`. Each stop is `rate color [curve]`. Curve specifies interpolation to next stop.

**Bounds combined:** `bounds: kill, box(x: -50, y: -50, w: 250, h: 250), line(0, 0, 100, 0)`. Positional: `box(x, y, w, h)`.

**Property aliases:** `lifeRand`, `sizeRand`, `speedRand`, `speedIncr`/`acceleration`, `rotSpeed`, `rotSpeedRand`, `rotInitial`, `autoRotate`, `delay`, `animRepeat`.

**Shutdown block:** Configures graceful particle stop. All curves use "progress" convention: `multiplier = 1.0 - curve(t)`. `curve` controls particle count (how many recycle vs die). `alphaCurve`/`sizeCurve`/`speedCurve` apply global multipliers during shutdown. `duration` is the default when `shutdown()` is called without arguments.

**Runtime API:** `group.emitBurst(count, ?tint)`, `group.emitBurstAt(x, y, vx, vy, count, ?tint)` (tint 0xRRGGBB: the burst's particles' colour, multiplied into `colorStops` or the colour with none; sub-emitters inherit their parent's), `group.tint = 0xRRGGBB` (every particle born from then on; null none), `group.setBounds(mode, ?minX, ?maxX, ?minY, ?maxY)` (a side left out unbounded, `Wrap` only across an axis with both sides; a kill line the game knows fires `oncollision` sub-emitters there), `group.clearBoundsLines()`, `group.setSpeed(speed, ?speedRand)`, `group.addForceField(ff)`, `group.removeForceFieldAt(i)`, `group.clearForceFields()`, `group.shutdown(?duration, ?curve)`, `particles.shutdown(?duration, ?curve)`, `group.isShuttingDown()`, `group.getShutdownRate()`, `group.emitFilter = (x, y) -> Bool`, `particles.worldAnchor : Null<h2d.Object>` (non-relative groups bake/render through the anchor's local frame instead of full scene-space — set to the scene world-root for per-shot trail emitters under a camera; null = legacy screen-space), `group.advanceTime(dt)`, `particles.advanceTime(dt)`

A burst into a `count > 0` group not drawn yet starts the group first (its own particles plus the burst's).

**`particles.onEnd()`** (default `remove()`) fires once when the last particle dies. A container whose groups are all burst-driven (`count: 0`, fed by `emitBurst`/`emitBurstAt`) stays alive between bursts and only ends after `shutdown()`.

See `docs/manim.md` for full particles documentation.

## Animated Paths Quick Reference

```manim
#animName animatedPath {
    path: myPath
    type: time
    duration: 1.0
    loop: false
    pingPong: false
    easing: easeOutCubic
    0.0: scaleCurve: grow, alphaCurve: easeInQuad
    0.5: event("halfway")
    0.0: colorCurve: linear, #FF0000, #00FF00
    0.5: colorCurve: easeInQuad, #00FF00, #0000FF
    0.0: custom("myValue"): customCurve
}
```

**Properties:** `path` (required), `type: time|distance`, `duration`, `speed`, `loop: bool`, `pingPong: bool`, `easing: <easingName>` (shorthand for `0.0: progressCurve: <easingName>`)

**Curve slots** (at rate 0.0–1.0 or checkpoint name): `speedCurve`, `scaleCurve`, `alphaCurve`, `rotationCurve`, `progressCurve`, `colorCurve: curve, startColor, endColor`, `custom("name"): curve`. Curve references can be named curves from `curves{}` or **inline easing names** (e.g. `easeInQuad`). Multiple `colorCurve` assignments at different rates create per-segment color interpolation.

**Events:** `event("name")`. Built-in: `pathStart`, `pathEnd`, `cycleStart`, `cycleEnd`

**State fields:** `position`, `angle`, `rate`, `speed`, `scale`, `alpha`, `rotation`, `color`, `cycle`, `done`, `custom`

**Runtime API:**
- Builder: `builder.createAnimatedPath("name", ?normalization:PathNormalization)` — pass `Stretch(startPt, endPt)` (or another `PathNormalization` variant) to position/scale the path
- Projectile helper: `builder.createProjectilePath("name", startPoint, endPoint)` — shorthand for Stretch normalization
- Codegen: `factory.createAnimatedPath_name(?normalization:PathNormalization)` — same convention
- `ap.update(dt)` → `AnimatedPathState`, `ap.seek(rate)` → state without side effects, `ap.reset()` for reuse
- Reverse lookup: `path.getClosestRate(worldPoint)` → closest rate (0..1)

See `docs/manim.md` for full animated paths documentation.
