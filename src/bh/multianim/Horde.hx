package bh.multianim;

import bh.multianim.HordeModels;
import bh.multianim.HordeShaders;

typedef FigurePlay = {
	/** How fast: 1 as the clip was made. */
	?speed:Float,
	/** How long the clip takes, in place of `speed`. */
	?seconds:Float,
	/** Round and round, or once; as the model has the clip when not given. */
	?loop:Bool,
	/** Over how many seconds it goes over from what it did (the horde's `fade` when not given; 0 at once). */
	?fade:Float,
	/** Where in the clip it starts, 0 to 1. */
	?from:Float,
	/** From the start again, though the figure plays this clip already. */
	?again:Bool,
	/** What it plays when this has played once: "idle" when not given; "" stays at the last frame. */
	?then:String,
	/** Told what happens in the clip (`HordeModels.events`: an attack's "hit"), each time it does. */
	?onEvent:String->Void,
	/** Told when the clip has played once, before the next begins. Not told when another clip is played before. */
	?onEnd:Void->Void
};

/**
	One figure of a `Horde`: where it is, what it does, how it is coloured. Everything may be set at any
	time and is drawn so from the next frame. It costs about a microsecond a frame, and nothing on the
	card when it is not in sight.
**/
@:allow(bh.multianim.Horde)
class Figure {
	public final horde:Horde;
	public final model:HordeModel;

	public var x:Float = 0;
	public var y:Float = 0;
	public var z:Float = 0;

	/** Where it looks, in radians round z: 0 along x, as `Math.atan2(dy, dx)`. */
	public var turn:Float = 0;

	public var size:Float = 1;

	/** The colour (0xRRGGBB) of what the model has for its owner's. */
	public var owner:Int = 0xFFFFFF;

	/** Not drawn, not found by the pointer; its clip goes on. */
	public var visible:Bool = true;

	/** Whether the pointer finds it. */
	public var pickable:Bool = true;

	/** Its clip stands still. */
	public var paused:Bool = false;

	/** How much of it is there: under 1 it is drawn with holes, as something hidden from others is. */
	public var opacity:Float = 1;

	/** How far it has burned away, 0 to 1 (`dissolve` does it over time). */
	public var dissolved:Float = 0;

	/** How far its colours are gone, 0 to 1: one that has done its turn. */
	public var grey:Float = 0;

	/** A line round it, 0xRRGGBB, or null for none: a second call for all that have one. */
	public var outline:Null<Int> = null;

	/** How wide the line is, in pixels. */
	public var outlineWidth:Float = 2;

	/** Anything the game keeps with it: the unit it is of. */
	public var data:Dynamic = null;

	/** Not in its horde any more. */
	public var removed(get, never):Bool;
	var gone = false;

	inline function get_removed():Bool
		return gone || model.retired;

	inline function drawable():Bool
		return !removed && visible && opacity > 0 && dissolved < 1;

	/** The clip it plays. */
	public var clip(get, never):String;

	/** How far in its clip it is, 0 to 1. */
	public var progress(get, never):Float;

	/** Which level of detail it was last drawn in (0 the finest), -1 when it was not in sight. */
	public var level(default, null):Int = -1;

	/** How tall it was on the screen when it was last looked at, in pixels. */
	public var pixels(default, null):Float = 0;

	// Allocated only for velocity targets. Rows are local to the model.
	var previous:Null<hxd.FloatBuffer>;
	var lastDraw = -1;
	var now:HordeClip;
	var nextEvent = 0;
	var at:Float = 0; // seconds in the clip at its own speed
	var speed:Float = 1;
	var loop:Bool = true;
	var next:Null<String> = null;
	var onEvent:Null<String->Void> = null;
	var onEnd:Null<Void->Void> = null;
	var ended:Bool = false;
	var before:Null<HordeClip> = null;
	var beforeAt:Float = 0;
	var beforeSpeed:Float = 1;
	var beforeLoop:Bool = true;
	var fade:Float = 0;
	var faded:Float = 0;
	// A callback may replace the clip or seek, even if it resumes immediately.
	var plays:Int = 0;

	var tintColor:Int = 0xFFFFFF;
	var tintAmount:Float = 0;
	var rimColor:Int = 0xFFFFFF;
	var rimAmount:Float = 0;
	var flashColor:Int = 0xFFFFFF;
	var flashAmount:Float = 0;
	var flashOver:Float = 0;
	var flashLeft:Float = 0;
	var burnTo:Float = 0;
	var burnSpeed:Float = 0;
	var burnEnd:Null<Void->Void> = null;
	final seed:Float;

