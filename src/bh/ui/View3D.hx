package bh.ui;

import bh.multianim.Extensions.DisposedWithSubtree;
import bh.multianim.MultiAnimBuilder;
import bh.multianim.Programmable3D;
import bh.multianim.Scene3D;

/**
	A 3D s3d of its own shown inside a 2D screen: drawn into a picture every frame, the picture a
	bitmap, so it slides, layers and clips with the rest of the screen, and a screen that owns one takes
	its 3D with it through a transition. The picture is as large as the pixels it covers, and `sharpness`
	times that when there is room, which smooths its edges.

	```haxe
	final view = new bh.ui.View3D(1280, 720, root);
	view.show(builder.buildScene3D("menu"));      // its things, its look, its camera
	view.add(builder.buildProgrammable3D("knight"));   // or things of the game's own, with their pointer shapes and pins
	screen.addInteractives(view.pointer.addThing(knight));   // (add does not know the screen)
	```

	In a `.manim` it is an element: `#backdrop view3d("menu", width: 1280, height: 720): 0, 0`, and
	`result.getView3D("backdrop")` gives this.

	`s3d` is an `h3d.scene.Scene`: add what you like to it. With a scene shown, the scene's camera rig
	moves `s3d.camera` and the scene's look gives the background; with none, the camera and
	`background` are the game's to set.
**/
class View3D extends h2d.Bitmap implements DisposedWithSubtree {
	public final s3d:h3d.scene.Scene;

	/** What is behind everything (0xAARRGGBB; alpha 0 lets the 2D under the view show through). A shown
	 *  scene's look's `background` stands in its place. */
	public var background:Int = 0xFF000000;

	/** How many times the pixels it covers the picture is, up to `maxPicture` a side. */
	public var sharpness = 2.0;

	public var maxPicture = 2048;

	/** Seconds of the scene for each of the screen's: 0 stops it. */
	public var speed = 1.0;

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
	var pointerLayer:Null<UIInteractives3D> = null;
	var pinsLayer:Null<Pins3D> = null;

	public function new(width:Int, height:Int, ?parent:h2d.Object) {
		super(null, parent);
		viewWidth = width;
		viewHeight = height;
		smooth = true;
		s3d = new h3d.scene.Scene();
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
			pointerLayer = layer;
		}
		return layer;
	}

	function get_pins():Pins3D {
		var layer = pinsLayer;
		if (layer == null) {
			layer = new Pins3D(s3d.camera, viewWidth, viewHeight, this);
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
	}

	/** Adds a thing of the game's own to `s3d`, with its pins. */
	public function add(thing:Programmable3D):Void {
		s3d.addChild(thing);
		if (pinsLayer != null || thing.hasPins())
			pins.addThing(thing);
	}

	override function sync(ctx:h2d.RenderContext) {
		final onScreen = getScene();
		if (onScreen != null && visible)
			draw3D(ctx, onScreen);
		super.sync(ctx);
	}

	function draw3D(ctx:h2d.RenderContext, onScreen:h2d.Scene):Void {
		// the pixels this view covers: its own scale and its parents', and the 2D scene's zoom
		final zoom = Math.sqrt(matA * matA + matB * matB) * onScreen.viewportScaleX;
		var k = zoom * sharpness;
		if (!(k > 0))
			k = 1;
		if (viewWidth * k > maxPicture)
			k = maxPicture / viewWidth;
		if (viewHeight * k > maxPicture)
			k = maxPicture / viewHeight;
		final w = Std.int(Math.max(16, Math.round(viewWidth * k)));
		final h = Std.int(Math.max(16, Math.round(viewHeight * k)));
		var into = picture;
		if (into == null || into.width != w || into.height != h || into.isDisposed()) {
			disposePicture();
			into = new h3d.mat.Texture(w, h, [Target]);
			into.depthBuffer = new h3d.mat.Texture(w, h, Depth24Stencil8);
			picture = into;
			tile = h2d.Tile.fromTexture(into);
			tile.scaleToSize(viewWidth, viewHeight);
		}

		final dt = ctx.elapsedTime * speed;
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
		final engine = ctx.engine;
		engine.pushTarget(into);
		engine.clear(clear, 1);
		s3d.render(engine);
		engine.popTarget();
	}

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
	}

	/** Frees `s3d` and everything in it: call when the view is no longer wanted. */
	public function dispose():Void {
		remove();
		disposePicture();
		s3d.dispose();
	}

	/** `dispose`, for the builder: the subtree this is in is built again and this view is gone for good. */
	public function disposeWithSubtree():Void {
		disposePicture();
		s3d.dispose();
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
