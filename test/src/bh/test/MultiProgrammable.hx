package bh.test;

@:build(bh.multianim.ProgrammableCodeGen.buildAll())
class MultiProgrammable extends bh.multianim.ProgrammableBuilder {
	@:manim("test/examples/35-tintDemo/tintDemo.manim", "tintDemo")
	public var tint;

	@:manim("test/examples/158-audioBlocks/audioBlocks.manim", "audioBlocks")
	public var audioBlocks;

	@:manim("test/examples/36-codegenButton/codegenButton.manim", "codegenButton")
	public var button;

	@:manim("test/examples/37-codegenHealthbar/codegenHealthbar.manim", "codegenHealthbar")
	public var healthbar;

	@:manim("test/examples/38-codegenDialog/codegenDialog.manim", "codegenDialog")
	public var dialog;

	@:manim("test/examples/39-codegenRepeat/codegenRepeat.manim", "codegenRepeat")
	public var repeat;

	@:manim("test/examples/40-codegenRepeat2d/codegenRepeat2d.manim", "codegenRepeat2d")
	public var repeat2d;

	@:manim("test/examples/41-codegenLayout/codegenLayout.manim", "codegenLayout")
	public var layout;

	@:manim("test/examples/42-codegenTilesIter/codegenTilesIter.manim", "codegenTilesIter")
	public var tilesIter;

	@:manim("test/examples/43-codegenGraphics/codegenGraphics.manim", "codegenGraphics")
	public var graphics;

	@:manim("test/examples/44-codegenReference/codegenReference.manim", "codegenReference")
	public var reference;

	@:manim("test/examples/45-codegenFilterParam/codegenFilterParam.manim", "codegenFilterParam")
	public var filterParam;

	@:manim("test/examples/46-codegenGridPos/codegenGridPos.manim", "codegenGridPos")
	public var gridPos;

	@:manim("test/examples/47-codegenHexPos/codegenHexPos.manim", "codegenHexPos")
	public var hexPos;

	@:manim("test/examples/48-codegenTextOpts/codegenTextOpts.manim", "codegenTextOpts")
	public var textOpts;

	@:manim("test/examples/49-codegenBoolFloat/codegenBoolFloat.manim", "codegenBoolFloat")
	public var boolFloat;

	@:manim("test/examples/50-codegenRangeFlags/codegenRangeFlags.manim", "codegenRangeFlags")
	public var rangeFlags;

	@:manim("test/examples/51-codegenParticles/codegenParticles.manim", "codegenParticles")
	public var particles;

	@:manim("test/examples/52-codegenBlendMode/codegenBlendMode.manim", "codegenBlendMode")
	public var blendMode;

	@:manim("test/examples/53-codegenApply/codegenApply.manim", "codegenApply")
	public var apply;

	@:manim("test/examples/17-applyDemo/applyDemo.manim", "applyDemo")
	public var applyDemo;

	@:manim("test/examples/1-hexGridPixels/hexGridPixels.manim", "hexGridPixels")
	public var hexGridPixels;

	@:manim("test/examples/2-textDemo/textDemo.manim", "textDemo")
	public var textDemo;

	@:manim("test/examples/3-bitmapDemo/bitmapDemo.manim", "bitmapDemo")
	public var bitmapDemo;

	@:manim("test/examples/4-repeatableDemo/repeatableDemo.manim", "repeatableDemo")
	public var repeatableDemo;

	@:manim("test/examples/6-flowDemo/flowDemo.manim", "flowDemo")
	public var flowDemo;

	@:manim("test/examples/8-layersDemo/layersDemo.manim", "layersDemo")
	public var layersDemo;

	@:manim("test/examples/9-ninePatchDemo/ninePatchDemo.manim", "ninePatchDemo")
	public var ninePatchDemo;

	@:manim("test/examples/10-referenceDemo/referenceDemo.manim", "referenceDemo")
	public var referenceDemo;

	@:manim("test/examples/11-bitmapAlignDemo/bitmapAlignDemo.manim", "bitmapAlignDemo")
	public var bitmapAlignDemo;

	@:manim("test/examples/13-layoutRepeatableDemo/layoutRepeatableDemo.manim", "layoutRepeatableDemo")
	public var layoutRepeatableDemo;

	@:manim("test/examples/14-tileGroupDemo/tileGroupDemo.manim", "tileGroupDemo")
	public var tileGroupDemo;

	@:manim("test/examples/18-conditionalsDemo/conditionalsDemo.manim", "main")
	public var conditionalsDemo;

	@:manim("test/examples/19-ternaryOpDemo/ternaryOpDemo.manim", "ternaryOpDemo")
	public var ternaryOpDemo;

	@:manim("test/examples/20-graphicsDemo/graphicsDemo.manim", "graphicsDemo")
	public var graphicsDemo;

	@:manim("test/examples/21-repeatable2dDemo/repeatable2dDemo.manim", "repeatable2dDemo")
	public var repeatable2dDemo;

	@:manim("test/examples/23-atlasDemo/atlasDemo.manim", "atlasDemo")
	public var atlasDemo;

	@:manim("test/examples/26-fontShowcase/fontShowcase.manim", "fontShowcase")
	public var fontShowcase;

	@:manim("test/examples/27-scalePositionDemo/scalePositionDemo.manim", "scalePositionDemo")
	public var scalePositionDemo;

	@:manim("test/examples/31-elseDefaultDemo/elseDefaultDemo.manim", "elseDefaultDemo")
	public var elseDefaultDemo;

	@:manim("test/examples/5-stateAnimDemo/stateAnimDemo.manim", "stateAnimDemo")
	public var stateAnimDemo;

	@:manim("test/examples/7-paletteDemo/paletteDemo.manim", "paletteDemo")
	public var paletteDemo;

	@:manim("test/examples/12-updatableDemo/updatableDemo.manim", "updatableDemo")
	public var updatableDemo;

	@:manim("test/examples/15-stateAnimConstructDemo/stateAnimConstructDemo.manim", "stateAnimConstructDemo")
	public var stateAnimConstructDemo;

	@:manim("test/examples/16-divModDemo/divModDemo.manim", "divModDemo")
	public var divModDemo;

	@:manim("test/examples/22-tilesIteration/tilesIteration.manim", "tilesIteration")
	public var tilesIteration;

	@:manim("test/examples/24-autotileCross/autotileCross.manim", "autotileCross")
	public var autotileCross;

	@:manim("test/examples/25-autotileBlob47/autotileBlob47.manim", "autotileBlob47")
	public var autotileBlob47;

	@:manim("test/examples/32-namedFilterParams/namedFilterParams.manim", "namedFilterParams")
	public var namedFilterParams;

	@:manim("test/examples/33-inlineAtlas2Demo/inlineAtlas2Demo.manim", "inlineAtlas2Demo")
	public var inlineAtlas2Demo;

	@:manim("test/examples/34-maskDemo/maskDemo.manim", "maskDemo")
	public var maskDemo;

	@:manim("test/examples/28-autotileDemoSyntax/autotileDemoSyntax.manim", "autotileDemoSyntax")
	public var autotileDemoSyntax;

	@:manim("test/examples/29-forgottenPlainsTerrain/forgottenPlainsTerrain.manim", "forgottenPlainsTerrain")
	public var forgottenPlainsTerrain;

	@:manim("test/examples/30-blob47Fallback/blob47Fallback.manim", "blob47Fallback")
	public var blob47Fallback;

