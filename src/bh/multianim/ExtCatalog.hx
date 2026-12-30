package bh.multianim;

import bh.multianim.MultiAnimParser.CustomFilterArgType;
import bh.multianim.ShaderCatalog.ShaderParamInfo;

/** What an output is: its text is what a tool reads (`float`, `int`, `bool`, `string`, `names`, `size`, `point`). **/
enum abstract ExtOutputType(String) to String {
	var OutFloat = "float";
	var OutInt = "int";
	var OutBool = "bool";
	var OutString = "string";
	/** A list of names. **/
	var OutNames = "names";
	/** `{width, height}`. **/
	var OutSize = "size";
	/** Read with `$hero.point(name)`. **/
	var OutPoint = "point";
}

/** An output of an integration point. `settled`: it changes only when the file is loaded or an input changes,
	never on its own, so a `.manim` expression may read it (`$hero.out("duration")`); a live one (where a bone is
	now) is the handle's, for game code. **/
typedef ExtOutputInfo = {
	name:String,
	type:ExtOutputType,
	settled:Bool,
	says:String,
};

/** An event of an integration point: given to game code through its handle, never to the `.manim`. **/
typedef ExtEventInfo = {
	name:String,
	says:String,
};

/** Which input is a file, and of what kind: `ManimNeeds` lists the files a file's points read. **/
typedef ExtFileArg = {
	input:String,
	kind:String,
	?extensions:Array<String>,
};

/** The licence of the library that draws it. `personNeedsOne`: everyone who builds with it needs a licence of
	their own (a tool asks for it). **/
typedef ExtLicence = {
	name:String,
	url:String,
	personNeedsOne:Bool,
};

/**
	An integration point described, with no Heaps: what the parser, the LSP, `ManimNeeds` and the studio read.

	`library` and `install` name what a game adds to have it (`hx-multianim-foo`, `bh.foo.Foo.install()`): the error
	for a point not installed says them. `handle`: the type of the element's `handle` (`bh.foo.FooElement`), the
	return type of codegen's typed getter; none, `Dynamic`. `inputs` are a shader's parameters grown: a `CFString`,
	`CFList` or `CFMap` type, and `namesOf` for a value that is a name an output lists.
**/
typedef ExtPointInfo = {
	name:String,
	says:String,
	library:String,
	install:String,
	?handle:String,
	files:Array<ExtFileArg>,
	inputs:Array<ShaderParamInfo>,
	outputs:Array<ExtOutputInfo>,
	events:Array<ExtEventInfo>,
	licence:ExtLicence,
};

/**
	The integration points described, by name. `Extensions.register` describes the one it registers; a library
	describes its point at compile time too (a `--macro` in its `extraParams.hxml` calling `describe`), so the macro
	that reads a `.manim` checks an `ext`'s arguments and codegen knows its inputs' types. No Heaps.
**/
class ExtCatalog {
	// Made when first asked for: a class's `__init__` may describe its point before static initialisers run
	static var points:Null<Map<String, ExtPointInfo>> = null;

	static function all():Map<String, ExtPointInfo> {
		var p = points;
		if (p == null) {
			p = new Map();
			points = p;
		}
		return p;
	}

	/** Describes a point (again: the newer description). An input a file could not give is refused: one named
		`size` (`size: w, h` is every element's box) and a palette (a point takes none). **/
	public static function describe(info:ExtPointInfo):Void {
		for (i in info.inputs) {
			if (i.name == "size")
				throw 'ext ' + info.name + ': an input cannot be named size (size: w, h is the box every ext takes)';
			if (i.type.match(CFPalette))
				throw 'ext ' + info.name + ': input "' + i.name + '" is a palette, which an integration point does not take';
		}
		all().set(info.name, info);
	}

	/** Takes a description away (tests). **/
	public static function forget(name:String):Void {
		all().remove(name);
	}

	public static function find(name:String):Null<ExtPointInfo> {
		return all().get(name);
	}

	/** The names described, sorted. **/
	public static function names():Array<String> {
		final out = [for (k in all().keys()) k];
		out.sort(Reflect.compare);
		return out;
	}

	public static function input(info:ExtPointInfo, name:String):Null<ShaderParamInfo> {
		for (i in info.inputs)
			if (i.name == name)
				return i;
		return null;
	}

	public static function output(info:ExtPointInfo, name:String):Null<ExtOutputInfo> {
		for (o in info.outputs)
			if (o.name == name)
				return o;
		return null;
	}

	/** Whether an input is a file the point reads. **/
	public static function isFile(info:ExtPointInfo, input:String):Bool {
		for (f in info.files)
			if (f.input == input)
				return true;
		return false;
	}

	/** The input a written argument goes to: its name, or the input at its place among those given by position
		(`index`); null when there is none. **/
	public static function inputOfArg(info:ExtPointInfo, name:Null<String>, index:Int):Null<ShaderParamInfo> {
		if (name != null)
			return input(info, name);
		return index < info.inputs.length ? info.inputs[index] : null;
	}

