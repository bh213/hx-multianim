import bh.multianim.MultiAnimBuilder;
import GridCheck;
import SquareCheck;

/**
	The tiles captured from 3D, for the playground's "Tiles from 3D" demo: each grid's captured atlas
	(`res/tile3d/<grid>.png`), its tileset (`public/assets/demos/gamelike/tile3d/<grid>.manim`, the
	atlas named there), every case as rows with each category's legends (`cases.json`), and what they
	came from (`source.txt`). Reads the atlases a run of the checks left in `build/tile3d/res/gen`: run
	`test.bat 3d` first, then `test.bat 3d export` (`hl build/tile3d.hl --export=<playground>`).

	A square category's cases are cut out of its map as the check lays it (`mapRows`), each its slot
	and a ring of `MARGIN` cells of the cases beside it (`margin` in the category: the playground shows
	the slot alone), so every case of a category has its size and the category's layers, and its edge
	reads what it read in the check; on the other grids a case is a map of its own, the doors of its
	openings placed as the check places them (`placeDoors`).
**/
@:access(SquareCheck)
@:access(GridCheck)
class Export {
	/** Where the bundle goes in the playground, from its root. **/
	static inline var ATLAS_DIR = "res/tile3d";

	static inline var DEMO_DIR = "public/assets/demos/gamelike/tile3d";

	/** How the tilesets name their atlases in the playground: `res/tile3d/<grid>.png`. **/
	static inline var ATLAS_PATH = "tile3d/";

	public static function run(res:String, playground:String):Bool {
		final gen = res + "/gen";
		if (!sys.FileSystem.exists(gen + "/gen.png")) {
			Sys.println("ERROR: no captured atlases in " + gen + ": run test.bat 3d first");
			return false;
		}
		if (!sys.FileSystem.exists(playground + "/playground.hxml")) {
			Sys.println("ERROR: " + playground + " is not the playground (no playground.hxml)");
			return false;
		}
		final atlasDir = playground + "/" + ATLAS_DIR, demoDir = playground + "/" + DEMO_DIR;
		sys.FileSystem.createDirectory(atlasDir);
		sys.FileSystem.createDirectory(demoDir);
		final grids:Array<Dynamic> = [];
		grids.push(square(gen, atlasDir, demoDir));
		for (s in GridCheck.setups().concat(GridCheck.moreSetups())) {
			final g = grid(s, res, atlasDir, demoDir);
			if (g != null)
				grids.push(g);
		}
		final source = sourceOf();
		sys.io.File.saveContent(demoDir + "/cases.json", haxe.Json.stringify({source: source, grids: grids}));
		sys.io.File.saveContent(demoDir + "/source.txt", source + "\n");
		var cases = 0;
		for (g in grids)
			for (c in (g.categories : Array<Dynamic>))
				cases += (c.cases : Array<Dynamic>).length;
		Sys.println("Exported " + grids.length + " grids, " + cases + " cases to " + playground + " (" + ATLAS_DIR + ", " + DEMO_DIR + ")");
		return true;
	}

	/** The commit and the last run's result the bundle comes from. **/
	static function sourceOf():String {
		final out = new StringBuf();
		out.add("hx-multianim " + git(["rev-parse", "--short", "HEAD"]));
		if (git(["status", "--porcelain", "--", "test/tile3d", "src"]) != "")
			out.add(" (with uncommitted changes)");
		out.add(", exported " + Date.now().toString());
		final result = "build/tile3d/result.txt";
		if (sys.FileSystem.exists(result))
			out.add("; " + StringTools.trim(sys.io.File.getContent(result)));
		return out.toString();
	}

	static function git(args:Array<String>):String {
		try {
			final p = new sys.io.Process("git", args);
			final s = StringTools.trim(p.stdout.readAll().toString());
			p.close();
			return s;
		} catch (_:Dynamic) {
			return "?";
		}
	}

	/** A tileset made for the checks, its atlas the playground's. **/
	static function tilesetFile(source:String, genFile:String, atlas:String, title:String):String {
		return "version: 1.0\n\n// " + title + ": tiles captured from 3D renders of the same solids (hx-multianim test/tile3d).\n"
			+ "// Written by `test.bat 3d export`; every case of the check is in cases.json.\n\n"
			+ StringTools.replace(source, '"gen/' + genFile + '"', '"' + ATLAS_PATH + atlas + '"');
	}

	/**
		The cells around a square case taken with it, from the cases beside it in the check's map: an
		autotile or a side at the case's edge reads its neighbours, and cut out alone it would meet the
		map's border where the check had the next case (a piece no case captured).
	**/
	static inline var MARGIN = 2;

