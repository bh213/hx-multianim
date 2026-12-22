package bh.test.examples;

import utest.Assert;
import bh.test.BuilderTestBase;
import bh.multianim.BuilderError;
import bh.multianim.MultiAnimBuilder.BuilderResult;
import bh.ui.UIElement;
import bh.ui.UIElement.UIScreenEvent;

/**
 * The builder (incremental) against codegen (@:manim) on the same programmables:
 * - a layout point picked by a param (`layout(name, $idx)`, with and without `.offset()`)
 *   follows the param in codegen as in the builder;
 * - a @final computed from a param follows the param in both backends: in a bitmap, in a
 *   dynamicRef forward, and as an interactive id (whose param then cannot be set); a repeat
 *   count from a constant @final keeps the body's own params tracked;
 * - a @final names what a staticRef or dynamicRef places, and one that uses a param (declared
 *   in a nested block too) swaps the template when the param changes; a constant one is placed
 *   as by its name, with no container, in the builder as in codegen;
 * - a @final, a @switch or an unconditional apply between conditionals starts a fresh chain
 *   for a later @default, in codegen as in the builder;
 * - `bit[N]` tests int params and loop variables, and comparisons test a flags param's value,
 *   in the builder as in codegen;
 * - a @switch arm whose pattern uses a param re-selects when that param changes;
 * - a value whose apply threw is applied again when it is set again;
 * - loop variables reach a tileGroup and particles inside a statically unrolled repeat;
 * - a repeat with step offsets puts its items in its one container, each moved by its offset,
 *   in codegen as in the builder (unrolled or built at runtime, 1D and 2D); a repeat with no
 *   container of its own inside one moves with the iteration it is in, and keeps all its items;
 * - a @final inside a param-dependent repeat body takes each iteration's loop variable.
 *
 * Companion fixture: test/examples/164-codegenParityReview/codegenParityReview.manim
 */
class CodegenParityReviewTest extends BuilderTestBase {
	static inline var FIXTURE = "test/examples/164-codegenParityReview/codegenParityReview.manim";

	function createMp():bh.test.MultiProgrammable {
		return new bh.test.MultiProgrammable(TestResourceLoader.createLoader(false));
	}

	static function errorOf(fn:Void -> Void):Null<String> {
		try {
			fn();
			return null;
		} catch (e:Dynamic) {
			return Std.string(e);
		}
	}

	static function offsetToRoot(obj:h2d.Object, root:h2d.Object):{x:Float, y:Float} {
		var x = 0.0;
		var y = 0.0;
		var o:Null<h2d.Object> = obj;
		while (o != null && o != root) {
			x += o.x;
			y += o.y;
			o = o.parent;
		}
		return {x: x, y: y};
	}

	/** "x,y" of each visible bitmap, relative to the root, in scene-graph order. */
	static function bitmapPositions(root:h2d.Object):String {
		return [
			for (b in BuilderTestBase.findVisibleBitmapDescendants(root)) {
				final p = offsetToRoot(b, root);
				Std.int(p.x) + "," + Std.int(p.y);
			}
		].join(";");
	}

	/** x of each visible bitmap relative to the root, sorted. */
	static function bitmapXs(root:h2d.Object):String {
		final xs = [for (b in BuilderTestBase.findVisibleBitmapDescendants(root)) Std.int(offsetToRoot(b, root).x)];
		xs.sort((a, b) -> a - b);
		return xs.join(",");
	}

	static function widths(root:h2d.Object):String {
		final ws = [for (b in BuilderTestBase.findVisibleBitmapDescendants(root)) Std.int(b.tile.width)];
		ws.sort((a, b) -> a - b);
		return ws.join(",");
	}

	static function sizes(root:h2d.Object):String {
		return [for (b in BuilderTestBase.findVisibleBitmapDescendants(root)) Std.int(b.tile.width) + "x" + Std.int(b.tile.height)].join(";");
	}

	/** xMin of each tileGroup's baked content in its own space, sorted. */
	static function tileGroupXMins(root:h2d.Object):String {
		final out:Array<Int> = [];
		collectTileGroupXMins(root, out);
		out.sort((a, b) -> a - b);
		return out.join(",");
	}

	static function collectTileGroupXMins(obj:h2d.Object, out:Array<Int>):Void {
		if (Std.isOfType(obj, h2d.TileGroup)) {
			final tg:h2d.TileGroup = cast obj;
			out.push(Std.int(tg.getBounds(tg).xMin));
		}
		for (i in 0...obj.numChildren)
			collectTileGroupXMins(obj.getChildAt(i), out);
	}

	/** Particle count of every group of every particle system, sorted. */
	static function particleCounts(root:h2d.Object):String {
		final out:Array<Int> = [];
		collectParticleCounts(root, out);
		out.sort((a, b) -> a - b);
		return out.join(",");
	}

	static function collectParticleCounts(obj:h2d.Object, out:Array<Int>):Void {
		if (Std.isOfType(obj, bh.base.Particles)) {
			final particles:bh.base.Particles = cast obj;
			for (group in particles.getGroups())
				out.push(group.nparts);
		}
		for (i in 0...obj.numChildren)
			collectParticleCounts(obj.getChildAt(i), out);
	}

	/** errorOf's text of an untracked_param rejection (BuilderError's message names the slots). */
	static function isUntrackedParamError(err:Null<String>):Bool {
		return err != null && err.indexOf("incremental-unsupported") >= 0;
	}

	// ==================== A layout point picked by a param ====================

