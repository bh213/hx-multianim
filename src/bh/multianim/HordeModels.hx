package bh.multianim;

import bh.base.Model3D;

/** Something that happens in a clip, at a part of its length (0 its start, 1 its end): `attack`'s "hit" at 0.45. */
typedef HordeEvent = {name:String, at:Float};

typedef HordeModelOptions = {
	/** Where the model looks in its file, in degrees round z as Heaps has it: 0 along x (a glTF file's
	 *  front, +Z), -90 for a glTF file whose figure looks along its +X. A figure turned 0 looks along the world's x. */
	?facing:Float,
	/** The model's size is multiplied by this. */
	?size:Float,
	/** The clips that go round and round; the set's `loops` when not given. */
	?loops:Array<String>,
	/** What happens in its clips; the set's `events` when not given. */
	?events:Map<String, Array<HordeEvent>>,
	/** How tall in pixels a figure is on the screen from which each level of detail is drawn, the finest
	 *  first; the set's `detail` when not given. */
	?detail:Array<Float>,
	/** Its faces are seen from behind too, as a wing of one sheet must be; as its file says when not given
	 *  (glTF's `doubleSided`). */
	?bothSides:Bool,
	/** For `addGlb`: gives the bytes of a picture that is a file beside the GLB, by its name in it. */
	?resolve:String -> Null<haxe.io.Bytes>,
	/** For a model with colours on its points and no picture: what each colour (0xRRGGBB) is painted as
	 *  (0xAARRGGBB, alpha 0 where the owner's colour goes); as it is when not given. */
	?paint:Int -> Int
};

/** One clip of a model, as it is in the picture of poses. */
class HordeClip {
	public final name:String;

	/** Its first row among the model's. */
	public final first:Int;

	/** How many rows it goes through, less one: a clip of 24 steps has 25 rows. */
	public final steps:Int;

	/** How long it is at its own speed. */
	public final seconds:Float;

	public final loops:Bool;
	public final events:Array<HordeEvent>;

	public function new(name:String, first:Int, steps:Int, seconds:Float, loops:Bool, events:Array<HordeEvent>) {
		this.name = name;
		this.first = first;
		this.steps = steps;
		this.seconds = seconds;
		this.loops = loops;
		// Preserve the caller's order for simultaneous marks and leave shared settings untouched.
		this.events = events.copy();
		for (event in this.events)
			if (!Math.isFinite(event.at) || event.at < 0 || event.at > 1)
				throw 'HordeModels: "' + name + '" has an event outside the clip';
		haxe.ds.ArraySort.sort(this.events, (a, b) -> a.at < b.at ? -1 : a.at > b.at ? 1 : 0);
	}
}

/** What a level of detail of a model is drawn from. */
class HordeShape extends h3d.prim.MeshPrimitive {
	static var FORMAT:Null<hxd.BufferFormat>;

	public final vertices:Int;

	/** How many joints move one point here: 4, 2 or 1. */
	public final joints:Int;

	final layout:hxd.BufferFormat;
	final floats:hxd.FloatBuffer;
	final order:hxd.IndexBuffer;
	final bounds:h3d.col.Bounds;

	public static function format():hxd.BufferFormat {
		var f = FORMAT;
		if (f == null) {
			f = hxd.BufferFormat.make([
				new hxd.BufferFormat.BufferInput("position", DVec3),
				new hxd.BufferFormat.BufferInput("normal", DVec3),
				new hxd.BufferFormat.BufferInput("uv", DVec2),
				new hxd.BufferFormat.BufferInput("weights", DVec3),
				new hxd.BufferFormat.BufferInput("indexes", DBytes4),
				new hxd.BufferFormat.BufferInput("hull", DVec3)
			]);
			FORMAT = f;
		}
		return f;
	}

	public function new(floats:hxd.FloatBuffer, order:hxd.IndexBuffer, joints:Int, bounds:h3d.col.Bounds, painted:Bool = false) {
		layout = painted ? format().append("paintUV", DVec2) : format();
		this.floats = floats;
		this.order = order;
		this.joints = joints;
		this.bounds = bounds;
		vertices = Std.int(floats.length / layout.stride);
	}

	override function triCount():Int
		return Std.int(order.length / 3);

	override function vertexCount():Int
		return vertices;

	override function getBounds():h3d.col.Bounds
		return bounds;

	override function getMaterialIndexCount(material:Int, lod:Int = 0):Int
		return order.length;

	override function alloc(engine:h3d.Engine):Void {
		dispose();
		final made = new h3d.Buffer(vertices, layout);
		made.uploadFloats(floats, 0, vertices);
		buffer = made;
		indexes = h3d.Indexes.alloc(order);
	}
}

/** A shape as it was read, before its points are put in the order they are kept in. */
private typedef ShapeRead = {
	vertices:Int,
	position:Array<Float>,
	normal:Array<Float>,
	uv:Array<Float>,
	// four a point: which of the model's joints, and how much
	joint:Array<Int>,
	weight:Array<Float>,
	// 0xRRGGBB a point, replaced with palette indices before packing
	color:Array<Int>,
	index:Array<Int>
};

