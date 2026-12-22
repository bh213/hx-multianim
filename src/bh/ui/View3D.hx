package bh.ui;

import bh.multianim.Extensions.DisposedWithSubtree;
import bh.multianim.MultiAnimBuilder;
import bh.multianim.Programmable3D;
import bh.multianim.Scene3D;

/**
	A 3D s3d of its own shown inside a 2D screen: drawn into a picture every frame, the picture a
	bitmap, so it slides, layers and clips with the rest of the screen, and a screen that owns one takes
	its 3D with it through a transition. The picture is as large as the screen's pixels it covers, and
	`sharpness` times that when the whole of it fits in `maxPicture`, which smooths its edges.

	```haxe
	final view = new bh.ui.View3D(1280, 720, root);
	view.show(builder.buildScene3D("menu"));      // its things, its look, its camera
	view.add(builder.buildProgrammable3D("knight"));   // or things of the game's own, with their pointer shapes and pins
	screen.addInteractives(view, "menu");         // what it shows takes the pointer: its `interactive` lines
	```

	In a `.manim` it is an element: `#backdrop view3d("menu", width: 1280, height: 720): 0, 0`, and
	`result.getView3D("backdrop")` gives this. The `interactive` lines of what it shows are then the
	screen's with the result's own (`screen.addInteractives(result)`), and stay so as the scene swaps
	a thing or a thing's line starts to hold: nothing is registered by hand. (A thing given by hand
	all the same, `screen.addInteractives(view.pointer.addThing(thing), "name")`, is the screen's
	under that name alone.)

	`s3d` is an `h3d.scene.Scene`: add what you like to it. With a scene shown, the scene's camera rig
	moves `s3d.camera` and the scene's look gives the background; with none, the camera and
	`background` are the game's to set.

	A view is a world apart from the game's: its things are heard from its own camera (`listener` for
	another) and lie on no ground but the one it is given (`ground`), whatever
	`Programmable3D.listener` and `Programmable3D.worldGround` are for the level behind it. A tween on
	one of its things (`TweenManager.tween3D`) ends when the view leaves its screen.
**/
class View3D extends h2d.Bitmap implements DisposedWithSubtree implements UIInteractiveSource {
	public final s3d:h3d.scene.Scene;

	/** What is behind everything (0xAARRGGBB; alpha 0 lets the 2D under the view show through). A shown
	 *  scene's look's `background` stands in its place. Black for a view made in code; a `.manim`'s
	 *  `view3d(…)` sets it to nothing (0), and to black with `clear: no`. */
	public var background:Int = 0xFF000000;

	/** How many times the screen's pixels it covers the picture is, when a picture that large fits in
	 *  `maxPicture` both ways; when it does not, the picture is the pixels it covers (nothing between:
	 *  a picture cut to fit is of an uneven size for its pixels, and blurred). Under 1 it is the game's
	 *  to draw less. */
	public var sharpness = 2.0;

	/** The most pixels a side the picture is. Only a view that covers more of the screen's pixels than
	 *  this is drawn smaller than them. */
	public var maxPicture = 4096;

	/** Drawn at the view's own size in pixels, whatever the screen's zoom, and not smoothed when it is
	 *  shown larger: a picture that sits with pixel art. `sharpness` is not read then. */
	public var pixelated(default, set) = false;

	/** Seconds of the scene for each of the screen's: 0 stops it. */
	public var speed = 1.0;

	/** The ground of what the view shows (`point name: ground`): null, as given, none, and such a point
	 *  is where it is written. `view.ground = Programmable3D.worldGround` asks for the game's. A shown
	 *  scene's own (`scene.ground`) and a thing's own stand in its place. */
	public var ground:Null<bh.multianim.World3D.Ground3D> = null;

	/** The camera what the view shows is heard from (`sounds(near:, far:)`): null, as given, the
	 *  view's own. A shown scene's own (`scene.listener`) stands in its place. */
	public var listener:Null<h3d.Camera> = null;

	/** The scene shown, or null. */
	public var scene(default, null):Null<Scene3D> = null;

