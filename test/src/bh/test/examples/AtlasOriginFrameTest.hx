package bh.test.examples;

import utest.Assert;
import bh.test.BuilderTestBase;

/**
 * A trimmed atlas picture of an `origin: frame` entry (or page) is drawn where it sat in its untrimmed
 * frame, aligned and pivoted over the frame, and a flow gives it the frame's size; an `origin:
 * trimmed` one, or one that says nothing, is drawn as trimmed. test/res/framed.atlas2: every picture
 * 16x16 trimmed from a 24x24 cell, offset 4, 3 (y from the bottom: its top 24 - 16 - 3 = 5).
 */
class AtlasOriginFrameTest extends BuilderTestBase {
	static final FIXTURE = "test/examples/182-atlasOriginFrame/atlasOriginFrame.manim";

	function createMp():bh.test.MultiProgrammable {
		return new bh.test.MultiProgrammable(TestResourceLoader.createLoader(false));
	}

	static function bitmapsIn(o:h2d.Object, ?out:Array<h2d.Bitmap>):Array<h2d.Bitmap> {
		final list = out ?? [];
		if (Std.isOfType(o, h2d.Bitmap))
			list.push(cast o);
		for (i in 0...o.numChildren)
			bitmapsIn(o.getChildAt(i), list);
		return list;
	}

	static function firstOfType<T>(o:h2d.Object, cl:Class<T>):Null<T> {
		if (Std.isOfType(o, cl))
			return cast o;
		for (i in 0...o.numChildren) {
			final found = firstOfType(o.getChildAt(i), cl);
			if (found != null)
				return found;
		}
		return null;
	}

	/** Where a bitmap's picture is drawn from its own origin. */
	static function drawnAt(b:h2d.Bitmap):String {
		return b.tile.dx + ", " + b.tile.dy;
	}

	static function allDrawnAt(o:h2d.Object):String {
		return [for (b in bitmapsIn(o)) drawnAt(b)].join(" | ");
	}

	/** A flow's children laid out: their x, and the flow's size. **/
	static function flowLayout(o:h2d.Object):String {
		final flow = firstOfType(o, h2d.Flow);
		if (flow == null)
			return "no flow";
		flow.reflow();
		return "x " + [for (i in 0...flow.numChildren) flow.getChildAt(i).x].join(", ") + "; size " + flow.outerWidth + " x " + flow.outerHeight;
	}

	static final BY_NAME = [
		{name: "jewel", want: "4, 5", why: "a page whose header says origin: frame"},
		{name: "jewelTight", want: "0, 0", why: "an entry that says origin: trimmed over its page's frame"},
		{name: "frameEntry", want: "4, 5", why: "an entry that says origin: frame on a page that says nothing"},
		{name: "plainEntry", want: "0, 0", why: "an entry and page that say nothing: as trimmed, as before"},
	];

	static final ALIGNED = "-8, -7 | -20, -19 | -8, -7 | 4, -19 | -8, -8";

	@Test
	public function testBuilder_AnOriginFrameEntryIsDrawnWhereItSatInItsFrame():Void {
		for (c in BY_NAME) {
			final built = BuilderTestBase.buildFromFile(FIXTURE, "originByName", ["tileName" => c.name]);
			Assert.equals(c.want, allDrawnAt(built.object), c.name + ": " + c.why);
		}
	}

	@Test
	public function testBuilder_AlignAndPivotAreOverTheFrame():Void {
		// center, center; right, bottom; center(); pivot(0, 1); center() of a trimmed one (over its 16x16)
		final built = BuilderTestBase.buildFromFile(FIXTURE, "originAligned");
		Assert.equals(ALIGNED, allDrawnAt(built.object));
	}

