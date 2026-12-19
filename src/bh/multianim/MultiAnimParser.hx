package bh.multianim;

import bh.multianim.MacroCompatTypes;
import bh.base.Hex;
import bh.base.Hex.HexLayout;
import bh.base.ParseError;
import bh.base.ParseError.ParseUnexpected;
import bh.base.ParsePosition;
import bh.multianim.CoordinateSystems;
import bh.multianim.layouts.LayoutTypes;
using StringTools;
using bh.base.ColorUtils;
using bh.multianim.ParseUtils;
#if (!macro && !noheaps)
import bh.base.Particles;
import bh.base.PixelLine;
import bh.stateanim.AnimationSM;
import h2d.ScaleGrid;
#end

@:nullSafety
enum OptionalParametersParsing {
	ParseInteger(name:String);
	ParseIntegerOrReference(name:String);
	ParseFloat(name:String);
	ParseFloatOrReference(name:String);
	ParseBool(name:String);
	ParseCustom(name:String, parse:()->Dynamic);
	ParseColor(name:String);
	
}

@:nullSafety
enum PlaceholderTypes {
	PHTileSource(source:TileSource);
	PHError;
	PHNothing;
}

@:nullSafety
enum PlaceholderReplacementSource {
	PRSCallback(name:ReferenceableValue);
	PRSCallbackWithIndex(name:ReferenceableValue, index:ReferenceableValue);
	PRSBuilderParameterSource(name:ReferenceableValue);
}

@:nullSafety
@:using(bh.multianim.MultiAnimParser)
enum UpdatableNameType {
	UNTObject(name:String);
	UNTUpdatable(name:String);
	/** `#name[index]`: `RVReference(v)` for a plain `$v`, else a whole-number expression of loop
	 *  variables, numbers and @finals of those (`$row * 3 + $c`), checked by the parser. */
	UNTIndexed(name:String, index:ReferenceableValue);
	UNTIndexed2D(name:String, indexX:ReferenceableValue, indexY:ReferenceableValue);
}

@:nullSafety
enum SettingValueType {
	SVTString;
	SVTInt;
	SVTFloat;
	SVTBool;
	SVTColor;
}

@:nullSafety
typedef ParsedSettingValue = {
	var type:SettingValueType;
	var value:ReferenceableValue;
}

@:nullSafety
enum SettingValue {
	RSVString(s:String);
	RSVInt(i:Int);
	RSVFloat(f:Float);
	RSVBool(b:Bool);
	RSVColor(c:Int);
}

@:nullSafety
class SettingValueTools {
	/** Returns color as Int, matching both RSVColor and RSVInt for backward compatibility. */
	public static function asColorInt(sv:SettingValue):Null<Int> {
		return switch sv {
			case RSVColor(c): c;
			case RSVInt(i): i;
			default: null;
		};
	}
}

@:nullSafety
typedef ResolvedSettings = Null<Map<String, SettingValue>>;

function getNameString(updatableNameType:UpdatableNameType) {
	return switch updatableNameType {
		case UNTObject(name): name;
		case UNTUpdatable(name): name;
		case UNTIndexed(name, _): name;
		case UNTIndexed2D(name, _, _): name;
	}
}

/** An index of `#name[...]` as written (`$row * 3 + $c`), for messages. */
function indexText(index:ReferenceableValue):String {
	return switch index {
		case RVInteger(i): '$i';
		case RVReference(r): "$" + r;
		case RVParenthesis(e): '(' + indexText(e) + ')';
		case EUnaryOp(OpNeg, e): '-' + indexText(e);
		case EBinop(op, a, b):
			final opText = switch op {
				case OpAdd: "+";
				case OpSub: "-";
				case OpMul: "*";
				case OpDiv: "/";
				case OpIntegerDiv: "div";
				case OpMod: "%";
				case OpEq: "==";
				case OpNotEq: "!=";
				case OpLess: "<";
				case OpGreater: ">";
				case OpLessEq: "<=";
				case OpGreaterEq: ">=";
			};
			(indexText(a) + ' $opText ' + indexText(b));
		default: "…";
	}
}

/** `#name[...]` as written, its index or indices included (`#card[$row * 3 + $c]`), for messages. */
function indexedNameText(updatableNameType:UpdatableNameType):String {
	return switch updatableNameType {
		case UNTIndexed(name, index): '#$name[' + indexText(index) + ']';
		case UNTIndexed2D(name, x, y): '#$name[' + indexText(x) + ', ' + indexText(y) + ']';
		case UNTObject(name) | UNTUpdatable(name): '#$name';
	}
}

/** What to write instead when an indexed name, slot or dynamicRef key recurs, for the builder's
 *  and codegen's collision messages: the written index when it is an expression, the one-list form. */
function indexCollisionHint(updatableNameType:UpdatableNameType):String {
	return switch updatableNameType {
		case UNTIndexed(name, RVReference(_)):
			'Give the inner loop a unique index, number nested repeatables as one list (#$name[$$row * N + $$col], N the inner loop\'s count), or use a 2-D indexed name (#$name[indexX, indexY]).';
		case UNTIndexed(name, _):
			indexedNameText(updatableNameType) + ' gives that index to more than one element: make the expression count each element once (nested repeatables of N per row: #$name[$$row * N + $$col]), or use a 2-D indexed name (#$name[indexX, indexY]).';
		case UNTIndexed2D(_, RVReference(_), RVReference(_)):
			'Ensure each (indexX, indexY) is unique.';
		case UNTIndexed2D(_, _, _):
			indexedNameText(updatableNameType) + ' gives that index pair to more than one element: ensure each (indexX, indexY) is unique.';
		case UNTObject(_) | UNTUpdatable(_): "";
	}
}

#if (!macro && !noheaps)
@:nullSafety
@:using(bh.multianim.MultiAnimParser)
typedef NamedBuildResult = {
	var type:UpdatableNameType;
	var object:BuiltHeapsComponent;
	var settings:ResolvedSettings;
	var gridCoordinateSystem:Null<GridCoordinateSystem>;
	var hexCoordinateSystem:Null<HexCoordinateSystem>;
	/** The node that registered it (an indexed name may recur in mutually exclusive arms). */
	var ?siteNode:Node;
}

function getBuiltHeapsObject(NamedBuildResult:NamedBuildResult) {
	return NamedBuildResult.object;
}

function asStateAnim(NamedBuildResult:NamedBuildResult) {
	return switch NamedBuildResult.object {
		case StateAnim(a): return a;
		default: throw 'expected stateAnim, got ' + NamedBuildResult.object.getName();
	};
}

function toh2dObject(builtHeapsComponent:BuiltHeapsComponent):h2d.Object {
	return switch builtHeapsComponent {
		case HeapsObject(obj): obj;
		case Pixels(p): p;
		case StateAnim(a): a;
		case HeapsBitmap(b): b;
		case HeapsText(b): b;
		case NinePatch(s): s;
		case HeapsFlow(f): f;
		case HeapsLayers(layers): layers;
		case HeapsMask(m): m;
		case Particles(p): p;
	}
}
#end

#if (!macro && !noheaps)
@:nullSafety
@:using(bh.multianim.MultiAnimParser)
enum BuiltHeapsComponent {
	HeapsObject(obj:h2d.Object);
	Pixels(t:PixelLines);
	StateAnim(a:AnimationSM);
	HeapsBitmap(b:h2d.Bitmap);
	HeapsText(b:h2d.Text);
	NinePatch(s:h2d.ScaleGrid);
	HeapsFlow(f:h2d.Flow);
	HeapsLayers(f:h2d.Layers);
	HeapsMask(m:h2d.Mask);
	Particles(p:bh.base.Particles);
}
#end


@:nullSafety
class MultiAnimUnexpected<Token> extends ParseUnexpected<Token> {

	final message:String;
	public function new(token:Token, pos:ParsePosition, message) {
		super(token, pos);
		this.token = token;
		this.message = message;
	}

	override public function toString() {
		return '$message: unexpected $token at ' + this.pos.format();
	}
}

// MultiAnimLexer removed — parsing is now handled by MacroManimParser

@:nullSafety
class InvalidSyntax extends ParseError {

	public var error:String;
	public function new(error, pos:ParsePosition) {
		super(pos);
		this.error = 'Error $error, ' + pos.format();
	}

	public override function toString() {
		return error;
	}
}

@:nullSafety
enum PixelShapes {
	LINE(line:PixelLine);
	RECT(rect:PixelRect);
	FILLED_RECT(rect:PixelRect);
	PIXEL(pixel:PixelPixel);
}

@:nullSafety
enum GraphicsStyle {
	GSFilled;
	GSLineWidth(width:ReferenceableValue);
}

@:nullSafety
enum GraphicsElement {
	GERect(color:ReferenceableValue, style:GraphicsStyle, width:ReferenceableValue, height:ReferenceableValue);
	GEPolygon(color:ReferenceableValue, style:GraphicsStyle, points:Array<Coordinates>);
	GECircle(color:ReferenceableValue, style:GraphicsStyle, radius:ReferenceableValue);
	// centred on its position, as a circle is: two radii, not a box
	GEEllipse(color:ReferenceableValue, style:GraphicsStyle, radiusX:ReferenceableValue, radiusY:ReferenceableValue);
	GEArc(color:ReferenceableValue, style:GraphicsStyle, radius:ReferenceableValue, startAngle:ReferenceableValue, arcAngle:ReferenceableValue);
	GERoundRect(color:ReferenceableValue, style:GraphicsStyle, width:ReferenceableValue, height:ReferenceableValue, radius:ReferenceableValue);
	GELine(color:ReferenceableValue, lineWidth:ReferenceableValue, start:Coordinates, end:Coordinates);
}

/** `rough(amount, step, seed: n)` or `fringe(length, step, seed: n)` of a shape's `edge:`; `seed` 0 when not given. **/
@:nullSafety
typedef GraphicsEdgeStyle = {
	var size:ReferenceableValue;
	var step:ReferenceableValue;
	var seed:ReferenceableValue;
}

/** A shape's `edge: rough(…) fringe(…)` (either or both): drawn by `bh.base.RoughEdge`. **/
@:nullSafety
typedef GraphicsEdge = {
	var ?rough:GraphicsEdgeStyle;
	var ?fringe:GraphicsEdgeStyle;
}

@:nullSafety
typedef PositionedGraphicsElement = {
	var element:GraphicsElement;
	var pos:Coordinates;
	/** `edge:` as a shape's last argument; null for a plain edge. **/
	var ?edge:GraphicsEdge;
}

@:nullSafety
@:NotNull
typedef PixelLine = {
	start:Coordinates,
	end:Coordinates,
	color:ReferenceableValue
}

@:nullSafety
@:NotNull
typedef PixelRect = {
	start:Coordinates,
	width:ReferenceableValue,
	height:ReferenceableValue,
	color:ReferenceableValue

}

@:nullSafety
@:NotNull
typedef PixelPixel = {
	pos:Coordinates,
	color:ReferenceableValue
}

@:nullSafety
enum DefinitionType {
	PPTHexDirection;
	PPTGridDirection;
	PPTFlags(bits:Int);
	PPTEnum(values:Array<String>);
	PPTRange(from:Int, to:Int);
	PPTInt;
	PPTFloat;
	PPTBool;
	PPTUnsignedInt;
	PPTString;
	PPTColor;
	PPTArray;
	PPTTile;
}

@:nullSafety
typedef Definition = {
	name:String,
	type:DefinitionType,
	defaultValue:Null<ResolvedIndexParameters>,
	/** The parameter's `///` doc comment (the lines above it, then one trailing it), lines joined
	 *  with "\n"; absent when it has none. */
	?doc:String,
	/** An enum parameter's choices' `///` docs (`walk /// 4 frames at 8 fps`), by choice; only
	 *  the choices that have one, absent when none has. */
	?choiceDocs:Map<String, String>
}

@:nullSafety
enum RvUnaryOp {
	OpNeg;
}

@:nullSafety
enum RvOp {
	OpAdd;
	OpMul;
	OpSub;
	OpDiv;
	OpIntegerDiv;
	OpMod;
	OpEq;
	OpNotEq;
	OpLess;
	OpGreater;
	OpLessEq;
	OpGreaterEq;
}


@:nullSafety
enum ResolvedIndexParameters {
	Index(idx:Int, value:String);
	Value(val:Int);
	ValueF(val:Float);
	Flag(f:Int);
	StringValue(s:String);
	ArrayString(strArray:Array<String>);
	TileSourceValue(tileSource:TileSource);
	ExpressionAlias(expr:ReferenceableValue);
}


@:nullSafety
enum ConditionalValues {
	CoEnums(a:Array<String>);
	CoRange(from:Null<ReferenceableValue>, to:Null<ReferenceableValue>, fromExclusive:Bool, toExclusive:Bool);
	CoIndex(idx:Int, value:String);
	CoValue(val:Int);
	CoFlag(f:Int);
	CoAny;
	CoStringValue(s:String);
	CoNot(value:ConditionalValues);
	// OR of typed inner conditionals — used by @switch pipe arms on non-enum/string params
	// (color, hex int, bool) where raw-string CoEnums comparison fails against integer-backed values.
	CoAnyOf(values:Array<ConditionalValues>);
	// A comparison of loop variables and numbers (`@($b % 2 == 0)`), true or false for an iteration
	// when it is built. Keyed by its first loop variable; the value under that key is not read.
	CoTrue(expr:ReferenceableValue);

}

@:nullSafety
enum ReferenceableValue {
	RVElementOfArray(arrayRef:String, index:ReferenceableValue);
	RVString(s:String);
	RVInteger(i:Int);
	RVArray(refArr:Array<ReferenceableValue>);
	RVArrayReference(refArr:String);
	RVFloat(f:Float);
	RVReference(ref:String);
	RVPropertyAccess(ref:String, property:String);
	RVMethodCall(ref:String, method:String, args:Array<ReferenceableValue>);
	RVChainedMethodCall(base:ReferenceableValue, method:String, args:Array<ReferenceableValue>);
	RVParenthesis(e:ReferenceableValue);
	RVCallbacksWithIndex(name:ReferenceableValue, index:ReferenceableValue, defaultValue:Null<ReferenceableValue>);
	RVCallbacks(name:ReferenceableValue, defaultValue:Null<ReferenceableValue>);
	RVColorXY(externalReference:Null<String>, palette:String, x:ReferenceableValue, y:ReferenceableValue);
	RVColor(externalReference:Null<String>, palette:String, index:ReferenceableValue);
	RVTernary(condition:ReferenceableValue, ifTrue:ReferenceableValue, ifFalse:ReferenceableValue);
	EBinop(op:RvOp, e1:ReferenceableValue, e2:ReferenceableValue);
	EUnaryOp(op:RvUnaryOp, e:ReferenceableValue);
}

class ReferenceableValueTools {
	/** True when an expression holds a float literal (`$r * 0.8`) or an ext's output (`$hero.out("duration") * 2`,
	 *  seconds): where a whole number is wanted, the builder and codegen work such an expression out as a float
	 *  and truncate it once, at the end. */
	public static function hasFloatLiteral(v:Null<ReferenceableValue>):Bool {
		if (v == null) return false;
		return switch v {
			case RVFloat(_): true;
			case RVMethodCall(ref, "out", _) if (ref != "ctx"): true;
			case EBinop(_, e1, e2): hasFloatLiteral(e1) || hasFloatLiteral(e2);
			case EUnaryOp(_, e) | RVParenthesis(e): hasFloatLiteral(e);
			case RVTernary(_, ifTrue, ifFalse): hasFloatLiteral(ifTrue) || hasFloatLiteral(ifFalse);
			default: false;
		};
	}
}

