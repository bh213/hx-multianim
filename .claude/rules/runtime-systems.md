# Runtime Systems

## Card Hand Helper

`UICardHandHelper` — Slay the Spire-style card hand with drag-to-play, targeting line, and card-to-card combining. Implements `UIHigherOrderComponent` for screen auto-wiring. Maximum `.manim` integration:

**Files:**
- `src/bh/ui/UICardHandHelper.hx` — main orchestrator (state machine, event routing, animation coordination)
- `src/bh/ui/UICardHandLayout.hx` — pure math for fan arc, linear, and path-based card positioning
- `src/bh/ui/UICardHandTargeting.hx` — targeting line visual + target zone management
- `src/bh/ui/UICardHandTypes.hx` — enums, typedefs, config

**`.manim` integration points:**
- **Card visuals**: programmables with `interactive(w, h, id, bind => "status")` — CardHandHelper's internal `UIRichInteractiveHelper` auto-wires Normal→Hover→Pressed state machine (uses `bind` metadata key, not `autoStatus`)
- **Visual states**: filters in `.manim` conditionals (`@(status=>hover) filter: glow(...)`, `@(status=>disabled) filter: grayscale(...)`) — no manual alpha/scale
- **Animations**: `animatedPath` elements via `createProjectilePath()` with Stretch normalization for draw/discard/rearrange/return
- **Targeting arrow**: chain of `.manim` programmable instances (`arrowSegmentName` + `arrowHeadName`, each receives `valid:bool`) placed evenly along a Stretch-normalized path from origin to cursor. Segments rotated to follow path tangent; head placed at endpoint. `arrowSegmentSpacing` controls density (default 25px, max 30 segments). Arrow endpoint snaps to target interactive center when hovering a valid target (coordinate-transformed via `localToGlobal`/`globalToLocal`); falls back to cursor position when no target hovered. No visual drawn when segment/head names are null (target detection still works)
- **Curves**: easing defined in `.manim` `animatedPath` `easing:` property — no hardcoded `EasingType` enums
- **Path-based layout**: cards distributed along a `.manim` `paths {}` path instead of hardcoded fan/linear

**Game provides a `.manim` file with:**
```manim
paths {
    #cardArc path {
        lineTo(0, -30)
        bezier(100, 0, 50, -60)
    }
    #handShape path {
        bezier(800, 0, 400, -80)
    }
}
#drawPath animatedPath {
    path: cardArc
    type: time
    duration: 0.3
    easing: easeOutBack
}
#discardPath animatedPath {
    path: cardArc
    type: time
    duration: 0.25
    easing: easeInQuad
}
#returnPath animatedPath {
    path: cardArc
    type: time
    duration: 0.2
    easing: easeOutCubic
}
#rearrangePath animatedPath {
    path: cardArc
    type: time
    duration: 0.15
    easing: easeInOutCubic
}

#arrowSegment programmable(valid:bool=false) {
    @(valid=>true) graphics(line(#44FF44, 2.0, 0, 0, 12, 0)): 0, 0
    @else graphics(line(#FF4444, 2.0, 0, 0, 12, 0)): 0, 0
}
#arrowHead programmable(valid:bool=false) {
    @(valid=>true) graphics(line(#44FF44, 2.0, 0, -4, 8, 0); line(#44FF44, 2.0, 0, 4, 8, 0)): 0, 0
    @else graphics(line(#FF4444, 2.0, 0, -4, 8, 0); line(#FF4444, 2.0, 0, 4, 8, 0)): 0, 0
}

#card programmable(status:[normal,hover,pressed,disabled]=normal, name:string="") {
    interactive(80, 110, "card", bind => "status", events: [hover, click, push]): 0, 0
    @(status=>hover) apply { filter: glow(#FFFF00, 0.6, 10) }
    @(status=>disabled) apply { filter: group(brightness(0.5), grayscale(0.8)) }
    ninepatch(cards, cardBg, 80, 110): 0, 0
}
```

`animatedPath {}` takes one property per line (commas are rejected); path commands in `path {}` are one per line or `;`-separated. `ParserErrorTest.testCardHandSetupSnippetParses` holds a copy of this block — keep the two in step.

**Constructor:** `new UICardHandHelper(host:UIComponentHost, builder, ?config)` — takes `UIComponentHost` interface (not `UIScreenBase` directly). `UIScreenBase` implements `UIComponentHost`. Use `addCardHand(builder, config)` on screen for auto-wiring.

**Config:** `CardHandConfig` typedef — layout mode (Fan/Linear/PathLayout), anchor position, card dimensions, fan radius/angle, linear spacing/maxWidth, hover pop/scale/neighborSpread, targeting zones/threshold, card-to-card (allow/highlightScale/hoverPop/hoverScale/spread), pile positions, hand/drag layers, `.manim` element names for paths, segmented arrow chain (segmentName/headName/pathName/segmentSpacing), interactive prefix, `onCardBuilt` callback. See `docs/manim-reference.md` "Card Hand Config" for full field reference.

