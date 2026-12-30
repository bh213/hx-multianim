# .anim Format Guide

State animation is an animation that can be in different states and have different animations running based on those states.

For example, an animation can have an animation named `running` with state `direction(l,r)`. When `l` is set, animation displays running to the left; when `r` is set, animation is running to the right.

The `.anim` format uses **free-form layout** — newlines are whitespace, so declarations can span multiple lines or be on a single line.

Keywords (`sheet`, `animation`, `playlist`, `fps`, ...) are case-insensitive. Filter names (`tint`, `pixelOutline`, `replaceColor`, ...) are not: write them as shown.

## Basic Structure

```anim
sheet: sheetName
states: stateName(value1, value2)
center: x,y
allowedExtraPoints: [point1, point2]
fps: 20

@final OFFSET_X = 5

metadata {
    key: value
    @(state=>value) conditionalKey: value
}

animation animationName {
    fps: 20
    loop: yes | <number>
    playlist {
        sheet: "sprite_${state}_name"
        event <name> | event <name> x,y | event <name> random x,y,radius
    }
    extrapoints {
        @(state=>value) pointName: x,y
        @else pointName: x,y
    }
}
```

## Example

```anim
sheet: crew2
allowedExtraPoints: [fire, targeting]
states: direction(l, r)
center: 32,48
fps: 20

@final FIRE_Y = -12

metadata {
    spriteWidth: 64
    spriteHeight: 48
    speed: 1.5
    tint: #FF0000
    @(direction=>l) fireOffsetX: -5
    @(direction=>r) fireOffsetX: 5
}

animation idle {
    fps: 4
    loop: yes
    playlist {
        sheet: "marine_${direction}_idle"
    }
    extrapoints {
        @(direction=>l) targeting: -1, $FIRE_Y
        @else targeting: 5, $FIRE_Y
    }
}
```

---

## Top-Level Declarations

### sheet
Specifies the sprite sheet name. Must be defined before animations. The sheet is loaded via `ResourceLoader.loadSheet2()` which looks for an `.atlas2` file.

```anim
sheet: crew2
```

The `ResourceLoader` will load `crew2.atlas2` which references the actual PNG file(s) containing the sprites. The atlas2 format (compatible with TexturePacker) defines sprite regions within the image:

```
crew2-0.png
size: 256, 1847
format: RGBA8888

marine_l_idle
  xy: 1, 100
  size: 64, 48
  orig: 64, 48
  offset: 0, 0
  index: 0
marine_l_idle
  xy: 65, 100
  size: 64, 48
  orig: 64, 48
  offset: 0, 0
  index: 1
```

When you reference `sheet: "marine_l_idle"` in a playlist, the library looks up all sprites with that name in the atlas and creates animation frames from them, ordered by their `index` value.

### states
Defines state variables and their allowed values. Must be defined before animations.

```anim
states: direction(l, r)
states: direction(l, r), color(red, blue, green)
```

### center
Optional center point for the animation. Can be set at file level (applies to all animations) or per-animation: an animation's own `center:`, anywhere in its block, is its frames', extra points' and flip's in place of the file's.

```anim
center: 32,48

animation lance_e { center: 0, 4  fps: 10  playlist { sheet: "lance_e" } }   // anchored at the caster's end
```

### fps (file-level default)
Default frames per second. Individual animations can override this. Must be defined before animations. Every animation needs an fps, its own or this default: one with neither is a parse error.

```anim
fps: 20
```

### loop (file-level default)
Optional default loop behavior. Individual animations can override this. Must be defined before animations.

```anim
loop: yes
loop: 3
loop: no
```

### allowedExtraPoints
Declares valid extra point names that can be used in animations.

```anim
allowedExtraPoints: [fire, targeting, impact]
```

### flipX / flipY (file-level defaults)
Optional default horizontal/vertical flip for all animations. Frames flip *in place* — the sprite keeps the same untrimmed screen footprint regardless of where the pivot sits within it. Trim offsets and extrapoints auto-mirror. All frames within an animation must share the same untrimmed size (an error when the animation is loaded, at `createAnimSM`, not when the file is parsed). Individual animations can override.

```anim
flipX: yes
flipY: yes
```

### @final (named constants)
Declares immutable named constants that can be referenced as `$NAME` in coordinate values. Must be defined before animations.

```anim
@final OFFSET_X = 5
@final OFFSET_Y = -10
@final HALF = 32
@final NEG = -$HALF
```

Constants support:
* Integer and float values: `@final X = 42`, `@final SPEED = 1.5`
* Negative values: `@final NEG = -5`
* References to other constants: `@final DOUBLE = $HALF` (order-dependent — referenced constant must be defined first)
* Negative references: `@final NEG_X = -$X`
* Used in coordinates: `fire: $OFFSET_X, $OFFSET_Y`

