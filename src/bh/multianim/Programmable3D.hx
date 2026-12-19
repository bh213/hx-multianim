package bh.multianim;

import bh.base.Model3D;
import bh.multianim.MultiAnimParser;
import bh.multianim.MultiAnimBuilder.BuilderResult;

/** `shader flash(color, amount)`: every pixel of the model mixed towards one colour. */
class Flash3D extends hxsl.Shader {
	static var SRC = {
		var pixelColor:Vec4;
		@param var color:Vec3;
		@param var amount:Float;
		function fragment() {
			pixelColor.rgb = mix(pixelColor.rgb, color, amount);
		}
	};
}

/** `shader tint(color)`: every pixel of the model multiplied by one colour. */
class Tint3D extends hxsl.Shader {
	static var SRC = {
		var pixelColor:Vec4;
		@param var color:Vec3;
		function fragment() {
			pixelColor.rgb *= color;
		}
	};
}

/**
	A `pin` line of a `programmable3d` that holds: a 2D programmable kept over a point of the thing
	(`bh.ui.Pins3D` puts `object` where `point` is seen).
**/
@:allow(bh.multianim.Programmable3D)
class Pin3D {
	/** The point of the thing it is over. */
	public final point:h3d.scene.Object;

	/** The 2D programmable built, and its object. */
	public final result:BuilderResult;

	public final object:h2d.Object;

	/** Pixels from where the point is seen. */
	public var offsetX(default, null):Float = 0;

	public var offsetY(default, null):Float = 0;

	/** The distance at which it is its own size, smaller farther; 0, one size at any distance. */
	public var fullSizeAt(default, null):Float = 0;

	/** How far into the camera's view its point was when `bh.ui.Pins3D` last placed it: the layer draws
	 *  the farthest first. */
	public var depth:Float = 0;

	final programmable:String;
	final given:Map<String, String> = [];

	function new(point:h3d.scene.Object, programmable:String, result:BuilderResult) {
		this.point = point;
		this.programmable = programmable;
		this.result = result;
		this.object = result.object;
	}
}

/** What `shader outline(color: c, size: n)` draws the back of a model with: one colour, `size` units larger.
 *  As Heaps' `Outline`, but its colour is the pixel's and not yet the picture's, so a look's fog is on it.
 *  It runs after what the material it goes round brings (the sun's shadow), so it is that colour there too,
 *  and before the fog. */
class Outline3D extends hxsl.Shader {
	static var SRC = {
		@param var size:Float;
		@param var color:Vec4;
		var transformedPosition:Vec3;
		var transformedNormal:Vec3;
		var pixelColor:Vec4;
		function __init__vertex() {
			transformedPosition += transformedNormal * size;
		}
		function fragment() {
			pixelColor = color;
		}
	};

	public function new() {
		super();
		// Heaps' own go down to -100, the fog is at -1000; the lowest runs last
		setPriority(-500);
	}
}

/**
	A `beam` line of a `programmable3d` that holds, or a beam of a game's own: a straight line between
	two places, so many pixels wide, not lit. `set` gives its two ends in the space of what it is in.
**/
class Beam3D extends h3d.scene.Graphics {
	/** Pixels wide. */
	public var pixelWidth = 2.0;

	public var color = 0xFFFFFF;
	public var alpha = 1.0;

	/** The distance at which it is `pixelWidth` pixels wide: thinner farther, wider nearer (up to twice), as a
	 *  pin's `fullSizeAt`. 0 (as given): one width at any distance. */
	public var fullSizeAt = 0.0;

	/** A picture laid along the beam, facing the camera, tinted by `color` and `alpha`; null (as given):
	 *  a plain line. A picture file of its own, not a piece of a sheet: it is repeated along the beam. */
	public var texture(default, set):Null<h3d.mat.Texture> = null;

	/** Whether a look's fog is on it (as given); false: it is seen through the fog. */
	public var fog(default, set):Bool = true;

	/** How many times the picture lies along the beam (1 as given). */
	public var repeat = 1.0;

	/** Over 0: the picture once every so many units of the world, however long the beam is, in place of `repeat`. */
	public var every = 0.0;

	/** Pictures a second the picture moves along the beam, from its first end to its second (under 0: back). */
	public var scroll = 0.0;

	/** How far the picture has moved along, 0 to 1 of one picture. */
	public var moved(default, null) = 0.0;

	/** The picture's own object: a flat piece from end to end, turned to the camera every frame. Null with no picture. */
	public var ribbon(default, null):Null<h3d.scene.Mesh> = null;

	var along:Null<h3d.shader.UVDelta> = null;
	var x1 = 0.0;
	var y1 = 0.0;
	var z1 = 0.0;
	var x2 = 0.0;
	var y2 = 0.0;
	var z2 = 0.0;

	public function new(?parent:h3d.scene.Object) {
		super(parent);
		material.mainPass.depthWrite = false;
		Look3D.FogMark3D.put(material.mainPass, fog);
	}

	function set_fog(on:Bool):Bool {
		fog = on;
		Look3D.FogMark3D.put(material.mainPass, on);
		final picture = ribbon;
		if (picture != null)
			Look3D.FogMark3D.put(picture.material.mainPass, on);
		return on;
	}

	public function set(x1:Float, y1:Float, z1:Float, x2:Float, y2:Float, z2:Float):Void {
		this.x1 = x1;
		this.y1 = y1;
		this.z1 = z1;
		this.x2 = x2;
		this.y2 = y2;
		this.z2 = z2;
		// a picture, and a width that goes by the distance, are drawn where the camera is: each frame
		if (texture == null && !(fullSizeAt > 0))
			line(pixelWidth);
	}

	function line(pixels:Float):Void {
		clear();
		lineStyle(pixels, color, alpha);
		moveTo(x1, y1, z1);
		lineTo(x2, y2, z2);
	}

	function set_texture(t:Null<h3d.mat.Texture>):Null<h3d.mat.Texture> {
		texture = t;
		final had = ribbon;
		if (t == null) {
			if (had != null)
				had.remove();
			ribbon = null;
			along = null;
			return t;
		}
		t.wrap = Repeat;
		if (had != null) {
			had.material.texture = t;
			return t;
		}
		clear();
		final made = new h3d.scene.Mesh(piece(), this);
		made.name = "picture";
		made.material.texture = t;
		made.material.mainPass.culling = None;
		made.material.mainPass.depthWrite = false;
		made.material.mainPass.enableLights = false;
		made.material.shadows = false;
		Look3D.FogMark3D.put(made.material.mainPass, fog);
		final uv = new h3d.shader.UVDelta();
		made.material.mainPass.addShader(uv);
		made.visible = false;
		along = uv;
		ribbon = made;
		return t;
	}

	static var pieceOf:Null<h3d.prim.Polygon> = null;

	/** One flat piece for every beam: x from 0 to 1 along it, y half each way across. */
	static function piece():h3d.prim.Polygon {
		final had = pieceOf;
		if (had != null)
			return had;
		final corners = new hxd.IndexBuffer();
		for (i in [0, 1, 2, 2, 1, 3])
			corners.push(i);
		final made = new h3d.prim.Polygon([
			new h3d.col.Point(0, -0.5, 0),
			new h3d.col.Point(1, -0.5, 0),
			new h3d.col.Point(0, 0.5, 0),
			new h3d.col.Point(1, 0.5, 0)
		], corners);
		made.uvs = [new h3d.prim.UV(0, 1), new h3d.prim.UV(1, 1), new h3d.prim.UV(0, 0), new h3d.prim.UV(1, 0)];
		made.addNormals();
		pieceOf = made;
		return made;
	}

	/** How far a beam's middle is from a camera, and what `fullSizeAt` makes of its width there (1 with none). */
	function nearScale(camera:h3d.Camera, mx:Float, my:Float, mz:Float):Float {
		if (!(fullSizeAt > 0))
			return 1.0;
		final dx = mx - camera.pos.x, dy = my - camera.pos.y, dz = mz - camera.pos.z;
		final d = Math.sqrt(dx * dx + dy * dy + dz * dz);
		return d > 1e-6 ? hxd.Math.clamp(fullSizeAt / d, 0.05, 2) : 2;
	}

	override function sync(ctx:h3d.scene.RenderContext) {
		super.sync(ctx);
		final target = ctx.engine.getCurrentTarget();
		place(ctx.camera, target != null ? target.height : ctx.engine.height, ctx.elapsedTime);
	}

	/** Lays the beam again in the frame its ends were set after its own sync (a `programmable3d` sets
	 *  its beams' ends once its points are where they are this frame): the picture is where the ends
	 *  are now, not where they were a frame ago, and it is not moved on a second time. */
	public function relay(ctx:h3d.scene.RenderContext):Void {
		final picture = ribbon;
		if (picture == null && !(fullSizeAt > 0))
			return;
		final target = ctx.engine.getCurrentTarget();
		place(ctx.camera, target != null ? target.height : ctx.engine.height, 0);
		if (picture != null)
			@:privateAccess picture.syncRec(ctx);
	}

	/** What `sync` does each frame, for a camera and a picture `viewHeight` pixels high: the line drawn
	 *  as wide as `fullSizeAt` makes it, or the picture laid from end to end facing the camera and moved on
	 *  by `dt` seconds. */
	public function place(camera:h3d.Camera, viewHeight:Float, dt:Float):Void {
		final picture = ribbon;
		if (picture == null && !(fullSizeAt > 0))
			return;
		final abs = getAbsPos();
		final lx = (x1 + x2) / 2, ly = (y1 + y2) / 2, lz = (z1 + z2) / 2;
		final mx = lx * abs._11 + ly * abs._21 + lz * abs._31 + abs._41;
		final my = lx * abs._12 + ly * abs._22 + lz * abs._32 + abs._42;
		final mz = lx * abs._13 + ly * abs._23 + lz * abs._33 + abs._43;
		final k = nearScale(camera, mx, my, mz);
		if (picture == null) {
			line(pixelWidth * k);
			return;
		}
		// a pixel in units of the world, where the beam's middle is
		var unit:Float;
		final ortho = camera.orthoBounds;
		if (ortho != null) {
			unit = (ortho.yMax - ortho.yMin) / viewHeight;
		} else {
			var fx = camera.target.x - camera.pos.x, fy = camera.target.y - camera.pos.y, fz = camera.target.z - camera.pos.z;
			final fl = Math.sqrt(fx * fx + fy * fy + fz * fz);
			final depth = fl > 1e-9 ? ((mx - camera.pos.x) * fx + (my - camera.pos.y) * fy + (mz - camera.pos.z) * fz) / fl : 0;
			unit = 2 * Math.max(depth, 1e-4) * Math.tan(hxd.Math.degToRad(camera.fovY) / 2) / viewHeight;
		}
		// in the beam's own space: how big it is in the world, and where the camera is
		final size = Math.sqrt(abs._11 * abs._11 + abs._12 * abs._12 + abs._13 * abs._13);
		final wide = size > 1e-9 ? pixelWidth * k * unit / size : 0;
		final inv = getInvPos();
		final cx = camera.pos.x * inv._11 + camera.pos.y * inv._21 + camera.pos.z * inv._31 + inv._41;
		final cy = camera.pos.x * inv._12 + camera.pos.y * inv._22 + camera.pos.z * inv._32 + inv._42;
		final cz = camera.pos.x * inv._13 + camera.pos.y * inv._23 + camera.pos.z * inv._33 + inv._43;
		final ax = x2 - x1, ay = y2 - y1, az = z2 - z1;
		final length = Math.sqrt(ax * ax + ay * ay + az * az);
		// across: square to the beam and to the way to the camera
		final tx = cx - lx, ty = cy - ly, tz = cz - lz;
		var sx = ay * tz - az * ty, sy = az * tx - ax * tz, sz = ax * ty - ay * tx;
		final sl = Math.sqrt(sx * sx + sy * sy + sz * sz);
		if (length < 1e-9 || sl < 1e-9 || !(wide > 0)) {
			// no length, or seen from its end: nothing to lay
			picture.visible = false;
			return;
		}
		sx *= wide / sl;
		sy *= wide / sl;
		sz *= wide / sl;
		var nx = ay * sz - az * sy, ny = az * sx - ax * sz, nz = ax * sy - ay * sx;
		final nl = Math.sqrt(nx * nx + ny * ny + nz * nz);
		final m = new h3d.Matrix();
		m.identity();
		m._11 = ax;
		m._12 = ay;
		m._13 = az;
		m._21 = sx;
		m._22 = sy;
		m._23 = sz;
		m._31 = nx / nl;
		m._32 = ny / nl;
		m._33 = nz / nl;
		m._41 = x1;
		m._42 = y1;
		m._43 = z1;
		picture.setTransform(m);
		picture.visible = true;
		picture.material.blendMode = material.blendMode;
		picture.material.color.setColor(0xFF000000 | (color & 0xFFFFFF));
		picture.material.color.a = alpha;
		moved = (moved + scroll * dt) % 1;
		if (moved < 0)
			moved += 1;
		final uv = along;
		if (uv != null) {
			uv.uvScale.set(every > 0 ? length * size / every : repeat, 1);
			uv.uvDelta.set(-moved, 0);
		}
	}
}

/**
	An `interactive` line of a `programmable3d` that holds: a box or a sphere of the thing that takes the
	pointer. Its id and metadata are a 2D interactive's. `bh.ui.UIInteractives3D` finds the one under the
	pointer by a ray from the camera and gives it to a screen as any interactive.
**/
@:allow(bh.multianim.Programmable3D)
class Interactive3D {
	/** The thing it is a part of. */
	public final owner:Programmable3D;
	public final id:String;
	public final metadata:ResolvedSettings;

	/** The object whose space the shape is in: the thing, one of its points, or a place of the line's own. */
	public var space(default, null):h3d.scene.Object;

	/** True for a sphere (of `radius`, round the space's origin); false for a box (`box`). */
	public var sphere(default, null):Bool = false;
	public var radius(default, null):Float = 0;
	/** True for `mesh`: the model itself takes the pointer, and `box` is only the box round it. */
	public var mesh(default, null):Bool = false;
	/** True for `bounds` and `mesh`, the model's own shape; false for one written (`box(…)`, `sphere(…)`),
	 *  which takes the pointer before the model's where a ray meets both. */
	public var ofModel(default, null):Bool = false;
	/** How far along the ray last asked about (`rayDistance`) the box or sphere is left again; -1 when
	 *  the ray did not meet it. */
	public var rayLeaves(default, null):Float = -1;
	/** The box in the space's units: a `box(…)` line's, the model's for `bounds` and `mesh`, the one round a sphere. */
	public final box:h3d.col.Bounds = new h3d.col.Bounds();

	final signature:String;
	var ownSpace:Null<h3d.scene.Object> = null;
	var debugShape:Null<h3d.scene.Object> = null;

