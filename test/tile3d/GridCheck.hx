import Model3D;
import bh.base.TileMap;
import bh.base.TileGrid;
import bh.multianim.MultiAnimBuilder;

typedef GCase = {label:String, levels:Array<String>};
typedef GCategory = {id:String, title:String, about:String, cases:Array<GCase>};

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

	static final PIECES:Array<{name:String, frames:Int, side:Bool}> = [
		{name: "grass", frames: 1, side: false},
		{name: "s", frames: 2, side: true},
		{name: "sL", frames: 2, side: true},
		{name: "sR", frames: 2, side: true},
		{name: "s1", frames: 2, side: true},
	];

	/** Runs the check: its report in `out`, the atlases it makes in `res`/gen; a result a category. **/
	public static function run(out:String, res:String, results:Array<CheckResult>):Void {
		OUT = out;
		RES = res;
		new GridCheck().check(results);
	}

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
			cases.push({label: "raised with " + (on.length == 0 ? "none" : on.join(" ")), levels: rows});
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
			cases.push({label: "two up, around " + v.join(""), levels: rows});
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
			cases.push({label: "hills, seed " + seed, levels: rows});
		}
		return cases;
	}

	static function categories(s:Setup):Array<GCategory> {
		return [
			{id: "raised", title: "Raised one level", about: "A cell raised, with every set of its neighbours raised with it.", cases: raised(s)},
			{
				id: "raised3", title: "Raised two levels",
				about: s.grid.kind == Isometric ? "A cell two up; each side 0, 1 or 2, each corner the lower of its sides." : "A cell two up; each neighbour 0, 1 or 2.",
				cases: raised3(s)
			},
			{id: "hills", title: "Hills", about: "Random hills, levels 0 to 3.", cases: hills(s)},
		];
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
			slots.push({entry: null, frame: i, x: (i % PER) * PITCH, y: Std.int(i / PER) * PITCH, w: PITCH, h: PITCH, mask: edgeMask, label: label});
		}
		edgeRows = Std.int((s.edgeCount + PER - 1) / PER);
		final side = sidePoly(s);
		final sideMask = maskOf(side, w, sideH);
		final cellMask = maskOf(s.cell, w, h);
		var k = 0;
		for (p in PIECES)
			for (f in 0...p.frames) {
				slots.push({entry: p.name, frame: f, x: (k % PER) * PITCH, y: (edgeRows + Std.int(k / PER)) * PITCH, w: w, h: p.side ? sideH : h,
					mask: p.side ? sideMask : cellMask, label: p.name + (p.frames > 1 ? (f == 0 ? " top band" : " lower bands") : "")});
				k++;
			}
		atlasH = (edgeRows + Std.int((k + PER - 1) / PER)) * PITCH;
	}

	static function genSource(s:Setup, file:String):String {
		final b = new StringBuf();
		b.add('#genA atlas2("gen/' + file + '") {\n');
		for (sl in slots)
			if (sl.entry != null)
				b.add("    " + sl.entry + ": " + sl.x + ", " + sl.y + ", " + sl.w + ", " + sl.h + (sl.frame > 0 || sl.entry != "grass" ? ", index: " + sl.frame : "") + "\n");
		b.add("}\n");
		b.add('#genEdge autotile { format: ' + s.edge + ' tileSize: ' + PITCH + ' file: "gen/' + file + '" region: [0, 0, ' + (PER * PITCH) + ', ' + (edgeRows * PITCH) + '] }\n');
		b.add('#gen tileset {\n    ' + s.gridLine + '\n    lift: ' + s.lift + '\n    atlas: "genA"\n    edge: genEdge\n    terrain grass { cells: "grass" }\n'
			+ '    rise any { side: "s" left: "sL" right: "sR" single: "s1" }\n}\n');
		return b.toString();
	}

	static function mapSource(name:String, c:GCase):String {
		final q = (a:Array<String>) -> [for (r in a) '"' + r + '"'].join(", ");
		final w = c.levels[0].length;
		return "#" + name + " tilemap { tileset: gen size: " + w + ", " + c.levels.length + ' legend { ".": grass } terrain: ['
			+ q(fill(w, c.levels.length, ".")) + "] levels: [" + q(c.levels) + "] }\n";
	}

	static inline function idColor(s:Int, u:Int, v:Int):Int
		return 0xFF000000 | (s << 16) | (v << 8) | u;

	static function decode(c:Int):Int {
		if ((c >>> 24) != 0xFF)
			return -1;
		return ((c >> 16) & 0xFF) < slots.length ? c & 0xFFFFFF : -1;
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

	static function drawMap(map:TileMap, fr:{ox:Float, oy:Float, w:Int, h:Int}):hxd.Pixels {
		final scene = new h2d.Scene();
		final holder = new h2d.Object(scene);
		holder.addChild(map);
		map.x = fr.ox;
		map.y = fr.oy;
		map.cullNone();
		map.redraw();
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

	static function model(s:Setup, map:TileMap, fr:{ox:Float, oy:Float, w:Int, h:Int}):Model {
		final m = new Model();
		// a ground past the map's border, so no line is drawn where the map ends
		m.flat([-1000.0, -1000.0, 3000.0, -1000.0, 3000.0, 3000.0, -1000.0, 3000.0], 0, GRASS, 1);
		for (cy in 0...map.height)
			for (cx in 0...map.width) {
				final L = map.levelAt(cx, cy);
				final poly = shifted(s.cell, s.grid.pixelX(cx, cy) + fr.ox, s.grid.pixelY(cx, cy) + fr.oy);
				if (L == 0)
					m.flat(poly, 0, GRASS, 1);
				else
					m.prism(poly, 0, L * s.lift, GRASS, WALL, 1);
			}
		return m;
	}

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
		for (s in setups())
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
<p>As on the square grid: every pixel of every piece (the level edge autotile, the ground, the side pieces a band of a level each) gets a colour of its own; the engine draws every case with it, so each screen pixel says which piece and which of its pixels is there. That pixel takes the colour the 3D has there most often; then the engine draws every case with the captured pieces and each pixel is compared with the 3D. Raised cells are lifted 8 px a level and show their own faces (a rise toward down: one piece for every face below, a level each).</p><ul>'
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
		// every case's map in one source
		function source(file:String):String {
			final b = new StringBuf();
			b.add("version: 1.0\n");
			b.add(genSource(s, file));
			for (ci in 0...cats.length)
				for (k in 0...cats[ci].cases.length)
					b.add(mapSource("c" + ci + "_" + k, cats[ci].cases[k]));
			return b.toString();
		}
		final src1 = source(idFile);
		sys.io.File.saveContent(OUT + "/" + s.id + ".manim", src1);
		final loader = bh.test.TestResourceLoader.createLoader(false);
		final b1 = MultiAnimBuilder.load(byte.ByteData.ofString(src1), loader, s.id + ".manim");

		final votes:Array<Map<Int, Map<Int, Int>>> = [for (_ in slots) new Map()];
		final instances:Array<Instance> = [];
		final fronts:Array<Array<hxd.Pixels>> = [];
		for (ci in 0...cats.length) {
			final cat = cats[ci];
			final fs = [];
			for (k in 0...cat.cases.length) {
				final map = b1.buildTilemap("c" + ci + "_" + k);
				final fr = frameOf(s, map);
				final idPx = drawMap(map, fr);
				final front = Raster.render(model(s, map, fr), new View(false, 1), fr.w, fr.h).toPixels();
				for (py in 0...fr.h)
					for (px in 0...fr.w)
						if ((idPx.getPixel(px, py) >>> 24) == 0)
							front.setPixel(px, py, 0);
				fs.push(front);
				final byOrigin = new Map<Int, Instance>();
				for (py in 0...fr.h)
					for (px in 0...fr.w) {
						final code = decode(idPx.getPixel(px, py));
						if (code < 0)
							continue;
						final si = code >> 16, u = code & 0xFF, v = (code >> 8) & 0xFF;
						final f = front.getPixel(px, py);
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
			fronts.push(fs);
			Tile3D.log("  " + cat.id + ": " + cat.cases.length + " cases read");
		}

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
		save(scaled(gen, 3), s.id + "-atlas.png");

		// pass 2: the captured pieces against the 3D
		final src2 = source(genFile);
		final b2 = MultiAnimBuilder.load(byte.ByteData.ofString(src2), loader, s.id + "-gen.manim");
		final sec = new StringBuf();
		var allPx = 0, allBad = 0;
		final summary = new StringBuf();
		for (ci in 0...cats.length) {
			final cat = cats[ci];
			var exact = 0, catPx = 0, catBad = 0;
			// the worst cases, kept to be shown
			final worst:Array<{k:Int, bad:Int, tiles:hxd.Pixels, front:hxd.Pixels, diff:hxd.Pixels, z:Int}> = [];
			var failing = 0;
			for (k in 0...cat.cases.length) {
				final map = b2.buildTilemap("c" + ci + "_" + k);
				final fr = frameOf(s, map);
				final tiles = drawMap(map, fr);
				final front = fronts[ci][k];
				final diff = hxd.Pixels.alloc(fr.w, fr.h, BGRA);
				var bad = 0, seen = 0;
				for (y in 0...fr.h)
					for (x in 0...fr.w) {
						final a = tiles.getPixel(x, y), b = front.getPixel(x, y);
						if ((b >>> 24) != 0)
							seen++;
						if (a == b) {
							final l = Std.int((((b >> 16) & 255) * 3 + ((b >> 8) & 255) * 6 + (b & 255)) / 10 * 0.4);
							diff.setPixel(x, y, (b >>> 24) == 0 ? 0 : 0xFF000000 | (l << 16) | (l << 8) | l);
						} else {
							bad++;
							diff.setPixel(x, y, 0xFFFF00FF);
						}
					}
				catBad += bad;
				catPx += seen;
				if (bad == 0)
					exact++;
				else {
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
			for (w in worst) {
				final base = s.id + "-" + cat.id + "-" + w.k;
				save(scaled(w.tiles, w.z), base + "-tiles.png");
				save(scaled(w.front, w.z), base + "-flat.png");
				save(scaled(w.diff, w.z), base + "-diff.png");
				var card = '<div class="card flag"><div class="lab">' + esc(cat.cases[w.k].label) + '  <b>' + w.bad + ' px</b>\n'
					+ esc(cat.cases[w.k].levels.join("\n")) + '</div><div class="imgs">';
				for (p in [["tiles", "tiles (engine, captured art)"], ["flat", "3D"], ["diff", "different pixels"]])
					card += '<figure><img src="' + base + '-' + p[0] + '.png"><figcaption>' + p[1] + '</figcaption></figure>';
				sec.add(card + '</div></div>');
			}
			sec.add('</div>');
			summary.add(cat.title + ' ' + exact + '/' + cat.cases.length + ' exact, ' + pct + '%; ');
			results.push({grid: s.id, category: cat.id, exact: exact, cases: cat.cases.length, pct: pct});
		}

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
			+ pieces.toString() + '</div><h3>The captured atlas</h3><img src="' + s.id + '-atlas.png">');
		Tile3D.log("  all: " + allPct + "%, " + conflicted + " pieces with placements that differ");
	}
}
