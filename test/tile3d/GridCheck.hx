import Model3D;
import bh.base.TileMap;
import bh.base.TileGrid;
import bh.multianim.MultiAnimBuilder;

/**
	A case: its levels and terrain rows, doors (`draw: side`), cells that count as a dune (`things`, `U`:
	`countsAs: dune`, their own pixels not compared) and fences on the corners (`fences`, a row and a
	column more than the levels, `+` a post; the isometric grid).
**/
typedef GCase = {
	label:String,
	levels:Array<String>,
	?terrain:Array<String>,
	?doors:Array<String>,
	?things:Array<String>,
	?fences:Array<String>,
	?platform:Bool,
	?byLevel:Bool
};
typedef GCategory = {id:String, title:String, about:String, cases:Array<GCase>, ?probe:Bool};

/** The chunks and changes checks' results over a setup: cases tried, exact, pixels, the worst kept to be shown. **/
typedef Redrawn = {
	cases:Int,
	exact:Int,
	px:Int,
	bad:Int,
	worst:Array<{label:String, bad:Int, tiles:hxd.Pixels, diff:hxd.Pixels, z:Int}>,
};

/** A piece of the generated atlas: an autotile index or an atlas entry's frame, with the pixels it covers. **/
typedef GSlot = {
	entry:Null<String>,
	frame:Int,
	x:Int,
	y:Int,
	w:Int,
	h:Int,
	mask:Array<Bool>,
	label:String,
	/** Of a terrain's autotile: the terrain whose colour it is or leaves through, null for a transition (whatever the 3D has). **/
	?own:String,
	terrainPiece:Bool,
}

/** A grid: its tileset line, a cell's outline in its box and its lower outline (left to right). **/
typedef Setup = {
	id:String,
	title:String,
	gridLine:String,
	grid:TileGrid,
	lift:Int,
	edge:String,
	edgeCount:Int,
	cell:Array<Float>,
	lower:Array<Float>,
	edgeNames:Array<String>,
	/** The faces of the lower outline's segments, left to right: a rise each (`toward:`), in place of one `toward: down`. **/
	?faces:Array<String>,
	/** The categories run (all when null). **/
	?only:Array<String>,
	/** `tileOffset: x, y`: every frame moved; the 3D with it. **/
	?tileOffset:Array<Int>,
	/** Dirt and sand drawn this many pixels up (a terrain's own `offset: 0, -n`): in the 3D, their flat cuts moved as much. **/
	?terrainOffset:Int,
}

/** One placement of a piece in a case: where its frame's top-left landed, the 3D under its visible pixels. **/
typedef Instance = {
	s:Int,
	ox:Int,
	oy:Int,
	where:String,
	uv:Array<Int>,
	colour:Array<Int>,
}

/**
	The isometric and hex grids' check, as `SquareCheck` is the square grid's: a raised cell with every
	set of neighbours, one and two levels up, and hills, on isometric, pointy and flat hexes, lifted.
**/
class GridCheck {
	static var OUT = "";
	static var RES = "";
	static inline var PITCH = 32;
	static inline var PER = 16;
	static inline var LIFT = 8;
	static inline var GRASS = 0x6FA430;
	static inline var WALL = 0xA07448;
	static inline var CANOPY = 0x2F6B3A;
	static inline var BARK = 0x5A3C28;

	static function terrainColor(t:Null<String>):Int {
		return switch t {
			case "sand": 0xD8C27A;
			case "dirt": 0x8B5A2B;
			case "path": 0xB89A6A;
			case "water": 0x3F6FC4;
			case "dune": 0xC9A86A;
			case "river": 0x5FA8E8;
			case "heath": 0xB0A848;
			case "rock": 0x8E8E96;
			case "snow": 0xEEF1F6;
			default: GRASS;
		}
	}

	/** The flat terrains' autotiles: on the isometric grid dirt and the path of the corner format, on a hex all hex64. **/
	static function terrainAutotiles(s:Setup):Array<{name:String, format:String, count:Int, what:String, own:Null<String>}> {
		final iso = s.grid.kind == Isometric;
		final corner = iso ? "corner" : "hex64", cornerN = iso ? 16 : 64;
		return [
			{name: "genSand", format: s.edge, count: s.edgeCount, what: "sand", own: "sand"},
			{name: "genDirt", format: corner, count: cornerN, what: "dirt", own: "dirt"},
			{name: "genPath", format: corner, count: cornerN, what: "path (overlay)", own: "path"},
			{name: "genShore", format: s.edge, count: s.edgeCount, what: "grass onto sand (transition)", own: null},
		].concat(s.grid.kind == Hex ? [{name: "genRiver", format: "hex64", count: 64, what: "river (overlay, a line)", own: "river"}] : [])
			.concat([{name: "genDune", format: corner, count: cornerN, what: "dune (raised a hair)", own: "dune"}]);
	}

	static var terrainRows:Array<Int> = [];
	static var canopyRow = 0;
	static var fenceRow = 0;

	/** A dune (and a cell counted as one) stands this high: under a pixel, enough for a line where it meets the ground. **/
	static inline var MOUND = 0.3;

	static inline var FENCE = 0x8A6A44;

	/**
		How far above its corner a fence piece's diamond is centred: the corners' diamonds tile the
		picture, each lifted as much, so a post (8 px) and its rails (4 to 6 px up) stay in their own
		corner's piece, the rail between two posts split at its middle.
	**/
	static inline var FENCE_UP = 4;

	/**
		A terrain a level on the lifted cases (`byLevel`): grass on the ground, heath one up, rock two,
		snow three, each with its own edge (`edge heath: …`), so a top drawn at the wrong height shows in
		its colour, and the edges are chosen by the terrain on top.
	**/
	static final HEIGHTS = ["grass", "heath", "rock", "snow"];
	static final HEIGHT_CHARS = [".", "h", "k", "n"];
	static var heightEdgeRows:Array<Int> = [];

	/**
		The ground terrains in the tileset's order, each drawn under every one after it. Sand and dirt (and
		the path over them) fade into what is under them where a cell not of them is beside (`Dither`):
		they come right after grass, so what shows through is grass, or the faded terrain under them, as a
		pack drawn so would show. The terrains of cells (heath, rock, snow, water) come after: one of them
		under a dithered terrain would show through it.
	**/
	static final GROUND = ["grass", "sand", "dirt", "heath", "rock", "snow", "water"];

	/**
		Whether sand and dirt fade into what is under them, in the order above. Not where they are moved up
		(`terrainOffset`): drawn under a raised heath top they would show above it, so they come after the
		terrains of cells there, as flat cuts (what those setups test is the offset). Nor on the isometric
		grid: there the ground is drawn position by position, and dirt (of the corner format) counts as
		sand, so a later position's shore transition, drawn under dirt, shows through any piece clear in
		places, and teaches the shore the wrong colours; the path over them still fades.
	**/
	static inline function dithersGround(s:Setup):Bool
		return s.terrainOffset == null && s.grid.kind != Isometric;

	static inline function dithered(s:Setup, t:Int):Bool
		return dithersGround(s) && (t == 1 || t == 2);

	/** A raised top's colour toward its rim where a lower cell is beside: the level below's terrain. **/
	static function fadeTo(t:Null<String>):Int {
		return switch t {
			case "heath": GRASS;
			case "rock": terrainColor("heath");
			case "snow": terrainColor("rock");
			default: -1;
		}
	}