**Path layout config:** `layoutPathName` (name of path in `paths{}` block) or `layoutPath` (a `Path` made in code, `PathLayout` only: on another mode the constructor throws; `setLayoutPath(path)` on a live hand), `pathSpreadInPixels` (`hoverNeighborSpread` as pixels along the path; default the old 0.0025 of the path a pixel), `pathDistribution` (`EvenArcLength` for uniform visual spacing, `EvenRate` for equal rate increments), `pathOrientation` (`Tangent`, `Straight`, `TangentClamped(maxDeg)`).

**Events:** `CardHandEvent` enum — `CardPlayed(id, TargetZone(targetId)|NoTarget)`, `CardCombined(source, target)`, `CardHoverStart/End`, `CardDragStart/End`, `DrawAnimComplete`, `DiscardAnimComplete`.

**API:** `setHand(descriptors)`, `drawCard(descriptor, ?insertIndex=-1)`, `discardCard(id)`, `updateCardParams(id, params)`, `setCardEnabled(id, bool)`, `getCardResult(id)`, `registerTargetInteractive(wrapper)`, `registerTargetInteractives(wrappers)`, `unregisterTargetInteractive(id)`, `setTargetHighlightCallback(cb)`, `setTargetAcceptsFilter(cb)`, `addTargetingZone(zone)`, `removeTargetingZone(id)`, `clearTargetingZones()`, `setArrowVisible(bool)`, `setArrowSnap(bool)`, `setArrowSnapPointProvider(cb)`, `getTargeting()`, `getTargetingObject()`, `invalidateLayoutCache()` (a code path stays), `setLayoutPath(path)`, live fields `hoverPopDistance`/`hoverScale`/`hoverNeighborSpread`/`pathSpreadInPixels`/`arrowSegmentSpacing` (set: laid out again, a dragged card left where it is, the aimed card raised on its new slot; a hover setting set to the value it has does nothing), `handleScreenEvent(event)`, `onMouseMove(x,y)`, `onMouseRelease(x,y,?button)`, `update(dt)`, `dispose()`.

**Construction validation:** Non-null `drawPathName`, `discardPathName`, `returnPathName`, `rearrangePathName` are validated against `builder.hasNode()` at construction time. Invalid names throw immediately instead of at first animation.

**Arrow control:** `setArrowVisible(visible)` enables/disables the targeting arrow visual (target detection still works when hidden). `setArrowSnap(snap)` enables/disables arrow endpoint snapping to target center. `setArrowSnapPointProvider((wrapper) -> FPoint)` customizes where the arrow endpoint snaps to on a target — returns a point in the target interactive's local space; default (null) snaps to interactive center. `getTargeting()` returns the underlying `UICardHandTargeting` instance for advanced control (e.g. integrating with other targeting systems). `getTargetingObject()` returns the arrow's scene object for reparenting into custom z-order hierarchies (e.g. `grid.addExternalObject(cardHand.getTargetingObject(), 8)`).

**Targeting zones:** `TargetingZone` typedef — `{id, x, y, w, h}` rectangles in handContainer local space. When cursor enters any zone during drag, targeting mode activates (card snaps to hand, arrow draws). Multiple zones supported (e.g., one per game panel). Fallback: if cursor is directly over a registered target interactive, targeting also activates regardless of zones. Legacy: if no explicit zones are set, `targetingThresholdY` creates an implicit full-width zone above `anchorY - threshold` (backward compatible). Config: `targetingZones` array in `CardHandConfig`, or runtime via `addTargetingZone()`/`removeTargetingZone()`/`clearTargetingZones()`.

**Callbacks:** `onCardEvent`, `canPlayCard:(CardId, TargetingResult)->Bool` (veto), `canDragCard:(CardId)->Bool` (veto). `onCardBuilt:(CardId, BuilderResult, h2d.Object)->Void` is set via `CardHandConfig` at construction time (final field, not assignable later) — customize card after build by adding buttons, slots, overlays via `result.getSlot()`, `result.getDynamicRef()`, `result.setParameter()`.

**Custom animation callbacks:** Override default card animations for play and discard:
- `customPlayAnimation:(cardId, container, fromX, fromY, onDone) -> Bool` — overrides the default discard-path animation when a card is played via drag-release. Container is in `dragContainer` at `(fromX, fromY)`. Return `true` to handle (MUST call `onDone()` when done), `false` to fall through to default.
- `customDiscardAnimation:(cardId, container, fromX, fromY, onDone) -> Bool` — overrides the default discard-path animation when `discardCard()` is called via API. Same convention.

**Concurrent animations:** Multiple cards can animate simultaneously (draw, discard, rearrange all run in parallel). Cards in `Animating` state skip layout positioning and reject drag, but do NOT block hover/drag of other `InHand` cards. Only one drag at a time (single mouse pointer). No global `HandState` lock — uses per-card `CardState` + `isDragging`/`isTargeting` flags.

**Tracking draw animation:** `drawCard()` uses a tracking animation that dynamically re-stretches the draw path toward the card's current `layoutPos` each frame. The `AnimatedPath` is created with no normalization (raw path coordinates); the stretch transform (`from` → `layoutPos`) is recomputed per frame in `update(dt)`. This means concurrent draws naturally handle shifting hand positions — no stale endpoints. Rotation also tracks `layoutPos.rotation`. Scale/alpha curves from the `.manim` `animatedPath` are applied normally.

