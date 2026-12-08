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

	static function main() {
		sys.FileSystem.createDirectory(RES + "/gen");
		new Tile3D();
	}

	override function init() {
		hxd.Res.initLocal();
		hxd.System.allowTimeout = false;
		final update = Sys.args().indexOf("--update") >= 0;
		final started = haxe.Timer.stamp();
		final results:Array<CheckResult> = [];
		var crashed:Null<String> = null;
		try {
			SquareCheck.run(OUT + "/square", RES, results);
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