### Annotations (for tools)
`@name` or `@name(value, key: value, …)` at the top level is kept for tools and never acted on by
the engine. Before an `animation` or `anim` it belongs to that animation; anywhere else, to the
file. Values are numbers, quoted strings, bare words (read as strings), colours and `[lists]`.

```anim
@pack("Creatures")
sheet: "lib/Creatures/wolf"

@from("Beasts/Wolf/WolfWalk.png", grid: 32, rows: direction)
animation walk { fps: 5 loop: yes playlist { sheet: "wolf_walk_${direction}" } }
```

A tool reads them from `parsed.loaded()` (see [the reference](anim-reference.md#what-the-file-says-for-tools-loaded)),
which, parsed with spans (`AnimParser.parseString(text, name, loader, true)`), also says where every
value is written, so the tool can change one in place.

### sounds
The sound each event plays, with no game code: the state machine plays it through the screen manager's audio as the event fires (after the game's `onAnimationEvent` and the listeners). A sound's full name, `block.sound`, from a `#block sounds { }` block of a `.manim` file the game has loaded, in quotes.

```anim
sounds {
    fire: "fx.shot"
    step: "fx.step"
}
```

Before animations; an event twice is an error. See `docs/manim.md` "Sounds".

### metadata
Key-value pairs for storing animation metadata such as sprite dimensions, speeds, colors, etc. Supports conditional values based on state.

```anim
metadata {
    spriteWidth: 64
    spriteHeight: 48
    speed: 1.5
    tint: #FF0000
    fireFrame: 3
    @(direction=>l) fireOffsetX: -5
    @(direction=>r) fireOffsetX: 5
    @(level >= 3) damage: 50
    @else damage: 30
    description: "Marine unit"
}
```

**Value types:**
* Integers: `spriteWidth: 64`
* Floats: `speed: 1.5`
* Strings: `description: "Marine unit"` (quoted)
* Colors: `tint: #FF0000` (`#RGB`, `#RRGGBB`, or `#RRGGBBAA`)
* Lists of words: `tags: [beast, wolf]`, read with `getListOrDefault` / `getListOrException`

**Conditional metadata:**
Use `@(state=>value)` to define state-specific values:
```anim
@(direction=>l) fireOffsetX: -5
@(direction=>r) fireOffsetX: 5
@(level >= 3) damage: 50
@default damage: 30
```

Metadata conditions are not checked against `states:`.

**Accessing metadata in code:**
```haxe
var loadedAnim:LoadedAnimation = AnimParser.parseFile(...).loaded();
var stateSelector:AnimationStateSelector = ["direction" => "l"];

// Integer
var fireX = loadedAnim.metadata.getIntOrDefault("fireOffsetX", 0, stateSelector);
var width = loadedAnim.metadata.getIntOrDefault("spriteWidth", 32);

// Float
var speed = loadedAnim.metadata.getFloatOrDefault("speed", 1.0, stateSelector);

// String
var desc = loadedAnim.metadata.getStringOrDefault("description", "Unknown");

// Color (always 0xAARRGGBB: #RGB and #RRGGBB come back opaque, alpha 0xFF)
var tint = loadedAnim.metadata.getColorOrDefault("tint", 0xFFFFFFFF, stateSelector);

// OrException variants throw if key is missing
var dmg = loadedAnim.metadata.getIntOrException("damage", stateSelector);
var spd = loadedAnim.metadata.getFloatOrException("speed");
var col = loadedAnim.metadata.getColorOrException("tint");
```

---

## Animation Block

Each animation block defines a named animation with its properties.

### Naming

The animation name can be specified in the header or in the body:

```anim
// Name in header (compact form, preferred)
animation idle {
    fps: 4
    loop: yes
    playlist { ... }
}

// Name in body (legacy form, still supported)
animation {
    name: idle
    fps: 4
    loop: yes
    playlist { ... }
}
```

Both forms are equivalent. If both are provided, they must match.

### Fields

* `name` - Unique animation name (in body, or as header keyword)
* `fps` - Frames per second for playlist (inherits file-level default if omitted)
* `loop` - Looping behavior: `yes`/`true` (forever), `no`/`false` (no loop), `<number>` (loop N times), or inherits file-level default
* `playlist` - List of frames and events
* `center` - Center point for this specific animation
* `extrapoints` - Points of interest (e.g., particle effects, bullets)
* `filters` - Filter declarations for the animation
* `flipX` / `flipY` - `yes`/`no` — flip all frames horizontally/vertically in place. Sprite keeps the same untrimmed screen footprint; trim offsets and extrapoints auto-mirror. Inherits file-level default

### Compact Shorthand (`anim`)

For simple single-sheet animations, use the `anim` shorthand:

```anim
anim name: "sheetName"
anim name(fps: 10): "sheetName"
anim name(fps: 10, loop: yes): "sheetName"
anim name(loop: 3): "sheetName"
anim name(fps: 10, flipX: yes): "sheetName"
```

This creates a full animation with a single sheet playlist entry. `fps`, `loop`, `flipX`, and `flipY` can be specified as modifiers in parentheses, or inherited from file-level defaults.

---

## Layers

A file with `layers:` draws one clip per layer, bottom first, every one on the same frame of the
animation's timeline: equipment that changes, shadows, glow.

```anim
sheet: "lib/NPCs/guard"
states: direction(se, sw), hat(none, cap)
layers: shadow, body, hat, glow
fps: 5

animation walk {
    loop: yes
    layer body { sheet: "body_walk_${direction}" }
    layer shadow { sheet: "shadow_walk_${direction}" }
    layer hat @(hat != none) { sheet: "hat_${hat}_walk_${direction}" }
    layer glow { sheet: "glow_walk_${direction}" blend: add }
}
```

* The timeline is `timeline: name`, or the first of `layers:` the animation has a block of; its
  frames, durations and events are the animation's.
* Every other layer names frames only, as many as the timeline has; a layer no block matches draws
  nothing, so `@(hat != none)` is how a hat comes and goes.
* `sm.setState("hat", "cap")` changes the hat mid-walk without restarting it; in `.manim`,
  `stateanim("guard.anim", "walk", "hat"=>$hat, …)` does the same on `setParameter("hat", …)`.
* `sm.detachLayer("shadow", mapShadows)` draws the shadow in another object, under every character.
  It hides with the character (the machine or anything above it hidden), and `sm.layer("shadow")
  .visible = false` holds there as among the layers.

The reference has the rules: [Layers](anim-reference.md#layers).

## Playlist Elements

### Sheet Frame

```anim
sheet: "myanimation"
sheet: "myanimation" frames: 1..2
sheet: "myanimation" frames: 1..2 duration: 25ms
sheet: "myanimation" frames: 3..3 offset: 0, -1
sheet: "marine_${direction}_idle"
```

* Uses default `fps` setting when duration not specified
* Takes all frames with the name from the atlas sheet
* `frames: a..b` takes frames `a` to `b` of the name, counted from 0, both included (`frames: 1..2` is the second and third)
* `frames:`, `duration:` and `offset:` each at most once, in any order
* `offset: x, y` draws the line's frames that many pixels over, a nudge of the art; it is applied
  before `flipX`/`flipY`, so a flip mirrors it with the art
* `${stateName}` — State variable interpolation in sheet names (validated against defined states)

### File Frame

```anim
file: "filename.png"
file: "filename.png" duration: 100ms
file: "filename.png" offset: 1, 0
```

Loads and plays a single frame PNG image.

### Events

```anim
event <name>
event <name> x,y
event <name> random x,y,radius
```

* bare `event <name>` - fires a trigger event with that name (there is no `trigger` keyword: `event <name> trigger` is a parse error)
* `x,y` - fires point event at coordinates
* `random x,y,radius` - fires event at random point within radius of (x,y)

**Event metadata** — events can carry typed metadata in a block:

```anim
event impact { damage:int => 50, type => "physical", color => #FF0000 }
event spawn { count:int => 3, speed:float => 1.5 }
```

Metadata supports typed values: `key => val` (string), `key:int => N`, `key:float => N`, `key => true`/`false` (bool), `key => #RRGGBB` (color). The game receives every value as a string (`TriggerData`): a bool as `"1"` or `"0"`.

---

## Extra Points

Extra points are named coordinates where other animations or code interacts with sprites. They can represent impact points, bullet sources, particle effect origins, etc.

```anim
extrapoints {
    fire: 5, -19
    @(direction=>l) targeting: -1, -12
    @(direction=>r) targeting: 5, -12
}
```

Coordinates support `$constant` references:

```anim
@final FIRE_Y = -19

extrapoints {
    fire: 5, $FIRE_Y
}
```

---

## Filters

Animation blocks can declare typed filters that are applied at runtime. Filters support state conditionals.

### Supported filter types

| Filter | Syntax | Description |
|--------|--------|-------------|
| `tint` | `tint: #RRGGBB` | Color multiply (sets Drawable.color) |
| `brightness` | `brightness: <float>` | Lightness adjustment (0=black, 1=normal) |
| `saturate` | `saturate: <float>` | Saturation (0=grayscale, 1=normal) |
| `grayscale` | `grayscale: <float>` | Desaturation (0=none, 1=full grayscale) |
| `hue` | `hue: <float>` | Hue rotation angle |
| `outline` | `outline: <size>, #color` | Stroke outline |
| `pixelOutline` | `pixelOutline: #color` | Pixel-level outline |
| `replaceColor` | `replaceColor: [#src1, #src2] => [#dst1, #dst2]` | Color replacement |
| `none` | `none` | Clear all filters |

### Animation-level filters

Applied to the whole animation when it plays. Supports state conditionals.

```anim
animation idle {
    fps: 4
    loop: yes
    playlist { sheet: "marine_idle" }
    filters {
        tint: #FF4444
        brightness: 0.8
        @(level >= 3) outline: 2.0, #FFFF00
        @else pixelOutline: #00FF00
        replaceColor: [#FF0000, #00FF00] => [#0000FF, #FFFF00]
    }
}
```

An animation has one `filters { }` block: a second replaces the first.

### Playlist-level filters (per-frame)

`filter` entries inside a playlist act as state changes — they set or clear the active filter for subsequent frames.

```anim
animation hit {
    fps: 10
    playlist {
        sheet: "marine_hit_01"
        filter tint: #FF0000
        sheet: "marine_hit_02"
        filter none
        sheet: "marine_hit_03"
    }
}
```

`filter none` reverts to the animation-level filter (or clears if none defined).

Each `filter` line replaces the one before it; they do not add up. A line sets both the filter and the tint: a `filter tint:` line keeps the animation's own filter, any other filter line keeps the animation's own tint, and `filter none` gives both back. Below, `frame_01` is drawn with the outline and the animation's tint, not red:

```anim
playlist {
    filter tint: #FF0000
    filter outline: 1.0, #FFFFFF
    sheet: "frame_01"
    filter none
    sheet: "frame_02"
}
```

---

## Conditionals Based on State

Conditionals filter which animation, playlist, extrapoint, or metadata entry applies based on state values.

### Basic syntax

```anim
@(state=>value)             // Match when state equals value
@(state != value)           // Negation: match when state does NOT equal value
@(state=>[v1,v2,v3])       // Multi-value: match when state is any of v1, v2, v3
@(state != [v1,v2])         // Negated multi-value: match when state is NOT v1 or v2
@(state >= 3)               // Greater than or equal (numeric comparison)
@(state <= 3)               // Less than or equal
@(state > 3)                // Strictly greater than
@(state < 3)                // Strictly less than
@(state => 1..5)            // Range match (1 <= state <= 5, inclusive)
@else                       // Matches when preceding @() didn't match
@else(state=>value)         // Else-if with condition
@default                    // Final fallback (matches everything)
```

### Animation-level conditionals

```anim
animation attack @(direction=>l) @(color=>red) {
    ...
}

animation special @(direction != l) {
    ...
}
```

Only applied when the state conditions match. Multiple `@()` blocks on the same element are combined with AND logic.

### Extrapoint conditionals

```anim
extrapoints {
    @(direction=>l) fire: -2, -2
    @(direction=>r) fire: 2, -2
    @(direction=>[l,r]) targeting: 0, -12
    @(level >= 3) bonus: 5, 5
    @else bonus: 0, 0
    @default fallback: 10, 10
}
```

### Metadata conditionals

```anim
metadata {
    @(direction=>l) fireOffsetX: -5
    @(direction != l) fireOffsetX: 5
    @(level => 1..5) damage: 30
    @(level >= 6) damage: 50
    @default damage: 10
}
```

### Playlist conditionals

```anim
playlist @(direction=>l) {
    sheet: "marine_l_walk"
}
playlist @(direction=>r) {
    sheet: "marine_r_walk"
}
```

---

## State Variable Interpolation

Use `${stateName}` in sheet names to dynamically insert state values:

```anim
states: direction(l, r)

animation walk {
    playlist {
        sheet: "marine_${direction}_walk"
    }
}
```

When `direction` is `l`, this becomes `marine_l_walk`.
When `direction` is `r`, this becomes `marine_r_walk`.

State references are validated against defined states — using an undefined state name produces an error. The old `$$state$$` syntax is not recognised: it stays in the name as written, so no frames are found for it when the animation is loaded.

---

## Complete Example

```anim
sheet: crew2
allowedExtraPoints: [fire, targeting]
states: direction(l, r)
center: 32,48
fps: 20

@final FIRE_Y = -19

metadata {
    spriteWidth: 64
    spriteHeight: 48
    speed: 1.5
    tint: #FF0000
    @(direction=>l) fireOffsetX: -5
    @(direction=>r) fireOffsetX: 5
}

animation idle {
    fps: 4
    loop: yes
    playlist {
        sheet: "marine_${direction}_idle"
    }
    extrapoints {
        @(direction=>l) targeting: -1, -12
        @else targeting: 5, -12
    }
}

animation fire-up {
    loop: 2
    playlist {
        sheet: "marine_${direction}_shooting_u"
        event fire
    }
    extrapoints {
        fire: 5, $FIRE_Y
    }
}

animation walk {
    fps: 8
    loop: yes
    playlist {
        sheet: "marine_${direction}_walk"
    }
}

animation special-attack @(direction=>l) {
    fps: 12
    playlist {
        sheet: "marine_l_special"
    }
}

animation special-attack @(direction=>r) {
    fps: 12
    playlist {
        sheet: "marine_r_special"
    }
}

// Compact shorthand for simple animations
anim stand(fps: 1, loop: yes): "marine_l_standing"
```

---

## Haxe Usage Examples

### Loading and Creating AnimationSM

The `resourceLoader` below is the game's `ResourceLoader`: a screen or an actor it makes
gets it as `screenManager.loader`, code given only a `MultiAnimBuilder` as
`builder.resourceLoader`. Both are public, no `@:privateAccess` needed.

```haxe
import bh.stateanim.AnimParser;
import bh.stateanim.AnimParser.AnimationStateSelector;
import bh.stateanim.AnimationSM;

// Load and parse the .anim file
var parsed = resourceLoader.loadAnimParser("marine.anim");

// Create initial state selector
var stateSelector:AnimationStateSelector = [];
for (key => values in parsed.definedStates) {
    stateSelector.set(key, values[0]); // Set first value as default
}

// Create the animation state machine
var animSM:AnimationSM = parsed.createAnimSM(stateSelector);

// Add to scene
scene.addChild(animSM);
animSM.setScale(3.0);
```

### Playing Animations

```haxe
// Play a specific animation
animSM.play("idle");

// Play an animation and do something when it finishes
animSM.play("fire-up");
animSM.onFinished = () -> {
    animSM.play("idle");
};

// Check if animation has finished
if (animSM.isFinished()) {
    animSM.play("walk");
}

// Get current animation name
var currentAnim = animSM.getCurrentAnimName();
```

### Handling Animation Events

```haxe
animSM.onAnimationEvent = (event) -> {
    switch event {
        case Trigger(name):
            trace('Event triggered: $name');
        case TriggerData(name, meta):
            trace('Event $name with metadata');
            var damage = meta.get("damage"); // String value
        case PointEvent(name, point):
            var globalPoint = animSM.localToGlobal(point.toPoint());
            // Spawn effect at globalPoint
    }
};
```

### Accessing Metadata

```haxe
// Access metadata with state selector
var fireOffsetX = parsed.metadata.getIntOrDefault("fireOffsetX", 0, stateSelector);

// Access metadata without state (for non-conditional values)
var spriteWidth = parsed.metadata.getIntOrDefault("spriteWidth", 32);
var description = parsed.metadata.getStringOrDefault("description", "Unknown");

// Float metadata
var speed = parsed.metadata.getFloatOrDefault("speed", 1.0, stateSelector);

// Color metadata
var tint = parsed.metadata.getColorOrDefault("tint", 0xFFFFFF, stateSelector);
```

### Changing States at Runtime

```haxe
// Update state selector
stateSelector.set("direction", "r");

// Recreate animation with new state
animSM = parsed.createAnimSM(stateSelector);
```

### Manual Animation Update

```haxe
// Create externally driven animation
var animSM = parsed.createAnimSM(stateSelector);
animSM.externallyDriven = true;

// In your game loop, manually update the animation
function update(dt:Float) {
    animSM.update(dt);
}
```

---

## Inline Construction via .manim (stateAnim construct)

For simple state animations that don't need the full `.anim` file format, you can define animations inline in `.manim` files using `stateAnim construct`. This creates an `AnimationSM` directly from sheet references without a separate `.anim` file.

```manim
stateAnim construct("initialState",
  "state1" => sheet "sheetName", tileName, fps, loop
  "state2" => sheet "sheetName", tileName, fps
)
```

See [docs/manim.md](manim.md#stateanim-construct) for full syntax details.

**When to use `.anim` vs `construct`:**
* Use `.anim` files for complex animations with events, extra points, metadata, state interpolation (`${state}`), and playlist features
* Use `construct` for simple ad-hoc animations with a few states that only need sheet, FPS, and loop settings