@:nullSafety
enum TextAlignWidth {
	TAWAuto;
	TAWValue(value:ReferenceableValue);
	TAWGrid;
}

@:nullSafety
enum AutoFitMode {
	AFWidth;
	AFBox(w:ReferenceableValue, h:ReferenceableValue);
	AFFillWidth;
	AFFillBox(w:ReferenceableValue, h:ReferenceableValue);
}

@:nullSafety
enum HorizontalAlign {
	Left;
	Right;
	Center;
}

@:nullSafety
enum VerticalAlign {
	Top;
	Center;
	Bottom;
}

@:nullSafety
typedef ParametersDefinitions = Map<String, Definition>;

@:nullSafety
typedef LayoutsDef = Map<String, Layout>;

@:nullSafety
enum AnimatedPathTime {
	Rate(float:ReferenceableValue);
	Checkpoint(checkpointName:String);
}

@:nullSafety
enum AnimatedPathModeType {
	APDistance;
	APTime;
}

@:nullSafety
enum AnimatedPathCurveSlotType {
	APSpeed;
	APScale;
	APAlpha;
	APRotation;
	APProgress;
	APCustom(name:String);
	APColor(startColor:ReferenceableValue, endColor:ReferenceableValue);
}

@:nullSafety
@:structInit
class AnimatedPathCurveAssignment {
	public var at:AnimatedPathTime;
	public var slot:AnimatedPathCurveSlotType;
	public var curveName:Null<String>;
	public var inlineEasing:Null<EasingType>;
}

@:nullSafety
@:structInit
class AnimatedPathTimedEvent {
	public var at:AnimatedPathTime;
	public var eventName:String;
}

@:nullSafety
typedef AnimatedPathDef = {
	var mode:Null<AnimatedPathModeType>;
	var speed:Null<ReferenceableValue>;
	var duration:Null<ReferenceableValue>;
	var pathName:String;
	var curveAssignments:Array<AnimatedPathCurveAssignment>;
	var events:Array<AnimatedPathTimedEvent>;
	var loop:Bool;
	var pingPong:Bool;
};

@:nullSafety
enum PathCoordinateMode {
	PCMAbsolute;
	PCMRelative;
}

@:nullSafety
enum SmoothingType {
	STNone;
	STAuto;
	STDistance(value:ReferenceableValue);
}

@:nullSafety
enum EasingType {
	Linear;
	EaseInQuad;
	EaseOutQuad;
	EaseInOutQuad;
	EaseInCubic;
	EaseOutCubic;
	EaseInOutCubic;
	EaseInBack;
	EaseOutBack;
	EaseInOutBack;
	EaseOutBounce;
	EaseOutElastic;
	CubicBezier(x1:Float, y1:Float, x2:Float, y2:Float);
}

@:nullSafety
enum TransitionType {
	TransNone;
	TransFade(duration:Float, easing:Null<EasingType>);
	TransCrossfade(duration:Float, easing:Null<EasingType>);
	TransFlipX(duration:Float, easing:Null<EasingType>);
	TransFlipY(duration:Float, easing:Null<EasingType>);
	TransSlide(direction:TransitionDirection, duration:Float, distance:Null<Float>, easing:Null<EasingType>);
}

@:nullSafety
enum TransitionDirection {
	TDLeft;
	TDRight;
	TDUp;
	TDDown;
}

@:nullSafety
enum ParsedPaths {
	LineTo(end:Coordinates, mode:Null<PathCoordinateMode>);
	Forward(distance:ReferenceableValue);
	TurnDegrees(angleDelta:ReferenceableValue);
	Checkpoint(checkpointName:String);
	Bezier2To(end:Coordinates, control:Coordinates, mode:Null<PathCoordinateMode>, smoothing:Null<SmoothingType>);
	Bezier3To(end:Coordinates, control1:Coordinates, control2:Coordinates, mode:Null<PathCoordinateMode>, smoothing:Null<SmoothingType>);
	Arc(radius:ReferenceableValue, angleDelta:ReferenceableValue);
	Close;
	MoveTo(target:Coordinates, mode:Null<PathCoordinateMode>);
	Spiral(radiusStart:ReferenceableValue, radiusEnd:ReferenceableValue, angleDelta:ReferenceableValue);
	Wave(amplitude:ReferenceableValue, wavelength:ReferenceableValue, count:ReferenceableValue);
	/** The heights (`z:`) written in the command that follows: at its end, and at a bezier's controls.
	 *  Null where none is written. A path with no `Heights` is flat, as every path was. */
	Heights(end:Null<ReferenceableValue>, control1:Null<ReferenceableValue>, control2:Null<ReferenceableValue>);
}

@:nullSafety
typedef PathsDef = Map<String, Array<ParsedPaths>>;

@:nullSafety
typedef CurveSegmentDef = {
	var timeStart:ReferenceableValue;
	var timeEnd:ReferenceableValue;
	var easing:EasingType;
	var valueStart:ReferenceableValue;
	var valueEnd:ReferenceableValue;
};

@:nullSafety
enum CurveOperation {
	Multiply(curveNames:Array<String>);
	Compose(outerName:String, innerName:String);
	Invert(curveName:String);
	Scale(curveName:String, factor:ReferenceableValue);
}

@:nullSafety
typedef CurveDef = {
	var easing:Null<EasingType>;
	var points:Null<Array<ParticleCurvePoint>>;
	var segments:Null<Array<CurveSegmentDef>>;
	var operation:Null<CurveOperation>;
};

@:nullSafety
typedef CurvesDef = Map<String, CurveDef>;

@:nullSafety
enum ParticlesEmitMode {
	Point(emitDistance:ReferenceableValue, emitDistanceRandom:ReferenceableValue);
	Cone(emitDistance:ReferenceableValue, emitDistanceRandom:ReferenceableValue, emitConeAngle:ReferenceableValue, emitConeAngleRandom:ReferenceableValue);
	Box(width:ReferenceableValue, height:ReferenceableValue, emitConeAngle:ReferenceableValue, emitConeAngleRandom:ReferenceableValue, center:Bool);
	Circle(radius:ReferenceableValue, radiusRandom:ReferenceableValue, emitConeAngle:ReferenceableValue, emitConeAngleRandom:ReferenceableValue);
	ManimPath(pathName:String);
	ManimPathTangent(pathName:String);
}

// Force field types for particles
@:nullSafety
enum ParticleForceFieldDef {
	FFAttractor(x:ReferenceableValue, y:ReferenceableValue, strength:ReferenceableValue, radius:ReferenceableValue);
	FFRepulsor(x:ReferenceableValue, y:ReferenceableValue, strength:ReferenceableValue, radius:ReferenceableValue);
	FFVortex(x:ReferenceableValue, y:ReferenceableValue, strength:ReferenceableValue, radius:ReferenceableValue);
	FFWind(vx:ReferenceableValue, vy:ReferenceableValue);
	FFTurbulence(strength:ReferenceableValue, scale:ReferenceableValue, speed:ReferenceableValue);
	FFPathGuide(pathName:String, attractStrength:ReferenceableValue, flowStrength:ReferenceableValue, radius:ReferenceableValue);
}

// Curve point for velocity/size over lifetime
@:nullSafety
typedef ParticleCurvePoint = {
	var time:ReferenceableValue;
	var value:ReferenceableValue;
}

// Curve reference for particles (named curve or inline easing)
@:nullSafety
typedef ParticleCurveRef = {
	var curveName:Null<String>;
	var inlineEasing:Null<EasingType>;
}


// Color stop for particles (rate + color + optional interpolation curve to next stop)
@:nullSafety
typedef ParticleColorStop = {
	var rate:ReferenceableValue;
	var color:ReferenceableValue;
	var curveName:Null<String>;
	var inlineEasing:Null<EasingType>;
}

// Particle AnimSM state definition (lifetime-driven)
@:nullSafety
typedef ParticleAnimStateDef = {
	var atRate:ReferenceableValue;
	var animName:String;
}

// Particle AnimSM event override (event-driven state change)
@:nullSafety
typedef ParticleAnimEventOverride = {
	var trigger:String; // "onBounce", "onDeath", etc.
	var animName:String;
}

// Bounds mode for particle collision
@:nullSafety
enum ParticleBoundsModeDef {
	BMNone;
	BMKill;
	BMBounce(damping:ReferenceableValue);
	BMWrap;
}

// Line bounds definition
@:nullSafety
typedef ParticleBoundsLineDef = {
	var x1:ReferenceableValue;
	var y1:ReferenceableValue;
	var x2:ReferenceableValue;
	var y2:ReferenceableValue;
}

// Sub-emitter trigger types
@:nullSafety
enum ParticleSubEmitTriggerDef {
	SETOnBirth;
	SETOnDeath;
	SETOnCollision;
	SETOnInterval(interval:ReferenceableValue);
}

// Sub-emitter configuration
@:nullSafety
typedef ParticleSubEmitterDef = {
	var groupId:String;
	var trigger:ParticleSubEmitTriggerDef;
	var probability:ReferenceableValue;
	var inheritVelocity:Null<ReferenceableValue>;
	var offsetX:Null<ReferenceableValue>;
	var offsetY:Null<ReferenceableValue>;
	var burstCount:Null<ReferenceableValue>;
}

@:nullSafety
typedef ParticlesDef = {
	var count:Null<ReferenceableValue>;
	var loop:Null<Bool>;
	var relative:Null<Bool>;
	var externallyDriven:Null<Bool>;
	var emitDelay:Null<ReferenceableValue>;
	var emitSync:Null<ReferenceableValue>;
	var maxLife:Null<ReferenceableValue>;
	var lifeRandom:Null<ReferenceableValue>;
	var size:Null<ReferenceableValue>;
	var sizeRandom:Null<ReferenceableValue>;
	var blendMode:Null<MacroBlendMode>;
	var speed:Null<ReferenceableValue>;
	var speedRandom:Null<ReferenceableValue>;
	var speedIncrease:Null<ReferenceableValue>;
	var gravity:Null<ReferenceableValue>;
	var gravityAngle:Null<ReferenceableValue>;
	var fadeIn:Null<ReferenceableValue>;
	var fadeOut:Null<ReferenceableValue>;
	var fadePower:Null<ReferenceableValue>;
	var tiles:Array<TileSource>;
	var emit:ParticlesEmitMode;
	var rotationInitial:Null<ReferenceableValue>;
	var rotationSpeed:Null<ReferenceableValue>;
	var rotationSpeedRandom:Null<ReferenceableValue>;
	var rotateAuto:Null<Bool>;
	var forwardAngle:Null<ReferenceableValue>;
	// Color stops: colorStops: 0.0 #FF0000, 0.5 #00FF00 easeInQuad, 1.0 #0000FF
	var colorStops:Null<Array<ParticleColorStop>>;
	// Force fields
	var forceFields:Null<Array<ParticleForceFieldDef>>;
	// Curves
	var velocityCurve:Null<ParticleCurveRef>;
	var sizeCurve:Null<ParticleCurveRef>;
	// Bounds/collision
	var boundsMode:Null<ParticleBoundsModeDef>;
	var boundsMinX:Null<ReferenceableValue>;
	var boundsMaxX:Null<ReferenceableValue>;
	var boundsMinY:Null<ReferenceableValue>;
	var boundsMaxY:Null<ReferenceableValue>;
	var boundsLines:Null<Array<ParticleBoundsLineDef>>;
	// Sub-emitters
	var subEmitters:Null<Array<ParticleSubEmitterDef>>;
	// Animation
	var animationRepeat:Null<ReferenceableValue>;
	// AnimatedPath integration
	var attachTo:Null<String>;
	var spawnCurve:Null<ParticleCurveRef>;
	// AnimSM tile source
	var animFile:Null<String>;
	var animSelector:Null<Map<String, String>>;
	var animStates:Null<Array<ParticleAnimStateDef>>;
	var animEventOverrides:Null<Array<ParticleAnimEventOverride>>;
	// Shutdown
	var shutdown:Null<ParticleShutdownDef>;
}

// Shutdown configuration for graceful particle stop
@:nullSafety
typedef ParticleShutdownDef = {
	var duration:Null<ReferenceableValue>;
	var curve:Null<ParticleCurveRef>;
	var alphaCurve:Null<ParticleCurveRef>;
	var sizeCurve:Null<ParticleCurveRef>;
	var speedCurve:Null<ParticleCurveRef>;
}

@:nullSafety
enum RepeatType {
	StepIterator(dx:ReferenceableValue, dy:ReferenceableValue, repeatCount:ReferenceableValue);
	LayoutIterator(layoutName:String);
	ArrayIterator(valueVariableName:String, arrayName:String);
	RangeIterator(start:ReferenceableValue, end:ReferenceableValue, step:ReferenceableValue);
	StateAnimIterator(bitmapVarName:String, animFilename:String, animationName:ReferenceableValue, selector:Map<String, ReferenceableValue>);
	// tiles($bitmap, "sheetname") - exposes $bitmap, $tilename, $index
	// tiles($bitmap, "sheetname", "tileprefix") - exposes $bitmap, $index (filters to tiles matching prefix)
	TilesIterator(bitmapVarName:String, tilenameVarName:Null<String>, sheetName:String, tileFilter:Null<String>);
}

@:nullSafety
enum GeneratedTileType {
	Cross(width:ReferenceableValue, height:ReferenceableValue, color:ReferenceableValue, thickness:ReferenceableValue);
	SolidColor(width:ReferenceableValue, height:ReferenceableValue, color:ReferenceableValue);
	SolidColorWithText(width:ReferenceableValue, height:ReferenceableValue, color:ReferenceableValue, text:ReferenceableValue, textColor:ReferenceableValue, font:ReferenceableValue);
	AutotileRef(autotileName:ReferenceableValue, index:ReferenceableValue);  // Resolved tile for autotile index (0-12 cross, 0-46 blob47, 0-15 corner)
	AutotileRegionSheet(autotileName:ReferenceableValue, scale:ReferenceableValue, font:ReferenceableValue, fontColor:ReferenceableValue);  // Shows entire region with numbered grid overlay
	/** A ground drawn by a shader from nothing (`generated(shader(water, 320, 180, speed: 0.4))`): a plain tile of that size, the bitmap that shows it given the shader as its filter. */
	ShaderGround(name:String, width:ReferenceableValue, height:ReferenceableValue, args:Array<CustomFilterArg>);
}

@:nullSafety
enum TileSource {
	TSFile(filename:ReferenceableValue);
	TSSheet(sheet:ReferenceableValue, name:ReferenceableValue);
	TSSheetWithIndex(sheet:ReferenceableValue, name:ReferenceableValue, index:ReferenceableValue);
	TSGenerated(type:GeneratedTileType);
	#if (!macro && !noheaps)
	TSTile(tile:h2d.Tile); // Used for iterator-provided tiles (e.g., from stateanim iterator)
	#end
	TSReference(varName:String); // Reference to a TileSource variable (e.g., $bitmap from stateanim iterator)
	TSPivot(pivotX:Float, pivotY:Float, inner:TileSource); // Wrapper that sets tile pivot via setCenterRatio
}

