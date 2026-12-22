package bh.multianim;

import bh.multianim.MultiAnimParser;

/**
	The values a parameter takes from code (DEC-4): one contract for the builder (`setParameter`
	on a `BuilderResult`, the parameters a build is given) and for codegen (an `@:manim` instance's
	`setParameter`, typed setters and constructor):

	- an enum: one of its values by name, or its index, checked. A number or a bool whose text is one
	  of the values is that value (`2` of `[1, 2, 4]` is `2`, `true` of `[true, false]` is `true`);
	  typed setters and constructors take the index alone;
	- a number: an Int, a Float (truncated for a whole number) or a String of one; a `range` within
	  its bounds, a `uint` not below 0;
	- a bool: a Bool, 0 or 1, or the words `true`/`yes`/`1`/`false`/`no`/`0`;
	- a string: any value, made text (`Std.string`).

	Anything else is refused with a `BuilderError` coded `invalid_param_value`, nothing changed.
**/
@:nullSafety
class ParamValues {
	public static function refused(name:String, value:Dynamic, why:String):BuilderError {
		final shown = Std.isOfType(value, String) ? '"' + Std.string(value) + '"' : Std.string(value);
		return BuilderError.of('parameter "' + name + '" does not take ' + shown + ': ' + why, "invalid_param_value");
	}

	public static function enumIndex(name:String, value:Dynamic, values:Array<String>):Int {
		final index = findEnumIndex(value, values);
		if (index >= 0) return index;
		if (Std.isOfType(value, String))
			throw refused(name, value, 'the enum has no value "$value" (' + values.join(", ") + ')');
		if (Std.isOfType(value, Int))
			return checkEnumIndex(name, cast value, values);
		throw refused(name, value, "an enum takes one of its values, by name or index (" + values.join(", ") + ")");
	}

	/** The index `value` stands for, or -1 when an enum of `values` does not take it. */
	public static function findEnumIndex(value:Dynamic, values:Array<String>):Int {
		if (Std.isOfType(value, String)) return values.indexOf(cast value);
		if (Std.isOfType(value, Int)) {
			final n:Int = cast value;
			// Text is made only for a choice that starts as a number does: an index of an enum of
			// words, which widgets may set on every move, allocates nothing.
			for (i in 0...values.length) {
				final first = StringTools.fastCodeAt(values[i], 0);
				if ((first == "-".code || (first >= "0".code && first <= "9".code)) && values[i] == Std.string(n))
					return i;
			}
			return n >= 0 && n < values.length ? n : -1;
		}
		return Std.isOfType(value, Float) || Std.isOfType(value, Bool) ? values.indexOf(Std.string(value)) : -1;
	}

	public static function checkEnumIndex(name:String, index:Int, values:Array<String>):Int {
		if (index < 0 || index >= values.length)
			throw refused(name, index, 'the enum has ' + values.length + ' values (' + values.join(", ") + ')');
		return index;
	}

	#if (!macro && !noheaps)
	public static function toColor(name:String, value:Dynamic):Int {
		if (Std.isOfType(value, Int)) return cast value;
		if (Std.isOfType(value, String)) {
			final text:String = cast value;
			final color = MultiAnimParser.tryStringToColor(text) ?? Std.parseInt(text);
			if (color != null) return color;
		} else if (Std.isOfType(value, Float)) {
			// A JSON number may carry an unsigned 32-bit colour.
			final f:Float = cast value;
			if (f >= -2147483648.0 && f < 4294967296.0)
				return f >= 2147483648.0 ? Std.int(f - 4294967296.0) : Std.int(f);
		}
		throw refused(name, value, "not a colour (a number, a name or #RRGGBB)");
	}

