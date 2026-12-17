package bh.ui;

import bh.multianim.Look3D;
import bh.multianim.Programmable3D;

/** What a `model3d(…)` shows, as plain values: `kind` is `model` (`name` its file), `thing` (`name` a
 *  `programmable3d` of the file, `args` its parameters) or `shape` (`name` its kind, `sizes` its numbers,
 *  `color` 0xRRGGBB). `externalRef`: the import a `thing` is in, when it is not the file's. */
typedef Model3DShown = {
	kind:String,
	name:String,
	?externalRef:Null<String>,
	?args:Map<String, Dynamic>,
	?sizes:Array<Float>,
	?color:Null<Int>,
};

/** A `model3d(…)`'s settings, as plain values; what is not given is as when not written. */
typedef Model3DSettings = {
	?size:Null<Float>,
	?pixelsPerUnit:Null<Float>,
	?turn:Float,
	?tilt:Float,
	?roll:Float,
	?pitch:Float,
	?look:Null<String>,
	?pixels:Bool,
	?pad:Null<Float>,
	?center:Bool,
	?speed:Null<Float>,
};

/**
	One 3D thing shown in a 2D screen at a size given in pixels: a model, a shape or a `programmable3d`,
	seen with no perspective and nothing behind it, so it sits among sprites as a sprite does. A
	`View3D` whose camera, light and picture are worked out from the thing.

	In a `.manim` it is an element, and `result.getModel3D("plane")` gives this:

	```manim
	#plane model3d("planes/bomber.glb", size: 96, pitch: $climb, roll: $bank): 200, 120
	```

	From code:

	```haxe
	final plane = new bh.ui.ModelView3D(root);
	plane.setThing(loader.loadModel("planes/bomber.glb").makeObject(), "bomber");
	plane.fit(96);            // its longest side is 96 pixels
	plane.pitch = climb;      // every frame, if it likes
	```

	**Its size.** `fit` measures the thing and takes so many pixels for one of its units (`pixelsPerUnit`): by
	`size`, the pixels its longest side is, or by `pixelsPerUnit` itself, which gives several models one scale.
	Turning it never changes that. What is measured is the box round the thing as it stands when `fit`
	is called; for a `programmable3d` of a `.manim` element, the box round it as its block builds it
	with no parameter given, so one block is one size whatever its parameters are (a sword in its hand
	or a `scale: 2` under a parameter is drawn larger, not fitted smaller).

	**Its picture and its room.** The picture is a square large enough for the thing turned any way,
	with the thing's origin in its middle, and the element's place is that origin (`center`: the middle
	of the measured box in place of the origin). Among 2D things (a flow, `getBounds`) it takes less
	than its picture: the square its longest side makes, round the middle of the measured box, the same
	however it is turned. The picture may draw past that.

	**How it is seen.** As a sprite that faces right: from its side, its nose (its +x, the way a thing
	faces everywhere in the engine, and a glTF model's front) to the screen's right and its up (z) up.
	`turn` turns it round its up, its nose towards the viewer; `pitch` lifts its nose; `roll` banks it
	round its nose, its right wing down. They are read from the thing outwards (roll, then pitch, then
	turn), so a plane rolls round its own nose whichever way it heads. `tilt` raises the camera: 0 is
	level and 90 is from straight above, with the nose still to the right. All four are degrees and may
	be set every frame.

	**Its light.** With no `look`, a light from over the viewer's left shoulder and an even light from
	everywhere, the same however the camera is tilted. `setLook` puts a `look` of a `.manim` in its place;
	its sun then stays where the look says while the thing turns under it. The look's background, sky and
	fog are for scenes: nothing is ever drawn behind the thing, or over it. A shadow is drawn only under
	a look that has a `shadows` line (the thing's own, on itself: there is nothing else for it to fall on).
**/
class ModelView3D extends View3D {
	/** What is shown, or null. */
	public var thing(default, null):Null<h3d.scene.Object> = null;

	/** What `setThing` was told the thing is: a file's name, a block's. The builder reads it to leave a
	 *  thing that is still the one wanted as it is. */
	public var thingKey(default, null):Null<String> = null;

	/** The thing as a `programmable3d`, or null when it is a model's own object or a shape. */
	public var programmable(get, never):Null<Programmable3D>;

	/** Degrees round the thing's up: its nose from the screen's right towards the viewer. */
	public var turn = 0.0;

	/** Degrees its nose is lifted. */
	public var pitch = 0.0;

	/** Degrees it is banked round its nose, its right wing down. */
	public var roll = 0.0;