	function new(horde:Horde, model:HordeModel) {
		this.horde = horde;
		this.model = model;
		seed = Math.random() * 17;
		final idle = model.clip("idle");
		now = idle != null ? idle : model.clips[0];
		loop = now.loops;
		// those that stand together do not breathe together
		seek(loop ? Math.random() * now.seconds : 0);
	}

	inline function get_clip():String
		return now.name;

	inline function get_progress():Float
		return now.seconds <= 0 ? 0 : at / now.seconds;

	public function setPosition(x:Float, y:Float, z:Float = 0):Void {
		this.x = x;
		this.y = y;
		this.z = z;
	}

	/** Turns it to look at a point of the ground. */
	public function face(x:Float, y:Float):Void {
		if (x != this.x || y != this.y)
			turn = Math.atan2(y - this.y, x - this.x);
	}

	/** Whether its model has a clip of that name itself. */
	public function can(name:String):Bool
		return model.clip(name) != null;

	/** How long a clip takes at its own speed, in seconds. */
	public function seconds(name:String):Float
		return clipOf(name).seconds;

	function clipOf(name:String):HordeClip {
		var c = model.clip(name);
		var asked = name;
		var tries = 0;
		while (c == null && tries++ < 4) {
			final other = horde.models.instead.get(asked);
			if (other == null)
				break;
			asked = other;
			c = model.clip(asked);
		}
		if (c == null)
			throw 'Horde: "' + model.id + '" has no clip "' + name + '" (it has: ' + [for (c in model.clips) c.name].join(", ") + ')';
		return c;
	}

	/** Plays a clip, going over to it from what the figure does. One it plays round and round already goes
	 *  on, with the new speed and listeners: it may be asked for every frame. */
	public function play(name:String, ?options:FigurePlay):Void {
		final c = clipOf(name);
		final o:FigurePlay = options != null ? options : {};
		final round = o.loop != null ? o.loop : c.loops;
		final s = o.seconds != null && o.seconds > 0 ? c.seconds / o.seconds : o.speed != null ? o.speed : 1.0;
		onEvent = o.onEvent;
		onEnd = o.onEnd;
		next = o.then;
		plays++;
		if (c == now && round && loop && o.again != true) {
			speed = s;
			return;
		}
		final over = o.fade != null ? o.fade : horde.fade;
		if (over > 0) {
			// half way from one clip to another it goes on from the one there is more of
			if (before == null || faded * 2 >= fade) {
				before = now;
				beforeAt = at;
				beforeSpeed = ended || paused ? 0 : speed;
				beforeLoop = loop;
			}
			fade = over;
			faded = 0;
		} else {
			before = null;
		}
		now = c;
		speed = s;
		loop = round;
		ended = false;
		seek(o.from != null ? Math.max(0, Math.min(1, o.from)) * c.seconds : 0);
	}

	function seek(time:Float):Void {
		at = time;
		nextEvent = 0;
		while (nextEvent < now.events.length && now.events[nextEvent].at * now.seconds < time)
			nextEvent++;
	}

	/** Holds its clip at a part of its length. */
	public function hold(progress:Float):Void {
		plays++;
		final time = Math.max(0, Math.min(1, progress)) * now.seconds;
		if (time != at)
			seek(time);
		paused = true;
	}

	/** Paints a colour over it that keeps its light and dark: stone, poison. 0 takes it away. */
	public function tint(color:Int, amount:Float = 0.6):Void {
		tintColor = color;
		tintAmount = amount;
	}

	/** Lights its edges in a colour (what is pointed at, a spell on it). 0 takes it away. */
	public function rim(color:Int, amount:Float = 1):Void {
		rimColor = color;
		rimAmount = amount;
	}

	/** Covers it in a colour that goes away again over so many seconds: a blow. With 0 seconds it stays. */
	public function flash(color:Int = 0xFFFFFF, amount:Float = 0.8, seconds:Float = 0.2):Void {
		flashColor = color;
		flashAmount = amount;
		flashOver = flashLeft = seconds;
	}

	/** Burns it away over so many seconds (or, with `to` 0, brings it back); then `done` is called. */
	public function dissolve(seconds:Float, ?done:Void->Void, to:Float = 1):Void {
		burnTo = to;
		burnEnd = done;
		burnSpeed = Math.abs(to - dissolved) / Math.max(0.001, seconds);
		if (burnSpeed == 0)
			burnSpeed = 1;
	}

	/** Takes it out of its horde. */
	public function remove():Void {
		if (gone)
			return;
		gone = true;
		horde.gone(this);
	}

	/** Where the joint of that name is in the world now, or null when the model has none: an arrow leaves from
	 *  a hand, a spell from a staff. The part of a pose that is going away is not counted. */
	public function point(joint:String, ?into:h3d.col.Point):Null<h3d.col.Point> {
		final j = model.jointNames.indexOf(joint);
		if (j < 0)
			return null;
		final p = into != null ? into : new h3d.col.Point();
		p.load(model.rest(j));
		p.transform(model.skinOf(j, row(now, at), Horde.scratch));
		return place(p);
	}