	@:manim("test/examples/153-autotileCorner/autotileCorner.manim", "autotileCorner")
	public var autotileCorner;

	@:manim("test/examples/154-animLayers/animLayers.manim", "animLayers")
	public var animLayers;

	@:manim("test/examples/154-animLayers/animLayers.manim", "animLayersParams")
	public var animLayersParams;

	@:manim("test/examples/155-tilemap/tilemap.manim", "tilemapDemo")
	public var tilemapDemo;

	@:manim("test/examples/168-tilemapGrids/tilemapGrids.manim", "tilemapGrids")
	public var tilemapGrids;

	@:manim("test/examples/169-tilemapLifted/tilemapLifted.manim", "tilemapLifted")
	public var tilemapLifted;

	@:manim("test/examples/170-tilemapIgnore/tilemapIgnore.manim", "tilemapIgnore")
	public var tilemapIgnore;

	@:manim("test/examples/171-tilemapSunkenFloor/tilemapSunkenFloor.manim", "tilemapSunkenFloor")
	public var tilemapSunkenFloor;

	@:manim("test/examples/177-tilemapSideCells/tilemapSideCells.manim", "tilemapSideCells")
	public var tilemapSideCells;

	@:manim("test/examples/178-tilemapSideCellsLifted/tilemapSideCellsLifted.manim", "tilemapSideCellsLifted")
	public var tilemapSideCellsLifted;

	@:manim("test/examples/181-tilemapSorted/tilemapSorted.manim", "tilemapSorted")
	public var tilemapSorted;

	@:manim("test/examples/184-rpgmakerAutotile/rpgmakerAutotile.manim", "rpgmakerAutotile")
	public var rpgmakerAutotile;

	@:manim("test/examples/186-colourAlpha/colourAlpha.manim", "colourAlpha")
	public var colourAlpha;

	@:manim("test/examples/186-colourAlpha/colourAlpha.manim", "colourAlphaParam")
	public var colourAlphaParam;

	@:manim("test/examples/186-colourAlpha/colourAlpha.manim", "colourAlphaPixels")
	public var colourAlphaPixels;

	@:manim("test/examples/188-rootTileGroup/rootTileGroup.manim", "rootTileGroup")
	public var rootTileGroup;

	@:manim("test/examples/189-roughEdges/roughEdges.manim", "roughEdges")
	public var roughEdges;

	@:manim("test/examples/190-autotilePartial/autotilePartial.manim", "autotilePartial")
	public var autotilePartial;

	@:manim("test/examples/191-tilemapTerrainOffset/tilemapTerrainOffset.manim", "tilemapTerrainOffset")
	public var tilemapTerrainOffset;

	@:manim("test/examples/192-tilemapRiseCorners/tilemapRiseCorners.manim", "tilemapRiseCorners")
	public var tilemapRiseCorners;

	@:manim("test/examples/193-tilemapRamps/tilemapRamps.manim", "tilemapRamps")
	public var tilemapRamps;

	@:manim("test/examples/194-tilemapFences/tilemapFences.manim", "tilemapFences")
	public var tilemapFences;

	@:manim("test/examples/195-autotileHexSides/autotileHexSides.manim", "autotileHexSides")
	public var autotileHexSides;

	@:manim("test/examples/196-tilemapWallFaces/tilemapWallFaces.manim", "tilemapWallFaces")
	public var tilemapWallFaces;

	@:manim("test/examples/197-autotileCrossPartial/autotileCrossPartial.manim", "autotileCrossPartial")
	public var autotileCrossPartial;

	@:manim("test/examples/198-tilemapCutCorners/tilemapCutCorners.manim", "tilemapCutCorners")
	public var tilemapCutCorners;

	@:manim("test/examples/199-tilemapBridges/tilemapBridges.manim", "tilemapBridges")
	public var tilemapBridges;

	@:manim("test/examples/200-tilemapRules/tilemapRules.manim", "tilemapRules")
	public var tilemapRules;

	@:manim("test/examples/201-tilemapTurns/tilemapTurns.manim", "tilemapTurns")
	public var tilemapTurns;

	@:manim("test/examples/202-tilemapParallax/tilemapParallax.manim", "tilemapParallax")
	public var tilemapParallax;

	@:manim("test/examples/203-tilemapTilesets/tilemapTilesets.manim", "tilemapTilesets")
	public var tilemapTilesets;

	@:manim("test/examples/204-tilemapSideRules/tilemapSideRules.manim", "tilemapSideRules")
	public var tilemapSideRules;

	@:manim("test/examples/187-drawnInteractives/drawnInteractives.manim", "drawnArms")
	public var drawnArms;

	@:manim("test/examples/187-drawnInteractives/drawnInteractives.manim", "drawnFade")
	public var drawnFade;

	@:manim("test/examples/54-codegenPaletteReplace/codegenPaletteReplace.manim", "codegenPaletteReplace")
	public var paletteReplace;

	@:manim("test/examples/55-codegenArray/codegenArray.manim", "codegenArray")
	public var array;

	@:manim("test/examples/56-codegenGridFunc/codegenGridFunc.manim", "codegenGridFunc")
	public var gridFunc;

	@:manim("test/examples/57-codegenMultiNamed/codegenMultiNamed.manim", "codegenMultiNamed")
	public var multiNamed;

	@:manim("test/examples/58-easingCurvesDemo/easingCurvesDemo.manim", "easingCurvesDemo")
	public var easingCurves;

	@:manim("test/examples/59-segmentedCurvesDemo/segmentedCurvesDemo.manim", "segmentedCurvesDemo")
	public var segmentedCurves;

	@:manim("test/examples/60-newPathCommands/newPathCommands.manim", "newPathCommands")
	public var newPathCommands;

	@:manim("test/examples/61-animatedPathCurves/animatedPathCurves.manim", "animatedPathCurves")
	public var animatedPathCurves;

	@:data("test/examples/62-dataBlock/dataBlock.manim", "gameData")
	public var gameData;

	@:data("test/examples/62-dataBlock/dataBlock.manim", "gameData", "bh.test.data")
	public var gameDataTypePkg;

	@:data("test/examples/62-dataBlock/dataBlock.manim", "gameData", "bh.test.merged", mergeTypes)
	public var gameDataMerged1;

	@:data("test/examples/62-dataBlock/dataBlock.manim", "gameData", "bh.test.merged", mergeTypes)
	public var gameDataMerged2;

	// Tables, picks and a tree (DataTablesTest)
	@:data("test/examples/62-dataBlock/dataTables.manim", "cards")
	public var cardsData;

	// The same block twice in one package, merged: one ids class per record (DataTablesTest)
	@:data("test/examples/62-dataBlock/dataTables.manim", "cards", "bh.test.merged", mergeTypes)
	public var cardsMerged;

	@:data("test/examples/62-dataBlock/dataTables.manim", "cards", "bh.test.merged", mergeTypes)
	public var cardsMerged2;

	@:manim("test/examples/64-repeatRebuild/repeatRebuild.manim", "repeatRebuild")
	public var repeatRebuild;

	@:manim("test/examples/65-repeatAllNodes/repeatAllNodes.manim", "repeatAllNodes")
	public var repeatAllNodes;

	@:manim("test/examples/66-flowBgDemo/flowBgDemo.manim", "flowBgDemo")
	public var flowBgDemo2;

	@:manim("test/examples/67-interactiveMetadata/interactiveMetadata.manim", "interactiveMetadata")
	public var interactiveMetadata;