/** One of the models of a `HordeModels`: its levels of detail, its clips, how large it is. */
@:allow(bh.multianim.HordeModels)
class HordeModel {
	public final id:String;
	public var retired(default, null) = false;
	// Only this texture belongs to Horde. The loader owns the material textures.
	public var palette(default, null):Null<h3d.mat.Texture>;

	/** Its levels of detail, the finest first. */
	public final shapes:Array<HordeShape> = [];

	public final clips:Array<HordeClip> = [];

	/** How tall a figure of size 1 stands. */
	public var height(default, null):Float = 1;

	/** How far from the middle of its height a figure of size 1 reaches in any of its clips. */
	public var reach(default, null):Float = 1;

	/** How far from where it stands a figure of size 1 reaches to the sides, standing. */
	public var width(default, null):Float = 1;

	/** What the pointer is tested against, for a figure of size 1 turned 0: from, to and how thick. */
	public var body(default, null):{a:h3d.col.Point, b:h3d.col.Point, r:Float} = {a: new h3d.col.Point(), b: new h3d.col.Point(), r: 1};

	public final detail:Array<Float>;

	/** The names of the joints, in the order of the picture's columns. */
	public final jointNames:Array<String> = [];

	public var texture(default, null):Null<h3d.mat.Texture> = null;
	public var normalMap(default, null):Null<h3d.mat.Texture> = null;

	/** The first level's surface parameters. Property shaders keep the loader's texture packing. */
	public final baseColor = new h3d.Vector4(1, 1, 1, 1);
	public var properties(default, null):Null<hxsl.Shader>;
	public var emission(default, null):Null<hxsl.Shader>;
	final surfaceTextures:Array<h3d.mat.Texture> = [];

	/** Whether its faces are seen from behind too. */
	public var bothSides(default, null):Bool = false;

	/** Its first column and row in the set's picture of poses (known once the picture is made). */
	public var column(default, null):Int = 0;

	public var row(default, null):Int = 0;

	/** How many rows and columns of the picture are its own. */
	public var rows(default, null):Int = 0;

	public var columns(get, never):Int;

	// half floats, `columns` pixels of 8 bytes a row
	var poses:haxe.io.Bytes = haxe.io.Bytes.alloc(0);
	// the colours of its points, in the order of the pixels of the picture made of them
	final colors:Array<Int> = [];
	// where each joint is among the points as they are read, before any pose
	final rests:Array<h3d.col.Point> = [];

	public function new(id:String, detail:Array<Float>) {
		this.id = id;
		this.detail = detail;
	}

	inline function get_columns():Int
		return jointNames.length * 3;

	public function clip(name:String):Null<HordeClip> {
		for (c in clips)
			if (c.name == name)
				return c;
		return null;
	}

	/** Where a joint is among the model's points before they are posed. */
	public function rest(joint:Int):h3d.col.Point
		return rests[joint];

	/** The matrix of a joint's skin (what takes a point of the model at rest to where the pose has it) at a row
	 *  of the model's, between two rows as the card mixes them. */
	public function skinOf(joint:Int, at:Float, into:h3d.Matrix):h3d.Matrix {
		final low = Std.int(Math.max(0, Math.min(rows - 1, at)));
		final high = low + 1 < rows ? low + 1 : low;
		final k = at - low;
		inline function part(line:Int, n:Int):Float {
			final p = (joint * 3 + line) * 8 + n * 2;
			final a = hxd.BufferFormat.float16to32(poses.getUInt16(low * columns * 8 + p));
			final b = hxd.BufferFormat.float16to32(poses.getUInt16(high * columns * 8 + p));
			return a + (b - a) * k;
		}
		into.identity();
		into._11 = part(0, 0);
		into._21 = part(0, 1);
		into._31 = part(0, 2);
		into._41 = part(0, 3);
		into._12 = part(1, 0);
		into._22 = part(1, 1);
		into._32 = part(1, 2);
		into._42 = part(1, 3);
		into._13 = part(2, 0);
		into._23 = part(2, 1);
		into._33 = part(2, 2);
		into._43 = part(2, 3);
		return into;
	}
}

/**
	The models a `Horde` draws its figures from, each read once: its points, and every frame of its clips
	as the matrices of its joints, all in one picture the card reads (16 bits a number: a model of 32
	joints with seven clips is about 0.2 MB).

	```haxe
	final models = new HordeModels();
	models.facing = -90;                                                  // glTF files whose figures look along +X
	models.addGlb("spears", [close, mid, far]);                           // a file's bytes, the finest first (with heaps-gltf)
	models.add("wolf", [loader.loadModel("models/wolf.glb")]);            // or what the loader reads: HMD, glTF
	final horde = new Horde(s3d, models);
	```

	A model is one mesh with one material, on one skeleton (or on none). Its levels of detail share the
	first one's clips and pictures: they must have the same joints by name, and the same layout of the
	picture. Where the base colour's picture is see-through (alpha 0) a figure has its owner's colour,
	multiplied with what is painted there.

	Reading a model with three levels takes about 0.1 s: do it while a loading screen is shown.
**/
class HordeModels {
	/** What `HordeModelOptions.facing` is when a model's options do not say. */
	public var facing:Float = 0;

	/** The clips that go round and round: every other plays once. */
	public var loops:Array<String> = ["idle", "walk", "run", "fly", "cheer"];

