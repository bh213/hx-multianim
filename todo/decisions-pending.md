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