	/** The layer over the picture that gives the pointer to the things' `interactive` lines. Made when
	 *  first asked for; `addThing` gives what a screen's `addInteractives` takes. */
	public var pointer(get, never):UIInteractives3D;

	/** The layer over the picture that keeps the things' `pin` lines over their points. */
	public var pins(get, never):Pins3D;

	public var viewWidth(default, null):Int;
	public var viewHeight(default, null):Int;

	/** The name of the scene a `.manim`'s `view3d(…)` shows, the import it is in when not the element's own
	 *  file, and the builder that made it (`MultiAnimBuilder.setView3D`); null for a scene shown from code. */
	public var sceneName(default, null):Null<String> = null;

	public var sceneImport(default, null):Null<String> = null;
	public var sceneBuilder(default, null):Null<MultiAnimBuilder> = null;

	var picture:Null<h3d.mat.Texture> = null;

	/** The picture's size as the frame before asked it: while the two differ the size is on its way to another. */
	var askedWidth = 0;

	var askedHeight = 0;

	/** Where in the picture, in the view's pixels, the view's own place is: 0, 0 for a view placed by its
	 *  corner (`ModelView3D` is placed by what it shows). */
	var originX = 0.0;

	var originY = 0.0;
	var pointerLayer:Null<UIInteractives3D> = null;
	var pinsLayer:Null<Pins3D> = null;

	/** The things given by `add`. */
	final added:Array<Programmable3D> = [];

	/** What the view listens to each thing given by `add` with, in the order of `added`. */
	final addedWatch:Array<Watched3D> = [];

	/** The same for its scene's things, as the scene had them when last read. */
	final sceneWatch:Array<Watched3D> = [];

	/** The pins layer has the scene's things as they are now. */
	var scenePinned = false;

	/** The things whose `interactive` lines the view gave its pointer layer. */
	var pointed:Array<Programmable3D> = [];

	final rebuildListeners:Array<Void -> Void> = [];

	/** Told when the interactives of what the view shows are others than before (a thing swapped, a
	 *  line that starts to hold): the builder sets it for a `view3d(…)` element, to tell the screen
	 *  with the result's own. Code listens with `addRebuildListener`. */
	public dynamic function onInteractivesChanged():Void {}

	public function new(width:Int, height:Int, ?parent:h2d.Object) {
		super(null, parent);
		viewWidth = width;
		viewHeight = height;
		smooth = true;
		s3d = new ViewScene3D(this);
		s3d.camera.up.set(0, 0, 1);
		s3d.camera.fovY = 45;
		s3d.camera.zNear = 0.1;
		s3d.camera.zFar = 500;
		s3d.camera.pos.set(6, 6, 4);
		s3d.camera.target.set(0, 0, 0);
	}

	function get_pointer():UIInteractives3D {
		var layer = pointerLayer;
		if (layer == null) {
			layer = new UIInteractives3D(s3d.camera, viewWidth, viewHeight, this);
			layer.setPosition(-originX, -originY);
			layer.onOwnChange = interactivesChanged;
			pointerLayer = layer;
		}
		return layer;
	}

	/** The things whose `interactive` lines the view gives the pointer are those it shows now: its
	 *  scene's, and the ones added. */
	function pointThings():Void {
		final wanted:Array<Programmable3D> = [];
		final now = scene;
		if (now != null)
			for (t in now.programmables())
				if (t.hasInteractives())
					wanted.push(t);
		for (t in added)
			if (t.hasInteractives() && wanted.indexOf(t) < 0)
				wanted.push(t);
		if (wanted.length == 0 && pointed.length == 0)
			return;
		final layer = pointer;
		var changed = false;
		for (t in pointed)
			if (wanted.indexOf(t) < 0 && layer.disown(t))
				changed = true;
		for (t in wanted)
			if (layer.own(t))
				changed = true;
		pointed = wanted;
		if (changed)
			interactivesChanged();
	}