	/** Clips that stay at their last frame when they have played; after any other a figure goes back to "idle". */
	public var holds:Array<String> = ["death"];

	/** What happens in the clips of a model that does not say itself: Figure.play's `onEvent` is told. */
	public var events:Map<String, Array<HordeEvent>> = ["attack" => [{name: "hit", at: 0.45}], "shoot" => [{name: "shoot", at: 0.45}]];

	/** A clip to play for one a model does not have. */
	public var instead:Map<String, String> = ["shoot" => "attack", "cast" => "attack", "cheer" => "idle", "run" => "walk", "fly" => "walk", "hit" => "idle"];

	/** How tall in pixels a figure is from which each level of detail is drawn, the finest first; under the last, the last. */
	public var detail:Array<Float> = [150, 34, 0];

	/** Every model, in the order they were added. */
	public final all:Array<HordeModel> = [];

	/** Whether every model's pictures are there: a browser unpacks them beside the game's own work, and
	 *  until then a figure has no colours. */
	public var ready(get, never):Bool;

	function get_ready():Bool {
		for (m in all) {
			for (t in m.surfaceTextures)
				if (t.flags.has(Loading))
					return false;
			final a = m.texture, b = m.normalMap;
			if ((a != null && a.flags.has(Loading)) || (b != null && b.flags.has(Loading)))
				return false;
		}
		return true;
	}

	/** The picture of all poses. Made when it is first asked for, and again after a model was added. */
	public var poses(get, never):h3d.mat.Texture;

	/** Counts the times the picture was laid out: what was read of it before is somewhere else after. */
	public var laidOut(default, null) = 0;

	var picture:Null<h3d.mat.Texture> = null;
	final byId:Map<String, HordeModel> = new Map();
	var plain:Null<h3d.mat.Texture> = null;

	public function new() {}

	public function get(id:String):HordeModel {
		final m = byId.get(id);
		if (m == null)
			throw 'HordeModels: there is no model "' + id + '" (there are: ' + [for (m in all) m.id].join(", ") + ')';
		return m;
	}

	public function has(id:String):Bool
		return byId.exists(id);

	#if heaps_gltf
	/** Reads a model from glTF files, a file a level of detail, the finest first. Only the first one's
	 *  pictures are made. `fps`: how many frames a second its clips are kept at (24, what they are made at). */
	public function addGlb(id:String, files:Array<haxe.io.Bytes>, ?options:HordeModelOptions, fps:Float = 24):HordeModel {
		return add(id, [
			for (i in 0...files.length) {
				final name = i == 0 ? id : id + "." + i;
				final gltf = hxd.fmt.gltf.GltfModel.fromBytes(name, files[i], options != null ? options.resolve : null, {sampling: fps});
				gltf.pictures = i == 0;
				new Model3D(name, () -> gltf.makeObject(false), n -> gltf.loadAnimation(n), () -> gltf.animationNames());
			}
		], options);
	}
	#end

	/** Reads a model: its levels of detail, the finest first. */
	public function add(id:String, levels:Array<Model3D>, ?options:HordeModelOptions):HordeModel {
		if (byId.exists(id))
			throw 'HordeModels: there is a model "' + id + '" already';
		if (levels.length == 0)
			throw 'HordeModels: "' + id + '" has no file';
		final o:HordeModelOptions = options != null ? options : {};
		final model = new HordeModel(id, o.detail != null ? o.detail : detail);
		final turn = new h3d.Matrix();
		turn.identity();
		turn.rotate(0, 0, -hxd.Math.degToRad(o.facing != null ? o.facing : facing));
		final size = o.size != null ? o.size : 1.0;
		turn.scale(size, size, size);

		final root = levels[0].makeObject();
		final mesh = meshOf(root, id);
		for (n in jointsOf(mesh))
			model.jointNames.push(n);
		if (model.jointNames.length > 256)
			throw 'HordeModels: "' + id + '" has ' + model.jointNames.length + ' bound joints, maximum 256';
		final skinned = Std.downcast(mesh, h3d.scene.Skin);
		for (j in 0...model.jointNames.length) {
			final p = new h3d.col.Point();
			if (skinned != null)
				p.transform(skinned.getSkinData().boundJoints[j].transPos.getInverse());
			model.rests.push(p);
		}
		final rowsMade:Array<haxe.io.Bytes> = [];
		bake(model, levels[0], root, mesh, turn, o, rowsMade);
		final width = model.columns * 8;
		model.rows = rowsMade.length;
		model.poses = haxe.io.Bytes.alloc(width * rowsMade.length);
		for (i in 0...rowsMade.length)
			model.poses.blit(i * width, rowsMade[i], 0, width);

		final material = mesh.material;
		model.baseColor.load(material.color);
		model.texture = material.texture;
		final pass = material.mainPass;
		model.properties = pass.getShader(h3d.shader.pbr.PropsValues);
		final packed = pass.getShader(h3d.shader.pbr.PropsTexture);
		if (packed != null) {
			model.properties = packed;
			model.surfaceTextures.push(packed.texture);
		}
		#if heaps_gltf
		final factors = pass.getShader(hxd.fmt.gltf.Shaders.PbrProps);
		final maps = pass.getShader(hxd.fmt.gltf.Shaders.PbrPropsTextured);
		if (factors != null)
			model.properties = factors;
		if (maps != null) {
			if (maps.occlusionOnUV2)
				throw 'HordeModels: "' + id + '" needs a second UV set for occlusion';
			model.properties = maps;
			if (maps.hasMetalRough)
				model.surfaceTextures.push(maps.metalRoughTexture);
			if (maps.hasOcclusion)
				model.surfaceTextures.push(maps.occlusionTexture);
		}
		final extra = material.getPass("forwardAlpha");
		final emission = extra == null ? null : extra.getShader(hxd.fmt.gltf.Shaders.EmissionPbr);
		if (emission != null) {
			if (emission.hasTexture && emission.useUV2)
				throw 'HordeModels: "' + id + '" needs a second UV set for emission';
			model.emission = emission;
			if (emission.hasTexture)
				model.surfaceTextures.push(emission.texture);
		}
		#end
		model.normalMap = material.normalMap;
		model.bothSides = o.bothSides != null ? o.bothSides : material.mainPass.culling == None;
		for (level in 0...levels.length) {
			final m = level == 0 ? mesh : meshOf(levels[level].makeObject(), id + " (level " + level + ")");
			// far away a point needs no more than the two joints that move it most
			final joints = level < 2 ? 4 : 2;
			final read = readShape(model, m, level);
			if (level > 0 && (read.color.length > 0) != (model.colors.length > 0))
				throw 'HordeModels: level ' + level + ' of "' + id + '" has a different vertex colour layout';
			if (read.color.length > 0)
				indexColours(model, read);
			model.shapes.push(shapeOf(read, joints));
			if (level == 0)
				measure(model, read);
		}
		// Upload only after every level and joint mapping has passed validation.
		if (model.colors.length > 0)
			makePalette(model, o.paint);
		byId.set(id, model);
		all.push(model);
		drop();
		return model;
	}

