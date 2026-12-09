import haxe.ds.Vector;

/** A flat face in world pixels: x east, y south, z up. **/
class Face {
	public var pts:Array<Float>; // x, y, z triples, convex
	public var color:Int;
	public var id:Int;
	public var kind:Int; // 1 top, 2 wall, 3 stairs, 4 bridge, 5 road
	/** A flat face's colour pixel by pixel: world x, y to an unlit colour, or -1 for none (what is under it shows). **/
	public var pattern:Null<(Float, Float) -> Int>;

	public function new(pts, color, id, kind, ?pattern) {
		this.pts = pts;
		this.color = color;
		this.id = id;
		this.kind = kind;
		this.pattern = pattern;
	}
}

/**
	Ordered dithering where one look fades into another: a 4 x 4 Bayer pattern on the map's own pixels
	(every cell, and every lift, a multiple of 4 pixels, so a piece finds the same pattern wherever it is
	put), over `REACH` pixels: half the pixels of the first, a quarter of the second, an eighth of the third.
**/
class Dither {
	static final BAYER = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5];

	public static inline var REACH = 3;

	/** Whether the pixel (x, y) of the map, `k` pixels (1 the nearest) from where the other look starts, shows the other. **/
	public static inline function other(x:Int, y:Int, k:Int):Bool
		return BAYER[(y & 3) * 4 + (x & 3)] < (k == 1 ? 8 : k == 2 ? 4 : k == 3 ? 2 : 0);
}

/** Solids made of flat-coloured faces, lit by one fixed light. **/
class Model {
	public var faces:Array<Face> = [];
	/** Every solid `prism` made (its footprint, bottom and top, kind): what the collision check asks what stands where. **/
	public var solids:Array<{foot:Array<Float>, z0:Float, z1:Float, kind:Int}> = [];

	static var keys:Map<String, Int> = new Map();
	static var nextKey = 1;

	public function new() {}

	static function idOf(key:String):Int {
		var id = keys.get(key);
		if (id == null) {
			id = nextKey++;
			keys.set(key, id);
		}
		return id;
	}

	static inline var LX = -0.35;
	static inline var LY = 0.55;
	static inline var LZ = 0.75;

	public static function shade(color:Int, nx:Float, ny:Float, nz:Float):Int {
		final len = Math.sqrt(LX * LX + LY * LY + LZ * LZ);
		final d = Math.max(0, (nx * LX + ny * LY + nz * LZ) / len);
		final top = 0.45 + 0.55 * (LZ / len);
		final f = Math.min(1.15, (0.45 + 0.55 * d) / top);
		final r = Std.int(Math.min(255, ((color >> 16) & 255) * f));
		final g = Std.int(Math.min(255, ((color >> 8) & 255) * f));
		final b = Std.int(Math.min(255, (color & 255) * f));
		return (r << 16) | (g << 8) | b;
	}

	/** A horizontal polygon at height z (x, y pairs). **/
	public function flat(foot:Array<Float>, z:Float, color:Int, kind:Int):Void {
		final pts = [];
		var i = 0;
		while (i < foot.length) {
			pts.push(foot[i]);
			pts.push(foot[i + 1]);
			pts.push(z);
			i += 2;
		}
		faces.push(new Face(pts, shade(color, 0, 0, 1), idOf("t" + Math.round(z * 4) + "|" + color + "|" + kind), kind));
	}

	/**
		A horizontal polygon at height z coloured pixel by pixel (`Face.pattern`): world x, y to an unlit
		colour, -1 where it shows nothing. Its id is a plain flat's of `color` (no line where it meets one).
	**/
	public function flatPattern(foot:Array<Float>, z:Float, color:Int, kind:Int, pattern:(Float, Float) -> Int):Void {
		flat(foot, z, color, kind);
		faces[faces.length - 1].pattern = pattern;
	}

