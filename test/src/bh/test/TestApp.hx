package bh.test;

import h2d.Scene;
import utest.Runner;
import bh.test.VisualTestBase;
import bh.base.FontManager;
import bh.base.FilterManager;
import bh.multianim.MultiAnimParser.CustomFilterArgType;

/** hx-multianim's test suite (`VisualTestApp` runs it). **/
class TestApp extends VisualTestApp {
	// Force compilation of @:build macro generated class
	static var _forceBuild:Any = (null : bh.test.MultiProgrammable);

	override function setUp():Void {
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
	}

	override function addCases(runner:Runner):Void {
		runner.addCase(new bh.test.examples.ParserErrorTest());
		runner.addCase(new bh.test.examples.AnimParserTest());
		runner.addCase(new bh.test.examples.AnimLayersTest());
		runner.addCase(new bh.test.examples.ExtensionTest());
		runner.addCase(new bh.test.examples.TilemapTest());
		runner.addCase(new bh.test.examples.Programmable3DTest());
		runner.addCase(new bh.test.examples.Scene3DTest());
		runner.addCase(new bh.test.examples.Fog3DTest());
		runner.addCase(new bh.test.examples.Scene3DCodegenTest());
		runner.addCase(new bh.test.examples.Model3DElementTest());
		runner.addCase(new bh.test.examples.Motion3DTest());
		runner.addCase(new bh.test.examples.HordeTest());
		runner.addCase(new bh.test.examples.TileGridTest());
		runner.addCase(new bh.test.examples.BuilderUnitTest());
		runner.addCase(new bh.test.examples.ShaderTest());
		runner.addCase(new bh.test.examples.FilterContentTest());
		runner.addCase(new bh.test.examples.AtlasOriginFrameTest());
		runner.addCase(new bh.test.examples.SmoothSamplingTest());
		runner.addCase(new bh.test.examples.DataTablesTest());
		runner.addCase(new bh.test.examples.DataReadsTest());
		runner.addCase(new bh.test.examples.AutotileTest());
		runner.addCase(new bh.test.examples.UIComponentTest());
		runner.addCase(new bh.test.examples.UITooltipHelperTest());
		runner.addCase(new bh.test.examples.UIPanelHelperTest());
		runner.addCase(new bh.test.examples.UIRichInteractiveHelperTest());
		runner.addCase(new bh.test.examples.UIScreenInteractiveSyncTest());
		runner.addCase(new bh.test.examples.ParticleRuntimeTest());
		runner.addCase(new bh.test.examples.TweenManagerTest());
		runner.addCase(new bh.test.examples.ProgrammableCodeGenTest(s2d));
		runner.addCase(new bh.test.examples.ScreenTransitionTest());
		runner.addCase(new bh.test.examples.ScreenTransitionIntegrationTest());
		runner.addCase(new bh.test.examples.ScreenManagerDialogTransitionTest());
		runner.addCase(new bh.test.examples.ScreenManagerModalOverlayTest());
		runner.addCase(new bh.test.examples.ScreenManagerShowingTest());
		runner.addCase(new bh.test.examples.AnimatedPathTest());
		runner.addCase(new bh.test.examples.AnimatedPathBuilderTest());
		runner.addCase(new bh.test.examples.FloatingTextHelperTest());
		runner.addCase(new bh.test.examples.ScreenShakeHelperTest());
		runner.addCase(new bh.test.examples.HeapsUtilsTest());
		runner.addCase(new bh.test.examples.HexApiTest());
		runner.addCase(new bh.test.examples.ColorUtilsTest());
		runner.addCase(new bh.test.examples.CardHandOrchestratorTest());
		runner.addCase(new bh.test.examples.CardHandIntegrationTest());
		runner.addCase(new bh.test.examples.CardHandTargetingTest());
		runner.addCase(new bh.test.examples.AnimFilterRuntimeTest());
		runner.addCase(new bh.test.examples.AnimFilterStateConditionalTest());
		runner.addCase(new bh.test.examples.RichTextTest());
		runner.addCase(new bh.test.examples.ParameterizedSlotTest());
		runner.addCase(new bh.test.examples.InteractiveEventTest());
		runner.addCase(new bh.test.examples.FlowOverflowTest());
		runner.addCase(new bh.test.examples.DynamicRefTest());
		runner.addCase(new bh.test.examples.BitFlagTest());
		runner.addCase(new bh.test.examples.UIMultiAnimGridTest());
		runner.addCase(new bh.test.examples.UIDraggableTest());
		runner.addCase(new bh.test.examples.UIScrollableScreenTest());
		runner.addCase(new bh.test.examples.InteractionControllerTest());
		runner.addCase(new bh.test.examples.EventPriorityTest());
		runner.addCase(new bh.test.examples.RubeGoldbergIncrementalTest());
		runner.addCase(new bh.test.examples.ApplyParamUpdateTest());
		runner.addCase(new bh.test.examples.CodegenOverlappingApplyTest());
		runner.addCase(new bh.test.examples.CodegenApplyPosAdditiveTest());
		runner.addCase(new bh.test.examples.GridCellHoverRegressionTest());
		runner.addCase(new bh.test.examples.CodegenIncrementalGfxPxTest());
		runner.addCase(new bh.test.examples.CodegenIncrementalMaskFlowTest());
		runner.addCase(new bh.test.examples.CodegenIncrementalInteractiveStateanimTest());
		runner.addCase(new bh.test.examples.CodegenRepeatFallbackUntrackedTest());
		runner.addCase(new bh.test.examples.CodegenDynamicRefForwardingTest());
		runner.addCase(new bh.test.examples.CodegenStaticRefForwardingTest());
		runner.addCase(new bh.test.examples.CodegenExternalPaletteTest());
		runner.addCase(new bh.test.examples.ChainBoundaryConditionalTest());
		runner.addCase(new bh.test.examples.EnumNumericConditionalTest());
		runner.addCase(new bh.test.examples.BracketMultiValueConditionalTest());
		runner.addCase(new bh.test.examples.UIScreenUpdateAllocationTest());
		runner.addCase(new bh.test.examples.StrictDColorVerbatimTest());
		runner.addCase(new bh.test.examples.CodegenRootTintTest());
		runner.addCase(new bh.test.examples.CodegenHasSlotDynRefTest());
		runner.addCase(new bh.test.examples.CodegenStaticRefDynamicNameTest());
		runner.addCase(new bh.test.examples.StaticRefIncrementalTest());
		runner.addCase(new bh.test.examples.CodegenSwitchInactiveArmTest());
		runner.addCase(new bh.test.examples.CodegenRepeatConditionalTest());
		runner.addCase(new bh.test.examples.CodegenIntTruncationParityTest());
		runner.addCase(new bh.test.examples.CodegenDynRefKeyContractTest());
		runner.addCase(new bh.test.examples.StringFloatConditionalParityTest());
		runner.addCase(new bh.test.examples.NestedIndexedCollisionTest());
		runner.addCase(new bh.test.examples.CodegenTernaryEqualityParityTest());
		runner.addCase(new bh.test.examples.CodegenBatchUpdateParityTest());
		runner.addCase(new bh.test.examples.Repeat2DIncrementalTest());
		runner.addCase(new bh.test.examples.PaletteIndexTrackingTest());
		runner.addCase(new bh.test.examples.CodegenRepeatParamParityTest());
		runner.addCase(new bh.test.examples.CodegenCtxSizeTest());
		runner.addCase(new bh.test.examples.CodegenSwitchDefaultOrderTest());
		runner.addCase(new bh.test.examples.CodegenBatchTransitionParityTest());
		runner.addCase(new bh.test.examples.CodegenRepeatGateTest());
		runner.addCase(new bh.test.examples.CodegenNodeIndexContractTest());
		runner.addCase(new bh.test.examples.CodegenPaletteIndexTrackingTest());
		runner.addCase(new bh.test.examples.CodegenExprRefireScopeTest());
		runner.addCase(new bh.test.examples.CodegenContainerLayerTest());
		runner.addCase(new bh.test.examples.CodegenRepeat2DParityTest());
		runner.addCase(new bh.test.examples.CodegenTileSourceParityTest());
		runner.addCase(new bh.test.examples.CodegenNamedHexCoordTest());
		runner.addCase(new bh.test.examples.CodegenTextMaxWidthParityTest());
		runner.addCase(new bh.test.examples.NumbersAndBoxesTest());
		runner.addCase(new bh.test.examples.CodegenLayoutParamPointsTest());
		runner.addCase(new bh.test.examples.CodegenForwardStringConcatTest());
		runner.addCase(new bh.test.examples.CodegenSwitchFinalRefsTest());
		runner.addCase(new bh.test.examples.FontCapMetricsTest());
		runner.addCase(new bh.test.examples.IncrementalReviewTest());
		runner.addCase(new bh.test.examples.ReviewP1BatchTest());
		runner.addCase(new bh.test.examples.ReviewP1CodegenTest());
		runner.addCase(new bh.test.examples.ColourAlphaTest());
		runner.addCase(new bh.test.examples.RootTileGroupTest());
		runner.addCase(new bh.test.examples.DrawnInteractivesTest());
		runner.addCase(new bh.test.examples.RefsSlotsReviewTest());
		runner.addCase(new bh.test.examples.CodegenParityReviewTest());
		runner.addCase(new bh.test.examples.IndexExpressionTest());
		runner.addCase(new bh.test.examples.LifecycleReviewTest());
		runner.addCase(new bh.test.examples.AllocationSmokeTest());
		runner.addCase(new bh.test.examples.NinePatchModesTest());
		runner.addCase(new bh.test.examples.CursorTest());
		runner.addCase(new bh.test.examples.RegisteredNamesTest());
		runner.addCase(new bh.test.examples.UIScrollbarWidgetTest());
		runner.addCase(new bh.test.examples.AudioHooksTest());
		runner.addCase(new bh.test.examples.GaplessMp3Test());
		runner.addCase(new bh.test.examples.AudioTest());
		runner.addCase(new bh.test.examples.AudioMixTest());
		runner.addCase(new bh.test.examples.AudioScreenTest());
		runner.addCase(new bh.test.examples.AudioCodegenTest());
		runner.addCase(new bh.test.examples.ManimNeedsTest());
		runner.addCase(new bh.test.examples.ExportDocCommentTest());
		#if MULTIANIM_DEV
		runner.addCase(new bh.test.examples.HotReloadTest());
		runner.addCase(new bh.test.examples.DevBridgeTest());
		runner.addCase(new bh.test.examples.HotReloadReviewTest());
		#end
	}

	static function main() {
		#if VERBOSE
		trace("Starting test app...");
		#end
		new TestApp();
	}
}