	function new(owner:Programmable3D, id:String, metadata:ResolvedSettings, signature:String) {
		this.owner = owner;
		this.id = id;
		this.metadata = metadata;
		this.signature = signature;
		this.space = owner;
	}

	/** True while the shape's space and everything over it is shown, and the thing is in a scene. */
	public function isShown():Bool {
		var o = space;
		while (true) {
			if (!o.visible)
				return false;
			final up = o.parent;
			if (up == null)
				return Std.isOfType(o, h3d.scene.Scene);
			o = up;
		}
	}

	/** How far along a ray of the world the shape is first met (0 from inside a box or a sphere), or -1
	 *  when it is not. For `mesh`, the nearest triangle of the model as it is posed now. */
	public function rayDistance(ray:h3d.col.Ray):Float {
		final d = shapeDistance(ray);
		// the box first: most rays miss it, and no triangle is asked
		return mesh && d >= 0 ? owner.meshDistance(ray) : d;
	}

	function shapeDistance(ray:h3d.col.Ray):Float {
		final inv = space.getInvPos();
		// the ray in the shape's own space, its direction a unit there
		final ox = ray.px * inv._11 + ray.py * inv._21 + ray.pz * inv._31 + inv._41;
		final oy = ray.px * inv._12 + ray.py * inv._22 + ray.pz * inv._32 + inv._42;
		final oz = ray.px * inv._13 + ray.py * inv._23 + ray.pz * inv._33 + inv._43;
		var dx = ray.lx * inv._11 + ray.ly * inv._21 + ray.lz * inv._31;
		var dy = ray.lx * inv._12 + ray.ly * inv._22 + ray.lz * inv._32;
		var dz = ray.lx * inv._13 + ray.ly * inv._23 + ray.lz * inv._33;
		rayLeaves = -1;
		final length = Math.sqrt(dx * dx + dy * dy + dz * dz);
		if (!(length > 0))
			return -1;
		dx /= length;
		dy /= length;
		dz /= length;

		var t:Float;
		var out:Float;
		if (sphere) {
			final b = ox * dx + oy * dy + oz * dz;
			final c = ox * ox + oy * oy + oz * oz - radius * radius;
			if (c > 0 && b > 0)
				return -1;
			final d = b * b - c;
			if (d < 0)
				return -1;
			t = -b - Math.sqrt(d);
			if (t < 0)
				t = 0;
			out = -b + Math.sqrt(d);
		} else {
			var near = 0.0;
			var far = Math.POSITIVE_INFINITY;
			inline function slab(low:Float, high:Float, from:Float, way:Float):Bool {
				if (Math.abs(way) < 1e-12)
					return from >= low && from <= high;
				var a = (low - from) / way;
				var b = (high - from) / way;
				if (a > b) {
					final swap = a;
					a = b;
					b = swap;
				}
				if (a > near) near = a;
				if (b < far) far = b;
				return near <= far;
			}
			if (!slab(box.xMin, box.xMax, ox, dx) || !slab(box.yMin, box.yMax, oy, dy) || !slab(box.zMin, box.zMax, oz, dz))
				return -1;
			t = near;
			out = far;
		}

		// those points in the world, and how far they are from where the ray starts
		rayLeaves = fromRayStart(ray, ox + dx * out, oy + dy * out, oz + dz * out);
		return fromRayStart(ray, ox + dx * t, oy + dy * t, oz + dz * t);
	}

	/** How far a point of the shape's space is from where a ray of the world starts. */
	function fromRayStart(ray:h3d.col.Ray, x:Float, y:Float, z:Float):Float {
		final hit = new h3d.col.Point(x, y, z);
		hit.transform(space.getAbsPos());
		final wx = hit.x - ray.px;
		final wy = hit.y - ray.py;
		final wz = hit.z - ray.pz;
		return Math.sqrt(wx * wx + wy * wy + wz * wz);
	}

	/** The eight corners of the box round the shape, in the world. */
	public function corners(each:(x:Float, y:Float, z:Float) -> Void):Void {
		final abs = space.getAbsPos();
		for (i in 0...8) {
			final p = new h3d.col.Point(i & 1 == 0 ? box.xMin : box.xMax, i & 2 == 0 ? box.yMin : box.yMax, i & 4 == 0 ? box.zMin : box.zMax);
			p.transform(abs);
			each(p.x, p.y, p.z);
		}
	}

	function dispose():Void {
		final own = ownSpace;
		if (own != null)
			own.remove();
		final shape = debugShape;
		if (shape != null)
			shape.remove();
		ownSpace = null;
		debugShape = null;
	}
}

/**
	The triangles of a primitive as its file has them, read once for every thing drawn with it: what a
	ray is tested against (`interactive(mesh, …)`), and for a skinned mesh what each joint moves.
**/
private class Triangles3D {
	/** x, y, z of each vertex. */
	public final positions:haxe.ds.Vector<hxd.impl.Float32>;
	/** Three vertices a triangle. */
	public final indexes:haxe.ds.Vector<Int>;
	/** Of a skinned mesh: the box round the vertices each joint moves, by the joint's bind index, as they
	 *  stand in the file (null for a joint that moves none). */
	public var reach:Null<Array<Null<h3d.col.Bounds>>> = null;

	static final known = new haxe.ds.ObjectMap<h3d.prim.Primitive, Triangles3D>();
	static final unread = new haxe.ds.ObjectMap<h3d.prim.Primitive, Bool>();

	function new(positions:haxe.ds.Vector<hxd.impl.Float32>, indexes:haxe.ds.Vector<Int>) {
		this.positions = positions;
		this.indexes = indexes;
	}

	/** Past so many primitives, those that no mesh in a scene draws are dropped (a game that makes a
	 *  mesh for every shot would keep the triangles of each for ever); one drawn again is read again. */
	static inline final KEPT = 256;

	static var count = 0;
	static var limit = KEPT;

	public static function kept():Int {
		return count;
	}

	static function sweep(but:h3d.prim.Primitive):Void {
		final gone = [for (p in known.keys()) if (p != but && p.refCount <= 0) p];
		for (p in gone)
			known.remove(p);
		final none = [for (p in unread.keys()) if (p != but && p.refCount <= 0) p];
		for (p in none)
			unread.remove(p);
		count -= gone.length + none.length;
		// when most are in use, not swept again at every new one
		limit = count * 2 > KEPT ? count * 2 : KEPT;
	}

	/** A primitive's triangles, or null for one that cannot be read (its box is used then). */
	public static function of(primitive:h3d.prim.Primitive):Null<Triangles3D> {
		final had = known.get(primitive);
		if (had != null)
			return had;
		if (unread.exists(primitive))
			return null;
		var made:Null<Triangles3D> = null;
		try {
			final hmd = Std.downcast(primitive, h3d.prim.HMDModel);
			final polygon = Std.downcast(primitive, h3d.prim.Polygon);
			if (hmd != null) {
				final read = @:privateAccess hmd.lib.getBuffers(hmd.data, hxd.BufferFormat.POS3D);
				made = new Triangles3D(read.vertexes, read.indexes);
			} else if (polygon != null && polygon.points != null) {
				final points = polygon.points;
				final positions = new haxe.ds.Vector<hxd.impl.Float32>(points.length * 3);
				for (i in 0...points.length) {
					positions[i * 3] = points[i].x;
					positions[i * 3 + 1] = points[i].y;
					positions[i * 3 + 2] = points[i].z;
				}
				final idx = polygon.idx;
				final count = idx != null ? idx.length : points.length;
				final indexes = new haxe.ds.Vector<Int>(count - count % 3);
				for (i in 0...indexes.length)
					indexes[i] = idx != null ? idx[i] : i;
				made = new Triangles3D(positions, indexes);
			}
		} catch (e:Dynamic) {
			made = null;
		}
		if (made == null)
			unread.set(primitive, true);
		else
			known.set(primitive, made);
		if (++count > limit)
			sweep(primitive);
		return made;
	}

	/** How far along a ray the nearest triangle is, met from either side, or -1 for none. The ray starts
	 *  at (ox, oy, oz); the distance is in lengths of (dx, dy, dz). */
	public static function nearest(positions:haxe.ds.Vector<hxd.impl.Float32>, indexes:haxe.ds.Vector<Int>, ox:Float, oy:Float, oz:Float, dx:Float,
			dy:Float, dz:Float):Float {
		var best = -1.0;
		var i = 0;
		final count = indexes.length;
		while (i + 2 < count) {
			final a = indexes[i] * 3, b = indexes[i + 1] * 3, c = indexes[i + 2] * 3;
			i += 3;
			final ax:Float = positions[a], ay:Float = positions[a + 1], az:Float = positions[a + 2];
			final e1x = positions[b] - ax, e1y = positions[b + 1] - ay, e1z = positions[b + 2] - az;
			final e2x = positions[c] - ax, e2y = positions[c + 1] - ay, e2z = positions[c + 2] - az;
			// Möller–Trumbore, without leaving out the triangles seen from behind
			final px = dy * e2z - dz * e2y, py = dz * e2x - dx * e2z, pz = dx * e2y - dy * e2x;
			final det = e1x * px + e1y * py + e1z * pz;
			if (det > -1e-12 && det < 1e-12)
				continue;
			final inv = 1 / det;
			final tx = ox - ax, ty = oy - ay, tz = oz - az;
			final u = (tx * px + ty * py + tz * pz) * inv;
			if (u < 0 || u > 1)
				continue;
			final qx = ty * e1z - tz * e1y, qy = tz * e1x - tx * e1z, qz = tx * e1y - ty * e1x;
			final v = (dx * qx + dy * qy + dz * qz) * inv;
			if (v < 0 || u + v > 1)
				continue;
			final t = (e2x * qx + e2y * qy + e2z * qz) * inv;
			if (t >= 0 && (best < 0 || t < best))
				best = t;
		}
		return best;
	}
}

/** Holds the ribbon of a `trail` line that holds no more where its point was in the world (it grows
 *  no more there), and takes it away when its time is over. */
private class TrailOut3D extends h3d.scene.Object {
	var left:Float;

	public function new(parent:h3d.scene.Object, seconds:Float) {
		super(parent);
		left = seconds;
	}

	override function sync(ctx:h3d.scene.RenderContext) {
		super.sync(ctx);
		left -= ctx.elapsedTime;
		if (left <= 0)
			remove();
	}
}

/** What is kept of a skinned mesh of a thing: where its vertices are in the world now. */
private class Posed3D {
	/** Counts every time the joints moved. */
	public var moved = 0;
	public var frame = -1;
	public var at:Null<haxe.ds.Vector<hxd.impl.Float32>> = null;
	/** The `moved` that `at` is of. */
	public var atMoved = -1;

	public function new() {}
}

/** An `animation` line that holds, worked out. */
private typedef Clip3D = {
	name:String,
	clip:String,
	loop:Bool,
	speed:Float,
	events:Array<{seconds:Float, name:String}>,
	line:Int,
};

/**
	A `#name programmable3d(…) { … }` built: one model in a 3D scene, with what it plays, which of its
	items it shows, where things attach to it and how it is tinted, all worked out from the
	programmable's parameters. Made by `MultiAnimBuilder.buildProgrammable3D`; added to a scene as any
	`h3d.scene.Object`.

	```haxe
	final knight = builder.buildProgrammable3D("knight", ["team" => 0x3060C0]);
	s3d.addChild(knight);
	knight.setParameter("anim", "run");
	knight.onEvent = name -> if (name == "step") dust();
	knight.point("hand").addChild(torch);
	```

	Every line of the block is read again whenever a parameter is set, so a thing whose parameter was
	set while shown is the thing built with that value. The animation playing goes on unless `play`
	now names another.
**/
@:access(bh.multianim.MultiAnimBuilder)
class Programmable3D extends h3d.scene.Object implements Live3D.Reloadable3D implements bh.base.TweenManager.TurnsKeeper3D {
	/** The shaders a `shader` line may name, each with its inputs. */
	public static var SHADERS(get, never):Map<String, Array<String>>;

	static inline function get_SHADERS()
		return MacroManimParser.SHADERS_3D;

	/** The programmable's name in its file. */
	public final programmableName:String;

	/** The model's own object, this thing's first child: `scale:` is on it. Another object after a
	 *  hot reload of the thing's file (`reloadFrom`). */
	public var model(default, null):h3d.scene.Object;

	/**
		The ground of the game's world, for the points written `point name: ground`: given a place of
		the world (`x`, `y`), the height of the ground there, with the way the ground faces put into
		`normal` (given as straight up: flat ground leaves it). Null (as given): no ground is known, and
		such a point is where its line writes it, flat. hx-multianim knows no height map: the game has
		one, and this is how a thing's shadow or mark lies along it.

		It is the ground of what is in the game's own scene. A `Scene3D` may have another for its things
		(`scene.ground`), and a `bh.ui.View3D` has its own (`view.ground`, none as given): what a view
		shows is never laid on this one unasked (`World3D`).

		```haxe
		Programmable3D.worldGround = (x, y, normal) -> {
		    hills.normalAt(x, y, normal);
		    return hills.heightAt(x, y);
		};
		```
	**/
	public static var worldGround:Null<World3D.Ground3D> = null;

	/** This thing's own ground, in place of its scene's, its view's or `worldGround` (a thing on a bridge). */
	public var ground:Null<World3D.Ground3D> = null;

	/** Told of an animation's `event` as the animation reaches it. */
	public dynamic function onEvent(name:String):Void {}

	/** Given each warning of a thing (an event past its clip's end, found after the thing was built):
	 *  a trace, until a game or a test puts something else here. */
	public static dynamic function warn(message:String):Void {
		trace('Warning: ' + message);
	}

	/** The angles it was last turned by (a tween's `Turn`, a scene's `turn:`), kept with it. */
	var turns:Null<bh.base.TweenManager.Turns3D> = null;

	public function turnsOf(thing:h3d.scene.Object):Null<bh.base.TweenManager.Turns3D> {
		if (thing != this)
			return null;
		var t = turns;
		if (t == null) {
			t = new bh.base.TweenManager.Turns3D();
			turns = t;
		}
		return t;
	}

	/** The warnings given, each once (`checkEvents`). */
	static final warned = new Map<String, Bool>();
	/** True once the thing is built: what is refused while it is built is a warning after. */
	var built = false;
	/** How long each clip asked about is, in seconds at its own speed; under 0 for one the model has not. */
	final clipLengths:Map<String, Float> = [];

	/** Told when an animation that does not loop reaches its end, by the animation's name. */
	public dynamic function onAnimationEnd(name:String):Void {}

