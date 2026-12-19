# Hot Reload — Live `.manim` File Updates

Enable with compile flag: `-D MULTIANIM_DEV`

A save is noticed by Heaps' file watch, which is on only where `hxd.res.Resource.LIVE_UPDATE` is true: by itself that is a `-debug` build. A build without `-debug` sets `hxd.res.Resource.LIVE_UPDATE = true` before it loads its first file, or asks for each reload (`screenManager.hotReload()`, the DevBridge's `reload`).

Hot reload updates live visuals in-place when a `.manim` file changes on disk — move an HP bar, tweak colors, adjust a layout — and see the result instantly without restarting. Parameter values, slot contents, and dynamic ref state are preserved across reloads.

## Strategy Summary

| Strategy | When Used | State | Scene | Performance |
|----------|-----------|-------|-------|-------------|
| **A: Nuclear** | File was loaded by a screen (`screen.load()`) | Lost — screen rebuilt from scratch | Cleared + reloaded | Slow (full screen rebuild) |
| **B: In-Place** | Non-screen registered handles (auto-registered `BuilderResult`, incremental or not) | Preserved — params, slots, dynamicRefs snapshotted + restored | Children swapped, stable root stays in scene | Fast (per-handle rebuild) |
| **C: Transient** | Builder-only usage — no screens, no registered handles | N/A — no live objects to update | N/A | Instant (just cache replacement) |

**Key invariant**: Game-held `BuilderResult` references stay valid across ALL three strategies. Strategy B achieves this via `adoptFrom()` + stable object; Strategy A rebuilds screens fresh; Strategy C has no live references.

## How Strategy Selection Works

```
File changed → hotReload() called
  │
  ├─ screenSourceMap has screens for this file?
  │   YES → Strategy A (Nuclear)
  │   NO  ↓
  ├─ hotReloadRegistry has handles for this file?
  │   YES → Strategy B (In-Place)
  │   NO  → Strategy C (Transient)
```

**What controls the mapping:**
- **Screen mapping** happens during `screen.load()` — any `buildFromResource()` call while `currentlyLoadingScreen` is set records the screen in `screenSourceMap[path]`
- **Handle registration** happens automatically for every `buildWithParameters(...)` result with `reloadable == true` (default), incremental or not, when the builder's loader is a `CachingResourceLoader` with a hot-reload registry (as `ScreenManager`'s is in a dev build)
- **Avoiding screen mapping**: Call `buildFromResourceName()` BEFORE `addScreen()` — since `currentlyLoadingScreen` is null, no screen mapping occurs, and the result uses Strategy B instead of A

## Strategy A: Nuclear Screen Reload

**When**: A `.manim` file that was loaded during `screen.load()` changes.

**What happens**: All screens that loaded this file are cleared and reloaded from scratch. This is the simplest strategy but loses all runtime state.

```
hotReload("ui.manim")
  │
  ├─ screenSourceMap["ui.manim"] → [MyScreen]
  │
  ├─ Unregister all handles for "ui.manim"
  │   (prevents stale ReloadSentinel firing during clear)
  │
  ├─ loader.clearCache()
  │
  ├─ For each affected screen:
  │   │
  │   ├─ screen.clear()
  │   │   ├─ removeElement() for all UI elements
  │   │   ├─ controller.clearState() — resets hover/capture
  │   │   └─ getSceneRoot().removeChildren()
  │   │
  │   ├─ clearScreenFromSourceMap(screen)
  │   │
  │   ├─ currentlyLoadingScreen = screen
  │   │
  │   ├─ screen.load()
  │   │   ├─ buildFromResource() calls → re-recorded in screenSourceMap
  │   │   └─ Auto-registers the new results
  │   │
  │   ├─ currentlyLoadingScreen = null
  │   │
  │   └─ On error: record in failedScreens, continue
  │
  ├─ updateScreenMode(this.mode) — refresh scene
  │
  └─ Notify listeners: ReloadSucceeded or ReloadFailed
```

**What is lost:**
- All parameter values (reset to defaults)
- All slot contents (drag-and-drop state, user-placed items)
- UI element state (scroll positions, selected items, toggles)
- In combat: triggers full combat restart (unit positions, HP, XP — gone)
- Animations restart from frame 0

**When to use**: Best for screens where state loss is acceptable (main menu, settings). Unavoidable when the file was loaded inside `screen.load()`.

## Strategy B: In-Place Incremental Reload

