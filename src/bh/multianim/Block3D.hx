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
			for (key => value in parameters)
				inputs.set(key, value);
	}

	/** Sets one parameter and reads the block again with it. An enum takes one of its values by name
	 *  or by its index, as a 2D programmable's does. */
	public function setParameter(name:String, value:Dynamic):Void {
		final given = givenValue(def.parameters, name, value);
		final before = inputs.get(name);
		final had = inputs.exists(name);
		inputs.set(name, given);
		try {
			apply();
		} catch (e:Dynamic) {
			// a refused value is not kept: the next set would report it again
			if (had) inputs.set(name, before) else inputs.remove(name);
			throw e;
		}
	}

	/** Sets several parameters and reads the block once. */
	public function setParameters(values:Map<String, Dynamic>):Void {
		final given = [for (key => value in values) key => givenValue(def.parameters, key, value)];
		final before = inputs.copy();
		for (key => value in given)
			inputs.set(key, value);
		try {
			apply();
		} catch (e:Dynamic) {
			inputs.clear();
			for (key => value in before)
				inputs.set(key, value);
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
		A value as `setParameter` keeps it: an enum's value given by its index is its name, checked,
		as a 2D programmable's `setParameter` takes one (`acceptsParameterValue` says yes to both).
		Any other value is as given.
	**/
	public static function givenValue(parameters:ParametersDefinitions, name:String, value:Dynamic):Dynamic {
		final d = parameters.get(name);
		if (d == null || Std.isOfType(value, String))
			return value;
		switch d.type {
			case PPTEnum(values) if (Std.isOfType(value, Int)):
				final i:Int = value;
				if (i < 0 || i >= values.length)
					throw BuilderError.of('setParameter("$name", $i) rejected: the enum has ' + values.length + ' values (' + values.join(", ") + ')',
						"invalid_param_value");
				return values[i];
			default:
				return value;
		}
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