	@:manim("test/examples/68-filtersAdvanced/filtersAdvanced.manim", "filtersAdvanced")
	public var filtersAdvanced;

	@:manim("test/examples/70-indexedNamed/indexedNamed.manim", "indexedNamed")
	public var indexedNamed;

	@:manim("test/examples/71-slotDemo/slotDemo.manim", "slotDemo")
	public var slotDemo;

	@:manim("test/examples/72-flowAdvanced/flowAdvanced.manim", "flowAdvanced")
	public var flowAdvanced;

	@:manim("test/examples/73-dynamicRefs/dynamicRefs.manim", "dynamicRefs")
	public var dynamicRefs;

	@:manim("test/examples/74-dynamicRefScope/dynamicRefScope.manim", "dynamicRefScope")
	public var dynamicRefScope;

	@:manim("test/examples/76-comboUnconditional/comboUnconditional.manim", "comboUnconditional")
	public var comboUnconditional;

	@:manim("test/examples/63-finalVarDemo/finalVarDemo.manim", "finalVarDemo")
	public var finalVarDemo;

	@:manim("test/examples/69-manimImport/manimImport.manim", "manimImport")
	public var manimImport;

	@:manim("test/examples/80-codegenColorDiv/codegenColorDiv.manim", "codegenColorDiv")
	public var colorDiv;

	@:manim("test/examples/81-slotParams/slotParams.manim", "slotParams")
	public var slotParams;

	@:manim("test/examples/82-layoutMultiChild/layoutMultiChild.manim", "layoutMultiChild")
	public var layoutMultiChild;

	@:manim("test/examples/83-slot2dIndex/slot2dIndex.manim", "slot2dIndex")
	public var slot2dIndex;

	@:manim("test/examples/84-slotContent/slotContent.manim", "slotContentDemo")
	public var slotContentDemo;

	@:manim("test/examples/85-fontHeight/fontHeight.manim", "fontHeight")
	public var fontHeight;

	@:manim("test/examples/86-layoutAlign/layoutAlign.manim", "layoutAlign")
	public var layoutAlign;

	@:manim("test/examples/87-codegenHexRuntime/codegenHexRuntime.manim", "codegenHexRuntime")
	public var hexRuntime;

	@:manim("test/examples/88-colorVerification/colorVerification.manim", "colorVerification")
	public var colorVerification;

	@:manim("test/examples/90-rotateDemo/rotateDemo.manim", "rotateDemo")
	public var rotateDemo;

	@:manim("test/examples/75-progressBarDemo/progressBarDemo.manim", "progressBarLayout")
	public var progressBarLayout;

	@:manim("test/examples/78-characterSheetDemo/characterSheetDemo.manim", "characterSheetDemo")
	public var characterSheetDemo;

	@:manim("test/examples/79-tileParamDemo/tileParamDemo.manim", "tileParamDemo")
	public var tileParamDemo;

	@:manim("test/examples/91-namedRange/namedRange.manim", "namedRange")
	public var namedRange;

	@:manim("test/examples/92-richText/richText.manim", "richText")
	public var richText;

	@:manim("test/examples/93-curveOperations/curveOperations.manim", "curveOperations")
	public var curveOperations;

	@:manim("test/examples/94-builtinCurves/builtinCurves.manim", "builtinCurves")
	public var builtinCurves;

	@:manim("test/examples/95-transition/transition.manim", "transFade")
	public var transFade;

	@:manim("test/examples/95-transition/transition.manim", "transCrossfade")
	public var transCrossfade;

	@:manim("test/examples/95-transition/transition.manim", "transCrossfadeEased")
	public var transCrossfadeEased;

	@:manim("test/examples/95-transition/transition.manim", "transFlipX")
	public var transFlipX;

	@:manim("test/examples/95-transition/transition.manim", "transFlipY")
	public var transFlipY;

	@:manim("test/examples/95-transition/transition.manim", "transSlideLeft")
	public var transSlideLeft;

	@:manim("test/examples/95-transition/transition.manim", "transSlideDown")
	public var transSlideDown;

	@:manim("test/examples/96-autoFit/autoFit.manim", "autoFit")
	public var autoFit;

	@:manim("test/examples/97-flowConditional/flowConditional.manim", "flowConditional")
	public var flowConditional;

	@:manim("test/examples/98-customFilter/customFilter.manim", "customFilter")
	public var customFilter;

	@:manim("test/examples/100-switchDemo/switchDemo.manim", "switchDemo")
	public var switchDemo;

	@:manim("test/examples/100-switchDemo/switchDemo.manim", "colorSwitchWidths")
	public var colorSwitchWidths;

	@:manim("test/examples/100-switchDemo/switchDemo.manim", "colorSwitchAlpha")
	public var colorSwitchAlpha;

	@:manim("test/examples/101-animFlip/animFlip.manim", "animFlip")
	public var animFlip;

	@:manim("test/examples/102-switchRepeat/switchRepeat.manim", "switchRepeat")
	public var switchRepeat;

	@:manim("test/examples/102-switchRepeat/switchRepeat.manim", "switchFixedRepeat")
	public var switchFixedRepeat;

	@:manim("test/examples/102-switchRepeat/switchRepeat.manim", "switchText")
	public var switchText;

	@:manim("test/examples/102-switchRepeat/switchRepeat.manim", "switchNested")
	public var switchNested;

	@:manim("test/examples/102-switchRepeat/switchRepeat.manim", "switchExpr")
	public var switchExpr;

	@:manim("test/examples/102-switchRepeat/switchRepeat.manim", "switchRepeatDemo")
	public var switchRepeatDemo;

	@:manim("test/examples/103-switchArmContext/switchArmContext.manim", "switchGridArm")
	public var switchGridArm;

	@:manim("test/examples/103-switchArmContext/switchArmContext.manim", "switchCallbackArm")
	public var switchCallbackArm;

	@:manim("test/examples/103-switchArmContext/switchArmContext.manim", "slotParamContextHost")
	public var slotParamContextHost;

	@:manim("test/examples/104-codegenInteractive/codegenInteractive.manim", "codegenBoundBtn")
	public var codegenBoundBtn;

	@:manim("test/examples/104-codegenInteractive/codegenInteractive.manim", "codegenAutoBtn")
	public var codegenAutoBtn;

	@:manim("test/examples/104-codegenInteractive/codegenInteractive.manim", "codegenSwitchBtn")
	public var codegenSwitchBtn;

	@:manim("test/examples/104-codegenInteractive/codegenInteractive.manim", "codegenLoopSlot")
	public var codegenLoopSlot;

	@:manim("test/examples/104-codegenInteractive/codegenInteractive.manim", "codegenTypedParams")
	public var codegenTypedParams;

	@:manim("test/examples/104-codegenInteractive/codegenInteractive.manim", "codegenIdExpr")
	public var codegenIdExpr;

	@:manim("test/examples/105-rootProperties/rootProperties.manim", "rootProperties")
	public var rootProperties;

	@:manim("test/examples/106-switchArmNames/switchArmNames.manim", "switchArmNames")
	public var switchArmNames;

	@:manim("test/examples/106-switchArmNames/switchArmNames.manim", "switchArmSlot")
	public var switchArmSlot;

	@:manim("test/examples/106-switchArmNames/switchArmNames.manim", "switchArmDynamicRef")
	public var switchArmDynamicRef;

	@:manim("test/examples/106-switchArmNames/switchArmNames.manim", "switchUnrelatedParam")
	public var switchUnrelatedParam;

