package bh.test.examples;

import utest.Assert;
import bh.base.Autotile;
import bh.multianim.BuilderError;
import bh.multianim.MultiAnimBuilder;
import bh.test.BuilderTestBase;
import bh.test.BuilderTestBase.builderFromSource;
import bh.test.BuilderTestBase.parseExpectingError;
import bh.test.BuilderTestBase.parseExpectingSuccess;

/**
 * Non-visual autotile tests: index math (bh.base.Autotile), parse-time validation of
 * `autotile {}` blocks, and the builder's tile resolution (mapping, fallback, bounds, caching).
 * Visual coverage lives in tests 24, 25, 28, 29, 30 and 153.
 */
class AutotileTest extends BuilderTestBase {
	static inline var TILESET = "Tileset/Minifantasy_ForgottenPlainsTiles.png"; // 552x184, 8px tiles

	// ==================== Index math ====================

	@Test
	public function testBlob47LookupCoversAll47AndRoundTrips():Void {
		final seen = new Map<Int, Bool>();
		var bad = 0;
		for (mask in 0...256) {
			final index = Autotile.getBlob47Index(mask);
			if (index < 0 || index >= Autotile.BLOB47_TILE_COUNT) {
				bad++;
				continue;
			}
			seen.set(index, true);
			final reduced = Autotile.getBlob47Mask(index);
			// The reduced mask only drops bits, and maps back to the same tile
			if ((reduced & mask) != reduced || Autotile.getBlob47Index(reduced) != index)
				bad++;
		}
		Assert.equals(0, bad, "every mask maps to a tile whose reduced mask round-trips");
		Assert.equals(Autotile.BLOB47_TILE_COUNT, [for (k in seen.keys()) k].length, "all 47 tiles reachable");
	}

	@Test
	public function testCornerIndex():Void {
		final grid = [[1, 0], [0, 1]];
		Assert.equals(Autotile.CORNER_SE, Autotile.getCornerIndex(grid, 0, 0), "cell (0,0) is SE of corner (0,0)");
		Assert.equals(Autotile.CORNER_NW | Autotile.CORNER_SE, Autotile.getCornerIndex(grid, 1, 1), "diagonal touch");
		Assert.equals(Autotile.CORNER_NW, Autotile.getCornerIndex(grid, 2, 2), "bottom-right corner of the grid");
		Assert.equals(Autotile.CORNER_SW, Autotile.getCornerIndex(grid, 1, 0), "top edge corner between cells 0 and 1");
		Assert.equals(0, Autotile.getCornerIndex(grid, 2, 0), "no filled cell around it");
	}

	@Test
	public function testNeighborMaskNonZeroIsFilledRaggedRowsAreEmpty():Void {
		final grid = [[2, 5, 1], [7]];
		// (0,0): E = 5, S = 7 (non-1 values count), SE is past the end of the short row
		Assert.equals(Autotile.E | Autotile.S, Autotile.getNeighborMask8(grid, 0, 0));
		// (2,0): W = 5, SW = row 1 has no x=1, S = row 1 has no x=2
		Assert.equals(Autotile.W, Autotile.getNeighborMask8(grid, 2, 0));
	}

	@Test
	public function testBlob47FallbackPrefersMostCornersWithSameCardinals():Void {
		final mapping:Map<Int, Int> = [0 => 0, 21 => 1, 45 => 2];
		Assert.equals(45, Autotile.applyBlob47FallbackWithMap(46, mapping), "all-neighbours falls back to the 3-corner tile");
		Assert.equals(21, Autotile.applyBlob47FallbackWithMap(22, mapping), "one-corner tile falls back to no-corner center");
		// applyBlob47FallbackWithMap and the chain the mapper tool displays are the same algorithm
		var mismatches = 0;
		for (i in 0...Autotile.BLOB47_TILE_COUNT)
			if (Autotile.applyBlob47FallbackWithMap(i, mapping) != Autotile.getBlob47FallbackChain(i, mapping).result)
				mismatches++;
		Assert.equals(0, mismatches);
	}

	/** The 15 cardinal pieces of a one-tile path (no diagonals, no lone cell): blob47 index → a source index. **/
	static function cardinalPieces():Map<Int, Int> {
		final mapping:Map<Int, Int> = [];
		var source = 0;
		for (arms in 1...16) {
			var mask = 0;
			if ((arms & 1) != 0) mask |= Autotile.N;
			if ((arms & 2) != 0) mask |= Autotile.E;
			if ((arms & 4) != 0) mask |= Autotile.S;
			if ((arms & 8) != 0) mask |= Autotile.W;
			mapping.set(Autotile.getBlob47Index(mask), source++);
		}
		return mapping;
	}

	@Test
	public function testBlob47LoneCellFallsBackToAnEndPiece():Void {
		// Neither the full tile (46) nor the lone one (0) is mapped: the lone cell takes the first
		// mapped one-arm end, N (1), E (2), S (5), W (13) in that order
		Assert.equals(1, Autotile.getBlob47FallbackChain(0, cardinalPieces()).result, "a lone cell of a cardinal set: the N end");
		final westOnly:Map<Int, Int> = [13 => 0, 21 => 1];
		Assert.equals(13, Autotile.getBlob47FallbackChain(0, westOnly).result, "the one end there is");
		// Past every end, the closest mapped tile there is rather than none
		final crossOnly:Map<Int, Int> = [21 => 0];
		Assert.equals(21, Autotile.getBlob47FallbackChain(0, crossOnly).result, "a lone cell with only the crossing mapped");
		Assert.equals(21, Autotile.getBlob47FallbackChain(1, crossOnly).result, "an N end with only the crossing mapped");
	}

	@Test
	public function testPartialCardinalSetDrawsALoneCell():Void {
		final tiles = [for (_ in 0...15) "generated(color(8, 8, #f00))"].join(" ");
		final entries = [for (index => source in cardinalPieces()) '$index: $source'].join(", ");
		final builder = builderFromSource('#path autotile { format: blob47 tileSize: 8 tiles: $tiles allowPartialMapping: true mapping: [$entries] }');
		var drawn = -1;
		try {
			drawn = builder.buildAutotile("path", [[1]]).count();
		} catch (e:Dynamic) {
			Assert.fail("a lone cell of a partial cardinal set must draw an end piece: " + Std.string(e));
		}
		Assert.equals(1, drawn, "one tile for the lone cell");
	}

	@Test
	public function testBlob47AllTilesGridCoversEveryTile():Void {
		final grid = AutotileTestHelper.BLOB47_ALL_TILES_GRID;
		final seen = new Map<Int, Bool>();
		for (y in 0...grid.length)
			for (x in 0...grid[y].length)
				if (grid[y][x] != 0)
					seen.set(Autotile.getBlob47Index(Autotile.getNeighborMask8(grid, x, y)), true);
		Assert.equals(Autotile.BLOB47_TILE_COUNT, [for (k in seen.keys()) k].length,
			"BLOB47_ALL_TILES_GRID (tests 25/30/153) must produce every blob47 tile");
	}

	// ==================== Parser validation ====================

	@Test
	public function testParseCornerFormat():Void {
		Assert.isTrue(parseExpectingSuccess("#t autotile { format: corner tileSize: 8 demo: #fff, #000 }"));
	}

	@Test
	public function testParseRejectsDepth():Void {
		assertParseError("#t autotile { format: cross tileSize: 8 depth: 4 demo: #fff, #000 }", "depth");
	}

	@Test
	public function testParseRejectsSheetRegion():Void {
		assertParseError('#t autotile { format: cross tileSize: 8 sheet: "x", region: [0, 0, 8, 8] }', "file:");
	}

	@Test
	public function testParseRejectsMappingOnDemo():Void {
		assertParseError("#t autotile { format: cross tileSize: 8 demo: #fff, #000 mapping: [1, 0] }", "mapping");
	}