	/**
		The input each written argument goes to, in the order written: `names[i]` its name, null for one by position
		(the input at its place among those by position). `size`, the element's box, is no input: null. An argument
		that goes to none (an unknown name, more by position than inputs) and an input given twice are told to
		`refuse(i, what)` (`what` reads after `ext <point> `) and null too. What the parser, `ManimNeeds`, the builder
		and codegen all match by.
	**/
	public static function inputsOfArgs(info:ExtPointInfo, names:Array<Null<String>>, ?refuse:(index:Int, what:String) -> Void):Array<Null<ShaderParamInfo>> {
		final out:Array<Null<ShaderParamInfo>> = [];
		var position = 0;
		for (i in 0...names.length) {
			final name = names[i];
			if (name == "size") {
				out.push(null);
				continue;
			}
			var def = inputOfArg(info, name, position);
			if (name == null)
				position++;
			if (def == null) {
				if (refuse != null)
					refuse(i, name != null ? 'has no input "$name": its inputs are ' + inputNames(info) : 'takes ' + info.inputs.length + ' inputs ('
						+ inputNames(info) + '), more are given');
			} else if (out.indexOf(def) >= 0) {
				if (refuse != null)
					refuse(i, 'has input "' + def.name + '" given twice');
				def = null;
			}
			out.push(def);
		}
		return out;
	}

	/** The words a point's inputs are said by, for an error: `animation, loop, speed`. **/
	public static function inputNames(info:ExtPointInfo):String {
		return [for (i in info.inputs) i.name].join(", ");
	}

	/** The error for a point no library has installed (`Extensions.register`): naming the library when its
		description is known. **/
	public static function notInstalledMessage(name:String):String {
		final info = find(name);
		return if (info != null)
			'ext $name needs ' + info.library + ': add the library and call ' + info.install + ' as the game starts';
		else
			'ext $name is not installed: no library has described or registered "$name" (add the library that draws it and call its install() as the game starts)';
	}

	/** A value of a type, from what code or the builder gives (a number, a text, a list): the type an input takes.
		Throws a text saying what was wrong. **/
	public static function valueOf(type:CustomFilterArgType, raw:Dynamic):Dynamic {
		return switch type {
			case CFFloat:
				numberOf(raw);
			case CFInt:
				Std.int(numberOf(raw));
			case CFColor:
				Std.int(numberOf(raw));
			case CFBool:
				if (raw is Bool) raw; else {
					final s = Std.string(raw);
					switch s {
						case "true" | "yes" | "1": true;
						case "false" | "no" | "0" | "": false;
						default:
							final n = Std.parseFloat(s);
							if (Math.isNaN(n)) throw 'expected yes or no, got "$s"';
							n != 0;
					}
				}
			case CFWord | CFString:
				Std.string(raw);
			case CFList:
				if (raw is Array) [for (v in (raw : Array<Dynamic>)) Std.string(v)];
				else if (raw is String && (raw : String) == "") [];
				else [Std.string(raw)];
			case CFMap:
				if (raw is haxe.Constraints.IMap) {
					final m:haxe.Constraints.IMap<Dynamic, Dynamic> = raw;
					final out = new Map<String, String>();
					for (k in m.keys())
						out.set(Std.string(k), Std.string(m.get(k)));
					out;
				} else throw 'expected a list of pairs ([a => b])';
			case CFPalette:
				throw 'an integration point takes no palette';
		};
	}

	static function numberOf(raw:Dynamic):Float {
		if (raw is Float || raw is Int)
			return raw;
		if (raw is Bool)
			return raw ? 1 : 0;
		final s = StringTools.trim(Std.string(raw));
		final n = StringTools.startsWith(s, "0x") || StringTools.startsWith(s, "0X") ? Std.parseInt(s) : Std.parseFloat(s);
		if (n == null || Math.isNaN(n))
			throw 'expected a number, got "$s"';
		return n;
	}

	/** Two values of one input the same: a list item by item, a map key by key. **/
	public static function sameValue(a:Dynamic, b:Dynamic):Bool {
		if (a == b)
			return true;
		if (a == null || b == null)
			return false;
		if (a is Array && b is Array) {
			final x:Array<Dynamic> = a;
			final y:Array<Dynamic> = b;
			if (x.length != y.length)
				return false;
			for (i in 0...x.length)
				if (!sameValue(x[i], y[i]))
					return false;
			return true;
		}
		if (a is haxe.Constraints.IMap && b is haxe.Constraints.IMap) {
			final x:haxe.Constraints.IMap<Dynamic, Dynamic> = a;
			final y:haxe.Constraints.IMap<Dynamic, Dynamic> = b;
			var n = 0;
			for (k in x.keys()) {
				if (!y.exists(k) || !sameValue(x.get(k), y.get(k)))
					return false;
				n++;
			}
			for (_ in y.keys())
				n--;
			return n == 0;
		}
		return false;
	}
}
