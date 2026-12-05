package bh.test;

import hxd.App;
import h2d.Scene;
import utest.Runner;
import bh.test.VisualTestBase;
import bh.base.FontManager;
import bh.base.FilterManager;
import bh.multianim.MultiAnimParser.CustomFilterArgType;

class TestApp extends hxd.App {
	// Force compilation of @:build macro generated class
	static var _forceBuild:Any = (null : bh.test.MultiProgrammable);

	private var testRunner:Runner;
	private var frameCount:Int = 0;
	private var updateSubscribers:Array<Float -> Void> = [];
	private var testsStarted:Bool = false;
	private var testsCompleted:Bool = false;
	private var startTime:Float = 0;
	private var unitTestEndTime:Float = 0;
	private var visualTestEndTime:Float = 0;
	private static inline var WALL_CLOCK_TIMEOUT_SEC = 60.0;
	// Frames to wait after all visual tests complete (for async callbacks to flush)
	private static inline var POST_COMPLETION_FRAMES = 3;
	private var postCompletionCounter:Int = 0;
	private var poolDrained:Bool = false;
	private var statusText:h2d.Text = null;
	private var poolTotal:Int = 0;
	private var lastTracedDone:Int = -1;

	override function init() {
		#if MULTIANIM_DEV
		bh.multianim.dev.DevBridge.autoStart = false;
		#end
		hxd.Res.initLocal();

		// Force window to 1280x720 — on hi-DPI displays, the OS may resize the window
		// after creation, causing scene dimensions to differ from the -D windowSize define.
		hxd.Window.getInstance().resize(1280, 720);

		FontManager.registerFont("dd", hxd.Res.fonts.digitaldisco.toFont(), 0, -3);
		FontManager.registerFont("pixeled6", hxd.Res.fonts.pixeled_6.toFont(), 0, -4);
		FontManager.registerFont("m3x6", hxd.Res.fonts.m3x6.toFont(), 0, -5);
		FontManager.registerFont("pixellari", hxd.Res.fonts.pixellari.toFont(), -1, -1);
		FontManager.registerFont("f3x5", hxd.Res.fonts.f3x5.toFont());
		FontManager.registerFont("peaberry-white", hxd.Res.fonts.WhitePeaberry.toFont(), -2, -9);
		FontManager.registerFont("peaberry-white-outline", hxd.Res.fonts.WhitePeaberryOutline.toFont(), -2, -10);
		FontManager.registerFont("m6x11", hxd.Res.fonts.m6x11.toFont());
		FontManager.registerFont("o4b03", hxd.Res.fonts.o4b03.toFont());
		FontManager.registerFont("departuremono", hxd.Res.fonts.departuremono.toFont());

		// Register custom filters for testing
		FilterManager.registerFilter("perlinNoise", [
			{name: "seed", type: CFFloat, defaultValue: 0.0},
			{name: "scale", type: CFFloat, defaultValue: 10.0},
			{name: "intensity", type: CFFloat, defaultValue: 0.5},
		], (params) -> {
			return new bh.base.filters.PerlinNoiseFilter(params["seed"], params["scale"], params["intensity"]);
		});

		// Test 107 Rube Goldberg — used by rubeGoldberg.manim via `filter: rgTint(...)`
		FilterManager.registerFilter("rgTint", [
			{name: "color", type: CFColor, defaultValue: 0xFFFFFFFF},
			{name: "intensity", type: CFFloat, defaultValue: 0.5},
		], (params) -> {
			var intensity:Float = params["intensity"];
			return new h2d.filter.Blur(intensity * 2.0);
		});

		VisualTestBase.appInstance = this;
		VisualTestBase.imagePool = new ImageProcessingPool();

		HtmlReportGenerator.clear();

		startTime = Sys.time();

		testRunner = new Runner();

		// Single test filtering: -D SINGLE_TEST=N runs only testNN_ methods
		applySingleTestFilter(testRunner);

		testRunner.addCase(new bh.test.examples.ParserErrorTest());
		testRunner.addCase(new bh.test.examples.AnimParserTest());
		testRunner.addCase(new bh.test.examples.AnimLayersTest());
		testRunner.addCase(new bh.test.examples.TilemapTest());
		testRunner.addCase(new bh.test.examples.TileGridTest());
		testRunner.addCase(new bh.test.examples.BuilderUnitTest());
		testRunner.addCase(new bh.test.examples.ShaderTest());
		testRunner.addCase(new bh.test.examples.FilterContentTest());
		testRunner.addCase(new bh.test.examples.AtlasOriginFrameTest());
		testRunner.addCase(new bh.test.examples.SmoothSamplingTest());
		testRunner.addCase(new bh.test.examples.DataTablesTest());
		testRunner.addCase(new bh.test.examples.DataReadsTest());
		testRunner.addCase(new bh.test.examples.AutotileTest());
		testRunner.addCase(new bh.test.examples.UIComponentTest());
		testRunner.addCase(new bh.test.examples.UITooltipHelperTest());
		testRunner.addCase(new bh.test.examples.UIPanelHelperTest());
		testRunner.addCase(new bh.test.examples.UIRichInteractiveHelperTest());
		testRunner.addCase(new bh.test.examples.UIScreenInteractiveSyncTest());
		testRunner.addCase(new bh.test.examples.ParticleRuntimeTest());
		testRunner.addCase(new bh.test.examples.TweenManagerTest());
		testRunner.addCase(new bh.test.examples.ProgrammableCodeGenTest(s2d));
		testRunner.addCase(new bh.test.examples.ScreenTransitionTest());
		testRunner.addCase(new bh.test.examples.ScreenTransitionIntegrationTest());
		testRunner.addCase(new bh.test.examples.ScreenManagerDialogTransitionTest());
		testRunner.addCase(new bh.test.examples.ScreenManagerModalOverlayTest());
		testRunner.addCase(new bh.test.examples.ScreenManagerShowingTest());
		testRunner.addCase(new bh.test.examples.AnimatedPathTest());
		testRunner.addCase(new bh.test.examples.AnimatedPathBuilderTest());
		testRunner.addCase(new bh.test.examples.FloatingTextHelperTest());
		testRunner.addCase(new bh.test.examples.ScreenShakeHelperTest());
		testRunner.addCase(new bh.test.examples.HeapsUtilsTest());
		testRunner.addCase(new bh.test.examples.HexApiTest());
		testRunner.addCase(new bh.test.examples.ColorUtilsTest());
		testRunner.addCase(new bh.test.examples.CardHandOrchestratorTest());
		testRunner.addCase(new bh.test.examples.CardHandIntegrationTest());
		testRunner.addCase(new bh.test.examples.CardHandTargetingTest());
		testRunner.addCase(new bh.test.examples.AnimFilterRuntimeTest());
		testRunner.addCase(new bh.test.examples.AnimFilterStateConditionalTest());
		testRunner.addCase(new bh.test.examples.RichTextTest());
		testRunner.addCase(new bh.test.examples.ParameterizedSlotTest());
		testRunner.addCase(new bh.test.examples.InteractiveEventTest());
		testRunner.addCase(new bh.test.examples.FlowOverflowTest());
		testRunner.addCase(new bh.test.examples.DynamicRefTest());
		testRunner.addCase(new bh.test.examples.BitFlagTest());
		testRunner.addCase(new bh.test.examples.UIMultiAnimGridTest());
		testRunner.addCase(new bh.test.examples.UIDraggableTest());
		testRunner.addCase(new bh.test.examples.UIScrollableScreenTest());
		testRunner.addCase(new bh.test.examples.InteractionControllerTest());
		testRunner.addCase(new bh.test.examples.EventPriorityTest());
		testRunner.addCase(new bh.test.examples.RubeGoldbergIncrementalTest());
		testRunner.addCase(new bh.test.examples.ApplyParamUpdateTest());
		testRunner.addCase(new bh.test.examples.CodegenOverlappingApplyTest());
		testRunner.addCase(new bh.test.examples.CodegenApplyPosAdditiveTest());
		testRunner.addCase(new bh.test.examples.GridCellHoverRegressionTest());
		testRunner.addCase(new bh.test.examples.CodegenIncrementalGfxPxTest());
		testRunner.addCase(new bh.test.examples.CodegenIncrementalMaskFlowTest());
		testRunner.addCase(new bh.test.examples.CodegenIncrementalInteractiveStateanimTest());
		testRunner.addCase(new bh.test.examples.CodegenRepeatFallbackUntrackedTest());
		testRunner.addCase(new bh.test.examples.CodegenDynamicRefForwardingTest());
		testRunner.addCase(new bh.test.examples.CodegenStaticRefForwardingTest());
		testRunner.addCase(new bh.test.examples.CodegenExternalPaletteTest());
		testRunner.addCase(new bh.test.examples.ChainBoundaryConditionalTest());
		testRunner.addCase(new bh.test.examples.EnumNumericConditionalTest());
		testRunner.addCase(new bh.test.examples.BracketMultiValueConditionalTest());
		testRunner.addCase(new bh.test.examples.UIScreenUpdateAllocationTest());
		testRunner.addCase(new bh.test.examples.StrictDColorVerbatimTest());
		testRunner.addCase(new bh.test.examples.CodegenRootTintTest());
		testRunner.addCase(new bh.test.examples.CodegenHasSlotDynRefTest());
		testRunner.addCase(new bh.test.examples.CodegenStaticRefDynamicNameTest());
		testRunner.addCase(new bh.test.examples.StaticRefIncrementalTest());
		testRunner.addCase(new bh.test.examples.CodegenSwitchInactiveArmTest());
		testRunner.addCase(new bh.test.examples.CodegenRepeatConditionalTest());
		testRunner.addCase(new bh.test.examples.CodegenIntTruncationParityTest());
		testRunner.addCase(new bh.test.examples.CodegenDynRefKeyContractTest());
		testRunner.addCase(new bh.test.examples.StringFloatConditionalParityTest());
		testRunner.addCase(new bh.test.examples.NestedIndexedCollisionTest());
		testRunner.addCase(new bh.test.examples.CodegenTernaryEqualityParityTest());
		testRunner.addCase(new bh.test.examples.CodegenBatchUpdateParityTest());
		testRunner.addCase(new bh.test.examples.Repeat2DIncrementalTest());
		testRunner.addCase(new bh.test.examples.PaletteIndexTrackingTest());
		testRunner.addCase(new bh.test.examples.CodegenRepeatParamParityTest());
		testRunner.addCase(new bh.test.examples.CodegenCtxSizeTest());
		testRunner.addCase(new bh.test.examples.CodegenSwitchDefaultOrderTest());
		testRunner.addCase(new bh.test.examples.CodegenBatchTransitionParityTest());
		testRunner.addCase(new bh.test.examples.CodegenRepeatGateTest());
		testRunner.addCase(new bh.test.examples.CodegenNodeIndexContractTest());
		testRunner.addCase(new bh.test.examples.CodegenPaletteIndexTrackingTest());
		testRunner.addCase(new bh.test.examples.CodegenExprRefireScopeTest());
		testRunner.addCase(new bh.test.examples.CodegenContainerLayerTest());
		testRunner.addCase(new bh.test.examples.CodegenRepeat2DParityTest());
		testRunner.addCase(new bh.test.examples.CodegenTileSourceParityTest());
		testRunner.addCase(new bh.test.examples.CodegenNamedHexCoordTest());
		testRunner.addCase(new bh.test.examples.CodegenTextMaxWidthParityTest());
		testRunner.addCase(new bh.test.examples.NumbersAndBoxesTest());
		testRunner.addCase(new bh.test.examples.CodegenLayoutParamPointsTest());
		testRunner.addCase(new bh.test.examples.CodegenForwardStringConcatTest());
		testRunner.addCase(new bh.test.examples.CodegenSwitchFinalRefsTest());
		testRunner.addCase(new bh.test.examples.FontCapMetricsTest());
		testRunner.addCase(new bh.test.examples.IncrementalReviewTest());
		testRunner.addCase(new bh.test.examples.ReviewP1BatchTest());
		testRunner.addCase(new bh.test.examples.ReviewP1CodegenTest());
		testRunner.addCase(new bh.test.examples.ColourAlphaTest());
		testRunner.addCase(new bh.test.examples.RootTileGroupTest());
		testRunner.addCase(new bh.test.examples.DrawnInteractivesTest());
		testRunner.addCase(new bh.test.examples.RefsSlotsReviewTest());
		testRunner.addCase(new bh.test.examples.CodegenParityReviewTest());
		testRunner.addCase(new bh.test.examples.IndexExpressionTest());
		testRunner.addCase(new bh.test.examples.LifecycleReviewTest());
		testRunner.addCase(new bh.test.examples.AllocationSmokeTest());
		testRunner.addCase(new bh.test.examples.NinePatchModesTest());
		testRunner.addCase(new bh.test.examples.CursorTest());
		testRunner.addCase(new bh.test.examples.RegisteredNamesTest());
		testRunner.addCase(new bh.test.examples.UIScrollbarWidgetTest());
		testRunner.addCase(new bh.test.examples.AudioHooksTest());
		testRunner.addCase(new bh.test.examples.GaplessMp3Test());
		testRunner.addCase(new bh.test.examples.AudioTest());
		testRunner.addCase(new bh.test.examples.AudioMixTest());
		testRunner.addCase(new bh.test.examples.AudioScreenTest());
		testRunner.addCase(new bh.test.examples.AudioCodegenTest());
		testRunner.addCase(new bh.test.examples.ManimNeedsTest());
		testRunner.addCase(new bh.test.examples.ExportDocCommentTest());
		#if MULTIANIM_DEV
		testRunner.addCase(new bh.test.examples.HotReloadTest());
		testRunner.addCase(new bh.test.examples.DevBridgeTest());
		testRunner.addCase(new bh.test.examples.HotReloadReviewTest());
		#end

		// Capture unit test results in memory for HTML report
		// (not using Report.create which calls Sys.exit on completion)
		HtmlReportGenerator.setUnitTestAggregator(new utest.ui.common.ResultAggregator(testRunner, true));
		hxd.Window.getInstance().vsync = false;
	}

