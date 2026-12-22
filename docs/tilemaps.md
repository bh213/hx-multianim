# Tile Maps Guide

From a pack's tile sheet to a map a game can walk on, in seven lessons. Each lesson adds one idea:
the `.manim` that says it, and the engine's render of a test that does it. The first lesson gets a
map on screen; the rest add terrains, height, things on the ground, game code and other grids.

The exact rules of every keyword are in [manim-reference.md](manim-reference.md) ("Autotile",
"Tilesets and Tile Maps"); [manim.md](manim.md) has the long form. The pictures here are the visual
tests' references (`test/examples/<N>-<name>/reference.png`), drawn with free tiles or art made for
the tests.

---

## Lesson 1: your first map

You will build the meadow below: grass with four variants, a dirt patch drawn by an autotile, a
pond, a plateau one level up with its cliff, stairs and a flower. The whole file is
[`test/examples/155-tilemap/tilemap.manim`](../test/examples/155-tilemap/tilemap.manim); the art is
Minifantasy Forgotten Plains (free tiles).

![The meadow: grass, a dirt patch, a pond with a sandy shore, a raised plateau with a two-cell cliff and stairs](../test/examples/155-tilemap/reference.png)

### 1. Name the frames you will place

A tileset draws plain cells, sides and layer cells by **frame name** from one atlas. An inline
`atlas2` cuts them out of the sheet; frames of one name with `index:` are variants, picked by
position.

```manim
#fp atlas2("Tileset/Minifantasy_ForgottenPlainsTiles.png") {
    grass: 32, 24, 8, 8, index: 0
    grass: 32, 40, 8, 8, index: 1
    grass: 32, 48, 8, 8, index: 2
    grass: 32, 32, 8, 8, index: 3
    face: 296, 112, 8, 8, index: 0     // the cliff, its top row
    face: 296, 120, 8, 8, index: 1     // and the row under it
    stairs: 88, 160, 8, 8
    flower: 16, 8, 8, 8
}
```

### 2. Make an autotile for each terrain with edges

The dirt has edges and corners, so a region of the sheet is read as an autotile. This pack draws its
edges through the middle of each tile: the `corner` format (lesson 2 shows how to tell).

```manim
#dirt autotile {
    format: corner
    tileSize: 8
    file: "Tileset/Minifantasy_ForgottenPlainsTiles.png"
    region: [56, 24, 24, 40]
    mapping: [1:8, 2:6, 3:7, 4:2, 5:5, 6:11, 7:13, 8:0,
              9:14, 10:3, 11:12, 12:1, 13:10, 14:9, 15:4]
}
// placeholders in two colours until the art is in
#water autotile { format: corner  tileSize: 8  demo: #2A4A9A, #4A78D0 }
#rim   autotile { format: corner  tileSize: 8  demo: #3A2A1A, #00000000 }
```

### 3. Put the terrains together in a tileset

Terrains are listed **bottom first**: grass under dirt under water. A terrain is `cells:` (a frame a
cell) or `autotile:`. `edge` and `rise` draw height (lesson 4); `cell` gives what a layer places its
metadata.

```manim
#plains tileset {
    tileSize: 8
    atlas: "fp"
    edge: rim                           // the plateau's outline
    terrain grass { cells: "grass" }
    terrain dirt  { autotile: dirt }
    terrain water { autotile: water  metadata { swim:bool => true } }
    rise 1 { side: "face"  span: 2  metadata { wall:bool => true } }
    cell stairs { metadata { climb:bool => true } }
}
```

### 4. Draw the map in characters

A map is rows of characters, one a cell, read through its legend. `levels` rows give heights, a
`layer` places cells over the ground, `marks` name places for the game.

```manim
#meadow tilemap {
    tileset: plains
    size: 20, 12
    legend { ".": grass, "d": dirt, "~": water }
    terrain: [ "....................",
               "..dddd..............",
               "..dddd.......~~~~...",
               … ]
    levels:  [ …
               "00000011111100000000",   // a plateau, level 1
               … ]
    layer deco {
        legend { "f": flower, "s": stairs }
        rows: [ … "        s           ", … ]
    }
    marks { spawn: 1, 1  exit: 16, 9, 3, 2 }
}
```

### 5. Place it, and change it from code

In a programmable, `tilemap(meadow)` places the map like any element:

```manim
#meadowScreen programmable() {
    tilemap(meadow): 8, 8
}
```

From code, `builder.buildTilemap("meadow")` gives the `bh.base.TileMap` itself, an `h2d.Object` a
screen adds and changes while the game runs:

