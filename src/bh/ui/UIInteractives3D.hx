package bh.ui;

import bh.base.MAObject;
import bh.multianim.Programmable3D;
import bh.multianim.Programmable3D.Interactive3D;

/**
	The `interactive` lines of 3D things, given to a screen as any interactive: the one under the pointer
	is found by a ray from the camera through the pointer, and the nearest thing met takes it (of its
	shapes the ray goes through, a written one, `box` or `sphere`, before the model's own; of two
	written ones the nearer, and where they overlap the one written last).

	An `h2d.Object` laid exactly over the picture of the 3D scene: its own (0, 0) is the picture's top
	left, `viewWidth` by `viewHeight` its size in its own pixels. Each 3D interactive has a rectangle in
	it, the one round its shape as drawn, so whatever reads an interactive's place (a gamepad's
	highlight, a tooltip, the DevBridge) reads it as it reads a 2D one's; the pointer is tested by the
	ray, never by the rectangle. What is drawn over the layer in 2D (a button of the HUD) is over the
	3D things for the pointer too.

	```haxe
	final picks = new UIInteractives3D(s3d.camera, s2d.width, s2d.height);
	addObjectToLayer(picks);
	addInteractives(picks.addThing(crate), "crate.3");   // its events: UIInteractiveEvent(UIClick, "crate.3.lid", …)
	```

	`bind => "status"` and `autoStatus => "status"` set the thing's own parameter, as they set a 2D
	programmable's: a thing glows under the pointer with one `@(status => hover) shader …` line.

	A thing takes the pointer while it is in a scene and shown. `allows` leaves out what the game says
	is out of reach or behind scenery; `rayAt` gives another ray than the pointer's (the middle of the
	view, for a game that holds the pointer to look around).

	A `bh.ui.View3D` has a layer of its own (`view.pointer`) and gives it the things it shows itself:
	they are the screen's with the result the view is an element of (`addInteractives(result)`), or
	with the view (`addInteractives(view)`, for one made in code). A thing given by hand with
	`addThing` is the caller's to register, and is left out of those.
**/
class UIInteractives3D extends h2d.Object {
	/** The camera the 3D picture is drawn with. */
	public var camera:h3d.Camera;

	/** The picture's size, in this object's own pixels. */
	public var viewWidth:Float;
	public var viewHeight:Float;

	/** The layers ever made: what lists a result's interactives looks for layers only when there is one. */
	public static var made(default, null) = 0;

	final sources:Array<UIInteractives3DSource> = [];
	var stamp = 0;

	/** Told when what `ownInteractives` gives is not what it gave before: the view the layer is of
	 *  tells the screen. */
	@:allow(bh.ui.View3D)
	var onOwnChange:Null<Void -> Void> = null;

	// the last answer, kept while nothing moved: every interactive is asked about the same point
	var askedX = Math.NaN;
	var askedY = Math.NaN;
	var askedStamp = -1;
	var askedFrame = -1;
	var answer:Null<Interactive3D> = null;

	/** How far along the ray the last interactive found was (`pick`), in the world's units. */
	public var pickedDistance(default, null):Float = -1;

	public function new(camera:h3d.Camera, viewWidth:Float, viewHeight:Float, ?parent:h2d.Object) {
		super(parent);
		this.camera = camera;
		this.viewWidth = viewWidth;
		this.viewHeight = viewHeight;
		made++;
	}

	/** The ray of the world through a point of the picture (in this object's pixels), or null for none:
	 *  the camera's own through that point, and none outside the picture. A game that holds the pointer
	 *  gives the ray through the picture's middle whatever the point. */
	public dynamic function rayAt(x:Float, y:Float):Null<h3d.col.Ray> {
		if (x < 0 || y < 0 || x > viewWidth || y > viewHeight)
			return null;
		return camera.rayFromScreen(x, y, Std.int(viewWidth), Std.int(viewHeight));
	}

	/** Whether an interactive the ray meets `distance` along it may take the pointer: false for what is
	 *  out of reach, or behind scenery the game knows of. The nearest one allowed takes it. */
	public dynamic function allows(hit:Interactive3D, ray:h3d.col.Ray, distance:Float):Bool {
		return true;
	}

