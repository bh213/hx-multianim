package bh.test.examples;

import utest.Assert;
import bh.test.BuilderTestBase;

/**
 * A repeat whose iteration count is param-dependent is built again whole, in both backends:
 * codegen's runtime-rebuild branch (ProgrammableCodeGen.rebuildRepeatChildren, the body emitted by
 * generateRuntimeChildExprs, unsupported kinds forwarded to the builder untracked) and the builder's
 * (the body built with incrementalMode=false). Nothing in the body is tracked on its own, so every
 * param the body uses is a rebuild trigger of the repeat, beside its count: setParameter on one
 * makes the body again with the new value. Each kind the fallback forwards untracked is pinned
 * here: an interactive id, a dynamicRef target, a conditional gate, a child position. (These once
 * pinned a rejection as untracked_param, which replaced a silent no-op; the rebuild replaced both.)
 *
 * Companion fixture:
 * test/examples/114-codegenRepeatFallbackUntracked/codegenRepeatFallbackUntracked.manim
 */
class CodegenRepeatFallbackUntrackedTest extends BuilderTestBase {
	static inline var FIXTURE = "test/examples/114-codegenRepeatFallbackUntracked/codegenRepeatFallbackUntracked.manim";

	function createMp():bh.test.MultiProgrammable {
		return new bh.test.MultiProgrammable(TestResourceLoader.createLoader(false));
	}

	static function runAndCatch(fn:() -> Void):Null<String> {
		try { fn(); return null; }
		catch (e:Dynamic) return Std.string(e);
	}

	/** The ids of the interactives an instance or result lists, sorted. */
	static function interactiveIds(source:bh.ui.UIInteractiveSource):String {
		final ids:Array<String> = [];
		for (o in source.getInteractives())
			switch o.multiAnimType {
				case MAInteractive(_, _, id, _): ids.push(id);
				default:
			}
		ids.sort(Reflect.compare);
		return ids.join(",");
	}

	/** The red of the pixel at (x, y), drawn alone into a picture: leafA is red, leafB green. */
	static function redAt(o:h2d.Object, x:Int, y:Int):Int {
		final scene = new h2d.Scene();
		final parent = o.parent;
		scene.addChild(o);
		scene.syncOnly(0);
		final texture = new h3d.mat.Texture(140, 20, [Target]);
		texture.clear(0, 0);
		o.drawTo(texture);
		final pixels = texture.capturePixels();
		texture.dispose();
		o.remove();
		scene.dispose();
		if (parent != null) parent.addChild(o);
		pixels.convert(BGRA);
		return (pixels.getPixel(x, y) >> 16) & 0xFF;
	}

	/** Where the first bitmap under `root` starts, across. */
	static function firstBitmapX(root:h2d.Object):Float {
		var x = Math.POSITIVE_INFINITY;
		for (b in BuilderTestBase.findVisibleBitmapDescendants(root))
			x = Math.min(x, b.getBounds(root).xMin);
		return x;
	}

