# .anim Format Reference

Quick-lookup reference of all declarations, elements, and features in the `.anim` state animation format.

Free-form layout — newlines are whitespace. Comments: `//` line, `/* */` block.

---

## File Structure

| Declaration | Syntax | Description |
|-------------|--------|-------------|
| `sheet` | `sheet: sheetName` | Sprite sheet name (loads `sheetName.atlas2`). Required. Before animations |
| `states` | `states: name(v1, v2), name2(a, b)` | State variables and allowed values. Before animations |
| `center` | `center: x, y` | Default center point for all animations: the point of each untrimmed frame drawn at the origin. With none, its top-left is; a trimmed frame keeps its place in its untrimmed frame either way |
| `fps` | `fps: N` | Default frames per second. Before animations |
| `loop` | `loop: yes \| no \| N` | Default loop behavior. Before animations |
| `flipX` | `flipX: yes \| no` | Default horizontal flip. Before animations |
| `flipY` | `flipY: yes \| no` | Default vertical flip. Before animations |
| `allowedExtraPoints` | `allowedExtraPoints: [name1, name2]` | Declare valid extra point names. Before animations |
| `layers` | `layers: shadow, body, hat` | The file's layers, drawn bottom first; its animations are then written in `layer` blocks (see Layers). Before animations |
| `@final` | `@final NAME = expr` | Immutable named constant. Before animations |
| annotation | `@name` or `@name(value, key: value)` | Kept for tools, never acted on. Before an animation it is the animation's; anywhere else at the top level, the file's |
| `metadata` | `metadata { ... }` | Key-value metadata block. Before animations |
| `sounds` | `sounds { fire: "fx.shot"  hold thrust: "fx.engine" }` | The sound each event plays (its full name, `block.sound`, in quotes), through the loader's audio, by the state machine itself; `hold <animation>:` a sound held while that animation plays. An event or a hold twice, a hold on an animation the file has not, are errors. Before animations |
| `animation` | `animation name { ... }` | Full animation block |
| `anim` | `anim name(modifiers): "sheet"` | Compact single-sheet shorthand |

**Ordering rule:** `sheet`, `states`, `fps`, `loop`, `allowedExtraPoints`, `@final`, and `metadata` must all appear before any `animation` or `anim` declaration.

**Strings:** quoted strings must be closed before end of file — an unclosed
string is a positioned `Unterminated string` error at the opening quote.
Embedded newlines are legal string content and count toward line numbers.

---

## @final Constants

```anim
@final OFFSET_X = 5
@final SPEED = 1.5
@final NEG = -5
@final DOUBLE = $HALF
@final NEG_X = -$HALF
```

| Feature | Description |
|---------|-------------|
| Integer values | `@final X = 42` |
| Float values | `@final SPEED = 1.5` |
| Negative values | `@final NEG = -5` |
| Reference other constants | `@final Y = $X` (must be defined before) |
| Negative reference | `@final NEG_X = -$X` |
| Usage in coordinates | `fire: $OFFSET_X, $OFFSET_Y` |

---

## Annotations

```anim
@pack("Creatures")
sheet: "lib/Creatures/wolf"

@from("Beasts/Wolf/WolfWalk.png", grid: 32, rows: direction)
@from(layer: shadow, "Beasts/Wolf/_Shadows/ShadowWolfWalk.png")
animation walk { fps: 5 loop: yes playlist { sheet: "wolf_walk_${direction}" } }
```

An annotation is for tools: the engine keeps it and never acts on it, so a tool can write down
in the file what it needs to know about it (where the frames were cut from, who made them).

