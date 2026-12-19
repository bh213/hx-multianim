package bh.multianim;

import bh.base.Model3D;
import h3d.col.Point;

/**
	The shapes a 3D thing can be with no model file: `box(x, y, z)`, `sphere(r)`, `cylinder(r, height)`,
	`capsule(r, height)` (its height with both round ends) and `plane(x, y)` (flat on the ground, seen
	from above). Each has its middle on its own origin, z up, and stands a unit of the world to a unit.

	Written in `.manim` wherever a model is named: `model: box(1, 1, 1)` in a `programmable3d`,
	`attach hand: sphere(0.1), color: #FFD060`, `plane(40, 40): 0, 0, 0, color: #6E8A5C` in a `scene`.
	From code: `Shapes3D.make("sphere", [0.5], 0xFFD060)`.
**/
class Shapes3D {
	/** A shape's primitive, made once for each size and shared. */
	static final made:Map<String, h3d.prim.Primitive> = [];

	/** How many are kept before those no mesh in a scene uses are dropped (a size that is tweened makes
	 *  one for every value it takes). */
	static inline final KEPT = 64;

	static var count = 0;

	/** 1 or -1: which way round Heaps' own triangles go, seen from outside. */
	static var winding = 0.0;

	public static function isShape(kind:String):Bool {
		return MacroManimParser.SHAPES_3D.exists(kind);
	}

	/** Why these sizes are not a shape's, or null when they are. */
	public static function refused(kind:String, sizes:Array<Float>):Null<String> {
		final arity = MacroManimParser.SHAPES_3D.get(kind);
		if (arity == null)
			return 'unknown shape "' + kind + '" (' + MacroManimParser.SHAPES_3D_SAID + ')';
		if (sizes.length != arity)
			return kind + ' takes ' + arity + (arity == 1 ? ' number' : ' numbers') + ' (' + MacroManimParser.SHAPES_3D_SAID + ')';
		for (s in sizes)
			if (!(s > 0) || !Math.isFinite(s))
				return kind + '(' + sizes.join(", ") + ') is not a size (numbers over 0)';
		if (kind == "capsule" && sizes[1] < sizes[0] * 2)
			return 'capsule(' + sizes.join(", ") + '): its height is with both round ends, so at least twice its radius';
		return null;
	}

	/** The primitive of a shape. Throws what `refused` says. */
	public static function primitive(kind:String, sizes:Array<Float>):h3d.prim.Primitive {
		final why = refused(kind, sizes);
		if (why != null)
			throw why;
		final key = kind + ":" + sizes.join(",");
		final had = made.get(key);
		if (had != null)
			return had;
		final prim:h3d.prim.Primitive = switch kind {
			case "box":
				final cube = new h3d.prim.Cube(sizes[0], sizes[1], sizes[2], true);
				// each face with corners of its own, so its light is flat and its edges are sharp
				cube.unindex();
				cube.addNormals();
				cube.addUVs();
				cube;
			case "sphere":
				final ball = new h3d.prim.Sphere(sizes[0], 24, 16);
				ball.addNormals();
				ball.addUVs();
				ball;
			case "cylinder":
				final r = sizes[0], half = sizes[1] / 2;
				turned([
					{r: 0, z: -half, nr: 0, nz: -1},
					{r: r, z: -half, nr: 0, nz: -1},
					{r: r, z: -half, nr: 1, nz: 0},
					{r: r, z: half, nr: 1, nz: 0},
					{r: r, z: half, nr: 0, nz: 1},
					{r: 0, z: half, nr: 0, nz: 1}
				], 24);
			case "capsule":
				final r = sizes[0], half = sizes[1] / 2 - sizes[0];
				final profile:Array<{r:Float, z:Float, nr:Float, nz:Float}> = [];
				final steps = 6;
				for (i in 0...steps + 1) {
					final a = -Math.PI / 2 + (Math.PI / 2) * i / steps;
					profile.push({r: Math.cos(a) * r, z: -half + Math.sin(a) * r, nr: Math.cos(a), nz: Math.sin(a)});
				}
				for (i in 0...steps + 1) {
					final a = (Math.PI / 2) * i / steps;
					profile.push({r: Math.cos(a) * r, z: half + Math.sin(a) * r, nr: Math.cos(a), nz: Math.sin(a)});
				}
				turned(profile, 24);
			default:
				final hx = sizes[0] / 2, hy = sizes[1] / 2;
				final flat = new h3d.prim.Polygon([new Point(-hx, -hy, 0), new Point(hx, -hy, 0), new Point(hx, hy, 0), new Point(-hx, hy, 0)],
					indexes(oriented([new Point(-hx, -hy, 0), new Point(hx, -hy, 0), new Point(hx, hy, 0), new Point(-hx, hy, 0)],
						[new Point(0, 0, 1), new Point(0, 0, 1), new Point(0, 0, 1), new Point(0, 0, 1)], [0, 1, 2, 0, 2, 3])));
				flat.normals = [new Point(0, 0, 1), new Point(0, 0, 1), new Point(0, 0, 1), new Point(0, 0, 1)];
				flat.uvs = [new h3d.prim.UV(0, 1), new h3d.prim.UV(1, 1), new h3d.prim.UV(1, 0), new h3d.prim.UV(0, 0)];
				flat;
		};
		made.set(key, prim);
		count++;
		if (count > KEPT) {
			for (k in [for (k in made.keys()) k]) {
				final old = made.get(k);
				if (old != null && old != prim && old.refCount <= 0) {
					made.remove(k);
					count--;
				}
			}
		}
		return prim;
	}

