package bh.base;

private typedef FallbackCandidate = {tile:Int, cardinals:Int, mismatch:Int, corners:Int, order:Int};

/**
 * Index math for autotile terrain generation.
 *
 * Five formats (the fourth, hex64, for the hex grid: 6 neighbours, `getHexIndex`; the fifth,
 * connect16, a line joining its 4 neighbours, `getConnect16Index`):
 * - Cross (13 tiles): one tile per filled cell; 4 edges + center + 4 outer + 4 inner corners.
 * - Blob47 (47 tiles): one tile per filled cell; every 8-neighbour combination (a diagonal only
 *   counts when both adjacent cardinals are present).
 * - Corner (16 tiles): dual grid. One tile per grid-cell *corner*, offset by half a tile; the index
 *   says which of the 4 cells around that corner are filled (NW=1, NE=2, SW=4, SE=8). Covers every
 *   configuration (isolated cells, 1-wide strips, diagonal touches) with no fallback. Index 0
 *   (no filled cell) is never drawn.
 * - Connect16 (16 tiles): one tile per filled cell, a line (a road, a rail, a river, a pipe) that
 *   joins the cell to each of its 4 neighbours of the same terrain: index N=1 | E=2 | S=4 | W=8
 *   (`N4`..`W4`). 0 the lone piece, 1/2/4/8 the ends, 5 and 10 the straights, 3/6/12/9 the corners,
 *   the junctions the three-way ones, 15 the crossing. On the isometric grid N, E, S and W are the
 *   grid's (the diamond's top-right, bottom-right, bottom-left and top-left edges); no hex form.
 *
 * Grid convention: `grid[y][x]`, any non-zero value = terrain present. Out-of-range cells
 * (including ragged rows) count as empty.
 *
 * Neighbor bit flags (8-direction, cross/blob47):
 * - N  = 1   (bit 0)
 * - NE = 2   (bit 1)
 * - E  = 4   (bit 2)
 * - SE = 8   (bit 3)
 * - S  = 16  (bit 4)
 * - SW = 32  (bit 5)
 * - W  = 64  (bit 6)
 * - NW = 128 (bit 7)
 */
class Autotile {
	// 8-direction neighbor bit flags
	public static inline var N:Int = 1;
	public static inline var NE:Int = 2;
	public static inline var E:Int = 4;
	public static inline var SE:Int = 8;
	public static inline var S:Int = 16;
	public static inline var SW:Int = 32;
	public static inline var W:Int = 64;
	public static inline var NW:Int = 128;

	// 4-direction neighbor bit flags (for simple checks)
	public static inline var N4:Int = 1;
	public static inline var E4:Int = 2;
	public static inline var S4:Int = 4;
	public static inline var W4:Int = 8;

	// Corner-format bits: which cell around a grid corner is filled
	public static inline var CORNER_NW:Int = 1;
	public static inline var CORNER_NE:Int = 2;
	public static inline var CORNER_SW:Int = 4;
	public static inline var CORNER_SE:Int = 8;

	// How a source tile is turned before it is drawn (`mapping: [2: 1 flipX rot90]`): flips, then
	// quarter turns clockwise in the two bits above them
	public static inline var FLIP_X:Int = 1;
	public static inline var FLIP_Y:Int = 2;

	public static inline function transform(flipX:Bool, flipY:Bool, quarterTurns:Int):Int {
		return (flipX ? FLIP_X : 0) | (flipY ? FLIP_Y : 0) | ((quarterTurns & 3) << 2);
	}

	/** Quarter turns clockwise a transform asks for, 0 to 3. */
	public static inline function rotationOf(transform:Int):Int {
		return (transform >> 2) & 3;
	}

	public static inline var CROSS_TILE_COUNT:Int = 13;
	public static inline var BLOB47_TILE_COUNT:Int = 47;
	public static inline var CORNER_TILE_COUNT:Int = 16;
	public static inline var HEX64_TILE_COUNT:Int = 64;
	public static inline var CONNECT16_TILE_COUNT:Int = 16;

	/**
	 * Connect16 index of the cell `grid[y][x]`: which of its four neighbours are filled, N 1, E 2,
	 * S 4, W 8 (`getNeighborMask4`), so a road's tile is picked by the sides it joins.
	 */
	public static inline function getConnect16Index(grid:Array<Array<Int>>, x:Int, y:Int):Int {
		return getNeighborMask4(grid, x, y);
	}

