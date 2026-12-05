package bh.test.examples;

import utest.Assert;
import bh.test.BuilderTestBase;
import bh.multianim.LiveProgrammable;

/**
 * DEC-9: a colour's alpha byte is drawn as written by `generated(color(…))`, `graphics()` and
 * `text`/`richText`, in the builder and in codegen; `#RRGGBB` stays opaque. A colour parameter
 * taken down to alpha 0 and up again draws see-through, then opaque (a zero top byte drew
 * opaque black before). Game code's helpers keep reading `0xRRGGBB` as opaque.
 *
 * Fixture: test/examples/186-colourAlpha/colourAlpha.manim (`colourAlphaParam`); visual test 186.
 */
class ColourAlphaTest extends BuilderTestBase {
	static inline var FIXTURE = "test/examples/186-colourAlpha/colourAlpha.manim";

	/** An object drawn alone into a picture cleared to transparent, as 0xAARRGGBB. **/
	static function drawn(o:h2d.Object, w:Int, h:Int):hxd.Pixels {
		final parent = o.parent;
		final scene = new h2d.Scene();
		scene.addChild(o);
		scene.syncOnly(0);
		final texture = new h3d.mat.Texture(w, h, [Target]);
		texture.clear(0, 0);
		o.drawTo(texture);
		final pixels = texture.capturePixels();
		texture.dispose();
		o.remove();
		scene.dispose();
		if (parent != null) parent.addChild(o);
		pixels.convert(BGRA);
		return pixels;
	}

	static function alphaAt(pixels:hxd.Pixels, x:Int, y:Int):Int
		return (pixels.getPixel(x, y) >>> 24) & 0xFF;

	function checkBackend(what:String, live:LiveProgrammable):Void {
		final steps:Array<{color:Int, alpha:Int}> = [
			{color: 0xFFFF0000, alpha: 255},
			{color: 0x80FF0000, alpha: 128},
			{color: 0x00FF0000, alpha: 0},
			{color: 0xFFFF0000, alpha: 255},
		];
		for (step in steps) {
			live.setParameter("c", step.color);
			final pixels = drawn(live.getRoot(), 24, 8);
			final shown = what + " c=0x" + StringTools.hex(step.color, 8);
			Assert.isTrue(Math.abs(alphaAt(pixels, 1, 1) - step.alpha) <= 2, shown + ": the tile's alpha is " + alphaAt(pixels, 1, 1));
			Assert.isTrue(Math.abs(alphaAt(pixels, 9, 1) - step.alpha) <= 2, shown + ": the filled rect's alpha is " + alphaAt(pixels, 9, 1));
			final label = Std.downcast(live.getNamedDrawn("label"), h2d.Text);
			Assert.notNull(label, what + ": the label is a text");
			if (label != null)
				Assert.floatEquals(step.alpha / 255, label.color.w, 0.01, shown + ": the text's alpha");
		}
	}

	@Test
	public function testAColourParameterIsDrawnWithItsAlpha_Builder():Void {
		checkBackend("builder", BuilderTestBase.buildFromFile(FIXTURE, "colourAlphaParam", null, Incremental));
	}

	@Test
	public function testAColourParameterIsDrawnWithItsAlpha_Codegen():Void {
		final mp = new bh.test.MultiProgrammable(TestResourceLoader.createLoader(false));
		checkBackend("codegen", mp.colourAlphaParam.create());
	}

	function checkPixels(what:String, live:LiveProgrammable):Void {
		final pl = Std.downcast(live.getNamedDrawn("px"), bh.base.PixelLine.PixelLines);
		Assert.notNull(pl, what + ": px is a PixelLines");
		if (pl == null) return;
		final expected = [0x80FF0000, 0x40FF0000, 0xBF00FF00, 0x7F0000FF, 0xFFFFFFFF];
		for (x in 0...expected.length) {
			final got = pl.data.getPixel(x, 0);
			Assert.equals(StringTools.hex(expected[x], 8), StringTools.hex(got, 8), what + ": pixel " + x);
		}
	}

	@Test
	public function testPixelsColoursKeepTheirAlpha_Builder():Void {
		checkPixels("builder", BuilderTestBase.buildFromFile(FIXTURE, "colourAlphaPixels", null, Incremental));
	}

	@Test
	public function testPixelsColoursKeepTheirAlpha_Codegen():Void {
		final mp = new bh.test.MultiProgrammable(TestResourceLoader.createLoader(false));
		checkPixels("codegen", mp.colourAlphaPixels.create());
	}

	@Test
	public function testGameCodeRectanglesStayOpaque():Void {
		// TileHelper is game code's: 0xRRGGBB (zero top byte) is opaque, as HeapsUtils.solidTile reads it
		final opaque = bh.ui.UIElement.TileHelper.gameColor(0x00FFFF);
		Assert.equals(0xFF00FFFF, opaque, "0xRRGGBB made opaque");
		Assert.equals(0x8000FFFF, bh.ui.UIElement.TileHelper.gameColor(0x8000FFFF), "an alpha byte kept");
		final rect = Std.string(bh.ui.UIElement.TileHelper.generatedRect(2, 2));
		Assert.stringContains("RVInteger(" + Std.string(0xFF000000) + ")", rect, "generatedRect is opaque black");
	}
}
