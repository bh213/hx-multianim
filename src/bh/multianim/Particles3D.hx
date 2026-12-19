package bh.multianim;

import bh.multianim.MultiAnimParser;

/**
	`#name particles3d { … }` built: pieces that face the camera, born, moved and faded by a recipe.
	The words of a 2D `particles` wherever they have no dimension, and 3D's own for where the pieces
	are born, which way they go and what pulls them.

	```
	#sparks particles3d {
	    count: 40
	    loop: no
	    maxLife: 0.8, lifeRandom: 0.3
	    size: 0.12, sizeRandom: 0.4, sizeCurve: easeOutQuad
	    speed: 3, speedRandom: 0.5
	    emit: cone(25)
	    direction: 0, 0, 1
	    gravity: 0, 0, -9.8
	    emitSync: 1
	    fadeOut: 0.6
	    colorStops: 0.0 #FFFFFF, 0.4 #FFD060, 1.0 #FF4020
	    blendMode: add
	}
	```

	What is not written is as a 2D `particles` has it: `count: 100`, `loop: yes`, `relative: yes`,
	`maxLife: 1`, `fadeIn: 0.2`, `fadeOut: 0.8`, `fadePower: 1`, `emitSync: 0`, `emitDelay: 0`, every
	`…Random` and rotation `0`, no gravity, `blendMode: alpha`, `emit: point`. Two are 3D's own, being
	in units of the world where 2D's are in pixels: `size: 0.2` (2D: 1, the picture's own size) and
	`speed: 1` (2D: 50).

	- `count`: how many pieces at most; each lives `maxLife` seconds (`lifeRandom`: so much more or
	  less, as a share) and, with `loop: yes` (as given), is born again when it ends. `emitSync: 1`: all are born at
	  once; `0` (as given): spread over a life. `emitDelay`: seconds before the first.
	- `emit`: where they are born and which way they go. `point`: every way. `sphere(r)`: in a ball,
	  away from its middle. `cone(degrees[, r])`: within so many degrees of `direction`, from a disc of
	  `r`. `box(x, y, z)`: in a box, along `direction`. `ring(r)`: on a circle round `direction`, away
	  from its middle. `direction` is in the space of what the pieces are on (z up, as given).
	- `speed` (units a second, `speedRandom` a share), `velocityCurve` (times the speed over a life),
	  `drag` (the share of its speed a piece loses each second), `gravity: x, y, z` in the world.
	- `size` (units of the world, `sizeRandom` a share), `sizeCurve` (times the size over a life).
	- `fadeIn`, `fadeOut` (the shares of a life where it has come in and starts to go), `fadePower`.
	- `rotationInitial`, `rotationSpeed`, `rotationSpeedRandom`: degrees, and degrees a second.
	- `colorStops`, `tiles` (one picture, or several: each piece takes one by chance), `blendMode`.
	- `relative: yes` (as given): the pieces move with what they are on; `relative: no`: they stay
	  where they were born, a trail behind what moves.

	From code: `builder.buildParticles3D("sparks")` gives one to add to a scene or to a point;
	`emitting = false` stops new pieces, `finish()` stops them and takes it away when the last has
	ended, `restart()` begins again, `onEnd` is told when a `loop: no` one has no piece left. On a thing: `@(hit => true) particles hand: sparks`.
**/
@:access(bh.multianim.MultiAnimBuilder)
class Particles3D extends h3d.scene.Object implements Live3D.Reloadable3D {
	/** The block's name in its file. */
	public final particlesName:String;

	/** New pieces are born while true. */
	public var emitting = true;

	/** True once a `loop: no` one has had every piece live and end. */
	public var finished(default, null) = false;

	/** How many pieces are in the air now. */
	public var alive(default, null) = 0;

	/** Told once when a `loop: no` one has no piece left. */
	public dynamic function onEnd():Void {}

	/** After `finish()`: it takes itself out when the last piece in the air has ended. */
	var finishing = false;