	/**
	 * The index a hex64 sheet numbers a hex by, for the engine's index `ours` (`getHexIndex`): bit k of
	 * the sheet's index is the side `sides[k]` names (an engine direction), set where that neighbour
	 * is the same terrain, or another one when `facingOther` (a shore drawn on land where the sides face
	 * water). `sides` [0, 1, 2, 3, 4, 5] with `facingOther` false is `ours` itself.
	 */
	public static function hexSheetIndex(ours:Int, sides:Array<Int>, facingOther:Bool):Int {
		final bits = facingOther ? ~ours & (HEX64_TILE_COUNT - 1) : ours;
		var sheet = 0;
		for (k in 0...6)
			if ((bits >> sides[k]) & 1 != 0)
				sheet |= 1 << k;
		return sheet;
	}

	#if !noheaps
	/**
	 * Hex64 index of the cell `grid[y][x]`: bit d set where its neighbour in direction d is filled,
	 * the directions as `TileGrid` numbers a hex's six edges, from the top, clockwise (pointy: NE 1,
	 * E 2, SE 4, SW 8, W 16, NW 32; flat: N 1, NE 2, SE 4, S 8, SW 16, NW 32). Which offset cell is
	 * which neighbour depends on the row (or column) being pushed, so the grid is told the map cell
	 * `grid[0][0]` is (`x0`, `y0`).
	 */
	public static function getHexIndex(grid:Array<Array<Int>>, x:Int, y:Int, on:TileGrid, x0:Int, y0:Int):Int {
		var index = 0;
		for (d in 0...6)
			if (isFilled(grid, on.neighbourX(x + x0, y + y0, d) - x0, on.neighbourY(x + x0, y + y0, d) - y0))
				index |= 1 << d;
		return index;
	}
	#end

	/**
	 * Fallback for a hex64 index with no tile in `mapping`: the mapped index whose sides differ from
	 * it in the fewest places, of those the one with more of them (an edge too few reads better than
	 * a seam inside the terrain), then the lower index; then the full hex (63), then the lone one (0).
	 * Returns {result, skipped} as `getBlob47FallbackChain` does; `result == tileIndex` when nothing fits.
	 */
	public static function getHex64FallbackChain(tileIndex:Int, mapping:Map<Int, Int>):{result:Int, skipped:Array<Int>} {
		if (mapping.exists(tileIndex))
			return {result: tileIndex, skipped: []};
		final candidates = [for (i in 0...64) if (i != tileIndex && i != 63 && i != 0) i];
		candidates.sort((a, b) -> {
			final da = bitCount(a ^ tileIndex);
			final db = bitCount(b ^ tileIndex);
			if (da != db) return da - db;
			final ba = bitCount(a);
			final bb = bitCount(b);
			if (ba != bb) return bb - ba;
			return a - b;
		});
		final skipped:Array<Int> = [];
		for (c in candidates.concat([63, 0])) {
			if (c == tileIndex)
				continue;
			if (mapping.exists(c))
				return {result: c, skipped: skipped};
			skipped.push(c);
		}
		return {result: tileIndex, skipped: skipped};
	}

	/**
	 * Fallback for a connect16 index with no tile in `mapping` (a line set without its lone piece,
	 * its ends or a crossing): the mapped piece that keeps the most of the sides the cell joins
	 * (a side dropped is a break in the line where a neighbour runs into the cell), then the one
	 * that adds the fewest sides (a stub into nothing), then one that runs straight through over one
	 * that turns, then the lower index. A lone cell (0) so takes an end, else a straight piece; a
	 * missing end (N, 1) the straight piece through it (5); a missing crossing a T.
	 * Returns {result, skipped} as `getBlob47FallbackChain` does; `result == tileIndex` when nothing fits.
	 */
	public static function getConnect16FallbackChain(tileIndex:Int, mapping:Map<Int, Int>):{result:Int, skipped:Array<Int>} {
		if (mapping.exists(tileIndex))
			return {result: tileIndex, skipped: []};
		// a piece of two or more sides with no two opposite (N+S 5, E+W 10) turns
		inline function turns(c:Int):Int
			return bitCount(c) >= 2 && (c & 5) != 5 && (c & 10) != 10 ? 1 : 0;
		final candidates = [for (i in 0...16) if (i != tileIndex) i];
		candidates.sort((a, b) -> {
			final dropA = bitCount(tileIndex & ~a);
			final dropB = bitCount(tileIndex & ~b);
			if (dropA != dropB) return dropA - dropB;
			final addA = bitCount(a & ~tileIndex);
			final addB = bitCount(b & ~tileIndex);
			if (addA != addB) return addA - addB;
			final turnA = turns(a);
			final turnB = turns(b);
			if (turnA != turnB) return turnA - turnB;
			return a - b;
		});
		final skipped:Array<Int> = [];
		for (c in candidates) {
			if (mapping.exists(c))
				return {result: c, skipped: skipped};
			skipped.push(c);
		}
		return {result: tileIndex, skipped: skipped};
	}

