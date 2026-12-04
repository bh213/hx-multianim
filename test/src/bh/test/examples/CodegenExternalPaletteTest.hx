package bh.test.examples;

import utest.Assert;
import bh.test.BuilderTestBase;
import bh.test.BuilderTestBase.BuildMode;
import bh.test.BuilderTestBase.buildFromFile;

/**
 * `RVColorXY(externalReference, name, x, y)` and `RVColor(externalReference, name, index)`
 * are produced by the parser when a `.manim` file references an imported palette via
 * `palette(external(extRef), name, x, y)`. The runtime builder honors `externalReference`
 * — `MultiAnimBuilder.resolveAsColorInteger` switches to the imported builder via
 * `getBuilderWithExternal(externalReference)` before resolving.
 *
 * Codegen ignores `externalReference` and emits `_pb.getPaletteColor2D(name, ...)`,
 * which always resolves against the LOCAL builder. When the local builder has no palette
 * by that name (the only definition is in the imported file), the call throws
 * "could not get palette node".
 *
 * Companion fixtures:
 * - test/examples/115-codegenExternalPalette/codegenExternalPalette.manim
 * - test/examples/115-codegenExternalPalette/extPalette.manim
 */
class CodegenExternalPaletteTest extends BuilderTestBase {
	static inline var MANIM_PATH = "test/examples/115-codegenExternalPalette/codegenExternalPalette.manim";

	function createMp():bh.test.MultiProgrammable {
		return new bh.test.MultiProgrammable(TestResourceLoader.createLoader(false));
	}

	// Sanity: runtime path resolves the imported palette correctly.
	@Test
	public function testRuntimeBuildExternalPalette():Void {
		final result = buildFromFile(MANIM_PATH, "codegenExternalPalette");
		Assert.notNull(result);
		Assert.notNull(result.object);
		Assert.isTrue(result.object.numChildren > 0,
			"runtime build with `palette(external(ext), tones, 0)` should succeed");
	}

	// Bug repro: codegen drops `externalReference` from `RVColorXY` / `RVColor` and resolves
	// the palette name against the local builder, which has no `#tones` palette declared.
	@Test
	public function testCodegenBuildExternalPalette():Void {
		final mp = createMp();
		var thrown:Null<String> = null;
		try {
			final inst:Dynamic = mp.codegenExternalPalette.create();
			Assert.notNull(inst);
			Assert.isTrue((inst : h2d.Object).numChildren > 0,
				"codegen build should produce a non-empty subtree");
		} catch (e:Dynamic) {
			thrown = Std.string(e);
		}
		Assert.isNull(thrown,
			'codegen must thread externalReference through palette() refs (matches runtime); threw: $thrown');
	}
	// A repeatable whose count is a parameter is built again when another parameter its body uses
	// changes (it was refused: "incremental-unsupported [param-dep repeat: a value in its body]"):
	// a palette colour from $c0, boxes filled by $hp against $i, in 1-D and 2-D, builder and codegen.

	static function colours(o:h2d.Object, xs:Array<Int>):String {
		return [for (x in xs) StringTools.hex(pixelAt(o, x, 2), 8)].join(" ");
	}

	static function setOrError(set:(String, Dynamic) -> Void, name:String, value:Dynamic):Null<String> {
		try {
			set(name, value);
			return null;
		} catch (e:Dynamic) {
			return Std.string(e);
		}
	}

	static inline var MAGENTA = "FFFF00FF";
	static inline var CYAN = "FF00FFFF";
	static inline var FULL = "FF00FF00";
	static inline var EMPTY = "FF404040";
	static inline var NONE = "00000000";

	/** Each step: set name to value, then the colours at x 2, 12, 22. **/
	function checkRebuiltOnBodyParam(label:String, root:h2d.Object, set:(String, Dynamic) -> Void, steps:Array<{name:String, value:Dynamic, want:String}>):Void {
		for (s in steps) {
			final err = setOrError(set, s.name, s.value);
			Assert.isNull(err, label + ": setParameter(" + s.name + ", " + s.value + ") must not be refused: " + err);
			if (err != null)
				return;
			final got = colours(root, [2, 12, 22]);
			Assert.equals(s.want, got, label + ": after " + s.name + " = " + s.value + ": want " + s.want + ", got " + got);
		}
	}

	static final ROWS_STEPS = [
		{name: "c0", value: (1 : Dynamic), want: CYAN + " " + CYAN + " " + NONE},
		{name: "rows", value: (3 : Dynamic), want: CYAN + " " + CYAN + " " + CYAN},
		{name: "c0", value: (0 : Dynamic), want: MAGENTA + " " + MAGENTA + " " + MAGENTA},
	];
	static final HP_STEPS = [
		{name: "hp", value: (25 : Dynamic), want: FULL + " " + FULL + " " + EMPTY},
		{name: "hp", value: (5 : Dynamic), want: EMPTY + " " + EMPTY + " " + EMPTY},
		{name: "hp", value: (30 : Dynamic), want: FULL + " " + FULL + " " + FULL},
	];

	@Test
	public function testARepeatWithAParamCountIsBuiltAgainForAParamItsBodyUses():Void {
		final rows = buildFromFile(MANIM_PATH, "gfxColourRows", null, Incremental);
		Assert.equals(MAGENTA + " " + MAGENTA + " " + NONE, colours(rows.object, [2, 12, 22]), "precondition: two magenta boxes");
		checkRebuiltOnBodyParam("palette colour", rows.object, rows.setParameter, ROWS_STEPS);

		final hp = buildFromFile(MANIM_PATH, "hpBoxes", null, Incremental);
		Assert.equals(EMPTY + " " + EMPTY + " " + EMPTY, colours(hp.object, [2, 12, 22]), "precondition: three empty boxes");
		checkRebuiltOnBodyParam("hp boxes", hp.object, hp.setParameter, HP_STEPS);

		final grid = buildFromFile(MANIM_PATH, "hpGrid", null, Incremental);
		checkRebuiltOnBodyParam("hp grid (2-D)", grid.object, grid.setParameter, HP_STEPS);
	}