	static inline final PALETTE_SIDE = 32;

	static function indexColours(model:HordeModel, read:ShapeRead):Void {
		final side = PALETTE_SIDE;
		final places:Map<Int, Int> = [for (i => c in model.colors) c => i];
		for (v in 0...read.vertices) {
			final c = read.color[v];
			var i = places.get(c);
			if (i == null) {
				i = model.colors.length;
				if (i >= side * side)
					throw 'HordeModels: "' + model.id + '" has more than ' + side * side + ' colours on its points: give it a picture';
				model.colors.push(c);
				places.set(c, i);
			}
			read.color[v] = i;
		}
	}

	static function makePalette(model:HordeModel, paint:Null<Int -> Int>):Void {
		final side = PALETTE_SIDE;
		final pixels = hxd.Pixels.alloc(side, side, RGBA);
		pixels.clear(0xFFFFFFFF);
		for (i => c in model.colors)
			pixels.setPixel(i % side, Std.int(i / side), paint != null ? paint(c) : 0xFF000000 | c);
		final t = new h3d.mat.Texture(side, side, null, RGBA);
		t.setName("horde colours");
		t.filter = Nearest;
		t.mipMap = None;
		try {
			t.uploadPixels(pixels);
		} catch (e) {
			t.dispose();
			throw e;
		}
		t.realloc = () -> t.uploadPixels(pixels);
		model.palette = t;
		if (model.texture == null)
			model.texture = t;
	}

	/** A linear colour's channel, as glTF has it on points, from 0 to 255 as it is on the screen. */
	static function shownAs(v:Float):Int {
		final s = v <= 0.0031308 ? v * 12.92 : 1.055 * Math.pow(v, 1 / 2.4) - 0.055;
		return s <= 0 ? 0 : (s >= 1 ? 255 : Math.round(s * 255));
	}

	/** Takes a model out: no figure may be drawn from it any more. */
	public function remove(id:String):Void {
		final m = byId.get(id);
		if (m == null)
			return;
		byId.remove(id);
		all.remove(m);
		m.retired = true;
		if (m.palette != null) {
			m.palette.realloc = null;
			m.palette.dispose();
		}
		for (s in m.shapes)
			s.dispose();
		drop();
	}

	/** Frees the picture and the shapes. The models' own pictures are their loader's. */
	public function dispose():Void {
		for (m in all.copy())
			remove(m.id);
		drop();
	}

	function drop():Void {
		final p = picture;
		if (p != null) {
			p.realloc = null;
			p.dispose();
		}
		picture = null;
	}

	function get_poses():h3d.mat.Texture {
		final had = picture;
		if (had != null && !had.isDisposed())
			return had;
		final made = layOut();
		picture = made;
		laidOut++;
		return made;
	}

