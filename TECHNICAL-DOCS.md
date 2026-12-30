Technical docs
--------------

This document provides a high-level overview of the technical architecture and implementation details of hx-multianim. For the `.manim` language reference, see [docs/manim.md](docs/manim.md).

## Architecture Overview

The library has three main layers:

1. **Parser** (`MacroManimParser.hx`) — Parses `.manim` files into an AST of `Node` structures using a hand-written recursive-descent parser
2. **Builder** (`MultiAnimBuilder.hx`) — Resolves the AST: evaluates expressions, resolves references, builds the h2d scene graph at runtime
3. **Macro CodeGen** (`ProgrammableCodeGen.hx`) — Uses `MacroManimParser` at compile time and generates typed Haxe classes

```
.manim file
    │
    ├──► MacroManimParser (runtime) ──► Node AST ──► MultiAnimBuilder ──► h2d scene graph
    │                                                                      (runtime)
    └──► MacroManimParser (compile-time) ──► ProgrammableCodeGen ──► generated Haxe classes
                                                                      (compile-time)
```

## The Heaps fork

`haxe_libraries/heaps.hxml` pins a commit of [rokodel-ai/heaps](https://github.com/rokodel-ai/heaps), branch
`compat/hldx-1.15`: upstream's `master`, unchanged, with our own commits last. Keep it so, one commit a fix, and an
update is a rebase, where a fix that upstream has taken falls away by itself:

```sh
git fetch upstream                      # https://github.com/HeapsIO/heaps.git
git tag pin-<old sha>                   # the commit pinned now stays reachable after the rebase
git rebase upstream/master
git push origin pin-<old sha> && git push --force-with-lease origin compat/hldx-1.15
```

Then put the new commit in `haxe_libraries/heaps.hxml` (three times) and run `test.bat run` and `test.bat 3d`. Our commits:

- **Guard background window creation on older hldx bindings**: DirectX builds with HashLink 1.15.
- **Bypass HMD material setters individually for Haxe 4**: a cached PBR material is cloned without side effects.
- **Set the shadow globals on frames without a shadow pass**: with shadows off, or the last caster gone, what is lit
  read a disposed shadow map ("Missing texture" on DirectX).

What the engine changes in Heaps for every game, whichever Heaps it uses, is not there but in build macros
(`AtlasMacroInit.init()`).

## Parser

`MultiAnimParser.parseFile()` is the public entry point — a thin facade that delegates to `MacroManimParser.parseFile()`. The parser is a **hand-written recursive-descent parser** using `peek()` / `advance()` / `match()` / `expect()`. The same parser runs at both compile time (via macros) and runtime. An earlier implementation used a modified fork of hxparse; that has been fully removed.

**Key classes:**
- `MacroManimParser` — hand-written parser for `.manim` files (runs compile-time and runtime)
- `MultiAnimParser` — facade retained for API compatibility; delegates to `MacroManimParser`
- `AnimParser` — separate hand-written parser for `.anim` state animation files

**Doc comments and exports:** the lexer drops comments, except that it lists each `///` (its text, line, the index of the token after it, whether a token ended on its line before it) beside the token stream; the parser attaches them where a root block, a parameter or an enum choice is parsed (`leadingDoc`/`trailingDoc`) and ignores the rest, so no token rule changes. `#name export kind` is read in `parseNodes` before the kind. Both are kept on the parse (`Node.doc`/`exported`, `Definition.doc`/`choiceDocs`, `MultiAnimResult.exports`) and read through `MultiAnimResultTools`; nothing in the builder or codegen acts on them.

**Error types:**
- `InvalidSyntax` (extends `bh.base.ParseError`) — Semantic errors (e.g., unknown variable, duplicate name)
- `MultiAnimUnexpected` — Syntax errors (unexpected token)

## Builder

`MultiAnimBuilder` resolves parsed nodes into h2d objects. Key concepts:

### BuilderResult

Returned by `buildWithParameters()`. Contains the built h2d object tree and provides access to named elements, slots, dynamic refs, and updatables.

**Key methods:**
- `getUpdatable(name)` / `getUpdatableByIndex(name, index)` — Access named elements for runtime updates
- `getSlot(name, ?index)` — Access slot containers (`SlotHandle`)
- `getDynamicRef(name)` — Access dynamic ref sub-results (`BuilderResult`)
- `setParameter(name, value)` — Update parameters (incremental mode only)
- `beginUpdate()` / `endUpdate()` — Batch parameter changes
- `getSingleItemByName(name)` — Get raw h2d.Object by name

### Incremental Mode

When `buildWithParameters(..., incremental: true)` is used, the builder builds the conditional branches that match and tracks expression-dependent properties. A branch that does not match at build time is deferred: an empty placeholder whose content is built the first time it is shown. A branch hidden later is taken out of the scene graph (not made invisible) and put back when shown again. Calling `setParameter()` then re-evaluates conditionals and expressions without rebuilding the tree.

**Tracked properties:** text content, color, size, position, alpha, tint, filters, visibility.

### Slot System

Slots (`#name slot`) create containers whose content can be swapped at runtime via `SlotHandle`:
- `setContent(obj)` — Hides default children, adds replacement
- `clear()` — Removes replacement, restores defaults
- `getContent()` — Returns current replacement or null

Indexed slots (`#name[$i] slot`) inside repeatables create per-iteration containers: `getSlot("name", 0)`, `getSlot("name", 1)`, etc. Mismatched access (index on non-indexed or vice versa) throws.

**Parameterized slots** (`#name slot(param:type=default, ...)`) add visual state management to slots. The slot body supports conditionals (`@(param=>value)`) and expressions (`$param`). Content added via `setContent()` goes into a separate `contentRoot` while slot decorations remain visible. `SlotHandle.setParameter("name", value)` drives incremental visual updates. In codegen, parameterized slots delegate to runtime via `ProgrammableBuilder.buildParameterizedSlot()`.

### Dynamic Ref System

Dynamic refs (`dynamicRef(name, params)`) embed programmables with incremental mode enabled automatically. The sub-result is stored and accessible via `getDynamicRef("name")`. This enables runtime parameter updates on embedded elements without rebuilding.

### Coordinate Systems

Beyond basic `x, y` pixel offsets, the builder resolves two coordinate systems declared in element bodies:

- **Grid** — `grid: spacingX, spacingY` enables `$grid.pos(col, row)` positioning. Properties: `$grid.width`, `$grid.height`.
- **Hex** — `hex: pointy|flat(w, h)` enables `$hex.cube(q, r, s)`, `$hex.corner(index, scale)`, `$hex.edge(dir, scale)`, `$hex.offset(col, row, even|odd)`, `$hex.doubled(col, row)`. Properties: `$hex.width`, `$hex.height`.

Both support named variants (`grid: #name spacingX, spacingY`), value extraction (`.x`, `.y`), and the `.offset(dx, dy)` suffix to add pixel offsets to any coordinate expression.

**Context properties:** `$ctx.width`, `$ctx.height`, `$ctx.random(min, max)`, `$ctx.font("name").lineHeight`, `$ctx.font("name").baseLine` provide build-context values in expressions.

**Layout system:** `MultiAnimLayouts` resolves `layout(name [, index])` references to positions from Single, List, Sequence, and Grid layout definitions.

### Transition Declarations

```manim
#button programmable(status:[normal,hover]=normal) {
    transition { status: crossfade(0.1, easeOutQuad) }
    ...
}
```

A `transition { }` block inside a programmable declares animated transitions for parameter-triggered visibility changes. When `setParameter()` changes a value, matching/unmatching branches animate via TweenManager instead of instant toggling. Types: `none`, `fade(duration, ?easing)`, `crossfade(duration, ?easing)`, `flipX(duration, ?easing)`, `flipY(duration, ?easing)`, `slide(direction, duration, ?distance, ?easing)`.

Requires TweenManager (auto-injected via `ScreenManager.buildFromResource()`; also injectable via `BuilderResult.setTweenManager()`). Falls back to instant without TweenManager. Implementation: `CodegenTransitionHelper.hx`.

## Language Elements

`.manim` language constructs beyond the core programmable/element system.

### @final Constants

`@final name = expr` declares an immutable named constant, usable as `$name` in expressions and coordinates. Scoped to the enclosing `{ }` block. Supports numeric, string, color, bool, and array values. Avoids repeating magic numbers across a programmable.

### Import System

`import "file.manim" as "name"` allows cross-file references. Imported programmables are referenced via `staticRef(external("name"), target)` and `dynamicRef(external("name"), target, params)`. Enables modular `.manim` file organization.

### Rich Text & Markup

`richText(font, text, color, ...)` creates `h2d.HtmlText` with BBCode-style `[tag]...[/]` markup converted by `TextMarkupConverter`:
- `[styleName]...[/]` — applies named style (requires `styles: { name: color(#hex) font("name") }`)
- `[img:name]` — inline image (requires `images: { name: tileSource }`)
- `[align:left|center|right]...[/]` — paragraph alignment
- `[link:id]...[/]` — clickable link
- `[[` — literal `[` escape

Codegen generates per-style setters: `setStyleColor_<name>()`, `setStyleFont_<name>()`, `setImageTile_<name>()`.

### Graphics & Pixels

Two primitive drawing elements:
- **`graphics(color, lineWidth) { ... }`** — creates `h2d.Graphics` with shapes: `rect`, `circle`, `ellipse`, `arc`, `line`, `roundrect`, `polygon`. Supports conditional color via ternary expressions. Each shape takes an optional last argument `edge: rough(amount, step[, seed: n]) fringe(length, step[, seed: n])` (either or both; `PositionedGraphicsElement.edge`, a `GraphicsEdge`). A shape with an edge is drawn by `bh.base.RoughEdge` from both backends (builder `drawRoughGraphicsElement`, codegen `roughGraphicsElementExpr`, the values resolved into a `RoughEdgeSpec`): the outline is cut into pieces (a rect's 4 sides, a curve sampled about every 1.5 px), a point every `step` px along each piece, moved along its normal by a hash of (seed, piece, index), so it draws the same every time and on every target; the fringe's tufts are triangles pointing outward (by the outline's signed area), on a line on both sides. The edge's params are tracked like the shape's own (`ParamRefs.graphicsEdge`). A draw is one walk along each piece (`at` and the tufts carry on from where the last point stood: `searchSteps` counts the steps) and allocates nothing once its static flat buffers (`src`/`pieceStart`, the moved `mx`/`my`/`md`/`movedStart`) have grown to the largest shape (`bufferGrowths`); codegen's redraw takes `RoughEdgeSpec.shared(…)` (`creationCount` stays) and gives a polygon corner by corner (`beginPolygon`/`polygonPoint`/`endPolygon`), not as a fresh array. A filled shape's `amount` past half its `step` (or a curve's radius) can make the moved outline cross itself: documented, not prevented.
- **`pixels(...)`** — pixel-perfect primitives: `pixel`, `line`, `rect`, `filledRect`.

### Tilegroup

`tilegroup` is a GPU-batched container that merges `bitmap`, `ninepatch`, `pixels`, `point`, and `repeatable`/`repeatable2d` children into a single `h2d.TileGroup` draw call. Used for performance-critical rendering (HP bars, tile maps, minimap elements).

### Flow Advanced Features

Beyond basic `flow(horizontal|vertical)` layout:
- `overflow: expand|limit|scroll|hidden` — content overflow behavior
- `fillWidth: true`, `fillHeight: true` — stretch to parent
- `reverse: true` — reverse child order
- `horizontalAlign: left|right|middle`, `verticalAlign: top|bottom|middle` — default child alignment

Per-element annotations override layout for individual children:
- `@flow.halign(left|right|middle)`, `@flow.valign(top|bottom|middle)` — per-child alignment
- `@flow.offset(x, y)` — pixel offset within flow
- `@flow.absolute` — remove from layout (overlay positioning)

Parse-time validation ensures `@flow.*` annotations are inside a flow ancestor.

### Particles

Full particle system via `particles { }` element. Key concepts:

- **Emission:** `emit: point(...)`, `cone(...)`, `box(...)`, `circle(...)`, `path(pathName)` with named parameters for distance, angle, spread
- **Lifetime:** `maxLife`, `fadeIn`, `fadeOut`, `count`, `loop`
- **Motion:** `speed`, `gravity`, `gravityAngle`, `forwardAngle`, size/velocity curves
- **Color stops:** `colorStops: 0.0 #FF0000, 0.5 #00FF00 easeInQuad, 1.0 #0000FF` — per-stop easing interpolation
- **Force fields:** `forceFields: [turbulence(...), wind(...), vortex(...), attractor(...), repulsor(...), pathguide(...)]`
- **Sub-emitters:** `subEmitters: [{ groupId: "sparks", trigger: ondeath, probability: 0.8 }]` — particles spawning child particles on lifecycle events
- **Bounds:** `bounds: kill, box(x, y, w, h)` — kill zones and containment
- **Animation:** `animFile`, `animSelector`, lifetime-driven animation state changes
- **Angle units:** `deg`, `rad`, `turn` suffixes; direction constants (`up`, `down`, `left`, `right`)

Runtime API: `group.emitBurst(count)`, `group.addForceField(ff)`, `group.removeForceFieldAt(i)`, `group.clearForceFields()`.

## UIElements

UI elements implement the `UIElement` interface for event handling within the screen system.

**Key interfaces:**
- `UIElement` — Base interface for all interactive UI elements
- `StandardUIElementEvents` — Standard event emission (UIClick, UIEntering, UILeaving, etc.)
- `UIElementIdentifiable` — Opt-in interface exposing `id`, `prefix`, and `metadata`
- `UIElementSubElements` — For composite elements that contain child UIElements
- Capability interfaces: `UIElementText`, `UIElementNumberValue`, `UIElementFloatValue`, `UIElementListValue`, `UIElementDisablable`, `UIElementCursor`, `UIElementSelectable`

**Element types:** Button, Checkbox, Slider, RadioButtons, ScrollableList, Dropdown, Tabs, TextInput, ProgressBar, Draggable, InteractiveWrapper

### Settings Pass-Through

`UIScreenBase` helper methods (`addButton`, `addSlider`, etc.) classify each setting as:
1. **Control** — consumed by UIScreen (e.g. `buildName`, `panelMode`)
2. **Behavioral** — set on the UI object (e.g. `min`, `max`, `autoOpen`)
3. **Pass-through** — forwarded as `extraParams` to the programmable builder
4. **Prefixed pass-through** — dotted keys like `item.fontColor` route to sub-builders in multi-programmable components (dropdown, scrollableList)

Unknown pass-through params are validated by `MultiAnimBuilder.updateIndexedParamsFromDynamicMap()`, which throws with the programmable name and available parameters.

### Elements handling by UIScreen

If elements are not showing or reacting to events, check if they have been added to UIScreen's elements.

### Interactive Wrapper

`UIInteractiveWrapper` wraps `MAInteractive` objects as UIElements. It implements `UIElementIdentifiable` to expose `id`, `prefix`, and typed `metadata` (a `BuilderResolvedSettings` map with `RSVString/RSVInt/RSVFloat/RSVBool/RSVColor` values).

Interactive metadata is declared in `.manim`: `interactive(w, h, id, key => val, key:int => N)`. Event filtering: `events: [hover, click, push]` controls which events are emitted.

Screen methods for managing interactives:
- `addInteractive(obj, prefix)` — Wraps a single MAInteractive
- `addInteractives(result, prefix)` — Wraps all interactives from a BuilderResult
- `removeInteractives(prefix)` — Removes wrappers by prefix
- `getInteractive(id)` — O(1) map lookup by id
- `getInteractivesByPrefix(prefix)` — All wrappers with a given prefix

Events: `UIInteractiveEvent(event, id, metadata, pointer)` (`pointer`: the `Pointer` that made it, the mouse or a finger) where event is `UIClick`, `UIEntering`, `UILeaving`, `UIPush`, `UIClickOutside`.

### Dropdown

Dropdown control consists of a closed-like button and scrollable panel. The dropdown moves the panel to a different layer and keeps position in sync with `PositionLinkObject`. Uses incremental `BuilderResult` with `setParameter("status", ...)` and `setParameter("panel", "open"/"closed")`.

### UIRichInteractiveHelper

Auto-wires `interactive()` elements to a Normal→Hover→Pressed→Disabled state machine. Two metadata keys: `autoStatus => "status"` for screen-level auto-wiring (zero boilerplate — `addInteractives()` detects it and handles events via `dispatchScreenEvent()`), and `bind => "status"` for manual wiring (e.g., `UICardHandHelper`). `register(result, ?prefix, metadataKey)` scans interactives for the given key (default: `"bind"`). `handleEvent(event)` drives state transitions via `setParameter()` on the parent `BuilderResult`. `setDisabled(id, bool)` toggles disabled state. `hasBinding(id)`, `unregisterByPrefix(prefix)`, `bind()`/`unbind()`/`setParameter()`/`getSource(interactiveId)` for manual control. Collision detection throws if an interactive is managed by both `autoStatus` and `bind`.

### UITooltipHelper

Screen-driven tooltip system. `startHover(id, buildName, ?params)` starts a delay timer; after the delay, the tooltip is built from a `.manim` programmable and displayed. `cancelHover(id)` / `hide()` remove it.

Configuration: delay, position (`Above`/`Below`/`Left`/`Right`), offset, layer. Per-interactive overrides: `setDelay()`, `setPosition()`, `setOffset()`. `updateParams(params)` for incremental parameter updates on active tooltips; `rebuild(?params)` for full rebuild. Optional TweenManager fade-in/fade-out via `TooltipDefaults { ?fadeIn, ?fadeOut }`.

### UIPanelHelper

Screen-driven panel popups. `open(id, buildName, ?params)` builds and positions a panel; `close()` removes it. Close modes: `OutsideClick` (auto-close on click outside) and `Manual`. Auto-registers panel interactives with prefix for event routing.

Multi-panel support via named slots: `openNamed(slot, ...)`, `closeNamed(slot)`, `closeAllNamed()`, `isOpenNamed(slot)`, `getNamedPanelResult(slot)`. Fires `UICustomEvent(EVENT_PANEL_CLOSE, interactiveId)` on close. Optional TweenManager fade via `PanelDefaults { ?fadeIn, ?fadeOut }`.

### UIMultiAnimTabs

Tab bar with per-tab content management. `beginTab()`/`endTab()` bracket content registration per tab — screen elements added between these calls are routed to the active tab's container via the `ContentTarget` interface.

Settings: `buildName` (tab bar programmable), `tabButtonBuildName` (tab button programmable), `tabButton.*` (prefixed to tab buttons), `tabPanel.width`/`tabPanel.height`, `tabPanel.contentRoot` (names a `#point` element for relative coordinate mode — each tab gets its own `h2d.Layers` at the point's position). Events: `UIChangeItem(index, items)`.

### UIMultiAnimTextInput & UITabGroup

`UIMultiAnimTextInput` wraps `h2d.TextInput` inside a `.manim` programmable frame. Requires a programmable with `status:[normal,hover,focused,disabled]=normal`, `placeholder:bool=true`, and `#textArea point` (insertion position).

Settings: `font`, `fontColor`, `cursorColor`, `selectionColor`, `placeholder`, `maxLength`, `multiline`, `readOnly`, `disabled`, `filter` (`numeric`/`alphanumeric`/`none`), `inputWidth`, `tabIndex`. Events: `UITextChange(text)`, `UITextSubmit(text)`, `UIFocusChange(focused)`.

`UITabGroup` provides Tab/Shift+Tab focus cycling between text inputs. `enableTabNavigation(Autowire)` handles Tab key automatically. `tabIndex` setting controls ordering (auto-assigned if omitted). `enterAdvances` flag advances focus on Enter.

### UIMultiAnimDraggable

Drag-and-drop system with slot integration. `addDropZonesFromSlots("baseName", builderResult, ?accepts)` batch-creates drop zones from slot handles. `createFromSlot(slot)` creates draggables from slot content, tracking `sourceSlot` for return. `swapMode` swaps contents when dropping onto an occupied slot. Zone highlight callbacks: `onDragStartHighlightZones`, `onDragEndHighlightZones` on the draggable; `DropZone.onZoneHighlight` for per-zone hover state.

### Progress Bar

Display-only component (`UIMultiAnimProgressBar`). Built once, incrementally, when made; `setIntValue` changes `value` in place, and it falls back to a whole rebuild on every change once `setParameter("value")` throws `untracked_param`. Screen helper: `addProgressBar(builder, settings, initialValue)`. Implements `UIElement`, `UIElementNumberValue` and `UIElementSyncRedraw`.

### CursorManager

Static cursor registry (like `FontManager`). Pre-registers Heaps cursors: `default`, `pointer`/`button`, `move`, `text`, `hide`/`none`. Custom cursors via `registerCursor(name, cursor)`. `setDefaultInteractiveCursor(cursor)` sets the global default for UI elements (defaults to pointer). `setDefaultCursor(cursor)` for the fallback when not hovering any element.

Per-interactive state cursors via metadata: `cursor => "pointer"`, `cursor.hover => "move"`, `cursor.disabled => "default"`. All built-in UI components (Button, Checkbox, Slider, Dropdown, TabButton, ScrollableList) implement `UIElementCursor`. Controller plumbing in `UIDefaultController.handleMove()` calls `hxd.System.setCursor()`.

## Runtime Systems

Systems that run in the game loop and coordinate multiple subsystems.

### TweenManager

Lightweight tween system (`src/bh/base/TweenManager.hx`) owned by `ScreenManager`, updated in `ScreenManager.update(dt)`. Animates `h2d.Object` properties via `TweenProperty` enum: `Alpha`, `X`, `Y`, `ScaleX`, `ScaleY`, `Scale`, `Rotation`, `Custom(getter, setter, to)`.

**Core API:** `tween(obj, duration, properties, easing)`, `createTween(...)` (deferred start), `sequence([t1, t2])` (sequential), `group([t1, t2])` (parallel). Convenience: `fadeIn()`, `fadeOut()`, `moveTo()`, `scaleTo()`. Cancellation: `cancel(tween)`, `cancelAll(target)`, `cancelAllChildren(root)`, `clear()`.

**Key behaviors:** `skipFirstDt = true` prevents stutter after scene graph changes. Sequence overflow passes leftover dt to the next tween. Cancelled tweens do not fire `onComplete`.

### Clock

`bh.base.Clock`, one per `ScreenManager` (`screenManager.clock`): `paused` and `scale` (1 at full speed, never below 0), with listeners (`addListener(clock -> …)`, `removeListener`) told of every change. A signal, not a brake: nothing in the engine stops because of it. The DevBridge's `pause` sets `paused`; a game's own pause menu and slow motion set `paused` and `scale` themselves; a service that must follow the game (a sound layer pausing with it, pitching with slow motion) listens.

### Audio

`bh.audio.Audio` (`src/bh/audio/`), one per `ScreenManager` (`screenManager.audio`), stepped from `ScreenManager.update(dt)`. The game plays sounds by name, `audio.play("fx.hit")`, and what a sound is comes from the `#name sounds { }` blocks of the files the screen manager loads (`buildFromResource` calls `audio.addBanks(builder)`, a bank per block, replaced on reload; `docs/manim.md` "Sounds"). The service does everything above the files: the variant by the block's parameters (`set(param, label)`; the first `@()` that matches in file order, else the default), the cooldown, the `voices` limit with `steal: oldest | quietest | none`, the layers each with its pick (random, a shuffle bag, a turn), its volume and pitch rolled (dB to linear at play), its delay (kept in `pending` until `update` passes it) and its chance; a play is a `SoundInstance` (its voices, `isAlive`, `stop(?fade)`), listed in `instances` while alive. `randomFunc` is every roll.

**A held sound** (`loop: yes` on a layer, `on: stop` on a layer): `rollLayer` passes a layer's `loop` to the backend's `VoiceStart` and `play` skips the `on: stop` layers, giving the instance an `onStop` closure instead; `SoundInstance.stop()` stops its voices and calls it, and `startStopLayers` rolls and starts those layers as the others were (their delay through `pending` with `release: true`, started even though the instance is stopped). The instance is then `isReleasing()` while they play: not alive, so its `voices` slot is free and `stop(name)`/`stopAll` pass it by, but listed in `instances` until `isDone()`. `cut()` stops everything and forgets the pending stop layers: `removeBank` (and so `addBank` of the same name, a reload) cuts the bank's plays, so a hum never outlives the block that made it. `setPitch(rate)` and `setVolume(gain, ?fade)` keep the factors on the instance and set them on every voice, those added later too (`addVoice`), through `AudioVoice.setPitch`/`setGain` (the Heaps voice multiplies the rolled pitch, the bus's and its own into one `Pitch` effect; the log voice writes `pitch`/`volume` lines). `playAmbience(name, ?fade)`/`stopAmbience`/`ambiencePlaying` hold one sound beside the music as `playMusic` does a track, through `play`, so its bank's rules (voices, variants, stop layers) hold.

**The mix** (`#name mix { }`, `addMix`, taken by `addBanks` too): the buses (`voices` each), the VCAs (`setVca(name, 0..1)`, multiplied into every bus they name) and the snapshots (`snapshot(name, on)`: per bus `pause`, a level in dB, a low-pass share, `pitch clock`, with a `fade` for its levels). `busState(bus)` folds them into one `BusState` per bus (the VCAs' product times the dB sum of the snapshots on, paused if any says so, the lowest low-pass, the clock's scale where `pitch clock`) and `setBus` hands it to the backend whole whenever anything of it changes, with the fade of what changed. The clock (`audio.clock`, the screen manager's) puts the `paused` snapshot on and off with its pause, pauses every bus when the mix has none, and re-pitches the `pitch clock` buses as its scale changes (never below `MIN_PITCH`). Every bus the backend hears of (the mix's, a bank's, the default one of the sounds that name none) is set once when first seen. `addMix` with the name the mix already has (a reload) keeps the levels of the VCAs the new block still has and the snapshots on that it still has; another name replaces the mix whole (every VCA at 1, no snapshot on).

**Sound with no code.** `UIScreenBase.dispatchScreenEvent` plays the widgets' sounds before anything else hears the event (`playWidgetSound`): the event's key (`UIHover(true)` hover, `UIClick` click, `UIToggle` toggle, `UIChangeValue`/`UIChangeItem` change, `UIOpen`, `UIClose`; a slider's float is silent beside its int) and the widget's own `sound.<key>` setting, read through `UIElementRootSettings` (button, checkbox, dropdown, slider) or an interactive's metadata, go to `audio.playUi(key, ?own)`: the setting's sound, `none`, or `ui.<key>` when the `ui` bank has it. An interactive's events arrive as `UIInteractiveEvent(inner, id, metadata)` and are keyed by `inner`, so every interactive the screen registered (a panel's, a card hand's cards) plays `ui.click` on its click unless its metadata says `sound.click => none`; its `UIEntering` has no key, so its hover is silent. An `.anim`'s `sounds { }` (`AnimParser.sounds`) is given to the machine by `createAnimSM` with the loader's audio (`ResourceLoader.getAudio()`, the screen manager's own set on its loader), and `AnimationSM.fireAnimationEvent` plays the event's sound after the handler and the listeners. The block's `hold anim: "…"` lines (`AnimParser.holds`, checked against the file's animation names after the parse) go to `animSM.holds`: `play()` calls `updateHold()`, which keeps the held sound when the animation playing asks for the same one and otherwise stops it (`releaseHold`) and plays the new one into `heldSound`; `onRemove` releases it and `onAdd` holds it again, and `setStates` releases it when the reload leaves no animation playing. Ambience: `UIScreenBase.screenAmbience` (read from `ambience =>` beside `music =>` in `readMusicSetting`) and `ScreenManager.applyScreenAudio`, which resolves both through `screenAudioFor(mode, of)` and calls `playAmbience`/`stopAmbience` as it does `playMusic`/`stopMusic`. Music: a `music` block's tracks (`addMusic`, `playMusic(name, ?crossfade)` stops the one playing over the crossfade and starts the next with a fade in, `stopMusic`, `musicPlaying`); `UIScreenBase.screenMusic` (read from the first builder result added whose root settings say `music =>`, or set from code; not `music`, which a screen may use for a control of its own) and `ScreenManager.applyScreenAudio`, called from `notifyScreenChange` on every mode change: the `dialog` snapshot on under a dialog when the mix has one, and `musicFor(mode)` (a dialog's own else its caller's; a single's else the master's; "none" stops, nothing said keeps what plays). `audio.history` is the last 200 lines of what happened (`AudioHistoryEntry`: play, drop, stop (`stopAll` one line named `*`), snapshot, vca, param, music), `onHistory` told of each: the DevBridge's `audio_state`, `audio_log`, `audio_set` and `audio` event (`docs/devbridge.md`). `AudioScreenTest`.

**Codegen and reload.** `bh.audio.AudioNames.build(path)` is a `@:build` macro: it parses the file with `MacroManimParser` at compile time (as `ProgrammableCodeGen` does) and adds a `public static inline final` per name (`FX_HIT = "fx.hit"`, `MUSIC_TITLE`, `BUS_SFX`, `VCA_MUSIC`, `SNAPSHOT_DIALOG`, `PARAM_SURFACE`; a name twice with another value is an error), registering the file as a module dependency. A `@:manim` programmable in a file with the blocks builds as without them: the codegen reads `result.nodes` and takes only the programmable it was asked for. `ScreenManager.hotReloadFile` registers a reloaded file's cursors again and calls `audio.addBanks` on the new builder, as `buildFromResource` does on a load and the rebuild-all reload (`docs/hot-reload.md` step 6); when the file had any of the blocks it then calls `applyScreenAudio(mode)`, as the rebuild-all reload's `updateScreenMode` does, so a `dialog` snapshot the reload added goes on under an open dialog. The grammars (`vscode/syntaxes`) have the blocks' words. `AudioCodegenTest`, `HotReloadTest.testAReloadedFilesSoundsAreTakenAsBanksAgain`, `HotReloadTest.testAReloadedMixKeepsTheLevelsAndPutsANewDialogSnapshotOnUnderADialog`.

**Backends** (`AudioBackend`: `prepare(path)`, `play(VoiceStart):AudioVoice`, `setBus(bus, BusState)`, `update(dt)`): `HeapsBackend` plays through `hxd.snd` (a file is `loader.loadSound(path)`, a play its channel with `priority`, a `Pitch` effect for its own rate times the bus's, `fadeTo` for a fade in; a bus a `ChannelGroup` (volume, fades, a `LowPass` effect) and a `SoundGroup` (`maxAudible` from `voices`) made on first use; a paused bus is `Channel.pause` on each of its plays, never `Manager.suspended`, under which a virtual channel's time runs on; the manager starts itself on the first play; on HashLink an MP3 whose Info frame has LAME's tag is given a `GaplessMp3Data` in place of Heaps' `Mp3Data` as it is prepared or played (`HeapsBackend.gapless`): decoded from `skip`, the Info frame, the encoder's delay and the decoder's 529 samples, its `samples` the sound's own, silence past the last frame, the frame before decoded first on a jump; `Mp3Gaps.of` reads the tag of LAME or FFmpeg), `LogBackend` plays nothing and writes `entries` (`time`, `kind` play/stop/pitch/volume/bus, `sound`, `layer`, `path`, `bus`, `volume`, `pitch`, `fade`, `loop`, `paused`, `lowpass`, `voices`), a file lasting `durations[path]` or `defaultDuration` (a looping one until stopped) and holding while its bus is paused: what the tests read (`AudioTest`, `AudioMixTest`) and what a headless game runs with. Tests never create `hxd.snd.Manager` (the CI build has no device).

**Hooks a sound layer hangs on** (`AudioHooksTest`): `ResourceLoader.loadSound(path)` (an `hxd.res.Sound`, read through `loadHXDResourceImpl` and cached with the sheets, `getCacheKeys().sounds`); the widget events `UIHover(over)` from a button, `UIOpen` and `UIClose` from a dropdown, and a slider's `UIChangeValue` sent only when its value changes; `AnimationSM.addEventListener` beside `onAnimationEvent`; and the clock above. What is left (stage C: music on the beat, intros, stems, ducking, held sounds; stage D: ambience, placing, voice) is `todo/proposal-audio.md`.

### Screen Transitions & Modal Overlay

**ScreenTransition** (`src/bh/ui/screens/ScreenTransition.hx`) — enum defining transition types: `None`, `Fade`, `SlideLeft/Right/Up/Down`, `Custom`. Used with `switchTo()`, `switchScreen()`, `modalDialogWithTransition()`, `closeDialogWithTransition()`. All navigation methods accept optional `?data:Dynamic` that flows through to entering screens via `UIEntering(data)` event.

**Transition execution flow:**
1. `switchScreen()` computes screen diff (screens to add/remove)
2. New screens added to scene with lifecycle events; old screens removed from input routing
3. `executeTransition()` creates tweens on screen roots (fade alpha, slide position)
4. All tweens use `skipFirstDt = true` to prevent stutter
5. On complete, `transitionCleanup` removes old screens from scene
6. Interrupted (a new transition, a dialog close, `finalizeTransition()`): the running transition's tweens jump to their end and its cleanup runs at once; its own `onComplete` is ignored afterwards (serial check). A `Custom` transition's tweens are the game's and keep running

**Modal overlay:** When a dialog has `modalOverlayConfig` set, `ScreenManager` creates an `h2d.Bitmap` overlay at layer 5 (between master=4 and dialog=6), sized to the scene and refitted in `update()` when the scene size changes. Overlay alpha animates in/out via TweenManager synchronized with dialog transition. Optional blur filter applied to underlying screen roots. Config: `color`, `alpha`, `fadeIn`, `fadeOut`, `blur`. Can be set in code (`modalOverlayConfig = {...}`) or via `.manim` `settings { overlay.color:color => ..., overlay.alpha:float => ... }`.

**Layer ordering:** `layerContent=2`, `layerMaster=4`, `layerOverlay=5`, `layerDialog=6`

### UICardHandHelper

Slay the Spire-style card hand system with drag-to-play, targeting, and card-to-card combining. Four files: `UICardHandHelper.hx` (state machine orchestrator), `UICardHandLayout.hx` (fan/linear/path positioning math), `UICardHandTargeting.hx` (targeting line visual + target zones), `UICardHandTypes.hx` (enums, typedefs, config).

**`.manim` integration:** Card visuals are programmables with `interactive()` + `bind => "status"` for auto-wired state machine. Animations use `animatedPath` elements (draw, discard, rearrange, return paths). Targeting arrow is a `.manim` programmable receiving `valid:bool`. Layout can follow a `.manim` `paths {}` path with `EvenArcLength` or `EvenRate` distribution.

**Architecture:** Per-card `CardState` (not a global lock) enables concurrent animations — draw, discard, and rearrange all run in parallel. Position-based hover detection via `getCardAtBasePosition()` with OBB hit testing using `globalToLocal()`. Drag state machine: `UIPush` → drag → card-to-card check → targeting threshold → release (play/combine/return).

**API:** `setHand()`, `drawCard()`, `discardCard()`, `updateCardParams()`, `setCardEnabled()`, `registerTargetInteractive()`, `setTargetHighlightCallback()`, `setTargetAcceptsFilter()`. Events: `CardPlayed`, `CardCombined`, `CardHoverStart/End`, `DrawAnimComplete`, `DiscardAnimComplete`.

### FloatingTextHelper

AnimatedPath-driven floating text manager for damage numbers, heal text, status effects. File: `src/bh/ui/FloatingTextHelper.hx`.

`spawn(text, font, x, y, animPath, ?color, absolutePosition)` creates text driven by an `AnimatedPath`. Two position modes: offset (`absolutePosition=false`, path relative to spawn point, use with Anchor normalization) and absolute (`absolutePosition=true`, path IS world position, use with Stretch normalization). `spawnObject(obj, x, y, animPath, absolutePosition)` for arbitrary `h2d.Object`.

Applies AnimatedPath state: position, alpha, scale, rotation. Color applied to `h2d.Text` when `colorCurve` is active. Completed instances auto-removed.

### ScreenShakeHelper

Additive screen shake for impact feedback. File: `src/bh/ui/ScreenShakeHelper.hx`.

`shake(intensity, duration)` runs a linear-decay shake. `shakeDirectional(intensity, duration, dirX, dirY)` masks axes (horizontal recoil, vertical landing). `shakeWithCurve(intensity, duration, curve)` plugs in a custom decay curve, a `Float -> Float` (a `.manim` curve as `builder.getCurve(name).getValue`). Concurrent shakes stack additively; `update(dt)` drives decay; `stop()` removes the residual offset; `isShaking` queries state.

**Non-destructive:** applies per-frame deltas relative to the previous frame, so gameplay can freely move the target (camera scroll, layout changes, animation) without the shake fighting it back to a captured baseline. Uniform jitter comes from `hxd.Rand`; no per-frame allocations.

### Interaction Controllers

Modal interaction controllers for common targeting/selection flows. Files in `src/bh/ui/controllers/`:
- `UIInteractionController.hx` — base class with deferred completion, lifecycle hooks, Escape/right-click cancel
- `UISelectFromHandController.hx` — "select N cards from hand" (suppresses drag, dims non-selectable cards, auto-confirms at maxCount)
- `UIPickTargetController.hx` — "pick a target" (interactive, grid cell, or card)
- `UIInteractionTypes.hx` — result types and config typedefs

Controllers extend `UIDefaultController` and push onto the existing controller stack via static `start()` methods which wire the result callback to `popController()`. They intercept `onScreenEvent()` to consume relevant events while delegating everything else to the default controller for hover/cursor/outside-click behavior. Result delivery is deferred to `update()` so completion never fires mid-event-processing.

### DevBridge

Development-only JSON-RPC server exposing runtime inspection and manipulation (`-D MULTIANIM_DEV`). File: `src/bh/multianim/dev/DevBridge.hx`.

Serves 47 JSON-RPC tools over HTTP plus SSE streaming for lifecycle events (screen changes, hot reload, parameter changes, custom events, debugger hits, game events). Default port 9001, configurable via `HX_DEV_PORT` env var; bind address defaults to `0.0.0.0`, configurable via `HX_DEV_BIND`. Consumed by the MCP server documented in `docs/devbridge.md`. Powers hot-reload triggers, runtime inspection (`scene_graph`, `inspect_element`, `list_interactives`, ...), input injection (`click_button`, `send_event`), and screenshot capture.

The bridge is split from how it is reached. `DevBridge` owns `dispatch(method, params)`, the game ops and the event buffers, and implements `IDevBridgeHost` (`handleRequestJson`, `handleCall`). Transports in `src/bh/multianim/dev/transport/` carry requests in and events out: `HttpServerTransport` (HashLink HTTP + SSE), and in a browser build `PageTransport` (`window.hxDevBridge`) and `WebSocketTransport` (dials a relay such as the MCP server in `--listen` mode). Settings go through `DevBridgeConfig` (environment, or `window.HX_DEV` / query string in a page). `HX_DEV_TOKEN` gates every HTTP request and travels in the relay hello.

### Hot Reload

Development-only live `.manim`/`.anim` file reloading (`-D MULTIANIM_DEV`). File: `src/bh/multianim/dev/HotReload.hx`.

Components: `FileChangeDetector` (FNV hash-based change detection), `ReloadableRegistry` (tracks live `BuilderResult` instances; a `ReloadSentinel`, an invisible child `h2d.Object` in each result's root, detaches the handle from the registry in its `onRemove` and attaches it again in its `onAdd`, so a result out of the scene is no reload target), `SignatureChecker` (validates parameter compatibility between old/new versions), `StateSnapshotter`/`StateRestorer` (captures and restores parameter values, slot contents, dynamic ref state across reloads).

**API:** `screenManager.addReloadListener(callback)`, `screenManager.hotReload()`, `screenManager.reload(?resource)`. Events: `ReloadStarted`, `ReloadSucceeded`, `ReloadFailed`, `ReloadNeedsRestart` (when parameter signature changes are incompatible).

### UIScrollableScreen

Abstract screen base class with whole-screen mousewheel scrolling. File: `src/bh/ui/screens/UIScrollableScreen.hx`.

Uses a child `scrollContent:h2d.Layers` as the attach point (via `addObjectToLayer` override) and adjusts `scrollContent.y`, so `root.y` stays at 0 and transition animations can freely tween `root` without fighting the scroll. Content height auto-measured via `getBounds` each frame; scroll disabled when content fits viewport. `ScrollConfig`: `scrollSpeed`, `smoothing` (0 = instant). `UIScreenBase.clear()` calls `root.removeChildren()`, so `onClear()` re-attaches `scrollContent` and resets scroll state — subclasses MUST call `super.onClear()`. Standalone helper `UIScrollHelper` provides mask-based scroll for use outside the screen system.

## Macros

### macroBuildWithParameters

```haxe
var res = MacroUtils.macroBuildWithParameters(componentsBuilder, "ui", [], [
    checkbox1 => addCheckbox(builder, true),
    scroll1 => addScrollableList(builder, 100, 120, list4, -1),
    dropdown1 => addDropdown(builder, list100, 0)
]);
```

`macroBuildWithParameters` macro calls `MultiAnimBuilder.buildWithParameters` (placeholder objects passed as `placeholderObjects`), allows settings to override control properties, and adds objects and UIElements to the scene graph and UIScreen elements. It returns a typed anonymous struct with all named placeholders plus `builderResults`.

### ProgrammableCodeGen (Compile-Time)

`@:build(ProgrammableCodeGen.buildAll())` scans a class for `@:manim` and `@:data` field annotations:

**`@:manim("path", "name")`** generates:
- **Factory class** (e.g., `MyUI_Button`) — Stateless, holds resource loader and cached builder. Has `create(params...)` and `createFrom({...})` methods, plus static enum constants.
- **Instance class** (e.g., `MyUI_ButtonInstance`) — Extends `h2d.Object`. Has `setXxx()` setters, `get_xxx()` named element accessors, `getSlot_xxx()` slot accessors, and visibility/expression update logic. Implements `bh.multianim.LiveProgrammable` (as `BuilderResult` does): `getNamedKeys()`, `getNamedDrawn(name, ?index, ?indexY)`, `getSlotEntries()`, `getDynamicRefKeys()`, `getParameterValues()`, `getRoot()`, `getProgrammableName()` — the same view of a built programmable from either path, so a tool needs no knowledge of the generated class. Under `-D MULTIANIM_DEV` the constructor registers the instance on the loader's `ReloadableRegistry` (`registerLive`), and `onAdd`/`onRemove` keep it listed only while its root is in the scene; the DevBridge lists it beside the `BuilderResult`s. Hot reload never touches it.

**`@:data("path", "name" [, "pkg" [, mergeTypes] [, reads]])`** generates:
- **Data class** with `public final` fields matching the data block
- **Enum types** for named enums (e.g., `GameDataRarity` for `#rarity enum(...)` in `#gameData data`)
- **Record classes** for named record types (e.g., `UpgradesTier` for `#tier record(...)` in `#upgrades data`), every one named before any is made, so a record's field of another record is typed whatever order the block's records come in
- Optional custom type package and `mergeTypes` deduplication (applies to both enums and records)
- Static `readsSince()` and `resetReads()` on the data class. With `reads` (or `-D manim_data_reads`) each value that holds no record is an `@:isVar` property whose getter adds one to its object's `__counts` (`countedProperty`); the data class keeps a `bh.multianim.data.DataReads` (`__reads`), its own counts tracked at path "", and its constructor gives each record of it its counts, tracked at its path (`stampReads`: `defaultTier`, `tiers[1]`, a table's row as `all[agree]`, a record's record as `relics[amulet].look`), after the picks are made. `DataRegistry`'s rows leave `__` fields out. Without it the statics say nothing and the fields stay finals.

**MacroManimParser** is the compile-time parser used by `ProgrammableCodeGen`. It is NOT an hxparse `Parser` — it uses a simpler `peek()`/`match()`/`advance()` API on a pre-lexed token stream.

## Data Blocks

`#name data { ... }` defines static typed data at the `.manim` root level. Supports:
- Scalar fields: int, float, string, bool (type-inferred)
- Arrays: `costs: [10, 20, 40]`
- Named enum types: `#rarity enum(common, uncommon, rare)` — generates Haxe `enum`
- Named record types: `#tier record(name: string, cost: int, ?dmg: float)` with schema validation
- Enum/record-typed fields: `rarity common`, `tier { name: "None", cost: 0 }` and arrays `tier[] [{ ... }]`
- Optional fields: `?field: type` — omitted values become `null`

**Runtime access:** `builder.getData("name")` returns `Dynamic`.
**Compile-time access:** `@:data` generates typed classes.

## Curves and Paths

### Curves

1D curves map normalized 0→1 input to float output. Three types:
- **Easing-based:** Uses an `EasingType` function
- **Point-based:** Linear interpolation between `(time, value)` control points
- **Segmented:** Multiple time-ranged easing segments (optionally overlapping, with gap interpolation)

**Operations:** `multiply: [a, b]` (N-ary product), `apply: inner, outer` (composition), `invert: a` (1.0 - a(t)), `scale: a, factor`. Operations can reference other named curves or built-in easing names.

**Runtime:** `builder.getCurve("name").getValue(t)`
**Codegen:** `getCurve_<name>()` factory methods; easing-only curves baked inline at compile time.

### Paths

Path definitions support: `lineTo`, `lineAbs`, `bezier`, `bezierAbs`, `forward`, `turn`, `arc`, `checkpoint`, `close`, `moveTo`, `moveAbs`, `spiral`, `wave`.

**Path normalization:** `paths.getPath(name, Stretch(startPoint, endPoint))` (or `path.applyTransform(normalization)` on a built `Path`) applies scale + rotation + translation so the path fits between two arbitrary points.

### Animated Paths

Animated paths control traversal timing with optional easing and timed actions (events, speed changes, particle attachment). Two modes:
- **Speed-based:** Constant speed traversal
- **Duration+easing:** `duration: 0.8` + `easing: easeInOutQuad` for time-based mode

Curve slots accept either named curves from `curves{}` or inline easing names (e.g. `alphaCurve: easeInQuad`). The `easing:` shorthand is sugar for `0.0: progressCurve:`. Multi-color curve stops allow per-segment color pairs at different rates. `createProjectilePath()` is a convenience wrapper using `Stretch` normalization.

**State fields:** `position`, `angle`, `rate`, `speed`, `scale`, `alpha`, `rotation`, `color`, `cycle`, `done`, `custom`.

**Path reverse lookup:** `path.getClosestRate(point)` finds the nearest rate (0..1) to a world point using coarse sampling + golden-section refinement.

## Easing System

`EasingType` enum with 12 named functions plus `CubicBezier(x1, y1, x2, y2)`:
- Linear, EaseIn/Out/InOutQuad, EaseIn/Out/InOutCubic, EaseIn/Out/InOutBack, EaseOutBounce, EaseOutElastic
- Cubic bezier uses Newton-Raphson solver in `FloatTools.applyEasing()`

## Inline Atlas2

`#name atlas2("file.png") { ... }` or `#name atlas2(sheet("sheetName")) { ... }` defines inline sprite atlases within `.manim` files.

**Tile entry format:** `name: x, y, w, h [, offset: ox, oy] [, orig: ow, oh] [, split: l, r, t, b] [, index: n]`

`IAtlas2` interface unifies `Atlas2` (file-based) and `InlineAtlas2` (defined in `.manim`). The builder's `getOrLoadSheet()` checks inline atlases first, then falls back to the resource loader. Works with `bitmap(sheet(...))`, `ninepatch(...)`, `stateAnim construct(...)`, and TilesIterator.

## Autotile

Autotile is a root-level manim element for procedural terrain generation: a tileset plus an index scheme. Language reference: `docs/manim.md` "Autotile".

### Formats

- **corner** (16 tiles): dual grid. One tile per grid-cell corner, offset by half a tile; index = filled cells around the corner, `NW 1 | NE 2 | SW 4 | SE 8`. Index 0 is never drawn. Matches the common "3x3 patch + inner corners + diagonals" tileset exactly and covers every configuration.
- **blob47** (47 tiles): one tile per filled cell from 8-direction neighbours (diagonals only count when both adjacent cardinals are present). Tile indices are the 47 reduced masks in ascending order, so real tilesets need a `mapping:`.
- **cross** (13 tiles): one tile per filled cell. 0=N, 1=W, 2=C, 3=E, 4=S edges, 5-8 outer, 9-12 inner corners.
- **hex64** (64 tiles): one tile per filled hex, index = its 6 neighbours, bit d for `TileGrid`'s direction d (from the top, clockwise), read through the map's grid (`Autotile.getHexIndex`, the row's push known from the map cell `grid[0][0]` is); `allowPartialMapping` falls back by `getHex64FallbackChain` (fewest sides changed, more of them first, then 63, then 0). Without a map it is laid on pointy hexes of its `tileSize`. A sheet numbered another way (`sides:` names the side each of its bits stands for; `facing: other` sets the bits of the sides that face another terrain) is folded into `mapping` by the parser (`Autotile.hexSheetIndex(ours, sides, facingOther)`: the sheet's tile for each of our indices, alternates and turns with it), so nothing past the parse knows; `AutotileDef.hexSides` keeps `pointy`/`flat` for `tilemapParts` to check against the tileset's grid (`tilemap_grid`). On a hex map it is the only format: `tilemapParts` refuses any other a hex tileset names (terrain, transition, edge, platform, cell) with `tilemap_grid`, since `getNeighborMask8`/`getConnect16Index` read a square cell's neighbours, two of which are no hex's.

### Pipeline

1. **Parse** (`MacroManimParser.parseAutotile`) -> `AUTOTILE(AutotileDef)`: format, one `AutotileSource` (`ATSFile`, `ATSAtlas`, `ATSTiles`, `ATSDemo`), `tileSize`, optional `mapping` / `region` / `allowPartialMapping`. Parse-time validation: mapping keys per format, duplicate keys, `region:` only with `file:`, no `mapping:` with `demo:`, exactly one source, `sides:`/`facing:` with hex64 alone (not `demo:`), the six sides named once each, all of one kind of hex.
2. **Resolve** (`MultiAnimBuilder.getAutotileTiles`, cached per builder by name): for every autotile index `i`, source index `j = mapping[i]` (identity mapping when absent), under `allowPartialMapping` with the format's fallback (`Autotile.applyBlob47FallbackWithMap`, `getHex64FallbackChain`, `getCornerFallbackChain`: fewest corners changed, more terrain first, never 0; `getConnect16FallbackChain`: most sides kept, fewest added, straight over a turn; `getCrossFallbackChain`: fewest borders and notches changed, fewer first, then centre, N/S, W/E, outer, inner); `j` is range-checked against the source and turned into a tile. Missing tiles throw `BuilderError` (`autotile_missing_tile` / `autotile_index` / `autotile_region`). Demo tiles are drawn into one `PixelLines` texture.
3. **Place** (`buildAutotile`): index math from `bh.base.Autotile`, one `h2d.TileGroup`.

`generated(autotile(name, index))` (builder: `loadTileSource`; codegen: `ProgrammableBuilder.getAutotileTileByIndex`) returns the same cached tile. `generated(autotileRegionSheet(...))` renders a `file:` region with source indices for authoring mappings.

### Usage

```haxe
var builder = MultiAnimBuilder.load(content, resourceLoader, "terrain.manim");

// grid[y][x], non-zero = terrain present
var grid = [
    [0, 1, 1, 0],
    [1, 1, 1, 1],
    [0, 1, 1, 0]
];

var terrain = builder.buildAutotile("myTerrain", grid);
scene.addChild(terrain);
```

### Index Math

The `bh.base.Autotile` utility class provides:
- `getNeighborMask8(grid, x, y)` - 8-direction neighbour bitmask (N=1, NE=2, E=4, SE=8, S=16, SW=32, W=64, NW=128)
- `getCornerIndex(grid, cornerX, cornerY)` - corner format index (corners run 0..width x 0..height)
- `getCrossIndex(mask)` / `getBlob47Index(mask)` / `getBlob47Mask(index)` - per-cell formats
- `getBlob47FallbackChain(index, mapping)` / `applyBlob47FallbackWithMap(index, mapping)` - partial-mapping fallback (one algorithm: same cardinals with the closest diagonals, then fewer cardinals, then tile 46, then 0; the chain form is what the hx-multianim-utils autotile mapper displays)

## Tile maps

`#name tileset { … }` → `TILESET(TilesetDef)`, `#name tilemap { … }` → `TILEMAP(TilemapDef)` (the map's
`decor { }` elements are the node's children), `tilemap(name)` → `TILEMAP_REF(extRef, name)`. The parser
checks the rows (width, height, legend, digits), keeping each row's line and column for tools; the
builder (`buildTilemap`, `tilemapParts`, `checkTilemap`) resolves the tileset in this file or an
import (`importedBuilder`), checks every name the map uses, and builds `bh.base.TileMap` with
`TileMapTiles` closures (an autotile over a grid, the frames of a name, a tileset's metadata resolved
as settings are, `resolveSettingValue`) so the map needs no builder of its own.
A map of several tilesets (`TilemapDef.moreTilesets`) gets one merged `TilesetDef` from
`mergeTilesets`: copies of each tileset's terrains (grounds in order, then overlays) and cells, each
with its tileset's `atlas`, and the levels of the first; `TilesetDef.atlases` lists every sheet. The
closures route by name: an autotile to its file's builder (`autotiles`, a name another file already
has renamed `tileset.autotile`), a sheet to the builder of the tileset that names it, a metadata
block (by identity) to its file's builder; whatever is not routed is the first tileset's file's.
`TileMap` reads a terrain's `cells:` from `t.atlas`, a layer's cell with no sheet from its cell's
`atlas` or the first of `atlases` that has it (`tilesetCellFrames`).
Decor is built with `buildSingleNodeWithParams` into a holder (`buildTilemapDecor`), every object a
child makes (a `repeatable`'s copies each) an actor of its own. Codegen delegates `tilemap(name)` to
`ProgrammableBuilder.buildTilemap`, as autotile tiles are.

`tilemap(fill([external(imp),] tileset, terrain: t, cols: c, rows: r))` → `TILEMAP_FILL(extRef, tileset,
terrain, cols, rows)`: no `#name tilemap`, the builder writes the rows itself (`tilemapFillDef`: a ring
of `none` around `cols` by `rows` cells of the terrain, `fill: true` on the def) and builds them as a
written map is (`buildTilemapFill` → `tilemapParts`, so the same checks and closures). In an
incremental build `trackTilemapFill` tracks the programmable's params the three use (`@final`s
expanded to theirs with `expandFinalAliases`, loop variables fixed, as `trackStaticRefRebuild` does)
and `refillTilemap` reads the new rows into the same map (`setSource`), leaving it alone when terrain
and size are unchanged; codegen emits `ProgrammableBuilder.buildTilemapFill` and an expression update
calling `refillTilemap` (its `collectParamRefs` expands `@final`s too). The param-ref walkers for
`@switch` arms, deferred conditionals and param-dependent repeat bodies list the three as they do a
staticRef's target and arguments. `refreshTilemap` (hot reload) makes a map whose `sourceDef.fill` is
true again from the new builder's tileset, of its terrain and size (`refreshTilemapFill`), unless it
already has that tileset: a screen loaded again built it from the new builder.

`TileMap` draws in chunks (`Chunk`: a rectangle of cells, its part of each of the map's passes, the
objects of several cells it anchors, its frames of each animated terrain, `shown`, `dirty` for its
tiles and `resolved` for its cells' sides and metadata). The passes are the map's draw order, one
object each, made once a source (`makePasses`): every terrain in turn, the levels' edges with the
platforms' tops, the sides, and each layer's cells under the actors, in `ground`; each layer's cells
over the actors in `overLayer` and at the top in `topLayer`. A chunk's part of a pass is made as it
first draws there (`partOf`; `TileGroups` makes it with its first tile), so a chunk costs objects
for what it draws only and a chunk never drawn costs none. What a chunk draws past its cells — a
corner autotile's tile, half a cell up and left of its corner, over the last column and row of the
chunk before; an object reaching into the next chunk — is under every later pass of every chunk
and over every earlier one, as when the map is drawn in one piece; with one object per chunk, a
later chunk's terrain was drawn over an earlier chunk's layer cells and sides along every border.
Every chunk starts dirty and unresolved and nothing is drawn as the map is built: `sync` first culls
(`applyCulling` shows or hides a chunk's parts and its `draw: actors` objects, `showChunk`, for
`cull`'s view or the scene's, through `globalToLocal` of its corners; a camera is not in that chain,
so a game with one calls `cull`; the view reaches `cullMargin` past a chunk, a tile for a corner
autotile's half tile plus `objectReach`: the furthest any layer entry draws past its anchor, by its
footprint and its frames, since only the anchor's chunk draws an object, so an object is drawn and
shown once any of it is in view; only the columns and rows of chunks the view reached last time and
reaches now are looked at, and `cull` writes one rectangle), then `drawDirty(true)` draws the dirty
chunks in view, looking at the chunks culling showed only, so a chunk dirty off screen costs no
frame a look at every chunk. Reading a cell draws nothing: `terrainAt`,
`levelAt`, `platformAt` and `cellAt` read per-cell arrays kept as the rows change (`terrainIndex`,
`levelIndex`, `platformIndex`, `covers`; a character read from a row string is a string allocated
on HashLink, so the rows are read once), and `sideAt`/`metadataAt` resolve the asked cell's chunk
if it is not (`resolveCellsChunk` → `resolveChunk`: `scanRises` with no groups to draw into, then
`mergeMetadata`), so a game that reads the whole map does not draw it. `setTerrain`/`setLevel`/
`setCell` mark the chunks within reach dirty and unresolved (`touchChunks`, from the range of chunk
columns and rows, never a walk over every chunk; `touch`: one cell for an autotile's corners;
`touchRises` for a level or, with levels, a terrain: the longest rise `span` plus one, and for a
rise of several `side` pieces every chunk along the run's axis, since a piece's turn is counted
from the run's start). `drawChunks` draws some chunks in one pass whose masks (per terrain, per
level, per platform; `highestLevel` too) are made once, as a chunk first asks
(`beginPass`/`endPass`), over `passRect` alone: the chunks and a cell around them, as far as an
autotile's index looks. The masks and the `where` grids are chunk-local (`gridOver`: the pass
rectangle's corner is `[0][0]`), and `TileMapTiles.autotile` / `buildAutotile(name, grid, where,
x0, y0)` are told that origin, so a chunk far into the map costs as much as the first. A chunk
draws only its own positions: `positionsOf` (its cells, or for the corner format its corners up to
the next chunk's, the map's last column and row going to the last chunks); `drawnPositions`,
`meetingPositions` and `rimPositions` fill a `where` grid of that shape with flat loops, no array
or closure per position, so `buildAutotile` walks the rectangle alone.

**Sorted terrains** (`draw: sorted`, `TilesetTerrainDef.sorted`, square grid only; the parser refuses it
off it and refuses a ground terrain after a sorted one, so every terrain over a sorted one is sorted
too): `drawTerrains` hands each to `drawSortedTerrain`, which draws into one object per row of the
chunk's positions (`sortedRowAt`: a `ColumnTiles` among the actors, pushed into `Chunk.objects` so
culling, a redraw and `clearChunk` treat it as any object there; keyed by row and by whether it is a
corner format's row, whose tiles' boxes end half a cell lower), sorted by the bottom of that box less
half a pixel. A row's autotiles are `autotileGroup` calls over the pass's whole mask with a `where` of
that row alone (`rowOnly`: the rows above it empty, the row itself shared), so the indices are the
ground's and a mapping's turns still apply; its transitions likewise, from the chunk's
`meetingPositions`; an animated terrain's frames are objects of the row run by `animate`. A `cells:`
terrain adds its variants to the row as `ColumnTiles` tiles; `addObject` ends the row's groups first,
so what is added later is drawn over it. Every sorted terrain of a row shares the object, keeping the
tileset's order whatever the sort does with equal keys.

**A cell that counts as a terrain** (`cell x { countsAs: t }`, `TilesetCellDef.countsAs`, square grid
only, a ground terrain: the parser refuses an overlay, which comes after every ground and would count
as all of them). `LayerEntry.countsAs` is the terrain's index; `readJoins` keeps, per cell, the highest
terrain a layer cell covering it counts as (`joinedIndex`, -1; read only when some layer has one,
`anyJoins`; the internal names are from when the word was `joins:`). A ground's mask
and `meetingPositions` read `countedAs` (the higher of the cell's own and the joined), a line's own
mask counts its joined cells, and `withoutJoined` takes the joined cells out of where the terrains it
joins over draw (for the corner format, corners with no cell of the terrain's own about them).
`setCell` reads the joins again and draws one cell around. `drawnOn` (`cells:` terrains, animated
frames) does not read them: it draws a ground only on cells whose own terrain is at or above it, so a
counted terrain above the cell's own is not drawn there either way.

**Overlays** (`over: true`, `TilesetTerrainDef.over`/`joins`; the parser refuses a ground terrain after
an overlay, more than `TilemapLegendTools.MAX_OVERLAYS`, an overlay in a transition, an `edge x:` or a
`rise n x`, and a `joins:` naming anything but another overlay). The terrain legend's value is the
ground and the overlays on it, `water+boardwalk` (`"=": water + boardwalk`; the builder checks one
ground, written first). `TileMap.readLegend` gives each overlay a bit (`overlayBitOf`) and the bits its
autotile counts (`joinBitsOf`: its own and its `joins`), and each legend character its ground
(`legendGround`, into `terrainIndex`, which so never holds an overlay) and set of overlays
(`legendOverlays`, an index of `overlayComboBits`, into `overlayCombo`/`overlayBits`). A ground's mask
is unchanged (`terrainIndex >= i`), so no ground is drawn under an overlay that is not its cell's
ground. An overlay's mask is `autotileMask`'s own-cells branch over `overlayBits & joinBitsOf[i]`, and
where it draws is `drawMask` (its own cells alone, made only when it joins another); `drawnOn` is the
per-cell test of the `cells:` loops and `emitGround`. Being after the grounds, overlays are drawn in
the ground's passes after them, before the levels' edges; off the square grid in `drawGroundInOrder`
right after their cell's ground, lifted with it on a raised cell. Metadata: the key takes the
overlay set as a radix of `overlayComboBits.length` (1 with no overlays, so a map without any keys as
before), and `mergedOf` takes the overlays' after the ground's, in the tileset's order.

**Grids** (`bh.base.TileGrid`, made by `TileGrid.of(tileset.grid, tileSize, tileOffset)`; `TilesetDef.grid` is
the parse's `TilesetGridDef`): every place the map put a cell at `c * tileSize` asks the grid
(`pixelX`/`pixelY`, `frameX`/`frameY`: a frame from the box's top-left on the square grid, standing on
the box's bottom and centred off it, then `tileOffset`; `cornerX`/`cornerY` for a corner autotile's
tile; `bounds` for an object's footprint and a chunk's culling box). On the square grid `tileOffset`
moves every tile too: `frameX`/`frameY` add it, an autotile's group is moved by it as a whole
(`autotileGroup`), a layer cell adds it to its place (a `draw: actors` sprite to its tile's `dy`, its
`y` still the bottom of its cells), and `cullMargin` grows by it. A terrain's own `offset:` (`terrainOffsetX`/`Y`) is added after it, to that terrain's tiles and its transitions' alone: `autotileGroup(…, terrain)` on the square grid, `placeAutotileTile` and `emitGround` off it, a `cells:` terrain's frames where they are added; `cullMargin` grows by the largest. With no offset the square grid's arithmetic is
the old one, held by `TilemapTest.testOrthogonalMapsDrawAsBeforeTheGrids` (pixel hashes taken before
the grid). Off the square grid: `applyCulling` finds the chunks in view from the cells at the view's
(margined) corners and `inView` tests `bounds`, `cullMargin` is `marginOffGrid` (the biggest frame, the
offset, objects' reach and the highest lift in pixels); a pass's chunk parts are kept in the chunks'
order (`partOf` inserts by `Chunk.index`), since a tall frame reaches into the chunk in front; every
terrain, animated ones too, is drawn by `drawGroundInOrder` into the last terrain's pass, row by row
back to front (a flat hex row's unpushed columns first), position by position along the row (a
cell's neighbour along its row is in front of it on the isometric grid), each position's terrains
bottom first through `groundPlans` (a terrain's frames, or its autotiles, one an animation frame,
with its pass mask, `where` and its transitions' meeting positions) and
`emitGround`/`placeAutotileTile`, which computes each format's index itself and asks
`TileMapTiles.autotileTile` (the builder's `autotileTileAt`) for the tile. The tiles go into an
`OrderedTiles` (`TileGroups` for a pass's part, `ColumnTiles` for a raised cell): still tiles in a
TileGroup a texture until an animated terrain's first tile (`addFrame`), from there a run of an
object a frame (`TileMap.animate` registers it in `Chunk.animated`, which `step` shows in turn), every
still tile after it added to each frame, so the run is as many objects as the terrain has frames.
`rimPositions` and `meetingPositions` read a hex's 6 neighbours. Levels are lifted by `lift`
(`liftAt`): `drawGroundInOrder` draws a raised cell's lowest level of side with the ground in its
place, before the cells in front cover what of it hangs below the ground (`emitSides`, a
rise's piece a level toward each `toward:`, from the lowest neighbour that way, `dropToward`; a single
face's piece against that face's side of the box, `TileGrid.faceX`; the run's ends from
`liftedPiece`, a level of side at a time, a run going along the screen through `runNeighbour` on the
isometric grid and `hexRunNeighbour`, the lower outline walked, on the hex grid), and `drawColumns` the
rest of it, its terrains lifted and (`drawLayers`, through `columnOf`/`columnAt`) its layer cells as a
`ColumnTiles` among the actors at its middle less half a pixel, in `Chunk.objects`. A `draw: actors`
cell of one cell whose frame reaches below its cell's top (`TileGrid.bottomAt`, the lower outline) is
cut along it in columns two pixels wide (`addCut`): the part below with the ground in its place
(`emitStandingBelow`, from `drawGroundInOrder`), the rest a `ColumnTiles` among the actors at the
cell's middle; `drawRises` draws the levels'
edges and the platforms' tops on the raised cells' columns at their level (`drawLiftedTops`,
`liftedAutotile`: a cell format's tile on a cell of that level, a corner's on the front cell around
it at the highest level there, a column of another chunk's cell made anew a little after it), and
`noteLiftedSides` gives a raised cell `sideAt` (the most levels its side drops) and the rise that
draws it, whose metadata the cell takes; `scanRises` does only that, for a chunk read without a
draw. `toCell` looks at every level for the cell whose top or side covers the point, the front one
first. The builder's `checkTilemap` checks a lifted map's rises the way `emitSides` reads them. An
object of several cells among the actors is cut into strips, each a Bitmap (`addStrip`) sorted by the
front cell of the footprint under it less a quarter pixel: on the isometric grid by `addStrips`, half
a cell wide; on the hex grid by `addHexStrips`, at the edges of the footprint's cells' boxes, pieces
side by side with the same key one strip.

A map's frames are `MapFrame`s (`TileMap.frameOf` of an atlas frame, `tileFrame` of a whole tile):
the tile placed in its untrimmed frame by its `dx`/`dy` (`AnimationFrame.placedAbout(0, 0)`), and
the frame's size, which `TileGrid.frameX`/`frameY` stand on the cell; the builder's `atlasFrames`
gives them, and an autotile's `AutotileTile` carries its frame's size too (`resolveAutotileSource`
places an atlas source's frames, `loadTileSourceFrame` a `tiles:` list's `sheet(…)`; a flip mirrors
the tile within its frame). So a sheet trimmed by its packer draws as the whole one on every grid.

Each layer's legend is resolved once as the rows are read (`layerEntries`: a `LayerEntry` a
character, with its frames, `draw`, anchor, tileset cell and metadata), and each layer has, per
cell, the entry whose character is there (`layerCell`, -1 elsewhere) and a cover (`covers`): the
index of the cell whose character covers it, its own or the anchor's of an object of several
cells, made by `readLayer` (`placeCover` throws `tilemap_object_outside` /
`tilemap_object_overlap`, which the builder says at the map's node) and kept by `setCell`, which
frees the old object's cells, places the new one and puts the old back if that throws. `cellAt`,
`objectAt`, `drawLayers` and `mergeMetadata` read them. A layer's `rule { }`s add entries for the
cells they name that its legend has not (after the legend's, with no character), and `readRules`
(last in `setSource`, after the chunks are made, since a rule asks `sideAt`) reads each into a
`RulePlan` (its terrains by index, ground and overlay bits; its entries and their running weights) and
places them with `applyRules`: in row order, on a cell neither covered nor the map's own
(`layerOwn`: a character in the rows, or a `setCell`), the first rule it meets whose draw comes up
(`RoughEdge.hash` of the seed and rule, and the cell) puts its pick in `layerCell`/`covers` as
`readLayer` would, an object only where every cell it covers is free and on the rule's terrains.
The chunks are then touched, since resolving them for `sideAt` read the layers before. `setTerrain`
and `setLevel` call `refreshRules`: the rules' anchors within `ruleReach + 1` cells taken away and
placed again, the joins read again there and the chunks touched.
A layer entry is a cell turned one way (`turn`, `Autotile.transform`'s bits, from `TilemapLayerDef.turns`
for a legend character and `TilemapRuleDef.turns` for a rule's cell; `entryOf(li, name, turn)`): a half
turn is made both flips, the flips are baked into the entry's frames (`flippedFrame`, the trimmed
picture moved within its frame), its shape turned (`turnedCollide`), and its quarter turns (`turns`,
1 or 3) drawn with `TileSink.addTurned`/`addFrameTurned` (`h2d.TileGroup.addTransform`, the frame
turned in its square), on the actors' path a `TileGroup` of one.
A layer's `offset:` is added to each of its entries' `offsetX`/`offsetY`, so every path that draws a
cell moves it, and `cullMargin` reaches as far. A layer's `parallax:` (`readParallax`; square grid,
no entry among the actors or in a side's place: `tilemap_layer_parallax`) moves its three passes
(`underPass`, `overPass`, `topPass` plus its index) by `(1 - f)` times the view's top-left
(`placeParallax`, from `applyCulling` every frame). `applyCulling` marks the chunks a view reaches
(`markInView`, `Chunk.stamp` against `cullStamp`) for the map's view and for each parallax layer's
(the view's top-left times its factor), keeps them as `shownChunks` (`nextShown` the list swapped
in), hides those it no longer reaches, and `drawDirty` looks at that list alone.

`drawChunk` draws a chunk from the map's own copy of the rows: the terrains (a mask per terrain of the cells
of it and of every terrain after it; a `transition a, b` adds b's pair autotile over b's own at the
positions `meetingPositions` finds, where the cells around a position are some of b-or-above and
otherwise all a, computed in the autotile's own positions by its format, once a format rather than
once an animation frame, and passed as `where`; a b drawn from `cells:` takes one autotile, placed
over its frames on its own cells there, indexed over `transitionMask(ti, autotileMask(i, format))`,
in `drawTerrains` on the square grid and through `groundPlans`/`emitGround` off it; a hex64 terrain
with `mouth:` adds one side to an end cell's index there, toward the water it names: `mouthBit`, from
`mouthTerrains`, read with the legend), each level's edge (along its rim only:
`rimPositions`, by the edge's format, of the cells whose terrain has that edge, `edges[terrain]` or
the tileset's own; a platform's cells are left out, and each platform's own edge is drawn over all
of its cells), each rise's sides (`scanRises`, per direction, the cells scanned along the run's
axis: the rise from `riseTable`, `riseFor`'s answer by direction, terrain, platform and levels
worked out once a source (`readRises`) — a platform's own for a cell of one, else the terrain's
own in that direction when it has any, else the tileset's, of that many levels or `any`; each
cell's rise is looked up once, as the cell before looks at it to see whether its run goes on; the
run's ends from the neighbours across the side's direction that take the same rise, in reading
order, and of several `sides` the one whose turn it is along the run, carried from the cell before;
the first cell of a run a scan meets reads where the run starts from what a scan before noted on
its line (`runAlong`: `runStart`/`runEnd` per direction and line, good while `rowsVersion`, bumped
by every change, holds) and walks back to it only when none did, so a long cliff costs its length,
not its square, in any chunk size; at a run's end `cornerAt` tells an outer corner (the cell past
the end lower than the top) from an inner one (it and the cell in front of it as high): the inner
end piece goes in `sidePiece`, an outer end's wedge is noted (`noteWedge`, ints in a reused
`wedges` array) and drawn by `drawWedges` once every direction's sides are, on the chunk's cells
lower than the top where `sides` is still 0, so a side always wins its cell; a ramp on the first
cell beyond (`rampIndex`, from the levels legend's `levelRamps`) takes the side's place, its piece
chosen by `rampUnder` on the run's neighbours, and notes `rampCover`/`rampHigh`/`rampToward`/
`rampFrom` on the cells it covers (`rampAt`; `sideRises` past the rises indexes its metadata), and
`levelMask` counts it up to `rampTopAt` so the edge opens over it (the corner format drops a corner
whose filled cells are all ramps); a ramp's `top:` goes on the higher cell (`rampTopPiece`, its end
by `rampUnder` as the ramp's), drawn by `drawRampTops` in the edge pass after the edge, which leaves
those cells out unless it is of the corner format, as for a cut; `checkRamps` refuses one where no side falls; a cut (`cutIndex`,
from `levelCuts`) is read from the levels as they are, nothing kept: `cutCornerAt` finds its marked
cell's one open corner (`openCorner`) and, for 2:1, the rim cell beside it (`cutRunGoesOn`),
`cutPieceAt` answers for the corner cell and that one (`(cut * 4 + corner) * CUT_RUN + piece`); in
`drawRises` a level's edge leaves the cut cells out of `where`, reads `notchedMask` (the notch by an
inner corner whose two neighbours toward a corner are cut toward it counts as filled, so the inner
corner is the middle), and `drawCutPieces` puts the pieces after it into the edge pass; `scanRises`
takes a bottom corner's faces for the side's frames and notes no wedge past it; `checkCuts` refuses
a mark on no corner or several, without its pieces or rim cell, or on a corner-format edge; a bridge
(`bridgeIndex`, from `levelBridges`) is read once a source and again after every `setLevel`
(`readBridges`, `refreshBridges` drawing again each cell whose bridge changed): a run of one bridge's
cells across or down with ground of one higher level past both ends (`bridgeEnds`) gives its cells
`bridgeDeck`/`bridgeDir`/`bridgeFrom`/`bridgeTo`; a higher cell sees a bridge cell at its deck
(`seenLevel`, in `riseToward` and `lowerThan`), so no side falls on it (`levelMask` and
`rimPositions` leave it out: the rim stays whole), `cornerAt` ends a run beside it plainly, and
`drawBridges`, after the wedges in `scanRises`, puts its pieces (the frame of its row across, `under`
below an east-west one's last row) into `ColumnTiles` among the actors, one a chunk for each line they
sort at (`bridgeSortY`: the bottom of an east-west bridge's last row and its `under`, a north-south
one's own row, less half a pixel), and notes it in `sideRises` past the ramps for its metadata; an
actor given a level (`setActorLevel`, `actorLevels`) makes `step` sort with `sortActorsOverBridges`
in place of `ysort`: an insertion sort as Heaps', by `actorSortKey`, the feet's y or, on a bridge
whose deck is no higher than the level, just past the bridge's line; collision (`collide:`) is read
when asked, nothing kept per cell: `shapeAt` walks a cell's sources in `mergeMetadata`'s order
(`terrainCollide` or, when its autotile lists the piece, `pieceCollide` by the index `pieceIndexAt`
works out over a 3x3 `pieceMask` with `autotileMask`'s rule; the overlays; `riseCollide`, indexed as
`riseMetadata`, by `sideRises`, a bridge's skipped for a lower level; each layer's cell), noting what
gave it for `collisionAt`'s `from`; `solidAt` tests the point in the cell's unit square; `checkBridges` refuses a mark that does not stand or a way without pieces; a layer on
corners (`on: corners`) has no cells (its `layerCell` and `covers` empty) but a `cornerCell` array of
(width + 1) x (height + 1) entries, drawn by `drawCorners` after the layer's cells into the same
passes (each chunk owning its cells' top-left corners, the last chunks the map's right and bottom
ones), a cell drawn by an autotile (`LayerEntry.autotile`, its `frames` every piece for its reach) its
connect16 index from the same cell beside it (`autotileCellPiece` on cells); a piece's frames are
looked up once a name, `pieceFrames`), the
layers into the chunk's parts of that layer's under, over or top pass (a `TileGroups` helper keeps
one `TileGroup` a texture) or, for `draw: actors`, a bitmap among the map's `actors` standing on
its feet, shown as its chunk is (a `draw: side` cell into the sides' pass, after the pieces, which
`scanRises` leaves out under it, `sideCellOver` reading the covers, only when `hasSideCells`; on a
lifted map `emitSides` draws it in their place instead, `emitSideCells`, a piece a level, and
`drawLayers` only where the cell shows no side, `liftedDrop`, as an `under` cell), and merges each cell's metadata once (`mergeMetadata`: a cell with
its terrain's alone shares that terrain's `BuilderResolvedSettings`; any other combination of
terrain, side and layer cells is merged once and shared by every cell of it, found by its sources'
indices in a mixed radix, an Int key in `mergedByKey` while the combinations fit in one, else a
string in `mergedSettings`; one shared empty one for the rest). `sync` steps the animated terrains
and y-sorts `actors` with the frame's time (the private `step(dt)`), the one place it is done, so a
game calls nothing each frame. `redraw()` marks every chunk dirty and draws them all now, whatever
the view, a map drawn whole already too. Maps in a scene are in `TileMap.showing`
(`onAdd`/`onRemove`; a Heaps object has no other sign of its lifetime, so a map off-scene is not
reloaded): `ScreenManager.hotReloadFile` calls `TileMap.builderReplaced` after the file's screens are
reloaded (their `load()` builds new maps and the old ones leave the scene), which `refreshTilemap`s
each from the new builder, keeping the actors; `refreshTilemap` leaves a map whose `sourceDef` is this
builder's parse alone, so a map is never drawn twice for one reload. The DevBridge's `map_list` and
`map_get` read `showing`.