	@:manim("test/examples/107-rubeGoldberg/rubeGoldberg.manim", "rubeGoldberg")
	public var rubeGoldberg;

	@:manim("test/examples/107-rubeGoldberg/rubeGoldberg.manim", "rgCardA")
	public var rgCardA;

	@:manim("test/examples/107-rubeGoldberg/rubeGoldberg.manim", "rgCardB")
	public var rgCardB;

	@:manim("test/examples/107-rubeGoldberg/rubeGoldberg.manim", "rgCardC")
	public var rgCardC;

	@:data("test/examples/107-rubeGoldberg/rubeGoldberg.manim", "rgInfo")
	public var rgInfo;

	@:manim("test/examples/108-applyParamUpdate/applyParamUpdate.manim", "applyParamUpdate")
	public var applyParamUpdate;

	@:manim("test/examples/215-extension/extension.manim", "extHero")
	public var extHero;

	@:manim("test/examples/215-extension/extension.manim", "extFlow")
	public var extFlow;

	@:manim("test/examples/215-extension/extension.manim", "extRepeat")
	public var extRepeat;

	@:manim("test/examples/215-extension/extension.manim", "extArms")
	public var extArms;

	@:manim("test/examples/215-extension/extension.manim", "extLook")
	public var extLook;

	@:manim("test/examples/215-extension/extension.manim", "extLivePoint")
	public var extLivePoint;

	@:manim("test/examples/215-extension/extension.manim", "extNested")
	public var extNested;

	@:manim("test/examples/215-extension/extension.manim", "extSwitch")
	public var extSwitch;

	@:manim("test/examples/215-extension/extension.manim", "extNamedColor")
	public var extNamedColor;

	@:manim("test/examples/215-extension/extension.manim", "extArmInput")
	public var extArmInput;

	@:manim("test/examples/215-extension/extension.manim", "extMixed")
	public var extMixed;

	@:manim("test/examples/215-extension/extension.manim", "extGrid")
	public var extGrid;

	@:manim("test/examples/215-extension/extension.manim", "extGridN")
	public var extGridN;

	@:manim("test/examples/215-extension/extension.manim", "extNames")
	public var extNames;

	@:manim("test/examples/215-extension/extension.manim", "extNamesAsNumber")
	public var extNamesAsNumber;

	@:manim("test/examples/215-extension/extension.manim", "extMoved")
	public var extMoved;

	@:manim("test/examples/215-extension/extension.manim", "extRepeatN")
	public var extRepeatN;

	@:manim("test/examples/216-loopConditionExpr/loopConditionExpr.manim", "loopConditionExpr")
	public var loopConditionExpr;

	@:manim("test/examples/217-flipAndScaleXY/flipAndScaleXY.manim", "flipAndScaleXY")
	public var flipAndScaleXY;

	@:manim("test/examples/122-codegenOverlappingApply/codegenOverlappingApply.manim", "codegenOverlappingApply")
	public var codegenOverlappingApply;

	@:manim("test/examples/126-codegenApplyPosAdditive/codegenApplyPosAdditive.manim", "codegenApplyPosAdditive")
	public var codegenApplyPosAdditive;

	@:manim("test/examples/109-codegenIncrementalGfxPx/codegenIncrementalGfxPx.manim", "codegenIncGraphics")
	public var codegenIncGraphics;

	@:manim("test/examples/109-codegenIncrementalGfxPx/codegenIncrementalGfxPx.manim", "codegenIncPixels")
	public var codegenIncPixels;

	@:manim("test/examples/110-codegenIncrementalMaskFlow/codegenIncrementalMaskFlow.manim", "codegenIncMask")
	public var codegenIncMask;

	@:manim("test/examples/110-codegenIncrementalMaskFlow/codegenIncrementalMaskFlow.manim", "codegenIncFlow")
	public var codegenIncFlow;

	@:manim("test/examples/111-codegenIncrementalInteractiveStateanim/codegenIncrementalInteractiveStateanim.manim", "codegenIncInteractive")
	public var codegenIncInteractive;

	@:manim("test/examples/111-codegenIncrementalInteractiveStateanim/codegenIncrementalInteractiveStateanim.manim", "codegenIncStateanim")
	public var codegenIncStateanim;

	@:manim("test/examples/111-codegenIncrementalInteractiveStateanim/codegenIncrementalInteractiveStateanim.manim", "codegenIncUntrackedId")
	public var codegenIncUntrackedId;

	@:manim("test/examples/111-codegenIncrementalInteractiveStateanim/codegenIncrementalInteractiveStateanim.manim", "codegenIncUntrackedMeta")
	public var codegenIncUntrackedMeta;

	@:manim("test/examples/111-codegenIncrementalInteractiveStateanim/codegenIncrementalInteractiveStateanim.manim", "codegenIncSelector")
	public var codegenIncSelector;

	@:manim("test/examples/112-chainBoundary/chainBoundary.manim", "chainBoundary")
	public var chainBoundary;

	@:manim("test/examples/113-codegenGraphicsReattach/codegenGraphicsReattach.manim", "codegenGraphicsReattach")
	public var codegenGraphicsReattach;

	@:manim("test/examples/114-codegenRepeatFallbackUntracked/codegenRepeatFallbackUntracked.manim", "paramDepRepeatUntrackedId")
	public var paramDepRepeatUntrackedId;

	@:manim("test/examples/114-codegenRepeatFallbackUntracked/codegenRepeatFallbackUntracked.manim", "paramDepRepeatUntrackedDynRefTarget")
	public var paramDepRepeatUntrackedDynRefTarget;

	@:manim("test/examples/114-codegenRepeatFallbackUntracked/codegenRepeatFallbackUntracked.manim", "paramDepRepeatUntrackedCondition")
	public var paramDepRepeatUntrackedCondition;

	@:manim("test/examples/114-codegenRepeatFallbackUntracked/codegenRepeatFallbackUntracked.manim", "paramDepRepeatUntrackedChildPos")
	public var paramDepRepeatUntrackedChildPos;

	@:manim("test/examples/115-codegenExternalPalette/codegenExternalPalette.manim", "codegenExternalPalette")
	public var codegenExternalPalette;

	@:manim("test/examples/115-codegenExternalPalette/codegenExternalPalette.manim", "externalSwap")
	public var externalSwap;

	@:manim("test/examples/115-codegenExternalPalette/codegenExternalPalette.manim", "refColour")
	public var refColour;

	@:manim("test/examples/115-codegenExternalPalette/codegenExternalPalette.manim", "gfxColourRows")
	public var gfxColourRows;

	@:manim("test/examples/115-codegenExternalPalette/codegenExternalPalette.manim", "hpBoxes")
	public var hpBoxes;

	@:manim("test/examples/115-codegenExternalPalette/codegenExternalPalette.manim", "hpGrid")
	public var hpGrid;

	@:manim("test/examples/116-enumNumericConditional/enumNumericConditional.manim", "enumNumericConditional")
	public var enumNumericConditional;

	@:manim("test/examples/116-enumNumericConditional/enumNumericConditional.manim", "boolChoices")
	public var boolChoices;

	@:manim("test/examples/116-enumNumericConditional/enumNumericConditional.manim", "numberChoices")
	public var numberChoices;

	@:manim("test/examples/130-bracketMultiValueConditional/bracketMultiValueConditional.manim", "bracketMultiValueConditional")
	public var bracketMultiValueConditional;

	@:manim("test/examples/117-codegenForwardingFailure/codegenForwardingFailure.manim", "codegenForwardingFailure")
	public var codegenForwardingFailure;

