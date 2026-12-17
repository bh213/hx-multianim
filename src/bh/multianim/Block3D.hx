package bh.multianim;

import bh.multianim.MultiAnimParser;

/**
	What a `look`, a `camera` and a `scene` share: a programmable's parameters, and lines read again
	whenever one is set (`setParameter`), each line under `@()`, `@else` and `@default` as a
	`programmable3d`'s are.
**/
@:access(bh.multianim.MultiAnimBuilder)
class Block3D implements Live3D.Reloadable3D {
	/** The block's name in its file. */
	public final blockName:String;

	var builder:MultiAnimBuilder;
	var node:Node;
	var def:Block3DDef;
	/** `look`, `camera` or `scene`, for messages. */
	final word:String;
	final inputs:Map<String, Dynamic> = [];
	final rebuildListeners:Array<Void -> Void> = [];

	function new(builder:MultiAnimBuilder, word:String, name:String, node:Node, def:Block3DDef, ?parameters:Map<String, Dynamic>) {
		this.builder = builder;
		this.word = word;
		this.blockName = name;
		this.node = node;
		this.def = def;
		if (parameters != null)
			for (key => value in parameters) {
				checkKnown(def.parameters, key, word + ' #' + name);
				inputs.set(key, givenValue(def.parameters, key, value));
			}
	}

	/** Sets one parameter and reads the block again with it. An enum takes one of its values by name
	 *  or by its index, a number a number or its text, a colour a number or its name, as a 2D
	 *  programmable's does. The value it has already changes nothing: the block is not read again. */
	public function setParameter(name:String, value:Dynamic):Void {
		checkKnown(def.parameters, name, word + ' #' + blockName);
		final given = givenValue(def.parameters, name, value);
		final before = inputs.get(name);
		final had = inputs.exists(name);
		if (had && sameValue(before, given))
			return;
		inputs.set(name, given);
		try {
			apply();
		} catch (e:Dynamic) {
			// a refused value is not kept (the next set would report it again), and what the block made
			// of the value before stands again
			if (had) inputs.set(name, before) else inputs.remove(name);
			try apply() catch (again:Dynamic) {}
			throw e;
		}
	}

	/** Sets several parameters and reads the block once (not at all when each has that value already). */
	public function setParameters(values:Map<String, Dynamic>):Void {
		for (key in values.keys())
			checkKnown(def.parameters, key, word + ' #' + blockName);
		final given = [for (key => value in values) key => givenValue(def.parameters, key, value)];
		var changed = false;
		for (key => value in given)
			if (!inputs.exists(key) || !sameValue(inputs.get(key), value))
				changed = true;
		if (!changed)
			return;
		final before = inputs.copy();
		for (key => value in given)
			inputs.set(key, value);
		try {
			apply();
		} catch (e:Dynamic) {
			inputs.clear();
			for (key => value in before)
				inputs.set(key, value);
			try apply() catch (again:Dynamic) {}
			throw e;
		}
	}

	/** The value a parameter was given (null: never given, so its default). */
	public function getParameter(name:String):Dynamic {
		return inputs.get(name);
	}

	/** True when the block declares a parameter of this name. */
	public function hasParameter(name:String):Bool {
		return def.parameters.exists(name);
	}

	/** The number a parameter has now: what it was given, or its default. For a float, an int or a
	 *  range: what a tween starts from. */
	public function parameterNumber(name:String):Float {
		return numberOf(def.parameters, inputs, name, word + ' #' + blockName);
	}

