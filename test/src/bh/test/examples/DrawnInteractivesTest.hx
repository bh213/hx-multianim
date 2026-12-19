package bh.test.examples;

import utest.Assert;
import bh.test.BuilderTestBase;
import bh.multianim.LiveProgrammable;

/**
 * DEC-5: `getInteractives()` lists the interactives of the arms drawn now, the same from a builder
 * result and a codegen instance: an `@()`/`@else` or `@switch` arm not shown is left out (its
 * bindings are dropped on resync and come back at `normal` when it is shown again).
 *
 * Fixture: test/examples/187-drawnInteractives/drawnInteractives.manim
 */
class DrawnInteractivesTest extends BuilderTestBase {
	static inline var FIXTURE = "test/examples/187-drawnInteractives/drawnInteractives.manim";

	static function idsOf(live:LiveProgrammable):String {
		final ids = [for (o in live.getInteractives()) o.multiAnimType.match(MAInteractive(_, _, _, _)) ? interactiveId(o) : "?"];
		ids.sort(Reflect.compare);
		return ids.join(",");
	}

	static function interactiveId(o:bh.base.MAObject):String {
		return switch o.multiAnimType {
			case MAInteractive(_, _, id, _): id;
			default: "?";
		}
	}

	function createMp():bh.test.MultiProgrammable {
		return new bh.test.MultiProgrammable(TestResourceLoader.createLoader(false));
	}

	function checkArms(what:String, live:LiveProgrammable):Void {
		Assert.equals("always,inBox,onlyA,swX", idsOf(live), what + ": the arms shown at first");
		live.setParameter("mode", "b");
		Assert.equals("always,inBox,onlyB,swX", idsOf(live), what + ": @else shown, @() not");
		live.setParameter("sw", "y");
		Assert.equals("always,inBox,onlyB,swY", idsOf(live), what + ": the other @switch arm");
		live.setParameter("mode", "a");
		Assert.equals("always,inBox,onlyA,swY", idsOf(live), what + ": back to the @() arm");
	}

	@Test
	public function testTheShownArmsInteractivesAreListed_Builder():Void {
		checkArms("builder", BuilderTestBase.buildFromFile(FIXTURE, "drawnArms", null, Incremental));
	}

	@Test
	public function testTheShownArmsInteractivesAreListed_Codegen():Void {
		checkArms("codegen", createMp().drawnArms.create());
	}

	/** A transition fades the old arm out: it is drawn (and listed) until the fade ends, then not. **/
	function checkFade(what:String, live:LiveProgrammable, setTm:bh.base.TweenManager->Void):Void {
		final tm = new bh.base.TweenManager();
		setTm(tm);
		Assert.equals("fadeA", idsOf(live), what + ": the first arm");
		live.setParameter("mode", "b");
		for (_ in 0...3) tm.update(0.02);
		Assert.isTrue(idsOf(live).indexOf("fadeB") >= 0, what + ": the arm fading in is listed mid-fade: " + idsOf(live));
		for (_ in 0...30) tm.update(0.02);
		Assert.equals("fadeB", idsOf(live), what + ": the faded-out arm is not listed once the fade ends");
		live.setParameter("mode", "a");
		for (_ in 0...30) tm.update(0.02);
		Assert.equals("fadeA", idsOf(live), what + ": and back");
	}

	@Test
	public function testAFadedOutArmIsNotListed_Builder():Void {
		final r = BuilderTestBase.buildFromFile(FIXTURE, "drawnFade", null, Incremental);
		checkFade("builder", r, tm -> r.setTweenManager(tm));
	}

	@Test
	public function testAFadedOutArmIsNotListed_Codegen():Void {
		final inst = createMp().drawnFade.create();
		checkFade("codegen", inst, tm -> inst.setTweenManager(tm));
	}
}
