package bh.test.examples;

import utest.Assert;
import h2d.Scene;
import bh.test.VisualTestBase;
import bh.test.LifecycleMode;
import bh.test.HtmlReportGenerator;
import bh.test.ImageProcessingPool;
import bh.test.examples.AutotileTestHelper;
import bh.multianim.MultiAnimBuilder.PlaceholderValues;
import bh.multianim.MultiAnimParser.SettingValue;
import bh.paths.MultiAnimPaths.PathNormalization;
import bh.ui.UIElement.TileHelper;
import bh.base.ColorUtils;

/**
 * Tests for the @:build(ProgrammableCodeGen.buildAll()) generated classes.
 * Visual tests use simpleMacroTest() / multiInstanceMacroTest() to produce 3-image comparisons:
 *   - Reference image
 *   - Builder (runtime) rendering
 *   - Macro (compile-time) rendering
 */
@:access(bh.base.Particles)
@:access(bh.base.ParticleGroup)
@:access(h2d.SpriteBatch)
@:access(h2d.BatchElement)
class ProgrammableCodeGenTest extends VisualTestBase {
	var autotileHelper:AutotileTestHelper;

	public function new(s2d:Scene) {
		super("programmableCodeGen", s2d);
		autotileHelper = new AutotileTestHelper(this, s2d);
	}

	function createMp():bh.test.MultiProgrammable {
		return new bh.test.MultiProgrammable(TestResourceLoader.createLoader(false));
	}

	// After each test, its capture taken (utest runs it once an async test resolves): a fixed
	// shader time (test166) holds no later test
	function teardown():Void {
		bh.base.ShaderClock.fixed = null;
	}

	// ==================== Button: unit tests ====================

	@Test
	public function testButtonCreate():Void {
		final mp = createMp();
		final btn = mp.button.create();
		Assert.notNull(btn, "Button should be created");
		Assert.isTrue(btn.numChildren > 0, "Root should have children");
	}

	@Test
	public function testButtonSetStatus():Void {
		final mp = createMp();
		final btn = mp.button.create();
		Assert.isTrue(countVisibleChildren(btn) > 0, "Visible in normal state");

		btn.setStatus(bh.test.MultiProgrammable_Button.Hover);
		Assert.isTrue(countVisibleChildren(btn) > 0, "Visible in hover state");

		btn.setStatus(bh.test.MultiProgrammable_Button.Pressed);
		Assert.isTrue(countVisibleChildren(btn) > 0, "Visible in pressed state");
	}

	@Test
	public function testButtonSetText():Void {
		final mp = createMp();
		final btn = mp.button.create();
		final textEl = findTextChild(btn);
		Assert.notNull(textEl, "Should have a Text element");
		if (textEl != null)
			Assert.equals("Button", textEl.text);

		btn.setButtonText("Changed");
		final textEl2 = findTextChild(btn);
		if (textEl2 != null)
			Assert.equals("Changed", textEl2.text);
	}

	// ==================== Button: visual (3-image) ====================

	@Test
	public function test36_CodegenButton(async:utest.Async):Void {
		simpleMacroTest(36, "codegenButton", () -> createMp().button.create(), async, null, null, 4.0);
	}

	// ==================== Healthbar: unit tests ====================

	@Test
	public function testHealthbarCreate():Void {
		final mp = createMp();
		final hb = mp.healthbar.create();
		Assert.notNull(hb, "Healthbar should be created");
		Assert.isTrue(hb.numChildren > 0, "Root should have children");
	}

	@Test
	public function testHealthbarSetHealth():Void {
		final mp = createMp();
		final hb = mp.healthbar.create();

		final textEl = findTextChild(hb);
		Assert.notNull(textEl, "Should have health text");
		if (textEl != null)
			Assert.equals("75", textEl.text);

		hb.setHealth(50);
		final textEl2 = findTextChild(hb);
		if (textEl2 != null)
			Assert.equals("50", textEl2.text);
	}

	@Test
	public function testHealthbarLowHealth():Void {
		final mp = createMp();
		final hb = mp.healthbar.create();

		hb.setHealth(20);
		var visibleCount = countVisibleChildren(hb);
		Assert.isTrue(visibleCount > 0, "Should have visible children at low health");
	}

	// ==================== Healthbar: visual (3-image) ====================

	@Test
	public function test37_CodegenHealthbar(async:utest.Async):Void {
		simpleMacroTest(37, "codegenHealthbar", () -> createMp().healthbar.create(), async, null, null, 4.0);
	}

	// ==================== Dialog: unit tests ====================

	@Test
	public function testDialogCreate():Void {
		final mp = createMp();
		final dlg = mp.dialog.create();
		Assert.notNull(dlg, "Dialog should be created");
		Assert.isTrue(dlg.numChildren > 0, "Root should have children");
	}

	@Test
	public function testDialogSetTitle():Void {
		final mp = createMp();
		final dlg = mp.dialog.create();

		final textEl = findTextChild(dlg);
		Assert.notNull(textEl, "Should have title text");
		if (textEl != null)
			Assert.equals("Dialog", textEl.text);

		dlg.setTitle("New Title");
		final textEl2 = findTextChild(dlg);
		if (textEl2 != null)
			Assert.equals("New Title", textEl2.text);
	}

	@Test
	public function testDialogSetStyle():Void {
		final mp = createMp();
		final dlg = mp.dialog.create(400, "Dialog macro");

		dlg.setStyle(bh.test.MultiProgrammable_Dialog.Hover);
		Assert.isTrue(countVisibleChildren(dlg) > 0, "Visible in hover style");

		dlg.setStyle(bh.test.MultiProgrammable_Dialog.Disabled);
		Assert.isTrue(countVisibleChildren(dlg) > 0, "Visible in disabled style");
	}

	// ==================== Dialog: visual (3-image) ====================

	@Test
	public function test38_CodegenDialog(async:utest.Async):Void {
		simpleMacroTest(38, "codegenDialog", () -> createMp().dialog.create(), async, null, null, 4.0);
	}

	// ==================== createFrom: unit tests ====================

	@Test
	public function testDialogCreateFrom():Void {
		final mp = createMp();
		final dlg = mp.dialog.createFrom({
			w: 400,
			h: 300,
			title: "Test",
			body: "Body text",
			style: bh.test.MultiProgrammable_Dialog.Hover
		});
		Assert.notNull(dlg, "Dialog should be created with createFrom");
		Assert.isTrue(dlg.numChildren > 0, "Root should have children");
	}

	@Test
	public function testDialogCreateFromPartial():Void {
		final mp = createMp();
		final dlg = mp.dialog.createFrom({title: "Only Title"});
		Assert.notNull(dlg, "Dialog should be created with partial params");
		final textEl = findTextChild(dlg);
		Assert.notNull(textEl, "Should have title text");
		if (textEl != null)
			Assert.equals("Only Title", textEl.text);
	}

	@Test
	public function testDialogCreateFromEmpty():Void {
		final mp = createMp();
		final dlg = mp.dialog.createFrom({});
		Assert.notNull(dlg, "Dialog should be created with all defaults");
		Assert.isTrue(dlg.numChildren > 0, "Root should have children");
	}

	@Test
	public function testBoolFloatCreateFrom():Void {
		final mp = createMp();
		final bf = mp.boolFloat.createFrom({showBorder: true, opacity: 0.5});
		Assert.notNull(bf, "BoolFloat should be created from struct");
		Assert.isTrue(bf.numChildren > 0, "Root should have children");
	}

	@Test
	public function testCreateFromMatchesCreate():Void {
		final mp1 = createMp();
		final mp2 = createMp();
		final pos = mp1.dialog.create(400, 200, "Test", "Body", bh.test.MultiProgrammable_Dialog.Hover);
		final map = mp2.dialog.createFrom({w: 400, h: 200, title: "Test", body: "Body", style: bh.test.MultiProgrammable_Dialog.Hover});
		Assert.equals(pos.numChildren, map.numChildren, "create and createFrom should produce same structure");
	}

	// ==================== Repeat: unit tests ====================

	@Test
	public function testRepeatCreate():Void {
		final mp = createMp();
		final rpt = mp.repeat.create();
		Assert.notNull(rpt, "Repeat should be created");
		Assert.isTrue(rpt.numChildren > 0, "Root should have children");
	}

	@Test
	public function testRepeatChildCount():Void {
		final mp = createMp();
		final rpt = mp.repeat.create();
		var totalChildren = countAllDescendants(rpt);
		Assert.isTrue(totalChildren > 10, "Should have many descendant objects from unrolled repeats");
	}

	@Test
	public function testRepeatSetCount():Void {
		final mp = createMp();
		final rpt = mp.repeat.create();

		rpt.setCount(2);
		var visCount = countVisibleDescendants(rpt);
		final count2 = visCount;

		rpt.setCount(4);
		visCount = countVisibleDescendants(rpt);
		Assert.isTrue(visCount > count2, "More visible descendants with higher count");
	}

	// ==================== Repeat: visual (3-image) ====================

	@Test
	public function test39_CodegenRepeat(async:utest.Async):Void {
		simpleMacroTest(39, "codegenRepeat", () -> createMp().repeat.create(), async, null, null, 4.0);
	}

	// ==================== Repeat2D: unit tests ====================

	@Test
	public function testRepeat2dCreate():Void {
		final mp = createMp();
		final rpt2d = mp.repeat2d.create();
		Assert.notNull(rpt2d, "Repeat2d should be created");
		Assert.isTrue(rpt2d.numChildren > 0, "Root should have children");
	}

	@Test
	public function testRepeat2dSetCols():Void {
		final mp = createMp();
		final rpt2d = mp.repeat2d.create();

		rpt2d.setCols(1);
		final count1 = countVisibleDescendants(rpt2d);

		rpt2d.setCols(3);
		final count3 = countVisibleDescendants(rpt2d);
		Assert.isTrue(count3 > count1, "More visible descendants with more cols");
	}

	// ==================== Repeat2D: visual (3-image) ====================

	@Test
	public function test40_CodegenRepeat2d(async:utest.Async):Void {
		simpleMacroTest(40, "codegenRepeat2d", () -> createMp().repeat2d.create(), async, null, null, 4.0);
	}

	// ==================== Layout: unit tests ====================

	@Test
	public function testLayoutCreate():Void {
		final mp = createMp();
		final lay = mp.layout.create();
		Assert.notNull(lay, "Layout should be created");
		Assert.isTrue(lay.numChildren > 0, "Root should have children");
	}

	@Test
	public function testLayoutChildCount():Void {
		final mp = createMp();
		final lay = mp.layout.create();
		var totalChildren = countAllDescendants(lay);
		Assert.isTrue(totalChildren >= 9, "Should have at least 9 descendant objects from layout repeats");
	}

	// ==================== Layout: visual (3-image) ====================

	@Test
	public function test41_CodegenLayout(async:utest.Async):Void {
		simpleMacroTest(41, "codegenLayout", () -> createMp().layout.create(), async, null, null, 4.0);
	}

	// ==================== TilesIter: unit tests ====================

	@Test
	public function testTilesIterCreate():Void {
		final mp = createMp();
		final ti = mp.tilesIter.create();
		Assert.notNull(ti, "TilesIter should be created");
		Assert.isTrue(ti.numChildren > 0, "Root should have children");
	}

	@Test
	public function testTilesIterHasBitmaps():Void {
		final mp = createMp();
		final ti = mp.tilesIter.create();
		var totalChildren = countAllDescendants(ti);
		Assert.isTrue(totalChildren >= 2, "Should have descendant objects from runtime iterators");
	}

	// ==================== TilesIter: visual (3-image) ====================

	@Test
	public function test42_CodegenTilesIter(async:utest.Async):Void {
		simpleMacroTest(42, "codegenTilesIter", () -> createMp().tilesIter.create(), async, null, null, 4.0);
	}

	// ==================== Tint: visual (3-image) ====================

	@Test
	public function test35_TintDemo(async:utest.Async):Void {
		simpleMacroTest(35, "tintDemo", () -> createMp().tint.create(), async);
	}

	// ==================== Graphics: visual (3-image) ====================

	@Test
	public function test43_CodegenGraphics(async:utest.Async):Void {
		simpleMacroTest(43, "codegenGraphics", () -> createMp().graphics.create(), async, null, null, 4.0);
	}

	// ==================== Reference: visual (3-image) ====================

	@Test
	public function test44_CodegenReference(async:utest.Async):Void {
		simpleMacroTest(44, "codegenReference", () -> createMp().reference.create(), async, null, null, 4.0);
	}

	// ==================== FilterParam: unit tests ====================

	@Test
	public function testFilterParamCreate():Void {
		final mp = createMp();
		final fp = mp.filterParam.create();
		Assert.notNull(fp, "FilterParam should be created");
		Assert.isTrue(fp.numChildren > 0, "Root should have children");
	}

	@Test
	public function testFilterParamSetOutlineColor():Void {
		final mp = createMp();
		final fp = mp.filterParam.create();

		final firstChild = fp.getChildAt(0);
		Assert.notNull(firstChild.filter, "First child should have an outline filter");

		fp.setOutlineColor(ColorUtils.rgb(0x00FF00));
		Assert.notNull(firstChild.filter, "Filter should still exist after color change");
	}

	@Test
	public function testFilterParamSetTintColor():Void {
		final mp = createMp();
		final fp = mp.filterParam.create();

		fp.setTintColor(ColorUtils.rgb(0xFF0000));
		Assert.isTrue(fp.numChildren > 0, "Should still have children after tint change");
	}

	// ==================== FilterParam: visual (3-image) ====================

	@Test
	public function test45_CodegenFilterParam(async:utest.Async):Void {
		// Exercise ColorUtils via setters on the macro path. The .manim defaults
		// (outlineColor=#FF0000, tintColor=#00FF00) bake to 0xFFFF0000 / 0xFF00FF00 —
		// ColorUtils.rgb() of the same RGB bytes must produce identical ints, so
		// rendering through the setter path must match the reference image pixel-
		// for-pixel. A naive `setOutlineColor(0xFF0000)` (no helper) would store
		// 0x00FF0000 (α=0) under strict-D and render the outline invisible.
		simpleMacroTest(45, "codegenFilterParam", () -> {
			final fp = createMp().filterParam.create();
			fp.setOutlineColor(ColorUtils.rgb(0xFF0000));
			fp.setTintColor(ColorUtils.rgb(0x00FF00));
			return fp;
		}, async, null, null, 4.0);
	}

	// ==================== GridPos: unit tests ====================

	@Test
	public function testGridPosCreate():Void {
		final mp = createMp();
		final gp = mp.gridPos.create();
		Assert.notNull(gp, "GridPos should be created");
		Assert.isTrue(gp.numChildren > 0, "Root should have children");
	}

	@Test
	public function testGridPosChildCount():Void {
		final mp = createMp();
		final gp = mp.gridPos.create();
		var totalChildren = countAllDescendants(gp);
		Assert.isTrue(totalChildren >= 7, "Should have at least 7 descendant objects from layout repeats");
	}

	// ==================== GridPos: visual (3-image) ====================

	@Test
	public function test46_CodegenGridPos(async:utest.Async):Void {
		simpleMacroTest(46, "codegenGridPos", () -> createMp().gridPos.create(), async, null, null, 2.0);
	}

	// ==================== HexPos: unit tests ====================

	@Test
	public function testHexPosCreate():Void {
		final mp = createMp();
		final hp = mp.hexPos.create();
		Assert.notNull(hp, "HexPos should be created");
		Assert.isTrue(hp.numChildren > 0, "Root should have children");
	}

	@Test
	public function testHexPosChildCount():Void {
		final mp = createMp();
		final hp = mp.hexPos.create();
		var totalChildren = countAllDescendants(hp);
		Assert.isTrue(totalChildren >= 24, "Should have at least 24 descendant objects from hex positioning");
	}

	// ==================== HexPos: visual (3-image) ====================

	@Test
	public function test47_CodegenHexPos(async:utest.Async):Void {
		simpleMacroTest(47, "codegenHexPos", () -> createMp().hexPos.create(), async);
	}

	@Test
	public function testHexPosSetCornerIdx():Void {
		final mp = createMp();
		final hp = mp.hexPos.create();
		hp.setCornerIdx(3);
		Assert.isTrue(hp.numChildren > 0);
	}

	// ==================== HexRuntime: visual (3-image) ====================

	@Test
	public function test87_CodegenHexRuntime(async:utest.Async):Void {
		simpleMacroTest(87, "codegenHexRuntime", () -> createMp().hexRuntime.create(), async);
	}

	// ==================== HexRuntime: unit tests ====================

	@Test
	public function testHexRuntimeCreate():Void {
		final mp = createMp();
		final hr = mp.hexRuntime.create();
		Assert.notNull(hr, "HexRuntime should be created");
		Assert.isTrue(hr.numChildren > 0, "Root should have children");
	}

	@Test
	public function testHexRuntimeSetCol():Void {
		final mp = createMp();
		final hr = mp.hexRuntime.create();
		hr.setCol(2);
		Assert.isTrue(hr.numChildren > 0);
	}

	@Test
	public function testHexRuntimeSetQ():Void {
		final mp = createMp();
		final hr = mp.hexRuntime.create();
		hr.setQ(2);
		Assert.isTrue(hr.numChildren > 0);
	}

	// ==================== TextOpts: unit tests ====================

	@Test
	public function testTextOptsCreate():Void {
		final mp = createMp();
		final to = mp.textOpts.create();
		Assert.notNull(to, "TextOpts should be created");
		Assert.isTrue(to.numChildren > 0, "Root should have children");
	}

	// ==================== TextOpts: visual (3-image) ====================

	@Test
	public function test48_CodegenTextOpts(async:utest.Async):Void {
		simpleMacroTest(48, "codegenTextOpts", () -> createMp().textOpts.create(), async);
	}

	// ==================== BoolFloat: unit tests ====================

	@Test
	public function testBoolFloatCreate():Void {
		final mp = createMp();
		final bf = mp.boolFloat.create();
		Assert.notNull(bf, "BoolFloat should be created");
		Assert.isTrue(bf.numChildren > 0, "Root should have children");
	}

	@Test
	public function testBoolFloatToggle():Void {
		final mp = createMp();
		final bf = mp.boolFloat.create();
		final vis1 = countVisibleChildren(bf);

		bf.setShowLabel(true);
		final vis2 = countVisibleChildren(bf);
		Assert.isTrue(vis2 > vis1, "Toggling showLabel on should increase visible children");

		bf.setShowBorder(false);
		Assert.isTrue(countVisibleChildren(bf) > 0, "Should still have visible children after border toggle");
	}

	@Test
	public function testBoolFloatAlpha():Void {
		final mp = createMp();
		final bf = mp.boolFloat.create();
		var foundAlpha = false;
		for (i in 0...bf.numChildren) {
			final child = bf.getChildAt(i);
			if (child.alpha < 1.0 && child.alpha > 0.0) {
				foundAlpha = true;
				break;
			}
		}
		Assert.isTrue(foundAlpha, "Should have a child with alpha < 1.0 from float param");
	}

	// ==================== BoolFloat: visual — multi-instance ====================

	@Test
	public function test49_CodegenBoolFloat(async:utest.Async):Void {
		var params:Array<Map<String, Dynamic>> = [];
		for (i in 0...4) {
			var p = new Map<String, Dynamic>();
			switch (i) {
				case 0: p.set("showBorder", "true"); p.set("showLabel", "false"); p.set("opacity", 0.8); p.set("barWidth", 1.5);
				case 1: p.set("showBorder", "false"); p.set("showLabel", "true"); p.set("opacity", 0.4); p.set("barWidth", 2.0);
				case 2: p.set("showBorder", "true"); p.set("showLabel", "true"); p.set("opacity", 1.0); p.set("barWidth", 0.5);
				case 3: p.set("showBorder", "false"); p.set("showLabel", "false"); p.set("opacity", 0.6); p.set("barWidth", 1.0);
			}
			params.push(p);
		}

		multiInstanceMacroTest(49, "codegenBoolFloat", 2.0, 80.0, params, function(i:Int):h2d.Object {
			var mp = createMp();
			return switch (i) {
				case 0: mp.boolFloat.create(true, false, 0.8, 1.5);
				case 1: mp.boolFloat.create(false, true, 0.4, 2.0);
				case 2: mp.boolFloat.create(true, true, 1.0, 0.5);
				default: mp.boolFloat.create(false, false, 0.6, 1.0);
			};
		}, async);
	}

	// ==================== RangeFlags: unit tests ====================

	@Test
	public function testRangeFlagsCreate():Void {
		final mp = createMp();
		final rf = mp.rangeFlags.create();
		Assert.notNull(rf, "RangeFlags should be created");
		Assert.isTrue(rf.numChildren > 0, "Root should have children");
	}

	@Test
	public function testRangeFlagsLevelConditional():Void {
		final mp = createMp();
		final rf = mp.rangeFlags.create();
		final vis1 = countVisibleChildren(rf);
		Assert.isTrue(vis1 > 0, "Should have visible children at level 60");

		rf.setLevel(20);
		final vis2 = countVisibleChildren(rf);
		Assert.isTrue(vis2 > 0, "Should have visible children at level 20");

		final textEl = findTextChild(rf);
		Assert.notNull(textEl, "Should have a text element");
		if (textEl != null)
			Assert.equals("20", textEl.text);
	}

	// ==================== RangeFlags: visual — multi-instance ====================

	@Test
	public function test50_CodegenRangeFlags(async:utest.Async):Void {
		var params:Array<Map<String, Dynamic>> = [];
		for (i in 0...4) {
			var p = new Map<String, Dynamic>();
			switch (i) {
				case 0: p.set("level", 60); p.set("power", 30); p.set("bits", 5);
				case 1: p.set("level", 20); p.set("power", 45); p.set("bits", 3);
				case 2: p.set("level", 80); p.set("power", 10); p.set("bits", 7);
				case 3: p.set("level", 50); p.set("power", 50); p.set("bits", 0);
			}
			params.push(p);
		}

		multiInstanceMacroTest(50, "codegenRangeFlags", 2.0, 75.0, params, function(i:Int):h2d.Object {
			var mp = createMp();
			return switch (i) {
				case 0: mp.rangeFlags.create(60, 30, 5);
				case 1: mp.rangeFlags.createFrom({bits: 3, power:45 , level:20});
				case 2: mp.rangeFlags.create(80, 10, 7);
				default: mp.rangeFlags.create(50, 50, 0);
			};
		}, async);
	}

	// ==================== Particles: visual + unit tests ====================