**Drag state machine:**
1. `interactive()` emits `UIPush` → helper starts drag (`UIPush` is the left button's alone, so a right press never drags), reparents card to `dragContainer`
2. Mouse move: card-to-card check first → targeting zone check (bounds + target fallback) → normal drag
3. Release: card-to-card hover → `CardCombined`; targeting mode + target → `CardPlayed(TargetZone)`; in zone no target → `CardPlayed(NoTarget)`; outside zones → return animation. Left-button release only; the drag state is cleared before `CardPlayed`/`CardCombined` fire, so a handler may `discardCard()`/`setHand()`. `setHand()` mid-drag clears the drag's targets too (the card-to-card target, the target id, the forced arrow validity), so no card of the old hand comes back on screen

**Cursor while targeting:** `hideCursorWhileTargeting = true` hides the cursor through `CursorManager.setOverrideCursor(Hide)` while the arrow targets, so hovering a target (an element with a cursor of its own) keeps it hidden; it is cleared, and the hovered element's cursor set again, when targeting ends.

**Hover detection:** Position-based via `getCardAtBasePosition()` in `onMouseMove` — uses base layout (no hover pop) with nearest-center selection among overlapping OBBs. Does NOT rely on Interactive UIEntering/UILeaving events (which would be blocked by z-order changes). Hovered card is brought to top render layer; z-order restored on un-hover. Card-to-card targets also z-reordered during highlight.

**Hit detection:** `UIInteractiveWrapper.containsPoint()` uses `globalToLocal()` for OBB (Oriented Bounding Box) hit testing — correctly handles rotated interactives via Heaps' transform hierarchy. Card-to-card hit test (`getCardAtPosition`) uses inverse-rotation OBB in reverse z-order (front card wins). Target zones use `UIInteractiveWrapper.containsPoint()` for automatic coordinate transforms.

**Target registration:** Targets are `UIInteractiveWrapper` instances registered via `registerTargetInteractive(wrapper)`. `TargetHighlightCallback(targetId, highlight, metadata)` includes interactive metadata. `TargetAcceptsCallback(cardId, targetId, metadata) -> Bool` filters which targets accept which cards.

## Interaction Controllers

Modal interaction controllers for common targeting/selection flows. Extend `UIDefaultController` to inherit all default behavior (hover, cursor, outside-click) while overriding specific interactions.

**Files:**
- `src/bh/ui/controllers/UIInteractionController.hx` — base class with deferred completion, lifecycle hooks, Escape/right-click cancel
- `src/bh/ui/controllers/UISelectFromHandController.hx` — "select N cards from hand"
- `src/bh/ui/controllers/UIPickTargetController.hx` — "pick a target" (interactive, grid cell, or card)
- `src/bh/ui/controllers/UIInteractionTypes.hx` — result types and config typedefs

**Architecture:** Controllers use the existing `pushController()`/`popController()` stack on `UIScreenBase`. When pushed, the interaction controller intercepts events via `onScreenEvent()` override — consuming card clicks for selection or target picks, while delegating everything else to `super` (default controller behavior). Result delivery is deferred to `update()` for safety (never fires mid-event-processing).

**UIInteractionController** (base class):
- `complete(result)` / `cancel()` — deferred to next `update()` frame
- `onActivate()` / `onDeactivate()` — lifecycle hooks for setup/teardown (restore card states, clear highlights)
- Escape key and right-click cancel built-in
- Callback-based result delivery — callback wraps `popController()` automatically via static `start()` methods

**UISelectFromHandController** — click cards to select/deselect:
- Config: `minCount`, `maxCount`, `filter`, `selectedParam`, `selectedValue`/`deselectedValue`, `autoConfirm`
- Suppresses card drag (`canDragCard = (_) -> false`) during selection
- Dims non-selectable cards via `setCardEnabled(false)` when filter provided
- Auto-confirms when `maxCount` reached (configurable)
- Restores all card visual states and drag on deactivation
- `confirm()` for manual confirmation, `getSelectedCards()`, `getRemainingCount()`

**UIPickTargetController** — pick a target from interactives, grid cells, or cards:
- Config: `validTargetIds`/`targetPrefix`/`filter` for interactives, `grid`+`cellFilter` for cells, `cardHand`+`cardFilter` for cards
- Highlights valid grid cells on activation via `setCellParameter()` (`highlightParam`/`highlightValue`/`highlightResetValue`, defaults `highlight`/`accept`/`none`: values the cell contract declares)
- Intercepts `UIInteractiveEvent(UIClick, ...)` for interactive/card targets
- Overrides `handleClick()` with `grid.cellAtPoint()` for grid cell targets
- Routes mouse move to grid for hover feedback
- Returns `PickTargetResult` enum: `TargetInteractive(id)`, `TargetCell(col, row)`, `TargetCard(cardId)`

**Usage (static `start()` methods handle push/pop automatically):**
```haxe
// Select 2 cards to discard
UISelectFromHandController.start(this, cardHand, {maxCount: 2}, (result) -> {
    if (result != null) discardCards(result.cards);
});

// Pick a target hex
UIPickTargetController.start(this, {grid: hexGrid, cellFilter: (c, r) -> hexGrid.isOccupied(c, r)}, (result) -> {
    if (result != null) switch result { case TargetCell(c, r): attack(c, r); default: }
});

// Composable: select card, then pick target
UISelectFromHandController.start(this, cardHand, {maxCount: 1}, (sel) -> {
    if (sel != null) UIPickTargetController.start(this, {grid: hexGrid}, (tgt) -> {
        if (tgt != null) playCard(sel.cards[0], tgt);
    });
});
```

**CardHandHelper additions for controllers:**
- `findCardIdByInteractiveId(id):Null<CardId>` — maps interactive ID back to card ID
- `isCardInHand(cardId):Bool` — checks if card is in `InHand` or `Hovered` state (not animating/disabled/dragging)

## TweenManager

Lightweight tween/animation system for `h2d.Object` properties. Owned by `ScreenManager`, updated in `ScreenManager.update(dt)`.

**Files:** `src/bh/base/TweenManager.hx`

**Properties** (`TweenProperty` enum): `Alpha(to)`, `X(to)`, `Y(to)`, `ScaleX(to)`, `ScaleY(to)`, `Scale(to)` (both X+Y), `Rotation(to)`, `Custom(getter, setter, to)`.

**Core API:**
```haxe
// Single tween (starts immediately)
screenManager.tweens.tween(obj, 0.5, [Alpha(0.0), X(100.0)], EaseOutQuad);

// Create without starting (for sequences)
var t1 = mgr.createTween(obj, 0.3, [X(100.0)]);
var t2 = mgr.createTween(obj, 0.3, [X(200.0)]);

// Sequential (A then B)
mgr.sequence([t1, t2]).setOnComplete(() -> trace("done"));

// Parallel (A and B together)
mgr.group([t1, t2]).setOnComplete(() -> trace("done"));

// Convenience
mgr.fadeIn(obj, 0.5);
mgr.fadeOut(obj, 0.5, null, true); // removeOnComplete
mgr.moveTo(obj, 100, 200, 1.0);
mgr.scaleTo(obj, 2.0, 1.0);

// Cancellation
mgr.cancel(tween);
mgr.cancelAll(target);         // all tweens on target
mgr.cancelAllChildren(root);   // target + descendants
mgr.clear();                   // all tweens globally

// Query
mgr.hasTweens(obj);
```

**Key behaviors:**
- `Tween.init()` captures current property values as "from" (auto-called on first step)
- `skipFirstDt = true` — discard first `step()` dt to prevent jump after scene graph changes
- Sequence overflow: when a tween finishes mid-step, leftover dt passes to the next tween; a zero-duration step takes none of it
- A tween started while the tweens are stepped (from an `onComplete`, a setter) takes its first step in the next `update()`: a callback that starts its own successor runs once a frame
- What a tween does after its `onComplete` (`removeTargetOnComplete`) is done on its own target even when the callback cleared the manager and the pool gave the instance to a new tween
- `finish()` jumps to final state immediately
- Cancelled tweens do not fire `onComplete`
- A `sequence()`/`group()` fires its `onComplete` unless the container itself is cancelled (`cancel(container)`, or `cancelAll`/`cancelAllChildren`/`cancelAll3D` when every tween of it is on the target): its tweens cancelled one by one are passed over and it still completes. One whose every tween ended because its 3D thing left its scene (`Tween.left3D`) ends with them, no `onComplete`. A group takes a 3D thing out at its end too (`removeTargetOnComplete`), and a `createTween3D` that is refused takes nothing from the pool
- `Tween` instances are pooled: a finished or cancelled tween is reused by the next `tween()`. Code that keeps a `Tween` past its end records `tween.generation` when it starts and cancels through `Tween.cancelIfCurrent(tween, generation)` — a plain `cancel()` on a stale reference cancels whatever animation now reuses the instance. A finished `TweenSequence`/`TweenGroup` no longer reaches its tweens
- `clear()` is safe from an `onComplete` callback: `update()` stops after that callback, and tweens started after the clear run from the next `update()`
- Tweens run in the order they were started, every frame: of two tweens driving one property the later one wins, and keeps winning when another tween ends (finished ones leave the list in order, not by swapping in the last). A callback that throws leaves the list whole
- `Tween.completed` — reached its end (a step or `finish()`). A zero-duration tween is snapped to its end by its first step, inside a `group()` too (its `removeTargetOnComplete` honoured)

**`.manim` transition integration:**
- `transition {}` block in programmable body declares animated transitions for parameter changes
- `IncrementalUpdateContext` uses TweenManager to animate visibility changes instead of instant toggling
- TweenManager auto-injected via `ScreenManager.buildFromResource()` (sets `MultiAnimBuilder.tweenManager`)
- Also injectable via `BuilderResult.setTweenManager()` or `IncrementalUpdateContext.setTweenManager()`
- Falls back to instant visibility without TweenManager (backward compatible)
- See `docs/manim-reference.md` "Transition Declarations" for syntax reference

## Screen Transitions

Animated transitions between screens and dialogs via `ScreenTransition` enum.

**File:** `src/bh/ui/screens/ScreenTransition.hx`

**Enum variants:**
```haxe
enum ScreenTransition {
    None;                                  // instant (default)
    Fade(duration:Float, ?easing:EasingType);
    SlideLeft(duration:Float, ?easing:EasingType);
    SlideRight(duration:Float, ?easing:EasingType);
    SlideUp(duration:Float, ?easing:EasingType);
    SlideDown(duration:Float, ?easing:EasingType);
    Custom(fn:(tweens:TweenManager, oldRoot:h2d.Object, newRoot:h2d.Object,
              onComplete:Void -> Void) -> Void);
}
```

**Usage with ScreenManager:**
```haxe
screenManager.switchTo(newScreen, null, Fade(0.3, EaseOutCubic));
screenManager.switchTo(newScreen, myData, Fade(0.3));  // pass data to entering screen
screenManager.switchScreen(MasterAndSingle(master, single), SlideLeft(0.5));
screenManager.modalDialogWithTransition(dialog, caller, "confirm", null, SlideUp(0.3));
screenManager.modalDialogWithTransition(dialog, caller, "confirm", myData, SlideUp(0.3));
screenManager.closeDialogWithTransition(Fade(0.2));
screenManager.finalizeTransition(); // jump to end immediately
```

**Layer ordering defaults** (configurable via `SceneLayerConfig`): `content=2`, `master=4`, `overlay=5`, `dialog=6`. Must satisfy `content < master < overlay < dialog`.

**Transition behavior:**
- Both old and new screen roots are in scene during transition
- Input routed to new screen only (`activeScreenControllers` updated immediately)
- `isTransitioning` flag true while animating
- All transition tweens use `skipFirstDt = true` to prevent stutter
- If a new transition starts while one is in progress, the current one finalizes immediately
- A screen's own enter/exit: `UIScreenBase.onEnterTransition(tweens)`/`onExitTransition(tweens)` return a Tween run in place of a built-in transition's (`Fade`/`Slide*`) for its root — screen switch, dialog open, animated dialog close; `None`/`Custom` never ask. The transition ends with the last of its tweens (`TransitionEnding`); a leaving root's scale and rotation are put back with alpha and position
- `finalizeTransition()` jumps the running transition's tweens (entering and leaving roots) to their end, then runs its cleanup; the `onComplete` of a finalized transition never fires later (it used to run the *next* transition's cleanup). Built-in transitions only: a `Custom` transition's own tweens keep running, though its `onComplete` is ignored once finalized
- Closing a dialog — controller exit (`setExitCode`), `closeDialogWithTransition` instant or animated — finalizes a running transition first, so a dialog closed during its own open transition is not left part-faded and `isTransitioning` clears
- Opening a dialog (`modalDialog`, `modalDialogWithTransition`) finalizes a running transition first too: a close still fading ends at once, its `OnDialogResult` delivered before the new dialog opens, so its cleanup cannot remove the new dialog's root or overlay
- A switch that changes a screen's role (`Single(A)` → `MasterAndSingle(A, B)`, `MasterAndSingle(A, B)` → `Single(A)` or → `MasterAndSingle(B, A)`) throws on the animated path as on the instant path