**When**: A `.manim` file has registered handles (incremental or not) but no screen mapping.

**What happens**: Each live `BuilderResult` is snapshotted and rebuilt with the new definition, and its state is restored into the rebuild — all before the live result is touched. Only when that succeeded is the rebuilt root shown inside the stable scene node the game holds. A failure leaves the live result exactly as it was. Game references remain valid.

```
hotReload("sidebar.manim")
  │
  ├─ screenSourceMap["sidebar.manim"] → null (no screens)
  ├─ hotReloadRegistry["sidebar.manim"] → [handle1, handle2, ...]
  │
  ├─ For each handle:
  │   │
  │   ├─ 1. SNAPSHOT current state
  │   │   ├─ params: incrementalContext.snapshotInputParams() — only the values given at
  │   │   │       build or set through setParameter; defaults are left to the new file.
  │   │   │       A dynamicRef child rebuilt on its own (its file is imported by a host
  │   │   │       in another file, which is not reloaded) keeps its site's arguments too
  │   │   ├─ slots: each slot's content object + data
  │   │   ├─ dynamicRefs: recursively capture each child's set params, its slots and
  │   │   │       its own dynamicRefs (not its site's arguments: the new file's apply);
  │   │   │       one state per child under its key (the unnamed sites of a repeat share
  │   │   │       one, and so do the sites of one #name in exclusive arms), given back to
  │   │   │       the child of the same site (BuilderResult.pairSites; by position when the
  │   │   │       key has one site)
  │   │   └─ placeholders: devCapturedPlaceholders (+ where each one sits now)
  │   │
  │   ├─ 2. BUILD + RESTORE (fallible; the live result is untouched)
  │   │   ├─ newBuilder.buildWithParameters(name, snapshotToInputMap(params),
  │   │   │       PlaceholderReuser.wrapBuilderParams(...), null, incremental: true)
  │   │   └─ StateRestorer.restoreState(): params that differ from the rebuild's
  │   │       (none for the top level — it was built from them; a setParameter on a
  │   │       param used in an interactive id would throw untracked_param) and
  │   │       dynamicRef children's params
  │   │   ON FAILURE: borrowed placeholders are put back (PlaceholderReuser.putBack),
  │   │       the rebuild's auto-registration is dropped, the error is reported, and the
  │   │       live result keeps its tree, slot contents and registration
  │   │
  │   ├─ 3. COMMIT
  │   │   ├─ drop the rebuild's own registration and both sentinels
  │   │   ├─ safeDetach slot contents out of the old tree
  │   │   ├─ SceneSwapper.nest(oldResult.object, newResult.object, devBuilderRootProps)
  │   │   │     old children removed; the rebuilt root becomes the stable object's child.
  │   │   │     On the first reload the root properties the original build set on the
  │   │   │     stable object (devBuilderRootProps) are reset there — the rebuilt root
  │   │   │     carries them now; game-set x, y, visible and other transforms stay
  │   │   ├─ StateRestorer.moveSlotContents(): contents into the new, now-live slots
  │   │   ├─ oldResult.adoptFrom(newResult) — internals, incrementalContext; the rebuild
  │   │   │     listeners move to the adopted context; oldResult.object stays the stable node;
  │   │   │     kept SlotHandles and dynamicRef results adopt their rebuilt counterparts
  │   │   ├─ re-register oldResult (new sentinel on oldResult.object)
  │   │   └─ oldResult.fireRebuildListeners() — screen interactive sync, card-hand resync;
  │   │         a listener that throws fails the report, the reload goes on
  │   │
  │   └─ 4. DEFER onReload callback
  │
  ├─ Fire deferred onReload callbacks with final report
  ├─ Any failure: FileChangeDetector.invalidate(path) — reloading the same text retries
  │
  └─ Notify listeners: ReloadSucceeded or ReloadFailed
```

Nesting (instead of moving the rebuilt children into the old root) keeps the rebuilt tree whole: its incremental context, conditional parents, root-level `$param` tracking and `@layer` order all point at the rebuilt root, which is live. Hiding and re-showing an element, a root `alpha: $a`, and edits to the root's own `alpha:`/`scale:`/`filter:` therefore reach the screen after a reload. `result.object` is a plain container of the rebuilt root from the first reload on.