	var builder:MultiAnimBuilder;
	var node:Node;
	var def:Programmable3DDef;
	var clipSource:Model3D;
	final inputs:Map<String, Dynamic> = [];
	var materials:Array<h3d.mat.Material> = [];
	/** The model's items a `part` line may show: what hangs on a joint, and what a part line names. */
	final items:Map<String, h3d.scene.Object> = [];
	var hasParts = false;
	final points:Map<String, h3d.scene.Object> = [];
	final joints:Map<String, h3d.scene.Object> = [];
	final shaders:Map<String, hxsl.Shader> = [];
	final numbers:Map<String, Float> = [];
	final strings:Map<String, String> = [];
	final colors:Map<String, Int> = [];
	/** What the `attach` lines that hold now have put on their points, by the line's place in the block. */
	final attached:Map<Int, {point:String, key:String, object:h3d.scene.Object, thing:Null<Programmable3D>, materials:Array<h3d.mat.Material>}> = [];
	var playing:Null<{name:String, clip:String, instance:h3d.anim.Animation, baseSpeed:Float, finished:Bool}> = null;
	/** The `interactive` lines that hold now, by the line's place in the block. */
	final taking:Map<Int, Interactive3D> = [];
	/** The `interactive(bounds, …)` lines among them: their box is the model's, taken after the lines are read. */
	final boundsOf:Array<Interactive3D> = [];
	/** The boxes are taken again at the next frame: read since, with nothing yet where its joint is. */
	var boundsStale = false;
	/** The skinned meshes asked about, each with where its vertices are now. */
	final skins = new haxe.ds.ObjectMap<h3d.scene.Skin, Posed3D>();
	final rebuildListeners:Array<Void -> Void> = [];
	/** The model's materials as its file made them: what stands again when no `material` line holds. */
	final originals:Array<{m:h3d.mat.Material, color:h3d.Vector4, texture:Null<h3d.mat.Texture>, blend:h3d.mat.BlendMode, lights:Bool, casts:Bool, receives:Bool, fog:Null<Bool>, mark:Null<Bool>}> = [];
	/** `shader outline`'s pass on each material it is on. */
	final outlines:Array<{m:h3d.mat.Material, pass:h3d.mat.Pass, shader:Outline3D}> = [];
	/** What the `pin`, `particles`, `trail` and `beam` lines that hold now have made, by the line's place in the block. */
	final pinned:Map<Int, Pin3D> = [];
	/** The pins in the order written: listed once, and again when a pin line starts or stops holding. */
	var pinsListed:Null<Array<Pin3D>> = null;
	final sparks:Map<Int, {key:String, parts:Particles3D}> = [];
	final trails:Map<Int, h3d.scene.Trail> = [];
	/** What a `particles` or `trail` line that holds no more has left to run out, by the line's place:
	 *  one for a line (`letSparksOut`, `letTrailOut`). */
	final sparksOut:Map<Int, Particles3D> = [];
	final trailsOut:Map<Int, TrailOut3D> = [];
	final beams:Map<Int, {from:h3d.scene.Object, to:h3d.scene.Object, beam:Beam3D}> = [];
	/** The points written `ground` that hold now, each with where its line writes it. */
	final grounded:Array<{point:h3d.scene.Object, x:Float, y:Float, z:Float, rx:Float, ry:Float, rz:Float}> = [];
	/** They are where they are written: no ground was given at the last frame. */
	var groundedAsWritten = true;
	/** The textures `texture: drawn(…)` drew, by the line's place in the block. */
	final drawnTextures:Map<Int, {key:String, texture:h3d.mat.Texture}> = [];
	var outlineSaid:Null<{color:h3d.Vector, size:Float}> = null;
	/** The sizes the model has now, when it is a shape. */
	var shapeSize:Null<String> = null;
	/** The shape's own mesh, when the model is a shape: a game may put what it likes under the model. */
	var shapeMesh:Null<h3d.scene.Mesh> = null;
	/** Out of its scene (or disposed) since it last drew: nothing is drawn; and a line waits to be. */
	var drawnFreed = false;

	var drawnWaits = false;

	function new(builder:MultiAnimBuilder, name:String, node:Node, def:Programmable3DDef, ?parameters:Map<String, Dynamic>) {
		super();
		this.name = name;
		this.programmableName = name;
		this.builder = builder;
		this.node = node;
		this.def = def;
		setup();
		if (parameters != null)
			for (key => value in parameters) {
				Block3D.checkKnown(def.parameters, key, 'programmable3d #' + name);
				inputs.set(key, Block3D.givenValue(def.parameters, key, value));
			}
		apply();
		built = true;
	}

	/** What the block needs before any of its lines is read: the model, its items, its points, and
	 *  what is refused whether its line holds or not. */
	function setup():Void {
		final shape = def.shape;
		final source = shape != null ? Shapes3D.model(shape.kind, def.model) : loaded(def.model, def.line, "model");
		final clips = def.clips;
		clipSource = clips != null ? loaded(clips, def.line, "clips") : source;
		clipLengths.clear();
		model = source.makeObject();
		addChildAt(model, 0);
		shapeMesh = shape != null ? Std.downcast(model.getChildAt(0), h3d.scene.Mesh) : null;
		materials = model.getMaterials();
		for (m in materials)
			originals.push({
				m: m,
				color: m.color.clone(),
				texture: m.texture,
				blend: m.blendMode,
				lights: m.mainPass.enableLights,
				fog: null,
				mark: null,
				casts: m.castShadows,
				receives: m.receiveShadows
			});

		collectItems(model);
		var parts = false;
		for (line in def.statements) {
			switch line.kind {
				case S3Part(names):
					parts = true;
					for (n in names) {
						switch n {
							case RVString(written): items.set(written, itemNamed(written, line, "part"));
							default:
						}
					}
				case S3Point(pointName, _, _, _, _, _, _):
					if (!points.exists(pointName)) {
						final p = new h3d.scene.Object(this);
						p.name = pointName;
						points.set(pointName, p);
					}
				case S3Attach(_, A3Thing(thingName, args, ext)):
					// refused when built, whether its line holds now or not
					final target = try builder.importedBuilder(ext).getProgrammable3DDef(thingName) catch (e:BuilderError) throw fail(line.line, 'attach: ' + e.message);
						for (arg in args.keys())
						if (!target.def.parameters.exists(arg))
							throw fail(line.line, 'attach ' + thingName + ': it has no parameter "' + arg + '" (' + keysOf(target.def.parameters) + ')');
				case S3Pin(_, pinnedName, args, _):
					// refused when built, whether its line holds now or not
					final defs = parametersOf2D(pinnedName, line, "pin");
					for (arg in args.keys())
						if (!defs.exists(arg))
							throw fail(line.line, 'pin ' + pinnedName + ': it has no parameter "' + arg + '" (' + keysOf(defs) + ')');
				case S3Material(_, _, drawn) if (drawn != null):
					final defs = parametersOf2D(drawn.name, line, "material: drawn");
					for (arg in drawn.args.keys())
						if (!defs.exists(arg))
							throw fail(line.line, 'material: drawn ' + drawn.name + ': it has no parameter "' + arg + '" (' + keysOf(defs) + ')');
				case S3Particles(_, RVString(particlesName)):
					try builder.getParticles3DDef(particlesName) catch (e:BuilderError) throw fail(line.line, 'particles: ' + e.message);
				default:
			}
		}
		hasParts = parts;
	}

	// ---- a hot reload ----

	override function onAdd() {
		super.onAdd();
		Live3D.add(this);
		if (drawnFreed) {
			// back in a scene that is drawn: the pictures freed when it left are drawn again
			drawnFreed = false;
			if (drawnWaits) {
				drawnWaits = false;
				apply();
			}
		}
	}

	override function onRemove() {
		Live3D.remove(this);
		freeDrawn();
		// what a `particles` or `trail` line that holds no more left to run out goes with the thing
		for (s in sparksOut)
			s.remove();
		sparksOut.clear();
		for (t in trailsOut)
			t.remove();
		trailsOut.clear();
		super.onRemove();
	}

	/** The pictures drawn for it (`texture: drawn(…)`) are freed when it leaves its scene, as Heaps frees
	 *  what an object out of its scene holds on the GPU. */
	function freeDrawn():Void {
		// none is drawn until it is in a scene again: a parameter set meanwhile draws nothing that would stay
		drawnFreed = true;
		for (d in drawnTextures) {
			drawnWaits = true;
			if (!d.texture.isDisposed())
				d.texture.dispose();
		}
	}

	/** Takes the thing out of its scene and frees what it holds on the GPU: for one that is no longer
	 *  wanted and was never in a scene that was drawn (one that was frees it as it leaves; Heaps tells
	 *  a thing nothing when it leaves a scene that was never drawn). */
	public function dispose():Void {
		remove();
		freeHeld();
	}

	/** `freeDrawn` for the thing and for the things attached to it, which are told nothing either when
	 *  what holds them was never in a scene that was drawn. Its pins are no longer a reload's to read. */
	function freeHeld():Void {
		freeDrawn();
		for (p in pinned)
			doneWith(p.result);
		for (a in attached) {
			final held = a.thing;
			if (held != null)
				held.freeHeld();
		}
	}

	/** A pin the thing has no more: off the screen, and no longer a reload's to read. */
	static function unpin(gone:Pin3D):Void {
		gone.object.remove();
		doneWith(gone.result);
	}

	/** A 2D result the thing built and has no more use for is taken off the list a hot reload builds
	 *  again from: one never put in a scene stays on it otherwise, built again on every reload. */
	static inline function doneWith(result:BuilderResult):Void {
		#if MULTIANIM_DEV
		final handle = result.reloadHandle;
		if (handle != null) {
			handle.registry.unregister(handle);
			result.reloadHandle = null;
		}
		#end
	}

	public function reloadSource():String {
		return builder.sourceName;
	}

	public function reloadLabel():String {
		return "programmable3d:" + programmableName;
	}

	public function reloadRank():Int {
		return Live3D.THING;
	}

	public function reloadStale():Bool {
		return false;
	}

	/**
		Reads the thing again from its file as `next` has it (a hot reload; `Live3D` does it for every
		thing in a scene): the block of the same name, its model made again, with the parameters the
		thing was given (one the block no longer has, or an enum's value it no longer has, is left
		out) and its points kept by name with whatever the game put on them. An animation playing
		starts again. False, and nothing done, when the thing is read from `next` already. When the
		file has no such block now, or the block cannot be built, the thing is put back as it was and
		the error is thrown.
	**/
	public function reloadFrom(next:MultiAnimBuilder):Bool {
		if (next == builder)
			return false;
		final found = next.getProgrammable3DDef(programmableName);
		final wasBuilder = builder, wasNode = node, wasDef = def, wasInputs = inputs.copy();
		final wasPoints = points.copy();
		takeDown();
		builder = next;
		node = found.node;
		def = found.def;
		for (key in [for (k in inputs.keys()) k])
			if (!acceptsParameterValue(key, inputs.get(key)))
				inputs.remove(key);
		try {
			setup();
			// out of the lines' reach while they are read, and gone once every line was taken
			final unwritten = pointsNotWritten();
			apply();
			for (gone in unwritten)
				gone.remove();
		} catch (e:Dynamic) {
			takeDown();
			// the points it had, each with what the game put on it: one the refused block made goes, one
			// it wrote no more is the thing's again
			for (made in points)
				if (wasPoints.get(made.name) != made)
					made.remove();
			points.clear();
			for (pointName => had in wasPoints)
				points.set(pointName, had);
			builder = wasBuilder;
			node = wasNode;
			def = wasDef;
			inputs.clear();
			for (key => value in wasInputs)
				inputs.set(key, value);
			setup();
			apply();
			throw e;
		}
		return true;
	}

	/** Takes away the model and everything the block's lines made; the points stay, each where the
	 *  thing is, with what the game put on them. */
	function takeDown():Void {
		for (p in pinned)
			unpin(p);
		pinned.clear();
		pinsListed = null;
		for (s in sparks)
			s.parts.remove();
		sparks.clear();
		for (t in trails)
			t.remove();
		trails.clear();
		for (s in sparksOut)
			s.remove();
		sparksOut.clear();
		for (t in trailsOut)
			t.remove();
		trailsOut.clear();
		for (b in beams)
			b.beam.remove();
		beams.clear();
		for (d in drawnTextures)
			d.texture.dispose();
		drawnTextures.clear();
		for (t in taking)
			t.dispose();
		taking.clear();
		boundsOf.resize(0);
		for (a in attached)
			letGo(a);
		attached.clear();
		// on the model's materials, which go with it
		shaders.clear();
		outlines.resize(0);
		if (playing != null) {
			model.stopAnimation();
			playing = null;
		}
		for (p in points)
			p.follow = null;
		grounded.resize(0);
		model.remove();
		shapeSize = null;
		shapeMesh = null;
		items.clear();
		joints.clear();
		originals.resize(0);
		materials = [];
		for (skin in [for (k in skins.keys()) k])
			skins.remove(skin);
		numbers.clear();
		strings.clear();
		colors.clear();
	}

	/** The points the block no longer writes, taken from the thing's points: each goes, with what was on
	 *  it, once the block has been read (`reloadFrom`). */
	function pointsNotWritten():Array<h3d.scene.Object> {
		final written = new Map<String, Bool>();
		for (line in def.statements) {
			switch line.kind {
				case S3Point(pointName, _, _, _, _, _, _): written.set(pointName, true);
				default:
			}
		}
		final unwritten:Array<h3d.scene.Object> = [];
		for (name in [for (k in points.keys()) k]) {
			if (!written.exists(name)) {
				final gone = points.get(name);
				if (gone != null)
					unwritten.push(gone);
				points.remove(name);
			}
		}
		return unwritten;
	}

	/** What an `attach` line put on its point comes off it. Another `programmable3d` frees what was drawn
	 *  for it too: out of a scene that is drawn it would be told nothing as it leaves. */
	function letGo(a:{object:h3d.scene.Object, thing:Null<Programmable3D>}):Void {
		final held = a.thing;
		if (held != null)
			held.dispose();
		else
			a.object.remove();
	}

	/** A model of a file, for the line that names it: a file the loader cannot give is the line's error. */
	function loaded(file:String, line:Int, what:String):bh.base.Model3D {
		return try builder.resourceLoader.loadModel(file) catch (e:BuilderError) throw e catch (e:Dynamic) throw fail(line, what + ': ' + Std.string(e));
	}

	// ---- parameters ----

	/** Sets one parameter and reads the block again with it. An enum takes one of its values by name
	 *  or by its index, a number a number or its text, a colour a number or its name, as a 2D
	 *  programmable's does. The value it has already changes nothing: the block is not read again. */
	public function setParameter(name:String, value:Dynamic):Void {
		Block3D.checkKnown(def.parameters, name, 'programmable3d #' + programmableName);
		final given = Block3D.givenValue(def.parameters, name, value);
		final before = inputs.get(name);
		final had = inputs.exists(name);
		if (had && Block3D.sameValue(before, given))
			return;
		inputs.set(name, given);
		try {
			apply();
		} catch (e:Dynamic) {
			// a refused value is not kept (the next set would report it again), and what the block made
			// of the value before stands again
			if (had) inputs.set(name, before) else inputs.remove(name);
			try apply() catch (again:Dynamic) {}
			throw e;
		}
	}