	/** `rows` cut to `w` x `h` from (`x0`, `y0`). **/
	static function crop(rows:Array<String>, x0:Int, y0:Int, w:Int, h:Int):Array<String>
		return [for (y in y0...y0 + h) rows[y].substr(x0, w)];

	/**
		A case's `things` rows with an object of several cells left out where it would reach past them: one
		of the case beside it, anchored in the ring, whose other cells the cut left out (the check's map has
		them all). Each character's footprint as `SquareCheck`'s tileset says (`size:`, `anchor:`, the
		character bottom-left by default).
	**/
	static function fitted(rows:Array<String>):Array<String> {
		final out = rows.copy();
		for (y in 0...rows.length)
			for (x in 0...rows[y].length) {
				// width, height, and the character's cell in the footprint
				final f:Null<Array<Int>> = switch rows[y].charAt(x) {
					case "H": [2, 2, 0, 1];
					case "K": [2, 2, 1, 0];
					case "G": [2, 1, 0, 0];
					case "P": [1, 2, 0, 1];
					default: null;
				};
				if (f == null)
					continue;
				final left = x - f[2], top = y - f[3];
				if (left < 0 || top < 0 || left + f[0] > rows[y].length || top + f[1] > rows.length)
					out[y] = out[y].substr(0, x) + " " + out[y].substr(x + 1);
			}
		return out;
	}

	/**
		A case's levels rows with the ring's ramps, cuts and bridges (any cell not a digit) made the level
		beside them in the row: they belong to the cases beside it, and the cut leaves out the higher cells
		they stand against, so the map would not build.
	**/
	static function plainRing(rows:Array<String>):Array<String> {
		final digit = (c:String) -> c >= "0" && c <= "9";
		return [
			for (y in 0...rows.length) {
				final r = rows[y];
				final b = new StringBuf();
				for (x in 0...r.length) {
					final c = r.charAt(x);
					final ring = x < MARGIN || y < MARGIN || x >= r.length - MARGIN || y >= rows.length - MARGIN;
					if (!ring || digit(c)) {
						b.add(c);
						continue;
					}
					var level = "0";
					for (d in 1...r.length) {
						if (x - d >= 0 && digit(r.charAt(x - d))) { level = r.charAt(x - d); break; }
						if (x + d < r.length && digit(r.charAt(x + d))) { level = r.charAt(x + d); break; }
					}
					b.add(level);
				}
				b.toString();
			}
		];
	}

	/** `rows` with `MARGIN` cells of `fill` all round. **/
	static function padded(rows:Array<String>, fill:String):Array<String> {
		final side = StringTools.lpad("", fill, MARGIN);
		final full = StringTools.lpad("", fill, rows[0].length + 2 * MARGIN);
		return [for (_ in 0...MARGIN) full].concat([for (r in rows) side + r + side]).concat([for (_ in 0...MARGIN) full]);
	}

