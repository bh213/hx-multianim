package bh.test.examples;

import utest.Assert;
import bh.base.Autotile;
import bh.base.TileMap;
import bh.base.TileMap.TileMapTiles;
import bh.multianim.BuilderError;
import bh.multianim.MultiAnimBuilder;
import bh.test.BuilderTestBase;
import bh.test.BuilderTestBase.builderFromSource;
import bh.test.BuilderTestBase.parseExpectingError;
import bh.test.BuilderTestBase.parseExpectingSuccess;
import bh.test.BuilderTestBase.BuildMode;
import bh.test.TestResourceLoader;

/**
 * Tilesets and tile maps (`#name tileset { … }`, `#name tilemap { … }`, `tilemap(name)`): parse
 * errors, terrains drawn bottom first, levels with their rims, faces and joins, cell layers and
 * where they are drawn, the actors sorted by their feet, animated terrains, changes while running,
 * a reload that keeps the actors, and what the DevBridge is told. Cells from the public Forgotten
 * Plains tiles and demo autotiles; nothing here depends on how that sheet is laid out. A fill,
 * `tilemap(fill(tileset, terrain:, cols:, rows:))`, is compared with the written map it stands for, from
 * the builder and from codegen (test/examples/165-tilemapFill).
 */
class TilemapTest extends BuilderTestBase {
	static inline var TILESET_PNG = "Tileset/Minifantasy_ForgottenPlainsTiles.png";

	/** A tileset and room for the map under test. Its cells are any 8x8 squares of the sheet. **/
	public static function source(map:String, ?extraTileset:String = "", ?extraAtlas:String = ""):String {
		return '
			#fp atlas2("$TILESET_PNG") {
				grass: 32, 24, 8, 8, index: 0
				grass: 32, 40, 8, 8, index: 1
				flower: 16, 8, 8, 8
				face: 296, 112, 8, 8, index: 0
				face: 296, 120, 8, 8, index: 1
				faceEnd: 288, 112, 8, 8, index: 0
				faceEnd: 288, 120, 8, 8, index: 1
				stairs: 88, 160, 8, 8
				roof: 24, 8, 8, 8
				tree: 0, 0, 16, 16
				$extraAtlas
			}
			#dirt autotile { format: corner tileSize: 8 demo: #886644, #664422 }
			#water autotile { format: corner tileSize: 8 demo: #2A4A9A, #4A78D0 }
			#waterB autotile { format: corner tileSize: 8 demo: #2A4A9A, #5A88E0 }
			#rim autotile { format: corner tileSize: 8 demo: #3A2A1A, #00000000 }
			#plains tileset {
				tileSize: 8
				atlas: "fp"
				edge: rim
				terrain grass { cells: "grass" metadata { cost:int => 1 } }
				terrain dirt { autotile: dirt metadata { cost:int => 2, look => "muddy" } }
				terrain water { autotile: water, waterB duration: 300 metadata { swim:bool => yes, cost:float => 3.5 } }
				rise 1 { side: "face" left: "faceEnd" span: 2 metadata { wall:bool => true } }
				cell stairs { metadata { wall:bool => false, climb => true } }
				cell roof { draw: over }
				$extraTileset
			}
			$map
		';
	}

	/** A map built and drawn whole: a map draws a chunk as it is first seen or asked, and these tests look at what is drawn. **/
	static function build(map:String, ?name:String = "m"):TileMap {
		final map = builderFromSource(source(map)).buildTilemap(name);
		map.redraw();
		return map;
	}

	static function builderErrorCode(fn:() -> Void):Null<String> {
		try {
			fn();
			return null;
		} catch (e:BuilderError) {
			return e.code;
		}
	}

	/** The index-th thing drawn on the ground of a map small enough for one chunk. **/
	static function groundGroup(map:TileMap, index:Int):h2d.TileGroup {
		return cast groundOf(map, 0)[index];
	}

	/** What a chunk drew under the actors, in the order it is drawn: its part of each of the ground's passes, in turn. **/
	static function groundOf(map:TileMap, chunk:Int):Array<h2d.Object> {
		final drawn:Array<h2d.Object> = [];
		final parts = @:privateAccess map.chunks[chunk].parts;
		for (pass in 0...@:privateAccess map.overPass) {
			final part = parts[pass];
			if (part != null)
				for (o in part)
					drawn.push(o);
		}
		return drawn;
	}

	/** What a chunk drew in its passes and, for what it drew among the actors (bridges, sorted rows), the tile groups in those objects. **/
	static function drawnOf(map:TileMap, chunk:Int):Array<h2d.Object> {
		final drawn = groundOf(map, chunk);
		for (o in @:privateAccess map.chunks[chunk].objects)
			collectGroups(o, drawn);
		return drawn;
	}

	static function collectGroups(o:h2d.Object, into:Array<h2d.Object>):Void {
		if (Std.isOfType(o, h2d.TileGroup))
			into.push(o);
		for (child in o)
			collectGroups(child, into);
	}

	/** How many things every chunk drew in the map's over or top layer: its passes' parts' children. **/
	static function drawnIn(layer:h2d.Object):Int {
		var n = 0;
		for (pass in layer)
			for (part in pass)
				n += part.numChildren;
		return n;
	}

	// ===== Parsing =====

	@Test
	public function testParseErrors() {
		function expect(fragment:String, text:String, ?pos:haxe.PosInfos) {
			final error = parseExpectingError(text);
			Assert.notNull(error, 'expected an error with "$fragment"', pos);
			if (error != null) Assert.stringContains(fragment, error, pos);
		}
		final ts = '#t tileset { tileSize: 8 atlas: "fp" terrain g { cells: "grass" } }\n';
		expect("row 2 is 3 characters, the map is 2 wide", ts + '#m tilemap { tileset: t size: 2, 2 legend { ".": g } terrain: ["..", "..."] }');
		expect('row 1: "x" is not in the legend', ts + '#m tilemap { tileset: t size: 2, 1 legend { ".": g } terrain: [".x"] }');
		expect("terrain has 1 rows, the map is 2 high", ts + '#m tilemap { tileset: t size: 2, 2 legend { ".": g } terrain: [".."] }');
		expect("is not a level", ts + '#m tilemap { tileset: t size: 2, 1 legend { ".": g } terrain: [".."] levels: ["0a"] }');
		expect("requires tileset", '#m tilemap { size: 1, 1 legend { ".": g } terrain: ["."] }');
		expect("requires size", ts + '#m tilemap { tileset: t legend { ".": g } terrain: ["."] }');
		expect("a legend key is one character", ts + '#m tilemap { tileset: t size: 1, 1 legend { "..": g } terrain: ["."] }');
		expect("mark exit is outside", ts + '#m tilemap { tileset: t size: 2, 2 legend { ".": g } terrain: ["..", ".."] marks { exit: 1, 1, 2, 1 } }');
		expect("draw: is under", ts + '#m tilemap { tileset: t size: 1, 1 legend { ".": g } terrain: ["."] layer a { draw: sideways legend { "x": grass } rows: ["x"] } }');
		expect("needs autotile: or cells:", '#t tileset { tileSize: 8 atlas: "fp" terrain g { metadata { cost => 1 } } }');
		expect("needs duration:", '#t tileset { tileSize: 8 atlas: "fp" terrain w { autotile: a, b } }');
		expect("needs side: and span:", '#t tileset { tileSize: 8 atlas: "fp" edge: r terrain g { cells: "grass" } rise 1 { side: s } }');
		expect("toward: is down, up, left or right", '#t tileset { tileSize: 8 atlas: "fp" edge: r terrain g { cells: "grass" } rise 1 { side: s span: 1 toward: north } }');
		expect("a tileset with rises needs edge:", '#t tileset { tileSize: 8 atlas: "fp" terrain g { cells: "grass" } rise 1 { side: s span: 1 } }');
		expect("edge: is the tileset's", '#t tileset { tileSize: 8 atlas: "fp" edge: r terrain g { cells: "grass" } rise 1 { edge: r side: s span: 1 } }');
		expect("metadata cost is given twice", '#t tileset { tileSize: 8 atlas: "fp" terrain g { cells: "grass" metadata { cost => 1, cost => 2 } } }');
		expect("a tileset has no parameters", '#t tileset { tileSize: 8 atlas: "fp" terrain g { cells: "grass" metadata { cost:int => $$cost } } }');
		expect("expected a type after \":\"", '#t tileset { tileSize: 8 atlas: "fp" terrain g { cells: "grass" metadata { cost: 1 } } }');
		expect("draw: is under", '#t tileset { tileSize: 8 atlas: "fp" terrain g { cells: "grass" } cell roof { draw: sideways } }');
		expect("tileset requires atlas", '#t tileset { tileSize: 8 terrain g { cells: "grass" } }');
	}

	// ===== Terrains =====

	@Test
	public function testEachTerrainIsDrawnUnderTheOnesAfterIt() {
		// dirt's autotile covers the water cell too, so the water sits on dirt, not on a hole
		final withWater = build('#m tilemap { tileset: plains size: 3, 1 legend { ".": grass, "d": dirt, "~": water } terrain: ["d~."] }');
		final withGrass = build('#m tilemap { tileset: plains size: 3, 1 legend { ".": grass, "d": dirt, "~": water } terrain: ["d.."] }');
		// ground: the grass cells, then dirt, then water's two frames
		Assert.equals(6, groundGroup(withWater, 1).count(), "dirt over d and ~: 6 corners");
		Assert.equals(4, groundGroup(withGrass, 1).count(), "dirt over d alone: 4 corners");
		Assert.equals(3, groundGroup(withWater, 0).count(), "grass under every cell");
		Assert.equals("water", withWater.terrainAt(1, 0));
		Assert.isNull(withWater.terrainAt(5, 0), "outside the map");
	}

	@Test
	public function testNoneIsNoTerrain() {
		final map = build('#m tilemap { tileset: plains size: 2, 1 legend { ".": grass, " ": none } terrain: [". "] }');
		Assert.isNull(map.terrainAt(1, 0));
		Assert.isFalse(map.metadataAt(1, 0).keys().hasNext(), "no terrain, no metadata");
		Assert.equals(1, groundGroup(map, 0).count());
	}

	@Test
	public function testATilesetOfThingsToPlaceHasNoTerrain() {
		// A sheet of objects only (trees, houses, furniture), laid over another tileset's ground.
		final map = builderFromSource('
			#fp atlas2("$TILESET_PNG") {
				flower: 16, 8, 8, 8
				tree: 0, 0, 16, 16
			}
			#props tileset {
				tileSize: 8
				atlas: "fp"
				cell flower { }
				cell tree { size: 2, 2 metadata { wall:bool => true } }
			}
			#m tilemap {
				tileset: props
				size: 3, 2
				legend { " ": none }
				terrain: ["   ", "   "]
				layer things { legend { "t": tree, "f": flower } rows: ["   ", "t f"] }
			}
		').buildTilemap("m");
		map.redraw();
		Assert.isNull(map.terrainAt(0, 1), "no ground of its own");
		Assert.isFalse(map.metadataAt(2, 0).keys().hasNext(), "nothing where nothing is placed");
		Assert.equals("tree", map.cellAt("things", 0, 1));
		Assert.equals("flower", map.cellAt("things", 2, 1));
		Assert.isTrue(map.metadataAt(1, 0).getBoolOrDefault("wall", false), "the tree covers (0, 0) to (1, 1)");
		Assert.equals(1, (@:privateAccess map.chunks[0].objects : Array<h2d.Object>).length, "the tree among the actors");
	}

	@Test
	public function testAnimatedTerrainSwapsItsFrames() {
		final map = build('#m tilemap { tileset: plains size: 2, 2 legend { "~": water } terrain: ["~~", "~~"] }');
		// water's two autotiles are its frames, whatever else is drawn under or over them
		final animated:Array<{frames:Array<h2d.Object>}> = @:privateAccess map.chunks[0].animated;
		Assert.equals(1, animated.length, "one animated terrain in the one chunk");
		final first = animated[0].frames[0];
		final second = animated[0].frames[1];
		Assert.isTrue(first.parent.parent.parent == @:privateAccess map.ground && second.parent == first.parent, "both frames are on the chunk's ground");
		Assert.isTrue(first.visible && !second.visible);
		@:privateAccess map.step(0.2);
		Assert.isTrue(first.visible, "not yet: 300 ms a frame");
		@:privateAccess map.step(0.15);
		Assert.isTrue(!first.visible && second.visible, "the second frame after 350 ms");
	}

	// ===== Levels =====

	static final PLATEAU = '#m tilemap {
		tileset: plains
		size: 5, 6
		legend { ".": grass }
		terrain: [".....", ".....", ".....", ".....", ".....", "....."]
		levels:  ["00000", "01110", "01110", "00000", "00000", "00000"]
		layer steps { legend { "s": stairs } rows: ["     ", "     ", "     ", "  s  ", "     ", "     "] }
	}';

	@Test
	public function testAHigherLevelGetsItsEdgeAndASideWithItsMetadata() {
		final map = build(PLATEAU);
		Assert.equals(1, map.levelAt(2, 1));
		Assert.equals(0, map.levelAt(0, 0));
		for (cx in 1...4) {
			Assert.equals(1, map.sideAt(cx, 3), 'column $cx: a side two cells long below the plateau');
			Assert.equals(1, map.sideAt(cx, 4));
			Assert.equals(0, map.sideAt(cx, 5));
		}
		Assert.equals(0, map.sideAt(0, 3), "no side beside the plateau");
		Assert.isTrue(map.metadataAt(1, 3).getBoolOrDefault("wall", false), "the rise's metadata is on the cells its side covers");
		Assert.isFalse(map.metadataAt(2, 3).getBoolOrDefault("wall", true), "the stairs' own metadata wins, laid over the side");
		Assert.isTrue(map.metadataAt(2, 3).getBoolOrDefault("climb", false));
		Assert.isFalse(map.metadataAt(2, 1).getBoolOrDefault("wall", false), "the plateau's top is not the side");
		Assert.equals(1, map.metadataAt(2, 1).getIntOrDefault("cost", 0), "and has its terrain's metadata");
	}

	/** The names a map asks its sheet for while it is drawn again, in order. **/
	static function cellsDrawn(map:TileMap):Array<String> {
		final asked:Array<String> = [];
		final tiles:TileMapTiles = @:privateAccess map.tiles;
		map.setSource(map.def, map.tileset, {
			autotile: tiles.autotile,
			autotileFormat: tiles.autotileFormat,
			frames: (sheet, name) -> {
				asked.push(name);
				return tiles.frames(sheet, name);
			},
			metadata: tiles.metadata,
		});
		map.redraw();
		return asked;
	}

	/**
		The side pieces (of `names`) drawn on the chunks' ground, in the order they were placed, read
		from the TileGroups' vertices: a tile is four of x, y, u, v, r, g, b, a. A piece of several
		frames is counted once, by its first. The map is to be drawn already.
	**/
	static function piecesDrawn(map:TileMap, names:Array<String>):Array<String> {
		final tiles:TileMapTiles = @:privateAccess map.tiles;
		final pieces = [for (n in names) {name: n, tile: tiles.frames("fp", n)[0].tile}];
		final drawn:Array<String> = [];
		for (ci in 0...@:privateAccess map.chunks.length) {
			for (drawnThing in drawnOf(map, ci)) {
				final group = Std.downcast(drawnThing, h2d.TileGroup);
				if (group == null || group.tile == null)
					continue; // an autotile's group has no tile of its own, and no side pieces
				final texture = group.tile.getTexture();
				final buffer:hxd.FloatBuffer = @:privateAccess group.content.tmp;
				var i = 0;
				while (i + 3 < buffer.length) {
					final u = buffer[i + 2];
					final v = buffer[i + 3];
					for (p in pieces)
						if (p.tile.getTexture() == texture && @:privateAccess Math.abs(p.tile.u - u) < 1e-6 && @:privateAccess Math.abs(p.tile.v - v) < 1e-6)
							drawn.push(p.name);
					i += 32;
				}
			}
		}
		return drawn;
	}

	/** How many positions a `where` grid marks. **/
	static function positionsSet(where:Null<Array<Array<Int>>>):Int {
		if (where == null)
			return 0;
		var n = 0;
		for (row in where)
			for (v in row)
				n += v;
		return n;
	}

	/** Every autotile a map asks for while it is drawn again: its name and, when only some positions, those. **/
	static function autotilesDrawn(map:TileMap):Array<{name:String, where:Null<Array<Array<Int>>>}> {
		final asked:Array<{name:String, where:Null<Array<Array<Int>>>}> = [];
		final tiles:TileMapTiles = @:privateAccess map.tiles;
		map.setSource(map.def, map.tileset, {
			autotile: (name, grid, where, x0, y0) -> {
				asked.push({name: name, where: where});
				return tiles.autotile(name, grid, where, x0, y0);
			},
			autotileFormat: tiles.autotileFormat,
			frames: tiles.frames,
			metadata: tiles.metadata,
		});
		map.redraw();
		return asked;
	}

	@Test
	public function testASideIsDrawnWithTheEndPiecesTheRiseNames() {
		// The rise names left: only. The plateau's side is a run of three cells: its first end is the
		// left piece, its middle and its last end (no right:) the side itself.
		final plateau = piecesDrawn(build(PLATEAU), ["faceEnd", "face"]);
		Assert.equals(1, plateau.filter(n -> n == "faceEnd").length, "one left end");
		Assert.equals(2, plateau.filter(n -> n == "face").length, "the middle and the last end");
		// A side one cell wide, with no single: given, is the side itself
		final bump = piecesDrawn(build('#m tilemap { tileset: plains size: 3, 3 legend { ".": grass } terrain: ["...", "...", "..."] levels: ["000", "010", "000"] }'),
			["faceEnd", "face"]);
		Assert.equals(0, bump.filter(n -> n == "faceEnd").length);
		Assert.equals(1, bump.filter(n -> n == "face").length);
	}

	@Test
	public function testASideTowardAnotherDirection() {
		final bump = '#m tilemap {
			tileset: plains
			size: 4, 3
			legend { ".": grass }
			terrain: ["....", "....", "...."]
			levels: ["0000", "0100", "0000"]
		}';
		final downOnly = builderFromSource(source(bump)).buildTilemap("m");
		Assert.equals(1, downOnly.sideAt(1, 2), "down, the default: the side below");
		Assert.equals(0, downOnly.sideAt(2, 1), "the tileset draws no side toward the right");

		final alsoRight = builderFromSource(source(bump, 'rise 1 { side: "face" span: 1 toward: right }')).buildTilemap("m");
		Assert.equals(1, alsoRight.sideAt(1, 2));
		Assert.equals(1, alsoRight.sideAt(2, 1), "and now the side to the right too");

		Assert.equals("tilemap_rise",
			builderErrorCode(() -> builderFromSource(source(bump, 'rise 2 { side: "face" span: 1 toward: right }')).buildTilemap("m")),
			"sides toward the right, and none for a rise of 1 that way");
	}

	@Test
	public function testARiseTheTilesetHasNotIsAnError() {
		final code = builderErrorCode(() -> build('#m tilemap { tileset: plains size: 1, 2 legend { ".": grass } terrain: [".", "."] levels: ["2", "0"] }'));
		Assert.equals("tilemap_rise", code);
	}

	@Test
	public function testAnEdgeIsDrawnAlongTheRimOnly() {
		// The plateau is three cells by two: the corners around it are twelve, and the two that have
		// the plateau on every side are its inside, which the edge leaves to the terrain.
		final rim = autotilesDrawn(build(PLATEAU)).filter(a -> a.name == "rim");
		Assert.equals(1, rim.length);
		final where = rim[0].where;
		Assert.notNull(where, "the edge is drawn at some positions, not all");
		if (where != null) {
			var count = 0;
			for (row in where)
				for (v in row)
					count += v;
			Assert.equals(10, count);
			Assert.equals(1, where[1][1], "the plateau's top left corner");
			Assert.equals(0, where[2][2], "a corner with the plateau all round it");
		}
	}

	@Test
	public function testATerrainsOwnEdge() {
		// Dirt on the left of the plateau, grass on the right: each is outlined with its own edge.
		final map = builderFromSource(source('
			#rimDirt autotile { format: blob47 tileSize: 8 demo: #553311, #00000000 }
			#m tilemap {
				tileset: plains
				size: 6, 4
				legend { ".": grass, "d": dirt }
				terrain: ["......", ".dd...", ".dd...", "......"]
				levels:  ["000000", "011110", "011110", "000000"]
			}', 'edge dirt: rimDirt')).buildTilemap("m");
		final drawn = autotilesDrawn(map);
		final dirtRim = drawn.filter(a -> a.name == "rimDirt");
		Assert.equals(1, dirtRim.length);
		final where = dirtRim[0].where;
		Assert.notNull(where);
		if (where != null) {
			Assert.equals(1, where[1][1], "a dirt cell of the plateau, on its rim");
			Assert.equals(0, where[1][3], "a grass cell of it: the tileset's own edge");
		}
		Assert.equals(1, drawn.filter(a -> a.name == "rim").length, "and the grass's side of it with the tileset's edge");

		final error = parseExpectingError(source('#m tilemap { tileset: plains size: 1, 1 legend { ".": grass } terrain: ["."] }', 'edge lava: rim'));
		Assert.notNull(error);
		if (error != null) Assert.stringContains("tileset has no terrain lava", error);
	}

	@Test
	public function testARiseForAnyLevelAndATerrainsOwn() {
		final bump = '#m tilemap {
			tileset: plains
			size: 4, 6
			legend { ".": grass, "d": dirt }
			terrain: ["....", ".d..", "....", "....", "....", "...."]
			levels:  ["0000", "0320", "0000", "0000", "0000", "0000"]
		}';
		// any: every rise that has none of its own, here toward up and for 2 and 3 levels down;
		// dirt has its own rise 3, one cell long, in place of the any that grass takes.
		final map = builderFromSource(source(bump,
			'rise any { side: "face" span: 3 }  rise any { side: "roof" span: 1 toward: up }  rise 3 dirt { side: "stairs" span: 1 }')).buildTilemap("m");
		Assert.equals(3, map.sideAt(1, 0), "above the dirt cell, three levels up");
		Assert.equals(2, map.sideAt(2, 0));
		Assert.equals(3, map.sideAt(1, 2), "the dirt's own side");
		Assert.equals(0, map.sideAt(1, 3), "one cell long");
		Assert.equals(2, map.sideAt(2, 2));
		Assert.equals(2, map.sideAt(2, 4), "any, three cells long");
		Assert.equals(0, map.sideAt(2, 5));

		final dup = parseExpectingError(source(bump, 'rise any { side: "face" span: 1 }  rise any { side: "face" span: 2 }'));
		Assert.notNull(dup);
		if (dup != null) Assert.stringContains("rise any toward down is defined twice", dup);
	}

	@Test
	public function testSeveralSidesAreTakenInTurn() {
		// A run of five: its first end, then the middles in the order written, round again.
		final map = builderFromSource(source('#m tilemap {
			tileset: plains
			size: 7, 3
			legend { ".": grass }
			terrain: [".......", ".......", "......."]
			levels:  ["0222220", "0000000", "0000000"]
		}', 'rise 2 { side: "stairs", "flower", "roof" left: "faceEnd" span: 1 }')).buildTilemap("m");
		map.redraw();
		Assert.same(["faceEnd", "stairs", "flower", "roof", "stairs"], piecesDrawn(map, ["stairs", "flower", "roof", "faceEnd"]));
	}

	@Test
	public function testAWallOneCellThickIsItsLevelsEdgeAndItsFaceTheSide() {
		// Walls one cell thick: a level whose edge is a connect16 autotile (the wall's top, drawn on
		// every wall cell: each is on the rim) and whose side is the brick face. Two walls go down
		// from the top one: the faces under it stop against them, as high as the top with the cell in
		// front of them too, and take the inner ends; the face under the bottom wall runs the map's
		// width, its own ends at the map's edge.
		final walls = '#wallTop autotile { format: connect16 tileSize: 8 demo: #886644, #664422 }
			#m tilemap {
				tileset: plains
				size: 7, 5
				legend { ".": grass }
				terrain: [".......", ".......", ".......", ".......", "......."]
				levels:  ["1111111", "1001001", "1001001", "1111111", "0000000"]
			}';
		final rise = 'rise 1 { side: "face" left: "faceEnd" right: "stairs" single: "tree" innerLeft: "roof" innerRight: "flower" span: 1 }';
		final map = builderFromSource(source(walls, rise).split("edge: rim").join("edge: wallTop").split('rise 1 { side: "face" left: "faceEnd" span: 2 metadata { wall:bool => true } }').join("")).buildTilemap("m");
		map.redraw();
		final pieces = piecesDrawn(map, ["face", "faceEnd", "stairs", "tree", "roof", "flower"]);
		pieces.sort(Reflect.compare);
		Assert.same(["face", "face", "face", "face", "face", "faceEnd", "flower", "flower", "roof", "roof", "stairs"], pieces,
			"two runs of two between the walls, inner ends; a run of seven at the foot, its own ends");
		for (x in 0...7)
			Assert.equals(1, map.sideAt(x, 4), 'the face under the bottom wall at $x');
		Assert.equals(1, map.sideAt(1, 1), "a face under the top wall");
		Assert.equals(0, map.sideAt(1, 2), "one cell tall");
		Assert.equals(0, map.sideAt(0, 1), "a wall going down shows no face beside it");
		final top = autotilesWithMasksDrawn(map).filter(a -> a.name == "wallTop");
		Assert.equals(1, top.length, "the edge is drawn once");
		if (top.length == 1)
			Assert.same(["1111111", "1001001", "1001001", "1111111", "0000000"], rowsOf(top[0].where), "on every wall cell: each is on the rim");
	}

	static final CORNERS = 'rise 2 { side: "face" span: 1 outerLeft: "stairs" outerRight: "flower" innerLeft: "roof" innerRight: "faceEnd" }';

	@Test
	public function testARunsEndsGetAWedgeRoundAnOuterCornerAndTheirOwnPieceAtAnInnerOne() {
		// An L of level 2. The top row's run (x 3..5) starts against the L's foot, as high as its top:
		// its first piece is innerLeft; it ends where the ground falls away: a wedge (outerRight) on
		// the cell past it. The foot's run (x 1..2) has a wedge past each end.
		final map = builderFromSource(source('#m tilemap {
			tileset: plains
			size: 7, 4
			legend { ".": grass }
			terrain: [".......", ".......", ".......", "......."]
			levels:  ["0000000", "0222220", "0220000", "0000000"]
		}', CORNERS)).buildTilemap("m");
		map.redraw();
		Assert.same(["roof", "face", "face", "face", "face", "flower", "stairs", "flower"],
			piecesDrawn(map, ["roof", "face", "stairs", "flower", "faceEnd"]), "the sides, then the wedges");
		Assert.equals(2, map.sideAt(6, 2), "the wedge past the top run's right end is part of the side");
		Assert.equals(2, map.sideAt(0, 3), "and past the foot's left end");
		Assert.equals(2, map.sideAt(3, 3), "and its right end");
		Assert.equals(0, map.sideAt(0, 2), "no wedge where a run ends against higher ground");
		Assert.equals(0, map.sideAt(6, 3), "a wedge is span cells long");
		// a wedge lands in the chunk of the cell it covers, wherever its run is
		final was = TileMap.defaultChunkSize;
		for (size in [1, 2, 3]) {
			TileMap.defaultChunkSize = size;
			try {
				final small = builderFromSource(source('#m tilemap {
					tileset: plains
					size: 7, 4
					legend { ".": grass }
					terrain: [".......", ".......", ".......", "......."]
					levels:  ["0000000", "0222220", "0220000", "0000000"]
				}', CORNERS)).buildTilemap("m");
				small.redraw();
				final pieces = piecesDrawn(small, ["roof", "face", "stairs", "flower"]);
				pieces.sort(Reflect.compare);
				Assert.same(["face", "face", "face", "face", "flower", "flower", "roof", "stairs"], pieces, 'chunks of $size');
				Assert.equals(2, small.sideAt(6, 2));
				Assert.equals(2, small.sideAt(3, 3));
			} catch (e:Dynamic) {
				TileMap.defaultChunkSize = was;
				throw e;
			}
		}
		TileMap.defaultChunkSize = was;
	}

	@Test
	public function testAnotherSideWinsTheCellAWedgeFallsOn() {
		// The run of level 2 ends at a cell of level 1, lower than its top: a wedge, but that cell's
		// own side (rise 1, two cells long) covers the cell the wedge would take.
		final map = builderFromSource(source('#m tilemap {
			tileset: plains
			size: 5, 4
			legend { ".": grass }
			terrain: [".....", ".....", ".....", "....."]
			levels:  ["00000", "02210", "00000", "00000"]
		}', CORNERS)).buildTilemap("m");
		map.redraw();
		Assert.equals(0, piecesDrawn(map, ["flower"]).length, "no right wedge drawn");
		Assert.equals(1, map.sideAt(3, 2), "the rise 1 side's");
		Assert.isTrue(map.metadataAt(3, 2).getBoolOrDefault("wall", false), "with its metadata");
		Assert.equals(1, piecesDrawn(map, ["stairs"]).length, "the left end's wedge is drawn");
		Assert.equals(2, map.sideAt(0, 2));
	}

	/** The plains with a rise 2 toward down (`rise`, plus any more rises) over these levels, drawn whole in chunks of `chunk` cells. **/
	static function levelsMap(levels:Array<String>, rise:String, chunk = 32):TileMap {
		final rows = [for (r in levels) '"$r"'].join(", ");
		final terrain = [for (r in levels) '"' + StringTools.lpad("", ".", r.length) + '"'].join(", ");
		final was = TileMap.defaultChunkSize;
		TileMap.defaultChunkSize = chunk;
		try {
			final map = builderFromSource(source('#m tilemap { tileset: plains size: ' + levels[0].length + ', ' + levels.length
				+ ' legend { ".": grass } terrain: [$terrain] levels: [$rows] }', rise)).buildTilemap("m");
			map.redraw();
			TileMap.defaultChunkSize = was;
			return map;
		} catch (e:Dynamic) {
			TileMap.defaultChunkSize = was;
			throw e;
		}
	}

	@Test
	public function testAnEndOfSeveralPiecesIsDrawnOnTheRunsFirstAndLastCells() {
		final rise = 'rise 2 { side: "face" left: "faceEnd", "stairs" right: "flower", "roof" span: 1 }';
		final names = ["face", "faceEnd", "stairs", "flower", "roof"];
		Assert.same(["faceEnd", "stairs", "face", "face", "face", "face", "flower", "roof"], piecesDrawn(levelsMap(["0222222220", "0000000000"], rise), names),
			"in reading order: the left end's on the run's first two cells, the right end's on its last two");
		Assert.same(["faceEnd", "stairs", "roof"], piecesDrawn(levelsMap(["02220", "00000"], rise), names), "a run of three: the middle cell is as far from both ends, the left's");
		Assert.same(["faceEnd", "roof"], piecesDrawn(levelsMap(["0220", "0000"], rise), names), "a run of two: each end's piece at the very end");
		// a middle of several pieces is numbered from the cell after the left end
		Assert.same(["faceEnd", "stairs", "face", "tree", "face", "flower", "roof"],
			piecesDrawn(levelsMap(["022222220", "000000000"], 'rise 2 { side: "face", "tree" left: "faceEnd", "stairs" right: "flower", "roof" span: 1 }'),
				names.concat(["tree"])), "the middles taken in turn after the two left pieces");
		// the same in chunks of every size: a cell's piece is worked out from the cells along its run, in any chunk
		for (size in [1, 2, 3]) {
			final drawn = sorted(piecesDrawn(levelsMap(["0222222220", "0000000000"], rise, size), names));
			Assert.same(["face", "face", "face", "face", "faceEnd", "flower", "roof", "stairs"], drawn, 'chunks of $size: ' + drawn.join(", "));
		}
		// an inner corner's piece takes the end's first cell alone: the cells after it are middles
		Assert.same(["roof", "face", "face", "flower", "roof", "faceEnd", "roof"],
			piecesDrawn(levelsMap(["00000000", "22222220", "22000000", "00000000"],
				'rise 2 { side: "face" left: "faceEnd", "stairs" right: "flower", "roof" innerLeft: "roof" span: 1 }'), names),
			"the upper run starts against the lower one's top: innerLeft, then middles, then its right end; the lower run of two its own ends");
	}

	static function sorted(pieces:Array<String>):Array<String> {
		pieces.sort(Reflect.compare);
		return pieces;
	}

	@Test
	public function testAWedgeOfSeveralPiecesGoesOnOutwardAlongTheRunsLine() {
		final rise = 'rise 2 { side: "face" span: 1 outerLeft: "roof", "stairs" outerRight: "flower", "faceEnd" }';
		final names = ["face", "roof", "stairs", "flower", "faceEnd"];
		final map = levelsMap(["00022000", "00000000"], rise);
		Assert.same(["face", "face", "stairs", "roof", "flower", "faceEnd"], piecesDrawn(map, names),
			"the sides, then each wedge from the run outward: the left one's pieces in reading order, its last beside the run");
		for (x in [1, 2, 5, 6])
			Assert.equals(2, map.sideAt(x, 1), 'the wedge at $x is part of the side');
		Assert.equals(0, map.sideAt(0, 1), "two pieces across, no more");
		Assert.equals(0, map.sideAt(7, 1));
		// it stops at the map's edge
		Assert.same(["face", "face", "stairs", "flower", "faceEnd"], piecesDrawn(levelsMap(["02200000", "00000000"], rise), names), "one cell left of the run, the map's edge past it");
		// and where the ground along its line stands as high as the top
		final stopped = levelsMap(["0202200", "0200000", "0000000"], rise);
		Assert.equals(2, stopped.sideAt(2, 1), "a raised cell two to the left of the run: the left wedge's piece beside the run");
		Assert.equals(0, piecesDrawn(stopped, ["roof"]).length, "and not the one past it, where the ground is as high as the top");
		// it lands in the chunk of the cell it covers, wherever its run is
		for (size in [1, 2, 3])
			Assert.same(["face", "face", "faceEnd", "flower", "roof", "stairs"], sorted(piecesDrawn(levelsMap(["00022000", "00000000"], rise, size), names)),
				'chunks of $size');
		// toward left the run is a column and the wedge past its top end goes up: a slope's top two rows
		final column = levelsMap(["00000", "00000", "00200", "00200", "00000"],
			'rise 2 { side: "face" span: 1 }  rise 2 { side: "flower" span: 1 toward: left  outerLeft: "roof", "stairs" }');
		Assert.same(["roof", "stairs"], sorted(piecesDrawn(column, ["roof", "stairs"])));
		Assert.equals(2, column.sideAt(1, 1), "the wedge's piece beside the run, above its top");
		Assert.equals(2, column.sideAt(1, 0), "and the one past it");
		Assert.equals(2, column.sideAt(1, 2), "the side itself");
	}

	@Test
	public function testEndsAndWedgesOfSeveralPiecesAreCheckedWhenParsed() {
		final twice = parseExpectingError(source("", 'rise 2 { side: "face" left: "faceEnd" left: "stairs" span: 1 }'));
		Assert.notNull(twice);
		if (twice != null) Assert.stringContains('left: is given twice (several are one list: left: "a", "b")', twice);
		final iso = parseExpectingError('
			#fp atlas2("$TILESET_PNG") { face: 296, 112, 8, 8 }
			#iso tileset { grid: isometric, 16, 8  atlas: "fp"  terrain grass { cells: "face" }  rise 1 { side: "face" left: "face", "face" } }');
		Assert.notNull(iso);
		if (iso != null) Assert.stringContains("left: and right: of several pieces are for the square grid", iso);
		Assert.equals("tilemap_missing_cell", builderErrorCode(() -> levelsMap(["0220", "0000"], 'rise 2 { side: "face" span: 1 outerLeft: "stairs", "nothing" }')),
			"every piece of a wedge is checked against the sheet");
	}

	static final ENDS_ATLAS = 'topL: 80, 152, 8, 8  topM: 88, 152, 8, 8  topR: 96, 152, 8, 8  topOne: 32, 144, 8, 8';

	/** The plains with one rise 1 (`rise`) and a rise 2 two cells long (`topM`), these levels. **/
	static function endsSource(levels:Array<String>, rise:String):String {
		final rows = [for (r in levels) '"$r"'].join(", ");
		final terrain = [for (r in levels) '"' + StringTools.lpad("", ".", r.length) + '"'].join(", ");
		return source('#m tilemap { tileset: plains size: ' + levels[0].length + ', ' + levels.length + ' legend { ".": grass } terrain: [$terrain] levels: [$rows] }',
			rise + ' rise 2 { side: "topM" span: 2 }', ENDS_ATLAS)
			.split('rise 1 { side: "face" left: "faceEnd" span: 2 metadata { wall:bool => true } }').join("");
	}

	static final ENDS_RISE = 'rise 1 { side: "face" left: "faceEnd" right: "stairs" single: "tree" innerLeft: "roof" innerRight: "flower" '
		+ 'singleInnerLeft: "topL" singleInnerRight: "topR" singleInner: "topOne" span: 1 }';

	static function endsDrawn(levels:Array<String>):Array<String> {
		final map = builderFromSource(endsSource(levels, ENDS_RISE)).buildTilemap("m");
		map.redraw();
		final pieces = piecesDrawn(map, ["face", "faceEnd", "stairs", "tree", "roof", "flower", "topL", "topR", "topOne"]);
		pieces.sort(Reflect.compare);
		return pieces;
	}

	@Test
	public function testASidesEndAgainstARaisedCellBesideItIsItsInnerEnd() {
		// Two cells raised side by side and one more down to their left: the face under the pair
		// ends beside that cell's top, as high as its own, though the cell past its end is lower.
		Assert.same(["roof", "stairs", "tree"], endsDrawn(["00000", "00110", "01000", "00000"]),
			"the left end inner (roof), the right end plain (stairs), the lone cell's face single (tree)");
		// a cell past the end higher than the top: its face stands in front, this one ends against it
		Assert.same(["topM", "topM", "topR"], piecesDrawnOf(["0000", "0120", "0000", "0000"], ["topM", "topR", "tree"]),
			"the level-1 face one cell wide ends against the level-2 face: singleInnerRight");
	}

	static function piecesDrawnOf(levels:Array<String>, names:Array<String>):Array<String> {
		final map = builderFromSource(endsSource(levels, ENDS_RISE)).buildTilemap("m");
		map.redraw();
		final pieces = piecesDrawn(map, names);
		pieces.sort(Reflect.compare);
		return pieces;
	}

	@Test
	public function testASideOneCellWideTakesItsInnerEndsPieces() {
		Assert.same(["topR", "tree"], endsDrawn(["0000", "0100", "0010", "0000"]), "its right end against a raised cell: singleInnerRight");
		Assert.same(["topL", "tree"], endsDrawn(["0000", "0010", "0100", "0000"]), "its left end: singleInnerLeft");
		Assert.same(["topOne", "tree", "tree"], endsDrawn(["00000", "00100", "01010", "00000"]), "both: singleInner");
		// without them, single as before
		final map = builderFromSource(endsSource(["00000", "00100", "01010", "00000"], 'rise 1 { side: "face" single: "tree" span: 1 }')).buildTilemap("m");
		map.redraw();
		Assert.same(["tree", "tree", "tree"], piecesDrawn(map, ["tree", "topOne"]));
		final iso = parseExpectingError('
			#fp atlas2("$TILESET_PNG") { face: 296, 112, 8, 8 }
			#iso tileset { grid: isometric, 16, 8  atlas: "fp"  terrain grass { cells: "face" }  rise 1 { side: "face" singleInner: "face" } }');
		Assert.notNull(iso);
		if (iso != null) Assert.stringContains("singleInner: are for the square grid", iso);
	}

	static final RAMP_TILESET = 'ramp steps { piece: "stairs" left: "flower" right: "roof" metadata { climb:bool => true } }';

	static final RAMP_MAP = '#m tilemap {
		tileset: plains
		size: 5, 6
		legend { ".": grass }
		terrain: [".....", ".....", ".....", ".....", ".....", "....."]
		levels { legend { "/": ramp steps } rows: ["00000", "01110", "01110", "00//0", "00000", "00000"] }
	}';

	@Test
	public function testARampIsDrawnInPlaceOfTheSide() {
		// Below the plateau, on the first cells beyond it, two ramp cells: the side's cells there (two,
		// its span) are drawn with the ramp's pieces, its ends where the ramp cells end.
		final map = builderFromSource(source(RAMP_MAP, RAMP_TILESET)).buildTilemap("m");
		map.redraw();
		Assert.same(["faceEnd", "flower", "flower", "roof", "roof"], piecesDrawn(map, ["faceEnd", "face", "stairs", "flower", "roof"]),
			"the side's left end, then the ramp: its left end and its right, each over the side's two cells");
		Assert.equals(1, map.sideAt(2, 4), "a ramp is a side for sideAt");
		final ramp = map.rampAt(2, 4);
		Assert.notNull(ramp);
		if (ramp != null) {
			Assert.equals("steps", ramp.name);
			Assert.equals(0, ramp.low);
			Assert.equals(1, ramp.high);
			Assert.equals("down", ramp.toward);
			Assert.equals(2, ramp.x);
			Assert.equals(3, ramp.y, "its own cell, the first beyond the plateau");
		}
		Assert.isNull(map.rampAt(1, 3), "the side beside it is no ramp");
		Assert.isNull(map.rampAt(2, 2), "nor the plateau");
		Assert.isTrue(map.metadataAt(3, 4).getBoolOrDefault("climb", false), "the ramp's metadata");
		Assert.isFalse(map.metadataAt(3, 3).getBoolOrDefault("wall", false), "in place of the rise's");
		Assert.isTrue(map.metadataAt(1, 3).getBoolOrDefault("wall", false));
		Assert.equals(0, map.levelAt(2, 3), "a ramp's own level, 0 when the legend gives none");
		// a ramp one cell wide is its single piece
		final one = builderFromSource(source('#m tilemap { tileset: plains size: 3, 4 legend { ".": grass } terrain: ["...", "...", "...", "..."] levels { legend { "/": ramp steps } rows: ["010", "0/0", "000", "000"] } }',
			'ramp steps { piece: "stairs" left: "flower" right: "roof" single: "tree" }')).buildTilemap("m");
		one.redraw();
		Assert.same(["tree", "tree"], piecesDrawn(one, ["stairs", "flower", "roof", "tree"]), "its single piece over the side's two cells");
	}

	@Test
	public function testTheEdgeIsOpenTowardARamp() {
		// The ramp counts as the plateau's level for its rim (corner format): the plateau's lower edge
		// is open over the ramp, the corners it shares with the plateau turn down at the ramp's sides,
		// and the corners round the ramp's foot, which touch only ramp cells, are not drawn.
		final rim = autotilesDrawn(builderFromSource(source(RAMP_MAP, RAMP_TILESET)).buildTilemap("m")).filter(a -> a.name == "rim");
		Assert.equals(1, rim.length);
		final where = rim[0].where;
		Assert.notNull(where);
		if (where != null) {
			Assert.equals(9, positionsSet(where), "ten corners round the plateau, less the one over the ramp's middle");
			Assert.equals(1, where[3][2], "the ramp's top left corner: the edge turns down beside it");
			Assert.equals(0, where[3][3], "over the ramp, open");
			Assert.equals(1, where[3][4], "its top right corner");
			Assert.equals(0, where[4][2], "nor round its foot");
			Assert.equals(0, where[4][4]);
		}
	}

	static final RAMP_TOP_ATLAS = 'topL: 80, 152, 8, 8  topM: 88, 152, 8, 8  topR: 96, 152, 8, 8  topOne: 32, 144, 8, 8';

	static final RAMP_TOP_TILESET = 'ramp steps { piece: "stairs" left: "flower" right: "roof" single: "tree" top: "topM" topLeft: "topL" topRight: "topR" topSingle: "topOne" }';

	@Test
	public function testARampsTopIsDrawnOnTheHigherCellsItHangsFrom() {
		// Three ramp cells under a plateau: the higher cells their side falls from take the ramp's
		// top, its left and right ends where the ramp's own end, the top between them.
		final wide = builderFromSource(source('#m tilemap { tileset: plains size: 5, 5 legend { ".": grass } terrain: [".....", ".....", ".....", ".....", "....."]
			levels { legend { "/": ramp steps } rows: ["00000", "01110", "01110", "0///0", "00000"] } }', RAMP_TOP_TILESET, RAMP_TOP_ATLAS)).buildTilemap("m");
		wide.redraw();
		Assert.same(["topL", "topM", "topR"], piecesDrawn(wide, ["topL", "topM", "topR", "topOne"]), "on the plateau's bottom row, over the ramp");
		// a ramp one cell wide: its single top; without one, the top
		final one = 'tilemap { tileset: plains size: 3, 4 legend { ".": grass } terrain: ["...", "...", "...", "..."] levels { legend { "/": ramp steps } rows: ["010", "0/0", "000", "000"] } }';
		final single = builderFromSource(source('#m ' + one, RAMP_TOP_TILESET, RAMP_TOP_ATLAS)).buildTilemap("m");
		single.redraw();
		Assert.same(["topOne"], piecesDrawn(single, ["topL", "topM", "topR", "topOne"]));
		final plain = builderFromSource(source('#m ' + one, 'ramp steps { piece: "stairs" top: "topM" }', RAMP_TOP_ATLAS)).buildTilemap("m");
		plain.redraw();
		Assert.same(["topM"], piecesDrawn(plain, ["topL", "topM", "topR", "topOne"]), "an end not given is the top");
		// no top: nothing drawn there, the edge as it was
		final none = builderFromSource(source(RAMP_MAP, RAMP_TILESET, RAMP_TOP_ATLAS)).buildTilemap("m");
		none.redraw();
		Assert.same([], piecesDrawn(none, ["topL", "topM", "topR", "topOne"]));
	}

	@Test
	public function testARampsTopTakesTheEdgesPlace() {
		// A cell-by-cell edge (blob47) is not drawn where the top is; the rim beside it still is.
		// (A corner set's edge, between cells, stays under the top: see the plains' rim above.)
		final map = (top:String) -> builderFromSource(source('
			#top autotile { format: blob47 tileSize: 8 demo: #224422, #446644 }
			#steps tileset {
				tileSize: 8
				atlas: "fp"
				edge: top
				terrain grass { cells: "grass" }
				rise 1 { side: "face" span: 2 }
				ramp steps { piece: "stairs" $top }
			}
			#m tilemap {
				tileset: steps
				size: 5, 6
				legend { ".": grass }
				terrain: [".....", ".....", ".....", ".....", ".....", "....."]
				levels { legend { "/": ramp steps } rows: ["00000", "01110", "01110", "00//0", "00000", "00000"] }
			}', "", RAMP_TOP_ATLAS)).buildTilemap("m");
		final whereOf = (m:TileMap) -> {
			final edge = autotilesDrawn(m).filter(a -> a.name == "top");
			return edge.length == 1 ? edge[0].where : null;
		};
		final open = whereOf(map(""));
		final topped = whereOf(map('top: "topM"'));
		Assert.notNull(open);
		Assert.notNull(topped);
		if (open != null && topped != null) {
			Assert.equals(1, open[2][2], "without a top the higher cells over the ramp are the rim's");
			Assert.equals(1, open[2][3]);
			Assert.equals(0, topped[2][2], "with one, the top in the edge's place");
			Assert.equals(0, topped[2][3]);
			Assert.equals(1, topped[2][1], "the rim beside it stays");
			Assert.equals(positionsSet(open) - 2, positionsSet(topped));
		}
	}

	@Test
	public function testARampsTopsEndsNeedItsTop() {
		final noTop = parseExpectingError(source('', 'ramp steps { piece: "stairs" topLeft: "flower" }'));
		Assert.notNull(noTop);
		if (noTop != null) Assert.stringContains("are the ends of top:", noTop);
		final missing = builderErrorCode(() -> builderFromSource(source(RAMP_MAP, 'ramp steps { piece: "stairs" top: "nowhere" }')).buildTilemap("m"));
		Assert.equals("tilemap_missing_cell", missing, "a top the atlas has not");
	}

	@Test
	public function testARampMustStandWhereASideFalls() {
		final nowhere = builderErrorCode(() -> builderFromSource(source('#m tilemap { tileset: plains size: 3, 3 legend { ".": grass } terrain: ["...", "...", "..."] levels { legend { "/": ramp steps } rows: ["/00", "000", "010"] } }',
			RAMP_TILESET)).buildTilemap("m"));
		Assert.equals("tilemap_ramp", nowhere, "a ramp under no higher cell");
		final unknown = builderErrorCode(() -> builderFromSource(source('#m tilemap { tileset: plains size: 3, 3 legend { ".": grass } terrain: ["...", "...", "..."] levels { legend { "/": ramp ladder } rows: ["010", "0/0", "000"] } }',
			RAMP_TILESET)).buildTilemap("m"));
		Assert.equals("tilemap_ramp", unknown, "a ramp the tileset has not");
		final noPiece = parseExpectingError(source('', 'ramp steps { left: "flower" }'));
		Assert.notNull(noPiece);
		if (noPiece != null) Assert.stringContains("ramp steps needs piece:", noPiece);
		final iso = parseExpectingError('
			#fp atlas2("$TILESET_PNG") { face: 296, 112, 8, 8 }
			#iso tileset { grid: isometric, 16, 8  atlas: "fp"  terrain grass { cells: "face" }  ramp steps { piece: "face" } }');
		Assert.notNull(iso);
		if (iso != null) Assert.stringContains("ramps are for the square grid", iso);
		// a level changed on a ramp's cell takes the ramp away
		final map = builderFromSource(source(RAMP_MAP, RAMP_TILESET)).buildTilemap("m");
		map.setLevel(2, 3, 0);
		map.redraw();
		Assert.isNull(map.rampAt(2, 3));
		Assert.notNull(map.rampAt(3, 3), "the other ramp cell stays");
	}

	static final OVERLAY_ATLAS = 'oOutL: 104, 8, 8, 8  oOutR: 112, 8, 8, 8  oTopOutL: 120, 8, 8, 8  oTopOutR: 128, 8, 8, 8
		oBesL: 136, 8, 8, 8  oBesR: 144, 8, 8, 8  oTopBesL: 152, 8, 8, 8  oTopBesR: 160, 8, 8, 8';
	static final OVERLAY_NAMES = ["oOutL", "oOutR", "oTopOutL", "oTopOutR", "oBesL", "oBesR", "oTopBesL", "oTopBesR"];

	@Test
	public function testARampsOverlaysAreDrawnBesideLowerGroundAndOnTheLevelBesideIt() {
		// A plateau over two flights: one two wide at its left corner (lower ground on its left, the
		// plateau on its right), one a cell wide at its right corner. Each end beside lower ground
		// takes its outer overlay, on its side cell and its top; the plateau's cells beside a flight,
		// the side's and the top's, take the beside ones, facing the flight.
		final ramp = 'rise 1 { side: "face" span: 1 } ramp steps { piece: "stairs" outerLeft: "oOutL" outerRight: "oOutR" topOuterLeft: "oTopOutL" '
			+ 'topOuterRight: "oTopOutR" besideLeft: "oBesL" besideRight: "oBesR" topBesideLeft: "oTopBesL" topBesideRight: "oTopBesR" }';
		final map = builderFromSource(source('#m tilemap { tileset: plains size: 7, 5 legend { ".": grass }
			terrain: [".......", ".......", ".......", ".......", "......."]
			levels { legend { "/": ramp steps } rows: ["0000000", "0111110", "0111110", "0//00/0", "0000000"] } }', ramp, OVERLAY_ATLAS)
			.split('rise 1 { side: "face" left: "faceEnd" span: 2 metadata { wall:bool => true } }').join("")).buildTilemap("m");
		map.redraw();
		final drawn = piecesDrawn(map, OVERLAY_NAMES);
		drawn.sort(Reflect.compare);
		final all = OVERLAY_NAMES.copy();
		all.sort(Reflect.compare);
		Assert.same(all, drawn, "each overlay once");
		// where each lands: the drawn order is the chunk's, one cell's overlays after its piece
		final one = builderFromSource(source('#m tilemap { tileset: plains size: 5, 4 legend { ".": grass }
			terrain: [".....", ".....", ".....", "....."]
			levels { legend { "/": ramp steps } rows: ["00000", "01110", "00/00", "00000"] } }', ramp, OVERLAY_ATLAS)
			.split('rise 1 { side: "face" left: "faceEnd" span: 2 metadata { wall:bool => true } }').join("")).buildTilemap("m");
		one.redraw();
		final beside = piecesDrawn(one, OVERLAY_NAMES);
		beside.sort(Reflect.compare);
		Assert.same(["oBesL", "oBesR", "oTopBesL", "oTopBesR"], beside, "a flight in the middle: the plateau beside it on both sides, no outer end");
		// none given: nothing over the edge or the sides
		final plain = builderFromSource(source(RAMP_MAP, RAMP_TILESET, OVERLAY_ATLAS)).buildTilemap("m");
		plain.redraw();
		Assert.same([], piecesDrawn(plain, OVERLAY_NAMES));
		final twice = parseExpectingError(source('', 'ramp steps { piece: "stairs" besideLeft: "oBesL" besideLeft: "oBesL" }', OVERLAY_ATLAS));
		Assert.notNull(twice);
		if (twice != null) Assert.stringContains("besideLeft: is given twice", twice);
		final missing = builderErrorCode(() -> builderFromSource(source(RAMP_MAP, 'ramp steps { piece: "stairs" topOuterLeft: "nowhere" }')).buildTilemap("m"));
		Assert.equals("tilemap_missing_cell", missing, "an overlay the atlas has not");
	}

	// ==================== A level's corner cut on a slant ====================

	static final CUT_ATLAS = 'cutNW: 40, 0, 8, 8  cutNE: 48, 0, 8, 8  cutSW: 56, 0, 8, 8  cutSE: 64, 0, 8, 8
		cFaceSW: 72, 0, 8, 8  cFaceSE: 80, 0, 8, 8  nwA: 88, 0, 8, 8  nwB: 96, 0, 8, 8  neA: 104, 0, 8, 8  neB: 112, 0, 8, 8';
	static final CUT_TILESET = 'rise 1 { side: "face" span: 1 }
		cut slope { nw: "cutNW" ne: "cutNE" sw: "cutSW" se: "cutSE" faceSW: "cFaceSW" faceSE: "cFaceSE" }
		cut gentle { nw: "nwA", "nwB" ne: "neA", "neB" }';

	/** The plains with a cross edge and the cuts, a 6-wide map of grass with these levels (`/` a 45° cut, `L` a 2:1 one). **/
	static function cutSource(levels:Array<String>, ?edge:String = "crossTop"):String {
		final rows = [for (r in levels) '"$r"'].join(", ");
		final terrain = [for (_ in levels) '"......"'].join(", ");
		final map = '#crossTop autotile { format: cross tileSize: 8 demo: #3A2A1A, #00000000 }
			#m tilemap { tileset: plains size: 6, ' + levels.length + ' legend { ".": grass } terrain: [$terrain]
				levels { legend { "/": cut slope, "L": cut gentle } rows: [$rows] } }';
		return source(map, CUT_TILESET, CUT_ATLAS).split("edge: rim").join("edge: " + edge)
			.split('rise 1 { side: "face" left: "faceEnd" span: 2 metadata { wall:bool => true } }').join("");
	}

	@Test
	public function testACutCornerIsDrawnInPlaceOfTheEdgeAndAStaircaseOfThemRunsOnTheSlant() {
		// A 45° slope down to the left: three NW corners cut, one below and left of the other. The
		// edge leaves the cut cells to the cut; the inner corners between them read their notch as
		// filled, so they are drawn as the level's middle, on the slant's line.
		final map = builderFromSource(cutSource(["000000", "000/11", "00/111", "0/1111", "011111"])).buildTilemap("m");
		map.redraw();
		Assert.same(["cutNW", "cutNW", "cutNW"], piecesDrawn(map, ["cutNW", "cutNE", "cutSW", "cutSE"]), "each cut cell draws its corner's piece");
		final cut = map.cutAt(2, 2);
		Assert.notNull(cut);
		if (cut != null) {
			Assert.equals("slope", cut.name);
			Assert.equals("nw", cut.corner);
			Assert.equals(0, cut.along);
			Assert.equals(1, cut.run);
			Assert.equals(2, cut.x);
			Assert.equals(2, cut.y);
		}
		Assert.isNull(map.cutAt(4, 1), "a cell of the rim beside a 45° cut is not cut");
		Assert.isNull(map.cutAt(0, 0), "nor the ground below");
		final top = autotilesWithMasksDrawn(map).filter(a -> a.name == "crossTop");
		Assert.equals(1, top.length, "the edge is drawn once");
		if (top.length == 1) {
			Assert.same(["000000", "000011", "000101", "001001", "011111"], rowsOf(top[0].where), "on the rim, the cut cells left to the cut");
			Assert.same(["000000", "001111", "011111", "011111", "011111"], rowsOf(top[0].grid), "the notches by the inner corners filled");
		}
	}

	@Test
	public function testABottomCutsFaceIsSlantedInTheSidesPlace() {
		// A 45° slope down to the right on the level's bottom: SW corners. Under each its slanted face
		// in the side's place; under the rest of the bottom the plain face; no corner turns elsewhere.
		final map = builderFromSource(cutSource(["011111", "0/1111", "00/111", "000/11", "000000"])).buildTilemap("m");
		map.redraw();
		Assert.same(["cutSW", "cutSW", "cutSW"], piecesDrawn(map, ["cutNW", "cutNE", "cutSW", "cutSE"]));
		final sides = piecesDrawn(map, ["face", "cFaceSW", "cFaceSE"]);
		sides.sort(Reflect.compare);
		Assert.same(["cFaceSW", "cFaceSW", "cFaceSW", "face", "face"], sides, "a slanted face under each cut, the plain one under the rest");
		Assert.equals(1, map.sideAt(1, 2), "the slanted face is the side, read as the side");
		Assert.equals(1, map.sideAt(3, 4));
		Assert.equals(1, map.sideAt(5, 4));
	}

	@Test
	public function testA2To1CutTakesTheCellBesideItsCorner() {
		// A 2:1 corner at each end of the top: the corner cell and the one beside it along the rim,
		// the pieces left to right (the NE corner's last).
		final map = builderFromSource(cutSource(["000000", "0L11L0", "011110", "011110"])).buildTilemap("m");
		map.redraw();
		Assert.same(["nwA", "nwB", "neA", "neB"], piecesDrawn(map, ["nwA", "nwB", "neA", "neB"]), "both cells of both corners");
		final expect = [1 => {corner: "nw", along: 0, x: 1}, 2 => {corner: "nw", along: 1, x: 1}, 3 => {corner: "ne", along: 0, x: 4}, 4 => {corner: "ne", along: 1, x: 4}];
		for (x => e in expect) {
			final cut = map.cutAt(x, 1);
			Assert.notNull(cut, 'a cut at $x');
			if (cut == null)
				continue;
			Assert.equals("gentle", cut.name);
			Assert.equals(e.corner, cut.corner, 'the corner at $x');
			Assert.equals(e.along, cut.along, 'the piece at $x');
			Assert.equals(2, cut.run);
			Assert.equals(e.x, cut.x, 'the corner cell for $x');
		}
		// a level changed on a cut's cell takes the cut away: the cell beside goes with it
		map.setLevel(1, 1, 1);
		map.redraw();
		Assert.isNull(map.cutAt(1, 1));
		Assert.isNull(map.cutAt(2, 1));
		Assert.notNull(map.cutAt(3, 1), "the other corner stays");
	}

	@Test
	public function testABottomCutInAStaircaseTakesItsJoinPiece() {
		// SW corners down a 45° slant: each one whose slant goes on into the cut up and to its left
		// takes swJoin; the top one, the slant's end, sw. Mirrored, SE corners and seJoin.
		final joins = (s:String) -> s.split('faceSE: "cFaceSE" }').join('faceSE: "cFaceSE" swJoin: "cutNE" seJoin: "cutNW" }');
		final sw = builderFromSource(joins(cutSource(["011111", "0/1111", "00/111", "000/11", "000000"]))).buildTilemap("m");
		sw.redraw();
		final swPieces = piecesDrawn(sw, ["cutSW", "cutNE"]);
		swPieces.sort(Reflect.compare);
		Assert.same(["cutNE", "cutNE", "cutSW"], swPieces, "two joined, the top one alone");
		final se = builderFromSource(joins(cutSource(["111110", "1111/0", "111/00", "11/000", "000000"]))).buildTilemap("m");
		se.redraw();
		final sePieces = piecesDrawn(se, ["cutSE", "cutNW"]);
		sePieces.sort(Reflect.compare);
		Assert.same(["cutNW", "cutNW", "cutSE"], sePieces);
		// a lone cut is no staircase
		final lone = builderFromSource(joins(cutSource(["011111", "0/1111", "000000"]))).buildTilemap("m");
		lone.redraw();
		Assert.same(["cutSW"], piecesDrawn(lone, ["cutSW", "cutNE"]));
	}

	@Test
	public function testACutMustStandOnACornerItCanCut() {
		function codeOf(levels:Array<String>, edge = "crossTop"):Null<String>
			return builderErrorCode(() -> builderFromSource(cutSource(levels, edge)).buildTilemap("m"));
		Assert.equals("tilemap_cut", codeOf(["000000", "011110", "01/110", "011110"]), "a cut inside its level");
		Assert.equals("tilemap_cut", codeOf(["000000", "00/000", "000000"]), "a cut on a cell one wide: four open corners");
		Assert.equals("tilemap_cut", codeOf(["001000", "0L1110", "011110"]), "a 2:1 corner whose cell beside it is no rim");
		Assert.equals("tilemap_cut", codeOf(["000000", "0/1110", "011110"], "rim"), "a level outlined by a corner autotile");
		Assert.isNull(codeOf(["000000", "0/1110", "011110"]), "the same on a cross edge");
		final noCorner = builderErrorOf(() -> builderFromSource(cutSource(["000000", "0L1110", "011110"]).split('cut gentle { nw: "nwA", "nwB" ne:').join('cut gentle { ne:'))
			.buildTilemap("m"));
		Assert.equals("tilemap_cut", noCorner?.code);
		Assert.stringContains("is on the level's nw corner, and cut gentle has no nw: pieces", noCorner?.message ?? "");
		final unknown = builderErrorCode(() -> builderFromSource(cutSource(["000000", "0/1110", "011110"]).split("cut slope,").join("cut steep,")).buildTilemap("m"));
		Assert.equals("tilemap_cut", unknown, "a cut the tileset has not");
		function parseError(cut:String, fragment:String, ?pos:haxe.PosInfos) {
			final error = parseExpectingError(source('', cut));
			Assert.notNull(error, 'expected an error with "$fragment"', pos);
			if (error != null)
				Assert.stringContains(fragment, error, pos);
		}
		parseError('cut c { faceSW: "face" }', "cut c needs a corner's pieces");
		parseError('cut c { nw: "face" faceSW: "face" }', "faceSW: is the side under the sw corner, which the cut has not");
		parseError('cut c { sw: "face", "face" faceSW: "face" }', "faceSW: has 1 piece(s), sw: 2");
		parseError('cut c { nw: "face" swJoin: "face" }', "swJoin: is the sw corner in a staircase, which the cut has not");
		parseError('cut c { se: "face", "face" seJoin: "face" }', "seJoin: has 1 piece(s), se: 2");
		parseError('cut c { nw: "face", "face", "face" }', "a cut is 45° (one piece) or 2:1 (two)");
		parseError('cut c { up: "face" }', "unexpected cut property");
		final iso = parseExpectingError('
			#fp atlas2("$TILESET_PNG") { face: 296, 112, 8, 8 }
			#iso tileset { grid: isometric, 16, 8  atlas: "fp"  terrain grass { cells: "face" }  cut c { nw: "face" } }');
		Assert.notNull(iso);
		if (iso != null) Assert.stringContains("cuts are for the square grid", iso);
	}

	// ==================== Bridges between levels ====================

	static final BRIDGE_ATLAS = 'deck: 40, 0, 8, 8  deckL: 48, 0, 8, 8  deckR: 56, 0, 8, 8  legs: 64, 0, 8, 8
		deckV: 72, 0, 8, 8  deckT: 80, 0, 8, 8  deckB: 88, 0, 8, 8  wide: 96, 0, 8, 8, index: 0  wide: 104, 0, 8, 8, index: 1';
	static final BRIDGE_TILESET = 'bridge planks { ew: "deck" left: "deckL" right: "deckR" under: "legs" ns: "deckV" top: "deckT" bottom: "deckB"
			metadata { walk:bool => true } }
		bridge broad { ew: "wide" }';

	/** The plains with the bridges, a map of grass as wide as the rows with these levels (`=` a bridge of planks over level 0, `#` a broad one). **/
	static function bridgeSource(levels:Array<String>):String {
		final rows = [for (r in levels) '"$r"'].join(", ");
		final line = StringTools.lpad("", ".", levels[0].length);
		final terrain = [for (_ in levels) '"$line"'].join(", ");
		return source('#m tilemap { tileset: plains size: ' + levels[0].length + ', ' + levels.length + ' legend { ".": grass } terrain: [$terrain]
			levels { legend { "=": bridge planks, "#": bridge broad } rows: [$rows] } }', BRIDGE_TILESET, BRIDGE_ATLAS);
	}

	static function bridgeMap(levels:Array<String>):TileMap {
		final map = builderFromSource(bridgeSource(levels)).buildTilemap("m");
		map.redraw();
		return map;
	}

	/** `piecesDrawn` sorted: what was drawn, not in which order. **/
	static function sortedPieces(map:TileMap, names:Array<String>):Array<String> {
		final drawn = piecesDrawn(map, names);
		drawn.sort(Reflect.compare);
		return drawn;
	}

	static final RIVER = ["1100011", "11===11", "1100011", "0000000", "0000000"];

	@Test
	public function testABridgeRunningEastWestIsDrawnOverTheLowerCellsBetweenTwoCellsOfOneLevel() {
		// Two plateaus with a river between; the bridge on the river's cells in the middle row. Its
		// ends take their own pieces, its legs are drawn below it, and the river under it is still the
		// river's: level 0, the bridge's metadata over it.
		final map = bridgeMap(RIVER);
		Assert.same(["deck", "deckL", "deckR"], sortedPieces(map, ["deck", "deckL", "deckR"]), "the deck, its ends at its ends");
		Assert.same(["legs", "legs", "legs"], sortedPieces(map, ["legs"]), "under each of its cells, one cell down");
		final bridge = map.bridgeAt(3, 1);
		Assert.notNull(bridge);
		if (bridge != null) {
			Assert.equals("planks", bridge.name);
			Assert.equals(1, bridge.deck, "as high as the ground past its ends");
			Assert.equals(0, bridge.ground);
			Assert.equals("ew", bridge.runs);
			Assert.equals(2, bridge.from);
			Assert.equals(4, bridge.to);
		}
		Assert.isNull(map.bridgeAt(3, 2), "the cells its legs are drawn over are the river's");
		Assert.isNull(map.bridgeAt(1, 1), "and the ground it stands on is no bridge");
		Assert.equals(0, map.levelAt(3, 1), "a bridge cell's level is its ground's");
		Assert.isTrue(map.metadataAt(3, 1).getBoolOrDefault("walk", false), "the bridge's metadata");
		Assert.equals(1, map.metadataAt(3, 1).getIntOrDefault("cost", 0), "over its ground's");
		Assert.isFalse(map.metadataAt(3, 2).getBoolOrDefault("walk", false));
		Assert.equals(0, map.sideAt(3, 1), "no side on it");
	}

	@Test
	public function testTheRimIsOpenWhereABridgesDeckMeetsIt() {
		// A bridge's deck is flush with the ground at its ends: like a ramp it counts as its deck's
		// level for the rim (corner format), so each plateau's rim opens where the deck meets it; the
		// corners it shares with the plateau are drawn (under the deck), none round its own cells alone.
		final rim = autotilesWithMasksDrawn(bridgeMap(RIVER)).filter(a -> a.name == "rim");
		Assert.equals(1, rim.length);
		if (rim.length != 1)
			return;
		Assert.same(["1100011", "1111111", "1100011", "0000000", "0000000"], rowsOf(rim[0].grid), "the bridge's cells count as its deck's level");
		final where = rim[0].where;
		Assert.notNull(where);
		if (where != null) {
			Assert.equals(1, where[1][2], "the left plateau's rim, turning at the bridge's end");
			Assert.equals(1, where[2][2]);
			Assert.equals(0, where[1][3], "none over the bridge");
			Assert.equals(0, where[2][4]);
			Assert.equals(1, where[1][5], "the right plateau's rim, at its other end");
		}
	}

	@Test
	public function testAFaceEndingBesideABridgesDeckTakesItsInnerEnd() {
		// A bridge north-south down from a plateau: the plateau's face falls either side of it, and
		// each run ends behind the deck, which stands in front of its end as a raised cell's top would.
		final rows = ["1111111", "1111111", "000=000", "000=000", "1111111"];
		final terrain = [for (r in rows) '"' + StringTools.lpad("", ".", r.length) + '"'].join(", ");
		final src = source('#m tilemap { tileset: plains size: 7, 5 legend { ".": grass } terrain: [$terrain]
			levels { legend { "=": bridge planks } rows: [' + [for (r in rows) '"$r"'].join(", ") + '] } }',
			ENDS_RISE + ' ' + BRIDGE_TILESET, BRIDGE_ATLAS + ' ' + ENDS_ATLAS)
			.split('rise 1 { side: "face" left: "faceEnd" span: 2 metadata { wall:bool => true } }').join("");
		final map = builderFromSource(src).buildTilemap("m");
		map.redraw();
		Assert.same(["flower", "roof"], sortedPieces(map, ["roof", "flower"]), "the left run's right end innerRight (flower), the right run's left end innerLeft (roof)");
	}

	@Test
	public function testABridgeRunningNorthSouthTakesItsPiecesAndNoSideFallsOnIt() {
		// A bridge two cells wide from a plateau down to another: its top, middle and bottom pieces in
		// each column. The upper plateau's face falls on the river either side of it, not on it.
		final map = bridgeMap(["111111", "111111", "00==00", "00==00", "00==00", "111111", "111111"]);
		Assert.same(["deckB", "deckB", "deckT", "deckT", "deckV", "deckV"], sortedPieces(map, ["deckV", "deckT", "deckB"]));
		Assert.equals(0, map.sideAt(2, 2), "no face on the bridge");
		Assert.equals(0, map.sideAt(3, 3));
		Assert.equals(1, map.sideAt(1, 2), "beside it, the face");
		Assert.equals(1, map.sideAt(4, 3));
		final bridge = map.bridgeAt(2, 4);
		Assert.notNull(bridge);
		if (bridge != null) {
			Assert.equals("ns", bridge.runs);
			Assert.equals(2, bridge.from);
			Assert.equals(4, bridge.to);
			Assert.equals(1, bridge.deck);
		}
		Assert.same([], sortedPieces(map, ["deck", "deckL", "deckR", "legs"]), "none of an east-west bridge's pieces");
	}

	@Test
	public function testABridgeSeveralRowsWideTakesAFrameARow() {
		// Two rows of a broad bridge: the top row its piece's first frame, the second its second; a
		// third row would take the last.
		final map = bridgeMap(["110011", "11##11", "11##11", "11##11", "110011", "000000", "000000"]);
		final tiles:TileMapTiles = @:privateAccess map.tiles;
		final frames = tiles.frames("fp", "wide");
		final first = sortedPieces(map, ["wide"]).length;
		Assert.equals(2, first, "the first frame in the top row, the name's index 0");
		Assert.equals(2, frames.length);
		Assert.equals(4, framesDrawn(map, frames[1].tile), "the second frame in the rows below it");
	}

	/** How many times a tile was drawn on the ground. **/
	static function framesDrawn(map:TileMap, tile:h2d.Tile):Int {
		var n = 0;
		for (ci in 0...@:privateAccess map.chunks.length)
			for (drawnThing in drawnOf(map, ci)) {
				final group = Std.downcast(drawnThing, h2d.TileGroup);
				if (group == null || group.tile == null || group.tile.getTexture() != tile.getTexture())
					continue;
				final buffer:hxd.FloatBuffer = @:privateAccess group.content.tmp;
				var i = 0;
				while (i + 3 < buffer.length) {
					if (@:privateAccess Math.abs(tile.u - buffer[i + 2]) < 1e-6 && @:privateAccess Math.abs(tile.v - buffer[i + 3]) < 1e-6)
						n++;
					i += 32;
				}
			}
		return n;
	}

	@Test
	public function testABridgeStandsOnlyWhileItsEndsDo() {
		// The ground past an end lowered: the bridge stands on nothing there and is not drawn; raised
		// again, it is. A level set on a bridge cell takes the bridge away from it.
		final map = bridgeMap(RIVER);
		map.setLevel(1, 1, 0);
		map.redraw();
		Assert.isNull(map.bridgeAt(3, 1));
		Assert.same([], sortedPieces(map, ["deck", "deckL", "deckR", "legs"]), "nothing of it drawn");
		map.setLevel(1, 1, 1);
		map.redraw();
		Assert.notNull(map.bridgeAt(3, 1));
		Assert.same(["deck", "deckL", "deckR"], sortedPieces(map, ["deck", "deckL", "deckR"]), "drawn again");
		map.setLevel(3, 1, 0);
		map.redraw();
		Assert.isNull(map.bridgeAt(2, 1), "a level on its middle cell breaks it");
		Assert.isFalse(map.metadataAt(2, 1).getBoolOrDefault("walk", false));
	}

	@Test
	public function testABoatPassesUnderABridgeAndAWalkerOnItsDeckIsDrawnOverIt() {
		// The bridge is drawn among the actors, sorted at the bottom of all it draws (its deck on row 1,
		// its legs on row 2: 8 px cells, so at 23.5). A boat on the river under its deck or among its
		// legs is drawn before it, hidden by it; an actor the game says stands at the deck's level, its
		// feet on the deck, is drawn after it.
		final map = bridgeMap(RIVER);
		final bridgeObjects = [for (c in @:privateAccess map.chunks) for (o in c.objects) if (o.parent == map.actors) o];
		Assert.equals(1, bridgeObjects.length, "one bridge, one object among the actors");
		if (bridgeObjects.length != 1)
			return;
		final bridge = bridgeObjects[0];
		Assert.floatEquals(23.5, bridge.y, "sorted at the bottom of its legs");
		final underDeck = new h2d.Object();
		underDeck.setPosition(28, 14);
		final amongLegs = new h2d.Object();
		amongLegs.setPosition(20, 20);
		final walker = new h2d.Object();
		walker.setPosition(28, 12);
		final below = new h2d.Object();
		below.setPosition(36, 30);
		for (a in [walker, below, underDeck, amongLegs])
			map.addActor(a);
		map.setActorLevel(walker, 1);
		Assert.equals(1, map.actorLevel(walker));
		@:privateAccess map.step(0);
		final at = (o:h2d.Object) -> map.actors.getChildIndex(o);
		Assert.isTrue(at(underDeck) < at(bridge), "a boat under the deck is drawn before the bridge");
		Assert.isTrue(at(amongLegs) < at(bridge), "a boat among the legs is drawn before the bridge");
		Assert.isTrue(at(walker) > at(bridge), "a walker on the deck is drawn over it");
		Assert.isTrue(at(below) > at(bridge), "what is below the bridge is drawn over it");
		Assert.isTrue(at(walker) < at(below), "the walker still sorts by the bridge's line, not past what is below it");

		// with no level, or a lower one, the walker sorts by its feet: under the bridge
		map.setActorLevel(walker, 0);
		@:privateAccess map.step(0);
		Assert.isTrue(at(walker) < at(bridge), "a level lower than the deck passes under");
		map.setActorLevel(walker, null);
		Assert.isNull(map.actorLevel(walker));
		@:privateAccess map.step(0);
		Assert.isTrue(at(walker) < at(bridge), "no level passes under");

		// a level given, then the actor taken away: forgotten
		map.setActorLevel(walker, 1);
		map.removeActor(walker);
		Assert.isNull(map.actorLevel(walker));
		Assert.equals(0, @:privateAccess map.actorLevelCount);
	}

	@Test
	public function testABridgeMustStandBetweenTwoCellsOfOneHigherLevel() {
		function codeOf(levels:Array<String>):Null<BuilderError>
			return builderErrorOf(() -> builderFromSource(bridgeSource(levels)).buildTilemap("m"));
		final uneven = codeOf(["1==2", "1002"]);
		Assert.equals("tilemap_bridge", uneven?.code, "its ends at two levels");
		Assert.stringContains("is not between two cells of one higher level", uneven?.message ?? "");
		Assert.equals("tilemap_bridge", codeOf(["==11", "0011"])?.code, "an end at the map's edge");
		Assert.equals("tilemap_bridge", codeOf(["1==0", "1000"])?.code, "an end on lower ground");
		final noWay = codeOf(["0110", "0##0", "0110"]);
		Assert.equals("tilemap_bridge", noWay?.code, "running a way the bridge has no pieces for");
		Assert.stringContains("runs north-south, and bridge broad has no ns: piece", noWay?.message ?? "");
		final unknown = builderErrorOf(() -> builderFromSource(bridgeSource(RIVER).split("bridge planks,").join("bridge rope,")).buildTilemap("m"));
		Assert.equals("tilemap_bridge", unknown?.code, "a bridge the tileset has not");
		Assert.isNull(codeOf(RIVER), "the river's bridge stands");
		function parseError(bridge:String, fragment:String, ?pos:haxe.PosInfos) {
			final error = parseExpectingError(source('', bridge));
			Assert.notNull(error, 'expected an error with "$fragment"', pos);
			if (error != null)
				Assert.stringContains(fragment, error, pos);
		}
		parseError('bridge b { left: "face" }', "bridge b needs ew:");
		parseError('bridge b { ns: "face" left: "face" }', "left: is a piece of a bridge running east-west; give ew: too");
		parseError('bridge b { ew: "face" top: "face" }', "top: is a piece of a bridge running north-south; give ns: too");
		parseError('bridge b { ew: "face" underLeft: "face" }', "underLeft: is an end of under:");
		parseError('bridge b { ew: "face" span: 2 }', "span: is how many cells under: is drawn over");
		parseError('bridge b { ew: "face" span: 0 under: "face" }', "span: is 1 cell or more");
		parseError('bridge b { ew: "face" deck: "face" }', "unexpected bridge property");
		final iso = parseExpectingError('
			#fp atlas2("$TILESET_PNG") { face: 296, 112, 8, 8 }
			#iso tileset { grid: isometric, 16, 8  atlas: "fp"  terrain grass { cells: "face" }  bridge b { ew: "face" } }');
		Assert.notNull(iso);
		if (iso != null) Assert.stringContains("bridges are for the square grid", iso);
	}

	// ==================== A fence on the corners between cells ====================

	static final FENCE_AUTOTILE = '#fence16 autotile { format: connect16 tileSize: 8 demo: #886644, #664422 }';

	/** A 4x3 map of grass with a layer on its corners (5x4 of them), `rows` its rows. **/
	static function fenceMap(rows:String, ?layerExtra:String = ""):String {
		return FENCE_AUTOTILE + ' #m tilemap { tileset: plains size: 4, 3 legend { ".": grass } terrain: ["....", "....", "...."]
			layer fences { on: corners $layerExtra legend { "+": fence } rows: $rows } }';
	}

	/**
		The autotile pieces a map asks for as it is drawn again, `x,y:index` each, sorted: the corner or
		cell and the connect16 index (N 1, E 2, S 4, W 8). `chunkSize` the map is drawn in.
	**/
	static function autotilePiecesAsked(map:TileMap, ?chunkSize:Int):Array<String> {
		final asked:Array<String> = [];
		final tiles:TileMapTiles = @:privateAccess map.tiles;
		final tileAt = tiles.autotileTile;
		var drawing = false;
		map.setSource(map.def, map.tileset, {
			autotile: tiles.autotile,
			autotileTile: (name, index, x, y) -> {
				if (drawing)
					asked.push('$x,$y:$index');
				return tileAt != null ? tileAt(name, index, x, y) : null;
			},
			autotileFormat: tiles.autotileFormat,
			frames: tiles.frames,
			metadata: tiles.metadata,
		});
		if (chunkSize != null)
			map.setChunkSize(chunkSize);
		drawing = true;
		map.redraw();
		asked.sort(Reflect.compare);
		return asked;
	}

	@Test
	public function testAFenceOnCornersJoinsEachPostToThePostsBesideIt() {
		final rows = '["+++  ", "+    ", "+   +", "    +"]';
		final expected = ["0,0:6", "0,1:5", "0,2:1", "1,0:10", "2,0:8", "4,2:4", "4,3:1"];
		for (size in [32, 1, 2, 3]) {
			final map = builderFromSource(source(fenceMap(rows, 'draw: under'), 'cell fence { autotile: fence16 }')).buildTilemap("m");
			Assert.same(expected, autotilePiecesAsked(map, size),
				'in chunks of $size: a corner, its piece joined to each side with a post (N 1, E 2, S 4, W 8), every post once');
		}
		final map = builderFromSource(source(fenceMap(rows), 'cell fence { autotile: fence16 }')).buildTilemap("m");
		Assert.equals("fence", map.cornerCellAt("fences", 4, 3), "the corner at the map's bottom right");
		Assert.isNull(map.cornerCellAt("fences", 3, 3));
		Assert.isNull(map.cornerCellAt("fences", 5, 0), "outside the map's corners");
		Assert.isNull(map.cellAt("fences", 0, 0), "a layer on corners covers no cell");
	}

	@Test
	public function testAFencesPieceIsCentredOnItsCorner() {
		final map = builderFromSource(source(fenceMap('["+    ", "     ", "     ", "     "]'), 'cell fence { autotile: fence16 }')).buildTilemap("m");
		map.redraw();
		// the lone post's 8x8 piece, over the corner at 0, 0: from -4, -4
		var found = false;
		for (thing in groundOf(map, 0)) {
			final group = Std.downcast(thing, h2d.TileGroup);
			if (group == null)
				continue;
			final buffer:hxd.FloatBuffer = @:privateAccess group.content.tmp;
			if (buffer == null || buffer.length < 2)
				continue;
			for (i in 0...Std.int(buffer.length / 32))
				if (buffer[i * 32] == -4 && buffer[i * 32 + 1] == -4)
					found = true;
		}
		Assert.isTrue(found, "a vertex of a tile at -4, -4");
	}

	@Test
	public function testSetCornerCellDrawsItsPostAndThoseBesideItAgain() {
		final map = builderFromSource(source(fenceMap('["+ +  ", "     ", "     ", "     "]'), 'cell fence { autotile: fence16 }')).buildTilemap("m");
		Assert.same(["0,0:0", "2,0:0"], autotilePiecesAsked(map), "two lone posts");
		map.setCornerCell("fences", 1, 0, "+");
		Assert.equals("fence", map.cornerCellAt("fences", 1, 0));
		Assert.same(["0,0:2", "1,0:10", "2,0:8"], autotilePiecesAsked(map), "joined into one run");
		map.setCornerCell("fences", 1, 0, " ");
		Assert.isNull(map.cornerCellAt("fences", 1, 0));
		Assert.equals("tilemap_outside", builderErrorCode(() -> map.setCornerCell("fences", 5, 0, "+")), "corners go 0 to the width");
		Assert.equals("tilemap_legend", builderErrorCode(() -> map.setCornerCell("fences", 0, 0, "#")));
		Assert.equals("tilemap_layer", builderErrorCode(() -> map.setCell("fences", 0, 0, "+")), "a layer on corners is changed by setCornerCell");
		Assert.equals("tilemap_layer", builderErrorCode(() -> map.setCornerCell("nothing", 0, 0, "+")));
	}

	@Test
	public function testACellDrawnByAnAutotileOnCellsJoinsTheSameCellBesideIt() {
		final map = builderFromSource(source(FENCE_AUTOTILE + ' #m tilemap { tileset: plains size: 3, 3 legend { ".": grass } terrain: ["...", "...", "..."]
			layer hedge { legend { "h": hedge, "f": flower } rows: ["hh ", "h f", "   "] } }', 'cell hedge { autotile: fence16 }')).buildTilemap("m");
		Assert.same(["0,0:6", "0,1:1", "1,0:8"], autotilePiecesAsked(map), "N 1, E 2, S 4, W 8 by the same cell; the flower is not a hedge");
		Assert.equals("hedge", map.cellAt("hedge", 0, 1), "on cells it is a cell as any other");
		map.setCell("hedge", 1, 1, "h");
		Assert.same(["0,0:6", "0,1:3", "1,0:12", "1,1:9"], autotilePiecesAsked(map), "the hedges beside a new one are joined to it");
	}

	@Test
	public function testACornersLayerAndAnAutotileCellsErrors() {
		final shortRows = parseExpectingError(source(fenceMap('["+++  ", "+    ", "+   +"]'), 'cell fence { autotile: fence16 }'));
		Assert.notNull(shortRows);
		if (shortRows != null) Assert.stringContains("so 4 (its corners, one more than its cells)", shortRows);
		final narrow = parseExpectingError(source(fenceMap('["++++", "+   ", "+   ", "    "]'), 'cell fence { autotile: fence16 }'));
		Assert.notNull(narrow);
		if (narrow != null) Assert.stringContains("so 5 (its corners", narrow);
		final on = parseExpectingError(source(fenceMap('["+    ", "     ", "     ", "     "]', 'on: edges'), ''));
		Assert.notNull(on);
		if (on != null) Assert.stringContains("on: is cells", on);
		final side = parseExpectingError(source(fenceMap('["+    ", "     ", "     ", "     "]', 'draw: side'), ''));
		Assert.notNull(side);
		if (side != null) Assert.stringContains("not in place of a side", side);
		for (bad in ['size: 2, 1', 'fps: 4', 'draw: side', 'countsAs: grass']) {
			final e = parseExpectingError(source('', 'cell fence { autotile: fence16 $bad }'));
			Assert.notNull(e, bad);
			if (e != null) Assert.stringContains("autotile:", e);
		}
		// a cell on corners is drawn by an autotile, a connect16 one
		Assert.equals("tilemap_cell_autotile", builderErrorCode(() -> builderFromSource(source(fenceMap('["+    ", "     ", "     ", "     "]'), 'cell fence { }'))
			.buildTilemap("m")), "a cell drawn by frames of its name, on corners");
		Assert.equals("tilemap_cell_autotile", builderErrorCode(() -> builderFromSource(source(fenceMap('["+    ", "     ", "     ", "     "]'), 'cell fence { autotile: dirt }'))
			.buildTilemap("m")), "a corner autotile, not connect16");
		Assert.equals("missing_ref", builderErrorCode(() -> builderFromSource(source(fenceMap('["+    ", "     ", "     ", "     "]'), 'cell fence { autotile: nothing }'))
			.buildTilemap("m")), "an autotile the file has not");
	}

	@Test
	public function testCornerPiecesAreForTheSquareGridAndInTheSheet() {
		final missing = builderErrorCode(() -> builderFromSource(source('#m tilemap { tileset: plains size: 3, 3 legend { ".": grass } terrain: ["...", "...", "..."] levels: ["000", "020", "000"] }',
			'rise 2 { side: "face" span: 1 outerLeft: "nothing" }')).buildTilemap("m"));
		Assert.equals("tilemap_missing_cell", missing);
		final iso = parseExpectingError('
			#fp atlas2("$TILESET_PNG") { face: 296, 112, 8, 8 }
			#iso tileset { grid: isometric, 16, 8  atlas: "fp"  terrain grass { cells: "face" }  rise 1 { side: "face" outerLeft: "face" } }');
		Assert.notNull(iso);
		if (iso != null) Assert.stringContains("are for the square grid", iso);
		final twice = parseExpectingError(source('', 'rise 2 { side: "face" span: 1 innerLeft: "roof" innerLeft: "roof" }'));
		Assert.notNull(twice);
		if (twice != null) Assert.stringContains("innerLeft: is given twice", twice);
	}

	@Test
	public function testTheGroundNeedsNoRiseTowardASideOnlyAPlatformDrawsSidesToward() {
		// The canopy has a side toward the left; the ground's rises face down only. The ground's raised
		// cells, with a lower cell to their left, are drawn with no side there, as they are where no rise
		// of the tileset faces that way; the canopy's own rule is the same (a platform with no rise
		// toward a side is drawn without one)
		final src = '
			#top autotile { format: blob47 tileSize: 8 demo: #224422, #446644 }
			#m tilemap {
				tileset: plains
				size: 7, 4
				legend { ".": grass }
				terrain: [".......", ".......", ".......", "......."]
				levels { legend { "c": 1 canopy } rows: ["0000000", "0110cc0", "0000000", "0000000"] }
			}';
		final tiles = source(src, 'platform canopy { edge: top  rise 1 { side: "roof" span: 1 toward: left } }');
		Assert.isNull(builderErrorCode(() -> builderFromSource(tiles).buildTilemap("m")), "the ground's levels need no rise toward the left");
		final map = builderFromSource(tiles).buildTilemap("m");
		map.redraw();
		Assert.equals(0, map.sideAt(0, 1), "no side left of the ground's raised cells");
		Assert.equals(1, map.sideAt(1, 2), "the ground's own side below them");
		// a rise of the ground's own toward the left is still needed for every rise that way
		Assert.equals("tilemap_rise", builderErrorCode(() -> builderFromSource(source(src,
			'platform canopy { edge: top  rise 1 { side: "roof" span: 1 toward: left } }  rise 2 { side: "face" span: 1 toward: left }'))
			.buildTilemap("m")), "the ground faces left for a rise of 2, and has none for 1");
	}

	@Test
	public function testAPlatformIsDrawnOverTheGroundWithItsOwnSides() {
		final src = '
			#top autotile { format: blob47 tileSize: 8 demo: #224422, #446644 }
			#m tilemap {
				tileset: plains
				size: 5, 6
				legend { ".": grass }
				terrain: [".....", ".....", ".....", ".....", ".....", "....."]
				levels { legend { "c": 1 canopy } rows: ["00000", "0ccc0", "0ccc0", "00000", "00000", "00000"] }
			}';
		final map = builderFromSource(source(src, 'platform canopy { edge: top  rise 1 { side: "roof" span: 1 } }')).buildTilemap("m");
		Assert.equals("canopy", map.platformAt(2, 1));
		Assert.isNull(map.platformAt(0, 0));
		Assert.equals(1, map.levelAt(2, 1));
		Assert.equals("grass", map.terrainAt(2, 1), "the ground under it is the map's");
		final drawn = autotilesDrawn(map);
		final tops = drawn.filter(a -> a.name == "top");
		Assert.equals(1, tops.length);
		Assert.equals(6, positionsSet(tops[0].where), "its top is drawn over all of it, inside and rim: every one of its 3 by 2 cells (a cell-format autotile)");
		Assert.equals(0, drawn.filter(a -> a.name == "rim").length, "the ground's edge is not its outline");
		Assert.equals(1, map.sideAt(2, 3), "its own side, one cell long");
		Assert.equals(0, map.sideAt(2, 4), "not the ground's, two cells long");
		Assert.same({c: "canopy"}, map.describe().levelPlatforms);

		// A platform with no side that way is drawn without one, not with the ground's
		final bare = builderFromSource(source(src, 'platform canopy { edge: top }')).buildTilemap("m");
		Assert.equals(0, bare.sideAt(2, 3));

		Assert.equals("tilemap_platform", builderErrorCode(() -> builderFromSource(source(src)).buildTilemap("m")),
			"the map names a platform the tileset has not");
		final empty = parseExpectingError(source(src, 'platform canopy { }'));
		Assert.notNull(empty);
		if (empty != null) Assert.stringContains("platform canopy needs edge:", empty);
		final terrained = parseExpectingError(source(src, 'platform canopy { edge: top  rise 1 dirt { side: "roof" span: 1 } }'));
		Assert.notNull(terrained);
		if (terrained != null) Assert.stringContains("a platform\'s rise is its own", terrained);
	}

	@Test
	public function testMetadataTypes() {
		final map = build('#m tilemap { tileset: plains size: 3, 1 legend { ".": grass, "d": dirt, "~": water } terrain: [".d~"] }');
		Assert.equals(3.5, map.metadataAt(2, 0).getFloatOrDefault("cost", 0));
		Assert.isTrue(map.metadataAt(2, 0).getBoolOrDefault("swim", false));
		Assert.equals("muddy", map.metadataAt(1, 0).getStringOrDefault("look", ""));
		Assert.equals("2", map.metadataAt(1, 0).getStringOrDefault("cost", ""), "a number read as a string");
		Assert.equals("nothing", map.metadataAt(0, 0).getStringOrDefault("look", "nothing"));
		Assert.equals(2, map.metadataAt(1, 0).getIntOrDefault("cost", 0));
		Assert.isFalse(map.metadataAt(9, 9).has("cost"), "outside the map");
	}

	// ===== Layers, decor, actors =====

	@Test
	public function testLayersAreDrawnWhereTheySay() {
		final map = build('#m tilemap {
			tileset: plains
			size: 3, 1
			legend { ".": grass }
			terrain: ["..."]
			layer deco { legend { "f": flower, "r": roof } rows: ["fr "] }
			layer glow { draw: top legend { "f": flower } rows: ["  f"] }
		}');
		Assert.equals("flower", map.cellAt("deco", 0, 0));
		Assert.isNull(map.cellAt("deco", 2, 0), "a space is no cell");
		final over:h2d.Object = @:privateAccess map.overLayer;
		final top:h2d.Object = @:privateAccess map.topLayer;
		Assert.equals(1, drawnIn(over), "the roof, whose cell says draw: over, above the actors");
		Assert.equals(1, drawnIn(top), "the glow layer, draw: top");
		Assert.isTrue(map.getChildIndex(top) > map.getChildIndex(map.actors), "top above the actors");
	}

	/** Where an object is drawn on the map: its position through every parent up to the map. **/
	static function placeOnMap(o:h2d.Object, map:TileMap):{x:Float, y:Float} {
		var x = 0.0;
		var y = 0.0;
		var at = o;
		while (at != null && at != map) {
			x += at.x;
			y += at.y;
			at = at.parent;
		}
		return {x: x, y: y};
	}

	@Test
	public function testARepeatInTheDecorPlacesEveryCopyWhereItSays() {
		final map = build("#m tilemap {
			tileset: plains
			size: 4, 4
			legend { \".\": grass }
			terrain: [\"....\", \"....\", \"....\", \"....\"]
			decor {
				repeatable($i, range(0, 3)) {
					bitmap(generated(color(4, 8, #CC3333))): 10 + $i * 8, 20 + $i * 2
				}
			}
		}");
		final bitmaps:Array<h2d.Bitmap> = [];
		function collect(o:h2d.Object) {
			final b = Std.downcast(o, h2d.Bitmap);
			if (b != null)
				bitmaps.push(b);
			for (c in o)
				collect(c);
		}
		collect(map.actors);
		Assert.equals(3, bitmaps.length, "a bitmap for each copy");
		final places = [for (b in bitmaps) placeOnMap(b, map)];
		places.sort((a, b) -> Std.int(a.x - b.x));
		Assert.equals("10,20 18,22 26,24", [for (p in places) p.x + "," + p.y].join(" "), "each copy where its line says");
		Assert.equals(3, map.actors.numChildren, "each copy is an actor of its own, sorted by its own feet");
	}

	@Test
	public function testDecorAndActorsAreSortedByTheirFeet() {
		final map = build('#m tilemap {
			tileset: plains
			size: 4, 4
			legend { ".": grass }
			terrain: ["....", "....", "....", "...."]
			decor { bitmap(generated(color(4, 8, #CC3333))): 10, 20 }
		}');
		Assert.equals(1, map.actors.numChildren, "the decor is among the actors");
		final a = new h2d.Object();
		a.y = 30;
		final b = new h2d.Object();
		b.y = 5;
		map.addActor(a);
		map.addActor(b);
		@:privateAccess map.step(0);
		Assert.equals(0, map.actors.getChildIndex(b), "the one further up is drawn first");
		Assert.isTrue(map.actors.getChildIndex(a) > map.actors.getChildIndex(b));
		b.y = 40;
		@:privateAccess map.step(0);
		Assert.isTrue(map.actors.getChildIndex(b) > map.actors.getChildIndex(a), "passing each other swaps them");

		map.sortActors = false;
		b.y = 0;
		@:privateAccess map.step(0);
		Assert.isTrue(map.actors.getChildIndex(b) > map.actors.getChildIndex(a), "not sorted: the order stays as it was");
	}

	@Test
	public function testMarksAndTheShapeTheDevBridgeIsGiven() {
		final map = build('#m tilemap {
			tileset: plains
			size: 4, 3
			legend { ".": grass, "d": dirt }
			terrain: ["....", ".dd.", "...."]
			marks { spawn: 0, 0  exit: 1, 1, 3, 2 }
		}');
		Assert.equals(3, map.mark("exit").w);
		Assert.isNull(map.mark("spawn").w, "a point");
		final d:Dynamic = map.describe();
		Assert.equals("m", d.name);
		Assert.same(["....", ".dd.", "...."], d.terrain);
		Assert.equals(2, (d.marks : Array<Dynamic>).length);
	}

	// ===== Changes while running, and a reload =====

	@Test
	public function testChangesRedrawAndLeaveTheFileAlone() {
		final builder = builderFromSource(source('#m tilemap { tileset: plains size: 3, 3 legend { ".": grass, "d": dirt } terrain: ["...", "...", "..."] }'));
		final map = builder.buildTilemap("m");
		map.setTerrain(1, 1, "d");
		Assert.equals("dirt", map.terrainAt(1, 1));
		map.setLevel(1, 0, 1);
		Assert.equals(1, map.levelAt(1, 0));
		Assert.equals(1, map.sideAt(1, 1), "a level painted higher grows a side");
		Assert.raises(() -> map.setTerrain(0, 0, "x"));
		final fresh = builder.buildTilemap("m");
		Assert.equals("grass", fresh.terrainAt(1, 1), "the parse is untouched: a new map is as written");
	}

	@Test
	public function testAReloadRedrawsAndKeepsTheActors() {
		final map = build('#m tilemap { tileset: plains size: 2, 1 legend { ".": grass, "d": dirt } terrain: [".."] }');
		final actor = new h2d.Object();
		map.addActor(actor);
		final newer = builderFromSource(source('#m tilemap { tileset: plains size: 2, 1 legend { ".": grass, "d": dirt } terrain: ["d."] }'));
		TileMap.showing.push(map);
		TileMap.builderReplaced(map.sourceName, newer.refreshTilemap);
		TileMap.showing.remove(map);
		Assert.equals("dirt", map.terrainAt(0, 0), "the new rows");
		Assert.isTrue(actor.parent == map.actors, "the actor stays");
	}

	@Test
	public function testSetLevelRaisesTheGroundNotAPlatform() {
		final map = builderFromSource(source('
			#top autotile { format: blob47 tileSize: 8 demo: #224422, #446644 }
			#m tilemap {
				tileset: plains
				size: 3, 1
				legend { ".": grass }
				terrain: ["..."]
				levels { legend { "c": 1 canopy, "R": 12 canopy } rows: ["0c0"] }
			}', 'platform canopy { edge: top  rise 1 { side: "roof" span: 1 } }')).buildTilemap("m");
		map.setLevel(0, 0, 1);
		Assert.equals(1, map.levelAt(0, 0));
		Assert.isNull(map.platformAt(0, 0), "the ground raised, not a canopy");
		Assert.equals("1c0", map.def.levels[0], "a digit, though the legend has a platform at that level");
		Assert.equals("canopy", map.platformAt(1, 0), "the canopy there stays");
		Assert.equals("tilemap_level", builderErrorCode(() -> map.setLevel(2, 0, 12)), "a platform's character does not stand for the ground at that level");
	}

	@Test
	public function testAChangeOutsideTheMapIsAnError() {
		final map = build('#m tilemap {
			tileset: plains
			size: 3, 2
			legend { ".": grass, "d": dirt }
			terrain: ["...", "..."]
			layer deco { legend { "s": stairs } rows: ["   ", "   "] }
		}');
		Assert.equals("tilemap_outside", builderErrorCode(() -> map.setTerrain(0, 2, "d")));
		Assert.equals("tilemap_outside", builderErrorCode(() -> map.setTerrain(3, 0, "d")));
		Assert.equals("tilemap_outside", builderErrorCode(() -> map.setTerrain(-1, 0, "d")));
		Assert.equals("tilemap_outside", builderErrorCode(() -> map.setLevel(0, 2, 1)));
		Assert.equals("tilemap_outside", builderErrorCode(() -> map.setCell("deco", 3, 0, "s")));
		Assert.equals("...", map.def.terrain[0], "nothing written");
		Assert.equals("tilemap_legend", builderErrorCode(() -> map.setTerrain(0, 0, "x")));
		Assert.equals("tilemap_legend", builderErrorCode(() -> map.setCell("deco", 0, 0, "x")));
		Assert.equals("tilemap_layer", builderErrorCode(() -> map.setCell("none", 0, 0, "s")));
		Assert.equals("grass", map.terrainAt(0, 0), "the map is as it was");
	}

	@Test
	public function testSeveralChangesAreDrawnOnce() {
		final map = build('#m tilemap { tileset: plains size: 3, 3 legend { ".": grass, "d": dirt } terrain: ["...", "...", "..."] }');
		final drawn = groundGroup(map, 0);
		map.setTerrain(0, 0, "d");
		map.setTerrain(1, 0, "d");
		map.setLevel(2, 0, 1);
		Assert.isTrue(drawn == groundGroup(map, 0), "not drawn again for each change");
		Assert.equals("dirt", map.terrainAt(1, 0), "the rows say what is where at once");
		Assert.isTrue(drawn == groundGroup(map, 0), "and reading them draws nothing");
		Assert.equals(1, map.sideAt(2, 1), "asked what a cell is, the map works it out: the side of the level raised");
		Assert.equals(2, map.metadataAt(1, 0).getIntOrDefault("cost", 0), "the dirt's metadata");
		Assert.isTrue(drawn == groundGroup(map, 0), "without drawing anything");
		map.redraw();
		Assert.isFalse(drawn == groundGroup(map, 0), "drawn again once, for every change");
		final again = groundGroup(map, 0);
		Assert.equals(1, map.sideAt(2, 1), "the same side");
		Assert.isTrue(again == groundGroup(map, 0), "and not drawn again while nothing changes");
	}

	@Test
	public function testARefreshFromTheSameParseLeavesTheMapAlone() {
		final builder = builderFromSource(source('#m tilemap { tileset: plains size: 2, 1 legend { ".": grass, "d": dirt } terrain: [".."] }'));
		final map = builder.buildTilemap("m");
		map.setTerrain(0, 0, "d");
		builder.refreshTilemap(map);
		Assert.equals("dirt", map.terrainAt(0, 0), "the file has not changed: nothing to read again");
	}

	// ===== The builder's checks =====

	@Test
	public function testNamesTheTilesetHasNotAreErrors() {
		Assert.equals("tilemap_terrain",
			builderErrorCode(() -> build('#m tilemap { tileset: plains size: 1, 1 legend { ".": lava } terrain: ["."] }')));
		Assert.equals("tilemap_missing_cell",
			builderErrorCode(() -> build('#m tilemap { tileset: plains size: 1, 1 legend { ".": grass } terrain: ["."] layer x { legend { "a": nope } rows: ["a"] } }')));
		Assert.equals("tilemap_sheet",
			builderErrorCode(() -> build('#m tilemap { tileset: plains size: 1, 1 legend { ".": grass } terrain: ["."] layer x { sheet: "nosheet" legend { "a": grass } rows: ["a"] } }')),
			"a layer's own sheet is loaded, and one that cannot be is said so, not taken for a missing cell");
		try {
			build('#m tilemap { tileset: plains size: 1, 1 legend { ".": grass } terrain: ["."] layer x { sheet: "nosheet" legend { "a": grass } rows: ["a"] } }');
			Assert.fail("a sheet that cannot be loaded");
		} catch (e:BuilderError) {
			Assert.stringContains("sheet nosheet cannot be loaded", e.toString());
		}
		Assert.equals("missing_ref", builderErrorCode(() -> build('#m tilemap { tileset: nowhere size: 1, 1 legend { ".": grass } terrain: ["."] }')));
	}

	// ===== Levels beyond nine =====

	@Test
	public function testLevelsBeyondNineHaveALegend() {
		// a tileset without rises, so any difference between levels is allowed
		final map = builderFromSource(source('
			#flat tileset { tileSize: 8 atlas: "fp" terrain g { cells: "grass" } }
			#m tilemap {
				tileset: flat
				size: 3, 2
				legend { ".": g }
				terrain: ["...", "..."]
				levels { legend { "A": 10, "B": 12 } rows: ["0AB", "900"] }
			}
		')).buildTilemap("m");
		Assert.equals(10, map.levelAt(1, 0));
		Assert.equals(12, map.levelAt(2, 0));
		Assert.equals(9, map.levelAt(0, 1), "a digit is itself");
		map.setLevel(0, 0, 12);
		Assert.equals(12, map.levelAt(0, 0));
		Assert.equals("BAB", map.def.levels[0], "set through the legend's character");
		map.setLevel(0, 0, 3);
		Assert.equals("3AB", map.def.levels[0], "a digit stays a digit");
		Assert.raises(() -> map.setLevel(0, 0, 11)); // no character stands for 11
		final d:Dynamic = map.describe();
		Assert.equals(10, Reflect.field(d.levelLegend, "A"));
	}

	@Test
	public function testLevelsLegendErrors() {
		final ts = '#t tileset { tileSize: 8 atlas: "fp" terrain g { cells: "grass" } }\n';
		final head = ts + '#m tilemap { tileset: t size: 2, 1 legend { ".": g } terrain: [".."] ';
		Assert.stringContains("is not a level", parseExpectingError(head + 'levels: ["0A"] }'));
		Assert.stringContains("a digit is its own level", parseExpectingError(head + 'levels { legend { "5": 1 } rows: ["00"] } }'));
		Assert.stringContains("a level is 0 or more", parseExpectingError(head + 'levels { legend { "A": -1 } rows: ["00"] } }'));
		Assert.stringContains("in the levels legend twice", parseExpectingError(head + 'levels { legend { "A": 1, "A": 2 } rows: ["00"] } }'));
		Assert.stringContains("unexpected levels property", parseExpectingError(head + 'levels { rows: ["00"] draw: top } }'));
		// a rise beyond nine is a rise like any other
		final steep = ts.split("terrain g { cells: \"grass\" }").join('edge: rim terrain g { cells: "grass" } rise 10 { side: "face" span: 1 }');
		final map = builderFromSource(source(steep + '#m tilemap { tileset: t size: 1, 2 legend { ".": g } terrain: [".", "."] levels { legend { "A": 10 } rows: ["A", "0"] } }')).buildTilemap("m");
		Assert.equals(10, map.sideAt(0, 1), "a side of the rise of ten below the cell");
	}

	// ===== Transitions between two terrains =====

	static final SHORES = '
		#shore autotile { format: corner tileSize: 8 demo: #FFFF00, #FFFF00 }
		#shoreB autotile { format: corner tileSize: 8 demo: #FFFF00, #FFFF00 }
	';

	@Test
	public function testATransitionIsDrawnWhereTheTwoTerrainsMeetAndNothingElse() {
		// water (two frames) with a transition from grass: its shore is drawn over its own autotile
		// at the corners whose cells are some water (or a terrain above it) and otherwise grass only
		final map = builderFromSource(source(SHORES
			+ '#m tilemap { tileset: plains size: 4, 3 legend { ".": grass, "d": dirt, "~": water } terrain: ["....", ".~~d", "...."] }',
			'transition grass, water { autotile: shore, shoreB }')).buildTilemap("m");
		final drawn = autotilesDrawn(map);
		Assert.same(["dirt", "water", "shore", "waterB", "shoreB"], [for (a in drawn) a.name], "own first, then the transition, a frame each");
		final where = drawn[2].where;
		Assert.notNull(where, "the shore is drawn at some positions only");
		Assert.equals(6, positionsSet(drawn[1].where), "the terrain's own at every corner around its two cells: 3 by 2");
		// corners are 5 x 4; corner (cx, cy) is the top-left of cell (cx, cy)
		Assert.equals(1, where[1][1], "grass and the first water cell");
		Assert.equals(1, where[1][2], "grass above two water cells");
		Assert.equals(1, where[2][1], "grass below the first water cell");
		Assert.equals(1, where[2][2], "grass below two water cells");
		Assert.equals(0, where[1][3], "dirt is below water in the tileset, so a corner with dirt is not grass alone");
		Assert.equals(0, where[1][4], "dirt against grass and the map's edge: no water at all");
		Assert.equals(0, where[0][0], "all grass");
		var count = 0;
		for (row in where)
			for (v in row)
				count += v;
		Assert.equals(4, count, "the four corners where the water meets grass only");
	}

	@Test
	public function testATransitionFromNoneIsTheMapsEdge() {
		// a cell-format autotile: positions are cells. The water cell is alone on the map, so every
		// neighbour is the edge: the transition from none draws it
		final map = builderFromSource(source('
			#rim13 autotile { format: cross tileSize: 8 demo: #FFFF00, #FFFF00 }
			#rim13B autotile { format: cross tileSize: 8 demo: #FFFF00, #FFFF00 }
			#m tilemap { tileset: plains size: 2, 1 legend { ".": grass, "~": water } terrain: ["~~"] }
		', 'transition none, water { autotile: rim13, rim13B }')).buildTilemap("m");
		final shore = autotilesDrawn(map).filter(a -> a.name == "rim13");
		Assert.equals(1, shore.length);
		Assert.same([[1, 1]], shore[0].where, "both water cells touch only the edge");
		final mixed = builderFromSource(source('
			#rim13 autotile { format: cross tileSize: 8 demo: #FFFF00, #FFFF00 }
			#rim13B autotile { format: cross tileSize: 8 demo: #FFFF00, #FFFF00 }
			#m tilemap { tileset: plains size: 2, 1 legend { ".": grass, "~": water } terrain: ["~."] }
		', 'transition none, water { autotile: rim13, rim13B }')).buildTilemap("m");
		Assert.equals(0, autotilesDrawn(mixed).filter(a -> a.name == "rim13").length, "water against the edge and grass: neither pair alone, no transition drawn");
	}

	@Test
	public function testTransitionErrors() {
		function expect(fragment:String, tilesetExtra:String, ?pos:haxe.PosInfos) {
			final error = parseExpectingError(source(SHORES + '#m tilemap { tileset: plains size: 1, 1 legend { ".": grass } terrain: ["."] }', tilesetExtra));
			Assert.notNull(error, 'expected an error with "$fragment"', pos);
			if (error != null) Assert.stringContains(fragment, error, pos);
		}
		expect("has no terrain lava", 'transition grass, lava { autotile: shore, shoreB }');
		expect("has no terrain mud (or none)", 'transition mud, water { autotile: shore, shoreB }');
		expect("drawn over", 'transition water, dirt { autotile: shore }');
		expect("drawn from cells:, still", 'transition none, grass { autotile: shore, shoreB }');
		expect("2 autotile(s) for terrain dirt, which has 1", 'transition grass, dirt { autotile: shore, shoreB }');
		expect("is defined twice", 'transition grass, water { autotile: shore, shoreB } transition grass, water { autotile: shore, shoreB }');
		expect("needs autotile:", 'transition grass, water { }');
		expect("a transition has autotile: only", 'transition grass, water { duration: 3 }');
		Assert.equals("missing_ref",
			builderErrorCode(() -> builderFromSource(source('#m tilemap { tileset: plains size: 1, 1 legend { ".": grass } terrain: ["."] }',
				'transition grass, water { autotile: nope, nope2 }')).buildTilemap("m")),
			"an autotile the file has not is said at build time, before anything is drawn");
	}

	// ===== A transition that ignores a terrain (`ignore:`) =====

	/** Every autotile a map asks for while it is drawn again: its name, the mask it is indexed over, and its positions. **/
	static function autotilesWithMasksDrawn(map:TileMap):Array<{name:String, grid:Array<Array<Int>>, where:Null<Array<Array<Int>>>}> {
		final asked:Array<{name:String, grid:Array<Array<Int>>, where:Null<Array<Array<Int>>>}> = [];
		final tiles:TileMapTiles = @:privateAccess map.tiles;
		map.setSource(map.def, map.tileset, {
			autotile: (name, grid, where, x0, y0) -> {
				asked.push({name: name, grid: grid, where: where});
				return tiles.autotile(name, grid, where, x0, y0);
			},
			autotileFormat: tiles.autotileFormat,
			frames: tiles.frames,
			metadata: tiles.metadata,
		});
		map.redraw();
		return asked;
	}

	/** Rows of a pass's grid as strings, a position a digit: easier to read in an assertion. **/
	static function rowsOf(grid:Null<Array<Array<Int>>>):Array<String> {
		return grid == null ? [] : [for (row in grid) row.join("")];
	}

	/**
		Grass, a band of shallows one cell wide (a terrain above the water) and the deep water below
		it, with a coast from grass to the shallows that ignores what `ignore` says.
	**/
	static function coastMap(ignore:String):TileMap {
		return builderFromSource(source('
			#shallow autotile { format: blob47 tileSize: 8 demo: #6090E0, #80B0F0 }
			#coast autotile { format: blob47 tileSize: 8 demo: #E0C878, #00000000 }
			#m tilemap { tileset: plains size: 5, 3 legend { ".": grass, "~": water, "s": shallows } terrain: [".....", "sssss", "~~~~~"] }
		',
			'terrain shallows { autotile: shallow }  transition grass, shallows { autotile: coast $ignore }')).buildTilemap("m");
	}

	@Test
	public function testATransitionThatIgnoresATerrainMeetsItsOwnAcrossIt() {
		// without ignore: every shallow cell touches the water as well as the grass, so none meets grass alone
		Assert.equals(0, autotilesWithMasksDrawn(coastMap("")).filter(a -> a.name == "coast").length, "no coast on a band one cell wide");
		final drawn = autotilesWithMasksDrawn(coastMap("ignore: water"));
		final coast = drawn.filter(a -> a.name == "coast");
		Assert.equals(1, coast.length, "the coast is drawn");
		if (coast.length == 0)
			return;
		Assert.same(["00000", "01110", "00000"], rowsOf(coast[0].where), "on the shallow cells beside the grass; the two at the map's edge touch none (the edge is no terrain ignored)");
		Assert.same(["00000", "11111", "11111"], rowsOf(coast[0].grid), "indexed over the shallows and the water it ignores");
		Assert.equals(Autotile.E | Autotile.SE | Autotile.S | Autotile.SW | Autotile.W, Autotile.getNeighborMask8(coast[0].grid, 2, 1),
			"so its edge faces the grass alone");
		final own = drawn.filter(a -> a.name == "shallow");
		Assert.equals(1, own.length);
		Assert.same(["00000", "11111", "00000"], rowsOf(own[0].grid), "the terrain's own autotile is over its own cells, as without ignore:");
	}

	@Test
	public function testATransitionThatIgnoresNoneMeetsItsOwnAcrossTheMapsEdge() {
		final drawn = autotilesWithMasksDrawn(coastMap("ignore: water, none"));
		final coast = drawn.filter(a -> a.name == "coast");
		Assert.equals(1, coast.length, "the coast is drawn");
		if (coast.length == 0)
			return;
		// its mask a position wider on every side, the map's edge in it as its own
		Assert.same(["", "000000", "011111", "000000"], rowsOf(coast[0].where), "on every shallow cell beside the grass, the two at the map's edge too");
		Assert.same(["1111111", "1000001", "1111111", "1111111", "1111111"], rowsOf(coast[0].grid), "indexed over the shallows, the water and the map's edge");
		final middle = Autotile.getBlob47Index(Autotile.getNeighborMask8(coast[0].grid, 3, 2));
		Assert.equals(Autotile.E | Autotile.SE | Autotile.S | Autotile.SW | Autotile.W, Autotile.getNeighborMask8(coast[0].grid, 3, 2), "a middle cell's edge faces the grass alone");
		Assert.equals(middle, Autotile.getBlob47Index(Autotile.getNeighborMask8(coast[0].grid, 1, 2)), "and so does the cell at the map's left edge");
		Assert.equals(middle, Autotile.getBlob47Index(Autotile.getNeighborMask8(coast[0].grid, 5, 2)), "and at its right edge");
		// a cell of no terrain inside the map counts as the shallows' own too
		function holeMap(ignore:String):TileMap
			return builderFromSource(source('
				#shallow autotile { format: blob47 tileSize: 8 demo: #6090E0, #80B0F0 }
				#coast autotile { format: blob47 tileSize: 8 demo: #E0C878, #00000000 }
				#m tilemap { tileset: plains size: 5, 3 legend { ".": grass, "~": water, "s": shallows, " ": none } terrain: [".....", "ssss ", "~~~~~"] }
			',
				'terrain shallows { autotile: shallow }  transition grass, shallows { autotile: coast $ignore }')).buildTilemap("m");
		final withoutNone = autotilesWithMasksDrawn(holeMap("ignore: water")).filter(a -> a.name == "coast");
		Assert.equals(1, withoutNone.length);
		if (withoutNone.length == 1)
			Assert.same(["00000", "01100", "00000"], rowsOf(withoutNone[0].where), "without none ignored, a cell beside the hole or the edge meets neither");
		final hole = autotilesWithMasksDrawn(holeMap("ignore: water, none")).filter(a -> a.name == "coast");
		Assert.equals(1, hole.length);
		if (hole.length == 1) {
			Assert.same(["", "000000", "011110", "000000"], rowsOf(hole[0].where), "with it, every shallow cell beside the grass");
			Assert.same("1111111", rowsOf(hole[0].grid)[2], "the hole counts as the shallows'");
		}
	}

	@Test
	public function testATransitionThatIgnoresNoneOffTheSquareGrid() {
		// the coast on hexes, ignoring the sea and none: on every shallow cell, indexed over a mask with a ring outside the map
		final ignoring = coastTilesOffTheSquareGrid("hex, 16, 16, pointy, odd", "hex64", 16, "ignore: sea, none");
		final coast = ignoring.placed.filter(p -> p.name == "coast");
		Assert.same(["0,1", "1,1", "2,1", "3,1", "4,1"], [for (p in coast) (p.x + ',' + p.y)], "on every shallow cell, the two at the map's edge too");
		final ringed = [[1, 1, 1, 1, 1, 1, 1], [1, 0, 0, 0, 0, 0, 1], [1, 1, 1, 1, 1, 1, 1], [1, 1, 1, 1, 1, 1, 1], [1, 1, 1, 1, 1, 1, 1]];
		for (p in coast)
			Assert.equals(Autotile.getHexIndex(ringed, p.x + 1, p.y + 1, ignoring.map.grid, -1, -1), p.index, 'the coast at ' + p.x + ',' + p.y + ' is indexed over the shallows, the sea and the edge');
	}

	@Test
	public function testAnIgnoringTransitionOfTheCornerFormat() {
		// the corner format: a corner of water, grass and dirt (below the water) meets grass when dirt is ignored;
		// a corner with no water about it never does, whatever it ignores
		final map = builderFromSource(source(SHORES
			+ '#m tilemap { tileset: plains size: 4, 3 legend { ".": grass, "d": dirt, "~": water } terrain: ["....", ".~~d", "...."] }',
			'transition grass, water { autotile: shore, shoreB  ignore: dirt }')).buildTilemap("m");
		final drawn = autotilesWithMasksDrawn(map);
		final shore = drawn.filter(a -> a.name == "shore");
		Assert.equals(1, shore.length);
		if (shore.length == 0)
			return;
		Assert.same(["00000", "01110", "01110", "00000"], rowsOf(shore[0].where), "the four corners of before, and the two between the water, the dirt and grass");
		Assert.same(["0000", "0111", "0000"], rowsOf(shore[0].grid), "the dirt counts as water for the shore");
		Assert.equals(Autotile.CORNER_SW | Autotile.CORNER_SE, Autotile.getCornerIndex(shore[0].grid, 3, 1), "an edge along the grass, none toward the dirt");
		Assert.same(["0000", "0110", "0000"], rowsOf(drawn.filter(a -> a.name == "water")[0].grid), "the water's own is its own cells");
	}

	// ===== A cell that counts as a terrain (`countsAs:`) =====

	/**
		Ground seen from the side, stepping down a cell at column 1, with a slope piece of one cell by
		two there when `layer` places it (`s` at its anchor, its bottom cell): the ground's top on the
		left at row 1, on the right at row 2.
	**/
	static function slopeMap(cell:String, layerRow2:String):TileMap {
		return builderFromSource(source('
			#ground autotile { format: blob47 tileSize: 8 demo: #886644, #664422 }
			#m tilemap { tileset: plains size: 5, 4 legend { "g": ground, " ": none } terrain: ["     ", "g    ", "ggggg", "ggggg"]
				layer slopes { legend { "s": slope } rows: ["     ", "     ", "$layerRow2", "     "] } }
		',
			'terrain ground { autotile: ground }  cell slope { size: 1, 2 $cell }', 'slope: 0, 0, 8, 16')).buildTilemap("m");
	}

	@Test
	public function testACellThatJoinsATerrainCountsAsItForTheAutotilesAround() {
		final plain = autotilesWithMasksDrawn(slopeMap("", " s   ")).filter(a -> a.name == "ground");
		Assert.equals(1, plain.length);
		if (plain.length == 0)
			return;
		Assert.same(["00000", "10000", "11111", "11111"], rowsOf(plain[0].grid),
			"without countsAs: the slope's top cell is sky to the ground beside it, which draws a corner there");
		Assert.equals(0, Autotile.getNeighborMask8(plain[0].grid, 0, 1) & Autotile.E);
		final joined = autotilesWithMasksDrawn(slopeMap("countsAs: ground", " s   ")).filter(a -> a.name == "ground");
		Assert.equals(1, joined.length);
		if (joined.length == 0)
			return;
		Assert.same(["00000", "11000", "11111", "11111"], rowsOf(joined[0].grid), "the slope's cells count as ground");
		Assert.equals(Autotile.E | Autotile.SE | Autotile.S, Autotile.getNeighborMask8(joined[0].grid, 0, 1),
			"so the ground beside it is a top with ground to its right, not a corner");
		Assert.same(["00000", "10000", "11111", "11111"], rowsOf(joined[0].where),
			"and the ground is not drawn on the slope's cell of sky: its own cell below is ground, drawn as before");
	}

	@Test
	public function testACellThatJoinsATerrainAboveItsOwnHidesTheTerrainsBetween() {
		// a cell joins the water (above the dirt) on a dirt cell: the water is not drawn there (but for
		// the corner format's corners it shares with water of its own), the dirt is
		final source2 = source('
			#m tilemap { tileset: plains size: 3, 3 legend { ".": grass, "d": dirt, "~": water } terrain: ["...", ".d~", "..."]
				layer things { legend { "w": wet } rows: ["   ", " w ", "   "] } }
		',
			'cell wet { countsAs: water }', 'wet: 16, 8, 8, 8');
		final drawn = autotilesWithMasksDrawn(builderFromSource(source2).buildTilemap("m"));
		final water = drawn.filter(a -> a.name == "water");
		Assert.isTrue(water.length >= 1);
		if (water.length == 0)
			return;
		Assert.same(["000", "011", "000"], rowsOf(water[0].grid), "the joined cell counts as water");
		Assert.same(["0000", "0011", "0011", "0000"], rowsOf(water[0].where),
			"the corner format: a corner is drawn where a cell of the water's own is about it, not about the joined cell alone");
		final dirt = drawn.filter(a -> a.name == "dirt");
		Assert.isTrue(dirt.length >= 1);
		if (dirt.length > 0)
			Assert.isTrue(positionsSet(dirt[0].where) > 0, "the dirt, the cell's own, is drawn under it");
	}

	@Test
	public function testAJoiningCellPlacedOrTakenAwayDrawsTheCellsAroundItAgain() {
		final map = slopeMap("countsAs: ground", "     ");
		map.redraw();
		Assert.equals(-1, @:privateAccess map.joinedIndex[1 * 5 + 1], "no slope, no join");
		map.setCell("slopes", 1, 2, "s");
		Assert.equals(3, @:privateAccess map.joinedIndex[1 * 5 + 1], "the slope's top cell joins the ground (the tileset's fourth terrain)");
		Assert.equals(3, @:privateAccess map.joinedIndex[2 * 5 + 1]);
		final joined = autotilesWithMasksDrawn(map).filter(a -> a.name == "ground");
		Assert.same(["00000", "11000", "11111", "11111"], rowsOf(joined[0].grid));
		map.setCell("slopes", 1, 2, " ");
		Assert.equals(-1, @:privateAccess map.joinedIndex[1 * 5 + 1], "taken away, the join goes with it");
	}

	@Test
	public function testJoinsIsCheckedWhenParsed() {
		Assert.stringContains("countsAs: tileset has no terrain rock", parseExpectingError(source("", "cell slope { countsAs: rock }")));
		// off the square grid too: the ground is drawn back to front, the counted terrain left out under the cell
		Assert.isNull(parseExpectingError('
			#fp atlas2("$TILESET_PNG") { grass: 32, 24, 8, 8 }
			#t tileset { grid: isometric, 16, 8 atlas: "fp" terrain grass { cells: "grass" } cell slope { countsAs: grass } }
		'));
		Assert.stringContains("countsAs already set", parseExpectingError(source("", "cell slope { countsAs: dirt countsAs: dirt }")));
	}

	@Test
	public function testACellCannotCountAsAnOverlay() {
		// An overlay is listed after every ground terrain: a cell counted as one would count as every
		// ground at once, and the overlay's own autotile never reads it.
		final error = parseExpectingError(source("", "terrain walk { autotile: dirt  over: true } cell plank { countsAs: walk }"));
		Assert.notNull(error, "a cell's countsAs: naming an overlay is refused when parsed");
		if (error != null) Assert.stringContains("cell plank: countsAs: walk is an overlay (over: true)", error);
	}

	@Test
	public function testACellsJoinsIsAnErrorNamingCountsAs() {
		// joins: is an overlay terrain's word (the overlays its autotile counts as its own); a cell's
		// was renamed countsAs:, and the old spelling says so
		final error = parseExpectingError(source("", "cell slope { joins: dirt }"));
		Assert.notNull(error);
		if (error != null) Assert.stringContains("a cell names the ground terrain it counts as with countsAs:", error);
	}

	/** The coast map off the square grid: what tile an autotile puts on which cell, recorded as the map draws them back to front. **/
	static function coastTilesOffTheSquareGrid(grid:String, format:String, size:Int, ignore:String):{map:TileMap, placed:Array<{name:String, index:Int, x:Int, y:Int}>} {
		final map = builderFromSource('
			#land autotile { format: $format tileSize: $size demo: #44AA44, #44AA44 }
			#sea autotile { format: $format tileSize: $size demo: #2A4A9A, #2A4A9A }
			#shallow autotile { format: $format tileSize: $size demo: #6090E0, #80B0F0 }
			#coast autotile { format: $format tileSize: $size demo: #E0C878, #00000000 }
			#t tileset { grid: $grid atlas: "none"
				terrain land { autotile: land } terrain sea { autotile: sea } terrain shallows { autotile: shallow }
				transition land, shallows { autotile: coast $ignore } }
			#m tilemap { tileset: t size: 5, 3 legend { ".": land, "~": sea, "s": shallows } terrain: [".....", "sssss", "~~~~~"] }
		').buildTilemap("m");
		final placed:Array<{name:String, index:Int, x:Int, y:Int}> = [];
		final tiles:TileMapTiles = @:privateAccess map.tiles;
		final tileAt = tiles.autotileTile;
		map.setSource(map.def, map.tileset, {
			autotile: tiles.autotile,
			autotileOn: tiles.autotileOn,
			autotileTile: (name, index, x, y) -> {
				placed.push({name: name, index: index, x: x, y: y});
				return tileAt == null ? null : tileAt(name, index, x, y);
			},
			autotileFormat: tiles.autotileFormat,
			frames: tiles.frames,
			metadata: tiles.metadata,
		});
		map.redraw();
		return {map: map, placed: placed};
	}

	@Test
	public function testAnIgnoringTransitionOffTheSquareGrid() {
		// the same shallows between land and the sea, on the isometric grid (blob47) and on hexes (hex64)
		final ignoredMask = [[0, 0, 0, 0, 0], [1, 1, 1, 1, 1], [1, 1, 1, 1, 1]];
		for (g in [{grid: "isometric, 32, 16", format: "blob47", size: 32}, {grid: "hex, 16, 16, pointy, odd", format: "hex64", size: 16}]) {
			final without = coastTilesOffTheSquareGrid(g.grid, g.format, g.size, "");
			Assert.equals(0, without.placed.filter(p -> p.name == "coast").length, g.format + ': no coast without ignore:');
			final ignoring = coastTilesOffTheSquareGrid(g.grid, g.format, g.size, "ignore: sea");
			final coast = ignoring.placed.filter(p -> p.name == "coast");
			Assert.same(["1,1", "2,1", "3,1"], [for (p in coast) (p.x + ',' + p.y)], g.format + ': on the shallow cells inside the map, back to front');
			for (p in coast) {
				final expected = g.format == "hex64" ? Autotile.getHexIndex(ignoredMask, p.x, p.y, ignoring.map.grid, 0, 0) : Autotile.getBlob47Index(Autotile.getNeighborMask8(ignoredMask, p.x, p.y));
				Assert.equals(expected, p.index, g.format + ': the coast at ' + p.x + ',' + p.y + ' is indexed over the shallows and the sea');
			}
			final own = ignoring.placed.filter(p -> p.name == "shallow" && p.x == 2);
			Assert.equals(1, own.length);
			final ownMask = [[0, 0, 0, 0, 0], [1, 1, 1, 1, 1], [0, 0, 0, 0, 0]];
			if (own.length == 1)
				Assert.equals(g.format == "hex64" ? Autotile.getHexIndex(ownMask, 2, 1, ignoring.map.grid, 0, 0) : Autotile.getBlob47Index(Autotile.getNeighborMask8(ownMask, 2, 1)),
					own[0].index, g.format + ': the shallows\' own tile is indexed over their own cells');
		}
	}

	@Test
	public function testIgnoreErrors() {
		function expect(fragment:String, tilesetExtra:String, ?pos:haxe.PosInfos) {
			final error = parseExpectingError(source(SHORES + '#m tilemap { tileset: plains size: 1, 1 legend { ".": grass } terrain: ["."] }', tilesetExtra));
			Assert.notNull(error, 'expected an error with "$fragment"', pos);
			if (error != null) Assert.stringContains(fragment, error, pos);
		}
		expect("ignore: tileset has no terrain lava (it has grass, dirt, water)", 'transition grass, water { autotile: shore, shoreB  ignore: lava }');
		expect("ignore: water is the transition's own terrain; leave it out", 'transition grass, water { autotile: shore, shoreB  ignore: water }');
		expect("ignore: grass is the terrain the edge is drawn toward; leave it out of ignore:", 'transition grass, water { autotile: shore, shoreB  ignore: grass }');
		expect("ignore: none - none is the terrain the edge is drawn toward; leave it out of ignore:", 'transition none, water { autotile: shore, shoreB  ignore: none }');
		expect("ignore: names dirt twice; name it once", 'transition grass, water { autotile: shore, shoreB  ignore: dirt, dirt }');
		expect("ignore: is given twice; name every terrain in one (ignore: a, b)", 'transition grass, water { autotile: shore, shoreB  ignore: dirt  ignore: dirt }');
		expect("ignore: water is drawn over dirt, so it counts as dirt already; leave it out of ignore:",
			'transition grass, dirt { autotile: shore  ignore: water }');
		expect("a transition has autotile: only, or autotile: and ignore:", 'transition grass, water { autotile: shore, shoreB  depth: 1 }');
		// the error is at the name ignored: a terrain may be written after the transition, so it is found once the tileset is read
		final error = parseExpectingError('#t tileset {\n\ttileSize: 8\n\tatlas: "fp"\n\tterrain g { cells: "grass" }\n\tterrain w { autotile: a }\n\ttransition g, w {\n\t\tautotile: b\n\t\tignore: lava\n\t}\n}');
		Assert.stringContains("test-input:9:", error, "line 9 (with the version line): the ignore: line");
		// an ignored terrain written after the transition is fine
		Assert.isTrue(parseExpectingSuccess('#t tileset { tileSize: 8 atlas: "fp" terrain g { cells: "grass" } transition g, w { autotile: b ignore: m } terrain m { cells: "grass" } terrain w { autotile: a } }'));
	}

	// ===== Overlays =====

	static final OVERLAY_AUTOTILES = '
		#walk autotile { format: blob47 tileSize: 8 demo: #A07040, #806030 }
		#ns autotile { format: blob47 tileSize: 8 demo: #A07040, #806030 }
		#ew autotile { format: blob47 tileSize: 8 demo: #A07040, #806030 }
	';
	static final OVERLAY_TERRAINS = 'terrain walk { autotile: walk over: true metadata { cost:int => 0, deck:bool => yes } }
		terrain lamp { cells: "flower" over: true metadata { lit:bool => yes } }';

	static function overlayMap(map:String, ?terrains:String):TileMap {
		final m = builderFromSource(source(OVERLAY_AUTOTILES + map, terrains != null ? terrains : OVERLAY_TERRAINS)).buildTilemap("m");
		m.redraw();
		return m;
	}

	@Test
	public function testAnOverlayIsDrawnOverItsOwnCellsAndNothingUnderItButItsGround() {
		// water with a walk on it, a walk on no ground, the water alone
		final map = overlayMap('#m tilemap { tileset: plains size: 5, 1 legend { ".": grass, "~": water, "=": water + walk, "w": walk } terrain: ["..=w~"] }');
		final drawn = autotilesWithMasksDrawn(map);
		final water = drawn.filter(a -> a.name == "water");
		Assert.equals(1, water.length);
		if (water.length == 1)
			Assert.same(["00101"], rowsOf(water[0].grid), "the water under its own cells, the walk's on water among them, not under the walk alone");
		final walk = drawn.filter(a -> a.name == "walk");
		Assert.equals(1, walk.length);
		if (walk.length == 1) {
			Assert.same(["00110"], rowsOf(walk[0].grid), "the walk reads its own cells");
			Assert.same(["00110"], rowsOf(walk[0].where), "and is drawn there alone");
		}
		final dirt = drawn.filter(a -> a.name == "dirt");
		Assert.equals(1, dirt.length);
		if (dirt.length == 1)
			Assert.same(["00101"], rowsOf(dirt[0].grid), "the dirt under the water, as ever, and not under the walk on no ground");
		Assert.equals("water", map.terrainAt(2, 0), "the ground under the walk");
		Assert.same(["walk"], map.overlaysAt(2, 0));
		Assert.isNull(map.terrainAt(3, 0), "a walk on no ground");
		Assert.same(["walk"], map.overlaysAt(3, 0));
		Assert.same([], map.overlaysAt(0, 0));
		Assert.same([], map.overlaysAt(9, 0), "outside the map");
		Assert.equals(4, groundGroup(map, 0).count(), "the grass under every cell with a ground, not under the walk on none");
	}

	@Test
	public function testAnOverlayJoinsTheOverlaysItNamesAndNoOther() {
		final terrains = 'terrain ns { autotile: ns over: true joins: ew } terrain ew { autotile: ew over: true }';
		final map = overlayMap('#m tilemap { tileset: plains size: 5, 1 legend { ".": grass, "n": grass + ns, "e": grass + ew } terrain: [".nne."] }', terrains);
		final drawn = autotilesWithMasksDrawn(map);
		final ns = drawn.filter(a -> a.name == "ns");
		final ew = drawn.filter(a -> a.name == "ew");
		Assert.equals(1, ns.length);
		Assert.equals(1, ew.length);
		if (ns.length == 1) {
			Assert.same(["01110"], rowsOf(ns[0].grid), "ns counts the ew cell as its own: no edge toward it");
			Assert.same(["01100"], rowsOf(ns[0].where), "but is drawn on its own cells alone");
		}
		if (ew.length == 1) {
			Assert.same(["00010"], rowsOf(ew[0].grid), "ew joins nothing: its own cell alone");
			Assert.same(["00010"], rowsOf(ew[0].where));
		}
	}

	@Test
	public function testOverlaysOnOneCellAreDrawnInTheTilesetsOrder() {
		// the legend writes the lamp first; the tileset lists the walk first, so it is drawn first
		final map = overlayMap('#m tilemap { tileset: plains size: 2, 1 legend { ".": grass, "x": grass + lamp + walk } terrain: [".x"] }');
		Assert.same(["walk", "lamp"], map.overlaysAt(1, 0), "bottom first, in the tileset's order");
		final walkIndex = Lambda.findIndex(map.tileset.terrains, t -> t.name == "walk");
		final lampIndex = Lambda.findIndex(map.tileset.terrains, t -> t.name == "lamp");
		final parts = @:privateAccess map.chunks[0].parts;
		Assert.notNull(parts[walkIndex], "the walk is drawn");
		Assert.notNull(parts[lampIndex], "the lamp is drawn");
		Assert.isTrue(walkIndex < lampIndex, "in passes of their own, the lamp's after the walk's");
		Assert.equals(1, piecesDrawn(map, ["flower"]).length, "the lamp on its one cell");
		Assert.equals(2, groundGroup(map, 0).count(), "the grass under both cells");
	}

	@Test
	public function testAnOverlaysMetadataIsOverItsGrounds() {
		final map = overlayMap('#m tilemap { tileset: plains size: 4, 1 legend { ".": grass, "=": water + walk, "w": walk, "x": grass + walk + lamp } terrain: [".=wx"] }');
		Assert.equals(1, map.metadataAt(0, 0).getIntOrDefault("cost", -1), "the grass alone");
		final onWater = map.metadataAt(1, 0);
		Assert.isTrue(onWater.getBoolOrDefault("swim", false), "the water's under the walk");
		Assert.isTrue(onWater.getBoolOrDefault("deck", false), "the walk's");
		Assert.equals(0, onWater.getIntOrDefault("cost", -1), "the walk's cost wins over the water's");
		Assert.equals(0, map.metadataAt(2, 0).getIntOrDefault("cost", -1), "a walk on no ground");
		final both = map.metadataAt(3, 0);
		Assert.isTrue(both.getBoolOrDefault("deck", false) && both.getBoolOrDefault("lit", false), "every overlay's");
	}

	@Test
	public function testSetTerrainChangesACellsOverlays() {
		final map = overlayMap('#m tilemap { tileset: plains size: 3, 1 legend { ".": grass, "=": water + walk, "w": walk } terrain: ["..."] }');
		map.setTerrain(1, 0, "=");
		Assert.equals("water", map.terrainAt(1, 0));
		Assert.same(["walk"], map.overlaysAt(1, 0));
		Assert.isTrue(map.metadataAt(1, 0).getBoolOrDefault("deck", false));
		map.setTerrain(1, 0, "w");
		Assert.isNull(map.terrainAt(1, 0));
		map.setTerrain(1, 0, ".");
		Assert.same([], map.overlaysAt(1, 0));
		Assert.isFalse(map.metadataAt(1, 0).getBoolOrDefault("deck", false), "the walk's metadata gone with it");
		final walk = autotilesWithMasksDrawn(map).filter(a -> a.name == "walk");
		Assert.equals(0, walk.length, "no walk drawn");
	}

	@Test
	public function testAnOverlayOffTheSquareGridIsDrawnOnItsCellAfterItsGround() {
		final map = builderFromSource('
			#land autotile { format: blob47 tileSize: 32 demo: #44AA44, #44AA44 }
			#walk autotile { format: blob47 tileSize: 32 demo: #A07040, #806030 }
			#t tileset { grid: isometric, 32, 16 atlas: "none"
				terrain land { autotile: land } terrain walk { autotile: walk over: true } }
			#m tilemap { tileset: t size: 3, 1 legend { ".": land, "=": land + walk } terrain: [".=."] }
		').buildTilemap("m");
		final placed:Array<String> = [];
		final tiles:TileMapTiles = @:privateAccess map.tiles;
		final tileAt = tiles.autotileTile;
		map.setSource(map.def, map.tileset, {
			autotile: tiles.autotile,
			autotileOn: tiles.autotileOn,
			autotileTile: (name, index, x, y) -> {
				placed.push(name + "@" + x);
				return tileAt == null ? null : tileAt(name, index, x, y);
			},
			autotileFormat: tiles.autotileFormat,
			frames: tiles.frames,
			metadata: tiles.metadata,
		});
		map.redraw();
		Assert.same(["land@0", "land@1", "walk@1", "land@2"], placed, "back to front, the walk right after its cell's land, on that cell alone");
	}

	@Test
	public function testOverlayErrors() {
		function expect(fragment:String, tilesetExtra:String, ?map:String, ?pos:haxe.PosInfos) {
			final error = parseExpectingError(source(OVERLAY_AUTOTILES + SHORES
				+ (map != null ? map : '#m tilemap { tileset: plains size: 1, 1 legend { ".": grass } terrain: ["."] }'), tilesetExtra));
			Assert.notNull(error, 'expected an error with "$fragment"', pos);
			if (error != null) Assert.stringContains(fragment, error, pos);
		}
		expect("terrain mud is a ground terrain after overlay walk: write the overlays (over: true) after every ground terrain",
			'terrain walk { autotile: walk over: true } terrain mud { autotile: walk }');
		expect("terrain mud: joins: is for an overlay (over: true)", 'terrain mud { autotile: walk joins: walk }');
		expect("terrain walk: joins: walk is the terrain itself", 'terrain walk { autotile: walk over: true joins: walk }');
		expect("terrain walk: joins: grass is no overlay of this tileset", 'terrain walk { autotile: walk over: true joins: grass }');
		expect("joins: is given twice", 'terrain walk { autotile: walk over: true joins: a joins: b }');
		expect("transition grass, walk: walk is an overlay (over: true)", 'terrain walk { autotile: walk over: true } transition grass, walk { autotile: shore }');
		expect("edge walk: walk is an overlay (over: true)", 'terrain walk { autotile: walk over: true } edge walk: rim');
		expect("rise 1 walk: walk is an overlay (over: true)", 'terrain walk { autotile: walk over: true } rise 1 walk { side: "face" span: 1 }');
		expect("a \"+\" joins a cell's terrain and its overlays", 'terrain "a+b" { autotile: walk }');
		expect("a layer's cell is one name", 'terrain walk { autotile: walk over: true }',
			'#m tilemap { tileset: plains size: 1, 1 legend { ".": grass } terrain: ["."] layer l { legend { "s": stairs + roof } rows: ["s"] } }');
		expect("\"=\": walk is given twice", 'terrain walk { autotile: walk over: true }',
			'#m tilemap { tileset: plains size: 1, 1 legend { "=": grass + walk + walk } terrain: ["="] }');
		expect("none is no overlay", 'terrain walk { autotile: walk over: true }',
			'#m tilemap { tileset: plains size: 1, 1 legend { "=": walk + none } terrain: ["="] }');
		// what the builder knows of the tileset: one ground a cell, written first
		for (legend in ['grass + water', 'walk + grass']) {
			final code = builderErrorCode(() -> builderFromSource(source(OVERLAY_AUTOTILES
				+ '#m tilemap { tileset: plains size: 1, 1 legend { "=": $legend } terrain: ["="] }', 'terrain walk { autotile: walk over: true }')).buildTilemap("m"));
			Assert.equals("tilemap_terrain", code, legend);
		}
		// a ground first, overlays after it, or overlays alone, or none and overlays
		for (legend in ['grass + walk', 'walk', 'none + walk']) {
			final map = builderFromSource(source(OVERLAY_AUTOTILES + '#m tilemap { tileset: plains size: 1, 1 legend { "=": $legend } terrain: ["="] }',
				'terrain walk { autotile: walk over: true }')).buildTilemap("m");
			Assert.same(["walk"], map.overlaysAt(0, 0), legend);
		}
	}

	// ===== Objects of several cells =====

	@Test
	public function testAnObjectOfSeveralCellsStandsAmongTheActorsOnItsAnchor() {
		final map = builderFromSource(source('#m tilemap {
			tileset: plains
			size: 5, 3
			legend { ".": grass }
			terrain: [".....", ".....", "....."]
			layer props { legend { "t": tree } rows: ["     ", " t   ", "     "] }
		}', 'cell tree { size: 2, 2 metadata { wall:bool => true } }')).buildTilemap("m");
		map.redraw();
		// the character is at (1, 1), the tree's anchor is its bottom-left cell: its image covers (1, 0) to (2, 1)
		final objects:Array<h2d.Object> = @:privateAccess map.chunks[0].objects;
		Assert.equals(1, objects.length);
		final tree = objects[0];
		Assert.isTrue(tree.parent == map.actors, "among the actors");
		Assert.floatEquals(8, tree.x);
		Assert.floatEquals(16, tree.y, "its y is its feet, the bottom of its image, which sorts it");
		Assert.equals("tree", map.cellAt("props", 1, 1));
		Assert.equals("tree", map.cellAt("props", 2, 0), "every cell it covers is it");
		Assert.isNull(map.cellAt("props", 0, 0));
		Assert.isTrue(map.metadataAt(1, 1).getBoolOrDefault("wall", false), "its metadata is on its anchor cell");
		Assert.isTrue(map.metadataAt(2, 0).getBoolOrDefault("wall", false), "and on every cell it covers");
		Assert.isFalse(map.metadataAt(0, 0).getBoolOrDefault("wall", false));
		map.setCell("props", 3, 2, "t"); // covers (3, 1) to (4, 2)
		map.redraw();
		Assert.equals(2, (@:privateAccess map.chunks[0].objects : Array<h2d.Object>).length, "drawn again: the old sprite gone, two now");
		Assert.isNull(tree.parent, "the first draw's sprite was removed");
	}

	@Test
	public function testAnObjectIsPlacedAndRemovedAtItsAnchorAndCoversNoOther() {
		final was = TileMap.defaultChunkSize;
		TileMap.defaultChunkSize = 2;
		final src = source('#m tilemap {
			tileset: plains
			size: 4, 3
			legend { ".": grass }
			terrain: ["....", "....", "...."]
			layer props { legend { "t": tree, "f": flower } rows: ["    ", " t  ", "f   "] }
		}', 'cell tree { size: 2, 2 metadata { wall:bool => true } }');
		final map = try builderFromSource(src).buildTilemap("m") catch (e:Dynamic) {
			TileMap.defaultChunkSize = was;
			throw e;
		}
		TileMap.defaultChunkSize = was;
		// the tree at (1, 1) covers (1, 0) to (2, 1), across the border of two chunks of 2 cells
		final tree = map.objectAt("props", 2, 0);
		Assert.notNull(tree);
		Assert.same({name: "tree", anchorX: 1, anchorY: 1, x: 1, y: 0, width: 2, height: 2, turn: ""}, tree, "a covered cell says the object and where its anchor is");
		Assert.same({name: "flower", anchorX: 0, anchorY: 2, x: 0, y: 2, width: 1, height: 1, turn: ""}, map.objectAt("props", 0, 2), "a cell of one is itself");
		Assert.isNull(map.objectAt("props", 3, 0));
		Assert.isTrue(map.metadataAt(2, 0).getBoolOrDefault("wall", false), "its metadata in the other chunk too");
		Assert.equals("tilemap_object_covered", builderErrorCode(() -> map.setCell("props", 2, 0, " ")), "a covered cell is changed at the anchor");
		Assert.equals("tree", map.cellAt("props", 2, 0), "nothing changed");
		map.setCell("props", 1, 1, " ");
		Assert.isNull(map.cellAt("props", 2, 0), "removed at its anchor, its cells are free");
		Assert.isFalse(map.metadataAt(2, 0).getBoolOrDefault("wall", false), "and the other chunk is drawn again without it");
		Assert.equals("tilemap_object_outside", builderErrorCode(() -> map.setCell("props", 3, 2, "t")), "a tree at the right edge would cover column 4");
		Assert.isNull(map.cellAt("props", 3, 2), "nothing changed");
		Assert.equals("   ", map.def.layers[0].rows[2].substr(1), "the rows neither");
		map.setCell("props", 2, 2, "t"); // covers (2, 1) to (3, 2)
		Assert.equals("tilemap_object_overlap", builderErrorCode(() -> map.setCell("props", 1, 2, "t")), "a tree at (1, 2) would cover (2, 1), the other tree's");
		Assert.equals("tree", map.cellAt("props", 2, 1), "the one there stays");
		Assert.isNull(map.cellAt("props", 1, 1), "the other was not placed");
		Assert.equals("tilemap_object_covered", builderErrorCode(() -> map.setCell("props", 3, 1, "f")), "nor is a flower placed on a cell it covers");
		map.setCell("props", 1, 2, "f");
		Assert.equals("flower", map.cellAt("props", 1, 2), "beside it, a flower is");
		// the same checks when the rows are read
		Assert.equals("tilemap_object_overlap", builderErrorCode(() -> builderFromSource(source('#m tilemap { tileset: plains size: 4, 3 legend { ".": grass }
			terrain: ["....", "....", "...."] layer props { legend { "t": tree } rows: ["    ", " tt ", "    "] } }', 'cell tree { size: 2, 2 }')).buildTilemap("m")));
		Assert.equals("tilemap_object_outside", builderErrorCode(() -> builderFromSource(source('#m tilemap { tileset: plains size: 4, 3 legend { ".": grass }
			terrain: ["....", "....", "...."] layer props { legend { "t": tree } rows: ["t   ", "    ", "    "] } }', 'cell tree { size: 2, 2 }')).buildTilemap("m")),
			"a tree on the top row would cover row -1");
	}

	@Test
	public function testAnObjectMayBeDrawnWithTheLayerInstead() {
		final map = builderFromSource(source('#m tilemap {
			tileset: plains
			size: 4, 3
			legend { ".": grass }
			terrain: ["....", "....", "...."]
			layer props { legend { "t": tree } rows: ["    ", "  t ", "    "] }
		}', 'cell tree { size: 2, 2 anchor: 1, 0 draw: over }')).buildTilemap("m");
		map.redraw();
		Assert.equals(0, (@:privateAccess map.chunks[0].objects : Array<h2d.Object>).length);
		final over:h2d.Object = @:privateAccess map.overLayer;
		Assert.equals(1, drawnIn(over), "one group over the actors, in the chunk");
		Assert.equals("tree", map.cellAt("props", 2, 1));
	}

	@Test
	public function testObjectErrors() {
		final head = '#m tilemap { tileset: plains size: 2, 2 legend { ".": grass } terrain: ["..", ".."] layer p { legend { "f": flower } rows: ["f ", "  "] } }';
		Assert.equals("tilemap_cell_size", builderErrorCode(() -> builderFromSource(source(head, 'cell flower { size: 2, 2 }')).buildTilemap("m")),
			"a cell of two by two is drawn 16x16, the flower is 8x8");
		Assert.stringContains("anchor 2, 0 is outside", parseExpectingError(source(head, 'cell tree { size: 2, 2 anchor: 2, 0 }')));
		Assert.stringContains("anchor: is for a cell with a size:", parseExpectingError(source(head, 'cell tree { anchor: 0, 0 }')));
		Assert.stringContains("or sorted", parseExpectingError(source(head, 'cell tree { draw: sideways }')));
	}

	// ===== Cells drawn in place of a side (`draw: side`) =====

	/**
		A wall one level up (row 0, columns 1 to 5) whose side covers rows 1 and 2, with an arch of two
		cells by one over (2, 1) and (3, 1), and a gate of two by two over (4, 1) to (5, 2), both drawn
		in place of the side.
	**/
	static final WALL = '#m tilemap {
		tileset: plains
		size: 7, 4
		legend { ".": grass }
		terrain: [".......", ".......", ".......", "......."]
		levels:  ["0111110", "0000000", "0000000", "0000000"]
		layer openings { legend { "a": arch, "g": gate, "h": hole } rows: ["       ", "  a    ", "    g  ", "       "] }
	}';

	static final WALL_CELLS = 'cell arch { size: 2, 1 draw: side metadata { wall:bool => false, door:bool => true } }  cell gate { size: 2, 2 draw: side }  cell hole { draw: side }';
	static final WALL_ATLAS = 'arch: 200, 160, 16, 8  gate: 216, 160, 16, 16  hole: 120, 160, 8, 8';

	/** A chunk's part of the sides' pass: the side's pieces, then the cells drawn in their place. **/
	static function sidePart(map:TileMap, ?chunk:Int = 0):Null<h2d.Object> {
		final parts:Array<Null<h2d.Object>> = @:privateAccess map.chunks[chunk].parts;
		return parts[@:privateAccess map.sidePass];
	}

	@Test
	public function testACellDrawnInPlaceOfTheSideHidesThePiecesItCovers() {
		final map = builderFromSource(source(WALL, WALL_CELLS, WALL_ATLAS)).buildTilemap("m");
		map.redraw();
		final side = sidePart(map);
		Assert.notNull(side);
		if (side == null)
			return;
		// the run of five, two cells high, less the arch's two cells and the gate's four
		Assert.equals(2, side.numChildren, "the side's pieces, then the cells in their place, after them");
		Assert.equals(4, (cast side.getChildAt(0) : h2d.TileGroup).count());
		Assert.equals(2, (cast side.getChildAt(1) : h2d.TileGroup).count());
		// the pieces of the side's first row (the left end at (1, 1) alone), then the arch and the gate
		Assert.same(["faceEnd", "arch", "gate"], piecesDrawn(map, ["faceEnd", "face", "arch", "gate"]));
		Assert.isTrue(@:privateAccess map.hasSideCells, "the map knows it has cells drawn in a side's place");
		// what the cells are does not change: the side is the cell's, the cell's metadata over the rise's
		Assert.equals(1, map.sideAt(2, 1), "a side drawn over by the arch is the cell's all the same");
		Assert.equals(1, map.sideAt(5, 2));
		Assert.isFalse(map.metadataAt(2, 1).getBoolOrDefault("wall", true), "the arch's metadata wins over the rise's");
		Assert.isTrue(map.metadataAt(3, 1).getBoolOrDefault("door", false));
		Assert.isTrue(map.metadataAt(5, 2).getBoolOrDefault("wall", false), "the gate has none: the rise's");
		Assert.same({name: "gate", anchorX: 4, anchorY: 2, x: 4, y: 1, width: 2, height: 2, turn: ""}, map.objectAt("openings", 5, 1));
		// changed while the game runs: the arch taken away, its pieces drawn again; a hole at the run's left end
		map.setCell("openings", 2, 1, " ");
		map.redraw();
		Assert.same(["faceEnd", "face", "face", "gate"], piecesDrawn(map, ["faceEnd", "face", "arch", "gate"]));
		Assert.isTrue(map.metadataAt(2, 1).getBoolOrDefault("wall", false));
		map.setCell("openings", 1, 1, "h");
		map.redraw();
		Assert.same(["face", "face", "hole", "gate"], piecesDrawn(map, ["faceEnd", "face", "hole", "gate"]), "the run's left end under the hole, not drawn");
		// in chunks of two cells: the gate anchored at (4, 2) covers (4, 1) and (5, 1), in the chunk above
		map.setChunkSize(2);
		map.redraw();
		final drawn = piecesDrawn(map, ["faceEnd", "face", "hole", "gate"]);
		Assert.equals(0, drawn.filter(n -> n == "faceEnd").length);
		Assert.equals(2, drawn.filter(n -> n == "face").length, "(2, 1) and (3, 1)");
		Assert.equals(1, drawn.filter(n -> n == "hole").length);
		Assert.equals(1, drawn.filter(n -> n == "gate").length, "drawn once, by its anchor's chunk");
	}

	@Test
	public function testASidesRunGoesOnPastACellDrawnInItsPlace() {
		// A run of five, three middles in turn between its ends: a hole over the third cell hides its
		// piece and cuts nothing. The cell after it takes the turn it had (roof), the ends stay where
		// the wall's are.
		final map = builderFromSource(source('#m tilemap {
			tileset: plains
			size: 7, 3
			legend { ".": grass }
			terrain: [".......", ".......", "......."]
			levels:  ["0222220", "0000000", "0000000"]
			layer openings { legend { "h": hole } rows: ["       ", "   h   ", "       "] }
		}', 'rise 2 { side: "stairs", "flower", "roof" left: "faceEnd" right: "tree" span: 1 }  cell hole { draw: side }', 'hole: 120, 160, 8, 8')).buildTilemap("m");
		map.redraw();
		Assert.same(["faceEnd", "stairs", "roof", "tree", "hole"], piecesDrawn(map, ["stairs", "flower", "roof", "faceEnd", "tree", "hole"]));
	}

	@Test
	public function testALayerDrawnInPlaceOfTheSide() {
		// a layer's own draw: side, for every cell of it; where a cell covers no side it hides nothing
		final map = build('#m tilemap {
			tileset: plains
			size: 5, 6
			legend { ".": grass }
			terrain: [".....", ".....", ".....", ".....", ".....", "....."]
			levels:  ["00000", "01110", "01110", "00000", "00000", "00000"]
			layer cracks { draw: side legend { "f": flower } rows: ["     ", "     ", "     ", "  f  ", "     ", "f    "] }
		}');
		Assert.same(["faceEnd", "face", "flower", "flower"], piecesDrawn(map, ["faceEnd", "face", "flower"]),
			"the side's first row less (2, 3), then the flowers in the sides' pass, the one on the ground too");
		Assert.equals("flower", map.cellAt("cracks", 2, 3));
		Assert.equals(1, map.sideAt(2, 3));
	}

	@Test
	public function testAMapWithoutCellsInASidesPlaceLooksAtNoLayerForItsSides() {
		final map = build(PLATEAU);
		Assert.isFalse(@:privateAccess map.hasSideCells);
		final side = sidePart(map);
		Assert.notNull(side);
		if (side != null)
			Assert.equals(1, side.numChildren, "the side's pieces alone in the sides' pass");
		Assert.stringContains("side (in place of a rise's side", parseExpectingError(source(PLATEAU, 'cell flower { draw: sideways }')));
	}

	// ===== Chunks and culling =====

	/** A 10 by 6 map in chunks of 4 cells: 3 by 2 chunks, the last column and row short; drawn whole unless `undrawn`. **/
	static function chunked(?rows:String = "", ?extraTileset:String = "", ?undrawn:Bool = false):TileMap {
		final was = TileMap.defaultChunkSize;
		TileMap.defaultChunkSize = 4;
		try {
			final map = builderFromSource(source('#m tilemap { tileset: plains size: 10, 6 legend { ".": grass, "d": dirt } terrain: ["..........", "..........", "..........", "..........", "..........", ".........."] $rows }',
				extraTileset)).buildTilemap("m");
			TileMap.defaultChunkSize = was;
			if (!undrawn)
				map.redraw();
			return map;
		} catch (e:Dynamic) {
			TileMap.defaultChunkSize = was;
			throw e;
		}
	}

	/** Records which autotiles a map asks for from now on, without drawing it again first. **/
	static function recordAutotiles(map:TileMap):Array<String> {
		final asked:Array<String> = [];
		final tiles:TileMapTiles = @:privateAccess map.tiles;
		@:privateAccess map.tiles = {
			autotile: (name, grid, where, x0, y0) -> {
				asked.push(name);
				return tiles.autotile(name, grid, where, x0, y0);
			},
			autotileFormat: tiles.autotileFormat,
			frames: tiles.frames,
			metadata: tiles.metadata,
		};
		return asked;
	}

	@Test
	public function testAChangeIsDrawnAgainInItsChunkOnly() {
		final map = chunked();
		Assert.equals(3, map.chunkCols);
		Assert.equals(2, map.chunkRows);
		Assert.equals(4, map.chunkSize);
		final asked = recordAutotiles(map);
		map.setTerrain(1, 1, "d");
		Assert.equals(0, asked.length, "nothing drawn until the chunk is seen or asked what it draws");
		Assert.equals("dirt", map.terrainAt(1, 1), "the rows say the terrain");
		Assert.equals(0, asked.length, "without a draw");
		Assert.equals(0, map.sideAt(1, 1), "nor does asking what a cell is");
		Assert.equals(0, asked.length);
		@:privateAccess map.drawDirty(false);
		Assert.same(["dirt"], asked, "drawn: the chunk the cell is in, once, and no other");
		asked.resize(0);
		map.setTerrain(3, 1, "d");
		@:privateAccess map.drawDirty(false);
		Assert.equals(2, asked.length, "a cell at a chunk's border: its chunk and the neighbour the autotile's corners reach into");
		asked.resize(0);
		map.setTerrain(9, 5, "d");
		@:privateAccess map.drawDirty(false);
		Assert.equals(1, asked.length, "the last chunk, short, drawn on its own");
		Assert.equals("dirt", map.terrainAt(9, 5));
	}

	@Test
	public function testATerrainChangeReachesAsFarAsTheSidesItsRiseDraws() {
		// A rise of the dirt's own, two cells long toward the right: a cell two columns before a
		// chunk border turned to dirt changes the side piece in the next chunk
		final map = chunked('levels: ["0000000000", "0010000000", "0000000000", "0000000000", "0000000000", "0000000000"]',
			'rise 1 { side: "face" span: 2 toward: right }  rise 1 dirt { side: "stairs" span: 2 toward: right metadata { stairs:bool => true } }');
		Assert.equals(1, map.sideAt(4, 1), "the side's second cell, in the second chunk");
		Assert.isFalse(map.metadataAt(4, 1).getBoolOrDefault("stairs", false), "the grass's rise");
		map.setTerrain(2, 1, "d");
		Assert.isTrue(map.metadataAt(4, 1).getBoolOrDefault("stairs", false), "the dirt's rise now, drawn again in the next chunk too");
	}

	@Test
	public function testSidesTakenInTurnAreNumberedFromTheRunsStartAcrossChunks() {
		// A plateau's side across every chunk, of two pieces in turn: the run shortened at its start
		// turns every piece after it, in every chunk along the run
		final map = chunked('levels: ["0000000000", "2222222222", "0000000000", "0000000000", "0000000000", "0000000000"]',
			'rise 2 { side: "stairs", "flower" span: 1 }');
		map.setLevel(0, 1, 0);
		@:privateAccess map.drawDirty(false);
		Assert.same(["stairs", "flower", "stairs", "flower", "stairs", "flower", "stairs", "flower", "stairs"], piecesDrawn(map, ["stairs", "flower"]),
			"the run of nine from column 1, chunk by chunk: the pieces in turn from its start");
	}

	@Test
	public function testAChunkOutOfViewIsNotDrawnUntilSeenOrAsked() {
		final map = chunked("", "", true);
		inline function dirty(i:Int):Bool
			return @:privateAccess map.chunks[i].dirty;
		inline function drawn(i:Int):Int
			return groundOf(map, i).length;
		Assert.isTrue(dirty(0) && dirty(5), "nothing drawn as the map is built");
		Assert.equals("grass", map.terrainAt(9, 5), "the rows are read without a draw");
		Assert.isTrue(dirty(5));
		map.cull(0, 0, 10, 10);
		@:privateAccess map.drawDirty(true); // as sync does, with the view
		Assert.isFalse(dirty(0), "the chunk in view is drawn");
		Assert.isTrue(drawn(0) > 0);
		Assert.isTrue(dirty(5), "the chunk out of view is not");
		Assert.equals(0, drawn(5));
		Assert.equals(0, map.sideAt(9, 5));
		Assert.isTrue(dirty(5), "asked what a cell is, the chunk is worked out, not drawn");
		Assert.equals(0, drawn(5));
		map.cullNone();
		@:privateAccess map.drawDirty(true);
		Assert.isFalse(dirty(2) || dirty(5), "in view now, drawn");
		Assert.isTrue(drawn(5) > 0);
	}

	/** How many tiles the index-th group on the ground of a chunk draws. **/
	static function groundGroupCount(map:TileMap, chunk:Int, index:Int):Int {
		final group:h2d.TileGroup = cast groundOf(map, chunk)[index];
		return group.count();
	}

	@Test
	public function testChunksAreDrawnWhereTheyAreAndTheMapReadsTheSame() {
		final map = chunked('levels: ["0000000000", "0001111000", "0001111000", "0000000000", "0000000000", "0000000000"]');
		Assert.equals(16, groundGroupCount(map, 0, 0), "the first chunk's grass, 4 by 4 cells");
		Assert.equals(8, groundGroupCount(map, 2, 0), "the last column of chunks is 2 cells wide: 2 by 4");
		Assert.equals(4, groundGroupCount(map, 5, 0), "the last chunk, 2 by 2");
		for (cx in 3...7) {
			Assert.equals(1, map.sideAt(cx, 3), 'column $cx: the plateau\'s side, across a chunk border');
			Assert.equals(1, map.sideAt(cx, 4));
		}
		Assert.equals(0, map.sideAt(2, 3));
		// a bigger chunk draws the same map
		map.setChunkSize(32);
		Assert.equals(1, map.chunkCols);
		Assert.equals(1, map.sideAt(5, 4));
		map.redraw();
		Assert.equals(60, groundGroupCount(map, 0, 0), "all the grass in one chunk");
	}

	@Test
	public function testRedrawDrawsAMapDrawnAlready() {
		// redraw() draws everything again now, also when every chunk is drawn already and nothing
		// changed since; and leaves no chunk waiting to be drawn, which the next change would draw too.
		final map = chunked('levels: ["0000000000", "0110000000", "0000000000", "0000000000", "0000000000", "0000000000"]');
		final asked = recordAutotiles(map);
		map.redraw();
		Assert.isTrue(asked.length > 0, "the plateau's rim drawn again, now");
		var waiting = 0;
		for (c in @:privateAccess map.chunks)
			if (c.dirty)
				waiting++;
		Assert.equals(0, waiting, "no chunk left dirty");
	}

	@Test
	public function testAnimatedTerrainsKeepOneClockAcrossChunks() {
		final was = TileMap.defaultChunkSize;
		TileMap.defaultChunkSize = 1;
		final map = try build('#m tilemap { tileset: plains size: 2, 1 legend { "~": water } terrain: ["~~"] }') catch (e:Dynamic) {
			TileMap.defaultChunkSize = was;
			throw e;
		}
		TileMap.defaultChunkSize = was;
		@:privateAccess map.step(0.35);
		final frames0:Array<h2d.Object> = @:privateAccess map.chunks[0].animated[0].frames;
		Assert.isTrue(!frames0[0].visible && frames0[1].visible, "after 350 ms the second frame, in every chunk");
		map.setTerrain(1, 0, "~");
		@:privateAccess map.drawDirty(false);
		final frames1:Array<h2d.Object> = @:privateAccess map.chunks[1].animated[0].frames;
		Assert.isTrue(!frames1[0].visible && frames1[1].visible, "a chunk drawn again starts at the clock's frame, not the first");
	}

	@Test
	public function testCullingHidesTheChunksOutOfView() {
		final map = chunked('layer roofs { legend { "r": roof } rows: [' + rows("          ", 5) + ', "         r"] }');
		map.cull(0, 0, 10, 10); // a chunk is 4 cells of 8px: 32px
		Assert.isTrue(map.isChunkVisible(0, 0));
		Assert.isFalse(map.isChunkVisible(2, 1), "the far chunk is out of view");
		Assert.isFalse(map.isChunkVisible(1, 0));
		map.cull(30, 0, 10, 10);
		Assert.isTrue(map.isChunkVisible(0, 0), "a corner autotile reaches a tile past its chunk, so a chunk within a tile of the view stays");
		Assert.isTrue(map.isChunkVisible(1, 0));
		Assert.isFalse(map.isChunkVisible(2, 0));
		map.cullNone();
		Assert.isTrue(map.isChunkVisible(2, 1), "no view: every chunk");
		final over:Null<h2d.Object> = @:privateAccess map.chunks[5].parts[@:privateAccess map.overPass];
		Assert.notNull(over, "the roof, over the actors, in the last chunk");
		map.cull(0, 0, 1, 1);
		Assert.isFalse(over != null && over.visible, "what a chunk draws over the actors goes with it");
	}

	// ===== What a chunk costs =====

	/** How many ints a grid holds: every row's length added up. **/
	static function intsOf(grid:Null<Array<Array<Int>>>):Int {
		if (grid == null)
			return 0;
		var n = 0;
		for (row in grid)
			n += row.length;
		return n;
	}

	@Test
	public function testAChunkIsDrawnFromGridsOverItselfAndACellAroundOnly() {
		// A 10 by 6 map in chunks of 4, dirt in the last chunk alone (cells 8..9, 4..5). The chunk is
		// drawn by itself, so the grids the autotile is given cover it and a cell around it: 3 by 3
		// cells, 4 by 4 corners at most. Rows padded from the map's first column would make a chunk
		// far to the right cost its column in ints, for every mask and every where-grid.
		final was = TileMap.defaultChunkSize;
		TileMap.defaultChunkSize = 4;
		final map = try builderFromSource(source('#m tilemap { tileset: plains size: 10, 6 legend { ".": grass, "d": dirt }
			terrain: ["..........", "..........", "..........", "..........", "..........", "........dd"] }')).buildTilemap("m") catch (e:Dynamic) {
			TileMap.defaultChunkSize = was;
			throw e;
		}
		TileMap.defaultChunkSize = was;
		final asked:Array<{grid:Array<Array<Int>>, where:Null<Array<Array<Int>>>}> = [];
		final tiles:TileMapTiles = @:privateAccess map.tiles;
		@:privateAccess map.tiles = {
			autotile: (name, grid, where, x0, y0) -> {
				asked.push({grid: grid, where: where});
				return tiles.autotile(name, grid, where, x0, y0);
			},
			autotileFormat: tiles.autotileFormat,
			frames: tiles.frames,
			metadata: tiles.metadata,
		};
		map.cull(72, 40, 8, 8); // the last chunk's own pixels: no neighbour within a tile of the view
		@:privateAccess map.drawDirty(true);
		Assert.isFalse(@:privateAccess map.chunks[5].dirty, "the last chunk is drawn");
		Assert.isTrue(@:privateAccess map.chunks[4].dirty && @:privateAccess map.chunks[2].dirty, "and no other");
		Assert.isTrue(asked.length > 0, "the dirt's autotile is drawn");
		for (a in asked) {
			Assert.isTrue(intsOf(a.grid) <= 16, 'the mask holds the chunk and a cell around it: ' + intsOf(a.grid) + ' ints for 3 by 3 cells');
			Assert.isTrue(intsOf(a.where) <= 16, 'the positions drawn are the chunk\'s own: ' + intsOf(a.where) + ' ints for 4 by 4 corners');
		}
	}

	@Test
	public function testRiseLookupsAlongACliffGrowWithItsLength() {
		#if MULTIANIM_ALLOC_TRACK
		// A cliff 62 cells long of two side pieces taken in turn: every cell's piece is numbered from
		// the run's start, which must be found once a run, not by walking back from every cell.
		final width = 64;
		final map = builderFromSource(source('#m tilemap { tileset: plains size: $width, 2 legend { ".": grass }
			terrain: ["' + StringTools.rpad("", ".", width) + '", "' + StringTools.rpad("", ".", width) + '"]
			levels: ["0' + StringTools.rpad("", "2", width - 2) + '0", "' + StringTools.rpad("", "0", width) + '"] }',
			'rise 2 { side: "stairs", "flower" span: 1 }')).buildTilemap("m");
		TileMap.riseLookups = 0;
		map.redraw();
		final lookups = TileMap.riseLookups;
		final budget = 8 * width * 2;
		Assert.isTrue(lookups <= budget, 'a few lookups a cell: $lookups for ' + (width * 2) + ' cells, the budget is $budget');
		Assert.equals(2, map.sideAt(30, 1), "the side is there");
		#else
		Assert.pass("counts need MULTIANIM_ALLOC_TRACK");
		#end
	}

	@Test
	public function testASheetIsAskedForACellOnceNotForEveryCellDrawn() {
		// Six flowers in a layer, and the plateau's side of three cells: the frames of a name are
		// looked up once as the map reads its rows, not for every cell that shows them.
		final flowers = cellsDrawn(build('#m tilemap {
			tileset: plains
			size: 4, 3
			legend { ".": grass }
			terrain: ["....", "....", "...."]
			layer deco { legend { "f": flower } rows: ["ffff", "ff  ", "    "] }
		}'));
		Assert.equals(1, flowers.filter(n -> n == "flower").length, 'flower asked for once, got ' + flowers.filter(n -> n == "flower").length + ' times');
		final plateau = cellsDrawn(build(PLATEAU));
		Assert.equals(1, plateau.filter(n -> n == "face").length, 'the side piece asked for once, got ' + plateau.filter(n -> n == "face").length + ' times');
	}

	@Test
	public function testCellsWithTheSameMetadataShareOneSettings() {
		// Most cells are the same combination of terrain, side and layer cells: one settings
		// object serves them all, made once a combination, not once a cell.
		final map = build('#m tilemap { tileset: plains size: 3, 1 legend { ".": grass, "d": dirt } terrain: [".d."] }');
		Assert.isTrue(map.metadataAt(0, 0) == map.metadataAt(2, 0), "two grass cells read the same settings object");
		Assert.isFalse(map.metadataAt(0, 0) == map.metadataAt(1, 0), "the dirt cell its own");
		Assert.equals(1, map.metadataAt(2, 0).getIntOrDefault("cost", 0));
		Assert.equals(2, map.metadataAt(1, 0).getIntOrDefault("cost", 0));
	}

	@Test
	public function testReadingACellsSideOrMetadataDrawsNoTiles() {
		// A game that reads the whole map (pathfinding) must not draw the whole map: what a cell is
		// (its side, its metadata) is worked out without building its chunk's tiles.
		final map = chunked('levels: ["0000000000", "0000000000", "0000000000", "0000000000", "0000000010", "0000000000"]', "", true);
		final asked = recordAutotiles(map);
		Assert.equals(1, map.sideAt(8, 5), "the side below the raised cell, in the last chunk");
		Assert.isTrue(map.metadataAt(8, 5).getBoolOrDefault("wall", false), "with the rise's metadata");
		Assert.equals(1, map.metadataAt(9, 5).getIntOrDefault("cost", 0), "and the grass's beside it");
		Assert.equals(0, asked.length, "no autotile drawn for a read");
		Assert.equals(0, groundOf(map, 5).length, "nothing on the chunk's ground");
		@:privateAccess map.drawDirty(false);
		Assert.isTrue(asked.length > 0, "drawn when the map is drawn");
		Assert.equals(1, map.sideAt(8, 5), "and the same side then");
	}

	// ===== Chunk borders =====

	/** A map drawn whole into a texture its size: the pixels on screen, whatever its chunks. **/
	static function pixelsOf(map:TileMap):hxd.Pixels {
		final scene = new h2d.Scene();
		scene.addChild(map);
		map.cullNone();
		map.redraw();
		final texture = new h3d.mat.Texture(map.width * map.tileSize, map.height * map.tileSize, [Target]);
		texture.clear(0xFF00FF);
		map.drawTo(texture);
		final pixels = texture.capturePixels();
		texture.dispose();
		map.remove();
		scene.dispose();
		pixels.convert(BGRA);
		return pixels;
	}

	/** Where a map drawn in chunks of `chunkSize` looks different from the same map in one chunk: the pixels that differ and the first of them, or null. **/
	static function chunkBorderDifference(source:String, chunkSize:Int):Null<String> {
		final map = builderFromSource(source).buildTilemap("m");
		map.setChunkSize(chunkSize);
		final chunked = pixelsOf(map);
		map.setChunkSize(map.width > map.height ? map.width : map.height);
		final whole = pixelsOf(map);
		var differ = 0;
		var first = "";
		for (y in 0...whole.height)
			for (x in 0...whole.width)
				if (chunked.getPixel(x, y) != whole.getPixel(x, y)) {
					if (differ == 0)
						first = 'pixel $x, $y (cell ' + Std.int(x / map.tileSize) + ', ' + Std.int(y / map.tileSize) + ')';
					differ++;
				}
		return differ == 0 ? null : '$differ pixels differ, the first at $first';
	}

	static function rows(row:String, count:Int):String {
		return [for (_ in 0...count) '"$row"'].join(", ");
	}

	@Test
	public function testChunkBordersDrawTheSameAsOneChunk() {
		// Maps of 8 by 8 cells drawn in chunks of 4 and in one chunk must look the same. A corner
		// autotile's tile sits half a cell up and left of its corner, so a chunk's first column and
		// row of corners reach over the last column and row of the chunk before it: whatever that
		// chunk drew on its cells there (layer cells, sides, a terrain of cells above an autotile
		// one, an object reaching across) must still be drawn over the next chunk's terrain.
		final dirt = '#m tilemap { tileset: plains size: 8, 8 legend { "d": dirt } terrain: [' + rows("dddddddd", 8) + ']';
		Assert.isNull(chunkBorderDifference(source(dirt + ' layer deco { legend { "f": flower } rows: [' + rows("   f    ", 3) + ', "ffffffff", ' + rows("   f    ", 4) + '] } }'), 4),
			"a layer's cells on the last column and row of a chunk are drawn over the next chunk's terrain");
		Assert.isNull(chunkBorderDifference(source(dirt + ' levels: [' + rows("00000000", 2) + ', "11111111", ' + rows("00000000", 5) + '] }'), 4),
			"a side landing on the last row of a chunk is drawn over the next chunk's terrain");
		Assert.isNull(chunkBorderDifference(source('#m tilemap { tileset: plains size: 8, 8 legend { "s": stone } terrain: [' + rows("ssssssss", 8) + '] }',
			'terrain stone { cells: "roof" }'), 4),
			"a terrain of cells above autotile terrains is drawn over every chunk's autotiles under it");
		Assert.isNull(chunkBorderDifference(source('#m tilemap { tileset: plains size: 8, 8 legend { ".": grass } terrain: [' + rows("........", 8) + ']
			layer a { legend { "f": flower } rows: ["        ", "    f   ", ' + rows("        ", 6) + '] }
			layer b { legend { "t": tree } rows: [' + rows("        ", 2) + ', "   t    ", ' + rows("        ", 5) + '] } }',
			'cell tree { size: 2, 2 draw: under }'), 4),
			"a later layer's object reaching into the next chunk is drawn over an earlier layer's cell there");
	}

	// ===== Objects of several cells and culling =====

	@Test
	public function testAnObjectReachingIntoTheViewIsDrawnWithItsChunk() {
		// A pole four cells tall stands on row 8, in the third row of chunks of 4, and reaches up to
		// row 5. A view of rows 0 to 5 sees its top, so the chunk it stands in is shown and drawn.
		final was = TileMap.defaultChunkSize;
		TileMap.defaultChunkSize = 4;
		final map = try builderFromSource(source('#m tilemap { tileset: plains size: 4, 12 legend { ".": grass } terrain: [' + rows("....", 12) + ']
			layer props { legend { "p": pole } rows: [' + rows("    ", 8) + ', " p  ", ' + rows("    ", 3) + '] } }',
			'cell pole { size: 1, 4 }', 'pole: 0, 0, 8, 32')).buildTilemap("m") catch (e:Dynamic) {
			TileMap.defaultChunkSize = was;
			throw e;
		}
		TileMap.defaultChunkSize = was;
		Assert.equals("pole", map.cellAt("props", 1, 5), "the pole covers row 5");
		map.cull(0, 0, 32, 48); // rows 0 to 5
		@:privateAccess map.drawDirty(true); // as sync does, with the view
		Assert.isTrue(map.isChunkVisible(0, 2), "the chunk the pole stands in is shown: the pole's top is in view");
		final objects:Array<h2d.Object> = @:privateAccess map.chunks[2].objects;
		Assert.equals(1, objects.length, "and the pole is drawn");
		Assert.isTrue(objects.length == 1 && objects[0].visible, "and shown");
	}

	@Test
	public function testAnObjectAmongTheActorsGoesWithItsChunk() {
		final map = chunked('layer props { legend { "t": tree } rows: [' + rows("          ", 5) + ', "        t "] }', 'cell tree { size: 2, 2 }');
		final tree:h2d.Object = (@:privateAccess map.chunks[5].objects : Array<h2d.Object>)[0];
		Assert.isTrue(tree.visible);
		map.cull(0, 0, 1, 1);
		Assert.isFalse(map.isChunkVisible(2, 1));
		Assert.isFalse(tree.visible, "the tree is hidden with its chunk, out of view");
		map.setCell("props", 8, 5, " ");
		map.setCell("props", 8, 5, "t");
		map.redraw();
		final again:h2d.Object = (@:privateAccess map.chunks[5].objects : Array<h2d.Object>)[0];
		Assert.isFalse(again.visible, "drawn while its chunk is out of view, it starts hidden");
		map.cullNone();
		Assert.isTrue(again.visible, "and is shown with its chunk");
	}

	// ===== What a draw costs =====

	@Test
	public function testMergedMetadataIsKeyedWithoutStrings() {
		#if MULTIANIM_ALLOC_TRACK
		// Every cell has the stairs' metadata over its terrain's: a merged combination, looked up
		// for every cell drawn or worked out. The lookup's key is not a string built per cell.
		final map = builderFromSource(source('#m tilemap { tileset: plains size: 8, 2 legend { ".": grass, "d": dirt } terrain: ["d.d.d.d.", ".d.d.d.d"]
			layer s { legend { "s": stairs } rows: ["ssssssss", "ssssssss"] } }')).buildTilemap("m");
		TileMap.metadataKeyStrings = 0;
		map.redraw(); // its first draw
		Assert.equals(0, TileMap.metadataKeyStrings, 'strings built for metadata keys: ' + TileMap.metadataKeyStrings + ' for 16 cells');
		Assert.isTrue(map.metadataAt(1, 0).getBoolOrDefault("climb", false), "the stairs' metadata");
		Assert.equals(1, map.metadataAt(1, 0).getIntOrDefault("cost", 0), "over the grass's");
		Assert.equals(2, map.metadataAt(0, 0).getIntOrDefault("cost", 0), "or the dirt's");
		Assert.isTrue(map.metadataAt(0, 0) == map.metadataAt(2, 0), "one settings object a combination");
		#else
		Assert.pass("counts need MULTIANIM_ALLOC_TRACK");
		#end
	}

	@Test
	public function testACliffsRiseIsLookedUpOnceACellInAnyChunkSize() {
		#if MULTIANIM_ALLOC_TRACK
		// A cliff 62 cells long of two side pieces taken in turn. Each cell's rise is looked up once
		// (a row's first and last cell once more, for its neighbour outside the scan), and a chunk
		// along the run finds where the run starts without walking back to it.
		final width = 64;
		final src = source('#m tilemap { tileset: plains size: $width, 2 legend { ".": grass }
			terrain: ["' + StringTools.rpad("", ".", width) + '", "' + StringTools.rpad("", ".", width) + '"]
			levels: ["0' + StringTools.rpad("", "2", width - 2) + '0", "' + StringTools.rpad("", "0", width) + '"] }',
			'rise 2 { side: "stairs", "flower" span: 1 }');
		for (size in [32, 4]) {
			final map = builderFromSource(src).buildTilemap("m");
			map.setChunkSize(size);
			// the cells each chunk scans: its own and the longest side's span around, inside the map,
			// and two more a row
			final span:Int = @:privateAccess map.maxSpan();
			var budget = 0;
			for (c in @:privateAccess map.chunks) {
				final r = c.rect;
				final rowsIn = (r.y1 + span < map.height ? r.y1 + span : map.height) - (r.y0 - span > 0 ? r.y0 - span : 0);
				final colsIn = (r.x1 + span < map.width ? r.x1 + span : map.width) - (r.x0 - span > 0 ? r.x0 - span : 0);
				budget += rowsIn * (colsIn + 2);
			}
			TileMap.riseLookups = 0;
			map.redraw();
			Assert.isTrue(TileMap.riseLookups <= budget, 'chunks of $size: ' + TileMap.riseLookups + ' rise lookups, one a cell scanned is $budget');
			Assert.equals(2, map.sideAt(30, 1), "the side is there");
		}
		#else
		Assert.pass("counts need MULTIANIM_ALLOC_TRACK");
		#end
	}

	@Test
	public function testAStepTowardANeighbourIsNotMadeEachTime() {
		Assert.isTrue(TileMap.towardStep("up") == TileMap.towardStep("up"), "the same step every time, not a new object");
		Assert.isTrue(TileMap.towardStep("down") == TileMap.towardStep("sideways"), "down is the default");
		Assert.equals(-1, TileMap.towardStep("left").dx);
		Assert.equals(1, TileMap.towardStep("down").dy);
	}

	@Test
	public function testOnlyTheChunksInViewAreLookedAtForDrawing() {
		#if MULTIANIM_ALLOC_TRACK
		// 256 chunks, all waiting to be drawn, and a view of one: a frame looks at the chunks in
		// view, not at every chunk of the map while some far one is still undrawn.
		final was = TileMap.defaultChunkSize;
		TileMap.defaultChunkSize = 4;
		final row = StringTools.rpad("", ".", 64);
		final map = try builderFromSource(source('#m tilemap { tileset: plains size: 64, 64 legend { ".": grass } terrain: [' + rows(row, 64) + '] }'))
			.buildTilemap("m") catch (e:Dynamic) {
			TileMap.defaultChunkSize = was;
			throw e;
		}
		TileMap.defaultChunkSize = was;
		map.cull(0, 0, 16, 16);
		@:privateAccess map.drawDirty(true);
		Assert.isFalse(@:privateAccess map.chunks[0].dirty, "the chunk in view is drawn");
		Assert.isTrue(@:privateAccess map.chunks[255].dirty, "the far one waits");
		TileMap.chunkChecks = 0;
		for (_ in 0...10)
			@:privateAccess map.drawDirty(true);
		Assert.isTrue(TileMap.chunkChecks <= 10 * 4, 'chunks looked at in 10 frames: ' + TileMap.chunkChecks + ', the view reaches 1');
		#else
		Assert.pass("counts need MULTIANIM_ALLOC_TRACK");
		#end
	}

	@Test
	public function testMetadataStillMergesWhenCombinationsOverflowAnInt() {
		// Five layers of fifty characters each: more combinations of metadata sources than an Int
		// holds, so the key is a string there; the cells' metadata merges and is shared as with an
		// Int key.
		final chars = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWX";
		final legend = [for (i in 0...chars.length) ('"' + chars.charAt(i) + '": stairs')].join(", ");
		final layers = [for (l in 0...5) ('layer l$l { legend { $legend } rows: ["' + chars.charAt(l) + chars.charAt(l) + chars.charAt(l + 10) + '"] }')].join("\n");
		final map = builderFromSource(source('#m tilemap { tileset: plains size: 3, 1 legend { ".": grass, "d": dirt } terrain: ["..d"] $layers }'))
			.buildTilemap("m");
		Assert.isFalse(@:privateAccess map.intMetadataKeys, "precondition: the combinations do not fit an Int");
		#if MULTIANIM_ALLOC_TRACK
		TileMap.metadataKeyStrings = 0;
		#end
		map.redraw();
		#if MULTIANIM_ALLOC_TRACK
		Assert.isTrue(TileMap.metadataKeyStrings > 0, "keyed by strings");
		#end
		Assert.isTrue(map.metadataAt(0, 0).getBoolOrDefault("climb", false), "the stairs' metadata");
		Assert.equals(1, map.metadataAt(0, 0).getIntOrDefault("cost", 0), "over the grass's");
		Assert.equals(2, map.metadataAt(2, 0).getIntOrDefault("cost", 0), "over the dirt's");
		Assert.isTrue(map.metadataAt(0, 0) == map.metadataAt(1, 0), "the same combination shares one settings object");
		Assert.isFalse(map.metadataAt(0, 0) == map.metadataAt(2, 0), "another has its own");
	}

	@Test
	public function testAnImageBiggerThanItsCellWidensTheView() {
		// A layer's name with no tileset cell is a cell of one, drawn from its top-left; this one is
		// 8x40, five cells tall. Placed on row 3, the last of the first chunk of 4, it reaches down to
		// row 7, so a view of rows 6 and 7 shows the first chunk, which draws it.
		final was = TileMap.defaultChunkSize;
		TileMap.defaultChunkSize = 4;
		final map = try builderFromSource(source('#m tilemap { tileset: plains size: 4, 12 legend { ".": grass } terrain: [' + rows("....", 12) + ']
			layer props { legend { "p": post } rows: [' + rows("    ", 3) + ', " p  ", ' + rows("    ", 8) + '] } }', "", 'post: 0, 0, 8, 40'))
			.buildTilemap("m") catch (e:Dynamic) {
			TileMap.defaultChunkSize = was;
			throw e;
		}
		TileMap.defaultChunkSize = was;
		Assert.equals(4, @:privateAccess map.objectReach, "the image reaches 4 cells below its cell");
		map.cull(0, 50, 32, 10); // rows 6 and 7
		Assert.isTrue(map.isChunkVisible(0, 0), "the chunk the post's cell is in is shown: its image is in view");
	}

	/** Where an object comes in a depth-first walk of `root`, the order Heaps draws them in; -1 when it is not under it. **/
	static function drawIndex(root:h2d.Object, target:h2d.Object):Int {
		var index = 0;
		function walk(o:h2d.Object):Bool {
			if (o == target)
				return true;
			index++;
			for (child in o)
				if (walk(child))
					return true;
			return false;
		}
		return walk(root) ? index : -1;
	}

	@Test
	public function testEdgesAreDrawnUnderEveryChunksSides() {
		// A plateau across the map: every chunk draws its rim's edge and the side below it. A corner
		// edge tile reaches half a cell back into the chunk before, so every chunk's edges are
		// under every chunk's sides, as when the map is drawn in one piece.
		final map = chunked('levels: ["0000000000", "1111111111", "0000000000", "0000000000", "0000000000", "0000000000"]');
		final ground:h2d.Object = @:privateAccess map.ground;
		final edgePass:Int = @:privateAccess map.edgePass;
		final sidePass:Int = @:privateAccess map.sidePass;
		final chunks = @:privateAccess map.chunks;
		for (sides in 0...3)
			for (edges in 0...3) {
				final sidePart = chunks[sides].parts[sidePass];
				final edgePart = chunks[edges].parts[edgePass];
				Assert.isTrue(sidePart != null && edgePart != null, 'precondition: chunks $edges and $sides draw edges and sides');
				if (sidePart == null || edgePart == null)
					continue;
				final edgeAt = drawIndex(ground, edgePart);
				final sideAt = drawIndex(ground, sidePart);
				Assert.isTrue(edgeAt >= 0 && sideAt >= 0, 'both drawn on the ground: edges at $edgeAt, sides at $sideAt');
				Assert.isTrue(edgeAt < sideAt, 'chunk $edges\'s edges (at $edgeAt) under chunk $sides\'s sides (at $sideAt)');
			}
	}

	// ===== Fills: tilemap(fill(…)) =====

	static inline var FILL_FIXTURE = "test/examples/165-tilemapFill/tilemapFill.manim";

	/** Terrains of the two autotile formats plains has not (its own: grass of cells, dirt and water corner, water animated). **/
	static final FILL_AUTOTILES = '
		#moss autotile { format: blob47 tileSize: 8 demo: #224422, #448844 }
		#path autotile { format: cross tileSize: 8 demo: #AA8844, #CCAA66 }
	';

	static final FILL_TERRAINS = 'terrain moss { autotile: moss } terrain path { autotile: path }';

	/** The written map a fill stands for: `cols` by `rows` cells of `terrain` in a ring of none. **/
	static function ringMap(name:String, tileset:String, terrain:String, cols:Int, rows:Int):String {
		final ring = '"' + StringTools.rpad("", " ", cols + 2) + '"';
		final inside = '" ' + StringTools.rpad("", "x", cols) + ' "';
		final rowsOf = [for (cy in 0...rows + 2) cy == 0 || cy == rows + 1 ? ring : inside].join(", ");
		return '#$name tilemap { tileset: $tileset size: ' + (cols + 2) + ', ' + (rows + 2) + ' legend { "x": $terrain, " ": none } terrain: [$rowsOf] }\n';
	}

	/** The first tile map in a built programmable. **/
	static function tilemapIn(root:h2d.Object):Null<TileMap> {
		for (child in root) {
			if (Std.isOfType(child, TileMap))
				return cast child;
			final found = tilemapIn(child);
			if (found != null)
				return found;
		}
		return null;
	}

	/** `pixelsOf` a map where it is placed, at its own (0, 0), and put back: a fill follows its parameters while it is placed. **/
	static function pixelsInPlace(map:TileMap):hxd.Pixels {
		final parent = map.parent;
		final index = parent != null ? parent.getChildIndex(map) : -1;
		final x = map.x;
		final y = map.y;
		map.setPosition(0, 0);
		final pixels = pixelsOf(map);
		map.setPosition(x, y);
		if (parent != null)
			parent.addChildAt(map, index);
		return pixels;
	}

	/** Where two maps differ: their size, a cell's terrain or their pixels; null when they are the same. **/
	static function difference(a:Null<TileMap>, b:Null<TileMap>):Null<String> {
		if (a == null || b == null)
			return "no map";
		if (a.width != b.width || a.height != b.height)
			return a.width + 'x' + a.height + ' and ' + b.width + 'x' + b.height;
		for (cy in 0...a.height)
			for (cx in 0...a.width)
				if (a.terrainAt(cx, cy) != b.terrainAt(cx, cy))
					return 'column $cx, row $cy is ' + a.terrainAt(cx, cy) + ' and ' + b.terrainAt(cx, cy);
		final pa = pixelsInPlace(a);
		final pb = pixelsInPlace(b);
		var differ = 0;
		var first = "";
		for (y in 0...pa.height)
			for (x in 0...pa.width)
				if (pa.getPixel(x, y) != pb.getPixel(x, y)) {
					if (differ == 0)
						first = 'pixel $x, $y';
					differ++;
				}
		return differ == 0 ? null : '$differ pixels differ, the first at $first';
	}

	static function builderErrorOf(fn:() -> Void):Null<BuilderError> {
		try {
			fn();
			return null;
		} catch (e:BuilderError) {
			return e;
		}
	}

	@Test
	public function testAFillIsTheWrittenMapItStandsFor() {
		// a terrain of cells and one of each autotile format: its edges drawn as a written map's, in its ring of none
		for (terrain in ["grass", "dirt", "water", "moss", "path"]) {
			final builder = builderFromSource(source(FILL_AUTOTILES + ringMap("m", "plains", terrain, 3, 2)
				+ "#p programmable() { tilemap(fill(plains, terrain: " + terrain + ", cols: 3, rows: 2)): 4, 6 }", FILL_TERRAINS));
			final fill = tilemapIn(builder.buildWithParameters("p", new Map()).object);
			Assert.notNull(fill, terrain);
			if (fill == null)
				continue;
			Assert.equals(4.0, fill.x, "placed as tilemap(name) is: its cell (0, 0) at the element's position");
			Assert.equals(6.0, fill.y);
			Assert.equals("fill(plains)", fill.mapName);
			Assert.isNull(fill.terrainAt(0, 0), "a ring of none");
			Assert.equals(terrain, fill.terrainAt(1, 1), "the terrain a cell in");
			Assert.isNull(difference(fill, builder.buildTilemap("m")), '$terrain: a fill draws as the written map');
		}
		// the comparison sees the pixels: the same cells of a terrain drawn with another autotile differ
		final other = builderFromSource(source(FILL_AUTOTILES + "#other tileset { tileSize: 8 atlas: \"fp\" terrain dirt { autotile: moss } }\n"
			+ ringMap("m", "other", "dirt", 3, 2) + "#p programmable() { tilemap(fill(plains, terrain: dirt, cols: 3, rows: 2)): 0, 0 }"));
		final control = difference(tilemapIn(other.buildWithParameters("p", new Map()).object), other.buildTilemap("m"));
		Assert.notNull(control);
		Assert.stringContains("pixels differ", control ?? "");
	}

	@Test
	public function testAFillFollowsItsParameters() {
		final builder = builderFromSource(source(FILL_AUTOTILES + ringMap("big", "plains", "moss", 5, 1)
			+ "#p programmable(terrain:string=dirt, cols:uint=3, rows:uint=2) {
				tilemap(fill(plains, terrain: $terrain, cols: $cols, rows: $rows)): 0, 0
			}", FILL_TERRAINS));
		final r = builder.buildWithParameters("p", new Map(), null, null, true);
		final map = tilemapIn(r.object);
		Assert.notNull(map);
		if (map == null)
			return;
		Assert.equals(5, map.width, "cols + 2");
		Assert.equals(4, map.height, "rows + 2");
		r.setParameter("cols", 6);
		Assert.isTrue(map == tilemapIn(r.object), "made again in place: the same map");
		Assert.equals(8, map.width);
		Assert.equals("dirt", map.terrainAt(6, 2));
		r.beginUpdate();
		r.setParameter("terrain", "moss");
		r.setParameter("cols", 5);
		r.setParameter("rows", 1);
		r.endUpdate();
		Assert.equals("moss", map.terrainAt(1, 1));
		Assert.isNull(difference(map, builder.buildTilemap("big")), "drawn as the written map of its new terrain and size");
		// the same values leave it as it is, a cell the game changed with it
		map.setTerrain(2, 1, " ");
		builder.refillTilemap(map, "moss", 5, 1);
		Assert.isNull(map.terrainAt(2, 1));
		// a fill of literals only is not followed: nothing tracked
		final fixed = builderFromSource(source("#q programmable(n:uint=1) { tilemap(fill(plains, terrain: dirt, cols: 2, rows: 2)): 0, 0 }"))
			.buildWithParameters("q", new Map(), null, null, true);
		final ctx = fixed.incrementalContext;
		if (ctx != null)
			Assert.isFalse(@:privateAccess ctx.trackedByParam.keys().hasNext(), "nothing to follow");
	}

	@Test
	public function testAFillInARepeat() {
		// a loop variable is fixed at build time: a repeat of fills gives each its size, and the
		// programmable's own parameter is still followed
		final r = builderFromSource(source("#p programmable(terrain:string=dirt) {
				repeatable($i, step(2, dx: 40)) { tilemap(fill(plains, terrain: $terrain, cols: $i + 1, rows: 1)): 0, 0 }
			}")).buildWithParameters("p", new Map(), null, null, true);
		final maps:Array<TileMap> = [];
		function walk(o:h2d.Object)
			for (c in o)
				if (Std.isOfType(c, TileMap)) maps.push(cast c) else walk(c);
		walk(r.object);
		Assert.same([3, 4], [for (m in maps) m.width]);
		final ctx = r.incrementalContext;
		if (ctx != null)
			Assert.isFalse(@:privateAccess ctx.trackedByParam.exists("i"), "a loop variable never changes: nothing tracked for it");
		r.setParameter("terrain", "water");
		Assert.same(["water", "water"], [for (m in maps) m.terrainAt(1, 1)]);
		Assert.same([3, 4], [for (m in maps) m.width]);
		// in a repeat whose count is a parameter the body is built as a whole, so a change of what only
		// the fill uses builds the repeat again, its maps made with the new terrain
		final counted = builderFromSource(source("#p programmable(terrain:string=dirt, n:uint=2) {
				repeatable($i, step($n, dx: 40)) { tilemap(fill(plains, terrain: $terrain, cols: 1, rows: 1)): 0, 0 }
			}")).buildWithParameters("p", new Map(), null, null, true);
		Assert.isNull(builderErrorOf(() -> counted.setParameter("terrain", "water")), "setParameter(terrain) builds the repeat again");
		final countedMaps:Array<TileMap> = [];
		function walkCounted(o:h2d.Object)
			for (c in o)
				if (Std.isOfType(c, TileMap)) countedMaps.push(cast c) else walkCounted(c);
		walkCounted(counted.object);
		Assert.same(["water", "water"], [for (m in countedMaps) m.terrainAt(1, 1)]);
	}

	@Test
	public function testFillErrors() {
		final ts = '#t tileset { tileSize: 8 atlas: "fp" terrain g { cells: "grass" } }\n';
		function parseError(fragment:String, element:String, ?pos:haxe.PosInfos) {
			final error = parseExpectingError(ts + "#p programmable() { " + element + ": 0, 0 }");
			Assert.notNull(error, 'expected an error with "$fragment"', pos);
			if (error != null)
				Assert.stringContains(fragment, error, pos);
		}
		parseError("cols: is 0; a fill is 1 cell or more a side", "tilemap(fill(t, terrain: g, cols: 0, rows: 2))");
		parseError("needs terrain:, cols: and rows:", "tilemap(fill(t, terrain: g, cols: 2))");
		parseError("terrain: given twice", "tilemap(fill(t, terrain: g, terrain: g, cols: 2, rows: 2))");
		parseError("expected terrain:, cols: or rows:", "tilemap(fill(t, terrain: g, cols: 2, rows: 2, size: 3))");
		Assert.isTrue(parseExpectingSuccess(ts + "#p programmable() { tilemap(fill): 0, 0 }"), "a map may still be named fill");

		function buildError(programmable:String, ?params:Map<String, Dynamic>):Null<BuilderError> {
			final builder = builderFromSource(source(programmable));
			return builderErrorOf(() -> builder.buildWithParameters("p", params ?? new Map()));
		}
		final unknown = buildError("#p programmable() { tilemap(fill(plains, terrain: lava, cols: 2, rows: 2)): 0, 0 }");
		Assert.equals("tilemap_terrain", unknown?.code);
		Assert.stringContains("tilemap(fill(plains, terrain: lava, cols: 2, rows: 2)): tileset plains has no terrain lava (grass, dirt, water)", unknown?.message ?? "");
		final small = buildError("#p programmable(cols:int=3) { tilemap(fill(plains, terrain: dirt, cols: $cols, rows: 2)): 0, 0 }", ["cols" => 0]);
		Assert.equals("tilemap_size", small?.code);
		Assert.stringContains("a fill is 1 cell or more a side", small?.message ?? "");
		final missing = buildError("#p programmable() { tilemap(fill(nowhere, terrain: dirt, cols: 2, rows: 2)): 0, 0 }");
		Assert.equals("missing_ref", missing?.code);
		Assert.stringContains("tilemap(fill(nowhere", missing?.message ?? "");

		// a parameter changed to a terrain the tileset has not is refused, and the map stays as it was
		final r = builderFromSource(source("#p programmable(terrain:string=dirt) { tilemap(fill(plains, terrain: $terrain, cols: 2, rows: 2)): 0, 0 }"))
			.buildWithParameters("p", new Map(), null, null, true);
		final refused = builderErrorOf(() -> r.setParameter("terrain", "lava"));
		Assert.equals("tilemap_terrain", refused?.code);
		Assert.equals("dirt", tilemapIn(r.object)?.terrainAt(1, 1));
	}

	@Test
	public function testAFillOfAnImportedTileset() {
		final builder = builderFromSource('import "test/examples/155-tilemap/tilemap.manim" as "tiles"\n'
			+ ringMap("m", "external(tiles), plains", "dirt", 3, 2)
			+ "#p programmable() { tilemap(fill(external(\"tiles\"), plains, terrain: dirt, cols: 3, rows: 2)): 0, 0 }");
		final map = tilemapIn(builder.buildWithParameters("p", new Map()).object);
		Assert.equals("fill(external(tiles), plains)", map?.mapName);
		Assert.isNull(difference(map, builder.buildTilemap("m")), "drawn as a written map of the imported tileset");
	}

	@Test
	public function testALayersOwnSheetIsReadFromTheMapsFile() {
		// The tileset is the import's; the layer's sheet, props, is an atlas of the map's own file
		final builder = builderFromSource('import "test/examples/155-tilemap/tilemap.manim" as "tiles"\n'
			+ '#props atlas2("$TILESET_PNG") { skull: 16, 8, 8, 8 }\n'
			+ '#m tilemap { tileset: external(tiles), plains size: 2, 1 legend { ".": grass } terrain: [".."] '
			+ 'layer things { sheet: "props" legend { "s": skull } rows: ["s "] } }');
		var error:Null<String> = null;
		try {
			builder.buildTilemap("m").redraw();
		} catch (e:Dynamic) {
			error = Std.string(e);
		}
		Assert.isNull(error, "the layer's sheet is found in the file that writes the map, not in the tileset's");
	}

	@Test
	public function testAReloadMakesAFillAgainFromItsTileset() {
		// no rows to read: a hot reload of its file makes a fill again, of its terrain and size, from the
		// tileset as it is now (a codegen instance and game code keep their fills: nothing builds them again)
		final fill = "#p programmable() { tilemap(fill(plains, terrain: dirt, cols: 3, rows: 2)): 0, 0 }";
		final builder = builderFromSource(source(fill));
		final map = tilemapIn(builder.buildWithParameters("p", new Map()).object);
		Assert.notNull(map);
		if (map == null)
			return;
		// made from this builder's tileset already (a screen loaded again): left as it is, a change with it
		map.setTerrain(1, 1, " ");
		builder.refreshTilemap(map);
		Assert.isNull(map.terrainAt(1, 1), "made from this tileset: left as it is");
		final reloaded = builderFromSource(source(FILL_AUTOTILES + ringMap("m", "plains", "dirt", 3, 2) + fill, FILL_TERRAINS));
		TileMap.showing.push(map);
		TileMap.builderReplaced(map.sourceName, reloaded.refreshTilemap);
		TileMap.showing.remove(map);
		Assert.isTrue(map.tileset == reloaded.getTilesetDef("plains").def, "made again from the reloaded tileset");
		Assert.equals("dirt", map.terrainAt(1, 1), "of its terrain");
		Assert.isNull(difference(map, reloaded.buildTilemap("m")), "drawn as the reloaded file's written map");
	}

	@Test
	public function testAMapMadeFromRowsCodeGivesIsDrawnAsTheWrittenMap() {
		// a world worked out by the game: its rows and legend, no fill cleared cell by cell
		final written = '#m tilemap { tileset: plains size: 4, 3 legend { ".": grass, "d": dirt, "~": water, " ": none } terrain: ["..d ", ".dd~", "~~~~"] }';
		final builder = builderFromSource(source(written));
		final legend = ["." => "grass", "d" => "dirt", "~" => "water", " " => "none"];
		final map = builder.buildTilemapRows("plains", legend, ["..d ", ".dd~", "~~~~"]);
		Assert.equals(4, map.width);
		Assert.equals(3, map.height);
		Assert.equals("dirt", map.terrainAt(2, 0));
		Assert.isNull(map.terrainAt(3, 0), "none");
		Assert.isNull(difference(map, builder.buildTilemap("m")), "drawn as the written map of the same rows");

		Assert.equals("tilemap_size", builderErrorCode(() -> builder.buildTilemapRows("plains", ["." => "grass"], ["..", "..."])), "rows of different lengths");
		Assert.equals("tilemap_size", builderErrorCode(() -> builder.buildTilemapRows("plains", ["." => "grass"], [])), "no rows");
		Assert.equals("tilemap_legend", builderErrorCode(() -> builder.buildTilemapRows("plains", ["." => "grass"], [".x"])), "a character the legend has not");
		Assert.equals("tilemap_terrain", builderErrorCode(() -> builder.buildTilemapRows("plains", ["." => "lava"], [".."])), "a terrain the tileset has not");

		// a hot reload reads the same rows against the tileset as it is now
		final reloaded = builderFromSource(source(written));
		TileMap.showing.push(map);
		TileMap.builderReplaced(map.sourceName, reloaded.refreshTilemap);
		TileMap.showing.remove(map);
		Assert.isTrue(map.tileset == reloaded.getTilesetDef("plains").def, "made again from the reloaded tileset");
		Assert.equals("dirt", map.terrainAt(2, 0), "of the same rows");
	}

	@Test
	public function testAFillMadeAgainByAReloadIsRefilledFromTheReloadedTileset() {
		// a result the reload does not build again (codegen, reloadable = false) keeps its fill, which the
		// reload made again from the new tileset: a later change of its size stays on that tileset
		final fill = "#p programmable(cols:uint=3) { tilemap(fill(plains, terrain: dirt, cols: $cols, rows: 2)): 0, 0 }";
		final builder = builderFromSource(source(fill));
		final r = builder.buildWithParameters("p", new Map(), null, null, true);
		final map = tilemapIn(r.object);
		Assert.notNull(map);
		if (map == null)
			return;
		final reloaded = builderFromSource(source(FILL_AUTOTILES + fill, FILL_TERRAINS));
		final newTileset = reloaded.getTilesetDef("plains").def;
		TileMap.showing.push(map);
		TileMap.builderReplaced(map.sourceName, reloaded.refreshTilemap);
		TileMap.showing.remove(map);
		Assert.isTrue(map.tileset == newTileset, "precondition: the reload made it again from the reloaded tileset");

		r.setParameter("cols", 4);
		Assert.equals(6, map.width, "precondition: made again 4 wide");
		Assert.isTrue(map.tileset == newTileset, "the result's own refill uses the reloaded tileset, not the one it was built from");
		// codegen's factory still holds the builder it was made by
		builder.refillTilemap(map, "dirt", 5, 2);
		Assert.equals(7, map.width, "precondition: made again 5 wide");
		Assert.isTrue(map.tileset == newTileset, "a refill through the old builder uses the reloaded tileset too");
	}

	@Test
	public function testAFillIsTheSameFromTheBuilderAndFromCodegen() {
		final mp = new bh.test.MultiProgrammable(TestResourceLoader.createLoader(false));
		// fillFinal: sized by @finals over the parameters, which follow them on both backends
		for (name in ["fillHere", "fillImported", "fillFinal"]) {
			final built = BuilderTestBase.buildFromFile(FILL_FIXTURE, name, null, Incremental);
			final generated:Dynamic = switch name {
				case "fillHere": mp.fillHere.create();
				case "fillImported": mp.fillImported.create();
				default: mp.fillFinal.create();
			};
			final a = tilemapIn(built.object);
			final b = tilemapIn(generated);
			Assert.notNull(b, '$name: codegen places a bh.base.TileMap');
			Assert.isNull(difference(a, b), '$name: as built');
			final changes:Array<{param:String, value:Dynamic}> = [
				{param: "cols", value: 5},
				{param: "terrain", value: "water"},
				{param: "rows", value: 1},
				{param: "terrain", value: "grass"},
			];
			for (change in changes) {
				built.setParameter(change.param, change.value);
				generated.setParameter(change.param, change.value);
				Assert.isNull(difference(a, b), '$name: after ' + change.param + ' => ' + change.value);
			}
			Assert.isTrue(b == tilemapIn(generated), '$name: codegen makes it again in place');
			// cols 5 and rows 1 in a ring of none; fillFinal's (5 + 1) by (1 * 2)
			final byFinals = name == "fillFinal";
			for (map in [a, b]) {
				Assert.equals(byFinals ? 8 : 7, map?.width, '$name: width');
				Assert.equals(byFinals ? 4 : 3, map?.height, '$name: height');
				Assert.equals("grass", map?.terrainAt(1, 1));
			}
		}
	}

	// ===== A terrain among the actors (`draw: sorted`) =====

	static final WALLS = '
		#wallA autotile { format: blob47 tileSize: 8 demo: #AA4422, #CC8844 }
		#wallB autotile { format: blob47 tileSize: 8 demo: #CC6644, #EEAA66 }
		#wallEdge autotile { format: blob47 tileSize: 8 demo: #FFFF00, #FFFF00 }
	';

	/** A map of grass with a wall terrain drawn among the actors, in chunks of `chunkSize` (one chunk by default). **/
	static function wallMap(map:String, ?extraTileset:String = "", ?chunkSize:Int = 32, ?extraAtlas:String = ""):TileMap {
		final was = TileMap.defaultChunkSize;
		TileMap.defaultChunkSize = chunkSize;
		try {
			final built = builderFromSource(source(WALLS + map, 'terrain wall { autotile: wallA draw: sorted metadata { wall:bool => true } } ' + extraTileset,
				extraAtlas))
				.buildTilemap("m");
			TileMap.defaultChunkSize = was;
			built.redraw();
			return built;
		} catch (e:Dynamic) {
			TileMap.defaultChunkSize = was;
			throw e;
		}
	}

	/** A chunk's objects among the actors. **/
	static function standing(map:TileMap, ?chunk:Int = 0):Array<h2d.Object> {
		return (@:privateAccess map.chunks[chunk].objects : Array<h2d.Object>).filter(o -> o.parent == map.actors);
	}

	/** Tiles drawn under an object, in every TileGroup below it (an animated terrain's frames counted each). **/
	static function tilesUnder(o:h2d.Object):Int {
		var n = 0;
		for (child in o) {
			final g = Std.downcast(child, h2d.TileGroup);
			n += g != null ? g.count() : tilesUnder(child);
		}
		return n;
	}

	/** Tiles a map's first chunk drew on the ground, under the actors. **/
	static function groundTiles(map:TileMap):Int {
		var n = 0;
		for (o in groundOf(map, 0)) {
			final g = Std.downcast(o, h2d.TileGroup);
			n += g != null ? g.count() : tilesUnder(o);
		}
		return n;
	}

	/** The same map with the wall on the ground (`draw: ground`), drawn whole. **/
	static function wallMapOnTheGround(map:String, ?extraTileset:String = ""):TileMap {
		final built = builderFromSource(source(WALLS + map, 'terrain wall { autotile: wallA draw: ground } ' + extraTileset)).buildTilemap("m");
		built.redraw();
		return built;
	}

	static function actorAt(map:TileMap, y:Float):h2d.Object {
		final actor = new h2d.Object();
		actor.y = y;
		map.addActor(actor);
		return actor;
	}

	@Test
	public function testASortedTerrainStandsAmongTheActorsARowAnObject() {
		final text = '#m tilemap { tileset: plains size: 4, 4 legend { ".": grass, "w": wall } terrain: ["....", "wwww", "....", "...."] }';
		final map = wallMap(text);
		final rows = standing(map);
		Assert.equals(1, rows.length, "the wall's one row, among the actors");
		if (rows.length != 1)
			return;
		final row = rows[0];
		Assert.floatEquals(2 * 8 - 0.5, row.y, "sorted by the bottom of its cells, less half a pixel");
		Assert.equals(4, tilesUnder(row), "the row's four wall tiles are in it");
		// the terrains below it are still drawn under its cells, on the ground, as under any terrain after them
		Assert.equals(groundTiles(wallMapOnTheGround(text)) - 4, groundTiles(map), "the ground has every tile but the wall's");
		Assert.isTrue(map.metadataAt(1, 1).getBoolOrDefault("wall", false), "its metadata as any terrain's");
		// added in the wrong order on purpose: the sort puts them right
		final south = actorAt(map, 20); // feet on the row below
		final onLine = actorAt(map, 16); // feet on the row's bottom line
		final inside = actorAt(map, 12); // feet in the wall's own row
		final north = actorAt(map, 6); // feet on the row above
		@:privateAccess map.step(0);
		final at = map.actors.getChildIndex;
		Assert.isTrue(at(north) < at(row), "an actor on the row above is drawn before the wall: the wall hides it");
		Assert.isTrue(at(inside) < at(row), "and one inside the wall's row");
		Assert.isTrue(at(onLine) > at(row), "one exactly on the row's bottom line is drawn after it");
		Assert.isTrue(at(south) > at(row), "and one on the row below");
	}

	@Test
	public function testASortedRowAcrossAChunkBorderSortsByOneKey() {
		final map = wallMap('#m tilemap { tileset: plains size: 4, 4 legend { ".": grass, "w": wall } terrain: ["....", "wwww", "....", "...."] }', "", 2);
		final left = standing(map, 0);
		final right = standing(map, 1);
		Assert.equals(1, left.length, "the first chunk's half of the row");
		Assert.equals(1, right.length, "the second chunk's half");
		if (left.length == 1 && right.length == 1) {
			Assert.floatEquals(left[0].y, right[0].y, "both halves sort by the same key");
			Assert.equals(2, tilesUnder(left[0]));
			Assert.equals(2, tilesUnder(right[0]));
		}
	}

	@Test
	public function testAnAnimatedSortedTerrainShowsItsFramesInItsRow() {
		final map = wallMap('#m tilemap { tileset: plains size: 3, 3 legend { ".": grass, "l": lava } terrain: ["...", "lll", "..."] }',
			'terrain lava { autotile: wallA, wallB duration: 100 draw: sorted }');
		final rows = standing(map);
		Assert.equals(1, rows.length);
		// the water below it is animated too, drawn on the ground under the lava's cells
		final all:Array<{frames:Array<h2d.Object>}> = @:privateAccess map.chunks[0].animated;
		final animated = all.filter(a -> rows.length == 1 && a.frames[0].parent == rows[0]);
		Assert.equals(1, animated.length, "the lava's frames, run by its clock");
		if (rows.length != 1 || animated.length != 1)
			return;
		final first = animated[0].frames[0];
		final second = animated[0].frames[1];
		Assert.isTrue(first.parent == rows[0] && second.parent == rows[0], "both frames are in the row's object");
		Assert.isTrue(first.visible && !second.visible);
		@:privateAccess map.step(0.15);
		Assert.isTrue(!first.visible && second.visible, "the second frame after 150 ms of 100 a frame");
	}

	@Test
	public function testALayerCellOnASortedRowIsDrawnAfterIt() {
		// `draw: sorted` on a layer is what `draw: actors` was, the older word still taken
		final map = wallMap('#m tilemap { tileset: plains size: 4, 3 legend { ".": grass, "w": wall } terrain: ["....", "wwww", "...."]
			layer heads { draw: sorted legend { "f": flower } rows: ["    ", " f  ", "    "] }
			layer old { draw: actors legend { "f": flower } rows: ["    ", "  f ", "    "] } }');
		final objects = standing(map);
		Assert.equals(3, objects.length, "the row and the two cells on it");
		if (objects.length != 3)
			return;
		@:privateAccess map.step(0);
		final row = Lambda.find(objects, o -> o.y == 2 * 8 - 0.5);
		Assert.notNull(row, "the row's object");
		for (o in objects)
			if (o != row)
				Assert.isTrue(map.actors.getChildIndex(o) > map.actors.getChildIndex(row), "a cell standing on the row is drawn after it");
	}

	@Test
	public function testASortedTerrainsTransitionIsDrawnInItsRow() {
		// cells 1 and 2 of the row meet grass and nothing else; 0 and 3 touch the map's edge too
		final text = '#m tilemap { tileset: plains size: 4, 3 legend { ".": grass, "w": wall } terrain: ["....", "wwww", "...."] }';
		final map = wallMap(text, 'transition grass, wall { autotile: wallEdge }');
		final rows = standing(map);
		Assert.equals(1, rows.length);
		if (rows.length == 1)
			Assert.equals(4 + 2, tilesUnder(rows[0]), "the four wall tiles and the two of the transition, in the row");
		Assert.equals(groundTiles(wallMapOnTheGround(text, 'transition grass, wall { autotile: wallEdge }')) - 6, groundTiles(map), "none of them on the ground");
	}

	@Test
	public function testASortedTerrainLooksTheSameWithNoActors() {
		// a programmable's map nobody adds actors to: the rows stand over the ground as the terrain lay on it
		final rows = '["......", ".wwww.", ".w..w.", ".wwww.", "......"]';
		final sorted = builderFromSource(source(WALLS + '#m tilemap { tileset: plains size: 6, 5 legend { ".": grass, "w": wall } terrain: $rows }',
			'terrain wall { autotile: wallA draw: sorted }')).buildTilemap("m");
		final flat = builderFromSource(source(WALLS + '#m tilemap { tileset: plains size: 6, 5 legend { ".": grass, "w": wall } terrain: $rows }',
			'terrain wall { autotile: wallA }')).buildTilemap("m");
		Assert.equals(pixelHash(pixelsOf(flat)), pixelHash(pixelsOf(sorted)));
	}

	@Test
	public function testSortedTerrainErrors() {
		function expect(fragment:String, tileset:String, ?pos:haxe.PosInfos) {
			final error = parseExpectingError(WALLS + tileset);
			Assert.notNull(error, 'expected an error with "$fragment"', pos);
			if (error != null) Assert.stringContains(fragment, error, pos);
		}
		expect("draw: is ground", '#t tileset { tileSize: 8 atlas: "fp" terrain w { autotile: wallA draw: actors } }');
		expect("off the square grid", '#t tileset { grid: isometric, 32, 16 atlas: "fp" terrain w { cells: "grass" draw: sorted } }');
		expect("off the square grid", '#t tileset { grid: hex, 32, 28, pointy, odd atlas: "fp" terrain w { cells: "grass" draw: sorted } }');
		expect("drawn on the ground, under the actors", '#t tileset { tileSize: 8 atlas: "fp" terrain w { autotile: wallA draw: sorted } terrain g { cells: "grass" } }');
		Assert.isNull(parseExpectingError(WALLS + '#t tileset { tileSize: 8 atlas: "fp" terrain g { cells: "grass" draw: ground } terrain w { autotile: wallA draw: sorted } terrain v { cells: "grass" draw: sorted } }'),
			"ground terrains first, then the sorted ones, of cells or autotiles");
	}

	// ===== tileOffset on the square grid =====

	/** Where `moved` differs from `plain` drawn `dx`, `dy` pixels further: the count and the first, or null. **/
	static function offsetDifference(plain:hxd.Pixels, moved:hxd.Pixels, dx:Int, dy:Int):Null<String> {
		var differ = 0;
		var first = "";
		for (y in 0...moved.height)
			for (x in 0...moved.width) {
				final px = x - dx;
				final py = y - dy;
				if (px < 0 || py < 0 || px >= plain.width || py >= plain.height)
					continue;
				if (moved.getPixel(x, y) != plain.getPixel(px, py)) {
					if (differ == 0)
						first = 'pixel $x, $y';
					differ++;
				}
			}
		return differ == 0 ? null : '$differ pixels differ, the first at $first';
	}

	static final OFFSET_MAP = '
		#b47 autotile { format: blob47 tileSize: 8 demo: #AA4422, #CC8844 }
		#m tilemap { tileset: plains size: 6, 6 legend { ".": grass, "d": dirt, "b": bricks }
			terrain: ["......", ".ddb..", ".dbb..", "......", "......", "......"]
			levels:  ["000000", "000000", "000000", "001100", "000000", "000000"]
			layer props { legend { "t": tree, "f": flower, "r": roof } rows: ["     f", "   r  ", "      ", "      ", " t    ", "    f "] } }';

	@Test
	public function testATileOffsetMovesEveryTileOnTheSquareGrid() {
		// terrains of cells and of autotiles (corner and blob47), a level's edge and side, layer
		// cells under and over the actors and an object among them: every one moved alike
		final cells = 'terrain bricks { autotile: b47 } cell tree { size: 2, 2 }';
		final plain = pixelsOf(builderFromSource(source(OFFSET_MAP, cells)).buildTilemap("m"));
		final moved = pixelsOf(builderFromSource(source(OFFSET_MAP, cells + ' tileOffset: 3, -2')).buildTilemap("m"));
		Assert.isNull(offsetDifference(plain, moved, 3, -2), "the whole map drawn 3 px right and 2 up");
		Assert.notNull(offsetDifference(plain, moved, 0, 0), "and not where it was");
	}

	// ===== a terrain's own offset =====

	/** A map of one terrain, drawn with `terrainBody` (its tileset `tilesetBody`): 6 by 6, the terrain on the cells marked `x`. **/
	static function oneTerrainMap(terrainBody:String, tilesetBody:String, ?grid:String = "tileSize: 8"):hxd.Pixels {
		final src = '#fp atlas2("$TILESET_PNG") { grass: 32, 24, 8, 8, index: 0  grass: 32, 40, 8, 8, index: 1 }
			$WALLS
			#t tileset { $grid atlas: "fp" $tilesetBody terrain w { $terrainBody } }
			#m tilemap { tileset: t size: 6, 6 legend { ".": none, "x": w } terrain: ["......", ".xxx..", ".x.x..", ".xxx..", "....x.", "......"] }';
		return pixelsOf(builderFromSource(src).buildTilemap("m"));
	}

	@Test
	public function testATerrainOffsetMovesItsTilesAsATileOffsetWould() {
		// a terrain alone in its tileset, moved by its own offset, draws as the whole tileset moved
		final cases = [
			{what: "an autotile terrain", body: "autotile: wallA", grid: "tileSize: 8"},
			{what: "a terrain of cells (variants)", body: 'cells: "grass"', grid: "tileSize: 8"},
			{what: "a terrain drawn among the actors", body: "autotile: wallA draw: sorted", grid: "tileSize: 8"},
			{what: "an animated terrain", body: "autotile: wallA, wallB duration: 100000", grid: "tileSize: 8"},
			{what: "a terrain on the isometric grid", body: 'cells: "grass"', grid: "grid: isometric, 16, 8"},
		];
		for (c in cases) {
			final own = oneTerrainMap(c.body + " offset: 3, -2", "", c.grid);
			final whole = oneTerrainMap(c.body, "tileOffset: 3, -2", c.grid);
			Assert.isNull(offsetDifference(whole, own, 0, 0), c.what + ": its offset draws it as the tileset's tileOffset does");
			Assert.notNull(offsetDifference(oneTerrainMap(c.body, "", c.grid), own, 0, 0), c.what + ": and not where it was");
		}
	}

	@Test
	public function testATerrainOffsetLeavesTheOtherTerrainsWhereTheyAre() {
		// bricks moved 3 right and 2 up; the grass under them and around them stays
		final plain = pixelsOf(builderFromSource(source(OFFSET_MAP, 'terrain bricks { autotile: b47 } cell tree { size: 2, 2 }')).buildTilemap("m"));
		final moved = pixelsOf(builderFromSource(source(OFFSET_MAP, 'terrain bricks { autotile: b47 offset: 3, -2 } cell tree { size: 2, 2 }')).buildTilemap("m"));
		var differ = 0;
		var farDiffer = 0;
		for (y in 0...moved.height)
			for (x in 0...moved.width)
				if (moved.getPixel(x, y) != plain.getPixel(x, y)) {
					differ++;
					// the bricks are on cells (2..3, 1..2): pixels 16..31, 8..23, moved within 3 px
					if (x < 13 || x > 34 || y < 6 || y > 26) farDiffer++;
				}
		Assert.isTrue(differ > 0, "the bricks moved");
		Assert.equals(0, farDiffer, "nothing away from the bricks moved");
		final parsed = parseExpectingError('#t tileset { tileSize: 8 atlas: "fp" terrain g { cells: "grass" offset: 1, 1 offset: 2, 2 } }');
		Assert.notNull(parsed);
		if (parsed != null) Assert.stringContains("offset already set", parsed);
	}

	/** `smooth: yes` on a tilemap reaches every chunk it draws, those drawn later as they come into view too. */
	@Test
	public function testASmoothMapDrawsEveryChunkSmoothed() {
		final cells = 'terrain bricks { autotile: b47 } cell tree { size: 2, 2 }';
		final built = BuilderTestBase.buildFromSource(source(OFFSET_MAP, cells) + '
			#p programmable() {
				tilemap(m) {
					smooth: yes
					pos: 0, 0
				}
			}', "p");
		var map:Null<TileMap> = null;
		function find(o:h2d.Object)
			for (c in o)
				if (Std.isOfType(c, TileMap)) map = cast c else find(c);
		find(built.object);
		Assert.notNull(map, "a tile map");
		if (map == null)
			return;
		map.cullNone();
		map.redraw();
		@:privateAccess map.drawDirty(true);
		final seen:Array<String> = [];
		function walk(o:h2d.Object) {
			if (Std.isOfType(o, h2d.Drawable))
				seen.push(Std.string((cast o : h2d.Drawable).smooth));
			for (c in o)
				walk(c);
		}
		walk(map);
		Assert.isTrue(seen.length > 0, "the map draws something");
		Assert.equals(0, seen.filter(s -> s != "true").length, "every drawable of the map smoothed: " + seen.join(","));
	}

	/** `smooth` set back to null gives the drawn chunks back to their atlas page and the scene: none keeps the value it had. */
	@Test
	public function testASmoothMapSetBackToNullLeavesItsChunksSayingNothing() {
		final cells = 'terrain bricks { autotile: b47 } cell tree { size: 2, 2 }';
		final built = BuilderTestBase.buildFromSource(source(OFFSET_MAP, cells) + '
			#p programmable() {
				tilemap(m): 0, 0
			}', "p");
		var map:Null<TileMap> = null;
		function find(o:h2d.Object)
			for (c in o)
				if (Std.isOfType(c, TileMap)) map = cast c else find(c);
		find(built.object);
		Assert.notNull(map, "a tile map");
		if (map == null)
			return;
		map.cullNone();
		map.redraw();
		@:privateAccess map.drawDirty(true);
		map.smooth = true;
		map.smooth = null;
		final seen:Array<String> = [];
		function walk(o:h2d.Object) {
			if (Std.isOfType(o, h2d.Drawable))
				seen.push(Std.string((cast o : h2d.Drawable).smooth));
			for (c in o)
				walk(c);
		}
		walk(map);
		Assert.isTrue(seen.length > 0, "the map draws something");
		Assert.equals(0, seen.filter(s -> s != "null").length, "every drawable of the map says nothing: " + seen.join(","));
	}

	@Test
	public function testATileOffsetMovesThePictureNotWhereItSorts() {
		final rows = '["....", "wwww", "....", "...."] layer props { legend { "t": tree } rows: ["    ", "    ", "    ", " t  "] }';
		final plain = wallMap('#m tilemap { tileset: plains size: 4, 4 legend { ".": grass, "w": wall } terrain: $rows }', 'cell tree { size: 2, 2 }');
		final moved = wallMap('#m tilemap { tileset: plains size: 4, 4 legend { ".": grass, "w": wall } terrain: $rows }', 'cell tree { size: 2, 2 } tileOffset: 0, -8');
		final before = [for (o in standing(plain)) o.y];
		final after = [for (o in standing(moved)) o.y];
		before.sort(Reflect.compare);
		after.sort(Reflect.compare);
		Assert.same(before, after, "the wall's row and the tree sort where they did");
	}

	@Test
	public function testATallCellSortsWhereItStandsWithAnOffset() {
		// 8 px cells, frames two cells tall lifted a cell (tileOffset: 0, -8), as a 3/4 view's are. The
		// fountain on the wall's row 2 is drawn at y 8 to 24 and stands on that row: it sorts at 24,
		// after the row (23.5) and before a figure whose feet are on row 3
		final map = wallMap('#m tilemap { tileset: plains size: 4, 5 legend { ".": grass, "w": wall } terrain: ["....", "....", "wwww", "....", "...."]
			layer deco { legend { "f": fountain } rows: ["    ", "    ", " f  ", "    ", "    "] } }',
			'cell fountain { draw: sorted } tileOffset: 0, -8', 32, 'fountain: 0, 0, 8, 16');
		final objects = standing(map);
		final row = Lambda.find(objects, o -> o.y == 3 * 8 - 0.5);
		final fountain = Lambda.find(objects, o -> o != row);
		Assert.notNull(row, "the wall's row");
		Assert.notNull(fountain, "the fountain among the actors");
		if (row == null || fountain == null)
			return;
		Assert.floatEquals(24, fountain.y, "sorted at the bottom of the row it stands on, where its picture ends too");
		final figure = actorAt(map, 28); // feet on row 3, in front of the fountain
		@:privateAccess map.step(0);
		final at = map.actors.getChildIndex;
		Assert.isTrue(at(fountain) > at(row), "the fountain is drawn over its wall row");
		Assert.isTrue(at(figure) > at(fountain), "a figure on the row below is drawn over the fountain");
	}

	@Test
	public function testAnObjectTallerThanItsSizeSortsAtTheBottomOfItsCells() {
		// a column standing on three cells (rows 3 to 5) whose frame is four cells tall, its top a cell
		// over the cell behind it once lifted by the offset: drawn at y 16 to 48, sorted at 48
		final map = wallMap('#m tilemap { tileset: plains size: 3, 7 legend { ".": grass } terrain: [' + rows("...", 7) + ']
			layer props { legend { "c": column } rows: [' + rows("   ", 5) + ', " c ", "   "] } }',
			'cell column { size: 1, 3 anchor: 0, 2 } tileOffset: 0, -8', 32, 'column: 0, 0, 8, 32');
		final objects = standing(map);
		Assert.equals(1, objects.length, "the column among the actors");
		if (objects.length != 1)
			return;
		Assert.floatEquals(48, objects[0].y, "sorted at the bottom of its cells");
		final behind = actorAt(map, 44); // feet on its own last row
		final before = actorAt(map, 50); // feet on the row below
		@:privateAccess map.step(0);
		final at = map.actors.getChildIndex;
		Assert.isTrue(at(behind) < at(objects[0]), "a figure on its cells is behind it");
		Assert.isTrue(at(before) > at(objects[0]), "a figure on the row below is in front of it");
	}

	// ===== A cell's own offset and frames that play =====

	/** A map of things only (no terrain), one layer of cells, drawn whole. **/
	static function thingsMap(rows:String, ?draw:String = "under", ?tilesetExtra:String = "", ?atlasExtra:String = ""):TileMap {
		final map = builderFromSource('
			#fp atlas2("$TILESET_PNG") {
				flower: 16, 8, 8, 8
				blink: 16, 8, 8, 8, index: 0
				blink: 32, 24, 8, 8, index: 1
				blink: 88, 160, 8, 8, index: 2
				$atlasExtra
			}
			#props tileset { tileSize: 8 atlas: "fp" $tilesetExtra }
			#m tilemap { tileset: props size: 4, 3 legend { " ": none } terrain: ["    ", "    ", "    "]
				layer things { draw: $draw legend { "f": flower, "b": blink } rows: $rows } }
		').buildTilemap("m");
		map.redraw();
		return map;
	}

	@Test
	public function testACellsOffsetMovesItsPictureBesideTheTilesets() {
		final rows = '["    ", " f  ", "    "]';
		final plain = pixelsOf(thingsMap(rows, "under", 'tileOffset: 1, 1'));
		final moved = pixelsOf(thingsMap(rows, "under", 'tileOffset: 1, 1 cell flower { offset: 3, -2 }'));
		Assert.isNull(offsetDifference(plain, moved, 3, -2), "the flower drawn 3 px right and 2 up, past the tileset's own offset");
		Assert.notNull(offsetDifference(plain, moved, 0, 0), "and not where it was");
		// among the actors: the picture moves, and it still stands on its cell
		final sorted = thingsMap(rows, "sorted", 'tileOffset: 0, -8 cell flower { offset: 2, 3 }');
		final objects = standing(sorted);
		Assert.equals(1, objects.length);
		if (objects.length == 1) {
			final b:h2d.Bitmap = cast objects[0];
			Assert.floatEquals(8 + 2, b.x + b.tile.dx, "left: its cell, then its own offset");
			Assert.floatEquals(8 - 8 + 3, b.y + b.tile.dy, "top: its cell, the tileset's offset, then its own");
			Assert.floatEquals(16, b.y, "sorted at the bottom of its cell, below its picture");
		}
		// a cell's own offset moves its picture past its cell's bottom and not where it sorts: a decal
		// drawn lower on a wall's face still sorts with the wall, not with what stands in front of it
		final lowered = standing(thingsMap(rows, "sorted", 'tileOffset: 0, -8 cell flower { offset: 0, 12 }'));
		Assert.equals(1, lowered.length);
		if (lowered.length == 1) {
			final b:h2d.Bitmap = cast lowered[0];
			Assert.floatEquals(8 - 8 + 12, b.y + b.tile.dy, "top: its cell, the tileset's offset, then its own");
			Assert.floatEquals(16, b.y, "sorted at the bottom of its cell, though its picture reaches 4 px below it");
		}
	}

	@Test
	public function testACellWithFpsPlaysItsFramesInTurn() {
		// two cells of an indexed name: without fps each takes a variant by position; with it both
		// show the first frame and step together, 10 a second
		final map = thingsMap('["b   ", "  b ", "    "]', "under", 'cell blink { fps: 10 }');
		final animated:Array<{frames:Array<h2d.Object>}> = @:privateAccess map.chunks[0].animated;
		Assert.equals(1, animated.length, "one run in the chunk's pass, both cells in it");
		if (animated.length != 1)
			return;
		final frames = animated[0].frames;
		Assert.equals(3, frames.length, "a frame of the name a frame of the run");
		Assert.isTrue(frames[0].visible && !frames[1].visible && !frames[2].visible);
		Assert.equals(2, tilesUnder(frames[0]), "both cells in the first frame");
		@:privateAccess map.step(0.15);
		Assert.isTrue(!frames[0].visible && frames[1].visible, "the second frame after 150 ms at 10 a second");
		@:privateAccess map.step(0.2);
		Assert.isTrue(frames[0].visible, "and round again");
	}

	@Test
	public function testACellWithFpsAmongTheActorsPlaysItsFrames() {
		final map = thingsMap('["    ", " b  ", "    "]', "sorted", 'cell blink { fps: 5 }');
		final animated:Array<{frames:Array<h2d.Object>}> = @:privateAccess map.chunks[0].animated;
		Assert.equals(1, animated.length);
		if (animated.length != 1)
			return;
		final frames = animated[0].frames;
		Assert.equals(3, frames.length);
		// the frames in one holder among the actors, which goes with the chunk; the clock shows one of them
		final holder = frames[0].parent;
		Assert.isTrue(holder != null && holder.parent == map.actors, "the frames' holder is among the actors");
		Assert.isTrue(frames[1].parent == holder && frames[2].parent == holder, "every frame in it");
		Assert.floatEquals(16, holder != null ? holder.y : -1, "sorted where the cell stands");
		Assert.isTrue(frames[0].visible && !frames[1].visible);
		@:privateAccess map.step(0.25);
		Assert.isTrue(!frames[0].visible && frames[1].visible, "the second frame after 250 ms at 5 a second");
	}

	@Test
	public function testACellsFramesThatCutIntoDifferentPiecesAreRefused() {
		// frames cut into 2, 1 and 3 pieces among the actors: as many as three frames of 2 would be, and
		// still not alike (on the isometric and hex grids a narrow frame's strips past its picture are dropped)
		final map = thingsMap('["    ", " b  ", "    "]', "sorted", 'cell blink { fps: 5 }');
		final c = @:privateAccess map.chunks[0];
		final from = c.objects.length;
		for (_ in 0...6)
			c.objects.push(new h2d.Object());
		final entry = @:privateAccess map.layerEntries[0].filter(e -> e.name == "blink")[0];
		var refused = "";
		try {
			@:privateAccess map.animateObjects(c, entry, 0, [from, from + 2, from + 3]);
		} catch (e:Dynamic) {
			refused = Std.string(e);
		}
		Assert.stringContains("not alike", refused, "each frame cuts into the same number of pieces, not only their sum");
	}

	@Test
	public function testCellOffsetAndFpsErrors() {
		function expect(fragment:String, cell:String, ?pos:haxe.PosInfos) {
			final error = parseExpectingError('#t tileset { tileSize: 8 atlas: "fp" $cell }');
			Assert.notNull(error, 'expected an error with "$fragment"', pos);
			if (error != null) Assert.stringContains(fragment, error, pos);
		}
		expect("offset already set", 'cell a { offset: 1, 1 offset: 2, 2 }');
		expect("fps is more than 0", 'cell a { fps: 0 }');
		expect("its frames are its pieces", 'cell a { fps: 4 draw: side }');
		Assert.equals("tilemap_cell_fps",
			builderErrorCode(() -> thingsMap('["    ", " b  ", "    "]', "side", 'cell blink { fps: 5 }')),
			"a layer drawn in a side's place cannot play a cell's frames");
	}

	@Test
	public function testATileOffsetWidensTheViewOfAChunk() {
		// chunks of 2 rows; the offset draws the first chunk's tiles 5 cells lower, where a view of rows 5 to 7 sees them
		final was = TileMap.defaultChunkSize;
		TileMap.defaultChunkSize = 2;
		final map = try builderFromSource(source('#m tilemap { tileset: plains size: 2, 8 legend { ".": grass } terrain: [' + rows("..", 8) + '] }', 'tileOffset: 0, 40'))
			.buildTilemap("m") catch (e:Dynamic) {
			TileMap.defaultChunkSize = was;
			throw e;
		}
		TileMap.defaultChunkSize = was;
		map.cull(0, 40, 16, 24);
		Assert.isTrue(map.isChunkVisible(0, 0), "the first chunk's tiles are in view, moved there");
	}

	// ===== The orthogonal grid draws as it did before the grids =====

	/**
		Square maps of every kind the tests draw (terrains of every autotile format, transitions, levels
		with edges and sides of every direction and kind, platforms, layers under, over, at the top and
		among the actors, objects of several cells, chunks), each by the FNV-1a hash of its pixels as the
		engine drew them before `TileGrid`, from the commit before it: a change to where a square map's
		tiles are put shows here, whatever else the tests check.
	**/
	static final ORTHOGONAL_FIXTURES:Array<{name:String, source:String, hash:String}> = [
		{
			name: "terrains",
			source: source('#m tilemap { tileset: plains size: 6, 4 legend { ".": grass, "d": dirt, "~": water } terrain: ["..dd..", ".dd~~.", "..d~..", "......"] }'),
			hash: "761C5B0F",
		},
		{
			name: "plateau",
			source: source(PLATEAU),
			hash: "2E15CFB0",
		},
		{
			name: "blob47 and cross",
			source: source('
				#b47 autotile { format: blob47 tileSize: 8 demo: #AA4422, #CC8844 }
				#crs autotile { format: cross tileSize: 8 demo: #2244AA, #4488CC }
				#m tilemap { tileset: plains size: 6, 5 legend { ".": grass, "b": bricks, "c": cobble } terrain: ["......", ".bbb..", ".b.bcc", ".bbbcc", "......"] }',
				'terrain bricks { autotile: b47 } terrain cobble { autotile: crs }'),
			hash: "0992A0F5",
		},
		{
			name: "transitions",
			source: source(SHORES
				+ '#m tilemap { tileset: plains size: 5, 4 legend { ".": grass, "d": dirt, "~": water } terrain: [".....", ".~~d.", ".~...", "....."] }',
				'transition grass, water { autotile: shore, shoreB }'),
			hash: "8DE0D67D",
		},
		{
			name: "rises",
			source: source('#m tilemap { tileset: plains size: 7, 7 legend { ".": grass, "d": dirt } terrain: [".......", ".......", "..d....", ".......", ".......", ".......", "......."]
				levels: ["0000000", "0222200", "0232200", "0000000", "0000000", "0000000", "0000000"] }',
				'rise any { side: "face" span: 3 }  rise any { side: "roof" span: 1 toward: up }  rise 3 dirt { side: "stairs" span: 1 }
				rise 1 { side: "stairs", "flower", "roof" left: "faceEnd" span: 1 toward: right }  rise any { side: "flower" span: 1 toward: right }
				rise any { side: "flower" span: 1 toward: left }'),
			hash: "D9682A07",
		},
		{
			name: "platform",
			source: source('
				#top autotile { format: blob47 tileSize: 8 demo: #224422, #446644 }
				#m tilemap { tileset: plains size: 5, 6 legend { ".": grass } terrain: [".....", ".....", ".....", ".....", ".....", "....."]
					levels { legend { "c": 1 canopy } rows: ["00000", "0ccc0", "0ccc0", "00000", "00011", "00011"] } }',
				'platform canopy { edge: top  rise 1 { side: "roof" span: 1 } }'),
			hash: "B078ACB2",
		},
		{
			name: "layers and objects",
			source: source('#m tilemap { tileset: plains size: 6, 4 legend { ".": grass, "d": dirt } terrain: ["......", "..dd..", "......", "......"]
				layer props { legend { "t": tree, "f": flower, "r": roof, "s": stairs } rows: ["   r  ", " t  f ", "  s   ", "    t "] }
				layer shade { draw: top legend { "f": flower } rows: ["f     ", "      ", "     f", "      "] }
				layer high { draw: over legend { "s": stairs } rows: ["      ", "      ", "      ", "s     "] } }',
				'cell tree { size: 2, 2 }'),
			hash: "65611E36",
		},
		{
			name: "chunks",
			source: source('#m tilemap { tileset: plains size: 10, 6 legend { ".": grass, "d": dirt, "~": water }
				terrain: ["..........", "...dddd...", "...d~~d...", "...dddd...", "..........", ".........."]
				levels: ["0000000000", "0001111000", "0001111000", "0000000000", "0000000000", "0000000000"] }'),
			hash: "CF53CE30",
		},
	];

	static function pixelHash(pixels:hxd.Pixels):String {
		var h = 0x811C9DC5;
		final bytes = pixels.bytes;
		for (i in 0...pixels.width * pixels.height * 4) {
			h ^= bytes.get(i);
			h = h * 0x01000193;
		}
		return StringTools.hex(h, 8);
	}

	@Test
	public function testOrthogonalMapsDrawAsBeforeTheGrids() {
		final was = TileMap.defaultChunkSize;
		TileMap.defaultChunkSize = 4;
		try {
			for (f in ORTHOGONAL_FIXTURES) {
				final hash = pixelHash(pixelsOf(builderFromSource(f.source).buildTilemap("m")));
				if (f.hash == "")
					trace('ORTHO_HASH ' + f.name + ': $hash');
				else
					Assert.equals(f.hash, hash, f.name + ': the same pixels as before the grids');
			}
		} catch (e:Dynamic) {
			TileMap.defaultChunkSize = was;
			throw e;
		}
		TileMap.defaultChunkSize = was;
	}

	// ===================== hex64 sides: a sheet numbered as its pack numbers it =====================

	/** A Godot sheet's pointy sides, e, se, sw, w, nw, ne, as the engine's directions (ne 0, e 1, se 2, sw 3, w 4, nw 5). **/
	static final GODOT_POINTY = [1, 2, 3, 4, 5, 0];

	@Test
	public function testHexSheetIndexReadsTheSheetsBitsInItsOrder() {
		// the engine's NE alone (its bit 0) is the sheet's bit 5; its E alone (bit 1) the sheet's bit 0
		Assert.equals(32, Autotile.hexSheetIndex(1, GODOT_POINTY, false));
		Assert.equals(1, Autotile.hexSheetIndex(2, GODOT_POINTY, false));
		Assert.equals(63, Autotile.hexSheetIndex(63, GODOT_POINTY, false));
		Assert.equals(0, Autotile.hexSheetIndex(0, GODOT_POINTY, false));
		// facing: other, a bit set where the side faces another terrain
		Assert.equals(0, Autotile.hexSheetIndex(63, GODOT_POINTY, true));
		Assert.equals(63 - 32, Autotile.hexSheetIndex(1, GODOT_POINTY, true));
		Assert.equals(5, Autotile.hexSheetIndex(5, [0, 1, 2, 3, 4, 5], false), "the engine's own order is the index itself");
	}

	/** The mapping a hex64 autotile of a pointy sheet ends up with, `body` its other properties. **/
	static function hexAutotileMapping(body:String):Map<Int, Int> {
		final builder = builderFromSource('#t autotile { format: hex64 tileSize: 16 file: "hexpack/grass_hex_pointy_16px.png" $body }');
		final mapping:Null<Map<Int, Int>> = @:privateAccess builder.getAutotileDef("t").def.mapping;
		return mapping ?? new Map();
	}

	@Test
	public function testSidesMakeTheSheetsNumberingTheEngines() {
		final mapping = hexAutotileMapping("sides: e, se, sw, w, nw, ne");
		Assert.equals(64, Lambda.count(mapping));
		for (ours in 0...64)
			Assert.equals(Autotile.hexSheetIndex(ours, GODOT_POINTY, false), mapping.get(ours));
		// a mapping is keyed by the sheet's index, as the pack's readme numbers its tiles
		final partial = hexAutotileMapping("sides: e, se, sw, w, nw, ne  allowPartialMapping: true  mapping: [32: 5, 1: 6]");
		Assert.equals(2, Lambda.count(partial));
		Assert.equals(5, partial.get(1), "the sheet's 32 (ne alone) is the engine's 1");
		Assert.equals(6, partial.get(2), "the sheet's 1 (e alone) is the engine's 2");
		// flat hexes: se, s, sw, nw, n, ne
		final flat = hexAutotileMapping("sides: se, s, sw, nw, n, ne");
		Assert.equals(1, flat.get(4), "the engine's SE (its bit 2) is the sheet's bit 0");
		Assert.equals(16, flat.get(1), "the engine's N (its bit 0) is the sheet's bit 4");
		// facing: other alone, in the engine's order
		final facing = hexAutotileMapping("facing: other");
		Assert.equals(63, facing.get(0));
		Assert.equals(0, facing.get(63));
	}

	@Test
	public function testSidesErrors() {
		function expect(fragment:String, src:String, ?pos:haxe.PosInfos) {
			final error = parseExpectingError(src);
			Assert.notNull(error, 'expected an error with "$fragment"', pos);
			if (error != null) Assert.stringContains(fragment, error, pos);
		}
		final file = 'file: "hexpack/grass_hex_pointy_16px.png"';
		expect("this autotile is not hex64", '#t autotile { format: blob47 tileSize: 16 $file sides: e, se, sw, w, nw, ne }');
		expect("not both", '#t autotile { format: hex64 tileSize: 16 $file sides: e, se, sw, w, n, ne }');
		expect('"e" is named twice', '#t autotile { format: hex64 tileSize: 16 $file sides: e, e, sw, w, nw, ne }');
		expect('"up" is not a side of a pointy hex', '#t autotile { format: hex64 tileSize: 16 $file sides: e, se, sw, w, nw, up }');
		expect("demo: draws its own tiles", '#t autotile { format: hex64 tileSize: 16 demo: #fff, #000 sides: e, se, sw, w, nw, ne }');
		expect("facing: same or other", '#t autotile { format: hex64 tileSize: 16 $file facing: inward }');
		expect("sides: already set", '#t autotile { format: hex64 tileSize: 16 $file sides: e, se, sw, w, nw, ne sides: e, se, sw, w, nw, ne }');
	}

	@Test
	public function testSidesOfTheOtherKindOfHexIsAnError() {
		var error:Null<BuilderError> = null;
		try {
			builderFromSource('
				#w autotile { format: hex64 tileSize: 16 file: "hexpack/water_hex_pointy_16px.png" sides: e, se, sw, w, nw, ne }
				#t tileset { grid: hex, 16, 16, flat, odd atlas: "none" terrain water { autotile: w } }
				#m tilemap { tileset: t size: 2, 2 legend { "~": water } terrain: ["~~", "~~"] }
			').buildTilemap("m");
		} catch (e:BuilderError)
			error = e;
		Assert.notNull(error, "a pointy sheet on flat hexes");
		if (error != null) {
			Assert.equals("tilemap_grid", error.code);
			Assert.stringContains("names the sides of a pointy hex", error.message);
		}
	}

	// ===================== a transition onto a cells: ground =====================

	/** Land cells in water, a shore drawn on the land where it meets the water; `grid` the tileset's. **/
	static function shoreOnCells(grid:String, format:String, size:Int):TileMap {
		return builderFromSource('
			#fp atlas2("$TILESET_PNG") { grass: 32, 24, 8, 8  water: 32, 40, 8, 8 }
			#shore autotile { format: $format tileSize: $size demo: #E0C878, #00000000 }
			#t tileset { $grid atlas: "fp"
				terrain water { cells: "water" } terrain land { cells: "grass" }
				transition water, land { autotile: shore } }
			#m tilemap { tileset: t size: 5, 3 legend { "~": water, ".": land } terrain: ["~~~~~", "~...~", "~~~~~"] }
		').buildTilemap("m");
	}

	@Test
	public function testATransitionIsDrawnOnACellsGroundWhereItMeetsItsTerrain() {
		// off the square grid: tile by tile, back to front, over the land's frame
		final map = shoreOnCells("grid: hex, 16, 16, pointy, odd", "hex64", 16);
		final placed:Array<{index:Int, x:Int, y:Int}> = [];
		final tiles:TileMapTiles = @:privateAccess map.tiles;
		final tileAt = tiles.autotileTile;
		map.setSource(map.def, map.tileset, {
			autotile: tiles.autotile,
			autotileOn: tiles.autotileOn,
			autotileTile: (name, index, x, y) -> {
				placed.push({index: index, x: x, y: y});
				return tileAt == null ? null : tileAt(name, index, x, y);
			},
			autotileFormat: tiles.autotileFormat,
			frames: tiles.frames,
			metadata: tiles.metadata,
		});
		map.redraw();
		Assert.same(["1,1", "2,1", "3,1"], [for (p in placed) p.x + ',' + p.y], "on the land, every cell of it touching water");
		final land = [[0, 0, 0, 0, 0], [0, 1, 1, 1, 0], [0, 0, 0, 0, 0]];
		for (p in placed)
			Assert.equals(Autotile.getHexIndex(land, p.x, p.y, map.grid, 0, 0), p.index, 'the shore at ' + p.x + ',' + p.y + ' is indexed over the land');

		// the square grid: one group of the shore's tiles over the land's frames
		final square = shoreOnCells("tileSize: 8", "blob47", 8);
		final counts:Array<Int> = [];
		final squareTiles:TileMapTiles = @:privateAccess square.tiles;
		square.setSource(square.def, square.tileset, {
			autotile: (name, grid, where, x0, y0) -> {
				final group = squareTiles.autotile(name, grid, where, x0, y0);
				counts.push(group.count());
				return group;
			},
			autotileFormat: squareTiles.autotileFormat,
			frames: squareTiles.frames,
			metadata: squareTiles.metadata,
		});
		square.redraw();
		Assert.same([3], counts, "the shore's three tiles, on the land");
	}

	// ===================== mouth: a river's end opens into water =====================

	@Test
	public function testARiversEndOpensOneSideIntoTheWaterItTouches() {
		// pointy hexes, odd rows pushed: a river of two cells running east into a lake, and a lone
		// river cell between two lakes; bits NE 1, E 2, SE 4, SW 8, W 16, NW 32
		final map = builderFromSource('
			#fp atlas2("$TILESET_PNG") { grass: 32, 24, 8, 8  water: 32, 40, 8, 8 }
			#r autotile { format: hex64 tileSize: 16 demo: #4060C0, #00000000 }
			#t tileset { grid: hex, 16, 16, pointy, odd atlas: "fp"
				terrain water { cells: "water" } terrain land { cells: "grass" }
				terrain river { autotile: r  over: true  mouth: water } }
			#m tilemap { tileset: t size: 6, 3 legend { "~": water, ".": land, "R": land + river }
				terrain: [".....~", ".RR~.R", ".....~"] }
		').buildTilemap("m");
		final placed:Map<String, Int> = [];
		final tiles:TileMapTiles = @:privateAccess map.tiles;
		final tileAt = tiles.autotileTile;
		map.setSource(map.def, map.tileset, {
			autotile: tiles.autotile,
			autotileOn: tiles.autotileOn,
			autotileTile: (name, index, x, y) -> {
				placed.set(x + ',' + y, index);
				return tileAt == null ? null : tileAt(name, index, x, y);
			},
			autotileFormat: tiles.autotileFormat,
			frames: tiles.frames,
			metadata: tiles.metadata,
		});
		map.redraw();
		Assert.equals(2, placed.get("1,1"), "the river's source: east to the next cell, no water beside it");
		Assert.equals(16 | 2, placed.get("2,1"), "its end: west to the river, a mouth east into the lake");
		Assert.equals(8, placed.get("5,1"), "a lone cell between two lakes: one mouth, the first from the top clockwise (SW before NW)");
	}

	@Test
	public function testMouthErrors() {
		function expect(fragment:String, src:String, ?pos:haxe.PosInfos) {
			final error = parseExpectingError(src);
			Assert.notNull(error, 'expected an error with "$fragment"', pos);
			if (error != null) Assert.stringContains(fragment, error, pos);
		}
		final r = '#r autotile { format: hex64 tileSize: 16 demo: #4060C0, #00000000 }';
		expect("is for a hex grid", '$r #t tileset { tileSize: 16 atlas: "none" terrain water { autotile: r } terrain river { autotile: r  over: true  mouth: water } }');
		expect("tileset has no terrain sea", '$r #t tileset { grid: hex, 16, 16, pointy, odd atlas: "none" terrain water { autotile: r } terrain river { autotile: r  over: true  mouth: sea } }');
		expect("is the terrain itself", '$r #t tileset { grid: hex, 16, 16, pointy, odd atlas: "none" terrain water { autotile: r } terrain river { autotile: r  over: true  mouth: river } }');
		expect("is an overlay", '$r #t tileset { grid: hex, 16, 16, pointy, odd atlas: "none" terrain water { autotile: r } terrain bridge { autotile: r  over: true } terrain river { autotile: r  over: true  mouth: bridge } }');
		expect("drawn from cells:", '$r #t tileset { grid: hex, 16, 16, pointy, odd atlas: "none" terrain water { autotile: r } terrain land { cells: "x"  mouth: water } }');

		var error:Null<BuilderError> = null;
		try {
			builderFromSource('
				#b autotile { format: blob47 tileSize: 16 demo: #4060C0, #00000000 }
				#t tileset { grid: hex, 16, 16, pointy, odd atlas: "none" terrain water { autotile: b } terrain river { autotile: b  over: true  mouth: water } }
				#m tilemap { tileset: t size: 2, 2 legend { "~": water } terrain: ["~~", "~~"] }
			').buildTilemap("m");
		} catch (e:BuilderError)
			error = e;
		Assert.notNull(error, "a mouth on a blob47 autotile");
		if (error != null) {
			Assert.equals("tilemap_grid", error.code);
			Assert.stringContains("is not hex64", error.message);
		}
	}

	// ===== Collision =====

	static final COLLIDE_ATLAS = 'fence: 16, 8, 8, 8  ledge: 16, 8, 8, 8  rock: 16, 8, 8, 8  post: 16, 8, 8, 8';

	/** A tileset with a shape on every kind of source, a pond whose autotile gives the middle piece its own, and a map of them. **/
	static function collideSource():String {
		final middle = Autotile.getBlob47Index(255);
		return source('
			#pond autotile { format: blob47 tileSize: 8 demo: #2A4A9A, #4A78D0 collide { ' + middle + ': full } }
			#c tileset {
				tileSize: 8
				atlas: "fp"
				edge: rim
				terrain grass { cells: "grass" }
				terrain water { cells: "grass" collide: full }
				terrain pond { autotile: pond collide: half top }
				terrain walk { cells: "flower" over: true collide: none }
				rise 1 { side: "face" span: 1 collide: full }
				ramp stairs { piece: "stairs" collide: none }
				cell tree { collide: full }
				cell fence { collide: half bottom }
				cell ledge { collide: oneway bottom }
				cell rock { collide: slope ne }
				cell post { collide: poly(2, 2, 6, 2, 6, 6, 2, 6) }
				cell flower { }
			}
			#m tilemap {
				tileset: c
				size: 6, 5
				legend { ".": grass, "~": water, "=": water + walk, "p": pond }
				terrain: ["......", "~=....", "ppp...", "ppp...", "ppp..."]
				levels { legend { "/": ramp stairs } rows: ["000011", "000011", "0000/0", "000000", "000000"] }
				layer things { legend { "t": tree, "f": fence, "l": ledge, "r": rock, "o": post, "w": flower }
					rows: ["tflr  ", "  o   ", "     w", "      ", "      "] }
			}', "", COLLIDE_ATLAS);
	}

	@Test
	public function testACellCollidesByItsTerrainItsPieceItsSideAndItsLayersCellsTheLastWinning() {
		final map = builderFromSource(collideSource()).buildTilemap("m");
		function shapeOf(cx:Int, cy:Int):String {
			final c = map.collisionAt(cx, cy);
			return c == null ? "none" : c.shape + (c.side != null ? " " + c.side : "") + " from " + c.from;
		}
		Assert.equals("full from cell tree", shapeOf(0, 0), "a layer's cell over the ground");
		Assert.equals("half bottom from cell fence", shapeOf(1, 0));
		Assert.equals("oneway bottom from cell ledge", shapeOf(2, 0));
		Assert.equals("slope ne from cell rock", shapeOf(3, 0));
		Assert.equals("poly from cell post", shapeOf(2, 1));
		Assert.equals("full from terrain water", shapeOf(0, 1), "a terrain's own");
		Assert.equals("none", shapeOf(1, 1), "an overlay's none over the water: a boardwalk");
		Assert.equals("full from autotile pond " + Autotile.getBlob47Index(255), shapeOf(1, 3), "the piece its autotile draws in the pond's middle");
		Assert.equals("half top from terrain pond", shapeOf(0, 2), "a piece the autotile gives none takes the terrain's");
		Assert.equals("full from rise 1", shapeOf(5, 2), "the face under the higher level; a cell without collide: leaves it");
		Assert.equals("none", shapeOf(4, 2), "a ramp's none in the face's place");
		Assert.equals("none", shapeOf(4, 0), "the higher level's grass");
		Assert.equals("none", shapeOf(3, 3));
		Assert.isNull(map.collisionAt(-1, 0), "outside the map");

		// outlines in the map's pixels
		Assert.same([8.0, 4.0, 16.0, 4.0, 16.0, 8.0, 8.0, 8.0], map.collisionAt(1, 0)?.points, "the fence's lower half");
		Assert.same([24.0, 0.0, 32.0, 0.0, 32.0, 8.0], map.collisionAt(3, 0)?.points, "the rock's north-east triangle");
		Assert.same([18.0, 10.0, 22.0, 10.0, 22.0, 14.0, 18.0, 14.0], map.collisionAt(2, 1)?.points, "the post's square, moved to its cell");
		Assert.same([0.0, 8.0, 8.0, 8.0, 8.0, 16.0, 0.0, 16.0], map.collisionAt(0, 1)?.points, "a full cell's square");

		// points in them
		Assert.isTrue(map.solidAt(4, 4), "in the tree");
		Assert.isTrue(map.solidAt(12, 6), "in the fence's lower half");
		Assert.isFalse(map.solidAt(12, 2), "above it");
		Assert.isFalse(map.solidAt(20, 4), "a one-way cell blocks only what comes in through its side: read it with collisionAt");
		Assert.isTrue(map.solidAt(30, 2), "in the rock's triangle");
		Assert.isFalse(map.solidAt(25, 6), "past its slope");
		Assert.isTrue(map.solidAt(20, 12), "inside the post");
		Assert.isFalse(map.solidAt(17, 9), "beside it, in its cell");
		Assert.isTrue(map.solidAt(1, 17), "the pond's edge piece: its top half");
		Assert.isFalse(map.solidAt(1, 22), "its bottom half");
		Assert.isFalse(map.solidAt(12, 12), "the boardwalk");
		Assert.isFalse(map.solidAt(-4, -4), "outside the map");

		// a change: the pond's middle filled with grass, the piece beside it no longer the middle one
		map.setTerrain(1, 3, ".");
		Assert.equals("none", shapeOf(1, 3));
		Assert.equals("half top from terrain pond", shapeOf(1, 2));
	}

	@Test
	public function testABridgesShapeIsForWhatIsOnItsDeck() {
		final tileset = StringTools.replace(BRIDGE_TILESET, "metadata { walk", "collide: half top metadata { walk");
		final map = builderFromSource(source('#m tilemap { tileset: plains size: 7, 5 legend { ".": grass }
			terrain: [".......", ".......", ".......", ".......", "......."]
			levels { legend { "=": bridge planks } rows: ["' + RIVER.join('", "') + '"] } }', tileset, BRIDGE_ATLAS)).buildTilemap("m");
		Assert.equals("half", map.collisionAt(3, 1)?.shape, "with no level: the bridge's");
		Assert.equals("bridge planks", map.collisionAt(3, 1)?.from);
		Assert.equals("half", map.collisionAt(3, 1, 1)?.shape, "for what is on its deck");
		Assert.isNull(map.collisionAt(3, 1, 0), "for what is under it, the ground's: none here");
		Assert.isTrue(map.solidAt(28, 9, 1));
		Assert.isFalse(map.solidAt(28, 9, 0));
		Assert.isNull(map.collisionAt(3, 2), "under: is drawn below it, on cells not its own");
	}

	@Test
	public function testCollideErrors() {
		function expect(fragment:String, src:String, ?pos:haxe.PosInfos) {
			final error = parseExpectingError(src);
			Assert.notNull(error, 'expected an error with "$fragment"', pos);
			if (error != null) Assert.stringContains(fragment, error, pos);
		}
		final ts = (cell:String) -> '#t tileset { tileSize: 8 atlas: "fp" terrain g { cells: "grass" } cell a { $cell } }';
		expect("cell a: collide: is none, full, half <side>, slope <corner>, oneway <side> or poly(x, y, …), got wobbly", ts("collide: wobbly"));
		expect("cell a: collide: half is followed by the side of the cell that is solid (top, right, bottom or left), got up", ts("collide: half up"));
		expect("cell a: collide: oneway is followed by the side it is solid to what comes in through", ts("collide: oneway north"));
		expect("cell a: collide: slope is followed by the corner that is solid (nw, ne, se or sw), got n", ts("collide: slope n"));
		expect("poly( ) is 3 points or more (x, y in turn), got 2", ts("collide: poly(0, 0, 8, 0)"));
		expect("poly( ) is x, y of each point in turn", ts("collide: poly(0, 0, 8)"));
		expect("cell a: collide: is given twice", ts("collide: full collide: none"));
		expect("terrain w: collide: on the isometric grid is full or none", '#t tileset { grid: isometric, 32, 16 atlas: "fp" terrain w { cells: "grass" collide: half top } }');
		expect("cell a: collide: on the hex grid is full or none", '#t tileset { grid: hex, 32, 28, pointy, odd atlas: "fp" terrain w { cells: "grass" } cell a { collide: slope nw } }');
		Assert.isNull(parseExpectingError('#t tileset { grid: hex, 32, 28, pointy, odd atlas: "fp" terrain w { cells: "grass" collide: full } cell a { collide: none } }'),
			"full and none on any grid");

		final blob = (shapes:String) -> '#a autotile { format: blob47 tileSize: 8 demo: #fff, #000 collide { $shapes } }';
		expect("the corner format draws its pieces on the corners between cells", '#a autotile { format: corner tileSize: 8 demo: #fff, #000 collide { 1: full } }');
		expect("index 47 is not one of this format's (0-46)", blob("47: full"));
		expect("3..1 runs backwards", blob("3..1: full"));
		expect("index 1 is given twice", blob("0, 1: full, 1..2: none"));
		expect("a hex64 piece is full or none", '#a autotile { format: hex64 tileSize: 8 demo: #fff, #000 collide { 5: half top } }');
		expect("autotile collide { } is given twice", '#a autotile { format: blob47 tileSize: 8 demo: #fff, #000 collide { 1: full } collide { 2: full } }');
		Assert.isNull(parseExpectingError(blob("0: full, 1, 2: half top, 3..5: slope ne, 6: oneway top, 7: poly(0, 0, 8, 0, 8, 8)")),
			"indices one, several and a range, each with a shape");

		final rise = (body:String) -> '#t tileset { tileSize: 8 atlas: "fp" edge: e terrain g { cells: "grass" } rise 1 { side: "grass" span: 1 $body } }';
		expect("rise 1: collide { } takes the pieces of its side: side, left, right", rise("collide { top: full }"));
		expect("rise 1: collide { left: … } names a piece the rise has not", rise("collide { left: full }"));
		expect("rise 1: collide { } gives side twice", rise("collide { side: full, side: none }"));
		expect("rise 1: collide { } is given twice", rise("collide { side: full } collide { side: none }"));
		expect("rise 1: collide { } by piece is for the square grid",
			'#t tileset { grid: isometric, 32, 16 atlas: "fp" terrain g { cells: "grass" } rise 1 { side: "grass" collide { side: full } } }');
		final both = parseExpectingError(rise('left: "grass" outerRight: "grass" collide: full collide { left, OUTERRIGHT: slope ne  side: none }'));
		Assert.isNull(both, "pieces one or several, any case, beside the rise's own collide:");
	}

	@Test
	public function testARisesPiecesHaveTheirOwnShapes() {
		final src = source('#m tilemap { tileset: plains size: 5, 2 legend { ".": grass } terrain: [".....", "....."] levels: ["01110", "00000"] }')
			.split('rise 1 { side: "face" left: "faceEnd" span: 2 metadata { wall:bool => true } }')
			.join('rise 1 { side: "face" left: "faceEnd" right: "faceEnd" span: 1 collide: half top collide { left: slope ne  right: slope nw } }');
		final map = builderFromSource(src).buildTilemap("m");
		function shapeOf(cx:Int, cy:Int):String {
			final c = map.collisionAt(cx, cy);
			return c == null ? "none" : c.shape + (c.side != null ? " " + c.side : "") + " from " + c.from;
		}
		Assert.equals("slope ne from rise 1", shapeOf(1, 1), "the run's left end: its left piece's shape");
		Assert.equals("half top from rise 1", shapeOf(2, 1), "a middle: the rise's collide:");
		Assert.equals("slope nw from rise 1", shapeOf(3, 1), "its right end");
		Assert.isTrue(map.solidAt(15, 9), "in the left end's north-east triangle");
		Assert.isFalse(map.solidAt(9, 15), "past it");
		// the run made one cell longer: the right end moves
		map.setLevel(4, 0, 1);
		Assert.equals("half top from rise 1", shapeOf(3, 1));
		Assert.equals("slope nw from rise 1", shapeOf(4, 1));
	}

	static final COLLIDING_FENCE = '#fence16 autotile { format: connect16 tileSize: 8 demo: #886644, #664422
		collide { 10: poly(0, 3, 8, 3, 8, 5, 0, 5)  2: poly(4, 3, 8, 3, 8, 5, 4, 5)  6: full  8: half left } }';

	@Test
	public function testAFenceOnCornersCollidesByItsPiecesInASquareAboutTheCorner() {
		final map = builderFromSource(source(COLLIDING_FENCE + ' #m tilemap { tileset: plains size: 4, 3 legend { ".": grass } terrain: ["....", "....", "...."]
			layer fences { on: corners legend { "+": fence } rows: ["+++  ", "     ", "     ", "     "] } }', 'cell fence { autotile: fence16 }')).buildTilemap("m");
		final rail = map.collisionAtCorner(1, 0);
		Assert.equals("autotile fence16 10", rail?.from, "joined east and west");
		Assert.same([4.0, -1.0, 12.0, -1.0, 12.0, 1.0, 4.0, 1.0], rail?.points, "in the cell-sized square centred on the corner");
		Assert.same([0.0, -1.0, 4.0, -1.0, 4.0, 1.0, 0.0, 1.0], map.collisionAtCorner(0, 0)?.points, "its west end: the post to the east");
		Assert.equals("half", map.collisionAtCorner(2, 0)?.shape, "its east end, the piece's shape");
		Assert.isNull(map.collisionAtCorner(3, 0), "a corner with nothing");
		Assert.isNull(map.collisionAtCorner(9, 9), "outside the map");
		Assert.isNull(map.collisionAt(0, 0), "a cell's own shape is none: a fence is on its corners");
		Assert.isTrue(map.solidAt(8, 0), "on the rail");
		Assert.isTrue(map.solidAt(2, 0.5), "on the west end's rail");
		Assert.isFalse(map.solidAt(8, 2.5), "beside it");
		Assert.isTrue(map.solidAt(13, 2), "the east end's west half");
		Assert.isFalse(map.solidAt(17, 2), "its east half");
		map.setCornerCell("fences", 2, 0, " ");
		Assert.equals("half", map.collisionAtCorner(1, 0)?.shape, "the middle now an east end");
		Assert.isFalse(map.solidAt(13, 2));
	}

	@Test
	public function testALayerCellDrawnByAnAutotileCollidesByItsPiece() {
		final map = builderFromSource(source(COLLIDING_FENCE + ' #m tilemap { tileset: plains size: 3, 3 legend { ".": grass } terrain: ["...", "...", "..."]
			layer hedge { legend { "h": hedge } rows: ["hh ", "h  ", "   "] } }', 'cell hedge { autotile: fence16 collide: oneway top }')).buildTilemap("m");
		Assert.equals("full from autotile fence16 6", map.collisionAt(0, 0)?.shape + " from " + map.collisionAt(0, 0)?.from, "joined east and south");
		Assert.equals("half from autotile fence16 8", map.collisionAt(1, 0)?.shape + " from " + map.collisionAt(1, 0)?.from);
		Assert.equals("oneway from cell hedge", map.collisionAt(0, 1)?.shape + " from " + map.collisionAt(0, 1)?.from, "a piece the autotile gives none: the cell's");
	}

	@Test
	public function testAOneWaysSurfaceIsSetInFromItsSide() {
		final builder = builderFromSource(source('#deck16 autotile { format: connect16 tileSize: 8 demo: #886644, #664422
				collide { 2: oneway top 2, 8: oneway bottom 1  10: full  5: oneway left 6: half top  3: oneway right 11..12: none } }
			#m tilemap { tileset: plains size: 7, 3 legend { ".": grass } terrain: [".......", ".......", "......."]
				layer things { legend { "d": deck, "u": deck flipY, "r": deck rot90, "p": plank, "h": hedge, "b": barge }
					rows: ["dur p  ", "hh     ", " b     "] } }',
			'cell deck { collide: oneway top 3 } cell plank { collide: oneway top } cell hedge { autotile: deck16 } cell barge { size: 2, 1 collide: oneway left 5 }',
			'deck: 16, 8, 8, 8\nplank: 16, 8, 8, 8\nbarge: 0, 0, 16, 8'));
		final map = builder.buildTilemap("m");
		function shapeOf(cx:Int, cy:Int):String {
			final c = map.collisionAt(cx, cy);
			return c == null ? "none" : c.shape + " " + c.side;
		}
		Assert.equals("oneway top", shapeOf(0, 0), "an inset leaves the shape a oneway with its side");
		Assert.same([0.0, 3.0, 8.0, 3.0, 8.0, 8.0, 0.0, 8.0], map.collisionAt(0, 0)?.points, "from its surface, 3 px below the cell's top, to the cell's bottom");
		Assert.equals("oneway bottom", shapeOf(1, 0), "flipped: solid to what comes in from below");
		Assert.same([8.0, 0.0, 16.0, 0.0, 16.0, 5.0, 8.0, 5.0], map.collisionAt(1, 0)?.points, "its surface 3 px above the cell's bottom");
		Assert.equals("oneway right", shapeOf(2, 0), "turned a quarter");
		Assert.same([16.0, 0.0, 21.0, 0.0, 21.0, 8.0, 16.0, 8.0], map.collisionAt(2, 0)?.points, "its surface 3 px in from the cell's right");
		Assert.same([32.0, 0.0, 40.0, 0.0, 40.0, 8.0, 32.0, 8.0], map.collisionAt(4, 0)?.points, "with no inset: the whole cell, as before");
		Assert.isFalse(map.solidAt(4, 6), "a point is never in a oneway, inset or not");
		Assert.same([0.0, 10.0, 8.0, 10.0, 8.0, 16.0, 0.0, 16.0], map.collisionAt(0, 1)?.points, "an autotile's piece (joined east): its own inset");
		Assert.equals("oneway bottom", shapeOf(1, 1));
		Assert.same([8.0, 8.0, 16.0, 8.0, 16.0, 15.0, 8.0, 15.0], map.collisionAt(1, 1)?.points, "joined west: 1 px in from the bottom");
		final barge = [13.0, 16.0, 24.0, 16.0, 24.0, 24.0, 13.0, 24.0];
		Assert.same(barge, map.collisionAt(1, 2)?.points, "an object of two cells: in from the left of its footprint");
		Assert.same(barge, map.collisionAt(2, 2)?.points, "from either of its cells");

		// in an autotile's collide { } a number after the side is the inset, unless it is the next entry's index
		final shapes = builder.autotileCollide("deck16");
		Assert.equals("CollideOneWay(0,2)", Std.string(shapes?.get(2)));
		Assert.equals("CollideOneWay(2,1)", Std.string(shapes?.get(8)), "a number followed by another entry's index is the inset");
		Assert.equals("CollideOneWay(3,0)", Std.string(shapes?.get(5)), "6: is the next entry");
		Assert.equals("CollideHalf(0)", Std.string(shapes?.get(6)));
		Assert.equals("CollideOneWay(1,0)", Std.string(shapes?.get(3)), "11..12: is the next entry's range");
		Assert.equals("CollideNone", Std.string(shapes?.get(11)));
	}

	@Test
	public function testOneWayInsetErrors() {
		function expect(fragment:String, src:String, ?pos:haxe.PosInfos) {
			final error = parseExpectingError(src);
			Assert.notNull(error, 'expected an error with "$fragment"', pos);
			if (error != null) Assert.stringContains(fragment, error, pos);
		}
		final ts = (cell:String) -> '#t tileset { tileSize: 8 atlas: "fp" terrain g { cells: "grass" } cell a { $cell } }';
		Assert.isNull(parseExpectingError(ts("collide: oneway top 7")), "an inset up to a pixel short of the cell");
		Assert.isNull(parseExpectingError(ts("collide: oneway top 0")), "0: the side itself");
		expect("cell a: collide: oneway top 8 sets its surface 8 px in from the top, and its cell is 8 px high: an inset is less than that", ts("collide: oneway top 8"));
		expect("cell a: collide: oneway left is followed by how many pixels its surface is set in from that side, 0 or more; got -1", ts("collide: oneway left -1"));
		expect("cell a: collide: oneway top is followed by how many whole pixels its surface is set in from that side; got 2.5", ts("collide: oneway top 2.5"));
		Assert.isNull(parseExpectingError(ts("size: 2, 1 collide: oneway left 15")), "an object's box is its footprint");
		expect("cell a: collide: oneway left 16 sets its surface 16 px in from the left, and its footprint is 16 px wide", ts("size: 2, 1 collide: oneway left 16"));
		expect("cell a: collide: oneway bottom 8 sets its surface 8 px in from the bottom, and its footprint is 8 px high", ts("size: 2, 1 collide: oneway bottom 8"));
		expect("terrain w: collide: oneway bottom 9", '#t tileset { tileSize: 8 atlas: "fp" terrain w { cells: "grass" collide: oneway bottom 9 } }');
		expect("rise 1 left: collide: oneway right 8",
			'#t tileset { tileSize: 8 atlas: "fp" edge: e terrain g { cells: "grass" } rise 1 { side: "grass" left: "grass" span: 1 collide { left: oneway right 8 } } }');
		expect("terrain w: collide: on the isometric grid is full or none",
			'#t tileset { grid: isometric, 32, 16 atlas: "fp" terrain w { cells: "grass" collide: oneway top 2 } }');
		expect("autotile collide 3: collide: oneway top 8 sets its surface 8 px in from the top, and its piece is 8 px high",
			'#a autotile { format: blob47 tileSize: 8 demo: #fff, #000 collide { 3: oneway top 8 } }');
		// a tileSize the parser cannot read as a number: the builder's to check
		Assert.equals("autotile_collide", builderErrorCode(() -> builderFromSource('#a autotile { format: blob47 tileSize: 4 * 2 demo: #fff, #000 collide { 3: oneway top 8 } }')
			.autotileHasPiece("a", 3)));
	}

	@Test
	public function testAPieceDrawnInAnothersPlaceHasThatPiecesShape() {
		// a pond whose sheet has three pieces: the middle, the lone one and the top edge; every other
		// index draws the closest of them, and collides as the one it draws
		final middle = Autotile.getBlob47Index(255);
		final top = Autotile.getBlob47Index(Autotile.E | Autotile.SE | Autotile.S | Autotile.SW | Autotile.W);
		final left = Autotile.getBlob47Index(Autotile.N | Autotile.NE | Autotile.E | Autotile.SE | Autotile.S);
		final mapping:Map<Int, Int> = [middle => middle, 0 => 0, top => top];
		final shapes:Map<Int, String> = [middle => "full", 0 => "slope ne", top => "half bottom"];
		final map = builderFromSource(source('
			#pond autotile { format: blob47 tileSize: 8 tiles: generated(color(8, 8, #2A4A9A)) generated(color(8, 8, #4A78D0)) generated(color(8, 8, #6A98F0))
				allowPartialMapping: true mapping: [' + middle + ': 0, 0: 1, ' + top + ': 2]
				collide { ' + middle + ': full  0: slope ne  ' + top + ': half bottom  ' + left + ': half left } }
			#c tileset { tileSize: 8 atlas: "fp" terrain grass { cells: "grass" } terrain pond { autotile: pond collide: oneway top } }
			#m tilemap { tileset: c size: 5, 5 legend { ".": grass, "p": pond }
				terrain: [".....", ".ppp.", ".ppp.", ".ppp.", "....."] }')).buildTilemap("m");
		function shapeOf(cx:Int, cy:Int):String {
			final c = map.collisionAt(cx, cy);
			return c == null ? "none" : c.shape + (c.side != null ? " " + c.side : "") + " from " + c.from;
		}
		var fellBack = 0;
		for (cy in 1...4)
			for (cx in 1...4) {
				var mask = 0;
				inline function pond(dx:Int, dy:Int, bit:Int)
					if (cx + dx >= 1 && cx + dx <= 3 && cy + dy >= 1 && cy + dy <= 3) mask |= bit;
				pond(0, -1, Autotile.N);
				pond(1, -1, Autotile.NE);
				pond(1, 0, Autotile.E);
				pond(1, 1, Autotile.SE);
				pond(0, 1, Autotile.S);
				pond(-1, 1, Autotile.SW);
				pond(-1, 0, Autotile.W);
				pond(-1, -1, Autotile.NW);
				final index = Autotile.getBlob47Index(mask);
				if (index == left)
					continue;
				final drawn = Autotile.getBlob47FallbackChain(index, mapping).result;
				if (drawn != index) fellBack++;
				Assert.equals(shapes.get(drawn) + " from autotile pond " + index, shapeOf(cx, cy),
					'the cell at $cx, $cy works out piece $index and draws $drawn: that piece\'s shape, under its own index');
			}
		Assert.equals(6, fellBack, "every piece but the middle, the top edge and the left edge draws another's");
		Assert.equals("half left from autotile pond " + left, shapeOf(1, 2), "an index with a shape written for it keeps it, though it draws another's tile");

		// a layer's cell drawn by a connect16 autotile with two pieces
		final fenceMapping:Map<Int, Int> = [10 => 10, 5 => 5];
		final fenceShapes:Map<Int, String> = [10 => "half top", 5 => "half left"];
		final hedges = builderFromSource(source('#hedge16 autotile { format: connect16 tileSize: 8 tiles: generated(color(8, 8, #886644)) generated(color(8, 8, #664422))
				allowPartialMapping: true mapping: [10: 0, 5: 1] collide { 10: half top  5: half left } }
			#m tilemap { tileset: plains size: 3, 3 legend { ".": grass } terrain: ["...", "...", "..."]
				layer hedge { legend { "h": hedge } rows: ["hh ", "h  ", "   "] } }', 'cell hedge { autotile: hedge16 }')).buildTilemap("m");
		for (at in [{cx: 0, cy: 0, index: 6}, {cx: 1, cy: 0, index: 8}, {cx: 0, cy: 1, index: 1}]) {
			final drawn = Autotile.getConnect16FallbackChain(at.index, fenceMapping).result;
			final c = hedges.collisionAt(at.cx, at.cy);
			Assert.equals(fenceShapes.get(drawn) + " from autotile hedge16 " + at.index, c == null ? "none" : c.shape + " " + c.side + " from " + c.from,
				"a hedge's piece " + at.index + " draws " + drawn);
		}
	}

	@Test
	public function testAnObjectOfSeveralCellsHasItsShapeInItsWholeFootprint() {
		final map = builderFromSource(source('#m tilemap { tileset: plains size: 4, 3 legend { ".": grass } terrain: ["....", "....", "...."]
			layer things { legend { "h": hut } rows: ["    ", "    ", " h  "] } }', 'cell hut { size: 2, 2 anchor: 0, 1 collide: half bottom }', 'hut: 0, 0, 16, 16')).buildTilemap("m");
		final bottom = [8.0, 16.0, 24.0, 16.0, 24.0, 24.0, 8.0, 24.0];
		Assert.same(bottom, map.collisionAt(1, 1)?.points, "its footprint's bottom half, from any of its cells");
		Assert.same(bottom, map.collisionAt(2, 2)?.points);
		Assert.isFalse(map.solidAt(10, 14), "the top cells' bottom halves are its top half: clear");
		Assert.isTrue(map.solidAt(20, 20));
	}

	/** The cut maps with a rise that collides. **/
	static function collidingCut(levels:Array<String>):TileMap {
		return builderFromSource(cutSource(levels).split('rise 1 { side: "face" span: 1 }').join('rise 1 { side: "face" span: 1 collide: full }'))
			.buildTilemap("m");
	}

	@Test
	public function testATopCornersCutShowsTheLevelBelowInItsTriangle() {
		final map = collidingCut(["000000", "0/1110", "011110"]);
		Assert.equals(1, map.levelAt(1, 1));
		Assert.equals(0, map.levelAtPoint(9, 10), "the north-west triangle cut off: the ground below");
		Assert.equals(1, map.levelAtPoint(15, 15), "past the slant: the level's top");
		Assert.equals(1, map.levelAtPoint(20, 10), "a cell beside it, not cut");
		Assert.equals(0, map.levelAtPoint(-5, 3), "outside the map");
	}

	@Test
	public function testABottomCornersCutIsSolidInTheBandOfItsFace() {
		final map = collidingCut(["000000", "011110", "0/1110", "000000"]);
		final cut = map.collisionAt(1, 2);
		Assert.equals("poly", cut?.shape);
		Assert.equals("cut slope", cut?.from);
		Assert.same([15.5, 24.0, 8.0, 24.0, 8.0, 16.5], cut?.points, "the cut cell below the slant, half a pixel out");
		Assert.equals("cut slope", map.collisionAt(1, 3)?.from, "the face under it: its slanted band");
		Assert.equals("full from rise 1", map.collisionAt(2, 3)?.shape + " from " + map.collisionAt(2, 3)?.from, "the side beside it, whole");
		Assert.isTrue(map.solidAt(9, 23), "the cut cell under the slant");
		Assert.isFalse(map.solidAt(15, 17, 1), "over it: the level's top");
		Assert.isTrue(map.solidAt(9, 25), "the face's band at its west edge");
		Assert.isFalse(map.solidAt(9, 28), "under its foot: open ground");
		Assert.isTrue(map.solidAt(15, 30), "its east edge reaches lower");
		Assert.isTrue(map.solidAt(20, 28), "the side beside it");
		Assert.equals(0, map.levelAtPoint(9, 28));
	}

	// ===== Rules: cells placed by the terrain =====

	/** Every cell of a layer as a row of first letters ("." for none), row by row. **/
	static function layerRows(map:TileMap, layer:String):Array<String> {
		return [
			for (cy in 0...map.height)
				[for (cx in 0...map.width) {
					final name = map.cellAt(layer, cx, cy);
					name == null ? "." : name.charAt(0);
				}].join("")
		];
	}

	static final RULE_TERRAIN = '"........", "..~~~...", "..~~~...", "........", "dddd....", "dddd...."';

	@Test
	public function testARulePlacesItsCellsByTheTerrainTheMapsOwnCellsWinning() {
		final map = builderFromSource(source('#m tilemap { tileset: plains size: 8, 6 legend { ".": grass, "~": water, "d": dirt }
			terrain: [' + RULE_TERRAIN + ']
			layer plants {
				legend { "r": roof }
				rows: ["r       ", "        ", "        ", "        ", "   r    ", "        "]
				rule { on: grass  beside: water  cell: stairs }
				rule { on: dirt  cell: flower }
			} }')).buildTilemap("m");
		Assert.same([
			"rsssss..",
			".s~~~s..",
			".s~~~s..",
			".sssss..",
			"fffr....",
			"ffff....",
		].map(r -> StringTools.replace(r, "~", ".")), layerRows(map, "plants"),
			"stairs on the grass beside the water (diagonals too), flowers on the dirt, the rows' own roofs kept");
	}

	@Test
	public function testAWrittenMapMadeAgainOfRowsKeepsItsRuleLayers() {
		// a world the game works out, of any size, with the written map's tileset, legend and rule layers
		final builder = builderFromSource(source('#m tilemap { tileset: plains size: 2, 1 legend { ".": grass, "~": water, "d": dirt }
			terrain: [".."]
			layer plants {
				legend { "r": roof }
				rows: ["r "]
				rule { on: grass  beside: water  cell: stairs }
				rule { on: dirt  cell: flower }
			} }'));
		final rows = RULE_TERRAIN.split(", ").map(r -> r.substr(1, r.length - 2));
		final map = builder.buildTilemapAs("m", rows);
		Assert.equals(8, map.width);
		Assert.equals(6, map.height);
		Assert.equals("dirt", map.terrainAt(0, 4));
		Assert.same([
			".sssss..",
			".s...s..",
			".s...s..",
			".sssss..",
			"ffff....",
			"ffff....",
		], layerRows(map, "plants"), "the rules place their cells on the new rows; the written roof is not kept");
		Assert.isNull(difference(map, builderFromSource(source('#w tilemap { tileset: plains size: 8, 6 legend { ".": grass, "~": water, "d": dirt }
			terrain: [' + RULE_TERRAIN + ']
			layer plants { legend { "r": roof } rule { on: grass  beside: water  cell: stairs } rule { on: dirt  cell: flower } } }')).buildTilemap("w")),
			"drawn as the written map of the same rows and rules");
		// a change made later places the rules' cells again round it
		map.setTerrain(7, 0, "~");
		Assert.equals("s", (map.cellAt("plants", 6, 0) ?? ".").charAt(0), "grass beside the new water takes a stair");

		Assert.equals("tilemap_size", builderErrorCode(() -> builder.buildTilemapAs("m", ["..", "..."])), "rows of different lengths");
		Assert.equals("tilemap_size", builderErrorCode(() -> builder.buildTilemapAs("m", [])), "no rows");
		Assert.equals("tilemap_legend", builderErrorCode(() -> builder.buildTilemapAs("m", [".x"])), "a character the legend has not");
		Assert.equals("tilemap_size", builderErrorCode(() -> builder.buildTilemapAs("m", ["..", ".."], ["00"])), "levels not the size of the rows");
		Assert.equals("tilemap_legend", builderErrorCode(() -> builder.buildTilemapAs("m", [".."], ["0x"])), "a level that is not a digit");
	}

	@Test
	public function testAMapMadeOfRowsTakesLevelsCornerLayersAndSeveralTilesets() {
		// heights of its own, the size of the rows
		final hill = builderFromSource(source('#m tilemap { tileset: plains size: 1, 1 legend { ".": grass } terrain: ["."] }
			#w tilemap { tileset: plains size: 3, 3 legend { ".": grass } terrain: ["...", "...", "..."] levels: ["000", "010", "000"] }'));
		final raised = hill.buildTilemapAs("m", ["...", "...", "..."], ["000", "010", "000"]);
		Assert.equals(1, raised.levelAt(1, 1));
		Assert.equals(0, raised.levelAt(0, 0));
		Assert.isNull(difference(raised, hill.buildTilemap("w")), "drawn as the written map of the same rows and levels");
		Assert.equals(0, hill.buildTilemapAs("m", ["...", "...", "..."]).levelAt(1, 1), "no levels given: flat");

		// a layer on corners is a row and a column more than the cells; the written posts are not kept
		final fenced = builderFromSource(source(fenceMap('["+++++", "     ", "     ", "     "]'), 'cell fence { autotile: fence16 }'))
			.buildTilemapAs("m", ["..", ".."]);
		Assert.isNull(fenced.cornerCellAt("fences", 0, 0), "no post of the written map");
		fenced.setCornerCell("fences", 2, 2, "+");
		Assert.equals("fence", fenced.cornerCellAt("fences", 2, 2), "the last corner of a 2x2 map takes a post");

		// every tileset of the written map: the second's ground, and its cell placed by a rule
		final both = builderFromSource(source(MARSH + ' #m tilemap { tileset: plains, marsh size: 1, 1 legend { ".": grass "m": mud } terrain: ["."]
			layer things { legend { "f": flower } rule { on: mud  cell: flower } } }'));
		final marsh = both.buildTilemapAs("m", ["..m", ".mm"]);
		Assert.equals("mud", marsh.terrainAt(2, 0));
		Assert.equals(5, marsh.metadataAt(1, 1).getIntOrDefault("cost", 0), "the second tileset's metadata");
		Assert.same(["..f", ".ff"], layerRows(marsh, "things"));
		// a screen loaded again builds its map from the file's new builder, changes it, and the reload
		// then reads every showing map from that builder: there is nothing new to read
		marsh.setTerrain(0, 0, "m");
		both.refreshTilemap(marsh);
		Assert.equals("mud", marsh.terrainAt(0, 0), "a map of several tilesets read again by its own builder keeps its changes");
	}

	@Test
	public function testAMapMadeOfRowsReadsItsWrittenMapAgainOnAReload() {
		function written(rule:String, legend:String):String {
			return source('#m tilemap { tileset: plains size: 2, 1 legend { $legend } terrain: [".."]
				layer plants { legend { "r": roof } rule { $rule } } }');
		}
		function reload(map:TileMap, by:bh.multianim.MultiAnimBuilder) {
			TileMap.showing.push(map);
			try {
				TileMap.builderReplaced(map.sourceName, by.refreshTilemap);
			} catch (e:Dynamic) {
				TileMap.showing.remove(map);
				throw e;
			}
			TileMap.showing.remove(map);
		}
		final all = '".": grass, "~": water, "d": dirt';
		final builder = builderFromSource(written("on: dirt  cell: flower", all));
		final rows = RULE_TERRAIN.split(", ").map(r -> r.substr(1, r.length - 2));
		final map = builder.buildTilemapAs("m", rows);
		Assert.equals("ffff....", layerRows(map, "plants")[4]);

		// its own builder has nothing new: the map and what the game changed in it stay
		map.setTerrain(0, 0, "~");
		reload(map, builder);
		Assert.equals("water", map.terrainAt(0, 0), "read again by the builder that made it: left as it is");

		// the file's rule changed: the reload places by the new one, on the rows the game gave
		final edited = builderFromSource(written("on: dirt  cell: stairs", all));
		reload(map, edited);
		Assert.equals("ssss....", layerRows(map, "plants")[4], "the reloaded file's rule places its cells");
		Assert.equals(8, map.width, "the size of the rows, not of the written map");
		Assert.equals(6, map.height);
		Assert.equals("grass", map.terrainAt(0, 0), "made again of the rows it was made of");
		Assert.isTrue(map.tileset == edited.getTilesetDef("plains").def, "from the reloaded tileset");
		Assert.isNull(difference(map, edited.buildTilemapAs("m", rows)), "drawn as the reloaded builder makes it of the same rows");
		// and from then on that builder has nothing new
		map.setTerrain(0, 0, "~");
		reload(map, edited);
		Assert.equals("water", map.terrainAt(0, 0), "read once: a second reading by the same builder changes nothing");

		// a character of the rows the reloaded legend has no more fails the reload, the map as it was
		final narrowed = builderFromSource(written("on: grass  cell: flower", '".": grass, "~": water'));
		Assert.equals("tilemap_legend", builderErrorCode(() -> reload(map, narrowed)), "the rows have a d the legend has not");
		Assert.equals("ssss....", layerRows(map, "plants")[4], "left as it was");
		// the written map gone from the file
		final gone = builderFromSource(source('#other tilemap { tileset: plains size: 1, 1 legend { ".": grass } terrain: ["."] }'));
		Assert.equals("missing_ref", builderErrorCode(() -> reload(map, gone)), "no written map to be made as");
	}

	@Test
	public function testARulesDrawsAreItsOwnTheSameEveryBuild() {
		final rows = [for (_ in 0...20) '"' + StringTools.lpad("", ".", 20) + '"'].join(", ");
		function make(seed:Int):TileMap {
			return builderFromSource(source('#m tilemap { tileset: plains size: 20, 20 legend { ".": grass } terrain: [' + rows + ']
				layer plants { seed: ' + seed + ' rule { on: grass  chance: 25%  cell: flower 3 | stairs } } }')).buildTilemap("m");
		}
		final a = layerRows(make(7), "plants");
		Assert.same(a, layerRows(make(7), "plants"), "the same seed, the same cells");
		Assert.notEquals(a.join(""), layerRows(make(8), "plants").join(""), "another seed, other cells");
		var flowers = 0, stairs = 0;
		for (row in a)
			for (i in 0...row.length)
				switch row.charAt(i) {
					case "f": flowers++;
					case "s": stairs++;
					default:
				}
		final placed = flowers + stairs;
		Assert.isTrue(placed > 60 && placed < 140, "about a quarter of 400 cells: " + placed);
		Assert.isTrue(flowers > stairs * 2, "three flowers to a stair: " + flowers + " to " + stairs);
	}

	@Test
	public function testARuleReadsLevelsNeighboursAndLeavesSidesBare() {
		final map = builderFromSource(source('#m tilemap { tileset: plains size: 6, 7 legend { ".": grass, "~": water }
			terrain: ["......", "......", "......", "......", "......", "~.....", "......"]
			levels: ["111111", "111111", "000000", "000000", "000000", "000000", "000000"]
			layer plants {
				rule { on: grass  level: 1  cell: flower }
				rule { on: grass  level: 0  not beside: water  cell: stairs }
			} }')).buildTilemap("m");
		Assert.same([
			"ffffff",
			"ffffff",
			"......",
			"......",
			"..ssss",
			"..ssss",
			"..ssss",
		], layerRows(map, "plants"), "flowers up on level 1, none on the face under it (two cells), stairs away from the water");
	}

	@Test
	public function testAChangeOfTerrainPlacesTheRulesCellsAgainButNotTheGamesOwn() {
		final map = builderFromSource(source('#m tilemap { tileset: plains size: 8, 6 legend { ".": grass, "~": water, "d": dirt }
			terrain: [' + RULE_TERRAIN + ']
			layer plants {
				rule { on: grass  beside: water  cell: stairs }
				rule { on: dirt  cell: tree }
			} }', 'cell tree { size: 2, 2 }')).buildTilemap("m");
		Assert.same([".sssss..", ".s...s..", ".s...s..", ".sssss..", "tttt....", "tttt...."], layerRows(map, "plants"));
		Assert.same({x: 0, y: 4, width: 2, height: 2}, objectBox(map.objectAt("plants", 1, 5)), "a tree of 2x2 cells on the dirt");
		Assert.same({x: 2, y: 4, width: 2, height: 2}, objectBox(map.objectAt("plants", 3, 4)));

		// the pond filled: no stairs beside it any more
		for (cy in 1...3)
			for (cx in 2...5)
				map.setTerrain(cx, cy, ".");
		Assert.same(["........", "........", "........", "........", "tttt....", "tttt...."], layerRows(map, "plants"));
		// the game's own space stays empty: a new pond beside it does not put stairs there
		map.setCell("plants", 6, 0, " ");
		map.setTerrain(7, 0, "~");
		Assert.same(["........", "......ss", "........", "........", "tttt....", "tttt...."], layerRows(map, "plants"),
			"stairs beside the new pond, but not where the game cleared the layer");
		// dirt under a tree turned to grass: the trees near it placed again where they fit
		map.setTerrain(0, 5, ".");
		Assert.isNull(map.objectAt("plants", 0, 4), "a tree needs dirt under each of its cells");
		Assert.same({x: 1, y: 4, width: 2, height: 2}, objectBox(map.objectAt("plants", 2, 4)), "one cell over, on the dirt left");
	}

	static function objectBox(o:Null<TilemapObject>):Null<{x:Int, y:Int, width:Int, height:Int}> {
		return o == null ? null : {x: o.x, y: o.y, width: o.width, height: o.height};
	}

	/** A map seen from the side: ground with a gap and a pool, a wall each end, a ledge in the air, air (no terrain) elsewhere. **/
	static function sideViewSource(layers:String, ?extraTileset:String = ""):String {
		return source('#m tilemap { tileset: plains size: 8, 6 legend { "#": grass, "~": water, " ": none }
			terrain: [
				"       #",
				"   ##   ",
				"        ",
				"#    ~~#",
				"###  ###",
				"########"]
			' + layers + ' }', extraTileset);
	}

	@Test
	public function testARuleIsPlacedOnAnEmptyCellAndByTheNeighbourInOneDirection() {
		final map = builderFromSource(sideViewSource('
			layer pebbles { rule { on: none  below: grass  cell: flower } }
			layer moss { rule { on: grass  above: none  cell: stairs } }
			layer reeds { rule { on: grass  not above: water  cell: flower } }
			layer brackets { rule { on: none  left: grass  not right: grass  cell: roof } }
			layer ends { rule { on: grass  left: none  cell: roof } }')).buildTilemap("m");
		final pebbles = ["...ff...", "........", "f......f", ".ff.....", "...ff...", "........"];
		final moss = [".......s", "...ss...", "........", "s......s", ".ss.....", "...ss..."];
		Assert.same(pebbles, layerRows(map, "pebbles"), "on: none, below: grass: only in the air right over grass (not over the water, nor over the gap)");
		Assert.same(moss, layerRows(map, "moss"),
			"on: grass, above: none: the grass with air over it, the top row's too (outside the map is none); not under the pool, nor down a wall's face");
		Assert.same([".......f", "...ff...", "........", "f......f", "fff....f", "ffffffff"], layerRows(map, "reeds"),
			"not above: water: every grass cell but the two under the pool");
		Assert.same(["........", ".....r..", "........", ".r......", "...r....", "........"], layerRows(map, "brackets"),
			"left: and not right: together: air with grass on its left and none on its right");
		Assert.same([".......r", "...r....", "........", "r.......", "r....r..", "r......."], layerRows(map, "ends"),
			"left: none: air on its left, the map's left border too");

		// a change: the wall grows a cell, the rules' cells about it placed again
		map.setTerrain(1, 3, "#");
		Assert.same(["...ff...", "........", "ff.....f", "..f.....", "...ff...", "........"], layerRows(map, "pebbles"), "the pebble now over the new cell");
		Assert.same([".......s", "...ss...", "........", "ss.....s", "..s.....", "...ss..."], layerRows(map, "moss"), "moss on the new top, none under it");
		map.setTerrain(1, 3, " ");
		Assert.same(pebbles, layerRows(map, "pebbles"), "and back");
		Assert.same(moss, layerRows(map, "moss"));
	}

	@Test
	public function testARulesNeighboursOutsideTheMapAreNoneAndAnObjectIsTestedFromItsAnchor() {
		// seen from above: grass with one hole
		final map = builderFromSource(source('#m tilemap { tileset: plains size: 7, 7 legend { ".": grass, " ": none }
			terrain: [".......", ".......", ".......", "... ...", ".......", ".......", "......."]
			layer rim {
				rule { on: grass  beside: none  cell: roof }
				rule { on: grass  not beside: none  cell: flower }
			} }')).buildTilemap("m");
		Assert.same(["rrrrrrr", "rfffffr", "rfrrrfr", "rfr.rfr", "rfrrrfr", "rfffffr", "rrrrrrr"], layerRows(map, "rim"),
			"beside: none: around the hole and all along the border; not beside: none: the rest");

		// a tree of 2x2 cells, its anchor the lower left: below: is read from the anchor alone, on: for all four
		final trees = builderFromSource(sideViewSource('layer trees { rule { on: none  below: grass  cell: tree } }', 'cell tree { size: 2, 2 }')).buildTilemap("m");
		Assert.same({x: 0, y: 1, width: 2, height: 2}, objectBox(trees.objectAt("trees", 1, 1)),
			"its anchor stands over the left wall; the cell beside it has air below, and the tree is placed all the same");
		Assert.same({x: 2, y: 2, width: 2, height: 2}, objectBox(trees.objectAt("trees", 3, 2)), "the next one that fits: four cells of air, grass under its anchor");
		Assert.isNull(trees.objectAt("trees", 3, 0), "over the ledge it would reach out of the map: on: is a cell of the map");
		Assert.isNull(trees.objectAt("trees", 4, 4), "none in the gap: from one anchor it runs into the tree before it, from the other into the ground");
	}

	@Test
	public function testRuleErrors() {
		function expect(fragment:String, layer:String, ?pos:haxe.PosInfos) {
			final error = parseExpectingError(source('#m tilemap { tileset: plains size: 2, 1 legend { ".": grass } terrain: [".."] layer p { ' + layer + ' } }'));
			Assert.notNull(error, 'expected an error with "$fragment"', pos);
			if (error != null) Assert.stringContains(fragment, error, pos);
		}
		expect("layer p: rule: on: is required", "rule { cell: flower }");
		expect("layer p: rule: cell: is required", "rule { on: grass }");
		expect("layer p: rule: chance: is more than 0 and at most 100%", "rule { on: grass chance: 150% cell: flower }");
		expect("layer p: rule: chance: is more than 0", "rule { on: grass chance: 0 cell: flower }");
		expect("layer p: rule: level: 3..1 runs backwards", "rule { on: grass level: 3..1 cell: flower }");
		expect("layer p: rule: not is followed by beside:", "rule { on: grass not near: water cell: flower }");
		expect("layer p: rule: cell: flower is given twice", "rule { on: grass cell: flower | flower }");
		expect("layer p: rule: on: grass is given twice", "rule { on: grass, grass cell: flower }");
		expect("layer p: rule: unexpected property", "rule { on: grass cell: flower near: water }");
		expect("layer p: rule: above: is given twice", "rule { on: grass above: none above: water cell: flower }");
		expect("layer p: rule: not left: is given twice", "rule { on: grass not left: none left: dirt not left: water cell: flower }");
		expect("layer p: rule: below: none is given twice", "rule { on: grass below: none, none cell: flower }");
		expect("layer p: rule: not is followed by beside:, above:, below:, left: or right:", "rule { on: grass not on: water cell: flower }");
		expect("layer p: seed: is for its rules' draws", "seed: 3");
		expect("layer p: on: corners has its posts written in its rows", 'on: corners legend { "f": flower } rows: ["   ", "   "] rule { on: grass cell: flower }');
		Assert.isNull(parseExpectingError(source('#m tilemap { tileset: plains size: 2, 1 legend { ".": grass } terrain: [".."]
			layer p { seed: 4 rule { on: grass, dirt beside: water, dirt not beside: dirt level: 0..2 chance: 0.5 cell: flower 2.5 | stairs } } }')),
			"every property; a rule's layer needs no rows");
		Assert.equals("tilemap_rule", builderErrorCode(() -> builderFromSource(source('#m tilemap { tileset: plains size: 2, 1 legend { ".": grass } terrain: [".."]
			layer p { rule { on: lava cell: flower } } }')).buildTilemap("m")), "a terrain the tileset has not");
		Assert.isNull(parseExpectingError(source('#m tilemap { tileset: plains size: 2, 1 legend { ".": grass } terrain: [".."]
			layer p { rule { on: none, grass above: none, water not above: dirt below: grass not below: none left: none not left: water right: dirt Not Right: water
				beside: none not beside: none cell: flower } } }')), "every direction and its not form, none in every list");

		function ruleError(map:String):Null<BuilderError> {
			try {
				builderFromSource(source(map)).buildTilemap("m");
			} catch (e:BuilderError)
				return e;
			return null;
		}
		final unknown = ruleError('#m tilemap { tileset: plains size: 2, 1 legend { ".": grass } terrain: [".."] layer p { rule { on: grass not below: lava cell: flower } } }');
		Assert.equals("tilemap_rule", unknown?.code);
		Assert.stringContains("has not below: lava, which is not a terrain of tileset", unknown?.message ?? "");
		final hex = ruleError('#h tileset { grid: hex, 32, 28, pointy, odd atlas: "fp" terrain w { cells: "grass" } }
			#m tilemap { tileset: h size: 2, 1 legend { ".": w } terrain: [".."] layer p { rule { on: w above: none cell: flower } } }');
		Assert.equals("tilemap_rule", hex?.code, "a direction of the screen is the square grid's");
		Assert.stringContains("has above:, the cell's one neighbour that way on the screen, which is for the square grid; on the hex grid", hex?.message ?? "");
		final iso = ruleError('#i tileset { grid: isometric, 32, 16 atlas: "fp" terrain w { cells: "grass" } }
			#m tilemap { tileset: i size: 2, 1 legend { ".": w } terrain: [".."] layer p { rule { on: w not left: w cell: flower } } }');
		Assert.equals("tilemap_rule", iso?.code);
		Assert.stringContains("has not left:, the cell's one neighbour that way on the screen, which is for the square grid; on the isometric grid", iso?.message ?? "");
		Assert.isNull(ruleError('#h tileset { grid: hex, 32, 28, pointy, odd atlas: "fp" terrain w { cells: "grass" } }
			#m tilemap { tileset: h size: 2, 1 legend { ".": w } terrain: [".."] layer p { rule { on: w beside: none cell: flower } } }'),
			"beside: none on any grid");
	}

	// ===== Flipped and turned cells =====

	/**
		Whether the cell at `cx` of the first row is the cell at 0 turned so: `flipX`, `flipY` (mirrored),
		then `quarters` quarter turns clockwise. A frame drawn whole over its cell, so every pixel tells.
	**/
	static function cellIsTurned(pixels:hxd.Pixels, cx:Int, flipX:Bool, flipY:Bool, quarters:Int, size:Int):Bool {
		for (y in 0...size)
			for (x in 0...size) {
				// undo the turns, then the flips: where the pixel came from in the plain cell
				var sx = x, sy = y;
				for (_ in 0...quarters) {
					final t = sx;
					sx = sy;
					sy = size - 1 - t;
				}
				if (flipX) sx = size - 1 - sx;
				if (flipY) sy = size - 1 - sy;
				if (pixels.getPixel(cx * size + x, y) != pixels.getPixel(sx, sy)) return false;
			}
		return true;
	}

	@Test
	public function testALayersCellIsDrawnFlippedAndTurnedAsItsLegendSays() {
		final map = builderFromSource(source('#m tilemap { tileset: plains size: 8, 1 legend { ".": stone } terrain: ["........"]
			layer marks { legend { "f": flower, "x": flower flipX, "y": flower flipY, "r": flower rot90, "h": flower rot180, "l": flower rot270, "d": flower rot90 flipX }
				rows: ["fxyrhld "] } }', 'terrain stone { cells: "roof" }')).buildTilemap("m");
		final pixels = pixelsOf(map);
		Assert.isTrue(cellIsTurned(pixels, 1, true, false, 0, 8), "flipX: mirrored left to right");
		Assert.isTrue(cellIsTurned(pixels, 2, false, true, 0, 8), "flipY: upside down");
		Assert.isTrue(cellIsTurned(pixels, 3, false, false, 1, 8), "rot90: a quarter turn clockwise, in its own cell");
		Assert.isTrue(cellIsTurned(pixels, 4, false, false, 2, 8), "rot180: a half turn");
		Assert.isTrue(cellIsTurned(pixels, 5, false, false, 3, 8), "rot270: three quarters");
		Assert.isTrue(cellIsTurned(pixels, 6, true, false, 1, 8), "flipped first, then turned, whatever order they are written in");
		Assert.isFalse(cellIsTurned(pixels, 3, false, false, 3, 8), "the flower is turned the one way, not the other");

		Assert.equals("flower", map.cellAt("marks", 1, 0), "a turned cell keeps its name");
		Assert.equals("", map.objectAt("marks", 0, 0)?.turn, "the plain one");
		Assert.equals("flipX", map.objectAt("marks", 1, 0)?.turn);
		Assert.equals("rot180", map.objectAt("marks", 4, 0)?.turn, "a half turn as written");
		Assert.equals("flipX rot90", map.objectAt("marks", 6, 0)?.turn, "flips first, then the turn");
	}

	@Test
	public function testATurnedObjectOfSeveralCellsCoversWhatItDid() {
		final map = builderFromSource(source('#m tilemap { tileset: plains size: 4, 2 legend { ".": grass } terrain: ["....", "...."]
			layer props { legend { "t": tree, "u": tree rot90 } rows: ["    ", "t u "] } }', 'cell tree { size: 2, 2 }')).buildTilemap("m");
		map.redraw();
		Assert.same({x: 0, y: 0, width: 2, height: 2}, objectBox(map.objectAt("props", 1, 0)));
		Assert.same({x: 2, y: 0, width: 2, height: 2}, objectBox(map.objectAt("props", 3, 0)), "turned a quarter about its own square");
		Assert.equals("rot90", map.objectAt("props", 3, 0)?.turn);

		// drawn among the actors, on a ground of one colour: the turned tree is the plain one turned in its square
		final drawn = builderFromSource(source('#solid autotile { format: corner tileSize: 8 demo: #224422, #224422 }
			#m tilemap { tileset: plains size: 4, 2 legend { ".": solid } terrain: ["....", "...."]
			layer props { legend { "t": tree, "u": tree rot90 } rows: ["    ", "t u "] } }', 'cell tree { size: 2, 2 } terrain solid { autotile: solid }')).buildTilemap("m");
		final pixels = pixelsOf(drawn);
		Assert.isTrue(cellIsTurned(pixels, 1, false, false, 1, 16), "a quarter turn clockwise among the actors, standing where the plain one would");
		Assert.isFalse(cellIsTurned(pixels, 1, false, false, 3, 16), "not the other way");
	}

	/** A connect16 autotile whose every piece is the flower (as `petal`), turned as `turn` says. **/
	static function turningFlowers(turn:String):String {
		return '#flowers autotile { format: connect16 tileSize: 8 sheet: "fp", name: "petal" mapping: [' + [for (_ in 0...16) "0 " + turn].join(", ") + '] }';
	}

	static inline var PETAL = 'petal: 16, 8, 8, 8, index: 0';

	@Test
	public function testACellDrawnByAnAutotileIsTurnedAsItsMappingSays() {
		// the piece a mapping turns is drawn turned in its cell, as a legend turns a plain cell (the
		// flower in cell 0); it was drawn as the source sits
		for (turn in [
			{words: "rot90", flipX: false, quarters: 1},
			{words: "rot270", flipX: false, quarters: 3},
			{words: "flipX rot90", flipX: true, quarters: 1},
			{words: "rot180", flipX: false, quarters: 2}
		]) {
			final map = builderFromSource(source(turningFlowers(turn.words) + ' #m tilemap { tileset: plains size: 3, 1 legend { ".": stone } terrain: ["..."]
				layer marks { legend { "f": flower, "b": bloom } rows: ["fbb"] } }', 'terrain stone { cells: "roof" } cell bloom { autotile: flowers }', PETAL))
				.buildTilemap("m");
			final pixels = pixelsOf(map);
			Assert.isTrue(cellIsTurned(pixels, 1, turn.flipX, false, turn.quarters, 8), turn.words + ": the end piece");
			Assert.isTrue(cellIsTurned(pixels, 2, turn.flipX, false, turn.quarters, 8), turn.words + ": the piece joined to it");
			Assert.isFalse(cellIsTurned(pixels, 1, turn.flipX, false, 0, 8), turn.words + ": not as the source sits");
		}
	}

	/** Whether the `size` square at (ox, oy) of `turned` is that of `plain` turned `quarters` quarter turns clockwise. **/
	static function squareIsTurned(turned:hxd.Pixels, plain:hxd.Pixels, ox:Int, oy:Int, size:Int, quarters:Int):Bool {
		for (y in 0...size)
			for (x in 0...size) {
				var sx = x, sy = y;
				for (_ in 0...quarters) {
					final t = sx;
					sx = sy;
					sy = size - 1 - t;
				}
				if (turned.getPixel(ox + x, oy + y) != plain.getPixel(ox + sx, oy + sy)) return false;
			}
		return true;
	}

	@Test
	public function testAPostOnACornerIsTurnedAsItsAutotilesMappingSays() {
		// a post at corner (1, 1) is drawn in the 8x8 square at (4, 4); turned by its mapping in it, under
		// the actors or among them
		for (draw in ["", "draw: sorted"]) {
			function drawn(turn:String):hxd.Pixels {
				return pixelsOf(builderFromSource(source(turningFlowers(turn) + ' #m tilemap { tileset: plains size: 3, 3 legend { ".": stone } terrain: ["...", "...", "..."]
					layer fences { on: corners ' + draw + ' legend { "+": post } rows: ["    ", " +  ", "    ", "    "] } }',
					'terrain stone { cells: "roof" } cell post { autotile: flowers }', PETAL)).buildTilemap("m"));
			}
			final plain = drawn("");
			final what = draw == "" ? "under the actors" : "among them";
			Assert.isTrue(squareIsTurned(drawn("rot90"), plain, 4, 4, 8, 1), what + ": rot90");
			Assert.isTrue(squareIsTurned(drawn("rot270"), plain, 4, 4, 8, 3), what + ": rot270");
			Assert.isFalse(squareIsTurned(drawn("rot90"), plain, 4, 4, 8, 3), what + ": the one way, not the other");
		}
	}

	@Test
	public function testAnAutotileThatTurnsAPieceAQuarterIsRefusedOffTheSquareGrid() {
		// a diamond turned a quarter is not one: an isometric map refuses the autotile before it draws
		function isoMap(turn:String):String {
			return '
				#fp atlas2("$TILESET_PNG") { face: 296, 112, 8, 8  $PETAL }
				#flowers autotile { format: corner tileSize: 8 sheet: "fp", name: "petal" mapping: [' + [for (_ in 0...16) "0 " + turn].join(", ") + '] }
				#iso tileset { grid: isometric, 16, 8  atlas: "fp"  terrain grass { cells: "face" }  terrain bed { autotile: flowers } }
				#m tilemap { tileset: iso size: 2, 2 legend { ".": grass, "b": bed } terrain: [".b", ".."] }';
		}
		Assert.equals("tilemap_grid", builderErrorCode(() -> builderFromSource(isoMap("rot90")).buildTilemap("m")));
		Assert.isNull(builderErrorCode(() -> builderFromSource(isoMap("rot180")).buildTilemap("m").redraw()), "a half turn keeps a diamond");
	}

	@Test
	public function testATurnedCellsShapeIsTurnedWithIt() {
		final map = builderFromSource(source('#m tilemap { tileset: plains size: 11, 1 legend { ".": grass } terrain: ["..........."]
			layer things { legend { "s": slant, "1": slant flipX, "2": slant rot90, "3": slant flipY rot90, "9": slant rot180,
				"l": ledge, "4": ledge rot90, "5": ledge flipY, "6": ledge rot270, "7": post flipX, "8": post rot90 }
				rows: ["s1239l45678"] } }', 'cell slant { collide: slope ne } cell ledge { collide: oneway top } cell post { collide: poly(0, 0, 4, 0, 0, 2) }',
			'slant: 16, 8, 8, 8\nledge: 16, 8, 8, 8\npost: 16, 8, 8, 8')).buildTilemap("m");
		final side = (cx:Int) -> map.collisionAt(cx, 0)?.side;
		Assert.equals("ne", side(0), "as written");
		Assert.equals("nw", side(1), "flipX: the corner across");
		Assert.equals("se", side(2), "rot90: a corner on, clockwise");
		Assert.equals("sw", side(3), "flipY, then rot90: se, then sw");
		Assert.equals("sw", side(4), "rot180: the corner opposite");
		Assert.equals("top", side(5));
		Assert.equals("right", side(6), "a one-way top turned a quarter: solid to what comes in from the right");
		Assert.equals("bottom", side(7));
		Assert.equals("left", side(8));
		Assert.same([80.0, 0.0, 76.0, 0.0, 80.0, 2.0], map.collisionAt(9, 0)?.points, "a polygon mirrored in its cell");
		Assert.same([88.0, 0.0, 88.0, 4.0, 86.0, 0.0], map.collisionAt(10, 0)?.points, "a polygon turned in its cell");
		Assert.isTrue(map.solidAt(87.5, 0.5), "inside the turned triangle, on the right of its cell");
		Assert.isFalse(map.solidAt(80.5, 0.5), "its left is clear now");
	}

	@Test
	public function testARulePlacesTurnedCells() {
		final rows = [for (_ in 0...16) '"' + StringTools.lpad("", ".", 16) + '"'].join(", ");
		final ownRows = ['"x               "'].concat([for (_ in 1...16) '"                "']).join(", ");
		final map = builderFromSource(source('#m tilemap { tileset: plains size: 16, 16 legend { ".": grass } terrain: [' + rows + ']
			layer plants { legend { "x": flower flipX } rows: [' + ownRows + '] seed: 2 rule { on: grass  chance: 50%  cell: flower | flower flipX | flower rot90 } } }'))
			.buildTilemap("m");
		final seen = new Map<String, Int>();
		for (cy in 0...16)
			for (cx in 0...16) {
				final o = map.objectAt("plants", cx, cy);
				if (o != null) seen.set(o.turn, (seen.exists(o.turn) ? seen.get(o.turn) : 0) + 1);
			}
		final count = (turn:String) -> seen.exists(turn) ? seen.get(turn) : 0;
		Assert.isTrue(count("") > 10, "plain flowers: " + count(""));
		Assert.isTrue(count("flipX") > 10, "flipped ones, the legend's among them: " + count("flipX"));
		Assert.isTrue(count("rot90") > 10, "turned ones: " + count("rot90"));
		Assert.equals("flipX", map.objectAt("plants", 0, 0)?.turn, "the rows' own");
	}

	@Test
	public function testTurnErrors() {
		function expect(fragment:String, map:String, ?pos:haxe.PosInfos) {
			final error = parseExpectingError(source(map));
			Assert.notNull(error, 'expected an error with "$fragment"', pos);
			if (error != null) Assert.stringContains(fragment, error, pos);
		}
		final layer = (l:String) -> '#m tilemap { tileset: plains size: 2, 1 legend { ".": grass } terrain: [".."] layer p { ' + l + ' } }';
		expect('".": a terrain is not flipped or turned', '#m tilemap { tileset: plains size: 2, 1 legend { ".": grass flipX } terrain: [".."] }');
		expect('"f": flower: flipX given twice', layer('legend { "f": flower flipX flipX } rows: ["f "]'));
		expect('"f": flower: one rotation only (rot90, rot180 or rot270)', layer('legend { "f": flower rot90 rot270 } rows: ["f "]'));
		expect("layer p: on: corners draws each post by its autotile", layer('on: corners legend { "f": flower flipX } rows: ["   ", "   "]'));
		expect("layer p: rule: cell: flower turned so is given twice", layer("rule { on: grass cell: flower flipX | flower flipX }"));
		Assert.isNull(parseExpectingError(source(layer('legend { "f": flower flipY rot90, "g": flower } rows: ["fg"] rule { on: grass cell: flower | flower flipX }'))),
			"a cell plain and turned, in the legend and in a rule");

		function buildError(map:String, extraTileset:String, extraAtlas:String):Null<String> {
			return builderErrorCode(() -> builderFromSource(source(map, extraTileset, extraAtlas)).buildTilemap("m"));
		}
		Assert.equals("tilemap_cell_turn", buildError(FENCE_AUTOTILE + layer('legend { "f": fence flipX } rows: ["f "]'), "cell fence { autotile: fence16 }", ""),
			"a cell its autotile draws, joined to those beside it");
		Assert.equals("tilemap_cell_turn", buildError(layer('legend { "w": wide rot90 } rows: ["w "]'), "", "wide: 0, 0, 16, 8"),
			"a quarter turn of a frame not square");
		Assert.equals("tilemap_cell_turn", buildError(layer('legend { "t": tree rot270 } rows: ["t "]'), "cell tree { size: 2, 1 }", ""),
			"a quarter turn of an object not square");
		Assert.isNull(buildError(layer('legend { "w": wide flipX flipY } rows: ["w "]'), "", "wide: 0, 0, 16, 8"), "a frame of any size flipped");
		Assert.isNull(buildError(layer('legend { "t": tree rot180 } rows: ["t "]'), "cell tree { size: 2, 1 }", ""), "a half turn is two flips: any size");
	}

	// ===== A layer's offset and parallax =====

	static final ONE_COLOUR = '#solid autotile { format: corner tileSize: 8 demo: #224422, #224422 }';

	@Test
	public function testALayersOffsetMovesItsPicturesNotItsCells() {
		function make(offset:String):TileMap {
			return builderFromSource(source(ONE_COLOUR + ' #m tilemap { tileset: plains size: 4, 3 legend { ".": solid } terrain: ["....", "....", "...."]
				layer marks { ' + offset + ' legend { "f": flower } rows: ["    ", " f  ", "    "] } }', 'terrain solid { autotile: solid } cell flower { collide: full }')).buildTilemap("m");
		}
		final plain = pixelsOf(make(""));
		final moved = make("offset: 3, -2");
		final pixels = pixelsOf(moved);
		var same = true;
		for (y in 0...8)
			for (x in 0...8)
				if (pixels.getPixel(8 + x + 3, 8 + y - 2) != plain.getPixel(8 + x, 8 + y)) same = false;
		Assert.isTrue(same, "the flower drawn 3 px right and 2 px up");
		Assert.equals(plain.getPixel(20, 12), pixels.getPixel(8, 14), "the ground where it was");
		Assert.equals("flower", moved.cellAt("marks", 1, 1), "its cell where the rows put it");
		Assert.equals("full", moved.collisionAt(1, 1)?.shape, "and its shape");
		Assert.isNull(moved.collisionAt(2, 1), "none in the cell it was drawn over");
	}

	/** A map of 64 x 8 cells in chunks of 4, a layer `clouds` with one flower at (14, 0), its parallax as given. **/
	static function parallaxMap(parallax:String):TileMap {
		final terrain = [for (_ in 0...8) '"' + StringTools.lpad("", ".", 64) + '"'].join(", ");
		final clouds = ['"' + StringTools.rpad("              f", " ", 64) + '"'].concat([for (_ in 1...8) '"' + StringTools.lpad("", " ", 64) + '"']).join(", ");
		final map = builderFromSource(source('#m tilemap { tileset: plains size: 64, 8 legend { ".": grass } terrain: [' + terrain + ']
			layer clouds { ' + parallax + ' legend { "f": flower } rows: [' + clouds + '] } }')).buildTilemap("m");
		map.setChunkSize(4);
		return map;
	}

	static function cloudPass(map:TileMap):h2d.Object {
		return @:privateAccess map.passes[map.underPass];
	}

	@Test
	public function testAParallaxLayerScrollsAtItsOwnSpeed() {
		final map = parallaxMap("parallax: 0.5");
		map.cull(200, 16, 64, 32);
		Assert.equals(100.0, cloudPass(map).x, "half the view's way: the layer moved on as far as it is held back");
		Assert.equals(8.0, cloudPass(map).y);
		final chunks = @:privateAccess map.chunks;
		Assert.isTrue(chunks[3].shown, "the flower at x 112 is drawn at 212, in view: its chunk is shown");
		Assert.isFalse(chunks[0].shown, "a chunk neither the map nor the layer reaches");
		Assert.isTrue(chunks[7].shown, "the map's own chunks in view");
		@:privateAccess map.drawDirty(true);
		Assert.isFalse(chunks[3].dirty, "drawn");
		Assert.isTrue(chunks[1].dirty, "the rest wait");

		// the view moved: the layer with it, at its speed
		map.cull(0, 0, 64, 32);
		Assert.equals(0.0, cloudPass(map).x, "at the view's start, where its rows put it");
		Assert.isFalse(chunks[3].shown, "the flower at 112 is out of view now");
		Assert.isTrue(chunks[0].shown);
		map.cullNone();
		Assert.equals(0.0, cloudPass(map).x, "no view: drawn as written");
		Assert.equals("flower", map.cellAt("clouds", 14, 0), "its cells are read where the rows put them");
	}

	@Test
	public function testAParallaxLayerTakesAFactorForEachWay() {
		final map = parallaxMap("parallax: 0.5, 0");
		map.cull(40, 24, 64, 32);
		Assert.equals(20.0, cloudPass(map).x);
		Assert.equals(24.0, cloudPass(map).y, "0: it stays on screen up and down");
		final still = parallaxMap("parallax: 1");
		still.cull(40, 24, 64, 32);
		Assert.equals(0.0, cloudPass(still).x, "1 is the map's own speed");
		Assert.equals(0, @:privateAccess still.parallaxLayers.length);
	}

	@Test
	public function testOffsetAndParallaxErrors() {
		function expect(fragment:String, layer:String, ?pos:haxe.PosInfos) {
			final error = parseExpectingError(source('#m tilemap { tileset: plains size: 2, 1 legend { ".": grass } terrain: [".."] layer p { ' + layer + ' } }'));
			Assert.notNull(error, 'expected an error with "$fragment"', pos);
			if (error != null) Assert.stringContains(fragment, error, pos);
		}
		expect("layer p: offset: is given twice", 'offset: 1, 2 offset: 3, 4 legend { "f": flower } rows: ["f "]');
		expect("layer p: parallax: is given twice", 'parallax: 0.5 parallax: 0.2 legend { "f": flower } rows: ["f "]');
		expect("layer p: parallax: is 0 or more", 'parallax: 0.5, -1 legend { "f": flower } rows: ["f "]');
		Assert.isNull(parseExpectingError(source('#m tilemap { tileset: plains size: 2, 1 legend { ".": grass } terrain: [".."]
			layer p { offset: -2, 3 parallax: 0.25, 1.5 legend { "f": flower } rows: ["f "] } }')), "both, any offset and any factor from 0");

		function buildError(map:String):Null<String> {
			return builderErrorCode(() -> builderFromSource(source(map)).buildTilemap("m"));
		}
		Assert.equals("tilemap_layer_parallax", buildError('#m tilemap { tileset: plains size: 2, 1 legend { ".": grass } terrain: [".."]
			layer p { draw: sorted parallax: 0.5 legend { "f": flower } rows: ["f "] } }'), "a cell sorted among the actors stands where the map has it");
		Assert.equals("tilemap_layer_parallax", buildError('#h tileset { grid: hex, 32, 28, pointy, odd atlas: "fp" terrain w { cells: "grass" } }
			#m tilemap { tileset: h size: 2, 1 legend { ".": w } terrain: [".."] layer p { parallax: 0.5 legend { "f": flower } rows: ["f "] } }'), "the square grid only");
		Assert.isNull(buildError('#m tilemap { tileset: plains size: 2, 1 legend { ".": grass } terrain: [".."]
			layer p { draw: top parallax: 0 legend { "f": flower } rows: ["f "] } }'), "on top, held on screen");
	}

	/** On hex cells only a hex64 autotile reads a cell's sides: blob47, cross and connect16 read a square cell's neighbours, two of which are no neighbours of a hex, wherever the tileset names them. **/
	public function testAHexMapTakesHex64AutotilesOnly() {
		final autotiles = '#hex autotile { format: hex64 tileSize: 16 demo: #224422, #44AA44 }
			#blob autotile { format: blob47 tileSize: 16 demo: #442222, #AA4444 }
			#crs autotile { format: cross tileSize: 16 demo: #222244, #4444AA }
			#line autotile { format: connect16 tileSize: 16 demo: #444422, #AAAA44 }';
		function messageOf(tileset:String):Null<String> {
			try {
				builderFromSource(autotiles + '
					#t tileset { grid: hex, 16, 16, pointy, odd atlas: "none" ' + tileset + ' }
					#m tilemap { tileset: t size: 3, 2 legend { ".": moss, "m": mud } terrain: [".m.", "..."] }').buildTilemap("m").redraw();
				return null;
			} catch (e:bh.multianim.BuilderError) {
				Assert.equals("tilemap_grid", e.code);
				return e.message;
			}
		}
		function expect(fragment:String, tileset:String, ?pos:haxe.PosInfos) {
			final message = messageOf(tileset);
			Assert.notNull(message, 'expected an error with "$fragment"', pos);
			if (message != null) {
				Assert.stringContains(fragment, message, pos);
				Assert.stringContains("hex64", message, pos);
			}
		}
		final grounds = 'terrain moss { autotile: hex } terrain mud { autotile: hex }';
		Assert.isNull(messageOf(grounds), "hex64 reads a hex's six sides");
		expect("terrain mud: autotile blob is of the blob47 format", 'terrain moss { autotile: hex } terrain mud { autotile: blob }');
		expect("terrain mud: autotile crs is of the cross format", 'terrain moss { autotile: hex } terrain mud { autotile: crs }');
		expect("transition moss, mud: autotile blob is of the blob47 format", grounds + ' transition moss, mud { autotile: blob }');
		expect("edge: autotile blob is of the blob47 format", 'edge: blob ' + grounds);
		expect("edge mud: autotile crs is of the cross format", 'edge mud: crs ' + grounds);
		expect("platform canopy edge: autotile blob", grounds + ' platform canopy { edge: blob }');
		expect("cell road: autotile line is of the connect16 format", grounds + ' cell road { autotile: line }');
	}

	/** A second tileset of its own sheet: a red ground, a ground of a sheet's cells, an overlay and a cell its sheet draws its own way. **/
	static final MARSH = '#red autotile { format: corner tileSize: 8 demo: #AA3333, #AA3333 }
		#sw atlas2("$TILESET_PNG") { reed: 24, 8, 8, 8  flower: 0, 0, 8, 8 }
		#marsh tileset { tileSize: 8 atlas: "sw"
			terrain mud { autotile: red metadata { cost:int => 5 } }
			terrain bog { cells: "reed" }
			terrain mat { autotile: red over: true }
			cell flower { metadata { marsh:bool => true } }
		}';

	@Test
	public function testAMapDrawsTheGroundsOfSeveralTilesets() {
		final map = builderFromSource(source(MARSH + ' #m tilemap { tileset: plains, marsh size: 5, 3
			legend { ".": grass "d": dirt "m": mud "b": bog "w": water + mat }
			terrain: [".dmm.", ".dmmb", "....w"] }', 'terrain plank { autotile: dirt over: true }')).buildTilemap("m");
		Assert.same(["grass", "dirt", "water", "mud", "bog", "plank", "mat"], [for (t in map.tileset.terrains) t.name],
			"the grounds of each tileset after the one before, then the overlays");
		Assert.equals("mud", map.terrainAt(2, 0));
		Assert.equals(5, map.metadataAt(2, 0).getIntOrDefault("cost", 0), "its own tileset's metadata");
		Assert.equals(2, map.metadataAt(1, 0).getIntOrDefault("cost", 0));
		Assert.same(["mat"], map.overlaysAt(4, 2));
		final pixels = pixelsOf(map);
		Assert.equals(0xAA3333, pixels.getPixel(24, 8) & 0xFFFFFF, "the second tileset's ground drawn by its own autotile");
		final reed = @:privateAccess map.terrainFrames[4][0].tile;
		Assert.equals(24.0, reed.x, "a ground of cells finds them in its own tileset's sheet");
		Assert.equals(8.0, reed.y);
	}

	@Test
	public function testALayersCellIsFoundInItsTilesetsSheet() {
		// a cell the second tileset declares is in its sheet; one no tileset declares, in the first sheet that has it
		function make(layer:String):hxd.Pixels {
			return pixelsOf(builderFromSource(source(MARSH + ' #m tilemap { tileset: plains, marsh size: 3, 1 legend { ".": grass } terrain: ["..."]
				layer things { ' + layer + ' } }')).buildTilemap("m"));
		}
		function same(a:hxd.Pixels, b:hxd.Pixels):Bool {
			for (y in 0...a.height)
				for (x in 0...a.width)
					if (a.getPixel(x, y) != b.getPixel(x, y)) return false;
			return true;
		}
		final declared = make('legend { "f": flower } rows: [" f "]');
		Assert.isTrue(same(declared, make('sheet: "sw" legend { "f": flower } rows: [" f "]')), "marsh declares flower: drawn from its sheet");
		Assert.isFalse(same(declared, make('sheet: "fp" legend { "f": flower } rows: [" f "]')), "not the first sheet's flower");
		Assert.isTrue(same(make('legend { "r": reed } rows: [" r "]'), make('sheet: "sw" legend { "r": reed } rows: [" r "]')),
			"reed is in the second sheet alone");
		Assert.isTrue(same(make('legend { "s": stairs } rows: [" s "]'), make('sheet: "fp" legend { "s": stairs } rows: [" s "]')),
			"the first tileset's cell in the first's sheet");
		final map = builderFromSource(source(MARSH + ' #m tilemap { tileset: plains, marsh size: 3, 1 legend { ".": grass } terrain: ["..."]
			layer things { legend { "f": flower } rows: [" f "] } }')).buildTilemap("m");
		Assert.isTrue(map.metadataAt(1, 0).getBoolOrDefault("marsh", false), "and its tileset's metadata");
	}

	@Test
	public function testTwoFilesAutotilesOfOneNameStayApart() {
		// the import's plains draws water by its autotile water; this file's marsh draws mud by its own water
		final map = builderFromSource('import "test/examples/155-tilemap/tilemap.manim" as "tiles"\n'
			+ '#water autotile { format: corner tileSize: 8 demo: #AA3333, #AA3333 }\n'
			+ '#marsh tileset { tileSize: 8 atlas: "fp" terrain mud { autotile: water metadata { cost:int => 5 } } }\n'
			+ '#m tilemap { tileset: external(tiles), plains, marsh size: 6, 3 legend { ".": grass "w": water "m": mud }'
			+ ' terrain: ["......", ".ww.mm", ".ww.mm"] }').buildTilemap("m");
		Assert.same(["water", "waterB"], map.tileset.terrains[2].autotiles, "the first tileset's autotiles keep their names");
		Assert.same(["marsh.water"], map.tileset.terrains[3].autotiles, "another file's of the same name is renamed for the map");
		final pixels = pixelsOf(map);
		Assert.equals(0xAA3333, pixels.getPixel(40, 16) & 0xFFFFFF, "mud drawn by this file's water");
		Assert.notEquals(0xAA3333, pixels.getPixel(16, 16) & 0xFFFFFF, "water by the import's");
		Assert.equals(5, map.metadataAt(4, 1).getIntOrDefault("cost", 0));
		Assert.isTrue(map.metadataAt(1, 1).getBoolOrDefault("swim", false), "metadata of the import's tileset");
	}

	@Test
	public function testSeveralTilesetsErrors() {
		final twice = parseExpectingError(source('#m tilemap { tileset: plains, plains size: 2, 1 legend { ".": grass } terrain: [".."] }'));
		Assert.stringContains("tileset: plains is named twice", twice ?? "");
		function buildError(tilesets:String, extra:String, legend = '".": grass'):Null<BuilderError> {
			return builderErrorOf(() -> builderFromSource(source(extra + ' #m tilemap { tileset: ' + tilesets + ' size: 2, 1 legend { ' + legend + ' } terrain: [".."] }'))
				.buildTilemap("m"));
		}
		final grid = buildError("plains, big", '#big tileset { tileSize: 16 atlas: "fp" terrain lava { autotile: dirt } }');
		Assert.equals("tilemap_tilesets", grid?.code);
		Assert.stringContains("tilesets plains and big lay their tiles on different grids (tileSize 8, grid orthogonal, tileOffset 0, 0; tileSize 16", grid?.message ?? "");
		final offset = buildError("plains, shifted", '#shifted tileset { tileSize: 8 tileOffset: 0, -4 atlas: "fp" terrain lava { autotile: dirt } }');
		Assert.equals("tilemap_tilesets", offset?.code);
		final terrain = buildError("plains, again", '#again tileset { tileSize: 8 atlas: "fp" terrain dirt { autotile: dirt } }');
		Assert.equals("tilemap_tilesets", terrain?.code);
		Assert.stringContains("terrain dirt is in tilesets plains and again", terrain?.message ?? "");
		final cell = buildError("plains, again", '#again tileset { tileSize: 8 atlas: "fp" terrain lava { autotile: dirt } cell stairs { } }');
		Assert.equals("tilemap_tilesets", cell?.code);
		Assert.stringContains("cell stairs is in tilesets plains and again", cell?.message ?? "");
		final missing = buildError("plains, nowhere", "");
		Assert.equals("missing_ref", missing?.code);
		Assert.stringContains("nowhere", missing?.message ?? "");
		final unknown = buildError("plains, marsh", MARSH, '".": lava');
		Assert.equals("tilemap_terrain", unknown?.code);
		Assert.stringContains("which tileset plains + marsh has not (grass, dirt, water, mud, bog, mat, or none)", unknown?.message ?? "");
	}

	// ===== Level blocks, rim terrains, art gaps =====

	static final BLOCKS = '#m tilemap {
		tileset: plains
		size: 5, 6
		legend { ".": grass }
		terrain: [".....", ".....", ".....", ".....", ".....", "....."]
		levels:  ["00000", "00000", "00000", "00000", "00000", "00000"]
	}';

	@Test
	public function testLevelBlockChangesTheWholeBlockACellIsIn() {
		final map = builderFromSource(source(BLOCKS, 'levelBlock: 2, 3')).buildTilemap("m");
		Assert.equals(2, map.levelBlockW);
		Assert.equals(3, map.levelBlockH);
		map.setLevel(3, 1, 1);
		for (y in 0...6)
			for (x in 0...5)
				Assert.equals(x >= 2 && x < 4 && y < 3 ? 1 : 0, map.levelAt(x, y), 'cell $x, $y: the block of 2 x 3 at 2, 0 is raised, no other cell');
		final b = map.levelBlockOf(4, 4);
		Assert.equals(4, b.x0);
		Assert.equals(3, b.y0);
		Assert.equals(5, b.x1, "the block at the map's side is cut short");
		Assert.equals(6, b.y1);
		map.setLevel(4, 5, 1);
		Assert.equals(1, map.levelAt(4, 3));
		Assert.equals(0, map.levelAt(3, 3), "the next block over is not touched");

		final broken = BLOCKS.split('"00000", "00000", "00000", "00000"').join('"01000", "00000", "00000", "00000"');
		final error = try {
			builderFromSource(source(broken, 'levelBlock: 2, 3')).buildTilemap("m");
			null;
		} catch (e:BuilderError) e;
		Assert.equals("tilemap_level_block", error?.code);
		Assert.stringContains("the block of cells 0, 0 to 1, 2 is not whole", error?.message ?? "");

		function expect(fragment:String, text:String, ?pos:haxe.PosInfos) {
			final error = parseExpectingError(text);
			Assert.notNull(error, 'expected an error with "$fragment"', pos);
			if (error != null) Assert.stringContains(fragment, error, pos);
		}
		expect("a block is 1 cell or more each way", '#t tileset { tileSize: 8 atlas: "fp" levelBlock: 0, 2 terrain g { cells: "grass" } }');
		expect("1, 1 is every cell on its own", '#t tileset { tileSize: 8 atlas: "fp" levelBlock: 1, 1 terrain g { cells: "grass" } }');
		expect("levelBlock already set", '#t tileset { tileSize: 8 atlas: "fp" levelBlock: 2, 2 levelBlock: 3, 2 terrain g { cells: "grass" } }');
		expect("levelBlock: is for the square grid", '#t tileset { grid: hex, 16, 16, pointy, odd atlas: "fp" levelBlock: 2, 2 terrain g { cells: "grass" } }');
	}

	static final MUD_PLATEAU = '#m tilemap {
		tileset: plains
		size: 5, 7
		legend { ".": grass, "m": mud }
		terrain: [".....", ".mmm.", ".mmm.", ".mmm.", ".....", ".....", "....."]
		levels:  ["00000", "01110", "01110", "01110", "00000", "00000", "00000"]
	}';

	@Test
	public function testATerrainWithRimIsDrawnAsThatOneOnALevelsRim() {
		final map = builderFromSource(source(MUD_PLATEAU, 'terrain mud { autotile: dirt rim: grass metadata { cost:int => 5 } }')).buildTilemap("m");
		map.redraw();
		Assert.equals("mud", map.terrainAt(1, 1), "the row says mud");
		Assert.equals("grass", map.drawnTerrainAt(1, 1), "on the rim it is drawn as grass");
		Assert.isTrue(map.onLevelRim(1, 1));
		Assert.equals(1, map.metadataAt(1, 1).getIntOrDefault("cost", 0), "with grass's metadata");
		Assert.equals("mud", map.drawnTerrainAt(2, 2), "inside the plateau it is mud");
		Assert.equals(5, map.metadataAt(2, 2).getIntOrDefault("cost", 0));
		Assert.isFalse(map.onLevelRim(2, 2));
		// a cell lowered beside the middle puts it on the rim; raised again, it is inside
		map.setLevel(2, 1, 0);
		Assert.equals("grass", map.drawnTerrainAt(2, 2));
		Assert.equals("mud", map.terrainAt(2, 2));
		map.setLevel(2, 1, 1);
		Assert.equals("mud", map.drawnTerrainAt(2, 2));
		// mud painted on the rim is drawn as grass, and says it is mud
		map.setTerrain(1, 2, ".");
		map.setTerrain(1, 2, "m");
		Assert.equals("mud", map.terrainAt(1, 2));
		Assert.equals("grass", map.drawnTerrainAt(1, 2));

		function expect(fragment:String, extra:String, ?pos:haxe.PosInfos) {
			final error = parseExpectingError(source('#m tilemap { tileset: plains size: 1, 1 legend { ".": grass } terrain: ["."] }', extra));
			Assert.notNull(error, 'expected an error with "$fragment"', pos);
			if (error != null) Assert.stringContains(fragment, error, pos);
		}
		expect("is the terrain itself", 'terrain mud { autotile: dirt rim: mud }');
		expect("tileset has no terrain lava", 'terrain mud { autotile: dirt rim: lava }');
		expect("rim: is given twice", 'terrain mud { autotile: dirt rim: grass rim: grass }');
		expect("has a rim: of its own", 'terrain mud { autotile: dirt rim: clay } terrain clay { autotile: dirt rim: grass }');
		expect("is an overlay", 'terrain mud { autotile: dirt rim: reed } terrain reed { autotile: dirt over: true }');
	}

	/** A tileset outlining grass alone, with a cross edge: its four inner corners missing when `partial` (nine pieces of a `tiles:` list). **/
	static function crossEdgeSource(map:String, partial = false):String {
		final nine = [for (_ in 0...9) 'generated(color(8, 8, #3A2A1A))'].join(' ');
		final cliff = partial ? 'tiles: ' + nine + ' mapping: [0: 0, 1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8] allowPartialMapping: true' : 'demo: #3A2A1A, #6FA430';
		return '
			#fp atlas2("$TILESET_PNG") { grass: 32, 24, 8, 8 }
			#dirt autotile { format: corner tileSize: 8 demo: #886644, #664422 }
			#cliff autotile { format: cross tileSize: 8 $cliff }
			#gaps tileset {
				tileSize: 8
				atlas: "fp"
				edge grass: cliff
				terrain grass { cells: "grass" }
				terrain dirt { autotile: dirt }
			}
			$map
		';
	}

	static final SQUARE = '#m tilemap {
		tileset: gaps
		size: 7, 6
		legend { ".": grass, "d": dirt }
		terrain: [".......", ".......", ".......", ".......", ".......", "......."]
		levels:  ["0000000", "0111100", "0111100", "0111100", "0111100", "0000000"]
	}';

	@Test
	public function testArtGapsSayWhereTheTilesetHasNoArt() {
		final map = builderFromSource(crossEdgeSource(SQUARE)).buildTilemap("m");
		Assert.equals(0, map.artGaps().length, "a plateau of 4 x 4: every rim cell one of the 13 pieces");

		// dirt on the rim: no edge for it
		final dirtOnRim = map.gapsIfTerrain(1, 1, "d");
		Assert.equals(1, dirtOnRim.length);
		Assert.equals("edge", dirtOnRim[0].kind);
		Assert.equals("dirt", dirtOnRim[0].terrain);
		Assert.equals("grass", map.terrainAt(1, 1), "nothing changed");
		Assert.equals(0, map.gapsIfTerrain(2, 2, "d").length, "dirt inside the plateau is drawn whole");

		// a ledge one cell wide: the cross set has no piece for it, nor for the cell beside it with two notches
		final ledge = map.gapsIfLevel(5, 2, 1);
		Assert.isTrue(Lambda.exists(ledge, g -> g.x == 5 && g.y == 2 && g.kind == "piece" && g.autotile == "cliff"), "the ledge");
		Assert.isTrue(Lambda.exists(ledge, g -> g.x == 4 && g.y == 2 && g.kind == "piece"), "the cell it hangs from");
		Assert.equals(0, map.levelAt(5, 2), "nothing changed");
		Assert.equals(0, map.artGaps().length);
		map.setLevel(5, 2, 1);
		Assert.equals(ledge.length, map.artGaps().length, "made, the gaps are the map's");
		Assert.isTrue(map.artGaps()[0].message.indexOf("has no piece for the cells around it") >= 0);

		// what the DevBridge's map_get is given
		final described:Dynamic = map.describe();
		Assert.equals(ledge.length, (described.artGaps : Array<Dynamic>).length);
		Assert.equals(1, described.levelBlock.w);

		// marked on the map when asked
		map.showArtGaps = true;
		@:privateAccess map.drawGapOverlay();
		Assert.notNull(@:privateAccess map.gapOverlay);
		map.showArtGaps = false;
		Assert.isNull(@:privateAccess map.gapOverlay);
	}

	@Test
	public function testArtGapsSayWhereAPieceIsAnothersStandIn() {
		// an L-shaped plateau has an inner corner, which the edge maps none of: the closest piece is drawn
		final l = SQUARE.split('"0111100", "0111100", "0111100", "0111100"').join('"0111100", "0111100", "0111111", "0111111"');
		final map = builderFromSource(crossEdgeSource(l, true)).buildTilemap("m");
		final gaps = map.artGaps();
		Assert.isTrue(Lambda.exists(gaps, g -> g.x == 4 && g.y == 3 && g.kind == "piece" && g.index == 9), "the inner corner (NE) at 4, 3");
		Assert.isTrue(Lambda.exists(gaps, g -> g.message.indexOf("has no piece 9 of its own") >= 0));
		Assert.isFalse(builderFromSource(crossEdgeSource(l, true)).autotileHasPiece("cliff", 9));
		Assert.isTrue(builderFromSource(crossEdgeSource(l, true)).autotileHasPiece("cliff", 8));
	}

	@Test
	public function testArtGapsSayWhereADropHasNoSide() {
		// the plains tileset has a rise of 1 only: a drop of 2 has no side
		final map = build(PLATEAU);
		Assert.equals(0, map.artGaps().length);
		final gaps = map.gapsIfLevel(2, 2, 2);
		Assert.isTrue(Lambda.exists(gaps, g -> g.kind == "side" && g.x == 2 && g.y == 2 && g.toward == "down" && g.level == 2), "a drop of two levels");
		Assert.equals(1, map.levelAt(2, 2), "nothing changed");
	}
}