	/** Refuses a parameter no tween can move: one the block has not, and one that is no number. */
	public function checkParameterNumber(name:String):Void {
		Block3D.checkNumber(def.parameters, name, 'programmable3d #' + programmableName);
	}

	/** Sets a parameter to a number on its way to another, as a tween does every frame: a whole-number
	 *  parameter takes the nearest whole number, within what it can hold (`Block3D.numberFor`). */
	public function setParameterNumber(name:String, value:Float):Void {
		setParameter(name, Block3D.numberFor(def.parameters, name, value));
	}

	/** Sets several parameters and reads the block once (not at all when each has that value already).
	 *  Returns whether the block was read. */
	public function setParameters(values:Map<String, Dynamic>):Bool {
		for (key in values.keys())
			Block3D.checkKnown(def.parameters, key, 'programmable3d #' + programmableName);
		final given = [for (key => value in values) key => Block3D.givenValue(def.parameters, key, value)];
		var changed = false;
		for (key => value in given)
			if (!inputs.exists(key) || !Block3D.sameValue(inputs.get(key), value))
				changed = true;
		if (!changed)
			return false;
		final before = inputs.copy();
		for (key => value in given)
			inputs.set(key, value);
		try {
			apply();
		} catch (e:Dynamic) {
			inputs.clear();
			for (key => value in before)
				inputs.set(key, value);
			try apply() catch (again:Dynamic) {}
			throw e;
		}
		return true;
	}

	/** The value a parameter was given (null: never given, so its default). */
	public function getParameter(name:String):Dynamic {
		return inputs.get(name);
	}

	/** The number a parameter has now: what it was given, or its default. For a float, an int or a
	 *  range: what a tween starts from. */
	public function parameterNumber(name:String):Float {
		return Block3D.numberOf(def.parameters, inputs, name, 'programmable3d #' + programmableName);
	}

	/** The number an input of a shader of this thing has now: `flash`'s `amount`, `outline`'s `size`.
	 *  An error when no line of that shader holds, or the input is not a number. */
	public function shaderInput(shader:String, input:String):Float {
		final now = shaderInputNow(shader, input);
		if (now == null)
			throw builder.builderErrorAt(node, 'programmable3d #' + programmableName + ': no shader ' + shader + ' line holds now');
		return now;
	}

	/** Refuses a shader's input no tween or code can set on this thing: an input the shader has not, and
	 *  a shader the block has no line of at all (one whose line does not hold now is no error). */
	public function checkShaderInput(shader:String, input:String):Void {
		shaderInputNow(shader, input);
		final kind = shader.toLowerCase();
		for (line in def.statements) {
			switch line.kind {
				case S3Shader(k, _) if (k.toLowerCase() == kind): return;
				default:
			}
		}
		throw builder.builderErrorAt(node, 'programmable3d #' + programmableName + ' has no shader ' + shader + ' line');
	}

	/** `shaderInput`, or null while no line of that shader holds. An error when the shader has no such
	 *  number input. */
	public function shaderInputNow(shader:String, input:String):Null<Float> {
		switch shader.toLowerCase() + "." + input.toLowerCase() {
			case "flash.amount":
				final s = shaders.get("flash");
				return s != null ? cast(s, Flash3D).amount : null;
			case "outline.size":
				return outlines.length > 0 ? outlines[0].shader.size : null;
			default:
				throw builder.builderErrorAt(node, 'programmable3d #' + programmableName + ': shader ' + shader + ' has no number input "' + input
					+ '" (flash: amount, outline: size)');
		}
	}

	/** Sets a number a shader of this thing takes, over what its line says, until the thing is read
	 *  again (a parameter set): what a tween moves (`Tween3DProperty.ShaderInput`). Nothing while no
	 *  line of that shader holds (a tween goes on over a line that stopped holding); an error when the
	 *  shader has no such number input. */
	public function setShaderInput(shader:String, input:String, value:Float):Void {
		if (shaderInputNow(shader, input) == null)
			return;
		switch shader.toLowerCase() + "." + input.toLowerCase() {
			case "flash.amount":
				final s = shaders.get("flash");
				if (s != null)
					cast(s, Flash3D).amount = hxd.Math.clamp(value, 0, 1);
			default:
				for (o in outlines)
					o.shader.size = value;
		}
	}

	// ---- what a game reads ----

	/** The place a `point name:` line gives, to attach to (`addChild`) or to pin over
	 *  (`h2d.ObjectFollower`). Hidden, with what is attached to it, while no line of it holds. */
	public function point(name:String):h3d.scene.Object {
		final p = points.get(name);
		if (p == null)
			throw builder.builderErrorAt(node, 'programmable3d #' + programmableName + ' has no point "' + name + '" (' + keysOf(points) + ')');
		return p;
	}

	public function hasPoint(name:String):Bool {
		return points.exists(name);
	}

	/** What the `attach` lines that hold now have put on a point, in the order written: a model's
	*  object, or the `Programmable3D` of another block. */
	public function attachments(point:String):Array<h3d.scene.Object> {
		final indexes = [for (i in attached.keys()) i];
		indexes.sort(Reflect.compare);
		final out:Array<h3d.scene.Object> = [];
		for (i in indexes) {
			final a = attached.get(i);
			if (a != null && a.point == point)
				out.push(a.object);
		}
		return out;
	}

	/** True when the block has a `pin` line, or something attached to it has: `bh.ui.Pins3D` keeps them. */
	public function hasPins():Bool {
		for (line in def.statements)
			if (line.kind.match(S3Pin(_, _, _, _)))
				return true;
		for (a in attached) {
			final t = a.thing;
			if (t != null && t.hasPins())
				return true;
		}
		return false;
	}

	/** The `pin` lines that hold now, in the order written, with those of the things attached. */
	public function pinsNow(?into:Array<Pin3D>):Array<Pin3D> {
		final out = into != null ? into : [];
		var listed = pinsListed;
		if (listed == null) {
			// (asked every frame by the layer that places them: put in order once)
			listed = [];
			final indexes = [for (i in pinned.keys()) i];
			indexes.sort(Reflect.compare);
			for (i in indexes) {
				final pin = pinned.get(i);
				if (pin != null)
					listed.push(pin);
			}
			pinsListed = listed;
		}
		for (pin in listed)
			out.push(pin);
		for (a in attached) {
			final t = a.thing;
			if (t != null)
				t.pinsNow(out);
		}
		return out;
	}

	/** The pieces the `particles` lines that hold now have put on a point, in the order written. */
	public function particlesOn(point:String):Array<Particles3D> {
		final at = points.get(point);
		final indexes = [for (i in sparks.keys()) i];
		indexes.sort(Reflect.compare);
		final out:Array<Particles3D> = [];
		for (i in indexes) {
			final s = sparks.get(i);
			if (s != null && s.parts.parent == at)
				out.push(s.parts);
		}
		return out;
	}

	/** Whether the block has an `interactive` line, one that holds now or not: a view gives such a
	 *  thing's lines to its pointer layer. */
	public function hasInteractives():Bool {
		for (line in def.statements)
			if (line.kind.match(S3Interactive(_, _, _, _, _)))
				return true;
		return false;
	}

	/** The `interactive` lines that hold now, in the order written: the shapes of the thing that take the
	 *  pointer. One whose id or metadata a parameter changed is a new object. */
	public function interactives():Array<Interactive3D> {
		final indexes = [for (i in taking.keys()) i];
		indexes.sort(Reflect.compare);
		final out:Array<Interactive3D> = [];
		for (i in indexes) {
			final t = taking.get(i);
			if (t != null)
				out.push(t);
		}
		return out;
	}

	/** Takes the box of every `interactive(bounds, …)` and `interactive(mesh, …)` again from the model as
	 *  it is shown and posed now: the box round every mesh shown, of the model and of what is attached,
	 *  in the thing's own space, a skinned mesh as its joints hold it. `UIInteractives3D` takes it every
	 *  frame; it is also taken whenever the block is read (a parameter set) and at the thing's next
	 *  frame in a scene, when what hangs on a joint is where the joint is. */
	public function refreshBounds():Void {
		if (boundsOf.length == 0)
			return;
		final all = new h3d.col.Bounds();
		final inv = getInvPos();
		eachMesh(mesh -> addBounds(mesh, all, inv));
		if (all.isEmpty()) {
			// nothing of the model is shown: a point no ray meets for long
			all.setMin(new h3d.col.Point(0, 0, 0));
			all.setMax(new h3d.col.Point(0, 0, 0));
		}
		for (t in boundsOf)
			t.box.load(all);
	}

	/** How far along a ray of the world the model as it is drawn now is first met: the nearest triangle
	 *  of every mesh shown, of the model and of what is attached, a skinned mesh in the pose it is in.
	 *  -1 when the ray meets none. A triangle is met from either side. */
	public function meshDistance(ray:h3d.col.Ray):Float {
		var dx = ray.lx, dy = ray.ly, dz = ray.lz;
		final length = Math.sqrt(dx * dx + dy * dy + dz * dz);
		if (!(length > 0))
			return -1;
		dx /= length;
		dy /= length;
		dz /= length;
		var best = -1.0;
		eachMesh(mesh -> {
			final d = distanceTo(mesh, ray.px, ray.py, ray.pz, dx, dy, dz);
			if (d >= 0 && (best < 0 || d < best))
				best = d;
		});
		return best;
	}

	/** Every mesh of the thing that is drawn now: the model's, and those of what is attached. */
	function eachMesh(each:h3d.scene.Mesh -> Void):Void {
		meshesUnder(model, each);
		for (a in attached) {
			final p = points.get(a.point);
			if (p == null || p.visible)
				meshesUnder(a.object, each);
		}
	}

	/** The box round every mesh shown under `object`, in `object`'s own space, a skinned mesh as its
	 *  joints hold it now (as it stands in its file when they have not been placed yet). Empty when
	 *  nothing of it is shown. For what is no `programmable3d` too, a model's own object or a shape:
	 *  `bh.ui.ModelView3D` sizes its picture by it. */
	public static function boxOf(object:h3d.scene.Object):h3d.col.Bounds {
		final all = new h3d.col.Bounds();
		final inv = object.getInvPos();
		meshesUnder(object, mesh -> {
			final skin = Std.downcast(mesh, h3d.scene.Skin);
			if (skin != null) {
				final rest = Triangles3D.of(skin.primitive);
				final reach = rest != null && weighted(skin, rest) ? rest.reach : null;
				skin.getAbsPos();
				@:privateAccess if (skin.jointsUpdated)
					skin.syncJoints();
				final palette = @:privateAccess skin.currentPalette;
				if (reach != null && palette != null) {
					final m = new h3d.Matrix();
					var any = false;
					for (b in 0...reach.length) {
						final box = reach[b];
						if (box == null || b >= palette.length)
							continue;
						m.multiply3x4(palette[b], inv);
						final now = box.clone();
						now.transform(m);
						all.add(now);
						any = true;
					}
					if (any)
						return;
				}
			}
			final own = try mesh.primitive.getBounds() catch (e:Dynamic) null;
			if (own != null && !own.isEmpty())
				all.add(placed(own, mesh.getAbsPos(), inv));
		});
		return all;
	}

	/** How many primitives have their triangles kept now. */
	static function trianglesKept():Int {
		return Triangles3D.kept();
	}

	static function meshesUnder(o:h3d.scene.Object, each:h3d.scene.Mesh -> Void):Void {
		if (!o.visible)
			return;
		// a beam (its line and its picture), a trail and particles are drawn from a thing and are no part
		// of its model: a box or a ray that took them would reach as far as they do
		if (Std.isOfType(o, Beam3D) || Std.isOfType(o, h3d.scene.Trail) || Std.isOfType(o, h3d.parts.Particles))
			return;
		final mesh = Std.downcast(o, h3d.scene.Mesh);
		// a Graphics is an outline of our own (`debug`), or a game's: no part of the model
		if (mesh != null && mesh.primitive != null && !Std.isOfType(o, h3d.scene.Graphics))
			each(mesh);
		for (child in o)
			meshesUnder(child, each);
	}

	/** The box round a mesh's own box where `inv` leads to from its place in the world. The two in one go:
	 *  a box taken in the world first is the larger the more the thing is turned. */
	static function placed(own:h3d.col.Bounds, at:h3d.Matrix, inv:h3d.Matrix):h3d.col.Bounds {
		final m = new h3d.Matrix();
		m.multiply3x4(at, inv);
		final box = own.clone();
		box.transform(m);
		return box;
	}

	/** Adds the box of a mesh, in the space `inv` leads to. Not through Heaps' `getBounds`: a skinned
	 *  mesh answers that from the reach of each joint as Heaps works it out, which is as large as the
	 *  world for a skeleton with joints that move no vertex (the control bones of a rig). */
	function addBounds(mesh:h3d.scene.Mesh, into:h3d.col.Bounds, inv:h3d.Matrix):Void {
		final skin = Std.downcast(mesh, h3d.scene.Skin);
		if (skin != null && addReach(skin, into, inv))
			return;
		final own = try mesh.primitive.getBounds() catch (e:Dynamic) null;
		if (own != null && !own.isEmpty())
			into.add(placed(own, mesh.getAbsPos(), inv));
	}

	/** Adds the box round a skinned mesh as its joints hold it now: what each joint moves, where the
	 *  joint has taken it. False for a mesh whose weights cannot be read (it counts as it stands in its
	 *  file then). */
	function addReach(skin:h3d.scene.Skin, into:h3d.col.Bounds, inv:h3d.Matrix):Bool {
		final rest = Triangles3D.of(skin.primitive);
		if (rest == null || !weighted(skin, rest))
			return false;
		final reach = rest.reach;
		if (reach == null)
			return false;
		synced(skin);
		final palette = @:privateAccess skin.currentPalette;
		final m = new h3d.Matrix();
		var any = false;
		for (b in 0...reach.length) {
			final box = reach[b];
			if (box == null || b >= palette.length)
				continue;
			m.multiply3x4(palette[b], inv);
			final now = box.clone();
			now.transform(m);
			into.add(now);
			any = true;
		}
		return any;
	}