	/** One model's rows beside another's, in shelves, the highest first. */
	function layOut():h3d.mat.Texture {
		final order = all.copy();
		order.sort((a, b) -> b.rows - a.rows);
		var widest = 4, area = 0;
		for (m in order) {
			if (m.columns > widest)
				widest = m.columns;
			area += m.columns * m.rows;
		}
		// a power of 2, so that a column's middle is a number the card has exactly
		var width = 64;
		while (width < widest || (width < 2048 && width * width < area))
			width <<= 1;
		var x = 0, y = 0, shelf = 0;
		for (m in order) {
			if (x + m.columns > width) {
				x = 0;
				y += shelf;
				shelf = 0;
			}
			m.column = x;
			m.row = y;
			x += m.columns;
			if (m.rows > shelf)
				shelf = m.rows;
		}
		final height = Std.int(Math.max(1, y + shelf));
		if (height > 8192)
			throw 'HordeModels: ' + all.length + ' models have more poses than one picture holds: make a second HordeModels';
		final bytes = haxe.io.Bytes.alloc(width * height * 8);
		for (m in order)
			for (r in 0...m.rows)
				bytes.blit(((m.row + r) * width + m.column) * 8, m.poses, r * m.columns * 8, m.columns * 8);
		final t = new h3d.mat.Texture(width, height, null, RGBA16F);
		t.setName("horde poses");
		t.filter = Linear;
		t.mipMap = None;
		t.wrap = Clamp;
		final pixels = new hxd.Pixels(width, height, bytes, RGBA16F);
		t.uploadPixels(pixels);
		t.realloc = () -> t.uploadPixels(pixels);
		return t;
	}

	/** White, for a model with no picture. */
	public function white():h3d.mat.Texture {
		var p = plain;
		if (p == null) {
			p = h3d.mat.Texture.fromColor(0xFFFFFF);
			plain = p;
		}
		return p;
	}

	static function meshOf(root:h3d.scene.Object, id:String):h3d.scene.Mesh {
		final found = [for (m in root.getMeshes()) if (Std.isOfType(m.primitive, h3d.prim.HMDModel)) m];
		if (found.length != 1)
			throw 'HordeModels: "' + id + '" has ' + found.length + ' meshes, expected one';
		final mesh = found[0];
		// Skin splits may repeat the same material for several joint groups.
		for (material in mesh.getMeshMaterials())
			if (material != mesh.material)
				throw 'HordeModels: "' + id + '" has more than one material';
		return mesh;
	}

	static function jointsOf(mesh:h3d.scene.Mesh):Array<String> {
		final skin = Std.downcast(mesh, h3d.scene.Skin);
		if (skin == null)
			return [mesh.name != null ? mesh.name : "mesh"];
		return [for (j in skin.getSkinData().boundJoints) j.name];
	}

	/** Every clip's frames as rows of half floats, three pixels a joint: its matrix's columns, in the world
	 *  of a figure that stands at 0 and looks along x. */
	function bake(model:HordeModel, from:Model3D, root:h3d.scene.Object, mesh:h3d.scene.Mesh, turn:h3d.Matrix, o:HordeModelOptions, rows:Array<haxe.io.Bytes>):Void {
		final skin = Std.downcast(mesh, h3d.scene.Skin);
		final count = model.jointNames.length;
		// what a clip moves is put back before the next: one that says nothing of a joint leaves it at rest
		final objects = [for (x in root.findAll(x -> x)) x];
		final stood = [for (x in objects) x.defaultTransform != null ? x.defaultTransform.clone() : null];
		function rest():Void {
			root.stopAnimation(true);
			for (i in 0...objects.length)
				objects[i].defaultTransform = stood[i];
			if (skin != null)
				for (d in @:privateAccess skin.jointsData)
					@:privateAccess d.currentRelPos = null;
		}
		final m = new h3d.Matrix();
		function frame():haxe.io.Bytes {
			mesh.getAbsPos(); // and all it hangs on
			if (skin != null)
				@:privateAccess {
					skin.jointsUpdated = true;
					skin.syncJoints();
				}
			final row = haxe.io.Bytes.alloc(count * 24);
			for (j in 0...count) {
				m.multiply3x4(skin != null ? @:privateAccess skin.currentPalette[j] : mesh.getAbsPos(), turn);
				final p = j * 24;
				put(row, p, m._11);
				put(row, p + 2, m._21);
				put(row, p + 4, m._31);
				put(row, p + 6, m._41);
				put(row, p + 8, m._12);
				put(row, p + 10, m._22);
				put(row, p + 12, m._32);
				put(row, p + 14, m._42);
				put(row, p + 16, m._13);
				put(row, p + 18, m._23);
				put(row, p + 20, m._33);
				put(row, p + 22, m._43);
			}
			return row;
		}
		final loopsHere = o.loops != null ? o.loops : loops;
		final eventsHere = o.events != null ? o.events : events;
		final names = from.animationNames();
		for (name in names) {
			final anim = from.loadAnimation(name);
			if (anim == null)
				continue;
			rest();
			final playing = root.playAnimation(anim);
			playing.pause = true;
			final goesRound = loopsHere.indexOf(name) >= 0;
			final first = rows.length;
			final frames = Std.int(Math.max(1, anim.frameCount));
			playing.loop = false;
			for (f in 0...frames) {
				playing.setFrame(f);
				playing.sync();
				rows.push(frame());
			}
			// what goes round ends as it began: a last frame that is not the first has it after it
			if (goesRound && frames > 1 && !alike(rows[first], rows[rows.length - 1]))
				rows.push(rows[first]);
			// a clip is asked for between two rows
			if (rows.length - first < 2)
				rows.push(rows[first]);
			final steps = rows.length - first - 1;
			final marks = eventsHere.get(name);
			model.clips.push(new HordeClip(name, first, steps, steps / Math.max(1, anim.sampling), goesRound, marks != null ? marks : []));
		}
		if (names.length == 0) {
			// a thing that does not move
			rows.push(frame());
			rows.push(rows[0]);
			model.clips.push(new HordeClip("idle", 0, 1, 1, true, []));
		}
		rest();
	}

