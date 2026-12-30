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

- **One mesh, one material, one skeleton** (or none: a stone). Up to 256 bound joints, 4 influences per point and 65,535 points.
- **Levels of detail** are files of their own, the finest first, with the same joints by name and the same
  layout of the picture and vertex colours. Vertex colours interpolate across faces and multiply the base texture when both are present. The first one's clips and pictures are used for all. One file is enough; three
  (about 9000, 2500 and 500 triangles) are what makes 250 figures cheap.
- **The owner's colour** goes where the base colour's picture is see-through: alpha 0 is painted
  `picture * figure.owner`, alpha 1 stays as painted. Paint those places in light grey with their shading.
- **Clips** by name. `idle`, `walk`, `run`, `fly` and `cheer` go round and round (`models.loops`), every other
  plays once. `death` stays at its last frame (`models.holds`); after any other a figure goes back to `idle`.
- A material seen from both sides (glTF's `doubleSided`) is drawn so: a wing of one sheet needs it.

`addGlb` reads glTF with [heaps-gltf](https://github.com/rokodel-ai/heaps-gltf/tree/43ad721b1a1527efa1e8eb414a325bf50455b19b) (there when the game has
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
| `remove(id)`, `dispose()` | Retires their figures in every sharing horde and frees shapes and palettes. Loader textures stay with the loader. |

One `HordeModels` can serve many hordes. An ID can be reused after removal. Each horde drops retired batches and queued preparations the next time it draws.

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

Events run in time order, including a mark reached exactly at the end of an update. Inside the callback,
`progress` and `point()` reflect the event pose. Pausing, holding, removing the figure or playing another
clip stops the current advance. Resuming at the same mark continues after it.

A figure goes from one clip to the next over `horde.fade` seconds (0.15), `fade:` for one time.
`onEnd` is not told when another clip is played before the end.

## The horde

`auto` lets the clips go on as the scene is drawn; with `false` the game calls `horde.update(dt)`. `speed` is
for all of its figures.

**Under the pointer.** `horde.pickAt(x, y, ?width, ?height, ?which)` gives the nearest figure under a point of the
scene's picture, or null. Hidden hordes and fully transparent figures are skipped. `horde.pick(ray)` takes a ray. In a `View3D` give the point within the view and
its size: `horde.pickAt(p.x, p.y, view.viewWidth, view.viewHeight)`. Each figure is a capsule round how it stands, at
least `pickPixels` across.

### Lighting and renderer selection

`new Horde(scene, models)` uses the scene's renderer. The classic forward renderer keeps its original
lighting, shadow and `Look3D` fog. In a Heaps PBR scene it writes opaque bodies into the G-buffer by default.

Call `h3d.mat.PbrMaterialSetup.set()` before constructing your app, scenes and models for PBR.
A [`Look3D`](manim-reference.md) can configure the sun, shadows, environment and fog for both PBR paths.
You can also configure native Heaps lights directly.
To draw just the figures using the PBR renderer's forward pass, select the material factory explicitly.

```haxe
import bh.multianim.HordeMaterials.PbrHordeMaterials;

final horde = new Horde(scene, models, new PbrHordeMaterials(true));
```

- PBR bodies use the model's base colour and supported Heaps or glTF material properties. The mesh
  has one UV set. Maps requiring UV2 for occlusion or emission are rejected. Texture alpha remains
  the owner mask. Use `opacity` for dithered transparency.
- PBR draws outlines in `forward`. Flashes, rims, dissolve edges and glTF emission share an extra
  instanced `forwardAlpha` pass after lighting. It tests against the visible body's depth without writing
  depth. Only affected figures need that pass. Setting `edgeAmount` above zero includes every figure.
- PBR keeps offscreen shadow casters for the renderer's lights. This can cost more on large maps.
  When Heaps requests velocity, the previous pose, crossfade and transform are tracked per figure.
  Heaps writes the velocity target in the deferred pass.
- For custom materials, subclass `HordeMaterials` or `PbrHordeMaterials` and override the relevant
  creation methods. Return a fresh material for each batch. Horde supplies skinning and cutouts.
  Extra instance parameters use Heaps' `MeshBatch.emitInstance()` packing.

**WebGL.** The pinned [Rokodel fork](https://github.com/rokodel-ai/heaps/commit/f0098f7dcdfdba36585ef91c58757bc31ce360af)
includes the [Heaps ES6 shader cache fix](https://github.com/HeapsIO/heaps/commit/80abb046f566c2e66359a25698c203c619f46af9).
Use the standard build or `-D js-es=6` directly. This revision adds three fixes to upstream `3bd87fa9`:
Haxe 4 material cloning, the optional DirectX background-window flag, and the shadow settings of a frame that draws no
shadow (see [The Heaps fork](../TECHNICAL-DOCS.md#the-heaps-fork)). Windows builds use HashLink and hldx 1.15.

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

## What it costs in the classic forward renderer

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

## Renderer comparison

These are whole-scene timings with eight animated GLB models of three levels each, a directional light, a 2048 x 2048
shadow map, outlines, flashes, rims and dithered opacity. Each cell gives the median and p95 in
milliseconds per frame on an RTX 3080 at 1920 x 1080, HashLink and DirectX, Heaps 4425479a and
heaps-gltf 852b198. The two rows had 231 and 465 figures in view.

| Figures | Forward at de710106 | Forward | Deferred PBR | Forward PBR |
|---:|---:|---:|---:|---:|
| 250 | 0.580 / 0.659 | 0.589 / 0.647 | 0.877 / 0.973 | 0.915 / 0.975 |
| 500 | 0.913 / 0.971 | 0.883 / 0.973 | 1.197 / 1.287 | 1.223 / 1.336 |

Classic forward kept the same draw counts and produced a byte-identical 250-figure capture.
For 500 figures, both PBR paths submitted 56 Horde calls to classic forward's 46. They also
included PBR lighting and post-processing for the scene. The small timing differences within each
pair can vary across runs.

### Reproducing the renderer comparison

From the repository root, build the [DirectX harness](../test/horde/HordeBench.hx) with HashLink and hldx.
The bundled HMD pegs work without additional assets.

```sh
haxe -lib heaps -lib hldx -cp src -cp test/horde -main HordeBench -D resourcesPath=test/res -D windowSize=1920x1080 -hl build/horde-bench.hl
hl build/horde-bench.hl forward 250 -
hl build/horde-bench.hl deferred 250 -
hl build/horde-bench.hl pbr-forward 250 -
```

For GLB models add `-lib heaps-gltf` to the build and replace `-` with a directory that holds
`name.glb`, `name.mid.glb` and `name.far.glb` for each: the first eight by name are used. Use the same files,
driver and resolution for each comparison. A final PNG path captures the warmed scene and exits.
To compare against the original forward code, compile the same harness against the old `src` with
`-D horde_baseline` and run only `forward`.

Each run fixes animation steps at 1/60 s, warms up for 48 frames, and measures 320 more. The JSON
fields `cpu` and `cpu95` measure update plus gather in milliseconds. `ms` and `ms95` measure the median
and 95th percentile of 40 eight-frame averages. Each group includes drawing the whole scene and
synchronizing with one pixel readback. This measures throughput including CPU submission and GPU
work. `shown` counts visible figures, `calls` counts Horde batches including splits and `totalCalls` counts
engine draws. PBR includes the scene's lighting and post-processing.

## How it works

`HordeModels` plays every clip once and writes the matrices of the joints, a row a frame, into one picture of half
floats (eight models: 512 x 219 pixels). The vertex shader (`HordeSkin`) reads a figure's row from it; between two
frames the card's own smoothing mixes them, and a second row is read while one clip goes over to another. The
figures are Heaps' `MeshBatch`: what is a figure's own goes to the card in a uniform buffer, 112 bytes for a classic forward figure
and 48 for its shadow, so nothing newer than DirectX 11 or WebGL 2 is asked for.