	/**
		How far a point of a cell is from a cell beside it that `other` says looks otherwise, along the
		picture's axes only (so a cell's corner never depends on its diagonal neighbour, which an autotile
		of 4 neighbours cannot see): 1 when the next pixel's centre over is in it, up to `Dither.REACH`;
		0 when none is that near. Looking left, right, up and down from (x, y) (the map's own pixels), the
		cell the ray crosses into from this one is the one asked about.
	**/
	static function reachOf(own:Array<Float>, around:Array<{x:Int, y:Int, poly:Array<Float>}>, x:Float, y:Float, other:(Int, Int) -> Bool):Int {
		// far from every side: nothing to fade toward
		var near = false;
		final n = Std.int(own.length / 2);
		for (i in 0...n) {
			final ax = own[i * 2], ay = own[i * 2 + 1], bx = own[((i + 1) % n) * 2], by = own[((i + 1) % n) * 2 + 1];
			final dx = bx - ax, dy = by - ay;
			final len2 = dx * dx + dy * dy;
			final t = Math.max(0, Math.min(1, ((x - ax) * dx + (y - ay) * dy) / len2));
			final ex = ax + dx * t - x, ey = ay + dy * t - y;
			if (ex * ex + ey * ey <= (Dither.REACH + 1) * (Dither.REACH + 1)) {
				near = true;
				break;
			}
		}
		if (!near)
			return 0;
		var best = 0;
		for (d in [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
			for (k in 1...Dither.REACH + 1) {
				if (inside(own, x + d[0] * k, y + d[1] * k))
					continue;
				// the cell the ray crosses into, not the one the step lands in: past a vertex the step can
				// skip a side neighbour's thin wedge into the cell across the corner, which an autotile
				// (blob47 with a side not the same, or a corner piece) cannot see
				var e = k - 1.0;
				while (inside(own, x + d[0] * e, y + d[1] * e))
					e += 1 / 32;
				final qx = x + d[0] * e, qy = y + d[1] * e;
				for (c in around)
					if (inside(c.poly, qx, qy)) {
						if (other(c.x, c.y) && (best == 0 || k < best))
							best = k;
						break;
					}
				break;
			}
		}
		return best;
	}

	/** A cell's outline in the map's pixels, and its neighbours'. **/
	static function outlines(s:Setup, cx:Int, cy:Int):{own:Array<Float>, around:Array<{x:Int, y:Int, poly:Array<Float>}>} {
		return {
			own: shifted(s.cell, s.grid.pixelX(cx, cy), s.grid.pixelY(cx, cy)),
			around: [for (n in neighbours(s, cx, cy)) {x: n.x, y: n.y, poly: shifted(s.cell, s.grid.pixelX(n.x, n.y), s.grid.pixelY(n.x, n.y))}]
		};
	}

	/** A case's terrain from its levels: each ground cell the terrain of its level, a platform's cell grass. **/
	static function byLevel(levels:Array<String>):Array<String> {
		return [for (r in levels) [for (i in 0...r.length) {
			final d = Std.parseInt(r.charAt(i));
			d == null ? "." : HEIGHT_CHARS[Std.int(Math.min(d, HEIGHTS.length - 1))];
		}].join("")];
	}

	/** A case whose terrain is its levels'. **/
	static function leveled(label:String, levels:Array<String>):GCase
		return {label: label, levels: levels, terrain: byLevel(levels), byLevel: true};

	/**
		The ground and the side pieces: one rise toward down (`s`, its ends `sL`/`sR`, `s1` one cell long), or
		with `faces` a rise for each face, its pieces masked to its face (`seg`, a segment of the lower outline)
		and a third frame, its foot (`foot: yes`): the band that meets the ground in front.
	**/
	static function pieces(s:Setup):Array<{name:String, frames:Int, side:Bool, seg:Int}> {
		final out = [{name: "grass", frames: 1, side: false, seg: -1}, {name: "water", frames: 1, side: false, seg: -1}];
		for (t in HEIGHTS)
			if (t != "grass")
				out.push({name: t, frames: 1, side: false, seg: -1});
		final names = s.faces == null ? [""] : s.faces;
		for (i in 0...names.length)
			for (end in ["", "L", "R", "1"])
				out.push({name: "s" + names[i] + end, frames: s.faces == null ? 2 : 3, side: true, seg: s.faces == null ? -1 : i});
		out.push({name: "door", frames: 2, side: true, seg: -1});
		out.push({name: "duney", frames: 1, side: false, seg: -1});
		for (end in ["", "L", "R", "1"])
			out.push({name: "c" + end, frames: 2, side: true, seg: -1});
		return out;
	}

	/** The rises of the tileset, one line each. **/
	static function riseLines(s:Setup):String {
		final names = s.faces == null ? [""] : s.faces;
		final b = new StringBuf();
		for (f in names)
			b.add('    rise any { ' + (f == "" ? '' : 'toward: ' + f + ' foot: yes ') + 'side: "s' + f + '" left: "s' + f + 'L" right: "s' + f + 'R" single: "s' + f + '1" collide: full }\n');
		return b.toString();
	}

	// What writes files (the run, the report) is `#if sys`: the setups, the cases and the 3D (`model`)
	// also compile to JS, where the playground's "Tiles from 3D" demo draws them.
	#if sys
	/** Runs the check: its report in `out`, the atlases it makes in `res`/gen; a result a category. **/
	public static function run(out:String, res:String, results:Array<CheckResult>):Void {
		OUT = out;
		RES = res;
		new GridCheck().check(results);
	}
	#end

	function new() {}

	/** The cases shown in the report, a category: the worst. **/
	static inline var SHOWN = 24;

	static function setups():Array<Setup> {
		return [
			{
				id: "iso", title: "Isometric: diamonds 32 x 16, lifted 8 px a level", gridLine: "grid: isometric, 32, 16",
				grid: new TileGrid(Isometric, 32, 16), lift: LIFT, edge: "blob47", edgeCount: 47,
				cell: [16, 0, 32, 8, 16, 16, 0, 8], lower: [0, 8, 16, 16, 32, 8],
				edgeNames: ["N", "NE", "E", "SE", "S", "SW", "W", "NW"],
			},
			{
				id: "pointy", title: "Hex, pointy: 32 x 32, sides 16, lifted 8 px a level", gridLine: "grid: hex, 32, 32, pointy, odd, 16",
				grid: new TileGrid(Hex, 32, 32, true, true, 16), lift: LIFT, edge: "hex64", edgeCount: 64,
				cell: [16, 0, 32, 8, 32, 24, 16, 32, 0, 24, 0, 8], lower: [0, 24, 16, 32, 32, 24],
				edgeNames: ["NE", "E", "SE", "SW", "W", "NW"],
			},
			{
				id: "flat", title: "Hex, flat: 32 x 32, sides 16, lifted 8 px a level", gridLine: "grid: hex, 32, 32, flat, odd, 16",
				grid: new TileGrid(Hex, 32, 32, false, true, 16), lift: LIFT, edge: "hex64", edgeCount: 64,
				cell: [8, 0, 24, 0, 32, 16, 24, 32, 8, 32, 0, 16], lower: [0, 16, 8, 32, 24, 32, 32, 16],
				edgeNames: ["N", "NE", "SE", "S", "SW", "NW"],
			},
		];
	}

	/** The same grids again: a rise for each face (`toward: sw`, `se`, a flat hex's `s`), and other lifts. **/
	static function moreSetups():Array<Setup> {
		final base = setups();
		final iso = base[0], pointy = base[1], flat = base[2];
		final lifted = ["raised", "raised3", "hills", "openings"];
		function variant(b:Setup, id:String, title:String, lift:Int, faces:Null<Array<String>>, ?only:Array<String>):Setup
			return {
				id: id, title: title, gridLine: b.gridLine, grid: b.grid, lift: lift, edge: b.edge, edgeCount: b.edgeCount, cell: b.cell,
				lower: b.lower, edgeNames: b.edgeNames, faces: faces, only: only ?? lifted
			};
		return [
			variant(iso, "iso-faces", "Isometric, a rise for each face (sw, se)", LIFT, ["sw", "se"]),
			variant(pointy, "pointy-faces", "Hex, pointy, a rise for each face (sw, se)", LIFT, ["sw", "se"]),
			variant(flat, "flat-faces", "Hex, flat, a rise for each face (sw, s, se)", LIFT, ["sw", "s", "se"]),
			variant(iso, "iso-lift16", "Isometric, lifted 16 px a level", 16, null, ["raised", "raised3", "hills", "openings"]),
			variant(pointy, "pointy-lift4", "Hex, pointy, lifted 4 px a level", 4, null, ["raised", "hills", "openings"]),
			variant(flat, "flat-lift12", "Hex, flat, lifted 12 px a level", 12, null, ["raised", "hills", "openings"]),
		].concat([
			for (b in [iso, pointy, flat]) {
				final v = variant(b, b.id + "-offset", b.title.split(":")[0] + ": every frame moved (tileOffset: 3, -2), dirt and sand drawn 3 px up (offset: 0, -3)",
					LIFT, null, ["raised", "openings", "terrain", "sand"]);
				v.tileOffset = [3, -2];
				v.terrainOffset = 3;
				v;
			}
		]);
	}

	// ======================= cases =======================

	static function fill(w:Int, h:Int, c:String):Array<String>
		return [for (_ in 0...h) StringTools.lpad("", c, w)];

	static function setAt(rows:Array<String>, x:Int, y:Int, v:Int):Void {
		final r = rows[y];
		rows[y] = r.substr(0, x) + v + r.substr(x + 1);
	}

	/** The neighbours of a cell: on the isometric grid the 8 of the square it is, on a hex the 6. **/
	static function neighbours(s:Setup, cx:Int, cy:Int):Array<{x:Int, y:Int}> {
		if (s.grid.kind == Isometric)
			return [for (d in [[0, -1], [1, -1], [1, 0], [1, 1], [0, 1], [-1, 1], [-1, 0], [-1, -1]]) {x: cx + d[0], y: cy + d[1]}];
		return [for (d in 0...6) {x: s.grid.neighbourX(cx, cy, d), y: s.grid.neighbourY(cx, cy, d)}];
	}

	/** A centre raised one level, every set of its neighbours raised with it. **/
	static function raised(s:Setup):Array<GCase> {
		final cases = [];
		final n = neighbours(s, 2, 2);
		for (mask in 0...1 << n.length) {
			final rows = fill(5, 5, "0");
			setAt(rows, 2, 2, 1);
			final on = [];
			for (b in 0...n.length)
				if (mask & (1 << b) != 0) {
					setAt(rows, n[b].x, n[b].y, 1);
					on.push(s.edgeNames[b]);
				}
			cases.push(leveled("raised with " + (on.length == 0 ? "none" : on.join(" ")), rows));
		}
		return cases;
	}

	/** A centre two levels up, each neighbour 0, 1 or 2 (on the isometric grid the four sides; a corner the lower of its two sides). **/
	static function raised3(s:Setup):Array<GCase> {
		final cases = [];
		final n = neighbours(s, 2, 2);
		final iso = s.grid.kind == Isometric;
		final count = iso ? 4 : 6;
		var total = 1;
		for (_ in 0...count)
			total *= 3;
		for (k in 0...total) {
			final rows = fill(5, 5, "0");
			setAt(rows, 2, 2, 2);
			final v = [];
			var r = k;
			for (_ in 0...count) {
				v.push(r % 3);
				r = Std.int(r / 3);
			}
			if (iso) {
				// sides N E S W are 0 2 4 6; corners between them the lower of the two
				for (i in 0...4)
					setAt(rows, n[i * 2].x, n[i * 2].y, v[i]);
				for (i in 0...4)
					setAt(rows, n[i * 2 + 1].x, n[i * 2 + 1].y, Std.int(Math.min(v[i], v[(i + 1) % 4])));
			} else
				for (b in 0...6)
					setAt(rows, n[b].x, n[b].y, v[b]);
			cases.push(leveled("two up, around " + v.join(""), rows));
		}
		return cases;
	}

	/** Hills: random levels 0..3, each cell no more than one from its neighbours' average. **/
	static function hills(s:Setup):Array<GCase> {
		final cases = [];
		for (seed in 1...9) {
			var st = seed * 7919;
			inline function rnd():Float {
				st = (st * 1103515245 + 12345) & 0x7FFFFFFF;
				return st / 0x7FFFFFFF;
			}
			final w = 10, h = 10;
			final lv = [for (_ in 0...w * h) 0.0];
			for (_ in 0...5) {
				final px = 1 + rnd() * (w - 2), py = 1 + rnd() * (h - 2), r = 1.5 + rnd() * 2.5, hgt = 1 + rnd() * 2.4;
				for (y in 0...h)
					for (x in 0...w) {
						final d = Math.sqrt((x - px) * (x - px) + (y - py) * (y - py));
						if (d < r)
							lv[y * w + x] += hgt * (1 - d / r) + 0.6;
					}
			}
			final rows = fill(w, h, "0");
			for (y in 1...h - 1)
				for (x in 1...w - 1)
					setAt(rows, x, y, Std.int(Math.min(3, Math.floor(lv[y * w + x]))));
			cases.push(leveled("hills, seed " + seed, rows));
		}
		return cases;
	}

	/**
		Openings in a side (`draw: side`, a door), the candidates: random hills, the raised cases. A door is
		one picture for every face, so it cannot show a run's end: it goes on the cells whose side is the
		middle of its runs on every face and level (`placeDoors`, asking the engine), so what is checked is
		where it is drawn.
	**/
	static function openings(s:Setup):Array<GCase> {
		final cases = [];
		for (c in raised(s))
			cases.push(leveled("doors, " + c.label, c.levels));
		for (seed in 1...41) {
			var st = seed * 15485863;
			inline function rnd():Float {
				st = (st * 1103515245 + 12345) & 0x7FFFFFFF;
				return st / 0x7FFFFFFF;
			}
			final w = 9, h = 9;
			final rows = fill(w, h, "0");
			// a wall or two: runs of raised cells along a row, a column and the cells beside them
			for (_ in 0...3) {
				final horizontal = rnd() < 0.5;
				final at = 1 + Std.int(rnd() * (h - 2));
				final from = Std.int(rnd() * 3), to = w - Std.int(rnd() * 3);
				final level = 1 + Std.int(rnd() * 3);
				for (i in from...to) {
					final x = horizontal ? i : at, y = horizontal ? at : i;
					if (Std.parseInt(rows[y].charAt(x)) < level)
						setAt(rows, x, y, level);
				}
			}
			cases.push(leveled("doors, walls, seed " + seed, rows));
		}
		return cases;
	}

	/**
		The doors of the openings' cases: on every cell whose side the engine draws with its rise's middle
		piece on every face and level of side (no run's end), the cases without one left out.
	**/
	static function placeDoors(s:Setup, cases:Array<GCase>, builder:MultiAnimBuilder):Array<GCase> {
		final out = [];
		for (k in 0...cases.length) {
			final c = cases[k];
			final map = builder.buildTilemap("p" + k);
			final doors = fill(map.width, map.height, " ");
			var n = 0;
			for (cy in 0...map.height)
				for (cx in 0...map.width)
					if (middleOnly(map, cx, cy)) {
						doors[cy] = doors[cy].substr(0, cx) + "D" + doors[cy].substr(cx + 1);
						n++;
					}
			if (n > 0)
				out.push({label: c.label, levels: c.levels, terrain: c.terrain, byLevel: c.byLevel, doors: doors});
		}
		return out;
	}

	/** Whether a raised cell shows a side, every piece of it its rise's middle. **/
	@:access(bh.base.TileMap)
	static function middleOnly(map:TileMap, cx:Int, cy:Int):Bool {
		final i = cy * map.width + cx;
		final level = map.levelIndex[i];
		var any = false;
		for (ti in 0...map.towardNames.length) {
			final d = map.grid.towardDirection(map.towardNames[ti]);
			final drop = map.dropToward(cx, cy, d);
			if (drop <= 0)
				continue;
			final r = map.riseOf(i, ti, drop);
			if (r < 0)
				continue;
			any = true;
			for (k in level - drop...level)
				if (map.liftedPiece(cx, cy, ti, d, r, k) != map.tileset.rises[r].sides[0])
					return false;
		}
		return any;
	}

	/**
		A platform (a canopy) over flat ground: a cell of it with every set of its neighbours of it, one
		level up; two up, each neighbour ground, the canopy one up or two (every seventh on a hex); and
		random canopies a level or two up.
	**/
	static function platforms(s:Setup):Array<GCase> {
		final cases = [];
		final n = neighbours(s, 2, 2);
		for (mask in 0...1 << n.length) {
			final rows = fill(5, 5, "0");
			setAt(rows, 2, 2, 0);
			rows[2] = rows[2].substr(0, 2) + "c" + rows[2].substr(3);
			final on = [];
			for (b in 0...n.length)
				if (mask & (1 << b) != 0) {
					rows[n[b].y] = rows[n[b].y].substr(0, n[b].x) + "c" + rows[n[b].y].substr(n[b].x + 1);
					on.push(s.edgeNames[b]);
				}
			cases.push({label: "canopy with " + (on.length == 0 ? "none" : on.join(" ")), levels: rows, platform: true});
		}
		final hex = s.grid.kind == Hex;
		final two = raised3(s);
		for (i in 0...two.length)
			if (!hex || i % 7 == 0) {
				final rows = [for (r in two[i].levels) StringTools.replace(StringTools.replace(r, "1", "c"), "2", "C")];
				cases.push({label: "canopy " + two[i].label, levels: rows, platform: true});
			}
		for (seed in 1...13) {
			var st = seed * 7727;
			inline function rnd():Float {
				st = (st * 1103515245 + 12345) & 0x7FFFFFFF;
				return st / 0x7FFFFFFF;
			}
			final rows = fill(9, 9, "0");
			for (_ in 0...4) {
				final px = 1 + Std.int(rnd() * 7), py = 1 + Std.int(rnd() * 7), r = 1 + rnd() * 2;
				final ch = rnd() < 0.5 ? "c" : "C";
				for (y in 0...9)
					for (x in 0...9)
						if ((x - px) * (x - px) + (y - py) * (y - py) <= r * r && (ch == "C" || rows[y].charAt(x) != "C"))
							rows[y] = rows[y].substr(0, x) + ch + rows[y].substr(x + 1);
			}
			cases.push({label: "canopies, seed " + seed, levels: rows, platform: true});
		}
		return cases;
	}

	/** A river cell (an overlay drawn as a line, hex64) with every set of its neighbours river, on grass. **/
	static function rivers(s:Setup):Array<GCase> {
		final cases = [];
		final n = neighbours(s, 2, 2);
		for (mask in 0...1 << n.length) {
			final terrain = fill(5, 5, ".");
			final put = (x:Int, y:Int, t:String) -> terrain[y] = terrain[y].substr(0, x) + t + terrain[y].substr(x + 1);
			put(2, 2, "v");
			for (b in 0...n.length)
				if (mask & (1 << b) != 0)
					put(n[b].x, n[b].y, "v");
			cases.push({label: "river with " + dirs(mask, s.edgeNames), levels: fill(5, 5, "0"), terrain: terrain});
		}
		return cases;
	}

	/**
		A river's end at water (`mouth:`): a river cell with no river neighbour or one, every set of its
		other neighbours water; each river cell with at most one river neighbour beside water opens one
		side into it.
	**/
	static function mouths(s:Setup):Array<GCase> {
		final cases = [];
		final n = neighbours(s, 2, 2);
		for (from in -1...6)
			for (mask in 1...64) {
				if (from >= 0 && mask & (1 << from) != 0)
					continue;
				final terrain = fill(5, 5, ".");
				final put = (x:Int, y:Int, t:String) -> terrain[y] = terrain[y].substr(0, x) + t + terrain[y].substr(x + 1);
				put(2, 2, "v");
				if (from >= 0)
					put(n[from].x, n[from].y, "v");
				for (b in 0...6)
					if (mask & (1 << b) != 0)
						put(n[b].x, n[b].y, "~");
				cases.push({
					label: "river " + (from < 0 ? "alone" : "from " + s.edgeNames[from]) + ", water " + dirs(mask, s.edgeNames),
					levels: fill(5, 5, "0"),
					terrain: terrain
				});
			}
		return cases;
	}

	/** A flat centre of a terrain (`t`, by its legend character) with every set of its neighbours of it, on grass. **/
	static function terrainPatches(s:Setup, t:String, name:String):Array<GCase> {
		final cases = [];
		final n = neighbours(s, 2, 2);
		for (mask in 0...1 << n.length) {
			final terrain = fill(5, 5, ".");
			final put = (x:Int, y:Int) -> terrain[y] = terrain[y].substr(0, x) + t + terrain[y].substr(x + 1);
			put(2, 2);
			final on = [];
			for (b in 0...n.length)
				if (mask & (1 << b) != 0) {
					put(n[b].x, n[b].y);
					on.push(s.edgeNames[b]);
				}
			cases.push({label: name + " with " + (on.length == 0 ? "none" : on.join(" ")), levels: fill(5, 5, "0"), terrain: terrain});
		}
		return cases;
	}

	/**
		The dune patches with their centre a grass cell that counts as dune (`countsAs:`): the dune around runs
		into it as into a cell of it. The cell is one picture for every patch, so its own pixels are not compared.
	**/
	static function countsAs(s:Setup):Array<GCase> {
		return [
			for (c in terrainPatches(s, "u", "dune")) {
				final terrain = c.terrain.copy();
				terrain[2] = terrain[2].substr(0, 2) + "." + terrain[2].substr(3);
				final things = fill(5, 5, " ");
				things[2] = "  U  ";
				{label: c.label + ", the centre counted", levels: c.levels, terrain: terrain, things: things};
			}
		];
	}

	/** A fence's post on a corner with every set of its four neighbours, and some fences of several posts, on flat grass. **/
	static function fences():Array<GCase> {
		final cases:Array<GCase> = [];
		final put = (rows:Array<String>, x:Int, y:Int) -> rows[y] = rows[y].substr(0, x) + "+" + rows[y].substr(x + 1);
		final dx = [0, 1, 0, -1], dy = [-1, 0, 1, 0];
		for (m in 0...16) {
			final f = fill(5, 5, " ");
			put(f, 2, 2);
			for (b in 0...4)
				if (m & (1 << b) != 0)
					put(f, 2 + dx[b], 2 + dy[b]);
			cases.push({label: "post joined " + dirs(m, ["N", "E", "S", "W"]), levels: fill(4, 4, "0"), fences: f});
		}
		for (sh in [
			{label: "around a cell", rows: ["     ", " ++  ", " ++  ", "     ", "     "]},
			{label: "around four cells", rows: ["     ", " +++ ", " + + ", " +++ ", "     "]},
			{label: "a line", rows: ["     ", "     ", " +++ ", "     ", "     "]},
			{label: "a corner and a post alone", rows: ["     ", " ++  ", " +   ", "   + ", "     "]},
		])
			cases.push({label: sh.label, levels: fill(4, 4, "0"), fences: sh.rows});
		return cases;
	}

	/** Random flat ground of grass, sand and dirt, a path over some of it: every terrain, the overlay and the transition meeting. **/
	static function mixed():Array<GCase> {
		final cases = [];
		final kinds = [".", ".", "s", "d", "p", "q", "r"];
		for (seed in 1...97) {
			var st = seed * 104729;
			final terrain = [for (_ in 0...6) {
				var r = "";
				for (_ in 0...6) {
					st = (st * 1103515245 + 12345) & 0x7FFFFFFF;
					r += kinds[st % kinds.length];
				}
				r;
			}];
			cases.push({label: "mixed, seed " + seed, levels: fill(6, 6, "0"), terrain: terrain});
		}
		return cases;
	}

	static function categories(s:Setup):Array<GCategory> {
		final all = allCategories(s);
		return s.only == null ? all : [for (c in all) if (s.only.contains(c.id)) c];
	}

	static function allCategories(s:Setup):Array<GCategory> {
		final iso = s.grid.kind == Isometric;
		return [
			{id: "raised", title: "Raised one level", about: "A cell raised, with every set of its neighbours raised with it.", cases: raised(s)},
			{
				id: "raised3", title: "Raised two levels",
				about: s.grid.kind == Isometric ? "A cell two up; each side 0, 1 or 2, each corner the lower of its sides." : "A cell two up; each neighbour 0, 1 or 2.",
				cases: raised3(s)
			},
			{id: "hills", title: "Hills", about: "Random hills, levels 0 to 3.", cases: hills(s)},
			{
				id: "platforms", title: "Platforms (a canopy)",
				about: "A canopy with its own top (an edge autotile over all of it) and sides (its own rises), over flat ground: a cell of it one up with every set of its neighbours of it, two up among canopy one and two up, random canopies.",
				cases: platforms(s)
			},
			{
				id: "openings", title: "Openings in a side (draw: side)",
				about: "A door (a cell drawn in place of the side, a piece a level) on every raised cell whose side is the middle of its runs: the raised cases, walls a level to three high.",
				cases: openings(s), probe: true
			},
			{
				id: "terrain", title: iso ? "Terrain: dirt (corner format)" : "Terrain: dirt (hex64)",
				about: "A flat cell of dirt with every set of its neighbours dirt, on grass; each terrain a flat cut to its cells.",
				cases: terrainPatches(s, "d", "dirt")
			},
			{
				id: "dune", title: iso ? "Terrain: dune (corner format), raised a hair" : "Terrain: dune (hex64), raised a hair",
				about: "A cell of dune with every set of its neighbours dune, on grass; it stands a hair above the grass, so its pieces show a line toward what is not dune.",
				cases: terrainPatches(s, "u", "dune")
			},
			{
				id: "countsAsDune", title: "A cell that counts as a dune (countsAs:)",
				about: "The dune patches with their centre a grass cell that counts as dune: the dune around runs into it, no line toward it; the cell's own pixels are not compared.",
				cases: countsAs(s)
			},
		].concat(!iso ? [] : [
			{
				id: "fences", title: "Fences on the corners (a layer on: corners, connect16)",
				about: "A post on a corner joined to every set of its four neighbours, fences around one cell and four, a line, a corner and a post alone, on flat grass: a post on each corner, a rail along each edge between two (20).",
				cases: fences()
			},
		]).concat(s.terrainOffset == null ? [] : [
			{
				id: "sand", title: "Terrain: sand (" + s.edge + ") and its transition, drawn " + s.terrainOffset + " px up",
				about: "A flat cell of sand with every set of its neighbours sand, on grass; the sand and its transition grass, sand moved up by the terrain's own offset, in the 3D its flat cut moved as much.",
				cases: terrainPatches(s, "s", "sand")
			},
		]).concat(s.grid.kind != Hex ? [] : [
			{
				id: "rivers", title: "A river (an overlay drawn as a line, hex64)",
				about: "A river cell with every set of its neighbours river, on grass: a band from the centre to each side it joins (64).",
				cases: rivers(s)
			},
			{
				id: "mouths", title: "A river's mouth (mouth: water)",
				about: "A river cell alone or with one river neighbour, every set of its other neighbours water: it opens into the water on the side most nearly opposite its neighbour, the first from the top clockwise on a tie (249).",
				cases: mouths(s)
			},
		]).concat([
			{
				id: "mixed", title: "Terrains, an overlay and a transition",
				about: "Random flat grass, sand (" + s.edge + ", the transition grass, sand on its cells that meet grass) and dirt, a path (overlay) over some of the grass and dirt and sand (96).",
				cases: mixed()
			},
		]);
	}

	// ======================= the atlas =======================

	static var slots:Array<GSlot> = [];
	static var atlasH = 0;
	static var edgeRows = 0;
	static var sideH = 0;

	static function inside(poly:Array<Float>, x:Float, y:Float):Bool {
		var c = false;
		final n = Std.int(poly.length / 2);
		var j = n - 1;
		for (i in 0...n) {
			final xi = poly[i * 2], yi = poly[i * 2 + 1], xj = poly[j * 2], yj = poly[j * 2 + 1];
			if ((yi > y) != (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi)
				c = !c;
			j = i;
		}
		return c;
	}

	static function maskOf(poly:Array<Float>, w:Int, h:Int):Array<Bool>
		return [for (y in 0...h) for (x in 0...w) inside(poly, x + 0.5, y + 0.5)];

	static function shifted(poly:Array<Float>, dx:Float, dy:Float):Array<Float>
		return [for (i in 0...poly.length) poly[i] + (i % 2 == 0 ? dx : dy)];

	/** A band of side under the lower outline: the outline, and it again `lift` lower, in a frame from the outline's top. **/
	static function sidePoly(s:Setup):Array<Float> {
		var top = 1e9;
		var i = 1;
		while (i < s.lower.length) {
			top = Math.min(top, s.lower[i]);
			i += 2;
		}
		final pts = [];
		i = 0;
		while (i < s.lower.length) {
			pts.push(s.lower[i]);
			pts.push(s.lower[i + 1] - top);
			i += 2;
		}
		i = s.lower.length - 2;
		while (i >= 0) {
			pts.push(s.lower[i]);
			pts.push(s.lower[i + 1] - top + s.lift);
			i -= 2;
		}
		sideH = Std.int(s.grid.tileHeight - top + s.lift);
		return pts;
	}

	static function dirs(mask:Int, names:Array<String>):String {
		final out = [for (b in 0...names.length) if (mask & (1 << b) != 0) names[b]];
		return out.length == 0 ? "none" : out.join(" ");
	}

	static function layout(s:Setup):Void {
		slots = [];
		final w = s.grid.tileWidth, h = s.grid.tileHeight;
		final edgeMask = maskOf(shifted(s.cell, 0, PITCH - h), PITCH, PITCH);
		for (i in 0...s.edgeCount) {
			final label = s.edge == "blob47" ? "edge #" + i + " (same level: " + dirs(bh.base.Autotile.getBlob47Mask(i), s.edgeNames) + ")" : "edge #" + i;
			slots.push({entry: null, frame: i, x: (i % PER) * PITCH, y: Std.int(i / PER) * PITCH, w: PITCH, h: PITCH, mask: edgeMask, label: label,
				terrainPiece: false});
		}
		edgeRows = Std.int((s.edgeCount + PER - 1) / PER);
		final side = sidePoly(s);
		final sideMask = maskOf(side, w, sideH);
		final cellMask = maskOf(s.cell, w, h);
		var k = 0;
		for (p in pieces(s)) {
			// a face's piece: the band under its segment of the lower outline alone
			var mask = p.side ? sideMask : cellMask;
			if (p.seg >= 0) {
				final x0 = s.lower[p.seg * 2], x1 = s.lower[p.seg * 2 + 2];
				mask = [for (i in 0...mask.length) mask[i] && (i % w) + 0.5 >= x0 && (i % w) + 0.5 < x1];
			}
			for (f in 0...p.frames) {
				slots.push({entry: p.name, frame: f, x: (k % PER) * PITCH, y: (edgeRows + Std.int(k / PER)) * PITCH, w: w, h: p.side ? sideH : h,
					mask: mask, label: p.name + (p.frames > 1 ? (f == 0 ? " top band" : f == 2 ? " foot" : p.frames > 2 ? " bands between" : " lower bands") : ""),
					terrainPiece: false});
				k++;
			}
		}
		var row = edgeRows + Std.int((k + PER - 1) / PER);
		canopyRow = row;
		for (i in 0...s.edgeCount)
			slots.push({entry: null, frame: i, x: (i % PER) * PITCH, y: (row + Std.int(i / PER)) * PITCH, w: PITCH, h: PITCH, mask: edgeMask,
				label: "canopy #" + i, terrainPiece: false});
		row += edgeRows;
		// the edges of the terrains a level, each a block as the edge's
		heightEdgeRows = [];
		for (t in HEIGHTS)
			if (t != "grass") {
				heightEdgeRows.push(row);
				for (i in 0...s.edgeCount)
					slots.push({entry: null, frame: i, x: (i % PER) * PITCH, y: (row + Std.int(i / PER)) * PITCH, w: PITCH, h: PITCH, mask: edgeMask,
						label: t + " edge #" + i, terrainPiece: false});
				row += edgeRows;
			}
		// the terrains' autotiles, each from a row of its own; a corner format's tile is a cell's shape centred on a corner
		terrainRows = [];
		// a dune's hex a pixel wider: the line its raised rim draws falls a pixel past its cell, where no other
		// piece of it could draw it (a corner format's tiles reach past the cell already)
		final near = (m:Array<Bool>, x:Int, y:Int) -> x >= 0 && y >= 0 && x < PITCH && y < PITCH && m[y * PITCH + x];
		final duneMask = [
			for (y in 0...PITCH) for (x in 0...PITCH)
				near(edgeMask, x, y) || near(edgeMask, x - 1, y) || near(edgeMask, x + 1, y) || near(edgeMask, x, y - 1) || near(edgeMask, x, y + 1)
		];
		for (a in terrainAutotiles(s)) {
			terrainRows.push(row);
			for (i in 0...a.count)
				slots.push({entry: null, frame: i, x: (i % PER) * PITCH, y: (row + Std.int(i / PER)) * PITCH, w: PITCH, h: PITCH,
					mask: a.own == "dune" && s.grid.kind == Hex ? duneMask : edgeMask,
					label: a.what + " #" + i, own: a.own, terrainPiece: true});
			row += Std.int((a.count + PER - 1) / PER);
		}
		// the fence's pieces (the isometric grid): a frame a cell wide and a pitch high, standing on the
		// bottom of its corner's box, its pixels the corner's diamond lifted `FENCE_UP`
		fenceRow = row;
		if (s.grid.kind == Isometric) {
			final cy = PITCH - h / 2 - FENCE_UP;
			final fenceMask = [
				for (y in 0...PITCH) for (x in 0...PITCH) Math.abs(x + 0.5 - w / 2) / (w / 2) + Math.abs(y + 0.5 - cy) / (h / 2) < 1
			];
			for (i in 0...16)
				slots.push({entry: null, frame: i, x: i * PITCH, y: row * PITCH, w: PITCH, h: PITCH, mask: fenceMask,
					label: "fence #" + i + " (joins " + dirs(i, ["N", "E", "S", "W"]) + ")", terrainPiece: false});
			row++;
		}
		atlasH = row * PITCH;
	}

	static function genSource(s:Setup, file:String):String {
		final b = new StringBuf();
		b.add('#genA atlas2("gen/' + file + '") {\n');
		for (sl in slots)
			if (sl.entry != null)
				b.add("    " + sl.entry + ": " + sl.x + ", " + sl.y + ", " + sl.w + ", " + sl.h + (sl.frame > 0 || sl.entry != "grass" ? ", index: " + sl.frame : "") + "\n");
		b.add("}\n");
		b.add('#genEdge autotile { format: ' + s.edge + ' tileSize: ' + PITCH + ' file: "gen/' + file + '" region: [0, 0, ' + (PER * PITCH) + ', ' + (edgeRows * PITCH) + '] }\n');
		final terrains = terrainAutotiles(s);
		b.add('#genCanopy autotile { format: ' + s.edge + ' tileSize: ' + PITCH + ' file: "gen/' + file + '" region: [0, ' + canopyRow * PITCH + ', '
			+ (PER * PITCH) + ', ' + Std.int((s.edgeCount + PER - 1) / PER) * PITCH + '] }\n');
		final heightEdges = new StringBuf();
		final heightTerrains = new StringBuf();
		var hi = 0;
		for (t in HEIGHTS)
			if (t != "grass") {
				final name = "genEdge" + t.charAt(0).toUpperCase() + t.substr(1);
				b.add('#' + name + ' autotile { format: ' + s.edge + ' tileSize: ' + PITCH + ' file: "gen/' + file + '" region: [0, ' + heightEdgeRows[hi] * PITCH
					+ ', ' + (PER * PITCH) + ', ' + (edgeRows * PITCH) + '] }\n');
				heightEdges.add('    edge ' + t + ': ' + name + '\n');
				heightTerrains.add('    terrain ' + t + ' { cells: "' + t + '" }\n');
				hi++;
			}
		for (i in 0...terrains.length) {
			final a = terrains[i];
			b.add('#' + a.name + ' autotile { format: ' + a.format + ' tileSize: ' + PITCH + ' file: "gen/' + file + '" region: [0, ' + terrainRows[i] * PITCH + ', '
				+ (PER * PITCH) + ', ' + Std.int((a.count + PER - 1) / PER) * PITCH + '] }\n');
		}
		if (s.grid.kind == Isometric)
			b.add('#genFence autotile { format: connect16 tileSize: ' + PITCH + ' file: "gen/' + file + '" region: [0, ' + fenceRow * PITCH + ', '
				+ (16 * PITCH) + ', ' + PITCH + '] }\n');
		final moved = s.terrainOffset == null ? '' : ' offset: 0, -' + s.terrainOffset;
		// where the ground does not fade, sand and dirt after the terrains of cells (`dithersGround`)
		final sandDirt = '    terrain sand { autotile: genSand' + moved + ' }\n    terrain dirt { autotile: genDirt' + moved + ' }\n';
		b.add('#gen tileset {\n    ' + s.gridLine + '\n    lift: ' + s.lift + '\n'
			+ (s.tileOffset == null ? '' : '    tileOffset: ' + s.tileOffset[0] + ', ' + s.tileOffset[1] + '\n')
			+ '    atlas: "genA"\n    edge: genEdge\n' + heightEdges.toString() + '    terrain grass { cells: "grass" }\n'
			+ (dithersGround(s) ? sandDirt + heightTerrains.toString() + '    terrain water { cells: "water" }\n'
				: heightTerrains.toString() + '    terrain water { cells: "water" }\n' + sandDirt)
			+ '    terrain dune { autotile: genDune }\n'
			+ '    terrain path { autotile: genPath over: true }\n'
			+ (s.grid.kind == Hex ? '    terrain river { autotile: genRiver over: true mouth: water }\n' : '')
			+ '    transition grass, sand { autotile: genShore }\n'
			+ riseLines(s) + '    cell door { draw: side }\n    cell duney { countsAs: dune }\n'
			+ (s.grid.kind == Isometric ? '    cell fence { autotile: genFence }\n' : '')
			+ (s.faces != null ? '' : '    platform canopy { edge: genCanopy rise any { side: "c" left: "cL" right: "cR" single: "c1" } }\n') + '}\n');
		return b.toString();
	}

	static function mapSource(s:Setup, name:String, c:GCase):String {
		final q = (a:Array<String>) -> [for (r in a) '"' + r + '"'].join(", ");
		final w = c.levels[0].length;
		final terrain = c.terrain != null ? c.terrain : fill(w, c.levels.length, ".");
		return "#" + name + " tilemap { tileset: gen size: " + w + ", " + c.levels.length
			+ ' legend { ".": grass, "~": water, "s": sand, "d": dirt, "p": grass + path, "q": dirt + path, "r": sand + path, "h": heath, "k": rock, "n": snow, "u": dune'
			+ (s.grid.kind == Hex ? ', "v": grass + river' : '') + ' } terrain: ['
			+ q(terrain) + "] " + (c.platform == true ? 'levels { legend { "c": 1 canopy, "C": 2 canopy } rows: [' + q(c.levels) + "] }" : "levels: [" + q(c.levels) + "]")
			+ (c.doors != null ? ' layer doors { legend { "D": door } rows: [' + q(c.doors) + '] }' : '')
			+ (c.things != null ? ' layer things { legend { "U": duney } rows: [' + q(c.things) + '] }' : '')
			+ (c.fences != null ? ' layer fences { on: corners legend { "+": fence } rows: [' + q(c.fences) + '] }' : '') + " }\n";
	}

	/** A slot's pixel's own colour in the ID atlas: the slot above 10 bits, v and u 5 bits each (a frame is at most 32 x 32), opaque. **/
	static inline function idColor(s:Int, u:Int, v:Int):Int
		return 0xFF000000 | (s << 10) | (v << 5) | u;

	/** An ID colour's slot, v and u (`s << 16 | v << 8 | u`); -1 for none. **/
	static function decode(c:Int):Int {
		if ((c >>> 24) != 0xFF)
			return -1;
		final s = (c >> 10) & 0x3FFF;
		return s < slots.length ? (s << 16) | (((c >> 5) & 31) << 8) | (c & 31) : -1;
	}

	// ======================= drawing =======================

	/** Where a case's map is drawn in its picture, and the picture's size. **/
	static function frameOf(s:Setup, map:TileMap):{ox:Float, oy:Float, w:Int, h:Int} {
		final b = s.grid.bounds(0, 0, map.width, map.height);
		var top = 0;
		for (y in 0...map.height)
			for (x in 0...map.width)
				top = Std.int(Math.max(top, map.levelAt(x, y)));
		final pad = 4;
		final above = top * s.lift + PITCH;
		return {
			ox: -b.xMin + pad,
			oy: -b.yMin + pad + above,
			w: Std.int(Math.ceil(b.width)) + pad * 2,
			h: Std.int(Math.ceil(b.height)) + pad * 2 + above
		};
	}

	/** The map drawn: every chunk again, or with `whole` false only those a change made dirty (as a game's frame does). **/
	static function drawMap(map:TileMap, fr:{ox:Float, oy:Float, w:Int, h:Int}, whole = true):hxd.Pixels {
		final scene = new h2d.Scene();
		final holder = new h2d.Object(scene);
		holder.addChild(map);
		map.x = fr.ox;
		map.y = fr.oy;
		map.cullNone();
		if (whole)
			map.redraw();
		// a new scene counts its frames from 0 again: a map synced in the last one at the same frame
		// would be skipped (Object.sync), its dirty chunks never drawn
		@:privateAccess map.lastFrame = -1;
		scene.syncOnly(0);
		final tex = new h3d.mat.Texture(fr.w, fr.h, [Target]);
		tex.clear(0, 0);
		holder.drawTo(tex);
		final px = tex.capturePixels();
		tex.dispose();
		px.convert(BGRA);
		map.remove();
		scene.dispose();
		return px;
	}

	#if sys
	/**
		A case drawn again with the ID atlas, against the same built fresh and drawn whole: in chunks of
		`MapEdits.CHUNK` cells (`chunks`), and in such chunks changed by the setters into a mix with the
		next case of its size (`mixedOf`) and back, each time drawing only the chunks the change made dirty
		(`changes`): against the mix built fresh, then against the case.
	**/
	static function redrawn(s:Setup, b1:MultiAnimBuilder, b2:MultiAnimBuilder, cats:Array<GCategory>, ci:Int, k:Int, fr:{ox:Float, oy:Float, w:Int, h:Int}, tiles:hxd.Pixels,
			chunks:Redrawn, changes:Redrawn):Void {
		final cat = cats[ci];
		final c = cat.cases[k];
		final name = "c" + ci + "_" + k;
		final fresh = drawMap(b1.buildTilemap(name), fr);
		function tally(r:Redrawn, pic:hxd.Pixels, what:String) {
			final d = MapEdits.compare(fresh, pic, 0, 0, fr.w, fr.h, tiles);
			r.cases++;
			r.px += fr.w * fr.h;
			r.bad += d.bad;
			if (d.bad == 0) {
				r.exact++;
				return;
			}
			Tile3D.log("  " + s.id + " " + what + " " + cat.id + " #" + k + " (" + c.label + "): " + d.bad + " px");
			if (r.worst.length < SHOWN || d.bad > r.worst[r.worst.length - 1].bad) {
				r.worst.push({label: cat.title + ": " + c.label + "\n" + c.levels.join("\n"), bad: d.bad, tiles: tiles, diff: d.diff, z: fr.w > 300 ? 2 : 3});
				r.worst.sort((a, b) -> b.bad - a.bad);
				if (r.worst.length > SHOWN)
					r.worst.pop();
			}
		}
		final map = b1.buildTilemap(name);
		map.setChunkSize(MapEdits.CHUNK);
		tally(chunks, drawMap(map, fr), "chunks");
		final m = mixedOf(cat, k);
		if (m == null)
			return;
		// the mix built fresh: a map the setters cannot make (a ramp left hanging) is no case
		var freshMix:hxd.Pixels;
		try {
			freshMix = drawMap(b1.buildTilemap("m" + ci + "_" + k), fr);
		} catch (e:Dynamic) {
			Tile3D.log("  " + s.id + " changes " + cat.id + " #" + k + " (" + c.label + "): the mix does not build: " + Std.string(e));
			return;
		}
		final w = c.levels[0].length, h = c.levels.length;
		final terrain = c.terrain ?? fill(w, h, ".");
		final terrain2 = m.terrain ?? fill(w, h, ".");
		var toMix:Null<hxd.Pixels> = null;
		try {
			MapEdits.levels(map, c.levels, m.levels);
			MapEdits.terrain(map, terrain, terrain2);
			if (c.doors != null)
				MapEdits.layer(map, "doors", c.doors, m.doors);
			if (c.things != null)
				MapEdits.layer(map, "things", c.things, m.things);
			if (c.fences != null)
				MapEdits.corners(map, "fences", c.fences, m.fences);
			toMix = drawMap(map, fr, false);
			MapEdits.levels(map, m.levels, c.levels);
			MapEdits.terrain(map, terrain2, terrain);
			if (c.doors != null)
				MapEdits.layer(map, "doors", m.doors, c.doors);
			if (c.things != null)
				MapEdits.layer(map, "things", m.things, c.things);
			if (c.fences != null)
				MapEdits.corners(map, "fences", m.fences, c.fences);
		} catch (e:Dynamic) {
			Tile3D.log("  " + s.id + " changes " + cat.id + " #" + k + " (" + c.label + "): could not change: " + Std.string(e));
		}
		final back = drawMap(map, fr, false);
		// both ways: into the mix (as it is built fresh) and back (as the case is)
		final there = toMix == null ? {bad: fr.w * fr.h, diff: null} : MapEdits.compare(freshMix, toMix, 0, 0, fr.w, fr.h);
		final d = MapEdits.compare(fresh, back, 0, 0, fr.w, fr.h, tiles);
		final bad = there.bad + d.bad;
		changes.cases++;
		changes.px += fr.w * fr.h * 2;
		changes.bad += bad;
		if (bad == 0) {
			changes.exact++;
			return;
		}
		Tile3D.log("  " + s.id + " changes " + cat.id + " #" + k + " (" + c.label + "): " + there.bad + " px into the mix, " + d.bad + " px back");
		// a failure into the mix shown on the mix in captured art, one back on the case
		final intoMix = there.bad > 0 && toMix != null;
		final shown = intoMix ? drawMap(b2.buildTilemap("m" + ci + "_" + k), fr) : tiles;
		final diff = intoMix ? MapEdits.compare(freshMix, toMix, 0, 0, fr.w, fr.h, shown).diff : d.diff;
		if (changes.worst.length < SHOWN || bad > changes.worst[changes.worst.length - 1].bad) {
			changes.worst.push({label: cat.title + ": " + c.label + (intoMix ? " (into the mix)" : " (back)") + "\n" + c.levels.join("\n") + "\nmix:\n"
				+ m.levels.join("\n"), bad: bad, tiles: shown, diff: diff, z: fr.w > 300 ? 2 : 3});
			changes.worst.sort((a, b) -> b.bad - a.bad);
			if (changes.worst.length > SHOWN)
				changes.worst.pop();
		}
	}
	/** The categories the collision check reads on these grids: raised cells and hills. **/
	static final COLLIDE_CATEGORIES = ["raised", "raised3", "hills"];

	/**
		Collision against the 3D on a lifted grid, per cell and level, at the cell's middle: a walker
		stands on a cell at its level when the engine says so (`levelAt`, and `solidAt` for that level
		clear, from the rises' `collide: full`) where the 3D has a top at that height there; and a raised
		cell with a side (`sideAt`) stops a walker of every level below it, as the 3D's solid does. A
		lifted map draws a raised cell's side on the cell itself, so its shape is for what is below it:
		on its top a walker stands. (A raised cell with no side, among others as high, is not reached
		from below and gives nothing.)
	**/
	static function collision(s:Setup, b2:MultiAnimBuilder, cats:Array<GCategory>, sec:StringBuf, summary:StringBuf, results:Array<CheckResult>):Void {
		var mx0 = 0.0, my0 = 0.0;
		final n = s.cell.length >> 1;
		for (k in 0...n) {
			mx0 += s.cell[k * 2] / n;
			my0 += s.cell[k * 2 + 1] / n;
		}
		final tx = s.tileOffset == null ? 0 : s.tileOffset[0], ty = s.tileOffset == null ? 0 : s.tileOffset[1];
		for (ci in 0...cats.length) {
			final cat = cats[ci];
			if (!COLLIDE_CATEGORIES.contains(cat.id))
				continue;
			var exact = 0, compared = 0, bad = 0;
			final wrong = new StringBuf();
			var listed = 0;
			for (k in 0...cat.cases.length) {
				final map = b2.buildTilemap("c" + ci + "_" + k);
				final fr = frameOf(s, map);
				final m = model(s, map, fr, false);
				var caseBad = 0;
				for (cy in 0...map.height)
					for (cx in 0...map.width) {
						final x = s.grid.pixelX(cx, cy) + mx0, y = s.grid.pixelY(cx, cy) + my0;
						var z = 0.0;
						for (sol in m.solids)
							if (sol.z1 > z && inside(sol.foot, x + fr.ox + tx, y + fr.oy + ty))
								z = sol.z1;
						final top = Math.round(z / s.lift);
						final level = map.levelAt(cx, cy);
						final rim = map.sideAt(cx, cy) > 0;
						for (L in 0...top + 1) {
							final stands = level == L && !map.solidAt(x, y, L);
							final ok = L == top ? stands : !rim || map.solidAt(x, y, L);
							compared++;
							if (!ok) {
								caseBad++;
								if (listed < SHOWN) {
									listed++;
									wrong.add('<li>' + esc(cat.cases[k].label) + ': cell ' + cx + ', ' + cy + ' (level ' + level + '), a walker ' + L + ' up '
										+ (L == top ? 'cannot stand on its top' : 'goes through its side') + '</li>');
								}
							}
						}
					}
				bad += caseBad;
				if (caseBad == 0)
					exact++;
			}
			final id = "collide-" + cat.id;
			final pct = compared == 0 ? 100.0 : Math.floor(10000.0 * (compared - bad) / compared) / 100;
			sec.add('<h3 id="' + s.id + '-' + id + '">Collision: ' + esc(cat.title) + '</h3><p>Per cell and level, at the cell\'s middle: a walker stands on a cell at its level '
				+ '(levelAt, solidAt clear, the rises\' collide: full) where the 3D has a top at that height; a raised cell with a side stops a walker of every level below it. '
				+ '<b>' + exact + ' of ' + cat.cases.length + ' cases exact; ' + pct + '% of cells and levels the same.</b></p>'
				+ (listed > 0 ? '<ul>' + wrong.toString() + '</ul>' : ''));
			summary.add('collision ' + cat.title + ' ' + exact + '/' + cat.cases.length + ' exact; ');
			results.push({grid: s.id, category: id, exact: exact, cases: cat.cases.length, pct: pct});
		}
	}

	#end

	/**
		What the changes check changes a case into: its levels where both are ground (digits) the next
		case of its size's, that case's terrain and doors; null when no other case has its size.
	**/
	static function mixedOf(cat:GCategory, k:Int):Null<GCase> {
		final c = cat.cases[k];
		final w = c.levels[0].length, h = c.levels.length;
		for (j in 1...cat.cases.length) {
			final o = cat.cases[(k + j) % cat.cases.length];
			if (o.levels.length == h && o.levels[0].length == w) {
				final levels = MapEdits.mix(c.levels, o.levels, MapEdits.isDigit);
				return {
					label: c.label + ", mixed",
					levels: levels,
					// a terrain a level: the mix's levels'
					terrain: c.byLevel == true ? byLevel(levels) : o.terrain ?? fill(w, h, "."),
					doors: c.doors == null ? null : o.doors ?? fill(w, h, " "),
					things: c.things == null ? null : o.things ?? fill(w, h, " "),
					fences: c.fences == null ? null : o.fences ?? fill(w + 1, h + 1, " "),
					platform: c.platform,
				};
			}
		}
		return null;
	}

	#if sys
	/** The chunks and changes checks' section of the report, and their results. **/
	static function redrawnSection(s:Setup, sec:StringBuf, results:Array<CheckResult>, chunks:Redrawn, changes:Redrawn):Void {
		for (e in [
			{id: "chunks", r: chunks, title: "Chunks: every case in chunks of " + MapEdits.CHUNK + " cells",
				about: "Every case drawn with the ID atlas in chunks of " + MapEdits.CHUNK + " cells, against it drawn in one chunk."},
			{id: "changes", r: changes, title: "Changes: every case changed by the setters and back",
				about: "Every case, in chunks of " + MapEdits.CHUNK + " cells, changed by setLevel, setTerrain and setCell into a mix with the next case of its size "
					+ "(its levels where both are ground, its terrain and doors) and back, drawing only the chunks made dirty each time: "
					+ "against the mix built fresh, then against the case (ID atlas). Magenta: pixels that differ."},
		]) {
			final r = e.r;
			final pct = r.px == 0 ? 100.0 : Math.floor(10000.0 * (r.px - r.bad) / r.px) / 100;
			sec.add('<h3 id="' + s.id + '-' + e.id + '">' + esc(e.title) + '</h3><p>' + esc(e.about) + ' <b>' + r.exact + ' of ' + r.cases
				+ ' cases exact; ' + pct + '% of pixels the same.</b></p><div class="grid">');
			for (i in 0...r.worst.length) {
				final w = r.worst[i];
				final base = s.id + "-" + e.id + "-" + i;
				save(scaled(w.tiles, w.z), base + "-tiles.png");
				save(scaled(w.diff, w.z), base + "-diff.png");
				sec.add('<div class="card flag"><div class="lab">' + esc(w.label) + '  <b>' + w.bad + ' px</b></div><div class="imgs">'
					+ '<figure><img src="' + base + '-tiles.png"><figcaption>built fresh (captured art)</figcaption></figure>'
					+ '<figure><img src="' + base + '-diff.png"><figcaption>different pixels</figcaption></figure></div></div>');
			}
			sec.add('</div>');
			results.push({grid: s.id, category: e.id, exact: r.exact, cases: r.cases, pct: pct});
		}
	}
	#end

	/** A colour as `Model3D` draws it on a line: half as bright. **/
	static function lineOf(c:Int):Int
		return 0xFF000000 | (Std.int(((c >> 16) & 255) * 0.5) << 16) | (Std.int(((c >> 8) & 255) * 0.5) << 8) | Std.int((c & 255) * 0.5);

	/** The pixels of a case's cells that count as a terrain (`countsAs:`) and a pixel around them, null for none. **/
	static function countedPixels(s:Setup, map:TileMap, fr:{ox:Float, oy:Float, w:Int, h:Int}, c:GCase):Null<Array<Bool>> {
		if (c.things == null)
			return null;
		final tx = s.tileOffset == null ? 0 : s.tileOffset[0], ty = s.tileOffset == null ? 0 : s.tileOffset[1];
		final out = [for (_ in 0...fr.w * fr.h) false];
		for (cy in 0...map.height)
			for (cx in 0...map.width)
				if (map.cellAt("things", cx, cy) == "duney") {
					final poly = shifted(s.cell, s.grid.pixelX(cx, cy) + fr.ox + tx, s.grid.pixelY(cx, cy) + fr.oy + ty);
					for (y in 0...fr.h)
						for (x in 0...fr.w)
							// the line its raised rim draws falls a pixel past it: that too
							if (inside(poly, x + 0.5, y + 0.5) || inside(poly, x - 0.5, y + 0.5) || inside(poly, x + 1.5, y + 0.5)
								|| inside(poly, x + 0.5, y - 0.5) || inside(poly, x + 0.5, y + 1.5))
								out[y * fr.w + x] = true;
				}
		return out;
	}

	/** The 3D of a case's map; `levels` the report's level view (`Model.levelPrism`), never compared. **/
	static function model(s:Setup, map:TileMap, fr:{ox:Float, oy:Float, w:Int, h:Int}, ground:Bool, levels = false):Model {
		final m = new Model();
		// sides banded a line a level; their feet shaded where a rise for each face draws its foot (`foot: yes`):
		// one toward down is one piece for every face below, its foot on the lowest neighbour's band alone
		m.footShade = s.faces != null;
		// a ground past the map's border, so no line is drawn where the map ends: a hair below the cells,
		// so they win where they are (too little for a line)
		if (ground)
			m.flat([-1000.0, -1000.0, 3000.0, -1000.0, 3000.0, 3000.0, -1000.0, 3000.0], -0.02, GRASS, 1);
		for (cy in 0...map.height)
			for (cx in 0...map.width) {
				final L = map.levelAt(cx, cy);
				// every frame moved by the tileset's tileOffset: the solids with them
				final tx = s.tileOffset == null ? 0 : s.tileOffset[0], ty = s.tileOffset == null ? 0 : s.tileOffset[1];
				final poly = shifted(s.cell, s.grid.pixelX(cx, cy) + fr.ox + tx, s.grid.pixelY(cx, cy) + fr.oy + ty);
				// each terrain a flat cut to its cells, an overlay's over its ground's: no line between them
				final overlays = map.overlaysAt(cx, cy);
				if (overlays.contains("river")) {
					m.flat(poly, 0, terrainColor(map.drawnTerrainAt(cx, cy)), 1);
					river(s, map, cx, cy, poly, m);
					continue;
				}
				final top = terrainColor(overlays.length > 0 ? overlays[overlays.length - 1] : map.drawnTerrainAt(cx, cy));
				final terrain = map.drawnTerrainAt(cx, cy);
				// the map's own pixels of a world point: where the cells are, with the frame's and the tiles' offsets taken off
				final mx = fr.ox + tx, my = fr.oy + ty;
				// the ground in front of a side, where its foot is shaded: the level of the cell across it
				final footOf = (fx:Float, fy:Float, nx:Float, ny:Float) -> {
					var z = 0.0;
					for (n in neighbours(s, cx, cy))
						if (map.inside(n.x, n.y)
							&& inside(shifted(s.cell, s.grid.pixelX(n.x, n.y) + mx, s.grid.pixelY(n.x, n.y) + my), fx + nx, fy + ny))
							z = map.levelAt(n.x, n.y) * s.lift;
					[z];
				};
				// a dune stands a hair above the ground (a line where it meets what is not dune); a cell that counts
				// as one is seen as it; the same dune on the ground under it fills the sliver its raised top leaves
				// at its front
				if (L == 0 && overlays.length == 0 && (terrain == "dune" || map.cellAt("things", cx, cy) == "duney")) {
					m.flat(poly, 0, terrainColor("dune"), 1);
					m.flat(poly, MOUND, terrainColor("dune"), 1);
				}
				else if (L == 0)
					groundLayers(s, m, map, cx, cy, poly, mx, my, terrain, overlays);
				else if (levels)
					m.levelPrism(poly, L, s.lift, 1);
				else if (map.platformAt(cx, cy) != null)
					m.prism(poly, 0, L * s.lift, CANOPY, BARK, 1, s.lift, footOf);
				else {
					final at = m.faces.length;
					// a door is one picture a level in the side's place, with no foot of its own
					final shade = m.footShade;
					if (map.cellAt("doors", cx, cy) == "door")
						m.footShade = false;
					m.prism(poly, 0, L * s.lift, top, WALL, 1, s.lift, footOf);
					m.footShade = shade;
					// the top fades into the level below's terrain where a lower cell is beside (the map's edge
					// counted level 0), as its edge piece knows: a higher one is no rim
					final under = fadeTo(terrain);
					if (under >= 0) {
						final o = outlines(s, cx, cy);
						final lower = (x:Int, y:Int) -> !map.inside(x, y) || map.levelAt(x, y) < L;
						m.faces[at].pattern = (wx, wy) -> {
							final x = wx - mx, y = wy - my;
							final k = reachOf(o.own, o.around, x, y, lower);
							k > 0 && Dither.other(Math.floor(x), Math.floor(y), k) ? under : top;
						};
					}
				}
				if (!levels && L > 0 && map.cellAt("doors", cx, cy) == "door")
					door(s, m, L, s.grid.pixelX(cx, cy) + fr.ox + tx, s.grid.pixelY(cx, cy) + fr.oy + ty);
			}
		if (!levels)
			fences3D(s, map, fr, m);
		return m;
	}

	/**
		A layer of fences on corners in 3D: a post on each corner with one (the top of cell (x, y)'s
		diamond), standing on the highest cell about it, and a rail along each edge between two posts.
	**/
	static function fences3D(s:Setup, map:TileMap, fr:{ox:Float, oy:Float, w:Int, h:Int}, m:Model):Void {
		final tx = s.tileOffset == null ? 0 : s.tileOffset[0], ty = s.tileOffset == null ? 0 : s.tileOffset[1];
		final pointX = (x:Int, y:Int) -> s.grid.pixelX(x, y) + s.grid.tileWidth / 2 + fr.ox + tx;
		final pointY = (x:Int, y:Int) -> s.grid.pixelY(x, y) + fr.oy + ty;
		final standsAt = (x:Int, y:Int) -> {
			var l = 0;
			for (dy in -1...1)
				for (dx in -1...1)
					if (map.inside(x + dx, y + dy))
						l = Std.int(Math.max(l, map.levelAt(x + dx, y + dy)));
			l * s.lift;
		};
		for (y in 0...map.height + 1)
			for (x in 0...map.width + 1) {
				if (map.cornerCellAt("fences", x, y) != "fence")
					continue;
				final px = pointX(x, y), py = pointY(x, y), z = standsAt(x, y);
				m.box(px - 1.5, py - 1.5, px + 1.5, py + 1.5, z, z + 8, FENCE, FENCE, 1);
				for (d in [[1, 0], [0, 1]]) {
					final nx = x + d[0], ny = y + d[1];
					if (map.cornerCellAt("fences", nx, ny) != "fence" || standsAt(nx, ny) != z)
						continue;
					final qx = pointX(nx, ny), qy = pointY(nx, ny);
					m.prism([px, py - 1, qx, qy - 1, qx, qy + 1, px, py + 1], z + 4, z + 6, FENCE, FENCE, 1);
				}
			}
	}

	/**
		A ground cell in 3D: each terrain a flat cut to its cells, an overlay's over its ground's, no line
		between them. As the engine draws them, in layers: the highest terrain of cells at or under the
		cell's (grass, water) whole, then each dithered one up to the cell's own, each over every cell of
		it or after it, faded (nothing drawn: `Dither`) toward a cell before it; then the overlay, faded
		toward a cell without it. Each a hair above the last (too little for a line). Dirt and sand drawn n
		px up (`terrainOffset`): their cuts moved up as much, over the cells behind, the grass under them
		showing where they were, their pattern moved with them.
	**/
	static function groundLayers(s:Setup, m:Model, map:TileMap, cx:Int, cy:Int, poly:Array<Float>, mx:Float, my:Float, terrain:Null<String>,
			overlays:Array<String>):Void {
		if (s.terrainOffset != null) {
			// flat cuts, nothing faded: dirt and sand drawn n px up, their cut moved up as much, a hair above
			// the ground (too little for a line), over the cells behind; the grass under it shows where it was
			final top = terrainColor(overlays.length > 0 ? overlays[overlays.length - 1] : terrain);
			if (terrain == "dirt" || terrain == "sand") {
				m.flat(poly, 0, GRASS, 1);
				m.flat(shifted(poly, 0, -s.terrainOffset), 0.01, top, 1);
			} else
				m.flat(poly, 0, top, 1);
			return;
		}
		final g = Std.int(Math.max(0, GROUND.indexOf(terrain ?? "grass")));
		var b = g;
		while (b > 0 && dithered(s, b))
			b--;
		// the ground not fading (`dithersGround`), the cell's own terrain whole
		m.flat(poly, 0, terrainColor(dithersGround(s) ? GROUND[b] : terrain), 1);
		final o = outlines(s, cx, cy);
		final groundAt = (x:Int, y:Int) -> map.inside(x, y) ? GROUND.indexOf(map.drawnTerrainAt(x, y) ?? "grass") : 0;
		for (t in b + 1...g + 1) {
			final moved = s.terrainOffset != null ? s.terrainOffset : 0;
			final colour = terrainColor(GROUND[t]);
			final below = (x:Int, y:Int) -> groundAt(x, y) < t;
			m.flatPattern(shifted(poly, 0, -moved), (moved > 0 ? 0.01 : 0) + 0.001 * t, colour, 1, (wx, wy) -> {
				final x = wx - mx, y = wy - my + moved;
				final k = reachOf(o.own, o.around, x, y, below);
				k > 0 && Dither.other(Math.floor(x), Math.floor(y), k) ? -1 : colour;
			});
		}
		for (ov in overlays) {
			final colour = terrainColor(ov);
			final without = (x:Int, y:Int) -> !map.inside(x, y) || !map.overlaysAt(x, y).contains(ov);
			m.flatPattern(poly, 0.004, colour, 1, (wx, wy) -> {
				final x = wx - mx, y = wy - my;
				final k = reachOf(o.own, o.around, x, y, without);
				k > 0 && Dither.other(Math.floor(x), Math.floor(y), k) ? -1 : colour;
			});
		}
	}

	static inline var DOOR = 0x4A2E18;

	/**
		A door cell's openings in 3D: the engine draws one picture a level in place of the side, over every
		face of the lower outline, so an opening on each of those faces in every level band: the middle
		two fifths of the face and of the band. Not standing on the band's foot: one picture serves the
		bottom band (whose foot meets the ground, a fold with no line) and the bands above (whose foot meets
		wall, a line), so it borders wall all round; with less margin a slanted face's opening, stepped
		2:1, touched the ground in front or crossed into the next band's piece. A slab a tenth of a pixel
		south of the wall (its depth 0.2 nearer on any face: enough for its outline). A face the 3D shows
		edge-on (a hex's upright side) gets none. Faces toward a neighbour as high are hidden in 3D as in
		the tiles.
	**/
	static function door(s:Setup, m:Model, L:Int, x:Float, y:Float):Void {
		final lo = shifted(s.lower, x, y + 0.1);
		var i = 0;
		while (i + 3 < lo.length) {
			final ax = lo[i], ay = lo[i + 1], bx = lo[i + 2], by = lo[i + 3];
			i += 2;
			if (Math.abs(bx - ax) < 1e-6)
				continue;
			final px = ax + (bx - ax) * 0.3, py = ay + (by - ay) * 0.3;
			final qx = ax + (bx - ax) * 0.7, qy = ay + (by - ay) * 0.7;
			for (k in 0...L)
				m.wall(px, py, qx, qy, (k + 0.3) * s.lift, (k + 0.7) * s.lift, (px + qx) / 2, (py + qy) / 2 - 1, DOOR, 2);
		}
	}

	/**
		A river cell in 3D: a band 8 px wide from the cell's centre to the middle of each side whose
		neighbour is river, and one side more into the water where it ends there (`mouth:`): a cell with
		at most one river neighbour beside water opens toward the water side most nearly opposite that
		neighbour (any, with none), the first from the top clockwise on a tie. A lone cell a pool.
	**/
	static function river(s:Setup, map:TileMap, cx:Int, cy:Int, poly:Array<Float>, m:Model):Void {
		final isRiver = (x:Int, y:Int) -> map.inside(x, y) && map.overlaysAt(x, y).contains("river");
		final isWater = (x:Int, y:Int) -> map.inside(x, y) && map.terrainAt(x, y) == "water";
		final sides = [for (d in 0...6) isRiver(s.grid.neighbourX(cx, cy, d), s.grid.neighbourY(cx, cy, d))];
		final count = Lambda.count(sides, b -> b);
		if (count <= 1) {
			final from = sides.indexOf(true);
			var best = -1, bestKey = 99;
			for (d in 0...6)
				if (isWater(s.grid.neighbourX(cx, cy, d), s.grid.neighbourY(cx, cy, d))) {
					final off = from < 0 ? 0 : Std.int(Math.abs(((d - (from + 3)) % 6 + 9) % 6 - 3));
					if (off < bestKey) {
						bestKey = off;
						best = d;
					}
				}
			if (best >= 0)
				sides[best] = true;
		}
		var ox = 0.0, oy = 0.0;
		for (i in 0...6) {
			ox += poly[i * 2] / 6;
			oy += poly[i * 2 + 1] / 6;
		}
		final hw = 4.0, z = 0.01, col = terrainColor("river");
		inline function clipped(band:Array<Float>):Array<Float> {
			var out = band;
			for (i in 0...6) {
				final j = (i + 1) % 6;
				out = Model.clip(out, poly[i * 2], poly[i * 2 + 1], poly[j * 2], poly[j * 2 + 1], ox, oy);
			}
			return out;
		}
		final pool = [for (k in 0...12) for (c in [ox + Math.cos(k * Math.PI / 6) * hw, oy + Math.sin(k * Math.PI / 6) * hw]) c];
		m.flat(pool, z, col, 1);
		for (d in 0...6)
			if (sides[d]) {
				final j = (d + 1) % 6;
				final mx = (poly[d * 2] + poly[j * 2]) / 2, my = (poly[d * 2 + 1] + poly[j * 2 + 1]) / 2;
				final len = Math.sqrt((mx - ox) * (mx - ox) + (my - oy) * (my - oy));
				final ux = (mx - ox) / len, uy = (my - oy) / len, nx = -uy * hw, ny = ux * hw;
				final ex = mx + ux * 8, ey = my + uy * 8;
				final band = clipped([ox + nx, oy + ny, ex + nx, ey + ny, ex - nx, ey - ny, ox - nx, oy - ny]);
				if (band.length >= 6)
					m.flat(band, z, col, 1);
			}
	}

	#if sys
	static function save(px:hxd.Pixels, file:String):Void
		sys.io.File.saveBytes(OUT + "/" + file, px.toPNG());

	static function scaled(src:hxd.Pixels, k:Int):hxd.Pixels {
		final out = hxd.Pixels.alloc(src.width * k, src.height * k, BGRA);
		for (y in 0...out.height)
			for (x in 0...out.width)
				out.setPixel(x, y, src.getPixel(Std.int(x / k), Std.int(y / k)));
		return out;
	}

	static function esc(s:String):String
		return StringTools.htmlEscape(s, true);

	// ======================= running it =======================

	function check(results:Array<CheckResult>):Void {
		sys.FileSystem.createDirectory(OUT);
		sys.FileSystem.createDirectory(RES + "/gen");
		final page = new StringBuf();
		final toc = new StringBuf();
		// `--grid=<id>` runs that setup alone (while working on one)
		var only:Null<String> = null;
		for (a in Sys.args())
			if (StringTools.startsWith(a, "--grid="))
				only = a.substr(7);
		for (s in setups().concat(moreSetups()))
			if (only == null || s.id == only)
				runSetup(s, page, toc, results);
		final html = '<!DOCTYPE html><html><head><meta charset="utf-8"><title>Isometric and hex tiles captured from 3D</title><style>
body{background:#1b1d22;color:#ddd;font:14px/1.4 system-ui,sans-serif;margin:24px}
h1{font-size:22px}h2{font-size:20px;margin-top:40px;border-bottom:1px solid #555;padding-bottom:4px}h3{font-size:16px;margin-top:26px}
.grid{display:flex;flex-wrap:wrap;gap:14px}
.card,.piece{background:#26292f;border:1px solid #383c44;border-radius:6px;padding:8px;max-width:100%}
.card.flag,.piece{border-color:#b8863b}
.lab{font:12px ui-monospace,monospace;color:#9fc;margin-bottom:6px;white-space:pre}
.lab b{color:#fc9}
.imgs{display:flex;gap:10px;align-items:flex-start;flex-wrap:wrap}
figure{margin:0}figcaption{font-size:11px;color:#999;text-align:center}
img{image-rendering:pixelated;background:#14161a;display:block}
.small{font-size:12px;color:#8a8f99}
</style></head><body><h1>Isometric and hex tiles captured from 3D</h1>
<p>As on the square grid: every pixel of every piece (the level edge autotile, the ground, the side pieces a band of a level each) gets a colour of its own; the engine draws every case with it, so each screen pixel says which piece and which of its pixels is there. That pixel takes the colour the 3D has there most often; then the engine draws every case with the captured pieces and each pixel is compared with the 3D. Raised cells are lifted 8 px a level (other lifts below) and show their own faces: a rise toward down, one piece for every face below, a level each; or below, a rise for each face.</p><ul>'
			+ toc.toString() + '</ul>' + page.toString() + '</body></html>';
		sys.io.File.saveContent(OUT + "/index.html", html);
	}

	function runSetup(s:Setup, page:StringBuf, toc:StringBuf, results:Array<CheckResult>):Void {
		layout(s);
		Tile3D.log(s.id + ": " + slots.length + " slots, atlas " + (PER * PITCH) + " x " + atlasH + ", side frames " + s.grid.tileWidth + " x " + sideH);
		final W = PER * PITCH;
		final ids = hxd.Pixels.alloc(W, atlasH, BGRA);
		for (y in 0...atlasH)
			for (x in 0...W)
				ids.setPixel(x, y, 0);
		for (i in 0...slots.length) {
			final sl = slots[i];
			for (y in 0...sl.h)
				for (x in 0...sl.w)
					if (sl.mask[y * sl.w + x])
						ids.setPixel(sl.x + x, sl.y + y, idColor(i, x, y));
		}
		final idFile = s.id + "-ids.png";
		final genFile = s.id + "-gen.png";
		sys.io.File.saveBytes(RES + "/gen/" + idFile, ids.toPNG());

		final cats = categories(s);
		// the openings' doors, where the engine draws the side's middle (a map of each candidate, built once)
		for (cat in cats)
			if (cat.probe == true) {
				final b = new StringBuf();
				b.add("version: 1.0\n");
				b.add(genSource(s, idFile));
				for (k in 0...cat.cases.length)
					b.add(mapSource(s, "p" + k, cat.cases[k]));
				final probe = MultiAnimBuilder.load(byte.ByteData.ofString(b.toString()), bh.test.TestResourceLoader.createLoader(false), s.id + "-probe.manim");
				cat.cases = placeDoors(s, cat.cases, probe);
			}
		// every case's map in one source; with `mixes` what the changes check makes of each too (`mixedOf`)
		function source(file:String, mixes = false):String {
			final b = new StringBuf();
			b.add("version: 1.0\n");
			b.add(genSource(s, file));
			for (ci in 0...cats.length)
				for (k in 0...cats[ci].cases.length) {
					b.add(mapSource(s, "c" + ci + "_" + k, cats[ci].cases[k]));
					final m = mixes ? mixedOf(cats[ci], k) : null;
					if (m != null)
						b.add(mapSource(s, "m" + ci + "_" + k, m));
				}
			return b.toString();
		}
		final src1 = source(idFile, true);
		sys.io.File.saveContent(OUT + "/" + s.id + ".manim", src1);
		final loader = bh.test.TestResourceLoader.createLoader(false);
		final b1 = MultiAnimBuilder.load(byte.ByteData.ofString(src1), loader, s.id + ".manim");

		// a category's votes (slot -> uv -> 3D colour -> pixels) and placements, read again as layers are peeled
		final catVotes:Array<Array<Map<Int, Map<Int, Int>>>> = [];
		final catInstances:Array<Array<Instance>> = [];
		final fronts:Array<Array<hxd.Pixels>> = [];
		final hasTerrain = [for (cat in cats) Lambda.exists(cat.cases, c -> c.terrain != null)];
		function read(ci:Int, builder:MultiAnimBuilder, first:Bool):Void {
			final cat = cats[ci];
			final votes:Array<Map<Int, Map<Int, Int>>> = [for (_ in slots) new Map()];
			final instances:Array<Instance> = [];
			for (k in 0...cat.cases.length) {
				final map = builder.buildTilemap("c" + ci + "_" + k);
				final fr = frameOf(s, map);
				final idPx = drawMap(map, fr);
				if (first) {
					final front = Raster.render(model(s, map, fr, true), new View(false, 1), fr.w, fr.h).toPixels();
					// flat terrains are compared on the map's cells alone: a corner format's tiles reach past its border
					final cellsOnly = cat.cases[k].terrain != null ? Raster.render(model(s, map, fr, false), new View(false, 1), fr.w, fr.h).toPixels() : null;
					for (py in 0...fr.h)
						for (px in 0...fr.w)
							if ((idPx.getPixel(px, py) >>> 24) == 0 || (cellsOnly != null && (cellsOnly.getPixel(px, py) >>> 24) == 0))
								front.setPixel(px, py, 0);
					if (fronts.length <= ci)
						fronts.push([]);
					fronts[ci].push(front);
				}
				final front = fronts[ci][k];
				// the terrains the case has a cell of: a ground terrain's autotile reads every later terrain's
				// cells as its own, so it is drawn under them (dirt under a dune) where the 3D has none; a
				// terrain's piece learns from the cases with a cell of its terrain alone
				final present = new Map<String, Bool>();
				for (cy in 0...map.height)
					for (cx in 0...map.width) {
						final t = map.drawnTerrainAt(cx, cy);
						if (t != null) present.set(t, true);
						for (o in map.overlaysAt(cx, cy)) present.set(o, true);
					}
				final byOrigin = new Map<Int, Instance>();
				for (py in 0...fr.h)
					for (px in 0...fr.w) {
						final code = decode(idPx.getPixel(px, py));
						if (code < 0)
							continue;
						final si = code >> 16, u = code & 0xFF, v = (code >> 8) & 0xFF;
						var f = front.getPixel(px, py);
						// a terrain's piece: its terrain's own colour where the 3D has it (or its line, where a
						// dune stands above what is beside it), else none (what is under it shows); a
						// transition's whatever the 3D has
						final sl = slots[si];
						if (sl.terrainPiece && sl.own != null && !present.exists(sl.own))
							continue;
						if (sl.terrainPiece && sl.own != null && f != (0xFF000000 | terrainColor(sl.own)) && f != lineOf(terrainColor(sl.own)))
							f = 0;
						var m = votes[si].get(v << 8 | u);
						if (m == null) {
							m = new Map();
							votes[si].set(v << 8 | u, m);
						}
						m.set(f, (m.exists(f) ? m.get(f) : 0) + 1);
						// the piece and where its frame's corner landed (a frame starts at most a pitch left of or above the picture)
						final key = (si << 22) | ((px - u + PITCH) << 11) | (py - v + PITCH);
						var inst = byOrigin.get(key);
						if (inst == null) {
							inst = {s: si, ox: px - u, oy: py - v, where: cat.id + ' "' + cat.cases[k].label + '"', uv: [], colour: []};
							byOrigin.set(key, inst);
							instances.push(inst);
						}
						inst.uv.push(v << 8 | u);
						inst.colour.push(f);
					}
			}
			if (catVotes.length <= ci) {
				catVotes.push(votes);
				catInstances.push(instances);
			} else {
				catVotes[ci] = votes;
				catInstances[ci] = instances;
			}
			Tile3D.log("  " + cat.id + ": " + cat.cases.length + " cases read");
		}
		function merged():Array<Map<Int, Map<Int, Int>>> {
			final all:Array<Map<Int, Map<Int, Int>>> = [for (_ in slots) new Map()];
			for (cv in catVotes)
				for (i in 0...slots.length)
					for (uv => m in cv[i]) {
						var to = all[i].get(uv);
						if (to == null) {
							to = new Map();
							all[i].set(uv, to);
						}
						for (c => n in m)
							to.set(c, (to.exists(c) ? to.get(c) : 0) + n);
					}
			return all;
		}
		for (ci in 0...cats.length)
			read(ci, b1, true);
		// A terrain's piece is clear where it leaves what is under it showing, and what shows there was
		// under it when it was read: the pixels voted clear are cleared from the ID atlas and the
		// terrains read again, until no more are (a lower piece's pixels then voted where they show)
		final cleared = new Map<Int, Bool>();
		var votes = merged();
		for (round in 0...4) {
			var more = 0;
			for (i in 0...slots.length) {
				if (!slots[i].terrainPiece)
					continue;
				for (uv => m in votes[i]) {
					var bc = 0, bn = -1;
					for (c => n in m)
						if (n > bn) {
							bn = n;
							bc = c;
						}
					final key = (i << 16) | uv;
					if (bc == 0 && !cleared.exists(key)) {
						cleared.set(key, true);
						ids.setPixel(slots[i].x + (uv & 0xFF), slots[i].y + (uv >> 8), 0);
						more++;
					}
				}
			}
			if (more == 0)
				break;
			Tile3D.log("  peeling " + (round + 1) + ": " + more + " terrain pixels cleared");
			final peelFile = s.id + "-ids-peel.png";
			sys.io.File.saveBytes(RES + "/gen/" + peelFile, ids.toPNG());
			final bp = MultiAnimBuilder.load(byte.ByteData.ofString(source(peelFile)), loader, s.id + "-peel.manim");
			for (ci in 0...cats.length)
				if (hasTerrain[ci])
					read(ci, bp, false);
			// the cleared pixels stay clear (none of them shows now, so they have no votes of their own)
			votes = merged();
			for (key in cleared.keys()) {
				final m = new Map<Int, Int>();
				m.set(0, 1);
				votes[key >> 16].set(key & 0xFFFF, m);
			}
		}
		final instances:Array<Instance> = [for (ci in catInstances) for (inst in ci) inst];

		// the atlas: each pixel the colour it has most often
		final gen = hxd.Pixels.alloc(W, atlasH, BGRA);
		for (y in 0...atlasH)
			for (x in 0...W)
				gen.setPixel(x, y, 0);
		for (i in 0...slots.length) {
			final sl = slots[i];
			for (y in 0...sl.h)
				for (x in 0...sl.w)
					if (sl.mask[y * sl.w + x])
						gen.setPixel(sl.x + x, sl.y + y, ((x >> 1) + (y >> 1)) % 2 == 0 ? 0xFFFF00FF : 0xFF600060);
			for (uv => m in votes[i]) {
				var bc = 0, bn = -1;
				for (c => n in m)
					if (n > bn) {
						bn = n;
						bc = c;
					}
				gen.setPixel(sl.x + (uv & 0xFF), sl.y + (uv >> 8), bc);
			}
		}
		sys.io.File.saveBytes(RES + "/gen/" + genFile, gen.toPNG());
		save(scaled(Tile3D.atlasPicture(gen, [for (i in 0...slots.length) {x: slots[i].x, y: slots[i].y, w: slots[i].w, h: slots[i].h,
			seen: votes[i].iterator().hasNext(), mask: slots[i].mask}]), 3), s.id + "-atlas.png");

		// pass 2: the captured pieces against the 3D
		final src2 = source(genFile, true);
		final b2 = MultiAnimBuilder.load(byte.ByteData.ofString(src2), loader, s.id + "-gen.manim");
		final sec = new StringBuf();
		var allPx = 0, allBad = 0;
		final summary = new StringBuf();
		final chunks:Redrawn = {cases: 0, exact: 0, px: 0, bad: 0, worst: []};
		final changes:Redrawn = {cases: 0, exact: 0, px: 0, bad: 0, worst: []};
		for (ci in 0...cats.length) {
			final cat = cats[ci];
			var exact = 0, catPx = 0, catBad = 0;
			// the worst cases, kept to be shown
			final worst:Array<{k:Int, bad:Int, tiles:hxd.Pixels, front:hxd.Pixels, diff:hxd.Pixels, z:Int}> = [];
			var failing = 0;
			// exact cases shown all the same, so a reader sees what was compared
			final shownExact:Array<{k:Int, bad:Int, tiles:hxd.Pixels, front:hxd.Pixels, diff:hxd.Pixels, z:Int}> = [];
			for (k in 0...cat.cases.length) {
				final map = b2.buildTilemap("c" + ci + "_" + k);
				final fr = frameOf(s, map);
				final tiles = drawMap(map, fr);
				redrawn(s, b1, b2, cats, ci, k, fr, tiles, chunks, changes);
				final front = fronts[ci][k];
				final diff = hxd.Pixels.alloc(fr.w, fr.h, BGRA);
				var bad = 0, seen = 0;
				// a cell that counts as a terrain is one picture for every case: its own pixels not compared
				final ignored = countedPixels(s, map, fr, cat.cases[k]);
				for (y in 0...fr.h)
					for (x in 0...fr.w) {
						final a = tiles.getPixel(x, y), b = front.getPixel(x, y);
						if ((b >>> 24) != 0)
							seen++;
						if (a == b || (ignored != null && ignored[y * fr.w + x])) {
							final l = Std.int((((b >> 16) & 255) * 3 + ((b >> 8) & 255) * 6 + (b & 255)) / 10 * 0.4);
							diff.setPixel(x, y, (b >>> 24) == 0 ? 0 : 0xFF000000 | (l << 16) | (l << 8) | l);
						} else {
							bad++;
							diff.setPixel(x, y, 0xFFFF00FF);
						}
					}
				catBad += bad;
				catPx += seen;
				if (bad == 0) {
					exact++;
					if (Tile3D.shownExact(k, cat.cases.length))
						shownExact.push({k: k, bad: 0, tiles: tiles, front: front, diff: diff, z: fr.w > 300 ? 2 : 3});
				} else {
					failing++;
					if (worst.length < SHOWN || bad > worst[worst.length - 1].bad) {
						worst.push({k: k, bad: bad, tiles: tiles, front: front, diff: diff, z: fr.w > 300 ? 2 : 3});
						worst.sort((a, b) -> b.bad - a.bad);
						if (worst.length > SHOWN)
							worst.pop();
					}
				}
			}
			allPx += catPx;
			allBad += catBad;
			final pct = Math.floor(10000.0 * (catPx - catBad) / catPx) / 100;
			sec.add('<h3 id="' + s.id + '-' + cat.id + '">' + esc(cat.title) + '</h3><p>' + esc(cat.about) + ' <b>' + exact + ' of ' + cat.cases.length
				+ ' cases exact; ' + pct + '% of pixels the same.</b>' + (failing > SHOWN ? ' The ' + SHOWN + ' worst shown.' : '') + '</p><div class="grid">');
			final exactCards = new StringBuf();
			for (w in worst.concat(shownExact)) {
				final base = s.id + "-" + cat.id + "-" + w.k;
				save(scaled(w.tiles, w.z), base + "-tiles.png");
				save(scaled(w.front, w.z), base + "-flat.png");
				if (w.bad > 0)
					save(scaled(w.diff, w.z), base + "-diff.png");
				// the level view: the same solids, a colour a level, where the map draws
				final map = b2.buildTilemap("c" + ci + "_" + w.k);
				final fr = frameOf(s, map);
				final lv = Raster.render(model(s, map, fr, true, true), new View(false, 1), fr.w, fr.h).toPixels();
				for (y in 0...fr.h)
					for (x in 0...fr.w)
						if ((w.tiles.getPixel(x, y) >>> 24) == 0)
							lv.setPixel(x, y, 0);
				save(scaled(lv, w.z), base + "-levels.png");
				final lazy = w.bad == 0 ? ' loading="lazy"' : '';
				var card = '<div class="card' + (w.bad > 0 ? ' flag' : '') + '"><div class="lab">' + esc(cat.cases[w.k].label) + '  <b>'
					+ (w.bad > 0 ? w.bad + ' px' : 'exact') + '</b>\n' + esc(cat.cases[w.k].levels.join("\n")) + '</div><div class="imgs">';
				for (p in [["tiles", "tiles (engine, captured art)"], ["flat", "3D"], ["diff", "different pixels"], ["levels", "3D, a colour a level"]])
					if (w.bad > 0 || p[0] != "diff")
						card += '<figure><img src="' + base + '-' + p[0] + '.png"' + lazy + '><figcaption>' + p[1] + '</figcaption></figure>';
				if (w.bad > 0)
					sec.add(card + '</div></div>');
				else
					exactCards.add(card + '</div></div>');
			}
			sec.add('</div>');
			if (shownExact.length > 0)
				sec.add('<details' + (failing == 0 ? ' open' : '') + '><summary>' + exact + ' exact cases' + Tile3D.shownExactNote(cat.cases.length)
					+ '</summary><div class="grid">' + exactCards.toString() + '</div></details>');
			summary.add(cat.title + ' ' + exact + '/' + cat.cases.length + ' exact, ' + pct + '%; ');
			results.push({grid: s.id, category: cat.id, exact: exact, cases: cat.cases.length, pct: pct});
		}
		collision(s, b2, cats, sec, summary, results);
		redrawnSection(s, sec, results, chunks, changes);
		summary.add('chunks ' + chunks.exact + '/' + chunks.cases + ', changes ' + changes.exact + '/' + changes.cases + '; ');

		// the pieces: placements that disagree with the captured art
		final pieces = new StringBuf();
		final bySlot:Array<Array<{inst:Instance, off:Int}>> = [for (_ in slots) []];
		final drawnCount = [for (_ in slots) 0];
		for (inst in instances) {
			final sl = slots[inst.s];
			drawnCount[inst.s]++;
			var off = 0;
			for (j in 0...inst.uv.length) {
				final uv = inst.uv[j];
				if (gen.getPixel(sl.x + (uv & 0xFF), sl.y + (uv >> 8)) != inst.colour[j])
					off++;
			}
			if (off > 0)
				bySlot[inst.s].push({inst: inst, off: off});
		}
		var conflicted = 0;
		var shown = 0;
		for (i in 0...slots.length) {
			final list = bySlot[i];
			if (list.length == 0)
				continue;
			conflicted++;
			final sl = slots[i];
			Tile3D.log("  PIECE " + sl.label + ": " + list.length + " of " + drawnCount[i] + " placements differ; " + [for (e in list.slice(0, 3)) e.inst.where + " (" + e.off + " px)"].join(" | "));
			if (shown >= 30)
				continue;
			shown++;
			final art = gen.sub(sl.x, sl.y, sl.w, sl.h);
			save(scaled(art, 4), s.id + "-piece-" + i + ".png");
			pieces.add('<div class="piece"><div class="lab">' + esc(sl.label) + ': ' + list.length + ' of ' + drawnCount[i]
				+ ' placements differ</div><div class="imgs"><figure><img src="' + s.id + '-piece-' + i + '.png"><figcaption>captured</figcaption></figure>');
			list.sort((a, b) -> b.off - a.off);
			for (e in list.slice(0, 3)) {
				final look = hxd.Pixels.alloc(sl.w, sl.h, BGRA);
				for (y in 0...sl.h)
					for (x in 0...sl.w)
						look.setPixel(x, y, sl.mask[y * sl.w + x] ? 0xFF303030 : 0);
				for (j in 0...e.inst.uv.length) {
					final uv = e.inst.uv[j];
					final c = e.inst.colour[j];
					look.setPixel(uv & 0xFF, uv >> 8, gen.getPixel(sl.x + (uv & 0xFF), sl.y + (uv >> 8)) != c ? 0xFFFF00FF : c);
				}
				final file = s.id + "-piece-" + i + "-" + bySlot[i].indexOf(e) + ".png";
				save(scaled(look, 4), file);
				pieces.add('<figure><img src="' + file + '"><figcaption>' + esc(e.inst.where) + ', ' + e.off + ' px</figcaption></figure>');
			}
			pieces.add('</div></div>');
		}
		final allPct = Math.floor(10000.0 * (allPx - allBad) / allPx) / 100;
		toc.add('<li><a href="#' + s.id + '">' + esc(s.title) + '</a>: ' + allPct + '% of pixels the same; ' + esc(summary.toString()) + conflicted + ' pieces with placements that differ</li>');
		page.add('<h2 id="' + s.id + '">' + esc(s.title) + '</h2><p><b>' + allPct + '% of pixels the same.</b></p>' + sec.toString()
			+ '<h3>Pieces whose placements differ from the captured art</h3><p>Magenta: the pixels of that placement that differ; dark grey: the piece\'s pixels hidden there.</p><div class="grid">'
			+ pieces.toString() + '</div><h3>The captured atlas</h3><p class="small">Flat grey: no piece there. Grey stripes: a piece that never shows (no case draws it, or something is always drawn over it). Checked magenta: pixels of a piece that shows that never show themselves.</p><img src="' + s.id + '-atlas.png">');
		Tile3D.log("  all: " + allPct + "%, " + conflicted + " pieces with placements that differ");
	}
	#end
}
