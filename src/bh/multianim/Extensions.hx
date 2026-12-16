package bh.multianim;

import bh.multianim.ExtCatalog;
import bh.multianim.ShaderCatalog.ShaderParamInfo;

/** The box an element takes in its own space: in a flow, and as its bounds. **/
typedef ExtBox = {
	x:Float,
	y:Float,
	width:Float,
	height:Float,
};

/** An element of the engine's own that holds what a garbage collector does not free (a 3D scene's buffers): told
	when the subtree it is in is built again and it is gone for good (`Extensions.disposeUnder`). **/
interface DisposedWithSubtree {
	function disposeWithSubtree():Void;
}

/**
	A thing another library draws, made by its point for one `ext` element. The builder and codegen call it alike.

	- `object`: what is drawn, put in the element (`ExtHost`).
	- `set(input, value)`: an input, its value of the input's type (`ExtCatalog.valueOf`); the programmable writes the
	  inputs its file binds, when their value changes, and game code any, any time: the last write stands.
	- `out(name)` / `point(name)`: settled outputs, which change only when the file loads or an input changes (an
	  expression reads them: `$hero.out("duration")`, `$hero.point("hand_r")`, in the element's own space).
	- `size`: its box in its own space, or null.
	- `advance(dt)`: the screen's clock, while it is in the scene (`Extensions.advance`).
	- `handle`: the library's own object, for game code (`result.getExt("hero").handle`).
	- `dispose()`: called once where the engine knows the element is gone for good: the `@switch` arm or the repeat
	  iteration it was built in is built again, or its build was refused after it was made. An element whose
	  programmable is only dropped is not disposed: what it must free without being told (a texture) it frees when its
	  object leaves the scene (`onRemove`).
**/
interface ExtElement {
	var object(get, never):h2d.Object;
	var handle(get, never):Dynamic;
	var size(get, never):Null<ExtBox>;
	function set(input:String, value:Dynamic):Void;
	function out(name:String):Dynamic;
	function point(name:String):Null<h2d.col.Point>;
	function advance(dt:Float):Void;
	function dispose():Void;
}

/** What an element is made with: the loader (`libraryCache` for a library's files), the clock, and where the `ext`
	is written, for errors. **/
class ExtContext {
	public final loader:bh.base.ResourceLoader;
	/** The `.manim` file, or null. **/
	public final file:Null<String>;
	public final line:Int;
	public final pointName:String;
	/** The `ext` as parsed, when the builder made this (generated code has no node): its errors carry it, so a tool
		gets file, line and column (`BuilderError.parsedPos`). **/
	public final node:Null<bh.multianim.MultiAnimParser.Node>;

	public function new(loader:bh.base.ResourceLoader, pointName:String, ?file:String, line:Int = 0, ?node:bh.multianim.MultiAnimParser.Node) {
		this.loader = loader;
		this.pointName = pointName;
		this.file = file;
		this.line = line;
		this.node = node;
	}

	/** Seconds of the screen's clock (`ShaderClock`): what `advance` is given, summed. **/
	public function seconds():Float {
		return bh.base.ShaderClock.now();
	}

	/** An error of this element, saying where it is written. **/
	public function error(message:String, ?code:String):BuilderError {
		#if MULTIANIM_DEV
		// the node says where (BuilderError.toString adds it)
		if (node != null)
			return new BuilderError('ext $pointName: $message', node, code ?? "ext");
		#end
		final at = file != null ? ' (line $line of $file)' : line > 0 ? ' (line $line)' : '';
		return new BuilderError('ext $pointName$at: $message', node, code ?? "ext");
	}
}

/** A point a library registers: its description and how it makes an element. `args`: every input written, by name,
	of its type; the point puts its own defaults in for the rest. **/
typedef ExtPoint = {
	info:ExtPointInfo,
	create:(args:Map<String, Dynamic>, ctx:ExtContext) -> ExtElement,
};

/** What an `ext` whose point is not installed is: an error (a game), or a marked box (the playground, a check). **/
enum ExtMissing {
	Fail;
	Box;
}