	var parts:h3d.parts.Particles;
	var count:Int;
	var loop:Bool;
	var relative:Bool;
	var life:Float;
	var lifeRandom:Float;
	var size:Float;
	var sizeRandom:Float;
	var speed:Float;
	var speedRandom:Float;
	var drag:Float;
	var fadeIn:Float;
	var fadeOut:Float;
	var fadePower:Float;
	var emitSync:Float;
	var emitDelay:Float;
	var rotationInitial:Float;
	var rotationSpeed:Float;
	var rotationSpeedRandom:Float;
	var gx:Float;
	var gy:Float;
	var gz:Float;
	var dir:h3d.Vector;
	var emitShape:String;
	var emitNumbers:Array<Float>;
	var sizeCurve:Null<bh.paths.Curve.ICurve>;
	var velocityCurve:Null<bh.paths.Curve.ICurve>;
	final stops:Array<{at:Float, r:Float, g:Float, b:Float, a:Float, curve:Null<bh.paths.Curve.ICurve>}> = [];
	var frames:Int;

	/** Each of `count` places for a piece: the piece in the air, or the seconds until one is born. */
	final slots:Array<{piece:Null<h3d.parts.Particle>, wait:Float, born:Int}> = [];
	/** Where what the pieces are on was, turned and sized as it was, when they were last moved on. */
	final last = new h3d.Matrix();
	var placed = false;
	// Scratch of `carry` alone, shared by every one: written and read within that one call, which
	// calls nothing of a game's (the frame loop is one thread, and `carry` does not come back into itself)
	static final wasInverse = new h3d.Matrix();
	static final moved = new h3d.Matrix();

	var builder:MultiAnimBuilder;

	function new(builder:MultiAnimBuilder, name:String, node:Node, def:Particles3DDef) {
		super();
		this.name = name;
		particlesName = name;
		this.builder = builder;
		read(builder, node, def);
	}

	// ---- a hot reload ----

	override function onAdd() {
		super.onAdd();
		Live3D.add(this);
	}

	override function onRemove() {
		Live3D.remove(this);
		super.onRemove();
	}

	public function reloadSource():String {
		return builder.sourceName;
	}

	public function reloadLabel():String {
		return "particles3d:" + particlesName;
	}

	public function reloadRank():Int {
		return Live3D.PARTICLES;
	}

	public function reloadStale():Bool {
		return false;
	}

	/**
		Reads the recipe again from its file as `next` has it (a hot reload; `Live3D` does it for
		every one in a scene) and begins again with it: the pieces in the air go. `emitting` and
		`onEnd` are kept. False, and nothing done, when it is read from `next` already. When the file
		has no such block now, or the recipe is refused, the pieces stay as they were and the error is
		thrown.
	**/
	public function reloadFrom(next:MultiAnimBuilder):Bool {
		if (next == builder)
			return false;
		final found = next.getParticles3DDef(particlesName);
		final was = parts;
		final wasStops = stops.copy(), wasSlots = slots.copy();
		stops.resize(0);
		slots.resize(0);
		try {
			read(next, found.node, found.def);
		} catch (e:Dynamic) {
			// refused before its pieces were made: the recipe as it was. Its numbers are read again
			// from the file it was built from
			if (parts != was)
				parts.remove();
			stops.resize(0);
			slots.resize(0);
			final old = builder.getParticles3DDef(particlesName);
			read(builder, old.node, old.def);
			parts.remove();
			parts = was;
			slots.resize(0);
			for (slot in wasSlots)
				slots.push(slot);
			stops.resize(0);
			for (stop in wasStops)
				stops.push(stop);
			throw e;
		}
		was.remove();
		builder = next;
		alive = 0;
		finished = false;
		placed = false;
		return true;
	}