```haxe
class MeadowScreen extends bh.ui.screens.UIScreen.UIScreenBase {
    var map:bh.base.TileMap;

    override public function load():Void {
        final builder = screenManager.buildFromResourceName("maps/meadow.manim", false);
        map = builder.buildTilemap("meadow");
        map.setScale(4);
        addObjectToLayer(map);
    }

    // left click paints dirt, right click grass: the map draws itself again there
    override public function onMouseClick(pos:h2d.col.Point, button:Int, release:Bool):Bool {
        if (release) {
            final p = map.globalToLocal(pos.clone());
            final c = map.toCell(p.x, p.y);
            if (map.inside(c.x, c.y))
                map.setTerrain(c.x, c.y, button == 0 ? "d" : ".");
        }
        return super.onMouseClick(pos, button, release);
    }
}
```

`setTerrain` takes a **legend character**, not a terrain's name: whatever `"d"` stands for, an
overlay combination (`"r": grass + road`) included.

### What to check

- **Grass with no pattern**: four variants picked by position. All one frame: the frames are not all
  named `grass`, or have no `index:`.
- **Dirt with clean edges.** Edges a quarter off, or pieces swapped: the format or the mapping is
  wrong (lesson 2).
- **Dirt half a tile past the patch** is right for `corner`: its tiles sit on grid corners.
- **A cliff two cells tall under the plateau.** None: no `rise` for that height, or no `levels`.
  One cell: `span`.