/**
	The integration points installed: `register` by each library's `install()`, `create` by the builder and the
	generated code, `advance` by `ScreenManager.update(dt)` (every element in a scene, whichever screen it is on, on
	the screen's clock; a game with no `ScreenManager` calls it once a frame itself).
**/
class Extensions {
	static final points:Map<String, ExtPoint> = [];
	static final live:Array<ExtHost> = [];
	// The hosts one `advance` walks: `live` as it was when it began
	static final advancing:Array<ExtHost> = [];
	static var advanceDepth = 0;

	/** An `ext` whose point is not installed: `Fail` throws (a game's build), `Box` draws a marked box. With
		`-D multianim_ext_box` it starts as `Box`. **/
	public static var whenMissing:ExtMissing = #if multianim_ext_box Box #else Fail #end;

	/** Installs a point (again: the newer one). Describes it too (`ExtCatalog`). **/
	public static function register(point:ExtPoint):Void {
		points.set(point.info.name, point);
		ExtCatalog.describe(point.info);
	}

	/** Takes a point away (its description stays). **/
	public static function unregister(name:String):Void {
		points.remove(name);
	}

	public static function isInstalled(name:String):Bool {
		return points.exists(name);
	}

	/** The description of an installed point, as it registered it; null when it is not installed. **/
	public static function infoOf(name:String):Null<ExtPointInfo> {
		final p = points.get(name);
		return p == null ? null : p.info;
	}

	/** The names installed, sorted. **/
	public static function installed():Array<String> {
		final out = [for (k in points.keys()) k];
		out.sort(Reflect.compare);
		return out;
	}

	/**
		An element of the point `name`, made from its written arguments (by name, each of its input's type), in an
		`ExtHost` (what is placed). `box`: the `size: w, h` written, or null. A point not installed: an error naming
		its library, or a marked box (`whenMissing`). Every input of the `names` kind is checked against the output it
		names once the element is made.
	**/
	public static function create(name:String, args:Map<String, Dynamic>, ctx:ExtContext, ?box:ExtBox):ExtHost {
		final point = points.get(name);
		if (point == null) {
			if (whenMissing == Box)
				return new ExtHost(name, null, null, box);
			throw ctx.error(ExtCatalog.notInstalledMessage(name), "ext_not_installed");
		}
		final info = point.info;
		final element = point.create(args, ctx);
		final host = new ExtHost(name, element, info, box);
		try {
			for (input => value in args) {
				host.noteWritten(input, value);
				final def = ExtCatalog.input(info, input);
				if (def != null)
					host.checkNames(def, value, ctx);
			}
		} catch (e:Dynamic) {
			// made, then refused: nothing else will ever hold it
			host.dispose();
			throw e;
		}
		return host;
	}

	/** Disposes every element placed under `root` (itself included): what the builder and the generated code call
		for a subtree they build again (a `@switch` arm, a repeat's iterations). **/
	public static function disposeUnder(root:h2d.Object):Void {
		if (root is ExtHost) {
			(cast root : ExtHost).dispose();
			return;
		}
		if (root is DisposedWithSubtree)
			(cast root : DisposedWithSubtree).disposeWithSubtree();
		for (i in 0...root.numChildren)
			disposeUnder(root.getChildAt(i));
	}

	/** A value of an input's type; an error naming the input when it is not one. **/
	public static function typed(def:ShaderParamInfo, raw:Dynamic, ctx:ExtContext):Dynamic {
		final value:Dynamic = try ExtCatalog.valueOf(def.type, raw) catch (e:String) throw ctx.error('input "' + def.name + '": ' + e, "ext_input");
		final choices = def.choices;
		if (choices != null && def.type.match(CFWord) && !choices.contains(value))
			throw ctx.error('input "' + def.name + '" is one of ' + choices.join(", ") + ', not "' + value + '"', "ext_input");
		return value;
	}

	/** `typed` for the input `input` of the installed point `point` (the generated code's). **/
	public static function typedInput(point:String, input:String, raw:Dynamic, ctx:ExtContext):Dynamic {
		final p = points.get(point);
		if (p == null)
			throw ctx.error(ExtCatalog.notInstalledMessage(point), "ext_not_installed");
		final def = ExtCatalog.input(p.info, input);
		if (def == null)
			throw ctx.error('no input "$input": its inputs are ' + ExtCatalog.inputNames(p.info), "ext_input");
		return typed(def, raw, ctx);
	}

