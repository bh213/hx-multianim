package bh.multianim;

import bh.paths.AnimatedPath;

/** How a thing going along a path is turned. */
enum Ride3DFace {
	/** Not by the path: it keeps the turn it has. What 2D does, where no helper turns a thing along its path. */
	Keep;

	/** Round z, the way the path heads. */
	Heading;

	/** The way the path heads, its nose up and down with the path's climb. */
	Climb;
}

/**
	A 3D thing, or a camera, going along an `animatedPath` as the file writes it: the block that
	moves a 2D thing, with its curves and events, moves a 3D one. The path's `x, y` are along the
	ground and its heights (`z:` in the path) are up; a path with no heights stays on the ground.

	```
	paths { lob path { bezier(60, 0, z: 0, 30, 0, z: 40) } }
	#shot animatedPath { path: lob, type: time, duration: 0.8, 0.0: progressCurve: easeOutQuad }
	```
	```haxe
	final ride = new Ride3D(builder.createAnimatedPath("shot"), arrow);
	ride.setOrigin(bow.x, bow.y, bow.z);
	ride.pathScale = 0.1;                    // ten units of the path are one of the world
	ride.face = Climb;                  // nose along the arc
	ride.path.onEvent = (name, _) -> if (name == "pathEnd") arrow.remove();
	// every frame
	ride.update(dt);
	```

	What is applied is what 2D's helpers apply (`FloatingTextHelper`): the place, the `scaleCurve`
	over the thing's own size and the `rotationCurve` (radians, round z) over its own turn. The way the
	path heads is applied only when `face` says so, as in 2D. An `alphaCurve` and a `colorCurve` are not
	applied, a 3D object having no alpha or colour of its own: read them from `path.getState()`.
	The thing's own turn and size are what it has when the ride is made (`rebase()` reads them again).

	With no `target` it moves nothing and is read: `at`, `heading`, `climb` (a camera's rig does so).
	A scene's line makes one with `along:`, and a `camera`'s `along:` setting.
**/
class Ride3D {
	/** The animated path, for its events, its state and `reset()`. */
	public final path:AnimatedPath;

	/** What goes along the path, or null. */
	public var target(default, null):Null<h3d.scene.Object>;

	/** Where the path's 0, 0 is, in the space of the target's parent: 0, 0, 0 until `setOrigin`, so a
	 *  path written in the world's own coordinates (`createProjectilePath(name, from, to)`) is gone
	 *  along as written, and one written from 0, 0 is put where it starts by `setOrigin`. */
	public var x = 0.0;

	public var y = 0.0;
	public var z = 0.0;

	/** The units of the world one unit of the path is: a path written for 2D is in pixels. */
	public var pathScale = 1.0;

	/** How the path turns the thing. `Keep` as given: 2D turns nothing along a path. */
	public var face:Ride3DFace = Keep;

	/** When true, `update` puts the thing where the path has it and does not move on. */
	public var paused = false;

	/** Where the path has the thing now. */
	public final at = new h3d.Vector();

	/** The way the path heads now, degrees round z (0 along x), and how it climbs, degrees (up over 0). */
	public var heading(default, null) = 0.0;

	public var climb(default, null) = 0.0;

	/** The path reached its end (never, for one that loops). */
	public var done(get, never):Bool;

	final own = new h3d.Quat();
	var ownX = 1.0;
	var ownY = 1.0;
	var ownZ = 1.0;

	static final turned = new h3d.Quat();

	public function new(path:AnimatedPath, ?target:h3d.scene.Object) {
		this.path = path;
		this.target = target;
		rebase();
		// where the path starts, before the first update; the state is the path's own
		path.seek(0);
		apply();
	}

	inline function get_done():Bool {
		return path.getState().done;
	}

	/** Where the path's start is. */
	public function setOrigin(x:Float, y:Float, z:Float):Void {
		this.x = x;
		this.y = y;
		this.z = z;
	}

	/** The thing's turn and size as they are now are its own: what the path's facing and curves are
	 *  over. Call it after turning or sizing the thing by hand. */
	public function rebase():Void {
		final t = target;
		if (t == null)
			return;
		own.load(t.getRotationQuat());
		ownX = t.scaleX;
		ownY = t.scaleY;
		ownZ = t.scaleZ;
	}

	/** From the path's start again. */
	public function restart():Void {
		path.reset();
		path.seek(0);
		apply();
	}

	/** Moves on by `dt` seconds and puts the thing where the path has it. */
	public function update(dt:Float):Void {
		if (!paused)
			path.update(dt);
		apply();
	}

	/** Puts the thing where the path has it now, without moving on. */
	public function apply():Void {
		final s = path.getState();
		at.set(x + s.position.x * pathScale, y + s.position.y * pathScale, z + s.height * pathScale);
		heading = hxd.Math.radToDeg(s.angle);
		climb = hxd.Math.radToDeg(s.pitch);
		final t = target;
		if (t == null)
			return;
		t.setPosition(at.x, at.y, at.z);
		t.scaleX = ownX * s.scale;
		t.scaleY = ownY * s.scale;
		t.scaleZ = ownZ * s.scale;
		// the thing's own turn first, then the path's: round y for the climb (x tips up), round z for the heading
		switch face {
			case Keep:
				turned.initRotation(0, 0, s.rotation);
			case Heading:
				turned.initRotation(0, 0, s.angle + s.rotation);
			case Climb:
				turned.initRotation(0, -s.pitch, s.angle + s.rotation);
		}
		final q = t.getRotationQuat();
		q.multiply(turned, own);
		t.setRotationQuat(q);
	}
}