	/** A point of the model (as it stands, looking along x) where the figure is. */
	function place(p:h3d.col.Point):h3d.col.Point {
		final c = Math.cos(turn) * size, s = Math.sin(turn) * size;
		p.set(p.x * c - p.y * s + x, p.x * s + p.y * c + y, p.z * size + z);
		return p;
	}

	/** Over its head, as it stands: where a bar or a number goes. */
	public function top(?into:h3d.col.Point):h3d.col.Point {
		final p = into != null ? into : new h3d.col.Point();
		p.set(x, y, z + model.height * size);
		return p;
	}

	static inline function row(c:HordeClip, at:Float):Float {
		final k = c.seconds <= 0 ? 0.0 : at / c.seconds;
		return c.first + (k <= 0 ? 0 : k >= 1 ? c.steps : k * c.steps);
	}

	function advance(dt:Float):Void {
		if (flashLeft > 0)
			flashLeft -= dt;
		if (flashOver > 0 && flashLeft <= 0)
			flashOver = flashAmount = 0;
		if (burnSpeed > 0) {
			final step = burnSpeed * dt;
			if (Math.abs(burnTo - dissolved) <= step) {
				dissolved = burnTo;
				burnSpeed = 0;
				final done = burnEnd;
				burnEnd = null;
				if (done != null) {
					done();
					if (removed)
						return;
				}
			} else {
				dissolved += burnTo > dissolved ? step : -step;
			}
		}
		final from = before;
		if (from != null) {
			faded += dt;
			if (faded >= fade)
				before = null;
			else {
				beforeAt += dt * beforeSpeed;
				if (beforeAt > from.seconds)
					beforeAt = beforeLoop && from.seconds > 0 ? beforeAt % from.seconds : from.seconds;
			}
		}
		if (paused || ended || dt <= 0)
			return;
		var left = dt * speed;
		if (left <= 0 || !Math.isFinite(left) || now.seconds <= 0)
			return;
		final c = now, was = plays;
		while (left > 0) {
			// A repeated clip with no pending callbacks can skip whole cycles.
			if (loop && onEnd == null && (onEvent == null || c.events.length == 0)) {
				final time = at + left;
				if (time < c.seconds && c.events.length == 0)
					at = time;
				else
					seek(time % c.seconds);
				return;
			}
			final to = Math.min(c.seconds, at + left);
			// Subtract a full cycle only while it is representable in the remaining time.
			final remaining = left - (to - at);
			if (remaining == left && at < c.seconds)
				return;
			left = remaining;
			// Consume a mark before dispatch so a pause at the mark can resume without repeating it.
			while (nextEvent < c.events.length) {
				final event = c.events[nextEvent];
				final time = event.at * c.seconds;
				if (time > to)
					break;
				nextEvent++;
				if (onEvent != null) {
					at = time;
					onEvent(event.name);
					if (plays != was || removed || paused)
						return;
				}
			}
			at = to;
			if (at < c.seconds)
				return;
			ended = !loop;
			final f = onEnd;
			onEnd = null;
			if (f != null) {
				f();
				if (plays != was || removed || paused)
					return;
			}
			if (loop) {
				seek(0);
				continue;
			}
			final after = next != null ? next : horde.models.holds.indexOf(c.name) >= 0 ? "" : "idle";
			if (after != "" && (model.clip(after) != null || next != null))
				play(after);
			return;
		}
	}
}

/**
	Hundreds of animated figures, drawn a call for each model (and level of detail) however many there
	are, each with its own place, turn, size, clip, colours.

	```haxe
	final horde = new Horde(s3d, models);                       // models: HordeModels
	final f = horde.add("spears");
	f.setPosition(4, 2);
	f.owner = 0xB03030;
	f.play("walk");
	f.play("attack", {onEvent: _ -> target.flash()});           // goes back to "idle" when it has played
	f.outline = 0xFFD040;
	final under = horde.pickAt(s2d.mouseX, s2d.mouseY);
	f.play("death", {onEnd: () -> f.dissolve(1.5, f.remove)});
	```

	Its figures' clips go on as the scene is drawn, by the scene's time, unless `auto` is false and the
	game calls `update`. The figures stand in the world: the horde's own place and turn are not used.
	They take the scene's lights, its shadow, and a `look`'s fog, and throw a shadow of their own. The default materials
	follow the scene renderer. Supply PbrHordeMaterials(true) to use forward PBR.

	How it works: `HordeModels` has put every frame of every clip into a picture, and the vertex shader
	(`HordeSkin`) reads the joints' matrices from it. What goes to the card each frame is 112 bytes a
	figure for the picture and 48 for its shadow. More in docs/horde.md.
**/
class Horde extends h3d.scene.Object {
	/** For `Figure.point`, which fills and reads it with no call out in between: one serves every horde. */
	@:allow(bh.multianim.Figure)
	static final scratch = new h3d.Matrix();

