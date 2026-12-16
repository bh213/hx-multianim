package bh.multianim;

import bh.multianim.MultiAnimParser;

/**
	`#name camera(params) { … }` built: a camera rig and its numbers. A game gives it what it follows
	(`follow`, `lookAt`, `facing`, `pitch`) and calls `update(dt, camera)` every frame; the rig never
	reads a sim. The numbers are the block's, read again when a parameter is set.

	```
	#shot camera()  { rig: orbit, target: 0, 0, 1, distance: 6, tilt: 20, turn: 30, fov: 45, spin: 4 }
	#chase camera() { rig: follow, distance: 5, tilt: 25, height: 1.2, ease: 0.15 }
	#eye camera(aim: bool = false) {
	    rig: eye, height: 1.6, fov: 70, near: 0.1, far: 300
	    @(aim => true) fov: 40
	}
	```

	- `fixed`: at `position`, looking at the target.
	- `orbit`: round the target at `distance`, `tilt` degrees over the ground and `turn` degrees round it;
	  `spin` turns it by itself, degrees a second. `turnBy`, `tiltBy` and `zoomBy` are a player's drag.
	- `follow`: behind and above what it follows, by the way that faces (`facing`, degrees round z).
	- `eye`: from what it follows, `height` up, looking where `facing` and `pitch` say.

	`along: sweep` sends the rig along an `animatedPath` of the file (`Ride3D`): a `fixed` rig's
	`position` is where the path starts and the camera goes along it; any other rig's target does (what
	it goes round, follows or looks from). `unit` is the units of the world one unit of the path is (1).
	`face: yes` adds the way the path heads to `facing` (a `follow` rig behind what moves, an `eye`
	looking where it goes). `ride` is the ride, for the path's events and to start it again.

	Angles are degrees, z is up. `ease` is the seconds the camera takes to catch up (0: at once).
	`keep` is a function of the game's that has the last word on where the camera stands (over the
	ground, out of a wall).
	`ortho`, over 0, is a camera with no perspective that shows so many units of the world top to bottom.
**/
@:access(bh.multianim.MultiAnimBuilder)
class CameraRig3D extends Block3D {
	public static final RIGS = MacroManimParser.CAMERA_RIGS_3D;

	public var rig(default, null):String = "orbit";
	public var fov(default, null):Float = 45;
	public var near(default, null):Float = 0.1;
	public var far(default, null):Float = 500;
	public var height(default, null):Float = 0;
	public var distance(default, null):Float = 6;
	public var tilt(default, null):Float = 20;
	public var turn(default, null):Float = 0;
	public var ease(default, null):Float = 0;
	public var spin(default, null):Float = 0;
	public var ortho(default, null):Float = 0;

	/** Where the rig looks, or what it goes round: the block's `target:`, or what `lookAt` gave. */
	public final target = new h3d.Vector();

	/** Where a `fixed` rig stands. */
	public final position = new h3d.Vector(6, 6, 4);

	/** What the rig follows: its place in the world is the target every frame. Null: `target`. */
	public var following:Null<h3d.scene.Object> = null;

	/** The way what is followed faces, degrees round z (0 along x): a `follow` rig is behind it, an `eye` looks along it. */
	public var facing = 0.0;

	/** How far an `eye` looks up (down under 0), degrees. */
	public var pitch = 0.0;

	/** Where the camera was put at the last `update`, and where it looked. */
	public final at = new h3d.Vector();

	public final looking = new h3d.Vector();

	/** What the rig goes along (`along:`), or null. */
	public var ride(default, null):Null<Ride3D> = null;

	var alongName:Null<String> = null;
	var faceAlong = false;
	var targetSaid = false;
	var turned = 0.0;
	var tilted = 0.0;
	var zoomed = 1.0;
	var spun = 0.0;
	var settled = false;
	var shakeLeft = 0.0;
	var shakeFor = 0.0;
	var shakeBy = 0.0;

