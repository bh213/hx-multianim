package bh.test.examples;

import utest.Assert;
import bh.base.FontManager;
import bh.test.BuilderTestBase;

/**
 * $ctx.font("name").capTop / .capHeight: the capitals' glyph box ('H': its BMFont yoffset and
 * height), with capTop 0 and capHeight = baseLine for a font without 'H'. The builder and the
 * codegen both read them through FontManager.capTop / capHeight and must give the same numbers.
 *
 * Companion fixture:
 * test/examples/179-fontCapMetrics/fontCapMetrics.manim
 */
class FontCapMetricsTest extends BuilderTestBase {
	static inline var FIXTURE = "test/examples/179-fontCapMetrics/fontCapMetrics.manim";
	static inline var NO_CAPS = "nocaps-test";

	/** For each font: capTop, capHeight, and the y that centres the capitals in a 20 px box. */
	static final CASES:Array<{font:String, capTop:Int, capHeight:Int, centred:Int}> = [
		// o4b03: lineHeight 8, base 6, 'H' yoffset 1 height 5
		{font: "o4b03", capTop: 1, capHeight: 5, centred: 6},
		// m6x11: 'H' yoffset -1 height 13
		{font: "m6x11", capTop: -1, capHeight: 13, centred: 4},
		// m3x6 is registered with offsetY -5: 'H' yoffset 5 - 5 = 0, height 6
		{font: "m3x6", capTop: 0, capHeight: 6, centred: 7},
		// o4b03 without its 'H': capTop 0, capHeight = baseLine 6
		{font: NO_CAPS, capTop: 0, capHeight: 6, centred: 7},
	];

	function setup():Void {
		final font = FontManager.getFontByName("o4b03").clone();
		@:privateAccess font.glyphs.remove("H".code);
		FontManager.registerFont(NO_CAPS, font);
	}

	function teardown():Void {
		FontManager.unregisterFont(NO_CAPS);
	}

	function createMp():bh.test.MultiProgrammable {
		return new bh.test.MultiProgrammable(TestResourceLoader.createLoader(false));
	}

	/** Where the generated bitmap `width` px wide sits under `root`, as "x,y". */
	static function posOf(root:h2d.Object, width:Int):String {
		for (b in BuilderTestBase.findVisibleBitmapDescendants(root)) {
			if (Std.int(b.tile.width) != width) continue;
			var x = 0.0, y = 0.0;
			var o:h2d.Object = b;
			while (o != null && o != root) {
				x += o.x;
				y += o.y;
				o = o.parent;
			}
			return x + "," + y;
		}
		return "none";
	}

	static function check(root:h2d.Object, c:{font:String, capTop:Int, capHeight:Int, centred:Int}, label:String):Void {
		Assert.equals(c.capTop + "," + c.capHeight, posOf(root, 2), label + " " + c.font + ": (capTop, capHeight)");
		Assert.equals("0," + c.centred, posOf(root, 3), label + " " + c.font + ": the capitals centred in a 20 px box");
	}

	@Test
	public function testFontManagerValues():Void {
		for (c in CASES) {
			final font = FontManager.getFontByName(c.font);
			Assert.equals(c.capTop, Std.int(FontManager.capTop(font)), c.font + ": capTop");
			Assert.equals(c.capHeight, Std.int(FontManager.capHeight(font)), c.font + ": capHeight");
		}
	}

	@Test
	public function testBuilder():Void {
		for (c in CASES) {
			final result = BuilderTestBase.buildFromFile(FIXTURE, "fontCaps", ["font" => c.font]);
			check(result.object, c, "builder");
		}
	}

	@Test
	public function testCodegen():Void {
		for (c in CASES) {
			final inst:Dynamic = createMp().fontCaps.create(c.font);
			check(cast inst, c, "codegen");
		}
	}

	/** Measured metrics given to a font (`setMetrics`) replace the 'H' box, scaled with the font. */
	@Test
	public function testMeasuredMetrics():Void {
		final font = FontManager.getFontByName("o4b03").clone();
		// o4b03 from its glyphs: 'H' 1+5, x-height 6 - 2 = 4, descent 8 - 6 = 2
		Assert.equals("1,5,4,2", metricsSaid(font), "from the glyphs' boxes");
		FontManager.setMetrics(font, {capTop: 2.5, capHeight: 3, xHeight: 3, descent: 1});
		Assert.equals("2,4,3,1", metricsSaid(font), "measured: floor(2.5), ceil(5.5) - 2");
		font.resizeTo(16);
		Assert.equals("5,6,6,2", metricsSaid(font), "at twice the size");
		FontManager.setMetrics(font, null);
		Assert.equals("2,10,8,4", metricsSaid(font), "taken away: the 'H' box again, at its new size");
	}

	@Test
	public function testMetricsOfFnt():Void {
		final m = FontManager.metricsOfFnt('info face="Exo 2" size=30 sdf=3 capTop=9 capHeight=21 xHeight=15.5 descent=6\ncommon lineHeight=36');
		Assert.notNull(m);
		Assert.equals("9,21,15.5,6", m.capTop + "," + m.capHeight + "," + m.xHeight + "," + m.descent);
		final partial = FontManager.metricsOfFnt('info face="x" capTop=1 capHeight=7\r\ncommon');
		Assert.equals("1,7,null,null", partial.capTop + "," + partial.capHeight + "," + partial.xHeight + "," + partial.descent);
		Assert.isNull(FontManager.metricsOfFnt('info face="x" size=8\ncommon capTop=1 capHeight=7'), "only the info line");
		Assert.isNull(FontManager.metricsOfFnt('<?xml version="1.0"?><font>'), "not the text form");
	}

