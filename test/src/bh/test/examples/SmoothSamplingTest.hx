package bh.test.examples;

import utest.Assert;
import bh.test.BuilderTestBase;

/**
 * How a picture is sampled: `smooth: yes | no` on an element (its drawables, and those of the
 * elements inside a container, an inner one's own winning), and an atlas page that says `smooth:
 * yes` (its pictures drawn smoothed unless their element says otherwise). Everything else draws as
 * before: Nearest, the scene's default. test/res/smoothPage.atlas2 says `smooth: yes`; framed.atlas2
 * says nothing.
 */
class SmoothSamplingTest extends BuilderTestBase {
	static final FIXTURE = "test/examples/183-smoothSampling/smoothSampling.manim";

	static function bitmapsIn(o:h2d.Object, ?out:Array<h2d.Bitmap>):Array<h2d.Bitmap> {
		final list = out ?? [];
		if (Std.isOfType(o, h2d.Bitmap))
			list.push(cast o);
		for (i in 0...o.numChildren)
			bitmapsIn(o.getChildAt(i), list);
		return list;
	}

	/** Each bitmap's own `smooth`: true, false, or null (the default). */
	static function smoothOf(root:h2d.Object):String {
		return [for (b in bitmapsIn(root)) Std.string(b.smooth)].join(",");
	}

	/** The filter each bitmap's texture is drawn with: each drawn alone, its texture's filter read
	 *  back as the draw left it. */
	static function filtersDrawn(root:h2d.Object):String {
		final scene = new h2d.Scene();
		scene.addChild(root);
		scene.syncOnly(0);
		final out = [];
		for (b in bitmapsIn(root)) {
			final texture = new h3d.mat.Texture(64, 16, [Target]);
			b.drawTo(texture);
			texture.dispose();
			out.push(Std.string(b.tile.getTexture().filter));
		}
		root.remove();
		scene.dispose();
		return out.join(",");
	}

	@Test
	public function testAnElementsSmoothReachesTheDrawablesInsideIt():Void {
		final built = BuilderTestBase.buildFromFile(FIXTURE, "smoothElements");
		// its own yes; none (the default); a container's yes on its child; a child's own no over it
		Assert.equals("true,null,true,false", smoothOf(built.object));
	}

	@Test
	public function testAnAtlasPageThatSaysSmoothDrawsItsPicturesSmoothed():Void {
		final built = BuilderTestBase.buildFromFile(FIXTURE, "smoothAtlas");
		// the smooth page's picture; a page that says nothing; the smooth page's with smooth: no
		Assert.equals("Linear,Nearest,Nearest", filtersDrawn(built.object));
	}

	@Test
	public function testCodegenSamplesAsTheBuilderDoes():Void {
		final mp = new bh.test.MultiProgrammable(TestResourceLoader.createLoader(false));
		Assert.equals("true,null,true,false", smoothOf(cast mp.smoothElements.create()), "codegen: each element's smooth, as the builder");
		Assert.equals("Linear,Nearest,Nearest", filtersDrawn(cast mp.smoothAtlas.create()), "codegen: the page's smooth, as the builder");
	}

	/** A repeat whose count is a parameter builds its pictures again on every change: each sampled as
	 *  its container's `smooth: yes` and its own `smooth: no` say, in both backends, after a rebuild too. */
	@Test
	public function testAParamCountRepeatsPicturesAreSampledAsTheirElementsSay():Void {
		final built = BuilderTestBase.buildFromFile(FIXTURE, "smoothRepeat", null, Incremental);
		Assert.equals("true,false,true,false", smoothOf(built.object), "builder");
		built.setParameter("count", 3);
		Assert.equals("true,false,true,false,true,false", smoothOf(built.object), "builder, rebuilt");

		final mp = new bh.test.MultiProgrammable(TestResourceLoader.createLoader(false));
		final inst = mp.smoothRepeat.create();
		Assert.equals("true,false,true,false", smoothOf(inst), "codegen");
		inst.setCount(3);
		Assert.equals("true,false,true,false,true,false", smoothOf(inst), "codegen, rebuilt");
	}

	/** A page read again without its `smooth:` (a hot reload of the `.atlas2`) is drawn as the scene
	 *  says once more, not as the header it no longer has. */
	@Test
	public function testAPageReadAgainWithoutSmoothNoLongerAsksForIt():Void {
		function read(header:String):h3d.mat.Texture {
			final text = "rpgm-floor.png\nsize: 32, 24\nformat: RGBA8888\n" + header + "dot\n  rotate: false\n  xy: 0, 0\n  size: 16, 16\n  orig: 16, 16\n  offset: 0, 0\n";
			final atlas = new bh.base.Atlas2(new hxd.fs.BytesFileSystem.BytesFileEntry("smoothReread.atlas2", haxe.io.Bytes.ofString(text)));
			return atlas.getContents().get("dot")[0].t.getTexture();
		}
		final texture = read("smooth: yes\n");
		Assert.isTrue(bh.base.Smooth.SmoothTextures.smoothFor(texture, false), "the page asks for smooth");
		Assert.equals(texture, read(""), "read again: the same page texture (the loader's cached image)");
		Assert.isFalse(bh.base.Smooth.SmoothTextures.smoothFor(texture, false), "read again without smooth: as the scene says");
	}
}