| Rule | |
|------|--|
| Where | At the top level. Before `animation` or `anim` it belongs to that animation; before anything else, or after the last animation, to the file |
| Name | Any word but `final`, `else` and `default` |
| Values | Comma-separated: numbers, quoted strings, bare words (read as strings), colours, `[lists]`; a value may have a key, `grid: 32`, given once |
| Reading | `parsed.loaded().annotations` (the file's) and `loaded().animations[i].annotations`, each `{name, args, named, line, col}` with `MetadataValue`s |

`@(`, `@else` and `@default` stay conditions: they are not annotations, and at the top level they
are errors.

---

## Sounds Block

```anim
sounds {
    fire: "fx.shot"            // the event `fire` plays the sound fx.shot of a #fx sounds { } block
    step: "fx.step"
    hold thrust: "fx.engine"   // fx.engine is held while the animation `thrust` plays
}
```

An event's name to the full name of the sound it plays. When the state machine fires a `Trigger`,
`TriggerData` or point event of that name (after `onAnimationEvent` and the listeners), it plays the
sound through `animSM.audio`, the loader's (`ResourceLoader.getAudio()`, the screen manager's),
set as the machine is made by `createAnimSM`; with no audio nothing plays. `parser.sounds` is the
map; `animSM.sounds` and `animSM.audio` may be set from code. A sound no bank has is an error when
the event fires.

`hold <animation>: "block.sound"` holds a sound while that animation plays in the scene: `play(name)`
starts it as the animation starts and stops it (over its fade out, its `on: stop` layers playing) as
another animation starts; the same animation played again keeps it. A machine not in the scene holds
nothing until it is added (a `stateanim` is played as it is built, before it is placed). The machine
leaving the scene (`remove()`) stops it, and put back in the scene on that animation it holds it
again, so a held hum never outlives its sprite. `animSM.heldSound` is the play, a `SoundInstance`, to drive
(`setPitch(rate)`, `setVolume(gain, ?fade)`); `parser.holds` / `animSM.holds` the map. The
animation named must be one of the file's, and an animation is held once (parse errors).

## Metadata Block

```anim
metadata {
    spriteWidth: 64
    speed: 1.5
    description: "Marine unit"
    tint: #FF0000
    @(direction=>l) fireOffsetX: -5
    @(direction=>r) fireOffsetX: 5
    @default damage: 10
}
```

### Value Types

| Type | Syntax | Example |
|------|--------|---------|
| Integer | bare number | `spriteWidth: 64` |
| Float | number with `.` | `speed: 1.5` |
| String | quoted | `description: "Marine unit"` |
| Color | `#RGB`, `#RRGGBB`, `#RRGGBBAA` | `tint: #FF0000` |
| List of words | `[word, "quoted", 3]` | `tags: [beast, wolf]` |

A quoted string takes the same escapes as `.manim`: `\\` a backslash, `\n` a newline, `\"` the
quote, `\uXXXX` the character with those four hex digits; a backslash before anything else stays as
written. A UTF-8 byte-order mark at the start of a file is skipped.

Color literals follow the same strict-D semantics as `.manim`: `#RGB` and
`#RRGGBB` bake opaque alpha (`#FF0000` is stored as `0xFFFF0000`); `#RRGGBBAA`
keeps its explicit alpha (`#FF000080` → `0x80FF0000`).

### Metadata API (`AnimMetadata`)

| Method | Return | Description |
|--------|--------|-------------|
| `getIntOrDefault(key, default, ?stateSelector)` | `Int` | Integer value, falls back to default |
| `getIntOrException(key, ?stateSelector)` | `Int` | Integer value, throws if missing |
| `getFloatOrDefault(key, default, ?stateSelector)` | `Float` | Float value (also accepts int) |
| `getFloatOrException(key, ?stateSelector)` | `Float` | Float value, throws if missing |
| `getStringOrDefault(key, default, ?stateSelector)` | `String` | String value (coerces int/float/color) |
| `getStringOrException(key, ?stateSelector)` | `String` | String value, throws if missing |
| `getColorOrDefault(key, default, ?stateSelector)` | `Int` | Heaps `0xAARRGGBB` (alpha first); runtime preserves alpha verbatim |
| `getColorOrException(key, ?stateSelector)` | `Int` | Color value, throws if missing |
| `getListOrDefault(key, default, ?stateSelector)` | `Array<String>` | List of words; a single string is a list of one |
| `getListOrException(key, ?stateSelector)` | `Array<String>` | List of words, throws if missing |