	/** A mesh of a shape, with a material of its own in `color` (0xRRGGBB; white when not given). */
	public static function make(kind:String, sizes:Array<Float>, ?color:Int, ?parent:h3d.scene.Object):h3d.scene.Mesh {
		final mesh = new h3d.scene.Mesh(primitive(kind, sizes), null, parent);
		mesh.name = kind;
		if (color != null)
			mesh.material.color.setColor(0xFF000000 | color);
		return mesh;
	}

	/** A shape as a model: what `model: box(1, 1, 1)` is to a `programmable3d`, by the name messages call
	 *  it. It has no animation, and no size of its own: the thing gives its mesh one (`primitive`) each
	 *  time its lines are read. */
	public static function model(kind:String, name:String):Model3D {
		return new Model3D(name, () -> {
			final root = new h3d.scene.Object();
			root.name = kind;
			// any size: it is never drawn with it
			make(kind, [0.5, 1.0, 1.0].slice(0, MacroManimParser.SHAPES_3D.get(kind)), null, root);
			return root;
		}, n -> null, () -> []);
	}

	/** A shape turned round z: `profile` from its lowest point to its highest, each with its distance
	 *  from the axis and the way its surface faces there. */
	static function turned(profile:Array<{r:Float, z:Float, nr:Float, nz:Float}>, around:Int):h3d.prim.Polygon {
		final points:Array<Point> = [];
		final normals:Array<Point> = [];
		final uvs:Array<h3d.prim.UV> = [];
		final rows = profile.length;
		for (s in 0...around + 1) {
			final a = Math.PI * 2 * s / around;
			final ca = Math.cos(a), sa = Math.sin(a);
			for (i in 0...rows) {
				final at = profile[i];
				points.push(new Point(ca * at.r, sa * at.r, at.z));
				normals.push(new Point(ca * at.nr, sa * at.nr, at.nz));
				uvs.push(new h3d.prim.UV(s / around, 1 - i / (rows - 1)));
			}
		}
		final tris:Array<Int> = [];
		for (s in 0...around) {
			for (i in 0...rows - 1) {
				final a = s * rows + i, b = (s + 1) * rows + i;
				// a piece on the axis at both ends is no triangle
				if (profile[i].r > 0 || profile[i + 1].r > 0) {
					if (profile[i].r > 0) {
						tris.push(a);
						tris.push(b);
						tris.push(a + 1);
					}
					if (profile[i + 1].r > 0) {
						tris.push(b);
						tris.push(b + 1);
						tris.push(a + 1);
					}
				}
			}
		}
		final prim = new h3d.prim.Polygon(points, indexes(oriented(points, normals, tris)));
		prim.normals = normals;
		prim.uvs = uvs;
		return prim;
	}

	/** The triangles, each going round the way Heaps' own do when seen from the side its normals face. */
	static function oriented(points:Array<Point>, normals:Array<Point>, tris:Array<Int>):Array<Int> {
		if (winding == 0) {
			// asked of a cube of Heaps' own: its first triangle, seen from outside
			final cube = new h3d.prim.Cube(2, 2, 2, true);
			final idx = cube.idx;
			final a = cube.points[idx != null ? idx[0] : 0], b = cube.points[idx != null ? idx[1] : 1], c = cube.points[idx != null ? idx[2] : 2];
			final n = b.sub(a).cross(c.sub(a));
			winding = n.dot(new Point((a.x + b.x + c.x) / 3, (a.y + b.y + c.y) / 3, (a.z + b.z + c.z) / 3)) >= 0 ? 1 : -1;
		}
		final out:Array<Int> = [];
		var i = 0;
		while (i + 2 < tris.length) {
			final ia = tris[i], ib = tris[i + 1], ic = tris[i + 2];
			i += 3;
			final a = points[ia], b = points[ib], c = points[ic];
			final n = b.sub(a).cross(c.sub(a));
			final faces = normals[ia].add(normals[ib]).add(normals[ic]);
			final same = n.dot(faces) * winding >= 0;
			out.push(ia);
			out.push(same ? ib : ic);
			out.push(same ? ic : ib);
		}
		return out;
	}

	static function indexes(tris:Array<Int>):hxd.IndexBuffer {
		final idx = new hxd.IndexBuffer();
		for (t in tris)
			idx.push(t);
		return idx;
	}
}
