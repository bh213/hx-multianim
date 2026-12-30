package bh.test.examples;

import utest.Assert;
import bh.test.BuilderTestBase;

/**
 * The P1 items of the 2026-09-26 whole-code review (`todo/review-2026-09-26-whole-code.md`) and the
 * 1.0 audit, fixed together on 2026-12-05:
 * - BLD-20: text and enum parameters in `${…}` joins and `<`/`>` comparisons;
 * - BLD-13: `apply {}` inside a constant-count `repeatable`;
 * - BLD-26: a tilegroup bakes only the winning arm of a loop-variable `@else`/`@default` chain;
 * - PRS-14: a `$param` where a literal name is required is an error;
 * - PRS-13: method calls in the X coordinate as in Y.
 */
class ReviewP1BatchTest extends BuilderTestBase {
	static function textOf(result:bh.multianim.MultiAnimBuilder.BuilderResult):String {
		final t = BuilderTestBase.findTextChild(result.object);
		return t == null ? "<no text>" : t.text;
	}

	// ==================== BLD-20 ====================

	@Test
	public function testTextParamsJoinInInterpolation():Void {
		final result = BuilderTestBase.buildFromSource("
			#test programmable(first:string=\"Ada\", last:string=\"Lovelace\") {
				text(dd, '${first + \" \" + last}', #FFFFFF): 0, 0
			}
		", "test", null, Incremental);
		Assert.equals("Ada Lovelace", textOf(result));
		result.setParameter("last", "Byron");
		Assert.equals("Ada Byron", textOf(result));
	}

	@Test
	public function testEnumParamJoinsByNameInInterpolation():Void {
		final result = BuilderTestBase.buildFromSource("
			#test programmable(kind:[fire, ice]=ice) {
				text(dd, '${kind + \"!\"}', #FFFFFF): 0, 0
			}
		", "test");
		Assert.equals("ice!", textOf(result));
	}

	@Test
	public function testTextParamsCompareAsText():Void {
		final result = BuilderTestBase.buildFromSource("
			#test programmable(a:string=\"apple\", b:string=\"banana\") {
				text(dd, ?($a < $b) \"less\" : \"not\", #FFFFFF): 0, 0
			}
		", "test", null, Incremental);
		Assert.equals("less", textOf(result));
		result.setParameter("a", "cherry");
		Assert.equals("not", textOf(result));
	}

	// ==================== BLD-13 ====================

	static final APPLY_IN_REPEAT = "
		#test programmable(p:int=0) {
			repeatable($i, step(3, dx: 10)) {
				#box[$i] layers() {
					apply {
						alpha: 1 - $i * 0.25
					}
					@($i => 1) apply {
						scale: 2
					}
					bitmap(generated(color(4, 4, #f00))): 0, 0
				}
			}
			text(dd, $p, #fff): 0, 40
		}
	";

	@Test
	public function testApplyInConstantCountRepeatIncremental():Void {
		final result = BuilderTestBase.buildFromSource(APPLY_IN_REPEAT, "test", null, Incremental);
		function check(when:String) {
			for (i in 0...3) {
				final box = result.getNamedDrawn("box", i);
				Assert.notNull(box, when + ": box " + i);
				if (box == null) continue;
				Assert.floatEquals(1 - i * 0.25, box.alpha, 0.0001, when + ": alpha of box " + i);
				Assert.floatEquals(i == 1 ? 2.0 : 1.0, box.scaleX, 0.0001, when + ": scale of box " + i);
			}
		}
		check("built");
		result.setParameter("p", 5);
		check("after setParameter");
	}

	@Test
	public function testApplyInConstantCountRepeatFull():Void {
		final result = BuilderTestBase.buildFromSource(APPLY_IN_REPEAT, "test");
		final box1 = result.getNamedDrawn("box", 1);
		Assert.notNull(box1);
		if (box1 != null) Assert.floatEquals(2.0, box1.scaleX, 0.0001);
	}

	// ==================== BLD-26 ====================

	static function findTileGroup(obj:h2d.Object):Null<h2d.TileGroup> {
		final tg = Std.downcast(obj, h2d.TileGroup);
		if (tg != null) return tg;
		for (i in 0...obj.numChildren) {
			final found = findTileGroup(obj.getChildAt(i));
			if (found != null) return found;
		}
		return null;
	}

	static final TILEGROUP_CHAINS = "
		#test programmable() {
			tileGroup {
				repeatable($i, step(4, dx: 10)) {
					@($i => 0) bitmap(generated(color(4, 4, #f00))): 0, 0
					@else($i => 1) bitmap(generated(color(4, 4, #0f0))): 0, 0
					@else bitmap(generated(color(4, 4, #00f))): 0, 0
					bitmap(generated(color(4, 4, #fff))): 0, 5
					@($i => 3) bitmap(generated(color(4, 4, #ff0))): 0, 10
					@default bitmap(generated(color(4, 4, #0ff))): 0, 10
				}
			}
		}
	";

	@Test
	public function testTileGroupBakesOnlyTheWinningArm():Void {
		for (mode in ["full", "incremental"]) {
			final result = mode == "full" ? BuilderTestBase.buildFromSource(TILEGROUP_CHAINS, "test")
				: BuilderTestBase.buildFromSource(TILEGROUP_CHAINS, "test", null, Incremental);
			final tg = findTileGroup(result.object);
			Assert.notNull(tg, mode);
			// 4 iterations: one arm of the first chain, the plain bitmap, and @($i => 3) or @default
			if (tg != null) Assert.equals(12, tg.count(), mode + ": tiles baked");
		}
	}

	// ==================== PRS-13 ====================

	@Test
	public function testMethodCallsInTheXCoordinate():Void {
		final result = BuilderTestBase.buildFromSource("
			#test programmable() {
				grid: 10, 20
				#a bitmap(generated(color(1, 1, #f00))): $grid.pos(3, 2).x, $grid.pos(3, 2).y
				#b bitmap(generated(color(1, 1, #f00))): $ctx.random(7, 7), 0
				#c bitmap(generated(color(1, 1, #f00))): $grid.pos(1, 1).offset(2, 3)
			}
		", "test");
		final a = result.getNamedDrawn("a");
		Assert.equals(30.0, a.x);
		Assert.equals(40.0, a.y);
		final b = result.getNamedDrawn("b");
		Assert.equals(7.0, b.x);
		final c = result.getNamedDrawn("c");
		Assert.equals(12.0, c.x);
		Assert.equals(23.0, c.y);
	}

	@Test
	public function testNumericTextParamStillAddsAsNumber():Void {
		final result = BuilderTestBase.buildFromSource("
			#test programmable(n:string=\"40\") {
				text(dd, '${n + 2}', #FFFFFF): 0, 0
			}
		", "test");
		Assert.equals("42", textOf(result));
	}

	// ==================== DEC-4 ====================

	static function parseError(source:String):String {
		try {
			BuilderTestBase.builderFromSource(source);
		} catch (e:Dynamic) {
			return Std.string(e);
		}
		return "";
	}

	@Test
	public function testRangeAndUintDefaultsChecked():Void {
		final past = parseError("
			#test programmable(lvl:1..5=9) {
				bitmap(generated(color(1, 1, #f00))): 0, 0
			}
		");
		Assert.isTrue(past.indexOf("outside its range 1..5") >= 0, "a range default past its bounds: " + past);
		final below = parseError("
			#test programmable(count:uint=-2) {
				bitmap(generated(color(1, 1, #f00))): 0, 0
			}
		");
		Assert.isTrue(below.indexOf("below 0") >= 0, "a uint default below 0: " + below);
		Assert.equals("", parseError("
			#test programmable(lvl:1..5=5, count:uint=0) {
				bitmap(generated(color(1, 1, #f00))): 0, 0
			}
		"), "the bounds themselves are fine");
	}

	@Test
	public function testWidgetsPassDisabledOnlyWhenDeclared():Void {
		final builder = BuilderTestBase.builderFromSource("
			#plainButton programmable(status:[normal, hover, pressed]=normal, buttonText:string=\"\") {
				text(dd, $buttonText, #ffffff): 0, 0
			}
			#plainCheckbox programmable(status:[normal, hover, pressed]=normal, checked:bool=false) {
				bitmap(generated(color(8, 8, #fff))): 0, 0
			}
		");
		final button = bh.ui.UIMultiAnimButton.UIStandardMultiAnimButton.create(builder, "plainButton", "Go");
		Assert.notNull(button.getObject(), "a button design without disabled builds");
		button.disabled = true;
		Assert.isTrue(button.disabled, "and can be disabled (status falls back to normal)");
		final checkbox = bh.ui.UIMultiAnimCheckbox.UIStandardMultiCheckbox.create(builder, "plainCheckbox", true);
		Assert.notNull(checkbox.getObject(), "a checkbox design without disabled builds");
	}
}