	/** A line centred or right-aligned by its ink: o4b03's 'H' is 4 px of ink in an advance of 5. */
	@Test
	public function testInkAlign():Void {
		final font = FontManager.getFontByName("o4b03");
		Assert.equals(-1.0, FontManager.inkAlignWidth(font, "HH", 0.5), "centred: lead 0, trail 1");
		Assert.equals(-1.0, FontManager.inkAlignWidth(font, "HH", 1), "right: the trail");
		Assert.equals(-5.0, FontManager.inkAlignWidth(font, "HH ", 0.5), "a space after (4) counts as trail");
		Assert.equals(3.0, FontManager.inkAlignWidth(font, " HH", 0.5), "a space before (4) as lead");
		Assert.equals(0.0, FontManager.inkAlignWidth(font, "   ", 0.5), "no letters");
		for (align in [h2d.Text.Align.Center, h2d.Text.Align.Right]) {
			final ink = new bh.base.InkText(font);
			final plain = new h2d.Text(font);
			for (t in [ink, plain]) {
				t.maxWidth = 41;
				t.textAlign = align;
				t.text = "HH";
			}
			final inkStart = startOf(ink), plainStart = startOf(plain);
			if (align == h2d.Text.Align.Center) {
				Assert.equals(15.0, plainStart, "Heaps centres by the advances: ink 15 to 24 in 41");
				Assert.equals(16.0, inkStart, "InkText: ink 16 to 25, its middle the width's");
			} else {
				Assert.equals(31.0, plainStart, "Heaps: the ink ends a pixel short of 41");
				Assert.equals(32.0, inkStart, "InkText: the ink ends at 41");
			}
		}
		final multi = new bh.base.InkText(font);
		multi.maxWidth = 41;
		multi.textAlign = h2d.Text.Align.Center;
		multi.text = "HH\nH";
		Assert.equals(16.0, startOf(multi), "each line by its own ink: HH at 16, H at 18");
	}

	/** A distance field's boxes carry its blur on every side: measured, a right edge takes it off too. */
	@Test
	public function testInkAlignPadding():Void {
		final font = FontManager.getFontByName("o4b03").clone();
		// 'H' box from 1: ink measured from 3 is a padding of 2 on every side
		FontManager.setMetrics(font, {capTop: 3, capHeight: 3});
		Assert.equals(0.0, FontManager.inkPad(font), "a bitmap font has no padding");
		Assert.equals(-1.0, FontManager.inkAlignWidth(font, "HH", 1), "so its right edge is the box's");
		font.type = SignedDistanceField(Alpha, 0.5, 0.1);
		Assert.equals(2.0, FontManager.inkPad(font), "a distance field's: the ink below the box");
		Assert.equals(-1.0, FontManager.inkAlignWidth(font, "HH", 0.5), "it cancels in a centre");
		Assert.equals(-3.0, FontManager.inkAlignWidth(font, "HH", 1), "a right edge takes it off");
		FontManager.setMetrics(font, null);
		Assert.equals(0.0, FontManager.inkPad(font), "not measured: not known");
	}

	/** Builder and codegen both draw `text(...)` as InkText, and read xHeight and descent. */
	@Test
	public function testInkFixture():Void {
		final built = BuilderTestBase.buildFromFile(FIXTURE, "fontInk", null);
		final inst:Dynamic = createMp().fontInk.create();
		for (pair in [{root: built.object, label: "builder"}, {root: (cast inst : h2d.Object), label: "codegen"}]) {
			Assert.equals("4,2", posOf(pair.root, 4), pair.label + ": (xHeight, descent)");
			final text = findText(pair.root);
			Assert.notNull(text, pair.label + ": its text");
			if (text == null) continue;
			Assert.isTrue(Std.isOfType(text, bh.base.InkText), pair.label + ": drawn as InkText");
			Assert.equals(16.0, startOf(text), pair.label + ": centred by its ink");
		}
	}

	static function metricsSaid(font:h2d.Font):String {
		return [FontManager.capTop(font), FontManager.capHeight(font), FontManager.xHeight(font), FontManager.descent(font)]
			.map(v -> Std.string(Std.int(v))).join(",");
	}

	/** Where a text's first line starts, as Heaps placed it. */
	static function startOf(t:h2d.Text):Float {
		@:privateAccess t.initGlyphs(t.text, false);
		return @:privateAccess t.calcXMin;
	}

	static function findText(o:h2d.Object):Null<h2d.Text> {
		final t = Std.downcast(o, h2d.Text);
		if (t != null) return t;
		for (c in o) {
			final f = findText(c);
			if (f != null) return f;
		}
		return null;
	}

	/** A change of the font param moves both markers, in both backends. */
	@Test
	public function testFontParamChange():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "fontCaps", null, Incremental);
		final inst:Dynamic = createMp().fontCaps.create();
		check(result.object, CASES[0], "builder default");
		check(cast inst, CASES[0], "codegen default");
		for (c in CASES) {
			result.setParameter("font", c.font);
			inst.setParameter("font", c.font);
			check(result.object, c, "builder after setParameter");
			check(cast inst, c, "codegen after setParameter");
		}
	}
}