	/** The recipe read: its numbers, and the pieces' own object made. */
	function read(builder:MultiAnimBuilder, node:Node, def:Particles3DDef):Void {
		final name = particlesName;
		inline function fail(message:String):BuilderError {
			return builder.builderErrorAt(node, 'particles3d #' + name + ': ' + message);
		}
		inline function num(key:String, fallback:Float):Float {
			final v = def.values.get(key);
			return v != null ? builder.resolveAsNumber(v[0]) : fallback;
		}
		count = Std.int(num("count", 100));
		if (count < 1 || count > 20000)
			throw fail('count: ' + count + ' is not a number of pieces (1 to 20000)');
		life = num("maxlife", 1);
		if (!(life > 0))
			throw fail('maxLife: ' + life + ' is not a life (seconds, over 0)');
		lifeRandom = num("liferandom", 0);
		size = num("size", 0.2);
		if (!(size > 0))
			throw fail('size: ' + size + ' is not a size (units of the world, over 0)');
		sizeRandom = num("sizerandom", 0);
		speed = num("speed", 1);
		speedRandom = num("speedrandom", 0);
		drag = num("drag", 0);
		if (drag < 0)
			throw fail('drag: ' + drag + ' is under 0 (the share of its speed a piece loses each second)');
		fadeIn = hxd.Math.clamp(num("fadein", 0.2), 0, 1);
		fadeOut = hxd.Math.clamp(num("fadeout", 0.8), 0, 1);
		fadePower = num("fadepower", 1);
		emitSync = hxd.Math.clamp(num("emitsync", 0), 0, 1);
		emitDelay = Math.max(0, num("emitdelay", 0));
		rotationInitial = num("rotationinitial", 0);
		rotationSpeed = num("rotationspeed", 0);
		rotationSpeedRandom = num("rotationspeedrandom", 0);
		final g = def.values.get("gravity");
		gx = g != null ? builder.resolveAsNumber(g[0]) : 0;
		gy = g != null ? builder.resolveAsNumber(g[1]) : 0;
		gz = g != null ? builder.resolveAsNumber(g[2]) : 0;
		final d = def.values.get("direction");
		dir = d != null ? new h3d.Vector(builder.resolveAsNumber(d[0]), builder.resolveAsNumber(d[1]), builder.resolveAsNumber(d[2])) : new h3d.Vector(0, 0, 1);
		if (dir.lengthSq() < 1e-9)
			throw fail('direction: 0, 0, 0 is no direction');
		dir.normalize();
		loop = def.loop;
		relative = def.relative;
		emitShape = def.emit;
		final numbers = def.values.get("emit");
		emitNumbers = numbers != null ? [for (n in numbers) builder.resolveAsNumber(n)] : [];
		for (n in emitNumbers)
			if (n < 0)
				throw fail('emit: ' + emitShape + '(' + emitNumbers.join(", ") + ') has a number under 0');
		final sc = def.sizeCurve;
		sizeCurve = sc != null ? builder.resolveParticleCurveRef(sc) : null;
		final vc = def.velocityCurve;
		velocityCurve = vc != null ? builder.resolveParticleCurveRef(vc) : null;

		final written = def.colorStops;
		if (written != null) {
			if (written.length < 2)
				throw fail('colorStops needs at least 2 stops');
			for (s in written) {
				final c = builder.resolveAsColorInteger(s.color);
				// the top byte is how whole it is, as a 2D colour's: `#RRGGBB` and a named colour are whole,
				// `transparent` and `#RRGGBB00` are not there at all
				final a = (c >>> 24) / 255;
				final curve:Null<bh.paths.Curve.ICurve> = s.inlineEasing != null || s.curveName != null ? builder.resolveParticleCurveRef({
					curveName: s.curveName,
					inlineEasing: s.inlineEasing
				}) : null;
				stops.push({
					at: builder.resolveAsNumber(s.rate),
					r: ((c >> 16) & 0xFF) / 255,
					g: ((c >> 8) & 0xFF) / 255,
					b: (c & 0xFF) / 255,
					a: a,
					curve: curve
				});
			}
		}

		final tiles = [for (t in def.tiles) builder.loadTileSource(t)];
		var texture:Null<h3d.mat.Texture> = null;
		if (tiles.length > 0) {
			texture = tiles[0].getTexture();
			for (t in tiles)
				if (t.getTexture() != texture)
					throw fail('tiles: every picture of one particles3d is of one sheet');
		} else {
			texture = dot();
		}
		parts = new h3d.parts.Particles(texture, this);
		parts.name = "pieces";
		parts.hasColor = true;
		// a piece's corners are laid out in the world, across the camera's view (`faceCamera`): its size
		// is units of the world at any angle of view, with no perspective too, in a picture of any shape.
		// (Left to Heaps' other way, a piece is sized in the picture: 4 over its distance of the
		// picture's height a unit, whatever the camera, and by the window's shape across.)
		@:privateAccess parts.pshader.is3D = true;
		// room for every piece (four corners of fourteen numbers each): in a browser Heaps writes them
		// into a buffer it never grows, and draws nothing
		@:privateAccess parts.tmpBuf = new hxd.FloatBuffer(count * 56);
		if (tiles.length > 0)
			parts.frames = tiles;
		frames = tiles.length;
		final blend = def.blendMode;
		parts.material.blendMode = switch blend {
			case null: Alpha;
			case MBAdd | MBAlphaAdd: Add;
			case MBSoftAdd: SoftAdd;
			case MBMultiply | MBAlphaMultiply: Multiply;
			case MBScreen: Screen;
			case MBNone: None;
			default: Alpha;
		};
		parts.material.mainPass.depthWrite = false;
		parts.material.mainPass.culling = None;
		parts.material.shadows = false;
		// a piece has its own colours: lit, it would be the ambient light's colour (it has no side to the sun)
		parts.material.mainPass.enableLights = false;
		Look3D.FogMark3D.put(parts.material.mainPass, def.fog);

		for (i in 0...count)
			slots.push({piece: null, wait: firstWait(), born: 0});
	}