	/** The interactives of one thing, to give a screen (`addInteractives(picks.addThing(thing), prefix)`).
	 *  The same source when the thing was added before. The thing is the caller's to register from
	 *  here on: one a view gave its layer itself is no longer among the view's (`ownInteractives`),
	 *  so that it is not the screen's twice. */
	public function addThing(thing:Programmable3D):UIInteractives3DSource {
		for (s in sources)
			if (s.thing == thing) {
				if (!s.byHand) {
					@:privateAccess s.byHand = true;
					ownChanged();
				}
				return s;
			}
		final source = @:privateAccess new UIInteractives3DSource(this, thing, true);
		sources.push(source);
		stamp++;
		return source;
	}

	/** Takes a thing's interactives out. The screen that registered them drops them too
	 *  (`removeInteractives(prefix)`); a thing only hidden, or out of its scene, needs neither. */
	public function removeThing(thing:Programmable3D):Void {
		for (s in sources) {
			if (s.thing == thing) {
				sources.remove(s);
				@:privateAccess s.dispose();
				stamp++;
				if (!s.byHand)
					ownChanged();
				return;
			}
		}
	}

	/** A thing the layer's view shows: its interactives are the view's to give a screen. True when it
	 *  was not the layer's yet. One given by hand before stays the caller's. */
	@:allow(bh.ui.View3D)
	function own(thing:Programmable3D):Bool {
		for (s in sources)
			if (s.thing == thing)
				return false;
		sources.push(@:privateAccess new UIInteractives3DSource(this, thing, false));
		stamp++;
		return true;
	}

	/** A thing the layer's view shows no more. True when it was the view's (one given by hand is left). */
	@:allow(bh.ui.View3D)
	function disown(thing:Programmable3D):Bool {
		for (s in sources) {
			if (s.thing == thing) {
				if (s.byHand)
					return false;
				sources.remove(s);
				@:privateAccess s.dispose();
				stamp++;
				return true;
			}
		}
		return false;
	}

	/** Every thing's interactives out, the caller's too: the layer's view is gone, and hears none of
	 *  them again. */
	@:allow(bh.ui.View3D)
	function letGo():Void {
		for (s in sources)
			@:privateAccess s.dispose();
		sources.resize(0);
		stamp++;
	}

	function ownChanged():Void {
		final told = onOwnChange;
		if (told != null)
			told();
	}

	/** The interactives of the things the layer's view gave it, as a screen takes them: every one but
	 *  those of a thing given by hand (`addThing`). Added to `into` when given, each once. */
	public function ownInteractives(?into:Array<MAObject>):Array<MAObject> {
		final out = into != null ? into : [];
		for (s in sources) {
			if (s.byHand)
				continue;
			for (o in s.getInteractives())
				if (into == null || out.indexOf(o) < 0)
					out.push(o);
		}
		return out;
	}

	/** The source of the thing an interactive's object is of, or null when it is not this layer's: a
	 *  parameter set for the interactive (`autoStatus`, `bind`) is that thing's. */
	public function sourceOf(object:MAObject):Null<UIInteractives3DSource> {
		for (s in sources)
			if (@:privateAccess s.holds(object))
				return s;
		return null;
	}

	/** Adds to `out` the interactives of every view's layer under `root` (`ownInteractives`), each once. */
	public static function collectUnder(root:h2d.Object, out:Array<MAObject>):Void {
		if (Std.isOfType(root, UIInteractives3D)) {
			(cast root : UIInteractives3D).ownInteractives(out);
			return;
		}
		for (i in 0...root.numChildren)
			collectUnder(root.getChildAt(i), out);
	}