	/** A skinned mesh's weights, read when first asked, and with them what each joint moves. False when
	 *  they cannot be read. */
	static function weighted(skin:h3d.scene.Skin, rest:Triangles3D):Bool {
		final data = skin.getSkinData();
		if (data == null)
			return false;
		if (data.vertexWeights == null) {
			final hmd = Std.downcast(skin.primitive, h3d.prim.HMDModel);
			if (hmd == null)
				return false;
			try
				hmd.loadSkin(data)
			catch (e:Dynamic)
				return false;
		}
		final weights = data.vertexWeights, joints = data.vertexJoints;
		final count = data.vertexCount, bones = data.bonesPerVertex;
		if (weights == null || joints == null || rest.positions.length < count * 3 || weights.length < count * bones || joints.length < count * bones)
			return false;
		if (rest.reach == null) {
			final reach:Array<Null<h3d.col.Bounds>> = [];
			final from = rest.positions;
			for (i in 0...count) {
				for (k in 0...bones) {
					final at = i * bones + k;
					if (weights[at] == 0)
						continue;
					final b = joints[at];
					if (b < 0)
						continue;
					var box = reach[b];
					if (box == null) {
						box = new h3d.col.Bounds();
						reach[b] = box;
					}
					box.addPos(from[i * 3], from[i * 3 + 1], from[i * 3 + 2]);
				}
			}
			rest.reach = reach;
		}
		return true;
	}

	/** A skinned mesh with its joints where the animation has them now, and whether they moved since it
	 *  was last asked. */
	function synced(skin:h3d.scene.Skin):Posed3D {
		var state = skins.get(skin);
		if (state == null) {
			state = new Posed3D();
			skins.set(skin, state);
		}
		// its place first: a thing that moved has joints to place again
		skin.getAbsPos();
		@:privateAccess {
			if (skin.jointsUpdated) {
				state.moved++;
				skin.syncJoints();
			}
		}
		final frame = hxd.Timer.frameCount;
		if (frame != state.frame) {
			state.frame = frame;
			state.moved++;
		}
		return state;
	}

	/** Where a skinned mesh's vertices are in the world now, as the picture has them: each one moved by
	 *  its joints. Worked out again only after the joints moved. Null when its weights cannot be read. */
	function posedOf(skin:h3d.scene.Skin, rest:Triangles3D):Null<haxe.ds.Vector<hxd.impl.Float32>> {
		if (!weighted(skin, rest))
			return null;
		final state = synced(skin);
		var at = state.at;
		final data = skin.getSkinData();
		final count = data.vertexCount, bones = data.bonesPerVertex;
		if (at != null && at.length == count * 3 && state.atMoved == state.moved)
			return at;
		if (at == null || at.length != count * 3) {
			at = new haxe.ds.Vector<hxd.impl.Float32>(count * 3);
			state.at = at;
		}
		final palette = @:privateAccess skin.currentPalette;
		final weights = data.vertexWeights, joints = data.vertexJoints, from = rest.positions;
		final abs = skin.getAbsPos();
		for (i in 0...count) {
			final x:Float = from[i * 3], y:Float = from[i * 3 + 1], z:Float = from[i * 3 + 2];
			var px = 0.0, py = 0.0, pz = 0.0, total = 0.0;
			for (k in 0...bones) {
				final w = weights[i * bones + k];
				if (w == 0)
					continue;
				final b = joints[i * bones + k];
				if (b < 0 || b >= palette.length)
					continue;
				final m = palette[b];
				px += (x * m._11 + y * m._21 + z * m._31 + m._41) * w;
				py += (x * m._12 + y * m._22 + z * m._32 + m._42) * w;
				pz += (x * m._13 + y * m._23 + z * m._33 + m._43) * w;
				total += w;
			}
			if (total == 0) {
				// moved by no joint: where the mesh itself is
				px = x * abs._11 + y * abs._21 + z * abs._31 + abs._41;
				py = x * abs._12 + y * abs._22 + z * abs._32 + abs._42;
				pz = x * abs._13 + y * abs._23 + z * abs._33 + abs._43;
			}
			at[i * 3] = px;
			at[i * 3 + 1] = py;
			at[i * 3 + 2] = pz;
		}
		state.atMoved = state.moved;
		return at;
	}

	/** How far along a ray of the world (its direction a unit) one mesh is first met, or -1. */
	function distanceTo(mesh:h3d.scene.Mesh, ox:Float, oy:Float, oz:Float, dx:Float, dy:Float, dz:Float):Float {
		final rest = Triangles3D.of(mesh.primitive);
		final skin = Std.downcast(mesh, h3d.scene.Skin);
		if (skin != null && rest != null) {
			final at = posedOf(skin, rest);
			if (at != null)
				return Triangles3D.nearest(at, rest.indexes, ox, oy, oz, dx, dy, dz);
		}
		// in the mesh's own space, the direction not made a unit there: a length of it is a unit of the world still
		final inv = mesh.getInvPos();
		final lx = ox * inv._11 + oy * inv._21 + oz * inv._31 + inv._41;
		final ly = ox * inv._12 + oy * inv._22 + oz * inv._32 + inv._42;
		final lz = ox * inv._13 + oy * inv._23 + oz * inv._33 + inv._43;
		final vx = dx * inv._11 + dy * inv._21 + dz * inv._31;
		final vy = dx * inv._12 + dy * inv._22 + dz * inv._32;
		final vz = dx * inv._13 + dy * inv._23 + dz * inv._33;
		final box = try mesh.primitive.getBounds() catch (e:Dynamic) null;
		if (box == null || box.isEmpty())
			return -1;
		final entry = boxEntry(box, lx, ly, lz, vx, vy, vz);
		if (entry < 0)
			return -1;
		// a primitive whose triangles cannot be read takes the pointer by its box
		return rest == null ? entry : Triangles3D.nearest(rest.positions, rest.indexes, lx, ly, lz, vx, vy, vz);
	}

	/** Where along a ray a box is entered (0 from inside it), or -1 when the ray misses it. */
	static function boxEntry(box:h3d.col.Bounds, ox:Float, oy:Float, oz:Float, dx:Float, dy:Float, dz:Float):Float {
		var near = 0.0;
		var far = Math.POSITIVE_INFINITY;
		inline function slab(low:Float, high:Float, from:Float, way:Float):Bool {
			if (Math.abs(way) < 1e-12)
				return from >= low && from <= high;
			var a = (low - from) / way;
			var b = (high - from) / way;
			if (a > b) {
				final swap = a;
				a = b;
				b = swap;
			}
			if (a > near) near = a;
			if (b < far) far = b;
			return near <= far;
		}
		if (!slab(box.xMin, box.xMax, ox, dx) || !slab(box.yMin, box.yMax, oy, dy) || !slab(box.zMin, box.zMax, oz, dz))
			return -1;
		return near;
	}

	/**
		The points written `ground` are laid on the game's ground: each under where its line writes it
		(x, y of the thing), as far off the ground as its z, its up the way the ground faces and its x
		the way the thing's is. What `syncRec` does each frame before anything of the thing is placed;
		a game that moved a thing and wants its points now calls it. With no ground given they are where
		they are written.
	**/
	public function layOnGround():Void {
		if (grounded.length == 0)
			return;
		final hook = ground != null ? ground : World3D.Worlds3D.groundOf(this);
		if (hook == null) {
			if (!groundedAsWritten) {
				groundedAsWritten = true;
				for (g in grounded) {
					g.point.setScale(1);
					g.point.setPosition(g.x, g.y, g.z);
					g.point.setRotation(g.rx, g.ry, g.rz);
				}
			}
			return;
		}
		groundedAsWritten = false;
		final abs = getAbsPos();
		final inv = getInvPos();
		final size = Math.sqrt(abs._11 * abs._11 + abs._12 * abs._12 + abs._13 * abs._13);
		final normal = new h3d.Vector();
		final m = new h3d.Matrix();
		final turned = new h3d.Matrix();
		for (g in grounded) {
			// under where the point is written, in the world
			final wx = g.x * abs._11 + g.y * abs._21 + abs._41;
			final wy = g.x * abs._12 + g.y * abs._22 + abs._42;
			normal.set(0, 0, 1);
			final height = hook(wx, wy, normal);
			var nx = normal.x, ny = normal.y, nz = normal.z;
			final nl = Math.sqrt(nx * nx + ny * ny + nz * nz);
			if (nl < 1e-9) {
				nx = 0;
				ny = 0;
				nz = 1;
			} else {
				nx /= nl;
				ny /= nl;
				nz /= nl;
			}
			// its x the way the thing's is, along the ground (the thing's y when its x stands on the ground)
			var fx = abs._11, fy = abs._12, fz = abs._13;
			var d = fx * nx + fy * ny + fz * nz;
			fx -= d * nx;
			fy -= d * ny;
			fz -= d * nz;
			var fl = Math.sqrt(fx * fx + fy * fy + fz * fz);
			if (fl < 1e-6 * size) {
				fx = abs._21;
				fy = abs._22;
				fz = abs._23;
				d = fx * nx + fy * ny + fz * nz;
				fx -= d * nx;
				fy -= d * ny;
				fz -= d * nz;
				fl = Math.sqrt(fx * fx + fy * fy + fz * fz);
			}
			if (fl < 1e-9)
				continue;
			fx /= fl;
			fy /= fl;
			fz /= fl;
			final lift = g.z * size;
			m.identity();
			m._11 = fx * size;
			m._12 = fy * size;
			m._13 = fz * size;
			m._21 = (ny * fz - nz * fy) * size;
			m._22 = (nz * fx - nx * fz) * size;
			m._23 = (nx * fy - ny * fx) * size;
			m._31 = nx * size;
			m._32 = ny * size;
			m._33 = nz * size;
			m._41 = wx + nx * lift;
			m._42 = wy + ny * lift;
			m._43 = height + nz * lift;
			if (g.rx != 0 || g.ry != 0 || g.rz != 0) {
				// its own turn first, then the ground's
				turned.initRotation(g.rx, g.ry, g.rz);
				turned.multiply3x4(turned, m);
				m.load(turned);
			}
			m.multiply3x4(m, inv);
			g.point.setTransform(m);
		}
	}

	override function syncRec(ctx:h3d.scene.RenderContext) {
		layOnGround();
		super.syncRec(ctx);
		if (heardNow.length > 0)
			hearAgain();
		if (boundsStale) {
			// every child has its place now: the joints, and what follows them
			boundsStale = false;
			refreshBounds();
		}
		if (!beams.keys().hasNext())
			return;
		// each beam from where its two points are now, in this thing's own space
		final inv = getInvPos();
		for (b in beams) {
			final from = b.from.getAbsPos(), to = b.to.getAbsPos();
			final a = new h3d.col.Point(from.tx, from.ty, from.tz), c = new h3d.col.Point(to.tx, to.ty, to.tz);
			a.transform(inv);
			c.transform(inv);
			b.beam.set(a.x, a.y, a.z, c.x, c.y, c.z);
			// its own sync came before its ends were known: laid again, so it is not a frame behind
			b.beam.relay(ctx);
		}
	}

	/** Told after the block is read again (a parameter set, whatever it changed). */
	public function addRebuildListener(fn:Void -> Void):Void {
		rebuildListeners.push(fn);
	}

	public function removeRebuildListener(fn:Void -> Void):Void {
		rebuildListeners.remove(fn);
	}

	/** True when the block declares a parameter of this name. */
	public function hasParameter(name:String):Bool {
		return def.parameters.exists(name);
	}

	/** `name` is declared, and when it is an enum `value` is one of its values (by name or index); another
	 *  kind's value is `setParameter`'s to check. */
	public function acceptsParameterValue(name:String, value:Dynamic):Bool {
		final d = def.parameters.get(name);
		if (d == null)
			return false;
		return switch d.type {
			case PPTEnum(values):
				if (Std.isOfType(value, String)) values.indexOf((cast value : String)) >= 0;
				else if (Std.isOfType(value, Int)) (cast value : Int) >= 0 && (cast value : Int) < values.length;
				else false;
			default: true;
		};
	}

	/** The name of the animation playing (an `animation` line's), or null. */
	public function animation():Null<String> {
		final p = playing;
		return p != null ? p.name : null;
	}

	/** True once an animation that does not loop has reached its end. */
	public function isFinished():Bool {
		final p = playing;
		return p != null && p.finished;
	}

	/** Plays the animation playing now from its start: a second throw while `play` still says throw. */
	public function replay():Void {
		final p = playing;
		if (p == null)
			return;
		p.instance.setFrame(0);
		p.finished = false;
		model.switchToAnimation(p.instance);
	}

	public function metaNumber(key:String, fallback:Float = 0):Float {
		final v = numbers.get(key);
		return v != null ? v : fallback;
	}

	public function metaString(key:String, fallback:String = ""):String {
		final v = strings.get(key);
		return v != null ? v : fallback;
	}

	public function metaColor(key:String, fallback:Int = 0):Int {
		final v = colors.get(key);
		return v != null ? v : fallback;
	}

	public function hasMeta(key:String):Bool {
		return numbers.exists(key) || strings.exists(key) || colors.exists(key);
	}

	// ---- reading the block ----

	function fail(line:Int, message:String):BuilderError {
		return builder.builderErrorAt(node, 'programmable3d #' + programmableName + ', line ' + line + ': ' + message);
	}

	static function keysOf<T>(map:Map<String, T>):String {
		final keys = [for (k in map.keys()) k];
		keys.sort(Reflect.compare);
		return keys.length == 0 ? "none" : keys.join(", ");
	}

	/** What hangs on a joint is an item: a sword in a hand, a helmet on a head. */
	@:access(h3d.scene.Object)
	function collectItems(o:h3d.scene.Object):Void {
		for (child in o) {
			if (child.follow != null && child.name != null)
				items.set(child.name, child);
			collectItems(child);
		}
	}

	function itemNamed(name:String, line:Statement3D, what:String):h3d.scene.Object {
		final known = items.get(name);
		if (known != null)
			return known;
		final found = named(model, name);
		if (found == null)
			throw fail(line.line, what + ': the model ' + def.model + ' has nothing named "' + name + '" (its items: ' + keysOf(items) + ')');
		return found;
	}

	/** An object of the model by its name; never one of a skin's joints, which are no objects. */
	static function named(o:h3d.scene.Object, name:String):Null<h3d.scene.Object> {
		if (o.name == name)
			return o;
		for (child in o) {
			final found = named(child, name);
			if (found != null)
				return found;
		}
		return null;
	}

	function apply():Void {
		builder.pushBuilderState();
		try {
			builder.currentNode = node;
			builder.builderParams = {callback: builder.defaultCallback};
			for (key in inputs.keys())
				Block3D.checkKnown(def.parameters, key, 'programmable3d #' + programmableName);
			builder.updateIndexedParamsFromDynamicMap(node, inputs, def.parameters);
			applyLines(held());
		} catch (e:Dynamic) {
			builder.popBuilderState();
			throw e;
		}
		builder.popBuilderState();
		if (rebuildListeners.length > 0)
			for (fn in rebuildListeners.copy())
				fn();
	}

	/** The lines whose conditions hold now, `@else` and `@default` read as over a 2D element's children. */
	function held():Array<Statement3D> {
		return Block3D.heldOf(builder, def.statements);
	}