	/**
	 * Fallback for a corner index with no tile in `mapping` (most often a set without its two
	 * diagonal pieces, 6 and 9): the mapped index whose corners differ from it in the fewest places,
	 * of those the one with more terrain (the two diagonal cells drawn joined, not cut apart), then
	 * the lower index. Index 0 is never a fallback: it is drawn as nothing. A missing 6 (NE + SW)
	 * so takes 7 (all but SE), a missing 9 (NW + SE) 11 (all but SW).
	 * Returns {result, skipped} as `getBlob47FallbackChain` does; `result == tileIndex` when nothing fits.
	 */
	public static function getCornerFallbackChain(tileIndex:Int, mapping:Map<Int, Int>):{result:Int, skipped:Array<Int>} {
		if (mapping.exists(tileIndex))
			return {result: tileIndex, skipped: []};
		final candidates = [for (i in 1...16) if (i != tileIndex) i];
		candidates.sort((a, b) -> {
			final da = bitCount(a ^ tileIndex);
			final db = bitCount(b ^ tileIndex);
			if (da != db) return da - db;
			final ba = bitCount(a);
			final bb = bitCount(b);
			if (ba != bb) return bb - ba;
			return a - b;
		});
		final skipped:Array<Int> = [];
		for (c in candidates) {
			if (mapping.exists(c))
				return {result: c, skipped: skipped};
			skipped.push(c);
		}
		return {result: tileIndex, skipped: skipped};
	}

	/**
	 * What each cross index draws, as bits: the sides it borders (N 1, E 2, S 4, W 8) and the
	 * diagonal it is notched at (NE 16, NW 32, SE 64, SW 128). `getCrossIndex`'s layout.
	 */
	static final crossFeatures:Array<Int> = [1, 8, 0, 2, 4, 1 | 8, 1 | 2, 4 | 8, 4 | 2, 16, 32, 64, 128];

	/** Of two cross indices as close, the one taken first: the centre, then the top and bottom edges (a raised level's lip runs along them), then the sides, the outer corners and the inner ones. */
	static final crossPreference:Array<Int> = [1, 3, 0, 4, 2, 5, 6, 7, 8, 9, 10, 11, 12];

	/**
	 * Fallback for a cross index with no tile in `mapping` (most often a set without its four inner
	 * corners): the mapped index whose borders and notches differ from it in the fewest places, of
	 * those the one with fewer (the terrain run on, not a seam drawn inside it), then the centre, the
	 * N and S edges, the W and E edges, the outer and the inner corners in that order. A missing inner
	 * corner so takes the centre (2), a missing edge the centre, a missing outer corner the edge above
	 * or below it (N 0 for NW 5 and NE 6, S 4 for SW 7 and SE 8), where a level's lip runs.
	 * Returns {result, skipped} as `getBlob47FallbackChain` does; `result == tileIndex` when nothing fits.
	 */
	public static function getCrossFallbackChain(tileIndex:Int, mapping:Map<Int, Int>):{result:Int, skipped:Array<Int>} {
		if (mapping.exists(tileIndex))
			return {result: tileIndex, skipped: []};
		final wanted = crossFeatures[tileIndex];
		final candidates = [for (i in 0...CROSS_TILE_COUNT) if (i != tileIndex) i];
		candidates.sort((a, b) -> {
			final da = bitCount(crossFeatures[a] ^ wanted);
			final db = bitCount(crossFeatures[b] ^ wanted);
			if (da != db) return da - db;
			final fa = bitCount(crossFeatures[a]);
			final fb = bitCount(crossFeatures[b]);
			if (fa != fb) return fa - fb;
			return crossPreference[a] - crossPreference[b];
		});
		final skipped:Array<Int> = [];
		for (c in candidates) {
			if (mapping.exists(c))
				return {result: c, skipped: skipped};
			skipped.push(c);
		}
		return {result: tileIndex, skipped: skipped};
	}

