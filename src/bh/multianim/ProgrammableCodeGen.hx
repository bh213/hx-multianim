package bh.multianim;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import bh.multianim.MultiAnimParser;
import bh.multianim.MultiAnimParser.MultiAnimResult;
import bh.multianim.MultiAnimParser.StateAnimConstruct;
import bh.multianim.MultiAnimParser.AnimatedPathDef;
import bh.multianim.MultiAnimParser.AnimatedPathModeType;
import bh.multianim.MultiAnimParser.ParsedPaths;
import bh.multianim.MultiAnimParser.PathCoordinateMode;
import bh.multianim.MultiAnimParser.SmoothingType;
import bh.multianim.MultiAnimParser.EasingType;
import bh.multianim.MultiAnimParser.TransitionType;
import bh.multianim.MultiAnimParser.TransitionDirection;
import bh.multianim.MultiAnimParser.ReferenceableValue;
import bh.multianim.MultiAnimParser.SettingValueType;
import bh.multianim.MultiAnimParser.CurveDef;
import bh.multianim.MultiAnimParser.CurveOperation;
import bh.multianim.MultiAnimParser.CurveSegmentDef;
import bh.multianim.MultiAnimParser.CurvesDef;
import bh.multianim.MultiAnimParser.PathsDef;
import bh.multianim.MultiAnimParser.DataDef;
import bh.multianim.MultiAnimParser.DataEnumDef;
import bh.multianim.MultiAnimParser.DataValue;
import bh.multianim.MultiAnimParser.DataValueType;
import bh.multianim.MultiAnimParser.DataRecordDef;
import bh.multianim.MultiAnimParser.DataFieldDef;
import bh.multianim.data.DataSchema;
import bh.multianim.MultiAnimParser.SwitchArm;
import bh.multianim.CoordinateSystems;
import bh.multianim.MacroCompatTypes.MacroFlowLayout;
import bh.multianim.MacroCompatTypes.MacroFlowOverflow;
import bh.multianim.MacroCompatTypes.MacroFlowAlign;
import bh.multianim.MacroCompatTypes.MacroBlendMode;
import bh.multianim.layouts.LayoutTypes.LayoutContent;
import bh.multianim.layouts.LayoutTypes.Layout;

using StringTools;

private enum MacroSlotKey {
	Named(name:String);
	Indexed(name:String, index:Int);
	Indexed2D(name:String, indexX:Int, indexY:Int);
}

/** A conditional element the visibility pass shows and hides. `deferred`: the method that builds it
 *  on its first show (`_mk_<field>`), when its arm was hidden at create — its field is null until then. */
private typedef VisibilityEntry = {
	fieldName:String,
	condition:Expr,
	paramRefs:Array<String>,
	sentinelField:String,
	parentField:String,
	layer:Int,
	restoreFlowPropsExpr:Null<Expr>,
	?spliceMarker:Bool,
	?deferred:String,
}

/**
 * Compile-time macro that generates typed factory + instance classes for programmable UI components from .manim definitions.
 *
 * Usage:
 *   @:build(bh.multianim.ProgrammableCodeGen.buildAll())
 *   class MyScreen extends ProgrammableBuilder {
 *       @:manim("path/to/file.manim", "buttonName") public var button;
 *   }
 *
 *   var screen = new MyScreen(resourceLoader);
 *   var btn = screen.button.create(status, text);  // returns new instance (h2d.Object)
 *   scene.addChild(btn);                           // instance IS the h2d.Object
 *   btn.setStatus(MyScreen_Button.Hover);
 *
 * For each @:manim field, two classes are generated:
 *   - Factory (e.g. MyScreen_Button) extends ProgrammableBuilder:
 *     - `create(typedParams...)` — creates a new instance with the given params
 *     - Static enum constants (e.g. Hover = 0, Pressed = 1)
 *   - Instance (e.g. MyScreen_ButtonInstance) extends h2d.Object:
 *     - `setXxx(v)` — typed setter per parameter (updates visibility + expressions)
 *     - `get_xxx()` — accessors for named elements
 * The parent class gets a constructor that initializes all factory fields.
 */
class ProgrammableCodeGen {
	static var elementCounter:Int = 0;
	static var expressionUpdates:Array<{fieldName:String, updateExpr:Expr, paramRefs:Array<String>}> = [];
	static var visibilityEntries:Array<VisibilityEntry> = [];
	// The instance constructor's expressions: an element built there (not in a @switch arm's or a
	// runtime loop's code) may be deferred to its first show
	static var rootCtorExprs:Null<Array<Expr>> = null;
	// Fields of the flows built so far: a conditional or param-dependent repeat in one is spliced
	// into it (FlowSpliceMarker), as by the builder
	static var flowFieldNames:Map<String, Bool> = new Map();
	static var namedElements:Map<String, Array<String>> = [];
	// Each `ext` or stateanim named in the programmable to the params that decide what is read of it
	// (collectExtFeeds, from the parse before anything is generated): what reads it ($hero.out(…), $hero.point(…),
	// $player.extraPoint(…)) is updated on them (collectParamRefsImpl), after the element's own updates
	static var extFeeds:Map<String, Array<String>> = new Map();
	// Each `ext` named in the programmable to its point's handle type (null: Dynamic), for getExt and the typed
	// getter: every one, also those the builder builds at run time (a @switch arm's, a runtime repeat's)
	static var extNames:Map<String, Null<String>> = new Map();
	// Those named `#name[$i]`
	static var extIndexed:Map<String, Bool> = new Map();
	// Those with an element generated here (a field): the others are found among what the builder built (extHostBody)
	static var extStatic:Map<String, Bool> = new Map();
	// The fields of the programmable's `view3d(…)` elements (getView3D is generated when it has any)
	static var view3DFields:Array<String> = [];
	// The fields of the programmable's `model3d(…)` elements (getModel3D is generated when it has any)
	static var model3DFields:Array<String> = [];
	// An expression reads an ext the builder builds at run time: such updates run again after the visibility pass,
	// which builds a @switch arm again or sets its inputs in place
	static var lateExtUsed:Bool = false;
	// Those with an element the builder builds at run time (a @switch arm's, a runtime repeat's), beside any
	// generated here: read through what is built now, after the visibility pass too
	static var extLate:Map<String, Bool> = new Map();
	// Each to its point's name (its outputs' types)
	static var extPoints:Map<String, String> = new Map();
	// An expression reads the extra point of a stateanim in an `@()` arm (extraPointOfExpr): such updates run again
	// after the visibility pass, which makes the element of an arm hidden so far
	static var extraPointLateUsed:Bool = false;
	// Each element's field to the field it is placed in (the visibility conditions an ext sits under)
	static var fieldParents:Map<String, String> = new Map();
	// node: the site — an index may recur in mutually exclusive arms (get_name answers with the shown one)
	static var indexedNamedElements:Map<String, Array<{index:Int, fieldName:String, node:Node}>> = new Map();
	static var indexed2DNamedElements:Map<String, Array<{indexX:Int, indexY:Int, fieldName:String, node:Node}>> = new Map();
	// handleField: the SlotHandle field of this site — slotHandleFieldName(key), or with an `_alt<n>`
	// suffix for a key that recurs in mutually exclusive arms (getSlot answers with the shown one)
	static var slotEntries:Array<{key:MacroSlotKey, fieldName:String, hasParams:Bool, loopVars:Map<String, Int>, handleField:String, node:Node}> = [];
	static var switchUpdateEntries:Array<{paramName:String, paramRefs:Array<String>, updateExpr:Expr}> = [];
	// Sink fields allocated for each @switch, used for runtime lookup of names/slots declared inside arms
	static var switchSinkFields:Array<String> = [];
	// Sink fields allocated for each param-dependent repeat, used for runtime lookup of names/slots/
	// dynamicRefs whose bodies are rebuilt at runtime (mirrors switchSinkFields for the repeat path)
	static var repeatSinkFields:Array<String> = [];
	// Field name of the sink for the param-dependent repeat currently being emitted. Read by
	// generateRuntimeChildExprs's builder-forwarding path so the forwarded build registers into it.
	static var currentRepeatSinkField:Null<String> = null;
	// dynamicRef lookup key -> result field + collision bookkeeping. `explicit` marks a #name key
	// (a second explicit site on the same key is a compile error, mirroring the builder's
	// build-time throw); `count` > 1 marks unnamed sites colliding on the key — the generated
	// getDynamicRef throws at lookup, mirroring BuilderResult.getDynamicRef (MultiAnimBuilder.hx).
	// alternatives: the result fields of one explicit #name shared by sites in mutually exclusive
	// arms (sites: their nodes) — getDynamicRef answers with the shown one
	static var dynamicRefFields:Map<String, {resultField:String, explicit:Bool, count:Int, alternatives:Array<String>, sites:Array<Node>}> = new Map();
	// Dynamic-name dynamicRef sites (template named by a $param). explicitName is the stable
	// #name lookup key when present — matching the builder's resolveDynamicRefKey, where the
	// explicit name wins over the live template name and survives template swaps. One #name may be
	// shared by sites in mutually exclusive arms (node: the site), as for literal targets.
	static var dynamicNameRefFields:Array<{fieldName:String, explicitName:Null<String>, node:Node}> = [];
	static var literalDynamicRefSiteFields:Array<String> = []; // fieldNames of literal-name dynamicRefs with forwarded $param values
	static var staticRefRebuildFields:Array<String> = []; // fieldNames of staticRefs rebuilt when a $param they use changes
	static var dynamicRefSentFields:Array<String> = []; // fieldNames of dynamicRefs whose forwarded arguments are kept as last sent
	// Indexed #name[$i] dynamicRefs in a static-unrolled repeat. Map key "base idx" -> the per-site
	// result field ("_dynref_lit_<fieldName>"), so each iteration is addressable as getDynamicRef("base idx"),
	// matching the builder's resolveDynamicRefKey (MultiAnimBuilder.hx). The shared _comp_<prog> field is
	// last-writer-wins and cannot distinguish iterations.
	static var indexedDynamicRefFields:Map<String, String> = new Map();
	// The site each indexedDynamicRefFields key was generated at: a key generated again in an arm
	// exclusive with it moves to dynamicRefFields as one #name of exclusive arms (the shown site answers)
	static var indexedDynamicRefSites:Map<String, Node> = new Map();
	static var hexLayoutFieldMap:Map<String, String> = new Map(); // layout key → field name
	static var hexLayoutFieldCount:Int = 0;
	static var needsLayoutAlign:Bool = false;

	static var hasBuilderParameterPlaceholders:Bool = false;

	// Param names with refs in incremental-unsupported slots (interactive id/metadata,
	// stateanim selectors, stateanim_construct animName/fps). Mirrors the builder's
	// IncrementalUpdateContext.untrackedParams. Keyed by param name, values are reasons.
	// Populated during generateCreateExpr; consumed by setter + setParameter emission to
	// throw instead of silently dropping the incremental update.
	static var untrackedParamRefs:Map<String, Array<String>> = new Map();

	static var paramDefs:ParametersDefinitions;
	static var paramNames:Array<String> = [];

	// Maps param name -> generated enum abstract type path (for enum/bool params)
	static var paramEnumTypes:Map<String, {typePath:String, typeName:String}> = new Map();

	// Loop variable substitutions: during repeat unrolling, maps loop var name -> current iteration value
	static var loopVarSubstitutions:Map<String, Int> = new Map();

	// Runtime loop variable mappings: maps manim var name -> runtime Haxe identifier name (for runtime iterators)
	static var runtimeLoopVars:Map<String, String> = new Map();

	// The runtime loop variables that hold text: an array iterator's value (`array($v, $items)`),
	// a String at run time where every other loop variable is a number
	static var textLoopVars:Map<String, Bool> = new Map();

	// The runtime loop variables that hold a tile: a `tiles()`/`stateanim()` iterator's picture
	// (`$t` in `bitmap($t)`, `center($t)`, or handed to the builder for a named element)
	static var runtimeTileVars:Map<String, Bool> = new Map();

	// A repeat unrolled with step offsets puts its items straight into its container, each moved by
	// its iteration's offset (builder parity: no container per iteration): the container, and the
	// offset of the iteration being made, which every element made into it adds to its position
	static var iterationOffsetParent:Null<String> = null;
	static var iterationOffsetX:Float = 0;
	static var iterationOffsetY:Float = 0;

	// @final variable expressions: maps name -> expression for inline expansion in rvToExpr
	static var finalVarExprs:Map<String, ReferenceableValue> = new Map();

	// Repeat rebuild entries: for param-dependent repeats that need runtime rebuild when count changes
	static var repeatRebuildEntries:Array<{callExpr:Expr}> = [];

	// True when any repeat rebuild entry's force flag references _changedParam
	// (body conditional gates) — _applyVisibility must then take the arg.
	static var repeatForceUsesChangedParam:Bool = false;

	// Conditional APPLY entries: tracks condition + apply/revert expressions for _applyVisibility()
	// valueRefs: params the apply's own values use (`apply { alpha: $a }`), which re-apply it
	static var applyEntries:Array<{condition:Expr, applyExprs:Array<Expr>, revertExprs:Array<Expr>, valueRefs:Array<String>}> = [];

	// True when an apply entry's own values use a param: _applyVisibility then takes the changed
	// param, to reconcile on a change of one of those and on no other.
	static var applyValueDependent:Bool = false;

	// All parsed nodes from the .manim file (for looking up layouts etc.)
	static var allParsedNodes:Map<String, Node> = new Map();

	// The local class info for generating return types
	static var localClassPack:Array<String> = [];
	static var localClassName:String = ""; // factory class name
	static var instanceClassName:String = ""; // instance class name (returned by create())

	// Current manim path being processed (set per-field in buildAll, used by generateFields)
	static var currentManimPath:String = "";

	// Current programmable name being processed (set per-field in buildAll)
	static var currentProgrammableName:String = "";
	/** The programmable being generated is a root `programmable tilegroup(…)`: its content is baked
	 *  by the builder into one TileGroup (`ProgrammableBuilder.buildTileGroupRoot`), as `startBuild` does. */
	static var currentIsTileGroup:Bool = false;

	// Current node being processed (for resolving grid coordinate system in rvToExpr)
	static var currentProcessingNode:Node = null;

	// Counter for tileGroup elements within a programmable (for multi-tilegroup support)
	static var tileGroupCounter:Int = 0;

	// Counter for particles elements within a programmable (for multi-particles support)
	static var particlesCounter:Int = 0;

	// Counter for sentinel objects (position anchors for conditional elements)
	static var sentinelCounter:Int = 0;
	static var switchCounter:Int = 0;

	// Cache parsed results to avoid re-running subprocess for same file
	static var parsedCache:Map<String, Map<String, Node>> = new Map();

	// Type deduplication cache: signature → fully qualified type name (for mergeTypes)
	static var mergedTypeCache:Map<String, {pack:Array<String>, name:String}> = new Map();

	// The ids classes of keyed data records made so far: type path → constant name → id
	static var dataIdsCache:Map<String, Map<String, String>> = new Map();

	// Track generated style/image setters to avoid duplicates across text elements
	static var generatedStyleSetters:Map<String, Bool> = new Map();
	static var generatedImageSetters:Map<String, Bool> = new Map();

	// Transition declarations from the current programmable's transition{} block
	static var currentTransitions:Null<Map<String, TransitionType>> = null;

	static function resetState():Void {
		elementCounter = 0;
		expressionUpdates = [];
		visibilityEntries = [];
		flowFieldNames = new Map();
		switchUpdateEntries = [];
		switchSinkFields = [];
		repeatSinkFields = [];
		currentRepeatSinkField = null;
		namedElements = [];
		extFeeds = new Map();
		extNames = new Map();
		extIndexed = new Map();
		extStatic = new Map();
		view3DFields = [];
		model3DFields = [];
		lateExtUsed = false;
		extLate = new Map();
		extPoints = new Map();
		extraPointLateUsed = false;
		fieldParents = new Map();
		indexedNamedElements = new Map();
		indexed2DNamedElements = new Map();
		slotEntries = [];
		dynamicRefFields = new Map();
		dynamicNameRefFields = [];
		literalDynamicRefSiteFields = [];
		staticRefRebuildFields = [];
		dynamicRefSentFields = [];
		indexedDynamicRefFields = new Map();
		indexedDynamicRefSites = new Map();
		hasBuilderParameterPlaceholders = false;
		untrackedParamRefs = new Map();
		paramDefs = new Map();
		paramNames = [];
		paramEnumTypes = new Map();
		loopVarSubstitutions = new Map();
		runtimeLoopVars = new Map();
		textLoopVars = new Map();
		runtimeTileVars = new Map();
		iterationOffsetParent = null;
		iterationOffsetX = 0;
		iterationOffsetY = 0;
		finalVarExprs = new Map();
		repeatRebuildEntries = [];
		repeatForceUsesChangedParam = false;
		applyEntries = [];
		applyValueDependent = false;
		allParsedNodes = new Map();
		currentProcessingNode = null;
		currentManimPath = "";
		currentProgrammableName = "";
		currentIsTileGroup = false;
		hexLayoutFieldMap = new Map();
		hexLayoutFieldCount = 0;
		needsLayoutAlign = false;
		tileGroupCounter = 0;
		particlesCounter = 0;
		sentinelCounter = 0;
		switchCounter = 0;
		instanceClassName = "";
		generatedStyleSetters = new Map();
		generatedImageSetters = new Map();
		currentTransitions = null;
	}

	/**
	 * Multi-programmable macro: scans user-declared fields for @:manim metadata,
	 * generates a companion class per field via Context.defineType(), and adds
	 * a constructor to the parent class that initializes all fields.
	 */
	public static function buildAll():Array<Field> {
		final pos = Context.currentPos();
		final localClass = Context.getLocalClass();
		if (localClass == null) {
			Context.fatalError('ProgrammableCodeGen.buildAll(): cannot get local class', pos);
			return null;
		}

		final parentPack = localClass.get().pack;
		final parentName = localClass.get().name;
		final parentModule = localClass.get().module;

		final fields = Context.getBuildFields();
		final newFields:Array<Field> = [];
		final ctorInitExprs:Array<Expr> = [];

		for (field in fields) {
			if (field.meta == null) continue;
			for (meta in field.meta) {
				if (meta.name == ":manim" || meta.name == "manim") {
					if (meta.params == null || meta.params.length < 2) {
						Context.fatalError('ProgrammableCodeGen.buildAll(): @:manim requires (manimPath, programmableName)', field.pos);
						continue;
					}

					// Extract string arguments from metadata
					final manimPath = extractMetaString(meta.params[0]);
					final programmableName = extractMetaString(meta.params[1]);
					if (manimPath == null || programmableName == null) {
						Context.fatalError('ProgrammableCodeGen.buildAll(): @:manim arguments must be string literals', field.pos);
						continue;
					}

					// Reset codegen state for each programmable
					resetState();
					currentManimPath = manimPath;
					currentProgrammableName = programmableName;

					// Parse the .manim file
					final nodes = parseViaSubprocess(manimPath);
					if (nodes == null) continue;
					allParsedNodes = nodes;

					final node = nodes.get(programmableName);
					if (node == null) {
						Context.fatalError('ProgrammableCodeGen.buildAll(): programmable "$programmableName" not found in "$manimPath"', field.pos);
						continue;
					}

					// Factory class name: ParentName_FieldName
					final factoryName = parentName + "_" + toPascalCase(field.name);
					final instName = factoryName + "Instance";

					// A 3D block: a typed factory and a typed thing over what the builder builds
					final block3D:Null<{word:String, runtime:String, build:String, parameters:ParametersDefinitions, order:Array<String>}> = switch (node.type) {
						case PROGRAMMABLE3D(def):
							{word: "programmable3d", runtime: "Programmable3D", build: "buildProgrammable3D", parameters: def.parameters, order: def.paramOrder};
						case BLOCK3D(B3Look, def):
							{word: "look", runtime: "Look3D", build: "buildLook3D", parameters: def.parameters, order: def.paramOrder};
						case BLOCK3D(B3Camera, def):
							{word: "camera", runtime: "CameraRig3D", build: "buildCamera3D", parameters: def.parameters, order: def.paramOrder};
						case BLOCK3D(B3Scene, def):
							{word: "scene", runtime: "Scene3D", build: "buildScene3D", parameters: def.parameters, order: def.paramOrder};
						case PARTICLES3D(_):
							{word: "particles3d", runtime: "Particles3D", build: "buildParticles3D", parameters: new Map(), order: []};
						default: null;
					};
					if (block3D != null) {
						define3DClasses(parentPack, factoryName, instName, manimPath, programmableName, block3D.word, block3D.runtime, block3D.build,
							block3D.parameters, block3D.order, field.pos);
						field.kind = FVar(TPath({pack: parentPack, name: factoryName}), null);
						final made:Expr = {expr: ENew({pack: parentPack, name: factoryName}, [macro this.resourceLoader]), pos: pos};
						final target = macro $p{["this", field.name]};
						ctorInitExprs.push(macro $target = $made);
						continue;
					}

					switch (node.type) {
						case PROGRAMMABLE(isTileGroup, parameters, paramOrder):
							currentIsTileGroup = isTileGroup;
							paramDefs = parameters;
							for (name in paramOrder)
								paramNames.push(name);
						default:
							Context.fatalError('ProgrammableCodeGen.buildAll(): "$programmableName" is not a programmable'
								+ ' (nor a programmable3d, a look, a camera, a scene or a particles3d)', field.pos);
							continue;
					}

					// Set class info for generateFields to use
					localClassPack = parentPack;
					localClassName = factoryName;
					instanceClassName = instName;

					classifyParamTypes();

					// Store transition declarations for codegen
					currentTransitions = node.transitions;

					// Generate fields for both factory and instance classes
					final result = generateFields(node);

					// Define the instance type (extends h2d.Object — IS the root).
					// Implements LiveProgrammable (which extends UIInteractiveSource) so that
					// screen.addInteractives(instance) works and a tool — the DevBridge, a studio —
					// sees the instance's names, slots, refs and parameter values the way it sees
					// a BuilderResult's, symmetric with the runtime builder path.
					checkParameterNamesFit(paramNames, result.instanceFields,
						needsLayoutAlign ? "bh.multianim.LayoutAlignRoot" : "h2d.Object", pos);
					final instTd:TypeDefinition = {
						pack: parentPack,
						name: instName,
						pos: pos,
						kind: TDClass(
							needsLayoutAlign
								? {pack: ["bh", "multianim"], name: "LayoutAlignRoot"}
								: {pack: ["h2d"], name: "Object"},
							[{pack: ["bh", "multianim"], name: "LiveProgrammable"}], false, false, false
						),
						fields: result.instanceFields,
						meta: [{name: ":allow", params: [macro bh.multianim.ProgrammableCodeGen], pos: pos}, {name: ":keep", params: null, pos: pos}],
					};
					Context.defineType(instTd);

					// Define the factory type (extends ProgrammableBuilder — has resource loading helpers)
					final factoryTd:TypeDefinition = {
						pack: parentPack,
						name: factoryName,
						pos: pos,
						kind: TDClass({pack: ["bh", "multianim"], name: "ProgrammableBuilder"}, null, false, false, false),
						fields: result.factoryFields,
						meta: [{name: ":allow", params: [macro bh.multianim.ProgrammableCodeGen], pos: pos}],
					};
					Context.defineType(factoryTd);

					// Update the field's type to the factory class
					final factoryTypePath = {pack: parentPack, name: factoryName};
					field.kind = FVar(TPath(factoryTypePath), null);

					// Track factory info for parent constructor generation
					final factoryNewExpr:Expr = {
						expr: ENew({pack: parentPack, name: factoryName}, [macro this.resourceLoader]),
						pos: pos,
					};
					final fieldRef = macro $p{["this", field.name]};
					ctorInitExprs.push(macro $fieldRef = $factoryNewExpr);

				} else if (meta.name == ":data" || meta.name == "data") {
					if (meta.params == null || meta.params.length < 2) {
						Context.fatalError('ProgrammableCodeGen.buildAll(): @:data requires (manimPath, dataName)', field.pos);
						continue;
					}

					final manimPath = extractMetaString(meta.params[0]);
					final dataName = extractMetaString(meta.params[1]);
					if (manimPath == null || dataName == null) {
						Context.fatalError('ProgrammableCodeGen.buildAll(): @:data arguments must be string literals', field.pos);
						continue;
					}

					// Optional 3rd param: typepackage (string)
					var typePack = parentPack;
					if (meta.params.length >= 3) {
						final tp = extractMetaString(meta.params[2]);
						if (tp != null) typePack = tp.length > 0 ? tp.split(".") : [];
					}

					// Optional: mergeTypes and reads flags (identifiers); reads for every @:data under -D manim_data_reads
					var mergeTypes = false;
					var reads = Context.defined("manim_data_reads");
					for (i in 2...meta.params.length) {
						switch (meta.params[i].expr) {
							case EConst(CIdent("mergeTypes")):
								mergeTypes = true;
							case EConst(CIdent("reads")):
								reads = true;
							default:
						}
					}

					// Parse the .manim file (reuses same cache as @:manim)
					final nodes = parseViaSubprocess(manimPath);
					if (nodes == null) continue;

					final node = nodes.get(dataName);
					if (node == null) {
						Context.fatalError('ProgrammableCodeGen.buildAll(): data "$dataName" not found in "$manimPath"', field.pos);
						continue;
					}

					switch (node.type) {
						case DATA(dataDef):
							final dataClassName = parentName + "_" + toPascalCase(field.name);
							final dataFields = generateDataClass(dataDef, dataName, dataClassName, typePack, mergeTypes, pos, manimPath, reads);

							// Define the data class
							final dataTd:TypeDefinition = {
								pack: parentPack,
								name: dataClassName,
								pos: pos,
								kind: TDClass(null, null, false, false, false),
								fields: dataFields,
							};
							Context.defineType(dataTd);

							// Update the field type to the data class
							field.kind = FVar(TPath({pack: parentPack, name: dataClassName}), null);

							// Add initialization to constructor
							final dataNewExpr:Expr = {
								expr: ENew({pack: parentPack, name: dataClassName}, []),
								pos: pos,
							};
							final fieldRef = macro $p{["this", field.name]};
							ctorInitExprs.push(macro $fieldRef = $dataNewExpr);

						default:
							Context.fatalError('ProgrammableCodeGen.buildAll(): "$dataName" is not a data block', field.pos);
							continue;
					}
				}
			}
		}

		// Generate parent constructor that initializes all @:manim fields
		newFields.push({
			name: "new",
			kind: FFun({
				args: [{name: "resourceLoader", type: macro :bh.base.ResourceLoader}],
				ret: null,
				expr: macro {
					super(resourceLoader);
					$b{ctorInitExprs};
				},
			}),
			access: [APublic],
			pos: pos,
		});

		return fields.concat(newFields);
	}

	/** Extract a string literal from a macro expression */
	static function extractMetaString(e:Expr):Null<String> {
		return switch (e.expr) {
			case EConst(CString(s, _)): s;
			default: null;
		};
	}

	/** Classify params and record which ones need enum constants or Bool conversion */
	/**
		`@:manim` on a 3D block (`programmable3d`, `look`, `camera`, `scene`, `particles3d`): a factory
		with a typed `create(…)` and its enums' values as constants, and what it makes typed as the
		runtime class (`Programmable3D`, …) with a typed setter for each parameter. A 3D block's lines
		are not compiled: the builder reads them, as `buildProgrammable3D` does, so a hot reload and
		every error are the runtime's. What is typed is what the game writes.
	**/
	static function define3DClasses(pack:Array<String>, factoryName:String, instName:String, manimPath:String, blockName:String, word:String,
			runtime:String, build:String, parameters:ParametersDefinitions, order:Array<String>, pos:Position):Void {
		paramDefs = parameters;
		for (name in order)
			paramNames.push(name);
		classifyParamTypes();

		final runtimePath:TypePath = {pack: ["bh", "multianim"], name: runtime};
		final runtimeType:ComplexType = TPath(runtimePath);
		final instType:ComplexType = TPath({pack: pack, name: instName});

		// a typed setter must not hide a method of the runtime class (a parameter "scale": setScale)
		final taken = new Map<String, Bool>();
		switch (Context.getType("bh.multianim." + runtime)) {
			case TInst(ref, _):
				var c:Null<haxe.macro.Type.ClassType> = ref.get();
				while (c != null) {
					for (f in c.fields.get())
						taken.set(f.name, true);
					final up = c.superClass;
					c = up != null ? up.t.get() : null;
				}
			default:
		}

		final instFields:Array<Field> = [];
		final createArgs:Array<FunctionArg> = [];
		final createBody:Array<Expr> = [
			(macro this._builder = this.resourceLoader.loadMultiAnim($v{manimPath})),
			(macro final _values = new Map<String, Dynamic>()),
		];
		for (name in getOrderedParams()) {
			final def = paramDefs.get(name);
			final type = publicParamType(name, def.type);
			final hasDefault = def.defaultValue != null;
			createArgs.push({name: name, type: type, opt: hasDefault, value: hasDefault ? publicDefaultValue(name, def) : null});
			// an enum is its value's place among the constants here, and its name to the builder
			inline function asBuilt(value:Expr):Expr {
				return switch (def.type) {
					case PPTEnum(values): macro $v{values}[$value];
					default: value;
				};
			}
			final given = macro $i{name};
			final builtValue = asBuilt(given);
			createBody.push(def.type == PPTArray ? macro if ($given != null) _values.set($v{name}, $given) : macro _values.set($v{name}, $builtValue));

			final setter = "set" + toPascalCase(name);
			if (taken.exists(setter))
				Context.fatalError('@:manim: $word "$blockName" has a parameter "$name", whose typed setter $setter would hide $runtime.$setter:'
					+ ' give the parameter another name', pos);
			instFields.push({
				name: setter,
				doc: 'Sets the block\'s parameter `$name` and reads the block again with it (`setParameter("$name", …)`).',
				access: [APublic, AInline],
				kind: FFun({args: [{name: "value", type: type}], ret: macro :Void, expr: macro this.setParameter($v{name}, ${asBuilt(macro value)})}),
				pos: pos,
			});
		}
		// what was built, as the runtime class: to hand to what takes one
		instFields.push({
			name: "built",
			doc: 'This, as the `$runtime` it is.',
			access: [APublic],
			kind: FProp("get", "never", runtimeType, null),
			pos: pos,
		});
		instFields.push({
			name: "get_built",
			access: [AInline],
			kind: FFun({args: [], ret: runtimeType, expr: macro return this}),
			pos: pos,
		});
		Context.defineType({
			pack: pack,
			name: instName,
			pos: pos,
			doc: 'The $word "$blockName" of $manimPath built: a `$runtime`, with a typed setter for each of its parameters.',
			kind: TDAbstract(runtimeType, null, [runtimeType], [runtimeType]),
			fields: instFields,
			meta: [{name: ":forward", params: [], pos: pos}],
		});

		final buildCall:Expr = {
			expr: ECall({expr: EField(macro this.getBuilder(), build), pos: pos}, word == "particles3d" ? [macro $v{blockName}] : [macro $v{blockName}, macro _values]),
			pos: pos,
		};
		createBody.push(macro return $buildCall);
		final factoryFields:Array<Field> = [];
		generateEnumConstants(factoryFields, pos);
		factoryFields.push({
			name: "create",
			doc: 'Builds the $word "$blockName" of $manimPath with these parameters.',
			access: [APublic],
			kind: FFun({args: createArgs, ret: instType, expr: macro $b{createBody}}),
			pos: pos,
		});
		Context.defineType({
			pack: pack,
			name: factoryName,
			pos: pos,
			kind: TDClass({pack: ["bh", "multianim"], name: "ProgrammableBuilder"}, null, false, false, false),
			fields: factoryFields,
			meta: [{name: ":allow", params: [macro bh.multianim.ProgrammableCodeGen], pos: pos}],
		});
	}

	static function classifyParamTypes():Void {
		for (name in paramNames) {
			final def = paramDefs.get(name);
			switch (def.type) {
				case PPTEnum(_):
					paramEnumTypes.set(name, {typePath: "enum", typeName: toPascalCase(name)});
				case PPTBool:
					paramEnumTypes.set(name, {typePath: "Bool", typeName: "Bool"});
				default:
			}
		}
	}

	/** Generate static inline constants for enum params directly on the class.
	 *  e.g. status:[hover, pressed, normal] → static inline var Hover = 0; etc. */
	static function generateEnumConstants(fields:Array<Field>, pos:Position):Void {
		for (name in paramNames) {
			final def = paramDefs.get(name);
			switch (def.type) {
				case PPTEnum(values):
					for (i in 0...values.length) {
						fields.push({
							pos: pos,
							name: toPascalCase(values[i]),
							access: [APublic, AStatic, AInline],
							kind: FVar(macro :Int, macro $v{i}),
						});
					}
				default:
			}
		}
	}

	static function parseViaSubprocess(manimPath:String):Map<String, Node> {
		// Check cache first
		if (parsedCache.exists(manimPath))
			return parsedCache.get(manimPath);

		// Read .manim file content and parse inline (no subprocess needed)
		final content = try sys.io.File.getContent(manimPath) catch (e:Dynamic) {
			Context.fatalError('ProgrammableCodeGen: could not read "$manimPath": $e', Context.currentPos());
			return null;
		};

		final result:MultiAnimResult = try {
			MacroManimParser.parseFile(content, manimPath);
		} catch (e:Dynamic) {
			Context.fatalError('ProgrammableCodeGen: parse error in "$manimPath": $e', Context.currentPos());
			return null;
		};

		// Cache for reuse
		parsedCache.set(manimPath, result.nodes);
		return result.nodes;
	}

	// ==================== Field Generation ====================

	static function generateFields(rootNode:Node):{instanceFields:Array<Field>, factoryFields:Array<Field>} {
		final instanceFields:Array<Field> = [];
		final factoryFields:Array<Field> = [];
		final pos = Context.currentPos();

		// ============ Instance class fields (extends h2d.Object) ============

		// 1. _pb reference to ProgrammableBuilder (for runtime builder calls)
		instanceFields.push(makeField("_pb", FVar(macro :bh.multianim.ProgrammableBuilder, null), [APrivate], pos));

		// 1b. _transHelper field when transitions exist
		final hasTransitions = currentTransitions != null && currentTransitions.iterator().hasNext();
		if (hasTransitions)
			instanceFields.push(makeField("_transHelper", FVar(macro :Null<bh.multianim.CodegenTransitionHelper>, null), [APrivate], pos));

		// 2. Parameter fields
		for (name in paramNames) {
			final def = paramDefs.get(name);
			final fieldType = paramFieldType(def.type);
			instanceFields.push(makeField("_" + name, FVar(fieldType, null), [APrivate], pos));
		}

		// 3. Element fields + constructor body
		// Note: processChildren adds element fields to instanceFields,
		// and tree-building exprs use _pb for ProgrammableBuilder methods
		final constructorExprs:Array<Expr> = [];

		for (name in paramNames) {
			final paramField = "_" + name;
			constructorExprs.push(macro $p{["this", paramField]} = $i{paramField});
		}

		// Root pos: when the programmable declares non-zero `pos:`, runtime wraps the
		// built tree in a holder so user setPosition stays compositional with the
		// .manim offset (see MultiAnimBuilder.startBuild). Mirror that here by routing
		// children through an inner _root layer when rootNode.pos != ZERO.
		// h2d.Layers (not Object) so layered children's `cast(parent, h2d.Layers)` succeeds.
		final hasRootOffset = rootNode.pos != null && !rootNode.pos.match(ZERO);
		final rootParentField:Null<String> = if (hasRootOffset) {
			instanceFields.push(makeField("_root", FVar(macro :h2d.Layers, null), [APrivate], pos));
			constructorExprs.push(macro {
				$p{["this", "_root"]} = new h2d.Layers();
				this.addChild($p{["this", "_root"]});
			});
			ensureHexLayoutIfNeeded(rootNode.pos, rootNode, instanceFields, constructorExprs, pos);
			final rootPosExpr = generatePositionExpr(rootNode.pos, "_root", pos, rootNode);
			if (rootPosExpr != null) {
				constructorExprs.push(rootPosExpr);
				// A root `pos:` that uses a param follows it on setParameter (on the inner _root, so
				// it keeps adding to the caller's setPosition) — builder parity
				final rootPosRefs = collectPositionParamRefs(rootNode.pos);
				if (rootPosRefs.length > 0)
					expressionUpdates.push({fieldName: "_root", updateExpr: rootPosExpr, paramRefs: rootPosRefs});
			}
			"_root";
		} else null;

		// A root `programmable tilegroup(…)`: the builder bakes the content into one TileGroup with the
		// instance's parameters, as startBuild does (param conditionals refused here, as there). Baked
		// once: a setParameter does not bake it again (builder parity), the root properties follow.
		final rootTileGroupField:Null<String> = if (currentIsTileGroup) {
			if (rootNode.children != null)
				for (child in rootNode.children)
					validateTileGroupSubtreeMacro(child, [], pos);
			instanceFields.push(makeField("_tg", FVar(macro :h2d.TileGroup, null), [APrivate], pos));
			final tgParentRef = rootParentField != null ? macro $p{["this", rootParentField]} : macro this;
			final tgExprs:Array<Expr> = [macro final _tg_pp = new Map<String, Dynamic>()];
			for (pn in paramNames)
				tgExprs.push(macro _tg_pp.set($v{pn}, $p{["this", "_" + pn]}));
			tgExprs.push(macro this._tg = this._pb.buildTileGroupRoot($v{currentProgrammableName}, _tg_pp));
			tgExprs.push(macro $tgParentRef.addChild(this._tg));
			constructorExprs.push({expr: EBlock(tgExprs), pos: pos});
			"_tg";
		} else null;

		// Root scale/rotation/alpha/blendMode/tint/filter — mirror runtime's
		// `applyExtendedFormProperties(root, rootNode)` in MultiAnimBuilder.startBuild.
		// Target is the inner _root when wrapped (composes with user setScale/etc.),
		// or this directly when not wrapped — matches runtime's holder/no-holder shape.
		// $param refs are tracked through expressionUpdates so setParameter() re-fires them.
		{
			final rootTargetExpr:Expr = rootParentField != null
				? macro $p{["this", rootParentField]}
				: macro this;
			// Sentinel field name used only for expressionUpdates bookkeeping (refsParam check
			// in setters reads paramRefs, not fieldName).
			final rootMetaField = rootParentField != null ? rootParentField : "_self";

			if (rootNode.scale != null) {
				final scaleExpr = rvToExpr(rootNode.scale);
				final scaleYExpr = scaleYOf(rootNode, macro s);
				final scaleUpdateExpr = macro {
					final s = $scaleExpr;
					$rootTargetExpr.scaleX = s;
					$rootTargetExpr.scaleY = $scaleYExpr;
				};
				constructorExprs.push(scaleUpdateExpr);
				final scaleRefs = scaleRefsOf(rootNode);
				if (scaleRefs.length > 0) {
					expressionUpdates.push({fieldName: rootMetaField, updateExpr: scaleUpdateExpr, paramRefs: scaleRefs});
				}
			}

			if (rootNode.rotation != null) {
				final rotExpr = rvToExpr(rootNode.rotation);
				final rotUpdateExpr = macro $rootTargetExpr.rotation = hxd.Math.degToRad($rotExpr);
				constructorExprs.push(rotUpdateExpr);
				final rotRefs = collectParamRefs(rootNode.rotation);
				if (rotRefs.length > 0) {
					expressionUpdates.push({fieldName: rootMetaField, updateExpr: rotUpdateExpr, paramRefs: rotRefs});
				}
			}

			if (rootNode.alpha != null) {
				final alphaExpr = rvToExpr(rootNode.alpha);
				final alphaUpdateExpr = macro $rootTargetExpr.alpha = $alphaExpr;
				constructorExprs.push(alphaUpdateExpr);
				final alphaRefs = collectParamRefs(rootNode.alpha);
				if (alphaRefs.length > 0) {
					expressionUpdates.push({fieldName: rootMetaField, updateExpr: alphaUpdateExpr, paramRefs: alphaRefs});
				}
			}

			if (rootNode.blendMode != null) {
				final bmExpr:Expr = switch (rootNode.blendMode) {
					case MBNone: macro h2d.BlendMode.None;
					case MBAlpha: macro h2d.BlendMode.Alpha;
					case MBAdd: macro h2d.BlendMode.Add;
					case MBAlphaAdd: macro h2d.BlendMode.AlphaAdd;
					case MBSoftAdd: macro h2d.BlendMode.SoftAdd;
					case MBMultiply: macro h2d.BlendMode.Multiply;
					case MBAlphaMultiply: macro h2d.BlendMode.AlphaMultiply;
					case MBErase: macro h2d.BlendMode.Erase;
					case MBScreen: macro h2d.BlendMode.Screen;
					case MBSub: macro h2d.BlendMode.Sub;
					case MBMax: macro h2d.BlendMode.Max;
					case MBMin: macro h2d.BlendMode.Min;
				};
				constructorExprs.push(macro $rootTargetExpr.blendMode = $bmExpr);
			}

			if (rootNode.tint != null) {
				final tintExpr = rvToExpr(rootNode.tint);
				// A tilegroup root is a Drawable in the builder: its tint goes on the TileGroup
				final tintTargetExpr:Expr = rootTileGroupField != null ? macro $p{["this", rootTileGroupField]} : rootTargetExpr;
				final tintUpdateExpr = macro {
					final _obj:h2d.Object = $tintTargetExpr;
					if (Std.isOfType(_obj, h2d.Drawable)) {
						final d:h2d.Drawable = cast _obj;
						d.color.setColor($tintExpr);
					} else {
						// Mirror MultiAnimBuilder.applyExtendedFormProperties: tint maps to
						// h2d.Drawable.color, which the h2d.Layers programmable root lacks.
						// Fail fast instead of silently dropping it.
						throw new bh.multianim.BuilderError("tint requires a Drawable target (bitmap/text/...); cannot apply to "
							+ Type.getClassName(Type.getClass(_obj)), null, "tint_requires_drawable");
					}
				};
				constructorExprs.push(tintUpdateExpr);
				final tintRefs = collectParamRefs(rootNode.tint);
				if (tintRefs.length > 0) {
					expressionUpdates.push({fieldName: rootMetaField, updateExpr: tintUpdateExpr, paramRefs: tintRefs});
				}
			}

			if (rootNode.filter != null) {
				final filterExpr = generateFilterExpr(rootNode.filter, pos, macro $rootTargetExpr.filter);
				if (filterExpr != null) {
					final filterUpdateExpr = macro $rootTargetExpr.filter = $filterExpr;
					constructorExprs.push(filterUpdateExpr);
					final filterRefs = collectFilterParamRefs(rootNode.filter);
					if (filterRefs.length > 0) {
						expressionUpdates.push({fieldName: rootMetaField, updateExpr: filterUpdateExpr, paramRefs: filterRefs});
					}
				}
			}
		}

		// Process children — parentField=null means add directly to this (the h2d.Object root)
		rootCtorExprs = constructorExprs;
		if (rootNode.children != null)
			collectExtFeeds(rootNode.children, []);
		if (rootNode.children != null && rootTileGroupField == null)
			processChildren(rootNode.children, rootParentField, instanceFields, constructorExprs, null, pos);
		rootCtorExprs = null;

		// 3b. Multi-element named: create ProgrammableUpdatable fields + init
		for (name => elementFieldsList in namedElements) {
			if (elementFieldsList.length > 1) {
				final namedField = "_named_" + identPart(name);
				instanceFields.push(makeField(namedField, FVar(macro :bh.multianim.ProgrammableUpdatable, null), [APrivate], pos));
				var arrayExprs = elementFieldsList.map(ef -> macro $p{["this", ef]});
				final arrayLiteral:Expr = {expr: EArrayDecl(arrayExprs), pos: pos};
				constructorExprs.push(macro $p{["this", namedField]} = new bh.multianim.ProgrammableUpdatable($arrayLiteral));
			}
		}

		// An element out of its tree (a hidden conditional's, or under one) does not evaluate its
		// expressions: an update of one is skipped and marked stale, and replayed when it is shown
		// again (builder parity: tracked expressions of a detached object). Only with conditionals,
		// and for element fields (`_eN`) — not root properties, dynamicRef forwarding or template swaps.
		final elementFieldRe = ~/^_e[0-9]+$/;
		final gatedUpdates:Array<Int> = [];
		if (visibilityEntries.length > 0)
			for (i in 0...expressionUpdates.length) {
				// A root property's resave under a root `apply` has no field: it is never gated
				final fieldName = expressionUpdates[i].fieldName;
				if (fieldName != null && elementFieldRe.match(fieldName))
					gatedUpdates.push(i);
			}
		final hasGated = gatedUpdates.length > 0;
		final replayBeforeShow:Expr->Expr->Expr = (fieldRef, parentRef) -> hasGated
			? macro if (this.__stale != null && bh.multianim.LiveProgrammable.LiveProgrammableTools.isAttachedTo($parentRef, this))
				this._replayStaleUnder($fieldRef)
			: macro {};

		// 4. _applyVisibility(?_changedParam)
		// Collect the set of param names that have transitions
		final transParamNames:Map<String, Bool> = new Map();
		if (hasTransitions) {
			for (pName in currentTransitions.keys())
				transParamNames.set(pName, true);
		}

		final visExprs:Array<Expr> = [];
		// What a change hides at once (no transition), run before the expression updates: an element
		// the change hides is out of its tree when its own update for that change comes, so the gate
		// skips it (builder parity: the builder applies its conditional chains before the expressions)
		final hideExprs:Array<Expr> = [];
		for (entry in visibilityEntries) {
			final fieldRef = macro $p{["this", entry.fieldName]};
			final sentinelRef = entry.sentinelField != null ? macro $p{["this", entry.sentinelField]} : null;
			final parentRef = entry.parentField != null ? macro $p{["this", entry.parentField]} : macro this;
			// The entry's own transition params: the ones its paramRefs share with the transition{}
			// block. A change of any other param toggles it at once (leaving a transition already
			// heading the same way to run on).
			final entryTransParams:Array<String> = [];
			if (hasTransitions) {
				for (ref in entry.paramRefs)
					if (transParamNames.exists(ref) && entryTransParams.indexOf(ref) < 0) entryTransParams.push(ref);
			}
			final usesTransition = entryTransParams.length > 0;
			// The transition this pass animates the entry with: of its own transition params, the
			// alphabetically first that changed, this call or anywhere in the batch endUpdate is
			// applying (_visBatch) — so the param a batch sets first, with no transition, cannot
			// toggle the entry before the pass of its transition param. Builder parity:
			// findTransitionSpec picks among the node's changed params, alphabetically first.
			entryTransParams.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
			var transParamExpr:Expr = macro null;
			var tpi = entryTransParams.length - 1;
			while (tpi >= 0) {
				final tpLit = entryTransParams[tpi];
				transParamExpr = macro if (_changedParam == $v{tpLit} || (this._visBatch != null && this._visBatch.indexOf($v{tpLit}) >= 0)) $v{tpLit} else $transParamExpr;
				tpi--;
			}
			final visFrom = visExprs.length;
			final hideFrom = hideExprs.length;
			if (sentinelRef != null && entry.spliceMarker == true) {
				// A repeat spliced into a flow: the marker leaves and comes back with its items, at
				// once (builder parity: no one object to animate)
				final markerRef = macro (cast $fieldRef : bh.multianim.MultiAnimBuilder.FlowSpliceMarker);
				visExprs.push(macro {
					final _newVis = ${entry.condition};
					final _inGraph = $fieldRef.parent != null;
					if (_newVis && !_inGraph) {
						// Not while its sentinel is held by a hidden spliced repeat: that brings it back
						final _si = $parentRef.getChildIndex($sentinelRef);
						if (_si >= 0) {
							$parentRef.addChildAt($fieldRef, _si + 1);
							$markerRef.release();
						}
					} else if (!_newVis && _inGraph) {
						$markerRef.hold();
						$parentRef.removeChild($fieldRef);
					}
				});
				hideExprs.push(macro if (!${entry.condition} && $fieldRef.parent != null) {
					$markerRef.hold();
					$parentRef.removeChild($fieldRef);
				});
			} else if (sentinelRef != null) {
				// Scene graph add/remove via sentinel
				var addExpr = if (entry.layer != -1) {
					final layerVal = entry.layer;
					macro {
						final _lp = cast($parentRef, h2d.Layers);
						final _si = _lp.getChildIndexInLayer($sentinelRef);
						_lp.add($fieldRef, $v{layerVal}, _si + 1);
					};
				} else {
					// Not while its sentinel is held by a hidden spliced repeat: that brings it back
					macro {
						final _si = $parentRef.getChildIndex($sentinelRef);
						if (_si >= 0) $parentRef.addChildAt($fieldRef, _si + 1);
					};
				};
				// Append flow property restore after re-add (Flow.removeChild discards FlowProperties)
				if (entry.restoreFlowPropsExpr != null) {
					final restoreExpr = entry.restoreFlowPropsExpr;
					addExpr = macro { $addExpr; $restoreExpr; };
				}
				if (usesTransition) {
					final transRestoreExpr = entry.restoreFlowPropsExpr;
					visExprs.push(macro {
						final _newVis = ${entry.condition};
						final _tp:Null<String> = $transParamExpr;
						if (this._transHelper != null && _tp != null && this._transHelper.tweenManager != null) {
							// What changed while it was hidden first: the show starts from it
							if (_newVis && $fieldRef.parent == null) ${replayBeforeShow(fieldRef, parentRef)};
							this._transHelper.setPresenceWithTransition($fieldRef, _newVis, _tp, $parentRef, $sentinelRef);
							${if (transRestoreExpr != null) macro { if ($fieldRef.parent != null) $transRestoreExpr; } else macro {}}
						} else if (this._transHelper == null || !this._transHelper.inFlightToward($fieldRef, _newVis)) {
							final _inGraph = $fieldRef.parent != null;
							if (_newVis && !_inGraph) {
								${replayBeforeShow(fieldRef, parentRef)};
								$addExpr;
							} else if (!_newVis && _inGraph)
								$parentRef.removeChild($fieldRef);
						}
					});
				} else {
					visExprs.push(macro {
						final _newVis = ${entry.condition};
						final _inGraph = $fieldRef.parent != null;
						if (_newVis && !_inGraph) {
							${replayBeforeShow(fieldRef, parentRef)};
							$addExpr;
						} else if (!_newVis && _inGraph)
							$parentRef.removeChild($fieldRef);
					});
					hideExprs.push(macro if (!${entry.condition} && $fieldRef.parent != null) $parentRef.removeChild($fieldRef));
				}
			} else {
				// Fallback: visibility toggle (no sentinel — shouldn't happen in practice)
				if (usesTransition) {
					visExprs.push(macro {
						final _newVis = ${entry.condition};
						final _tp:Null<String> = $transParamExpr;
						if (this._transHelper != null && _tp != null && this._transHelper.tweenManager != null)
							this._transHelper.setVisibilityWithTransition($fieldRef, _newVis, _tp)
						else if (this._transHelper == null || !this._transHelper.inFlightToward($fieldRef, _newVis))
							$fieldRef.visible = _newVis;
					});
				} else {
					visExprs.push(macro $fieldRef.visible = ${entry.condition});
				}
			}
			// An element not made yet — one built on its first show, or under one — is skipped; one built
			// on its first show is made when its arm matches with its sentinel in place, right after it
			// (taken out again for a transition to bring it in)
			final deferred = entry.deferred;
			for (i in visFrom...visExprs.length) {
				final body = visExprs[i];
				visExprs[i] = if (deferred != null && sentinelRef != null) {
					final makeIt = usesTransition ? macro {
						$p{["this", deferred]}();
						$parentRef.removeChild($fieldRef);
					} : macro $p{["this", deferred]}();
					macro {
						if ($fieldRef == null && $sentinelRef != null && $sentinelRef.parent != null && ${entry.condition})
							$makeIt;
						if ($fieldRef != null) $body;
					};
				} else macro if ($fieldRef != null) $body;
			}
			for (i in hideFrom...hideExprs.length) {
				final body = hideExprs[i];
				hideExprs[i] = macro if ($fieldRef != null) $body;
			}
		}
		// Repeat rebuild: call rebuild method when count param changes
		for (entry in repeatRebuildEntries) {
			visExprs.push(entry.callExpr);
		}
		// Conditional APPLY: reset-and-replay, matching the builder's reconcileApplyParent.
		// Pass 1 runs every entry's revert unconditionally, resetting all touched properties
		// to their constructor-captured baseline (entries on the same parent capture the same
		// baseline, since saves run consecutively before any apply executes). Pass 2 replays
		// only the matched entries in declaration order. A per-entry `if (cond) apply else
		// revert` cannot compose overlapping applies on the same parent — a non-matching later
		// entry's else-revert clobbers an earlier matching entry's effect.
		//
		// The pass runs only when it changes something: an entry's condition flipped (the matched
		// set is kept in _applyM_i), the parent's own value changed (_applyDirty, set by its
		// re-save update), or a param an entry's own values use changed. An unrelated setter does
		// not reset the parents to their baselines, undoing what the game set on them meanwhile —
		// builder parity.
		if (applyEntries.length > 0) {
			instanceFields.push(makeField("_applyDirty", FVar(macro :Bool, macro true), [APrivate], pos));
			final valueRefUnion:Array<String> = [];
			for (entry in applyEntries)
				for (r in entry.valueRefs)
					if (!valueRefUnion.contains(r)) valueRefUnion.push(r);
			applyValueDependent = valueRefUnion.length > 0;
			final applyBody:Array<Expr> = [];
			var changedExpr:Expr = macro this._applyDirty;
			if (applyValueDependent) {
				// null: the constructor's full pass
				var valueChanged:Expr = macro _changedParam == null;
				for (r in valueRefUnion)
					valueChanged = macro $valueChanged || _changedParam == $v{r};
				changedExpr = macro $changedExpr || $valueChanged;
			}
			for (i in 0...applyEntries.length) {
				final matchedField = "_applyM_" + i;
				final localName = "_ac" + i;
				instanceFields.push(makeField(matchedField, FVar(macro :Bool, macro false), [APrivate], pos));
				final cond = applyEntries[i].condition;
				applyBody.push(macro var $localName:Bool = $cond);
				changedExpr = macro $changedExpr || $i{localName} != $p{["this", matchedField]};
			}
			final reconcile:Array<Expr> = [];
			for (entry in applyEntries)
				for (revertExpr in entry.revertExprs)
					reconcile.push(revertExpr);
			for (i in 0...applyEntries.length) {
				final localName = "_ac" + i;
				final applyBlock = macro $b{applyEntries[i].applyExprs};
				reconcile.push(macro if ($i{localName}) $applyBlock);
				reconcile.push(macro $p{["this", "_applyM_" + i]} = $i{localName});
			}
			reconcile.push(macro this._applyDirty = false);
			final reconcileBlock = macro $b{reconcile};
			applyBody.push(macro if ($changedExpr) $reconcileBlock);
			visExprs.push(macro $b{applyBody});
		}
		// Switch updates: gate arm rebuild on the changed param being in the arm's union of
		// param refs. _changedParam == null is the constructor's initial-build path — rebuild
		// all switches. Symmetric with the runtime trackExpression+paramRefs gate.
		final hasSwitches = switchUpdateEntries.length > 0;
		for (entry in switchUpdateEntries) {
			final updateBody = entry.updateExpr;
			if (entry.paramRefs == null || entry.paramRefs.length == 0) {
				visExprs.push(macro if (_changedParam == null) $updateBody);
			} else {
				var orChain:Expr = macro _changedParam == null;
				for (ref in entry.paramRefs) {
					final refLit = ref;
					orChain = macro $orChain || _changedParam == $v{refLit};
				}
				visExprs.push(macro if ($orChain) $updateBody);
			}
		}
		// Whatever came back without a show of its own (a spliced repeat's items, a hidden element's
		// child) replays what went stale meanwhile
		if (hasGated)
			visExprs.push(macro if (this.__stale != null) this._replayStaleUnder(this));
		if (visExprs.length == 0)
			visExprs.push(macro {});
		// _applyVisibility takes the optional changed-param name when transitions, switches,
		// forced repeat rebuilds OR applies whose values use params need it. Constructor calls
		// with no arg → null → all gates pass (full initial build).
		final visArgs:Array<FunctionArg> = [];
		if (hasTransitions || hasSwitches || repeatForceUsesChangedParam || applyValueDependent)
			visArgs.push({name: "_changedParam", type: macro :String, opt: true, value: null});
		instanceFields.push(makeMethod("_applyVisibility", visExprs, visArgs, macro :Void, [APrivate], pos));
		final hasHidesPass = hasGated && hideExprs.length > 0;
		if (hasHidesPass)
			instanceFields.push(makeMethod("_applyHides", hideExprs, [], macro :Void, [APrivate], pos));

		// 5. _updateExpressions(?changed) — per-entry gating on the entry's paramRefs:
		// an unrelated setParameter must not re-fire callbacks, restart stateanims, or
		// re-allocate filters (builder parity: tracked expressions fire only when their
		// paramRefs intersect the changed set). _changedParam == null (constructor /
		// full pass) runs everything. Entries with no recorded refs run unconditionally
		// (conservative — they gate internally or are cheap).
		final exprUpdateExprs:Array<Expr> = [];
		// Those that read an ext the builder builds at run time (readsLateExt), and the params they follow: run again
		// after the visibility pass (_updateExtReads)
		final lateExprs:Array<Expr> = [];
		final lateRefs:Array<String> = [];
		final replayExprs:Array<Expr> = [macro if (this.__stale == null) return, macro var _changedParam:String = null];
		final gatedCount = gatedUpdates.length;
		for (ui in 0...expressionUpdates.length) {
			final update = expressionUpdates[ui];
			final late = lateExtUsed && readsLateExt(update.updateExpr);
			if (late && update.paramRefs != null)
				for (r in update.paramRefs)
					if (!lateRefs.contains(r)) lateRefs.push(r);
			final k = gatedUpdates.indexOf(ui);
			var body = update.updateExpr;
			if (k >= 0) {
				final elementRef = macro $p{["this", update.fieldName]};
				final original = body;
				body = macro if (bh.multianim.LiveProgrammable.LiveProgrammableTools.isAttachedTo($elementRef, this)) {
					$original;
					if (this.__stale != null) this.__stale[$v{k}] = false;
				} else {
					if (this.__stale == null) this.__stale = [for (_ in 0...$v{gatedCount}) false];
					this.__stale[$v{k}] = true;
				};
				replayExprs.push(macro if (this.__stale[$v{k}] && bh.multianim.LiveProgrammable.LiveProgrammableTools.isAttachedTo($elementRef, _target)) {
					this.__stale[$v{k}] = false;
					$original;
				});
			}
			if (update.paramRefs == null || update.paramRefs.length == 0) {
				exprUpdateExprs.push(body);
				if (late) lateExprs.push(body);
			} else {
				// One param changed, or (no param named) the batch endUpdate passes as __exprBatch: an
				// entry runs once for the batch when any of its params is in it (builder parity:
				// applyUpdates fires each tracked expression once per batch); neither, the full pass
				var oneChanged:Expr = macro false;
				var inBatch:Expr = macro false;
				for (r in update.paramRefs) {
					oneChanged = macro $oneChanged || _changedParam == $v{r};
					inBatch = macro $inBatch || this.__exprBatch.indexOf($v{r}) >= 0;
				}
				final gatedBody = macro if (_changedParam == null ? (this.__exprBatch == null || $inBatch) : $oneChanged) $body;
				exprUpdateExprs.push(gatedBody);
				if (late) lateExprs.push(gatedBody);
			}
		}
		if (lateExprs.length > 0)
			instanceFields.push(makeMethod("_updateExtReads", lateExprs,
				[{name: "_changedParam", type: macro :String, opt: true, value: null}], macro :Void, [APrivate], pos));
		if (hasGated) {
			// Two underscores: a parameter's backing field is `_<name>`, so a parameter `stale` cannot take it
			instanceFields.push(makeField("__stale", FVar(macro :Null<Array<Bool>>, macro null), [APrivate], pos));
			// The stale updates of the elements under `_target` (attached all the way up to it)
			instanceFields.push(makeMethod("_replayStaleUnder", replayExprs, [{name: "_target", type: macro :h2d.Object}], macro :Void,
				[APrivate], pos));
		}
		if (exprUpdateExprs.length == 0)
			exprUpdateExprs.push(macro {});
		instanceFields.push(makeMethod("_updateExpressions", exprUpdateExprs,
			[{name: "_changedParam", type: macro :String, opt: true, value: null}], macro :Void, [APrivate], pos));

		// 6. Pre-constructor: push slot/dynamicRef init expressions to constructorExprs
		// (slotEntries and dynamicRefFields are already populated from processChildren)
		for (entry in slotEntries) {
			final handleField = entry.handleField;
			if (entry.hasParams) {
				// Parameterized slot: delegate building to runtime builder via ProgrammableBuilder
				final slotName:String = switch entry.key {
					case Named(name): name;
					case Indexed(baseName, _): baseName;
					case Indexed2D(baseName, _, _): baseName;
				};
				final progNameExpr:Expr = macro $v{currentProgrammableName};
				final slotNameExpr:Expr = macro $v{slotName};
				final containerExpr:Expr = macro $p{["this", entry.fieldName]};

				// Build parent params map with all programmable parameters + loop variables
				final mapExprs:Array<Expr> = [macro final _slotPP = new Map<String, Dynamic>()];
				for (pn in paramNames) {
					final keyExpr:Expr = macro $v{pn};
					mapExprs.push(macro _slotPP.set($keyExpr, $p{["this", "_" + pn]}));
				}
				for (loopVar => loopVal in entry.loopVars) {
					final keyExpr:Expr = macro $v{loopVar};
					final valExpr:Expr = macro $v{loopVal};
					mapExprs.push(macro _slotPP.set($keyExpr, $valExpr));
				}
				// the slot's own rebuild reaches the instance's rebuild listeners (builder: its parentContext)
				mapExprs.push(macro $p{["this", handleField]} = this._pb.buildParameterizedSlot($progNameExpr, $slotNameExpr, _slotPP, $containerExpr,
					this._fireRebuildListeners));
				constructorExprs.push(macro $b{mapExprs});
			} else {
				constructorExprs.push(macro {
					var _ct:Null<h2d.Object> = null;
					final _sc = $p{["this", entry.fieldName]};
					for (_ci in 0..._sc.numChildren) {
						if (Std.downcast(_sc.getChildAt(_ci), bh.multianim.MultiAnimBuilder.SlotContentRoot) != null) {
							_ct = _sc.getChildAt(_ci);
							break;
						}
					}
					$p{["this", handleField]} = new bh.multianim.MultiAnimBuilder.SlotHandle(_sc, null, _ct);
				});
			}
		}

		// 6b. Transition helper initialization
		if (hasTransitions) {
			constructorExprs.push(generateTransitionHelperInit(pos));
		}

		// 7. Instance constructor: (pb, params...) -> builds tree
		instanceFields.push(generateInstanceConstructor(constructorExprs, pos));

		// 8. Typed setters (on instance)
		for (name in paramNames) {
			final def = paramDefs.get(name);
			final paramField = "_" + name;
			final setterExprs:Array<Expr> = [];

			// Reject up-front when this param is referenced in incremental-unsupported slots
			// (interactive id/metadata, stateanim selectors). A silent no-op would leave the
			// internal `_field` updated but the scene graph stale — instead, fail loudly so the
			// caller learns that this property is frozen at construction.
			if (untrackedParamRefs.exists(name)) {
				final reasons = untrackedParamRefs.get(name).join(", ");
				final nameLit = name;
				setterExprs.push(macro throw bh.multianim.BuilderError.of('setParameter("' + $v{nameLit} + '", ...) rejected: this param is referenced in incremental-unsupported slot(s) [' + $v{reasons} + ']. Changing it would leave the rendered state inconsistent. Either rebuild the programmable or avoid runtime mutation of this param.',
					"untracked_param"));
			}

			// PPTTile typed setter accepts Dynamic (publicParamType pins it to :Dynamic so
			// initial-construction sites stay flexible — no constexpr literal form for tiles).
			// Without an up-front type check, a non-Tile slips into _icon and the failure
			// surfaces deep inside the rebuild as a confusing "Null access" / no-such-field
			// from `tile.sub(...)`. Mirror the dispatcher's validation here so the typed and
			// dispatcher routes throw with the same shape, sourced from the setter call itself.
			// A file name is loaded into the Tile here, as the builder loads it (both take either).
			// Loading makes a new Tile each time, so the file name set last is kept (`_tf_<name>`): the
			// same name again is no change, as the builder compares the name (not reloaded, no rebuild).
			final tileFileField = "_tf_" + name;
			if (def.type == PPTTile) {
				final setterNameLit = "set" + toPascalCase(name);
				final notFailedTile:Expr = macro (this._failedParams == null || this._failedParams.indexOf($v{name}) < 0);
				setterExprs.push(macro {
					final _file:Null<String> = Std.isOfType($i{"v"}, String) ? (cast $i{"v"} : String) : null;
					if (_file != null && _file == $p{["this", tileFileField]} && $notFailedTile) return;
					$i{"v"} = this._pb.tileParam($v{name}, $i{"v"}, $v{setterNameLit} + " takes an h2d.Tile or a file name");
					$p{["this", tileFileField]} = _file;
				});
				instanceFields.push(makeField(tileFileField, FVar(macro :Null<String>, macro null), [APrivate], pos));
			}
			// A range within its bounds, a uint not below 0 (DEC-4), as the builder checks them
			switch (def.type) {
				case PPTRange(from, to):
					setterExprs.push(macro bh.multianim.ParamValues.checkRange($v{name}, $i{"v"}, $v{from}, $v{to}));
				case PPTUnsignedInt:
					setterExprs.push(macro bh.multianim.ParamValues.checkUnsigned($v{name}, $i{"v"}));
				default:
			}
			// No-op guard: skip rebuild work when the value is unchanged. Symmetric with the runtime
			// path where IncrementalUpdateContext.applyUpdates() only fires listeners on actual
			// rebuilds. Without this guard, repeated setParameter("status", "normal") calls thrash
			// _fireRebuildListeners and force UIScreen.addInteractives rescans on every card hover.
			// For Array/Tile the comparison is reference-equality: a Tile loaded from a file name is new
			// each time, so the tile setter compares the file name itself first (`_tf_<name>`, above).
			// A value whose apply threw is let through the guard until it applies cleanly (builder
			// parity: failedParams), so the same call again retries — and throws again while the
			// cause stands — instead of returning as unchanged.
			final nameLitForGuard = name;
			final notFailed:Expr = macro (this._failedParams == null || this._failedParams.indexOf($v{nameLitForGuard}) < 0);
			if (paramEnumTypes.exists(name) && paramEnumTypes.get(name).typePath == "Bool") {
				// For bool params, convert Bool -> Int (true=1, false=0 matching parser convention)
				setterExprs.push(macro {
					final _iv = ($i{"v"} ? 1 : 0);
					if ($p{["this", paramField]} == _iv && $notFailed) return;
					$p{["this", paramField]} = _iv;
				});
			} else {
				setterExprs.push(macro {
					if ($p{["this", paramField]} == $i{"v"} && $notFailed) return;
					$p{["this", paramField]} = $i{"v"};
				});
			}
			// Build the per-setter rebuild pass. Pass the param name to _applyVisibility when
			// transitions, switches, forced repeat rebuilds or value-dependent applies exist — their
			// gates use it to skip work that doesn't reference this param. Expressions update first:
			// a show transition starts from (and restores) the element's current position/alpha/scale.
			final applyExprs:Array<Expr> = [];
			var refsParam = false;
			for (update in expressionUpdates) {
				if (update.paramRefs.contains(name)) {
					refsParam = true;
					break;
				}
			}
			if (refsParam) {
				// What this change hides goes first: its update is then skipped as for any hidden element
				if (hasHidesPass)
					applyExprs.push(macro this._applyHides());
				applyExprs.push(macro this._updateExpressions($v{name}));
			}

			final hasSwitchEntries = switchUpdateEntries.length > 0;
			if ((hasTransitions && transParamNames.exists(name)) || hasSwitchEntries || repeatForceUsesChangedParam
				|| applyValueDependent) {
				final nameStr = name;
				applyExprs.push(macro this._applyVisibility($v{nameStr}));
			} else {
				applyExprs.push(macro this._applyVisibility());
			}
			// What reads an ext of a @switch arm or a runtime repeat reads it again once that is built again
			if (lateExprs.length > 0 && lateRefs.contains(name))
				applyExprs.push(macro this._updateExtReads($v{name}));

			// Defer the rebuild to endUpdate() while a batch is open — coalesces a multi-param
			// state change (e.g. status + disabled) into ONE _applyVisibility/_updateExpressions/
			// _fireRebuildListeners pass, matching BuilderResult.beginUpdate/endUpdate
			// (MultiAnimBuilder.hx). Outside a batch, apply immediately (the backing field was
			// already updated above, so non-batched behavior is unchanged).
			// Rebuild listeners fire after visibility + expression updates complete, as
			// `IncrementalUpdateContext.applyUpdates()` fires them at the end of its cycle (so
			// `UIScreen.addInteractives` resyncs after a `@switch` arm flip). The pass may forward
			// into dynamicRef children, and each child's rebuild runs this instance's listeners
			// (onChildRebuilt): held back while the pass runs (__applying), they run once after it.
			final applyBlock:Expr = {expr: EBlock(applyExprs), pos: pos};
			setterExprs.push(macro {
				if (this._batchMode) {
					if (this._batchChanged.indexOf($v{name}) < 0)
						this._batchChanged.push($v{name});
				} else {
					final _wasApplying = this.__applying;
					this.__applying = true;
					try $applyBlock catch (e:Dynamic) {
						this.__applying = _wasApplying;
						if (this._failedParams == null) this._failedParams = [];
						if (this._failedParams.indexOf($v{name}) < 0) this._failedParams.push($v{name});
						throw e;
					}
					this.__applying = _wasApplying;
					if (this._failedParams != null) this._failedParams.remove($v{name});
					this._fireRebuildListeners();
				}
			});

			final setterParamType = publicParamType(name, def.type);
			instanceFields.push(makeMethod("set" + toPascalCase(name), setterExprs, [{name: "v", type: setterParamType}], macro :Void, [APublic], pos));
		}

		// ==================== Batch update API ====================
		// Mirror BuilderResult.beginUpdate/endUpdate/batchMode (MultiAnimBuilder.hx). Between
		// beginUpdate() and endUpdate(), typed setters update their backing field immediately but
		// record the changed NAME; endUpdate() replays the rebuild pass per changed param —
		// keeping the changed-param identity alive so transitions still animate, @switch arms
		// rebuild only when their params changed, and forced repeat rebuilds stay gated —
		// then fires the rebuild listeners ONCE (matching the builder's changedParams set).
		instanceFields.push(makeField("_batchMode", FVar(macro :Bool, macro false), [APrivate], pos));
		// Params whose last apply threw (the setters' same-value guard lets them through)
		instanceFields.push(makeField("_failedParams", FVar(macro :Null<Array<String>>, macro null), [APrivate], pos));
		instanceFields.push(makeField("_batchChanged", FVar(macro :Array<String>, macro []), [APrivate], pos));
		// The batch endUpdate's one _updateExpressions pass is gated on (null otherwise)
		instanceFields.push(makeField("__exprBatch", FVar(macro :Null<Array<String>>, macro null), [APrivate], pos));
		// True while a setter's or endUpdate's pass runs: the rebuild listeners wait for its end. Two
		// underscores: a parameter's backing field is `_<name>`, so a parameter `applying` cannot take it
		instanceFields.push(makeField("__applying", FVar(macro :Bool, macro false), [APrivate], pos));

		instanceFields.push(makeMethod("beginUpdate", [
			macro if (this._batchMode) throw "beginUpdate: already in batch; nesting is not supported",
			macro this._batchMode = true,
			macro this._batchChanged.resize(0),
		], [], macro :Void, [APublic], pos));

		final visTakesParam = hasTransitions || hasSwitches || repeatForceUsesChangedParam || applyValueDependent;
		// With transitions, every pass sees the whole batch (_visBatch): an entry animates with
		// its own transition param that changed anywhere in the batch, whichever pass runs first.
		if (hasTransitions)
			instanceFields.push(makeField("_visBatch", FVar(macro :Null<Array<String>>, macro null), [APrivate], pos));
		final batchVisPass:Expr = if (hasTransitions)
			macro {
				this._visBatch = this._batchChanged;
				try {
					for (_bp in this._batchChanged) this._applyVisibility(_bp);
				} catch (e:Dynamic) {
					this._visBatch = null;
					throw e;
				}
				this._visBatch = null;
			}
		else if (visTakesParam)
			macro for (_bp in this._batchChanged) this._applyVisibility(_bp)
		else
			macro this._applyVisibility();
		final batchHides:Expr = hasHidesPass ? macro this._applyHides() : macro {};
		final batchExtReads:Expr = lateExprs.length > 0 ? macro {
			this.__exprBatch = this._batchChanged;
			this._updateExtReads();
			this.__exprBatch = null;
		} : macro {};
		instanceFields.push(makeMethod("endUpdate", [
			macro if (!this._batchMode) throw "endUpdate: no matching beginUpdate",
			macro this._batchMode = false,
			macro if (this._batchChanged.length > 0) {
				final _wasApplying = this.__applying;
				this.__applying = true;
				try {
					$batchHides;
					// One pass for the batch: each expression once, however many of its params changed
					this.__exprBatch = this._batchChanged;
					this._updateExpressions();
					this.__exprBatch = null;
					$batchVisPass;
					$batchExtReads;
				} catch (e:Dynamic) {
					this.__exprBatch = null;
					this.__applying = _wasApplying;
					// The batch's values stay set: the same values set again apply again, as after
					// a setter that threw (builder parity: applyUpdates marks the batch's params)
					if (this._failedParams == null) this._failedParams = [];
					for (_bp in this._batchChanged)
						if (this._failedParams.indexOf(_bp) < 0) this._failedParams.push(_bp);
					this._batchChanged.resize(0);
					throw e;
				}
				this.__applying = _wasApplying;
				if (this._failedParams != null)
					for (_bp in this._batchChanged)
						this._failedParams.remove(_bp);
				this._fireRebuildListeners();
			},
			macro this._batchChanged.resize(0),
		], [], macro :Void, [APublic], pos));

		instanceFields.push(makeField("batchMode",
			FProp("get", "never", macro :Bool, null), [APublic], pos));
		instanceFields.push(makeMethod("get_batchMode",
			[macro return this._batchMode], [], macro :Bool, [APrivate, AInline], pos));

		// ==================== UIInteractiveSource implementation ====================
		// Generated on every instance class so codegen instances can be wired to screens via
		// screen.addInteractives(instance) / UIRichInteractiveHelper.register(instance) —
		// symmetric with the runtime BuilderResult path.

		// 8a1. _rebuildListeners field + addRebuildListener / removeRebuildListener / _fireRebuildListeners
		instanceFields.push(makeField("_rebuildListeners",
			FVar(macro :Array<() -> Void>, macro []), [APrivate], pos));

		instanceFields.push(makeMethod("addRebuildListener", [
			macro this._rebuildListeners.push(fn),
		], [{name: "fn", type: macro :() -> Void}], macro :Void, [APublic], pos));

		instanceFields.push(makeMethod("removeRebuildListener", [
			macro this._rebuildListeners.remove(fn),
		], [{name: "fn", type: macro :() -> Void}], macro :Void, [APublic], pos));

		// Fired at end of every setter, and by a dynamicRef child's own rebuild (onChildRebuilt) —
		// not while this instance's own pass runs (__applying), which fires once at its end.
		// Snapshot then iterate so listeners can mutate the array during dispatch (e.g.
		// screen.removeInteractives from inside a listener).
		instanceFields.push(makeMethod("_fireRebuildListeners", [
			macro {
				if (this.__applying || this._rebuildListeners.length == 0) return;
				final _snap = this._rebuildListeners.copy();
				for (_fn in _snap) _fn();
			},
		], [], macro :Void, [APrivate], pos));

		// isIncremental getter — codegen instances always support rebuild listeners and
		// setParameter, so this is unconditionally true. Matches UIInteractiveSource interface.
		instanceFields.push(makeField("isIncremental",
			FProp("get", "never", macro :Bool, null), [APublic], pos));
		instanceFields.push(makeMethod("get_isIncremental",
			[macro return true], [], macro :Bool, [APrivate, AInline], pos));

		// 8a2. getInteractives() — walks the instance's scene graph (instance extends h2d.Object).
		// Returns a fresh array each call so callers can iterate safely even if the scene graph
		// mutates during iteration.
		instanceFields.push(makeMethod("getInteractives", [
			macro return bh.multianim.ProgrammableBuilder.collectInteractives(this),
		], [], macro :Array<bh.base.MAObject>, [APublic], pos));

		// 8a3. setParameter(name, value) — generic dispatcher to typed setters. Used by
		// UIRichInteractiveHelper to drive state machines via setParameter("status", "hover") etc.
		// For enum params, string values are looked up in the enum's value list at codegen time.
		{
			final dispatchCases:Array<Case> = [];
			for (name in paramNames) {
				final def = paramDefs.get(name);
				final setterName = "set" + toPascalCase(name);
				final callSetter:Expr = switch (def.type) {
					case PPTEnum(values):
						// Enum: one of its values, by name or by its index (builder parity): another name or an
						// index past the values is refused (`invalid_param_value`), nothing changed. Widgets give a
						// design only the status values it declares (UIStatusTools.setStatus).
						final strCases:Array<Case> = [];
						for (i in 0...values.length) {
							strCases.push({
								values: [macro $v{values[i]}],
								expr: macro $v{i},
							});
						}
						final strSwitch:Expr = {
							expr: ESwitch(macro (_value : String), strCases,
								macro throw bh.multianim.BuilderError.of('setParameter("' + $v{name} + '", "' + _value + '") rejected: the enum has no value "' + _value
									+ '" (' + $v{values.join(", ")} + ')', "invalid_param_value")),
							pos: pos,
						};
						macro {
							final _idx:Int = if (Std.isOfType(_value, Int)) {
								final _i:Int = cast _value;
								if (_i < 0 || _i >= $v{values.length})
									throw bh.multianim.BuilderError.of('setParameter("' + $v{name} + '", ' + _i + ') rejected: the enum has '
										+ $v{values.length} + ' values (' + $v{values.join(", ")} + ')', "invalid_param_value");
								_i;
							} else if (Std.isOfType(_value, String))
								$strSwitch;
							else
								throw bh.multianim.ParamValues.refused($v{name}, _value, "an enum takes one of its values, by name or index");
							$p{["this", setterName]}(_idx);
						};
					// The builder's inputs (DEC-4, ParamValues): a bool as a Bool, 0/1 or its words; a
					// number as a number or its text (a range's bounds and a uint's 0 checked by the
					// typed setter); a string as any value, made text
					case PPTBool:
						macro $p{["this", setterName]}(bh.multianim.ParamValues.toBool($v{name}, _value));
					case PPTInt | PPTUnsignedInt | PPTHexDirection | PPTGridDirection | PPTRange(_, _) | PPTFlags(_):
						macro $p{["this", setterName]}(bh.multianim.ParamValues.toInt($v{name}, _value));
					case PPTColor:
						// Color params accept the same String formats as the runtime path
						// (MultiAnimParser.dynamicValueToIndex → tryStringToColor): named
						// colors ("red", "transparent"), CSS shorthand (#RGB, #RRGGBB,
						// #RRGGBBAA), and Heaps native (0xAARRGGBB). Falling back to
						// Std.parseInt covers plain decimal strings.
						macro {
							final _i:Int = if (Std.isOfType(_value, Int))
								(cast _value : Int);
							else if (Std.isOfType(_value, Float))
								Std.int((cast _value : Float));
							else if (Std.isOfType(_value, String)) {
								final _s:String = cast _value;
								final _c = bh.multianim.MultiAnimParser.tryStringToColor(_s);
								if (_c != null) _c
								else {
									final _p = Std.parseInt(_s);
									if (_p == null) throw bh.multianim.ParamValues.refused($v{name}, _value, "not a colour");
									_p;
								}
							} else
								throw bh.multianim.ParamValues.refused($v{name}, _value, "not a colour");
							$p{["this", setterName]}(_i);
						};
					case PPTFloat:
						macro $p{["this", setterName]}(bh.multianim.ParamValues.toFloat($v{name}, _value));
					case PPTString:
						macro $p{["this", setterName]}(bh.multianim.ParamValues.toText(_value));
					case PPTTile:
						macro {
							if (_value != null && !Std.isOfType(_value, h2d.Tile) && !Std.isOfType(_value, String))
								throw bh.multianim.ParamValues.refused($v{name}, _value, "a tile parameter takes an h2d.Tile or a file name");
							$p{["this", setterName]}(_value);
						};
					case PPTArray:
						macro {
							if (_value != null && !Std.isOfType(_value, Array))
								throw bh.multianim.ParamValues.refused($v{name}, _value, "an array parameter takes an Array");
							$p{["this", setterName]}(cast _value);
						};
				};
				dispatchCases.push({
					values: [macro $v{name}],
					expr: callSetter,
				});
			}
			final dispatchSwitch:Expr = {
				expr: ESwitch(macro _name, dispatchCases,
					macro throw bh.multianim.BuilderError.of('setParameter("' + _name + '", ...) rejected: unknown parameter. Available: '
						+ $v{getOrderedParams().join(", ")}, "unknown_param")),
				pos: pos,
			};
			instanceFields.push(makeMethod("setParameter", [dispatchSwitch],
				[{name: "_name", type: macro :String}, {name: "_value", type: macro :Dynamic}],
				macro :Void, [APublic], pos));

			// hasParameter(name) — UIInteractiveSource. Emit a switch over the same param-name
			// set as setParameter; widget call sites use this to gate opportunistic
			// setParameter("disabled", ...) for templates that may not declare a `disabled` param.
			final hasCases:Array<Case> = [];
			for (name => _ in paramDefs) {
				hasCases.push({values: [macro $v{name}], expr: macro true});
			}
			final hasSwitch:Expr = {
				expr: ESwitch(macro _name, hasCases, macro false),
				pos: pos,
			};
			instanceFields.push(makeMethod("hasParameter", [macro return $hasSwitch],
				[{name: "_name", type: macro :String}], macro :Bool, [APublic], pos));

			// acceptsParameterValue(name, value) — UIInteractiveSource: declared, and an enum's value one of
			// its values by name or index (what setParameter takes); any other kind's value setParameter checks
			final acceptCases:Array<Case> = [];
			for (name => def in paramDefs) {
				switch (def.type) {
					case PPTEnum(values):
						final nameCases:Array<Case> = [for (v in values) {values: [macro $v{v}], expr: macro true}];
						final nameSwitch:Expr = {expr: ESwitch(macro (_value : String), nameCases, macro false), pos: pos};
						acceptCases.push({values: [macro $v{name}], expr: macro {
							if (Std.isOfType(_value, String)) return $nameSwitch;
							if (Std.isOfType(_value, Int)) return (cast _value : Int) >= 0 && (cast _value : Int) < $v{values.length};
							return false;
						}});
					default:
						acceptCases.push({values: [macro $v{name}], expr: macro return true});
				}
			}
			final acceptSwitch:Expr = {expr: ESwitch(macro _name, acceptCases, macro return false), pos: pos};
			instanceFields.push(makeMethod("acceptsParameterValue", [acceptSwitch],
				[{name: "_name", type: macro :String}, {name: "_value", type: macro :Dynamic}], macro :Bool, [APublic], pos));
		}

		// 8b. Transition control methods (on instance)
		// setTweenManager on every instance: its own transitions, and those of its dynamicRef children
		// and parameterized slots (builder: BuilderResult.setTweenManager), those built now and those
		// built later: a @switch arm or repeat body (its sink's), a template swap (`__instTweens`).
		// Null takes it off all of them, as the builder's does. Two underscores, as `__applying`.
		instanceFields.push(makeField("__instTweens", FVar(macro :Null<bh.base.TweenManager>, macro null), [APrivate], pos));
		final tweenSinkExprs:Array<Expr> = [
			for (sf in switchSinkFields.concat(repeatSinkFields))
				macro if ($p{["this", sf]} != null) $p{["this", sf]}.tweenManager = tm
		];
		instanceFields.push(makeMethod("setTweenManager", [
			hasTransitions ? macro { if (this._transHelper != null) this._transHelper.tweenManager = tm; } : macro {},
			macro {
				this.__instTweens = tm;
				$b{tweenSinkExprs};
				for (_r in this.getDynamicRefResults())
					if (_r.incrementalContext != null) _r.setTweenManager(tm);
				for (_e in this.getSlotEntries())
					if (_e.handle.incrementalContext != null) _e.handle.incrementalContext.setTweenManager(tm);
			}
		], [{name: "tm", type: macro :Null<bh.base.TweenManager>}], macro :Void, [APublic], pos));
		if (hasTransitions) {
			instanceFields.push(makeMethod("cancelAllTransitions", [
				macro { if (this._transHelper != null) this._transHelper.cancelAllTransitions(); }
			], [], macro :Void, [APublic], pos));
		}

		// Two names that become one accessor (`#a-b` and `#a_b` are both get_a_b) are an error
		final accessorOwners = new Map<String, String>();
		for (names in [[for (k in namedElements.keys()) k], [for (k in indexedNamedElements.keys()) k], [for (k in indexed2DNamedElements.keys()) k]])
			for (n in names) {
				final other = accessorOwners.get(identPart(n));
				if (other != null && other != n)
					haxe.macro.Context.error('names "' + other + '" and "' + n + '" both become get_' + identPart(n)
						+ ' in the generated class (a dash is an underscore there): rename one', pos);
				accessorOwners.set(identPart(n), n);
			}

		// 8c. Named element accessors (on instance)
		for (name => elementFieldsList in namedElements) {
			// Skip names that have indexed accessors — they get the indexed get_name(index/x,y) method instead
			if (indexedNamedElements.exists(name) || indexed2DNamedElements.exists(name))
				continue;
			if (elementFieldsList.length == 1) {
				final ef = elementFieldsList[0];
				instanceFields.push(makeMethod("get_" + identPart(name), [macro return $p{["this", ef]}], [], macro :h2d.Object, [APublic], pos));
			} else if (elementFieldsList.length > 1) {
				final namedField = "_named_" + identPart(name);
				instanceFields.push(makeMethod("get_" + identPart(name), [macro return $p{["this", namedField]}], [],
					macro :bh.multianim.IUpdatable, [APublic], pos));
			}
		}

		// 8b. Indexed named element accessors: get_name(index:Int):h2d.Object
		// Unrolled iterations always allocate the backing _eN field, but visibility
		// conditionals (`@($i < $count) #name[$i] ...`) can detach _eN from the scene
		// graph via _applyVisibility. Returning a detached ref lets callers silently
		// mutate dead state, so each case gates on parent != null to match the runtime
		// path, which only registers names for materialized entries.
		for (name => indexedList in indexedNamedElements) {
			final switchCases:Array<Case> = [];
			// Sites per index, in order. A 1-D indexed name must resolve to a unique index: a
			// recurring index (nested loops, or a duplicate-value iterator) is rejected loudly —
			// symmetric with the runtime builder's "indexed_name_collision" — unless the sites are
			// in mutually exclusive arms (one shown at a time: the shown one answers).
			final byIndex = new Map<Int, Array<{index:Int, fieldName:String, node:Node}>>();
			final order:Array<Int> = [];
			for (entry in indexedList) {
				var group = byIndex.get(entry.index);
				if (group == null) {
					group = [];
					byIndex.set(entry.index, group);
					order.push(entry.index);
				} else
					for (other in group)
						if (!bh.multianim.ConditionalArms.exclusive(other.node, entry.node))
							haxe.macro.Context.error('indexed name "$name[' + entry.index + ']" is generated more than once with the same index — a 1-D indexed name whose index recurs (nested loops, or a duplicate-value iterator) collides. ' + indexCollisionHint(entry.node.updatableName), pos);
				group.push(entry);
			}
			for (index in order) {
				final group = byIndex.get(index);
				final caseExpr:Expr = if (group.length == 1) {
					final fieldRef = macro $p{["this", group[0].fieldName]};
					macro return $fieldRef.parent != null ? $fieldRef : null;
				} else {
					final checks:Array<Expr> = [];
					for (entry in group) {
						final fieldRef = macro $p{["this", entry.fieldName]};
						checks.push(macro if (bh.multianim.LiveProgrammable.LiveProgrammableTools.isDrawnUnder($fieldRef, this)) return $fieldRef);
					}
					checks.push(macro return null);
					macro $b{checks};
				};
				switchCases.push({
					values: [macro $v{index}],
					expr: caseExpr,
				});
			}
			final switchExpr:Expr = {
				expr: ESwitch(macro index, switchCases, macro return null),
				pos: pos,
			};
			instanceFields.push(makeMethod("get_" + identPart(name), [switchExpr], [{name: "index", type: macro :Int}], macro :h2d.Object, [APublic], pos));
		}

		// 8b2. 2D Indexed named element accessors: get_name(x:Int, y:Int):h2d.Object
		for (name => indexedList in indexed2DNamedElements) {
			final ifExprs:Array<Expr> = [];
			final seen2D = new Map<String, Bool>();
			for (entry in indexedList) {
				final k2d = entry.indexX + "," + entry.indexY;
				if (seen2D.exists(k2d))
					haxe.macro.Context.error('indexed name "$name[' + entry.indexX + ',' + entry.indexY + ']" is generated more than once with the same index pair — the indices collide. ' + indexCollisionHint(entry.node.updatableName), pos);
				seen2D.set(k2d, true);
				final fieldRef = macro $p{["this", entry.fieldName]};
				ifExprs.push(macro if (x == $v{entry.indexX} && y == $v{entry.indexY}) return $fieldRef.parent != null ? $fieldRef : null);
			}
			ifExprs.push(macro return null);
			instanceFields.push(makeMethod("get_" + identPart(name), ifExprs, [
				{name: "x", type: macro :Int},
				{name: "y", type: macro :Int},
			], macro :h2d.Object, [APublic], pos));
		}

		// 8d. Integration points: getExt(name) / getExtByIndex(name, index), as a BuilderResult's, and a typed getter
		// of each named ext's handle (extHandle_name) when its point names the handle's type
		if (extNames.keys().hasNext()) {
			final byName:Array<Case> = [];
			final byIndex:Array<Case> = [];
			// What the builder built at run time (a @switch arm's, a runtime repeat's) is in the sinks
			final extSinks = switchSinkFields.concat(repeatSinkFields);
			for (name => handleType in extNames) {
				final fields = extStatic.exists(name) ? namedElements.get(name) : null;
				// What an expression reads ($name.out(…), $name.point(…)): extHostExpr's call
				if (lateExtUsed)
					instanceFields.push(makeMethod(extHostMethod(name), [macro return ${extHostBody(name, fields, extSinks, pos)}], [],
						macro :Null<bh.multianim.Extensions.ExtHost>, [APrivate], pos));
				// Of several (one an arm, an iteration) the one drawn: a hidden arm's is out of the tree
				final gather:Array<Expr> = [macro final _objs:Array<h2d.Object> = []];
				if (fields != null)
					for (f in fields)
						gather.push(macro if ($p{["this", f]} != null) _objs.push(cast $p{["this", f]}));
				for (sf in extSinks)
					gather.push(macro for (_o in $p{["this", sf]}.namedObjects($v{name})) _objs.push(_o));
				gather.push(macro bh.multianim.Extensions.hostOf(_objs, this));
				final hostExpr:Expr = {expr: EBlock(gather), pos: pos};
				if (extIndexed.exists(name)) {
					final at:Array<Expr> = [macro final _objs:Array<h2d.Object> = []];
					if (fields != null && indexedNamedElements.exists(name))
						at.push(macro if (indexY == null) {
							final _s = $p{["this", "get_" + identPart(name)]}(index);
							if (_s != null) _objs.push(_s);
						});
					if (fields != null && indexed2DNamedElements.exists(name))
						at.push(macro if (indexY != null) {
							final _s = $p{["this", "get_" + identPart(name)]}(index, (indexY : Int));
							if (_s != null) _objs.push(_s);
						});
					if (extSinks.length > 0)
						at.push(macro final _key = bh.multianim.LiveProgrammable.LiveProgrammableTools.namedKey($v{name}, index, indexY));
					for (sf in extSinks)
						at.push(macro for (_o in $p{["this", sf]}.namedObjects(_key)) _objs.push(_o));
					at.push(macro bh.multianim.Extensions.hostOf(_objs, this));
					final atExpr:Expr = {expr: EBlock(at), pos: pos};
					byIndex.push({values: [macro $v{name}], expr: macro return bh.multianim.Extensions.elementOfHost($atExpr, $v{name})});
				}
				{
					byName.push({values: [macro $v{name}], expr: macro return bh.multianim.Extensions.elementOfHost($hostExpr, $v{name})});
					if (extIndexed.exists(name))
						continue;
					final handleCt:ComplexType = handleType != null ? Context.toComplexType(Context.getType(handleType)) : macro :Dynamic;
					instanceFields.push(makeMethod("extHandle_" + identPart(name), [
						macro {
							final _e = bh.multianim.Extensions.elementOfHost($hostExpr, $v{name});
							return _e == null ? null : cast _e.handle;
						}
					], [], handleCt, [APublic], pos));
				}
			}
			instanceFields.push(makeMethod("getExt", [{
				expr: ESwitch(macro name, byName, macro throw bh.multianim.BuilderError.of('"' + name + '" is no ext element', "ext")),
				pos: pos
			}], [{name: "name", type: macro :String}], macro :Null<bh.multianim.Extensions.ExtElement>, [APublic], pos));
			instanceFields.push(makeMethod("getExtByIndex", [{
				expr: ESwitch(macro name, byIndex, macro throw bh.multianim.BuilderError.of('"' + name + '" is no indexed ext element', "ext")),
				pos: pos
			}], [
				{name: "name", type: macro :String},
				{name: "index", type: macro :Int},
				{name: "indexY", opt: true, type: macro :Null<Int>},
			], macro :Null<bh.multianim.Extensions.ExtElement>, [APublic], pos));
		}

		// 8c. Slot accessors (on instance) — init expressions already pushed to constructorExprs in step 6
		// Collect indexed slot base names and their entries
		final indexedSlotGroups:Map<String, Array<{index:Int, fieldName:String}>> = new Map();
		final indexed2DSlotGroups:Map<String, Array<{indexX:Int, indexY:Int, fieldName:String}>> = new Map();
		final namedSlots:Array<{name:String, fieldName:String}> = [];
		// One group entry per key: a key in mutually exclusive arms has several sites (handle
		// fields), and its accessors answer with the shown one (slotFieldsByKey)
		final slotFieldsByKey = slotHandleFieldsByKey();
		final seenSlotKeys = new Map<String, Bool>();
		for (entry in slotEntries) {
			final baseField = slotHandleFieldName(entry.key);
			if (seenSlotKeys.exists(baseField)) continue;
			seenSlotKeys.set(baseField, true);
			switch entry.key {
				case Indexed(baseName, index):
					var list = indexedSlotGroups.get(baseName);
					if (list == null) {
						list = [];
						indexedSlotGroups.set(baseName, list);
					}
					list.push({index: index, fieldName: entry.fieldName});
				case Indexed2D(baseName, indexX, indexY):
					var list = indexed2DSlotGroups.get(baseName);
					if (list == null) {
						list = [];
						indexed2DSlotGroups.set(baseName, list);
					}
					list.push({indexX: indexX, indexY: indexY, fieldName: entry.fieldName});
				case Named(name):
					namedSlots.push({name: name, fieldName: entry.fieldName});
			}
		}
		// All slot entries get private handle fields. A recurring indexed slot key
		// (e.g. #name[$j] inside nested loops) would declare the same field twice
		// ("Duplicate class field declaration"); reject loudly with a clear message
		// instead — symmetric with the runtime builder's "indexed_slot_collision".
		// (A key recurring in mutually exclusive arms has a field per site: siteSlotHandleField.)
		final seenSlotFields = new Map<String, Bool>();
		for (entry in slotEntries) {
			final handleField = entry.handleField;
			if (seenSlotFields.exists(handleField))
				haxe.macro.Context.error('slot field "$handleField" is generated more than once — a slot name that recurs (nested loops, a duplicate-value iterator, or two sites shown together) collides. Give the inner loop a unique index, number nested repeatables as one list (#name[$$row * N + $$col], N the inner loop\'s count; ' + indexedNameText(entry.node.updatableName) + ' here), use a 2-D indexed slot (#name[indexX, indexY]), or put the sites in mutually exclusive @()/@else arms.', pos);
			seenSlotFields.set(handleField, true);
			instanceFields.push(makeField(handleField, FVar(macro :bh.multianim.MultiAnimBuilder.SlotHandle, null), [APrivate], pos));
		}
		// Non-indexed: typed getSlot_name() accessor
		for (ns in namedSlots) {
			final returnExpr = shownSlotReturn(slotFieldsByKey.get("_slotHandle_" + identPart(ns.name)));
			instanceFields.push(makeMethod("getSlot_" + identPart(ns.name), [returnExpr], [],
				macro :bh.multianim.MultiAnimBuilder.SlotHandle, [APublic], pos));
		}
		// 1D Indexed: typed getSlot_name(index:Int) accessor with switch
		for (baseName => indexedList in indexedSlotGroups) {
			final switchCases:Array<Case> = [];
			for (entry in indexedList) {
				final returnExpr = shownSlotReturn(slotFieldsByKey.get("_slotHandle_" + identPart(baseName) + "_" + entry.index));
				switchCases.push({
					values: [macro $v{entry.index}],
					expr: returnExpr,
				});
			}
			final switchExpr:Expr = {
				expr: ESwitch(macro index, switchCases, macro return null),
				pos: pos,
			};
			instanceFields.push(makeMethod("getSlot_" + identPart(baseName), [switchExpr], [{name: "index", type: macro :Int}],
				macro :bh.multianim.MultiAnimBuilder.SlotHandle, [APublic], pos));
		}
		// 2D Indexed: typed getSlot_name(x:Int, y:Int) accessor with if-chain
		for (baseName => indexedList in indexed2DSlotGroups) {
			final ifExprs:Array<Expr> = [];
			for (entry in indexedList) {
				final returnExpr = shownSlotReturn(slotFieldsByKey.get(slotHandleFieldName(Indexed2D(baseName, entry.indexX, entry.indexY))));
				ifExprs.push(macro if (x == $v{entry.indexX} && y == $v{entry.indexY}) $returnExpr);
			}
			ifExprs.push(macro return null);
			instanceFields.push(makeMethod("getSlot_" + identPart(baseName), ifExprs, [
				{name: "x", type: macro :Int},
				{name: "y", type: macro :Int},
			], macro :bh.multianim.MultiAnimBuilder.SlotHandle, [APublic], pos));
		}
		// Runtime sinks to consult when a static lookup misses: @switch arms and param-dependent
		// repeat bodies both build lazily and register into a sink rather than a static field.
		final sinkFields = switchSinkFields.concat(repeatSinkFields);

		// Generic getSlot(name:String, ?index:Null<Int>, ?indexY:Null<Int>) dispatcher
		if (slotEntries.length > 0) {
			final bodyExprs:Array<Expr> = [];

			// Handle 2D indexed slots: require both index and indexY
			for (baseName => indexedList in indexed2DSlotGroups) {
				final ifCases:Array<Expr> = [];
				for (entry in indexedList) {
					final returnExpr = shownSlotReturn(slotFieldsByKey.get(slotHandleFieldName(Indexed2D(baseName, entry.indexX, entry.indexY))));
					ifCases.push(macro if (index == $v{entry.indexX} && indexY == $v{entry.indexY}) $returnExpr);
				}
				final notFoundMsg = 'Slot "' + baseName + '" index (';
				ifCases.push(macro throw new bh.multianim.BuilderError($v{notFoundMsg} + index + ', ' + indexY + ') not found'));
				bodyExprs.push(macro if (name == $v{baseName}) {
					if (index == null || indexY == null)
						throw new bh.multianim.BuilderError('Slot "' + $v{baseName} + '" is 2D-indexed — use getSlot("' + $v{baseName} + '", x, y)');
					$b{ifCases};
				});
			}

			// Handle 1D indexed slots: require index parameter
			for (baseName => indexedList in indexedSlotGroups) {
				final indexCases:Array<Case> = [];
				for (entry in indexedList) {
					indexCases.push({
						values: [macro $v{entry.index}],
						expr: shownSlotReturn(slotFieldsByKey.get("_slotHandle_" + identPart(baseName) + "_" + entry.index)),
					});
				}
				final notFoundMsg = 'Slot "$baseName" index ';
				final indexSwitch:Expr = {
					expr: ESwitch(macro index, indexCases, macro throw new bh.multianim.BuilderError($v{notFoundMsg} + index + ' not found')),
					pos: pos,
				};
				bodyExprs.push(macro if (name == $v{baseName}) {
					if (index == null)
						throw new bh.multianim.BuilderError('Slot "' + $v{baseName} + '" is indexed — use getSlot("' + $v{baseName} + '", index)');
					$indexSwitch;
				});
			}

			// Handle non-indexed slots: reject index parameter
			for (ns in namedSlots) {
				final returnExpr = shownSlotReturn(slotFieldsByKey.get("_slotHandle_" + identPart(ns.name)));
				bodyExprs.push(macro if (name == $v{ns.name}) {
					if (index != null)
						throw new bh.multianim.BuilderError('Slot "' + $v{ns.name} + '" is not indexed — use getSlot("' + $v{ns.name} + '") without index');
					$returnExpr;
				});
			}

			// Before throwing, try runtime sinks (slots declared inside @switch arms or param-dep repeat bodies).
			if (sinkFields.length > 0) {
				for (sf in sinkFields) {
					bodyExprs.push(macro {
						final _r = $p{["this", sf]}.findSlot(name, index, indexY);
						if (_r != null) return _r;
					});
				}
			}
			bodyExprs.push(macro throw new bh.multianim.BuilderError('Slot "' + name + '" not found'));
			instanceFields.push(makeMethod("getSlot", bodyExprs, [
				{name: "name", type: macro :String},
				{name: "index", opt: true, type: macro :Null<Int>},
				{name: "indexY", opt: true, type: macro :Null<Int>},
			], macro :bh.multianim.MultiAnimBuilder.SlotHandle, [APublic], pos));
		} else if (sinkFields.length > 0) {
			// No static slots but there are runtime sinks — generate a sink-only dispatcher.
			final bodyExprs:Array<Expr> = [];
			for (sf in sinkFields) {
				bodyExprs.push(macro {
					final _r = $p{["this", sf]}.findSlot(name, index, indexY);
					if (_r != null) return _r;
				});
			}
			bodyExprs.push(macro throw new bh.multianim.BuilderError('Slot "' + name + '" not found'));
			instanceFields.push(makeMethod("getSlot", bodyExprs, [
				{name: "name", type: macro :String},
				{name: "index", opt: true, type: macro :Null<Int>},
				{name: "indexY", opt: true, type: macro :Null<Int>},
			], macro :bh.multianim.MultiAnimBuilder.SlotHandle, [APublic], pos));
		}

		// Existence companion to getSlot — mirrors BuilderResult.hasSlot: exact kind+index match
		// required, never throws (returns false on any miss, including index/kind mismatch). Generated
		// whenever getSlot is (static slots OR runtime sinks present).
		if (slotEntries.length > 0 || sinkFields.length > 0) {
			final hasSlotExprs:Array<Expr> = [];
			// Non-indexed slots: match only when both index params are null.
			for (ns in namedSlots) {
				hasSlotExprs.push(macro if (name == $v{ns.name} && index == null && indexY == null) return true);
			}
			// 1D indexed slots: match when index is supplied (indexY null) and equals a present entry.
			for (baseName => indexedList in indexedSlotGroups) {
				for (entry in indexedList) {
					hasSlotExprs.push(macro if (name == $v{baseName} && index != null && indexY == null && index == $v{entry.index}) return true);
				}
			}
			// 2D indexed slots: match when both index params are supplied and equal a present entry.
			for (baseName => indexedList in indexed2DSlotGroups) {
				for (entry in indexedList) {
					hasSlotExprs.push(macro if (name == $v{baseName} && index != null && indexY != null && index == $v{entry.indexX} && indexY == $v{entry.indexY}) return true);
				}
			}
			// Runtime sinks (slots declared in @switch arms or param-dependent repeat bodies).
			// SwitchArmResults.hasSlot is non-throwing, preserving the never-throw contract.
			for (sf in sinkFields) {
				hasSlotExprs.push(macro if ($p{["this", sf]}.hasSlot(name, index, indexY)) return true);
			}
			hasSlotExprs.push(macro return false);
			instanceFields.push(makeMethod("hasSlot", hasSlotExprs, [
				{name: "name", type: macro :String},
				{name: "index", opt: true, type: macro :Null<Int>},
				{name: "indexY", opt: true, type: macro :Null<Int>},
			], macro :Bool, [APublic], pos));
		}

		// 8b3. Runtime lookup for indexed names declared inside lazily-built bodies (@switch arms or
		// param-dependent repeats). Generated when at least one such sink exists in the programmable.
		// Falls back to iterating the sinks since these names are not known at compile time.
		if (sinkFields.length > 0) {
			// getUpdatable(name:String):Null<h2d.Object>
			{
				final body:Array<Expr> = [];
				for (sf in sinkFields) {
					body.push(macro {
						final _r = $p{["this", sf]}.findUpdatable(name);
						if (_r != null) return _r;
					});
				}
				body.push(macro throw new bh.multianim.BuilderError('Name "' + name + '" not found'));
				instanceFields.push(makeMethod("getUpdatable", body,
					[{name: "name", type: macro :String}],
					macro :h2d.Object, [APublic], pos));
			}
			// getUpdatableByIndex(name:String, index:Int):Null<h2d.Object>
			{
				final body:Array<Expr> = [];
				for (sf in sinkFields) {
					body.push(macro {
						final _r = $p{["this", sf]}.findUpdatableByIndex(name, index);
						if (_r != null) return _r;
					});
				}
				body.push(macro throw new bh.multianim.BuilderError('Name "' + name + ' ' + index + '" not found'));
				instanceFields.push(makeMethod("getUpdatableByIndex", body,
					[{name: "name", type: macro :String}, {name: "index", type: macro :Int}],
					macro :h2d.Object, [APublic], pos));
			}
			// getUpdatable2D(name:String, x:Int, y:Int):Null<h2d.Object>
			{
				final body:Array<Expr> = [];
				for (sf in sinkFields) {
					body.push(macro {
						final _r = $p{["this", sf]}.findUpdatable2D(name, x, y);
						if (_r != null) return _r;
					});
				}
				body.push(macro throw new bh.multianim.BuilderError('Name "' + name + ' ' + x + ' ' + y + '" not found'));
				instanceFields.push(makeMethod("getUpdatable2D", body,
					[{name: "name", type: macro :String}, {name: "x", type: macro :Int}, {name: "y", type: macro :Int}],
					macro :h2d.Object, [APublic], pos));
			}
			// Companions of the three lookups: answer, never throw (API-4)
			{
				final body:Array<Expr> = [];
				for (sf in sinkFields)
					body.push(macro if ($p{["this", sf]}.findUpdatable(name) != null) return true);
				body.push(macro return false);
				instanceFields.push(makeMethod("hasName", body, [{name: "name", type: macro :String}], macro :Bool, [APublic], pos));
				instanceFields.push(makeMethod("hasNameByIndex", [macro return hasName(name + " " + index)],
					[{name: "name", type: macro :String}, {name: "index", type: macro :Int}], macro :Bool, [APublic], pos));
			}
		}

		// 8d. DynamicRef accessors (on instance). Several lookup keys can share one
		// `_comp_<programmableRef>` field — e.g. a `#name`-labeled ref and an unnamed sibling
		// both targeting the same programmable — so declare each distinct field only once.
		final declaredCompFields = new Map<String, Bool>();
		for (refName => refEntry in dynamicRefFields) {
			if (declaredCompFields.exists(refEntry.resultField)) continue;
			// A named site's per-site field is declared with the literal site fields below
			if (StringTools.startsWith(refEntry.resultField, "_dynref_lit_")) continue;
			declaredCompFields.set(refEntry.resultField, true);
			instanceFields.push(makeField(refEntry.resultField, FVar(macro :bh.multianim.MultiAnimBuilder.BuilderResult, null), [APrivate], pos));
		}
		// Dynamic name ref fields: container, current name, and result
		for (nameRefEntry in dynamicNameRefFields) {
			final fn = nameRefEntry.fieldName;
			instanceFields.push(makeField("_dynref_" + fn, FVar(macro :bh.multianim.MultiAnimBuilder.BuilderResult, null), [APrivate], pos));
			instanceFields.push(makeField("_dynref_container_" + fn, FVar(macro :h2d.Object, null), [APrivate], pos));
			instanceFields.push(makeField("_dynref_name_" + fn, FVar(macro :String, null), [APrivate], pos));
		}
		// Literal-name dynamicRef per-site BuilderResult fields. Needed so the forwarded-param
		// updater targets THIS site's child, not whichever sibling happened to be built last
		// into the shared `_comp_<programmableRef>` lookup field.
		for (fn in literalDynamicRefSiteFields) {
			instanceFields.push(makeField("_dynref_lit_" + fn, FVar(macro :bh.multianim.MultiAnimBuilder.BuilderResult, null), [APrivate], pos));
		}
		// A rebuilt staticRef's target and arguments as last built: an update that changes none of
		// them (the constructor's full pass, a batch naming two of its params) builds nothing.
		for (fn in staticRefRebuildFields) {
			instanceFields.push(makeField("_sref_vals_" + fn, FVar(macro :Array<Dynamic>, null), [APrivate], pos));
		}
		// A dynamicRef's forwarded arguments as last sent to its child: an update sends only those whose
		// value changed, so a value set on the child itself stays until its own argument changes
		for (fn in dynamicRefSentFields) {
			instanceFields.push(makeField("_dynref_sent_" + fn, FVar(macro :Null<Map<String, Dynamic>>, null), [APrivate], pos));
		}
		final hasDynamicRefs = Lambda.count(dynamicRefFields) > 0 || Lambda.count(indexedDynamicRefFields) > 0 || dynamicNameRefFields.length > 0;
		// A parameterized slot keeps the dynamicRefs of its body in its own registry (the builder keeps
		// them with the result's): getDynamicRef, hasDynamicRef and getDynamicRefKeys ask its handle
		final hasParamSlots = Lambda.exists(slotEntries, e -> e.hasParams);
		// @switch arms and param-dependent repeat bodies both register dynamicRefs into a runtime
		// sink rather than a static field, so generate the dispatcher (with a sink fallthrough) even
		// when there are no static refs — otherwise a programmable whose only dynamicRef lives in a
		// switch arm has no getDynamicRef method at all.
		if (hasDynamicRefs || sinkFields.length > 0 || hasParamSlots) {
			final getDynRefExprs:Array<Expr> = [];
			// Static name refs + indexed "base idx" keys: direct switch. Keys are unique across both
			// maps, so they fold into one switch on `name`.
			if (Lambda.count(dynamicRefFields) > 0 || Lambda.count(indexedDynamicRefFields) > 0) {
				final refCases:Array<Case> = [];
				for (refName => refEntry in dynamicRefFields) {
					if (refEntry.count > 1) {
						// Unnamed sibling sites collide on this key — throw at lookup like
						// BuilderResult.getDynamicRef instead of silently returning the
						// last-built site (the shared field is last-writer-wins).
						final collisionMsg = "getDynamicRef(\"" + refName + "\"): " + refEntry.count
							+ " unnamed dynamicRef sites collide on this key — use #name dynamicRef(...) or #name[$i] dynamicRef(...) to disambiguate, then fetch each by its explicit name.";
						refCases.push({
							values: [macro $v{refName}],
							expr: macro throw new bh.multianim.BuilderError($v{collisionMsg}),
						});
					} else if (refEntry.alternatives.length > 1) {
						// One #name in mutually exclusive arms: the shown site's result
						final checks:Array<Expr> = [];
						for (alt in refEntry.alternatives)
							checks.push(macro {
								final _r = $p{["this", alt]};
								if (_r != null && _r.object != null && bh.multianim.LiveProgrammable.LiveProgrammableTools.isDrawnUnder(_r.object, this))
									return _r;
							});
						checks.push(macro return $p{["this", refEntry.alternatives[0]]});
						refCases.push({
							values: [macro $v{refName}],
							expr: macro $b{checks},
						});
					} else {
						refCases.push({
							values: [macro $v{refName}],
							expr: macro return $p{["this", refEntry.resultField]},
						});
					}
				}
				for (refKey => resultField in indexedDynamicRefFields) {
					refCases.push({
						values: [macro $v{refKey}],
						expr: macro return $p{["this", resultField]},
					});
				}
				getDynRefExprs.push({
					expr: ESwitch(macro name, refCases, null),
					pos: pos,
				});
			}
			// Dynamic name refs: an explicit #name is the stable lookup key (matching the
			// builder's resolveDynamicRefKey); only unnamed sites match the live template name.
			// A #name shared by sites in exclusive arms answers with the shown site's result.
			final sharedNameFields = new Map<String, Array<String>>();
			for (nameRefEntry in dynamicNameRefFields) {
				final key = nameRefEntry.explicitName;
				if (key == null) continue;
				final arr = sharedNameFields.get(key);
				if (arr == null) sharedNameFields.set(key, ["_dynref_" + nameRefEntry.fieldName]);
				else arr.push("_dynref_" + nameRefEntry.fieldName);
			}
			final sharedNameDone = new Map<String, Bool>();
			for (nameRefEntry in dynamicNameRefFields) {
				final fn = nameRefEntry.fieldName;
				if (nameRefEntry.explicitName != null) {
					final keyLit = nameRefEntry.explicitName;
					final alternatives = sharedNameFields.get(keyLit);
					if (alternatives.length > 1) {
						if (sharedNameDone.exists(keyLit)) continue;
						sharedNameDone.set(keyLit, true);
						final checks:Array<Expr> = [];
						for (alt in alternatives)
							checks.push(macro {
								final _r = $p{["this", alt]};
								if (_r != null && _r.object != null && bh.multianim.LiveProgrammable.LiveProgrammableTools.isDrawnUnder(_r.object, this))
									return _r;
							});
						checks.push(macro return $p{["this", alternatives[0]]});
						getDynRefExprs.push(macro if (name == $v{keyLit}) $b{checks});
						continue;
					}
					getDynRefExprs.push(macro {
						if (name == $v{keyLit})
							return $p{["this", "_dynref_" + fn]};
					});
				} else {
					getDynRefExprs.push(macro {
						if (name == $p{["this", "_dynref_name_" + fn]})
							return $p{["this", "_dynref_" + fn]};
					});
				}
			}
			// Runtime sinks (@switch arms + param-dependent repeat bodies): dynamicRefs declared
			// inside a lazily-built body. Mirrors the getSlot / getUpdatable* dispatchers above.
			for (sf in sinkFields) {
				getDynRefExprs.push(macro {
					final _r = $p{["this", sf]}.findDynamicRef(name);
					if (_r != null) return _r;
				});
			}
			if (hasParamSlots)
				getDynRefExprs.push(macro for (_e in this.getSlotEntries()) {
					final _r = _e.handle.findDynamicRef(name);
					if (_r != null) return _r;
				});
			getDynRefExprs.push(macro throw new bh.multianim.BuilderError('DynamicRef "' + name + '" not found'));
			instanceFields.push(makeMethod("getDynamicRef", getDynRefExprs, [{name: "name", type: macro :String}],
				macro :bh.multianim.MultiAnimBuilder.BuilderResult, [APublic], pos));

			// Convenience for indexed #name[$i] dynamicRefs — resolves the "name idx" key.
			// Mirrors BuilderResult.getDynamicRefByIndex (MultiAnimBuilder.hx).
			instanceFields.push(makeMethod("getDynamicRefByIndex",
				[macro return this.getDynamicRef(name + " " + index)],
				[{name: "name", type: macro :String}, {name: "index", type: macro :Int}],
				macro :bh.multianim.MultiAnimBuilder.BuilderResult, [APublic], pos));

			// Existence companion to getDynamicRef — mirrors BuilderResult.hasDynamicRef (never throws),
			// consulting the same sources as the dispatcher above so presence and lookup stay in sync.
			final hasDynRefExprs:Array<Expr> = [];
			if (Lambda.count(dynamicRefFields) > 0 || Lambda.count(indexedDynamicRefFields) > 0) {
				final refCases:Array<Case> = [];
				for (refName => _ in dynamicRefFields) {
					refCases.push({values: [macro $v{refName}], expr: macro return true});
				}
				for (refKey => _ in indexedDynamicRefFields) {
					refCases.push({values: [macro $v{refKey}], expr: macro return true});
				}
				hasDynRefExprs.push({expr: ESwitch(macro name, refCases, null), pos: pos});
			}
			for (nameRefEntry in dynamicNameRefFields) {
				final fn = nameRefEntry.fieldName;
				if (nameRefEntry.explicitName != null) {
					final keyLit = nameRefEntry.explicitName;
					hasDynRefExprs.push(macro {
						if (name == $v{keyLit})
							return true;
					});
				} else {
					hasDynRefExprs.push(macro {
						if ($p{["this", "_dynref_name_" + fn]} != null && name == $p{["this", "_dynref_name_" + fn]})
							return true;
					});
				}
			}
			for (sf in sinkFields) {
				hasDynRefExprs.push(macro if ($p{["this", sf]}.hasDynamicRef(name)) return true);
			}
			if (hasParamSlots)
				hasDynRefExprs.push(macro for (_e in this.getSlotEntries()) if (_e.handle.hasDynamicRef(name)) return true);
			hasDynRefExprs.push(macro return false);
			instanceFields.push(makeMethod("hasDynamicRef", hasDynRefExprs, [{name: "name", type: macro :String}],
				macro :Bool, [APublic], pos));
		}

		// ==================== LiveProgrammable implementation ====================
		// What a tool sees of a built programmable, the same for this instance as for a
		// BuilderResult (bh.multianim.LiveProgrammable): its named elements and where each is
		// drawn, its slots, its dynamicRefs, its parameter values. Static declarations are known
		// here; what @switch arms and param-dependent repeats build at runtime is read from the
		// sinks. Keys take the builder's names-map form ("name", "name idx", "name ix iy").
		instanceFields.push(makeMethod("getRoot", [macro return this], [], macro :h2d.Object, [APublic], pos));
		instanceFields.push(makeMethod("getProgrammableName", [macro return $v{currentProgrammableName}], [],
			macro :String, [APublic], pos));

		// getNamedKeys(): a plain name always (an unmatched @() arm's object is out of the scene
		// graph but still a key of the builder's names map); an indexed entry only while attached,
		// like get_name(index) and the builder, which registers names for materialized entries only.
		// An indexed name's base key ("pip" beside "pip 0", "pip 1") is present while any entry is,
		// as the builder keeps every entry under the base key too.
		{
			final body:Array<Expr> = [macro final _keys:Array<String> = []];
			for (nm => fieldsList in namedElements) {
				if (indexedNamedElements.exists(nm) || indexed2DNamedElements.exists(nm)) {
					var anyAttached:Expr = macro false;
					for (f in fieldsList) {
						final fieldRef = macro $p{["this", f]};
						anyAttached = macro $anyAttached || ($fieldRef != null && $fieldRef.parent != null);
					}
					body.push(macro if ($anyAttached) _keys.push($v{nm}));
					continue;
				}
				body.push(macro _keys.push($v{nm}));
			}
			for (nm => indexedList in indexedNamedElements) {
				for (entry in indexedList) {
					final fieldRef = macro $p{["this", entry.fieldName]};
					final key = nm + " " + entry.index;
					// (an index in mutually exclusive arms has a site an arm: one key)
					body.push(macro if ($fieldRef != null && $fieldRef.parent != null && _keys.indexOf($v{key}) < 0) _keys.push($v{key}));
				}
			}
			for (nm => indexedList in indexed2DNamedElements) {
				for (entry in indexedList) {
					final fieldRef = macro $p{["this", entry.fieldName]};
					final key = nm + " " + entry.indexX + " " + entry.indexY;
					body.push(macro if ($fieldRef != null && $fieldRef.parent != null) _keys.push($v{key}));
				}
			}
			for (sf in sinkFields)
				body.push(macro for (_k in $p{["this", sf]}.namedKeys()) if (_keys.indexOf(_k) < 0) _keys.push(_k));
			body.push(macro return _keys);
			instanceFields.push(makeMethod("getNamedKeys", body, [], macro :Array<String>, [APublic], pos));
		}

		// getNamedDrawn(name, ?index, ?indexY): the object of the name that is visible under this
		// root — of several @() arms, the matching one. Static fields first, then the sinks. Asked
		// by base name alone, an indexed name answers its first drawn entry (namedElements holds
		// every entry under the base name, as the builder's names map does).
		{
			final body:Array<Expr> = [];
			for (nm => fieldsList in namedElements) {
				final checks:Array<Expr> = [];
				for (f in fieldsList) {
					final fieldRef = macro $p{["this", f]};
					checks.push(macro if ($fieldRef != null
						&& bh.multianim.LiveProgrammable.LiveProgrammableTools.isDrawnUnder($fieldRef, this)) return $fieldRef);
				}
				body.push(macro if (name == $v{nm} && index == null && indexY == null) $b{checks});
			}
			for (nm => indexedList in indexedNamedElements) {
				final checks:Array<Expr> = [];
				for (entry in indexedList) {
					final fieldRef = macro $p{["this", entry.fieldName]};
					checks.push(macro if (index == $v{entry.index} && $fieldRef != null
						&& bh.multianim.LiveProgrammable.LiveProgrammableTools.isDrawnUnder($fieldRef, this)) return $fieldRef);
				}
				body.push(macro if (name == $v{nm} && index != null && indexY == null) $b{checks});
			}
			for (nm => indexedList in indexed2DNamedElements) {
				final checks:Array<Expr> = [];
				for (entry in indexedList) {
					final fieldRef = macro $p{["this", entry.fieldName]};
					checks.push(macro if (index == $v{entry.indexX} && indexY == $v{entry.indexY} && $fieldRef != null
						&& bh.multianim.LiveProgrammable.LiveProgrammableTools.isDrawnUnder($fieldRef, this)) return $fieldRef);
				}
				body.push(macro if (name == $v{nm} && index != null && indexY != null) $b{checks});
			}
			if (sinkFields.length > 0) {
				body.push(macro final _key = bh.multianim.LiveProgrammable.LiveProgrammableTools.namedKey(name, index, indexY));
				for (sf in sinkFields) {
					body.push(macro for (_o in $p{["this", sf]}.namedObjects(_key))
						if (bh.multianim.LiveProgrammable.LiveProgrammableTools.isDrawnUnder(_o, this)) return _o);
				}
			}
			body.push(macro return null);
			instanceFields.push(makeMethod("getNamedDrawn", body, [
				{name: "name", type: macro :String},
				{name: "index", opt: true, type: macro :Null<Int>},
				{name: "indexY", opt: true, type: macro :Null<Int>},
			], macro :Null<h2d.Object>, [APublic], pos));
		}

		// 8e. 3D views: getView3D(name, ?index, ?indexY) and getModel3D(…), as a BuilderResult's. Every view
		// built under the name (an arm's, a turn of a repeat's, drawn now or not) is gathered, and
		// `View3D.drawnOf` picks among them as the builder's does: the one drawn, else the first in the
		// screen's tree, else the first. So a screen that is hidden, or not shown yet, gives its views too.
		if (subtreeHasView3D(rootNode) || subtreeHasModel3D(rootNode)) {
			final isView = (f:String) -> view3DFields.indexOf(f) >= 0 || model3DFields.indexOf(f) >= 0;
			final body:Array<Expr> = [macro final _out:Array<h2d.Object> = []];
			for (nm => fieldsList in namedElements) {
				final adds:Array<Expr> = [];
				for (f in fieldsList)
					if (isView(f)) {
						final fieldRef = macro $p{["this", f]};
						adds.push(macro if ($fieldRef != null) _out.push($fieldRef));
					}
				if (adds.length > 0)
					body.push(macro if (name == $v{nm} && index == null && indexY == null) $b{adds});
			}
			for (nm => indexedList in indexedNamedElements) {
				final adds:Array<Expr> = [];
				for (entry in indexedList)
					if (isView(entry.fieldName)) {
						final fieldRef = macro $p{["this", entry.fieldName]};
						adds.push(macro if (index == $v{entry.index} && $fieldRef != null) _out.push($fieldRef));
					}
				if (adds.length > 0)
					body.push(macro if (name == $v{nm} && index != null && indexY == null) $b{adds});
			}
			for (nm => indexedList in indexed2DNamedElements) {
				final adds:Array<Expr> = [];
				for (entry in indexedList)
					if (isView(entry.fieldName)) {
						final fieldRef = macro $p{["this", entry.fieldName]};
						adds.push(macro if (index == $v{entry.indexX} && indexY == $v{entry.indexY} && $fieldRef != null) _out.push($fieldRef));
					}
				if (adds.length > 0)
					body.push(macro if (name == $v{nm} && index != null && indexY != null) $b{adds});
			}
			if (sinkFields.length > 0) {
				body.push(macro final _key = bh.multianim.LiveProgrammable.LiveProgrammableTools.namedKey(name, index, indexY));
				for (sf in sinkFields)
					body.push(macro for (_o in $p{["this", sf]}.namedObjects(_key)) _out.push(_o));
			}
			body.push(macro return _out);
			final args:Array<FunctionArg> = [
				{name: "name", type: macro :String},
				{name: "index", opt: true, type: macro :Null<Int>},
				{name: "indexY", opt: true, type: macro :Null<Int>},
			];
			instanceFields.push(makeMethod("_views3DBuilt", body, args, macro :Array<h2d.Object>, [APrivate], pos));
			if (subtreeHasView3D(rootNode))
				instanceFields.push(makeMethod("getView3D", [
					(macro final _v = bh.ui.View3D.drawnOf(this._views3DBuilt(name, index, indexY), this)),
					(macro if (_v != null) return _v),
					(macro throw bh.multianim.BuilderError.of('"' + bh.multianim.LiveProgrammable.LiveProgrammableTools.namedKey(name, index, indexY)
						+ '" is no view3d element', "view3d"))
				], args, macro :bh.ui.View3D, [APublic], pos));
			if (subtreeHasModel3D(rootNode))
				instanceFields.push(makeMethod("getModel3D", [
					(macro final _v = bh.multianim.MultiAnimBuilder.asModelView3D(bh.ui.View3D.drawnOf(this._views3DBuilt(name, index, indexY), this))),
					(macro if (_v != null) return _v),
					(macro throw bh.multianim.BuilderError.of('"' + bh.multianim.LiveProgrammable.LiveProgrammableTools.namedKey(name, index, indexY)
						+ '" is no model3d element', "model3d"))
				], args, macro :bh.ui.ModelView3D, [APublic], pos));
		}

		// getSlotEntries(): every static slot whose handle was built, then what the sinks hold.
		{
			final body:Array<Expr> = [
				macro final _out:Array<{key:bh.multianim.MultiAnimBuilder.SlotKey, handle:bh.multianim.MultiAnimBuilder.SlotHandle}> = []
			];
			for (entry in slotEntries) {
				final handleRef = macro $p{["this", entry.handleField]};
				final keyExpr:Expr = switch entry.key {
					case Named(n): macro bh.multianim.MultiAnimBuilder.SlotKey.Named($v{n});
					case Indexed(n, i): macro bh.multianim.MultiAnimBuilder.SlotKey.Indexed($v{n}, $v{i});
					case Indexed2D(n, ix, iy): macro bh.multianim.MultiAnimBuilder.SlotKey.Indexed2D($v{n}, $v{ix}, $v{iy});
				};
				body.push(macro if ($handleRef != null) _out.push({key: $keyExpr, handle: $handleRef}));
			}
			for (sf in sinkFields)
				body.push(macro for (_e in $p{["this", sf]}.slotEntries()) _out.push(_e));
			body.push(macro return _out);
			instanceFields.push(makeMethod("getSlotEntries", body, [],
				macro :Array<{key:bh.multianim.MultiAnimBuilder.SlotKey, handle:bh.multianim.MultiAnimBuilder.SlotHandle}>, [APublic], pos));
		}

		// getDynamicRefKeys(): every key getDynamicRef answers to, as far as a result was built.
		{
			final body:Array<Expr> = [macro final _out:Array<String> = []];
			for (refName => refEntry in dynamicRefFields)
				body.push(macro if ($p{["this", refEntry.resultField]} != null && _out.indexOf($v{refName}) < 0) _out.push($v{refName}));
			for (refKey => resultField in indexedDynamicRefFields)
				body.push(macro if ($p{["this", resultField]} != null && _out.indexOf($v{refKey}) < 0) _out.push($v{refKey}));
			for (nameRefEntry in dynamicNameRefFields) {
				final fn = nameRefEntry.fieldName;
				if (nameRefEntry.explicitName != null) {
					final keyLit = nameRefEntry.explicitName;
					body.push(macro if ($p{["this", "_dynref_" + fn]} != null && _out.indexOf($v{keyLit}) < 0) _out.push($v{keyLit}));
				} else {
					final liveName = macro $p{["this", "_dynref_name_" + fn]};
					body.push(macro if ($liveName != null && _out.indexOf($liveName) < 0) _out.push($liveName));
				}
			}
			for (sf in sinkFields)
				body.push(macro for (_k in $p{["this", sf]}.dynamicRefKeys()) if (_out.indexOf(_k) < 0) _out.push(_k));
			// a parameterized slot's own (the builder keeps those with the result's refs)
			if (hasParamSlots)
				body.push(macro for (_e in this.getSlotEntries()) for (_k in _e.handle.dynamicRefKeys()) if (_out.indexOf(_k) < 0) _out.push(_k));
			body.push(macro return _out);
			instanceFields.push(makeMethod("getDynamicRefKeys", body, [], macro :Array<String>, [APublic], pos));
		}

		// getDynamicRefResults(): every dynamicRef child built, one per site (sites sharing a key too)
		{
			final body:Array<Expr> = [macro final _out:Array<bh.multianim.MultiAnimBuilder.BuilderResult> = []];
			for (fn in literalDynamicRefSiteFields)
				body.push(macro if ($p{["this", "_dynref_lit_" + fn]} != null) _out.push($p{["this", "_dynref_lit_" + fn]}));
			for (nameRefEntry in dynamicNameRefFields)
				body.push(macro if ($p{["this", "_dynref_" + nameRefEntry.fieldName]} != null) _out.push($p{["this", "_dynref_" + nameRefEntry.fieldName]}));
			for (sf in sinkFields)
				body.push(macro for (_r in $p{["this", sf]}.dynamicRefResults()) _out.push(_r));
			// a parameterized slot's own (the builder keeps those with the result's refs)
			body.push(macro for (_e in this.getSlotEntries()) for (_r in _e.handle.dynamicRefResults()) _out.push(_r));
			body.push(macro return _out);
			instanceFields.push(makeMethod("getDynamicRefResults", body, [], macro :Array<bh.multianim.MultiAnimBuilder.BuilderResult>, [APublic], pos));
		}

		// getParameterValues(): the backing fields in the builder's plain form — an enum as its
		// value's name, a bool as 1/0 (the builder resolves `bool` to Value(1)/Value(0)), a tile
		// left out (no plain form).
		{
			final body:Array<Expr> = [macro final _out = new Map<String, Dynamic>()];
			for (pName in paramNames) {
				final def = paramDefs.get(pName);
				final fieldRef = macro $p{["this", "_" + pName]};
				final valueExpr:Null<Expr> = switch def.type {
					case PPTEnum(values):
						final namesArray:Expr = {expr: EArrayDecl(values.map(v -> macro $v{v})), pos: pos};
						macro ($fieldRef >= 0 && $fieldRef < $v{values.length} ? ($namesArray[$fieldRef] : Dynamic) : null);
					case PPTTile: null;
					default: macro ($fieldRef : Dynamic);
				};
				if (valueExpr != null)
					body.push(macro {
						final _v:Dynamic = $valueExpr;
						if (_v != null)
							_out.set($v{pName}, _v);
					});
			}
			body.push(macro return _out);
			instanceFields.push(makeMethod("getParameterValues", body, [], macro :Map<String, Dynamic>, [APublic], pos));
		}

		// Dev builds: the instance is on the loader's ReloadableRegistry while its root is in the
		// scene (and from construction until first removed), so the DevBridge lists it beside the
		// BuilderResults. Hot reload never touches it — a compiled tree cannot reload.
		if (Context.defined("MULTIANIM_DEV")) {
			instanceFields.push(makeField("_liveHandle",
				FVar(macro :Null<bh.multianim.dev.HotReload.LiveInstanceHandle>, macro null), [APrivate], pos));
			instanceFields.push(makeMethod("onAdd", [
				macro super.onAdd(),
				macro if (this._liveHandle != null) this._liveHandle.registry.attachLive(this._liveHandle),
			], [], macro :Void, [AOverride], pos));
			instanceFields.push(makeMethod("onRemove", [
				macro super.onRemove(),
				macro if (this._liveHandle != null) this._liveHandle.registry.detachLive(this._liveHandle),
			], [], macro :Void, [AOverride], pos));
		}

		// ============ Factory class fields (extends ProgrammableBuilder) ============

		// Static inline enum constants (e.g. Hover = 0, Pressed = 1, Normal = 2)
		generateEnumConstants(factoryFields, pos);

		// Factory constructor (just resourceLoader)
		final factoryCtor:Array<Expr> = [macro super(resourceLoader)];
		factoryFields.push(makeMethod("new", factoryCtor, [{name: "resourceLoader", type: macro :bh.base.ResourceLoader}], null, [APublic], pos));

		// Factory create() — loads builder, creates new instance, returns it
		factoryFields.push(generateFactoryCreate(pos));

		// Factory createFrom() — struct-based named parameters alternative
		factoryFields.push(generateFactoryCreateFrom(pos));

		// Generate path/curve/animatedPath factory methods from sibling root nodes
		if (allParsedNodes != null) {
			for (nodeName => node in allParsedNodes) {
				switch (node.type) {
					case PATHS(pathsDef):
						generatePathsFactoryMethods(pathsDef, factoryFields, pos);
					case ANIMATED_PATH(apDef):
						generateAnimatedPathFactoryMethod(nodeName, apDef, factoryFields, pos);
					case CURVES(curvesDef):
						generateCurvesFactoryMethods(curvesDef, factoryFields, pos);
					default:
				}
			}
		}

		return {instanceFields: instanceFields, factoryFields: factoryFields};
	}

	// ==================== Node Processing ====================

	static function processChildren(children:Array<Node>, parentField:String, fields:Array<Field>, ctorExprs:Array<Expr>, siblingConditions:Array<{node:Node, fieldName:String}>, pos:Position):Void {
		var siblings:Array<{node:Node, fieldName:String}> = if (siblingConditions != null) siblingConditions else [];
		for (child in children) {
			processNode(child, parentField, fields, ctorExprs, siblings, pos);
		}
	}

	/** What an element's code may have registered beyond its own field, visibility and updates: when
	 *  any of it changed while the element was made, it is not deferred (what registered it reads
	 *  the field at create or from outside the visibility pass). */
	static function deferralGuard():String {
		var named = 0;
		for (l in namedElements) named += l.length;
		var indexed = 0;
		for (l in indexedNamedElements) indexed += l.length;
		for (l in indexed2DNamedElements) indexed += l.length;
		return [
			named, indexed, slotEntries.length, switchUpdateEntries.length, switchSinkFields.length, repeatSinkFields.length,
			Lambda.count(dynamicRefFields), dynamicNameRefFields.length, literalDynamicRefSiteFields.length,
			staticRefRebuildFields.length, Lambda.count(indexedDynamicRefFields), hexLayoutFieldCount, repeatRebuildEntries.length,
			applyEntries.length, tileGroupCounter, particlesCounter, Lambda.count(generatedStyleSetters),
			Lambda.count(generatedImageSetters), needsLayoutAlign ? 1 : 0, hasBuilderParameterPlaceholders ? 1 : 0
		].join(",");
	}

	/** A subtree whose kinds keep no state outside their fields: one that may be built on its first show. */
	static function deferrableSubtree(node:Node):Bool {
		final kindOk = switch node.type {
			case BITMAP(_, _, _) | TEXT(_) | RICHTEXT(_) | NINEPATCH(_, _, _, _, _, _, _) | GRAPHICS(_) | PIXELS(_) | POINT | LAYERS
				| MASK(_, _) | FLOW(_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _) | SPACER(_, _)
				| STATEANIM(_, _, _, _) | STATEANIM_CONSTRUCT(_, _, _) | STATIC_REF(_, _, _) | PLACEHOLDER(_, _) | INTERACTIVE(_, _, _, _, _)
				| FINAL_VAR(_, _):
				true;
			default: false;
		}
		if (!kindOk)
			return false;
		if (node.children != null)
			for (c in node.children)
				if (!deferrableSubtree(c))
					return false;
		return true;
	}

	static function processNode(node:Node, parentField:String, fields:Array<Field>, ctorExprs:Array<Expr>, siblings:Array<{node:Node, fieldName:String}>, pos:Position):Void {
		currentProcessingNode = node;
		// Handle REPEAT/REPEAT2D specially — they unroll or pool children
		switch (node.type) {
			case REPEAT(varName, repeatType):
				processRepeat(node, varName, repeatType, parentField, fields, ctorExprs, siblings, pos);
				return;
			case REPEAT2D(varNameX, varNameY, repeatTypeX, repeatTypeY):
				processRepeat2D(node, varNameX, varNameY, repeatTypeX, repeatTypeY, parentField, fields, ctorExprs, siblings, pos);
				return;
			// A @switch, an unconditional apply and a @final are unconditional siblings: like any
			// other they end an @()/@else chain, so a @default after them starts a fresh one
			// (builder parity: every NoConditional sibling resets the chain)
			case SWITCH(paramName, arms):
				processSwitch(node, paramName, arms, parentField, fields, ctorExprs, siblings, pos);
				siblings.push({node: node, fieldName: null});
				return;
			case APPLY:
				switch (node.conditionals) {
					case NoConditional:
						processApply(node, parentField, fields, ctorExprs, pos);
						siblings.push({node: node, fieldName: null});
						return;
					default:
						processConditionalApply(node, parentField, fields, ctorExprs, siblings, pos);
						return;
				}
			case FINAL_VAR(name, expr):
				finalVarExprs.set(name, expr);
				siblings.push({node: node, fieldName: null});
				return;
			default:
		}

		final fieldName = "_e" + (elementCounter++);
		// A conditional element made in the constructor may be built on its first show instead
		// (builder parity: a hidden arm is not built, so its frames, fonts and refs are not looked up)
		final deferStart = ctorExprs.length;
		final mayDefer = ctorExprs == rootCtorExprs && !node.conditionals.match(NoConditional) && runtimeLoopVars.keys().hasNext() == false
			&& currentRepeatSinkField == null && deferrableSubtree(node);
		final guardBefore = mayDefer ? deferralGuard() : null;
		final createResult = generateCreateExpr(node, fieldName, pos);
		if (createResult == null)
			return;

		fields.push(makeField(fieldName, FVar(createResult.fieldType, null), [APrivate], pos));
		for (expr in createResult.createExprs)
			ctorExprs.push(expr);
		if (createResult.extraFields != null) {
			for (ef in createResult.extraFields)
				fields.push(ef);
		}

		// Position
		ensureHexLayoutIfNeeded(node.pos, node, fields, ctorExprs, pos);
		final posExpr = withIterationOffset(withPixelsShapes(generatePositionExpr(node.pos, fieldName, pos, node), node, fieldName), fieldName, parentField);
		if (posExpr != null)
			ctorExprs.push(posExpr);

		// Smooth: its own `smooth:` or the nearest enclosing element's, on its drawables (as the builder)
		final smoothValue = effectiveSmooth(node);
		if (smoothValue != null) {
			final smoothRef = macro $p{["this", fieldName]};
			ctorExprs.push(macro bh.base.Smooth.SmoothTools.apply($smoothRef, $v{smoothValue}));
		}

		// Scale
		if (node.scale != null) {
			final scaleExpr = rvToExpr(node.scale);
			final scaleYExpr = scaleYOf(node, macro s);
			final fieldRef = macro $p{["this", fieldName]};
			final scaleUpdateExpr = macro {
				final s = $scaleExpr;
				$fieldRef.scaleX = s;
				$fieldRef.scaleY = $scaleYExpr;
			};
			ctorExprs.push(scaleUpdateExpr);

			final scaleRefs = scaleRefsOf(node);
			if (scaleRefs.length > 0) {
				expressionUpdates.push({
					fieldName: fieldName,
					updateExpr: scaleUpdateExpr,
					paramRefs: scaleRefs,
				});
			}
		}

		// Rotation
		if (node.rotation != null) {
			final rotExpr = rvToExpr(node.rotation);
			final fieldRef = macro $p{["this", fieldName]};
			final rotUpdateExpr = macro $fieldRef.rotation = hxd.Math.degToRad($rotExpr);
			ctorExprs.push(rotUpdateExpr);

			final rotRefs = collectParamRefs(node.rotation);
			if (rotRefs.length > 0) {
				expressionUpdates.push({
					fieldName: fieldName,
					updateExpr: rotUpdateExpr,
					paramRefs: rotRefs,
				});
			}
		}

		// Alpha
		if (node.alpha != null) {
			final alphaExpr = rvToExpr(node.alpha);
			final fieldRef = macro $p{["this", fieldName]};
			final alphaUpdateExpr = macro $fieldRef.alpha = $alphaExpr;
			ctorExprs.push(alphaUpdateExpr);

			final alphaRefs = collectParamRefs(node.alpha);
			if (alphaRefs.length > 0) {
				expressionUpdates.push({
					fieldName: fieldName,
					updateExpr: alphaUpdateExpr,
					paramRefs: alphaRefs,
				});
			}
		}

		// BlendMode
		if (node.blendMode != null) {
			final fieldRef = macro $p{["this", fieldName]};
			final bmExpr:Expr = switch (node.blendMode) {
				case MBNone: macro h2d.BlendMode.None;
				case MBAlpha: macro h2d.BlendMode.Alpha;
				case MBAdd: macro h2d.BlendMode.Add;
				case MBAlphaAdd: macro h2d.BlendMode.AlphaAdd;
				case MBSoftAdd: macro h2d.BlendMode.SoftAdd;
				case MBMultiply: macro h2d.BlendMode.Multiply;
				case MBAlphaMultiply: macro h2d.BlendMode.AlphaMultiply;
				case MBErase: macro h2d.BlendMode.Erase;
				case MBScreen: macro h2d.BlendMode.Screen;
				case MBSub: macro h2d.BlendMode.Sub;
				case MBMax: macro h2d.BlendMode.Max;
				case MBMin: macro h2d.BlendMode.Min;
			};
			ctorExprs.push(macro $fieldRef.blendMode = $bmExpr);
		}

		// Tint
		if (node.tint != null) {
			final tintExpr = rvToExpr(node.tint);
			final fieldRef = macro $p{["this", fieldName]};
			final tintUpdateExpr = macro {
				final _obj = $fieldRef;
				if (Std.isOfType(_obj, h2d.Drawable)) {
					final d:h2d.Drawable = cast _obj;
					d.color.setColor($tintExpr);
				} else {
					// Mirror MultiAnimBuilder.applyExtendedFormProperties: tint maps to
					// h2d.Drawable.color; non-Drawable containers can't carry it. Fail fast.
					throw new bh.multianim.BuilderError("tint requires a Drawable target (bitmap/text/...); cannot apply to "
						+ Type.getClassName(Type.getClass(_obj)), null, "tint_requires_drawable");
				}
			};
			ctorExprs.push(tintUpdateExpr);

			// Tint expression updates: if tint has $param references, update on setter calls
			final tintRefs = collectParamRefs(node.tint);
			if (tintRefs.length > 0) {
				expressionUpdates.push({
					fieldName: fieldName,
					updateExpr: tintUpdateExpr,
					paramRefs: tintRefs,
				});
			}
		}

		// Filters
		if (node.filter != null) {
			final fieldRef = macro $p{["this", fieldName]};
			final filterExpr = generateFilterExpr(node.filter, pos, macro $fieldRef.filter);
			if (filterExpr != null) {
				ctorExprs.push(macro $fieldRef.filter = $filterExpr);

				// Filter expression updates: if filter has $param references, update on setter calls
				final filterRefs = collectFilterParamRefs(node.filter);
				if (filterRefs.length > 0) {
					expressionUpdates.push({
						fieldName: fieldName,
						updateExpr: macro $fieldRef.filter = $filterExpr,
						paramRefs: filterRefs,
					});
				}
			}
		}

		// Position expression updates: if position has $param references, add to expressionUpdates
		if (node.pos != null) {
			final posParamRefs = collectPositionParamRefs(node.pos);
			if (posParamRefs.length > 0) {
				final posUpdate = withIterationOffset(withPixelsShapes(generatePositionExpr(node.pos, fieldName, pos, node), node, fieldName), fieldName, parentField);
				if (posUpdate != null) {
					expressionUpdates.push({
						fieldName: fieldName,
						updateExpr: posUpdate,
						paramRefs: posParamRefs,
					});
				}
			}
		}

		// Create sentinel before adding conditional element to parent
		final sentinelStart = ctorExprs.length;
		final sentinelName = createSentinelIfConditional(node, parentField, fields, ctorExprs, pos);
		final sentinelEnd = ctorExprs.length;

		// Add to parent (parentField == null means add to this directly)
		final parentRef = parentField != null ? (macro $p{["this", parentField]}) : (macro this);
		final fieldRef = macro $p{["this", fieldName]};
		ctorExprs.push(emitAddToParent(parentRef, fieldRef, node.layer));

		// Set flow properties for spacer and per-element flow annotations after addChild
		var flowRestoreExpr:Null<Expr> = null;
		{
			final fp = node.flowProperties;
			final isSpacer = node.type.match(SPACER(_, _));

			if (isSpacer || fp != null) {
				if (parentField == null) {
					Context.error(isSpacer ? 'spacer used outside of flow' : 'per-element flow properties used outside of flow', pos);
				}
				final propStmts:Array<Expr> = [];
				propStmts.push(macro final _fp = Std.downcast($parentRef, h2d.Flow));
				propStmts.push(macro if (_fp == null) throw $v{isSpacer ? 'spacer used outside of flow' : 'per-element flow properties used outside of flow'});
				propStmts.push(macro final _props = _fp.getProperties($fieldRef));
				switch (node.type) {
					case SPACER(width, height):
						final wExpr = width != null ? rvToExprInt(width) : macro 0;
						final hExpr = height != null ? rvToExprInt(height) : macro 0;
						propStmts.push(macro _props.minWidth = $wExpr);
						propStmts.push(macro _props.minHeight = $hExpr);
					default:
				}
				if (fp != null) {
					if (fp.hAlign != null) propStmts.push(macro _props.horizontalAlign = ${flowAlignToExpr(fp.hAlign)});
					if (fp.vAlign != null) propStmts.push(macro _props.verticalAlign = ${flowAlignToExpr(fp.vAlign)});
					if (fp.offsetX != null) propStmts.push(macro _props.offsetX = ${rvToExprInt(fp.offsetX)});
					if (fp.offsetY != null) propStmts.push(macro _props.offsetY = ${rvToExprInt(fp.offsetY)});
					if (fp.isAbsolute) propStmts.push(macro _props.isAbsolute = true);
				}
				ctorExprs.push({expr: EBlock(propStmts), pos: pos});
				// Build restore expression for _applyVisibility (re-apply after addChildAt): Heaps'
				// Flow.removeChild drops the child's properties, so a spacer shown again needs its
				// size back as much as an element its @flow.* settings
				if (sentinelName != null) {
					final restoreProps:Array<Expr> = [];
					switch (node.type) {
						case SPACER(width, height):
							final wExpr = width != null ? rvToExprInt(width) : macro 0;
							final hExpr = height != null ? rvToExprInt(height) : macro 0;
							restoreProps.push(macro _props.minWidth = $wExpr);
							restoreProps.push(macro _props.minHeight = $hExpr);
						default:
					}
					if (fp != null) {
						if (fp.hAlign != null) restoreProps.push(macro _props.horizontalAlign = ${flowAlignToExpr(fp.hAlign)});
						if (fp.vAlign != null) restoreProps.push(macro _props.verticalAlign = ${flowAlignToExpr(fp.vAlign)});
						if (fp.offsetX != null) restoreProps.push(macro _props.offsetX = ${rvToExprInt(fp.offsetX)});
						if (fp.offsetY != null) restoreProps.push(macro _props.offsetY = ${rvToExprInt(fp.offsetY)});
						if (fp.isAbsolute) restoreProps.push(macro _props.isAbsolute = true);
					}
					final restoreStmts:Array<Expr> = [];
					restoreStmts.push(macro final _fp = Std.downcast($parentRef, h2d.Flow));
					restoreStmts.push(macro if (_fp != null) {
						final _props = _fp.getProperties($fieldRef);
						$b{restoreProps};
					});
					flowRestoreExpr = {expr: EBlock(restoreStmts), pos: pos};
				}
			}
		}

		// Named element
		switch (node.updatableName) {
			case UNTObject(name) | UNTUpdatable(name):
				if (name != null && name != "") {
					var list = namedElements.get(name);
					if (list == null) {
						list = [];
						namedElements.set(name, list);
					}
					list.push(fieldName);
				}
			case UNTIndexed(name, indexRV):
				if (name != null && name != "") {
					// Also store in regular namedElements for backward compat (get_name returns all)
					var list = namedElements.get(name);
					if (list == null) {
						list = [];
						namedElements.set(name, list);
					}
					list.push(fieldName);
					// Store indexed mapping for get_name(index) accessor
					final currentIndex = unrolledIndexOr0(node, indexRV, pos);
					var indexedList = indexedNamedElements.get(name);
					if (indexedList == null) {
						indexedList = [];
						indexedNamedElements.set(name, indexedList);
					}
					indexedList.push({index: currentIndex, fieldName: fieldName, node: node});
				}
			case UNTIndexed2D(name, indexRVX, indexRVY):
				if (name != null && name != "") {
					var list = namedElements.get(name);
					if (list == null) {
						list = [];
						namedElements.set(name, list);
					}
					list.push(fieldName);
					final currentX = unrolledIndexOr0(node, indexRVX, pos);
					final currentY = unrolledIndexOr0(node, indexRVY, pos);
					var indexedList = indexed2DNamedElements.get(name);
					if (indexedList == null) {
						indexedList = [];
						indexed2DNamedElements.set(name, indexedList);
					}
					indexedList.push({indexX: currentX, indexY: currentY, fieldName: fieldName, node: node});
				}
		}

		// Track slot containers — name comes from #name / #name[$i] prefix
		switch (node.type) {
			case SLOT(parameters, _):
				final hp = parameters != null;
				// Capture current loop variable values for parameterized slots
				final capturedLoopVars:Map<String, Int> = hp ? [for (k => v in loopVarSubstitutions) k => v] : new Map();
				switch (node.updatableName) {
					case UNTIndexed(baseName, indexRV) if (unrolledIndex(node, indexRV, pos) != null):
						final currentIndex:Int = unrolledIndex(node, indexRV, pos);
						final key:MacroSlotKey = Indexed(baseName, currentIndex);
						slotEntries.push({key: key, fieldName: fieldName, hasParams: hp, loopVars: capturedLoopVars,
							handleField: siteSlotHandleField(key, node), node: node});
					case UNTIndexed2D(baseName, indexRVX, indexRVY) if (unrolledIndex(node, indexRVX, pos) != null && unrolledIndex(node, indexRVY, pos) != null):
						final currentX:Int = unrolledIndex(node, indexRVX, pos);
						final currentY:Int = unrolledIndex(node, indexRVY, pos);
						final key:MacroSlotKey = Indexed2D(baseName, currentX, currentY);
						slotEntries.push({key: key, fieldName: fieldName, hasParams: hp, loopVars: capturedLoopVars,
							handleField: siteSlotHandleField(key, node), node: node});
					case UNTObject(name) | UNTUpdatable(name):
						final key:MacroSlotKey = Named(name);
						slotEntries.push({key: key, fieldName: fieldName, hasParams: hp, loopVars: capturedLoopVars,
							handleField: siteSlotHandleField(key, node), node: node});
					default:
						Context.warning("Slot requires a #name prefix for codegen", pos);
				}
			default:
		}

		// Track dynamicRef BuilderResult fields
		switch (node.type) {
			case DYNAMIC_REF(_, programmableRef, _):
				// An explicit `#name` prefix is the lookup key, matching the builder's
				// resolveDynamicRefKey (MultiAnimBuilder.hx). Without this the codegen path keyed
				// the ref by its target programmable name, so getDynamicRef("name") returned null.
				final explicitName = switch node.updatableName {
					case UNTObject(n) | UNTUpdatable(n) if (n != null): n;
					default: null;
				};
				// Indexed #name[$i] in a static-unrolled repeat: register the resolved "base idx" key
				// against this iteration's per-site result field, so each iteration stays addressable
				// (the shared _comp_<prog> field is last-writer-wins). Mirrors the slot path above.
				// #name[$x, $y] keys "base x y", as the builder's resolveDynamicRefKey
				final indexedKey = switch node.updatableName {
					case UNTIndexed(base, indexRV) if (unrolledIndex(node, indexRV, pos) != null):
						'$base ' + unrolledIndex(node, indexRV, pos);
					case UNTIndexed2D(base, indexRVX, indexRVY) if (unrolledIndex(node, indexRVX, pos) != null && unrolledIndex(node, indexRVY, pos) != null):
						'$base ' + unrolledIndex(node, indexRVX, pos) + ' ' + unrolledIndex(node, indexRVY, pos);
					default: null;
				};
				if (indexedKey != null) {
					// A recurring indexed dynamicRef key (e.g. #cell[$j] inside nested loops,
					// or a duplicate-value iterator) would last-writer-win in this map, silently
					// dropping the earlier iterations' refs. Reject loudly — symmetric with the
					// runtime builder's "duplicate dynamicRef name" BuilderError and the indexed
					// name (seenIndices) / slot (seenSlotFields) guards in the finalize pass.
					// One key in mutually exclusive arms (`@(state=>a) repeatable { #r[$i] … }` and
					// `@(state=>b) …`) is one #name of exclusive arms: each site keeps its own field,
					// and getDynamicRef answers with the shown one (registerDynamicRefKey).
					final siteField = "_dynref_lit_" + fieldName;
					final prevField = indexedDynamicRefFields.get(indexedKey);
					final prevSite = indexedDynamicRefSites.get(indexedKey);
					if (prevField != null && (prevSite == null || !bh.multianim.ConditionalArms.exclusive(prevSite, node)))
						Context.error('indexed dynamicRef "$indexedKey" is generated more than once with the same index — an indexed dynamicRef whose index recurs (nested loops, or a duplicate-value iterator) collides. ' + indexCollisionHint(node.updatableName), pos);
					if (prevField != null) {
						indexedDynamicRefFields.remove(indexedKey);
						indexedDynamicRefSites.remove(indexedKey);
						registerDynamicRefKey(indexedKey, prevField, true, pos, prevSite);
						registerDynamicRefKey(indexedKey, siteField, true, pos, node);
					} else if (dynamicRefFields.exists(indexedKey)) {
						// a third site: exclusive with every one so far, or a duplicate
						registerDynamicRefKey(indexedKey, siteField, true, pos, node);
					} else {
						indexedDynamicRefFields.set(indexedKey, siteField);
						indexedDynamicRefSites.set(indexedKey, node);
					}
				}
				switch programmableRef {
					case RVString(compName):
						// An explicit #name site is looked up by its own per-site field (see generateDynamicRefCreate)
						final resultField = explicitName != null ? "_dynref_lit_" + fieldName : "_comp_" + identPart(compName);
						if (indexedKey == null)
							registerDynamicRefKey(explicitName != null ? explicitName : compName, resultField, explicitName != null, pos, node);
					case RVReference(name) if (loopVarSubstitutions.exists(name)):
						// Loop variable in a static unroll: the resolved per-iteration value
						// is the target programmable name (mirrors STATIC_REF).
						final resolved = Std.string(loopVarSubstitutions.get(name));
						final resultField = explicitName != null ? "_dynref_lit_" + fieldName : "_comp_" + identPart(resolved);
						if (indexedKey == null)
							registerDynamicRefKey(explicitName != null ? explicitName : resolved, resultField, explicitName != null, pos, node);
					case RVReference(name):
						final target = fixedRefTarget(name);
						if (target == null) {
							// Dynamic-name site (a parameter, or a @final that uses one): the explicit
							// #name (when present) is the stable lookup key across template swaps — see
							// resolveDynamicRefKey (MultiAnimBuilder.hx). Explicit-name collisions are a
							// hard error there too, so reject them at macro time.
							if (explicitName != null && (dynamicRefFields.exists(explicitName)
								|| (dynamicNameExplicitKeyExists(explicitName) && !dynamicNameSitesExclusive(explicitName, node))))
								duplicateDynRefNameError(explicitName, pos);
							dynamicNameRefFields.push({fieldName: fieldName, explicitName: explicitName, node: node});
						} else {
							final resultField = explicitName != null ? "_dynref_lit_" + fieldName : "_comp_" + identPart(target);
							if (indexedKey == null)
								registerDynamicRefKey(explicitName != null ? explicitName : target, resultField, explicitName != null, pos, node);
						}
					default:
				}
			default:
		}

		// Visibility
		final visCond = generateVisibilityCondition(node, siblings, fieldName, pos);
		final visEntry:Null<VisibilityEntry> = visCond == null ? null : ({
			fieldName: fieldName, condition: visCond, paramRefs: extractConditionalParamRefs(node, siblings),
			sentinelField: sentinelName, parentField: parentField, layer: node.layer, restoreFlowPropsExpr: flowRestoreExpr
		} : VisibilityEntry);
		if (visEntry != null)
			visibilityEntries.push(visEntry);
		if (parentField != null)
			fieldParents.set(fieldName, parentField);

		siblings.push({node: node, fieldName: fieldName});

		for (update in createResult.exprUpdates)
			expressionUpdates.push(update);

		// Children. A drawable's body goes into it too (a child bitmap, an apply onto it), as the
		// builder builds the children of every element but a few
		if (createResult.isContainer || bodyGoesIntoLeaf(node)) {
			if (node.children != null && node.children.length > 0)
				processChildren(node.children, createResult.childrenParentField != null ? createResult.childrenParentField : fieldName, fields, ctorExprs,
					[], pos);
		}

		// Built on its first show: everything made for it but its sentinel goes into `_mk_<field>`, which
		// puts it right after the sentinel; the constructor calls it when the arm matches at create
		if (mayDefer && visEntry != null && sentinelName != null && deferralGuard() == guardBefore) {
			final sentinelRef = macro $p{["this", sentinelName]};
			final made:Array<Expr> = ctorExprs.slice(deferStart, sentinelStart);
			made.push(addAfterSentinelExpr(parentRef, fieldRef, sentinelRef, node.layer));
			for (e in ctorExprs.slice(sentinelEnd + 1)) made.push(e);
			final sentinelExprs = ctorExprs.slice(sentinelStart, sentinelEnd);
			ctorExprs.resize(deferStart);
			for (e in sentinelExprs) ctorExprs.push(e);
			final makeName = "_mk" + fieldName;
			// One that fails to build (a frame its sheet has not) is not left half made: the next show tries again
			final madeBlock = macro $b{made};
			fields.push(makeMethod(makeName, [
				macro try $madeBlock catch (_e:Dynamic) {
					if ($fieldRef != null) {
						$fieldRef.remove();
						$fieldRef = null;
					}
					throw _e;
				}
			], [], macro :Void, [APrivate], pos));
			ctorExprs.push(macro if ($visCond) $p{["this", makeName]}());
			visEntry.deferred = makeName;
		}
	}

	/** Puts `fieldRef` right after its sentinel, as the visibility pass shows an element (the sentinel's
	 *  index in its parent, or in its layer). */
	static function addAfterSentinelExpr(parentRef:Expr, fieldRef:Expr, sentinelRef:Expr, layer:Int):Expr {
		return if (layer != -1) {
			final layerVal = layer;
			macro {
				final _lp = cast($parentRef, h2d.Layers);
				_lp.add($fieldRef, $v{layerVal}, _lp.getChildIndexInLayer($sentinelRef) + 1);
			};
		} else macro $parentRef.addChildAt($fieldRef, $parentRef.getChildIndex($sentinelRef) + 1);
	}

	/** Register a literal-target dynamicRef lookup key, mirroring the builder's collision
	 *  contract (DYNAMIC_REF registration in MultiAnimBuilder.hx): a #name site on an
	 *  occupied key is a hard build error; unnamed sites may share a key, but the generated
	 *  getDynamicRef then throws at lookup (count > 1) instead of silently returning the
	 *  last-built site. */
	static function registerDynamicRefKey(key:String, resultField:String, isExplicit:Bool, pos:Position, ?node:Node):Void {
		final existing = dynamicRefFields.get(key);
		// One explicit #name in mutually exclusive arms (builder parity): each site keeps its own
		// result field, and getDynamicRef answers with the shown one
		if (isExplicit && existing != null && existing.explicit && node != null && existing.sites.length == existing.alternatives.length) {
			var allExclusive = true;
			for (site in existing.sites)
				if (!bh.multianim.ConditionalArms.exclusive(site, node)) {
					allExclusive = false;
					break;
				}
			if (allExclusive) {
				existing.alternatives.push(resultField);
				existing.sites.push(node);
				return;
			}
		}
		if (isExplicit && (existing != null || dynamicNameExplicitKeyExists(key)))
			duplicateDynRefNameError(key, pos);
		if (existing == null) {
			dynamicRefFields.set(key, {resultField: resultField, explicit: isExplicit, count: 1,
				alternatives: [resultField], sites: node != null ? [node] : []});
		} else {
			existing.count++;
			existing.resultField = resultField;
		}
	}

	static function dynamicNameExplicitKeyExists(key:String):Bool {
		for (entry in dynamicNameRefFields)
			if (entry.explicitName == key) return true;
		return false;
	}

	/** True when every dynamic-name site named `key` so far sits in an arm exclusive with `node`'s. */
	static function dynamicNameSitesExclusive(key:String, node:Node):Bool {
		for (entry in dynamicNameRefFields)
			if (entry.explicitName == key && !bh.multianim.ConditionalArms.exclusive(entry.node, node))
				return false;
		return true;
	}

	static function duplicateDynRefNameError(key:String, pos:Position):Void {
		Context.error('ProgrammableCodeGen: duplicate dynamicRef name "' + key
			+ '" — two #name dynamicRef sites share the same name. Names must be unique within a programmable, except in mutually exclusive @()/@else/@default arms.', pos);
	}

	// ==================== Switch Processing ====================

	static function processSwitch(node:Node, paramName:String, arms:Array<SwitchArm>, parentField:String,
			fields:Array<Field>, ctorExprs:Array<Expr>, siblings:Array<{node:Node, fieldName:String}>, pos:Position):Void {
		// Lazy switch: build only the active arm at runtime, rebuild on parameter change.
		// Container field holds arm content; _swN_armIdx tracks which arm is currently built.

		// Always create a container for the switch content
		final switchField = "_sw" + (elementCounter++);
		fields.push(makeField(switchField, FVar(macro :h2d.Object, null), [APrivate], pos));
		ctorExprs.push(macro $p{["this", switchField]} = new h2d.Object());
		final parentRef = parentField != null ? (macro $p{["this", parentField]}) : (macro this);
		ctorExprs.push(macro $parentRef.addChild($p{["this", switchField]}));

		// Apply position/scale/alpha/rotation on the container if the SWITCH node has them
		ensureHexLayoutIfNeeded(node.pos, node, fields, ctorExprs, pos);
		final posExpr = withIterationOffset(generatePositionExpr(node.pos, switchField, pos, node), switchField, parentField);
		if (posExpr != null) ctorExprs.push(posExpr);
		if (node.scale != null) {
			final scaleExpr = rvToExpr(node.scale);
			final scaleYExpr = scaleYOf(node, macro _s);
			ctorExprs.push(macro { final _s = $scaleExpr; $p{["this", switchField]}.scaleX = _s; $p{["this", switchField]}.scaleY = $scaleYExpr; });
		}
		if (node.alpha != null) ctorExprs.push(macro $p{["this", switchField]}.alpha = ${rvToExpr(node.alpha)});
		if (node.rotation != null) ctorExprs.push(macro $p{["this", switchField]}.rotation = hxd.Math.degToRad(${rvToExpr(node.rotation)}));

		// Arm index field
		final armIdxField = switchField + "_armIdx";
		fields.push(makeField(armIdxField, FVar(macro :Int, macro -1), [APrivate], pos));

		// Generate arm index computation expression: maps param value to arm index (0..N-1), -1 for no match
		final paramRef = paramFieldExpr(paramName);
		final progName = currentProgrammableName;
		// The parse node's DFS ordinal, the runtime findNthSwitchNode's walk: every copy of a
		// statically unrolled repeat body is the same switch node, and a switch codegen never
		// emits (inside a parameterized slot or a runtime repeat body) still counts.
		final switchOrdinal = switchNodeOrdinal(node);

		// Sink field — persistent SwitchArmResults holding indexed names/slots declared inside arms.
		// Allocated once in the ctor, passed to every rebuildSwitchArm call so lookups survive arm swaps.
		// One per emitted switch (the ordinal repeats across unrolled copies).
		final sinkField = "_swSink" + (switchCounter++);
		fields.push(makeField(sinkField, FVar(macro :bh.multianim.MultiAnimBuilder.SwitchArmResults, null), [APrivate], pos));
		ctorExprs.push(macro $p{["this", sinkField]} = new bh.multianim.MultiAnimBuilder.SwitchArmResults(this._fireRebuildListeners));
		// the factory's tween manager until the instance is given its own (setTweenManager)
		ctorExprs.push(macro $p{["this", sinkField]}.tweenManager = this._pb.tweenManager);
		switchSinkFields.push(sinkField);
		noteLateExts([node]);

		// Check if all non-default arms are pure enum (CoEnums)
		var allEnum = true;
		for (arm in arms) {
			if (arm.pattern != null) {
				switch (arm.pattern) {
					case CoEnums(_): // ok
					default: allEnum = false;
				}
			}
		}

		final armIndexExpr:Expr = if (allEnum) {
			// O(1) dispatch: generate switch statement returning arm index
			final cases:Array<haxe.macro.Expr.Case> = [];
			var defaultArmIdx:Int = -1;
			for (i in 0...arms.length) {
				final arm = arms[i];
				if (arm.pattern == null) {
					defaultArmIdx = i;
				} else {
					switch (arm.pattern) {
						case CoEnums(values):
							for (v in values) {
								final paramDef = paramDefs.get(paramName);
								final idx = paramDef != null ? findEnumIndex(paramDef, v) : null;
								if (idx != null) {
									cases.push({
										values: [macro $v{idx}],
										expr: macro $v{i},
									});
								}
							}
						default:
					}
				}
			}
			final defaultExpr = macro $v{defaultArmIdx};
			{expr: ESwitch(paramRef, cases, defaultExpr), pos: pos};
		} else {
			// Mixed arms: if/else chain returning arm index. The default arm is the
			// chain's BASE fallback regardless of its position in document order
			// (builder parity: resolveMatchedSwitchArm scans all arms and uses default
			// only when no other arm matches) — folding it inline used to discard
			// every arm that appeared after it.
			var defaultIdx = -1;
			for (di in 0...arms.length)
				if (arms[di].pattern == null)
					defaultIdx = di;
			var result:Expr = macro $v{defaultIdx};
			// Build in reverse so the first matching arm wins
			var i = arms.length - 1;
			while (i >= 0) {
				final arm = arms[i];
				final idx = i;
				if (arm.pattern != null) {
					final cond = condValueToExpr(arm.pattern, paramRef, paramName);
					result = macro if ($cond) $v{idx} else $result;
				}
				i--;
			}
			result;
		};

		// Generate expression to build a params map from current parameter fields
		final paramsMapExprs:Array<Expr> = [macro final _swp = new Map<String, Dynamic>()];
		for (pName in paramNames) {
			final paramField = "_" + pName;
			paramsMapExprs.push(macro _swp.set($v{pName}, $p{["this", paramField]}));
		}
		// The loop variables of the statically unrolled repeats this copy sits in
		for (loopVar => loopValue in loopVarSubstitutions)
			paramsMapExprs.push(macro _swp.set($v{loopVar}, $v{loopValue}));
		paramsMapExprs.push(macro _swp);
		final paramsMapExpr:Expr = {expr: EBlock(paramsMapExprs), pos: pos};

		// Constructor: compute initial arm index and build
		ctorExprs.push(macro {
			$p{["this", armIdxField]} = $armIndexExpr;
			this._pb.rebuildSwitchArm($v{progName}, $v{switchOrdinal}, $p{["this", armIdxField]}, $p{["this", switchField]}, $paramsMapExpr, $p{["this", sinkField]});
		});

		// Register lazy switch update in _applyVisibility. The OUTER gate (built from the union of
		// param refs across all arms) only enters this block when the changed param could matter to
		// some arm. The INNER gate then refines to the CURRENTLY-active arm: rebuild only when the
		// build is initial (_changedParam==null), the matched arm flipped, the changed param is the
		// switch key, or the changed param is referenced by the active arm's OWN refs. A param
		// referenced only in an inactive sibling arm no longer tears down + rebuilds the active arm
		// (which would restart its stateanim playheads / re-seed its particles). Mirrors the runtime
		// per-arm trackExpression gate in MultiAnimBuilder SWITCH build.
		final armRefsList:Array<Array<String>> = [];
		for (arm in arms) {
			final r:Array<String> = [];
			collectArmParamRefs(arm.children, r);
			armRefsList.push(r);
		}
		final armParamRefs:Array<String> = [paramName];
		for (r in armRefsList)
			for (x in r)
				if (armParamRefs.indexOf(x) < 0) armParamRefs.push(x);
		// A pattern's own params (`<= $max:`) pick the arm too: their change re-selects (the inner
		// gate rebuilds when the matched arm flips) — builder parity
		for (arm in arms)
			if (arm.pattern != null)
				collectConditionValueRefs(arm.pattern, armParamRefs);
		// Per-arm relevance: switch on the (new) active arm index, set _relevant if the changed
		// param is in that arm's own refs.
		final relevanceCases:Array<haxe.macro.Expr.Case> = [];
		for (ai in 0...arms.length) {
			final refs = armRefsList[ai];
			var orExpr:Expr = macro false;
			for (ref in refs) {
				final refLit = ref;
				orExpr = macro $orExpr || _changedParam == $v{refLit};
			}
			relevanceCases.push({values: [macro $v{ai}], expr: macro _relevant = $orExpr});
		}
		final relevanceSwitch:Expr = {expr: ESwitch(macro _newArmIdx, relevanceCases, macro {}), pos: pos};
		final switchKeyLit = paramName;
		// A change only the active arm's shaders see sets them in place instead (builder parity:
		// setArmShadersInPlace), asked of the sink first so no params map is made for a rebuild
		final updateBlock:Expr = macro {
			final _oldArmIdx = $p{["this", armIdxField]};
			$p{["this", armIdxField]} = $armIndexExpr;
			final _newArmIdx = $p{["this", armIdxField]};
			final _forced = _changedParam == null || _newArmIdx != _oldArmIdx || _changedParam == $v{switchKeyLit};
			var _relevant = _forced;
			if (!_relevant) $relevanceSwitch;
			if (_relevant
				&& (_forced
					|| !$p{["this", sinkField]}.setsInPlace(_changedParam)
					|| !this._pb.setSwitchArmInPlace($v{progName}, $v{switchOrdinal}, $paramsMapExpr, $p{["this", sinkField]}, _changedParam)))
				this._pb.rebuildSwitchArm($v{progName}, $v{switchOrdinal}, $p{["this", armIdxField]}, $p{["this", switchField]}, $paramsMapExpr, $p{["this", sinkField]});
		};
		switchUpdateEntries.push({
			paramName: paramName,
			paramRefs: armParamRefs,
			updateExpr: updateBlock,
		});
	}

	/** Ordinal of a SWITCH parse node within the current programmable — mirrors
	 *  MultiAnimBuilder.findNthSwitchNode's DFS (count a SWITCH, then walk its children) so
	 *  the macro-baked ordinal and the runtime lookup agree. */
	static function switchNodeOrdinal(target:Node):Int {
		final progNode = allParsedNodes != null ? allParsedNodes.get(currentProgrammableName) : null;
		if (progNode == null)
			Context.fatalError('ProgrammableCodeGen: programmable "' + currentProgrammableName + '" not found for its @switch', Context.currentPos());
		final count = [0];
		final found = switchNodeOrdinalImpl(progNode, target, count);
		if (found < 0)
			Context.fatalError('ProgrammableCodeGen: @switch node not found in "' + currentProgrammableName + '"', Context.currentPos());
		return found;
	}

	static function switchNodeOrdinalImpl(node:Node, target:Node, count:Array<Int>):Int {
		switch node.type {
			case SWITCH(_, _):
				if (node == target) return count[0];
				count[0]++;
			default:
		}
		if (node.children != null)
			for (child in node.children) {
				final found = switchNodeOrdinalImpl(child, target, count);
				if (found >= 0) return found;
			}
		return -1;
	}

	static function findEnumIndex(paramDef:Definition, value:String):Null<Int> {
		return switch (paramDef.type) {
			case PPTEnum(values): values.indexOf(value) >= 0 ? values.indexOf(value) : null;
			case PPTBool: switch (value.toLowerCase()) { case "true" | "yes" | "1": 1; case "false" | "no" | "0": 0; default: null; };
			default: Std.parseInt(value);
		};
	}

	static function paramFieldExpr(paramName:String):Expr {
		return macro $p{["this", "_" + paramName]};
	}

	// ==================== Repeat Processing ====================

	/** Try to resolve a ReferenceableValue as a compile-time integer constant */
	/** A whole number known at macro time, as the builder's resolveAsInteger works it out
	 *  (operands truncated; an expression with a float literal worked out as a float and
	 *  truncated once): a `pixels` rect's size. Null when it is not a constant here. */
	static function staticWholeNumber(rv:ReferenceableValue):Null<Int> {
		final whole = tryResolveStaticInt(rv);
		if (whole != null) return whole;
		if (ReferenceableValueTools.hasFloatLiteral(rv)) {
			final f = resolveRVStatic(rv);
			return f == null ? null : Std.int(f);
		}
		return null;
	}

	static function tryResolveStaticInt(rv:ReferenceableValue):Null<Int> {
		if (rv == null) return null;
		return switch (rv) {
			case RVInteger(i): i;
			// Std.int (truncate), NOT Math.round — must agree with the builder's
			// resolveAsInteger so static and runtime counts run the same iterations.
			case RVFloat(f): Std.int(f);
			// `3 * 0.5` is worked out as a float and truncated once (rvToExprInt), not operand by operand
			case EBinop(_, _, _) | EUnaryOp(_, _) if (ReferenceableValueTools.hasFloatLiteral(rv)): null;
			case EBinop(op, e1, e2):
				final left = tryResolveStaticInt(e1);
				final right = tryResolveStaticInt(e2);
				if (left != null && right != null) {
					switch (op) {
						case OpAdd: left + right;
						case OpSub: left - right;
						case OpMul: left * right;
						case OpDiv: right != 0 ? Std.int(left / right) : null;
						case OpMod: right != 0 ? left % right : null;
						default: null;
					};
				} else null;
			case RVParenthesis(e): tryResolveStaticInt(e);
			case EUnaryOp(_, e):
				final inner = tryResolveStaticInt(e);
				if (inner != null) -inner else null;
			// A @final with a constant value is a constant (a param-dependent one stays runtime)
			case RVReference(ref) if (finalVarExprs.exists(ref) && !paramDefs.exists(ref)):
				tryResolveStaticInt(finalVarExprs.get(ref));
			// A loop variable of an enclosing unrolled repeat is a constant in this copy
			case RVReference(ref) if (loopVarSubstitutions.exists(ref)):
				loopVarSubstitutions.get(ref);
			default: null;
		};
	}

	/** The index one coordinate of `#name[...]` gives in this unrolled copy, as the builder's
	 *  indexValueFor works it out: a loop variable's value, a constant @final, or an expression of
	 *  those (the parser lets nothing else in) with resolveAsInteger's whole-number steps — the
	 *  quotient of / and div truncated, % of whole numbers. A macro-time constant, since the index
	 *  keys a field (get_name, a slot handle, a dynamicRef result), so not rvToExprInt. Null when
	 *  it cannot be worked out here (a loop variable this copy does not substitute). */
	static function unrolledIndex(node:Node, index:ReferenceableValue, pos:Position):Null<Int> {
		return switch index {
			case RVInteger(i): i;
			case RVReference(ref) if (loopVarSubstitutions.exists(ref)): loopVarSubstitutions.get(ref);
			case RVReference(ref) if (finalVarExprs.exists(ref) && !paramDefs.exists(ref)): unrolledIndex(node, finalVarExprs.get(ref), pos);
			case RVParenthesis(e): unrolledIndex(node, e, pos);
			case EUnaryOp(OpNeg, e):
				final v = unrolledIndex(node, e, pos);
				v == null ? null : -v;
			case EBinop(op, e1, e2):
				final l = unrolledIndex(node, e1, pos);
				final r = unrolledIndex(node, e2, pos);
				if (l == null || r == null) null else switch op {
					case OpAdd: l + r;
					case OpSub: l - r;
					case OpMul: l * r;
					case OpDiv | OpIntegerDiv:
						if (r == 0) Context.error(indexedNameText(node.updatableName) + ': the index divides by zero', pos);
						Std.int(l / r);
					case OpMod:
						if (r == 0) Context.error(indexedNameText(node.updatableName) + ': the index takes % 0 (modulo by zero)', pos);
						l % r;
					default: null;
				};
			default: null;
		};
	}

	/** unrolledIndex for a named element's get_name: a plain loop variable this copy does not
	 *  substitute is index 0, as it always was; an expression must be worked out here. */
	static function unrolledIndexOr0(node:Node, index:ReferenceableValue, pos:Position):Int {
		final value = unrolledIndex(node, index, pos);
		if (value != null) return value;
		if (index.match(RVReference(_))) return 0;
		return Context.error(indexedNameText(node.updatableName) + ': the index cannot be worked out where the element is generated — it uses the loop variables of the repeatables around the element, numbers and @finals of those', pos);
	}

	/** Resolve repeat iterator info. staticCount is null when the count is param-dependent;
	 *  paramScalars is true when a per-iteration scalar (step dx/dy, range start/step) is
	 *  param-dependent and must be resolved at runtime instead of baked as a literal. */
	static function resolveRepeatInfo(repeatType:RepeatType):{staticCount:Null<Int>, dx:Int, dy:Int, rangeStart:Int, rangeStep:Int, countRV:Null<ReferenceableValue>, paramScalars:Bool} {
		return switch (repeatType) {
			case StepIterator(dirX, dirY, repeats):
				final count = tryResolveStaticInt(repeats);
				final dxVal = dirX != null ? tryResolveStaticInt(dirX) : 0;
				final dyVal = dirY != null ? tryResolveStaticInt(dirY) : 0;
				{staticCount: count, dx: dxVal != null ? dxVal : 0, dy: dyVal != null ? dyVal : 0, rangeStart: 0, rangeStep: 1,
					countRV: count == null ? repeats : null, paramScalars: dxVal == null || dyVal == null};
			case RangeIterator(start, end, step):
				final s = tryResolveStaticInt(start);
				final e = tryResolveStaticInt(end);
				final st = tryResolveStaticInt(step);
				// A step folding to 0 (e.g. from a @final) takes the runtime path, whose count
				// throws like the builder's instead of unrolling Math.ceil(x / 0) iterations here.
				if (s != null && e != null && st != null && st != 0) {
					{staticCount: Math.ceil((e - s) / st), dx: 0, dy: 0, rangeStart: s, rangeStep: st, countRV: null, paramScalars: false};
				} else {
					{staticCount: null, dx: 0, dy: 0, rangeStart: s != null ? s : 0, rangeStep: st != null ? st : 1, countRV: end,
						paramScalars: s == null || st == null};
				}
			default:
				// LayoutIterator, ArrayIterator, etc. — not supported yet in codegen
				null;
		};
	}

	/** Param refs that must trigger the runtime repeat rebuild: iterator count, step
	 *  offsets, and range bounds — mirrors the builder's repeatParamRefs collection. */
	static function collectRepeatTriggerRefs(repeatType:RepeatType):Array<String> {
		final refs:Array<String> = [];
		function add(rv:Null<ReferenceableValue>) {
			if (rv == null) return;
			for (r in collectParamRefs(rv))
				if (!refs.contains(r)) refs.push(r);
		}
		switch (repeatType) {
			case StepIterator(dirX, dirY, repeats):
				add(repeats); add(dirX); add(dirY);
			case RangeIterator(start, end, step):
				add(start); add(end); add(step);
			default:
		}
		return refs;
	}

	/** Process a REPEAT node: unroll for static count, or pool for param-dependent count */
	static function processRepeat(node:Node, varName:String, repeatType:RepeatType, parentField:String, fields:Array<Field>, ctorExprs:Array<Expr>, siblings:Array<{node:Node, fieldName:String}>, pos:Position):Void {
		// Handle LayoutIterator and runtime iterators (TilesIterator, StateAnimIterator, ArrayIterator) specially
		switch (repeatType) {
			case LayoutIterator(layoutName):
				processLayoutRepeat(node, varName, layoutName, parentField, fields, ctorExprs, siblings, pos);
				return;
			case TilesIterator(bitmapVarName, tilenameVarName, sheetName, tileFilter):
				processRuntimeRepeat(node, varName, repeatType, parentField, fields, ctorExprs, siblings, pos);
				return;
			case StateAnimIterator(bitmapVarName, animFilename, animationName, selector):
				processRuntimeRepeat(node, varName, repeatType, parentField, fields, ctorExprs, siblings, pos);
				return;
			case ArrayIterator(valueVariableName, arrayName):
				processRuntimeRepeat(node, varName, repeatType, parentField, fields, ctorExprs, siblings, pos);
				return;
			default:
		}

		final info = resolveRepeatInfo(repeatType);
		if (info == null) {
			processRepeatFallback(node, parentField, fields, ctorExprs, siblings, pos);
			return;
		}

		final fullyStatic = info.staticCount != null && !info.paramScalars;

		// Mirror the builder's needsWrapper rule: a fully static, zero-offset,
		// non-conditional, unpositioned repeat unrolls its children directly into the
		// parent so containers like h2d.Flow lay out each iteration child.
		final hasOwnPos = node.pos != null && !node.pos.match(ZERO);
		// In a flow (no layer, no step offsets) the flow places each item, as in the builder: an
		// unconditional fixed repeat unrolls into it, any other is spliced into it
		final inFlow = parentField != null && flowFieldNames.exists(parentField) && node.layer == -1 && zeroStepOffsets(repeatType);
		if (inFlow && (!fullyStatic || !node.conditionals.match(NoConditional))) {
			processSplicedRepeat(node, varName, repeatType, info, fullyStatic, parentField, fields, ctorExprs, siblings, pos);
			return;
		}
		final needsWrapper = !inFlow && (!fullyStatic || info.dx != 0 || info.dy != 0
			|| !node.conditionals.match(NoConditional) || hasOwnPos);
		if (!needsWrapper) {
			siblings.push({node: node, fieldName: null});
			withRepeatFlowProps(node, () -> unrollRepeatChildren(node, varName, info.staticCount, 0, 0, info.rangeStart, info.rangeStep, parentField,
				fields, ctorExprs, pos));
			return;
		}

		// Create the repeat container
		final containerName = "_e" + (elementCounter++);
		fields.push(makeField(containerName, FVar(macro :h2d.Object, null), [APrivate], pos));
		ctorExprs.push(macro $p{["this", containerName]} = new h2d.Object());

		// Position the container
		ensureHexLayoutIfNeeded(node.pos, node, fields, ctorExprs, pos);
		final posExpr = withIterationOffset(generatePositionExpr(node.pos, containerName, pos, node), containerName, parentField);
		if (posExpr != null)
			ctorExprs.push(posExpr);

		// Create sentinel before adding conditional container
		final repeatSentinelName = createSentinelIfConditional(node, parentField, fields, ctorExprs, pos);

		// Add to parent (parentField == null means add to this directly)
		final parentRef = parentField != null ? (macro $p{["this", parentField]}) : (macro this);
		ctorExprs.push(emitAddToParent(parentRef, macro $p{["this", containerName]}, node.layer));

		// Visibility for the container itself
		final visCond = generateVisibilityCondition(node, siblings, containerName, pos);
		if (visCond != null)
			visibilityEntries.push({fieldName: containerName, condition: visCond, paramRefs: extractConditionalParamRefs(node, siblings),
				sentinelField: repeatSentinelName, parentField: parentField, layer: node.layer, restoreFlowPropsExpr: null});
		siblings.push({node: node, fieldName: containerName});

		if (fullyStatic) {
			// Static unroll: generate children N times with loop var substituted
			unrollRepeatChildren(node, varName, info.staticCount, info.dx, info.dy, info.rangeStart, info.rangeStep, containerName, fields, ctorExprs, pos);
		} else {
			// Param-dependent count and/or per-iteration scalars: runtime rebuild method.
			// Body conditional gates become FORCED rebuild triggers (builder parity:
			// collectChildConditionalParamRefs adds them to the repeat's rebuild refs) —
			// the loop body re-evaluates `if (visCond)` per rebuild, so a gate flip just
			// needs to force past the scalar early-out.
			final triggerRefs = collectRepeatTriggerRefs(repeatType);
			final condRefs:Array<String> = [];
			if (node.children != null)
				for (child in node.children)
					collectSubtreeConditionalRefs(child, condRefs);
			final forcedRefs = repeatBodyForcedRefs(node.children, triggerRefs);
			rebuildRepeatChildren(node, varName, containerName, fields, ctorExprs, triggerRefs, forcedRefs, info.countRV, repeatType, pos);
		}
	}

	/** Unrolled into a flow, a repeat's children take its own `@flow.*` (one of their own wins), as
	 *  in the builder: given to them for the unroll only. */
	static function withRepeatFlowProps(node:Node, unroll:Void -> Void):Void {
		final fp = node.flowProperties;
		if (fp == null || node.children == null) {
			unroll();
			return;
		}
		final given = [for (child in node.children) if (child.flowProperties == null) child];
		for (child in given)
			child.flowProperties = fp;
		try
			unroll()
		catch (e:Dynamic) {
			for (child in given)
				child.flowProperties = null;
			throw e;
		}
		for (child in given)
			child.flowProperties = null;
	}

	/** `marker.itemProps = …` for a repeat with its own `@flow.*`, whose items a loop builds at runtime. */
	static function repeatItemPropsExpr(node:Node, markerRef:Expr):Null<Expr> {
		final fp = node.flowProperties;
		if (fp == null) return null;
		final h = fp.hAlign != null ? flowAlignToExpr(fp.hAlign) : macro null;
		final v = fp.vAlign != null ? flowAlignToExpr(fp.vAlign) : macro null;
		final ox = fp.offsetX != null ? rvToExprInt(fp.offsetX) : macro null;
		final oy = fp.offsetY != null ? rvToExprInt(fp.offsetY) : macro null;
		return macro $markerRef.itemProps = new bh.multianim.MultiAnimBuilder.FlowItemProps($h, $v, $ox, $oy, $v{fp.isAbsolute});
	}

	/** True when a repeat places nothing itself: no step offsets (absent or literal 0), no layout. */
	static function zeroStepOffsets(repeatType:RepeatType):Bool {
		inline function zero(rv:Null<ReferenceableValue>):Bool
			return rv == null || rv.match(RVInteger(0));
		return switch repeatType {
			case StepIterator(dirX, dirY, _): zero(dirX) && zero(dirY);
			case LayoutIterator(_): false;
			default: true;
		};
	}

	/** A conditional or param-dependent repeat in a flow, spliced into it (builder parity): a
	 *  FlowSpliceMarker field and its end in the flow with the items between them, so the flow lays
	 *  out each item. The marker is the repeat's conditional element (it hides and shows them); a
	 *  param-dependent count builds into the marker and moves what it built in before the end. */
	static function processSplicedRepeat(node:Node, varName:String, repeatType:RepeatType,
			info:{staticCount:Null<Int>, dx:Int, dy:Int, rangeStart:Int, rangeStep:Int, countRV:Null<ReferenceableValue>, paramScalars:Bool},
			fullyStatic:Bool, parentField:String, fields:Array<Field>, ctorExprs:Array<Expr>, siblings:Array<{node:Node, fieldName:String}>,
			pos:Position):Void {
		final markerName = "_e" + (elementCounter++);
		fields.push(makeField(markerName, FVar(macro :bh.multianim.MultiAnimBuilder.FlowSpliceMarker, null), [APrivate], pos));
		final markerRef = macro $p{["this", markerName]};
		final parentRef = macro $p{["this", parentField]};
		ctorExprs.push(macro $markerRef = new bh.multianim.MultiAnimBuilder.FlowSpliceMarker());
		final itemPropsExpr = repeatItemPropsExpr(node, markerRef);
		if (itemPropsExpr != null) ctorExprs.push(itemPropsExpr);
		final sentinelName = createSentinelIfConditional(node, parentField, fields, ctorExprs, pos);
		ctorExprs.push(macro $parentRef.addChild($markerRef));

		// Before the items' own entries: a show puts them back before they are looked at
		final visCond = generateVisibilityCondition(node, siblings, markerName, pos);
		if (visCond != null)
			visibilityEntries.push({fieldName: markerName, condition: visCond, paramRefs: extractConditionalParamRefs(node, siblings),
				sentinelField: sentinelName, parentField: parentField, layer: -1, restoreFlowPropsExpr: null, spliceMarker: true});
		siblings.push({node: node, fieldName: markerName});

		if (fullyStatic) {
			withRepeatFlowProps(node, () -> unrollRepeatChildren(node, varName, info.staticCount, 0, 0, info.rangeStart, info.rangeStep, parentField,
				fields, ctorExprs, pos));
			ctorExprs.push(macro $parentRef.addChild($markerRef.end));
		} else {
			ctorExprs.push(macro $parentRef.addChild($markerRef.end));
			final triggerRefs = collectRepeatTriggerRefs(repeatType);
			final condRefs:Array<String> = [];
			if (node.children != null)
				for (child in node.children)
					collectSubtreeConditionalRefs(child, condRefs);
			final forcedRefs = repeatBodyForcedRefs(node.children, triggerRefs);
			rebuildRepeatChildren(node, varName, markerName, fields, ctorExprs, triggerRefs, forcedRefs, info.countRV, repeatType, pos, true);
		}
	}

	/** Collect conditional-gate param refs (gate keys + condition-value refs, e.g.
	 *  $level in range bounds) from a runtime-rebuilt repeat body. Mirrors the
	 *  builder's collectChildConditionalParamRefs: a gate flip must rebuild the
	 *  repeat even when the iterator scalars are unchanged. */
	static function collectSubtreeConditionalRefs(node:Node, refs:Array<String>):Void {
		inline function addAll(cRefs:Array<String>) {
			for (r in cRefs)
				if (paramDefs.exists(r) && !loopVarSubstitutions.exists(r) && !refs.contains(r))
					refs.push(r);
		}
		switch (node.conditionals) {
			case Conditional(values, _):
				final cRefs:Array<String> = [];
				for (paramName => condValue in values) {
					if (cRefs.indexOf(paramName) < 0) cRefs.push(paramName);
					collectConditionalValueParamRefs(condValue, cRefs);
				}
				addAll(cRefs);
			case ConditionalElse(values):
				if (values != null) {
					final cRefs:Array<String> = [];
					for (paramName => condValue in values) {
						if (cRefs.indexOf(paramName) < 0) cRefs.push(paramName);
						collectConditionalValueParamRefs(condValue, cRefs);
					}
					addAll(cRefs);
				}
			case ConditionalDefault | NoConditional:
		}
		if (node.children != null)
			for (child in node.children)
				collectSubtreeConditionalRefs(child, refs);
	}

	/** Unroll repeat children: generate N copies with loop var substituted to literal values */
	static function unrollRepeatChildren(node:Node, varName:String, count:Int, dx:Int, dy:Int, rangeStart:Int, rangeStep:Int, containerField:String, fields:Array<Field>, ctorExprs:Array<Expr>, pos:Position):Void {
		if (node.children == null) return;

		for (i in 0...count) {
			final resolvedIndex = rangeStart + i * rangeStep;
			// Set loop var substitution
			loopVarSubstitutions.set(varName, resolvedIndex);

			// Into the main container, each element moved by the iteration's step offset
			if (dx != 0 || dy != 0)
				processIterationChildren(node.children, containerField, dx * i, dy * i, fields, ctorExprs, pos);
			else
				processChildren(node.children, containerField, fields, ctorExprs, [], pos);

			loopVarSubstitutions.remove(varName);
		}
	}

	/** The params a repeat rebuilt at runtime is built again on beside its own triggers (`exclude`):
	 *  its body's conditional gates and every other param its body uses, so the body follows them as
	 *  a static one would (builder parity: MultiAnimBuilder folds the body's params into the repeat's
	 *  rebuild refs). */
	static function repeatBodyForcedRefs(children:Null<Array<Node>>, exclude:Array<String>):Array<String> {
		final refs:Array<String> = [];
		if (children != null) {
			for (child in children)
				collectSubtreeConditionalRefs(child, refs);
			collectArmParamRefs(children, refs);
		}
		return [for (r in refs) if (!exclude.contains(r)) r];
	}

	/** Runtime rebuild repeat: generates a method that creates/recreates children based on count param */
	static function rebuildRepeatChildren(node:Node, varName:String, containerField:String, fields:Array<Field>, ctorExprs:Array<Expr>, countParamRefs:Array<String>, forcedRefs:Array<String>, countRV:ReferenceableValue, repeatType:RepeatType, pos:Position, splice:Bool = false):Void {
		if (node.children == null) return;

		// Generate the count expression: for StepIterator it's the count directly, for RangeIterator it needs calculation
		// Per-node integer truncation via rvToExprInt — mirrors the builder's resolveAsInteger
		// on each of start/end/step (RangeIterator) and on the count (StepIterator). Plain
		// rvToExpr does float math with a single final truncation, which diverges from the
		// builder on compound counts like step($n / 2 * 2): Std.int(7/2)*2 = 6 vs Std.int(7.0) = 7.
		final countExpr:Expr = switch (repeatType) {
			case RangeIterator(start, end, step):
				final endExpr = rvToExprInt(end);
				final startExpr = rvToExprInt(start);
				final stepExpr = rvToExprInt(step);
				macro bh.multianim.MultiAnimBuilder.rangeIterationCount($startExpr, $endExpr, $stepExpr);
			case StepIterator(_, _, repeats):
				rvToExprInt(repeats);
			default:
				rvToExprInt(countRV);
		};

		// Per-iteration scalars resolved at runtime (plain literals when static): the
		// range loop value is start + i*step, the step offset is (dx*i, dy*i). They are
		// passed as rebuild-method arguments so the change guard sees them too, not just
		// the count — e.g. range($a, $a + 6) with a shifted $a keeps the same count but
		// must still rebuild with the new loop values.
		var startArg:Expr = macro 0;
		var stepArg:Expr = macro 1;
		var dxArg:Expr = macro 0;
		var dyArg:Expr = macro 0;
		switch (repeatType) {
			case RangeIterator(start, _, step):
				startArg = rvToExprInt(start);
				stepArg = rvToExprInt(step);
			case StepIterator(dirX, dirY, _):
				if (dirX != null) dxArg = rvToExprInt(dirX);
				if (dirY != null) dyArg = rvToExprInt(dirY);
			default:
		}

		// For RangeIterator, the loop variable should be rangeStart + _rt_i * rangeStep, not just _rt_i
		final isRange = switch (repeatType) { case RangeIterator(_, _, _): true; default: false; };
		final loopVarIdent = isRange ? "_rt_val" : "_rt_i";

		// Use runtimeLoopVars so rvToExpr generates runtime references for the loop variable
		runtimeLoopVars.set(varName, loopVarIdent);

		// Record untracked param refs in the repeat body before emitting the runtime walk.
		// generateRuntimeChildExprs forwards unsupported kinds (INTERACTIVE, SLOT, etc.) via
		// buildNodeByUniqueNameWithParams, which skips the inline recordUntrackedParams calls
		// that processChildren does in the static-unroll path. Count refs trigger rebuild via
		// _rebuildRepeat_X, and conditional-gate refs force a rebuild — both must be
		// excluded from the untracked-marking pass.
		if (node.children != null) {
			final rebuildTriggeredRefs = countParamRefs.concat(forcedRefs);
			for (child in node.children)
				recordUntrackedParamsInSubtree(child, rebuildTriggeredRefs);
			recordUntrackedBodyParams(node.children, rebuildTriggeredRefs);
		}

		// Persistent sink holding slots / dynamicRefs / indexed names produced by the runtime
		// fallback build of this param-dependent repeat body, so the instance's getSlot /
		// getDynamicRef / getUpdatable* dispatchers can reach them across count changes (mirrors
		// the @switch arm sink). Allocated once in the ctor; evicted + repopulated per rebuild.
		final repeatSinkField = containerField + "_sink";
		fields.push(makeField(repeatSinkField, FVar(macro :bh.multianim.MultiAnimBuilder.SwitchArmResults, null), [APrivate], pos));
		ctorExprs.push(macro $p{["this", repeatSinkField]} = new bh.multianim.MultiAnimBuilder.SwitchArmResults(this._fireRebuildListeners));
		// the factory's tween manager until the instance is given its own (setTweenManager)
		ctorExprs.push(macro $p{["this", repeatSinkField]}.tweenManager = this._pb.tweenManager);
		repeatSinkFields.push(repeatSinkField);
		noteLateExts([node]);

		// Build loop body expressions from child nodes. currentRepeatSinkField routes each child's
		// builder-forwarding path (emitRuntimeChildViaBuilder) through this repeat's sink.
		final containerRef = macro _rt_cont;
		final loopBodyExprs:Array<Expr> = [];
		final prevRepeatSinkField = currentRepeatSinkField;
		currentRepeatSinkField = repeatSinkField;
		generateRuntimeChildrenExprs(node.children, repeatType, containerRef, loopBodyExprs, pos);
		currentRepeatSinkField = prevRepeatSinkField;

		runtimeLoopVars.remove(varName);

		// Build the for-loop body: create container, position, add children
		final forBodyExprs:Array<Expr> = [];
		if (isRange) {
			forBodyExprs.push(macro final _rt_val = _rt_start + _rt_i * _rt_step);
		}
		final containerFieldRef = macro $p{["this", containerField]};
		// Each iteration's elements into the repeat's container (into the marker when spliced: moved in
		// before its end once all are built), each moved by its step offset (builder parity: no
		// container per iteration). The body is built again whole on a change, so nothing sets an
		// element's position later.
		forBodyExprs.push(macro final _rt_cont:h2d.Object = $containerFieldRef);
		final stepped = !splice && repeatType.match(StepIterator(_, _, _));
		if (stepped)
			forBodyExprs.push(macro final _rt_first = _rt_cont.numChildren);
		for (e in loopBodyExprs) forBodyExprs.push(e);
		if (stepped)
			forBodyExprs.push(macro if (_rt_dx != 0 || _rt_dy != 0)
				for (_rt_k in _rt_first..._rt_cont.numChildren) {
					final _rt_o = _rt_cont.getChildAt(_rt_k);
					_rt_o.x += _rt_dx * _rt_i;
					_rt_o.y += _rt_dy * _rt_i;
				});

		final forBody:Expr = {expr: EBlock(forBodyExprs), pos: pos};

		// Generate rebuild method
		final rebuildMethodName = "_rebuildRepeat_" + containerField;
		final countTrackingField = rebuildMethodName + "_n";
		final startTrackingField = rebuildMethodName + "_s";
		final stepTrackingField = rebuildMethodName + "_sp";
		final dxTrackingField = rebuildMethodName + "_dx";
		final dyTrackingField = rebuildMethodName + "_dy";

		// Tracking fields for the current iterator scalars (to avoid unnecessary rebuilds).
		// Count starts at -1 so the first call never early-outs (count is clamped to >= 0).
		fields.push(makeField(countTrackingField, FVar(macro :Int, macro -1), [APrivate], pos));
		fields.push(makeField(startTrackingField, FVar(macro :Int, macro 0), [APrivate], pos));
		fields.push(makeField(stepTrackingField, FVar(macro :Int, macro 1), [APrivate], pos));
		fields.push(makeField(dxTrackingField, FVar(macro :Int, macro 0), [APrivate], pos));
		fields.push(makeField(dyTrackingField, FVar(macro :Int, macro 0), [APrivate], pos));

		// Rebuild method: clears container and recreates children when any scalar changed,
		// or when a conditional-gate param forces past the scalar guard.
		final rebuildBody:Array<Expr> = [];
		if (splice) {
			// Held, with its items, by an enclosing spliced repeat that is hidden: nothing of it can
			// be reached now. The trackers stay as they are, so the pass that shows the enclosing
			// repeat (rebuilds run after the visibility entries) builds it at the new count.
			final heldMarkerRef = macro (cast $p{["this", containerField]} : bh.multianim.MultiAnimBuilder.FlowSpliceMarker);
			rebuildBody.push(macro if ($heldMarkerRef.parent == null && $heldMarkerRef.held.length == 0) return);
		}
		rebuildBody.push(macro if (_rt_count < 0) _rt_count = 0);
		rebuildBody.push(macro if (!_rt_force
			&& _rt_count == $p{["this", countTrackingField]}
			&& _rt_start == $p{["this", startTrackingField]}
			&& _rt_step == $p{["this", stepTrackingField]}
			&& _rt_dx == $p{["this", dxTrackingField]}
			&& _rt_dy == $p{["this", dyTrackingField]}) return);
		rebuildBody.push(macro $p{["this", countTrackingField]} = _rt_count);
		rebuildBody.push(macro $p{["this", startTrackingField]} = _rt_start);
		rebuildBody.push(macro $p{["this", stepTrackingField]} = _rt_step);
		rebuildBody.push(macro $p{["this", dxTrackingField]} = _rt_dx);
		rebuildBody.push(macro $p{["this", dyTrackingField]} = _rt_dy);
		// Evict the previous count's registrations from the sink BEFORE removeChildren (parent links
		// must still be intact), then rebuild the body into the same sink.
		if (splice) {
			final markerRef = macro (cast $containerFieldRef : bh.multianim.MultiAnimBuilder.FlowSpliceMarker);
			rebuildBody.push(macro for (_rt_item in $markerRef.removeItems())
				this._pb.resetRepeatSink($p{["this", repeatSinkField]}, _rt_item));
			rebuildBody.push(macro for (_rt_i in 0..._rt_count) $forBody);
			rebuildBody.push(macro $markerRef.spliceChildren());
		} else {
			rebuildBody.push(macro this._pb.resetRepeatSink($p{["this", repeatSinkField]}, $containerFieldRef));
			rebuildBody.push(macro $containerFieldRef.removeChildren());
			rebuildBody.push(macro for (_rt_i in 0..._rt_count) $forBody);
		}

		fields.push(makeMethod(rebuildMethodName, rebuildBody, [
			{name: "_rt_count", type: macro :Int},
			{name: "_rt_start", type: macro :Int},
			{name: "_rt_step", type: macro :Int},
			{name: "_rt_dx", type: macro :Int},
			{name: "_rt_dy", type: macro :Int},
			{name: "_rt_force", type: macro :Bool},
		], macro :Void, [APrivate], pos));

		// Call rebuild in constructor with default scalars
		ctorExprs.push(macro $i{rebuildMethodName}(Std.int(${countExpr}), $startArg, $stepArg, $dxArg, $dyArg, false));

		// Register for rebuild on param change. The force flag is true when the
		// changed param is one of the body's conditional-gate refs (or when the
		// changed param is unknown, i.e. a batched update).
		var forceExpr:Expr = macro false;
		if (forcedRefs.length > 0) {
			repeatForceUsesChangedParam = true;
			forceExpr = macro _changedParam == null;
			for (r in forcedRefs)
				forceExpr = macro $forceExpr || _changedParam == $v{r};
		}
		repeatRebuildEntries.push({
			callExpr: macro $i{rebuildMethodName}(Std.int(${countExpr}), $startArg, $stepArg, $dxArg, $dyArg, $forceExpr),
		});
	}

	/** Process LayoutIterator: resolve layout points at compile time from parsed AST */
	static function processLayoutRepeat(node:Node, varName:String, layoutName:String, parentField:String, fields:Array<Field>, ctorExprs:Array<Expr>,
			siblings:Array<{node:Node, fieldName:String}>, pos:Position):Void {
		final layout = getLayoutDef(layoutName);
		if (layout == null) {
			Context.error('ProgrammableCodeGen: layout "$layoutName" not found in layouts block', Context.currentPos());
			return;
		}

		// Create the repeat container
		final containerName = "_e" + (elementCounter++);
		fields.push(makeField(containerName, FVar(macro :h2d.Object, null), [APrivate], pos));
		ctorExprs.push(macro $p{["this", containerName]} = new h2d.Object());

		ensureHexLayoutIfNeeded(node.pos, node, fields, ctorExprs, pos);
		final posExpr = withIterationOffset(generatePositionExpr(node.pos, containerName, pos, node), containerName, parentField);
		if (posExpr != null)
			ctorExprs.push(posExpr);

		final layoutRepeatSentinel = createSentinelIfConditional(node, parentField, fields, ctorExprs, pos);
		final parentRef = parentField != null ? (macro $p{["this", parentField]}) : (macro this);
		ctorExprs.push(emitAddToParent(parentRef, macro $p{["this", containerName]}, node.layer));

		final visCond = generateVisibilityCondition(node, siblings, containerName, pos);
		if (visCond != null)
			visibilityEntries.push({fieldName: containerName, condition: visCond, paramRefs: extractConditionalParamRefs(node, siblings),
				sentinelField: layoutRepeatSentinel, parentField: parentField, layer: node.layer, restoreFlowPropsExpr: null});
		siblings.push({node: node, fieldName: containerName});

		// Resolve layout points and unroll
		final isAligned = layoutHasAlign(layout);
		if (isAligned) needsLayoutAlign = true;
		final alignXInt = isAligned ? alignXToInt(layout.alignX) : 0;
		final alignYInt = isAligned ? alignYToInt(layout.alignY) : 0;
		final offsetX:Float = layout.offset != null ? layout.offset.x : 0;
		final offsetY:Float = layout.offset != null ? layout.offset.y : 0;

		switch (layout.type) {
			case List(list):
				for (i in 0...list.length) {
					loopVarSubstitutions.set(varName, i);
					final pt = resolveLayoutPoint(list[i], layout, i);
					if (pt != null)
						emitLayoutIterationContainer(node, containerName, pt.x + offsetX, pt.y + offsetY, isAligned, alignXInt, alignYInt, fields, ctorExprs, pos);
					else
						emitLayoutIterationContainerRV(node, containerName, list[i], offsetX, offsetY, isAligned, alignXInt, alignYInt, fields, ctorExprs, pos);
					loopVarSubstitutions.remove(varName);
				}

			case Single(content):
				loopVarSubstitutions.set(varName, 0);
				final pt = resolveLayoutPoint(content, layout, 0);
				if (pt != null)
					emitLayoutIterationContainer(node, containerName, pt.x + offsetX, pt.y + offsetY, isAligned, alignXInt, alignYInt, fields, ctorExprs, pos);
				else
					emitLayoutIterationContainerRV(node, containerName, content, offsetX, offsetY, isAligned, alignXInt, alignYInt, fields, ctorExprs, pos);
				loopVarSubstitutions.remove(varName);

			case Sequence(seqVarName, from, to, content):
				for (i in from...(to + 1)) {
					loopVarSubstitutions.set(varName, i - from);
					loopVarSubstitutions.set(seqVarName, i);
					final pt = resolveLayoutPointSequence(content, layout, seqVarName, i);
					if (pt != null)
						emitLayoutIterationContainer(node, containerName, pt.x + offsetX, pt.y + offsetY, isAligned, alignXInt, alignYInt, fields, ctorExprs, pos);
					else
						emitLayoutIterationContainerRV(node, containerName, content, offsetX, offsetY, isAligned, alignXInt, alignYInt, fields, ctorExprs, pos);
					loopVarSubstitutions.remove(varName);
					loopVarSubstitutions.remove(seqVarName);
				}

			case Grid(cols, rows, cellW, cellH):
				final total = cols * rows;
				for (i in 0...total) {
					loopVarSubstitutions.set(varName, i);
					final col = i % cols;
					final row = Std.int(i / cols);
					emitLayoutIterationContainer(node, containerName, col * cellW + offsetX, row * cellH + offsetY, isAligned, alignXInt, alignYInt, fields, ctorExprs, pos);
					loopVarSubstitutions.remove(varName);
				}
		}
	}

	/** Emit a positioned container for one layout iteration, or add children directly if at origin */
	static function emitLayoutIterationContainer(node:Node, containerName:String, px:Float, py:Float, isAligned:Bool, alignXInt:Int, alignYInt:Int,
			fields:Array<Field>, ctorExprs:Array<Expr>, pos:Position):Void {
		if (px != 0 || py != 0 || isAligned) {
			final iterContainerName = "_e" + (elementCounter++);
			fields.push(makeField(iterContainerName, FVar(macro :h2d.Object, null), [APrivate], pos));
			ctorExprs.push(macro $p{["this", iterContainerName]} = new h2d.Object());
			if (isAligned)
				ctorExprs.push(macro this.addAlignEntry($p{["this", iterContainerName]}, $v{px}, $v{py}, $v{alignXInt}, $v{alignYInt}, 0.0, 0.0))
			else
				ctorExprs.push(macro $p{["this", iterContainerName]}.setPosition($v{px}, $v{py}));
			ctorExprs.push(macro $p{["this", containerName]}.addChild($p{["this", iterContainerName]}));
			processChildren(node.children, iterContainerName, fields, ctorExprs, [], pos);
		} else {
			processChildren(node.children, containerName, fields, ctorExprs, [], pos);
		}
	}

	/** Runtime fallback for layout points that don't resolve statically ($param
	 *  refs in the point coordinates): emit a per-iteration container positioned
	 *  by the runtime expression. The loop var is already substituted at this
	 *  point, so only $param refs remain in the RVs. Non-OFFSET coordinate kinds
	 *  keep the previous behavior (children at container origin). */
	static function emitLayoutIterationContainerRV(node:Node, containerName:String, content:LayoutContent, offsetX:Float, offsetY:Float,
			isAligned:Bool, alignXInt:Int, alignYInt:Int, fields:Array<Field>, ctorExprs:Array<Expr>, pos:Position):Void {
		final coords = switch (content) {
			case LayoutPoint(c): c;
		};
		switch (coords) {
			case OFFSET(x, y):
				final xExpr = rvToExpr(x);
				final yExpr = rvToExpr(y);
				final iterContainerName = "_e" + (elementCounter++);
				fields.push(makeField(iterContainerName, FVar(macro :h2d.Object, null), [APrivate], pos));
				ctorExprs.push(macro $p{["this", iterContainerName]} = new h2d.Object());
				if (isAligned)
					ctorExprs.push(macro this.addAlignEntry($p{["this", iterContainerName]}, $xExpr + $v{offsetX}, $yExpr + $v{offsetY}, $v{alignXInt}, $v{alignYInt}, 0.0, 0.0))
				else
					ctorExprs.push(macro $p{["this", iterContainerName]}.setPosition($xExpr + $v{offsetX}, $yExpr + $v{offsetY}));
				ctorExprs.push(macro $p{["this", containerName]}.addChild($p{["this", iterContainerName]}));
				processChildren(node.children, iterContainerName, fields, ctorExprs, [], pos);
			default:
				processChildren(node.children, containerName, fields, ctorExprs, [], pos);
		}
	}

	/** Resolve a LayoutPoint coordinate to an {x, y} at macro time */
	static function resolveLayoutPoint(content:LayoutContent, layout:Layout, index:Int):Null<{x:Float, y:Float}> {
		return switch (content) {
			case LayoutPoint(coords):
				resolveCoordinatesStatic(coords, layout, index);
		};
	}

	/** Resolve a LayoutPoint coordinate for Sequence layouts */
	static function resolveLayoutPointSequence(content:LayoutContent, layout:Layout, seqVarName:String, seqIndex:Int):Null<{x:Float, y:Float}> {
		return switch (content) {
			case LayoutPoint(coords):
				resolveCoordinatesStatic(coords, layout, seqIndex);
		};
	}

	/** Statically resolve a Coordinates value at macro time */
	static function resolveCoordinatesStatic(coords:Coordinates, layout:Layout, index:Int):Null<{x:Float, y:Float}> {
		return switch (coords) {
			case ZERO: {x: 0.0, y: 0.0};
			case OFFSET(x, y):
				final xVal = resolveRVStatic(x);
				final yVal = resolveRVStatic(y);
				if (xVal != null && yVal != null) {
					{x: xVal, y: yVal};
				} else {
					null;
				}
			case SELECTED_GRID_POSITION(gridX, gridY):
				final gx = resolveRVStatic(gridX);
				final gy = resolveRVStatic(gridY);
				if (gx != null && gy != null && layout.grid != null) {
					{x: layout.grid.spacingX * Std.int(gx), y: layout.grid.spacingY * Std.int(gy)};
				} else {
					null;
				}
			case SELECTED_HEX_CUBE(q, r, s):
				if (layout.hex != null) {
					final qv = resolveRVStatic(q);
					final rv2 = resolveRVStatic(r);
					final sv = resolveRVStatic(s);
					if (qv != null && rv2 != null && sv != null) {
						final hex = new bh.base.Hex.FractionalHex(qv, rv2, sv).round();
						final pt = layout.hex.hexLayout.hexToPixel(hex);
						{x: pt.x, y: pt.y};
					} else null;
				} else null;
			case SELECTED_HEX_CORNER(count, factor):
				if (layout.hex != null) {
					final c = resolveRVStatic(count);
					final f = resolveRVStatic(factor);
					if (c != null && f != null) {
						final pt = layout.hex.hexLayout.polygonCorner(bh.base.Hex.zero(), Std.int(c), f);
						{x: pt.x, y: pt.y};
					} else null;
				} else null;
			case SELECTED_HEX_EDGE(direction, factor):
				if (layout.hex != null) {
					final d = resolveRVStatic(direction);
					final f = resolveRVStatic(factor);
					if (d != null && f != null) {
						final pt = layout.hex.hexLayout.polygonEdge(bh.base.Hex.zero(), Std.int(d), f);
						{x: pt.x, y: pt.y};
					} else null;
				} else null;
			case SELECTED_HEX_OFFSET(col, row, parity):
				if (layout.hex != null) {
					final c = resolveRVStatic(col);
					final r2 = resolveRVStatic(row);
					if (c != null && r2 != null) {
						final parityVal = switch (parity) {
							case EVEN: bh.base.Hex.OffsetCoord.EVEN;
							case ODD: bh.base.Hex.OffsetCoord.ODD;
						};
						final hex = switch (layout.hex.hexLayout.orientation) {
							case POINTY: bh.base.Hex.OffsetCoord.roffsetToCube(parityVal, new bh.base.Hex.OffsetCoord(Std.int(c), Std.int(r2)));
							case FLAT: bh.base.Hex.OffsetCoord.qoffsetToCube(parityVal, new bh.base.Hex.OffsetCoord(Std.int(c), Std.int(r2)));
						};
						final pt = layout.hex.hexLayout.hexToPixel(hex);
						{x: pt.x, y: pt.y};
					} else null;
				} else null;
			case SELECTED_HEX_DOUBLED(col2, row2):
				if (layout.hex != null) {
					final c = resolveRVStatic(col2);
					final r2 = resolveRVStatic(row2);
					if (c != null && r2 != null) {
						final hex = switch (layout.hex.hexLayout.orientation) {
							case POINTY: bh.base.Hex.DoubledCoord.rdoubledToCube(new bh.base.Hex.DoubledCoord(Std.int(c), Std.int(r2)));
							case FLAT: bh.base.Hex.DoubledCoord.qdoubledToCube(new bh.base.Hex.DoubledCoord(Std.int(c), Std.int(r2)));
						};
						final pt = layout.hex.hexLayout.hexToPixel(hex);
						{x: pt.x, y: pt.y};
					} else null;
				} else null;
			case SELECTED_HEX_CELL_CORNER(cell, cornerIndex, factor):
				if (layout.hex != null) {
					final ci = resolveRVStatic(cornerIndex);
					final f = resolveRVStatic(factor);
					final cellHex = resolveCoordToStaticHex(cell, layout.hex.hexLayout);
					if (ci != null && f != null && cellHex != null) {
						final pt = layout.hex.hexLayout.polygonCorner(cellHex, Std.int(ci), f);
						{x: pt.x, y: pt.y};
					} else null;
				} else null;
			case SELECTED_HEX_CELL_EDGE(cell, direction, factor):
				if (layout.hex != null) {
					final d = resolveRVStatic(direction);
					final f = resolveRVStatic(factor);
					final cellHex = resolveCoordToStaticHex(cell, layout.hex.hexLayout);
					if (d != null && f != null && cellHex != null) {
						final pt = layout.hex.hexLayout.polygonEdge(cellHex, Std.int(d), f);
						{x: pt.x, y: pt.y};
					} else null;
				} else null;
			default: null;
		};
	}

	/** Try to resolve a ReferenceableValue as a static Float (resolving loop var substitutions) */
	/** A colour `resolveRVStatic` gave, back to its 32 bits. `Std.int` cannot do it at macro time:
	 *  the interpreter keeps 31 bits of a float, so an alpha of 0x40..0xBF came out wrong
	 *  (`0x80FF8800` as `0x00FF8800`, see-through). Split in halves that fit. */
	static function colorOfStatic(f:Float):Int {
		final hi = Math.floor(f / 65536.0);
		final lo = f - hi * 65536.0;
		return (Std.int(hi) << 16) | Std.int(lo);
	}

	static function resolveRVStatic(rv:ReferenceableValue):Null<Float> {
		if (rv == null) return null;
		return switch (rv) {
			case RVInteger(i): cast(i, Float);
			case RVFloat(f): f;
			case RVReference(ref):
				if (loopVarSubstitutions.exists(ref))
					cast(loopVarSubstitutions.get(ref), Float)
				else if (finalVarExprs.exists(ref))
					resolveRVStatic(finalVarExprs.get(ref))
				else
					null;
			case EBinop(op, e1, e2):
				final left = resolveRVStatic(e1);
				final right = resolveRVStatic(e2);
				if (left != null && right != null) {
					switch (op) {
						case OpAdd: left + right;
						case OpSub: left - right;
						case OpMul: left * right;
						case OpDiv: left / right;
						case OpMod: left % right;
						default: null;
					};
				} else {
					null;
				}
			case RVParenthesis(e): resolveRVStatic(e);
			case EUnaryOp(_, e):
				final inner = resolveRVStatic(e);
				if (inner != null) -inner else null;
			case RVPropertyAccess(ref, property):
				switch (ref) {
					case "grid" | "ctx.grid":
						final grid = getGridFromCurrentNode();
						if (grid != null) {
							switch (property) {
								case "width": cast(grid.spacingX, Float);
								case "height": cast(grid.spacingY, Float);
								default: null;
							}
						} else null;
					case "hex" | "ctx.hex":
						final hexLayout = getHexLayoutForNode(currentProcessingNode);
						if (hexLayout != null) {
							switch (property) {
								case "width": hexLayout.size.x;
								case "height": hexLayout.size.y;
								default: null;
							}
						} else null;
					default:
						// Named coordinate systems
						if (currentProcessingNode != null) {
							final namedCS = getNamedCoordSystem(ref, currentProcessingNode);
							if (namedCS != null) {
								switch (namedCS) {
									case NamedGrid(system):
										switch (property) {
											case "width": cast(system.spacingX, Float);
											case "height": cast(system.spacingY, Float);
											default: null;
										}
									case NamedHex(system):
										switch (property) {
											case "width": system.hexLayout.size.x;
											case "height": system.hexLayout.size.y;
											default: null;
										}
								}
							} else null;
						} else null;
				}
			case RVMethodCall(ref, method, args):
				// $ctx.random() cannot be resolved statically
				null;
			case RVChainedMethodCall(base, property, _):
				if (property != "x" && property != "y") null;
				else switch (base) {
					case RVMethodCall(ref, method, args):
						final pt = resolveMethodCallToStaticPoint(ref, method, args);
						if (pt != null) (property == "x" ? pt.x : pt.y) else null;
					default:
						// A longer chain ($hex.cube(…).hexCorner(…)): the coordinate path's point
						final coord = bh.multianim.CoordinateSystems.CoordinateChains.ofChain(base);
						final pt = coord == null ? null : coordsToStaticXY(coord, Context.currentPos(), currentProcessingNode);
						if (pt != null) (property == "x" ? pt.x : pt.y) else null;
				}
			default: null;
		};
	}

	/** Process runtime iterators (TilesIterator, StateAnimIterator, ArrayIterator) via builder delegation.
	 *  These iterators need runtime data (sheet contents, .anim files, array values),
	 *  so we generate a runtime loop in the constructor. */
	static function processRuntimeRepeat(node:Node, varName:String, repeatType:RepeatType, parentField:String, fields:Array<Field>, ctorExprs:Array<Expr>,
			siblings:Array<{node:Node, fieldName:String}>, pos:Position):Void {
		// In a flow the items are spliced into it (builder parity: the flow places each): the loop
		// builds into the marker, and what it built moves in before the marker's end
		final inFlow = parentField != null && flowFieldNames.exists(parentField) && node.layer == -1;
		// Create a container for the repeat
		final containerName = "_e" + (elementCounter++);
		if (inFlow) {
			fields.push(makeField(containerName, FVar(macro :bh.multianim.MultiAnimBuilder.FlowSpliceMarker, null), [APrivate], pos));
			ctorExprs.push(macro $p{["this", containerName]} = new bh.multianim.MultiAnimBuilder.FlowSpliceMarker());
			final itemPropsExpr = repeatItemPropsExpr(node, macro $p{["this", containerName]});
			if (itemPropsExpr != null) ctorExprs.push(itemPropsExpr);
		} else {
			fields.push(makeField(containerName, FVar(macro :h2d.Object, null), [APrivate], pos));
			ctorExprs.push(macro $p{["this", containerName]} = new h2d.Object());

			ensureHexLayoutIfNeeded(node.pos, node, fields, ctorExprs, pos);
			final posExpr = withIterationOffset(generatePositionExpr(node.pos, containerName, pos, node), containerName, parentField);
			if (posExpr != null)
				ctorExprs.push(posExpr);
		}

		final runtimeRepeatSentinel = createSentinelIfConditional(node, parentField, fields, ctorExprs, pos);
		final parentRef = parentField != null ? (macro $p{["this", parentField]}) : (macro this);
		ctorExprs.push(emitAddToParent(parentRef, macro $p{["this", containerName]}, node.layer));
		if (inFlow)
			ctorExprs.push(macro $parentRef.addChild($p{["this", containerName]}.end));

		final visCond = generateVisibilityCondition(node, siblings, containerName, pos);
		if (visCond != null)
			visibilityEntries.push({fieldName: containerName, condition: visCond, paramRefs: extractConditionalParamRefs(node, siblings),
				sentinelField: runtimeRepeatSentinel, parentField: parentField, layer: node.layer, restoreFlowPropsExpr: null,
				spliceMarker: inFlow});
		siblings.push({node: node, fieldName: containerName});

		final containerRef = macro $p{["this", containerName]};

		// Set up runtime loop var mapping so rvToExpr generates runtime references
		runtimeLoopVars.set(varName, "_rt_i");

		// For array iterators, map the value variable to a runtime var; a frame iterator's picture
		// and a sheet's frame name are bound per iteration too, as the builder binds them (CG-37)
		switch (repeatType) {
			case ArrayIterator(valueVariableName, _):
				runtimeLoopVars.set(valueVariableName, "_rt_val");
				textLoopVars.set(valueVariableName, true);
			case TilesIterator(bitmapVarName, tilenameVarName, _, _):
				runtimeLoopVars.set(bitmapVarName, "_rt_tv");
				runtimeTileVars.set(bitmapVarName, true);
				if (tilenameVarName != null) {
					runtimeLoopVars.set(tilenameVarName, "_rt_tn");
					textLoopVars.set(tilenameVarName, true);
				}
			case StateAnimIterator(bitmapVarName, _, _, _):
				runtimeLoopVars.set(bitmapVarName, "_rt_tv");
				runtimeTileVars.set(bitmapVarName, true);
			default:
		}

		// The indexed names, slots and dynamicRefs the builder makes for the body (`#name[$i]`) go to a
		// sink of the repeat's own, as in a param-dependent repeat: the instance's getNamedDrawn /
		// getSlot / getDynamicRef reach them, and a rebuild evicts the previous items' entries
		final repeatSinkField = containerName + "_sink";
		fields.push(makeField(repeatSinkField, FVar(macro :bh.multianim.MultiAnimBuilder.SwitchArmResults, null), [APrivate], pos));
		ctorExprs.push(macro $p{["this", repeatSinkField]} = new bh.multianim.MultiAnimBuilder.SwitchArmResults(this._fireRebuildListeners));
		ctorExprs.push(macro $p{["this", repeatSinkField]}.tweenManager = this._pb.tweenManager);
		repeatSinkFields.push(repeatSinkField);
		noteLateExts([node]);
		final sinkRef = macro $p{["this", repeatSinkField]};
		final clearItems:Expr = inFlow
			? macro for (_rt_item in $containerRef.removeItems()) this._pb.resetRepeatSink($sinkRef, _rt_item)
			: macro {
				this._pb.resetRepeatSink($sinkRef, $containerRef);
				$containerRef.removeChildren();
			};

		// Build loop body expressions from child nodes
		final loopBodyExprs:Array<Expr> = [];
		final prevRepeatSinkField = currentRepeatSinkField;
		currentRepeatSinkField = repeatSinkField;
		generateRuntimeChildrenExprs(node.children, repeatType, containerRef, loopBodyExprs, pos);
		currentRepeatSinkField = prevRepeatSinkField;

		runtimeLoopVars.remove(varName);

		// Remove bitmap var from runtimeLoopVars (was set by generateRuntimeChildExprs indirectly — clean up)
		switch (repeatType) {
			case TilesIterator(bitmapVarName, tilenameVarName, _, _):
				runtimeLoopVars.remove(bitmapVarName);
				runtimeTileVars.remove(bitmapVarName);
				if (tilenameVarName != null) {
					runtimeLoopVars.remove(tilenameVarName);
					textLoopVars.remove(tilenameVarName);
				}
			case StateAnimIterator(bitmapVarName, _, _, _):
				runtimeLoopVars.remove(bitmapVarName);
				runtimeTileVars.remove(bitmapVarName);
			case ArrayIterator(valueVariableName, _):
				runtimeLoopVars.remove(valueVariableName);
				textLoopVars.remove(valueVariableName);
			default:
		}

		// Build the loop body block
		final loopBody:Expr = if (loopBodyExprs.length == 1)
			loopBodyExprs[0]
		else
			{expr: EBlock(loopBodyExprs), pos: pos};

		// A repeat over a sheet's or an animation's frames: built by a method, and built again when a
		// param its body (or its frames' selector) uses changes, so the body follows its params as in
		// the builder (which tracks them); built only once when nothing it uses is a param
		function emitFrameRepeat(fetchTiles:Expr, iteratorRefs:Array<String>, ?fetchNames:Expr):Void {
			final refs:Array<String> = [];
			collectArmParamRefs(node.children, refs);
			for (r in iteratorRefs)
				if (paramDefs != null && paramDefs.exists(r) && refs.indexOf(r) < 0) refs.push(r);
			final rebuildMethodName = "_rebuildFrameRepeat_" + containerName;
			final builtField = rebuildMethodName + "_built";
			fields.push(makeField(builtField, FVar(macro :Bool, macro false), [APrivate], pos));
			final rebuildBody:Array<Expr> = [];
			rebuildBody.push(macro if (!_rt_force && $p{["this", builtField]}) return);
			if (inFlow) {
				// Held, with its items, by a hidden enclosing spliced repeat: built by the pass that shows it
				rebuildBody.push(macro if ($containerRef.parent == null && $containerRef.held.length == 0) return);
			}
			rebuildBody.push(macro $p{["this", builtField]} = true);
			rebuildBody.push(clearItems);
			if (fetchNames != null)
				rebuildBody.push(macro {
					final _rt_tiles = $fetchTiles;
					final _rt_names:Array<String> = $fetchNames;
					for (_rt_i in 0..._rt_tiles.length) {
						final _rt_tv:h2d.Tile = _rt_tiles[_rt_i];
						final _rt_tn:String = _rt_i < _rt_names.length ? _rt_names[_rt_i] : "";
						$loopBody;
					}
				});
			else
				rebuildBody.push(macro {
					final _rt_tiles = $fetchTiles;
					for (_rt_i in 0..._rt_tiles.length) {
						final _rt_tv:h2d.Tile = _rt_tiles[_rt_i];
						$loopBody;
					}
				});
			if (inFlow)
				rebuildBody.push(macro $containerRef.spliceChildren());
			fields.push(makeMethod(rebuildMethodName, rebuildBody, [{name: "_rt_force", type: macro :Bool}], macro :Void, [APrivate], pos));
			ctorExprs.push(macro $i{rebuildMethodName}(false));
			if (refs.length > 0) {
				repeatForceUsesChangedParam = true;
				var forceExpr:Expr = macro _changedParam == null;
				for (r in refs)
					forceExpr = macro $forceExpr || _changedParam == $v{r};
				repeatRebuildEntries.push({callExpr: macro $i{rebuildMethodName}($forceExpr)});
			}
		}

		// Generate the tile-fetching code + loop
		switch (repeatType) {
			case TilesIterator(bitmapVarName, tilenameVarName, sheetName, tileFilter):
				final sheetStr = sheetName;
				final filterExpr:Expr = tileFilter != null ? macro $v{tileFilter} : macro null;
				emitFrameRepeat(macro this._pb.getSheetTiles($v{sheetStr}, $filterExpr), [],
					tilenameVarName != null ? macro this._pb.getSheetTileNames($v{sheetStr}, $filterExpr) : null);
				return; // spliced into a flow by its method

			case StateAnimIterator(bitmapVarName, animFilename, animationName, selectorRefs):
				final fileStr = animFilename;
				final selectorPairs:Array<Expr> = [];
				final iteratorRefs:Array<String> = collectParamRefs(animationName);
				for (k => v in selectorRefs) {
					final keyStr = k;
					final valExpr = rvToExpr(v);
					selectorPairs.push(macro $v{keyStr} => Std.string($valExpr));
					for (r in collectParamRefs(v)) iteratorRefs.push(r);
				}
				final selectorMapExpr:Expr = if (selectorPairs.length == 0) macro new Map() else {
					expr: EArrayDecl(selectorPairs),
					pos: pos,
				};
				final animNameExpr = rvToExpr(animationName);
				emitFrameRepeat(macro this._pb.getStateAnimTiles($v{fileStr}, Std.string($animNameExpr), $selectorMapExpr), iteratorRefs);
				return; // spliced into a flow by its method

			case ArrayIterator(valueVariableName, arrayName):
				final arrayField = "_" + arrayName;
				final arrayRef = macro $p{["this", arrayField]};
				final valAssign:Expr = macro final _rt_val = arr[_rt_i];
				final arrayLoopBody:Expr = {expr: EBlock([valAssign, loopBody]), pos: pos};
				// The array is the repeat's count (builder parity): the items are built again when it
				// is set, and when a conditional in the body flips. Any other param the body uses is
				// frozen, as in a repeat whose count is a param.
				final condRefs:Array<String> = [];
				if (node.children != null)
					for (child in node.children)
						collectSubtreeConditionalRefs(child, condRefs);
				final forcedRefs = repeatBodyForcedRefs(node.children, [arrayName]);
				if (node.children != null) {
					final rebuildTriggeredRefs = [arrayName].concat(forcedRefs);
					for (child in node.children)
						recordUntrackedParamsInSubtree(child, rebuildTriggeredRefs);
					recordUntrackedBodyParams(node.children, rebuildTriggeredRefs);
				}
				final rebuildMethodName = "_rebuildArrayRepeat_" + containerName;
				final builtField = rebuildMethodName + "_built";
				final builtArrayField = rebuildMethodName + "_arr";
				fields.push(makeField(builtField, FVar(macro :Bool, macro false), [APrivate], pos));
				fields.push(makeField(builtArrayField, FVar(macro :Array<String>, null), [APrivate], pos));
				final rebuildBody:Array<Expr> = [];
				rebuildBody.push(macro final arr:Array<String> = $arrayRef);
				rebuildBody.push(macro if (!_rt_force && $p{["this", builtField]} && arr == $p{["this", builtArrayField]}) return);
				if (inFlow) {
					// Held, with its items, by a hidden enclosing spliced repeat: built by the pass that
					// shows it (the trackers stay as they are), as rebuildRepeatChildren does
					rebuildBody.push(macro if ($containerRef.parent == null && $containerRef.held.length == 0) return);
				}
				rebuildBody.push(macro $p{["this", builtField]} = true);
				rebuildBody.push(macro $p{["this", builtArrayField]} = arr);
				rebuildBody.push(clearItems);
				rebuildBody.push(macro if (arr != null) for (_rt_i in 0...arr.length) $arrayLoopBody);
				if (inFlow)
					rebuildBody.push(macro $containerRef.spliceChildren());
				fields.push(makeMethod(rebuildMethodName, rebuildBody, [{name: "_rt_force", type: macro :Bool}], macro :Void, [APrivate], pos));
				ctorExprs.push(macro $i{rebuildMethodName}(false));
				var forceExpr:Expr = macro false;
				if (forcedRefs.length > 0) {
					repeatForceUsesChangedParam = true;
					forceExpr = macro _changedParam == null;
					for (r in forcedRefs)
						forceExpr = macro $forceExpr || _changedParam == $v{r};
				}
				repeatRebuildEntries.push({callExpr: macro $i{rebuildMethodName}($forceExpr)});
				return;

			default:
		}
		if (inFlow)
			ctorExprs.push(macro $p{["this", containerName]}.spliceChildren());
	}

	/** Generate runtime loop body expressions for a list of sibling child nodes, gating each
	 *  child on its conditional chain. The builder filters repeat-body children per iteration
	 *  via resolveConditionalChildren (MultiAnimBuilder.hx); mirror it here by wrapping each
	 *  conditional child's creation exprs in the chain-aware condition (params resolve to
	 *  `this._param` fields, loop vars to their runtime idents via condMapToExpr). Without the
	 *  gate, inline kinds (bitmap/text/...) render on every iteration regardless of
	 *  @()/@else/@default, and builder-forwarded @else/@default arms always build because
	 *  shouldBuildInFullMode alone has no sibling-chain context. */
	static function generateRuntimeChildrenExprs(children:Array<Node>, repeatType:RepeatType, containerRef:Expr, bodyExprs:Array<Expr>, pos:Position):Void {
		if (children == null) return;
		final chainSiblings:Array<{node:Node, fieldName:String}> = [];
		// A @final in the body is an alias its later siblings expand inline (with the runtime loop
		// variable): forwarding it to the builder built nothing and left `$W` lowering to a field
		// that does not exist. In scope for the rest of the body only.
		final bodyFinals:Array<String> = [];
		for (child in children) {
			switch (child.type) {
				case FINAL_VAR(finalName, finalExpr):
					if (!finalVarExprs.exists(finalName)) bodyFinals.push(finalName);
					finalVarExprs.set(finalName, finalExpr);
					chainSiblings.push({node: child, fieldName: ""});
					continue;
				default:
			}
			final visCond = generateVisibilityCondition(child, chainSiblings, "", pos);
			if (visCond != null) {
				final gated:Array<Expr> = [];
				generateRuntimeChildExprs(child, repeatType, containerRef, gated, pos);
				final gatedBlock:Expr = {expr: EBlock(gated), pos: pos};
				bodyExprs.push(macro if ($visCond) $gatedBlock);
			} else {
				generateRuntimeChildExprs(child, repeatType, containerRef, bodyExprs, pos);
			}
			chainSiblings.push({node: child, fieldName: ""});
		}
		for (finalName in bodyFinals)
			finalVarExprs.remove(finalName);
	}

	/** Generate runtime loop body expressions for a single child node of a runtime iterator.
	 *  For bitmap children, creates a bitmap from the tile array and positions it. */
	static function generateRuntimeChildExprs(child:Node, repeatType:RepeatType, containerRef:Expr, bodyExprs:Array<Expr>, pos:Position):Void {
		// Addressable-named children (#name / #name[$i] / #name[$x,$y]) inside a param-dependent
		// repeat must be built via the builder so their name/slot/dynamicRef registrations land in
		// the repeat sink and stay reachable from the instance's getUpdatable*/getSlot/getDynamicRef
		// dispatchers. The inline kinds below (bitmap/text/point/...) create the object directly and
		// would drop the registration. Slots/dynamicRefs already fall through to the builder via the
		// default arm; this also redirects named inline kinds. Unnamed inline children keep the fast path.
		final isAddressableName = switch (child.updatableName) {
			case UNTUpdatable(_) | UNTIndexed(_, _) | UNTIndexed2D(_, _, _): true;
			default: false;
		};
		if (isAddressableName) {
			emitRuntimeChildViaBuilder(child, bodyExprs, containerRef, pos);
			return;
		}
		switch (child.type) {
			case BITMAP(tileSource, hAlign, vAlign):
				// A TSReference binds the iterator's tile array ONLY when it names the
				// iterator's tile variable — any other reference (e.g. a `tile`-typed
				// programmable param) lowers through tileSourceToExpr like the builder,
				// which resolves TSReference by name. Range/step/array repeats declare
				// no _rt_tiles at all, so the old blanket match was also a compile error.
				final iterTileVar:Null<String> = switch (repeatType) {
					case TilesIterator(bitmapVarName, _, _, _): bitmapVarName;
					case StateAnimIterator(bitmapVarName, _, _, _): bitmapVarName;
					default: null;
				};
				final bitmapExpr:Expr = switch (tileSource) {
					case TSReference(ref) if (iterTileVar != null && ref == iterTileVar):
						macro _rt_tiles[_rt_i];
					default:
						tileSourceToExpr(tileSource);
				};
				// Collect all statements into a single block so _rt_bmp is in scope
				final stmts:Array<Expr> = [];
				// Apply hAlign/vAlign via tile.sub() dx/dy, matching generateBitmapCreate
				final hasPivot = tileSource.match(TSPivot(_, _, _));
				var dxExpr:Expr = if (hasPivot) macro _rt_tile.dx else switch (hAlign) {
					case Center: macro -(_rt_tile.width * 0.5);
					case Right: macro -_rt_tile.width;
					default: macro 0.0;
				};
				var dyExpr:Expr = if (hasPivot) macro _rt_tile.dy else switch (vAlign) {
					case Center: macro -(_rt_tile.height * 0.5);
					case Bottom: macro -_rt_tile.height;
					default: macro 0.0;
				};
				stmts.push(macro final _rt_tile = $bitmapExpr);
				// a sheet's picture whose atlas entry says `origin: frame`: placed in its frame, as generateBitmapCreate does
				final rtFrameExpr = switch (tileSource) {
					case TSReference(ref) if (iterTileVar != null && ref == iterTileVar): null;
					default: framedFrameExpr(tileSource);
				};
				if (rtFrameExpr != null) {
					final anchor = frameAnchorOf(tileSource, hAlign, vAlign);
					final axExpr = macro $v{anchor.x};
					final ayExpr = macro $v{anchor.y};
					stmts.push(macro final _rt_frame = $rtFrameExpr);
					stmts.push(macro final _rt_bmp = new bh.base.FramedBitmap(_rt_frame != null ? bh.base.FramedBitmap.placed(_rt_tile, _rt_frame, $axExpr,
						$ayExpr) : _rt_tile.sub(0, 0, _rt_tile.width, _rt_tile.height, $dxExpr, $dyExpr)));
					stmts.push(macro _rt_bmp.setFrame(_rt_frame, $axExpr, $ayExpr));
				} else if (child.flipX == true || child.flipY == true)
					stmts.push(macro final _rt_bmp = new bh.base.FramedBitmap(_rt_tile.sub(0, 0, _rt_tile.width, _rt_tile.height, $dxExpr, $dyExpr)));
				else
					stmts.push(macro final _rt_bmp = new h2d.Bitmap(_rt_tile.sub(0, 0, _rt_tile.width, _rt_tile.height, $dxExpr, $dyExpr)));
				// `flipX:` / `flipY:`: its picture mirrored where it is drawn, as the builder's
				if (child.flipX == true || child.flipY == true)
					stmts.push(macro (cast _rt_bmp : bh.base.FramedBitmap).setMirror($v{child.flipX == true}, $v{child.flipY == true}));
				stmts.push(macro $containerRef.addChild(_rt_bmp));
				// A ground drawn by a shader: the bitmap is given it as its filter, as generateBitmapCreate does
				switch tileSource {
					case TSGenerated(ShaderGround(name, _, _, args)):
						final argsArr = customFilterArgsExpr(args, pos);
						stmts.push(macro _rt_bmp.filter = bh.base.FilterManager.groundFilterIn(null, $v{name}, $argsArr,
							(n:String) -> this._pb.paletteColors(n)));
					default:
				}
				if (child.pos != null) {
					switch (child.pos) {
						case OFFSET(x, y):
							final xExpr = rvToExpr(x);
							final yExpr = rvToExpr(y);
							stmts.push(macro _rt_bmp.setPosition($xExpr, $yExpr));
						default:
					}
				}
				if (child.scale != null) {
					final scaleExpr = rvToExpr(child.scale);
					stmts.push(macro _rt_bmp.scaleX = $scaleExpr);
					stmts.push(macro _rt_bmp.scaleY = ${scaleYOf(child, scaleExpr)});
				}
				if (child.rotation != null) {
					final rotExpr = rvToExpr(child.rotation);
					stmts.push(macro _rt_bmp.rotation = hxd.Math.degToRad($rotExpr));
				}
				if (child.alpha != null) {
					final alphaExpr = rvToExpr(child.alpha);
					stmts.push(macro _rt_bmp.alpha = $alphaExpr);
				}
				pushRuntimeSmooth(child, macro _rt_bmp, stmts);
				bodyExprs.push({expr: EBlock(stmts), pos: pos});

			case POINT:
				final ptStmts:Array<Expr> = [];
				ptStmts.push(macro final _rt_obj = new h2d.Object());
				ptStmts.push(macro $containerRef.addChild(_rt_obj));
				if (child.pos != null) {
					switch (child.pos) {
						case OFFSET(x, y):
							final xExpr = rvToExpr(x);
							final yExpr = rvToExpr(y);
							ptStmts.push(macro _rt_obj.setPosition($xExpr, $yExpr));
						default:
					}
				}
				if (child.scale != null) {
					final scaleExpr = rvToExpr(child.scale);
					ptStmts.push(macro _rt_obj.scaleX = $scaleExpr);
					ptStmts.push(macro _rt_obj.scaleY = ${scaleYOf(child, scaleExpr)});
				}
				if (child.rotation != null) {
					final rotExpr = rvToExpr(child.rotation);
					ptStmts.push(macro _rt_obj.rotation = hxd.Math.degToRad($rotExpr));
				}
				if (child.alpha != null) {
					final alphaExpr = rvToExpr(child.alpha);
					ptStmts.push(macro _rt_obj.alpha = $alphaExpr);
				}
				// Recurse into point's children with _rt_obj as parent
				generateRuntimeChildrenExprs(child.children, repeatType, macro _rt_obj, ptStmts, pos);
				pushRuntimeSmooth(child, macro _rt_obj, ptStmts);
				bodyExprs.push({expr: EBlock(ptStmts), pos: pos});

			case TEXT(textDef) | RICHTEXT(textDef):
				final isRichText = child.type.match(RICHTEXT(_));
				final stmts:Array<Expr> = [];
				final fontExpr = rvToExpr(textDef.fontName);
				if (isRichText) {
					stmts.push(macro final _rt_txt = new h2d.HtmlText(this._pb.loadFont($fontExpr)));
					stmts.push(macro {
						final ht:h2d.HtmlText = cast _rt_txt;
						ht.loadFont = (name) -> this._pb.loadFont(name);
					});
				} else {
					stmts.push(macro final _rt_txt = new bh.base.InkText(this._pb.loadFont($fontExpr)));
				}
				stmts.push(macro $containerRef.addChild(_rt_txt));

				final colorExpr = rvToExpr(textDef.color);
				stmts.push(macro bh.base.HeapsUtils.setTextColor(_rt_txt, $colorExpr));

				final textExpr = rvToExpr(textDef.text, true);
				if (isRichText) {
					final styleNames = TextMarkupConverter.styleNamesOf(textDef.styles);
					stmts.push(macro _rt_txt.text = bh.multianim.TextMarkupConverter.convert(Std.string($textExpr), $v{styleNames}));
				} else {
					stmts.push(macro _rt_txt.text = Std.string($textExpr));
				}

				switch (textDef.halign) {
					case Right: stmts.push(macro _rt_txt.textAlign = Right);
					case Center: stmts.push(macro _rt_txt.textAlign = Center);
					default: stmts.push(macro _rt_txt.textAlign = Left);
				}

				{
					// $param-dependent scale: emit the runtime scale expression as the
					// divisor instead of silently baking 1.0 (same as generateTextCreate).
					final staticScale:Null<Float> = child.scale != null ? absOrNull(resolveRVStatic(child.scale)) : 1.0;
					final scaleDivExpr:Expr = if (staticScale != null) {
						final sv:Float = staticScale;
						macro $v{sv};
					} else macro Math.abs(${rvToExpr(child.scale)});
					switch (textDef.textAlignWidth) {
						case TAWValue(value):
							final staticVal = resolveRVStatic(value);
							if (staticVal != null && staticScale != null) {
								final adjustedWidth:Float = staticVal / staticScale;
								stmts.push(macro _rt_txt.maxWidth = $v{adjustedWidth});
							} else {
								final valExpr = if (staticVal != null) {
									final vv:Float = staticVal;
									macro $v{vv};
								} else rvToExpr(value);
								stmts.push(macro _rt_txt.maxWidth = $valExpr / $scaleDivExpr);
							}
						case TAWGrid:
							final grid = getGridFromNode(child);
							if (grid != null) {
								if (staticScale != null) {
									final adjustedWidth:Float = grid.spacingX / staticScale;
									stmts.push(macro _rt_txt.maxWidth = $v{adjustedWidth});
								} else {
									final spacing:Float = grid.spacingX;
									final spacingExpr = macro $v{spacing};
									stmts.push(macro _rt_txt.maxWidth = $spacingExpr / $scaleDivExpr);
								}
							}
						default:
					}
				}

				if (textDef.letterSpacing != 0)
					stmts.push(macro _rt_txt.letterSpacing = $v{textDef.letterSpacing});
				if (textDef.lineSpacing != 0)
					stmts.push(macro _rt_txt.lineSpacing = $v{textDef.lineSpacing});
				stmts.push(macro _rt_txt.lineBreak = $v{textDef.lineBreak});

				if (textDef.dropShadowXY != null) {
					final dx:Float = textDef.dropShadowXY.x;
					final dy:Float = textDef.dropShadowXY.y;
					final color:Int = textDef.dropShadowColor;
					final alpha:Float = textDef.dropShadowAlpha;
					stmts.push(macro _rt_txt.dropShadow = {dx: $v{dx}, dy: $v{dy}, color: $v{color}, alpha: $v{alpha}});
				}

				if (child.pos != null) {
					switch (child.pos) {
						case OFFSET(x, y):
							final xExpr = rvToExpr(x);
							final yExpr = rvToExpr(y);
							stmts.push(macro _rt_txt.setPosition($xExpr, $yExpr));
						default:
					}
				}
				if (child.scale != null) {
					final scaleExpr = rvToExpr(child.scale);
					stmts.push(macro _rt_txt.scaleX = $scaleExpr);
					stmts.push(macro _rt_txt.scaleY = ${scaleYOf(child, scaleExpr)});
				}
				if (child.rotation != null) {
					final rotExpr = rvToExpr(child.rotation);
					stmts.push(macro _rt_txt.rotation = hxd.Math.degToRad($rotExpr));
				}
				if (child.alpha != null) {
					final alphaExpr = rvToExpr(child.alpha);
					stmts.push(macro _rt_txt.alpha = $alphaExpr);
				}
				pushRuntimeSmooth(child, macro _rt_txt, stmts);
				bodyExprs.push({expr: EBlock(stmts), pos: pos});

			case NINEPATCH(sheet, tilename, width, height, mode, index, fps):
				final stmts:Array<Expr> = [];
				final sheetExpr = rvToExpr(sheet, true);
				final tileExpr = rvToExpr(tilename, true);
				final wExpr = rvToExpr(width);
				final hExpr = rvToExpr(height);
				final indexExpr = index == null ? macro 0 : rvToExprInt(index);
				final tiled = ninePatchTiled(child, mode, true);
				if (fps != null) {
					final fpsExpr = rvToExpr(fps);
					stmts.push(macro final _rt_sg = this._pb.load9PatchAnimated(Std.string($sheetExpr), Std.string($tileExpr), $fpsExpr));
					if (index != null) stmts.push(macro _rt_sg.seek($indexExpr));
				} else
					stmts.push(macro final _rt_sg = this._pb.load9Patch(Std.string($sheetExpr), Std.string($tileExpr), $indexExpr));
				stmts.push(macro _rt_sg.width = $wExpr);
				stmts.push(macro _rt_sg.height = $hExpr);
				stmts.push(macro bh.multianim.ProgrammableBuilder.setNinePatchMode(_rt_sg, $v{tiled}));
				stmts.push(macro $containerRef.addChild(_rt_sg));
				if (child.pos != null) {
					switch (child.pos) {
						case OFFSET(x, y):
							final xExpr = rvToExpr(x);
							final yExpr = rvToExpr(y);
							stmts.push(macro _rt_sg.setPosition($xExpr, $yExpr));
						default:
					}
				}
				if (child.scale != null) {
					final scaleExpr = rvToExpr(child.scale);
					stmts.push(macro _rt_sg.scaleX = $scaleExpr);
					stmts.push(macro _rt_sg.scaleY = ${scaleYOf(child, scaleExpr)});
				}
				if (child.rotation != null) {
					final rotExpr = rvToExpr(child.rotation);
					stmts.push(macro _rt_sg.rotation = hxd.Math.degToRad($rotExpr));
				}
				if (child.alpha != null) {
					final alphaExpr = rvToExpr(child.alpha);
					stmts.push(macro _rt_sg.alpha = $alphaExpr);
				}
				pushRuntimeSmooth(child, macro _rt_sg, stmts);
				bodyExprs.push({expr: EBlock(stmts), pos: pos});

			case GRAPHICS(elements):
				final stmts:Array<Expr> = [];
				stmts.push(macro final _rt_g = new bh.multianim.KeepGraphics());
				stmts.push(macro $containerRef.addChild(_rt_g));
				for (item in elements) {
					final drawExprs = generateGraphicsElementExprs(macro _rt_g, item.element, item.pos, child, pos, item.edge);
					for (de in drawExprs)
						stmts.push(de);
				}
				if (child.pos != null) {
					switch (child.pos) {
						case OFFSET(x, y):
							final xExpr = rvToExpr(x);
							final yExpr = rvToExpr(y);
							stmts.push(macro _rt_g.setPosition($xExpr, $yExpr));
						default:
					}
				}
				if (child.scale != null) {
					final scaleExpr = rvToExpr(child.scale);
					stmts.push(macro _rt_g.scaleX = $scaleExpr);
					stmts.push(macro _rt_g.scaleY = ${scaleYOf(child, scaleExpr)});
				}
				if (child.rotation != null) {
					final rotExpr = rvToExpr(child.rotation);
					stmts.push(macro _rt_g.rotation = hxd.Math.degToRad($rotExpr));
				}
				if (child.alpha != null) {
					final alphaExpr = rvToExpr(child.alpha);
					stmts.push(macro _rt_g.alpha = $alphaExpr);
				}
				pushRuntimeSmooth(child, macro _rt_g, stmts);
				bodyExprs.push({expr: EBlock(stmts), pos: pos});

			case PIXELS(shapes):
				final stmts:Array<Expr> = [];
				// Resolve all shapes at compile time for bounds calculation
				var allStatic = true;
				var staticShapes:Array<{type:String, x1:Float, y1:Float, x2:Float, y2:Float, w:Float, h:Float, color:Null<Int>, filled:Bool}> = [];
				for (s in shapes) {
					switch (s) {
						case LINE(line):
							final startXY = coordsToStaticXY(line.start, pos, child);
							final endXY = coordsToStaticXY(line.end, pos, child);
							final c = resolveRVStatic(line.color);
							if (startXY != null && endXY != null && c != null)
								staticShapes.push({type: "line", x1: startXY.x, y1: startXY.y, x2: endXY.x, y2: endXY.y, w: 0, h: 0, color: colorOfStatic(c), filled: false});
							else allStatic = false;
						case RECT(rect) | FILLED_RECT(rect):
							final startXY = coordsToStaticXY(rect.start, pos, child);
							final w = staticWholeNumber(rect.width);
							final h = staticWholeNumber(rect.height);
							final c = resolveRVStatic(rect.color);
							final filled = switch (s) { case FILLED_RECT(_): true; default: false; };
							if (startXY != null && w != null && h != null && c != null)
								staticShapes.push({type: "rect", x1: startXY.x, y1: startXY.y, x2: 0, y2: 0, w: w, h: h, color: colorOfStatic(c), filled: filled});
							else allStatic = false;
						case PIXEL(pixel):
							final xy = coordsToStaticXY(pixel.pos, pos, child);
							final c = resolveRVStatic(pixel.color);
							if (xy != null && c != null)
								staticShapes.push({type: "pixel", x1: xy.x, y1: xy.y, x2: 0, y2: 0, w: 0, h: 0, color: colorOfStatic(c), filled: false});
							else allStatic = false;
					}
				}
				if (allStatic && staticShapes.length > 0) {
					var minX:Int = 0x7FFFFFFF; var minY:Int = 0x7FFFFFFF;
					var maxX:Int = -0x80000000; var maxY:Int = -0x80000000;
					for (s in staticShapes) {
						switch (s.type) {
							case "line":
								final ix1 = Math.round(s.x1); final iy1 = Math.round(s.y1);
								final ix2 = Math.round(s.x2); final iy2 = Math.round(s.y2);
								if (ix1 < minX) minX = ix1; if (iy1 < minY) minY = iy1;
								if (ix2 < minX) minX = ix2; if (iy2 < minY) minY = iy2;
								if (ix1 > maxX) maxX = ix1; if (iy1 > maxY) maxY = iy1;
								if (ix2 > maxX) maxX = ix2; if (iy2 > maxY) maxY = iy2;
							case "rect":
								final ix = Math.round(s.x1); final iy = Math.round(s.y1);
								final iw = Math.round(s.w); final ih = Math.round(s.h);
								if (ix < minX) minX = ix; if (iy < minY) minY = iy;
								if (ix + iw + 1 > maxX) maxX = ix + iw + 1;
								if (iy + ih + 1 > maxY) maxY = iy + ih + 1;
							case "pixel":
								final ix = Math.round(s.x1); final iy = Math.round(s.y1);
								if (ix < minX) minX = ix; if (iy < minY) minY = iy;
								if (ix > maxX) maxX = ix; if (iy > maxY) maxY = iy;
							default:
						}
					}
					final width:Int = maxX - minX + 1;
					final height:Int = maxY - minY + 1;
					stmts.push(macro final _rt_pl = new bh.base.PixelLine.PixelLines($v{width}, $v{height}));
					stmts.push(macro $containerRef.addChild(_rt_pl));
					stmts.push(macro _rt_pl.setPosition($v{minX}, $v{minY}));
					for (s in staticShapes) {
						switch (s.type) {
							case "line":
								final ix1:Int = Math.round(s.x1) - minX; final iy1:Int = Math.round(s.y1) - minY;
								final ix2:Int = Math.round(s.x2) - minX; final iy2:Int = Math.round(s.y2) - minY;
								var c:Int = s.color;
								stmts.push(macro _rt_pl.line($v{ix1}, $v{iy1}, $v{ix2}, $v{iy2}, $v{c}));
							case "rect":
								final ix:Int = Math.round(s.x1) - minX; final iy:Int = Math.round(s.y1) - minY;
								final iw:Int = Math.round(s.w); final ih:Int = Math.round(s.h);
								var c:Int = s.color;
								if (s.filled)
									stmts.push(macro _rt_pl.filledRect($v{ix}, $v{iy}, $v{iw}, $v{ih}, $v{c}));
								else
									stmts.push(macro _rt_pl.rect($v{ix}, $v{iy}, $v{iw}, $v{ih}, $v{c}));
							case "pixel":
								final ix:Int = Math.round(s.x1) - minX; final iy:Int = Math.round(s.y1) - minY;
								var c:Int = s.color;
								stmts.push(macro _rt_pl.pixel($v{ix}, $v{iy}, $v{c}));
							default:
						}
					}
					stmts.push(macro _rt_pl.updateBitmap());
					pushRuntimeSmooth(child, macro _rt_pl, stmts);
				}
				bodyExprs.push({expr: EBlock(stmts), pos: pos});

			case MASK(w, h):
				final stmts:Array<Expr> = [];
				final wExpr = rvToExpr(w);
				final hExpr = rvToExpr(h);
				stmts.push(macro final _rt_mask = new h2d.Mask(Math.round($wExpr), Math.round($hExpr)));
				stmts.push(macro $containerRef.addChild(_rt_mask));
				if (child.pos != null) {
					switch (child.pos) {
						case OFFSET(x, y):
							final xExpr = rvToExpr(x);
							final yExpr = rvToExpr(y);
							stmts.push(macro _rt_mask.setPosition($xExpr, $yExpr));
						default:
					}
				}
				if (child.scale != null) {
					final scaleExpr = rvToExpr(child.scale);
					stmts.push(macro _rt_mask.scaleX = $scaleExpr);
					stmts.push(macro _rt_mask.scaleY = ${scaleYOf(child, scaleExpr)});
				}
				if (child.rotation != null) {
					final rotExpr = rvToExpr(child.rotation);
					stmts.push(macro _rt_mask.rotation = hxd.Math.degToRad($rotExpr));
				}
				if (child.alpha != null) {
					final alphaExpr = rvToExpr(child.alpha);
					stmts.push(macro _rt_mask.alpha = $alphaExpr);
				}
				generateRuntimeChildrenExprs(child.children, repeatType, macro _rt_mask, stmts, pos);
				pushRuntimeSmooth(child, macro _rt_mask, stmts);
				bodyExprs.push({expr: EBlock(stmts), pos: pos});

			case LAYERS:
				final stmts:Array<Expr> = [];
				stmts.push(macro final _rt_layers = new h2d.Layers());
				stmts.push(macro $containerRef.addChild(_rt_layers));
				if (child.pos != null) {
					switch (child.pos) {
						case OFFSET(x, y):
							final xExpr = rvToExpr(x);
							final yExpr = rvToExpr(y);
							stmts.push(macro _rt_layers.setPosition($xExpr, $yExpr));
						default:
					}
				}
				if (child.scale != null) {
					final scaleExpr = rvToExpr(child.scale);
					stmts.push(macro _rt_layers.scaleX = $scaleExpr);
					stmts.push(macro _rt_layers.scaleY = ${scaleYOf(child, scaleExpr)});
				}
				if (child.rotation != null) {
					final rotExpr = rvToExpr(child.rotation);
					stmts.push(macro _rt_layers.rotation = hxd.Math.degToRad($rotExpr));
				}
				if (child.alpha != null) {
					final alphaExpr = rvToExpr(child.alpha);
					stmts.push(macro _rt_layers.alpha = $alphaExpr);
				}
				generateRuntimeChildrenExprs(child.children, repeatType, macro _rt_layers, stmts, pos);
				pushRuntimeSmooth(child, macro _rt_layers, stmts);
				bodyExprs.push({expr: EBlock(stmts), pos: pos});

			case FLOW(maxWidth, maxHeight, minWidth, minHeight, lineHeight, colWidth, layout, paddingTop, paddingBottom, paddingLeft, paddingRight, horizontalSpacing, verticalSpacing, debug, multiline, bgSheet, bgTile, overflow, fillWidth, fillHeight, reverse, hAlign, vAlign, bgMode):
				final stmts:Array<Expr> = [];
				stmts.push(macro final _rt_flow = new h2d.Flow());
				stmts.push(macro $containerRef.addChild(_rt_flow));
				if (maxWidth != null) stmts.push(macro _rt_flow.maxWidth = ${rvToExprInt(maxWidth)});
				if (maxHeight != null) stmts.push(macro _rt_flow.maxHeight = ${rvToExprInt(maxHeight)});
				if (minWidth != null) stmts.push(macro _rt_flow.minWidth = ${rvToExprInt(minWidth)});
				if (minHeight != null) stmts.push(macro _rt_flow.minHeight = ${rvToExprInt(minHeight)});
				if (lineHeight != null) stmts.push(macro _rt_flow.lineHeight = ${rvToExprInt(lineHeight)});
				if (colWidth != null) stmts.push(macro _rt_flow.colWidth = ${rvToExprInt(colWidth)});
				if (layout != null) {
					switch (layout) {
						case MFLHorizontal: stmts.push(macro _rt_flow.layout = h2d.Flow.FlowLayout.Horizontal);
						case MFLVertical: stmts.push(macro _rt_flow.layout = h2d.Flow.FlowLayout.Vertical);
						case MFLStack: stmts.push(macro _rt_flow.layout = h2d.Flow.FlowLayout.Stack);
					}
				}
				if (paddingTop != null) stmts.push(macro _rt_flow.paddingTop = ${rvToExprInt(paddingTop)});
				if (paddingBottom != null) stmts.push(macro _rt_flow.paddingBottom = ${rvToExprInt(paddingBottom)});
				if (paddingLeft != null) stmts.push(macro _rt_flow.paddingLeft = ${rvToExprInt(paddingLeft)});
				if (paddingRight != null) stmts.push(macro _rt_flow.paddingRight = ${rvToExprInt(paddingRight)});
				if (horizontalSpacing != null) stmts.push(macro _rt_flow.horizontalSpacing = ${rvToExprInt(horizontalSpacing)});
				if (verticalSpacing != null) stmts.push(macro _rt_flow.verticalSpacing = ${rvToExprInt(verticalSpacing)});
				if (debug) stmts.push(macro _rt_flow.debug = true);
				if (multiline) stmts.push(macro _rt_flow.multiline = true);
				if (overflow != null) {
					switch (overflow) {
						case MFOExpand: stmts.push(macro _rt_flow.overflow = h2d.Flow.FlowOverflow.Expand);
						case MFOLimit: stmts.push(macro _rt_flow.overflow = h2d.Flow.FlowOverflow.Limit);
						case MFOScroll: stmts.push(macro _rt_flow.overflow = h2d.Flow.FlowOverflow.Scroll);
						case MFOHidden: stmts.push(macro _rt_flow.overflow = h2d.Flow.FlowOverflow.Hidden);
					}
				} else {
					stmts.push(macro _rt_flow.overflow = h2d.Flow.FlowOverflow.Limit);
				}
				if (fillWidth) stmts.push(macro _rt_flow.fillWidth = true);
				if (fillHeight) stmts.push(macro _rt_flow.fillHeight = true);
				if (reverse) stmts.push(macro _rt_flow.reverse = true);
				if (hAlign != null) stmts.push(macro _rt_flow.horizontalAlign = ${flowAlignToExpr(hAlign)});
				if (vAlign != null) stmts.push(macro _rt_flow.verticalAlign = ${flowAlignToExpr(vAlign)});
				if (bgSheet != null && bgTile != null) {
					final sheetExpr = rvToExpr(bgSheet, true);
					final tileExpr = rvToExpr(bgTile, true);
					stmts.push(macro {
						final _rt_bg = this._pb.load9Patch(Std.string($sheetExpr), Std.string($tileExpr));
						_rt_flow.borderLeft = _rt_bg.borderLeft;
						_rt_flow.borderRight = _rt_bg.borderRight;
						_rt_flow.borderTop = _rt_bg.borderTop;
						_rt_flow.borderBottom = _rt_bg.borderBottom;
						_rt_flow.backgroundTile = _rt_bg.tile;
					});
					if (ninePatchTiled(child, bgMode, false))
						stmts.push(macro @:privateAccess bh.multianim.ProgrammableBuilder.setNinePatchMode(_rt_flow.background, true));
				}
				if (child.pos != null) {
					switch (child.pos) {
						case OFFSET(x, y):
							final xExpr = rvToExpr(x);
							final yExpr = rvToExpr(y);
							stmts.push(macro _rt_flow.setPosition($xExpr, $yExpr));
						default:
					}
				}
				if (child.scale != null) {
					final scaleExpr = rvToExpr(child.scale);
					stmts.push(macro _rt_flow.scaleX = $scaleExpr);
					stmts.push(macro _rt_flow.scaleY = ${scaleYOf(child, scaleExpr)});
				}
				if (child.rotation != null) {
					final rotExpr = rvToExpr(child.rotation);
					stmts.push(macro _rt_flow.rotation = hxd.Math.degToRad($rotExpr));
				}
				if (child.alpha != null) {
					final alphaExpr = rvToExpr(child.alpha);
					stmts.push(macro _rt_flow.alpha = $alphaExpr);
				}
				generateRuntimeChildrenExprs(child.children, repeatType, macro _rt_flow, stmts, pos);
				pushRuntimeSmooth(child, macro _rt_flow, stmts);
				bodyExprs.push({expr: EBlock(stmts), pos: pos});

			default:
				// Forward unsupported node types (INTERACTIVE, STATIC_REF, DYNAMIC_REF, PARTICLES,
				// STATEANIM, TILEGROUP, PLACEHOLDER, SWITCH, nested REPEAT, SLOT, APPLY, SPACER, ...)
				// to the builder at runtime.
				emitRuntimeChildViaBuilder(child, bodyExprs, containerRef, pos);
		}
	}

	/** Emit the runtime builder-forwarding block for one repeat-body child: build the node via
	 *  buildNodeByUniqueNameWithParams (so `$param` and loop-var refs resolve — the bare
	 *  buildNodeByUniqueName path doesn't set up builder state and errors with "reference X does not
	 *  exist") and add the result under `containerRef`. When the current param-dependent repeat has a
	 *  sink (currentRepeatSinkField), it is passed through so the node's slot / dynamicRef / indexed-
	 *  name registrations persist and stay reachable from the instance dispatchers. */
	static function emitRuntimeChildViaBuilder(child:Node, bodyExprs:Array<Expr>, containerRef:Expr, pos:Position):Void {
		final progName = currentProgrammableName;
		final nodeName = child.uniqueNodeName;
		final sinkExpr:Expr = currentRepeatSinkField != null ? macro $p{["this", currentRepeatSinkField]} : macro null;
		final mapExprs:Array<Expr> = [macro final _rt_pp = new Map<String, Dynamic>()];
		for (pn in paramNames) {
			mapExprs.push(macro _rt_pp.set($v{pn}, $p{["this", "_" + pn]}));
		}
		// The loop variables of unrolled repeatables around this one, each this copy's value: the
		// builder reads them where the element uses them (`#card[$row * 3 + $c]`, a position)
		for (loopVar => loopValue in loopVarSubstitutions)
			if (!runtimeLoopVars.exists(loopVar))
				mapExprs.push(macro _rt_pp.set($v{loopVar}, $v{loopValue}));
		for (loopVar => loopIdent in runtimeLoopVars) {
			mapExprs.push(macro _rt_pp.set($v{loopVar}, $i{loopIdent}));
		}
		// Built straight into the container, as the builder places it: a repeat with no container of
		// its own puts every item there (handed back as one object, all but the first were lost)
		mapExprs.push(macro this._pb.buildNodeByUniqueNameWithParams($v{progName}, $v{nodeName}, _rt_pp, $sinkExpr, $containerRef));
		bodyExprs.push({expr: EBlock(mapExprs), pos: pos});
	}

	/** Walk a subtree and record `$param` refs inside slots that the param-dep-repeat fallback
	 *  leaves unwired (INTERACTIVE id/metadata, STATEANIM/STATEANIM_CONSTRUCT selectors +
	 *  animName/fps, DYNAMIC_REF/STATIC_REF target + parameters, TILEMAP_FILL terrain and size, per-node pos / scale / rotation
	 *  / alpha / tint / filter, and child conditional refs — codegen's rebuildRepeatEntries
	 *  only re-fires when the count itself changes). The normal processChildren walk calls
	 *  recordUntrackedParams inline for each kind, but generateRuntimeChildExprs (the param-
	 *  dependent-repeat fallback) emits the subtree via buildNodeByUniqueNameWithParams and
	 *  skips that pass — so without this helper, setParameter on a param that flows into one of
	 *  those slots inside a param-dep repeat would silently no-op instead of throwing
	 *  "untracked_param".
	 *
	 *  `countParamRefs` lists refs that ARE wired to fire a rebuild via _rebuildRepeat_X
	 *  (the iterator-spec count expression). Those refs must NOT be marked untracked —
	 *  setParameter on the count successfully rebuilds the body. */
	static function recordUntrackedParamsInSubtree(node:Node, countParamRefs:Null<Array<String>>):Void {
		if (node == null) return;
		inline function filterAndRecord(refs:Array<String>, reason:String):Void {
			if (countParamRefs == null || countParamRefs.length == 0) {
				recordUntrackedParams(refs, reason);
				return;
			}
			final kept:Array<String> = [];
			for (r in refs) if (countParamRefs.indexOf(r) < 0) kept.push(r);
			if (kept.length > 0) recordUntrackedParams(kept, reason);
		}
		switch (node.type) {
			case INTERACTIVE(_, _, id, _, metadata):
				filterAndRecord(collectParamRefs(id), "interactive id");
				if (metadata != null) {
					for (entry in metadata) {
						filterAndRecord(collectParamRefs(entry.key), "interactive metadata key");
						filterAndRecord(collectParamRefs(entry.value), "interactive metadata value");
					}
				}
			case STATEANIM(filename, _, selectorReferences, seek):
				filterAndRecord(collectParamRefs(filename), "stateanim file");
				if (selectorReferences != null) {
					for (k => v in selectorReferences)
						filterAndRecord(collectParamRefs(v), 'stateanim selector "$k"');
				}
				if (seek != null)
					filterAndRecord(collectParamRefs(StateAnimSeekTools.value(seek)), StateAnimSeekTools.reason(seek));
			case STATEANIM_CONSTRUCT(_, construct, _):
				if (construct != null) {
					for (key => value in construct) {
						switch value {
							case IndexedSheet(_, animName, fps, _, _):
								filterAndRecord(collectParamRefs(animName), 'stateanim_construct animName "$key"');
								filterAndRecord(collectParamRefs(fps), 'stateanim_construct fps "$key"');
						}
					}
				}
			case DYNAMIC_REF(_, programmableRef, parameters):
				filterAndRecord(collectParamRefs(programmableRef), "param-dep repeat: dynamicRef target");
				if (parameters != null)
					for (_ => value in parameters)
						filterAndRecord(collectParamRefs(value), "param-dep repeat: dynamicRef parameter");
			case STATIC_REF(_, programmableRef, parameters):
				filterAndRecord(collectParamRefs(programmableRef), "param-dep repeat: staticRef target");
				if (parameters != null)
					for (_ => value in parameters)
						filterAndRecord(collectParamRefs(value), "param-dep repeat: staticRef parameter");
			case TILEMAP_FILL(_, _, terrain, cols, rows):
				filterAndRecord(collectParamRefs(terrain), "param-dep repeat: tilemap fill terrain");
				filterAndRecord(collectParamRefs(cols), "param-dep repeat: tilemap fill cols");
				filterAndRecord(collectParamRefs(rows), "param-dep repeat: tilemap fill rows");
			case VIEW3D(def):
				for (v in [def.scene, def.width, def.height, def.speed, def.clear])
					if (v != null)
						filterAndRecord(collectParamRefs(v), "param-dep repeat: view3d setting");
			case MODEL3D(def):
				for (v in Model3DTools.values(def))
					filterAndRecord(collectParamRefs(v), "param-dep repeat: model3d setting");
			default:
		}
		// Conditional refs: codegen rebuilds only on count change, so conditional gates inside
		// a runtime-rebuilt body are silent no-op unless marked.
		switch (node.conditionals) {
			case Conditional(values, _):
				final cRefs:Array<String> = [];
				for (paramName => condValue in values) {
					if (cRefs.indexOf(paramName) < 0) cRefs.push(paramName);
					collectConditionalValueParamRefs(condValue, cRefs);
				}
				filterAndRecord(cRefs, "param-dep repeat: conditional gate");
			case ConditionalElse(values):
				if (values != null) {
					final cRefs:Array<String> = [];
					for (paramName => condValue in values) {
						if (cRefs.indexOf(paramName) < 0) cRefs.push(paramName);
						collectConditionalValueParamRefs(condValue, cRefs);
					}
					filterAndRecord(cRefs, "param-dep repeat: conditional gate");
				}
			case ConditionalDefault | NoConditional:
		}
		// Per-node pos + extended-form refs: body-only props have no rebuild trigger.
		if (node.pos != null) {
			final posRefs:Array<String> = [];
			collectCoordinateParamRefs(node.pos, posRefs);
			filterAndRecord(posRefs, "param-dep repeat: child position");
		}
		if (node.scale != null) filterAndRecord(collectParamRefs(node.scale), "param-dep repeat: child scale");
		if (node.scaleY != null) filterAndRecord(collectParamRefs(node.scaleY), "param-dep repeat: child scale");
		if (node.rotation != null) filterAndRecord(collectParamRefs(node.rotation), "param-dep repeat: child rotation");
		if (node.alpha != null) filterAndRecord(collectParamRefs(node.alpha), "param-dep repeat: child alpha");
		if (node.tint != null) filterAndRecord(collectParamRefs(node.tint), "param-dep repeat: child tint");
		if (node.filter != null) filterAndRecord(collectFilterParamRefs(node.filter), "param-dep repeat: child filter");
		if (node.children != null) {
			for (child in node.children)
				recordUntrackedParamsInSubtree(child, countParamRefs);
		}
	}

	/** After recordUntrackedParamsInSubtree, which names the slot for the kinds it knows: every other
	 *  param the body of a runtime-rebuilt repeat uses (a text, a tile, a size, a graphics value…;
	 *  collectArmParamRefs reads every kind) is frozen as well, the body built again only when a
	 *  param in `rebuildRefs` changes. Mirrors MultiAnimBuilder.markUntrackedBodyParams. */
	static function recordUntrackedBodyParams(children:Array<Node>, rebuildRefs:Array<String>):Void {
		if (children == null) return;
		final refs:Array<String> = [];
		collectArmParamRefs(children, refs);
		final kept = [for (r in refs) if (rebuildRefs.indexOf(r) < 0 && !untrackedParamRefs.exists(r)) r];
		if (kept.length > 0)
			recordUntrackedParams(kept, "param-dep repeat: a value in its body");
	}

	/** Fallback for unsupported repeat iterator types — empty container */
	static function processRepeatFallback(node:Node, parentField:String, fields:Array<Field>, ctorExprs:Array<Expr>, siblings:Array<{node:Node, fieldName:String}>, pos:Position):Void {
		final fieldName = "_e" + (elementCounter++);
		fields.push(makeField(fieldName, FVar(macro :h2d.Object, null), [APrivate], pos));
		ctorExprs.push(macro $p{["this", fieldName]} = new h2d.Object());
		final parentRef = parentField != null ? (macro $p{["this", parentField]}) : (macro this);
		ctorExprs.push(emitAddToParent(parentRef, macro $p{["this", fieldName]}, node.layer));
		siblings.push({node: node, fieldName: fieldName});
	}

	/** Process a REPEAT2D node */
	static function processRepeat2D(node:Node, varNameX:String, varNameY:String, repeatTypeX:RepeatType, repeatTypeY:RepeatType, parentField:String, fields:Array<Field>, ctorExprs:Array<Expr>, siblings:Array<{node:Node, fieldName:String}>, pos:Position):Void {
		// Axis-kind validation up front: the builder rejects tiles()/stateanim() axes
		// with a BuilderError; unsupported kinds must never fall into the silent
		// empty-container fallback (they used to render NOTHING).
		for (rt in [repeatTypeX, repeatTypeY]) switch (rt) {
			case TilesIterator(_, _, _, _) | StateAnimIterator(_, _, _, _):
				Context.error('repeatable2d does not support tiles()/stateanim() axes (builder parity)', pos);
			default:
		}

		// Create the 2D repeat container
		final containerName = "_e" + (elementCounter++);
		fields.push(makeField(containerName, FVar(macro :h2d.Object, null), [APrivate], pos));
		ctorExprs.push(macro $p{["this", containerName]} = new h2d.Object());

		ensureHexLayoutIfNeeded(node.pos, node, fields, ctorExprs, pos);
		final posExpr = withIterationOffset(generatePositionExpr(node.pos, containerName, pos, node), containerName, parentField);
		if (posExpr != null)
			ctorExprs.push(posExpr);

		final repeat2dSentinel = createSentinelIfConditional(node, parentField, fields, ctorExprs, pos);
		final parentRef = parentField != null ? (macro $p{["this", parentField]}) : (macro this);
		ctorExprs.push(emitAddToParent(parentRef, macro $p{["this", containerName]}, node.layer));

		final visCond = generateVisibilityCondition(node, siblings, containerName, pos);
		if (visCond != null)
			visibilityEntries.push({fieldName: containerName, condition: visCond, paramRefs: extractConditionalParamRefs(node, siblings),
				sentinelField: repeat2dSentinel, parentField: parentField, layer: node.layer, restoreFlowPropsExpr: null});
		siblings.push({node: node, fieldName: containerName});

		// Layout axes: unroll the layout axis at macro time into per-point containers
		// and emit the other axis as a nested 1D repeat inside each (positions compose
		// additively — builder parity for the previously silent layout/array-axis hole).
		final hasLayoutAxis = repeatTypeX.match(LayoutIterator(_)) || repeatTypeY.match(LayoutIterator(_));
		if (hasLayoutAxis) {
			emit2DAxis(node, varNameY, repeatTypeY, containerName, fields, ctorExprs, pos,
				c -> emit2DAxis(node, varNameX, repeatTypeX, c, fields, ctorExprs, pos, null));
			return;
		}

		// An array axis: its count is the array's length, read at runtime (the body built again when the
		// array is set, as in the builder)
		inline function axisInfo(rt:RepeatType) {
			return switch (rt) {
				case ArrayIterator(_, _): {staticCount: null, dx: 0, dy: 0, rangeStart: 0, rangeStep: 1, countRV: null, paramScalars: false};
				default: resolveRepeatInfo(rt);
			};
		}
		final infoX = axisInfo(repeatTypeX);
		final infoY = axisInfo(repeatTypeY);
		if (infoX == null || infoY == null) {
			// ArrayIterator (and any future kind): fail loudly instead of rendering nothing.
			Context.error('repeatable2d axis kind not supported in codegen (use step/range/layout axes)', pos);
			return;
		}

		if (infoX.staticCount != null && infoY.staticCount != null && !infoX.paramScalars && !infoY.paramScalars) {
			// Both axes static, their offsets too (a param step is resolved at runtime, as in 1D): fully unroll
			unrollRepeat2DChildren(node, varNameX, varNameY, infoX, infoY, containerName, fields, ctorExprs, pos);
		} else {
			// At least one axis is param-dependent: runtime rebuild
			rebuildRepeat2DChildren(node, varNameX, varNameY, infoX, infoY, repeatTypeX, repeatTypeY, containerName, fields, ctorExprs, pos);
		}
	}

	/** Emit one axis of a layout-bearing REPEAT2D. Layout axes unroll into per-point
	 *  containers; linear axes delegate to the 1D unroll/rebuild machinery. `inner`
	 *  emits the next axis into the given container (null → process the node's
	 *  children directly). */
	static function emit2DAxis(node:Node, varName:String, repeatType:RepeatType, containerField:String, fields:Array<Field>, ctorExprs:Array<Expr>, pos:Position, inner:Null<String -> Void>):Void {
		switch (repeatType) {
			case LayoutIterator(layoutName):
				final layout = getLayoutDef(layoutName);
				if (layout == null) {
					Context.error('ProgrammableCodeGen: layout "$layoutName" not found in layouts block', pos);
					return;
				}
				forEachLayoutPoint(layout, (i, pt, content) -> {
					loopVarSubstitutions.set(varName, i);
					final iterName = "_e" + (elementCounter++);
					fields.push(makeField(iterName, FVar(macro :h2d.Object, null), [APrivate], pos));
					ctorExprs.push(macro $p{["this", iterName]} = new h2d.Object());
					if (pt != null) {
						if (pt.x != 0 || pt.y != 0)
							ctorExprs.push(macro $p{["this", iterName]}.setPosition($v{pt.x}, $v{pt.y}));
					} else if (content != null) {
						// $param-dependent point: emit the runtime position expression.
						switch (content) {
							case LayoutPoint(OFFSET(x, y)):
								final xExpr = rvToExpr(x);
								final yExpr = rvToExpr(y);
								ctorExprs.push(macro $p{["this", iterName]}.setPosition($xExpr, $yExpr));
							default:
						}
					}
					ctorExprs.push(macro $p{["this", containerField]}.addChild($p{["this", iterName]}));
					if (inner != null)
						inner(iterName)
					else
						processChildren(node.children, iterName, fields, ctorExprs, [], pos);
					loopVarSubstitutions.remove(varName);
				});
			default:
				final info = resolveRepeatInfo(repeatType);
				if (info == null) {
					Context.error('repeatable2d axis kind not supported in codegen (use step/range/layout axes)', pos);
					return;
				}
				if (inner == null) {
					final fullyStatic = info.staticCount != null && !info.paramScalars;
					if (fullyStatic) {
						unrollRepeatChildren(node, varName, info.staticCount, info.dx, info.dy, info.rangeStart, info.rangeStep, containerField, fields, ctorExprs, pos);
					} else {
						final triggerRefs = collectRepeatTriggerRefs(repeatType);
						final condRefs:Array<String> = [];
						if (node.children != null)
							for (child in node.children)
								collectSubtreeConditionalRefs(child, condRefs);
						final forcedRefs = repeatBodyForcedRefs(node.children, triggerRefs);
						rebuildRepeatChildren(node, varName, containerField, fields, ctorExprs, triggerRefs, forcedRefs, info.countRV, repeatType, pos);
					}
				} else {
					// Linear OUTER axis combined with a layout inner axis: unroll (static only).
					if (info.staticCount == null || info.paramScalars) {
						Context.error('repeatable2d: a param-dependent linear axis combined with a layout axis is not supported in codegen', pos);
						return;
					}
					for (i in 0...info.staticCount) {
						loopVarSubstitutions.set(varName, info.rangeStart + i * info.rangeStep);
						final offX:Float = info.dx * i;
						final offY:Float = info.dy * i;
						final iterName = "_e" + (elementCounter++);
						fields.push(makeField(iterName, FVar(macro :h2d.Object, null), [APrivate], pos));
						ctorExprs.push(macro $p{["this", iterName]} = new h2d.Object());
						if (offX != 0 || offY != 0)
							ctorExprs.push(macro $p{["this", iterName]}.setPosition($v{offX}, $v{offY}));
						ctorExprs.push(macro $p{["this", containerField]}.addChild($p{["this", iterName]}));
						inner(iterName);
						loopVarSubstitutions.remove(varName);
					}
				}
		}
	}

	/** Iterate a layout's points at macro time: calls cb(index, staticPt, content)
	 *  per point. staticPt null → the point coordinates need runtime resolution
	 *  ($param refs); content carries the raw coords for that case. */
	static function forEachLayoutPoint(layout:Layout, cb:(i:Int, pt:Null<{x:Float, y:Float}>, content:Null<LayoutContent>) -> Void):Void {
		final offsetX:Float = layout.offset != null ? layout.offset.x : 0;
		final offsetY:Float = layout.offset != null ? layout.offset.y : 0;
		switch (layout.type) {
			case List(list):
				for (i in 0...list.length) {
					final pt = resolveLayoutPoint(list[i], layout, i);
					cb(i, pt != null ? {x: pt.x + offsetX, y: pt.y + offsetY} : null, list[i]);
				}
			case Single(content):
				final pt = resolveLayoutPoint(content, layout, 0);
				cb(0, pt != null ? {x: pt.x + offsetX, y: pt.y + offsetY} : null, content);
			case Sequence(seqVarName, from, to, content):
				for (i in from...(to + 1)) {
					loopVarSubstitutions.set(seqVarName, i);
					final pt = resolveLayoutPointSequence(content, layout, seqVarName, i);
					cb(i - from, pt != null ? {x: pt.x + offsetX, y: pt.y + offsetY} : null, content);
					loopVarSubstitutions.remove(seqVarName);
				}
			case Grid(cols, rows, cellW, cellH):
				final total = cols * rows;
				for (i in 0...total) {
					final col = i % cols;
					final row = Std.int(i / cols);
					cb(i, {x: col * cellW + offsetX, y: row * cellH + offsetY}, null);
				}
		}
	}

	/** Unroll 2D repeat: static countX * countY copies */
	static function unrollRepeat2DChildren(node:Node, varNameX:String, varNameY:String, infoX:{staticCount:Null<Int>, dx:Int, dy:Int, rangeStart:Int, rangeStep:Int, countRV:Null<ReferenceableValue>}, infoY:{staticCount:Null<Int>, dx:Int, dy:Int, rangeStart:Int, rangeStep:Int, countRV:Null<ReferenceableValue>}, containerField:String, fields:Array<Field>, ctorExprs:Array<Expr>, pos:Position):Void {
		if (node.children == null) return;

		for (iy in 0...infoY.staticCount) {
			final resolvedY = infoY.rangeStart + iy * infoY.rangeStep;
			loopVarSubstitutions.set(varNameY, resolvedY);

			for (ix in 0...infoX.staticCount) {
				final resolvedX = infoX.rangeStart + ix * infoX.rangeStep;
				loopVarSubstitutions.set(varNameX, resolvedX);

				final totalDx:Float = infoX.dx * ix + infoY.dx * iy;
				final totalDy:Float = infoX.dy * ix + infoY.dy * iy;

				if (totalDx != 0 || totalDy != 0)
					processIterationChildren(node.children, containerField, totalDx, totalDy, fields, ctorExprs, pos);
				else
					processChildren(node.children, containerField, fields, ctorExprs, [], pos);

				loopVarSubstitutions.remove(varNameX);
			}
			loopVarSubstitutions.remove(varNameY);
		}
	}

	/** Runtime rebuild 2D repeat: generates a method that creates/recreates children based on count params.
	 *  Mirrors the 1D rebuildRepeatChildren shape: per-axis runtime scalars (start/step/dx/dy)
	 *  are passed as arguments, participate in the change guard (separate tracking fields —
	 *  no packed count key), and range loop values are start + i*step. */
	static function rebuildRepeat2DChildren(node:Node, varNameX:String, varNameY:String, infoX:{staticCount:Null<Int>, dx:Int, dy:Int, rangeStart:Int, rangeStep:Int, countRV:Null<ReferenceableValue>}, infoY:{staticCount:Null<Int>, dx:Int, dy:Int, rangeStart:Int, rangeStep:Int, countRV:Null<ReferenceableValue>}, repeatTypeX:RepeatType, repeatTypeY:RepeatType, containerField:String, fields:Array<Field>, ctorExprs:Array<Expr>, pos:Position):Void {
		if (node.children == null) return;

		// Per-node integer truncation via rvToExprInt (see rebuildRepeatChildren) so a
		// param-dependent compound count agrees with the builder's per-node resolveAsInteger.
		inline function axisCountExpr(info:{staticCount:Null<Int>, dx:Int, dy:Int, rangeStart:Int, rangeStep:Int, countRV:Null<ReferenceableValue>}, repeatType:RepeatType):Expr {
			return if (info.staticCount != null) macro $v{info.staticCount} else switch (repeatType) {
				case RangeIterator(start, end, step):
					final endExpr = rvToExprInt(end);
					final startExpr = rvToExprInt(start);
					final stepExpr = rvToExprInt(step);
					macro bh.multianim.MultiAnimBuilder.rangeIterationCount($startExpr, $endExpr, $stepExpr);
				case StepIterator(_, _, repeats): rvToExprInt(repeats);
				case ArrayIterator(_, arrayName):
					final arrayRef = macro $p{["this", "_" + arrayName]};
					macro($arrayRef == null ? 0 : $arrayRef.length);
				default: macro 0;
			};
		}
		final countXExpr = axisCountExpr(infoX, repeatTypeX);
		final countYExpr = axisCountExpr(infoY, repeatTypeY);

		// Per-axis runtime scalars (plain literals when static), passed as rebuild args
		// so the change guard sees them — same convention as the 1D path.
		var startXArg:Expr = macro 0;
		var stepXArg:Expr = macro 1;
		var dxXArg:Expr = macro 0;
		var dyXArg:Expr = macro 0;
		switch (repeatTypeX) {
			case RangeIterator(start, _, step):
				startXArg = rvToExprInt(start);
				stepXArg = rvToExprInt(step);
			case StepIterator(dirX, dirY, _):
				if (dirX != null) dxXArg = rvToExprInt(dirX);
				if (dirY != null) dyXArg = rvToExprInt(dirY);
			default:
		}
		var startYArg:Expr = macro 0;
		var stepYArg:Expr = macro 1;
		var dxYArg:Expr = macro 0;
		var dyYArg:Expr = macro 0;
		switch (repeatTypeY) {
			case RangeIterator(start, _, step):
				startYArg = rvToExprInt(start);
				stepYArg = rvToExprInt(step);
			case StepIterator(dirX, dirY, _):
				if (dirX != null) dxYArg = rvToExprInt(dirX);
				if (dirY != null) dyYArg = rvToExprInt(dirY);
			default:
		}

		// Range axes expose start + i*step as the loop value.
		final isRangeX = repeatTypeX.match(RangeIterator(_, _, _));
		final isRangeY = repeatTypeY.match(RangeIterator(_, _, _));
		runtimeLoopVars.set(varNameX, isRangeX ? "_rt_valx" : "_rt_ix");
		runtimeLoopVars.set(varNameY, isRangeY ? "_rt_valy" : "_rt_iy");
		// An array axis's value variable: the item at the axis's index
		final arrayValueX:Null<{valueVar:String, arrayName:String}> = switch (repeatTypeX) {
			case ArrayIterator(v, a): {valueVar: v, arrayName: a};
			default: null;
		};
		final arrayValueY:Null<{valueVar:String, arrayName:String}> = switch (repeatTypeY) {
			case ArrayIterator(v, a): {valueVar: v, arrayName: a};
			default: null;
		};
		if (arrayValueX != null) {
			runtimeLoopVars.set(arrayValueX.valueVar, "_rt_avx");
			textLoopVars.set(arrayValueX.valueVar, true);
		}
		if (arrayValueY != null) {
			runtimeLoopVars.set(arrayValueY.valueVar, "_rt_avy");
			textLoopVars.set(arrayValueY.valueVar, true);
		}

		// Rebuild triggers: iterator scalar refs from both axes; body conditional
		// gates become FORCED triggers (see rebuildRepeatChildren).
		final triggerRefs2D = collectRepeatTriggerRefs(repeatTypeX);
		for (r in collectRepeatTriggerRefs(repeatTypeY))
			if (!triggerRefs2D.contains(r)) triggerRefs2D.push(r);
		final condRefs2D:Array<String> = [];
		for (child in node.children)
			collectSubtreeConditionalRefs(child, condRefs2D);
		final forcedRefs2D = repeatBodyForcedRefs(node.children, triggerRefs2D);
		for (av in [arrayValueX, arrayValueY])
			if (av != null && !forcedRefs2D.contains(av.arrayName)) forcedRefs2D.push(av.arrayName);

		// Record untracked param refs in the repeat body (see rebuildRepeatChildren for
		// rationale) — rebuild-triggered refs are excluded.
		{
			final rebuildTriggeredRefs = triggerRefs2D.concat(forcedRefs2D);
			for (child in node.children)
				recordUntrackedParamsInSubtree(child, rebuildTriggeredRefs);
			recordUntrackedBodyParams(node.children, rebuildTriggeredRefs);
		}

		// Persistent sink for slots / dynamicRefs / indexed names produced by the runtime fallback
		// build of this 2D param-dependent repeat body (see rebuildRepeatChildren for rationale).
		final repeatSinkField = containerField + "_sink";
		fields.push(makeField(repeatSinkField, FVar(macro :bh.multianim.MultiAnimBuilder.SwitchArmResults, null), [APrivate], pos));
		ctorExprs.push(macro $p{["this", repeatSinkField]} = new bh.multianim.MultiAnimBuilder.SwitchArmResults(this._fireRebuildListeners));
		// the factory's tween manager until the instance is given its own (setTweenManager)
		ctorExprs.push(macro $p{["this", repeatSinkField]}.tweenManager = this._pb.tweenManager);
		repeatSinkFields.push(repeatSinkField);
		noteLateExts([node]);

		// Build loop body expressions from child nodes, routed through this repeat's sink.
		final containerRef = macro _rt_cont;
		final loopBodyExprs:Array<Expr> = [];
		final prevRepeatSinkField = currentRepeatSinkField;
		currentRepeatSinkField = repeatSinkField;
		generateRuntimeChildrenExprs(node.children, repeatTypeX, containerRef, loopBodyExprs, pos);
		currentRepeatSinkField = prevRepeatSinkField;

		runtimeLoopVars.remove(varNameX);
		runtimeLoopVars.remove(varNameY);
		if (arrayValueX != null) {
			runtimeLoopVars.remove(arrayValueX.valueVar);
			textLoopVars.remove(arrayValueX.valueVar);
		}
		if (arrayValueY != null) {
			runtimeLoopVars.remove(arrayValueY.valueVar);
			textLoopVars.remove(arrayValueY.valueVar);
		}

		// Build inner loop body: loop value, children into the repeat's container, each moved by the
		// cell's step offset (builder parity: no container per cell; the body is built again whole on
		// a change, so nothing sets an element's position later).
		final innerBodyExprs:Array<Expr> = [];
		if (isRangeX)
			innerBodyExprs.push(macro final _rt_valx = _rt_startX + _rt_ix * _rt_stepX);
		if (arrayValueX != null) {
			final arrRef = macro $p{["this", "_" + arrayValueX.arrayName]};
			innerBodyExprs.push(macro final _rt_avx:String = $arrRef[_rt_ix]);
		}
		final containerFieldRef = macro $p{["this", containerField]};
		innerBodyExprs.push(macro final _rt_cont:h2d.Object = $containerFieldRef);
		innerBodyExprs.push(macro final _rt_first = _rt_cont.numChildren);
		for (e in loopBodyExprs) innerBodyExprs.push(e);
		innerBodyExprs.push(macro {
			final _rt_ox = _rt_dxX * _rt_ix + _rt_dxY * _rt_iy;
			final _rt_oy = _rt_dyX * _rt_ix + _rt_dyY * _rt_iy;
			if (_rt_ox != 0 || _rt_oy != 0)
				for (_rt_k in _rt_first..._rt_cont.numChildren) {
					final _rt_o = _rt_cont.getChildAt(_rt_k);
					_rt_o.x += _rt_ox;
					_rt_o.y += _rt_oy;
				}
		});
		final innerBody:Expr = {expr: EBlock(innerBodyExprs), pos: pos};

		final outerValues:Array<Expr> = [];
		if (isRangeY)
			outerValues.push(macro final _rt_valy = _rt_startY + _rt_iy * _rt_stepY);
		if (arrayValueY != null) {
			final arrRef = macro $p{["this", "_" + arrayValueY.arrayName]};
			outerValues.push(macro final _rt_avy:String = $arrRef[_rt_iy]);
		}
		outerValues.push(macro for (_rt_ix in 0..._rt_countX) $innerBody);
		final outerBody:Expr = {expr: EBlock(outerValues), pos: pos};

		// Generate rebuild method with per-scalar tracking fields (count starts at -1
		// so the first call never early-outs).
		final rebuildMethodName = "_rebuildRepeat_" + containerField;
		final track = (suffix:String, init:Int) -> {
			final f = rebuildMethodName + suffix;
			fields.push(makeField(f, FVar(macro :Int, macro $v{init}), [APrivate], pos));
			return f;
		};
		final tCountX = track("_nx", -1);
		final tCountY = track("_ny", -1);
		final tStartX = track("_sx", 0);
		final tStepX = track("_spx", 1);
		final tDxX = track("_dxx", 0);
		final tDyX = track("_dyx", 0);
		final tStartY = track("_sy", 0);
		final tStepY = track("_spy", 1);
		final tDxY = track("_dxy", 0);
		final tDyY = track("_dyy", 0);

		final rebuildBody:Array<Expr> = [];
		rebuildBody.push(macro if (_rt_countX < 0) _rt_countX = 0);
		rebuildBody.push(macro if (_rt_countY < 0) _rt_countY = 0);
		rebuildBody.push(macro if (!_rt_force
			&& _rt_countX == $p{["this", tCountX]} && _rt_countY == $p{["this", tCountY]}
			&& _rt_startX == $p{["this", tStartX]} && _rt_stepX == $p{["this", tStepX]}
			&& _rt_dxX == $p{["this", tDxX]} && _rt_dyX == $p{["this", tDyX]}
			&& _rt_startY == $p{["this", tStartY]} && _rt_stepY == $p{["this", tStepY]}
			&& _rt_dxY == $p{["this", tDxY]} && _rt_dyY == $p{["this", tDyY]}) return);
		rebuildBody.push(macro $p{["this", tCountX]} = _rt_countX);
		rebuildBody.push(macro $p{["this", tCountY]} = _rt_countY);
		rebuildBody.push(macro $p{["this", tStartX]} = _rt_startX);
		rebuildBody.push(macro $p{["this", tStepX]} = _rt_stepX);
		rebuildBody.push(macro $p{["this", tDxX]} = _rt_dxX);
		rebuildBody.push(macro $p{["this", tDyX]} = _rt_dyX);
		rebuildBody.push(macro $p{["this", tStartY]} = _rt_startY);
		rebuildBody.push(macro $p{["this", tStepY]} = _rt_stepY);
		rebuildBody.push(macro $p{["this", tDxY]} = _rt_dxY);
		rebuildBody.push(macro $p{["this", tDyY]} = _rt_dyY);
		rebuildBody.push(macro this._pb.resetRepeatSink($p{["this", repeatSinkField]}, $containerFieldRef));
		rebuildBody.push(macro $containerFieldRef.removeChildren());
		rebuildBody.push(macro for (_rt_iy in 0..._rt_countY) $outerBody);

		fields.push(makeMethod(rebuildMethodName, rebuildBody, [
			{name: "_rt_countX", type: macro :Int},
			{name: "_rt_countY", type: macro :Int},
			{name: "_rt_startX", type: macro :Int},
			{name: "_rt_stepX", type: macro :Int},
			{name: "_rt_dxX", type: macro :Int},
			{name: "_rt_dyX", type: macro :Int},
			{name: "_rt_startY", type: macro :Int},
			{name: "_rt_stepY", type: macro :Int},
			{name: "_rt_dxY", type: macro :Int},
			{name: "_rt_dyY", type: macro :Int},
			{name: "_rt_force", type: macro :Bool},
		], macro :Void, [APrivate], pos));

		// Call rebuild in constructor
		ctorExprs.push(macro $i{rebuildMethodName}(Std.int($countXExpr), Std.int($countYExpr),
			$startXArg, $stepXArg, $dxXArg, $dyXArg, $startYArg, $stepYArg, $dxYArg, $dyYArg, false));

		// Register for rebuild on param change (forced when a conditional-gate ref changed).
		var forceExpr:Expr = macro false;
		if (forcedRefs2D.length > 0) {
			repeatForceUsesChangedParam = true;
			forceExpr = macro _changedParam == null;
			for (r in forcedRefs2D)
				forceExpr = macro $forceExpr || _changedParam == $v{r};
		}
		repeatRebuildEntries.push({
			callExpr: macro $i{rebuildMethodName}(Std.int($countXExpr), Std.int($countYExpr),
				$startXArg, $stepXArg, $dxXArg, $dyXArg, $startYArg, $stepYArg, $dxYArg, $dyYArg, $forceExpr),
		});
	}

	// ==================== Node Creation ====================

	/** A drawable built as one object whose body (child elements, an apply onto it) codegen puts in it,
	 *  as the builder does: its create result is no container, its children still go under its field. */
	static function bodyGoesIntoLeaf(node:Node):Bool {
		return switch node.type {
			case BITMAP(_, _, _) | TEXT(_) | RICHTEXT(_) | NINEPATCH(_, _, _, _, _, _, _) | GRAPHICS(_) | PIXELS(_)
				| INTERACTIVE(_, _, _, _, _) | STATEANIM(_, _, _, _) | STATEANIM_CONSTRUCT(_, _, _): true;
			default: false;
		};
	}

	static function generateCreateExpr(node:Node, fieldName:String, pos:Position):Null<CreateResult> {
		return switch (node.type) {
			case POINT: {
					fieldType: macro :h2d.Object,
					createExprs: [macro $p{["this", fieldName]} = new h2d.Object()],
					isContainer: true,
					exprUpdates: [],
				};

			case LAYERS: {
					fieldType: macro :h2d.Layers,
					createExprs: [macro $p{["this", fieldName]} = new h2d.Layers()],
					isContainer: true,
					exprUpdates: [],
				};

			case BITMAP(tileSource, hAlign, vAlign):
				generateBitmapCreate(node, fieldName, tileSource, hAlign, vAlign, pos);

			case TEXT(textDef):
				generateTextCreate(node, fieldName, textDef, false, pos);

			case RICHTEXT(textDef):
				generateTextCreate(node, fieldName, textDef, true, pos);

			case NINEPATCH(sheet, tilename, width, height, mode, index, fps):
				generateNinepatchCreate(node, fieldName, sheet, tilename, width, height, mode, index, fps, pos);

			case MASK(w, h):
				final wExpr = rvToExpr(w);
				final hExpr = rvToExpr(h);
				final fieldRef = macro $p{["this", fieldName]};
				final updates:Array<{fieldName:String, updateExpr:Expr, paramRefs:Array<String>}> = [];
				final wRefs = collectParamRefs(w);
				if (wRefs.length > 0) {
					updates.push({
						fieldName: fieldName,
						updateExpr: macro $fieldRef.width = Math.round($wExpr),
						paramRefs: wRefs,
					});
				}
				final hRefs = collectParamRefs(h);
				if (hRefs.length > 0) {
					updates.push({
						fieldName: fieldName,
						updateExpr: macro $fieldRef.height = Math.round($hExpr),
						paramRefs: hRefs,
					});
				}
				{
					fieldType: macro :h2d.Mask,
					createExprs: [macro $fieldRef = new h2d.Mask(Math.round($wExpr), Math.round($hExpr))],
					isContainer: true,
					exprUpdates: updates,
				};

			case FLOW(maxWidth, maxHeight, minWidth, minHeight, lineHeight, colWidth, layout, paddingTop, paddingBottom, paddingLeft, paddingRight, horizontalSpacing, verticalSpacing, debug, multiline, bgSheet, bgTile, overflow, fillWidth, fillHeight, reverse, hAlign, vAlign, bgMode):
				flowFieldNames.set(fieldName, true);
				generateFlowCreate(node, fieldName, maxWidth, maxHeight, minWidth, minHeight, lineHeight, colWidth, layout, paddingTop, paddingBottom, paddingLeft, paddingRight, horizontalSpacing, verticalSpacing, debug, multiline, bgSheet, bgTile, overflow, fillWidth, fillHeight, reverse, hAlign, vAlign, bgMode, pos);

			case SPACER(width, height):
				generateSpacerCreate(node, fieldName, width, height, pos);

			case SLOT(parameters, _):
				// Plain slots: container with children generated by codegen
				// Parameterized slots: container only (children built at runtime via IncrementalUpdateContext)
				return {
					createExprs: [macro $p{["this", fieldName]} = new h2d.Object()],
					fieldType: macro :h2d.Object,
					isContainer: parameters == null,
					exprUpdates: [],
				};

			case SLOT_CONTENT:
				return {
					createExprs: [
						macro $p{["this", fieldName]} = new bh.multianim.MultiAnimBuilder.SlotContentRoot(),
					],
					fieldType: macro :h2d.Object,
					isContainer: true,
					exprUpdates: [],
				};

			case INTERACTIVE(w, h, id, debug, metadata):
				final wExpr = rvToExpr(w);
				final hExpr = rvToExpr(h);
				// forString: MAInteractive stores `identifier:String`, so loop-var
				// substitutions (Int) and runtime loop-var references need to be
				// stringified. Literal RVString flows through unchanged.
				final idExpr = rvToExpr(id, true);
				final debugExpr:Expr = debug ? macro true : macro false;
				final metaExpr:Expr = if (metadata == null) {
					macro null;
				} else {
					final entries:Array<Expr> = [];
					for (entry in metadata) {
						final keyExpr = rvToExpr(entry.key, true);
						final valExpr:Expr = switch entry.type {
							case SVTInt: final v = rvToExpr(entry.value); macro bh.multianim.MultiAnimParser.SettingValue.RSVInt($v);
							case SVTFloat: final v = rvToExpr(entry.value); macro bh.multianim.MultiAnimParser.SettingValue.RSVFloat($v);
							case SVTString: final v = rvToExpr(entry.value, true); macro bh.multianim.MultiAnimParser.SettingValue.RSVString($v);
							case SVTColor: final v = rvToExpr(entry.value); macro bh.multianim.MultiAnimParser.SettingValue.RSVColor($v);
							case SVTBool: final v = settingBoolExpr(entry.value); macro bh.multianim.MultiAnimParser.SettingValue.RSVBool($v);
						};
						entries.push(macro m.set($keyExpr, $valExpr));
					}
					final setBlock:Expr = {expr: EBlock(entries), pos: Context.currentPos()};
					macro {
						var m = new Map<String, bh.multianim.MultiAnimParser.SettingValue>();
						$setBlock;
						m;
					};
				};
				{
					// Track w/h updates. id + metadata stay frozen because UIInteractiveWrapper
					// caches them at registration — mirrors builder behaviour.
					final fieldRef = macro $p{["this", fieldName]};
					final wRefsI = collectParamRefs(w);
					final hRefsI = collectParamRefs(h);
					final whRefs = wRefsI.copy();
					for (r in hRefsI) if (!whRefs.contains(r)) whRefs.push(r);
					final updatesI:Array<{fieldName:String, updateExpr:Expr, paramRefs:Array<String>}> = [];
					if (whRefs.length > 0) {
						updatesI.push({
							fieldName: fieldName,
							updateExpr: macro {
								switch $fieldRef.multiAnimType {
									case MAInteractive(_, _, _keepId, _keepMeta):
										$fieldRef.multiAnimType = bh.base.MAObject.MultiAnimObjectData.MAInteractive($wExpr, $hExpr, _keepId, _keepMeta);
									case MADraggable(_, _):
								}
							},
							paramRefs: whRefs,
						});
					}
					// Record id + metadata param refs as incremental-unsupported.
					recordUntrackedParams(collectParamRefs(id), "interactive id");
					if (metadata != null) {
						for (entry in metadata) {
							recordUntrackedParams(collectParamRefs(entry.key), "interactive metadata key");
							recordUntrackedParams(collectParamRefs(entry.value), "interactive metadata value");
						}
					}
					{
						fieldType: macro :bh.base.MAObject,
						createExprs: [
							macro $fieldRef = new bh.base.MAObject(
								bh.base.MAObject.MultiAnimObjectData.MAInteractive($wExpr, $hExpr, $idExpr, $metaExpr), $debugExpr)
						],
						isContainer: false,
						exprUpdates: updatesI,
					}
				};

			case PLACEHOLDER(type, source):
				generatePlaceholderCreate(node, fieldName, type, source, pos);

			case EXTENSION(pointName, args, line):
				generateExtensionCreate(node, fieldName, pointName, args, line, pos);

			case STATIC_REF(externalReference, programmableRefRV, parameters):
				// staticRef name can be driven by a param ($which), a loop var or a @final, matching
				// the builder's resolveRefName (the parser allows no other $name). Resolve to a runtime
				// name expression so codegen builds the same target the builder would (not a
				// programmable called "which").
				final refNameExpr:Expr = switch programmableRefRV {
					case RVString(s): macro $v{s};
					case RVReference(name) if (loopVarSubstitutions.exists(name)):
						macro $v{Std.string(loopVarSubstitutions.get(name))};
					case RVReference(name) if (paramNames.contains(name)):
						resolveProgrammableNameExpr(name, pos);
					case RVReference(name):
						// A @final: the programmable its fixed value names, else its value as built
						// (a param it uses rebuilds the ref, collectParamRefs expanding it)
						final fixed = fixedRefTarget(name);
						fixed != null ? macro $v{fixed} : rvToExpr(programmableRefRV, true);
					default: throw 'unexpected ReferenceableValue for staticRef reference';
				};
				generateStaticRefCreate(node, fieldName, externalReference, programmableRefRV, refNameExpr, parameters, pos);

			case DYNAMIC_REF(externalReference, programmableRefRV, parameters):
				switch programmableRefRV {
					case RVString(programmableRef):
						generateDynamicRefCreate(node, fieldName, externalReference, programmableRef, parameters, pos);
					case RVReference(name) if (loopVarSubstitutions.exists(name)):
						// Loop variable in a static unroll resolves per iteration
						// (mirrors STATIC_REF) — not a literal programmable named after
						// the loop variable.
						generateDynamicRefCreate(node, fieldName, externalReference,
							Std.string(loopVarSubstitutions.get(name)), parameters, pos);
					case RVReference(name):
						// A @final with a fixed value (the parser allows no $name but a parameter, a loop
						// variable or a @final) places the programmable it names; a parameter, or a @final
						// that uses one, makes a dynamic name ref that follows it.
						final fixed = fixedRefTarget(name);
						if (fixed != null)
							generateDynamicRefCreate(node, fieldName, externalReference, fixed, parameters, pos);
						else
							generateDynamicNameRefCreate(node, fieldName, externalReference, programmableRefRV, parameters, pos);
					default:
						throw 'unexpected ReferenceableValue for dynamicRef reference';
				}

			case REPEAT(_, _) | REPEAT2D(_, _, _, _):
				// Should not be reached — processNode handles REPEAT/REPEAT2D directly
				null;

			case GRAPHICS(elements):
				generateGraphicsCreate(node, fieldName, elements, pos);

			case PIXELS(shapes):
				generatePixelsCreate(node, fieldName, shapes, pos);

			case PARTICLES(particlesDef):
				generateParticlesCreate(node, fieldName, particlesDef, pos);

			case STATEANIM(filename, initialState, selectorReferences, seek):
				generateStateAnimCreate(node, fieldName, filename, initialState, selectorReferences, seek, pos);

			case STATEANIM_CONSTRUCT(initialState, construct, externallyDriven):
				generateStateAnimConstructCreate(node, fieldName, initialState, construct, externallyDriven, pos);

			case TILEGROUP:
				generateTileGroupCreate(node, fieldName, pos);

			case TILEMAP_REF(extRef, mapName):
				generateTilemapCreate(fieldName, extRef, mapName);

			case TILEMAP_FILL(extRef, tileset, terrain, cols, rows):
				generateTilemapFillCreate(fieldName, extRef, tileset, terrain, cols, rows);

			case VIEW3D(def):
				generateView3DCreate(fieldName, def);

			case MODEL3D(def):
				generateModel3DCreate(fieldName, def);

			default: null;
		};
	}

	// ==================== StaticRef ====================

	/** A stateanim's or a ref's `hide => [...]` as an argument of the ProgrammableBuilder call that
	 *  makes it (`HiddenLayers`), or `null`. */
	static function hiddenLayersExpr(node:Node):Expr {
		final hidden = node.hiddenLayers;
		return hidden != null ? macro {names: $v{hidden.names}, line: $v{hidden.line}} : macro null;
	}

	/** The .manim the instance is made from, which the error for a layer the .anim has not names
	 *  after its line (the builder's names the node); `null` with no `hide => [...]`. */
	static function hiddenWhereExpr(node:Node):Expr {
		return node.hiddenLayers != null ? macro $v{currentManimPath} : macro null;
	}

	static function generateStaticRefCreate(node:Node, fieldName:String, externalReference:Null<String>,
			programmableRefRV:ReferenceableValue, refNameExpr:Expr, parameters:Map<String, ReferenceableValue>, pos:Position):CreateResult {
		final fieldRef = macro $p{["this", fieldName]};
		final createExprs:Array<Expr> = [];
		final hiddenArg = hiddenLayersExpr(node);
		final whereArg = hiddenWhereExpr(node);

		// Build parameter map at runtime: new Map<String,Dynamic>()
		final mapBuildExprs:Array<Expr> = [macro final _refParams = new Map<String, Dynamic>()];
		final keys:Array<String> = [];
		// the target when it is named literally (a parameter naming it is known at runtime only)
		final literalTarget:Null<String> = switch refNameExpr.expr {
			case EConst(CString(s, _)): s;
			default: null;
		};
		if (parameters != null) {
			for (key => val in parameters) {
				final keyExpr:Expr = macro $v{key};
				// By the target's parameter types, as the dynamicRef sites
				final valExpr = dynamicRefForwardValueExpr(val, refNameExpr, key, externalReference, literalTarget);
				mapBuildExprs.push(macro _refParams.set($keyExpr, $valExpr));
				keys.push(key);
			}
		}
		final extRefExpr:Expr = externalReference != null ? macro $v{externalReference} : macro null;

		// The params of this programmable its target and arguments use (loop variables of an
		// unrolled repeat are constants here). Builder parity: MultiAnimBuilder.trackStaticRefRebuild.
		final refs:Array<String> = [];
		final candidates = collectParamRefs(programmableRefRV);
		if (parameters != null)
			for (val in parameters)
				for (r in collectParamRefs(val))
					candidates.push(r);
		for (r in candidates)
			if (paramNames.contains(r) && !loopVarSubstitutions.exists(r) && refs.indexOf(r) < 0)
				refs.push(r);
		if (refs.length > 0 && node.children != null && node.children.length > 0) {
			// Its own children would be lost with the old build: changing such a param is refused.
			recordUntrackedParams(refs, "staticRef with children: target or parameter");
			refs.resize(0);
		}

		if (refs.length == 0) {
			mapBuildExprs.push(macro {
				final _result = this._pb.buildStaticRef($refNameExpr, _refParams, $extRefExpr, $v{currentProgrammableName}, $hiddenArg, $whereArg, this._fireRebuildListeners);
				$fieldRef = _result != null ? _result.object : new h2d.Object();
			});
			// Its own children go inside it. Builder parity (MultiAnimBuilder STATIC_REF): a target
			// with a root pos is built as holder(0,0) -> root(pos), and the children go into that root
			// so they move with it.
			final hasChildren = node.children != null && node.children.length > 0;
			final kidsField = "_sref_kids_" + fieldName;
			if (hasChildren)
				mapBuildExprs.push(macro {
					final _o:h2d.Object = $fieldRef;
					final _inner = _o.numChildren == 1 ? _o.getChildAt(0) : null;
					$p{["this", kidsField]} = _inner != null && (_inner.x != 0 || _inner.y != 0) ? _inner : _o;
				});
			createExprs.push(macro $b{mapBuildExprs});
			return {
				fieldType: macro :h2d.Object,
				createExprs: createExprs,
				isContainer: hasChildren,
				exprUpdates: [],
				extraFields: hasChildren ? [makeField(kidsField, FVar(macro :h2d.Object, null), [APrivate], pos)] : null,
				childrenParentField: hasChildren ? kidsField : null,
			};
		}

		// A staticRef is built once, as a whole; one that uses this programmable's params is put in a
		// container and built again into it when its target or an argument changes.
		staticRefRebuildFields.push(fieldName);
		final valsField = "_sref_vals_" + fieldName;
		final valsExpr:Expr = macro $a{[macro _name].concat([for (k in keys) macro _refParams.get($v{k})])};
		createExprs.push(macro $b{mapBuildExprs.concat([
			macro {
				final _name:String = $refNameExpr;
				final _result = this._pb.buildStaticRef(_name, _refParams, $extRefExpr, $v{currentProgrammableName}, $hiddenArg, $whereArg, this._fireRebuildListeners);
				final _container = new h2d.Object();
				_container.addChild(_result != null ? _result.object : new h2d.Object());
				$fieldRef = _container;
				$p{["this", valsField]} = $valsExpr;
			}
		])});
		expressionUpdates.push({
			fieldName: fieldName,
			updateExpr: macro $b{mapBuildExprs.concat([
				macro {
					final _name:String = $refNameExpr;
					final _vals:Array<Dynamic> = $valsExpr;
					final _prev = $p{["this", valsField]};
					var _same = _prev != null && _prev.length == _vals.length;
					if (_same)
						for (_i in 0..._vals.length)
							if (_prev[_i] != _vals[_i]) {
								_same = false;
								break;
							}
					if (!_same) {
						final _result = this._pb.buildStaticRef(_name, _refParams, $extRefExpr, $v{currentProgrammableName}, $hiddenArg, $whereArg, this._fireRebuildListeners);
						$fieldRef.removeChildren();
						$fieldRef.addChild(_result != null ? _result.object : new h2d.Object());
						$p{["this", valsField]} = _vals;
					}
				}
			])},
			paramRefs: refs,
		});
		return {
			fieldType: macro :h2d.Object,
			createExprs: createExprs,
			isContainer: false,
			exprUpdates: [],
		};
	}

	// ==================== DynamicRef ====================

	/** A forwarded-param update of a dynamicRef: into `_refParams` (made at the first one, null when
	 *  none), the arguments that use a param and whose value is not the one last sent
	 *  (`this.<sentField>`); a literal argument is the child's from its build on. A value set on the
	 *  child itself stays until the argument's value changes. Not quite the builder's trackDynamicRef,
	 *  which sends an argument whenever a param it uses changes, its value the same or not
	 *  (`$a + $b` with both changed and the sum kept: the builder sends it again, this does not). */
	static function forwardChangedArgumentsExprs(parameters:Map<String, ReferenceableValue>, valueOf:(String, ReferenceableValue) -> Expr,
			sentField:String):Array<Expr> {
		final out:Array<Expr> = [macro var _refParams:Null<Map<String, Dynamic>> = null];
		out.push(macro final _sent:Null<Map<String, Dynamic>> = $p{["this", sentField]});
		for (key => val in parameters) {
			final refs:Array<String> = [];
			collectParamRefsImpl(val, refs);
			if (refs.length == 0) continue;
			final valExpr = valueOf(key, val);
			out.push(macro {
				final _v:Dynamic = $valExpr;
				if (_sent == null || !_sent.exists($v{key}) || _sent.get($v{key}) != _v) {
					if (_refParams == null)
						_refParams = new Map<String, Dynamic>();
					_refParams.set($v{key}, _v);
				}
			});
		}
		return out;
	}

	/** Sends `_refParams` (forwardChangedArgumentsExprs) to `resultExpr`'s child in one batch, then
	 *  keeps them as last sent. */
	static function sendForwardedArgumentsExpr(resultExpr:Expr):Expr {
		return macro {
			final _result = $resultExpr;
			final _toSend = _refParams;
			if (_toSend != null && _result != null && _result.incrementalContext != null) {
				_result.incrementalContext.beginUpdate();
				try {
					for (_k => _v in _toSend) {
						_result.incrementalContext.setParameter(_k, _v);
					}
					_result.incrementalContext.endUpdate();
				} catch (_e:Dynamic) {
					_result.incrementalContext.cancelUpdate();
					throw _e;
				}
				if (_sent != null)
					for (_k => _v in _toSend)
						_sent.set(_k, _v);
			}
		};
	}

	static function generateDynamicRefCreate(node:Node, fieldName:String, externalReference:Null<String>,
			programmableRef:String, parameters:Map<String, ReferenceableValue>, pos:Position):CreateResult {
		final fieldRef = macro $p{["this", fieldName]};
		final createExprs:Array<Expr> = [];
		final refNameExpr:Expr = macro $v{programmableRef};
		final hiddenArg = hiddenLayersExpr(node);
		final whereArg = hiddenWhereExpr(node);

		final resultField = "_comp_" + identPart(programmableRef);

		// Collect forwarded param refs first so we know whether to allocate a per-site result field.
		// A forwarded @final follows the params it uses (collectParamRefsImpl expands it).
		final forwardedParamRefs:Array<String> = [];
		if (parameters != null) {
			for (_ => val in parameters) {
				collectParamRefsImpl(val, forwardedParamRefs);
			}
		}
		final hasForwardedRefs = forwardedParamRefs.length > 0;

		// Indexed #name[$i] sites need their own per-site field too (regardless of forwarded refs):
		// the shared _comp_<programmableRef> field is last-writer-wins, so getDynamicRef("base idx")
		// must resolve to this iteration's result. The tracking pass keyed "base idx" -> this field.
		final isIndexedSite = node.updatableName.match(UNTIndexed(_, _) | UNTIndexed2D(_, _, _));
		// An explicit #name site is looked up by its own field too: one name may be shared by sites
		// in mutually exclusive arms, each keeping its own result (registerDynamicRefKey)
		final hasExplicitName = !isIndexedSite && !node.updatableName.match(UNTObject(null));

		// Per-site result field. `_comp_<programmableRef>` is shared by all sibling sites that
		// reference the same programmable (last-writer-wins for getDynamicRef lookup), so the
		// forwarded-param updater needs its own per-site slot to know which child to update.
		// Every site has one (unnamed sites sharing a key too): getDynamicRefResults lists each child,
		// which the shared field alone would lose to the last site built
		final siteResultField:Null<String> = "_dynref_lit_" + fieldName;
		literalDynamicRefSiteFields.push(fieldName);

		// Build parameter map at runtime
		final mapBuildExprs:Array<Expr> = [macro final _refParams = new Map<String, Dynamic>()];
		if (parameters != null) {
			for (key => val in parameters) {
				final keyExpr:Expr = macro $v{key};
				final valExpr = dynamicRefForwardValueExpr(val, refNameExpr, key, externalReference, programmableRef);
				mapBuildExprs.push(macro _refParams.set($keyExpr, $valExpr));
			}
		}
		// Build with incremental: true
		final dynExtRefExpr:Expr = externalReference != null ? macro $v{externalReference} : macro null;
		if (isIndexedSite || hasExplicitName) {
			// Indexed and explicitly named sites key only their per-site field; the shared
			// _comp_<prog> field may not even be declared when no unnamed site registers it.
			// Writing only siteResultField keeps each site distinct and addressable.
			mapBuildExprs.push(macro {
				final _result = this._pb.buildDynamicRef($refNameExpr, _refParams, $dynExtRefExpr, this._fireRebuildListeners, $v{currentProgrammableName}, $hiddenArg, $whereArg, this.__instTweens);
				$fieldRef = _result != null ? _result.object : new h2d.Object();
				$p{["this", siteResultField]} = _result;
			});
		} else if (siteResultField != null) {
			mapBuildExprs.push(macro {
				final _result = this._pb.buildDynamicRef($refNameExpr, _refParams, $dynExtRefExpr, this._fireRebuildListeners, $v{currentProgrammableName}, $hiddenArg, $whereArg, this.__instTweens);
				$fieldRef = _result != null ? _result.object : new h2d.Object();
				$p{["this", resultField]} = _result;
				$p{["this", siteResultField]} = _result;
			});
		} else {
			mapBuildExprs.push(macro {
				final _result = this._pb.buildDynamicRef($refNameExpr, _refParams, $dynExtRefExpr, this._fireRebuildListeners, $v{currentProgrammableName}, $hiddenArg, $whereArg, this.__instTweens);
				$fieldRef = _result != null ? _result.object : new h2d.Object();
				$p{["this", resultField]} = _result;
			});
		}
		// The arguments the child was built with, as last sent
		final sentField = "_dynref_sent_" + fieldName;
		if (hasForwardedRefs) {
			dynamicRefSentFields.push(fieldName);
			mapBuildExprs.push(macro $p{["this", sentField]} = _refParams.copy());
		}

		createExprs.push(macro $b{mapBuildExprs});

		// Register updates for forwarded parameter changes. Without this the codegen path
		// silently freezes child params at construction while the runtime builder forwards
		// them via incrementalContext.trackDynamicRef (MultiAnimBuilder.hx). Mirrors the
		// dynamic-name variant below.
		if (hasForwardedRefs) {
			final fwdUpdateExprs = forwardChangedArgumentsExprs(parameters,
				(key, val) -> dynamicRefForwardValueExpr(val, refNameExpr, key, externalReference, programmableRef), sentField);
			fwdUpdateExprs.push(sendForwardedArgumentsExpr(macro $p{["this", siteResultField]}));
			expressionUpdates.push({
				fieldName: fieldName + "_fwd",
				updateExpr: macro $b{fwdUpdateExprs},
				paramRefs: forwardedParamRefs,
			});
		}

		return {
			fieldType: macro :h2d.Object,
			createExprs: createExprs,
			isContainer: false,
			exprUpdates: [],
		};
	}

	// ==================== DynamicRef with dynamic name ====================

	/** Build a runtime expression that resolves a parameter's value to a programmable-name
	 *  String, matching how the builder's resolveRefName resolves an RVReference. Enum params
	 *  switch on the stored Int index to the value name; string params cast through; everything
	 *  else stringifies. Shared by the dynamic-name dynamicRef and param-named staticRef paths. */
	static function resolveProgrammableNameExpr(paramName:String, pos:Position):Expr {
		final paramFieldExpr = macro $p{["this", "_" + paramName]};
		final paramDef = paramDefs.get(paramName);
		return if (paramDef != null) {
			switch paramDef.type {
				case PPTEnum(values):
					// Generate switch: 0 => "val0", 1 => "val1", ...
					final cases:Array<Case> = [];
					for (i in 0...values.length) {
						cases.push({values: [macro $v{i}], expr: macro $v{values[i]}});
					}
					{expr: ESwitch(macro (cast $paramFieldExpr : Int), cases, macro ""), pos: pos};
				case PPTString:
					macro(cast $paramFieldExpr : String);
				default:
					macro Std.string($paramFieldExpr);
			}
		} else {
			macro Std.string($paramFieldExpr);
		}
	}

	/** The programmable a ref's `$name` names when that is fixed here: a loop variable of a static
	 *  unroll, or a @final whose value is a string (through other such @finals). Null for a
	 *  parameter, or a @final that uses one. */
	static function fixedRefTarget(name:String):Null<String> {
		if (loopVarSubstitutions.exists(name))
			return Std.string(loopVarSubstitutions.get(name));
		if (paramNames.contains(name))
			return null;
		return switch finalVarExprs.get(name) {
			case RVString(s): s;
			case RVReference(other): fixedRefTarget(other);
			default: null;
		};
	}

	/** `dynamicRef($name)` with `$name` a parameter, or a @final that uses parameters: the template
	 *  is built again when any of them changes to name another programmable. A @final no parameter
	 *  reaches (a constant expression, one of a loop variable) names one programmable for good:
	 *  placed as it is, with no container, as the builder places it. */
	static function generateDynamicNameRefCreate(node:Node, fieldName:String, externalReference:Null<String>,
			templateRV:ReferenceableValue, parameters:Map<String, ReferenceableValue>, pos:Position):CreateResult {
		final fieldRef = macro $p{["this", fieldName]};
		final createExprs:Array<Expr> = [];
		final hiddenArg = hiddenLayersExpr(node);
		final whereArg = hiddenWhereExpr(node);
		final resultField = "_dynref_" + fieldName;
		final containerField = "_dynref_container_" + fieldName;
		final nameField = "_dynref_name_" + fieldName;

		// At construction time: resolve the parameter (or @final) to get the initial programmable
		// name, build it, wrap in a container for easy rebuild
		final resolveNameExpr:Expr = switch templateRV {
			case RVReference(name) if (paramNames.contains(name)): resolveProgrammableNameExpr(name, pos);
			default: rvToExpr(templateRV, true);
		};
		final templateRefs = collectParamRefs(templateRV);

		// Build parameter map
		final mapBuildExprs:Array<Expr> = [macro final _refParams = new Map<String, Dynamic>()];
		if (parameters != null) {
			for (key => val in parameters) {
				final keyExpr:Expr = macro $v{key};
				final valExpr = dynamicRefForwardValueExpr(val, resolveNameExpr, key, externalReference);
				mapBuildExprs.push(macro _refParams.set($keyExpr, $valExpr));
			}
		}
		final extRefExpr:Expr = externalReference != null ? macro $v{externalReference} : macro null;
		if (templateRefs.length > 0)
			mapBuildExprs.push(macro {
				final _templateName:String = $resolveNameExpr;
				$p{["this", nameField]} = _templateName;
				final _result = this._pb.buildDynamicRef(_templateName, _refParams, $extRefExpr, this._fireRebuildListeners, $v{currentProgrammableName}, $hiddenArg, $whereArg, this.__instTweens);
				final _container = new h2d.Object();
				if (_result != null && _result.object != null) _container.addChild(_result.object);
				$fieldRef = _container;
				$p{["this", containerField]} = _container;
				$p{["this", resultField]} = _result;
			});
		else
			mapBuildExprs.push(macro {
				final _templateName:String = $resolveNameExpr;
				$p{["this", nameField]} = _templateName;
				final _result = this._pb.buildDynamicRef(_templateName, _refParams, $extRefExpr, this._fireRebuildListeners, $v{currentProgrammableName}, $hiddenArg, $whereArg, this.__instTweens);
				$fieldRef = _result != null && _result.object != null ? _result.object : new h2d.Object();
				$p{["this", resultField]} = _result;
			});
		// The arguments the child was built with, as last sent (a template swap builds with them again)
		final sentField = "_dynref_sent_" + fieldName;
		final hasForwardedArguments = parameters != null && [for (_ => val in parameters) collectParamRefs(val).length].filter(n -> n > 0).length > 0;
		if (hasForwardedArguments) {
			dynamicRefSentFields.push(fieldName);
			mapBuildExprs.push(macro $p{["this", sentField]} = _refParams.copy());
		}
		createExprs.push(macro $b{mapBuildExprs});

		// Generate rebuild expression for when the template param changes
		final rebuildMapExprs:Array<Expr> = [macro final _refParams = new Map<String, Dynamic>()];
		if (parameters != null) {
			for (key => val in parameters) {
				final keyExpr:Expr = macro $v{key};
				final valExpr = dynamicRefForwardValueExpr(val, resolveNameExpr, key, externalReference);
				rebuildMapExprs.push(macro _refParams.set($keyExpr, $valExpr));
			}
		}
		rebuildMapExprs.push(macro {
			final _newName:String = $resolveNameExpr;
			if (_newName != $p{["this", nameField]}) {
				// Build first: a template that throws (a forwarded param it does not declare)
				// leaves the old one in place, and the name field on it, so going back is a no-op.
				final _result = this._pb.buildDynamicRef(_newName, _refParams, $extRefExpr, this._fireRebuildListeners, $v{currentProgrammableName}, $hiddenArg, $whereArg, this.__instTweens);
				$p{["this", containerField]}.removeChildren();
				if (_result != null && _result.object != null) $p{["this", containerField]}.addChild(_result.object);
				$p{["this", resultField]} = _result;
				$p{["this", nameField]} = _newName;
				${hasForwardedArguments ? macro $p{["this", sentField]} = _refParams.copy() : macro {}};
			}
		});

		// Register as expression update triggered by the template params. Not the element's own field
		// name: a swap is done while the site is hidden too (builder parity), never gated as stale
		if (templateRefs.length > 0)
			expressionUpdates.push({
				fieldName: fieldName + "_swap",
				updateExpr: macro $b{rebuildMapExprs},
				paramRefs: templateRefs,
			});

		// Also register updates for forwarded parameter changes (non-template params)
		if (parameters != null) {
			final forwardedParamRefs:Array<String> = [];
			for (_ => val in parameters) {
				collectParamRefsImpl(val, forwardedParamRefs);
			}
			if (forwardedParamRefs.length > 0) {
				// When forwarded params change, update the child's parameters via its incremental context
				// (to the template showing now): only the arguments whose value changed
				final fwdUpdateExprs = forwardChangedArgumentsExprs(parameters,
					(key, val) -> dynamicRefForwardValueExpr(val, macro $p{["this", nameField]}, key, externalReference), sentField);
				fwdUpdateExprs.push(sendForwardedArgumentsExpr(macro $p{["this", resultField]}));
				expressionUpdates.push({
					fieldName: fieldName + "_fwd",
					updateExpr: macro $b{fwdUpdateExprs},
					paramRefs: forwardedParamRefs,
				});
			}
		}

		return {
			fieldType: macro :h2d.Object,
			createExprs: createExprs,
			isContainer: false,
			exprUpdates: [],
		};
	}

	// ==================== Placeholder ====================

	static function generatePlaceholderCreate(node:Node, fieldName:String, type:MultiAnimParser.PlaceholderTypes,
			source:MultiAnimParser.PlaceholderReplacementSource, pos:Position):CreateResult {
		final fieldRef = macro $p{["this", fieldName]};
		final createExprs:Array<Expr> = [];

		// Generate the callback/source resolution call
		final callExpr:Expr = switch (source) {
			case PRSCallback(callbackName):
				final nameExpr = rvToExpr(callbackName);
				macro this._pb.buildPlaceholderViaCallback($nameExpr);
			case PRSCallbackWithIndex(callbackName, index):
				final nameExpr = rvToExpr(callbackName);
				final idxExpr = rvToExpr(index);
				macro this._pb.buildPlaceholderViaCallbackWithIndex($nameExpr, $idxExpr);
			case PRSBuilderParameterSource(callbackName):
				hasBuilderParameterPlaceholders = true;
				final nameExpr = rvToExpr(callbackName);
				final settingsExpr = nodeSettingsToExpr(node);
				macro this._pb.buildPlaceholderViaSource($nameExpr, $settingsExpr);
		};

		// Generate fallback expression based on placeholder type
		final fallbackExpr:Expr = switch (type) {
			case PHTileSource(tileSource):
				final tileExpr = tileSourceToExpr(tileSource);
				macro new h2d.Bitmap($tileExpr);
			case PHNothing:
				macro new h2d.Object();
			case PHError:
				macro new h2d.Object();
		};

		createExprs.push(macro {
			final _phResult = $callExpr;
			$fieldRef = _phResult != null ? _phResult : $fallbackExpr;
		});

		return {
			fieldType: macro :h2d.Object,
			createExprs: createExprs,
			isContainer: true,
			exprUpdates: [],
		};
	}

	// ==================== Graphics ====================

	static function generateGraphicsCreate(node:Node, fieldName:String, elements:Array<PositionedGraphicsElement>, pos:Position):CreateResult {
		final fieldRef = macro $p{["this", fieldName]};

		// Build draw calls once — reused for initial construction and for per-param redraw.
		final drawExprs:Array<Expr> = [];
		for (item in elements) {
			final itemExprs = generateGraphicsElementExprs(fieldRef, item.element, item.pos, node, pos, item.edge);
			for (de in itemExprs) drawExprs.push(de);
		}

		// Collect all param refs from element positions + element bodies.
		final allRefs:Array<String> = [];
		for (item in elements) {
			collectCoordinateParamRefs(item.pos, allRefs);
			collectGraphicsElementParamRefs(item.element, allRefs);
			collectGraphicsEdgeParamRefs(item.edge, allRefs);
		}

		final createExprs:Array<Expr> = [macro $fieldRef = new bh.multianim.KeepGraphics()];
		final exprUpdatesLocal:Array<{fieldName:String, updateExpr:Expr, paramRefs:Array<String>}> = [];
		final extraFieldsLocal:Array<Field> = [];

		if (allRefs.length > 0) {
			// Emit private _redraw_<fieldName>() method so setParameter() can re-fire the draw block
			// without duplicating the element expressions into two call sites.
			final redrawName = "_redraw_" + fieldName;
			final redrawBody:Array<Expr> = [
				macro {
					final _g:h2d.Graphics = cast $fieldRef;
					_g.clear();
				}
			];
			for (de in drawExprs) redrawBody.push(de);
			extraFieldsLocal.push(makeMethod(redrawName, redrawBody, [], macro :Void, [APrivate], pos));

			createExprs.push(macro $i{redrawName}());
			exprUpdatesLocal.push({
				fieldName: fieldName,
				updateExpr: macro $i{redrawName}(),
				paramRefs: allRefs,
			});
		} else {
			for (de in drawExprs) createExprs.push(de);
		}

		return {
			fieldType: macro :h2d.Graphics,
			createExprs: createExprs,
			isContainer: false,
			exprUpdates: exprUpdatesLocal,
			extraFields: extraFieldsLocal.length > 0 ? extraFieldsLocal : null,
		};
	}

	static function generateGraphicsElementExprs(gRef:Expr, element:GraphicsElement, elementPos:Coordinates, node:Node, pos:Position,
			?edge:GraphicsEdge):Array<Expr> {
		final exprs:Array<Expr> = [];

		// Resolve element position offset
		final elPos = coordsToXYExprs(elementPos, pos, node);
		var posXExpr:Expr = elPos.x;
		var posYExpr:Expr = elPos.y;

		// Reset line style before each element
		exprs.push(macro {
			final _g:h2d.Graphics = cast $gRef;
			_g.lineStyle();
		});

		if (edge != null) {
			exprs.push(roughGraphicsElementExpr(gRef, element, posXExpr, posYExpr, edge, node, pos));
			return exprs;
		}

		switch (element) {
			case GERect(color, style, width, height):
				final cExpr = rvToExpr(color);
				final wExpr = rvToExpr(width);
				final hExpr = rvToExpr(height);
				switch (style) {
					case GSFilled:
						exprs.push(macro {
							final _g:h2d.Graphics = cast $gRef;
							var c:Int = $cExpr;
							_g.beginFill(c, bh.base.HeapsUtils.alphaOf(c));
							_g.drawRect($posXExpr, $posYExpr, $wExpr, $hExpr);
							_g.endFill();
						});
					case GSLineWidth(lw):
						final lwExpr = rvToExpr(lw);
						exprs.push(macro {
							final _g:h2d.Graphics = cast $gRef;
							var c:Int = $cExpr;
							_g.lineStyle($lwExpr, c, bh.base.HeapsUtils.alphaOf(c));
							_g.drawRect($posXExpr, $posYExpr, $wExpr, $hExpr);
							_g.lineStyle();
						});
				}

			case GECircle(color, style, radius):
				final cExpr = rvToExpr(color);
				final rExpr = rvToExpr(radius);
				switch (style) {
					case GSFilled:
						exprs.push(macro {
							final _g:h2d.Graphics = cast $gRef;
							var c:Int = $cExpr;
							_g.beginFill(c, bh.base.HeapsUtils.alphaOf(c));
							_g.drawCircle($posXExpr, $posYExpr, $rExpr);
							_g.endFill();
						});
					case GSLineWidth(lw):
						final lwExpr = rvToExpr(lw);
						exprs.push(macro {
							final _g:h2d.Graphics = cast $gRef;
							var c:Int = $cExpr;
							_g.lineStyle($lwExpr, c, bh.base.HeapsUtils.alphaOf(c));
							_g.drawCircle($posXExpr, $posYExpr, $rExpr);
							_g.lineStyle();
						});
				}

			case GEEllipse(color, style, width, height):
				final cExpr = rvToExpr(color);
				final wExpr = rvToExpr(width);
				final hExpr = rvToExpr(height);
				switch (style) {
					case GSFilled:
						exprs.push(macro {
							final _g:h2d.Graphics = cast $gRef;
							var c:Int = $cExpr;
							_g.beginFill(c, bh.base.HeapsUtils.alphaOf(c));
							_g.drawEllipse($posXExpr, $posYExpr, $wExpr, $hExpr);
							_g.endFill();
						});
					case GSLineWidth(lw):
						final lwExpr = rvToExpr(lw);
						exprs.push(macro {
							final _g:h2d.Graphics = cast $gRef;
							var c:Int = $cExpr;
							_g.lineStyle($lwExpr, c, bh.base.HeapsUtils.alphaOf(c));
							_g.drawEllipse($posXExpr, $posYExpr, $wExpr, $hExpr);
							_g.lineStyle();
						});
				}

			case GERoundRect(color, style, width, height, radius):
				final cExpr = rvToExpr(color);
				final wExpr = rvToExpr(width);
				final hExpr = rvToExpr(height);
				final radExpr = rvToExpr(radius);
				switch (style) {
					case GSFilled:
						exprs.push(macro {
							final _g:h2d.Graphics = cast $gRef;
							var c:Int = $cExpr;
							_g.beginFill(c, bh.base.HeapsUtils.alphaOf(c));
							_g.drawRoundedRect($posXExpr, $posYExpr, $wExpr, $hExpr, $radExpr);
							_g.endFill();
						});
					case GSLineWidth(lw):
						final lwExpr = rvToExpr(lw);
						exprs.push(macro {
							final _g:h2d.Graphics = cast $gRef;
							var c:Int = $cExpr;
							_g.lineStyle($lwExpr, c, bh.base.HeapsUtils.alphaOf(c));
							bh.base.HeapsUtils.strokeRoundedRect(_g, $posXExpr, $posYExpr, $wExpr, $hExpr, $radExpr);
							_g.lineStyle();
						});
				}

			case GEArc(color, style, radius, startAngle, arcAngle):
				final cExpr = rvToExpr(color);
				final rExpr = rvToExpr(radius);
				final saExpr = rvToExpr(startAngle);
				final aaExpr = rvToExpr(arcAngle);
				switch (style) {
					case GSLineWidth(lw):
						final lwExpr = rvToExpr(lw);
						exprs.push(macro {
							final _g:h2d.Graphics = cast $gRef;
							var c:Int = $cExpr;
							_g.lineStyle($lwExpr, c, bh.base.HeapsUtils.alphaOf(c));
							_g.drawPie($posXExpr, $posYExpr, $rExpr, hxd.Math.degToRad($saExpr), hxd.Math.degToRad($aaExpr));
							_g.lineStyle();
						});
					case GSFilled:
						exprs.push(macro {
							final _g:h2d.Graphics = cast $gRef;
							var c:Int = $cExpr;
							_g.lineStyle(1.0, c, bh.base.HeapsUtils.alphaOf(c));
							_g.drawPie($posXExpr, $posYExpr, $rExpr, hxd.Math.degToRad($saExpr), hxd.Math.degToRad($aaExpr));
							_g.lineStyle();
						});
				}

			case GELine(color, lineWidth, start, end):
				final cExpr = rvToExpr(color);
				final lwExpr = rvToExpr(lineWidth);
				final startXY = coordsToXYExprs(start, pos, node);
				final endXY = coordsToXYExprs(end, pos, node);
				final sxExpr = startXY.x;
				final syExpr = startXY.y;
				final exExpr = endXY.x;
				final eyExpr = endXY.y;
				exprs.push(macro {
					final _g:h2d.Graphics = cast $gRef;
					var c:Int = $cExpr;
					_g.lineStyle($lwExpr, c, bh.base.HeapsUtils.alphaOf(c));
					_g.moveTo($posXExpr + $sxExpr, $posYExpr + $syExpr);
					_g.lineTo($posXExpr + $exExpr, $posYExpr + $eyExpr);
					_g.lineStyle();
				});

			case GEPolygon(color, style, points):
				final cExpr = rvToExpr(color);
				// Build polygon point arrays at compile time
				final xExprs:Array<Expr> = [];
				final yExprs:Array<Expr> = [];
				for (p in points) {
					switch (p) {
						case OFFSET(x, y):
							xExprs.push(rvToExpr(x));
							yExprs.push(rvToExpr(y));
						case ZERO | null:
							xExprs.push(macro 0.0);
							yExprs.push(macro 0.0);
						default:
							xExprs.push(macro 0.0);
							yExprs.push(macro 0.0);
					}
				}
				if (xExprs.length > 0) {
					final polyExprs:Array<Expr> = [];

					switch (style) {
						case GSFilled:
							polyExprs.push(macro {
								var c:Int = $cExpr;
								final _g:h2d.Graphics = cast $gRef;
								_g.beginFill(c, bh.base.HeapsUtils.alphaOf(c));
							});
						case GSLineWidth(lw):
							final lwExpr = rvToExpr(lw);
							polyExprs.push(macro {
								var c:Int = $cExpr;
								final _g:h2d.Graphics = cast $gRef;
								_g.lineStyle($lwExpr, c, bh.base.HeapsUtils.alphaOf(c));
							});
					}

					// moveTo first point
					final fx = xExprs[0];
					final fy = yExprs[0];
					polyExprs.push(macro {
						final _g:h2d.Graphics = cast $gRef;
						_g.moveTo($posXExpr + $fx, $posYExpr + $fy);
					});

					// lineTo remaining points
					for (i in 1...xExprs.length) {
						final px = xExprs[i];
						final py = yExprs[i];
						polyExprs.push(macro {
							final _g:h2d.Graphics = cast $gRef;
							_g.lineTo($posXExpr + $px, $posYExpr + $py);
						});
					}

					// Close polygon
					polyExprs.push(macro {
						final _g:h2d.Graphics = cast $gRef;
						_g.lineTo($posXExpr + $fx, $posYExpr + $fy);
					});

					switch (style) {
						case GSFilled:
							polyExprs.push(macro {
								final _g:h2d.Graphics = cast $gRef;
								_g.endFill();
							});
						case GSLineWidth(_):
							polyExprs.push(macro {
								final _g:h2d.Graphics = cast $gRef;
								_g.lineStyle();
							});
					}

					exprs.push(macro $b{polyExprs});
				}
		}

		return exprs;
	}

	/** A shape with an `edge:`, drawn by `bh.base.RoughEdge` as the builder draws it (`MultiAnimBuilder.drawRoughGraphicsElement`). **/
	static function roughGraphicsElementExpr(gRef:Expr, element:GraphicsElement, px:Expr, py:Expr, edge:GraphicsEdge, node:Node, pos:Position):Expr {
		final rough = edge.rough;
		final fringe = edge.fringe;
		final rSize = rough != null ? rvToExpr(rough.size) : macro 0.0;
		final rStep = rough != null ? rvToExpr(rough.step) : macro Math.NaN;
		final rSeed = rough != null ? rvToExprInt(rough.seed) : macro 0;
		final fSize = fringe != null ? rvToExpr(fringe.size) : macro 0.0;
		final fStep = fringe != null ? rvToExpr(fringe.step) : macro Math.NaN;
		final fSeed = fringe != null ? rvToExprInt(fringe.seed) : macro 0;
		// the shared spec: a redraw (every setParameter of a param the shape uses) makes none
		final specExpr = macro bh.base.RoughEdge.RoughEdgeSpec.shared($rSize, $rStep, $rSeed, $fSize, $fStep, $fSeed);
		inline function widthOf(style:GraphicsStyle):Expr
			return switch style {
				case GSFilled: macro -1.0;
				case GSLineWidth(lw): rvToExpr(lw);
			};
		final drawExpr:Expr = switch element {
			case GERect(color, style, width, height):
				final c = rvToExpr(color);
				final w = rvToExpr(width);
				final h = rvToExpr(height);
				final lw = widthOf(style);
				macro bh.base.RoughEdge.rect(_g, $px, $py, $w, $h, $c, $lw, _spec);
			case GERoundRect(color, style, width, height, radius):
				final c = rvToExpr(color);
				final w = rvToExpr(width);
				final h = rvToExpr(height);
				final r = rvToExpr(radius);
				final lw = widthOf(style);
				macro bh.base.RoughEdge.roundRect(_g, $px, $py, $w, $h, $r, $c, $lw, _spec);
			case GECircle(color, style, radius):
				final c = rvToExpr(color);
				final r = rvToExpr(radius);
				final lw = widthOf(style);
				macro {
					final _r:Float = $r;
					bh.base.RoughEdge.ellipse(_g, $px, $py, _r, _r, $c, $lw, _spec);
				};
			case GEEllipse(color, style, radiusX, radiusY):
				final c = rvToExpr(color);
				final rx = rvToExpr(radiusX);
				final ry = rvToExpr(radiusY);
				final lw = widthOf(style);
				macro bh.base.RoughEdge.ellipse(_g, $px, $py, $rx, $ry, $c, $lw, _spec);
			case GEArc(color, style, radius, startAngle, arcAngle):
				// an arc is never filled: a filled one is drawn as a line a pixel wide, as without an edge
				final c = rvToExpr(color);
				final r = rvToExpr(radius);
				final sa = rvToExpr(startAngle);
				final aa = rvToExpr(arcAngle);
				final lw = switch style {
					case GSFilled: macro 1.0;
					case GSLineWidth(w): rvToExpr(w);
				};
				macro bh.base.RoughEdge.pie(_g, $px, $py, $r, hxd.Math.degToRad($sa), hxd.Math.degToRad($aa), $c, $lw, _spec);
			case GEPolygon(color, style, points):
				final c = rvToExpr(color);
				final lw = widthOf(style);
				// corner by corner into RoughEdge's own buffer, so a redraw makes no array
				final corners:Array<Expr> = [macro bh.base.RoughEdge.beginPolygon()];
				for (p in points) {
					final xy = coordsToXYExprs(p, pos, node);
					final x = xy.x;
					final y = xy.y;
					corners.push(macro bh.base.RoughEdge.polygonPoint($px + $x, $py + $y));
				}
				corners.push(macro bh.base.RoughEdge.endPolygon(_g, $c, $lw, _spec));
				macro $b{corners};
			case GELine(color, lineWidth, start, end):
				final c = rvToExpr(color);
				final lw = rvToExpr(lineWidth);
				final s = coordsToXYExprs(start, pos, node);
				final e = coordsToXYExprs(end, pos, node);
				final sx = s.x;
				final sy = s.y;
				final ex = e.x;
				final ey = e.y;
				macro bh.base.RoughEdge.line(_g, $px + $sx, $py + $sy, $px + $ex, $py + $ey, $c, $lw, _spec);
		};
		return macro {
			final _g:h2d.Graphics = cast $gRef;
			final _spec = $specExpr;
			$drawExpr;
		};
	}

	/** The params a shape's `edge:` uses (none for a plain edge). **/
	static function collectGraphicsEdgeParamRefs(edge:Null<GraphicsEdge>, refs:Array<String>):Void {
		if (edge == null)
			return;
		for (style in [edge.rough, edge.fringe])
			if (style != null) {
				collectParamRefsImpl(style.size, refs);
				collectParamRefsImpl(style.step, refs);
				collectParamRefsImpl(style.seed, refs);
			}
	}

	// ==================== Pixels ====================

	/** Resolve a Coordinates value to compile-time {x:Float, y:Float}, supporting all coordinate types */
	static function coordsToStaticXY(coords:Coordinates, pos:Position, ?node:MultiAnimParser.Node):Null<{x:Float, y:Float}> {
		if (coords == null) return {x: 0.0, y: 0.0};
		return switch (coords) {
			case ZERO: {x: 0.0, y: 0.0};
			case OFFSET(xrv, yrv):
				final xVal = resolveRVStatic(xrv);
				final yVal = resolveRVStatic(yrv);
				if (xVal != null && yVal != null) {x: xVal, y: yVal} else null;
			case SELECTED_GRID_POSITION(gridX, gridY):
				final grid = getGridFromNode(node);
				final gx = resolveRVStatic(gridX);
				final gy = resolveRVStatic(gridY);
				if (grid != null && gx != null && gy != null) {x: Std.int(gx) * grid.spacingX, y: Std.int(gy) * grid.spacingY} else null;
			case SELECTED_HEX_CUBE(q, r, s):
				final hexLayout = getHexLayoutForNode(node);
				if (hexLayout != null) {
					final qv = resolveRVStatic(q);
					final rv2 = resolveRVStatic(r);
					final sv = resolveRVStatic(s);
					if (qv != null && rv2 != null && sv != null) {
						final hex = new bh.base.Hex.FractionalHex(qv, rv2, sv).round();
						final pt = hexLayout.hexToPixel(hex);
						{x: pt.x, y: pt.y};
					} else null;
				} else null;
			case SELECTED_HEX_OFFSET(col, row, parity):
				final hexLayout = getHexLayoutForNode(node);
				if (hexLayout != null) {
					final c = resolveRVStatic(col);
					final r2 = resolveRVStatic(row);
					if (c != null && r2 != null) {
						final parityVal = switch (parity) { case EVEN: bh.base.Hex.OffsetCoord.EVEN; case ODD: bh.base.Hex.OffsetCoord.ODD; };
						final hex = switch (hexLayout.orientation) {
							case POINTY: bh.base.Hex.OffsetCoord.roffsetToCube(parityVal, new bh.base.Hex.OffsetCoord(Std.int(c), Std.int(r2)));
							case FLAT: bh.base.Hex.OffsetCoord.qoffsetToCube(parityVal, new bh.base.Hex.OffsetCoord(Std.int(c), Std.int(r2)));
						};
						final pt = hexLayout.hexToPixel(hex);
						{x: pt.x, y: pt.y};
					} else null;
				} else null;
			case SELECTED_HEX_DOUBLED(col2, row2):
				final hexLayout = getHexLayoutForNode(node);
				if (hexLayout != null) {
					final c = resolveRVStatic(col2);
					final r2 = resolveRVStatic(row2);
					if (c != null && r2 != null) {
						final hex = switch (hexLayout.orientation) {
							case POINTY: bh.base.Hex.DoubledCoord.rdoubledToCube(new bh.base.Hex.DoubledCoord(Std.int(c), Std.int(r2)));
							case FLAT: bh.base.Hex.DoubledCoord.qdoubledToCube(new bh.base.Hex.DoubledCoord(Std.int(c), Std.int(r2)));
						};
						final pt = hexLayout.hexToPixel(hex);
						{x: pt.x, y: pt.y};
					} else null;
				} else null;
			case SELECTED_HEX_PIXEL(px, py):
				// pixelToHex can't be statically resolved at macro time
				null;
			case SELECTED_HEX_CELL_CORNER(cell, cornerIndex, factor):
				final hexLayout = getHexLayoutForNode(node);
				if (hexLayout != null) {
					final ci = resolveRVStatic(cornerIndex);
					final f = resolveRVStatic(factor);
					final cellHex = resolveCoordToStaticHex(cell, hexLayout);
					if (ci != null && f != null && cellHex != null) {
						final pt = hexLayout.polygonCorner(cellHex, Std.int(ci), f);
						{x: pt.x, y: pt.y};
					} else null;
				} else null;
			case SELECTED_HEX_CELL_EDGE(cell, direction, factor):
				final hexLayout = getHexLayoutForNode(node);
				if (hexLayout != null) {
					final d = resolveRVStatic(direction);
					final f = resolveRVStatic(factor);
					final cellHex = resolveCoordToStaticHex(cell, hexLayout);
					if (d != null && f != null && cellHex != null) {
						final pt = hexLayout.polygonEdge(cellHex, Std.int(d), f);
						{x: pt.x, y: pt.y};
					} else null;
				} else null;
			case SELECTED_HEX_CORNER(count, factor):
				final hexLayout = getHexLayoutForNode(node);
				if (hexLayout != null) {
					final c = resolveRVStatic(count);
					final f = resolveRVStatic(factor);
					if (c != null && f != null) {
						final pt = hexLayout.polygonCorner(bh.base.Hex.zero(), Std.int(c), f);
						{x: pt.x, y: pt.y};
					} else null;
				} else null;
			case SELECTED_HEX_EDGE(direction, factor):
				final hexLayout = getHexLayoutForNode(node);
				if (hexLayout != null) {
					final d = resolveRVStatic(direction);
					final f = resolveRVStatic(factor);
					if (d != null && f != null) {
						final pt = hexLayout.polygonEdge(bh.base.Hex.zero(), Std.int(d), f);
						{x: pt.x, y: pt.y};
					} else null;
				} else null;
			case LAYOUT(layoutName, index):
				final idx = index != null ? resolveRVStatic(index) : 0.0;
				if (idx != null) resolveLayoutPosition(layoutName, Std.int(idx)) else null;
			case NAMED_COORD(name, coord):
				final namedCS = if (node != null) getNamedCoordSystem(name, node) else null;
				if (namedCS != null) {
					resolveNamedCoordStatic(namedCS, coord, pos, node);
				} else null;
			case WITH_OFFSET(base, offsetX, offsetY):
				final basePt = coordsToStaticXY(base, pos, node);
				final ox = resolveRVStatic(offsetX);
				final oy = resolveRVStatic(offsetY);
				if (basePt != null && ox != null && oy != null) {x: basePt.x + ox, y: basePt.y + oy} else null;
			case EXTRA_POINT_REF(_, _, _) | EXTRA_POINT_ANIM(_, _, _, _, _) | EXT_POINT(_, _):
				null; // requires runtime resolution — not available at macro time
		};
	}

	/** Resolve a named coordinate system's inner coordinate statically */
	static function resolveNamedCoordStatic(namedCS:CoordinateSystems.CoordinateSystemDef, coord:Coordinates, pos:Position, node:MultiAnimParser.Node):Null<{x:Float, y:Float}> {
		switch (namedCS) {
			case NamedGrid(system):
				return switch (coord) {
					case SELECTED_GRID_POSITION(gridX, gridY):
						final gx = resolveRVStatic(gridX);
						final gy = resolveRVStatic(gridY);
						if (gx != null && gy != null) {x: system.spacingX * Std.int(gx), y: system.spacingY * Std.int(gy)} else null;
					default: null;
				};
			case NamedHex(system):
				final hexLayout = system.hexLayout;
				return switch (coord) {
					case SELECTED_HEX_CUBE(q, r, s):
						final qv = resolveRVStatic(q);
						final rv2 = resolveRVStatic(r);
						final sv = resolveRVStatic(s);
						if (qv != null && rv2 != null && sv != null) {
							final hex = new bh.base.Hex.FractionalHex(qv, rv2, sv).round();
							final pt = hexLayout.hexToPixel(hex);
							{x: pt.x, y: pt.y};
						} else null;
					case SELECTED_HEX_CORNER(count, factor):
						final c = resolveRVStatic(count);
						final f = resolveRVStatic(factor);
						if (c != null && f != null) {
							final pt = hexLayout.polygonCorner(bh.base.Hex.zero(), Std.int(c), f);
							{x: pt.x, y: pt.y};
						} else null;
					case SELECTED_HEX_EDGE(direction, factor):
						final d = resolveRVStatic(direction);
						final f = resolveRVStatic(factor);
						if (d != null && f != null) {
							final pt = hexLayout.polygonEdge(bh.base.Hex.zero(), Std.int(d), f);
							{x: pt.x, y: pt.y};
						} else null;
					default: null;
				};
		}
	}

	/** Resolve a cell Coordinates to a static Hex for use in cell-relative operations */
	static function resolveCoordToStaticHex(cell:Coordinates, hexLayout:bh.base.Hex.HexLayout):Null<bh.base.Hex> {
		return switch (cell) {
			case SELECTED_HEX_CUBE(q, r, s):
				final qv = resolveRVStatic(q);
				final rv2 = resolveRVStatic(r);
				final sv = resolveRVStatic(s);
				if (qv != null && rv2 != null && sv != null)
					new bh.base.Hex.FractionalHex(qv, rv2, sv).round()
				else null;
			case SELECTED_HEX_OFFSET(col, row, parity):
				final c = resolveRVStatic(col);
				final r2 = resolveRVStatic(row);
				if (c != null && r2 != null) {
					final parityVal = switch (parity) { case EVEN: bh.base.Hex.OffsetCoord.EVEN; case ODD: bh.base.Hex.OffsetCoord.ODD; };
					switch (hexLayout.orientation) {
						case POINTY: bh.base.Hex.OffsetCoord.roffsetToCube(parityVal, new bh.base.Hex.OffsetCoord(Std.int(c), Std.int(r2)));
						case FLAT: bh.base.Hex.OffsetCoord.qoffsetToCube(parityVal, new bh.base.Hex.OffsetCoord(Std.int(c), Std.int(r2)));
					};
				} else null;
			case SELECTED_HEX_DOUBLED(col2, row2):
				final c = resolveRVStatic(col2);
				final r2 = resolveRVStatic(row2);
				if (c != null && r2 != null) {
					switch (hexLayout.orientation) {
						case POINTY: bh.base.Hex.DoubledCoord.rdoubledToCube(new bh.base.Hex.DoubledCoord(Std.int(c), Std.int(r2)));
						case FLAT: bh.base.Hex.DoubledCoord.qdoubledToCube(new bh.base.Hex.DoubledCoord(Std.int(c), Std.int(r2)));
					};
				} else null;
			case SELECTED_HEX_PIXEL(_, _):
				// pixelToHex can't be statically resolved at macro time
				null;
			default: null;
		};
	}

	/** Generate a runtime macro expression that evaluates to bh.base.Hex at runtime.
	 *  Mirrors resolveCoordToStaticHex() but produces expressions instead of values.
	 *  Parity and orientation are known at macro time and baked into generated code. */
	static function resolveCoordToRuntimeHexExpr(cell:Coordinates, hexLayout:bh.base.Hex.HexLayout):Null<Expr> {
		return switch (cell) {
			case SELECTED_HEX_CUBE(q, r, s):
				final qExpr = rvToExpr(q);
				final rExpr = rvToExpr(r);
				final sExpr = rvToExpr(s);
				macro new bh.base.Hex.FractionalHex($qExpr, $rExpr, $sExpr).round();
			case SELECTED_HEX_OFFSET(col, row, parity):
				final colExpr = rvToExprInt(col);
				final rowExpr = rvToExprInt(row);
				final parityExpr = switch (parity) {
					case EVEN: macro bh.base.Hex.OffsetCoord.EVEN;
					case ODD: macro bh.base.Hex.OffsetCoord.ODD;
				};
				switch (hexLayout.orientation) {
					case POINTY: macro bh.base.Hex.OffsetCoord.roffsetToCube($parityExpr, new bh.base.Hex.OffsetCoord($colExpr, $rowExpr));
					case FLAT: macro bh.base.Hex.OffsetCoord.qoffsetToCube($parityExpr, new bh.base.Hex.OffsetCoord($colExpr, $rowExpr));
				};
			case SELECTED_HEX_DOUBLED(col2, row2):
				final colExpr = rvToExprInt(col2);
				final rowExpr = rvToExprInt(row2);
				switch (hexLayout.orientation) {
					case POINTY: macro bh.base.Hex.DoubledCoord.rdoubledToCube(new bh.base.Hex.DoubledCoord($colExpr, $rowExpr));
					case FLAT: macro bh.base.Hex.DoubledCoord.qdoubledToCube(new bh.base.Hex.DoubledCoord($colExpr, $rowExpr));
				};
			case SELECTED_HEX_PIXEL(px, py):
				final xExpr = rvToExpr(px);
				final yExpr = rvToExpr(py);
				final _hlRef = hexFieldRef(null, hexLayout);
				macro $_hlRef.pixelToHex(new bh.base.FPoint($xExpr, $yExpr)).round();
			default: null;
		};
	}

	/** Resolve an RVMethodCall($ref.method(args)) to a static {x, y} point at macro time.
	 *  Returns null if any argument can't be statically resolved. */
	static function resolveMethodCallToStaticPoint(ref:String, method:String, args:Array<ReferenceableValue>):Null<{x:Float, y:Float}> {
		final hexLayout = getHexLayoutForNode(currentProcessingNode);
		final grid = getGridFromCurrentNode();

		// Grid methods
		if (ref == "grid" || ref == "ctx.grid") {
			if (grid == null) return null;
			switch (method) {
				case "pos":
					if (args.length < 2) return null;
					final gx = resolveRVStatic(args[0]);
					final gy = resolveRVStatic(args[1]);
					if (gx == null || gy == null) return null;
					var ox:Float = 0; var oy:Float = 0;
					if (args.length >= 4) {
						final oxv = resolveRVStatic(args[2]);
						final oyv = resolveRVStatic(args[3]);
						if (oxv == null || oyv == null) return null;
						ox = oxv; oy = oyv;
					}
					return {x: Std.int(gx) * grid.spacingX + Std.int(ox), y: Std.int(gy) * grid.spacingY + Std.int(oy)};
				default: return null;
			}
		}

		// Named grid systems
		if (currentProcessingNode != null) {
			final namedCS = getNamedCoordSystem(ref, currentProcessingNode);
			if (namedCS != null) {
				switch (namedCS) {
					case NamedGrid(system):
						switch (method) {
							case "pos":
								if (args.length < 2) return null;
								final gx = resolveRVStatic(args[0]);
								final gy = resolveRVStatic(args[1]);
								if (gx == null || gy == null) return null;
								var ox:Float = 0; var oy:Float = 0;
								if (args.length >= 4) {
									final oxv = resolveRVStatic(args[2]);
									final oyv = resolveRVStatic(args[3]);
									if (oxv == null || oyv == null) return null;
									ox = oxv; oy = oyv;
								}
								return {x: Std.int(gx) * system.spacingX + Std.int(ox), y: Std.int(gy) * system.spacingY + Std.int(oy)};
							default: return null;
						}
					case NamedHex(system):
						return resolveHexMethodToStaticPoint(system.hexLayout, method, args);
				}
			}
		}

		// Hex methods
		if (hexLayout == null) return null;
		return resolveHexMethodToStaticPoint(hexLayout, method, args);
	}

	static function resolveHexMethodToStaticPoint(hexLayout:bh.base.Hex.HexLayout, method:String, args:Array<ReferenceableValue>):Null<{x:Float, y:Float}> {
		switch (method) {
			case "corner":
				if (args.length < 1) return null;
				final idx = resolveRVStatic(args[0]);
				final factor = if (args.length >= 2) resolveRVStatic(args[1]) else 1.0;
				if (idx == null || factor == null) return null;
				final pt = hexLayout.polygonCorner(bh.base.Hex.zero(), Std.int(idx), factor);
				return {x: pt.x, y: pt.y};
			case "edge":
				if (args.length < 1) return null;
				final dir = resolveRVStatic(args[0]);
				final factor = if (args.length >= 2) resolveRVStatic(args[1]) else 1.0;
				if (dir == null || factor == null) return null;
				final pt = hexLayout.polygonEdge(bh.base.Hex.zero(), Std.int(dir), factor);
				return {x: pt.x, y: pt.y};
			case "cube":
				if (args.length != 3) return null;
				final qv = resolveRVStatic(args[0]);
				final rv2 = resolveRVStatic(args[1]);
				final sv = resolveRVStatic(args[2]);
				if (qv == null || rv2 == null || sv == null) return null;
				final hex = new bh.base.Hex.FractionalHex(qv, rv2, sv).round();
				final pt = hexLayout.hexToPixel(hex);
				return {x: pt.x, y: pt.y};
			case "offset":
				if (args.length < 2) return null;
				final c = resolveRVStatic(args[0]);
				final r2 = resolveRVStatic(args[1]);
				if (c == null || r2 == null) return null;
				final parityVal = if (args.length >= 3) {
					switch (args[2]) {
						case RVString(s) if (s == "odd"): bh.base.Hex.OffsetCoord.ODD;
						default: bh.base.Hex.OffsetCoord.EVEN;
					};
				} else bh.base.Hex.OffsetCoord.EVEN;
				final hex = switch (hexLayout.orientation) {
					case POINTY: bh.base.Hex.OffsetCoord.roffsetToCube(parityVal, new bh.base.Hex.OffsetCoord(Std.int(c), Std.int(r2)));
					case FLAT: bh.base.Hex.OffsetCoord.qoffsetToCube(parityVal, new bh.base.Hex.OffsetCoord(Std.int(c), Std.int(r2)));
				};
				final pt = hexLayout.hexToPixel(hex);
				return {x: pt.x, y: pt.y};
			case "doubled":
				if (args.length != 2) return null;
				final c = resolveRVStatic(args[0]);
				final r2 = resolveRVStatic(args[1]);
				if (c == null || r2 == null) return null;
				final hex = switch (hexLayout.orientation) {
					case POINTY: bh.base.Hex.DoubledCoord.rdoubledToCube(new bh.base.Hex.DoubledCoord(Std.int(c), Std.int(r2)));
					case FLAT: bh.base.Hex.DoubledCoord.qdoubledToCube(new bh.base.Hex.DoubledCoord(Std.int(c), Std.int(r2)));
				};
				final pt = hexLayout.hexToPixel(hex);
				return {x: pt.x, y: pt.y};
			case "pixel":
				// pixelToHex not available at macro time
				return null;
			default: return null;
		}
	}

	/** Generate a runtime expression for extracting .x or .y from a coordinate method call */
	static function resolveMethodCallToRuntimeComponentExpr(ref:String, method:String, args:Array<ReferenceableValue>, component:String):Expr {
		if (method == "point" && extNames.exists(ref) && args.length == 1) {
			final pointName = switch args[0] {
				case RVString(s): s;
				default: Context.error('$$$ref.point() takes the point\'s name, written', Context.currentPos());
			};
			final epExpr = extPointExpr(ref, pointName, Context.currentPos());
			return component == "x" ? macro ($epExpr.x : Float) : macro ($epExpr.y : Float);
		}
		final argExprs = args.map(a -> rvToExpr(a));

		// Grid methods — check named systems too
		var gridSystem:Null<GridCoordinateSystem> = null;
		if (ref == "grid" || ref == "ctx.grid") {
			gridSystem = getGridFromCurrentNode();
		} else if (currentProcessingNode != null) {
			final namedCS = getNamedCoordSystem(ref, currentProcessingNode);
			if (namedCS != null) {
				switch (namedCS) {
					case NamedGrid(system): gridSystem = system;
					case NamedHex(_): // fall through to hex handling below
				}
			}
		}
		if (gridSystem != null) {
			switch (method) {
				case "pos":
					final sx:Int = gridSystem.spacingX;
					final sy:Int = gridSystem.spacingY;
					final gxExpr = argExprs[0];
					final gyExpr = argExprs[1];
					// Std.int on every arg — the builder resolves all four through
					// resolveAsInteger before resolveAsGrid, so floats truncate to cells.
					if (component == "x") {
						if (argExprs.length >= 4) { final oxExpr = argExprs[2]; return macro Std.int($gxExpr) * $v{sx} + Std.int($oxExpr); }
						return macro Std.int($gxExpr) * $v{sx};
					} else {
						if (argExprs.length >= 4) { final oyExpr = argExprs[3]; return macro Std.int($gyExpr) * $v{sy} + Std.int($oyExpr); }
						return macro Std.int($gyExpr) * $v{sy};
					}
				default:
					Context.error('Runtime .$component extraction not supported for grid method .$method()', Context.currentPos());
					return macro 0;
			}
		}

		// $ref.extraPoint("name" [, fallbackX, fallbackY]).x / .y — runtime resolution via named element
		if (method == "extraPoint") {
			final elementFields = namedElements.get(ref);
			if (elementFields == null || elementFields.length == 0) {
				Context.error('ProgrammableCodeGen: extraPoint reference: element "$ref" not found in named elements', Context.currentPos());
				return macro 0;
			}
			final epExpr = extraPointOfExpr(elementFields, argExprs[0]);
			final hasFallback = argExprs.length >= 3;
			final fbExpr = if (hasFallback) (component == "x" ? argExprs[1] : argExprs[2]) else null;
			if (hasFallback) {
				if (component == "x")
					return macro { final _ep = $epExpr; if (_ep != null) (_ep.x : Float) else $fbExpr; };
				else
					return macro { final _ep = $epExpr; if (_ep != null) (_ep.y : Float) else $fbExpr; };
			} else {
				if (component == "x")
					return macro { final _ep = $epExpr; if (_ep == null) throw "extraPoint not found"; (_ep.x : Float); };
				else
					return macro { final _ep = $epExpr; if (_ep == null) throw "extraPoint not found"; (_ep.y : Float); };
			}
		}

		// Hex methods — need _hexLayout field
		if (hexLayoutFieldCount == 0) {
			Context.error('Runtime hex .$component extraction requires hex coordinate system with runtime parameters in scope', Context.currentPos());
			return macro 0;
		}

		final _hlRef = hexFieldRef(currentProcessingNode);
		switch (method) {
			case "corner":
				if (argExprs.length < 1) Context.error('corner() requires at least 1 argument', Context.currentPos());
				final idxExpr = argExprs[0];
				final factorExpr = if (argExprs.length >= 2) argExprs[1] else macro 1.0;
				if (component == "x")
					return macro $_hlRef.polygonCorner(bh.base.Hex.zero(), $idxExpr, $factorExpr).x;
				else
					return macro $_hlRef.polygonCorner(bh.base.Hex.zero(), $idxExpr, $factorExpr).y;
			case "edge":
				if (argExprs.length < 1) Context.error('edge() requires at least 1 argument', Context.currentPos());
				final dirExpr = argExprs[0];
				final factorExpr = if (argExprs.length >= 2) argExprs[1] else macro 1.0;
				if (component == "x")
					return macro $_hlRef.polygonEdge(bh.base.Hex.zero(), $dirExpr, $factorExpr).x;
				else
					return macro $_hlRef.polygonEdge(bh.base.Hex.zero(), $dirExpr, $factorExpr).y;
			case "cube":
				if (argExprs.length != 3) Context.error('cube() requires 3 arguments', Context.currentPos());
				final qExpr = argExprs[0];
				final rExpr = argExprs[1];
				final sExpr = argExprs[2];
				if (component == "x")
					return macro $_hlRef.hexToPixel(new bh.base.Hex.FractionalHex($qExpr, $rExpr, $sExpr).round()).x;
				else
					return macro $_hlRef.hexToPixel(new bh.base.Hex.FractionalHex($qExpr, $rExpr, $sExpr).round()).y;
			case "offset":
				if (argExprs.length < 2) Context.error('offset() requires at least 2 arguments', Context.currentPos());
				final colExpr = argExprs[0];
				final rowExpr = argExprs[1];
				final parityStr = if (args.length >= 3) switch (args[2]) { case RVString(s): s; default: "even"; } else "even";
				final parityExpr = if (parityStr == "odd") macro bh.base.Hex.OffsetCoord.ODD else macro bh.base.Hex.OffsetCoord.EVEN;
				final hexLayout = getHexLayoutForNode(currentProcessingNode);
				if (hexLayout != null) {
					final hexExpr = switch (hexLayout.orientation) {
						case POINTY: macro bh.base.Hex.OffsetCoord.roffsetToCube($parityExpr, new bh.base.Hex.OffsetCoord($colExpr, $rowExpr));
						case FLAT: macro bh.base.Hex.OffsetCoord.qoffsetToCube($parityExpr, new bh.base.Hex.OffsetCoord($colExpr, $rowExpr));
					};
					if (component == "x")
						return macro $_hlRef.hexToPixel($hexExpr).x;
					else
						return macro $_hlRef.hexToPixel($hexExpr).y;
				} else { Context.error('offset() requires hex coordinate system in scope', Context.currentPos()); return macro 0; }
			case "doubled":
				if (argExprs.length != 2) Context.error('doubled() requires 2 arguments', Context.currentPos());
				final colExpr = argExprs[0];
				final rowExpr = argExprs[1];
				final hexLayout = getHexLayoutForNode(currentProcessingNode);
				if (hexLayout != null) {
					final hexExpr = switch (hexLayout.orientation) {
						case POINTY: macro bh.base.Hex.DoubledCoord.rdoubledToCube(new bh.base.Hex.DoubledCoord($colExpr, $rowExpr));
						case FLAT: macro bh.base.Hex.DoubledCoord.qdoubledToCube(new bh.base.Hex.DoubledCoord($colExpr, $rowExpr));
					};
					if (component == "x")
						return macro $_hlRef.hexToPixel($hexExpr).x;
					else
						return macro $_hlRef.hexToPixel($hexExpr).y;
				} else { Context.error('doubled() requires hex coordinate system in scope', Context.currentPos()); return macro 0; }
			case "pixel":
				if (argExprs.length != 2) Context.error('pixel() requires 2 arguments', Context.currentPos());
				final xExpr = argExprs[0];
				final yExpr = argExprs[1];
				final ptExpr = macro $_hlRef.hexToPixel($_hlRef.pixelToHex(new bh.base.FPoint($xExpr, $yExpr)).round());
				if (component == "x")
					return macro $ptExpr.x;
				else
					return macro $ptExpr.y;
			default:
				Context.error('Runtime .$component extraction not supported for method .$method()', Context.currentPos());
				return macro 0;
		}
	}

	/** Resolve a Coordinates value to expression pair {x:Expr, y:Expr}, supporting all coordinate types.
	 *  Falls back to rvToExpr for OFFSET when static resolution fails (param-dependent). */
	static function coordsToXYExprs(coords:Coordinates, pos:Position, ?node:MultiAnimParser.Node, ?hexLayoutOverride:bh.base.Hex.HexLayout):{x:Expr, y:Expr} {
		if (coords == null) return {x: macro 0.0, y: macro 0.0};

		// First try static resolution (works for all coordinate types)
		final staticXY = coordsToStaticXY(coords, pos, node);
		if (staticXY != null) {
			return {x: macro $v{staticXY.x}, y: macro $v{staticXY.y}};
		}

		// Fall back to expression-based resolution for param-dependent coords.
		// hexLayoutOverride carries a NAMED hex system's layout through the NamedHex
		// recursion — without it the lowering referenced the ambient system's field
		// (wrong layout, or a never-synthesized _hexLayout when none exists).
		final _hlRef = hexLayoutOverride != null
			? hexFieldRef(null, hexLayoutOverride, pos)
			: hexFieldRef(node != null ? node : currentProcessingNode);
		return switch (coords) {
			case OFFSET(xrv, yrv):
				{x: rvToExpr(xrv), y: rvToExpr(yrv)};
			case SELECTED_HEX_CUBE(q, r, s):
				final qExpr = rvToExpr(q);
				final rExpr = rvToExpr(r);
				final sExpr = rvToExpr(s);
				{
					x: macro $_hlRef.hexToPixel(new bh.base.Hex.FractionalHex($qExpr, $rExpr, $sExpr).round()).x,
					y: macro $_hlRef.hexToPixel(new bh.base.Hex.FractionalHex($qExpr, $rExpr, $sExpr).round()).y
				};
			case SELECTED_HEX_CORNER(count, factor):
				final cExpr = rvToExprInt(count);
				final fExpr = rvToExpr(factor);
				{
					x: macro $_hlRef.polygonCorner(bh.base.Hex.zero(), $cExpr, $fExpr).x,
					y: macro $_hlRef.polygonCorner(bh.base.Hex.zero(), $cExpr, $fExpr).y
				};
			case SELECTED_HEX_EDGE(dir, factor):
				final dExpr = rvToExprInt(dir);
				final fExpr = rvToExpr(factor);
				{
					x: macro $_hlRef.polygonEdge(bh.base.Hex.zero(), $dExpr, $fExpr).x,
					y: macro $_hlRef.polygonEdge(bh.base.Hex.zero(), $dExpr, $fExpr).y
				};
			case SELECTED_HEX_OFFSET(col, row, parity):
				final colExpr = rvToExprInt(col);
				final rowExpr = rvToExprInt(row);
				final parityExpr = switch (parity) { case EVEN: macro bh.base.Hex.OffsetCoord.EVEN; case ODD: macro bh.base.Hex.OffsetCoord.ODD; };
				final hexLayout = if (node != null) getHexLayoutForNode(node) else null;
				if (hexLayout != null) {
					final hexExpr = switch (hexLayout.orientation) {
						case POINTY: macro bh.base.Hex.OffsetCoord.roffsetToCube($parityExpr, new bh.base.Hex.OffsetCoord($colExpr, $rowExpr));
						case FLAT: macro bh.base.Hex.OffsetCoord.qoffsetToCube($parityExpr, new bh.base.Hex.OffsetCoord($colExpr, $rowExpr));
					};
					{ x: macro $_hlRef.hexToPixel($hexExpr).x, y: macro $_hlRef.hexToPixel($hexExpr).y };
				} else {
					Context.error('ProgrammableCodeGen: hex offset requires hex coordinate system', pos);
					{x: macro 0.0, y: macro 0.0};
				}
			case SELECTED_HEX_DOUBLED(col, row):
				final colExpr = rvToExprInt(col);
				final rowExpr = rvToExprInt(row);
				final hexLayout = if (node != null) getHexLayoutForNode(node) else null;
				if (hexLayout != null) {
					final hexExpr = switch (hexLayout.orientation) {
						case POINTY: macro bh.base.Hex.DoubledCoord.rdoubledToCube(new bh.base.Hex.DoubledCoord($colExpr, $rowExpr));
						case FLAT: macro bh.base.Hex.DoubledCoord.qdoubledToCube(new bh.base.Hex.DoubledCoord($colExpr, $rowExpr));
					};
					{ x: macro $_hlRef.hexToPixel($hexExpr).x, y: macro $_hlRef.hexToPixel($hexExpr).y };
				} else {
					Context.error('ProgrammableCodeGen: hex doubled requires hex coordinate system', pos);
					{x: macro 0.0, y: macro 0.0};
				}
			case SELECTED_HEX_PIXEL(px, py):
				final xExpr = rvToExpr(px);
				final yExpr = rvToExpr(py);
				{
					x: macro $_hlRef.hexToPixel($_hlRef.pixelToHex(new bh.base.FPoint($xExpr, $yExpr)).round()).x,
					y: macro $_hlRef.hexToPixel($_hlRef.pixelToHex(new bh.base.FPoint($xExpr, $yExpr)).round()).y
				};
			case ZERO:
				{x: macro 0.0, y: macro 0.0};
			case SELECTED_GRID_POSITION(gridX, gridY):
				final grid = getGridFromNode(node);
				if (grid != null) {
					final gxExpr = rvToExprInt(gridX);
					final gyExpr = rvToExprInt(gridY);
					final sx:Int = grid.spacingX;
					final sy:Int = grid.spacingY;
					{x: macro Std.int($gxExpr) * $v{sx}, y: macro Std.int($gyExpr) * $v{sy}};
				} else {
					Context.error('ProgrammableCodeGen: grid coordinate requires grid coordinate system', pos);
					{x: macro 0.0, y: macro 0.0};
				}
			case LAYOUT(layoutName, index):
				final idx = index != null ? resolveRVStatic(index) : 0.0;
				if (idx != null) {
					final pt = resolveLayoutPosition(layoutName, Std.int(idx));
					if (pt != null) {
						{x: macro $v{pt.x}, y: macro $v{pt.y}};
					} else {
						Context.error('ProgrammableCodeGen: layout "$layoutName" not found or index out of range', pos);
						{x: macro 0.0, y: macro 0.0};
					}
				} else {
					// An index from a param: the point at runtime, as the builder resolves it
					final idxExpr = rvToExprInt(index);
					{x: macro this._pb.getLayoutPoint($v{layoutName}, $idxExpr).x, y: macro this._pb.getLayoutPoint($v{layoutName}, $idxExpr).y};
				}
			case NAMED_COORD(name, coord):
				final namedCS = if (node != null) getNamedCoordSystem(name, node) else null;
				if (namedCS != null) {
					switch (namedCS) {
						case NamedGrid(system):
							switch (coord) {
								case SELECTED_GRID_POSITION(gridX, gridY):
									final gxExpr = rvToExprInt(gridX);
									final gyExpr = rvToExprInt(gridY);
									final sx:Int = system.spacingX;
									final sy:Int = system.spacingY;
									{x: macro Std.int($gxExpr) * $v{sx}, y: macro Std.int($gyExpr) * $v{sy}};
								default:
									Context.error('ProgrammableCodeGen: unsupported coordinate type inside named grid', pos);
									{x: macro 0.0, y: macro 0.0};
							}
						case NamedHex(system):
							// Delegate to the hex handling by recursing with the inner coord,
							// carrying the NAMED system's layout (not the ambient one).
							coordsToXYExprs(coord, pos, node, system.hexLayout);
					}
				} else {
					Context.error('ProgrammableCodeGen: named coordinate system "$name" not found', pos);
					{x: macro 0.0, y: macro 0.0};
				}
			case WITH_OFFSET(base, offsetX, offsetY):
				final baseXY = coordsToXYExprs(base, pos, node, hexLayoutOverride);
				final oxExpr = rvToExpr(offsetX);
				final oyExpr = rvToExpr(offsetY);
				final bx = baseXY.x;
				final by = baseXY.y;
				{x: macro $bx + $oxExpr, y: macro $by + $oyExpr};
			case SELECTED_HEX_CELL_CORNER(cell, cornerIndex, factor):
				final hexLayout = getHexLayoutForNode(node);
				if (hexLayout != null) {
					final ciExpr = rvToExprInt(cornerIndex);
					final fExpr = rvToExpr(factor);
					final cellHex = resolveCoordToStaticHex(cell, hexLayout);
					if (cellHex != null) {
						{
							x: macro $_hlRef.polygonCorner(new bh.base.Hex($v{cellHex.q}, $v{cellHex.r}, $v{cellHex.s}), $ciExpr, $fExpr).x,
							y: macro $_hlRef.polygonCorner(new bh.base.Hex($v{cellHex.q}, $v{cellHex.r}, $v{cellHex.s}), $ciExpr, $fExpr).y
						};
					} else {
						final cellExpr = resolveCoordToRuntimeHexExpr(cell, hexLayout);
						if (cellExpr != null) {
							{
								x: macro { final _cellHex = $cellExpr; $_hlRef.polygonCorner(_cellHex, $ciExpr, $fExpr).x; },
								y: macro { final _cellHex = $cellExpr; $_hlRef.polygonCorner(_cellHex, $ciExpr, $fExpr).y; }
							};
						} else {
							Context.error('ProgrammableCodeGen: cannot resolve cell coordinate for hex cell corner', pos);
							{x: macro 0.0, y: macro 0.0};
						}
					}
				} else {
					Context.error('ProgrammableCodeGen: hex cell corner requires hex coordinate system', pos);
					{x: macro 0.0, y: macro 0.0};
				}
			case SELECTED_HEX_CELL_EDGE(cell, direction, factor):
				final hexLayout = getHexLayoutForNode(node);
				if (hexLayout != null) {
					final dExpr = rvToExprInt(direction);
					final fExpr = rvToExpr(factor);
					final cellHex = resolveCoordToStaticHex(cell, hexLayout);
					if (cellHex != null) {
						{
							x: macro $_hlRef.polygonEdge(new bh.base.Hex($v{cellHex.q}, $v{cellHex.r}, $v{cellHex.s}), $dExpr, $fExpr).x,
							y: macro $_hlRef.polygonEdge(new bh.base.Hex($v{cellHex.q}, $v{cellHex.r}, $v{cellHex.s}), $dExpr, $fExpr).y
						};
					} else {
						final cellExpr = resolveCoordToRuntimeHexExpr(cell, hexLayout);
						if (cellExpr != null) {
							{
								x: macro { final _cellHex = $cellExpr; $_hlRef.polygonEdge(_cellHex, $dExpr, $fExpr).x; },
								y: macro { final _cellHex = $cellExpr; $_hlRef.polygonEdge(_cellHex, $dExpr, $fExpr).y; }
							};
						} else {
							Context.error('ProgrammableCodeGen: cannot resolve cell coordinate for hex cell edge', pos);
							{x: macro 0.0, y: macro 0.0};
						}
					}
				} else {
					Context.error('ProgrammableCodeGen: hex cell edge requires hex coordinate system', pos);
					{x: macro 0.0, y: macro 0.0};
				}
			case EXTRA_POINT_REF(elementName, pointName, fallback):
				final elementFields = namedElements.get(elementName);
				if (elementFields == null || elementFields.length == 0) {
					Context.error('ProgrammableCodeGen: extraPoint reference: element "$elementName" not found in named elements', pos);
					{x: macro 0.0, y: macro 0.0};
				} else {
					final epExpr = extraPointOfExpr(elementFields, macro $v{pointName});
					final fallbackXY = fallback != null ? coordsToXYExprs(fallback, pos, node) : null;
					final fbX = fallbackXY != null ? fallbackXY.x : null;
					final fbY = fallbackXY != null ? fallbackXY.y : null;
					{
						x: if (fbX != null)
							macro { final _ep = $epExpr; if (_ep != null) (_ep.x : Float) else $fbX; }
						else
							macro { final _ep = $epExpr; if (_ep == null) throw $v{'extraPoint: point "$pointName" not found'}; (_ep.x : Float); },
						y: if (fbY != null)
							macro { final _ep = $epExpr; if (_ep != null) (_ep.y : Float) else $fbY; }
						else
							macro { final _ep = $epExpr; if (_ep == null) throw $v{'extraPoint: point "$pointName" not found'}; (_ep.y : Float); }
					};
				}
			case EXT_POINT(elementName, pointName):
				final epExpr = extPointExpr(elementName, pointName, pos);
				{x: macro ($epExpr.x : Float), y: macro ($epExpr.y : Float)};
			case EXTRA_POINT_ANIM(filename, animName, pointName, selectorRefs, fallback):
				final fallbackXY = fallback != null ? coordsToXYExprs(fallback, pos, node) : null;
				final fbX = fallbackXY != null ? fallbackXY.x : null;
				final fbY = fallbackXY != null ? fallbackXY.y : null;
				// Build selector map expressions
				final selExprs:Array<Expr> = [macro final _selMap = new Map<String, String>()];
				for (k => v in selectorRefs) {
					final keyExpr:Expr = macro $v{k};
					final valExpr = rvToExpr(v);
					selExprs.push(macro _selMap.set($keyExpr, Std.string($valExpr)));
				}
				// Read, not played: playing would fire its opening events and hold its sounds
				selExprs.push(macro final _animSM = this._pb.resourceLoader.createAnimSM($v{filename}, _selMap));
				{
					x: {
						final block = selExprs.copy();
						if (fbX != null)
							block.push(macro { final _ep = _animSM.getExtraPointForAnim($v{pointName}, $v{animName}); if (_ep != null) (_ep.x : Float) else $fbX; })
						else
							block.push(macro { final _ep = _animSM.getExtraPointForAnim($v{pointName}, $v{animName}); if (_ep == null) throw $v{'extraPoint: point "$pointName" not found'}; (_ep.x : Float); });
						macro $b{block};
					},
					y: {
						final block = selExprs.copy();
						if (fbY != null)
							block.push(macro { final _ep = _animSM.getExtraPointForAnim($v{pointName}, $v{animName}); if (_ep != null) (_ep.y : Float) else $fbY; })
						else
							block.push(macro { final _ep = _animSM.getExtraPointForAnim($v{pointName}, $v{animName}); if (_ep == null) throw $v{'extraPoint: point "$pointName" not found'}; (_ep.y : Float); });
						macro $b{block};
					}
				};
		};
	}

	/** The scale pixels' shapes offset is taken at: the element's own, as the builder's. */
	static function pixelsShapesScale(node:Node):Expr {
		return node.scale != null ? rvToExpr(node.scale) : macro 1.0;
	}

	/** A text's width divided by its scale: a mirrored text (a negative x scale) is as wide. **/
	static function absOrNull(v:Null<Float>):Null<Float> {
		return v == null ? null : Math.abs(v);
	}

	/** Its y scale: `scale: sx, sy`'s second, else `sx` (the x scale's expression, given). **/
	static function scaleYOf(node:Node, sx:Expr):Expr {
		final sy = node.scaleY;
		return sy != null ? rvToExpr(sy) : sx;
	}

	/** The params its scale uses, both axes. **/
	static function scaleRefsOf(node:Node):Array<String> {
		final refs = node.scale != null ? collectParamRefs(node.scale) : [];
		final sy = node.scaleY;
		if (sy != null)
			for (r in collectParamRefs(sy))
				if (refs.indexOf(r) < 0) refs.push(r);
		return refs;
	}

	/** A pixels element's position set (`setPosition`, from generatePositionExpr), then past it to
	 *  where its shapes start, as the builder places it. With no position written the shapes' offset
	 *  stands as the create put it. */
	static function withPixelsShapes(posExpr:Null<Expr>, node:Node, fieldName:String):Null<Expr> {
		if (posExpr == null) return null;
		switch node.type {
			case PIXELS(_):
			default: return posExpr;
		}
		switch posExpr.expr {
			case ECall({expr: EField(_, "addAlignEntry", _)}, _): return posExpr;
			default:
		}
		final fieldRef = macro $p{["this", fieldName]};
		return macro {
			$posExpr;
			$fieldRef.x += $fieldRef.shapesX;
			$fieldRef.y += $fieldRef.shapesY;
		};
	}

	static function generatePixelsCreate(node:Node, fieldName:String, shapes:Array<PixelShapes>, pos:Position):CreateResult {
		final fieldRef = macro $p{["this", fieldName]};
		final createExprs:Array<Expr> = [];

		// Try to resolve all shapes at compile time for bounds calculation
		var allStatic = true;
		var staticShapes:Array<{type:String, x1:Float, y1:Float, x2:Float, y2:Float, w:Float, h:Float, color:Null<Int>, filled:Bool}> = [];

		for (s in shapes) {
			switch (s) {
				case LINE(line):
					final startXY = coordsToStaticXY(line.start, pos, node);
					final endXY = coordsToStaticXY(line.end, pos, node);
					final c = resolveRVStatic(line.color);
					if (startXY != null && endXY != null && c != null) {
						staticShapes.push({type: "line", x1: startXY.x, y1: startXY.y, x2: endXY.x, y2: endXY.y, w: 0, h: 0, color: colorOfStatic(c), filled: false});
					} else allStatic = false;
				case RECT(rect) | FILLED_RECT(rect):
					final startXY = coordsToStaticXY(rect.start, pos, node);
					final w = staticWholeNumber(rect.width);
					final h = staticWholeNumber(rect.height);
					final c = resolveRVStatic(rect.color);
					final filled = switch (s) { case FILLED_RECT(_): true; default: false; };
					if (startXY != null && w != null && h != null && c != null) {
						staticShapes.push({type: "rect", x1: startXY.x, y1: startXY.y, x2: 0, y2: 0, w: w, h: h, color: colorOfStatic(c), filled: filled});
					} else allStatic = false;
				case PIXEL(pixel):
					final xy = coordsToStaticXY(pixel.pos, pos, node);
					final c = resolveRVStatic(pixel.color);
					if (xy != null && c != null) {
						staticShapes.push({type: "pixel", x1: xy.x, y1: xy.y, x2: 0, y2: 0, w: 0, h: 0, color: colorOfStatic(c), filled: false});
					} else allStatic = false;
			}
		}

		if (allStatic && staticShapes.length > 0) {
			// Fully static: compute bounds and generate direct draw calls
			var minX:Int = 0x7FFFFFFF;
			var minY:Int = 0x7FFFFFFF;
			var maxX:Int = -0x80000000;
			var maxY:Int = -0x80000000;
			for (s in staticShapes) {
				switch (s.type) {
					case "line":
						final ix1 = Math.round(s.x1);
						final iy1 = Math.round(s.y1);
						final ix2 = Math.round(s.x2);
						final iy2 = Math.round(s.y2);
						if (ix1 < minX) minX = ix1; if (iy1 < minY) minY = iy1;
						if (ix2 < minX) minX = ix2; if (iy2 < minY) minY = iy2;
						if (ix1 > maxX) maxX = ix1; if (iy1 > maxY) maxY = iy1;
						if (ix2 > maxX) maxX = ix2; if (iy2 > maxY) maxY = iy2;
					case "rect":
						final ix = Math.round(s.x1);
						final iy = Math.round(s.y1);
						final iw = Math.round(s.w);
						final ih = Math.round(s.h);
						if (ix < minX) minX = ix; if (iy < minY) minY = iy;
						if (ix + iw + 1 > maxX) maxX = ix + iw + 1;
						if (iy + ih + 1 > maxY) maxY = iy + ih + 1;
					case "pixel":
						final ix = Math.round(s.x1);
						final iy = Math.round(s.y1);
						if (ix < minX) minX = ix; if (iy < minY) minY = iy;
						if (ix > maxX) maxX = ix; if (iy > maxY) maxY = iy;
					default:
				}
			}
			final width:Int = maxX - minX + 1;
			final height:Int = maxY - minY + 1;

			createExprs.push(macro {
				final _pl = new bh.base.PixelLine.PixelLines($v{width}, $v{height});
				$fieldRef = _pl;
			});

			for (s in staticShapes) {
				switch (s.type) {
					case "line":
						final ix1:Int = Math.round(s.x1) - minX;
						final iy1:Int = Math.round(s.y1) - minY;
						final ix2:Int = Math.round(s.x2) - minX;
						final iy2:Int = Math.round(s.y2) - minY;
						var c:Int = s.color;
						createExprs.push(macro {
							final _pl:bh.base.PixelLine.PixelLines = cast $fieldRef;
							_pl.line($v{ix1}, $v{iy1}, $v{ix2}, $v{iy2}, $v{c});
						});
					case "rect":
						final ix:Int = Math.round(s.x1) - minX;
						final iy:Int = Math.round(s.y1) - minY;
						final iw:Int = Math.round(s.w);
						final ih:Int = Math.round(s.h);
						var c:Int = s.color;
						if (s.filled) {
							createExprs.push(macro {
								final _pl:bh.base.PixelLine.PixelLines = cast $fieldRef;
								_pl.filledRect($v{ix}, $v{iy}, $v{iw}, $v{ih}, $v{c});
							});
						} else {
							createExprs.push(macro {
								final _pl:bh.base.PixelLine.PixelLines = cast $fieldRef;
								_pl.rect($v{ix}, $v{iy}, $v{iw}, $v{ih}, $v{c});
							});
						}
					case "pixel":
						final ix:Int = Math.round(s.x1) - minX;
						final iy:Int = Math.round(s.y1) - minY;
						var c:Int = s.color;
						createExprs.push(macro {
							final _pl:bh.base.PixelLine.PixelLines = cast $fieldRef;
							_pl.pixel($v{ix}, $v{iy}, $v{c});
						});
					default:
				}
			}

			// where the shapes start, scaled with the element; the position is added past it
			final shapesScale = pixelsShapesScale(node);
			final shapesScaleY = scaleYOf(node, macro _s);
			createExprs.push(macro {
				final _pl:bh.base.PixelLine.PixelLines = cast $fieldRef;
				_pl.updateBitmap();
				final _s:Float = $shapesScale;
				_pl.moveShapesTo($v{minX} * _s, $v{minY} * $shapesScaleY);
			});

			return {
				fieldType: macro :bh.base.PixelLine.PixelLines,
				createExprs: createExprs,
				isContainer: false,
				exprUpdates: [],
			};
		} else {
			// Param-dependent: emit a shared _redraw_<field> method that recomputes bounds and shape
			// draw calls into a fresh PixelLines, then either assigns it (first call / ctor) or mutates
			// the existing $fieldRef (later calls). Called from ctor once and on every setParameter()
			// whose param is referenced.
			//
			// build once — shared between ctor call and redraw method body
			final boundsExprs:Array<Expr> = [
				macro var _minX:Int = 0x7FFFFFFF
			];
			boundsExprs.push(macro var _minY:Int = 0x7FFFFFFF);
			boundsExprs.push(macro var _maxX:Int = -0x80000000);
			boundsExprs.push(macro var _maxY:Int = -0x80000000);

			var shapeIdx = 0;
			final shapeVarExprs:Array<Expr> = [];
			for (s in shapes) {
				final idx = shapeIdx++;
				switch (s) {
					case LINE(line):
						final start = coordsToXYExprs(line.start, pos, node);
						final end = coordsToXYExprs(line.end, pos, node);
						final cExpr = rvToExpr(line.color);
						final x1Var = "_sx" + idx;
						final y1Var = "_sy" + idx;
						final x2Var = "_ex" + idx;
						final y2Var = "_ey" + idx;
						final cVar = "_c" + idx;
						boundsExprs.push(macro var $x1Var:Int = Math.round(${start.x}));
						boundsExprs.push(macro var $y1Var:Int = Math.round(${start.y}));
						boundsExprs.push(macro var $x2Var:Int = Math.round(${end.x}));
						boundsExprs.push(macro var $y2Var:Int = Math.round(${end.y}));
						boundsExprs.push(macro var $cVar:Int = $cExpr);
						boundsExprs.push(macro if ($i{x1Var} < _minX) _minX = $i{x1Var});
						boundsExprs.push(macro if ($i{y1Var} < _minY) _minY = $i{y1Var});
						boundsExprs.push(macro if ($i{x2Var} < _minX) _minX = $i{x2Var});
						boundsExprs.push(macro if ($i{y2Var} < _minY) _minY = $i{y2Var});
						boundsExprs.push(macro if ($i{x1Var} > _maxX) _maxX = $i{x1Var});
						boundsExprs.push(macro if ($i{y1Var} > _maxY) _maxY = $i{y1Var});
						boundsExprs.push(macro if ($i{x2Var} > _maxX) _maxX = $i{x2Var});
						boundsExprs.push(macro if ($i{y2Var} > _maxY) _maxY = $i{y2Var});
						shapeVarExprs.push(macro _pl.line($i{x1Var} - _minX, $i{y1Var} - _minY, $i{x2Var} - _minX, $i{y2Var} - _minY, $i{cVar}));
					case RECT(rect) | FILLED_RECT(rect):
						final start = coordsToXYExprs(rect.start, pos, node);
						// A rect's size is a whole number, truncated as the builder's resolveAsInteger (CG-30)
						final wExpr = rvToExprInt(rect.width);
						final hExpr = rvToExprInt(rect.height);
						final cExpr = rvToExpr(rect.color);
						final filled = switch (s) { case FILLED_RECT(_): true; default: false; };
						final xVar = "_rx" + idx;
						final yVar = "_ry" + idx;
						final wVar = "_rw" + idx;
						final hVar = "_rh" + idx;
						final cVar = "_c" + idx;
						boundsExprs.push(macro var $xVar:Int = Math.round(${start.x}));
						boundsExprs.push(macro var $yVar:Int = Math.round(${start.y}));
						boundsExprs.push(macro var $wVar:Int = $wExpr);
						boundsExprs.push(macro var $hVar:Int = $hExpr);
						boundsExprs.push(macro var $cVar:Int = $cExpr);
						boundsExprs.push(macro if ($i{xVar} < _minX) _minX = $i{xVar});
						boundsExprs.push(macro if ($i{yVar} < _minY) _minY = $i{yVar});
						boundsExprs.push(macro if ($i{xVar} + $i{wVar} + 1 > _maxX) _maxX = $i{xVar} + $i{wVar} + 1);
						boundsExprs.push(macro if ($i{yVar} + $i{hVar} + 1 > _maxY) _maxY = $i{yVar} + $i{hVar} + 1);
						if (filled)
							shapeVarExprs.push(macro _pl.filledRect($i{xVar} - _minX, $i{yVar} - _minY, $i{wVar}, $i{hVar}, $i{cVar}));
						else
							shapeVarExprs.push(macro _pl.rect($i{xVar} - _minX, $i{yVar} - _minY, $i{wVar}, $i{hVar}, $i{cVar}));
					case PIXEL(pixel):
						final xy = coordsToXYExprs(pixel.pos, pos, node);
						final cExpr = rvToExpr(pixel.color);
						final xVar = "_px" + idx;
						final yVar = "_py" + idx;
						final cVar = "_c" + idx;
						boundsExprs.push(macro var $xVar:Int = Math.round(${xy.x}));
						boundsExprs.push(macro var $yVar:Int = Math.round(${xy.y}));
						boundsExprs.push(macro var $cVar:Int = $cExpr);
						boundsExprs.push(macro if ($i{xVar} < _minX) _minX = $i{xVar});
						boundsExprs.push(macro if ($i{yVar} < _minY) _minY = $i{yVar});
						boundsExprs.push(macro if ($i{xVar} > _maxX) _maxX = $i{xVar});
						boundsExprs.push(macro if ($i{yVar} > _maxY) _maxY = $i{yVar});
						shapeVarExprs.push(macro _pl.pixel($i{xVar} - _minX, $i{yVar} - _minY, $i{cVar}));
				}
			}

			// Shared draw block: declares bounds, allocates a fresh _pl, draws into it, updates bitmap.
			// After this block, `_pl`, `_minX`, `_minY` are in scope; the caller then either assigns
			// _pl to the field (ctor) or mutates the existing field (redraw).
			final drawBlock:Array<Expr> = boundsExprs.copy();
			drawBlock.push(macro var _pl = new bh.base.PixelLine.PixelLines(_maxX - _minX + 1, _maxY - _minY + 1));
			for (e in shapeVarExprs) drawBlock.push(e);
			drawBlock.push(macro _pl.updateBitmap());

			// Redraw body — emitted as private method so setParameter() can re-fire.
			// Mirrors builder behaviour (MultiAnimBuilder trackExpression for PIXELS): copies fresh
			// tile/data/size into the existing PixelLines so the scene-graph attachment is preserved.
			final redrawName = "_redraw_" + fieldName;
			final redrawBody:Array<Expr> = drawBlock.copy();
			// where the shapes start, scaled with the element; a redraw moves by its change, keeping
			// the element's position (and a repeat's offset)
			final shapesScale = pixelsShapesScale(node);
			final shapesScaleY = scaleYOf(node, macro _s);
			redrawBody.push(macro {
				$fieldRef.tile = _pl.tile;
				$fieldRef.data = _pl.data;
				$fieldRef.width = _pl.tile.width;
				$fieldRef.height = _pl.tile.height;
				final _s:Float = $shapesScale;
				$fieldRef.moveShapesTo(_minX * _s, _minY * $shapesScaleY);
			});

			// Ctor body — same draw block, then assigns the fresh _pl to $fieldRef (first-time init).
			final ctorBlock:Array<Expr> = drawBlock.copy();
			ctorBlock.push(macro $fieldRef = _pl);
			ctorBlock.push(macro {
				final _s:Float = $shapesScale;
				_pl.moveShapesTo(_minX * _s, _minY * _s);
			});
			createExprs.push(macro $b{ctorBlock});

			// Collect all param refs across every shape for exprUpdate dependencies.
			final allRefs:Array<String> = [];
			collectPixelShapesParamRefs(shapes, allRefs);

			final extraFieldsLocal:Array<Field> = [
				makeMethod(redrawName, redrawBody, [], macro :Void, [APrivate], pos),
			];
			final exprUpdatesLocal:Array<{fieldName:String, updateExpr:Expr, paramRefs:Array<String>}> = [];
			if (allRefs.length > 0) {
				exprUpdatesLocal.push({
					fieldName: fieldName,
					updateExpr: macro $i{redrawName}(),
					paramRefs: allRefs,
				});
			}

			return {
				fieldType: macro :bh.base.PixelLine.PixelLines,
				createExprs: createExprs,
				isContainer: false,
				exprUpdates: exprUpdatesLocal,
				extraFields: extraFieldsLocal,
			};
		}
	}

	// ==================== Particles ====================

	/** Ordinal of a PARTICLES parse node within the current programmable — mirrors
	 *  ProgrammableBuilder.findAllParticlesChildren's walk so the macro-baked index
	 *  and the runtime lookup agree. Falls back to the legacy per-field counter when
	 *  the node cannot be located (should not happen). */
	static function particlesNodeOrdinal(target:Node):Int {
		final progNode = allParsedNodes != null ? allParsedNodes.get(currentProgrammableName) : null;
		if (progNode != null) {
			final all:Array<Node> = [];
			collectParticlesNodes(progNode, all);
			for (i in 0...all.length)
				if (all[i] == target)
					return i;
		}
		return particlesCounter++;
	}

	static function collectParticlesNodes(node:Node, result:Array<Node>):Void {
		if (node.children == null)
			return;
		for (child in node.children) {
			switch child.type {
				case PARTICLES(_): result.push(child);
				default: collectParticlesNodes(child, result);
			}
		}
	}

	static function generateParticlesCreate(node:Node, fieldName:String, particlesDef:ParticlesDef, pos:Position):CreateResult {
		final fieldRef = macro $p{["this", fieldName]};
		final nameExpr:Expr = macro $v{currentProgrammableName};
		// Key by the PARSE NODE's ordinal (same DFS walk as the runtime's
		// findAllParticlesChildren), not by generated-field position: a static unroll
		// emits several fields for ONE parse node, so the per-field counter
		// over-counted and buildParticles threw out-of-range. (uniqueNodeName is NOT
		// usable here — for PARTICLES it embeds the def's map Std.string, which is
		// not stable across the macro subprocess / runtime parses.)
		final indexExpr:Expr = macro $v{particlesNodeOrdinal(node)};
		// Pass the instance's parameters so `$param` references inside the particles
		// block resolve against the instance values, not an empty/default scope.
		final mapExprs:Array<Expr> = [macro final _pt_pp = new Map<String, Dynamic>()];
		for (pn in paramNames)
			mapExprs.push(macro _pt_pp.set($v{pn}, $p{["this", "_" + pn]}));
		// The loop variables of the statically unrolled repeats this copy sits in
		for (loopVar => loopValue in loopVarSubstitutions)
			mapExprs.push(macro _pt_pp.set($v{loopVar}, $v{loopValue}));
		mapExprs.push(macro $fieldRef = this._pb.buildParticles($nameExpr, $indexExpr, _pt_pp));
		final createExprs:Array<Expr> = [{expr: EBlock(mapExprs), pos: pos}];

		return {
			fieldType: macro :bh.base.Particles,
			createExprs: createExprs,
			isContainer: false,
			exprUpdates: [],
		};
	}

	// ==================== State Anim ====================

	static function generateStateAnimCreate(node:Node, fieldName:String, filename:ReferenceableValue, initialState:ReferenceableValue,
			selectorReferences:Map<String, ReferenceableValue>, seek:Null<StateAnimSeek>, pos:Position):CreateResult {
		final fieldRef = macro $p{["this", fieldName]};
		// The file is a string as any other; one built from parameters is frozen at create (as the
		// builder's): changing such a parameter throws untracked_param
		final filenameExpr:Expr = switch filename {
			case RVString(s): macro $v{s};
			default: macro Std.string(${rvToExpr(filename, true)});
		};
		recordUntrackedParams(collectParamRefs(filename), "stateanim file");
		// As strings: an enum parameter is its value's name, as in the builder (not its index)
		final initialStateExpr = rvToExpr(initialState, true);

		// Build selector map: new Map(), then .set() for each entry
		final mapBuildExprs:Array<Expr> = [macro final _selMap = new Map<String, String>()];
		for (k => v in selectorReferences) {
			final keyExpr:Expr = macro $v{k};
			final valExpr = rvToExpr(v, true);
			mapBuildExprs.push(macro _selMap.set($keyExpr, Std.string($valExpr)));
		}
		// `hide => [...]`: the names and their line, checked against the .anim when it is made; the
		// error names this .manim too (the builder's names the node)
		final hiddenExpr = hiddenLayersExpr(node);
		final whereExpr = hiddenWhereExpr(node);
		mapBuildExprs.push(macro $fieldRef = this._pb.buildStateAnim($filenameExpr, _selMap, Std.string($initialStateExpr), $hiddenExpr, $whereExpr));

		// `frame:` / `progress:`: held there, off its own clock (builder: MultiAnimBuilder.seekStateAnim),
		// and held again after a replay or a state change
		final seekExpr:Expr = switch seek {
			case null: macro {};
			case SAFrame(v): macro (cast $fieldRef : bh.stateanim.AnimationSM).seekFrame(${rvToExprInt(v)});
			case SAProgress(v): macro (cast $fieldRef : bh.stateanim.AnimationSM).seekProgress(${rvToExpr(v)});
		};
		if (seek != null)
			mapBuildExprs.push(macro {
				(cast $fieldRef : bh.stateanim.AnimationSM).externallyDriven = true;
				$seekExpr;
			});

		// initialState replays; a selector changes that state in place (AnimationSM.setState); the
		// filename stays frozen (would require full rebuild).
		// Mirrors builder STATEANIM handling in MultiAnimBuilder.trackIncrementalExpressions.
		final updatesSA:Array<{fieldName:String, updateExpr:Expr, paramRefs:Array<String>}> = [];
		final initRefs = collectParamRefs(initialState);
		if (initRefs.length > 0) {
			updatesSA.push({
				fieldName: fieldName,
				updateExpr: macro {
					(cast $fieldRef : bh.stateanim.AnimationSM).play(Std.string($initialStateExpr));
					$seekExpr;
				},
				paramRefs: initRefs,
			});
		}
		for (k => v in selectorReferences) {
			final selRefs = collectParamRefs(v);
			if (selRefs.length == 0)
				continue;
			final keyExpr:Expr = macro $v{k};
			final valExpr = rvToExpr(v, true);
			updatesSA.push({
				fieldName: fieldName,
				updateExpr: macro {
					(cast $fieldRef : bh.stateanim.AnimationSM).setState($keyExpr, Std.string($valExpr));
					$seekExpr;
				},
				paramRefs: selRefs,
			});
		}
		if (seek != null) {
			final seekRefs = collectParamRefs(StateAnimSeekTools.value(seek));
			if (seekRefs.length > 0)
				updatesSA.push({
					fieldName: fieldName,
					updateExpr: seekExpr,
					paramRefs: seekRefs,
				});
		}

		return {
			fieldType: macro :h2d.Object,
			createExprs: [macro $b{mapBuildExprs}],
			isContainer: false,
			exprUpdates: updatesSA,
		};
	}

	// ==================== Integration points (`ext`) ====================

	/** The name of an `ext` as written (`#hero`, `#hero[$i]`), or null. */
	static function extNameOf(node:Node):Null<String> {
		return switch node.updatableName {
			case UNTObject(n) | UNTUpdatable(n): n;
			case UNTIndexed(n, _) | UNTIndexed2D(n, _, _): n;
		};
	}

	/** Every named `ext` under `nodes`, wherever it is (a `@switch` arm's and a runtime repeat's, which the builder
	 *  builds at run time, too): its handle's type (extNames); and for it and every named stateanim the params that
	 *  decide what is read of it (extFeeds: an ext's settled outputs and points, a stateanim's extra points) — those
	 *  of its own values and its place, of the `@()` arms it and the elements around it sit in, and every param of
	 *  a `@switch` or a repeat it is built in; those of an element it reads itself (it stands on that one's point).
	 *  As the builder works them out (MultiAnimBuilder.collectExtFeeds); more than strictly needed is harmless. */
	static function collectExtFeeds(nodes:Array<Node>, around:Array<String>):Void {
		final here = around.copy();
		for (node in nodes)
			collectSubtreeConditionalRefs(node, here);
		for (node in nodes)
			switch node.type {
				case EXTENSION(_, _, _) | STATEANIM(_, _, _, _) | STATEANIM_CONSTRUCT(_, _, _):
					final name = extNameOf(node);
					if (name == null || name == "")
						continue;
					var feeds = extFeeds.get(name);
					if (feeds == null) {
						feeds = [];
						extFeeds.set(name, feeds);
					}
					for (r in here)
						if (!feeds.contains(r)) feeds.push(r);
					// its own values and its place: what reads a point of it follows it where it stands
					collectArmParamRefs([node], feeds);
					switch node.type {
						case EXTENSION(pointName, _, _):
							final info = bh.multianim.ExtCatalog.find(pointName);
							if (extNames.get(name) == null)
								extNames.set(name, info == null ? null : info.handle);
							extPoints.set(name, pointName);
							if (node.updatableName.match(UNTIndexed(_, _) | UNTIndexed2D(_, _, _)))
								extIndexed.set(name, true);
						default:
					}
				case SWITCH(paramName, arms):
					final unit = here.copy();
					if (paramDefs.exists(paramName) && !unit.contains(paramName)) unit.push(paramName);
					for (arm in arms) {
						if (arm.pattern != null)
							collectConditionValueRefs(arm.pattern, unit);
						collectArmParamRefs(arm.children, unit);
					}
					for (arm in arms)
						collectExtFeeds(arm.children, unit);
				case REPEAT(_, _) | REPEAT2D(_, _, _, _):
					if (node.children != null) {
						final unit = here.copy();
						collectArmParamRefs([node], unit);
						collectExtFeeds(node.children, unit);
					}
				default:
					if (node.children != null)
						collectExtFeeds(node.children, here);
			}
	}

	/** When the element in `fieldName` is drawn: its own `@()` condition and those of every element it is in; null
	 *  when it sits under none. */
	static function drawnConditionOf(fieldName:String):Null<Expr> {
		var cond:Null<Expr> = null;
		var f:Null<String> = fieldName;
		while (f != null) {
			final name = f;
			final entry = Lambda.find(visibilityEntries, e -> e.fieldName == name);
			if (entry != null) {
				final own = entry.condition;
				cond = cond == null ? own : macro ($own) && ($cond);
			}
			f = fieldParents.get(name);
		}
		return cond;
	}

	/** The params that decide what is read of the ext or stateanim named `name` (none when it is neither), added
	 *  to `refs`. */
	static function addExtFeeds(name:String, refs:Array<String>):Void {
		final feeds = extFeeds.get(name);
		if (feeds != null)
			for (f in feeds)
				if (!refs.contains(f))
					refs.push(f);
	}

	/** The host of the ext named `elementName`: of several `@()` arms the one whose condition holds, with those of
	 *  every element it is in (before the visibility pass every arm's element is still in place), as
	 *  extraPointOfExpr picks. One the builder builds at run time (a `@switch` arm's, a runtime repeat's) is found
	 *  among what is built now, with the generated ones of its name (extHostBody). */
	static function extHostExpr(elementName:String, pos:Position):Expr {
		if (!extNames.exists(elementName)) {
			Context.error('ProgrammableCodeGen: $$$elementName is no ext of this programmable', pos);
			return macro null;
		}
		// A method of the instance, written once every element is known (extHostBody): a later @switch may hold
		// another site of the name
		lateExtUsed = true;
		return macro $p{["this", extHostMethod(elementName)]}();
	}

	static function extHostMethod(name:String):String
		return "_extHost_" + identPart(name);

	/** Every named `ext` under `nodes` is built by the builder at run time (a `@switch`'s arms, a runtime repeat's
	 *  body): extLate. */
	static function noteLateExts(nodes:Array<Node>):Void {
		for (node in nodes) {
			switch node.type {
				case EXTENSION(_, _, _):
					final name = extNameOf(node);
					if (name != null && name != "")
						extLate.set(name, true);
				case SWITCH(_, arms):
					for (arm in arms)
						noteLateExts(arm.children);
				default:
			}
			if (node.children != null)
				noteLateExts(node.children);
		}
	}

	/** Whether `e` reads an ext some site of which is built at run time (its extHostExpr call). */
	static function readsLateExt(e:Expr):Bool {
		var text:Null<String> = null;
		// (or the extra point of a stateanim in an arm: extraPointOfExpr)
		if (extraPointLateUsed) {
			text = haxe.macro.ExprTools.toString(e);
			if (text.indexOf("extraPointOfDrawn(") >= 0)
				return true;
		}
		for (name in extNames.keys()) {
			// (one with no element generated here is read from what is built now, too)
			if (!extLate.exists(name) && extStatic.exists(name))
				continue;
			if (text == null)
				text = haxe.macro.ExprTools.toString(e);
			if (text.indexOf(extHostMethod(name) + "(") >= 0)
				return true;
		}
		return false;
	}

	/** extHostExpr's method body. A name whose elements are all generated here: the one whose arm's condition
	 *  holds. One with a site built at run time: of the generated ones and what the sinks hold, the one drawn. */
	static function extHostBody(elementName:String, elementFields:Null<Array<String>>, extSinks:Array<String>, pos:Position):Expr {
		if (extLate.exists(elementName) || elementFields == null || elementFields.length == 0) {
			final gather:Array<Expr> = [macro final _objs:Array<h2d.Object> = []];
			if (elementFields != null)
				for (f in elementFields)
					gather.push(macro if ($p{["this", f]} != null) _objs.push(cast $p{["this", f]}));
			for (sf in extSinks)
				gather.push(macro for (_o in $p{["this", sf]}.namedObjects($v{elementName})) _objs.push(_o));
			gather.push(macro bh.multianim.Extensions.hostOf(_objs, this));
			return {expr: EBlock(gather), pos: pos};
		}
		final fields:Array<Expr> = [for (f in elementFields) macro (cast $p{["this", f]} : h2d.Object)];
		if (elementFields.length < 2)
			return macro bh.multianim.Extensions.hostOf([$a{fields}]);
		var chosen:Expr = macro null;
		var i = elementFields.length - 1;
		while (i >= 0) {
			final cond = drawnConditionOf(elementFields[i]);
			final fieldExpr = fields[i];
			chosen = cond != null ? macro($cond ? $fieldExpr : $chosen) : fieldExpr;
			i--;
		}
		return macro {
			final _drawn:Null<h2d.Object> = $chosen;
			bh.multianim.Extensions.hostOf(_drawn != null ? [_drawn] : [$a{fields}]);
		};
	}

	/** `$name.point(p)`: where the ext draws it, an error when it has none (builder: resolveExtPoint). */
	static function extPointExpr(elementName:String, pointName:String, pos:Position):Expr {
		final hostExpr = extHostExpr(elementName, pos);
		final message = '$$$elementName.point("$pointName"): the ext has no point "$pointName"';
		return macro {
			final _ep = bh.multianim.Extensions.pointWhereDrawn($hostExpr, $v{pointName});
			if (_ep == null) throw bh.multianim.BuilderError.of($v{message}, "ext_output");
			_ep;
		};
	}

	/** A written argument's value as its input's type takes it (builder: MultiAnimBuilder.extValueOf); converted and
	 *  checked at run time by `Extensions.typedInput`. */
	static function extValueExpr(def:bh.multianim.ShaderCatalog.ShaderParamInfo, arg:ExtArg):Expr {
		return switch def.type {
			case CFFloat: macro ((${rvToExpr(arg.value)} : Float) : Dynamic);
			case CFInt: macro ((${rvToExprInt(arg.value)} : Int) : Dynamic);
			case CFColor: macro ((${extColorExpr(arg.value)} : Int) : Dynamic);
			case CFBool | CFWord | CFString | CFPalette: macro (Std.string(${rvToExpr(arg.value, true)}) : Dynamic);
			case CFList:
				switch arg.value {
					case RVArray(items):
						final itemExprs = [for (i in items) macro Std.string(${rvToExpr(i, true)})];
						macro ([$a{itemExprs}] : Dynamic);
					default: macro (Std.string(${rvToExpr(arg.value, true)}) : Dynamic);
				}
			case CFMap:
				final sets:Array<Expr> = [macro final _m = new Map<String, String>()];
				final keys = arg.keys;
				switch arg.value {
					case RVArray(items) if (keys != null):
						for (i in 0...items.length)
							sets.push(macro _m.set(Std.string(${rvToExpr(keys[i], true)}), Std.string(${rvToExpr(items[i], true)})));
					case RVArray([]):
					default:
						// a word, a text or a list of names: not taken as an empty map (builder: extValueOf)
						Context.error('ext input "' + def.name + '" is a list of pairs ([a => b])', Context.currentPos());
				}
				sets.push(macro (_m : Dynamic));
				macro $b{sets};
		};
	}

	/** A colour as written: a name (`red`) or `#RRGGBB` text is its value here, as the builder's
	 *  resolveAsColorInteger reads it; anything else is worked out as a number. */
	static function extColorExpr(rv:ReferenceableValue):Expr {
		return switch rv {
			case RVString(s):
				final c = MacroManimParser.tryStringToColor(s);
				if (c != null) {
					final n:Int = c;
					macro $v{n};
				} else rvToExprInt(rv);
			case RVParenthesis(e): extColorExpr(e);
			case RVTernary(cond, ifTrue, ifFalse):
				macro(${rvToExpr(cond)} != 0 ? ${extColorExpr(ifTrue)} : ${extColorExpr(ifFalse)});
			default: rvToExpr(rv);
		};
	}

	/** `ext name(…)`: `Extensions.create` with the written arguments, each of its input's type, as the builder makes
	 *  it (MultiAnimBuilder.buildExtension); an input bound to a param written in place when it changes
	 *  (`ExtHost.write`: only when its value does), a file input fixed. The point's description must be known here:
	 *  its library describes it at compile time (a `--macro` in its extraParams.hxml). */
	static function generateExtensionCreate(node:Node, fieldName:String, pointName:String, args:Array<ExtArg>, line:Int, pos:Position):CreateResult {
		final fieldRef = macro $p{["this", fieldName]};
		final ctxField = fieldName + "_extCtx";
		final ctxRef = macro $p{["this", ctxField]};
		final info = bh.multianim.ExtCatalog.find(pointName);
		if (info == null) {
			Context.error('ext $pointName: no integration point "$pointName" is described at compile time. The library that draws it describes it '
				+ '(a --macro in its extraParams.hxml): add the library. Described: ' + bh.multianim.ExtCatalog.names().join(", "), pos);
			return null;
		}
		var boxExpr:Expr = macro null;
		final inputs:Array<{def:bh.multianim.ShaderCatalog.ShaderParamInfo, arg:ExtArg}> = [];
		// matched as the parser and the builder match them (ExtCatalog.inputsOfArgs)
		final defs = bh.multianim.ExtCatalog.inputsOfArgs(info, [for (a in args) a.name], (_, what) -> Context.error('ext $pointName $what', pos));
		for (n in 0...args.length) {
			final a = args[n];
			if (a.name == "size") {
				switch a.value {
					case RVArray([w, h]):
						boxExpr = macro {x: 0., y: 0., width: (${rvToExpr(w)} : Float), height: (${rvToExpr(h)} : Float)};
						recordUntrackedParams(collectParamRefs(a.value), 'ext $pointName size');
					default:
				}
				continue;
			}
			final def = defs[n];
			if (def != null)
				inputs.push({def: def, arg: a});
		}
		final sets:Array<Expr> = [];
		final updates:Array<{fieldName:String, updateExpr:Expr, paramRefs:Array<String>}> = [];
		for (i in inputs) {
			final inputName = i.def.name;
			final valueExpr = extValueExpr(i.def, i.arg);
			sets.push(macro _extArgs.set($v{inputName}, bh.multianim.Extensions.typedInput($v{pointName}, $v{inputName}, $valueExpr, $ctxRef)));
			final refs = collectParamRefs(i.arg.value);
			final keys = i.arg.keys;
			if (keys != null)
				for (k in keys)
					for (r in collectParamRefs(k))
						if (!refs.contains(r))
							refs.push(r);
			if (refs.length == 0)
				continue;
			if (bh.multianim.ExtCatalog.isFile(info, inputName)) {
				recordUntrackedParams(refs, 'ext $pointName file "$inputName"');
				continue;
			}
			updates.push({
				fieldName: fieldName,
				updateExpr: macro (cast $fieldRef : bh.multianim.Extensions.ExtHost).write($v{inputName}, $valueExpr, $ctxRef),
				paramRefs: refs,
			});
		}
		// What reads its settled outputs follows the params worked out before anything was generated (collectExtFeeds)
		final name = extNameOf(node);
		if (name != null && name != "")
			extStatic.set(name, true);
		final createExprs:Array<Expr> = [
			macro $ctxRef = new bh.multianim.Extensions.ExtContext(this._pb.resourceLoader, $v{pointName}, $v{currentManimPath}, $v{line}),
			macro {
				final _extArgs = new Map<String, Dynamic>();
				if (bh.multianim.Extensions.isInstalled($v{pointName})) {
					$b{sets};
				}
				$fieldRef = bh.multianim.Extensions.create($v{pointName}, _extArgs, $ctxRef, $boxExpr);
			},
		];
		final ctxFieldDef:Field = {
			name: ctxField,
			kind: FVar(macro :bh.multianim.Extensions.ExtContext, null),
			access: [APrivate],
			pos: pos,
		};
		return {
			fieldType: macro :h2d.Object,
			createExprs: createExprs,
			isContainer: false,
			exprUpdates: updates,
			extraFields: [ctxFieldDef],
		};
	}

	// ==================== State Anim Construct ====================

	static function generateStateAnimConstructCreate(node:Node, fieldName:String, initialState:ReferenceableValue,
			construct:Map<String, StateAnimConstruct>, externallyDriven:Bool, pos:Position):CreateResult {
		final fieldRef = macro $p{["this", fieldName]};
		// As strings: an enum parameter is its value's name, as in the builder (not its index), in the
		// initial state and in a tile name built from parameters ('body_${dir}_human')
		final initialStateExpr = rvToExpr(initialState, true);

		// Build construct data array expression
		final constructExprs:Array<Expr> = [];
		for (key => value in construct) {
			switch value {
				case IndexedSheet(sheet, animName, fps, loop, center):
					final keyExpr:Expr = macro $v{key};
					final sheetExpr:Expr = macro $v{sheet};
					final animNameExpr = rvToExpr(animName, true);
					final fpsExpr = rvToExpr(fps);
					final loopExpr:Expr = macro $v{loop};
					final centerExpr:Expr = macro $v{center};
					constructExprs.push(macro {
						key: $keyExpr,
						sheet: $sheetExpr,
						animName: Std.string($animNameExpr),
						fps: $fpsExpr,
						loop: $loopExpr,
						center: $centerExpr,
					});
			}
		}

		final constructArrayExpr:Expr = macro $a{constructExprs};
		final externallyDrivenExpr:Expr = macro $v{externallyDriven};
		final createExprs:Array<Expr> = [
			macro $fieldRef = this._pb.buildStateAnimConstruct(Std.string($initialStateExpr), $constructArrayExpr, $externallyDrivenExpr),
		];

		// Track initialState only — parallels generateStateAnimCreate.
		final updatesSC:Array<{fieldName:String, updateExpr:Expr, paramRefs:Array<String>}> = [];
		final initRefsSC = collectParamRefs(initialState);
		if (initRefsSC.length > 0) {
			updatesSC.push({
				fieldName: fieldName,
				updateExpr: macro (cast $fieldRef : bh.stateanim.AnimationSM).play(Std.string($initialStateExpr)),
				paramRefs: initRefsSC,
			});
		}
		for (key => value in construct) {
			switch value {
				case IndexedSheet(_, animName, fps, _, _):
					recordUntrackedParams(collectParamRefs(animName), 'stateanim_construct animName "$key"');
					recordUntrackedParams(collectParamRefs(fps), 'stateanim_construct fps "$key"');
			}
		}

		return {
			fieldType: macro :h2d.Object,
			createExprs: createExprs,
			isContainer: false,
			exprUpdates: updatesSC,
		};
	}

	// ==================== TileGroup ====================

	/** Macro-time mirror of `MultiAnimBuilder.validateTileGroupSubtree`. tileGroup bakes
	 *  descendants once and is never re-entered by the incremental-update path, so a
	 *  conditional whose predicate names a programmable parameter (or @final, or anything
	 *  other than an enclosing repeatable loop var) would silently freeze on first build.
	 *  The runtime builder already rejects this configuration with BuilderError
	 *  code="tilegroup_conditional"; without this check, `@:manim` compiled clean and only
	 *  surfaced the error on first `create()`. Raising at macro time makes the failure
	 *  match `buildFromResource`'s feedback latency. */
	static function validateTileGroupSubtreeMacro(node:Node, loopVarScope:Array<String>, pos:Position):Void {
		inline function requireLoopVar(paramName:String, source:String):Void {
			if (loopVarScope.indexOf(paramName) < 0) {
				Context.fatalError('$source inside tileGroup references "$paramName"; tileGroup descendants are baked at build time and never re-evaluated. Only repeatable/repeatable2d loop variables (which iterate at build time) are safe as conditional keys here — move the conditional outside the tileGroup, or key it on a loop variable. [tilegroup_conditional, programmable="$currentProgrammableName"]', pos);
			}
		}

		switch node.conditionals {
			case Conditional(conds, _):
				for (name => _ in conds) requireLoopVar(name, '@($name => ...)');
			case ConditionalElse(extraConds) if (extraConds != null):
				for (name => _ in extraConds) requireLoopVar(name, '@else($name => ...)');
			case ConditionalElse(_) | ConditionalDefault | NoConditional:
		}

		switch node.type {
			case SWITCH(paramName, arms):
				requireLoopVar(paramName, '@switch($paramName)');
				for (arm in arms)
					for (child in arm.children)
						validateTileGroupSubtreeMacro(child, loopVarScope, pos);
			case REPEAT(varName, _):
				final innerScope = loopVarScope.concat([varName]);
				for (child in node.children) validateTileGroupSubtreeMacro(child, innerScope, pos);
			case REPEAT2D(varNameX, varNameY, _, _):
				final innerScope = loopVarScope.concat([varNameX, varNameY]);
				for (child in node.children) validateTileGroupSubtreeMacro(child, innerScope, pos);
			default:
				for (child in node.children) validateTileGroupSubtreeMacro(child, loopVarScope, pos);
		}
	}

	/** `tilemap(name)`: the builder draws the map at run time, as it does autotiles. */
	static function generateTilemapCreate(fieldName:String, extRef:Null<String>, mapName:String):CreateResult {
		final fieldRef = macro $p{["this", fieldName]};
		return {
			fieldType: macro :bh.base.TileMap,
			createExprs: [macro $fieldRef = this._pb.buildTilemap($v{mapName}, $v{extRef})],
			isContainer: false,
			exprUpdates: [],
		};
	}

	/** `tilemap(fill(…))`: the builder makes the map at run time, and makes it again when a param its
	 *  terrain or size uses changes (loop variables of an unrolled repeat are constants here).
	 *  Builder parity: MultiAnimBuilder.trackTilemapFill. */
	static function generateTilemapFillCreate(fieldName:String, extRef:Null<String>, tileset:String, terrain:ReferenceableValue,
			cols:ReferenceableValue, rows:ReferenceableValue):CreateResult {
		final fieldRef = macro $p{["this", fieldName]};
		final terrainExpr = rvToExpr(terrain, true);
		final colsExpr = rvToExprInt(cols);
		final rowsExpr = rvToExprInt(rows);
		final refs:Array<String> = [];
		for (rv in [terrain, cols, rows])
			for (r in collectParamRefs(rv))
				if (refs.indexOf(r) < 0) refs.push(r);
		return {
			fieldType: macro :bh.base.TileMap,
			createExprs: [macro $fieldRef = this._pb.buildTilemapFill($v{tileset}, $terrainExpr, $colsExpr, $rowsExpr, $v{extRef})],
			isContainer: false,
			exprUpdates: refs.length == 0 ? [] : [
				{
					fieldName: fieldName,
					updateExpr: macro this._pb.refillTilemap($fieldRef, $terrainExpr, $colsExpr, $rowsExpr),
					paramRefs: refs,
				}
			],
		};
	}

	/** Whether a `view3d(…)` is written anywhere under the node, an arm built at run time included. */
	static function subtreeHasView3D(node:Node):Bool {
		switch node.type {
			case VIEW3D(_): return true;
			case SWITCH(_, arms):
				for (arm in arms)
					for (c in arm.children)
						if (subtreeHasView3D(c)) return true;
			default:
		}
		for (c in node.children)
			if (subtreeHasView3D(c)) return true;
		return false;
	}

	/** `view3d(…)`: a `bh.ui.View3D` made by the runtime builder and, when a value uses a parameter, set in
	 *  place when one changes. Builder parity: MultiAnimBuilder.trackView3D. */
	static function generateView3DCreate(fieldName:String, def:View3DDef):CreateResult {
		final fieldRef = macro $p{["this", fieldName]};
		final sceneExpr = rvToExpr(def.scene, true);
		final widthExpr = rvToExprInt(def.width);
		final heightExpr = rvToExprInt(def.height);
		final speed = def.speed;
		final clear = def.clear;
		final fileExpr:Expr = def.externalReference != null ? macro $v{def.externalReference} : macro null;
		final speedExpr:Expr = speed != null ? rvToExpr(speed) : macro 1.0;
		final clearExpr:Expr = clear != null ? settingBoolExpr(clear) : macro true;
		final refs:Array<String> = [];
		for (rv in [def.scene, def.width, def.height, speed, clear])
			if (rv != null)
				for (r in collectParamRefs(rv))
					if (refs.indexOf(r) < 0) refs.push(r);
		view3DFields.push(fieldName);
		return {
			fieldType: macro :bh.ui.View3D,
			createExprs: [
				macro $fieldRef = this._pb.buildView3D($sceneExpr, $widthExpr, $heightExpr, $fileExpr, $speedExpr, $clearExpr),
				// the `interactive` lines of what it shows are this instance's (getInteractives walks to them)
				macro $fieldRef.onInteractivesChanged = this._fireRebuildListeners,
			],
			isContainer: false,
			exprUpdates: refs.length == 0 ? [] : [
				{
					fieldName: fieldName,
					updateExpr: macro this._pb.setView3D($fieldRef, $sceneExpr, $widthExpr, $heightExpr, $fileExpr, $speedExpr, $clearExpr),
					paramRefs: refs,
				}
			],
		};
	}

	/** Whether a `model3d(…)` is written anywhere under the node, an arm built at run time included. */
	static function subtreeHasModel3D(node:Node):Bool {
		switch node.type {
			case MODEL3D(_): return true;
			case SWITCH(_, arms):
				for (arm in arms)
					for (c in arm.children)
						if (subtreeHasModel3D(c)) return true;
			default:
		}
		for (c in node.children)
			if (subtreeHasModel3D(c)) return true;
		return false;
	}

	/** `model3d(…)`: a `bh.ui.ModelView3D` made by the runtime builder from plain values and, when a value uses a
	 *  parameter, set in place when one changes. Builder parity: MultiAnimBuilder.trackModel3D. */
	static function generateModel3DCreate(fieldName:String, def:Model3DDef):CreateResult {
		final fieldRef = macro $p{["this", fieldName]};
		final shownExpr:Expr = switch def.what {
			case A3Model(file, _):
				final fileExpr = rvToExpr(file, true);
				macro {kind: "model", name: $fileExpr};
			case A3Thing(name, args):
				final names = [for (k in args.keys()) k];
				names.sort(Reflect.compare);
				final pairs:Array<Expr> = [];
				for (k in names) {
					final valueExpr = rvToExpr(args.get(k));
					pairs.push(macro $v{k} => ($valueExpr : Dynamic));
				}
				final argsExpr:Expr = pairs.length == 0 ? macro new Map<String, Dynamic>() : macro ($a{pairs} : Map<String, Dynamic>);
				final ext = def.externalReference;
				final extExpr:Expr = ext != null ? macro $v{ext} : macro (null : Null<String>);
				macro {kind: "thing", name: $v{name}, args: $argsExpr, externalRef: $extExpr};
			case A3Shape(kind, sizes, color):
				final sizeExprs:Array<Expr> = [for (v in sizes) macro ($e{rvToExpr(v)} : Float)];
				final colorExpr:Expr = color != null ? macro ($e{rvToExpr(color)} : Null<Int>) : macro (null : Null<Int>);
				macro {kind: "shape", name: $v{kind}, sizes: $a{sizeExprs}, color: $colorExpr};
		}
		inline function number(rv:Null<ReferenceableValue>, missing:Expr):Expr
			return rv != null ? macro ($e{rvToExpr(rv)} : Float) : missing;
		inline function flag(rv:Null<ReferenceableValue>):Expr
			return rv != null ? settingBoolExpr(rv) : macro false;
		final none = macro (null : Null<Float>);
		final sizeExpr = number(def.size, none);
		final unitExpr = number(def.pixelsPerUnit, none);
		final turnExpr = number(def.turn, macro 0.0);
		final tiltExpr = number(def.tilt, macro 0.0);
		final rollExpr = number(def.roll, macro 0.0);
		final pitchExpr = number(def.pitch, macro 0.0);
		final padExpr = number(def.pad, none);
		final speedExpr = number(def.speed, none);
		final look = def.look;
		final lookExpr:Expr = look != null ? rvToExpr(look, true) : macro (null : Null<String>);
		final pixelsExpr = flag(def.pixels);
		final centerExpr = flag(def.center);
		final settingsExpr = macro {
			size: $sizeExpr, pixelsPerUnit: $unitExpr, turn: $turnExpr, tilt: $tiltExpr, roll: $rollExpr, pitch: $pitchExpr,
			look: $lookExpr, pixels: $pixelsExpr, pad: $padExpr, center: $centerExpr, speed: $speedExpr
		};
		final refs:Array<String> = [];
		for (rv in Model3DTools.values(def))
			for (r in collectParamRefs(rv))
				if (refs.indexOf(r) < 0) refs.push(r);
		model3DFields.push(fieldName);
		return {
			fieldType: macro :bh.ui.ModelView3D,
			createExprs: [
				macro $fieldRef = this._pb.buildModel3D($shownExpr, $settingsExpr),
				macro $fieldRef.onInteractivesChanged = this._fireRebuildListeners,
			],
			isContainer: false,
			exprUpdates: refs.length == 0 ? [] : [
				{
					fieldName: fieldName,
					updateExpr: macro this._pb.setModel3D($fieldRef, $shownExpr, $settingsExpr),
					paramRefs: refs,
				}
			],
		};
	}

	static function generateTileGroupCreate(node:Node, fieldName:String, pos:Position):CreateResult {
		for (child in node.children)
			validateTileGroupSubtreeMacro(child, [], pos);
		final fieldRef = macro $p{["this", fieldName]};
		final nameExpr:Expr = macro $v{currentProgrammableName};
		// Key by the parse node's uniqueNodeName, not a positional counter: the
		// positional index spanned ALL tilegroup nodes in document order while the
		// runtime collected only the conditional-filtered built tree — conditional
		// siblings shifted the index spaces apart (wrong content or out-of-range).
		final keyExpr:Expr = macro $v{node.uniqueNodeName};
		// Pass the instance's parameters so `$param` references inside the tileGroup's
		// baked content resolve against the instance values, not the defaults.
		final mapExprs:Array<Expr> = [macro final _tg_pp = new Map<String, Dynamic>()];
		for (pn in paramNames)
			mapExprs.push(macro _tg_pp.set($v{pn}, $p{["this", "_" + pn]}));
		// The loop variables of the statically unrolled repeats this copy sits in
		for (loopVar => loopValue in loopVarSubstitutions)
			mapExprs.push(macro _tg_pp.set($v{loopVar}, $v{loopValue}));
		mapExprs.push(macro $fieldRef = this._pb.buildTileGroupByNode($nameExpr, $keyExpr, _tg_pp));
		final createExprs:Array<Expr> = [{expr: EBlock(mapExprs), pos: pos}];

		return {
			fieldType: macro :h2d.Object,
			createExprs: createExprs,
			isContainer: false,
			exprUpdates: [],
		};
	}

	// ==================== Apply ====================

	/** APPLY modifies the parent node's properties (position, scale, alpha, blendMode, tint, filter).
	 *  It doesn't create a new element. */
	static function processApply(node:Node, parentField:String, fields:Array<Field>, ctorExprs:Array<Expr>, pos:Position):Void {
		final parentRef = parentField != null ? (macro $p{["this", parentField]}) : (macro this);
		final metaField = parentField != null ? parentField : "_self";

		// Position offset — ADD to the parent's existing placement (mirrors the builder's
		// addPosition; generatePositionExpr would overwrite it absolutely). Capture the
		// pre-apply base so the additive set stays idempotent when re-fired on a param
		// change instead of accumulating each fire.
		ensureHexLayoutIfNeeded(node.pos, node, fields, ctorExprs, pos);
		if (node.pos != null && !node.pos.match(ZERO)) {
			final baseIdx = elementCounter++;
			final baseFieldX = "_applyBaseX_" + baseIdx;
			final baseFieldY = "_applyBaseY_" + baseIdx;
			fields.push(makeField(baseFieldX, FVar(macro :Float, null), [APrivate], pos));
			fields.push(makeField(baseFieldY, FVar(macro :Float, null), [APrivate], pos));
			ctorExprs.push(macro $p{["this", baseFieldX]} = $parentRef.x);
			ctorExprs.push(macro $p{["this", baseFieldY]} = $parentRef.y);
			final delta = coordsToXYExprs(node.pos, pos, node);
			final posUpdateExpr = macro {
				$parentRef.x = $p{["this", baseFieldX]} + ${delta.x};
				$parentRef.y = $p{["this", baseFieldY]} + ${delta.y};
			};
			ctorExprs.push(posUpdateExpr);
			final posRefs = collectPositionParamRefs(node.pos);
			if (posRefs.length > 0)
				expressionUpdates.push({fieldName: metaField, updateExpr: posUpdateExpr, paramRefs: posRefs});
		}

		// Scale
		if (node.scale != null) {
			final scaleExpr = rvToExpr(node.scale);
			final scaleYExpr = scaleYOf(node, macro s);
			final scaleUpdateExpr = macro {
				final s = $scaleExpr;
				$parentRef.scaleX = s;
				$parentRef.scaleY = $scaleYExpr;
			};
			ctorExprs.push(scaleUpdateExpr);
			final scaleRefs = scaleRefsOf(node);
			if (scaleRefs.length > 0)
				expressionUpdates.push({fieldName: metaField, updateExpr: scaleUpdateExpr, paramRefs: scaleRefs});
		}

		// Rotation
		if (node.rotation != null) {
			final rotExpr = rvToExpr(node.rotation);
			final rotUpdateExpr = macro $parentRef.rotation = hxd.Math.degToRad($rotExpr);
			ctorExprs.push(rotUpdateExpr);
			final rotRefs = collectParamRefs(node.rotation);
			if (rotRefs.length > 0)
				expressionUpdates.push({fieldName: metaField, updateExpr: rotUpdateExpr, paramRefs: rotRefs});
		}

		// Alpha
		if (node.alpha != null) {
			final alphaExpr = rvToExpr(node.alpha);
			final alphaUpdateExpr = macro $parentRef.alpha = $alphaExpr;
			ctorExprs.push(alphaUpdateExpr);
			final alphaRefs = collectParamRefs(node.alpha);
			if (alphaRefs.length > 0)
				expressionUpdates.push({fieldName: metaField, updateExpr: alphaUpdateExpr, paramRefs: alphaRefs});
		}

		// BlendMode — no param refs possible (literal enum only)
		if (node.blendMode != null) {
			final bmExpr:Expr = switch (node.blendMode) {
				case MBNone: macro h2d.BlendMode.None;
				case MBAlpha: macro h2d.BlendMode.Alpha;
				case MBAdd: macro h2d.BlendMode.Add;
				case MBAlphaAdd: macro h2d.BlendMode.AlphaAdd;
				case MBSoftAdd: macro h2d.BlendMode.SoftAdd;
				case MBMultiply: macro h2d.BlendMode.Multiply;
				case MBAlphaMultiply: macro h2d.BlendMode.AlphaMultiply;
				case MBErase: macro h2d.BlendMode.Erase;
				case MBScreen: macro h2d.BlendMode.Screen;
				case MBSub: macro h2d.BlendMode.Sub;
				case MBMax: macro h2d.BlendMode.Max;
				case MBMin: macro h2d.BlendMode.Min;
			};
			ctorExprs.push(macro $parentRef.blendMode = $bmExpr);
		}

		// Tint
		if (node.tint != null) {
			final tintExpr = rvToExpr(node.tint);
			final tintUpdateExpr = macro {
				final _obj = $parentRef;
				if (Std.isOfType(_obj, h2d.Drawable)) {
					final d:h2d.Drawable = cast _obj;
					d.color.setColor($tintExpr);
				} else {
					// Mirror MultiAnimBuilder.applyExtendedFormProperties: apply { tint: }
					// on a non-Drawable parent is a silent no-op. Fail fast instead.
					throw new bh.multianim.BuilderError("tint requires a Drawable target (bitmap/text/...); cannot apply to "
						+ Type.getClassName(Type.getClass(_obj)), null, "tint_requires_drawable");
				}
			};
			ctorExprs.push(tintUpdateExpr);
			final tintRefs = collectParamRefs(node.tint);
			if (tintRefs.length > 0)
				expressionUpdates.push({fieldName: metaField, updateExpr: tintUpdateExpr, paramRefs: tintRefs});
		}

		// Filter: made again on a change, never set in place — the parent's own filter may be what is there (as the builder's apply)
		if (node.filter != null) {
			final filterExpr = generateFilterExpr(node.filter, pos);
			if (filterExpr != null) {
				final filterUpdateExpr = macro $parentRef.filter = $filterExpr;
				ctorExprs.push(filterUpdateExpr);
				final filterRefs = collectFilterParamRefs(node.filter);
				if (filterRefs.length > 0)
					expressionUpdates.push({fieldName: metaField, updateExpr: filterUpdateExpr, paramRefs: filterRefs});
			}
		}
	}

	/** Conditional APPLY: saves original property values, then in _applyVisibility() applies or reverts based on condition. */
	static function processConditionalApply(node:Node, parentField:String, fields:Array<Field>, ctorExprs:Array<Expr>,
			siblings:Array<{node:Node, fieldName:String}>, pos:Position):Void {
		final parentRef = parentField != null ? (macro $p{["this", parentField]}) : (macro this);
		final applyExprs:Array<Expr> = [];
		final revertExprs:Array<Expr> = [];
		final applyIdx = applyEntries.length;

		// Position offset — save original x/y, ADD the offset, revert to saved. The apply
		// offset composes additively with the parent's base placement (mirrors the builder's
		// addPosition); generatePositionExpr would overwrite it absolutely. _applyVisibility
		// reverts every entry to its captured base before replaying matched entries, so `+=`
		// here composes overlapping pos applies in declaration order without accumulating
		// across rebuilds.
		if (node.pos != null) {
			switch (node.pos) {
				case ZERO:
				default:
					final saveFieldX = "_applyOrigX_" + applyIdx;
					final saveFieldY = "_applyOrigY_" + applyIdx;
					fields.push(makeField(saveFieldX, FVar(macro :Float, null), [APrivate], pos));
					fields.push(makeField(saveFieldY, FVar(macro :Float, null), [APrivate], pos));
					ctorExprs.push(macro $p{["this", saveFieldX]} = $parentRef.x);
					ctorExprs.push(macro $p{["this", saveFieldY]} = $parentRef.y);
					ensureHexLayoutIfNeeded(node.pos, node, fields, ctorExprs, pos);
					final delta = coordsToXYExprs(node.pos, pos, node);
					applyExprs.push(macro {
						$parentRef.x += ${delta.x};
						$parentRef.y += ${delta.y};
					});
					revertExprs.push(macro {
						$parentRef.x = $p{["this", saveFieldX]};
						$parentRef.y = $p{["this", saveFieldY]};
					});
			}
		}

		// Scale — save original, apply, revert
		if (node.scale != null) {
			final saveField = "_applyOrigScale_" + applyIdx;
			fields.push(makeField(saveField, FVar(macro :Float, null), [APrivate], pos));
			final saveFieldY = "_applyOrigScaleY_" + applyIdx;
			fields.push(makeField(saveFieldY, FVar(macro :Float, null), [APrivate], pos));
			ctorExprs.push(macro $p{["this", saveField]} = $parentRef.scaleX);
			ctorExprs.push(macro $p{["this", saveFieldY]} = $parentRef.scaleY);
			final scaleExpr = rvToExpr(node.scale);
			final scaleYExpr = scaleYOf(node, macro s);
			applyExprs.push(macro {
				final s = $scaleExpr;
				$parentRef.scaleX = s;
				$parentRef.scaleY = $scaleYExpr;
			});
			revertExprs.push(macro {
				$parentRef.scaleX = $p{["this", saveField]};
				$parentRef.scaleY = $p{["this", saveFieldY]};
			});
		}

		// Rotation — save original, apply, revert
		if (node.rotation != null) {
			final saveField = "_applyOrigRotation_" + applyIdx;
			fields.push(makeField(saveField, FVar(macro :Float, null), [APrivate], pos));
			ctorExprs.push(macro $p{["this", saveField]} = $parentRef.rotation);
			final rotExpr = rvToExpr(node.rotation);
			applyExprs.push(macro $parentRef.rotation = hxd.Math.degToRad($rotExpr));
			revertExprs.push(macro $parentRef.rotation = $p{["this", saveField]});
		}

		// Alpha — save original, apply, revert
		if (node.alpha != null) {
			final saveField = "_applyOrigAlpha_" + applyIdx;
			fields.push(makeField(saveField, FVar(macro :Float, null), [APrivate], pos));
			ctorExprs.push(macro $p{["this", saveField]} = $parentRef.alpha);
			final alphaExpr = rvToExpr(node.alpha);
			applyExprs.push(macro $parentRef.alpha = $alphaExpr);
			revertExprs.push(macro $parentRef.alpha = $p{["this", saveField]});
		}

		// BlendMode — save original, apply, revert
		if (node.blendMode != null) {
			final saveField = "_applyOrigBM_" + applyIdx;
			fields.push(makeField(saveField, FVar(macro :h2d.BlendMode, null), [APrivate], pos));
			ctorExprs.push(macro $p{["this", saveField]} = $parentRef.blendMode);
			final bmExpr:Expr = switch (node.blendMode) {
				case MBNone: macro h2d.BlendMode.None;
				case MBAlpha: macro h2d.BlendMode.Alpha;
				case MBAdd: macro h2d.BlendMode.Add;
				case MBAlphaAdd: macro h2d.BlendMode.AlphaAdd;
				case MBSoftAdd: macro h2d.BlendMode.SoftAdd;
				case MBMultiply: macro h2d.BlendMode.Multiply;
				case MBAlphaMultiply: macro h2d.BlendMode.AlphaMultiply;
				case MBErase: macro h2d.BlendMode.Erase;
				case MBScreen: macro h2d.BlendMode.Screen;
				case MBSub: macro h2d.BlendMode.Sub;
				case MBMax: macro h2d.BlendMode.Max;
				case MBMin: macro h2d.BlendMode.Min;
			};
			applyExprs.push(macro $parentRef.blendMode = $bmExpr);
			revertExprs.push(macro $parentRef.blendMode = $p{["this", saveField]});
		}

		// Tint — save original color, apply, revert
		if (node.tint != null) {
			final saveField = "_applyOrigTint_" + applyIdx;
			fields.push(makeField(saveField, FVar(macro :Int, null), [APrivate], pos));
			ctorExprs.push(macro {
				final _obj = $parentRef;
				$p{["this", saveField]} = if (Std.isOfType(_obj, h2d.Drawable)) {
					final d:h2d.Drawable = cast _obj;
					d.color.toColor();
				} else 0xFFFFFFFF;
			});
			final tintExpr = rvToExpr(node.tint);
			applyExprs.push(macro {
				final _obj = $parentRef;
				if (Std.isOfType(_obj, h2d.Drawable)) {
					final d:h2d.Drawable = cast _obj;
					d.color.setColor($tintExpr);
				} else {
					// Mirror MultiAnimBuilder.applyExtendedFormProperties replay of a matched
					// apply entry: tint on a non-Drawable parent must fail fast, not no-op.
					throw new bh.multianim.BuilderError("tint requires a Drawable target (bitmap/text/...); cannot apply to "
						+ Type.getClassName(Type.getClass(_obj)), null, "tint_requires_drawable");
				}
			});
			revertExprs.push(macro {
				final _obj = $parentRef;
				if (Std.isOfType(_obj, h2d.Drawable)) {
					final d:h2d.Drawable = cast _obj;
					d.color.setColor($p{["this", saveField]});
				}
			});
		}

		// Filter — save original, apply, revert
		if (node.filter != null) {
			final saveField = "_applyOrigFilter_" + applyIdx;
			fields.push(makeField(saveField, FVar(macro :h2d.filter.Filter, null), [APrivate], pos));
			ctorExprs.push(macro $p{["this", saveField]} = $parentRef.filter);
			final filterExpr = generateFilterExpr(node.filter, pos);
			if (filterExpr != null) {
				applyExprs.push(macro $parentRef.filter = $filterExpr);
				revertExprs.push(macro $parentRef.filter = $p{["this", saveField]});
			}
		}

		// The parent's own `$param` values for what this apply touches are its own from each update
		// on: re-save them as the baseline the revert restores, and have _applyVisibility reconcile
		// (put the matched applies back on top). Without it an apply turned off restored the
		// constructor's value over a param-driven one (builder parity: ownPropsWritten).
		final parentNode = node.parent;
		if (parentNode != null) {
			inline function resaveOn(parentValue:Null<ReferenceableValue>, saveExpr:Expr):Void {
				if (parentValue == null) return;
				final refs:Array<String> = [];
				collectParamRefsImpl(parentValue, refs);
				if (refs.length > 0)
					expressionUpdates.push({fieldName: parentField, updateExpr: macro { $saveExpr; this._applyDirty = true; }, paramRefs: refs});
			}
			if (node.alpha != null) resaveOn(parentNode.alpha, macro $p{["this", "_applyOrigAlpha_" + applyIdx]} = $parentRef.alpha);
			if (node.scale != null) {
				resaveOn(parentNode.scale, macro { $p{["this", "_applyOrigScale_" + applyIdx]} = $parentRef.scaleX; $p{["this", "_applyOrigScaleY_" + applyIdx]} = $parentRef.scaleY; });
				resaveOn(parentNode.scaleY, macro $p{["this", "_applyOrigScaleY_" + applyIdx]} = $parentRef.scaleY);
			}
			if (node.rotation != null) resaveOn(parentNode.rotation, macro $p{["this", "_applyOrigRotation_" + applyIdx]} = $parentRef.rotation);
			if (node.filter != null) {
				final filterRefs:Array<String> = [];
				if (parentNode.filter != null) collectFilterParamRefsImpl(parentNode.filter, filterRefs);
				if (filterRefs.length > 0)
					expressionUpdates.push({fieldName: parentField,
						updateExpr: macro { $p{["this", "_applyOrigFilter_" + applyIdx]} = $parentRef.filter; this._applyDirty = true; }, paramRefs: filterRefs});
			}
			switch (node.pos) {
				case null | ZERO:
				default:
					final posRefs = parentNode.pos != null ? collectPositionParamRefs(parentNode.pos) : [];
					if (posRefs.length > 0)
						expressionUpdates.push({fieldName: parentField, updateExpr: macro {
							$p{["this", "_applyOrigX_" + applyIdx]} = $parentRef.x;
							$p{["this", "_applyOrigY_" + applyIdx]} = $parentRef.y;
							this._applyDirty = true;
						}, paramRefs: posRefs});
			}
		}

		// Params the apply's own values use: a change re-applies it (the others reconcile only
		// when an apply's condition flips or the parent's own value changed)
		final valueRefs:Array<String> = [];
		if (node.alpha != null) collectParamRefsImpl(node.alpha, valueRefs);
		if (node.scale != null) collectParamRefsImpl(node.scale, valueRefs);
		if (node.scaleY != null) collectParamRefsImpl(node.scaleY, valueRefs);
		if (node.rotation != null) collectParamRefsImpl(node.rotation, valueRefs);
		if (node.tint != null) collectParamRefsImpl(node.tint, valueRefs);
		if (node.filter != null) collectFilterParamRefsImpl(node.filter, valueRefs);
		if (node.pos != null) for (r in collectPositionParamRefs(node.pos)) if (!valueRefs.contains(r)) valueRefs.push(r);

		// Generate visibility condition
		final visCond = generateVisibilityCondition(node, siblings, null, pos);
		if (visCond != null) {
			applyEntries.push({condition: visCond, applyExprs: applyExprs, revertExprs: revertExprs, valueRefs: valueRefs});
		}

		if (siblings != null)
			siblings.push({node: node, fieldName: ""});
	}

	/** A custom filter's or a ground's arguments as the array `FilterManager` takes: each value, its type as written, its name when given by one.
	 *  An enum parameter's value goes as its index and as its name (`word`), so a word or palette parameter
	 *  is given the name, as the builder's `resolveAsString` gives it. */
	static function customFilterArgsExpr(args:Array<CustomFilterArg>, pos:Position):Expr {
		final argExprs:Array<Expr> = [];
		for (a in args) {
			final valExpr = rvToExpr(a.value);
			final typeExpr = switch a.type {
				case CFFloat: macro bh.multianim.MultiAnimParser.CustomFilterArgType.CFFloat;
				case CFColor: macro bh.multianim.MultiAnimParser.CustomFilterArgType.CFColor;
				case CFBool: macro bh.multianim.MultiAnimParser.CustomFilterArgType.CFBool;
				case CFInt: macro bh.multianim.MultiAnimParser.CustomFilterArgType.CFInt;
				case CFWord: macro bh.multianim.MultiAnimParser.CustomFilterArgType.CFWord;
				case CFPalette: macro bh.multianim.MultiAnimParser.CustomFilterArgType.CFPalette;
				case CFString | CFList | CFMap:
					Context.error('a filter takes no ' + ShaderCatalog.typeName(a.type), pos);
					macro null;
			};
			final fields:Array<ObjectField> = [
				{field: "value", expr: macro($valExpr : Dynamic)},
				{field: "type", expr: typeExpr},
			];
			final argName = a.name;
			if (argName != null)
				fields.push({field: "name", expr: macro $v{argName}});
			if (isStringOrEnumRV(a.value) && !isStringRV(a.value))
				fields.push({field: "word", expr: rvToExpr(a.value, true)});
			argExprs.push({expr: EObjectDecl(fields), pos: pos});
		}
		return {expr: EArrayDecl(argExprs), pos: pos};
	}

	/** How a node's pictures are sampled: its own `smooth:`, else the nearest enclosing element's;
	 *  null when none says. The builder's `MultiAnimBuilder.effectiveSmooth`, at compile time. */
	static function effectiveSmooth(node:Node):Null<Bool> {
		var n:Null<Node> = node;
		while (n != null) {
			final s = n.smooth;
			if (s != null)
				return s;
			n = n.parent;
		}
		return null;
	}

	/** An element built inline in a runtime repeat's body (made again on every rebuild): its
	 *  `smooth:`, or the nearest enclosing element's, set on what it drew, as the builder does per
	 *  node. Nothing when none says. */
	static function pushRuntimeSmooth(child:Node, objRef:Expr, stmts:Array<Expr>):Void {
		final smoothValue = effectiveSmooth(child);
		if (smoothValue != null)
			stmts.push(macro bh.base.Smooth.SmoothTools.apply($objRef, $v{smoothValue}));
	}

	/** The frame lookup of a sheet source (through a `center()`/`pivot()`), as the builder's
	 *  `framedSheetFrame`: null for any other source, whose bitmap is never drawn in a frame. */
	static function framedFrameExpr(ts:TileSource):Null<Expr> {
		return switch ts {
			case TSSheet(sheet, name):
				final sheetExpr = rvToExpr(sheet, true);
				final nameExpr = rvToExpr(name, true);
				macro this._pb.framedSheetFrame($sheetExpr, $nameExpr);
			case TSSheetWithIndex(sheet, name, index):
				final sheetExpr = rvToExpr(sheet, true);
				final nameExpr = rvToExpr(name, true);
				final indexExpr = rvToExprInt(index);
				macro this._pb.framedSheetFrame($sheetExpr, $nameExpr, $indexExpr);
			case TSPivot(_, _, inner): framedFrameExpr(inner);
			default: null;
		};
	}

	/** The point of its frame (0 to 1 across, down) a framed picture is placed by: a pivot's, or the alignment's (the builder's `frameAnchorX`/`Y`). */
	static function frameAnchorOf(ts:TileSource, hAlign:HorizontalAlign, vAlign:VerticalAlign):{x:Float, y:Float} {
		return switch ts {
			case TSPivot(px, py, _): {x: px, y: py};
			default: {
					x: switch hAlign {
						case Left: 0.;
						case Center: 0.5;
						case Right: 1.;
					},
					y: switch vAlign {
						case Top: 0.;
						case Center: 0.5;
						case Bottom: 1.;
					}
				};
		};
	}

	static function generateBitmapCreate(node:Node, fieldName:String, tileSource:TileSource, hAlign:HorizontalAlign, vAlign:VerticalAlign, pos:Position):CreateResult {
		final tileExpr = tileSourceToExpr(tileSource);
		final fieldRef = macro $p{["this", fieldName]};
		final createExprs:Array<Expr> = [];
		final exprUpdates:Array<{fieldName:String, updateExpr:Expr, paramRefs:Array<String>}> = [];
		// Always use tile.sub() to get an independent copy with correct dx/dy.
		// Atlas tiles may have dx/dy mutated by AnimParser, so we must reset them.
		// This matches the builder which always calls tile.sub() (MultiAnimBuilder line 1481).
		final hasPivot = tileSource.match(TSPivot(_, _, _));
		var dxExpr:Expr = if (hasPivot) macro tile.dx else switch (hAlign) {
			case Center: macro -(tile.width * 0.5);
			case Right: macro -tile.width;
			default: macro 0.0;
		};
		var dyExpr:Expr = if (hasPivot) macro tile.dy else switch (vAlign) {
			case Center: macro -(tile.height * 0.5);
			case Bottom: macro -tile.height;
			default: macro 0.0;
		};

		// A ground drawn by a shader: the bitmap is given it as its filter, set in place on a change
		final groundExpr:Null<Expr> = switch tileSource {
			case TSGenerated(ShaderGround(name, _, _, args)):
				final argsArr = customFilterArgsExpr(args, pos);
				macro $fieldRef.filter = bh.base.FilterManager.groundFilterIn($fieldRef.filter, $v{name}, $argsArr,
					(n:String) -> this._pb.paletteColors(n));
			default: null;
		};

		// A sheet's picture is a FramedBitmap: one whose atlas entry says `origin: frame` is drawn
		// where it sat in its frame, aligned over the frame, and has the frame's size (as the builder)
		final frameExpr = framedFrameExpr(tileSource);
		final anchor = frameAnchorOf(tileSource, hAlign, vAlign);
		final axExpr = macro $v{anchor.x};
		final ayExpr = macro $v{anchor.y};

		{
			final block:Array<Expr> = [macro var tile = $tileExpr];
			if (frameExpr != null) {
				block.push(macro final _frame = $frameExpr);
				block.push(macro {
					final _fb = new bh.base.FramedBitmap(_frame != null ? bh.base.FramedBitmap.placed(tile, _frame, $axExpr, $ayExpr) : tile.sub(0, 0,
						tile.width, tile.height, $dxExpr, $dyExpr));
					_fb.setFrame(_frame, $axExpr, $ayExpr);
					$fieldRef = _fb;
				});
			} else if (node.flipX == true || node.flipY == true)
				block.push(macro $fieldRef = new bh.base.FramedBitmap(tile.sub(0, 0, tile.width, tile.height, $dxExpr, $dyExpr)));
			else
				block.push(macro $fieldRef = new h2d.Bitmap(tile.sub(0, 0, tile.width, tile.height, $dxExpr, $dyExpr)));
			// `flipX:` / `flipY:`: its picture mirrored where it is drawn (tiles set later too), as the builder's
			if (node.flipX == true || node.flipY == true)
				block.push(macro (cast $fieldRef : bh.base.FramedBitmap).setMirror($v{node.flipX == true}, $v{node.flipY == true}));
			if (groundExpr != null) block.push(groundExpr);
			createExprs.push(macro $b{block});
		}

		final tileRefs = collectTileSourceParamRefs(tileSource);
		if (tileRefs.length > 0) {
			final update:Array<Expr> = [];
			update.push(macro var tile = $tileExpr);
			if (frameExpr != null) {
				update.push(macro final _frame = $frameExpr);
				update.push(macro $fieldRef.tile = _frame != null ? bh.base.FramedBitmap.placed(tile, _frame, $axExpr, $ayExpr) : tile.sub(0, 0,
					tile.width, tile.height, $dxExpr, $dyExpr));
				update.push(macro(cast $fieldRef : bh.base.FramedBitmap).setFrame(_frame, $axExpr, $ayExpr));
			} else
				update.push(macro $fieldRef.tile = tile.sub(0, 0, tile.width, tile.height, $dxExpr, $dyExpr));
			if (groundExpr != null) update.push(groundExpr);
			exprUpdates.push({
				fieldName: fieldName,
				updateExpr: macro $b{update},
				paramRefs: tileRefs,
			});
		}

		return {
			fieldType: macro :h2d.Bitmap,
			createExprs: createExprs,
			isContainer: false,
			exprUpdates: exprUpdates,
		};
	}

	static function generateTextCreate(node:Node, fieldName:String, textDef:TextDef, isRichText:Bool, pos:Position):CreateResult {
		final fieldRef = macro $p{["this", fieldName]};
		final createExprs:Array<Expr> = [];
		final exprUpdates:Array<{fieldName:String, updateExpr:Expr, paramRefs:Array<String>}> = [];
		final extraFields:Array<Field> = [];

		final fontExpr = rvToExpr(textDef.fontName);

		if (isRichText) {
			createExprs.push(macro {
				final font = this._pb.loadFont($fontExpr);
				final t = new h2d.HtmlText(font);
				t.loadFont = (name) -> this._pb.loadFont(name);
				$fieldRef = t;
			});

			// Layer 1: Named styles — defineHtmlTag for each style + shadow fields + setters
			if (textDef.styles != null) {
				for (style in textDef.styles) {
					final safeName = TextMarkupConverter.escapeStyleName(style.name);
					final nameExpr = macro $v{safeName};
					final colorExpr2:Expr = if (style.color != null) {
						final colorRV = style.color;
						final refs = collectParamRefs(colorRV);
						if (refs.length == 0) {
							// Static — bake value
							final c:Int = Std.int(resolveRVStatic(colorRV)) & 0xFFFFFF;
							macro $v{c};
						} else {
							// Dynamic — generate expression
							final rvExpr = rvToExpr(colorRV);
							macro ($rvExpr & 0xFFFFFF);
						}
					} else macro null;
					final fontExpr2:Expr = if (style.fontName != null) {
						final fontRV = style.fontName;
						final refs = collectParamRefs(fontRV);
						if (refs.length == 0) {
							rvToExpr(fontRV);
						} else {
							rvToExpr(fontRV);
						}
					} else macro null;
					createExprs.push(macro {
						final ht:h2d.HtmlText = cast $fieldRef;
						ht.defineHtmlTag($nameExpr, $colorExpr2, $fontExpr2);
					});

					// Shadow fields + setters for each style (only once per style name)
					if (!generatedStyleSetters.exists(style.name)) {
						generatedStyleSetters.set(style.name, true);
						final colorShadow = "_sc_" + identPart(style.name);
						final fontShadow = "_sf_" + identPart(style.name);
						extraFields.push(makeField(colorShadow, FVar(macro :Null<Int>, null), [APrivate], pos));
						extraFields.push(makeField(fontShadow, FVar(macro :Null<String>, null), [APrivate], pos));
						// Initialize shadow fields
						createExprs.push(macro $p{["this", colorShadow]} = $colorExpr2);
						createExprs.push(macro $p{["this", fontShadow]} = $fontExpr2);
						// setStyleColor_<name>(color:Null<Int>)
						final colorShadowRef = macro $p{["this", colorShadow]};
						final fontShadowRef = macro $p{["this", fontShadow]};
						extraFields.push(makeMethod("setStyleColor_" + identPart(style.name), [
							macro $colorShadowRef = color,
							macro {
								final ht:h2d.HtmlText = cast $fieldRef;
								ht.defineHtmlTag($nameExpr, if (color != null) color & 0xFFFFFF else null, $fontShadowRef);
							},
						], [{name: "color", type: macro :Null<Int>}], macro :Void, [APublic], pos));
						// setStyleFont_<name>(fontName:Null<String>)
						extraFields.push(makeMethod("setStyleFont_" + identPart(style.name), [
							macro $fontShadowRef = fontName,
							macro {
								final ht:h2d.HtmlText = cast $fieldRef;
								ht.defineHtmlTag($nameExpr, $colorShadowRef, fontName);
							},
						], [{name: "fontName", type: macro :Null<String>}], macro :Void, [APublic], pos));
					}
				}
			}

			// Layer 2: Inline images — loadImage callback (instance field for setter access)
			if (textDef.images != null) {
				final imgMapField = "_imgMap_" + fieldName;
				extraFields.push(makeField(imgMapField, FVar(macro :haxe.ds.StringMap<h2d.Tile>, null), [APrivate], pos));
				final imgMapRef = macro $p{["this", imgMapField]};
				final mapExprs:Array<Expr> = [macro $imgMapRef = new haxe.ds.StringMap<h2d.Tile>()];
				for (img in textDef.images) {
					final imgNameExpr = macro $v{img.name};
					final tileExpr = tileSourceToExpr(img.tileSource);
					mapExprs.push(macro $imgMapRef.set($imgNameExpr, $tileExpr));
				}
				mapExprs.push(macro {
					final ht:h2d.HtmlText = cast $fieldRef;
					ht.loadImage = (url) -> $imgMapRef.get(url);
				});
				final mapBlock:Expr = {expr: EBlock(mapExprs), pos: pos};
				createExprs.push(mapBlock);

				// Generate setImageTile_<name>(tile:h2d.Tile) for each image
				for (img in textDef.images) {
					if (!generatedImageSetters.exists(img.name)) {
						generatedImageSetters.set(img.name, true);
						final imgNameExpr2 = macro $v{img.name};
						extraFields.push(makeMethod("setImageTile_" + identPart(img.name), [
							macro $imgMapRef.set($imgNameExpr2, tile),
							macro {
								final ht:h2d.HtmlText = cast $fieldRef;
								ht.text = ht.text;
						},
					], [{name: "tile", type: macro :h2d.Tile}], macro :Void, [APublic], pos));
					}
				}
			}

			// Layer 3: condenseWhite
			if (textDef.condenseWhite != null) {
				final cwExpr = macro $v{textDef.condenseWhite};
				createExprs.push(macro {
					final ht:h2d.HtmlText = cast $fieldRef;
					ht.condenseWhite = $cwExpr;
				});
			}

			// Layer 4: Hyperlinks — onHyperlink fires builder callback("link:id"), hover sets cursor
			createExprs.push(macro {
				final ht:h2d.HtmlText = cast $fieldRef;
				ht.onHyperlink = (url) -> {
					this._pb.resolveCallback("link:" + url, "");
				};
				ht.onOverHyperlink = (url) -> {
					hxd.System.setCursor(Button);
				};
				ht.onOutHyperlink = (url) -> {
					hxd.System.setCursor(Default);
				};
			});
		} else {
			createExprs.push(macro $fieldRef = new bh.base.InkText(this._pb.loadFont($fontExpr)));
		}

		// Alignment
		switch (textDef.halign) {
			case null: createExprs.push(macro $fieldRef.textAlign = Left);
			case Right: createExprs.push(macro $fieldRef.textAlign = Right);
			case Center: createExprs.push(macro $fieldRef.textAlign = Center);
			case Left: createExprs.push(macro $fieldRef.textAlign = Left);
		}

		// maxWidth — divide by scale to match builder behavior (alignment is calculated pre-scale).
		// A $param-dependent scale cannot be resolved statically: emit the runtime scale
		// expression as the divisor instead of silently baking 1.0.
		final staticScale:Null<Float> = node.scale != null ? absOrNull(resolveRVStatic(node.scale)) : 1.0;
		final scaleDivExpr:Expr = if (staticScale != null) {
			final sv:Float = staticScale;
			macro $v{sv};
		} else macro Math.abs(${rvToExpr(node.scale)});
		switch (textDef.textAlignWidth) {
			case TAWValue(value):
				final staticVal = resolveRVStatic(value);
				if (staticVal != null && staticScale != null) {
					final adjustedWidth:Float = staticVal / staticScale;
					createExprs.push(macro $fieldRef.maxWidth = $v{adjustedWidth});
				} else {
					final valExpr = if (staticVal != null) {
						final vv:Float = staticVal;
						macro $v{vv};
					} else rvToExpr(value);
					createExprs.push(macro $fieldRef.maxWidth = $valExpr / $scaleDivExpr);
				}
			case TAWGrid:
				// Builder parity: maxWidth from the enclosing grid spacing; silently
				// skipped when no grid system is in scope (matches the builder's
				// `if (gridCoordinateSystem != null)` no-op).
				final grid = getGridFromNode(node);
				if (grid != null) {
					if (staticScale != null) {
						final adjustedWidth:Float = grid.spacingX / staticScale;
						createExprs.push(macro $fieldRef.maxWidth = $v{adjustedWidth});
					} else {
						final spacing:Float = grid.spacingX;
						final spacingExpr = macro $v{spacing};
						createExprs.push(macro $fieldRef.maxWidth = $spacingExpr / $scaleDivExpr);
					}
				}
			default:
		}

		// Properties
		if (textDef.letterSpacing != 0)
			createExprs.push(macro $fieldRef.letterSpacing = $v{textDef.letterSpacing});
		if (textDef.lineSpacing != 0)
			createExprs.push(macro $fieldRef.lineSpacing = $v{textDef.lineSpacing});
		createExprs.push(macro $fieldRef.lineBreak = $v{textDef.lineBreak});

		if (textDef.dropShadowXY != null) {
			final dx:Float = textDef.dropShadowXY.x;
			final dy:Float = textDef.dropShadowXY.y;
			final color:Int = textDef.dropShadowColor;
			final alpha:Float = textDef.dropShadowAlpha;
			createExprs.push(macro $fieldRef.dropShadow = {dx: $v{dx}, dy: $v{dy}, color: $v{color}, alpha: $v{alpha}});
		}

		final colorExpr = rvToExpr(textDef.color);
		createExprs.push(macro bh.base.HeapsUtils.setTextColor($fieldRef, $colorExpr));

		final textExpr = rvToExpr(textDef.text, true);
		final rawTextExpr = isStringRV(textDef.text) ? textExpr : macro Std.string($textExpr);

		// Text assignment — with markup conversion if rich text (the declared style names baked in,
		// one string literal: a [name] none of them is text)
		final styleNames = TextMarkupConverter.styleNamesOf(textDef.styles);
		final textAssign = if (isRichText) {
			// For static text, pre-convert at macro time
			switch (textDef.text) {
				case RVString(s):
					final converted = TextMarkupConverter.convert(s, styleNames);
					macro $fieldRef.text = $v{converted};
				default:
					// Runtime conversion for dynamic text
					macro $fieldRef.text = bh.multianim.TextMarkupConverter.convert($rawTextExpr, $v{styleNames});
			}
		} else {
			isStringRV(textDef.text) ? macro $fieldRef.text = $textExpr : macro $fieldRef.text = Std.string($textExpr);
		}
		createExprs.push(textAssign);

		// Auto-fit: generate font fallback logic
		var autoFitCall:Null<Expr> = null;
		if (textDef.autoFitFonts != null && textDef.autoFitMode != null) {
			// Build array of fallback font load expressions
			final fontLoadExprs:Array<Expr> = [];
			for (fontRef in textDef.autoFitFonts) {
				final fontNameExpr = rvToExpr(fontRef);
				fontLoadExprs.push(macro this._pb.loadFont($fontNameExpr));
			}
			final fontsArrayExpr:Expr = {expr: EArrayDecl(fontLoadExprs), pos: pos};

			// Fit dimensions, as the builder's applyAutoFit: a width fit is the text's maxWidth as
			// set above (a value or the grid's spacing, over the scale; none: no fit), a box over
			// the scale — a $param scale read when the fit runs, not baked as 1.0
			var fitWidthExpr:Expr = macro null;
			var fitHeightExpr:Expr = macro null;
			switch (textDef.autoFitMode) {
				case AFWidth | AFFillWidth:
					fitWidthExpr = macro $fieldRef.maxWidth;
				case AFBox(w, h) | AFFillBox(w, h):
					final wStatic = resolveRVStatic(w);
					final hStatic = resolveRVStatic(h);
					if (wStatic != null && staticScale != null) {
						final adj:Float = wStatic / staticScale;
						fitWidthExpr = macro $v{adj};
					} else {
						final wExpr2 = rvToExpr(w);
						fitWidthExpr = macro $wExpr2 / $scaleDivExpr;
					}
					// a box's height over the y scale (`scale: sx, sy`), as the builder's
					final scaleYRV = node.scaleY;
					final staticScaleY:Null<Float> = scaleYRV != null ? absOrNull(resolveRVStatic(scaleYRV)) : staticScale;
					final scaleDivYExpr:Expr = scaleYRV == null ? scaleDivExpr : (staticScaleY != null ? {
						final sv:Float = staticScaleY;
						macro $v{sv};
					} : macro Math.abs(${rvToExpr(scaleYRV)}));
					if (hStatic != null && staticScaleY != null) {
						final adj:Float = hStatic / staticScaleY;
						fitHeightExpr = macro $v{adj};
					} else {
						final hExpr2 = rvToExpr(h);
						fitHeightExpr = macro $hExpr2 / $scaleDivYExpr;
					}
			}

			final isFill = switch (textDef.autoFitMode) {
				case AFFillWidth | AFFillBox(_, _): true;
				default: false;
			};

			autoFitCall = if (isFill) {
				macro bh.multianim.ProgrammableBuilder.autoFitFill($fieldRef, $fontsArrayExpr, $fitWidthExpr, $fitHeightExpr);
			} else {
				macro bh.multianim.ProgrammableBuilder.autoFitFirstFit($fieldRef, $fontsArrayExpr, $fitWidthExpr, $fitHeightExpr);
			}
			createExprs.push(autoFitCall);
		}

		// The box a parameter sizes (its align width, an autoFit box, the scale it is divided by)
		// follows setParameter (builder: applyTextAlignWidth, collectTextBoxRefs)
		final boxParamRefs:Array<String> = [];
		var widthUpdate:Null<Expr> = null;
		switch (textDef.textAlignWidth) {
			case TAWValue(value):
				for (r in collectParamRefs(value)) boxParamRefs.push(r);
				final valExpr = rvToExpr(value);
				widthUpdate = macro $fieldRef.maxWidth = $valExpr / $scaleDivExpr;
			case TAWGrid:
				final grid = getGridFromNode(node);
				if (grid != null) {
					final spacing:Float = grid.spacingX;
					widthUpdate = macro $fieldRef.maxWidth = $v{spacing} / $scaleDivExpr;
				}
			default:
		}
		switch (textDef.autoFitMode) {
			case AFBox(w, h) | AFFillBox(w, h):
				for (r in collectParamRefs(w).concat(collectParamRefs(h))) boxParamRefs.push(r);
			default:
		}
		if (node.scale != null && (widthUpdate != null || autoFitCall != null))
			for (r in scaleRefsOf(node)) boxParamRefs.push(r);
		if (boxParamRefs.length > 0) {
			final steps:Array<Expr> = [];
			if (widthUpdate != null) steps.push(widthUpdate);
			if (autoFitCall != null) {
				// from the declared font, not the one an earlier fit left: a box that grows back takes it again (builder: applyAutoFit)
				steps.push(macro $fieldRef.font = this._pb.loadFont($fontExpr));
				steps.push(autoFitCall);
			}
			if (steps.length > 0)
				exprUpdates.push({
					fieldName: fieldName,
					updateExpr: macro $b{steps},
					paramRefs: boxParamRefs,
				});
		}

		final textParamRefs = collectParamRefs(textDef.text);
		if (textParamRefs.length > 0) {
			// For incremental updates, always use runtime conversion for rich text
			final assignExpr = if (isRichText) {
				macro $fieldRef.text = bh.multianim.TextMarkupConverter.convert($rawTextExpr, $v{styleNames});
			} else {
				textAssign;
			}
			// autoFit picks the font again for the new text, from the declared one (builder: applyAutoFit)
			final updateExpr = autoFitCall == null ? assignExpr : macro {
				$fieldRef.font = this._pb.loadFont($fontExpr);
				$assignExpr;
				$autoFitCall;
			};
			exprUpdates.push({
				fieldName: fieldName,
				updateExpr: updateExpr,
				paramRefs: textParamRefs,
			});
		}
		final colorParamRefs = collectParamRefs(textDef.color);
		if (colorParamRefs.length > 0) {
			exprUpdates.push({
				fieldName: fieldName,
				updateExpr: macro bh.base.HeapsUtils.setTextColor($fieldRef, $colorExpr),
				paramRefs: colorParamRefs,
			});
		}

		// Track style color and font param refs for incremental updates
		if (textDef.styles != null) {
			for (style in textDef.styles) {
				final sNameExpr = macro $v{style.name};
				final sColorExpr:Expr = if (style.color != null) { final e = rvToExpr(style.color); macro ($e & 0xFFFFFF); } else macro null;
				final sFontExpr:Expr = if (style.fontName != null) rvToExpr(style.fontName) else macro null;
				// Collect all param refs from both color and font
				var styleRefs:Array<String> = [];
				if (style.color != null) styleRefs = styleRefs.concat(collectParamRefs(style.color));
				if (style.fontName != null) styleRefs = styleRefs.concat(collectParamRefs(style.fontName));
				if (styleRefs.length > 0) {
					exprUpdates.push({
						fieldName: fieldName,
						updateExpr: macro {
							final ht:h2d.HtmlText = cast $fieldRef;
							ht.defineHtmlTag($sNameExpr, $sColorExpr, $sFontExpr);
						},
						paramRefs: styleRefs,
					});
				}
			}
		}

		return {
			fieldType: macro :h2d.Text,
			createExprs: createExprs,
			isContainer: false,
			exprUpdates: exprUpdates,
			extraFields: extraFields.length > 0 ? extraFields : null,
		};
	}

	/** Mirrors `MultiAnimBuilder.ninePatchTiled`: the element's own word, else the programmable's
	 *  `settings { ninepatch => stretch | tile }` (the root of the node's parent chain), else the
	 *  element's default (`ninepatch()` tiles, a flow's `background:` stretches). */
	static function ninePatchTiled(node:Node, mode:Null<NinePatchMode>, elementDefaultTiled:Bool):Bool {
		if (mode == null) {
			var root = node;
			while (root.parent != null)
				root = root.parent;
			final setting = root.settings == null ? null : root.settings.get("ninepatch");
			if (setting != null) {
				switch setting.value {
					case RVString(w):
						switch w.toLowerCase() {
							case "stretch": mode = NPStretch;
							case "tile": mode = NPTile;
							default: Context.error('settings { ninepatch => $w }: expected stretch or tile', Context.currentPos());
						}
					default: Context.error('settings { ninepatch => … }: expected stretch or tile', Context.currentPos());
				}
			}
		}
		return switch mode {
			case null: elementDefaultTiled;
			case NPTile: true;
			case NPStretch: false;
		};
	}

	static function generateNinepatchCreate(node:Node, fieldName:String, sheet:ReferenceableValue, tilename:ReferenceableValue, width:ReferenceableValue, height:ReferenceableValue,
			mode:Null<NinePatchMode>, index:Null<ReferenceableValue>, fps:Null<ReferenceableValue>, pos:Position):CreateResult {
		final fieldRef = macro $p{["this", fieldName]};
		final sheetExpr = rvToExpr(sheet, true);
		final tileExpr = rvToExpr(tilename, true);
		final wExpr = rvToExpr(width);
		final hExpr = rvToExpr(height);
		final indexExpr = index == null ? macro 0 : rvToExprInt(index);
		final fpsExpr = fps == null ? macro 0.0 : rvToExpr(fps);
		final tiled = ninePatchTiled(node, mode, true);
		final exprUpdates:Array<{fieldName:String, updateExpr:Expr, paramRefs:Array<String>}> = [];

		final loadExpr = fps != null
			? macro this._pb.load9PatchAnimated(Std.string($sheetExpr), Std.string($tileExpr), $fpsExpr)
			: macro this._pb.load9Patch(Std.string($sheetExpr), Std.string($tileExpr), $indexExpr);
		final seekExpr = fps != null && index != null ? macro sg.seek($indexExpr) : macro {};
		final createExprs:Array<Expr> = [
			macro {
				final sg = $loadExpr;
				$seekExpr;
				sg.width = $wExpr;
				sg.height = $hExpr;
				bh.multianim.ProgrammableBuilder.setNinePatchMode(sg, $v{tiled});
				$fieldRef = sg;
			}
		];

		// The sheet, the cell and the frame: a change reloads the nine-patch and puts its tile and
		// borders on the grid that is drawn (as the builder's incremental path does).
		final srcRefs = collectParamRefs(sheet);
		for (r in collectParamRefs(tilename)) if (!srcRefs.contains(r)) srcRefs.push(r);
		if (index != null) for (r in collectParamRefs(index)) if (!srcRefs.contains(r)) srcRefs.push(r);
		if (srcRefs.length > 0) {
			final updateExpr = fps != null
				? macro {
					final fresh = this._pb.load9PatchAnimated(Std.string($sheetExpr), Std.string($tileExpr), $fpsExpr);
					final anim:bh.base.AnimatedScaleGrid = cast $fieldRef;
					anim.frames.resize(0);
					for (t in fresh.frames) anim.frames.push(t);
					anim.borderLeft = fresh.borderLeft;
					anim.borderRight = fresh.borderRight;
					anim.borderTop = fresh.borderTop;
					anim.borderBottom = fresh.borderBottom;
					anim.seek($indexExpr);
				}
				: macro {
					final fresh = this._pb.load9Patch(Std.string($sheetExpr), Std.string($tileExpr), $indexExpr);
					$fieldRef.borderLeft = fresh.borderLeft;
					$fieldRef.borderRight = fresh.borderRight;
					$fieldRef.borderTop = fresh.borderTop;
					$fieldRef.borderBottom = fresh.borderBottom;
					$fieldRef.tile = fresh.tile;
				};
			exprUpdates.push({fieldName: fieldName, updateExpr: updateExpr, paramRefs: srcRefs});
		}
		if (fps != null) {
			final fpsRefs = collectParamRefs(fps);
			if (fpsRefs.length > 0)
				exprUpdates.push({
					fieldName: fieldName,
					updateExpr: macro cast($fieldRef, bh.base.AnimatedScaleGrid).fps = $fpsExpr,
					paramRefs: fpsRefs,
				});
		}

		final wRefs = collectParamRefs(width);
		if (wRefs.length > 0) {
			exprUpdates.push({
				fieldName: fieldName,
				updateExpr: macro $fieldRef.width = $wExpr,
				paramRefs: wRefs,
			});
		}
		final hRefs = collectParamRefs(height);
		if (hRefs.length > 0) {
			exprUpdates.push({
				fieldName: fieldName,
				updateExpr: macro $fieldRef.height = $hExpr,
				paramRefs: hRefs,
			});
		}

		return {
			fieldType: macro :h2d.ScaleGrid,
			createExprs: createExprs,
			isContainer: true,
			exprUpdates: exprUpdates,
		};
	}

	/** Add a generated element/container field to its parent, honoring a declared
	 *  @layer(N) when the parent is an h2d.Layers. Mirrors the builder's addChild
	 *  closure (MultiAnimBuilder.build) — repeat/switch wrapper containers must go
	 *  through this too, or they land on the topmost existing layer. */
	static function emitAddToParent(parentRef:Expr, fieldRef:Expr, layer:Null<Int>):Expr {
		if (layer != null && layer != -1) {
			final layerVal:Int = layer;
			return macro {
				final layersParent = cast($parentRef, h2d.Layers);
				layersParent.add($fieldRef, $v{layerVal});
			};
		}
		return macro $parentRef.addChild($fieldRef);
	}

	static function flowAlignToExpr(align:MacroFlowAlign):Expr {
		return switch (align) {
			case MFALeft: macro h2d.Flow.FlowAlign.Left;
			case MFARight: macro h2d.Flow.FlowAlign.Right;
			case MFAMiddle: macro h2d.Flow.FlowAlign.Middle;
			case MFATop: macro h2d.Flow.FlowAlign.Top;
			case MFABottom: macro h2d.Flow.FlowAlign.Bottom;
		};
	}

	static function generateFlowCreate(node:Node, fieldName:String, maxWidth:Null<ReferenceableValue>, maxHeight:Null<ReferenceableValue>, minWidth:Null<ReferenceableValue>, minHeight:Null<ReferenceableValue>, lineHeight:Null<ReferenceableValue>, colWidth:Null<ReferenceableValue>, layout:Null<MacroFlowLayout>, paddingTop:Null<ReferenceableValue>, paddingBottom:Null<ReferenceableValue>, paddingLeft:Null<ReferenceableValue>, paddingRight:Null<ReferenceableValue>, horizontalSpacing:Null<ReferenceableValue>, verticalSpacing:Null<ReferenceableValue>, debug:Bool, multiline:Bool, bgSheet:Null<ReferenceableValue>, bgTile:Null<ReferenceableValue>, overflow:Null<MacroFlowOverflow>, fillWidth:Bool, fillHeight:Bool, reverse:Bool, hAlign:Null<MacroFlowAlign>, vAlign:Null<MacroFlowAlign>, bgMode:Null<NinePatchMode>, pos:Position):CreateResult {
		final fieldRef = macro $p{["this", fieldName]};
		final createExprs:Array<Expr> = [macro $fieldRef = new h2d.Flow()];
		final exprUpdatesLocal:Array<{fieldName:String, updateExpr:Expr, paramRefs:Array<String>}> = [];

		// Helper: emit ctor assignment for a scalar int prop, plus an exprUpdate entry when the
		// value references any programmable param. Mirrors the builder's per-scalar tracking in
		// MultiAnimBuilder.trackIncrementalExpressions case FLOW(...). The h2d.Flow sinks are
		// Int-typed, so the value must go through rvToExprInt (builder: resolveAsInteger).
		inline function trackScalar(rv:Null<ReferenceableValue>, assign:Expr -> Expr):Void {
			if (rv == null) return;
			final valueExpr = rvToExprInt(rv);
			createExprs.push(assign(valueExpr));
			final refs = collectParamRefs(rv);
			if (refs.length > 0) {
				exprUpdatesLocal.push({
					fieldName: fieldName,
					updateExpr: assign(valueExpr),
					paramRefs: refs,
				});
			}
		}

		trackScalar(maxWidth,   v -> macro $fieldRef.maxWidth = $v);
		trackScalar(maxHeight,  v -> macro $fieldRef.maxHeight = $v);
		trackScalar(minWidth,   v -> macro $fieldRef.minWidth = $v);
		trackScalar(minHeight,  v -> macro $fieldRef.minHeight = $v);
		trackScalar(lineHeight, v -> macro $fieldRef.lineHeight = $v);
		trackScalar(colWidth,   v -> macro $fieldRef.colWidth = $v);
		if (layout != null) {
			switch (layout) {
				case MFLHorizontal: createExprs.push(macro $fieldRef.layout = h2d.Flow.FlowLayout.Horizontal);
				case MFLVertical: createExprs.push(macro $fieldRef.layout = h2d.Flow.FlowLayout.Vertical);
				case MFLStack: createExprs.push(macro $fieldRef.layout = h2d.Flow.FlowLayout.Stack);
			}
		}
		trackScalar(paddingTop,        v -> macro $fieldRef.paddingTop = $v);
		trackScalar(paddingBottom,     v -> macro $fieldRef.paddingBottom = $v);
		trackScalar(paddingLeft,       v -> macro $fieldRef.paddingLeft = $v);
		trackScalar(paddingRight,      v -> macro $fieldRef.paddingRight = $v);
		trackScalar(horizontalSpacing, v -> macro $fieldRef.horizontalSpacing = $v);
		trackScalar(verticalSpacing,   v -> macro $fieldRef.verticalSpacing = $v);
		if (debug) createExprs.push(macro $fieldRef.debug = true);
		if (multiline) createExprs.push(macro $fieldRef.multiline = true);
		if (overflow != null) {
			switch (overflow) {
				case MFOExpand: createExprs.push(macro $fieldRef.overflow = h2d.Flow.FlowOverflow.Expand);
				case MFOLimit: createExprs.push(macro $fieldRef.overflow = h2d.Flow.FlowOverflow.Limit);
				case MFOScroll: createExprs.push(macro $fieldRef.overflow = h2d.Flow.FlowOverflow.Scroll);
				case MFOHidden: createExprs.push(macro $fieldRef.overflow = h2d.Flow.FlowOverflow.Hidden);
			}
		} else {
			createExprs.push(macro $fieldRef.overflow = h2d.Flow.FlowOverflow.Limit);
		}
		if (fillWidth) createExprs.push(macro $fieldRef.fillWidth = true);
		if (fillHeight) createExprs.push(macro $fieldRef.fillHeight = true);
		if (reverse) createExprs.push(macro $fieldRef.reverse = true);
		if (hAlign != null) createExprs.push(macro $fieldRef.horizontalAlign = ${flowAlignToExpr(hAlign)});
		if (vAlign != null) createExprs.push(macro $fieldRef.verticalAlign = ${flowAlignToExpr(vAlign)});
		if (bgSheet != null && bgTile != null) {
			final sheetExpr = rvToExpr(bgSheet, true);
			final tileExpr = rvToExpr(bgTile, true);
			createExprs.push(macro {
				final _bg = this._pb.load9Patch(Std.string($sheetExpr), Std.string($tileExpr));
				$fieldRef.borderLeft = _bg.borderLeft;
				$fieldRef.borderRight = _bg.borderRight;
				$fieldRef.borderTop = _bg.borderTop;
				$fieldRef.borderBottom = _bg.borderBottom;
				$fieldRef.backgroundTile = _bg.tile;
			});
			if (ninePatchTiled(node, bgMode, false))
				createExprs.push(macro @:privateAccess bh.multianim.ProgrammableBuilder.setNinePatchMode($fieldRef.background, true));
		}

		return {
			fieldType: macro :h2d.Flow,
			createExprs: createExprs,
			isContainer: true,
			exprUpdates: exprUpdatesLocal,
		};
	}

	static function generateSpacerCreate(node:Node, fieldName:String, width:Null<ReferenceableValue>, height:Null<ReferenceableValue>, pos:Position):CreateResult {
		final fieldRef = macro $p{["this", fieldName]};
		final createExprs:Array<Expr> = [macro $fieldRef = new h2d.Object()];

		// Flow properties will be set after addChild in processNode via spacerFlowEntries
		return {
			fieldType: macro :h2d.Object,
			createExprs: createExprs,
			isContainer: false,
			exprUpdates: [],
		};
	}

	// ==================== Condition/Visibility ====================

	/** Create a sentinel field and emit constructor code to add it before a conditional element. Returns sentinel field name, or null if not conditional. */
	static function createSentinelIfConditional(node:Node, parentField:String, fields:Array<Field>, ctorExprs:Array<Expr>, pos:Position):Null<String> {
		if (node.conditionals.match(NoConditional)) return null;
		final sentinelName = '_sentinel_' + (sentinelCounter++);
		fields.push(makeField(sentinelName, FVar(macro :h2d.Object, null), [APrivate], pos));
		final sentinelRef = macro $p{["this", sentinelName]};
		final parentRef = if (parentField != null) macro $p{["this", parentField]} else macro this;
		// Invisible so layout containers (h2d.Flow) skip the anchor — mirrors the builder's sentinel
		ctorExprs.push(macro {
			$sentinelRef = new h2d.Object();
			$sentinelRef.visible = false;
		});
		if (node.layer != -1) {
			final layerVal:Int = node.layer;
			ctorExprs.push(macro cast($parentRef, h2d.Layers).add($sentinelRef, $v{layerVal}));
		} else {
			ctorExprs.push(macro $parentRef.addChild($sentinelRef));
		}
		return sentinelName;
	}

	static function generateVisibilityCondition(node:Node, siblings:Array<{node:Node, fieldName:String}>, fieldName:String, pos:Position):Null<Expr> {
		return switch (node.conditionals) {
			case NoConditional: null;

			case Conditional(values, anyMode):
				condMapToExpr(values, anyMode);

			case ConditionalElse(values):
				// @else fires when the current chain's prior arms all missed — i.e. !prevSiblingMatched.
				// prev is reset by a fresh Conditional arm, so chain boundaries are respected naturally.
				final state = computeChainStateBefore(siblings);
				final priorNeg = macro !($e{state.prev});
				if (values != null) {
					final ownCond = condMapToExpr(values);
					macro($priorNeg && $ownCond);
				} else {
					priorNeg;
				}

			case ConditionalDefault:
				// @default fires when no Conditional/ConditionalElse arm across all preceding
				// chains matched — i.e. !anyConditionalSiblingMatched. Mirrors the builder.
				final state = computeChainStateBefore(siblings);
				macro !($e{state.any});
		};
	}

	/** Extract parameter names referenced by a node's conditionals (and prior siblings for @else/@default). */
	static function extractConditionalParamRefs(node:Node, siblings:Array<{node:Node, fieldName:String}>):Array<String> {
		final refs:Array<String> = [];
		switch (node.conditionals) {
			case NoConditional:
			case Conditional(values, _):
				addConditionRefs(values, refs);
			case ConditionalElse(values):
				// Collects from prior siblings too (since @else depends on them)
				for (sib in siblings) {
					switch (sib.node.conditionals) {
						case Conditional(sValues, _):
							addConditionRefs(sValues, refs);
						case ConditionalElse(sValues):
							if (sValues != null)
								addConditionRefs(sValues, refs);
						default:
					}
				}
				if (values != null)
					addConditionRefs(values, refs);
			case ConditionalDefault:
				for (sib in siblings) {
					switch (sib.node.conditionals) {
						case Conditional(sValues, _):
							addConditionRefs(sValues, refs);
						case ConditionalElse(sValues):
							if (sValues != null)
								addConditionRefs(sValues, refs);
						default:
					}
				}
		}
		return refs;
	}

	/** A condition's params: its keys and the params its values use (`@(hp >= $max)` is about `max`
	 *  too, so a transition declared on `max` animates the flip it causes — builder parity). */
	static function addConditionRefs(values:Map<String, ConditionalValues>, refs:Array<String>):Void {
		for (key => cv in values) {
			if (!refs.contains(key)) refs.push(key);
			collectConditionValueRefs(cv, refs);
		}
	}

	static function collectConditionValueRefs(cv:ConditionalValues, refs:Array<String>):Void {
		switch (cv) {
			case CoRange(from, to, _, _):
				if (from != null) collectParamRefsImpl(from, refs);
				if (to != null) collectParamRefsImpl(to, refs);
			case CoNot(inner):
				collectConditionValueRefs(inner, refs);
			case CoAnyOf(inner):
				for (v in inner) collectConditionValueRefs(v, refs);
			case CoTrue(expr):
				collectParamRefsImpl(expr, refs);
			default:
		}
	}

	/** Symbolically replay the builder's chain state machine across prior siblings,
	 *  returning expressions for `prevSiblingMatched` and `anyConditionalSiblingMatched`
	 *  AFTER the last sibling has been processed (i.e. the state seen by the next arm).
	 *
	 *  Mirrors `MultiAnimBuilder.resolveVisibilityForChildren`:
	 *    - Conditional(c):              prev = c,              any = any || c
	 *    - ConditionalElse(extras != null): prev = prev || extras, any = any || (!prev_before && extras)
	 *    - ConditionalElse(null) [bare]:    prev = true,        any = true
	 *    - ConditionalDefault:              prev = false,       any = false  (chain reset)
	 *    - NoConditional:                   prev = false,       any = false  (chain break)
	 *
	 *  Note: per the parser (commit that added terminal-chain rejection), bare @else and
	 *  @default are terminal — the next sibling must be Conditional or NoConditional, both
	 *  of which overwrite or reset state. So post-terminal state only needs to be safe as
	 *  a starting point for a fresh chain. */
	static function computeChainStateBefore(siblings:Array<{node:Node, fieldName:String}>):{prev:Expr, any:Expr} {
		var prev:Expr = macro false;
		var any:Expr = macro false;
		for (sib in siblings) {
			switch (sib.node.conditionals) {
				case NoConditional:
					prev = macro false;
					any = macro false;
				case Conditional(values, anyMode):
					final c = condMapToExpr(values, anyMode);
					any = macro($any || $c);
					prev = c;
				case ConditionalElse(values):
					if (values == null) {
						prev = macro true;
						any = macro true;
					} else {
						final c = condMapToExpr(values);
						final prevBefore = prev;
						any = macro($any || (!$prevBefore && $c));
						prev = macro($prevBefore || $c);
					}
				case ConditionalDefault:
					prev = macro false;
					any = macro false;
			}
		}
		return {prev: prev, any: any};
	}

	static function condMapToExpr(values:Map<String, ConditionalValues>, anyMode:Bool = false):Expr {
		var result:Expr = anyMode ? macro false : macro true;
		for (kv in values.keyValueIterator()) {
			final paramName:String = kv.key;
			final condVal:ConditionalValues = kv.value;
			final paramExpr = if (loopVarSubstitutions.exists(paramName)) {
				final val = loopVarSubstitutions.get(paramName);
				macro $v{val};
			} else if (runtimeLoopVars.exists(paramName)) {
				final rtName = runtimeLoopVars.get(paramName);
				macro $i{rtName};
			} else {
				macro $p{["this", "_" + paramName]};
			};
			final cond = condValueToExpr(condVal, paramExpr, paramName);
			if (anyMode)
				result = macro($result || $cond)
			else
				result = macro($result && $cond);
		}
		return result;
	}

	static function condValueToExpr(cv:ConditionalValues, paramExpr:Expr, paramName:String):Expr {
		return switch (cv) {
			case CoAny: macro true;

			case CoIndex(idx, _value):
				macro $paramExpr == $v{idx};

			case CoValue(val):
				macro $paramExpr == $v{val};

			case CoStringValue(s):
				macro $paramExpr == $v{s};

			case CoEnums(a):
				if (a.length == 1) {
					final val = enumValueToIndex(paramName, a[0]);
					macro $paramExpr == $v{val};
				} else {
					var result:Expr = macro false;
					for (enumVal in a) {
						final val = enumValueToIndex(paramName, enumVal);
						result = macro($result || $paramExpr == $v{val});
					}
					result;
				}

			case CoRange(from, to, fromExclusive, toExclusive):
				var result:Expr = macro true;
				if (from != null) {
					final fromExpr = rvToExpr(from);
					result = if (fromExclusive) macro($paramExpr > $fromExpr) else macro($paramExpr >= $fromExpr);
				}
				if (to != null) {
					final toExpr = rvToExpr(to);
					final toCond = if (toExclusive) macro($paramExpr < $toExpr) else macro($paramExpr <= $toExpr);
					result = macro($result && $toCond);
				}
				// An enum field outside its values (setParameter refuses one; a typed setter given
				// a stray index could hold it) matches no numeric arm, as in the builder.
				// Loop variables ($i in repeatable) are not in paramDefs — guard skipped.
				final pdef = paramDefs.get(paramName);
				if (pdef != null) switch pdef.type {
					case PPTEnum(_): result = macro($paramExpr != -2147483648 && $result);
					default:
				}
				result;

			case CoFlag(f):
				macro($paramExpr & $v{f} == $v{f});

			case CoNot(inner):
				final innerExpr = condValueToExpr(inner, paramExpr, paramName);
				macro !($innerExpr);

			case CoTrue(expr):
				// A comparison of loop variables and numbers: the loop variables are substituted
				// (unrolled) or the runtime loop's locals, as in any other expression (rvToExpr gives
				// a comparison as 1 or 0)
				final e = rvToExpr(expr);
				macro($e != 0);

			case CoAnyOf(values):
				if (values.length == 0) {
					macro false;
				} else {
					var result:Expr = condValueToExpr(values[0], paramExpr, paramName);
					for (i in 1...values.length) {
						final next = condValueToExpr(values[i], paramExpr, paramName);
						result = macro($result || $next);
					}
					result;
				}
		};
	}

	static function enumValueToIndex(paramName:String, value:String):Int {
		final def = paramDefs.get(paramName);
		if (def == null)
			return 0;
		switch (def.type) {
			case PPTEnum(values):
				for (i in 0...values.length) {
					if (values[i] == value)
						return i;
				}
			case PPTBool:
				return value == "true" ? 1 : 0;
			default:
		}
		return 0;
	}

	// ==================== Expression Translation ====================

	/** A named stateanim's point where it is drawn, of the fields its name has (one per `@()` arm):
	 *  ProgrammableBuilder.extraPointOf, as the builder's resolveExtraPointRef. */
	static function extraPointOfExpr(elementFields:Array<String>, pointNameExpr:Expr):Expr {
		final fields:Array<Expr> = [for (f in elementFields) macro (cast $p{["this", f]} : h2d.Object)];
		var inArm = elementFields.length > 1;
		for (f in elementFields)
			if (drawnConditionOf(f) != null)
				inArm = true;
		if (!inArm)
			return macro bh.multianim.ProgrammableBuilder.extraPointOf([$a{fields}], $pointNameExpr);
		// An arm hidden so far has its element only once the visibility pass made it: what reads the point runs
		// again after that pass (extraPointOfDrawn is what readsLateExt knows it by)
		extraPointLateUsed = true;
		lateExtUsed = true;
		// The one whose arm matches: before the visibility pass every arm's element is still in place
		var chosen:Expr = macro null;
		var i = elementFields.length - 1;
		while (i >= 0) {
			// with the conditions of every element it is in (an arm that is a container)
			final cond = drawnConditionOf(elementFields[i]);
			final fieldExpr = fields[i];
			chosen = cond != null ? macro($cond ? $fieldExpr : $chosen) : fieldExpr;
			i--;
		}
		return macro {
			final _drawn:Null<h2d.Object> = $chosen;
			bh.multianim.ProgrammableBuilder.extraPointOfDrawn(_drawn != null ? [_drawn] : [$a{fields}], $pointNameExpr, this);
		};
	}

	// A ref's argument expr, lowered by the TARGET param's declared type (builder parity: the
	// runtime's resolveRefArguments dispatches on the target's DefinitionType — e.g.
	// `label => $a + $b` into a string param CONCATENATES "1"+"2", it doesn't add). A string or
	// enum target takes text (an enum by its value's NAME, which the child's setParameter
	// accepts); every other value keeps its raw representation so non-string forwards avoid a
	// string round-trip on the forwarding hot path. The target is known at macro time when it is
	// this file's programmable named literally; another file's (`external(...)`), or one a
	// parameter names, is asked at runtime (`refArgumentIsText`) — the host's own programmable
	// of the same name is another programmable.
	static function dynamicRefForwardValueExpr(val:ReferenceableValue, targetNameExpr:Expr, forwardParamName:String,
			externalReference:Null<String>, ?targetProgrammable:String):Expr {
		if (externalReference == null && targetProgrammable != null && allParsedNodes != null) {
			final targetNode = allParsedNodes.get(targetProgrammable);
			if (targetNode != null) {
				switch (targetNode.type) {
					case PROGRAMMABLE(_, tparams, _) if (tparams != null):
						final tdef = tparams.get(forwardParamName);
						return switch tdef?.type {
							case PPTString | PPTEnum(_): rvToExpr(val, true);
							// An integer target truncates at each operation, as the builder's resolveAsInteger
							// (a value of numbers: text given to one is the child's to read, as before)
							case PPTInt | PPTUnsignedInt | PPTRange(_, _) | PPTFlags(_) | PPTHexDirection | PPTGridDirection if (isNumericRV(val)):
								rvToExprInt(val);
							default: rvToExpr(val, false);
						}
					default:
				}
			}
		}
		final textExpr = rvToExpr(val, true);
		final rawExpr = rvToExpr(val, false);
		final extExpr:Expr = externalReference != null ? macro $v{externalReference} : macro null;
		// An integer target truncates at each operation, as above; asked only for a value made of
		// numbers alone (an integer lowering of text would not compile), else the raw value as before
		if (isNumericRV(val)) {
			final intExpr = rvToExprInt(val);
			return macro {
				final _kind = this._pb.refArgumentKind($targetNameExpr, $v{forwardParamName}, $extExpr);
				_kind == bh.multianim.MultiAnimBuilder.REF_ARG_TEXT ? ($textExpr : Dynamic) : _kind == bh.multianim.MultiAnimBuilder.REF_ARG_INTEGER ? ($intExpr : Dynamic) : ($rawExpr : Dynamic);
			};
		}
		return macro(this._pb.refArgumentIsText($targetNameExpr, $v{forwardParamName}, $extExpr) ? ($textExpr : Dynamic) : ($rawExpr : Dynamic));
	}

	/** A value of numbers alone: number literals and numeric parameters, under arithmetic. */
	static function isNumericRV(rv:ReferenceableValue):Bool {
		return switch (rv) {
			case RVInteger(_) | RVFloat(_): true;
			case RVString(s): bh.multianim.ParseUtils.int32OrNull(s) != null;
			case RVReference(ref):
				final def = paramDefs.get(ref);
				def != null && (switch (def.type) {
					case PPTInt | PPTUnsignedInt | PPTFloat | PPTRange(_, _) | PPTFlags(_): true;
					default: false;
				});
			case RVParenthesis(e) | EUnaryOp(_, e): isNumericRV(e);
			case EBinop(_, a, b): isNumericRV(a) && isNumericRV(b);
			default: false;
		};
	}

	/**
	 * Integer-context expression generator — mirrors the runtime builder's
	 * `resolveAsInteger`, which truncates at EVERY node: the operands of `+`/`-`/`*`,
	 * the quotient of `/` and `div`, and the result of `%`. `rvToExpr` is a single
	 * float-valued resolver, so wrapping its result in one `Std.int()` truncates only
	 * once and diverges from the builder for compound expressions (e.g. `7/2*2` ->
	 * builder `Std.int(7/2)*2 = 6`, single-trunc `Std.int((7/2)*2) = 7`) and for
	 * `div`/`%` with non-integer operands. Used for integer coordinate args
	 * ($grid.pos, $hex.* offset/doubled/corner/edge) and the operands of `div`.
	 */
	static function rvToExprInt(rv:ReferenceableValue):Expr {
		if (rv == null)
			return macro 0;
		return switch (rv) {
			case RVInteger(i): macro $v{i};
			case RVFloat(f): macro $v{Std.int(f)};
			case RVString(s):
				// A number written where a string is parsed is kept as text (builder: stringToInt)
				final written = bh.multianim.ParseUtils.int32OrNull(s);
				if (written != null) {
					final n:Int = written;
					macro $v{n};
				} else macro Std.int(${rvToExpr(rv)});
			case RVParenthesis(e): rvToExprInt(e);
			case EBinop(_, _, _) | EUnaryOp(_, _) if (ReferenceableValueTools.hasFloatLiteral(rv)):
				// `$r * 0.8` where a whole number is wanted: worked out as a float, truncated once (builder: resolveAsInteger)
				macro Std.int(${rvToExpr(rv)});
			case EUnaryOp(_, e): macro -(${rvToExprInt(e)});
			case RVTernary(cond, ifTrue, ifFalse):
				final c = rvToExpr(cond);
				macro($c != 0 ? ${rvToExprInt(ifTrue)} : ${rvToExprInt(ifFalse)});
			case EBinop(op, e1, e2):
				final l = rvToExprInt(e1);
				final r = rvToExprInt(e2);
				switch (op) {
					case OpAdd: macro($l + $r);
					case OpSub: macro($l - $r);
					case OpMul: macro($l * $r);
					case OpDiv | OpIntegerDiv: macro Std.int($l / $r);
					case OpMod: macro Std.int($l % $r);
					case OpEq: macro($l == $r ? 1 : 0);
					case OpNotEq: macro($l != $r ? 1 : 0);
					case OpLess: macro($l < $r ? 1 : 0);
					case OpGreater: macro($l > $r ? 1 : 0);
					case OpLessEq: macro($l <= $r ? 1 : 0);
					case OpGreaterEq: macro($l >= $r ? 1 : 0);
				}
			case RVCallbacks(name, defaultValue):
				// Integer contexts route through the INT shim, which throws on CBRFloat
				// (builder parity: resolveAsInteger's handleCallback) — Std.int() around
				// the float shim would silently truncate instead.
				final nameExpr = rvToExpr(name);
				macro this._pb.resolveCallbackInt(Std.string($nameExpr), ${callbackIntDefaultExpr(defaultValue)});
			case RVCallbacksWithIndex(name, index, defaultValue):
				final nameExpr = rvToExpr(name);
				final indexExpr = rvToExprInt(index);
				macro this._pb.resolveCallbackWithIndexInt(Std.string($nameExpr), $indexExpr, ${callbackIntDefaultExpr(defaultValue)});
			default:
				// Leaf nodes (param refs, property/method access, array elements):
				// rvToExpr yields a float-valued expression; truncate once,
				// mirroring resolveAsInteger which wraps these leaves in Std.int.
				macro Std.int(${rvToExpr(rv)});
		}
	}

	/** Numeric lowering of a callback default for FLOAT contexts. Callback defaults
	 *  are parsed with parseStringOrReference, so literals arrive as RVString —
	 *  numeric-literal strings bake to their float value. Returns null when the
	 *  default is genuinely string-typed (caller falls back to the string shim). */
	static function callbackNumericDefaultExpr(defaultValue:Null<ReferenceableValue>):Null<Expr> {
		if (defaultValue == null)
			return macro 0.0;
		return switch (defaultValue) {
			case RVString(s):
				final f = Std.parseFloat(s);
				Math.isNaN(f) ? null : macro $v{f};
			case _:
				isStringRV(defaultValue) ? null : macro(${rvToExpr(defaultValue)} : Float);
		};
	}

	/** Integer lowering of a callback default for INT contexts (see
	 *  callbackNumericDefaultExpr for the RVString rationale). */
	static function callbackIntDefaultExpr(defaultValue:Null<ReferenceableValue>):Expr {
		if (defaultValue == null)
			return macro 0;
		return switch (defaultValue) {
			case RVString(s):
				final f = Std.parseFloat(s);
				Math.isNaN(f) ? macro 0 : macro $v{Std.int(f)};
			case _:
				rvToExprInt(defaultValue);
		};
	}

	static function rvToExpr(rv:ReferenceableValue, forString:Bool = false):Expr {
		if (rv == null)
			return macro 0;

		return switch (rv) {
			case RVInteger(i):
				forString ? macro $v{Std.string(i)} : macro $v{i};
			case RVFloat(f):
				forString ? macro $v{Std.string(f)} : macro $v{f};
			case RVString(s):
				macro $v{s};
			case RVReference(ref):
				// Check loop variable substitutions first (for repeat unrolling)
				if (loopVarSubstitutions.exists(ref)) {
					final val = loopVarSubstitutions.get(ref);
					if (forString) macro $v{Std.string(val)} else macro $v{val};
				} else if (runtimeLoopVars.exists(ref)) {
					final rtName = runtimeLoopVars.get(ref);
					if (forString) macro Std.string($i{rtName}) else macro $i{rtName};
				} else if (finalVarExprs.exists(ref)) {
					rvToExpr(finalVarExprs.get(ref), forString);
				} else {
					final fieldExpr = macro $p{["this", "_" + ref]};
					if (forString) {
						// enumToStringExpr only rewrites PPTEnum -> names[_field]; for every
						// other param type it returns fieldExpr unchanged, so wrap with
						// Std.string() when the call site expects a String.
						final def = paramDefs.get(ref);
						final isEnum = def != null && (switch (def.type) { case PPTEnum(_): true; default: false; });
						if (isEnum) enumToStringExpr(ref, fieldExpr) else macro Std.string($fieldExpr);
					} else {
						fieldExpr;
					}
				}
			case EBinop(op, e1, e2):
				// Arithmetic ops (OpSub/Mul/Div/Mod/IntegerDiv) must never propagate forString
				// into operands — that would turn `$i * 2` into `Std.string(_rt_i) * 2` (type
				// error) instead of `Std.string(_rt_i * 2)`. Compute numerically, then
				// stringify the result.
				//
				// OpAdd is special: runtime `resolveAsString` defines bare `$a + $b` in string
				// context as concatenation (matching runtime.MultiAnimBuilder.resolveAsString
				// EBinop(OpAdd) case). For arithmetic addition, users wrap in parens: `($a + $b)`.
				// Propagate forString into OpAdd operands so Haxe's String + String concatenates.
				if (op == OpAdd) {
					final left = rvToExpr(e1, forString);
					final right = rvToExpr(e2, forString);
					macro($left + $right);
				} else if (forString && (op == OpSub || op == OpMul || op == OpDiv || op == OpMod || op == OpIntegerDiv)) {
					// Where a string is wanted the builder works arithmetic out as an integer
					// (resolveAsString: '' + resolveAsInteger): each operand truncated first, a
					// number written out, kept there as the text "2", read as one.
					macro Std.string(${rvToExprInt(rv)});
				} else {
					final left = rvToExpr(e1, false);
					final right = rvToExpr(e2, false);
					final result = switch (op) {
						case OpAdd: throw "unreachable"; // handled above
						case OpSub: macro($left - $right);
						case OpMul: macro($left * $right);
						case OpDiv: macro($left / $right);
						// `div` integerizes its operands BEFORE dividing, matching the builder's
						// resolveAsNumber/resolveAsInteger OpIntegerDiv (Std.int(resolveAsInteger(e1)
						// / resolveAsInteger(e2))). Using the float operands here would compute
						// Std.int(9.0/2.5)=3 instead of Std.int(9/2)=4.
						case OpIntegerDiv: macro Std.int(${rvToExprInt(e1)} / ${rvToExprInt(e2)});
						case OpMod: macro($left % $right);
						// The builder's resolveAsBool evaluates == / != as STRING equality (enum
						// params compared by value NAME). Numeric `_field == "hover"` would be an
						// Int == String compile error for an enum/string operand. When either side
						// is a string or enum reference, compare with forString=true operands —
						// rvToExpr routes enum refs through their names[] lookup (enumToStringExpr)
						// and wraps the rest in Std.string, matching the builder. Pure-numeric
						// operands keep the numeric comparison (same boolean result either way).
						// A bool word against a number (a bool param is 1/0) is 1 or 0: the
						// builder's boolWordValue
						case OpEq if (boolWordValue(e1, e2) >= 0):
							macro(${rvToExpr(e2, false)} == $v{boolWordValue(e1, e2)} ? 1 : 0);
						case OpEq if (boolWordValue(e2, e1) >= 0):
							macro($left == $v{boolWordValue(e2, e1)} ? 1 : 0);
						case OpNotEq if (boolWordValue(e1, e2) >= 0):
							macro(${rvToExpr(e2, false)} != $v{boolWordValue(e1, e2)} ? 1 : 0);
						case OpNotEq if (boolWordValue(e2, e1) >= 0):
							macro($left != $v{boolWordValue(e2, e1)} ? 1 : 0);
						case OpEq:
							if (isStringOrEnumRV(e1) || isStringOrEnumRV(e2))
								macro(${rvToExpr(e1, true)} == ${rvToExpr(e2, true)} ? 1 : 0);
							else macro($left == $right ? 1 : 0);
						case OpNotEq:
							if (isStringOrEnumRV(e1) || isStringOrEnumRV(e2))
								macro(${rvToExpr(e1, true)} != ${rvToExpr(e2, true)} ? 1 : 0);
							else macro($left != $right ? 1 : 0);
						case OpLess: macro($left < $right ? 1 : 0);
						case OpGreater: macro($left > $right ? 1 : 0);
						case OpLessEq: macro($left <= $right ? 1 : 0);
						case OpGreaterEq: macro($left >= $right ? 1 : 0);
					};
					forString ? macro Std.string($result) : result;
				}
			case EUnaryOp(_, inner) if (forString && isTextOperandRV(inner)):
				// Minus before text, where text is wanted: written before it (builder resolveAsString)
				macro "-" + ${rvToExpr(inner, true)};
			case EUnaryOp(_op, inner):
				// Unary minus is arithmetic — compute numerically, then stringify if needed.
				final innerExpr = rvToExpr(inner, false);
				final result = macro -($innerExpr);
				forString ? macro Std.string($result) : result;
			case RVParenthesis(e) if (forString && textMeetsNumber(e)):
				// Text in arithmetic with numbers (`${$n + 2}`, n a string): the builder works it out as
				// a number, the text read as one ("40" + 2 is 42), and joins it when that fails ("abc" +
				// 2 is "abc2"; resolveAsString's RVParenthesis on not_a_number). NaN stands for that.
				final num = textNumberExpr(e);
				final joined = rvToExpr(e, true);
				macro {
					final __textNum:Float = $num;
					Math.isNaN(__textNum) ? $joined : bh.multianim.ProgrammableBuilder.numberText(__textNum);
				};
			case RVParenthesis(e) if (forString && hasTextExtOut(e)):
				// An ext's output that is no number (a list of names, a size): worked out as a number, and its
				// text taken when that is refused, as the builder's RVParenthesis does on not_a_number
				final num = rvToExpr(e, false);
				final joined = rvToExpr(e, true);
				macro(try bh.multianim.ProgrammableBuilder.numberText($num) catch (_err:bh.multianim.BuilderError) {
					if (_err.code != "not_a_number") throw _err;
					$joined;
				});
			case RVParenthesis(e):
				// Parentheses force arithmetic evaluation (mirrors runtime RVParenthesis case:
				// "${value + 10} produces 87 not 7710"). Recurse with forString=false so inner
				// EBinop/EUnaryOp use arithmetic, then stringify the final result.
				final inner = rvToExpr(e, false);
				final result = macro($inner);
				forString ? macro Std.string($result) : result;
			case RVTernary(condition, ifTrue, ifFalse):
				final condE = rvToExpr(condition);
				final trueE = rvToExpr(ifTrue, forString);
				final falseE = rvToExpr(ifFalse, forString);
				macro($condE != 0 ? $trueE : $falseE);
			case RVCallbacks(name, defaultValue):
				// String contexts (forString or a genuinely string-typed default) resolve
				// through the string shim. Numeric contexts resolve through the FLOAT shim
				// (builder parity: resolveAsNumber accepts CBRFloat); note callback defaults
				// are parsed with parseStringOrReference, so a literal `= 0` arrives as
				// RVString("0") and must be recognized as numeric here — the string shim
				// would feed a String into Float sinks and break generated-code compilation.
				final nameExpr = rvToExpr(name);
				final numDef = forString ? null : callbackNumericDefaultExpr(defaultValue);
				if (numDef == null) {
					final defStr = defaultValue != null ? rvToExpr(defaultValue, true) : macro "";
					macro this._pb.resolveCallback(Std.string($nameExpr), $defStr);
				} else {
					macro this._pb.resolveCallbackFloat(Std.string($nameExpr), $numDef);
				}
			case RVCallbacksWithIndex(name, index, defaultValue):
				final nameExpr = rvToExpr(name);
				final indexExpr = rvToExprInt(index);
				final numDef = forString ? null : callbackNumericDefaultExpr(defaultValue);
				if (numDef == null) {
					final defStr = defaultValue != null ? rvToExpr(defaultValue, true) : macro "";
					macro this._pb.resolveCallbackWithIndex(Std.string($nameExpr), $indexExpr, $defStr);
				} else {
					macro this._pb.resolveCallbackWithIndexFloat(Std.string($nameExpr), $indexExpr, $numDef);
				}
			// Palette and array indices are whole numbers, truncated as the builder's resolveAsInteger (CG-31)
			case RVColorXY(externalReference, name, x, y):
				final nameExpr = macro $v{name};
				final xExpr = rvToExprInt(x);
				final yExpr = rvToExprInt(y);
				final extExpr:Expr = externalReference != null ? macro $v{externalReference} : macro null;
				macro this._pb.getPaletteColor2D($nameExpr, $xExpr, $yExpr, $extExpr);
			case RVColor(externalReference, name, index):
				final nameExpr = macro $v{name};
				final indexExpr = rvToExprInt(index);
				final extExpr:Expr = externalReference != null ? macro $v{externalReference} : macro null;
				macro this._pb.getPaletteColorByIndex($nameExpr, $indexExpr, $extExpr);
			case RVElementOfArray(arrayRef, index):
				final indexExpr = rvToExprInt(index);
				if (runtimeLoopVars.exists(arrayRef)) {
					final rtName = runtimeLoopVars.get(arrayRef);
					macro $i{rtName};
				} else {
					final arrayFieldRef = macro $p{["this", "_" + arrayRef]};
					macro bh.multianim.ProgrammableBuilder.arrayElementAt($arrayFieldRef, $indexExpr);
				}
			case RVPropertyAccess(ref, property):
				// Try static resolution first
				final staticVal = resolveRVStatic(rv);
				if (staticVal != null) {
					macro $v{staticVal};
				} else {
					// Runtime properties
					switch (ref) {
						case "ctx":
							switch (property) {
								// getScene() is null while the generated ctor runs — resolve through the
								// helper (live scene, else injected factory scene, else structured error).
								case "width": macro bh.multianim.ProgrammableBuilder.ctxSceneWidth(this, this._pb);
								case "height": macro bh.multianim.ProgrammableBuilder.ctxSceneHeight(this, this._pb);
								default:
									Context.error('Unknown context property: $$ctx.$property', Context.currentPos());
									macro 0;
							}
						default:
							Context.error('Cannot resolve property access $$ref.$property at runtime', Context.currentPos());
							macro 0;
					}
				}
			case RVMethodCall(ref, method, args):
				switch (ref) {
					case "ctx":
						switch (method) {
							case "random":
								if (args.length == 2) {
									// Std.random takes Int; the builder truncates each arg per
									// node (resolveAsInteger), so float args must go through
									// rvToExprInt here too.
									final minExpr = rvToExprInt(args[0]);
									final maxExpr = rvToExprInt(args[1]);
									macro $minExpr + Std.random($maxExpr - $minExpr);
								} else {
									Context.error('$$ctx.random() requires 2 arguments (min, max)', Context.currentPos());
									macro 0;
								}
							case "font":
								Context.error('$$ctx.font() must be followed by .lineHeight, .baseLine, .capTop, .capHeight, .xHeight or .descent', Context.currentPos());
								macro 0;
							default:
								Context.error('Unknown context method: $$ctx.$method()', Context.currentPos());
								macro 0;
						}
					default:
						if (method == "out" && extNames.exists(ref) && args.length == 1) {
							// $hero.out("duration"): a settled output of the ext named hero
							final hostExpr = extHostExpr(ref, Context.currentPos());
							final outName = rvToExpr(args[0], true);
							forString ? macro bh.multianim.Extensions.outText($hostExpr, $outName) : macro bh.multianim.Extensions.outNumber($hostExpr, $outName);
						} else {
							Context.error('Cannot resolve method call $$ref.$method() in expression context — use .x or .y to extract coordinates', Context.currentPos());
							macro 0;
						}
				}
			case RVChainedMethodCall(base, property, _):
				if (property == "lineHeight" || property == "baseLine" || property == "capTop" || property == "capHeight" || property == "xHeight" || property == "descent") {
					// Font property access: $ctx.font("name").lineHeight / .baseLine / .capTop / .capHeight
					// (capTop/capHeight through FontManager, as the builder does, so both give the same value)
					switch (base) {
						case RVMethodCall(ref, method, args):
							if (ref == "ctx" && method == "font" && args.length == 1) {
								final fontNameExpr = rvToExpr(args[0]);
								switch (property) {
									case "lineHeight": macro this._pb.loadFont($fontNameExpr).lineHeight;
									case "baseLine": macro this._pb.loadFont($fontNameExpr).baseLine;
									case "capTop": macro bh.base.FontManager.capTop(this._pb.loadFont($fontNameExpr));
									case "xHeight": macro bh.base.FontManager.xHeight(this._pb.loadFont($fontNameExpr));
									case "descent": macro bh.base.FontManager.descent(this._pb.loadFont($fontNameExpr));
									default: macro bh.base.FontManager.capHeight(this._pb.loadFont($fontNameExpr));
								}
							} else {
								Context.error('$$ctx.font("name") is required for .$property access', Context.currentPos());
								macro 0;
							}
						default:
							Context.error('Unsupported base expression for .$property — use $$ctx.font("name").$property', Context.currentPos());
							macro 0;
					}
				} else if (property != "x" && property != "y") {
					Context.error('Unsupported chained property .$property — only .x, .y, .lineHeight, .baseLine, .capTop, .capHeight, .xHeight, .descent are supported', Context.currentPos());
					macro 0;
				} else {
					// Try static resolution first
					final staticVal = resolveRVStatic(rv);
					if (staticVal != null) {
						macro $v{staticVal};
					} else {
						// Generate runtime expression
						switch (base) {
							case RVMethodCall(ref, method, args):
								resolveMethodCallToRuntimeComponentExpr(ref, method, args, property);
							default:
								// A longer chain ($hex.cube(…).hexCorner(…)): the coordinate path's point
								final coord = bh.multianim.CoordinateSystems.CoordinateChains.ofChain(base);
								if (coord == null) {
									Context.error('Unsupported base expression for .$property extraction', Context.currentPos());
									macro 0;
								} else {
									final xy = coordsToXYExprs(coord, Context.currentPos(), currentProcessingNode);
									property == "x" ? xy.x : xy.y;
								}
						}
					}
				}
			case RVArray(_), RVArrayReference(_):
				Context.error('Array values are not supported in expression context — use repeatable() with array iterator instead', Context.currentPos());
				macro 0;
		};
	}

	/** For enum params in string context, generate a lookup: ["idle","hover",...][this._status].
	 *  For non-enum params, return the expression unchanged. */
	static function enumToStringExpr(ref:String, fieldExpr:Expr):Expr {
		final def = paramDefs.get(ref);
		if (def != null) {
			switch (def.type) {
				case PPTEnum(values):
					final namesExprs = values.map(v -> macro $v{v});
					final namesArray:Expr = {expr: EArrayDecl(namesExprs), pos: Context.currentPos()};
					return macro $namesArray[$fieldExpr];
				default:
			}
		}
		return fieldExpr;
	}

	static function collectParamRefs(rv:ReferenceableValue):Array<String> {
		final refs:Array<String> = [];
		collectParamRefsImpl(rv, refs);
		return refs;
	}

	static function collectParamRefsImpl(rv:ReferenceableValue, refs:Array<String>):Void {
		if (rv == null)
			return;

		switch (rv) {
			case RVReference(ref):
				if (finalVarExprs.exists(ref))
					collectParamRefsImpl(finalVarExprs.get(ref), refs)
				else if (paramDefs.exists(ref) && !loopVarSubstitutions.exists(ref) && !refs.contains(ref))
					refs.push(ref);
			case EBinop(_op, e1, e2):
				collectParamRefsImpl(e1, refs);
				collectParamRefsImpl(e2, refs);
			case EUnaryOp(_op, e):
				collectParamRefsImpl(e, refs);
			case RVParenthesis(e):
				collectParamRefsImpl(e, refs);
			case RVTernary(cond, ifTrue, ifFalse):
				collectParamRefsImpl(cond, refs);
				collectParamRefsImpl(ifTrue, refs);
				collectParamRefsImpl(ifFalse, refs);
			case RVCallbacks(name, defaultValue):
				collectParamRefsImpl(name, refs);
				collectParamRefsImpl(defaultValue, refs);
			case RVCallbacksWithIndex(name, index, defaultValue):
				collectParamRefsImpl(name, refs);
				collectParamRefsImpl(index, refs);
				collectParamRefsImpl(defaultValue, refs);
			case RVMethodCall(ref, method, args):
				// $hero.out(…) / $hero.point(…) / $player.extraPoint(…): the params that decide what is read of the element
				if (method == "out" || method == "point" || method == "extraPoint")
					addExtFeeds(ref, refs);
				for (a in args) collectParamRefsImpl(a, refs);
			case RVChainedMethodCall(base, _, args):
				collectParamRefsImpl(base, refs);
				for (a in args) collectParamRefsImpl(a, refs);
			// Mirrors the builder's collectParamRefs (BLD-2): without these arms
			// palette/array lookups collect no refs and setParameter never re-fires them.
			case RVElementOfArray(arrayRef, index):
				if (finalVarExprs.exists(arrayRef))
					collectParamRefsImpl(finalVarExprs.get(arrayRef), refs)
				else if (paramDefs.exists(arrayRef) && !loopVarSubstitutions.exists(arrayRef) && !refs.contains(arrayRef))
					refs.push(arrayRef);
				collectParamRefsImpl(index, refs);
			case RVColor(_, _, index):
				collectParamRefsImpl(index, refs);
			case RVColorXY(_, _, x, y):
				collectParamRefsImpl(x, refs);
				collectParamRefsImpl(y, refs);
			case RVArray(refArr):
				for (e in refArr) collectParamRefsImpl(e, refs);
			default:
		}
	}

	static function collectTileSourceParamRefs(ts:TileSource):Array<String> {
		final refs:Array<String> = [];
		switch (ts) {
			case TSFile(filename): collectParamRefsImpl(filename, refs);
			case TSSheet(sheet, name): collectParamRefsImpl(sheet, refs); collectParamRefsImpl(name, refs);
			case TSSheetWithIndex(sheet, name, index): collectParamRefsImpl(sheet, refs); collectParamRefsImpl(name, refs); collectParamRefsImpl(index, refs);
			case TSGenerated(type):
				switch (type) {
					case SolidColor(w, h, color): collectParamRefsImpl(w, refs); collectParamRefsImpl(h, refs); collectParamRefsImpl(color, refs);
					case Cross(w, h, color, thickness):
						collectParamRefsImpl(w, refs); collectParamRefsImpl(h, refs);
						collectParamRefsImpl(color, refs); collectParamRefsImpl(thickness, refs);
					case SolidColorWithText(w, h, color, text, textColor, font):
						collectParamRefsImpl(w, refs); collectParamRefsImpl(h, refs); collectParamRefsImpl(color, refs);
						collectParamRefsImpl(text, refs); collectParamRefsImpl(textColor, refs); collectParamRefsImpl(font, refs);
					case ShaderGround(_, w, h, args):
						collectParamRefsImpl(w, refs); collectParamRefsImpl(h, refs);
						for (a in args) collectParamRefsImpl(a.value, refs);
					case AutotileRef(autotileName, index):
						collectParamRefsImpl(autotileName, refs); collectParamRefsImpl(index, refs);
					case AutotileRegionSheet(autotileName, scale, font, fontColor):
						collectParamRefsImpl(autotileName, refs); collectParamRefsImpl(scale, refs);
						collectParamRefsImpl(font, refs); collectParamRefsImpl(fontColor, refs);
				}
			case TSReference(ref):
				if (paramDefs != null && paramDefs.exists(ref) && !loopVarSubstitutions.exists(ref) && !refs.contains(ref))
					refs.push(ref);
			case TSPivot(_, _, inner):
				final innerRefs = collectTileSourceParamRefs(inner);
				for (r in innerRefs) if (!refs.contains(r)) refs.push(r);
			default:
		}
		return refs;
	}

	static function collectCoordinateParamRefs(coord:Coordinates, refs:Array<String>):Void {
		if (coord == null) return;
		switch coord {
			case ZERO:
			case OFFSET(x, y): collectParamRefsImpl(x, refs); collectParamRefsImpl(y, refs);
			case LAYOUT(_, index): if (index != null) collectParamRefsImpl(index, refs);
			case SELECTED_GRID_POSITION(x, y): collectParamRefsImpl(x, refs); collectParamRefsImpl(y, refs);
			case SELECTED_HEX_CUBE(q, r, s): collectParamRefsImpl(q, refs); collectParamRefsImpl(r, refs); collectParamRefsImpl(s, refs);
			case SELECTED_HEX_OFFSET(col, row, _): collectParamRefsImpl(col, refs); collectParamRefsImpl(row, refs);
			case SELECTED_HEX_DOUBLED(col, row): collectParamRefsImpl(col, refs); collectParamRefsImpl(row, refs);
			case SELECTED_HEX_PIXEL(x, y): collectParamRefsImpl(x, refs); collectParamRefsImpl(y, refs);
			case SELECTED_HEX_CORNER(count, factor): collectParamRefsImpl(count, refs); collectParamRefsImpl(factor, refs);
			case SELECTED_HEX_EDGE(dir, factor): collectParamRefsImpl(dir, refs); collectParamRefsImpl(factor, refs);
			case SELECTED_HEX_CELL_CORNER(cell, cornerIndex, factor):
				collectCoordinateParamRefs(cell, refs); collectParamRefsImpl(cornerIndex, refs); collectParamRefsImpl(factor, refs);
			case SELECTED_HEX_CELL_EDGE(cell, direction, factor):
				collectCoordinateParamRefs(cell, refs); collectParamRefsImpl(direction, refs); collectParamRefsImpl(factor, refs);
			case NAMED_COORD(_, c): collectCoordinateParamRefs(c, refs);
			case WITH_OFFSET(base, offX, offY):
				collectCoordinateParamRefs(base, refs); collectParamRefsImpl(offX, refs); collectParamRefsImpl(offY, refs);
			case EXTRA_POINT_REF(elementName, _, fallback):
				addExtFeeds(elementName, refs);
				if (fallback != null) collectCoordinateParamRefs(fallback, refs);
			case EXTRA_POINT_ANIM(_, _, _, selector, fallback):
				if (selector != null) for (_ => v in selector) collectParamRefsImpl(v, refs);
				if (fallback != null) collectCoordinateParamRefs(fallback, refs);
			case EXT_POINT(elementName, _):
				addExtFeeds(elementName, refs);
		}
	}

	static function collectGraphicsStyleParamRefs(style:GraphicsStyle, refs:Array<String>):Void {
		switch style {
			case GSLineWidth(lw): collectParamRefsImpl(lw, refs);
			case GSFilled:
		}
	}

	static function collectGraphicsElementParamRefs(element:GraphicsElement, refs:Array<String>):Void {
		switch element {
			case GERect(color, style, width, height):
				collectParamRefsImpl(color, refs); collectParamRefsImpl(width, refs); collectParamRefsImpl(height, refs);
				collectGraphicsStyleParamRefs(style, refs);
			case GEPolygon(color, style, points):
				collectParamRefsImpl(color, refs); collectGraphicsStyleParamRefs(style, refs);
				for (p in points) collectCoordinateParamRefs(p, refs);
			case GECircle(color, style, radius):
				collectParamRefsImpl(color, refs); collectParamRefsImpl(radius, refs);
				collectGraphicsStyleParamRefs(style, refs);
			case GEEllipse(color, style, width, height):
				collectParamRefsImpl(color, refs); collectParamRefsImpl(width, refs); collectParamRefsImpl(height, refs);
				collectGraphicsStyleParamRefs(style, refs);
			case GEArc(color, style, radius, startAngle, arcAngle):
				collectParamRefsImpl(color, refs); collectParamRefsImpl(radius, refs);
				collectParamRefsImpl(startAngle, refs); collectParamRefsImpl(arcAngle, refs);
				collectGraphicsStyleParamRefs(style, refs);
			case GERoundRect(color, style, width, height, radius):
				collectParamRefsImpl(color, refs); collectParamRefsImpl(width, refs); collectParamRefsImpl(height, refs);
				collectParamRefsImpl(radius, refs); collectGraphicsStyleParamRefs(style, refs);
			case GELine(color, lineWidth, start, end):
				collectParamRefsImpl(color, refs); collectParamRefsImpl(lineWidth, refs);
				collectCoordinateParamRefs(start, refs); collectCoordinateParamRefs(end, refs);
		}
	}

	/** Record refs as incremental-unsupported so setter/dispatcher can throw at runtime. */
	static function recordUntrackedParams(refs:Array<String>, reason:String):Void {
		for (r in refs) {
			var list = untrackedParamRefs.get(r);
			if (list == null) {
				list = [];
				untrackedParamRefs.set(r, list);
			}
			if (list.indexOf(reason) < 0) list.push(reason);
		}
	}

	static function collectPixelShapesParamRefs(shapes:Array<PixelShapes>, refs:Array<String>):Void {
		for (s in shapes) {
			switch s {
				case LINE(line):
					collectCoordinateParamRefs(line.start, refs);
					collectCoordinateParamRefs(line.end, refs);
					collectParamRefsImpl(line.color, refs);
				case RECT(rect) | FILLED_RECT(rect):
					collectCoordinateParamRefs(rect.start, refs);
					collectParamRefsImpl(rect.width, refs);
					collectParamRefsImpl(rect.height, refs);
					collectParamRefsImpl(rect.color, refs);
				case PIXEL(pixel):
					collectCoordinateParamRefs(pixel.pos, refs);
					collectParamRefsImpl(pixel.color, refs);
			}
		}
	}

	/** Bool value of an SVTBool setting / interactive metadata entry. An untyped `key => true`
	 *  infers the bool type but keeps its literal as RVString("true"), so `"true" != 0` would not
	 *  compile; bake the literal like the builder's resolveAsBool RVString arm (the same words as
	 *  MultiAnimParser.tryStringToBool, which is not available in macro context).
	 *  Typed `key:bool => ...` arrives as RVInteger(1/0) or a reference and compares to 0. */
	static function settingBoolExpr(rv:ReferenceableValue):Expr {
		switch (rv) {
			case RVString(s):
				switch (s.toLowerCase()) {
					case "true" | "yes" | "1": return macro true;
					case "false" | "no" | "0": return macro false;
					default:
				}
			default:
		}
		final v = rvToExpr(rv);
		return macro $v != 0;
	}

	// ==================== Node Settings ====================

	/** Convert a node's settings (walking parent chain) to a ResolvedSettings expression */
	static function nodeSettingsToExpr(node:Node):Expr {
		// Collect settings walking up the parent chain (same logic as MultiAnimBuilder.resolveSettings)
		var merged:Null<Map<String, MultiAnimParser.ParsedSettingValue>> = null;
		var current = node;
		while (current != null) {
			if (current.settings != null) {
				if (merged == null)
					merged = current.settings.copy();
				else {
					for (key => value in current.settings) {
						if (!merged.exists(key))
							merged[key] = value;
					}
				}
			}
			current = current.parent;
		}
		if (merged == null)
			return macro null;

		final entries:Array<Expr> = [];
		for (key => sv in merged) {
			final keyExpr = macro $v{key};
			final valExpr:Expr = switch sv.type {
				case SVTInt: final v = rvToExpr(sv.value); macro bh.multianim.MultiAnimParser.SettingValue.RSVInt($v);
				case SVTFloat: final v = rvToExpr(sv.value); macro bh.multianim.MultiAnimParser.SettingValue.RSVFloat($v);
				case SVTString: final v = rvToExpr(sv.value, true); macro bh.multianim.MultiAnimParser.SettingValue.RSVString($v);
				case SVTColor: final v = rvToExpr(sv.value); macro bh.multianim.MultiAnimParser.SettingValue.RSVColor($v);
				case SVTBool: final v = settingBoolExpr(sv.value); macro bh.multianim.MultiAnimParser.SettingValue.RSVBool($v);
			};
			entries.push(macro m.set($keyExpr, $valExpr));
		}
		final setBlock:Expr = {expr: EBlock(entries), pos: Context.currentPos()};
		return macro {
			var m = new Map<String, bh.multianim.MultiAnimParser.SettingValue>();
			$setBlock;
			m;
		};
	}

	// ==================== Tile Source ====================

	static function tileSourceToExpr(ts:TileSource):Expr {
		return switch (ts) {
			// Names are strings (an enum by its value's name, a number written out) and an index a
			// whole number truncated as the builder's resolveAsInteger does (CG-25)
			case TSFile(filename):
				final fnExpr = rvToExpr(filename, true);
				macro this._pb.loadTileFile($fnExpr);
			case TSSheet(sheet, name):
				final sheetExpr = rvToExpr(sheet, true);
				final nameExpr = rvToExpr(name, true);
				macro this._pb.loadTile($sheetExpr, $nameExpr);
			case TSSheetWithIndex(sheet, name, index):
				final sheetExpr = rvToExpr(sheet, true);
				final nameExpr = rvToExpr(name, true);
				final indexExpr = rvToExprInt(index);
				macro this._pb.loadTileWithIndex($sheetExpr, $nameExpr, $indexExpr);
			case TSGenerated(genType):
				switch (genType) {
					case SolidColor(w, h, color):
						// Dims are integer contexts — per-node truncation (rvToExprInt)
						// mirrors the builder's resolveAsInteger.
						final wExpr = rvToExprInt(w);
						final hExpr = rvToExprInt(h);
						final cExpr = rvToExpr(color);
						macro bh.base.HeapsUtils.colorTile($cExpr, $wExpr, $hExpr);
					case Cross(w, h, color, thickness):
						final wExpr = rvToExprInt(w);
						final hExpr = rvToExprInt(h);
						final cExpr = rvToExpr(color);
						final tExpr = rvToExprInt(thickness);
						macro bh.base.HeapsUtils.crossTile($cExpr, $wExpr, $hExpr, $tExpr);
					case SolidColorWithText(w, h, color, text, textColor, font):
						final wExpr = rvToExprInt(w);
						final hExpr = rvToExprInt(h);
						final cExpr = rvToExpr(color);
						final textExpr = rvToExpr(text);
						final tcExpr = rvToExpr(textColor);
						final fontExpr = rvToExpr(font);
						macro {
							var c:Int = $cExpr;
							if (c >>> 24 == 0) c |= 0xFF000000;
							var tc:Int = $tcExpr;
							if (tc >>> 24 == 0) tc |= 0xFF000000;
							this._pb.generateColorWithTextTile($wExpr, $hExpr, c, "" + $textExpr, tc, $fontExpr);
						};
					case AutotileRef(autotileName, index):
						final nameExpr = rvToExpr(autotileName, true);
						// Integer context: mirror the builder's resolveAsInteger truncation.
						final indexExpr = rvToExprInt(index);
						macro this._pb.getAutotileTileByIndex($nameExpr, $indexExpr);
					case AutotileRegionSheet(autotileName, scale, font, fontColor):
						final nameExpr = rvToExpr(autotileName, true);
						final scaleExpr = rvToExpr(scale);
						final fontExpr = rvToExpr(font, true);
						final fcExpr = rvToExpr(fontColor);
						macro {
							var fc:Int = $fcExpr;
							if (fc >>> 24 == 0) fc |= 0xFF000000;
							this._pb.getAutotileRegionSheetTile($nameExpr, $scaleExpr, $fontExpr, fc);
						};
					case ShaderGround(_, w, h, _):
						// The shader draws the picture (generateBitmapCreate gives it): the tile only gives the size
						final wExpr = rvToExprInt(w);
						final hExpr = rvToExprInt(h);
						macro bh.base.HeapsUtils.solidTile(0xFFFFFFFF, $wExpr, $hExpr);
					default:
						macro this._pb.loadTileFile("placeholder.png");
				};
			case TSReference(ref) if (runtimeTileVars.exists(ref) && runtimeLoopVars.exists(ref)):
				// A frame iterator's picture in this iteration (CG-37)
				macro $i{runtimeLoopVars.get(ref)};
			case TSReference(ref):
				// Check if the reference is a tile parameter — use the field directly as h2d.Tile
				final def = paramDefs != null ? paramDefs.get(ref) : null;
				if (def != null && def.type == PPTTile) {
					macro $p{["this", "_" + ref]};
				} else {
					macro this._pb.loadTileFile("placeholder.png");
				};
			case TSPivot(px, py, inner):
				final innerExpr = tileSourceToExpr(inner);
				final pxExpr:Expr = macro $v{px};
				final pyExpr:Expr = macro $v{py};
				// Re-center a copy: autotile tiles are the builder's shared cached tiles
				macro {
					var _src:h2d.Tile = $innerExpr;
					var _t = _src.clone();
					_t.setCenterRatio($pxExpr, $pyExpr);
					_t;
				};
			default:
				macro this._pb.loadTileFile("placeholder.png");
		};
	}

	// ==================== Position ====================

	/** `posExpr` (null: the element sets no position of its own) with the iteration's offset added
	 *  when the element is made into the container of a repeat unrolled with step offsets
	 *  (`iterationOffsetParent`). Every position expression sets the whole position, so the update
	 *  that sets it again adds the offset again. */
	static function withIterationOffset(posExpr:Null<Expr>, fieldName:String, parentField:Null<String>):Null<Expr> {
		if (parentField == null || parentField != iterationOffsetParent || (iterationOffsetX == 0 && iterationOffsetY == 0))
			return posExpr;
		// An aligned layout point is set when the instance is added to a scene (LayoutAlignRoot.onAdd
		// sets the whole position): the offset goes with the entry, after the alignment
		if (posExpr != null)
			switch posExpr.expr {
				case ECall({expr: EField(_, "addAlignEntry", _)}, [target, baseX, baseY, alignX, alignY, postX, postY]):
					return macro this.addAlignEntry($target, $baseX, $baseY, $alignX, $alignY, $postX + $v{iterationOffsetX}, $postY + $v{iterationOffsetY});
				default:
			}
		final fieldRef = macro $p{["this", fieldName]};
		final shift = macro {
			$fieldRef.x += $v{iterationOffsetX};
			$fieldRef.y += $v{iterationOffsetY};
		};
		return posExpr == null ? shift : macro {
			$posExpr;
			$shift;
		};
	}

	/** Makes the elements of one iteration of a repeat unrolled with step offsets: into `containerField`,
	 *  each moved by `dx`, `dy`. A repeat with its own offsets inside sets its own and puts these back. */
	static function processIterationChildren(children:Array<Node>, containerField:String, dx:Float, dy:Float, fields:Array<Field>,
			ctorExprs:Array<Expr>, pos:Position):Void {
		final savedParent = iterationOffsetParent;
		final savedX = iterationOffsetX;
		final savedY = iterationOffsetY;
		iterationOffsetParent = containerField;
		iterationOffsetX = dx;
		iterationOffsetY = dy;
		try
			processChildren(children, containerField, fields, ctorExprs, [], pos)
		catch (e:Dynamic) {
			iterationOffsetParent = savedParent;
			iterationOffsetX = savedX;
			iterationOffsetY = savedY;
			throw e;
		}
		iterationOffsetParent = savedParent;
		iterationOffsetX = savedX;
		iterationOffsetY = savedY;
	}

	static function generatePositionExpr(coords:Coordinates, fieldName:String, pos:Position, ?node:MultiAnimParser.Node):Null<Expr> {
		if (coords == null)
			return null;
		final fieldRef = macro $p{["this", fieldName]};

		return switch (coords) {
			case ZERO: null;
			case OFFSET(x, y):
				final xExpr = rvToExpr(x);
				final yExpr = rvToExpr(y);
				macro $fieldRef.setPosition($xExpr, $yExpr);
			case SELECTED_GRID_POSITION(gridX, gridY):
				final grid = getGridFromNode(node);
				if (grid != null) {
					final gxExpr = rvToExprInt(gridX);
					final gyExpr = rvToExprInt(gridY);
					final sx:Int = grid.spacingX;
					final sy:Int = grid.spacingY;
					macro $fieldRef.setPosition(Std.int($gxExpr) * $v{sx}, Std.int($gyExpr) * $v{sy});
				} else null;
			case SELECTED_HEX_CUBE(q, r, s):
				final hexLayout = getHexLayoutForNode(node);
				if (hexLayout != null) {
					final qv = resolveRVStatic(q);
					final rv2 = resolveRVStatic(r);
					final sv = resolveRVStatic(s);
					if (qv != null && rv2 != null && sv != null) {
						final hex = new bh.base.Hex.FractionalHex(qv, rv2, sv).round();
						final pt = hexLayout.hexToPixel(hex);
						macro $fieldRef.setPosition($v{pt.x}, $v{pt.y});
					} else {
						final qExpr = rvToExpr(q);
						final rExpr = rvToExpr(r);
						final sExpr = rvToExpr(s);
						final _hlRef = hexFieldRef(node, pos);
						macro {
							final _hex = new bh.base.Hex.FractionalHex($qExpr, $rExpr, $sExpr).round();
							final _p = $_hlRef.hexToPixel(_hex);
							$fieldRef.setPosition(_p.x, _p.y);
						};
					}
				} else null;
			case SELECTED_HEX_OFFSET(col, row, parity):
				final hexLayout = getHexLayoutForNode(node);
				if (hexLayout != null) {
					final c = resolveRVStatic(col);
					final r2 = resolveRVStatic(row);
					if (c != null && r2 != null) {
						final parityVal = switch (parity) { case EVEN: bh.base.Hex.OffsetCoord.EVEN; case ODD: bh.base.Hex.OffsetCoord.ODD; };
						final hex = switch (hexLayout.orientation) {
							case POINTY: bh.base.Hex.OffsetCoord.roffsetToCube(parityVal, new bh.base.Hex.OffsetCoord(Std.int(c), Std.int(r2)));
							case FLAT: bh.base.Hex.OffsetCoord.qoffsetToCube(parityVal, new bh.base.Hex.OffsetCoord(Std.int(c), Std.int(r2)));
						};
						final pt = hexLayout.hexToPixel(hex);
						macro $fieldRef.setPosition($v{pt.x}, $v{pt.y});
					} else {
						final colExpr = rvToExprInt(col);
						final rowExpr = rvToExprInt(row);
						final parityExpr = switch (parity) {
							case EVEN: macro bh.base.Hex.OffsetCoord.EVEN;
							case ODD: macro bh.base.Hex.OffsetCoord.ODD;
						};
						final _hlRef = hexFieldRef(node, pos);
						switch (hexLayout.orientation) {
							case POINTY: macro {
								final _hex = bh.base.Hex.OffsetCoord.roffsetToCube($parityExpr, new bh.base.Hex.OffsetCoord($colExpr, $rowExpr));
								final _p = $_hlRef.hexToPixel(_hex);
								$fieldRef.setPosition(_p.x, _p.y);
							};
							case FLAT: macro {
								final _hex = bh.base.Hex.OffsetCoord.qoffsetToCube($parityExpr, new bh.base.Hex.OffsetCoord($colExpr, $rowExpr));
								final _p = $_hlRef.hexToPixel(_hex);
								$fieldRef.setPosition(_p.x, _p.y);
							};
						};
					}
				} else null;
			case SELECTED_HEX_DOUBLED(col2, row2):
				final hexLayout = getHexLayoutForNode(node);
				if (hexLayout != null) {
					final c = resolveRVStatic(col2);
					final r2 = resolveRVStatic(row2);
					if (c != null && r2 != null) {
						final hex = switch (hexLayout.orientation) {
							case POINTY: bh.base.Hex.DoubledCoord.rdoubledToCube(new bh.base.Hex.DoubledCoord(Std.int(c), Std.int(r2)));
							case FLAT: bh.base.Hex.DoubledCoord.qdoubledToCube(new bh.base.Hex.DoubledCoord(Std.int(c), Std.int(r2)));
						};
						final pt = hexLayout.hexToPixel(hex);
						macro $fieldRef.setPosition($v{pt.x}, $v{pt.y});
					} else {
						final colExpr = rvToExprInt(col2);
						final rowExpr = rvToExprInt(row2);
						final _hlRef = hexFieldRef(node, pos);
						switch (hexLayout.orientation) {
							case POINTY: macro {
								final _hex = bh.base.Hex.DoubledCoord.rdoubledToCube(new bh.base.Hex.DoubledCoord($colExpr, $rowExpr));
								final _p = $_hlRef.hexToPixel(_hex);
								$fieldRef.setPosition(_p.x, _p.y);
							};
							case FLAT: macro {
								final _hex = bh.base.Hex.DoubledCoord.qdoubledToCube(new bh.base.Hex.DoubledCoord($colExpr, $rowExpr));
								final _p = $_hlRef.hexToPixel(_hex);
								$fieldRef.setPosition(_p.x, _p.y);
							};
						};
					}
				} else null;
			case SELECTED_HEX_PIXEL(px, py):
				final hexLayout = getHexLayoutForNode(node);
				if (hexLayout != null) {
					final xExpr = rvToExpr(px);
					final yExpr = rvToExpr(py);
					final _hlRef = hexFieldRef(node, pos);
					macro {
						final _hex = $_hlRef.pixelToHex(new bh.base.FPoint($xExpr, $yExpr)).round();
						final _p = $_hlRef.hexToPixel(_hex);
						$fieldRef.setPosition(_p.x, _p.y);
					};
				} else null;
			case SELECTED_HEX_CELL_CORNER(cell, cornerIndex, factor):
				final hexLayout = getHexLayoutForNode(node);
				if (hexLayout != null) {
					final ci = resolveRVStatic(cornerIndex);
					final f = resolveRVStatic(factor);
					final cellHex = resolveCoordToStaticHex(cell, hexLayout);
					if (ci != null && f != null && cellHex != null) {
						final pt = hexLayout.polygonCorner(cellHex, Std.int(ci), f);
						macro $fieldRef.setPosition($v{pt.x}, $v{pt.y});
					} else {
						final ciExpr = rvToExprInt(cornerIndex);
						final fExpr = rvToExpr(factor);
						final _hlRef = hexFieldRef(node, pos);
						if (cellHex != null) {
							// Cell is static, only corner params are dynamic
							macro {
								final _p = $_hlRef.polygonCorner(new bh.base.Hex($v{cellHex.q}, $v{cellHex.r}, $v{cellHex.s}), $ciExpr, $fExpr);
								$fieldRef.setPosition(_p.x, _p.y);
							};
						} else {
							final cellExpr = resolveCoordToRuntimeHexExpr(cell, hexLayout);
							if (cellExpr != null)
								macro {
									final _cellHex = $cellExpr;
									final _p = $_hlRef.polygonCorner(_cellHex, $ciExpr, $fExpr);
									$fieldRef.setPosition(_p.x, _p.y);
								}
							else null;
						}
					}
				} else null;
			case SELECTED_HEX_CELL_EDGE(cell, direction, factor):
				final hexLayout = getHexLayoutForNode(node);
				if (hexLayout != null) {
					final d = resolveRVStatic(direction);
					final f = resolveRVStatic(factor);
					final cellHex = resolveCoordToStaticHex(cell, hexLayout);
					if (d != null && f != null && cellHex != null) {
						final pt = hexLayout.polygonEdge(cellHex, Std.int(d), f);
						macro $fieldRef.setPosition($v{pt.x}, $v{pt.y});
					} else {
						final dExpr = rvToExprInt(direction);
						final fExpr = rvToExpr(factor);
						final _hlRef = hexFieldRef(node, pos);
						if (cellHex != null) {
							macro {
								final _p = $_hlRef.polygonEdge(new bh.base.Hex($v{cellHex.q}, $v{cellHex.r}, $v{cellHex.s}), $dExpr, $fExpr);
								$fieldRef.setPosition(_p.x, _p.y);
							};
						} else {
							final cellExpr = resolveCoordToRuntimeHexExpr(cell, hexLayout);
							if (cellExpr != null)
								macro {
									final _cellHex = $cellExpr;
									final _p = $_hlRef.polygonEdge(_cellHex, $dExpr, $fExpr);
									$fieldRef.setPosition(_p.x, _p.y);
								}
							else null;
						}
					}
				} else null;
			case SELECTED_HEX_CORNER(count, factor):
				final hexLayout = getHexLayoutForNode(node);
				if (hexLayout != null) {
					final c = resolveRVStatic(count);
					final f = resolveRVStatic(factor);
					if (c != null && f != null) {
						final pt = hexLayout.polygonCorner(bh.base.Hex.zero(), Std.int(c), f);
						macro $fieldRef.setPosition($v{pt.x}, $v{pt.y});
					} else {
						final cExpr = rvToExprInt(count);
						final fExpr = rvToExpr(factor);
						final _hlRef = hexFieldRef(node, pos);
						macro {
							final _p = $_hlRef.polygonCorner(bh.base.Hex.zero(), $cExpr, $fExpr);
							$fieldRef.setPosition(_p.x, _p.y);
						};
					}
				} else null;
			case SELECTED_HEX_EDGE(direction, factor):
				final hexLayout = getHexLayoutForNode(node);
				if (hexLayout != null) {
					final d = resolveRVStatic(direction);
					final f = resolveRVStatic(factor);
					if (d != null && f != null) {
						final pt = hexLayout.polygonEdge(bh.base.Hex.zero(), Std.int(d), f);
						macro $fieldRef.setPosition($v{pt.x}, $v{pt.y});
					} else {
						final dExpr = rvToExprInt(direction);
						final fExpr = rvToExpr(factor);
						final _hlRef = hexFieldRef(node, pos);
						macro {
							final _p = $_hlRef.polygonEdge(bh.base.Hex.zero(), $dExpr, $fExpr);
							$fieldRef.setPosition(_p.x, _p.y);
						};
					}
				} else null;
			case LAYOUT(layoutName, index):
				final idx = index != null ? resolveRVStatic(index) : 0.0;
				if (idx != null) {
					final layout = getLayoutDef(layoutName);
					final pt = resolveLayoutPosition(layoutName, Std.int(idx));
					if (pt != null) {
						if (layout != null && layoutHasAlign(layout)) {
							needsLayoutAlign = true;
							final ax = alignXToInt(layout.alignX);
							final ay = alignYToInt(layout.alignY);
							macro this.addAlignEntry($fieldRef, $v{pt.x}, $v{pt.y}, $v{ax}, $v{ay}, 0.0, 0.0);
						} else {
							macro $fieldRef.setPosition($v{pt.x}, $v{pt.y});
						}
					} else null;
				} else {
					// An index from a param: the point at runtime, as the builder resolves it (the
					// position tracking re-runs this on setParameter)
					final idxExpr = rvToExprInt(index);
					macro {
						final _lp = this._pb.getLayoutPoint($v{layoutName}, $idxExpr);
						$fieldRef.setPosition(_lp.x, _lp.y);
					};
				}
			case NAMED_COORD(name, coord):
				final namedCS = if (node != null) getNamedCoordSystem(name, node) else null;
				if (namedCS != null) {
					final pt = resolveNamedCoordStatic(namedCS, coord, pos, node);
					if (pt != null) {
						macro $fieldRef.setPosition($v{pt.x}, $v{pt.y});
					} else {
						// Runtime (param-dependent) named coordinate: emit the runtime
						// position — returning null silently left the element at 0,0.
						// coordsToXYExprs' NAMED_COORD arm threads the named system's
						// own layout through the hex lowering.
						final xy = coordsToXYExprs(NAMED_COORD(name, coord), pos, node);
						macro $fieldRef.setPosition(${xy.x}, ${xy.y});
					}
				} else null;
			case WITH_OFFSET(base, offsetX, offsetY):
				final ox = resolveRVStatic(offsetX);
				final oy = resolveRVStatic(offsetY);
				if (ox != null && oy != null) {
					// Check if base is an aligned LAYOUT
					switch (base) {
						case LAYOUT(layoutName, index):
							final idx = index != null ? resolveRVStatic(index) : 0.0;
							if (idx != null) {
								final layout = getLayoutDef(layoutName);
								final pt = resolveLayoutPosition(layoutName, Std.int(idx));
								if (pt != null && layout != null && layoutHasAlign(layout)) {
									needsLayoutAlign = true;
									final ax = alignXToInt(layout.alignX);
									final ay = alignYToInt(layout.alignY);
									macro this.addAlignEntry($fieldRef, $v{pt.x}, $v{pt.y}, $v{ax}, $v{ay}, $v{ox}, $v{oy});
								} else if (pt != null) {
									macro $fieldRef.setPosition($v{pt.x + ox}, $v{pt.y + oy});
								} else null;
							} else {
								// An index from a param: the point at runtime, plus the static offset
								final idxExpr = rvToExprInt(index);
								final oxV = ox;
								final oyV = oy;
								macro {
									final _lp = this._pb.getLayoutPoint($v{layoutName}, $idxExpr);
									$fieldRef.setPosition(_lp.x + $v{oxV}, _lp.y + $v{oyV});
								};
							}
						default:
							final basePt = coordsToStaticXY(base, pos, node);
							if (basePt != null)
								macro $fieldRef.setPosition($v{basePt.x + ox}, $v{basePt.y + oy})
							else {
								// Base is non-static (e.g. EXTRA_POINT_REF) — resolve at runtime with static offset
								final baseXY = coordsToXYExprs(base, pos, node);
								final oxV = ox;
								final oyV = oy;
								macro $fieldRef.setPosition(${baseXY.x} + $v{oxV}, ${baseXY.y} + $v{oyV});
							}
					}
				} else {
					// Non-static offsets — resolve everything at runtime
					final baseXY = coordsToXYExprs(base, pos, node);
					final oxExpr = rvToExpr(offsetX);
					final oyExpr = rvToExpr(offsetY);
					macro $fieldRef.setPosition(${baseXY.x} + $oxExpr, ${baseXY.y} + $oyExpr);
				};
			case EXTRA_POINT_REF(elementName, pointName, fallback):
				final elementFields = namedElements.get(elementName);
				if (elementFields == null || elementFields.length == 0) {
					Context.error('ProgrammableCodeGen: extraPoint reference: element "$elementName" not found in named elements', pos);
					null;
				} else {
					final epExpr = extraPointOfExpr(elementFields, macro $v{pointName});
					final fallbackExpr = fallback != null ? generatePositionExpr(fallback, fieldName, pos, node) : null;
					if (fallbackExpr != null)
						macro {
							final _ep = $epExpr;
							if (_ep != null) $fieldRef.setPosition(_ep.x, _ep.y) else $fallbackExpr;
						}
					else
						macro {
							final _ep = $epExpr;
							if (_ep == null) throw $v{'extraPoint: point "$pointName" not found'};
							$fieldRef.setPosition(_ep.x, _ep.y);
						};
				}
			case EXT_POINT(elementName, pointName):
				final epExpr = extPointExpr(elementName, pointName, pos);
				macro {
					final _ep = $epExpr;
					$fieldRef.setPosition(_ep.x, _ep.y);
				};
			case EXTRA_POINT_ANIM(filename, animName, pointName, selectorRefs, fallback):
				final fallbackExpr = fallback != null ? generatePositionExpr(fallback, fieldName, pos, node) : null;
				final selExprs:Array<Expr> = [macro final _selMap = new Map<String, String>()];
				for (k => v in selectorRefs) {
					final keyExpr:Expr = macro $v{k};
					final valExpr = rvToExpr(v);
					selExprs.push(macro _selMap.set($keyExpr, Std.string($valExpr)));
				}
				// Read, not played: playing would fire its opening events and hold its sounds
				selExprs.push(macro final _animSM = this._pb.resourceLoader.createAnimSM($v{filename}, _selMap));
				if (fallbackExpr != null)
					selExprs.push(macro {
						final _ep = _animSM.getExtraPointForAnim($v{pointName}, $v{animName});
						if (_ep != null) $fieldRef.setPosition(_ep.x, _ep.y) else $fallbackExpr;
					})
				else
					selExprs.push(macro {
						final _ep = _animSM.getExtraPointForAnim($v{pointName}, $v{animName});
						if (_ep == null) throw $v{'extraPoint: point "$pointName" not found'};
						$fieldRef.setPosition(_ep.x, _ep.y);
					});
				macro $b{selExprs};
		};
	}

	static function collectCoordParamRefs(coord:Coordinates, refs:Array<String>):Void {
		if (coord == null) return;
		switch (coord) {
			case ZERO:
			case OFFSET(x, y): collectParamRefsImpl(x, refs); collectParamRefsImpl(y, refs);
			case LAYOUT(_, index): if (index != null) collectParamRefsImpl(index, refs);
			case SELECTED_GRID_POSITION(x, y): collectParamRefsImpl(x, refs); collectParamRefsImpl(y, refs);
			case SELECTED_HEX_CUBE(q, r, s): collectParamRefsImpl(q, refs); collectParamRefsImpl(r, refs); collectParamRefsImpl(s, refs);
			case SELECTED_HEX_OFFSET(col, row, _): collectParamRefsImpl(col, refs); collectParamRefsImpl(row, refs);
			case SELECTED_HEX_DOUBLED(col, row): collectParamRefsImpl(col, refs); collectParamRefsImpl(row, refs);
			case SELECTED_HEX_PIXEL(x, y): collectParamRefsImpl(x, refs); collectParamRefsImpl(y, refs);
			case SELECTED_HEX_CORNER(count, factor): collectParamRefsImpl(count, refs); collectParamRefsImpl(factor, refs);
			case SELECTED_HEX_EDGE(dir, factor): collectParamRefsImpl(dir, refs); collectParamRefsImpl(factor, refs);
			case SELECTED_HEX_CELL_CORNER(cell, cornerIndex, factor): collectCoordParamRefs(cell, refs); collectParamRefsImpl(cornerIndex, refs); collectParamRefsImpl(factor, refs);
			case SELECTED_HEX_CELL_EDGE(cell, direction, factor): collectCoordParamRefs(cell, refs); collectParamRefsImpl(direction, refs); collectParamRefsImpl(factor, refs);
			case NAMED_COORD(_, coord): collectCoordParamRefs(coord, refs);
			case WITH_OFFSET(base, offsetX, offsetY): collectCoordParamRefs(base, refs); collectParamRefsImpl(offsetX, refs); collectParamRefsImpl(offsetY, refs);
			case EXTRA_POINT_REF(elementName, _, fallback):
				addExtFeeds(elementName, refs);
				if (fallback != null) collectCoordParamRefs(fallback, refs);
			case EXTRA_POINT_ANIM(_, _, _, selector, fallback):
				if (selector != null) for (_ => v in selector) collectParamRefsImpl(v, refs);
				if (fallback != null) collectCoordParamRefs(fallback, refs);
			case EXT_POINT(elementName, _):
				addExtFeeds(elementName, refs);
		}
	}

	/** Collect param refs from a Coordinates value */
	static function collectPositionParamRefs(coords:Coordinates):Array<String> {
		if (coords == null) return [];
		return switch (coords) {
			case OFFSET(x, y):
				final refs:Array<String> = [];
				collectParamRefsImpl(x, refs);
				collectParamRefsImpl(y, refs);
				refs;
			case SELECTED_GRID_POSITION(gridX, gridY):
				final refs:Array<String> = [];
				collectParamRefsImpl(gridX, refs);
				collectParamRefsImpl(gridY, refs);
				refs;
			case SELECTED_HEX_CORNER(count, factor):
				final refs:Array<String> = [];
				collectParamRefsImpl(count, refs);
				collectParamRefsImpl(factor, refs);
				refs;
			case SELECTED_HEX_EDGE(direction, factor):
				final refs:Array<String> = [];
				collectParamRefsImpl(direction, refs);
				collectParamRefsImpl(factor, refs);
				refs;
			case SELECTED_HEX_CUBE(q, r, s):
				final refs:Array<String> = [];
				collectParamRefsImpl(q, refs);
				collectParamRefsImpl(r, refs);
				collectParamRefsImpl(s, refs);
				refs;
			case SELECTED_HEX_OFFSET(col, row, _):
				final refs:Array<String> = [];
				collectParamRefsImpl(col, refs);
				collectParamRefsImpl(row, refs);
				refs;
			case SELECTED_HEX_DOUBLED(col, row):
				final refs:Array<String> = [];
				collectParamRefsImpl(col, refs);
				collectParamRefsImpl(row, refs);
				refs;
			case SELECTED_HEX_PIXEL(x, y):
				final refs:Array<String> = [];
				collectParamRefsImpl(x, refs);
				collectParamRefsImpl(y, refs);
				refs;
			case SELECTED_HEX_CELL_CORNER(cell, cornerIndex, factor):
				final refs:Array<String> = [];
				collectCoordParamRefs(cell, refs);
				collectParamRefsImpl(cornerIndex, refs);
				collectParamRefsImpl(factor, refs);
				refs;
			case SELECTED_HEX_CELL_EDGE(cell, direction, factor):
				final refs:Array<String> = [];
				collectCoordParamRefs(cell, refs);
				collectParamRefsImpl(direction, refs);
				collectParamRefsImpl(factor, refs);
				refs;
			case LAYOUT(_, index):
				final refs:Array<String> = [];
				if (index != null) collectParamRefsImpl(index, refs);
				refs;
			case NAMED_COORD(_, coord):
				collectPositionParamRefs(coord);
			case WITH_OFFSET(base, offsetX, offsetY):
				final refs:Array<String> = collectPositionParamRefs(base);
				collectParamRefsImpl(offsetX, refs);
				collectParamRefsImpl(offsetY, refs);
				refs;
			case EXTRA_POINT_REF(elementName, _, fallback):
				final refs:Array<String> = fallback != null ? collectPositionParamRefs(fallback) : [];
				addExtFeeds(elementName, refs);
				refs;
			case EXTRA_POINT_ANIM(_, _, _, selector, fallback):
				final refs:Array<String> = fallback != null ? collectPositionParamRefs(fallback) : [];
				if (selector != null) for (_ => v in selector) collectParamRefsImpl(v, refs);
				refs;
			case EXT_POINT(elementName, _):
				final refs:Array<String> = [];
				addExtFeeds(elementName, refs);
				refs;
			default: [];
		};
	}

	/** Get named coordinate system by walking parent chain (macro-safe version) */
	static function getNamedCoordSystem(name:String, node:MultiAnimParser.Node):Null<CoordinateSystems.CoordinateSystemDef> {
		while (node != null) {
			if (node.namedCoordinateSystems != null) {
				final cs = node.namedCoordinateSystems.get(name);
				if (cs != null) return cs;
			}
			node = node.parent;
		}
		return null;
	}

	/** Get grid coordinate system from current node's parent chain */
	static function getGridFromCurrentNode():Null<CoordinateSystems.GridCoordinateSystem> {
		var node = currentProcessingNode;
		while (node != null) {
			if (node.gridCoordinateSystem != null) return node.gridCoordinateSystem;
			node = node.parent;
		}
		return null;
	}

	/** Get grid coordinate system from #defaultLayout */
	static function getGridFromLayout():Null<CoordinateSystems.GridCoordinateSystem> {
		final layoutNode = allParsedNodes.get("#defaultLayout");
		if (layoutNode == null) return null;
		return switch (layoutNode.type) {
			case RELATIVE_LAYOUTS(ld):
				var result:Null<CoordinateSystems.GridCoordinateSystem> = null;
				for (_ => layout in ld) {
					if (layout.grid != null) {
						result = layout.grid;
						break;
					}
				}
				result;
			default: null;
		};
	}

	/** Get grid layout for a node — first traverses parent chain, then falls back to #defaultLayout */
	static function getGridFromNode(?node:MultiAnimParser.Node):Null<CoordinateSystems.GridCoordinateSystem> {
		var n = node;
		while (n != null) {
			if (n.gridCoordinateSystem != null)
				return n.gridCoordinateSystem;
			n = n.parent;
		}
		return getGridFromLayout();
	}

	/** Get hex layout for a node — first traverses parent chain, then falls back to #defaultLayout */
	static function getHexLayoutForNode(?node:MultiAnimParser.Node):Null<bh.base.Hex.HexLayout> {
		// First try the node's parent chain (handles inline hex: pointy/flat on parent elements)
		// Inlined from MultiAnimParser.getHexCoordinateSystem — can't call runtime functions from macro
		var n = node;
		while (n != null) {
			if (n.hexCoordinateSystem != null)
				return n.hexCoordinateSystem.hexLayout;
			n = n.parent;
		}
		// Fall back to #defaultLayout
		final layoutNode = allParsedNodes.get("#defaultLayout");
		if (layoutNode == null) return null;
		return switch (layoutNode.type) {
			case RELATIVE_LAYOUTS(ld):
				var result:Null<bh.base.Hex.HexLayout> = null;
				for (_ => layout in ld) {
					if (layout.hex != null) {
						result = layout.hex.hexLayout;
						break;
					}
				}
				result;
			default: null;
		};
	}

	/** Create a unique key for a hex layout based on orientation + size */
	static function hexLayoutKey(hl:bh.base.Hex.HexLayout):String {
		final o = switch (hl.orientation) { case POINTY: "P"; case FLAT: "F"; };
		return o + '_' + hl.size.x + '_' + hl.size.y;
	}

	/** Get or create a hex layout field, returns the field name */
	static function getOrCreateHexField(hexLayout:bh.base.Hex.HexLayout, fields:Array<Field>, ctorExprs:Array<Expr>,
			pos:Position):String {
		final key = hexLayoutKey(hexLayout);
		if (hexLayoutFieldMap.exists(key))
			return hexLayoutFieldMap.get(key);
		final fieldName = hexLayoutFieldCount == 0 ? "_hexLayout" : '_hexLayout$hexLayoutFieldCount';
		hexLayoutFieldCount++;
		hexLayoutFieldMap.set(key, fieldName);
		fields.push(makeField(fieldName, FVar(macro :bh.base.Hex.HexLayout, null), [APrivate], pos));
		final orientExpr = switch (hexLayout.orientation) {
			case POINTY: macro bh.base.Hex.HexOrientation.POINTY;
			case FLAT: macro bh.base.Hex.HexOrientation.FLAT;
		};
		final initExpr = macro bh.base.Hex.HexLayout.createFromFloats($orientExpr, $v{hexLayout.size.x}, $v{hexLayout.size.y},
			$v{hexLayout.origin.x}, $v{hexLayout.origin.y});
		ctorExprs.push({
			expr: EBinop(OpAssign, {expr: EField({expr: EConst(CIdent("this")), pos: pos}, fieldName), pos: pos}, initExpr),
			pos: pos
		});
		return fieldName;
	}

	/** Build a `this.fieldName` expression for the hex layout of the given node */
	static function hexFieldRef(?node:MultiAnimParser.Node, ?hexLayout:bh.base.Hex.HexLayout, ?pos:Position):Expr {
		if (pos == null) pos = Context.currentPos();
		final hl = hexLayout != null ? hexLayout : (node != null ? getHexLayoutForNode(node) : null);
		if (hl == null) return {expr: EField({expr: EConst(CIdent("this")), pos: pos}, "_hexLayout"), pos: pos};
		final key = hexLayoutKey(hl);
		final fieldName = hexLayoutFieldMap.exists(key) ? hexLayoutFieldMap.get(key) : "_hexLayout";
		return {expr: EField({expr: EConst(CIdent("this")), pos: pos}, fieldName), pos: pos};
	}

	/** Ensure _hexLayout field exists on instance class if coords need runtime hex calculation.
	 *  Recurses into WITH_OFFSET / NAMED_COORD wrappers (previously they fell into the
	 *  default arm, so the field was never synthesized while the lowering still referenced
	 *  it — a missing-field error in the generated class). layoutOverride carries a named
	 *  system's layout so its own field gets created (not the ambient one's). */
	static function ensureHexLayoutIfNeeded(coords:Coordinates, node:MultiAnimParser.Node, fields:Array<Field>, ctorExprs:Array<Expr>,
			pos:Position, ?layoutOverride:bh.base.Hex.HexLayout):Void {
		if (coords == null)
			return;
		switch (coords) {
			case OFFSET(x, y):
				// `.x`/`.y` of a hex point in either value ($hex.offset($k, 1).hexEdge(0, 1.0).x, …)
				ensureHexLayoutForExprRV(x, node, fields, ctorExprs, pos);
				ensureHexLayoutForExprRV(y, node, fields, ctorExprs, pos);
				return;
			case WITH_OFFSET(base, _, _):
				ensureHexLayoutIfNeeded(base, node, fields, ctorExprs, pos, layoutOverride);
				return;
			case NAMED_COORD(name, coord):
				final namedCS = node != null ? getNamedCoordSystem(name, node) : null;
				switch (namedCS) {
					case NamedHex(system):
						ensureHexLayoutIfNeeded(coord, node, fields, ctorExprs, pos, system.hexLayout);
					default:
				}
				return;
			default:
		}
		final effectiveLayout = layoutOverride != null ? layoutOverride : getHexLayoutForNode(node);
		final needsRuntime = switch (coords) {
			case SELECTED_HEX_CORNER(count, factor) | SELECTED_HEX_EDGE(count, factor):
				resolveRVStatic(count) == null || resolveRVStatic(factor) == null;
			case SELECTED_HEX_CUBE(q, r, s):
				resolveRVStatic(q) == null || resolveRVStatic(r) == null || resolveRVStatic(s) == null;
			case SELECTED_HEX_OFFSET(col, row, _):
				resolveRVStatic(col) == null || resolveRVStatic(row) == null;
			case SELECTED_HEX_DOUBLED(col, row):
				resolveRVStatic(col) == null || resolveRVStatic(row) == null;
			case SELECTED_HEX_PIXEL(_, _):
				true; // pixelToHex always requires runtime
			case SELECTED_HEX_CELL_CORNER(cell, cornerIndex, factor):
				resolveRVStatic(cornerIndex) == null || resolveRVStatic(factor) == null || resolveCoordToStaticHex(cell, effectiveLayout) == null;
			case SELECTED_HEX_CELL_EDGE(cell, direction, factor):
				resolveRVStatic(direction) == null || resolveRVStatic(factor) == null || resolveCoordToStaticHex(cell, effectiveLayout) == null;
			default: false;
		};
		if (needsRuntime && effectiveLayout != null) {
			getOrCreateHexField(effectiveLayout, fields, ctorExprs, pos);
		}
	}

	/** Ensure _hexLayout field is created for runtime hex method calls in expression context (.x/.y). */
	static function ensureHexLayoutForExprRV(rv:ReferenceableValue, node:MultiAnimParser.Node, fields:Array<Field>, ctorExprs:Array<Expr>,
			pos:Position):Void {
		switch (rv) {
			case RVChainedMethodCall(RVMethodCall(ref, method, _), property, _) if (property == "x" || property == "y"):
				if (ref == "hex" || ref == "ctx.hex" || (currentProcessingNode != null && getNamedCoordSystem(ref, currentProcessingNode) != null)) {
					// Check if static resolution fails (needs runtime)
					if (resolveRVStatic(rv) == null) {
						final hexLayout = getHexLayoutForNode(node);
						if (hexLayout != null) {
							getOrCreateHexField(hexLayout, fields, ctorExprs, pos);
						}
					}
				}
			case RVChainedMethodCall(base, property, _) if (property == "x" || property == "y"):
				// A longer chain ($hex.offset($k, 1).hexEdge(0, 1.0).x): what its coordinates need
				final coord = bh.multianim.CoordinateSystems.CoordinateChains.ofChain(base);
				if (coord != null && resolveRVStatic(rv) == null)
					ensureHexLayoutIfNeeded(coord, node, fields, ctorExprs, pos);
			case EBinop(_, e1, e2):
				ensureHexLayoutForExprRV(e1, node, fields, ctorExprs, pos);
				ensureHexLayoutForExprRV(e2, node, fields, ctorExprs, pos);
			case EUnaryOp(_, e) | RVParenthesis(e):
				ensureHexLayoutForExprRV(e, node, fields, ctorExprs, pos);
			case RVTernary(c, a, b):
				ensureHexLayoutForExprRV(c, node, fields, ctorExprs, pos);
				ensureHexLayoutForExprRV(a, node, fields, ctorExprs, pos);
				ensureHexLayoutForExprRV(b, node, fields, ctorExprs, pos);
			default:
		}
	}

	/** Get a Layout definition by name from #defaultLayout */
	static function getLayoutDef(name:String):Null<bh.multianim.layouts.LayoutTypes.Layout> {
		final layoutNode = allParsedNodes.get("#defaultLayout");
		if (layoutNode == null) return null;
		final layoutsDef = switch (layoutNode.type) {
			case RELATIVE_LAYOUTS(ld): ld;
			default: return null;
		};
		return layoutsDef.get(name);
	}

	/** Check if a layout uses non-default alignment */
	static function layoutHasAlign(layout:bh.multianim.layouts.LayoutTypes.Layout):Bool {
		return layout.alignX != bh.multianim.layouts.LayoutTypes.LayoutAlignX.Left
			|| layout.alignY != bh.multianim.layouts.LayoutTypes.LayoutAlignY.Top;
	}

	/** Convert LayoutAlignX to integer code for LayoutAlignRoot */
	static function alignXToInt(ax:bh.multianim.layouts.LayoutTypes.LayoutAlignX):Int {
		return switch (ax) { case Left: 0; case Center: 1; case Right: 2; };
	}

	/** Convert LayoutAlignY to integer code for LayoutAlignRoot */
	static function alignYToInt(ay:bh.multianim.layouts.LayoutTypes.LayoutAlignY):Int {
		return switch (ay) { case Top: 0; case Center: 1; case Bottom: 2; };
	}

	/** Resolve a layout position by name and index at macro time */
	static function resolveLayoutPosition(layoutName:String, index:Int):Null<{x:Float, y:Float}> {
		final layoutNode = allParsedNodes.get("#defaultLayout");
		if (layoutNode == null) return null;
		final layoutsDef = switch (layoutNode.type) {
			case RELATIVE_LAYOUTS(ld): ld;
			default: return null;
		};
		final layout = layoutsDef.get(layoutName);
		if (layout == null) return null;

		final offsetX:Float = layout.offset != null ? layout.offset.x : 0;
		final offsetY:Float = layout.offset != null ? layout.offset.y : 0;

		final pt:Null<{x:Float, y:Float}> = switch (layout.type) {
			case Single(content):
				resolveLayoutPoint(content, layout, 0);
			case List(list):
				if (index >= 0 && index < list.length)
					resolveLayoutPoint(list[index], layout, index)
				else
					null;
			case Sequence(_, from, to, content):
				if (index >= from && index <= to)
					resolveLayoutPoint(content, layout, index)
				else
					null;
			case Grid(cols, rows, cellW, cellH):
				if (index >= 0 && index < cols * rows)
					{x: (index % cols) * cellW + 0.0, y: Std.int(index / cols) * cellH + 0.0}
				else
					null;
		};

		if (pt != null) {
			return {x: pt.x + offsetX, y: pt.y + offsetY};
		}
		return null;
	}

	// ==================== Filters ====================

	/** Collect param refs from a FilterType value */
	static function collectFilterParamRefs(filter:FilterType):Array<String> {
		final refs:Array<String> = [];
		collectFilterParamRefsImpl(filter, refs);
		return refs;
	}

	static function collectFilterParamRefsImpl(filter:FilterType, refs:Array<String>):Void {
		switch (filter) {
			case FilterNone:
			case FilterGroup(filters):
				for (f in filters) collectFilterParamRefsImpl(f, refs);
			case FilterOutline(size, color):
				collectParamRefsImpl(size, refs);
				collectParamRefsImpl(color, refs);
			case FilterSaturate(v):
				collectParamRefsImpl(v, refs);
			case FilterBrightness(v):
				collectParamRefsImpl(v, refs);
			case FilterGrayscale(v):
				collectParamRefsImpl(v, refs);
			case FilterHue(v):
				collectParamRefsImpl(v, refs);
			case FilterGlow(color, alpha, radius, gain, quality, _, _):
				collectParamRefsImpl(color, refs);
				collectParamRefsImpl(alpha, refs);
				collectParamRefsImpl(radius, refs);
				collectParamRefsImpl(gain, refs);
				collectParamRefsImpl(quality, refs);
			case FilterBlur(radius, gain, quality, linear):
				collectParamRefsImpl(radius, refs);
				collectParamRefsImpl(gain, refs);
				collectParamRefsImpl(quality, refs);
				collectParamRefsImpl(linear, refs);
			case FilterDropShadow(distance, angle, color, alpha, radius, gain, quality, _):
				collectParamRefsImpl(distance, refs);
				collectParamRefsImpl(angle, refs);
				collectParamRefsImpl(color, refs);
				collectParamRefsImpl(alpha, refs);
				collectParamRefsImpl(radius, refs);
				collectParamRefsImpl(gain, refs);
				collectParamRefsImpl(quality, refs);
			case FilterPixelOutline(mode, _):
				switch (mode) {
					case POKnockout(color, knockout):
						collectParamRefsImpl(color, refs);
						collectParamRefsImpl(knockout, refs);
					case POInlineColor(color, inlineColor):
						collectParamRefsImpl(color, refs);
						collectParamRefsImpl(inlineColor, refs);
				}
			case FilterPaletteReplace(_, _, sourceRow, replacementRow):
				collectParamRefsImpl(sourceRow, refs);
				collectParamRefsImpl(replacementRow, refs);
			case FilterColorListReplace(sourceColors, replacementColors):
				for (c in sourceColors) collectParamRefsImpl(c, refs);
				for (c in replacementColors) collectParamRefsImpl(c, refs);
			case FilterCustom(_, args):
				for (a in args) collectParamRefsImpl(a.value, refs);
		}
	}

	// ==================== @switch arm param refs (compile-time) ====================

	/** Collect param refs in a single ConditionalValues — covers RV-bearing variants
	 *  (CoRange bounds, CoNot inner, CoAnyOf members). String/enum/index/flag/value
	 *  variants don't carry RVs. Mirror of MultiAnimBuilder.collectConditionalValueParamRefs. */
	static function collectConditionalValueParamRefs(cv:ConditionalValues, refs:Array<String>):Void {
		if (cv == null) return;
		switch (cv) {
			case CoRange(from, to, _, _):
				if (from != null) collectParamRefsImpl(from, refs);
				if (to != null) collectParamRefsImpl(to, refs);
			case CoNot(inner):
				collectConditionalValueParamRefs(inner, refs);
			case CoAnyOf(values):
				for (v in values) collectConditionalValueParamRefs(v, refs);
			case CoTrue(expr):
				collectParamRefsImpl(expr, refs);
			default:
		}
	}

	/** Every param ref reachable from an arm subtree — used at codegen time to gate the per-switch
	 *  rebuild block in _applyVisibility: its conditions, every node's payload whatever kind it is, and
	 *  its position, scale, rotation, alpha, tint, filter, `@flow.*` offset and settings; a nested
	 *  `@switch`'s key, patterns and arms. Exhaustive over NodeType. Mirrors the runtime
	 *  MultiAnimBuilder.collectSubtreeParamRefs. Over-collection is safe (just causes a few no-op
	 *  rebuilds); under-collection leaves what uses the param stale. */
	static function collectArmParamRefs(nodes:Array<Node>, refs:Array<String>):Void {
		if (nodes == null) return;
		inline function addAll(arr:Array<String>):Void {
			for (r in arr) if (refs.indexOf(r) < 0) refs.push(r);
		}
		inline function addRef(r:String):Void {
			if (paramDefs != null && paramDefs.exists(r) && !loopVarSubstitutions.exists(r) && refs.indexOf(r) < 0)
				refs.push(r);
		}
		final value = (rv:Null<ReferenceableValue>) -> if (rv != null) collectParamRefsImpl(rv, refs);
		final tile = (ts:TileSource) -> addAll(collectTileSourceParamRefs(ts));
		final name = (n:String) -> addRef(n);
		for (node in nodes) {
			// Conditional keys + value RVs
			switch (node.conditionals) {
				case Conditional(conditions, _):
					for (k => v in conditions) {
						addRef(k);
						collectConditionalValueParamRefs(v, refs);
					}
				case ConditionalElse(values):
					if (values != null)
						for (k => v in values) {
							addRef(k);
							collectConditionalValueParamRefs(v, refs);
						}
				case ConditionalDefault | NoConditional:
			}

			// Type-specific payload RVs. A value, so the compiler holds the switch to every NodeType
			final kindRead:Bool = switch (node.type) {
				case FLOW(maxW, maxH, minW, minH, lineH, colW, _, padTop, padBottom, padLeft, padRight, hSpacing, vSpacing, _, _, bgSheet, bgTile, _, _, _, _, _, _, _):
					for (v in [maxW, maxH, minW, minH, lineH, colW, padTop, padBottom, padLeft, padRight, hSpacing, vSpacing, bgSheet, bgTile])
						value(v);
					true;
				case SPACER(w, h):
					value(w);
					value(h);
					true;
				case MASK(w, h):
					value(w);
					value(h);
					true;
				case TEXT(td) | RICHTEXT(td):
					if (td != null)
						NodeValueTools.textValues(td, value, tile);
					true;
				case BITMAP(tileSource, _, _):
					tile(tileSource);
					true;
				case NINEPATCH(sheet, tilename, w, h, _, index, fps):
					value(sheet);
					value(tilename);
					value(w);
					value(h);
					value(index);
					value(fps);
					true;
				case GRAPHICS(elements):
					for (item in elements) {
						collectCoordinateParamRefs(item.pos, refs);
						collectGraphicsElementParamRefs(item.element, refs);
						collectGraphicsEdgeParamRefs(item.edge, refs);
					}
					true;
				case PIXELS(shapes):
					collectPixelShapesParamRefs(shapes, refs);
					true;
				case PARTICLES(particles):
					NodeValueTools.particlesValues(particles, value, tile);
					true;
				case REPEAT(_, repeatType):
					NodeValueTools.repeatValues(repeatType, value, name);
					true;
				case REPEAT2D(_, _, repeatTypeX, repeatTypeY):
					NodeValueTools.repeatValues(repeatTypeX, value, name);
					NodeValueTools.repeatValues(repeatTypeY, value, name);
					true;
				case INTERACTIVE(width, height, id, _, metadata):
					value(width);
					value(height);
					value(id);
					if (metadata != null) {
						for (entry in metadata) {
							value(entry.key);
							value(entry.value);
						}
					}
					true;
				case DYNAMIC_REF(_, programmableRef, parameters) | STATIC_REF(_, programmableRef, parameters):
					value(programmableRef);
					if (parameters != null) for (_ => v in parameters) value(v);
					true;
				case PLACEHOLDER(type, source):
					switch (type) {
						case PHTileSource(ts): tile(ts);
						case PHError | PHNothing:
					}
					switch (source) {
						case PRSCallback(n) | PRSBuilderParameterSource(n):
							value(n);
						case PRSCallbackWithIndex(n, index):
							value(n);
							value(index);
					}
					true;
				case TILEMAP_FILL(_, _, terrain, cols, rows):
					value(terrain);
					value(cols);
					value(rows);
					true;
				case VIEW3D(def):
					for (v in [def.scene, def.width, def.height, def.speed, def.clear])
						value(v);
					true;
				case MODEL3D(def):
					for (v in Model3DTools.values(def))
						value(v);
					true;
				case FINAL_VAR(_, v):
					// An arm's @final is not in finalVarExprs (the arm is built at runtime): what uses
					// it uses the params of its value (builder parity)
					value(v);
					true;
				case STATEANIM(filename, initialState, selector, seek):
					value(filename);
					value(initialState);
					if (selector != null) for (_ => v in selector) value(v);
					if (seek != null) value(StateAnimSeekTools.value(seek));
					true;
				case STATEANIM_CONSTRUCT(initialState, construct, _):
					value(initialState);
					if (construct != null) {
						for (_ => c in construct) {
							switch (c) {
								case IndexedSheet(_, animName, fps, _, _):
									value(animName);
									value(fps);
							}
						}
					}
					true;
				case SWITCH(switchParamName, switchArms):
					// Nested @switch — arm children live in the enum payload, not node.children.
					// Its key, its arms' patterns and its arms' own params, so an outer arm's gate
					// also fires when what the inner switch shows changes.
					addRef(switchParamName);
					if (switchArms != null)
						for (innerArm in switchArms) {
							if (innerArm.pattern != null)
								collectConditionalValueParamRefs(innerArm.pattern, refs);
							collectArmParamRefs(innerArm.children, refs);
						}
					true;
				case EXTENSION(_, args, _):
					for (a in args) {
						value(a.value);
						final keys = a.keys;
						if (keys != null)
							for (k in keys)
								value(k);
					}
					true;
				case POINT | LAYERS | APPLY | TILEGROUP | SLOT(_, _) | SLOT_CONTENT | TILEMAP_REF(_, _):
					// Nothing written in the payload (an apply's values are its node's, a slot's params its own)
					true;
				case PROGRAMMABLE(_, _, _) | RELATIVE_LAYOUTS(_) | PATHS(_) | ANIMATED_PATH(_) | CURVES(_) | PALETTE(_) | CURSORS(_) | SOUNDS(_)
					| MIX(_) | MUSIC(_) | AUTOTILE(_) | TILESET(_) | TILEMAP(_) | ATLAS2(_) | DATA(_) | PROGRAMMABLE3D(_) | BLOCK3D(_, _) | PARTICLES3D(_):
					// Root blocks: never built as an element of a programmable
					true;
			}

			// Standard properties
			if (node.pos != null) collectCoordinateParamRefs(node.pos, refs);
			value(node.scale);
			value(node.scaleY);
			value(node.rotation);
			value(node.alpha);
			value(node.tint);
			if (node.filter != null) collectFilterParamRefsImpl(node.filter, refs);
			final flowProps = node.flowProperties;
			if (flowProps != null) {
				value(flowProps.offsetX);
				value(flowProps.offsetY);
			}
			if (node.settings != null)
				for (s in node.settings)
					value(s.value);

			// Recurse into children — captures @switch nested in arm content too
			if (node.children != null)
				collectArmParamRefs(node.children, refs);
		}
	}

	/** A filter as an expression. `previous`: where the filter already is, so a shader of the same name
	 *  there is set in place on a `$param`'s change (`FilterManager.customFilterIn`); none for an apply
	 *  (conditional or not), where the parent's own filter may be what is there. */
	static function generateFilterExpr(filter:FilterType, pos:Position, ?previous:Expr):Null<Expr> {
		return switch (filter) {
			case FilterNone: null;
			case FilterGroup(filters):
				final addExprs:Array<Expr> = [macro final _fg = new h2d.filter.Group()];
				for (f in filters) {
					final fe = generateFilterExpr(f, pos);
					if (fe != null)
						addExprs.push(macro _fg.add($fe));
				}
				addExprs.push(macro _fg);
				macro $b{addExprs};
			case FilterOutline(size, color):
				final sExpr = rvToExpr(size);
				final cExpr = rvToExpr(color);
				macro new h2d.filter.Outline($sExpr, $cExpr);
			case FilterSaturate(v):
				// Documented scale: 0 = grayscale, 1 = normal. Heaps' colorSaturate
				// adds 1 internally, so shift by -1 (mirrors the builder).
				final vExpr = rvToExpr(v);
				macro {
					final m = new h3d.Matrix();
					m.identity();
					m.colorSaturate($vExpr - 1.0);
					new h2d.filter.ColorMatrix(m);
				};
			case FilterBrightness(v):
				// Documented as a multiplier (0 = black, 1 = normal). Heaps'
				// colorLightness is an additive offset — scale the diagonal
				// instead (mirrors the builder).
				final vExpr = rvToExpr(v);
				macro {
					final m = new h3d.Matrix();
					m.identity();
					final _b = $vExpr;
					m._11 = _b;
					m._22 = _b;
					m._33 = _b;
					new h2d.filter.ColorMatrix(m);
				};
			case FilterGrayscale(v):
				final vExpr = rvToExpr(v);
				macro {
					final m = new h3d.Matrix();
					m.identity();
					m.colorSaturate(-$vExpr);
					new h2d.filter.ColorMatrix(m);
				};
			case FilterHue(v):
				// Documented in degrees; colorHue expects radians (mirrors the builder).
				final vExpr = rvToExpr(v);
				macro {
					final m = new h3d.Matrix();
					m.identity();
					m.colorHue(hxd.Math.degToRad($vExpr));
					new h2d.filter.ColorMatrix(m);
				};
			case FilterGlow(color, alpha, radius, gain, quality, smoothColor, knockout):
				final cExpr = rvToExpr(color);
				final aExpr = rvToExpr(alpha);
				final rExpr = rvToExpr(radius);
				final gExpr = rvToExpr(gain);
				final qExpr = rvToExpr(quality);
				if (knockout) {
					macro {
						final f = new h2d.filter.Glow($cExpr, $aExpr, $rExpr, $gExpr, $qExpr, $v{smoothColor});
						f.knockout = true;
						f;
					};
				} else {
					macro new h2d.filter.Glow($cExpr, $aExpr, $rExpr, $gExpr, $qExpr, $v{smoothColor});
				}
			case FilterBlur(radius, gain, quality, linear):
				final rExpr = rvToExpr(radius);
				final gExpr = rvToExpr(gain);
				final qExpr = rvToExpr(quality);
				final lExpr = rvToExpr(linear);
				macro new h2d.filter.Blur($rExpr, $gExpr, $qExpr, $lExpr);
			case FilterDropShadow(distance, angle, color, alpha, radius, gain, quality, smoothColor):
				final dExpr = rvToExpr(distance);
				final aExpr = rvToExpr(angle);
				final cExpr = rvToExpr(color);
				final alExpr = rvToExpr(alpha);
				final rExpr = rvToExpr(radius);
				final gExpr = rvToExpr(gain);
				final qExpr = rvToExpr(quality);
				macro new h2d.filter.DropShadow($dExpr, hxd.Math.degToRad($aExpr), $cExpr, $alExpr, $rExpr, $gExpr, $qExpr, $v{smoothColor});
			case FilterPixelOutline(mode, smoothColor):
				switch (mode) {
					case POKnockout(color, knockout):
						final cExpr = rvToExpr(color);
						final kExpr = rvToExpr(knockout);
						macro new bh.base.filters.PixelOutline(bh.base.filters.PixelOutlineFilterMode.Knockout($cExpr, $kExpr), $v{smoothColor});
					case POInlineColor(color, inlineColor):
						final cExpr = rvToExpr(color);
						final icExpr = rvToExpr(inlineColor);
						macro new bh.base.filters.PixelOutline(bh.base.filters.PixelOutlineFilterMode.InlineColor($cExpr, $icExpr), $v{smoothColor});
				}
			case FilterPaletteReplace(externalReference, paletteName, sourceRow, replacementRow):
				final srcExpr = rvToExpr(sourceRow);
				final dstExpr = rvToExpr(replacementRow);
				final extExpr:Expr = externalReference != null ? macro $v{externalReference} : macro null;
				macro this._pb.buildPaletteReplaceFilter($v{paletteName}, $srcExpr, $dstExpr, $extExpr);
			case FilterColorListReplace(sourceColors, replacementColors):
				// Color list replace — generate arrays of resolved colors
				final srcExprs:Array<Expr> = [];
				for (c in sourceColors) srcExprs.push(rvToExpr(c));
				final dstExprs:Array<Expr> = [];
				for (c in replacementColors) dstExprs.push(rvToExpr(c));
				final srcArr:Expr = {expr: EArrayDecl(srcExprs), pos: pos};
				final dstArr:Expr = {expr: EArrayDecl(dstExprs), pos: pos};
				macro bh.base.filters.ReplacePaletteShader.createAsColorsFilter($srcArr, $dstArr);
			case FilterCustom(name, args):
				// Generate runtime call to FilterManager — custom filters and the engine's shaders are resolved at runtime only
				final argsArr = customFilterArgsExpr(args, pos);
				final palette = macro (n:String) -> this._pb.paletteColors(n);
				previous != null
					? macro bh.base.FilterManager.customFilterIn($previous, $v{name}, $argsArr, $palette)
					: macro bh.base.FilterManager.buildCustomFilter($v{name}, $argsArr, $palette);
		};
	}

	// ==================== Factory / Public API ====================

	/** Generate instance class constructor: (pb:ProgrammableBuilder, params...) -> builds tree.
	 *  The instance extends h2d.Object, so super() is h2d.Object(). */
	static function generateInstanceConstructor(constructorExprs:Array<Expr>, pos:Position):Field {
		// Build constructor args: first is _pb, then typed params
		final ctorArgs:Array<FunctionArg> = [];
		ctorArgs.push({name: "_pb", type: macro :bh.multianim.ProgrammableBuilder});

		// Partition params: required first, optional last
		final orderedParams = getOrderedParams();
		for (name in orderedParams) {
			final def = paramDefs.get(name);
			final pubType = publicParamType(name, def.type);
			final hasDefault = def.defaultValue != null;
			ctorArgs.push({
				name: name,
				type: pubType,
				opt: hasDefault,
				value: hasDefault ? publicDefaultValue(name, def) : null,
			});
		}

		// Build constructor body
		final ctorBody:Array<Expr> = [];
		ctorBody.push(macro super());
		ctorBody.push(macro this._pb = _pb);

		// Create local vars for params with proper conversion (Bool -> Int, etc.)
		// These locals are named _paramName to match what constructorExprs references
		for (pName in paramNames) {
			final privateName = "_" + pName;
			final def = paramDefs.get(pName);
			final enumInfo = paramEnumTypes.get(pName);
			final convExpr:Expr = if (enumInfo != null && enumInfo.typePath == "Bool") {
				macro($i{pName} ? 1 : 0);
			} else if (def.type.match(PPTRange(_, _))) {
				// Built with a value within its range, as the builder (DEC-4)
				switch (def.type) {
					case PPTRange(from, to): macro bh.multianim.ParamValues.checkRange($v{pName}, $i{pName}, $v{from}, $v{to});
					default: macro $i{pName};
				}
			} else if (def.type == PPTUnsignedInt) {
				macro bh.multianim.ParamValues.checkUnsigned($v{pName}, $i{pName});
			} else if (def.type == PPTTile) {
				// An h2d.Tile or a file name, as the builder takes it
				macro _pb.tileParam($v{pName}, $i{pName}, "a tile parameter takes an h2d.Tile or a file name");
			} else if (def.type == PPTArray && def.defaultValue != null) {
				// Array params default to null in signature; apply parsed default here
				final defaultArr = resolvedParamToExpr(def.defaultValue, def.type);
				macro($i{pName} != null ? $i{pName} : $defaultArr);
			} else {
				macro $i{pName};
			};
			ctorBody.push({
				expr: EVars([{name: privateName, type: null, expr: convExpr, isFinal: false}]),
				pos: pos,
			});
		}

		// Tree building (param assignments, child elements)
		for (e in constructorExprs)
			ctorBody.push(e);

		ctorBody.push(macro this._applyVisibility());
		ctorBody.push(macro this._updateExpressions());
		if (Context.defined("MULTIANIM_DEV")) {
			ctorBody.push(macro this._liveHandle = bh.multianim.dev.HotReload.ReloadableRegistry.registerLiveFrom(
				_pb.resourceLoader, $v{currentManimPath}, $v{currentProgrammableName}, this));
		}

		return {
			name: "new",
			kind: FFun({
				args: ctorArgs,
				ret: null,
				expr: macro $b{ctorBody},
			}),
			access: [APublic],
			pos: pos,
		};
	}

	/** Generate factory create() method: loads builder, creates new instance, returns it. */
	static function generateFactoryCreate(pos:Position):Field {
		final hasTransitions = currentTransitions != null && currentTransitions.iterator().hasNext();
		// Build create() args (same typed params as instance constructor, minus _pb)
		final createArgs:Array<FunctionArg> = [];
		final orderedParams = getOrderedParams();
		for (name in orderedParams) {
			final def = paramDefs.get(name);
			final pubType = publicParamType(name, def.type);
			final hasDefault = def.defaultValue != null;
			createArgs.push({
				name: name,
				type: pubType,
				opt: hasDefault,
				value: hasDefault ? publicDefaultValue(name, def) : null,
			});
		}

		// Add optional placeholders parameter when programmable uses builderParameter placeholders
		if (hasBuilderParameterPlaceholders) {
			createArgs.push({
				name: "placeholders",
				type: macro :Null<Map<String, bh.multianim.MultiAnimBuilder.PlaceholderValues>>,
				opt: true,
				value: null,
			});
		}

		// Build create() body: load builder, create instance, return it
		final manimPathLit = macro $v{currentManimPath};

		// Build the new InstanceClass(this, param1, param2, ...) expression
		final newArgs:Array<Expr> = [macro this];
		for (name in orderedParams)
			newArgs.push(macro $i{name});

		final instTypePath = {pack: localClassPack, name: instanceClassName};
		final newExpr:Expr = {expr: ENew(instTypePath, newArgs), pos: pos};

		final createBody:Array<Expr> = [
			macro this._builder = this.resourceLoader.loadMultiAnim($manimPathLit),
		];
		if (hasBuilderParameterPlaceholders)
			createBody.push(macro this.setPlaceholderObjects(placeholders));
		if (hasTransitions) {
			createBody.push(macro final _inst = $newExpr);
			createBody.push(macro if (this.tweenManager != null) _inst.setTweenManager(this.tweenManager));
			createBody.push(macro return _inst);
		} else {
			createBody.push(macro return $newExpr);
		}

		final instType:ComplexType = TPath(instTypePath);
		return {
			name: "create",
			kind: FFun({
				args: createArgs,
				ret: instType,
				expr: macro $b{createBody},
			}),
			access: [APublic],
			pos: pos,
		};
	}

	/** Generate factory createFrom() method: takes anonymous struct with named params, creates new instance. */
	static function generateFactoryCreateFrom(pos:Position):Field {
		// 1. Build anonymous struct type: one field per param, optional fields use Null<T>
		final anonFields:Array<Field> = [];
		for (name in paramNames) {
			final def = paramDefs.get(name);
			final hasDefault = def.defaultValue != null;
			final baseType = publicParamType(name, def.type);
			final fieldType = if (hasDefault) nullableType(baseType, def.type) else baseType;

			anonFields.push({
				name: name,
				kind: FVar(fieldType, null),
				pos: pos,
				access: [],
				meta: hasDefault ? [{name: ":optional", params: [], pos: pos}] : [],
			});
		}
		final paramStructType:ComplexType = TAnonymous(anonFields);

		// 2. Build method body: extract values from struct with null-coalescing, then new Instance(this, ...)
		final manimPathLit = macro $v{currentManimPath};
		final bodyExprs:Array<Expr> = [
			macro this._builder = this.resourceLoader.loadMultiAnim($manimPathLit),
		];
		if (hasBuilderParameterPlaceholders)
			bodyExprs.push(macro this.setPlaceholderObjects(placeholders));

		final orderedParams = getOrderedParams();
		final newArgs:Array<Expr> = [macro this];

		for (name in orderedParams) {
			final def = paramDefs.get(name);
			final hasDefault = def.defaultValue != null;
			final fieldAccess:Expr = {expr: EField(macro params, name), pos: pos};

			if (hasDefault) {
				final defaultExpr = publicDefaultValue(name, def);
				final ternaryExpr:Expr = {
					expr: ETernary(
						{expr: EBinop(OpNotEq, fieldAccess, macro null), pos: pos},
						fieldAccess,
						defaultExpr
					),
					pos: pos,
				};
				final localName = "_arg_" + name;
				bodyExprs.push({
					expr: EVars([{name: localName, type: null, expr: ternaryExpr, isFinal: true}]),
					pos: pos,
				});
				newArgs.push(macro $i{localName});
			} else {
				newArgs.push(fieldAccess);
			}
		}

		final instTypePath = {pack: localClassPack, name: instanceClassName};
		final newExpr:Expr = {expr: ENew(instTypePath, newArgs), pos: pos};
		final hasTransitions = currentTransitions != null && currentTransitions.iterator().hasNext();
		if (hasTransitions) {
			bodyExprs.push(macro final _inst = $newExpr);
			bodyExprs.push(macro if (this.tweenManager != null) _inst.setTweenManager(this.tweenManager));
			bodyExprs.push(macro return _inst);
		} else {
			bodyExprs.push(macro return $newExpr);
		}

		final instType:ComplexType = TPath(instTypePath);
		final createFromArgs:Array<FunctionArg> = [{name: "params", type: paramStructType}];
		if (hasBuilderParameterPlaceholders) {
			createFromArgs.push({
				name: "placeholders",
				type: macro :Null<Map<String, bh.multianim.MultiAnimBuilder.PlaceholderValues>>,
				opt: true,
			});
		}
		return {
			name: "createFrom",
			kind: FFun({
				args: createFromArgs,
				ret: instType,
				expr: macro $b{bodyExprs},
			}),
			access: [APublic],
			pos: pos,
		};
	}

	/** Wrap a type in Null<T> for value types (Int, Float, Bool) to make them nullable in anonymous structs.
	 *  String is already nullable and doesn't need wrapping. */
	static function nullableType(baseType:ComplexType, defType:DefinitionType):ComplexType {
		return switch (defType) {
			case PPTString:
				baseType; // String is already nullable
			default:
				TPath({pack: [], name: "Null", params: [TPType(baseType)]});
		};
	}

	/** Get ordered params: required first, optional last */
	static function getOrderedParams():Array<String> {
		final requiredParams:Array<String> = [];
		final optionalParams:Array<String> = [];
		for (name in paramNames) {
			final def = paramDefs.get(name);
			if (def.defaultValue != null)
				optionalParams.push(name);
			else
				requiredParams.push(name);
		}
		return requiredParams.concat(optionalParams);
	}

	/** Get the public-facing type for a parameter (Bool for bool params, Int for enums, raw type otherwise) */
	static function publicParamType(name:String, type:DefinitionType):ComplexType {
		final enumInfo = paramEnumTypes.get(name);
		if (enumInfo != null) {
			if (enumInfo.typePath == "Bool")
				return macro :Bool;
			// Enum params use Int with static inline constants on the class
			return macro :Int;
		}
		// PPTColor: public API type stays Int so that default argument values remain literal
		// constants (Haxe forbids casts / abstracts as arg defaults). Int is the final form
		// for color values — Heaps AARRGGBB convention, top byte is alpha.
		if (type == PPTColor)
			return macro :Int;
		return paramFieldType(type);
	}

	/** Generate the default value expression for a parameter in the public API */
	static function publicDefaultValue(name:String, def:{defaultValue:ResolvedIndexParameters, type:DefinitionType}):Expr {
		final enumInfo = paramEnumTypes.get(name);
		if (enumInfo != null && enumInfo.typePath == "Bool") {
			// Bool param: Value(1) -> true, Value(0) -> false (matching parser convention)
			return switch (def.defaultValue) {
				case Index(idx, _): macro $v{idx != 0};
				case Value(val): macro $v{val != 0};
				default: macro false;
			};
		} else if (enumInfo != null) {
			// Enum param: just use the Int index directly
			return resolvedParamToExpr(def.defaultValue, def.type);
		}
		// Array params: Haxe doesn't allow non-constant default values, use null
		if (def.type == PPTArray)
			return macro null;
		return resolvedParamToExpr(def.defaultValue, def.type);
	}

	// ==================== Helpers ====================

	/** Check if a ReferenceableValue will produce a String expression */
	static function isStringRV(rv:ReferenceableValue):Bool {
		if (rv == null) return false;
		return switch (rv) {
			case RVString(_): true;
			case RVReference(ref):
				final def = paramDefs.get(ref);
				def != null && def.type == PPTString;
			case RVCallbacks(_, defaultValue): defaultValue == null || isStringRV(defaultValue);
			case RVCallbacksWithIndex(_, _, defaultValue): defaultValue == null || isStringRV(defaultValue);
			default: false;
		};
	}

	/** Whether `rv` reads an ext's output that may be no number (`$hero.out("animationNames")`: by its point's
	 *  description, any output not a float, an int or a bool). */
	static function hasTextExtOut(rv:ReferenceableValue):Bool {
		return switch rv {
			case RVMethodCall(ref, "out", [nameRV]) if (extNames.exists(ref)):
				final pointName = extPoints.get(ref);
				final info = pointName == null ? null : bh.multianim.ExtCatalog.find(pointName);
				final def = info == null ? null : switch nameRV {
					case RVString(n): bh.multianim.ExtCatalog.output(info, n);
					default: null;
				};
				def == null || !(def.type == OutFloat || def.type == OutInt || def.type == OutBool);
			case RVParenthesis(e) | EUnaryOp(_, e): hasTextExtOut(e);
			case EBinop(_, a, b): hasTextExtOut(a) || hasTextExtOut(b);
			case RVTernary(c, a, b): hasTextExtOut(c) || hasTextExtOut(a) || hasTextExtOut(b);
			default: false;
		};
	}

	/** True when `rv` resolves to a non-numeric value — a string (literal / string param /
	 *  string callback, via isStringRV) or an enum-param reference. Used by rvToExpr's == / !=
	 *  to pick string-equality codegen (forString operands) over the numeric comparison that
	 *  would emit `Int == String` for these operands. */
	static function isStringOrEnumRV(rv:ReferenceableValue):Bool {
		if (isStringRV(rv)) return true;
		return switch (rv) {
			case RVReference(ref):
				final def = paramDefs.get(ref);
				def != null && (switch (def.type) { case PPTEnum(_): true; default: false; });
			default: false;
		};
	}

	/** An operand of `==`/`!=` that is text, as the builder's `MultiAnimBuilder.isTextOperand`: a
	 *  string or enum (isStringOrEnumRV), an array iterator's value, a `@final` that stands for text.
	 *  A loop variable unrolled at compile time is a number. */
	static function isTextOperandRV(rv:ReferenceableValue):Bool {
		if (isStringOrEnumRV(rv))
			return true;
		return switch rv {
			case RVReference(ref):
				if (loopVarSubstitutions.exists(ref)) false;
				else if (runtimeLoopVars.exists(ref)) textLoopVars.exists(ref);
				else if (finalVarExprs.exists(ref)) isTextOperandRV(finalVarExprs.get(ref));
				else false;
			default: false;
		};
	}

	/** A `${…}` that puts text in arithmetic beside a number: only literals, references, unary
	 *  minus and `+ - * / %` in it, with a text operand and an operand that is not text. Text and
	 *  text alone is joined as before; a callback, a comparison or anything else is left to
	 *  rvToExpr as before. */
	static function textMeetsNumber(rv:ReferenceableValue):Bool {
		final seen = {text: false, other: false};
		return textArithmeticWalk(rv, seen) && seen.text && seen.other;
	}

	/** textMeetsNumber's walk: false on anything but literals, references, unary minus and
	 *  `+ - * / %`; notes in `seen` whether a text operand and another operand were met. */
	static function textArithmeticWalk(v:ReferenceableValue, seen:{text:Bool, other:Bool}):Bool {
		return switch v {
			case RVInteger(_) | RVFloat(_):
				seen.other = true;
				true;
			case RVString(_):
				seen.text = true;
				true;
			case RVReference(ref) if (!loopVarSubstitutions.exists(ref) && !runtimeLoopVars.exists(ref) && finalVarExprs.exists(ref)):
				textArithmeticWalk(finalVarExprs.get(ref), seen);
			case RVReference(_):
				if (isTextOperandRV(v)) seen.text = true else seen.other = true;
				true;
			case RVParenthesis(e) | EUnaryOp(_, e): textArithmeticWalk(e, seen);
			case EBinop(OpAdd | OpSub | OpMul | OpDiv | OpMod, a, b): textArithmeticWalk(a, seen) && textArithmeticWalk(b, seen);
			default: false;
		};
	}

	/** A `${…}` that textMeetsNumber accepts, worked out as the builder's resolveAsNumber does: text
	 *  read by Std.parseFloat, an enum's value and text + text not numbers (NaN, as not_a_number). */
	static function textNumberExpr(rv:ReferenceableValue):Expr {
		return switch rv {
			case RVInteger(i): macro($v{i} : Float);
			case RVFloat(f): macro($v{f} : Float);
			case RVString(s):
				final f = Std.parseFloat(s);
				Math.isNaN(f) ? macro Math.NaN : macro($v{f} : Float);
			case RVReference(ref) if (!loopVarSubstitutions.exists(ref) && !runtimeLoopVars.exists(ref) && finalVarExprs.exists(ref)):
				textNumberExpr(finalVarExprs.get(ref));
			case RVReference(ref) if (isTextOperandRV(rv)):
				final def = paramDefs.get(ref);
				final isEnum = def != null && !runtimeLoopVars.exists(ref) && (switch (def.type) { case PPTEnum(_): true; default: false; });
				isEnum ? macro Math.NaN : macro Std.parseFloat(${rvToExpr(rv, true)});
			case RVParenthesis(e): textNumberExpr(e);
			case EUnaryOp(_, e): macro -(${textNumberExpr(e)});
			case EBinop(OpAdd, a, b) if (isTextOperandRV(a) && isTextOperandRV(b)): macro Math.NaN;
			case EBinop(op, a, b):
				final l = textNumberExpr(a);
				final r = textNumberExpr(b);
				switch op {
					case OpAdd: macro($l + $r);
					case OpSub: macro($l - $r);
					case OpMul: macro($l * $r);
					case OpDiv: macro($l / $r);
					case OpMod: macro($l % $r);
					default: throw "textNumberExpr: textMeetsNumber lets no " + op + " in";
				}
			default: macro(${rvToExpr(rv, false)} : Float);
		};
	}

	/** `word` a bool word (`true`/`yes` 1, `false`/`no` 0) compared with `other`, a number (a bool
	 *  param's 1/0, an int): its value. -1 otherwise, text against text then. The builder's
	 *  MultiAnimBuilder.boolWordValue. */
	static function boolWordValue(word:ReferenceableValue, other:ReferenceableValue):Int {
		return switch word {
			case RVString(s) if (!isTextOperandRV(other)):
				switch s.toLowerCase() {
					case "true" | "yes": 1;
					case "false" | "no": 0;
					default: -1;
				}
			default: -1;
		};
	}

	static function paramFieldType(type:DefinitionType):ComplexType {
		return switch (type) {
			case PPTEnum(_): macro :Int;
			case PPTBool: macro :Int;
			case PPTInt | PPTUnsignedInt: macro :Int;
			case PPTColor: macro :Int;
			case PPTFloat: macro :Float;
			case PPTString: macro :String;
			case PPTRange(_, _): macro :Int;
			case PPTFlags(_): macro :Int;
			case PPTArray: macro :Array<String>;
			case PPTTile: macro :Dynamic;
			default: macro :Int;
		};
	}

	static function resolvedParamToExpr(rip:ResolvedIndexParameters, type:DefinitionType):Expr {
		if (rip == null)
			return macro 0;

		return switch (rip) {
			case Index(idx, _value):
				macro $v{idx};
			case Value(val):
				macro $v{val};
			case ValueF(val):
				macro $v{val};
			case Flag(f):
				macro $v{f};
			case StringValue(s):
				macro $v{s};
			case ArrayString(arr):
				final elements:Array<Expr> = [for (s in arr) macro $v{s}];
				{expr: EArrayDecl(elements), pos: (macro null).pos};
			default:
				macro null;
		};
	}

	// ==================== Data Block Codegen ====================

	/** Generate fields for a data class from a DataDef.
	 *  Enum types become enum abstracts over Int, record types become exposed classes,
	 *  scalar/array fields become public final fields. An array of a record with a key is a
	 *  `bh.multianim.data.DataTable` (rows found by id), with a class of its ids as constants
	 *  (`CardsCardId.Agree`), so code naming a row the file does not have does not compile; a pick is
	 *  a `bh.multianim.data.DataPick`, made in the constructor once the tables are there.
	 *  @param dataName The #name from the manim file (e.g., "gameData") — used for exposed type naming
	 *  @param className The internal data class name (e.g., "MultiProgrammable_GameData")
	 *  @param typePack Package for exposed record/enum types
	 *  @param mergeTypes Whether to deduplicate identical record/enum types
	 *  @param reads Whether its values count their reads (`readsSince`, `resetReads`; DataReads): each
	 *  value that holds no record a property whose getter adds one, each record told its path in the
	 *  constructor. Without it the statics say nothing and the fields are finals as ever.
	 */
	static function generateDataClass(dataDef:DataDef, dataName:String, className:String, typePack:Array<String>,
			mergeTypes:Bool, pos:Position, ?manimPath:String, reads:Bool = false):Array<Field> {
		var dataFields:Array<Field> = [];

		// Map from enum name → exposed type {pack, name}
		var enumTypeMap:Map<String, {pack:Array<String>, name:String}> = new Map();

		// Generate enum abstract types (before records, since records may reference enums)
		for (enumName => enumDef in dataDef.enums) {
			final exposedName = toPascalCase(dataName) + toPascalCase(enumName);

			// Check for mergeTypes dedup
			if (mergeTypes) {
				final sig = enumSignature(enumDef);
				final existing = mergedTypeCache.get(sig);
				if (existing != null) {
					enumTypeMap.set(enumName, existing);
					continue;
				}
			}

			// Check for type collision
			try {
				Context.getType(typePack.join(".") + (typePack.length > 0 ? "." : "") + exposedName);
				Context.fatalError('Type "$exposedName" already exists (collision with data enum "$enumName")', pos);
			} catch (_:Dynamic) {
				// Expected — type doesn't exist yet
			}

			final enumFields:Array<Field> = [];
			for (i in 0...enumDef.values.length) {
				enumFields.push({
					name: toPascalCase(enumDef.values[i]),
					kind: FVar(null),
					pos: pos,
				});
			}

			final typeInfo = {pack: typePack, name: exposedName};
			enumTypeMap.set(enumName, typeInfo);

			final enumTd:TypeDefinition = {
				pack: typePack,
				name: exposedName,
				pos: pos,
				kind: TDEnum,
				fields: enumFields,
			};
			Context.defineType(enumTd);

			if (mergeTypes) {
				mergedTypeCache.set(enumSignature(enumDef), typeInfo);
			}
		}

		// Map from record name → exposed type {pack, name}
		var recordTypeMap:Map<String, {pack:Array<String>, name:String}> = new Map();

		// Each record's type named before any is made: a record's field of another record is typed by
		// it whichever the block's map gives first (made in the map's order, a field of a record not
		// made yet was Dynamic, and read past its getters)
		final made:Array<String> = [];
		for (recordName => recordDef in dataDef.records) {
			final exposedName = toPascalCase(dataName) + toPascalCase(recordName);

			// Check for mergeTypes dedup (a record that counts its reads is not one that does not)
			final sig = (reads ? "reads:" : "") + recordSignature(recordDef);
			if (mergeTypes) {
				final existing = mergedTypeCache.get(sig);
				if (existing != null) {
					recordTypeMap.set(recordName, existing);
					continue;
				}
			}

			// Check for type collision
			try {
				Context.getType(typePack.join(".") + (typePack.length > 0 ? "." : "") + exposedName);
				Context.fatalError('Type "$exposedName" already exists (collision with data record "$recordName")', pos);
			} catch (_:Dynamic) {
				// Expected — type doesn't exist yet
			}

			final typeInfo = {pack: typePack, name: exposedName};
			recordTypeMap.set(recordName, typeInfo);
			if (mergeTypes)
				mergedTypeCache.set(sig, typeInfo);
			made.push(recordName);
		}

		// Generate exposed record types
		for (recordName in made) {
			final recordDef = dataDef.records.get(recordName);
			final exposedName = toPascalCase(dataName) + toPascalCase(recordName);
			final recordFields:Array<Field> = [];

			// Public final fields for each record field; counting its reads, a property each value
			// that holds no record, adding one to the count of its place in the record
			for (j in 0...recordDef.fields.length) {
				final rf = recordDef.fields[j];
				var ct = dataTypeToComplexType(rf.type, enumTypeMap, recordTypeMap);
				if (rf.optional) ct = TPath({pack: [], name: "Null", params: [TPType(ct)]});
				if (reads && !holdsRecords(rf.type)) {
					for (f in countedProperty(rf.name, ct, null, j, true, pos))
						recordFields.push(f);
					continue;
				}
				recordFields.push({
					name: rf.name,
					kind: FVar(ct, null),
					access: [APublic],
					pos: pos,
				});
			}
			if (reads)
				recordFields.push({
					name: "__counts",
					kind: FVar(macro :Null<Array<Int>>, macro null),
					access: [APublic],
					meta: [{name: ":noCompletion", pos: pos}],
					pos: pos,
				});

			// Constructor: new(field1, field2, ...) — optional fields have opt:true
			final ctorArgs:Array<FunctionArg> = [];
			final ctorAssigns:Array<Expr> = [];
			for (rf in recordDef.fields) {
				var ct = dataTypeToComplexType(rf.type, enumTypeMap, recordTypeMap);
				if (rf.optional) ct = TPath({pack: [], name: "Null", params: [TPType(ct)]});
				ctorArgs.push({name: rf.name, type: ct, opt: rf.optional});
				ctorAssigns.push(macro $p{["this", rf.name]} = $i{rf.name});
			}
			recordFields.push({
				name: "new",
				kind: FFun({args: ctorArgs, ret: null, expr: macro $b{ctorAssigns}}),
				access: [APublic],
				pos: pos,
			});

			final recordTd:TypeDefinition = {
				pack: typePack,
				name: exposedName,
				pos: pos,
				kind: TDClass(null, null, false, false, false),
				fields: recordFields,
			};
			Context.defineType(recordTd);
		}

		// A class of each keyed record's ids, as constants: CardsCardId.Agree is "agree".
		for (recordName => recordDef in dataDef.records) {
			if (recordDef.key == null) continue;
			generateDataIds(dataDef, dataName, recordName, typePack, pos);
		}

		// Counting reads: the class's own counts first, a count a field (those holding records never
		// add to theirs), and the statics that read them, which say nothing when it does not count
		final readsType:ComplexType = macro :bh.multianim.data.DataReads;
		if (reads) {
			dataFields.push({
				name: "__reads",
				kind: FVar(readsType, macro new bh.multianim.data.DataReads()),
				access: [AStatic, AFinal],
				meta: [{name: ":noCompletion", pos: pos}],
				pos: pos,
			});
			final topNames = [for (field in dataDef.fields) field.name];
			dataFields.push({
				name: "__counts",
				kind: FVar(macro :Array<Int>, macro __reads.track("", $v{topNames})),
				access: [AFinal],
				meta: [{name: ":noCompletion", pos: pos}],
				pos: pos,
			});
		}
		dataFields.push({
			name: "readsSince",
			doc: "The values' paths read since `resetReads()` (fear.seconds, all[agree].cost), with how many times; empty unless the class counts them (`-D manim_data_reads`, or `reads` in its `@:data`).",
			kind: FFun({args: [], ret: macro :Map<String, Int>, expr: reads ? macro return __reads.since() : macro return new Map<String, Int>()}),
			access: [APublic, AStatic],
			pos: pos,
		});
		dataFields.push({
			name: "resetReads",
			doc: "Every count of reads back to nothing.",
			kind: FFun({args: [], ret: macro :Void, expr: reads ? macro __reads.reset() : macro {}}),
			access: [APublic, AStatic],
			pos: pos,
		});

		// Generate public final fields for each data entry
		for (fieldIndex in 0...dataDef.fields.length) {
			final field = dataDef.fields[fieldIndex];
			final initExpr = dataValueToExpr(field.value, enumTypeMap, recordTypeMap, dataDef.enums, dataDef.records, pos);
			final record = DataSchema.tableRecord(dataDef, field);
			final key = record != null ? record.key : null;
			if (record != null && key != null) {
				// A table: its rows found by id, and what tools read of it (DataRegistry)
				final rowCT = dataTypeToComplexType(DVTRecord(record.name), enumTypeMap, recordTypeMap);
				final info = DataSchema.tableInfo(dataDef, field, record, manimPath, dataName);
				final tableName = '$dataName.' + field.name;
				final tableCT:ComplexType = TPath({pack: ["bh", "multianim", "data"], name: "DataTable", params: [TPType(rowCT)]});
				final newTable:Expr = {
					expr: ENew({pack: ["bh", "multianim", "data"], name: "DataTable", params: [TPType(rowCT)]},
						[macro $v{tableName}, macro $v{key}, initExpr, dataInfoToExpr(info, pos)]),
					pos: pos,
				};
				dataFields.push({
					name: field.name,
					kind: FVar(tableCT, newTable),
					access: [APublic, AFinal],
					pos: pos,
				});
				continue;
			}
			final fieldCT = dataTypeToComplexType(field.type, enumTypeMap, recordTypeMap);
			if (reads && !holdsRecords(field.type)) {
				for (f in countedProperty(field.name, fieldCT, initExpr, fieldIndex, false, pos))
					dataFields.push(f);
				continue;
			}
			dataFields.push({
				name: field.name,
				kind: FVar(fieldCT, initExpr),
				access: [APublic, AFinal],
				pos: pos,
			});
		}

		// A pick draws from a table made above: made in the constructor, once the tables are there.
		final ctorExprs:Array<Expr> = [];
		if (dataDef.picks != null) {
			for (pick in dataDef.picks) {
				final overRecord = DataSchema.overRecord(dataDef, pick);
				if (overRecord == null) Context.fatalError('data "$dataName": pick ' + pick.name + ' draws from ' + pick.over + ', which is not a table', pos);
				final rowCT = dataTypeToComplexType(DVTRecord(overRecord.name), enumTypeMap, recordTypeMap);
				final pickExprs:Array<Expr> = [];
				final through = pick.through;
				// A row's weight or chance: its own cell, or the cell of the row its ref field links to,
				// in whichever table of that record holds it (the tables are gathered once, for the pick).
				final shareBody:Expr = if (through == null) {
					final cell:Expr = {expr: EField(macro row, pick.by), pos: pos};
					macro return bh.multianim.data.DataPick.shareValue($cell);
				} else {
					final target = DataSchema.throughRecord(dataDef, pick);
					final tables = target == null ? [] : DataSchema.tablesOf(dataDef, target);
					if (tables.length == 0) Context.fatalError('data "$dataName": pick ' + pick.name + ' reads ' + pick.by + ' through $through, which links to no table', pos);
					final tableExprs:Array<Expr> = [for (t in tables) ({expr: EField(macro this, t.name), pos: pos} : Expr)];
					pickExprs.push(macro final linkedTables = [$a{tableExprs}]);
					final idExpr:Expr = {expr: EField(macro row, through), pos: pos};
					final cell:Expr = {expr: EField(macro linked, pick.by), pos: pos};
					macro {
						final linked = bh.multianim.data.DataTable.rowIn(linkedTables, $idExpr);
						return linked == null ? 0.0 : bh.multianim.data.DataPick.shareValue($cell);
					};
				};
				final shareFn:Expr = {
					expr: EFunction(FAnonymous, {args: [{name: "row", type: rowCT}], ret: macro :Float, expr: shareBody}),
					pos: pos,
				};
				final pickName = '$dataName.' + pick.name;
				final pickCT:ComplexType = TPath({pack: ["bh", "multianim", "data"], name: "DataPick", params: [TPType(rowCT)]});
				dataFields.push({
					name: pick.name,
					kind: FVar(pickCT, null),
					access: [APublic, AFinal],
					pos: pos,
				});
				final overExpr:Expr = {expr: EField(macro this, pick.over), pos: pos};
				final pickField:Expr = {expr: EField(macro this, pick.name), pos: pos};
				final newPick:Expr = {
					expr: ENew({pack: ["bh", "multianim", "data"], name: "DataPick", params: [TPType(rowCT)]},
						[macro $v{pickName}, overExpr, shareFn, dataInfoToExpr(DataSchema.pickInfo(pick, manimPath, dataName), pos)]),
					pos: pos,
				};
				pickExprs.push(macro $pickField = $newPick);
				ctorExprs.push(macro $b{pickExprs});
			}
		}

		// Counting reads: each record of the data told its path and given its counts, once the picks
		// are made (a pick's weights read while it is made are the engine's, not the game's)
		if (reads)
			for (field in dataDef.fields) {
				final record = DataSchema.tableRecord(dataDef, field);
				final here:Expr = {expr: EField(macro this, field.name), pos: pos};
				if (record != null && record.key != null) {
					final rows = DataSchema.rowsOf(field);
					for (i in 0...rows.length) {
						final id = DataSchema.rowId(rows[i], record);
						final row:Expr = {expr: EArray({expr: EField(here, "rows"), pos: pos}, macro $v{i}), pos: pos};
						stampReads(row, rows[i], DVTRecord(record.name), field.name + '[' + (id != null ? id : Std.string(i)) + ']', dataDef.records, ctorExprs, pos);
					}
				} else if (holdsRecords(field.type))
					stampReads(here, field.value, field.type, field.name, dataDef.records, ctorExprs, pos);
			}

		// Constructor: the fields are initialized inline; the picks are made here.
		dataFields.push({
			name: "new",
			kind: FFun({args: [], ret: null, expr: macro $b{ctorExprs}}),
			access: [APublic],
			pos: pos,
		});

		return dataFields;
	}

	/** Whether a data value's type holds a record (a record, or an array of them): its reads are its record's fields', never its own. */
	static function holdsRecords(type:DataValueType):Bool {
		return switch (type) {
			case DVTRecord(_): true;
			case DVTArray(element): holdsRecords(element);
			default: false;
		};
	}

	/** A value that counts its reads: a physical property whose getter adds one to `__counts[index]`
	 *  (a record's counts are null until its data's constructor gives them), with a setter for a
	 *  record's field, read-only (its initializer the value) for the data class's own. */
	static function countedProperty(name:String, ct:ComplexType, init:Null<Expr>, index:Int, record:Bool, pos:Position):Array<Field> {
		final fieldRef:Expr = {expr: EConst(CIdent(name)), pos: pos};
		final count:Expr = record ? (macro if (__counts != null) __counts[$v{index}]++) : (macro __counts[$v{index}]++);
		final fields:Array<Field> = [
			{
				name: name,
				kind: FProp("get", record ? "set" : "never", ct, init),
				access: [APublic],
				meta: [{name: ":isVar", pos: pos}],
				pos: pos,
			},
			{
				name: "get_" + name,
				kind: FFun({args: [], ret: ct, expr: macro {
					$count;
					return $fieldRef;
				}}),
				meta: [{name: ":noCompletion", pos: pos}],
				pos: pos,
			},
		];
		if (record)
			fields.push({
				name: "set_" + name,
				kind: FFun({args: [{name: "__value", type: ct}], ret: ct, expr: macro return $fieldRef = __value}),
				meta: [{name: ":noCompletion", pos: pos}],
				pos: pos,
			});
		return fields;
	}

	/** The constructor's lines that give each record of a value (the value itself, its records' records,
	 *  an array's items) its counts, tracked at its path: `defaultTier`, `tiers[1]`, `relics[amulet].look`. */
	static function stampReads(target:Expr, value:DataValue, type:DataValueType, path:String, records:Map<String, DataRecordDef>, out:Array<Expr>,
			pos:Position):Void {
		switch [value, type] {
			case [DVRecord(recordName, values), _]:
				final recordDef = records.get(recordName);
				if (recordDef == null) return;
				final names = [for (rf in recordDef.fields) rf.name];
				out.push(macro $target.__counts = __reads.track($v{path}, $v{names}));
				for (rf in recordDef.fields) {
					final v = values.get(rf.name);
					if (v != null && holdsRecords(rf.type))
						stampReads({expr: EField(target, rf.name), pos: pos}, v, rf.type, path + "." + rf.name, records, out, pos);
				}
			case [DVArray(items), DVTArray(element)] if (holdsRecords(element)):
				for (i in 0...items.length)
					stampReads({expr: EArray(target, macro $v{i}), pos: pos}, items[i], element, '$path[$i]', records, out, pos);
			default:
		}
	}

	/** What a table or a pick knows of itself (`DataTableInfo`, `DataPickInfo`: plain objects, arrays,
	 *  strings, numbers) as an expression. Annotation values (under `meta` and `rowMeta`) are Dynamic,
	 *  where an array of mixed values (`@note(2, "by hand")`) compiles only typed `Array<Dynamic>`. */
	static function dataInfoToExpr(value:Dynamic, pos:Position, inMeta:Bool = false):Expr {
		if (value == null) return macro null;
		if (Std.isOfType(value, Array)) {
			final items:Array<Dynamic> = value;
			final decl:Expr = {expr: EArrayDecl([for (item in items) dataInfoToExpr(item, pos, inMeta)]), pos: pos};
			return inMeta ? macro ($decl : Array<Dynamic>) : decl;
		}
		if (Std.isOfType(value, String) || Std.isOfType(value, Bool) || Std.isOfType(value, Float) || Std.isOfType(value, Int))
			return Context.makeExpr(value, pos);
		final fields:Array<ObjectField> = [];
		for (name in Reflect.fields(value))
			fields.push({field: name, quotes: Quoted, expr: dataInfoToExpr(Reflect.field(value, name), pos, inMeta || name == "meta" || name == "rowMeta")});
		return {expr: EObjectDecl(fields), pos: pos};
	}

	/** A class of a keyed record's ids as String constants, from every table of it in the block:
	 *  `CardsCardId.Agree` is "agree". A name the file does not have does not compile. Another
	 *  `@:data` of a block of the same name in the same package shares the class when its ids are the
	 *  same (the same block, read again); with other ids it is an error, not a class missing them. */
	static function generateDataIds(dataDef:DataDef, dataName:String, recordName:String, typePack:Array<String>, pos:Position):Void {
		final recordDef = dataDef.records.get(recordName);
		if (recordDef == null || recordDef.key == null) return;
		final exposedName = toPascalCase(dataName) + toPascalCase(recordName) + "Id";
		final typePath = typePack.concat([exposedName]).join(".");
		final names:Map<String, String> = new Map();
		final idFields:Array<Field> = [];
		for (table in DataSchema.tablesOf(dataDef, recordName))
			for (row in DataSchema.rowsOf(table)) {
				final id = DataSchema.rowId(row, recordDef);
				if (id == null) continue;
				// A quoted id may hold any character: only letters and digits make the name ("a b" is AB)
				var name = toPascalCase(~/[^A-Za-z0-9]+/g.replace(id, "_"));
				if (name.length == 0 || (name.charCodeAt(0) >= "0".code && name.charCodeAt(0) <= "9".code)) name = "Id" + name;
				final taken = names.get(name);
				if (taken == id) continue;
				if (taken != null)
					Context.fatalError('data "$dataName": ids "$taken" and "$id" of $recordName are both $exposedName.$name', pos);
				names.set(name, id);
				idFields.push({
					name: name,
					kind: FVar(macro :String, macro $v{id}),
					access: [APublic, AStatic, AInline],
					pos: pos,
				});
			}
		final made = dataIdsCache.get(typePath);
		if (made != null) {
			final differ = [for (name => id in names) if (made.get(name) != id) id];
			for (name => id in made)
				if (!names.exists(name)) differ.push(id);
			if (differ.length > 0) {
				differ.sort(Reflect.compare);
				Context.fatalError('data "$dataName": $typePath is made already, by another @:data of a block "$dataName" in this package, '
					+ 'and its $recordName ids are not these (' + differ.join(", ") + '); read one of the blocks into another package', pos);
			}
			return;
		}
		try {
			Context.getType(typePath);
			Context.fatalError('Type "$exposedName" already exists (collision with the ids of data record "$recordName")', pos);
		} catch (_:Dynamic) {
			// Expected — type doesn't exist yet
		}
		dataIdsCache.set(typePath, names);
		Context.defineType({
			pack: typePack,
			name: exposedName,
			pos: pos,
			kind: TDClass(null, null, false, true, false),
			fields: idFields,
		});
	}

	/** Build a signature string for a record definition (for mergeTypes dedup) */
	static function recordSignature(recordDef:DataRecordDef):String {
		var parts:Array<String> = [];
		for (rf in recordDef.fields) {
			final opt = rf.optional ? "?" : "";
			parts.push('$opt' + rf.name + ':' + dataValueTypeSignature(rf.type));
		}
		return parts.join(",");
	}

	/** Build a signature string for an enum definition (for mergeTypes dedup) */
	static function enumSignature(enumDef:DataEnumDef):String {
		return 'Enum(' + enumDef.values.join(",") + ')';
	}

	static function dataValueTypeSignature(type:DataValueType):String {
		return switch (type) {
			case DVTInt: "Int";
			case DVTFloat: "Float";
			case DVTString: "String";
			case DVTBool: "Bool";
			case DVTColor: "Color";
			case DVTEnum(enumName): 'Enum($enumName)';
			case DVTRecord(recordName): 'Record($recordName)';
			case DVTArray(elemType): 'Array<' + dataValueTypeSignature(elemType) + '>';
			case DVTRef(recordName): 'Ref($recordName)';
		};
	}

	/** Convert a DataValueType to a Haxe ComplexType */
	static function dataTypeToComplexType(type:DataValueType, enumTypeMap:Map<String, {pack:Array<String>, name:String}>,
			recordTypeMap:Map<String, {pack:Array<String>, name:String}>):ComplexType {
		return switch (type) {
			case DVTInt: macro :Int;
			case DVTFloat: macro :Float;
			case DVTString: macro :String;
			case DVTBool: macro :Bool;
			case DVTColor: macro :Int;
			case DVTEnum(enumName):
				final info = enumTypeMap.get(enumName);
				if (info == null) macro :Int;
				else TPath({pack: info.pack, name: info.name});
			case DVTRecord(recordName):
				final info = recordTypeMap.get(recordName);
				if (info == null) macro :Dynamic;
				else TPath({pack: info.pack, name: info.name});
			case DVTArray(elemType):
				final elemCT = dataTypeToComplexType(elemType, enumTypeMap, recordTypeMap);
				TPath({pack: [], name: "Array", params: [TPType(elemCT)]});
			case DVTRef(_): macro :String;
		};
	}

	/** Convert a DataValue to a Haxe expression for field initialization */
	static function dataValueToExpr(value:DataValue, enumTypeMap:Map<String, {pack:Array<String>, name:String}>,
			recordTypeMap:Map<String, {pack:Array<String>, name:String}>,
			enums:Map<String, DataEnumDef>, records:Map<String, DataRecordDef>, pos:Position):Expr {
		return switch (value) {
			case DVInt(v): {expr: EConst(CInt('$v')), pos: pos};
			case DVFloat(v): {expr: EConst(CFloat('$v')), pos: pos};
			case DVString(v): {expr: EConst(CString(v)), pos: pos};
			case DVRef(_, id): {expr: EConst(CString(id)), pos: pos};
			case DVBool(v): {expr: EConst(CIdent(v ? "true" : "false")), pos: pos};
			case DVEnumValue(enumName, value):
				final info = enumTypeMap.get(enumName);
				if (info != null) {
					// Build fully-qualified enum constructor: pack.EnumType.Constructor
					var typeExpr:Expr = {expr: EConst(CIdent(info.pack.length > 0 ? info.pack[0] : info.name)), pos: pos};
					if (info.pack.length > 0) {
						for (i in 1...info.pack.length)
							typeExpr = {expr: EField(typeExpr, info.pack[i]), pos: pos};
						typeExpr = {expr: EField(typeExpr, info.name), pos: pos};
					}
					{expr: EField(typeExpr, toPascalCase(value)), pos: pos};
				} else {
					// Fallback: use string value
					{expr: EConst(CString(value)), pos: pos};
				}
			case DVArray(elements):
				final elemExprs = [for (e in elements) dataValueToExpr(e, enumTypeMap, recordTypeMap, enums, records, pos)];
				{expr: EArrayDecl(elemExprs), pos: pos};
			case DVRecord(recordName, fields):
				final info = recordTypeMap.get(recordName);
				final recordDef = records.get(recordName);
				final ctorArgs:Array<Expr> = [];
				if (recordDef != null) {
					for (rf in recordDef.fields) {
						final val = fields.get(rf.name);
						if (val != null)
							ctorArgs.push(dataValueToExpr(val, enumTypeMap, recordTypeMap, enums, records, pos));
						else if (rf.optional)
							ctorArgs.push(macro null);
					}
				}
				if (info != null)
					{expr: ENew({pack: info.pack, name: info.name}, ctorArgs), pos: pos}
				else
					macro null;
		};
	}

	static function slotHandleFieldName(key:MacroSlotKey):String {
		return switch key {
			case Named(name): "_slotHandle_" + identPart(name);
			case Indexed(name, index): "_slotHandle_" + identPart(name) + "_" + index;
			case Indexed2D(name, indexX, indexY): "_slotHandle_" + identPart(name) + "_" + indexX + "_" + indexY;
		};
	}

	/** A slot site's handle field: the key's own, or — when the key is taken by sites that are all
	 *  in mutually exclusive arms with this one — the same with an `_alt<n>` suffix (builder parity:
	 *  one slot name per arm, the shown one answers). A key that recurs otherwise keeps the plain
	 *  name, and the finalize pass rejects the duplicate field. */
	static function siteSlotHandleField(key:MacroSlotKey, node:Node):String {
		final base = slotHandleFieldName(key);
		var taken = 0;
		for (e in slotEntries)
			if (slotHandleFieldName(e.key) == base) {
				if (!bh.multianim.ConditionalArms.exclusive(e.node, node)) return base;
				taken++;
			}
		return taken == 0 ? base : base + "_alt" + taken;
	}

	/** `return` of a slot key's handle: with alternatives in exclusive arms, the one drawn under
	 *  this instance (else the first). */
	static function shownSlotReturn(fields:Array<String>):Expr {
		if (fields.length == 1) return macro return $p{["this", fields[0]]};
		final checks:Array<Expr> = [];
		for (f in fields)
			checks.push(macro {
				final _h = $p{["this", f]};
				if (_h != null && bh.multianim.LiveProgrammable.LiveProgrammableTools.isDrawnUnder(_h.container, this))
					return _h;
			});
		checks.push(macro return $p{["this", fields[0]]});
		return macro $b{checks};
	}

	/** The handle fields of every site of each slot key (by its plain field name). */
	static function slotHandleFieldsByKey():Map<String, Array<String>> {
		final byKey = new Map<String, Array<String>>();
		for (e in slotEntries) {
			final base = slotHandleFieldName(e.key);
			var list = byKey.get(base);
			if (list == null) {
				list = [];
				byKey.set(base, list);
			}
			if (!list.contains(e.handleField)) list.push(e.handleField);
		}
		return byKey;
	}

	static function toPascalCase(s:String):String {
		final parts = s.split("-").join("_").split("_");
		var result = "";
		for (part in parts) {
			if (part.length > 0)
				result += part.charAt(0).toUpperCase() + part.substr(1);
		}
		return result;
	}

	// ==================== Paths/Curves/AnimatedPath Factory Methods ====================

	static function generatePathsFactoryMethods(pathsDef:PathsDef, factoryFields:Array<Field>, pos:Position):Void {
		// Builder-fallback bodies load the builder themselves: create() may not have run yet
		final manimPathLit = macro $v{currentManimPath};

		// Generic getPath(name, ?normalization) method - still uses builder for dynamic name
		factoryFields.push(makeMethod("getPath", [
			macro this.ensureBuilder($manimPathLit),
			macro return this.buildPath(name, normalization)
		], [
			{name: "name", type: macro :String},
			{name: "normalization", type: macro :Null<bh.paths.MultiAnimPaths.PathNormalization>, opt: true},
		], macro :bh.paths.MultiAnimPaths.Path, [APublic], pos));

		// Per-path typed methods: getPath_<name>(?startPoint, ?endPoint) with inline construction
		for (pathName => pathDef in pathsDef) {
			var resolved = resolvePathToExprs(pathDef);
			if (resolved != null) {
				// Pre-compute normalized ranges at compile time
				var totalLength = 0.0;
				for (l in resolved.lengths) totalLength += l;

				if (totalLength > 0) {
					// Compute normalized startRange/endRange for each segment
					var startRanges:Array<Float> = [];
					var endRanges:Array<Float> = [];
					var cumulative = 0.0;
					for (l in resolved.lengths) {
						startRanges.push(cumulative / totalLength);
						cumulative += l;
						endRanges.push(cumulative / totalLength);
					}

					// Rewrite exprs to use SinglePath.withRange() with pre-normalized ranges
					var rangedExprs:Array<Expr> = [];
					for (i in 0...resolved.exprs.length) {
						var origExpr = resolved.exprs[i];
						var sr = startRanges[i];
						var er = endRanges[i];
						switch origExpr.expr {
							case ENew(_, args) if (args.length == 3):
								rangedExprs.push(macro bh.paths.MultiAnimPaths.SinglePath.withRange(
									${args[0]}, ${args[1]}, ${args[2]}, $v{sr}, $v{er}
								));
							default:
								rangedExprs.push(origExpr);
						}
					}

					// Normalize checkpoint rates
					var cpNames:Array<Expr> = [for (n in resolved.checkpointNames) macro $v{n}];
					var cpRates:Array<Expr> = [for (l in resolved.checkpointLengths) macro $v{l / totalLength}];
					var cpNamesExpr:Expr = {expr: EArrayDecl(cpNames), pos: pos};
					var cpRatesExpr:Expr = {expr: EArrayDecl(cpRates), pos: pos};

					// Compute endpoint from last segment's end point
					var lastExpr = resolved.exprs[resolved.exprs.length - 1];
					var endpointExpr:Expr = switch lastExpr.expr {
						case ENew(_, args) if (args.length >= 2): args[1];
						default: macro new bh.base.FPoint(0, 0);
					};

					// Generate cached path field for lazy initialization
					var cacheFieldName = "_cachedPath_" + sanitizeIdentifier(pathName);
					factoryFields.push(makeField(cacheFieldName,
						FVar(macro :bh.paths.MultiAnimPaths.Path, macro null),
						[], pos));

					var arrExpr:Expr = {expr: EArrayDecl(rangedExprs), pos: pos};
					var cacheIdent = cacheFieldName;
					factoryFields.push(makeMethod("getPath_" + sanitizeIdentifier(pathName), [
						macro {
							if (normalization != null) {
								// Dynamic transform requested — build fresh path and apply transform
								var basePath = bh.paths.MultiAnimPaths.Path.fromPrecomputed(
									$arrExpr, $v{totalLength}, $cpNamesExpr, $cpRatesExpr, $endpointExpr
								);
								return basePath.applyTransform(normalization);
							}
							// Return cached base path
							if ($i{cacheIdent} == null) {
								$i{cacheIdent} = bh.paths.MultiAnimPaths.Path.fromPrecomputed(
									$arrExpr, $v{totalLength}, $cpNamesExpr, $cpRatesExpr, $endpointExpr
								);
							}
							return $i{cacheIdent};
						}
					], [
						{name: "normalization", type: macro :Null<bh.paths.MultiAnimPaths.PathNormalization>, opt: true},
					], macro :bh.paths.MultiAnimPaths.Path, [APublic], pos));
				} else {
					// Zero-length path — use regular constructor
					var arrExpr:Expr = {expr: EArrayDecl(resolved.exprs), pos: pos};
					factoryFields.push(makeMethod("getPath_" + sanitizeIdentifier(pathName), [
						macro {
							var basePath = new bh.paths.MultiAnimPaths.Path($arrExpr);
							if (normalization != null)
								return basePath.applyTransform(normalization);
							return basePath;
						}
					], [
						{name: "normalization", type: macro :Null<bh.paths.MultiAnimPaths.PathNormalization>, opt: true},
					], macro :bh.paths.MultiAnimPaths.Path, [APublic], pos));
				}
			} else {
				// Fallback to builder for paths with parameter references
				final nameExpr:Expr = macro $v{pathName};
				factoryFields.push(makeMethod("getPath_" + sanitizeIdentifier(pathName), [
					macro this.ensureBuilder($manimPathLit),
					macro return this.buildPath($nameExpr, normalization)
				], [
					{name: "normalization", type: macro :Null<bh.paths.MultiAnimPaths.PathNormalization>, opt: true},
				], macro :bh.paths.MultiAnimPaths.Path, [APublic], pos));
			}
		}
	}

	/** Try to resolve a ReferenceableValue to a Float at compile time. Returns null if it contains references. */
	static function tryResolveFloat(rv:ReferenceableValue):Null<Float> {
		if (rv == null) return null;
		return switch (rv) {
			case RVFloat(f): f;
			case RVInteger(i): cast(i, Float);
			case EBinop(op, e1, e2):
				var l = tryResolveFloat(e1);
				var r = tryResolveFloat(e2);
				if (l == null || r == null) null;
				else
					switch (op) {
						case OpAdd: l + r;
						case OpSub: l - r;
						case OpMul: l * r;
						case OpDiv: l / r;
						case OpMod: l % r;
						case OpIntegerDiv: Math.floor(l / r);
						default: null;
					};
			case EUnaryOp(_, e):
				var v = tryResolveFloat(e);
				if (v != null) -v else null;
			case RVParenthesis(e): tryResolveFloat(e);
			default: null;
		};
	}

	/** Try to resolve a Coordinates to (x, y) at compile time. Returns null if it contains references. */
	static function tryResolveCoordinate(coord:bh.multianim.CoordinateSystems.Coordinates):{x:Float, y:Float} {
		return switch coord {
			case ZERO: {x: 0.0, y: 0.0};
			case OFFSET(xr, yr):
				var x = tryResolveFloat(xr);
				var y = tryResolveFloat(yr);
				if (x != null && y != null) {x: x, y: y} else null;
			default: null;
		};
	}

	/** Resolve an entire path definition to pre-computed path data at compile time.
	 *  Returns null if any value cannot be resolved (contains parameter references).
	 *  Returns exprs with SinglePath.withRange() calls (pre-normalized), plus totalLength, checkpoints, and endpoint. */
	static function resolvePathToExprs(pathDef:Array<ParsedPaths>):Null<{
		exprs:Array<Expr>,
		lengths:Array<Float>,
		checkpointNames:Array<String>,
		checkpointLengths:Array<Float>
	}> {
		var exprs:Array<Expr> = [];
		var lengths:Array<Float> = [];
		var checkpointNames:Array<String> = [];
		var checkpointLengths:Array<Float> = []; // cumulative length at each checkpoint
		var px:Float = 0.0, py:Float = 0.0;
		var angle:Float = 0.0;

		for (cmd in pathDef) {
			switch cmd {
				case LineTo(endCoord, mode):
					var end = tryResolveCoordinate(endCoord);
					if (end == null) return null;
					var ex:Float, ey:Float;
					switch mode {
						case PCMAbsolute:
							ex = end.x;
							ey = end.y;
						case PCMRelative | null:
							ex = px + end.x;
							ey = py + end.y;
					}
					exprs.push(macro new bh.paths.MultiAnimPaths.SinglePath(
						new bh.base.FPoint($v{px}, $v{py}),
						new bh.base.FPoint($v{ex}, $v{ey}),
						bh.paths.MultiAnimPaths.PathType.Line
					));
					lengths.push(lineLength(px, py, ex, ey));
					angle = Math.atan2(ey - py, ex - px);
					px = ex;
					py = ey;

				case Forward(distance):
					var d = tryResolveFloat(distance);
					if (d == null) return null;
					var ex = px + d * Math.cos(angle);
					var ey = py + d * Math.sin(angle);
					exprs.push(macro new bh.paths.MultiAnimPaths.SinglePath(
						new bh.base.FPoint($v{px}, $v{py}),
						new bh.base.FPoint($v{ex}, $v{ey}),
						bh.paths.MultiAnimPaths.PathType.Line
					));
					lengths.push(lineLength(px, py, ex, ey));
					px = ex;
					py = ey;

				case TurnDegrees(angleDelta):
					var ad = tryResolveFloat(angleDelta);
					if (ad == null) return null;
					angle += ad * Math.PI / 180.0;
					// Normalize angle to [-PI, PI]
					while (angle > Math.PI) angle -= 2 * Math.PI;
					while (angle < -Math.PI) angle += 2 * Math.PI;

				case Arc(radius, angleDelta):
					var r = tryResolveFloat(radius);
					var ad = tryResolveFloat(angleDelta);
					if (r == null || ad == null) return null;
					var angleDeltaRad = ad * Math.PI / 180.0;
					var perpAngle = angle + (ad > 0 ? Math.PI / 2 : -Math.PI / 2);
					var cx = px + r * Math.cos(perpAngle);
					var cy = py + r * Math.sin(perpAngle);
					var startAngle = Math.atan2(py - cy, px - cx);
					var endAngle = startAngle + angleDeltaRad;
					var ex = cx + r * Math.cos(endAngle);
					var ey = cy + r * Math.sin(endAngle);
					exprs.push(macro new bh.paths.MultiAnimPaths.SinglePath(
						new bh.base.FPoint($v{px}, $v{py}),
						new bh.base.FPoint($v{ex}, $v{ey}),
						bh.paths.MultiAnimPaths.PathType.Arc(new bh.base.FPoint($v{cx}, $v{cy}), $v{startAngle}, $v{r}, $v{ad})
					));
					lengths.push(arcLength(r, ad));
					angle += angleDeltaRad;
					px = ex;
					py = ey;

				case Checkpoint(name):
					// Record checkpoint - don't add to exprs/lengths (will be filtered out)
					var cumulativeLength = 0.0;
					for (l in lengths) cumulativeLength += l;
					checkpointNames.push(name);
					checkpointLengths.push(cumulativeLength);

				case Bezier2To(endCoord, controlCoord, mode, smoothing):
					var end = tryResolveCoordinate(endCoord);
					var control = tryResolveCoordinate(controlCoord);
					if (end == null || control == null) return null;
					var ex:Float, ey:Float, ctrlX:Float, ctrlY:Float;
					switch mode {
						case PCMAbsolute:
							ex = end.x;
							ey = end.y;
							ctrlX = control.x;
							ctrlY = control.y;
						case PCMRelative | null:
							ex = px + end.x;
							ey = py + end.y;
							ctrlX = px + control.x;
							ctrlY = py + control.y;
					}
					var pxDist = getSmoothingDistanceCompileTime(smoothing, px, py, ctrlX, ctrlY);
					if (pxDist == null) return null;
					if (pxDist > 0) {
						var smoothX = px + pxDist * Math.cos(angle);
						var smoothY = py + pxDist * Math.sin(angle);
						exprs.push(macro new bh.paths.MultiAnimPaths.SinglePath(
							new bh.base.FPoint($v{px}, $v{py}),
							new bh.base.FPoint($v{ex}, $v{ey}),
							bh.paths.MultiAnimPaths.PathType.Bezier3(
								new bh.base.FPoint($v{smoothX}, $v{smoothY}),
								new bh.base.FPoint($v{ctrlX}, $v{ctrlY}),
								new bh.base.FPoint($v{ex}, $v{ey})
							)
						));
						lengths.push(bezier3Length(px, py, smoothX, smoothY, ctrlX, ctrlY, ex, ey));
					} else {
						exprs.push(macro new bh.paths.MultiAnimPaths.SinglePath(
							new bh.base.FPoint($v{px}, $v{py}),
							new bh.base.FPoint($v{ex}, $v{ey}),
							bh.paths.MultiAnimPaths.PathType.Bezier3(
								new bh.base.FPoint($v{px}, $v{py}),
								new bh.base.FPoint($v{ctrlX}, $v{ctrlY}),
								new bh.base.FPoint($v{ex}, $v{ey})
							)
						));
						lengths.push(bezier3Length(px, py, px, py, ctrlX, ctrlY, ex, ey));
					}
					angle = Math.atan2(ey - ctrlY, ex - ctrlX);
					px = ex;
					py = ey;

				case Bezier3To(endCoord, control1Coord, control2Coord, mode, smoothing):
					var end = tryResolveCoordinate(endCoord);
					var c1 = tryResolveCoordinate(control1Coord);
					var c2 = tryResolveCoordinate(control2Coord);
					if (end == null || c1 == null || c2 == null) return null;
					var ex:Float, ey:Float, c1x:Float, c1y:Float, c2x:Float, c2y:Float;
					switch mode {
						case PCMAbsolute:
							ex = end.x;
							ey = end.y;
							c1x = c1.x;
							c1y = c1.y;
							c2x = c2.x;
							c2y = c2.y;
						case PCMRelative | null:
							ex = px + end.x;
							ey = py + end.y;
							c1x = px + c1.x;
							c1y = py + c1.y;
							c2x = px + c2.x;
							c2y = py + c2.y;
					}
					var pxDist = getSmoothingDistanceCompileTime(smoothing, px, py, c1x, c1y);
					if (pxDist == null) return null;
					if (pxDist > 0) {
						var smoothX = px + pxDist * Math.cos(angle);
						var smoothY = py + pxDist * Math.sin(angle);
						exprs.push(macro new bh.paths.MultiAnimPaths.SinglePath(
							new bh.base.FPoint($v{px}, $v{py}),
							new bh.base.FPoint($v{ex}, $v{ey}),
							bh.paths.MultiAnimPaths.PathType.Bezier4(
								new bh.base.FPoint($v{smoothX}, $v{smoothY}),
								new bh.base.FPoint($v{c1x}, $v{c1y}),
								new bh.base.FPoint($v{c2x}, $v{c2y}),
								new bh.base.FPoint($v{ex}, $v{ey})
							)
						));
						lengths.push(bezier4Length(px, py, smoothX, smoothY, c1x, c1y, c2x, c2y, ex, ey));
					} else {
						exprs.push(macro new bh.paths.MultiAnimPaths.SinglePath(
							new bh.base.FPoint($v{px}, $v{py}),
							new bh.base.FPoint($v{ex}, $v{ey}),
							bh.paths.MultiAnimPaths.PathType.Bezier4(
								new bh.base.FPoint($v{px}, $v{py}),
								new bh.base.FPoint($v{c1x}, $v{c1y}),
								new bh.base.FPoint($v{c2x}, $v{c2y}),
								new bh.base.FPoint($v{ex}, $v{ey})
							)
						));
						lengths.push(bezier4Length(px, py, px, py, c1x, c1y, c2x, c2y, ex, ey));
					}
					angle = Math.atan2(ey - c2y, ex - c2x);
					px = ex;
					py = ey;

				case Close:
					// Close back to start of first segment
					var closeX:Float = 0.0;
					var closeY:Float = 0.0;
					// We can't easily get the start of first segment from exprs at compile time;
					// fall back to builder
					return null;

				case MoveTo(target, mode):
					var t = tryResolveCoordinate(target);
					if (t == null) return null;
					switch mode {
						case PCMAbsolute:
							angle = Math.atan2(t.y - py, t.x - px);
							px = t.x;
							py = t.y;
						case PCMRelative | null:
							var nx = px + t.x;
							var ny = py + t.y;
							angle = Math.atan2(ny - py, nx - px);
							px = nx;
							py = ny;
					}

				case Spiral(radiusStart, radiusEnd, angleDelta):
					var rStart = tryResolveFloat(radiusStart);
					var rEnd = tryResolveFloat(radiusEnd);
					var ad = tryResolveFloat(angleDelta);
					if (rStart == null || rEnd == null || ad == null) return null;
					var angleDeltaRad = ad * Math.PI / 180.0;
					var perpAngle = angle + (ad > 0 ? Math.PI / 2 : -Math.PI / 2);
					var cx = px + rStart * Math.cos(perpAngle);
					var cy = py + rStart * Math.sin(perpAngle);
					var sa = Math.atan2(py - cy, px - cx);
					var ea = sa + angleDeltaRad;
					var ex = cx + rEnd * Math.cos(ea);
					var ey = cy + rEnd * Math.sin(ea);
					exprs.push(macro new bh.paths.MultiAnimPaths.SinglePath(
						new bh.base.FPoint($v{px}, $v{py}),
						new bh.base.FPoint($v{ex}, $v{ey}),
						bh.paths.MultiAnimPaths.PathType.Spiral(
							new bh.base.FPoint($v{cx}, $v{cy}), $v{sa}, $v{rStart}, $v{rEnd}, $v{ad}
						)
					));
					lengths.push(spiralLength(cx, cy, sa, rStart, rEnd, ad));
					angle += angleDeltaRad;
					px = ex;
					py = ey;

				case Wave(amplitude, wavelength, count):
					var amp = tryResolveFloat(amplitude);
					var wl = tryResolveFloat(wavelength);
					var cnt = tryResolveFloat(count);
					if (amp == null || wl == null || cnt == null) return null;
					var totalLength = wl * cnt;
					var ex = px + totalLength * Math.cos(angle);
					var ey = py + totalLength * Math.sin(angle);
					final a = angle; // capture for macro
					exprs.push(macro new bh.paths.MultiAnimPaths.SinglePath(
						new bh.base.FPoint($v{px}, $v{py}),
						new bh.base.FPoint($v{ex}, $v{ey}),
						bh.paths.MultiAnimPaths.PathType.Wave($v{amp}, $v{wl}, $v{cnt}, $v{a})
					));
					lengths.push(waveLength(px, py, amp, wl, cnt, a));
					px = ex;
					py = ey;

				case Heights(_, _, _):
					// A path with heights is built by the builder: its lengths and ranges are in three dimensions
					return null;
			}
		}
		return if (exprs.length > 0) {exprs: exprs, lengths: lengths, checkpointNames: checkpointNames, checkpointLengths: checkpointLengths} else null;
	}

	/** Compute smoothing distance at compile time. Returns null if the smoothing value contains references. */
	static function getSmoothingDistanceCompileTime(smoothing:Null<SmoothingType>, sx:Float, sy:Float, cx:Float, cy:Float):Null<Float> {
		if (smoothing == null) {
			// Auto smoothing - 50% of distance to control point
			return Math.sqrt((sx - cx) * (sx - cx) + (sy - cy) * (sy - cy)) * 0.5;
		}
		return switch smoothing {
			case STNone: 0.0;
			case STAuto: Math.sqrt((sx - cx) * (sx - cx) + (sy - cy) * (sy - cy)) * 0.5;
			case STDistance(value): tryResolveFloat(value);
		};
	}

	/** Compute line length at compile time. */
	static inline function lineLength(sx:Float, sy:Float, ex:Float, ey:Float):Float {
		return Math.sqrt((ex - sx) * (ex - sx) + (ey - sy) * (ey - sy));
	}

	/** Compute arc length at compile time. */
	static inline function arcLength(radius:Float, angleDeltaDeg:Float):Float {
		return radius * Math.abs(angleDeltaDeg * Math.PI / 180.0);
	}

	/** Estimate bezier3 (cubic) length at compile time via sampling. */
	static function bezier3Length(sx:Float, sy:Float, c1x:Float, c1y:Float, c2x:Float, c2y:Float, ex:Float, ey:Float):Float {
		// Points: P0=start, P1=c1, P2=c2, P3=end — cubic bezier with 8 sample steps
		var length = 0.0;
		var lastX = sx, lastY = sy;
		for (i in 1...9) {
			var t = i / 8.0;
			var mt = 1.0 - t;
			var mt2 = mt * mt;
			var t2 = t * t;
			var px = mt2 * mt * sx + 3 * mt2 * t * c1x + 3 * mt * t2 * c2x + t2 * t * ex;
			var py = mt2 * mt * sy + 3 * mt2 * t * c1y + 3 * mt * t2 * c2y + t2 * t * ey;
			length += Math.sqrt((px - lastX) * (px - lastX) + (py - lastY) * (py - lastY));
			lastX = px;
			lastY = py;
		}
		return length;
	}

	/** Estimate bezier4 (quartic) length at compile time via sampling. */
	static function bezier4Length(sx:Float, sy:Float, c1x:Float, c1y:Float, c2x:Float, c2y:Float, c3x:Float, c3y:Float, ex:Float, ey:Float):Float {
		var length = 0.0;
		var lastX = sx, lastY = sy;
		for (i in 1...13) {
			var t = i / 12.0;
			var mt = 1.0 - t;
			var mt2 = mt * mt;
			var mt3 = mt2 * mt;
			var mt4 = mt3 * mt;
			var t2 = t * t;
			var t3 = t2 * t;
			var t4 = t3 * t;
			var px = mt4 * sx + 4 * mt3 * t * c1x + 6 * mt2 * t2 * c2x + 4 * mt * t3 * c3x + t4 * ex;
			var py = mt4 * sy + 4 * mt3 * t * c1y + 6 * mt2 * t2 * c2y + 4 * mt * t3 * c3y + t4 * ey;
			length += Math.sqrt((px - lastX) * (px - lastX) + (py - lastY) * (py - lastY));
			lastX = px;
			lastY = py;
		}
		return length;
	}

	/** Estimate spiral length at compile time via sampling. */
	static function spiralLength(cx:Float, cy:Float, startAngle:Float, rStart:Float, rEnd:Float, angleDeltaDeg:Float):Float {
		var angleDeltaRad = angleDeltaDeg * Math.PI / 180.0;
		var sx = cx + rStart * Math.cos(startAngle);
		var sy = cy + rStart * Math.sin(startAngle);
		var length = 0.0;
		var lastX = sx, lastY = sy;
		for (i in 1...17) {
			var rate = i / 16.0;
			var currentAngle = startAngle + angleDeltaRad * rate;
			var r = rStart + (rEnd - rStart) * rate;
			var px = cx + r * Math.cos(currentAngle);
			var py = cy + r * Math.sin(currentAngle);
			length += Math.sqrt((px - lastX) * (px - lastX) + (py - lastY) * (py - lastY));
			lastX = px;
			lastY = py;
		}
		return length;
	}

	/** Estimate wave length at compile time via sampling. */
	static function waveLength(sx:Float, sy:Float, amp:Float, wl:Float, cnt:Float, dirAngle:Float):Float {
		var totalLen = wl * cnt;
		var steps = Std.int(Math.max(16, Math.ceil(cnt * 8)));
		var cosD = Math.cos(dirAngle);
		var sinD = Math.sin(dirAngle);
		var length = 0.0;
		var lastX = sx, lastY = sy;
		for (i in 1...steps + 1) {
			var rate = i / steps;
			var forward = rate * totalLen;
			var phase = rate * cnt * 2 * Math.PI;
			var lateral = amp * Math.sin(phase);
			var px = sx + forward * cosD - lateral * sinD;
			var py = sy + forward * sinD + lateral * cosD;
			length += Math.sqrt((px - lastX) * (px - lastX) + (py - lastY) * (py - lastY));
			lastX = px;
			lastY = py;
		}
		return length;
	}

	static function generateAnimatedPathFactoryMethod(name:String, apDef:AnimatedPathDef, factoryFields:Array<Field>, pos:Position):Void {
		final methodName = "createAnimatedPath_" + sanitizeIdentifier(name);

		// Try to generate inline code
		var bodyExprs:Array<Expr> = [];

		// 1. Get path - call our own getPath_<name>() inline method
		final pathMethodName = "getPath_" + sanitizeIdentifier(apDef.pathName);
		bodyExprs.push(macro var path = $i{pathMethodName}(normalization));

		// 2. Determine mode
		var modeExpr:Expr = null;
		switch (apDef.mode) {
			case APTime | null if (apDef.duration != null):
				var durFloat = tryResolveFloat(apDef.duration);
				if (durFloat != null) {
					modeExpr = macro bh.paths.AnimatedPath.AnimatedPathMode.Time($v{durFloat});
				} else {
					var durExpr = rvToExpr(apDef.duration);
					modeExpr = macro bh.paths.AnimatedPath.AnimatedPathMode.Time($durExpr);
				}
			case APDistance | null if (apDef.speed != null):
				var spdFloat = tryResolveFloat(apDef.speed);
				if (spdFloat != null) {
					modeExpr = macro bh.paths.AnimatedPath.AnimatedPathMode.Distance($v{spdFloat});
				} else {
					var spdExpr = rvToExpr(apDef.speed);
					modeExpr = macro bh.paths.AnimatedPath.AnimatedPathMode.Distance($spdExpr);
				}
			default:
				// Fall back to builder (loaded here: create() may not have run yet)
				final nameExpr:Expr = macro $v{name};
				final manimPathLit = macro $v{currentManimPath};
				factoryFields.push(makeMethod(methodName, [
					macro this.ensureBuilder($manimPathLit),
					macro return this.buildAnimatedPath($nameExpr, normalization)
				], [
					{name: "normalization", opt: true, type: macro :Null<bh.paths.MultiAnimPaths.PathNormalization>},
				], macro :bh.paths.AnimatedPath, [APublic], pos));
				return;
		}

		bodyExprs.push(macro var ap = new bh.paths.AnimatedPath(path, $modeExpr));
		if (apDef.loop) bodyExprs.push(macro ap.loop = true);
		if (apDef.pingPong) bodyExprs.push(macro ap.pingPong = true);

		// 3. Add curve segments
		for (ca in apDef.curveAssignments) {
			// Resolve rate
			var rateExpr:Expr;
			switch ca.at {
				case Rate(r):
					rateExpr = rvToExpr(r);
				case Checkpoint(cpName):
					final cpNameStr:String = cpName;
					rateExpr = macro path.getCheckpoint($v{cpNameStr});
			}

			// Get curve: inline easing or named curve reference
			var curveExpr:Expr;
			if (ca.inlineEasing != null) {
				// Create a Curve from inline easing type
				var easingExpr = easingTypeToExpr(ca.inlineEasing);
				curveExpr = macro new bh.paths.Curve(null, $easingExpr, null);
			} else if (ca.curveName != null) {
				var easing = MacroManimParser.tryMatchEasingName(ca.curveName);
				if (easing != null) {
					var easingExpr = easingTypeToExpr(easing);
					curveExpr = macro new bh.paths.Curve(null, $easingExpr, null);
				} else {
					final curveMethodName = "getCurve_" + sanitizeIdentifier(ca.curveName);
					curveExpr = macro $i{curveMethodName}();
				}
			} else {
				continue;
			}

			// Determine slot
			var slotExpr:Expr = switch ca.slot {
				case APSpeed: macro bh.paths.AnimatedPath.CurveSlot.Speed;
				case APScale: macro bh.paths.AnimatedPath.CurveSlot.Scale;
				case APAlpha: macro bh.paths.AnimatedPath.CurveSlot.Alpha;
				case APRotation: macro bh.paths.AnimatedPath.CurveSlot.Rotation;
				case APProgress: macro bh.paths.AnimatedPath.CurveSlot.Progress;
				case APColor(_, _): null;
				case APCustom(customName):
					null; // handled below
			};

			switch ca.slot {
				case APCustom(customName):
					final cn:String = customName;
					bodyExprs.push(macro ap.addCustomCurveSegment($v{cn}, $rateExpr, $curveExpr));
				case APColor(startColor, endColor):
					var scExpr = rvToExpr(startColor);
					var ecExpr = rvToExpr(endColor);
					bodyExprs.push(macro ap.addColorCurveSegment($rateExpr, $curveExpr, Std.int($scExpr), Std.int($ecExpr)));
				default:
					bodyExprs.push(macro ap.addCurveSegment($slotExpr, $rateExpr, $curveExpr));
			}
		}

		// 4. Add events
		for (ev in apDef.events) {
			var rateExpr:Expr;
			switch ev.at {
				case Rate(r):
					rateExpr = rvToExpr(r);
				case Checkpoint(cpName):
					final cpNameStr:String = cpName;
					rateExpr = macro path.getCheckpoint($v{cpNameStr});
			}
			final evNameStr:String = ev.eventName;
			bodyExprs.push(macro ap.addEvent($rateExpr, $v{evNameStr}));
		}

		bodyExprs.push(macro return ap);

		factoryFields.push(makeMethod(methodName, bodyExprs, [
			{name: "normalization", opt: true, type: macro :Null<bh.paths.MultiAnimPaths.PathNormalization>},
		], macro :bh.paths.AnimatedPath, [APublic], pos));
	}

	static function generateCurvesFactoryMethods(curvesDef:CurvesDef, factoryFields:Array<Field>, pos:Position):Void {
		for (curveName => curveDef in curvesDef) {
			final methodName = "getCurve_" + sanitizeIdentifier(curveName);

			// Generate an inline ICurve implementation with all math baked in (no state, no allocations)
			var getValueBody = generateInlineCurveBody(curveDef, pos);

			// Cached curve field for lazy initialization
			var cacheFieldName = "_cachedCurve_" + sanitizeIdentifier(curveName);
			factoryFields.push(makeField(cacheFieldName,
				FVar(macro :bh.paths.Curve.ICurve, macro null),
				[], pos));

			var cacheIdent = cacheFieldName;
			factoryFields.push(makeMethod(methodName, [
				macro {
					if ($i{cacheIdent} == null)
						$i{cacheIdent} = new bh.paths.InlineCurve(function(t:Float):Float { $getValueBody; });
					return $i{cacheIdent};
				}
			], [], macro :bh.paths.Curve.ICurve, [APublic], pos));
		}
	}

	/** Generate the body of an inline getValue function with all curve math baked in. */
	static function generateInlineCurveBody(curveDef:CurveDef, pos:Position):Expr {
		if (curveDef.operation != null) {
			return generateOperationCurveBody(curveDef.operation, pos);
		}

		// Clamp t to [0, 1]
		var bodyExprs:Array<Expr> = [
			macro t = bh.base.TweenUtils.FloatTools.clamp(t, 0.0, 1.0)
		];

		if (curveDef.easing != null) {
			// Pure easing function — single call
			var easingExpr = easingTypeToExpr(curveDef.easing);
			bodyExprs.push(macro return bh.base.TweenUtils.FloatTools.applyEasing($easingExpr, t));
		} else if (curveDef.points != null && curveDef.points.length > 0) {
			var pts = curveDef.points;

			if (pts.length == 1) {
				// Single point — constant value
				var v = tryResolveFloat(pts[0].value);
				bodyExprs.push(macro return $v{v});
			} else {
				// Multiple points — generate if/else chain for each segment
				var firstTime = tryResolveFloat(pts[0].time);
				var firstValue = tryResolveFloat(pts[0].value);
				var lastTime = tryResolveFloat(pts[pts.length - 1].time);
				var lastValue = tryResolveFloat(pts[pts.length - 1].value);

				// Clamp to first point
				bodyExprs.push(macro if (t <= $v{firstTime}) return $v{firstValue});

				// Generate each segment as an if block
				for (i in 0...pts.length - 1) {
					var t0 = tryResolveFloat(pts[i].time);
					var v0 = tryResolveFloat(pts[i].value);
					var t1 = tryResolveFloat(pts[i + 1].time);
					var v1 = tryResolveFloat(pts[i + 1].value);
					var dt = t1 - t0;

					if (dt <= 0) {
						// Degenerate segment — skip
						continue;
					}

					bodyExprs.push(macro if (t <= $v{t1}) {
						var segT = (t - $v{t0}) / $v{dt};
						return bh.base.TweenUtils.FloatTools.lerp(segT, $v{v0}, $v{v1});
					});
				}

				// Final fallback (shouldn't normally reach due to clamping)
				bodyExprs.push(macro return $v{lastValue});
			}
		} else if (curveDef.segments != null && curveDef.segments.length > 0) {
			// Easing segments — generate inline evaluation
			bodyExprs.push(generateInlineSegmentsBody(curveDef.segments, pos));
		} else {
			// Identity curve
			bodyExprs.push(macro return t);
		}

		return macro $b{bodyExprs};
	}

	/** Generate an expression that evaluates a named curve at `t`. Falls back to inline easing if name matches a built-in easing. */
	static function curveGetValueExpr(name:String):Expr {
		var easing = MacroManimParser.tryMatchEasingName(name);
		if (easing != null) {
			var easingExpr = easingTypeToExpr(easing);
			return macro bh.base.TweenUtils.FloatTools.applyEasing($easingExpr, bh.base.TweenUtils.FloatTools.clamp(t, 0.0, 1.0));
		}
		var methodName = "getCurve_" + sanitizeIdentifier(name);
		return macro $i{methodName}().getValue(t);
	}

	/** Generate inline code for curve operations (multiply, compose, invert, scale). */
	static function generateOperationCurveBody(op:CurveOperation, pos:Position):Expr {
		switch (op) {
			case Multiply(names):
				var expr:Expr = null;
				for (name in names) {
					var call = curveGetValueExpr(name);
					expr = if (expr == null) call else macro $expr * $call;
				}
				return macro return $expr;
			case Compose(outerName, innerName):
				// outer(inner(t)) — inner evaluates at t, outer evaluates at inner's result
				var innerExpr = curveGetValueExpr(innerName);
				var outerEasing = MacroManimParser.tryMatchEasingName(outerName);
				if (outerEasing != null) {
					var easingExpr = easingTypeToExpr(outerEasing);
					return macro return bh.base.TweenUtils.FloatTools.applyEasing($easingExpr, bh.base.TweenUtils.FloatTools.clamp($innerExpr, 0.0, 1.0));
				}
				var outerMethod = "getCurve_" + sanitizeIdentifier(outerName);
				return macro return $i{outerMethod}().getValue($innerExpr);
			case Invert(curveName):
				var call = curveGetValueExpr(curveName);
				return macro return 1.0 - $call;
			case Scale(curveName, factor):
				var call = curveGetValueExpr(curveName);
				var factorVal = tryResolveFloat(factor);
				return macro return $call * $v{factorVal};
		}
	}

	/** Generate inline code for evaluating easing segments (weighted blend with gap interpolation). */
	static function generateInlineSegmentsBody(segments:Array<CurveSegmentDef>, pos:Position):Expr {
		var exprs:Array<Expr> = [];

		exprs.push(macro var totalWeight:Float = 0.0);
		exprs.push(macro var weightedSum:Float = 0.0);
		exprs.push(macro var leftEnd:Float = -1e30);
		exprs.push(macro var leftValue:Float = 0.0);
		exprs.push(macro var rightStart:Float = 1e30);
		exprs.push(macro var rightValue:Float = 0.0);

		// Unroll each segment as an if block
		for (s in segments) {
			var ts = tryResolveFloat(s.timeStart);
			var te = tryResolveFloat(s.timeEnd);
			var vs = tryResolveFloat(s.valueStart);
			var ve = tryResolveFloat(s.valueEnd);
			var easExpr = easingTypeToExpr(s.easing);

			exprs.push(macro {
				if (t >= $v{ts} && t < $v{te}) {
					var segDuration = $v{te} - $v{ts};
					var localT = if (segDuration <= 0.0) 0.0 else (t - $v{ts}) / segDuration;
					var easedT = bh.base.TweenUtils.FloatTools.applyEasing($easExpr, localT);
					var value = bh.base.TweenUtils.FloatTools.lerp(easedT, $v{vs}, $v{ve});
					var halfDur = segDuration * 0.5;
					var weight = if (halfDur <= 0.0) 1.0 else Math.max(Math.min((t - $v{ts}) / halfDur, ($v{te} - t) / halfDur), 1e-6);
					totalWeight += weight;
					weightedSum += weight * value;
				} else if ($v{te} <= t && $v{te} > leftEnd) {
					leftEnd = $v{te};
					leftValue = $v{ve};
				} else if ($v{ts} > t && $v{ts} < rightStart) {
					rightStart = $v{ts};
					rightValue = $v{vs};
				}
			});
		}

		exprs.push(macro if (totalWeight > 0.0) return weightedSum / totalWeight);
		exprs.push(macro if (leftEnd == t) return leftValue);
		exprs.push(macro {
			var hasLeft = leftEnd != -1e30;
			var hasRight = rightStart != 1e30;
			if (hasLeft && hasRight) {
				var gapT = (t - leftEnd) / (rightStart - leftEnd);
				return bh.base.TweenUtils.FloatTools.lerp(gapT, leftValue, rightValue);
			}
		});
		exprs.push(macro if (leftEnd != -1e30) return leftValue);
		exprs.push(macro if (rightStart != 1e30) return rightValue);
		exprs.push(macro return t);

		return macro $b{exprs};
	}

	static function easingTypeToExpr(easing:EasingType):Expr {
		return switch easing {
			case Linear: macro bh.multianim.MultiAnimParser.EasingType.Linear;
			case EaseInQuad: macro bh.multianim.MultiAnimParser.EasingType.EaseInQuad;
			case EaseOutQuad: macro bh.multianim.MultiAnimParser.EasingType.EaseOutQuad;
			case EaseInOutQuad: macro bh.multianim.MultiAnimParser.EasingType.EaseInOutQuad;
			case EaseInCubic: macro bh.multianim.MultiAnimParser.EasingType.EaseInCubic;
			case EaseOutCubic: macro bh.multianim.MultiAnimParser.EasingType.EaseOutCubic;
			case EaseInOutCubic: macro bh.multianim.MultiAnimParser.EasingType.EaseInOutCubic;
			case EaseInBack: macro bh.multianim.MultiAnimParser.EasingType.EaseInBack;
			case EaseOutBack: macro bh.multianim.MultiAnimParser.EasingType.EaseOutBack;
			case EaseInOutBack: macro bh.multianim.MultiAnimParser.EasingType.EaseInOutBack;
			case EaseOutBounce: macro bh.multianim.MultiAnimParser.EasingType.EaseOutBounce;
			case EaseOutElastic: macro bh.multianim.MultiAnimParser.EasingType.EaseOutElastic;
			case CubicBezier(x1, y1, x2, y2):
				macro bh.multianim.MultiAnimParser.EasingType.CubicBezier($v{x1}, $v{y1}, $v{x2}, $v{y2});
		};
	}

	static function transitionDirToExpr(dir:TransitionDirection):Expr {
		return switch dir {
			case TDLeft: macro bh.multianim.MultiAnimParser.TransitionDirection.TDLeft;
			case TDRight: macro bh.multianim.MultiAnimParser.TransitionDirection.TDRight;
			case TDUp: macro bh.multianim.MultiAnimParser.TransitionDirection.TDUp;
			case TDDown: macro bh.multianim.MultiAnimParser.TransitionDirection.TDDown;
		};
	}

	static function transitionTypeToExpr(tt:TransitionType):Expr {
		return switch tt {
			case TransNone:
				macro bh.multianim.MultiAnimParser.TransitionType.TransNone;
			case TransFade(duration, easing):
				final easingExpr = easing != null ? easingTypeToExpr(easing) : macro null;
				macro bh.multianim.MultiAnimParser.TransitionType.TransFade($v{duration}, $easingExpr);
			case TransCrossfade(duration, easing):
				final easingExpr = easing != null ? easingTypeToExpr(easing) : macro null;
				macro bh.multianim.MultiAnimParser.TransitionType.TransCrossfade($v{duration}, $easingExpr);
			case TransFlipX(duration, easing):
				final easingExpr = easing != null ? easingTypeToExpr(easing) : macro null;
				macro bh.multianim.MultiAnimParser.TransitionType.TransFlipX($v{duration}, $easingExpr);
			case TransFlipY(duration, easing):
				final easingExpr = easing != null ? easingTypeToExpr(easing) : macro null;
				macro bh.multianim.MultiAnimParser.TransitionType.TransFlipY($v{duration}, $easingExpr);
			case TransSlide(dir, duration, distance, easing):
				final dirExpr = transitionDirToExpr(dir);
				final distExpr:Expr = if (distance != null) { final d:Float = distance; macro $v{d}; } else macro null;
				final easingExpr = easing != null ? easingTypeToExpr(easing) : macro null;
				macro bh.multianim.MultiAnimParser.TransitionType.TransSlide($dirExpr, $v{duration}, $distExpr, $easingExpr);
		};
	}

	/** Generate constructor expression that initializes _transHelper with the transition map. */
	static function generateTransitionHelperInit(pos:Position):Expr {
		final mapExprs:Array<Expr> = [macro final _tm = new Map<String, bh.multianim.MultiAnimParser.TransitionType>()];
		for (paramName => transType in currentTransitions) {
			final keyExpr:Expr = macro $v{paramName};
			final valExpr = transitionTypeToExpr(transType);
			mapExprs.push(macro _tm.set($keyExpr, $valExpr));
		}
		mapExprs.push(macro this._transHelper = new bh.multianim.CodegenTransitionHelper(_tm));
		return macro $b{mapExprs};
	}

	/** CG-39: a parameter's field (`_name`) and setter (`setName`) must be the class's own. A name
	 *  whose setter the base class has (`scale` → h2d.Object's `setScale`) or that the generated class
	 *  needs for something else (`root` → `_root`, `parameter` → `setParameter`) is a compile error
	 *  naming the clash; Haxe's own error pointed into the generated code. The builder takes any name. */
	static function checkParameterNamesFit(names:Array<String>, fields:Array<Field>, baseType:String, pos:Position):Void {
		final counts = new Map<String, Int>();
		for (f in fields)
			counts.set(f.name, (counts.get(f.name) ?? 0) + 1);
		final inherited = new Map<String, Bool>();
		switch Context.getType(baseType) {
			case TInst(ref, _):
				var c:Null<haxe.macro.Type.ClassType> = ref.get();
				while (c != null) {
					for (f in c.fields.get())
						inherited.set(f.name, true);
					c = c.superClass == null ? null : c.superClass.t.get();
				}
			default:
		}
		for (n in names)
			for (generated in ["_" + n, "set" + toPascalCase(n)]) {
				final why = if (inherited.exists(generated)) baseType + ' already has a "' + generated + '"'
					else if ((counts.get(generated) ?? 0) > 1) 'the generated class has a "' + generated + '" of its own'
					else null;
				if (why != null)
					Context.error('parameter "' + n + '" cannot be used under @:manim: its ' + (generated.charAt(0) == "_" ? "field" : "setter")
						+ ' would be "' + generated + '", and ' + why + '. Rename the parameter (the runtime builder takes it)', pos);
			}
	}

	/** An element or programmable name as part of a generated identifier: a dash (`#health-bar`) is
	 *  an underscore (`get_health_bar`); lookups by string keep the name as written. */
	static function identPart(name:String):String {
		return StringTools.replace(name, "-", "_");
	}

	/** Sanitize a name for use as a Haxe identifier (strip leading #, replace non-alphanumeric) */
	static function sanitizeIdentifier(name:String):String {
		if (name.charAt(0) == "#") name = name.substr(1);
		var result = new StringBuf();
		for (i in 0...name.length) {
			final c = name.charCodeAt(i);
			if ((c >= 65 && c <= 90) || (c >= 97 && c <= 122) || (c >= 48 && c <= 57) || c == 95)
				result.addChar(c);
			else
				result.addChar(95); // underscore
		}
		return result.toString();
	}

	static function makeField(name:String, kind:FieldType, access:Array<Access>, pos:Position):Field {
		return {
			name: name,
			kind: kind,
			access: access,
			pos: pos,
		};
	}

	static function makeMethod(name:String, body:Array<Expr>, args:Array<FunctionArg>, ret:Null<ComplexType>, access:Array<Access>, pos:Position):Field {
		return {
			name: name,
			kind: FFun({
				args: args,
				ret: ret,
				expr: macro $b{body},
			}),
			access: access,
			pos: pos,
		};
	}
}

private typedef CreateResult = {
	fieldType:ComplexType,
	createExprs:Array<Expr>,
	isContainer:Bool,
	exprUpdates:Array<{fieldName:String, updateExpr:Expr, paramRefs:Array<String>}>,
	?extraFields:Array<Field>,
	// The field the children are added to, when not the element itself (a staticRef's children
	// go into its target's root).
	?childrenParentField:String,
};
#end