@:nullSafety
enum PaletteType {
	PaletteColors(colors:Array<ReferenceableValue>);
	PaletteColors2D(colors:Array<ReferenceableValue>, width:Int);
	PaletteImageFile(filename:ReferenceableValue);
}

/** How a nine-patch fills its middle and edges: repeated (`tile`, the `ninepatch()` default)
 *  or stretched (`stretch`, the `flow(background:)` default). `null` on a node means "not
 *  said here", so the programmable's `settings { ninepatch => … }` or the element's default applies. */
@:nullSafety
enum NinePatchMode {
	NPStretch;
	NPTile;
}

/** One entry of a `#name cursor { … }` block: `name: tileSource, hot: x, y`. */
@:nullSafety
typedef CursorDef = {
	var name:String;
	var tile:TileSource;
	var hotX:Int;
	var hotY:Int;
	var line:Int;
}

/** How one of a layer's files is picked for a play. */
@:nullSafety
enum SoundPick {
	/** Any, each time. */
	PickRandom;
	/** Every file once before any again, in a random order. */
	PickShuffle;
	/** In the order written, round and round. */
	PickTurn;
}

/** What gives way when a sound is at its `voices` limit. */
@:nullSafety
enum SoundSteal {
	StealOldest;
	StealQuietest;
	/** The new play is dropped. */
	StealNone;
}

/** The files of a sound, or of one of its layers: picked, rolled for volume and pitch, held back
 *  by a delay, played by chance. A sound written with its own `file:`/`files:` is one layer named "". */
@:nullSafety
typedef SoundLayerDef = {
	var name:String;
	var files:Array<String>;
	var pick:SoundPick;
	/** dB, rolled between the two (both 0 when not given). */
	var volumeMinDb:Float;
	var volumeMaxDb:Float;
	/** A rate, 1 unchanged, rolled between the two. */
	var pitchMin:Float;
	var pitchMax:Float;
	/** Seconds before the layer starts, rolled between the two. */
	var delayMin:Float;
	var delayMax:Float;
	/** 0..1, the odds the layer plays at all. */
	var chance:Float;
	/** Plays round and round until the sound is stopped: a hum, an engine. */
	var loop:Bool;
	/** Played as the sound is stopped (an engine's cut-off), not as it starts; never loops. */
	var onStop:Bool;
	var line:Int;
}

/** One sound of a `#name sounds { }` block: `name @(cond) { … }`. Several with the same name and a
 *  `@(…)` each are its variants, chosen by the block's parameters; one without is the default. */
@:nullSafety
typedef SoundDef = {
	var name:String;
	/** The bus it plays on; null for the block's. */
	var bus:Null<String>;
	var layers:Array<SoundLayerDef>;
	/** How many plays of this sound at once; 0 is no limit. */
	var voices:Int;
	var steal:SoundSteal;
	/** Seconds that must pass between two plays; 0 is none. */
	var cooldown:Float;
	/** 0 low, 1 normal, 2 high: which go virtual first when the engine runs out of sources. */
	var priority:Float;
	/** Seconds. */
	var fadeIn:Float;
	var fadeOut:Float;
	var conditional:NodeConditionalValues;
	var line:Int;
	/** Its `///` doc comment: the lines right above it in its bank, or one trailing it on the line it ends. **/
	var ?doc:Null<String>;
	/** `pan: -0.5` / `pan: -0.3..0.3`: where it is heard, -1 wholly left to 1 wholly right, rolled once a play;
	 *  a sound with one is pannable (played mono, so every backend can place it). Null: not pannable. **/
	var ?pan:Null<{min:Float, max:Float}>;
}

/** `param surface: [stone, grass]`: a labelled parameter a sound's variant is chosen by. */
@:nullSafety
typedef SoundParamDef = {
	var name:String;
	var values:Array<String>;
	var line:Int;
}

/** What a snapshot does to one bus while it is on. */
@:nullSafety
enum MixChange {
	/** The bus's plays freeze and resume. */
	ChangePause;
	/** So many dB on the bus, summed over the snapshots on. */
	ChangeVolume(db:Float);
	/** A low-pass filter keeping this share (0..1) of the highs; the lowest of the snapshots on wins. */
	ChangeLowPass(gainHF:Float);
	/** The bus pitched by the clock's scale. */
	ChangePitchClock;
}

/** `bus sfx { voices: 24 }`: a bus every sound routes through; `voices` is how many of its plays
 *  are heard at once (0 for no limit, the rest virtual). */
@:nullSafety
typedef MixBusDef = {
	var name:String;
	var voices:Int;
	var line:Int;
}

/** `vca Effects: sfx, ui`: one volume over several buses, what a settings slider moves. */
@:nullSafety
typedef MixVcaDef = {
	var name:String;
	var buses:Array<String>;
	var line:Int;
}

@:nullSafety
typedef MixSnapshotBusDef = {
	var bus:String;
	var changes:Array<MixChange>;
}

/** `snapshot paused { sfx: pause, music: -6db lowpass 0.3, fade: 200ms }`: a named state of the
 *  mix, blended in and out over `fade` seconds. `paused` and `dialog` are put on by the engine. */
@:nullSafety
typedef MixSnapshotDef = {
	var name:String;
	var buses:Array<MixSnapshotBusDef>;
	var fade:Float;
	var line:Int;
}

/** A `#name mix { }` block: the buses, VCAs and snapshots of the game's sound. One per game. */
@:nullSafety
typedef MixDef = {
	var buses:Array<MixBusDef>;
	var vcas:Array<MixVcaDef>;
	var snapshots:Array<MixSnapshotDef>;
}

/** `track title { file: "music/title.mp3", loop: yes }`: a piece of music, one playing at a time. */
@:nullSafety
typedef MusicTrackDef = {
	var name:String;
	var file:String;
	var loop:Bool;
	/** `loopFrom: 18.04s`: seconds into the file every repeat starts at (the first play is from the start, its intro); null for the whole file. **/
	var ?loopFrom:Null<Float>;
	var line:Int;
	/** Its `///` doc comment, as a sound's. **/
	var ?doc:Null<String>;
}

/** A `#name music { }` block: tracks, each `block.track` by name, on one bus. */
@:nullSafety
typedef MusicDef = {
	/** The bus the tracks play on; null for `music`. */
	var bus:Null<String>;
	var tracks:Array<MusicTrackDef>;
}

/** A `#name sounds { }` block: a bank of sounds, each `block.sound` by name. */
@:nullSafety
typedef SoundsDef = {
	/** The bus every sound of the block plays on unless it names its own; null for the default. */
	var bus:Null<String>;
	var params:Array<SoundParamDef>;
	/** The params as definitions, for the conditionals. */
	var defs:ParametersDefinitions;
	var sounds:Array<SoundDef>;
}

// Autotile formats for terrain generation (index math in bh.base.Autotile)
@:nullSafety
enum AutotileFormat {
	Cross;      // 13 tiles, one per filled cell: edges, center, outer + inner corners
	Blob47;     // 47 tiles, one per filled cell: every 8-neighbour edge/corner combination
	Corner;     // 16 tiles, dual grid: one per grid corner, index = filled cells NW=1|NE=2|SW=4|SE=8
	Hex64;      // 64 tiles, one per filled hex: its six neighbours, from the top clockwise (Autotile.getHexIndex)
	Connect16;  // 16 tiles, one per filled cell, a line joining its four neighbours: index = N 1 | E 2 | S 4 | W 8 of the same terrain (roads, rails, rivers, pipes)
}

// Where an autotile's tiles come from. Every source is addressed by a *source index*; `mapping:`
// maps autotile index -> source index (identity when absent).
@:nullSafety
enum AutotileSource {
	ATSAtlas(sheet:ReferenceableValue, prefix:ReferenceableValue);  // source index j -> atlas tile "<prefix><j>"
	ATSAtlasIndexed(sheet:ReferenceableValue, name:ReferenceableValue);  // source index j -> frame j (by `index:`) of atlas tile "<name>"
	ATSFile(filename:ReferenceableValue);  // source index j -> j-th tile (row-major) of `region:` (default: whole image)
	ATSTiles(tiles:Array<TileSource>);  // source index j -> j-th listed tile
	ATSDemo(edgeColor:ReferenceableValue, fillColor:ReferenceableValue);  // auto-generated demo tiles, one per autotile index
}

@:nullSafety
typedef AutotileDef = {
	var format:AutotileFormat;
	var source:AutotileSource;
	var tileSize:ReferenceableValue;
	/** hex64 with `sides:`: the hexes its side names are of, "pointy" or "flat" (a map on the other kind is an error); null otherwise. Its `mapping` is already in the engine's numbering. **/
	var ?hexSides:Null<String>;
	var ?mapping:Null<Map<Int, Int>>;     // autotile index -> source index (validated against the format at parse time)
	/** Autotile index -> more source indices drawn in its place by turns (`mapping: [15: 7 | 8 | 9]` puts 8 and 9 here), chosen by position; `mapping` holds the first. **/
	var ?alternates:Null<Map<Int, Array<Int>>>;
	/** Autotile index -> how each of its source tiles is turned (`mapping: [2: 1 flipX, 4: 1 rot90]`), one entry per source as `mapping` then `alternates` list them: `Autotile.FLIP_X`, `FLIP_Y`, and quarter turns in `Autotile.rotationOf`. Only indices with a transform are present. **/
	var ?transforms:Null<Map<Int, Array<Int>>>;
	var ?region:Null<Array<ReferenceableValue>>;  // file source only: [x, y, w, h] in pixels
	/** File source only: pixels from the region's edge to its first tile (`margin: 1`), and between tiles (`spacing: 2`). **/
	var ?margin:Null<ReferenceableValue>;
	var ?spacing:Null<ReferenceableValue>;
	var ?allowPartialMapping:Bool;        // every format: indices with no tile use the closest mapped tile instead of an error
	/** `rpgmaker: floor | wall | waterfall` with `block: x, y` (tiles): the source image (a `file:`, or a
	 *  `sheet:` picture by `name:`) is an RPG Maker MV/MZ / VX Ace sheet, the block at `x, y` assembled
	 *  quarter by quarter into the 47 blob tiles (`format: blob47`). Null: an ordinary source. **/
	var ?rpgmaker:Null<{kind:RpgMakerAutotile, blockX:Int, blockY:Int}>;
	/**
		`collide { 0: full, 1..4: half top, 5, 7: slope ne }`: the shape of the cell a piece is drawn on, by
		the piece's index (blob47, cross, connect16; full and none for hex64; the corner format draws its
		pieces between cells and takes none). A tile map's cell of a terrain drawn by it takes its piece's
		shape over the terrain's `collide:`; an index not listed leaves the terrain's.
	**/
	var ?collide:Null<Map<Int, TileCollide>>;
}

/**
	A collision shape of a tile map's cell (`collide:` on a terrain, rise, ramp, bridge or cell, or per
	piece of an autotile), in the cell's own square. A side is 0 top, 1 right, 2 bottom, 3 left; a
	corner 0 nw, 1 ne, 2 se, 3 sw. `TileMap.collisionAt` gives it with its polygon, `solidAt` tests a
	point in it.
**/
enum TileCollide {
	/** Nothing: passes over the shape under it (a bridge's deck over water, a ramp over a wall's face). **/
	CollideNone;
	CollideFull;
	/** The half of the cell on that side. **/
	CollideHalf(side:Int);
	/** The triangle in that corner, cut from the corner beside it to the one past it: a 45° slope. **/
	CollideSlope(corner:Int);
	/**
		Solid only to what comes in through that side (a ledge, a platform jumped through). Its surface
		is `inset` pixels in from that side of the cell (`oneway top 6`: a deck drawn 6 px below the
		cell's top), 0 the side itself; the shape is the cell from the surface to its far side.
	**/
	CollideOneWay(side:Int, inset:Int);
	/** A polygon: pixels from the cell's top left, x, y in turn, 3 points or more. **/
	CollidePoly(points:Array<Float>);
}

/** How an RPG Maker autotile block is assembled: a floor (A1/A2, 2x3 tiles: each quarter by its two
 *  sides and their diagonal), a wall (A3/A4, 2x2: by its two sides), a waterfall (A1, 2x1: by west and east). */
@:nullSafety
enum RpgMakerAutotile {
	RMFloor;
	RMWall;
	RMWaterfall;
}

/** A terrain of a tileset (`terrain name { … }`): an autotile, several for an animated one, or the variants of one atlas name. **/
@:nullSafety
typedef TilesetTerrainDef = {
	var name:String;
	/** The sheet its `cells:` are in, when a map draws from several tilesets (its tileset's `atlas:`; set by the builder's merge); null: the map's tileset's. **/
	var ?atlas:String;
	/** Autotile definitions of the tileset's file; several are the frames of an animated terrain. **/
	var autotiles:Array<String>;
	/** Or an atlas name whose frames are variants, each cell taking one by its position. **/
	var ?cells:String;
	/** Milliseconds a frame of an animated terrain. **/
	var ?duration:Int;
	/**
		`draw: sorted`: drawn among the actors instead of on the ground, each row of a chunk's tiles one
		object sorted by the bottom of its cells (less half a pixel), so what stands behind a tall tile
		is hidden by it. Square grid only; after every ground terrain in the tileset.
	**/
	var ?sorted:Bool;
	/**
		`over: true`: an overlay, drawn over its own cells only (a boardwalk, a giant mushroom). It is no
		cell's ground: a map's legend puts it on a cell after the ground (`"=": water + boardwalk`), and
		nothing is drawn under it but that ground. Its autotile reads its own cells and those of the
		overlays it `joins`. Listed after every ground terrain; several on one cell are drawn in the
		tileset's order.
	**/
	var ?over:Bool;
	/** `joins: a, b`: the overlays whose cells an overlay's autotile counts as its own (no edge drawn toward them); empty when none. **/
	var ?joins:Array<String>;
	/**
		`mouth: lake, sea` (hex grid): a river's end opens into water. A cell of this terrain with at most
		one neighbour of its own, beside a cell whose ground is one of these, gets one side more, toward
		that ground: of those sides, the one most nearly opposite its own neighbour (the first from the
		top, clockwise, on a tie). Empty when none.
	**/
	var ?mouth:Array<String>;
	/**
		`offset: x, y`: pixels its tiles, and those of the transitions drawn in its place, are moved past
		the tileset's `tileOffset`, for art that does not sit in its cell: a wall whose frames are twice
		as tall as a cell (`offset: 0, -16`, the face standing up from the cell), planks that overhang it.
		Where it sorts among the actors and which cells it reads stay its own.
	**/
	var ?offsetX:Int;
	var ?offsetY:Int;
	/** How a cell of it collides (`collide: full`): null to leave the shape under it as it is. **/
	var ?collide:TileCollide;
	/**
		`rim: grass`: on a raised level's rim (a cell of the level with a lower neighbour, its 8 or a
		hex's 6, the map's side counting as lower) a cell of this terrain is that terrain for the map:
		drawn as it, outlined with its edge, with its sides, metadata and collision. For art whose
		raised top is one terrain (a grass cliff top with no dirt one). `TileMap.terrainAt` stays the
		cell's own; `drawnTerrainAt` says the one drawn. Null: itself everywhere.
	**/
	var ?rim:String;
	/** What the game reads of a cell of this terrain: `metadata { cost:int => 2, swim:bool => true }`, as settings are written. **/
	var metadata:Map<String, ParsedSettingValue>;
}