	/**
	 * Which of `count` variants a position takes: the same for the same position every time, and
	 * spread evenly, so a map drawn again looks the same and repeats do not line up, whatever the
	 * count. The position's hash is mixed (murmur3's finalizer) before the `% count`, so its low
	 * bits depend on every bit of x and y: unmixed, 2, 4 or 8 variants repeated every 2, 4 or 8
	 * cells (2 a checkerboard). `haxe.Int32` keeps the multiplies 32-bit on every target.
	 */
	public static inline function variantAt(x:Int, y:Int, count:Int):Int {
		if (count <= 1)
			return 0;
		var h:haxe.Int32 = (x * 73856093) ^ (y * 19349663);
		h = h ^ (h >>> 16);
		h = h * 0x85EBCA6B;
		h = h ^ (h >>> 13);
		h = h * 0xC2B2AE35;
		h = h ^ (h >>> 16);
		return ((h : Int) & 0x7FFFFFFF) % count;
	}

	/** True when `grid[y][x]` exists and is non-zero. */
	public static inline function isFilled(grid:Array<Array<Int>>, x:Int, y:Int):Bool {
		return y >= 0 && y < grid.length && x >= 0 && x < grid[y].length && grid[y][x] != 0;
	}

	/** Width of the widest row. */
	public static function gridWidth(grid:Array<Array<Int>>):Int {
		var w = 0;
		for (row in grid)
			if (row.length > w)
				w = row.length;
		return w;
	}

	/**
	 * Calculate 8-direction neighbor bitmask from a grid at position (x, y).
	 * @param grid 2D array where non-zero = terrain present
	 * @return 8-bit neighbor mask
	 */
	public static function getNeighborMask8(grid:Array<Array<Int>>, x:Int, y:Int):Int {
		var mask = 0;
		if (isFilled(grid, x, y - 1)) mask |= N;
		if (isFilled(grid, x + 1, y - 1)) mask |= NE;
		if (isFilled(grid, x + 1, y)) mask |= E;
		if (isFilled(grid, x + 1, y + 1)) mask |= SE;
		if (isFilled(grid, x, y + 1)) mask |= S;
		if (isFilled(grid, x - 1, y + 1)) mask |= SW;
		if (isFilled(grid, x - 1, y)) mask |= W;
		if (isFilled(grid, x - 1, y - 1)) mask |= NW;
		return mask;
	}

	/**
	 * Calculate 4-direction neighbor bitmask from a grid at position (x, y).
	 * @return 4-bit neighbor mask (N=1, E=2, S=4, W=8)
	 */
	public static function getNeighborMask4(grid:Array<Array<Int>>, x:Int, y:Int):Int {
		var mask = 0;
		if (isFilled(grid, x, y - 1)) mask |= N4;
		if (isFilled(grid, x + 1, y)) mask |= E4;
		if (isFilled(grid, x, y + 1)) mask |= S4;
		if (isFilled(grid, x - 1, y)) mask |= W4;
		return mask;
	}

	/**
	 * Corner-format index for the grid corner at (cornerX, cornerY), where corner (cx, cy) is the
	 * top-left corner of cell (cx, cy). Valid corners run 0..width x 0..height (one more than cells).
	 * @return 0-15: NW=1 | NE=2 | SW=4 | SE=8 for each filled cell around the corner
	 */
	public static function getCornerIndex(grid:Array<Array<Int>>, cornerX:Int, cornerY:Int):Int {
		var index = 0;
		if (isFilled(grid, cornerX - 1, cornerY - 1)) index |= CORNER_NW;
		if (isFilled(grid, cornerX, cornerY - 1)) index |= CORNER_NE;
		if (isFilled(grid, cornerX - 1, cornerY)) index |= CORNER_SW;
		if (isFilled(grid, cornerX, cornerY)) index |= CORNER_SE;
		return index;
	}