	function new(builder:MultiAnimBuilder, name:String, node:Node, def:Block3DDef, ?parameters:Map<String, Dynamic>) {
		super(builder, "camera", name, node, def, parameters);
		apply();
	}

	/** The game's last word on where the camera stands, every `update`: given where the rig put it (`at`)
	 *  and what it looks at (`looking`), both to be changed in place. For what a rig cannot know: keeping
	 *  the camera over the ground, out of a wall, inside a level. Before the shake. */
	public var keep:Null<(at:h3d.Vector, looking:h3d.Vector) -> Void> = null;

	/** Follows a thing from now on (null: the target stays where it is). */
	public function follow(thing:Null<h3d.scene.Object>):Void {
		following = thing;
	}

	/** Looks at a place of the world, and follows nothing. */
	public function lookAt(x:Float, y:Float, z:Float):Void {
		following = null;
		target.set(x, y, z);
		targetSaid = true;
	}

	/** A player's drag of an `orbit`: added to the block's `turn` and `tilt`, and kept when the block is read again. */
	public function turnBy(degrees:Float):Void {
		turned += degrees;
	}

	public function tiltBy(degrees:Float):Void {
		tilted += degrees;
	}

	/** Nearer (under 1) or farther (over 1) than the block's `distance`, times what it was. */
	public function zoomBy(factor:Float):Void {
		if (factor > 0)
			zoomed *= factor;
	}

	/** Forgets `turnBy`, `tiltBy`, `zoomBy` and what `spin` has turned. */
	public function reset():Void {
		turned = 0;
		tilted = 0;
		zoomed = 1;
		spun = 0;
	}

	/** The next `update` puts the camera where it belongs at once, with no easing: after a cut. */
	public function snap():Void {
		settled = false;
	}

	/** Shakes the camera: `strength` in units of the world, fading out over `seconds`. */
	public function shake(strength:Float, seconds:Float):Void {
		if (!(seconds > 0) || !(strength > 0))
			return;
		shakeBy = strength;
		shakeFor = seconds;
		shakeLeft = seconds;
	}

	// ---- a hot reload: a camera is in use while it is updated ----
	var listed = false;
	var updatedAt = 0;

	override public function reloadRank():Int {
		return Live3D.CAMERA;
	}

	override function blockIn(next:MultiAnimBuilder):{node:Node, def:Block3DDef} {
		return next.getBlock3DDef(blockName, B3Camera, word);
	}

	/** A hot reload: the path is made again from the file as it is now, from its start. */
	override function forget():Void {
		ride = null;
		alongName = null;
	}

	override public function reloadStale():Bool {
		if (hxd.Timer.frameCount - updatedAt <= Live3D.CAMERA_FRAMES)
			return false;
		listed = false;
		return true;
	}