	/**
		A value as `setParameter` keeps it, as a 2D programmable's does (`ParamValues`): an enum's
		value given by its index is its name, checked; a whole number is one (a Float cut to it, a text
		read), within a `range`'s bounds and not under 0 for a `uint`; a float a Float; a bool a Bool;
		a colour a number (a name or `#RRGGBB` read). What cannot be one is refused, nothing changed.
		A value that is no number, text or bool (worked out already) is as given.
	**/
	public static function givenValue(parameters:ParametersDefinitions, name:String, value:Dynamic):Dynamic {
		final d = parameters.get(name);
		if (d == null || value == null)
			return value;
		final text = Std.isOfType(value, String);
		if (!text && !Std.isOfType(value, Float) && !Std.isOfType(value, Bool))
			return value;
		switch d.type {
			case PPTEnum(values) if (!text && Std.isOfType(value, Int)):
				final i:Int = value;
				if (i < 0 || i >= values.length)
					throw BuilderError.of('setParameter("$name", $i) rejected: the enum has ' + values.length + ' values (' + values.join(", ") + ')',
						"invalid_param_value");
				return values[i];
			case PPTInt:
				return ParamValues.toInt(name, value);
			case PPTUnsignedInt:
				return ParamValues.checkUnsigned(name, ParamValues.toInt(name, value));
			case PPTRange(from, to):
				return ParamValues.checkRange(name, ParamValues.toInt(name, value), from, to);
			case PPTFloat:
				return ParamValues.toFloat(name, value);
			case PPTBool:
				return ParamValues.toBool(name, value);
			case PPTColor:
				if (text) {
					final said:String = value;
					final named = MultiAnimParser.tryStringToColor(said);
					if (named != null)
						return named;
					final read = Std.parseInt(said);
					if (read != null)
						return read;
				} else if (Std.isOfType(value, Int)) {
					return value;
				} else if (Std.isOfType(value, Float)) {
					// a colour with its alpha, read as a number past an Int's reach (0xFFFF0000 out of a JSON file)
					final f:Float = value;
					if (Math.isFinite(f) && f >= -2147483648.0 && f < 4294967296.0)
						return f >= 2147483648.0 ? Std.int(f - 4294967296.0) : Std.int(f);
				}
				throw ParamValues.refused(name, value, "not a colour (a number, a name or #RRGGBB)");
			default:
				return value;
		}
	}

	/** A number on its way to another (a tween's) as a parameter can hold it: a whole-number parameter
	 *  takes the nearest whole number, a `uint` none under 0 and a range none past its ends, so an
	 *  easing that goes past its end and back (`EaseInBack`, `EaseOutElastic`) is refused nothing and
	 *  ends on its target. */
	public static function numberFor(parameters:ParametersDefinitions, name:String, value:Float):Dynamic {
		final d = parameters.get(name);
		if (d == null || !Math.isFinite(value))
			return value;
		switch d.type {
			case PPTInt:
				return Math.round(value);
			case PPTUnsignedInt:
				final n = Math.round(value);
				return n < 0 ? 0 : n;
			case PPTRange(from, to):
				final n = Math.round(value);
				return n < from ? from : n > to ? to : n;
			default:
				return value;
		}
	}

	/** Refuses a parameter a tween cannot move: one the block has not, and one that is no number (an
	 *  enum, a bool, a text, and a colour, whose number half way to another is no colour between the two). */
	public static function checkNumber(parameters:ParametersDefinitions, name:String, of:String):Void {
		checkKnown(parameters, name, of);
		final d = parameters.get(name);
		if (d == null)
			return;
		switch d.type {
			case PPTInt | PPTUnsignedInt | PPTRange(_, _) | PPTFloat:
			default:
				throw BuilderError.of(of + ': parameter "' + name + '" is no number: a tween moves an int, a uint, a range or a float', "invalid_param_value");
		}
	}

	/** Refuses a parameter the block does not declare, by the block's own name. */
	public static function checkKnown(parameters:ParametersDefinitions, name:String, of:String):Void {
		if (parameters.exists(name))
			return;
		final names = [for (k in parameters.keys()) k];
		names.sort(Reflect.compare);
		throw BuilderError.of(of + ' has no parameter "' + name + '" (' + (names.length == 0 ? "it takes none" : names.join(", ")) + ')', "unknown_param");
	}

	/** Two values a parameter was given are one: both numbers, both texts or both bools, and equal. */
	public static function sameValue(a:Dynamic, b:Dynamic):Bool {
		if (a == null || b == null)
			return false;
		if (Std.isOfType(a, String))
			return Std.isOfType(b, String) && (a : String) == (b : String);
		if (Std.isOfType(a, Bool))
			return Std.isOfType(b, Bool) && (a : Bool) == (b : Bool);
		if (Std.isOfType(a, Float))
			return Std.isOfType(b, Float) && !Std.isOfType(b, Bool) && (a : Float) == (b : Float);
		return false;
	}

	/** The number of a parameter: what `inputs` has for it, or its default. */
	public static function numberOf(parameters:ParametersDefinitions, inputs:Map<String, Dynamic>, name:String, of:String):Float {
		final d = parameters.get(name);
		if (d == null)
			throw BuilderError.of('$of has no parameter "$name"', "unknown_param");
		final given:Dynamic = inputs.get(name);
		if (given != null) {
			final f = Std.isOfType(given, Float) ? (given : Float) : Std.parseFloat(Std.string(given));
			if (!Math.isNaN(f))
				return f;
		}
		return switch d.defaultValue {
			case Value(v): v;
			case ValueF(v): v;
			default: throw BuilderError.of('$of: parameter "$name" is not a number with a value', "invalid_param_value");
		}
	}