	/**
	 * Get Cross format tile index from an 8-direction neighbor mask.
	 *
	 * Layout:
	 * ```
	 *       0=N
	 * 1=W   2=C   3=E
	 *       4=S
	 * 5=NW  6=NE  7=SW  8=SE (outer corners)
	 * 9=inner-NE  10=inner-NW  11=inner-SE  12=inner-SW
	 * ```
	 * Edge tiles are named after the side that has NO neighbour (the border side); inner-XX means
	 * all four cardinals present but the XX diagonal missing. The 13-tile set cannot express
	 * isolated cells, 1-wide strips or several missing diagonals — those resolve to the center tile
	 * or the first missing diagonal. Use `corner` or `blob47` when that matters.
	 *
	 * @param mask8 8-direction neighbor bitmask
	 * @return Tile index 0-12
	 */
	public static function getCrossIndex(mask8:Int):Int {
		final hasN = (mask8 & N) != 0;
		final hasE = (mask8 & E) != 0;
		final hasS = (mask8 & S) != 0;
		final hasW = (mask8 & W) != 0;
		final hasNE = (mask8 & NE) != 0;
		final hasSE = (mask8 & SE) != 0;
		final hasSW = (mask8 & SW) != 0;
		final hasNW = (mask8 & NW) != 0;

		// Inner corners (all cardinal directions, missing diagonal)
		if (hasN && hasE && hasS && hasW) {
			if (!hasNE)
				return 9;
			if (!hasNW)
				return 10;
			if (!hasSE)
				return 11;
			if (!hasSW)
				return 12;
			return 2; // center
		}

		// Outer corners (two adjacent cardinals missing)
		if (!hasN && !hasW && hasS && hasE)
			return 5; // NW outer
		if (!hasN && !hasE && hasS && hasW)
			return 6; // NE outer
		if (!hasS && !hasW && hasN && hasE)
			return 7; // SW outer
		if (!hasS && !hasE && hasN && hasW)
			return 8; // SE outer

		// Edges (one cardinal missing)
		if (!hasN && hasS)
			return 0; // N edge
		if (!hasW && hasE)
			return 1; // W edge
		if (!hasE && hasW)
			return 3; // E edge
		if (!hasS && hasN)
			return 4; // S edge

		// Default center
		return 2;
	}

	/**
	 * Whether the 13 cross pieces have one for a neighbour mask: the piece `getCrossIndex` picks
	 * borders the same sides and is notched at the same diagonals (a diagonal counts where both its
	 * sides are filled). False for a cell alone, a strip one cell wide, an edge with a notch on its
	 * far side (a step of one cell), several notches: drawn with a piece that is not what is there.
	 */
	public static function crossHasPiece(mask8:Int):Bool {
		final n = (mask8 & N) != 0;
		final e = (mask8 & E) != 0;
		final s = (mask8 & S) != 0;
		final w = (mask8 & W) != 0;
		var features = (n ? 0 : 1) | (e ? 0 : 2) | (s ? 0 : 4) | (w ? 0 : 8);
		if (n && e && (mask8 & NE) == 0) features |= 16;
		if (n && w && (mask8 & NW) == 0) features |= 32;
		if (s && e && (mask8 & SE) == 0) features |= 64;
		if (s && w && (mask8 & SW) == 0) features |= 128;
		return crossFeatures[getCrossIndex(mask8)] == features;
	}

	/**
	 * Blob47 lookup table mapping 256 possible neighbor combinations to 47 unique tiles.
	 * Index is the 8-bit neighbor mask, value is the tile index (0-46).
	 */
	private static var blob47LUT:Array<Int> = null;

	/**
	 * Reverse lookup: tile index (0-46) -> reduced 8-bit mask. Tile indices are the 47 reduced masks
	 * in ascending order (NOT a pictorial tileset layout — real tilesets need a `mapping:`).
	 */
	private static final blob47ReverseLUT:Array<Int> = [
		0, 1, 4, 5, 7, 16, 17, 20, 21, 23, 28, 29, 31,        // 0-12
		64, 65, 68, 69, 71, 80, 81, 84, 85, 87, 92, 93, 95,    // 13-25
		112, 113, 116, 117, 119, 124, 125, 127,                  // 26-33
		193, 197, 199, 209, 213, 215, 221, 223, 241, 245, 247, 253, 255 // 34-46
	];

	/**
	 * Get Blob47 tile index from 8-direction neighbor mask.
	 * @param mask8 8-direction neighbor bitmask
	 * @return Tile index 0-46
	 */
	public static function getBlob47Index(mask8:Int):Int {
		if (blob47LUT == null)
			initBlob47LUT();
		return blob47LUT[mask8];
	}

