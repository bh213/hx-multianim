/**
	Tile maps checked against 3D: `SquareCheck` and `GridCheck` draw every case with tiles captured from
	3D renders of the same solids and compare the two pixel by pixel. Each category's result is held to
	`test/tile3d/baseline.txt`: fewer cases exact, or fewer pixels the same, fails the run. `--update`
	writes the results there instead (after a change that makes them better, or adds cases).

	Run from the repository root: `test.bat 3d` (report: build/tile3d/index.html).
**/
class Tile3D extends hxd.App {
	/** Where the report goes; the atlases the checks make go to `res`, the build's resourcesPath. **/
	static inline var OUT = "build/tile3d";

	static inline var RES = "build/tile3d/res";
	static inline var BASELINE = "test/tile3d/baseline.txt";

	static final logBuf = new StringBuf();
	static final startedAt = haxe.Timer.stamp();

	/** A line of the checks' progress, kept for build/tile3d/log.txt. **/
	public static function log(s:String):Void {
		logBuf.add(Math.round((haxe.Timer.stamp() - startedAt) * 10) / 10 + "s " + s);
		logBuf.add("\n");
	}

	/**
		The report's picture of a captured atlas (`gen` itself, what pass 2 draws with, is left as it is):
		where no slot is, a flat grey; a slot no case shows a pixel of (no case draws it, or something is
		always drawn over it), grey stripes; a slot that shows, its captured pixels, magenta checks on
		those of its pixels that never show. `mask` the slot's own pixels when it is not a rectangle.
	**/
	public static function atlasPicture(gen:hxd.Pixels, slots:Array<{x:Int, y:Int, w:Int, h:Int, seen:Bool, mask:Null<Array<Bool>>}>):hxd.Pixels {
		final out = gen.clone();
		final inSlot = [for (_ in 0...gen.width * gen.height) false];
		for (s in slots)
			for (y in 0...s.h)
				for (x in 0...s.w)
					if (s.mask == null || s.mask[y * s.w + x]) {
						inSlot[(s.y + y) * gen.width + s.x + x] = true;
						if (!s.seen)
							out.setPixel(s.x + x, s.y + y, ((s.x + x + s.y + y) >> 1) % 2 == 0 ? 0xFF4C505A : 0xFF3A3D45);
					}
		for (y in 0...gen.height)
			for (x in 0...gen.width)
				if (!inSlot[y * gen.width + x])
					out.setPixel(x, y, 0xFF2C2F36);
		return out;
	}

	/** The most exact cases of a category the report shows pictures of, spread over its cases. **/
	public static inline final EXACT_SHOWN = 48;

	/** Whether the report shows case `k` of `n` when it is exact: every case up to `EXACT_SHOWN`, else every so many. **/
	public static function shownExact(k:Int, n:Int):Bool {
		return n <= EXACT_SHOWN || k % Std.int(Math.ceil(n / EXACT_SHOWN)) == 0;
	}

	/** What the report says of the exact cases it shows of `n`. **/
	public static function shownExactNote(n:Int):String {
		return n <= EXACT_SHOWN ? '' : ' (shown: those among one case in every ' + Std.int(Math.ceil(n / EXACT_SHOWN)) + ')';
	}

	static function main() {
		sys.FileSystem.createDirectory(RES + "/gen");
		new Tile3D();
	}

	override function init() {
		hxd.Res.initLocal();
		hxd.System.allowTimeout = false;
		// `--export=<playground>`: the last run's atlases, tilesets and cases into the playground, no check
		for (a in Sys.args())
			if (StringTools.startsWith(a, "--export=")) {
				var ok = false;
				try {
					ok = Export.run(RES, a.substr("--export=".length));
				} catch (e:Dynamic) {
					Sys.println("ERROR " + Std.string(e));
					Sys.println(haxe.CallStack.toString(haxe.CallStack.exceptionStack()));
				}
				Sys.exit(ok ? 0 : 1);
			}
		final update = Sys.args().indexOf("--update") >= 0;
		final started = haxe.Timer.stamp();
		final results:Array<CheckResult> = [];
		var crashed:Null<String> = null;
		try {
			SquareCheck.run(OUT + "/square", RES, results);
			if (Sys.args().indexOf("--square") < 0)
				GridCheck.run(OUT + "/grids", RES, results);
		} catch (e:Dynamic) {
			crashed = Std.string(e);
			log("ERROR " + crashed);
			log(haxe.CallStack.toString(haxe.CallStack.exceptionStack()));
		}
		sys.io.File.saveContent(OUT + "/log.txt", logBuf.toString());
		final ok = crashed == null && (update ? writeBaseline(results) : compare(results));
		writeIndex(results, crashed);
		final secs = Math.round(haxe.Timer.stamp() - started);
		final line = (ok ? "PASS" : "FAIL") + ": 3D tile checks, " + results.length + " categories" + (update ? ", baseline written" : "") + " (" + secs + "s)";
		Sys.println(line);
		if (crashed != null)
			Sys.println("  ERROR " + crashed + " (stack in " + OUT + "/log.txt)");
		sys.io.File.saveContent(OUT + "/result.txt", line + "\n");
		Sys.exit(ok ? 0 : 1);
	}