	@Test
	public function testBuilder_AnIndexedEntryAndAChangedNameArePlacedAgain():Void {
		final indexed = BuilderTestBase.buildFromFile(FIXTURE, "originIndexed", ["frame" => 0], Incremental);
		Assert.equals("4, 5", allDrawnAt(indexed.object), "frame 0: offset 4, 3");
		indexed.setParameter("frame", 1);
		Assert.equals("2, 7", allDrawnAt(indexed.object), "frame 1: offset 2, 1, its top 24 - 16 - 1");

		final byName = BuilderTestBase.buildFromFile(FIXTURE, "originByName", ["tileName" => "jewel"], Incremental);
		final seen = [allDrawnAt(byName.object)];
		for (name in ["jewelTight", "frameEntry", "plainEntry"]) {
			byName.setParameter("tileName", name);
			seen.push(allDrawnAt(byName.object));
		}
		Assert.equals("4, 5 / 0, 0 / 4, 5 / 0, 0", seen.join(" / "), "each name as drawn when built with it");
	}

	@Test
	public function testBuilder_InAFlowTheFrameIsItsSize():Void {
		// two framed jewels a cell (24) apart, then a trimmed one of 16: 64 wide, 24 high
		final built = BuilderTestBase.buildFromFile(FIXTURE, "originFlow");
		Assert.equals("x 0, 24, 48; size 64 x 24", flowLayout(built.object));
	}

	@Test
	public function testBuilder_ATileGroupPlacesItInItsFrame():Void {
		final built = BuilderTestBase.buildFromFile(FIXTURE, "originTileGroup");
		final group = firstOfType(built.object, h2d.TileGroup);
		Assert.notNull(group, "a tile group");
		if (group == null)
			return;
		final b = group.getBounds(group);
		Assert.equals("4, 5, 20, 21", b.xMin + ", " + b.yMin + ", " + b.xMax + ", " + b.yMax, "the picture where it sat in its cell");
	}

	@Test
	public function testCodegen_PlacesAsTheBuilderDoes():Void {
		final mp = createMp();
		final byName:Dynamic = mp.atlasOriginByName.create("jewel");
		final seen = [allDrawnAt(cast byName)];
		for (name in ["jewelTight", "frameEntry", "plainEntry"]) {
			byName.setParameter("tileName", name);
			seen.push(allDrawnAt(cast byName));
		}
		Assert.equals("4, 5 / 0, 0 / 4, 5 / 0, 0", seen.join(" / "), "codegen: each name, built and set");

		Assert.equals(ALIGNED, allDrawnAt(cast mp.atlasOriginAligned.create()), "codegen: aligned and pivoted over the frame");

		final indexed:Dynamic = mp.atlasOriginIndexed.create(0);
		Assert.equals("4, 5", allDrawnAt(cast indexed), "codegen: frame 0");
		indexed.setParameter("frame", 1);
		Assert.equals("2, 7", allDrawnAt(cast indexed), "codegen: frame 1");

		Assert.equals("x 0, 24, 48; size 64 x 24", flowLayout(cast mp.atlasOriginFlow.create()), "codegen: in a flow the frame is its size");
	}

	@Test
	public function testAnInlineAtlasEntryTakesOriginFrame():Void {
		final built = BuilderTestBase.buildFromSource("
			#inl atlas2(\"ui-0.png\") {
				jewel: 0, 0, 16, 16, offset: 4, 3, orig: 24, 24, origin: frame
				tight: 0, 0, 16, 16, offset: 4, 3, orig: 24, 24, origin: trimmed
				plain: 0, 0, 16, 16, offset: 4, 3, orig: 24, 24
			}
			#p programmable() {
				bitmap(sheet(\"inl\", \"jewel\")): 0, 0
				bitmap(sheet(\"inl\", \"tight\")): 0, 0
				bitmap(sheet(\"inl\", \"plain\")): 0, 0
			}
		", "p");
		Assert.equals("4, 5 | 0, 0 | 0, 0", allDrawnAt(built.object));
	}

	@Test
	public function testAnOriginOtherThanFrameOrTrimmedIsAnError():Void {
		var message:Null<String> = null;
		try {
			BuilderTestBase.buildFromSource('#p programmable() { bitmap(sheet("framedBad", "jewel")): 0, 0 }', "p");
		} catch (e:Dynamic) {
			message = Std.string(e);
		}
		Assert.notNull(message, "origin: sideways is refused");
		if (message != null)
			Assert.isTrue(message.indexOf("origin") >= 0 && message.indexOf("sideways") >= 0, "the error names the property and the value: " + message);
	}
}
