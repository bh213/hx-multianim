import Model3D;
import bh.base.TileMap;
import bh.multianim.MultiAnimBuilder;

typedef Case = {
	label:String,
	levels:Array<String>,
	?terrain:Array<String>,
	?roads:Array<String>,
	?patch:Array<Array<Int>>,
	/** A layer of cells: doors in a side's place (`draw: side`), cells that count as a terrain (`countsAs:`), objects of several cells. **/
	?things:Array<String>,
	/** A layer on corners (`on: corners`): a row and a column more than the levels, `+` a fence's post. **/
	?fences:Array<String>,
}

typedef Category = {
	id:String,
	title:String,
	about:String,
	levelsLegend:Null<String>,
	defaultTerrain:String,
	cases:Array<Case>,
	/** The map's tilesets, `gen` when null (`gen, gen2`: several made one). **/
	?tilesets:String,
	/** The terrain a level (`HEIGHT_CHARS`): grass on the ground, heath one up, rock two, each with its own edge. **/
	?byLevel:Bool,
}

/** A tile of the generated atlas: an atlas entry's frame, or an autotile's index. **/
typedef Slot = {
	entry:Null<String>,
	frame:Int,
	frames:Int,
	x:Int,
	y:Int,
	w:Int,
	h:Int,
	label:String,
	/** Of a terrain's autotile: its index in `TERRAIN_AUTOTILES`, captured a layer at a time; -1 for any other piece. **/
	layer:Int,
}

/** One look the 3D has on the cells the engine drew a slot on. **/
typedef Look = {
	key:String,
	px:hxd.Pixels,
	count:Int,
	where:Array<String>,
}

/** A category's map, its 3D and where its cases are. **/
typedef Run = {
	cat:Category,
	name:String,
	slotW:Int,
	slotH:Int,
	perRow:Int,
	map:TileMap,
	front:hxd.Pixels,
	/** The map drawn with the ID atlas, in one chunk: what the chunks and changes checks compare with. **/
	ids:hxd.Pixels,
}

/**
	The square grid's check: every case drawn by the engine with an atlas whose every pixel says which
	piece and which of its pixels it is, each piece then taking the colour the 3D has there most often,
	and every case drawn again with those pieces and compared with the 3D, pixel by pixel.
**/
class SquareCheck {
	static var OUT = "";
	static var RES = "";
	static inline var T = 16;
	static inline var PER_ROW = 16;

	// What writes files (the run, the report) is `#if sys`: the tileset, the cases and the 3D (`model`)
	// also compile to JS, where the playground's "Tiles from 3D" demo draws them.
	#if sys
	/** Runs the check: its report in `out`, the atlases it makes in `res`/gen; a result a category. **/
	public static function run(out:String, res:String, results:Array<CheckResult>):Void {
		OUT = out;
		RES = res;
		slots = [];
		new SquareCheck().check(results);
	}
	#end

	function new() {}

	// ======================= the generated tileset =======================

	/** Every named piece, with its frames (rows of a side two levels tall, a stone bridge's span). **/
	static final PIECES:Array<{name:String, frames:Int}> = [
		{name: "grass", frames: 1}, {name: "water", frames: 1},
		{name: "r1side", frames: 1}, {name: "r1left", frames: 1}, {name: "r1right", frames: 1}, {name: "r1single", frames: 1},
		{name: "r1inL", frames: 1}, {name: "r1inR", frames: 1},
		{name: "r2side", frames: 2}, {name: "r2left", frames: 2}, {name: "r2right", frames: 2}, {name: "r2single", frames: 2},
		{name: "r2inL", frames: 2}, {name: "r2inR", frames: 2},
		{name: "r1sInL", frames: 1}, {name: "r1sInR", frames: 1}, {name: "r1sIn", frames: 1},
		{name: "r2sInL", frames: 2}, {name: "r2sInR", frames: 2}, {name: "r2sIn", frames: 2},
		{name: "st", frames: 1}, {name: "stL", frames: 1}, {name: "stR", frames: 1}, {name: "st1", frames: 1},
		{name: "stTop", frames: 1}, {name: "stTopL", frames: 1}, {name: "stTopR", frames: 1}, {name: "st1Top", frames: 1},
		{name: "ovOutL", frames: 1}, {name: "ovOutR", frames: 1}, {name: "ovTopOutL", frames: 1}, {name: "ovTopOutR", frames: 1},
		{name: "ovBesL", frames: 1}, {name: "ovBesR", frames: 1}, {name: "ovTopBesL", frames: 1}, {name: "ovTopBesR", frames: 1},
		{name: "nw", frames: 1}, {name: "ne", frames: 1}, {name: "sw", frames: 1}, {name: "se", frames: 1},
		{name: "faceSW", frames: 1}, {name: "faceSE", frames: 1}, {name: "swJ", frames: 1}, {name: "seJ", frames: 1},
		{name: "nw2a", frames: 1}, {name: "nw2b", frames: 1}, {name: "ne2a", frames: 1}, {name: "ne2b", frames: 1},
		{name: "sw2a", frames: 1}, {name: "sw2b", frames: 1}, {name: "se2a", frames: 1}, {name: "se2b", frames: 1},
		{name: "faceSW2a", frames: 1}, {name: "faceSW2b", frames: 1}, {name: "faceSE2a", frames: 1}, {name: "faceSE2b", frames: 1},
		{name: "sw2aJ", frames: 1}, {name: "sw2bJ", frames: 1}, {name: "se2aJ", frames: 1}, {name: "se2bJ", frames: 1},
		{name: "pk", frames: 1}, {name: "pkL", frames: 1}, {name: "pkR", frames: 1}, {name: "pkU", frames: 1},
		{name: "pkUL", frames: 1}, {name: "pkUR", frames: 1}, {name: "pkV", frames: 1}, {name: "pkT", frames: 1}, {name: "pkB", frames: 1},
		{name: "sn", frames: 2}, {name: "snL", frames: 2}, {name: "snR", frames: 2}, {name: "snU", frames: 1},
		{name: "snUL", frames: 1}, {name: "snUR", frames: 1}, {name: "snV", frames: 1}, {name: "snT", frames: 1}, {name: "snB", frames: 1},
		{name: "c1side", frames: 1}, {name: "c1left", frames: 1}, {name: "c1right", frames: 1}, {name: "c1single", frames: 1},
		{name: "c1inL", frames: 1}, {name: "c1inR", frames: 1}, {name: "c1sInL", frames: 1}, {name: "c1sInR", frames: 1}, {name: "c1sIn", frames: 1},
		{name: "c2side", frames: 2}, {name: "c2left", frames: 2}, {name: "c2right", frames: 2}, {name: "c2single", frames: 2},
		{name: "c2inL", frames: 2}, {name: "c2inR", frames: 2}, {name: "c2sInL", frames: 2}, {name: "c2sInR", frames: 2}, {name: "c2sIn", frames: 2},
		{name: "doorA", frames: 1}, {name: "doorB", frames: 1}, {name: "doorC", frames: 1}, {name: "duney", frames: 1}, {name: "muddy", frames: 1},
		{name: "heath", frames: 1}, {name: "rock", frames: 1},
	];

	/**
		The terrains a level of the raised cases (`byLevel`), by their legend characters: a top drawn at the
		wrong height shows in its colour, and each has an edge of its own (`edge heath: …`), chosen by the
		terrain on top.
	**/
	static final HEIGHT_CHARS = [".", "h", "k"];
	static final HEIGHT_EDGES = ["heath", "rock"];
	static var heightEdgeRows:Array<Int> = [];

	/**
		The ground terrains in the tileset's order, each drawn under every one after it. Snow and dirt (and
		the path over them) fade into what is under them where a cell not of them is beside (`Dither`):
		they come right after grass, so grass, or the faded terrain under them, shows through, as a pack
		drawn so would show. Sand stays a clear cut: its transitions (onto grass, a rim onto water that
		counts grass as sand) cover its every cell next to another, and one of them cannot know the cells
		the other faces. The terrains of cells (heath, rock, water) come after the faded ones.
	**/
	static final GROUND = ["grass", "snow", "dirt", "heath", "rock", "water", "sand", "dune", "mud"];

	static inline function dithered(t:Int):Bool
		return t == 1 || t == 2;

	/** A raised top's colour toward its rim where a lower cell is beside: the level below's terrain. **/
	static function fadeTo(t:Null<String>):Int {
		return switch t {
			case "heath": terrainColor("grass");
			case "rock": terrainColor("heath");
			default: -1;
		}
	}

	/**
		How far pixel (u, v) of cell (c, r) (0 to T - 1 from its top-left) is from a side whose cell beside
		`other` says looks otherwise, along the axes only (an autotile of 4 neighbours cannot see the
		diagonal one): 1 for the pixels along it, up to `Dither.REACH`; 0 for none that near.
	**/
	static function reachOf(T:Int, c:Int, r:Int, u:Int, v:Int, other:(Int, Int) -> Bool):Int {
		var best = 0;
		for (d in [[-1, 0, u + 1], [1, 0, T - u], [0, -1, v + 1], [0, 1, T - v]]) {
			final k = d[2];
			if (k <= Dither.REACH && (best == 0 || k < best) && other(c + d[0], r + d[1]))
				best = k;
		}
		return best;
	}

	/** Rows of terrain from rows of levels: each digit's terrain, anything else grass. **/
	static function byLevel(levels:Array<String>):Array<String> {
		return [for (r in levels) [for (i in 0...r.length) {
			final d = Std.parseInt(r.charAt(i));
			d == null ? "." : HEIGHT_CHARS[Std.int(Math.min(d, HEIGHT_CHARS.length - 1))];
		}].join("")];
	}

	static final TILESET = '
#gen tileset {
    tileSize: 16
    atlas: "genA"
    edge: genEdge
    edge heath: genEdgeHeath
    edge rock: genEdgeRock
    terrain grass { cells: "grass" }
    terrain snow { autotile: genSnow }
    terrain dirt { autotile: genDirt }
    terrain heath { cells: "heath" }
    terrain rock { cells: "rock" }
    terrain water { cells: "water" collide: full }
    terrain sand { autotile: genSand }
    terrain dune { autotile: genDune }
    terrain mud { autotile: genMud }
    terrain path { autotile: genPath over: true }
    transition grass, sand { autotile: genShore }
    transition water, sand { autotile: genRim ignore: grass }
    rise 1 { side: "r1side" left: "r1left" right: "r1right" single: "r1single" innerLeft: "r1inL" innerRight: "r1inR"
        singleInnerLeft: "r1sInL" singleInnerRight: "r1sInR" singleInner: "r1sIn" span: 1 collide: full }
    rise 2 { side: "r2side" left: "r2left" right: "r2right" single: "r2single" innerLeft: "r2inL" innerRight: "r2inR"
        singleInnerLeft: "r2sInL" singleInnerRight: "r2sInR" singleInner: "r2sIn" span: 2 collide: full }
    ramp stairs {
        piece: "st" left: "stL" right: "stR" single: "st1"
        top: "stTop" topLeft: "stTopL" topRight: "stTopR" topSingle: "st1Top"
        outerLeft: "ovOutL" outerRight: "ovOutR" topOuterLeft: "ovTopOutL" topOuterRight: "ovTopOutR"
        besideLeft: "ovBesL" besideRight: "ovBesR" topBesideLeft: "ovTopBesL" topBesideRight: "ovTopBesR"
    }
    cut slope { nw: "nw" ne: "ne" sw: "sw" se: "se" faceSW: "faceSW" faceSE: "faceSE" swJoin: "swJ" seJoin: "seJ" }
    cut gentle {
        nw: "nw2a", "nw2b"
        ne: "ne2a", "ne2b"
        sw: "sw2a", "sw2b"
        se: "se2a", "se2b"
        faceSW: "faceSW2a", "faceSW2b"
        faceSE: "faceSE2a", "faceSE2b"
        swJoin: "sw2aJ", "sw2bJ"
        seJoin: "se2aJ", "se2bJ"
    }
    bridge planks {
        ew: "pk" left: "pkL" right: "pkR" under: "pkU" underLeft: "pkUL" underRight: "pkUR"
        ns: "pkV" top: "pkT" bottom: "pkB" collide: none
    }
    bridge stone {
        ew: "sn" left: "snL" right: "snR" under: "snU" underLeft: "snUL" underRight: "snUR"
        ns: "snV" top: "snT" bottom: "snB" span: 1 collide: none
    }
    cell road { autotile: genRoad }
    platform canopy {
        edge: genCanopy
        rise 1 { side: "c1side" left: "c1left" right: "c1right" single: "c1single" innerLeft: "c1inL" innerRight: "c1inR"
            singleInnerLeft: "c1sInL" singleInnerRight: "c1sInR" singleInner: "c1sIn" span: 1 collide: full }
        rise 2 { side: "c2side" left: "c2left" right: "c2right" single: "c2single" innerLeft: "c2inL" innerRight: "c2inR"
            singleInnerLeft: "c2sInL" singleInnerRight: "c2sInR" singleInner: "c2sIn" span: 2 collide: full }
    }
    cell doorA { draw: side }
    cell doorB { draw: side }
    cell doorC { draw: side }
    cell duney { countsAs: dune }
    cell muddy { countsAs: mud }
    cell fence { autotile: genFence }
}
';

	/**
		A second tileset, made one with the first (`tileset: gen, gen2`): its ground over the first's,
		its cells from its own atlas; and the objects of several cells, from theirs.
	**/
	static final TILESET2 = '
