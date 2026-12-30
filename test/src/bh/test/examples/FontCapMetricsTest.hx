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
		// a line read where it is in a longer text, as InkText reads each of its lines
		Assert.equals(3.0, FontManager.inkAlignWidthIn(font, "HH\n HH\nH ", 3, 6, 0.5), "\" HH\" in place");
		Assert.equals(-5.0, FontManager.inkAlignWidthIn(font, "H\nHH ", 2, 5, 0.5), "\"HH \" in place");
		Assert.equals(0.0, FontManager.inkAlignWidthIn(font, "HH\n\nHH", 3, 3, 0.5), "an empty line");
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

	/**
		A letter wider than the box stays on its line, with no empty line before it (big glyphs, a damage
		number in a box narrower than it).
	**/
	@Test
	public function testALetterWiderThanMaxWidthStaysOnItsLine():Void {
		final font = FontManager.getFontByName("o4b03");
		final oneLine = new bh.base.InkText(font);
		oneLine.text = "H";
		final lineHeight = oneLine.textHeight;
		for (align in [h2d.Text.Align.Left, h2d.Text.Align.Center, h2d.Text.Align.Right]) {
			final ink = new bh.base.InkText(font);
			ink.maxWidth = 3;
			ink.textAlign = align;
			ink.text = "H";
			Assert.equals(lineHeight, ink.textHeight, "one line, " + align);
		}
		final two = new bh.base.InkText(font);
		two.maxWidth = 3;
		two.text = "HH";
		Assert.equals(2 * lineHeight, two.textHeight, "two wide letters: a line each, no empty line before the first");
		final wrapped = new bh.base.InkText(font);
		wrapped.maxWidth = 12;
		wrapped.text = "HH HH";
		Assert.equals(2 * lineHeight, wrapped.textHeight, "a wrap at a space");
	}

	/** Lines are broken by InkText itself, the same with every Heaps: at a space, else inside the word. */
	@Test
	public function testLinesAreBrokenAndMeasured():Void {
		final font = FontManager.getFontByName("o4b03");
		final h = font.getChar("H".code).width, space = font.getChar(" ".code).width;
		function check(text:String, width:Null<Float>, spacing:Float, lines:String, sizes:Array<Float>, ?breaks:Bool) {
			final ink = new bh.base.InkText(font);
			ink.letterSpacing = spacing;
			ink.maxWidth = width;
			if (breaks == false) ink.lineBreak = false;
			final got:Array<Float> = [];
			final what = '"$text" in $width, spacing $spacing';
			Assert.equals(lines, @:privateAccess ink.splitRawText(text, 0, 0, got), what);
			Assert.same(sizes, got, what + ": " + got);
		}
		check("HH HH", 3 * h, 0, "HH\nHH", [2 * h, 2 * h]);
		check("HH HH", null, 0, "HH HH", [4 * h + space]);
		check("HH HH", 3 * h, 0, "HH HH", [4 * h + space], false);
		// inside a word: no line wider than the box, each letter counted on its own line
		check("HHHHH", 2.5 * h, 0, "HH\nHH\nH", [2 * h, 2 * h, h]);
		check("HHHHH", 2 * h + 3, 2, "H\nH\nH\nH\nH", [for (_ in 0...5) h + 2]);
		check("HH\n\nH", 2 * h, 0, "HH\n\nH", [2 * h, 0, h]);
		// a script without spaces: a line does not begin with a mark that closes
		final kanji = font.getChar("漢".code).width, stop = font.getChar("。".code).width;
		check("漢漢。漢", 2 * kanji, 0, "漢\n漢。\n漢", [kanji, kanji + stop, kanji]);
		check("", 10, 0, "", []);
	}

	/** Letter spacing after the last letter is not ink: a centred line stands in the middle with it too. */
	@Test
	public function testLetterSpacingKeepsACentredLineInTheMiddle():Void {
		final font = FontManager.getFontByName("o4b03");
		function start(spacing:Float):Float {
			final ink = new bh.base.InkText(font);
			ink.maxWidth = 100;
			ink.letterSpacing = spacing;
			ink.textAlign = h2d.Text.Align.Center;
			ink.text = "H";
			return startOf(ink);
		}
		Assert.equals(start(0), start(6), "one letter has nothing between");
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

	/** A font given the metrics its `.fnt` resource carries; one that carries none leaves it as it was. */
	@Test
	public function testSetMetricsFromFnt():Void {
		final font = FontManager.getFontByName("o4b03").clone();
		final carries = hxd.res.Any.fromBytes("fonts/carries.fnt",
			haxe.io.Bytes.ofString('info face="x" size=8 capTop=2.5 capHeight=3\ncommon lineHeight=8'));
		final plain = hxd.res.Any.fromBytes("fonts/plain.fnt", haxe.io.Bytes.ofString('info face="x" size=8\ncommon lineHeight=8'));
		Assert.isFalse(FontManager.setMetricsFromFnt(font, plain), "a .fnt without them");
		Assert.isNull(FontManager.metricsOf(font));
		Assert.isTrue(FontManager.setMetricsFromFnt(font, carries));
		Assert.equals("2,4,4,2", metricsSaid(font), "capTop and capHeight measured, the rest from the glyphs");
		Assert.isFalse(FontManager.setMetricsFromFnt(font, plain));
		Assert.equals("2,4,4,2", metricsSaid(font), "left as it was");
		FontManager.setMetrics(font, null);
	}

	/** A font's measured metrics go with its registration: gone with the last name it is registered under. */
	@Test
	public function testUnregisterTakesTheMeasuredMetricsAway():Void {
		final font = FontManager.getFontByName("o4b03").clone();
		FontManager.registerFont("measured-a", font);
		FontManager.registerFont("measured-b", font);
		FontManager.setMetrics(font, {capTop: 3, capHeight: 3});
		FontManager.unregisterFont("measured-a");
		Assert.notNull(FontManager.metricsOf(font), "still registered under another name: kept");
		FontManager.unregisterFont("measured-b");
		Assert.isNull(FontManager.metricsOf(font), "its last name gone: its metrics too, and the font is held no more");
		FontManager.registerFont("measured-a", font);
		Assert.equals("1,5,4,2", metricsSaid(font), "registered again: from its glyphs' boxes, as a font new to it");
		FontManager.unregisterFont("measured-a");
	}

	/** Kerning between the spaces at a line's ends and its letters moves the ink, as Heaps draws it. */
	@Test
	public function testInkAlignCountsKerningAtALinesEnds():Void {
		final font = FontManager.getFontByName("o4b03").clone();
		// 'H' after a space is drawn a pixel closer; a space after 'H' is 2 px narrower
		font.getChar("H".code).addKerning(" ".code, -1);
		font.getChar(" ".code).addKerning("H".code, -2);
		Assert.equals(2.0, FontManager.inkAlignWidth(font, " HH", 0.5), "lead: the space's 4 less 1, trail 1");
		Assert.equals(-3.0, FontManager.inkAlignWidth(font, "HH ", 0.5), "trail: 1 and the space's 4 less 2");
		Assert.equals(-3.0, FontManager.inkAlignWidth(font, "HH ", 1), "right: the same trail");
		final ink = new bh.base.InkText(font);
		ink.maxWidth = 41;
		ink.textAlign = h2d.Text.Align.Center;
		ink.text = " HH";
		// the line is 4 - 1 + 5 + 5 = 13 wide, its ink from 3 to 12: centred in 41 it starts at 16, the line at 13
		Assert.equals(13.0, startOf(ink), "the ink centred where Heaps draws it");
	}

	/** The offset a font is registered with moves left-aligned text alone: centred and right-aligned
	 *  text is placed by its ink, wherever the offset puts the glyphs. */
	@Test
	public function testRegisteredOffsetXLeavesCentredAndRightAlignedInkInPlace():Void {
		final plain = FontManager.getFontByName("o4b03").clone();
		final moved = FontManager.getFontByName("o4b03").clone();
		FontManager.registerFont("ink-offset", moved, 3, 0);
		function inkStart(font:h2d.Font, align:h2d.Text.Align):Float {
			final t = new bh.base.InkText(font);
			t.maxWidth = 41;
			t.textAlign = align;
			t.text = "HH";
			return startOf(t) + font.getChar("H".code).t.dx;
		}
		Assert.equals(inkStart(plain, Left) + 3, inkStart(moved, Left), "left-aligned: moved by the offset");
		Assert.equals(inkStart(plain, Center), inkStart(moved, Center), "centred: its ink in the middle, offset or not");
		Assert.equals(inkStart(plain, Right), inkStart(moved, Right), "right-aligned: its ink ends at the edge");
		FontManager.unregisterFont("ink-offset");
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