	@:manim("test/examples/118-codegenDynamicRefForwarding/codegenDynamicRefForwarding.manim", "codegenDynamicRefForwarding")
	public var codegenDynamicRefForwarding;

	@:manim("test/examples/122-codegenDynamicRefEnumForwarding/codegenDynamicRefEnumForwarding.manim", "codegenDynamicRefEnumForwarding")
	public var codegenDynamicRefEnumForwarding;

	@:manim("test/examples/124-codegenStaticRefEnumForwarding/codegenStaticRefEnumForwarding.manim", "codegenStaticRefEnumForwarding")
	public var codegenStaticRefEnumForwarding;

	@:manim("test/examples/125-codegenRepeatSlot/repeatSlot.manim", "repeatSlotInner")
	public var repeatSlotInner;

	@:manim("test/examples/125-codegenRepeatSlot/repeatSlot.manim", "repeatSlotPanel")
	public var repeatSlotPanel;

	@:manim("test/examples/119-codegenRepeatShrink/codegenRepeatShrink.manim", "codegenRepeatShrink")
	public var codegenRepeatShrink;

	@:manim("test/examples/120-codegenParamScope/codegenParamScope.manim", "paramParticles")
	public var paramParticles;

	@:manim("test/examples/120-codegenParamScope/codegenParamScope.manim", "paramTileGroup")
	public var paramTileGroup;

	@:manim("test/examples/121-strictDColorVerbatim/strictDColorVerbatim.manim", "strictDTint")
	public var strictDTint;

	@:manim("test/examples/121-strictDColorVerbatim/strictDColorVerbatim.manim", "strictDPixels")
	public var strictDPixels;

	@:manim("test/examples/123-codegenRootTint/codegenRootTint.manim", "codegenRootTint")
	public var codegenRootTint;

	@:manim("test/examples/127-codegenHasSlotDynRef/codegenHasSlotDynRef.manim", "codegenHasSlotDynRef")
	public var codegenHasSlotDynRef;

	@:manim("test/examples/128-codegenStaticRefDynamicName/staticRefDynamicName.manim", "codegenStaticRefDynamicName")
	public var codegenStaticRefDynamicName;

	@:manim("test/examples/129-codegenIndexedDynamicRef/indexedDynamicRef.manim", "indexedDynamicRef")
	public var indexedDynamicRef;

	@:manim("test/examples/130-switchInactiveArmRebuild/switchInactiveArmRebuild.manim", "switchInactiveArmRebuild")
	public var switchInactiveArmRebuild;

	@:manim("test/examples/131-codegenRepeatConditional/repeatConditional.manim", "repeatCondParam")
	public var repeatCondParam;

	@:manim("test/examples/131-codegenRepeatConditional/repeatConditional.manim", "repeatCondLoopVar")
	public var repeatCondLoopVar;

	@:manim("test/examples/132-codegenIntTruncation/intTruncation.manim", "stepCountTrunc")
	public var stepCountTrunc;

	@:manim("test/examples/132-codegenIntTruncation/intTruncation.manim", "gridCoordParam")
	public var gridCoordParam;

	@:manim("test/examples/132-codegenIntTruncation/intTruncation.manim", "gridCoordStatic")
	public var gridCoordStatic;

	@:manim("test/examples/133-codegenDynRefKeyContract/dynRefKeyContract.manim", "dynRefUnnamedCollision")
	public var dynRefUnnamedCollision;

	@:manim("test/examples/133-codegenDynRefKeyContract/dynRefKeyContract.manim", "dynRefNamedDynamicTarget")
	public var dynRefNamedDynamicTarget;

	@:manim("test/examples/132-codegenIntTruncation/intTruncation.manim", "divOffsetFloat")
	public var divOffsetFloat;

	@:manim("test/examples/132-codegenIntTruncation/intTruncation.manim", "divGridFloat")
	public var divGridFloat;

	@:manim("test/examples/132-codegenIntTruncation/intTruncation.manim", "compoundTrunc")
	public var compoundTrunc;

	@:manim("test/examples/132-codegenIntTruncation/intTruncation.manim", "modGridFloat")
	public var modGridFloat;

	@:manim("test/examples/132-codegenIntTruncation/intTruncation.manim", "repeatCountParamTrunc")
	public var repeatCountParamTrunc;

	@:manim("test/examples/134-stringFloatConditional/stringFloatConditional.manim", "stringPipeSwitch")
	public var stringPipeSwitch;

	@:manim("test/examples/134-stringFloatConditional/stringFloatConditional.manim", "stringEqNumeric")
	public var stringEqNumeric;

	@:manim("test/examples/135-codegenTernaryEquality/ternaryEquality.manim", "ternaryEnumEq")
	public var ternaryEnumEq;

	@:manim("test/examples/135-codegenTernaryEquality/ternaryEquality.manim", "ternaryEnumNotEq")
	public var ternaryEnumNotEq;

	@:manim("test/examples/135-codegenTernaryEquality/ternaryEquality.manim", "ternaryStringEq")
	public var ternaryStringEq;

	@:manim("test/examples/136-codegenBatchUpdate/batchUpdate.manim", "batchTwoParams")
	public var batchTwoParams;

	@:manim("test/examples/136-codegenBatchUpdate/batchUpdate.manim", "batchCallbackTwoParams")
	public var batchCallbackTwoParams;

	@:manim("test/examples/137-codegenRepeatParamParity/repeatParamParity.manim", "stepParamOffsets")
	public var stepParamOffsets;

	@:manim("test/examples/137-codegenRepeatParamParity/repeatParamParity.manim", "stepParamOffsetsRt")
	public var stepParamOffsetsRt;

	@:manim("test/examples/137-codegenRepeatParamParity/repeatParamParity.manim", "rangeParamBounds")
	public var rangeParamBounds;

	@:manim("test/examples/137-codegenRepeatParamParity/repeatParamParity.manim", "flowRepeat")
	public var flowRepeat;

	@:manim("test/examples/137-codegenRepeatParamParity/repeatParamParity.manim", "pointForwardedChild")
	public var pointForwardedChild;

	@:manim("test/examples/137-codegenRepeatParamParity/repeatParamParity.manim", "rangeDescendingTo")
	public var rangeDescendingTo;

	@:manim("test/examples/137-codegenRepeatParamParity/repeatParamParity.manim", "rangeDescendingToParamStep")
	public var rangeDescendingToParamStep;

	@:manim("test/examples/137-codegenRepeatParamParity/repeatParamParity.manim", "rangeZeroParamStep")
	public var rangeZeroParamStep;

	// Also compiled in isolation by the 152 compile-check harness (Cg27Host)
	@:manim("test/examples/152-codegenCompileErrors/cg27-untyped-bool.manim", "untypedBool")
	public var untypedBool;

	@:manim("test/examples/138-codegenCtxSize/ctxSize.manim", "ctxSize")
	public var ctxSize;

	@:manim("test/examples/139-codegenSwitchDefaultOrder/switchDefaultOrder.manim", "switchDefaultOrder")
	public var switchDefaultOrder;

	@:manim("test/examples/140-codegenBatchTransition/batchTransition.manim", "batchTrans")
	public var batchTrans;

	@:manim("test/examples/140-codegenBatchTransition/batchTransition.manim", "batchSwitchKeep")
	public var batchSwitchKeep;

	@:manim("test/examples/141-codegenRepeatGate/repeatGate.manim", "condGate")
	public var condGate;