**What is showing** — `ScreenManagerMode` is private; read the mode through these instead:
```haxe
final s = screenManager.showing();  // ScreensShowing {base, master, dialog, dialogName}, null where absent
screenManager.isShowing(screen);    // true for the base, the master or the open dialog
screenManager.reenter(screen, data); // UILeaving then UIEntering(data) to a showing screen, in place
```
- `base` is the `Single` screen or the single of `MasterAndSingle`, found under any open dialogs; `master` likewise. `dialog`/`dialogName` are the top dialog. A dialog covered by another dialog is not showing (it is out of the scene).
- During an animated switch, `showing()` already reports the mode being switched to.
- `reenter(screen, ?data)` restarts a screen that stays up (a screen resets itself on `UIEntering`, which `updateScreenMode` does not send to a screen already present). Order: controller `LifecycleControllerFinished`, `UILeaving`, `UIOnControllerEvent(Leaving)`, the screen's tweens cancelled, `UIEntering(data)`, `UIOnControllerEvent(Entering)`, `LifecycleControllerStarted`. The root stays in the scene; mode, input routing and a dialog open over the screen are untouched. Finishes a running transition first; throws if the screen is not showing.
- DevBridge `get_screen_state` returns the same view by screen name (`base`, `master`, `dialog`, `dialogName`) beside `mode`.