	static function square(gen:String, atlasDir:String, demoDir:String):Dynamic {
		SquareCheck.slots = [];
		SquareCheck.layout();
		sys.io.File.copy(gen + "/gen.png", atlasDir + "/square.png");
		sys.io.File.saveContent(demoDir + "/square.manim", tilesetFile(SquareCheck.genSource("gen.png"), "gen.png", "square.png", "The square grid"));
		final cats:Array<Dynamic> = [];
		for (cat in SquareCheck.categories()) {
			var slotW = 0, slotH = 0;
			for (c in cat.cases) {
				slotW = Std.int(Math.max(slotW, c.levels[0].length));
				slotH = Std.int(Math.max(slotH, c.levels.length));
			}
			// the check's map, with a border round it for the ring of the cases along its edges
			final full = SquareCheck.mapRows(cat, slotW, slotH);
			final rows = {
				levels: padded(full.levels, "0"),
				terrain: padded(full.terrain, cat.defaultTerrain),
				roads: full.roads == null ? null : padded(full.roads, " "),
				things: full.things == null ? null : padded(full.things, " "),
				fences: full.fences == null ? null : padded(full.fences, " "),
			};
			// the legends as the check writes them
			final text = SquareCheck.mapSource(cat, "x", slotW, slotH);
			final legend = ~/^    legend \{ (.*) \}$/m;
			if (!legend.match(text))
				throw "no legend in " + cat.id;
			final layers:Array<Dynamic> = [];
			final layer = ~/layer (\w+) \{\n(        on: corners\n)?        legend \{ (.*) \}/;
			var rest = text;
			while (layer.match(rest)) {
				layers.push({name: layer.matched(1), corners: layer.matched(2) != null, legend: layer.matched(3)});
				rest = layer.matchedRight();
			}
			final cases:Array<Dynamic> = [];
			// a case's slot and its ring: in the padded rows the slot starts MARGIN further, the ring MARGIN before it
			final w = slotW + 2 * MARGIN, h = slotH + 2 * MARGIN;
			for (i in 0...cat.cases.length) {
				final x0 = (i % SquareCheck.PER_ROW) * slotW, y0 = Std.int(i / SquareCheck.PER_ROW) * slotH;
				final caseLayers:Dynamic = {};
				for (l in layers) {
					final name:String = l.name;
					final all:Array<String> = switch name {
						case "roads": rows.roads;
						case "things": rows.things;
						default: rows.fences;
					};
					Reflect.setField(caseLayers, name, l.corners ? crop(all, x0, y0, w + 1, h + 1) : name == "things" ? fitted(crop(all, x0, y0, w, h)) : crop(all, x0, y0, w, h));
				}
				cases.push({
					label: cat.cases[i].label,
					levels: plainRing(crop(rows.levels, x0, y0, w, h)),
					terrain: crop(rows.terrain, x0, y0, w, h),
					layers: caseLayers,
				});
			}
			cats.push({
				id: cat.id, title: cat.title, about: cat.about, tilesets: cat.tilesets ?? "gen", legend: legend.matched(1),
				levelsLegend: cat.levelsLegend, layers: layers, roads: cat.id == "roads", margin: MARGIN, cases: cases,
			});
		}
		return {id: "square", title: "Square: 16 x 16", tileset: "demos/gamelike/tile3d/square.manim", categories: cats};
	}

	static function grid(s:Setup, res:String, atlasDir:String, demoDir:String):Null<Dynamic> {
		final genFile = s.id + "-gen.png", idFile = s.id + "-ids.png";
		if (!sys.FileSystem.exists(res + "/gen/" + genFile)) {
			Sys.println("  " + s.id + ": no captured atlas, left out");
			return null;
		}
		GridCheck.layout(s);
		sys.io.File.copy(res + "/gen/" + genFile, atlasDir + "/" + s.id + ".png");
		sys.io.File.saveContent(demoDir + "/" + s.id + ".manim", tilesetFile(GridCheck.genSource(s, genFile), genFile, s.id + ".png", s.title));
		final cats:Array<Dynamic> = [];
		for (cat in GridCheck.categories(s)) {
			// the openings' doors where the engine draws the side's middle, as the check places them
			if (cat.probe == true) {
				final b = new StringBuf();
				b.add("version: 1.0\n");
				b.add(GridCheck.genSource(s, idFile));
				for (k in 0...cat.cases.length)
					b.add(GridCheck.mapSource(s, "p" + k, cat.cases[k]));
				final probe = MultiAnimBuilder.load(byte.ByteData.ofString(b.toString()), bh.test.TestResourceLoader.createLoader(false), s.id + "-probe.manim");
				cat.cases = GridCheck.placeDoors(s, cat.cases, probe);
			}
			final legend = ~/ legend \{ (.*?) \} terrain:/;
			if (!legend.match(GridCheck.mapSource(s, "x", cat.cases[0])))
				throw "no legend in " + s.id + "/" + cat.id;
			final platform = Lambda.exists(cat.cases, c -> c.platform == true);
			final doors = Lambda.exists(cat.cases, c -> c.doors != null);
			final things = Lambda.exists(cat.cases, c -> c.things != null);
			final fences = Lambda.exists(cat.cases, c -> c.fences != null);
			final cases:Array<Dynamic> = [];
			for (c in cat.cases) {
				final w = c.levels[0].length, h = c.levels.length;
				final layers:Dynamic = {};
				if (doors)
					layers.doors = c.doors ?? GridCheck.fill(w, h, " ");
				if (things)
					layers.things = c.things ?? GridCheck.fill(w, h, " ");
				if (fences)
					layers.fences = c.fences ?? GridCheck.fill(w + 1, h + 1, " ");
				cases.push({
					label: c.label,
					levels: c.levels,
					terrain: c.terrain ?? GridCheck.fill(w, h, "."),
					layers: layers,
				});
			}
			cats.push({
				id: cat.id, title: cat.title, about: cat.about, tilesets: "gen", legend: legend.matched(1),
				levelsLegend: platform ? '"c": 1 canopy, "C": 2 canopy' : null,
				layers: (doors ? [{name: "doors", corners: false, legend: '"D": door'}] : []).concat(things ? [{name: "things", corners: false, legend: '"U": duney'}] : [])
					.concat(fences ? [{name: "fences", corners: true, legend: '"+": fence'}] : []),
				roads: false, margin: 0, cases: cases,
			});
		}
		return {id: s.id, title: s.title, tileset: "demos/gamelike/tile3d/" + s.id + ".manim", categories: cats};
	}
}