/**
	A tile map's terrain legend value: a terrain (or `none`) and the overlays on it, as the parser keeps
	it, `water+boardwalk` for `"=": water + boardwalk`.
**/
class TilemapLegendTools {
	/** The most overlays a tileset may have: a map keeps a cell's overlays as the bits of an Int. **/
	public static inline final MAX_OVERLAYS = 30;

	/** The names of a legend value, the ground (or an overlay) first. **/
	public static function namesOf(value:String):Array<String> {
		return value.split("+");
	}
}

/**
	`transition a, b { autotile: … ignore: c, d }`: where terrain `b` meets terrain `a` (or `none`), this
	autotile is drawn over `b`'s own at the meeting positions, for a tileset whose edge between two
	terrains is drawn for that pair. `a` is below `b` in the tileset; the autotiles are one a frame when
	`b` is animated. `ignore:` names terrains below `b` (neither `a` nor `b`) that count as `b`: a cell
	of `b` that also touches them still meets `a`, and no edge is drawn toward them. `none` among them
	(`a` not `none`): the map's edge and its cells of no terrain count as `b` so.
**/
@:nullSafety
typedef TilesetTransitionDef = {
	var from:String;
	var to:String;
	var autotiles:Array<String>;
	/** `ignore:`: terrains (or `none`) that count as `to` for this transition; empty when none. **/
	var ignore:Array<String>;
}

/**
	`rise <n> { side: "name" span: s }`: how a cell that many levels above its neighbour `toward` it is
	drawn. Nothing is lifted: the tileset's `edge` outlines the higher level, and the rise's `side` is
	drawn on the `span` cells beyond it, toward that neighbour. `rise any` is for every rise that has
	none of its own; `rise <n> <terrain>` is for a higher cell of that terrain.
**/
@:nullSafety
typedef TilesetRiseDef = {
	/** How many levels; 0 for `any`: every rise with none of its own. **/
	var rise:Int;
	/** The terrain of the higher cell this is for; null: every terrain that has no rises of its own in this direction. **/
	var ?terrain:String;
	/** The platform it is a side of (`platform name { rise … }`); null: a level of the ground. **/
	var ?platform:String;
	/** An atlas name, `span` frames from the edge outward: the side's middle (the first of `sides`). **/
	var side:String;
	/** The side's middle, one name or several taken in turn along the run: `side: "a", "b"`. **/
	var sides:Array<String>;
	/**
		The side's two ends and a side one cell wide, when the tileset draws them apart (else `side`):
		`left` the piece on the run's first cell, `right` on its last.
	**/
	var ?left:String;
	var ?right:String;
	/**
		Ends of several pieces, in reading order (left to right, top to bottom), the square grid:
		`left: "a", "b"` puts a on the run's first cell and b on its second, `right: "y", "z"` y on its
		last but one and z on its last (a short run's cell takes the nearer end's). Null for one piece.
	**/
	var ?lefts:Array<String>;
	var ?rights:Array<String>;
	var ?single:String;
	/**
		The corners, on the square grid, each `span` frames like a side: `outerLeft`/`outerRight` a
		wedge on the cells just past a run's first/last cell, where the cell beside its end stands
		lower than its top (a slanted face round an outer corner), not drawn on a cell another side
		covers; `innerLeft`/`innerRight` the run's end piece in place of `left`/`right` where the run
		stops against ground as high as its top (an inner corner); `singleInnerLeft`/`singleInnerRight`
		a side one cell wide whose left/right end stops so (the other plain), `singleInner` both.
		`outerLeft`/`outerRight` are the wedge's piece beside the run.
	**/
	var ?outerLeft:String;
	var ?outerRight:String;
	/**
		A wedge several cells across (`outerLeft: "w1", "w2"`), in reading order, each `span` frames:
		the last of `outerLefts` and the first of `outerRights` beside the run, the others farther out
		along the run's line, as far as the ground there stands lower than the top. Null for one piece.
	**/
	var ?outerLefts:Array<String>;
	var ?outerRights:Array<String>;
	var ?innerLeft:String;
	var ?innerRight:String;
	var ?singleInnerLeft:String;
	var ?singleInnerRight:String;
	var ?singleInner:String;
	var span:Int;
	/**
		On the isometric and hex grids (`foot: yes`): each piece's last frame is its foot, drawn on the
		band of the side that meets the ground in front, the frames before it from the top down above
		it (the last of those again); a side one level high is its foot alone. Null or false: the
		frames from the top down, the last again below them.
	**/
	var ?foot:Bool;
	/**
		Where the side is drawn from the higher cell: down (the default), up, left or right on the
		orthogonal grid; on the isometric one down (both front faces in one piece), se or sw (one face);
		on the hex one down (the whole lower outline, also `lower`), se, sw, and s for flat hexes.
	**/
	var toward:String;
	/** How the cells its side covers collides (`collide: full`): null to leave the shape under it as it is. **/
	var ?collide:TileCollide;
	/**
		Shapes by the piece its side draws on a cell (`collide { left, outerLeft: slope ne  side: full }`,
		the square grid), over `collide`: keys `side`, `left`, `right`, `single`, `outerLeft`,
		`outerRight`, `innerLeft`, `innerRight`, `singleInnerLeft`, `singleInnerRight`, `singleInner`;
		null for none.
	**/
	var ?collidePieces:Map<String, TileCollide>;
	/** What the game reads of the cells a side covers: `metadata { wall:bool => true }`. **/
	var metadata:Map<String, ParsedSettingValue>;
}

/**
	`platform name { edge: autotile  rise <n> { … } }`: a kind of higher level that is not the ground
	raised: a tree top, a roof. Its `edge` is drawn over all of it, inside and rim, on whatever terrain
	is under it, and its sides are its own. A map puts it where a character of its levels legend says
	(`levels { legend { "c": 1 canopy } rows: [ … ] }`).
**/
@:nullSafety
typedef TilesetPlatformDef = {
	var name:String;
	/** The autotile its top is drawn with, every cell of it. **/
	var ?edge:String;
}

/**
	`cell name { draw: over metadata { … } }`: what a named cell of the layers is, wherever it is placed.
	`size: w, h` makes it an object of several cells (a tree, a house) whose image is `w` by `h` cells:
	the layer's character marks its `anchor` cell (its bottom-left one unless given), it is drawn among
	the actors sorted by its feet unless `draw:` says otherwise, and its name and metadata are on every
	cell it covers. `draw: side` puts it in place of a rise's side: where it covers one, the side is not
	drawn, and it is drawn in the side's place and order (a doorway, an arch or a drain in a wall face).
**/
@:nullSafety
typedef TilesetCellDef = {
	var name:String;
	/** The sheet its frames are in, when a map draws from several tilesets (its tileset's `atlas:`; set by the builder's merge); null: the map's tileset's. **/
	var ?atlas:String;
	/** Where it is drawn, over the layer's own `draw:`: under, over, top, actors (among them, sorted by its feet; written `sorted` or `actors`), or side (in place of a rise's side it covers). **/
	var ?draw:String;
	/** In cells; 1 by 1 when not given. **/
	var ?width:Int;
	var ?height:Int;
	/** The cell of the object the layer's character marks, from its top-left: (0, height - 1) when not given. **/
	var ?anchorX:Int;
	var ?anchorY:Int;
	/** `offset: x, y`: pixels its picture is moved, past the tileset's `tileOffset`; where it sorts among the actors stays on its cells. **/
	var ?offsetX:Int;
	var ?offsetY:Int;
	/** `fps: n`: its frames are an animation played in a loop, n a second, instead of variants by position. **/
	var ?fps:Float;
	/**
		`countsAs: terrain`: the cells it covers count as that ground terrain for the autotiles of the
		cells around them, and that terrain (and any between it and the cell's own) is not drawn under
		it: a slope piece that the ground beside it runs into, with no corner or edge drawn against it.
		(An overlay terrain's `joins:` is another thing: the overlays its autotile counts as its own.)
	**/
	var ?countsAs:String;
	/**
		`autotile: name`: drawn by a `connect16` autotile in place of frames of its name, the piece
		joining it to the same cell on each of its four sides (N 1, E 2, S 4, W 8): a fence, a wall, a
		hedge, a pipe. On a layer `on: corners` it stands on the corners between cells.
	**/
	var ?autotile:String;
	/** How every cell it covers collides (`collide: full`): null to leave the shape under it as it is. **/
	var ?collide:TileCollide;
	var metadata:Map<String, ParsedSettingValue>;
}

/**
	`grid: orthogonal, w, h` | `grid: isometric, w, h` | `grid: hex, w, h, pointy|flat, odd|even[, side]`:
	the grid a tileset's tiles are laid on, `bh.base.TileGrid` at runtime. `w` by `h` is a cell's box
	(a diamond's, a hex's). A hex's `side` is the length of its two sides that run across the push
	(upright for pointy, level for flat; Tiled's hex side length), half the box when unsaid (a
	regular hex); `odd` pushes the odd rows (pointy) or columns (flat) half a cell over.
**/
@:nullSafety
typedef TilesetGridDef = {
	/** `orthogonal`, `isometric` or `hex`. **/
	var kind:String;
	var width:Int;
	var height:Int;
	var ?pointy:Bool;
	var ?odd:Bool;
	var ?side:Int;
}

/** `#name tileset { … }`: what a tile map is drawn with. **/
@:nullSafety
typedef TilesetDef = {
	/** A cell's width in pixels (`tileSize: n`, or the grid's width). **/
	var tileSize:Int;
	/** `grid:`: the grid its tiles are laid on; null for the square one of `tileSize`. **/
	var ?grid:TilesetGridDef;
	/** `tileOffset: x, y`: pixels every frame is moved after it is put on its cell. **/
	var ?tileOffsetX:Int;
	var ?tileOffsetY:Int;
	/** `lift: n`: pixels a level raises a cell on the isometric and hex grids (half a cell's height when unsaid). **/
	var ?lift:Int;
	/** The sheet the named cells are in (an atlas2 file or inline block). **/
	var atlas:String;
	/** Every tileset's `atlas:`, in order, when a map draws from several (set by the builder's merge): a layer's cell with no sheet of its own is in the first that has it. **/
	var ?atlases:Array<String>;
	/** An autotile drawn along the rim of "level >= L" for every level L above 0: a higher level's outline. **/
	var ?edge:String;
	/** By terrain: the outline of a higher level where that terrain is on top (`edge grass: rim`), in place of `edge`. **/
	var edges:Map<String, String>;
	/** Drawn in this order, bottom first; each ground terrain is drawn under every ground terrain after it. The overlays (`over: true`) come last, each over its own cells. **/
	var terrains:Array<TilesetTerrainDef>;
	/** Pairs of terrains drawn with their own autotile where they meet. **/
	var transitions:Array<TilesetTransitionDef>;
	/** By rise, the smallest first; a platform's sides are among them, with its name. **/
	var rises:Array<TilesetRiseDef>;
	/** The kinds of higher level that are not the ground raised. **/
	var platforms:Array<TilesetPlatformDef>;
	var cells:Array<TilesetCellDef>;
	/** The ramps a map's levels legend may put in a side's place (`"/": ramp stairs`); square grid only. **/
	var ?ramps:Array<TilesetRampDef>;
	/** The cut corners a map's levels legend may put on a raised cell (`"/": cut slope`); square grid only. **/
	var ?cuts:Array<TilesetCutDef>;
	/** The bridges a map's levels legend may lay over lower cells (`"=": bridge planks`); square grid only. **/
	var ?bridges:Array<TilesetBridgeDef>;
	/**
		`levelBlock: w, h`: levels are whole blocks of w x h cells, the blocks on multiples of w and h
		(the last ones cut by the map's right and bottom sides): a map's levels rows are one level a
		block, and `TileMap.setLevel` changes the block a cell is in. For art that cannot draw a ledge
		or a step narrower than a block. Null: every cell on its own. Square grid only.
	**/
	var ?levelBlockW:Int;
	var ?levelBlockH:Int;
}

/**
	`bridge name { ew: "deck" left: "deckL" right: "deckR" under: "legs" span: 1 ns: "deckV" top: "deckT" bottom: "deckB" metadata { … } }`:
	a walk over lower cells between two cells of one higher level. A map's levels legend puts it on
	the lower cells (`"=": bridge planks`, their ground at level 0 unless a level is given); a run of
	them across or down, with ground of the same higher level just past both its ends, is one
	bridge at that level, the deck. Running east-west its cells take `ew` (`left`, `right` at its
	ends), and `under` (`underLeft`, `underRight`) is drawn below its last row over `span` cells: the
	deck's front, its legs or arches; running north-south they take `ns` (`top`, `bottom`). A piece
	is an atlas name whose frames are the bridge's rows across its width, a frame a row (the last
	frame for the rest). The higher level's rim stays whole and no side falls on it; it is drawn
	among the actors, at the bottom of all it draws. Square grid only.
**/
@:nullSafety
typedef TilesetBridgeDef = {
	var name:String;
	var ?ew:String;
	var ?left:String;
	var ?right:String;
	var ?under:String;
	var ?underLeft:String;
	var ?underRight:String;
	var ?ns:String;
	var ?top:String;
	var ?bottom:String;
	/** How many cells `under` is drawn over, below an east-west bridge. **/
	var span:Int;
	/** How its deck's cells, for a level as high as the deck collides (`collide: full`): null to leave the shape under it as it is. **/
	var ?collide:TileCollide;
	/** What the game reads of its deck's cells, over their ground's: `metadata { walk:bool => true }`. **/
	var metadata:Map<String, ParsedSettingValue>;
}

/**
	`cut name { nw: "a" ne: "b" sw: "c" se: "d" faceSW: "e" faceSE: "f" }`: a raised level's corner cut
	across on a slant, its rim running diagonally. A map's levels legend puts it on the corner cell of a
	level (`"/": cut slope`, level 1 unless a level is given): the one corner of the cell whose two
	sides face lower ground. There the edge is not drawn; the corner's piece is. A corner's pieces are
	listed left to right as drawn, one a cell: one piece for 45°, two for a slope of 2 cells across a
	cell up (2:1), the corner cell the first of them for `nw`/`sw` and the last for `ne`/`se`, the rest
	on the cells beside it along the level's rim. Where cuts follow each other as a staircase, the
	level's inner corners between them are drawn as its middle. `faceSW`/`faceSE` (as many as the
	corner's pieces) are drawn in place of the side under a bottom corner, a frame a cell of its span.
	`swJoin`/`seJoin` (as many as the corner's pieces) in place of `sw`/`se` where a staircase's slant
	goes on into the cut above (a same cut's corner a run across and a row up): no outline where the
	slant leaves the cell. Square grid, an edge drawn by cell (cross, blob47, connect16).
**/
@:nullSafety
typedef TilesetCutDef = {
	var name:String;
	var ?nw:Array<String>;
	var ?ne:Array<String>;
	var ?sw:Array<String>;
	var ?se:Array<String>;
	var ?faceSW:Array<String>;
	var ?faceSE:Array<String>;
	var ?swJoin:Array<String>;
	var ?seJoin:Array<String>;
}