	public final models:HordeModels;

	/** Every figure, in no order that holds. */
	public final figures:Array<Figure> = [];

	/** Over how many seconds a figure goes from one clip to another. */
	public var fade:Float = 0.15;

	/** How fast time goes for its figures. */
	public var speed:Float = 1;

	/** The clips go on as the scene is drawn. False: when the game calls `update`. */
	public var auto:Bool = true;

	/** Whether its figures throw a shadow. */
	public var shadows:Bool = true;

	/** How many levels coarser a figure's shadow is than the figure: a shadow is a blurred outline. */
	public var shadowCoarser:Int = 1;

	/** Figures are drawn as if they were this many times as tall on the screen: under 1 coarser, for a slow card. */
	public var detail:Float = 1;

	/** The finest level that is drawn (0 all). */
	public var finest:Int = 0;

	/** The models' normal maps are used where the finest level is drawn. */
	public var normalMaps:Bool = true;

	/** The colour of the edge where a figure burns away. */
	public var burn:Int = 0xFFA038;

	/** A light on the edges of all its figures, 0xRRGGBB, and how strong. */
	public var edge:Int = 0xFFFFFF;

	public var edgeAmount:Float = 0;

	/** How far a line is behind its figure, in the world's units and for a figure of size 1. */
	public var outlineBehind:Float = 0.25;

	/** How many pixels a figure is at least across for the pointer. */
	public var pickPixels:Float = 14;

	/** How many figures were in sight when it was last drawn, and with how many triangles (their shadows'
	 *  and lines' too) in how many calls. */
	public var shown(default, null):Int = 0;

	public var triangles(default, null):Int = 0;
	public var calls(default, null):Int = 0;

	final batches:Map<HordeModel, Array<Null<HordeBatch>>> = new Map();
	final every:Array<HordeBatch> = [];
	final values = new hxd.FloatBuffer(HordeBatch.SLOTS * 4);
	var busy = false;
	var laidOut = -1;
	final customMaterials:Null<HordeMaterials>;
	var activeRenderer:Null<h3d.scene.Renderer>;
	var factory:HordeMaterials;
	@:allow(bh.multianim.HordeBatch)
	var velocity = false;
	var frame = 0;
	var wanted:Array<HordeModel> = [];

	public function new(?parent:h3d.scene.Object, models:HordeModels, ?materials:HordeMaterials) {
		super(parent);
		this.models = models;
		customMaterials = materials;
		name = "horde";
	}

	/** One more figure of a model, standing at 0, in "idle". */
	public function add(id:String):Figure {
		final f = new Figure(this, models.get(id));
		figures.push(f);
		return f;
	}

	/** Has the card made ready, in the next frame that is drawn, for all that figures of these models (of every
	 *  model when not given) may look like: a shader that is met for the first time holds the game up for a
	 *  moment, and the first line, the first that burns away would. For while a loading screen is shown. */
	public function prepare(?ids:Array<String>):Void {
		wanted = ids == null ? models.all.copy() : [for (id in ids) models.get(id)];
	}

	/** Takes every figure away. */
	public function clear():Void {
		for (f in figures.copy())
			f.remove();
	}

	@:allow(bh.multianim.Figure)
	function gone(f:Figure):Void {
		if (busy)
			return; // `update` takes it out when it has gone through them all
		final i = figures.indexOf(f);
		if (i >= 0) {
			final last = figures.pop();
			if (last != null && i < figures.length)
				figures[i] = last;
		}
	}

	/** Lets time go on for its figures: for a horde whose `auto` is false. */
	public function update(dt:Float):Void {
		final step = dt * speed;
		busy = true;
		// those that are added by what a clip tells are at the end, and wait for the next frame
		final count = figures.length;
		try {
			for (i in 0...count) {
				final f = figures[i];
				if (!f.removed)
					f.advance(step);
			}
		} catch (e) {
			busy = false;
			throw e;
		}
		busy = false;
		compact();
	}

	function compact():Void {
		var k = 0;
		for (i in 0...figures.length) {
			final f = figures[i];
			if (!f.removed)
				figures[k++] = f;
		}
		figures.resize(k);
	}

	/** The figure under a point of a scene that fills the window (`s2d.mouseX`, `s2d.mouseY`, or
	 *  the window's own pixels with its width and height), or null. */
	public function pickAt(x:Float, y:Float, ?width:Int, ?height:Int, ?which:Figure->Bool):Null<Figure> {
		final scene = getScene();
		if (scene == null)
			return null;
		final engine = h3d.Engine.getCurrent();
		final w = width != null ? width : engine.width, h = height != null ? height : engine.height;
		final cam = scene.camera;
		return pick(cam.rayFromScreen(x, y, w, h), which);
	}