**Disposing:** `screenManager.dispose()` takes the manager's event target off `hxd.Window` (it hears no more input) and, in a dev build, stops its DevBridge; its stage shader (`setStageShader`) comes off the stage unless the game put another filter there since; screens, sound and tweens are left alone. A manager never disposed hears every key and click for the life of the window, so a game or test that makes another disposes the old one (tests: dispose in `teardown`).

## Modal Dialog Overlay

Configurable darkening/blur background behind modal dialogs. Overlay is an `h2d.Bitmap` at layer 5 (between master and dialog), sized to the scene (`sceneWidth` × `sceneHeight`) and animated via TweenManager. `ScreenManager.update()` refits it whenever the scene size changes (window resize, `scaleMode` change) — polled there rather than from a `hxd.Window` resize listener because that listener list is prepended to, so a late listener would read the scene size before the engine's own `s2d.checkResize()` ran.

**Config typedef** (`UIScreen.hx`):
```haxe
typedef ModalOverlayConfig = {
    var ?color:Int;      // 0xRRGGBB, default 0x000000
    var ?alpha:Float;    // 0.0-1.0, default 0.5
    var ?fadeIn:Float;   // seconds (overrides transition duration)
    var ?fadeOut:Float;  // seconds (overrides transition duration)
    var ?blur:Float;     // blur radius on underlying screens, 0 = none
}
```