- **The build stops** with a code such as `autotile_missing_tile` or `tilemap_legend`: see
  [When it goes wrong](#when-it-goes-wrong).

| Block | Says | Lesson |
|-------|------|--------|
| `autotile` | how one terrain's pieces are picked from its neighbours | 2 |
| `tileset` | the terrains in drawing order, transitions, height pieces, cells and metadata | 3, 4, 5 |
| `tilemap` | one map: size, legend, terrain rows, levels, layers, decor, marks | 3 to 5 |
| `TileMap` (Haxe) | the map at run time: actors, the camera, reading and changing cells | 6 |

---

## Lesson 2: read the sheet

The wrong format draws every edge a quarter off or in the wrong place, so look at the art first.

| What the sheet shows | Format |
|----------------------|--------|
| A 3×3 patch whose top-left tile has the terrain only in its **bottom-right quarter**, plus inner corners and 2 diagonals (15 or 16 tiles) | `corner` |
| The edge drawn **along the tile's border**; 47 tiles (often a 12×4 or 8×6 template), or a good part of them | `blob47` |
| Border edges, but only a 3×3 patch and 4 inner corners (13), or the 3×3 alone | `cross` (or `blob47` with a partial mapping) |
| A **line**: road, rail, river, pipe, fence, wall top; straights, bends, T-junctions, a crossing, ends | `connect16` |
| Hexagons, 64 pieces | `hex64` (lesson 7) |
| RPG Maker's quarter blocks: a 2×3 block whose top-left tile is a preview | `rpgmaker: floor \| wall \| waterfall` |
| One tile a cell, no edges (grass, floor) | no autotile: `terrain grass { cells: "grass" }` |

**The quick test.** Find the tile for "the patch's top-left". If the terrain fills its bottom-right
quarter only, the edge runs through the middle of tiles: `corner`. If it fills the whole tile with
its edge along the top and left: `blob47` or `cross`.

| Format | Tiles | Index | Where it is drawn |
|--------|-------|-------|-------------------|
| `corner` | 16 | `NW 1 + NE 2 + SW 4 + SE 8` of the four cells round a grid corner (0 never drawn) | on grid corners: half a tile past the terrain |
| `blob47` | 47 | the 8 neighbours, a diagonal counted only between two sides | on the cell |
| `cross` | 13 | sides and inner corners | on the cell |
| `connect16` | 16 | `N 1 + E 2 + S 4 + W 8` (0 a lone piece, 15 a crossing) | on the cell |
| `hex64` | 64 | bit `d` for the neighbour in direction `d`, from the top clockwise | on the hex |

![corner](../test/examples/153-autotileCorner/reference.png)
![cross](../test/examples/24-autotileCross/reference.png)
![blob47](../test/examples/25-autotileBlob47/reference.png)

### Then map it

1. Write the autotile with its `format`, `tileSize` and source: `file:` + `region:` (with
   `margin:`/`spacing:` for gutters), `sheet:` + `prefix:`, `sheet:` + `name:` (frames of one
   indexed name), `tiles:`, or `demo:` for placeholders.
2. Draw the source numbered: `bitmap(generated(autotileRegionSheet(dirt, 4, m5x7, white)))` shows
   every source tile with its index.
3. For each engine index, find the source tile that draws it and write `index: source` in
   `mapping:`. One index may take several (`15: 7 | 8 | 9`, drawn by position), each turned
   (`1: 4 flipX rot90`). A quarter turn is for square frames on the square grid; flips and `rot180`
   go on any.
4. Missing pieces: `allowPartialMapping: true` draws the closest piece the pack has (a cross set's
   missing inner corners take the middle). Nothing is drawn that the art does not have.
5. Paint a test map with lone cells, strips, rings and diagonal touches, and look.

![A corner set without its diagonals and a line set with pieces missing, drawn with partial mapping](../test/examples/190-autotilePartial/reference.png)

**RPG Maker blocks.** `rpgmaker: floor` with `block: x, y` reads an MV/MZ or VX Ace block from a
`file:` and assembles the 47 blob tiles quarter by quarter (`format: blob47`, an even `tileSize`).
Mind each pack's licence: RPG Maker's own art is for RPG Maker games only.

![An RPG Maker A4 block read as blob47](../test/examples/184-rpgmakerAutotile/reference.png)

---

## Lesson 3: several terrains

Terrains stack: each is drawn over the ones listed before it. Where two meet, the upper one's
autotile draws its edge over the lower one.

```manim
#plains tileset {
    tileSize: 8  atlas: "fp"
    terrain grass { cells: "grass" }              // 4 variants
    terrain dirt  { autotile: dirt }              // corner
    terrain water { autotile: water0, water1
                    duration: 500 }               // corner, 2 frames
    transition dirt, water {
        autotile: waterOnDirt0, waterOnDirt1 }
    terrain road  { autotile: road  over: true }  // connect16
    terrain walk  { autotile: planks  over: true }// blob47
}
legend { ".": grass, "d": dirt, "r": grass + road,
         "~": water, "w": water + walk, " ": none }
```

- **Animated terrain**: several autotiles, one a frame, `duration:` ms a frame.
- **Transition** `a, b`: where `b` meets `a`, `b` is drawn with another autotile (a sandy shore
  where water meets grass, a muddy one where it meets dirt). It is drawn on `b`'s side of the line.
  `ignore: c` counts `c` as `b`, for a band one cell wide between two terrains; `ignore: none`
  counts the map's edge (and cells of no terrain) as `b`, so the edge runs on to the border.
- **Overlay** (`over: true`): a road or boardwalk lying on a ground that shows round it. The legend
  puts it after the ground with `+`. Its autotile reads its own cells and those of the overlays it
  `joins:`.
- **Tall art.** A wall drawn 16×32 on 16 px cells: `offset: 0, -16` on its terrain lifts it a cell
  (or `tileOffset:` on the tileset moves every picture), and `draw: sorted` stands each row among the
  actors, so a figure behind it is hidden and one in front is drawn over it.

```manim
terrain wall {
    autotile: wallHigh   // 16x32 frames
    offset: 0, -16       // up one cell
    draw: sorted
}
```

![A terrain moved up by its offset and sorted among the actors](../test/examples/191-tilemapTerrainOffset/reference.png)

---

## Lesson 4: height

On the square grid nothing is lifted; height is drawn. A map's `levels` rows give each cell a
height, and two things are drawn for each level above 0:

- **the edge**: the tileset's `edge` autotile reads every cell at that level or higher and is drawn
  on the rim (`edge <terrain>:` for one terrain on top);
- **the side**: beyond a higher cell, toward the neighbour its rise faces (`toward: down` by
  default), `side` covers `span` cells.

```manim
edge: cliffEdge
rise any {
    side: "face"  left: "faceL"  right: "faceR"
    single: "face1"  span: 2
}
```

`rise 1`, `rise 2` and `rise n grass` pick by height and by the terrain on top. A
`platform canopy { edge: … rise … }` is a level with a top of its own (a tree top, a roof), named in
the levels legend: `"c": 1 canopy`.

### A side's corners

```manim
rise 1 {
    side: "face"  left: "faceL"  right: "faceR"  span: 2
    outerLeft: "wedgeL"  outerRight: "wedgeR"     // past a run's end, where the ground falls away
    innerLeft: "cornerL" innerRight: "cornerR"    // the end against higher ground
    singleInnerLeft: "oneInL"  singleInnerRight: "oneInR"  singleInner: "oneIn"   // one cell wide, so
}
```

An end is inner where the face ends against something nearer than itself: a raised top beside the
cell past the end, or a higher cell's face past it.

A slope wider than a cell names several pieces, in reading order: `left: "a", "b"` on the run's first
two cells, `right: "y", "z"` on its last two, `outerLeft: "w1", "w2"` a wedge two cells across (`w2`
beside the run).

![A side's ends, wedges and inner corners](../test/examples/192-tilemapRiseCorners/reference.png)

### A cross set without its inner corners

Many packs draw a raised top as an island: nine pieces, a cross set's corners, sides and middle,
with no inner corners. `allowPartialMapping: true` draws the middle there.

![An L, a U and a ring of raised ground drawn with a cross set of nine pieces](../test/examples/197-autotileCrossPartial/reference.png)

### What the art can draw

A cross set's 13 pieces have none for a ledge one cell wide, a step of one cell (an edge with a
notch on its far side) or a cell alone: those are drawn with the closest piece, which is not what is
there. A pack whose sides are thick slopes needs wider still. Say so in the tileset, and levels go in
blocks the art can draw:

```manim
#plains tileset {
    …
    levelBlock: 3, 2        // levels are whole blocks of 3 x 2 cells, on multiples of them
    terrain grass { cells: "grass" }
    terrain dirt { autotile: dirtCorner  rim: grass }   // on a plateau's rim, drawn as grass
}
```

`setLevel` then changes the whole block a cell is in, and a map whose levels rows are not in whole
blocks is an error (`tilemap_level_block`). A pack whose cliff has a grass top only has no edge for
dirt or water: `rim: grass` draws such a terrain as grass on a raised level's rim (`terrainAt` still
says dirt, `drawnTerrainAt` grass).