	/** The nearest figure a ray goes through, or null. Each is a capsule round how it stands; `which` leaves some out. */
	public function pick(ray:h3d.col.Ray, ?which:Figure->Bool):Null<Figure> {
		var node:h3d.scene.Object = this;
		while (node != null) {
			if (!node.visible)
				return null;
			node = node.parent;
		}
		var best:Null<Figure> = null, near = 1e30;
		final d = ray.getDir(), o = ray.getPos();
		for (f in figures) {
			if (!f.pickable || !f.drawable())
				continue;
			final body = f.model.body;
			final c = Math.cos(f.turn) * f.size, s = Math.sin(f.turn) * f.size;
			final ax = body.a.x * c - body.a.y * s + f.x, ay = body.a.x * s + body.a.y * c + f.y, az = body.a.z * f.size + f.z;
			final bx = body.b.x * c - body.b.y * s + f.x, by = body.b.x * s + body.b.y * c + f.y, bz = body.b.z * f.size + f.z;
			var r = body.r * f.size;
			// a small figure is not smaller for the pointer than so many pixels
			if (f.pixels > 0) {
				final least = pickPixels * 0.5 * f.model.height * f.size / f.pixels;
				if (r < least)
					r = least;
			}
			final t = through(o.x, o.y, o.z, d.x, d.y, d.z, ax, ay, az, bx, by, bz, r);
			if (t >= 0 && t < near && (which == null || which(f))) {
				near = t;
				best = f;
			}
		}
		return best;
	}

	/** How far along a ray a capsule begins, or -1. After Inigo Quilez, iquilezles.org/articles/intersectors. */
	static function through(ox:Float, oy:Float, oz:Float, dx:Float, dy:Float, dz:Float, ax:Float, ay:Float, az:Float, bx:Float, by:Float, bz:Float, r:Float):Float {
		final bax = bx - ax, bay = by - ay, baz = bz - az;
		final oax = ox - ax, oay = oy - ay, oaz = oz - az;
		final baba = bax * bax + bay * bay + baz * baz;
		final bard = bax * dx + bay * dy + baz * dz;
		final baoa = bax * oax + bay * oay + baz * oaz;
		final rdoa = dx * oax + dy * oay + dz * oaz;
		final oaoa = oax * oax + oay * oay + oaz * oaz;
		final a = baba - bard * bard;
		var last = baoa <= 0;
		if (a > 1e-9) {
			final b = baba * rdoa - baoa * bard;
			final c = baba * oaoa - baoa * baoa - r * r * baba;
			final h = b * b - a * c;
			if (h < 0)
				return -1;
			final t = (-b - Math.sqrt(h)) / a;
			final y = baoa + t * bard;
			if (y > 0 && y < baba)
				return t;
			last = y <= 0;
		}
		// one of its ends
		final ex = last ? oax : ox - bx, ey = last ? oay : oy - by, ez = last ? oaz : oz - bz;
		final b = dx * ex + dy * ey + dz * ez;
		final c = ex * ex + ey * ey + ez * ez - r * r;
		final h = b * b - c;
		return h > 0 ? -b - Math.sqrt(h) : -1;
	}

	/** Frees what the horde drew with. The models stay. */
	public function dispose():Void {
		clear();
		wanted.resize(0);
		clearBatches();
		remove();
	}

	function clearBatches():Void {
		for (b in every)
			b.remove();
		every.resize(0);
		batches.clear();
	}

	function batch(model:HordeModel, level:Int, kind:HordeKind):HordeBatch {
		var of = batches.get(model);
		if (of == null) {
			of = [];
			batches.set(model, of);
		}
		final at = level * HordeBatch.KINDS + (kind : Int);
		while (of.length <= at)
			of.push(null);
		var b = of[at];
		if (b == null) {
			b = new HordeBatch(models, model, level, kind, this, factory);
			b.open(this);
			of[at] = b;
			every.push(b);
		}
		return b;
	}

	override function sync(ctx:h3d.scene.RenderContext) {
		super.sync(ctx);
		if (auto)
			update(ctx.elapsedTime);
		// A clip callback can detach or reparent us. MeshBatch.begin requires a live scene.
		if (getScene() != ctx.scene)
			return;
		if (ctx.visibleFlag && visible) {
			if (activeRenderer != ctx.scene.renderer) {
				clearBatches();
				activeRenderer = ctx.scene.renderer;
				factory = customMaterials != null ? customMaterials : HordeMaterials.forScene(ctx.scene);
			}
			factory.begin(ctx, models);
			velocity = ctx.computeVelocity;
			frame++;
			gather(ctx);
		}
	}