	@Test
	public function test51_CodegenParticles(async:utest.Async):Void {
		setupTest(51, "codegenParticles");
		VisualTestBase.pendingVisualTests++;
		async.setTimeout(15000);

		final animFilePath = 'test/examples/51-codegenParticles/codegenParticles.manim';
		final sizeX = 1280;
		final sizeY = 720;

		// Phase 1: builder — build, advance particles, screenshot
		clearScene();
		var builderResult = buildAndAddToScene(animFilePath, "codegenParticles");
		if (builderResult == null) {
			Assert.fail("Failed to build codegenParticles from builder");
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		var allBuilderParticles = new Array<bh.base.Particles>();
		findAllParticles(builderResult.object, allBuilderParticles);
		for (idx in 0...allBuilderParticles.length) {
			allBuilderParticles[idx].setRandomFunc(seededRandom(42));
			advanceParticles(allBuilderParticles[idx], 1.5);
		}

		var orderIdx = HtmlReportGenerator.reserveOrderIndex();
		var builderRaw = captureScreenshotRaw(sizeX, sizeY);

		// Phase 2: macro — create, advance particles, screenshot
		clearScene();
		var macroRoot = createMp().particles.create();
		s2d.addChild(macroRoot);
		if (testTitle != null && testTitle.length > 0) addTitleOverlay();

		var allMacroParticles = new Array<bh.base.Particles>();
		findAllParticles(macroRoot, allMacroParticles);
		for (idx in 0...allMacroParticles.length) {
			allMacroParticles[idx].setRandomFunc(seededRandom(42));
			advanceParticles(allMacroParticles[idx], 1.5);
		}

		var macroRaw = captureScreenshotRaw(sizeX, sizeY);
		Assert.pass();
		enqueueBuilderAndMacro(builderRaw, macroRaw, 0.98, 0.80, orderIdx);

		VisualTestBase.pendingVisualTests--;
		async.done();
	}

	// A $param referenced inside a particles block must resolve against the codegen
	// instance's parameter value, not against an empty/default scope.
	@Test
	public function testCodegenParticlesResolveParamScope():Void {
		clearScene();
		final inst = createMp().paramParticles.create(99);
		s2d.addChild(inst);

		final particles = findParticles(inst);
		Assert.notNull(particles, "expected a Particles object in the codegen instance");

		var foundGroup = false;
		for (group in particles.getGroups()) {
			foundGroup = true;
			Assert.equals(99, group.nparts,
				"particles count: particleCount param must resolve to the instance value (99), not the default (11)");
		}
		Assert.isTrue(foundGroup, "expected at least one particle group");
	}

	// A $param referenced inside a tileGroup block must resolve against the codegen
	// instance's parameter value, not against a throwaway empty-parameter rebuild.
	@Test
	public function testCodegenTileGroupResolveParamScope():Void {
		clearScene();
		final inst = createMp().paramTileGroup.create(250);
		s2d.addChild(inst);

		final tg = findTileGroup(inst);
		Assert.notNull(tg, "expected a TileGroup object in the codegen instance");
		// The baked bitmap is offset by $tileX inside the group, so the group's
		// local content bounds start at tileX. Resolved against the instance value
		// (250) by the fix; against the default (7) by the buggy empty rebuild.
		Assert.equals(250.0, tg.getBounds(tg).xMin,
			"tileGroup baked bitmap offset (tileX param) must resolve to the instance value (250), not the default (7)");
	}

	static function findTileGroup(obj:h2d.Object):Null<h2d.TileGroup> {
		if (Std.isOfType(obj, h2d.TileGroup)) return cast obj;
		for (i in 0...obj.numChildren) {
			var result = findTileGroup(obj.getChildAt(i));
			if (result != null) return result;
		}
		return null;
	}

	static function findParticles(obj:h2d.Object):Null<bh.base.Particles> {
		if (Std.isOfType(obj, bh.base.Particles)) return cast obj;
		for (i in 0...obj.numChildren) {
			var result = findParticles(obj.getChildAt(i));
			if (result != null) return result;
		}
		return null;
	}

	static function findAllParticles(obj:h2d.Object, results:Array<bh.base.Particles>):Void {
		if (Std.isOfType(obj, bh.base.Particles)) {
			results.push(cast obj);
			return;
		}
		for (i in 0...obj.numChildren) {
			findAllParticles(obj.getChildAt(i), results);
		}
	}

	/**
	 * Create a seeded random function returning values in [0, 1) range.
	 * Uses hxd.Rand for deterministic reproducible sequences.
	 */
	static function seededRandom(seed:Int):() -> Float {
		var rng = new hxd.Rand(seed);
		return rng.rand;
	}

	static function findAnimSM(obj:h2d.Object):Null<bh.stateanim.AnimationSM> {
		if (Std.isOfType(obj, bh.stateanim.AnimationSM)) return cast obj;
		for (i in 0...obj.numChildren) {
			var result = findAnimSM(obj.getChildAt(i));
			if (result != null) return result;
		}
		return null;
	}

	static function findAllAnimSM(obj:h2d.Object):Array<bh.stateanim.AnimationSM> {
		var result:Array<bh.stateanim.AnimationSM> = [];
		if (Std.isOfType(obj, bh.stateanim.AnimationSM)) result.push(cast obj);
		for (i in 0...obj.numChildren) {
			for (a in findAllAnimSM(obj.getChildAt(i)))
				result.push(a);
		}
		return result;
	}

	/**
	 * Advance an AnimationSM deterministically in fixed 0.016s steps.
	 * Sets externallyDriven=true so sync() won't also advance.
	 */
	static function advanceAnimSM(animSM:bh.stateanim.AnimationSM, totalTime:Float):Void {
		animSM.externallyDriven = true;
		final step:Float = 0.016;
		var remaining = totalTime;
		while (remaining > 0) {
			final dt = remaining < step ? remaining : step;
			animSM.update(dt);
			remaining -= step;
		}
	}

	static function advanceParticles(particles:bh.base.Particles, totalTime:Float):Void {
		final step:Float = 0.016;
		var remaining = totalTime;
		while (remaining > 0) {
			final dt = remaining < step ? remaining : step;
			for (g in particles.groups) {
				if (!g.started && g.enabled) g.start();
				g.updateTime(dt);
				// Advance each particle in the batch (mirrors SpriteBatch.sync behavior)
				var e = g.batch.first;
				while (e != null) {
					var next = e.next;
					if (!e.update(dt))
						e.remove();
					e = next;
				}
			}
			remaining -= step;
		}
		// Freeze particles so render sync doesn't apply extra real-time updates
		for (g in particles.groups) {
			g.batch.hasUpdate = false;
		}
	}

	// ==================== BlendMode: visual (3-image) ====================

	@Test
	public function test52_CodegenBlendMode(async:utest.Async):Void {
		simpleMacroTest(52, "codegenBlendMode", () -> createMp().blendMode.create(), async);
	}

	// ==================== Apply: visual — multi-instance ====================

	@Test
	public function test53_CodegenApply(async:utest.Async):Void {
		var params:Array<Map<String, Dynamic>> = [];
		for (i in 0...3) {
			var p = new Map<String, Dynamic>();
			switch (i) {
				case 0: p.set("state", "alpha");
				case 1: p.set("state", "filter");
				case 2: p.set("state", "scale");
			}
			params.push(p);
		}

		multiInstanceMacroTest(53, "codegenApply", 1.0, 250.0, params, function(i:Int):h2d.Object {
			var mp = createMp();
			return switch (i) {
				case 0: mp.apply.create(bh.test.MultiProgrammable_Apply.Alpha);
				case 1: mp.apply.create(bh.test.MultiProgrammable_Apply.Filter);
				default: mp.apply.create(bh.test.MultiProgrammable_Apply.Scale);
			};
		}, async);
	}

	// ==================== PaletteReplace: visual (3-image) ====================

	@Test
	public function test54_CodegenPaletteReplace(async:utest.Async):Void {
		simpleMacroTest(54, "codegenPaletteReplace", () -> createMp().paletteReplace.create(), async);
	}

	// ==================== Array: visual (3-image) ====================

	@Test
	public function test55_CodegenArray(async:utest.Async):Void {
		var params:Array<Map<String, Dynamic>> = [];
		for (i in 0...3) {
			var p = new Map<String, Dynamic>();
			switch (i) {
				case 0: p.set("items", (["one", "two", "three"] : Array<Dynamic>));
				case 1: p.set("items", (["alpha", "beta"] : Array<Dynamic>));
				case 2: p.set("items", (["x", "y", "z", "w"] : Array<Dynamic>));
			}
			params.push(p);
		}
		multiInstanceMacroTest(55, "codegenArray", 4.0, 80.0, params, function(i:Int):h2d.Object {
			var mp = createMp();
			return switch (i) {
				case 0: mp.array.create(["one", "two", "three"]);
				case 1: mp.array.create(["alpha", "beta"]);
				default: mp.array.create(["x", "y", "z", "w"]);
			};
		}, async);
	}

	// ==================== GridFunc: function(gridWidth/gridHeight) ====================

	@Test
	public function test56_CodegenGridFunc(async:utest.Async):Void {
		simpleMacroTest(56, "codegenGridFunc", () -> createMp().gridFunc.create(), async, null, null, 4.0);
	}

	// ==================== MultiNamed: unit tests ====================

	@Test
	public function testMultiNamedCreate():Void {
		final mp = createMp();
		final mn = mp.multiNamed.create();
		Assert.notNull(mn, "MultiNamed should be created");
		Assert.isTrue(mn.numChildren > 0, "Root should have children");
	}

	@Test
	public function testMultiNamedGetIndicator():Void {
		final mp = createMp();
		final mn = mp.multiNamed.create();
		final indicator = mn.get_indicator();
		Assert.notNull(indicator, "get_indicator() should return IUpdatable");
		Assert.isTrue(Std.isOfType(indicator, bh.multianim.ProgrammableUpdatable), "Should be ProgrammableUpdatable instance");
		final pu:bh.multianim.ProgrammableUpdatable = cast indicator;
		Assert.equals(4, pu.objects.length, "Should have 4 indicator objects");
	}

	@Test
	public function testMultiNamedGetLabel():Void {
		final mp = createMp();
		final mn = mp.multiNamed.create();
		final label = mn.get_label();
		Assert.notNull(label, "get_label() should return h2d.Object (single-element getter)");
	}

	@Test
	public function testMultiNamedSetVisibility():Void {
		final mp = createMp();
		final mn = mp.multiNamed.create();
		final indicator = mn.get_indicator();
		final pu:bh.multianim.ProgrammableUpdatable = cast indicator;
		indicator.setVisibility(false);
		for (obj in pu.objects) {
			Assert.isFalse(obj.visible, "All indicator objects should be hidden");
		}
		indicator.setVisibility(true);
		for (obj in pu.objects) {
			Assert.isTrue(obj.visible, "All indicator objects should be visible");
		}
	}

	// ==================== MultiNamed: visual — multi-instance ====================

	@Test
	public function test57_CodegenMultiNamed(async:utest.Async):Void {
		var params:Array<Map<String, Dynamic>> = [];
		for (i in 0...4) {
			var p = new Map<String, Dynamic>();
			switch (i) {
				case 0: p.set("status", "idle");
				case 1: p.set("status", "hover");
				case 2: p.set("status", "pressed");
				case 3: p.set("status", "disabled");
			}
			params.push(p);
		}

		multiInstanceMacroTest(57, "codegenMultiNamed", 2.0, 80.0, params, function(i:Int):h2d.Object {
			var mp = createMp();
			return switch (i) {
				case 0: mp.multiNamed.create();
				case 1: mp.multiNamed.createFrom({status: bh.test.MultiProgrammable_MultiNamed.Hover});
				case 2: mp.multiNamed.createFrom({status: bh.test.MultiProgrammable_MultiNamed.Pressed});
				default: mp.multiNamed.createFrom({status: bh.test.MultiProgrammable_MultiNamed.Disabled});
			};
		}, async);
	}

	// ==================== RepeatableDemo: macro comparison ====================

	@Test
	public function test04_RepeatableDemo(async:utest.Async):Void {
		var params:Array<Map<String, Dynamic>> = [];
		for (i in 0...4) {
			var p = new Map<String, Dynamic>();
			switch (i) {
				case 0: p.set("count", 1);
				case 1: p.set("count", 3);
				case 2: p.set("count", 5);
				case 3: p.set("count", 20);
			}
			params.push(p);
		}
		multiInstanceMacroTest(4, "repeatableDemo", 1.0, 90.0, params, function(i:Int):h2d.Object {
			var mp = createMp();
			return switch (i) {
				case 0: mp.repeatableDemo.create(1);
				case 1: mp.repeatableDemo.create(3);
				case 2: mp.repeatableDemo.create(5);
				default: mp.repeatableDemo.create(20);
			};
		}, async);
	}

	// ==================== FlowDemo: macro comparison ====================

	@Test
	public function test06_FlowDemo(async:utest.Async):Void {
		setupTest(6, "flowDemo");
		builderAndMacroScreenshotAndCompare("test/examples/6-flowDemo/flowDemo.manim", "flowDemo",
			() -> createMp().flowDemo.create(), async);
	}

	// ==================== HexGridPixels: macro comparison ====================

	@Test
	public function test01_HexGridPixels(async:utest.Async):Void {
		setupTest(1, "hexGridPixels");
		builderAndMacroScreenshotAndCompare("test/examples/1-hexGridPixels/hexGridPixels.manim", "hexGridPixels",
			() -> createMp().hexGridPixels.create(), async);
	}

	// ==================== TextDemo: macro comparison ====================

	@Test
	public function test02_TextDemo(async:utest.Async):Void {
		setupTest(2, "textDemo");
		builderAndMacroScreenshotAndCompare("test/examples/2-textDemo/textDemo.manim", "textDemo",
			() -> createMp().textDemo.create(), async);
	}

	// ==================== BitmapDemo: macro comparison ====================

	@Test
	public function test03_BitmapDemo(async:utest.Async):Void {
		setupTest(3, "bitmapDemo");
		builderAndMacroScreenshotAndCompare("test/examples/3-bitmapDemo/bitmapDemo.manim", "bitmapDemo",
			() -> createMp().bitmapDemo.create(), async);
	}

	// ==================== LayersDemo: macro comparison ====================

	@Test
	public function test08_LayersDemo(async:utest.Async):Void {
		setupTest(8, "layersDemo");
		builderAndMacroScreenshotAndCompare("test/examples/8-layersDemo/layersDemo.manim", "layersDemo",
			() -> createMp().layersDemo.create(), async);
	}

	// ==================== NinePatchDemo: macro comparison ====================

	@Test
	public function test09_NinePatchDemo(async:utest.Async):Void {
		setupTest(9, "ninePatchDemo");
		builderAndMacroScreenshotAndCompare("test/examples/9-ninePatchDemo/ninePatchDemo.manim", "ninePatchDemo",
			() -> createMp().ninePatchDemo.create(), async);
	}

	// ==================== ReferenceDemo: macro comparison ====================

	@Test
	public function test10_ReferenceDemo(async:utest.Async):Void {
		setupTest(10, "referenceDemo");
		builderAndMacroScreenshotAndCompare("test/examples/10-referenceDemo/referenceDemo.manim", "referenceDemo",
			() -> createMp().referenceDemo.create(), async);
	}

	// ==================== BitmapAlignDemo: macro comparison ====================

	@Test
	public function test11_BitmapAlignDemo(async:utest.Async):Void {
		setupTest(11, "bitmapAlignDemo");
		builderAndMacroScreenshotAndCompare("test/examples/11-bitmapAlignDemo/bitmapAlignDemo.manim", "bitmapAlignDemo",
			() -> createMp().bitmapAlignDemo.create(), async);
	}

	// ==================== LayoutRepeatableDemo: macro comparison ====================

	@Test
	public function test13_LayoutRepeatableDemo(async:utest.Async):Void {
		setupTest(13, "layoutRepeatableDemo");
		builderAndMacroScreenshotAndCompare("test/examples/13-layoutRepeatableDemo/layoutRepeatableDemo.manim", "layoutRepeatableDemo",
			() -> createMp().layoutRepeatableDemo.create(), async);
	}

	// ==================== TileGroupDemo: macro comparison ====================

	@Test
	public function test14_TileGroupDemo(async:utest.Async):Void {
		setupTest(14, "tileGroupDemo");
		builderAndMacroScreenshotAndCompare("test/examples/14-tileGroupDemo/tileGroupDemo.manim", "tileGroupDemo",
			() -> createMp().tileGroupDemo.create(), async, null, null, null, null, DetachReattach);
	}

	// ==================== ConditionalsDemo: macro comparison ====================

	@Test
	public function test18_ConditionalsDemo(async:utest.Async):Void {
		setupTest(18, "conditionalsDemo");
		builderAndMacroScreenshotAndCompare("test/examples/18-conditionalsDemo/conditionalsDemo.manim", "main",
			() -> createMp().conditionalsDemo.create(), async);
	}

	// ==================== TernaryOpDemo: macro comparison ====================

	@Test
	public function test19_TernaryOpDemo(async:utest.Async):Void {
		setupTest(19, "ternaryOpDemo");
		builderAndMacroScreenshotAndCompare("test/examples/19-ternaryOpDemo/ternaryOpDemo.manim", "ternaryOpDemo",
			() -> createMp().ternaryOpDemo.create(), async);
	}

	// ==================== GraphicsDemo: macro comparison ====================

	@Test
	public function test20_GraphicsDemo(async:utest.Async):Void {
		setupTest(20, "graphicsDemo");
		builderAndMacroScreenshotAndCompare("test/examples/20-graphicsDemo/graphicsDemo.manim", "graphicsDemo",
			() -> createMp().graphicsDemo.create(), async);
	}

	// ==================== Repeatable2dDemo: macro comparison ====================

	@Test
	public function test21_Repeatable2dDemo(async:utest.Async):Void {
		setupTest(21, "repeatable2dDemo");
		builderAndMacroScreenshotAndCompare("test/examples/21-repeatable2dDemo/repeatable2dDemo.manim", "repeatable2dDemo",
			() -> createMp().repeatable2dDemo.create(), async);
	}

	// ==================== AtlasDemo: macro comparison ====================

	@Test
	public function test23_AtlasDemo(async:utest.Async):Void {
		setupTest(23, "atlasDemo");
		builderAndMacroScreenshotAndCompare("test/examples/23-atlasDemo/atlasDemo.manim", "atlasDemo",
			() -> createMp().atlasDemo.create(), async);
	}

	// ==================== FontShowcase: macro comparison ====================

	@Test
	public function test26_FontShowcase(async:utest.Async):Void {
		setupTest(26, "fontShowcase");
		builderAndMacroScreenshotAndCompare("test/examples/26-fontShowcase/fontShowcase.manim", "fontShowcase",
			() -> createMp().fontShowcase.create(), async);
	}

	// ==================== ScalePositionDemo: macro comparison ====================

	@Test
	public function test27_ScalePositionDemo(async:utest.Async):Void {
		setupTest(27, "scalePositionDemo");
		builderAndMacroScreenshotAndCompare("test/examples/27-scalePositionDemo/scalePositionDemo.manim", "scalePositionDemo",
			() -> createMp().scalePositionDemo.create(), async);
	}

	// ==================== ElseDefaultDemo: macro comparison ====================

	@Test
	public function test31_ElseDefaultDemo(async:utest.Async):Void {
		setupTest(31, "elseDefaultDemo");
		builderAndMacroScreenshotAndCompare("test/examples/31-elseDefaultDemo/elseDefaultDemo.manim", "elseDefaultDemo",
			() -> createMp().elseDefaultDemo.create(), async);
	}

	// ==================== StateAnimDemo: macro comparison ====================

	@Test
	public function test05_StateAnimDemo(async:utest.Async):Void {
		setupTest(5, "stateAnimDemo");
		VisualTestBase.pendingVisualTests++;
		async.setTimeout(15000);

		final animFilePath = "test/examples/5-stateAnimDemo/stateAnimDemo.manim";
		final sizeX = 1280;
		final sizeY = 720;

		// Phase 1: builder — build, freeze AnimSMs, screenshot
		clearScene();
		var builderResult = buildAndAddToScene(animFilePath, "stateAnimDemo");
		if (builderResult == null) {
			Assert.fail("Failed to build stateAnimDemo from builder");
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		for (a in findAllAnimSM(builderResult.object))
			a.externallyDriven = true;

		var orderIdx = HtmlReportGenerator.reserveOrderIndex();
		var builderRaw = captureScreenshotRaw(sizeX, sizeY);

		// Phase 2: macro — create, freeze AnimSMs, screenshot
		clearScene();
		var macroRoot = createMp().stateAnimDemo.create();
		s2d.addChild(macroRoot);

		for (a in findAllAnimSM(macroRoot))
			a.externallyDriven = true;

		if (testTitle != null && testTitle.length > 0)
			addTitleOverlay();

		var macroRaw = captureScreenshotRaw(sizeX, sizeY);
		Assert.pass();
		enqueueBuilderAndMacro(builderRaw, macroRaw, 1.0, 1.0, orderIdx);

		VisualTestBase.pendingVisualTests--;
		async.done();
	}

	// ==================== PaletteDemo: macro comparison ====================

	@Test
	public function test07_PaletteDemo(async:utest.Async):Void {
		setupTest(7, "paletteDemo");
		builderAndMacroScreenshotAndCompare("test/examples/7-paletteDemo/paletteDemo.manim", "paletteDemo",
			() -> createMp().paletteDemo.create(), async);
	}

	// ==================== UpdatableDemo: macro comparison ====================

	@Test
	public function test12_UpdatableDemo(async:utest.Async):Void {
		setupTest(12, "updatableDemo");
		builderAndMacroScreenshotAndCompare("test/examples/12-updatableDemo/updatableDemo.manim", "updatableDemo",
			() -> createMp().updatableDemo.create(), async);
	}

	// ==================== StateAnimConstructDemo: macro comparison ====================

	@Test
	public function test15_StateAnimConstructDemo(async:utest.Async):Void {
		setupTest(15, "stateAnimConstructDemo");
		builderAndMacroScreenshotAndCompare("test/examples/15-stateAnimConstructDemo/stateAnimConstructDemo.manim", "stateAnimConstructDemo",
			() -> createMp().stateAnimConstructDemo.create(), async);
	}

	// ==================== DivModDemo: macro comparison ====================

	@Test
	public function test16_DivModDemo(async:utest.Async):Void {
		setupTest(16, "divModDemo");
		builderAndMacroScreenshotAndCompare("test/examples/16-divModDemo/divModDemo.manim", "divModDemo",
			() -> createMp().divModDemo.create(), async);
	}

	// ==================== TilesIteration: macro comparison ====================

	@Test
	public function test22_TilesIteration(async:utest.Async):Void {
		setupTest(22, "tilesIteration");
		builderAndMacroScreenshotAndCompare("test/examples/22-tilesIteration/tilesIteration.manim", "tilesIteration",
			() -> createMp().tilesIteration.create(), async);
	}

	// ==================== NamedFilterParams: macro comparison ====================

	@Test
	public function test32_NamedFilterParams(async:utest.Async):Void {
		setupTest(32, "namedFilterParams");
		builderAndMacroScreenshotAndCompare("test/examples/32-namedFilterParams/namedFilterParams.manim", "namedFilterParams",
			() -> createMp().namedFilterParams.create(), async, 1280, 720, 1.0, 0.999);
	}

	// ==================== InlineAtlas2Demo: macro comparison ====================
	// Custom flow to freeze AnimSMs for deterministic stateanim construct screenshots.

	@Test
	public function test33_InlineAtlas2Demo(async:utest.Async):Void {
		setupTest(33, "inlineAtlas2Demo");
		VisualTestBase.pendingVisualTests++;
		async.setTimeout(15000);

		final animFilePath = "test/examples/33-inlineAtlas2Demo/inlineAtlas2Demo.manim";
		final sizeX = 1280;
		final sizeY = 720;

		// Phase 1: builder — build, freeze AnimSMs, screenshot
		clearScene();
		var builderResult = buildAndAddToScene(animFilePath, "inlineAtlas2Demo");
		if (builderResult == null) {
			Assert.fail("Failed to build inlineAtlas2Demo from builder");
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		for (a in findAllAnimSM(builderResult.object))
			a.externallyDriven = true;

		var orderIdx = HtmlReportGenerator.reserveOrderIndex();
		var builderRaw = captureScreenshotRaw(sizeX, sizeY);

		// Phase 2: macro — create, freeze AnimSMs, screenshot
		clearScene();
		var macroRoot = createMp().inlineAtlas2Demo.create();
		s2d.addChild(macroRoot);

		for (a in findAllAnimSM(macroRoot))
			a.externallyDriven = true;

		if (testTitle != null && testTitle.length > 0)
			addTitleOverlay();

		var macroRaw = captureScreenshotRaw(sizeX, sizeY);
		Assert.pass();
		enqueueBuilderAndMacro(builderRaw, macroRaw, 1.0, 1.0, orderIdx);

		VisualTestBase.pendingVisualTests--;
		async.done();
	}

	// ==================== MaskDemo: macro comparison ====================

	@Test
	public function test34_MaskDemo(async:utest.Async):Void {
		setupTest(34, "maskDemo");
		builderAndMacroScreenshotAndCompare("test/examples/34-maskDemo/maskDemo.manim", "maskDemo",
			() -> createMp().maskDemo.create(), async);
	}

	// ==================== ApplyDemo: macro comparison ====================

	@Test
	public function test17_ApplyDemo(async:utest.Async):Void {
		setupTest(17, "applyDemo");
		builderAndMacroScreenshotAndCompare("test/examples/17-applyDemo/applyDemo.manim", "applyDemo",
			() -> createMp().applyDemo.create(), async);
	}

	// ==================== AutotileCross: macro comparison ====================

	@Test
	public function test24_AutotileCross(async:utest.Async):Void {
		setupTest(24, "autotileCross");
		VisualTestBase.pendingVisualTests++;
		async.setTimeout(15000);
		final animFilePath = "test/examples/24-autotileCross/autotileCross.manim";
		final scale = 4.0;
		final threshold = 1.0;
		final autotileConfigs:Array<{name:String, grid:Array<Array<Int>>, x:Float, y:Float, background:Bool}> = [
			{name: "crossColored", grid: AutotileTestHelper.SIMPLE_RECT_GRID, x: 80.0, y: 376.0, background: false},
			{name: "crossWater", grid: AutotileTestHelper.SIMPLE_RECT_GRID, x: 520.0, y: 376.0, background: true}
		];

		// Phase 1: builder + autotile grids
		clearScene();
		var result = buildAndAddToScene(animFilePath, "autotileCross", scale);
		if (result == null) {
			Assert.fail('Failed to build "autotileCross"');
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}
		addAutotileOverlays(animFilePath, autotileConfigs, scale);

		var orderIdx = HtmlReportGenerator.reserveOrderIndex();
		var builderRaw = captureScreenshotRaw(1280, 720);

		// Phase 2: macro + autotile grids
		clearScene();
		var macroRoot = createMp().autotileCross.create();
		macroRoot.setScale(scale);
		s2d.addChild(macroRoot);
		addAutotileOverlays(animFilePath, autotileConfigs, scale);
		if (testTitle != null && testTitle.length > 0) addTitleOverlay();

		var macroRaw = captureScreenshotRaw(1280, 720);
		Assert.pass();
		enqueueBuilderAndMacro(builderRaw, macroRaw, threshold, threshold, orderIdx);

		VisualTestBase.pendingVisualTests--;
		async.done();
	}

	// ==================== AutotileBlob47: macro comparison ====================

	@Test
	public function test25_AutotileBlob47(async:utest.Async):Void {
		setupTest(25, "autotileBlob47");
		VisualTestBase.pendingVisualTests++;
		async.setTimeout(15000);
		final animFilePath = "test/examples/25-autotileBlob47/autotileBlob47.manim";
		final scale = 2.0;
		final threshold = 1.0;
		final autotileConfigs:Array<{name:String, grid:Array<Array<Int>>, x:Float, y:Float, background:Bool}> = [
			{name: "blob47Colored", grid: AutotileTestHelper.BLOB47_ALL_TILES_GRID, x: 40.0, y: 326.0, background: false},
			{name: "blob47Water", grid: AutotileTestHelper.BLOB47_ALL_TILES_GRID, x: 684.0, y: 326.0, background: true}
		];

		// Phase 1: builder + autotile grids
		clearScene();
		var result = buildAndAddToScene(animFilePath, "autotileBlob47", scale);
		if (result == null) {
			Assert.fail('Failed to build "autotileBlob47"');
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}
		addAutotileOverlays(animFilePath, autotileConfigs, scale);

		var orderIdx = HtmlReportGenerator.reserveOrderIndex();
		var builderRaw = captureScreenshotRaw(1280, 720);

		// Phase 2: macro + autotile grids
		clearScene();
		var macroRoot = createMp().autotileBlob47.create();
		macroRoot.setScale(scale);
		s2d.addChild(macroRoot);
		addAutotileOverlays(animFilePath, autotileConfigs, scale);
		if (testTitle != null && testTitle.length > 0) addTitleOverlay();

		var macroRaw = captureScreenshotRaw(1280, 720);
		Assert.pass();
		enqueueBuilderAndMacro(builderRaw, macroRaw, threshold, threshold, orderIdx);

		VisualTestBase.pendingVisualTests--;
		async.done();
	}

	// ==================== AutotileDemoSyntax: macro comparison ====================

	@Test
	public function test28_AutotileDemoSyntax(async:utest.Async):Void {
		setupTest(28, "autotileDemoSyntax");
		VisualTestBase.pendingVisualTests++;
		async.setTimeout(15000);
		final animFilePath = "test/examples/28-autotileDemoSyntax/autotileDemoSyntax.manim";
		final scale = 1.0;
		final threshold = 1.0;
		final autotileConfigs:Array<{name:String, grid:Array<Array<Int>>, x:Float, y:Float, background:Bool}> = [
			{name: "simple13Demo", grid: AutotileTestHelper.SIMPLE_RECT_GRID, x: 400.0, y: 100.0, background: false}
		];

		// Phase 1: builder + autotile grids
		clearScene();
		var result = buildAndAddToScene(animFilePath, "autotileDemoSyntax", scale);
		if (result == null) {
			Assert.fail('Failed to build "autotileDemoSyntax"');
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}
		addAutotileOverlays(animFilePath, autotileConfigs, scale);

		var orderIdx = HtmlReportGenerator.reserveOrderIndex();
		var builderRaw = captureScreenshotRaw(1280, 720);

		// Phase 2: macro + autotile grids
		clearScene();
		var macroRoot = createMp().autotileDemoSyntax.create();
		macroRoot.setScale(scale);
		s2d.addChild(macroRoot);
		addAutotileOverlays(animFilePath, autotileConfigs, scale);
		if (testTitle != null && testTitle.length > 0) addTitleOverlay();

		var macroRaw = captureScreenshotRaw(1280, 720);
		Assert.pass();
		enqueueBuilderAndMacro(builderRaw, macroRaw, threshold, threshold, orderIdx);

		VisualTestBase.pendingVisualTests--;
		async.done();
	}

	// ==================== ForgottenPlainsTerrain: macro comparison ====================

	@Test
	public function test29_ForgottenPlainsTerrain(async:utest.Async):Void {
		setupTest(29, "forgottenPlainsTerrain");
		VisualTestBase.pendingVisualTests++;
		async.setTimeout(15000);
		final animFilePath = "test/examples/29-forgottenPlainsTerrain/forgottenPlainsTerrain.manim";
		final scale = 4.0;
		final threshold = 1.0;
		final autotileConfigs:Array<{name:String, grid:Array<Array<Int>>, x:Float, y:Float, background:Bool}> = [
			{name: "dirtTerrain", grid: AutotileTestHelper.CROSS_HOLE_GRID, x: 40.0, y: 360.0, background: false},
			{name: "dirtDemo", grid: AutotileTestHelper.CROSS_HOLE_GRID, x: 320.0, y: 360.0, background: false}
		];

		// Phase 1: builder + autotile grids
		clearScene();
		var result = buildAndAddToScene(animFilePath, "forgottenPlainsTerrain", scale);
		if (result == null) {
			Assert.fail('Failed to build "forgottenPlainsTerrain"');
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}
		addAutotileOverlays(animFilePath, autotileConfigs, scale);

		var orderIdx = HtmlReportGenerator.reserveOrderIndex();
		var builderRaw = captureScreenshotRaw(1280, 720);

		// Phase 2: macro + autotile grids
		clearScene();
		var macroRoot = createMp().forgottenPlainsTerrain.create();
		macroRoot.setScale(scale);
		s2d.addChild(macroRoot);
		addAutotileOverlays(animFilePath, autotileConfigs, scale);
		if (testTitle != null && testTitle.length > 0) addTitleOverlay();

		var macroRaw = captureScreenshotRaw(1280, 720);
		Assert.pass();
		enqueueBuilderAndMacro(builderRaw, macroRaw, threshold, threshold, orderIdx);

		VisualTestBase.pendingVisualTests--;
		async.done();
	}

	// ==================== Blob47Fallback: macro comparison ====================

	@Test
	public function test30_Blob47Fallback(async:utest.Async):Void {
		setupTest(30, "blob47Fallback");
		VisualTestBase.pendingVisualTests++;
		async.setTimeout(15000);
		final animFilePath = "test/examples/30-blob47Fallback/blob47Fallback.manim";
		final scale = 2.0;
		final threshold = 1.0;
		final autotileConfigs:Array<{name:String, grid:Array<Array<Int>>, x:Float, y:Float, background:Bool}> = [
			{name: "blob47Demo", grid: AutotileTestHelper.BLOB47_ALL_TILES_GRID, x: 20.0, y: 304.0, background: false},
			{name: "blob47Dirt", grid: AutotileTestHelper.BLOB47_ALL_TILES_GRID, x: 320.0, y: 304.0, background: false}
		];

		// Phase 1: builder + autotile grids
		clearScene();
		var result = buildAndAddToScene(animFilePath, "blob47Fallback", scale);
		if (result == null) {
			Assert.fail('Failed to build "blob47Fallback"');
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}
		addAutotileOverlays(animFilePath, autotileConfigs, scale);

		var orderIdx = HtmlReportGenerator.reserveOrderIndex();
		var builderRaw = captureScreenshotRaw(1280, 720);

		// Phase 2: macro + autotile grids
		clearScene();
		var macroRoot = createMp().blob47Fallback.create();
		macroRoot.setScale(scale);
		s2d.addChild(macroRoot);
		addAutotileOverlays(animFilePath, autotileConfigs, scale);
		if (testTitle != null && testTitle.length > 0) addTitleOverlay();

		var macroRaw = captureScreenshotRaw(1280, 720);
		Assert.pass();
		enqueueBuilderAndMacro(builderRaw, macroRaw, threshold, threshold, orderIdx);

		VisualTestBase.pendingVisualTests--;
		async.done();
	}

	// ==================== AnimLayers: layers in .anim ====================

	@Test
	public function test154_AnimLayers(async:utest.Async):Void {
		simpleMacroTest(154, "animLayers", () -> createMp().animLayers.create(), async, null, null, 4.0);
	}

	// ==================== A stateanim held at a frame; layers left out; a construct's built names ====================

	@Test
	public function test174_StateAnimFrame(async:utest.Async):Void {
		simpleMacroTest(174, "stateAnimFrame", () -> createMp().stateAnimFrame.create(), async, null, null, 3.0);
	}

	@Test
	public function test175_StateAnimHide(async:utest.Async):Void {
		simpleMacroTest(175, "stateAnimHide", () -> createMp().stateAnimHide.create(), async, null, null, 3.0);
	}

	@Test
	public function test176_StateAnimConstructName(async:utest.Async):Void {
		simpleMacroTest(176, "stateAnimConstructName", () -> createMp().stateAnimConstructName.create(), async, null, null, 4.0);
	}

	// ==================== Tilemap: tilesets and tile maps ====================

	@Test
	public function test155_Tilemap(async:utest.Async):Void {
		simpleMacroTest(155, "tilemap", () -> createMp().tilemapDemo.create(), async, "tilemapDemo", null, 4.0);
	}

	@Test
	public function test168_TilemapGrids(async:utest.Async):Void {
		simpleMacroTest(168, "tilemapGrids", () -> createMp().tilemapGrids.create(), async, "tilemapGrids");
	}

	@Test
	public function test169_TilemapLifted(async:utest.Async):Void {
		simpleMacroTest(169, "tilemapLifted", () -> createMp().tilemapLifted.create(), async, "tilemapLifted");
	}

	// A coast from land to shallows on the sea, without and with `ignore: sea`: a band one cell wide gets its coast
	@Test
	public function test170_TilemapIgnore(async:utest.Async):Void {
		simpleMacroTest(170, "tilemapIgnore", () -> createMp().tilemapIgnore.create(), async, "tilemapIgnore", null, 4.0);
	}

	// A sunken floor's rim drawn on the dirt around it (a transition from the floor below), and beside grass with ignore:
	@Test
	public function test171_TilemapSunkenFloor(async:utest.Async):Void {
		simpleMacroTest(171, "tilemapSunkenFloor", () -> createMp().tilemapSunkenFloor.create(), async, "tilemapSunkenFloor", null, 4.0);
	}

	@Test
	public function test177_TilemapSideCells(async:utest.Async):Void {
		simpleMacroTest(177, "tilemapSideCells", () -> createMp().tilemapSideCells.create(), async, "tilemapSideCells", null, 4.0);
	}

	@Test
	public function test178_TilemapSideCellsLifted(async:utest.Async):Void {
		simpleMacroTest(178, "tilemapSideCellsLifted", () -> createMp().tilemapSideCellsLifted.create(), async, "tilemapSideCellsLifted");
	}

	// A tall wall drawn among the figures (draw: sorted) with tileOffset on the square grid
	@Test
	public function test181_TilemapSorted(async:utest.Async):Void {
		simpleMacroTest(181, "tilemapSorted", () -> createMp().tilemapSorted.create(), async, "tilemapSorted", null, 4.0);
	}

	// ==================== RPG Maker autotiles: a dungeon room from a real VX Ace A4 sheet (CC0) ====================

	@Test
	public function test184_RpgmakerAutotile(async:utest.Async):Void {
		simpleMacroTest(184, "rpgmakerAutotile", () -> createMp().rpgmakerAutotile.create(), async, "rpgmakerAutotile", null, 2.0);
	}

	@Test
	public function test186_ColourAlpha(async:utest.Async):Void {
		simpleMacroTest(186, "colourAlpha", () -> createMp().colourAlpha.create(), async, "colourAlpha", null, 4.0);
	}

	// A root `programmable tilegroup`, baked into one TileGroup by both backends (CG-24)
	@Test
	public function test188_RootTileGroup(async:utest.Async):Void {
		simpleMacroTest(188, "rootTileGroup", () -> createMp().rootTileGroup.create(), async, "rootTileGroup", null, 4.0);
	}

	// Shapes with an `edge:` (rough outline, fringe tufts), drawn by RoughEdge in both backends
	@Test
	public function test189_RoughEdges(async:utest.Async):Void {
		simpleMacroTest(189, "roughEdges", () -> createMp().roughEdges.create(), async, "roughEdges", null, 4.0);
	}

	// ==================== AutotilePartial: corner and connect16 sets with pieces missing ====================

	@Test
	public function test190_AutotilePartial(async:utest.Async):Void {
		simpleMacroTest(190, "autotilePartial", () -> createMp().autotilePartial.create(), async, "autotilePartial", null, 1.0);
	}

	// ==================== TilemapTerrainOffset: a terrain moved by its own offset, not the tileset's ====================

	@Test
	public function test191_TilemapTerrainOffset(async:utest.Async):Void {
		simpleMacroTest(191, "tilemapTerrainOffset", () -> createMp().tilemapTerrainOffset.create(), async, "tilemapTerrainOffset", null, 4.0);
	}

	// ==================== TilemapRiseCorners: wedges past a side's ends, ends against higher ground ====================

	@Test
	public function test192_TilemapRiseCorners(async:utest.Async):Void {
		simpleMacroTest(192, "tilemapRiseCorners", () -> createMp().tilemapRiseCorners.create(), async, "tilemapRiseCorners", null, 4.0);
	}

	// ==================== TilemapRamps: stairs put in the levels rows, in the side's place ====================

	@Test
	public function test193_TilemapRamps(async:utest.Async):Void {
		simpleMacroTest(193, "tilemapRamps", () -> createMp().tilemapRamps.create(), async, "tilemapRamps", null, 4.0);
	}

	/** A fence on the corners between cells (a layer `on: corners`, a cell drawn by a connect16 autotile), with a set without ends, and the same on cells. **/
	@Test
	public function test194_TilemapFences(async:utest.Async):Void {
		simpleMacroTest(194, "tilemapFences", () -> createMp().tilemapFences.create(), async, "tilemapFences", null, 3.0);
	}

	/** hex64 sheets numbered as their pack numbers them (`sides:`), a grass island in water on pointy and on flat hexes. **/
	@Test
	public function test195_AutotileHexSides(async:utest.Async):Void {
		simpleMacroTest(195, "autotileHexSides", () -> createMp().autotileHexSides.create(), async, "autotileHexSides", null, 3.0);
	}

	/** Walls one cell thick with a brick face: a level whose edge is a connect16 wall top, its rise the face, inner ends against a wall going down. **/
	@Test
	public function test196_TilemapWallFaces(async:utest.Async):Void {
		simpleMacroTest(196, "tilemapWallFaces", () -> createMp().tilemapWallFaces.create(), async, "tilemapWallFaces", null, 2.0);
	}

	/** A cross autotile without its inner corners (`allowPartialMapping`): a raised level's edge from a pack's 3x3 top, an L, a U and a ring. **/
	@Test
	public function test197_AutotileCrossPartial(async:utest.Async):Void {
		simpleMacroTest(197, "autotileCrossPartial", () -> createMp().autotileCrossPartial.create(), async, "autotileCrossPartial", null, 3.0);
	}

	/** A raised level's corners cut on a slant (`cut`): 45° corners, a diamond of staircases, a hill with 2:1 slopes, faces slanted under them. **/
	@Test
	public function test198_TilemapCutCorners(async:utest.Async):Void {
		simpleMacroTest(198, "tilemapCutCorners", () -> createMp().tilemapCutCorners.create(), async, "tilemapCutCorners", null, 2.0);
	}

	/** Bridges between two plateaus over a river (`bridge`): planks east-west with legs under, stone two rows wide with arches, planks north-south to an island. **/
	@Test
	public function test199_TilemapBridges(async:utest.Async):Void {
		simpleMacroTest(199, "tilemapBridges", () -> createMp().tilemapBridges.create(), async, "tilemapBridges", null, 2.0);
	}

	/** A layer of cells placed by rules off the terrain (`rule { }`): reeds and lilies in the water, rocks along the shore, trees and flowers on the grass, a sign of the map's own. **/
	@Test
	public function test200_TilemapRules(async:utest.Async):Void {
		simpleMacroTest(200, "tilemapRules", () -> createMp().tilemapRules.create(), async, "tilemapRules", null, 2.0);
	}

	/** A layer's cells flipped and turned by its legend (`"q": trackBend rot90`): a loop of track from two pieces, signs, logs and trees each turned another way. **/
	@Test
	public function test201_TilemapTurns(async:utest.Async):Void {
		simpleMacroTest(201, "tilemapTurns", () -> createMp().tilemapTurns.create(), async, "tilemapTurns", null, 3.0);
	}

	/** Layers at their own speed (`parallax:`) and moved (`offset:`): one map drawn as it stands and 160 px on, its clouds and their shadows moved half as far. **/
	@Test
	public function test202_TilemapParallax(async:utest.Async):Void {
		simpleMacroTest(202, "tilemapParallax", () -> createMp().tilemapParallax.create(), async, "tilemapParallax", null, 2.0);
	}

	/** One map drawn from two tilesets (`tileset: meadow, marsh`): the marsh's mud and pond over the meadow's grass, its reeds and lilies from its own sheet. **/
	@Test
	public function test203_TilemapTilesets(async:utest.Async):Void {
		simpleMacroTest(203, "tilemapTilesets", () -> createMp().tilemapTilesets.create(), async, "tilemapTilesets", null, 2.0);
	}

	/** A map seen from the side, decorated by rules that read one neighbour (`on: none  below: grass`, `above:`, `not left:`): flowers on the ground, reeds hung under ledges, lilies on the pool, signs at the tops' right ends. **/
	@Test
	public function test204_TilemapSideRules(async:utest.Async):Void {
		simpleMacroTest(204, "tilemapSideRules", () -> createMp().tilemapSideRules.create(), async, "tilemapSideRules", null, 2.0);
	}

	/** Conditions on an expression of loop variables (`@($b % 2 == 0)`), in a fixed repeat and one a parameter counts. **/
	@Test
	public function test216_LoopConditionExpr(async:utest.Async):Void {
		simpleMacroTest(216, "loopConditionExpr", () -> createMp().loopConditionExpr.create(), async, "loopConditionExpr", null, 4.0);
	}

	/** `flipX:`/`flipY:` and `@flipX`/`@flipY` (a bitmap mirrored where it is drawn, a group about its origin) and `scale: sx, sy`. **/
	@Test
	public function test217_FlipAndScaleXY(async:utest.Async):Void {
		simpleMacroTest(217, "flipAndScaleXY", () -> createMp().flipAndScaleXY.create(), async, "flipAndScaleXY", null, 4.0);
	}

	/** A flip on a scale a parameter gives follows the parameter, in both backends; a mirrored bitmap keeps its box. **/
	@Test
	public function testFlipFollowsAParameterScaleInBothBackends():Void {
		final builder = BuilderTestBase.builderFromFile("test/examples/217-flipAndScaleXY/flipAndScaleXY.manim");
		final built = builder.buildWithParameters("flipAndScaleXY", new Map(), null, null, true);
		built.setParameter("s", 2.0);
		final codegen = createMp().flipAndScaleXY.create();
		codegen.setParameter("s", 2.0);
		for (pair in [{name: "builder", root: built.object}, {name: "codegen", root: codegen.getRoot()}]) {
			final scaled:Array<h2d.Object> = [];
			final mirrored:Array<bh.base.FramedBitmap> = [];
			walkObjects(pair.root, o -> {
				if (o.scaleX == 2.0 && o.scaleY == -2.0) scaled.push(o);
				final fb = Std.downcast(o, bh.base.FramedBitmap);
				if (fb != null && @:privateAccess (fb.mirrorX || fb.mirrorY)) mirrored.push(fb);
			});
			Assert.equals(1, scaled.length, pair.name + ": the group flipped top to bottom on scale $s");
			Assert.equals(6, mirrored.length, pair.name + ": every flipped bitmap mirrors its picture (3 written, 3 in the repeat)");
			for (fb in mirrored) {
				Assert.equals(1.0, fb.scaleX, pair.name + ": a mirrored bitmap is not scaled");
				final b = fb.getBounds(fb);
				Assert.equals(fb.tile.dx, b.xMin, pair.name + ": a mirrored bitmap keeps its box");
			}
		}
	}

	static function walkObjects(o:h2d.Object, f:h2d.Object -> Void):Void {
		f(o);
		for (c in o) walkObjects(c, f);
	}

	// ==================== NinePatchModes: the same cell tiled beside stretched; frames ====================

	@Test
	public function test157_NinePatchModes(async:utest.Async):Void {
		simpleMacroTest(157, "ninePatchModes", () -> createMp().ninePatchModes.create(), async);
	}

	// ==================== Shaders: every one of the engine's, at a fixed time ====================

	@Test
	public function test166_Shaders(async:utest.Async):Void {
		// A moving shader draws the same each run: the time a capture is taken at
		bh.base.ShaderClock.fixed = 1.25;
		// 0.9999: CI's software renderer (llvmpipe) lights a few one-pixel stars a little differently (7 of 921600)
		simpleMacroTest(166, "shaders", () -> createMp().shaders.create(), async, null, null, 1.0, 0.9999);
	}

	@Test
	public function testGeneratedTilemapIsATileMap():Void {
		final root = createMp().tilemapDemo.create();
		var found:Null<bh.base.TileMap> = null;
		function walk(o:h2d.Object)
			for (child in o) {
				if (Std.isOfType(child, bh.base.TileMap)) found = cast child;
				walk(child);
			}
		walk(root);
		Assert.notNull(found, "tilemap(name) is a bh.base.TileMap, with its API");
		Assert.equals("grass", found.terrainAt(0, 0));
	}

	// ==================== AutotileCorner: macro comparison ====================

	@Test
	public function test153_AutotileCorner(async:utest.Async):Void {
		setupTest(153, "autotileCorner");
		VisualTestBase.pendingVisualTests++;
		async.setTimeout(15000);
		final animFilePath = "test/examples/153-autotileCorner/autotileCorner.manim";
		final scale = 2.0;
		final threshold = 1.0;
		// Terrain sits 4px (.manim units) inside each background so the half-tile overhang shows.
		final autotileConfigs:Array<{name:String, grid:Array<Array<Int>>, x:Float, y:Float, background:Bool}> = [
			{name: "cornerDemo", grid: AutotileTestHelper.EDGE_CASES_GRID, x: 28.0, y: 168.0, background: false},
			{name: "dirtCorner", grid: AutotileTestHelper.EDGE_CASES_GRID, x: 328.0, y: 168.0, background: false},
			{name: "dirtCorner", grid: AutotileTestHelper.BLOB47_ALL_TILES_GRID, x: 628.0, y: 168.0, background: false}
		];

		// Phase 1: builder + autotile grids
		clearScene();
		var result = buildAndAddToScene(animFilePath, "autotileCorner", scale);
		if (result == null) {
			Assert.fail('Failed to build "autotileCorner"');
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}
		addAutotileOverlays(animFilePath, autotileConfigs, scale);

		var orderIdx = HtmlReportGenerator.reserveOrderIndex();
		var builderRaw = captureScreenshotRaw(1280, 720);

		// Phase 2: macro + autotile grids
		clearScene();
		var macroRoot = createMp().autotileCorner.create();
		macroRoot.setScale(scale);
		s2d.addChild(macroRoot);
		addAutotileOverlays(animFilePath, autotileConfigs, scale);
		if (testTitle != null && testTitle.length > 0) addTitleOverlay();

		var macroRaw = captureScreenshotRaw(1280, 720);
		Assert.pass();
		enqueueBuilderAndMacro(builderRaw, macroRaw, threshold, threshold, orderIdx);

		VisualTestBase.pendingVisualTests--;
		async.done();
	}

	// ==================== Autotile helper ====================

	/** Add autotile grids to the current scene with optional black backgrounds. */
	private function addAutotileOverlays(animFilePath:String,
			autotiles:Array<{name:String, grid:Array<Array<Int>>, x:Float, y:Float, background:Bool}>,
			scale:Float):Void {
		for (autotile in autotiles) {
			if (autotile.background) {
				var gridWidth = autotile.grid[0].length;
				var gridHeight = autotile.grid.length;
				var bgWidth = Std.int(gridWidth * 16 * scale);
				var bgHeight = Std.int(gridHeight * 16 * scale);
				var bg = new h2d.Bitmap(h2d.Tile.fromColor(0x000000, bgWidth, bgHeight), s2d);
				bg.x = autotile.x;
				bg.y = autotile.y;
			}
			autotileHelper.buildAutotileAndAddToScene(animFilePath, autotile.name, autotile.grid, autotile.x, autotile.y, scale);
		}
	}

	// ==================== MultiProgrammable factory: unit tests ====================

	@Test
	public function testMultiProgrammableButton():Void {
		final multi = createMp();
		final btn = multi.button.create();
		Assert.notNull(btn, "button.create() should return instance");
		Assert.isTrue(btn.numChildren > 0, "Button should have children");
	}

	@Test
	public function testMultiProgrammableHealthbar():Void {
		final multi = createMp();
		final hb = multi.healthbar.create();
		Assert.notNull(hb, "healthbar.create() should return instance");
		Assert.isTrue(hb.numChildren > 0, "Healthbar should have children");

		hb.setHealth(50);
		final textEl = findTextChild(hb);
		if (textEl != null)
			Assert.equals("50", textEl.text);
	}

	// ==================== Easing & Curves: macro codegen (3-image) ====================

	@Test
	public function test58_EasingCurvesDemo(async:utest.Async):Void {
		setupTest(58, "easingCurvesDemo");
		VisualTestBase.pendingVisualTests++;
		async.setTimeout(15000);

		final animFilePath = "test/examples/58-easingCurvesDemo/easingCurvesDemo.manim";
		final sizeX = 1280;
		final sizeY = 720;
		final curveNames = [
			"linear", "easeInQuad", "easeOutQuad", "easeInOutCubic",
			"easeOutBounce", "easeOutElastic", "easeInBack", "easeOutBack", "customPoints"
		];
		final pathNames = ["arc", "bezierS", "zigzag"];

		// Phase 1: builder — load .manim, draw curves/paths with dots
		clearScene();
		try {
			final fileContent = byte.ByteData.ofString(sys.io.File.getContent(animFilePath));
			final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
			final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, animFilePath);

			final curves = builder.getCurves();
			final paths = builder.getPaths();
			final pathMap = new Map<String, bh.paths.MultiAnimPaths.Path>();
			for (name in pathNames) pathMap.set(name, paths.getPath(name));

			final g = new h2d.Graphics(s2d);
			final font = loader.loadFont("m3x6");

			drawEasingCurvesVisualization(g, font, curves, curveNames, s2d);
			drawPathVisualization(g, font, pathMap, pathNames, s2d);
			drawNormalizationVisualization(g, font, paths, s2d);

			if (testTitle != null && testTitle.length > 0) addTitleOverlay();
		} catch (e:Dynamic) {
			var msg = 'Builder threw: $e';
			reportBuildFailure(msg);
			Assert.fail(msg);
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		var orderIdx = HtmlReportGenerator.reserveOrderIndex();
		var builderRaw:Null<ImageProcessingPool.RawPixels> = null;
		try {
			builderRaw = captureScreenshotRaw(sizeX, sizeY);
		} catch (e:Dynamic) {
			Assert.fail('Builder screenshot threw: $e');
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		// Phase 2: macro — use generated factory methods
		clearScene();
		try {
			final mp = createMp();
			final g = new h2d.Graphics(s2d);
			final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
			final font = loader.loadFont("m3x6");

			// Initialize the builder (needed for path/curve methods that delegate to it)
			mp.easingCurves.create();

			// Get curves via macro-generated methods
			final macroCurves = new Map<String, bh.paths.Curve.ICurve>();
			macroCurves.set("linear", mp.easingCurves.getCurve_linear());
			macroCurves.set("easeInQuad", mp.easingCurves.getCurve_easeInQuad());
			macroCurves.set("easeOutQuad", mp.easingCurves.getCurve_easeOutQuad());
			macroCurves.set("easeInOutCubic", mp.easingCurves.getCurve_easeInOutCubic());
			macroCurves.set("easeOutBounce", mp.easingCurves.getCurve_easeOutBounce());
			macroCurves.set("easeOutElastic", mp.easingCurves.getCurve_easeOutElastic());
			macroCurves.set("easeInBack", mp.easingCurves.getCurve_easeInBack());
			macroCurves.set("easeOutBack", mp.easingCurves.getCurve_easeOutBack());
			macroCurves.set("customPoints", mp.easingCurves.getCurve_customPoints());
			drawEasingCurvesVisualization(g, font, macroCurves, curveNames, s2d);

			// Get paths via macro-generated methods
			final macroPathMap = new Map<String, bh.paths.MultiAnimPaths.Path>();
			macroPathMap.set("arc", mp.easingCurves.getPath_arc());
			macroPathMap.set("bezierS", mp.easingCurves.getPath_bezierS());
			macroPathMap.set("zigzag", mp.easingCurves.getPath_zigzag());
			drawPathVisualization(g, font, macroPathMap, pathNames, s2d);

			// Normalization via macro: get arc path, then normalize it
			final macroArc = mp.easingCurves.getPath_arc();
			drawNormalizationVisualizationFromPath(g, font, macroArc, s2d);

			if (testTitle != null && testTitle.length > 0) addTitleOverlay();
		} catch (e:Dynamic) {
			Assert.fail('Macro threw: $e');
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		var macroRaw = captureScreenshotRaw(sizeX, sizeY);
		Assert.pass();
		enqueueBuilderAndMacro(builderRaw, macroRaw, 1.0, 1.0, orderIdx);
		VisualTestBase.pendingVisualTests--;
		async.done();
	}

	@Test
	public function test59_SegmentedCurvesDemo(async:utest.Async):Void {
		setupTest(59, "segmentedCurvesDemo");
		VisualTestBase.pendingVisualTests++;
		async.setTimeout(15000);

		final animFilePath = "test/examples/59-segmentedCurvesDemo/segmentedCurvesDemo.manim";
		final sizeX = 1280;
		final sizeY = 720;
		final curveNames = [
			"simpleEasing", "pointsCurve", "segDefaultValues",
			"segExplicitValues", "segOverlapping", "segGapped"
		];

		// Phase 1: builder
		clearScene();
		try {
			final fileContent = byte.ByteData.ofString(sys.io.File.getContent(animFilePath));
			final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
			final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, animFilePath);

			final curves = builder.getCurves();

			final g = new h2d.Graphics(s2d);
			final font = loader.loadFont("m3x6");

			drawEasingCurvesVisualization(g, font, curves, curveNames, s2d);

			if (testTitle != null && testTitle.length > 0) addTitleOverlay();
		} catch (e:Dynamic) {
			var msg = 'Builder threw: $e';
			reportBuildFailure(msg);
			Assert.fail(msg);
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		var orderIdx = HtmlReportGenerator.reserveOrderIndex();
		var builderRaw:Null<ImageProcessingPool.RawPixels> = null;
		try {
			builderRaw = captureScreenshotRaw(sizeX, sizeY);
		} catch (e:Dynamic) {
			Assert.fail('Builder screenshot threw: $e');
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		// Phase 2: macro
		clearScene();
		try {
			final mp = createMp();
			final g = new h2d.Graphics(s2d);
			final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
			final font = loader.loadFont("m3x6");

			mp.segmentedCurves.create();

			final macroCurves = new Map<String, bh.paths.Curve.ICurve>();
			macroCurves.set("simpleEasing", mp.segmentedCurves.getCurve_simpleEasing());
			macroCurves.set("pointsCurve", mp.segmentedCurves.getCurve_pointsCurve());
			macroCurves.set("segDefaultValues", mp.segmentedCurves.getCurve_segDefaultValues());
			macroCurves.set("segExplicitValues", mp.segmentedCurves.getCurve_segExplicitValues());
			macroCurves.set("segOverlapping", mp.segmentedCurves.getCurve_segOverlapping());
			macroCurves.set("segGapped", mp.segmentedCurves.getCurve_segGapped());
			drawEasingCurvesVisualization(g, font, macroCurves, curveNames, s2d);

			if (testTitle != null && testTitle.length > 0) addTitleOverlay();
		} catch (e:Dynamic) {
			Assert.fail('Macro threw: $e');
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		var macroRaw = captureScreenshotRaw(sizeX, sizeY);
		Assert.pass();
		enqueueBuilderAndMacro(builderRaw, macroRaw, 1.0, 1.0, orderIdx);
		VisualTestBase.pendingVisualTests--;
		async.done();
	}

	@Test
	public function test60_NewPathCommands(async:utest.Async):Void {
		setupTest(60, "newPathCommands");
		VisualTestBase.pendingVisualTests++;
		async.setTimeout(15000);

		final animFilePath = "test/examples/60-newPathCommands/newPathCommands.manim";
		final sizeX = 1280;
		final sizeY = 720;
		final pathNames = [
			"triangle", "pentagon", "moveToRel", "moveToAbs", "spiralExpand", "spiralShrink", "waveBasic",
			"waveAngled", "lineRel", "lineAbs", "arcTurn", "bezierSmooth", "combined", "checkpointClose"
		];

		// Phase 1: builder
		clearScene();
		try {
			final fileContent = byte.ByteData.ofString(sys.io.File.getContent(animFilePath));
			final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
			final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, animFilePath);

			final paths = builder.getPaths();
			final pathMap = new Map<String, bh.paths.MultiAnimPaths.Path>();
			for (name in pathNames) pathMap.set(name, paths.getPath(name));

			final g = new h2d.Graphics(s2d);
			final font = loader.loadFont("m3x6");

			drawPathGrid(g, font, pathMap, pathNames, s2d);

			if (testTitle != null && testTitle.length > 0) addTitleOverlay();
		} catch (e:Dynamic) {
			var msg = 'Builder threw: $e';
			reportBuildFailure(msg);
			Assert.fail(msg);
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		var orderIdx = HtmlReportGenerator.reserveOrderIndex();
		var builderRaw:Null<ImageProcessingPool.RawPixels> = null;
		try {
			builderRaw = captureScreenshotRaw(sizeX, sizeY);
		} catch (e:Dynamic) {
			Assert.fail('Builder screenshot threw: $e');
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		// Phase 2: macro
		clearScene();
		try {
			final mp = createMp();
			final g = new h2d.Graphics(s2d);
			final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
			final font = loader.loadFont("m3x6");

			mp.newPathCommands.create();

			final macroPathMap = new Map<String, bh.paths.MultiAnimPaths.Path>();
			macroPathMap.set("triangle", mp.newPathCommands.getPath_triangle());
			macroPathMap.set("pentagon", mp.newPathCommands.getPath_pentagon());
			macroPathMap.set("moveToRel", mp.newPathCommands.getPath_moveToRel());
			macroPathMap.set("moveToAbs", mp.newPathCommands.getPath_moveToAbs());
			macroPathMap.set("spiralExpand", mp.newPathCommands.getPath_spiralExpand());
			macroPathMap.set("spiralShrink", mp.newPathCommands.getPath_spiralShrink());
			macroPathMap.set("waveBasic", mp.newPathCommands.getPath_waveBasic());
			macroPathMap.set("waveAngled", mp.newPathCommands.getPath_waveAngled());
			macroPathMap.set("lineRel", mp.newPathCommands.getPath_lineRel());
			macroPathMap.set("lineAbs", mp.newPathCommands.getPath_lineAbs());
			macroPathMap.set("arcTurn", mp.newPathCommands.getPath_arcTurn());
			macroPathMap.set("bezierSmooth", mp.newPathCommands.getPath_bezierSmooth());
			macroPathMap.set("combined", mp.newPathCommands.getPath_combined());
			macroPathMap.set("checkpointClose", mp.newPathCommands.getPath_checkpointClose());
			drawPathGrid(g, font, macroPathMap, pathNames, s2d);

			if (testTitle != null && testTitle.length > 0) addTitleOverlay();
		} catch (e:Dynamic) {
			Assert.fail('Macro threw: $e');
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		var macroRaw = captureScreenshotRaw(sizeX, sizeY);
		Assert.pass();
		enqueueBuilderAndMacro(builderRaw, macroRaw, 1.0, 1.0, orderIdx);
		VisualTestBase.pendingVisualTests--;
		async.done();
	}

	// ==================== AnimatedPath Curves: macro codegen (3-image) ====================

	@Test
	public function test61_AnimatedPathCurves(async:utest.Async):Void {
		setupTest(61, "animatedPathCurves");
		VisualTestBase.pendingVisualTests++;
		async.setTimeout(15000);

		final animFilePath = "test/examples/61-animatedPathCurves/animatedPathCurves.manim";
		final sizeX = 1280;
		final sizeY = 720;

		// Phase 1: builder
		clearScene();
		try {
			final fileContent = byte.ByteData.ofString(sys.io.File.getContent(animFilePath));
			final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
			final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, animFilePath);

			final g = new h2d.Graphics(s2d);
			final font = loader.loadFont("m3x6");

			// Background
			g.lineStyle(0);
			g.beginFill(0xC8B896);
			g.drawRect(0, 0, sizeX, sizeY);
			g.endFill();

			// Create animated paths and simulate them
			final animNames = ["distAnim", "timeAnim", "customAnim", "checkpointAnim"];

			drawAnimatedPathGrid(g, font, s2d, builder, animNames);
			drawAnimatedPathLegend(g, font, s2d);

			if (testTitle != null && testTitle.length > 0) addTitleOverlay();
		} catch (e:Dynamic) {
			var msg = 'Builder threw: $e';
			reportBuildFailure(msg);
			Assert.fail(msg);
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		var orderIdx = HtmlReportGenerator.reserveOrderIndex();
		var builderRaw:Null<ImageProcessingPool.RawPixels> = null;
		try {
			builderRaw = captureScreenshotRaw(sizeX, sizeY);
		} catch (e:Dynamic) {
			Assert.fail('Builder screenshot threw: $e');
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		// Phase 2: macro
		clearScene();
		try {
			final mp = createMp();
			final g = new h2d.Graphics(s2d);
			final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
			final font = loader.loadFont("m3x6");

			mp.animatedPathCurves.create();

			g.lineStyle(0);
			g.beginFill(0xC8B896);
			g.drawRect(0, 0, sizeX, sizeY);
			g.endFill();

			final animNames = ["distAnim", "timeAnim", "customAnim", "checkpointAnim"];

			drawAnimatedPathGridMacro(g, font, s2d, mp, animNames);
			drawAnimatedPathLegend(g, font, s2d);

			if (testTitle != null && testTitle.length > 0) addTitleOverlay();
		} catch (e:Dynamic) {
			Assert.fail('Macro threw: $e');
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		var macroRaw = captureScreenshotRaw(sizeX, sizeY);
		Assert.pass();
		enqueueBuilderAndMacro(builderRaw, macroRaw, 1.0, 1.0, orderIdx);
		VisualTestBase.pendingVisualTests--;
		async.done();
	}

	// ==================== AnimatedPath visualization helpers ====================

	static function simulateAnimatedPath(ap:bh.paths.AnimatedPath):Array<bh.paths.AnimatedPath.AnimatedPathState> {
		var states:Array<bh.paths.AnimatedPath.AnimatedPathState> = [];
		var totalTime:Float = 0;
		final dt:Float = 0.05;
		while (totalTime < 5.0) {
			var state = ap.update(dt);
			states.push({
				position: state.position.clone(),
				angle: state.angle,
				rate: state.rate,
				speed: state.speed,
				scale: state.scale,
				alpha: state.alpha,
				rotation: state.rotation,
				color: state.color,
				done: state.done,
				cycle: state.cycle,
				custom: state.custom
			});
			totalTime += dt;
			if (state.done) break;
		}
		return states;
	}

	static function drawAnimatedPathCell(g:h2d.Graphics, states:Array<bh.paths.AnimatedPath.AnimatedPathState>,
			path:bh.paths.MultiAnimPaths.Path, baseX:Float, offsetY:Float):Void {
		// Draw path line
		g.lineStyle(1, 0x336633);
		for (i in 0...201) {
			final rate:Float = i / 200.0;
			final pt = path.getPoint(rate);
			if (i == 0)
				g.moveTo(baseX + pt.x, offsetY + pt.y);
			else
				g.lineTo(baseX + pt.x, offsetY + pt.y);
		}

		// Draw sampled positions: dot color = rate (white→black), dot alpha = alpha, dot size = scale
		for (state in states) {
			final dotX = baseX + state.position.x;
			final dotY = offsetY + state.position.y;
			final rateBrightness = Std.int((1.0 - bh.base.TweenUtils.FloatTools.clamp(state.rate, 0, 1)) * 255);
			final rateColor = (rateBrightness << 16) | (rateBrightness << 8) | rateBrightness;
			final scaleSize = state.scale * 3;
			g.lineStyle(0);
			g.beginFill(rateColor, bh.base.TweenUtils.FloatTools.clamp(state.alpha, 0, 1));
			g.drawCircle(dotX, dotY, scaleSize);
			g.endFill();
		}

		// Draw scale curve graph below path
		final curveY = offsetY + 120;
		if (states.length > 1) {
			g.lineStyle(1, 0x884444);
			for (i in 0...states.length) {
				final px = baseX + (i / states.length) * 200;
				final py = curveY - states[i].scale * 30;
				if (i == 0) g.moveTo(px, py); else g.lineTo(px, py);
			}
			// Draw alpha curve graph
			g.lineStyle(1, 0x448844);
			for (i in 0...states.length) {
				final px = baseX + (i / states.length) * 200;
				final py = curveY - states[i].alpha * 30;
				if (i == 0) g.moveTo(px, py); else g.lineTo(px, py);
			}
		}
	}

	function drawAnimatedPathGrid(g:h2d.Graphics, font:h2d.Font, parent:h2d.Object,
			builder:bh.multianim.MultiAnimBuilder, animNames:Array<String>):Void {
		for (col in 0...animNames.length) {
			final animName = animNames[col];
			final baseX:Float = 40 + col * 320;
			final baseY:Float = 40;

			var label = new h2d.Text(font, parent);
			label.text = animName;
			label.textColor = 0x222222;
			label.setPosition(baseX, 10);

			final ap = builder.createAnimatedPath(animName);
			final states = simulateAnimatedPath(ap);
			drawAnimatedPathCell(g, states, ap.path, baseX, baseY);
		}
	}

	function drawAnimatedPathGridMacro(g:h2d.Graphics, font:h2d.Font, parent:h2d.Object,
			mp:bh.test.MultiProgrammable, animNames:Array<String>):Void {
		for (col in 0...animNames.length) {
			final animName = animNames[col];
			final baseX:Float = 40 + col * 320;
			final baseY:Float = 40;

			var label = new h2d.Text(font, parent);
			label.text = animName;
			label.textColor = 0x222222;
			label.setPosition(baseX, 10);

			final ap = switch animName {
				case "distAnim": mp.animatedPathCurves.createAnimatedPath_distAnim();
				case "timeAnim": mp.animatedPathCurves.createAnimatedPath_timeAnim();
				case "customAnim": mp.animatedPathCurves.createAnimatedPath_customAnim();
				case "checkpointAnim": mp.animatedPathCurves.createAnimatedPath_checkpointAnim();
				default: throw 'unknown anim: $animName';
			};

			final states = simulateAnimatedPath(ap);
			drawAnimatedPathCell(g, states, ap.path, baseX, baseY);
		}
	}

	static function drawAnimatedPathLegend(g:h2d.Graphics, font:h2d.Font, parent:h2d.Object):Void {
		final legendX:Float = 20;
		final legendY:Float = 690;
		final spacing:Float = 160;

		// Path geometry
		g.lineStyle(2, 0x336633);
		g.moveTo(legendX, legendY + 4);
		g.lineTo(legendX + 20, legendY + 4);
		var t1 = new h2d.Text(font, parent);
		t1.text = "path";
		t1.textColor = 0x336633;
		t1.setPosition(legendX + 24, legendY - 3);

		// Dots: size = scale, color = rate (white→black), opacity = alpha
		final dotLegendX = legendX + spacing;
		g.lineStyle(0);
		g.beginFill(0xFFFFFF, 0.4);
		g.drawCircle(dotLegendX + 4, legendY + 4, 2);
		g.endFill();
		g.beginFill(0x888888);
		g.drawCircle(dotLegendX + 12, legendY + 4, 4);
		g.endFill();
		g.beginFill(0x000000);
		g.drawCircle(dotLegendX + 22, legendY + 4, 6);
		g.endFill();
		var t2 = new h2d.Text(font, parent);
		t2.text = "dots: size=scale, white..black=rate, opacity=alpha";
		t2.textColor = 0x555555;
		t2.setPosition(dotLegendX + 32, legendY - 3);

		// Scale curve
		final scaleLegendX = legendX + spacing * 2 + 120;
		g.lineStyle(2, 0x884444);
		g.moveTo(scaleLegendX, legendY + 4);
		g.lineTo(scaleLegendX + 20, legendY + 4);
		var t3 = new h2d.Text(font, parent);
		t3.text = "scale curve";
		t3.textColor = 0x884444;
		t3.setPosition(scaleLegendX + 24, legendY - 3);

		// Alpha curve
		final alphaLegendX = scaleLegendX + spacing;
		g.lineStyle(2, 0x448844);
		g.moveTo(alphaLegendX, legendY + 4);
		g.lineTo(alphaLegendX + 20, legendY + 4);
		var t4 = new h2d.Text(font, parent);
		t4.text = "alpha curve";
		t4.textColor = 0x448844;
		t4.setPosition(alphaLegendX + 24, legendY - 3);
	}

	// ==================== Easing/Curves visualization helpers ====================

	/** Draw easing curve dot plots: each curve as a row of dots showing eased position. */
	static function drawEasingCurvesVisualization(g:h2d.Graphics, font:h2d.Font, curves:Map<String, bh.paths.Curve.ICurve>,
			curveNames:Array<String>, parent:h2d.Object):Void {
		final startX:Float = 140;
		final width:Float = 200;
		final height:Float = 50;
		final baseY:Float = 30;
		final rowSpacing:Float = 65;
		final dotCount = 21;

		// Background
		g.lineStyle(0);
		g.beginFill(0xC8B896);
		g.drawRect(0, 0, 1280, 720);
		g.endFill();

		for (idx in 0...curveNames.length) {
			final name = curveNames[idx];
			final curve = curves.get(name);
			if (curve == null) continue;

			final rowY = baseY + idx * rowSpacing;

			// Label
			if (font != null) {
				var label = new h2d.Text(font, parent);
				label.text = name;
				label.textColor = 0x222222;
				label.setPosition(5, rowY + 10);
			}

			// Gray baseline
			g.lineStyle(1, 0x999988);
			g.moveTo(startX, rowY + height);
			g.lineTo(startX + width, rowY + height);

			// Gray top line
			g.moveTo(startX, rowY);
			g.lineTo(startX + width, rowY);

			// Dots along the easing curve: X = t * width, Y = value * height (inverted)
			// Colored white (t=0) to black (t=1)
			for (i in 0...dotCount) {
				final t:Float = i / (dotCount - 1);
				final value = curve.getValue(t);
				final dotX = startX + t * width;
				final dotY = rowY + height - value * height;

				final brightness = Std.int((1.0 - t) * 255);
				final color = (brightness << 16) | (brightness << 8) | brightness;
				g.lineStyle(0);
				g.beginFill(color);
				g.drawCircle(dotX, dotY, 3);
				g.endFill();
			}

			// Also draw a continuous thin line showing the curve shape
			g.lineStyle(1, 0x888877);
			for (i in 0...101) {
				final t:Float = i / 100.0;
				final value = curve.getValue(t);
				final px = startX + t * width;
				final py = rowY + height - value * height;
				if (i == 0)
					g.moveTo(px, py);
				else
					g.lineTo(px, py);
			}

			// Horizontal dots at fixed time intervals showing X spacing (easing effect)
			// Colored white (t=0) to black (t=1)
			final dotRowY = rowY + height + 12;
			for (i in 0...dotCount) {
				final t:Float = i / (dotCount - 1);
				final easedT = curve.getValue(t);
				final dotX = startX + easedT * width;

				final brightness = Std.int((1.0 - t) * 255);
				final color = (brightness << 16) | (brightness << 8) | brightness;
				g.lineStyle(0);
				g.beginFill(color);
				g.drawCircle(dotX, dotRowY, 2);
				g.endFill();
			}
		}
	}

	/** Draw paths with dots at uniform and eased rate intervals. */
	static function drawPathVisualization(g:h2d.Graphics, font:h2d.Font, pathMap:Map<String, bh.paths.MultiAnimPaths.Path>,
			pathNames:Array<String>, parent:h2d.Object):Void {
		final baseX:Float = 400;
		final baseY:Float = 30;
		final pathSpacing:Float = 200;
		final dotCount = 31;

		for (idx in 0...pathNames.length) {
			final name = pathNames[idx];
			final path = pathMap.get(name);
			if (path == null) continue;

			final offsetX = baseX + idx * (pathSpacing + 80);
			final offsetY = baseY + 60;

			// Label
			if (font != null) {
				var label = new h2d.Text(font, parent);
				label.text = "path: " + name;
				label.textColor = 0xAAFFAA;
				label.setPosition(offsetX, baseY);
			}

			// Draw continuous path line
			g.lineStyle(1, 0x336633);
			for (i in 0...201) {
				final rate:Float = i / 200.0;
				final pt = path.getPoint(rate);
				final px = offsetX + pt.x;
				final py = offsetY + pt.y;
				if (i == 0)
					g.moveTo(px, py);
				else
					g.lineTo(px, py);
			}

			// Draw dots at uniform rate intervals
			for (i in 0...dotCount) {
				final rate:Float = i / (dotCount - 1);
				final pt = path.getPoint(rate);
				final dotX = offsetX + pt.x;
				final dotY = offsetY + pt.y;

				g.lineStyle(0);
				g.beginFill(0x44FF44);
				g.drawCircle(dotX, dotY, 3);
				g.endFill();
			}

			// Draw eased dots (easeInOutCubic) in different color
			g.lineStyle(0);
			for (i in 0...dotCount) {
				final t:Float = i / (dotCount - 1);
				final easedRate = bh.base.TweenUtils.FloatTools.applyEasing(bh.multianim.MultiAnimParser.EasingType.EaseInOutCubic, t);
				final pt = path.getPoint(easedRate);
				final dotX = offsetX + pt.x;
				final dotY = offsetY + pt.y;

				g.beginFill(0xFF4444);
				g.drawCircle(dotX, dotY, 2);
				g.endFill();
			}

			// Legend
			if (font != null && idx == 0) {
				var legend1 = new h2d.Text(font, parent);
				legend1.text = "green=uniform  red=easeInOutCubic";
				legend1.textColor = 0x888888;
				legend1.setPosition(baseX, baseY + 15);
			}
		}
	}

	/** Draw path normalization example (builder version using MultiAnimPaths). */
	static function drawNormalizationVisualization(g:h2d.Graphics, font:h2d.Font, paths:bh.paths.MultiAnimPaths,
			parent:h2d.Object):Void {
		final arcPath = paths.getPath("arc");
		final normArc = paths.getPath("arc", Stretch(new bh.base.FPoint(350, 100), new bh.base.FPoint(550, 20)));
		drawNormalizationPaths(g, font, arcPath, normArc, parent);
	}

	/** Draw path normalization example (macro version using pre-built Path). */
	static function drawNormalizationVisualizationFromPath(g:h2d.Graphics, font:h2d.Font, arcPath:bh.paths.MultiAnimPaths.Path,
			parent:h2d.Object):Void {
		final normArc = arcPath.applyTransform(Stretch(new bh.base.FPoint(350, 100), new bh.base.FPoint(550, 20)));
		drawNormalizationPaths(g, font, arcPath, normArc, parent);
	}

	/** Shared normalization drawing logic. */
	static function drawNormalizationPaths(g:h2d.Graphics, font:h2d.Font, arcPath:bh.paths.MultiAnimPaths.Path,
			normArc:bh.paths.MultiAnimPaths.Path, parent:h2d.Object):Void {
		final normX:Float = 400;
		final normY:Float = 390;
		if (font != null) {
			var label = new h2d.Text(font, parent);
			label.text = "path normalization: arc (0,0)->(200,0) vs (50,100)->(250,20)";
			label.textColor = 0xFFAAAA;
			label.setPosition(normX, normY - 20);
		}

		// Original arc with no normalization
		g.lineStyle(1, 0x553333);
		for (i in 0...201) {
			final rate:Float = i / 200.0;
			final pt = arcPath.getPoint(rate);
			if (i == 0) g.moveTo(normX + pt.x, normY + pt.y);
			else g.lineTo(normX + pt.x, normY + pt.y);
		}
		for (i in 0...21) {
			final rate:Float = i / 20.0;
			final pt = arcPath.getPoint(rate);
			g.lineStyle(0);
			g.beginFill(0xFF6666);
			g.drawCircle(normX + pt.x, normY + pt.y, 3);
			g.endFill();
		}

		// Normalized arc
		final normStart = new bh.base.FPoint(350, 100);
		final normEnd = new bh.base.FPoint(550, 20);
		g.lineStyle(1, 0x335555);
		for (i in 0...201) {
			final rate:Float = i / 200.0;
			final pt = normArc.getPoint(rate);
			if (i == 0) g.moveTo(pt.x, normY - 100 + pt.y);
			else g.lineTo(pt.x, normY - 100 + pt.y);
		}
		for (i in 0...21) {
			final rate:Float = i / 20.0;
			final pt = normArc.getPoint(rate);
			g.lineStyle(0);
			g.beginFill(0x44FFFF);
			g.drawCircle(pt.x, normY - 100 + pt.y, 3);
			g.endFill();
		}

		// Mark start/end points
		g.lineStyle(0);
		g.beginFill(0xFFFFFF);
		g.drawCircle(normStart.x, normY - 100 + normStart.y, 4);
		g.endFill();
		g.beginFill(0xFFFF00);
		g.drawCircle(normEnd.x, normY - 100 + normEnd.y, 4);
		g.endFill();
	}

	/** Draw paths in a grid layout starting at (20,20). 7 columns, wrapping to next row.
	 *  Dots are colored white (rate=0) to black (rate=1) on a tan background. */
	static function drawPathGrid(g:h2d.Graphics, font:h2d.Font, pathMap:Map<String, bh.paths.MultiAnimPaths.Path>,
			pathNames:Array<String>, parent:h2d.Object):Void {
		final cols = 7;
		final cellW:Float = 175;
		final cellH:Float = 170;
		final baseX:Float = 20;
		final baseY:Float = 20;
		final labelH:Float = 12;
		final padding:Float = 5;
		final dotCount = 31;

		// Background
		g.lineStyle(0);
		g.beginFill(0xC8B896);
		g.drawRect(0, 0, 1280, 720);
		g.endFill();

		for (idx in 0...pathNames.length) {
			final name = pathNames[idx];
			final path = pathMap.get(name);
			if (path == null) continue;

			final col = idx % cols;
			final row = Std.int(idx / cols);
			final cellX = baseX + col * cellW;
			final cellY = baseY + row * cellH;

			// Sample points and compute bounding box
			var minX:Float = 1e9;
			var minY:Float = 1e9;
			var maxX:Float = -1e9;
			var maxY:Float = -1e9;
			var points = new Array<{x:Float, y:Float, rate:Float}>();
			for (i in 0...dotCount) {
				final rate:Float = i / (dotCount - 1);
				final pt = path.getPoint(rate);
				if (pt.x < minX) minX = pt.x;
				if (pt.y < minY) minY = pt.y;
				if (pt.x > maxX) maxX = pt.x;
				if (pt.y > maxY) maxY = pt.y;
				points.push({x: pt.x, y: pt.y, rate: rate});
			}

			// Available area below label
			final availW = cellW - padding * 2;
			final availH = cellH - labelH - padding * 3;
			final pathW = maxX - minX;
			final pathH = maxY - minY;

			// Scale to fit, preserving aspect ratio
			var scale:Float = 1.0;
			if (pathW > 0 && pathH > 0) {
				scale = Math.min(availW / pathW, availH / pathH);
			} else if (pathW > 0) {
				scale = availW / pathW;
			} else if (pathH > 0) {
				scale = availH / pathH;
			}
			if (scale > 1.0) scale = 1.0; // don't upscale

			final scaledW = pathW * scale;
			final scaledH = pathH * scale;

			// Center path in available area
			final drawAreaX = cellX + padding;
			final drawAreaY = cellY + labelH + padding * 2;
			final originX = drawAreaX + (availW - scaledW) / 2;
			final originY = drawAreaY + (availH - scaledH) / 2;

			// Label just above the path area
			if (font != null) {
				var label = new h2d.Text(font, parent);
				label.text = name;
				label.textColor = 0x222222;
				label.setPosition(cellX + padding, cellY + padding);
			}

			// Draw dots colored white (rate=0) to black (rate=1)
			for (p in points) {
				final brightness = Std.int((1.0 - p.rate) * 255);
				final color = (brightness << 16) | (brightness << 8) | brightness;
				g.lineStyle(0);
				g.beginFill(color);
				g.drawCircle(originX + (p.x - minX) * scale, originY + (p.y - minY) * scale, 2.5);
				g.endFill();
			}
		}
	}

	// ==================== Helpers (delegated to BuilderTestBase) ====================

	static function countVisibleChildren(obj:h2d.Object):Int {
		return bh.test.BuilderTestBase.countVisibleChildren(obj);
	}

	static function findTextChild(obj:h2d.Object):Null<h2d.Text> {
		return bh.test.BuilderTestBase.findTextChild(obj);
	}

	static function findAllTextDescendants(obj:h2d.Object):Array<h2d.Text> {
		return bh.test.BuilderTestBase.findAllTextDescendants(obj);
	}

	static function findVisibleBitmapDescendants(obj:h2d.Object):Array<h2d.Bitmap> {
		return bh.test.BuilderTestBase.findVisibleBitmapDescendants(obj);
	}

	static function countAllDescendants(obj:h2d.Object):Int {
		return bh.test.BuilderTestBase.countAllDescendants(obj);
	}

	static function countVisibleDescendants(obj:h2d.Object):Int {
		return bh.test.BuilderTestBase.countVisibleDescendants(obj);
	}

	// ==================== Performance test: macro vs builder ====================

	@Test
	public function testMacroVsBuilderPerformance():Void {
		final iterations = 10000;
		final animFilePath = "test/examples/61-animatedPathCurves/animatedPathCurves.manim";

		// Pre-load builder (file I/O not included in benchmark)
		final fileContent = byte.ByteData.ofString(sys.io.File.getContent(animFilePath));
		final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
		final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, animFilePath);

		// Pre-create macro instance
		final mp = createMp();

		// Warm up both paths
		builder.createAnimatedPath("distAnim");
		builder.createAnimatedPath("timeAnim");
		builder.createAnimatedPath("customAnim");
		builder.createAnimatedPath("checkpointAnim");
		mp.animatedPathCurves.createAnimatedPath_distAnim();
		mp.animatedPathCurves.createAnimatedPath_timeAnim();
		mp.animatedPathCurves.createAnimatedPath_customAnim();
		mp.animatedPathCurves.createAnimatedPath_checkpointAnim();

		// Benchmark builder
		final builderStart = haxe.Timer.stamp();
		for (_ in 0...iterations) {
			builder.createAnimatedPath("distAnim");
			builder.createAnimatedPath("timeAnim");
			builder.createAnimatedPath("customAnim");
			builder.createAnimatedPath("checkpointAnim");
		}
		final builderTime = haxe.Timer.stamp() - builderStart;

		// Benchmark macro
		final macroStart = haxe.Timer.stamp();
		for (_ in 0...iterations) {
			mp.animatedPathCurves.createAnimatedPath_distAnim();
			mp.animatedPathCurves.createAnimatedPath_timeAnim();
			mp.animatedPathCurves.createAnimatedPath_customAnim();
			mp.animatedPathCurves.createAnimatedPath_checkpointAnim();
		}
		final macroTime = haxe.Timer.stamp() - macroStart;

		final speedup = builderTime / macroTime;
		trace('Performance: builder=' + Std.int(builderTime * 1000) + 'ms, macro=' + Std.int(macroTime * 1000) + 'ms, speedup=' + Std.string(speedup).substr(0, 5) + 'x ($iterations iterations)');
		Assert.isTrue(macroTime < builderTime, 'Macro should be faster than builder: macro=' + macroTime + 's, builder=' + builderTime + 's');
	}

	// ==================== Data block: unit tests ====================

	@Test
	public function testDataScalarFields():Void {
		final mp = createMp();
		final data = mp.gameData;
		Assert.notNull(data, "Data should be created");
		Assert.equals(5, data.maxLevel);
		Assert.equals("Warrior", data.name);
		Assert.equals(true, data.enabled);
		Assert.floatEquals(3.5, data.speed);
	}

	@Test
	public function testDataArrayFields():Void {
		final mp = createMp();
		final costs = mp.gameData.costs;
		Assert.notNull(costs, "costs array should not be null");
		Assert.equals(4, costs.length);
		Assert.equals(10, costs[0]);
		Assert.equals(20, costs[1]);
		Assert.equals(40, costs[2]);
		Assert.equals(80, costs[3]);
	}

	@Test
	public function testDataRecordFields():Void {
		final mp = createMp();
		final tiers = mp.gameData.tiers;
		Assert.notNull(tiers, "tiers array should not be null");
		Assert.equals(2, tiers.length);
		Assert.equals("Bronze", tiers[0].name);
		Assert.equals(10, tiers[0].cost);
		Assert.floatEquals(1.0, tiers[0].dmg);
		Assert.equals("Silver", tiers[1].name);
		Assert.equals(20, tiers[1].cost);
		Assert.floatEquals(1.5, tiers[1].dmg);
	}

	@Test
	public function testDataSingleRecord():Void {
		final mp = createMp();
		final dt = mp.gameData.defaultTier;
		Assert.notNull(dt, "defaultTier should not be null");
		Assert.equals("None", dt.name);
		Assert.equals(0, dt.cost);
		Assert.floatEquals(0.0, dt.dmg);
	}

	@Test
	public function testDataBuilderDynamic():Void {
		final animFilePath = "test/examples/62-dataBlock/dataBlock.manim";
		final fileContent = byte.ByteData.ofString(sys.io.File.getContent(animFilePath));
		final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
		final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, animFilePath);

		final data:Dynamic = builder.getData("gameData");
		Assert.notNull(data, "Builder getData should return non-null");
		Assert.equals(5, data.maxLevel);
		Assert.equals("Warrior", data.name);
		Assert.equals(true, data.enabled);

		final costs:Array<Dynamic> = data.costs;
		Assert.notNull(costs, "costs should not be null");
		Assert.equals(4, costs.length);
		Assert.equals(10, costs[0]);
		Assert.equals(80, costs[3]);

		final tiers:Array<Dynamic> = data.tiers;
		Assert.notNull(tiers, "tiers should not be null");
		Assert.equals(2, tiers.length);
		Assert.equals("Bronze", tiers[0].name);
		Assert.equals(10, tiers[0].cost);
	}

	@Test
	public function testDataOptionalFieldOmitted():Void {
		final mp = createMp();
		final bt = mp.gameData.basicTier;
		Assert.notNull(bt, "basicTier should not be null");
		Assert.equals("Basic", bt.name);
		Assert.equals(5, bt.cost);
		Assert.isNull(bt.dmg, "dmg should be null when omitted");
	}

	@Test
	public function testDataOptionalFieldProvided():Void {
		final mp = createMp();
		final dt = mp.gameData.defaultTier;
		Assert.notNull(dt, "defaultTier should not be null");
		Assert.notNull(dt.dmg, "dmg should not be null when provided");
		Assert.floatEquals(0.0, dt.dmg);
	}

	@Test
	public function testDataExposedType():Void {
		// The record type should be exposed as GameDataTier (PascalCase of dataName + recordName)
		final mp = createMp();
		final tier:bh.test.GameDataTier = mp.gameData.defaultTier;
		Assert.notNull(tier, "Should be assignable to exposed type");
		Assert.equals("None", tier.name);
	}

	@Test
	public function testDataTypePackage():Void {
		// typepackage puts the exposed type in a custom package
		final mp = createMp();
		final tier:bh.test.data.GameDataTier = mp.gameDataTypePkg.defaultTier;
		Assert.notNull(tier, "Should be assignable to type in custom package");
		Assert.equals("None", tier.name);
		Assert.equals(0, tier.cost);
	}

	@Test
	public function testDataMergeTypes():Void {
		// mergeTypes should reuse the same type for identical record signatures
		final mp = createMp();
		final tier1:bh.test.merged.GameDataTier = mp.gameDataMerged1.defaultTier;
		final tier2:bh.test.merged.GameDataTier = mp.gameDataMerged2.defaultTier;
		Assert.notNull(tier1, "merged1 tier should not be null");
		Assert.notNull(tier2, "merged2 tier should not be null");
		Assert.equals("None", tier1.name);
		Assert.equals("None", tier2.name);
	}

	// ==================== Data block enum codegen ====================

	@Test
	public function testDataEnumScalar():Void {
		final mp = createMp();
		final rarity:bh.test.GameDataRarity = mp.gameData.defaultRarity;
		Assert.isTrue(rarity == Common);
	}

	@Test
	public function testDataEnumArray():Void {
		final mp = createMp();
		final elements:Array<bh.test.GameDataElement> = mp.gameData.elements;
		Assert.equals(3, elements.length);
		Assert.isTrue(elements[0] == Fire);
		Assert.isTrue(elements[1] == Water);
		Assert.isTrue(elements[2] == Earth);
	}

	@Test
	public function testDataEnumInRecord():Void {
		final mp = createMp();
		final sword:bh.test.GameDataItem = mp.gameData.sword;
		Assert.equals("Flame Sword", sword.name);
		Assert.isTrue(sword.rarity == Rare);
		Assert.isTrue(sword.element == Fire);
	}

	@Test
	public function testDataEnumOptionalInRecord():Void {
		final mp = createMp();
		final items:Array<bh.test.GameDataItem> = mp.gameData.items;
		Assert.equals(2, items.length);
		// Shield: no element (optional omitted)
		Assert.equals("Shield", items[0].name);
		Assert.isTrue(items[0].rarity == Common);
		Assert.isNull(items[0].element, "element should be null when omitted");
		// Staff: has element
		Assert.equals("Staff", items[1].name);
		Assert.isTrue(items[1].rarity == Epic);
		Assert.isTrue(items[1].element == Air);
	}

	@Test
	public function testDataEnumMergeTypes():Void {
		// mergeTypes should reuse the same enum type for identical enum signatures
		final mp = createMp();
		final r1:bh.test.merged.GameDataRarity = mp.gameDataMerged1.defaultRarity;
		final r2:bh.test.merged.GameDataRarity = mp.gameDataMerged2.defaultRarity;
		Assert.isTrue(r1 == r2);
	}

	// ==================== @final variable declaration ====================

	@Test
	public function test63_FinalVarDemo(async:utest.Async):Void {
		setupTest(63, "finalVarDemo");
		builderAndMacroScreenshotAndCompare("test/examples/63-finalVarDemo/finalVarDemo.manim", "finalVarDemo",
			() -> createMp().finalVarDemo.create(), async);
	}

	// ==================== Repeat rebuild: dynamic count changes ====================

	@Test
	public function test64_RepeatRebuild(async:utest.Async):Void {
		// Each variant: [initialCount, finalCount, initialCols, finalCols, initialRows, finalRows]
		final variants:Array<Array<Int>> = [
			[3, 5, 3, 5, 2, 5], // grow
			[10, 3, 10, 3, 10, 3], // shrink
			[0, 10, 0, 10, 0, 10], // from zero
			[10, 10, 10, 10, 10, 10], // no change
		];

		// Builder params: use the final values directly
		var params:Array<Map<String, Dynamic>> = [];
		for (v in variants) {
			var p = new Map<String, Dynamic>();
			p.set("count", v[1]);
			p.set("cols", v[3]);
			p.set("rows", v[5]);
			params.push(p);
		}

		multiInstanceMacroTest(64, "repeatRebuild", 1.0, 180.0, params, function(i:Int):h2d.Object {
			var mp = createMp();
			var v = variants[i];
			// Create with initial values, then set to final values
			var inst = mp.repeatRebuild.create(v[0], v[2], v[4]);
			inst.setCount(v[1]);
			inst.setCols(v[3]);
			inst.setRows(v[5]);
			return inst;
		}, async);
	}

	// ==================== Repeat all node types: bitmap/text/ninepatch/point with scale/alpha/align ====================

	@Test
	public function test65_RepeatAllNodes(async:utest.Async):Void {
		final variants:Array<Array<Int>> = [
			[2, 4], // grow
			[5, 2], // shrink
			[0, 3], // from zero
			[3, 3], // no change
		];

		var params:Array<Map<String, Dynamic>> = [];
		for (v in variants) {
			var p = new Map<String, Dynamic>();
			p.set("count", v[1]);
			params.push(p);
		}

		multiInstanceMacroTest(65, "repeatAllNodes", 1.0, 180.0, params, function(i:Int):h2d.Object {
			var mp = createMp();
			var v = variants[i];
			var inst = mp.repeatAllNodes.create(v[0]);
			inst.setCount(v[1]);
			return inst;
		}, async, 0.999);
	}

	// ==================== Flow background ninepatch: auto-sizing ====================

	@Test
	public function test66_FlowBgDemo(async:utest.Async):Void {
		setupTest(66, "flowBgDemo");
		builderAndMacroScreenshotAndCompare("test/examples/66-flowBgDemo/flowBgDemo.manim", "flowBgDemo",
			() -> createMp().flowBgDemo2.create(), async);
	}

	// ==================== Interactive metadata: debug display + metadata parsing ====================

	@Test
	public function test67_InteractiveMetadata(async:utest.Async):Void {
		setupTest(67, "interactiveMetadata");
		builderAndMacroScreenshotAndCompare("test/examples/67-interactiveMetadata/interactiveMetadata.manim", "interactiveMetadata",
			() -> createMp().interactiveMetadata.create(), async);
	}

	// ==================== Filters: group, pixelOutline, replaceColor, dropShadow ====================

	@Test
	public function test68_FiltersAdvanced(async:utest.Async):Void {
		simpleMacroTest(68, "filtersAdvanced", () -> createMp().filtersAdvanced.create(), async, null, null, null, 0.99, DetachReattach);
	}

	// ==================== Manim import: external reference ====================

	@Test
	public function test69_ManimImport(async:utest.Async):Void {
		simpleMacroTest(69, "manimImport", () -> createMp().manimImport.create(), async);
	}

	// ==================== Indexed named elements: #name[$i] ====================

	@Test
	public function test70_IndexedNamed(async:utest.Async):Void {
		simpleMacroTest(70, "indexedNamed", () -> createMp().indexedNamed.create(), async, null, null, 4.0);
	}

	// ==================== Slot element ====================

	@Test
	public function test71_SlotDemo(async:utest.Async):Void {
		simpleMacroTest(71, "slotDemo", () -> createMp().slotDemo.create(), async, null, null, 4.0);
	}

	// ==================== Slot + indexed named: unit tests ====================

	@Test
	public function testSlotBuilderSetContent():Void {
		final fileContent = byte.ByteData.ofString(sys.io.File.getContent("test/examples/71-slotDemo/slotDemo.manim"));
		final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
		final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, "slotDemo.manim");
		final result = builder.buildWithParameters("slotDemo", new Map());

		// Static slot access
		final footer = result.getSlot("footer");
		Assert.notNull(footer, "Should have footer slot");
		Assert.isNull(footer.getContent(), "No custom content initially");

		var defaultVisible = countVisibleChildren(footer.container);
		Assert.isTrue(defaultVisible > 0, "Default content should be visible");

		final custom = new h2d.Object();
		footer.setContent(custom);
		Assert.equals(custom, footer.getContent());

		footer.clear();
		Assert.isNull(footer.getContent(), "Content cleared");
		Assert.isTrue(countVisibleChildren(footer.container) > 0, "Defaults visible again");

		// Indexed slot access: #icon[$i] slot → getSlot("icon", index)
		final slot0 = result.getSlot("icon", 0);
		Assert.notNull(slot0, "Should have icon slot 0 from repeatable");
		final slot1 = result.getSlot("icon", 1);
		Assert.notNull(slot1, "Should have icon slot 1 from repeatable");
		final slot2 = result.getSlot("icon", 2);
		Assert.notNull(slot2, "Should have icon slot 2 from repeatable");

		// Mismatch: indexed slot without index → throws
		var threw = false;
		try { result.getSlot("icon"); } catch (e:Dynamic) { threw = true; }
		Assert.isTrue(threw, "getSlot('icon') without index should throw");

		// Mismatch: non-indexed slot with index → throws
		threw = false;
		try { result.getSlot("footer", 0); } catch (e:Dynamic) { threw = true; }
		Assert.isTrue(threw, "getSlot('footer', 0) with index should throw");

		// Slot set/clear on indexed slot
		final customIcon = new h2d.Object();
		slot0.setContent(customIcon);
		Assert.equals(customIcon, slot0.getContent());
		slot0.clear();
		Assert.isNull(slot0.getContent(), "Indexed slot cleared");

		// Indexed named access (3 items from step(3))
		final label0 = result.getUpdatableByIndex("label", 0);
		Assert.notNull(label0, "Builder label_0 should exist");
		final icon2 = result.getUpdatableByIndex("icon", 2);
		Assert.notNull(icon2, "Builder icon_2 should exist");
	}

	@Test
	public function testSlotCodegenGetSlot():Void {
		final mp = createMp();
		final instance = mp.slotDemo.create();
		Assert.notNull(instance, "SlotDemo should be created");

		// Static slot access
		final footer = instance.getSlot_footer();
		Assert.notNull(footer, "Should have footer slot via typed accessor");
		final footerGeneric = instance.getSlot("footer");
		Assert.notNull(footerGeneric, "Should have footer slot via generic accessor");

		// Indexed slot access: getSlot_icon(index) accessor
		final slot0 = instance.getSlot_icon(0);
		Assert.notNull(slot0, "Should have icon slot 0 via indexed accessor");
		final slot1 = instance.getSlot_icon(1);
		Assert.notNull(slot1, "Should have icon slot 1 via indexed accessor");
		final slot2 = instance.getSlot("icon", 2);
		Assert.notNull(slot2, "Should have icon slot 2 via generic accessor");

		// Indexed named access
		final label0 = instance.get_label(0);
		Assert.notNull(label0, "label[0] should exist via codegen");
		final icon1 = instance.get_icon(1);
		Assert.notNull(icon1, "icon[1] should exist via codegen");
	}

	// ==================== Flow improvements: visual (overflow, reverse, spacer) ====================

	@Test
	public function test72_FlowAdvanced(async:utest.Async):Void {
		simpleMacroTest(72, "flowAdvanced", () -> createMp().flowAdvanced.create(), async);
	}

	// ==================== Dynamic refs: visual ====================

	@Test
	public function test73_DynamicRefs(async:utest.Async):Void {
		setupTest(73, "dynamicRefs");
		builderAndMacroScreenshotAndCompare("test/examples/73-dynamicRefs/dynamicRefs.manim", "dynamicRefs",
			() -> createMp().dynamicRefs.create(), async, null, null, 2.0);
	}

	// ==================== DynamicRef scope isolation: visual ====================

	@Test
	public function test74_DynamicRefScope(async:utest.Async):Void {
		simpleMacroTest(74, "dynamicRefScope", () -> createMp().dynamicRefScope.create(), async, null, null, 2.0);
	}

	// ==================== Dynamic ref codegen: unit tests ====================

	@Test
	public function testDynamicRefCodegenGetDynamicRef():Void {
		final mp = createMp();
		final instance = mp.dynamicRefs.create();
		Assert.notNull(instance, "DynamicRefs instance should be created");
		// "probe" is the #name-disambiguated handle in the fixture; the 16 unnamed
		// dynamicRef(statusBar) siblings collide on the "statusBar" key, so lookups
		// on it must throw with a #name hint — matching BuilderResult.getDynamicRef.
		final dynRef = instance.getDynamicRef("probe");
		Assert.notNull(dynRef, "Should have probe dynamicRef via codegen");
		var err:String = null;
		try instance.getDynamicRef("statusBar") catch (e:Dynamic) err = Std.string(e);
		Assert.notNull(err, "getDynamicRef on the collided unnamed key must throw");
		if (err != null)
			Assert.isTrue(err.indexOf("#name") >= 0, "error must hint at #name disambiguation; got: " + err);
	}

	@Test
	public function testDynamicRefCodegenSubResultHasObject():Void {
		final mp = createMp();
		final instance = mp.dynamicRefs.create();
		final dynRef = instance.getDynamicRef("probe");
		Assert.notNull(dynRef, "getDynamicRef should return non-null");
		Assert.notNull(dynRef.object, "DynamicRef sub-result should have an object");
	}

	@Test
	public function testDynamicRefCodegenSubResultIsIncremental():Void {
		final mp = createMp();
		final instance = mp.dynamicRefs.create();
		final dynRef = instance.getDynamicRef("probe");
		Assert.notNull(dynRef, "getDynamicRef should return non-null");
		Assert.notNull(dynRef.incrementalContext, "DynamicRef should be built incrementally");
	}

	@Test
	public function testDynamicRefCodegenNotFoundThrows():Void {
		// API-4: every get* throws a BuilderError for a missing name, as BuilderResult's do
		final mp = createMp();
		final instance = mp.dynamicRefs.create();
		Assert.raises(() -> instance.getDynamicRef("nonexistent"), bh.multianim.BuilderError, "getDynamicRef with an unknown name throws");
		Assert.isFalse(instance.hasDynamicRef("nonexistent"), "hasDynamicRef answers without throwing");
	}

	@Test
	public function testCodegenDynamicRefForwardingFailureLeavesChildUsable():Void {
		// The codegen forwarded-param update block opens beginUpdate on the child's incremental
		// context, loops setParameter, then calls endUpdate. If any forwarded setParameter throws
		// (e.g. invalid_param_value when a uint forwards into a bool child param), endUpdate is
		// skipped and the child's batchMode stays true — the next child.beginUpdate() then throws
		// nested_begin_update, wedging the child until reload. The runtime forwarding loop in
		// MultiAnimBuilder.applyUpdates() guards this with try/catch + cancelUpdate; the codegen
		// path must do the same.
		//
		// Repro: parent uint param `p=1` forwards into child bool param `c`. Initial build via
		// resolveAsBool(Value(1)) -> true succeeds. setP(42) hits the codegen forwarded-update
		// path which calls child.incrementalContext.setParameter("c", 42). The bool slow path
		// rejects 42 -> throw mid-batch.
		final mp = createMp();
		final instance = mp.codegenForwardingFailure.create();
		Assert.notNull(instance);
		if (instance == null) return;

		final child = instance.getDynamicRef("cgFwdFailureChild");
		Assert.notNull(child, "default template 'cgFwdFailureChild' must be resolvable via getDynamicRef");
		if (child == null) return;
		Assert.notNull(child.incrementalContext, "child must be built incrementally");

		var parentErr:String = null;
		try {
			instance.setP(42);
		} catch (e:Dynamic) {
			parentErr = Std.string(e);
		}
		Assert.notNull(parentErr,
			"expected forwarded setParameter to throw on bool coercion of Int 42");

		var childErr:String = null;
		try {
			child.beginUpdate();
			child.setParameter("c", true);
			child.endUpdate();
		} catch (e:Dynamic) {
			childErr = Std.string(e);
		}
		Assert.isNull(childErr,
			'child must remain usable after a codegen forwarding batch failure (no nested_begin_update); got: $childErr');
	}

	// ==================== Indexed named: unit tests ====================

	@Test
	public function testIndexedNamedCodegenAccessors():Void {
		final mp = createMp();
		final instance = mp.indexedNamed.create();
		Assert.notNull(instance, "IndexedNamed should be created");

		// Access indexed elements via generated get_label/get_icon (4 items, step(4))
		final label0 = instance.get_label(0);
		Assert.notNull(label0, "label[0] should exist");
		final label1 = instance.get_label(1);
		Assert.notNull(label1, "label[1] should exist");
		final label2 = instance.get_label(2);
		Assert.notNull(label2, "label[2] should exist");
		final label3 = instance.get_label(3);
		Assert.notNull(label3, "label[3] should exist");

		// Out of range should return null
		final labelOob = instance.get_label(99);
		Assert.isNull(labelOob, "Out of range should be null");

		final icon0 = instance.get_icon(0);
		Assert.notNull(icon0, "icon[0] should exist");

		// Verify labels are h2d.Text with correct text content (text is $i = "0","1","2","3")
		Assert.isTrue(Std.isOfType(label0, h2d.Text), "label[0] should be h2d.Text");
		final text0:h2d.Text = cast label0;
		Assert.equals("0", text0.text, "label[0] text should be '0'");
		final text1:h2d.Text = cast label1;
		Assert.equals("1", text1.text, "label[1] text should be '1'");
		final text3:h2d.Text = cast label3;
		Assert.equals("3", text3.text, "label[3] text should be '3'");

		// Verify icons are h2d.Bitmap
		Assert.isTrue(Std.isOfType(icon0, h2d.Bitmap), "icon[0] should be h2d.Bitmap");

		// Test visibility changes on indexed elements
		Assert.isTrue(label0.visible, "label[0] should be visible initially");
		label0.visible = false;
		Assert.isFalse(label0.visible, "label[0] should be hidden after change");
		Assert.isTrue(label1.visible, "label[1] should still be visible");
		label0.visible = true;

		// Verify each element is a distinct object
		Assert.isFalse(label0 == label1, "label[0] and label[1] should be different objects");
		Assert.isFalse(icon0 == instance.get_icon(1), "icon[0] and icon[1] should be different objects");
	}

	@Test
	public function testIndexedNamedBuilderByIndex():Void {
		final fileContent = byte.ByteData.ofString(sys.io.File.getContent("test/examples/70-indexedNamed/indexedNamed.manim"));
		final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
		final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, "indexedNamed.manim");
		final result = builder.buildWithParameters("indexedNamed", new Map());

		// Verify all 4 indexed labels exist
		final label0 = result.getUpdatableByIndex("label", 0);
		Assert.notNull(label0, "Builder label_0 should exist");
		final label1 = result.getUpdatableByIndex("label", 1);
		Assert.notNull(label1, "Builder label_1 should exist");
		final label2 = result.getUpdatableByIndex("label", 2);
		Assert.notNull(label2, "Builder label_2 should exist");
		final label3 = result.getUpdatableByIndex("label", 3);
		Assert.notNull(label3, "Builder label_3 should exist");

		// Verify all 4 indexed icons exist
		final icon0 = result.getUpdatableByIndex("icon", 0);
		Assert.notNull(icon0, "Builder icon_0 should exist");
		final icon1 = result.getUpdatableByIndex("icon", 1);
		Assert.notNull(icon1, "Builder icon_1 should exist");

		// Use updateText on label updatable
		label0.updateText("updated");
		// Use setVisibility on icon updatable
		icon1.setVisibility(false);
	}

	// ==================== Incremental update: unit tests ====================

	@Test
	public function testIncrementalConditionalVisibility():Void {
		// Use elseBasic from test 31 — has @(mode=>on) and @else
		final fileContent = byte.ByteData.ofString(sys.io.File.getContent("test/examples/31-elseDefaultDemo/elseDefaultDemo.manim"));
		final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
		final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, "elseDefaultDemo.manim");

		final params = new Map<String, Dynamic>();
		params.set("mode", "on");
		final result = builder.buildWithParameters("elseBasic", params, null, null, true);

		Assert.notNull(result.incrementalContext, "Should have incremental context");
		var visibleBefore = countVisibleDescendants(result.object);
		Assert.isTrue(visibleBefore > 0, "Should have visible children in 'on' mode");

		// Switch to "off"
		result.setParameter("mode", "off");
		var visibleAfter = countVisibleDescendants(result.object);
		Assert.isTrue(visibleAfter > 0, "Should have visible children in 'off' mode");
	}

	@Test
	public function testIncrementalBatchUpdate():Void {
		final fileContent = byte.ByteData.ofString(sys.io.File.getContent("test/examples/31-elseDefaultDemo/elseDefaultDemo.manim"));
		final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
		final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, "elseDefaultDemo.manim");

		final params = new Map<String, Dynamic>();
		params.set("mode", "on");
		final result = builder.buildWithParameters("elseBasic", params, null, null, true);

		// Batch update should not throw
		result.beginUpdate();
		result.setParameter("mode", "off");
		result.endUpdate();

		Assert.isTrue(countVisibleDescendants(result.object) > 0, "Should work after batch update");
	}

	@Test
	public function testIncrementalRequiresFlag():Void {
		final fileContent = byte.ByteData.ofString(sys.io.File.getContent("test/examples/31-elseDefaultDemo/elseDefaultDemo.manim"));
		final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
		final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, "elseDefaultDemo.manim");

		final params = new Map<String, Dynamic>();
		params.set("mode", "on");
		final result = builder.buildWithParameters("elseBasic", params);

		// Without incremental:true, setParameter should throw
		Assert.isNull(result.incrementalContext, "Should NOT have incremental context without flag");
		var threw = false;
		try {
			result.setParameter("mode", "off");
		} catch (e:Dynamic) {
			threw = true;
		}
		Assert.isTrue(threw, "setParameter without incremental mode should throw");
	}

	// ==================== Builder incremental update: statusBar ====================

	@Test
	public function testBuilderUpdateConditionalSwitch():Void {
		// Build statusBar with value=80 (>= 50 → green bitmap visible)
		final fileContent = byte.ByteData.ofString(sys.io.File.getContent("test/examples/73-dynamicRefs/dynamicRefs.manim"));
		final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
		final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, "dynamicRefs.manim");

		final params = new Map<String, Dynamic>();
		params.set("value", 80);
		params.set("label", "HP");
		final result = builder.buildWithParameters("statusBar", params, null, null, true);
		Assert.notNull(result.incrementalContext, "Should be incremental");

		// With value=80, @(value >= 50) matches → green visible, red hidden
		var visibleBitmaps = findVisibleBitmapDescendants(result.object);
		Assert.isTrue(visibleBitmaps.length >= 1, "Should have at least 1 visible bitmap at value=80");

		// Switch to value=30 (< 50 → red bitmap visible)
		result.setParameter("value", 30);
		var visibleAfter = findVisibleBitmapDescendants(result.object);
		Assert.isTrue(visibleAfter.length >= 1, "Should have at least 1 visible bitmap at value=30");
	}

	@Test
	public function testBuilderUpdateTextExpression():Void {
		// Build statusBar — text shows $label
		final fileContent = byte.ByteData.ofString(sys.io.File.getContent("test/examples/73-dynamicRefs/dynamicRefs.manim"));
		final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
		final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, "dynamicRefs.manim");

		final params = new Map<String, Dynamic>();
		params.set("value", 80);
		params.set("label", "HP");
		final result = builder.buildWithParameters("statusBar", params, null, null, true);

		// Find the text element — should show "HP"
		var texts = findAllTextDescendants(result.object);
		Assert.isTrue(texts.length >= 1, "Should have text element");
		Assert.equals("HP", texts[0].text);

		// Update label
		result.setParameter("label", "ATK");
		Assert.equals("ATK", texts[0].text);
	}

	@Test
	public function testBuilderUpdateMultipleParams():Void {
		final fileContent = byte.ByteData.ofString(sys.io.File.getContent("test/examples/73-dynamicRefs/dynamicRefs.manim"));
		final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
		final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, "dynamicRefs.manim");

		final params = new Map<String, Dynamic>();
		params.set("value", 80);
		params.set("label", "HP");
		final result = builder.buildWithParameters("statusBar", params, null, null, true);

		// Batch update both params at once
		result.beginUpdate();
		result.setParameter("value", 20);
		result.setParameter("label", "MP");
		result.endUpdate();

		var texts = findAllTextDescendants(result.object);
		Assert.isTrue(texts.length >= 1, "Should have text");
		Assert.equals("MP", texts[0].text);
		Assert.isTrue(findVisibleBitmapDescendants(result.object).length >= 1, "Should have visible bitmap");
	}

	// ==================== Component: unit tests ====================

	// ==================== Progress bar: visual ====================

	@Test
	public function test75_ProgressBarDemo(async:utest.Async):Void {
		setupTest(75, "progressBarDemo");
		VisualTestBase.pendingVisualTests++;
		async.setTimeout(15000);

		// Phase 1: builder
		clearScene();
		var builder:bh.multianim.MultiAnimBuilder.MultiAnimBuilder = null;

		// PVFactory that creates progress bars from placeholder settings
		final barFactory:bh.multianim.MultiAnimParser.ResolvedSettings->h2d.Object = (settings) -> {
			final buildName = switch (settings.get("buildName")) {
				case RSVString(s): s;
				default: "progressBar";
			};
			final value = switch (settings.get("value")) {
				case RSVInt(i): i;
				default: 0;
			};
			final bar = bh.ui.UIMultiAnimProgressBar.create(builder, buildName, value);
			bar.doRedraw();
			return bar.getObject();
		};
		try {
			final fileContent = byte.ByteData.ofString(sys.io.File.getContent("test/examples/75-progressBarDemo/progressBarDemo.manim"));
			final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
			builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, "progressBarDemo.manim");

			final result = builder.buildWithParameters("progressBarLayout", null, {
				placeholderObjects: [
					"bar" => PVFactory(barFactory),
				]
			});
			s2d.addChild(result.object);
			addTitleOverlay();
		} catch (e:Dynamic) {
			var msg = 'Progress bar builder test threw: $e';
			reportBuildFailure(msg);
			Assert.fail(msg);
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		var orderIdx = HtmlReportGenerator.reserveOrderIndex();
		var builderRaw = captureScreenshotRaw();

		// Phase 2: codegen
		clearScene();
		try {
			final mp = createMp();
			final instance = mp.progressBarLayout.create([
				"bar" => PVFactory(barFactory),
			]);
			s2d.addChild(instance);
			addTitleOverlay();
		} catch (e:Dynamic) {
			Assert.fail('Progress bar codegen threw: $e');
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		var macroRaw = captureScreenshotRaw();
		Assert.pass();
		enqueueBuilderAndMacro(builderRaw, macroRaw, 1.0, 1.0, orderIdx);
		VisualTestBase.pendingVisualTests--;
		async.done();
	}

	// ==================== Combo unconditional children: visual ====================

	@Test
	public function test76_ComboUnconditional(async:utest.Async):Void {
		setupTest(76, "comboUnconditional");
		builderAndMacroScreenshotAndCompare("test/examples/76-comboUnconditional/comboUnconditional.manim", "comboUnconditional",
			() -> createMp().comboUnconditional.create(), async);
	}

	// ==================== Dynamic ref: unit tests ====================

	@Test
	public function testDynamicRefBuilderGetComponent():Void {
		final fileContent = byte.ByteData.ofString(sys.io.File.getContent("test/examples/73-dynamicRefs/dynamicRefs.manim"));
		final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
		final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, "dynamicRefs.manim");
		final result = builder.buildWithParameters("dynamicRefs", new Map());

		// Use the #probe-named site — the other statusBar siblings collide on the unnamed key and
		// would throw on getDynamicRef("statusBar") (H2 ambiguity check).
		final dynRef = result.getDynamicRef("probe");
		Assert.notNull(dynRef, "Should have probe dynamicRef");
		Assert.notNull(dynRef.object, "DynamicRef should have an object");
		Assert.notNull(dynRef.incrementalContext, "DynamicRef should be built incrementally");
	}

	// ==================== DynamicRef scope isolation: unit tests ====================

	@Test
	public function testDynamicRefOverlappingParamNamesNoThrow():Void {
		// Parent and child share param names (a, b, c). Before the scope isolation fix,
		// building with explicit param pass (a=>$a, b=>$b, c=>$c) would throw because
		// the auto-inherited parent params collided with the explicitly passed params.
		final fileContent = byte.ByteData.ofString(sys.io.File.getContent("test/examples/74-dynamicRefScope/dynamicRefScope.manim"));
		final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
		final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, "dynamicRefScope.manim");

		final result = builder.buildWithParameters("dynamicRefScope", new Map());
		Assert.notNull(result, "Should build without throwing");
		Assert.notNull(result.object, "Should have root object");

		// Use the #probe-named site — the other scopeChild siblings collide on the unnamed key and
		// would throw on getDynamicRef("scopeChild") (H2 ambiguity check).
		final dynRef = result.getDynamicRef("probe");
		Assert.notNull(dynRef, "Should have probe dynamicRef");
		Assert.notNull(dynRef.incrementalContext, "DynamicRef should be incremental");
	}