	@:manim("test/examples/141-codegenRepeatGate/repeatGate.manim", "dynRefLoopHost")
	public var dynRefLoopHost;

	@:manim("test/examples/142-codegenNodeIndex/nodeIndex.manim", "particlesRepeat")
	public var particlesRepeat;

	@:manim("test/examples/142-codegenNodeIndex/nodeIndex.manim", "tgCond")
	public var tgCond;

	@:manim("test/examples/143-codegenPaletteIdx/paletteIdx.manim", "palIdx")
	public var palIdx;

	@:manim("test/examples/144-codegenExprRefire/exprRefire.manim", "exprRefire")
	public var exprRefire;

	@:manim("test/examples/144-codegenExprRefire/exprRefire.manim", "cbFloat")
	public var cbFloat;

	@:manim("test/examples/145-codegenLayerAdd/layerAdd.manim", "layerRepeat")
	public var layerRepeat;

	@:manim("test/examples/146-codegenRepeat2dParity/repeat2dParity.manim", "r2dLayoutAxis")
	public var r2dLayoutAxis;

	@:manim("test/examples/146-codegenRepeat2dParity/repeat2dParity.manim", "r2dParamOffsets")
	public var r2dParamOffsets;

	@:manim("test/examples/146-codegenRepeat2dParity/repeat2dParity.manim", "r2dRangeValues")
	public var r2dRangeValues;

	@:manim("test/examples/146-codegenRepeat2dParity/repeat2dParity.manim", "r2dConstCountParamStep")
	public var r2dConstCountParamStep;

	@:manim("test/examples/146-codegenRepeat2dParity/repeat2dParity.manim", "r2dArrayAxis")
	public var r2dArrayAxis;

	@:manim("test/examples/147-codegenTileSource/tileSource.manim", "tileMisbind")
	public var tileMisbind;

	@:manim("test/examples/147-codegenTileSource/tileSource.manim", "crossGen")
	public var crossGen;

	@:manim("test/examples/147-codegenTileSource/tileSource.manim", "genTrunc")
	public var genTrunc;

	@:manim("test/examples/147-codegenTileSource/tileSource.manim", "autotilePivot")
	public var autotilePivot;

	@:manim("test/examples/148-codegenHexNamed/hexNamed.manim", "hexNamed")
	public var hexNamed;

	@:manim("test/examples/149-codegenTextWidth/textWidth.manim", "tScale")
	public var tScale;

	@:manim("test/examples/149-codegenTextWidth/textWidth.manim", "tGrid")
	public var tGrid;

	@:manim("test/examples/180-numbersAndBoxes/numbersAndBoxes.manim", "floatInInt")
	public var floatInInt;

	@:manim("test/examples/180-numbersAndBoxes/numbersAndBoxes.manim", "textWidthParam")
	public var textWidthParam;

	@:manim("test/examples/180-numbersAndBoxes/numbersAndBoxes.manim", "richWidthParam")
	public var richWidthParam;

	@:manim("test/examples/180-numbersAndBoxes/numbersAndBoxes.manim", "textFitParam")
	public var textFitParam;

	@:data("test/examples/180-numbersAndBoxes/numbersAndBoxes.manim", "colours")
	public var coloursData;

	@:manim("test/examples/150-codegenLayoutParamPts/layoutParamPts.manim", "layoutParam")
	public var layoutParam;

	@:manim("test/examples/151-codegenForwardConcat/forwardConcat.manim", "concatHost")
	public var concatHost;

	@:manim("test/examples/156-staticRefIncremental/staticRefIncremental.manim", "sriLiteral")
	public var sriLiteral;

	@:manim("test/examples/156-staticRefIncremental/staticRefIncremental.manim", "sriRenamed")
	public var sriRenamed;

	@:manim("test/examples/156-staticRefIncremental/staticRefIncremental.manim", "sriNested")
	public var sriNested;

	@:manim("test/examples/156-staticRefIncremental/staticRefIncremental.manim", "sriDefer")
	public var sriDefer;

	@:manim("test/examples/156-staticRefIncremental/staticRefIncremental.manim", "sriRepeat")
	public var sriRepeat;

	@:manim("test/examples/156-staticRefIncremental/staticRefIncremental.manim", "sriByName")
	public var sriByName;

	@:manim("test/examples/156-staticRefIncremental/staticRefIncremental.manim", "sriDemo")
	public var sriDemo;

	@:manim("test/examples/156-staticRefIncremental/staticRefIncremental.manim", "sriWithKids")
	public var sriWithKids;

	@:manim("test/examples/156-staticRefIncremental/staticRefIncremental.manim", "sriExternal")
	public var sriExternal;

	@:manim("test/examples/156-staticRefIncremental/staticRefIncremental.manim", "sriSameName")
	public var sriSameName;

	@:manim("test/examples/156-staticRefIncremental/staticRefIncremental.manim", "sriArgTypes")
	public var sriArgTypes;

	@:manim("test/examples/157-ninePatchModes/ninePatchModes.manim", "ninePatchModes")
	public var ninePatchModes;

	@:manim("test/examples/157-ninePatchModes/ninePatchModes.manim", "npStyled")
	public var npStyled;

	@:manim("test/examples/157-ninePatchModes/ninePatchModes.manim", "npFrame")
	public var npFrame;

	@:manim("test/examples/157-ninePatchModes/ninePatchModes.manim", "npAnim")
	public var npAnim;

	@:manim("test/examples/157-ninePatchModes/ninePatchModes.manim", "npSettings")
	public var npSettings;

	@:manim("test/examples/157-ninePatchModes/ninePatchModes.manim", "npFlowBg")
	public var npFlowBg;

	@:manim("test/examples/156-staticRefIncremental/staticRefIncremental.manim", "sriKidsAt")
	public var sriKidsAt;

	@:manim("test/examples/156-staticRefIncremental/staticRefIncremental.manim", "sriFixedOnly")
	public var sriFixedOnly;

	@:manim("test/examples/159-liveProgrammable/liveProgrammable.manim", "liveProgrammable")
	public var liveProgrammable;

	@:manim("test/examples/160-hexOffsetParity/hexOffsetParity.manim", "hexOffsetParity")
	public var hexOffsetParity;

	@:manim("test/examples/161-codegenSwitchFinalRefs/switchFinalRefs.manim", "swInRepeat")
	public var swInRepeat;

	@:manim("test/examples/161-codegenSwitchFinalRefs/switchFinalRefs.manim", "swInRepeatLoopVar")
	public var swInRepeatLoopVar;

	@:manim("test/examples/161-codegenSwitchFinalRefs/switchFinalRefs.manim", "swFinal")
	public var swFinal;

	@:manim("test/examples/161-codegenSwitchFinalRefs/switchFinalRefs.manim", "particlesFinal")
	public var particlesFinal;

	@:manim("test/examples/161-codegenSwitchFinalRefs/switchFinalRefs.manim", "tileGroupFinal")
	public var tileGroupFinal;

	@:manim("test/examples/161-codegenSwitchFinalRefs/switchFinalRefs.manim", "swapFail")
	public var swapFail;

	@:manim("test/examples/161-codegenSwitchFinalRefs/switchFinalRefs.manim", "fadeOutUnrelated")
	public var fadeOutUnrelated;

	@:manim("test/examples/161-codegenSwitchFinalRefs/switchFinalRefs.manim", "batchCheckedAfterStatus")
	public var batchCheckedAfterStatus;