	/** The element of a host found by name; an error when there is none. **/
	public static function elementOfHost(host:Null<ExtHost>, name:String):Null<ExtElement> {
		if (host == null)
			throw BuilderError.of('"$name" is no ext element built now', "ext");
		return host.element;
	}

	/** Advances every element in a scene by `dt` of the screen's clock, each once: what an element's `advance` does
		(an event to game code) may take others out of the scene, which are then not advanced, or put new ones in,
		which wait for the next. **/
	public static function advance(dt:Float):Void {
		if (dt <= 0 || live.length == 0)
			return;
		// the list as it is now; an advance from inside an advance walks a list of its own
		final list = advanceDepth == 0 ? advancing : [];
		for (h in live)
			list.push(h);
		advanceDepth++;
		try {
			for (h in list) {
				if (!h.inScene || h.disposed)
					continue;
				final e = h.element;
				if (e != null)
					e.advance(dt);
			}
		} catch (e:Dynamic) {
			advanceDepth--;
			while (list.length > 0)
				list.pop();
			throw e;
		}
		advanceDepth--;
		while (list.length > 0)
			list.pop();
	}

	@:allow(bh.multianim.ExtHost)
	static function attach(host:ExtHost):Void {
		live.push(host);
	}

	@:allow(bh.multianim.ExtHost)
	static function detach(host:ExtHost):Void {
		live.remove(host);
	}

	/** How many elements are in the scene (advanced each update). **/
	public static function liveCount():Int {
		return live.length;
	}

	// ---- What the builder and the generated code read ----

	/** The host of a named `ext`, of several objects (one an `@()` arm, an iteration): the one drawn under `root`
		(the programmable's: visible, and so is everything it is in; an arm that is a container counts), else the
		first that is in `root`'s tree, else the first. With no `root`, the first that has a parent. One disposed is
		never it. **/
	public static function hostOf(objects:Array<h2d.Object>, ?root:h2d.Object):Null<ExtHost> {
		var first:Null<ExtHost> = null;
		var inTree:Null<ExtHost> = null;
		for (o in objects)
			if (o is ExtHost) {
				final h:ExtHost = cast o;
				if (h.disposed)
					continue;
				if (first == null)
					first = h;
				if (root == null) {
					if (h.parent != null)
						return h;
				} else if (LiveProgrammable.LiveProgrammableTools.isDrawnUnder(h, root))
					return h;
				else if (inTree == null && LiveProgrammable.LiveProgrammableTools.isAttachedTo(h, root))
					inTree = h;
			}
		return inTree ?? first;
	}

	/** `$name.out(output)` as a number (codegen and the builder): a bool 1 or 0, text read as a number. A list, a
		size, a point or text that is no number is refused (`not_a_number`, as text in arithmetic is: `'${…}'` then
		takes its text), never read as 0. **/
	public static function outNumber(host:Null<ExtHost>, output:String):Float {
		final v:Dynamic = outValue(host, output);
		if (v == null)
			return 0;
		if (v is Bool)
			return v ? 1 : 0;
		if (v is Float || v is Int)
			return v;
		if (v is String) {
			final f = Std.parseFloat(v);
			if (!Math.isNaN(f))
				return f;
		}
		final what = v is Array ? "a list" : v is String ? 'the text "' + v + '"' : "no number";
		throw BuilderError.of('ext ' + (host == null ? "" : host.pointName) + ' output "$output" is $what, not a number', "not_a_number");
	}

	/** `$name.out(output)` as text: a list joined by `, `, a size as `w x h`. **/
	public static function outText(host:Null<ExtHost>, output:String):String {
		final v:Dynamic = outValue(host, output);
		if (v == null)
			return "";
		if (v is Array)
			return [for (x in (v : Array<Dynamic>)) Std.string(x)].join(", ");
		if (v is Float)
			return numberText(v);
		final info = host == null ? null : host.info;
		final def = info == null ? null : ExtCatalog.output(info, output);
		if (def != null && def.type == OutSize)
			return numberText(Reflect.field(v, "width")) + " x " + numberText(Reflect.field(v, "height"));
		return Std.string(v);
	}