**Setting in code:**
```haxe
class MyDialog extends UIScreenBase {
    public function load() {
        // ... build dialog ...
        modalOverlayConfig = { color: 0x000000, alpha: 0.7, fadeIn: 0.3, fadeOut: 0.2 };
    }
}
```

**Setting via `.manim` settings{}:**
```manim
#myDialog programmable(dialogText="Are you sure?",
    overlayColor:color=#000000, overlayAlpha:float=0.5,
    overlayFadeIn:float=0.3, overlayFadeOut:float=0.2) {
    settings {
        overlay.color:color => $overlayColor,
        overlay.alpha:float => $overlayAlpha,
        overlay.fadeIn:float => $overlayFadeIn,
        overlay.fadeOut:float => $overlayFadeOut
    }
    // dialog content...
}
```

**Reading from .manim in screen's load():**
```haxe
final overlayFromManim = parseOverlaySettings(dialog.builderResults.rootSettings);
if (overlayFromManim != null)
    modalOverlayConfig = overlayFromManim;
```

**Priority:** `.manim` settings override code-set config (set `modalOverlayConfig` before `load()`, then `.manim` settings overwrite in `load()`).

**Overlay lifecycle:** ScreenManager reads `modalOverlayConfig` after `dialog.load()` → creates overlay bitmap at the current scene size → tweens alpha in sync with transition → refits to the scene size on every `update()` → tweens alpha out on close → removes overlay in cleanup.

**Event routing while dialog is open** (known asymmetry): when a dialog opens over `MasterAndSingle`, `overrideActiveScreenControllers = [dialog, oldMaster]` — the dialog is first in the controller list but the underlying master still receives controller events. Opening a dialog over `Single` mode blocks instead (`overrideActiveScreenControllers = [dialog]`). There is no per-dialog `blockUnderlying:Bool` flag yet. If you need a fully input-blocking modal over a master/single layout, switch to `Single` before opening the dialog, or have the master screen gate its own input handlers. See the two `case Dialog(...)` branches under `Single(...)` vs `MasterAndSingle(...)` in `ScreenManager.updateScreenMode` for the asymmetry.

**Dialog result delivery:** only the dialog's own controller closes it: another screen still active under it (the master of a `MasterAndSingle`) finishing is an unhandled exit, as with no dialog open, and the dialog stays. `modalDialog`/`modalDialogWithTransition` call the dialog's `clear()` before its `load()`, as a reload does, so a dialog opened again is built once. `OnDialogResult(dialogName, result)` reaches the caller after the dialog has closed — `mode` is back to the dialog's previous mode — on every close path: controller exit (`setExitCode`, delivered on the next `update()`), instant `closeDialogWithTransition()`, and at the end of an animated close. So the handler may open the next dialog with `modalDialog`: it opens over the screen below, and closing it returns there. The exit response is consumed when delivered and cleared when a dialog is opened, so a reused dialog instance never starts with its previous result. A screen switch that closes a dialog: with a transition it closes it through `closeDialogWithTransition(None)` (result delivered); without one it delivers nothing.

**Dialog over dialog (close behavior):** opening a dialog over another dialog (`modalDialog` / `modalDialogWithTransition`) removes the underlying dialog from the scene but captures it as the new dialog's `previousMode`. Closing the top dialog re-attaches and re-activates that underlying dialog — both for instant close (via `updateScreenMode`'s `Dialog -> Dialog` branch) and animated close (`closeDialogWithTransition` with a transition, via the `case Dialog(...)` arm in its controller-restore switch). Note this *revives* a dialog whose `OnDialogResult` already fired when the top dialog opened, re-running its `UIEntering`/`Entering` lifecycle. The app-side close-first convention (close the underlying dialog before opening the next) avoids relying on this revival entirely — opening the next dialog from the `OnDialogResult` handler follows it. The covered dialog's result is consumed when it is delivered at open time, so the revived dialog does not deliver it again. One modal overlay is kept at a time: the top dialog's replaces the covered one's, and closing the top dialog gives the revived dialog its own overlay (and blur) back (`showOverlayOf`), at once on an instant close and when the fade ends on an animated one, where the top overlay fades only down to the revived dialog's alpha so the screen stays dimmed throughout. A screen switch with a transition from stacked dialogs (`switchScreen`, `switchTo`, `modalDialogWithTransition`) closes the top one instantly, which revives the one under it with its overlay; the switch then removes that overlay and blur too, so none is left over the new screen. Going to a screen (not to another dialog), with a transition or without, takes every dialog of the stack away and compares with the screen they lay over (`underDialogs(mode)`): that one is taken off too, or kept, active once, when it is the screen asked for. The dialogs below the top one deliver no further `OnDialogResult`.

## Tooltip/Panel Fade Transitions

Both `UITooltipHelper` and `UIPanelHelper` support optional fade-in/fade-out animations via TweenManager.

