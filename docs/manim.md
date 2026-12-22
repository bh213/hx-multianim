# .manim Format Reference

MultiAnim is a library for creating partial UI and game elements from a custom language made specifically for pixel art UI. For example, a dropdown can use two different `programmable` objects, one to create an element with the current value and another one with an opened panel.

Programmables can accept parameters and these parameters can be used either in expressions passed to elements or to filter elements.

## Element Syntax

There are two ways you can declare elements: short form and long form.

**Short form:**
```
#name @optionalConditional shortcuts element(params): xy
@optionalConditional #name shortcuts element(params): xy
```

**Long form:**
```
#name @optionalConditional shortcuts element(params) {
  pos: xy
  alpha: percentage
  layer: index
  filter: filter(params)
  scale: float
  hex: pointy|flat(dimensions)
  grid: sizex, sizey
  blendMode: blendMode

  #childName anotherElement(params):0,0;
  #childName anotherElement(params) {
     pos: xy
  }
}
```

Short form is for adding elements such as bitmaps and text without being too verbose. Long form supports adding children and inline properties.

### Shorthand Prefixes: alpha(), scale(), rotate()

In short form, `alpha(value)`, `scale(value)`, and `rotate(angle)` can be used as inline prefixes before an element, as an alternative to the long-form `alpha:`, `scale:`, and `rotate:` properties:

```
// Shorthand prefix form (short form only)
@alpha(0.5) bitmap(generated(color(1280, 720, blue)));
@scale(5) ninepatch("ui", "Window_3x3_idle", 60, 60): 40, 100
@rotate(45deg) bitmap("sprite.png"): 100, 100

// Can be combined with conditionals
@(mode=>idle) alpha(0.1) ninepatch("ui", "Droppanel_3x3_idle", $width, $height): 0,0

// Supports expressions with parameter references
@alpha(1.0 - $index/5.0) scale(4) bitmap(sheet("crew2", "marine_r_shooting_d")):120,320

// rotate() supports angle units: deg, rad, turn, and direction constants
@rotate(90deg) bitmap("sprite.png"): 0, 0
@rotate(down) bitmap("sprite.png"): 0, 0
```

These are equivalent to setting `alpha:`, `scale:`, and `rotate:` in the long form:
```
// Long form equivalent
ninepatch("ui", "Window_3x3_idle", 60, 60) {
    pos: 40, 100
    scale: 5
}
bitmap("sprite.png") {
    pos: 100, 100
    rotate: 45deg
}
```

The prefix form is more concise for single elements that don't need children or other long-form properties.

**Note:** Property and keyword names are case-insensitive (`maxLife`, `maxlife`, and `MAXLIFE` are all equivalent). Some element names accept multiple spellings (e.g., `animatedPath`, `animated_path`, `animatedpath`).

### Example
```
#panel programmable(width:uint=180, height:uint=30, mode:[idle,pressed]=pressed) {
     @(mode=>idle) alpha(0.1) ninepatch("ui", "Droppanel_3x3_idle", $width, $height): 0,0
     @(mode=>pressed) ninepatch("ui", "Droppanel_3x3_pressed", $width, $height): 0,0
}
```

In this example, a programmable in the long form with name `panel` is created. It accepts `width` and `height` parameters (both unsigned integers with defaults of `180` and `30`), plus a `mode` parameter which is an enum accepting either `idle` or `pressed` values.

`$width` and `$height` are expressions referencing input parameters. Expressions can include `+`, `-`, `*`, `/`, and `%`.

## Long Form Properties