	/** A vertical wall from (ax, ay) to (bx, by), z0 up to z1, facing away from (cx, cy). **/
	public function wall(ax:Float, ay:Float, bx:Float, by:Float, z0:Float, z1:Float, cx:Float, cy:Float, color:Int, kind:Int):Void {
		if (z1 - z0 < 1e-6)
			return;
		var nx = by - ay;
		var ny = -(bx - ax);
		final len = Math.sqrt(nx * nx + ny * ny);
		if (len < 1e-9)
			return;
		nx /= len;
		ny /= len;
		// outward: away from the solid's centre
		if (nx * ((ax + bx) / 2 - cx) + ny * ((ay + by) / 2 - cy) < 0) {
			nx = -nx;
			ny = -ny;
		}
		final plane = nx * ax + ny * ay;
		final key = "w" + Math.round(nx * 100) + "," + Math.round(ny * 100) + "," + Math.round(plane * 4) + "|" + color + "|" + kind;
		faces.push(new Face([ax, ay, z0, bx, by, z0, bx, by, z1, ax, ay, z1], shade(color, nx, ny, 0), idOf(key), kind));
	}

	/** How many pixels of a banded wall's foot are shaded. **/
	public static inline var FOOT = 2;

	/**
		Whether a banded wall's feet are shaded. Off on the lifted grids' rises toward down (one piece for
		every face below, its foot on the lowest neighbour's band alone) and on a door (one picture a
		level, no foot); on with a rise for each face, whose `foot: yes` draws a piece's last frame there.
	**/
	public var footShade = true;

	/** How many pixels under each level's top are a line on a banded wall. **/
	public static inline var LEDGE = 1;

	static function tint(c:Int, f:Float):Int
		return (Std.int(((c >> 16) & 255) * f) << 16) | (Std.int(((c >> 8) & 255) * f) << 8) | Std.int((c & 255) * f);

	/**
		A wall in bands, as walls are drawn in pixel art, so a side piece put at the wrong height or on the
		wrong foot shows: a darker line `LEDGE` px deep under every multiple of `level` (each level's top,
		the wall's own included), and the `FOOT` px above each of `feet` shaded (where the wall meets the
		ground in front, or the top of a lower drop the face goes on down past); the foot wins over a line.
		Below the lowest foot, hidden by what stands in front, plain.
	**/
	public function bandedWall(ax:Float, ay:Float, bx:Float, by:Float, z0:Float, z1:Float, cx:Float, cy:Float, color:Int, kind:Int, level:Float,
			feet:Array<Float>):Void {
		final ledge = tint(color, 0.8), shaded = tint(color, 0.62);
		var lowest = z1;
		for (f in feet)
			lowest = Math.min(lowest, Math.max(z0, f));
		final cuts = [z0, z1];
		for (f in feet) {
			cuts.push(f);
			cuts.push(f + FOOT);
		}
		var k = Math.ceil((lowest + 1e-6) / level);
		while (k * level <= z1 + 1e-6) {
			cuts.push(k * level - LEDGE);
			cuts.push(k * level);
			k++;
		}
		cuts.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		final colourAt = (z:Float) -> {
			if (z < lowest)
				return color;
			if (footShade)
				for (f in feet)
					if (z >= f && z < f + FOOT)
						return shaded;
			final above = Math.ceil(z / level) * level;
			return above > lowest && above - z <= LEDGE ? ledge : color;
		};
		var from = z0, c = colourAt(z0 + 1e-3);
		for (z in cuts) {
			if (z <= from + 1e-6 || z > z1 + 1e-6)
				continue;
			final next = z < z1 - 1e-6 ? colourAt(z + 1e-3) : -1;
			if (next != c) {
				wall(ax, ay, bx, by, from, z, cx, cy, c, kind);
				from = z;
				c = next;
			}
		}
	}

	/**
		A solid standing on a convex footprint, z0 up to z1: its top and every side. With `footOf` its
		sides are banded (`bandedWall`, a level `level` high): `footOf(x, y, nx, ny)` the heights of the
		feet on a side, from its middle and its outward normal.
	**/
	public function prism(foot:Array<Float>, z0:Float, z1:Float, top:Int, side:Int, kind:Int, level = 0.0,
			?footOf:(Float, Float, Float, Float) -> Array<Float>):Void {
		if (foot.length < 6)
			return;
		var cx = 0.0, cy = 0.0;
		final n = Std.int(foot.length / 2);
		for (i in 0...n) {
			cx += foot[i * 2];
			cy += foot[i * 2 + 1];
		}
		cx /= n;
		cy /= n;
		solids.push({foot: foot, z0: z0, z1: z1, kind: kind});
		flat(foot, z1, top, kind);
		for (i in 0...n) {
			final j = (i + 1) % n;
			final ax = foot[i * 2], ay = foot[i * 2 + 1], bx = foot[j * 2], by = foot[j * 2 + 1];
			final k = kind == 1 ? 2 : kind;
			if (footOf == null || level <= 0) {
				wall(ax, ay, bx, by, z0, z1, cx, cy, side, k);
				continue;
			}
			var nx = by - ay, ny = -(bx - ax);
			final len = Math.sqrt(nx * nx + ny * ny);
			if (len < 1e-9)
				continue;
			nx /= len;
			ny /= len;
			final mx = (ax + bx) / 2, my = (ay + by) / 2;
			if (nx * (mx - cx) + ny * (my - cy) < 0) {
				nx = -nx;
				ny = -ny;
			}
			bandedWall(ax, ay, bx, by, z0, z1, cx, cy, side, k, level, footOf(mx, my, nx, ny));
		}
	}