For the rest, ask the map: `map.artGaps()` lists the cells where the tileset has no art for what is
there (a rim with no edge, a drop with no side, a piece the autotile has not or stands another in
for), `map.showArtGaps = true` marks them in magenta, and `gapsIfLevel(x, y, level)` /
`gapsIfTerrain(x, y, char)` say what a change would add, so an editor can refuse it.

### Walls one cell thick

A dungeon seen from above: the wall's top is the edge (a `connect16` or `cross` autotile, drawn on
the wall's own cells), its face the rise below it.

```manim
#wallTop autotile { format: connect16  tileSize: 16  file: "walltops.png"  region: [0, 0, 256, 16] }
#keep tileset {
    tileSize: 16
    atlas: "wt"
    edge: wallTop
    terrain floor { cells: "floor" }
    rise 1 { side: "face"  left: "faceL"  right: "faceR"  single: "face1"
             innerLeft: "faceInL"  innerRight: "faceInR"  span: 1 }
}
```

![Walls one cell thick with their faces](../test/examples/196-tilemapWallFaces/reference.png)

### Stairs and ramps

A ramp is marked in the levels legend on the first cell below a higher level's edge. A run of them
is one flight; `top` is the top step, on the higher cells.

```manim
ramp stairs {
    piece: "stairs"  left: "stairsL"  right: "stairsR"  single: "stairs1"
    top: "stairsTop"  topLeft: "stairsTopL"  topRight: "stairsTopR"  topSingle: "stairs1Top"
    metadata { climb:bool => true }
}
// in the map
levels {
    legend { "/": ramp stairs }
    rows: [ "00000000",
            "01111110",
            "01111110",
            "00///000" ]
}
```

![Stairs up a cliff](../test/examples/193-tilemapRamps/reference.png)

The steps stand lower than the cliff beside them, so the cliff's top and face beside a flight have
an outline toward it, and a flight at the cliff's corner has one at its own end. Art for that is
drawn over what is there:

```manim
ramp stairs {
    …
    outerLeft: "stairsOutL"  outerRight: "stairsOutR"      // the flight's end, beside lower ground
    topOuterLeft: "topOutL"  topOuterRight: "topOutR"      //   and its top step there
    besideLeft: "faceByL"  besideRight: "faceByR"          // the face left / right of a flight
    topBesideLeft: "rimByL"  topBesideRight: "rimByR"      //   and the top above it, over the edge
}
```

### Corners cut on a slant

```manim
cut slope {                     // 45°: one piece a corner
    nw: "nw"  ne: "ne"  sw: "sw"  se: "se"
    faceSW: "faceSW"  faceSE: "faceSE"
}
cut gentle {                    // 2:1: two pieces, left to right
    nw: "nw2a", "nw2b"   ne: "ne2a", "ne2b"
    sw: "sw2a", "sw2b"   se: "se2a", "se2b"
    faceSW: "faceSW2a", "faceSW2b"   faceSE: "faceSE2a", "faceSE2b"
}
// marked on the corner cell: legend { "/": cut slope, "L": cut gentle }
```

The edge must be a `cross`, `blob47` or `connect16` autotile (a corner-format edge is
`tilemap_cut`). Cuts on a staircase make one slant; where the slant goes on from a bottom corner up
the staircase, `swJoin: "swJ"` and `seJoin: "seJ"` (as many as the corner's pieces) are drawn in place
of `sw`/`se`, without the outline a lone cut has where its slant ends.

![Corners cut at 45 degrees and at 2:1](../test/examples/198-tilemapCutCorners/reference.png)

### Bridges

A run of bridge cells across lower ground, with ground one level higher just past both ends, stands
at that level. Actors pass under it; `map.setActorLevel(actor, 1)` draws one on its deck.

```manim
bridge planks {
    ew: "plank" left: "plankL" right: "plankR"   // running east-west
    under: "legs"                                // below it, span cells (1)
    ns: "plankV" top: "plankT" bottom: "plankB"  // running north-south
    metadata { walk:bool => true }
}
// levels { legend { "=": bridge planks }  rows: [ "1100011", "11===11", "1100011" ] }
```

![Bridges of planks and of stone, east-west and north-south](../test/examples/199-tilemapBridges/reference.png)

---

## Lesson 5: things on the ground

Flowers, signs, trees, houses, fences and clouds are **cells** of the tileset, placed by a map's
**layers**: rows of characters read through the layer's own legend, each a cell drawn from the
layer's `sheet:` (the tileset's atlas by default) by frame name. A cell needs a `cell` line only
when it has something to say:

```manim
cell tree     { size: 2, 3  draw: sorted }      // an object, 2 cells by 3
cell banner   { offset: 0, 10 }                 // drawn 10 px lower
cell fountain { fps: 8  draw: sorted }          // its frames play
cell slope    { size: 1, 2  countsAs: grass }   // the ground runs into it
cell door     { draw: side }                    // in a cliff face's place
```

| `draw:` | Where | For |
|---------|-------|-----|
| `under` (default) | on the ground, under every actor | flowers, rugs, cracks, shadows |
| `sorted` (or `actors`) | among the actors, by its feet | trees, rocks, houses, fountains |
| `over` | over the actors | what a figure walks under: an arch, a tree's top |
| `top` | over everything | clouds, fog |
| `side` | in place of a rise's side piece | a door, an arch, a drain in a wall face |

**Objects of several cells.** `size: w, h` makes a cell an object: the layer's character stands at
its anchor (bottom-left by default, `anchor: x, y` for another) and it covers `w` by `h` cells, its
name and metadata on each. It must fit inside the map and over no other object;
`map.objectAt(layer, x, y)` finds what covers a cell.

**A cell that counts as the ground.** A slope seen from the side, cut whole with its ground, should
count as that ground for the autotiles around it, so the grass beside it runs into it with no corner:
`countsAs: grass`. On every grid, a ground terrain, never an overlay. (An overlay's `joins:` is
another thing; `joins:` on a cell is an error that says so.)

![Cells sorted among the actors](../test/examples/181-tilemapSorted/reference.png)

### Flipped and turned

```manim
layer things {
    legend {
        "b": trackBend,  "q": trackBend rot90,  "h": trackBend rot180,  "r": trackBend rot270,
        ">": arrow,      "<": arrow flipX,
        "l": log,        "L": log rot90
    }
    rows: [ … ]
}
```

![Track bends and signs from one frame each](../test/examples/201-tilemapTurns/reference.png)

### Placed by rules

Write in the rows what the design places; let rules place what belongs to the ground under it. They
follow the terrain when the game changes it, and the rows always win over them.

```manim
layer plants {
    seed: 3
    rule { on: water  beside: grass      chance: 45%  cell: reeds }
    rule { on: water  not beside: grass  chance: 6%   cell: lily }
    rule { on: grass  chance: 30%
           cell: flowerRed 2 | flowerYellow 2 | flowerBlue 1 | tuft 4 }
}
```

![Reeds at the shore, lilies on open water, flowers on grass, all placed by rules](../test/examples/200-tilemapRules/reference.png)

A map seen from the side is ground and air, and what decorates it goes by the one cell above or
below, not by any neighbour. `none` names a cell with no terrain, and `above:`, `below:`, `left:`,
`right:` read the one neighbour that way (each with a `not` form; square grid only):

```manim
layer decor {
    seed: 5
    rule { on: none   below: grass  chance: 55%  cell: flowerRed | tuft 3 | rock }   // in the air, right over the ground
    rule { on: none   above: grass  chance: 60%  cell: reeds flipY }                 // hung under a ledge
}
layer tops {
    rule { on: water  above: none   cell: lily }                                     // a pool open to the air
    rule { on: grass  above: none   right: none  cell: sign }                        // the right end of a top
}
```

![A side view: flowers over the ground, reeds under two ledges, lilies on a pool, signs at the right ends](../test/examples/204-tilemapSideRules/reference.png)

Outside the map counts as `none`: the top row's ground has `above: none`, and on a map seen from
above `beside: none` matches every cell on its border.

### Fences on the corners between cells

A fence belongs on the cells' edges, its posts on their corners. A layer `on: corners` has a row
and a column more than the map; its cell is drawn by a `connect16` autotile.

```manim
#fence16 autotile { format: connect16  tileSize: 16  file: "fence.png"  region: [0, 0, 256, 16] }
// in the tileset
cell fence { autotile: fence16 }
// in the map
layer fences {
    on: corners
    legend { "+": fence }
    rows: [ "        ",
            " +++++  ",
            " +   +  ",
            " +   +++",
            " ++ ++  ",
            "      + ",
            "        " ]
}
```