**Constructor:** Pass optional `TweenManager` as last parameter:
```haxe
var tooltip = new UITooltipHelper(screen, builder, {fadeIn: 0.15, fadeOut: 0.1}, screenManager.tweens);
var panel = new UIPanelHelper(screen, builder, {fadeIn: 0.2, fadeOut: 0.15}, screenManager.tweens);
```

**Auto-wired PanelHelper** (recommended): `createPanelHelper()` creates a `UIPanelHelper` that is auto-wired for outside-click handling. `handleOutsideClick()` runs in `dispatchScreenEvent()`, `checkPendingClose()` runs in `update()`. No manual boilerplate needed.
```haxe
// In screen's load():
panelHelper = createPanelHelper(builder, {fadeIn: 0.2});

// In onScreenEvent — just handle clicks, no handleOutsideClick() needed:
case UIInteractiveEvent(UIClick, id, _, _): panelHelper.open(id, "panel");

// No checkPendingClose() in update() needed — super.update(dt) handles it.
```
Manual wiring via `new UIPanelHelper(...)` still works. Auto-wiring only activates with `createPanelHelper()` or explicit `registerPanelHelper(helper)` / `unregisterPanelHelper(helper)`.

**TooltipDefaults:** `?fadeIn:Float` (default 0.15), `?fadeOut:Float` (default 0.1). Tooltip fades in on show, fades out on hide.

**PanelDefaults:** `?fadeIn:Float` (default 0), `?fadeOut:Float` (default 0). Panels default to instant (backward compatible).

**Behavior:**
- Interactives are unregistered immediately on close (before fade-out completes) — panel is logically dead during fade
- `EVENT_PANEL_CLOSE` fires immediately on close, not after fade
- If TweenManager is null or fade duration is 0, instant behavior is preserved (backward compatible)
- Edge cases handled: hide during fade-in cancels tween; show during fade-out cancels previous and removes immediately

**Teardown:** both helpers expose `dispose()` that cancels in-flight fade tweens (single-panel and named-panel), removes any fading-out object, detaches active results, and unregisters interactives. `UIScreenBase.clear()` calls `dispose()` on every registered panel AND tooltip helper automatically. Panel helpers register via `createPanelHelper` (auto-wired) or explicit `registerPanelHelper(helper)` / `unregisterPanelHelper(helper)`. Tooltip helpers auto-register from the constructor when their `host` is a `UIScreenBase` (no call-site change required); explicit `registerTooltipHelper(helper)` / `unregisterTooltipHelper(helper)` available for hosts that aren't a `UIScreenBase`. Call `dispose()` directly only if you build one of these helpers outside a screen.

## Scrollable Screen

`UIScrollableScreen` — abstract screen base class with whole-screen mousewheel scrolling. Extends `UIScreenBase`.

**File:** `src/bh/ui/screens/UIScrollableScreen.hx`

**Architecture:** Uses `scrollContent:h2d.Layers` as a child of `root`. All content is added to `scrollContent` (via `addObjectToLayer` override). Scroll adjusts `scrollContent.y` while `root.y` stays at 0, preventing conflicts with transition animations that tween `root`.

**Usage:**
```haxe
class MyScreen extends UIScrollableScreen {
    public function new(sm:ScreenManager) {
        super(sm, {scrollSpeed: 30, smoothing: 12});
    }
}
```

**Config:** `ScrollConfig` typedef — `?scrollSpeed:Float` (default 30), `?smoothing:Float` (default 12, 0 = instant).

**Auto-measure:** Content height auto-measured via `getBounds` each frame. Scroll disabled when content fits viewport. `setContentHeight(h)` for manual override (disables auto-measure).

**Key implementation detail:** `UIScreenBase.clear()` calls `root.removeChildren()` which detaches `scrollContent`. The `onClear()` override re-attaches it and resets scroll state. Subclasses MUST call `super.onClear()`.

**ScreenManager.sceneWidth/sceneHeight:** Getters returning actual visible scene dimensions (`s2d.width`/`s2d.height`). With AutoZoom integer scaling, these differ from configured dimensions (e.g., configured 1280×720 but actual 2310×1260 on hi-DPI).

**Standalone helper:** `UIScrollHelper` (`src/bh/ui/UIScrollHelper.hx`) — mask-based scroll for use outside the screen system. Shares `ScrollConfig` typedef.

## FloatingTextHelper

AnimatedPath-driven floating text manager for damage numbers, heal text, status effects, etc.

**File:** `src/bh/ui/FloatingTextHelper.hx`

**API:**
```haxe
var helper = new FloatingTextHelper(?parent);

// Spawn text driven by AnimatedPath
helper.spawn(text, font, x, y, animPath, ?color, absolutePosition);

// Spawn arbitrary h2d.Object
helper.spawnObject(obj, x, y, animPath, absolutePosition);

// Update all instances (call from game loop)
helper.update(dt);

// Remove all immediately
helper.clear();

// Instance count
helper.count;
```

**Position modes:**
- `absolutePosition = false` (default): path position is offset from spawn (x, y). Use with `Anchor` normalization.
- `absolutePosition = true`: path position IS world coordinates. Use with `Stretch(startPoint, endPoint)` normalization.