	/**
		The report's level view: each level's band of wall its own colour (red, yellow, blue, …), a top
		the light tint of its level's. Shown beside the compared 3D, never compared: a piece is chosen by
		the drop and the band from the top, not by how high the cell stands, so no art could match it.
	**/
	static final LEVEL_WALLS = [0xC03030, 0xD0A010, 0x3060D0, 0x9040C0, 0x20A0A0, 0xE07020];

	static final LEVEL_TOPS = [0xF09090, 0xF0D070, 0x90B0F0, 0xD0A0F0, 0x90E0E0, 0xF0B080];

	public static inline function levelWall(level:Int):Int
		return LEVEL_WALLS[(level - 1) % LEVEL_WALLS.length];

	public static inline function levelTop(level:Int):Int
		return LEVEL_TOPS[(level - 1) % LEVEL_TOPS.length];

	/** A raised cell in the level view: a prism a level, bottom first (the lower ones' tops inside the solid). **/
	public function levelPrism(foot:Array<Float>, levels:Int, bandHeight:Float, kind:Int):Void {
		for (band in 0...levels)
			prism(foot, band * bandHeight, (band + 1) * bandHeight, levelTop(levels), levelWall(band + 1), kind);
	}

	public function box(x0:Float, y0:Float, x1:Float, y1:Float, z0:Float, z1:Float, top:Int, side:Int, kind:Int):Void {
		prism([x0, y0, x1, y0, x1, y1, x0, y1], z0, z1, top, side, kind);
	}

	/** A convex polygon (x, y pairs) cut by the line through a and b, keeping the side `keep` is on. **/
	public static function clip(poly:Array<Float>, ax:Float, ay:Float, bx:Float, by:Float, kx:Float, ky:Float):Array<Float> {
		inline function side(x:Float, y:Float)
			return (bx - ax) * (y - ay) - (by - ay) * (x - ax);
		final sk = side(kx, ky) >= 0 ? 1.0 : -1.0;
		final out = [];
		final n = Std.int(poly.length / 2);
		for (i in 0...n) {
			final px = poly[i * 2], py = poly[i * 2 + 1];
			final j = (i + 1) % n;
			final qx = poly[j * 2], qy = poly[j * 2 + 1];
			final sp = side(px, py) * sk, sq = side(qx, qy) * sk;
			if (sp >= -1e-9) {
				out.push(px);
				out.push(py);
			}
			if ((sp > 1e-9 && sq < -1e-9) || (sp < -1e-9 && sq > 1e-9)) {
				final t = sp / (sp - sq);
				out.push(px + (qx - px) * t);
				out.push(py + (qy - py) * t);
			}
		}
		return out;
	}
}

/** How world points land on the picture: the tiles' own front-on view, or a turned one. **/
class View {
	public var angled:Bool;
	public var scale:Float;
	public var ox:Float = 0;
	public var oy:Float = 0;

	static final yaw = 30 * Math.PI / 180;
	static final pitch = 50 * Math.PI / 180;

	public function new(angled, scale) {
		this.angled = angled;
		this.scale = scale;
	}

	/** The world x, y of a picture's point on the horizontal plane at height z, into out. **/
	public inline function unproject(sx:Float, sy:Float, z:Float, out:Array<Float>):Void {
		if (!angled) {
			out[0] = sx / scale + ox;
			out[1] = sy / scale + oy + z;
		} else {
			final a = (sx + ox) / scale;
			final f = ((sy + oy) / scale + z * Math.cos(pitch)) / Math.sin(pitch);
			out[0] = a * Math.cos(yaw) + f * Math.sin(yaw);
			out[1] = -a * Math.sin(yaw) + f * Math.cos(yaw);
		}
	}