	@Test
	public function testLayoutPointByParam_Builder_FollowsTheParam():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpLayoutIdx", null, Incremental);
		Assert.equals("300,200", bitmapPositions(result.object), "builder: on point 1 of cpRow");
		result.setParameter("idx", 2);
		Assert.equals("500,200", bitmapPositions(result.object), "builder: on point 2 once idx is 2");
	}

	@Test
	public function testLayoutPointByParam_Codegen_FollowsTheParam():Void {
		final inst:Dynamic = createMp().cpLayoutIdx.create();
		Assert.equals("300,200", bitmapPositions(cast inst), "codegen: on point 1 of cpRow, not left at 0,0");
		inst.setParameter("idx", 2);
		Assert.equals("500,200", bitmapPositions(cast inst), "codegen: on point 2 once idx is 2");
	}

	@Test
	public function testLayoutPointByParamWithOffset_Builder_FollowsTheParam():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpLayoutIdxOffset", null, Incremental);
		Assert.equals("305,200", bitmapPositions(result.object), "builder: point 1 of cpRow plus 5");
		result.setParameter("idx", 2);
		Assert.equals("505,200", bitmapPositions(result.object), "builder: point 2 plus 5 once idx is 2");
	}

	@Test
	public function testLayoutPointByParamWithOffset_Codegen_FollowsTheParam():Void {
		final inst:Dynamic = createMp().cpLayoutIdxOffset.create();
		Assert.equals("305,200", bitmapPositions(cast inst), "codegen: point 1 of cpRow plus 5, not left at 0,0");
		inst.setParameter("idx", 2);
		Assert.equals("505,200", bitmapPositions(cast inst), "codegen: point 2 plus 5 once idx is 2");
	}

	// ==================== A @final computed from a param ====================

	@Test
	public function testParamDependentFinal_Builder_FollowsItsParam():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpFinalLive", null, Incremental);
		Assert.equals("10x10", sizes(result.object), "builder: dbl = x * 2 = 10 wide, y = 10 high");
		result.setParameter("x", 10);
		Assert.equals("20x10", sizes(result.object), "builder: setting x makes the @final 20 at once, not on the next unrelated change");
		result.setParameter("y", 12);
		Assert.equals("20x12", sizes(result.object), "builder: an unrelated param leaves the @final as it is");
	}

	@Test
	public function testParamDependentFinal_Codegen_FollowsItsParam():Void {
		final inst:Dynamic = createMp().cpFinalLive.create();
		Assert.equals("10x10", sizes(cast inst), "codegen: dbl = x * 2 = 10 wide, y = 10 high");
		inst.setParameter("x", 10);
		Assert.equals("20x10", sizes(cast inst), "codegen: setting x makes the @final 20 at once");
		inst.setParameter("y", 12);
		Assert.equals("20x12", sizes(cast inst), "codegen: an unrelated param leaves the @final as it is");
	}

	@Test
	public function testAFinalNamesWhatARefPlaces_Builder():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpFinalRefTarget", null, Incremental);
		Assert.equals("9x4;3x4;9x4;3x4", sizes(result.object), "builder: fixed is cpRefWide, picked is $kind (cpRefNarrow)");
		result.setParameter("kind", "cpRefWide");
		Assert.equals("9x4;9x4;9x4;9x4", sizes(result.object), "builder: the staticRef and the dynamicRef of picked follow kind");
		result.setParameter("kind", "cpRefNarrow");
		Assert.equals("9x4;3x4;9x4;3x4", sizes(result.object), "builder: and follow it back");
	}

	@Test
	public function testAFinalNamesWhatARefPlaces_Codegen():Void {
		final inst:Dynamic = createMp().cpFinalRefTarget.create();
		Assert.equals("9x4;3x4;9x4;3x4", sizes(cast inst), "codegen: fixed is cpRefWide, picked is $kind (cpRefNarrow), not programmables called fixed and picked");
		inst.setParameter("kind", "cpRefWide");
		Assert.equals("9x4;9x4;9x4;9x4", sizes(cast inst), "codegen: the staticRef and the dynamicRef of picked follow kind");
		inst.setParameter("kind", "cpRefNarrow");
		Assert.equals("9x4;3x4;9x4;3x4", sizes(cast inst), "codegen: and follow it back");
	}

	@Test
	public function testADynamicRefOfAConstantFinalIsPlacedAsByItsName():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpFinalRefTarget", null, Incremental);
		final inst:Dynamic = createMp().cpFinalRefTarget.create();
		final builderRef:BuilderResult = result.getDynamicRef("cpRefWide");
		final codegenRef:BuilderResult = inst.getDynamicRef("cpRefWide");
		Assert.equals(depthUnder(codegenRef.object, cast inst), depthUnder(builderRef.object, result.object),
			"dynamicRef($fixed) sits as deep in the builder's tree as in codegen's: no container for a template that never changes");
		#if MULTIANIM_DEV
		final ctx = result.incrementalContext;
		Assert.equals(1, ctx == null ? -1 : ctx.getDynamicNameBindingsCount(), "builder: only $picked, which uses a param, follows one");
		#end
	}

	@Test
	public function testADynamicRefOfAFinalNoParamReachesHasNoContainer():Void {
		final constBuilt = BuilderTestBase.buildFromFile(FIXTURE, "cpConstExprRef", null, Incremental);
		final constInst:Dynamic = createMp().cpConstExprRef.create();
		Assert.equals("9x4", sizes(cast constInst), "codegen: \"cpRef\" + \"Wide\" is cpRefWide");
		Assert.equals(bitmapDepths(constBuilt.object), bitmapDepths(cast constInst),
			"a constant expression: as deep in codegen's tree as in the builder's, no container");

		final loopBuilt = BuilderTestBase.buildFromFile(FIXTURE, "cpLoopFinalRef", null, Incremental);
		final loopInst:Dynamic = createMp().cpLoopFinalRef.create();
		Assert.equals("3x4;9x4", sizes(cast loopInst), "codegen: each iteration's target");
		// Measured against the same repeat placing a programmable by its name, in each backend
		final namedBuilt = BuilderTestBase.buildFromFile(FIXTURE, "cpLoopNamedRef", null, Incremental);
		final namedInst:Dynamic = createMp().cpLoopNamedRef.create();
		Assert.equals(bitmapDepths(namedBuilt.object), bitmapDepths(loopBuilt.object), "builder: an @final of a loop variable is placed as by its name");
		Assert.equals(bitmapDepths(cast namedInst), bitmapDepths(cast loopInst), "codegen: the same");
	}

	@Test
	public function testARepeatWithStepOffsetsPlacesItsItemsAsTheBuilderDoes():Void {
		final built = BuilderTestBase.buildFromFile(FIXTURE, "cpStepRepeats", null, Incremental);
		final inst:Dynamic = createMp().cpStepRepeats.create();
		Assert.equals(bitmapPlaces(built.object), bitmapPlaces(cast inst), "the same places, as deep in codegen's tree as in the builder's");
		built.setParameter("w", 7);
		inst.setParameter("w", 7);
		Assert.equals(bitmapPlaces(built.object), bitmapPlaces(cast inst), "an item's position that follows a param keeps its offset");
		built.setParameter("n", 3);
		inst.setParameter("n", 3);
		Assert.equals(bitmapPlaces(built.object), bitmapPlaces(cast inst), "and repeats built again at runtime");
	}

	@Test
	public function testANestedRepeatMovesWithTheIterationItIsIn():Void {
		final built = BuilderTestBase.buildFromFile(FIXTURE, "cpNestedStepRepeats", null, Incremental);
		final inst:Dynamic = createMp().cpNestedStepRepeats.create();
		final firstRow = [for (b in BuilderTestBase.findVisibleBitmapDescendants(built.object)) if (b.tile.width == 2) b];
		Assert.equals("0,10,20", [for (b in firstRow) if (b.y == 0) Std.int(b.x)].join(","), "builder: the inner repeat's items in each step of the outer one");
		Assert.equals(bitmapPlaces(built.object), bitmapPlaces(cast inst), "the builder places them as codegen does");
		built.setParameter("w", 3);
		inst.setParameter("w", 3);
		Assert.equals(bitmapPlaces(built.object), bitmapPlaces(cast inst), "an item's position that follows a param keeps the outer offset");
		built.setParameter("n", 3);
		inst.setParameter("n", 3);
		Assert.equals(bitmapPlaces(built.object), bitmapPlaces(cast inst), "and when the outer repeat is built again");
	}

	/** Each visible bitmap's depth under `root` and its position there (x, y summed up the parents). */
	static function bitmapPlaces(root:h2d.Object):String {
		return [
			for (b in BuilderTestBase.findVisibleBitmapDescendants(root)) {
				var x = 0.0;
				var y = 0.0;
				var n:h2d.Object = b;
				while (n != null && n != root) {
					x += n.x;
					y += n.y;
					n = n.parent;
				}
				(depthUnder(b, root) + '@$x,$y');
			}
		].join(" ");
	}

	/** How deep under `root` each visible bitmap is. */
	static function bitmapDepths(root:h2d.Object):String {
		return [for (b in BuilderTestBase.findVisibleBitmapDescendants(root)) depthUnder(b, root)].join(",");
	}

	/** How many parents up from `o` `root` is (-1 when it is not above it). */
	static function depthUnder(o:h2d.Object, root:h2d.Object):Int {
		var depth = 0;
		var n = o;
		while (n != null && n != root) {
			n = n.parent;
			depth++;
		}
		return n == root ? depth : -1;
	}

	@Test
	public function testADynamicRefFollowsAFinalOfANestedBlock_Builder():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpFinalRefNested", null, Incremental);
		Assert.equals("3x4", sizes(result.object), "builder: inner is $kind (cpRefNarrow)");
		result.setParameter("kind", "cpRefWide");
		Assert.equals("9x4", sizes(result.object), "builder: the dynamicRef of inner follows kind, inner out of scope by then");
	}

	@Test
	public function testADynamicRefFollowsAFinalOfANestedBlock_Codegen():Void {
		final inst:Dynamic = createMp().cpFinalRefNested.create();
		Assert.equals("3x4", sizes(cast inst), "codegen: inner is $kind (cpRefNarrow)");
		inst.setParameter("kind", "cpRefWide");
		Assert.equals("9x4", sizes(cast inst), "codegen: the dynamicRef of inner follows kind");
	}

	@Test
	public function testDynamicRefForwardThroughFinal_Builder_UpdatesTheChild():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpFinalFwd", null, Incremental);
		Assert.equals("10", widths(result.object), "builder: the child gets v = fw = 10");
		result.setParameter("x", 10);
		Assert.equals("20", widths(result.object), "builder: setting x forwards v = fw = 20 to the child");
	}

	@Test
	public function testDynamicRefForwardThroughFinal_Codegen_UpdatesTheChild():Void {
		final inst:Dynamic = createMp().cpFinalFwd.create();
		Assert.equals("10", widths(cast inst), "codegen: the child gets v = fw = 10");
		inst.setParameter("x", 10);
		Assert.equals("20", widths(cast inst), "codegen: setting x forwards v = fw = 20 to the child");
	}

	@Test
	public function testRepeatCountFromConstantFinal_Builder_KeepsBodyParamsTracked():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpFinalCount", null, Incremental);
		Assert.equals("0,10,20", bitmapXs(result.object), "builder: N = 3 iterations, 10 apart");
		final err = errorOf(() -> result.setParameter("ox", 5));
		Assert.isNull(err, 'builder: a constant @final count is no param, so the body stays incremental and ox can be set; got $err');
		Assert.equals("5,15,25", bitmapXs(result.object), "builder: every iteration moves by ox and keeps its step");
	}

	@Test
	public function testRepeatCountFromConstantFinal_Codegen_KeepsBodyParamsTracked():Void {
		final inst:Dynamic = createMp().cpFinalCount.create();
		Assert.equals("0,10,20", bitmapXs(cast inst), "codegen: N = 3 iterations, 10 apart");
		final err = errorOf(() -> inst.setParameter("ox", 5));
		Assert.isNull(err, 'codegen: a constant @final count unrolls like a literal one, so ox can be set; got $err');
		Assert.equals("5,15,25", bitmapXs(cast inst), "codegen: every iteration moves by ox and keeps its step");
	}

	@Test
	public function testInteractiveIdFromParamFinal_Builder_RejectsSettingTheParam():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpFinalId", null, Incremental);
		final err = errorOf(() -> result.setParameter("x", 6));
		Assert.isTrue(isUntrackedParamError(err),
			'builder: x reaches the frozen interactive id through a @final, so setting it throws untracked_param as it does for an id that names x; got $err');
	}

	@Test
	public function testInteractiveIdFromParamFinal_Codegen_RejectsSettingTheParam():Void {
		final inst:Dynamic = createMp().cpFinalId.create();
		final err = errorOf(() -> inst.setParameter("x", 6));
		Assert.notNull(err, "codegen: x reaches the frozen interactive id through a @final, so setting it throws");
		Assert.stringContains("interactive id", Std.string(err), "codegen: the rejection names the interactive id");
	}

	// ==================== A stateanim's file built from parameters, @scale from one (request 37) ====================

	static function assertAnimFile(live:bh.multianim.LiveProgrammable, backend:String):Void {
		for (name in ["byParam", "joined", "byFinal"]) {
			final sm = Std.downcast(live.getNamedDrawn(name), bh.stateanim.AnimationSM);
			Assert.notNull(sm, '$backend: $name is a stateanim');
			if (sm != null)
				Assert.isTrue(sm.animationStates.exists("fire-up"), '$backend: $name plays marine.anim, its file built from ' + (name == "byFinal" ? "a @final" : "the parameter"));
		}
		final joined = Std.downcast(live.getNamedDrawn("joined"), bh.stateanim.AnimationSM);
		if (joined != null)
			Assert.equals("r", joined.currentSelector.get("direction"), '$backend: an enum parameter in a selector is its value\'s name');
		Assert.floatEquals(2, live.getNamedDrawn("byParam").scaleX, 0.001, '$backend: @scale($$size) scales a stateanim');
		Assert.floatEquals(2, live.getNamedDrawn("placed").scaleX, 0.001, '$backend: @scale($$size) scales a placed programmable');
	}

	@Test
	public function testStateanimFileFromParameters_Builder_BuildsAndIsFrozen():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpAnimFile", null, Incremental);
		assertAnimFile(result, "builder");
		final err = errorOf(() -> result.setParameter("kind", "marine"));
		Assert.isTrue(isUntrackedParamError(err) && err.indexOf("stateanim file") >= 0,
			'builder: the file is worked out at the build, so its parameter cannot be set after; got $err');
		result.setParameter("size", 3);
		Assert.floatEquals(3, result.getNamedDrawn("byParam").scaleX, 0.001, "builder: the stateanim's scale follows size");
		Assert.floatEquals(3, result.getNamedDrawn("placed").scaleX, 0.001, "builder: the placed programmable's scale follows size");
	}

	@Test
	public function testStateanimFileFromParameters_Codegen_BuildsAndIsFrozen():Void {
		final inst:Dynamic = createMp().cpAnimFile.create();
		final live:bh.multianim.LiveProgrammable = cast inst;
		assertAnimFile(live, "codegen");
		final err = errorOf(() -> inst.setParameter("kind", "marine"));
		Assert.notNull(err, "codegen: the file's parameter cannot be set after create");
		Assert.stringContains("stateanim file", Std.string(err), "codegen: the rejection names the stateanim's file");
		inst.setParameter("size", 3);
		Assert.floatEquals(3, live.getNamedDrawn("byParam").scaleX, 0.001, "codegen: the stateanim's scale follows size");
		Assert.floatEquals(3, live.getNamedDrawn("placed").scaleX, 0.001, "codegen: the placed programmable's scale follows size");
	}

	@Test
	public function testEllipseIsCentredWithTwoRadii():Void {
		final built = BuilderTestBase.buildFromFile(FIXTURE, "cpEllipse", null, Incremental);
		final inst:Dynamic = createMp().cpEllipse.create();
		for (pair in [{backend: "builder", root: built.object}, {backend: "codegen", root: (cast inst : h2d.Object)}]) {
			final b = pair.root.getBounds(pair.root);
			Assert.floatEquals(30, b.xMin, 0.5, pair.backend + ': 20 to the left of its middle at 50');
			Assert.floatEquals(70, b.xMax, 0.5, pair.backend + ': and 20 to the right');
			Assert.floatEquals(40, b.yMin, 0.5, pair.backend + ': 10 above');
			Assert.floatEquals(60, b.yMax, 0.5, pair.backend + ': and 10 below');
		}
	}

	// ==================== A chain broken by a @final, a @switch or an apply ====================

	@Test
	public function testDefaultAfterChainBrokenByFinal_Builder_StartsAFreshChain():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpChainFinal", null, Incremental);
		Assert.equals("4,8", widths(result.object), "builder: a true, and the @default of the chain after the @final shows with b false");
		result.setParameter("b", true);
		Assert.equals("4,6", widths(result.object), "builder: b true hides the @default");
		result.setParameter("b", false);
		Assert.equals("4,8", widths(result.object), "builder: b false shows it again");
	}

	@Test
	public function testDefaultAfterChainBrokenByFinal_Codegen_StartsAFreshChain():Void {
		final inst:Dynamic = createMp().cpChainFinal.create();
		Assert.equals("4,8", widths(cast inst), "codegen: the @final starts a fresh chain, so the @default shows with b false although a is true");
		inst.setParameter("b", true);
		Assert.equals("4,6", widths(cast inst), "codegen: b true hides the @default");
		inst.setParameter("b", false);
		Assert.equals("4,8", widths(cast inst), "codegen: b false shows it again");
	}

	@Test
	public function testDefaultAfterChainBrokenBySwitch_Builder_StartsAFreshChain():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpChainSwitch", null, Incremental);
		Assert.equals("4,8,10", widths(result.object), "builder: a true, arm p, and the @default of the chain after the @switch");
		result.setParameter("m", "q");
		Assert.equals("4,8,12", widths(result.object), "builder: arm q, the @default still shown");
	}

	@Test
	public function testDefaultAfterChainBrokenBySwitch_Codegen_StartsAFreshChain():Void {
		final inst:Dynamic = createMp().cpChainSwitch.create();
		Assert.equals("4,8,10", widths(cast inst), "codegen: the @switch starts a fresh chain, so the @default shows with b false although a is true");
		inst.setParameter("m", "q");
		Assert.equals("4,8,12", widths(cast inst), "codegen: arm q, the @default still shown");
	}

	@Test
	public function testDefaultAfterChainBrokenByApply_Builder_StartsAFreshChain():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpChainApply", null, Incremental);
		Assert.equals("4,8", widths(result.object), "builder: a true, and the @default of the chain after the apply shows with b false");
	}

	@Test
	public function testDefaultAfterChainBrokenByApply_Codegen_StartsAFreshChain():Void {
		final inst:Dynamic = createMp().cpChainApply.create();
		Assert.equals("4,8", widths(cast inst), "codegen: the unconditional apply starts a fresh chain, so the @default shows with b false although a is true");
	}

	// ==================== bit[N] and comparisons beyond their usual param types ====================

	@Test
	public function testBitTestOnIntParam_Builder_TestsTheBit():Void {
		var result:Null<BuilderResult> = null;
		final err = errorOf(() -> result = BuilderTestBase.buildFromFile(FIXTURE, "cpBitInt", null, Incremental));
		Assert.isNull(err, 'builder: bit[N] on an int param tests that bit of its value, as codegen does; got $err');
		if (result == null) return;
		Assert.equals("6", widths(result.object), "builder: bits = 4 has bit 2, not bit 0");
		result.setParameter("bits", 1);
		Assert.equals("8", widths(result.object), "builder: bits = 1 has bit 0, not bit 2");
	}

	@Test
	public function testBitTestOnIntParam_Codegen_TestsTheBit():Void {
		final inst:Dynamic = createMp().cpBitInt.create();
		Assert.equals("6", widths(cast inst), "codegen: bits = 4 has bit 2, not bit 0");
		inst.setParameter("bits", 1);
		Assert.equals("8", widths(cast inst), "codegen: bits = 1 has bit 0, not bit 2");
	}

	@Test
	public function testBitTestOnLoopVariable_Builder_TestsTheBit():Void {
		var result:Null<BuilderResult> = null;
		final err = errorOf(() -> result = BuilderTestBase.buildFromFile(FIXTURE, "cpBitLoop", null, Incremental));
		Assert.isNull(err, 'builder: bit[N] on a loop variable tests that bit of the iteration, as codegen does; got $err');
		if (result == null) return;
		Assert.equals("10,30", bitmapXs(result.object), "builder: only the odd iterations draw");
	}

	@Test
	public function testBitTestOnLoopVariable_Codegen_TestsTheBit():Void {
		final inst:Dynamic = createMp().cpBitLoop.create();
		Assert.equals("10,30", bitmapXs(cast inst), "codegen: only the odd iterations draw");
	}

	@Test
	public function testComparisonOnFlagsParam_Builder_ComparesItsValue():Void {
		var result:Null<BuilderResult> = null;
		final err = errorOf(() -> result = BuilderTestBase.buildFromFile(FIXTURE, "cpFlagsCmp", null, Incremental));
		Assert.isNull(err, 'builder: a comparison on a flags param compares its value, as codegen does; got $err');
		if (result == null) return;
		Assert.equals("6", widths(result.object), "builder: f = 3 is >= 2");
		result.setParameter("f", 1);
		Assert.equals("8", widths(result.object), "builder: f = 1 is < 2");
	}

	@Test
	public function testComparisonOnFlagsParam_Codegen_ComparesItsValue():Void {
		final inst:Dynamic = createMp().cpFlagsCmp.create();
		Assert.equals("6", widths(cast inst), "codegen: f = 3 is >= 2");
		inst.setParameter("f", 1);
		Assert.equals("8", widths(cast inst), "codegen: f = 1 is < 2");
	}

	// ==================== A @switch arm whose pattern uses a param ====================

	@Test
	public function testSwitchArmPatternParam_Builder_ReselectsWhenItChanges():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpSwitchRef", null, Incremental);
		Assert.equals("8", widths(result.object), "builder: hp 5 <= max 10");
		result.setParameter("max", 3);
		Assert.equals("12", widths(result.object), "builder: hp 5 is no longer <= max 3, so the default arm shows");
		result.setParameter("max", 10);
		Assert.equals("8", widths(result.object), "builder: and back once max is 10 again");
	}

	@Test
	public function testSwitchArmPatternParam_Codegen_ReselectsWhenItChanges():Void {
		final inst:Dynamic = createMp().cpSwitchRef.create();
		Assert.equals("8", widths(cast inst), "codegen: hp 5 <= max 10");
		inst.setParameter("max", 3);
		Assert.equals("12", widths(cast inst), "codegen: hp 5 is no longer <= max 3, so the default arm shows");
		inst.setParameter("max", 10);
		Assert.equals("8", widths(cast inst), "codegen: and back once max is 10 again");
	}

	// ==================== A value whose apply threw, set again ====================

	@Test
	public function testFailedTemplateSwapSetAgain_Builder_IsAppliedAgain():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpSwapRetry", null, Incremental);
		Assert.equals("10", widths(result.object), "builder: cpSwapA is placed");
		Assert.notNull(errorOf(() -> result.setParameter("tmpl", "cpSwapB")), "builder: cpSwapB has no `p`, so the swap throws");
		Assert.notNull(errorOf(() -> result.setParameter("tmpl", "cpSwapB")),
			"builder: the same value set again is applied again, and throws again while the cause stands");
		Assert.equals("10", widths(result.object), "builder: cpSwapA stays in place");
	}

	@Test
	public function testFailedTemplateSwapSetAgain_Codegen_IsAppliedAgain():Void {
		final inst:Dynamic = createMp().cpSwapRetry.create();
		Assert.equals("10", widths(cast inst), "codegen: cpSwapA is placed");
		Assert.notNull(errorOf(() -> inst.setParameter("tmpl", "cpSwapB")), "codegen: cpSwapB has no `p`, so the swap throws");
		Assert.notNull(errorOf(() -> inst.setParameter("tmpl", "cpSwapB")),
			"codegen: the same value set again is applied again, and throws again while the cause stands, not skipped as unchanged");
		Assert.equals("10", widths(cast inst), "codegen: cpSwapA stays in place");
	}

	// ==================== A repeat in a flow ====================

	static function reflowAll(o:h2d.Object):Void {
		final f = Std.downcast(o, h2d.Flow);
		if (f != null) f.reflow();
		for (i in 0...o.numChildren)
			reflowAll(o.getChildAt(i));
	}

	/** x (relative to the root) of each drawn bitmap `w` wide, the flows laid out first. */
	static function xsOfWidth(root:h2d.Object, w:Int):String {
		reflowAll(root);
		return [
			for (b in BuilderTestBase.findVisibleBitmapDescendants(root))
				if (Std.int(b.tile.width) == w) Std.int(offsetToRoot(b, root).x)
		].join(",");
	}

	/** The flow lays out each item of the repeat (10 wide) between the 5-wide and 7-wide bitmaps. */
	static function checkFlowItems(root:h2d.Object, items:String, last:String, label:String):Void {
		Assert.equals(items, xsOfWidth(root, 10), '$label: the items, laid out by the flow');
		Assert.equals(last, xsOfWidth(root, 7), '$label: the element after them');
	}

	@Test
	public function testConditionalRepeatInFlow_Builder_LaysOutEachItem():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpFlowRepeatConst", null, Incremental);
		checkFlowItems(result.object, "7,19,31", "43", "builder");
		result.setParameter("open", false);
		checkFlowItems(result.object, "", "7", "builder, hidden");
		result.setParameter("open", true);
		checkFlowItems(result.object, "7,19,31", "43", "builder, shown again");
	}

	@Test
	public function testConditionalRepeatInFlow_Codegen_LaysOutEachItem():Void {
		final inst:Dynamic = createMp().cpFlowRepeatConst.create();
		checkFlowItems(cast inst, "7,19,31", "43", "codegen");
		inst.setParameter("open", false);
		checkFlowItems(cast inst, "", "7", "codegen, hidden");
		inst.setParameter("open", true);
		checkFlowItems(cast inst, "7,19,31", "43", "codegen, shown again");
	}

	@Test
	public function testConditionalRepeatInFlowShownLater_Builder_LaysOutEachItem():Void {
		final params:Map<String, Dynamic> = ["open" => false];
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpFlowRepeatConst", params, Incremental);
		checkFlowItems(result.object, "", "7", "builder, hidden at build");
		result.setParameter("open", true);
		checkFlowItems(result.object, "7,19,31", "43", "builder, first shown");
		result.setParameter("open", false);
		checkFlowItems(result.object, "", "7", "builder, hidden again");
	}

	@Test
	public function testParamCountRepeatInFlow_Builder_LaysOutEachItem():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpFlowRepeatCount", null, Incremental);
		checkFlowItems(result.object, "7,19,31", "43", "builder");
		result.setParameter("n", 2);
		checkFlowItems(result.object, "7,19", "31", "builder, n 2");
		result.setParameter("n", 4);
		checkFlowItems(result.object, "7,19,31,43", "55", "builder, n 4");
	}

	@Test
	public function testParamCountRepeatInFlow_Codegen_LaysOutEachItem():Void {
		final inst:Dynamic = createMp().cpFlowRepeatCount.create();
		checkFlowItems(cast inst, "7,19,31", "43", "codegen");
		inst.setParameter("n", 2);
		checkFlowItems(cast inst, "7,19", "31", "codegen, n 2");
		inst.setParameter("n", 4);
		checkFlowItems(cast inst, "7,19,31,43", "55", "codegen, n 4");
	}

	@Test
	public function testConditionalParamCountRepeatInFlow_Builder_RebuildsWhileHidden():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpFlowRepeatBoth", null, Incremental);
		checkFlowItems(result.object, "7,19,31", "43", "builder");
		result.setParameter("open", false);
		result.setParameter("n", 2);
		checkFlowItems(result.object, "", "7", "builder, hidden, n set");
		result.setParameter("open", true);
		checkFlowItems(result.object, "7,19", "31", "builder, shown with n 2");
		result.setParameter("n", 4);
		checkFlowItems(result.object, "7,19,31,43", "55", "builder, n 4 while shown");
	}

	@Test
	public function testConditionalParamCountRepeatInFlow_Codegen_RebuildsWhileHidden():Void {
		final inst:Dynamic = createMp().cpFlowRepeatBoth.create();
		checkFlowItems(cast inst, "7,19,31", "43", "codegen");
		inst.setParameter("open", false);
		inst.setParameter("n", 2);
		checkFlowItems(cast inst, "", "7", "codegen, hidden, n set");
		inst.setParameter("open", true);
		checkFlowItems(cast inst, "7,19", "31", "codegen, shown with n 2");
		inst.setParameter("n", 4);
		checkFlowItems(cast inst, "7,19,31,43", "55", "codegen, n 4 while shown");
	}

	@Test
	public function testRepeatFlowPropsInFlow_Builder_GoToEachItem():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpFlowRepeatProps", null, Incremental);
		Assert.equals("", xsOfWidth(result.object, 4), "builder: hidden at build");
		result.setParameter("show", true);
		Assert.equals("36,36", xsOfWidth(result.object, 4), "builder: each item right-aligned by the repeat's @flow.halign");
		Assert.equals("0", xsOfWidth(result.object, 10), "builder: the other element keeps its place");
		result.setParameter("show", false);
		result.setParameter("show", true);
		Assert.equals("36,36", xsOfWidth(result.object, 4), "builder: and again after a hide");
		final full = BuilderTestBase.buildFromFile(FIXTURE, "cpFlowRepeatProps", ["show" => true]);
		Assert.equals("36,36", xsOfWidth(full.object, 4), "full build: the same");
	}

	@Test
	public function testRepeatFlowPropsInFlow_Codegen_GoToEachItem():Void {
		final inst:Dynamic = createMp().cpFlowRepeatProps.create();
		Assert.equals("", xsOfWidth(cast inst, 4), "codegen: hidden at create");
		inst.setParameter("show", true);
		Assert.equals("36,36", xsOfWidth(cast inst, 4), "codegen: each item right-aligned by the repeat's @flow.halign");
		Assert.equals("0", xsOfWidth(cast inst, 10), "codegen: the other element keeps its place");
		inst.setParameter("show", false);
		inst.setParameter("show", true);
		Assert.equals("36,36", xsOfWidth(cast inst, 4), "codegen: and again after a hide");
	}

	@Test
	public function testRepeatInFlow_FullBuild_IsTheReference():Void {
		// A non-incremental build places the items in the flow (no tracking): what the others match
		checkFlowItems(BuilderTestBase.buildFromFile(FIXTURE, "cpFlowRepeatConst", null).object, "7,19,31", "43", "full build");
		checkFlowItems(BuilderTestBase.buildFromFile(FIXTURE, "cpFlowRepeatCount", null).object, "7,19,31", "43", "full build, count");
	}

	// ==================== A hidden element's expressions ====================

	/** Hidden, an element on `layout(cpRow, $idx)` is not placed: $idx past the layout's end throws
	 *  nothing, and shown it sits on the point $idx names then (500, 200 for 2). */
	function checkHiddenLayout(setParameter:(String, Dynamic) -> Void, root:h2d.Object, label:String):Void {
		Assert.equals("300,200", bitmapPositions(root), '$label: on point 1');
		setParameter("on", false);
		Assert.isNull(errorOf(() -> setParameter("idx", 5)), '$label: hidden, a point past the end is not looked up');
		setParameter("idx", 2);
		Assert.equals("", bitmapPositions(root), '$label: still hidden');
		Assert.isNull(errorOf(() -> setParameter("on", true)), '$label: shown on a point that exists');
		Assert.equals("500,200", bitmapPositions(root), '$label: shown, on the point set while hidden');
		setParameter("idx", 0);
		Assert.equals("100,200", bitmapPositions(root), '$label: and it follows the param again');
	}

	@Test
	public function testHiddenElementExpressions_Builder_AreNotEvaluated():Void {
		for (name in ["cpLayoutHidden", "cpLayoutHiddenNested"]) {
			final result = BuilderTestBase.buildFromFile(FIXTURE, name, null, Incremental);
			checkHiddenLayout((k, v) -> result.setParameter(k, v), result.object, 'builder $name');
		}
	}

	@Test
	public function testHiddenElementExpressions_Codegen_AreNotEvaluated():Void {
		final mp = createMp();
		final insts:Array<Dynamic> = [mp.cpLayoutHidden.create(), mp.cpLayoutHiddenNested.create()];
		for (inst in insts)
			checkHiddenLayout((k, v) -> inst.setParameter(k, v), cast inst, 'codegen ' + (Type.getClassName(Type.getClass(inst))));
	}

	/** One change hides the element and would move it past the layout's end: the move is never looked up. */
	function checkHiddenBySameChange(setParameter:(String, Dynamic) -> Void, root:h2d.Object, label:String):Void {
		Assert.equals("300,200", bitmapPositions(root), '$label: on point 1');
		Assert.isNull(errorOf(() -> setParameter("idx", 5)), '$label: the change that hides it is not evaluated on it');
		Assert.equals("", bitmapPositions(root), '$label: hidden');
		setParameter("idx", 0);
		Assert.equals("100,200", bitmapPositions(root), '$label: shown on point 0');
	}

	@Test
	public function testElementHiddenByTheSameChange_Builder_IsNotEvaluated():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpLayoutHiddenBySameParam", null, Incremental);
		checkHiddenBySameChange((k, v) -> result.setParameter(k, v), result.object, "builder");
	}

	@Test
	public function testElementHiddenByTheSameChange_Codegen_IsNotEvaluated():Void {
		final inst:Dynamic = createMp().cpLayoutHiddenBySameParam.create();
		checkHiddenBySameChange((k, v) -> inst.setParameter(k, v), cast inst, "codegen");
		// A batch that hides it and moves it past the end: the same
		final batched:Dynamic = createMp().cpLayoutHidden.create();
		batched.beginUpdate();
		batched.setParameter("on", false);
		batched.setParameter("idx", 5);
		Assert.isNull(errorOf(() -> batched.endUpdate()), "codegen batch: the element it hides is not evaluated");
		Assert.equals("", bitmapPositions(cast batched), "codegen batch: hidden");
	}

	// ==================== A template swap while the dynamicRef is hidden ====================

	@Test
	public function testTemplateSwapWhileHidden_Builder_IsDoneAtOnce():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpSwapHidden", null, Incremental);
		result.setParameter("show", false);
		result.setParameter("tpl", "cpHiddenSwapB");
		Assert.isTrue(result.getDynamicRef("panel").hasParameter("b"), "builder: getDynamicRef is the new template while hidden");
	}

	@Test
	public function testTemplateSwapWhileHidden_Codegen_IsDoneAtOnce():Void {
		final inst:Dynamic = createMp().cpSwapHidden.create();
		inst.setParameter("show", false);
		inst.setParameter("tpl", "cpHiddenSwapB");
		final ref:bh.multianim.MultiAnimBuilder.BuilderResult = inst.getDynamicRef("panel");
		Assert.isTrue(ref.hasParameter("b"), "codegen: getDynamicRef is the new template while hidden, as in the builder");
		inst.setParameter("show", true);
		Assert.equals("5", widths(cast inst), "codegen: shown, the new template is drawn");
	}

	// ==================== Spliced repeats inside a hidden spliced repeat ====================

	// ==================== A @switch arm follows every param its elements use ====================

	static function firstOf<T>(o:h2d.Object, cl:Class<T>):Null<T> {
		if (Std.isOfType(o, cl))
			return cast o;
		for (i in 0...o.numChildren) {
			final found = firstOf(o.getChildAt(i), cl);
			if (found != null)
				return found;
		}
		return null;
	}

	/** Each param below is used in the arm by one element only, where the arm's change was not
	 *  matched before: the arm is built again for it, and the element shows the new value. */
	function checkArmFollows(setParameter:(String, Dynamic) -> Void, root:h2d.Object, label:String):Void {
		setParameter("mw", 25);
		Assert.equals(25, firstOf(root, h2d.Mask).width, '$label: a mask follows its width');
		setParameter("fw", 44);
		Assert.equals(44, firstOf(root, h2d.Flow).maxWidth, '$label: a flow follows its maxWidth');
		final x0 = Std.parseInt(xsOfWidth(root, 6));
		setParameter("sw", 14);
		Assert.equals(Std.string(x0 + 4), xsOfWidth(root, 6), '$label: a spacer follows its width');
		setParameter("ox", 3);
		Assert.equals(Std.string(x0 + 7), xsOfWidth(root, 6), '$label: a @flow.offset follows');
		final font = firstOf(root, h2d.Text).font;
		setParameter("font", "m3x6");
		Assert.notEquals(font, firstOf(root, h2d.Text).font, '$label: a text follows its font');
		Assert.equals("", xsOfWidth(root, 5), '$label: precondition, the narrow one shows');
		setParameter("tw", 70);
		Assert.equals("0", xsOfWidth(root, 5), '$label: a condition inside a nested @switch follows');
	}

	@Test
	public function testArmFollowsEveryParamItsElementsUse_Builder():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpArmFollows", null, Incremental);
		checkArmFollows((k, v) -> result.setParameter(k, v), result.object, "builder");
	}

	@Test
	public function testArmFollowsEveryParamItsElementsUse_Codegen():Void {
		final inst:Dynamic = createMp().cpArmFollows.create();
		checkArmFollows((k, v) -> inst.setParameter(k, v), cast inst, "codegen");
	}

	@Test
	public function testNestedArmDependencies():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpArmDependencies", null, Incremental);
		final inst:Dynamic = createMp().cpArmDependencies.create();
		function set(key:String, value:Dynamic) {
			result.setParameter(key, value);
			inst.setParameter(key, value);
		}
		function check(expectedWidths:String, expectedXs:String) {
			for (root in [result.object, (cast inst:h2d.Object)]) {
				Assert.equals(expectedWidths, widths(root));
				Assert.equals(expectedXs, bitmapXs(root));
			}
		}

		check("10,11", "1,13");
		final built = firstOf(result.object, h2d.Bitmap);
		final generated = firstOf(cast inst, h2d.Bitmap);
		set("other", 9);
		Assert.equals(built, firstOf(result.object, h2d.Bitmap), "inactive arm must leave the active objects intact");
		Assert.equals(generated, firstOf(cast inst, h2d.Bitmap));
		set("base", 4);
		check("8,9", "1,13");
		set("dx", 5);
		check("8,9", "5,17");
		set("limit", 2);
		check("3", "0");
		set("score", 1);
		check("8,9", "5,17");
		set("mode", "off");
		check("9", "0");
	}

	// ==================== A hidden arm is built on its first show ====================

	function checkLazyArm(setParameter:(String, Dynamic) -> Void, root:h2d.Object, label:String):Void {
		Assert.equals(1, BuilderTestBase.findVisibleBitmapDescendants(root).length, '$label: the hidden arms draw nothing');
		Assert.notNull(errorOf(() -> setParameter("show", true)), '$label: shown, the arm looks its frame up then: not in the sheet');
		setParameter("show", false);
		setParameter("cell", "tile-center");
		Assert.isNull(errorOf(() -> setParameter("show", true)), '$label: shown with a frame the sheet has');
		Assert.equals(3, BuilderTestBase.findVisibleBitmapDescendants(root).length, '$label: both arms drawn');
	}

	@Test
	public function testHiddenArmIsBuiltOnItsFirstShow_Builder():Void {
		var result:Null<BuilderResult> = null;
		Assert.isNull(errorOf(() -> result = BuilderTestBase.buildFromFile(FIXTURE, "cpLazyArm", null, Incremental)),
			"builder: a hidden arm's frame is not looked up at build");
		if (result != null)
			checkLazyArm((k, v) -> result.setParameter(k, v), result.object, "builder");
	}

	@Test
	public function testHiddenArmIsBuiltOnItsFirstShow_Codegen():Void {
		var inst:Dynamic = null;
		Assert.isNull(errorOf(() -> inst = createMp().cpLazyArm.create()), "codegen: a hidden arm's frame is not looked up at create");
		if (inst != null)
			checkLazyArm((k, v) -> inst.setParameter(k, v), cast inst, "codegen");
	}

	// ==================== An extra point where the drawn element puts it ====================

	@Test
	public function testExtraPointIsWhereTheDrawnElementPutsIt_Codegen():Void {
		// (5, -12) facing r, twice the size, turned a quarter, at 100, 200: (124, 210)
		final inst:Dynamic = createMp().cpExtraPoint.create();
		final marker = Lambda.find(BuilderTestBase.findVisibleBitmapDescendants(cast inst), b -> Std.int(b.tile.width) == 5);
		Assert.notNull(marker);
		if (marker == null) return;
		final at = offsetToRoot(marker, cast inst);
		Assert.equals(124, Math.round(at.x), "codegen: the drawn #player's point, placed, scaled and turned");
		Assert.equals(210, Math.round(at.y));
	}

	// marine.anim idle: targeting -1, -12 facing l, 5, -12 facing r; the element at 100, 200
	function checkExtraPointFollowsTheArm(live:bh.multianim.LiveProgrammable, label:String):Void {
		function at():String {
			final m = live.getNamedDrawn("mark");
			return m == null ? "none" : Math.round(m.x) + "," + Math.round(m.y);
		}
		Assert.equals("105,188", at(), '$label: the arm drawn');
		// the position follows the arm drawn
		live.setParameter("dir", "l");
		Assert.equals("99,188", at(), '$label: the other arm\'s element, on the change of arm alone');
		// and is worked out again on a param it uses
		live.setParameter("dx", 1);
		Assert.equals("100,188", at(), '$label: the other arm\'s element, not the hidden one\'s');
		live.setParameter("dir", "r");
		Assert.equals("106,188", at(), '$label: and back');
		live.setParameter("dx", 0);
		Assert.equals("105,188", at(), '$label: and back');
	}

	static function drawnAt(live:bh.multianim.LiveProgrammable, name:String):String {
		final m = live.getNamedDrawn(name);
		return m == null ? "none" : Math.round(m.x) + "," + Math.round(m.y);
	}

	// A position that reads an element's extra point follows the element
	function checkExtraPointFollowsTheState(live:bh.multianim.LiveProgrammable, label:String):Void {
		Assert.equals("105,188", drawnAt(live, "mark"), label);
		Assert.equals("0,105", drawnAt(live, "markX"), label);
		live.setParameter("dir", "l");
		Assert.equals("99,188", drawnAt(live, "mark"), '$label: the point of the state the param gives the element');
		Assert.equals("0,99", drawnAt(live, "markX"), '$label: as a value too');
		live.setParameter("dir", "r");
		Assert.equals("105,188", drawnAt(live, "mark"), '$label: and back');
	}

	@Test
	public function testExtraPointFollowsTheElementsState():Void {
		checkExtraPointFollowsTheState(BuilderTestBase.buildFromFile(FIXTURE, "cpExtraPointState", null, Incremental), "builder");
		checkExtraPointFollowsTheState(cast createMp().cpExtraPointState.create(), "codegen");
	}

	function checkExtraPointFollowsThePlace(live:bh.multianim.LiveProgrammable, label:String):Void {
		Assert.equals("105,188", drawnAt(live, "mark"), label);
		live.setParameter("px", 110);
		Assert.equals("115,188", drawnAt(live, "mark"), '$label: the point where the element stands now');
		Assert.equals("0,115", drawnAt(live, "markX"), '$label: as a value too');
	}

	@Test
	public function testExtraPointFollowsTheElementsPlace():Void {
		checkExtraPointFollowsThePlace(BuilderTestBase.buildFromFile(FIXTURE, "cpExtraPointMoved", null, Incremental), "builder");
		checkExtraPointFollowsThePlace(cast createMp().cpExtraPointMoved.create(), "codegen");
	}

	function checkExtraPointThroughAnElement(live:bh.multianim.LiveProgrammable, label:String):Void {
		Assert.equals("110,176", drawnAt(live, "mark"), label);
		live.setParameter("px", 110);
		Assert.equals("120,176", drawnAt(live, "mark"), '$label: the element it reads stands on a point that moved');
	}

	@Test
	public function testExtraPointFollowsAnElementThatStandsOnAPoint():Void {
		checkExtraPointThroughAnElement(BuilderTestBase.buildFromFile(FIXTURE, "cpExtraPointChain", null, Incremental), "builder");
		checkExtraPointThroughAnElement(cast createMp().cpExtraPointChain.create(), "codegen");
	}

	@Test
	public function testExtraPointOfAnElementInAnArm():Void {
		checkExtraPointFollowsTheArm(BuilderTestBase.buildFromFile(FIXTURE, "cpExtraPointFlat", null, Incremental), "builder");
		checkExtraPointFollowsTheArm(cast createMp().cpExtraPointFlat.create(), "codegen");
	}

	@Test
	public function testExtraPointOfAnElementInAnArmThatIsAContainer():Void {
		checkExtraPointFollowsTheArm(BuilderTestBase.buildFromFile(FIXTURE, "cpExtraPointNested", null, Incremental), "builder");
		checkExtraPointFollowsTheArm(cast createMp().cpExtraPointNested.create(), "codegen");
	}

	function checkAutotileIndex(setParameter:(String, Dynamic) -> Void, root:h2d.Object, label:String):Void {
		final before = BuilderTestBase.findVisibleBitmapDescendants(root)[0].tile;
		setParameter("i", 5);
		Assert.notEquals(before, BuilderTestBase.findVisibleBitmapDescendants(root)[0].tile, '$label: the tile of the index set');
	}

	@Test
	public function testAutotileTileByParam_Builder_FollowsTheParam():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpAutotileIdx", null, Incremental);
		checkAutotileIndex((k, v) -> result.setParameter(k, v), result.object, "builder");
	}

	@Test
	public function testAutotileTileByParam_Codegen_FollowsTheParam():Void {
		final inst:Dynamic = createMp().cpAutotileIdx.create();
		checkAutotileIndex((k, v) -> inst.setParameter(k, v), cast inst, "codegen");
	}

	@Test
	public function testArmRefsReachEveryValueItsElementsUse():Void {
		// What an arm's change is matched against: every param a value of its elements uses
		final builder = BuilderTestBase.builderFromSource("
			#t autotile { format: cross tileSize: 4 demo: #fff, #000 }
			#test programmable(mode:[a, b]=a, pc:uint=4, pd:uint=0, ps:uint=10, ptw:uint=2, pwx:int=0, phw:uint=20, setw:uint=5,
					rx:uint=2, ry:uint=2, ai:uint=0, tmw:uint=40, n:uint=1, lim:uint=3) {
				@switch(mode) {
					a {
						particles {
							count: $pc
							emit: cone(dist: $pd, distRand: 0, angle: 0, angleSpread: 10)
							maxLife: 1.0
							speed: $ps
							tiles: generated(color($ptw, 2, #FFFFFF))
							forceFields: [wind($pwx, 0)]
						}
						placeholder(generated(cross($phw, 20, #FF0000)), builderParameter(\"x\")) { settings { w:int => $setw } }
						repeatable2d($x, $y, step($rx, dx: 4), step($ry, dy: 4)) { bitmap(generated(color(2, 2, #FFFFFF))): 0, 0 }
						bitmap(generated(autotile(\"t\", $ai))): 0, 0
						text(dd, \"x\", #FFFFFF, left, $tmw): 0, 0
						@switch(n) {
							<= $lim: bitmap(generated(color(2, 2, #FFFFFF))): 0, 0;
							default: bitmap(generated(color(3, 2, #FFFFFF))): 0, 0;
						}
					}
					default: bitmap(generated(color(4, 4, #FF00FF))): 0, 0;
				}
			}
		");
		final node = @:privateAccess builder.multiParserResult.nodes.get("test");
		var arm:Null<bh.multianim.MultiAnimParser.SwitchArm> = null;
		for (child in node.children)
			switch child.type {
				case SWITCH(_, arms): arm = arms[0];
				default:
			}
		final refs:Array<String> = [];
		bh.multianim.ParamRefs.raw.subtree(arm.children, refs);
		for (p in ["pc", "pd", "ps", "ptw", "pwx", "phw", "setw", "rx", "ry", "ai", "tmw", "n", "lim"])
			Assert.isTrue(refs.indexOf(p) >= 0, 'the arm\'s change is matched against $$$p');
	}

	static function nestedFlowLayout(root:h2d.Object):String {
		return 'w10:' + xsOfWidth(root, 10) + ' w6:' + xsOfWidth(root, 6) + ' w7:' + xsOfWidth(root, 7);
	}

	@Test
	public function testNestedSplicesChangedWhileTheOuterIsHidden_Codegen_AsTheBuilder():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpFlowNested", null, Incremental);
		final inst:Dynamic = createMp().cpFlowNested.create();
		Assert.equals(nestedFlowLayout(result.object), nestedFlowLayout(cast inst), "as built");
		function step(k:String, v:Dynamic, label:String):Void {
			result.setParameter(k, v);
			inst.setParameter(k, v);
			Assert.equals(nestedFlowLayout(result.object), nestedFlowLayout(cast inst), 'codegen as the builder: $label');
		}
		step("a", false, "the outer repeat hidden");
		Assert.equals("w10: w6: w7:0", nestedFlowLayout(cast inst), "codegen: hidden, only the element after it shows");
		step("b", true, "an inner conditional repeat shown while the outer is hidden");
		Assert.equals("w10: w6: w7:0", nestedFlowLayout(cast inst), "codegen: still nothing of the outer repeat shows");
		step("n", 3, "an inner count changed while the outer is hidden");
		step("a", true, "the outer repeat shown again");
		Assert.equals(4, xsOfWidth(cast inst, 10).split(",").length, "codegen: two of the conditional inner's per outer item");
		Assert.equals(6, xsOfWidth(cast inst, 6).split(",").length, "codegen: three of the counted inner's per outer item");
	}

	// ==================== A @final in a @switch arm not shown at build ====================

	@Test
	public function testFinalInSwitchArmShownLater_Builder_FollowsItsParam():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpSwitchArmFinal", null, Incremental);
		result.setParameter("mode", "b");
		Assert.equals("10", widths(result.object), "builder: arm b draws $W = 2 * 5");
		result.setParameter("x", 7);
		Assert.equals("14", widths(result.object), "builder: arm b follows $x through its @final");
	}

	@Test
	public function testFinalInSwitchArmShownLater_Codegen_FollowsItsParam():Void {
		final inst:Dynamic = createMp().cpSwitchArmFinal.create();
		inst.setParameter("mode", "b");
		Assert.equals("10", widths(cast inst), "codegen: arm b draws $W = 2 * 5");
		inst.setParameter("x", 7);
		Assert.equals("14", widths(cast inst), "codegen: arm b follows $x through its @final");
	}

	@Test
	public function testFailedTemplateSwapInABatchSetAgain_Builder_IsAppliedAgain():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpSwapRetry", null, Incremental);
		result.beginUpdate();
		result.setParameter("tmpl", "cpSwapB");
		Assert.notNull(errorOf(() -> result.endUpdate()), "builder: the batch's swap throws");
		Assert.notNull(errorOf(() -> result.setParameter("tmpl", "cpSwapB")),
			"builder: the same value set again after the batch is applied again");
		Assert.equals("10", widths(result.object), "builder: cpSwapA stays in place");
	}

	@Test
	public function testFailedTemplateSwapInABatchSetAgain_Codegen_IsAppliedAgain():Void {
		final inst:Dynamic = createMp().cpSwapRetry.create();
		inst.beginUpdate();
		inst.setParameter("tmpl", "cpSwapB");
		Assert.notNull(errorOf(() -> inst.endUpdate()), "codegen: the batch's swap throws");
		Assert.notNull(errorOf(() -> inst.setParameter("tmpl", "cpSwapB")),
			"codegen: the same value set again after the batch is applied again, not skipped as unchanged");
		Assert.equals("10", widths(cast inst), "codegen: cpSwapA stays in place");
	}

	// ==================== Loop variables in subtrees codegen hands to the builder ====================

	@Test
	public function testTileGroupInStaticRepeat_Builder_SeesTheLoopVariable():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpTgRepeat", null);
		Assert.equals("0,3", tileGroupXMins(result.object), "builder: copy i bakes its bitmap at i * 3");
	}

	@Test
	public function testTileGroupInStaticRepeat_Codegen_SeesTheLoopVariable():Void {
		var inst:Dynamic = null;
		final err = errorOf(() -> inst = createMp().cpTgRepeat.create());
		Assert.isNull(err, 'codegen: a tileGroup in an unrolled repeat must see the loop variable; got $err');
		if (inst == null) return;
		Assert.equals("0,3", tileGroupXMins(cast inst), "codegen: copy i bakes its bitmap at i * 3");
	}

	@Test
	public function testParticlesInStaticRepeat_Builder_SeeTheLoopVariable():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpParticlesRepeat", null);
		Assert.equals("3,4", particleCounts(result.object), "builder: copy i has i + 3 particles");
	}

	@Test
	public function testParticlesInStaticRepeat_Codegen_SeeTheLoopVariable():Void {
		var inst:Dynamic = null;
		final err = errorOf(() -> inst = createMp().cpParticlesRepeat.create());
		Assert.isNull(err, 'codegen: particles in an unrolled repeat must see the loop variable; got $err');
		if (inst == null) return;
		Assert.equals("3,4", particleCounts(cast inst), "codegen: copy i has i + 3 particles");
	}

	// ==================== A @final inside a param-dependent repeat body ====================

	@Test
	public function testFinalInParamRepeatBody_Builder_TakesEachIterationsLoopVariable():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpFinalInParamRepeat", null, Incremental);
		Assert.equals("4,5", widths(result.object), "builder: W = 4 + i for each of the n = 2 iterations");
		result.setParameter("n", 3);
		Assert.equals("4,5,6", widths(result.object), "builder: a third iteration with W = 6");
	}

	@Test
	public function testFinalInParamRepeatBody_Codegen_TakesEachIterationsLoopVariable():Void {
		var inst:Dynamic = null;
		final err = errorOf(() -> inst = createMp().cpFinalInParamRepeat.create());
		Assert.isNull(err, 'codegen: a @final in a param-dependent repeat body must build; got $err');
		if (inst == null) return;
		Assert.equals("4,5", widths(cast inst), "codegen: W = 4 + i for each of the n = 2 iterations");
		inst.setParameter("n", 3);
		Assert.equals("4,5,6", widths(cast inst), "codegen: a third iteration with W = 6");
	}

	// ==================== A param forwarded into several dynamicRefs ====================

	@Test
	public function testParamForwardedIntoTwoDynamicRefs_Builder_FiresTheRebuildListenersOnce():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpFwdTwice", null, Incremental);
		var fired = 0;
		result.addRebuildListener(() -> fired++);
		result.setParameter("v", 6);
		Assert.equals("6,6", widths(result.object), "precondition: both children follow $v");
		Assert.equals(1, fired, "builder: one setParameter, one rebuild of the host");
	}

	@Test
	public function testParamForwardedIntoTwoDynamicRefs_Codegen_FiresTheRebuildListenersOnce():Void {
		final inst:Dynamic = createMp().cpFwdTwice.create();
		var fired = 0;
		inst.addRebuildListener(() -> fired++);
		inst.setParameter("v", 6);
		Assert.equals("6,6", widths(cast inst), "precondition: both children follow $v");
		Assert.equals(1, fired, "codegen: one setParameter, one rebuild of the instance, as in the builder; not once more per child it forwards into");
		fired = 0;
		inst.beginUpdate();
		inst.setParameter("v", 8);
		inst.endUpdate();
		Assert.equals(1, fired, "codegen: one batch, one rebuild of the instance");
		fired = 0;
		(inst.getDynamicRef("c1") : BuilderResult).setParameter("v", 9);
		Assert.equals(1, fired, "codegen: a child's own setParameter still reaches the instance's listeners");
	}

	// ==================== An apply whose value uses a param ====================

	/** The parent of the bitmap `width` wide under `root`. */
	static function parentOfWidth(root:h2d.Object, width:Int):Null<h2d.Object> {
		for (b in BuilderTestBase.findVisibleBitmapDescendants(root))
			if (Std.int(b.tile.width) == width)
				return b.parent;
		return null;
	}

	@Test
	public function testValueDependentApply_Builder_UnrelatedParamLeavesTheParent():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpApplyValueGate", null, Incremental);
		final point = parentOfWidth(result.object, 10);
		Assert.notNull(point);
		if (point == null) return;
		Assert.floatEquals(0.5, point.alpha, 0.001, "precondition: the apply's alpha $a");
		point.alpha = 0.3;
		result.setParameter("other", 6);
		Assert.floatEquals(0.3, point.alpha, 0.001, "builder: a param the apply does not use leaves the alpha the game set");
		result.setParameter("a", 0.8);
		Assert.floatEquals(0.8, point.alpha, 0.001, "builder: a change of $a applies it");
	}

	@Test
	public function testValueDependentApply_Codegen_UnrelatedParamLeavesTheParent():Void {
		final inst:Dynamic = createMp().cpApplyValueGate.create();
		final point = parentOfWidth(cast inst, 10);
		Assert.notNull(point);
		if (point == null) return;
		Assert.floatEquals(0.5, point.alpha, 0.001, "precondition: the apply's alpha $a");
		point.alpha = 0.3;
		inst.setParameter("other", 6);
		Assert.floatEquals(0.3, point.alpha, 0.001, "codegen: a param the apply does not use leaves the alpha the game set, as in the builder");
		inst.setParameter("a", 0.8);
		Assert.floatEquals(0.8, point.alpha, 0.001, "codegen: a change of $a applies it");
		point.alpha = 0.3;
		inst.beginUpdate();
		inst.setParameter("other", 8);
		inst.endUpdate();
		Assert.floatEquals(0.3, point.alpha, 0.001, "codegen: nor does a batch of it");
	}

	@Test
	public function testValueDependentUnconditionalApply_Builder_UnrelatedParamLeavesTheParent():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpApplyValueUncond", null, Incremental);
		final point = parentOfWidth(result.object, 10);
		Assert.notNull(point);
		if (point == null) return;
		Assert.floatEquals(0.5, point.alpha, 0.001, "precondition: the apply's alpha $a");
		point.alpha = 0.3;
		result.setParameter("other", 6);
		Assert.floatEquals(0.3, point.alpha, 0.001, "builder: a param the apply does not use leaves the alpha the game set");
		result.setParameter("a", 0.8);
		Assert.floatEquals(0.8, point.alpha, 0.001, "builder: a change of $a applies it");
	}

	@Test
	public function testValueDependentUnconditionalApply_Codegen_UnrelatedParamLeavesTheParent():Void {
		final inst:Dynamic = createMp().cpApplyValueUncond.create();
		final point = parentOfWidth(cast inst, 10);
		Assert.notNull(point);
		if (point == null) return;
		Assert.floatEquals(0.5, point.alpha, 0.001, "precondition: the apply's alpha $a");
		point.alpha = 0.3;
		inst.setParameter("other", 6);
		Assert.floatEquals(0.3, point.alpha, 0.001, "codegen: a param the apply does not use leaves the alpha the game set");
		inst.setParameter("a", 0.8);
		Assert.floatEquals(0.8, point.alpha, 0.001, "codegen: a change of $a applies it");
	}

	// ==================== Arithmetic where a string is wanted ====================

	/** The text of each h2d.Text under `root`, in scene-graph order. */
	static function texts(root:h2d.Object):String {
		return [for (t in BuilderTestBase.findAllTextDescendants(root)) t.text].join(",");
	}

	/** The value of `key` in the metadata of the first interactive of `live`, as text. */
	static function metadataText(live:bh.multianim.LiveProgrammable, key:String):String {
		final hits = live.getInteractives();
		if (hits.length == 0) return "no interactive";
		return switch hits[0].multiAnimType {
			case MAInteractive(_, _, _, metadata):
				if (metadata == null) "no metadata" else switch metadata.get(key) {
					case RSVString(s): s;
					case other: "not a string: " + Std.string(other);
				}
			default: "not an interactive";
		};
	}

	@Test
	public function testArithmeticInAStringContext_CodegenGivesTheBuildersInteger():Void {
		final built = BuilderTestBase.buildFromFile(FIXTURE, "cpStringArith", null, Incremental);
		final inst:Dynamic = createMp().cpStringArith.create();
		Assert.equals("2", metadataText(built, "half"), "builder: 5 / 2 where a string is wanted is the integer 2");
		Assert.equals("4", metadataText(built, "twice"), "builder: 2.5 * 2 there is 4, the operand truncated first");
		for (key in ["half", "twice", "rest", "less"])
			Assert.equals(metadataText(built, key), metadataText(cast inst, key), 'codegen: "$key" reads as in the builder');
	}

	/** The same in a text's content, where a number written out is kept as text ("2"). The builder
	 *  side of test/examples/152-codegenCompileErrors/hosts/CgStringArithHost.hx, which checks
	 *  that codegen compiles the same programmable. */
	@Test
	public function testArithmeticInATextWithAWrittenNumber_Builder_IsAnInteger():Void {
		final built = BuilderTestBase.buildFromFile("test/examples/152-codegenCompileErrors/cg-string-arith.manim", "stringArith", null, Incremental);
		Assert.equals("10,2,4,2,2,2.5,6", texts(built.object), "builder: 5 * 2, 5 / 2, 5 - 1, 5 % 3 and 5 div 2, then (5 / 2) and (5 + 1) as numbers");
	}

	@Test
	public function testArithmeticInATextWithAWrittenNumber_Codegen_IsTheBuildersInteger():Void {
		final inst:Dynamic = createMp().stringArith.create();
		Assert.equals("10,2,4,2,2,2.5,6", texts(cast inst), "codegen: as the builder");
		inst.setParameter("a", 9);
		Assert.equals("18,4,8,0,4,4.5,10", texts(cast inst), "codegen: and when $a changes");
	}

	// ==================== A repeat over an array parameter ====================

	@Test
	public function testArrayRepeat_Builder_IsBuiltAgainWhenTheArrayIsSet():Void {
		final built = BuilderTestBase.buildFromFile(FIXTURE, "cpArrayRepeat", null, Incremental);
		Assert.equals("one,two,three", texts(built.object), "builder: one text an item");
		built.setParameter("items", ["a", "b"]);
		Assert.equals("a,b", texts(built.object), "builder: fewer items, other values");
		built.setParameter("items", ["x", "y", "z", "w"]);
		Assert.equals("x,y,z,w", texts(built.object), "builder: more items");
	}

	@Test
	public function testArrayRepeat_Codegen_IsBuiltAgainWhenTheArrayIsSet():Void {
		final inst:Dynamic = createMp().cpArrayRepeat.create(["one", "two", "three"]);
		Assert.equals("one,two,three", texts(cast inst), "codegen: one text an item");
		inst.setParameter("items", ["a", "b"]);
		Assert.equals("a,b", texts(cast inst), "codegen: fewer items, other values, as the builder builds them again");
		inst.setItems(["x", "y", "z", "w"]);
		Assert.equals("x,y,z,w", texts(cast inst), "codegen: more items, through the typed setter");
	}

	// ==================== A parameter only the body of a param-count repeat uses ====================

	// The body is built as a whole, so a param only it uses builds the repeat again (it was refused)

	@Test
	public function testBodyOnlyTextParamInAParamCountRepeat_Builder_IsBuiltAgain():Void {
		final built = BuilderTestBase.buildFromFile(FIXTURE, "cpRepeatBodyText", null, Incremental);
		final err = errorOf(() -> built.setParameter("label", "b"));
		Assert.isNull(err, 'builder: setting $$label builds the repeat again: $err');
		Assert.equals("b,b", texts(built.object), "builder: every iteration's text follows $label");
	}

	@Test
	public function testBodyOnlyTextParamInAParamCountRepeat_Codegen_IsBuiltAgain():Void {
		final inst:Dynamic = createMp().cpRepeatBodyText.create();
		final err = errorOf(() -> inst.setParameter("label", "b"));
		Assert.isNull(err, 'codegen: setting $$label builds the repeat again, as in the builder: $err');
		Assert.equals("b,b", texts(cast inst), "codegen: every iteration's text follows $label");
	}

	@Test
	public function testBodyOnlyTileParamInAParamCountRepeat_Builder_IsBuiltAgain():Void {
		final built = BuilderTestBase.buildFromFile(FIXTURE, "cpRepeatBodyTile", null, Incremental);
		final err = errorOf(() -> built.setParameter("w", 7));
		Assert.isNull(err, 'builder: setting $$w, a tile\'s size in the body, builds the repeat again: $err');
		Assert.equals("7,7", widths(built.object), "builder: every tile follows $w");
	}

	@Test
	public function testBodyOnlyTileParamInAParamCountRepeat_Codegen_IsBuiltAgain():Void {
		final inst:Dynamic = createMp().cpRepeatBodyTile.create();
		final err = errorOf(() -> inst.setParameter("w", 7));
		Assert.isNull(err, 'codegen: setting $$w builds the repeat again, as in the builder: $err');
		Assert.equals("7,7", widths(cast inst), "codegen: every tile follows $w");
	}

	// ==================== A constant repeat with a conditional on a parameter in its body ====================

	@Test
	public function testConstantRepeatWithAGate_Builder_BodyFollowsEveryParamItUses():Void {
		final built = BuilderTestBase.buildFromFile(FIXTURE, "cpRepeatGate", null, Incremental);
		Assert.equals("3", widths(built.object), "builder: one item shown, 3 wide");
		Assert.isNull(errorOf(() -> built.setParameter("w", 7)), "builder: $w can be set");
		Assert.equals("7", widths(built.object), "builder: the body follows $w");
	}

	@Test
	public function testConstantRepeat2dWithAGate_Builder_BodyFollowsEveryParamItUses():Void {
		final built = BuilderTestBase.buildFromFile(FIXTURE, "cpRepeat2dGate", null, Incremental);
		Assert.equals("3,3", widths(built.object), "builder: one column of two shown, 3 wide");
		final err = errorOf(() -> built.setParameter("w", 7));
		Assert.isNull(err, 'builder: $$w can be set, as in a repeat of one dimension; got $err');
		Assert.equals("7,7", widths(built.object), "builder: the body follows $w, as in a repeat of one dimension");
	}

	@Test
	public function testConstantRepeatWithAGate_Codegen_BodyFollowsEveryParamItUses():Void {
		final one:Dynamic = createMp().cpRepeatGate.create();
		one.setParameter("w", 7);
		Assert.equals("7", widths(cast one), "codegen: the body follows $w");
		final two:Dynamic = createMp().cpRepeat2dGate.create();
		two.setParameter("w", 7);
		Assert.equals("7,7", widths(cast two), "codegen: and in two dimensions");
	}

	// ==================== An aligned layout point inside a repeat with step offsets ====================

	@Test
	public function testAlignedLayoutPointInAStepRepeat_CodegenPlacesEachItemAsTheBuilderDoes():Void {
		final s2d = bh.test.VisualTestBase.appInstance.s2d;
		final builder = BuilderTestBase.builderFromFile(FIXTURE);
		final built = builder.buildWithParameters("cpAlignedInStep", new Map(), {scene: s2d}, null, true);
		// A codegen instance takes its aligned positions when it is added to a scene
		final inst:h2d.Object = cast createMp().cpAlignedInStep.create();
		s2d.addChild(inst);
		final builderXs = bitmapXs(built.object);
		final codegenXs = bitmapXs(inst);
		inst.remove();
		final right = Std.int(s2d.width) - 40;
		Assert.equals([right, right + 20, right + 40].join(","), builderXs, "builder: 40 in from the right edge, each item 20 further");
		Assert.equals(builderXs, codegenXs, "codegen: each item keeps its step offset from the aligned point");
	}

	// ==================== The body of a repeat over a sheet's frames ====================

	/** Every frame's bitmap moves with $gap and hides with $show. */
	function checkTilesBodyFollows(setParameter:(String, Dynamic) -> Void, root:h2d.Object, label:String):Void {
		final before = [for (s in bitmapXs(root).split(",")) Std.parseInt(s)];
		Assert.isTrue(before.length > 1, '$label: one bitmap per frame (got ' + before.length + ')');
		setParameter("gap", 20);
		Assert.equals([for (x in before) x + 16].join(","), bitmapXs(root), '$label: every frame follows $$gap');
		setParameter("show", false);
		Assert.equals(0, BuilderTestBase.findVisibleBitmapDescendants(root).length, '$label: every frame hides with $$show');
	}

	@Test
	public function testTilesRepeatBody_Builder_FollowsItsParams():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpTilesBody", null, Incremental);
		checkTilesBodyFollows(result.setParameter, result.object, "builder");
	}

	@Test
	public function testTilesRepeatBody_Codegen_FollowsItsParams():Void {
		final inst:Dynamic = createMp().cpTilesBody.create();
		checkTilesBodyFollows((k, v) -> inst.setParameter(k, v), cast inst, "codegen");
	}

	// ==================== An int argument to a ref ====================

	function checkIntArgumentTruncated(setParameter:(String, Dynamic) -> Void, root:h2d.Object, label:String):Void {
		Assert.equals("4,4", widths(root), '$label: 5 / 2 * 2 is 4 for an int, at build');
		setParameter("a", 7);
		Assert.equals("6,6", widths(root), '$label: 7 / 2 * 2 is 6 for an int, forwarded');
	}

	@Test
	public function testIntRefArgument_Builder_TruncatesAtEachOperation():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, "cpIntFwd", null, Incremental);
		checkIntArgumentTruncated(result.setParameter, result.object, "builder");
	}

	@Test
	public function testIntRefArgument_Codegen_TruncatesAtEachOperation():Void {
		final inst:Dynamic = createMp().cpIntFwd.create();
		checkIntArgumentTruncated((k, v) -> inst.setParameter(k, v), cast inst, "codegen");
	}

	// ==================== Unnamed dynamicRefs in a repeat, bound ====================

	function checkEachButtonDrivesItsOwnChild(source:bh.ui.UIInteractiveSource, label:String):Void {
		final screen = new bh.test.UITestHarness.UITestScreen();
		screen.addInteractives(source);
		final helper = new bh.ui.UIRichInteractiveHelper(screen);
		helper.register(source);
		for (id in ["0", "1"]) {
			final owner = helper.getSource(id);
			Assert.notNull(owner, '$label: button $id is bound');
			Assert.isFalse(owner == source, '$label: button $id is driven through its own child');
		}
		Assert.isNull(errorOf(() -> helper.handleEvent(UIInteractiveEvent(UIEntering(), "1", null, bh.ui.controllers.UIController.Pointer.mouse))), '$label: hovering a button sets its child\'s status');
	}

	@Test
	public function testUnnamedRefsInARepeat_Builder_EachButtonDrivesItsOwnChild():Void {
		checkEachButtonDrivesItsOwnChild(BuilderTestBase.buildFromFile(FIXTURE, "cpBindHost", null, Incremental), "builder");
	}

	@Test
	public function testUnnamedRefsInARepeat_Codegen_EachButtonDrivesItsOwnChild():Void {
		checkEachButtonDrivesItsOwnChild(cast createMp().cpBindHost.create(), "codegen");
	}

	/** A bitmap's body draws its child bitmap, and its apply acts on the bitmap. */
	static function checkBitmapBodyIsBuilt(root:h2d.Object, setDim:Bool -> Void, label:String):Void {
		Assert.equals("4,10", widths(root), label + ": the bitmap and the child bitmap in its body are drawn");
		final outer = Lambda.find(BuilderTestBase.findVisibleBitmapDescendants(root), b -> Std.int(b.tile.width) == 10);
		setDim(true);
		Assert.equals(0.5, outer == null ? -1.0 : outer.alpha, label + ": the apply in the bitmap's body sets its alpha");
		setDim(false);
		Assert.equals(1.0, outer == null ? -1.0 : outer.alpha, label + ": and reverts it");
	}

	@Test
	public function testElementsInABitmapBody_Builder_AreBuilt():Void {
		final r = BuilderTestBase.buildFromFile(FIXTURE, "cpBitmapChildren", null, Incremental);
		checkBitmapBodyIsBuilt(r.object, v -> r.setParameter("dim", v), "builder");
	}

	@Test
	public function testElementsInABitmapBody_Codegen_AreBuilt():Void {
		final inst:Dynamic = createMp().cpBitmapChildren.create();
		checkBitmapBodyIsBuilt(cast inst, v -> inst.setParameter("dim", v), "codegen");
	}

	// ==================== A slot's hidden element when its @switch arm is built again ====================

	static function checkSlotHiddenThenArmBuiltAgain(live:bh.multianim.LiveProgrammable, setParameter:(String, Dynamic) -> Void,
			getSlot:String -> bh.multianim.MultiAnimBuilder.SlotHandle, getDynamicRef:String -> BuilderResult, label:String):Void {
		Assert.equals(1, live.getInteractives().length, label + ": precondition: the slot's interactive");
		getSlot("s").setParameter("p", false);
		Assert.isNull(errorOf(() -> setParameter("k", "b")), label + ": the arm goes");
		final err = errorOf(() -> setParameter("k", "a"));
		Assert.isNull(err, label + ": the arm built again registers its slot's dynamicRef and interactive once; got " + err);
		Assert.equals(1, live.getInteractives().length, label + ": the new slot's interactive, none of the old arm's");
		Assert.equals(1, live.getDynamicRefResults().length, label + ": the new slot's dynamicRef, not the old arm's too");
		var ref:Null<BuilderResult> = null;
		Assert.isNull(errorOf(() -> ref = getDynamicRef("d")), label + ": #d is one dynamicRef");
		Assert.isTrue(ref != null && bh.multianim.LiveProgrammable.LiveProgrammableTools.isDrawnUnder(ref.object, live.getRoot()), label + ": #d is the one drawn now");
	}

	@Test
	public function testSlotHiddenElementWhenItsArmIsBuiltAgain_Builder_GoesWithTheOldArm():Void {
		final r = BuilderTestBase.buildFromFile(FIXTURE, "cpSlotLeak", null, Incremental);
		checkSlotHiddenThenArmBuiltAgain(r, r.setParameter, n -> r.getSlot(n), n -> r.getDynamicRef(n), "builder");
	}

	@Test
	public function testSlotHiddenElementWhenItsArmIsBuiltAgain_Codegen_GoesWithTheOldArm():Void {
		final inst:Dynamic = createMp().cpSlotLeak.create();
		checkSlotHiddenThenArmBuiltAgain(cast inst, (k, v) -> inst.setParameter(k, v), n -> inst.getSlot(n, null, null), n -> inst.getDynamicRef(n),
			"codegen");
	}

	// ==================== == and != with arithmetic ====================

	@Test
	public function testEqualityWithArithmetic_Builder_ComparesTheNumbers():Void {
		final r = BuilderTestBase.buildFromFile(FIXTURE, "cpEqArith", null, Incremental);
		Assert.equals("7,9,13", widths(r.object), "builder: 1 + 1 == 2, 1.5 * 2 == 3, and 1 + 1 != 2 is false");
		r.setParameter("n", 3);
		Assert.equals("3,9,11", widths(r.object), "builder: 1 + 1 == 3 is false, != true");
	}

	@Test
	public function testEqualityWithArithmetic_Codegen_ComparesTheNumbers():Void {
		final inst:Dynamic = createMp().cpEqArith.create();
		Assert.equals("7,9,13", widths(cast inst), "codegen: 1 + 1 == 2, 1.5 * 2 == 3, and 1 + 1 != 2 is false");
		inst.setParameter("n", 3);
		Assert.equals("3,9,11", widths(cast inst), "codegen: 1 + 1 == 3 is false, != true");
	}

	// ==================== A dynamicRef argument the child was given directly ====================

	static function checkChildValueKept(setParameter:(String, Dynamic) -> Void, getDynamicRef:String -> BuilderResult, label:String):Void {
		final c = getDynamicRef("c");
		final d = getDynamicRef("d");
		Assert.equals("1,6", widths(c.object), label + ": precondition: a = 0, b = 5");
		c.setParameter("b", 7);
		d.setParameter("b", 7);
		setParameter("x", 1);
		Assert.equals("2,8", widths(c.object), label + ": x reaches a; b, a literal, keeps the 7 set on the child");
		Assert.equals("2,8", widths(d.object), label + ": x reaches a; b, from y that did not change, keeps the 7");
		setParameter("y", 3);
		Assert.equals("2,4", widths(d.object), label + ": y changing sends b again");
	}

	@Test
	public function testDynamicRefArgument_Builder_SentOnlyWhenItsParamChanges():Void {
		final r = BuilderTestBase.buildFromFile(FIXTURE, "cpFwdKeep", null, Incremental);
		checkChildValueKept(r.setParameter, n -> r.getDynamicRef(n), "builder");
	}

	@Test
	public function testDynamicRefArgument_Codegen_SentOnlyWhenItsParamChanges():Void {
		final inst:Dynamic = createMp().cpFwdKeep.create();
		checkChildValueKept((k, v) -> inst.setParameter(k, v), n -> inst.getDynamicRef(n), "codegen");
	}

	// ==================== A spacer in a flow, hidden and shown ====================

	static function findFlow(root:h2d.Object):Null<h2d.Flow> {
		final f = Std.downcast(root, h2d.Flow);
		if (f != null) return f;
		for (i in 0...root.numChildren) {
			final found = findFlow(root.getChildAt(i));
			if (found != null) return found;
		}
		return null;
	}

	static function checkSpacerKeepsItsSize(root:h2d.Object, setOn:Bool -> Void, label:String):Void {
		final flow = findFlow(root);
		final bmp = Lambda.find(BuilderTestBase.findVisibleBitmapDescendants(root), b -> Std.int(b.tile.width) == 4);
		Assert.notNull(flow, label + ": the flow");
		Assert.notNull(bmp, label + ": the bitmap");
		if (flow == null || bmp == null) return;
		flow.reflow();
		Assert.floatEquals(10, bmp.x, label + ": precondition: after the 10 wide spacer");
		setOn(false);
		flow.reflow();
		Assert.floatEquals(0, bmp.x, label + ": the spacer hidden");
		setOn(true);
		flow.reflow();
		Assert.floatEquals(10, bmp.x, label + ": the spacer shown again is 10 wide");
	}

	@Test
	public function testSpacerHiddenAndShown_Builder_KeepsItsSize():Void {
		final r = BuilderTestBase.buildFromFile(FIXTURE, "cpSpacerShow", null, Incremental);
		checkSpacerKeepsItsSize(r.object, v -> r.setParameter("on", v), "builder");
	}

	@Test
	public function testSpacerHiddenAndShown_Codegen_KeepsItsSize():Void {
		final inst:Dynamic = createMp().cpSpacerShow.create();
		checkSpacerKeepsItsSize(cast inst, v -> inst.setParameter("on", v), "codegen");
	}

	// ==================== autoFit when the text changes ====================

	static function checkAutoFitFollowsTheText(root:h2d.Object, setLabel:String -> Void, label:String):Void {
		final texts = BuilderTestBase.findAllTextDescendants(root);
		Assert.equals(1, texts.length, label + ": the text");
		if (texts.length != 1) return;
		final t = texts[0];
		final primary = t.font;
		setLabel("A VERY LONG NAME INDEED");
		Assert.notEquals(primary, t.font, label + ": too wide for the primary font, the fallback");
		setLabel("Hi");
		Assert.equals(primary, t.font, label + ": short again, the primary font");
	}

	@Test
	public function testAutoFitWhenTheTextChanges_Builder_PicksTheFontAgain():Void {
		for (name in ["cpAutoFitText", "cpAutoFitRich"]) {
			final r = BuilderTestBase.buildFromFile(FIXTURE, name, null, Incremental);
			checkAutoFitFollowsTheText(r.object, v -> r.setParameter("label", v), "builder " + name);
		}
	}

	@Test
	public function testAutoFitWhenTheTextChanges_Codegen_PicksTheFontAgain():Void {
		final text:Dynamic = createMp().cpAutoFitText.create();
		checkAutoFitFollowsTheText(cast text, v -> text.setParameter("label", v), "codegen text");
		final rich:Dynamic = createMp().cpAutoFitRich.create();
		checkAutoFitFollowsTheText(cast rich, v -> rich.setParameter("label", v), "codegen richText");
	}

	@Test
	public function testAutoFitToTheGridWidth_Builder():Void {
		final r = BuilderTestBase.buildFromFile(FIXTURE, "cpAutoFitGrid", null, Incremental);
		checkAutoFitFollowsTheText(r.object, v -> r.setParameter("label", v), "builder grid");
	}

	@Test
	public function testAutoFitToTheGridWidth_Codegen():Void {
		// CG-28: codegen passed no width for `maxWidth: grid`, so the first fallback always won
		final inst:Dynamic = createMp().cpAutoFitGrid.create();
		checkAutoFitFollowsTheText(cast inst, v -> inst.setParameter("label", v), "codegen grid");
	}

	/** Made at scale 3 (a width of 120 / 3 = 40, too narrow for the primary font), then scale 1. */
	static function checkAutoFitFollowsTheScale(root:h2d.Object, setScale:Float -> Void, label:String):Void {
		final texts = BuilderTestBase.findAllTextDescendants(root);
		Assert.equals(1, texts.length, label + ": the text");
		if (texts.length != 1) return;
		final t = texts[0];
		Assert.floatEquals(40, t.maxWidth ?? -1, 0.001, label + ": the width over the scale");
		final fallback = t.font;
		setScale(1.0);
		Assert.floatEquals(120, t.maxWidth ?? -1, 0.001, label + ": the width over the new scale");
		Assert.notEquals(fallback, t.font, label + ": 120 wide, the primary font fits");
		setScale(3.0);
		Assert.equals(fallback, t.font, label + ": 40 wide again, the fallback");
	}

	@Test
	public function testAutoFitWithAParamScale_Builder():Void {
		final r = BuilderTestBase.buildFromFile(FIXTURE, "cpAutoFitScaled", ["s" => 3.0], Incremental);
		checkAutoFitFollowsTheScale(r.object, v -> r.setParameter("s", v), "builder");
	}

	@Test
	public function testAutoFitWithAParamScale_Codegen():Void {
		// CG-28: codegen fitted to the width over a scale of 1, whatever $s was
		final inst:Dynamic = createMp().cpAutoFitScaled.create("Hello world", 3.0);
		checkAutoFitFollowsTheScale(cast inst, v -> inst.setParameter("s", v), "codegen");
	}

	// ==================== Dashed names (CG-36) ====================

	@Test
	public function testDashedNamesCompileWithUnderscores_Codegen():Void {
		// get_health-bar was no Haxe name: the class did not compile. Typed calls, checked when compiled.
		final inst = createMp().cpDashedNames.create();
		Assert.notNull(inst.get_health_bar(), "a dashed #name: get_health_bar");
		Assert.notNull(inst.get_cell_x(1), "an indexed dashed #name: get_cell_x(index)");
		Assert.notNull(inst.getSlot_my_slot(), "a dashed slot: getSlot_my_slot");
		Assert.notNull(inst.getSlot("my-slot"), "looked up by string, the name as written");
		Assert.notNull(inst.getDynamicRef("ref-site"), "a dynamicRef site by its written name");
		inst.setParameter("n", 4);
		Assert.equals(4, inst.getDynamicRef("ref-site").getParameterValues().get("v"), "the dashed target follows the parameter");
	}

	@Test
	public function testDashedNames_Builder():Void {
		final r = BuilderTestBase.buildFromFile(FIXTURE, "cpDashedNames", null, Incremental);
		Assert.notNull(r.getNamedDrawn("health-bar"));
		Assert.notNull(r.getNamedDrawn("cell-x", 1));
		Assert.notNull(r.getSlot("my-slot"));
		r.setParameter("n", 4);
		Assert.equals(4, r.getDynamicRef("ref-site").getParameterValues().get("v"));
	}

	// ==================== Where pixels stand ====================

	static function findPixels(root:h2d.Object):Null<bh.base.PixelLine.PixelLines> {
		final p = Std.downcast(root, bh.base.PixelLine.PixelLines);
		if (p != null) return p;
		for (i in 0...root.numChildren) {
			final found = findPixels(root.getChildAt(i));
			if (found != null) return found;
		}
		return null;
	}

	static function pixelsAt(root:h2d.Object):String {
		final p = findPixels(root);
		if (p == null) return "no pixels";
		final at = offsetToRoot(p, root);
		return Std.int(at.x) + "," + Std.int(at.y);
	}

	static function checkPixelsStandWhereTheirShapesStart(root:h2d.Object, setParameter:(String, Dynamic) -> Void, label:String):Void {
		Assert.equals("24,24", pixelsAt(root), label + ": at 20, 20 plus the shapes' 4, 4");
		setParameter("w", 12);
		Assert.equals("24,24", pixelsAt(root), label + ": redrawn, still there");
		setParameter("x", 30);
		Assert.equals("34,24", pixelsAt(root), label + ": moved to 30, plus 4");
		setParameter("w", 8);
		Assert.equals("34,24", pixelsAt(root), label + ": redrawn after the move, still there");
	}

	@Test
	public function testPixelsPosition_Builder_IsThePositionPlusWhereTheShapesStart():Void {
		final r = BuilderTestBase.buildFromFile(FIXTURE, "cpPixelsPos", null, Incremental);
		checkPixelsStandWhereTheirShapesStart(r.object, r.setParameter, "builder");
		Assert.equals("28,28", pixelsAt(BuilderTestBase.buildFromFile(FIXTURE, "cpPixelsScaled", null).object),
			"builder: at 20, 20 plus the shapes' 4, 4 scaled by 2");
	}

	@Test
	public function testPixelsPosition_Codegen_IsThePositionPlusWhereTheShapesStart():Void {
		final inst:Dynamic = createMp().cpPixelsPos.create();
		checkPixelsStandWhereTheirShapesStart(cast inst, (k, v) -> inst.setParameter(k, v), "codegen");
		Assert.equals("28,28", pixelsAt(cast createMp().cpPixelsScaled.create()), "codegen: at 20, 20 plus the shapes' 4, 4 scaled by 2");
	}

	// ==================== Rebuilds inside a slot or an arm's dynamicRef ====================

	static function checkInnerRebuildsReachTheListeners(slotHost:bh.ui.UIInteractiveSource, slot:bh.multianim.MultiAnimBuilder.SlotHandle,
			armHost:bh.ui.UIInteractiveSource, armRef:BuilderResult, label:String):Void {
		var fired = 0;
		slotHost.addRebuildListener(() -> fired++);
		slot.setParameter("p", false);
		Assert.equals(1, fired, label + ": the slot's rebuild reaches the host's listeners");
		Assert.equals(1, slotHost.getInteractives().length, label + ": and the interactive it shows is the host's");
		var armFired = 0;
		armHost.addRebuildListener(() -> armFired++);
		armRef.setParameter("n", 3);
		Assert.equals(1, armFired, label + ": a dynamicRef in a @switch arm rebuilding reaches the host's listeners");
	}

	@Test
	public function testRebuildInsideASlotOrAnArmsRef_Builder_ReachesTheListeners():Void {
		final slotHost = BuilderTestBase.buildFromFile(FIXTURE, "cpSlotRebuild", null, Incremental);
		final armHost = BuilderTestBase.buildFromFile(FIXTURE, "cpArmRef", null, Incremental);
		checkInnerRebuildsReachTheListeners(slotHost, slotHost.getSlot("s"), armHost, armHost.getDynamicRef("d"), "builder");
	}

	@Test
	public function testRebuildInsideASlotOrAnArmsRef_Codegen_ReachesTheListeners():Void {
		final slotHost:Dynamic = createMp().cpSlotRebuild.create();
		final armHost:Dynamic = createMp().cpArmRef.create();
		checkInnerRebuildsReachTheListeners(cast slotHost, slotHost.getSlot("s", null, null), cast armHost, armHost.getDynamicRef("d"), "codegen");
	}

	// ==================== The tween manager reaching refs and slots ====================

	static function checkTweenManagerReachesChildren(ref:BuilderResult, slot:bh.multianim.MultiAnimBuilder.SlotHandle, tm:bh.base.TweenManager,
			label:String):Void {
		Assert.isTrue(ref.incrementalContext != null && ref.incrementalContext.tweenManager == tm, label + ": the dynamicRef child has it");
		Assert.isTrue(slot.incrementalContext != null && slot.incrementalContext.tweenManager == tm, label + ": the parameterized slot has it");
	}

	@Test
	public function testTweenManagerSetOnTheHost_Builder_ReachesRefsAndSlots():Void {
		final r = BuilderTestBase.buildFromFile(FIXTURE, "cpTweenHost", null, Incremental);
		final tm = new bh.base.TweenManager();
		r.setTweenManager(tm);
		checkTweenManagerReachesChildren(r.getDynamicRef("c"), r.getSlot("s"), tm, "builder");
	}

	@Test
	public function testTweenManagerSetOnTheInstance_Codegen_ReachesRefsAndSlots():Void {
		final inst:Dynamic = createMp().cpTweenHost.create();
		final tm = new bh.base.TweenManager();
		final err = errorOf(() -> inst.setTweenManager(tm));
		Assert.isNull(err, "codegen: an instance with no transitions of its own takes a tween manager; got " + err);
		checkTweenManagerReachesChildren(inst.getDynamicRef("c"), inst.getSlot("s", null, null), tm, "codegen");
	}

	@Test
	public function testTweenManagerOnTheFactory_Codegen_ReachesRefsAndSlots():Void {
		final mp = createMp();
		final tm = new bh.base.TweenManager();
		mp.cpTweenHost.tweenManager = tm;
		final inst:Dynamic = mp.cpTweenHost.create();
		checkTweenManagerReachesChildren(inst.getDynamicRef("c"), inst.getSlot("s", null, null), tm, "codegen factory");
	}

	/** Shows the @switch arm, grows the repeat and swaps a template, then checks every dynamicRef child
	 *  and parameterized slot built by that has `tm`: four refs (the arm's, two iterations', the swapped
	 *  template's) and a slot. */
	static function checkLateChildrenHaveTheTweenManager(live:bh.multianim.LiveProgrammable, tm:bh.base.TweenManager, label:String):Void {
		live.setParameter("k", "a");
		live.setParameter("n", 2);
		live.setParameter("tpl", "cpArmRefChild");
		final refs = live.getDynamicRefResults();
		final slots = live.getSlotEntries();
		Assert.equals(4, refs.length, label + ": precondition: the arm's ref, two iterations' and the swapped template's");
		Assert.equals(1, slots.length, label + ": precondition: the arm's slot");
		var refsWith = 0;
		for (r in refs)
			if (r.incrementalContext != null && r.incrementalContext.tweenManager == tm) refsWith++;
		var slotsWith = 0;
		for (e in slots)
			if (e.handle.incrementalContext != null && e.handle.incrementalContext.tweenManager == tm) slotsWith++;
		Assert.equals(4, refsWith, label + ": every dynamicRef child built after the manager was set has it");
		Assert.equals(1, slotsWith, label + ": the parameterized slot built after it was set has it");
	}

	@Test
	public function testTweenManagerSetOnTheHost_Builder_ReachesRefsAndSlotsBuiltLater():Void {
		final r = BuilderTestBase.buildFromFile(FIXTURE, "cpTweenLate", null, Incremental);
		final tm = new bh.base.TweenManager();
		r.setTweenManager(tm);
		checkLateChildrenHaveTheTweenManager(r, tm, "builder");
	}

	@Test
	public function testTweenManagerSetOnTheInstance_Codegen_ReachesRefsAndSlotsBuiltLater():Void {
		final inst:Dynamic = createMp().cpTweenLate.create();
		final tm = new bh.base.TweenManager();
		inst.setTweenManager(tm);
		checkLateChildrenHaveTheTweenManager(cast inst, tm, "codegen");
	}

	@Test
	public function testTweenManagerOnTheFactory_Codegen_ReachesRefsAndSlotsBuiltLater():Void {
		final mp = createMp();
		final tm = new bh.base.TweenManager();
		mp.cpTweenLate.tweenManager = tm;
		final inst:Dynamic = mp.cpTweenLate.create();
		checkLateChildrenHaveTheTweenManager(cast inst, tm, "codegen factory");
	}

	// ==================== A bool param against true / false / yes / no ====================

	@Test
	public function testBoolParamAgainstABoolWord_Builder_ComparesTheValue():Void {
		final r = BuilderTestBase.buildFromFile(FIXTURE, "cpBoolEq", null, Incremental);
		Assert.equals("7,9,11,17", widths(r.object), "builder: flag = true is true, yes, not false and not no");
		r.setParameter("flag", false);
		Assert.equals("3,5,13,15", widths(r.object), "builder: flag = false is not true, is false, not yes, is no");
	}

	@Test
	public function testBoolParamAgainstABoolWord_Codegen_ComparesTheValue():Void {
		final inst:Dynamic = createMp().cpBoolEq.create();
		Assert.equals("7,9,11,17", widths(cast inst), "codegen: flag = true is true, yes, not false and not no");
		inst.setParameter("flag", false);
		Assert.equals("3,5,13,15", widths(cast inst), "codegen: flag = false is not true, is false, not yes, is no");
	}

	// ==================== A late tween manager: refs inside a parameterized slot, and null ====================

	/** The dynamicRef `#d` inside cpTweenSlotRef's root slot `#s`: the builder keeps it with the
	 *  result's refs, codegen in the slot's own registry. */
	static function slotRefOf(live:bh.multianim.LiveProgrammable):Null<bh.multianim.MultiAnimBuilder.BuilderResult> {
		if (Std.isOfType(live, bh.multianim.MultiAnimBuilder.BuilderResult))
			return (cast live : bh.multianim.MultiAnimBuilder.BuilderResult).getDynamicRef("d");
		for (e in live.getSlotEntries()) {
			final arr = @:privateAccess e.handle.ir?.dynamicRefs.get("d");
			if (arr != null && arr.length > 0)
				return arr[0];
		}
		return null;
	}

	static function checkSlotRefGetsTheManager(live:bh.multianim.LiveProgrammable, setTweens:Null<bh.base.TweenManager> -> Void, label:String):Void {
		final ref = slotRefOf(live);
		Assert.notNull(ref, label + ": precondition: the slot's dynamicRef is built");
		if (ref == null)
			return;
		Assert.isNull(ref.incrementalContext.tweenManager, label + ": precondition: no manager before it is set");
		final tm = new bh.base.TweenManager();
		setTweens(tm);
		Assert.isTrue(ref.incrementalContext.tweenManager == tm, label + ": the dynamicRef inside the parameterized slot has the host's manager");
		setTweens(null);
		Assert.isNull(ref.incrementalContext.tweenManager, label + ": setTweenManager(null) takes it off again");
	}

	@Test
	public function testTweenManagerSetLate_Builder_ReachesARefInsideAParameterizedSlot():Void {
		final r = BuilderTestBase.buildFromFile(FIXTURE, "cpTweenSlotRef", null, Incremental);
		checkSlotRefGetsTheManager(r, tm -> r.setTweenManager(tm), "builder");
	}

	@Test
	public function testTweenManagerSetLate_Codegen_ReachesARefInsideAParameterizedSlot():Void {
		final inst:Dynamic = createMp().cpTweenSlotRef.create();
		checkSlotRefGetsTheManager(cast inst, tm -> inst.setTweenManager(tm), "codegen");
	}

	// The dynamicRef inside a parameterized slot is a key of the instance, found by getDynamicRef,
	// as the builder keeps it with the result's refs (getDynamicRefResults already lists it)
	@Test
	public function testARefInsideAParameterizedSlotIsAKeyInBothBackends():Void {
		final r = BuilderTestBase.buildFromFile(FIXTURE, "cpTweenSlotRef", null, Incremental);
		final inst:bh.multianim.LiveProgrammable = cast createMp().cpTweenSlotRef.create();
		Assert.isTrue(r.getDynamicRefKeys().indexOf("d") >= 0, "precondition: the builder lists d");
		Assert.equals(1, inst.getDynamicRefResults().length, "precondition: codegen built the slot's ref");
		Assert.isTrue(inst.getDynamicRefKeys().indexOf("d") >= 0, "codegen lists d as the builder does");
		final dyn:Dynamic = inst;
		Assert.isTrue(dyn.hasDynamicRef("d"), "codegen: hasDynamicRef(\"d\")");
		var found:Null<bh.multianim.MultiAnimBuilder.BuilderResult> = null;
		try {
			found = dyn.getDynamicRef("d");
		} catch (e:Dynamic) {
			Assert.fail("codegen getDynamicRef(\"d\") threw: " + e);
		}
		Assert.isTrue(found != null && found == inst.getDynamicRefResults()[0], "codegen: getDynamicRef(\"d\") is the slot's ref");
	}

	/** After every child of cpTweenLate is built with `tm`, `setTweenManager(null)` takes it off every
	 *  one, and a ref built after that has none. */
	static function checkNullTweenManagerClearsEveryChild(live:bh.multianim.LiveProgrammable, setTweens:Null<bh.base.TweenManager> -> Void, label:String):Void {
		final tm = new bh.base.TweenManager();
		setTweens(tm);
		live.setParameter("k", "a");
		live.setParameter("n", 2);
		live.setParameter("tpl", "cpArmRefChild");
		setTweens(null);
		var refsWith = 0;
		for (r in live.getDynamicRefResults())
			if (r.incrementalContext != null && r.incrementalContext.tweenManager != null) refsWith++;
		var slotsWith = 0;
		for (e in live.getSlotEntries())
			if (e.handle.incrementalContext != null && e.handle.incrementalContext.tweenManager != null) slotsWith++;
		Assert.equals(0, refsWith, label + ": no dynamicRef child keeps the manager after setTweenManager(null)");
		Assert.equals(0, slotsWith, label + ": no parameterized slot keeps it");
		live.setParameter("n", 3);
		var builtLaterWith = 0;
		for (r in live.getDynamicRefResults())
			if (r.incrementalContext != null && r.incrementalContext.tweenManager != null) builtLaterWith++;
		Assert.equals(0, builtLaterWith, label + ": a ref built after setTweenManager(null) gets no manager");
	}

	@Test
	public function testTweenManagerSetToNull_Builder_ClearsEveryChild():Void {
		final r = BuilderTestBase.buildFromFile(FIXTURE, "cpTweenLate", null, Incremental);
		checkNullTweenManagerClearsEveryChild(r, tm -> r.setTweenManager(tm), "builder");
	}

	@Test
	public function testTweenManagerSetToNull_Codegen_ClearsEveryChild():Void {
		final inst:Dynamic = createMp().cpTweenLate.create();
		checkNullTweenManagerClearsEveryChild(cast inst, tm -> inst.setTweenManager(tm), "codegen");
	}

	// ==================== A text loop variable or @final against a bool word ====================

	@Test
	public function testTextLoopVariableAndFinalAgainstABoolWord_Builder_ComparesAsText():Void {
		final r = BuilderTestBase.buildFromFile(FIXTURE, "cpBoolWordText", null, Incremental);
		Assert.equals("3,3,7,11,13", widths(r.object), "builder: \"yes\" == yes, \"no\" and \"maybe\" are not; the @final \"yes\" is yes, not no");
		r.setParameter("words", ["no", "yes"]);
		Assert.equals("3,7,11,13", widths(r.object), "builder: after the array is set");
	}

	@Test
	public function testTextLoopVariableAndFinalAgainstABoolWord_Codegen_ComparesAsText():Void {
		final inst:Dynamic = createMp().cpBoolWordText.create();
		Assert.equals("3,3,7,11,13", widths(cast inst), "codegen: \"yes\" == yes, \"no\" and \"maybe\" are not; the @final \"yes\" is yes, not no");
		inst.setParameter("words", ["no", "yes"]);
		Assert.equals("3,7,11,13", widths(cast inst), "codegen: after the array is set");
	}
}