/**
	`ramp name { piece: "stairs" left: "stairsL" right: "stairsR" metadata { … } }`: stairs or a slope
	from one level to the next. A map's levels legend puts it on a cell (`"/": ramp stairs`, level 0
	unless a level is given) where a higher cell's side falls: the first cell beyond the higher cell
	toward a rise's direction. There the side is not drawn; the ramp's `piece` is, over the side's
	`span` cells, a frame a cell; a run of ramp cells along the side takes `left` and `right` at its
	ends, a ramp one cell wide `single`. The higher level's edge is open toward it. Square grid only.
**/
@:nullSafety
typedef TilesetRampDef = {
	var name:String;
	var piece:String;
	var ?left:String;
	var ?right:String;
	var ?single:String;
	/** On the higher cell the ramp hangs from, in place of the level's edge there: the top step (`top:`), with ends as the ramp's (`topLeft:`, `topRight:`, `topSingle:`). Null: the edge is left open there. **/
	var ?top:String;
	var ?topLeft:String;
	var ?topRight:String;
	var ?topSingle:String;
	/**
		Drawn over what is there, each where it applies: `outerLeft`/`outerRight` on the flight's first/last
		cells (a frame a cell of the span) where the higher cell beside its end stands lower (the flight at
		the level's corner), `topOuterLeft`/`topOuterRight` on its top cell there; `besideLeft`/`besideRight`
		on the side's cells just left/right of the flight, where the higher cell above them is as high as the
		flight's top, `topBesideLeft`/`topBesideRight` on that higher cell: the outlines a flight lower than
		the level beside it gives them.
	**/
	var ?outerLeft:String;
	var ?outerRight:String;
	var ?topOuterLeft:String;
	var ?topOuterRight:String;
	var ?besideLeft:String;
	var ?besideRight:String;
	var ?topBesideLeft:String;
	var ?topBesideRight:String;
	/** How the cells it covers, over the rise's collides (`collide: full`): null to leave the shape under it as it is. **/
	var ?collide:TileCollide;
	/** What the game reads of the cells it covers, in place of the rise's: `metadata { climb:bool => true }`. **/
	var metadata:Map<String, ParsedSettingValue>;
}

/** `layer name { legend { "s": skull } rows: [ … ] }`: cells placed as they are; a space is no cell. **/
@:nullSafety
typedef TilemapLayerDef = {
	var name:String;
	var legend:Map<String, String>;
	var rows:Array<String>;
	/** The sheet its cells are in; the tileset's atlas when not given. **/
	var ?sheet:String;
	/** `under` the actors (the default; a cell the tileset lists in `over` still goes above them), `over` them, `top`, above everything (shadows), `actors` (written `sorted` or `actors`), or `side`, in place of a rise's side. **/
	var draw:String;
	/**
		`on: corners`: its rows are the corners between the cells, one more each way than the map's
		((width + 1) x (height + 1)), and each of its cells is drawn by its autotile, centred on its
		corner: a fence or a wall along the cells' edges. `cells` (the default, null) a character a cell.
	**/
	var ?on:String;
	/**
		`rule { on: grass  chance: 8%  cell: flower 3 | mushroom }`: cells the layer places by the map's
		terrain, where its rows leave a space, each rule in turn on the cells no earlier one filled.
	**/
	var ?rules:Array<TilemapRuleDef>;
	/** `seed: 7`: the rules' draws, the same every build for the same seed; 0 when not given. **/
	var ?seed:Int;
	/** `offset: x, y`: pixels its cells' pictures are moved, past each cell's own offset; null for none. **/
	var ?offsetX:Int;
	var ?offsetY:Int;
	/**
		`parallax: 0.5` (or `0.5, 0.8` for x and y): how fast it scrolls with the view, the map's own
		cells at 1; null for 1. A layer at 0 stays on screen, one at 0.5 moves at half the map's speed.
	**/
	var ?parallaxX:Float;
	var ?parallaxY:Float;
	/**
		`"<": tree flipX`: how a legend character's cell is turned, as `Autotile.transform` makes it
		(flipped, then turned a quarter clockwise as many times); only characters with a turn are in it.
	**/
	var ?turns:Map<String, Int>;
}

/**
	A layer's `rule { … }`: on every cell whose terrain is one of `on` (its ground, or an overlay on it),
	that meets the rest, a cell drawn from `cells` by `weights`, with `chance` of one at all.
**/
@:nullSafety
typedef TilemapRuleDef = {
	/**
		Terrains (or overlays) the cell is; an object of several cells needs each cell it covers to be one.
		In every list of a rule `none` is a name too: a cell with no ground and no overlay, and for a
		neighbour what is outside the map.
	**/
	var on:Array<String>;
	/** `beside: water`: one of the cell's neighbours (8, or 6 on the hex grid) is one of these. **/
	var ?beside:Array<String>;
	/** `not beside: water`: none of its neighbours is one of these. **/
	var ?notBeside:Array<String>;
	/** `above:`, `below:`, `left:`, `right:` and their `not` forms, as written; null when none is. Square grid. **/
	var ?toward:Array<TilemapRuleToward>;
	/** `level: 1` or `level: 1..3`: the cell's level within these, both included. **/
	var ?levelMin:Int;
	var ?levelMax:Int;
	/** 0..1, of a cell that meets the rule having a cell at all (`chance: 8%`); 1 when not given. **/
	var chance:Float;
	/** The tileset's cells it places (`cell: flower 3 | mushroom`), each drawn by its weight. **/
	var cells:Array<String>;
	var weights:Array<Float>;
	/** How each of `cells` is turned (`cell: tree | tree flipX`), as `TilemapLayerDef.turns`; null when none is. **/
	var ?turns:Array<Int>;
	/** Where it is written in its file, for the builder's errors. **/
	var ?line:Int;
}

/**
	A rule's test of the one neighbour in a direction of the screen (`above: none`, `not left: water`):
	that neighbour is one of `names` (with `not`: is none of them). `dir` 0 above (cx, cy - 1),
	1 right (cx + 1, cy), 2 below (cx, cy + 1), 3 left (cx - 1, cy); nothing to do with a map's levels.
**/
@:nullSafety
typedef TilemapRuleToward = {
	var dir:Int;
	var not:Bool;
	var names:Array<String>;
}

/** A mark the game reads by name, in cells: a point, or a rectangle with `w` and `h`. **/
@:nullSafety
typedef TilemapMarkDef = {
	var name:String;
	var x:Int;
	var y:Int;
	var ?w:Int;
	var ?h:Int;
}

/** `#name tilemap { … }`: rows of characters, one a cell. **/
@:nullSafety
/** A tileset a map names after its first (`tileset: plains, external(lib), swamp`). **/
typedef TilemapTilesetRef = {
	var tileset:String;
	/** `external(name), tileset`: the tileset is in an imported file. **/
	var ?tilesetImport:String;
}

typedef TilemapDef = {
	var tileset:String;
	/** `tileset: external(name), tileset`: the tileset is in an imported file. **/
	var ?tilesetImport:String;
	/**
		`tileset: plains, swamp`: the tilesets after the first, whose grounds and cells the map draws
		too, each later one's grounds over the earlier's (`MultiAnimBuilder` merges them); null for one.
	**/
	var ?moreTilesets:Array<TilemapTilesetRef>;
	var width:Int;
	var height:Int;
	/** Character -> terrain name, or `none`; with the overlays on it after a `+` each (`water+boardwalk`, `TilemapLegendTools.namesOf`). **/
	var legend:Map<String, String>;
	var terrain:Array<String>;
	/** One character a cell, the cell's level: a digit is itself, any other character is in `levelLegend`; empty for a flat map. **/
	var levels:Array<String>;
	/** `levels { legend { "A": 10 } rows: [...] }`: what a character that is not a digit stands for. **/
	var levelLegend:Map<String, Int>;
	/** `levels { legend { "c": 1 canopy } … }`: the platform a character of the levels legend stands for, with its level. **/
	var levelPlatforms:Map<String, String>;
	/** `levels { legend { "/": ramp stairs } … }`: the ramp of the tileset a character of the levels legend stands for, with its level. **/
	var ?levelRamps:Map<String, String>;
	/** `levels { legend { "/": cut slope } … }`: the cut of the tileset a character of the levels legend stands for, with its level. **/
	var ?levelCuts:Map<String, String>;
	/** `levels { legend { "=": bridge planks } … }`: the bridge of the tileset a character of the levels legend stands for, with its cells' ground level. **/
	var ?levelBridges:Map<String, String>;
	var layers:Array<TilemapLayerDef>;
	var marks:Array<TilemapMarkDef>;
	/** Where the map is defined in its file (the DevBridge's `map_list` says it). **/
	var ?line:Int;
	/** Made by `tilemap(fill(…))` where it is placed, not read from a `#name tilemap`: its parameters make it again, a reload never reads it. **/
	var ?fill:Bool;
	/**
		Made by `MultiAnimBuilder.buildTilemapRows` or `buildTilemapAs` from rows code gave: a reload
		makes it again of them, never reads a `#name tilemap`'s rows.
	**/
	var ?rows:Bool;
	/**
		With `rows`, made by `MultiAnimBuilder.buildTilemapAs`: the written map (of the map's own name)
		whose tilesets, legends and layers it has, as the parse it was made from had it. A reload reads
		that map again where its file's new parse has another.
	**/
	var ?madeAs:TilemapDef;
}

@:nullSafety
enum Atlas2Source {
	A2SFile(filename:ReferenceableValue);
	A2SSheet(sheetName:ReferenceableValue);
}

@:nullSafety
typedef Atlas2EntryDef = {
	var name:String;
	var x:Int;
	var y:Int;
	var w:Int;
	var h:Int;
	var ?offsetX:Null<Int>;
	var ?offsetY:Null<Int>;
	var ?origW:Null<Int>;
	var ?origH:Null<Int>;
	var ?split:Null<Array<Int>>;
	var ?index:Null<Int>;
	/** `origin: frame` (true) / `origin: trimmed`: drawn alone in its untrimmed frame or as trimmed (the default). */
	var ?framed:Null<Bool>;
}

@:nullSafety
typedef Atlas2Def = {
	var source:Atlas2Source;
	var entries:Array<Atlas2EntryDef>;
}

@:nullSafety
enum StateAnimConstruct {
	IndexedSheet(sheet:String, name:ReferenceableValue, fps:ReferenceableValue, loop: Bool, center:Bool);
}

/** Where a `stateanim(file, …)` given `frame:` or `progress:` stands: held there, not on its own
 *  clock, moved by the parameters the value uses (`AnimationSM.seekFrame` / `seekProgress`). */
@:nullSafety
enum StateAnimSeek {
	/** `frame: $k`: the k-th frame of the animation playing, 0 the first, counting frames only. */
	SAFrame(frame:ReferenceableValue);
	/** `progress: $t`: `t` of the way through the animation playing, 0 its start, 1 its end. */
	SAProgress(progress:ReferenceableValue);
}

@:nullSafety
class StateAnimSeekTools {
	/** The value written: `$k` of `frame: $k`, `$t` of `progress: $t`. */
	public static function value(seek:StateAnimSeek):ReferenceableValue {
		return switch seek {
			case SAFrame(v) | SAProgress(v): v;
		}
	}

	/** Why a parameter it uses cannot be changed where it is frozen (`untracked_param`): `stateanim frame`, `stateanim progress`. */
	public static function reason(seek:StateAnimSeek):String {
		return switch seek {
			case SAFrame(_): "stateanim frame";
			case SAProgress(_): "stateanim progress";
		}
	}
}

/** `hide => [weapon_front, weapon_back]` on a `stateanim(file, …)`, a `staticRef` or a `dynamicRef`:
 *  layers of the `.anim` (its `layers:`) not drawn, as `sm.layer(name).visible = false`. The names as
 *  written; `line` where they are, for the error naming a layer the `.anim` has not. */
@:nullSafety
typedef HiddenLayers = {
	final names:Array<String>;
	final line:Int;
}

@:nullSafety
typedef TextStyleDef = {
	var name:String;
	var color:Null<ReferenceableValue>; // RVInteger(0xAARRGGBB) or $param reference, null if not specified
	var fontName:Null<ReferenceableValue>; // font() value or $param, null if not specified
}

@:nullSafety
typedef TextImageDef = {
	var name:String;
	var tileSource:TileSource;
	var valign:Null<String>; // "top", "middle", "bottom" or null
	var spacing:Null<Float>; // pixels after image, or null
}

@:nullSafety
typedef TextDef = {
	var fontName:ReferenceableValue;
	var text:ReferenceableValue;
	var color:ReferenceableValue;
	var halign:Null<HorizontalAlign>;
	var textAlignWidth:TextAlignWidth;
	var letterSpacing:Float;
	var lineSpacing:Float;
	var lineBreak:Bool;
	var dropShadowXY:Null<bh.base.FPoint>;
	var dropShadowColor:Int;
	var dropShadowAlpha:Float;
	// Rich text (replaces isHtml)
	var styles:Null<Array<TextStyleDef>>;
	var images:Null<Array<TextImageDef>>;
	var condenseWhite:Null<Bool>;
	var hasMarkup:Bool; // auto-detected from text literal
	// Auto-fit: try fallback fonts when text overflows
	var autoFitFonts:Null<Array<ReferenceableValue>>;
	var autoFitMode:Null<AutoFitMode>;
}

// ========== Data block types ==========

@:nullSafety
enum DataValueType {
	DVTInt;
	DVTFloat;
	DVTString;
	DVTBool;
	/** A colour, written as every colour of a .manim is (`#FFF4D6`, `#RGB`, `#RRGGBBAA`, `0xAARRGGBB`, a
	 *  colour's name) and held as its Int, AARRGGBB (`DVInt`). */
	DVTColor;
	DVTEnum(enumName:String);
	DVTRecord(recordName:String);
	DVTArray(elementType:DataValueType);
	/** The id of a row of a keyed record (`ref card`): checked against the block's tables of it. */
	DVTRef(recordName:String);
}

@:nullSafety
enum DataValue {
	DVInt(v:Int);
	DVFloat(v:Float);
	DVString(v:String);
	DVBool(v:Bool);
	DVArray(elements:Array<DataValue>);
	DVRecord(recordName:String, fields:Map<String, DataValue>);
	DVEnumValue(enumName:String, value:String);
	/** A row of a keyed record named by its id. */
	DVRef(recordName:String, id:String);
}

@:nullSafety
typedef DataEnumDef = {
	var name:String;
	var values:Array<String>;
}

/** An annotation: `@unit("energy")`, `@range(0, 3)`, `@by(claude)`. Its arguments are plain values;
 *  a bare word is a string. The parser checks the ones it knows (`range`, `default`, `step`, `unit`,
 *  `says`) and keeps every other as it is, for tools to read. */
@:nullSafety
typedef DataMeta = {
	var name:String;
	var args:Array<DataValue>;
}