	/** x, y, depth (bigger nearer) into out. **/
	public inline function project(x:Float, y:Float, z:Float, out:Array<Float>):Void {
		if (!angled) {
			out[0] = (x - ox) * scale;
			out[1] = (y - z - oy) * scale;
			out[2] = y + z;
		} else {
			final f = x * Math.sin(yaw) + y * Math.cos(yaw);
			out[0] = (x * Math.cos(yaw) - y * Math.sin(yaw)) * scale - ox;
			out[1] = (f * Math.sin(pitch) - z * Math.cos(pitch)) * scale - oy;
			out[2] = f * Math.cos(pitch) + z * Math.sin(pitch);
		}
	}
}

/** A depth-buffered rasteriser of flat faces, with a line where two surfaces meet. **/
class Raster {
	public final w:Int;
	public final h:Int;
	public final rgb:Vector<Int>;
	public final ids:Vector<Int>;
	public final kinds:Vector<Int>;
	/** The index in the model's faces of the face each pixel shows, -1 for none. **/
	public final faceAt:Vector<Int>;
	var face = -1;
	final zb:Vector<Float>;
	// the plane of the face drawn at each pixel: depth = pa * x + pb * y + pc
	final pa:Vector<Float>;
	final pb:Vector<Float>;
	final pc:Vector<Float>;
	// the face being drawn's pattern (`Face.pattern`), the view and its height, to find a pixel's world point
	var pattern:Null<(Float, Float) -> Int> = null;
	var view:Null<View> = null;
	var patternZ = 0.0;
	final world = [0.0, 0.0];
	static final lit = new Map<Int, Int>();

	public function new(w:Int, h:Int) {
		this.w = w;
		this.h = h;
		rgb = new Vector(w * h);
		ids = new Vector(w * h);
		kinds = new Vector(w * h);
		faceAt = new Vector(w * h);
		zb = new Vector(w * h);
		pa = new Vector(w * h);
		pb = new Vector(w * h);
		pc = new Vector(w * h);
		for (i in 0...w * h) {
			rgb[i] = -1;
			ids[i] = 0;
			kinds[i] = 0;
			faceAt[i] = -1;
			zb[i] = -1e18;
		}
	}

	public static function render(model:Model, view:View, w:Int, h:Int):Raster {
		final r = new Raster(w, h);
		final p = [0.0, 0.0, 0.0];
		for (fi in 0...model.faces.length) {
			final f = model.faces[fi];
			r.face = fi;
			final n = Std.int(f.pts.length / 3);
			final s = [];
			for (i in 0...n) {
				view.project(f.pts[i * 3], f.pts[i * 3 + 1], f.pts[i * 3 + 2], p);
				s.push(p[0]);
				s.push(p[1]);
				s.push(p[2]);
			}
			r.pattern = f.pattern;
			r.view = view;
			r.patternZ = f.pts[2];
			for (i in 1...n - 1)
				r.tri(s[0], s[1], s[2], s[i * 3], s[i * 3 + 1], s[i * 3 + 2], s[i * 3 + 3], s[i * 3 + 4], s[i * 3 + 5], f.color, f.id, f.kind);
		}
		return r;
	}

	/** The box every face of a model lands in, in a view: x0, y0, x1, y1. **/
	public static function bounds(model:Model, view:View):Array<Float> {
		final p = [0.0, 0.0, 0.0];
		var b = [1e18, 1e18, -1e18, -1e18];
		for (f in model.faces) {
			final n = Std.int(f.pts.length / 3);
			for (i in 0...n) {
				view.project(f.pts[i * 3], f.pts[i * 3 + 1], f.pts[i * 3 + 2], p);
				if (p[0] < b[0]) b[0] = p[0];
				if (p[1] < b[1]) b[1] = p[1];
				if (p[0] > b[2]) b[2] = p[0];
				if (p[1] > b[3]) b[3] = p[1];
			}
		}
		return b;
	}

