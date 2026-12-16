package bh.ui;

import bh.multianim.Programmable3D;

/**
	The layer that keeps the `pin` lines of 3D things over their points: a 2D object laid over the 3D
	picture, in which each pinned 2D programmable stands where its point is seen, every frame.

	```
	#knight programmable3d(hp: 0..100 = 100, named: bool = true) {
	    model: "knight.glb"
	    point head: joint("head"), 0, 0, 0.9
	    pin head: healthBar(value => $hp), offset: 0, -6
	    @(named => true) pin head: nameTag(name => "Sir Bors"), offset: 0, -18, near: 8
	}
	```

	```haxe
	final pins = new bh.ui.Pins3D(s3d.camera, s2d.width, s2d.height, s2d);
	pins.addThing(knight);
	```
	`bh.ui.View3D` has one of its own (`view.add(thing)`).

	A pin is hidden while its point is behind the camera or its thing is not shown. `offset: x, y` moves
	it by pixels of the layer. With `near: d` it is its own size when the point is `d` away and smaller
	farther (larger nearer, up to twice); without, it is one size at any distance. The pinned
	programmable's parameters are set again whenever the thing's are, in place.
**/
class Pins3D extends h2d.Object {
	/** The camera the 3D picture is drawn through. */
	public var camera:h3d.Camera;

	/** The size of the 3D picture in this layer's own units. */
	public var viewWidth:Float;

	public var viewHeight:Float;

	final things:Array<Programmable3D> = [];
	var sceneThings:Array<Programmable3D> = [];
	final shown:Array<Pin3D> = [];

	public function new(camera:h3d.Camera, viewWidth:Float, viewHeight:Float, ?parent:h2d.Object) {
		super(parent);
		this.camera = camera;
		this.viewWidth = viewWidth;
		this.viewHeight = viewHeight;
	}

	/** Keeps a thing's pins, and those of what is attached to it, over their points. */
	public function addThing(thing:Programmable3D):Void {
		if (things.indexOf(thing) < 0)
			things.push(thing);
	}

	public function removeThing(thing:Programmable3D):Void {
		things.remove(thing);
	}

	/** The things of a scene shown, in place of those given last. */
	public function setSceneThings(list:Array<Programmable3D>):Void {
		sceneThings = list;
	}

	/** Puts every pin where its point is seen now. Each frame does; a test calls it. */
	public function refresh():Void {
		final now:Array<Pin3D> = [];
		for (t in things)
			t.pinsNow(now);
		for (t in sceneThings)
			if (things.indexOf(t) < 0)
				t.pinsNow(now);
		for (old in shown)
			if (now.indexOf(old) < 0 && old.object.parent == this)
				old.object.remove();
		shown.resize(0);
		camera.update();
		final m = camera.m;
		for (pin in now) {
			shown.push(pin);
			final object = pin.object;
			if (object.parent != this)
				addChild(object);
			if (!seen(pin.point)) {
				object.visible = false;
				continue;
			}
			final abs = pin.point.getAbsPos();
			final x = abs.tx, y = abs.ty, z = abs.tz;
			final w = x * m._14 + y * m._24 + z * m._34 + m._44;
			if (!(w > 1e-6)) {
				object.visible = false;
				continue;
			}
			final cx = (x * m._11 + y * m._21 + z * m._31 + m._41) / w;
			final cy = (x * m._12 + y * m._22 + z * m._32 + m._42) / w;
			object.visible = true;
			object.x = Math.round((cx + 1) * 0.5 * viewWidth + pin.offsetX);
			object.y = Math.round((1 - cy) * 0.5 * viewHeight + pin.offsetY);
			if (pin.near > 0) {
				final dx = x - camera.pos.x, dy = y - camera.pos.y, dz = z - camera.pos.z;
				final d = Math.sqrt(dx * dx + dy * dy + dz * dz);
				object.setScale(d > 1e-6 ? hxd.Math.clamp(pin.near / d, 0.05, 2) : 2);
			} else {
				object.setScale(1);
			}
		}
	}

	/** In a scene, and it and everything over it shown. */
	static function seen(o:h3d.scene.Object):Bool {
		var at:Null<h3d.scene.Object> = o;
		var top:Null<h3d.scene.Object> = null;
		while (at != null) {
			if (!at.visible)
				return false;
			top = at;
			at = at.parent;
		}
		return top != null && Std.isOfType(top, h3d.scene.Scene);
	}

	override function sync(ctx:h2d.RenderContext) {
		refresh();
		super.sync(ctx);
	}
}