	/** The interactive a ray through a point of the picture meets, or null; `pickedDistance` says how
	 *  far along the ray it is. In this object's pixels. The nearest thing met takes the pointer. Of
	 *  that thing's shapes the ray goes through, a written one (`box(…)`, `sphere(…)`) is before the
	 *  model's own (`bounds`, `mesh`), wherever each is written: a head's sphere is the head, though
	 *  the body's box is met first. Of two written shapes one behind the other, the nearer takes it;
	 *  where they overlap along the ray (one inside the other, or run into each other), the one
	 *  written last, as the later of two 2D elements is on top. Of `bounds` and `mesh`, the one
	 *  written last. */
	public function pick(x:Float, y:Float):Null<Interactive3D> {
		pickedDistance = -1;
		final ray = rayAt(x, y);
		if (ray == null)
			return null;
		var best:Null<Interactive3D> = null;
		var bestThing = Math.POSITIVE_INFINITY;
		var bestDistance = -1.0;
		for (s in sources) {
			var nearest = Math.POSITIVE_INFINITY;
			// the thing's own choice: a written shape before the model's
			var took:Null<Interactive3D> = null;
			var tookDistance = -1.0;
			var tookLeaves = -1.0;
			var tookWritten = false;
			for (t in @:privateAccess s.current) {
				if (!t.isShown())
					continue;
				final d = t.rayDistance(ray);
				if (d < 0 || !allows(t, ray, d))
					continue;
				if (d < nearest)
					nearest = d;
				final written = !t.ofModel;
				// a later line takes it from an earlier one of its kind, but a written shape that begins
				// only after the one before it has ended: that one is in front of it
				if (took == null || (written && !tookWritten) || (written == tookWritten && (!written || d <= tookLeaves))) {
					took = t;
					tookDistance = d;
					tookLeaves = t.rayLeaves;
					tookWritten = written;
				}
			}
			if (took != null && nearest < bestThing) {
				best = took;
				bestThing = nearest;
				bestDistance = tookDistance;
			}
		}
		if (best != null)
			pickedDistance = bestDistance;
		return best;
	}

	/** The interactive under a point of the 2D scene: what each one's hit test asks. */
	function under(sceneX:Float, sceneY:Float):Null<Interactive3D> {
		final frame = hxd.Timer.frameCount;
		if (sceneX == askedX && sceneY == askedY && stamp == askedStamp && frame == askedFrame)
			return answer;
		final local = globalToLocal(new h2d.col.Point(sceneX, sceneY));
		answer = pick(local.x, local.y);
		askedX = sceneX;
		askedY = sceneY;
		askedStamp = stamp;
		askedFrame = frame;
		return answer;
	}

	/** Puts every interactive's rectangle round its shape as the camera sees it now. Done every frame
	 *  the layer is drawn; code that moves a thing or the camera and asks about the pointer before the
	 *  next frame calls it itself. */
	public function refresh():Void {
		stamp++;
		for (s in sources)
			@:privateAccess s.place();
	}

	override function sync(ctx:h2d.RenderContext) {
		refresh();
		super.sync(ctx);
	}

	/** The rectangle round an interactive's shape in the picture, or null when none of it is in view. */
	function rectOf(t:Interactive3D):Null<{x:Int, y:Int, w:Int, h:Int}> {
		final m = camera.m;
		var minX = Math.POSITIVE_INFINITY, minY = Math.POSITIVE_INFINITY;
		var maxX = Math.NEGATIVE_INFINITY, maxY = Math.NEGATIVE_INFINITY;
		var behind = 0;
		t.corners((x, y, z) -> {
			final w = x * m._14 + y * m._24 + z * m._34 + m._44;
			if (w <= 1e-6) {
				behind++;
				return;
			}
			final px = ((x * m._11 + y * m._21 + z * m._31 + m._41) / w + 1) * 0.5 * viewWidth;
			final py = (1 - (x * m._12 + y * m._22 + z * m._32 + m._42) / w) * 0.5 * viewHeight;
			if (px < minX) minX = px;
			if (px > maxX) maxX = px;
			if (py < minY) minY = py;
			if (py > maxY) maxY = py;
		});
		if (behind == 8)
			return null;
		if (behind > 0) {
			// partly behind the camera: its outline there is no rectangle, so the whole picture
			minX = 0;
			minY = 0;
			maxX = viewWidth;
			maxY = viewHeight;
		}
		if (minX < 0) minX = 0;
		if (minY < 0) minY = 0;
		if (maxX > viewWidth) maxX = viewWidth;
		if (maxY > viewHeight) maxY = viewHeight;
		if (maxX <= minX || maxY <= minY)
			return null;
		final x = Math.floor(minX), y = Math.floor(minY);
		return {x: x, y: y, w: Math.ceil(maxX) - x, h: Math.ceil(maxY) - y};
	}
}