	/** A soft round dot, for a recipe with no `tiles`. */
	static var dotTexture:Null<h3d.mat.Texture> = null;

	static function dot():h3d.mat.Texture {
		final had = dotTexture;
		if (had != null && !had.isDisposed())
			return had;
		final n = 32;
		final pixels = hxd.Pixels.alloc(n, n, RGBA);
		for (y in 0...n) {
			for (x in 0...n) {
				final dx = (x + 0.5) / n * 2 - 1, dy = (y + 0.5) / n * 2 - 1;
				final a = hxd.Math.clamp(1 - Math.sqrt(dx * dx + dy * dy), 0, 1);
				pixels.setPixel(x, y, (Std.int(Math.min(1, a * 1.6) * 255) << 24) | 0xFFFFFF);
			}
		}
		final made = h3d.mat.Texture.fromPixels(pixels);
		dotTexture = made;
		return made;
	}

	inline function firstWait():Float {
		return Math.random() * life * (1 - emitSync) + emitDelay;
	}

	/** Takes every piece away and begins again, as when first made. */
	public function restart():Void {
		parts.clear();
		alive = 0;
		finished = false;
		for (s in slots) {
			s.piece = null;
			s.wait = firstWait();
			s.born = 0;
		}
	}

	/** Moves the pieces on by `dt` seconds, as each frame in a scene does: for a test, or a game that
	 *  wants them further on. */
	public function advance(dt:Float):Void {
		if (!(dt > 0))
			return;
		final abs = getAbsPos();
		if (relative && placed)
			carry(abs);
		last.load(abs);
		placed = true;

		final slow = drag > 0 ? Math.exp(-drag * dt) : 1.0;
		var waiting = 0;
		for (s in slots) {
			final p = s.piece;
			if (p == null) {
				if (!emitting || (!loop && s.born > 0))
					continue;
				waiting++;
				s.wait -= dt;
				if (s.wait <= 0) {
					s.piece = born(abs);
					s.born++;
					alive++;
				}
				continue;
			}
			p.time += dt * p.lifeTimeFactor;
			if (p.time >= 1) {
				p.remove();
				s.piece = null;
				alive--;
				s.wait = 0;
				continue;
			}
			final t = p.time;
			p.dx = (p.dx + gx * dt) * slow;
			p.dy = (p.dy + gy * dt) * slow;
			p.dz = (p.dz + gz * dt) * slow;
			final v = velocityCurve;
			final k = v != null ? v.getValue(t) * dt : dt;
			p.x += p.dx * k;
			p.y += p.dy * k;
			p.z += p.dz * k;
			p.rotation += p.fy * dt;
			final sc = sizeCurve;
			p.size = sc != null ? p.fx * sc.getValue(t) : p.fx;
			tone(p, t);
		}
		if (!loop && !finished && alive == 0 && waiting == 0) {
			// every piece has lived, or no more are born and some were: one held back before its first
			// piece (`emitting = false` for a burst let out later) has not ended
			var all = true, any = false;
			for (s in slots) {
				if (s.born == 0)
					all = false;
				else
					any = true;
			}
			if (all || (!emitting && any)) {
				finished = true;
				onEnd();
			}
		}
		if (finishing && alive == 0)
			remove();
	}