	/** Builder storage for the same conversions emitted by the typed factory.
	 *  Matching numeric inputs never make a round trip through text. */
	public static function resolve(name:String, type:DefinitionType, value:Dynamic):ResolvedIndexParameters {
		return switch type {
			case PPTEnum(values):
				final i = enumIndex(name, value, values);
				Index(i, values[i]);
			case PPTRange(from, to): Value(checkRange(name, toInt(name, value), from, to));
			case PPTUnsignedInt: Value(checkUnsigned(name, toInt(name, value)));
			case PPTInt | PPTHexDirection | PPTGridDirection: Value(toInt(name, value));
			case PPTFlags(_): Flag(toInt(name, value));
			case PPTFloat: ValueF(toFloat(name, value));
			case PPTBool: Value(toBool(name, value) ? 1 : 0);
			case PPTString: StringValue(toText(value));
			case PPTColor: Value(toColor(name, value));
			case PPTArray:
				if (!Std.isOfType(value, Array)) throw refused(name, value, "PPTArray parameter requires Array");
				ArrayString(cast value);
			case PPTTile:
				if (Std.isOfType(value, ResolvedIndexParameters) && (cast value:ResolvedIndexParameters).match(TileSourceValue(_)))
					cast value;
				else if (Std.isOfType(value, h2d.Tile))
					TileSourceValue(TSTile(cast value));
				else if (Std.isOfType(value, String))
					TileSourceValue(TSFile(RVString(cast value)));
				else
					throw refused(name, value, "a tile parameter takes an h2d.Tile or a file name");
		}
	}
	#end

	public static function toBool(name:String, value:Dynamic):Bool {
		if (Std.isOfType(value, Bool))
			return (cast value : Bool);
		if (Std.isOfType(value, Int) || Std.isOfType(value, Float)) {
			final f:Float = cast value;
			if (f == 0) return false;
			if (f == 1) return true;
		} else if (Std.isOfType(value, String)) {
			switch ((cast value : String).toLowerCase()) {
				case "true" | "yes" | "1": return true;
				case "false" | "no" | "0": return false;
				default:
			}
		}
		throw refused(name, value, "a bool takes true or false, 0 or 1");
	}

	public static function toInt(name:String, value:Dynamic):Int {
		if (Std.isOfType(value, Int))
			return (cast value : Int);
		if (Std.isOfType(value, Float)) {
			// NaN and the infinities are no whole number (Std.int of one depends on the platform)
			final f:Float = cast value;
			if (Math.isFinite(f))
				return Std.int(f);
		} else if (Std.isOfType(value, String)) {
			final p:Null<Int> = Std.parseInt((cast value : String));
			if (p != null) return p;
		}
		throw refused(name, value, "not a whole number for this parameter type");
	}

	public static function toFloat(name:String, value:Dynamic):Float {
		if (Std.isOfType(value, Int))
			return (cast value : Int);
		// NaN and the infinities are no number, given as one or as text (what "inf" reads as depends on
		// the platform)
		if (Std.isOfType(value, Float)) {
			final f:Float = cast value;
			if (Math.isFinite(f)) return f;
		} else if (Std.isOfType(value, String)) {
			final f = Std.parseFloat((cast value : String));
			if (Math.isFinite(f)) return f;
		}
		throw refused(name, value, "not a number");
	}

	public static function toText(value:Dynamic):String {
		return Std.isOfType(value, String) ? (cast value : String) : Std.string(value);
	}

	/** `n` when it is within `from..to` (both ends included), else refused. */
	public static function checkRange(name:String, n:Int, from:Int, to:Int):Int {
		if (n < from || n > to)
			throw refused(name, n, "outside its range " + from + ".." + to);
		return n;
	}

	/** `n` when it is not below 0, else refused. */
	public static function checkUnsigned(name:String, n:Int):Int {
		if (n < 0)
			throw refused(name, n, "a uint is not below 0");
		return n;
	}

	/** Whether a whole number fits a parameter of this type (a range's bounds, a uint's 0). */
	public static function wholeNumberFits(type:MultiAnimParser.DefinitionType, n:Int):Bool {
		return switch type {
			case PPTRange(from, to): n >= from && n <= to;
			case PPTUnsignedInt: n >= 0;
			default: true;
		};
	}
}