#gen2 tileset {
    tileSize: 16
    atlas: "genB"
    terrain moss { autotile: genMoss }
    cell stump { draw: under collide: poly(4, 6, 12, 6, 12, 14, 4, 14) }
}
#genObjects tileset {
    tileSize: 16
    atlas: "genO"
    cell hut { size: 2, 2 draw: sorted offset: 0, -16 collide: full }
    cell hutB { size: 2, 2 anchor: 1, 0 draw: sorted offset: 0, -16 collide: full }
    cell log { size: 2, 1 draw: sorted offset: 0, -6 collide: full }
    cell pole { size: 1, 2 draw: sorted offset: 0, -28 collide: full }
}
';

	static var slots:Array<Slot> = [];
	static var atlasH = 0;

	static function dirs(mask:Int, names:Array<String>):String {
		final out = [for (b in 0...names.length) if (mask & (1 << b) != 0) names[b]];
		return out.length == 0 ? "none" : out.join(" ");
	}

	/** The terrains' autotiles, laid out after the named pieces: name, format, pieces, what they are. **/
	static final TERRAIN_AUTOTILES:Array<{name:String, format:String, count:Int, what:String, own:Null<String>}> = [
		{name: "genSand", format: "blob47", count: 47, what: "sand", own: "sand"},
		{name: "genSnow", format: "cross", count: 13, what: "snow", own: "snow"},
		{name: "genDirt", format: "corner", count: 16, what: "dirt", own: "dirt"},
		{name: "genPath", format: "corner", count: 16, what: "path (overlay)", own: "path"},
		// a hair above the ground, so their pieces show a line toward what is not them
		{name: "genDune", format: "blob47", count: 47, what: "dune (raised a hair)", own: "dune"},
		{name: "genMud", format: "corner", count: 16, what: "mud (raised a hair)", own: "mud"},
		// a transition is all the 3D shows where it is drawn: one drawn off its cells shows as a piece of two looks
		{name: "genShore", format: "blob47", count: 47, what: "grass onto sand (transition)", own: null},
		// a rim onto sand where it meets water, grass counting as sand (`ignore:`): its edge faces the water alone
		{name: "genRim", format: "blob47", count: 47, what: "water onto sand (transition, ignore: grass)", own: null},
		// of the second tileset (gen2), raised a hair
		{name: "genMoss", format: "corner", count: 16, what: "moss (second tileset, raised a hair)", own: "moss"},
	];

	/**
		Objects of several cells (`size:`), each a frame of `w` by `h` slots, standing on its footprint
		(`cells` wide, `deep` deep) and reaching up past it as high as it stands (`tall`, pixels): its
		box in the 3D, whose picture is the frame's whole rectangle, so a frame put anywhere else shows
		the ground there. `anchor` the cell its character is on, from the top-left (null: the bottom-left).
	**/
	static final OBJECTS:Array<{name:String, w:Int, h:Int, cells:Int, deep:Int, tall:Int, anchor:Null<Array<Int>>}> = [
		{name: "hut", w: 2, h: 3, cells: 2, deep: 2, tall: 16, anchor: null},
		{name: "hutB", w: 2, h: 3, cells: 2, deep: 2, tall: 16, anchor: [1, 0]},
		{name: "log", w: 2, h: 2, cells: 2, deep: 1, tall: 6, anchor: null},
		{name: "pole", w: 1, h: 4, cells: 1, deep: 2, tall: 28, anchor: null},
	];

	/** Where each of `OBJECTS` is in the atlas (pixels). **/
	static var objectAt:Array<{x:Int, y:Int}> = [];
	static var fenceRow = 0;
	/** The second tileset's own cell: in its atlas (`genB`) alone. **/
	static var stumpAt = {x: 0, y: 0};

	/** Each of `TERRAIN_AUTOTILES`' first row in the atlas. **/
	static var terrainRows:Array<Int> = [];
	static var canopyRow = 0;

	static function pieceLabel(format:String, i:Int):String {
		return switch format {
			case "blob47": "#" + i + " (same: " + dirs(bh.base.Autotile.getBlob47Mask(i), ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]) + ")";
			case "corner": "#" + i + " (filled: " + dirs(i, ["NW", "NE", "SW", "SE"]) + ")";
			default: "#" + i;
		}
	}

	/** Blob47 in rows 0-2, connect16 in row 3, the named pieces from row 4, then the terrains' autotiles, each from a row of its own. **/
	static function layout():Void {
		for (i in 0...47)
			slots.push({entry: null, frame: 0, frames: 1, x: (i % 16) * T, y: Std.int(i / 16) * T, w: T, h: T,
				label: "edge " + pieceLabel("blob47", i), layer: -1});
		for (i in 0...16)
			slots.push({entry: null, frame: 0, frames: 1, x: i * T, y: 3 * T, w: T, h: T, label: "road #" + i + " (joins " + dirs(i, ["N", "E", "S", "W"]) + ")", layer: -1});
		var k = 0;
		for (p in PIECES)
			for (f in 0...p.frames) {
				slots.push({entry: p.name, frame: f, frames: p.frames, x: (k % 16) * T, y: (4 + Std.int(k / 16)) * T, w: T, h: T,
					label: p.name + (p.frames > 1 ? " frame " + f : ""), layer: -1});
				k++;
			}
		var row = 4 + Std.int((k + 15) / 16);
		terrainRows = [];
		for (l in 0...TERRAIN_AUTOTILES.length) {
			final a = TERRAIN_AUTOTILES[l];
			terrainRows.push(row);
			for (i in 0...a.count)
				slots.push({entry: null, frame: 0, frames: 1, x: (i % 16) * T, y: (row + Std.int(i / 16)) * T, w: T, h: T,
					label: a.what + " " + pieceLabel(a.format, i), layer: l});
			row += Std.int((a.count + 15) / 16);
		}
		canopyRow = row;
		for (i in 0...47)
			slots.push({entry: null, frame: 0, frames: 1, x: (i % 16) * T, y: (row + Std.int(i / 16)) * T, w: T, h: T,
				label: "canopy " + pieceLabel("blob47", i), layer: -1});
		row += 3;
		heightEdgeRows = [];
		for (t in HEIGHT_EDGES) {
			heightEdgeRows.push(row);
			for (i in 0...47)
				slots.push({entry: null, frame: 0, frames: 1, x: (i % 16) * T, y: (row + Std.int(i / 16)) * T, w: T, h: T,
					label: t + " edge " + pieceLabel("blob47", i), layer: -1});
			row += 3;
		}
		fenceRow = row;
		for (i in 0...16)
			slots.push({entry: null, frame: 0, frames: 1, x: i * T, y: row * T, w: T, h: T, label: "fence #" + i + " (joins " + dirs(i, ["N", "E", "S", "W"]) + ")",
				layer: -1});
		row++;
		// the objects side by side, a slot each 16 x 16 of their frames (an ID colour holds a slot's u and v up to 15)
		objectAt = [];
		var x = 0, tallest = 0;
		for (o in OBJECTS) {
			objectAt.push({x: x * T, y: row * T});
			for (sy in 0...o.h)
				for (sx in 0...o.w)
					slots.push({entry: null, frame: 0, frames: 1, x: (x + sx) * T, y: (row + sy) * T, w: T, h: T, label: o.name + " (" + sx + ", " + sy + ")",
						layer: -1});
			x += o.w;
			tallest = Std.int(Math.max(tallest, o.h));
		}
		stumpAt = {x: x * T, y: row * T};
		slots.push({entry: null, frame: 0, frames: 1, x: x * T, y: row * T, w: T, h: T, label: "stump (second tileset)", layer: -1});
		row += tallest;
		atlasH = row * T;
	}

	static function genSource(file:String):String {
		final b = new StringBuf();
		b.add('#genA atlas2("gen/' + file + '") {\n');
		for (s in slots)
			if (s.entry != null)
				b.add("    " + s.entry + ": " + s.x + ", " + s.y + ", 16, 16" + (s.frames > 1 ? ", index: " + s.frame : "") + "\n");
		b.add("}\n");
		b.add('#genEdge autotile { format: blob47 tileSize: 16 file: "gen/' + file + '" region: [0, 0, 256, 48] }\n');
		b.add('#genRoad autotile { format: connect16 tileSize: 16 file: "gen/' + file + '" region: [0, 48, 256, 16] }\n');
		for (i in 0...TERRAIN_AUTOTILES.length) {
			final a = TERRAIN_AUTOTILES[i];
			final rows = Std.int((a.count + 15) / 16);
			b.add('#' + a.name + ' autotile { format: ' + a.format + ' tileSize: 16 file: "gen/' + file + '" region: [0, ' + terrainRows[i] * T
				+ ', 256, ' + rows * T + '] }\n');
		}
		b.add('#genCanopy autotile { format: blob47 tileSize: 16 file: "gen/' + file + '" region: [0, ' + canopyRow * T + ', 256, 48] }\n');
		for (i in 0...HEIGHT_EDGES.length) {
			final t = HEIGHT_EDGES[i];
			b.add('#genEdge' + t.charAt(0).toUpperCase() + t.substr(1) + ' autotile { format: blob47 tileSize: 16 file: "gen/' + file + '" region: [0, '
				+ heightEdgeRows[i] * T + ', 256, 48] }
');
		}
		b.add('#genFence autotile { format: connect16 tileSize: 16 file: "gen/' + file + '" region: [0, ' + fenceRow * T + ', 256, 16]\n    collide { '
			+ [for (i in 0...16) i + ": " + fenceShape(i)].join("  ") + ' }\n}\n');
		// the objects' frames, in an atlas of their own
		b.add('#genO atlas2("gen/' + file + '") {\n');
		for (i in 0...OBJECTS.length)
			b.add("    " + OBJECTS[i].name + ": " + objectAt[i].x + ", " + objectAt[i].y + ", " + OBJECTS[i].w * T + ", " + (OBJECTS[i].deep * T + OBJECTS[i].tall) + "\n");
		b.add("}\n");
		// the second tileset's atlas: the same picture under another name, with a frame the first's has not
		b.add('#genB atlas2("gen/' + file + '") {\n    stump: ' + stumpAt.x + ", " + stumpAt.y + ", 16, 16\n}\n");
		b.add(TILESET);
		b.add(TILESET2);
		return b.toString();
	}

	/** A slot's pixel's own colour in the ID atlas: the slot in the top 16 bits of the colour, v and u in the low byte's nibbles, opaque. **/
	static inline function idColor(s:Int, u:Int, v:Int):Int {
		return 0xFF000000 | (s << 8) | (v << 4) | u;
	}

	/** An ID colour's slot, v and u (`s << 16 | v << 8 | u`); -1 for none. **/
	static function decode(c:Int):Int {
		if ((c >>> 24) != 0xFF)
			return -1;
		final s = (c >> 8) & 0xFFFF;
		return s < slots.length ? (s << 16) | (((c >> 4) & 15) << 8) | (c & 15) : -1;
	}

	/** A piece drawn over another: its art only where the 3D differs from what is under it. **/
	static function isOverlay(s:Int):Bool {
		final e = slots[s].entry;
		return e != null && StringTools.startsWith(e, "ov");
	}

	// ======================= the cases =======================

	static function fill(w:Int, h:Int, c:String):Array<String> {
		return [for (_ in 0...h) StringTools.rpad("", c, w)];
	}

	static function put(rows:Array<String>, x:Int, y:Int, s:String):Void {
		final r = rows[y];
		rows[y] = r.substr(0, x) + s + r.substr(x + s.length);
	}

	/** Every 3 x 3 patch of two levels with its centre raised. **/
	static function raisedTwo(rowsPerLevel:Int):Array<Case> {
		final h = 1 + 3 + rowsPerLevel + 1;
		final cases = [];
		// neighbours: N, NE, E, SE, S, SW, W, NW
		final dx = [0, 1, 1, 1, 0, -1, -1, -1];
		final dy = [-1, -1, 0, 1, 1, 1, 0, -1];
		for (m in 0...256) {
			final patch = [[0, 0, 0], [0, 1, 0], [0, 0, 0]];
			for (b in 0...8)
				if (m & (1 << b) != 0)
					patch[1 + dy[b]][1 + dx[b]] = 1;
			cases.push(patchCase(patch, 5, h));
		}
		return cases;
	}

	/** A centre two levels up, each side 0, 1 or 2, each corner the lower of its two sides. **/
	static function raisedThree(rowsPerLevel:Int):Array<Case> {
		final h = 1 + 3 + 2 * rowsPerLevel + 1;
		final cases = [];
		for (n in 0...3)
			for (e in 0...3)
				for (s in 0...3)
					for (w in 0...3) {
						final patch = [
							[Std.int(Math.min(n, w)), n, Std.int(Math.min(n, e))],
							[w, 2, e],
							[Std.int(Math.min(s, w)), s, Std.int(Math.min(s, e))]
						];
						cases.push(patchCase(patch, 5, h));
					}
		return cases;
	}

	static function patchCase(patch:Array<Array<Int>>, w:Int, h:Int):Case {
		final rows = fill(w, h, "0");
		for (y in 0...3)
			put(rows, 1, 1 + y, patch[y].join(""));
		return {label: [for (r in patch) r.join("")].join(" "), levels: rows, patch: patch};
	}

	/** A plateau six wide with a flight of every width at every place along its foot. **/
	static function stairs(rowsPerLevel:Int):Array<Case> {
		final cases = [];
		final h = 1 + 3 + rowsPerLevel + 1;
		for (width in 1...7)
			for (start in 0...7 - width) {
				final rows = fill(8, h, "0");
				for (y in 1...4)
					put(rows, 1, y, "111111");
				put(rows, 1 + start, 4, StringTools.rpad("", "/", width));
				cases.push({label: "flight " + width + " wide at " + start, levels: rows});
			}
		return cases;
	}

	static function cutCase(label:String, rows:Array<String>):Case {
		final out = fill(14, 8, "0");
		for (i in 0...rows.length)
			put(out, 0, i, rows[i]);
		return {label: label, levels: out};
	}

	static function cuts():Array<Case> {
		final plateau = (tl:String, tr:String, bl:String, br:String) -> [
			"",
			"0" + tl + "1111" + tr,
			"0111111",
			"0111111",
			"0" + bl + "1111" + br,
		];
		return [
			cutCase("45° nw", plateau("/", "1", "1", "1")),
			cutCase("45° ne", plateau("1", "/", "1", "1")),
			cutCase("45° sw", plateau("1", "1", "/", "1")),
			cutCase("45° se", plateau("1", "1", "1", "/")),
			cutCase("45° all four", plateau("/", "/", "/", "/")),
			cutCase("2:1 nw", ["", "0L111110", "01111110", "01111110", "01111110"]),
			cutCase("2:1 ne", ["", "011111L0", "01111110", "01111110", "01111110"]),
			cutCase("2:1 sw", ["", "01111110", "01111110", "01111110", "0L111110"]),
			cutCase("2:1 se", ["", "01111110", "01111110", "01111110", "011111L0"]),
			cutCase("2:1 all four", ["", "0L1111L0", "01111110", "01111110", "0L1111L0"]),
			cutCase("45° staircase: a diamond", ["", "000//000", "00/11/00", "0/1111/0", "0/1111/0", "00/11/00", "000//000"]),
			cutCase("2:1 staircase", ["", "00000L11L00000", "000L111111L000", "0L1111111111L0", "0L1111111111L0"]),
			cutCase("45° staircase, west slope", ["", "0000/11", "000/111", "00/1111", "0/11111", "0/11111"]),
			cutCase("45° staircase, east slope", ["", "011/000", "0111/00", "01111/0", "011111/", "011111/"]),
		];
	}

	static function bridges():Array<Case> {
		final cases = [];
		for (kind in ["planks", "stone"]) {
			final mark = kind == "planks" ? "=" : "#";
			for (row in [2, 4])
				for (len in 1...5) {
					final levels = fill(14, 7, "0");
					final terrain = fill(14, 7, "~");
					for (y in 1...5) {
						put(levels, 1, y, "111");
						put(levels, 4 + len, y, "111");
						put(terrain, 1, y, "...");
						put(terrain, 4 + len, y, "...");
					}
					put(levels, 4, row, StringTools.rpad("", mark, len));
					cases.push({label: kind + ", " + len + " long, " + (row == 2 ? "middle row" : "plateaus' last row"), levels: levels, terrain: terrain});
				}
		}
		for (len in 1...4) {
			final levels = fill(14, 10, "0");
			final terrain = fill(14, 10, "~");
			for (y in [1, 2]) {
				put(levels, 2, y, "1111");
				put(terrain, 2, y, "....");
			}
			for (k in 0...len)
				put(levels, 3, 3 + k, "=");
			for (y in [3 + len, 4 + len]) {
				put(levels, 2, y, "1111");
				put(terrain, 2, y, "....");
			}
			cases.push({label: "planks north-south, " + len + " long", levels: levels, terrain: terrain});
		}
		return cases;
	}

	static function roads():Array<Case> {
		final cases = [];
		final names = ["N", "E", "S", "W"];
		final dx = [0, 1, 0, -1];
		final dy = [-1, 0, 1, 0];
		for (m in 0...16) {
			final r = fill(5, 5, " ");
			put(r, 2, 2, "r");
			var label = "";
			for (b in 0...4)
				if (m & (1 << b) != 0) {
					put(r, 2 + dx[b], 2 + dy[b], "r");
					label += names[b];
				}
			cases.push({label: label == "" ? "alone" : label, levels: fill(5, 5, "0"), roads: r});
		}
		return cases;
	}

	/** A canopy (a platform) for every patch of the raised cases: one level `c`, two `C`. **/
	static function platforms():Array<Case> {
		final out = [];
		for (c in raisedTwo(1).concat(raisedThree(1)))
			out.push({label: "canopy " + c.label, levels: [for (r in c.levels) StringTools.replace(StringTools.replace(r, "1", "c"), "2", "C")]});
		return out;
	}

	/**
		A door drawn in a side's place (`draw: side`) on each middle cell of a plateau's face, one level
		high (`doorA`) and two (`doorB` the upper row, `doorC` the lower), and on a step's faces. A door
		is one picture: on a run's end it could not show the end, so only the middles are checked.
	**/
	static function doors():Array<Case> {
		final cases = [];
		for (level in [1, 2])
			for (x in 2...7) {
				final levels = fill(9, 7, "0");
				final things = fill(9, 7, " ");
				for (y in 1...4)
					put(levels, 1, y, StringTools.rpad("", "" + level, 7));
				if (level == 1)
					put(things, x, 4, "A");
				else {
					put(things, x, 4, "B");
					put(things, x, 5, "C");
				}
				cases.push({label: "door at " + x + ", wall " + level + " high", levels: levels, things: things});
			}
		for (x in 3...6) {
			final levels = fill(9, 7, "0");
			final things = fill(9, 7, " ");
			for (y in 1...5)
				put(levels, 1, y, "1111111");
			for (y in 1...3)
				put(levels, 2, y, "22222");
			put(things, x, 3, "A");
			put(things, x + (x == 5 ? -3 : 1), 5, "A");
			cases.push({label: "doors on a step, at " + x, levels: levels, things: things});
		}
		return cases;
	}

	/**
		Every 3 x 3 patch of a raised terrain (`t`: dune, blob47, or mud, corner) on grass with its centre a
		grass cell that counts as it (`countsAs:`): the ground around runs into it as into a cell of it, with
		no line toward it. The cell is one picture for every patch, so its own pixels are not compared.
	**/
	static function countsAs(t:String, cell:String):Array<Case> {
		final out = [];
		for (c in terrainPatches(t)) {
			final terrain = c.terrain.copy();
			put(terrain, 2, 2, ".");
			final things = fill(5, 5, " ");
			put(things, 2, 2, cell);
			out.push({label: c.label, levels: c.levels, terrain: terrain, things: things});
		}
		return out;
	}

	/** Every 3 x 3 patch of a terrain (`t`) on grass with its centre `t`: the cells flat, levels 0. **/
	static function terrainPatches(t:String):Array<Case> {
		final cases = [];
		final dx = [0, 1, 1, 1, 0, -1, -1, -1];
		final dy = [-1, -1, 0, 1, 1, 1, 0, -1];
		final names = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"];
		for (m in 0...256) {
			final terrain = fill(5, 5, ".");
			put(terrain, 2, 2, t);
			for (b in 0...8)
				if (m & (1 << b) != 0)
					put(terrain, 2 + dx[b], 2 + dy[b], t);
			cases.push({label: dirs(m, names), levels: fill(5, 5, "0"), terrain: terrain});
		}
		return cases;
	}

	/** Every 2 x 2 of grass, sand (blob47), snow (cross) and dirt (corner) in the middle of grass. **/
	static function mixedCorners():Array<Case> {
		final kinds = [".", "s", "n", "d"];
		final cases = [];
		for (m in 0...256) {
			final terrain = fill(4, 4, ".");
			final cell = (k:Int) -> kinds[(m >> (k * 2)) & 3];
			put(terrain, 1, 1, cell(0) + cell(1));
			put(terrain, 1, 2, cell(2) + cell(3));
			cases.push({label: terrain[1].substr(1, 2) + " " + terrain[2].substr(1, 2), levels: fill(4, 4, "0"), terrain: terrain});
		}
		return cases;
	}

	/** Every 2 x 2 of a path (overlay, corner format) over grass, over grass and dirt side by side, and over water and grass. **/
	static function overlays():Array<Case> {
		final grounds = [
			{label: "on grass", rows: ["....", "....", "....", "...."]},
			{label: "on grass | dirt", rows: ["..dd", "..dd", "..dd", "..dd"]},
			{label: "on water / grass", rows: ["~~~~", "~~~~", "....", "...."]},
		];
		final cases = [];
		for (g in grounds)
			for (m in 1...16) {
				final terrain = g.rows.copy();
				for (k in 0...4)
					if (m & (1 << k) != 0) {
						final x = 1 + (k & 1), y = 1 + (k >> 1);
						final ground = terrain[y].charAt(x);
						put(terrain, x, y, ground == "d" ? "q" : ground == "~" ? "w" : "p");
					}
				cases.push({label: "path " + dirs(m, ["NW", "NE", "SW", "SE"]) + " " + g.label, levels: fill(4, 4, "0"), terrain: terrain});
			}
		return cases;
	}

	/**
		A sand cell with every set of its neighbours water, the others grass, then sand: the transition
		water, sand (`ignore: grass`) draws a rim on sand along the edges that face water alone, grass
		counting as sand.
	**/
	static function rims():Array<Case> {
		final cases = [];
		final dx = [0, 1, 1, 1, 0, -1, -1, -1];
		final dy = [-1, -1, 0, 1, 1, 1, 0, -1];
		final names = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"];
		for (others in [".", "s"])
			for (m in 0...256) {
				final terrain = fill(5, 5, ".");
				put(terrain, 2, 2, "s");
				for (b in 0...8)
					put(terrain, 2 + dx[b], 2 + dy[b], m & (1 << b) != 0 ? "~" : others);
				cases.push({label: "water " + dirs(m, names) + ", the rest " + (others == "." ? "grass" : "sand"), levels: fill(5, 5, "0"), terrain: terrain});
			}
		return cases;
	}

	/**
		A fence piece's shape (connect16 index: N 1, E 2, S 4, W 8) in the cell-sized square centred on
		its corner, as the 3D has it: the post 3 px square, each rail it joins 2 px thick to the square's
		edge (the next corner's piece has the rest).
	**/
	static function fenceShape(index:Int):String {
		final a = T / 2 - 1.5, b = T / 2 + 1.5, r0 = T / 2 - 1, r1 = T / 2 + 1;
		final p:Array<Float> = [a, a];
		if (index & 1 != 0)
			for (v in [r0, a, r0, 0, r1, 0, r1, a]) p.push(v);
		p.push(b);
		p.push(a);
		if (index & 2 != 0)
			for (v in [b, r0, T, r0, T, r1, b, r1]) p.push(v);
		p.push(b);
		p.push(b);
		if (index & 4 != 0)
			for (v in [r1, b, r1, T, r0, T, r0, b]) p.push(v);
		p.push(a);
		p.push(b);
		if (index & 8 != 0)
			for (v in [a, r1, 0, r1, 0, r0, a, r0]) p.push(v);
		return "poly(" + p.join(", ") + ")";
	}

	/** A fence's post on a corner with every set of its four neighbours, and some fences of several posts. **/
	static function fences():Array<Case> {
		final cases = [];
		final names = ["N", "E", "S", "W"];
		final dx = [0, 1, 0, -1];
		final dy = [-1, 0, 1, 0];
		for (m in 0...16) {
			final f = fill(5, 5, " ");
			put(f, 2, 2, "+");
			for (b in 0...4)
				if (m & (1 << b) != 0)
					put(f, 2 + dx[b], 2 + dy[b], "+");
			cases.push({label: "post joined " + dirs(m, names), levels: fill(4, 4, "0"), fences: f});
		}
		final shapes = [
			{label: "around a cell", rows: ["     ", " ++  ", " ++  ", "     ", "     "]},
			{label: "around four cells", rows: ["     ", " +++ ", " + + ", " +++ ", "     "]},
			{label: "a line", rows: ["     ", "     ", " +++ ", "     ", "     "]},
			{label: "a corner and a post alone", rows: ["     ", " ++  ", " +   ", "   + ", "     "]},
		];
		for (sh in shapes)
			cases.push({label: sh.label, levels: fill(4, 4, "0"), fences: sh.rows});
		return cases;
	}

	/** Each object of several cells on random flat grass and sand (8 each), and two of them one in front of the other. **/
	static function objects():Array<Case> {
		final cases:Array<Case> = [];
		final chars = ["H", "K", "G", "P"];
		var seed = 7;
		inline function next():Int {
			seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
			return seed >> 8;
		}
		for (i in 0...OBJECTS.length) {
			final o = OBJECTS[i];
			for (k in 0...8) {
				final terrain = fill(5, 6, ".");
				for (y in 0...6)
					for (x in 0...5) {
						final r = next() % 3;
						put(terrain, x, y, r == 1 ? "s" : ".");
					}
				final things = fill(5, 6, " ");
				// the footprint's top-left at (1, 2); the character on its anchor
				final ax = o.anchor == null ? 0 : o.anchor[0], ay = o.anchor == null ? o.deep - 1 : o.anchor[1];
				put(things, 1 + ax, 2 + ay, chars[i]);
				cases.push({label: o.name + ", ground " + k, levels: fill(5, 6, "0"), terrain: terrain, things: things});
			}
		}
		// a row between, so the solids do not touch (a frame cannot know what it touches), the pole tall
		// enough for its frame to cover the bottom of the one behind it: drawn after it, by its feet
		cases.push({label: "a pole in front of a hut, a row between", levels: fill(5, 6, "0"), things: ["     ", "     ", " H   ", "     ", "     ", "  P  "]});
		cases.push({label: "a pole in front of a log, a row between", levels: fill(5, 6, "0"), things: ["     ", "     ", " G   ", "     ", "     ", " P   "]});
		return cases;
	}

	/**
		Every 2 x 2 of grass, sand and moss (the second tileset's, raised a hair) in the middle of grass,
		a stump (the second tileset's cell, from its own atlas) on the corner.
	**/
	static function twoTilesets():Array<Case> {
		final kinds = [".", "s", "o"];
		final cases = [];
		for (m in 0...81) {
			final terrain = fill(4, 4, ".");
			final cell = (k:Int) -> kinds[Std.int(m / Std.int(Math.pow(3, k))) % 3];
			put(terrain, 1, 1, cell(0) + cell(1));
			put(terrain, 1, 2, cell(2) + cell(3));
			final things = fill(4, 4, " ");
			put(things, 0, 0, "S");
			cases.push({label: terrain[1].substr(1, 2) + " " + terrain[2].substr(1, 2), levels: fill(4, 4, "0"), terrain: terrain, things: things});
		}
		return cases;
	}

	static function terrainColor(t:Null<String>):Int {
		return switch t {
			case null: -1;
			case "grass": 0x6FA430;
			case "ground": 0x8FA45A;
			case "water": 0x3F6FC4;
			case "dirt": 0x8B5A2B;
			case "sand": 0xD8C27A;
			case "snow": 0xE8EEF4;
			case "heath": 0xB0A848;
			case "rock": 0x8E8E96;
			case "path": 0xB89A6A;
			case "dune": 0xC9A86A;
			case "mud": 0x6B4A30;
			case "moss": 0x4E7A3A;
			default: 0x999999;
		}
	}

	/** A colour as `Model3D` draws it on a line: half as bright. **/
	static function lineOf(c:Int):Int
		return 0xFF000000 | (Std.int(((c >> 16) & 255) * 0.5) << 16) | (Std.int(((c >> 8) & 255) * 0.5) << 8) | Std.int((c & 255) * 0.5);

	/** How high a raised terrain (dune, mud) stands: under a pixel, enough for a line where it meets the ground. **/
	static inline var MOUND = 0.3;

	static inline var WALL = 0xA07448;
	static inline var STAIRS = 0xBDB3A0;
	static inline var PLANKS = 0xB07E48;
	static inline var STONE_DECK = 0xAAAAAA;
	static inline var ROAD = 0x5A5A5A;
	static inline var CANOPY = 0x2F6B3A;
	static inline var BARK = 0x5A3C28;
	static inline var RIM = 0x7FB8C8;
	static inline var FENCE = 0x8A6A44;
	static inline var HUT = 0xB04A3A;
	static inline var HUT_WALL = 0xC8B490;
	static inline var STUMP = 0x7A5230;

	/** How wide a rim is (pixels), along a sand cell's edge that faces water. **/
	static inline var RIM_W = 4;

	static inline var DOOR = 0x4A2E18;

	/**
		A door on cell (c, r)'s south face when a door cell (`draw: side`) is marked on a row the face
		covers: a slab a tenth of a pixel in front of the wall (enough for its outline), half the cell wide,
		three quarters of the face high, standing on the ground in front. One door a face, however many
		of its rows are marked (`doorB` over `doorC`).
	**/
	static function door(m:Model, map:TileMap, c:Int, r:Int, L:Int, h:Int, face:Float):Void {
		final T = map.tileSize;
		final Lf = r + 1 < map.height ? map.levelAt(c, r + 1) : 0;
		if (Lf >= L)
			return;
		var marked = false;
		for (row in r + 1...r + 1 + (L - Lf) * h) {
			final t = row < map.height ? map.cellAt("things", c, row) : null;
			if (t == "doorA" || t == "doorB" || t == "doorC")
				marked = true;
		}
		if (!marked)
			return;
		final z0:Float = Lf * h * T, z1 = z0 + (L - Lf) * h * T * 0.75;
		final y = face + 0.1;
		m.wall(c * T + T / 4, y, (c + 1) * T - T / 4, y, z0, z1, (c + 0.5) * T, face - T, DOOR, 2);
	}

	/**
		A ground cell in 3D (its foot reaching down to `Yend` where a higher cell to the south hides the
		rest): each terrain a flat cut to its cells, an overlay's over its ground's, no line between them.
		As the engine draws them, in layers: the highest terrain at or under the cell's that does not fade
		(grass, water, sand) whole, then each faded one up to the cell's own, over every cell of it or after
		it, fading (nothing drawn: `Dither`) toward a cell before it; then the overlay, fading toward a cell
		without it. Each a hair above the last (too little for a line).
	**/
	static function ground(m:Model, map:TileMap, c:Int, r:Int, foot:Array<Float>, Z:Float, X0:Float, Y0:Float, Y1:Float, overlays:Array<String>):Void {
		final T = map.tileSize;
		final indexOf = (x:Int, y:Int) -> map.inside(x, y) ? Std.int(Math.max(0, GROUND.indexOf(map.drawnTerrainAt(x, y) ?? "grass"))) : 0;
		final g = indexOf(c, r);
		var b = g;
		while (b > 0 && dithered(b))
			b--;
		m.flat(foot, Z, terrainColor(GROUND[b]), GROUND[b] == "water" ? WATER : 1);
		final fade = (colour:Int, other:(Int, Int) -> Bool) -> (wx:Float, wy:Float) -> {
			if (wy >= Y1)
				return colour;
			final k = reachOf(T, c, r, Math.floor(wx - X0), Math.floor(wy - Y0), other);
			return k > 0 && Dither.other(Math.floor(wx), Math.floor(wy), k) ? -1 : colour;
		};
		for (t in b + 1...g + 1)
			m.flatPattern(foot, Z + 0.001 * t, terrainColor(GROUND[t]), 1, fade(terrainColor(GROUND[t]), (x, y) -> indexOf(x, y) < t));
		for (ov in overlays)
			m.flatPattern(foot, Z + 0.004, terrainColor(ov), 1, fade(terrainColor(ov), (x, y) -> !map.inside(x, y) || !map.overlaysAt(x, y).contains(ov)));
	}

	/** The 3D of a rectangle of cells, from what the map says of them; `levels` the report's level view (`Model.levelPrism`), never compared. **/
	static function model(map:TileMap, x0:Int, y0:Int, x1:Int, y1:Int, h:Int, roads:Bool, levels = false):Model {
		final m = new Model();
		final T = map.tileSize;
		for (r in y0...y1)
			for (c in x0...x1) {
				final L = map.levelAt(c, r);
				// each terrain a flat cut to its cells, an overlay's over its ground's: no line between them
				final overlays = map.overlaysAt(c, r);
				// a cell that counts as a terrain is seen as it
				final thing = map.cellAt("things", c, r);
				final counts = thing == "duney" ? "dune" : thing == "muddy" ? "mud" : null;
				final platform = map.platformAt(c, r) != null;
				final seen = counts ?? (overlays.length > 0 ? overlays[overlays.length - 1] : map.drawnTerrainAt(c, r));
				final top = platform ? CANOPY : terrainColor(seen);
				final X0:Float = c * T, X1:Float = (c + 1) * T;
				// a cell's top is seen at its own row: L levels up, it stands L * h rows further south
				final Y0:Float = (r + L * h) * T, Y1:Float = Y0 + T;
				if (L == 0 && (seen == "dune" || seen == "mud" || seen == "moss")) {
					m.flat([X0, Y0, X1, Y0, X1, Y1, X0, Y1], MOUND, top, 1);
					continue;
				}
				final Z:Float = L * h * T;
				// the feet on a side, each shaded: the level of the cell across it (in the cell itself, where a
				// cut lays the ground bare, the ground's); and on down a staircase a level a row, whose walls are
				// in this side's plane, its next drop's (the pieces of each drop end on their foot)
				final footOf = (mx:Float, my:Float, nx:Float, ny:Float) -> {
					final fc = Math.floor((mx + nx * 0.5) / T), fr = Math.floor((my + ny * 0.5 - Z) / T);
					if ((fc == c && fr == r) || !map.inside(fc, fr))
						return [0.0];
					final feet:Array<Float> = [];
					var row = fr, above = L;
					while (true) {
						final next = map.inside(fc, row) ? map.levelAt(fc, row) : 0;
						if (next >= above)
							break;
						feet.push(next * h * T);
						if ((above - next) * h != 1 || fc != c)
							break;
						above = next;
						row++;
					}
					return feet.length == 0 ? [0.0] : feet;
				};
				// what no cell shows (behind a higher cell to the south) filled at this cell's own height
				var Yend = Y1;
				if (r + 1 < y1) {
					final s:Float = (r + 1 + map.levelAt(c, r + 1) * h) * T;
					if (s > Yend)
						Yend = s;
				}
				// a flight of stairs hanging from this cell: the steps stand on its footprint
				final ramp = r + 1 < map.height ? map.rampAt(c, r + 1) : null;
				if (ramp != null && ramp.x == c && ramp.y == r + 1 && ramp.high == L) {
					final n = 4 * (ramp.high - ramp.low);
					final zl:Float = ramp.low * h * T;
					final dy = (Y1 - Y0) / n, dz = (Z - zl) / n;
					for (i in 0...n)
						m.box(X0, Y0, X1, Y1 - i * dy, 0, zl + (i + 1) * dz, STAIRS, STAIRS, 3);
					continue;
				}
				final cut = map.cutAt(c, r);
				if (cut != null && L > 0) {
					final left:Float = (c - cut.along) * T, right:Float = left + cut.run * T;
					var foot = [X0, Y0, X1, Y0, X1, Y1, X0, Y1];
					// The slant half a pixel toward the corner it cuts away, as pixel art draws it: through
					// the cell corners exactly, the line on the top's edge pixels put one pixel into the
					// plain cell inside each joint of a staircase, and a 45° slant ran through pixel centres.
					final s = 0.5;
					foot = switch cut.corner {
						case "nw": Model.clip(foot, left, Y1 - s, right, Y0 - s, right, Y1);
						case "ne": Model.clip(foot, left, Y0 - s, right, Y1 - s, left, Y1);
						case "sw": Model.clip(foot, left, Y0 + s, right, Y1 + s, right, Y0);
						default: Model.clip(foot, left, Y1 + s, right, Y0 + s, left, Y0);
					};
					// the ground the cut lays bare, at the foot of the slant
					if (top >= 0)
						m.flat([X0, r * T, X1, r * T, X1, Y1, X0, Y1], 0, top, 1);
					if (levels)
						m.levelPrism(foot, L, h * T, 1);
					else
						m.prism(foot, 0, Z, top < 0 ? 0x888888 : top, WALL, 1, h * T, footOf);
				} else if (top >= 0) {
					final foot = [X0, Y0, X1, Y0, X1, Yend, X0, Yend];
					if (L == 0)
						ground(m, map, c, r, foot, Z, X0, Y0, Y1, overlays);
					else if (levels)
						m.levelPrism(foot, L, h * T, 1);
					else {
						final at = m.faces.length;
						m.prism(foot, 0, Z, top, platform ? BARK : WALL, 1, h * T, footOf);
						// the top fades into the level below's terrain where a lower cell is beside (the map's
						// edge counted level 0), as its edge piece knows: a higher one is no rim
						final under = platform ? -1 : fadeTo(seen);
						if (under >= 0) {
							final lower = (x:Int, y:Int) -> !map.inside(x, y) || map.levelAt(x, y) < L;
							m.faces[at].pattern = (wx, wy) -> {
								if (wy >= Y1)
									return top;
								final u = Math.floor(wx - X0), v = Math.floor(wy - Y0);
								final k = reachOf(T, c, r, u, v, lower);
								return k > 0 && Dither.other(Math.floor(wx), Math.floor(wy), k) ? under : top;
							};
						}
					}
					if (!levels && L > 0)
						door(m, map, c, r, L, h, Yend);
				}
				final b = map.bridgeAt(c, r);
				if (b != null) {
					final zd:Float = b.deck * h * T, zg:Float = b.ground * h * T;
					final d0:Float = (r + b.deck * h) * T, d1 = d0 + T;
					final stone = b.name == "stone";
					final t = stone ? T * 0.35 : T * 0.2;
					final deck = stone ? STONE_DECK : PLANKS;
					m.box(X0, d0, X1, d1, zd - t, zd, deck, deck, 4);
					if (b.runs == "ew") {
						if (stone) {
							m.box(X0, d0, X0 + T * 0.18, d1, zg, zd - t, deck, deck, 4);
							m.box(X1 - T * 0.18, d0, X1, d1, zg, zd - t, deck, deck, 4);
							m.box(X0, d0, X1, d1, zd - t - T * 0.22, zd - t, deck, deck, 4);
						} else
							for (px in [X0 + T * 0.12, X1 - T * 0.24]) {
								m.box(px, d1 - T * 0.15, px + T * 0.12, d1, zg, zd - t, 0x6A4A2A, 0x6A4A2A, 4);
								m.box(px, d0, px + T * 0.12, d0 + T * 0.15, zg, zd - t, 0x6A4A2A, 0x6A4A2A, 4);
							}
					} else {
						final mid = (d0 + d1) / 2;
						m.box(X0, mid - T * 0.06, X0 + T * 0.12, mid + T * 0.06, zg, zd - t, 0x6A4A2A, 0x6A4A2A, 4);
						m.box(X1 - T * 0.12, mid - T * 0.06, X1, mid + T * 0.06, zg, zd - t, 0x6A4A2A, 0x6A4A2A, 4);
					}
				}
				// a rim on sand along each edge, and in each corner, that faces water: as wide on every cell
				if (seen == "sand" && L == 0) {
					final rw = RIM_W;
					final strips = [
						[0, -1, X0, Y0, X1, Y0 + rw], [1, 0, X1 - rw, Y0, X1, Y1], [0, 1, X0, Y1 - rw, X1, Y1], [-1, 0, X0, Y0, X0 + rw, Y1],
						[1, -1, X1 - rw, Y0, X1, Y0 + rw], [1, 1, X1 - rw, Y1 - rw, X1, Y1], [-1, 1, X0, Y1 - rw, X0 + rw, Y1], [-1, -1, X0, Y0, X0 + rw, Y0 + rw],
					];
					for (st in strips)
						if (map.drawnTerrainAt(c + Std.int(st[0]), r + Std.int(st[1])) == "water")
							m.flat([st[2], st[3], st[4], st[3], st[4], st[5], st[2], st[5]], Z + 0.01, RIM, 1);
				}
				// an object of several cells: a box on its footprint, once, as tall as its frame shows
				final o = map.objectAt("things", c, r);
				if (o != null && o.x == c && o.y == r)
					for (def in OBJECTS)
						if (def.name == o.name)
							m.box(o.x * T, o.y * T, (o.x + o.width) * T, (o.y + o.height) * T, 0, def.tall, HUT, HUT_WALL, 7);
				if (map.cellAt("things", c, r) == "stump")
					m.box(X0 + 4, Y0 + 6, X1 - 4, Y1 - 2, 0, 5, STUMP, STUMP, 7);
				if (roads && map.cellAt("roads", c, r) == "road") {
					final isRoad = (x, y) -> map.inside(x, y) && map.cellAt("roads", x, y) == "road";
					final cx = (X0 + X1) / 2, cy = (Y0 + Y1) / 2, hw = T * 0.22, zz = Z + 0.4;
					final rect = (a:Float, b:Float, c2:Float, d:Float) -> m.flat([a, b, c2, b, c2, d, a, d], zz, ROAD, 5);
					rect(cx - hw, cy - hw, cx + hw, cy + hw);
					if (isRoad(c, r - 1)) rect(cx - hw, Y0, cx + hw, cy - hw);
					if (isRoad(c, r + 1)) rect(cx - hw, cy + hw, cx + hw, Y1);
					if (isRoad(c - 1, r)) rect(X0, cy - hw, cx - hw, cy + hw);
					if (isRoad(c + 1, r)) rect(cx + hw, cy - hw, X1, cy + hw);
				}
			}
		// fences: a post on each corner with one, a rail along each edge between two
		for (y in y0...y1 + 1)
			for (x in x0...x1 + 1)
				if (map.cornerCellAt("fences", x, y) == "fence") {
					final X:Float = x * T, Y:Float = y * T;
					m.box(X - 1.5, Y - 1.5, X + 1.5, Y + 1.5, 0, 6, FENCE, FENCE, 6);
					if (x < x1 && map.cornerCellAt("fences", x + 1, y) == "fence")
						m.box(X + 1.5, Y - 1, X + T - 1.5, Y + 1, 3, 5, FENCE, FENCE, 6);
					if (y < y1 && map.cornerCellAt("fences", x, y + 1) == "fence")
						m.box(X - 1, Y + 1.5, X + 1, Y + T - 1.5, 3, 5, FENCE, FENCE, 6);
				}
		return m;
	}

	// ======================= running it =======================

	static function categories():Array<Category> {
		return [
			{
				id: "raised", title: "Raised: two levels", levelsLegend: null, defaultTerrain: ".", cases: raisedTwo(1), byLevel: true,
				about: "Every 3 x 3 patch with its centre raised one level (256); grass on the ground, heath one up."
			},
			{
				id: "raised3", title: "Raised: three levels", levelsLegend: null, defaultTerrain: ".", cases: raisedThree(1), byLevel: true,
				about: "A centre two levels up; each side 0, 1 or 2, each corner the lower of its two sides (81); grass on the ground, heath one up, rock two."
			},
			{
				id: "stairs", title: "Stairs", levelsLegend: '"/": ramp stairs', defaultTerrain: ".", cases: stairs(1),
				about: "A flight of every width (1 to 6) at every place along the foot of a plateau six wide (21)."
			},
			{
				id: "cuts", title: "Cut corners (45° and 2:1)", levelsLegend: '"/": cut slope, "L": cut gentle', defaultTerrain: ".", cases: cuts(),
				about: "Each corner cut at 45° and at 2:1, all four, and staircases of cuts that make one slant (14)."
			},
			{
				id: "bridges", title: "Bridges (planks and stone)", levelsLegend: '"=": bridge planks, "#": bridge stone', defaultTerrain: "~",
				cases: bridges(), about: "East-west bridges 1 to 4 long on a plateau's middle row and on its last row, planks and stone; planks north-south 1 to 3 long (19)."
			},
			{
				id: "roads", title: "Roads (connect16)", levelsLegend: null, defaultTerrain: ".", cases: roads(),
				about: "A road cell joined to every set of its four neighbours (16)."
			},
			{
				id: "dirt", title: "Terrain: dirt (corner format)", levelsLegend: null, defaultTerrain: ".", cases: terrainPatches("d"),
				about: "Every 3 x 3 patch of dirt on grass with its centre dirt; each terrain a flat cut to its cells (256)."
			},
			{
				id: "sand", title: "Terrain: sand (blob47) and its transition onto grass", levelsLegend: null, defaultTerrain: ".", cases: terrainPatches("s"),
				about: "Every 3 x 3 patch of sand on grass with its centre sand; the transition grass, sand drawn on its cells that meet grass (256)."
			},
			{
				id: "mixed", title: "Terrains meeting at a corner", levelsLegend: null, defaultTerrain: ".", cases: mixedCorners(),
				about: "Every 2 x 2 of grass, sand (blob47), snow (cross) and dirt (corner), each drawn over the ones before it (256)."
			},
			{
				id: "overlays", title: "An overlay (path, corner format)", levelsLegend: null, defaultTerrain: ".", cases: overlays(),
				about: "Every 2 x 2 of a path over grass, over grass and dirt, and over water and grass (45)."
			},
			{
				id: "platforms", title: "Platforms (a canopy)", levelsLegend: '"c": 1 canopy, "C": 2 canopy', defaultTerrain: ".", cases: platforms(),
				about: "A canopy with its own top (an edge autotile over all of it) and sides (its own rises) in every patch of the raised cases, one and two levels (337)."
			},
			{
				id: "doors", title: "Doors in a side's place (draw: side)", levelsLegend: null, defaultTerrain: ".", cases: doors(), byLevel: true,
				about: "A door on each middle cell of a plateau's face one and two levels high, and on a step's two faces (13); grass on the ground, heath one up, rock two."
			},
			{
				id: "dune", title: "Terrain: a dune (blob47, raised a hair)", levelsLegend: null, defaultTerrain: ".", cases: terrainPatches("u"),
				about: "Every 3 x 3 patch of dune on grass with its centre dune; it stands a hair above the grass, so its pieces show a line toward what is not dune (256)."
			},
			{
				id: "countsAsDune", title: "A cell that counts as a dune (countsAs:)", levelsLegend: null, defaultTerrain: ".", cases: countsAs("u", "U"),
				about: "The dune patches with their centre a grass cell that counts as dune: the dune around runs into it, no line toward it; the cell's own pixels are not compared (256)."
			},
			{
				id: "mud", title: "Terrain: mud (corner format, raised a hair)", levelsLegend: null, defaultTerrain: ".", cases: terrainPatches("m"),
				about: "Every 3 x 3 patch of mud on grass with its centre mud, a hair above the grass (256)."
			},
			{
				id: "countsAsMud", title: "A cell that counts as mud (countsAs:)", levelsLegend: null, defaultTerrain: ".", cases: countsAs("m", "M"),
				about: "The mud patches with their centre a grass cell that counts as mud; the cell's own pixels are not compared (256)."
			},
			{
				id: "rims", title: "A transition that ignores a terrain (ignore:)", levelsLegend: null, defaultTerrain: ".", cases: rims(),
				about: "A sand cell with every set of its neighbours water and the rest grass, then sand: the transition water, sand (ignore: grass) draws a rim along the edges that face water alone, grass counting as sand (512)."
			},
			{
				id: "fences", title: "Fences on the corners (a layer on: corners, connect16)", levelsLegend: null, defaultTerrain: ".", cases: fences(),
				about: "A post on a corner joined to every set of its four neighbours, fences around one cell and four, a line, a corner and a post alone: a post on each corner, a rail along each edge between two (20)."
			},
			{
				id: "objects", title: "Objects of several cells (size:, anchor:)", levelsLegend: null, defaultTerrain: ".", cases: objects(), tilesets: "gen, genObjects",
				about: "A hut 2 x 2 (its character bottom-left, and top-right with anchor: 1, 0), a log 2 x 1 and a tall pole 1 x 2 on random flat grass and sand, drawn among the actors, each frame as tall as its box shows and moved up by as much (offset: 0, -n), so one put elsewhere shows the ground; the pole in front of a hut and of a log, a row between, its frame over theirs (34)."
			},
			{
				id: "tilesets", title: "Two tilesets made one (tileset: gen, gen2)", levelsLegend: null, defaultTerrain: ".", cases: twoTilesets(), tilesets: "gen, gen2",
				about: "Every 2 x 2 of grass, sand and moss (the second tileset's ground, drawn over the first's, raised a hair) with a stump (the second tileset's cell, a frame its atlas alone has) (81)."
			},
		];
	}

	/** A category's map's rows, every case in its slot; a layer's rows null when no case has it. **/
	static function mapRows(cat:Category, slotW:Int, slotH:Int):{levels:Array<String>, terrain:Array<String>, roads:Null<Array<String>>, things:Null<Array<String>>,
			fences:Null<Array<String>>} {
		final n = cat.cases.length;
		final W = slotW * PER_ROW;
		final H = slotH * Std.int(Math.ceil(n / PER_ROW));
		final levels = fill(W, H, "0");
		final terrain = fill(W, H, cat.defaultTerrain);
		final roads = fill(W, H, " ");
		var hasRoads = false;
		final things = fill(W, H, " ");
		var hasThings = false;
		final fences = fill(W + 1, H + 1, " ");
		var hasFences = false;
		for (i in 0...n) {
			final c = cat.cases[i];
			final x0 = (i % PER_ROW) * slotW;
			final y0 = Std.int(i / PER_ROW) * slotH;
			for (y in 0...c.levels.length)
				put(levels, x0, y0 + y, c.levels[y]);
			if (c.terrain != null)
				for (y in 0...c.terrain.length)
					put(terrain, x0, y0 + y, c.terrain[y]);
			if (c.roads != null) {
				hasRoads = true;
				for (y in 0...c.roads.length)
					put(roads, x0, y0 + y, c.roads[y]);
			}
			if (c.things != null) {
				hasThings = true;
				for (y in 0...c.things.length)
					put(things, x0, y0 + y, c.things[y]);
			}
			if (c.fences != null) {
				hasFences = true;
				for (y in 0...c.fences.length)
					put(fences, x0, y0 + y, c.fences[y]);
			}
		}
		return {levels: levels, terrain: cat.byLevel == true ? byLevel(levels) : terrain, roads: hasRoads ? roads : null, things: hasThings ? things : null, fences: hasFences ? fences : null};
	}

	static function mapSource(cat:Category, name:String, slotW:Int, slotH:Int):String {
		final rows = mapRows(cat, slotW, slotH);
		final W = rows.levels[0].length, H = rows.levels.length;
		final levels = rows.levels, terrain = rows.terrain, roads = rows.roads, things = rows.things, fences = rows.fences;
		final hasRoads = roads != null, hasThings = things != null;
		final q = (a:Array<String>) -> [for (r in a) '"' + r + '"'].join(",\n        ");
		final tilesets = cat.tilesets ?? "gen";
		final second = tilesets.indexOf("gen2") >= 0, objects = tilesets.indexOf("genObjects") >= 0;
		var s = "#" + name + " tilemap {\n    tileset: " + tilesets + "\n    size: " + W + ", " + H + "\n";
		s += '    legend { ".": grass, "~": water, "s": sand, "n": snow, "d": dirt, "p": grass + path, "q": dirt + path, "w": water + path, "u": dune, "m": mud, "h": heath, "k": rock'
			+ (second ? ', "o": moss' : '') + ' }\n';
		s += "    terrain: [\n        " + q(terrain) + "\n    ]\n";
		if (cat.levelsLegend != null)
			s += "    levels {\n        legend { " + cat.levelsLegend + " }\n        rows: [\n        " + q(levels) + "\n        ]\n    }\n";
		else
			s += "    levels: [\n        " + q(levels) + "\n    ]\n";
		if (hasRoads)
			s += '    layer roads {\n        legend { "r": road }\n        rows: [\n        ' + q(roads) + "\n        ]\n    }\n";
		if (hasThings)
			s += '    layer things {\n        legend { "A": doorA, "B": doorB, "C": doorC, "U": duney, "M": muddy' + (second ? ', "S": stump' : '')
				+ (objects ? ', "H": hut, "K": hutB, "G": log, "P": pole' : '') + ' }\n        rows: [\n        ' + q(things) + "\n        ]\n    }\n";
		if (fences != null)
			s += '    layer fences {\n        on: corners\n        legend { "+": fence }\n        rows: [\n        ' + q(fences) + "\n        ]\n    }\n";
		s += "}\n";
		return s;
	}

	/** The kind of a flat no walker stands on (water). **/
	static inline var WATER = 8;

	#if sys
	static function buildMap(cat:Category, file:String, name:String, slotW:Int, slotH:Int):TileMap {
		final source = "version: 1.0\n" + genSource(file) + mapSource(cat, name, slotW, slotH);
		sys.io.File.saveContent(OUT + "/" + cat.id + ".manim", source);
		final loader = bh.test.TestResourceLoader.createLoader(false);
		final builder = MultiAnimBuilder.load(byte.ByteData.ofString(source), loader, cat.id + ".manim");
		return builder.buildTilemap(name);
	}

	/** The map as the engine draws it, one pixel a pixel: every chunk again, or with `whole` false only those a change made dirty (as a game's frame does). **/
	static function drawMap(map:TileMap, whole = true):hxd.Pixels {
		final scene = new h2d.Scene();
		scene.addChild(map);
		map.cullNone();
		if (whole)
			map.redraw();
		// a new scene counts its frames from 0 again: a map synced in the last one at the same frame
		// would be skipped (Object.sync), its dirty chunks never drawn
		@:privateAccess map.lastFrame = -1;
		scene.syncOnly(0);
		final tex = new h3d.mat.Texture(map.width * T, map.height * T, [Target]);
		tex.clear(0, 0);
		map.drawTo(tex);
		final px = tex.capturePixels();
		tex.dispose();
		px.convert(BGRA);
		map.remove();
		scene.dispose();
		return px;
	}

	/** The cases shown in the chunks and changes sections: the worst. **/
	static inline var SHOWN_REDRAWN = 24;

	/**
		Every category's map drawn again with the ID atlas, against it built fresh and drawn whole, case
		by case: in chunks of `MapEdits.CHUNK` cells (`chunks`), and in such chunks changed by the setters
		into a mix of each case with the next one (its levels where both are ground, its terrain, roads and
		things) and back, each time drawing only the chunks made dirty (`changes`): against the mix built
		fresh, then against the case.
	**/
	function redrawn(runs:Array<Run>, html:StringBuf, summary:StringBuf, results:Array<CheckResult>):Void {
		final names = ["chunks", "changes"];
		final cases = [0, 0], exact = [0, 0], px = [0, 0], bad = [0, 0];
		final shown:Array<Array<{html:String, bad:Int}>> = [[], []];
		var n = 0;
		for (r in runs) {
			final cat = r.cat;
			final rows = mapRows(cat, r.slotW, r.slotH);
			final mixedCat:Category = {
				id: cat.id + "-mix", title: cat.title, about: cat.about, levelsLegend: cat.levelsLegend, defaultTerrain: cat.defaultTerrain, tilesets: cat.tilesets,
				byLevel: cat.byLevel, cases: [for (i in 0...cat.cases.length) mixCase(cat.cases[i], cat.cases[(i + 1) % cat.cases.length], cat.defaultTerrain)],
			};
			final mixed = mapRows(mixedCat, r.slotW, r.slotH);
			final map = buildMap(cat, "ids.png", r.name, r.slotW, r.slotH);
			map.setChunkSize(MapEdits.CHUNK);
			final chunked = drawMap(map);
			// the mix built fresh, what the setters must draw: none when it does not build (a ramp left hanging)
			var freshMix:Null<hxd.Pixels> = null, mixTiles:Null<hxd.Pixels> = null;
			try {
				freshMix = drawMap(buildMap(mixedCat, "ids.png", r.name, r.slotW, r.slotH));
				mixTiles = drawMap(buildMap(mixedCat, "gen.png", r.name, r.slotW, r.slotH));
			} catch (e:Dynamic) {
				Tile3D.log("  changes " + cat.id + ": the mix does not build: " + Std.string(e));
			}
			var toMix:Null<hxd.Pixels> = null;
			try {
				MapEdits.levels(map, rows.levels, mixed.levels);
				MapEdits.terrain(map, rows.terrain, mixed.terrain);
				if (rows.roads != null)
					MapEdits.layer(map, "roads", rows.roads, mixed.roads);
				if (rows.things != null)
					MapEdits.layer(map, "things", rows.things, mixed.things);
				if (rows.fences != null)
					MapEdits.corners(map, "fences", rows.fences, mixed.fences);
				toMix = drawMap(map, false);
				MapEdits.levels(map, mixed.levels, rows.levels);
				MapEdits.terrain(map, mixed.terrain, rows.terrain);
				if (rows.roads != null)
					MapEdits.layer(map, "roads", mixed.roads, rows.roads);
				if (rows.things != null)
					MapEdits.layer(map, "things", mixed.things, rows.things);
				if (rows.fences != null)
					MapEdits.corners(map, "fences", mixed.fences, rows.fences);
			} catch (e:Dynamic) {
				Tile3D.log("  changes " + cat.id + ": could not change: " + Std.string(e));
			}
			final changed = drawMap(map, false);
			final tiles = drawMap(buildMap(cat, "gen.png", r.name, r.slotW, r.slotH));
			for (i in 0...cat.cases.length) {
				final x0 = (i % PER_ROW) * r.slotW * T, y0 = Std.int(i / PER_ROW) * r.slotH * T;
				final w = r.slotW * T, h = r.slotH * T;
				for (j in 0...2) {
					// changes: into the mix (as it is built fresh), then back (as the case is)
					final there = j == 0 || freshMix == null ? null : toMix == null ? {bad: w * h, diff: null} : MapEdits.compare(freshMix, toMix, x0, y0, w, h,
						mixTiles);
					final d = MapEdits.compare(r.ids, j == 0 ? chunked : changed, x0, y0, w, h, tiles);
					final intoMix = there != null && there.bad > 0 && there.diff != null;
					final caseBad = d.bad + (there == null ? 0 : there.bad);
					cases[j]++;
					px[j] += w * h * (there == null ? 1 : 2);
					bad[j] += caseBad;
					if (caseBad == 0) {
						exact[j]++;
						continue;
					}
					Tile3D.log("  " + names[j] + " " + cat.id + " #" + i + " (" + cat.cases[i].label + "): "
						+ (there == null ? "" : there.bad + " px into the mix, ") + d.bad + " px" + (there == null ? "" : " back"));
					final base = names[j] + "-" + n++;
					save((intoMix ? mixTiles : tiles).sub(x0, y0, w, h), base + "-tiles.png");
					save(intoMix ? there.diff : d.diff, base + "-diff.png");
					shown[j].push({
						bad: caseBad,
						html: '<div class="card flag"><div class="lab">' + esc(cat.title + ": " + cat.cases[i].label + (j == 0 ? "" : intoMix ? " (into the mix)" : " (back)"))
							+ '  <b>' + caseBad + ' px</b></div><div class="imgs">'
							+ '<figure><img src="' + base + '-tiles.png" width="' + w * 2 + '" height="' + h * 2 + '"><figcaption>built fresh (captured art)</figcaption></figure>'
							+ '<figure><img src="' + base + '-diff.png" width="' + w * 2 + '" height="' + h * 2 + '"><figcaption>different pixels</figcaption></figure></div></div>'
					});
				}
			}
		}
		final titles = ["Chunks: every case in chunks of " + MapEdits.CHUNK + " cells", "Changes: every case changed by the setters and back"];
		final abouts = [
			"Every category's map drawn with the ID atlas in chunks of " + MapEdits.CHUNK + " cells, against it drawn in one chunk, case by case.",
			"Every category's map, in chunks of " + MapEdits.CHUNK + " cells, changed by setLevel, setTerrain and setCell into a mix of each case with the next "
				+ "(its levels where both are ground, its terrain, roads and things) and back, drawing only the chunks made dirty each time: "
				+ "against the mix built fresh, then against the case (ID atlas). Magenta: pixels that differ.",
		];
		for (j in 0...2) {
			final pct = px[j] == 0 ? 100.0 : Math.floor(10000.0 * (px[j] - bad[j]) / px[j]) / 100;
			shown[j].sort((a, b) -> b.bad - a.bad);
			html.add('<section id="' + names[j] + '"><h2>' + esc(titles[j]) + '</h2><p>' + esc(abouts[j]) + ' <b>' + exact[j] + ' of ' + cases[j]
				+ ' cases exact; ' + pct + '% of pixels the same</b>.</p><div class="grid">');
			for (c in shown[j].slice(0, SHOWN_REDRAWN))
				html.add(c.html);
			html.add('</div></section>');
			summary.add('<li><a href="#' + names[j] + '">' + esc(titles[j]) + '</a>: ' + exact[j] + ' / ' + cases[j] + ' cases exact, ' + pct + '% of pixels</li>');
			results.push({grid: "square", category: names[j], exact: exact[j], cases: cases[j], pct: pct});
		}
	}

	// ======================= collision =======================

	/** How tall a walker is (pixels): a solid it would bump into (a rail, a stump, a stone bridge's girder) blocks it, one above that (a deck) does not. **/
	static inline var WALKER = 6;

	/** The levels a walker is asked about (bits of a mask). **/
	static inline var WALK_LEVELS = 4;

	/** A pixel not compared: stairs (a walker goes from one level to the other on them), or nothing there. **/
	static inline var NOT_COMPARED = 255;

	/** The categories whose cases the collision check reads: those where something stands up or water lies. **/
	static final COLLIDE_CATEGORIES = ["raised", "raised3", "stairs", "cuts", "bridges", "platforms", "doors", "rims", "fences", "objects", "tilesets"];

	/** Shown a category, the worst first. **/
	static inline var SHOWN_COLLIDE = 12;

	/**
		Where a walker can stand in the 3D, per pixel of the map: bit L when it can stand there L levels
		up. It stands on a level's top it sees there (`kind` 1 or 5 at that height, never water), the
		ground drawn without what stands among the actors (objects, fences, bridges), since a walker goes
		behind those; then their solids block the levels whose feet they reach to the walker's height, and
		a deck's top is stood on. The feet of a walker L levels up at pixel (x, y) are at world (x, y + L
		levels), as a cell L levels up is drawn. Stairs and pixels with nothing: `NOT_COMPARED`.
	**/
	static function walkable3D(m:Model, w:Int, h:Int):Array<Int> {
		final sortedKind = (k:Int) -> k == 4 || k == 6 || k == 7;
		final ground = new Model();
		ground.faces = [for (f in m.faces) if (!sortedKind(f.kind)) f];
		final ras = Raster.render(ground, new View(false, 1), w, h);
		final LT = T;
		final out = [for (_ in 0...w * h) 0];
		for (i in 0...w * h) {
			final fi = ras.faceAt[i];
			if (fi < 0) {
				out[i] = NOT_COMPARED;
				continue;
			}
			final f = ground.faces[fi];
			if (f.kind == 3) {
				out[i] = NOT_COMPARED;
				continue;
			}
			if (f.kind != 1 && f.kind != 5)
				continue;
			final z = f.pts[2];
			var flat = true;
			var k = 5;
			while (k < f.pts.length) {
				if (Math.abs(f.pts[k] - z) > 1e-6)
					flat = false;
				k += 3;
			}
			final L = Math.round(z / LT);
			if (flat && Math.abs(z - L * LT) < 1 && L < WALK_LEVELS)
				out[i] |= 1 << L;
		}
		// what stands among the actors: per level, the pixels of its footprint (moved up as the level is drawn)
		final blocked = [for (_ in 0...w * h) 0];
		final deck = [for (_ in 0...w * h) 0];
		for (s in m.solids) {
			if (!sortedKind(s.kind))
				continue;
			var fx0 = 1e18, fy0 = 1e18, fx1 = -1e18, fy1 = -1e18;
			var k = 0;
			while (k < s.foot.length) {
				fx0 = Math.min(fx0, s.foot[k]);
				fx1 = Math.max(fx1, s.foot[k]);
				fy0 = Math.min(fy0, s.foot[k + 1]);
				fy1 = Math.max(fy1, s.foot[k + 1]);
				k += 2;
			}
			for (L in 0...WALK_LEVELS) {
				final feet:Float = L * LT;
				final top = s.kind == 4 && Math.abs(s.z1 - feet) < 0.5;
				final bumps = s.z0 < feet + WALKER && s.z1 > feet + 0.01;
				if (!top && !bumps)
					continue;
				for (y in Std.int(Math.max(0, Math.floor(fy0 - feet)))...Std.int(Math.min(h, Math.ceil(fy1 - feet))))
					for (x in Std.int(Math.max(0, Math.floor(fx0)))...Std.int(Math.min(w, Math.ceil(fx1))))
						if (insidePoly(s.foot, x + 0.5, y + 0.5 + feet)) {
							if (top)
								deck[y * w + x] |= 1 << L;
							else
								blocked[y * w + x] |= 1 << L;
						}
			}
		}
		for (i in 0...w * h)
			if (out[i] != NOT_COMPARED)
				out[i] = (out[i] | deck[i]) & ~blocked[i];
		return out;
	}

	static function insidePoly(p:Array<Float>, x:Float, y:Float):Bool {
		var inside = false;
		final n = p.length >> 1;
		var j = n - 1;
		for (i in 0...n) {
			final xi = p[i * 2], yi = p[i * 2 + 1], xj = p[j * 2], yj = p[j * 2 + 1];
			if ((yi > y) != (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi)
				inside = !inside;
			j = i;
		}
		return inside;
	}

	/**
		Where the engine lets a walker stand, per pixel: bit L where the point is at level L
		(`levelAtPoint`: in a cut's triangle the level below) or its cell's bridge's deck is, and
		`solidAt` there, for that level, says no.
	**/
	static function walkableEngine(map:TileMap, w:Int, h:Int):Array<Int> {
		final out = [for (_ in 0...w * h) 0];
		for (cy in 0...map.height)
			for (cx in 0...map.width) {
				final b = map.bridgeAt(cx, cy);
				for (v in 0...T)
					for (u in 0...T) {
						final x = cx * T + u, y = cy * T + v;
						final level = map.levelAtPoint(x + 0.5, y + 0.5);
						for (L in 0...WALK_LEVELS) {
							if (level != L && (b == null || b.deck != L))
								continue;
							if (!map.solidAt(x + 0.5, y + 0.5, L))
								out[y * w + x] |= 1 << L;
						}
					}
			}
		return out;
	}

	static function walkColour(mask:Int):Int {
		if (mask == NOT_COMPARED)
			return 0xFF5A5A5A;
		return switch mask {
			case 0: 0xFF202020;
			case 1: 0xFF4CA050;
			case 2: 0xFFD0B030;
			case 4: 0xFF4070D0;
			case 8: 0xFFA050C0;
			default: 0xFF30C0C0;
		};
	}

	/**
		Collision against the 3D: in the categories where something stands up or water lies, where a walker
		can stand at each level as the engine says (`levelAt`, `bridgeAt`, `solidAt` with the tileset's
		`collide:`) against the 3D (`walkable3D`), pixel by pixel.
	**/
	function collision(runs:Array<Run>, html:StringBuf, summary:StringBuf, results:Array<CheckResult>):Void {
		final legend = '<span style="color:#4CA050">ground</span>, <span style="color:#D0B030">one up</span>, <span style="color:#4070D0">two up</span>, '
			+ '<span style="color:#30C0C0">two levels (a deck over ground)</span>, <span style="color:#888">dark: none; grey: not compared (stairs)</span>';
		for (r in runs) {
			if (!COLLIDE_CATEGORIES.contains(r.cat.id))
				continue;
			final cat = r.cat;
			final W = r.map.width * T, H = r.map.height * T;
			final want = walkable3D(model(r.map, 0, 0, r.map.width, r.map.height, 1, false), W, H);
			final got = walkableEngine(r.map, W, H);
			final id = "collide-" + cat.id;
			var exact = 0, compared = 0, bad = 0;
			final cards:Array<{html:String, bad:Int}> = [];
			for (i in 0...cat.cases.length) {
				final x0 = (i % PER_ROW) * r.slotW * T, y0 = Std.int(i / PER_ROW) * r.slotH * T;
				final w = r.slotW * T, h = r.slotH * T;
				var caseBad = 0;
				for (y in y0...y0 + h)
					for (x in x0...x0 + w) {
						final a = want[y * W + x];
						if (a == NOT_COMPARED)
							continue;
						compared++;
						if (a != got[y * W + x])
							caseBad++;
					}
				bad += caseBad;
				if (caseBad == 0) {
					exact++;
					continue;
				}
				cards.push({bad: caseBad, html: Std.string(i)});
			}
			cards.sort((a, b) -> b.bad - a.bad);
			final shown = new StringBuf();
			for (c in cards.slice(0, SHOWN_COLLIDE)) {
				final i = Std.parseInt(c.html);
				final x0 = (i % PER_ROW) * r.slotW * T, y0 = Std.int(i / PER_ROW) * r.slotH * T;
				final w = r.slotW * T, h = r.slotH * T;
				final pe = hxd.Pixels.alloc(w, h, BGRA), p3 = hxd.Pixels.alloc(w, h, BGRA), pd = hxd.Pixels.alloc(w, h, BGRA);
				for (y in 0...h)
					for (x in 0...w) {
						final a = want[(y0 + y) * W + x0 + x], b = got[(y0 + y) * W + x0 + x];
						p3.setPixel(x, y, walkColour(a));
						pe.setPixel(x, y, walkColour(a == NOT_COMPARED ? NOT_COMPARED : b));
						if (a == NOT_COMPARED || a == b) {
							final f = r.front.getPixel(x0 + x, y0 + y);
							final l = Std.int((((f >> 16) & 255) * 3 + ((f >> 8) & 255) * 6 + (f & 255)) / 10 * 0.4);
							pd.setPixel(x, y, 0xFF000000 | (l << 16) | (l << 8) | l);
						} else
							pd.setPixel(x, y, 0xFFFF00FF);
					}
				final base = id + "-" + i;
				save(r.front.sub(x0, y0, w, h), base + "-flat.png");
				save(pe, base + "-engine.png");
				save(p3, base + "-3d.png");
				save(pd, base + "-diff.png");
				final dw = w * 2, dh = h * 2;
				shown.add('<div class="card flag"><div class="lab">' + esc(cat.cases[i].label) + '  <b>' + c.bad + ' px</b></div><div class="imgs">'
					+ '<figure><img src="' + base + '-flat.png" width="' + dw + '" height="' + dh + '"><figcaption>3D</figcaption></figure>'
					+ '<figure><img src="' + base + '-engine.png" width="' + dw + '" height="' + dh + '"><figcaption>walkable: engine</figcaption></figure>'
					+ '<figure><img src="' + base + '-3d.png" width="' + dw + '" height="' + dh + '"><figcaption>walkable: 3D</figcaption></figure>'
					+ '<figure><img src="' + base + '-diff.png" width="' + dw + '" height="' + dh + '"><figcaption>different pixels</figcaption></figure></div></div>');
				Tile3D.log("  " + id + " #" + i + " (" + cat.cases[i].label + "): " + c.bad + " px");
			}
			final pct = compared == 0 ? 100.0 : Math.floor(10000.0 * (compared - bad) / compared) / 100;
			final title = "Collision: " + cat.title;
			html.add('<section id="' + id + '"><h2>' + esc(title) + '</h2><p>Where a walker can stand at each level, as the engine says (its cell\'s level or a bridge\'s deck, and '
				+ 'solidAt for that level, from the tileset\'s collide:) against the 3D (a top at that height, not water, less what stands among the actors there: '
				+ 'a walker ' + WALKER + ' px tall). ' + legend + '. <b>' + exact + ' of ' + cat.cases.length + ' cases exact; ' + pct
				+ '% of pixels the same</b>.</p><div class="grid">' + shown.toString() + '</div></section>');
			summary.add('<li><a href="#' + id + '">' + esc(title) + '</a>: ' + exact + ' / ' + cat.cases.length + ' cases exact, ' + pct + '% of pixels</li>');
			results.push({grid: "square", category: id, exact: exact, cases: cat.cases.length, pct: pct});
		}
	}

	/** A case with another's rows where they can be set: its levels where both are ground (digits), its terrain, roads and things. **/
	static function mixCase(c:Case, o:Case, defaultTerrain:String):Case {
		final w = c.levels[0].length, h = c.levels.length;
		final fit = (rows:Null<Array<String>>, blank:String) -> {
			final out = fill(w, h, blank);
			if (rows != null)
				for (y in 0...Std.int(Math.min(h, rows.length)))
					put(out, 0, y, rows[y].substr(0, w));
			out;
		};
		return {
			label: c.label,
			levels: MapEdits.mix(c.levels, fit(o.levels, "0"), MapEdits.isDigit),
			terrain: fit(o.terrain, defaultTerrain),
			roads: c.roads == null && o.roads == null ? null : fit(o.roads, " "),
			things: c.things == null && o.things == null ? null : fit(o.things, " "),
			fences: c.fences == null && o.fences == null ? null : [for (y in 0...h + 1) y < (o.fences ?? []).length ? StringTools.rpad(o.fences[y].substr(0, w + 1), " ", w + 1) : StringTools.rpad("", " ", w + 1)],
		};
	}

	static function save(px:hxd.Pixels, file:String):Void {
		sys.io.File.saveBytes(OUT + "/" + file, px.toPNG());
	}

	static function esc(s:String):String {
		return StringTools.htmlEscape(s, true);
	}

	static function caseAt(r:Run, cx:Int, cy:Int):String {
		final i = Std.int(cy / r.slotH) * r.perRow + Std.int(cx / r.slotW);
		final label = i < r.cat.cases.length ? r.cat.cases[i].label : "(no case)";
		return r.cat.id + ' "' + label + '" cell ' + (cx % r.slotW) + "," + (cy % r.slotH);
	}

	static function blit(dst:hxd.Pixels, src:hxd.Pixels, x0:Int, y0:Int):Void {
		for (y in 0...src.height)
			for (x in 0...src.width)
				dst.setPixel(x0 + x, y0 + y, src.getPixel(x, y));
	}

	static function scaled(src:hxd.Pixels, k:Int):hxd.Pixels {
		final out = hxd.Pixels.alloc(src.width * k, src.height * k, BGRA);
		for (y in 0...out.height)
			for (x in 0...out.width)
				out.setPixel(x, y, src.getPixel(Std.int(x / k), Std.int(y / k)));
		return out;
	}

	function check(results:Array<CheckResult>):Void {
		sys.FileSystem.createDirectory(OUT);
		sys.FileSystem.createDirectory(RES + "/gen");
		layout();
		Tile3D.log(slots.length + " slots, atlas 256 x " + atlasH);

		// ---- pass 1: every pixel of every slot its own colour (slot, u, v) ----
		// ids.png: every slot; idsBase.png: the overlays left out, so what is under them shows
		final ids = hxd.Pixels.alloc(256, atlasH, BGRA);
		final idsBase = hxd.Pixels.alloc(256, atlasH, BGRA);
		for (y in 0...atlasH)
			for (x in 0...256) {
				ids.setPixel(x, y, 0);
				idsBase.setPixel(x, y, 0);
			}
		for (i in 0...slots.length)
			for (y in 0...slots[i].h)
				for (x in 0...slots[i].w) {
					ids.setPixel(slots[i].x + x, slots[i].y + y, idColor(i, x, y));
					if (!isOverlay(i) && slots[i].layer < 0)
						idsBase.setPixel(slots[i].x + x, slots[i].y + y, idColor(i, x, y));
				}
		sys.io.File.saveBytes(RES + "/gen/ids.png", ids.toPNG());
		sys.io.File.saveBytes(RES + "/gen/idsBase.png", idsBase.toPNG());

		// votes[slot][v * 256 + u]: 3D colour -> how many pixels
		final votes:Array<Map<Int, Map<Int, Int>>> = [for (_ in slots) new Map()];
		inline function vote(s:Int, uv:Int, colour:Int) {
			var m = votes[s].get(uv);
			if (m == null) {
				m = new Map();
				votes[s].set(uv, m);
			}
			m.set(colour, (m.exists(colour) ? m.get(colour) : 0) + 1);
		}
		// an overlay's pixels, resolved once the pieces under them are: slot, uv, the code under, the 3D
		final pending:Array<Int> = [];
		// cells one overlay covers whole, for its looks: the 3D and the codes under it
		final overlayCells:Array<{s:Int, where:String, front:hxd.Pixels, under:Array<Int>}> = [];
		final looks:Array<Map<String, Look>> = [for (_ in slots) new Map()];
		final lookOrder:Array<Array<String>> = [for (_ in slots) []];
		final mixed:Array<String> = [];
		final runs:Array<Run> = [];
		final failed:Array<{cat:Category, error:String}> = [];
		function addLook(s:Int, crop:hxd.Pixels, where:String) {
			final key = haxe.crypto.Md5.make(crop.bytes).toHex();

			var look = looks[s].get(key);
			if (look == null) {
				look = {key: key, px: crop, count: 0, where: []};
				looks[s].set(key, look);
				lookOrder[s].push(key);
			}
			look.count++;
			if (look.where.length < 6)
				look.where.push(where);
		}
		for (cat in categories()) {
			var slotW = 0, slotH = 0;
			for (c in cat.cases) {
				slotW = Std.int(Math.max(slotW, c.levels[0].length));
				slotH = Std.int(Math.max(slotH, c.levels.length));
			}
			final name = "cases_" + cat.id;
			var map:TileMap;
			var idA:hxd.Pixels;
			var idB:hxd.Pixels;
			try {
				map = buildMap(cat, "ids.png", name, slotW, slotH);
				idA = drawMap(map);
				idB = drawMap(buildMap(cat, "idsBase.png", name, slotW, slotH));
			} catch (e:Dynamic) {
				Tile3D.log("  " + cat.id + " FAILED: " + Std.string(e));
				failed.push({cat: cat, error: Std.string(e)});
				continue;
			}
			// the 3D of the whole map, as the tiles look at it, one world pixel a pixel
			final m = model(map, 0, 0, map.width, map.height, 1, cat.id == "roads");
			final view = new View(false, 1);
			final front = Raster.render(m, view, map.width * T, map.height * T).toPixels();
			final r:Run = {cat: cat, name: name, slotW: slotW, slotH: slotH, perRow: PER_ROW, map: map, front: front, ids: idA};
			runs.push(r);
			for (py in 0...front.height)
				for (px in 0...front.width) {
					final f = front.getPixel(px, py);
					final b = decode(idB.getPixel(px, py));
					final a = decode(idA.getPixel(px, py));
					// under an overlay or a terrain's piece the 3D is theirs, not the piece's
					if (b >= 0 && !(a >= 0 && (isOverlay(a >> 16) || slots[a >> 16].layer >= 0)))
						vote(b >> 16, b & 0xFFFF, f);
					// a terrain's piece where it is the top one drawn: the terrain's own colour where the
					// 3D has it, else none (what is under it shows); a transition's whatever the 3D has.
					// Where another terrain is drawn over it, that one's pixel says what shows.
					if (a >= 0 && slots[a >> 16].layer >= 0) {
						final own = TERRAIN_AUTOTILES[slots[a >> 16].layer].own;
						vote(a >> 16, a & 0xFFFF, own == null || f == (0xFF000000 | terrainColor(own)) || f == lineOf(terrainColor(own)) ? f : 0);
					}
					if (a >= 0 && isOverlay(a >> 16)) {
						pending.push(a);
						pending.push(b);
						pending.push(f);
					}
				}
			// the looks of cells one piece covers whole, aligned, for the report
			var cells = 0;
			// a fence's post stands on a corner and an object's frame reaches past its cell: their cells
			// show several pieces by design, not as a sign of a wrong choice
			final straddles = cat.id == "fences" || cat.id == "objects";
			for (cy in 0...map.height)
				for (cx in 0...map.width) {
					final a0 = decode(idA.getPixel(cx * T, cy * T));
					final b0 = decode(idB.getPixel(cx * T, cy * T));
					var aWhole = a0 >= 0, bWhole = b0 >= 0;
					for (y in 0...T)
						for (x in 0...T) {
							final a = decode(idA.getPixel(cx * T + x, cy * T + y));
							final b = decode(idB.getPixel(cx * T + x, cy * T + y));
							if (a < 0 || a >> 16 != a0 >> 16 || a & 0xFFFF != (y << 8 | x) + (a0 & 0xFFFF))
								aWhole = false;
							if (b < 0 || b >> 16 != b0 >> 16 || b & 0xFFFF != (y << 8 | x) + (b0 & 0xFFFF))
								bWhole = false;
						}
					final crop = front.sub(cx * T, cy * T, T, T);
					var covered = false;
					for (y in 0...T)
						for (x in 0...T) {
							final a = decode(idA.getPixel(cx * T + x, cy * T + y));
							if (a >= 0 && isOverlay(a >> 16))
								covered = true;
						}
					if (bWhole && !covered) {
						cells++;
						addLook(b0 >> 16, crop, caseAt(r, cx, cy));
					} else if (!bWhole && b0 >= 0 && !straddles)
						mixed.push(caseAt(r, cx, cy));
					if (aWhole && isOverlay(a0 >> 16))
						overlayCells.push({s: a0 >> 16, where: caseAt(r, cx, cy), front: crop,
							under: [for (y in 0...T) for (x in 0...T) decode(idB.getPixel(cx * T + x, cy * T + y))]});
				}
			Tile3D.log("  " + cat.id + ": " + cells + " whole cells read, " + Std.int(pending.length / 3) + " overlay pixels so far");
		}

		// ---- the atlas: each pixel of a piece the 3D colour it has most often ----
		final gen = hxd.Pixels.alloc(256, atlasH, BGRA);
		for (y in 0...atlasH)
			for (x in 0...256)
				gen.setPixel(x, y, ((x >> 2) + (y >> 2)) % 2 == 0 ? 0xFFFF00FF : 0xFF600060);
		final split = [for (_ in slots) 0];
		inline function best(m:Map<Int, Int>):Int {
			var bc = 0, bn = -1;
			for (c => n in m)
				if (n > bn) {
					bn = n;
					bc = c;
				}
			return bc;
		}
		for (i in 0...slots.length)
			if (!isOverlay(i))
				for (uv => m in votes[i]) {
					gen.setPixel(slots[i].x + (uv & 0xFF), slots[i].y + (uv >> 8), best(m));
					if (Lambda.count(m) > 1)
						split[i]++;
				}
		// an overlay: transparent where the 3D is what the piece under it has, else the 3D
		inline function underColour(code:Int):Int {
			return code < 0 ? -1 : gen.getPixel(slots[code >> 16].x + (code & 0xFF), slots[code >> 16].y + ((code >> 8) & 0xFF));
		}
		var k = 0;
		while (k < pending.length) {
			final a = pending[k], b = pending[k + 1], f = pending[k + 2];
			k += 3;
			vote(a >> 16, a & 0xFFFF, underColour(b) == f ? 0 : f);
		}
		for (i in 0...slots.length)
			if (isOverlay(i)) {
				for (y in 0...slots[i].h)
					for (x in 0...slots[i].w)
						gen.setPixel(slots[i].x + x, slots[i].y + y, 0);
				for (uv => m in votes[i]) {
					gen.setPixel(slots[i].x + (uv & 0xFF), slots[i].y + (uv >> 8), best(m));
					if (Lambda.count(m) > 1)
						split[i]++;
				}
			}
		for (oc in overlayCells) {
			final px = hxd.Pixels.alloc(T, T, BGRA);
			for (y in 0...T)
				for (x in 0...T) {
					final f = oc.front.getPixel(x, y);
					px.setPixel(x, y, underColour(oc.under[y * T + x]) == f ? 0 : f);
				}
			addLook(oc.s, px, oc.where);
		}
		sys.io.File.saveBytes(RES + "/gen/gen.png", gen.toPNG());
		save(scaled(Tile3D.atlasPicture(gen,[for (i in 0...slots.length) {x: slots[i].x, y: slots[i].y, w: slots[i].w, h: slots[i].h, seen: votes[i].iterator().hasNext(), mask: null}]), 3),
			"atlas.png");

		// ---- pass 2: the captured tiles, drawn by the engine, against the 3D ----
		final html = new StringBuf();
		final summary = new StringBuf();
		var allPx = 0, allBad = 0;
		for (r in runs) {
			final cat = r.cat;
			final map2 = buildMap(cat, "gen.png", r.name, r.slotW, r.slotH);
			final tiles = drawMap(map2);
			final cards:Array<{html:String, bad:Int}> = [];
			final exactCards = new StringBuf();
			var catBad = 0, catPx = 0, exact = 0;
			for (i in 0...cat.cases.length) {
				final cs = cat.cases[i];
				final sx = (i % PER_ROW) * r.slotW, sy = Std.int(i / PER_ROW) * r.slotH;
				final w = r.slotW * T, h = r.slotH * T;
				final tCrop = tiles.sub(sx * T, sy * T, w, h);
				final fCrop = r.front.sub(sx * T, sy * T, w, h);
				final diff = hxd.Pixels.alloc(w, h, BGRA);
				var bad = 0;
				final badCells = new Map<String, Bool>();
				for (y in 0...h)
					for (x in 0...w) {
						final a = tCrop.getPixel(x, y), b = fCrop.getPixel(x, y);
						final thing = cs.things == null ? null : map2.cellAt("things", sx + Std.int(x / T), sy + Std.int(y / T));
						if (a == b || thing == "duney" || thing == "muddy") {
							final l = Std.int((((b >> 16) & 255) * 3 + ((b >> 8) & 255) * 6 + (b & 255)) / 10 * 0.4);
							diff.setPixel(x, y, 0xFF000000 | (l << 16) | (l << 8) | l);
						} else {
							bad++;
							diff.setPixel(x, y, 0xFFFF00FF);
							badCells.set(Std.int(x / T) + "," + Std.int(y / T), true);
						}
					}
				catBad += bad;
				catPx += w * h;
				if (bad == 0) {
					exact++;
					if (!Tile3D.shownExact(i, cat.cases.length))
						continue;
				}
				// the turned view: the cells around what stands up
				var bx0 = sx + r.slotW, by0 = sy + r.slotH, bx1 = sx, by1 = sy;
				for (y in sy...sy + r.slotH)
					for (x in sx...sx + r.slotW)
						if (map2.levelAt(x, y) > 0 || map2.rampAt(x, y) != null || map2.bridgeAt(x, y) != null
							|| (cs.roads != null && map2.cellAt("roads", x, y) != null)) {
							if (x < bx0) bx0 = x;
							if (y < by0) by0 = y;
							if (x + 1 > bx1) bx1 = x + 1;
							final reachY = y + 1 + map2.levelAt(x, y);
							if (reachY > by1) by1 = reachY;
						}
				final am = model(map2, bx1 > bx0 ? Std.int(Math.max(sx, bx0 - 1)) : sx, bx1 > bx0 ? Std.int(Math.max(sy, by0 - 1)) : sy,
					bx1 > bx0 ? Std.int(Math.min(sx + r.slotW, bx1 + 1)) : sx + r.slotW, bx1 > bx0 ? Std.int(Math.min(sy + r.slotH, by1 + 1)) : sy + r.slotH, 1,
					cs.roads != null, true);
				final angView = new View(true, 2);
				final bb = Raster.bounds(am, angView);
				angView.ox = Math.floor(bb[0]) - 2;
				angView.oy = Math.floor(bb[1]) - 2;
				final aw = Std.int(Math.ceil(bb[2] - bb[0])) + 4, ah = Std.int(Math.ceil(bb[3] - bb[1])) + 4;
				final ang = Raster.render(am, angView, aw, ah);
				final base = cat.id + "-" + i;
				save(tCrop, base + "-tiles.png");
				save(fCrop, base + "-flat.png");
				if (bad > 0)
					save(diff, base + "-diff.png");
				save(ang.toPixels(), base + "-angle.png");
				// the level view as the tiles look at it: the case's cells, a colour a level
				final lvView = new View(false, 1);
				lvView.ox = sx * T;
				lvView.oy = sy * T;
				save(Raster.render(model(map2, sx, sy, sx + r.slotW, sy + r.slotH, 1, cs.roads != null, true), lvView, w, h).toPixels(), base + "-levels.png");
				final dw = w * 2, dh = h * 2;
				final pct = 100.0 * (w * h - bad) / (w * h);
				// an exact case's card too, with no different pixels to show: what was compared, so a reader
				// sees the check looks at the right thing; its pictures load as its box is opened
				final lazy = bad == 0 ? ' loading="lazy"' : '';
				var card = '<div class="card' + (bad > 0 ? " flag" : "") + '"><div class="lab">' + esc(cs.label) + '  <b>'
					+ (bad == 0 ? "100%" : (Math.floor(pct * 100) / 100) + "%, " + bad + " px in " + Lambda.count(badCells) + " cells") + '</b></div><div class="imgs">';
				card += '<figure><img src="' + base + '-tiles.png" width="' + dw + '" height="' + dh + '"' + lazy + '><figcaption>tiles (engine, captured art)</figcaption></figure>';
				card += '<figure><img src="' + base + '-flat.png" width="' + dw + '" height="' + dh + '"' + lazy + '><figcaption>3D solids</figcaption></figure>';
				if (bad > 0)
					card += '<figure><img src="' + base + '-diff.png" width="' + dw + '" height="' + dh + '"><figcaption>different pixels</figcaption></figure>';
				card += '<figure><img src="' + base + '-levels.png" width="' + dw + '" height="' + dh + '"' + lazy + '><figcaption>3D, a colour a level</figcaption></figure>';
				card += '<figure><img src="' + base + '-angle.png" width="' + aw + '" height="' + ah + '"' + lazy + '><figcaption>3D, a colour a level, turned</figcaption></figure></div></div>';
				if (bad > 0)
					cards.push({html: card, bad: bad});
				else
					exactCards.add(card);
			}
			allBad += catBad;
			allPx += catPx;
			cards.sort((a, b) -> b.bad - a.bad);
			final pct = Math.floor(10000.0 * (catPx - catBad) / catPx) / 100;
			html.add('<section id="' + cat.id + '"><h2>' + esc(cat.title) + '</h2><p>' + esc(cat.about) + ' <b>' + exact + ' of ' + cat.cases.length
				+ ' cases exact; ' + pct + '% of pixels the same</b>.</p><div class="grid">');
			for (c in cards)
				html.add(c.html);
			html.add('</div>');
			if (exact > 0)
				html.add('<details' + (cards.length == 0 ? ' open' : '') + '><summary>' + exact + ' exact cases' + Tile3D.shownExactNote(cat.cases.length)
					+ '</summary><div class="grid">' + exactCards.toString() + '</div></details>');
			html.add('</section>');
			summary.add('<li><a href="#' + cat.id + '">' + esc(cat.title) + '</a>: ' + exact + ' / ' + cat.cases.length + ' cases exact, ' + pct + '% of pixels</li>');
			results.push({grid: "square", category: cat.id, exact: exact, cases: cat.cases.length, pct: pct});
		}
		for (f in failed)
			results.push({grid: "square", category: f.cat.id, exact: 0, cases: f.cat.cases.length, pct: 0, error: f.error});
		for (f in failed)
			html.add('<section><h2>' + esc(f.cat.title) + '</h2><p class="err">Could not build: ' + esc(f.error) + '</p></section>');
		redrawn(runs, html, summary, results);
		collision(runs, html, summary, results);

		// ---- the pieces: which the engine put on cells that look different in 3D ----
		final pieces = new StringBuf();
		final clean = [];
		final unused = [];
		var shared = 0;
		var conflicted = 0;
		for (i in 0...slots.length) {
			final order = lookOrder[i];
			if (order.length == 0) {
				// no cell it covers alone: a piece never seen, or one that shares its cells (a terrain's, a
				// transition's), captured all the same
				if (!votes[i].iterator().hasNext())
					unused.push(slots[i].label);
				else
					shared++;
				continue;
			}
			var total = 0;
			for (k in order)
				total += looks[i].get(k).count;
			if (order.length == 1) {
				clean.push(slots[i].label + " ×" + total);
				continue;
			}
			conflicted++;
			final sorted = [for (k in order) looks[i].get(k)];
			sorted.sort((a, b) -> b.count - a.count);
			Tile3D.log("PIECE " + slots[i].label);
			for (j in 0...sorted.length)
				Tile3D.log("   look " + j + " x" + sorted[j].count + ": " + sorted[j].where.slice(0, 3).join(" | "));
			pieces.add('<div class="piece"><div class="lab">' + esc(slots[i].label) + ': drawn on ' + total + ' cells that have ' + sorted.length
				+ ' different looks in 3D</div><div class="imgs">');
			for (j in 0...sorted.length) {
				final l = sorted[j];
				final file = "piece-" + i + "-" + j + ".png";
				save(scaled(l.px, 4), file);
				pieces.add('<figure><img src="' + file + '" width="64" height="64" title="' + esc(l.where.join("\n")) + '"><figcaption>' + (j == 0 ? "used, " : "")
					+ "×" + l.count + '</figcaption></figure>');
			}
			pieces.add('</div><div class="where">' + esc(sorted[1].where[0]) + (sorted.length > 2 ? "; " + esc(sorted[2].where[0]) : "") + '</div></div>');
		}

		final allPct = Math.floor(10000.0 * (allPx - allBad) / allPx) / 100;
		final page = '<!DOCTYPE html><html><head><meta charset="utf-8"><title>Tiles captured from 3D</title><style>
body{background:#1b1d22;color:#ddd;font:14px/1.4 system-ui,sans-serif;margin:24px}
h1{font-size:22px}h2{font-size:18px;margin-top:36px;border-bottom:1px solid #444;padding-bottom:4px}
.grid{display:flex;flex-wrap:wrap;gap:14px}
.card,.piece{background:#26292f;border:1px solid #383c44;border-radius:6px;padding:8px;max-width:100%}
.card.flag,.piece{border-color:#b8863b}
.lab{font:12px ui-monospace,monospace;color:#9fc;margin-bottom:6px;white-space:pre}
.lab b{color:#fc9}
.imgs{display:flex;gap:10px;align-items:flex-start;flex-wrap:wrap}
figure{margin:0}figcaption{font-size:11px;color:#999;text-align:center}
img{image-rendering:pixelated;background:#14161a;display:block}
.where{font-size:12px;color:#8a8f99;margin-top:4px}
.small{font-size:12px;color:#8a8f99}
summary{cursor:pointer;margin:12px 0;color:#9ab}
.err{color:#f77}
</style></head><body><h1>Tiles captured from 3D</h1>
<p>The tileset here has no drawn art. A first pass gives every tile of it (the 47 edge pieces, the 16 road pieces, every side, stair, cut and bridge piece) a colour of its own and lets the engine draw every case: the colour on each cell says which piece the engine chose there. The 3D of that cell, as the tiles look at it, becomes the piece. A piece the engine puts on cells that look different in 3D takes its most common look; the second pass draws every case with the captured pieces and compares each pixel with the 3D. Magenta pixels are where the engine’s choice of pieces cannot draw what the solids show.</p>
<p><b>All cases: ' + allPct + '% of pixels the same.</b> ' + conflicted + ' pieces are drawn on cells that look different in 3D; '
			+ clean.length + ' have one look; ' + shared + ' are captured where they share their cells (a terrain\'s, a transition\'s, an overlay\'s), so they have no look of their own here; '
			+ unused.length + ' never show' + (mixed.length > 0 ? '; ' + mixed.length + ' cells showed more than one piece (fences and objects, which reach past their cells, left out)' : '') + '.</p><ul>'
			+ summary.toString() + '<li><a href="#pieces">The pieces with more than one look</a></li><li><a href="#atlas">The captured atlas</a></li></ul>'
			+ html.toString()
			+ '<section id="pieces"><h2>Pieces with more than one look in 3D</h2><p>The first look is the one used; hover a look for where it is.</p><div class="grid">' + pieces.toString() + '</div>'
			+ '<p class="small">One look: ' + esc(clean.join(", ")) + '</p><p class="small">Never shown (no case draws it, or something is always drawn over it): ' + esc(unused.join(", ")) + '</p>'
			+ (mixed.length > 0 ? '<p class="small">Cells with more than one piece: ' + esc(mixed.slice(0, 40).join("; ")) + '</p>' : '')
			+ '</section><section id="atlas"><h2>The captured atlas</h2><p>Rows 1-3: the 47 edge pieces (blob47); row 4: the 16 road pieces (connect16); then the sides (one level, two levels), stairs, cuts and bridges; then the autotiles of the terrains, each from a row of its own; then the canopy, the fence, the objects. Flat grey: no piece there. Grey stripes: a piece that never shows (no case draws it, or something is always drawn over it: a terrain\'s edge under a transition). Checked magenta: pixels of a piece that shows that never show themselves (under its neighbours, or past what the cases reach).</p><img src="atlas.png" width="768"></section></body></html>';
		sys.io.File.saveContent(OUT + "/index.html", page);
		Tile3D.log("all: " + allPct + "%, " + conflicted + " conflicted pieces, " + mixed.length + " mixed cells; wrote " + OUT + "/index.html");
	}
	#end
}