![Fences on corners, a set without ends, the same fence on cells](../test/examples/194-tilemapFences/reference.png)

On the isometric grid a corner is the top of a cell's diamond and the fence runs along the diamonds'
edges; a post stands on the highest of the four cells about its corner, so a fence along a raised
rim stands on its top. Hex cells have no corners of this kind (`tilemap_grid`).

### Moved, and scrolled at its own speed

```manim
layer shadows { offset: 6, 14  parallax: 0.5, 1  legend { "c": cloudShadow }  rows: [ … ] }
layer clouds  { draw: top  parallax: 0.5  legend { "c": cloud }  rows: [ … ] }
```

`parallax: f` moves the layer by `(1 - f)` times the view's top-left (`cull`'s, or the scene's).

![One map as it stands and scrolled 160 px: the clouds move at half speed](../test/examples/202-tilemapParallax/reference.png)

---

## Lesson 6: make it playable

Everything here is a method of `bh.base.TileMap`. Cells are `(cx, cy)`; pixels are in the map's
own coordinates.

### Actors

```haxe
final hero = new h2d.Bitmap(heroTile);
hero.tile.dx = -8; hero.tile.dy = -16;  // feet at the object's origin
final spawn = map.mark("spawn");        // marks { spawn: 1, 1 }
final at = map.centerOf(spawn.x, spawn.y);
hero.setPosition(at.x, at.y);
map.addActor(hero);                     // sorted by y among trees and walls
```