	@Test
	public function testDynamicRefChildUsesOwnDefaults():Void {
		// When parent params are passed as inheritedParameters but no explicit input,
		// child should use its own defaults — parent params must NOT leak through.
		final fileContent = byte.ByteData.ofString(sys.io.File.getContent("test/examples/74-dynamicRefScope/dynamicRefScope.manim"));
		final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
		final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, "dynamicRefScope.manim");

		// Simulate parent scope: a=50, b=60, c=70
		final parentParams = new Map<String, bh.multianim.MultiAnimParser.ResolvedIndexParameters>();
		parentParams.set("a", bh.multianim.MultiAnimParser.ResolvedIndexParameters.Value(50));
		parentParams.set("b", bh.multianim.MultiAnimParser.ResolvedIndexParameters.Value(60));
		parentParams.set("c", bh.multianim.MultiAnimParser.ResolvedIndexParameters.Value(70));

		// Build child directly with empty input but parent params as inherited
		final childResult = builder.buildWithParameters("scopeChild", new Map(), null, parentParams, true);
		Assert.notNull(childResult, "Should build child");

		// Child should use its OWN defaults (a=10, b=20, c=30), not parent values (50, 60, 70)
		final bitmaps = findVisibleBitmapDescendants(childResult.object);
		Assert.equals(3, bitmaps.length, 'Expected 3 bitmaps, got ' + bitmaps.length);
		Assert.equals(10, Std.int(bitmaps[0].tile.width), "Bitmap a width should be child default 10, not parent 50");
		Assert.equals(20, Std.int(bitmaps[1].tile.width), "Bitmap b width should be child default 20, not parent 60");
		Assert.equals(30, Std.int(bitmaps[2].tile.width), "Bitmap c width should be child default 30, not parent 70");
	}

	@Test
	public function testDynamicRefExplicitParamsPassedCorrectly():Void {
		// When parent explicitly passes params via dynamicRef, child should receive them.
		final fileContent = byte.ByteData.ofString(sys.io.File.getContent("test/examples/74-dynamicRefScope/dynamicRefScope.manim"));
		final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
		final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, "dynamicRefScope.manim");

		// Build child directly with explicit params
		final inputParams = new Map<String, Dynamic>();
		inputParams.set("a", 50);
		inputParams.set("b", 60);
		inputParams.set("c", 70);
		final childResult = builder.buildWithParameters("scopeChild", inputParams, null, null, true);
		Assert.notNull(childResult, "Should build child");

		// Child should have the explicitly passed values
		final bitmaps = findVisibleBitmapDescendants(childResult.object);
		Assert.equals(3, bitmaps.length, 'Expected 3 bitmaps, got ' + bitmaps.length);
		Assert.equals(50, Std.int(bitmaps[0].tile.width), "Bitmap a width should be 50");
		Assert.equals(60, Std.int(bitmaps[1].tile.width), "Bitmap b width should be 60");
		Assert.equals(70, Std.int(bitmaps[2].tile.width), "Bitmap c width should be 70");
	}

	// ==================== PVFactory vs PVObject settings: unit tests ====================

	@Test
	public function testPVFactoryReceivesSettings():Void {
		// PVFactory should receive .manim-defined settings when the placeholder has a settings{} block
		final fileContent = byte.ByteData.ofString(sys.io.File.getContent("test/examples/77-pvFactorySettings/pvFactorySettings.manim"));
		final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
		final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, "pvFactorySettings.manim");

		var receivedSettings:bh.multianim.MultiAnimParser.ResolvedSettings = null;
		final factoryObj = new h2d.Object();
		final result = builder.buildWithParameters("pvFactorySettings", new Map(), {
			placeholderObjects: [
				"withSettings" => PVFactory((settings) -> {
					receivedSettings = settings;
					return factoryObj;
				}),
				"noSettings" => PVFactory((_) -> new h2d.Object()),
			]
		});

		Assert.notNull(receivedSettings, "PVFactory should receive non-null settings from .manim settings{} block");
		Assert.notNull(receivedSettings.get("buildName"), "Settings should contain 'buildName'");
		Assert.notNull(receivedSettings.get("size"), "Settings should contain 'size'");
	}

	@Test
	public function testPVFactoryNoSettingsWhenNoneInManim():Void {
		// PVFactory should receive null settings when the placeholder has no settings{} block
		final fileContent = byte.ByteData.ofString(sys.io.File.getContent("test/examples/77-pvFactorySettings/pvFactorySettings.manim"));
		final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
		final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, "pvFactorySettings.manim");

		var receivedSettings:bh.multianim.MultiAnimParser.ResolvedSettings = null;
		var factoryCalled = false;
		final result = builder.buildWithParameters("pvFactorySettings", new Map(), {
			placeholderObjects: [
				"noSettings" => PVFactory((settings) -> {
					factoryCalled = true;
					receivedSettings = settings;
					return new h2d.Object();
				}),
				"withSettings" => PVFactory((_) -> new h2d.Object()),
			]
		});

		Assert.isTrue(factoryCalled, "PVFactory for 'noSettings' should have been called");
		Assert.isNull(receivedSettings, "PVFactory should receive null settings when placeholder has no settings{} block");
	}

	@Test
	public function testPVObjectIgnoresSettings():Void {
		// PVObject always returns the object directly, ignoring any .manim settings.
		// This test verifies the object is still used (not null) even though settings are lost.
		final fileContent = byte.ByteData.ofString(sys.io.File.getContent("test/examples/77-pvFactorySettings/pvFactorySettings.manim"));
		final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
		final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, "pvFactorySettings.manim");

		final directObj = new h2d.Object();
		final result = builder.buildWithParameters("pvFactorySettings", new Map(), {
			placeholderObjects: [
				"withSettings" => PVObject(directObj),
				"noSettings" => PVObject(new h2d.Object()),
			]
		});

		Assert.notNull(result, "Build should succeed with PVObject");
		// The object should be placed in the scene graph
		Assert.notNull(directObj.parent, "PVObject should be added to scene despite ignoring settings");
	}

	// ==================== PVComponent: unit tests ====================

	@Test
	public function testPVComponentFactoryCalled():Void {
		// PVComponent factory should be called and its returned object placed in scene graph
		final fileContent = byte.ByteData.ofString(sys.io.File.getContent("test/examples/99-pvComponent/pvComponent.manim"));
		final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
		final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, "pvComponent.manim");

		var factoryCalled = false;
		final compObj = new h2d.Object();
		final result = builder.buildWithParameters("pvComponent", new Map(), {
			placeholderObjects: [
				"compNoSettings" => PVComponent((settings) -> {
					factoryCalled = true;
					return compObj;
				}, null),
				"compWithSettings" => PVComponent((_) -> new h2d.Object(), null),
			]
		});

		Assert.isTrue(factoryCalled, "PVComponent factory should be called");
		Assert.notNull(compObj.parent, "PVComponent object should be placed in scene graph");
	}

	@Test
	public function testPVComponentReceivesSettings():Void {
		// PVComponent factory should receive .manim-defined settings when the placeholder has a settings{} block
		final fileContent = byte.ByteData.ofString(sys.io.File.getContent("test/examples/99-pvComponent/pvComponent.manim"));
		final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
		final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, "pvComponent.manim");

		var receivedSettings:bh.multianim.MultiAnimParser.ResolvedSettings = null;
		final result = builder.buildWithParameters("pvComponent", new Map(), {
			placeholderObjects: [
				"compNoSettings" => PVComponent((_) -> new h2d.Object(), null),
				"compWithSettings" => PVComponent((settings) -> {
					receivedSettings = settings;
					return new h2d.Object();
				}, null),
			]
		});

		Assert.notNull(receivedSettings, "PVComponent should receive non-null settings from .manim settings{} block");
		Assert.notNull(receivedSettings.get("buildName"), "Settings should contain 'buildName'");
		Assert.notNull(receivedSettings.get("originX"), "Settings should contain 'originX'");
		Assert.notNull(receivedSettings.get("originY"), "Settings should contain 'originY'");
	}

	@Test
	public function testPVComponentNoSettingsWhenNoneInManim():Void {
		// PVComponent factory should receive null settings when the placeholder has no settings{} block
		final fileContent = byte.ByteData.ofString(sys.io.File.getContent("test/examples/99-pvComponent/pvComponent.manim"));
		final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
		final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, "pvComponent.manim");

		var receivedSettings:bh.multianim.MultiAnimParser.ResolvedSettings = null;
		var factoryCalled = false;
		final result = builder.buildWithParameters("pvComponent", new Map(), {
			placeholderObjects: [
				"compNoSettings" => PVComponent((settings) -> {
					factoryCalled = true;
					receivedSettings = settings;
					return new h2d.Object();
				}, null),
				"compWithSettings" => PVComponent((_) -> new h2d.Object(), null),
			]
		});

		Assert.isTrue(factoryCalled, "PVComponent factory for 'compNoSettings' should have been called");
		Assert.isNull(receivedSettings, "PVComponent should receive null settings when placeholder has no settings{} block");
	}

	// ==================== Character Sheet Demo: dynamicRef + params + placeholder ====================

	@Test
	public function test78_CharacterSheetDemo(async:utest.Async):Void {
		setupTest(78, "characterSheetDemo");
		VisualTestBase.pendingVisualTests++;
		async.setTimeout(15000);

		// Phase 1: builder
		clearScene();
		try {
			final fileContent = byte.ByteData.ofString(sys.io.File.getContent("test/examples/78-characterSheetDemo/characterSheetDemo.manim"));
			final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
			final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, "characterSheetDemo.manim");

			final params = new Map<String, Dynamic>();
			params.set("hp", 75);
			params.set("maxHp", 100);
			params.set("mp", 30);
			params.set("maxMp", 50);
			params.set("strStat", 12);
			params.set("dexStat", 9);
			params.set("intStat", 7);
			params.set("xp", 60);
			params.set("xpMax", 100);
			params.set("level", 3);

			final buttonObj = new h2d.Object();
			final result = builder.buildWithParameters("characterSheetDemo", params, {
				placeholderObjects: [
					"levelUpButton" => PVObject(buttonObj),
				]
			}, null, true);

			Assert.notNull(result, "Build should succeed");
			Assert.notNull(result.object, "Should have root object");
			Assert.notNull(result.incrementalContext, "Should be incremental");

			s2d.addChild(result.object);
			addTitleOverlay();
		} catch (e:Dynamic) {
			var msg = 'Character sheet builder test threw: $e';
			reportBuildFailure(msg);
			Assert.fail(msg);
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		var orderIdx = HtmlReportGenerator.reserveOrderIndex();
		var builderRaw = captureScreenshotRaw();

		// Phase 2: codegen
		clearScene();
		try {
			final mp = createMp();
			final buttonObj = new h2d.Object();
			final instance = mp.characterSheetDemo.createFrom({
				hp: 75, maxHp: 100, mp: 30, maxMp: 50,
				strStat: 12, dexStat: 9, intStat: 7,
				xp: 60, xpMax: 100, level: 3
			}, ["levelUpButton" => PVObject(buttonObj)]);

			s2d.addChild(instance);
			addTitleOverlay();
		} catch (e:Dynamic) {
			Assert.fail('Character sheet codegen threw: $e');
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		var macroRaw = captureScreenshotRaw();
		Assert.pass();
		enqueueBuilderAndMacro(builderRaw, macroRaw, 1.0, 1.0, orderIdx);
		VisualTestBase.pendingVisualTests--;
		async.done();
	}

	// ==================== Tile Parameter Demo: tile:tile type with sheet tiles ====================

	@Test
	public function test79_TileParamDemo(async:utest.Async):Void {
		var tileNames = ["tile-center", "tile-topleft", "tile-bottomright"];
		var labels = ["tile-center", "tile-topleft", "tile-bottomright", "genRect", "genRectColor"];
		var params:Array<Map<String, Dynamic>> = [];
		for (i in 0...tileNames.length) {
			var p = new Map<String, Dynamic>();
			p.set("icon", TileHelper.sheet("demo", tileNames[i]));
			p.set("label", tileNames[i]);
			params.push(p);
		}

		var pRect = new Map<String, Dynamic>();
		pRect.set("icon", TileHelper.generatedRectColor(16, 16, 0x00FFFF));
		pRect.set("label", "genRect");
		params.push(pRect);

		var pRectColor = new Map<String, Dynamic>();
		pRectColor.set("icon", TileHelper.generatedRectColor(16, 16, 0xFF4444));
		pRectColor.set("label", "genRectColor");
		params.push(pRectColor);

		layoutMacroTest(79, "tileParamDemo", "demoLayout", 4.0, params, function(i:Int):h2d.Object {
			var mp = createMp();
			if (i < tileNames.length) {
				var tile = mp.loadTile("demo", tileNames[i]);
				return mp.tileParamDemo.create(tile, labels[i]);
			} else if (i == 3) {
				var tile = h2d.Tile.fromColor(0x00FFFF, 16, 16);
				return mp.tileParamDemo.create(tile, labels[i]);
			} else {
				var tile = h2d.Tile.fromColor(0xFFFF4444, 16, 16);
				return mp.tileParamDemo.create(tile, labels[i]);
			}
		}, async);
	}

	@Test
	public function testCodegenTileParamSetParameter():Void {
		final mp = createMp();
		final tile1 = h2d.Tile.fromColor(0xFF0000, 10, 10);
		final inst = mp.tileParamDemo.create(tile1, "test");

		final bitmaps = findVisibleBitmapDescendants(inst);
		Assert.isTrue(bitmaps.length >= 1, "Should have at least 1 bitmap");
		Assert.equals(10, Std.int(bitmaps[0].tile.width));

		// setIcon should update the bitmap tile
		final tile2 = h2d.Tile.fromColor(0x0000FF, 25, 20);
		inst.setIcon(tile2);
		final bitmapsAfter = findVisibleBitmapDescendants(inst);
		Assert.equals(25, Std.int(bitmapsAfter[0].tile.width));
		Assert.equals(20, Std.int(bitmapsAfter[0].tile.height));
	}

	// Codegen setParameter must validate `tile`-typed params against h2d.Tile *up-front*,
	// mirroring every other primitive arm (Bool/Int/Color/Float/String all call
	// Std.isOfType and throw with `setParameter("<name>", ...) requires <Type>, got <value>`
	// before the field is mutated and before any rebuild fires). The runtime builder path
	// (MultiAnimBuilder.dynamicToResolvedWithDef → PPTTile) already throws a structured
	// BuilderError on the same input.
	//
	// Today the codegen PPTTile arm just does `cast _value`. A bad value still eventually
	// throws — but only later, from inside the bitmap rebuild expression `tile.sub(...)`
	// when HashLink fails to resolve `.sub` on a String. By that point _icon has already
	// been clobbered with the bad value. The diagnostic also looks nothing like the other
	// arms' messages, so callers can't tell `setParameter` was the source. This test
	// asserts the error text matches the dispatcher's documented format and that the
	// internal field was never overwritten with the rejected value (the next valid
	// setParameter must not be a no-op against the rejected string).
	@Test
	public function testCodegenTileParamSetParameterRejectsNonTile():Void {
		final mp = createMp();
		final tile = h2d.Tile.fromColor(0xFF0000, 10, 10);
		final inst = mp.tileParamDemo.create(tile, "test");

		// A String is a file name (loaded, as the builder loads it); a number is neither
		var caught:Null<String> = null;
		try {
			inst.setParameter("icon", 42);
		} catch (e:Dynamic) {
			caught = Std.string(e);
		}
		Assert.notNull(caught,
			'setParameter("icon", Int) on a tile param must throw');
		// Match the other primitive arms' message shape — explicit, sourced from setParameter.
		Assert.isTrue(caught != null && caught.indexOf("setParameter") >= 0,
			'thrown error must come from the setParameter dispatcher; got: $caught');
		Assert.isTrue(caught != null && caught.indexOf("h2d.Tile") >= 0,
			'thrown error must mention the required type (h2d.Tile); got: $caught');

		// Field-corruption probe: re-applying the *original* tile must be a no-op (which
		// the setter's identity guard short-circuits with no _applyVisibility call). If
		// the rejected 42 had clobbered _icon, the field would no longer equal `tile`
		// and a real rebuild would fire — bitmap.tile would change to a fresh sub() of the
		// same tile (different reference). We assert the bitmap reference is preserved.
		final bitmapsBefore = findVisibleBitmapDescendants(inst);
		final tileRefBefore = bitmapsBefore[0].tile;
		inst.setParameter("icon", tile);
		final bitmapsAfter = findVisibleBitmapDescendants(inst);
		Assert.equals(tileRefBefore, bitmapsAfter[0].tile,
			"rejected setParameter must not corrupt the backing field — re-applying the original tile should hit the identity-guard no-op path");
	}

	// The typed setter (e.g. setIcon) generated for a PPTTile param has its public arg type
	// pinned to Dynamic by publicParamType (so default-arg/initial-construction sites stay
	// flexible — Tile params have no constexpr literal form). That means callers can pass
	// arbitrary garbage through the typed path too — `inst.setIcon("oops")` compiles and
	// silently writes a String into _icon. The setter body must validate at runtime, with
	// the same diagnostic shape as setParameter, otherwise the typed path is the looser
	// of the two routes and undermines the dispatcher fix.
	@Test
	public function testCodegenTileTypedSetterRejectsNonTile():Void {
		final mp = createMp();
		final tile = h2d.Tile.fromColor(0xFF0000, 10, 10);
		final inst = mp.tileParamDemo.create(tile, "test");

		var caught:Null<String> = null;
		try {
			(cast inst).setIcon(42);
		} catch (e:Dynamic) {
			caught = Std.string(e);
		}
		Assert.notNull(caught, "setIcon(Int) on a tile param must throw");
		Assert.isTrue(caught != null && caught.indexOf("setIcon") >= 0,
			'thrown error must come from the typed setter; got: $caught');
		Assert.isTrue(caught != null && caught.indexOf("h2d.Tile") >= 0,
			'thrown error must mention the required type (h2d.Tile); got: $caught');

		// Same field-corruption probe as the setParameter test.
		final bitmapsBefore = findVisibleBitmapDescendants(inst);
		final tileRefBefore = bitmapsBefore[0].tile;
		inst.setIcon(tile);
		final bitmapsAfter = findVisibleBitmapDescendants(inst);
		Assert.equals(tileRefBefore, bitmapsAfter[0].tile,
			"rejected setIcon must not corrupt _icon — re-applying the original tile should be an identity no-op");
	}

	/** The bitmap's tile size, as "w x h". */
	static function iconSize(root:h2d.Object):String {
		final b = findVisibleBitmapDescendants(root)[0];
		return b == null ? "none" : Std.int(b.tile.width) + "x" + Std.int(b.tile.height);
	}

	// A tile parameter takes a file name in codegen as in the builder (decided 2026-12-05):
	// made with one, and set to one
	@Test
	public function testTileParamTakesAFileName_Codegen():Void {
		final inst:Dynamic = createMp().tileParamDemo.create("main-palette.png", "test");
		Assert.equals("16x16", iconSize(cast inst), "made with a file name");
		inst.setParameter("icon", "demo-0.png");
		Assert.equals("184x54", iconSize(cast inst), "setParameter with a file name");
		inst.setIcon("main-palette.png");
		Assert.equals("16x16", iconSize(cast inst), "the typed setter with a file name");
		inst.setParameter("icon", h2d.Tile.fromColor(0xFF0000, 10, 10));
		Assert.equals("10x10", iconSize(cast inst), "an h2d.Tile still");
	}

	@Test
	public function testTileParamTakesAFileName_Builder():Void {
		final r = bh.test.BuilderTestBase.buildFromFile("test/examples/79-tileParamDemo/tileParamDemo.manim", "tileParamDemo",
			["icon" => "main-palette.png"], bh.test.BuilderTestBase.BuildMode.Incremental);
		Assert.equals("16x16", iconSize(r.object), "made with a file name");
		r.setParameter("icon", "demo-0.png");
		Assert.equals("184x54", iconSize(r.object), "setParameter with a file name");
		r.setParameter("icon", h2d.Tile.fromColor(0xFF0000, 10, 10));
		Assert.equals("10x10", iconSize(r.object), "an h2d.Tile still");
	}

	// The same file name again is no change: nothing rebuilt, no rebuild listener fired, in codegen
	// as in the builder
	@Test
	public function testTileParamSameFileNameAgainIsNoChange():Void {
		final inst:Dynamic = createMp().tileParamDemo.create("main-palette.png", "test");
		var codegenRebuilds = 0;
		(cast inst : bh.ui.UIInteractiveSource).addRebuildListener(() -> codegenRebuilds++);
		inst.setIcon("demo-0.png");
		Assert.equals(1, codegenRebuilds, "precondition (codegen): a new file name rebuilds");
		final tileBefore = findVisibleBitmapDescendants(cast inst)[0].tile;
		inst.setIcon("demo-0.png");
		inst.setParameter("icon", "demo-0.png");
		Assert.equals(1, codegenRebuilds, "codegen: the same file name again is no change");
		Assert.isTrue(findVisibleBitmapDescendants(cast inst)[0].tile == tileBefore, "codegen: the tile is not loaded again");

		final r = bh.test.BuilderTestBase.buildFromFile("test/examples/79-tileParamDemo/tileParamDemo.manim", "tileParamDemo",
			["icon" => "main-palette.png"], bh.test.BuilderTestBase.BuildMode.Incremental);
		var builderRebuilds = 0;
		r.addRebuildListener(() -> builderRebuilds++);
		r.setParameter("icon", "demo-0.png");
		Assert.equals(1, builderRebuilds, "precondition (builder): a new file name rebuilds");
		r.setParameter("icon", "demo-0.png");
		Assert.equals(1, builderRebuilds, "builder: the same file name again is no change");
	}

	// PPTArray has the same raw-cast shape as PPTTile in the codegen setParameter dispatcher
	// — `case PPTArray: macro $p{["this", setterName]}(cast _value);`. A non-Array value
	// silently slips into the Dynamic dispatcher, the unchecked cast becomes a no-op at
	// runtime in HashLink, and the typed setter (signature `Array<String>`) accepts the
	// foreign value. The first iteration over `items` then throws a confusing "field length"
	// or "field iterator" not-found error from deep inside the rebuild. setParameter must
	// validate up-front like every other primitive arm.
	@Test
	public function testCodegenArrayParamSetParameterRejectsNonArray():Void {
		final mp = createMp();
		final inst = mp.array.create(["one", "two", "three"]);

		var caught:Null<String> = null;
		try {
			inst.setParameter("items", "oops");
		} catch (e:Dynamic) {
			caught = Std.string(e);
		}
		Assert.notNull(caught,
			'setParameter("items", String) on an array param must throw');
		Assert.isTrue(caught != null && caught.indexOf("setParameter") >= 0,
			'thrown error must come from the setParameter dispatcher; got: $caught');
		Assert.isTrue(caught != null && caught.indexOf("Array") >= 0,
			'thrown error must mention the required type (Array); got: $caught');
	}

	// ==================== ColorDiv: generated(color()) with / division ====================

	@Test
	public function testColorDivCreate():Void {
		// Issue 1: generated(color(expr / expr, ...)) must produce Int for h2d.Tile.fromColor.
		// Before the fix, / yielded Float and fromColor threw a type error at runtime.
		final mp = createMp();
		final inst = mp.colorDiv.create();
		Assert.notNull(inst, "colorDiv should be created");
		Assert.isTrue(inst.numChildren > 0, "Root should have children");

		// Verify the division-computed bitmap has correct integer width.
		// Default: value=75, maxValue=100, barWidth=200  →  75*200/100 = 150
		final bitmaps = findVisibleBitmapDescendants(inst);
		Assert.isTrue(bitmaps.length >= 3, 'Expected at least 3 bitmaps, got ' + bitmaps.length);
		if (bitmaps.length >= 3) {
			// Second bitmap: width = 75*200/100 = 150
			Assert.equals(150, Std.int(bitmaps[1].tile.width), "Division-computed width should be 150");
			// Third bitmap: width = 150, height = 200/10 = 20
			Assert.equals(150, Std.int(bitmaps[2].tile.width), "Third bitmap width should be 150");
			Assert.equals(20, Std.int(bitmaps[2].tile.height), "Third bitmap height (barWidth/10) should be 20");
		}
	}

	@Test
	public function testColorDivSetterUpdates():Void {
		// Verify codegen setters work without throwing when division expressions are present.
		// generated(color()) tiles are created once at build time; setters update internal params
		// and re-evaluate expressions — the important thing is no type error from Float/Int mismatch.
		final mp = createMp();
		final inst = mp.colorDiv.create();

		inst.setValue(50);
		inst.setMaxValue(200);
		inst.setBarWidth(300);
		Assert.isTrue(inst.numChildren > 0, "Instance should still have children after setters");
	}

	@Test
	public function testColorDivDynamicAccess():Void {
		// Issue 2: DCE must not strip setter methods from codegen Instance types.
		// Accessing through Dynamic simulates the real-world pattern where generated
		// types cannot be imported and are stored as Dynamic.
		final mp = createMp();
		final inst:Dynamic = mp.colorDiv.create();
		Assert.notNull(inst, "colorDiv created via Dynamic should not be null");

		// Call setter through Dynamic — would throw "not a function" if DCE stripped it
		var threw = false;
		try {
			inst.setValue(60);
		} catch (e:Dynamic) {
			threw = true;
		}
		Assert.isFalse(threw, "Calling setValue through Dynamic should not throw (DCE must preserve setter)");
	}

	// ==================== ColorDiv: visual (3-image) ====================

	@Test
	public function test80_CodegenColorDiv(async:utest.Async):Void {
		simpleMacroTest(80, "codegenColorDiv", () -> createMp().colorDiv.create(), async, null, null, 4.0);
	}

	// ==================== SlotParams: visual + unit ====================

	@Test
	public function test81_SlotParams(async:utest.Async):Void {
		setupTest(81, "slotParams", "#81: slotParams");
		VisualTestBase.pendingVisualTests++;
		async.setTimeout(15000);
		clearScene();

		// Build via builder
		var result:Dynamic = buildAndAddToScene("test/examples/81-slotParams/slotParams.manim", "slotParams", 4.0);
		if (result == null) {
			Assert.fail("Failed to build slotParams");
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		populateSlotParamsDemo(result);

		var orderIdx = HtmlReportGenerator.reserveOrderIndex();
		var builderRaw = captureScreenshotRaw(1280, 720);

		// Phase 2: macro version
		clearScene();
		var macroInstance = createMp().slotParams.create();
		macroInstance.setScale(4.0);
		s2d.addChild(macroInstance);
		populateSlotParamsCodegen(macroInstance);
		if (testTitle != null && testTitle.length > 0) addTitleOverlay();

		var macroRaw = captureScreenshotRaw(1280, 720);
		Assert.pass();
		enqueueBuilderAndMacro(builderRaw, macroRaw, 1.0, 1.0, orderIdx);
		VisualTestBase.pendingVisualTests--;
		async.done();
	}

	function buildContentBall():h2d.Object {
		var fileContent = byte.ByteData.ofString(sys.io.File.getContent("test/examples/81-slotParams/slotParams.manim"));
		var loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
		var builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, "slotParams.manim");
		var ball = builder.buildWithParameters("contentBall", new Map());
		// Position at slot's content area (bitmap starts at y=22, 40px tall → center at y=30)
		ball.object.setPosition(8, 30);
		return ball.object;
	}

	function populateSlotParamsDemo(result:Dynamic):Void {
		var br:bh.multianim.MultiAnimBuilder.BuilderResult = result;
		// slot[0] = empty (default), slot[1] = filled + content, slot[2] = highlight
		br.getSlot("item", 1).setParameter("state", "filled");
		br.getSlot("item", 1).setContent(buildContentBall());
		br.getSlot("item", 2).setParameter("state", "highlight");
		br.getSlot("single").setParameter("color", "red");
	}

	function populateSlotParamsCodegen(instance:Dynamic):Void {
		var slot1:bh.multianim.MultiAnimBuilder.SlotHandle = instance.getSlot_item(1);
		slot1.setParameter("state", "filled");
		slot1.setContent(buildContentBall());
		var slot2:bh.multianim.MultiAnimBuilder.SlotHandle = instance.getSlot_item(2);
		slot2.setParameter("state", "highlight");
		var single:bh.multianim.MultiAnimBuilder.SlotHandle = instance.getSlot_single();
		single.setParameter("color", "red");
	}

	@Test
	public function testSlotParamsSetParameter():Void {
		final fileContent = byte.ByteData.ofString(sys.io.File.getContent("test/examples/81-slotParams/slotParams.manim"));
		final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
		final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, "slotParams.manim");
		final result = builder.buildWithParameters("slotParams", new Map());

		// Test indexed parameterized slots
		final slot0 = result.getSlot("item", 0);
		Assert.notNull(slot0, "Should have item slot 0");
		Assert.isTrue(slot0.isEmpty(), "Slot should be empty initially");
		Assert.notNull(slot0.incrementalContext, "Parameterized slot should have incremental context");

		// Test setParameter
		slot0.setParameter("state", "filled");

		// Test data field
		slot0.data = "test-data";
		Assert.equals("test-data", slot0.data);

		// Test named parameterized slot
		final single = result.getSlot("single");
		Assert.notNull(single, "Should have single slot");
		Assert.notNull(single.incrementalContext, "Single slot should have incremental context");
		single.setParameter("color", "red");

		// Test content operations with parameterized slot
		final content = new h2d.Object();
		slot0.setContent(content);
		Assert.isTrue(slot0.isOccupied(), "Should be occupied after setContent");
		Assert.equals(content, slot0.getContent());
		slot0.clear();
		Assert.isTrue(slot0.isEmpty(), "Should be empty after clear");
	}

	// ==================== LayoutMultiChild: unit + visual ====================

	@Test
	public function testLayoutMultiChildCount():Void {
		final mp = createMp();
		final lmc = mp.layoutMultiChild.create();
		Assert.notNull(lmc, "layoutMultiChild should be created");
		// 6 layout points x 2 children each = 12 bitmaps
		var totalChildren = countAllDescendants(lmc);
		Assert.isTrue(totalChildren >= 12, 'Should have at least 12 descendants (6 points x 2 children), got $totalChildren');
	}

	@Test
	public function testLayoutMultiChildPositions():Void {
		// Build via runtime builder and verify that both children of each iteration
		// share the same layout-based offset (i.e. the iterator wasn't advanced per child).
		final fileContent = byte.ByteData.ofString(sys.io.File.getContent("test/examples/82-layoutMultiChild/layoutMultiChild.manim"));
		final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
		final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, "layoutMultiChild.manim");
		final result = builder.buildWithParameters("layoutMultiChild", new Map());
		Assert.notNull(result, "Build should succeed");

		// The root object should have wrapper objects for each iteration.
		// Each wrapper is positioned at the layout point and contains 3 bitmap children.
		final bitmaps = findVisibleBitmapDescendants(result.object);
		Assert.equals(18, bitmaps.length, 'Expected 18 bitmaps (6 iterations x 3), got ' + bitmaps.length);

		// Verify triples of bitmaps share the same parent wrapper (same layout point).
		var i = 0;
		while (i < bitmaps.length - 2) {
			final parent1 = bitmaps[i].parent;
			final parent2 = bitmaps[i + 1].parent;
			final parent3 = bitmaps[i + 2].parent;
			Assert.equals(parent1, parent2, 'Bitmaps at index $i and ' + (i + 1) + ' should share a parent (same layout point)');
			Assert.equals(parent1, parent3, 'Bitmaps at index $i and ' + (i + 2) + ' should share a parent (same layout point)');
			i += 3;
		}
	}

	@Test
	public function test82_LayoutMultiChild(async:utest.Async):Void {
		simpleMacroTest(82, "layoutMultiChild", () -> createMp().layoutMultiChild.create(), async, null, null, 4.0);
	}

	@Test
	public function testSlotParamsCodegen():Void {
		final instance = createMp().slotParams.create();
		Assert.notNull(instance, "Codegen instance should be created");

		// Test indexed parameterized slot via codegen
		final slot0 = instance.getSlot_item(0);
		Assert.notNull(slot0, "Codegen should have item slot 0");
		Assert.notNull(slot0.incrementalContext, "Codegen parameterized slot should have incremental context");
		Assert.isTrue(slot0.isEmpty(), "Codegen slot should start empty");

		// Test setParameter on codegen slot
		slot0.setParameter("state", "filled");

		// Test named parameterized slot via codegen
		final single = instance.getSlot_single();
		Assert.notNull(single, "Codegen should have single slot");
		Assert.notNull(single.incrementalContext, "Codegen single slot should have incremental context");
		single.setParameter("color", "red");

		// Test content operations
		final content = new h2d.Object();
		slot0.setContent(content);
		Assert.isTrue(slot0.isOccupied(), "Should be occupied");
		slot0.clear();
		Assert.isTrue(slot0.isEmpty(), "Should be empty after clear");
	}

	// --- Test 83: 2D Slot Indexing ---

	@Test
	public function test83_Slot2dIndex(async:utest.Async):Void {
		setupTest(83, "slot2dIndex", "#83: slot2dIndex");
		VisualTestBase.pendingVisualTests++;
		async.setTimeout(15000);
		clearScene();

		// Build via builder
		var result:Dynamic = buildAndAddToScene("test/examples/83-slot2dIndex/slot2dIndex.manim", "slot2dIndex", 3.0);
		if (result == null) {
			Assert.fail("Failed to build slot2dIndex");
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		// Set content on cell [2,1] to prove 2D indexing routes correctly
		populateSlot2dDemo(result);

		var orderIdx = HtmlReportGenerator.reserveOrderIndex();
		var builderRaw = captureScreenshotRaw(1280, 720);

		// Phase 2: macro version
		clearScene();
		var macroInstance = createMp().slot2dIndex.create();
		macroInstance.setScale(3.0);
		s2d.addChild(macroInstance);
		populateSlot2dCodegen(macroInstance);
		if (testTitle != null && testTitle.length > 0) addTitleOverlay();

		var macroRaw = captureScreenshotRaw(1280, 720);
		Assert.pass();
		enqueueBuilderAndMacro(builderRaw, macroRaw, 0.9999, 0.9999, orderIdx);
		VisualTestBase.pendingVisualTests--;
		async.done();
	}

	function buildContentRect():h2d.Object {
		var g = new h2d.Graphics();
		g.beginFill(0xCCCC00);
		g.drawRect(0, 0, 60, 40);
		g.endFill();
		var font = hxd.Res.fonts.f3x5.toFont();
		var tf = new h2d.Text(font, g);
		tf.text = "content";
		tf.textColor = 0x000000;
		tf.x = 18;
		tf.y = 16;
		g.setPosition(5, 16);
		return g;
	}

	function populateSlot2dDemo(result:Dynamic):Void {
		var br:bh.multianim.MultiAnimBuilder.BuilderResult = result;
		br.getSlot("cell", 2, 1).setContent(buildContentRect());
	}

	function populateSlot2dCodegen(instance:Dynamic):Void {
		var slot:bh.multianim.MultiAnimBuilder.SlotHandle = instance.getSlot_cell(2, 1);
		slot.setContent(buildContentRect());
	}

	@Test
	public function testSlot2dIndexBuilder():Void {
		final fileContent = byte.ByteData.ofString(sys.io.File.getContent("test/examples/83-slot2dIndex/slot2dIndex.manim"));
		final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
		final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, "slot2dIndex.manim");
		final result = builder.buildWithParameters("slot2dIndex", new Map());

		// 2D slot access: #cell[$x, $y] with 3x2 grid
		final slot00 = result.getSlot("cell", 0, 0);
		Assert.notNull(slot00, "Should have cell slot (0,0)");
		final slot10 = result.getSlot("cell", 1, 0);
		Assert.notNull(slot10, "Should have cell slot (1,0)");
		final slot20 = result.getSlot("cell", 2, 0);
		Assert.notNull(slot20, "Should have cell slot (2,0)");
		final slot01 = result.getSlot("cell", 0, 1);
		Assert.notNull(slot01, "Should have cell slot (0,1)");
		final slot21 = result.getSlot("cell", 2, 1);
		Assert.notNull(slot21, "Should have cell slot (2,1)");

		// Mismatch: 2D slot without both indices → throws
		var threw = false;
		try { result.getSlot("cell", 0); } catch (e:Dynamic) { threw = true; }
		Assert.isTrue(threw, "getSlot('cell', 0) without y should throw for 2D slot");

		threw = false;
		try { result.getSlot("cell"); } catch (e:Dynamic) { threw = true; }
		Assert.isTrue(threw, "getSlot('cell') without indices should throw for 2D slot");

		// Set/clear content on 2D slot
		final custom = new h2d.Object();
		slot00.setContent(custom);
		Assert.equals(custom, slot00.getContent());
		slot00.clear();
		Assert.isNull(slot00.getContent(), "Content cleared");
	}

	@Test
	public function testSlot2dIndexCodegen():Void {
		final instance = createMp().slot2dIndex.create();
		Assert.notNull(instance, "Codegen instance should be created");

		// Typed 2D accessor
		final slot00 = instance.getSlot_cell(0, 0);
		Assert.notNull(slot00, "Codegen should have cell slot (0,0)");
		final slot21 = instance.getSlot_cell(2, 1);
		Assert.notNull(slot21, "Codegen should have cell slot (2,1)");

		// Generic dispatcher
		final slotG = instance.getSlot("cell", 0, 0);
		Assert.notNull(slotG, "Generic getSlot should work for 2D");

		// Content operations
		final content = new h2d.Object();
		slot00.setContent(content);
		Assert.isTrue(slot00.isOccupied(), "Should be occupied");
		slot00.clear();
		Assert.isTrue(slot00.isEmpty(), "Should be empty after clear");
	}

	// --- Test 84: slotContent Marker ---

	@Test
	public function test84_SlotContent(async:utest.Async):Void {
		setupTest(84, "slotContent", "#84: slotContent");
		VisualTestBase.pendingVisualTests++;
		async.setTimeout(15000);
		clearScene();

		// Build via builder
		var result:Dynamic = buildAndAddToScene("test/examples/84-slotContent/slotContent.manim", "slotContentDemo", 3.0);
		if (result == null) {
			Assert.fail("Failed to build slotContentDemo");
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		// Populate slots with content to visually demonstrate slotContent
		populateSlotContentDemo(result);

		var orderIdx = HtmlReportGenerator.reserveOrderIndex();
		var builderRaw = captureScreenshotRaw(1280, 720);

		// Phase 2: macro version
		clearScene();
		var macroInstance = createMp().slotContentDemo.create();
		macroInstance.setScale(3.0);
		s2d.addChild(macroInstance);
		populateSlotContentCodegen(macroInstance);
		if (testTitle != null && testTitle.length > 0) addTitleOverlay();

		var macroRaw = captureScreenshotRaw(1280, 720);
		Assert.pass();
		enqueueBuilderAndMacro(builderRaw, macroRaw, 0.9999, 0.9999, orderIdx);
		VisualTestBase.pendingVisualTests--;
		async.done();
	}

	function buildContentBlock():h2d.Object {
		var fileContent = byte.ByteData.ofString(sys.io.File.getContent("test/examples/84-slotContent/slotContent.manim"));
		var loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
		var builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, "slotContent.manim");
		var block = builder.buildWithParameters("contentBlock", new Map());
		return block.object;
	}

	function populateSlotContentDemo(result:Dynamic):Void {
		var br:bh.multianim.MultiAnimBuilder.BuilderResult = result;
		br.getSlot("slotA").setContent(buildContentBlock());
		var contentB = buildContentBlock();
		contentB.alpha = 0.5;
		br.getSlot("slotB").setContent(contentB);
		br.getSlot("slotC").setContent(buildContentBlock());
	}

	function populateSlotContentCodegen(instance:Dynamic):Void {
		var slotA:bh.multianim.MultiAnimBuilder.SlotHandle = instance.getSlot_slotA();
		slotA.setContent(buildContentBlock());
		var slotB:bh.multianim.MultiAnimBuilder.SlotHandle = instance.getSlot_slotB();
		var contentB = buildContentBlock();
		contentB.alpha = 0.5;
		slotB.setContent(contentB);
		var slotC:bh.multianim.MultiAnimBuilder.SlotHandle = instance.getSlot_slotC();
		slotC.setContent(buildContentBlock());
	}

	@Test
	public function testSlotContentBuilder():Void {
		final fileContent = byte.ByteData.ofString(sys.io.File.getContent("test/examples/84-slotContent/slotContent.manim"));
		final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
		final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, "slotContent.manim");
		final result = builder.buildWithParameters("slotContentDemo", new Map());

		// Slot with slotContent marker — decoration stays visible
		final slotA = result.getSlot("slotA");
		Assert.notNull(slotA, "Should have slotA");
		final visibleBefore = countVisibleChildren(slotA.container);
		Assert.isTrue(visibleBefore > 0, "Default decoration should be visible");

		final custom = new h2d.Object();
		slotA.setContent(custom);
		Assert.equals(custom, slotA.getContent());
		final visibleAfter = countVisibleChildren(slotA.container);
		Assert.isTrue(visibleAfter >= visibleBefore, "Decoration should remain visible after setContent with slotContent");

		slotA.clear();
		Assert.isNull(slotA.getContent(), "Content cleared");
		Assert.isTrue(countVisibleChildren(slotA.container) >= visibleBefore, "Decoration still visible after clear");

		// slotB: decoration before slotContent renders behind content
		final slotB = result.getSlot("slotB");
		Assert.notNull(slotB, "Should have slotB");

		// slotC: decoration after slotContent renders over content
		final slotC = result.getSlot("slotC");
		Assert.notNull(slotC, "Should have slotC");

		// Plain slot (without slotContent) — should hide defaults on setContent
		final plain = result.getSlot("plain");
		Assert.notNull(plain, "Should have plain slot");
		final plainVisibleBefore = countVisibleChildren(plain.container);
		Assert.isTrue(plainVisibleBefore > 0, "Plain defaults visible");

		plain.setContent(new h2d.Object());
		final firstDefault = plain.container.getChildAt(0);
		Assert.isFalse(firstDefault.visible, "Plain defaults hidden after setContent");

		plain.clear();
		Assert.isTrue(countVisibleChildren(plain.container) == plainVisibleBefore, "Plain defaults visible after clear");
	}

	@Test
	public function testSlotContentCodegen():Void {
		final instance = createMp().slotContentDemo.create();
		Assert.notNull(instance, "Codegen instance should be created");

		// Typed accessor
		final slotA:bh.multianim.MultiAnimBuilder.SlotHandle = instance.getSlot_slotA();
		Assert.notNull(slotA, "Codegen should have slotA");

		// Decoration visible, set content, decoration still visible
		final visibleBefore = countVisibleChildren(slotA.container);
		Assert.isTrue(visibleBefore > 0, "Decoration visible");

		final custom = new h2d.Object();
		slotA.setContent(custom);
		Assert.equals(custom, slotA.getContent());
		Assert.isTrue(countVisibleChildren(slotA.container) >= visibleBefore, "Decoration remains visible");

		slotA.clear();
		Assert.isNull(slotA.getContent());
	}

	// --- Test 85: fontHeight ---

	@Test
	public function test85_FontHeight(async:utest.Async):Void {
		simpleMacroTest(85, "fontHeight", () -> createMp().fontHeight.create(), async, null, null, 4.0);
	}

	// --- Test 86: layoutAlign ---

	@Test
	public function test86_LayoutAlign(async:utest.Async):Void {
		setupTest(86, "layoutAlign");
		builderAndMacroScreenshotAndCompare("test/examples/86-layoutAlign/layoutAlign.manim", "layoutAlign",
			() -> createMp().layoutAlign.create(), async, null, null, 1.0);
	}

	// ==================== ColorVerification: visual (3-image) ====================

	@Test
	public function test88_ColorVerification(async:utest.Async):Void {
		simpleMacroTest(88, "colorVerification", () -> createMp().colorVerification.create(), async, null, null, null, 0.999);
	}

	// ==================== RotateDemo: macro comparison ====================

	@Test
	public function test90_RotateDemo(async:utest.Async):Void {
		setupTest(90, "rotateDemo");
		builderAndMacroScreenshotAndCompare("test/examples/90-rotateDemo/rotateDemo.manim", "rotateDemo",
			() -> createMp().rotateDemo.create(), async);
	}

	// ==================== TextInput: visual (builder-only) ====================

	@Test
	public function test89_TextInput(async:utest.Async):Void {
		setupTest(89, "textInput");
		VisualTestBase.pendingVisualTests++;
		async.setTimeout(10000);
		clearScene();

		final animFilePath = 'test/examples/89-textInput/textInput.manim';
		final programmables = ["textInput", "textInputGrey", "textInputTitle", "textInputTitleGrey"];
		final statuses = ["normal", "hover", "focused", "disabled"];
		final scale = 2.0;
		final groupColSpacing:Float = 320;
		final groupRowSpacing:Float = 200;
		final statusRowSpacing:Float = 35;

		try {
			var fileContent = byte.ByteData.ofString(sys.io.File.getContent(animFilePath));
			var loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
			var builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, animFilePath);

			var container = new h2d.Object(s2d);
			container.setScale(scale);

			for (pi in 0...programmables.length) {
				var groupCol = pi % 2;
				var groupRow = Std.int(pi / 2);
				for (si in 0...statuses.length) {
					var params = new Map<String, Dynamic>();
					params.set("status", statuses[si]);
					var built = builder.buildWithParameters(programmables[pi], params);
					if (built != null && built.object != null) {
						built.object.setPosition(
							groupCol * groupColSpacing + 10,
							groupRow * groupRowSpacing + si * statusRowSpacing + 10
						);
						container.addChild(built.object);
					}
				}
			}
		} catch (e:Dynamic) {
			var msg = 'Build threw exception for textInput variants: $e';
			Assert.fail(msg);
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		var orderIdx = HtmlReportGenerator.reserveOrderIndex();
		var builderRaw = captureScreenshotRaw(1280, 720);
		Assert.notNull(builderRaw, "Screenshot should be non-empty");
		enqueueBuilder(builderRaw, 1.0, orderIdx);
		VisualTestBase.pendingVisualTests--;
		async.done();
	}

	// ==================== Named range: visual ====================

	@Test
	public function test91_NamedRange(async:utest.Async):Void {
		simpleMacroTest(91, "namedRange", () -> createMp().namedRange.create(), async);
	}

	// ==================== Named range: macro unit tests ====================

	@Test
	public function testNamedRangeMacroLoopVarValues():Void {
		// Verify macro codegen produces correct loop variable values (not raw iteration indices).
		final instance = createMp().namedRange.create();
		final allTexts = findAllTextDescendants(instance);

		// Row 3: range(from: 1, to: 10, step: 2) => text should show 1,3,5,7,9 (green #00ff00)
		final greenTexts = allTexts.filter(t -> t.textColor == 0xFF00ff00);
		Assert.equals(5, greenTexts.length);
		if (greenTexts.length == 5) {
			Assert.equals("1", greenTexts[0].text);
			Assert.equals("3", greenTexts[1].text);
			Assert.equals("5", greenTexts[2].text);
			Assert.equals("7", greenTexts[3].text);
			Assert.equals("9", greenTexts[4].text);
		}

		// Row 9: range(from: 0, to: 20, step: 5) => text should show 0,5,10,15,20 (red #ff4444)
		final redTexts = allTexts.filter(t -> t.textColor == 0xFFff4444);
		Assert.equals(5, redTexts.length);
		if (redTexts.length == 5) {
			Assert.equals("0", redTexts[0].text);
			Assert.equals("5", redTexts[1].text);
			Assert.equals("10", redTexts[2].text);
			Assert.equals("15", redTexts[3].text);
			Assert.equals("20", redTexts[4].text);
		}

		// Row 4: range(from: 0, until: 10, step: 3) => text should show 0,3,6,9 (orange #ff8800)
		final orangeTexts = allTexts.filter(t -> t.textColor == 0xFFff8800);
		Assert.equals(4, orangeTexts.length);
		if (orangeTexts.length == 4) {
			Assert.equals("0", orangeTexts[0].text);
			Assert.equals("3", orangeTexts[1].text);
			Assert.equals("6", orangeTexts[2].text);
			Assert.equals("9", orangeTexts[3].text);
		}
	}

	// ==================== Rich text: visual ====================

	@Test
	public function test92_RichText(async:utest.Async):Void {
		simpleMacroTest(92, "richText", () -> createMp().richText.create(), async);
	}

	// ==================== Rich text codegen: unit tests ====================

	@Test
	public function testRichTextCodegenCreate():Void {
		final mp = createMp();
		final rt = mp.richText.create();
		Assert.notNull(rt, "RichText should be created");
		Assert.isTrue(rt.numChildren > 0, "Root should have children");
	}

	@Test
	public function testRichTextCodegenSetStyleColor():Void {
		final mp = createMp();
		final rt = mp.richText.create();
		// setStyleColor_damage should exist and not throw
		rt.setStyleColor_damage(0xFF0000);
		Assert.isTrue(rt.numChildren > 0, "Should still have children after style color change");
	}

	@Test
	public function testRichTextCodegenSetStyleFont():Void {
		final mp = createMp();
		final rt = mp.richText.create();
		// setStyleFont_em should exist and not throw (em has font("dd"))
		rt.setStyleFont_em("dd");
		Assert.isTrue(rt.numChildren > 0, "Should still have children after style font change");
	}

	@Test
	public function testRichTextCodegenSetImageTile():Void {
		final mp = createMp();
		final rt = mp.richText.create();
		// setImageTile_coin should exist and not throw
		final tile = h2d.Tile.fromColor(0xFF0000, 8, 8);
		rt.setImageTile_coin(tile);
		Assert.isTrue(rt.numChildren > 0, "Should still have children after image tile change");
	}

	@Test
	public function testRichTextCodegenSetStyleColorNull():Void {
		final mp = createMp();
		final rt = mp.richText.create();
		// Setting null should remove the style color override
		rt.setStyleColor_damage(null);
		Assert.isTrue(rt.numChildren > 0, "Should still have children after null color");
	}

	// ==================== Curve operations: visual ====================

	@Test
	public function test93_CurveOperations(async:utest.Async):Void {
		setupTest(93, "curveOperations");
		VisualTestBase.pendingVisualTests++;
		async.setTimeout(15000);

		final animFilePath = "test/examples/93-curveOperations/curveOperations.manim";
		final sizeX = 1280;
		final sizeY = 720;
		final curveNames = [
			"base", "envelope", "linear",
			"multiplied", "composed", "inverted", "scaled", "invertedScaled"
		];

		// Phase 1: builder
		clearScene();
		try {
			final fileContent = byte.ByteData.ofString(sys.io.File.getContent(animFilePath));
			final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
			final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, animFilePath);

			final curves = builder.getCurves();

			final g = new h2d.Graphics(s2d);
			final font = loader.loadFont("m3x6");

			drawEasingCurvesVisualization(g, font, curves, curveNames, s2d);

			if (testTitle != null && testTitle.length > 0) addTitleOverlay();
		} catch (e:Dynamic) {
			var msg = 'Builder threw: $e';
			reportBuildFailure(msg);
			Assert.fail(msg);
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		var orderIdx = HtmlReportGenerator.reserveOrderIndex();
		var builderRaw:Null<ImageProcessingPool.RawPixels> = null;
		try {
			builderRaw = captureScreenshotRaw(sizeX, sizeY);
		} catch (e:Dynamic) {
			Assert.fail('Builder screenshot threw: $e');
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		// Phase 2: macro
		clearScene();
		try {
			final mp = createMp();
			final g = new h2d.Graphics(s2d);
			final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
			final font = loader.loadFont("m3x6");

			mp.curveOperations.create();

			final macroCurves = new Map<String, bh.paths.Curve.ICurve>();
			macroCurves.set("base", mp.curveOperations.getCurve_base());
			macroCurves.set("envelope", mp.curveOperations.getCurve_envelope());
			macroCurves.set("linear", mp.curveOperations.getCurve_linear());
			macroCurves.set("multiplied", mp.curveOperations.getCurve_multiplied());
			macroCurves.set("composed", mp.curveOperations.getCurve_composed());
			macroCurves.set("inverted", mp.curveOperations.getCurve_inverted());
			macroCurves.set("scaled", mp.curveOperations.getCurve_scaled());
			macroCurves.set("invertedScaled", mp.curveOperations.getCurve_invertedScaled());
			drawEasingCurvesVisualization(g, font, macroCurves, curveNames, s2d);

			if (testTitle != null && testTitle.length > 0) addTitleOverlay();
		} catch (e:Dynamic) {
			Assert.fail('Macro threw: $e');
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		var macroRaw = captureScreenshotRaw(sizeX, sizeY);
		Assert.pass();
		enqueueBuilderAndMacro(builderRaw, macroRaw, 1.0, 1.0, orderIdx);
		VisualTestBase.pendingVisualTests--;
		async.done();
	}

	// ==================== Built-in easing names in curve operations: visual ====================

	@Test
	public function test94_BuiltinCurves(async:utest.Async):Void {
		setupTest(94, "builtinCurves");
		VisualTestBase.pendingVisualTests++;
		async.setTimeout(15000);

		final animFilePath = "test/examples/94-builtinCurves/builtinCurves.manim";
		final sizeX = 1280;
		final sizeY = 720;
		final curveNames = [
			"envelope",
			"mulEasing", "compEasing", "invEasing", "scaleEasing"
		];

		// Phase 1: builder
		clearScene();
		try {
			final fileContent = byte.ByteData.ofString(sys.io.File.getContent(animFilePath));
			final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
			final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, animFilePath);

			final curves = builder.getCurves();

			final g = new h2d.Graphics(s2d);
			final font = loader.loadFont("m3x6");

			drawEasingCurvesVisualization(g, font, curves, curveNames, s2d);

			if (testTitle != null && testTitle.length > 0) addTitleOverlay();
		} catch (e:Dynamic) {
			var msg = 'Builder threw: $e';
			reportBuildFailure(msg);
			Assert.fail(msg);
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		var orderIdx = HtmlReportGenerator.reserveOrderIndex();
		var builderRaw:Null<ImageProcessingPool.RawPixels> = null;
		try {
			builderRaw = captureScreenshotRaw(sizeX, sizeY);
		} catch (e:Dynamic) {
			Assert.fail('Builder screenshot threw: $e');
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		// Phase 2: macro
		clearScene();
		try {
			final mp = createMp();
			final g = new h2d.Graphics(s2d);
			final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
			final font = loader.loadFont("m3x6");

			mp.builtinCurves.create();

			final macroCurves = new Map<String, bh.paths.Curve.ICurve>();
			macroCurves.set("envelope", mp.builtinCurves.getCurve_envelope());
			macroCurves.set("mulEasing", mp.builtinCurves.getCurve_mulEasing());
			macroCurves.set("compEasing", mp.builtinCurves.getCurve_compEasing());
			macroCurves.set("invEasing", mp.builtinCurves.getCurve_invEasing());
			macroCurves.set("scaleEasing", mp.builtinCurves.getCurve_scaleEasing());
			drawEasingCurvesVisualization(g, font, macroCurves, curveNames, s2d);

			if (testTitle != null && testTitle.length > 0) addTitleOverlay();
		} catch (e:Dynamic) {
			Assert.fail('Macro threw: $e');
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		var macroRaw = captureScreenshotRaw(sizeX, sizeY);
		Assert.pass();
		enqueueBuilderAndMacro(builderRaw, macroRaw, 1.0, 1.0, orderIdx);
		VisualTestBase.pendingVisualTests--;
		async.done();
	}

	// ==================== Transition declarations: visual ====================

	/**
	 * Visual test for all 6 transition types captured mid-animation.
	 * Layout per row: [label] [state A] [mid-transition at t=0.25] [state B]
	 * Builder and codegen paths are compared for parity.
	 */
	@Test
	public function test95_Transition(async:utest.Async):Void {
		setupTest(95, "transition");
		VisualTestBase.pendingVisualTests++;
		async.setTimeout(15000);

		final animFilePath = "test/examples/95-transition/transition.manim";
		final sizeX = 1280;
		final sizeY = 720;
		final scale = 2.5;
		final rowH = 40.0;
		final colLabel = 0.0;
		final colA = 45.0; // "before" static state
		final colMid = 120.0; // mid-transition
		final colB = 195.0; // "after" static state
		final names = ["transFade", "transCrossfade", "transCrossfadeEased", "transFlipX", "transFlipY", "transSlideLeft", "transSlideDown"];
		final labels = ["fade", "crossfade", "xfadeEased", "flipX", "flipY", "slideLeft", "slideDown"];

		// Phase 1: builder
		clearScene();
		var container = new h2d.Object(s2d);
		container.setScale(scale);

		var tm = new bh.base.TweenManager();
		try {
			final fileContent = byte.ByteData.ofString(sys.io.File.getContent(animFilePath));
			final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
			final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, animFilePath);
			builder.tweenManager = tm;

			final font = loader.loadFont("dd");

			for (i in 0...names.length) {
				final y = i * rowH;

				// Label
				if (font != null) {
					var text = new h2d.Text(font, container);
					text.text = labels[i];
					text.textColor = 0xFFFFFF;
					text.setPosition(colLabel, y + 10);
				}

				// State A (default, no transition needed)
				final stateA = builder.buildWithParameters(names[i], new Map());
				stateA.object.setPosition(colA, y);
				container.addChild(stateA.object);

				// Mid-transition (incremental, trigger change, advance time)
				final mid = builder.buildWithParameters(names[i], new Map(), null, null, true);
				mid.object.setPosition(colMid, y);
				container.addChild(mid.object);
				mid.setParameter("mode", "b");

				// State B (built with mode=b, no transition)
				final paramsB = new Map<String, Dynamic>();
				paramsB.set("mode", "b");
				final stateB = builder.buildWithParameters(names[i], paramsB);
				stateB.object.setPosition(colB, y);
				container.addChild(stateB.object);
			}
		} catch (e:Dynamic) {
			Assert.fail('Builder threw: $e');
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		tm.update(0.001); // skip first dt
		tm.update(0.25); // advance to 25% of 1.0s transitions

		if (testTitle != null && testTitle.length > 0) addTitleOverlay();
		var orderIdx = HtmlReportGenerator.reserveOrderIndex();
		var builderRaw = captureScreenshotRaw(sizeX, sizeY);

		// Phase 2: codegen
		clearScene();
		var mc = new h2d.Object(s2d);
		mc.setScale(scale);

		var tm2 = new bh.base.TweenManager();
		try {
			final mp = createMp();
			final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
			final font = loader.loadFont("dd");

			// Each row: label, state A, mid-transition, state B
			// Row 0: fade
			addTransLabel(mc, font, "fade", colLabel, 0 * rowH + 10);
			addAt(mc, mp.transFade.create(), colA, 0 * rowH);
			mp.transFade.tweenManager = tm2;
			var m0 = mp.transFade.create(); m0.setPosition(colMid, 0 * rowH); mc.addChild(m0); m0.setMode(1);
			mp.transFade.tweenManager = null;
			addAt(mc, mp.transFade.create(1), colB, 0 * rowH);

			// Row 1: crossfade
			addTransLabel(mc, font, "crossfade", colLabel, 1 * rowH + 10);
			addAt(mc, mp.transCrossfade.create(), colA, 1 * rowH);
			mp.transCrossfade.tweenManager = tm2;
			var m1 = mp.transCrossfade.create(); m1.setPosition(colMid, 1 * rowH); mc.addChild(m1); m1.setMode(1);
			mp.transCrossfade.tweenManager = null;
			addAt(mc, mp.transCrossfade.create(1), colB, 1 * rowH);

			// Row 2: xfadeEased (non-linear easing regression guard)
			addTransLabel(mc, font, "xfadeEased", colLabel, 2 * rowH + 10);
			addAt(mc, mp.transCrossfadeEased.create(), colA, 2 * rowH);
			mp.transCrossfadeEased.tweenManager = tm2;
			var mE = mp.transCrossfadeEased.create(); mE.setPosition(colMid, 2 * rowH); mc.addChild(mE); mE.setMode(1);
			mp.transCrossfadeEased.tweenManager = null;
			addAt(mc, mp.transCrossfadeEased.create(1), colB, 2 * rowH);

			// Row 3: flipX
			addTransLabel(mc, font, "flipX", colLabel, 3 * rowH + 10);
			addAt(mc, mp.transFlipX.create(), colA, 3 * rowH);
			mp.transFlipX.tweenManager = tm2;
			var m2 = mp.transFlipX.create(); m2.setPosition(colMid, 3 * rowH); mc.addChild(m2); m2.setMode(1);
			mp.transFlipX.tweenManager = null;
			addAt(mc, mp.transFlipX.create(1), colB, 3 * rowH);

			// Row 4: flipY
			addTransLabel(mc, font, "flipY", colLabel, 4 * rowH + 10);
			addAt(mc, mp.transFlipY.create(), colA, 4 * rowH);
			mp.transFlipY.tweenManager = tm2;
			var m3 = mp.transFlipY.create(); m3.setPosition(colMid, 4 * rowH); mc.addChild(m3); m3.setMode(1);
			mp.transFlipY.tweenManager = null;
			addAt(mc, mp.transFlipY.create(1), colB, 4 * rowH);

			// Row 5: slideLeft
			addTransLabel(mc, font, "slideLeft", colLabel, 5 * rowH + 10);
			addAt(mc, mp.transSlideLeft.create(), colA, 5 * rowH);
			mp.transSlideLeft.tweenManager = tm2;
			var m4 = mp.transSlideLeft.create(); m4.setPosition(colMid, 5 * rowH); mc.addChild(m4); m4.setMode(1);
			mp.transSlideLeft.tweenManager = null;
			addAt(mc, mp.transSlideLeft.create(1), colB, 5 * rowH);

			// Row 6: slideDown
			addTransLabel(mc, font, "slideDown", colLabel, 6 * rowH + 10);
			addAt(mc, mp.transSlideDown.create(), colA, 6 * rowH);
			mp.transSlideDown.tweenManager = tm2;
			var m5 = mp.transSlideDown.create(); m5.setPosition(colMid, 6 * rowH); mc.addChild(m5); m5.setMode(1);
			mp.transSlideDown.tweenManager = null;
			addAt(mc, mp.transSlideDown.create(1), colB, 6 * rowH);
		} catch (e:Dynamic) {
			Assert.fail('Codegen threw: $e');
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		tm2.update(0.001);
		tm2.update(0.25);

		if (testTitle != null && testTitle.length > 0) addTitleOverlay();
		var macroRaw = captureScreenshotRaw(sizeX, sizeY);

		Assert.pass();
		enqueueBuilderAndMacro(builderRaw, macroRaw, 0.998, 0.998, orderIdx);

		VisualTestBase.pendingVisualTests--;
		async.done();
	}

	// ==================== Auto-fit text: visual ====================

	@Test
	public function test96_AutoFit(async:utest.Async):Void {
		simpleMacroTest(96, "autoFit", () -> createMp().autoFit.create(), async, null, null, null, 0.99);
	}

	@Test
	public function test97_FlowConditional(async:utest.Async):Void {
		simpleMacroTest(97, "flowConditional", () -> createMp().flowConditional.create(), async, null, null, null, 0.999);
	}

	@Test
	public function test98_CustomFilter(async:utest.Async):Void {
		simpleMacroTest(98, "customFilter", () -> createMp().customFilter.create(), async, null, null, null, 0.97);
	}

	@Test
	public function test100_SwitchDemo(async:utest.Async):Void {
		simpleMacroTest(100, "switchDemo", () -> createMp().switchDemo.create(), async);
	}

	// ==================== Root Properties: pos+scale+rotation+alpha+filter on programmable root ====================

	@Test
	public function test105_RootProperties(async:utest.Async):Void {
		simpleMacroTest(105, "rootProperties", () -> createMp().rootProperties.create(), async, null, null, 1.0, 0.9999);
	}

	// ==================== AnimFlip: flipX/flipY in .anim files (#13) ====================

	@Test
	public function test101_AnimFlip(async:utest.Async):Void {
		setupTest(101, "animFlip");
		VisualTestBase.pendingVisualTests++;
		async.setTimeout(15000);

		final animFilePath = "test/examples/101-animFlip/animFlip.manim";
		final sizeX = 1280;
		final sizeY = 720;

		// Phase 1: builder — build, freeze AnimSMs, screenshot
		clearScene();
		var builderResult = buildAndAddToScene(animFilePath, "animFlip");
		if (builderResult == null) {
			Assert.fail("Failed to build animFlip from builder");
			VisualTestBase.pendingVisualTests--;
			async.done();
			return;
		}

		for (a in findAllAnimSM(builderResult.object))
			a.externallyDriven = true;

		var orderIdx = HtmlReportGenerator.reserveOrderIndex();
		var builderRaw = captureScreenshotRaw(sizeX, sizeY);

		// Phase 2: macro — create, freeze AnimSMs, screenshot
		clearScene();
		var macroRoot = createMp().animFlip.create();
		s2d.addChild(macroRoot);

		for (a in findAllAnimSM(macroRoot))
			a.externallyDriven = true;

		if (testTitle != null && testTitle.length > 0)
			addTitleOverlay();

		var macroRaw = captureScreenshotRaw(sizeX, sizeY);
		Assert.pass();
		enqueueBuilderAndMacro(builderRaw, macroRaw, 1.0, 1.0, orderIdx);

		VisualTestBase.pendingVisualTests--;
		async.done();
	}

	// ==================== Transition declarations: codegen unit ====================

	@Test
	public function testCodegenSlidePresenceTransitionLeavesReparentedObjectAlone():Void {
		// CodegenTransitionHelper.executePresenceTransition's hide branches close over
		// `parent` and the pre-transition x/y/alpha, then on tween completion call
		// capturedParent.removeChild(capturedObj) and restore those properties. If user
		// code reparents the conditional element mid-transition, the removeChild silently
		// no-ops on the wrong parent, but the property restores still fire — clobbering
		// the user's state on an object that has left the helper's ownership. The slide
		// hide branch makes this most visible: x and y get snapped back to preX/preY.
		// Correct behavior is to leave the object untouched once its parent has changed.
		final tm = new bh.base.TweenManager();
		final mp = createMp();
		mp.transSlideLeft.tweenManager = tm;
		final instTyped = mp.transSlideLeft.create();
		final inst:h2d.Object = instTyped;

		// The conditional element is a direct child of `inst`; walk up from the visible
		// bitmap so the test does not depend on whether codegen wraps the bitmap.
		final visibleBitmaps = findVisibleBitmapDescendants(inst);
		Assert.equals(1, visibleBitmaps.length, "expected exactly one visible bitmap at start");
		var conditional:h2d.Object = visibleBitmaps[0];
		while (conditional.parent != null && conditional.parent != inst) conditional = conditional.parent;
		Assert.equals(inst, conditional.parent, "conditional element should be a direct child of inst");
		final preX = conditional.x;

		// Trigger the slide-left hide transition (slide(left, 1.0, 80)).
		instTyped.setMode(1);
		Assert.isTrue(tm.hasTweens(conditional), "slide hide tween should be active after setMode");

		// Advance partway through the 1.0s tween.
		tm.update(0.0); // consumed by skipFirstDt
		tm.update(0.4);

		// User code takes ownership of the conditional element mid-transition.
		final userContainer = new h2d.Object();
		userContainer.addChild(conditional);
		Assert.equals(userContainer, conditional.parent, "user reparent should stick before completion");

		// Drive the tween to completion. With the bug, onComplete still restores
		// alpha=preAlpha and x=preX/y=preY on the user-owned object. With the fix,
		// the ownership check skips the restore and x stays at the tween's end value
		// (preX - 80 for slide-left).
		tm.update(1.0);

		Assert.equals(userContainer, conditional.parent, "user reparent must be preserved past completion");
		Assert.isTrue(conditional.x < preX - 10.0,
			'x should reflect slide tween end state (preX - slideOffset), not be restored to preX. preX=$preX got x=' + conditional.x);
	}

	// ==================== @switch + repeatable: codegen incremental ====================

	@Test
	public function testCodegenSwitchRepeatableSwitchArm():Void {
		// Codegen: switch arm changes, repeatable count stays — element count and size should update
		final mp = createMp();
		final instance = mp.switchRepeat.create();
		Assert.notNull(instance, "switchRepeat should be created");

		// Initial: mode=items, count=3 → 3 green bitmaps (10px)
		var bitmaps = findVisibleBitmapDescendants(instance);
		Assert.equals(3, bitmaps.length);
		Assert.equals(10, Std.int(bitmaps[0].tile.width));

		// Switch to grid → 3 red bitmaps (20px)
		instance.setMode(1); // grid
		bitmaps = findVisibleBitmapDescendants(instance);
		Assert.equals(3, bitmaps.length);
		Assert.equals(20, Std.int(bitmaps[0].tile.width));

		// Switch back to items → 3 green (10px)
		instance.setMode(0); // items
		bitmaps = findVisibleBitmapDescendants(instance);
		Assert.equals(3, bitmaps.length);
		Assert.equals(10, Std.int(bitmaps[0].tile.width));
	}

	@Test
	public function testCodegenSwitchRepeatableCountChange():Void {
		// Codegen: repeatable count changes within active switch arm
		final mp = createMp();
		final instance = mp.switchRepeat.create();

		// Initial: mode=items, count=3
		var bitmaps = findVisibleBitmapDescendants(instance);
		Assert.equals(3, bitmaps.length);

		// Increase count to 5
		instance.setCount(5);
		bitmaps = findVisibleBitmapDescendants(instance);
		Assert.equals(5, bitmaps.length);
		Assert.equals(10, Std.int(bitmaps[0].tile.width));

		// Decrease count to 1
		instance.setCount(1);
		bitmaps = findVisibleBitmapDescendants(instance);
		Assert.equals(1, bitmaps.length);
	}

	@Test
	public function testCodegenSwitchFixedRepeatDifferentCounts():Void {
		// Codegen: arms have different fixed repeatable counts
		final mp = createMp();
		final instance = mp.switchFixedRepeat.create();

		// Initial: circles → 4 blue (10px)
		var bitmaps = findVisibleBitmapDescendants(instance);
		Assert.equals(4, bitmaps.length);
		Assert.equals(10, Std.int(bitmaps[0].tile.width));

		// Switch to squares → 2 yellow (30px)
		instance.setStyle(1); // squares
		bitmaps = findVisibleBitmapDescendants(instance);
		Assert.equals(2, bitmaps.length);
		Assert.equals(30, Std.int(bitmaps[0].tile.width));

		// Switch back → 4 blue
		instance.setStyle(0); // circles
		bitmaps = findVisibleBitmapDescendants(instance);
		Assert.equals(4, bitmaps.length);
		Assert.equals(10, Std.int(bitmaps[0].tile.width));
	}

	@Test
	public function testCodegenSwitchTextInterpolation():Void {
		// Codegen: text with $param interpolation — changing inner param re-renders text
		final mp = createMp();
		final instance = mp.switchText.create();
		var texts = findAllTextDescendants(instance);
		Assert.equals(1, texts.length);
		Assert.equals("HP: 42", texts[0].text);

		// Change value only (stay in same arm)
		instance.setValue(99);
		texts = findAllTextDescendants(instance);
		Assert.equals(1, texts.length);
		Assert.equals("HP: 99", texts[0].text);

		// Switch arm
		instance.setMode(1); // mp
		texts = findAllTextDescendants(instance);
		Assert.equals(1, texts.length);
		Assert.equals("MP: 99", texts[0].text);
	}

	@Test
	public function testCodegenSwitchNested():Void {
		// Codegen: nested @switch — outer on shape, inner on size
		final mp = createMp();
		final instance = mp.switchNested.create();

		// Initial: circle+small → 10x10 green
		var bitmaps = findVisibleBitmapDescendants(instance);
		Assert.equals(1, bitmaps.length);
		Assert.equals(10, Std.int(bitmaps[0].tile.width));

		// Change inner param only
		instance.setSize(1); // big
		bitmaps = findVisibleBitmapDescendants(instance);
		Assert.equals(1, bitmaps.length);
		Assert.equals(20, Std.int(bitmaps[0].tile.width));

		// Change outer param — inner should reflect current size=big
		instance.setShape(1); // square
		bitmaps = findVisibleBitmapDescendants(instance);
		Assert.equals(1, bitmaps.length);
		Assert.equals(20, Std.int(bitmaps[0].tile.width));

		// Both back to initial
		instance.setShape(0);
		instance.setSize(0);
		bitmaps = findVisibleBitmapDescendants(instance);
		Assert.equals(1, bitmaps.length);
		Assert.equals(10, Std.int(bitmaps[0].tile.width));
	}

	@Test
	public function testCodegenSwitchExprInSize():Void {
		// Codegen: $param expression in bitmap size — arm b uses $size * 2
		final mp = createMp();
		final instance = mp.switchExpr.create();

		// Initial: mode=a, size=10 → 10x10
		var bitmaps = findVisibleBitmapDescendants(instance);
		Assert.equals(1, bitmaps.length);
		Assert.equals(10, Std.int(bitmaps[0].tile.width));

		// Change size (stay in arm a) → 20x20
		instance.setSize(20);
		bitmaps = findVisibleBitmapDescendants(instance);
		Assert.equals(1, bitmaps.length);
		Assert.equals(20, Std.int(bitmaps[0].tile.width));

		// Switch to b with size=20 → 40x40
		instance.setMode(1); // b
		bitmaps = findVisibleBitmapDescendants(instance);
		Assert.equals(1, bitmaps.length);
		Assert.equals(40, Std.int(bitmaps[0].tile.width));

		// Change size to 5 in arm b → 10x10
		instance.setSize(5);
		bitmaps = findVisibleBitmapDescendants(instance);
		Assert.equals(1, bitmaps.length);
		Assert.equals(10, Std.int(bitmaps[0].tile.width));
	}

	@Test
	public function testCodegenSetColorParamAlphaBaked():Void {
		// Regression: codegen setter for PPTColor must alpha-bake the value.
		// .manim literals like #FF0000 are parser-baked to 0xFFFF0000, so @switch
		// arms compare against 0xFFFF0000. Without baking in the generated setter,
		// instance.setTint(0xFF0000) stored 0xFF0000 and no arm matched — falling
		// through to the default arm regardless of input.
		final mp = createMp();
		final instance = mp.colorSwitchWidths.create();

		// Initial: tint=#FFFFFF → default arm (44px)
		var bitmaps = findVisibleBitmapDescendants(instance);
		Assert.equals(1, bitmaps.length);
		Assert.equals(44, Std.int(bitmaps[0].tile.width));

		// Opaque red 0xFFFF0000 → first arm (11px). `setTint(0xFF0000)` no longer
		// works — under strict-D semantics it is transparent red (top byte = 0)
		// and misses every arm.
		instance.setTint(0xFFFF0000);
		bitmaps = findVisibleBitmapDescendants(instance);
		Assert.equals(1, bitmaps.length);
		Assert.equals(11, Std.int(bitmaps[0].tile.width));

		// Opaque green 0xFF00FF00 → second arm (22px)
		instance.setTint(0xFF00FF00);
		bitmaps = findVisibleBitmapDescendants(instance);
		Assert.equals(1, bitmaps.length);
		Assert.equals(22, Std.int(bitmaps[0].tile.width));

		// Opaque blue 0xFF0000FF → third arm (33px)
		instance.setTint(0xFF0000FF);
		bitmaps = findVisibleBitmapDescendants(instance);
		Assert.equals(1, bitmaps.length);
		Assert.equals(33, Std.int(bitmaps[0].tile.width));

		// Transparent 0x123456 → no arm matches → default arm (44px).
		instance.setTint(0x123456);
		bitmaps = findVisibleBitmapDescendants(instance);
		Assert.equals(1, bitmaps.length);
		Assert.equals(44, Std.int(bitmaps[0].tile.width));
	}

	@Test
	public function testCodegenCreateColorParamPreserved():Void {
		// The generated constructor writes PPTColor params through unchanged
		// (strict-D: Int is final). `create(0xFFFF0000)` lands on the #FF0000 arm.
		final mp = createMp();
		final instance = mp.colorSwitchWidths.create(0xFFFF0000);
		final bitmaps = findVisibleBitmapDescendants(instance);
		Assert.equals(1, bitmaps.length);
		Assert.equals(11, Std.int(bitmaps[0].tile.width));
	}

	@Test
	public function testCodegenCreateFromColorParam():Void {
		// createFrom anon-struct path preserves PPTColor ints verbatim.
		final mp = createMp();
		final instance = mp.colorSwitchWidths.createFrom({tint: 0xFF0000FF});
		final bitmaps = findVisibleBitmapDescendants(instance);
		Assert.equals(1, bitmaps.length);
		Assert.equals(33, Std.int(bitmaps[0].tile.width));
	}

	@Test
	public function testCodegenCreateFromColorParamEmpty():Void {
		// createFrom with an empty struct falls back to the parser-baked default (#FFFFFF
		// → 0xFFFFFFFF). Default arm fires (44px) because neither #FF0000/#00FF00/#0000FF
		// matches. Guards against the default flowing through without baking (e.g. if a
		// future change replaced the null-coalescing with direct field access).
		final mp = createMp();
		final instance = mp.colorSwitchWidths.createFrom({});
		final bitmaps = findVisibleBitmapDescendants(instance);
		Assert.equals(1, bitmaps.length);
		Assert.equals(44, Std.int(bitmaps[0].tile.width));
	}

	@Test
	public function testCodegenColorParamSemiTransparentAlphaPreserved():Void {
		// Semi-transparent alpha (top byte != 0) must be preserved unchanged through
		// the setter AND constructor — addAlphaIfNotPresent is a no-op when alpha is
		// already set. Also verifies that `.manim` #RRGGBBAA 8-digit literals round-trip
		// to AARRGGBB (Heaps) correctly so the arm compares against the same integer.
		final mp = createMp();

		// Constructor path: pass pre-baked AARRGGBB values directly.
		// #FF000080 (CSS RRGGBBAA) → 0x80FF0000 (Heaps AARRGGBB) → first arm (55px)
		final a = mp.colorSwitchAlpha.create(0x80FF0000);
		var bitmaps = findVisibleBitmapDescendants(a);
		Assert.equals(1, bitmaps.length);
		Assert.equals(55, Std.int(bitmaps[0].tile.width));

		// #00FF00A0 (CSS) → 0xA000FF00 (Heaps) → second arm (66px)
		final b = mp.colorSwitchAlpha.create(0xA000FF00);
		bitmaps = findVisibleBitmapDescendants(b);
		Assert.equals(1, bitmaps.length);
		Assert.equals(66, Std.int(bitmaps[0].tile.width));

		// Setter path: same values via setTint after construction.
		final c = mp.colorSwitchAlpha.create();
		c.setTint(0x80FF0000);
		bitmaps = findVisibleBitmapDescendants(c);
		Assert.equals(1, bitmaps.length);
		Assert.equals(55, Std.int(bitmaps[0].tile.width));

		c.setTint(0xA000FF00);
		bitmaps = findVisibleBitmapDescendants(c);
		Assert.equals(1, bitmaps.length);
		Assert.equals(66, Std.int(bitmaps[0].tile.width));

		// createFrom path: same values via anon struct.
		final d = mp.colorSwitchAlpha.createFrom({tint: 0x80FF0000});
		bitmaps = findVisibleBitmapDescendants(d);
		Assert.equals(1, bitmaps.length);
		Assert.equals(55, Std.int(bitmaps[0].tile.width));
	}

	@Test
	public function testCodegenColorParamTransparentPreserved():Void {
		// Strict-D: `setTint(0)` means "fully transparent" and is preserved
		// verbatim, landing on the `#00000000` arm (77px). `setTint(0xFF000000)`
		// is opaque black, landing on the `#000000` arm (88px). The two are now
		// distinguishable at runtime — previously the Int-boundary bake clobbered
		// 0 → 0xFF000000 so the transparent arm was unreachable.
		final mp = createMp();
		final a = mp.colorSwitchAlpha.create();

		a.setTint(0);
		var bitmaps = findVisibleBitmapDescendants(a);
		Assert.equals(1, bitmaps.length);
		Assert.equals(77, Std.int(bitmaps[0].tile.width),
			"setTint(0) must land on the transparent arm (#00000000) — if this fails, alpha baking has been reintroduced somewhere in the Int pipeline.");

		a.setTint(0xFF000000);
		bitmaps = findVisibleBitmapDescendants(a);
		Assert.equals(1, bitmaps.length);
		Assert.equals(88, Std.int(bitmaps[0].tile.width));

		final b = mp.colorSwitchAlpha.create(0);
		bitmaps = findVisibleBitmapDescendants(b);
		Assert.equals(1, bitmaps.length);
		Assert.equals(77, Std.int(bitmaps[0].tile.width));

		final c = mp.colorSwitchAlpha.createFrom({tint: 0});
		bitmaps = findVisibleBitmapDescendants(c);
		Assert.equals(1, bitmaps.length);
		Assert.equals(77, Std.int(bitmaps[0].tile.width));
	}

	// ==================== @switch arm context propagation (B1, B2) ====================

	// B1: @switch arm contains a graphics element with inner positions using
	// $grid.pos(...). drawGraphicsElements reads the gridCoordinateSystem
	// argument passed into build() — rebuildSwitchArmByOrdinal currently
	// passes `cast null`, so calculatePosition throws 'gridCoordinateSystem
	// is null' inside the arm. The failure surfaces both at initial construction
	// (the default arm is built through the same rebuild path) and on every
	// setter-driven switch flip.
	@Test
	public function testCodegenSwitchArmGridContext():Void {
		final mp = createMp();
		// Initial build: arm `a` has a graphics(rect..., rect...) using $grid.pos
		// Must not null-deref on the grid coordinate system.
		var threw = false;
		var errMsg = "";
		var instance:Dynamic = null;
		try {
			instance = mp.switchGridArm.create();
		} catch (e:Dynamic) {
			threw = true;
			errMsg = Std.string(e);
		}
		Assert.isFalse(threw,
			"switchGridArm.create() should not throw — arm build must inherit programmable's grid system (got: " + errMsg + ")");
		Assert.notNull(instance, "switchGridArm should be constructed");

		// Flip to arm b — same failure path at rebuild time.
		threw = false;
		errMsg = "";
		try {
			instance.setMode(1);
		} catch (e:Dynamic) {
			threw = true;
			errMsg = Std.string(e);
		}
		Assert.isFalse(threw,
			"switchGridArm.setMode(1) should not throw — arm rebuild must inherit programmable's grid system (got: " + errMsg + ")");
	}

	// B2: @switch arm with callback("name") placeholder — rebuild must inherit
	// the parent BuilderParameters.callback so user callbacks still fire after
	// a switch flip. Today rebuildSwitchArmByOrdinal constructs a fresh
	// `{callback: defaultCallback}` and the user callback is dropped.
	@Test
	public function testCodegenSwitchArmCallbackInheritance():Void {
		final mp = createMp();
		final instance = mp.switchCallbackArm.create(); // mode=a, callback-free arm

		// Reach into the underlying MultiAnimBuilder and install a custom
		// callback before triggering the switch flip. The instance's setter
		// will push/pop builder state around the rebuild; a correct
		// implementation propagates this callback into the arm build.
		final factory = mp.switchCallbackArm;
		final builder:bh.multianim.MultiAnimBuilder = @:privateAccess cast factory._builder;
		Assert.notNull(builder, "factory should have a builder after create()");

		var callbackInvocations = 0;
		final sentinel = new h2d.Object();
		@:privateAccess {
			builder.builderParams = {
				callback: (request) -> {
					return switch request {
						case bh.multianim.MultiAnimBuilder.CallbackRequest.Placeholder(name) if (name == "armPh"):
							callbackInvocations++;
							bh.multianim.MultiAnimBuilder.CallbackResult.CBRObject(sentinel);
						default:
							bh.multianim.MultiAnimBuilder.CallbackResult.CBRNoResult;
					};
				},
			};
		}

		instance.setMode(1); // flip to arm b, which has placeholder(nothing, callback("armPh"))

		Assert.equals(1, callbackInvocations,
			"arm b rebuild should invoke the parent's builderParams.callback for the placeholder");
		// The sentinel object returned by the callback should be part of the instance tree.
		Assert.isTrue(containsDescendant(instance, sentinel),
			"arm b placeholder should host the sentinel object produced by the user callback");
	}

	// B3: parameterized slot body uses $grid.pos(...). buildSlotContent used to
	// pass `cast null` for gridCS/hexCS, crashing on initial create and on every
	// slot setParameter flip. Mirrors the @switch arm fix in rebuildSwitchArmByOrdinal.
	@Test
	public function testCodegenSlotParamGridContext():Void {
		final mp = createMp();
		var threw = false;
		var errMsg = "";
		var instance:Dynamic = null;
		try {
			instance = mp.slotParamContextHost.create();
		} catch (e:Dynamic) {
			threw = true;
			errMsg = Std.string(e);
		}
		Assert.isFalse(threw,
			"slotParamContextHost.create() should not throw — parameterized slot build must inherit programmable's grid system (got: " + errMsg + ")");
		Assert.notNull(instance, "slotParamContextHost should be constructed");

		// Flip slot state to `on` — same failure path at slot setParameter time.
		// Use the typed getSlot_box() accessor (Dynamic dispatch of the generic
		// getSlot(name, ?index, ?indexY) hits a HashLink arity mismatch).
		final slot:bh.multianim.MultiAnimBuilder.SlotHandle = instance.getSlot_box();
		Assert.notNull(slot, "box slot handle should exist");
		threw = false;
		errMsg = "";
		try {
			slot.setParameter("state", "on");
		} catch (e:Dynamic) {
			threw = true;
			errMsg = Std.string(e);
		}
		Assert.isFalse(threw,
			"slot.setParameter('state', 'on') should not throw — slot rebuild must use inherited grid system (got: " + errMsg + ")");
	}

	// Regression: indexed names and slots declared inside @switch arms must be addressable
	// from codegen instances via getUpdatable2D / getSlot, and arm swaps must evict old
	// entries (single sink per switch ordinal).
	@Test
	public function testCodegenSwitchArmIndexedNames():Void {
		final mp = createMp();
		final instance:Dynamic = mp.switchArmNames.create(); // default layout=grid

		// Arm `grid` declares #gridCell[$x, $y] inside a repeatable2d(3, 2).
		// After initial build, getUpdatable2D should find cells at all (x, y) in the grid.
		final gridCell00:Null<h2d.Object> = instance.getUpdatable2D("gridCell", 0, 0);
		Assert.notNull(gridCell00, "gridCell[0,0] should be addressable after initial build");
		final gridCell21:Null<h2d.Object> = instance.getUpdatable2D("gridCell", 2, 1);
		Assert.notNull(gridCell21, "gridCell[2,1] should be addressable after initial build");

		// listItem belongs to the other arm — should not be present now.
		Assert.isFalse(instance.hasNameByIndex("listItem", 0),
			"listItem[0] must be absent before arm swap — only grid arm is active");
		Assert.raises(() -> instance.getUpdatableByIndex("listItem", 0), bh.multianim.BuilderError,
			"getUpdatableByIndex of an absent name throws (API-4)");

		// Flip to arm `list`. Old gridCell entries must be evicted; listItem entries present.
		instance.setLayout(1);

		Assert.isFalse(instance.hasName("gridCell 0 0"), "gridCell[0,0] should be evicted after swap to list arm");
		Assert.isFalse(instance.hasName("gridCell 2 1"), "gridCell[2,1] should be evicted after swap to list arm");
		Assert.raises(() -> instance.getUpdatable2D("gridCell", 0, 0), bh.multianim.BuilderError,
			"getUpdatable2D of an evicted name throws");
		final listItem0:Null<h2d.Object> = instance.getUpdatableByIndex("listItem", 0);
		Assert.notNull(listItem0, "listItem[0] should be addressable after arm swap to list");
		final listItem3:Null<h2d.Object> = instance.getUpdatableByIndex("listItem", 3);
		Assert.notNull(listItem3, "listItem[3] should be addressable after arm swap to list");

		// Swap back to grid — new gridCell entries should be fresh instances (old ones were evicted).
		instance.setLayout(0);
		final gridCell00again:Null<h2d.Object> = instance.getUpdatable2D("gridCell", 0, 0);
		Assert.notNull(gridCell00again, "gridCell[0,0] should reappear after swap back to grid arm");
		Assert.isFalse(instance.hasNameByIndex("listItem", 0),
			"listItem[0] should be evicted after swap back to grid");
	}

	// Indexed-name accessor on a static-unroll repeatable must report current visibility:
	// `get_name(idx)` returns null when the inner conditional hides that index, and the
	// live `h2d.Object` when the conditional shows it. Otherwise callers can mutate
	// alpha/transform/children on a detached object — silent dead state until/unless the
	// conditional flips back to visible.
	@Test
	public function testCodegenIndexedNamedHiddenReturnsNull():Void {
		final mp = createMp();
		final instance:Dynamic = mp.codegenRepeatShrink.create(); // count defaults to 5 — all 5 visible

		// Baseline: all five visible after construction.
		for (i in 0...5) {
			final cell:Null<h2d.Object> = instance.get_cell(i);
			Assert.notNull(cell, 'cell[$i] should exist with count=5');
			Assert.notNull(cell.parent, 'cell[$i] should be in scene graph with count=5');
		}

		// Shrink visibility to first two cells.
		instance.setCount(2);
		for (i in 0...2) {
			final cell:Null<h2d.Object> = instance.get_cell(i);
			Assert.notNull(cell, 'cell[$i] should still exist with count=2');
			Assert.notNull(cell.parent, 'cell[$i] should remain in scene graph with count=2');
		}
		for (i in 2...5) {
			Assert.isNull(instance.get_cell(i),
				'cell[$i] should be null after shrink to count=2 (currently invisible)');
		}

		// Grow back — previously-hidden indices reappear.
		instance.setCount(5);
		for (i in 0...5) {
			final cell:Null<h2d.Object> = instance.get_cell(i);
			Assert.notNull(cell, 'cell[$i] should reappear after regrow to count=5');
			Assert.notNull(cell.parent, 'cell[$i] should be re-attached after regrow to count=5');
		}
	}

	// Regression: slots, dynamicRefs and indexed names declared inside a PARAM-DEPENDENT
	// repeatable body must be reachable on codegen instances, the same way they already are
	// on builder results. A param-dependent count forces codegen down the runtime-rebuild
	// branch, which forwards these kinds to the builder via buildNodeByUniqueNameWithParams;
	// their registrations must persist into a sink the instance's getSlot / getDynamicRef /
	// getUpdatableByIndex dispatchers can reach. Without the sink, the builder result resolves
	// them but the codegen instance throws / returns null (the registrations are discarded into
	// a throwaway IR by buildSingleNodeWithParams).
	@Test
	public function testCodegenParamDepRepeatSlotReachable():Void {
		// Baseline: the builder result resolves all three kinds inside the param-dependent repeat.
		final fileContent = byte.ByteData.ofString(sys.io.File.getContent("test/examples/125-codegenRepeatSlot/repeatSlot.manim"));
		final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
		final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, "repeatSlot.manim");
		final result = builder.buildWithParameters("repeatSlotPanel", new Map()); // rows defaults to 2

		Assert.notNull(result.getSlot("cell", 0), "builder: cell slot 0 should resolve inside a param-dependent repeat");
		Assert.notNull(result.getSlot("cell", 1), "builder: cell slot 1 should resolve inside a param-dependent repeat");
		Assert.notNull(result.getUpdatableByIndex("tag", 0), "builder: tag[0] indexed name should resolve inside a param-dependent repeat");
		Assert.notNull(result.getDynamicRef("embed 0"), "builder: embed[0] dynamicRef should resolve inside a param-dependent repeat");

		// Codegen instance must match. These currently fail because the runtime-rebuild fallback
		// discards the slot/dynamicRef/indexed-name registrations.
		final mp = createMp();
		final instance:Dynamic = mp.repeatSlotPanel.create(); // rows defaults to 2

		var slot0:Null<bh.multianim.MultiAnimBuilder.SlotHandle> = null;
		try { slot0 = instance.getSlot("cell", 0, null); } catch (e:Dynamic) {}
		Assert.notNull(slot0, "codegen: cell slot 0 inside a param-dependent repeat should be addressable via getSlot");

		var slot1:Null<bh.multianim.MultiAnimBuilder.SlotHandle> = null;
		try { slot1 = instance.getSlot("cell", 1, null); } catch (e:Dynamic) {}
		Assert.notNull(slot1, "codegen: cell slot 1 inside a param-dependent repeat should be addressable via getSlot");

		var tag0:Null<h2d.Object> = null;
		try { tag0 = instance.getUpdatableByIndex("tag", 0); } catch (e:Dynamic) {}
		Assert.notNull(tag0, "codegen: tag[0] indexed name inside a param-dependent repeat should be addressable");

		var embed0:Null<bh.multianim.MultiAnimBuilder.BuilderResult> = null;
		try { embed0 = instance.getDynamicRef("embed 0"); } catch (e:Dynamic) {}
		Assert.notNull(embed0, "codegen: embed[0] dynamicRef inside a param-dependent repeat should be addressable");
	}

	// An indexed #seg[$i] dynamicRef inside a STATIC-count repeatable (count is a literal, so
	// codegen unrolls at macro time rather than building through the runtime sink). Each
	// unrolled iteration must register a distinct dynamicRef keyed "seg 0", "seg 1", ... and
	// stay reachable from the codegen instance — matching the builder. The codegen dynamicRef
	// tracking ignores node.updatableName and keys every iteration under the target
	// programmable name (last-writer-wins), so the indexed refs are unaddressable.
	// Fixture: test/examples/129-codegenIndexedDynamicRef/indexedDynamicRef.manim
	@Test
	public function testCodegenIndexedDynamicRefInStaticRepeatIsAddressable():Void {
		// Baseline: the builder result keys each iteration "seg 0".."seg 2".
		final fileContent = byte.ByteData.ofString(sys.io.File.getContent("test/examples/129-codegenIndexedDynamicRef/indexedDynamicRef.manim"));
		final loader:bh.base.ResourceLoader = TestResourceLoader.createLoader(false);
		final builder = bh.multianim.MultiAnimBuilder.load(fileContent, loader, "indexedDynamicRef.manim");
		final result = builder.buildWithParameters("indexedDynamicRef", new Map());

		Assert.notNull(result.getDynamicRef("seg 0"), "builder: seg[0] dynamicRef should resolve in a static repeat");
		Assert.notNull(result.getDynamicRef("seg 1"), "builder: seg[1] dynamicRef should resolve in a static repeat");
		Assert.notNull(result.getDynamicRef("seg 2"), "builder: seg[2] dynamicRef should resolve in a static repeat");
		Assert.notNull(result.getDynamicRefByIndex("seg", 1), "builder: getDynamicRefByIndex('seg', 1) should resolve in a static repeat");

		// Codegen instance must match — each unrolled indexed dynamicRef addressable & distinct.
		final mp = createMp();
		final instance:Dynamic = mp.indexedDynamicRef.create();

		var seg0:Null<bh.multianim.MultiAnimBuilder.BuilderResult> = null;
		var seg1:Null<bh.multianim.MultiAnimBuilder.BuilderResult> = null;
		var seg2:Null<bh.multianim.MultiAnimBuilder.BuilderResult> = null;
		try { seg0 = instance.getDynamicRef("seg 0"); } catch (e:Dynamic) {}
		try { seg1 = instance.getDynamicRef("seg 1"); } catch (e:Dynamic) {}
		try { seg2 = instance.getDynamicRef("seg 2"); } catch (e:Dynamic) {}

		Assert.notNull(seg0, "codegen: seg[0] indexed dynamicRef in a static repeat should be addressable");
		Assert.notNull(seg1, "codegen: seg[1] indexed dynamicRef in a static repeat should be addressable");
		Assert.notNull(seg2, "codegen: seg[2] indexed dynamicRef in a static repeat should be addressable");
		Assert.isFalse(seg0 == seg1, "codegen: each indexed dynamicRef iteration must be a distinct result, not last-writer-wins");

		// getDynamicRefByIndex convenience must resolve the same per-iteration result.
		var byIdx1:Null<bh.multianim.MultiAnimBuilder.BuilderResult> = null;
		try { byIdx1 = instance.getDynamicRefByIndex("seg", 1); } catch (e:Dynamic) {}
		Assert.notNull(byIdx1, "codegen: getDynamicRefByIndex('seg', 1) should resolve the indexed dynamicRef");
		Assert.isTrue(byIdx1 == seg1, "codegen: getDynamicRefByIndex('seg', 1) must match getDynamicRef('seg 1')");
	}

	// 2D variant of the same visibility contract: get_name(x, y) returns null when the
	// inner conditional hides that (x, y) cell. The 2D accessor is an if/else chain
	// rather than a switch, but it has the same dangling-ref bug shape.
	@Test
	public function testCodegenIndexed2DNamedHiddenReturnsNull():Void {
		final mp = createMp();
		final instance:Dynamic = mp.codegenRepeatShrink.create(); // cols=3, rows=3

		// Baseline: full 3x3 visible.
		for (x in 0...3) for (y in 0...3) {
			final tile:Null<h2d.Object> = instance.get_tile(x, y);
			Assert.notNull(tile, 'tile[$x,$y] should exist with cols=3, rows=3');
			Assert.notNull(tile.parent, 'tile[$x,$y] should be in scene graph with cols=3, rows=3');
		}

		// Shrink visible region to 2 columns. Column 2 should disappear.
		instance.setCols(2);
		for (y in 0...3) {
			Assert.isNull(instance.get_tile(2, y),
				'tile[2,$y] should be null after shrink to cols=2');
		}
		for (x in 0...2) for (y in 0...3) {
			Assert.notNull(instance.get_tile(x, y), 'tile[$x,$y] should remain visible with cols=2');
		}

		// Also shrink rows. Now only a 2x2 block should be visible.
		instance.setRows(2);
		for (x in 0...2) for (y in 0...2) {
			Assert.notNull(instance.get_tile(x, y), 'tile[$x,$y] should remain visible at 2x2');
		}
		for (x in 0...3) {
			Assert.isNull(instance.get_tile(x, 2),
				'tile[$x,2] should be null after shrink to rows=2');
		}

		// Regrow — the full 3x3 reappears.
		instance.setCols(3);
		instance.setRows(3);
		for (x in 0...3) for (y in 0...3) {
			final tile:Null<h2d.Object> = instance.get_tile(x, y);
			Assert.notNull(tile, 'tile[$x,$y] should reappear after regrow to 3x3');
			Assert.notNull(tile.parent, 'tile[$x,$y] should be re-attached after regrow to 3x3');
		}
	}

	// Regression: #name slot declared inside a @switch arm must be reachable via
	// getSlot("name") — the dispatcher falls through to runtime sink lookup when
	// no static slot with that name was generated at compile time.
	@Test
	public function testCodegenSwitchArmSlot():Void {
		final mp = createMp();
		final instance:Dynamic = mp.switchArmSlot.create(); // default mode=active

		// Active arm declares #panel slot — should be reachable via getSlot("panel").
		// Pass explicit nulls for index/indexY — HashLink Dynamic dispatch needs full arity.
		final panelSlot:Null<bh.multianim.MultiAnimBuilder.SlotHandle> = instance.getSlot("panel", null, null);
		Assert.notNull(panelSlot, "panel slot should be addressable after initial build (declared in active arm)");

		// Flip to dormant arm — panel slot is not declared there. getSlot should throw.
		instance.setMode(1);
		var threw = false;
		try {
			instance.getSlot("panel", null, null);
		} catch (e:Dynamic) {
			threw = true;
		}
		Assert.isTrue(threw, "getSlot('panel') should throw after swap to dormant arm — slot was evicted");

		// Flip back — slot should reappear.
		instance.setMode(0);
		final panelAgain:Null<bh.multianim.MultiAnimBuilder.SlotHandle> = instance.getSlot("panel", null, null);
		Assert.notNull(panelAgain, "panel slot should reappear after swap back to active arm");
	}

	// Regression: a #name dynamicRef declared inside a @switch arm must be reachable via
	// getDynamicRef("name") on a codegen instance. The runtime builder resolves switch-arm
	// dynamicRefs (arm children build into the parent IR); the codegen getDynamicRef
	// dispatcher must likewise consult the switch sink, mirroring getSlot / getUpdatable*.
	@Test
	public function testCodegenSwitchArmDynamicRefIsReachable():Void {
		final mp = createMp();
		final instance:Dynamic = mp.switchArmDynamicRef.create(); // default mode=alpha

		// The active (alpha) arm declares #embed dynamicRef(switchArmChild, value=>10).
		// Wrap the call: when a programmable has no static dynamicRefs the dispatcher may
		// not be generated at all, so a missing-method runtime error must surface as a clean
		// notNull assertion failure (the right reason) rather than aborting the test.
		var embedRef:Null<bh.multianim.MultiAnimBuilder.BuilderResult> = null;
		try {
			embedRef = instance.getDynamicRef("embed");
		} catch (e:Dynamic) {}
		Assert.notNull(embedRef,
			"dynamicRef declared inside the active @switch arm must be reachable via "
			+ "getDynamicRef('embed') on a codegen instance — the runtime builder resolves it, "
			+ "so the codegen dispatcher must consult the switch sink too.");

		// hasDynamicRef must agree with getDynamicRef: a ref reachable via getDynamicRef must
		// report present. The presence companion has to consult the same switch sink as the
		// dispatcher (not only the repeat sink), matching BuilderResult where both methods read
		// the same map and can never disagree.
		var hasEmbed:Bool = false;
		try {
			hasEmbed = instance.hasDynamicRef("embed");
		} catch (e:Dynamic) {}
		Assert.isTrue(hasEmbed,
			"hasDynamicRef('embed') must return true for a dynamicRef declared inside the active "
			+ "@switch arm — it is reachable via getDynamicRef, so presence and lookup must stay "
			+ "in sync (the guard-before-access pattern relies on this).");
	}

	// Setting a parameter that is not referenced anywhere inside any @switch arm must NOT
	// tear down and rebuild the arm. The runtime path gates rebuilds on a paramRefs union
	// (see MultiAnimBuilder.rebuildSwitchArmByOrdinal trackExpression registration); the
	// codegen path must do the same. Without the gate, every setter call destroys the
	// arm subtree — re-seeding any stateanim/particle state inside arms and wiping
	// interactive registrations.
	@Test
	public function testCodegenSwitchArmNotRebuiltOnUnrelatedParam():Void {
		final mp = createMp();
		final instance:Dynamic = mp.switchUnrelatedParam.create(); // rarity=common, disabled=false

		// Capture the named element inside the active arm before mutating an unrelated param.
		final coreBefore:Null<h2d.Object> = instance.getUpdatable("core");
		Assert.notNull(coreBefore, "core element should be addressable inside the common arm");

		// Toggle `disabled` — referenced nowhere inside any switch arm. The arm must not rebuild.
		instance.setDisabled(true);

		final coreAfterDisabled:Null<h2d.Object> = instance.getUpdatable("core");
		Assert.notNull(coreAfterDisabled, "core element still addressable after unrelated setter");
		Assert.isTrue(coreBefore == coreAfterDisabled,
			"setDisabled(true) on a programmable with @switch(rarity) must not rebuild the rarity arm — "
			+ "the named element inside the arm should retain reference identity. "
			+ "If this fails, every setParameter is tearing down all switch arm subtrees, "
			+ "wiping interactive registrations and re-seeding stateanim/particle state inside arms.");

		// Sanity: changing the switch's controlling param SHOULD rebuild the arm.
		instance.setRarity(1);
		final coreAfterRarity:Null<h2d.Object> = instance.getUpdatable("core");
		Assert.notNull(coreAfterRarity, "core element should be addressable inside the rare arm");
		Assert.isFalse(coreBefore == coreAfterRarity,
			"setRarity must rebuild the arm — new arm's #core is a different h2d.Object");
	}

	// Test 107 — Rube Goldberg: exercise a broad slice of .manim features in a single
	// programmable. Visual reference uses default params (mode=hover, template=rgCardB,
	// flags=3, level=5). A matching tile is passed for the `icon` param via TileHelper.
	// Unit-level incremental / slot / dynamicRef coverage lives in RubeGoldbergIncrementalTest.
	@Test
	public function test107_RubeGoldberg(async:utest.Async):Void {
		simpleMacroTest(107, "rubeGoldberg",
			() -> createMp().rubeGoldberg.create(),
			async, null, null, 1.0, 0.97);
	}

	// Exercises BOTH codegen graphics() code paths under an onRemove/onAdd cycle:
	//   - top-level graphics(...)          → field path  (ProgrammableCodeGen L3629)
	//   - repeatable { graphics(...) }     → runtime path (ProgrammableCodeGen L2685)
	// Without KeepGraphics the vanilla h2d.Graphics.clear() on onRemove wipes the
	// vertex buffer, so the post-reattach screenshot would render blank. Reference
	// image captured with KeepGraphics in place; a regression shows as a macro-side
	// similarity mismatch. The builder phase also runs the cycle symmetrically so
	// a builder-side regression (e.g. accidental revert of MultiAnimBuilder:5477)
	// also surfaces.
	@Test
	public function test113_CodegenGraphicsReattach(async:utest.Async):Void {
		simpleMacroTest(113, "codegenGraphicsReattach",
			() -> createMp().codegenGraphicsReattach.create(),
			async, null, null, 4.0, null, DetachReattach);
	}

	// Codegen setParameter on an enum takes one of its values, by name or index (the builder
	// likewise): a value the enum does not declare is refused with `invalid_param_value`, and the
	// instance stays as it was. Widgets give a design only the status values it declares
	// (UIStatusTools.setStatus).
	@Test
	public function testCodegenSetParameterRefusesAValueTheEnumDoesNotDeclare():Void {
		final mp = createMp();
		final btn = mp.button.create();
		// codegenButton declares `status:[hover, pressed, normal]=normal`: no "disabled"
		var code:Null<String> = null;
		try {
			btn.setParameter("status", "disabled");
		} catch (e:bh.multianim.BuilderError) {
			code = e.code;
		}
		Assert.equals("invalid_param_value", code, "a value the enum does not declare is refused");

		// A value of the enum is taken after it
		var thrownAfter:Null<String> = null;
		try {
			btn.setParameter("status", "hover");
		} catch (e:Dynamic) {
			thrownAfter = Std.string(e);
		}
		Assert.isNull(thrownAfter, 'follow-up setParameter with a known value must still work; threw: $thrownAfter');
	}

	// Codegen setParameter on a `:color` parameter must accept the same String
	// formats the runtime path accepts via MultiAnimParser.dynamicValueToIndex →
	// tryStringToColor: named colors ("red", "transparent"), CSS shorthand
	// ("#FF0000", "#f00", "#FF0000FF"), and Heaps native ("0xFFFF0000"). The
	// codegen dispatcher previously routed PPTColor through Std.parseInt only,
	// which returns null for everything except plain numeric strings — so a
	// codegen factory crashed on calls that BuilderResult.setParameter accepted.
	@Test
	public function testCodegenSetParameterAcceptsColorStringFormats():Void {
		final mp = createMp();
		// codegenFilterParam declares `outlineColor:color=#FF0000` and
		// `tintColor:color=#00FF00` at the top of the programmable.
		final inst = mp.filterParam.create();

		final inputs:Array<Dynamic> = [
			"red",
			"transparent",
			"#FF0000",
			"#f00",
			"#FF0000FF",
			"0xFFFF0000",
			0xFFFF0000,
		];
		for (input in inputs) {
			var thrown:Null<String> = null;
			try {
				inst.setParameter("outlineColor", input);
			} catch (e:Dynamic) {
				thrown = Std.string(e);
			}
			Assert.isNull(thrown,
				'codegen setParameter("outlineColor", ' + Std.string(input) + ') must not throw (runtime path accepts it); threw: $thrown');
		}
	}

	static function containsDescendant(root:h2d.Object, target:h2d.Object):Bool {
		if (root == target) return true;
		for (i in 0...root.numChildren) {
			if (containsDescendant(root.getChildAt(i), target)) return true;
		}
		return false;
	}

	static function addTransLabel(parent:h2d.Object, font:Null<h2d.Font>, label:String, x:Float, y:Float):Void {
		if (font == null) return;
		var text = new h2d.Text(font, parent);
		text.text = label;
		text.textColor = 0xFFFFFF;
		text.setPosition(x, y);
	}

	static function addAt(parent:h2d.Object, obj:h2d.Object, x:Float, y:Float):Void {
		obj.setPosition(x, y);
		parent.addChild(obj);
	}

	// ==================== LiveProgrammable: a codegen instance beside its BuilderResult ====================
	// bh.multianim.LiveProgrammable is what a tool (the DevBridge, a studio measuring a screen) sees
	// of a built programmable. Both paths implement it; these tests hold them to the same answers.

	/** `name` of `path` built by the runtime builder, incrementally, with default parameters. */
	@Test
	public function testHexOffsetParityCodegenMatchesBuilder():Void {
		// Red Blob convention, pinned in pixels (size 16: pitches 27.713 / 24,
		// half pitch 13.856): pointy shoves rows (odd-r / even-r, double-width),
		// flat shoves columns (odd-q / even-q, double-height). Codegen resolves
		// the static coordinates at compile time and the $col/$row ones at
		// runtime; both must match the builder.
		final inst = createMp().hexOffsetParity.create();
		final res = liveBuilderResult("test/examples/160-hexOffsetParity/hexOffsetParity.manim", "hexOffsetParity");
		final live:Array<bh.multianim.LiveProgrammable> = [inst, res];
		final labels = ["codegen", "builder"];

		function check(name:String, x:Float, y:Float):Void {
			for (i in 0...live.length) {
				final obj = live[i].getNamedDrawn(name);
				Assert.notNull(obj, labels[i] + ': $name drawn');
				if (obj == null) continue;
				Assert.floatEquals(x, obj.x, 0.01, labels[i] + ': x of $name');
				Assert.floatEquals(y, obj.y, 0.01, labels[i] + ': y of $name');
			}
		}

		check("pOdd", 13.856, 24.0);      // pointy offset(0, 1, odd)
		check("pEven", -13.856, 24.0);    // pointy offset(0, 1, even)
		check("pParam", 13.856, 24.0);    // pointy offset($col=0, $row=1, odd)
		check("pDoubled", 27.713, 0.0);   // pointy doubled(2, 0)
		check("fOdd", 24.0, 13.856);      // flat offset(1, 0, odd)
		check("fEven", 24.0, -13.856);    // flat offset(1, 0, even)
		check("fParam", 0.0, 27.713);     // flat offset($col=0, $row=1, even)
		check("fDoubled", 0.0, 27.713);   // flat doubled(0, 2)

		for (l in live) {
			l.setParameter("col", 2);
			l.setParameter("row", 0);
		}
		check("pParam", 55.426, 0.0);     // pointy offset(2, 0, odd)
		check("fParam", 48.0, 0.0);       // flat offset(2, 0, even): an even column is not shoved, level with (0, 0)
	}

	function liveBuilderResult(path:String, name:String):bh.multianim.MultiAnimBuilder.BuilderResult {
		final builder = TestResourceLoader.createLoader(false).loadMultiAnim(path);
		return builder.buildWithParameters(name, new Map(), null, null, true);
	}

	static function sortedCopy(a:Array<String>):Array<String> {
		final c = a.copy();
		c.sort(Reflect.compare);
		return c;
	}

	static function liveSlotKeys(live:bh.multianim.LiveProgrammable):Array<String> {
		return sortedCopy([for (e in live.getSlotEntries()) Std.string(e.key)]);
	}

	/** Splits a names-map key ("name", "name idx", "name ix iy") and asks for the drawn object. */
	static function drawnByKey(live:bh.multianim.LiveProgrammable, key:String):Null<h2d.Object> {
		final parts = key.split(" ");
		final index = parts.length > 1 ? Std.parseInt(parts[1]) : null;
		final indexY = parts.length > 2 ? Std.parseInt(parts[2]) : null;
		return live.getNamedDrawn(parts[0], index, indexY);
	}

	/** The two views agree: name, named keys, slot keys, dynamicRef keys, parameter values, and
	 *  which named keys are drawn. */
	function assertLiveParity(label:String, inst:bh.multianim.LiveProgrammable, res:bh.multianim.LiveProgrammable):Void {
		Assert.equals(res.getProgrammableName(), inst.getProgrammableName(), '$label: programmable name');
		Assert.same(sortedCopy(res.getNamedKeys()), sortedCopy(inst.getNamedKeys()), '$label: named keys');
		Assert.same(liveSlotKeys(res), liveSlotKeys(inst), '$label: slot keys');
		Assert.same(sortedCopy(res.getDynamicRefKeys()), sortedCopy(inst.getDynamicRefKeys()), '$label: dynamicRef keys');
		final rp = res.getParameterValues();
		final ip = inst.getParameterValues();
		Assert.same(sortedCopy([for (k in rp.keys()) k]), sortedCopy([for (k in ip.keys()) k]), '$label: parameter names');
		for (k => v in rp)
			Assert.same(v, ip.get(k), '$label: value of "$k"');
		for (key in res.getNamedKeys())
			Assert.equals(drawnByKey(res, key) != null, drawnByKey(inst, key) != null, '$label: "$key" drawn on both sides or on neither');
	}

	@Test
	public function testLiveProgrammableParity():Void {
		final mp = createMp();
		final cases:Array<{label:String, path:String, name:String, inst:bh.multianim.LiveProgrammable}> = [
			{label: "liveProgrammable", path: "test/examples/159-liveProgrammable/liveProgrammable.manim", name: "liveProgrammable", inst: mp.liveProgrammable.create()},
			{label: "codegenButton", path: "test/examples/36-codegenButton/codegenButton.manim", name: "codegenButton", inst: mp.button.create()},
			{label: "codegenDialog", path: "test/examples/38-codegenDialog/codegenDialog.manim", name: "codegenDialog", inst: mp.dialog.create()},
			{label: "codegenRepeat", path: "test/examples/39-codegenRepeat/codegenRepeat.manim", name: "codegenRepeat", inst: mp.repeat.create()},
			{label: "codegenRepeat2d", path: "test/examples/40-codegenRepeat2d/codegenRepeat2d.manim", name: "codegenRepeat2d", inst: mp.repeat2d.create()},
			{label: "dynamicRefs", path: "test/examples/73-dynamicRefs/dynamicRefs.manim", name: "dynamicRefs", inst: mp.dynamicRefs.create()},
			{label: "slotContentDemo", path: "test/examples/84-slotContent/slotContent.manim", name: "slotContentDemo", inst: mp.slotContentDemo.create()},
			{label: "switchArmNames", path: "test/examples/106-switchArmNames/switchArmNames.manim", name: "switchArmNames", inst: mp.switchArmNames.create()},
			{label: "switchArmSlot", path: "test/examples/106-switchArmNames/switchArmNames.manim", name: "switchArmSlot", inst: mp.switchArmSlot.create()},
			{label: "switchArmDynamicRef", path: "test/examples/106-switchArmNames/switchArmNames.manim", name: "switchArmDynamicRef", inst: mp.switchArmDynamicRef.create()},
			{label: "switchUnrelatedParam", path: "test/examples/106-switchArmNames/switchArmNames.manim", name: "switchUnrelatedParam", inst: mp.switchUnrelatedParam.create()},
			{label: "switchRepeat", path: "test/examples/102-switchRepeat/switchRepeat.manim", name: "switchRepeat", inst: mp.switchRepeat.create()},
			{label: "ixGrid", path: "test/examples/173-indexExpression/indexExpression.manim", name: "ixGrid", inst: mp.ixGrid.create()},
			{label: "ixNames", path: "test/examples/173-indexExpression/indexExpression.manim", name: "ixNames", inst: mp.ixNames.create()},
			{label: "ixArms", path: "test/examples/173-indexExpression/indexExpression.manim", name: "ixArms", inst: mp.ixArms.create()},
			{label: "ixParamGrid", path: "test/examples/173-indexExpression/indexExpression.manim", name: "ixParamGrid", inst: mp.ixParamGrid.create()},
		];
		for (c in cases)
			assertLiveParity(c.label, c.inst, liveBuilderResult(c.path, c.name));
	}

	@Test
	public function testLiveProgrammableParityAfterChanges():Void {
		final path = "test/examples/159-liveProgrammable/liveProgrammable.manim";
		final inst = createMp().liveProgrammable.create();
		final res = liveBuilderResult(path, "liveProgrammable");
		final live:Array<bh.multianim.LiveProgrammable> = [inst, res];

		// The drawn #frame changes with status: another object, still exactly one drawn
		final before = inst.getNamedDrawn("frame");
		Assert.notNull(before, "frame drawn in the normal arm");
		for (l in live) l.setParameter("status", "hover");
		final after = inst.getNamedDrawn("frame");
		Assert.notNull(after, "frame drawn in the hover arm");
		Assert.isFalse(before == after, "the hover arm's frame is another object");
		Assert.isFalse(bh.multianim.LiveProgrammable.LiveProgrammableTools.isDrawnUnder(before, inst), "the normal arm's frame is no longer drawn");
		assertLiveParity("hover", inst, res);

		// Fewer pips: the indexed keys shrink on both sides
		for (l in live) l.setParameter("count", 1);
		Assert.isTrue(inst.getNamedKeys().indexOf("pip 0") >= 0, "pip 0 stays");
		Assert.isTrue(inst.getNamedKeys().indexOf("pip 2") < 0, "pip 2 is gone");
		Assert.isNull(inst.getNamedDrawn("pip", 2), "pip 2 not drawn");
		assertLiveParity("count 1", inst, res);

		// The other switch arm: armSlot is gone, armMark is the other arm's object
		for (l in live) l.setParameter("mode", "b");
		Assert.isTrue(liveSlotKeys(inst).indexOf("Named(armSlot)") < 0, "armSlot left with arm a");
		Assert.notNull(inst.getNamedDrawn("armMark"), "arm b's armMark drawn");
		Assert.equals("b", inst.getParameterValues().get("mode"));
		assertLiveParity("mode b", inst, res);
	}

	@Test
	public function testLiveProgrammableParameterValues():Void {
		final inst = createMp().liveProgrammable.create();
		final values = inst.getParameterValues();
		Assert.equals("normal", values.get("status"), "enum as its value's name");
		Assert.equals(1, values.get("on"), "bool as 1/0, the builder's resolved form");
		Assert.equals(3, values.get("count"));
		Assert.equals(0.5, values.get("ratio"));
		Assert.equals("hi", values.get("label"));
		Assert.equals(0xFFFF0000, values.get("tint"), "color as 0xAARRGGBB");
		Assert.isTrue((inst : h2d.Object) == inst.getRoot(), "the instance is its own root");
		Assert.equals("liveProgrammable", inst.getProgrammableName());
	}
}