	@Test
	public function testParamDepRepeat_InteractiveId_Builder_Rebuilds():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "paramDepRepeatUntrackedId", null, Incremental);
		Assert.equals("btn,btn", interactiveIds(result), "precondition");
		Assert.isNull(runAndCatch(() -> result.setParameter("myId", "other")), "setParameter(myId) rebuilds the repeat");
		Assert.equals("other,other", interactiveIds(result), "each iteration's interactive has the new id");
	}

	@Test
	public function testParamDepRepeat_InteractiveId_Codegen_Rebuilds():Void {
		final inst:Dynamic = createMp().paramDepRepeatUntrackedId.create();
		Assert.isNull(runAndCatch(() -> inst.setMyId("other")), "codegen typed setter rebuilds the repeat");
		Assert.equals("other,other", interactiveIds(inst), "codegen: the new id");
		Assert.isNull(runAndCatch(() -> inst.setParameter("myId", "another")), "codegen setParameter rebuilds the repeat");
		Assert.equals("another,another", interactiveIds(inst), "codegen: the new id again");
	}

	/** dynamicRef target: `$template` names the referenced programmable. */
	@Test
	public function testParamDepRepeat_DynRefTarget_Builder_Rebuilds():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "paramDepRepeatUntrackedDynRefTarget", null, Incremental);
		Assert.equals(0xFF, redAt(result.object, 5, 5), "precondition: leafA, red");
		Assert.isNull(runAndCatch(() -> result.setParameter("template", "leafB")), "setParameter(template) rebuilds the repeat");
		Assert.equals(0, redAt(result.object, 5, 5), "leafB, green, in the first iteration");
		Assert.equals(0, redAt(result.object, 65, 5), "and in the second");
	}

	@Test
	public function testParamDepRepeat_DynRefTarget_Codegen_Rebuilds():Void {
		final inst:Dynamic = createMp().paramDepRepeatUntrackedDynRefTarget.create();
		Assert.isNull(runAndCatch(() -> inst.setTemplate("leafB")), "codegen typed setter rebuilds the repeat");
		Assert.equals(0, redAt(cast inst, 5, 5), "codegen: leafB, green");
		Assert.isNull(runAndCatch(() -> inst.setParameter("template", "leafA")), "codegen setParameter rebuilds the repeat");
		Assert.equals(0xFF, redAt(cast inst, 65, 5), "codegen: leafA, red, again");
	}

	/** Conditional visibility: `$mode` gates @() / @else on children inside the body. */
	@Test
	public function testParamDepRepeat_ConditionalRef_Builder_TriggersRebuild():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "paramDepRepeatUntrackedCondition", null, Incremental);
		final msg = runAndCatch(() -> result.setParameter("mode", "b"));
		Assert.isNull(msg, 'builder conditional rebuild: setParameter("mode", "b") must not throw — got: $msg');
		Assert.equals(0, redAt(result.object, 5, 5), "the @else arm, green");
	}

	@Test
	public function testParamDepRepeat_ConditionalRef_Codegen_TriggersRebuild():Void {
		final inst:Dynamic = createMp().paramDepRepeatUntrackedCondition.create();
		// `mode` is an enum [a,b] — codegen typed setter expects the int index.
		final msg = runAndCatch(() -> inst.setMode(1));
		Assert.isNull(msg, 'codegen conditional rebuild: setMode(1) must not throw — got: $msg');
		Assert.equals(0, redAt(cast inst, 5, 5), "codegen: the @else arm, green");
		final msg2 = runAndCatch(() -> inst.setParameter("mode", "a"));
		Assert.isNull(msg2, 'codegen conditional rebuild: setParameter("mode", "a") must not throw — got: $msg2');
		Assert.equals(0xFF, redAt(cast inst, 5, 5), "codegen: the @() arm, red, again");
	}

	/** Child position: `$offX` is a body child's x. */
	@Test
	public function testParamDepRepeat_ChildPos_Builder_Rebuilds():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "paramDepRepeatUntrackedChildPos", null, Incremental);
		Assert.equals(5.0, firstBitmapX(result.object), "precondition");
		Assert.isNull(runAndCatch(() -> result.setParameter("offX", 25)), "setParameter(offX) rebuilds the repeat");
		Assert.equals(25.0, firstBitmapX(result.object), "the child at its new x");
	}

	@Test
	public function testParamDepRepeat_ChildPos_Codegen_Rebuilds():Void {
		final inst:Dynamic = createMp().paramDepRepeatUntrackedChildPos.create();
		Assert.isNull(runAndCatch(() -> inst.setOffX(25)), "codegen typed setter rebuilds the repeat");
		Assert.equals(25.0, firstBitmapX(cast inst), "codegen: the child at its new x");
		Assert.isNull(runAndCatch(() -> inst.setParameter("offX", 30)), "codegen setParameter rebuilds the repeat");
		Assert.equals(30.0, firstBitmapX(cast inst), "codegen: and again");
	}
}