**AnimatedPath state applied:** position, alpha, scale, rotation. Color (RGB of the `0xAARRGGBB` state color) applied to `h2d.Text.textColor` whenever the path has a color curve (`hasColorCurve()`), white included; the object's alpha comes from the alpha curve.

**Usage pattern:**
```haxe
// In .manim:
paths { #dmgPath path { bezier(60, -25, 30, -50) } }
curves { #dmgAlpha curve { points: [(0, 1.0), (0.6, 0.8), (1.0, 0.0)] } }
#dmgAnim animatedPath {
    path: dmgPath
    duration: 1.0
    0.0: alphaCurve: dmgAlpha
}

// In game code:
var floatingText = new FloatingTextHelper(overlayRoot);
var ap = builder.createAnimatedPath("dmgAnim", Stretch(startPos, endPos));
floatingText.spawn("-42", font, startPos.x, startPos.y, ap, 0xFF0000, true);
```

**Instance lifecycle:** `onComplete` callback fires when AnimatedPath is done. Completed instances auto-removed from manager and object removed from scene.

## ScreenShakeHelper

Lightweight additive screen shake for impact feedback. Multiple concurrent shakes stack naturally.

**File:** `src/bh/ui/ScreenShakeHelper.hx`

**API:**
```haxe
var shake = new ScreenShakeHelper(target);

// Basic shake with linear decay
shake.shake(intensity, duration);

// Directional (e.g. horizontal recoil, vertical landing)
shake.shakeDirectional(intensity, duration, dirX, dirY);

// Custom decay curve (receives 0..1 remaining ratio, returns factor)
shake.shakeWithCurve(intensity, duration, (remaining) -> remaining * remaining);

// Call from game loop
shake.update(dt);

// Immediate stop (removes residual offset)
shake.stop();

// Query
shake.isShaking;
```

**Usage in screen:**
```haxe
var shake:ScreenShakeHelper;

override public function load() {
    shake = new ScreenShakeHelper(root);
}

override public function update(dt:Float) {
    super.update(dt);
    shake.update(dt);
}

// On damage:
shake.shake(8.0, 0.4);

// Horizontal recoil:
shake.shakeDirectional(6.0, 0.2, 1.0, 0.0);

// With .manim curve (an ICurve; pass its getValue):
var curve = builder.getCurve("heavyImpact");
shake.shakeWithCurve(10.0, 0.5, curve.getValue);
```

**Key behaviors:**
- **Additive** — concurrent shakes stack (explosion + hit at same time)
- **Decay** — linear by default, pluggable curve for custom feel
- **Directional** — `dirX`/`dirY` mask axes (1.0 = full, 0.0 = none)
- **Non-destructive** — applies per-frame offsets as *deltas* relative to the previous frame, so gameplay can freely move the target (camera scroll, layout changes, animation) without the shake fighting it back to a captured baseline. `stop()` removes the residual offset
- **Uniform jitter** — `hxd.Rand` (seeded from startup time) produces proper uniform angles
- **No allocations per frame** — reuses array, swap-removes on completion

## HeapsUtils

Small Haxe helpers on top of Heaps.

**File:** `src/bh/base/HeapsUtils.hx`

- `solidTile(color:Int, w:Int, h:Int):h2d.Tile` — pixel-perfect solid-color tile, strict-D semantics (top byte of `color` = alpha). Top-byte=0 is treated as opaque to keep bare `0xRRGGBB` callers (e.g. `TileHelper.generatedRectColor(16, 16, 0x00FFFF)`) rendering as before. For fully transparent, use `h2d.Tile.fromColor` directly. Backed by a shared 1×1 GPU texture stretched to `(w, h)`.
- `colorTile(color, w, h)` — the strict tile: a zero top byte is transparent. What `.manim`'s `generated(color(…))` draws in both backends. `alphaOf(color)` — the top byte as 0..1 (what `graphics()` passes to `beginFill`/`lineStyle`). `setTextColor(text, color)` — `textColor` plus the top byte into `color.w` (Heaps keeps the old alpha on `h2d.Text` and reads RGB only on `HtmlText`).
- `solidBitmap(color:Int, w:Int, h:Int, ?parent:h2d.Object):h2d.Bitmap` — thin `h2d.Bitmap` wrapper around `solidTile`. Same alpha handling.
- `strokeRoundedRect(g, x, y, w, h, radius)` — a rounded rectangle's outline in `g`'s line style, from `roundedRectOutline` (Heaps' corners, no point twice in a row). Heaps' `drawRoundedRect` repeats each side's end point, and WebGL then draws only the corners of an outline; `graphics(roundrect(…))` outlines use this in the builder and codegen.
- `safeDetach(obj)` — detach from parent without triggering Heaps' `onRemove()` cascade (which destroys `h2d.Graphics` content). Use when reparenting live scene objects.
- `traceH2dObjectTreeString(obj)` / `getH2dObjectTreeString(obj)` — debug dump of an h2d subtree.

Both `solidTile` and `solidBitmap` are the same primitive the builder (`generatePlaceholderBitmap`) and codegen (`SolidColor` / `Cross`) use for `generated(color(...))` — use them in game code when you need a tinted rect and want strict-D alpha to Just Work.