	function tri(x0:Float, y0:Float, d0:Float, x1:Float, y1:Float, d1:Float, x2:Float, y2:Float, d2:Float, color:Int, id:Int, kind:Int):Void {
		final area = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0);
		if (Math.abs(area) < 1e-9)
			return;
		final minX = Std.int(Math.max(0, Math.floor(Math.min(x0, Math.min(x1, x2)))));
		final maxX = Std.int(Math.min(w - 1, Math.ceil(Math.max(x0, Math.max(x1, x2)))));
		final minY = Std.int(Math.max(0, Math.floor(Math.min(y0, Math.min(y1, y2)))));
		final maxY = Std.int(Math.min(h - 1, Math.ceil(Math.max(y0, Math.max(y1, y2)))));
		final ddx = ((d1 - d0) * (y2 - y0) - (d2 - d0) * (y1 - y0)) / area;
		final ddy = ((d2 - d0) * (x1 - x0) - (d1 - d0) * (x2 - x0)) / area;
		final dc = d0 - ddx * x0 - ddy * y0;
		for (py in minY...maxY + 1)
			for (px in minX...maxX + 1) {
				final cx = px + 0.5, cy = py + 0.5;
				final w0 = ((x1 - cx) * (y2 - cy) - (x2 - cx) * (y1 - cy)) / area;
				final w1 = ((x2 - cx) * (y0 - cy) - (x0 - cx) * (y2 - cy)) / area;
				final w2 = 1 - w0 - w1;
				if (w0 < -1e-9 || w1 < -1e-9 || w2 < -1e-9)
					continue;
				final d = w0 * d0 + w1 * d1 + w2 * d2;
				final i = py * w + px;
				if (d > zb[i] + 1e-6) {
					var c = color;
					if (pattern != null) {
						view.unproject(cx, cy, patternZ, world);
						final own = pattern(world[0], world[1]);
						if (own < 0)
							continue;
						var l = lit.get(own);
						if (l == null) {
							l = Model.shade(own, 0, 0, 1);
							lit.set(own, l);
						}
						c = l;
					}
					zb[i] = d;
					rgb[i] = c;
					ids[i] = id;
					kinds[i] = kind;
					faceAt[i] = face;
					pa[i] = ddx;
					pb[i] = ddy;
					pc[i] = dc;
				}
			}
	}

	/**
	 * Whether pixel i is drawn darker for its neighbour j: j shows nothing, or j's surface is farther
	 * and does not meet i's surface between the two pixel centres (a jump in depth, not a fold).
	 */
	inline function lineFor(i:Int, j:Int, x:Float, y:Float, dx:Float, dy:Float):Bool {
		if (ids[j] == ids[i])
			return false;
		if (rgb[j] < 0)
			return true;
		// the difference of the two planes at i's centre and at j's centre
		final a = (pa[i] * x + pb[i] * y + pc[i]) - (pa[j] * x + pb[j] * y + pc[j]);
		final bx = x + dx, by = y + dy;
		final b = (pa[i] * bx + pb[i] * by + pc[i]) - (pa[j] * bx + pb[j] * by + pc[j]);
		final EPS = 0.05;
		return a > EPS && b > EPS;
	}

	public function toPixels():hxd.Pixels {
		final px = hxd.Pixels.alloc(w, h, BGRA);
		for (y in 0...h)
			for (x in 0...w) {
				final i = y * w + x;
				var c = rgb[i];
				if (c < 0) {
					px.setPixel(x, y, 0);
					continue;
				}
				final cx = x + 0.5, cy = y + 0.5;
				final edge = (x > 0 && lineFor(i, i - 1, cx, cy, -1, 0)) || (x < w - 1 && lineFor(i, i + 1, cx, cy, 1, 0))
					|| (y > 0 && lineFor(i, i - w, cx, cy, 0, -1)) || (y < h - 1 && lineFor(i, i + w, cx, cy, 0, 1));
				if (edge) {
					final r = Std.int(((c >> 16) & 255) * 0.5);
					final g = Std.int(((c >> 8) & 255) * 0.5);
					final b = Std.int((c & 255) * 0.5);
					c = (r << 16) | (g << 8) | b;
				}
				px.setPixel(x, y, 0xFF000000 | c);
			}
		return px;
	}

	/** How much of a rectangle (in this picture's pixels) shows faces of a kind. **/
	public function coverage(x0:Int, y0:Int, x1:Int, y1:Int, accept:Int->Bool):Float {
		var n = 0, all = 0;
		for (y in y0...y1)
			for (x in x0...x1) {
				if (x < 0 || y < 0 || x >= w || y >= h)
					continue;
				all++;
				if (accept(kinds[y * w + x]))
					n++;
			}
		return all == 0 ? 0 : n / all;
	}
}