	/** Told after the block is read again (a parameter set, whatever it changed). */
	public function addRebuildListener(fn:Void -> Void):Void {
		rebuildListeners.push(fn);
	}

	public function removeRebuildListener(fn:Void -> Void):Void {
		rebuildListeners.remove(fn);
	}

	// ---- a hot reload ----

	public function reloadSource():String {
		return builder.sourceName;
	}

	public function reloadLabel():String {
		return word + ":" + blockName;
	}

	public function reloadRank():Int {
		return Live3D.LOOK;
	}

	public function reloadStale():Bool {
		return false;
	}

	/** The block of this name in another builder of its file. */
	function blockIn(next:MultiAnimBuilder):{node:Node, def:Block3DDef} {
		return next.getBlock3DDef(blockName, B3Look, word);
	}

	/** What the block made of its file is dropped, for the lines to make it again (a scene's things). */
	function forget():Void {}

	/**
		Reads the block again from its file as `next` has it (a hot reload; `Live3D` does it for
		every block in use): the block of the same name, with the parameters it was given (one the
		block no longer has is left out). False, and nothing done, when it is read from `next`
		already. When the file has no such block now, or the block cannot be read, it is put back as
		it was and the error is thrown.
	**/
	public function reloadFrom(next:MultiAnimBuilder):Bool {
		if (next == builder)
			return false;
		final found = blockIn(next);
		final wasBuilder = builder, wasNode = node, wasDef = def, wasInputs = inputs.copy();
		forget();
		builder = next;
		node = found.node;
		def = found.def;
		for (key in [for (k in inputs.keys()) k])
			if (!def.parameters.exists(key))
				inputs.remove(key);
		try {
			apply();
		} catch (e:Dynamic) {
			forget();
			builder = wasBuilder;
			node = wasNode;
			def = wasDef;
			inputs.clear();
			for (key => value in wasInputs)
				inputs.set(key, value);
			apply();
			throw e;
		}
		return true;
	}

	function fail(line:Int, message:String):BuilderError {
		return builder.builderErrorAt(node, word + ' #' + blockName + ', line ' + line + ': ' + message);
	}

	/** Reads the block with the parameters as they are now. */
	function apply():Void {
		builder.pushBuilderState();
		try {
			builder.currentNode = node;
			builder.builderParams = {callback: builder.defaultCallback};
			builder.updateIndexedParamsFromDynamicMap(node, inputs, def.parameters);
			read(heldOf(builder, def.statements));
		} catch (e:Dynamic) {
			builder.popBuilderState();
			throw e;
		}
		builder.popBuilderState();
		if (rebuildListeners.length > 0)
			for (fn in rebuildListeners.copy())
				fn();
	}

	/** The lines that hold now, in the order written; the builder knows the parameters. */
	function read(lines:Array<Statement3D>):Void {}

	inline function number(v:ReferenceableValue):Float {
		return builder.resolveAsNumber(v);
	}

	static function vector(color:Int, power:Float = 1.0):h3d.Vector {
		return new h3d.Vector(((color >> 16) & 0xFF) / 255 * power, ((color >> 8) & 0xFF) / 255 * power, (color & 0xFF) / 255 * power);
	}

	/** The lines of a 3D block whose conditions hold now, `@else` and `@default` read as over a 2D element's children. */
	public static function heldOf(builder:MultiAnimBuilder, statements:Array<Statement3D>):Array<Statement3D> {
		final result:Array<Statement3D> = [];
		var previous = false;
		var any = false;
		for (line in statements) {
			switch line.conditionals {
				case Conditional(conditions, anyMode):
					final matched = builder.matchConditions(conditions, anyMode, builder.indexedParams);
					previous = matched;
					if (matched) {
						any = true;
						result.push(line);
					}
				case ConditionalElse(extra):
					if (previous) {
						// the arm before it held: this one does not
					} else if (extra == null) {
						previous = true;
						any = true;
						result.push(line);
					} else {
						final matched = builder.matchConditions(extra, false, builder.indexedParams);
						previous = matched;
						if (matched) {
							any = true;
							result.push(line);
						}
					}
				case ConditionalDefault:
					if (!any)
						result.push(line);
					any = false;
				case NoConditional:
					previous = false;
					any = false;
					result.push(line);
			}
		}
		return result;
	}
}