	static function numberText(v:Dynamic):String {
		if (!(v is Float))
			return Std.string(v);
		final f:Float = v;
		return f == Math.ffloor(f) && Math.abs(f) < 1e9 ? Std.string(Std.int(f)) : Std.string(f);
	}

	/** A settled output's value; null for a box (no point installed). An output the point does not list, or a live
		one, is an error. **/
	public static function outValue(host:Null<ExtHost>, output:String):Dynamic {
		if (host == null)
			throw BuilderError.of('ext output "$output": no ext element of that name is built', "ext_output");
		final element = host.element;
		final info = host.info;
		if (element == null || info == null)
			return null;
		final def = ExtCatalog.output(info, output);
		if (def == null)
			throw BuilderError.of('ext ' + host.pointName + ' has no output "$output": its outputs are ' + [for (o in info.outputs) o.name].join(", "), "ext_output");
		if (!def.settled)
			throw BuilderError.of('ext ' + host.pointName + ' output "$output" is live (it changes on its own): game code reads it through the handle, an expression never does', "ext_output");
		return element.out(output);
	}

	/** `$name.point(p)`: where the element draws its point `p`, in the space the element is placed in; null when it
		has none. A marked box (no point installed) has every point where it is placed, so a file that reads one still
		builds. A point the point's description lists as a live output is an error, as in `outValue`; one it does not
		list is asked of the element. **/
	public static function pointWhereDrawn(host:Null<ExtHost>, pointName:String):Null<bh.base.FPoint> {
		if (host == null)
			throw BuilderError.of('ext point "$pointName": no ext element of that name is built', "ext_output");
		final element = host.element;
		if (element == null)
			return new bh.base.FPoint(host.x, host.y);
		final info = host.info;
		if (info != null) {
			final def = ExtCatalog.output(info, pointName);
			if (def != null && !def.settled)
				throw BuilderError.of('ext ' + host.pointName + ' point "$pointName" is live (it changes on its own): game code reads it through the handle, an expression never does', "ext_output");
		}
		final p = element.point(pointName);
		if (p == null)
			return null;
		return MultiAnimBuilder.extraPointWhereDrawn(host, p.x, p.y);
	}
}

/**
	What an `ext` places: the element's object inside, a marked box when its point is not installed. In the scene it
	is advanced on the screen's clock; its size (what a flow lays it out by, `getSize`) is its box when it has one
	(`size: w, h`, else the element's `size`), its bounds (`getBounds`, what a filter sizes its texture by) what it
	draws; a `tint:` on it is given to the element's object when that is drawable.
**/
class ExtHost extends h2d.Drawable {
	public final pointName:String;
	/** The element; null for a point not installed (a marked box). **/
	public final element:Null<ExtElement>;
	public final info:Null<ExtPointInfo>;
	/** The `size: w, h` written, or null. **/
	public final box:Null<ExtBox>;

	// What the programmable wrote last, per input: a write of the same value is none
	final written:Map<String, Dynamic> = [];
	var tintGiven:Int = 0xFFFFFFFF;
	// The written box moved to where the element's own stands (currentBox): one object, not one a call
	var placedBox:Null<ExtBox> = null;
	/** In a scene (advanced each update). **/
	public var inScene(default, null) = false;
	/** Its element disposed: no more written to, nor advanced. **/
	public var disposed(default, null) = false;

	public function new(pointName:String, element:Null<ExtElement>, info:Null<ExtPointInfo>, box:Null<ExtBox>, ?parent:h2d.Object) {
		super(parent);
		this.pointName = pointName;
		this.element = element;
		this.info = info;
		this.box = box;
		if (element != null)
			addChild(element.object);
		else
			drawMissing();
	}

	/** The element's handle (the library's object), or null for a box. **/
	public var handle(get, never):Dynamic;

	function get_handle():Dynamic {
		final e = element;
		return e == null ? null : e.handle;
	}

	/** The box it takes: the written one (standing where the element's own does), else the element's. The object
		returned is the host's or the element's own: read, never kept or changed. **/
	public function currentBox():Null<ExtBox> {
		final e = element;
		final own = e == null ? null : e.size;
		final b = box;
		if (b == null || own == null)
			return b ?? own;
		var placed = placedBox;
		if (placed == null) {
			placed = {x: 0., y: 0., width: b.width, height: b.height};
			placedBox = placed;
		}
		placed.x = own.x;
		placed.y = own.y;
		return placed;
	}