	static inline function put(into:haxe.io.Bytes, at:Int, v:Float):Void {
		// to the nearest, where Heaps' own cuts off: half of the last bit it keeps is put on first
		into.setUInt16(at, hxd.BufferFormat.float32to16(haxe.io.FPHelper.i32ToFloat(haxe.io.FPHelper.floatToI32(v) + 0x1000)));
	}

	static function alike(a:haxe.io.Bytes, b:haxe.io.Bytes):Bool {
		var i = 0;
		while (i < a.length) {
			if (Math.abs(hxd.BufferFormat.float16to32(a.getUInt16(i)) - hxd.BufferFormat.float16to32(b.getUInt16(i))) > 0.004)
				return false;
			i += 2;
		}
		return true;
	}

	/** The points of a mesh, with the model's own joints by name. */
	function readShape(model:HordeModel, mesh:h3d.scene.Mesh, level:Int):ShapeRead {
		final prim = cast(mesh.primitive, h3d.prim.HMDModel);
		final lib = @:privateAccess prim.lib;
		final geometry = @:privateAccess prim.data;
		final skin = Std.downcast(mesh, h3d.scene.Skin);
		inline function has(name:String):Bool
			return geometry.vertexFormat.getInput(name) != null;
		final inputs = [new hxd.BufferFormat.BufferInput("position", DVec3), new hxd.BufferFormat.BufferInput("normal", DVec3)];
		if (has("uv"))
			inputs.push(new hxd.BufferFormat.BufferInput("uv", DVec2));
		// Heaps keeps three floats of a colour, or four with what is see-through
		final painted = has("color");
		if (!has("uv") && (model.texture != null || model.normalMap != null || model.surfaceTextures.length > 0))
			throw 'HordeModels: level ' + level + ' of "' + model.id + '" needs UVs for its textures';
		final paints = painted ? geometry.vertexFormat.getInput("color").type.getSize() : 0;
		if (painted)
			inputs.push(new hxd.BufferFormat.BufferInput("color", paints == 4 ? DVec4 : DVec3));
		if (skin != null) {
			inputs.push(new hxd.BufferFormat.BufferInput("weights", DVec3));
			inputs.push(new hxd.BufferFormat.BufferInput("indexes", DBytes4));
		}
		final format = hxd.BufferFormat.make(inputs);
		final data = lib.getBuffers(geometry, format);
		final stride = format.stride;
		final n = geometry.vertexCount;
		final read:ShapeRead = {vertices: n, position: [], normal: [], uv: [], joint: [], weight: [], color: [], index: [for (i in data.indexes) i]};
		// the joint of the model for each the file's points may name: apart for each part a skin is drawn in
		final parts:Array<{first:Int, count:Int, joints:Array<Int>}> = [];
		if (skin != null) {
			final s = skin.getSkinData();
			inline function known(j:h3d.anim.Skin.Joint):Int {
				final at = model.jointNames.indexOf(j.name);
				if (at < 0)
					throw 'HordeModels: level ' + level + ' of "' + model.id + '" has a joint "' + j.name + '" its first level has not';
				return at;
			}
			if (s.splitJoints == null)
				parts.push({first: 0, count: data.indexes.length, joints: [for (j in s.boundJoints) known(j)]});
			else {
				var first = 0;
				for (i in 0...s.splitJoints.length) {
					parts.push({first: first, count: geometry.indexCounts[i], joints: [for (j in s.splitJoints[i].joints) known(j)]});
					first += geometry.indexCounts[i];
				}
			}
		}
		for (v in 0...n) {
			var p = v * stride;
			for (_ in 0...3)
				read.position.push(data.vertexes[p++]);
			for (_ in 0...3)
				read.normal.push(data.vertexes[p++]);
			for (_ in 0...2)
				read.uv.push(has("uv") ? data.vertexes[p++] : 0.0);
			if (painted) {
				var c = 0;
				for (n in 0...paints) {
					final v = data.vertexes[p++];
					if (n < 3)
						c = c << 8 | shownAs(v);
				}
				read.color.push(c);
			}
			for (_ in 0...4) {
				read.joint.push(0);
				read.weight.push(0);
			}
			if (skin == null)
				read.weight[v * 4] = 1;
		}
		final four = skin != null && skin.getSkinData().bonesPerVertex == 4;
		for (part in parts)
			for (i in part.first...part.first + part.count) {
				final v = read.index[i];
				final p = v * stride + stride - 4;
				final w0:Float = data.vertexes[p], w1:Float = data.vertexes[p + 1], w2:Float = data.vertexes[p + 2];
				final four4 = haxe.io.FPHelper.floatToI32(data.vertexes[p + 3]);
				final w = [w0, w1, w2, four ? Math.max(0, 1 - w0 - w1 - w2) : 0];
				for (k in 0...4) {
					final slot = (four4 >>> (k << 3)) & 0xFF;
					read.weight[v * 4 + k] = w[k];
					read.joint[v * 4 + k] = w[k] > 0 && slot < part.joints.length ? part.joints[slot] : 0;
				}
			}
		return read;
	}