	/** Puts a camera where the rig says, `dt` seconds after the last time. */
	public function update(dt:Float, camera:h3d.Camera):Void {
		updatedAt = hxd.Timer.frameCount;
		if (!listed) {
			listed = true;
			Live3D.add(this);
		}
		var tx = target.x, ty = target.y, tz = target.z;
		final thing = following;
		if (thing != null) {
			final abs = thing.getAbsPos();
			tx = abs.tx;
			ty = abs.ty;
			tz = abs.tz;
		}
		spun += spin * dt;
		// along a path: a fixed rig's own place goes, any other rig's target
		var ax = 0.0, ay = 0.0, az = 0.0;
		var facing = this.facing;
		final going = ride;
		if (going != null) {
			going.update(dt);
			ax = going.at.x;
			ay = going.at.y;
			az = going.at.z;
			if (faceAlong)
				facing += going.heading;
			if (rig != "fixed") {
				tx += ax;
				ty += ay;
				tz += az;
			}
		}
		var px:Float, py:Float, pz:Float;
		var lx = tx, ly = ty, lz = tz;
		switch rig {
			case "fixed":
				px = position.x + ax;
				py = position.y + ay;
				pz = position.z + az;
			case "follow":
				final yaw = hxd.Math.degToRad(facing + turn + turned);
				final up = hxd.Math.degToRad(hxd.Math.clamp(tilt + tilted, -89, 89));
				final d = distance * zoomed;
				lz = tz + height;
				px = lx - Math.cos(yaw) * Math.cos(up) * d;
				py = ly - Math.sin(yaw) * Math.cos(up) * d;
				pz = lz + Math.sin(up) * d;
			case "eye":
				final yaw = hxd.Math.degToRad(facing);
				final up = hxd.Math.degToRad(hxd.Math.clamp(pitch, -89, 89));
				px = tx;
				py = ty;
				pz = tz + height;
				lx = px + Math.cos(yaw) * Math.cos(up);
				ly = py + Math.sin(yaw) * Math.cos(up);
				lz = pz + Math.sin(up);
			default:
				final yaw = hxd.Math.degToRad(turn + turned + spun);
				final up = hxd.Math.degToRad(hxd.Math.clamp(tilt + tilted, -89, 89));
				final d = distance * zoomed;
				lz = tz + height;
				px = lx + Math.cos(yaw) * Math.cos(up) * d;
				py = ly + Math.sin(yaw) * Math.cos(up) * d;
				pz = lz + Math.sin(up) * d;
		}

		if (!settled || !(ease > 0) || !(dt > 0)) {
			at.set(px, py, pz);
			looking.set(lx, ly, lz);
			settled = true;
		} else {
			final k = 1 - Math.exp(-dt / ease);
			at.set(at.x + (px - at.x) * k, at.y + (py - at.y) * k, at.z + (pz - at.z) * k);
			looking.set(looking.x + (lx - looking.x) * k, looking.y + (ly - looking.y) * k, looking.z + (lz - looking.z) * k);
		}

		final kept = keep;
		if (kept != null)
			kept(at, looking);

		var sx = 0.0, sy = 0.0, sz = 0.0;
		if (shakeLeft > 0) {
			final by = shakeBy * shakeLeft / shakeFor;
			sx = (Math.random() * 2 - 1) * by;
			sy = (Math.random() * 2 - 1) * by;
			sz = (Math.random() * 2 - 1) * by;
			shakeLeft -= dt;
		}

		camera.up.set(0, 0, 1);
		camera.pos.set(at.x + sx, at.y + sy, at.z + sz);
		camera.target.set(looking.x + sx, looking.y + sy, looking.z + sz);
		camera.fovY = fov;
		camera.zNear = near;
		camera.zFar = far;
		if (ortho > 0) {
			final h = ortho / 2, w = h * camera.screenRatio;
			camera.orthoBounds = h3d.col.Bounds.fromValues(-w, -h, near, w * 2, h * 2, far - near);
		} else {
			camera.orthoBounds = null;
		}
	}

	/** Where a place of the world is on a view `width` by `height`, through a camera as it stands now;
	 *  null when it is behind the camera. */
	public static function screenOf(camera:h3d.Camera, x:Float, y:Float, z:Float, width:Float, height:Float):Null<h2d.col.Point> {
		camera.update();
		final m = camera.m;
		final w = x * m._14 + y * m._24 + z * m._34 + m._44;
		if (!(w > 1e-6))
			return null;
		final cx = (x * m._11 + y * m._21 + z * m._31 + m._41) / w;
		final cy = (x * m._12 + y * m._22 + z * m._32 + m._42) / w;
		return new h2d.col.Point((cx + 1) * 0.5 * width, (1 - cy) * 0.5 * height);
	}