	/**
		The pieces in the air go with what they are on, from where it was (`last`) to where it is: moved
		with it, and turned and sized with it round its own middle. The way a piece goes turns too, its
		speed kept (a size is left out of a speed, as where a piece is born).
	**/
	function carry(abs:h3d.Matrix):Void {
		final was = last;
		final turned = abs._11 != was._11 || abs._12 != was._12 || abs._13 != was._13 || abs._21 != was._21 || abs._22 != was._22
			|| abs._23 != was._23 || abs._31 != was._31 || abs._32 != was._32 || abs._33 != was._33;
		// (what had no size cannot say where its pieces were in it: moved only)
		if (!turned || Math.abs(was.getDeterminant()) < 1e-9) {
			final dx = abs.tx - was.tx, dy = abs.ty - was.ty, dz = abs.tz - was.tz;
			if (dx != 0 || dy != 0 || dz != 0)
				parts.offsetParticles(dx, dy, dz);
			return;
		}
		final m = moved;
		wasInverse.inverse3x4(was);
		m.multiply3x4(wasInverse, abs);
		for (s in slots) {
			final p = s.piece;
			if (p == null)
				continue;
			final x = p.x, y = p.y, z = p.z;
			p.x = x * m._11 + y * m._21 + z * m._31 + m._41;
			p.y = x * m._12 + y * m._22 + z * m._32 + m._42;
			p.z = x * m._13 + y * m._23 + z * m._33 + m._43;
			final vx = p.dx, vy = p.dy, vz = p.dz;
			final speedSq = vx * vx + vy * vy + vz * vz;
			if (speedSq > 0) {
				final wx = vx * m._11 + vy * m._21 + vz * m._31;
				final wy = vx * m._12 + vy * m._22 + vz * m._32;
				final wz = vx * m._13 + vy * m._23 + vz * m._33;
				final lenSq = wx * wx + wy * wy + wz * wz;
				if (lenSq > 0) {
					final k = Math.sqrt(speedSq / lenSq);
					p.dx = wx * k;
					p.dy = wy * k;
					p.dz = wz * k;
				}
			}
		}
	}

	/** No new pieces, and it takes itself out of what it is on when the last one in the air has ended
	 *  (at once when none is): what a thing does with the pieces of a `particles` line that holds no
	 *  more. The pieces end as they would have, in a scene that is drawn. */
	public function finish():Void {
		emitting = false;
		finishing = true;
		if (alive == 0)
			remove();
	}