	/** Disposes the element, once (`ExtElement.dispose`): the builder's and the generated code's, for an element
		gone for good. **/
	public function dispose():Void {
		if (disposed)
			return;
		disposed = true;
		final e = element;
		if (e != null)
			e.dispose();
	}

	/** Writes an input as the programmable does: of its type, checked against the names it must be one of, and
		given to the element only when it differs from what the programmable wrote last (game code's own writes, through
		the element, are not seen: the last write stands). **/
	public function write(input:String, raw:Dynamic, ctx:ExtContext):Void {
		final e = element;
		final i = info;
		if (e == null || i == null || disposed)
			return;
		final def = ExtCatalog.input(i, input);
		if (def == null)
			throw ctx.error('no input "$input": its inputs are ' + ExtCatalog.inputNames(i), "ext_input");
		final value = Extensions.typed(def, raw, ctx);
		if (written.exists(input) && ExtCatalog.sameValue(written.get(input), value))
			return;
		checkNames(def, value, ctx);
		// taken as written once the element has it: a write it refuses (it throws) is given again
		e.set(input, value);
		written.set(input, value);
	}

	@:allow(bh.multianim.Extensions)
	function noteWritten(input:String, value:Dynamic):Void {
		written.set(input, value);
	}

	/** An input whose value is a name an output lists: every name one of them, else an error listing them. **/
	@:allow(bh.multianim.Extensions)
	function checkNames(def:ShaderParamInfo, value:Dynamic, ctx:ExtContext):Void {
		final listName = def.namesOf;
		final e = element;
		if (listName == null || e == null)
			return;
		final names:Array<String> = [for (n in ((e.out(listName) ?? []) : Array<Dynamic>)) Std.string(n)];
		final given:Array<String> = switch def.type {
			case CFList: value;
			case CFMap: [for (k in (value : Map<String, String>).keys()) k];
			default: [Std.string(value)];
		};
		for (g in given)
			if (names.indexOf(g) < 0)
				throw ctx.error('input "' + def.name + '": "$g" is not one of the file\'s ' + listName + ': ' + (names.length == 0 ? "(none)" : names.join(", ")),
					"ext_name");
	}

	function drawMissing():Void {
		final b = box;
		final w = b != null ? b.width : 32.;
		final h = b != null ? b.height : 32.;
		final g = new h2d.Graphics(this);
		g.lineStyle(1, 0xFF00FF, 1);
		g.beginFill(0xFF00FF, 0.15);
		g.drawRect(0, 0, w, h);
		g.endFill();
		g.moveTo(0, 0);
		g.lineTo(w, h);
		g.moveTo(w, 0);
		g.lineTo(0, h);
	}

	override function onAdd():Void {
		super.onAdd();
		if (!inScene) {
			inScene = true;
			Extensions.attach(this);
		}
	}

	override function onRemove():Void {
		if (inScene) {
			inScene = false;
			Extensions.detach(this);
		}
		super.onRemove();
	}

	override function sync(ctx:h2d.RenderContext):Void {
		super.sync(ctx);
		// a tint on the element: given to what it draws, when that is drawable and only when it changed
		final c = color.toColor();
		final e = element;
		if (c != tintGiven && e != null && e.object is h2d.Drawable) {
			tintGiven = c;
			(cast e.object : h2d.Drawable).color.load(color);
		}
	}

	override function getBoundsRec(relativeTo:h2d.Object, out:h2d.col.Bounds, forSize:Bool):Void {
		// its box is its size (a flow's layout); its bounds are what it draws (a filter's texture, a hit test)
		final b = forSize ? currentBox() : null;
		if (b == null) {
			super.getBoundsRec(relativeTo, out, forSize);
			return;
		}
		if (posChanged) {
			calcAbsPos();
			for (c in children)
				c.posChanged = true;
			posChanged = false;
		}
		out.empty();
		addBounds(relativeTo, out, b.x, b.y, b.width, b.height);
	}
}
