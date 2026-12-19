package bh.multianim;

/**
	Many of one thing, drawn together: a forest's trees, a field's crates, a swarm. Each has a place,
	a turn round z, a size and a colour over its own; all share the thing's model and materials, and
	the graphics card is given them in a few calls where separate things are a call or two each.

	```haxe
	final trees = builder.buildMany3D("tree");          // a programmable3d of the file, as its block has it
	scene.addChild(trees);
	final i = trees.add(4, 2, 0, 30, 1.2);              // x, y, z, turn in degrees, size
	trees.place(i, 5, 2, 0);                            // moved; its turn and size kept
	trees.tint(i, 0xFF8080);                            // a colour over its own
	trees.removeAt(i);
	trees.thing.setParameter("season", "autumn");       // every one follows the block
	```

	`Many3D.of(object)` takes any object as it stands (a model's, a shape's) in place of a thing of
	the file. What is drawn is the object's meshes with their materials as they are when it is made,
	or when `rebuild()` is called: a `programmable3d`'s `material` and `shader` lines, the models it
	has attached. What is one's own is not there: an animation playing (a model with a skeleton is
	refused), points, pins, particles, what takes the pointer. A thing that needs those is a thing of
	its own.

	What it saves, measured (2026-12-16, an i9-13900K with an RTX 3080, a box each, with a sun and
	its shadows, 640 by 360): on HashLink with DirectX 1000 separate things take 1.8 ms a frame and
	10000 take 24 ms; here 1000 take 0.2 ms and 10000 that move every frame 1.7 ms. In Chrome 1000
	separate things take 2.5 ms and 10000 take 21 ms; here 0.7 ms and, all moving, 2.2 ms. Under a
	few hundred, separate things cost nothing worth the difference.
**/
class Many3D extends h3d.scene.Object {
	/** How many stand there now. */
	public var count(default, null) = 0;

	/** The `programmable3d` every one is drawn as (`buildMany3D`), kept hidden under this object: set
	 *  its parameters and every one follows. Null for one made of a plain object. */
	public var thing(default, null):Null<Programmable3D> = null;

	final parts:Array<{batch:h3d.scene.MeshBatch, tone:h3d.shader.ColorMult, rel:h3d.Matrix}> = [];
	// a slot a thing: x, y, z, turn (radians), size
	final places:Array<Float> = [];
	final tones:Array<Int> = [];
	final alive:Array<Bool> = [];
	final free:Array<Int> = [];
	var source:Null<h3d.scene.Object> = null;
	var dirty = true;
	final lastAbs = new h3d.Matrix();
	final one = new h3d.Matrix();
	final placed = new h3d.Matrix();

	public function new(?parent:h3d.scene.Object) {
		super(parent);
		lastAbs.identity();
		one.identity();
	}

	/** Many of an object as it stands: its meshes and their materials. The object itself is not
	 *  drawn by this, and is not kept in a scene. */
	public static function of(source:h3d.scene.Object, ?parent:h3d.scene.Object):Many3D {
		final many = new Many3D(parent);
		many.source = source;
		many.rebuild();
		return many;
	}

	/** Many of a `programmable3d`: kept hidden under this object, where a hot reload finds it, and
	 *  read again whenever it is. */
	public static function ofThing(thing:Programmable3D, ?parent:h3d.scene.Object):Many3D {
		final many = new Many3D(parent);
		many.thing = thing;
		many.source = thing;
		thing.visible = false;
		many.addChild(thing);
		thing.addRebuildListener(many.rebuild);
		many.rebuild();
		return many;
	}

	/** Reads what is drawn again from the object it was made of: its meshes and materials as they
	 *  are now. Every one stays where it is. */
	public function rebuild():Void {
		for (p in parts)
			p.batch.remove();
		parts.resize(0);
		final from = source;
		if (from == null)
			return;
		final inverse = new h3d.Matrix();
		inverse.initInverse(from.getAbsPos());
		for (mesh in from.getMeshes()) {
			if (mesh.primitive == null || !shown(mesh, from))
				continue;
			if (Std.isOfType(mesh, h3d.scene.Skin))
				throw 'Many3D: "' + from.name + '" has a skeleton, and what is animated is not drawn as many: make each a thing of its own';
			final prim = Std.downcast(mesh.primitive, h3d.prim.MeshPrimitive);
			if (prim == null)
				continue; // particles, a trail, a beam: drawn by what makes them
			final multi = Std.downcast(mesh, h3d.scene.MultiMaterial);
			final materials = multi != null ? multi.materials : [mesh.material];
			final batch = new h3d.scene.MeshBatch(prim, materialOf(materials[0]), this);
			for (i in 1...materials.length) {
				final more = materialOf(materials[i]);
				for (pass in more.getPasses())
					@:privateAccess pass.batchMode = true;
				batch.materials.push(more);
			}
			final tone = new h3d.shader.ColorMult();
			for (m in batch.materials)
				m.mainPass.addShader(tone);
			final rel = new h3d.Matrix();
			rel.multiply3x4(mesh.getAbsPos(), inverse);
			parts.push({batch: batch, tone: tone, rel: rel});
		}
		dirty = true;
	}

	/** A material as the thing has it now. Heaps' own copy has its colours and pictures, and for the rest
	 *  what a new material has: whether it is lit, what its `shader` lines put on it and its outline's
	 *  pass are copied here. */
	static function materialOf(from:h3d.mat.Material):h3d.mat.Material {
		final made:h3d.mat.Material = cast from.clone();
		made.mainPass.load(from.mainPass);
		putShaders(from.mainPass, made.mainPass);
		for (pass in from.getPasses()) {
			if (pass == from.mainPass || pass.name == "shadow")
				continue;
			final more = new h3d.mat.Pass(pass.name, null, made.mainPass);
			more.load(pass);
			putShaders(pass, more);
			made.addPass(more);
		}
		return made;
	}