`getString*` of a list gives its words joined by `, `; the number and colour getters throw on a list.

Access via `parsed.metadata` where `parsed` is an `AnimParserResult`.

---

## Animation Block

### Full Form

```anim
animation name @(direction=>l) {
    fps: 10
    loop: yes
    center: 32, 48
    playlist { ... }
    extrapoints { ... }
    filters { ... }
}
```

### Fields

| Field | Description |
|-------|-------------|
| `name` | Name in header (`animation idle {`) or body (`name: idle`). If both, must match |
| `fps` | Frames per second (inherits file-level default if omitted) |
| `loop` | `yes`/`true` = forever, `no`/`false` = none, `N` = loop N times (inherits default) |
| `center` | `center: x, y`, once, anywhere in the block: this animation's center in place of the file's. Its frames (a layered one's every layer), its extra points and point events, and a flip are all about it; the file's other animations keep the file's. A trimmed frame keeps its place in its untrimmed frame about it; with no `center` anywhere, about the untrimmed frame's top-left |
| `playlist` | Frame sequence (required, at least one) |
| `extrapoints` | Named coordinate points |
| `filters` | Typed filter declarations |
| `flipX` | `yes`/`no` — horizontally flip all frames in place. Sprite keeps the same untrimmed screen footprint; trim offsets, extrapoints and point events (`event name x, y`, a `random` event's centre) auto-mirror. Inherits file-level default. All frames must share the same untrimmed size: not checked while parsing, but thrown when the animation's frames are loaded for a state (`createAnimSM` / `load`) |
| `flipY` | `yes`/`no` — vertically flip all frames in place. Sprite keeps the same untrimmed screen footprint; trim offsets, extrapoints and point events auto-mirror. Inherits file-level default. All frames must share the same untrimmed size: thrown at `createAnimSM` / `load`, not while parsing |

### Compact Shorthand

```anim
anim name: "sheetName"
anim name(fps: 10): "sheetName"
anim name(fps: 10, loop: yes): "sheetName"
anim name(loop: 3): "sheetName"
anim name(fps: 10, flipX: yes): "sheetName"
```

Creates a full animation with a single sheet playlist entry. `fps`, `loop`, `flipX`, and `flipY` can be in parentheses or inherited from file-level defaults.

---

## Layers

```anim
sheet: "lib/NPCs/guard"
states: direction(se, sw, ne, nw), hat(none, hood, cap)
layers: shadow, body, hat, glow        // drawn in this order, bottom first
center: 16, 28
fps: 5

animation walk {
    loop: yes
    layer body { sheet: "body_walk_${direction}" }                  // the timeline
    layer shadow { sheet: "shadow_walk_${direction}" }
    layer hat @(hat != none) { sheet: "hat_${hat}_walk_${direction}" }
    layer glow { sheet: "glow_walk_${direction}" blend: add }
}
```

A character that changes its equipment is several pictures drawn on one another, frame for
frame. With `layers:` a file draws one clip per layer, and every layer shows the same frame of the
animation's **timeline**: one clock, so they cannot drift apart.

| Rule | |
|------|--|
| `layers: a, b, c` | The file's layers, bottom first. Before animations. With it, every animation is written in layer blocks (no `playlist`, no `anim` shorthand) |
| `layer name @(cond) { … }` | A layer's frames, in any order in the animation, conditional as playlists are (`@else`, `@default`, most specific wins). A name `layers:` does not declare is an error |
| The timeline | `timeline: name` in the animation, or else the first of `layers:` that has a block in it. Its frames, durations, events and `filter` lines are the animation's; its blocks must cover every combination of states |
| Other layers | `sheet:` and `file:` lines only, with `frames:` and `offset:`; `duration:`, `event` and `filter` are errors. Each must have as many frames as the timeline for every combination of states (checked when the state machine is made, naming the layer and the states). A layer no block matches draws nothing |
| `blend: add` | In a layer block: the names `.manim`'s `blendMode:` takes, without regard to case: `none`, `alpha` (the default), `add`, `alphaAdd`, `softAdd`, `multiply`, `alphaMultiply`, `erase`, `screen`, `sub`, `max`, `min` |
| The whole | `center`, `flipX`/`flipY`, the animation's `filters { }` (on all layers together) and `extrapoints` belong to the animation. A flip mirrors every layer about the timeline's untrimmed frame, so a layer drawn on a bigger frame (a glow) stays on the body |

In code, `sm.layer("hat")` is a layer's clip (to hide, tint, read); `sm.clip` is the timeline's.
`sm.setState("hat", "cap")` changes the hat while walking, and `sm.detachLayer("shadow", mapShadows)`
draws the shadow in another object so every shadow is under every character (see the API below).

In `.manim`, `stateanim("hero.anim", "slash", direction=>$d, hide => [weapon_front, weapon_back])`
draws the figure without those layers, as `sm.layer(name).visible = false` does: an overlay pack
draws its own weapon on a library figure that has no `none` value for it. On a `staticRef` or a
`dynamicRef` of a figure, `hide => [...]` hides them in every stateanim it draws. A name the .anim
has not is an error naming it and the layers it has (see `docs/manim-reference.md`).

---

## Playlist Elements

| Element | Syntax | Description |
|---------|--------|-------------|
| Sheet (all frames) | `sheet: "spriteName"` | All frames with that name from atlas |
| Sheet (frame range) | `sheet: "name" frames: 1..5` | Frames 1 through 5 |
| Sheet (with duration) | `sheet: "name" duration: 100ms` | Custom frame duration in ms |
| Sheet (range + duration) | `sheet: "name" frames: 1..3 duration: 50ms` | Combined |
| File frame | `file: "filename.png"` | Single PNG image |
| File (with duration) | `file: "filename.png" duration: 100ms` | With custom duration |
| Nudge | `sheet: "name" offset: 1, -2` | The line's frames drawn that many pixels over (x right, y down). Also on `file:` lines |
| Event (trigger) | `event name` | Fire named trigger event (there is no `trigger` keyword: `event name trigger` is a parse error) |
| Event (point) | `event name x, y` | Fire event at coordinates |
| Event (random) | `event name random x, y, radius` | Fire at random point within radius |
| Event (metadata) | `event name { key:type => val, ... }` | Fire event with typed payload |
| Filter (per-frame) | `filter tint: #FF0000` | Set per-frame filter |
| Filter (clear) | `filter none` | Revert to animation-level filter |

An event carries EITHER a point/random spec OR a metadata block, not both —
`event name x,y { meta }` is a parse error (the payload cannot hold both).

After `sheet:` the line may have `frames:`, `duration:` and `offset:`, and after `file:` the
last two: each at most once, in any order, commas between them optional. An `offset:` is added
before `flipX`/`flipY`, so a flipped animation mirrors the nudge with the art.

### State Interpolation in Sheet Names

```anim
states: direction(l, r)
playlist { sheet: "marine_${direction}_walk" }
```

`${stateName}` is validated against defined states. Resolves at runtime.

### Event Metadata Types

| Type | Syntax |
|------|--------|
| Integer | `damage:int => 50` |
| Float | `speed:float => 1.5` |
| String | `type => "physical"` |
| Bool | `critical => true` or `critical => false` |
| Color | `color => #FF0000` |

---

## Extra Points

Named coordinates for effects, bullets, particles, etc. Must be declared in `allowedExtraPoints`.

```anim
extrapoints {
    fire: 5, -19
    @(direction=>l) targeting: -1, -12
    @else targeting: 5, -12
}
```

Coordinates support `$constant` references: `fire: $OFFSET_X, $FIRE_Y`.

---

## Filters

### Animation-Level Filters

Declared in `filters { }` block inside an animation. Applied when the animation plays. Support state conditionals.

```anim
filters {
    tint: #FF4444
    @(level >= 3) outline: 2.0, #FFFF00
    @else pixelOutline: #00FF00
}
```

### Filter Types

| Filter | Syntax | Description |
|--------|--------|-------------|
| `tint` | `tint: #RRGGBB` | Color multiply (sets `Drawable.color`) |
| `brightness` | `brightness: <float>` | 0 = black, 1 = normal |
| `saturate` | `saturate: <float>` | 0 = grayscale, 1 = normal |
| `grayscale` | `grayscale: <float>` | 0 = none, 1 = full grayscale |
| `hue` | `hue: <float>` | Hue rotation angle |
| `outline` | `outline: <size>, #color` | Stroke outline |
| `pixelOutline` | `pixelOutline: #color` | Pixel-level outline |
| `replaceColor` | `replaceColor: [#src1, #src2] => [#dst1, #dst2]` | Color replacement (lists must match length) |
| `none` | `none` | Clear all filters |

### Playlist-Level Filters (Per-Frame)

`filter` entries inside a playlist set or clear the active filter for subsequent frames.

```anim
playlist {
    filter tint: #FF0000
    sheet: "hit_01"          // tint active
    filter none
    sheet: "hit_02"          // no tint
}
```

Per-frame filters do not accumulate: each `filter` line replaces the one before it, its filter and its tint. A part the line leaves out falls back to the animation's own: `filter tint: …` keeps the animation-level filter (with the line's tint), `filter brightness: …` (or any other filter) keeps the animation-level tint, and `filter none` goes back to both animation-level ones (nothing if the animation has none).

---

## Conditionals

| Syntax | Description |
|--------|-------------|
| `@(state => value)` | Match when state equals value |
| `@(state != value)` | Negation |
| `@(state => [v1, v2])` | Match any of multiple values |
| `@(state != [v1, v2])` | Exclude multiple values |
| `@(state >= N)` | Greater than or equal (numeric) |
| `@(state <= N)` | Less than or equal |
| `@(state > N)` | Strictly greater than |
| `@(state < N)` | Strictly less than |
| `@(state => min..max)` | Range match (inclusive both ends) |
| `@(a => x, b => y)` | All of them hold (the `.manim` comma form; the same as stacking `@(a => x) @(b => y)`) |
| `@else` | Fallback when preceding `@()` didn't match |
| `@else(state => value)` | Else-if with condition |
| `@default` | Final fallback (matches everything) |

### Where Conditionals Apply

| Context | Example |
|---------|---------|
| Animation block | `animation attack @(direction=>l) { ... }` |
| Playlist | `playlist @(direction=>r) { ... }` |
| Extra points | `@(direction=>l) fire: -2, -2` |
| Metadata | `@(level >= 3) damage: 50` |
| Filters | `@(level >= 3) outline: 2.0, #FFFF00` |

Several conditions in one `@(a => x, b => y)`, or several `@()` stacked on the same animation, are combined with AND logic; one state twice is an error. `@else` /
`@default` cannot follow a `@()` in the same header (parse error — the
combination has no defined meaning).

Comparison (`>=`, `<=`, `>`, `<`) and range (`min..max`) conditionals are
validated at parse time: the operands must be numeric, and the compared state
must declare at least one numeric value — otherwise the arm could never match
and the file is rejected.

Reachability is also validated at parse time: every animation, playlist, and
extra point must be selectable for at least one combination of declared state
values. An entry fully shadowed by a more specific sibling (e.g. an
unconditional `playlist { }` after a `playlist @(direction=>[l, r])` that wins
for every state) is rejected with a `... not reachable` error. Only the states
a condition names are gone through (the others change nothing, so a file may
declare any number of them); more than 65536 combinations of those
(`AnimFileParser.MAX_STATE_COMBINATIONS`) is an error that names them.

An animation need not exist for every combination of states. `animation run
@(character != snake) { ... }` with no snake arm is fine: the snake's machine
simply has no `run` (`animationStates.exists("run")` is false, `play("run")`
throws `unknown animation`, as for any name the file never defines), so an enemy
on the heroes' sheet declares only the animations it has. A playlist, on the
other hand, must cover every state the animation exists for.

### `.manim` and `.anim` conditionals side by side

The same table is in `manim-reference.md`.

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

---

## Haxe API

### Loading and Creating AnimationSM

`resourceLoader` is the game's loader: `screenManager.loader` in a screen or an actor it
makes, `builder.resourceLoader` from a `MultiAnimBuilder` (both public).

```haxe
// Via ResourceLoader (recommended — caches result)
var parsed:AnimParserResult = resourceLoader.loadAnimParser("marine.anim");

// Direct parsing
var parsed:AnimParserResult = AnimParser.parseString(content, "marine.anim", resourceLoader);

// Create initial state selector
var stateSelector:AnimationStateSelector = [];
for (key => values in parsed.definedStates)
    stateSelector.set(key, values[0]);

// Create animation state machine
var animSM:AnimationSM = parsed.createAnimSM(stateSelector);
scene.addChild(animSM);
```

### AnimParserResult Interface

| Member | Type | Description |
|--------|------|-------------|
| `definedStates` | `Map<String, Array<String>>` | State names → allowed values |
| `metadata` | `Null<AnimMetadata>` | Parsed metadata (null if no metadata block) |
| `createAnimSM(selector)` | `AnimationSM` | Create animation state machine |
| `loaded()` | `LoadedAnimation` | What the file says, as written: for tools (below) |

### What the file says, for tools (`loaded()`)

`LoadedAnimation` is the file as written, not as played: `sheet`, `states`, `stateOrder` (the states'
names in the order `states:` writes them; `states` is a map, in no order), `allowedExtraPoints`,
`center`, `metadata` (the API above) and `metadataEntries` (every entry by key, with its states),
`animations` (each `AnimationState` as parsed, with its `annotations` and its own `center`, null when
it has none), `defaults` (the file-level
`fps`, `loop`, `flipX`, `flipY`), the file's `annotations`, `sounds` (the `sounds { }` block, an
event's name to the full name of the sound it plays), `holds` (its `hold` lines, an animation's name
to the sound held while it plays), and `spans`. The arrays and maps are the parser's own: read them,
never change them.