	@Test
	public function testEveryFormatMayBePartial():Void {
		Assert.isTrue(parseExpectingSuccess("#t autotile { format: cross tileSize: 8 demo: #fff, #000 allowPartialMapping: true }"), "cross may be partial");
		Assert.isTrue(parseExpectingSuccess("#t autotile { format: corner tileSize: 8 demo: #fff, #000 allowPartialMapping: true }"), "corner may be partial");
		Assert.isTrue(parseExpectingSuccess("#t autotile { format: connect16 tileSize: 8 demo: #fff, #000 allowPartialMapping: true }"), "connect16 may be partial");
	}

	@Test
	public function testParseRejectsMappingKeyOutsideFormat():Void {
		assertParseError('#t autotile { format: corner tileSize: 8 file: "$TILESET" mapping: [16:1] }', "not a valid index");
	}

	@Test
	public function testParseRejectsDuplicateMappingKey():Void {
		assertParseError('#t autotile { format: cross tileSize: 8 file: "$TILESET" mapping: [0:1, 0:2] }', "more than one entry");
	}

	@Test
	public function testParseRejectsRegionOnNonFileSource():Void {
		assertParseError("#t autotile { format: cross tileSize: 8 demo: #fff, #000 region: [0, 0, 8, 8] }", "file:");
	}

	@Test
	public function testParseRejectsRegionWithWrongArity():Void {
		assertParseError('#t autotile { format: cross tileSize: 8 file: "$TILESET" region: [0, 0, 8] }', "region");
	}

	@Test
	public function testParseRejectsTwoSources():Void {
		assertParseError('#t autotile { format: cross tileSize: 8 demo: #fff, #000 file: "$TILESET" }', "more than one source");
	}

	// ==================== Builder: rendering ====================

	@Test
	public function testCornerDemoIsolatedCellDrawsFourCornerTiles():Void {
		final builder = builderFromSource("#t autotile { format: corner tileSize: 8 demo: #fff, #000 }");
		final group = builder.buildAutotile("t", [[1]]);
		Assert.equals(4, group.count(), "one tile per grid corner around the cell");
		final bounds = group.getBounds();
		// Offset by half a tile: the 2x2 corner tiles span -4..12 around the 0..8 cell
		Assert.equals(-4.0, bounds.xMin);
		Assert.equals(-4.0, bounds.yMin);
		Assert.equals(12.0, bounds.xMax);
		Assert.equals(12.0, bounds.yMax);
	}

	@Test
	public function testCornerDemoStripDrawsEveryCorner():Void {
		final builder = builderFromSource("#t autotile { format: corner tileSize: 8 demo: #fff, #000 }");
		Assert.equals(6, builder.buildAutotile("t", [[1, 1]]).count(), "3x2 corners, all touch the strip");
		Assert.equals(0, builder.buildAutotile("t", [[0, 0], [0, 0]]).count(), "empty grid draws nothing");
	}