	/** Every figure in sight given to what draws it. */
	function gather(ctx:h3d.scene.RenderContext):Void {
		final poses = models.poses;
		if (laidOut != models.laidOut) {
			laidOut = models.laidOut;
			// Each sharing horde drops retired batches when it first sees the new atlas.
			// The set need not retain references to hordes that have left their scene.
			var keep = 0;
			for (b in every) {
				if (b.model.retired) {
					batches.remove(b.model);
					b.remove();
				} else {
					b.posesAt(poses);
					every[keep++] = b;
				}
			}
			every.resize(keep);
			if (!auto)
				compact();
		}
		final cam = ctx.camera;
		final target = ctx.engine.getCurrentTarget();
		final high = target != null ? target.height : ctx.engine.height;
		final m = cam.m;
		// how many pixels one unit is at a distance of 1 (in a picture with no perspective: anywhere)
		final scale = high * 0.5 * Math.abs(cam.mproj._22);
		final f = cam.frustum;
		final planes = [f.pleft, f.pright, f.ptop, f.pbottom, f.pnear, f.pfar];
		inline function inSight(x:Float, y:Float, z:Float, r:Float):Bool {
			var yes = true;
			for (p in planes)
				if (@:privateAccess (p.nx * x + p.ny * y + p.nz * z - p.d) < -r) {
					yes = false;
					break;
				}
			return yes;
		}
		// where the sun's shadow falls, for what is out of sight but whose shadow is not
		var sun:Null<h3d.Vector> = null;
		if (shadows && !factory.allCasters) {
			final scene = ctx.scene;
			final light = scene.lightSystem != null ? scene.lightSystem.shadowLight : null;
			sun = light != null ? @:privateAccess light.getShadowDirection() : null;
			if (sun != null) {
				sun = sun.clone();
				sun.normalize();
			}
		}
		for (b in every)
			b.open(this);
		final v = values;
		shown = 0;
		for (one in figures) {
			if (!one.drawable()) {
				one.level = -1;
				continue;
			}
			final model = one.model;
			final size = one.size;
			final r = model.reach * size, tall = model.height * size;
			final mz = one.z + tall * 0.5;
			final seen = inSight(one.x, one.y, mz, r);
			var shade = shadows;
			if (!seen && shade && !factory.allCasters) {
				final s = sun;
				if (s == null)
					shade = true; // Heaps selects the shadow light after the first sync
				else if (s.z > -0.05)
					shade = false;
				else {
					// from its middle to where its middle's shadow lies
					final far = Math.min(tall * 0.5 / -s.z, tall * 4) * 0.5;
					shade = inSight(one.x + s.x * far, one.y + s.y * far, mz + s.z * far, r + far);
				}
			}
			if (!seen && !shade) {
				one.level = -1;
				continue;
			}
			final depth = one.x * m._14 + one.y * m._24 + mz * m._34 + m._44;
			final pixels = tall * scale / Math.max(0.01, depth);
			one.pixels = pixels;
			final level = levelOf(one, pixels * detail);
			one.level = seen ? level : -1;
			final cut = one.opacity < 1 || one.dissolved > 0;

			// slot 0, place
			v[0] = one.x;
			v[1] = one.y;
			v[2] = one.z;
			v[3] = size;
			// 1, pose
			v[4] = Math.cos(one.turn);
			v[5] = Math.sin(one.turn);
			final row = Figure.row(one.now, one.at) + model.row;
			v[6] = row;
			final before = one.before;
			if (before != null) {
				final k = one.fade <= 0 ? 1.0 : one.faded / one.fade;
				v[7] = Figure.row(before, one.beforeAt) + model.row;
				v[8] = 1 - k * k * (3 - 2 * k);
			} else {
				v[7] = row;
				v[8] = 0;
			}
			// 2, state
			v[9] = one.opacity;
			v[10] = one.dissolved;
			v[11] = one.grey;
			// 3 owner, 4 tint, 5 rim, 6 flash, 7 line
			color(12, one.owner, one.seed);
			if (seen) {
				shown++;
				color(16, one.tintColor, one.tintAmount);
				color(20, one.rimColor, one.rimAmount);
				color(24, one.flashColor, one.flashOver > 0 ? one.flashAmount * one.flashLeft / one.flashOver : one.flashAmount);
				if (velocity) {
					if (one.previous == null)
						one.previous = new hxd.FloatBuffer(9);
					final prev = one.previous;
					for (i in 0...9) {
						final offset = i == 6 || i == 7 ? model.row : 0;
						v[32 + i] = one.lastDraw == frame - 1 ? prev[i] + offset : v[i];
						prev[i] = v[i] - offset;
					}
					one.lastDraw = frame;
				}
				batch(model, level, cut ? BodyCut : Body).put(v, r, tall);
				if (factory.separateEffects && (edgeAmount != 0 || one.rimAmount != 0 || one.flashAmount != 0 || one.dissolved > 0 || model.emission != null))
					batch(model, level, cut ? EffectsCut : Effects).put(v, r, tall);
				final line = one.outline;
				if (line != null && one.dissolved <= 0) {
					color(28, line, one.outlineWidth);
					batch(model, level, one.opacity < 1 ? LineCut : Line).put(v, r, tall);
				}
			}
			if (shade) {
				final coarse = Std.int(Math.min(model.shapes.length - 1, level + shadowCoarser));
				batch(model, coarse, cut ? ShadeCut : Shade).put(v, r, tall);
			}
		}
		if (wanted.length > 0) {
			// one of each that is a point
			for (i in 0...v.length)
				v[i] = 0;
			v[0] = cam.target.x;
			v[1] = cam.target.y;
			v[2] = cam.target.z;
			for (model in wanted) {
				if (model.retired)
					continue;
				v[6] = v[7] = model.row;
				for (level in 0...model.shapes.length) {
					for (kind in [Body, BodyCut, Line, LineCut, Shade, ShadeCut])
						if (shadows || (kind != Shade && kind != ShadeCut))
							batch(model, level, kind).put(v, 0, 0);
					if (factory.separateEffects) {
						batch(model, level, Effects).put(v, 0, 0);
						batch(model, level, EffectsCut).put(v, 0, 0);
					}
				}
			}
			wanted = [];
		}
		triangles = 0;
		calls = 0;
		final pixel = 1 / scale;
		for (b in every) {
			b.close(this, pixel);
			triangles += b.instanceCount * b.shape.triCount();
			calls += b.drawCalls();
		}
	}