	/**
	 * Reduced neighbor mask a blob47 tile stands for (inverse of `getBlob47Index`).
	 * Only diagonals whose two adjacent cardinals are present can be set.
	 */
	public static function getBlob47Mask(tileIndex:Int):Int {
		return blob47ReverseLUT[tileIndex];
	}

	/**
	 * Fallback for a blob47 tile that has no entry in `mapping`: the closest mapped tile.
	 * Same algorithm as `getBlob47FallbackChain(...).result` (the two used to be separate
	 * implementations that could tie-break differently).
	 * @return a mapped tile index, or `tileIndex` itself when nothing in the mapping fits
	 */
	public static function applyBlob47FallbackWithMap(tileIndex:Int, mapping:Map<Int, Int>):Int {
		return getBlob47FallbackChain(tileIndex, mapping).result;
	}

	/**
	 * Get the full fallback chain for a blob47 tile.
	 *
	 * Search order:
	 * 1. Same cardinals; diagonals closest to the wanted ones first (fewest mismatched diagonals,
	 *    then more diagonals - a missing notch reads better than a stray one).
	 * 2. Drop cardinals one at a time, ranked the same way.
	 * 3. The full tile (46), then the isolated tile (0).
	 * 4. Every other tile, fewest cardinals added or taken away first, then fewest mismatched
	 *    diagonals, then the lower index: a lone cell of a set of cardinal pieces takes an end.
	 *
	 * Returns {result: actual fallback tile, skipped: tiles tried but not mapped (in order of priority)}.
	 * If the tile is directly mapped, result == tileIndex and skipped is empty. If nothing fits,
	 * result == tileIndex (and it is not in the mapping).
	 */
	public static function getBlob47FallbackChain(tileIndex:Int, mapping:Map<Int, Int>):{result:Int, skipped:Array<Int>} {
		if (blob47LUT == null)
			initBlob47LUT();
		if (mapping.exists(tileIndex))
			return {result: tileIndex, skipped: []};

		final skipped:Array<Int> = [];
		final mask = blob47ReverseLUT[tileIndex];
		final allCardinals = mask & (N | E | S | W);
		final cardinalBits:Array<Int> = [];
		if ((allCardinals & N) != 0) cardinalBits.push(N);
		if ((allCardinals & E) != 0) cardinalBits.push(E);
		if ((allCardinals & S) != 0) cardinalBits.push(S);
		if ((allCardinals & W) != 0) cardinalBits.push(W);

		// Phase 1: Same cardinals, every diagonal combination
		final phase1:Array<FallbackCandidate> = [];
		addCornerCandidates(allCardinals, mask, tileIndex, phase1, new Map());
		for (candidate in sortCandidates(phase1)) {
			if (mapping.exists(candidate)) return {result: candidate, skipped: skipped};
			skipped.push(candidate);
		}

		// Phase 2: Remove cardinals progressively
		for (removeCount in 1...cardinalBits.length) {
			final phase2:Array<FallbackCandidate> = [];
			final seen = new Map<Int, Bool>();
			combineRemovals(cardinalBits, cardinalBits.length, removeCount, 0, 0, removeMask -> {
				addCornerCandidates(allCardinals & ~removeMask, mask, tileIndex, phase2, seen);
			});
			for (candidate in sortCandidates(phase2)) {
				if (mapping.exists(candidate)) return {result: candidate, skipped: skipped};
				if (skipped.indexOf(candidate) < 0) skipped.push(candidate);
			}
		}

		// Phase 3: Full tile or empty tile
		if (tileIndex != 46) {
			if (mapping.exists(46)) return {result: 46, skipped: skipped};
			if (skipped.indexOf(46) < 0) skipped.push(46);
		}
		if (tileIndex != 0) {
			if (mapping.exists(0)) return {result: 0, skipped: skipped};
			if (skipped.indexOf(0) < 0) skipped.push(0);
		}

		// Phase 4: the closest of every other tile, by cardinals added or taken away, then diagonals,
		// then index. A lone cell (0) of a set of cardinal pieces takes its first mapped end: N (1),
		// E (2), S (5), W (13); an end with only the crossing mapped takes the crossing
		final rest:Array<Int> = [for (t in 0...BLOB47_TILE_COUNT) if (t != tileIndex && skipped.indexOf(t) < 0) t];
		final cardinalMask = N | E | S | W;
		final cornerMask = NE | SE | SW | NW;
		rest.sort((a, b) -> {
			final ma = blob47ReverseLUT[a];
			final mb = blob47ReverseLUT[b];
			final ca = bitCount((ma ^ mask) & cardinalMask);
			final cb = bitCount((mb ^ mask) & cardinalMask);
			if (ca != cb) return ca - cb;
			final da = bitCount((ma ^ mask) & cornerMask);
			final db = bitCount((mb ^ mask) & cornerMask);
			if (da != db) return da - db;
			return a - b;
		});
		for (t in rest) {
			if (mapping.exists(t)) return {result: t, skipped: skipped};
			skipped.push(t);
		}

		return {result: tileIndex, skipped: skipped};
	}