	static function key(r:CheckResult):String
		return r.grid + "/" + r.category;

	static function readBaseline():Map<String, {exact:Int, cases:Int, pct:Float}> {
		final out = new Map();
		if (!sys.FileSystem.exists(BASELINE))
			return out;
		for (raw in sys.io.File.getContent(BASELINE).split("\n")) {
			final l = StringTools.trim(raw);
			if (l == "" || StringTools.startsWith(l, "#"))
				continue;
			final f = ~/\s+/g.split(l);
			out.set(f[0], {exact: Std.parseInt(f[1]), cases: Std.parseInt(f[2]), pct: Std.parseFloat(f[3])});
		}
		return out;
	}

	/** Each category against the baseline: one line each, worse or new or gone a failure. **/
	static function compare(results:Array<CheckResult>):Bool {
		final base = readBaseline();
		var ok = true;
		var better = false;
		final seen = new Map<String, Bool>();
		for (r in results) {
			final k = key(r);
			seen.set(k, true);
			final b = base.get(k);
			var verdict:String;
			if (r.error != null) {
				verdict = "FAIL (could not build: " + r.error + ")";
				ok = false;
			} else if (b == null) {
				verdict = "FAIL (not in the baseline: run test.bat 3d update)";
				ok = false;
			} else if (b.cases != r.cases) {
				verdict = "FAIL (" + b.cases + " cases in the baseline: run test.bat 3d update)";
				ok = false;
			} else if (r.exact < b.exact || r.pct < b.pct - 1e-9) {
				verdict = "FAIL (baseline " + b.exact + " exact, " + b.pct + "%)";
				ok = false;
			} else if (r.exact > b.exact || r.pct > b.pct + 1e-9) {
				verdict = "BETTER (baseline " + b.exact + " exact, " + b.pct + "%)";
				better = true;
			} else
				verdict = "ok";
			Sys.println("  " + StringTools.rpad(k, " ", 18) + " " + StringTools.lpad(r.exact + "/" + r.cases, " ", 8) + " exact  "
				+ StringTools.lpad(r.pct + "%", " ", 7) + "  " + verdict);
		}
		for (k in base.keys())
			if (!seen.exists(k)) {
				Sys.println("  " + k + "  FAIL (in the baseline, not run)");
				ok = false;
			}
		if (better && ok)
			Sys.println("  Better than the baseline: run test.bat 3d update to keep it.");
		return ok;
	}

	static function writeBaseline(results:Array<CheckResult>):Bool {
		final b = new StringBuf();
		b.add("# 3D tile checks: grid/category, cases exact, cases, per cent of pixels the same.\n");
		b.add("# Written by `test.bat 3d update`; `test.bat 3d` fails when a result is worse.\n");
		var ok = true;
		for (r in results) {
			if (r.error != null)
				ok = false;
			b.add(StringTools.rpad(key(r), " ", 20) + " " + r.exact + " " + r.cases + " " + r.pct + "\n");
			Sys.println("  " + StringTools.rpad(key(r), " ", 18) + " " + r.exact + "/" + r.cases + " exact  " + r.pct + "%" + (r.error != null ? "  ERROR " + r.error : ""));
		}
		if (ok)
			sys.io.File.saveContent(BASELINE, b.toString());
		return ok;
	}

	static function writeIndex(results:Array<CheckResult>, crashed:Null<String>):Void {
		final rows = new StringBuf();
		for (r in results)
			rows.add('<tr><td><a href="' + (r.grid == "square" ? "square/index.html#" + r.category : "grids/index.html#" + r.grid + "-" + r.category) + '">' + key(r)
				+ '</a></td><td>' + r.exact + ' / ' + r.cases + '</td><td>' + r.pct + '%</td></tr>');
		sys.io.File.saveContent(OUT + "/index.html", '<!DOCTYPE html><html><head><meta charset="utf-8"><title>Tile maps against 3D</title><style>
body{background:#1b1d22;color:#ddd;font:14px/1.4 system-ui,sans-serif;margin:24px}a{color:#9cf}
table{border-collapse:collapse}td,th{padding:4px 12px;border-bottom:1px solid #383c44;text-align:left}
</style></head><body><h1>Tile maps against 3D</h1>' + (crashed != null ? '<p style="color:#f77">' + StringTools.htmlEscape(crashed) + '</p>' : '')
			+ '<p><a href="square/index.html">Square grid</a> · <a href="grids/index.html">Isometric and hex grids</a> · <a href="log.txt">log</a></p>'
			+ '<table><tr><th>grid / category</th><th>cases exact</th><th>pixels the same</th></tr>' + rows.toString() + '</table></body></html>');
	}
}