	/** The points as the card is given them: the joints that count most first, in an order that lets the card
	 *  use again what it has just worked out, with the normal a line is pushed out along. */
	static function shapeOf(read:ShapeRead, joints:Int):HordeShape {
		final n = read.vertices;
		if (n > 65535)
			throw 'HordeModels: a shape of ' + n + ' points is more than 65535';
		final hull = hullOf(read);
		final index = MeshOrder.triangles(read.index, n);
		final place = MeshOrder.points(index, n);
		final floats = new hxd.FloatBuffer();
		final from = [for (_ in 0...n) 0];
		for (v in 0...n)
			from[place[v]] = v;
		final bounds = new h3d.col.Bounds();
		final order = [0, 1, 2, 3];
		for (at in 0...n) {
			final v = from[at];
			for (k in 0...3)
				floats.push(read.position[v * 3 + k]);
			bounds.addPos(read.position[v * 3], read.position[v * 3 + 1], read.position[v * 3 + 2]);
			for (k in 0...3)
				floats.push(read.normal[v * 3 + k]);
			floats.push(read.uv[v * 2]);
			floats.push(read.uv[v * 2 + 1]);
			order.sort((a, b) -> read.weight[v * 4 + a] < read.weight[v * 4 + b] ? 1 : read.weight[v * 4 + a] > read.weight[v * 4 + b] ? -1 : a - b);
			var sum = 0.0;
			for (k in 0...joints)
				sum += read.weight[v * 4 + order[k]];
			if (sum <= 0)
				sum = 1;
			var bits = 0;
			for (k in 0...4) {
				final w = k < joints ? read.weight[v * 4 + order[k]] / sum : 0.0;
				if (k < 3)
					floats.push(k == 0 && w == 0 ? 1.0 : w < 0.002 ? 0.0 : w);
				bits |= (w > 0 ? read.joint[v * 4 + order[k]] : 0) << (k << 3);
			}
			floats.push(haxe.io.FPHelper.i32ToFloat(bits));
			for (k in 0...3)
				floats.push(hull[v * 3 + k]);
			if (read.color.length > 0) {
				final i = read.color[v];
				floats.push((i % PALETTE_SIDE + 0.5) / PALETTE_SIDE);
				floats.push((Std.int(i / PALETTE_SIDE) + 0.5) / PALETTE_SIDE);
			}
		}
		final out = new hxd.IndexBuffer();
		for (i in index)
			out.push(place[i]);
		return new HordeShape(floats, out, joints, bounds, read.color.length > 0);
	}

	/** For every point the normals of all the points at the same place, together: hard edges and the seams of
	 *  the picture part them, and a shape pushed out along them comes apart there. */
	static function hullOf(read:ShapeRead):Array<Float> {
		final sums:Map<String, Array<Float>> = new Map();
		final keys = [
			for (v in 0...read.vertices)
				Math.round(read.position[v * 3] * 2000) + "," + Math.round(read.position[v * 3 + 1] * 2000) + "," + Math.round(read.position[v * 3 + 2] * 2000)
		];
		for (v in 0...read.vertices) {
			var s = sums.get(keys[v]);
			if (s == null) {
				s = [0, 0, 0];
				sums.set(keys[v], s);
			}
			for (k in 0...3)
				s[k] += read.normal[v * 3 + k];
		}
		final out = [];
		for (v in 0...read.vertices) {
			final s = sums.get(keys[v]);
			final l = s == null ? 0.0 : Math.sqrt(s[0] * s[0] + s[1] * s[1] + s[2] * s[2]);
			for (k in 0...3)
				out.push(s == null || l < 1e-4 ? read.normal[v * 3 + k] : s[k] / l);
		}
		return out;
	}