	/** The shaders of one pass that another has none like, in the order they stand. */
	static function putShaders(from:h3d.mat.Pass, to:h3d.mat.Pass):Void {
		final all = [for (s in from.getShaders()) s];
		// what the copy has of its own, each for one of the same class: a game may have put two of one
		final own = [for (s in to.getShaders()) Type.getClass(s)];
		var i = all.length;
		while (--i >= 0)
			if (!own.remove(Type.getClass(all[i])))
				to.addShader(all[i]);
	}

	static function shown(mesh:h3d.scene.Object, under:h3d.scene.Object):Bool {
		var at:Null<h3d.scene.Object> = mesh;
		while (at != null && at != under) {
			if (!at.visible)
				return false;
			at = at.parent;
		}
		return true;
	}

	/** Stands one more: at `x, y, z`, turned `turn` degrees round z, `size` times its size. Returns
	 *  what it is known by from now on (`place`, `tint`, `removeAt`). */
	public function add(x:Float, y:Float, z:Float, turn:Float = 0, size:Float = 1):Int {
		var i = free.pop();
		if (i == null) {
			i = alive.length;
			alive.push(true);
			tones.push(0xFFFFFF);
			for (_ in 0...5)
				places.push(0);
		} else {
			alive[i] = true;
			tones[i] = 0xFFFFFF;
		}
		final at = i * 5;
		places[at] = x;
		places[at + 1] = y;
		places[at + 2] = z;
		places[at + 3] = hxd.Math.degToRad(turn);
		places[at + 4] = size;
		count++;
		dirty = true;
		return i;
	}

	inline function check(i:Int):Void {
		if (i < 0 || i >= alive.length || !alive[i])
			throw 'Many3D: there is no thing $i (removed, or never added)';
	}

	/** Moves one; its turn (degrees) and size stay as they are when not given. */
	public function place(i:Int, x:Float, y:Float, z:Float, ?turn:Float, ?size:Float):Void {
		check(i);
		final at = i * 5;
		places[at] = x;
		places[at + 1] = y;
		places[at + 2] = z;
		if (turn != null)
			places[at + 3] = hxd.Math.degToRad(turn);
		if (size != null)
			places[at + 4] = size;
		dirty = true;
	}

	/** A colour over one's own (`0xRRGGBB`; white, as given, leaves it as it is). */
	public function tint(i:Int, color:Int):Void {
		check(i);
		tones[i] = color & 0xFFFFFF;
		dirty = true;
	}

	/** Takes one away. What it was known by is given to one added later. */
	public function removeAt(i:Int):Void {
		check(i);
		alive[i] = false;
		free.push(i);
		count--;
		dirty = true;
	}

	/** Takes every one away. */
	public function clear():Void {
		places.resize(0);
		tones.resize(0);
		alive.resize(0);
		free.resize(0);
		count = 0;
		dirty = true;
	}

	/** Whether `i` is one that stands there now. */
	public function has(i:Int):Bool {
		return i >= 0 && i < alive.length && alive[i];
	}

	/** How many calls the graphics card is given for all of them, in one pass: for a test, and to see what it saves. */
	public function batches():Int {
		return parts.length;
	}

	/** Back in a scene: Heaps dropped the batches' passes when it was taken out, so every one is
	 *  given to them again at the next sync, moved or not. */
	override function onAdd() {
		super.onAdd();
		dirty = true;
	}

	override function sync(ctx:h3d.scene.RenderContext) {
		super.sync(ctx);
		final abs = getAbsPos();
		if (!same(abs, lastAbs)) {
			lastAbs.load(abs);
			dirty = true;
		}
		if (dirty) {
			dirty = false;
			emitAll(abs);
		}
	}

	static inline function same(a:h3d.Matrix, b:h3d.Matrix):Bool {
		return a._11 == b._11 && a._12 == b._12 && a._13 == b._13 && a._21 == b._21 && a._22 == b._22 && a._23 == b._23 && a._31 == b._31
			&& a._32 == b._32 && a._33 == b._33 && a._41 == b._41 && a._42 == b._42 && a._43 == b._43;
	}

	/** Every one given to the batches again, where it is now. */
	function emitAll(abs:h3d.Matrix):Void {
		for (p in parts) {
			final batch = p.batch;
			final tone = p.tone;
			batch.begin(count);
			for (i in 0...alive.length) {
				if (!alive[i])
					continue;
				final at = i * 5;
				final size = places[at + 4];
				final c = Math.cos(places[at + 3]) * size, s = Math.sin(places[at + 3]) * size;
				one._11 = c;
				one._12 = s;
				one._21 = -s;
				one._22 = c;
				one._33 = size;
				one._41 = places[at];
				one._42 = places[at + 1];
				one._43 = places[at + 2];
				// the mesh in the thing, the thing in its place, the place in the world
				placed.multiply3x4(p.rel, one);
				placed.multiply3x4(placed, abs);
				final color = tones[i];
				tone.color.set(((color >> 16) & 0xFF) / 255, ((color >> 8) & 0xFF) / 255, (color & 0xFF) / 255, 1);
				batch.worldPosition = placed;
				batch.emitInstance();
			}
		}
	}
}