	/** Counts a thing among those added, gives it to the pins layer when it has pins (or the layer is
	 *  there), and listens to it: read again, it may have a pin or an `interactive` line it had not. */
	function keepAdded(thing:Programmable3D):Void {
		final pinned = pinsLayer != null || thing.hasPins();
		if (pinned)
			pins.addThing(thing);
		final at = added.indexOf(thing);
		if (at >= 0) {
			if (pinned)
				addedWatch[at].pinned = true;
			return;
		}
		added.push(thing);
		addedWatch.push(watch(thing, false, pinned));
	}

	/** The other half of `keepAdded` (its pins are the caller's to take off). */
	function dropAdded(thing:Programmable3D):Void {
		final at = added.indexOf(thing);
		if (at < 0)
			return;
		thing.removeRebuildListener(addedWatch[at].read);
		added.splice(at, 1);
		addedWatch.splice(at, 1);
	}

	function watch(thing:Programmable3D, ofScene:Bool, pinned:Bool):Watched3D {
		final w = new Watched3D(thing, ofScene, pinned);
		w.read = () -> thingRead(w);
		thing.addRebuildListener(w.read);
		return w;
	}

	/** Listens to the scene's things as they are now. Nothing is done while they are the same ones. */
	function watchScene(things:Array<Programmable3D>):Void {
		var same = things.length == sceneWatch.length;
		if (same)
			for (i in 0...things.length)
				if (things[i] != sceneWatch[i].thing) {
					same = false;
					break;
				}
		if (same)
			return;
		for (w in sceneWatch)
			w.thing.removeRebuildListener(w.read);
		sceneWatch.resize(0);
		for (t in things)
			sceneWatch.push(watch(t, true, false));
	}

	/** A thing the view shows was read again (a parameter set, a reload): what it has now and had not
	 *  is given where it goes. A pin (its own, or of what is attached to it): the thing to the pins
	 *  layer, which from then on asks it each frame. An `interactive` line where its block had none,
	 *  or none where it had some: to the pointer. Once it has both, nothing is looked for. */
	function thingRead(w:Watched3D):Void {
		if (w.ofScene) {
			if (!scenePinned && w.thing.hasPins()) {
				final now = scene;
				if (now != null) {
					scenePinned = true;
					pins.setSceneThings(now.programmables());
				}
			}
		} else if (!w.pinned && w.thing.hasPins()) {
			w.pinned = true;
			pins.addThing(w.thing);
		}
		final interactive = w.thing.hasInteractives();
		if (interactive != w.interactive) {
			w.interactive = interactive;
			pointThings();
		}
	}

	function interactivesChanged():Void {
		for (fn in rebuildListeners.copy())
			fn();
		onInteractivesChanged();
	}

	// ---- UIInteractiveSource: `screen.addInteractives(view, prefix)` for a view made in code ----

	/** The `interactive` lines of what the view shows, as a screen takes them: its scene's things' and
	 *  those of the things added, but for one given by hand (`pointer.addThing`). */
	public function getInteractives():Array<bh.base.MAObject> {
		final layer = pointerLayer;
		return layer != null ? layer.ownInteractives() : [];
	}

	public var isIncremental(get, never):Bool;

	inline function get_isIncremental():Bool
		return true;

	public function addRebuildListener(fn:Void -> Void):Void {
		rebuildListeners.push(fn);
	}

	public function removeRebuildListener(fn:Void -> Void):Void {
		rebuildListeners.remove(fn);
	}

	/** A parameter of the scene shown. (A parameter an `interactive` line names, by `autoStatus` or
	 *  `bind`, is its thing's, and is set there.) */
	public function setParameter(name:String, value:Dynamic):Void {
		final now = scene;
		if (now == null)
			throw 'view3d: it shows no scene, so it has no parameter "' + name + '"';
		now.setParameter(name, value);
	}

	public function hasParameter(name:String):Bool {
		final now = scene;
		return now != null && now.hasParameter(name);
	}

	public function acceptsParameterValue(name:String, value:Dynamic):Bool {
		return hasParameter(name);
	}

	function get_pins():Pins3D {
		var layer = pinsLayer;
		if (layer == null) {
			layer = new Pins3D(s3d.camera, viewWidth, viewHeight, this);
			layer.setPosition(-originX, -originY);
			pinsLayer = layer;
		}
		return layer;
	}

