# Decisions (collected and decided 2026-12-05)

Every open item in `todo/` that waited on a choice rather than on work, with the choice made. The
item IDs point to the file that describes it in full; each is now work to do as decided.

Decided earlier and not repeated here: DEC-1 (hex offset orientation, fixed in code), DEC-2, DEC-3,
DEC-8, and DEC-4 (strict `setParameter` contract, 2026-10-27; done 2026-12-05).

## Decided 2026-12-05

0. **Tile parameter from code** (left over from DEC-4) (done 2026-12-05): the builder takes a file name
   (`setParameter("icon", "gem.png")`), codegen only an `h2d.Tile`. **Decided: codegen loads a file
   name too**, through the builder (`_pb`); both backends take a file name or a Tile.

1. **DEC-9 — strict-D alpha** (`review-2026-09-26-whole-code.md`). **Decided: A (done 2026-12-05), honour the alpha
   byte** in `generated(color(…))` (`transparent` included), `graphics()` fills and lines, and
   `text`/`richText`, in builder and codegen. `#RRGGBB` stays opaque; only `0x` literals with a zero
   top byte and real `#RRGGBBAA` colours change. `HeapsUtils.solidTile` keeps "zero top byte =
   opaque" for game code; the builder and codegen stop going through that rule. One docs statement.

2. **DEC-5 — `getInteractives()` after a conditional flips** (`release-1.0-audit.md`). **Decided: A (done 2026-12-05),
   drawn ones only, in both** (like `getNamedDrawn`). A hidden arm's bindings are dropped and come
   back at `normal` when it is shown.

3. **DEC-6 — version header** (`release-1.0-audit.md`; also AF-9 and IMP-10). **Decided: A (done 2026-12-05):** accept
   `1.0` up to the newest minor the library knows (1.0 today); a newer minor is a clear error ("needs
   format 1.2, this library reads up to 1.0"); 2.x refused.

4. **DEC-7 — `.manim` and `.anim` conditionals** (`release-1.0-audit.md`). **Decided: A (done 2026-12-05),** `.anim`
   also accepts the `.manim` comma form (additive); the remaining differences documented side by side
   in both references.

5. **CG-24 — root-level `programmable tilegroup` under `@:manim`** (`release-1.0-audit.md`).
   **Decided: A (done 2026-12-05),** codegen builds it as a TileGroup (delegated to the builder like the nested form)
   and rejects param conditionals at macro time.

6. **BLD-30 — `$hex.edge(d)` on flat layouts** (`review-2026-09-26-whole-code.md`). **Decided: A (done 2026-12-05):
   fix** `polygonEdge`/`outline()` for flat; regenerate visual tests 1, 47 and 87 after checking them
   by eye.

7. **PRS-21 — `#name paths {}` / `#name curves {}` / `#name layouts {}`**
   (`review-2026-09-26-whole-code.md`). **Decided: A (done 2026-12-05): reject the name** with a parse error that says to
   drop it; fix manim-reference.md.

8. **VFX-29 — pingPong endpoint events** (`review-2026-09-26-whole-code.md`). **Decided: A (done 2026-12-05), once per
   pass** (each leg reaching the endpoint fires it once, the turnaround not again); fix the test.

9. **CG-28 leftovers** (`review-2026-09-26-whole-code.md`). **Decided: build both (done 2026-12-05)** in codegen:
   `autoFit` with `maxWidth: grid`, and `scale: $param`.

10. **Sibling repos' `$name` migration (IMP-6 follow-up).** **Decided: commit.** Done and pushed 2026-12-05 on
    each repo's `main`: proto-game b00d4ad, game-template 1e81902, inc_game ed15eca (its
    `.screenwright` deletions left alone), hx-easy-game 9d289db (`sidebar.manim` only). hx-easy-game's
    other 23 changed files are not the migration and stay uncommitted: `version: 0.5` → `1.0` in every
    `.manim`, `relativeLayouts` → `layouts` and a two-argument `layout(…)` in
    `res/examples/examples1.manim`, which also gained a `poi nt: 45,35` typo and an empty
    `#test point {}`, and `CardHandUI.dispose()` renamed `clear()`. The "art library" step is closed:
    `assets/screenwright` was removed on 2026-10-06 (see `backups/`).

11. **Proposal roadmap.** **Wanted:** tilemap Wang formats, collision shapes and the Tiled/LDtk
    importer; audio stages C and D; `.anim` per-frame points and per-layer filters;
    `todo-suggestions.md` (declarative tooltips/panels and the small panel APIs). **Not planned:** the
    rest of the asset-format proposal (AF-5, AF-7..9, AF-11..21, `export import`).

## Decided 2026-12-06

Behaviour choices from the open review items, each now work to do as decided.

