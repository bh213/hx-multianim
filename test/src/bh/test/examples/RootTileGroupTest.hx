package bh.test.examples;

import utest.Assert;
import bh.test.BuilderTestBase;

/**
 * CG-24: a root `programmable tilegroup(…)` is baked into one `h2d.TileGroup` in codegen too (the
 * builder bakes it, as `startBuild` does), with the instance's parameters. A param conditional in
 * it is refused at macro time there (a compile error, not testable here) and at build time in the
 * builder (`BuilderUnitTest.testRootFormTileGroupConditionalOnParam_*`).
 *
 * Fixture: test/examples/188-rootTileGroup/rootTileGroup.manim; visual test 188.
 */
class RootTileGroupTest extends BuilderTestBase {
	static inline var FIXTURE = "test/examples/188-rootTileGroup/rootTileGroup.manim";

	static function tileGroupsUnder(o:h2d.Object, out:Array<h2d.TileGroup>):Array<h2d.TileGroup> {
		final tg = Std.downcast(o, h2d.TileGroup);
		if (tg != null) out.push(tg);
		for (i in 0...o.numChildren) tileGroupsUnder(o.getChildAt(i), out);
		return out;
	}

	static function tileCount(o:h2d.Object):Int {
		var n = 0;
		for (tg in tileGroupsUnder(o, [])) n += tg.count();
		return n;
	}

	@Test
	public function testCodegenBakesTheRootIntoOneTileGroup():Void {
		final mp = new bh.test.MultiProgrammable(TestResourceLoader.createLoader(false));
		final inst:h2d.Object = mp.rootTileGroup.create();
		final groups = tileGroupsUnder(inst, []);
		Assert.equals(1, groups.length, "one TileGroup holds the whole content");
		var bitmaps = 0;
		function countBitmaps(o:h2d.Object) {
			if (Std.isOfType(o, h2d.Bitmap)) bitmaps++;
			for (i in 0...o.numChildren) countBitmaps(o.getChildAt(i));
		}
		countBitmaps(inst);
		Assert.equals(0, bitmaps, "no element is drawn on its own");
		final built = BuilderTestBase.buildFromFile(FIXTURE, "rootTileGroup");
		Assert.equals(tileCount(built.object), tileCount(inst), "as many tiles as the builder bakes");
		Assert.equals(7, tileCount(inst), "strip + 5 cells + the placed cell");
	}

	@Test
	public function testCodegenBakesWithTheInstanceParameters():Void {
		final mp = new bh.test.MultiProgrammable(TestResourceLoader.createLoader(false));
		final inst:h2d.Object = mp.rootTileGroup.create(2, 40);
		Assert.equals(4, tileCount(inst), "strip + 2 cells + the placed cell");
		final built = BuilderTestBase.buildFromFile(FIXTURE, "rootTileGroup", ["n" => 2, "gap" => 40]);
		Assert.equals(tileCount(built.object), tileCount(inst), "the builder bakes as many with the same parameters");
	}
}
