package bh.test.examples;

import utest.Assert;
import bh.test.BuilderTestBase;
import bh.multianim.LiveProgrammable;

/**
 * The codegen P1s of the 2026-09-26 whole-code review, the builder (incremental) against codegen
 * (@:manim) on the same programmables; each compiled before only with the fix:
 * - CG-25: an enum parameter names a tile, a fractional index is truncated;
 * - CG-30: a `pixels` rect's size from an expression, truncated as the builder does;
 * - CG-31: palette and array indices from a division; an array index past its end throws;
 * - CG-37: a `tiles($t, $nm, sheet)` repeat's picture and frame name in a repeat built at run time,
 *   inline (`center($t)`, `text(…, $nm)`) and in a named element built by the builder.
 *
 * Companion fixture: test/examples/185-reviewP1Codegen/reviewP1Codegen.manim
 */
class ReviewP1CodegenTest extends BuilderTestBase {
	static inline var FIXTURE = "test/examples/185-reviewP1Codegen/reviewP1Codegen.manim";

	function createMp():bh.test.MultiProgrammable {
		return new bh.test.MultiProgrammable(TestResourceLoader.createLoader(false));
	}

	static function builderOf(name:String):LiveProgrammable {
		return BuilderTestBase.buildFromFile(FIXTURE, name, null, Incremental);
	}

	static function tileOf(live:LiveProgrammable, name:String, ?index:Int):String {
		final bmp = Std.downcast(live.getNamedDrawn(name, index), h2d.Bitmap);
		if (bmp == null || bmp.tile == null) return "<no bitmap>";
		final t = bmp.tile;
		return t.x + "," + t.y + " " + t.width + "x" + t.height;
	}

	static function sizeOf(live:LiveProgrammable, name:String):String {
		final obj = live.getNamedDrawn(name);
		if (obj == null) return "<none>";
		final b = obj.getSize();
		return Math.round(b.width) + "x" + Math.round(b.height);
	}

	static function textsOf(live:LiveProgrammable):String {
		return [for (t in BuilderTestBase.findAllTextDescendants(live.getRoot())) t.text].join("|");
	}

	// ==================== CG-25 ====================

	@Test
	public function testEnumTileNameAndFractionalIndex():Void {
		final built = builderOf("rpTileName");
		final inst:LiveProgrammable = cast createMp().rpTileName.create();
		Assert.equals(tileOf(built, "byKind"), tileOf(inst, "byKind"), "an enum names the tile");
		Assert.equals(tileOf(built, "byIndex"), tileOf(inst, "byIndex"), "3 / 2 is frame 1");
		built.setParameter("kind", "Arrow_dir0");
		inst.setParameter("kind", "Arrow_dir0");
		Assert.equals(tileOf(built, "byKind"), tileOf(inst, "byKind"), "after setParameter");
		Assert.notEquals("<no bitmap>", tileOf(inst, "byKind"));
	}

	// ==================== CG-30 ====================

	@Test
	public function testPixelsRectSizeFromAnExpression():Void {
		final built = builderOf("rpPixelsRect");
		final inst:LiveProgrammable = cast createMp().rpPixelsRect.create();
		Assert.equals(sizeOf(built, "px"), sizeOf(inst, "px"), "7 / 2 is 3 wide");
		Assert.equals(sizeOf(built, "pxs"), sizeOf(inst, "pxs"), "5 * 0.5 is 2 wide (truncated, not rounded)");
		built.setParameter("w", 10);
		inst.setParameter("w", 10);
		Assert.equals(sizeOf(built, "px"), sizeOf(inst, "px"), "after setParameter");
	}

	// ==================== CG-31 ====================

	@Test
	public function testPaletteAndArrayIndicesFromADivision():Void {
		final built = builderOf("rpIndices");
		final inst:LiveProgrammable = cast createMp().rpIndices.create();
		Assert.equals("one", textsOf(built));
		Assert.equals(textsOf(built), textsOf(inst), "$items[3 / 2] is items[1]");
		final builtSw = Std.downcast(built.getNamedDrawn("sw"), h2d.Bitmap);
		final instSw = Std.downcast(inst.getNamedDrawn("sw"), h2d.Bitmap);
		Assert.notNull(instSw);
		if (builtSw != null && instSw != null)
			Assert.equals(builtSw.color.toString(), instSw.color.toString(), "palette(tones, 3 / 2) is the second colour");
		var threw = false;
		try inst.setParameter("n", 9) catch (e:Dynamic) threw = true;
		Assert.isTrue(threw, "an array index past its end throws, as in the builder, rather than drawing null");
	}

	// ==================== CG-37 ====================