	inline function color(at:Int, c:Int, last:Float):Void {
		values[at] = ((c >> 16) & 0xFF) / 255;
		values[at + 1] = ((c >> 8) & 0xFF) / 255;
		values[at + 2] = (c & 0xFF) / 255;
		values[at + 3] = last;
	}

	/** The level for so many pixels; one it had is kept until it is a tenth past the line, so that nothing
	 *  flickers between two. */
	function levelOf(one:Figure, pixels:Float):Int {
		final from = one.model.detail;
		final last = one.model.shapes.length - 1;
		var level = 0;
		while (level < last && level < from.length && pixels < from[level] * (one.level >= 0 && one.level <= level ? 0.9 : one.level > level ? 1.1 : 1))
			level++;
		return level < finest ? (finest < last ? finest : last) : level;
	}
}

private enum abstract HordeKind(Int) to Int {
	var Body = 0;
	var BodyCut = 1;
	var Shade = 2;
	var ShadeCut = 3;
	var Line = 4;
	var LineCut = 5;
	var Effects = 6;
	var EffectsCut = 7;
}

/** What draws one level of detail of one model, in one of its ways: the figures, their shadows, their lines. Heaps'
 *  own batch, with what is a figure's own copied to it as it is. */
private class HordeBatch extends h3d.scene.MeshBatch {
	public static inline final KINDS = 8;

	/** How many times four numbers a figure has. */
	public static inline final SLOTS = 11;

	public final shape:HordeShape;

	public final model:HordeModel;
	final skin:HordeSkin;
	final glow:Null<HordeGlow>;
	final normals:Null<HordeNormals>;
	final line:Null<HordeLine>;
	final kind:HordeKind;
	final slots:Array<h3d.Vector4>;
	var useHeaps = false;
	var mapped:Array<{data:h3d.scene.MeshBatch.BatchData, from:Array<Int>, to:Array<Int>}> = [];