	public function subscribeToUpdate(callback:Float -> Void):Void {
		updateSubscribers.push(callback);
	}

	override function update(dt:Float) {
		frameCount++;

		for (callback in updateSubscribers) {
			callback(dt);
		}

		// Start tests on first frame
		if (frameCount == 1) {
			testRunner.run();
			unitTestEndTime = Sys.time();
			testsStarted = true;
		}

		// After tests started, wait for all visual tests to complete
		if (testsStarted && !testsCompleted) {
			if (VisualTestBase.pendingVisualTests <= 0 && frameCount > 2) {
				testsCompleted = true;
				if (VisualTestBase.imagePool != null) {
					poolTotal = VisualTestBase.imagePool.getTotalEnqueued();
					showStatus('Processing $poolTotal images...');
					VisualTestBase.imagePool.startProcessing();
				}
			}
		}

		// After all visual tests complete, poll pool and update status each frame
		if (testsCompleted && !poolDrained) {
			var pool = VisualTestBase.imagePool;
			if (pool != null) {
				var done = pool.getCompletedCount();
				var pct = if (poolTotal > 0) Math.round(done * 100 / poolTotal) else 0;
				#if (VERBOSE || PROGRESS)
				if (done != lastTracedDone) {
					lastTracedDone = done;
					Sys.stderr().writeString('Processing images... $done/$poolTotal ($pct%)\r\n');
					Sys.stderr().flush();
				}
				#end
				if (pool.isComplete()) {
					pool.shutdown();
					HtmlReportGenerator.addCompletedResults(pool.getResults());
					poolDrained = true;
					visualTestEndTime = Sys.time();
					showStatus('Processing complete ($poolTotal images). Generating report...');
					Sys.stderr().writeString('Image processing complete ($poolTotal images).\r\n');
					Sys.stderr().flush();
					postCompletionCounter = 0;
				} else {
					showStatus('Processing images... $done/$poolTotal ($pct%)');
				}
			} else {
				poolDrained = true;
				visualTestEndTime = Sys.time();
			}
		}

		if (poolDrained) {
			postCompletionCounter++;
			if (postCompletionCounter >= POST_COMPLETION_FRAMES) {
				finishAndExit(null);
			}
		}

		// Safety timeout: exit after 60 seconds wall-clock
		var elapsed = Sys.time() - startTime;
		if (elapsed >= WALL_CLOCK_TIMEOUT_SEC) {
			trace('Warning: Safety timeout reached (elapsed: ' + Math.round(elapsed) + 's, frames: $frameCount), '
				+ 'pending visual tests: ' + VisualTestBase.pendingVisualTests);
			if (!poolDrained && VisualTestBase.imagePool != null) {
				if (!testsCompleted) {
					// Timeout before captures finished — start processing what we have
					VisualTestBase.imagePool.startProcessing();
				}
				VisualTestBase.imagePool.shutdownAndWait();
				HtmlReportGenerator.addCompletedResults(VisualTestBase.imagePool.getResults());
				poolDrained = true;
				visualTestEndTime = Sys.time();
			}
			finishAndExit("TIMEOUT");
		}
	}

