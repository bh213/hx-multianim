# Hordes: hundreds of animated 3D figures

A `programmable3d` or a Heaps model is an object of its own: 250 soldiers with skeletons are 250 objects,
500 draw calls (each throws a shadow too) and some 4 ms of the processor's time a frame. A `Horde` draws all
figures of one model in one call, each with its own place, turn, clip, colours, and takes 0.2 ms for 250.

```haxe
import bh.multianim.Horde;
import bh.multianim.HordeModels;

final models = new HordeModels();
models.addGlb("spears", [bytes("spears.glb"), bytes("spears.mid.glb"), bytes("spears.far.glb")]);
models.addGlb("drake", [bytes("drake.glb"), bytes("drake.mid.glb"), bytes("drake.far.glb")]);

final horde = new Horde(view.s3d, models);
final f = horde.add("spears");
f.setPosition(4, 2);
f.face(9, 2);
f.owner = 0xB03030;
f.play("walk");
```

For one thing that stands in many places and does not move (trees, stones), use
`builder.buildMany3D(name)`; for one figure large on a card, a `model3d` element.

## What a model must be

- **One mesh, one material, one skeleton** (or none: a stone). Points with up to 4 joints; under 65,536 points.
- **Levels of detail** are files of their own, the finest first, with the same joints by name and the same
  layout of the picture. The first one's clips and pictures are used for all. One file is enough; three
  (about 9000, 2500 and 500 triangles) are what makes 250 figures cheap.
- **The owner's colour** goes where the base colour's picture is see-through: alpha 0 is painted
  `picture * figure.owner`, alpha 1 stays as painted. Paint those places in light grey with their shading.
- **Clips** by name. `idle`, `walk`, `run`, `fly` and `cheer` go round and round (`models.loops`), every other
  plays once. `death` stays at its last frame (`models.holds`); after any other a figure goes back to `idle`.