	public function new(models:HordeModels, model:HordeModel, level:Int, kind:HordeKind, parent:Horde, factory:HordeMaterials) {
		final mat = switch kind {
			case Body, BodyCut: factory.createBody(model, level);
			case Shade, ShadeCut: factory.createShadow(model, level);
			case Line, LineCut: factory.createOutline(model, level);
			case Effects, EffectsCut: factory.createEffects(model, level);
		}
		super(model.shapes[level], mat, parent);
		this.model = model;
		this.kind = kind;
		shape = model.shapes[level];
		material.name = model.id;
		final pass = material.mainPass;
		final body = kind == Body || kind == BodyCut;
		final effects = kind == Effects || kind == EffectsCut;
		skin = new HordeSkin();
		skin.outer = kind == Line || kind == LineCut;
		skin.cut = kind == BodyCut || kind == ShadeCut || kind == LineCut || kind == EffectsCut;
		if (model.bothSides && !skin.outer)
			pass.culling = None;
		pass.addShader(skin);
		slots = [skin.place, skin.pose, skin.state, skin.owner, skin.tint, skin.rim, skin.flash, skin.line,
			skin.lastPlace, skin.lastPose, skin.lastState];
		if (skin.cut)
			pass.addShader(new HordeCut());
		if (body) {
			final surface = new HordeSurface();
			surface.painted = model.palette != null;
			surface.palette = model.palette;
			surface.picture = model.texture != null && model.texture != model.palette ? model.texture : models.white();
			pass.addShader(surface);
		}
		normals = body || effects ? new HordeNormals() : null;
		if (normals != null) {
			normals.bothSides = model.bothSides ? 1 : 0;
			normals.bumps = level == 0 ? model.normalMap : null;
			pass.addShader(normals);
		}
		glow = pass.getShader(HordeGlow);
		line = skin.outer ? pass.addShader(new HordeLine()) : null;
		calcBounds = false;
		posesAt(models.poses);
	}

	/** The picture of poses is another, or the model is somewhere else in it. */
	public function posesAt(poses:h3d.mat.Texture):Void {
		skin.poses = poses;
		skin.texel.set(1 / poses.width, 1 / poses.height);
		skin.firstColumn = model.column;
	}

	// 16 KB of numbers a call, 146 figures: what WebGL promises, and with Heaps' own 64 DirectX's compiler takes
	// four times as long for a shader
	override function getMaxElements():Int
		return 1024;

	/** Nothing in it yet. */
	public function open(horde:Horde):Void {
		instanceCount = 0;
		final motion = (kind == Body || kind == BodyCut) && horde.velocity;
		if (skin.velocity != motion) {
			skin.velocity = motion;
			shadersChanged = true;
		}
		if (normals != null && normals.bumps != null && normals.normalMap != horde.normalMaps) {
			normals.normalMap = horde.normalMaps;
			shadersChanged = true;
		}
		instanced.initBounds();
	}

	/** One more: its instance data, how far it reaches from its middle, how tall it is. */
	public function put(values:hxd.FloatBuffer, reach:Float, tall:Float):Void {
		if (instanceCount == 0) {
			begin();
			map();
		}
		instanced.bounds.addSpherePos(values[0], values[1], values[2] + tall * 0.5, reach);
		if (useHeaps) {
			// A custom material can add other per-instance parameters. Let MeshBatch
			// pack those itself, including per-object globals and non-Vec4 values.
			for (i in 0...slots.length) {
				final a = i * 4;
				slots[i].set(values[a], values[a + 1], values[a + 2], values[a + 3]);
			}
			emitInstance();
			return;
		}
		for (one in mapped) {
			final data = one.data;
			final size = data.paramsCount * 4;
			final start = size * instanceCount;
			if (start + size > data.data.length)
				data.data.grow(Std.int(Math.max(data.data.length * 2, start + size)));
			final into = data.data;
			final from = one.from, to = one.to;
			for (i in 0...from.length) {
				final a = from[i], b = start + to[i];
				into[b] = values[a];
				into[b + 1] = values[a + 1];
				into[b + 2] = values[a + 2];
				into[b + 3] = values[a + 3];
			}
		}
		instanceCount++;
	}

	public function close(horde:Horde, pixel:Float):Void {
		if (instanceCount == 0)
			return;
		needUpload = true;
		final g = glow, l = line;
		if (g != null) {
			g.burn.setColor(horde.burn);
			g.edge.setColor(horde.edge);
			g.edge.scale(horde.edgeAmount);
		}
		if (l != null) {
			l.pixel = pixel;
			l.behind = horde.outlineBehind;
		}
	}

	public function drawCalls():Int {
		if (instanceCount == 0)
			return 0;
		var n = 0;
		var p = dataPasses;
		while (p != null) {
			n += Math.ceil(instanceCount / p.maxInstance);
			p = p.next;
		}
		return n;
	}

	var lastMapping:Null<h3d.scene.MeshBatch.BatchData>;

	/** Where in what is sent to the card each of the shader's fours goes. */
	function map():Void {
		if (lastMapping == dataPasses)
			return;
		lastMapping = dataPasses;
		useHeaps = false;
		mapped = [];
		var p = dataPasses;
		while (p != null) {
			final from = [], to = [];
			var a = p.params;
			while (a != null) {
				final slot = a.perObjectGlobal == null && p.shaders[a.instance] == skin ? slots.indexOf(skin.getParamValue(a.index)) : -1;
				if (slot < 0) {
					useHeaps = true;
					return;
				}
				from.push(slot * 4);
				to.push(a.pos);
				a = a.next;
			}
			mapped.push({data: p, from: from, to: to});
			p = p.next;
		}
	}
}
