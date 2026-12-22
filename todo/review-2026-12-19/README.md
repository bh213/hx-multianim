# Runtime bug report · 19 December 2026

**Baseline** `dev` at `594bc27f` · Haxe 4.3.6 · HashLink on Windows · 4 high and 7 medium defects.

**Status (21 December 2026)** all 11 fixed by `0c7bcea6`; the probe reports 0 of 11 cases failed on `dev` at `f07902bd`.

All 11 cases reproduced both together and individually. Each ID retains the number from the original review. The examples below exercise the library's real implementations. They are separate from the standard test runner.

## Run the examples

From the repository root with the project's Haxe dependencies and HashLink installed, run the following in PowerShell.

```powershell
New-Item -ItemType Directory -Force build | Out-Null
haxe todo/review-2026-12-19/repro.hxml
if ($LASTEXITCODE -eq 0) { hl build/review-2026-12-19.hl }
```

To focus on one or several cases, pass their IDs. Recompile after every source change.

```powershell
hl build/review-2026-12-19.hl H04
hl build/review-2026-12-19.hl H01 H02 M06
```

[ReviewProbe.hx](ReviewProbe.hx) prints each failed expectation. Exit codes are 0 for all selected checks passing, 1 for a failing check and 2 for invalid IDs. The baseline ends with **11 of 11 cases failed** and exit 1. The target is **0 of 11 cases failed**. The [build configuration](repro.hxml) enables `MULTIANIM_DEV` and uses Heaps' null driver. Omit display libraries for this build. Tile loading and audio are stubbed, so no images, audio files or window are needed.

For each fix, add a permanent regression test in the linked suite or the closest equivalent. The suggestions below describe possible implementations. Preserve the observed controls and expected behavior. Run `test.bat run` for standard and development coverage after integrating the fixes.

## High priority

### H01 · A callback that schedules another tween can hang a frame