@:nullSafety
typedef DataRecordField = {
	var name:String;
	var type:DataValueType;
	var optional:Bool;
	/** The field rows of this record are found by (`key id`). */
	var ?key:Bool;
	var ?meta:Array<DataMeta>;
}

@:nullSafety
typedef DataRecordDef = {
	var name:String;
	var fields:Array<DataRecordField>;
	/** The name of its key field: an array of it is a table, its rows found by that field. */
	var ?key:String;
}

@:nullSafety
typedef DataFieldDef = {
	var name:String;
	var type:DataValueType;
	var value:DataValue;
	/** The line of the .manim file the field starts on. */
	var ?line:Int;
	/** Annotations written before the field. */
	var ?meta:Array<DataMeta>;
	/** For an array of records: each row's annotations, in the rows' order. */
	var ?rowMeta:Array<Array<DataMeta>>;
}

/** How a table is drawn from: `reward: pick(all, weight: weight, draws: 3)`. */
@:nullSafety
typedef DataPickDef = {
	var name:String;
	/** The field holding the table it draws from. */
	var over:String;
	/** The column the odds are read from: the table's own, or with `through`, the linked row's. */
	var by:String;
	/** A `ref` field of the table's rows whose linked row holds `by` (`weight: tier.weight`). */
	var ?through:String;
	/** Each row at its chance (the `otherwise` row with what is left); otherwise, by weight. */
	var chance:Bool;
	var draws:Int;
	var repeats:Bool;
	var ?otherwise:String;
	var line:Int;
	var ?meta:Array<DataMeta>;
}

@:nullSafety
typedef DataDef = {
	var enums:Map<String, DataEnumDef>;
	var records:Map<String, DataRecordDef>;
	var fields:Array<DataFieldDef>;
	var ?picks:Array<DataPickDef>;
	/** The line the block's body starts on. */
	var ?line:Int;
}

@:nullSafety
enum NodeType {
	FLOW(maxWidth:Null<ReferenceableValue>, maxHeight:Null<ReferenceableValue>, minWidth:Null<ReferenceableValue>, minHeight:Null<ReferenceableValue>,
		lineHeight:Null<ReferenceableValue>, colWidth:Null<ReferenceableValue>, layout:Null<MacroFlowLayout>,
		paddingTop:Null<ReferenceableValue>,paddingBottom:Null<ReferenceableValue>, paddingLeft:Null<ReferenceableValue>, paddingRight:Null<ReferenceableValue>,
		horizontalSpacing:Null<ReferenceableValue>, verticalSpacing:Null<ReferenceableValue>, debug:Bool, multiline:Bool,
		bgSheet:Null<ReferenceableValue>, bgTile:Null<ReferenceableValue>,
		overflow:Null<MacroFlowOverflow>, fillWidth:Bool, fillHeight:Bool, reverse:Bool,
		hAlign:Null<MacroFlowAlign>, vAlign:Null<MacroFlowAlign>,
		bgMode:Null<NinePatchMode>
		);
	SPACER(width:Null<ReferenceableValue>, height:Null<ReferenceableValue>);
	BITMAP(tileSource:TileSource, hAlign:HorizontalAlign, vAlign:VerticalAlign);
	POINT;
	// `filename`: a string as any other, so it may be built from parameters ('units/${$kind}.anim');
	// `seek`: `frame:` / `progress:`, null for an animation on its own clock (its `hide => [...]` is
	// the node's `hiddenLayers`, as a ref's)
	STATEANIM(filename:ReferenceableValue, initialState:ReferenceableValue, selector:Map<String, ReferenceableValue>, seek:Null<StateAnimSeek>);
	STATEANIM_CONSTRUCT(initialState:ReferenceableValue, construct:Map<String, StateAnimConstruct>, externallyDriven:Bool);
	PIXELS(shapes:Array<PixelShapes>);
	TEXT(textDef:TextDef);
	RICHTEXT(textDef:TextDef);
	PROGRAMMABLE(isTileGroup:Bool, parameters:ParametersDefinitions, paramOrder:Array<String>);
	TILEGROUP;
	RELATIVE_LAYOUTS(layoutsDef:LayoutsDef);
	PATHS(paths:PathsDef);
	ANIMATED_PATH(animatedPathDef:AnimatedPathDef);
	CURVES(curves:CurvesDef);
	PARTICLES(particles:ParticlesDef);
	APPLY;
	LAYERS;
	MASK(width:ReferenceableValue, height:ReferenceableValue);
	REPEAT(varName:String, repeatType:RepeatType);
	REPEAT2D(varNameX:String, varNameY:String, repeatTypeX:RepeatType, repeatTypeY:RepeatType);
	STATIC_REF(externalReference:Null<String>, programmableReference:ReferenceableValue, parameters:Map<String, ReferenceableValue>);
	PLACEHOLDER(type:PlaceholderTypes, replacementSource:PlaceholderReplacementSource);
	/** `ninepatch(sheet, tile, w, h [, stretch|tile] [, index: i] [, fps: f])`: sheet and tile are
	 *  string expressions (`$style + "_hover"`), `mode` null when the element does not say,
	 *  `index` the frame of an indexed atlas name (0), `fps` plays the name's frames in a loop. */
	NINEPATCH(sheet:ReferenceableValue, tilename:ReferenceableValue, width:ReferenceableValue, height:ReferenceableValue,
		mode:Null<NinePatchMode>, index:Null<ReferenceableValue>, fps:Null<ReferenceableValue>);
	INTERACTIVE(width:ReferenceableValue, height:ReferenceableValue, id:ReferenceableValue, debug:Bool,
		metadata:Null<Array<{key:ReferenceableValue, type:SettingValueType, value:ReferenceableValue}>>);
	PALETTE(paletteType:PaletteType);
	/** `#name cursor { pointer: sheet("ui", "hand"), hot: 3, 1 }`: bitmap cursors the screen
	 *  manager registers with `CursorManager` when the file loads. Root node only. */
	CURSORS(cursors:Array<CursorDef>);
	/** `#name sounds { … }`: a bank of sounds the screen manager's `audio` plays by name. */
	SOUNDS(def:SoundsDef);
	/** `#name mix { … }`: the buses, VCAs and snapshots of the game's sound. */
	MIX(def:MixDef);
	/** `#name music { … }`: tracks of music, played one at a time, by screen or from code. */
	MUSIC(def:MusicDef);
	GRAPHICS(elements:Array<PositionedGraphicsElement>);
	AUTOTILE(autotileDef:AutotileDef);
	TILESET(tilesetDef:TilesetDef);
	TILEMAP(tilemapDef:TilemapDef);
	TILEMAP_REF(externalReference:Null<String>, name:String);
	/** `tilemap(fill([external(imp),] tileset, terrain: t, cols: c, rows: r))`: a map of the tileset made
	 *  where it is placed, `cols` by `rows` cells of one terrain in a ring of `none`, so its edges are
	 *  drawn as a written map's are. `terrain` a string, `cols` and `rows` integers, any of them `$params`. */
	TILEMAP_FILL(externalReference:Null<String>, tileset:String, terrain:ReferenceableValue, cols:ReferenceableValue, rows:ReferenceableValue);
	ATLAS2(atlas2Def:Atlas2Def);
	DATA(dataDef:DataDef);
	SLOT(parameters:Null<ParametersDefinitions>, paramOrder:Null<Array<String>>);
	SLOT_CONTENT;
	DYNAMIC_REF(externalReference:Null<String>, programmableReference:ReferenceableValue, parameters:Map<String, ReferenceableValue>);
	FINAL_VAR(name:String, value:ReferenceableValue);
	SWITCH(paramName:String, arms:Array<SwitchArm>);
	/** `ext name(positional, key: value)`: an integration point, a thing another library draws (`Extensions`). Its
	 *  arguments by position and by name, as written; read with nothing installed, checked against the point's
	 *  description where one is known (`ExtCatalog`) and when it is built. `line`: where `ext` is written, for the
	 *  point's errors. */
	EXTENSION(name:String, args:Array<ExtArg>, line:Int);
	/** `#name programmable3d(params) { … }`: a 3D thing made of one model, its animations, parts, points and
	 *  shaders by parameters. A root block; built by `MultiAnimBuilder.buildProgrammable3D` into a
	 *  `Programmable3D` (an `h3d.scene.Object`), never placed in a 2D tree. */
	PROGRAMMABLE3D(def:Programmable3DDef);
	/** `#name look(params) { … }`, `#name camera(params) { … }` or `#name scene(params) { … }`: what a 3D
	 *  scene is lit with, seen through, and set with. Root blocks; built by `MultiAnimBuilder.buildLook3D`,
	 *  `buildCamera3D` and `buildScene3D`, never placed in a 2D tree. */
	BLOCK3D(kind:Block3DKind, def:Block3DDef);
	/** `#name particles3d { … }`: pieces that face the camera, born, moved and faded by a recipe
	 *  (`Particles3D`). A root block; built by `MultiAnimBuilder.buildParticles3D`, or put on a point of a
	 *  `programmable3d` by a `particles` line. */
	PARTICLES3D(def:Particles3DDef);
	/** `view3d([external(alias), ]"scene", width: w, height: h[, speed: n][, clear: yes])`: a 3D scene shown in
	 *  a rectangle of a 2D screen, a `scene` of the file (or of an imported one) drawn into a picture every
	 *  frame (`bh.ui.View3D`). A 2D element like any other: placed, named, layered and under `@()`. */
	VIEW3D(def:View3DDef);
	/** `model3d("file" | name(param => value) | shape, size: n | unit: n[, turn: d][, tilt: d][, roll: d][, pitch: d]…)`:
	 *  one 3D thing shown at a size in pixels, with no perspective and nothing behind it (`bh.ui.ModelView3D`).
	 *  A 2D element like any other, placed by the thing's origin. */
	MODEL3D(def:Model3DDef);
}

/** What `model3d(…)` says. Every value may use the programmable's parameters and is set in place when one
 *  changes: a turn turns the thing, a parameter of a `programmable3d` is given to it, another file or
 *  block shows that in its place. */
typedef Model3DDef = {
	/** What is shown: a model by its file, a `programmable3d` of the file with its parameters, a shape. */
	what:Attach3D,
	/** `size: n`: the pixels the thing's longest side is. One of `size` and `pixelsPerUnit` is needed. */
	size:Null<ReferenceableValue>,
	/** `pixelsPerUnit: n`: the pixels one unit of the thing is, in place of `size`. */
	pixelsPerUnit:Null<ReferenceableValue>,
	/** Degrees: round its up, the camera raised (0 level, 90 from above), round its nose, its nose lifted. */
	turn:Null<ReferenceableValue>,
	tilt:Null<ReferenceableValue>,
	roll:Null<ReferenceableValue>,
	pitch:Null<ReferenceableValue>,
	/** `look: name`: a `look` of the file that lights it, in place of the light it has without one. */
	look:Null<ReferenceableValue>,
	/** `pixels: yes`: drawn at the screen's own pixels and not smoothed, to sit with pixel art. */
	pixels:Null<ReferenceableValue>,
	/** `pad: n`: pixels of room round the thing (2 when not written). */
	pad:Null<ReferenceableValue>,
	/** `center: yes`: the element's place is the middle of the thing, not its origin. */
	center:Null<ReferenceableValue>,
	/** `speed: n`: seconds of the thing's animations for each of the screen's (1; 0 stops them). */
	speed:Null<ReferenceableValue>,
	/** The line `model3d` is written on, for errors. */
	line:Int,
};

/** What `view3d(…)` says. Every value may use the programmable's parameters and is set in place when one
 *  changes: another scene's name shows that scene, a size resizes the view. */
typedef View3DDef = {
	/** The `scene` block's name. */
	scene:ReferenceableValue,
	/** The rectangle, in the screen's pixels: whole numbers of 1 or more. */
	width:ReferenceableValue,
	height:ReferenceableValue,
	/** `external(alias)`: the import the scene is in; null for this file. */
	externalReference:Null<String>,
	/** `speed: n`: seconds of the scene for each of the screen's (1 when not written; 0 stops it). */
	speed:Null<ReferenceableValue>,
	/** `clear: yes`: nothing behind a scene whose look has no `background`, so the 2D under the view shows. */
	clear:Null<ReferenceableValue>,
	/** The line `view3d` is written on, for errors. */
	line:Int,
};

class Model3DTools {
	/** Every value a `model3d(…)` is written with: what it shows and its settings. */
	public static function values(def:Model3DDef):Array<ReferenceableValue> {
		final all:Array<ReferenceableValue> = [];
		switch def.what {
			case A3Model(file, _): all.push(file);
			case A3Thing(_, args, _):
				for (v in args) all.push(v);
			case A3Shape(_, sizes, color):
				for (v in sizes) all.push(v);
				if (color != null) all.push(color);
		}
		for (v in [def.size, def.pixelsPerUnit, def.turn, def.tilt, def.roll, def.pitch, def.look, def.pixels, def.pad, def.center, def.speed])
			if (v != null) all.push(v);
		return all;
	}
}

/** What `#name particles3d { … }` says. The words of a 2D `particles` wherever they have no dimension. */
typedef Particles3DDef = {
	/** Each line's values by its name in lower case, as written (`count`, `maxlife`, `gravity` with three). */
	values:Map<String, Array<ReferenceableValue>>,
	/** `emit: point | sphere(r) | cone(degrees[, r]) | box(x, y, z) | ring(r)`: the shape's name; its numbers are `values["emit"]`. */
	emit:String,
	loop:Bool,
	/** `relative: yes`: the pieces move with what they are on; `no`, they stay where they were born. */
	relative:Bool,
	tiles:Array<TileSource>,
	blendMode:Null<MacroBlendMode>,
	colorStops:Null<Array<ParticleColorStop>>,
	sizeCurve:Null<ParticleCurveRef>,
	velocityCurve:Null<ParticleCurveRef>,
	/** `fog: no`: the pieces are seen through a look's fog. */
	fog:Bool,
	line:Int,
};

/** Which block of a 3D scene a `BLOCK3D` is. */
enum Block3DKind {
	/** `look`: the sun and its shadow, the light from everywhere else, the background, fog (`Look3D`). */
	B3Look;
	/** `camera`: a rig and its numbers (`CameraRig3D`). */
	B3Camera;
	/** `scene`: a look, a camera and things stood at places, for what no sim knows of (`Scene3D`). */
	B3Scene;
}

/** What a `look`, a `camera` or a `scene` says: a programmable's parameters, and lines read under
 *  `@()`, `@else` and `@default` as a `programmable3d`'s are. */
typedef Block3DDef = {
	parameters:ParametersDefinitions,
	paramOrder:Array<String>,
	statements:Array<Statement3D>,
	line:Int,
};

/** What `#name programmable3d(…) { … }` says. The parameters, expressions and conditions are a 2D
 *  programmable's own; the lines are 3D's. */