* `pos` - same as `xy` in the short form
* `grid: sizex, sizey` - specifies grid coordinates for itself and its children
* `hex: pointy|flat(sizex, sizey)` - specifies hex coordinates for itself and its children
* `scale: value` - scale for this element and children
* `rotate: angle` - rotation angle (supports `deg`, `rad`, `turn` suffixes and direction constants)
* `alpha: value` - alpha (opacity) of this element and children
* `blendMode: none|alpha|add|alphaAdd|softAdd|multiply|alphaMultiply|erase|screen|sub|max|min` - see [Heaps docs](https://heaps.io/api/h2d/BlendMode.html)
* `layer: index` - for immediate children of `layers` and `programmable`, z-order index
* `filter: <filter>` - applies filter to itself and children

---

## Nodes Reference

### bitmap
Displays an image file from filename or atlas sheet.

```
bitmap(tileSource, [center])
```

### stateanim
Creates a state animation from a `.anim` file.

```
stateanim("filename", "initialState", "direction"=>"l")
```

**Held at a frame:** `frame: $k` shows frame `k` of the animation playing (0 the first; only frames
count, not the playlist's events or `filter` lines; clamped to the first and the last), and
`progress: $t` shows it `t` of the way through (0 the first frame, 1 and past it the last, the
frames weighed by their durations). Either holds it there instead of running it on its own clock,
and follows its parameters: `setParameter` moves it, and a new animation or state is held at the
frame the value says. A walk spread over a turn-based move's glide:

```
#hero programmable(state:[idle, walk]=idle, dir:[l, r]=l, glide:float=0) {
    stateanim("hero.anim", $state, direction=>$dir, progress: $glide): 0, 0
}
```

`AnimationSM.seekFrame(n)` / `seekProgress(t)` do the same from code.

**Layers left out:** `hide => [weapon_front, weapon_back]` does not draw those layers of a layered
`.anim`, as `sm.layer(name).visible = false` does (an overlay pack's own weapon drawn on a library
figure). On a `staticRef` or `dynamicRef` of a figure it hides them in every stateanim the figure
draws: `staticRef(two_handed_attacks, facing=>se, hide => [weapon_front, weapon_back])`. A name the
`.anim` has not is an error naming it and the layers it has. `hide => value` without a list still
selects a state named `hide` (on a ref, it is the target's argument `hide`).

### stateanim construct
Creates a state animation inline without requiring a separate `.anim` file. Each state maps to a sheet animation with FPS and optional flags.

```
stateanim construct("initialState",
  "state1" => sheet "sheetName", tileName, fps, loop
  "state2" => sheet "sheetName", tileName, fps
)
```

**Parameters per state:**
* `sheet "sheetName"` - atlas sheet to load tiles from (required)
* `tileName` - animation tile name in the atlas (required); a string as any other, so built from parameters in single quotes (`'body_${dir}_human'`) or with `+` (`"body_" + $dir`), an enum parameter by its value's name
* `fps` - frames per second (required)
* `loop` - if present, animation loops forever; if omitted, plays once
* `center` - if present, tiles are centered

The first argument is the initial state to play on creation.

**Optional `externallyDriven` flag:** A second positional argument before the state map disables the internal timer. The animation advances only when game code calls `sm.update(dt)`, which is useful for syncing animation progress to gameplay variables (e.g. charge level, movement distance) instead of wall-clock time.

```
stateanim construct("idle", externallyDriven,
  "idle" => sheet "hero", idle, 10, loop
  "charge" => sheet "hero", charge, 10
)
```

```haxe
// game code — drive the AnimationSM manually
animSM.update(dt * customSpeed);
```

Note: unlike particles (which use `advanceTime(dt)`), `AnimationSM` exposes `update(dt)` for manual advancement. See `docs/anim-reference.md` for the full `AnimationSM` API.

**Example:**
```
@scale(4) stateanim construct("state2",
  "state1" => sheet "demo", indexed-tile, 10, loop
  "state2" => sheet "demo", tile-center, 10
): 200, 300
```

This creates a two-state animation: `state1` plays the `indexed-tile` animation from the `demo` atlas at 10 FPS looping, and `state2` plays `tile-center` at 10 FPS once. The animation starts in `state2`.

### flow
Creates an h2d.Flow layout container.

```
flow([optional params])
```

**Optional params:**
* `maxWidth:<int>`, `maxHeight:<int>`, `minWidth:<int>`, `minHeight:<int>`
* `lineHeight`, `colWidth`
* `layout`: `vertical` | `horizontal` | `stack`
* `paddingTop`, `paddingBottom`, `paddingLeft`, `paddingRight`, `padding`
* `debug`: `true` | `false`
* `multiline`: `true` | `false` — enables multi-line content wrapping
* `horizontalSpacing:<int>`, `verticalSpacing:<int>`
* `background: ninepatch(sheet, tile [, stretch | tile])` — adds a 9-patch background to the flow, stretched unless told `tile` (or the programmable's `settings { ninepatch => tile }` says so)
* `overflow`: `expand` | `limit` | `scroll` | `hidden` — controls child overflow behavior (default: `limit`)
* `fillWidth`: `true` | `false` — children fill available width
* `fillHeight`: `true` | `false` — children fill available height
* `reverse`: `true` | `false` — reverses child rendering order
* `horizontalAlign`: `left` | `right` | `middle` — default horizontal alignment for children
* `verticalAlign`: `top` | `bottom` | `middle` — default vertical alignment for children

#### Per-element flow properties

Children of a `flow()` can use `@flow.*` annotations to override layout properties per-element:

```
flow(layout: vertical, minWidth: 100) {
    bitmap(...): 0, 0                                      // default alignment
    @flow.halign(right) bitmap(...): 0, 0                  // right-aligned in flow
    @flow.halign(middle) @flow.offset(5, 0) bitmap(...): 0, 0  // centered + offset
    @flow.absolute bitmap(...): 20, 10                     // removed from layout, freely positioned
}
```

* `@flow.halign(left|right|middle)` — override horizontal alignment
* `@flow.valign(top|bottom|middle)` — override vertical alignment
* `@flow.offset(x, y)` — pixel offset within the flow
* `@flow.absolute` — exclude from flow layout (for overlays, badges, indicators)

Multiple `@flow.*` annotations can be chained. Parser validates that `@flow.*` is only used on children of a flow (or inside `repeatable` within a flow).

### spacer
Inserts empty space inside a `flow` container. Only valid as a child of `flow`.

```
spacer(width, height)
```

* `width`, `height` — fixed dimensions of the spacer (integer or `$reference`)

### point
Creates a point (not displayed) for positioning items.

```
#test point: 200,450
```

### apply
Conditionally apply settings to a node:

```
ninepatch("cards", "card-base-patch9", 150,200) {
  @(state=>selected) apply {
    filter:glow(color:white, alpha:0.9, radius:15, smoothColor:true)
  }
}
```

Supports `filter`, `scale`, `alpha`, `rotate`, `blendMode`, `tint`, and `pos`. `pos` composes *additively* with the parent's existing placement (`parent.x += dx; parent.y += dy`) — same semantics as the builder's `addPosition`. `tint` requires a Drawable parent. Overlapping `apply` entries on the same parent compose by declaration order via a reset-and-replay pass: every entry's baseline is restored, then matched entries fire in order. The pass runs when an entry's condition flips, when the parent's own `$param` value changes, or when a parameter an entry's own values use changes (`apply { alpha: $a }` follows `$a`), and on nothing else, so what the game set on the parent stays through an unrelated `setParameter`.

### text
Creates simple text with font, content, and color. Always creates plain `h2d.Text`.

```
text(fontname, text, textcolor[, align, maxWidth], options)
```

**Options:**
* `letterSpacing` - float
* `lineSpacing` - float
* `lineBreak` - bool
* `dropShadowXY` - float, float
* `dropShadowColor` - color
* `dropShadowAlpha` - float
* `autoFit: <mode> [font1, font2, ...]` — automatic font fallback (see below)

Does not support markup, `styles:`, `images:`, or `condenseWhite:`. Use `richText()` for rich text features.

**Example:**
```
@(status=>hover) text(dd, $buttonText, 0xffffff12, center, 200): 0,10
text(dd, "Hello world", white, left, 600): 4, 4
```

### richText
Creates rich text with `[tag]...[/]` BBCode-style markup. Always creates `h2d.HtmlText`.

```
richText(fontname, text, textcolor[, align, maxWidth], options)
```

**Options:**
* `letterSpacing` - float
* `lineSpacing` - float
* `lineBreak` - bool
* `dropShadowXY` - float, float
* `dropShadowColor` - color
* `dropShadowAlpha` - float
* `styles: {name: color(#hex) font("name"), ...}` — named text styles with `color()` and/or `font()` wrappers
* `images: {name: tileSource, ...}` — named inline images for `[img:name]` markup
* `condenseWhite: true` — collapse whitespace
* `autoFit: <mode> [font1, font2, ...]` — automatic font fallback (see below)

`maxHeight`, `minWidth`, `minHeight`, `lineHeight` and `colWidth` are `flow()` parameters, not text options: `richText` refuses them.

**Rich text markup:** Text strings support `[tag]...[/]` BBCode-style markup. Markup is always processed via `TextMarkupConverter`.
* `[styleName]...[/]` — apply named style (defined in `styles:`); a `[word]` that is none of the declared styles is text, so `'[gold]Press [A] to jump[/]'` from a parameter keeps `[A]` as written and `[/]` closes `[gold]`
* `[br]` — line break (self-closing)
* `[img:name]` — inline image (self-closing, defined in `images:`)
* `[align:center]...[/]` — paragraph alignment (`left`, `center`, `right`)
* `[link:id]...[/]` — hyperlink (fires `callback("link:id")`)
* `[[` — escape sequence for literal `[`
* `[markup]` and `${param}` coexist in single-quoted strings — e.g., `'[damage]${dmg}[/]'`

**Style definitions:** Each style needs at least `color()` or `font()`. Both accept `$param` for dynamic updates.
```
styles: {damage: color(#FF0000), gold: color(#FFD700) font("boldFont"), highlight: color($hlColor)}
```

**Image definitions:** Curly brace map with colon separators.
```
images: {coin: generated(color(14, 14, #FFD700)), sword: sheet("items", "sword_16")}
```

**Codegen setters:** `setStyleColor_<name>()`, `setStyleFont_<name>()`, `setImageTile_<name>()` are generated for direct API access.

**Example:**
```
richText(dd, "Deal [damage]50[/] for [gold]100g[/]", white, left, 600,
    styles: {damage: color(#FF0000), gold: color(#FFD700) font("dd")}): 4, 4
```

### autoFit (text and richText)

Automatic font fallback when text exceeds available space. Works with both `text()` and `richText()`.

**Modes:**
* `autoFit: width [font1, font2]` — try primary font, then fallbacks in order; use first that fits `maxWidth`
* `autoFit: box(w, h) [font1, font2]` — try fonts in order; use first that fits width AND height
* `autoFit: fill [font1, font2, ...]` — try ALL fonts (including primary); pick the largest that fits `maxWidth`
* `autoFit: fill box(w, h) [font1, font2, ...]` — try ALL fonts; pick the largest that fits both dimensions

Width/fill modes require `maxWidth` to be set. Box dimensions are absolute pixels (divided by `@scale` internally). For `width`/`box` modes, the font list contains fallback fonts only. For `fill` modes, the primary font is also a candidate.

Supports incremental updates — re-runs font selection when `$param` text changes at runtime. Full codegen/macro parity.

```
// Width mode: dd first, fall back to m3x6, then f3x5
text(dd, "Hello", #44FF44, left, 100, lineBreak: false,
    autoFit: width [m3x6, f3x5]): 1, 1;

// Fill mode: pick largest fitting font
text(f3x5, "Fill this", #44BBFF, left, 150, lineBreak: false,
    autoFit: fill [pixellari, dd, m6x11, m3x6, f3x5]): 1, 1;

// Box mode with richText
richText(dd, "Deal [dmg]50[/] fire", white, left, 150, lineBreak: false,
    autoFit: width [m3x6, f3x5],
    styles: {dmg: color(#FF4444)}): 1, 1;
```

### tilegroup
Optimized element for constructing objects with many elements (e.g., HP bars). Allows `bitmap`, `ninepatch` (not animated: no `fps:`), `point`, `repeatable`, `repeatable2d`, `pixels`, `@switch` and `@final` children. Converted into a single drawable object.

```
#name programmable tileGroup(...)
```

Content is baked once at build time, so conditionals keyed on programmable parameters are rejected (`BuilderError code="tilegroup_conditional"`, and at compile time under `@:manim`) — in both the root form above and the nested `tilegroup {}` element. Under `@:manim` the root form is one TileGroup too, baked by the builder with the instance's parameters. Conditionals keyed on `repeatable` loop variables are allowed (they iterate at build time).

### programmable
Core element of the library. Creates an instance of all children belonging to this programmable.

```
#list-panel programmable(width:uint=200, height:uint=200) {
  scale:1
  ninepatch("ui", "Window_3x3_idle", $width+4, $height+8): -2,-4
}
```

### repeatable
Repeats children with various iterators.

When an iterator depends on a parameter, its body also follows changes to the parameters it reads. For example, `step($n / 2)` produces two items for both 4 and 5. If a bitmap inside the repeat uses `$n` for its width, changing 4 to 5 still updates both bitmaps. In a repeat over animation frames, changing the animation name or a selector updates the frames even when the new animation has the same length.

**Step iterator:**
```
repeatable($varname, step(repeatCount, dx: N, dy: N))
```

`dx:` and `dy:` are named (positional values are a parse error); either may be left out.

**Layout iterator:**
```
repeatable($varname, layout(layoutName))
```

**Array iterator:**
```
repeatable($varname, array($valueVar, arrayName))
```

`$varname` is the index, `$valueVar` the element.

**Range iterator:**
```
// Positional (exclusive end):
repeatable($varname, range(start, end[, step]))

// Named parameters — inclusive end (to:) or exclusive end (until:):
repeatable($varname, range(from: start, to: end[, step: s]))
repeatable($varname, range(from: start, until: end[, step: s]))
```

- `from:` — start value (required for named syntax)
- `to:` — inclusive end (`to: 5` includes 5), in either direction
- `until:` — exclusive end (`until: 5` excludes 5, same as positional)
- `step:` — step increment (optional, defaults to 1). A negative step counts down: `range(from: 5, to: 1, step: -1)` yields 5,4,3,2,1. A literal step of 0 is a parse error; a step expression or `$param` that resolves to 0 fails the build with a `BuilderError`

**Stateanim iterator:**
Iterates over all frames of an animation from a `.anim` file. Exposes `$bitmap` (the tile source) and `$index`.
```
repeatable($index, stateanim($bitmap, "filename.anim", "animationName", stateKey=>stateValue))
```

**Tiles iterator:**
Iterates over tiles from an atlas sheet. Has two variants:

1. **Full iteration** - all tiles in sheet, exposes `$bitmap`, `$tilename`, and `$index`:
```
repeatable($index, tiles($bitmap, $tilename, "sheetName"))
```

2. **Filtered by tile name** - only frames of a specific tile, exposes `$bitmap` and `$index`:
```
repeatable($index, tiles($bitmap, "sheetName", "exactTileName"))
```

**2D repeatable:**
```
repeatable2d($x, $y, <iteratorX>, <iteratorY>)
```

Note: `stateanim` and `tiles` iterators are not supported in `repeatable2d`.

**Examples:**
```
repeatable($i, range(0, 3)) {
  text(pikzel, 'Index: ${$i}', #fff, left, 100): $i*20, 0
}

repeatable($i, range(from: 0, to: 5)) {
  // inclusive: 0,1,2,3,4,5
  text(pikzel, $i, #fff, left, 20): $i*25, 0
}

repeatable($i, range(from: 1, to: 10, step: 2)) {
  // inclusive with step: 1,3,5,7,9
  text(pikzel, $i, #fff, left, 20): $i*25, 0
}

repeatable($i, step(10, dx:10)) {
  pixels (rect 0,0, 5, 5, #fff);
}

repeatable2d($x, $y, step(3, dx:10), step(2, dy:20)) {
  bitmap("cell.png"): 0,0
}

// Iterate over animation frames from .anim file
repeatable($index, stateanim($bitmap, "marine.anim", "idle", direction=>r)) {
  bitmap($bitmap): $index * 70, 0
  text(dd, ""+$index, yellow, left, 50): $index * 70, 60
}

// Iterate over all tiles in an atlas sheet
repeatable($index, tiles($bitmap, $tilename, "crew2")) {
  bitmap($bitmap): ($index % 8) * 35, ($index div 8) * 20
}

// Iterate over frames of a specific tile in an atlas
repeatable($index, tiles($bitmap, "crew2", "Arrow_dir0")) {
  bitmap($bitmap): $index * 35, 0
}
```

### Indexed Named Elements

Inside `repeatable`, element names can include the loop variable to create per-iteration named references:

```
repeatable($i, step(4, dx: 40)) {
    #label[$i] text(f3x5, $i, #ffffffff): 14, 0
    #icon[$i] bitmap(generated(color(32, 32, #885522))): 0, 10
}
```

This creates `label_0`, `label_1`, `label_2`, `label_3` and matching `icon_0`..`icon_3`.

**Builder access:**
```haxe
result.getUpdatableByIndex("label", 0).updateText("Fireball");
result.getUpdatableByIndex("icon", 2).updateTile(someTile);
```

**Codegen access:**
```haxe
instance.get_label(0);  // h2d.Object (cast to h2d.Text)
instance.get_icon(2);   // h2d.Object (cast to h2d.Bitmap)
```

**An index can be an expression** of the loop variables of the repeatables around the element, numbers and `@final`s of those (`+ - * / % div`, parentheses, unary minus), so nested repeatables number one list:

```
repeatable($row, range(0, 4)) {
    repeatable($c, range(0, 3)) {
        #card[$row * 3 + $c] dynamicRef(upgradeCard, line => $row): $c * 206, $row * 130
    }
}
```

`getDynamicRefByIndex("card", 0)` to `getDynamicRefByIndex("card", 11)`, row by row, in the builder and codegen alike; sibling repeatables can go on with one list (`#item[$i]`, then `#item[$j + 2]`). The index is the element's key, fixed when it is built, so a parameter cannot be in it (a parse error, through a `@final` too: use a constant `@final cols = 3`, or a 2-D index `#card[$c, $row]`). Two elements given one index are a build error naming the index as written, unless they are in mutually exclusive `@()`/`@else` arms.

### slot
Defines a swappable container whose content can be replaced at runtime. Children are default content shown when no replacement is set. Requires a `#name` prefix.

```
#footer slot {
    // default content
    text(f3x5, "default", #ffffffff): 0, 50
}
```

**Indexed slots** inside `repeatable` use the `#name[$i]` syntax:

```
repeatable($i, step(3, dx: 70)) {
    #icon[$i] slot {
        bitmap(generated(color(20, 20, #555555))): 20, 10
    }
}
```

This creates slots `icon_0`, `icon_1`, `icon_2`.

**Builder access:**
```haxe
// Non-indexed slot
result.getSlot("footer").setContent(myWidget);
result.getSlot("footer").clear();  // restores default content

// Indexed slot — index is required
result.getSlot("icon", 0).setContent(itemIcon);
result.getSlot("icon", 2).clear();

// Mismatches throw errors:
result.getSlot("icon");        // Error: indexed slot requires index
result.getSlot("footer", 0);  // Error: non-indexed slot rejects index

// Existence check — never throws
if (result.hasSlot("footer")) { ... }
if (result.hasSlot("icon", 5)) { ... }   // indexed slot whose iteration may have shrunk
```

`hasSlot(name, ?index, ?indexY)` returns `false` when the result has no slots, when the name is unknown, or when the requested kind/index doesn't match a present slot. Useful when an indexed slot's iteration count can shrink at runtime (e.g. `repeatable` driven by a `setParameter()`-updated count) — callers can query each index without wrapping `getSlot` in try/catch.

**Codegen access:**
```haxe
// Named accessors
instance.getSlot_icon(0).setContent(itemIcon);
instance.getSlot_footer().clear();

// Generic accessor (same validation as builder)
instance.getSlot("icon", 0);
instance.getSlot("footer");
```

**SlotHandle API:**
* `setContent(obj:h2d.Object)` — hides defaults, adds replacement
* `clear()` — removes replacement, restores defaults
* `getContent():Null<h2d.Object>` — returns current replacement or null
* `container:h2d.Object` — the underlying container object

### Parameterized Slots

Slots can declare parameters (same syntax as `programmable()`) to support visual states via conditionals and expressions. The slot body contains decorations that respond to parameter changes, while `slotContent` marks where `setContent()` inserts runtime content.

```
#statusSlot slot(status:[empty,active,warning]=empty, label:string="Slot") {
    @(status=>empty) ninepatch(ui, slotBgEmpty, 64, 64): 0, 0
    @(status=>active) ninepatch(ui, slotBgActive, 64, 64): 0, 0
    @(status=>warning) ninepatch(ui, slotBgWarning, 64, 64): 0, 0
    text(f3x5, $label, #ffffffff): 5, 50
    slotContent: 8, 8
}
```

Parameter types: same as `programmable()` — `uint`, `int`, `float`, `bool`, `string`, `color`, enum (`[val1,val2]`), range, flags.

Conditionals (`@()`, `@else`, `@default`) and expressions (`$param`) work inside the slot body. `slotContent` can only appear inside a slot body (parser-validated).

**Runtime API:**
```haxe
var slot = result.getSlot("statusSlot");

// Set content (same as basic slots)
slot.setContent(itemIcon);

// Update visual state via parameters
slot.setParameter("status", "active");
slot.setParameter("label", "Weapon");

// Content and decorations are independent:
// - setContent() controls the slotContent area
// - setParameter() controls the surrounding decorations
// - clear() only removes content, decorations remain
```

**Codegen access:**
```haxe
instance.getSlot_statusSlot().setContent(icon);
instance.getSlot_statusSlot().setParameter("status", "warning");
```

**Indexed parameterized slots** combine `#name[$i]` with parameters:
```
repeatable($i, step(3, dx: 70)) {
    #card[$i] slot(status:[empty,filled]=empty) {
        @(status=>empty) bitmap(generated(color(60, 80, #333333))): 0, 0
        @(status=>filled) bitmap(generated(color(60, 80, #336633))): 0, 0
        slotContent: 4, 4
    }
}
```

### ninepatch
Draws 9-patch from atlas (requires `split` with 4 values in atlas).

```
ninepatch(sheet, tilename, width, height)
ninepatch("ui", "panel", 200, 100, stretch)        // the middle and the edges stretched
ninepatch("ui", "panel", 200, 100, tile)           // repeated (the default, explicit)
ninepatch("ui", "button_" + $style + "_hover", $w, $h)   // the sheet and the cell as expressions
ninepatch("ui", "warning", 60, 30, index: 3)       // the fourth frame of an indexed name
ninepatch("ui", "warning", 60, 30, fps: 8)         // the name's frames played in a loop
```

**How it fills.** A `ninepatch()` repeats its middle and its edges (`h2d.ScaleGrid` with
`tileCenter` and `tileBorders`), as it always did: a pattern or a plain fill looks the same at
any size. Art drawn to be stretched — a gradient fill, a bevel along the edge, a glow fading
inward — shows a seam at every repeat, and TexturePacker's `split` means stretch; say `stretch`
for it. `settings { ninepatch => stretch }` (or `tile`) on the programmable is the default for
every nine-patch in it, the element's own word winning. A `flow(background: ninepatch(…))`
stretches by default (Heaps' Flow default) and takes the same word: `background: ninepatch("ui",
"panel", tile)`. A nine-patch baked into a `tilegroup` stretches by default too, and `tile`
repeats it there.

**The sheet and the cell** are string expressions, as `bitmap(sheet(…))` takes them: a literal,
a `$param`, or `"button_" + $style + "_hover"`, so a theme with three button styles is one
`#button` with a `style` parameter, not three copies. `setParameter("style", …)` reloads the cell
into the grid that is drawn, in the builder and in codegen. An error for a cell the sheet has not
names the sheet and the cell.

**Frames.** An atlas name with several frames (`index: 0..3` entries) is one nine-patch a frame:
`index: n` draws frame `n` (a `$param` a game drives), `fps: n` plays them all in a loop from
`sync`, nothing to call from the game loop (`bh.base.AnimatedScaleGrid`: `frames`, `fps`,
`frameIndex`, `seek(i)`, `advance(dt)`); with both, `index:` is the frame it starts on. Every frame
must be split alike. A tile group takes `index:` but not `fps:`.

### layers
Enables children to use `layer` property for z-ordering.

```
layers() {
  @(cornerDirections=>2) layer(2) bitmap("png/Corner_090.png", center): 0,0
}
```

### mask
Clips all child content to a rectangular region. Wraps `h2d.Mask`.

```
mask(width, height) {
  bitmap(...): x, y
}
```

* `width`, `height` — size of the clipping rectangle (integer or `$reference`)
* Children positioned outside the mask bounds are clipped
* Supports `pos`, `scale`, `alpha` properties

### placeholder
Uses callback to get object to insert.

```
placeholder(onNoData, source)
```

Exactly two arguments, both required.

* `onNoData` (what is drawn when no object is given): `error`, `nothing`, or a tileSource
* `source`: `callback("name")`, `callback("name", $i)`, `builderParameter("name")`

### staticRef
Embeds another programmable with parameters. The result is built **once**, as a whole — it is not incremental itself, has no `setParameter()` of its own and is not stored in the `BuilderResult`.

Inside a programmable built incrementally (or a codegen instance), a `staticRef` whose target or arguments use the enclosing programmable's parameters (`staticRef(ship, dir=>$dir)`, `staticRef($which)`) is built again when one of them changes, so it follows the enclosing `setParameter()`; one that uses none (only literals, loop variables and `@final`s, which are fixed at build time) is never touched. A rebuild throws the old build away (its animations start over). A `staticRef` with children of its own is not rebuilt: changing such a parameter throws `untracked_param`.

```
staticRef(name [, <params>])
staticRef(external(externalName), name [, <params>])
staticRef(name [, <params>]) { <children> }
staticRef($param [, <params>])
```

Children are added inside the built reference — into its root when the referenced programmable has a root `pos:`, so they move with it.

Use for reusable visual templates that don't need runtime updates.

### dynamicRef
Embeds another programmable with **incremental mode** enabled, allowing parameters to be updated at runtime via `setParameter()`. Conditionals and expressions are re-evaluated when parameters change.

```
dynamicRef(name [, <params>])
dynamicRef(external(externalName), name [, <params>])
dynamicRef($param [, <params>])
```

The dynamic ref's `BuilderResult` is stored and accessible via `result.getDynamicRef("name")`:

```haxe
var result = builder.buildWithParameters("myScreen", []);
var hpBar = result.getDynamicRef("statusBar");
hpBar.setParameter("value", 25);   // updates visuals

// Existence check — never throws
if (result.hasDynamicRef("statusBar")) { ... }
```

`hasDynamicRef(name)` returns `false` when the result has no dynamicRefs at all or when the name is unknown. Reports presence only — a subsequent `getDynamicRef` may still throw at the call site if multiple unnamed sibling sites collide on the same key. Disambiguate by prefixing each site with a distinct `#name` (or `#name[$i]` inside a `repeatable`).

Use for elements that need dynamic parameter changes after building (health bars, status displays, etc.).

#### Dynamic programmable references

The reference name itself can be a parameter, allowing the target programmable to be chosen at runtime:

```manim
#statusBar programmable(value:uint=50) { ... }
#badge programmable(count:uint=0) { ... }

#panel programmable(template:string="statusBar", hp:uint=50) {
    dynamicRef($template, value=>$hp): 0, 0
}
```

When `template` is a parameter of the enclosing programmable (string or enum type), changing it triggers a **full rebuild**: the old programmable is torn down and the new one is built from scratch. Forwarded parameters (`value=>$hp`) are propagated incrementally when the template doesn't change.

- **A `$name` must be in scope**: a parameter, a loop variable or an `@final` (whose value names the programmable). Any other `$name` is a parse error that points at the bare name: `staticRef($card)` with no `card` in scope used to place the programmable `card`, and placed what a parameter said as soon as the file, or one importing it, got a parameter `card`. A `dynamicRef($final)` whose `@final` uses a parameter swaps the template when that parameter changes, as `dynamicRef($param)` does; one of a loop variable, or of an `@final` no parameter reaches, is placed as by the programmable's name (no container of its own), in the builder and in codegen
- **Only a string or enum parameter names a programmable**: `dynamicRef($x)` / `staticRef($x)` with `x` a `bool`, number, `color` or `tile` parameter is a parse error. A programmable named like such a parameter (`panel:bool` beside `#panel`) is placed by its bare name: `@(panel=>true) #panel dynamicRef(panel, kind=>lobby)`
- **A missing target is reported at the site**: `dynamicRef($template): $template is "nope", and there is no programmable "nope"` (`BuilderError`, code `missing_ref`), when the site is built or its template changes
- **Strict validation**: forwarded parameters must exist on the target programmable (runtime error if missing, allowed if target has a default)
- Works in both builder (via `IncrementalUpdateContext`) and codegen paths

**staticRef vs dynamicRef:**

| | `staticRef` | `dynamicRef` |
|---|---|---|
| Mutable at runtime | Built again when the enclosing parameters it uses change | Yes (`setParameter()`, changes in place) |
| Stored in BuilderResult | No | Yes (`getDynamicRef()`) |
| Overhead | Minimal | Higher (tracks changes) |

### Builder Incremental Update

Dynamic refs use **incremental mode** internally. You can also enable it directly via `buildWithParameters()`:

```haxe
var result = builder.buildWithParameters("statusBar", params, builderParams, indexedParams, true);
```

The last `true` parameter enables incremental mode. When enabled:
- All conditional branches are built (not just matching ones), with non-matching elements set to `invisible`
- Expression-dependent properties (text, color, size, position, alpha, tint, filters) are tracked
- Calling `setParameter()` re-evaluates conditionals and expressions without rebuilding the tree

**API:**
```haxe
// Single parameter update (applies immediately)
result.setParameter("value", 75);
result.setParameter("label", "ATK");

// Batch update (defers re-evaluation until endUpdate)
result.beginUpdate();
result.setParameter("value", 30);
result.setParameter("label", "MP");
result.endUpdate();  // applies all changes at once

// Access sub-dynamic refs
result.getDynamicRef("statusBar").setParameter("value", 25);
```

Calling `setParameter()` without incremental mode throws an error.

### Transition Declarations

Programmable elements can declare animated transitions for parameter changes. When a parameter with a transition is changed, visibility changes are animated via TweenManager instead of being instant.

```manim
#checkbox programmable(checked:bool=false, status:[normal,hover,pressed]=normal) {
    transition {
        checked: flipX(0.15, easeOutQuad)
        status: crossfade(0.1)
    }
    @all(status => normal, checked => true) bitmap(sheet("ui", "check_on_normal")): 0, 0
    @all(status => hover, checked => true) bitmap(sheet("ui", "check_on_hover")): 0, 0
    @all(status => normal, checked => false) bitmap(sheet("ui", "check_off_normal")): 0, 0
    @all(status => hover, checked => false) bitmap(sheet("ui", "check_off_hover")): 0, 0
}
```

**Transition types:**
- `none` — instant (default behavior)
- `fade(duration, ?easing)` — one-sided alpha animation (showing fades in, hiding fades out)
- `crossfade(duration, ?easing)` — sequential blend-through-zero: old state fades out over `duration`, then new state fades in over `duration` (total wall-clock duration = 2 × `duration`)
- `flipX(duration, ?easing)` — horizontal flip (scaleX to 0 then back to 1)
- `flipY(duration, ?easing)` — vertical flip (scaleY to 0 then back to 1)
- `slide(direction, duration, ?distance, ?easing)` — position + alpha offset (directions: `left`, `right`, `up`, `down`; distance defaults to 50px)

**Requirements:**
- `transition {}` block must be inside a `programmable` body
- Parameter names in the transition block must match declared programmable parameters
- TweenManager must be available (auto-injected via `ScreenManager.buildFromResource()`)
- Without TweenManager, falls back to instant visibility (backward compatible)

**Behavior:**
- In-progress transitions are finished immediately when a new parameter change occurs
- Property values (alpha, scale, position) are preserved across transitions
- Works with all UI controls that use incremental mode (button, checkbox, slider, etc.)
- Codegen path (`@:manim`): transitions are fully supported via `CodegenTransitionHelper`; `setTweenManager(tm)` (on every instance, reaching its dynamicRef children and parameterized slots) and `cancelAllTransitions()` methods are generated on instances; factory auto-injects `tweenManager` from `ProgrammableBuilder`

### interactive
Creates a hit-test region for UI interaction. Optionally carries an identifier and typed metadata.

```
interactive(width, height, id)
interactive(width, height, id, debug)
interactive(width, height, id, key => value, key2 => value2)
interactive(width, height, id, debug, key => value)
```

**Parameters:**
* `width`, `height` — size of the hit-test region (integer or `$reference`)
* `id` — string identifier (string or `$reference`)
* `debug` — optional flag to render a visible orange overlay with label (requires registered font)
* `key => value` — optional metadata pairs (string values by default)

**Typed metadata:**
Metadata values can be typed to match the settings system:
```
interactive(200, 30, "buyBtn", action => "buy", price:int => 100, weight:float => 1.5)
interactive(120, 40, $idx, type:string => "slot", slot:int => $i)
interactive(200, 30, "toggle", enabled:bool => true, color:color => #FF0000)
```

Supported types: `int`, `float`, `string` (default when no type specified), `bool`, `color`. Untyped `key => true`/`key => false` auto-infers as bool. Keys and values can be `$references`. Access via `BuilderResolvedSettings`: `has(key)`, `getStringOrDefault(key, default)`, `getIntOrDefault(key, default)`, `getFloatOrDefault(key, default)`, `getBoolOrDefault(key, default)`, `getColorOrDefault(key, default)` (and matching `*OrException` variants). Color settings must be read with `getColorOrDefault` / `getColorOrException` — `getIntOr*` / `getFloatOr*` throw on a color setting (use the dedicated color accessor for `0xAARRGGBB` values).

When a typed metadata value is a `$param` reference, the parser validates at parse time that the meta type is compatible with the param's declared type. `:int` / `:color` accept int-backed params (`int`, `uint`, `range`, `color`, `bool`, `hexDirection`, `gridDirection`); `:float` accepts any numeric param; `:bool` accepts `bool`/`int`/`uint`/`range`/direction; `:string` accepts anything except `flags`, `array`, and `tile`. Mismatches throw a parse error naming the key, declared meta type, referenced param, and its type — the runtime builder's lenient `resolveAs*()` and the codegen's strict `RSV<Type>` emitters would otherwise resolve the same source incompatibly. Literals (`price:int => 100`) and `@final` refs are unaffected.

**Event filtering:**

Control which events an interactive emits via the `events:` metadata:

```
interactive(200, 30, "myBtn", events: [hover, click])
interactive(200, 30, "tooltip-trigger", events: [hover])
```

| Flag | Events controlled |
|------|-------------------|
| `hover` | `UIEntering` + `UILeaving` |
| `click` | `UIClick` |
| `push` | `UIPush` + `UIClickOutside` + outside-click tracking |

Default: all events enabled. Omitting `events:` emits all event types.

**autoStatus (screen auto-wiring):**

Auto-wire Normal/Hover/Pressed state management — no manual helper needed:

```
interactive(200, 30, "shopBtn", autoStatus => "status", events: [hover, click, push])
```

When `screen.addInteractives(result)` detects `autoStatus` metadata, it automatically creates an internal `UIRichInteractiveHelper` and wires hover/press/leave state transitions. Events still reach `onScreenEvent()` for game logic.

**bind (manual wiring):**

For custom state management (e.g., `UICardHandHelper`), use `bind` with a manually-created `UIRichInteractiveHelper`:

```
interactive(200, 30, "card", bind => "status", events: [hover, click, push])
```

An interactive cannot have both `autoStatus` and `bind`.

**Cursor metadata:**

```
interactive(200, 30, "buyBtn", cursor => "pointer")
interactive(200, 30, "dragArea", cursor.hover => "move", cursor.disabled => "default")
```

Pre-registered names: `default`, `pointer`/`button`, `move`, `text`, `hide`/`none`. Register custom cursors via `CursorManager.registerCursor("name", cursor)` (a name code or a file
has taken is an error until `unregisterCursor`; an OS cursor's may be replaced once, and
`unregisterCursor` gives it the OS cursor back).

**UI integration:**
* `UIInteractiveWrapper` wraps the interactive as a `UIElement` with `UIElementIdentifiable`
* Screen methods: `addInteractive(obj, prefix)`, `addInteractives(result, prefix)`, `removeInteractives(prefix)`
* Emits `UIInteractiveEvent(event, id, metadata, pointer)` — pattern match in `onScreenEvent`. `pointer` is the `Pointer` that made it (`Pointer.mouse`, or a finger: `pointer.kind == Touch`, two fingers told apart with `==`):
  ```haxe
  case UIInteractiveEvent(UIClick, id, meta, pointer): // left click (or a finger's tap)
  case UIInteractiveEvent(UIEntering(_), id, meta, pointer): // hover enter
  case UIInteractiveEvent(UILeaving, id, meta, pointer): // hover leave
  case UIInteractiveEvent(UIPush, id, meta, pointer): // left button down
  case UIInteractiveEvent(UIClickOther(button), id, meta, pointer): // right (1) / middle (2) click, or a finger held (1)
  ```
* `UIPush`/`UIClick` are the left button's; another button's press sends nothing and its release `UIClickOther(button)`. A finger held `UIInteractiveWrapper.longPressSeconds` (0.5 s; `longPress:float => s` in the metadata, 0 none) is `UIClickOther(1)` and its lift no `UIClick`. `screen.lastPointerKind` (`Mouse`/`Touch`) says what made the last press, move or release
* Each finger is its own pointer, with its own hover, capture and press (one finger holds a button while another drags a slider). An element is entered by the first pointer over it and left by the last. A press's outside click is its finger's alone while that finger is down. The finger that starts a card hand's, a grid cell's, a draggable's, a slider's or a scrollbar's drag owns it until it ends; `PointerEvent.current` is the pointer of the event being handled

### settings
Emits setting values to the build.

```
settings{key1=>value1, key2=>value2, ...}
```

Values can be typed, similar to interactive metadata:
```
settings{action => "buy", price:int => 100, weight:float => 1.5, fontColor:color => white}
```

Supported types: `int`, `float`, `string` (default when no type specified), `color` (accepts named colors like `white`, `red`, hex `#ff7f50`, or `0xAARRGGBB` Heaps literal — stored as int). See [Color Format](#color-format) for the `#` vs `0x` semantics.

**Dotted keys** target sub-components in multi-builder UI elements (dropdown, scrollable list):
```
settings{item.fontColor:int => 0xFFff0000, scrollbar.thickness:int => 6}
```
The prefix (`item`, `scrollbar`, `dropdown`) routes the setting to the corresponding sub-builder. Unprefixed settings go to the main builder. See the [UI Components](#ui-components) section for valid prefixes per component.

---

## Coordinate Systems (xy)

### Basic Coordinates

* `x,y` - offset coordinates
* `;` - 0,0 offset
* `layout(layoutName [, index])` - coordinates from layout

### Grid Coordinates

Requires a `grid:` declaration inside the element body:

```manim
#test programmable(n:uint=0) {
    grid: 20, 20
    bitmap(tile): $grid.pos($n, 0)
}
```

* `$grid.pos(x, y)` - grid position (use `.offset(x, y)` suffix for pixel offsets)
* `$grid.width` - grid cell width (spacingX)
* `$grid.height` - grid cell height (spacingY)

Named grid systems use `#name`:

```manim
#test programmable(n:uint=0) {
    grid: #smallGrid 10, 10
    grid: #bigGrid 40, 40
    bitmap(tile): $smallGrid.pos($n, 0)
    bitmap(tile): $bigGrid.pos($n, 0)
}
```

### Hex Coordinates

Requires a `hex:` declaration inside the element body:

```manim
#test programmable(n:uint=0) {
    hex: pointy(16, 16)
    bitmap(tile): $hex.cube(0, 0, 0)
}
```

* `$hex.cube(q, r, s)` - hex cube coordinates
* `$hex.corner(index, scale)` - position at hex polygon corner
* `$hex.edge(direction, scale)` - position at hex polygon edge
* `$hex.offset(col, row, even|odd)` - hex offset coordinates (pointy: odd-r / even-r, rows shoved; flat: odd-q / even-q, columns shoved)
* `$hex.doubled(col, row)` - hex doubled coordinates (pointy: double-width; flat: double-height)
* `$hex.pixel(x, y)` - snap pixel position to nearest hex center
* `$hex.width` - hex cell width
* `$hex.height` - hex cell height

Cell-relative hex methods (position relative to a specific hex cell):

* `$hex.cube(q, r, s).hexCorner(index, scale)` - corner of a specific hex cell
* `$hex.cube(q, r, s).hexEdge(direction, scale)` - edge of a specific hex cell

### Coordinate Value Extraction (.x / .y)

Any coordinate method call can have `.x` or `.y` appended to extract a single component as a numeric value. This is useful in expressions:

```manim
#test programmable(n:uint=0) {
    grid: 20, 15
    hex: pointy(16, 16)
    bitmap(generated(color($grid.pos($n, 0).x + 5, $grid.pos($n, 0).y, #f00))): 0, 0
    text(dd, '${$hex.corner(0, 1.0).x}', #fff): 0, 0
}
```

### Extra Point Coordinates

Query extra points from `.anim` state animations as positioning coordinates. Resolved at build time from the animation's initial state.

**From a named stateanim element** (Mode 1):

```manim
#player stateanim("player.anim", "idle", direction=>"l"): 100, 100
bitmap(...): $player.extraPoint("bulletSpawn")
bitmap(...): $player.extraPoint("bulletSpawn", fallback: 50, 50)
bitmap(...): $player.extraPoint("bulletSpawn").offset(10, 0)
```

* `$ref.extraPoint("pointName")` - position from current animation's extra point, where the element draws it: in the space the element is placed in, moved by its position and scaled and turned as it is (a marker placed at it sits on the art; do not add the element's position again). Of a name in several `@()` arms, the arm drawn is used. It follows the element: worked out again when a parameter turns it (`direction => $dir`), moves it (`pos: $px, 200`) or shows another arm of it; a stateanim moved from code is not followed
* `$ref.extraPoint("pointName", fallback: coords)` - with fallback if point not found

**Directly from an .anim file** (Mode 2):

```manim
bitmap(...): extraPoint("player.anim", "fire-up", "fire", direction=>"r")
bitmap(...): extraPoint("player.anim", "idle", "fire", direction=>"l", fallback: 0, 0)
```

* `extraPoint("file", "animName", "pointName", selectors...)` - load anim, play animation, query point (no element: the animation's own point, at the origin)
* Optional `fallback: coords` as last argument

When a point is not found: throws if no `fallback:` specified, uses fallback coordinates otherwise. Fallback accepts any coordinate type. `.offset()` suffix supported on both modes. Works in both builder and codegen.

**`.x`/`.y` extraction in expressions:**

Extra point coordinates can be extracted as scalar values for use in text interpolation and arithmetic:

```manim
#player stateanim("player.anim", "idle", direction=>"l"): $PX, $PY
text(font, '${$player.extraPoint("fire").x},${$player.extraPoint("fire").y}', #FF0000): 0, 0             // where it is drawn
text(font, '${$player.extraPoint("fire").x - $PX},${$player.extraPoint("fire").y - $PY}', #FF0000): 0, 12 // beside the player
```

With fallback (positional args instead of `fallback:` keyword):
```manim
text(font, '${$ref.extraPoint("missing", 99, 88).x}', #00FF00): 0, 0
```

### Context Properties

* `$ctx.width` - width of the scene (`BuilderParameters.scene`; the build throws without one)
* `$ctx.height` - height of the scene (likewise)
* `$ctx.random(min, max)` - random value between min and max
* `$ctx.font("name").lineHeight` - line height of the named font
* `$ctx.font("name").baseLine` - baseline offset of the named font
* `$ctx.font("name").capTop` - where the capital letters start, from the top of the line (the measured ink's top, else the `yoffset` of `H`; `0` if the font has no `H`)
* `$ctx.font("name").capHeight` - how tall the capital letters are (the measured ink's height, else the `height` of `H`; `baseLine` if the font has no `H`)
* `$ctx.font("name").xHeight` - how tall the small letters are above the baseline (measured, else the glyph box of `x`)
* `$ctx.font("name").descent` - how far g, j, p, q and y reach below the baseline

To centre text vertically in a box on its capitals, whatever the font's padding, place it at `y = ($h - $ctx.font(f).capHeight) div 2 - $ctx.font(f).capTop` (`lineHeight` sits a pixel font a little high). A font given measured metrics gives its ink's values, so a distance field's padding is left out. The game gives them, once a font (no `.fnt` is read by itself): `FontManager.setMetricsFromFnt(font, hxd.Res.fonts.exo2)` reads `capTop= capHeight= xHeight= descent=` from the info line of the `.fnt` the font was made from, and `FontManager.setMetrics(font, FontManager.metricsOfFnt(fntText))` does the same from its text. Centred and right-aligned text is aligned by its ink, not its advances, so the X offset a font is registered with moves left-aligned text alone.

Font metrics are resolved at build time and can be used in expressions:

```manim
#demo programmable() {
    bitmap(generated(color(4, $ctx.font("dd").lineHeight, #55aa55))): 0, 0
    text(dd, "Sample", white, left): 6, 0
    text(f3x5, "below", #aaa, left): 6, $ctx.font("dd").lineHeight + 2
}
```

---

## Filters

Filters can be applied to any visual element. Most parameters support expressions.

* `replacePalette(paletteName, sourceRow, replacementRow)`; `replacePalette(external(alias), paletteName, sourceRow, replacementRow)` for a palette of the file imported as `alias`
* `replaceColor([sourceColors...], [replacementColors...])`
* `outline(size, color)`
* `saturate(value)` - 0.0=grayscale, 1.0=normal
* `brightness(value)` - 0.0=black, 1.0=normal
* `grayscale(value)` - 0.0=no effect, 1.0=full grayscale
* `hue(value)` - hue rotation angle
* `blur(radius, gain, [quality], [linear])`
* `pixelOutline(knockout, color, knockoutStrength [, smoothColor])`
* `pixelOutline(inlineColor, outlineColor, fillColor [, smoothColor])`
  * The first `inlineColor` is the mode keyword; the third positional argument is the inner fill color drawn on top of the source. Trailing `, smoothColor` keyword enables smoothed edge blending (defaults to off).
* `dropShadow(distance, angle, color, alpha, radius, gain, quality)`
* `glow(color, alpha, [radius], [gain], [quality], [smoothColor], [knockout])`
* `group(filter1, filter2, ...)`
* Custom filters registered via `FilterManager.registerFilter(name, paramDefs, factory)` — see below
* The engine's shaders, written the same way (`crt(curve: 0.2)`, `dissolve(amount: $t)`, a ground with
  `generated(shader(water, w, h))`, a whole stage with `ScreenManager.setStageShader`): see Shaders in
  `manim-reference.md`, and `bh.multianim.ShaderCatalog` for every parameter

**Examples:**
```
filter: outline(2, red)
filter: pixelOutline(knockout, ?($owner == "Player") #0f0 : #f00, 0.9)
filter: group(outline(?($selected) 2 : 0, yellow), brightness(?($active) 1.2 : 0.8))
```

### Custom Filters

Register custom filters from game code via `FilterManager`, then use them by name in `.manim`:

```haxe
// Registration (game init)
FilterManager.registerFilter("perlinNoise", [
    {name: "seed", type: CFFloat, defaultValue: 0.0},
    {name: "scale", type: CFFloat, defaultValue: 10.0},
    {name: "intensity", type: CFFloat, defaultValue: 0.5},
], (params) -> {
    return new PerlinNoiseFilter(params["seed"], params["scale"], params["intensity"]);
});
```

```manim
// Usage in .manim
filter: perlinNoise(42.0, 8.0, 0.6)
filter: group(perlinNoise(42.0, 12.0, 0.8), outline(1, #000000))
```

Parameter types: `CFFloat`, `CFColor` (hex colors), `CFBool` (true/false). `$param` references work in arguments. Missing args use defaults; no default = required. Names are case-insensitive and cannot shadow built-in filters.

Validation: `FilterManager.validateCustomFilters(parseResult.customFilterRefs)` or `builder.validateCustomFilters()`.

---

## Parameter Types

* `enum`: `name:[value1, value2]` or with default `status:[hover, pressed]=normal`
* `range`: `name:num..num`, e.g., `count:1..5 = 5`
* `int`: `count:int`, e.g., `delta:int = 0`
* `uint`: `count:uint`, e.g., `count:uint = 5`
* `float`: `size:float`, e.g., `opacity:float = 0.8`
* `flags`: `mask:flags(bits)`, e.g., `mask:flags(6)`
* `string`: `name="myname"` (always has default)
* `hexdirection`: `dir:hexdirection` (0..5)
* `griddirection`: `dir:griddirection` (0..7)
* `bool`: `true`/`false`, `yes`/`no`, or `0`/`1`
* `color`: `color:<color>`, e.g., `color:#f0f` or `red` — see [Color Format](#color-format) for literal syntax
* `tile`: `name:tile` — a tile source passed at runtime (no default allowed). Used with `bitmap($name)` to display caller-provided tiles. In generated code, maps to `Dynamic` (accepts `h2d.Tile`). For the builder, pass via `TileHelper.sheet("atlas", "tile")` or `TileHelper.file("img.png")`.

---

## Color Format

Colors are stored internally as Heaps `0xAARRGGBB` ints. Two literal syntaxes are supported:

**CSS `#` forms** — 3/6-digit shorthand assumes opacity:
```
#F00       // → 0xFFFF0000  (baked opaque)
#FF0000    // → 0xFFFF0000  (baked opaque)
#FF000080  // → 0x80FF0000  (CSS RGBA with alpha last, converted to Heaps AARRGGBB)
```

**Heaps `0x` forms** — preserved **verbatim**, top byte IS alpha:
```
0xFFFF0000  // opaque red       (alpha=0xFF, red=0xFF)
0x80FF0000  // 50% red
0xFF0000    // TRANSPARENT red  (alpha=0x00) — usually not what you want
0x00000000  // fully transparent
```

Named colors (`red`, `blue`, `transparent`, ...) are baked at parse time — all opaque except `transparent` which is `0x00000000`.

**Runtime semantics (strict-D):** nothing in the runtime rewrites alpha. `instance.setColor(0)` stores `0` (fully transparent), not `0xFF000000`. `setParameter("c", 0xFF0000)` stores `0x00FF0000` (transparent red), not `0xFFFF0000`. If you want opaque red from code, pass `0xFFFF0000`. This makes `0` distinguishable from "opaque black" everywhere — previously the two collapsed onto the same arm in `@switch` comparisons and the same tint at render time.

**Drawn as written:** that alpha is what is drawn, in the builder and codegen alike: `generated(color(…))`, every `graphics()` fill and line, and `text`/`richText` (its `color.w`). `setParameter("c", 0x00FF0000)` makes them see-through, `0xFFFF0000` opaque again. Game code's own helpers (`HeapsUtils.solidTile`, `TileHelper.generatedRectColor`) still read a bare `0xRRGGBB` as opaque.

**Guideline:** prefer `#RRGGBB` / `#RRGGBBAA` in `.manim` sources (CSS convention reads naturally). Reserve `0x...` for cases where you're already thinking in Heaps AARRGGBB, or for runtime `Int` constants. Migrating from pre-strict-D code? Any `0xRRGGBB` literal meant "opaque RRGGBB" — replace with `#RRGGBB` or `0xFFRRGGBB`.

---

## Conditionals

Conditions are defined by `@(...)` and can be specified once per element.

* `@()` or `@if(...)` or `@all(...)` - match when ALL listed conditions match (AND)
* `@any(...)` - match when ANY listed condition matches (OR)
* `@(param != value)` - match when param is NOT value

**Comparison operators:**
* `@(key >= 30)` - greater than or equal
* `@(key <= 30)` - less than or equal
* `@(key > 30)` - strictly greater than
* `@(key < 30)` - strictly less than
* `@(key => 10..30)` - range match (10 <= key <= 30)

**Multi enum match:**
* `@(key => [value1, value2])`

**Wildcard match:**
* `@(key => *)` - matches any value of the parameter

The wildcard `*` is useful when a condition must constrain some parameters but accept any value for others. This commonly appears in disabled/fallback states:

```
#button programmable(status:[hover, pressed, normal], disabled:[true, false]) {
    @(status=>hover) ninepatch("ui", "button-hover", 200, 30)
    @(status=>*, disabled=>true) ninepatch("ui", "button-disabled", 200, 30)
}
```

In the example above, the disabled style applies regardless of the `status` value, as long as `disabled` is `true`.

**Repeatable loop variables in conditionals:**

Conditionals can reference repeatable loop variables using `$varName`:

```
repeatable($i, step(5, dx: 40)) {
    bitmap(generated(color(30, 30, #333333))): 0, 0
    @($i => 0) text(m5x7, "FIRST", #ff0000, center, 30): 0, 10
    @($i >= 3) text(m5x7, "LATE", #0000ff, center, 30): 0, 10
}
```

All conditional operators work with loop variables: `=>`, `!=`, `>=`, `<=`, `>`, `<`, ranges (`start..end`), and multi-value (`[v1, v2]`).

A condition can also be a comparison of loop variables and numbers, worked out as each iteration is built: every other piece, every third, past a point.

```
repeatable($b, range(0, $bays)) {
    @($b % 2 == 0) bitmap(sheet("walls", "window")): $b * 32, 0
    @else bitmap(sheet("walls", "window_broken")): $b * 32, 0
    @($b * 2 + 1 > 9) bitmap(sheet("walls", "vine")): $b * 32, 0
}
```

It takes `+ - * / % div` and parentheses, and `==`, `!=`, `<`, `>`, `<=` or `>=` between its two sides. A parameter in it is a parse error: the condition is fixed when the iteration is built, and a parameter can change after (a repeat counted by a parameter is built again when that parameter changes, so `$bays` counting it is fine). Test a parameter in the same condition on its own: `@($b % 2 == 0, style => worn)`.

### Conditional Chains: @else and @default

Elements can use `@else` and `@default` to form conditional chains, similar to if/else-if/else:

* `@else` - matches when the preceding sibling's `@()` condition did not match
* `@else(conditions)` - matches when the preceding sibling didn't match AND the given conditions match
* `@default` - matches when no conditional sibling above it matched (catch-all): every `@()`, `@else` and `@else()` back to the last sibling without a conditional or the last `@default`, separate `@()`s included

```
@(status=>hover) text(dd, "Hovered", white)
@else(status=>pressed) text(dd, "Pressed", yellow)
@default text(dd, "Normal", gray)
```

`@else` and `@default` must follow a sibling that has a `@()` conditional. They cannot be used on root elements.

`@default` is the catch-all of the whole run of conditional siblings above it, not only of the `@()` that starts its own chain: in

```
@(fresh=>false) text(dd, $name, white)
@(fresh=>true) text(dd, "NEW", yellow)
@else(met=>true) text(dd, $count, gold)
@default text(dd, $count, white)
```

the last line is never drawn while `fresh` is false, since the first `@()` matched. To close one chain, end it with a bare `@else` instead of `@default`, or put an element without a conditional between the two runs.

### Conditional Blocks

Any conditional can use a `{ ... }` body to group multiple elements:

```manim
@(status=>active) {
    bitmap(generated(color(60, 40, #060)));
    text(m3x6, "ACTIVE", #8f8, center, 60):0,12;
}
@else {
    bitmap(generated(color(60, 40, #333)));
}
```

Block-in-block nesting is supported:

```manim
@(tier=>free) {
    bitmap(generated(color(70, 40, #333)));
}
@else {
    @(enabled=>yes) {
        bitmap(generated(color(70, 40, #060)));
    }
    @else {
        bitmap(generated(color(70, 40, #600)));
    }
}
```

### @switch Block

For cases with many values of the same parameter, `@switch` avoids repeating the parameter name:

```manim
@switch(status) {
    idle: bitmap(generated(color(60, 30, #666)));
    hover: bitmap(generated(color(60, 30, #060)));
    pressed | disabled: bitmap(generated(color(60, 30, #600)));
    default: bitmap(generated(color(60, 30, #333)));
}
```

**Arm syntax:**
- `value:` — single-element arm. `value` can be an enum name, integer, `"quoted string"`, `#RRGGBB` color, `0xAARRGGBB` hex, or `true`/`false`. Routed through the same type-aware converter as `@(param => value)`.
- `value1 | value2:` — multi-value arm (enum/int only — pipe form produces string-based matching)
- `<= N:`, `>= N:`, `< N:`, `> N:` — comparison arms (numeric parameters only)
- `N..M:` — range arm, inclusive (numeric parameters only)
- `default:` — fallback arm
- `value { ... }` or `default { ... }` — block arm with multiple elements

**Parameter type support:** `@switch` works on discrete parameter types — `enum`, `int`, `uint`, `range`, `string`, `color`, and `bool`. `float`, `tile`, and `flags` parameters are rejected at parse time. For flag tests, use `@(param => bit[N])` instead. Range/comparison arms are rejected on non-numeric parameters.

Block arms can contain nested `@()` conditionals and any other elements:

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

**Restrictions:** `@switch` cannot be combined with other `@` modifiers (e.g., `@alpha`, `@scale`). Cannot be used at root level.

Internally, `@switch` desugars to `@()`/`@else()`/`@default` nodes, so it works identically with both builder and macro codegen.

### Inline Properties

In addition to `alpha()`, `scale()`, and `rotate()` prefixes (documented above), these inline properties can be used on elements:

* `@layer(index)` — set z-layer index (integer), for children of `layers` or `programmable`
* `@alpha(value)` — set opacity (float or `$reference`)
* `@scale(value)` — set scale multiplier (float or `$reference`); `@scale(sx, sy)` one per axis (the block form `scale: sx, sy`)
* `@flipX` / `@flipY` — mirror it (the block form `flipX: yes` / `flipY: yes`). A `bitmap` is mirrored where it is drawn, its picture keeping its box (a picture drawn in its frame within the frame), so a mirrored house or vehicle stays where it was placed; anything else is mirrored about its origin, as a negative scale on that axis
* `@rotate(angle)` — set rotation angle (supports `deg`, `rad`, `turn` suffixes, direction constants, or `$reference`)
* `@tint(color)` — set color tint (hex color or `$reference`)

Multiple inline properties can be combined:
```
@layer(2) @alpha(0.8) @rotate(45deg) @tint(#FF0000) bitmap("sprite.png"): 10, 20
@flipX bitmap(sheet("units", "tank")): 120, 20
```

---

## Expressions

**Operators (highest binding first, all left-associative):**
* `*`, `/`, `%`, `div` — multiplication, division, modulo, integer division
* `+`, `-` — addition (or string concatenation in string contexts) / subtraction
* `==`, `!=`, `<`, `>`, `<=`, `>=` — equality and ordering comparison

Comparisons sit below additive operators, so `$a + $b < $c` parses as `($a + $b) < $c`. Use parentheses to override.

**Ternary Operator:**
```
?(condition) trueValue : falseValue
```

**Examples:**
```
alpha: ?($enabled) 1.0 : 0.5
color: ?($owner == "Player") #00ff00 : #ff0000
width: ?($count > 5) $count * 20 : $count * 30
```

**Interpolated strings:**

Single-quoted strings support `${...}` interpolation to embed expressions inline:

```
'Hello ${$name}'                          // simple variable
'prefix ${$name} suffix'                  // text before and after
'${$x * 2} pixels'                        // expression with arithmetic
'${$first} and ${$second}'                // multiple interpolations
'Score: ${$points}/${$max}'               // adjacent to text
```

Interpolation expressions are wrapped in parentheses for correct precedence, so `'val: ${$x * 2}'` becomes `"val: " + ($x * 2)`.

Single-quoted strings without `${` are treated as plain strings. A literal `$` without `{` is kept as-is.

Interpolation can be mixed with the `+` concatenation operator:
```
'Hello ${$name}' + " (id: " + $id + ")"
```

**Error detection:**
- Unclosed `${` (missing `}`) produces: `Unclosed string interpolation, expected }`
- Empty `${}` or `${ }` produces: `Empty expression in string interpolation`
- Missing closing quote produces: `Unterminated string, missing closing single quote`

---

## Variable Validation

Inside `programmable` blocks, all `$variable` references are validated at parse time. Referencing an undefined variable produces an error listing available variables:

```
unknown variable $foo. Available: width, height, index
```

**Variables in scope:**
- **Parameters** defined in `programmable(...)` declaration
- **Loop variables** (`$i`, `$x`, `$y`) inside `repeatable` / `repeatable2d` bodies
- **Iterator output variables** (`$bitmap`, `$tilename`, `$value`) inside iterator bodies
- **`@final` constants** after their declaration point

Loop and iterator variables are only valid inside their enclosing `{ }` block. `@final` variables are valid from their declaration to the end of their scope.

Outside `programmable` blocks (e.g., root-level elements), no validation is performed.

---

## Constants (`@final`)

Declare immutable named constants to avoid repeating complex expressions:

```
@final cx = $x + $w / 2
@final cy = $y + $h / 2
bitmap(...): $cx, $cy
text(...): $cx, $cy + 12
```

All parameter types are supported: numeric, string, color, bool, arrays.

```
@final label = "Player " + $name
@final bg = #FF0000
@final coords = [$x, $y, 15]
@final displaySize = ?($big) 100 : 50
```

Constants can reference other constants:
```
@final baseX = 400
@final offsetX = $baseX + 100
```

A constant that uses parameters is live: in an incrementally built programmable or a codegen instance, `setParameter("x", 10)` updates everything that uses `$cx` above, as if `$x + $w / 2` were written there. It forwards through `dynamicRef` arguments like the parameters it uses, and an interactive id built from it is refused on `setParameter` (`untracked_param`), as one built from `$x` is.

**Scoping:** Every `{ }` block creates a scope. Constants declared inside are cleaned up when leaving:
```
#test programmable(x:uint=5) {
    @final doubled = $x * 2

    flow() {
        @final inner = $doubled + 1   // $doubled visible from outer scope
        bitmap(...): $inner, 0
    }
    // $inner NOT available here

    bitmap(...): $doubled, 0           // $doubled still in scope
}
```

Inside repeatable, constants are re-evaluated per iteration:
```
repeatable($i, step(5, dx: 20)) {
    @final angle = $i * 72
    @final radius = $i * 10 + 20
    bitmap(...): $radius, $angle
}
```

**Errors:**
- Duplicate name in same scope: `@final x = 1` then `@final x = 2`
- Shadowing a programmable parameter: `@final width = ...` when `width` is a parameter

---

## Imports

```
import "screens/helpers.manim" as "helpers"
```

External name can be used to reference programmables from external multianim.

---

## Exports and Doc Comments

A file can say which of its root blocks it gives others, and what each block, parameter and enum choice is for. Both are kept by the parse for tools (a pack reader, the studio, the LSP) and change nothing in a build or an import.

```manim
/// A knight that walks and stands.
#knight export programmable(
    /// What the knight is doing
    state:[
        idle,  /// stands still
        walk   /// 4 frames at 8 fps
    ] = idle,
    hp:uint = 3 /// hit points
) {
    ...
}
```

- `export` goes between a root block's `#name` and its kind, for any kind of root block but `curves`, `paths` and `layouts`, which take no `#name` (one block of each per file). `MultiAnimResultTools.exportedNames(result)` lists the exported names in the order written; every block is still built and imported alike.
- `///` (exactly three slashes) lines directly above a root block, a parameter or an enum choice are its doc; a parameter or a choice may also have one trailing it on its line. Lines join with newlines. `MultiAnimResultTools.docOf(result, block, ?param, ?choice)` reads them. A sound of a `sounds` block and a track of a `music` block keep theirs too (the lines right above it, or one after its `}` on that line): `MultiAnimResultTools.soundDocOf(result, block, name)` (a sound's variants: the first that has one). A `///` that documents none of these is a plain comment.

See `docs/manim-reference.md`, Exports and Doc Comments, for every rule.

---

## Layouts

Layouts are root-level elements for positioning elements on screen.

```
layouts {
  #endpoint point: 600,10

  #endpoints list {
    point: 250,20
    point: 450,20
  }

  #seq sequence($i: 1..4) point: $i * 10, 10
}
```

**Layout nodes:**
* `grid: x,y {...}` - sets grid mode
* `offset: x,y {...}` - sets offset for all layouts
* `hexgrid: pointy(30,20) {...}` - sets hex coordinate system (`pointy` or `flat`)

---

## Palettes

Collections of colors accessed by index.

**Normal palette:**
```
#main palette {
  white 0xf12 0x332 0xfff
}
```

**2D palette:**
```
#main palette(2d: 4) {
  white 0xf12 0x332 0xfff
  red 0xf13 0x333 0xffa
}
```
The colors must fill whole rows of `width` (a partial last row is a build error). `palette(main, x, y)` reads column `x` of row `y`; `replacePalette(main, sourceRow, replacementRow)` recolours each colour of `sourceRow` to the colour in the same column of `replacementRow` (one way, not a swap).

**A palette of another file** is named `external(alias), name` wherever a palette is named, `alias`
the name the file imports it as (`import "pack.manim" as "pack"`): a colour of it,
`palette(external(pack), teams, 3)`; a recolour by it, `replacePalette(external(pack), teams, 0, 2)`;
a shader's palette, `paletteLock(palette: external(pack), tones)`. So a pack's palettes are written
once and every file that recolours with them imports them. An alias the file does not import is an
error when it is parsed.

**File palette:**
```
#file palette(file:"main-palette.png")
```

---

## Cursors

Bitmap cursors from the file's art, registered by name when the file loads:

```
#cursors cursor {
  pointer: sheet("ui", "hand"), hot: 3, 1
  sword:   sheet("ui", "sword"), hot: 1, 1
  dot:     file("dot.png")
}
```

One entry a line (or `;`-separated): a name, a tile source (`sheet(…)`, `file(…)`, `generated(…)`,
`center(…)`; no `$param`s, the block has none), and `hot: x, y`, the pixel of the tile that clicks
(inside the tile; `0, 0` when left out). A root node with a `#name`; a name given twice is an
error.

`ScreenManager.buildFromResource` registers every cursor of every `cursor { }` block of the file
and of the files it imports with `CursorManager` (`builder.registerCursors()`, again on each
reload; its `sounds`, `music` and `mix` blocks are taken the same way). A cursor name is one cursor
for the whole game: the file that registered it replaces its own on a reload (and the cursors it
has no more are unregistered, an OS cursor's name the OS cursor again), another file (an import,
the importer, any file loaded) or code registering a taken name is an error naming both
(`name_taken`); an OS cursor's name may be taken once. So a registered name
then works wherever an OS cursor name does: an interactive's `cursor => "sword"`, `cursor.hover`,
`cursor.disabled`, `CursorManager.getCursor("sword")`, `setOverrideCursor`. `builder.buildCursors(
"cursors")` gives the block's cursors by name without registering them.

From code, `CursorManager.registerTileCursor(name, tile, hotX, hotY)` does the same for any tile
(an atlas cell, a generated tile): the tile is drawn to a texture of its size and read back once;
on HashLink the cursor is an SDL/DirectX one, in the browser a CSS `url(data:…)` cursor made from
the same pixels (`hxd.System.setCursor` does that for `Custom`). `CursorManager.getTileCursor(name)`
says which tile a name came from, `getRegisteredCursorNames()` lists every name; the DevBridge's
`list_cursors` lists them with their size and hot point.

---

## Sounds

A bank of sounds, played by name from code, never by file:

```
#fx sounds {
  bus: sfx
  param surface: [stone, grass]

  coin { file: "sound/coin.wav", bus: ui }
  hit  { files: ["sound/hit_1.wav", "sound/hit_2.wav", "sound/hit_3.wav"], pick: shuffle,
         volume: -5db..-1db, pitch: -5%..5%, voices: 4, steal: oldest, cooldown: 30ms }
  step @(surface => stone) { files: ["sound/step_stone_1.wav", "sound/step_stone_2.wav"], pick: turn }
  step @(surface => grass) { file: "sound/step_grass.wav" }
  step { file: "sound/step_any.wav" }
  explosion {
    voices: 2, steal: oldest, fade: out 300ms
    layer boom   { files: ["sound/boom_1.wav", "sound/boom_2.wav"] }
    layer debris { file: "sound/debris.wav", delay: 40..120ms, chance: 70% }
  }
}
```

A root node with a `#name`; its sounds are `name.sound` (`fx.coin`). The block's `bus:` is what
every sound plays on unless it names its own; `param name: [labels]` declares a labelled parameter
its variants are chosen by. A sound is `name { … }`, or `name @(param => label) { … }` for a variant
(`[a, b]` and `!label` as any `@()` does); several variants of one name are tried in file order and
the first whose `@()` matches plays, else the one without a `@()`, else nothing. A name written
twice without a `@()` is an error. A bank's parameters are its own: two banks that both declare
`param surface` with different labels keep theirs. `audio.set("surface", "grass")` sets every bank
that has the label (the others keep their value; a label no bank has is an error), and
`audio.set("fx.surface", "grass")` one bank's; `audio.get("fx.surface")` reads one, `get("surface")`
the value the banks share (null while they differ), `parameters()` all of them by full name.

A sound's keys: `file: "…"` or `files: [...]` with `pick: random` (the default), `shuffle` (every
file once before any again) or `turn` (in order); `volume: -3db` or a range `-5db..-1db` rolled
per play (0 dB is the file as it is); `pitch: -5%..5%` (a shift) or `1.2` (a rate), rolled;
`bus: name`; `voices: n`, how many plays of it at once (none by default), with `steal: oldest`
(the default), `quietest` or `none` (the new play is dropped) for what gives way; `cooldown: 30ms`,
the least time between two plays, a play inside it dropped; `priority: low | normal | high`, which
plays go silent first when the engine runs out of sources (16); `fade: in 20ms out 300ms`, either
or both. Instead of its own files a sound may have `layer name { … }` blocks, each with files,
`pick`, `volume` and `pitch` of its own, played together, and `delay: 40..120ms` before it starts
and `chance: 70%` that it plays at all. Times are `ms` or `s` (a bare number is ms); a range is
`low..high`.

**A held sound** plays while something lasts: an engine, a thruster, a force field, a hum. It is
written as its three parts, each a layer:

```
  engine {
    voices: 4, fade: out 200ms
    layer start { file: "sound/engine_start.wav" }                        // the attack, once
    layer hum   { file: "sound/engine_hum.wav", loop: yes, delay: 300ms } // the sustain, until stopped
    layer stop  { file: "sound/engine_off.wav", on: stop }                // the release, as it is stopped
  }
  hum { file: "sound/hum.wav", loop: yes }                                // the simplest: one looping file
```

`loop: yes` on a layer, or on a sound's own files, plays it round and round until the sound is
stopped (a take made to loop; of several `files:` one is picked and looped). `on: stop` on a layer
plays it as the sound is stopped instead of as it starts, over the others' fade out; it never loops,
and a sound needs at least one layer that starts. `voices:` is then how many sources hum at once
(three ships, three engines), `steal: oldest` the one that gives way, with its stop layer. The game
keeps the `SoundInstance` that `play` returns and calls `stop(?fade)` on it (or `audio.stop(name)`
for every play of the name): the voice is free at once, the stop layers play on
(`isReleasing()`); `stopAll` leaves them to end, being the sound's ending. Meanwhile
`setPitch(rate)` and `setVolume(gain, ?fade)` drive every voice, those still to start too, as a
factor over the rolled values: an engine by its revs, a thruster by its throttle. `setPan(pan, ?fade)`
places it, -1 wholly left to 1 wholly right (an enemy's engine heard from its side): a sound whose
entry says `pan:` (its default, `pan: 0` for none) is pannable, played mono so HashLink's OpenAL can
place it as a page's WebAudio does; any other is panned in a page, and on HashLink only when its
files are mono. A bank taken
again (a hot reload) cuts its plays, stop layers and all, so a hum never outlives the block that
made it. Without code: an `.anim`'s `sounds { hold thrust: "fx.engine" }` holds a sound while an
animation plays in the scene, and a screen's `settings { ambience => "amb.hum" }` holds one while the screen is
up (below).

`ScreenManager.buildFromResource` takes every `sounds` block of a file as a bank of
`screenManager.audio` (`audio.addBanks(builder)`, again on each reload, a bank of the same name
replaced), and every file is loaded then. A block name is one bank for the whole game: a file
taking its own block again (a reload) replaces it, keeping the parameter values the game set;
another file's block of a taken name (an import's, the importer's, any file's) is an error naming
both files, and so is `audio.addBank` from code over a taken name (`removeBank` frees it). `music`
blocks follow the same rule (`removeMusic` frees a name, stopping its track if one plays). A file
taken again drops the blocks it has no more, so their names are free for another file. From code: `audio.play("fx.hit")` (null when the
cooldown or `steal: none` dropped it, or no variant matched), `audio.stop("fx.swell")` (over its
`fade: out`), `audio.stopAll()`, `audio.set("surface", "grass")`, `audio.soundNames()`. A name no
bank has is an error. `builder.buildSounds("fx")` is the block as parsed, `soundBlockNames()` the
blocks of a file.

The service plays through a backend: `HeapsBackend` (the default, `hxd.snd`; a bus is a channel
group) or `LogBackend` (`audio.backend = new LogBackend()`: nothing is heard and every play and
stop is a line of `entries`, with its time, sound, layer, file, bus, volume and pitch), which is
what a test or a headless run reads. `audio.randomFunc` is every roll, for a test that wants the
same picks every time. See `TECHNICAL-DOCS.md` "Audio".

**Typed names.** `@:build(bh.audio.AudioNames.build("res/audio.manim")) class Sfx {}` reads the
file at compile time and gives a constant per name, so a sound misspelt in code does not compile:
`Sfx.FX_HIT` is `"fx.hit"`, `Sfx.MUSIC_TITLE` a track's full name, `Sfx.BUS_SFX`, `Sfx.VCA_MUSIC`,
`Sfx.SNAPSHOT_DIALOG` and `Sfx.PARAM_SURFACE` the bare names (upper case, anything not a letter or
a digit an underscore). A `@:manim` programmable in a file with these blocks builds as it would
without them. Hot reload takes a file's blocks again as it reloads (a bank of the same name
replaced; a `sounds` or `music` block the file dropped is removed). The mix keeps what the game set: the
levels of the VCAs it still has and the snapshots on that it still has, and the screens' audio is
applied again, so a `dialog` snapshot the reload adds goes on under an open dialog.

### The mix

Buses, VCAs and snapshots, one block per game:

```
#main mix {
  bus music
  bus sfx { voices: 24 }
  bus ui
  vca Music:   music
  vca Effects: sfx, ui
  snapshot paused { sfx: pause, ui: pause, music: -6db lowpass 0.3, fade: 200ms }
  snapshot dialog { music: -6db, fade: 100ms }
  snapshot slow   { sfx: pitch clock }
}
```

A root node with a `#name`. `bus name`, with `{ voices: n }` for how many of its plays are heard at
once (the rest silent until one ends; none by default; on HashLink pannable plays, those of a sound
with `pan:`, are counted apart from the others, so `voices: 4` hears up to 4 of each), is what a
sound's `bus:` names; a sound that names none plays on a bus of its own. `vca Name: bus, bus` is one
volume over several buses, what a settings slider moves: `audio.setVca("Music", 0.6)` (0 to 1),
`getVca`. `snapshot name { … }` is a state of the mix, `audio.snapshot("dialog", true)` on and `false` off: for each bus it names,
`pause` (its plays freeze, and resume), a level in dB (`-6db`), `lowpass 0.3` (a low-pass filter
keeping that share of the highs, 0 to 1), `pitch clock` (pitched by the clock's scale), any of them
together; `fade:` is how long its levels take, on and off. The snapshots on are summed: dB added,
the lowest low-pass, paused if any says so. The engine puts `paused` on when the clock pauses
(`screenManager.clock.paused`, which the DevBridge's pause sets) and off when it resumes; a mix
without a `paused` snapshot pauses every bus then. The clock's `scale` pitches the `pitch clock`
buses as it changes (never below `Audio.MIN_PITCH`). `audio.busState("sfx")` is a bus as all of it
makes it now. The same block taken again (a hot reload) keeps the VCAs' levels and the snapshots on
that it still has; another block replaces the mix whole.

### Music

```
#music music {
  bus: music
  track title { file: "music/title.mp3", loop: yes }
  track play  { file: "music/play.mp3" }
  track twist { file: "music/twist.mp3", loopFrom: 18.04s }   // its repeats skip the intro
}
```

A root node with a `#name`; its tracks are `name.track`. `bus:` is the bus they play on (`music`
unless given); a track is `file:`, `loop:` (`yes` unless given) and `loopFrom:`. `loopFrom: 18.04s`
(or `500ms`; a bare number is milliseconds) is where every repeat starts: the first play is the
whole file, its intro too, and from its end the file plays on, with no gap, from that point, round
and round (`HeapsBackend` queues the rest of the file, `bh.audio.LoopFromData`, on the play's
channel, which Heaps joins to it and loops). Only on a track that loops. One track plays at a time:
`audio.playMusic("music.title")` fades the one playing out and the new one in over
`Audio.MUSIC_CROSSFADE` (half a second; `playMusic(name, 1.5)` for another), the track already
playing plays on; `audio.stopMusic(?fade)`; `audio.toggleMusic(name)` plays it or, when it is the
one heard, stops the music; `audio.isMusicPlaying(?name)`, `audio.musicPlaying`, `trackNames()`. A track over five
seconds is streamed by Heaps. An MP3 whose first frame is an Info frame with LAME's tag (LAME, FFmpeg
and the studio write one) is played from its first sample to its last on every target, so a loop
joins with no gap: in the browser by its decoder, on HashLink by `bh.audio.GaplessMp3Data`.

### Widgets, sprites and screens: sound with no code

- **A widget's events** play the `ui` bank: `ui.hover` as the pointer comes over a button,
  `ui.click` on a button's click, `ui.toggle` on a checkbox, `ui.change` on a slider's, dropdown's,
  list's, radio's or tabs' change (a scrollbar's too), `ui.open` and `ui.close` as a dropdown's panel
  opens and closes. A `#ui sounds { }` block that defines them is all it takes; one it leaves out is
  silent. A widget says otherwise in its own `settings { sound.click => "ui.confirm" }` or
  `sound.hover => none`; an interactive in its metadata, `interactive(40, 20, "buy", sound.click =>
  "ui.change")`. (`UIScreenBase.playWidgetSound`, called for every event a screen dispatches;
  `audio.playUi(key, ?own)` from code.)
- **An interactive's click** plays `ui.click` too, with no word of its own: every `interactive()`
  the screen registered with `addInteractives` (a screen's own, a panel's, a card hand's cards).
  Its hover is silent (an interactive sends `UIEntering`, not `UIHover`). One that should make no
  sound says `sound.click => none` in its metadata.
- **A jukebox's keys**: `music.click => "music.title"` in a widget's `settings { }` or an
  interactive's metadata (`interactive(40, 20, "title", music.click => "music.title")`). A click
  plays that track as `playMusic` does, crossfading from the one playing; a click while that track is
  heard stops the music. Such a key's click plays no `ui.click`, only a `sound.click` it names itself;
  the screen still hears the click. A music room, a sound test or a showcase of a music pack is the
  keys and no code. A key with a status (`autoStatus => "status"`, or `bind => "status"` for a
  helper of the game's) shows `pressed` while its track is heard, whoever started it, and is let go
  as the music stops, the track ends or another track takes over (as its crossfade starts): the
  pointer leaving it, or the click that started it, leaves it pressed.
- **A sprite's events** play what its `.anim` file's `sounds { fire: "fx.shot" }` block maps them to,
  as the state machine fires them, through the loader's audio (`docs/anim.md` "sounds").
- **A sprite's animation holds a sound**: `sounds { hold thrust: "fx.engine" }` in the `.anim` file
  starts the sound as the `thrust` animation starts and stops it (its stop layers playing) as
  another animation starts or the sprite leaves the scene; the same animation again keeps it, and
  a sprite put back in the scene on that animation holds it again. `animSM.heldSound` is the play,
  to drive its pitch and volume; the animation named must be one of the file's.
- **A screen's music** is `settings { music => "music.title" }` on the first programmable added to it
  that says it (or `screen.screenMusic = "music.title"` from code before it shows; `"none"` stops the
  music, no word keeps what plays). The screen manager crossfades to it as the screen comes up: a
  dialog that says nothing keeps its caller's, a master-and-single plays the single's, else the
  master's. Under a dialog the `dialog` snapshot is on, when the mix has one.
- **A screen's ambience** is `settings { ambience => "amb.hum" }` likewise (`screen.screenAmbience`):
  a looping sound of a bank, held beside the music while the screen is up. The screen manager starts
  it as the screen comes up and stops it as a screen naming another or `"none"` comes up; a screen
  naming the same one keeps it, one that says nothing keeps what plays, a dialog keeps its caller's.
  One ambience at a time (`audio.playAmbience`, `stopAmbience`, `ambiencePlaying`); a scene with
  several hums at once holds them from its sprites or its own code.
- **The DevBridge** sees and sets it: `audio_state`, `audio_log`, `audio_set`, and an `audio` event
  for every line of `audio.history` (`docs/devbridge.md`).

---

## Autotile

Root-level element for procedural terrain. An autotile names a tileset and an index scheme; `builder.buildAutotile(name, grid)` then picks the right tile for every cell (or grid corner) from its neighbours and returns an `h2d.TileGroup`.

### Basic Syntax

```
#name autotile {
    format: corner | blob47 | cross | hex64 | connect16
    tileSize: <int>
    <source>
    [mapping: [...]]
    [region: [x, y, w, h]]          // file: source only
    [allowPartialMapping: true]     // indices the art has no tile for draw the closest it has
    [sides: e, se, sw, w, nw, ne]   // hex64: the side each bit of the sheet's index stands for
    [facing: same | other]          // hex64: a bit set where that neighbour is the same terrain, or another
}
```

### Formats

| Format | Tiles | Placement | Use when |
|--------|-------|-----------|----------|
| `corner` | 16 | One tile per grid **corner** (dual grid, offset by half a tile). Index = which of the 4 cells around the corner are terrain: `NW 1 + NE 2 + SW 4 + SE 8`. Index 0 is never drawn. | Your tileset is a 3x3 patch + 4 inner corners + 2 diagonals (15 tiles, the 16th is the plain background) - the most common two-terrain layout. Covers **every** grid configuration, including isolated cells, 1-wide strips and diagonal touches. |
| `blob47` | 47 | One tile per filled cell, chosen from all 8 neighbours (a diagonal only counts when both adjacent sides are present). | Your tileset has the full 47-tile blob layout. With fewer tiles, see [Partial mapping](#partial-mapping-blob47). |
| `cross` | 13 | One tile per filled cell: 4 edges, center, 4 outer + 4 inner corners (`0=N 1=W 2=C 3=E 4=S`, `5-8` = NW/NE/SW/SE outer, `9-12` = NE/NW/SE/SW inner). | Legacy 13-tile sets. Cannot express isolated cells, 1-wide strips or two missing diagonals (they render as the center tile). |
| `hex64` | 64 | One tile per filled hex, from its 6 neighbours: bit d set where the neighbour in direction d is terrain, the directions from the top clockwise (pointy `NE 1, E 2, SE 4, SW 8, W 16, NW 32`; flat `N 1, NE 2, SE 4, S 8, SW 16, NW 32`). With `allowPartialMapping: true` an index with no tile takes the mapped one whose sides differ in the fewest places (more of them first), then the full hex (63), then the lone one (0). | A hex terrain on a hex grid (`grid: hex, …` in a tileset). Built alone (`buildAutotile`), it is laid on pointy hexes of its `tileSize`, odd rows pushed. A sheet numbered another way is read as it is with [`sides:`](#hex64-sheets-numbered-their-own-way). |
| `connect16` | 16 | One tile per filled cell, a line that joins it to each of its 4 neighbours of the same terrain: index `N 1 + E 2 + S 4 + W 8` (`Autotile.getConnect16Index`). 0 is the lone piece, 1, 2, 4 and 8 the ends (open to that side), 5 and 10 the straights, 3, 6, 12 and 9 the corners, 7, 11, 13 and 14 the junctions, 15 the crossing; a diagonal neighbour is no join. On the isometric grid N, E, S and W are the grid's: the diamond's top-right, bottom-right, bottom-left and top-left edges. No hex form (a hex map with one is an error, `tilemap_grid`). | Roads, rails, rivers, pipes, a wall run: a set of 16 named by the sides each piece joins. As a tileset's terrain (`terrain road { autotile: road }`) a road is painted cell by cell and every piece is picked; `tilemap(fill(…))` alike. Unlike a ground's autotile, which is drawn under the terrains above it too, a line's joins and is drawn on its own terrain's cells alone: a pond declared after the road is no road under the water, and the road does not run into it. |

Edge tiles are named after the side that **borders empty space**: the `N edge` tile is used for a cell with no terrain to its north. Inner corners are named after the missing diagonal.

The `corner` format draws `(w + 1) x (h + 1)` tiles for a `w x h` grid, so the TileGroup extends half a tile past the grid on every side; the terrain itself still lines up with the cells. Use an even `tileSize`.

### Source Types

Exactly one source is required. Every source is addressed by a **source index** `j`; `mapping:` maps autotile index -> source index (identity when absent).

| Source | Source index `j` |
|--------|-----------------|
| `file: "tileset.png"` | `j`-th tile (row-major) of `region: [x, y, w, h]`, or of the whole image without `region:`. The region must fit the image and be a whole number of tiles. |
| `sheet: "atlasName", prefix: "tile_"` | atlas tile named `tile_<j>` (works with inline `atlas2` blocks). |
| `sheet: "atlasName", name: "lava"` | frame `j` of the atlas tile `lava`, its frames in `index:` order from 0 (a run whose first index is 1 counts from it, as every atlas is read). How a packer writes a terrain's cells: one name, one `index` a cell. |
| `tiles: <tile source> <tile source> ...` | `j`-th listed tile source (`sheet(...)`, `file(...)`, `generated(...)`, ...). |
| `demo: edgeColor, fillColor` | Generated placeholder tiles, one per autotile index (all in one texture). Takes no `mapping:`. |

### RPG Maker autotiles

RPG Maker MV/MZ (48 px tiles) and VX Ace (32 px), and the indie packs that copy their layout (often
16 px), keep an autotile as a small block of **quarter pieces**, half a tile each, that the game
assembles cell by cell. `rpgmaker:` reads such a block from a `file:`, or from a `sheet:` picture by
`name:` (frame 0), and assembles it into the 47 blob tiles, so the autotile is an ordinary
`format: blob47` from then on (tile maps, transitions, variants). `block: x, y` is where the block's
top left is on the sheet, in tiles (default `0, 0`); `tileSize` must be even.

```manim
#meadow autotile { format: blob47  tileSize: 48  rpgmaker: floor  file: "World_A2.png"  block: 2, 3 }
#wallTop autotile { format: blob47  tileSize: 48  rpgmaker: wall  sheet: "world", name: "Inside_A4"  block: 0, 3 }
```

| `rpgmaker:` | Block | Each quarter of a cell takes |
|---|---|---|
| `floor` | 2x3 tiles (an A1 water or A2 ground block, an A4 wall top): the shape small top left (a preview, not drawn), the inner corners top right, outer corners, edges and fill in the 2x2 below | by its two sides and their diagonal: both and the diagonal the fill, both without it an inner corner, one an edge, neither an outer corner |
| `wall` | 2x2 tiles (an A3 roof, an A4 wall face) | by its two sides alone |
| `waterfall` | 2x1 tiles (an A1 waterfall) | by the side across (west or east) alone |

An A2 sheet is 8 blocks across and 4 down (`block: 0, 0` to `14, 9`); its plain fills (a texture with
no edges) are no autotiles: use them as a terrain's `cells:`. Animated water (A1) is its frames' blocks
side by side: one `rpgmaker: floor` autotile a frame, the frames of an animated terrain
(`terrain sea { autotile: sea0, sea1, sea2, sea1  duration: 250 }`); a waterfall's frames are stacked
one tile apart. RPG Maker XP's older 3x4 layout is not read.

**Licences.** The layout says nothing about the licence. RPG Maker's own bundled art (and edits of
it) may be used only in games made with RPG Maker; official DLC and packs sold "for RPG Maker" are
often limited the same way. Read each pack's terms before using its sheets in a game made with this
engine: packs that only use the layout under CC or a general licence are fine as their licence says.

### Mapping

`mapping:` maps autotile indices to source indices. Keys must be valid indices for the format (checked at parse time); duplicate keys are an error.

**Sequential:** position in the list = autotile index
```
mapping: [4, 7, 3, 6]  // autotile 0->4, 1->7, 2->3, 3->6
```

**Explicit:** `autotileIndex:sourceIndex` pairs (recommended when not every index is mapped)
```
mapping: [0:4, 1:7, 5:1, 13:5]
```

**Several tiles for one index:** `index: a | b | c` (or `a | b | c` in the sequential form). A position
draws one of them, chosen by its position so the same map always draws the same way and repeats do
not line up; a source given twice is drawn twice as often. The usual use is the full interior tile
and the long edges, which most tilesets ship in several versions:
```
mapping: [0:4, 1:7, 5:1, 13:5, 15: 9 | 10 | 11 | 11]
```
`generated(autotile(name, index))` takes the first; `builder.getAutotileTile(name, index, x, y)` the one a position draws.

**Turned tiles:** after a source index, `flipX`, `flipY` and one of `rot90`, `rot180`, `rot270`
(clockwise), in any order, for a pack that ships one edge and expects the rest mirrored:
```
mapping: [0: 4, 1: 4 flipX, 2: 4 rot90, 3: 4 flipX rot90, 15: 9 | 9 flipX | 9 flipY]
```
A tile map and `buildAutotile` draw the tile turned (a tile map's cells and corner posts drawn by an
autotile too); `getAutotileRotation(name, index, x, y)` says the turn. `generated(autotile(name,
index))` and `getAutotileTile` give the tile already turned, so one turned tile can be placed alone at
a pixel position: a flip or a half turn in the tile itself; a quarter turn a tile of the autotile's
page of turned sources, made the first time one is asked for: each source the mapping turns a quarter
drawn on it once, turned clockwise, every other quarter turn of it that copy flipped, so all of an
autotile's quarter-turned tiles are on one texture. In a `tileGroup` the tile is drawn from its source,
flipped and turned in the group's vertices: no page, one texture with the rest.

A quarter turn keeps a frame's place only when the frame is square: one of a frame that is not is an
error (`autotile_turn`). It is for the square grid: a `hex64` mapping cannot say one (a parse error),
and a tile map off the square grid refuses an autotile that turns a piece a quarter (`tilemap_grid`);
flips and `rot180` are drawn on every grid.

**Margin and spacing** of a `file:` source: `margin: 1` pixels from the region's edge (or the image's)
to its first tile, `spacing: 2` between tiles, as sheets exported with gutters have. The region must
then hold whole tiles that way: `n` tiles take `2 * margin + n * tileSize + (n - 1) * spacing`.
`autotileRegionSheet` draws its numbered grid on the tiles as they sit.

Every autotile index needs a tile, otherwise building fails with a `BuilderError` naming the index - with two exceptions: `corner` index 0 (never drawn) and a set with `allowPartialMapping: true` (any format). A mapping target outside the source (e.g. past the end of the region) is an error too.

Use `generated(autotileRegionSheet(...))` (below) to see the source indices of a `file:` region.

### Partial Mapping

Many tilesets only provide a subset of the 47 blob tiles. With `allowPartialMapping: true`, an unmapped blob47 index uses the closest mapped tile: same sides with the closest diagonal combination first (fewest mismatched diagonals), then fewer sides, then the full tile (46), then the isolated tile (0). The same applies to a `tiles:` list shorter than 47 without a mapping.

Fallback can only approximate: a 15-tile patch has no tiles for isolated cells or 1-wide strips, so those render as plain center tiles. Many packs ship the missing pieces elsewhere on the sheet (single blob, strip caps, 1-wide paths, T-junctions) - point `region:` at the whole area and map them; [test/examples/30-blob47Fallback/](../test/examples/30-blob47Fallback/) maps 35 of the 47 indices from the Forgotten Plains dirt tiles this way. If your tileset is only a 3x3 patch + inner corners + diagonals, use `format: corner` instead - it needs no fallback.

`allowPartialMapping: true` works for every other format too, each with its own idea of the closest piece. It never makes a piece the art lacks: a missing index draws one of the pieces it has.

- **`corner`**, most often a set without its two diagonal pieces (6: NE + SW, 9: NW + SE; Minifantasy's Ancient Forests ground is one): the mapped index whose corners differ in the fewest places, of those the one with more terrain, then the lower index. A missing diagonal so draws three cells of terrain, 6 as 7 (all but SE) and 9 as 11 (all but SW): two cells that touch only at a corner are drawn joined. Index 0 is drawn as nothing and is never a fallback.
- **`connect16`**, a road, rail, river or pipe set without its lone piece, its ends or a crossing (most line sets lack the lone piece): the mapped piece that keeps the most of the sides the cell joins (a side dropped is a break where a neighbour runs in), then the one that adds the fewest (a stub into nothing), then one that runs straight through over one that turns, then the lower index. A lone cell so draws the first end the set has (N 1, E 2, S 4, W 8), or a straight piece in a set with no ends; a missing end draws the straight piece through it; a missing crossing a T (7).
- **`hex64`**: the mapped index whose sides differ in the fewest places, of those the one with more of them, then the full hex (63), then the lone one (0).
- **`cross`**, most often a pack that draws a 3x3 top (corners, sides, middle) and no inner corners: the mapped index whose borders and notches differ in the fewest places, of those the one with fewer, then the middle, the top and bottom edges, the sides, the outer and inner corners in that order. A missing inner corner so draws the middle (the terrain runs on where an L turns inward), a missing edge the middle, a missing outer corner the top or bottom edge beside it (a raised level's lip runs along those). [test/examples/197-autotileCrossPartial/](../test/examples/197-autotileCrossPartial/) draws an L, a U and a ring of the Forgotten Plains stone top this way.

[test/examples/190-autotilePartial/](../test/examples/190-autotilePartial/) draws Kenney's channel set (15 pieces, no lone one) and the Forgotten Plains dirt without its diagonals.

### hex64 sheets numbered their own way

Hex packs lay their 64 pieces out by a mask too, but rarely in the engine's order. Most follow Godot
(`get_surrounding_cells`): tile `m` at `(m % 8, m / 8)`, bit 0 the east side, then clockwise. `sides:`
names the side each bit of the sheet's index stands for, bit 0 first, and the sheet is read as it is:

```manim
// a Godot sheet: pointy hexes e, se, sw, w, nw, ne; flat hexes se, s, sw, nw, n, ne
#grass autotile { format: hex64 tileSize: 16 file: "grass_hex_pointy_16px.png" sides: e, se, sw, w, nw, ne }
#grassFlat autotile { format: hex64 tileSize: 16 file: "grass_hex_flat_16px.png" sides: se, s, sw, nw, n, ne }
```

The names say which hexes the sheet is for: `e` and `w` are a pointy hex's sides, `n` and `s` a flat
one's (the other four are both's). A tile map on the other kind of hex is an error (`tilemap_grid`):
read so, every piece would be a side off. A `mapping:` with `sides:` is keyed by the sheet's index,
the number the pack's own notes give a piece (`mapping: [32: 5]` is the sheet's NE-alone piece).

`facing: other` sets a bit where the neighbour is **another** terrain: a shore drawn on land, picked
by the sides that face water (HEXFALL's coast and shore foam; its range outlines, by the sides that
face out of the range). `facing: same`, the default, is a ground's or a road's: the sides that join
the same terrain. A shore so numbered is a [transition](#tileset) onto the land, drawn on the land's
cells where they meet the water:

```manim
#coast autotile { format: hex64 tileSize: 32 file: "hexfall_coast.png" sides: e, se, sw, w, nw, ne facing: other }
#river autotile { format: hex64 tileSize: 32 file: "hexfall_river.png" sides: e, se, sw, w, nw, ne }
#islands tileset {
    grid: hex, 32, 32, pointy, odd
    atlas: "ground"
    terrain shallow { cells: "shallow" }
    terrain sand { cells: "sand" }
    terrain grass { cells: "grass" }
    terrain river { autotile: river  over: true  mouth: shallow }
    transition shallow, grass { autotile: coast  ignore: sand }
}
```

A river's sheet draws a lone side as a spring pool. Where a river ends at water it should run into it
instead: `mouth: shallow, deep` on the river's terrain gives a cell of it with at most one river
neighbour, beside a cell whose ground is one of those, one side more toward that water (the side most
nearly opposite the river it comes from; the first from the top, clockwise, on a tie), the rule
HEXFALL's own demo follows. A river's other end, away from water, keeps its spring.

[test/examples/195-autotileHexSides/](../test/examples/195-autotileHexSides/) reads a Godot pack's
pointy and flat sheets with no mapping.

### Examples

**Corner set from a tileset region** (the Forgotten Plains dirt patch, see [test/examples/153-autotileCorner/](../test/examples/153-autotileCorner/)):
```
#dirt autotile {
    format: corner
    tileSize: 8
    file: "Tileset/Minifantasy_ForgottenPlainsTiles.png"
    region: [56, 24, 24, 40]    // 3x5 tiles: 3x3 patch, then inner corners + diagonals
    mapping: [
        1:8, 2:6, 3:7, 4:2, 5:5, 6:11, 7:13, 8:0,
        9:14, 10:3, 11:12, 12:1, 13:10, 14:9, 15:4
    ]
}
```

**Corner set named by index in an inline atlas** (no mapping needed):
```
#fp atlas2("Tileset/Minifantasy_ForgottenPlainsTiles.png") {
    dirt1: 72, 40, 8, 8     // dirt in the NW corner only
    dirt2: 56, 40, 8, 8     // NE only
    // ... dirt3 .. dirt15
}
#dirt autotile { format: corner  tileSize: 8  sheet: "fp", prefix: "dirt" }
```

**Demo autotile for prototyping:**
```
#terrainDemo autotile {
    format: blob47
    tileSize: 16
    demo: #66AA44, #886644    // green edges, brown fill
}
```
See [test/examples/24-autotileCross/](../test/examples/24-autotileCross/), [25-autotileBlob47/](../test/examples/25-autotileBlob47/) and [28-autotileDemoSyntax/](../test/examples/28-autotileDemoSyntax/).

**Blob47 with partial mapping** (minimal sketch; [test/examples/30-blob47Fallback/](../test/examples/30-blob47Fallback/) has a full 35-tile mapping):
```
#dirtBlob autotile {
    format: blob47
    tileSize: 8
    file: "tileset.png"
    region: [56, 24, 24, 40]
    allowPartialMapping: true
    mapping: [
        0:4,    // isolated
        1:7,    // dirt to the N -> S edge tile
        5:1,    // dirt to the S -> N edge tile
        46:4    // all neighbours -> center
        // unmapped indices use the fallback
    ]
}
```

### Building terrain from code

```haxe
// grid[y][x], any non-zero value = terrain
var grid = [
    [0, 1, 1, 0],
    [1, 1, 1, 1],
    [0, 1, 1, 0]
];
var terrain:h2d.TileGroup = builder.buildAutotile("dirt", grid);
scene.addChild(terrain);

// Single resolved tile (after mapping / fallback):
var tile:h2d.Tile = builder.getAutotileTile("dirt", 15);
```

Tiles are resolved once per builder and cached, so rebuilding the TileGroup on every edit is cheap. Index math (`getNeighborMask8`, `getCornerIndex`, `getBlob47Index`, `getCrossIndex`, `getBlob47FallbackChain`) is available in `bh.base.Autotile`.

### Using Autotile Tiles

Reference a resolved autotile tile in `generated()` expressions by index (0-12 cross, 0-46 blob47, 0-15 corner):

```
bitmap(generated(autotile("terrainDemo", 0)))
bitmap(generated(autotile("dirt", $i)))
```

### Debugging with Region Sheet

Visualize a `file:` source's region with each tile's source index overlaid:

```
bitmap(generated(autotileRegionSheet("dirt", 4, "f3x5", white)))
```

---

## Tilesets and Tile Maps

A **tileset** says what maps are drawn with; a **tile map** is rows of characters, one a cell, drawn
from one. Nothing in either is particular to an art pack: which sheet, which names, which autotile,
which way a level's side is drawn and what a cell means to the game are all written in the file.

### Tileset

```manim
#dirt autotile { format: corner tileSize: 8 sheet: "fp", name: "dirt" }
#water autotile { format: corner tileSize: 8 sheet: "fp", name: "water" }
#water2 autotile { format: corner tileSize: 8 sheet: "fp", name: "water2" }
#edge1 autotile { format: corner tileSize: 8 sheet: "fp", name: "edge" }

#plains tileset {
    tileSize: 8
    atlas: "fp"                                   // the sheet its named cells are in
    edge: edge1                                   // the outline of every higher level
    terrain grass { cells: "grass" metadata { cost:int => 1 } }
    terrain dirt { autotile: dirt metadata { cost:int => 2 } }
    terrain water { autotile: water, water2 duration: 300 metadata { swim:bool => true } }
    rise 1 { side: "side1" left: "side1L" right: "side1R" span: 2 metadata { wall:bool => true } }
    cell stairs { metadata { wall:bool => false, climb:bool => true } }
    cell treetop { draw: over }
}
```

| In a tileset | |
|---|---|
| `tileSize: n` | Pixels a cell: square cells, the same as `grid: orthogonal, n, n` |
| `grid: orthogonal, w, h` | Cells `w` by `h` pixels |
| `grid: isometric, w, h` | Diamonds `w` wide and `h` high, cell (0, 0)'s top corner at the map's origin, columns running down to the right and rows down to the left |
| `grid: hex, w, h, pointy\|flat, odd\|even[, side]` | Hexes in a `w` by `h` box, corners up (`pointy`, rows pushed) or to the sides (`flat`, columns pushed); `odd` or `even` rows (columns) pushed half a cell over; `side`, the length of the two sides across the push (upright on a pointy hex, level on a flat one), half the box when unsaid. See [Isometric and hex grids](#isometric-and-hex-grids) |
| `tileOffset: x, y` | Pixels every frame is moved after it is put on its cell (a block whose side hangs below its top: the side's height; on the square grid a 16x32 wall frame laid from its cell's top, `0, -16`, puts its face on its cell and its cap on the cell behind). On the square grid a cell or object among the actors sorts at the bottom of its picture as drawn or of the cells it stands on, whichever is lower: a frame lifted by the offset still stands on its row |
| `lift: n` | Isometric and hex: pixels a level raises a cell; half a cell's height when unsaid |
| `atlas: "sheet"` | The sheet (an atlas2 file or inline block) its named cells come from |
| `edge: autotile` | The outline of a higher level, drawn along the rim of every level above 0 (not its inside, so the terrains on it show); needed when there are rises |
| `edge <terrain>: autotile` | The outline where that terrain is on top, in place of `edge`: for a tileset whose cliff rim is drawn with the ground it holds (a rim of stone round grass, another round dirt) |
| `terrain name { … }` | A terrain, drawn in the order written, bottom first; each is drawn under every terrain after it (its autotile covers their cells too, so what is drawn over it has something under it), an overlay (`over: true`, below) apart. A tileset of things to place only (trees, houses, furniture) has none: its maps are all `none` (`legend { " ": none }`), its cells in layers, laid over a map of another tileset's ground |
| `transition a, b { autotile: … }` | Where terrain `b` meets terrain `a` (or `none`, the map's edge included) and nothing else, this autotile is drawn over `b`'s own there: for a tileset whose edge between those two is its own tile set (grass to water, not grass to anything). `a` is below `b`; one autotile a frame when `b` is animated. It is drawn on `b`'s cells, by which of their neighbours are `b` (or above): an edge a sheet draws on the ground around a terrain (a sunken floor's rim on the dirt beside it) is the ground's transition from that terrain, the floor declared under the dirt. When `b` is drawn from `cells:` (a whole tile a cell, still) it takes one autotile, drawn over its own cells' frames where they meet `a`: a shore on whole-hex land tiles, an autotile with `facing: other` numbering it by the sides that face the water |
| `transition a, b { autotile: …  ignore: c, d }` | The terrains named count as `b` for this transition: a cell of `b` that touches `a` and one of them still meets `a`, and the edge faces `a` alone. For a third terrain below `b` that `b` also touches: shallows one cell wide between land and the deep sea (`transition land, shallows { autotile: coast  ignore: sea }`), a dirt yard round a sunken floor that also meets grass. Each a terrain below `b`, neither `a` nor `b`; or `none`: the map's edge and its cells of no terrain count as `b`, so a cell beside `a` and the edge keeps its edge toward `a` (`transition water, marsh { autotile: shore  ignore: grass, none }`) |
| `rise n { … }` | How a cell `n` levels above its neighbour is drawn (below) |
| `rise any { … }` | The same for every number of levels that has no rise of its own: a fence behind a plateau is the same however high it is |
| `rise n <terrain> { … }` | The same where the higher cell is of that terrain. A terrain with rises of its own toward a side uses only those there |
| `platform name { … }` | A kind of higher level that is not the ground raised: a tree top, a roof (below) |
| `cell name { … }` | What a named cell of a map's layers is, wherever it is placed: `draw:` (`under`, `over`, `top`, `sorted`: among them, sorted by its feet (`actors` is the older word, still taken), or `side`: in place of a rise's side, below) and `metadata` |
| `terrain name { offset: x, y }` | Pixels the terrain's tiles, and those of its transitions, are moved past the tileset's `tileOffset`, for art that does not sit in its cell: a 16x32 wall frame laid from its cell's top, `0, -16`, stands its face on its cell and its cap on the cell behind, while the floor stays where it is (a tileset-wide `tileOffset` would move the floor too); planks that overhang their cell. It reads the same cells and, drawn `sorted`, sorts by them; every grid |
| `cell name { offset: x, y }` | Pixels its picture is moved, past the tileset's `tileOffset`: a banner drawn a few pixels lower than the wall it hangs on, in the wall's tileset. Where it sorts among the actors stays on its cells |
| `cell name { fps: n }` | Its frames play in a loop, `n` a second, instead of being variants by position: a fountain's water, a torch. Every placed cell shows the same frame (one clock a cell, shared by every layer and chunk); drawn `sorted`, its frames take turns where the cell stands among the actors. Not with `draw: side`, whose frames are its pieces |
| `cell name { size: w, h anchor: x, y }` | An object of several cells (a tree, a house) whose frames are `w` by `h` cells: the layer's character marks its `anchor` cell (its bottom-left one unless given, counted from its top-left), it is drawn among the actors standing on its feet unless `draw:` says otherwise, and every cell it covers is it (`cellAt`, `metadataAt`; `objectAt` says where its anchor is). It must lie inside the map and cover no other cell of its layer |
| `cell name { countsAs: terrain }` | The cells it covers count as that ground terrain for the autotiles of the cells around them, and that terrain is not drawn under it (the cell's own terrain is): a slope piece seen from the side, a cell by two placed where the ground steps down a cell, its top cell over the sky. The ground beside it is drawn running into it, a top and not a corner. On every grid; a ground terrain, not an overlay. (An overlay's `joins:` is another thing: the overlays its autotile counts as its own; `joins:` on a cell is a parse error naming `countsAs:`.) |

| In a terrain | |
|---|---|
| `autotile: a` | An autotile definition of the tileset's file |
| `autotile: a, b, c` with `duration: ms` | An animated terrain: one autotile a frame |
| `cells: "name"` | Or the frames of an atlas name, as variants: each cell takes one by its position, the same every time |
| `draw: sorted` | Square grid: among the actors, not on the ground (`draw: ground`, the default); below |
| `over: true` | An overlay: drawn over its own cells alone, on their ground (below) |
| `joins: a, b` | On an overlay: the overlays its autotile counts as its own, so it draws no edge toward them |
| `mouth: a, b` | Hex grid, a hex64 line (a river): its end beside ground `a` or `b` opens one side into it ([below](#hex64-sheets-numbered-their-own-way)) |
| `metadata { … }` | What the game reads of a cell of this terrain |

**A terrain among the actors** (`draw: sorted`, square grid): tall walls drawn in a 3/4 view, whose
frame is a brick face on the wall's cell and a cap reaching up over the cell behind it, hide what
stands behind them. Each row of a chunk's tiles of the terrain (its autotile, its transitions', every
frame of an animated one) is one object among the actors, sorted by the bottom of the row's cells
less half a pixel: a figure whose feet are in the row above (or in the wall's own row) is drawn before
it, so the cap covers its lower body, and one on the row below, or its feet exactly on the row's
bottom line, after it. A layer cell drawn `sorted` on the row (a fountain's head on the wall) is drawn
after it. Every sorted terrain of a row is in one object, so they keep the tileset's order. A sorted
terrain comes after every ground terrain in the tileset (the ground is under all the actors), and
is for the square grid: off it the ground is already drawn back to front and a raised cell stands
among the actors (both parse errors). With no actors (a programmable's map) it looks as it would on
the ground.

```manim
#dungeon tileset {
    tileSize: 16
    atlas: "walls"
    terrain floor { cells: "floor" }
    // 16x32 wall frames: the face on the wall's cell, the cap above; the floor stays on its cells
    terrain wall { autotile: wallHigh offset: 0, -16 draw: sorted metadata { walk:bool => false } }
    cell fountainHead { draw: sorted }
}
```

**An overlay** (`over: true`): a piece laid over the ground of its own cells and nothing else: a
boardwalk over a swamp, a giant mushroom in a forest. A ground terrain is drawn under every terrain
after it, so the swamp's grass, mud and water would all be drawn under a walk listed after them; an
overlay is no cell's ground, so nothing is drawn under it but the ground the cell has. A map's legend
puts it on a cell after that ground, `"=": water + boardwalk`; written alone, `"b": boardwalk`, it is
on no ground (a map of overlays alone draws only them). Its autotile reads its own cells, and those
of the overlays it `joins`: a walk running north-south that meets one running east-west draws no end
toward it, and is still drawn on its own cells only. A cell may have several overlays, drawn in the
order the tileset lists them, whatever order the legend writes them in, so a piece is drawn the same
on every cell. Overlays are listed after every ground terrain and are drawn after them and their
transitions (before the levels' edges); off the square grid each is drawn right after its cell's
ground, and lifted with it on a raised cell. A cell's metadata has its overlays' over its ground's,
in that order; `overlaysAt(x, y)` names them, `terrainAt` stays the ground. An overlay has no
transition, `edge x:` or `rise n x` of its own (parse errors).

```manim
#swamp tileset {
    tileSize: 8
    atlas: "swamp"
    terrain grass { cells: "grass" }
    terrain water { autotile: water metadata { swim:bool => true } }
    terrain walkNS { autotile: walkNS over: true joins: walkEW metadata { swim:bool => false } }
    terrain walkEW { autotile: walkEW over: true joins: walkNS metadata { swim:bool => false } }
}
#marsh tilemap {
    tileset: swamp
    size: 6, 3
    legend { ".": grass, "~": water, "|": water + walkNS, "-": water + walkEW }
    terrain: [ "..|~~.", "~~|--~", "~~|~~." ]
}
```

**Height is levels, and on the square grid nothing is lifted** (on the isometric and hex grids a
higher cell is: see [Isometric and hex grids](#isometric-and-hex-grids)). A map's `levels:` give each cell a level: a digit, or
for more than ten levels a character of a legend, `levels { legend { "A": 10, "B": 11 } rows: [ … ] }`
(a digit is always itself). A higher level is outlined by the tileset's `edge` autotile, and beyond a higher cell,
toward the neighbour its rise faces, its `side` is drawn over `span` cells: the cliff face, the wall,
the front of a platform. What stands on a higher level stands on its cells, where they are drawn, so
sorting by feet stays right.

| In a rise | |
|---|---|
| `side: "name"` | The side's middle: `span` frames of the name, from the edge outward |
| `side: "a", "b", "c"` | Several middles, taken in turn along the run (after its first end): a wall drawn as columns that differ |
| `left:`, `right:`, `single:` | Optional: the side's run's first end (left, or top), its last end, and a side one cell wide |
| `left: "a", "b"`, `right: "y", "z"` | Square grid: an end of several pieces, in reading order (left to right, top to bottom): `a` on the run's first cell and `b` on its second, `y` on its last but one and `z` on its last; the middles come after them. A run too short for both ends gives a cell the nearer end's piece (the left one's when as near) |
| `outerLeft:`, `outerRight:` | Optional, square grid: a wedge on the `span` cells just past the run's first / last end, where the cell beside that end stands lower than the top (the face slanting round an outer corner). Not drawn on a cell another side covers, or one as high as the top; `sideAt` and the rise's metadata cover it as the side's own |
| `outerLeft: "a", "b"`, `outerRight: "c", "d"` | Square grid: a wedge several cells across, in reading order, each piece `span` frames: `b` and `c` beside the run, `a` and `d` a cell farther out along its line, as far as the ground there stands lower than the top (a slope whose top is a diagonal two rows tall, past a `toward: left` run's top end) |
| `innerLeft:`, `innerRight:` | Optional, square grid: the run's first / last end where it stops against ground as high as its top (an inner corner), in place of `left:`/`right:` |
| `singleInnerLeft:`, `singleInnerRight:`, `singleInner:` | Optional, square grid: a side one cell wide whose left / right / both ends stop so, in place of `single:` |
| `span: n` | How many cells the side covers |
| `toward: down` | Which neighbour the side faces: `down` (the default), `up`, `left`, `right`. One rise a number and direction. On the isometric grid `down` (both front faces in one piece), `se` or `sw` (one face); on the hex grid `down` (also `lower`: the whole lower outline), `se`, `sw`, and `s` on flat hexes; `span:` may be left out there |
| `metadata { … }` | What the game reads of the cells the side covers |

**A side's corners.** Where a run ends, one of three things is beside it: lower ground (an outer
corner: the hill's face could slant round it), ground as high as the top (an inner corner: the run
stops against the higher ground of another arm), or another run going on. `outerLeft:`/`outerRight:`
are wedges drawn on the cells past the first/last end at an outer corner, `span` frames like the side,
where the cell is lower than the top and no side covers it (a side, of this run or another, wins its
cell; so below a plus-shaped hill the lower arm's wedge gives way to the side arm's face for a cell and
shows its second frame under it). `innerLeft:`/`innerRight:` take the end piece's place at an inner
corner: where the face ends against something nearer than itself, the top of the cell in front of the
one past the end, as high as the run's top (looked at first: a face that ends beside a raised cell's
top has that top's outline, even where the cell past its end is lower), or a cell past the end higher
than the top (its face stands in front). A side one cell wide takes `singleInnerLeft:`,
`singleInnerRight:` or `singleInner:` where one end or both stop so (`single:` where they are not
given). Off the square grid a raised cell is lifted and shows its own faces, so these are refused there.
`test/examples/192-tilemapRiseCorners` draws each of them in place.

```manim
rise 1 { side: "face" left: "faceL" right: "faceR" span: 2
         outerLeft: "wedgeL" outerRight: "wedgeR" innerLeft: "cornerL" innerRight: "cornerR" }
```

A hill whose slanted side is wider than a cell names several pieces, in reading order: its ends on the
run's first and last cells, its wedges outward along the run's line. At an inner corner `innerLeft:`
takes the run's first cell alone and the cells after it are middles.

```manim
// the hill's left face; its top end slants over two rows above the run
rise 2 { side: "hillW" left: "hillW_top", "hillW_top2" toward: left span: 1
         outerLeft: "hillW_slope2", "hillW_slope1" }
```

**Stairs and ramps** between levels (square grid). A tileset's `ramp` names the pieces; a map puts
a ramp in its levels' legend and marks it on the first cell below a higher level's edge, toward the
side's direction, where the side would fall. There the side is not drawn: the ramp's `piece` is, over
the side's `span` cells, a frame a cell. Several ramp cells side by side are one flight: `left:` at its
first end, `right:` at its last, `piece` between, `single:` for a flight one cell wide (each optional;
`piece` where one is left out). The higher level's `edge` treats the ramp as up to the top's level,
so the outline is open over the flight and turns down at its sides. Art that has a top step (the
stairs' first row, on the higher ground) gives it as `top:`: it is drawn on each higher cell the
flight hangs from, in the edge's place there (an edge of the corner format, drawn between cells,
stays under it), with ends as the flight's own: `topLeft:`, `topRight:`, `topSingle:` (each optional,
`top` where one is left out; an end without `top:` is a parse error). A ramp cell's own level is its
legend's (0 when the legend gives none), the level of what walks off its foot. `sideAt` is the side
there as before; the cell's metadata is the ramp's (in place of the rise's), and `map.rampAt(cx, cy)`
gives `{name, low, high, toward, x, y}` (`x, y` the ramp cell) for every cell the flight covers, null
elsewhere. A ramp where no side falls (no higher cell beside it toward a rise's direction), or one the
tileset has not, is a `tilemap_ramp` error; `setLevel` on a ramp cell makes it plain ground.

A flight's steps stand lower than the level beside it, so the outlines around it change: where the
level goes on beside the flight its edge and its face show an outline down their side toward the
flight, and where the flight stands at the level's corner the flight's own end has one against the
lower ground. Art for these is drawn over what is there, each optional: `outerLeft:`/`outerRight:` on
the flight's first/last cells (a frame a cell of the span) where the higher cell beside that end is
lower, `topOuterLeft:`/`topOuterRight:` on its top cell there; `besideLeft:`/`besideRight:` on the
side's cells just left/right of the flight where the higher cell over them is as high as the flight's
top, `topBesideLeft:`/`topBesideRight:` on that higher cell, over its edge.

```manim
ramp stairs {
    piece: "stairs" left: "stairsL" right: "stairsR" single: "stairs1"
    outerLeft: "stairsOutL" outerRight: "stairsOutR" topOuterLeft: "topOutL" topOuterRight: "topOutR"
    besideLeft: "faceByL" besideRight: "faceByR" topBesideLeft: "rimByL" topBesideRight: "rimByR"
}
```

```manim
#stone tileset {
    …
    rise 1 { side: "face" left: "faceL" right: "faceR" span: 2 metadata { wall:bool => true } }
    ramp stairs {
        piece: "stairs" left: "stairsL" right: "stairsR" single: "stairs1"
        top: "stairsTop" topLeft: "stairsTopL" topRight: "stairsTopR" topSingle: "stairs1Top"
        metadata { climb:bool => true }
    }
}
#hill tilemap {
    tileset: stone
    …
    levels {
        legend { "/": ramp stairs }          // level 0; "/": 2 ramp stairs gives it level 2
        rows: [ "00000", "01110", "01110", "0/000" ]
    }
}
```

[test/examples/193-tilemapRamps/](../test/examples/193-tilemapRamps/) draws a raised level with a flight
one cell wide and one three cells wide, each with its top step.

**A corner cut on a slant** (square grid): a raised level whose rim runs diagonally at a corner, at
45° or 2:1 (two cells across for one up), its face slanting below it. A tileset's `cut` names the
pieces of each corner, `nw:`, `ne:`, `sw:`, `se:`, left to right as drawn, one a cell: one piece for
45°, two for 2:1. A map puts the cut in its levels' legend (`"/": cut slope`, level 1 unless one is
given: `"/": 2 cut slope`) and marks it on a corner cell of a level: one whose two sides, one up or
down and one left or right, face lower ground. The cut finds which corner it is (a cut lists only the
corners it draws) and draws its piece there in place of the edge; a 2:1 corner's other piece goes on
the cell beside it along the rim (east of `nw`/`sw`, west of `ne`/`se`: the corner cell is the first
of `nw`/`sw`'s pieces and the last of `ne`/`se`'s). Under a bottom corner (`sw`, `se`) the side is
`faceSW:`/`faceSE:` in its place, as many as the corner's pieces, a frame a cell of the rise's `span`,
and no `outerLeft`/`outerRight` wedge turns that corner. Cuts marked on a staircase (each step one cell
up and one or two along) make one long slant: the level's inner corners between them, which the slant
crosses at their corner, are drawn as its middle; a bottom corner whose slant goes on into the same
cut's same corner a step up (up-left for `sw`, up-right for `se`: a run across and a row up) takes
`swJoin:`/`seJoin:` in place of `sw:`/`se:`, as many pieces, where the art has no outline at the
slant's end. `map.cutAt(cx, cy)` gives `{name, corner, along,
run, x, y}` (`along` the cell's piece among the corner's `run`, `x, y` the corner cell), null
elsewhere; `sideAt` and the metadata are a level's and a side's as before. A cut on no corner, on a
cell one wide (several corners), on a corner the cut has no pieces for, a 2:1 one whose cell beside it
is not the same level's rim, under an edge of the corner format (a cut is drawn in place of a cell's
edge piece: cross, blob47 or connect16), or one the tileset has not, is a `tilemap_cut` error;
`setLevel` on a cut's cell makes it plain ground.

```manim
#hills tileset {
    tileSize: 16
    atlas: "ct"
    edge: top                                    // a cross autotile
    terrain grass { cells: "grass" }
    rise 1 { side: "face" left: "faceL" right: "faceR" span: 1 }
    cut slope { nw: "nw" ne: "ne" sw: "sw" se: "se" faceSW: "faceSW" faceSE: "faceSE" }
    cut gentle { nw: "nw2a", "nw2b"  ne: "ne2a", "ne2b"  sw: "sw2a", "sw2b"  se: "se2a", "se2b"
                 faceSW: "faceSW2a", "faceSW2b"  faceSE: "faceSE2a", "faceSE2b" }
}
#land tilemap {
    tileset: hills
    …
    levels {
        legend { "/": cut slope, "L": cut gentle }
        rows: [ "000000000000", "0000L11L0000", "00L111111L00", "L1111111111L", "000000000000" ]
    }
}
```

[test/examples/198-tilemapCutCorners/](../test/examples/198-tilemapCutCorners/) draws a rectangle with
its corners cut, a diamond of 45° staircases, a hill with 2:1 slopes and a long slope, with CC0 art
drawn for it (`test/res/cuts`).

**A bridge between two cells of one level** (square grid): planks over a river, a dock, a stone
bridge between two plateaus. A tileset's `bridge` names its pieces; a map marks it in its levels'
legend on the lower cells it crosses (`"=": bridge planks`, their ground at level 0 unless a level is
given: `"=": 1 bridge planks`). A run of the bridge's cells across or down, all on ground of one
level, with ground (not a bridge, not a platform) of one higher level just past both its ends, stands
at that level: its deck. Its cells keep their own ground, terrain and level (`levelAt` is the
ground's: what passes under it); the bridge is drawn over them.

| In a bridge | |
|---|---|
| `ew: "name"` | Its cells running east-west: the deck's middle |
| `left:`, `right:` | Optional: an east-west bridge's first and last cell, beside the ground it leaves |
| `under: "name"` | Optional: below an east-west bridge's last row, over `span` cells: the deck's front, its legs, its arches. It stops at another bridge or at ground as high as the deck |
| `underLeft:`, `underRight:` | Optional: `under` below its first and last cell (an abutment) |
| `span: n` | How many cells `under` covers; 1 when not given |
| `ns: "name"` | Its cells running north-south: the deck's middle |
| `top:`, `bottom:` | Optional: a north-south bridge's first and last cell |
| `metadata { … }` | What the game reads of its deck's cells, over their ground's |

A piece is an atlas name whose frames are the bridge's rows across its width, a frame a row from the
top (or the left), the last frame for any more: rows of one bridge side by side, each between the
same two levels, are one bridge several cells wide, its near parapet on its last row. `under`'s frames
are its `span` cells from the deck down. A bridge needs `ew` or `ns`, or both. The deck is flush with
the higher level at its ends, so that level's `edge` is open where the deck meets it, as toward a
ramp (a corner-format edge keeps the corners it shares with the deck, under it); no side falls on its
cells; a side whose run ends behind the deck (the higher cell past its end, the deck in front of that)
takes its inner end, `innerLeft`/`innerRight`, and one whose run ends where a bridge leaves the level
ends with its plain end piece. A bridge that stands both ways (a single
cell between ground on four sides) runs east-west.

A bridge is drawn among the actors, so a boat can pass under it. An east-west bridge sorts at the
bottom of all it draws, its `under` included: an actor whose feet are on its rows or among its legs
is drawn before it, hidden by its deck and seen between its legs; one whose feet are below it is
drawn over it. A north-south bridge sorts a row at a time, as a sorted terrain's row. An actor walking
on the deck would sort by its feet too and pass under; the game says it is up there with
`map.setActorLevel(actor, level)`: while its feet are on a bridge whose deck is no higher than its
level it is drawn just after that bridge (null, the default, or a lower level: by its feet).
`map.actorLevel(actor)` reads it, `removeActor` forgets it; the game gives it again as the actor
climbs or comes down (nothing else reads it). `map.bridgeAt(cx, cy)` gives `{name, deck, ground, runs, from, to}` on the
deck's cells (`runs` is `ew` or `ns`, `from`/`to` its first and last cell along that way), null
elsewhere, `under`'s cells included; `metadataAt` there is the bridge's over the ground's. Bridges
are read from the levels as they are: a level changed at one end lets the bridge fall (it is not
drawn and `bridgeAt` is null until the end stands again), and `setLevel` on a bridge cell makes it
ground. A marked run without ground of one higher level past both ends, a bridge running a way it has
no pieces for, or one the tileset has not, is a `tilemap_bridge` error.

```manim
#river tileset {
    tileSize: 16
    atlas: "br"
    edge: top
    terrain water { cells: "water" metadata { swim:bool => true } }
    terrain grass { cells: "grass" }
    rise 1 { side: "face" left: "faceL" right: "faceR" span: 1 }
    bridge planks {
        ew: "plank" left: "plankL" right: "plankR" under: "legs"
        ns: "plankV" top: "plankT" bottom: "plankB"
        metadata { walk:bool => true }
    }
    bridge stone { ew: "stone" left: "stoneL" right: "stoneR" under: "arch" underLeft: "archL" underRight: "archR" }
}
#land tilemap {
    tileset: river
    …
    levels {
        legend { "=": bridge planks, "#": bridge stone }
        rows: [ "1100011", "11===11", "1100011", "11###11", "11###11", "1100011" ]
    }
}
```

[test/examples/199-tilemapBridges/](../test/examples/199-tilemapBridges/) draws a plank bridge with
legs, a stone bridge two rows wide with arches and a plank bridge down to an island, with CC0 art drawn
for it (`test/res/bridges`).

**Collision.** A tileset says how its cells collide with `collide:` on a terrain, rise, ramp, bridge
or cell, and an autotile per piece with `collide { }`. A cell's shape is its terrain's, its
overlays', a side's, ramp's or bridge's over it, then each layer's cell there, a later one winning
as metadata does; a source without `collide:` leaves the shape under it.

| Shape | |
|---|---|
| `collide: full` | The whole cell |
| `collide: none` | Nothing: clears the shape under it (a boardwalk over water, a ramp in a wall's face, a bridge's deck) |
| `collide: half top` | The half of the cell on that side: `top`, `right`, `bottom` or `left` (a fence along a cell's edge) |
| `collide: slope ne` | The triangle in that corner, `nw`, `ne`, `se` or `sw`, cut from the corner beside it to the one past it: a 45° slope |
| `collide: oneway bottom` | The whole cell, solid only to what comes in through that side (a ledge hopped down from, a platform jumped through) |
| `collide: oneway top 6` | The same, its surface set 6 px in from that side: a deck drawn below the top of its cell. Whole pixels, less than the cell across that side (an object of several cells: its footprint) |
| `collide: poly(2, 2, 6, 2, 6, 6)` | A polygon, pixels from the cell's top left, x, y in turn, 3 points or more (a 2:1 slope, a post) |
| `collide { 46: full, 0..15: half top, 20, 22: slope ne }` | In an autotile: the shape of the cell each piece is drawn on, by index (one, several, a range). A terrain drawn by it takes the piece's shape where the cell draws a piece listed, its own `collide:` elsewhere. With `allowPartialMapping`, an index that draws another's tile takes that index's shape unless one is written for it: the shape goes with the piece drawn. A number after `oneway <side>` is its inset unless a `:` or `..` follows it (the next entry's index): `6: oneway top 4, 7: full` |

```manim
#shore autotile { format: blob47 tileSize: 16 file: "shore.png"  collide { 46: full, 0..15: half top } }
#land tileset {
    tileSize: 16
    atlas: "land"
    edge: cliffTop
    terrain grass { cells: "grass" }
    terrain water { autotile: shore  collide: full }
    terrain boardwalk { cells: "planks"  over: true  collide: none }
    rise 1 { side: "cliff" span: 1  collide: full }
    ramp stairs { piece: "stairs"  collide: none }
    bridge planks { ew: "deck"  collide: none }
    cell fence { collide: half bottom }
    cell ledge { collide: oneway bottom }
    cell rock { collide: slope ne }
}
```

`map.collisionAt(cx, cy, ?level)` gives a cell's shape, or null where it has none: `shape` (`full`,
`half`, `slope`, `oneway`, `poly`), `side` (a `half`'s or `oneway`'s side, a `slope`'s corner),
`points` (its outline in the map's pixels, x, y in turn; a `oneway`'s is the cell from its surface to
the far side, so `oneway top 6` in a 16 px cell is (0, 6), (16, 6), (16, 16), (0, 16), and the edge on
its `side` is the surface a game stands on) and `from` (what
gave it: `terrain water`, `autotile shore 46`, `rise 1`, `ramp stairs`, `bridge planks`, `cell
fence`). `map.solidAt(x, y, ?level)` says whether a point of the map is in its cell's shape, allocating
nothing; never in a `oneway`, whose side the game reads to let what moves the other way through. A
bridge's shape is for what is on its deck: given a `level` lower than the deck, the cell takes the
ground's (a boat under the bridge, the river's), given none or one as high, the bridge's. An
autotile's piece is worked out from the cells around the one asked about, as the drawing picks it; a
transition's or an edge's pieces have no shape. Off the square grid a cell is `full` or `none`, and
`points` is empty; the corner format draws its pieces on the corners between cells, so an autotile of
it takes no `collide { }`. Nothing is drawn: the shapes are for the game's movement (a debug overlay
can draw `points`).

A few sources take more than one shape:

| Source | Its shape |
|---|---|
| `rise 1 { … collide { side: full  left, outerLeft: slope ne } }` | By the piece its side draws on a cell (`side`, `left`, `right`, `single`, `outerLeft`, `outerRight`, `innerLeft`, `innerRight`, `singleInnerLeft`, `singleInnerRight`, `singleInner`; one name or several a shape, any case), over its `collide:`; square grid. A piece the rise has not is a parse error |
| A layer cell drawn by a connect16 autotile (`cell hedge { autotile: hedge16 }`) | The piece's shape from the autotile's `collide { }` (the index the drawing picks, from the same cell beside it), else the cell's `collide:` |
| A layer `on: corners` (a fence) | The same, in a cell-sized square centred on the corner, as the post and its rails are drawn: `map.collisionAtCorner(x, y)` (corner (x, y) the top-left of cell (x, y)); `solidAt` reads the corner whose square a point is in (on the isometric grid its diamond) |
| An object of several cells (`size: 2, 2`) | Its shape in its whole footprint's box: a `poly` from the footprint's top left, `half bottom` its bottom half |
| A cut (`cut slope { … }`) | No `collide:` of its own. `map.levelAtPoint(x, y)` is the level of a point: its cell's, but in the triangle a top corner's cut takes off the cell the level below. Under a bottom corner the face's slanted band (the cut cell under the slant, the face's cells down to its foot) is solid where the rise collides, `collisionAt` giving it as a `poly` from `cut slope`; the ground past its foot is open. The slant is half a pixel out toward its corner, as drawn |

A game lets a walker at level `L` stand at a point when `map.levelAtPoint(x, y) == L` (or a bridge's
deck is `L`) and `!map.solidAt(x, y, L)`. On a lifted map (isometric, hex) a raised cell's side is
drawn on the cell itself, so its rise's shape is for a `level` below the cell's: a walker on its top
stands there (with no level given, the cell's own is taken). A raised cell with no side, among cells as
high, gives no shape; a walker from below reaches a rim first.

**Walls one cell thick, with a face** (a dungeon seen from above: the top of each wall, its bricks
below it): the walls are a level up, the tileset's `edge` is the wall's top as a `connect16` autotile,
and its rise is the face, one cell tall. Every cell of a wall one cell thick is on its level's rim, so
the edge draws each, the piece joining the wall cells beside it; the face is drawn on the floor below
every wall cell with floor under it, so a wall going down the room shows its face only at its foot. A
face that stops against a wall going down (the cell past its end as high as the top, and the one in
front of it too) is an inner corner and takes `innerLeft:`/`innerRight:` (a face in that wall's
shadow); at a doorway or the room's corner it takes `left:`/`right:`, and a lone pillar `single:`.
The cells are the game's as any level's: the walls level 1, the faces `sideAt` 1 with the rise's
metadata.

```manim
#wallTop autotile { format: connect16  tileSize: 16  file: "walltops.png"  region: [0, 0, 256, 16] }
#keep tileset {
    tileSize: 16
    atlas: "wt"
    edge: wallTop
    terrain floor { cells: "floor" }
    rise 1 { side: "face" left: "faceL" right: "faceR" single: "face1"
             innerLeft: "faceInL" innerRight: "faceInR" span: 1 metadata { wall:bool => true } }
}
#hall tilemap { tileset: keep  …  levels: [ "1111111", "1001001", "1001001", "1111111", "0000000" ] }
```

[test/examples/196-tilemapWallFaces/](../test/examples/196-tilemapWallFaces/) draws a hall of such walls
with a doorway, walls going down from the top one and a pillar.

**An opening in a side** (a doorway, an arch, a drain, a broken hole): a wall face's variant piece
with a see-through opening is a cell drawn in place of the side, `draw: side`. Where it covers the
side, the side's pieces are not drawn and it is drawn in their place and order, so what is under the
side (the map's terrain there: darkness, water) shows through the opening, not the wall's bricks; laid
over the face as an `under` cell, the bricks would. An object of several cells (`size: 4, 2`) hides the
side under every cell it covers. The side's run goes on past it as if whole: the pieces beside it are
the ones they were, the ends where the wall's are, `side: "a", "b"` taken in turn through it, so a
piece drawn as the face with an opening fits between the bricks it was drawn beside. On the square
grid it is placed as any layer cell is (its frames variants by position), in the sides' pass after
the pieces and under every layer's `under` cells, and where it covers no side it is drawn there all
the same. `sideAt` still says the side (the levels are as they were), and the cell's metadata wins over
the rise's as any layer's does: `metadata { wall:bool => false }` on a doorway opens it. A layer may say
`draw: side` for all its cells.

```manim
rise 1 { side: "face_a", "face_b" left: "face_l" right: "face_r" span: 2 metadata { wall:bool => true } }
cell arch { size: 2, 2 draw: side metadata { wall:bool => false } }   // a 32x32 frame: the face with an arched opening
cell drain { size: 1, 2 draw: side }
```

[test/examples/177-tilemapSideCells/](../test/examples/177-tilemapSideCells/) draws a sewer wall with an
arch laid over it as an `under` cell (its bricks show through) and an arch, a drain and a hole drawn in
the side's place.

**A platform** is a higher level with a top of its own, drawn over whatever terrain the map has
there: the ground under a tree top is still grass. Its `edge` autotile is drawn over all of it,
inside and rim, and its sides are its own: where it has none toward a side, none is drawn.

```manim
platform canopy {
    edge: canopyTop                                 // its top, every cell of it
    rise 1 { side: "face", "face2" left: "faceL" right: "faceR" span: 6 }
}
```

A map says where a platform is in its levels: a character of the levels' legend stands for a level
and the platform there (`"c": 1 canopy`; `"c": canopy` is one level up). `map.platformAt(cx, cy)`
is its name, or null for the ground.

### Metadata

`metadata { key:type => value, key => value, … }` on a terrain, a rise or a cell, written as
`settings { }` and an interactive's metadata are (`int`, `float`, `string`, `bool`, `color`; without
a type it is inferred), with literals only: a tileset has no parameters. A cell's metadata is its
terrain's, then a rise's side over it, then each layer's cell there, a later one winning, and it is
read as settings are: `map.metadataAt(x, y)` is a `BuilderResolvedSettings`. The engine gives no key
a meaning: the game says what `wall`, `swim` or `cost` are for.

### Tile map

```manim
#meadow tilemap {
    tileset: plains                               // or tileset: external(tiles), plains
    size: 20, 12
    legend { ".": grass, "d": dirt, "~": water, " ": none }   // "=": water + boardwalk: a ground and an overlay on it
    terrain: [
        "....................",
        "..dddd.......~~~~...",
        …
    ]
    levels: [                                     // optional: a digit a cell; levels { legend { "A": 10, "c": 1 canopy } rows: [ … ] } for more, and for platforms
        "00000000000000000000",
        "00000011111100000000",
        …
    ]
    layer deco { legend { "s": stairs, "t": treetop } rows: [ … ] }   // a space is no cell
    layer shade { sheet: "shadows" draw: top legend { "x": shade } rows: [ … ] }
    decor {                                       // any element, sorted with the actors
        bitmap(sheet("props", "rock")): 40, 80
    }
    marks { spawn: 1, 1  exit: 16, 9, 3, 2 }      // a point, or x, y, w, h: in cells
}

#level programmable() {
    tilemap(meadow): 0, 0                         // or tilemap(external(maps), meadow)
}
```

- Rows are checked when parsed: every row the map's width, every character in its legend, the right
  number of rows, levels as digits or characters of their legend. The builder checks the rest, since the tileset may be in another
  file: every terrain, cell and side piece is there (`tilemap_terrain`, `tilemap_missing_cell`), and
  every rise the map has in a direction the tileset draws sides toward has its `rise` (`tilemap_rise`).
  The ground and each platform are checked apart: only toward the directions a rise of their own faces
  (a platform's rise toward the left asks nothing of the ground; a cell with no rise its way has no side).
- A layer's cells come from its `sheet:` (the tileset's `atlas` when not given) and are drawn `under`
  the actors (the default), `over` them, at the `top`, above everything, `sorted` (or `actors`): each
  among them, sorted by its feet, or in place of a rise's `side` they cover; a `cell` with its own `draw:`
  goes there instead.
- A sheet whose frames its packer trimmed to their pixels (`offset:` and `orig:` in the atlas, as
  TexturePacker writes them) draws as the whole one: every frame a map draws (a terrain's cells, a
  layer's cell, a side's piece, an autotile's tile from a sheet) is put where its whole frame would be,
  and stands on its cell by the whole frame's size; an object's size is checked against it too.
- Drawing order: terrains, the levels' edges and sides (and the cells drawn in a side's place), the `under` layers; the decor, the actors,
  the `sorted` terrains' rows and cells in one layer sorted by their feet every frame; `over`; `top`. The order holds across the map's
  chunks: a map drawn in chunks looks as it does drawn in one piece, at their borders too.

**Fences and walls along the cells' edges.** Many packs draw a fence, a wall pane or a hedge between
two cells, not on one: a field's fence runs along the edges of its cells, its posts on their corners.
A layer `on: corners` has a character a corner: its rows are one more each way than the map's cells,
(width + 1) by (height + 1), the character at column `x` of row `y` the corner at the top left of cell
`(x, y)` (the last row and column are the map's bottom and right edges). Each cell of its legend is
drawn by a `connect16` autotile (`autotile:` on the tileset's cell): its piece is the one that joins
the post to the posts on the corners beside it (N 1, E 2, S 4, W 8, as a road's piece joins the cells
beside it), centred on the corner and standing half a cell below it, so a frame taller than a cell
reaches up. A set without some pieces falls back as any connect16 set does (`allowPartialMapping`:
an end draws the straight piece through it, a lone post the first end it has).

```manim
#fence16 autotile { format: connect16 tileSize: 16 file: "fence.png" region: [0, 0, 256, 16] }
#farm tileset {
    tileSize: 16
    atlas: "art"
    terrain grass { cells: "grass" }
    cell fence { autotile: fence16 }       // no frames of its name: the autotile's pieces
}
#field tilemap {
    tileset: farm
    size: 7, 6
    legend { ".": grass }
    terrain: [ ".......", … ]
    layer fences {
        on: corners                        // 8 x 7: a character a corner
        legend { "+": fence }
        rows: [ "        ",
                " +++++  ",
                " +   +  ",
                " +   +++",
                " ++ ++  ",                // a gate between the two middle posts
                "      + ",
                "        " ]
    }
}
```

It is drawn `under` the actors (the default), `over`, at the `top`, or `sorted` among them by the
corner's line: before whoever stands in the row below it, after whoever stands in the row above. A
layer on corners covers no cell, so it gives no metadata and `cellAt` is null on it; the game reads it
with `map.cornerCellAt(layer, x, y)` and changes it with `map.setCornerCell(layer, x, y, char)` (the
post and those beside it are drawn again). Square grid only (`tilemap_grid`), and every cell of its
legend is drawn by an autotile (`tilemap_cell_autotile`). The same cell may be put on a layer on
cells: it joins the same cell on the cells beside it, through the cells' middles, and is a cell as any
other there (metadata, `setCell`). [test/examples/194-tilemapFences/](../test/examples/194-tilemapFences/)
draws a pen on the corners, the same posts with a set without ends, and the same fence on cells.

**Cells placed by rules.** Flowers, tufts, rocks and reeds scattered over a map are a chore to type
into a layer's rows, and wrong once the terrain changes. A layer can place them itself, by the terrain
under them:

```manim
layer plants {
    sheet: "decor"
    legend { "s": sign }
    rows: [ … ]                                   // the map's own cells; optional with rules
    seed: 3                                       // the draws: the same map for the same seed
    rule { on: water  beside: grass  chance: 45%  cell: reeds }
    rule { on: water  not beside: grass  chance: 6%  cell: lily }
    rule { on: grass  beside: water  chance: 10%  cell: rock }
    rule { on: grass  not beside: water  chance: 12%  cell: tree }     // a cell of 2x2: size: 2, 2
    rule { on: grass  chance: 30%  cell: flowerRed 2 | flowerYellow 2 | flowerBlue 1 | tuft 4 }
}
```

| Key | |
|---|---|
| `on: grass, dirt` | Required: the terrains of the cells it places on. A cell is what is on top of it: an overlay where it has one (a boardwalk), else its ground |
| `beside: water` | One of the cell's neighbours (8, or 6 on the hex grid) has one of these, as its ground or an overlay |
| `not beside: water` | None of its neighbours has one of these |
| `above: none` / `below:` / `left:` / `right:` | The one neighbour that way on the screen, (cx, cy - 1), (cx, cy + 1), (cx - 1, cy), (cx + 1, cy), has one of these. Each once; nothing to do with a map's levels. Square grid only (`tilemap_rule` on another) |
| `not above: water` (any of the four) | That neighbour has none of these |
| `level: 1` / `level: 0..2` | The cell's level is within these, both included |
| `chance: 8%` | Of a cell that meets the rule having one at all (or a fraction, `0.08`); 100% when not given |
| `cell: flower 3 \| tuft` | Required: the cells it places, each drawn by its weight (1 when not given). Cells of the tileset or frames of the layer's sheet, as in the legend |

- `none` is a name in every list: a cell with no ground and no overlay. A map seen from the side is
  ground and air, and its decoration goes by the one cell above or below: `on: none  below: grass`
  places in the air right over the ground (pebbles, grass tufts drawn at the bottom of a cell), `on:
  none  above: grass` under a ceiling (icicles), `on: grass  above: none` on the ground's top cell
  (moss drawn over the tile).
- Outside the map is `none`, for `beside:`, `not beside:` and the directions, and never a terrain. So
  the top row's ground has `above: none`, and on a map seen from above `beside: none` matches every
  cell on its border. `on:` is always a cell of the map.
- The rules go in order, each on the cells no earlier one filled; the rows are the map's own and win.
  A cell the game sets with `setCell` becomes the map's own too, a space included: a cell the game
  cleared stays clear.
- On the square grid no rule places a cell where a side, a ramp, a cut or a bridge is drawn over it.
- An object of several cells (`size: w, h`, anchored at its bottom-left cell unless it says) needs
  every cell it covers free, on the rule's terrains and at its level; `beside:`, `not beside:` and the
  directions are read at its anchor. Where it does not fit, the next rule is tried.
- The draws are each cell's own, from the layer's `seed:` (0 when not given), the rule and the cell:
  the map comes out the same every build, and a cell draws the same however the map got there.
- `setTerrain` and `setLevel` place the rules' cells near the change again (as far as the largest
  object a rule places, and a cell more); `cellAt`, `objectAt`, `metadataAt` and `collisionAt` read
  them as any cell of the layer.
- A layer of rules alone needs no `rows:` (nor a legend). A rule's cells are not in its rows: the
  DevBridge's `map_get` shows the rows as written.
- Parse errors: a rule without `on:` or `cell:`, a chance outside 0..100%, a level range written
  backwards, a name or key given twice, `not` not followed by `beside:` or a direction, rules on a
  layer `on: corners`, a `seed:` without rules. Build error `tilemap_rule`: a terrain the tileset has
  not, or a direction on an isometric or hex tileset (a cell there has no neighbour straight above,
  below, left or right of it).

[test/examples/204-tilemapSideRules/](../test/examples/204-tilemapSideRules/) is a map seen from the
side: flowers in the air over the ground, reeds hung under two ledges, lilies on a pool, signs at the
tops' right ends.
[test/examples/200-tilemapRules/](../test/examples/200-tilemapRules/) scatters reeds, lilies, rocks,
trees and flowers over an island, with CC0 art drawn for it (`test/res/decor`).

**Cells flipped and turned.** A sign that points the other way, a bend of track at each corner of a
loop, a log lying north to south: the same frame, flipped or turned. A layer's legend says so after
the cell's name, with the words an autotile's `mapping:` takes:

```manim
layer things {
    legend {
        "b": trackBend,              // drawn west to south
        "r": trackBend rot270,       // south to east
        "h": trackBend rot180,       // north to east
        "q": trackBend rot90,        // north to west
        "-": track,
        "|": track rot90,
        ">": arrow,
        "<": arrow flipX
    }
    rows: [ … ]
    rule { on: grass  chance: 10%  cell: log | log rot90 }   // a rule's cells too
}
```

- `flipX`, `flipY` and one of `rot90`, `rot180`, `rot270`, in any order, each once: the cell is
  flipped, then turned a quarter clockwise as many times. `rot180` is both flips.
- A flip draws a trimmed picture on the other side of its frame, where the untrimmed picture flipped
  would have it. A quarter turn draws the frame turned in its own square: on the square grid only, of
  square frames, and of an object (`size: w, h`) covering as many cells each way. A flip or a half
  turn is on any grid and any frame.
- The cell's shape (`collide:`) is turned with it: a `half top` turned `rot90` is `half right`, a
  `slope ne` flipped `flipX` is `slope nw`, a polygon's points are moved in their cell.
- Its name and metadata are the cell's (`cellAt` gives `"trackBend"`); `objectAt` says how it is
  turned: `turn` is `"flipX rot90"`, the words it has in that order, or `""`.
- A cell its autotile draws (`cell fence { autotile: … }`) and a post `on: corners` are joined to the
  cells beside them by their pieces: they are not turned (`tilemap_cell_turn`; a parse error on
  corners). A terrain in the map's legend is not turned either (a parse error).
- `setCell` places a cell as the legend names it, so a turned cell is placed by a legend character
  that has it.

[test/examples/201-tilemapTurns/](../test/examples/201-tilemapTurns/) draws a loop of track from two
pieces, signs, logs and trees turned.

**A layer moved, and scrolled at its own speed.** A layer of cloud shadows drawn a few pixels off
its cells, clouds and far hills that scroll slower than the ground as the camera moves:

```manim
layer shadows {
    sheet: "decor"
    offset: 6, 14             // every picture 6 px right, 14 px down
    parallax: 0.5, 1          // half the map's speed across, the map's own up and down
    legend { "c": cloudShadow }
    rows: [ … ]
}
layer clouds {
    sheet: "decor"
    draw: top
    parallax: 0.5             // one factor for both ways
    legend { "c": cloud }
    rows: [ … ]
}
```

- `offset: x, y` moves every picture the layer draws by whole pixels, past each cell's own
  `offset:`, on any grid and however it is drawn. Its cells are read where its rows put them:
  `cellAt`, `objectAt`, `metadataAt` and `collisionAt` do not move.
- `parallax: f` (or `fx, fy`) scrolls the layer at that fraction of the view's motion: 1 is the
  map's own speed, 0.5 half of it (far away), 0 held on screen, more than 1 faster (in front). The
  layer is moved by `(1 - f)` times the view's top-left, the view `cull` was given or, without one,
  the scene's seen through the map: a camera that moves the map, or tells `cull` where it looks,
  scrolls the layer as it should. With no view (`cullNone`) it is drawn as written. The view's
  top-left at the map's top-left is where the layer stands as written.
- A parallax layer is for looks: its cells are read where its rows put them, not where they show.
  The chunks its view reaches are drawn and shown with the map's own.
- A parallax layer is on the square grid, and draws its cells under the actors, over them or on top:
  a cell sorted among the actors or drawn in a side's place stands where the map has it. An object of
  several cells is drawn among the actors unless its cell says `draw:`, so it says it there.
- Parse errors: either given twice, a factor below 0. Build error `tilemap_layer_parallax`: off the
  square grid, or a cell among the actors or in a side's place.

[test/examples/202-tilemapParallax/](../test/examples/202-tilemapParallax/) draws one map as it
stands and 160 px on: the ground moves the whole way, the clouds and their shadows half as far.

**A map drawn from several tilesets.** A meadow pack and a swamp pack, each written as a tileset of
its own sheet: one map draws the grounds of both, with no tileset written again from the two.

```manim
#fen tilemap {
    tileset: meadow, marsh            // each may be external(lib), name
    size: 24, 12
    legend { ".": grass, "m": mud, "p": pond }
    terrain: [ … ]
    layer plants {
        legend { "r": reed, "l": lily }   // cells the marsh declares: found in its sheet
        rows: [ … ]
    }
}
```

- The ground terrains of each tileset come after those of the one before: a later tileset's
  grounds are drawn over the earlier's and count as them, as a later terrain of one tileset does
  (the mud's edge is drawn against the grass, the pond's against the mud). The overlays of every
  tileset come after all the grounds, in order.
- Each tileset's transitions, cells and `edge <terrain>:` outlines are the map's. The levels (rises,
  `edge:`, platforms, ramps, cuts, bridges, `lift:`) are the first tileset's. A transition joins
  terrains of one tileset.
- Every terrain and cell is drawn from its own tileset's sheet; every autotile and metadata is
  read from its own file. An autotile that two files name alike is renamed `tileset.autotile` for
  the map (the second file's).
- A layer's cell with no `sheet:` is in the sheet of the tileset that declares it
  (`cell reed { }`), else in the first of the tilesets' sheets that has it.
- The tilesets share one grid. Build errors `tilemap_tilesets`: another `tileSize`, `grid:` or
  `tileOffset:`, a terrain or cell named in two, more than 30 overlays together. Parse error: a
  tileset named twice.

[test/examples/203-tilemapTilesets/](../test/examples/203-tilemapTilesets/) draws a marsh's mud and
pond over a meadow's grass, the marsh's reeds and lily pads from its own sheet.

### Isometric and hex grids

A tileset says the grid its tiles are laid on, and a map drawn with it is laid on that grid; its rows
are written as on the square grid (offset coordinates: column `cx` of row `cy`, a hex map typed row by
row, the pushed rows understood). Everything a map is (terrains, transitions, levels, layers, objects,
marks, metadata, chunks, culling, changes while running) works on every grid.
[test/examples/168-tilemapGrids/](../test/examples/168-tilemapGrids/) draws one of each; [169-tilemapLifted/](../test/examples/169-tilemapLifted/) lifted levels with their edges, ends
and faces, a platform, animated water and a long building among people.

```manim
#city tileset {
    grid: isometric, 132, 66       // Kenney's isometric blocks: a 132x66 top...
    tileOffset: 0, 33              // ...with 33 pixels of side under it, which hangs below the cell
    atlas: "isoCity"
    terrain plaza { cells: "plaza" }
    terrain road { cells: "road" }
    cell house { draw: actors }
    rise any { side: "block" }     // a raised cell's side: a block a level
}
#island tileset {
    grid: hex, 32, 28, pointy, odd, 12   // 32x48 frames on pointy hexes whose upright sides are 12: rows 20 apart
    tileOffset: 0, 14
    atlas: "hexset"
    terrain sea { cells: "deep_water" }
    terrain land { autotile: coast }     // a hex64 autotile
}
```

- **Where a cell is** (`bh.base.TileGrid`, `map.grid`): a cell's box is `w` by `h`; `toPixel(cx, cy)` is
  its top-left: orthogonal `(cx·w, cy·h)`; isometric `((cx − cy − 1)·w/2, (cx + cy)·h/2)`; pointy hexes
  `(cx·w + (pushed row ? w/2 : 0), cy·(h + side)/2)`; flat hexes `(cx·(w + side)/2, cy·h + (pushed
  column ? h/2 : 0))`. `map.toCell(x, y)` is the cell a point is in (on a lifted map, the one whose top
  or side is drawn there, the front one first), `map.centerOf(cx, cy)` its middle on the ground. The
  grid also gives a cell's neighbours (8, or a hex's 6 from the top clockwise), the box around cells
  (`bounds`) and the faces a raised cell shows (`below`).
- **A frame stands on its cell**: on the isometric and hex grids a frame of any size is drawn with its
  bottom on the cell's box's bottom and its middle over the box's middle (as Tiled draws them), then
  moved by `tileOffset`; an object of several cells stands so on the box of the cells it covers. On the
  square grid a frame is drawn from the cell's top-left, as always, then moved by `tileOffset` too.
- **Back to front**: off the square grid the terrains that are not animated are drawn in one pass, row
  by row from the back, each cell's terrains bottom first, so a frame taller than its cell (a block's
  side, a hex's edge) is covered by the cells in front of it. Under a cell of a `cells:` terrain no
  terrain below it is drawn. An animated terrain is drawn in its place in that order too (water in
  front of a block covers the block's side, whichever frame shows). An autotile's mapping flips and
  half turns (`rot180`) are drawn there; one that turns a piece a quarter (`rot90`, `rot270`) is
  refused (`tilemap_grid`: a diamond or a hex turned a quarter is not one).
- **Autotiles**: `blob47`, `cross` and `corner` read the 8 neighbours in cells on the isometric grid as
  on the square one (the art is diamonds); a hex grid takes `hex64` only, everywhere the tileset
  names an autotile (terrains, transitions, edges, platforms, cells): `blob47`, `cross`, `corner` and
  `connect16` read a square cell's neighbours, two of which are no neighbours of a hex
  (`tilemap_grid`).
- **What stands up is among the actors**: a cell with `draw: actors` and an object of several cells
  are sorted with the actors by the middle of the cells they cover (an actor's `y` is its feet: in
  front of a house, after it; behind, before it). An object of several cells is drawn in strips, each
  sorted by the front cell of its footprint under it (the one lowest on screen), so an actor beside a
  long building is in front of it or behind it all along its side, at its far end too: on the
  isometric grid strips half a cell wide; on the hex grid the footprint's cells' boxes cut it where
  they begin and end, side by side pieces with the same front row being one strip (a pointy hex
  footprint's front row is one strip, its pushed rows' jagged ends their own). Walls, trees, houses
  and lamp posts go there; a road, a rug or a shadow stays a layer `under` the actors. What a cell
  standing among the actors draws below its own cell's top (a building drawn on its own block, as
  Kenney's city tiles are) is drawn with the ground in its place, under the cells in front: it sits
  on the ground, its block's sides showing only where the ground in front is lower (the map's edge).
- **Levels are lifted**: a cell `n` levels up is drawn `n · lift` pixels higher, its side from the level
  of its neighbour in front (the lowest of them for `toward: down`, the map's edge counting as 0) up to
  its own, a frame of the rise's piece a level (its frames from the top down, the last again below
  them; with `foot: yes` on the rise its last frame is the foot, drawn on the band that meets the
  ground in front, the frames before it above: a side one level high is its foot alone), and needs
  no `edge:`. It is a stack: its terrain's frame on top, whose own side (a block's) is
  the top level of side, and a rise's piece each level under it; the lowest piece, as any block's
  side, reaches below the ground and is drawn with it in its place, under the cells in front. So a
  cell one level up shows one level of side, and a rise's pieces show from its second level down. The
  rest, its top and its layers' cells are a column among the actors, sorted by its middle on the ground less half a
  pixel: in front of what stands behind it, behind what stands in front, under what stands on it. An
  actor on a raised cell keeps its `y` its feet on the ground (`centerOf`) and draws itself
  `map.liftAt(cx, cy)` higher.
- **A raised cell's side is its own**: `sideAt` says the most levels its side drops, and the rise that
  draws it puts its metadata on the raised cell (on the square grid, on the cells the side covers).
  A piece of one face (`toward: se`, `sw`, `s`) is drawn against that face's side of the cell (`se` the
  right, `sw` the left, a flat hex's `s` the middle), so a face drawn alone, half a cell wide, lands
  on its face, and a whole cell's frame with the other face clear where a frame goes. A run of sides
  has its ends, where the rise names them: `left` is the run's end on the left of the screen, `right`
  on the right, `single` a side one cell long, the middles (`side: "a", "b"`) taken in turn from the
  left end. On the isometric grid an `se` face's run goes along its column, an `sw` face's along its
  row, and the front of `toward: down` from the `sw` faces up to the corner on to the `se` faces, and
  on into the front of a raised cell beside it on screen, the two meeting in a corner turned away. On
  the hex grid every run follows the raised cells' lower outline, whose faces zigzag: along a row
  and its neighbours' faces, a face's run going on as far as the same face shows. Where the outline
  goes up a pointy hex's upright side to the row above, the face below ends (its end stands out
  over the lower ground beside it: `right` or `left`) and the face above goes on down to it (its end
  hidden behind the lower cell's top). A run is a level of side's: a cell two up
  beside one up goes on with its neighbour's run in its lower piece and ends its own in its upper one,
  and a run never goes on to a cell that stands lower (the outline turns back there). With a rise for
  each face, a face's run that stops where the wall goes on into another face that is drawn (the
  cell's own other face at its bottom corner, or a higher cell's face beside it in a corner turned
  away) shows no end there and takes none: the end pieces go where an end stands out, over lower
  ground, against a higher cell in front of the next face, or beside a face no rise draws.
- **An opening in a raised cell's side** (`draw: side`, see "An opening in a side" under [Tileset](#tileset)): placed
  on the raised cell, it is drawn in place of its side's pieces, every face's, and as they are: a
  piece a level, its frames from the top down as a rise's (a door's upper level a window, its lower
  one the doorway; the last again below them), standing on the cell (an object of several cells on
  its footprint's box, from its anchor, hiding the side of every cell it covers), the lowest level with
  the ground and the rest on the cell's column. The run goes on past it as if whole. Where the cell
  shows no side (the ground, a raised cell no higher than its neighbours) it is drawn as an `under`
  cell. A terrain's own side (a block's, the top level of side) is the terrain's and stays.
  [178-tilemapSideCellsLifted/](../test/examples/178-tilemapSideCellsLifted/) draws a door in an
  isometric wall two levels up and a drain in a hex wall.
- **Edges and platforms on a lifted map**: the tileset's `edge` (optional there) outlines a level's
  rim on the top of the cells of that level, lifted with them (a higher cell shows its own level's);
  a platform's `edge` is drawn on the top of every cell of it, its sides its own rises. A corner tile,
  which four cells share, is drawn at the highest level around it.

### A fill: a map made where it is placed

```manim
#plains_patch programmable(terrain:[grass, dirt, water]=grass, cols:uint=6, rows:uint=4) {
    tilemap(fill(plains, terrain: $terrain, cols: $cols, rows: $rows)): 0, 0
    // or tilemap(fill(external(tiles), plains, terrain: $terrain, cols: $cols, rows: $rows))
}
```

`tilemap(fill(…))` places a map of the tileset with no rows written: `cols` by `rows` cells of one
terrain, in a ring of `none` one cell wide, so the terrain's edges are drawn as they are in a written
map (every autotile format: corner, blob47, cross; a terrain of `cells` too). It is (cols + 2) by
(rows + 2) cells, all level 0, with no layers, decor or marks, and is placed as `tilemap(name)` is: its
cell (0, 0), the ring's corner, at the element's position, the terrain starting a cell in. `terrain` is
a string and `cols` and `rows` integers, each a literal or an expression over the programmable's
parameters and `@final`s, given once each in any order.

When a parameter they use changes, through a `@final` too, the map is made again in place (the same
`bh.base.TileMap`), in an incremental build and in a codegen instance alike, as a `staticRef` is built
again: a loop variable is fixed when built, and in a `repeatable` whose count is a parameter such a
change builds the repeatable again, the body being built as a whole there. A literal `cols` or `rows` below 1
and a missing or repeated argument are parse errors; a terrain the tileset has not (`tilemap_terrain`,
naming its terrains), a size below 1 cell (`tilemap_size`) and a tileset that is not there
(`missing_ref`) are `BuilderError`s that begin `tilemap(fill(…))`. From code:
`builder.buildTilemapFill("plains", "dirt", 6, 4)` (an imported tileset's: `buildTilemapFill("plains",
"dirt", 6, 4, "tiles")`) and `builder.refillTilemap(map, "water", 6, 4)`. A hot reload of its file
makes a fill again, of its terrain and size, from the tileset as it is then, and a later change of its
parameters makes it from that tileset too (a refill asked of the builder from before the reload goes to
the one that made it last).

### From code

```haxe
final map:bh.base.TileMap = builder.buildTilemap("meadow");
map.addActor(hero);                         // sorted by its y with the decor, every frame (map.sortActors = false: not)
map.toCell(hero.x, hero.y);                 // the cell a point is in
map.terrainAt(cx, cy);                      // "grass", or null for none
map.overlaysAt(cx, cy);                     // ["boardwalk"]: the overlays on it, bottom first
map.levelAt(cx, cy); map.sideAt(cx, cy);    // a cell's level; the rise of a side over it, or 0
map.platformAt(cx, cy);                     // the platform a higher cell is of, or null: the ground
map.bridgeAt(cx, cy);                       // a bridge over the cell: {name, deck, ground, runs, from, to}, or null
map.setActorLevel(hero, 1);                 // drawn on a bridge whose deck is no higher, its feet on it; null: by its feet
map.collisionAt(cx, cy, ?level);            // {shape, side, points, from} from the tileset's collide:, or null
map.solidAt(x, y, ?level);                  // a point of the map in its cell's shape (never a oneway's)
// a layer's rule { } cells are placed as the map is built, and placed again near a setTerrain / setLevel
map.cellAt("deco", cx, cy);                 // a layer's cell name, or null (an object's on every cell it covers)
map.objectAt("deco", cx, cy);               // {name, anchorX, anchorY, x, y, width, height, turn} of what covers the cell, or null
map.metadataAt(cx, cy).getBoolOrDefault("wall", false);  // getIntOrDefault, getStringOrDefault, has, keys…
map.mark("exit");                           // {name, x, y, w?, h?}
map.setTerrain(cx, cy, "~"); map.setLevel(cx, cy, 1); map.setCell("deco", cx, cy, "s");
```

`setTerrain`, `setLevel` and `setCell` change the map's own copy of the rows, so a map can be painted
while the game runs. The map is drawn in chunks of `chunkSize` cells a side (`TileMap.defaultChunkSize`,
32; `setChunkSize`), each as it is first in view, so a big map costs what is seen of it, and a chunk
far into the map costs as much as the first. Reading a cell draws nothing: `terrainAt`, `levelAt`
and `cellAt` read the rows, and `sideAt` and `metadataAt` work out a changed chunk's sides and
metadata by themselves, so a game that reads the whole map (pathfinding) does not draw the whole
map. However many cells change, the chunks they are in (and, at a chunk's border, the neighbours
an autotile's corners or a rise's sides reach) are drawn again once, as they are next in view;
`redraw()` draws it all now, a map drawn whole already too. The view is `map.cull(x, y, w, h)`, in
the map's pixels (a game with a camera calls it as the camera moves, since a camera is not in an
object's place), or, with `cullToScene` on (the default) and no `cull`, the scene's size seen
through the map's place and scale; `cullNone()` has every chunk in view, `isChunkVisible(col, row)`
says what is drawn. A chunk is in view when the view reaches within a tile of it, or, on a map with
objects of several cells, as far past it as the furthest of them reaches past its anchor (by its
`size`, or its image when that is bigger): an object is drawn by the chunk its anchor is in, and so
is drawn and shown as soon as any of it is in view; one among the actors is hidden with its chunk. `setLevel`
raises the ground: a digit for 0–9, else a character of the levels legend that is not a platform's.
`setCell` places and removes an object of several cells at its anchor. A cell outside the map, a
character the legend has not, a level no character stands for, a layer the map has not, a cell
another object covers, and an object that would reach outside the map or over another cell of its
layer are `BuilderError`s (`tilemap_outside`, `tilemap_legend`, `tilemap_level`, `tilemap_layer`,
`tilemap_object_covered`, `tilemap_object_outside`, `tilemap_object_overlap`); the last two are
checked as the rows are read too. Hot reload of the file redraws every map from it in a scene and
keeps the actors; a map not in a scene is not. The DevBridge answers `map_list` and `map_get`.

---

## Paths

Paths define animated paths for objects to follow. Each path maintains a current position and direction angle.

```
paths {
  #pathName path {
    lineTo(50, -20)
    lineAbs(100, 50)
    bezier(100, 50, 75, 25, smoothing: auto)
    bezierAbs(100, 50, 75, 25)
    arc(100, 70)
    forward(100)
    checkpoint(test)
    spiral(20, 60, 360)
    wave(30, 80, 3)
    moveTo(40, 0)
    moveAbs(100, 50)
    close
  }
}
```

**Path Commands:**
* `lineTo(x, y)` - Draw a line to relative coordinates (offset from current position)
* `lineAbs(x, y)` - Draw a line to absolute coordinates in path space
* `bezier(endX, endY, ctrlX, ctrlY[, ctrl2X, ctrl2Y][, smoothing: ...])` - Relative bezier curve (quadratic or cubic)
* `bezierAbs(endX, endY, ctrlX, ctrlY[, ctrl2X, ctrl2Y][, smoothing: ...])` - Absolute bezier curve
* `forward(distance)` - Move forward in the current direction
* `turn(degrees)` - Turn by degrees (changes direction without moving). Positive turns clockwise on screen (y points down)
* `arc(radius, angleDelta)` - Draw a circular arc. Positive angleDelta = clockwise on screen (y points down), negative = counter-clockwise
* `checkpoint(name)` - Define a named checkpoint for timed actions
* `close` - Close the path back to start with a line
* `moveTo(x, y)` - Jump to a relative position without drawing
* `moveAbs(x, y)` - Jump to an absolute position without drawing
* `spiral(radiusStart, radiusEnd, angleDelta)` - Spiral arc with expanding/contracting radius. Positive angleDelta = clockwise on screen, negative = counter-clockwise
* `wave(amplitude, wavelength, count)` - Sinusoidal wave along the current direction

**Relative vs Absolute commands:**
Commands ending in `Abs` use absolute coordinates in path space. The default commands (`lineTo`, `bezier`, `moveTo`) use relative coordinates (offsets from the current position).

**Smoothing (bezier only):**
Bezier curves support an optional smoothing parameter that adds a control point aligned with the current direction for smooth tangent transitions between path segments:
* `smoothing: auto` (default when omitted) - Smoothing control point at 50% distance to the first control point
* `smoothing: none` - No smoothing; may produce sharp angle transitions between segments
* `smoothing: <number>` - Custom distance for the smoothing control point

**Path Normalization (runtime):**
Paths can be scaled/rotated to fit between arbitrary start and end points:
```haxe
var path = paths.getPath("cardFlight", Stretch(startPos, endPos));
```
The original path shape is preserved but transformed via scale + rotation + translation so that the path origin maps to `startPoint` and the path endpoint maps to `endPoint`.

---

## Animated Paths

Animated paths control how objects traverse a named path over time, with curve-based property animation, timed events, and optional looping. **See [Animated Paths Guide](animpaths.md) for a detailed tutorial with examples.**

```
#animName animatedPath {
    path: myPath
    duration: 0.8
    easing: easeOutCubic
    0.0: scaleCurve: easeInQuad, alphaCurve: fadeIn
    0.5: event("halfway")
    0.0: colorCurve: linear, #FF0000, #00FF00
    0.5: colorCurve: linear, #00FF00, #0000FF
    0.0: custom("myValue"): customCurve
}
```

**Properties:** `path` (required), `type: time|distance`, `duration`, `speed`, `loop`, `pingPong`, `easing` (shorthand for `0.0: progressCurve:`)

**Curve slots** (at rate 0.0–1.0 or checkpoint name): `speedCurve`, `scaleCurve`, `alphaCurve`, `rotationCurve`, `progressCurve`, `colorCurve: curve, #start, #end`, `custom("name"): curve`

Curve references can be named curves from `curves{}` or **inline easing names** (e.g. `easeInQuad`, `easeOutCubic`) — no `curves{}` block needed. Multiple `colorCurve` assignments at different rates create per-segment color interpolation, each with its own start/end colors.

**Events:** `<rate>: event("name")`. Built-in: `pathStart`, `pathEnd`, `cycleStart`, `cycleEnd`. `cycleStart` fires at the start of each later cycle (a looping or ping-pong path); the first cycle gets only `pathStart`

**AnimatedPathState** (returned by `update(dt)` and `seek(rate)`): `position`, `angle`, `rate`, `speed`, `scale`, `alpha`, `rotation`, `color`, `cycle`, `done`, `custom`

**Runtime API:**
```haxe
var ap = builder.createAnimatedPath("name");                         // basic
var ap = builder.createAnimatedPath("name", Stretch(start, end));    // normalized
var ap = builder.createProjectilePath("name", start, end);           // projectile shorthand
var ap = factory.createAnimatedPath_name(Stretch(start, end));       // macro codegen (?normalization)

ap.onUpdate = (state) -> { sprite.setPosition(state.position.x, state.position.y); };
ap.onEvent = (name, state) -> { if (name == "halfway") doSomething(); };

var state = ap.update(dt);   // advance and get state
var state = ap.seek(0.5);    // query without side effects
ap.reset();                  // reuse from beginning

var rate = path.getClosestRate(worldPoint);  // reverse lookup
```

---

## Curves

1D curves map a normalized input (0→1) to a float output value. Useful for speed profiles, opacity fades, size animations, etc.

```
curves {
    #fadeIn curve {
        easing: easeoutquad
    }
    #speedProfile curve {
        points: [(0, 0.2), (0.3, 0.8), (0.7, 1.0), (1.0, 0.6)]
    }
    #custom curve {
        easing: cubicbezier(0.25, 0.1, 0.25, 1.0)
    }
}
```

**Curve Types:**
* **Easing-based:** `easing: <easingType>` - Uses an easing function to map input to output
* **Point-based:** `points: [(t1, v1), (t2, v2), ...]` - Linear interpolation between control points
* **Segmented:** Multiple time-ranged easing segments, optionally overlapping

### Segmented Curves

Segmented curves chain multiple easing functions across time ranges. Each segment applies its easing within its time interval.

```
curves {
    // Non-overlapping segments without values: chained, 0→1/3, 1/3→2/3, 2/3→1
    #chained curve {
        [0.0 .. 0.4] easeinquad
        [0.4 .. 0.7] easeoutcubic
        [0.7 .. 1.0] easeinback
    }

    // Segments with explicit value ranges
    #detailed curve {
        [0.0 .. 0.4] easeinquad (0.0, 0.6)
        [0.3 .. 0.8] easeoutcubic (0.4, 1.0)
        [0.7 .. 1.0] easeinback (0.9, 0.5)
    }
}
```

**Segment syntax:** `[timeStart .. timeEnd] easingType` or `[timeStart .. timeEnd] easingType (valueStart, valueEnd)`

* **Easing is required** per segment
* **Values default** to `(0.0, 1.0)` if omitted. When there are several segments and none gives values, they are chained instead: segment `i` of `n` runs from `i/n` to `(i+1)/n`
* **Overlapping segments** are blended by a triangular weight: each segment counts most at its middle and almost nothing at its ends, so one fades into the next across the overlap
* **Gaps** between segments are linearly interpolated between the nearest left segment's end value and right segment's start value
* Cannot mix segments with `easing:` or `points:` in the same curve

**Runtime API:**
```haxe
var curve = builder.getCurve("fadeIn");
var value = curve.getValue(0.5); // returns eased value at t=0.5
```

**Macro codegen** generates `getCurve_<name>():Curve` factory methods. Easing-only curves are baked inline at compile time.

### Curve Operations

Curves can reference other named curves **or built-in easing names** via operations. This enables combining curves without duplicating definitions.

```
curves {
    #base curve { easing: easeoutquad }
    #envelope curve { points: [(0, 0), (0.1, 1.0), (0.9, 1.0), (1.0, 0)] }

    #shaped curve { multiply: [base, envelope] }
    #remapped curve { apply: base, envelope }
    #fadeOut curve { invert: base }
    #boosted curve { scale: base, 1.5 }
    #chained curve { scale: fadeOut, 0.8 }

    // Easing names work directly in operations — no need to wrap in a named curve:
    #pulseFade curve { multiply: [easeInBack, envelope] }
    #gentle curve { scale: easeOutBounce, 0.7 }
}
```

**Operations:**

| Operation | Syntax | Result |
|-----------|--------|--------|
| `multiply` | `multiply: [a, b, ...]` | `a(t) * b(t) * ...` (N-ary, min 2) |
| `apply` | `apply: inner, outer` | `outer(inner(t))` — remap time |
| `invert` | `invert: a` | `1.0 - a(t)` |
| `scale` | `scale: a, factor` | `a(t) * factor` |

* Operations can reference other operation curves (chaining)
* Forward references within the same `curves {}` block are allowed
* Circular references are detected and produce an error
* Cannot mix operations with `easing:`, `points:`, or segments in the same curve

---

## Data

Data blocks define static typed data within `.manim` files — game configuration, upgrade costs, tier definitions, etc. Data is accessible at runtime via the builder (`Dynamic`) or at compile time via macro-generated typed classes.

### Basic Syntax

```
#name data {
    fieldName: value
    anotherField: value
}
```

Field types are inferred from values:
- `5` → int
- `3.5` → float
- `"text"` → string
- `true` / `false` → bool
- `[1, 2, 3]` → array (element type inferred from first element)

A colour is not inferred, it is written with its type: `glow: color #F80`, `ramp: color[] [#000000, gold]`
(`#RGB`, `#RRGGBB`, `#RRGGBBAA`, `0xAARRGGBB` or a colour's name). It is held as an Int, AARRGGBB.

### Enum Types

Named enum types define finite sets of values. Declare them with `#name enum(val1, val2, ...)` inside a data block:

```
#gameData data {
    #rarity enum(common, uncommon, rare, epic, legendary)
    #element enum(fire, water, earth, air)

    defaultRarity: rarity common
    elements: element[] [fire, water, earth]
}
```

Enum values are bare identifiers (not quoted strings). Values are validated at parse time — using a value not in the enum definition produces an error.

**Enum-typed fields** require an explicit type prefix:
- Single value: `fieldName: enumName value`
- Array: `fieldName: enumName[] [val1, val2, ...]`

### Record Types

Named record types define schemas for structured data. Declare them with `#name record(field: type, ...)` inside a data block. Record fields can reference enum types:

```
#upgrades data {
    #rarity enum(common, uncommon, rare, epic)
    #tier record(name: string, cost: int, ?dmg: float)
    #item record(name: string, rarity: rarity, ?element: string)

    maxLevel: 5
    name: "Warrior"
    enabled: true
    speed: 3.5
    costs: [10, 20, 40, 80]
    tiers: tier[] [
        { name: "Bronze", cost: 10, dmg: 1.0 }
        { name: "Silver", cost: 20, dmg: 1.5 }
    ]
    defaultTier: tier { name: "None", cost: 0, dmg: 0.0 }
    basicTier: tier { name: "Basic", cost: 5 }
    sword: item { name: "Flame Sword", rarity: rare }
}
```

**Supported field types in records:** `int`, `float`, `string`, `bool`, `color` (`tint: color`, a row's `tint: #FFF4D6`), enum names

**Optional fields:** Prefix a field name with `?` to make it optional. Optional fields can be omitted from record values and default to `null`:
```
#item record(name: string, ?description: string, ?weight: float)
light: item { name: "Feather" }                          // description=null, weight=null
heavy: item { name: "Anvil", weight: 100.0 }             // description=null
```

**Record-typed fields** require an explicit type prefix:
- Single record: `fieldName: recordName { field: value, ... }`
- Array of records: `fieldName: recordName[] [{ ... } { ... }]`

Record values are validated against the schema — unknown fields, missing required fields, and duplicate fields produce parser errors. Optional fields can be omitted without error.

### Using Data at Runtime (Builder)

```haxe
var builder = MultiAnimBuilder.load(fileContent, loader, "config.manim");
var data:Dynamic = builder.getData("upgrades");
trace(data.maxLevel);         // 5
trace(data.costs[0]);         // 10
trace(data.tiers[0].name);    // "Bronze"
```

### Using Data with Macros

Use `@:data` metadata for compile-time typed access:

```haxe
@:build(bh.multianim.ProgrammableCodeGen.buildAll())
class MyScreen extends bh.multianim.ProgrammableBuilder {
    @:data("res/config.manim", "upgrades")
    public var upgrades;
}
```

The macro generates typed classes and enums. Enum types become Haxe `enum`, record types become classes. Both are named `PascalCase(dataName) + PascalCase(typeName)`:

```haxe
// Generated enum: "upgrades" data + "rarity" enum → UpgradesRarity
enum UpgradesRarity {
    Common;
    Uncommon;
    Rare;
    Epic;
}

// Generated record class: "upgrades" data + "tier" record → UpgradesTier
class UpgradesTier {
    public final name:String;
    public final cost:Int;
    public final dmg:Null<Float>;     // optional field → Null<T>
    public function new(name:String, cost:Int, ?dmg:Null<Float>) { ... }
}

// Generated data class with public final fields
class MyScreen_Upgrades {
    public final maxLevel:Int;        // = 5
    public final name:String;         // = "Warrior"
    public final costs:Array<Int>;    // = [10, 20, 40, 80]
    public final tiers:Array<UpgradesTier>;
    public final defaultTier:UpgradesTier;
    public final basicTier:UpgradesTier;  // dmg is null (omitted)
}
```

Usage:

```haxe
var screen = new MyScreen(resourceLoader);
trace(screen.upgrades.maxLevel);         // 5
trace(screen.upgrades.tiers[0].name);    // "Bronze"
trace(screen.upgrades.defaultTier.dmg);  // 0.0
trace(screen.upgrades.basicTier.dmg);    // null (optional, omitted)
```

#### Custom Type Package

By default, generated record types use the parent class's package. Override with a 3rd parameter:

```haxe
@:data("res/config.manim", "upgrades", "game.data")
public var upgrades;
// → generates game.data.UpgradesTier instead of default package
```

#### mergeTypes

When multiple `@:data` fields reference files with identically-shaped records, use `mergeTypes` to share a single generated type:

```haxe
@:data("res/warriors.manim", "warriors", "game.units", mergeTypes)
public var warriors;

@:data("res/mages.manim", "mages", "game.units", mergeTypes)
public var mages;
// If both have #tier record(name: string, cost: int) → single game.units.WarriorsTier is reused
```

Records are considered identical when they have the same fields (name, type, optional flag) in the same order. Enums are considered identical when they have the same values in the same order. A fatal error occurs if the generated type name collides with an existing type.

#### Which values a play read: `reads`

A tool that wants to know which numbers a game really read (a playtest of one part of it, say)
asks the data class to count them: `reads` in its `@:data`, or `-D manim_data_reads` for every
`@:data` of the build.

```haxe
@:data("res/manim/params.manim", "params", "game.params", reads)
public var params;

MyGame_Params.resetReads();
// … the game plays, reading params.fear.seconds, params.ghost.speed …
MyGame_Params.readsSince();   // ["fear.seconds" => 3, "ghost.speed" => 120]
```

`readsSince()` gives each value's path read since `resetReads()`, with how many times: a field of
the block (`maxLevel`), a record's field by its path (`fear.seconds`, `relics[amulet].look.shine`),
an array's item by its index (`tiers[1].name`), a table's row by its id (`all[agree].cost`). A value
that holds records (a record, an array of them, a table) is never counted itself; its records'
fields are. Each value that holds no record is then a property whose getter adds one; the
engine's own reads (a table finding its rows by id, the DevBridge's rows) are not counted, and two
copies of the data add their reads. Both statics are there whether the class counts or not:
without `reads` they say nothing, and the fields are `final` as ever. A record type that counts
is never merged with one that does not.

### Rules

- Data blocks must be root-level (not nested inside programmables)
- Data blocks require a `#name`
- Enum and record names must be unique within a data block
- Enums must be defined before records or fields that reference them
- Commas between array elements and record fields are optional
- Optional fields (`?name: type`) default to `null` when omitted from record values, or to their `@default`
- Runtime builder returns enum values as strings; macro codegen returns typed Haxe `enum` values

### Tables

A record with a `key` field is a row type, and an array of it is a **table**: its rows are found by
their id, and an id used twice is an error.

```
#cards data {
    #category enum(basic, catalog, chaos)
    #card record(key id, name: string, category: category, cost: int @range(0, 3) @unit("energy"),
        ?starter: int @default(0) @says("copies in the starting deck"), ?requires: ref card[])

    @says("every card a meeting can deal")
    all: card[] [
        { id: agree, name: "Agree in principle", category: basic, cost: 1, starter: 5 }
        @by(claude) { id: nod-along, name: "Nod along", category: basic, cost: 1, requires: [agree] }
        { id: "1-on-1", name: "One on one", category: catalog, cost: 2 }
    ]
}
```

- `key id` is a string field every row has (`key id: string` says the same). A record has one key at most.
- An id is a bare word (`agree`, `nod-along`), or a quoted string for one a word cannot be (`"1-on-1"`).
- A field named `key` is still a field: `key: string`.

### Refs

`ref <record>` holds the id of a row of a keyed record: `?requires: ref card[]`, `tier: ref tier`. Every
ref is checked once the whole block is read, so a row may name one written after it; a ref to an id no
table of that record has, or to a record with no key, is an error. A record may have more than one table,
and a ref names a row of any of them, but of one only: an id that two tables of the record both have is an
error for a ref to it. A record may name its own rows.

A table whose record names its own rows is a **tree** (an upgrade or tech tree): `requires` above makes
`all` one, and the DevBridge gives its edges (see below).

### Annotations

`@name` or `@name(value, …)` after a record field's type, before a field of the block (`@range(1, 10)
handSize: 5`) or a pick, or before a row of a table. Arguments are numbers, strings, `true`/`false`, or
bare words (read as strings). The parser checks the ones it knows, on a field of the block as on a field of
a record, and keeps every other as it is, for tools to read:

| Annotation | On | Checked |
|------------|----|---------|
| `@range(min, max)` | a number field | every value written is within it |
| `@step(n)` | a number field | above 0 |
| `@default(value)` | an optional field of a record | of the field's type, within its `@range`; a row that leaves the field out gets it |
| `@unit("…")`, `@says("…")` | a field or a pick | one word or string |
| anything else (`@by(claude)`, `@note("…")`) | a field, a pick or a row | kept |

### Picks

A pick says how a table is drawn from:

```
reward: pick(all, weight: weight, draws: 3)                 // each row as often as its weight; 3 different rows a draw
loot: pick(drops, chance: chance, otherwise: nothing)      // each row at its chance, the otherwise row with the rest
relic: pick(relics, weight: tier.weight, repeats: true)    // the weight of the tier row each relic links to
```

- `weight: <column>` or `chance: <column>`, a number column of the table's rows, or `<ref>.<column>` of the rows a ref field links to (in whichever table of their record each is).
- `draws: n` (1 when not given) is how many rows one draw takes; `repeats: true` lets a draw hold a row twice.
- `otherwise: <id>` (with `chance:`) is the row that takes what the other chances leave; without one, the leftover chance is nothing.
- Checked when the block is read: the table exists and has a key, the column is a number, chances add up to 1 at most.

By weight a weight of 0 or less never comes up. Without repeats, a row drawn is out of the pool for the rest
of the draw. The seeded random `bh.multianim.data.DataRandom` is Mulberry32: the same numbers on every target,
and the same as the usual JavaScript `mulberry32`, so the same seed draws the same rows.

### Tables and picks at runtime

`@:data` makes a table a `bh.multianim.data.DataTable<Row>` and a pick a `bh.multianim.data.DataPick<Row>`,
with a class of each keyed record's ids as constants, so code that names a row the file does not have does
not compile:

```haxe
final cards = screen.cards;                          // @:data("res/cards.manim", "cards")
final agree = cards.all.get(CardsCardId.Agree);      // "agree"; CardsCardId.Id1On1 is "1-on-1"
trace(agree.cost, cards.all.length, cards.all.ids());
final offer = cards.reward.draw(new DataRandom(seed).float);   // 3 rows, the same for the same seed
final one = cards.reward.pick();                                // Math.random when no random is given
trace(cards.reward.odds().chances.get("agree"));                // each row's chance of being picked
```

The ids class holds the ids of every table of the record, named by their letters and digits (`"very rare!"`
is `VeryRare`). A second `@:data` of a block of the same name in the same package (with `mergeTypes`)
shares the class when the ids are the same, and does not compile when they are not.

`getData` gives the same with `Dynamic` rows: `data.all.get("agree").category` is `"basic"`.

### The game's data over the DevBridge

Every `DataTable` and `DataPick` made, by `@:data` or `getData`, lists itself in
`bh.multianim.data.DataRegistry` with its .manim file, block and line. A table the game builds in its own
code is registered by hand, and its place is the registering call:

```haxe
DataRegistry.registerTable("AllCards", () -> [for (c in Cards.ALL) {id: c.id, name: c.name, cost: c.cost}]);
```

The DevBridge answers `data_list`, `data_get` and `data_pick` from it (see `docs/devbridge.md`), so a tool
reads what the game has, from a .manim file or from code, and where each is.

---

## Pixels

Draws pixel-perfect primitives.

```
pixels (
    pixel 5,5, #f00
    line 0,0, 10,10, #fff
    rect 2,2, 8,8, #0ff
    filledRect 3,3, 6,6, #ff0
) {
    scale: 8
    pos: 200, 80
}
```

---

## Graphics

Creates vector graphics using Heaps h2d.Graphics.

```
graphics (
    rect(#ff0000, filled, 100, 50);
    circle(#00ff00, 2, 30):120,25
    ellipse(#0000ff, filled, 80, 40):200,25
    arc(#ffff00, 1.5, 40, 0, 180):300,50
    line(#ff00ff, 2, 0, 0, 100, 50):400,50
    roundrect(#ff8800, filled, 80, 50, 10):50,120
    polygon(#8800ff, filled, 0,0, 40,0, 40,40, 0,40):150,120
)
```

**Elements:**
* `rect(color, style, width, height)`
* `circle(color, style, radius)`
* `ellipse(color, style, rx, ry)`: centred on its position, as `circle` is, `rx` and `ry` its two radii (the example's is 160×80)
* `arc(color, style, radius, startAngle, arcAngle)`
* `line(color, lineWidth, x1, y1, x2, y2)`
* `roundrect(color, style, width, height, radius)`
* `polygon(color, style, x1, y1, x2, y2, ...)`

**Style:** `filled` or line width number

### A rough or furry edge

Any shape takes `edge:` as its last argument, so a hand-drawn or furry look follows the shape's size
parameters instead of being jittered point by point:

```
graphics (
    rect(#C04040, filled, $w, 24, edge: rough(1.5, 4, seed: 3)):0,0
    roundrect(#40A040, filled, 40, 24, 6, edge: fringe(3, 4)):50,0
    circle(#E0A020, filled, 12, edge: rough(1, 3) fringe(2, 3)):110,12
    line(#F0F0F0, 2, 0, 0, 60, 0, edge: fringe(3, 4)):0,40
)
```

* `rough(amount, step[, seed: n])`: a point every `step` pixels along the outline (from each side's
  start, corners included), each moved up to `amount` pixels across the outline. A filled shape stays
  filled to its moved outline, an outlined one is stroked along it. For a filled shape keep `amount`
  below half the `step`, and below the radius of a curve (a small circle, a round rectangle's
  corners): past that two neighbouring points can cross, the moved outline crosses itself and the
  fill leaves holes where it does. An outline is only drawn jagged then, not wrong.
* `fringe(length, step[, seed: n])`: tufts, small triangles up to `length` pixels long, every `step`
  pixels along the outline, pointing outward, in the shape's colour; on an outlined shape they reach
  `length` past the stroke's edge. On a `line` they alternate between its two sides. An `arc` is
  edged along all it draws, its two radii too.
* Both together: `edge: rough(1, 4) fringe(3, 4)`, in either order. The fringe follows the moved
  outline.

The `seed` (default 0; `rough(1, 4, 7)` works too) chooses the wobble: the same seed draws the same
edge every time, and two shapes with different seeds look different. Every value can be a `$param`;
`setParameter` redraws the shape. A step at or below 0 is a parse error when written, a
`BuilderError` (`graphics_edge`) when it comes from a parameter. For a sketchy double line, draw the
shape twice with two seeds.

---

## Particles

Particle systems for visual effects like fire, smoke, explosions, and magic effects. **Quick lookup: [manim-reference.md](manim-reference.md#particles).**

### Angle Units

All angle properties accept unit suffixes and direction constants:

```
gravityAngle: 90deg           // explicit degrees
gravityAngle: 1.57rad         // radians
gravityAngle: 0.25turn        // turns (1 turn = 360°)
gravityAngle: down            // direction constant (90°)
gravityAngle: down + 10deg    // direction with offset
gravityAngle: 90              // bare number = degrees (backward compat)
```

Direction constants: `right` (0°), `down` (90°), `left` (180°), `up` (270°).

Angle units also work in graphics `arc()`, `dropShadow` filter angle, and path `turn()`/`arc()`/`spiral()`.

### Basic Syntax

```
#effectName particles {
    count: 100
    emit: cone(dist: 50, angle: up, angleSpread: 30deg)
    tiles: file("particle.png")
    loop: true
    maxLife: 2.0
    speed: 50
}
```

### Emission and Tiles

Neither is required.

| Property | Description |
|----------|-------------|
| `emit` | Emission mode (see Emission Modes below); `point(dist: 0)` (at the emitter) when absent |
| `tiles` | Particle tile source(s); none when absent, so give `tiles:` or an `animFile:` |

### Core Properties

| Property | Type | Default | Description |
|----------|------|---------|-------------|
| `count` | int | 100 | Maximum particles alive at once |
| `loop` | bool | true | Continuously emit particles |
| `maxLife` | float | 1.0 | Particle lifetime in seconds |
| `lifeRandom` (`lifeRand`) | float | 0 | Random lifetime variation (0-1) |
| `relative` | bool | true | Particles move relative to emitter (vs world space) |

### Movement Properties

| Property | Type | Default | Description |
|----------|------|---------|-------------|
| `speed` | float | 50 | Initial particle velocity |
| `speedRandom` (`speedRand`) | float | 0 | Random speed variation (0-1) |
| `speedIncrease` (`speedIncr`, `acceleration`) | float | 0 | Speed change over time (-1 to 1) |
| `gravity` | float | 0 | Gravity strength |
| `gravityAngle` | angle | down | Gravity direction (angle with units/constants) |

### Size Properties

| Property | Type | Default | Description |
|----------|------|---------|-------------|
| `size` | float | 1.0 | Initial particle scale |
| `sizeRandom` (`sizeRand`) | float | 0 | Random size variation (0-1) |

### Rotation Properties

| Property | Type | Default | Description |
|----------|------|---------|-------------|
| `rotationInitial` (`rotInitial`) | angle | 0 | Initial rotation range |
| `rotationSpeed` (`rotSpeed`) | angle | 0 | Rotation speed (angle/sec) |
| `rotationSpeedRandom` (`rotSpeedRand`) | angle | 0 | Random rotation speed variation |
| `rotateAuto` (`autoRotate`) | bool | false | Auto-rotate to match velocity direction |

### Fade Properties

| Property | Type | Default | Description |
|----------|------|---------|-------------|
| `fadeIn` | float | 0.2 | Fade-in time (0-1 normalized) |
| `fadeOut` | float | 0.8 | Fade-out start time (0-1 normalized) |
| `fadePower` | float | 1.0 | Fade curve exponent |

### Emission Properties

| Property | Type | Default | Description |
|----------|------|---------|-------------|
| `emitSync` | float | 0 | Synchronization (0=spread, 1=burst) |
| `emitDelay` (`delay`) | float | 0 | Fixed delay before emission |

### Rendering Properties

| Property | Type | Default | Description |
|----------|------|---------|-------------|
| `blendMode` | enum | alpha | `alpha`, `add`, `multiply`, etc. Each group of a shared container draws in its own. Art keyed from a black background (the Kenney Particle Pack's) is made for `add`: drawn `alpha` its faint parts are dark and nearly see-through |
| `animationRepeat` (`animRepeat`) | float | 1 | Animation loops (0=random frame) |

### Emission Modes

**Positional syntax** (backward compatible):
```
emit: point(distance, distanceRandom)
emit: cone(distance, distanceRandom, angle, angleRandom)
emit: box(width, height, angle, angleRandom)
emit: circle(radius, radiusRandom, angle, angleRandom)
emit: path(pathName)
emit: path(pathName, tangent)
```

**Named parameter syntax** (preferred):
```
emit: point(dist: 20)
emit: cone(dist: 50, distRand: 10, angle: up, angleSpread: 30deg)
emit: box(w: 200, h: 10, center: true, angle: down, angleSpread: 10deg)
emit: circle(r: 50, rRand: 10, angle: 0deg, angleSpread: 180deg)
```

Named params: `dist`/`distance`, `distRand`, `angle`, `angleSpread`/`angleRand`, `w`/`width`, `h`/`height`, `r`/`radius`, `rRand`, `center`/`centered`.

`box(center: true)` spawns in `(-w/2..w/2, -h/2..h/2)` instead of `(0..w, 0..h)`.

**Examples:**
```
// Cone upward with 30° spread (named params)
emit: cone(dist: 0, distRand: 10, angle: up, angleSpread: 30deg)

// Box area with centered downward emission
emit: box(w: 200, h: 10, center: true, angle: down, angleSpread: 10deg)

// Emit along a named path
emit: path(myBezierPath)

// Emit along path with velocity following tangent
emit: path(myBezierPath, tangent)
```

### Color

**Color stops** (preferred syntax):
```
colorStops: 0.0 #FF4400, 0.5 #FFAA00 easeInQuad, 1.0 #FFFF88
```

Each stop is `rate color [curve]`. The curve specifies interpolation from this stop to the next (default: linear). Curve can be an inline easing name or a named curve from `curves{}`.

**Examples:**
```
// Simple two-color gradient
colorStops: 0.0 #FF0000, 1.0 #0000FF

// Fire gradient with easing
colorStops: 0.0 #FF4400, 0.5 #FFAA00 easeInQuad, 1.0 #FFFF88

// Using named colors
colorStops: 0.0 red, 0.3 yellow easeOutCubic, 1.0 transparent
```

### Force Fields

Apply physics forces to particles. Multiple force fields can be combined.

```
forceFields: [force1, force2, ...]
```

**Force Types:**

| Force | Syntax | Description |
|-------|--------|-------------|
| Attractor | `attractor(x, y, strength, radius)` | Pulls particles toward point |
| Repulsor | `repulsor(x, y, strength, radius)` | Pushes particles from point |
| Vortex | `vortex(x, y, strength, radius)` | Spins particles around point |
| Wind | `wind(vx, vy)` | Constant directional force |
| Turbulence | `turbulence(strength, scale, speed)` | Noise-based displacement |
| PathGuide | `pathguide(pathName, attractStrength, flowStrength, radius)` | Attracts particles toward a named path and nudges them along its direction |

**Examples:**
```
// Swirling vortex with center attractor
forceFields: [vortex(0, 0, 200, 200), attractor(0, 0, 50, 180)]

// Rising smoke with wind and turbulence
forceFields: [turbulence(20, 0.015, 1.0), wind(15, 0)]

// Plasma with repulsor
forceFields: [repulsor(0, 0, 100, 120), turbulence(15, 0.02, 2.0)]

// Magical stream along a path — particles attracted to path and pushed along it
forceFields: [pathguide(myBezierPath, 80, 120, 50)]
```

### Curves

Define how values change over particle lifetime using named curves or inline easing functions.

| Property | Description |
|----------|-------------|
| `sizeCurve` | Size multiplier over lifetime |
| `velocityCurve` | Velocity multiplier over lifetime |

**Syntax:**
```
sizeCurve: curveName
velocityCurve: easeOutQuad
```

References a named curve from a `curves{}` block, or uses an inline easing name (e.g. `linear`, `easeInQuad`, `easeOutCubic`).

**Examples:**
```
// Reference a named curve
sizeCurve: mySizeCurve

// Use inline easing
velocityCurve: easeOutQuad
sizeCurve: easeInOutCubic
```

### Bounds

**Combined syntax** (preferred):
```
bounds: mode, box(x, y, w, h), line(x1, y1, x2, y2)
```

Mode: `none`, `kill`, `bounce(damping)`, `wrap`. Box and line shapes are optional, comma-separated. Multiple `line()` entries allowed.

Box supports named params: `box(x: -50, y: -50, w: 250, h: 250)`.

**Examples:**
```
// Kill at bounds
bounds: kill, box(x: 0, y: 0, w: 800, h: 600)

// Bounce with energy loss and line wall
bounds: bounce(0.6), box(x: -50, y: -50, w: 250, h: 250), line(0, 0, 100, 0)

// Wrap around (for rain, etc.)
bounds: wrap, box(0, 0, 500, 400)
```

**Line bounds:** The "out" side is the left side of the direction from (x1,y1) to (x2,y2).

### Rotation: Forward Angle

| Property | Type | Default | Description |
|----------|------|---------|-------------|
| `forwardAngle` | angle | right | Forward direction (angle with units/constants) |

When `autoRotate: true` is set, `forwardAngle` defines which direction the sprite "faces" by default. Example: `forwardAngle: down` for sprites that face downward.

### Path Emission

Emit particles along named paths defined in a `paths{}` block.

```
emit: path(myPathName)
emit: path(myPathName, tangent)
```

With `tangent`, particle initial velocity follows the path tangent direction at the spawn point.

### AnimatedPath Integration

| Property | Type | Description |
|----------|------|-------------|
| `attachTo` | string | Emitter position tracks a named animated path |
| `spawnCurve` | curve ref | Modulate emission rate over attached path's lifetime |

**Runtime API:** `group.emitBurst(count)` forces N particles immediately. A group with particles of its own (`count > 0`) that has not been drawn yet starts with them first, so a burst (or a sub-emitter) before its first frame adds to its own particles rather than replacing them. `group.emitFilter = (x, y) -> Bool` filters particles by world-space spawn position (return `false` to discard).

**A tint per burst or per group:** `group.emitBurstAt(x, y, vx, vy, count, 0xRRGGBB)` (and `emitBurst(count, tint)`) colours that burst's particles, and `group.tint = 0xRRGGBB` every particle born from then on (null, the default, is none; a burst's own tint wins; particles already alive keep theirs). The tint is multiplied into the group's `colorStops`, or is the colour when the group has none, so one `sparks` group written in white and greys is drawn in every brick's own colour. A sub-emitter's particles are born in their parent's tint.

**`particles.worldAnchor:Null<h2d.Object>`** — designated world-space anchor for non-relative groups. When set on a `Particles` container, groups with `relative: false` bake their emit positions/velocity/scale/rotation into `worldAnchor`'s local frame (instead of full scene-space) and render through `worldAnchor`'s transform. Use case: a per-shot trail emitter parented to a moving sprite — set `worldAnchor` to the scene's world-root (the object below the camera), and trail particles will stay glued to the world points where they were emitted instead of sliding against the world during camera pan/zoom. Null (default) preserves legacy screen-space baking. No DSL surface — set in runtime code:
```haxe
trailEmitter = createTrackedParticles(visuals.trailParticles);
trailEmitter.worldAnchor = worldRoot;
```

### AnimSM Tile Source

Use state animation frames as particle tile source, with lifetime-driven and event-driven state transitions.

| Property | Type | Description |
|----------|------|-------------|
| `animFile` | string | Path to .anim file |
| `animSelector` | key => value | AnimSM state selector |
| `rate: anim("name")` | rate action | Set animation state at lifetime rate (0.0-1.0) |
| `onBounce: anim("name")` | event | Override animation on bounce collision |
| `onDeath: anim("name")` | event | Override animation on death |

**Example:**
```
#sparks particles {
    emit: point(dist: 0, distRand: 10)
    tiles: file("fallback.png")
    animFile: "spark.anim"
    animSelector: type => fire
    0.0: anim("birth")
    0.5: anim("midlife")
    0.8: anim("dying")
    onBounce: anim("impact")
}
```

### Sub-Emitters

Particles can spawn other particle groups on lifecycle events.

```
subEmitters: [
    {
        groupId: "sparkGroup",
        trigger: ondeath,
        probability: 0.8,
        inheritVelocity: 0.5,
        offsetX: 10,
        offsetY: 0
    }
]
```

**Sub-emitter properties:**

| Property | Type | Default | Description |
|----------|------|---------|-------------|
| `groupId` | string | — | Name of the particle group to spawn |
| `trigger` | enum | — | `onbirth`, `ondeath`, `oncollision`, `oninterval(seconds)` |
| `probability` | float | 1.0 | Chance of spawning (0-1) |
| `burstCount` | int | 1 | Particles spawned each time it fires |
| `inheritVelocity` | float | — | Fraction of parent velocity inherited |
| `offsetX` | float | — | Horizontal offset from parent |
| `offsetY` | float | — | Vertical offset from parent |

### Shutdown

Graceful particle stop for looping emitters. Instead of removing particles instantly, `shutdown()` winds them down over a configurable duration.

```
#beam particles {
    count: 50
    loop: true
    maxLife: 0.5
    tiles: file("spark.png")
    shutdown: {
        duration: 0.8
        curve: easeOutQuad
        alphaCurve: easeInQuad
        sizeCurve: linear
    }
}
```

**Shutdown properties:**

| Property | Type | Description |
|----------|------|-------------|
| `duration` | float | Default shutdown duration in seconds |
| `curve` | curve ref | Count curve — shapes how particle density decreases |
| `alphaCurve` | curve ref | Global alpha multiplier during shutdown |
| `sizeCurve` | curve ref | Global size multiplier during shutdown |
| `speedCurve` | curve ref | Global speed multiplier during shutdown |

**Curve convention:** All curves use progress semantics: `multiplier = 1.0 - curve(t)` where `t` is 0..1 over the shutdown duration. Standard easings work intuitively — `easeOutQuad` means fast initial die-off, `easeInQuad` means slow start then rapid end.

**How it works:** When `shutdown()` is called, particles that reach end-of-life are selectively not recycled based on the count curve. The density decreases following the curve shape. Alpha/size/speed multipliers are applied globally to all live particles. After the curve duration, remaining particles enter natural die-off (up to `maxLife` more seconds). The existing `onEnd()` callback fires when the last particle dies.

**Runtime API:**
```haxe
// Create and use particles
var sparks = builder.createParticles("beam");
layer.addChild(sparks);

// Later, graceful shutdown (uses .manim configured duration/curves)
sparks.shutdown();

// Override duration at call time
sparks.shutdown(0.5);

// Per-group control
var group = sparks.getGroup("beam");
group.shutdown(1.0, myCustomCurve);

// Query state
group.isShuttingDown();  // Bool
group.getShutdownRate(); // 0..1 progress

// Set curves via API before calling shutdown()
group.shutdownAlphaCurve = myCurve;
```

**Notes:**
- No-op on non-looping groups, except that it marks a burst-driven (`count: 0`) group done so its container can end
- `emitBurstAt()` still works during shutdown (for manual one-shot effects)
- Default `onEnd()` is `this.remove()` — no change needed. It fires once, when the last particle dies
- A container whose groups are all burst-driven (`count: 0`, fed by `emitBurst`/`emitBurstAt`) does not end when a burst dies out — it is idle until the next burst, so one container can serve every shot without overriding `onEnd`. `shutdown()` lets it end once its last particle dies

### Multiple Tiles

Use multiple tile sources for variety. Particles randomly select from available tiles.

```
tiles: file("spark.png") file("flare.png")
tiles: file("star.png") file("dot.png") file("ring.png")
```

**Note:** Tile images should be similar in size for consistent appearance.

### Complete Examples

**Fire Effect:**
```
#fire particles {
    count: 100
    emit: cone(dist: 0, distRand: 10, angle: up, angleSpread: 30deg)
    maxLife: 2.0
    lifeRand: 0.3
    speed: 80
    speedRand: 0.3
    tiles: file("circle_soft.png")
    loop: true
    size: 0.8
    sizeRand: 0.4
    emitSync: 0.2
    blendMode: add
    fadeIn: 0.1
    fadeOut: 0.6
    fadePower: 1.5
    colorStops: 0.0 #FF4400, 0.4 #FFAA00, 1.0 #FFFF88
    sizeCurve: fireGrowShrink
    forceFields: [turbulence(30, 0.02, 2.0)]
}
```

**Rain Effect:**
```
#rain particles {
    count: 200
    emit: box(w: 500, h: 10, angle: down + 10deg, angleSpread: 5deg)
    maxLife: 1.5
    lifeRand: 0.2
    speed: 400
    speedRand: 0.15
    tiles: file("spark.png")
    loop: true
    size: 0.2
    blendMode: alpha
    fadeIn: 0.1
    fadeOut: 0.9
    colorStops: 0.0 #AACCFF, 1.0 #6688CC
    gravity: 100
    gravityAngle: down
    bounds: wrap, box(x: -50, y: -20, w: 500, h: 370)
    autoRotate: true
}
```

### Using Particles in Haxe

```haxe
// Load and create particles
var builder = MultiAnimBuilder.load(fileContent, loader, "effects.manim");
var particles = builder.createParticles("fire");
scene.addChild(particles);

// Use with updatable placeholder
var ui = MacroUtils.macroBuildWithParameters(builder, "ui", [], []);
var updatable = ui.builderResults.getUpdatable("particlesSlot");
updatable.setObject(particles);
```

---

## Tile Sources

* `sheet(sheet, name)` - from atlas sheet
* `sheet(sheet, name, index)` - from atlas sheet with specific frame index (for multi-frame tiles)
* `file(filename)` - from file
* `$varname` - reference to a tile source variable (e.g., `$bitmap` from stateanim/tiles iterators)
* `generated(cross(width, height, color[, thickness]))` - generated cross (thickness default: 1)
* `generated(color(width, height, color))` - solid color
* `generated(colorWithText(width, height, color, text, textColor, font))` - solid color with text
* `generated(autotile("name", index))` - resolved tile of an autotile definition (after mapping / fallback), any source
  - Index range: 0-12 for cross, 0-46 for blob47, 0-15 for corner (corner 0 is transparent unless the source provides it)
* `generated(autotileRegionSheet("name", scale, "font", fontColor))` - visualization of an autotile's image region with numbered grid
  - Displays the region of a `file:` autotile with each tile's source index (the numbers `mapping:` targets) overlaid
  - `scale` - scale factor for tiles (font remains at original size for readability)
  - Requires a `file:` source (whole image when no `region:` is set)

### Tile Source Modifiers

Any tile source can be wrapped with a pivot modifier to set the tile's origin point:

* `center(source)` - set tile pivot to center (0.5, 0.5). Shorthand for `pivot(0.5, 0.5, source)`
* `pivot(x, y, source)` - set tile pivot point using ratio coordinates (0.0–1.0)

Examples:
```
bitmap(center(file("circle.png"))): 100, 100           // centered on position
bitmap(pivot(0.5, 1.0, file("arrow.png"))): 100, 100   // bottom-center pivot
tiles: center(file("spark.png"))                        // centered particle tile
tiles: pivot(0.0, 0.5, sheet("fx", "beam"))             // left-center pivot
```

When used inside `bitmap()`, the pivot overrides the bitmap's own alignment parameters (center, left, right, top, bottom).

---

## Updatable Elements

Mark elements as `(updatable)` to enable updating from code:

```
#selectedName(updatable) text(pikzel, callback("selectedName"), 0xffffff12, center, 120): -4,6
#bitmapToUpdate(updatable) bitmap(generated(color(20, 20, red)), left, top):10,80
```

---

## Fonts

A font name is any font the game registered with `FontManager`; the library ships none of its own. The names in these docs (`dd`, `m6x11`, `f3x5`, ...) are fonts the examples' games register.

---

## Debug Tracing

Debug traces are included with `-D MULTIANIM_DEV` (same flag that enables hot reload and DevBridge).

## Strict Mode

Fail-fast on `.manim`/`.anim` errors — prints a structured error to stderr and exits with code 1 instead of silently storing errors. Useful for CI pipelines and AI agent workflows.

```hxml
-D MULTIANIM_STRICT
```

Error output format:
```
=== MANIM STRICT ERROR ===
context: screen "myScreen"
file: res/ui/menu.manim
line: 42
col: 15
error: Unknown font "missing"
=== END MANIM STRICT ERROR ===
```

---

## UI Components

UI components are Haxe classes that wrap `.manim` programmables into interactive widgets. Each component requires its `.manim` programmable to follow a specific parameter/element naming contract.

Components are typically created either:
- Directly via static `create()` methods on the component class
- Via `UIScreenBase` helper methods (`addButton`, `addCheckbox`, etc.) which support `.manim` settings overrides

### Settings Convention

`UIScreenBase` helper methods accept a `ResolvedSettings` map (from `.manim` `settings{...}` blocks).

**Setting categories:**
1. **Control settings** — consumed by UIScreen, never forwarded. E.g. `buildName`, `text`, `panelMode`.
2. **Behavioral settings** — set as properties on the created UI object. E.g. `min`, `max`, `step` on slider, `autoOpen` on dropdown.
3. **Pass-through settings** — forwarded as extra parameters to the underlying programmable. Any setting not recognized as control or behavioral is passed through. The programmable must declare a matching parameter; if not, a clear error is thrown listing available parameters.
4. **Prefixed pass-through** — `prefix.paramName` targets a sub-builder in multi-builder components. E.g. `item.fontColor` for dropdown/scrollable list.

**Build name conventions:**
- **Single builder**: `buildName` — overrides the programmable name to build
- **Multiple builders**: `<element>BuildName` — e.g. `radioBuildName`, `radioButtonBuildName`

### Button

**Haxe class:** `UIStandardMultiAnimButton`

**Required `.manim` parameters:**

| Parameter | Type | Description |
|-----------|------|-------------|
| `buttonText` | string | Display text |
| `status` | enum: `normal`, `hover`, `pressed` | Interaction state |
| `disabled` | enum: `true`, `false` | Disabled state |

**Optional `.manim` parameters:**

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `width` | uint | `200` | Button width (ninepatch + text centering) |
| `height` | uint | `30` | Button height (ninepatch) |
| `font` | string | `"dd"` | Font name for button text |
| `fontColor` | int | `0xffffff12` | Text color (ARGB) |

**UIScreenBase settings:**

| Setting | Category | Type | Default | Description |
|---------|----------|------|---------|-------------|
| `buildName` | control | string | `"button"` | Programmable name |
| `text` | control | string | method param | Button text override |
| *any other* | pass-through | — | — | Forwarded to `#button` programmable (e.g. `width`, `height`, `font`, `fontColor`) |

**Events:** `UIClick` for a left press and release on the button (a release over it after a press elsewhere, or another mouse button, is no click); `UIHover(over:Bool)` as the pointer comes over the button and as it leaves (a disabled button says nothing), so a sound or a tooltip needs no code of its own.

```haxe
// Direct
var btn = UIStandardMultiAnimButton.create(builder, "button", "Click Me");

// With extra parameters (width, height, font, fontColor)
var btn = UIStandardMultiAnimButton.create(builder, "button", "Click Me", ["width" => 300, "font" => "m6x11"]);

// Via UIScreenBase (settings: the placeholder's settings, or null)
var btn = addButtonWithSingleBuilder(builder, "button", settings, "Click Me");
// Inside macroBuildWithParameters the settings argument is put in for you:
//   startBtn => addButtonWithSingleBuilder(builder, "button", "Click Me")
var btn = addButton(builder.createElementBuilder("button"), "Click Me", settings);

// Runtime styling — drive a design-specific parameter on a live button.
// Returns false (no-op) when the design has no such parameter; throws for
// the widget-managed status/buttonText/disabled (use setText() / disabled).
btn.setStyleParameter("accent", "silver");
```

**`.manim` settings override example (in parent placeholder):**
```manim
placeholder(generated(cross(300, 40, white)), builderParameter("myBtn")) {
    settings{text=>"Wide Button", width:int=>300, height:int=>40, font=>"m6x11", fontColor:color=>orange}
}
```

### Checkbox

**Haxe class:** `UIStandardMultiCheckbox`

**Required `.manim` parameters:**

| Parameter | Type | Description |
|-----------|------|-------------|
| `status` | enum: `normal`, `hover`, `pressed` | Interaction state |
| `disabled` | enum: `true`, `false` | Disabled state |
| `checked` | enum: `true`, `false` | Checked state |

**UIScreenBase settings:**

| Setting | Category | Type | Default | Description |
|---------|----------|------|---------|-------------|
| `buildName` | control | string | `"checkbox"` | Programmable name |
| `initialValue` | behavioral | bool | `false` | Initial checked state |
| *any other* | pass-through | — | — | Forwarded to checkbox programmable |

**Events:** `UIToggle(checked:Bool)`, on a left press (a radio group's checkboxes say none: the group says `UIChangeItem`)

```haxe
var cb = UIStandardMultiCheckbox.create(builder, "checkbox", true);
var cb = addCheckbox(builder, settings, false);  // in macroBuildWithParameters: addCheckbox(builder, false)
```

### Slider

**Haxe class:** `UIStandardMultiAnimSlider`

**Interfaces:** `UIElement`, `UIElementDisablable`, `StandardUIElementEvents`, `UIElementNumberValue`, `UIElementFloatValue`

**Required `.manim` parameters:**

| Parameter | Type | Description |
|-----------|------|-------------|
| `status` | string: `normal`, `hover`, `pressed` | Interaction state |
| `size` | int | Slider track width in pixels |
| `value` | int | Current value (0-100 internally) |
| `disabled` | string: `true`, `false` | Disabled state |

**Required `.manim` named points:**
- `start` — left edge of the slider track
- `end` — right edge of the slider track

The slider is built when it is made (`create`, `addSlider`): a design without `#start` and `#end`,
or one that refuses an argument, fails there, not at the first frame. A starting value outside the
default 0..100 (given before `min`/`max` are set) is drawn at the end it is past until the first
update draws it in the range set.

**UIScreenBase settings:**

| Setting | Category | Type | Default | Description |
|---------|----------|------|---------|-------------|
| `buildName` | control | string | `"slider"` | Programmable name |
| `size` | control | int | `200` | Track width |
| `initialValue` | behavioral | float | the `initialValue` argument | Starting value, in the slider's `min`..`max` |
| `min` | behavioral | float | `0` | Minimum value of the slider range |
| `max` | behavioral | float | `100` | Maximum value of the slider range |
| `step` | behavioral | float | `0` | Step size for snapping (0 = continuous) |
| `direction` | behavioral | string | `"auto"` | `vertical`, `horizontal`, or `auto`: read from the design's `#start`/`#end` points (vertical when they differ in y and not in x) |
| *any other* | pass-through | — | — | Forwarded to slider programmable |

**Vertical sliders:** a design whose `#start` and `#end` sit one above the other is dragged along y
(`slider.direction`, `SliderDirection.Auto | Horizontal | Vertical`; `slider.isVertical()`), the
value growing from `#start` to `#end` whichever way they lie.

**Events:**
- `UIChangeValue(value:Int)` — integer value (rounded)
- `UIChangeFloatValue(value:Float)` — precise float value

Both are sent only when the value changes: a push where the slider already stands, or a drag that
moves the pointer without moving the value (along the track by less than a step, or across it), says
nothing. A value set from code (`setFloatValue`, `setIntValue`) is where the slider stands from then on.
The `onChange` and `onFloatChange` callbacks follow the same rule.

**Custom range:** The slider maps any external `min`..`max` float range to the internal 0-100 `.manim` grid. For example, setting `min=0, max=1, step=0.1` gives a 0.0–1.0 slider with 0.1 increments, while the `.manim` grid still uses 0-100.

**Incremental updates:** The slider uses incremental build mode — parameters (`status`, `value`, `disabled`) update via `setParameter()` without full rebuild.

```haxe
var slider = UIStandardMultiAnimSlider.create(builder, "slider", 200, 50);
var slider = addSlider(builder, settings, 50);

// Custom range and steps
slider.min = 0;
slider.max = 1;
slider.step = 0.1;

// Float value access
slider.setFloatValue(0.5);
var v:Float = slider.getFloatValue();

// Float callback
slider.onFloatChange = (value:Float, wrapper) -> trace('Value: $value');
```

### Radio Buttons

**Haxe class:** `UIMultiAnimRadioButtons`

**Required `.manim` parameters (container):**

| Parameter | Type | Description |
|-----------|------|-------------|
| `count` | int | Number of radio buttons |

**Required `.manim` placeholder (container):** `checkbox` — indexed placeholder, resolved to individual radio button widgets via callback

**UIScreenBase settings:**

| Setting | Category | Type | Default | Description |
|---------|----------|------|---------|-------------|
| `radioBuildName` | control | string | `"radioButtonsVertical"` / `"radioButtonsHorizontal"` | Container programmable name |
| `radioButtonBuildName` | control | string | `"radio"` | Single radio button programmable name |
| *any other* | pass-through | — | — | Forwarded to radio container programmable |

**Events:** `UIChangeItem(index:Int, items:Array<UIElementListItem>)`

```haxe
var radio = UIMultiAnimRadioButtons.create(builder, "radioButtons", "radio", items, 0);
var radio = addRadio(builder, items, true, 0); // vertical, selected index 0
```

### Progress Bar

**Haxe class:** `UIMultiAnimProgressBar`

**Interfaces:** `UIElement`, `UIElementNumberValue`

A display-only component for health bars, XP bars, loading indicators, etc. The `.manim` definition receives a `value` (0-100) parameter and can use conditionals to change colors at different thresholds.

**Contract.** The programmable is built once, when the bar is made (so a design that refuses an
argument fails at `create`/`addProgressBar`, and `getResult()` is there at once), with `value`
(clamped to 0..100) and any pass-through settings; the widget passes nothing else — a bar's width and height are the design's own (declare `width`/`height`
parameters and pass them as settings if a design is to be sized from the screen). `setIntValue`
changes `value` in place on the built result (`getResult()` stays the same object, `incremental`
true), so a HUD can set it every frame; a design whose `value` the incremental context cannot
follow (an `untracked_param` on the first change, such as an interactive id made from `value`)
is rebuilt whole on every change from then on.

**Required `.manim` parameters:**

| Parameter | Type | Description |
|-----------|------|-------------|
| `value` | 0..100 | Current progress value |

**UIScreenBase settings:**

| Setting | Category | Type | Default | Description |
|---------|----------|------|---------|-------------|
| `buildName` | control | string | `"progressBar"` | Programmable name |
| *any other* | pass-through | — | — | Forwarded to progressBar programmable |

**Events:** `UIChangeValue(value:Int)` — emitted via `syncInitialState` when added to screen

**Example `.manim`:**

```manim
#progressBar programmable(value:0..100=50) {
    bitmap(generated(color(202, 20, #333333))): 0, 0
    @(value => 0..25) bitmap(generated(color($value * 2, 16, #ff4444))): 1, 2
    @(value => 26..60) bitmap(generated(color($value * 2, 16, #ffaa00))): 1, 2
    @(value => 61..100) bitmap(generated(color($value * 2, 16, #44cc44))): 1, 2
    text(dd, $value, white, left): 210, 3
}
```

```haxe
var bar = UIMultiAnimProgressBar.create(builder, "progressBar", 75);
var bar = addProgressBar(builder, settings, 75);

bar.setIntValue(50); // triggers redraw
var v:Int = bar.getIntValue();
```

A bar from an atlas, as the playground's `std.manim` draws it: a track nine-patch and a fill
nine-patch stretched to the value.

```manim
#progressBar programmable(value:0..100=0, width:uint=200, height:uint=12) {
    ninepatch("ui", "Sliderbar_H_3x1", $width, $height, stretch): 0, 0
    @(value > 0) ninepatch("ui", "scrollbar-1", $value * ($width - 4) / 100, $height - 4, stretch): 2, 2
}
```

### Scrollable List

**Haxe class:** `UIMultiAnimScrollableList`

**Required `.manim` parameters (panel):**

| Parameter | Type | Description |
|-----------|------|-------------|
| `width` | int | Panel width |
| `height` | int | Panel height |
| `topClearance` | int | Top margin |

**Required `.manim` placeholder (panel):** `mask` — clipping mask for scroll content

**Required `.manim` named point (panel):** `#scrollbar` (the name the list is given,
`scrollbarInPanelName`), where the scrollbar is placed when the items overflow. The mask and the
point are checked when the list is made: a panel without them fails at once, not when items
first overflow.

**Required `.manim` parameters (item via `UIElementBuilder`):**

| Parameter | Type | Description |
|-----------|------|-------------|
| `itemWidth` | int | Item width |
| `index` | int | Item index |
| `images` | enum: `none`, `tile` (+ any of your own) | Always passed: `tile` when the item has a tile, else `none` |
| `title` | string | Item display text |
| `tile` | tile | Item icon: passed only for an item with a tile, and then required (a design without it is refused, as any argument it has not) |
| `status` | enum: `normal`, `hover`, `pressed`, + custom | Interaction state (initial value from `baseStatus` or `"normal"`) |
| `selected` | enum: `true`, `false` | Selection state |
| `disabled` | enum: `true`, `false` | Disabled state |

**Required `.manim` root setting (item):** `height` — item height in pixels

**Item interactives:** the list finds the item under the mouse by its interactives' ids, so every
`interactive()` in an item has the item's index as its id (`interactive($itemWidth, 20, $index)`).
One with another id (a `"del"` icon) is refused when the items are built; a control of its own in
a row is a separate widget beside the list.

**List item tile sources:** Each `UIElementListItem` can specify a tile via the `tileRef` field using the `TileRef` enum:

```haxe
var items:Array<UIElementListItem> = [
    {name: "Sword", tileRef: TRFile("sword.png")},
    {name: "Shield", tileRef: TRSheet("items", "shield")},
    {name: "Potion", tileRef: TRSheetIndex("items", "potion", 2)},
    {name: "Spacer", tileRef: TRGeneratedRect(16, 16)},
    {name: "Red box", tileRef: TRGeneratedRectColor(16, 16, 0xFF4444)},
    {name: "No icon"},  // tile parameter omitted
];
```

`TileRef` variants: `TRFile`, `TRSheet`, `TRSheetIndex`, `TRGeneratedRect`, `TRGeneratedRectColor`, `TRTile` (pass pre-loaded `h2d.Tile`).

The legacy `tileName` field (plain string file path) is still supported for backwards compatibility; `tileRef` is the preferred API for new code.

**Custom item parameters:** `UIElementListItem.params` passes arbitrary parameters to the item `.manim` template. The item programmable must declare matching parameters:

```haxe
var items:Array<UIElementListItem> = [
    {name: "Solar Power", params: ["cost" => "5cr/yr", "years" => "3", "desc" => "Clean energy"]},
    {name: "Wind Farm", params: ["cost" => "3cr/yr", "years" => "2", "desc" => "Turbines"]},
];
```

**Per-item base status:** `UIElementListItem.baseStatus` sets the resting visual state. Items return to this status after hover/press ends (instead of always `"normal"`). Also used as the initial `status` parameter in `buildItem()`:

```haxe
var items:Array<UIElementListItem> = [
    {name: "Active project", baseStatus: "active"},
    {name: "Completed", baseStatus: "completed"},
    {name: "Normal item"},  // defaults to "normal"
];
```

**Required `.manim` parameters (scrollbar):**

| Parameter | Type | Description |
|-----------|------|-------------|
| `panelHeight` | string | Visible panel height |
| `scrollableHeight` | string | Total scrollable content height |
| `scrollPosition` | string | Current scroll position |

**Optional `.manim` root setting (scrollbar):** `scrollSpeed` — pixels per second (default: 100)

A scrollbar programmable with only these shows where the list is. One that also declares a
`status` parameter and a `#thumb` element is dragged (see [Scrollbar](#scrollbar) below): the list
makes a `UIMultiAnimScrollbar` for it (`list.scrollbarWidget`), routes the mouse over the bar to
it, and keeps its thumb in step with wheel and key scrolling. Either kind is chosen by its
`scrollbarBuildName` / `scrollbar.*` settings as before. The `scrollbar.*` prefixed settings
reach the scrollbar programmable as extra parameters; the list's bare `font`/`fontColor`, forwarded to its other sub-builders, are not (write `scrollbar.font` to pass one).

**UIScreenBase settings:**

| Setting | Category | Type | Default | Description |
|---------|----------|------|---------|-------------|
| `panelBuildName` | control | string | method param | Panel programmable name |
| `itemBuildName` | control | string | method param | Item programmable name |
| `scrollbarBuildName` | control | string | method param | Scrollbar programmable name |
| `scrollbarInPanelName` | control | string | `"scrollbar"` | Named element in panel for scrollbar placement |
| `width` | control | int | `100` | Panel width |
| `height` | control | int | `100` | Panel height (acts as max height when `panelMode` is `scalable`) |
| `topClearance` | control | int | `0` | Top margin |
| `panelMode` | control | string | `"scrollable"` | `"scrollable"` for fixed height with scrollbar, `"scalable"` for auto-sizing to content |
| `scrollSpeed` | behavioral | float | from `.manim` or `100` | Scroll speed override (pixels/sec) |
| `doubleClickThreshold` | behavioral | float | `0.3` | Double-click detection window (seconds) |
| `wheelScrollMultiplier` | behavioral | float | `10` | Mouse wheel scroll sensitivity |
| `clickMode` | behavioral | string | `"double"` | `"single"` for single-click action, `"double"` for double-click action |
| `font` | multi-forward | string | item default | Font name — forwarded to item builder (`item.font`, when given, wins) |
| `fontColor` | multi-forward | int/color | item default | Text color — forwarded to item builder (`item.fontColor`, when given, wins) |
| `item.*` | prefixed pass-through | — | — | Forwarded to item sub-builder (e.g. `item.fontColor`) |
| `scrollbar.*` | prefixed pass-through | — | — | Forwarded to scrollbar sub-builder |
| *any other* | pass-through | — | — | Forwarded to panel (main) programmable, which must declare it |

**Events:** `UIChangeItem(index, items)`, `UIClickItem(index, items)` (single-click mode), `UIDoubleClickItem(index, items)` (double-click mode). Only an item inside the list's view is hovered or chosen. A dropdown's list says none of these to the screen (`pushesScreenEvents = false`): the dropdown says the choice.

**Callbacks:** `onItemChanged`, `onItemClicked` (single-click mode), `onItemDoubleClicked` (double-click mode)

```haxe
var list = UIMultiAnimScrollableList.create(panelBuilder, itemBuilder,
    scrollbarBuilder, "scrollbar", 200, 300, items, 0, 0);

// With settings overrides
var list = addScrollableList(panelBuilder, itemBuilder, scrollbarBuilder,
    "scrollbar", items, settings, 0, 200, 300);

// Configurable after creation
list.scrollSpeedOverride = 150.0;
list.doubleClickThreshold = 0.5;
list.wheelScrollMultiplier = 20;
list.clickMode = SingleClick; // single-click fires UIClickItem

// Replace items at runtime. The list keeps its own copy of what it was made with (list.items);
// a dropdown's items are its list's, so setItems on a dropdown's list changes what it shows
list.setItems(newItems, 0); // replaces content, selects first item
list.setItems(newItems, 0, true); // preserveScroll: keep current scroll position

// Programmatic scroll
list.scrollToIndex(5); // scrolls to make item 5 visible
list.scrollToAndSelect(5); // scroll + select in one call

// Disabled state — dims list (alpha 0.5), blocks interaction, shows selected in disabled variant
list.disabled = true;
```

**Performance:** The scrollbar is built with incremental mode. On scroll events (wheel, keyboard), only the `scrollPosition` parameter is updated via `setParameter()` instead of rebuilding the entire scrollbar visual. Full scrollbar rebuilds only happen when the item list changes (via `buildItems()` or `setItems()`).

### Scrollbar

**Haxe class:** `UIMultiAnimScrollbar`

**Interfaces:** `UIElement`, `UIElementDisablable`, `StandardUIElementEvents`, `UIElementNumberValue`, `UIElementCursor`

A scrollbar that is dragged: a track, a thumb with `status` normal/hover/pressed and `disabled`,
optional arrow regions, clicked on the track to page, vertical or horizontal. On its own
(`addScrollbar`, `UIMultiAnimScrollbar.create`) or inside a scrollable list and so a dropdown's
panel, which use one when their scrollbar programmable fits this contract
(`UIMultiAnimScrollbar.fits(builder, name)`).

**Required `.manim` parameters:**

| Parameter | Type | Description |
|-----------|------|-------------|
| `status` | enum: `normal`, `hover`, `pressed` | The thumb's state (hover over the thumb, pressed while dragged) |
| `panelHeight` | uint | The visible length along the bar, whichever way it runs (the names of the position-only contract) |
| `scrollableHeight` | uint | The content's length |
| `scrollPosition` | uint | Where the content is scrolled to, 0 … `scrollableHeight - panelHeight` |
| `disabled` | bool (optional) | Passed when declared |
| `direction` | enum: `vertical`, `horizontal` (optional) | Passed when declared, for art that draws both ways |

**Required `.manim` named elements:** `#thumb` — what is dragged; its bounds on screen are hit-tested, so the art decides its size and the design places it (`$scrollPosition * …`). **Optional:** `#track` (where the thumb travels; the whole bar when absent), `#up` / `#down` (arrow regions: a click steps by `arrowStep`).

**Optional `.manim` root settings:** `arrowStep` (content pixels an arrow click or a wheel notch scrolls, default 20), `scrollSpeed` (a list's keys).

A drag reads the thumb's and the track's bounds on screen, so any art and any scale work: one
pixel of drag moves the content by `(scrollable - panel) / (track - thumb)` pixels. A click on the
track beyond the thumb pages by `panelHeight`.

**UIScreenBase settings (`addScrollbar(builder, settings, panelLength, scrollableLength, position)`):**

| Setting | Category | Type | Default | Description |
|---------|----------|------|---------|-------------|
| `buildName` | control | string | `"scrollbar"` | Programmable name |
| `direction` | control | string | `"vertical"` | `vertical` or `horizontal` (reads y or x) |
| `arrowStep` | behavioral | int | from `.manim` or `20` | Arrow and wheel step |
| *any other* | pass-through | — | — | Forwarded to the scrollbar programmable |

**Events:** `UIChangeValue(position:Int)` after a drag, a page or an arrow step; `onChange(position)` callback likewise. `position =` from code moves the thumb and tells nobody. A list's own scrollbar says no `UIChangeValue` to the screen (`pushesScreenEvents = false`): it scrolls the list.

**API:** `position`, `maxPosition()`, `setRange(panelLength, scrollableLength)` (the position kept where it still fits), `scrollBy(delta)`, `isDragging`, `disabled`, `result` (the built programmable).

```manim
#scrollbar programmable(status:[normal,hover,pressed]=normal, disabled:bool=false,
    panelHeight:uint=100, scrollableHeight:uint=200, scrollPosition:uint=0) {
    #track ninepatch("ui", "scrollbar-track", 8, $panelHeight, stretch): 0, 0
    @(status=>normal)  #thumb ninepatch("ui", "scrollbar-thumb", 8, $panelHeight * $panelHeight / $scrollableHeight, stretch): 0, $scrollPosition * $panelHeight / $scrollableHeight
    @(status=>hover)   #thumb ninepatch("ui", "scrollbar-thumb-hover", 8, $panelHeight * $panelHeight / $scrollableHeight, stretch): 0, $scrollPosition * $panelHeight / $scrollableHeight
    @(status=>pressed) #thumb ninepatch("ui", "scrollbar-thumb-pressed", 8, $panelHeight * $panelHeight / $scrollableHeight, stretch): 0, $scrollPosition * $panelHeight / $scrollableHeight
    settings { scrollSpeed:float => 250, arrowStep:int => 20 }
}
```

```haxe
var bar = UIMultiAnimScrollbar.create(builder, "scrollbar", 300, 1200, 0, Vertical);
bar.onChange = (position) -> content.y = -position;
var bar = addScrollbar(builder, settings, 300, 1200);
```

### Dropdown

**Haxe class:** `UIStandardMultiAnimDropdown`

Combines a closed/open button with a `UIMultiAnimScrollableList` panel. Supports both scrollable (fixed height with scrollbar) and scalable (auto-sizing to content) panel modes via the `panelMode` setting.

**Required `.manim` parameters (dropdown):**

| Parameter | Type | Description |
|-----------|------|-------------|
| `status` | enum: `normal`, `hover`, `pressed` | Interaction state |
| `panel` | enum: `open`, `closed` | Panel visibility state |

**Optional `.manim` parameters (dropdown):**

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `font` | string | `"m6x11"` | Font for the selected item text on the button |
| `fontColor` | int | `0xffffff12` | Color for the selected item text on the button |

**Required `.manim` named elements (dropdown):**
- `panelPoint` — updatable point where the panel is positioned
- `selectedName` — text element showing the currently selected item name (use `$font`/`$fontColor` for customization)

Both are checked when the dropdown is made (`selectedName` is written to only when the choice
changes, so a design without it would otherwise fail on the first choice).

**Optional `.manim` root setting (dropdown):** `transitionTimer` — open/close animation duration (default: 1.0 seconds)

**UIScreenBase settings** (includes all Scrollable List settings, plus):

| Setting | Category | Type | Default | Description |
|---------|----------|------|---------|-------------|
| `dropdownBuildName` | control | string | method param | Dropdown programmable name |
| `autoOpen` | behavioral | bool | `true` | Open on mouse enter |
| `autoCloseOnLeave` | behavioral | bool | `true` | Close on mouse leave |
| `closeOnOutsideClick` | behavioral | bool | `true` | Close when clicking outside |
| `transitionTimer` | behavioral | float | from `.manim` or `1.0` | Open/close animation duration override |
| `font` | multi-forward | string | `"m6x11"` | Font — forwarded to both dropdown button and item builders |
| `fontColor` | multi-forward | color/int | `0xffffff12` | Text color — forwarded to both dropdown button and item builders |
| `dropdown.*` | prefixed pass-through | — | — | Forwarded to dropdown button sub-builder (e.g. `dropdown.font`) |
| `item.*` | prefixed pass-through | — | — | Forwarded to item sub-builder |
| `scrollbar.*` | prefixed pass-through | — | — | Forwarded to scrollbar sub-builder |
| *any other* | pass-through | — | — | Forwarded to panel (main) programmable |

**Events:** `UIChangeItem(index, items)`; `UIOpen` as the panel starts to open (a click, or the pointer coming with `autoOpen`) and `UIClose` as it starts to close (a click, a choice, the pointer leaving with `autoCloseOnLeave`, a click outside).

```haxe
// Direct with separate builders
var dd = UIStandardMultiAnimDropdown.create(
    builder.createElementBuilder("dropdown"),
    builder.createElementBuilder("list-panel"),
    builder.createElementBuilder("list-item"),
    builder.createElementBuilder("scrollbar"),
    "scrollbar", items);

// Convenience with single builder (uses standard component names as defaults)
var dd = UIStandardMultiAnimDropdown.createWithSingleBuilder(builder, items);

// Configurable after creation
dd.autoOpen = false;
dd.transitionTimerOverride = 0.5;
```

### Interactive

**Haxe class:** `UIInteractiveWrapper`

Hit-test regions with optional typed metadata. No `.manim` parameter contract — wraps `MAInteractive` objects directly.

See the [interactive element](#interactive) section for `.manim` syntax.

**Screen integration:**
```haxe
// Add single interactive
var wrapper = addInteractive(maObject, "prefix");

// Add all interactives from a build result
var wrappers = addInteractives(buildResult, "prefix");

// Remove by prefix
removeInteractives("prefix");
```

**Events:** `UIClick`, `UIEntering`, `UILeaving` — check `source` for `UIElementIdentifiable` to get `id` and `metadata`

### Draggable

**Haxe class:** `UIMultiAnimDraggable`

Wraps any `h2d.Object` to make it draggable. No `.manim` parameter contract.

```haxe
var draggable = UIMultiAnimDraggable.create(someObject);
draggable.enabled = false; // disable dragging
```

### Tabs

**Haxe class:** `UIMultiAnimTabs`

Tab bar with per-tab content management. Content is added via `beginTab()`/`endTab()` using normal screen methods.

**Required `.manim` programmables:**

**`#tabBar`** — the tab bar container:

| Parameter | Type | Default | Description |
|-----------|------|---------|-------------|
| `count` | int | — | Number of tabs (set automatically) |
| `panelWidth` | uint | `0` | Panel backing width (0 = no panel) |
| `panelHeight` | uint | `0` | Panel backing height (0 = no panel) |
| `tabButtonHeight` | uint | `30` | Tab button height (forwarded automatically) |
| `spacing` | int | `0` | Horizontal spacing between tab buttons |
| `offset` | int | `8` | Left padding for tab button flow |
| `contentPadTop` | int | `3` | Content area top padding from panel border |
| `contentPadLeft` | int | `8` | Content area left padding from panel border |

Must contain a `repeatable` with `placeholder(...)` using `callback("tabButton", $index)`.
When `panelHeight > 0`, renders a ninepatch panel backing and optionally a `#contentArea point` for relative coordinate mode.

**`#tab`** — individual tab button (used by `UIMultiAnimTabButton`):

| Parameter | Type | Description |
|-----------|------|-------------|
| `status` | enum: `hover`, `pressed`, `normal` | Interaction state |
| `checked` | enum: `true`, `false` | Whether tab is selected |
| `disabled` | enum: `true`, `false` | Disabled state |
| `buttonText` | string | Tab label text |

**UIScreenBase settings:**

| Setting | Category | Type | Default | Description |
|---------|----------|------|---------|-------------|
| `buildName` | control | string | `"tabBar"` | Tab bar programmable name |
| `tabButtonBuildName` | control | string | `"tab"` | Tab button programmable name |
| `tabButton.width` | prefixed | int | — | Tab button width |
| `tabButton.height` | prefixed | int | — | Tab button height |
| `tabButton.font` | prefixed | string | — | Tab button font |
| `tabPanel.width` | prefixed | int | — | Panel ninepatch width (→ `panelWidth`) |
| `tabPanel.height` | prefixed | int | — | Panel ninepatch height (→ `panelHeight`) |
| `tabPanel.contentRoot` | behavioral | string | — | Named element for relative coordinate mode |

**Relative coordinate mode:**

When `tabPanel.contentRoot` is set (e.g. `tabPanel.contentRoot => contentArea`), the named element in the tabBar programmable defines the origin for tab content coordinates. Each tab gets its own `h2d.Layers` child at that position, so screen layers (`BackgroundLayer`, `DefaultLayer`, `ModalLayer`) work within the panel.

Without `tabPanel.contentRoot`, coordinates are absolute (same as screen coordinates).

**Events:** `UIChangeItem(index, items)` — fired on tab switch

```haxe
// Settings with relative mode
// settings{tabPanel.width=>600, tabPanel.height=>200, tabPanel.contentRoot=>contentArea}

tabs = addTabs(builder, settings, items, 0);
addElementWithPos(tabs, 50, 20);

// Absolute mode — coordinates are screen-relative
tabs.beginTab(0);
    addElementWithPos(button, 100, 80);  // 100,80 from screen origin
tabs.endTab();

// Relative mode (with contentRoot) — coordinates are panel-relative
tabs.beginTab(0);
    addElementWithPos(button, 10, 10);   // 10,10 from panel content area
tabs.endTab();
```

**`.manim` settings override example:**
```manim
placeholder(generated(cross(600, 300, white)), builderParameter("myTabs")) {
    settings{tabPanel.width:int=>600, tabPanel.height:int=>200, tabPanel.contentRoot=>contentArea}
}
```

### Text Input

**Haxe class:** `UIMultiAnimTextInput`

A Heaps `h2d.TextInput` inside a `.manim` frame: the programmable draws the frame and its states,
the widget places the text field at the frame's `#textArea` point.

**Required `.manim` parameters:**

| Parameter | Type | Description |
|-----------|------|-------------|
| `status` | enum: `normal`, `hover`, `focused`, `disabled` | Interaction state |
| `placeholder` | bool | Whether the placeholder text shows (the field is empty and not focused) |
| `placeholderText` | string | Only when a `placeholder` setting is given: its text |
| `disabled` | bool | Optional: set when declared |

**Required `.manim` named point:** `textArea` — where the text field sits

**UIScreenBase settings:**

| Setting | Category | Type | Default | Description |
|---------|----------|------|---------|-------------|
| `buildName` | control | string | `"textInput"` | Programmable name |
| `text` | control | string | the `initialText` argument | Starting text |
| `placeholder` | control | string | `""` | Text shown while empty (passed as `placeholderText`) |
| `font` | control | string | `""` | Font of the typed text |
| `fontColor`, `cursorColor`, `selectionColor` | control | color | `0xFFFFFF`, `0xFFFFFF`, `0x3399FF` | Colors of the text, cursor and selection |
| `maxLength` | behavioral | int | `0` (none) | Most characters |
| `multiline`, `readOnly`, `disabled` | behavioral | bool | `false` | |
| `filter` | behavioral | string | `none` | `numeric`, `alphanumeric` or `none` (`input.filter = FCustom(fn)` from code) |
| `inputWidth` | behavioral | int | `0` | Width of the field (0: the text's own) |
| `tabIndex` | behavioral | int | next free | Order in the screen's tab group (`enableTabNavigation()`) |
| *any other* | pass-through | — | — | Forwarded to the programmable |

**Events:** `UITextChange(text)`, `UITextSubmit(text)` (Enter), `UIFocusChange(focused)`; the
`onChange`, `onSubmit` and `onFocusChange` callbacks. `setText`, `getText`, `focus`, `blur`,
`hasFocus`.

```haxe
enableTabNavigation();
final name = addTextInput(builder, settings, "Hero");
final age = addTextInput(builder, settings);  // settings { filter => numeric, maxLength:int => 3 }
```

```manim
#textInput programmable(status:[normal,hover,focused,disabled]=normal, placeholder:bool=true, placeholderText:string="") {
    @(status=>focused) ninepatch("ui", "field_focus", 160, 20): 0, 0
    @else ninepatch("ui", "field", 160, 20): 0, 0
    @(placeholder=>true) text(m6x11, $placeholderText, #888888): 4, 4
    #textArea point: 4, 4
}
```

### Dialogs

A dialog is a screen (`UIScreenBase`) shown over the current ones by `ScreenManager`:
`modalDialog(dialog, caller, "name", ?data)` or `modalDialogWithTransition(dialog, caller, "name",
?data, transition)`. It closes with `setExitCode` from its controller or
`closeDialogWithTransition(?transition)`, and the caller hears `OnDialogResult(name, result)` once
the dialog has closed, so the handler may open the next one.

Behind it the manager draws an overlay, which the dialog's programmable can configure in its
`settings`:

```manim
#confirmDialog programmable(message:string="Are you sure?") {
    settings {
        overlay.color:color => #000000,
        overlay.alpha:float => 0.6,
        overlay.fadeIn:float => 0.2,
        overlay.fadeOut:float => 0.15,
        overlay.blur:float => 2
    }
    ninepatch("ui", "panel", 240, 120): 0, 0
    text(m6x11, $message, white, center, 220): 10, 20
    placeholder(generated(cross(80, 20)), builderParameter("ok")): 30, 80
    placeholder(generated(cross(80, 20)), builderParameter("cancel")): 130, 80
}
```

```haxe
// in the dialog's load(): read the overlay from the .manim
final overlay = parseOverlaySettings(dialog.builderResults.rootSettings);
if (overlay != null) modalOverlayConfig = overlay;
```

Opened over another dialog, the dialog under it leaves the scene and comes back when the top one
closes, with its own overlay and blur again. Code may set `modalOverlayConfig` itself (`{color, alpha, fadeIn, fadeOut, blur}`); the
`.manim` settings read in `load()` win over it.

---

## Programmable Macros (Compile-Time Code Generation)

The library can generate **typed Haxe classes** from `.manim` programmable definitions at compile time. Instead of building UI at runtime with `MultiAnimBuilder.buildWithParameters()`, the macro system generates factory and instance classes with typed `create()` methods and parameter setters — giving you full type safety, IDE autocomplete, and zero parsing overhead.

### Overview: Builder vs Macro

| Approach | When to Use |
|----------|-------------|
| **Builder** (runtime) | Dynamic UIs, hot-reload during development, editor/playground |
| **Macro** (compile-time) | Production code, type-safe APIs, performance-critical UI |

Both approaches render identically — the macro system generates the same h2d tree that the runtime builder would produce.

### Quick Start

**1. Define a programmable in a `.manim` file:**

```
version: 1.0

#myButton programmable(status:[hover, pressed, normal]=normal, buttonText="Click") {
    @(status=>normal)  ninepatch("ui", "button-idle", 200, 30):    0, 0
    @(status=>hover)   ninepatch("ui", "button-hover", 200, 30):   0, 0
    @(status=>pressed) ninepatch("ui", "button-pressed", 200, 30): 0, 0
    text(dd, $buttonText, white, center, 200): 0, 8
}
```

**2. Create a factory class with `@:manim` annotations:**

```haxe
@:build(bh.multianim.ProgrammableCodeGen.buildAll())
class MyUI extends bh.multianim.ProgrammableBuilder {
    @:manim("res/ui/buttons.manim", "myButton")
    public var button;
}
```

**3. Use the generated typed API:**

```haxe
var ui = new MyUI(resourceLoader);

// create() with positional parameters
var btn = ui.button.create();                  // all defaults
var btn2 = ui.button.create("Submit");         // another independent instance

// createFrom() with named parameters via anonymous struct
var btn3 = ui.button.createFrom({buttonText: "OK"});              // only set what you need
var btn4 = ui.button.createFrom({status: MyUI_Button.Hover, buttonText: "Cancel"});

// Type-safe setters for each parameter
btn.setStatus(MyUI_Button.Hover);              // enum constants are generated
btn.setButtonText("Cancel");

// The instance IS an h2d.Object — add directly to the scene
scene.addChild(btn);
scene.addChild(btn2);
```

### How It Works

The `@:build(ProgrammableCodeGen.buildAll())` macro scans the class for `@:manim` fields and generates two classes for each one:

1. **Factory class** (`MyUI_Button`) — extends `ProgrammableBuilder`, lives on the parent field (`ui.button`). Stateless — only holds the resource loader and cached builder. Has `create()` and `createFrom()` methods and static enum constants.

2. **Instance class** (`MyUI_ButtonInstance`) — extends `h2d.Object`, returned by `create()`/`createFrom()`. Holds all element fields, parameter fields, setters, and visibility/expression update logic. Since it extends `h2d.Object`, it can be added directly to the scene graph.

For the example above, the generated API provides:

- **`create([params...])`** — on the factory; positional parameters, builds a new h2d tree and returns a new instance
- **`createFrom({...})`** — on the factory; named parameters via anonymous struct, optional params can be omitted
- **`setStatus(v)`**, **`setButtonText(v)`** — on the instance; typed setters that update visibility and expressions
- **Static enum constants** — `MyUI_Button.Hover`, `MyUI_Button.Pressed`, `MyUI_Button.Normal` (on the factory class). A choice that is no name in Haxe has the parameter's before it: `size:[100, 200]` gives `Size100`, `Size200`

### Parameter Type Mapping

Each `.manim` parameter type maps to a Haxe type in the generated `create()` signature:

| .manim Type | Haxe Type | Generated Constants | Example |
|-------------|-----------|-------------------|---------|
| `[hover, pressed, normal]` | `Int` | `static inline var Hover = 0;` etc. | `setStatus(MyUI_Button.Hover)` |
| `bool` | `Bool` | — | `setVisible(true)` |
| `uint`, `int` | `Int` | — | `setWidth(200)` |
| `float` | `Float` | — | `setOpacity(0.8)` |
| `0..100` (range) | `Int` | — | `setLevel(75)` |
| `flags(8)` | `Int` | — | `setBits(5)` |
| `"text"` (string) | `String` | — | `setLabel("Hello")` |
| `color` | `Int` | — | `setTint(0xFF0000)` |
| `tile` | `Dynamic` | — | `create(myTile)` (pass `h2d.Tile`) |

Parameters with defaults are optional in `create()`. Required parameters (no default) must be provided. `tile` parameters never have defaults and are always required.

### `createFrom()` — Named Parameters

Every factory also generates a `createFrom()` method that takes an anonymous struct with named fields instead of positional arguments. This is useful when a programmable has many parameters and you only want to set a few:

```haxe
// Positional — must count argument positions
var dlg = ui.dialog.create(400, 200, "Title", "Body", MyUI_Dialog.Hover);

// Named — specify only what you need, rest use defaults
var dlg = ui.dialog.createFrom({w: 400, title: "Title"});

// All defaults
var dlg = ui.dialog.createFrom({});
```

**Rules:**
- Field names match the `.manim` parameter names exactly
- Parameters with defaults in `.manim` are optional in the struct (can be omitted)
- Parameters without defaults are required (compiler enforces this)
- Both `create()` and `createFrom()` return the same instance type and produce identical results

### Examples

#### Button with enum and string parameters

```
// button.manim
#myBtn programmable(status:[hover, pressed, normal]=normal, disabled:[true,false]=false, buttonText="Button") {
    @(status=>normal, disabled=>false)  ninepatch("ui", "button-idle", 200, 30):     10, 21
    @(status=>hover, disabled=>false)   ninepatch("ui", "button-hover", 200, 30):    10, 20
    @(status=>pressed, disabled=>false) ninepatch("ui", "button-pressed", 200, 30):  10, 20
    @(status=>*, disabled=>true)        ninepatch("ui", "button-disabled", 200, 30): 10, 20

    text(dd, $buttonText, 0xffffff12, center, 200): 10, 30
}
```

```haxe
// Haxe usage — positional
var btn = ui.button.create();
btn.setStatus(MyUI_Button.Pressed);
btn.setDisabled(true);   // shows disabled style regardless of status
btn.setButtonText("Save");

// Or with named parameters
var btn2 = ui.button.createFrom({status: MyUI_Button.Pressed, disabled: true, buttonText: "Save"});
```

#### Health bar with expressions and range conditionals

```
// healthbar.manim
#healthbar programmable(w:uint=200, h:uint=20, health:uint=75, maxHealth:uint=100) {
    // Background
    ninepatch("ui", "Sliderbar_H_3x1", $w, $h): 0, 0

    // Health fill — width is an expression of parameters
    @(health => 30..100) ninepatch("ui", "button-idle", $w * $health / $maxHealth, $h - 4): 2, 2
    @(health => 0..30)   ninepatch("ui", "button-pressed", $w * $health / $maxHealth, $h - 4): 2, 2

    // Text overlay
    text(dd, $health, white, center, $w): 0, 3
}
```

```haxe
var hb = ui.healthbar.create();                          // defaults: 200x20, 75/100 health
var hb2 = ui.healthbar.createFrom({w: 300, health: 50}); // named: custom width + health
hb.setHealth(50);                       // bar resizes, text updates to "50"
hb.setHealth(15);                       // switches to red (pressed) style
```

When you call `setHealth()`, the generated code:
1. Updates visibility — shows the green bar for 30-100, red bar for 0-30
2. Recalculates expressions — resizes the bar width (`$w * $health / $maxHealth`)
3. Updates text — displays the new health value

#### Bool and float parameters

```
// panel.manim
#panel programmable(showBorder:bool=true, showLabel:bool=false, opacity:float=0.8, barWidth:float=1.5) {
    @(showBorder=>true)  ninepatch("ui", "button-hover", 150, 30): 0, 0
    @(showBorder=>false) ninepatch("ui", "button-disabled", 150, 30): 0, 0
    @(showLabel=>true)   text(dd, "Label", white, left, 100): 5, 8
    @alpha($opacity)     ninepatch("ui", "button-idle", 120, 20): 0, 35
    ninepatch("ui", "Sliderbar_H_3x1", 80 * $barWidth, 10): 0, 60
}
```

```haxe
var p = ui.panel.create(true, false, 0.8, 1.5);  // all params explicit
p.setShowBorder(false);   // Bool setter
p.setOpacity(0.5);        // Float — updates alpha expression
p.setBarWidth(2.0);       // Float — recalculates width expression
```

#### Filters with parameter-driven values

```
// effects.manim
#effects programmable(outlineColor:color=#FF0000, blurRadius:int=2, tintColor:color=#00FF00) {
    bitmap(generated(color(60, 60, #4488FF))) {
        filter: outline(size: 2, color: $outlineColor)
        pos: 20, 20
    }
    bitmap(generated(color(60, 60, #44FF88))) {
        filter: blur(radius: $blurRadius, gain: 1.0)
        pos: 120, 20
    }
    @tint($tintColor) bitmap(generated(color(60, 60, #FFFFFF))): 220, 20
}
```

```haxe
var fx = ui.effects.create();
fx.setOutlineColor(0x00FF00);  // filter updates in-place
fx.setBlurRadius(5);
fx.setTintColor(0xFF0000);
```

#### Static refs to other programmables

```
// components.manim
#colorBox programmable(width:int, height:int, c1:color=white) {
    bitmap(generated(color($width, $height, $c1)));
}

#threeBoxes programmable() {
    staticRef(colorBox, width=>100, height=>80, c1=>#FF0000): 20, 20;
    staticRef(colorBox, width=>100, height=>80, c1=>#00FF00): 140, 20;
    staticRef(colorBox, width=>100, height=>80, c1=>#0000FF): 260, 20;
}
```

Static refs are resolved at runtime — the macro generates a `buildStaticRef()` call that uses the runtime builder to construct the referenced programmable's tree dynamically. One whose target or arguments use the instance's parameters is wrapped in a container and built again by the setters of those parameters, when its target or an argument's value changed.

#### Range and flags parameters

```
// stats.manim
#statsBar programmable(level:0..100=60, power:0..50=30, bits:flags(8)=5) {
    @(level => 50..100) ninepatch("ui", "button-idle", $level * 2, 15): 0, 0
    @(level => 0..50)   ninepatch("ui", "button-pressed", $level * 2, 15): 0, 0
    ninepatch("ui", "button-hover", $power * 3, 12): 0, 20
    text(dd, $level, white, left, 80): 0, 50
}
```

```haxe
var stats = ui.statsBar.create(80, 25, 5);
stats.setLevel(30);    // switches to "pressed" style, bar shrinks
stats.setPower(50);    // bar grows to 150px wide
stats.setBits(7);      // flags parameter — individual bits can be tested in conditionals
```

### Multiple Instances

Each call to `create()` returns a new independent `h2d.Object` instance. The factory (`ui.button`) is stateless, so you can create as many instances as you need:

```haxe
var ui = new MyUI(resourceLoader);
for (i in 0...4) {
    var btn = ui.button.create();
    btn.setButtonText('Button $i');
    btn.setPosition(0, i * 40);
    scene.addChild(btn);
}
```

### MacroUtils.macroBuildWithParameters

For **placeholder-based** composition (embedding interactive widgets like buttons, sliders, and dropdowns into a `.manim` layout), use `MacroUtils.macroBuildWithParameters`:

**.manim file:**
```
#settingsPanel programmable() {
    ninepatch("ui", "Window_3x3_idle", 300, 400): 0, 0
    placeholder(generated(cross(200, 20, #FF0000)), builderParameter("volumeSlider")): 20, 50
    placeholder(generated(cross(200, 20, #FF0000)), builderParameter("muteCheckbox")): 20, 100
}
```

**Haxe code:**
```haxe
var res = MacroUtils.macroBuildWithParameters(builder, "settingsPanel", [], [
    volumeSlider => addSlider(builder, 50),
    muteCheckbox => addCheckbox(builder, true)
]);

// Access the created widgets through the typed result
res.volumeSlider;          // the slider UIElement
res.muteCheckbox;          // the checkbox UIElement
res.builderResults;        // the BuilderResult with .object, .getUpdatable(), etc.
```

The macro automatically:
- Detects whether each value is a factory function or a pre-created object
- Injects `ResolvedSettings` into factory function calls
- Adds UIElements to the UIScreen element list
- Returns a typed anonymous struct with all named placeholders plus `builderResults`