**With no Heaps** — the parse is `AnimFileParser` (`bh.stateanim.AnimParser.AnimFileParser`), which
`AnimParser` extends with the frames, the cache and the state machines: it compiles in every build,
`-D noheaps` and the LSP included. `AnimFileParser.parseLoaded(text, name, ?withSpans)` is a file's
`LoadedAnimation` with no loader, and its static finders (`findAnimation`, `findAnimationInternal`,
`findPlaylist`, `findExtraPoint`, `findBestStateMatch`, `createAllStates`) say what a set of states
picks, as the machine picks it. A playlist's events are `PlaylistTrigger(name)`,
`PlaylistPointEvent(name, point)` and `PlaylistRandomPointEvent(name, point, radius)` (a
`bh.base.Point`), and `PlaylistEventData(name, meta)`.

**What the file needs** (`bh.multianim.ManimNeeds`): `ManimNeedsTools.animNeedsOf(parsed.loaded())`
is an `AnimNeeds` — `sheets` (the file's `sheet:` with every frame name some combination of its
states loads: for each, the animation, playlist and layer blocks the machine picks, `${state}`
expanded with its values, so `"walk_${dir}"` over `dir(l, r)` is `walk_l`, `walk_r`, and a
`layer hat @(hat != none)` lists nothing for `none`; an indexed name once), `files` (the images its
`file:` lines name) and `sounds` (the `bank.sound` names of its `sounds { }` block, the held ones
too), each sorted and without repeats. From the parse alone: `AnimFileParser.parseLoaded(text, name)`
(or `AnimParser.parseString(text, name, null).loaded()`) needs no loader, no app and no window, on
HashLink and on JS alike. A `.manim` file's counterpart is `ManimNeedsTools.needsOf`
(`docs/manim-reference.md`, "What a File Needs").