typedef Programmable3DDef = {
	parameters:ParametersDefinitions,
	paramOrder:Array<String>,
	/** `model: "file"`: the model's file, given to the loader as written. For a shape, the shape as
	 *  written (`box(1, 1, 1)`; `box` when a size is worked out), for messages. */
	model:String,
	/** `model: box(1, 1, 1), color: #C08040`: a shape with no file in place of a model's (`Shapes3D`);
	 *  its sizes and its colour may use the parameters. Null: a file. */
	shape:Null<{kind:String, sizes:Array<ReferenceableValue>, color:Null<ReferenceableValue>}>,
	/** `clips: "file"`: another model file whose animations are played on this one (a rig's clips kept
	 *  in one file for every model of the rig); null, the model's own. */
	clips:Null<String>,
	/** Every other line, in the order written: `@()`, `@else` and `@default` read over them as over the
	 *  children of a 2D element. */
	statements:Array<Statement3D>,
	/** `sounds { step: "fx.step" }`: the sound an animation's event plays, by the event's name. */
	sounds:Map<String, String>,
	/** `sounds(fullWithin: 2, silentPast: 40) { … }`: the sounds are heard from where the thing is, at their full
	 *  volume within `fullWithin` units of the camera and not at all past `silentPast`. Null (no brackets): played
	 *  as a 2D thing's are, wherever the thing is. */
	?heard:Null<{fullWithin:Float, silentPast:Float}>,
	/** `metadata { radius: 0.4 }`: what a game reads of the thing, by key. */
	metadata:Map<String, Metadata3D>,
	line:Int,
};

/** `along: round, pathScale: 0.1, face: yes` after a scene's place: the `animatedPath` the thing goes
 *  along from there (`bh.multianim.Ride3D`), the units of the world one unit of the path is, and
 *  whether the path turns the thing (`yes`: the way it heads, `climb`: its nose up and down too). */
typedef Along3D = {
	path:ReferenceableValue,
	pathScale:Null<ReferenceableValue>,
	face:Null<String>,
};

typedef Statement3D = {
	conditionals:NodeConditionalValues,
	kind:Statement3DKind,
	line:Int,
};

/** A moment in an animation a game hears of: `event step: 0.1, 0.6` (seconds from the clip's start). */
typedef AnimationEvent3D = {
	name:String,
	at:Array<ReferenceableValue>,
};

enum Statement3DKind {
	/** `scale: 0.75`: the model's size, to the game's units. */
	S3Scale(value:ReferenceableValue);
	/** `animation walk: "Walking_A", loop: yes, speed: 1.2 { event step: 0.1, 0.6 }`: a game's name for
	 *  one of the model's clips. */
	S3Animation(name:String, clip:ReferenceableValue, loop:Bool, speed:Null<ReferenceableValue>, events:Array<AnimationEvent3D>);
	/** `play: $anim, blend: 0.15`: the animation playing now, and the seconds one fades into the next. */
	S3Play(animation:ReferenceableValue, blend:Null<ReferenceableValue>);
	/** `part "Helmet", "Cape"`: meshes of the model shown. A block that names any part shows only the
	 *  parts whose lines hold; the skinned body is always shown. */
	S3Part(names:Array<ReferenceableValue>);
	/** `point hand: joint("handslot.r"), 0, 0, 0.1, rotate: 90, 0, 0` or `point top: 0, 0, 1.8`: a place to attach to,
	 *  on a joint (or a named node) of the model or from the thing's origin. `point shadow: ground, 0, 0, 0.02`
	 *  (`ground` true): on the game's ground under that place of the thing, tilted to it (`Programmable3D.worldGround`). */
	S3Point(name:String, joint:Null<ReferenceableValue>, x:Null<ReferenceableValue>, y:Null<ReferenceableValue>, z:Null<ReferenceableValue>,
		rotate:Null<Array<ReferenceableValue>>, ground:Bool);
	/** `attach hand: model("weapons/axe.glb")` or `attach hand: crate(size => 2)`: something of its own put on
	*  one of the block's points while the line holds. */
	S3Attach(point:String, what:Attach3D);
	/** `shader tint(color: $team)`: one of the 3D shaders (`Programmable3D.SHADERS`) on every material. */
	S3Shader(kind:String, args:Map<String, ReferenceableValue>);
	/** `interactive(bounds, "crate", bind => "status")` or `interactive(sphere(0.3), "head"): head`: a shape of
	 *  the thing that takes the pointer while the line holds, found by a ray from the camera
	 *  (`bh.ui.UIInteractives3D`); its id and metadata are a 2D interactive's. */
	S3Interactive(shape:Shape3D, id:ReferenceableValue, debug:Bool,
		metadata:Null<Array<{key:ReferenceableValue, type:SettingValueType, value:ReferenceableValue}>>, at:Place3D);
	/** A line of a `look`, a `camera` or a `scene` that sets something: `fog: #9FC4E0, from: 40, to: 160`,
	 *  `sun: direction(-0.6, -0.3, -0.8), color: #FFE8C0`, `rig: orbit, distance: 6`, `look: dusk`. Each
	 *  argument by its name, with the numbers, the colour or the name it was given; `off` for `none`. A
	 *  later line that holds sets over an earlier one, argument by argument. */
	S3Setting(key:String, args:Map<String, Array<ReferenceableValue>>, off:Bool);
	/** A line of a `scene`: `knight(anim => idle): 0, 0, 0, turn: 30, scale: 1.2`, something stood at a
	 *  place (a `programmable3d` with its parameters, a model by its file, a shape). */
	S3Place(name:Null<String>, what:Attach3D, x:Null<ReferenceableValue>, y:Null<ReferenceableValue>, z:Null<ReferenceableValue>,
		turn:Null<ReferenceableValue>, scale:Null<ReferenceableValue>, along:Null<Along3D>);
	/** `material: color: #C08040, texture: "wood.png", unlit: yes, alpha: 0.6, blend: add, shadows: no`, or
	 *  `material "Blade": …` for the materials of what the model names so: what the model is drawn with,
	 *  in place of its file's. `drawn`: `texture: drawn("ring", 64, 64, color => $team)`, a 2D programmable
	 *  drawn once into a texture. Without the line the file's own stand again. */
	S3Material(target:Null<ReferenceableValue>, args:Map<String, Array<ReferenceableValue>>, drawn:Null<Drawn3D>);
	/** `pin head: healthBar(value => $hp), offset: 0, -12, near: 8`: a 2D programmable kept over a point
	 *  of the thing on the screen (`bh.ui.Pins3D`). */
	S3Pin(point:String, name:String, args:Map<String, ReferenceableValue>, options:Map<String, Array<ReferenceableValue>>);
	/** `particles hand: sparks`: a `particles3d` of the file on a point, while the line holds. */
	S3Particles(point:String, name:ReferenceableValue);
	/** `trail tip: duration: 0.3, width: 0.25, color: #FFE080`: a ribbon behind a point while the line holds. */
	S3Trail(point:String, args:Map<String, Array<ReferenceableValue>>);
	/** `beam hand: tip, width: 2, color: #FF4040`: a line from one point of the thing to another, so many pixels wide;
	 *  `beam hand: tip, width: 12, texture: "fx/ray.png", every: 1.5, scroll: 2`: a picture laid along it. */
	S3Beam(from:String, to:String, args:Map<String, Array<ReferenceableValue>>);
}

/** `drawn("name", width, height, param => value, …)`: a 2D programmable of the file drawn into a texture. */
typedef Drawn3D = {
	name:String,
	width:ReferenceableValue,
	height:ReferenceableValue,
	args:Map<String, ReferenceableValue>,
};

/** The shape of an `interactive` line of a `programmable3d`, in the thing's own units. */
enum Shape3D {
	/** `mesh`: the model itself as it is drawn now, triangle by triangle, in the pose it is in. */
	H3Mesh;
	/** `bounds`: the box round everything of the model shown now. */
	H3Bounds;
	/** `box(x, y, z)`: a box of that size, its middle on the line's place. */
	H3Box(x:ReferenceableValue, y:ReferenceableValue, z:ReferenceableValue);
	/** `sphere(r)`: a sphere of that radius round the line's place. */
	H3Sphere(radius:ReferenceableValue);
}

/** Where a shape of a `programmable3d` is: what comes after the line's `:`. */
enum Place3D {
	/** Nothing written: the thing's origin. */
	P3Origin;
	/** `: head`: on one of the block's points, moving and turning with it. */
	P3Point(name:String);
	/** `: 0, 0, 0.9`: from the thing's origin. */
	P3At(x:ReferenceableValue, y:ReferenceableValue, z:ReferenceableValue);
}

/** What an `attach` line puts on a point. */
enum Attach3D {
	/** `model("file")[, scale: n]`: a model from its own file, as it is. */
	A3Model(file:ReferenceableValue, scale:Null<ReferenceableValue>);
	/** `name(param => value, …)`: another `programmable3d` of the file, with the parameters it is given;
	*  they are set on it again whenever the owner's are. `externalReference` is the import it is in,
	*  `external(alias), name(…)`; null for this file. */
	A3Thing(name:String, args:Map<String, ReferenceableValue>, externalReference:Null<String>);
	/** `box(1, 1, 2)`, `sphere(0.5)`, `cylinder(0.3, 2)`, `capsule(0.3, 1.8)` or `plane(4, 4)`, with
	 *  `color: #C08040`: a shape with no file (`Shapes3D`), its middle on its place. */
	A3Shape(kind:String, sizes:Array<ReferenceableValue>, color:Null<ReferenceableValue>);
}
enum Metadata3D {
	M3Number(value:ReferenceableValue);
	M3String(value:ReferenceableValue);
	M3Color(value:ReferenceableValue);
}

/** An argument of an `ext`: by name (`animation: "idle"`) or by position (`name` null). A list is an `RVArray`; a list
 *  of pairs (`[hat => "crown", weapon => none]`) is the values in `value` and the keys in `keys`. `size: w, h` is the
 *  box the element takes (an `RVArray` of the two), no input of the point. */
@:nullSafety
typedef ExtArg = {
	?name:String,
	value:ReferenceableValue,
	?keys:Array<ReferenceableValue>,
	/** The line it is written on, for errors. */
	line:Int,
};

@:nullSafety
typedef SwitchArm = {
	pattern:Null<ConditionalValues>, // null = default arm
	children:Array<Node>,
}

@:nullSafety
enum NodeConditionalValues {
	Conditional(values:Map<String, ConditionalValues>, anyMode:Bool);
	ConditionalElse(values:Null<Map<String, ConditionalValues>>);
	ConditionalDefault;
	NoConditional;
}

@:nullSafety
enum CustomFilterArgType {
	CFFloat;
	CFColor;
	CFBool;
	/** A whole number: written as a number, taken as an `Int`. */
	CFInt;
	/** A word written bare (`mode: soft`): one of a parameter's `choices`, taken as a `String`. */
	CFWord;
	/** A palette of the file, by its name written bare (`palette: gameboy`): taken as its colours, an `Array<Int>`. */
	CFPalette;
	/** A text, quoted or built (`"heroes/hero"`, `'armour/${$armour}'`): taken as a `String`. An integration point's. */
	CFString;
	/** A list of texts (`["base", $hat]`): taken as an `Array<String>`. An integration point's. */
	CFList;
	/** A list of pairs (`[hand => "sword", hat => none]`): taken as a `Map<String, String>`. An integration point's. */
	CFMap;
}

@:nullSafety
typedef CustomFilterArg = {
	value:ReferenceableValue,
	type:CustomFilterArgType,
	/** The parameter it is given to, when written by name (`crt(curve: 0.2)`); by position when none. */
	?name:String,
};

@:nullSafety
typedef CustomFilterRef = {
	name:String,
	argCount:Int,
	argTypes:Array<CustomFilterArgType>,
	args:Array<CustomFilterArg>,
	pos:String,
};

@:nullSafety
enum FilterType {
	FilterNone;
	FilterGroup(filters:Array<FilterType>);
	FilterOutline(s:ReferenceableValue, color:ReferenceableValue);
	FilterSaturate(v:ReferenceableValue);
	FilterBrightness(v:ReferenceableValue);
	FilterGrayscale(v:ReferenceableValue);
	FilterHue(v:ReferenceableValue);
	FilterGlow(color:ReferenceableValue, alpha:ReferenceableValue, radius:ReferenceableValue, gain:ReferenceableValue, quality:ReferenceableValue, smoothColor:Bool, knockout:Bool);
	FilterBlur(radius:ReferenceableValue, gain:ReferenceableValue, quality:ReferenceableValue, linear:ReferenceableValue);
	FilterDropShadow(distance:ReferenceableValue, angle:ReferenceableValue, color:ReferenceableValue, alpha:ReferenceableValue, radius:ReferenceableValue, gain:ReferenceableValue, quality:ReferenceableValue, smoothColor:Bool);
	FilterPixelOutline(mode:PixelOutlineModeDef, smoothColor:Bool);
	/** `replacePalette([external(alias),] name, from, to)`: the palette of this file, or of the import `alias`. **/
	FilterPaletteReplace(externalReference:Null<String>, paletteName:String, sourceRow:ReferenceableValue, replacementRow:ReferenceableValue);
	FilterColorListReplace(sourceColors:Array<ReferenceableValue>, replacementColors:Array<ReferenceableValue>);
	FilterCustom(name:String, args:Array<CustomFilterArg>);
}

// Used to keep pixelOutline parameters referenceable until build time
@:nullSafety
enum PixelOutlineModeDef {
	POKnockout(color:ReferenceableValue, knockout:ReferenceableValue);
	POInlineColor(color:ReferenceableValue, inlineColor:ReferenceableValue);
}

@:nullSafety
typedef NodeFlowProperties = {
	hAlign:Null<MacroFlowAlign>,
	vAlign:Null<MacroFlowAlign>,
	offsetX:Null<ReferenceableValue>,
	offsetY:Null<ReferenceableValue>,
	isAbsolute:Bool,
}

@:nullSafety
class NodeFlowPropertiesTools {
	public static function create(hAlign:Null<MacroFlowAlign> = null, vAlign:Null<MacroFlowAlign> = null,
			offsetX:Null<ReferenceableValue> = null, offsetY:Null<ReferenceableValue> = null, isAbsolute:Bool = false):NodeFlowProperties {
		return {hAlign: hAlign, vAlign: vAlign, offsetX: offsetX, offsetY: offsetY, isAbsolute: isAbsolute};
	}
}

/** The values written in a text's, a particles block's or a repeat iterator's payload, handed to
 *  `value` (a tile source to `tile`, an array iterator's array name to `name`): what a param-ref
 *  collector reads of them. One walk for the builder's `collectNodeParamRefs` and codegen's
 *  `collectArmParamRefs`, which each read the values with their own collector. */
class NodeValueTools {
	public static function textValues(t:TextDef, value:(ReferenceableValue) -> Void, tile:(TileSource) -> Void):Void {
		value(t.fontName);
		value(t.text);
		value(t.color);
		switch t.textAlignWidth {
			case TAWValue(v): value(v);
			case TAWAuto | TAWGrid:
		}
		final styles = t.styles;
		if (styles != null)
			for (s in styles) {
				if (s.color != null) value(s.color);
				if (s.fontName != null) value(s.fontName);
			}
		final images = t.images;
		if (images != null)
			for (i in images)
				tile(i.tileSource);
		final fonts = t.autoFitFonts;
		if (fonts != null)
			for (f in fonts)
				value(f);
		switch t.autoFitMode {
			case AFBox(w, h):
				value(w);
				value(h);
			default:
		}
	}