	/** Degrees the camera is raised: 0 level, 90 from above. */
	public var tilt = 0.0;

	/** The pixels one unit of the thing is, as `fit` left it. */
	public var pixelsPerUnit(default, null) = 1.0;

	/** The look that lights it, or null for the light of its own. */
	public var look(default, null):Null<Look3D> = null;

	/** The name `setLook` was given with the look, for the builder. */
	public var lookKey(default, null):Null<String> = null;

	/** What `fit` was last given, as a text: the builder fits again only when it is given something else. */
	public var fitted(default, null):String = "";

	final holder:h3d.scene.Object;
	final seat:h3d.scene.Object;
	var ownLight:Null<h3d.scene.fwd.DirLight> = null;

	/** How far from its place the thing reaches, turned any way, in its units. */
	var reach = 1.0;

	/** The middle of the box it was measured by, in its units, and whether that is the element's place. */
	var midX = 0.0;

	var midY = 0.0;
	var midZ = 0.0;
	var centred = false;

	/** The pixels of room round the thing in its picture (`pad`). */
	var room = 2.0;

	/** The side of the square it takes among 2D things, in pixels. */
	var boxSide = 0.0;

	/** In a flow: its properties there, and the padding given to it for the room before the element's place. */
	var flowProps:Null<h2d.Flow.FlowProperties> = null;

	var flowLeft = 0;
	var flowTop = 0;

	// which way Heaps turns round an axis, for a lifted nose and a right wing down
	static inline final PITCH_SIGN = -1.0;
	static inline final ROLL_SIGN = -1.0;
	static inline final OWN_AMBIENT = 0.5;
	static inline final OWN_LIGHT = 0.62;

	public function new(?parent:h2d.Object) {
		super(16, 16, parent);
		background = 0x00000000;
		holder = new h3d.scene.Object(s3d);
		seat = new h3d.scene.Object(holder);
		noShadow();
		lightAlone();
	}

	function get_programmable():Null<Programmable3D> {
		final t = thing;
		return t != null ? Std.downcast(t, Programmable3D) : null;
	}

	/** Shows a thing in place of the one shown (which is removed; null: nothing). `key` is kept as
	 *  `thingKey`. Call `fit` after: the picture is still the size the last thing wanted. */
	public function setThing(next:Null<h3d.scene.Object>, ?key:String):Void {
		final was = thing;
		if (was != next && was != null) {
			final gone = Std.downcast(was, Programmable3D);
			if (gone != null) {
				if (pinsLayer != null)
					pins.removeThing(gone);
				added.remove(gone);
				// (one given the pointer by hand goes with the thing too)
				if (pointerLayer != null)
					pointer.removeThing(gone);
			}
			was.remove();
		}
		thing = next;
		thingKey = next != null ? key : null;
		if (next != null && was != next) {
			seat.addChild(next);
			final made = Std.downcast(next, Programmable3D);
			if (made != null && (pinsLayer != null || made.hasPins()))
				pins.addThing(made);
			if (made != null)
				added.push(made);
		}
		if (was != next)
			pointThings();
	}

	/**
		Sizes the picture. `size`: the pixels the longest side is (of the box round the thing, not turned);
		`pixelsPerUnit`: the pixels one of its units is, in place of `size`. `pad`: pixels of room left round it,
		for what an animation swings out of the box it was measured in. `center`: the element's place is
		the middle of that box, not the thing's origin.

		`measured`: the box to size and place it by, in the thing's units, in place of the box round the
		thing as it stands now. The builder gives a `programmable3d`'s box as its block builds it with no
		parameter given, so that one block is one size whatever its parameters are; the picture has room
		for the thing as it stands too. A thing with nothing to measure (nothing of it shown) keeps one
		pixel a unit. Returns the pixels a unit is.
	**/
	public function fit(?size:Float, ?pixelsPerUnit:Float, pad:Float = 2, center:Bool = false, ?measured:h3d.col.Bounds):Float {
		final t = thing;
		fitted = fitKey(size, pixelsPerUnit, pad, center);
		final own = t != null ? Programmable3D.boxOf(t) : new h3d.col.Bounds();
		final by = measured != null && !measured.isEmpty() ? measured : own;
		var longest = 0.0;
		midX = 0.0;
		midY = 0.0;
		midZ = 0.0;
		if (!by.isEmpty()) {
			longest = Math.max(by.xSize, Math.max(by.ySize, by.zSize));
			midX = (by.xMin + by.xMax) / 2;
			midY = (by.yMin + by.yMax) / 2;
			midZ = (by.zMin + by.zMax) / 2;
		}
		var per = 1.0;
		if (pixelsPerUnit != null && pixelsPerUnit > 0)
			per = pixelsPerUnit;
		else if (size != null && size > 0 && longest > 0)
			per = size / longest;
		this.pixelsPerUnit = per;
		centred = center;
		room = Math.max(0, pad);
		boxSide = longest > 0 ? longest * per : (size != null && size > 0 ? size : 0.0);
		if (center)
			seat.setPosition(-midX, -midY, -midZ);
		else
			seat.setPosition(0, 0, 0);
		final far = Math.max(farOf(own), farOf(by));
		reach = far > 0 ? far : 1.0;
		sizePicture();
		return per;
	}