**What is preserved:**
- Parameter values given at build or set through `setParameter` (uint, int, float, bool, string, enum, flags). A parameter left at its default takes the reloaded file's default, so an edited default shows
- Slot contents (h2d.Objects reparented to new slots), inside `dynamicRef` children too
- Slot data (arbitrary payload)
- Placeholder objects (grids, card hands, etc. — reused via PlaceholderReuser)
- Values set on `dynamicRef` children through `setParameter`, at any depth. A child's other params take the reloaded file's site arguments, so an edited `dynamicRef` argument shows
- Scene graph position (stable root stays in parent's child list)
- Game-applied transforms (x, y, visible, and scale/alpha/rotation the `.manim` root does not declare)
- Game-held `BuilderResult` reference (same object, updated internals)
- Game-held `SlotHandle`s and `dynamicRef` results (the same objects, taking the rebuilt ones' internals, so `setContent`/`setParameter` on them reach the live tree)
- Rebuild listeners registered on the result (fired once after the swap)

A handle under another handle's result is skipped when it is that result's `dynamicRef` child (at any depth): the host's rebuild rebuilds it, and the kept child adopts the rebuilt one. A result the game put in another's slot is rebuilt by its own handle, and moved with the slot's content.

A `tilemap(fill(…))` the reload made again (`refreshTilemap`, every fill in a scene from the file) keeps the builder that made it: a later change of its terrain or size, by the result's tracked expression or a codegen factory's `refillTilemap`, both holding the builder from before, is made from the reloaded tileset.

What is built of a 3D block is read again in place too (`bh.multianim.Live3D`, called beside the tile maps' refresh): a `programmable3d` and a `particles3d` under a Heaps scene that is drawn, a `scene` whose root is, a `look` that lights a scene, a `camera` that is updated. Each stays the same object with the parameters it was given (one the block no longer has is left out); a thing's model is made again, a scene makes its things again, particles begin again, and what goes `along:` an `animatedPath` (a scene's things, a camera) goes along the path as the file has it now, from its start. A `Ride3D` made in code is the game's to make again; a `Many3D` of a thing of the file is drawn again whenever its thing is read again. One that cannot be read stays as it was and is a failure in the reload's report. A thing in no drawn scene is not reached, as a 2D result in no screen is not. Of the 2D programmables a thing builds, a pin is a reload's to build again while the thing has it (not once its line holds no more, the thing is read again or `dispose()`d); one drawn into a texture (`texture: drawn(…)`) is done with once drawn, and the thing draws it again when it is read again.

A file read again is also the one every loaded file that imports it builds from, from then on (`MultiAnimBuilder.importReplaced`, called for the screen manager's builders, for all they import and for the loader's): a scene's line or an `attach` line that names a block of the import and starts to hold after the reload builds the block as it is now. A file the game never loads itself, only an `import` of one it does (or an import of that), is read again like any other: `hotReload()` reads it when its text changed, `hotReloadContent(path, text)` and the DevBridge's `reload` know it by its path as the import writes it, and `loadedManimPaths()` lists it after the game's own files. What an importing file built before the reload is not built again for it (the item "Nested import tracking" below); the 3D things of the import that stand in a scene follow their own file as above.

**What is NOT preserved:**
- `ExpressionAlias` parameters (unsnappable — returns null)
- `TileSourceValue` parameters (unsnappable — returns null)
- Active animations (restart from current state)
- Particle system state (particles restart)
- Scroll positions, focus state (UI element state)

## Strategy C: Transient Builder Replacement

**When**: A `.manim` file has no screens and no registered handles.

**What happens**: The cached builder is replaced. Nothing else. The next `buildWithParameters()` call on this builder uses the new definition automatically.

```
hotReload("unitbodies.manim")
  │
  ├─ screenSourceMap → null
  ├─ hotReloadRegistry → [] (no handles)
  │
  ├─ Builder already replaced in step 6 of main flow
  ├─ IBuilderConsumer.onBuilderReplaced() already notified
  │
  └─ Notify listeners: ReloadSucceeded
```

**Use case**: Unit bodies, temporary effects, anything built fresh each frame. Game code (e.g., `DrawingResources`) implements `IBuilderConsumer` to invalidate caches when the builder changes, causing natural rebuilds on the next frame.

## Main Flow — All Strategies

```
hotReload(?resource) called
  │
  ├─ 1. FILE SELECTION
  │   ├─ If resource given: process only that file
  │   └─ Otherwise: iterate all cached builders
  │
  ├─ 2. CONTENT HASH CHECK
  │   ├─ Read file bytes via resource.entry.getBytes()  (HL only)
  │   ├─ fileChangeDetector.hasChanged(path, content)
  │   └─ Skip if unchanged (FNV-1a hash comparison)
  │
  ├─ 3. NOTIFY ReloadStarted(path, Manim)
  │
  ├─ 4. PARSE
  │   ├─ MultiAnimBuilder.load(content, loader, path)
  │   └─ On error → ReloadFailed, keep old builder, continue
  │
  ├─ 5. SIGNATURE CHECK
  │   ├─ For each live handle:
  │   │   ├─ Compare old vs new parameter definitions
  │   │   ├─ Removed param? → NeedsFullRestart
  │   │   ├─ Type changed? → NeedsFullRestart
  │   │   └─ Added param? → OK (recorded in report.paramsAdded)
  │   └─ Enum value changes within same type → OK
  │
  ├─ 6. TAKE ITS BLOCKS, THEN REPLACE CACHED BUILDER
  │   ├─ names checked, nothing changed yet     (a sounds, music or cursor name another file has:
  │   │                                           audio.clashOf, newBuilder.checkCursorNames)
  │   ├─ newBuilder.registerCursors()            (the file's cursor blocks, again; a cursor it
  │   │                                           dropped is unregistered, an OS name the OS cursor)
  │   ├─ audio.addBanks(newBuilder)             (its sounds, mix and music blocks, again; a bank
  │   │                                           of the same name replaced, a sounds or music
  │   │                                           block it dropped removed, its name free; the
  │   │                                           mix keeps its VCA levels and snapshots on)
  │   ├─ On error → ReloadFailed, keep old builder (what was begun is put back: the old builder's
  │   │                                           blocks again, an import only this read brought
  │   │                                           dropped; the hash stays the last good text's)
  │   ├─ builders.set(resource, newBuilder)
  │   ├─ loader.replaceMultiAnim(path, newBuilder)
  │   └─ applyScreenAudio(mode)                 (when the file had any: the dialog snapshot and
  │                                               the screens' music, as a mode change applies them)
  │
  ├─ 7. UPDATE CONTENT HASH
  │
  ├─ 8. NOTIFY TRANSIENT CONSUMERS
  │   └─ IBuilderConsumer.onBuilderReplaced(path, newBuilder)
  │
  └─ 9. SELECT STRATEGY (A, B, or C as described above)
```

## Enabling Hot Reload

### Build Configuration

Add to your HXML:
```hxml
-D MULTIANIM_DEV
```

All hot-reload infrastructure is wrapped in `#if MULTIANIM_DEV`. In release builds: no registry, no file watching, no hashing — zero runtime overhead.

### ScreenManager Setup

`ScreenManager` handles everything automatically:
- Registers file watchers via `resource.watch()`
- Creates `ReloadableRegistry` and `FileChangeDetector`
- Passes registry to `CachingResourceLoader` for auto-registration
- Wires `onReload` callback to `hotReload()`

```haxe
// No special setup needed — just use -D MULTIANIM_DEV
final screenManager = new ScreenManager(app);
```

### Listening to Reload Events

```haxe
#if MULTIANIM_DEV
screenManager.addReloadListener((event) -> {
    switch (event) {
        case ReloadStarted(file, _):
            trace('Reloading: $file');
        case ReloadSucceeded(report):
            trace('Reload OK: ${report.file} (${report.elapsedMs}ms, ${report.rebuiltCount} rebuilt)');
        case ReloadFailed(report):
            for (err in report.errors)
                trace('ERROR ${err.file}:${err.line}:${err.col} ${err.message}');
        case ReloadNeedsRestart(report):
            trace('RESTART NEEDED: ${report.needsFullRestart}');
    }
});
#end
```

### Controlling Reloadability

```haxe
// Opt out of hot-reload for a specific result
result.reloadable = false;

// Custom callback after reload (for rewiring event handlers, etc.)
result.onReload = (result, report) -> {
    wireEvents(result);
};
```

`reloadable = false` is consulted per reload by the in-place rebuild loop (Strategy B): the
result is skipped — no snapshot, no rebuild — but its handle stays registered, so setting the
flag back to `true` re-enables reload on the next file change. An opted-out handle is also
excluded from the signature-compatibility check, so an incompatible signature change to a
programmable that only opted-out results use won't block the file's reload with
`ReloadNeedsRestart`. The flag has no effect on Strategy A (nuclear screen reload) — screens
rebuild wholesale via `screen.load()`.

### Transient Build Consumers

For game code that creates non-incremental builds (unit bodies, etc.):

```haxe
#if MULTIANIM_DEV
class DrawingResources implements IBuilderConsumer {
    public function onBuilderReplaced(sourcePath:String, newBuilder:MultiAnimBuilder):Void {
        if (sourcePath == "manim/unitbodies.manim") {
            unitBodiesBuilder = newBuilder;
            invalidateAllBodyHashes(); // force rebuild on next draw
        }
    }
}
// Register:
screenManager.addBuilderConsumer(drawingResources);
#end
```

### Forcing Strategy B (In-Place) for Screen Content

By default, files loaded during `screen.load()` use Strategy A (nuclear). To use Strategy B instead, load the builder BEFORE adding the screen:

```haxe
// Load builder first — currentlyLoadingScreen is null, so no screen mapping
final builder = screenManager.buildFromResourceName("ui/sidebar.manim", true);

// Then add screen — screen.load() won't call buildFromResource for this file
// (it's already cached)
screenManager.addScreen("combat", combatScreen);
```

## Key Components

### FileChangeDetector
FNV-1a hash-based content comparison. Prevents unnecessary reloads when file timestamp changes but content doesn't (e.g., editor auto-save).

### ReloadableRegistry
Tracks live `BuilderResult` instances (every reloadable one, incremental or not) by source file path. `unregister(handle)` drops a handle for good (a discarded or replaced result); `detach`/`attach` take a handle off the list and back while its root is out of the scene. `ScreenManager.builders` holds one entry per file path (`hxd.Res.load` returns a new resource object per call, so entries are matched by path) — `buildFromResourceName` of an already loaded file returns the cached builder, and every screen that loads the file while loading is recorded in `screenSourceMap`, so a reload reloads each of them once.

### ReloadSentinel
An invisible `h2d.Object` child planted on each registered `BuilderResult.object`. `onRemove()` detaches the handle (the result is not a reload target and not listed by DevBridge while it is off screen); `onAdd()` attaches it again, so a screen switched away and back — or a revived dialog — keeps its programmables reloadable. A handle that was unregistered stays gone. Heaps fires these only under an allocated scene. During hot-reload, sentinels are removed before the swap and a new one is planted on re-registration.

### SignatureChecker
Validates parameter compatibility between old and new definitions:

| Change | Result |
|--------|--------|
| Add new param with default | Compatible |
| Change default value | Compatible |
| Add enum values to existing param | Compatible |
| Remove a param | **NeedsFullRestart** |
| Rename a param | **NeedsFullRestart** (= remove + add) |
| Change param type | **NeedsFullRestart** |

### StateSnapshotter / StateRestorer
Captures and restores `BuilderResult` state across rebuilds:

| Captured | Restored Via | Notes |
|----------|-------------|-------|
| Parameter values | `beginUpdate()` + `setParameter()` + `endUpdate()` | Only the values given at build or set through `setParameter` (`snapshotSetParams`, `-D MULTIANIM_DEV`); batch mode; only values that differ from the rebuild's (so `untracked_param` params are never set) |
| Slot contents | `reparent to matching new slot` | Matched by `SlotKey`; moved last (`moveSlotContents`), after everything that can fail |
| Slot data | `newHandle.data = saved.data` | Arbitrary payload |
| DynamicRef state | Recursive restore of each child's set params, slots and own dynamicRefs | Matched by name, then by site (one `#name` in exclusive arms: the shown arm's child gets its own state and the game's handle) and by position among a site's children (the unnamed sites of a repeat share a name, each child gets its own state back); a child's site arguments are not captured, so the reloaded file's apply. A child reloaded on its own (its imported file changed, its host's not) keeps them, and its host's forwarding and rebuild listeners reach the rebuilt child |
| Kept handles | `SlotHandle.adoptFrom`, `BuilderResult.adoptFrom` | A handle or child result the game holds takes the rebuilt one's internals under the same key; the discarded child's reload handle is unregistered |
| Placeholder objects | `PlaceholderReuser.wrapBuilderParams()` | Reused via wrapped BuilderParameters |

**Unsnappable types** (return null, skipped during restore):
- `ExpressionAlias` — expressions not pre-evaluated
- `TileSourceValue` — tile sources are references, not values

### PlaceholderReuser
Wraps `BuilderParameters` to reuse previously-captured placeholder objects during reload:

| Step | What it does |
|------|-------------|
| Build lookup maps | `byName` and `byNameIndex` maps from captured placeholders |
| Wrap `placeholderObjects` | PVFactory/PVComponent entries with cached objects become PVObject |
| Wrap callback | Placeholder/PlaceholderWithIndex requests return cached objects |
| `safeDetach()` | Sets `allocated=false` then `removeChild` — bypasses `onRemove()` cascade |
| Position reset | `x=0, y=0` to prevent accumulation from builder's `addPosition` (+=) |
| Fall through | Unmatched names (new placeholders) use original callback/factory |

**Why `safeDetach()`**: Heaps' `onRemove()` cascades to all descendants, destroying `h2d.Graphics` content and invalidating GPU resources. During hot-reload, we're reparenting live objects — not actually removing them — so `onRemove()` must be bypassed. The `allocated` flag is restored to `true` when `SceneSwapper` moves children into the allocated `oldRoot` via `addChild`.

### SceneSwapper
`nest(stable, newRoot, builderRootProps)` — what in-place reload uses:
1. Remove all old children from `stable`
2. Reset on `stable` the root properties the original build set there (`BuilderResult.devBuilderRootProps`: the root node's and root-level `apply {}` children's `scale`/`rotation`/`alpha`/`blendMode`/`filter`; empty after the first reload and when the build used an offset holder)
3. Add `newRoot` as `stable`'s child — the rebuilt tree stays whole and live
4. Does NOT touch x, y, visible or undeclared transforms (game-owned)

`replaceChildren(oldRoot, newRoot)` (move the new children into the old root, copy a root filter) is the older swap, kept for tests; it loses `@layer` order and leaves the adopted context pointing at the discarded root.

### BuilderResult.adoptFrom()
Transfers all internal state from one result to another:
- `object`, `name`, `names`, `interactives`, `layouts`, `palettes`
- `rootSettings`, `gridCoordinateSystem`, `hexCoordinateSystem`, `siteNode`, `exclusiveSite`
- `slots`, `dynamicRefs`, `incrementalContext` (rebuild listeners move to it; `fireRebuildListeners()` runs them)
- `htmlTextsWithLinks`, `devBuilderParams`, `devCapturedPlaceholders`
- the previous context's `TweenManager` is given to the new context, its dynamicRef children and its parameterized slots; and the new context takes the previous one's place as a child context of its host (`replaceChildContext`), so a dynamicRef child rebuilt on its own is still forwarded to
- the previous `SlotHandle`s and `dynamicRef` child results stay in the maps: each adopts its rebuilt counterpart under the same key (`SlotHandle.adoptFrom`, recursively `BuilderResult.adoptFrom`), so a handle the game kept is live after the reload

The `object` field is deliberately overwritten back to the stable reference by the caller.

## Parameter Snapshot Conversion

`resolvedToDynamic()` converts internal parameter representations to values suitable for `buildWithParameters()` input:

| ResolvedIndexParameters | Output | Notes |
|------------------------|--------|-------|
| `Value(42)` | `42` | int |
| `ValueF(3.14)` | `3.14` | float |
| `StringValue("hello")` | `"hello"` | string |
| `Flag(1)` | `1` | bool (1=true, 0=false) |
| `Index(2, "active")` | `"active"` | Enum: returns **name string**, not index |
| `ArrayString([...])` | `[...]` | string array |
| `ExpressionAlias(_)` | `null` | Skipped |
| `TileSourceValue(_)` | `null` | Skipped |

## Error Handling

**Rule: On any error, keep everything as-is and report the error. Never tear down live objects on a failed reload.**

| Stage | Error | Behavior |
|-------|-------|----------|
| File read | IO error | Skip file, continue |
| Parse | Syntax error | Keep old builder, `ReloadFailed` event, retry on next save |
| Signature | Incompatible change | Keep old state, `ReloadNeedsRestart` event |
| Blocks | A `sounds`, `music` or cursor name another file has; a block that does not build; a cursor's tile | Keep old builder and its blocks, `ReloadFailed` event (error context `blocks`), retry on next save; the old text saved back is unchanged |
| Build | Missing sheet, bad reference | Keep old objects for this handle, log error, continue to next |
| Screen reload | Exception in `screen.load()` | Record in `failedScreens`, continue |
| onReload callback | Exception | Caught and logged, doesn't break reload |

The file watcher stays active through errors. Every save triggers a new parse attempt.

## Current Implementation Status

### Implemented (Phase 1)

- [x] `FileChangeDetector` — FNV-1a content hashing
- [x] `ReloadableRegistry` — live handle tracking with sentinel auto-unregister
- [x] Auto-register/unregister — reloadable builds in dev mode
- [x] Builder replacement — cache update for transient builds
- [x] Error-safe reload — parse/build errors keep old state
- [x] `ReloadListener` notification system
- [x] `SignatureChecker` — param remove/type-change detection
- [x] `StateSnapshotter` / `StateRestorer` — params, slots, dynamicRefs
- [x] `SceneSwapper.replaceChildren()` — stable scene graph swap
- [x] `adoptFrom()` — stable `BuilderResult` references
- [x] `IBuilderConsumer` — transient build notification
- [x] Three-strategy selection (A/B/C)
- [x] `ReloadReport` with errors, timing, rebuilt list
- [x] Screen source tracking via `screenSourceMap`
- [x] `UIController.clearState()` — prevents stale hover/capture state
- [x] HotReloadTest — 40+ unit tests (including placeholder reuse)
- [x] Dev build config — `test-hx-multianim-dev.hxml`

### Not Implemented (Phase 2 — Planned)

- [ ] `.anim` file hot-reload — re-parse `.anim` files, swap `AnimParserResult` in cache, `AnimationSM` picks up changes on next state change
- [ ] `AnimationSM` indirection handle — live instances follow pointer to latest parsed data
- [ ] `.anim` signature check — deleted/renamed animations or states → NeedsFullRestart
- [ ] Particle handling — restart looped, preserve temporary
- [ ] Path/Curve invalidation — `AnimatedPath.onPathInvalidated()` callback
- [ ] Data block change detection — `report.dataChanged` flag
- [ ] UI element state restoration — scroll positions, selected items, toggles
- [ ] `ReloadReport` enrichment — per-component change flags (pathsChanged, curvesChanged, etc.)

### Not Implemented (Phase 3 — Future)

- [ ] Nested import tracking — when `shared.manim` changes, reload everything that imports it
- [ ] Fast-path patching — position-only or property-only changes skip full rebuild
- [ ] Debug overlay — flash/highlight reloaded objects
- [ ] `@:manim` codegen hot-reload — currently requires recompile

## Testing

### Build & Run

```bash
# Compile dev mode tests
haxe test-hx-multianim-dev.hxml

# Run (test.ps1 runs both standard + dev suites)
.\test.ps1 run
```

### Existing Tests (HotReloadTest.hx)

| Category | Tests | What's Verified |
|----------|-------|----------------|
| `resolvedToDynamic` | 5 | Int, float, string, bool, enum→name conversion |
| `SignatureChecker` | 5 | Compatible, removed param, type change, added param, enum values |
| `FileChangeDetector` | 3 | Basic hash, storeInitialHash, invalidate |
| Snapshot/Restore | 5 | uint, enum, bool, float, string param preservation |
| `SceneSwapper` | 2 | Children replaced, stable root position |
| Visual content | 1 | New elements rendered, params restored |
| Slot preservation | 1 | Slot content reparented across reload |
| Unsnappable types | 3 | ExpressionAlias→null, TileSource→null, skipped in inputMap |
| Error resilience | 1 | Parse error keeps old state functional |
| Dynamic refs | 1 | Dynamic ref params captured and present in snapshot |
| Placeholder reuse | 15 | PVObject, PVFactory, PVComponent, callback, indexed callback, position change, new placeholder fallthrough, removed placeholder, mixed callback+builderParameter, position not doubled, params+placeholder combined, snapshot capture, empty snapshot passthrough, scene field preserved, value callback re-invoked |

### Missing Tests (Needed)

**Multi-reload cycles:**
- [ ] Reload same file 3+ times — verify state preserved across each cycle
- [ ] Reload with param change → reload again reverting → verify original values

**Strategy A (Nuclear):**
- [ ] Integration test: screen loaded via `screen.load()`, file change triggers nuclear reload
- [x] Multiple screens sharing same `.manim` file — both reloaded (`HotReloadTest.testHotReloadReloadsEveryScreenThatSharesTheFile`)
- [ ] Screen with failed reload → fix file → successful reload

**Strategy B (In-Place) edge cases:**
- [ ] Multiple handles from same file — all rebuilt independently
- [x] Handle with `reloadable = false` — skipped during reload (`HotReloadTest.testReloadableFalseSkipsInPlaceReload`)
- [x] Result removed from scene and added back between reloads — reloadable again (`testResultBackInSceneIsReloadableAgain`)
- [x] Build or restore error — live result untouched, same text retried (`testFailedInPlaceReloadLeavesTheLiveResultIntact`)
- [x] Param used in an interactive id — reload succeeds (`testInPlaceReloadKeepsParamUsedInInteractiveId`)
- [x] After reload: re-shown element, root `$param`, root literal edits, rebuild listeners (`testReshownElementAfterInPlaceReloadIsOnScreen`, `testRootParamAfterInPlaceReloadReachesTheScreen`, `testLiteralRootEditsApplyOnInPlaceReload`, `testRebuildListenersSurviveInPlaceReload`)
- [x] A result the game put in another's slot — rebuilt too (`HotReloadReviewTest.testAResultTheGamePutInASlotOfAnotherIsReloadedToo`)
- [x] Unnamed dynamicRefs of a repeat — each keeps its own set values and slot content (`HotReloadReviewTest.testEachUnnamedDynamicRefOfARepeatKeepsItsOwnValuesAndSlotContent`)
- [x] A fill changed after the reload — made from the reloaded tileset (`TilemapTest.testAFillMadeAgainByAReloadIsRefilledFromTheReloadedTileset`)
- [ ] `onReload` callback — verify it fires with correct report
- [ ] `onReload` callback throws — doesn't break other handles

**Strategy C (Transient):**
- [ ] `IBuilderConsumer.onBuilderReplaced()` called with correct path and builder
- [ ] Multiple consumers — all notified

**Parameterized slots:**
- [ ] Slot with parameters (`slot(status:...)`) — params preserved across reload
- [ ] Indexed slots (`#name[$i] slot`) — all indices preserved

**Complex state:**
- [ ] Nested dynamicRefs — multi-level param preservation
- [ ] DynamicRef with slot — slot content in dynamic ref preserved
- [ ] Result with both slots and dynamicRefs — both preserved in single reload

**Signature changes:**
- [ ] Param renamed (= remove + add) — correctly detected as NeedsFullRestart
- [ ] Multiple params: one added, one removed — detected as incompatible
- [ ] Param type: enum→uint, uint→string, etc. — all detected

**Content detection:**
- [ ] Same content, different timestamp — reload skipped
- [ ] Whitespace-only change — detected as changed (content differs)
- [ ] Parse error → same broken content saved again → re-attempted (the hash is updated only after a successful reload)

**Error recovery:**
- [ ] Build error on one handle, success on another — partial success report
- [ ] Parse error → fix → successful reload → verify state

**Filter/Apply preservation:**
- [ ] `apply(alpha: 0.5)` on root — applied once after reload (reset on the stable root, carried by the rebuilt root)
- [ ] Game-applied filter on root — NOT overwritten by reload

**Placeholder reuse edge cases:**
- [ ] Placeholder inside conditional branch — condition changes between reloads
- [ ] Multiple reloads with placeholder — object reused across 3+ cycles
- [ ] Placeholder with h2d.Graphics children — GPU resources survive reload

**Integration with UI components:**
- [ ] Button with incremental mode — state preserved across reload
- [ ] Scrollable list — item content preserved (or correctly rebuilt)
- [ ] Dropdown — panel state handling during reload

## Files

| File | Role |
|------|------|
| [HotReload.hx](../src/bh/multianim/dev/HotReload.hx) | Core types, enums, all reload infrastructure classes |
| [ScreenManager.hx](../src/bh/ui/screens/ScreenManager.hx) | `hotReload()` orchestration, screen source tracking |
| [MultiAnimBuilder.hx](../src/bh/multianim/MultiAnimBuilder.hx) | `adoptFrom()`, `reloadHandle`, auto-registration |
| [ResourceLoader.hx](../src/bh/base/ResourceLoader.hx) | `replaceMultiAnim()`, registry/detector fields |
| [UIScreen.hx](../src/bh/ui/screens/UIScreen.hx) | `clear()` with `clearState()` |
| [HotReloadTest.hx](../test/src/bh/test/examples/HotReloadTest.hx) | 40+ unit tests (including placeholder reuse) |
| [test-hx-multianim-dev.hxml](../test-hx-multianim-dev.hxml) | Dev mode build config |