	@Test
	public function testCrossAndBlob47DrawOneTilePerFilledCell():Void {
		final builder = builderFromSource("
			#c autotile { format: cross tileSize: 8 demo: #fff, #000 }
			#b autotile { format: blob47 tileSize: 8 demo: #fff, #000 }
		");
		final grid = [[1, 1, 0], [1, 1, 1], [0, 5, 1]];
		Assert.equals(7, builder.buildAutotile("c", grid).count());
		Assert.equals(7, builder.buildAutotile("b", grid).count());
	}

	@Test
	public function testDemoTilesShareOneTextureAndAreCached():Void {
		final builder = builderFromSource("#b autotile { format: blob47 tileSize: 8 demo: #fff, #000 }");
		final first = builder.getAutotileTile("b", 0);
		var otherTexture = 0;
		for (i in 1...Autotile.BLOB47_TILE_COUNT)
			if (builder.getAutotileTile("b", i).getTexture() != first.getTexture())
				otherTexture++;
		Assert.equals(0, otherTexture, "all 47 demo tiles are sub-tiles of one texture");
		builder.buildAutotile("b", [[1, 1], [1, 1]]);
		Assert.isTrue(builder.getAutotileTile("b", 0) == first, "tiles resolved once per builder");
	}

	@Test
	public function testCornerIndexZeroIsOptional():Void {
		// Region tiles 0..14 mapped to corner indices 1..15; nothing for 0
		final builder = builderFromSource('
			#t autotile {
				format: corner
				tileSize: 8
				file: "$TILESET"
				region: [56, 24, 24, 40]
				mapping: [1:8, 2:6, 3:7, 4:2, 5:5, 6:11, 7:13, 8:0, 9:14, 10:3, 11:12, 12:1, 13:10, 14:9, 15:4]
			}
		');
		Assert.equals(4, builder.buildAutotile("t", [[1]]).count());
		final empty = builder.getAutotileTile("t", 0);
		Assert.equals(8.0, empty.width, "corner index 0 without a tile resolves to a transparent tileSize tile");
	}

	@Test
	public function testAtlasPrefixSource():Void {
		// Inline atlas names the tiles by corner index; c0 is left out on purpose (optional)
		final builder = builderFromSource('
			#fp atlas2("$TILESET") {
				c1: 72, 40, 8, 8
				c2: 56, 40, 8, 8
				c3: 64, 40, 8, 8
				c4: 72, 24, 8, 8
				c5: 72, 32, 8, 8
				c6: 72, 48, 8, 8
				c7: 64, 56, 8, 8
				c8: 56, 24, 8, 8
				c9: 72, 56, 8, 8
				c10: 56, 32, 8, 8
				c11: 56, 56, 8, 8
				c12: 64, 24, 8, 8
				c13: 64, 48, 8, 8
				c14: 56, 48, 8, 8
				c15: 64, 32, 8, 8
			}
			#t autotile { format: corner tileSize: 8 sheet: "fp", prefix: "c" }
			#bad autotile { format: cross tileSize: 8 sheet: "fp", prefix: "c" }
		');
		Assert.equals(4, builder.buildAutotile("t", [[1]]).count());
		// cross index 0 -> "c0", which the atlas does not have
		assertBuilderError(() -> builder.buildAutotile("bad", [[1]]), "autotile_missing_tile");
	}

	@Test
	public function testAtlasPrefixPartialMappingFallsBackForMissingFrames():Void {
		// Open-ended sheet:+prefix: source with only the isolated (b0) and full (b46) blob47
		// frames: with allowPartialMapping every other index uses the closest frame it has.
		final builder = builderFromSource('
			#bp atlas2("$TILESET") {
				b0: 72, 40, 8, 8
				b46: 64, 32, 8, 8
			}
			#t autotile { format: blob47 tileSize: 8 sheet: "bp", prefix: "b" allowPartialMapping: true }
		');
		var built:Null<h2d.TileGroup> = null;
		try {
			built = builder.buildAutotile("t", [[1, 1], [1, 1]]);
		} catch (e:BuilderError) {
			Assert.fail('allowPartialMapping must fall back for frames the atlas does not have: ' + e.message);
		}
		if (built != null)
			Assert.equals(4, built.count(), "one tile per filled cell");
	}

	@Test
	public function testAtlasIndexedNameSource():Void {
		// One atlas name whose frames are the corner cases by index, as a packer writes a run of
		// cells, from 0 (corner case 0 is never drawn, so its frame can be anything)
		final builder = builderFromSource('
			#fp atlas2("$TILESET") {
				lava: 64, 64, 8, 8, index: 0
				lava: 72, 40, 8, 8, index: 1
				lava: 56, 40, 8, 8, index: 2
				lava: 64, 40, 8, 8, index: 3
				lava: 72, 24, 8, 8, index: 4
				lava: 72, 32, 8, 8, index: 5
				lava: 72, 48, 8, 8, index: 6
				lava: 64, 56, 8, 8, index: 7
				lava: 56, 24, 8, 8, index: 8
				lava: 72, 56, 8, 8, index: 9
				lava: 56, 32, 8, 8, index: 10
				lava: 56, 56, 8, 8, index: 11
				lava: 64, 24, 8, 8, index: 12
				lava: 64, 48, 8, 8, index: 13
				lava: 56, 48, 8, 8, index: 14
				lava: 64, 32, 8, 8, index: 15
				short: 72, 40, 8, 8, index: 0
				short: 56, 40, 8, 8, index: 1
			}
			#t autotile { format: corner tileSize: 8 sheet: "fp", name: "lava" }
			#missing autotile { format: corner tileSize: 8 sheet: "fp", name: "nope" }
			#short autotile { format: corner tileSize: 8 sheet: "fp", name: "short" }
			#mapped autotile { format: corner tileSize: 8 sheet: "fp", name: "short" mapping: [1:1, 2:1, 3:1, 4:1, 5:1, 6:1, 7:1, 8:1, 9:1, 10:1, 11:1, 12:1, 13:1, 14:1, 15:1] }
		');
		Assert.equals(4, builder.buildAutotile("t", [[1]]).count());
		final five = builder.getAutotileTile("t", 5);
		Assert.equals(72, Std.int(five.x), "case 5 is the frame with index: 5");
		Assert.equals(32, Std.int(five.y));
		assertBuilderError(() -> builder.buildAutotile("missing", [[1]]), "autotile_missing_tile");
		// two frames, and the corner cases reach 15
		assertBuilderError(() -> builder.buildAutotile("short", [[1]]), "autotile_missing_tile");
		Assert.equals(4, builder.buildAutotile("mapped", [[1]]).count(), "mapping: picks frames of the name");
	}

	@Test
	public function testAtlasSheetNeedsPrefixOrName():Void {
		final error = parseExpectingError('#t autotile { format: corner tileSize: 8 sheet: "fp", region: [0, 0, 8, 8] }');
		Assert.notNull(error);
		final other = parseExpectingError('#t autotile { format: corner tileSize: 8 sheet: "fp", frames: "lava" }');
		Assert.stringContains("prefix: or name:", other);
	}

	// ==================== Builder: validation ====================

	@Test
	public function testShortTileListNeedsPartialMapping():Void {
		final tiles = "tiles: generated(color(8, 8, #f00)) generated(color(8, 8, #0f0)) generated(color(8, 8, #00f))";
		final builder = builderFromSource('
			#strict autotile { format: blob47 tileSize: 8 $tiles }
			#partial autotile { format: blob47 tileSize: 8 allowPartialMapping: true $tiles }
		');
		assertBuilderError(() -> builder.buildAutotile("strict", [[1]]), "autotile_missing_tile");
		Assert.equals(4, builder.buildAutotile("partial", [[1, 1], [1, 1]]).count());
	}

	@Test
	public function testTooManyTilesWithoutMapping():Void {
		final extra = [for (i in 0...14) "generated(color(8, 8, #f00))"].join(" ");
		final builder = builderFromSource('#t autotile { format: cross tileSize: 8 tiles: $extra }');
		assertBuilderError(() -> builder.buildAutotile("t", [[1]]), "autotile_index");
	}

	@Test
	public function testMappingTargetOutsideRegion():Void {
		final builder = builderFromSource('
			#t autotile {
				format: cross
				tileSize: 8
				file: "$TILESET"
				region: [56, 24, 24, 40]
				mapping: [1, 3, 4, 5, 7, 0, 2, 6, 8, 10, 9, 13, 20]
			}
		');
		assertBuilderError(() -> builder.buildAutotile("t", [[1]]), "autotile_index");
	}

	@Test
	public function testMissingMappingEntryWithoutPartial():Void {
		final builder = builderFromSource('
			#t autotile { format: cross tileSize: 8 file: "$TILESET" region: [56, 24, 24, 40] mapping: [1, 3, 4] }
		');
		assertBuilderError(() -> builder.buildAutotile("t", [[1]]), "autotile_missing_tile");
	}

	@Test
	public function testRegionOutsideImage():Void {
		final builder = builderFromSource('#t autotile { format: corner tileSize: 8 file: "$TILESET" region: [540, 0, 24, 8] }');
		assertBuilderError(() -> builder.buildAutotile("t", [[1]]), "autotile_region");
	}

	@Test
	public function testRegionNotWholeTiles():Void {
		final builder = builderFromSource('#t autotile { format: corner tileSize: 8 file: "$TILESET" region: [0, 0, 20, 8] }');
		assertBuilderError(() -> builder.buildAutotile("t", [[1]]), "autotile_region");
	}

	@Test
	public function testIndexOutOfRange():Void {
		final builder = builderFromSource("#t autotile { format: corner tileSize: 8 demo: #fff, #000 }");
		assertBuilderError(() -> builder.getAutotileTile("t", 16), "autotile_index");
	}

	@Test
	public function testGeneratedAutotileUsesResolvedTile():Void {
		final builder = builderFromSource("
			#t autotile { format: cross tileSize: 8 demo: #fff, #000 }
			#p programmable() {
				bitmap(generated(autotile(\"t\", 9))): 0, 0
			}
		");
		final result = builder.buildWithParameters("p", new Map());
		final bitmaps = BuilderTestBase.findVisibleBitmapDescendants(result.object);
		Assert.equals(1, bitmaps.length);
		// bitmap() may wrap the tile; it must still be the cached demo sub-tile (same texture + rect)
		final cached = builder.getAutotileTile("t", 9);
		final tile = bitmaps[0].tile;
		Assert.isTrue(tile.getTexture() == cached.getTexture(), "generated(autotile()) uses the cached demo texture");
		Assert.equals(cached.x, tile.x);
		Assert.equals(cached.y, tile.y);
	}

	// ==================== Variants per index ====================

	/** Which tile of the test sheet's 8-wide region a tile is, by its position in the image. **/
	static function sourceOf(tile:h2d.Tile):Int {
		return Std.int(tile.y / 8) * 8 + Std.int(tile.x / 8);
	}

	@Test
	public function testMappingVariantsParse():Void {
		final builder = builderFromSource('#t autotile { format: cross tileSize: 8 file: "$TILESET" mapping: [4 | 5, 1: 2 | 3 | 3, 6] }');
		final def = @:privateAccess builder.getAutotileDef("t").def;
		Assert.equals(4, def.mapping.get(0), "the first target is the mapping's");
		Assert.equals(2, def.mapping.get(1));
		Assert.equals(6, def.mapping.get(2));
		Assert.same([5], def.alternates.get(0), "the rest are alternates");
		Assert.same([3, 3], def.alternates.get(1), "a source given twice is drawn twice as often");
		Assert.isFalse(def.alternates.exists(2), "one target, no alternates");
		assertParseError('#t autotile { format: cross tileSize: 8 file: "$TILESET" mapping: [1: 2 | -1] }', "must be >= 0");
		Assert.notNull(parseExpectingError('#t autotile { format: cross tileSize: 8 file: "$TILESET" mapping: [1: 2 |] }'), "a pipe needs a source after it");
	}

	@Test
	public function testMappingVariantsAreDrawnByPositionTheSameEveryTime():Void {
		// The full corner tile (15) comes in three; a position draws one of them, the same each time
		final builder = builderFromSource('
			#t autotile { format: corner tileSize: 8 file: "$TILESET" region: [0, 0, 64, 16]
				mapping: [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15 | 1 | 2] }
		');
		Assert.equals(15, sourceOf(builder.getAutotileTile("t", 15)), "no position: the first");
		Assert.equals(3, sourceOf(builder.getAutotileTile("t", 3)));
		final seen = new Map<Int, Bool>();
		for (y in 0...6)
			for (x in 0...6) {
				final s = sourceOf(builder.getAutotileTile("t", 15, x, y));
				Assert.isTrue(s == 15 || s == 1 || s == 2, 'position $x,$y draws one of the three, got $s');
				seen.set(s, true);
				Assert.equals(s, sourceOf(builder.getAutotileTile("t", 15, x, y)), "the same again");
				Assert.equals(3, sourceOf(builder.getAutotileTile("t", 3, x, y)), "an index with one tile has no choice");
			}
		Assert.equals(3, Lambda.count(seen), "all three are used across 36 positions");
		Assert.equals(9, builder.buildAutotile("t", [[1, 1], [1, 1]]).count(), "every corner of a 2x2 block is drawn");
	}

	@Test
	public function testVariantPicksFollowNoPatternForAnyCount():Void {
		// A position's variant: as often the same as a neighbour's, near or far, as chance makes it
		// (1 in n), whatever n is. A pick from the low bits of an unmixed hash repeated on a grid of
		// 2, 4 or 8 cells: two variants a checkerboard, four the same every 4 cells.
		final size = 64;
		for (n in [2, 3, 4, 5, 6, 8]) {
			final counts = [for (_ in 0...n) 0];
			for (y in 0...size)
				for (x in 0...size)
					counts[Autotile.variantAt(x - 32, y - 32, n)]++;
			var least = size * size;
			var most = 0;
			for (c in counts) {
				if (c < least)
					least = c;
				if (c > most)
					most = c;
			}
			Assert.isTrue(least > 0 && most / least < 1.25, 'every one of $n variants is picked about as often: $counts');
			for (offset in [[1, 0], [0, 1], [1, 1], [2, 0], [0, 2], [3, 0], [4, 0], [0, 4], [4, 4], [8, 0], [0, 8], [16, 0]]) {
				var same = 0;
				var pairs = 0;
				for (y in 0...size - offset[1])
					for (x in 0...size - offset[0]) {
						pairs++;
						if (Autotile.variantAt(x, y, n) == Autotile.variantAt(x + offset[0], y + offset[1], n))
							same++;
					}
				final rate = same / pairs;
				Assert.isTrue(Math.abs(rate - 1 / n) < 0.05,
					n + " variants, cells " + offset[0] + "," + offset[1] + " apart: the same " + Math.round(rate * 100) + "% of the time, chance is "
					+ Math.round(100 / n) + "%");
			}
		}
		Assert.equals(Autotile.variantAt(7, -3, 4), Autotile.variantAt(7, -3, 4), "the same position, the same pick");
		Assert.equals(0, Autotile.variantAt(5, 9, 1), "one variant: always it");
	}

	@Test
	public function testPartialBlob47FallbackKeepsTheVariants():Void {
		// 45 (all neighbours but one diagonal) is not mapped: it falls back to 46, with both of 46's tiles
		final builder = builderFromSource('#p autotile { format: blob47 tileSize: 8 file: "$TILESET" region: [0, 0, 64, 8] allowPartialMapping: true mapping: [0: 0, 46: 1 | 2] }');
		final seen = new Map<Int, Bool>();
		for (x in 0...12)
			seen.set(sourceOf(builder.getAutotileTile("p", 45, x, 0)), true);
		Assert.isTrue(seen.exists(1) && seen.exists(2), "both of the fallback's tiles");
		Assert.isFalse(seen.exists(0));
	}

	// ==================== Partial corner and connect16 sets ====================

	@Test
	public function testConnect16FallbackKeepsTheSidesThenRunsStraight():Void {
		final allBut = (missing:Array<Int>) -> [for (i in 0...16) if (!missing.contains(i)) i => i];
		Assert.equals(1, Autotile.getConnect16FallbackChain(0, allBut([0])).result, "a lone cell: the first end");
		Assert.equals(5, Autotile.getConnect16FallbackChain(0, allBut([0, 1, 2, 4, 8])).result,
			"a lone cell of a set with no ends: a straight piece, not a turn");
		Assert.equals(5, Autotile.getConnect16FallbackChain(1, allBut([0, 1, 2, 4, 8])).result, "a missing N end: the straight piece through it");
		Assert.equals(10, Autotile.getConnect16FallbackChain(8, allBut([0, 1, 2, 4, 8])).result, "a missing W end: the straight piece through it");
		Assert.equals(7, Autotile.getConnect16FallbackChain(15, allBut([15])).result, "a missing crossing: a T, every side but one kept");
		Assert.equals(7, Autotile.getConnect16FallbackChain(3, allBut([3])).result, "a missing turn: a T that keeps both its sides");
		Assert.equals(4, Autotile.getConnect16FallbackChain(0, [4 => 0]).result, "with one piece mapped, that piece");
		Assert.equals(3, Autotile.getConnect16FallbackChain(3, allBut([])).result, "a mapped index is itself");
	}

	@Test
	public function testCornerFallbackJoinsTheDiagonalCells():Void {
		final allBut = (missing:Array<Int>) -> [for (i in 0...16) if (!missing.contains(i)) i => i];
		Assert.equals(7, Autotile.getCornerFallbackChain(6, allBut([6, 9])).result, "NE + SW: all but SE, the two cells joined");
		Assert.equals(11, Autotile.getCornerFallbackChain(9, allBut([6, 9])).result, "NW + SE: all but SW, the two cells joined");
		Assert.equals(1, Autotile.getCornerFallbackChain(15, [1 => 0]).result, "with one corner mapped, that corner");
		Assert.equals(15, Autotile.getCornerFallbackChain(14, [15 => 0, 0 => 1]).result, "never the empty corner (0): it draws nothing");
	}

	@Test
	public function testCrossFallbackRunsTheTerrainOn():Void {
		final allBut = (missing:Array<Int>) -> [for (i in 0...13) if (!missing.contains(i)) i => i];
		for (inner in [9, 10, 11, 12])
			Assert.equals(2, Autotile.getCrossFallbackChain(inner, allBut([9, 10, 11, 12])).result, 'inner corner $inner: the middle');
		Assert.equals(2, Autotile.getCrossFallbackChain(0, allBut([0])).result, "a missing N edge: the middle, not a corner");
		Assert.equals(0, Autotile.getCrossFallbackChain(5, allBut([5])).result, "a missing NW corner: the N edge");
		Assert.equals(0, Autotile.getCrossFallbackChain(6, allBut([6])).result, "a missing NE corner: the N edge");
		Assert.equals(4, Autotile.getCrossFallbackChain(7, allBut([7])).result, "a missing SW corner: the S edge");
		Assert.equals(4, Autotile.getCrossFallbackChain(8, allBut([8])).result, "a missing SE corner: the S edge");
		Assert.equals(1, Autotile.getCrossFallbackChain(5, allBut([0, 5])).result, "with no N edge either, the W edge");
		Assert.equals(0, Autotile.getCrossFallbackChain(10, allBut([2, 9, 10, 11, 12])).result,
			"no middle and no inner corners: the first edge");
		Assert.equals(3, Autotile.getCrossFallbackChain(3, allBut([])).result, "a mapped index is itself");
	}

	@Test
	public function testPartialCrossSetBuilds():Void {
		// a 3x3 top without the inner corners: each draws the middle (source 4)
		final builder = builderFromSource('#t autotile { format: cross tileSize: 8 file: "$TILESET" region: [0, 0, 72, 8] allowPartialMapping: true
			mapping: [5: 0, 0: 1, 6: 2, 1: 3, 2: 4, 3: 5, 7: 6, 4: 7, 8: 8] }');
		for (inner in [9, 10, 11, 12])
			Assert.equals(4, sourceOf(builder.getAutotileTile("t", inner)), 'inner corner $inner draws the middle');
		Assert.equals(0, sourceOf(builder.getAutotileTile("t", 5)), "a mapped corner draws its own");
		Assert.equals(8, builder.buildAutotile("t", [[1, 1, 1], [1, 1, 1], [1, 1, 0]]).count(), "every cell of an L is drawn");
		final without = builderFromSource('#t autotile { format: cross tileSize: 8 file: "$TILESET" region: [0, 0, 72, 8]
			mapping: [5: 0, 0: 1, 6: 2, 1: 3, 2: 4, 3: 5, 7: 6, 4: 7, 8: 8] }');
		try {
			without.getAutotileTile("t", 9);
			Assert.fail("a cross set without its inner corners is an error without allowPartialMapping");
		} catch (e:Dynamic) {
			Assert.stringContains("allowPartialMapping: true", Std.string(e), "the error says how to allow it");
		}
	}

	@Test
	public function testPartialConnect16AndCornerSetsBuild():Void {
		// a road set without its lone piece: the lone cell draws the N end (source 1)
		final road = builderFromSource('#r autotile { format: connect16 tileSize: 8 file: "$TILESET" region: [0, 0, 64, 16] allowPartialMapping: true
			mapping: [1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8, 9: 9, 10: 10, 11: 11, 12: 12, 13: 13, 14: 14, 15: 15] }');
		Assert.equals(1, sourceOf(road.getAutotileTile("r", 0)), "a lone cell draws the first end");
		Assert.equals(1, road.buildAutotile("r", [[1]]).count(), "and is drawn");

		// a corner set without its diagonals: 6 draws 7's tile, 9 draws 11's
		final corner = builderFromSource('#c autotile { format: corner tileSize: 8 file: "$TILESET" region: [0, 0, 64, 16] allowPartialMapping: true
			mapping: [1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 7: 7, 8: 8, 10: 10, 11: 11, 12: 12, 13: 13, 14: 14, 15: 15] }');
		Assert.equals(7, sourceOf(corner.getAutotileTile("c", 6)), "NE + SW draws all but SE");
		Assert.equals(11, sourceOf(corner.getAutotileTile("c", 9)), "NW + SE draws all but SW");
		Assert.equals(7, corner.buildAutotile("c", [[1, 0], [0, 1]]).count(), "a diagonal pair of cells draws its nine corners but the two that touch neither");
	}

	@Test
	public function testPartialCornerAndConnect16NeedTheFlag():Void {
		final builder = builderFromSource('#r autotile { format: connect16 tileSize: 8 file: "$TILESET" region: [0, 0, 64, 16] mapping: [1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8, 9: 9, 10: 10, 11: 11, 12: 12, 13: 13, 14: 14, 15: 15] }');
		try {
			builder.getAutotileTile("r", 1);
			Assert.fail("a road set without its lone piece is an error without allowPartialMapping");
		} catch (e:Dynamic) {
			Assert.stringContains("allowPartialMapping: true", Std.string(e), "the error says how to allow it");
		}
	}

	@Test
	public function testBuildAutotileDrawsOnlyWhere():Void {
		final builder = builderFromSource('#t autotile { format: corner tileSize: 8 demo: #FF0000, #00FF00 }');
		// a 2x2 block has 9 corners; only the two marked are drawn, with indices from the whole grid
		final where = [[0, 1, 0], [0, 0, 0], [0, 0, 1]];
		Assert.equals(2, builder.buildAutotile("t", [[1, 1], [1, 1]], where).count());
		Assert.equals(9, builder.buildAutotile("t", [[1, 1], [1, 1]]).count(), "null: every corner");
		Assert.equals(0, builder.buildAutotile("t", [[1, 1], [1, 1]], []).count(), "an empty where draws nothing");
	}

	// ==================== Turned tiles, margin and spacing ====================

	@Test
	public function testMappingTurnsParseAndFlipTheTile():Void {
		final builder = builderFromSource('#t autotile { format: cross tileSize: 8 file: "$TILESET" region: [0, 0, 64, 8]
			mapping: [1 flipX, 1 rot90, 1 flipY rot180, 1 | 2 flipX, 1 rot270 flipX, 1, 1, 1, 1, 1, 1, 1, 1] }');
		final def = @:privateAccess builder.getAutotileDef("t").def;
		Assert.same([Autotile.FLIP_X], def.transforms.get(0));
		Assert.same([Autotile.transform(false, false, 1)], def.transforms.get(1));
		Assert.same([Autotile.transform(false, true, 2)], def.transforms.get(2));
		Assert.same([0, Autotile.FLIP_X], def.transforms.get(3), "a turn is one target's, not the whole index's");
		Assert.same([Autotile.transform(true, false, 3)], def.transforms.get(4), "in any order");
		Assert.isFalse(def.transforms.exists(5), "an index with no turn is not listed");

		final plain = builder.getAutotileTile("t", 5);
		final flipped = builder.getAutotileTile("t", 0);
		Assert.isTrue(flipped != plain, "a flipped tile is a clone, the source's untouched");
		Assert.floatEquals(@:privateAccess plain.u2, @:privateAccess flipped.u, "flipX swaps the tile's horizontal texture edges");
		Assert.floatEquals(plain.dx, flipped.dx, "and the tile stays where its source sits (Heaps' flipX moves dx a tile back)");
		// index 2 is flipY rot180: a half turn is both flips, so the tile shown alone is flipped in x only
		final flippedY = builder.getAutotileTile("t", 2);
		Assert.floatEquals(@:privateAccess plain.v, @:privateAccess flippedY.v, "flipY and a half turn: upright again");
		Assert.floatEquals(@:privateAccess plain.u2, @:privateAccess flippedY.u, "and mirrored");
		Assert.floatEquals(plain.dy, flippedY.dy);
		Assert.equals(0, builder.getAutotileRotation("t", 0));
		Assert.equals(1, builder.getAutotileRotation("t", 1), "a quarter turn is beside the tile, not in it");
		Assert.equals(2, builder.getAutotileRotation("t", 2));
		Assert.equals(3, builder.getAutotileRotation("t", 4));
		Assert.equals(4, builder.buildAutotile("t", [[1, 1], [1, 1]]).count(), "turned tiles are drawn like the rest");

		assertParseError('#t autotile { format: cross tileSize: 8 file: "$TILESET" mapping: [1 flipX flipX] }', "flipX given twice");
		assertParseError('#t autotile { format: cross tileSize: 8 file: "$TILESET" mapping: [1 rot90 rot180] }', "one rotation only");
	}

	@Test
	public function testAGeneratedAutotileTileIsHalfTurnedAsItsMappingSays():Void {
		// generated(autotile(t, 0)) draws getAutotileTile: a half turn is in the tile it gives (both
		// flips, in its frame), as a tile map draws it; buildAutotile still turns its own tile
		final builder = builderFromSource('#t autotile { format: cross tileSize: 8 file: "$TILESET" region: [0, 0, 64, 8]
			mapping: [1 rot180, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1] }');
		final plain = builder.getAutotileTile("t", 1);
		final halfTurned = builder.getAutotileTile("t", 0);
		Assert.floatEquals(@:privateAccess plain.u2, @:privateAccess halfTurned.u, "mirrored across");
		Assert.floatEquals(@:privateAccess plain.v2, @:privateAccess halfTurned.v, "and upside down");
		Assert.floatEquals(plain.dx, halfTurned.dx, "in its frame");
		Assert.floatEquals(plain.dy, halfTurned.dy);
		Assert.isTrue(halfTurned == builder.getAutotileTile("t", 0), "made once");
		Assert.equals(2, builder.getAutotileRotation("t", 0), "the turn buildAutotile gives its own tile");
		Assert.isTrue(halfTurned == builder.autotileTileAt("t", 0, 0, 0).tile, "a tile map's piece is the half-turned tile: its turn is in it");
		Assert.equals(0, builder.autotileTurnAt("t", 0, 0, 0), "and no quarter turn is left to draw it with");
	}

	/** Every orientation a mapping turns a piece a quarter to: rot90 and rot270, after each of the flips. **/
	static final QUARTER_TURNS = ["rot90", "rot270", "flipX rot90", "flipY rot90", "flipX flipY rot90", "flipX rot270", "flipY rot270", "flipX flipY rot270"];

	@Test
	public function testAGeneratedAutotileTileIsQuarterTurnedAsATileMapTurnsIt():Void {
		// a quarter turn cannot be in an h2d.Tile: generated(autotile(t, i)) gets its source drawn turned
		// once on the autotile's page, flipped for every other quarter turn: the same pixels buildAutotile
		// draws for that index. The sheet's tile at 40, 8: opaque, and not the same turned or mirrored
		// (its first tiles are blank)
		for (turn in QUARTER_TURNS) {
			final builder = builderFromSource('#t autotile { format: cross tileSize: 8 file: "$TILESET" region: [40, 8, 8, 8]
				mapping: [' + [for (_ in 0...13) "0 " + turn].join(", ") + '] }');
			final turned = builder.getAutotileTile("t", 0);
			Assert.isTrue(turned == builder.getAutotileTile("t", 0), turn + ": made once");
			Assert.equals(8, Std.int(turned.width), turn + ": the turned frame's size");
			final alone = drawnPixels(new h2d.Bitmap(turned), 8, 8);
			final mapped = drawnPixels(builder.buildAutotile("t", [[1]]), 8, 8);
			final unturned = drawnPixels(new h2d.Bitmap(builder.autotileTileAt("t", 0, 0, 0).tile), 8, 8);
			Assert.equals(0, pixelsDiffering(alone, mapped, 8, 8), turn + ": drawn alone as the autotile draws it");
			Assert.isTrue(pixelsDiffering(alone, unturned, 8, 8) > 0, turn + ": and not as the source sits (a tile the same turned would prove nothing)");
		}
	}

	@Test
	public function testQuarterTurnedTilesShareOnePageOfTheirSourcesTurnedOnce():Void {
		// two sources, each turned a quarter several ways: each drawn turned once, on one texture
		final builder = builderFromSource('#t autotile { format: cross tileSize: 8 file: "$TILESET" region: [40, 8, 16, 8]
			mapping: [0 rot90, 0 rot270, 0 flipX rot90, 1 rot90, 1 flipY rot270, 0, 0, 0, 0, 0, 0, 0, 0] }');
		final page = builder.getAutotileTile("t", 0).getTexture();
		for (i in 1...5)
			Assert.isTrue(builder.getAutotileTile("t", i).getTexture() == page, "index " + i + ": on the same page");
		Assert.isTrue(builder.getAutotileTile("t", 5).getTexture() != page, "an unturned tile is the sheet's own");
		Assert.equals(2, Lambda.count(@:privateAccess builder.autotileTurnPage("t")), "each source turned once");
		Assert.isTrue(page.width * page.height <= 2 * 9 * 9, "the page as small as its two sources and the pixel between them: "
			+ page.width + "x" + page.height);
		Assert.isTrue(builder.autotileTurnsAQuarter("t"), "the autotile says it turns a piece a quarter");
	}

	@Test
	public function testAQuarterTurnedTrimmedFrameKeepsItsPlace():Void {
		// a packer's trimmed picture (6x5 at 1, 2 in an 8x8 frame) turned on the page: still where
		// buildAutotile turns it in its frame, every orientation
		for (turn in QUARTER_TURNS) {
			final builder = builderFromSource('
				#fp atlas2("$TILESET") { p: 41, 9, 6, 5, offset: 1, 2, orig: 8, 8, index: 0 }
				#t autotile { format: cross tileSize: 8 sheet: "fp", name: "p" mapping: [' + [for (_ in 0...13) "0 " + turn].join(", ") + '] }');
			final alone = drawnPixels(new h2d.Bitmap(builder.getAutotileTile("t", 0)), 8, 8);
			final mapped = drawnPixels(builder.buildAutotile("t", [[1]]), 8, 8);
			Assert.equals(0, pixelsDiffering(alone, mapped, 8, 8), turn + ": drawn alone where the autotile draws it");
		}
	}

	@Test
	public function testAQuarterTurnOfAFrameThatIsNotSquareIsAnError():Void {
		// turned a quarter, a 8x6 frame would stand 6x8: not where it was
		final builder = builderFromSource('
			#fp atlas2("$TILESET") { p: 40, 8, 8, 6, index: 0 }
			#t autotile { format: cross tileSize: 8 sheet: "fp", name: "p" mapping: [' + [for (_ in 0...13) "0 rot90"].join(", ") + '] }
			#h autotile { format: cross tileSize: 8 sheet: "fp", name: "p" mapping: [' + [for (_ in 0...13) "0 flipX rot180"].join(", ") + '] }');
		assertBuilderError(() -> builder.getAutotileTile("t", 0), "autotile_turn");
		Assert.notNull(builder.getAutotileTile("h", 0), "a half turn keeps any frame's box");
	}

	@Test
	public function testAHex64AutotileCannotTurnAPieceAQuarter():Void {
		assertParseError('#h autotile { format: hex64 tileSize: 8 file: "$TILESET" mapping: [0: 0 rot90] allowPartialMapping: true }', "a quarter turn");
		Assert.isTrue(parseExpectingSuccess('#h autotile { format: hex64 tileSize: 8 file: "$TILESET" mapping: [0: 0 rot180, 1: 0 flipX] allowPartialMapping: true }'),
			"a half turn and the flips keep a hex");
	}

	@Test
	public function testAHalfTurnIsDrawnOffTheSquareGrid():Void {
		// a hex64 autotile built alone is laid on hexes: its rot180 drawn (it was dropped there), as both
		// flips draw it
		final builder = builderFromSource('
			#h autotile { format: hex64 tileSize: 8 file: "$TILESET" region: [40, 8, 8, 8] mapping: [0: 0 rot180] allowPartialMapping: true }
			#f autotile { format: hex64 tileSize: 8 file: "$TILESET" region: [40, 8, 8, 8] mapping: [0: 0 flipX flipY] allowPartialMapping: true }
			#u autotile { format: hex64 tileSize: 8 file: "$TILESET" region: [40, 8, 8, 8] mapping: [0: 0] allowPartialMapping: true }');
		final turned = drawnPixels(builder.buildAutotile("h", [[1]]), 16, 16);
		Assert.equals(0, pixelsDiffering(turned, drawnPixels(builder.buildAutotile("f", [[1]]), 16, 16), 16, 16), "half round is both flips");
		Assert.isTrue(pixelsDiffering(turned, drawnPixels(builder.buildAutotile("u", [[1]]), 16, 16), 16, 16) > 0, "not the source as it sits");
	}

	@Test
	public function testAGeneratedAutotileTileInATileGroupIsTurnedInItsVertices():Void {
		// in a tile group the source is drawn turned (and flipped) in the group's vertices, from the
		// sheet's own texture: the same pixels as the tile alone, no page
		for (turn in QUARTER_TURNS.concat(["flipX", "rot180", "flipY rot180"])) {
			final builder = builderFromSource('#t autotile { format: cross tileSize: 8 file: "$TILESET" region: [40, 8, 8, 8]
				mapping: [' + [for (_ in 0...13) "0 " + turn].join(", ") + '] }
				#p programmable() { tileGroup { bitmap(generated(autotile("t", 0))): 0, 0 } }');
			final result = builder.buildWithParameters("p", new Map());
			final inGroup = drawnPixels(result.object, 8, 8);
			Assert.isNull(@:privateAccess builder.autotileTurnPages.get("t"), turn + ": no page made for it");
			final alone = drawnPixels(new h2d.Bitmap(builder.getAutotileTile("t", 0)), 8, 8);
			Assert.equals(0, pixelsDiffering(alone, inGroup, 8, 8), turn + ": in a tile group as alone");
		}
	}

	/** How many pixels of two `w` by `h` pictures differ. **/
	static function pixelsDiffering(a:hxd.Pixels, b:hxd.Pixels, w:Int, h:Int):Int {
		var n = 0;
		for (y in 0...h)
			for (x in 0...w)
				if (a.getPixel(x, y) != b.getPixel(x, y))
					n++;
		return n;
	}

	@Test
	public function testFileSourceWithMarginAndSpacing():Void {
		// three 8px tiles in a row take 1 + 8 + 2 + 8 + 2 + 8 + 1 = 30px with margin 1 and spacing 2
		final builder = builderFromSource('#t autotile { format: cross tileSize: 8 file: "$TILESET" region: [0, 0, 30, 10] margin: 1 spacing: 2
			mapping: [0, 1, 2, 0, 1, 2, 0, 1, 2, 0, 1, 2, 0] }');
		final second = builder.getAutotileTile("t", 1);
		Assert.equals(11, Std.int(second.x), "the second tile starts after the margin, a tile and a space");
		Assert.equals(1, Std.int(second.y));
		Assert.equals(8, Std.int(second.width));
		assertBuilderError(() -> builderFromSource('#t autotile { format: cross tileSize: 8 file: "$TILESET" region: [0, 0, 31, 10] margin: 1 spacing: 2 mapping: [0] }')
			.getAutotileTile("t", 0), "autotile_region");
		assertParseError('#t autotile { format: cross tileSize: 8 demo: #fff, #000 spacing: 2 }', "only apply to a file: source");
		// without a region, the whole image cut to whole tiles: 552 wide, (552 - 2 + 2) / 10 = 55 tiles
		final whole = builderFromSource('#w autotile { format: cross tileSize: 8 file: "$TILESET" margin: 1 spacing: 2 mapping: [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12] }');
		Assert.equals(1 + 12 * 10, Std.int(whole.getAutotileTile("w", 12).x));
	}

	// ==================== A line joining its four neighbours: connect16 (hx-multianim request 38) ====================

	static final ROAD = ["..#..", "#####", "..#..", "..##.", "....#"];

	static function roadGrid():Array<Array<Int>> {
		return [for (row in ROAD) [for (i in 0...row.length) row.charAt(i) == "#" ? 1 : 0]];
	}

	@Test
	public function testConnect16IndexIsTheSidesItJoins():Void {
		final grid = roadGrid();
		Assert.equals(Autotile.N4 | Autotile.E4 | Autotile.S4 | Autotile.W4, Autotile.getConnect16Index(grid, 2, 1), "the crossing: 15");
		Assert.equals(Autotile.S4, Autotile.getConnect16Index(grid, 2, 0), "an end, open to the south");
		Assert.equals(Autotile.E4, Autotile.getConnect16Index(grid, 0, 1), "an end, open to the east");
		Assert.equals(Autotile.E4 | Autotile.W4, Autotile.getConnect16Index(grid, 1, 1), "a straight east-west: 10");
		Assert.equals(Autotile.N4 | Autotile.S4, Autotile.getConnect16Index(grid, 2, 2), "a straight north-south: 5");
		Assert.equals(Autotile.N4 | Autotile.E4, Autotile.getConnect16Index(grid, 2, 3), "a corner, north and east: 3");
		Assert.equals(Autotile.W4, Autotile.getConnect16Index(grid, 3, 3), "a diagonal is no join: an end");
		Assert.equals(0, Autotile.getConnect16Index(grid, 4, 4), "the lone piece: 0");
		Assert.equals(16, Autotile.CONNECT16_TILE_COUNT);
		Assert.isTrue(parseExpectingSuccess("#r autotile { format: connect16 tileSize: 8 demo: #fff, #000 }"));
		assertParseError('#r autotile { format: connect16 tileSize: 8 file: "$TILESET" mapping: [16: 0] }', "0-15");
		assertParseError("#r autotile { format: roads tileSize: 8 demo: #fff, #000 }", "connect16");
	}

	/** The pixels an object draws in a `w` by `h` picture, cleared to transparent. **/
	static function drawnPixels(obj:h2d.Object, w:Int, h:Int):hxd.Pixels {
		final scene = new h2d.Scene();
		scene.addChild(obj);
		scene.syncOnly(0);
		final texture = new h3d.mat.Texture(w, h, [Target]);
		texture.clear(0, 0);
		obj.drawTo(texture);
		final pixels = texture.capturePixels();
		texture.dispose();
		obj.remove();
		scene.dispose();
		pixels.convert(BGRA);
		return pixels;
	}

	@Test
	public function testConnect16DrawsARoadJoiningItsNeighbours():Void {
		// the demo draws a road half a tile wide from the middle to each side it joins
		final builder = builderFromSource("#road autotile { format: connect16 tileSize: 16 demo: #FF0000, #00FF00 }");
		final grid = roadGrid();
		final group = builder.buildAutotile("road", grid);
		Assert.equals(10, group.count(), "a tile a road cell");
		final pixels = drawnPixels(group, 80, 80);
		inline function road(px:Int, py:Int):Bool
			return pixels.getPixel(px, py) == 0xFF00FF00;
		for (y in 0...grid.length)
			for (x in 0...grid[y].length) {
				if (grid[y][x] == 0)
					continue;
				final ox = x * 16, oy = y * 16;
				Assert.isTrue(road(ox + 8, oy + 8), 'the road through ($x, $y)');
				// each side's middle: road where the neighbour is road, nothing where it is not
				Assert.equals(Autotile.isFilled(grid, x, y - 1), road(ox + 8, oy), '($x, $y) north');
				Assert.equals(Autotile.isFilled(grid, x + 1, y), road(ox + 15, oy + 8), '($x, $y) east');
				Assert.equals(Autotile.isFilled(grid, x, y + 1), road(ox + 8, oy + 15), '($x, $y) south');
				Assert.equals(Autotile.isFilled(grid, x - 1, y), road(ox, oy + 8), '($x, $y) west');
				Assert.equals(0, pixels.getPixel(ox, oy) >>> 24, '($x, $y): its corner is clear');
			}
	}

	@Test
	public function testConnect16IsATilesetsTerrainOnTheSquareAndIsometricGrids():Void {
		// a pond declared after the road beside it at (3, 0): the road joins only its own cells, and is
		// not drawn under the pond as a ground is under the terrains above it
		final rows = [for (r in ROAD) '"$r"'];
		rows[0] = '"..#~."';
		final source = (grid:String) -> ('
			#fp atlas2("$TILESET") { grass: 32, 24, 8, 8  water: 40, 24, 8, 8 }
			#road autotile { format: connect16 tileSize: 8 demo: #554433, #AA9966 }
			#t tileset { $grid atlas: "fp" terrain grass { cells: "grass" } terrain road { autotile: road } terrain pond { cells: "water" } }
			#m tilemap { tileset: t size: 5, 5 legend { ".": grass, "#": road, "~": pond } terrain: [' + rows.join(", ") + '] }
		');
		// the square grid: one road tile a road cell, over the grass
		final square = builderFromSource(source("tileSize: 8")).buildTilemap("m");
		final drawnRoad = autotileCount(square, "road");
		Assert.equals(10, drawnRoad, "a tile a road cell, the grass under them, none under the pond");
		// a connect16 terrain filling a rectangle (`tilemap(fill(…))`): crossings inside, ends at its edges
		final fill = builderFromSource(source("tileSize: 8")).buildTilemapFill("t", "road", 3, 2);
		Assert.equals(6, autotileCount(fill, "road"));

		// the isometric grid: the diamond's four edges are the grid's N, E, S and W
		final iso = builderFromSource(source("grid: isometric, 16, 8")).buildTilemap("m");
		final indices = new Map<String, Int>();
		final tiles:bh.base.TileMap.TileMapTiles = @:privateAccess iso.tiles;
		final tileAt = tiles.autotileTile;
		tiles.autotileTile = (name, index, x, y) -> {
			if (name == "road")
				indices.set('$x,$y', index);
			return tileAt(name, index, x, y);
		};
		iso.redraw();
		final grid = roadGrid();
		var cells = 0;
		for (y in 0...5)
			for (x in 0...5)
				if (grid[y][x] != 0) {
					cells++;
					Assert.equals(Autotile.getConnect16Index(grid, x, y), indices.get('$x,$y'), 'iso ($x, $y): the sides it joins');
				}
		Assert.equals(cells, Lambda.count(indices), "a tile a road cell");

		assertBuilderError(() -> builderFromSource(source("grid: hex, 16, 16, pointy, odd")).buildTilemap("m").redraw(), "tilemap_grid");
	}

	/** How many tiles a map's autotile `name` draws as it is drawn again (the square grid's TileGroups it builds). **/
	static function autotileCount(map:bh.base.TileMap, name:String):Int {
		var n = 0;
		final tiles:bh.base.TileMap.TileMapTiles = @:privateAccess map.tiles;
		final build = tiles.autotile;
		tiles.autotile = (at, grid, where, x0, y0) -> {
			final g = build(at, grid, where, x0, y0);
			if (at == name)
				n += g.count();
			return g;
		};
		map.redraw();
		tiles.autotile = build;
		return n;
	}

	// ==================== Helpers ====================

	// ==================== RPG Maker autotiles ====================
	//
	// test/res/rpgm-*.png: synthetic RPG Maker blocks (8 px tiles, 4 px quarter pieces), every
	// piece a flat colour R = 40 + 50 * column, G = 40 + 35 * row of the piece in its block, so a
	// tile's four quarters read back as the pieces they were taken from: "c,r c,r c,r c,r" for its
	// NW, NE, SW and SE quarters. The expected pieces are RPG Maker MV/MZ's shape tables (floor,
	// wall, waterfall), which VX Ace shares at 32 px.

	static function quartersOf(tile:h2d.Tile):String {
		final scene = new h2d.Scene();
		final b = new h2d.Bitmap(tile.sub(0, 0, tile.width, tile.height), scene);
		scene.syncOnly(0);
		final texture = new h3d.mat.Texture(8, 8, [Target]);
		texture.clear(0, 0);
		b.drawTo(texture);
		final pixels = texture.capturePixels();
		texture.dispose();
		scene.dispose();
		pixels.convert(BGRA);
		final out = [];
		for (q in [[2, 2], [6, 2], [2, 6], [6, 6]]) {
			final c = pixels.getPixel(q[0], q[1]);
			out.push(Math.round((((c >> 16) & 0xFF) - 40) / 50) + "," + Math.round((((c >> 8) & 0xFF) - 40) / 35));
		}
		return out.join(" ");
	}

	static function rpgm(kind:String, file:String, ?block:String):MultiAnimBuilder {
		return builderFromSource('#a autotile { format: blob47 tileSize: 8 rpgmaker: $kind file: "$file"' + (block != null ? ' block: $block' : '') + ' }');
	}

	/** The pieces the blob47 tile drawn for a cell with these neighbours (Autotile.N, NE, …) was made of. */
	static function piecesFor(builder:MultiAnimBuilder, neighbours:Int):String {
		return quartersOf(builder.getAutotileTile("a", Autotile.getBlob47Index(neighbours)));
	}

	static final ALL = Autotile.N | Autotile.NE | Autotile.E | Autotile.SE | Autotile.S | Autotile.SW | Autotile.W | Autotile.NW;
	static final SIDES = Autotile.N | Autotile.E | Autotile.S | Autotile.W;

	@Test
	public function testAnRpgMakerFloorBlockIsAssembledIntoTheBlobTiles():Void {
		// the coded block is the second of the sheet: at tile 2, 0
		final b = rpgm("floor", "rpgm-floor.png", "2, 0");
		Assert.equals("2,4 1,4 2,3 1,3", piecesFor(b, ALL), "surrounded: the fill, crossed so it tiles");
		Assert.equals("0,2 3,2 0,5 3,5", piecesFor(b, 0), "alone: the four outer corners");
		Assert.equals("2,0 3,0 2,1 3,1", piecesFor(b, SIDES), "four sides, no diagonal: the inner corners");
		Assert.equals("2,4 3,0 2,3 1,3", piecesFor(b, ALL & ~Autotile.NE), "one diagonal missing: its quarter an inner corner");
		Assert.equals("2,2 1,2 2,3 1,3", piecesFor(b, ALL & ~(Autotile.N | Autotile.NE | Autotile.NW)), "open to the north: the top edge");
		Assert.equals("0,4 3,4 0,3 3,3", piecesFor(b, Autotile.N | Autotile.S), "a strip north to south: the side edges");
		Assert.equals("2,2 1,2 2,5 1,5", piecesFor(b, Autotile.W | Autotile.E), "a strip west to east: the top and bottom edges");
	}

	@Test
	public function testAnRpgMakerFloorFromAnAtlasPicture():Void {
		final b = builderFromSource('
			#rp atlas2("rpgm-floor.png") { a2: 0, 0, 32, 24 }
			#a autotile { format: blob47 tileSize: 8 rpgmaker: floor sheet: "rp", name: "a2" block: 2, 0 }');
		Assert.equals("2,4 1,4 2,3 1,3", piecesFor(b, ALL), "the block found in the atlas picture, as in the file");
	}

	@Test
	public function testAnRpgMakerWallBlockUsesTheSidesOnly():Void {
		final b = rpgm("wall", "rpgm-wall.png");
		Assert.equals("2,2 1,2 2,1 1,1", piecesFor(b, SIDES), "four sides");
		Assert.equals("2,2 1,2 2,1 1,1", piecesFor(b, ALL), "diagonals change nothing");
		Assert.equals("0,0 3,0 0,3 3,3", piecesFor(b, 0), "alone");
		Assert.equals("0,2 1,2 0,1 1,1", piecesFor(b, SIDES & ~Autotile.W), "open to the west");
		Assert.equals("2,0 1,0 2,1 1,1", piecesFor(b, SIDES & ~Autotile.N), "open to the north");
		Assert.equals("2,2 3,2 2,1 3,1", piecesFor(b, SIDES & ~Autotile.E), "open to the east");
		Assert.equals("2,2 1,2 2,3 1,3", piecesFor(b, SIDES & ~Autotile.S), "open to the south");
	}

	@Test
	public function testAnRpgMakerWaterfallUsesWestAndEastOnly():Void {
		final b = rpgm("waterfall", "rpgm-waterfall.png");
		Assert.equals("2,0 1,0 2,1 1,1", piecesFor(b, Autotile.W | Autotile.E), "between two");
		Assert.equals("2,0 1,0 2,1 1,1", piecesFor(b, ALL), "north and south change nothing");
		Assert.equals("0,0 1,0 0,1 1,1", piecesFor(b, Autotile.E), "its west end");
		Assert.equals("2,0 3,0 2,1 3,1", piecesFor(b, Autotile.W), "its east end");
		Assert.equals("0,0 3,0 0,1 3,1", piecesFor(b, 0), "alone");
	}

	/** RPG Maker's animated water is its frames' blocks side by side: each an `rpgmaker: floor`
	 *  autotile, the frames of an animated terrain. */
	@Test
	public function testRpgMakerBlocksAreTheFramesOfAnAnimatedTerrain():Void {
		final b = builderFromSource('
			#w0 autotile { format: blob47 tileSize: 8 rpgmaker: floor file: "rpgm-floor.png" block: 0, 0 }
			#w1 autotile { format: blob47 tileSize: 8 rpgmaker: floor file: "rpgm-floor.png" block: 2, 0 }
			#rp atlas2("rpgm-floor.png") { a2: 0, 0, 32, 24 }
			#t tileset { tileSize: 8 atlas: "rp" terrain water { autotile: w0, w1 duration: 250 } }
			#m tilemap { tileset: t size: 3, 3 legend { "~": water } terrain: ["~~~", "~~~", "~~~"] }');
		final map = b.buildTilemap("m");
		Assert.equals(3, map.width, "a map of an animated RPG Maker terrain is built");
		Assert.equals("2,4 1,4 2,3 1,3", quartersOf(b.getAutotileTile("w1", Autotile.getBlob47Index(ALL))), "its second frame from the second block");
	}

	@Test
	public function testWhatAnRpgMakerAutotileRefuses():Void {
		assertParseError('#a autotile { format: corner tileSize: 8 rpgmaker: floor file: "rpgm-floor.png" }', "blob47");
		assertParseError('#a autotile { format: blob47 tileSize: 8 rpgmaker: floor file: "rpgm-floor.png" mapping: [0: 1] }', "mapping");
		assertParseError('#a autotile { format: blob47 tileSize: 8 rpgmaker: floor demo: #fff, #000 }', "rpgmaker");
		assertParseError('#a autotile { format: blob47 tileSize: 8 rpgmaker: roof file: "rpgm-floor.png" }', "floor, wall or waterfall");
		assertParseError('#a autotile { format: blob47 tileSize: 7 rpgmaker: floor file: "rpgm-floor.png" }', "even");
	}

	static function assertParseError(source:String, expectedFragment:String, ?pos:haxe.PosInfos):Void {
		final err = parseExpectingError(source);
		Assert.notNull(err, "expected a parse error", pos);
		if (err != null)
			Assert.isTrue(err.indexOf(expectedFragment) >= 0, 'error should mention "$expectedFragment": $err', pos);
	}

	static function assertBuilderError(fn:Void->Void, expectedCode:String, ?pos:haxe.PosInfos):Void {
		try {
			fn();
			Assert.fail('expected BuilderError "$expectedCode"', pos);
		} catch (e:BuilderError) {
			Assert.equals(expectedCode, e.code, 'wrong error: ' + e.message, pos);
		}
	}
}