	function born(abs:h3d.Matrix):h3d.parts.Particle {
		final p = parts.alloc();
		// where, and which way, in the space of what the pieces are on
		var lx = 0.0, ly = 0.0, lz = 0.0;
		var vx = dir.x, vy = dir.y, vz = dir.z;
		inline function anyWay() {
			final z = Math.random() * 2 - 1;
			final a = Math.random() * Math.PI * 2;
			final r = Math.sqrt(1 - z * z);
			vx = Math.cos(a) * r;
			vy = Math.sin(a) * r;
			vz = z;
		}
		switch emitShape {
			case "sphere":
				anyWay();
				final r = emitNumbers[0] * Math.pow(Math.random(), 1 / 3);
				lx = vx * r;
				ly = vy * r;
				lz = vz * r;
			case "box":
				lx = (Math.random() - 0.5) * emitNumbers[0];
				ly = (Math.random() - 0.5) * emitNumbers[1];
				lz = (Math.random() - 0.5) * emitNumbers[2];
			case "cone" | "ring":
				// two ways across `direction`
				var ax = dir.y * 0 - dir.z * 1, ay = dir.z * 0 - dir.x * 0, az = dir.x * 1 - dir.y * 0;
				if (ax * ax + ay * ay + az * az < 1e-6) {
					// direction is along y: cross it with x
					ax = 0;
					ay = dir.z;
					az = -dir.y;
				}
				final al = Math.sqrt(ax * ax + ay * ay + az * az);
				ax /= al;
				ay /= al;
				az /= al;
				final bx = dir.y * az - dir.z * ay, by = dir.z * ax - dir.x * az, bz = dir.x * ay - dir.y * ax;
				final a = Math.random() * Math.PI * 2;
				final ca = Math.cos(a), sa = Math.sin(a);
				final ox = ax * ca + bx * sa, oy = ay * ca + by * sa, oz = az * ca + bz * sa;
				if (emitShape == "ring") {
					final r = emitNumbers[0];
					lx = ox * r;
					ly = oy * r;
					lz = oz * r;
					vx = ox;
					vy = oy;
					vz = oz;
				} else {
					final spread = hxd.Math.degToRad(emitNumbers[0]) * Math.sqrt(Math.random());
					final cs = Math.cos(spread), ss = Math.sin(spread);
					vx = dir.x * cs + ox * ss;
					vy = dir.y * cs + oy * ss;
					vz = dir.z * cs + oz * ss;
					if (emitNumbers.length > 1) {
						final b = Math.random() * Math.PI * 2;
						final r = emitNumbers[1] * Math.sqrt(Math.random());
						final cb = Math.cos(b) * r, sb = Math.sin(b) * r;
						lx = ax * cb + bx * sb;
						ly = ay * cb + by * sb;
						lz = az * cb + bz * sb;
					}
				}
			default:
				anyWay();
		}
		p.x = lx * abs._11 + ly * abs._21 + lz * abs._31 + abs._41;
		p.y = lx * abs._12 + ly * abs._22 + lz * abs._32 + abs._42;
		p.z = lx * abs._13 + ly * abs._23 + lz * abs._33 + abs._43;
		final by = speed * (1 + (Math.random() * 2 - 1) * speedRandom);
		// the way turned as what the pieces are on is, its size left out
		final wx = vx * abs._11 + vy * abs._21 + vz * abs._31;
		final wy = vx * abs._12 + vy * abs._22 + vz * abs._32;
		final wz = vx * abs._13 + vy * abs._23 + vz * abs._33;
		final wl = Math.sqrt(wx * wx + wy * wy + wz * wz);
		final ws = wl > 1e-9 ? by / wl : 0;
		p.dx = wx * ws;
		p.dy = wy * ws;
		p.dz = wz * ws;
		p.time = 0;
		p.lifeTimeFactor = 1 / (life * Math.max(1e-6, 1 + (Math.random() * 2 - 1) * lifeRandom));
		p.fx = size * Math.max(0, 1 + (Math.random() * 2 - 1) * sizeRandom);
		p.fy = hxd.Math.degToRad(rotationSpeed * (1 + (Math.random() * 2 - 1) * rotationSpeedRandom));
		p.rotation = hxd.Math.degToRad(rotationInitial);
		final sc = sizeCurve;
		p.size = sc != null ? p.fx * sc.getValue(0) : p.fx;
		p.frame = frames > 1 ? Std.random(frames) : 0;
		tone(p, 0);
		return p;
	}

	/** A piece's colour and how much of it shows, `t` of its life gone. */
	function tone(p:h3d.parts.Particle, t:Float):Void {
		var fade = 1.0;
		if (t < fadeIn)
			fade = Math.pow(t / fadeIn, fadePower);
		else if (t > fadeOut && fadeOut < 1)
			fade = Math.pow((1 - t) / (1 - fadeOut), fadePower);
		if (stops.length == 0) {
			p.r = p.g = p.b = 1;
			p.a = fade;
			return;
		}
		var i = 0;
		while (i < stops.length - 2 && t >= stops[i + 1].at)
			i++;
		final from = stops[i], to = stops[i + 1];
		var k = to.at > from.at ? hxd.Math.clamp((t - from.at) / (to.at - from.at), 0, 1) : (t >= to.at ? 1.0 : 0.0);
		final curve = from.curve;
		if (curve != null)
			k = curve.getValue(k);
		p.r = from.r + (to.r - from.r) * k;
		p.g = from.g + (to.g - from.g) * k;
		p.b = from.b + (to.b - from.b) * k;
		p.a = (from.a + (to.a - from.a) * k) * fade;
	}

	override function sync(ctx:h3d.scene.RenderContext) {
		super.sync(ctx);
		advance(ctx.elapsedTime);
		faceCamera(ctx.camera);
	}

	/** The two ways a piece's corners go from its middle, in the world: across the camera's view and
	 *  up it, so every piece faces the camera. */
	function faceCamera(camera:h3d.Camera):Void {
		final view = camera.mcam;
		final axes = @:privateAccess parts.pshader.rotationAxis;
		axes._11 = view._11;
		axes._12 = view._21;
		axes._13 = view._31;
		axes._21 = view._12;
		axes._22 = view._22;
		axes._23 = view._32;
	}
}