12. **UI-44 — interactives and mouse buttons** (`review-2026-09-26-whole-code.md`). **Decided (done 2026-12-06):**
    `UIClick`/`UIPush` fire for the left button only; a new `UIClickOther(button)` reports a right or
    middle click on an interactive (with its id and metadata, as `UIClick`). The card hand's button
    latch goes. A switch with no `default:` needs the new case (CHANGELOG, breaking).
13. **UI-66 — a finished controller under a dialog** (`review-2026-09-26-whole-code.md`).
    **Decided (done 2026-12-06):** only the dialog's own controller closes it; another screen's finish leaves it open.
14. **UI-45 — `onEnterTransition`/`onExitTransition`** (`review-2026-09-26-whole-code.md`).
    **Decided (done 2026-12-06): wire them up:** ScreenManager runs the tween a screen returns as its enter/exit
    animation during a transition. The other dead functions the item names (`validateSettings`,
    `mergeExtraParams`, `AnimParser.hexToSelector`) go.
15. **UI-61 — two settings readers** (`review-2026-09-26-whole-code.md`). **Decided (done 2026-12-06): one reader,
    converting:** `UIScreen.get*Settings` wrap `BuilderResolvedSettings`; both convert the same way
    (int and float either way, numbers from text) and throw `BuilderError`.
16. **CG-39 — parameter names that clash under `@:manim`** (`review-2026-09-26-whole-code.md`).
    **Decided (done 2026-12-06):** a clear compile error naming the parameter and what it clashes with; the builder keeps
    accepting the name.
17. **CG-36 — dashed element names under `@:manim`** (`review-2026-09-26-whole-code.md`).
    **Decided (done 2026-12-06):** a dash becomes an underscore in generated names (`get_health_bar`); lookups by string
    keep the written name; two names that then collide are a compile error.
18. **PRS-12 — `$ctx.width-10`** (`review-2026-09-26-whole-code.md`). **Decided (done 2026-12-06):** inside a
    `$reference` a `-` is subtraction (`$n-1`, `$ctx.width-10`); bare names (`walk-1`,
    `peaberry-white-outline`) unchanged; a parameter can no longer have a dash in its name. Built as: a
    `$reference` already stopped at a `-` (`$n-1` worked); the name after a `.` now stops there too
    (`$ctx.width-10`, `.y-2`). No file in any repo had a dashed name after a dot.
19. **PRS-25 — string escapes** (`review-2026-09-26-whole-code.md`). **Decided (done 2026-12-06):** `.manim` and `.anim`
    both take `\"`, `\`, `\n` and `\uXXXX`.
20. **API-4 — lookups on a missing name** (`release-1.0-audit.md`). **Decided (done 2026-12-06):** every `get*` throws
    `BuilderError` for a missing name; `has*()` answers without throwing (add the missing ones,
    API-2). SwitchArmResults, SlotHandle and codegen's `getDynamicRef` change from null (breaking).
21. **API-6 — `modalDialog` reload** (`release-1.0-audit.md`). **Decided (done 2026-12-06):** `modalDialog` calls
    `clear()` on a dialog that was loaded before, then `load()`.
22. **Touch on screen events** (asked 2026-12-06; extends UI-44). A finger is button 0 in Heaps, so a
    tap is already a left click (`UIPush`, `UIClick`). **Decided, all three:**
    - **Long press** (done 2026-12-06): a finger held still on an interactive for a set time (about
      0.5 s, configurable) fires `UIClickOther`, as a right click does; the release after it gives no
      `UIClick`. Built as `UIInteractiveWrapper.longPressSeconds` and `longPress:float` metadata.
    - **Say it was touch:** a game can tell whether a finger or the mouse made an interactive event
      (shape to settle when built: a field on the event is breaking, a screen query such as
      `lastPointer` read in the handler is not). Done 2026-12-06 as the screen query
      `screen.lastPointerKind` (`PointerKind.Mouse`/`Touch`, `PointerEvent.last`).
    - **Multi-touch:** each finger tracked on its own, with its own hover and capture (today one
      `currentOver` per controller, shared by every finger). Large; after the two above.
      **Decided 2026-12-06 (asked again, four parts; done 2026-12-06 on feature/multi-touch-2026-12-06:
      `Pointer`, a control per pointer in `UIDefaultController`, `UIInteractiveEvent(…, pointer)`):**
      - *Scope:* each finger its own control: its own press, capture and release, so one finger holds
        a button while another drags a slider, two buttons pressed together. No gestures (no pinch/pan).
      - *Which finger:* on the event (breaking): `UIInteractiveEvent` carries the pointer, its id and
        kind (exact shape settled when built; every match on `UIInteractiveEvent(event, id, meta)`
        changes). `lastPointerKind` stays.
      - *Hover:* enter/leave per finger: each finger enters what it presses and leaves on lift or
        slide-off, so hover states, tooltips and cursors keep working on touch.
      - *Drags:* one drag per component: the first finger to start a drag in the card hand, a grid's
        cell drag or a draggable owns it; that component ignores other fingers until it ends (they
        still press controls elsewhere).