An actor's y is its feet: it is drawn behind a tree whose foot is lower on screen and in front of
one whose foot is higher. The map sorts every frame (`sortActors`). `removeActor` takes it off;
`setActorLevel` says which level it walks on (a bridge's deck). The map's `decor { }` places
elements that sort the same way.

### The camera

A map is drawn in chunks (`TileMap.defaultChunkSize`, 32 cells), each the first time it is in view.
In a scene the scene's view is used; a game with a camera says what is in view, in map pixels:

```haxe
map.cull(camX, camY, viewW, viewH);     // also what parallax layers scroll by
```

### Reading a cell

| Ask | Gives |
|-----|-------|
| `toCell(x, y)`, `toPixel`, `centerOf`, `inside` | between pixels and cells, on every grid |
| `terrainAt`, `overlaysAt`, `levelAt`, `platformAt` | the ground, the overlays on it, its height |
| `cellAt(layer, x, y)`, `objectAt(layer, x, y)` | a layer's cell, the object covering a cell |
| `metadataAt(x, y)` | every source's metadata merged: terrain, overlays, side, ramp, bridge, each layer's cell (a later one wins) |
| `sideAt`, `rampAt`, `cutAt`, `bridgeAt` | the height pieces on a cell |
| `collisionAt(x, y, ?level)`, `solidAt(px, py, ?level)` | the cell's shape, and a point test that allocates nothing |
| `collisionAtCorner(x, y)`, `levelAtPoint(px, py)` | a fence post's shape; a point's level (a cut's triangle the level below) |

```haxe
final c = map.toCell(hero.x, hero.y);
if (map.metadataAt(c.x, c.y).getBoolOrDefault("swim", false)) startSwimming();
if (!map.solidAt(hero.x + dx, hero.y + dy)) hero.x += dx;
```

### Changing the map

| Call | Does |
|------|------|
| `setTerrain(x, y, char)` | a cell's ground and overlays, by legend character |
| `setLevel(x, y, level)` | its height (its `levelBlock`'s whole block): edges, sides and bridges follow |
| `setCell(layer, x, y, char)` | a layer's cell; an object at its anchor; `" "` clears it |
| `setCornerCell(layer, x, y, char)` | a post of a layer `on: corners` |

Only the chunk around a change is drawn again, and rules near it place their cells again. Reading a
cell never draws anything. `gapsIfLevel` and `gapsIfTerrain` say first whether the tileset can draw
the change (an empty list), and change nothing.

**A map made in code.** `tilemap(fill(plains, terrain: $t, cols: $c, rows: $r))` in a programmable
(or `builder.buildTilemapFill(...)`) makes a map of one terrain inside a ring of `none`; paint it
with `setTerrain` in `load()` for a random map. A world the game works out whole (a 4X map, a dungeon
floor) is one call: `builder.buildTilemapRows("plains", ["." => "grass", "~" => "water", " " => "none"],
rows)`, the rows and legend as a written map's. That map is flat and has no layers; for a world with
rule layers (decoration strewn by its terrain), several tilesets or heights, write a small map with
them (`terrain: [".."]` is enough) and make it again of the game's rows:
`builder.buildTilemapAs("overland", rows, ?levels)`. Its layers' rules place their cells on the new
rows; a cell written in a layer, a corner layer's posts, marks and decor are not kept. A hot reload
reads the written map again, so a rule you edit places its cells anew on the game's rows.

### Collision

Collision is data, not drawing: shapes for the game's movement, nothing draws them.

```manim
#shore autotile {
    format: blob47  tileSize: 16  file: "shore.png"
    collide { 46: full, 0..15: half top }   // by piece index
}
#land tileset {
    …
    terrain water { autotile: shore  collide: full }
    terrain boardwalk { cells: "planks"  over: true  collide: none }
    rise 1 { side: "cliff"  span: 1  collide: full }
    ramp stairs { piece: "stairs"  collide: none }
    cell fence { collide: half bottom }
    cell ledge { collide: oneway bottom }
    cell rock  { collide: slope ne }
    cell post  { collide: poly(4, 4, 12, 4, 12, 12, 4, 12) }
}
```

`collisionAt` gives `{shape, side, points, from}`; `points` is the outline a debug overlay would
draw. Off the square grid only `full` and `none`.

A few sources need more than one shape for every cell:

```manim
#fence16 autotile {
    format: connect16  tileSize: 16  file: "fence.png"
    collide { 10: poly(0, 7, 16, 7, 16, 9, 0, 9)  5: poly(7, 0, 9, 0, 9, 16, 7, 16) }
}
#land tileset {
    …
    rise 1 { side: "cliff"  left: "cliffL"  outerLeft: "wedgeL"  span: 1
        collide: full
        collide { outerLeft: slope ne }     // by the piece the side draws there
    }
    cell fence { autotile: fence16 }
    cell hut   { size: 2, 2  collide: poly(2, 8, 30, 8, 30, 32, 2, 32) }
}
```

- **A rise, by piece** (square grid): `collide { }` gives a piece of its side (`side`, `left`, `right`,
  `single`, `outerLeft`, `outerRight`, the `inner…` ends) its own shape: a wedge past a cliff's end
  slanted, the rest full.
- **A cell drawn by an autotile** takes its piece's shape from the autotile's `collide { }`. On a
  layer `on: corners` (fences) the shape is in a cell-sized square centred on the corner, as the
  post and its rails are drawn: `collisionAtCorner(x, y)`; `solidAt` reads corners too.
- **An object of several cells** has its shape in its whole footprint: the hut's polygon above is
  in its 32 x 32 box, from its top left.
- **A platform drawn lower in its cell**: `collide: oneway top 6` sets the surface 6 px below the
  cell's top, where the deck is drawn. The outline runs from there to the cell's bottom, and its top
  edge is what a game stands on. `oneway top` alone is the cell's own top.
- **A sheet without every piece** (`allowPartialMapping`): an index that draws another's tile
  collides as that one, so a shape is written once, for the piece the sheet has.
- **A cut** needs nothing: `levelAtPoint(px, py)` says the level below in the triangle a top corner
  cuts off, and under a bottom corner the slanted band of its face is solid where the rise collides,
  the ground past its foot open.
- **On a lifted map** (isometric, hex) a raised cell's side is drawn on the cell itself, so the
  rise's shape is for what is below it: pass the walker's `level`, and one on the top stands.

### Looking at a running game

In a `-D MULTIANIM_DEV` build the DevBridge lists the maps on screen (`map_list`) and describes one
(`map_get`, with the map's `artGaps`), and a `.manim` saved while the game runs is reloaded into the maps built from it
([devbridge.md](devbridge.md), [hot-reload.md](hot-reload.md)).

---

## Lesson 7: other grids, more packs

A tileset lays its tiles on squares unless it says `grid:` in place of `tileSize`:

```manim
grid: isometric, 64, 32                // a diamond, 64 wide, 32 high
grid: hex, 32, 28, pointy, odd, 12     // size, which way, pushed rows, side length
lift: 16                               // px a cell one level up is drawn higher
```

- The size is the diamond's or hexagon's own, not the picture's. A taller picture stands on its
  cell, bottom to bottom; `tileOffset` moves every picture after that.
- Off the square grid the ground is drawn back to front, raised cells are **lifted** and sorted
  among the actors, and they show their own faces: a rise's piece a level, its frames from the top
  down, the last again below. A pack whose cliff has a bottom row (rubble, a shadow where it meets
  the ground) says `rise any { side: "cliff" foot: yes }`: the piece's last frame is drawn on the
  band that meets the ground, so a cliff one level high is its foot alone. Rise corners, ramps, cuts, bridges,
  parallax and quarter turns are square-grid only; corner layers are square and isometric.
- An isometric grid's cells are squares turned on a corner, so every square format works there. A
  hex grid takes `hex64` only (`tilemap_grid` otherwise).

![The same map on the isometric and hex grids](../test/examples/168-tilemapGrids/reference.png)
![Raised cells lifted](../test/examples/169-tilemapLifted/reference.png)

### Hex sheets numbered their own way

Hex packs mostly number their 64 pieces as Godot does, not as the engine does. Say the side each bit
of the sheet stands for, bit 0 first, and the engine renumbers them:

```manim
#river autotile { format: hex64  tileSize: 32  file: "river.png"  sides: e, se, sw, w, nw, ne }   // pointy
#coast autotile { format: hex64  tileSize: 32  file: "coast.png"  sides: se, s, sw, nw, n, ne  facing: other }   // flat, bits where another terrain is
```

A river's end opens into a lake with `mouth: lake` on its terrain.

![Pointy and flat islands from a Godot-numbered hex pack](../test/examples/195-autotileHexSides/reference.png)

### Two packs on one map

```manim
#fen tilemap {
    tileset: meadow, marsh   // each may be external(lib), name
    size: 24, 12
    legend { ".": grass, "m": mud, "p": pond }
    terrain: [ … ]
    layer plants { legend { "r": reed, "l": lily }  rows: [ … ] }   // cells the marsh declares
}
```

Each later tileset's grounds are drawn over the earlier's; each terrain and cell is drawn from its
own sheet; the levels are the first's. Same grid and tile size, no name in both (`tilemap_tilesets`).

![A meadow tileset's grass with a marsh tileset's mud, pond, reeds and lilies](../test/examples/203-tilemapTilesets/reference.png)

---

## When it goes wrong

A map that cannot be drawn as written stops the build with a `BuilderError` whose code says what is
wrong; a mistake the parser sees is a parse error with a line and column.

| Code | Usually | Fix |
|------|---------|-----|
| `autotile_missing_tile` | an index the mapping does not list | map it, or `allowPartialMapping: true` if the pack lacks it |
| `autotile_index` | a mapping points past the region | check `region:` is whole tiles, and the tile count |
| `autotile_region` | the region or RPG Maker block does not fit the image | measure again; `margin:`/`spacing:` for gutters |
| `tilemap_legend` | a character in the rows, or given to `setTerrain`, that the legend has not | add it to the legend |
| `tilemap_missing_cell` | a frame the atlas has not (a cell, a side piece, a ramp's top) | name the frame in the atlas, or the cell's `sheet:` |
| `tilemap_grid` | a format the grid cannot read: anything but hex64 on hexes; a hex64's `sides:` for the other kind of hex | hex64 there; pointy names (`e`, `w`) on pointy hexes |
| `tilemap_ramp` | a ramp mark where no side falls | mark the first cell below the level's edge |
| `tilemap_cut` | on no corner or several, a corner it has no art for, a corner-format edge | mark corner cells; give the corner; a cross, blob47 or connect16 edge |
| `tilemap_bridge` | no ground one level higher past both ends | raise the banks, or shorten the run |
| `tilemap_object_outside`, `_overlap`, `_covered` | an object off the map, over another, or changed at a cell not its anchor | move its character; change it at its anchor (`objectAt`) |
| `tilemap_tilesets` | two tilesets with another grid or tile size, or a name in both | make them match; rename one |
| `tilemap_level`, `tilemap_layer` | `setLevel` with no character for that level, `setCell` on a layer the map has not | add the level to the levels legend; check the layer's name |
| `tilemap_rule` | a rule names a terrain the tileset has not, or reads `above:`/`below:`/`left:`/`right:` on an isometric or hex tileset | name a terrain of the tileset (or `none`); off the square grid use `beside:` |
| `autotile_collide` | a piece's `oneway <side> n` set in as far as its tile is wide or high | an inset less than `tileSize` |
| `tilemap_level_block` | with `levelBlock: w, h`, a block of the levels rows not at one level | raise or lower the whole block, on multiples of w and h from the top left |

| It builds, but you see | Look at |
|------------------------|---------|
| edges a quarter of a tile off | the format: `corner` art read as blob47, or the reverse |
| a piece wrong on some shapes only | the mapping for that index; draw the region numbered |
| a ground drawn under a road or a pond | make the road an overlay (`over: true`), or order the terrains |
| no shore where water meets grass | a `transition grass, water`, and on whose cells it is drawn |
| the hero walks over a wall's top | `draw: sorted` on the wall, and its `offset` |
| a tree drawn over a figure in front of it | the tree is `over`; make it `sorted` |
| hex roads in dashes, shores on the wrong sides | `sides:` on a Godot-numbered sheet |

A map that builds can still ask for art the tileset has not: a dirt rim where only grass has an
edge, a ledge one cell wide, a drop the rises do not reach. Nothing stops the build; `map.artGaps()`
lists them and `showArtGaps` marks them (above, Lesson 4).