/**
	One 3D thing's interactives as a screen takes them (`UIScreenBase.addInteractives`): each
	`interactive` line of the thing that holds is an object in the layer, and a parameter a screen's
	helper sets (`status`, by `bind` or `autoStatus`) is the thing's own.
**/
class UIInteractives3DSource implements UIInteractiveSource {
	public final thing:Programmable3D;

	/** Given to the layer by `addThing`, for its caller to register; false for a thing the layer's view
	 *  gave it, which the view gives the screen. */
	public var byHand(default, null):Bool;

	final layer:UIInteractives3D;
	final objects:Map<Interactive3D, MAObject> = new Map();
	final listeners:Array<Void -> Void> = [];
	var current:Array<Interactive3D> = [];

	function new(layer:UIInteractives3D, thing:Programmable3D, byHand:Bool) {
		this.layer = layer;
		this.thing = thing;
		this.byHand = byHand;
		thing.addRebuildListener(rebuilt);
		take();
		place();
	}

	function dispose():Void {
		thing.removeRebuildListener(rebuilt);
		for (o in objects)
			o.remove();
		objects.clear();
		current = [];
	}

	/** The thing's lines as they hold now. True when they are not the ones held before. */
	function take():Bool {
		final now = thing.interactives();
		var same = now.length == current.length;
		if (same)
			for (i in 0...now.length)
				if (now[i] != current[i]) {
					same = false;
					break;
				}
		if (same)
			return false;
		for (t in current) {
			if (now.indexOf(t) < 0) {
				final o = objects.get(t);
				if (o != null)
					o.remove();
				objects.remove(t);
			}
		}
		for (t in now) {
			if (objects.exists(t))
				continue;
			final o = new MAObject(MAInteractive(0, 0, t.id, t.metadata), false, layer);
			o.visible = false;
			final mine = t;
			o.hitTest = (x, y) -> @:privateAccess layer.under(x, y) == mine;
			objects.set(t, o);
		}
		current = now;
		return true;
	}

	function rebuilt():Void {
		@:privateAccess layer.stamp++;
		if (!take())
			return;
		place();
		for (fn in listeners.copy())
			fn();
		if (!byHand)
			@:privateAccess layer.ownChanged();
	}

	function holds(object:MAObject):Bool {
		for (o in objects)
			if (o == object)
				return true;
		return false;
	}

	/** Each object where its shape is drawn now; hidden while the shape is, or out of view. */
	function place():Void {
		if (current.length == 0)
			return;
		// the model's box as it is posed now, for `bounds` and `mesh`
		thing.refreshBounds();
		for (t in current) {
			final o = objects.get(t);
			if (o == null)
				continue;
			final rect = t.isShown() ? @:privateAccess layer.rectOf(t) : null;
			if (rect == null) {
				o.visible = false;
				continue;
			}
			o.visible = true;
			o.x = rect.x;
			o.y = rect.y;
			switch o.multiAnimType {
				case MAInteractive(w, h, _, _) if (w == rect.w && h == rect.h):
				default:
					o.multiAnimType = MAInteractive(rect.w, rect.h, t.id, t.metadata);
			}
		}
	}

	// ---- UIInteractiveSource ----

	public function getInteractives():Array<MAObject> {
		final out:Array<MAObject> = [];
		for (t in current) {
			final o = objects.get(t);
			if (o != null)
				out.push(o);
		}
		return out;
	}

	public var isIncremental(get, never):Bool;

	inline function get_isIncremental():Bool
		return true;

	public function addRebuildListener(fn:Void -> Void):Void {
		listeners.push(fn);
	}

	public function removeRebuildListener(fn:Void -> Void):Void {
		listeners.remove(fn);
	}

	public function setParameter(name:String, value:Dynamic):Void {
		thing.setParameter(name, value);
	}

	public function hasParameter(name:String):Bool {
		return thing.hasParameter(name);
	}

	public function acceptsParameterValue(name:String, value:Dynamic):Bool {
		return thing.acceptsParameterValue(name, value);
	}
}