- A material seen from both sides (glTF's `doubleSided`) is drawn so: a wing of one sheet needs it.

`addGlb` reads glTF with [heaps-gltf](https://github.com/rokodel-ai/heaps-gltf) (there when the game has
`-lib heaps-gltf`). `models.add(id, [model, …])` takes `bh.base.Model3D`s, what `loader.loadModel` gives, so
Heaps' own HMD too; every level's pictures are read then, though only the first's are used.

Reading a model with three levels takes about 0.1 s: do it while something is shown for it. In a browser the
pictures come a moment later: `models.ready` says when they are all there.

| `HordeModels` | |
|---|---|
| `facing` | Where the models look in their files, in degrees: 0 along Heaps' x, which is glTF's front, +Z. -90 for files that look along glTF's +X |
| `loops`, `holds` | See above |
| `events` | What happens in a clip, at which part of it: `["attack" => [{name: "hit", at: 0.45}], "shoot" => [{name: "shoot", at: 0.45}]]` to begin with |
| `instead` | A clip to play for one a model has not: `shoot` is `attack`, `cheer` is `idle`, … |
| `detail` | From how many pixels of height each level is drawn: `[150, 34, 0]` |
| `add`, `addGlb` (`?options`) | `{facing, size, loops, events, detail, bothSides}`: this model's own |
| `resolve` (option of `addGlb`) | `name -> bytes`: the pictures that lie beside the GLB, not in it |
| `paint` (option) | for a model with colours on its points and no picture: `0xRRGGBB -> 0xAARRGGBB`, alpha 0 where the owner's colour goes |
| `get(id)` | The `HordeModel`: `height`, `width`, `reach`, `clips`, `jointNames`, `shapes` |
| `remove(id)`, `dispose()` | Frees them; the pictures stay their loader's |

One `HordeModels` can serve many hordes.

**`horde.prepare(?ids)`** while a loading screen is shown: the next frame drawn makes the card ready for all that
figures of these models may look like. Without it the first line, the first figure that burns away in a game each
hold it up for a moment, while their shader is made.

On Windows a game can keep every shader it has made in a file, and ship that file: before the app starts,
`h3d.impl.Driver.setShaderCache(new h3d.impl.ShaderCache("shaders.cache", null, Binary))`.

## A figure

| | |
|---|---|
| `x`, `y`, `z`, `setPosition` | Where it stands, in the world. The horde's own place is not used |
| `turn`, `face(x, y)` | Radians round z, 0 along x; `face` looks at a point of the ground |
| `size` | 1 as the model is |
| `play(clip, ?options)` | See below |
| `hold(part)` | Stands still at a part of the clip; `paused = false` lets it go on |
| `owner` | 0xRRGGBB |
| `flash(color, amount, seconds)` | A blow: covers it and goes away |
| `tint(color, amount)` | Stone, poison: keeps the light and dark |
| `rim(color, amount)` | Lights its edges: what is pointed at |
| `outline`, `outlineWidth` | A line round it: a selected unit, enemies in reach. `null` for none |
| `grey` | 0 to 1: it has done its turn |
| `opacity` | Under 1 a pattern of holes, so nothing has to be sorted |
| `dissolve(seconds, ?done, ?to)` | Burns it away (`to` 0 brings it back); the edge's colour is `horde.burn` |
| `visible`, `pickable`, `data` | |
| `clip`, `progress`, `seconds(clip)`, `can(clip)` | What it does, 0 to 1; how long a clip is; whether its model has it |
| `point(joint)`, `top()` | Where a joint is now (an arrow leaves from it), a point over its head (a health bar) |
| `remove()` | |

Everything may be set at any time, in callbacks too.

```haxe
f.play("attack", {
    seconds: 0.8,                       // or speed: 1.5
    onEvent: e -> target.flash(),       // the clip's "hit", once
    onEnd: () -> next()                 // then it goes back to "idle", or to `then: "walk"`; `then: ""` stays
});
f.play("death", {onEnd: () -> f.dissolve(1.5, f.remove)});
f.play("walk");                         // may be asked for every frame: it goes on
```

A figure goes from one clip to the next over `horde.fade` seconds (0.15), `fade:` for one time.
`onEnd` is not told when another clip is played before the end.

## The horde

`auto` lets the clips go on as the scene is drawn; with `false` the game calls `horde.update(dt)`. `speed` is
for all of its figures.

**Under the pointer.** `horde.pickAt(x, y, ?width, ?height, ?which)` gives the nearest figure under a point of the
scene's picture, or null; `horde.pick(ray)` takes a ray. In a `View3D` give the point within the view and
its size: `horde.pickAt(p.x, p.y, view.viewWidth, view.viewHeight)`. Each figure is a capsule round how it stands, at
least `pickPixels` across.

**Light.** Figures take the scene's lights, throw and receive its shadow and stand in a `look`'s fog, in Heaps'
forward renderer, which looks use as well; the PBR renderer is not supported.

`edge` and `edgeAmount` put a light on the edges of all its figures at once (0, none, to begin with): they stand out
from dark ground without the ground getting lighter. `rim` is the same for one figure, on top of it.

**A slow card.** From the setting that shows least to the one that shows most:

| | |
|---|---|
| `detail = 0.5` | Figures are drawn as coarse as if they were half as tall |
| `normalMaps = false` | They are used in the finest level only |
| `finest = 1` | Never the finest level |
| `shadowCoarser = 2` | Shadows from a coarser level (1 to begin with) |
| `shadows = false` | No shadows of figures |

A smaller picture (`view.sharpness`) saves more than any of them where the card is slow at pixels. Sizes in pixels
(`detail`, `outlineWidth`, `pickPixels`, `figure.pixels`) are those of the picture that is drawn: with `sharpness` 2
a line 2 wide is 1 wide on the screen.

`shown`, `triangles` and `calls` say what was drawn last.

## What it costs

A field of 8 models at 1920 x 1080, figures 77 pixels tall in the middle, each with a shadow of 2048 x 2048 and one unit in six with
a line; an RTX 3080 and a Core i9-13900K:

| Figures | Processor, Windows | Card, Windows | Processor, Chrome | Card, Chrome | Calls | Triangles |
|---|---|---|---|---|---|---|
| 100 | 0.1 ms | 0.3 ms | 0.3 ms | 0.3 ms | 20 | 300,000 |
| 250 | 0.2 ms | 0.5 ms | 0.6 ms | 0.5 ms | 35 | 870,000 |
| 500 | 0.3 ms | 0.8 ms | 0.6 ms | 0.8 ms | 41 | 1,850,000 |
| 250 as Heaps objects | 3.9 ms | 3.9 ms | 2.7 ms | 1.2 ms | 504 | |

With the processor kept busy by other programs the figures' times doubled at most.

A call is one model in one level of detail, and one more for its shadow; figures with a line, and those that
dissolve or are half there, are calls of their own. A call holds 146 figures (341 shadows): more of one model are two calls.

## How it works

`HordeModels` plays every clip once and writes the matrices of the joints, a row a frame, into one picture of half
floats (eight models: 512 x 219 pixels). The vertex shader (`HordeSkin`) reads a figure's row from it; between two
frames the card's own smoothing mixes them, and a second row is read while one clip goes over to another. The
figures are Heaps' `MeshBatch`: what is a figure's own goes to the card in a uniform buffer, 112 bytes a figure
and 48 for its shadow, so nothing newer than DirectX 11 or WebGL 2 is asked for.