	/**
		Makes the picture larger when the thing as it stands now reaches past it (a part shown, something
		put in its hand). Never smaller, and its size on the screen and its place stay as `fit` left them.
		The builder calls it when a parameter of the thing is set; code that changes the thing itself
		(`programmable.setParameter`) calls it after.
	**/
	public function makeRoom():Void {
		final t = thing;
		if (t == null)
			return;
		final far = farOf(Programmable3D.boxOf(t));
		if (far > reach) {
			reach = far;
			sizePicture();
		}
	}

	/** How far from the element's place a box reaches, in the thing's units. */
	function farOf(box:h3d.col.Bounds):Float {
		if (box.isEmpty())
			return 0.0;
		final cx = centred ? midX : 0.0, cy = centred ? midY : 0.0, cz = centred ? midZ : 0.0;
		var far = 0.0;
		for (x in [box.xMin, box.xMax])
			for (y in [box.yMin, box.yMax])
				for (z in [box.zMin, box.zMax])
					far = Math.max(far, Math.sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy) + (z - cz) * (z - cz)));
		return far;
	}

	/** The picture: a square with room for the thing turned any way round the element's place, which is
	 *  its middle. */
	function sizePicture():Void {
		var side = Math.ceil(2 * reach * pixelsPerUnit + 2 * room);
		if (side < 2)
			side = 2;
		// (a picture is no larger than `maxPicture` a side: past it the view is as large as asked all the
		// same, and its picture has fewer pixels than it covers)
		resize(side, side);
		setOrigin(side / 2, side / 2);
		padFlow();
	}

	/** Where the room it takes begins, from the element's place, in pixels. */
	function boxStart():h2d.col.Point {
		var x = 0.0, y = 0.0;
		if (!centred) {
			// the middle of the box it was measured by, as it is seen with nothing turned: the screen's
			// right is the thing's +x, and its down is the camera's (0, sin tilt, -cos tilt)
			final up = hxd.Math.degToRad(tilt);
			x = midX * pixelsPerUnit;
			y = (Math.sin(up) * midY - Math.cos(up) * midZ) * pixelsPerUnit;
		}
		return new h2d.col.Point(x - boxSide / 2, y - boxSide / 2);
	}

	/**
		The room it takes among 2D things (a layout, `getBounds`, `getSize`): a square its longest side long
		(`size`, or that side at `pixelsPerUnit` pixels a unit) round the middle of the box it was measured by, as
		that is seen with nothing turned. Not its picture, which has room for the thing turned any way and
		may draw past this; and the same however the thing is turned, so that nothing beside it moves as it
		turns. What is drawn over it (a pin) adds nothing.
	**/
	override function getBoundsRec(relativeTo:h2d.Object, out:h2d.col.Bounds, forSize:Bool) {
		if (posChanged) {
			calcAbsPos();
			for (c in children)
				c.posChanged = true;
			posChanged = false;
		}
		out.empty();
		final at = boxStart();
		addBounds(relativeTo, out, at.x, at.y, boxSide, boxSide);
	}

	/** A flow (`h2d.Flow`) counts a child from its place to its right and down: what the room it takes has
	 *  before its place is given to the flow as padding, so that a row of them stands one after the other. */
	override function setParentContainer(c:h2d.Object) {
		super.setParentContainer(c);
		final flow = Std.downcast(parent, h2d.Flow);
		final props = flow != null ? flow.getProperties(this) : null;
		if (props != flowProps) {
			flowProps = props;
			flowLeft = 0;
			flowTop = 0;
		}
		padFlow();
	}

	function padFlow():Void {
		final props = flowProps;
		if (props == null)
			return;
		final at = boxStart();
		final left = at.x < 0 ? Math.ceil(-at.x - 1e-6) : 0;
		final top = at.y < 0 ? Math.ceil(-at.y - 1e-6) : 0;
		if (left == flowLeft && top == flowTop)
			return;
		props.paddingLeft += left - flowLeft;
		props.paddingTop += top - flowTop;
		flowLeft = left;
		flowTop = top;
		final flow = Std.downcast(parent, h2d.Flow);
		if (flow != null)
			flow.needReflow = true;
	}

	public static function fitKey(size:Null<Float>, pixelsPerUnit:Null<Float>, pad:Float, center:Bool):String {
		return size + "|" + pixelsPerUnit + "|" + pad + "|" + center;
	}

	/** Lights the thing with a look in place of the light it has without one (null: that light again).
	 *  `key` is kept as `lookKey`. */
	public function setLook(next:Null<Look3D>, ?key:String):Void {
		final was = look;
		lookKey = next != null ? key : null;
		if (was == next)
			return;
		if (was != null)
			was.removeFrom(s3d);
		look = next;
		if (next != null) {
			final own = ownLight;
			if (own != null)
				own.remove();
			ownLight = null;
			next.applyTo(s3d, null, true);
		} else {
			lightAlone();
		}
	}

	/** The light a thing has with no look: one from over the viewer's left shoulder, and an even one. */
	function lightAlone():Void {
		if (ownLight == null) {
			final made = new h3d.scene.fwd.DirLight(new h3d.Vector(0.5, -0.6, -0.65), s3d);
			// with the even light, a face the light meets straight on is a little over its own colour
			made.color.set(OWN_LIGHT, OWN_LIGHT, OWN_LIGHT);
			ownLight = made;
		}
		final lights = Std.downcast(s3d.lightSystem, h3d.scene.fwd.LightSystem);
		if (lights != null)
			lights.ambientLight.set(OWN_AMBIENT, OWN_AMBIENT, OWN_AMBIENT);
	}

	/** No shadow, as the view is made: Heaps draws one for every scene, black, which would be on every
	 *  face the light does not meet, and costs a map a view. Nothing is drawn for it, and its colour,
	 *  white, darkens nothing. A look with a `shadows` line sets its own over this, and this is back
	 *  when the line holds no longer or the look is taken off. */
	function noShadow():Void {
		final pass = s3d.renderer.getPass(h3d.pass.DefaultShadowMap);
		if (pass != null) {
			pass.enabled = false;
			pass.color.set(1, 1, 1);
		}
	}

	override function beforeDraw(dt:Float):Void {
		// (a camera raised since moves the room it takes in a flow)
		padFlow();
		// from the thing outwards: its bank, its nose up, the way it heads
		final q = new h3d.Quat();
		q.initRotateAxis(0, 0, 1, hxd.Math.degToRad(turn));
		final step = new h3d.Quat();
		step.initRotateAxis(0, 1, 0, hxd.Math.degToRad(PITCH_SIGN * pitch));
		q.multiply(q, step);
		step.initRotateAxis(1, 0, 0, hxd.Math.degToRad(ROLL_SIGN * roll));
		q.multiply(q, step);
		holder.setRotationQuat(q);

		// the camera: level and in front of the thing at tilt 0, over it at 90; no perspective, and as
		// many units across as the picture has pixels for
		final up = hxd.Math.degToRad(tilt);
		final c = Math.cos(up), s = Math.sin(up);
		final d = reach * 3 + 1;
		final camera = s3d.camera;
		camera.target.set(0, 0, 0);
		camera.pos.set(0, c * d, s * d);
		camera.up.set(0, -s, c);
		camera.zNear = Math.max(0.01, d - reach * 1.5 - 0.5);
		camera.zFar = d + reach * 1.5 + 0.5;
		final half = viewHeight / pixelsPerUnit / 2;
		camera.orthoBounds = h3d.col.Bounds.fromValues(-half, -half, camera.zNear, half * 2, half * 2, camera.zFar - camera.zNear);

		// the light of its own stays over the viewer's left shoulder however the camera is tilted: it shines to
		// the screen's right (+x), down the screen (the camera's up is 0, -s, c) and into it (0, -c, -s)
		final own = ownLight;
		if (own != null)
			own.setDirection(new h3d.Vector(0.5, 0.65 * s - 0.6 * c, -0.65 * c - 0.6 * s));
	}

	/** Frees the view; a look that lit it is taken off first, so it is no longer read at a hot reload. */
	override public function dispose():Void {
		final was = look;
		if (was != null)
			was.removeFrom(s3d);
		look = null;
		super.dispose();
	}

	override public function disposeWithSubtree():Void {
		final was = look;
		if (was != null)
			was.removeFrom(s3d);
		look = null;
		super.disposeWithSubtree();
	}
}