	function applyLines(lines:Array<Statement3D>):Void {
		var scale = 1.0;
		final clips = new Map<String, Clip3D>();
		var play:Null<{name:String, blend:Float, line:Int}> = null;
		final shown = new Map<String, Bool>();
		final placed = new Map<String, Bool>();
		final wanted = new Map<String, Bool>();
		final kept = new Map<Int, Bool>();
		final takes = new Map<Int, Bool>();
		final pinsKept = new Map<Int, Bool>();
		final sparksKept = new Map<Int, Bool>();
		final trailsKept = new Map<Int, Bool>();
		final beamsKept = new Map<Int, Bool>();
		final drawnKept = new Map<Int, Bool>();
		outlineSaid = null;
		boundsOf.resize(0);
		grounded.resize(0);
		groundedAsWritten = true;

		final shape = def.shape;
		if (shape != null)
			fitShape(shape.kind, shape.sizes);

		// the file's own materials, then the shape's colour, then what the material lines that hold say
		for (o in originals) {
			final m = o.m;
			m.color.load(o.color);
			if (m.texture != o.texture)
				m.texture = o.texture;
			if (m.blendMode != o.blend)
				m.blendMode = o.blend;
			m.mainPass.enableLights = o.lights;
			o.fog = null;
			m.castShadows = o.casts;
			m.receiveShadows = o.receives;
		}
		final shapeColor = shape != null ? shape.color : null;
		if (shapeColor != null) {
			final c = builder.resolveAsColorInteger(shapeColor);
			for (m in materials)
				m.color.setColor(0xFF000000 | c);
		}

		for (line in lines) {
			switch line.kind {
				case S3Scale(value):
					scale = builder.resolveAsNumber(value);
					if (!(scale > 0))
						throw fail(line.line, 'scale: ' + scale + ' is not a size (a number over 0)');

				case S3Animation(name, clip, loop, speed, events):
					final times:Array<{seconds:Float, name:String}> = [];
					for (e in events)
						for (at in e.at)
							times.push({seconds: builder.resolveAsNumber(at), name: e.name});
					clips.set(name, {
						name: name,
						clip: builder.resolveAsString(clip),
						loop: loop,
						speed: speed != null ? builder.resolveAsNumber(speed) : 1.0,
						events: times,
						line: line.line,
					});

				case S3Play(animation, blend):
					play = {
						name: builder.resolveAsString(animation),
						blend: blend != null ? builder.resolveAsNumber(blend) : 0.0,
						line: line.line,
					};

				case S3Part(names):
					for (n in names) {
						final partName = builder.resolveAsString(n);
						if (!items.exists(partName)) {
							// a name that comes from a parameter must be an item already: what a part line
							// hides has to be known before any parameter is
							itemNamed(partName, line, "part");
							throw fail(line.line, 'part: "' + partName + '" hangs on no joint of the model, so it is no item of it;'
								+ ' name it in a part line as text ("' + partName + '") to make it one (items: ' + keysOf(items) + ')');
						}
						shown.set(partName, true);
					}

				case S3Point(name, joint, x, y, z, rotate, onGround):
					final p = points.get(name);
					if (p == null)
						continue;
					p.follow = joint != null ? jointOf(builder.resolveAsString(joint), line) : null;
					final px = x != null ? builder.resolveAsNumber(x) : 0, py = y != null ? builder.resolveAsNumber(y) : 0,
						pz = z != null ? builder.resolveAsNumber(z) : 0;
					final rx = rotate != null ? hxd.Math.degToRad(builder.resolveAsNumber(rotate[0])) : 0,
						ry = rotate != null ? hxd.Math.degToRad(builder.resolveAsNumber(rotate[1])) : 0,
						rz = rotate != null ? hxd.Math.degToRad(builder.resolveAsNumber(rotate[2])) : 0;
					p.setScale(1);
					p.setPosition(px, py, pz);
					p.setRotation(rx, ry, rz);
					if (onGround)
						grounded.push({point: p, x: px, y: py, z: pz, rx: rx, ry: ry, rz: rz});
					placed.set(name, true);
				case S3Attach(pointName, what):
					final index = def.statements.indexOf(line);
					applyAttach(index, pointName, what, line);
					kept.set(index, true);

				case S3Shader(kind, args):
					applyShader(kind, args, line);
					wanted.set(kind, true);

				case S3Interactive(shape, id, debug, metadata, at):
					final index = def.statements.indexOf(line);
					applyInteractive(index, shape, id, debug, metadata, at, line);
					takes.set(index, true);

				case S3Material(target, args, drawn):
					final index = def.statements.indexOf(line);
					applyMaterial(index, target, args, drawn, line);
					if (drawn != null)
						drawnKept.set(index, true);

				case S3Pin(pointName, pinnedName, args, options):
					final index = def.statements.indexOf(line);
					applyPin(index, pointName, pinnedName, args, options, line);
					pinsKept.set(index, true);

				case S3Particles(pointName, particlesName):
					final index = def.statements.indexOf(line);
					applyParticles(index, pointName, builder.resolveAsString(particlesName), line);
					sparksKept.set(index, true);

				case S3Trail(pointName, args):
					final index = def.statements.indexOf(line);
					applyTrail(index, pointName, args, line);
					trailsKept.set(index, true);

				case S3Beam(from, to, args):
					final index = def.statements.indexOf(line);
					applyBeam(index, from, to, args, line);
					beamsKept.set(index, true);

				case S3Setting(_, _, _) | S3Place(_, _, _, _, _, _, _, _):
					// a look's, a camera's and a scene's lines: the parser gives a programmable3d none
			}
		}

		for (index in [for (i in pinned.keys()) i]) {
			if (!pinsKept.exists(index)) {
				final gone = pinned.get(index);
				if (gone != null)
					unpin(gone);
				pinned.remove(index);
				pinsListed = null;
			}
		}
		for (index in [for (i in sparks.keys()) i]) {
			if (!sparksKept.exists(index)) {
				final gone = sparks.get(index);
				if (gone != null)
					letSparksOut(index, gone.parts);
				sparks.remove(index);
			}
		}
		for (index in [for (i in trails.keys()) i]) {
			if (!trailsKept.exists(index)) {
				final gone = trails.get(index);
				if (gone != null)
					letTrailOut(index, gone);
				trails.remove(index);
			}
		}
		for (index in [for (i in beams.keys()) i]) {
			if (!beamsKept.exists(index)) {
				final gone = beams.get(index);
				if (gone != null)
					gone.beam.remove();
				beams.remove(index);
			}
		}
		for (index in [for (i in drawnTextures.keys()) i]) {
			if (!drawnKept.exists(index)) {
				final gone = drawnTextures.get(index);
				if (gone != null)
					gone.texture.dispose();
				drawnTextures.remove(index);
			}
		}

		for (index in [for (i in taking.keys()) i]) {
			if (!takes.exists(index)) {
				final gone = taking.get(index);
				if (gone != null)
					gone.dispose();
				taking.remove(index);
			}
		}

		model.setScale(scale);

		if (hasParts)
			for (name => item in items)
				item.visible = shown.exists(name);

		for (name => p in points) {
			if (placed.exists(name)) {
				p.visible = true;
			} else {
				p.follow = null;
				p.setScale(1);
				p.setPosition(0, 0, 0);
				p.setRotation(0, 0, 0);
				p.visible = false;
			}
		}

		for (kind in [for (k in shaders.keys()) k]) {
			final shader = shaders.get(kind);
			if (shader != null && !wanted.exists(kind)) {
				for (m in shaded())
					m.mainPass.removeShader(shader);
				shaders.remove(kind);
			}
		}
		for (index in [for (i in attached.keys()) i]) {
			if (!kept.exists(index)) {
				final gone = attached.get(index);
				if (gone != null)
					letGo(gone);
				attached.remove(index);
			}
		}
		// once every line is read: what an attach line after the shader's brings is outlined too
		putFog();
		putOutline();

		checkEvents(clips);
		applyPlay(play, clips);
		// after the scale, the parts and what is attached: the model as it is shown now
		refreshBounds();
		boundsStale = boundsOf.length > 0;
		for (skin in [for (k in skins.keys()) k]) {
			// a model taken off its point: nothing of it is kept
			var o:h3d.scene.Object = skin;
			while (o != null && o != this)
				o = o.parent;
			if (o == null)
				skins.remove(skin);
		}

		numbers.clear();
		strings.clear();
		colors.clear();
		for (key => value in def.metadata) {
			switch value {
				case M3Number(v): numbers.set(key, builder.resolveAsNumber(v));
				case M3String(v): strings.set(key, builder.resolveAsString(v));
				case M3Color(v): colors.set(key, builder.resolveAsColorInteger(v));
			}
		}
	}

	/** A joint of the model's skeleton, or an object of the model, by name: what a point rides on. */
	function jointOf(name:String, line:Statement3D):h3d.scene.Object {
		final known = joints.get(name);
		if (known != null)
			return known;
		final found = model.getObjectByName(name);
		if (found == null)
			throw fail(line.line, 'point: the model ' + def.model + ' has no joint or object "' + name + '" (' + jointNames() + ')');
		joints.set(name, found);
		return found;
	}

	function jointNames():String {
		final names:Array<String> = [];
		for (skin in model.findAll(o -> Std.downcast(o, h3d.scene.Skin)))
			for (j in skin.getSkinData().allJoints)
				if (j.name != null && names.indexOf(j.name) < 0)
					names.push(j.name);
		if (names.length == 0)
			return "it has no joints";
		names.sort(Reflect.compare);
		return "joints: " + names.join(", ");
	}

	function applyShader(kind:String, args:Map<String, ReferenceableValue>, line:Statement3D):Void {
		var shader = shaders.get(kind);
		final isNew = shader == null;
		inline function color(fallback:Int):h3d.Vector {
			final v = args.get("color");
			final c = v != null ? builder.resolveAsColorInteger(v) : fallback;
			return new h3d.Vector(((c >> 16) & 0xFF) / 255, ((c >> 8) & 0xFF) / 255, (c & 0xFF) / 255);
		}
		switch kind {
			case "outline":
				// no shader of the model's own pass: a second pass that draws the model's back, a little
				// larger and in one colour, so it shows as a line round it
				final c = color(0x000000);
				final sizeSaid = args.get("size");
				final size = sizeSaid != null ? builder.resolveAsNumber(sizeSaid) : 0.03;
				if (!(size > 0))
					throw fail(line.line, 'shader outline: size ' + size + ' is not a width (units of the model, over 0)');
				// put on when every line is read (`putOutline`): the materials it is on are known then
				outlineSaid = {color: c, size: size};
				return;
			case "tint":
				final tint = shader != null ? cast(shader, Tint3D) : new Tint3D();
				tint.color = color(0xFFFFFF);
				shader = tint;
			case "flash":
				final flash = shader != null ? cast(shader, Flash3D) : new Flash3D();
				flash.color = color(0xFFFFFF);
				final amount = args.get("amount");
				flash.amount = amount != null ? hxd.Math.clamp(builder.resolveAsNumber(amount), 0, 1) : 1.0;
				shader = flash;
			default:
				throw fail(line.line, 'unknown 3D shader "' + kind + '" (' + keysOf(SHADERS) + ')');
		}
		if (isNew && shader != null) {
			shaders.set(kind, shader);
			for (m in shaded())
				m.mainPass.addShader(shader);
		}
	}

	/** The fog as the `material` lines that hold say. What is lit has it with no mark, what is not lit by one.
	 *  A mark that is not the one put here last is a game's: it stays until a line says `fog:`. */
	function putFog():Void {
		for (o in originals) {
			final pass = o.m.mainPass;
			if (o.fog == null && Look3D.FogMark3D.of(pass) != o.mark)
				continue;
			final on = o.fog != false;
			o.mark = pass.enableLights && on ? null : on;
			Look3D.FogMark3D.put(pass, o.mark);
		}
	}

	/** The outline the lines that hold say, on every material it is for; none takes it off. */
	function putOutline():Void {
		final said = outlineSaid;
		if (said == null) {
			for (o in outlines)
				o.m.removePass(o.pass);
			outlines.resize(0);
			return;
		}
		final all = shaded();
		for (o in outlines.copy()) {
			if (all.indexOf(o.m) < 0) {
				o.m.removePass(o.pass);
				outlines.remove(o);
			}
		}
		for (m in all) {
			var on = null;
			for (o in outlines)
				if (o.m == m)
					on = o;
			if (on == null) {
				final pass = new h3d.mat.Pass("default", null, m.mainPass);
				pass.culling = Front;
				pass.enableLights = false;
				final outline = new Outline3D();
				pass.addShader(outline);
				m.addPass(pass);
				on = {m: m, pass: pass, shader: outline};
				outlines.push(on);
			}
			on.shader.color.set(said.color.x, said.color.y, said.color.z, 1);
			on.shader.size = said.size;
			// in the fog as what it goes round is: a line round a thing that is gone in the fog would stand alone
			final mark = Look3D.FogMark3D.of(m.mainPass);
			Look3D.FogMark3D.put(on.pass, mark != null ? mark : m.mainPass.enableLights);
		}
	}

	/** A thing that is a shape, at the size its block says now: the same mesh with another primitive, so its
	 *  material and all that is on it, and all that is on the thing, stays. */
	function fitShape(kind:String, sizes:Array<ReferenceableValue>):Void {
		final numbers = [for (v in sizes) builder.resolveAsNumber(v)];
		final why = Shapes3D.refused(kind, numbers);
		if (why != null)
			throw fail(def.line, 'model: ' + why);
		final key = numbers.join(",");
		if (key == shapeSize)
			return;
		final mesh = shapeMesh;
		if (mesh != null)
			mesh.primitive = Shapes3D.primitive(kind, numbers);
		shapeSize = key;
	}

	/** The materials this thing's `shader` lines are on: its model's, and those of the models attached by
	*  file, which are drawn as part of it. Another `programmable3d` attached has shader lines of its own. */
	function shaded():Array<h3d.mat.Material> {
		var all = materials;
		for (a in attached)
			if (a.materials.length > 0)
				all = all.concat(a.materials);
		return all;
	}