	/** How large the model is: what it reaches in every clip, and what the pointer is tested against, from how
	 *  it stands in the first frame of "idle" (or of its first clip). */
	function measure(model:HordeModel, read:ShapeRead):Void {
		final skin = new h3d.Matrix();
		final at = new h3d.col.Point();
		final joints = model.jointNames.length;
		final stands = model.clip("idle");
		final row = stands != null ? stands.first : 0;
		final skins = [for (j in 0...joints) model.skinOf(j, row, new h3d.Matrix())];
		final xs = [], ys = [], zs = [];
		// what each joint moves, in a box, as the points are at rest
		final boxes:Array<Null<h3d.col.Bounds>> = [for (_ in 0...joints) null];
		for (v in 0...read.vertices) {
			var x = 0.0, y = 0.0, z = 0.0;
			for (k in 0...4) {
				final w = read.weight[v * 4 + k];
				if (w <= 0)
					continue;
				final j = read.joint[v * 4 + k];
				at.set(read.position[v * 3], read.position[v * 3 + 1], read.position[v * 3 + 2]);
				if (w > 0.1) {
					var box = boxes[j];
					if (box == null) {
						box = new h3d.col.Bounds();
						boxes[j] = box;
					}
					box.addPoint(at);
				}
				at.transform(skins[j]);
				x += at.x * w;
				y += at.y * w;
				z += at.z * w;
			}
			xs.push(x);
			ys.push(y);
			zs.push(z);
		}
		for (list in [xs, ys, zs])
			list.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		// a spear's tip and a wing's are not what one points at
		function part(list:Array<Float>, k:Float):Float
			return list.length == 0 ? 0 : list[Std.int((list.length - 1) * k)];
		model.height = Math.max(0.01, zs.length == 0 ? 1 : zs[zs.length - 1]);
		final high = Math.max(part(zs, 0.97), 0.01), low = Math.max(0, part(zs, 0.0));
		final x0 = part(xs, 0.04), x1 = part(xs, 0.96), y0 = part(ys, 0.04), y1 = part(ys, 0.96);
		final long = Math.max(x1 - x0, y1 - y0), thin = Math.max(0.01, Math.min(x1 - x0, y1 - y0));
		model.width = Math.max(Math.max(-x0, x1), Math.max(-y0, y1));
		final mx = (x0 + x1) / 2, my = (y0 + y1) / 2;
		if (high - low >= long * 0.8) {
			final r = Math.min((high - low) / 2, Math.max(thin / 2, (high - low) * 0.18));
			model.body = {a: new h3d.col.Point(mx, my, low + r), b: new h3d.col.Point(mx, my, high - r), r: r};
		} else {
			final r = Math.min(long / 2, Math.max(thin, high - low) / 2);
			final mz = (high + low) / 2, reach = long / 2 - r;
			final alongX = x1 - x0 >= y1 - y0;
			model.body = {
				a: new h3d.col.Point(mx - (alongX ? reach : 0), my - (alongX ? 0 : reach), mz),
				b: new h3d.col.Point(mx + (alongX ? reach : 0), my + (alongX ? 0 : reach), mz),
				r: r
			};
		}
		var far = 0.0;
		final middle = model.height / 2;
		for (r in 0...model.rows)
			for (j in 0...joints) {
				final box = boxes[j];
				if (box == null)
					continue;
				model.skinOf(j, r, skin);
				for (c in 0...8) {
					at.set(c & 1 == 0 ? box.xMin : box.xMax, c & 2 == 0 ? box.yMin : box.yMax, c & 4 == 0 ? box.zMin : box.zMax);
					at.transform(skin);
					final z = at.z - middle;
					final d = at.x * at.x + at.y * at.y + z * z;
					if (d > far)
						far = d;
				}
			}
		model.reach = Math.sqrt(far);
	}
}

/** The order a shape's triangles and points are drawn in: a card keeps the last few points it worked out, and
 *  a point that is posed by twelve reads of a picture is worth using again. */
class MeshOrder {
	static inline final KEPT = 20;

	/** The triangles so that each has as many points as can be among the last ones ("Fast triangle reordering for
	 *  vertex locality and reduced overdraw", Sander, Nehab and Barczak, 2007). */
	public static function triangles(index:Array<Int>, points:Int):Array<Int> {
		final count = Std.int(index.length / 3);
		final live = [for (_ in 0...points) 0];
		for (v in index)
			live[v]++;
		final first = [0];
		for (v in 0...points)
			first.push(first[v] + live[v]);
		final fill = first.copy();
		final of = [for (_ in 0...index.length) 0];
		for (t in 0...count)
			for (k in 0...3)
				of[fill[index[t * 3 + k]]++] = t;
		final when = [for (_ in 0...points) 0];
		final done = [for (_ in 0...count) false];
		final dead:Array<Int> = [];
		final out:Array<Int> = [];
		var now = KEPT + 1, next = 0, fan = points > 0 ? 0 : -1;
		while (fan >= 0) {
			final near:Array<Int> = [];
			for (i in first[fan]...first[fan + 1]) {
				final t = of[i];
				if (done[t])
					continue;
				done[t] = true;
				for (k in 0...3) {
					final v = index[t * 3 + k];
					out.push(v);
					dead.push(v);
					near.push(v);
					live[v]--;
					if (now - when[v] > KEPT)
						when[v] = now++;
				}
			}
			var best = -1, most = -1;
			for (v in near)
				if (live[v] > 0) {
					var p = 0;
					if (now - when[v] + 2 * live[v] <= KEPT)
						p = now - when[v];
					if (p > most) {
						most = p;
						best = v;
					}
				}
			if (best < 0) {
				while (dead.length > 0 && best < 0) {
					final v = dead.pop();
					if (v != null && live[v] > 0)
						best = v;
				}
				while (best < 0 && next < points) {
					if (live[next] > 0)
						best = next;
					next++;
				}
			}
			fan = best;
		}
		return out;
	}

	/** Where each point goes, so that they are read in the order they are first used. */
	public static function points(index:Array<Int>, count:Int):Array<Int> {
		final place = [for (_ in 0...count) -1];
		var next = 0;
		for (v in index)
			if (place[v] < 0)
				place[v] = next++;
		for (v in 0...count)
			if (place[v] < 0)
				place[v] = next++;
		return place;
	}

	/** How many points a card that keeps the last `kept` works out for each triangle (3 at worst, near 0.6 at best). */
	public static function cost(index:Array<Int>, kept:Int = KEPT):Float {
		final last:Array<Int> = [];
		var made = 0;
		for (v in index)
			if (last.indexOf(v) < 0) {
				made++;
				last.push(v);
				if (last.length > kept)
					last.shift();
			}
		return index.length == 0 ? 0 : made / (index.length / 3);
	}
}