	@:manim("test/examples/162-incrementalReview/incrementalReview.manim", "irShowSlide")
	public var irShowSlide;

	@:manim("test/examples/162-incrementalReview/incrementalReview.manim", "irApplyAlpha")
	public var irApplyAlpha;

	@:manim("test/examples/162-incrementalReview/incrementalReview.manim", "irRootPos")
	public var irRootPos;

	@:manim("test/examples/162-incrementalReview/incrementalReview.manim", "irCondValueTrans")
	public var irCondValueTrans;

	@:manim("test/examples/162-incrementalReview/incrementalReview.manim", "irSwitchElse")
	public var irSwitchElse;

	@:manim("test/examples/163-refsSlotsReview/refsSlotsReview.manim", "rsGatedRow")
	public var rsGatedRow;

	@:manim("test/examples/163-refsSlotsReview/refsSlotsReview.manim", "rsMenuHost")
	public var rsMenuHost;

	@:manim("test/examples/163-refsSlotsReview/refsSlotsReview.manim", "rsTop")
	public var rsTop;

	@:manim("test/examples/163-refsSlotsReview/refsSlotsReview.manim", "rsHolder")
	public var rsHolder;

	@:manim("test/examples/163-refsSlotsReview/refsSlotsReview.manim", "rsDynHolder")
	public var rsDynHolder;

	@:manim("test/examples/163-refsSlotsReview/refsSlotsReview.manim", "rsTree")
	public var rsTree;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpLayoutIdx")
	public var cpLayoutIdx;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpLayoutIdxOffset")
	public var cpLayoutIdxOffset;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpFinalLive")
	public var cpFinalLive;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpFinalFwd")
	public var cpFinalFwd;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpFinalCount")
	public var cpFinalCount;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpFinalId")
	public var cpFinalId;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpChainFinal")
	public var cpChainFinal;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpChainSwitch")
	public var cpChainSwitch;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpChainApply")
	public var cpChainApply;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpBitInt")
	public var cpBitInt;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpBitLoop")
	public var cpBitLoop;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpFlagsCmp")
	public var cpFlagsCmp;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpSwitchRef")
	public var cpSwitchRef;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpSwapRetry")
	public var cpSwapRetry;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpTgRepeat")
	public var cpTgRepeat;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpParticlesRepeat")
	public var cpParticlesRepeat;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpFinalInParamRepeat")
	public var cpFinalInParamRepeat;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpFwdTwice")
	public var cpFwdTwice;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpApplyValueGate")
	public var cpApplyValueGate;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpApplyValueUncond")
	public var cpApplyValueUncond;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpSwitchArmFinal")
	public var cpSwitchArmFinal;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpFlowRepeatConst")
	public var cpFlowRepeatConst;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpFlowRepeatCount")
	public var cpFlowRepeatCount;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpFlowRepeatBoth")
	public var cpFlowRepeatBoth;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpFlowRepeatProps")
	public var cpFlowRepeatProps;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpLayoutHidden")
	public var cpLayoutHidden;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpLayoutHiddenNested")
	public var cpLayoutHiddenNested;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpLayoutHiddenBySameParam")
	public var cpLayoutHiddenBySameParam;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpSwapHidden")
	public var cpSwapHidden;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpFlowNested")
	public var cpFlowNested;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpArmFollows")
	public var cpArmFollows;
	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpArmDependencies")
	public var cpArmDependencies;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpLazyArm")
	public var cpLazyArm;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpExtraPoint")
	public var cpExtraPoint;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpExtraPointNested")
	public var cpExtraPointNested;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpExtraPointFlat")
	public var cpExtraPointFlat;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpExtraPointState")
	public var cpExtraPointState;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpExtraPointMoved")
	public var cpExtraPointMoved;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpExtraPointChain")
	public var cpExtraPointChain;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpAutotileIdx")
	public var cpAutotileIdx;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpFinalRefTarget")
	public var cpFinalRefTarget;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpFinalRefNested")
	public var cpFinalRefNested;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpConstExprRef")
	public var cpConstExprRef;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpLoopFinalRef")
	public var cpLoopFinalRef;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpLoopNamedRef")
	public var cpLoopNamedRef;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpStepRepeats")
	public var cpStepRepeats;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpNestedStepRepeats")
	public var cpNestedStepRepeats;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpAnimFile")
	public var cpAnimFile;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpEllipse")
	public var cpEllipse;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpStringArith")
	public var cpStringArith;

	@:manim("test/examples/152-codegenCompileErrors/cg-string-arith.manim", "stringArith")
	public var stringArith;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpArrayRepeat")
	public var cpArrayRepeat;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpRepeatBodyText")
	public var cpRepeatBodyText;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpRepeatBodyTile")
	public var cpRepeatBodyTile;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpRepeatGate")
	public var cpRepeatGate;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpRepeat2dGate")
	public var cpRepeat2dGate;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpAlignedInStep")
	public var cpAlignedInStep;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpTilesBody")
	public var cpTilesBody;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpIntFwd")
	public var cpIntFwd;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpBindHost")
	public var cpBindHost;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpBitmapChildren")
	public var cpBitmapChildren;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpSlotLeak")
	public var cpSlotLeak;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpEqArith")
	public var cpEqArith;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpFwdKeep")
	public var cpFwdKeep;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpSpacerShow")
	public var cpSpacerShow;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpAutoFitText")
	public var cpAutoFitText;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpAutoFitRich")
	public var cpAutoFitRich;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpAutoFitGrid")
	public var cpAutoFitGrid;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpAutoFitScaled")
	public var cpAutoFitScaled;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpDashedNames")
	public var cpDashedNames;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpPixelsPos")
	public var cpPixelsPos;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpPixelsScaled")
	public var cpPixelsScaled;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpSlotRebuild")
	public var cpSlotRebuild;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpArmRef")
	public var cpArmRef;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpTweenHost")
	public var cpTweenHost;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpTweenLate")
	public var cpTweenLate;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpBoolEq")
	public var cpBoolEq;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpTweenSlotRef")
	public var cpTweenSlotRef;

	@:manim("test/examples/164-codegenParityReview/codegenParityReview.manim", "cpBoolWordText")
	public var cpBoolWordText;

	@:manim("test/examples/163-refsSlotsReview/refsSlotsReview.manim", "rsExclRef")
	public var rsExclRef;

	@:manim("test/examples/163-refsSlotsReview/refsSlotsReview.manim", "rsExclSlot")
	public var rsExclSlot;

	@:manim("test/examples/163-refsSlotsReview/refsSlotsReview.manim", "rsExclIndexedSlot")
	public var rsExclIndexedSlot;

	@:manim("test/examples/163-refsSlotsReview/refsSlotsReview.manim", "rsExclTemplate")
	public var rsExclTemplate;

	@:manim("test/examples/163-refsSlotsReview/refsSlotsReview.manim", "rsExclByValue")
	public var rsExclByValue;

	@:manim("test/examples/165-tilemapFill/tilemapFill.manim", "fillHere")
	public var fillHere;

	@:manim("test/examples/165-tilemapFill/tilemapFill.manim", "fillImported")
	public var fillImported;

	@:manim("test/examples/165-tilemapFill/tilemapFill.manim", "fillFinal")
	public var fillFinal;

	@:manim("test/examples/166-shaders/shaders.manim", "shaderInPlace")
	public var shaderInPlace;

	@:manim("test/examples/166-shaders/shaders.manim", "shaders")
	public var shaders;