	/** An `attach` line that holds: what it names is on its point, made when the line starts to hold (or
	*  names another file), kept while it does, and given its parameters again each time. */
	function applyAttach(index:Int, pointName:String, what:Attach3D, line:Statement3D):Void {
		final p = points.get(pointName);
		if (p == null)
			throw fail(line.line, 'attach: no point "' + pointName + '" (' + keysOf(points) + ')');
		final now = attached.get(index);
		switch what {
			case A3Model(file, scale):
				final fileName = builder.resolveAsString(file);
				final size = scale != null ? builder.resolveAsNumber(scale) : 1.0;
				if (!(size > 0))
					throw fail(line.line, 'attach: scale ' + size + ' is not a size (a number over 0)');
				var object = now != null && now.key == fileName ? now.object : null;
				if (object == null) {
					final made = loaded(fileName, line.line, "attach").makeObject();
					if (now != null)
						now.object.remove();
					p.addChild(made);
					Look3D.FogMark3D.putOnUnlit(made);
					final own = made.getMaterials();
					for (shader in shaders)
						for (m in own)
							m.mainPass.addShader(shader);
					attached.set(index, {point: pointName, key: fileName, object: made, thing: null, materials: own});
					object = made;
				}
				object.setScale(size);

			case A3Shape(kind, sizes, color):
				final numbers = [for (v in sizes) builder.resolveAsNumber(v)];
				final why = Shapes3D.refused(kind, numbers);
				if (why != null)
					throw fail(line.line, 'attach: ' + why);
				final key = "shape:" + kind + ":" + numbers.join(",");
				var object = now != null && now.key == key ? now.object : null;
				if (object == null) {
					final made = Shapes3D.make(kind, numbers);
					if (now != null)
						now.object.remove();
					p.addChild(made);
					final own = made.getMaterials();
					for (shader in shaders)
						for (m in own)
							m.mainPass.addShader(shader);
					attached.set(index, {point: pointName, key: key, object: made, thing: null, materials: own});
					object = made;
				}
				final tone = color != null ? builder.resolveAsColorInteger(color) : 0xFFFFFF;
				for (m in object.getMaterials())
					m.color.setColor(0xFF000000 | tone);

			case A3Thing(thingName, args, ext):
				final from = builder.importedBuilder(ext);
				final thing = now != null ? now.thing : null;
				// one that is there is asked itself: its file may have been read again since this one's was
				final defs = thing != null ? thing.def.parameters : from.getProgrammable3DDef(thingName).def.parameters;
				final values = new Map<String, Dynamic>();
				for (arg => value in args) {
					final argDef = defs.get(arg);
					if (argDef == null)
						throw fail(line.line, 'attach ' + thingName + ': it has no parameter "' + arg + '"');
					// worked out here, among the owner's parameters, and given as plain values
					values.set(arg, builder.resolveAsParameterType(value, argDef.type, node));
				}
				if (thing != null) {
					thing.setParameters(values);
				} else {
					final made = from.buildProgrammable3D(thingName, values);
					p.addChild(made);
					attached.set(index, {point: pointName, key: thingName, object: made, thing: made, materials: []});
				}
		}
	}

	/** The parameters of a 2D programmable of the file a `pin` or a `drawn(…)` names. */
	function parametersOf2D(name:String, line:Statement3D, what:String):ParametersDefinitions {
		final found = builder.multiParserResult.nodes.get(name);
		if (found == null)
			throw fail(line.line, what + ': no programmable "' + name + '" in the file');
		return switch found.type {
			case PROGRAMMABLE(_, defs, _): defs;
			default: throw fail(line.line, what + ': "' + name + '" is not a 2D programmable');
		};
	}

	/**
		The values a line gives a 2D programmable (a `pin`, a `texture: drawn(…)`), worked out among
		this thing's parameters. A colour with nothing in its top byte is given solid: 3D has no use for
		that byte (a shape, a tint and a material show `0x3060C0` as it is), so a colour set from code
		with six digits would be drawn by 2D, which reads the byte as how solid the colour is, as nothing
		at all. `0` stays nothing, and a colour that says how see-through it is stays so.
	**/
	function valuesFor(defs:ParametersDefinitions, args:Map<String, ReferenceableValue>, line:Statement3D, what:String):Map<String, Dynamic> {
		final values = new Map<String, Dynamic>();
		for (arg => value in args) {
			final argDef = defs.get(arg);
			if (argDef == null)
				throw fail(line.line, what + ': it has no parameter "' + arg + '"');
			var given:Dynamic = builder.resolveAsParameterType(value, argDef.type, node);
			if (argDef.type.match(PPTColor) && Std.isOfType(given, Int)) {
				final colour:Int = given;
				if (colour >>> 24 == 0 && colour & 0xFFFFFF != 0)
					given = colour | 0xFF000000;
			}
			values.set(arg, given);
		}
		return values;
	}

	static function blendOf(name:String):h3d.mat.BlendMode {
		return switch name.toLowerCase() {
			case "add": Add;
			case "alpha": Alpha;
			default: None;
		};
	}

	/** The materials a `material "Name"` line is about: those of what the model names so, or the
	 *  materials of that name. */
	function materialsNamed(name:String, line:Statement3D):Array<h3d.mat.Material> {
		final object = named(model, name);
		var list = object != null ? object.getMaterials() : [];
		if (list.length == 0)
			list = [for (m in materials) if (m.name == name) m];
		if (list.length == 0) {
			final names:Array<String> = [];
			for (mesh in model.findAll(o -> Std.downcast(o, h3d.scene.Mesh)))
				if (mesh.name != null && names.indexOf(mesh.name) < 0)
					names.push(mesh.name);
			for (m in materials)
				if (m.name != null && names.indexOf(m.name) < 0)
					names.push(m.name);
			names.sort(Reflect.compare);
			throw fail(line.line, 'material: the model ' + def.model + ' has no mesh or material named "' + name + '" (' + (names.length == 0 ? "it names none" : names.join(", ")) + ')');
		}
		return list;
	}

	/** A `material` line that holds: what it says, on the model's materials or on those it names. */
	function applyMaterial(index:Int, target:Null<ReferenceableValue>, args:Map<String, Array<ReferenceableValue>>, drawn:Null<Drawn3D>,
			line:Statement3D):Void {
		final list = target != null ? materialsNamed(builder.resolveAsString(target), line) : materials;
		var texture:Null<h3d.mat.Texture> = null;
		if (drawn != null) {
			texture = drawnTexture(index, drawn, line);
		} else {
			final file = args.get("texture");
			if (file != null && file.length > 0)
				texture = builder.resourceLoader.loadTile(builder.resolveAsString(file[0])).getTexture();
		}
		final colorSaid = args.get("color");
		final alphaSaid = args.get("alpha");
		final blendSaid = args.get("blend");
		final unlitSaid = args.get("unlit");
		final shadowsSaid = args.get("shadows");
		final color = colorSaid != null ? builder.resolveAsColorInteger(colorSaid[0]) : 0;
		final alpha = alphaSaid != null ? builder.resolveAsNumber(alphaSaid[0]) : 1.0;
		if (alpha < 0 || alpha > 1)
			throw fail(line.line, 'material: alpha ' + alpha + ' is not from 0 (not seen) to 1 (whole)');
		final blend = blendSaid != null ? blendOf(builder.resolveAsString(blendSaid[0])) : null;
		final unlit = unlitSaid != null && builder.resolveAsBool(unlitSaid[0]);
		final fogSaid = args.get("fog");
		final fog = fogSaid != null ? builder.resolveAsBool(fogSaid[0]) : true;
		for (m in list) {
			if (texture != null)
				m.texture = texture;
			if (colorSaid != null) {
				m.color.r = ((color >> 16) & 0xFF) / 255;
				m.color.g = ((color >> 8) & 0xFF) / 255;
				m.color.b = (color & 0xFF) / 255;
			}
			if (alphaSaid != null)
				m.color.a = alpha;
			if (blend != null)
				m.blendMode = blend;
			else if (alpha < 1 || drawn != null)
				// see-through, and a drawn picture has parts with nothing in them
				m.blendMode = Alpha;
			if (unlitSaid != null) {
				m.mainPass.enableLights = !unlit;
				if (unlit && shadowsSaid == null)
					m.receiveShadows = false;
			}
			if (shadowsSaid != null)
				m.shadows = builder.resolveAsBool(shadowsSaid[0]);
			if (fogSaid != null)
				for (o in originals)
					if (o.m == m)
						o.fog = fog;
		}
	}

	/** `texture: drawn("name", w, h, …)`: the 2D programmable drawn into a texture, again only when
	 *  what it is given changes. */
	function drawnTexture(index:Int, drawn:Drawn3D, line:Statement3D):Null<h3d.mat.Texture> {
		final w = Std.int(builder.resolveAsNumber(drawn.width)), h = Std.int(builder.resolveAsNumber(drawn.height));
		if (w < 1 || h < 1 || w > 4096 || h > 4096)
			throw fail(line.line, 'material: drawn ' + drawn.name + ', ' + w + ' by ' + h + ' is not a size in pixels (1 to 4096)');
		final values = valuesFor(parametersOf2D(drawn.name, line, "material: drawn"), drawn.args, line, 'material: drawn ' + drawn.name);
		final keys = [for (k in values.keys()) k];
		keys.sort(Reflect.compare);
		var key = drawn.name + ":" + w + "x" + h;
		for (k in keys)
			key += "\n" + k + "=" + Std.string(values.get(k));
		final had = drawnTextures.get(index);
		if (drawnFreed) {
			// out of its scene: drawn when it is back in one, with the values it has then
			drawnWaits = true;
			return had != null ? had.texture : null;
		}
		if (had != null && had.key == key && !had.texture.isDisposed())
			return had.texture;
		if (had != null)
			had.texture.dispose();
		final built = builder.buildWithParameters(drawn.name, values);
		final texture = new h3d.mat.Texture(w, h, [Target]);
		texture.filter = Nearest;
		texture.clear(0x000000, 0);
		built.object.drawTo(texture);
		// done with: the picture is drawn again from the file by the thing, not by a reload of this result
		doneWith(built);
		drawnTextures.set(index, {key: key, texture: texture});
		return texture;
	}

	/** A `pin` line that holds: the 2D programmable it names, built when the line starts to hold and
	 *  given its parameters again, in place, each time. */
	function applyPin(index:Int, pointName:String, pinnedName:String, args:Map<String, ReferenceableValue>,
			options:Map<String, Array<ReferenceableValue>>, line:Statement3D):Void {
		final p = points.get(pointName);
		if (p == null)
			throw fail(line.line, 'pin: no point "' + pointName + '" (' + keysOf(points) + ')');
		final values = valuesFor(parametersOf2D(pinnedName, line, "pin"), args, line, 'pin ' + pinnedName);
		var pin = pinned.get(index);
		if (pin == null) {
			pin = new Pin3D(p, pinnedName, builder.buildWithParameters(pinnedName, values, null, null, true));
			pinned.set(index, pin);
			pinsListed = null;
			for (k => v in values)
				pin.given.set(k, Std.string(v));
		} else {
			for (k => v in values) {
				final said = Std.string(v);
				if (pin.given.get(k) != said) {
					pin.given.set(k, said);
					pin.result.setParameter(k, v);
				}
			}
		}
		final offset = options.get("offset");
		pin.offsetX = offset != null ? builder.resolveAsNumber(offset[0]) : 0;
		pin.offsetY = offset != null ? builder.resolveAsNumber(offset[1]) : 0;
		final near = options.get("fullsizeat");
		pin.fullSizeAt = near != null ? builder.resolveAsNumber(near[0]) : 0;
		if (pin.fullSizeAt < 0)
			throw fail(line.line, 'pin: fullSizeAt ' + pin.fullSizeAt + ' is under 0 (the distance at which it is its own size)');
	}

	/** A `particles` line that holds: the `particles3d` it names on its point, made when the line
	 *  starts to hold (or names another), so a line that holds again begins again. */
	function applyParticles(index:Int, pointName:String, particlesName:String, line:Statement3D):Void {
		final p = points.get(pointName);
		if (p == null)
			throw fail(line.line, 'particles: no point "' + pointName + '" (' + keysOf(points) + ')');
		final now = sparks.get(index);
		if (now != null && now.key == particlesName)
			return;
		final made = try builder.buildParticles3D(particlesName) catch (e:BuilderError) throw fail(line.line, 'particles: ' + e.message);
		if (now != null)
			letSparksOut(index, now.parts);
		p.addChild(made);
		sparks.set(index, {key: particlesName, parts: made});
	}

	/** The pieces of a `particles` line that holds no more (or names another block now): no new ones,
	 *  and those in the air end as they would have, on their point still, before it is taken away. A
	 *  line that holds again meanwhile has pieces of its own, from nothing. One set runs out for a
	 *  line: an older one goes when the next starts, so a line set many times in a scene that is not
	 *  drawn keeps one. A thing in no scene has no frame to end them in: taken away at once. */
	function letSparksOut(index:Int, parts:Particles3D):Void {
		final older = sparksOut.get(index);
		if (older != null) {
			older.remove();
			sparksOut.remove(index);
		}
		if (getScene() == null) {
			parts.remove();
			return;
		}
		parts.finish();
		if (parts.parent != null)
			sparksOut.set(index, parts);
	}

	/** The ribbon of a `trail` line that holds no more: left where its point was in the world, under
	 *  the scene, so it grows no more as the thing goes on, and taken away when its `duration` is over
	 *  (every part of it has run out by then). As `letSparksOut`: one for a line, and at once for a
	 *  thing in no scene. */
	function letTrailOut(index:Int, trail:h3d.scene.Trail):Void {
		final older = trailsOut.get(index);
		if (older != null) {
			older.remove();
			trailsOut.remove(index);
		}
		final scene = getScene();
		if (scene == null) {
			trail.remove();
			return;
		}
		final at = trail.getAbsPos();
		final hold = new TrailOut3D(scene, trail.duration);
		hold.setPosition(at.tx, at.ty, at.tz);
		// its turn alone: a thing with a size has it in the rows of where it is, and a turn read from
		// those would size the ribbon, or skew it
		final turn = new h3d.Matrix();
		turn.load(at);
		final sizes = at.getScale();
		if (sizes.x > 0 && sizes.y > 0 && sizes.z > 0)
			turn.prependScale(1 / sizes.x, 1 / sizes.y, 1 / sizes.z);
		final q = new h3d.Quat();
		q.initRotateMatrix(turn);
		q.normalize();
		hold.setRotationQuat(q);
		hold.addChild(trail);
		trailsOut.set(index, hold);
	}

	/** A `trail` line that holds: a ribbon behind its point. */
	function applyTrail(index:Int, pointName:String, args:Map<String, Array<ReferenceableValue>>, line:Statement3D):Void {
		final p = points.get(pointName);
		if (p == null)
			throw fail(line.line, 'trail: no point "' + pointName + '" (' + keysOf(points) + ')');
		inline function num(name:String, fallback:Float):Float {
			final v = args.get(name);
			return v != null ? builder.resolveAsNumber(v[0]) : fallback;
		}
		var trail = trails.get(index);
		if (trail == null) {
			trail = new h3d.scene.Trail(p);
			trail.name = "trail";
			trail.material.mainPass.culling = None;
			trail.material.mainPass.enableLights = false;
			trail.material.shadows = false;
			trail.texture = h3d.mat.Texture.fromColor(0xFFFFFF);
			trails.set(index, trail);
		}
		final duration = num("duration", 0.3);
		if (!(duration > 0))
			throw fail(line.line, 'trail: duration ' + duration + ' is not a time (seconds, over 0)');
		trail.duration = duration;
		trail.sizeStart = num("width", 0.2);
		trail.sizeEnd = num("end", 0);
		final colorSaid = args.get("color");
		final c = colorSaid != null ? builder.resolveAsColorInteger(colorSaid[0]) : 0xFFFFFF;
		trail.material.color.setColor(0xFF000000 | c);
		trail.material.color.a = hxd.Math.clamp(num("alpha", 1), 0, 1);
		final blendSaid = args.get("blend");
		trail.material.blendMode = blendSaid != null ? blendOf(builder.resolveAsString(blendSaid[0])) : Alpha;
		final fogSaid = args.get("fog");
		Look3D.FogMark3D.put(trail.material.mainPass, fogSaid == null || builder.resolveAsBool(fogSaid[0]));
	}