	private function showStatus(msg:String):Void {
		if (statusText == null) {
			s2d.removeChildren();
			statusText = new h2d.Text(hxd.res.DefaultFont.get(), s2d);
			statusText.textColor = 0xFFFFFF;
			statusText.setScale(2);
			statusText.setPosition(20, 20);
		}
		statusText.text = msg;
	}

	private function finishAndExit(?statusOverride:String):Void {
		var elapsedSec = Math.round(Sys.time() - startTime);
		// unit_seconds = start to first visual capture (pure unit tests)
		// visual_seconds = first visual capture to pool drain complete (captures + processing)
		var visualStart = VisualTestBase.firstVisualCaptureTime;
		var unitSec = if (visualStart > 0) Math.round((visualStart - startTime) * 10) / 10 else Math.round((unitTestEndTime - startTime) * 10) / 10;
		var visualSec = if (visualStart > 0 && visualTestEndTime > 0) Math.round((visualTestEndTime - visualStart) * 10) / 10 else 0.0;
		HtmlReportGenerator.enableUnitTestReport();
		HtmlReportGenerator.setTiming(unitSec, visualSec);
		HtmlReportGenerator.generateReport();
		var structured = HtmlReportGenerator.getStructuredSummary(elapsedSec, statusOverride, unitSec, visualSec);
		sys.io.File.saveContent("build/test_result.txt", structured);
		Sys.exit(structured.indexOf("status: FAILED") >= 0 ? 1 : 0);
	}

	override function render(e:h3d.Engine) {
		e.clear(0, 1);
		try {
			s2d.render(e);
		} catch (err:Dynamic) {
			trace('Error during render: $err');
			s2d.removeChildren();
		}
	}

	static function applySingleTestFilter(runner:Runner):Void {
		var testNumStr = SingleTestMacro.getDefineValue();
		if (testNumStr != null) {
			var testNum = Std.parseInt(testNumStr);
			if (testNum != null) {
				var padded = testNum < 10 ? '0$testNum' : '$testNum';
				runner.globalPattern = new EReg('test' + padded + '_', '');
				#if VERBOSE
				trace('Single test mode: running test #$testNum (pattern: test' + padded + '_)');
				#end
			}
		}
	}

	static function main() {
		#if VERBOSE
		trace("Starting test app...");
		#end
		new TestApp();
	}
}