	@Test
	public function testARepeatWithAParamCountIsBuiltAgainForAParamItsBodyUsesInCodegen():Void {
		final mp = createMp();
		final rows:Dynamic = mp.gfxColourRows.create();
		// a #name in a param-dependent repeat is built at run time by the node's name, found as
		// codegen named it (it was not, and nothing was drawn)
		Assert.equals(MAGENTA + " " + MAGENTA + " " + NONE, colours(cast rows, [2, 12, 22]), "codegen precondition: two magenta boxes");
		checkRebuiltOnBodyParam("codegen palette colour", cast rows, (n, v) -> rows.setParameter(n, v), ROWS_STEPS);
		final hp:Dynamic = mp.hpBoxes.create();
		checkRebuiltOnBodyParam("codegen hp boxes", cast hp, (n, v) -> hp.setParameter(n, v), HP_STEPS);
		final grid:Dynamic = mp.hpGrid.create();
		checkRebuiltOnBodyParam("codegen hp grid (2-D)", cast grid, (n, v) -> grid.setParameter(n, v), HP_STEPS);
	}

	/** The colour drawn at (x, y) of an object, drawn alone into a picture (filters too). **/
	static function pixelAt(o:h2d.Object, x:Int, y:Int):Int {
		final scene = new h2d.Scene();
		scene.addChild(o);
		scene.syncOnly(0);
		final texture = new h3d.mat.Texture(32, 16, [Target]);
		texture.clear(0, 0);
		o.drawTo(texture);
		final pixels = texture.capturePixels();
		texture.dispose();
		o.remove();
		scene.dispose();
		pixels.convert(BGRA);
		return pixels.getPixel(x, y);
	}

	// Request 26: replacePalette(external(ext), teams, 0, 1) and a shader's `palette: external(ext), tones`
	// find the palette in the imported file: the red square recoloured to the other team's blue, the
	// reddish one held to the import's tones (magenta), from the builder and from codegen alike
	@Test
	public function testAPaletteOfAnImportRecoloursAndHolds():Void {
		final built = buildFromFile(MANIM_PATH, "externalSwap");
		Assert.equals(0xFF0000FF, pixelAt(built.object, 4, 4), "replacePalette: row 0's red to row 1's blue");
		Assert.equals(0xFFFF00FF, pixelAt(built.object, 14, 4), "paletteLock: the nearest of the import's tones");
		final made:h2d.Object = createMp().externalSwap.create();
		Assert.equals(0xFF0000FF, pixelAt(made, 4, 4), "codegen: the same");
		Assert.equals(0xFFFF00FF, pixelAt(made, 14, 4));
	}

	// A ref's colour parameter takes palette(…) as every other colour does: the palette of the file and
	// one of an import, through staticRef and dynamicRef alike
	@Test
	public function testARefColourArgumentTakesAPaletteColour():Void {
		final source = '
			import "test/examples/115-codegenExternalPalette/extPalette.manim" as "ext"
			#own palette { #00FF00, #FF8000 }
			#swatch programmable(c:color=#FFFFFF) { bitmap(generated(color(8, 8, $$c))): 0, 0 }
			#refs programmable() {
				staticRef(swatch, c=>palette(own, 1)): 0, 0
				staticRef(swatch, c=>palette(external(ext), tones, 1)): 10, 0
				dynamicRef(swatch, c=>palette(external(ext), tones, 2)): 20, 0
			}
		';
		var built:Null<bh.multianim.MultiAnimBuilder.BuilderResult> = null;
		try {
			built = bh.test.BuilderTestBase.buildFromSource(source, "refs");
		} catch (e:Dynamic) {
			Assert.fail("palette(…) as a ref's colour argument: " + Std.string(e));
		}
		if (built == null)
			return;
		Assert.equals(0xFFFF8000, pixelAt(built.object, 4, 4), "staticRef: the file's own palette");
		Assert.equals(0xFF00FFFF, pixelAt(built.object, 14, 4), "staticRef: the import's palette");
		Assert.equals(0xFFFFFF00, pixelAt(built.object, 24, 4), "dynamicRef: the import's palette");
	}

	@Test
	public function testARefColourArgumentTakesAPaletteColourInCodegen():Void {
		final built = buildFromFile(MANIM_PATH, "refColour");
		final made:h2d.Object = createMp().refColour.create();
		for (o in [built.object, made]) {
			Assert.equals(0xFFFF8000, pixelAt(o, 4, 4), "staticRef: the file's own palette");
			Assert.equals(0xFF00FFFF, pixelAt(o, 14, 4), "staticRef: the import's palette");
			Assert.equals(0xFFFFFF00, pixelAt(o, 24, 4), "dynamicRef: the import's palette");
		}
	}

	@Test
	public function testAPaletteOfAFileNotImportedIsAParseError():Void {
		for (filter in ["replacePalette(external(nope), teams, 0, 1)", "paletteLock(palette: external(nope), tones)"]) {
			final message = bh.test.BuilderTestBase.parseExpectingError('
				#p programmable() { bitmap(generated(color(8, 8, #FF0000))) { filter: $filter pos: 0, 0 } }
			');
			Assert.notNull(message, filter);
			if (message != null)
				Assert.stringContains('the file imports no "nope"', message, filter);
		}
	}
}