	public static function particlesValues(p:ParticlesDef, value:(ReferenceableValue) -> Void, tile:(TileSource) -> Void):Void {
		inline function opt(v:Null<ReferenceableValue>) if (v != null) value(v);
		opt(p.count);
		opt(p.emitDelay);
		opt(p.emitSync);
		opt(p.maxLife);
		opt(p.lifeRandom);
		opt(p.size);
		opt(p.sizeRandom);
		opt(p.speed);
		opt(p.speedRandom);
		opt(p.speedIncrease);
		opt(p.gravity);
		opt(p.gravityAngle);
		opt(p.fadeIn);
		opt(p.fadeOut);
		opt(p.fadePower);
		opt(p.rotationInitial);
		opt(p.rotationSpeed);
		opt(p.rotationSpeedRandom);
		opt(p.forwardAngle);
		opt(p.boundsMinX);
		opt(p.boundsMaxX);
		opt(p.boundsMinY);
		opt(p.boundsMaxY);
		opt(p.animationRepeat);
		if (p.tiles != null)
			for (t in p.tiles)
				tile(t);
		switch p.emit {
			case Point(d, dr):
				value(d);
				value(dr);
			case Cone(d, dr, a, ar):
				value(d);
				value(dr);
				value(a);
				value(ar);
			case Box(w, h, a, ar, _):
				value(w);
				value(h);
				value(a);
				value(ar);
			case Circle(r, rr, a, ar):
				value(r);
				value(rr);
				value(a);
				value(ar);
			case ManimPath(_) | ManimPathTangent(_):
		}
		final stops = p.colorStops;
		if (stops != null)
			for (s in stops) {
				value(s.rate);
				value(s.color);
			}
		final fields = p.forceFields;
		if (fields != null)
			for (f in fields)
				switch f {
					case FFAttractor(x, y, s, r) | FFRepulsor(x, y, s, r) | FFVortex(x, y, s, r):
						value(x);
						value(y);
						value(s);
						value(r);
					case FFWind(vx, vy):
						value(vx);
						value(vy);
					case FFTurbulence(s, sc, sp):
						value(s);
						value(sc);
						value(sp);
					case FFPathGuide(_, a, f, r):
						value(a);
						value(f);
						value(r);
				}
		switch p.boundsMode {
			case BMBounce(damping): value(damping);
			default:
		}
		final lines = p.boundsLines;
		if (lines != null)
			for (l in lines) {
				value(l.x1);
				value(l.y1);
				value(l.x2);
				value(l.y2);
			}
		final subs = p.subEmitters;
		if (subs != null)
			for (s in subs) {
				switch s.trigger {
					case SETOnInterval(interval): value(interval);
					case SETOnBirth | SETOnDeath | SETOnCollision:
				}
				value(s.probability);
				opt(s.inheritVelocity);
				opt(s.offsetX);
				opt(s.offsetY);
				opt(s.burstCount);
			}
		final states = p.animStates;
		if (states != null)
			for (s in states)
				value(s.atRate);
		final shutdown = p.shutdown;
		if (shutdown != null)
			opt(shutdown.duration);
	}

	public static function repeatValues(r:RepeatType, value:(ReferenceableValue) -> Void, name:(String) -> Void):Void {
		switch r {
			case StepIterator(dx, dy, count):
				value(count);
				if (dx != null) value(dx);
				if (dy != null) value(dy);
			case RangeIterator(start, end, step):
				value(start);
				value(end);
				value(step);
			case ArrayIterator(_, arrayName):
				name(arrayName);
			case StateAnimIterator(_, _, animationName, selector):
				value(animationName);
				if (selector != null)
					for (_ => v in selector)
						value(v);
			case LayoutIterator(_) | TilesIterator(_, _, _, _):
		}
	}
}

@:nullSafety
typedef Node = {
	parent:Null<Node>,
	pos:Coordinates,
	gridCoordinateSystem:Null<GridCoordinateSystem>,
	hexCoordinateSystem:Null<HexCoordinateSystem>,
	namedCoordinateSystems:Null<Map<String, CoordinateSystemDef>>,
	/** Its scale: both axes, or the x axis when `scaleY` is set (`scale: sx, sy`). A flip of anything
	 *  but a bitmap is made part of it when the node is read (`flipX:` the x scale negated). **/
	scale: Null<ReferenceableValue>,
	/** `scale: sx, sy` (`@scale(sx, sy)`): the y scale; null, `scale` for both. **/
	?scaleY: Null<ReferenceableValue>,
	/** `flipX: yes` / `@flipX` on a bitmap: its picture mirrored left to right where it is drawn
	 *  (within its frame for a picture drawn in its frame, `origin: frame`). Absent on every other
	 *  node: there a flip is a negative scale about its origin (`scale`, `scaleY`). **/
	?flipX: Bool,
	/** `flipY: yes` / `@flipY` on a bitmap: as `flipX`, top to bottom. **/
	?flipY: Bool,
	rotation: Null<ReferenceableValue>,
	alpha: Null<ReferenceableValue>,
	tint: Null<ReferenceableValue>,
	layer:Null<Int>,
	filter: Null<FilterType>,
	blendMode: Null<MacroBlendMode>,
	/** `smooth: yes | no`: its pictures sampled Linear or Nearest, the elements inside it too unless
	 *  they say otherwise; null: as its parent says, else as its atlas page or the scene says. */
	?smooth: Null<Bool>,
	updatableName:UpdatableNameType,
	type:NodeType,
	children:Array<Node>,
	conditionals: NodeConditionalValues,
	uniqueNodeName:String,
	settings:Null<Map<String, ParsedSettingValue>>,
	transitions:Null<Map<String, TransitionType>>,
	flowProperties:Null<NodeFlowProperties>,
	/** Cache for IncrementalUpdateContext.getRelevantParamRefsForNode. Lazily populated
	 *  on first lookup. Param refs are derived from the node's conditional + the @() / @else chain
	 *  among preceding siblings, both fixed post-parse, so the cache is valid for the lifetime of
	 *  the parsed tree (a re-parse on hot reload produces a fresh tree with a fresh empty cache).
	 *  Shared across every IncrementalUpdateContext that visits this Node — only safe because the
	 *  result depends solely on the parsed tree, not on context state. See the call site for the
	 *  invariant that must hold if this function is ever made context-aware. */
	cachedRelevantParamRefs:Null<Array<String>>,
	/** A root block written `#name export kind…`: true; absent on every other node. Read by
	 *  tools (`MultiAnimResultTools.exportedNames`); an import reaches every block alike. */
	?exported:Bool,
	/** A root block's `///` doc comment, the lines directly above it joined with "\n"; absent
	 *  when it has none (and on every node that is not a root block). */
	?doc:String,
	/** `hide => [a, b]` on a `stateanim(file, …)`, a `staticRef` or a `dynamicRef`: the layers of
	 *  its `.anim` (a ref's: of every stateanim it draws) not drawn; absent on every other node. */
	?hiddenLayers:HiddenLayers,
	#if MULTIANIM_DEV
	parserPos:String
	#end
}

@:nullSafety
typedef MultiAnimResult = {
	var nodes: Map<String, Node>;
	/** The parse of each imported file by its alias: filled by the loader; empty in a parse with none. */
	var imports:Map<String, Dynamic>;
	var customFilterRefs:Array<CustomFilterRef>;
	/** Alias to path of every `import "file" as "alias"`, with or without a loader (`ManimNeedsTools.needsOf`). */
	var importPaths:Map<String, String>;
	/** The names of the root blocks marked `export` (`#knight export programmable(…)`), in the
	 *  order written; empty when the file marks none. Read it with `MultiAnimResultTools.exportedNames`. */
	var exports:Array<String>;
}

/** A parse's exports and `///` doc comments, read with no builder and no loader (a pack reader,
 *  the studio, a CLI, the LSP). The builder has the same as `exportedNames()` and `docOf()`. */
@:nullSafety
class MultiAnimResultTools {
	/** The names of the root blocks the file marks `export`, in the order written; empty when it
	 *  marks none. Only a list: an `import` reaches every block of a file, exported or not. */
	public static function exportedNames(result:MultiAnimResult):Array<String> {
		return result.exports.copy();
	}

	/** A `///` doc comment: the root block `block`'s, or (with `param`) the doc of that
	 *  programmable's parameter, or (with `choice` too) of that choice of the enum parameter.
	 *  Several `///` lines are joined with "\n". Null when it has none, or there is no such
	 *  block, parameter or choice. */
	public static function docOf(result:MultiAnimResult, block:String, ?param:String, ?choice:String):Null<String> {
		final node = result.nodes.get(block);
		if (node == null) return null;
		if (param == null) return node.doc;
		final def:Null<Definition> = switch node.type {
			case PROGRAMMABLE(_, defs, _): defs.get(param);
			default: null;
		};
		if (def == null) return null;
		if (choice == null) return def.doc;
		final choiceDocs = def.choiceDocs;
		return choiceDocs == null ? null : choiceDocs.get(choice);
	}

	/** The `///` doc comment of a sound of the `sounds` block `block` (its first variant that has
	 *  one) or of a track of the `music` block `block`; null when it has none, or there is no such
	 *  block or entry. */
	public static function soundDocOf(result:MultiAnimResult, block:String, name:String):Null<String> {
		final node = result.nodes.get(block);
		if (node == null) return null;
		switch node.type {
			case SOUNDS(def):
				for (s in def.sounds)
					if (s.name == name && s.doc != null) return s.doc;
			case MUSIC(def):
				for (t in def.tracks)
					if (t.name == name) return t.doc;
			default:
		}
		return null;
	}
}

#if (!macro && !noheaps)
@:nullSafety
class MultiAnimParser {
	public static final defaultLayoutNodeName = "#defaultLayout";
	public static final defaultPathNodeName = "#defaultPaths";
	public static final defaultCurveNodeName = "#defaultCurves";

	public static function parseFile(input:byte.ByteData, sourceName:String, resourceLoader:bh.base.ResourceLoader):MultiAnimResult {
		final content = input.readString(0, input.length);
		return MacroManimParser.parseFile(content, sourceName, resourceLoader);
	}

	public static function parseFileNoImports(input:byte.ByteData, sourceName:String):MultiAnimResult {
		final content = input.readString(0, input.length);
		return MacroManimParser.parseFile(content, sourceName, null);
	}

	// Static utility methods used by MultiAnimBuilder
	public static function tryStringToBool(val:String) {
		if (val == null) return null;
		return switch val.toLowerCase() {
			case "true"|"yes"|"1": true;
			case "false"|"no"|"0": false;
			default: null;
		}
	}

	public static function dynamicToInt(dynValue:Dynamic, err:String->Dynamic):Int {
		if (Std.isOfType(dynValue, Int)) {
			return dynValue;
		}
		else if (Std.isOfType(dynValue, String)) {
			switch (tryStringToBool(dynValue)) {
				case true: return 1;
				case false: return 0;
				case null:
			}
			final i = Std.parseInt(dynValue);
			if (i != null) return i;
			err('expected integer-ish in dynamicToInt, got parseInt error for $dynValue');
		}
		else if (Std.isOfType(dynValue, Bool)) {
			if (dynValue == true) return 1;
			else return 0;
		}
		else if (Std.isOfType(dynValue, ResolvedIndexParameters)) {
			final v:ResolvedIndexParameters = cast dynValue;
			return switch v {
				case Value(i): i;
				default: err('expected integer-ish in dynamicToInt as ParameterValue, got $dynValue');
			}
		}

		return err('expected integer-ish in dynamicToInt, got $dynValue');
	}

	public static function getGridCoordinateSystem(node:Node):Null<GridCoordinateSystem> {
		var current:Null<Node> = node;
		while (current != null) {
			if (current.gridCoordinateSystem != null) return current.gridCoordinateSystem;
			current = current.parent;
		}
		return null;
	}

	public static function getHexCoordinateSystem(node:Node):Null<HexCoordinateSystem> {
		var current:Null<Node> = node;
		while (current != null) {
			if (current.hexCoordinateSystem != null) return current.hexCoordinateSystem;
			current = current.parent;
		}
		return null;
	}

	public static function getNamedCoordinateSystem(name:String, node:Node):Null<CoordinateSystemDef> {
		var current:Null<Node> = node;
		while (current != null) {
			if (current.namedCoordinateSystems != null) {
				final cs = current.namedCoordinateSystems.get(name);
				if (cs != null) return cs;
			}
			current = current.parent;
		}
		return null;
	}

	public static function dynamicValueToIndex(name:String, type:DefinitionType, value:Dynamic, err:String->Dynamic):ResolvedIndexParameters {
		final s:String = Std.isOfType(value, String) ? cast value : Std.string(value);
		return switch (type) {
			case PPTEnum(values):
				if (!values.contains(s)) throw err('enum "$name" does not contain value "$s"');
				Index(values.indexOf(s), s);
			case PPTRange(from, to):
				final n = Std.parseInt(s);
				if (n == null) throw err('expected integer for range default');
				// within its bounds, at a build and in setParameter (DEC-4)
				if (n < from || n > to) throw err('"$name" is $n, outside its range $from..$to');
				Value(n);
			case PPTInt | PPTUnsignedInt:
				final n = Std.parseInt(s);
				if (n == null) throw err('expected integer for default');
				if (type == PPTUnsignedInt && n < 0) throw err('"$name" is $n: a uint is not below 0');
				Value(n);
			case PPTFloat:
				// a number goes as it is, not by its text: the text read again is not every digit of it,
				// and what "inf" reads as depends on the platform. NaN and the infinities are no number
				final f:Float = Std.isOfType(value, Float) || Std.isOfType(value, Int) ? (cast value : Float) : Std.parseFloat(s);
				if (!Math.isFinite(f)) throw err('"$name" is $s: not a number');
				ValueF(f);
			case PPTBool:
				switch (s.toLowerCase()) {
					case "true" | "yes" | "1": Value(1);
					case "false" | "no" | "0": Value(0);
					default: throw err('invalid bool default: $s');
				}
			case PPTString: StringValue(s);
			case PPTColor:
				final c = tryStringToColor(s);
				if (c != null) Value(c) else { final p = Std.parseInt(s); if (p == null) throw err('invalid color: $s'); Value(p); }
			case PPTHexDirection | PPTGridDirection:
				final n = Std.parseInt(s);
				if (n == null) throw err('expected integer for default');
				Value(n);
			case PPTFlags(bits):
				final n = Std.parseInt(s);
				if (n == null) throw err('expected integer for default');
				Flag(n);
			case PPTArray:
				if (Std.isOfType(value, Array))
					ArrayString(cast value)
				else
					throw err('array default not supported in this context');
			case PPTTile:
				// A tile another programmable holds, given on as it is (a ref's argument, a forward)
				if (Std.isOfType(value, ResolvedIndexParameters))
					(value : ResolvedIndexParameters);
				else
				#if !macro
				if (Std.isOfType(value, h2d.Tile))
					TileSourceValue(TSTile(value));
				else
					TileSourceValue(TSFile(RVString(s)));
				#else
				TileSourceValue(TSFile(RVString(s)));
				#end
		}
	}

	public static function tryStringToColor(s:String):Null<Int> {
		return MacroManimParser.tryStringToColor(s);
	}
}
#end

// Dead code below removed — parsing is now handled by MacroManimParser