`spans` are kept only when the parse asks for them, `AnimParser.parseString(text, name, loader, true)`
(or `parseFile`'s same last argument): a game's parse has none, and a tool that changes a value in
place asks. The rest of `loaded()` is there either way.

A span is `{path, start, end, line, col}`: where a value is written, `start` the offset of its
first character and `end` just past its last, so a tool can change one value and leave the rest of
the file as it was. Its `path`:

| Path | What it covers |
|------|----------------|
| `sheet`, `states`, `center`, `fps`, `loop`, `flipX`, `flipY`, `allowedExtraPoints` | The value |
| `metadata` | The block, from `metadata` to `}` |
| `metadata.<key>#<n>` | The value of the key's n-th entry |
| `@<name>#<n>` | The file's n-th annotation of that name, whole |
| `animations.<i>` | The i-th animation, from `animation` (or `anim`) to its end |
| `animations.<i>.name`, `.fps`, `.loop`, `.flipX`, `.flipY`, `.center` | The value |
| `animations.<i>.@<name>#<n>` | The animation's annotation, whole |
| `animations.<i>.extrapoints`, `.filters` | The block |
| `animations.<i>.extrapoints.<point>#<n>` | The point's n-th coordinates |
| `animations.<i>.playlist#<p>` | The p-th playlist block |
| `animations.<i>.playlist#<p>.<j>` | Its j-th line (the j-th of the playlist's `anims`) |
| `….<j>.sheet`, `.file`, `.frames`, `.duration`, `.offset`, `.at` | A part of the line; `.at` is an event's point |

`#<n>` counts from 0 in the file's order; `<i>` indexes `loaded().animations`. An `anim` shorthand
is `animations.<i>` with `.name`, its modifiers, and `.playlist#0.0.sheet`.

### AnimationSM API

| Member | Type | Description |
|--------|------|-------------|
| `play(name)` | `Void` | Play named animation |
| `isFinished()` | `Bool` | Check if current animation completed |
| `getCurrentAnimName()` | `Null<String>` | Current animation name |
| `getCurrentFrame()` | `Null<AnimationFrame>` | Current displayed frame |
| `getExtraPoint(name)` | `Null<h2d.col.IPoint>` | Get named extra point for current state |
| `getExtraPointForAnim(pointName, animState)` | `Null<h2d.col.IPoint>` | Get extra point for specific animation |
| `getExtraPointNames()` | `Array<String>` | All extra point names |
| `update(dt)` | `Void` | Manual update (when `externallyDriven = true`) |
| `paused` | `Bool` | Pause/resume playback |
| `externallyDriven` | `Bool` | If true, must call `update(dt)` manually. Also settable from `.manim` via the `stateanim construct("state", externallyDriven, ...)` flag — see `docs/manim.md` "stateanim construct" |
| `playWhenHidden` | `Bool` | Continue animating when not visible |
| `onFinished` | `() -> Void` | Callback when animation finishes (fires once per completed playback) |
| `onAnimationEvent` | `(AnimationEvent) -> Void` | Callback for playlist events. A handler may call `play()`; the new animation then starts at its own first frame |
| `addEventListener(listener)` | `Void` | Hears every event `onAnimationEvent` hears, after it, in the order added: for a second party (a sound layer, a tool) that must not replace the game's handler |
| `removeEventListener(listener)` | `Bool` | Whether it was there; a method is matched by `Reflect.compareMethods`. Safe from inside a listener: the event being told still reaches every listener it started with (one added meanwhile hears the next event) |
| `setState(name, value)` | `Void` | Changes one state while playing. The animations are reloaded for the new states; if the one playing has as many frames and events as before it goes on from the same frame and time, otherwise it starts again. A load that fails (frames the sheet has not for the new states) throws and leaves the machine as it was, playing what it played. Needs a machine made by `createAnimSM` |
| `setStates(map)` | `Void` | Several states at once |
| `seek(stateIndex)` | `Void` | Shows the playing animation at a state and stays there, paused (scrubbing): the frame at or before it on every layer, the per-frame filters up to it, no event. A state is any step of the playlist (a frame, an event, a `filter` line): `seekFrame` counts frames alone |
| `frameCount()` | `Int` | The frames of the playing animation (a layered file's: its timeline's), as `seekFrame` counts them; 0 when none plays |
| `seekFrame(n)` | `Void` | Shows frame `n` of the playing animation and stays there, paused, as `seek` does: 0 its first frame, only frames counted (not events or `filter` lines); before the first or past the last, the first or the last. Every layer on that frame, the per-frame filters up to it applied, no event fired. Allocates nothing: a game may call it every frame. `.manim`: `stateanim(…, frame: $k)` |
| `seekProgress(t)` | `Void` | Shows the playing animation `t` of the way through it and stays there, paused: the frame showing that far into it when it plays, its frames weighed by their durations; 0 (and before, or NaN) the first frame, 1 and past it the last (a cycle that comes round again is `t % 1`). Allocates nothing. `.manim`: `stateanim(…, progress: $t)` |
| `AnimationSM.hideLayerIn(root, name)` | `Bool` | Static: hides layer `name` of every state machine in `root` (itself and everything under it), as `layer(name).visible = false`; whether any has it. What `.manim`'s `hide => […]` does |
| `AnimationSM.layerNamesIn(root)` | `Array<String>` | Static: the layers of every state machine in `root`, each once |
| `currentSelector` | `AnimationStateSelector` | The states it plays |
| `clip` | `AnimationClip` | The clip drawing the frames; in a layered file, the playing animation's timeline |
| `layerNames` | `Array<String>` | A layered file's `layers:`, bottom first |
| `layer(name)` | `Null<AnimationClip>` | A layer's clip: hide it, tint it, read its frame |
| `detachLayer(name, parent)` | `Void` | Draws the layer inside `parent` (a map's shadow layer), placed where it would have been (position and scale) on every sync, still on the same frame; the animation's filter goes with it, on the layer alone. Hidden while the machine or anything above it is hidden, as it would be among the layers; `layer(name).visible = false` from the game holds |
| `attachLayer(name)` | `Void` | Puts a detached layer back in its place |

### AnimationEvent Enum

| Variant | Description |
|---------|-------------|
| `Trigger(data:Dynamic)` | Named trigger event (data is the event name string) |
| `TriggerData(name:String, meta:Map<String, String>)` | Trigger with typed metadata |
| `PointEvent(name:String, point:h2d.col.IPoint)` | Point event at coordinates |

`random` events are resolved to `PointEvent` with randomized coordinates at runtime.

```haxe
animSM.onAnimationEvent = (event) -> {
    switch event {
        case Trigger(name):
            trace('Event: $name');
        case TriggerData(name, meta):
            var damage = meta.get("damage");
        case PointEvent(name, point):
            var global = animSM.localToGlobal(point.toPoint());
    }
};
```

### Changing States

```haxe
stateSelector.set("direction", "r");
animSM = parsed.createAnimSM(stateSelector);
```

---

## stateAnim construct (inline in .manim)

For simple animations without a separate `.anim` file:

```manim
stateAnim construct("initialState",
    "state1" => sheet "sheetName", tileName, fps, loop
    "state2" => sheet "sheetName", tileName, fps
)
```

**When to use:** Simple ad-hoc animations with a few states needing only sheet, FPS, and loop. Use `.anim` files for complex animations with events, extra points, metadata, state interpolation, and filters.
