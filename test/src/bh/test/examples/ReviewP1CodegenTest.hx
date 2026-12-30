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

	// ==================== Text that looks like a number ====================

	static function widthOf(live:LiveProgrammable, name:String):Float {
		final bmp = Std.downcast(live.getNamedDrawn(name), h2d.Bitmap);
		return bmp == null || bmp.tile == null ? -1 : bmp.tile.width;
	}

	static function namedText(live:LiveProgrammable, name:String):String {
		final t = Std.downcast(live.getNamedDrawn(name), h2d.Text);
		return t == null ? "<no text>" : t.text;
	}

	// a:string="10", b:string="9": "10" < "9" as text, and "10" + "9" joined, in both backends
	@Test
	public function testTextThatLooksLikeANumberIsComparedAndJoinedAsText():Void {
		final built = builderOf("rpTextNumbers");
		final inst:LiveProgrammable = cast createMp().rpTextNumbers.create();
		Assert.equals(7.0, widthOf(inst, "lt"), "codegen: \"10\" < \"9\" as text");
		Assert.equals(7.0, widthOf(built, "lt"), "builder: \"10\" < \"9\" as text, as codegen");
		Assert.equals("109", namedText(inst, "sum"), "codegen: joined");
		Assert.equals("109", namedText(built, "sum"), "builder: joined, as codegen");
		built.setParameter("b", "11");
		inst.setParameter("b", "11");
		Assert.equals(widthOf(inst, "lt"), widthOf(built, "lt"), "after setParameter");
		Assert.equals(namedText(inst, "sum"), namedText(built, "sum"), "after setParameter");
	}

	@Test
	public function testTextThatReadsAsANumberIsAddedToANumberInBothBackends():Void {
		final built = builderOf("rpTextPlusNumber");
		final inst:LiveProgrammable = cast createMp().rpTextPlusNumber.create();
		for (live in [built, inst]) {
			final which = live == built ? "builder: " : "codegen: ";
			Assert.equals("42", namedText(live, "num"), which + "\"40\" + 2");
			Assert.equals("45", namedText(live, "chain"), which + "\"40\" + 2 + 3");
			Assert.equals("abc2", namedText(live, "word"), which + "\"abc\" + 2 is joined");
			Assert.equals("40abc", namedText(live, "both"), which + "text and text are joined");
			Assert.equals("-39", namedText(live, "neg"), which + "-\"40\" + 1");
			Assert.equals("-abc1", namedText(live, "negWord"), which + "-\"abc\" + 1 is joined");
			Assert.equals("high1", namedText(live, "enumPlus"), which + "an enum value is no number: joined");
			live.setParameter("n", "7.5");
			Assert.equals("9.5", namedText(live, "num"), which + "\"7.5\" + 2 after setParameter");
			Assert.equals("12.5", namedText(live, "chain"), which + "\"7.5\" + 2 + 3 after setParameter");
		}
	}

	// ==================== A [name] the styles do not declare ====================

	@Test
	public function testUndeclaredTagInRichTextIsTextAndTheStyleAroundItCloses():Void {
		final built = builderOf("rpRichParam");
		final inst:LiveProgrammable = cast createMp().rpRichParam.create();
		for (live in [built, inst]) {
			final which = live == built ? "builder: " : "codegen: ";
			live.setParameter("t", "[gold]Press [A] to jump[/]");
			Assert.equals("<gold>Press [A] to jump</gold>", namedText(live, "rt"), which + "[A] is text, [/] closes [gold]");
		}
	}

	// ==================== .x / .y of a hex cell chain ====================

	static function posOf(live:LiveProgrammable, name:String):String {
		final obj = live.getNamedDrawn(name);
		return obj == null ? "<none>" : obj.x + "," + obj.y;
	}

	@Test
	public function testHexCellChainAxisInEitherPosition():Void {
		final built = builderOf("rpHexChainAxis");
		final inst:LiveProgrammable = cast createMp().rpHexChainAxis.create();
		final inX = built.getNamedDrawn("inX");
		final inY = built.getNamedDrawn("inY");
		Assert.notNull(inX);
		Assert.notNull(inY);
		if (inX != null && inY != null)
			Assert.notEquals(0.0, inX.x, "precondition: the corner is off the origin");
		for (name in ["inX", "inY", "off", "dyn"])
			Assert.equals(posOf(built, name), posOf(inst, name), name + ": codegen places it as the builder");
		built.setParameter("k", 3);
		inst.setParameter("k", 3);
		Assert.equals(posOf(built, "dyn"), posOf(inst, "dyn"), "dyn after setParameter");
		Assert.notEquals("<none>", posOf(inst, "dyn"));
	}

	// ==================== NaN and infinities ====================

	@Test
	public function testNaNAndInfinityAreNoWholeNumbers():Void {
		final built = builderOf("rpIntParam");
		final inst:LiveProgrammable = cast createMp().rpIntParam.create();
		for (live in [built, inst]) {
			final which = live == built ? "builder: " : "codegen: ";
			Assert.equals("invalid_param_value", outcome(() -> live.setParameter("n", Math.NaN)), which + "NaN");
			Assert.equals("invalid_param_value", outcome(() -> live.setParameter("n", Math.POSITIVE_INFINITY)), which + "+infinity");
			Assert.equals("invalid_param_value", outcome(() -> live.setParameter("n", Math.NEGATIVE_INFINITY)), which + "-infinity");
			Assert.equals("0", namedText(live, "lbl"), which + "nothing changed");
		}
	}

	@Test
	public function testNaNAndInfinityAreNoNumbersOnAnyPlatform():Void {
		// refused as a value, by what it is and not by what its text reads as: HashLink reads "inf" as a
		// number on Windows and as none on Linux
		final built = builderOf("rpFloatParam");
		final inst:LiveProgrammable = cast createMp().rpFloatParam.create();
		for (live in [built, inst]) {
			final which = live == built ? "builder: " : "codegen: ";
			live.setParameter("f", 1.5);
			Assert.equals("invalid_param_value", outcome(() -> live.setParameter("f", Math.NaN)), which + "NaN");
			Assert.equals("invalid_param_value", outcome(() -> live.setParameter("f", Math.POSITIVE_INFINITY)), which + "+infinity");
			Assert.equals("invalid_param_value", outcome(() -> live.setParameter("f", Math.NEGATIVE_INFINITY)), which + "-infinity");
			Assert.equals("1.5", namedText(live, "lbl"), which + "nothing changed");
		}
		// and what a build is given, as what is set
		for (bad in [Math.NaN, Math.POSITIVE_INFINITY, Math.NEGATIVE_INFINITY]) {
			final given:Map<String, Dynamic> = ["f" => bad];
			Assert.equals("invalid_param_value", outcome(() -> BuilderTestBase.buildFromFile(FIXTURE, "rpFloatParam", given, Incremental)), "a build with " + bad);
		}
		// a number goes as it is, not by its text
		final sum = 0.1 + 0.2;
		switch bh.multianim.MultiAnimParser.dynamicValueToIndex("f", bh.multianim.MultiAnimParser.DefinitionType.PPTFloat, sum, s -> throw s) {
			case ValueF(f): Assert.isTrue(f == sum, "every digit of it: " + f);
			default: Assert.fail("a float's value");
		}
	}
}