	/** Another size, in the screen's pixels: the picture is made again at the next frame, and the pointer's
	 *  and the pins' layers follow. */
	public function resize(width:Int, height:Int):Void {
		if (width == viewWidth && height == viewHeight)
			return;
		viewWidth = width;
		viewHeight = height;
		final t = tile;
		if (t != null)
			t.scaleToSize(width, height);
		final p = pointerLayer;
		if (p != null) {
			p.viewWidth = width;
			p.viewHeight = height;
		}
		final n = pinsLayer;
		if (n != null) {
			n.viewWidth = width;
			n.viewHeight = height;
		}
	}

	/** Where it is and how large is the view's from the start, before its picture is first drawn: what
	 *  asks where an element is (a screen's bounds, a layout) is answered the same on any frame. */
	override function getBoundsRec(relativeTo:h2d.Object, out:h2d.col.Bounds, forSize:Bool) {
		super.getBoundsRec(relativeTo, out, forSize);
		if (tile == null)
			addBounds(relativeTo, out, -originX, -originY, viewWidth, viewHeight);
	}

	function set_pixelated(on:Bool):Bool {
		smooth = !on;
		return pixelated = on;
	}

	/** The picture's own place in the view's pixels (`originX`, `originY`): the picture and the layers over it
	 *  are moved so that place is the view's. */
	function setOrigin(x:Float, y:Float):Void {
		originX = x;
		originY = y;
		final t = tile;
		if (t != null) {
			t.dx = -x;
			t.dy = -y;
		}
		final p = pointerLayer;
		if (p != null)
			p.setPosition(-x, -y);
		final n = pinsLayer;
		if (n != null)
			n.setPosition(-x, -y);
	}

	/** `show` for a scene a `.manim`'s `view3d(…)` names: what it was named and who built it are kept. */
	public function showFrom(next:Scene3D, name:String, externalRef:Null<String>, builder:MultiAnimBuilder):Void {
		show(next);
		sceneName = name;
		sceneImport = externalRef;
		sceneBuilder = builder;
	}

	/** Shows a scene in place of the one shown (null: none). Its things' pins are kept over them. */
	public function show(next:Null<Scene3D>):Void {
		final was = scene;
		sceneName = null;
		sceneImport = null;
		sceneBuilder = null;
		if (was == next)
			return;
		if (was != null) {
			was.removeRebuildListener(sceneRead);
			was.remove();
		}
		scene = next;
		if (next != null) {
			next.addTo(s3d);
			next.addRebuildListener(sceneRead);
			final rig = next.camera;
			if (rig != null)
				rig.snap();
		}
		sceneRead();
	}

	/** The pins of the scene's things as they stand now. */
	function sceneRead():Void {
		final layer = pinsLayer;
		final now = scene;
		final things = now != null ? now.programmables() : [];
		var any = layer != null;
		if (!any)
			for (t in things)
				if (t.hasPins())
					any = true;
		if (any)
			pins.setSceneThings(things);
		scenePinned = any;
		watchScene(things);
		pointThings();
	}

	/** Adds a thing of the game's own to `s3d`, with its pins and its `interactive` lines. */
	public function add(thing:Programmable3D):Void {
		s3d.addChild(thing);
		keepAdded(thing);
		pointThings();
	}

	/** Takes a thing out of `s3d`, and its pins off the picture: the other half of `add`. (After
	 *  `thing.remove()` alone the view keeps the thing's pins, hidden, for when it is put back.) */
	public function removeThing(thing:Programmable3D):Void {
		if (thing.parent == s3d)
			thing.remove();
		final layer = pinsLayer;
		if (layer != null)
			layer.removeThing(thing);
		dropAdded(thing);
		pointThings();
	}

	override function sync(ctx:h2d.RenderContext) {
		final onScreen = getScene();
		if (onScreen != null && shown())
			draw3D(ctx, onScreen);
		super.sync(ctx);
	}