	override function read(lines:Array<Statement3D>):Void {
		final said = new Map<String, Array<ReferenceableValue>>();
		final saidAt = new Map<String, Int>();
		for (line in lines) {
			switch line.kind {
				case S3Setting(_, args, _):
					for (name => values in args) {
						said.set(name, values);
						saidAt.set(name, line.line);
					}
				default:
			}
		}
		inline function num(name:String, fallback:Float):Float {
			final v = said.get(name);
			return v != null ? number(v[0]) : fallback;
		}
		inline function at(name:String):Int {
			final l = saidAt.get(name);
			return l != null ? l : def.line;
		}

		final rigSaid = said.get("rig");
		final rigName = rigSaid != null ? builder.resolveAsString(rigSaid[0]).toLowerCase() : "orbit";
		if (RIGS.indexOf(rigName) < 0)
			throw fail(at("rig"), 'unknown rig "' + rigName + '" (' + RIGS.join(", ") + ')');
		final nextFov = num("fov", 45);
		if (!(nextFov > 0) || nextFov >= 180)
			throw fail(at("fov"), 'fov: ' + nextFov + ' is not an angle of view (degrees, over 0 and under 180)');
		final nextNear = num("near", 0.1), nextFar = num("far", 500);
		if (!(nextNear > 0) || !(nextFar > nextNear))
			throw fail(at(said.exists("far") ? "far" : "near"), 'near ' + nextNear + ', far ' + nextFar + ': near is over 0 and far is farther');
		final nextDistance = num("distance", 6);
		if (!(nextDistance > 0))
			throw fail(at("distance"), 'distance: ' + nextDistance + ' is not a distance (a number over 0)');
		final nextEase = num("ease", 0);
		if (nextEase < 0)
			throw fail(at("ease"), 'ease: ' + nextEase + ' is under 0 (the seconds the camera takes to catch up)');
		final nextOrtho = num("ortho", 0);
		if (nextOrtho < 0)
			throw fail(at("ortho"), 'ortho: ' + nextOrtho + ' is under 0 (the units of the world shown top to bottom)');

		if (rigName != rig)
			settled = false;
		rig = rigName;
		fov = nextFov;
		near = nextNear;
		far = nextFar;
		distance = nextDistance;
		ease = nextEase;
		ortho = nextOrtho;
		height = num("height", 0);
		tilt = num("tilt", 20);
		turn = num("turn", 0);
		spin = num("spin", 0);
		final t = said.get("target");
		if (t != null) {
			target.set(number(t[0]), number(t[1]), number(t[2]));
			targetSaid = true;
		} else if (!targetSaid) {
			target.set(0, 0, 0);
		}
		final p = said.get("position");
		if (p != null)
			position.set(number(p[0]), number(p[1]), number(p[2]));

		final alongSaid = said.get("along");
		final nextAlong = alongSaid != null ? builder.resolveAsString(alongSaid[0]) : null;
		if (nextAlong == null && (said.exists("unit") || said.exists("face")))
			throw fail(at(said.exists("unit") ? "unit" : "face"), 'unit and face go with along: (the animatedPath the camera goes along)');
		final nextUnit = num("unit", 1);
		if (!(nextUnit > 0))
			throw fail(at("unit"), 'unit: ' + nextUnit + ' is not a size (the units of the world one unit of the path is, over 0)');
		if (nextAlong != alongName) {
			if (nextAlong != null) {
				final found = builder.multiParserResult.nodes.get(nextAlong);
				if (found == null || !found.type.match(ANIMATED_PATH(_)))
					throw fail(at("along"), 'along: the file has no animatedPath "' + nextAlong + '"');
				ride = new Ride3D(try builder.createAnimatedPath(nextAlong) catch (e:BuilderError) throw fail(at("along"), 'along: ' + e.message));
			} else {
				ride = null;
			}
			alongName = nextAlong;
			settled = false;
		}
		final going = ride;
		if (going != null)
			going.unit = nextUnit;
		final faceSaid = said.get("face");
		faceAlong = faceSaid != null && builder.resolveAsBool(faceSaid[0]);
	}
}
