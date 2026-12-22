# UI Components Reference

## UI Elements Notes

- **Status values a widget sends**: `setParameter` on an enum takes only its values (by name or checked index; another is `invalid_param_value`, in both backends), so every widget and `UIRichInteractiveHelper` writes `status` through `UIStatusTools.setStatus(source, wanted, ?param)` (`bh.ui.UIInteractiveSource`): `wanted` when the design declares it, else `hover` for `pressed`, else `normal`. A disabled widget whose `status` has no `disabled` is `normal` (its `disabled:bool` shows it). `disabled` itself is optional: button, checkbox, tab button, slider and list items pass it at build only when the design declares it, and set it at run time only then (`hasParameter`). `UIInteractiveSource.acceptsParameterValue(name, value)` (BuilderResult and codegen) is the check
- **Generic settings pass-through**: Any setting not recognized as control or behavioral is automatically forwarded to the underlying programmable as an extra parameter. The programmable must declare a matching parameter; mismatches throw with programmable name + available params.
- **Prefixed settings**: `item.fontColor`, `scrollbar.thickness` — dotted keys route to sub-builders in multi-programmable components (dropdown, scrollableList). Registered prefixes: dropdown has `dropdown`, `item`, `scrollbar` (main=panel); scrollableList has `item`, `scrollbar` (main=panel).
- **Multi-forward settings**: Unprefixed `font`/`fontColor` on dropdown/scrollableList forward to ALL relevant sub-builders for backwards compatibility. A prefixed key (`item.font`) wins over the bare one for its prefix, whatever the map order. Other unprefixed settings that are not the widget's own go to the panel programmable (`panelSettings`), which must declare them.
- **Composite widgets say each change once**: a dropdown's list, a list's scrollbar widget and a radio group's checkboxes have `pushesScreenEvents = false` (on `UIMultiAnimScrollableList`, `UIMultiAnimScrollbar`, `UIStandardMultiCheckbox`): their hooks run, the screen hears only the composite's `UIChangeItem`.
- **Button**: `buildName` and `text` are control settings; everything else (e.g. `width`, `height`, `font`, `fontColor`) passes through to `#button` programmable. Uses incremental `BuilderResult` with `setParameter("status", ...)` for state changes. `setStyleParameter(name, value):Bool` drives design-specific parameters at runtime — returns `false` (no-op) when the design doesn't declare the parameter; throws `BuilderError` (`code="widget_managed_param"`) for the widget-managed `status`/`buttonText`/`disabled` (use `setText()` / `disabled` instead).
- **Click**: a button's `UIClick` is a left press and release on it (a release after a press elsewhere, or by another mouse button, is none); a checkbox and a tab button act on a left press only.
- **Checkbox**: Same incremental approach as button; uses `beginUpdate()`/`endUpdate()` when toggling both `status` and `checked` parameters.
- **TabButton**: Same incremental approach; `selected`/`disabled` via `setParameter("checked"/"disabled", ...)`.
- **Scrollable list / Dropdown**: `font`, `fontColor` forwarded to both item builder and dropdown button builder. The `#dropdown` programmable accepts `font`/`fontColor` params for the selected item text.
- **Settings `color` type**: `fontColor:color=>white` — parsed via `parseColorOrReference()`, stored as `SVTColor`/`RSVColor`. Supports named colors (`white`, `red`, `transparent`, etc.), hex (`#RGB`, `#RRGGBB`, `#RRGGBBAA`), and native Heaps format (`0xAARRGGBB`). `SettingValueTools.asColorInt()` helper matches both `RSVColor` and `RSVInt` for backward compatibility.
- **Reading a setting** (UI-61): `UIScreenBase.get{,Int,Float,Bool,Color}Settings` and `BuilderResolvedSettings.get*OrDefault`/`OrException` both go through `BuilderResolvedSettings.stringOf`/`intOf`/`floatOf`/`colorOf`/`boolOf`: an int from a float (truncated), a bool or the whole text as a number; a colour from a colour, an int or `0x…`/digits text; a colour read as a number refused; every refusal a `BuilderError` (`invalid_setting`). Read a colour setting with `getColorSettings`/`getColorOrDefault`
- **Dropdown**: Uses incremental `BuilderResult` with `setParameter("status", ...)` and `setParameter("panel", "open"/"closed")`. Scrollable panel moves to different layer.
- **UIScreen**: If elements don't show or react to events, check if added to UIScreen's elements
- **Macros**: `MacroUtils.macroBuildWithParameters` maps `.manim` elements to Haxe code — auto-injects `ResolvedSettings` parameter
- **Settings naming**: `buildName` for single builder override, `<element>BuildName` for multiple (e.g. `radioBuildName`, `radioButtonBuildName`)
- **Slider**: Supports custom float range (`min`, `max`, `step` settings). Internally maps to 0-100 grid. Implements both `UIElementNumberValue` (int) and `UIElementFloatValue` (float). Uses incremental mode for efficient redraws. Emits both `UIChangeValue(Int)` and `UIChangeFloatValue(Float)` — only when the value changes (a drag that leaves it, or a push where it stands, says nothing; `setFloatValue`/`setIntValue` from code move the baseline), `onChange`/`onFloatChange` likewise. `direction` setting / `slider.direction` (`Auto` reads `#start`/`#end`: vertical when they differ in y and not in x; `Vertical` drags along y).
- **Sound events**: a button pushes `UIHover(over:Bool)` on enter/leave (not when disabled); a dropdown pushes `UIOpen`/`UIClose` as its panel starts to open/close. Exhaustive switches over `UIScreenEvent` need these cases. `UIScreenBase.dispatchScreenEvent` plays the widget's sound first (`playWidgetSound` → `audio.playUi(key, own)`; key from `widgetSoundKey`: hover/click/toggle/change/open/close; `own` from `sound.<key>` in the widget's root settings via `UIElementRootSettings` — button, checkbox, dropdown, slider — or an interactive's metadata). Every interactive registered through `addInteractives` (a panel's, a card hand's cards) plays `ui.click` on its click by default — `sound.click => none` in its metadata silences it; its hover is silent. A screen's music (`screenMusic`) comes from the first `addBuilderResult` whose root settings say `music =>`, its ambience (`screenAmbience`, a looping sound held while the screen is up, `audio.playAmbience`) from the first that says `ambience =>`; `ScreenManager.applyScreenAudio` applies both on every mode change (`screenAudioFor(mode, of)`: the dialog's own else its caller's, the single's else the master's). A jukebox's key (`music.click` with `autoStatus`/`bind`) is held `pressed` while its track is heard: `UIScreenBase.update` checks the keys (`musicKeyHolds`, found again when the interactives change), `isKeyHeld(id)`, and every `UIRichInteractiveHelper` on the screen writes `pressed` for a held key (`UIHeldKeys`, its `show`). A field added to `UIScreenBase` takes a name a screen will not use for a control (`screenMusic`, not `music`): a subclass may not redeclare a var, so a common word breaks every screen that has it.
- **Parts checked when made**: a list panel's `mask` placeholder and `#scrollbar` point, a dropdown's `#selectedName`, a slider's `#start`/`#end` are checked in the constructor; the slider and the progress bar build there too (a starting slider value past 0..100 is clamped for that build, the first update redraws with `min`/`max`). A list item's interactives must have the item's index as id (checked as the items are built). An unknown argument is refused even when pre-resolved (`tile`).
- **Progress bar**: Display-only component (`UIMultiAnimProgressBar`). Built once, incrementally, when made; `setIntValue` changes `value` in place (`getResult()` stays the same object). Falls back to a whole rebuild on every change once `setParameter("value")` throws `untracked_param` (`incremental` false). The widget passes only `value` (plus pass-through settings). Screen helper: `addProgressBar(builder, settings, initialValue)`.
- **Scrollable list scrollbar**: Built with incremental mode — scroll events use `setParameter("scrollPosition", ...)` instead of full rebuild. A scrollbar programmable with a `status` parameter and a `#thumb` is a dragged `UIMultiAnimScrollbar` (`list.scrollbarWidget`; the list forwards the mouse over the bar and every event while the thumb is held, `isScrollbarDragging()`), the position-only one shows where the list is. `scrollbar.*` settings reach the scrollbar programmable; the list's bare `font`/`fontColor` do not (`explicitlyPrefixed` in `UIScreen`). Widgets look up a `#name` that lives in `@()` arms with `BuilderResult.getNamedDrawn(name)` (an unmatched arm is out of the scene graph, not hidden, so a parent walk alone finds it).
- **Scrollbar**: `UIMultiAnimScrollbar` — contract: `status:[normal,hover,pressed]`, `panelHeight`/`scrollableHeight`/`scrollPosition` (lengths along the bar), optional `disabled`/`direction` params, `#thumb` (hit-tested bounds), optional `#track`/`#up`/`#down`; root settings `arrowStep`, `scrollSpeed`. `create(builder, name, panelLength, scrollableLength, position, direction, extraParams)`, `fromResult`, `fits(builder, name)`, `buildParams`; `onChange`, `UIChangeValue`, `position`, `setRange`, `scrollBy`. Screen helper: `addScrollbar(builder, settings, panelLength, scrollableLength, position)` (`buildName`, `direction`, `arrowStep`).
- **Scrollable list items**: Items built with incremental `BuilderResult` — state changes (`status`, `selected`, `disabled`) use `setParameter()` directly instead of pre-built combos.
- **Scrollable list custom item params**: `UIElementListItem.params:Map<String, Dynamic>` passes arbitrary parameters to the item `.manim` template. Merged after built-in params (`title`, `status`, etc.) in `buildItem()`. The item programmable must declare matching parameters.
- **Scrollable list per-item base status**: `UIElementListItem.baseStatus:String` defines the resting visual status (e.g. `"active"`, `"completed"`). Used as initial `status` in `buildItem()` and as reset target after hover/press ends. Falls back to `"disabled"` if `item.disabled`, then `"normal"`.
- **Scrollable list runtime API**: the list keeps its own copy of the items it is made with (`list.items`; a dropdown's `items` is its list's array, so `setItems` there shows in the dropdown). `setItems(newItems, ?selectedIndex, ?preserveScroll)` replaces content at runtime (force-applies selection visual even if index unchanged); `scrollToIndex(idx)` scrolls to make item visible; `scrollToAndSelect(idx)` combines scroll + select; `clickMode` (`SingleClick`/`DoubleClick`) controls action event; `disabled` dims list (alpha 0.5) and shows selected in disabled variant. Events: `UIClickItem` (single-click mode), `UIDoubleClickItem` (double-click mode). Setting: `clickMode => "single"` or `"double"`.
- **List item tiles**: `UIElementListItem.tileRef` uses `TileRef` enum (`TRFile`, `TRSheet`, `TRSheetIndex`, `TRTile`, `TRGeneratedRect`, `TRGeneratedRectColor`) for structured tile references. Legacy `tileName` (plain string) still works. `TileHelper` class provides static helpers for builder params: `TileHelper.sheet("atlas", "tile")`, `TileHelper.file("img.png")`, `TileHelper.generatedRect(w, h)`, `TileHelper.generatedRectColor(w, h, color)`.
- **`tile` parameter type**: `.manim` `name:tile` declares a tile parameter (no default allowed). Use with `bitmap($name)`. Both backends take an `h2d.Tile` or a file name (codegen's field is `Dynamic`, loaded through `_pb.tileParam`); in builder build params `TileHelper` also works.
- **Full component reference**: See `docs/manim.md` "UI Components" section for all parameter contracts, settings, and events
- **Tabs**: `UIMultiAnimTabs` — tab bar with per-tab content management via `beginTab()`/`endTab()`. Uses `ContentTarget` interface for screen element routing. Settings: `buildName` (tabBar), `tabButtonBuildName` (tab), `tabButton.*` (prefixed to buttons), `tabPanel.width`/`tabPanel.height` (panel size), `tabPanel.contentRoot` (behavioral — enables relative coordinate mode by naming a `#point` element in the tabBar programmable). In relative mode, each tab gets its own `h2d.Layers` at the named element's position, so screen layers work within the panel. Events: `UIChangeItem(index, items)`.
- **Text input**: `UIMultiAnimTextInput` wraps `h2d.TextInput` inside a `.manim` programmable frame. Requires programmable with `status:[normal,hover,focused,disabled]=normal`, `placeholder:bool=true`, and `#textArea point`. Settings: `buildName`, `font`, `fontColor`, `cursorColor`, `selectionColor`, `text`, `placeholder`, `maxLength`, `multiline`, `readOnly`, `disabled`, `filter` (`numeric`/`alphanumeric`/`none`), `inputWidth`, `tabIndex`. `TextInputFilter` enum: `FNumericOnly`, `FAlphanumeric`, `FCustom(fn)`. Screen helper: `addTextInput(builder, settings, ?initialText)`. Events: `UITextChange(text)`, `UITextSubmit(text)`, `UIFocusChange(focused)`. `textInput.insertTabs = null` so Tab is not consumed. Its events reach the screen before any mouse event has (focus by Tab or `focus()`): `addElement` sets `screenEventSink`. A push asks for focus and `update()` gives it (`focusPending`), after Heaps' own events, which would blur a field focused from the push. Enter-advance deferred to `update(dt)` to avoid Heaps event conflicts.
- **Tab navigation**: `UITabGroup` — Tab/Shift+Tab cycling between `UIMultiAnimTextInput` elements. `enableTabNavigation(mode:TabWireMode = Autowire)` creates tab group; `Autowire` mode handles Tab key automatically in `onKey()`. `tabIndex` setting for explicit ordering (auto-assigned if omitted). `enterAdvances:Bool` flag advances focus on Enter. `advanceFrom(source)` for deferred enter-advance. Duplicate `tabIndex` values throw. Skips disabled inputs.

## Interactives

`interactive()` elements create hit-test regions with optional typed metadata:

```manim
interactive(200, 30, "myBtn")
interactive(200, 30, "myBtn", debug)
interactive(200, 30, "myBtn", action => "buy", label => "Buy Item")
interactive(200, 30, $idx, price:int => 100, weight:float => 1.5, action => "craft")
```

Metadata supports typed values matching the settings system: `key => val` (string default), `key:int => N`, `key:float => N`, `key:string => "s"`, `key:bool => true`, `key:color => #RGB`. Untyped `key => true`/`key => false` auto-infers bool type. Keys and values can be `$references`. Access: `metadata.has(key)`, `metadata.getStringOrDefault(key, default)`, `metadata.getIntOrDefault(key, default)`, `metadata.getBoolOrDefault(key, default)`, etc.

**UI integration:**
- `UIInteractiveWrapper` — thin wrapper implementing `UIElement`, `StandardUIElementEvents`, `UIElementIdentifiable`
- `UIElementIdentifiable` — opt-in interface with `id`, `prefix`, `metadata:BuilderResolvedSettings`
- Screen methods: `addInteractive()`, `addInteractives(result, prefix, ?eventPriority)`, `removeInteractives(prefix)`, `getInteractive(id)` (O(1) map lookup), `getInteractivesByPrefix(prefix)`
- **Rebuild sync** — `addInteractives` on an incremental source installs a rebuild listener that keeps that `(source, prefix)` registration in line with `source.getInteractives()`: new interactives are wrapped (at `eventPriority` when one was given — `UIPanelHelper` passes `Overlay`), dropped ones unregistered, and a wrapper whose object a `@switch`/repeat rebuild recreated under the same id follows the new object (`UIInteractiveWrapper.rebind`), keeping its hover, `disabled` and priority. Other sources under the same prefix are never touched (`wrapper.source`). The screen never detaches interactive objects — they belong to the builder — so a hidden-then-shown container and `removeInteractives` → `addInteractives` on the same result both work. An `autoStatus` interactive that appears only after registration creates the auto helper then; `removeInteractives(prefix)` unbinds only the removed wrappers' autoStatus bindings (child prefixes keep theirs)
- Events: emits `UIInteractiveEvent(event, id, metadata, pointer)` — pattern match in `onScreenEvent` (`pointer`: the `Pointer` that made it, below):
  ```haxe
  case UIInteractiveEvent(UIClick, id, meta, pointer): // clicked interactive
  case UIInteractiveEvent(UIEntering(_), id, meta, pointer): // hover enter
  case UIInteractiveEvent(UILeaving, id, meta, pointer): // hover leave
  case UIInteractiveEvent(UIPush, id, meta, pointer): // mouse down
  case UIInteractiveEvent(UIClickOther(button), id, meta, pointer): // right (1) / middle (2) click, or a finger's long press (1)
  case UIInteractiveEvent(UIClickOutside, id, meta, pointer): // clicked outside
  ```
- **Event filtering**: `events: [hover, click, push]` metadata controls which events are emitted. `EVENT_HOVER=1`, `EVENT_CLICK=2`, `EVENT_PUSH=4`, `EVENT_ALL=7` (default)
- **Buttons and touch** (UI-44): `UIPush`/`UIClick` are the left button's (a finger's too); another button's release on an interactive is `UIClickOther(button)` (needs `click`), its press sends nothing. A finger held `UIInteractiveWrapper.longPressSeconds` (0.5; `longPress:float => s` in the metadata, 0 none) is `UIClickOther(1)` and its lift no `UIClick` (the wrapper is a `UIElementUpdatable`; `OnLeave` cancels; never the mouse). `PointerEvent.last` / `screen.lastPointerKind` (`PointerKind.Mouse`/`Touch`), noted by `ControllerEventHandler` on every press, move, release. A long press is the first finger's on the interactive (`pressControl`); another finger's lift leaves it
- **autoStatus metadata**: `autoStatus => "status"` auto-wires Normal→Hover→Pressed state machine at screen level. `addInteractives()` detects it, creates internal `UIRichInteractiveHelper`, and handles events automatically via `dispatchScreenEvent()`. Advanced: `screen.getAutoInteractiveHelper()` for `setDisabled()`, `setParameter()`, etc.
- **Bind metadata**: `bind => "status"` for manual wiring with a custom `UIRichInteractiveHelper` (e.g., `UICardHandHelper`). Cannot coexist with `autoStatus` on the same interactive.
- **`UIRichInteractiveHelper`** — state binding helper: `register(result, ?prefix, metadataKey)` scans for given metadata key (default: `"bind"`); `handleEvent(event)` drives Normal→Hover→Pressed→Normal state machine via `setParameter()`; `setDisabled(id, disabled)` for disabled state; ids are `'<prefix>.<identifier>'` when registered with a prefix — `getBindingIds(prefix, out)` lists them; `hasBinding(id)`, `unregisterByPrefix(prefix)`, `bind()`/`unbind()`/`unbindAll()`/`resetState(id)`/`setHoverState(id)`/`setParameter(id, param, value)` for manual control; `getSource(id)` returns the bound `UIInteractiveSource` (a `BuilderResult` or a codegen instance; for an interactive a `dynamicRef` placed, that ref's result). Key `"autoStatus"` is reserved for screen auto-wiring.
  - `resync(source, ?prefix, metadataKey = "bind")` — re-diff bindings after structural changes (e.g. `@switch` arm flip, param-dependent `repeatable` rebuild). Drops ids no longer in `source.getInteractives()`, binds new ones; preserves `currentState` on existing bindings (does NOT reset to Normal) and moves an existing binding's `target` to the result that holds its interactive now (a `dynamicRef` template swap or rebuild makes a new child with the same ids). Screen-registered helpers (`autoStatus`) are resynced automatically via a rebuild listener installed in `addInteractives`; **manually-registered helpers must call `resync()` explicitly** — `UICardHandHelper` does this via a per-card rebuild listener. Use when a helper's source programmable contains `@switch` or param-dependent `repeatable` that may change the interactive set.
- **`UIInteractiveSource` interface** (`src/bh/ui/UIInteractiveSource.hx`) — abstraction over "anything that exposes interactives and can notify on rebuilds". Methods: `getInteractives():Array<MAObject>` (the interactives drawn now, the same from both: an `@()`/`@else`/`@switch` arm not shown is left out, a fading-out arm until its fade ends; a binding dropped with it comes back at `normal` on the resync after it is shown again), `isIncremental:Bool` getter, `addRebuildListener(fn:Void->Void)` / `removeRebuildListener(fn)`, `setParameter(name, value)`. Implemented by `BuilderResult` (runtime builder path) and codegen-generated programmable instances (`@:manim`). Both list the interactives of a programmable placed by `staticRef`/`dynamicRef` (the builder through the ref's own result, codegen from the scene graph); a `bind`/`autoStatus` there drives the `dynamicRef` result that placed it (binding `target`; `getSource` returns it), else the enclosing source (a `staticRef` target). A rebuild inside a `dynamicRef` child or a parameterized slot fires the enclosing source's rebuild listeners, so the screen resyncs. Consumed by `UIRichInteractiveHelper.resync()` and `UIScreen.syncInteractivesFrom` to re-diff bindings after rebuilds. Use this type when writing helpers that should work against both builder and codegen results.
- **`LiveProgrammable` interface** (`src/bh/multianim/LiveProgrammable.hx`, extends `UIInteractiveSource`) — what a tool sees of a built programmable, the same from `BuilderResult` and from a codegen `@:manim` instance: `getRoot()`, `getProgrammableName()`, `getNamedKeys()` (the builder's `names` keys: `"name"`, `"name idx"`, `"name ix iy"`; an indexed name's base key is present beside its entries, holding all of them, as in the builder), `getNamedDrawn(name, ?index, ?indexY)` (the object of the name that is visible under the root — of several `@()` arms, the matching one; null when none is drawn), `getSlotEntries()` (`{key:SlotKey, handle}`), `getDynamicRefKeys()`, `getDynamicRefResults()` (every dynamicRef child, one per site: unnamed sites sharing a key, which `getDynamicRef` refuses, each give theirs; `UIRichInteractiveHelper` finds a binding's owner through it), `getParameterValues()` (an enum as its value's name, a `bool` as `1`/`0`, a color as `0xAARRGGBB`, a tile left out; empty for a non-incremental result). Names, slots and refs inside `@switch` arms or param-dependent repeats are listed while their arm or iteration is built. `ProgrammableCodeGenTest.testLiveProgrammableParity` holds the two implementations to the same answers — add a programmable to its case list when a feature touches names, slots or refs. In dev builds a codegen instance registers itself on the loader's `ReloadableRegistry` (`registerLiveFrom` in the generated constructor, `onAdd`/`onRemove` attach and detach), so the DevBridge lists it beside the `BuilderResult`s (`getAllLive()` → `LiveEntry`, `result` null for an instance); hot reload only ever walks the `BuilderResult` handles.
- **`BuilderResult.addRebuildListener(fn:Void -> Void)` / `removeRebuildListener(fn)`** — fires once per rebuild cycle after parameters change and the incremental context has re-evaluated visibility/expressions. Snapshotted before dispatch, so listeners may unregister themselves during the callback. Throws if `isIncremental` is false (non-incremental results never rebuild). Codegen no-op setters short-circuit before firing, so repeated `setParameter(name, sameValue)` does not cascade. Also fires when a `dynamicRef` child or parameterized slot of the result rebuilds on its own `setParameter` (outward, at any depth; not while the result's own update forwards into it). Use to resync helpers whose state depends on which interactives/slots/named elements are currently live (e.g. after `@switch` arm flips).
- **`UITooltipHelper`** — screen-driven tooltip helper: `startHover(id, buildName, ?params)`, `cancelHover(id)`, `show()`, `hide()`, `update(dt)`; configurable delay, position, offset, layer; per-interactive overrides: `setDelay()`, `setPosition()`, `setOffset()`; `updateParams(params)` for incremental parameter update on active tooltip; `rebuild(?params)` for full rebuild with new or original params
- **`UIPanelHelper`** — screen-driven panel helper: `open(id, buildName, ?params)`, `openAt(x, y, buildName, ?params, ?closeMode)`, `close()`, `isOpen()`, `getPanelResult()`, `handleOutsideClick(event)`; auto-registers panel interactives with prefix; `OutsideClick` / `Manual` close modes; per-interactive overrides: `setPosition()`, `setOffset()`; pushes `UICustomEvent(EVENT_PANEL_CLOSE, interactiveId)` on close (not emitted for `openAt` since there is no interactiveId); multi-panel support via named slots: `openNamed(slot, ...)`, `closeNamed(slot)`, `closeAllNamed()`, `isOpenNamed(slot)`, `getNamedPanelResult(slot)`. **Auto-wiring** (recommended): `createPanelHelper(builder, ?defaults, ?tweens)` creates and registers the helper — `handleOutsideClick()` runs automatically in `dispatchScreenEvent()`, `checkPendingClose()` runs in `update()`. Manual: `registerPanelHelper(helper)` / `unregisterPanelHelper(helper)`. `clear()` unregisters all.
- **Cursor support** — `UIElementCursor` interface with `getCursor():hxd.Cursor` for state-dependent cursor
  - `CursorManager` — static registry (like `FontManager`); pre-registers Heaps cursors: `default`, `pointer`/`button`, `move`, `text`, `hide`/`none`
  - `registerCursor(name, cursor)` / `unregisterCursor(name)` / `getCursor(name)` for custom cursors (`unregisterCursor` of an OS cursor's name gives the OS cursor back; a file's reload unregisters the cursors it dropped, `unregisterDroppedBy`)
  - `setDefaultInteractiveCursor(cursor)` — global default for UI elements (defaults to `Button`/pointer)
  - `setDefaultCursor(cursor)` — fallback when not hovering any element (defaults to `Default`)
  - All built-in components (Button, Checkbox, Slider, Dropdown, TabButton, ScrollableList) implement `UIElementCursor`
  - Interactive per-state cursors via metadata: `cursor => "pointer"`, `cursor.hover => "move"`, `cursor.disabled => "default"`
  - Unknown `cursor.*` suffixes throw (valid: `cursor.hover`, `cursor.disabled`)
  - `setOverrideCursor(cursor)` — a cursor shown whatever is hovered, set at once (the card hand hides the cursor this way while its arrow targets); `setOverrideCursor(null)` clears it and sets nothing itself, the controller sets the hovered element's cursor again. `getOverrideCursor()`, `getOverrideVersion()` (changes on every set or clear)
  - Controller plumbing in `UIDefaultController.updateCursor()` — run on every move and every frame (`update`), so a hovered element's cursor follows its state without the mouse leaving it; calls `hxd.System.setCursor()` only when the override or the element's cursor changed since it last did, so a cursor game code sets directly lasts until the UI's own changes
- **Hidden elements take no pointer** — `UIDefaultController` hit-tests only elements whose object and every parent are visible (`UIDefaultController.isShown`): a hidden button under a shown one at the same place passes the click on; an interactive in a hidden `@()` arm takes none. A captured element (a drag in progress) keeps its capture
- **Touch** — `PointerEvent.isTouch(event)` (`UIController.hx`). `ControllerEventHandler` places a finger's press, move and release at the event's own `relX`/`relY` through the scene (left unwritten: Heaps' scene events read the same event later); every other event at `scene.mouseX`/`mouseY`. `UIDefaultController.handleClick` runs `handleMove` before a touch press and sends `OnLeave` after a lift (`lift`)
- **Multi-touch** — each pointer is a `Pointer` (`UIController.hx`: `Pointer.mouse`, or a finger from press to lift, made by `PointerEvent.pointerOf(event)` and dropped by `PointerEvent.lifted` after the lift is handled; `==` compares), on `EventWrapper.pointer` and `UIInteractiveEvent(event, id, metadata, pointer)`. `UIDefaultController` keeps a `ControllableImpl` per pointer (`mouseControl`, `fingerControls`; `controlOf(pointer)`): its `over` (hover), its capture (`captureEvents`), the `control` of its events (`Controllable.pointer`). Keys and the wheel go through the mouse's. `enter`/`leave`: `OnEnter` for the first pointer over an element, `OnLeave` for the last (`overByAnother`). Outside clicks (`OutsideClicks`): a subscription made in a press belongs to that pointer; with none down, or once it lifts (`forget`), any pointer's release ends it. A lifted finger's control is dropped, capture and all. The cursor follows `mouseControl.over`. One drag per component: card hand `dragPointer`, grid `cellDragPointer` (both compare `PointerEvent.current`, the pointer of the event being handled), draggable `activeWrapper.control`, slider and scrollbar `dragControl`
- **Event priority** — `UIElementPriority` opt-in interface with `eventPriority:Int`. Higher values receive events first when overlapping. Elements without it default to 0. `UIInteractiveWrapper` implements it, reads from `eventPriority:int` metadata (e.g. `interactive(w, h, id, eventPriority:int => 10)`). `UIInteractiveWrapper.eventPriority` is publicly writable for programmatic override. `UIDefaultController` sorts hit elements by priority, then the one drawn on top first (`compareDrawOrder`: a later child of their common ancestor, a child over its parent; stable sort, registration order only for two in no one tree). `UIEventPriority` class provides named tiers: `Content` (0), `Overlay` (100), `Modal` (200). Use arithmetic for fine-tuning (e.g. `Overlay + 2`). Dropdown sets `Overlay` when open, `Content` when closed. `UIPanelHelper` sets `Overlay` on panel interactives
- **Event bubbling** — `UIElementEventWrapper.consumed:Bool` (default `true`). Handlers set `wrapper.consumed = false` to pass events to the next overlapping element. Click, release, key, wheel events bubble; hover (enter/leave) stays single-element (topmost only)

## Indexed Names, Slots, Components

**Indexed named elements** — `#name[$i]` inside `repeatable` creates per-iteration named entries (`name_0`, `name_1`, ...):
- Builder: `result.getUpdatableByIndex("name", index)`
- Codegen: `instance.get_name(index)` returns `h2d.Object`
- The index can be an expression of the enclosing repeatables' loop variables, numbers and `@final`s of those (`#card[$row * 3 + $c]`, `+ - * / % div`, parentheses, unary minus; each coordinate of `#name[x, y]` too), so nested or sibling repeatables number one list; no parameter (parse error: the index is the key, fixed when built). `UNTIndexed(name, index:ReferenceableValue)` (`RVReference(v)` for a plain `$v`): the builder's `indexValueFor`, codegen's `unrolledIndex` (macro-time, per unrolled copy); `indexText`/`indexedNameText`/`indexCollisionHint` (MultiAnimParser) for messages

**Slots** — `#name slot` or `#name[$i] slot` for swappable containers:
- Builder: `result.getSlot("name")` or `result.getSlot("name", index)` returns `SlotHandle`
- Codegen: `instance.getSlot("name")` or `instance.getSlot("name", index)`
- Existence check: `result.hasSlot("name")` / `result.hasSlot("name", index)` — never throws, returns `false` when unknown or when the requested kind/index doesn't match (useful for indexed slots whose iteration count can shrink at runtime)
- `SlotHandle` API: `setContent(obj)`, `clear()`, `getContent()`, `isEmpty()`, `isOccupied()`, `data` (arbitrary payload)
- Mismatched access (index on non-indexed or vice versa) throws

**Parameterized slots** — `#name slot(param:type=default, ...)` for visual state management:
- Same parameter types as `programmable()`: `uint`, `int`, `float`, `bool`, `string`, `color`, enum, range, flags
- Conditionals (`@()`, `@else`, `@default`) and expressions (`$param`) work inside the slot body
- Scope: slot bodies see the slot's own params plus enclosing `@final` constants declared before the slot (works on build, `setParameter` rebuilds, and the codegen `buildSlotContent` path). Enclosing programmable params and loop vars are NOT visible — a slot rebuild only receives slot params
- `SlotHandle.setParameter("name", value)` updates visuals via `IncrementalUpdateContext`
- Content goes into a separate `contentRoot` (decoration always visible, not hidden by `setContent`)
- Codegen: `setParameter()` supported — parameterized slots built via `buildParameterizedSlot()` at runtime with full incremental support

**Drag-and-drop** — `UIMultiAnimDraggable` with slot integration:
- **`DropZoneId` enum** — structured zone identifiers: `GridCell(grid, col, row)` for grid cells, `SlotZone(baseName, ?index)` for slot-based zones, `SlotZone2D(baseName, indexX, indexY)` for 2D-indexed slots, `Named(name)` for custom zones. `DropZoneIdTools.format(id)` for debug display
- `addDropZonesFromSlots("baseName", builderResult, ?accepts)` — batch drop zone creation (auto-generates `SlotZone`/`SlotZone2D` IDs)
- `removeDropZone(id:DropZoneId)` — uses `Type.enumEq` for comparison
- `createFromSlot(slot)` — creates draggable from slot content, tracks `sourceSlot`
- `cancelDrag()` — programmatically cancel an in-progress drag. Restores origin, alpha, layer, source slot, clears zone highlights, fires `DragCancel`. No-op when not dragging. Also triggered automatically when `enabled` is set to `false` during drag
- `swapMode` — swaps contents when dropping onto an occupied slot. Requires `sourceSlot` (use `createFromSlot`); setting `true` without `sourceSlot` throws
- `payload:Dynamic` — general-purpose data field for `accepts` callbacks (auto-set by `makeDraggableFromCell`)
- `sourceGrid:Null<UIMultiAnimGrid>` / `sourceCellCoord:Null<CellCoord>` — source tracking for cross-grid transfers (auto-set by `makeDraggableFromCell`)
- Zone highlight callbacks: `onDragStartHighlightZones`, `onDragEndHighlightZones` on draggable
- Zone reject callbacks: `onDragStartRejectZones` on draggable, `DropZone.onZoneReject` per-zone
- Per-zone: `DropZone.onZoneHighlight` callback for hover state
- `DragEvent` enum includes `ZoneRejectEnter(zone)` / `ZoneRejectLeave(zone)` for three-state feedback

## Higher-Order Components (UIHigherOrderComponent)

`UIHigherOrderComponent` interface (`src/bh/ui/UIHigherOrderComponent.hx`) — lifecycle auto-wiring for complex UI components (Grid, CardHand) that manage their own scene graph and span multiple layers.

**Interface methods:** `update(dt)`, `onMouseMove(x, y):Bool`, `onMouseClick(x, y, button):Bool`, `onMouseRelease(x, y, ?button):Bool` (`button` null = left; drags end on a left-button release only), `handleScreenEvent(event):Bool`, `getObject():h2d.Object`, `dispose()`.

**Implementors:** `UIMultiAnimGrid`, `UICardHandHelper`

**Screen auto-wiring:** `registerComponent(comp)` / `unregisterComponent(comp)` on `UIScreenBase`. Registered components auto-receive:
- `update(dt)` — called in `super.update(dt)` after panel helpers
- Mouse events — `dispatchMouseMove()` / `dispatchMouseClick()` try components first (registration order), fall through to screen overrides
- Screen events — `dispatchScreenEvent()` forwards to components before `onScreenEvent()`
- Disposal — `clear()` calls `dispose()` on all registered components

**Factory methods on UIScreenBase:**
- `createGrid(builder, config, ?settings)` — creates + registers, no scene graph add (for macro use)
- `addGrid(builder, config, ?layer, ?settings)` — creates + adds to layer
- `addCardHand(builder, ?config, ?settings)` — creates + registers + returns helper

**Settings integration:** `applyGridSettings(config, settings)` and `applyCardHandSettings(config, settings)` apply `.manim` `settings {}` values to config fields. Grid: `originX/Y`, `swapPathName`, `swapEnabled`. CardHand: `anchorX/Y`, card dimensions, fan/linear layout, hover/targeting, pile positions, path/arrow names.

**Macro support (`macroBuildWithParameters`):** `PVComponent` placeholder value for component-returning factories. Macro detects `UIHigherOrderComponent` return type and generates `PVComponent(factory, null)` wrapper. Builder calls `getObject()` for scene graph placement. Grid works in macro; CardHand uses `addCardHand()` only (multi-layer architecture prevents single-placeholder representation).

**Dispatch pattern:** `UIControllerScreenIntegration` uses `dispatchMouseMove()` / `dispatchMouseClick()` instead of direct `onMouseMove()` / `onMouseClick()` — enables component event interception before screen handlers. Key coexistence semantics:
- `dispatchMouseMove()` — notifies components but always returns true (never blocks interactive processing)
- `dispatchMouseClick()` — push (non-release) notifies components but never blocks; only release can block (returns false when consumed, e.g. card hand drag end). The release is forwarded with its button (`onMouseRelease(x, y, button)`). Controller preserves outside-click tracking even when consumed.
- `dispatchScreenEvent()` — runs autoStatus + panelHelpers first, then tries components. Skips `onScreenEvent()` when a component consumed the event.

**UIComponentHost interface** (`src/bh/ui/UIComponentHost.hx`): Decouples CardHand, UIRichInteractiveHelper, UIPanelHelper, and UITooltipHelper from concrete UIScreenBase. Methods: `addObjectToLayer`, `addInteractives`, `removeInteractives`, `getInteractive`, `getAutoInteractiveHelper`, `onScreenEvent`. UIScreenBase implements it. `onScreenEvent` on the interface is used by `UIPanelHelper` to push its `EVENT_PANEL_CLOSE` notification back into the host.

**Hot reload** (`#if MULTIANIM_DEV`):
- `wireGridReload(parentResult, grid, ?prefix)` — hooks `onReload` to re-apply `originX`/`originY` from settings
- `wireCardHandReload(parentResult, cardHand, ?prefix)` — hooks `onReload` to re-apply `anchorX`/`anchorY`
- Grid layers: `setLayer()` uses incremental mode for hot-reload of layer programmables
- Grid: `setOrigin(x, y)` repositions root (all children move automatically)

## Grid Component

`UIMultiAnimGrid` — 2D grid component (rectangular or hexagonal) that manages cell state, rendering via `.manim` programmables, drag-drop integration, and card hand targeting. Follows the helper/manager pattern (like `UICardHandHelper`). Implements `UIHigherOrderComponent`.

**Files:**
- `src/bh/ui/UIMultiAnimGrid.hx` — main component
- `src/bh/ui/UIMultiAnimGridTypes.hx` — types: `GridType`, `GridEvent`, `GridConfig`, `CellCoord`, `CellVisual<T>`, `CellVisualFactory<T>`, delegates

**Construction:**
```haxe
var factory = new DefaultCellVisualFactory(builder, {
    cellBuildName: "gridCell",       // .manim programmable name for cells
    cellBuildDelegate: null,         // optional per-cell override (buildName + params)
    highlightParam: "highlight",     // cell param for drag highlight state (default: "highlight")
    statusParam: "status",           // cell param for hover status (default: "status")
    highlightDelegate: null,         // optional per-cell highlight value delegate
});
var grid = new UIMultiAnimGrid(builder, {
    gridType: Rect(50, 50, 4),      // Rect(cellWidth, cellHeight, ?gap) or Hex(orientation, sizeX, sizeY)
    cellVisualFactory: factory,      // factory that builds cell visuals
    originX: 0, originY: 0,         // grid root position
    snapPathName: "snapAnim",       // animatedPath for drop snap (null = instant)
    returnPathName: "returnAnim",   // animatedPath for drag cancel return (null = instant)
    swapPathName: "swapAnim",       // animatedPath for displaced item during swap (null = falls back to returnPathName, then instant)
    swapEnabled: true,              // enable swap semantics on occupied cell drops (default: false)
    swapAccepts: null,              // (cell, draggable) -> Bool; null = isOccupied() default
    swapAnimContainer: swapLayer,   // h2d.Object parent for in-flight swap visuals (null = grid root fallback)
    tweenManager: screenManager.tweens, // optional TweenManager for cell lifecycle animations (null = instant)
    cellDragEnabled: true,          // cells with data become draggable on press (default: false)
    cellDragFilter: null,           // (col, row, data) -> Bool; null = all with data
    cellDragContainer: dragLayer,   // h2d.Object parent for drag visual (null = grid root at high z-order)
});
```

**CellVisual<T> interface:** Wraps the visual representation of a grid cell. The grid manages highlight/status state through typed methods. Game-specific parameters accessible via `getResult()`.
- `object:h2d.Object` — scene graph object
- `setHighlight(value)` / `setStatus(value)` — typed state updates
- `beginUpdate(?data:T)` / `endUpdate()` — batch multiple state changes + data awareness
- `getResult():Null<BuilderResult>` — escape hatch for game-specific params

**CellVisualFactory<T> interface:** Factory for creating cell visuals. `DefaultCellVisualFactory<T>` wraps `MultiAnimBuilder`.
- `highlightDefault:String` — default highlight value (e.g. "none")
- `buildCell(coord, data, extraParams)` — create a cell visual
- `resolveHighlightValue(coord, accepts)` — determine highlight during drag/card targeting

**Cell programmable contract:** Must have parameters matching `highlightParam` (enum, default values "none"/"accept"/"reject") and `statusParam` (enum with "normal"/"hover"). Custom highlight values supported via `highlightDelegate` on factory config. Receives `col:int` and `row:int` automatically.

**GridType enum:**
- `Rect(cellWidth:Float, cellHeight:Float, ?gap:Float)` — rectangular grid
- `Hex(orientation:HexOrientation, sizeX:Float, sizeY:Float)` — hexagonal grid (POINTY or FLAT)

**Cell structure API:**
- `addCell(col, row, ?data, ?params)` — add single cell
- `removeCell(col, row)` — remove cell
- `hasCell(col, row)` — check existence
- `cellCount()` — total cells
- `addRectRegion(cols, rows)` — batch add 0..cols-1, 0..rows-1
- `addHexRegion(centerCol, centerRow, radius)` — batch add hex ring (radius 1 = 7 cells, radius 2 = 19 cells)

**Cell data API:**
- `set(col, row, data, ?params)` — set data + optional visual params
- `get(col, row)` — get data (null if empty)
- `clear(col, row)` — clear data, reset visuals to defaults
- `isOccupied(col, row)` — check if data is non-null
- `forEach((col, row, data) -> Void)` — iterate all cells
- `setCellParameter(col, row, param, value)` — set single visual param
- `setCellParameters(col, row, params)` — batch set visual params. A value the cell refuses (`unknown_param`, `invalid_param_value`) throws after the batch is ended (what was set applies), as `set(col, row, data, params)` does
- `getCellVisual(col, row)` — get `CellVisual<T>` for the cell (use `getResult()` for raw `BuilderResult`)
- `rebuildCell(col, row)` — full rebuild (e.g. when delegate returns different programmable)

**Coordinate queries:**
- `cellAtPoint(sceneX, sceneY)` — hit-test which cell is at scene coords (uses `globalToLocal`)
- `cellPosition(col, row)` — world (scene) position of cell origin
- `neighbors(col, row)` — existing neighbor cells (rect: 4-dir, hex: 6-dir)
- `distance(c1, r1, c2, r2)` — grid distance (rect: Manhattan, hex: hex distance)

**Mouse event routing** — call from screen overrides:
- `onMouseMove(sceneX, sceneY)` — handles hover enter/leave, returns true if over a cell
- `onMouseClick(sceneX, sceneY, button)` — emits `CellClick`, returns true if cell clicked

**GridEvent enum** (via `onGridEvent` callback):
- `CellClick(cell, button)` — cell was clicked
- `CellTargetEnter(cell, source)` / `CellTargetLeave(cell, source)` — something starts / stops targeting a cell; `source:CellTargetSource` is `Mouse` (plain hover), `Drag(draggable)` (a draggable over the cell) or `Card(cardId)` (a card's targeting arrow)
- `CellDrop(cell, draggable, sourceGrid, sourceCell, ctx)` — draggable dropped on cell. `ctx:DropContext` controls post-drop animation
- `CellSwap(source, target, draggable, ctx)` — draggable dropped on occupied cell with `swapEnabled=true`, or programmatic `swapCells()`. `ctx:SwapContext` controls swap animation. `draggable` is null for programmatic swaps. `ctx.programmatic` distinguishes drag vs API
- `CellDragStart(cell, draggable)` — cell drag started (`cellDragEnabled`). Draggable is a data carrier (payload, sourceGrid, sourceCellCoord)
- `CellDragEnd(cell)` — cell drag ended (drop, cancel, or swap complete)
- `CellCardPlayed(cell, cardId)` — card played on cell (from card hand targeting)
- `CellDataChanged(cell, oldData, newData)` — data changed via `set()` or `clear()`

**DropContext** (passed in `CellDrop` event):
- `ctx.accept()` — play snap animation (default)
- `ctx.reject()` — play return animation (draggable returns to origin)
- `ctx.acceptWithPath(pathName)` / `ctx.rejectWithPath(pathName)` — custom animation paths
- `ctx.onComplete(cb)` — fires after snap/return animation completes (accept: `DragSnapComplete`, reject: `DragCancel`)

**SwapContext** (passed in `CellSwap` event):
- `ctx.accept()` — swap both items (default). Dropped item snaps to target, displaced item animates to source via `swapPathName`
- `ctx.acceptWithSwapPath(pathName)` — custom animation path for displaced item
- `ctx.acceptWithPaths(snapPathName, swapPathName)` — custom paths for both dropped and displaced items
- `ctx.reject()` — cancel swap, draggable returns to origin
- `ctx.onComplete(cb)` — fires after both animations complete
- `ctx.programmatic` — `true` if triggered by `swapCells()`, `false` if triggered by drag-drop

**Cell swap API:**
- `swapCells(col1, row1, col2, row2, ?animated:Bool=true)` — swap two cells' data and visuals. Emits `CellSwap` with `ctx.programmatic=true`. If animated, uses `swapPathName` (fallback: `returnPathName`) for both items moving simultaneously. Both cells must exist
- Swap on drop: when `swapEnabled=true` and a draggable has a source cell, the `swapAccepts` delegate (or `isOccupied()` by default) decides whether to emit `CellSwap` or fall through to `CellDrop`. The dragged item snaps to target, the displaced item animates to the source cell. Cross-grid swaps work when `sourceGrid` is set (via `makeDraggableFromCell`)
- Swap path fallback chain: `SwapContext._swapPathName` > `GridConfig.swapPathName` > `GridConfig.returnPathName` > instant

**Built-in cell drag** (`cellDragEnabled: true` in config):
- Cells with data become draggable on left-click press — no external `UIMultiAnimDraggable` wiring needed
- Grid internally detaches cell visual, tracks mouse, finds drop targets via `cellAtPoint()`, handles snap/return/swap animations
- `cellDragFilter: (col, row, data) -> Bool` — optional filter for which cells can be dragged (null = all with data)
- `cellDragContainer: h2d.Object` — parent for drag visual (null = grid root at high z-order)
- Emits `CellDragStart(cell, carrier)` on drag begin, `CellDrop`/`CellSwap` on drop, `CellDragEnd(cell)` on completion
- The `draggable` in `CellDrop` is a lightweight data carrier (access `.payload`, `.sourceGrid`, `.sourceCellCoord`)
- The `draggable` in `CellSwap` is null for cell-drag-initiated swaps (same as programmatic swaps)
- Self-drop: grid auto-registers its own cells as drop targets (source cell excluded)
- Cross-grid drop: use `linkDropTarget()` to register other grids as drop targets
- `removeCell()` / `removeCellAnimated()` on the cell being dragged ends the drag: the dragged visual is dropped and `CellDragEnd` fires. Removed while the item already snaps/returns, the drag finishes normally and skips the missing cell

**Cross-grid linking** (for `cellDragEnabled`):
- `linkDropTarget(target, ?accepts)` — register another grid as a drop target for this grid's cell drags. `accepts: (targetCell, sourceCell, data) -> Bool`
- `unlinkDropTarget(target)` — unregister
- `UIMultiAnimGrid.linkGrids(a, b, ?accepts)` — static convenience for bidirectional linking

**External drag-drop integration** (manual `UIMultiAnimDraggable` wiring):
- `acceptDrops(draggable, ?accepts)` — register a `UIMultiAnimDraggable` to drop onto this grid's cells. Auto-creates `DropZone` per cell, manages highlight state. `accepts: (cell, draggable) -> Bool` filters valid targets. Highlight values determined by factory's `resolveHighlightValue()`
- `removeDrops(draggable)` — unregister draggable
- `makeDraggableFromCell(col, row, ?visualOverride)` — create draggable from cell content. Sets `sourceGrid`, `sourceCellCoord`, and `payload` on the draggable

**Card hand integration:**
- `registerAsCardTarget(cardHand, ?accepts)` — register grid cells as card play targets. Creates synthetic `UIInteractiveWrapper` per cell for the card hand's targeting system (a hex cell's is hit only inside its own hex, by `cellAtPointInto`: neighbouring hexes' rectangles overlap). `accepts: (cell, cardId) -> Bool` filters valid targets. Adds one `TargetHook` (`UICardHandTypes`: `owns`/`accepts`/`highlight`) to the hand's targeting, beside the game's own `acceptsFilter`/`onTargetHighlight` and never wrapped around them — a game may set its callbacks before or after
- `unregisterAsCardTarget(cardHand)` — unregister (targets, event listener and hook; `dispose()` does the same for every hand)

**Grid layers** — named per-cell overlays with z-ordering:
- `addLayer(name, {buildName, zOrder})` — register a named layer (base cells at z-order 0)
- `setLayer(col, row, layerName, ?params)` — build/rebuild layer programmable on a cell
- `clearLayer(col, row, layerName)` — remove layer from a cell
- `clearLayerAll(layerName)` — remove layer from all cells
- `clearAllLayers()` — remove all layers
- `getLayerVisual(col, row, layerName)` — `CellVisual<T>` for incremental updates (use `getResult()` for `BuilderResult`)
- `hasLayer(col, row, layerName)` — check existence
- `removeCell()` / `removeCellAnimated()` auto-clear layers on the cell

**External objects in layer hierarchy:**
- `addExternalObject(obj, zOrder)` — insert arbitrary object into grid's `h2d.Layers` at a z-order
- `removeExternalObject(obj)` — remove it

**Cell animations** (require `tweenManager` in config):
- `tweenCell(col, row, duration, properties, ?easing)` — animate cell object properties (e.g. shake, pulse). Non-destructive — cell stays in grid. The returned `Tween` is pooled: to cancel it later keep `tween.generation` and use `Tween.cancelIfCurrent(tween, generation)`
- `addCellAnimated(col, row, ?data, ?params, duration=0.3, ?initProperties, ?easing)` — add cell with entrance animation. `initProperties` are FROM values (e.g. `[Scale(0.0), Alpha(0.0)]` → cell scales/fades in from 0). Note `data`/`params` precede `duration`
- `removeCellAnimated(col, row, duration, properties, ?easing, ?onComplete)` — animate cell then remove. Properties are TO values (e.g. `[Scale(0.0), Alpha(0.0)]` → cell shrinks/fades out)
- `dispose()` cancels every cell tween and completes pending `removeCellAnimated` exits at once (object removed, `onComplete` called once, like swap animations); `rebuildCell()` cancels tweens on the visual it replaces

**Detach/reattach cell visual:**
- `detachCellVisual(col, row) -> Null<{object:h2d.Object, data, sceneX, sceneY}>` — remove visual from cell for free animation (e.g. fly to another location). Returns the detached object plus its data and scene position, or null if the cell doesn't exist. Cell data preserved but shows empty
- `reattachCellVisual(col, row)` — rebuild cell visual from existing data

**Lifecycle:**
- `getObject()` — root `h2d.Object`, add to scene via `addObjectToLayer(grid.getObject(), layer)`
- `update(dt)` — call from screen update for animation support. Completions fire after all animations stepped, so an `onComplete` may dispose the grid
- `dispose()` — clean up all resources, zones, and scene graph. In-flight work completes at once — each pending completion fires exactly once, at the latest when the grid that owns the animation is disposed (with linked grids, a target grid's `ctx` callbacks can fire from the source grid, which owns the snap): swap/snap animations (`ctx.onComplete` fires), `removeCellAnimated` exits, and accepted `acceptDrops` drops whose draggable is still snapping. Disposing one of two linked grids mid-swap (or both, in either order) is safe — the other grid's pending rebuild of the gone cell is skipped

**Callbacks:**
- `onGridEvent:(GridEvent) -> Void` — main event callback
- `onCellBuilt:(CellCoord, CellVisual<T>) -> Void` — called after each cell build (customize overlays etc.)

**Built-in cell drag pattern** (recommended for grid-to-grid):
```haxe
// Setup: two grids with built-in cell dragging
shipGrid = addGrid(builder, {
    gridType: Rect(64, 64), cellVisualFactory: factory,
    cellDragEnabled: true, cellDragContainer: dragLayer,
    snapPathName: "snapPath", returnPathName: "returnPath",
    swapEnabled: true, swapPathName: "swapPath",
});
inventoryGrid = addGrid(builder, {
    gridType: Rect(64, 64), cellVisualFactory: factory,
    cellDragEnabled: true, cellDragContainer: dragLayer,
    snapPathName: "snapPath", returnPathName: "returnPath",
    swapEnabled: true, swapPathName: "swapPath",
});

// Link grids bidirectionally — cells can be dragged between them
UIMultiAnimGrid.linkGrids(shipGrid, inventoryGrid);

// Handle events — game state updates
shipGrid.onGridEvent = (event) -> switch event {
    case CellDrop(cell, carrier, sourceGrid, sourceCell, ctx):
        ctx.accept();
        shipGrid.set(cell.col, cell.row, carrier.payload);
        if (sourceGrid != null && sourceCell != null) sourceGrid.clear(sourceCell.col, sourceCell.row);
    case CellSwap(source, target, _, ctx):
        ctx.accept();
    default:
};
```

**Cross-grid drag pattern (manual):**
```haxe
// Both grids accept drops — use payload for typed filtering
storageGrid.acceptDrops(drag, (cell, d) -> {
    if (storageGrid.isOccupied(cell.col, cell.row)) return false;
    return d.payload != null ? d.payload.type == "weapon" : true;
});
loadoutGrid.acceptDrops(drag, (cell, d) -> !loadoutGrid.isOccupied(cell.col, cell.row));

// makeDraggableFromCell auto-sets payload, sourceGrid, sourceCellCoord
var drag = srcGrid.makeDraggableFromCell(col, row);

// In onGridEvent CellDrop: source tracking + animation control
case CellDrop(cell, draggable, sourceGrid, sourceCell, ctx):
    ctx.accept();
    targetGrid.set(cell.col, cell.row, draggable.payload);
    ctx.onComplete(() -> rebuildDraggables());
    // sourceGrid/sourceCell identify where the drag started
```

**Cross-grid swap pattern:**
```haxe
// Enable swap on inventory grid — dropping on occupied cell swaps items
// swapAnimContainer: provide an h2d.Object at a layer above the grid so displaced items render on top
var swapLayer = new h2d.Layers();
addObjectToLayer(swapLayer, NamedLayer("swapAnim")); // register layer if needed
var grid = addGrid(builder, {
    gridType: Rect(64, 64), cellVisualFactory: new DefaultCellVisualFactory(builder, {cellBuildName: "cell"}),
    snapPathName: "snapPath", swapPathName: "swapPath", swapEnabled: true,
    swapAnimContainer: swapLayer,
});
grid.onGridEvent = (event) -> switch event {
    case CellSwap(source, target, draggable, ctx):
        ctx.accept(); // default — both items animate
        ctx.onComplete(() -> trace("swap done"));
    case CellDrop(cell, draggable, _, _, ctx):
        // Only fires for drops on EMPTY cells (swapEnabled redirects occupied)
        grid.set(cell.col, cell.row, draggable.payload);
    default:
};
// Programmatic swap (e.g. sort inventory)
grid.swapCells(0, 0, 1, 0); // animated
grid.swapCells(0, 0, 1, 0, false); // instant
```

**Card targeting wiring pattern:**
```haxe
hexGrid.registerAsCardTarget(cardHand, (cell, cardId) -> !hexGrid.isOccupied(cell.col, cell.row));

// In screen: route mouse events, check card hand first
override public function onMouseMove(pos) {
    if (cardHand.onMouseMove(pos.x, pos.y)) return false; // card hand consumes during drag
    hexGrid.onMouseMove(pos.x, pos.y);
    return super.onMouseMove(pos);
}
override public function onMouseClick(pos, button, release) {
    if (!release) cardHand.onMouseClick(pos.x, pos.y, button); // takes nothing: a drag starts from a card's UIPush (left only)
    if (release && cardHand.onMouseRelease(pos.x, pos.y, button)) return false;
    if (release) hexGrid.onMouseClick(pos.x, pos.y, button);
    return super.onMouseClick(pos, button, release);
}
```

**Dynamic refs** — `dynamicRef(name, params)` embeds with incremental mode for runtime parameter updates:
- Builder: `result.getDynamicRef("name").setParameter("param", value)`
- Existence check: `result.hasDynamicRef("name")` — never throws, returns `false` when unknown. Reports presence only; a subsequent `getDynamicRef` may still throw if multiple unnamed sibling sites collide on the same key (disambiguate with `#name` / `#name[$i]`)
- Batch updates: `beginUpdate()` / `endUpdate()` defers re-evaluation
- Codegen: generates runtime builder call, returns `BuilderResult`. Lookup contract matches the builder: `getDynamicRef` on a collided unnamed key throws at lookup; a duplicate explicit `#name` is a compile-time error unless the two sites are in mutually exclusive arms of one `@()`/`@else`/`@default` chain, or of sibling `@()` testing one parameter for values that cannot both hold (then the shown arm's answers, in both backends)
- **Dynamic programmable references**: `dynamicRef($paramName, params)` where `$paramName` is a string/enum parameter of the enclosing programmable (a parameter of another type is a parse error, and so is a `$name` that is no parameter, loop variable or `@final`: the bare name places that programmable). The parameter value names the target programmable. Template change triggers full rebuild; forwarded params propagate incrementally. `getDynamicRef()` returns the current result. With an explicit `#name`, the name is the stable lookup key across template swaps (builder and codegen); only unnamed sites are looked up by the live template name

**Flow improvements** — new optional params on `flow()`:
- `overflow: expand|limit|scroll|hidden`, `fillWidth: true`, `fillHeight: true`, `reverse: true`
- `horizontalAlign: left|right|middle`, `verticalAlign: top|bottom|middle` — default child alignment
- `spacer(w, h)` element for fixed spacing inside flows
- Per-element flow properties via `@flow.*` prefix on children:
  - `@flow.halign(left|right|middle)`, `@flow.valign(top|bottom|middle)` — per-child alignment override
  - `@flow.offset(x, y)` — pixel offset, `@flow.absolute` — remove from layout (overlays)
  - Parse-time validation: must be inside a flow ancestor (REPEAT/REPEAT2D are transparent)
  - `NodeFlowProperties` typedef on `Node` — single nullable struct, created via `NodeFlowPropertiesTools.create()`
- **A `repeatable` in a flow** (no step offsets, no layout) puts its items straight into the flow in every backend: a conditional or param-dependent one is spliced in (`FlowSpliceMarker` + its `end`, the items between; hidden they are `hold()`-en out of the flow with their props and `release()`-d back; a transition on it is instant), and `@flow.*` on the repeat goes to each item (`FlowItemProps`). Builder: `spliceFlowFor`, the `spliceAnchor` that builds right after the marker; codegen: `processSplicedRepeat`, `flowFieldNames`