	/** False when the view is hidden, or anything it is under is: its scene is not drawn then, and
	 *  stands still. */
	function shown():Bool {
		var o:h2d.Object = this;
		while (o != null) {
			if (!o.visible)
				return false;
			o = o.parent;
		}
		return true;
	}

	function draw3D(ctx:h2d.RenderContext, onScreen:h2d.Scene):Void {
		// the pixels this view covers: its own scale and its parents', and the 2D scene's zoom
		final zoom = Math.sqrt(matA * matA + matB * matB) * onScreen.viewportScaleX;
		var k = pixelated ? 1.0 : zoom * sharpness;
		// the sharper picture only when the whole of it fits: else the screen's pixels, never fewer
		if (!pixelated && sharpness > 1 && (viewWidth * k > maxPicture || viewHeight * k > maxPicture))
			k = zoom;
		if (!(k > 0))
			k = 1;
		// only a view that covers more pixels than a picture may have is drawn smaller than them
		if (viewWidth * k > maxPicture)
			k = maxPicture / viewWidth;
		if (viewHeight * k > maxPicture)
			k = maxPicture / viewHeight;
		final w = Std.int(Math.max(16, Math.round(viewWidth * k)));
		final h = Std.int(Math.max(16, Math.round(viewHeight * k)));
		// a size on its way to another (a scale that is tweened, a window pulled wider): the picture is
		// kept while it is no smaller than asked, no more than twice it and of the same shape, and a
		// new one is made a quarter larger than asked, so that one is made now and then and not one a
		// frame. At rest it is as large as asked.
		final moving = !pixelated && (w != askedWidth || h != askedHeight);
		askedWidth = w;
		askedHeight = h;
		var into = picture;
		if (into != null && into.isDisposed())
			into = null;
		var kept = into != null && into.width == w && into.height == h;
		if (!kept && moving && into != null)
			kept = into.width >= w && into.height >= h && into.width <= w * 2 && into.height <= h * 2
				&& Math.abs(into.width * h - into.height * w) <= into.width + into.height;
		if (into == null || !kept) {
			var pw = w, ph = h;
			if (moving && into != null) {
				// one factor for both sides: with less room one way than the other (near `maxPicture`),
				// the picture would be of another shape than the view
				final f = Math.max(1, Math.min(1.25, Math.min(maxPicture / w, maxPicture / h)));
				pw = Math.round(w * f);
				ph = Math.round(h * f);
			}
			disposePicture();
			into = new h3d.mat.Texture(pw, ph, [Target]);
			into.depthBuffer = new h3d.mat.Texture(pw, ph, Depth24Stencil8);
			picture = into;
			tile = h2d.Tile.fromTexture(into);
			tile.scaleToSize(viewWidth, viewHeight);
			tile.dx = -originX;
			tile.dy = -originY;
		}

		final dt = ctx.elapsedTime * speed;
		// the picture's shape, before the camera's block is read: Heaps sets it only as it draws, so an
		// `ortho` camera would be a frame behind (and in its first frame as wide as the window is)
		s3d.camera.screenRatio = into.width / into.height;
		beforeDraw(dt);
		var clear = background;
		final now = scene;
		if (now != null) {
			now.update(dt, s3d.camera);
			final look = now.look;
			final back = look != null ? look.background : null;
			if (back != null)
				clear = 0xFF000000 | back;
		}
		s3d.setElapsedTime(dt);
		// a view back in its screen: what is in its scene is told so before the picture is drawn into (a
		// thing draws its `texture: drawn(…)` again then, into a target of its own)
		@:privateAccess if (!s3d.allocated)
			s3d.onAdd();
		final engine = ctx.engine;
		engine.pushTarget(into);
		engine.clear(clear, 1);
		s3d.render(engine);
		engine.popTarget();
	}

	/** Before the picture is drawn, every frame it is: for a view that sets its own camera (`ModelView3D`). */
	function beforeDraw(dt:Float):Void {}

	function disposePicture():Void {
		final old = picture;
		if (old != null) {
			if (old.depthBuffer != null)
				old.depthBuffer.dispose();
			old.dispose();
		}
		picture = null;
	}