[Example](ReviewProbe.hx#L73) · [TweenManager.update](../../src/bh/base/TweenManager.hx#L946) · [TweenManagerTest](../../test/src/bh/test/examples/TweenManagerTest.hx)

- **Reproduce.** Complete a 100 ms tween with a callback that starts another identical tween. Call `update(0.11)` once. Keep the 50-callback limit in the reproduction.
- **Observed.** All 50 callbacks run in the same frame. An unbounded repeating callback can prevent the update from returning.
- **Expected.** One callback runs. Its successor remains active. A later update can advance it.
- **Fix direction.** The loop reads the growing `handles.length` and applies the entire frame delta to each new handle. Defer new handles until the next update or pass only unconsumed time with a bound on immediate completions. Preserve insertion order, including callbacks that clear the manager.

### H02 · Reusing a tween during its callback removes another object

[Example](ReviewProbe.hx#L89) · [Completion hooks](../../src/bh/base/TweenManager.hx#L388) · [clear](../../src/bh/base/TweenManager.hx#L1165) · [TweenManagerTest](../../test/src/bh/test/examples/TweenManagerTest.hx)

- **Reproduce.** In A's completion callback call `clear()`, then start a one-second `fadeOut` on B with removal enabled.
- **Observed.** B loses its parent immediately. The callback recycled A's tween and the pool issued the same instance for B. A's completion code then reads B's removal flag and target.
- **Expected.** B stays attached until its own fade completes, then is removed once.
- **Fix direction.** Defer recycling through callback completion or guard the post-callback work with the original generation. The manager's existing clear counter is checked after the hook returns, too late to protect B. Cover the reverse case where only A requested removal.

### H03 · One animation can change another's event data and filter

[Example](ReviewProbe.hx#L103) · [shared.anim](examples/shared.anim) · [Playlist creation](../../src/bh/stateanim/AnimParser.hx#L2708) · [Cache reuse](../../src/bh/stateanim/AnimParser.hx#L2944) · [AnimFilterRuntimeTest](../../test/src/bh/test/examples/AnimFilterRuntimeTest.hx)

- **Reproduce.** Use one parser to create two machines with the same selector. During playback of A, set the impact metadata and the point's x coordinate to 99. Then play B.
- **Observed.** B receives 99 for both values. Both clips also have the same brightness filter instance.
- **Expected.** B receives damage `5` and x coordinate `1`. Its filter is present and independent of A's.
- **Fix direction.** Keep immutable frame data cached. Give each machine its own event maps, points and playlist filters. Check `setStates` as well as initial creation. Avoid per-frame cloning.

### H04 · A sound-bank conflict leaves the rejected reload active

[Example](ReviewProbe.hx#L127) · [owner.manim](examples/owner.manim) · [original.manim](examples/original.manim) · [ScreenManager.hotReloadFile](../../src/bh/ui/screens/ScreenManager.hx#L2058) · [Loader cache](../../src/bh/base/ResourceLoader.hx#L246) · [HotReloadTest](../../test/src/bh/test/examples/HotReloadTest.hx)

1. Load the owner file as `a.manim` and the original as `b.manim`. A owns the `fx` bank and B defines `#old`.
2. Reload B with A's text. The duplicate bank should be rejected.
3. Reload B with its original text. Check both the manager and the loader.

**Observed.** An exception escapes after `ReloadStarted`. Both caches already contain the rejected builder. The old hash makes the revert report success while `#old` remains absent.

**Expected.** The failed edit returns a failure report with a diagnostic and emits `ReloadFailed`. A retains its bank. Both caches still expose the previous B. Reverting succeeds and `old.value` is available. A subsequent valid edit must work.

**Fix direction.** Check ownership conflicts before publishing the replacement. Account for import references and partial registration in [takeBlocksOf](../../src/bh/ui/screens/ScreenManager.hx#L604). Keep the content hash consistent with the accepted builder. The example initializes the manager's reload fields directly to avoid starting a window or DevBridge.

## Medium priority

### M05 · Looping paths advance only one cycle per update

[Example](ReviewProbe.hx#L166) · [AnimatedPath.update](../../src/bh/paths/AnimatedPath.hx#L315) · [AnimatedPathTest](../../test/src/bh/test/examples/AnimatedPathTest.hx)

- **Reproduce.** Loop a 100-unit line in `Time(1)` and `Distance(100)` modes. Add an event at 10% and advance 2.25 seconds in one call.
- **Observed.** Cycle 1, rate 1, one hit, one cycle end and one subsequent cycle start.
- **Expected.** Cycle 2, rate 0.25, three hits and two complete boundary pairs in chronological order. Compare against nine updates of 0.25 seconds.
- **Fix direction.** Consume every crossed cycle and dispatch events in the remaining fraction in the same update. Preserve ping-pong direction and turnaround event rules. Guard zero-length paths and zero durations against endless iteration.

### M06 · A zero-duration sequence step consumes the whole frame

[Example](ReviewProbe.hx#L182) · [Instant step](../../src/bh/base/TweenManager.hx#L467) · [Sequence remainder](../../src/bh/base/TweenManager.hx#L828) · [TweenManagerTest](../../test/src/bh/test/examples/TweenManagerTest.hx)

- **Reproduce.** Snap x to 10, then move linearly to 110 over one second. Update by 0.5 seconds.
- **Observed.** x is 10. The instant step sets elapsed equal to duration, so the sequence calculates zero remaining time.
- **Expected.** x is 60 after 0.5 seconds and 110 after one second.
- **Fix direction.** Preserve the incoming time budget for instantaneous steps. Test consecutive instant steps and ensure each completion fires once.

### M07 · Selector index 256 aliases index 0

[Example](ReviewProbe.hx#L191) · [variants.anim](examples/variants.anim) · [AnimParser.selectorToHex](../../src/bh/stateanim/AnimParser.hx#L2763) · [AnimParserTest](../../test/src/bh/test/examples/AnimParserTest.hx)

- **Reproduce.** Load `a0` first, then `a256` through the same parser. Compare with `a256` on a fresh parser.
- **Observed.** Only the fresh parser delivers the `special` event. A one-byte cache key truncates index 256 to 0.
- **Expected.** The same selector always resolves the same playlist regardless of load order.
- **Fix direction.** Use an unambiguous representation for the full index range and validate the selector before cache lookup. Cover indexes 255 and 256, missing values and reversed load order.

### M08 · State enumeration overflows and misdiagnoses a reachable animation

[Example](ReviewProbe.hx#L207) · [flags.anim](examples/flags.anim) · [Validation](../../src/bh/stateanim/AnimParser.hx#L1212) · [createAllStates](../../src/bh/stateanim/AnimParser.hx#L2535) · [AnimParserTest](../../test/src/bh/test/examples/AnimParserTest.hx)

- **Reproduce.** Parse the supplied 32 binary dimensions with one unconditional playlist. **Keep the count at 32 on this HashLink baseline.** Smaller positive products can allocate millions of maps. Avoid running the unguarded example on other targets.
- **Observed.** The 32-bit product wraps to zero. No selector is visited, and the parser reports `animation test not reachable`. For large positive products the entire array is allocated before the development warning.
- **Expected.** Validate without enumerating irrelevant combinations, or reject excessive work early with an explicit state-space diagnostic. Never misreport reachability.
- **Fix direction.** Bound the product before multiplication and allocation. Consider validating only dimensions that influence conditional selection. Preserve ambiguity diagnostics for ordinary inputs. The example accepts either successful validation or a specific limit diagnostic.

### M09 · The last playlist tint carries into the next loop

[Example](ReviewProbe.hx#L220) · [loop.anim](examples/loop.anim) · [AnimationSM.handleCurrent](../../src/bh/stateanim/AnimationSM.hx#L727) · [AnimFilterRuntimeTest](../../test/src/bh/test/examples/AnimFilterRuntimeTest.hx)

- **Reproduce.** Play the white then red two-frame loop. Compare frame zero on initial playback, after wrapping and after `seekFrame(0)`.
- **Observed.** Green channel values are 1, 0 and 1. The wrapped first frame stays red.
- **Expected.** All three observations of frame zero match. Frame one remains red.
- **Fix direction.** Restore the animation-level look when crossing the loop boundary, then apply any opening playlist filters. Avoid replaying unrelated start callbacks or resetting loop counts.

### M10 · A reattached Many3D batch has no render passes

[Example](ReviewProbe.hx#L247) · [Many3D.sync](../../src/bh/multianim/Many3D.hx#L236) · [Scene3DTest](../../test/src/bh/test/examples/Scene3DTest.hx)

- **Reproduce.** Sync a box batch, remove it from an allocated scene, reattach it at the same transform and sync again. Then move an instance as a control.
- **Observed.** Render passes exist initially, disappear on reattachment and return after `place()`. Heaps clears the batch passes on removal while the unchanged `Many3D` skips emission.
- **Expected.** The first sync after reattachment restores the passes without requiring a transform change.
- **Fix direction.** Invalidate the batch on scene re-entry so it calls `begin` and emits instances again. Preserve the unchanged-frame optimization. This probe inspects Heaps internals through `NullDriver`. Confirm actual drawing with a rendered regression test.

### M11 · View3D misses pins and click targets introduced after setup

[Example](ReviewProbe.hx#L265) · [attachment.manim](examples/attachment.manim) · [clickable.manim](examples/clickable.manim) · [View3D.add](../../src/bh/ui/View3D.hx#L327) · [Pointer registration](../../src/bh/ui/View3D.hx#L146) · [Scene3DTest](../../test/src/bh/test/examples/Scene3DTest.hx)

- **Reproduce.** Add `squad` with `extra=false` to an empty view. Enable `extra` and refresh pins. Reload that same object from the clickable fixture. Compare with a second view where each feature is present at insertion.
- **Observed.** The object reports one pin, the view has zero. After reload the object declares an interactive, the view exposes zero. Both controls return one.
- **Expected.** Each new feature appears without removing and adding the object. Removing a feature clears its registration.
- **Fix direction.** Track rebuilds even for initially featureless objects. Reconcile pin and pointer subscriptions after changes, avoid duplicate listeners and unsubscribe on removal or disposal. Check the equivalent [ModelView3D.setThing](../../src/bh/ui/ModelView3D.hx#L163) path. The probe checks registration without drawing pixels.