	/** A `beam` line that holds: a line from one point of the thing to another. */
	function applyBeam(index:Int, fromName:String, toName:String, args:Map<String, Array<ReferenceableValue>>, line:Statement3D):Void {
		final from = points.get(fromName), to = points.get(toName);
		if (from == null || to == null)
			throw fail(line.line, 'beam: no point "' + (from == null ? fromName : toName) + '" (' + keysOf(points) + ')');
		var held = beams.get(index);
		if (held == null) {
			held = {from: from, to: to, beam: new Beam3D(this)};
			held.beam.name = "beam";
			beams.set(index, held);
		}
		final widthSaid = args.get("pixelwidth");
		final width = widthSaid != null ? builder.resolveAsNumber(widthSaid[0]) : 2.0;
		if (!(width > 0))
			throw fail(line.line, 'beam: pixelWidth ' + width + ' is not a width (pixels, over 0)');
		held.beam.pixelWidth = width;
		final colorSaid = args.get("color");
		held.beam.color = colorSaid != null ? builder.resolveAsColorInteger(colorSaid[0]) & 0xFFFFFF : 0xFFFFFF;
		final alphaSaid = args.get("alpha");
		held.beam.alpha = alphaSaid != null ? hxd.Math.clamp(builder.resolveAsNumber(alphaSaid[0]), 0, 1) : 1.0;
		final blendSaid = args.get("blend");
		held.beam.material.blendMode = blendSaid != null ? blendOf(builder.resolveAsString(blendSaid[0])) : Alpha;
		final fogSaid = args.get("fog");
		held.beam.fog = fogSaid == null || builder.resolveAsBool(fogSaid[0]);
		inline function num(name:String, fallback:Float):Float {
			final v = args.get(name);
			return v != null ? builder.resolveAsNumber(v[0]) : fallback;
		}
		final near = num("fullsizeat", 0);
		if (near < 0)
			throw fail(line.line, 'beam: fullSizeAt ' + near + ' is not a distance (0 or more)');
		held.beam.fullSizeAt = near;
		final file = args.get("texture");
		if (file == null) {
			held.beam.texture = null;
			return;
		}
		final fileName = builder.resolveAsString(file[0]);
		final tile = builder.resourceLoader.loadTile(fileName);
		final picture = tile.getTexture();
		if (tile.x != 0 || tile.y != 0 || tile.width != picture.width || tile.height != picture.height)
			throw fail(line.line, 'beam: texture "' + fileName + '" is a piece of a sheet; a beam\'s picture is a file of its own (it is repeated along the beam)');
		final repeat = num("repeat", 1);
		if (!(repeat > 0))
			throw fail(line.line, 'beam: repeat ' + repeat + ' is not a number of times (over 0)');
		final every = num("every", 0);
		if (args.exists("every") && !(every > 0))
			throw fail(line.line, 'beam: every ' + every + ' is not a length (units of the world, over 0)');
		held.beam.texture = picture;
		held.beam.repeat = repeat;
		held.beam.every = every;
		held.beam.scroll = num("scroll", 0);
	}

	/** An `interactive` line that holds: its shape, where the line says, with the id and metadata the
	 *  parameters give now. The same object while those two stay the same. */
	function applyInteractive(index:Int, shape:Shape3D, id:ReferenceableValue, debug:Bool,
			metadata:Null<Array<{key:ReferenceableValue, type:SettingValueType, value:ReferenceableValue}>>, at:Place3D, line:Statement3D):Void {
		final name = builder.resolveAsString(id);
		var resolved:ResolvedSettings = null;
		var signature = name;
		if (metadata != null) {
			final values = new Map<String, SettingValue>();
			for (entry in metadata) {
				final key = builder.resolveAsString(entry.key);
				final value = builder.resolveSettingValue(entry);
				values.set(key, value);
				signature += "\n" + key + "=" + Std.string(value);
			}
			resolved = values;
		}
		var t = taking.get(index);
		if (t != null && t.signature != signature) {
			t.dispose();
			t = null;
		}
		if (t == null) {
			t = new Interactive3D(this, name, resolved, signature);
			taking.set(index, t);
		}

		switch at {
			case P3Origin:
				t.space = this;
			case P3Point(pointName):
				final p = points.get(pointName);
				if (p == null)
					throw fail(line.line, 'interactive: no point "' + pointName + '" (' + keysOf(points) + ')');
				t.space = p;
			case P3At(x, y, z):
				var own = t.ownSpace;
				if (own == null) {
					own = new h3d.scene.Object(this);
					own.name = "interactive " + name;
					t.ownSpace = own;
				}
				own.setPosition(builder.resolveAsNumber(x), builder.resolveAsNumber(y), builder.resolveAsNumber(z));
				t.space = own;
		}

		switch shape {
			case H3Mesh:
				t.sphere = false;
				t.mesh = true;
				t.ofModel = true;
				boundsOf.push(t);
			case H3Bounds:
				t.sphere = false;
				t.mesh = false;
				t.ofModel = true;
				boundsOf.push(t);
			case H3Box(x, y, z):
				final sx = builder.resolveAsNumber(x), sy = builder.resolveAsNumber(y), sz = builder.resolveAsNumber(z);
				if (!(sx > 0 && sy > 0 && sz > 0))
					throw fail(line.line, 'interactive: box(' + sx + ', ' + sy + ', ' + sz + ') is not a size (three numbers over 0)');
				t.sphere = false;
				t.mesh = false;
				t.ofModel = false;
				t.box.setMin(new h3d.col.Point(-sx / 2, -sy / 2, -sz / 2));
				t.box.setMax(new h3d.col.Point(sx / 2, sy / 2, sz / 2));
			case H3Sphere(radius):
				final r = builder.resolveAsNumber(radius);
				if (!(r > 0))
					throw fail(line.line, 'interactive: sphere(' + r + ') is not a size (a number over 0)');
				t.sphere = true;
				t.mesh = false;
				t.ofModel = false;
				t.radius = r;
				t.box.setMin(new h3d.col.Point(-r, -r, -r));
				t.box.setMax(new h3d.col.Point(r, r, r));
		}

		if (debug) {
			var drawn = t.debugShape;
			if (drawn != null && drawn.parent != t.space) {
				drawn.remove();
				drawn = null;
			}
			if (t.sphere) {
				final ball = drawn != null ? Std.downcast(drawn, h3d.scene.Sphere) : null;
				if (ball != null)
					ball.radius = t.radius;
				else {
					if (drawn != null)
						drawn.remove();
					t.debugShape = onTop(new h3d.scene.Sphere(DEBUG_COLOR, t.radius, true, t.space));
				}
			} else if (drawn == null || !Std.isOfType(drawn, h3d.scene.Box)) {
				if (drawn != null)
					drawn.remove();
				// drawn from the box itself, so it follows when the box changes
				t.debugShape = onTop(new h3d.scene.Box(DEBUG_COLOR, t.box, true, t.space));
			}
		}
	}

	/** A debug outline drawn after the models and over them: a shape inside a model is seen too. */
	static function onTop(shape:h3d.scene.Graphics):h3d.scene.Graphics {
		final pass = shape.material.mainPass;
		pass.setPassName("additive");
		pass.depth(false, Always);
		return shape;
	}

	/** The colour an `interactive(…, debug)` line's shape is outlined in, as a 2D one's rectangle. */
	public static inline final DEBUG_COLOR = 0xFFFF8000;

	// ---- animations ----

	function applyPlay(play:Null<{name:String, blend:Float, line:Int}>, clips:Map<String, Clip3D>):Void {
		if (play == null) {
			if (playing != null) {
				model.stopAnimation();
				playing = null;
			}
			return;
		}
		final clip = clips.get(play.name);
		if (clip == null)
			throw fail(play.line, 'play: no animation "' + play.name + '" holds now (animations: ' + keysOf(clips) + ')');
		final now = playing;
		if (now != null && now.name == clip.name && now.clip == clip.clip) {
			configure(now.instance, clip, now.baseSpeed);
			return;
		}
		final loaded = clipSource.loadAnimation(clip.clip);
		if (loaded == null) {
			final all = clipSource.animationNames();
			throw fail(clip.line, 'animation ' + clip.name + ': ' + clipSource.name + ' has no clip "' + clip.clip + '" ('
				+ (all.length == 0 ? "it has no clips" : all.join(", ")) + ')');
		}
		final instance = loaded.createInstance(model);
		final started = {name: clip.name, clip: clip.clip, instance: instance, baseSpeed: loaded.speed, finished: false};
		configure(instance, clip, loaded.speed);
		instance.onEvent = fire;
		instance.onAnimEnd = function() {
			if (instance.loop || started.finished)
				return;
			started.finished = true;
			onAnimationEnd(started.name);
		};
		if (play.blend > 0 && model.currentAnimation != null) {
			final smooth = new h3d.anim.SmoothTarget(instance, play.blend);
			smooth.onAnimEnd = function() {
				if (model.currentAnimation == smooth)
					model.switchToAnimation(instance);
			};
			model.switchToAnimation(smooth);
		} else {
			model.switchToAnimation(instance);
		}
		playing = started;
	}

	/**
	 * An event written past its clip's end is never reached, and was told at the end without a word.
	 * Every `animation` line that holds is asked, played now or not (its clip is read for its length,
	 * once for a thing): while the thing is built it is refused, with the line; after (a parameter
	 * that sets the time, or makes the line hold) it is warned of once and told at the end as before,
	 * since refusing a value in the middle of a game for it would be worse. A clip the model has
	 * not is refused where it is played, as before.
	 */
	function checkEvents(clips:Map<String, Clip3D>):Void {
		for (clip in clips) {
			if (clip.events.length == 0)
				continue;
			var length = clipLengths.get(clip.clip);
			if (length == null) {
				final loaded = clipSource.loadAnimation(clip.clip);
				length = loaded != null ? loaded.frameCount / loaded.sampling : -1.0;
				clipLengths.set(clip.clip, length);
			}
			if (length < 0)
				continue;
			for (e in clip.events) {
				if (e.seconds <= length + 1e-6)
					continue;
				final message = 'animation ' + clip.name + ': event ' + e.name + ' at ' + e.seconds + ' is past the end of clip "' + clip.clip
					+ '" (' + (Math.round(length * 1000) / 1000) + ' seconds long)';
				if (!built)
					throw fail(clip.line, message);
				final said = builder.sourceName + ': programmable3d #' + programmableName + ', line ' + clip.line + ': ' + message
					+ ': it is told at the clip\'s end';
				if (!warned.exists(said)) {
					warned.set(said, true);
					warn(said);
				}
			}
		}
	}

	/** An instance's loop, speed and events as its line says them now. The events are set on the
	 *  instance alone: the animation it was made from is every other thing's too. */
	function configure(instance:h3d.anim.Animation, clip:Clip3D, baseSpeed:Float):Void {
		instance.loop = clip.loop;
		instance.speed = baseSpeed * clip.speed;
		final last = instance.frameCount - 1;
		final events:Array<{frame:Int, data:String}> = [];
		for (e in clip.events) {
			var frame = Math.round(e.seconds * instance.sampling);
			if (frame < 0) frame = 0;
			if (frame > last) frame = last;
			events.push({frame: frame, data: e.name});
		}
		instance.setEvents(events);
	}

	function fire(event:String):Void {
		onEvent(event);
		final sound = def.sounds.get(event);
		if (sound != null) {
			final audio = builder.resourceLoader.getAudio();
			if (audio == null)
				return;
			final from = def.heard;
			if (from == null || !hearFrom(from.fullWithin, from.silentPast)) {
				// no place given, or no camera to hear it from: played as a 2D thing's is
				audio.play(sound);
			} else if (heardGain > 0) {
				final played = audio.playAt(sound, heardPan, heardGain);
				if (played != null)
					heardNow.push(played);
			}
		}
	}

	/** The camera the things of the game's own scene are heard from, for `sounds(fullWithin:, silentPast:)`: null
	 *  (as given), the camera of the scene a thing is in. A `Scene3D` may have another for its things
	 *  (`scene.listener`); what a `bh.ui.View3D` shows is heard from the view's camera, or from
	 *  `view.listener`, never from this one (`World3D`). */
	public static var listener:Null<h3d.Camera> = null;

	/** The plays heard from this thing that still sound: placed again every frame as it and the camera move. */
	final heardNow:Array<bh.audio.Audio.SoundInstance> = [];

	var heardPan = 0.0;
	var heardGain = 1.0;

	/** Where this thing is heard from the camera now, into `heardPan` (-1 left to 1 right, by the side
	 *  of the camera it is on) and `heardGain` (1 within `near`, falling evenly to 0 at `far`). False
	 *  when there is no camera to hear it from. */
	function hearFrom(near:Float, far:Float):Bool {
		final camera = World3D.Worlds3D.listenerOf(this);
		if (camera == null)
			return false;
		final abs = getAbsPos();
		final dx = abs.tx - camera.pos.x, dy = abs.ty - camera.pos.y, dz = abs.tz - camera.pos.z;
		final d = Math.sqrt(dx * dx + dy * dy + dz * dz);
		heardGain = d <= near ? 1.0 : d >= far ? 0.0 : 1 - (d - near) / (far - near);
		// how far to the camera's right it is, over how far away: the sine of the angle it is heard at
		final m = camera.mcam;
		final side = abs.tx * m._11 + abs.ty * m._21 + abs.tz * m._31 + m._41;
		heardPan = d > 1e-6 ? hxd.Math.clamp(side / d, -1, 1) : 0.0;
		return true;
	}

	/** Every frame: the plays heard from this thing follow it and the camera. */
	function hearAgain():Void {
		final from = def.heard;
		var i = heardNow.length;
		while (i-- > 0) {
			final play = heardNow[i];
			if (play.isDone() || from == null) {
				heardNow[i] = heardNow[heardNow.length - 1];
				heardNow.pop();
				continue;
			}
			if (hearFrom(from.fullWithin, from.silentPast)) {
				if (play.pan != heardPan)
					play.setPan(heardPan);
				if (play.gain != heardGain)
					play.setVolume(heardGain);
			}
		}
	}
}