	override function onRemove() {
		super.onRemove();
		disposePicture();
		tile = null;
		// `s3d` leaves with the view, as a 2D object's does: what is in it frees what it holds on
		// the GPU and is no longer read again by a hot reload (`Live3D`); drawn again, it is back
		@:privateAccess if (s3d.allocated)
			s3d.onRemove();
		// and what its scene draws into on the way (its shadow's maps, megabytes a view): a screen of
		// views that is gone keeps none of them, and they are made again when the view is drawn again
		@:privateAccess s3d.ctx.textures.dispose();
	}

	/** Frees `s3d` and everything in it: call when the view is no longer wanted. What it showed goes on
	 *  without it: a thing of the game's own tells the view no more, nor the view its screen. */
	public function dispose():Void {
		remove();
		letGo();
		disposePicture();
		s3d.dispose();
	}

	/** `dispose`, for the builder: the subtree this is in is built again and this view is gone for good. */
	public function disposeWithSubtree():Void {
		letGo();
		disposePicture();
		s3d.dispose();
	}

	/** What the view listens to, and what listens to it, no more: its scene, the things it shows,
	 *  those whose `interactive` lines it gave the pointer, and its scene's look off `s3d`. */
	function letGo():Void {
		final now = scene;
		if (now != null) {
			now.removeRebuildListener(sceneRead);
			final lit = now.look;
			if (lit != null)
				lit.removeFrom(s3d);
		}
		final layer = pointerLayer;
		if (layer != null)
			layer.letGo();
		pointed = [];
		for (w in addedWatch)
			w.thing.removeRebuildListener(w.read);
		for (w in sceneWatch)
			w.thing.removeRebuildListener(w.read);
		added.resize(0);
		addedWatch.resize(0);
		sceneWatch.resize(0);
		rebuildListeners.resize(0);
	}

	/** The view of a named `view3d(…)`, of several objects (one an `@()` arm, an iteration): the one drawn
	 *  under `root`, else the first that is in `root`'s tree, else the first. */
	public static function drawnOf(objects:Array<h2d.Object>, ?root:h2d.Object):Null<View3D> {
		var first:Null<View3D> = null;
		var inTree:Null<View3D> = null;
		for (o in objects)
			if (o is View3D) {
				final v:View3D = cast o;
				if (first == null)
					first = v;
				if (root == null) {
					if (v.parent != null)
						return v;
				} else if (bh.multianim.LiveProgrammable.LiveProgrammableTools.isDrawnUnder(v, root))
					return v;
				else if (inTree == null && bh.multianim.LiveProgrammable.LiveProgrammableTools.isAttachedTo(v, root))
					inTree = v;
			}
		return inTree ?? first;
	}
}

/** A view's scene: answers what is in it with the view's ground and listener, and whether the view is
 *  in a screen (`World3D`). */
private class ViewScene3D extends h3d.scene.Scene implements bh.multianim.World3D {
	final view:View3D;

	public function new(view:View3D) {
		super();
		this.view = view;
	}

	public function groundOfWorld():Null<bh.multianim.World3D.Ground3D> {
		return view.ground;
	}

	public function listenerOfWorld():Null<h3d.Camera> {
		return view.listener;
	}

	public function isWorldApart():Bool {
		return true;
	}

	public function isWorldShown():Bool {
		return view.getScene() != null;
	}
}

/** A thing a `View3D` shows, and what the view knows of it: told when it is read again, the view
 *  gives its pins layer and its pointer what the thing has gained. */
private class Watched3D {
	public final thing:Programmable3D;

	/** One of the view's scene's things, not one given by `add`. */
	public final ofScene:Bool;

	/** The pins layer has it (a thing given by `add`; a scene's are given together). */
	public var pinned:Bool;

	/** Its block had an `interactive` line when last read. */
	public var interactive:Bool;

	/** What listens to the thing. */
	public var read:Void -> Void = () -> {};

	public function new(thing:Programmable3D, ofScene:Bool, pinned:Bool) {
		this.thing = thing;
		this.ofScene = ofScene;
		this.pinned = pinned;
		this.interactive = thing.hasInteractives();
	}
}
