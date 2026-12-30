package bh.test.ext;

import bh.multianim.Extensions;

/**
	The `stub` point's element: a box, counting what it is given so a test sees each `set`, its outputs worked out
	from its inputs (a settled `duration` and hand), a live `time` advanced by the screen's clock.
**/
class StubElement implements ExtElement {
	public static var made = 0;
	/** The element made last (a test reads one whose build then failed). **/
	public static var last:Null<StubElement> = null;
	/** How many of the next `set` calls throw, after being counted. **/
	public static var failSets = 0;

	public static final DURATIONS = ["idle" => 1.5, "walk" => 0.8, "attack" => 0.5];
	public static final HANDS = ["idle" => {x: 3., y: -20.}, "walk" => {x: 5., y: -18.}, "attack" => {x: 8., y: -25.}];

	/** Every input given after it was made, in order. **/
	public final setCalls:Array<String> = [];
	/** Every input it holds: as made, then as set. **/
	public final values:Map<String, Dynamic>;
	public var time(default, null):Float = 0;
	public var disposed(default, null) = false;
	/** How many times it was disposed. **/
	public var disposals(default, null) = 0;
	/** How many times it was advanced. **/
	public var advances(default, null) = 0;
	/** Called once, from the next `advance` (an event to game code). **/
	public var onAdvance:Null<Void -> Void> = null;
	public final file:Null<String>;

	final box:h2d.Graphics;

	public function new(args:Map<String, Dynamic>, ctx:ExtContext) {
		made++;
		last = this;
		values = args.copy();
		file = args.get("file");
		// a library keeps what it loads on the loader
		if (file != null)
			ctx.loader.libraryCache("stub", () -> new Map<String, Int>()).set(file, 1);
		box = new h2d.Graphics();
		redraw();
	}

	public var object(get, never):h2d.Object;

	function get_object():h2d.Object
		return box;

	public var handle(get, never):Dynamic;

	function get_handle():Dynamic
		return this;

	public var size(get, never):Null<ExtBox>;

	function get_size():Null<ExtBox>
		return {x: -10, y: -30, width: 20, height: 30};

	public function animation():String {
		final a:Null<String> = values.get("animation");
		return a ?? "idle";
	}

	public function speed():Float {
		final s:Null<Float> = values.get("speed");
		return s ?? 1.0;
	}

	public function set(input:String, value:Dynamic):Void {
		setCalls.push(input);
		if (failSets > 0) {
			failSets--;
			throw "stub: set refused";
		}
		values.set(input, value);
		redraw();
	}

	public function out(name:String):Dynamic {
		return switch name {
			case "animationNames": ["idle", "walk", "attack"];
			case "skinNames": ["base", "none", "hat", "cape"];
			case "slotNames": ["hand", "head"];
			case "duration": (DURATIONS.get(animation()) ?? 0) / speed();
			case "size": {width: 20, height: 30};
			case "time": time;
			default: null;
		};
	}

	public function point(name:String):Null<h2d.col.Point> {
		if (name == "tip")
			return new h2d.col.Point(time, 0);
		if (name != "hand")
			return null;
		final h = HANDS.get(animation());
		return h == null ? null : new h2d.col.Point(h.x, h.y);
	}

	public function advance(dt:Float):Void {
		time += dt * speed();
		advances++;
		final f = onAdvance;
		if (f != null) {
			onAdvance = null;
			f();
		}
	}

	public function dispose():Void {
		disposed = true;
		disposals++;
	}

	function redraw():Void {
		box.clear();
		final c:Null<Int> = values.get("color");
		box.beginFill((c ?? 0xFFFFFFFF) & 0xFFFFFF);
		box.drawRect(-10, -30, 20, 30);
		box.endFill();
	}
}

/** Installs the `stub` point, as a library's `install()` does. **/
class StubPoint {
	public static function install():Void {
		Extensions.register({info: StubInfo.INFO, create: (args, ctx) -> new StubElement(args, ctx)});
	}
}