	@Test
	public function testTilesRepeatVariablesBuiltAtRunTime():Void {
		final built = builderOf("rpTilesVars");
		final inst:LiveProgrammable = cast createMp().rpTilesVars.create();
		Assert.equals(textsOf(built), textsOf(inst), "the frame names");
		Assert.isTrue(textsOf(inst).length > 0, "names drawn");
		for (i in 0...3) {
			final want = tileOf(built, "named", i);
			final got = tileOf(inst, "named", i);
			Assert.equals(want, got, "named[" + i + "] has its frame: " + want + " / " + got);
		}
		final builtBitmaps = [for (b in BuilderTestBase.findVisibleBitmapDescendants(built.getRoot())) b.tile.width + "x" + b.tile.height];
		final instBitmaps = [for (b in BuilderTestBase.findVisibleBitmapDescendants(inst.getRoot())) b.tile.width + "x" + b.tile.height];
		builtBitmaps.sort(Reflect.compare);
		instBitmaps.sort(Reflect.compare);
		Assert.equals(builtBitmaps.join(" "), instBitmaps.join(" "), "center($t) draws the frame, not placeholder.png");
	}

	// ==================== DEC-4 ====================

	/** What a call does: "ok", the BuilderError's code, or "plain: <message>" for anything else. */
	static function outcome(f:() -> Void):String {
		try {
			f();
			return "ok";
		} catch (e:bh.multianim.BuilderError) {
			return e.code == null ? "no code" : e.code;
		} catch (e:Dynamic) {
			return "plain: " + Std.string(e);
		}
	}

	static function textOf(live:LiveProgrammable):String {
		final t = Std.downcast(live.getNamedDrawn("lbl"), h2d.Text);
		return t == null ? "<no text>" : t.text;
	}

	@Test
	public function testSetParameterValueContract():Void {
		final built = builderOf("rpContract");
		final inst:LiveProgrammable = cast createMp().rpContract.create();
		for (live in [built, inst]) {
			final which = live == built ? "builder: " : "codegen: ";
			Assert.equals("ok", outcome(() -> live.setParameter("lvl", 5)), which + "5 is in 1..5");
			Assert.equals("invalid_param_value", outcome(() -> live.setParameter("lvl", 6)), which + "6 is past 1..5");
			Assert.equals("invalid_param_value", outcome(() -> live.setParameter("lvl", 0)), which + "0 is before 1..5");
			Assert.equals("invalid_param_value", outcome(() -> live.setParameter("lvl", "9")), which + "a range's text checked too");
			Assert.equals("ok", outcome(() -> live.setParameter("count", 3)), which + "a uint of 3");
			Assert.equals("invalid_param_value", outcome(() -> live.setParameter("count", -1)), which + "a uint is not below 0");
			Assert.equals("ok", outcome(() -> live.setParameter("on", 1)), which + "a bool takes 1");
			Assert.notNull(live.getNamedDrawn("onMark"), which + "1 is true");
			Assert.equals("ok", outcome(() -> live.setParameter("on", false)), which + "a bool takes false");
			Assert.equals("invalid_param_value", outcome(() -> live.setParameter("on", 2)), which + "a bool does not take 2");
			Assert.equals("ok", outcome(() -> live.setParameter("label", 42)), which + "a string takes any value");
			Assert.equals("42", textOf(live), which + "made text");
			Assert.equals("ok", outcome(() -> live.setParameter("f", "1.5")), which + "a float takes its text");
			Assert.equals("invalid_param_value", outcome(() -> live.setParameter("f", "wide")), which + "not a number");
			Assert.equals("unknown_param", outcome(() -> live.setParameter("nope", 1)), which + "an unknown parameter");
		}
		final lvlBuilt = Std.downcast(built.getNamedDrawn("lvlBox"), h2d.Bitmap);
		final lvlInst = Std.downcast(inst.getNamedDrawn("lvlBox"), h2d.Bitmap);
		Assert.equals(5.0, lvlBuilt.tile.width, "a refused value changed nothing (builder)");
		Assert.equals(5.0, lvlInst.tile.width, "a refused value changed nothing (codegen)");
	}

	@Test
	public function testBuildValuesCheckedAsSetParameter():Void {
		Assert.equals("invalid_param_value",
			outcome(() -> BuilderTestBase.buildFromFile(FIXTURE, "rpContract", ["lvl" => 7], Incremental)),
			"the builder refuses a range value past its bounds at a build");
		Assert.equals("invalid_param_value", outcome(() -> createMp().rpContract.create(7)), "codegen too");
		Assert.equals("invalid_param_value", outcome(() -> createMp().rpContract.create(2, -3)), "and a uint below 0");
	}
}