	/** Add one candidate per diagonal combination valid for `cardinals` (tiles already seen are skipped). */
	private static function addCornerCandidates(cardinals:Int, wantedMask:Int, skipTile:Int, out:Array<FallbackCandidate>, seen:Map<Int, Bool>):Void {
		final cornerBits:Array<Int> = [];
		if ((cardinals & N) != 0 && (cardinals & E) != 0) cornerBits.push(NE);
		if ((cardinals & S) != 0 && (cardinals & E) != 0) cornerBits.push(SE);
		if ((cardinals & S) != 0 && (cardinals & W) != 0) cornerBits.push(SW);
		if ((cardinals & N) != 0 && (cardinals & W) != 0) cornerBits.push(NW);

		final wantedCorners = wantedMask & (NE | SE | SW | NW);
		for (subset in 0...(1 << cornerBits.length)) {
			var tryMask = cardinals;
			for (ci in 0...cornerBits.length)
				if ((subset & (1 << ci)) != 0)
					tryMask |= cornerBits[ci];
			final tryTile = blob47LUT[tryMask];
			if (tryTile == skipTile || seen.exists(tryTile))
				continue;
			seen.set(tryTile, true);
			final corners = tryMask & (NE | SE | SW | NW);
			out.push({
				tile: tryTile,
				cardinals: bitCount(cardinals),
				mismatch: bitCount(corners ^ wantedCorners),
				corners: bitCount(corners),
				order: out.length
			});
		}
	}

	/** More cardinals, fewer mismatched diagonals, more diagonals, then enumeration order (explicit, so sort stability does not matter). */
	private static function sortCandidates(candidates:Array<FallbackCandidate>):Array<Int> {
		candidates.sort((a, b) -> {
			if (a.cardinals != b.cardinals) return b.cardinals - a.cardinals;
			if (a.mismatch != b.mismatch) return a.mismatch - b.mismatch;
			if (a.corners != b.corners) return b.corners - a.corners;
			return a.order - b.order;
		});
		return [for (c in candidates) c.tile];
	}

	private static inline function bitCount(v:Int):Int {
		var count = 0;
		var x = v;
		while (x != 0) {
			count += x & 1;
			x >>>= 1;
		}
		return count;
	}

	private static function combineRemovals(bits:Array<Int>, n:Int, k:Int, start:Int, mask:Int, cb:(Int) -> Void):Void {
		if (k == 0) {
			cb(mask);
			return;
		}
		for (i in start...n) {
			combineRemovals(bits, n, k - 1, i + 1, mask | bits[i], cb);
		}
	}

	/**
	 * Initialize the Blob47 lookup table.
	 * Maps all 256 possible 8-neighbor combinations to 47 unique tile indices.
	 */
	private static function initBlob47LUT():Void {
		// Every reduced mask is one of the 47 entries, so indexOf never returns -1.
		blob47LUT = [for (mask in 0...256) blob47ReverseLUT.indexOf(reduceBlob47Mask(mask))];
	}

	/** Drop diagonals whose two adjacent cardinals are not both present. */
	private static function reduceBlob47Mask(mask:Int):Int {
		var reduced = mask & (N | E | S | W);
		if ((mask & NE) != 0 && (mask & N) != 0 && (mask & E) != 0) reduced |= NE;
		if ((mask & SE) != 0 && (mask & S) != 0 && (mask & E) != 0) reduced |= SE;
		if ((mask & SW) != 0 && (mask & S) != 0 && (mask & W) != 0) reduced |= SW;
		if ((mask & NW) != 0 && (mask & N) != 0 && (mask & W) != 0) reduced |= NW;
		return reduced;
	}

	/**
	 * Helper to check if a specific direction is present in a mask.
	 */
	public static inline function hasDirection(mask:Int, dir:Int):Bool {
		return (mask & dir) != 0;
	}
}