	@:manim("test/examples/166-shaders/shaders.manim", "shaderPalette")
	public var shaderPalette;

	@:manim("test/examples/166-shaders/shaders.manim", "shaderApply")
	public var shaderApply;

	@:manim("test/examples/166-shaders/shaders.manim", "shaderGroundRepeat")
	public var shaderGroundRepeat;

	@:manim("test/examples/166-shaders/shaders.manim", "shaderSwitch")
	public var shaderSwitch;

	@:manim("test/examples/167-exportDocs/exportDocs.manim", "exportDocs")
	public var exportDocs;

	@:manim("test/examples/167-exportDocs/exportDocsPack.manim", "knight")
	public var exportDocsKnight;

	@:manim("test/examples/173-indexExpression/indexExpression.manim", "ixGrid")
	public var ixGrid;

	@:manim("test/examples/173-indexExpression/indexExpression.manim", "ixNames")
	public var ixNames;

	@:manim("test/examples/173-indexExpression/indexExpression.manim", "ixArms")
	public var ixArms;

	@:manim("test/examples/173-indexExpression/indexExpression.manim", "ixParamGrid")
	public var ixParamGrid;

	@:manim("test/examples/174-stateAnimFrame/stateAnimFrame.manim", "stateAnimFrame")
	public var stateAnimFrame;

	@:manim("test/examples/174-stateAnimFrame/stateAnimFrame.manim", "stateAnimFrameParams")
	public var stateAnimFrameParams;

	@:manim("test/examples/174-stateAnimFrame/stateAnimFrame.manim", "stateAnimProgressParams")
	public var stateAnimProgressParams;

	@:manim("test/examples/175-stateAnimHide/stateAnimHide.manim", "stateAnimHide")
	public var stateAnimHide;

	@:manim("test/examples/175-stateAnimHide/stateAnimHide.manim", "stateAnimHideRefs")
	public var stateAnimHideRefs;

	@:manim("test/examples/175-stateAnimHide/stateAnimHide.manim", "stateAnimHideArms")
	public var stateAnimHideArms;

	@:manim("test/examples/175-stateAnimHide/stateAnimHide.manim", "stateAnimHideBad")
	public var stateAnimHideBad;

	@:manim("test/examples/176-stateAnimConstructName/stateAnimConstructName.manim", "stateAnimConstructName")
	public var stateAnimConstructName;

	@:manim("test/examples/179-fontCapMetrics/fontCapMetrics.manim", "fontCaps")
	public var fontCaps;

	@:manim("test/examples/179-fontCapMetrics/fontCapMetrics.manim", "fontInk")
	public var fontInk;

	@:manim("test/examples/182-atlasOriginFrame/atlasOriginFrame.manim", "originByName")
	public var atlasOriginByName;

	@:manim("test/examples/182-atlasOriginFrame/atlasOriginFrame.manim", "originAligned")
	public var atlasOriginAligned;

	@:manim("test/examples/182-atlasOriginFrame/atlasOriginFrame.manim", "originIndexed")
	public var atlasOriginIndexed;

	@:manim("test/examples/182-atlasOriginFrame/atlasOriginFrame.manim", "originFlow")
	public var atlasOriginFlow;

	@:manim("test/examples/183-smoothSampling/smoothSampling.manim", "smoothElements")
	public var smoothElements;

	@:manim("test/examples/183-smoothSampling/smoothSampling.manim", "smoothAtlas")
	public var smoothAtlas;

	@:manim("test/examples/183-smoothSampling/smoothSampling.manim", "smoothRepeat")
	public var smoothRepeat;

	@:manim("test/examples/185-reviewP1Codegen/reviewP1Codegen.manim", "rpTileName")
	public var rpTileName;

	@:manim("test/examples/185-reviewP1Codegen/reviewP1Codegen.manim", "rpPixelsRect")
	public var rpPixelsRect;

	@:manim("test/examples/185-reviewP1Codegen/reviewP1Codegen.manim", "rpIndices")
	public var rpIndices;

	@:manim("test/examples/185-reviewP1Codegen/reviewP1Codegen.manim", "rpTilesVars")
	public var rpTilesVars;

	@:manim("test/examples/185-reviewP1Codegen/reviewP1Codegen.manim", "rpContract")
	public var rpContract;

	@:manim("test/examples/185-reviewP1Codegen/reviewP1Codegen.manim", "rpTextNumbers")
	public var rpTextNumbers;

	@:manim("test/examples/185-reviewP1Codegen/reviewP1Codegen.manim", "rpTextPlusNumber")
	public var rpTextPlusNumber;

	@:manim("test/examples/185-reviewP1Codegen/reviewP1Codegen.manim", "rpRichParam")
	public var rpRichParam;

	@:manim("test/examples/185-reviewP1Codegen/reviewP1Codegen.manim", "rpIntParam")
	public var rpIntParam;

	@:manim("test/examples/185-reviewP1Codegen/reviewP1Codegen.manim", "rpFloatParam")
	public var rpFloatParam;

	@:manim("test/examples/185-reviewP1Codegen/reviewP1Codegen.manim", "rpHexChainAxis")
	public var rpHexChainAxis;

	// A 3D scene: a screen that holds a view3d, and the 3D blocks as typed classes (Scene3DCodegenTest)
	@:manim("test/examples/218-scene3d/scene3d.manim", "scenePage")
	public var scenePage;

	@:manim("test/examples/218-scene3d/scene3d.manim", "crate")
	public var sceneCrate;

	@:manim("test/examples/218-scene3d/scene3d.manim", "dusk")
	public var sceneLook;

	@:manim("test/examples/218-scene3d/scene3d.manim", "shot")
	public var sceneCamera;

	@:manim("test/examples/218-scene3d/scene3d.manim", "menu")
	public var sceneMenu;

	@:manim("test/examples/218-scene3d/scene3d.manim", "puff")
	public var scenePuff;

	// 3D views in a repeat, of a fixed length and of one a parameter gives (Scene3DCodegenTest)
	@:manim("test/examples/218-scene3d/scene3d.manim", "sceneRow")
	public var sceneRow;

	@:manim("test/examples/218-scene3d/scene3d.manim", "sceneRowOf")
	public var sceneRowOf;

	// A view whose scene's things take the pointer (Scene3DCodegenTest)
	@:manim("test/examples/218-scene3d/scene3d.manim", "pickPage")
	public var pickPage;

	@:manim("test/examples/218-scene3d/scene3d.manim", "pickByRef")
	public var pickByRef;

	@:manim("test/examples/218-scene3d/scene3d.manim", "pickByArm")
	public var pickByArm;

	@:manim("test/examples/218-scene3d/scene3d.manim", "pickByRepeat")
	public var pickByRepeat;

	// One 3D thing at a size in pixels, in a generated screen (Scene3DCodegenTest)
	@:manim("test/examples/218-scene3d/scene3d.manim", "modelPage")
	public var modelPage;

	// A shape sized by parameters, in a page that gives them, and a thing of an import (Scene3DCodegenTest)
	@:manim("test/examples/218-scene3d/scene3d.manim", "plank")
	public var scenePlank;

	@:manim("test/examples/218-scene3d/scene3d.manim", "plankPage")
	public var plankPage;

	// Things of an import, in a scene and on a thing's point (Scene3DCodegenTest)
	@:manim("test/examples/218-scene3d/scene3d.manim", "carrier")
	public var sceneCarrier;

	@:manim("test/examples/218-scene3d/scene3d.manim", "post")
	public var scenePost;
}
