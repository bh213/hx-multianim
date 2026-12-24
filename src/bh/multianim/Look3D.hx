package bh.multianim;

import bh.multianim.MultiAnimParser;

/**
	A `look`'s fog: what is far is mixed towards one colour, after the light and everything else a
	material does. What is put over the picture another way goes another way (`forPass`): pieces that add
	their light fade to nothing, for the fog's colour added would make them brighter, and ones that
	darken what is behind them fade to darkening nothing.
**/
class Fog3D extends hxsl.Shader {
	static var SRC = {
		@global var camera:{
			var position:Vec3;
		};
		var pixelColor:Vec4;
		var transformedPosition:Vec3;
		@param var color:Vec3;
		@param var from:Float;
		@param var range:Float;
		/** The colour counts as much as the pixel is solid: for what is put over the picture with its own
		 *  alpha already in its colour. */
		@const var byAlpha:Bool;
		function fragment() {
			var far = clamp(((transformedPosition - camera.position).length() - from) / range, 0., 1.);
			pixelColor.rgb = mix(pixelColor.rgb, byAlpha ? color * pixelColor.a : color, far);
		}
	};

	// this fog for each other way of putting a pixel over the picture, made when one is first drawn
	var others:Null<Array<Null<Fog3D>>> = null;

	public function new() {
		super();
		// Heaps runs the lowest last: after what a line is coloured by (-100), too
		setPriority(-1000);
	}

	/** The fog for what a pass draws, by how it is put over the picture: this one, or one at the same
	 *  distances towards black (added light) or white (what multiplies). */
	public function forPass(pass:h3d.mat.Pass):Fog3D {
		return switch [pass.blendSrc, pass.blendDst] {
			case [DstColor, OneMinusSrcAlpha]: other(0, 1, 1, 1, true);
			case [DstColor, _]: other(1, 1, 1, 1, false);
			case [One, OneMinusSrcAlpha]: other(2, color.r, color.g, color.b, true);
			case [_, One] if (pass.blendOp == Min): other(1, 1, 1, 1, false);
			case [_, One] | [_, OneMinusSrcColor]: other(3, 0, 0, 0, false);
			default: this;
		};
	}

	function other(at:Int, r:Float, g:Float, b:Float, byAlpha:Bool):Fog3D {
		var all = others;
		if (all == null) {
			all = [null, null, null, null];
			others = all;
		}
		var fog = all[at];
		if (fog == null) {
			fog = new Fog3D();
			fog.byAlpha = byAlpha;
			all[at] = fog;
		}
		fog.color.set(r, g, b);
		fog.from = from;
		fog.range = range;
		return fog;
	}
}

/**
	On a material's pass, says whether a `look`'s fog is on it. With none, what is lit has the fog and
	what is not lit has none: a sky or a sea a game draws itself, with lines of `h3d.scene.Graphics`,
	stays as it is. What a `.manim` file makes is marked by the engine (a beam, a trail, particles, an
	`unlit` material, an outline have the fog; `fog: no` takes it off); a game marks its own with
	`FogMark3D.put(mesh.material.mainPass, true)`. It does nothing to what is drawn by itself.
**/
class FogMark3D extends hxsl.Shader {
	static var SRC = {};

	public var takes = true;

	override function clone():hxsl.Shader {
		final copy = new FogMark3D();
		copy.takes = takes;
		return copy;
	}

	/** The fog on a pass (true), kept off it (false), or as it is with no mark (null). */
	public static function put(pass:h3d.mat.Pass, takes:Null<Bool>):Void {
		final had = pass.getShader(FogMark3D);
		if (takes == null) {
			if (had != null)
				pass.removeShader(had);
			return;
		}
		final mark = had != null ? had : pass.addShader(new FogMark3D());
		mark.takes = takes;
	}

	/** What a mark of the pass's own says, null with none. */
	public static function of(pass:h3d.mat.Pass):Null<Bool> {
		final mark = pass.getShader(FogMark3D);
		return mark != null ? mark.takes : null;
	}

	/** The fog on every material of an object that is not lit, as a model's file may say. */
	public static function putOnUnlit(object:h3d.scene.Object):Void {
		for (m in object.getMaterials())
			if (!m.mainPass.enableLights)
				put(m.mainPass, true);
	}

	/** What the mark among these shaders says, or `otherwise` with none. */
	public static function says(shaders:Null<hxsl.ShaderList>, otherwise:Bool):Bool {
		var at = shaders;
		while (at != null) {
			final mark = Std.downcast(at.s, FogMark3D);
			if (mark != null)
				return mark.takes;
			at = at.next;
		}
		return otherwise;
	}
}

/** Heaps' own drawing of a scene's materials, with a look's fog put on those that are not lit and are
 *  marked for it (`FogMark3D`); what is lit has it from `LookLights3D`. In a scene from the first look
 *  with fog on. */
class LookOutput3D extends h3d.pass.Output {
	override function processShaders(p:h3d.pass.PassObject, shaders:hxsl.ShaderList):hxsl.ShaderList {
		final all = super.processShaders(p, shaders);
		final lights = Std.downcast(ctx.lightSystem, LookLights3D);
		final fog = lights != null ? lights.fog : null;
		if (fog == null)
			return all;
		if (p.pass.enableLights) {
			lights.drawing = p.pass;
			return all;
		}
		return FogMark3D.says(all, false) ? ctx.allocShaderList(fog.forPass(p.pass), all) : all;
	}

	/** Puts one in a scene whose renderer draws with Heaps' own. One a game gave its renderer is left:
	 *  there what is not lit has no fog. */
	public static function into(scene:h3d.scene.Scene):Void {
		final renderer = scene.renderer;
		@:privateAccess {
			final was = renderer.defaultPass;
			if (was == null || Type.getClass(was) != h3d.pass.Output || was.name != "default")
				return;
			final made = new LookOutput3D("default");
			final at = renderer.allPasses.indexOf(was);
			if (at >= 0)
				renderer.allPasses[at] = made;
			renderer.defaultPass = made;
			was.dispose();
		}
	}
}

/** A `look`'s light from the sky and from the ground (`ambient: c, ground: c`): what faces up takes the
 *  sky's, what faces down the ground's, and a wall half of each. The ground's is the scene's ambient
 *  light; this adds the rest. */
class SkyLight3D extends hxsl.Shader {
	static var SRC = {
		// the sky's light less the ground's
		@param var over:Vec3;
		var lightColor:Vec3;
		var lightPixelColor:Vec3;
		var transformedNormal:Vec3;
		function vertex() {
			lightColor.rgb += over * (transformedNormal.z * 0.5 + 0.5);
		}
		function fragment() {
			lightPixelColor.rgb += over * (transformedNormal.normalize().z * 0.5 + 0.5);
		}
	};
}

/** What a `look`'s sky is drawn with: a colour by how high a pixel looks, and the sun where it is. */
class SkyShader3D extends hxsl.Shader {
	static var SRC = {
		@global var camera:{
			var position:Vec3;
		};
		@param var top:Vec3;
		@param var horizon:Vec3;
		@param var below:Vec3;
		@param var sunWay:Vec3;
		@param var sunColor:Vec3;
		var transformedPosition:Vec3;
		var pixelColor:Vec4;
		function fragment() {
			var d = (transformedPosition - camera.position).normalize();
			// the horizon's colour holds a little way up, then goes over to the top's: no line where they meet
			var high = clamp(d.z * 2.6, 0.0, 1.0);
			var c = mix(horizon, top, high * high * (3.0 - 2.0 * high));
			c = mix(c, below, clamp(d.z * -6.0, 0.0, 1.0));
			var s = max(d.dot(sunWay), 0.0);
			c += sunColor * (pow(s, 900.0) * 3.0 + pow(s, 24.0) * 0.22 + pow(s, 3.0) * 0.08);
			pixelColor = vec4(c, 1.0);
		}
	};
}

/** A `look`'s sky (`sky: c, horizon: c`): a ball round the camera, behind everything, not lit, with no
 *  fog on it and no shadow. A look makes it and keeps it; `Look3D.skyOf(scene)` gives it. */
class Sky3D extends h3d.scene.Mesh {
	public final shader:SkyShader3D;

	public function new(?parent:h3d.scene.Object) {
		final ball = new h3d.prim.Sphere(1, 24, 12);
		// Heaps' mesh shader reads a normal: DirectX refuses a mesh without one, where WebGL draws it
		ball.addNormals();
		super(ball, null, parent);
		name = "sky";
		shader = new SkyShader3D();
		final pass = material.mainPass;
		pass.enableLights = false;
		pass.culling = None;
		pass.depth(false, LessEqual);
		pass.addShader(shader);
		material.castShadows = false;
		material.receiveShadows = false;
	}

	override function sync(ctx:h3d.scene.RenderContext) {
		// round the camera, nearly as far as it sees; its place is worked out again here, so it is never a frame behind
		final cam = ctx.camera;
		setPosition(cam.pos.x, cam.pos.y, cam.pos.z);
		setScale(cam.zFar * 0.9);
		calcAbsPos();
		posChanged = false;
		super.sync(ctx);
	}
}

/** Heaps' forward lights, with a look's light from the sky and its fog put on everything they light. */
class LookLights3D extends h3d.scene.fwd.LightSystem {
	public var fog:Null<Fog3D> = null;

	public var skyLight:Null<SkyLight3D> = null;

	/** The pass whose light is worked out next (`LookOutput3D` says): how it is put over the picture is
	 *  how its fog goes. Null where a game's own renderer does not say: the fog's colour then. */
	public var drawing:Null<h3d.mat.Pass> = null;

	override function computeLight(obj:h3d.scene.Object, shaders:hxsl.ShaderList):hxsl.ShaderList {
		var lit = super.computeLight(obj, shaders);
		final s = skyLight;
		if (s != null)
			lit = ctx.allocShaderList(s, lit);
		final pass = drawing;
		drawing = null;
		final f = fog;
		if (f == null || !FogMark3D.says(shaders, true))
			return lit;
		return ctx.allocShaderList(pass != null ? f.forPass(pass) : f, lit);
	}
}

/** What a scene's shadow was drawn with before a look's `shadows` line set it. */
private typedef ShadowWas3D = {size:Int, color:h3d.Vector, power:Float, bias:Float, soft:Float, on:Bool};

private typedef LookHeld3D = {
	scene:h3d.scene.Scene,
	pbr:Null<PbrLook3D>,
	sun:Null<h3d.scene.fwd.DirLight>,
	fog:Null<Fog3D>,
	sky:Null<Sky3D>,
	skyLight:Null<SkyLight3D>,
	engine:Null<h3d.Engine>,
	// only its light: no sky behind what is in the scene and no fog over it (one thing shown alone)
	lightOnly:Bool,
	mark:LookMark3D,
	// what the scene had before a line of the look set it, put back when no such line holds; null
	// while the look sets none
	ambientWas:Null<h3d.Vector>,
	shadowsWas:Null<ShadowWas3D>,
	backgroundWas:Null<Int>,
	backgroundOf:Null<h3d.Engine>
};

/** In each scene a look lights: tells the look when the scene is drawn and when it no longer is (a
 *  `view3d` out of its screen), which is when a hot reload reads the look again. */
private class LookMark3D extends h3d.scene.Object {
	final look:Look3D;

	public function new(look:Look3D) {
		super();
		this.look = look;
		name = "look";
	}

	override function onAdd() {
		super.onAdd();
		@:privateAccess look.listed();
	}

	override function onRemove() {
		super.onRemove();
		@:privateAccess look.listed();
	}

	public function lit():Bool
		return allocated;
}

/**
	`#name look(params) { … }` built: what a 3D scene is lit with. The sun and its shadow, the light
	from everywhere else, the background and fog, each line under `@()` so a time of day is a parameter.

	```
	#dusk look(time: [day, night] = day) {
	    sun: direction(-0.6, -0.3, -0.8), color: #FFE8C0
	    shadows: 2048, color: #20283C, soft: 4
	    ambient: #7088B0, ground: #4A4438
	    sky: #3F7FD0, horizon: #C3D9EA
	    fog: #C3D9EA, from: 40, to: 160
	    @(time => night) sun: color: #405080, power: 0.6
	    @(time => night) background: #101828
	}
	```

	```haxe
	final look = builder.buildLook3D("dusk");
	look.applyTo(s3d, engine);        // the engine's background follows too
	look.setParameter("time", "night");
	```

	A later line that holds sets over an earlier one, argument by argument; `sun: none`, `shadows: none`,
	`sky: none` and `fog: none` take one away. `sky` is a sky that goes from one colour overhead to
	another at the horizon (the fog's, when it says none), with the sun in it; `ambient` with `ground`
	lights what faces up and what faces down differently; `soft` blurs the shadow's edge. A scene with
	no line of a kind that holds keeps what it had: when a line stops holding, and when the look is
	taken off, what the scene had before the look set it is put back. A PBR scene uses depth fog after lighting.
	In classic forward rendering fog is on what the lights are on and on what a `.manim` file draws with no
	light (particles, beams, trails, an `unlit` material), each but for its `fog: no`; what a game draws
	with no light itself (a sky, a sea, `h3d.scene.Graphics`) stays as it is until `FogMark3D` marks it.
**/
@:access(bh.multianim.MultiAnimBuilder)
class Look3D extends Block3D {
	/** Where the sun's light goes, or null with no sun. */
	public var sunDirection(default, null):Null<h3d.Vector> = null;

	/** The sun's colour (0xRRGGBB) and strength. */
	public var sunColor(default, null):Int = 0xFFFFFF;

	public var sunPower(default, null):Float = 1.0;

	/** The light from everywhere else (0xRRGGBB), or null when the block has no `ambient` line. With
	 *  `ambientGround` it is the light from above. */
	public var ambient(default, null):Null<Int> = null;

	/** The light from below (`ambient: c, ground: c`), or null when all sides take `ambient`. */
	public var ambientGround(default, null):Null<Int> = null;

	/** The sky: its colour overhead, at the horizon and under it, and how strong the sun shows in it.
	 *  Null with none. */
	public var sky(default, null):Null<{top:Int, horizon:Int, below:Int, glow:Float}> = null;

	/** What is behind everything (0xRRGGBB), or null when the block has no `background` line. */
	public var background(default, null):Null<Int> = null;

	/** The fog: its colour, and how far it starts and is whole. Null with none. */
	public var fog(default, null):Null<{color:Int, from:Float, to:Float}> = null;

	/** The shadow: `off` for `shadows: none`. Null when the block has no `shadows` line. */
	public var shadows(default, null):Null<{off:Bool, size:Int, color:Int, power:Float, bias:Float, soft:Null<Float>}> = null;

	/** Optional HDR panorama for PBR indirect light. Takes precedence over ambient. */
	public var environment(default, null):Null<{file:String, power:Float}>;

	/** Heaps tone mapping exposure and intensity of the bloom added before tone mapping. */
	public var exposure(default, null):Null<Float>;
	public var bloom(default, null):Null<Float>;

	final scenes:Array<LookHeld3D> = [];

	function new(builder:MultiAnimBuilder, name:String, node:Node, def:Block3DDef, ?parameters:Map<String, Dynamic>) {
		super(builder, "look", name, node, def, parameters);
		apply();
	}

	/** Lights a scene with this look, and goes on doing so as its parameters are set. With `engine`, the
	 *  engine's own background colour follows the look's (a scene that fills the window). `lightOnly`:
	 *  its sun, its other light and its shadow, with no sky and no fog, for one thing shown with nothing
	 *  round it (`bh.ui.ModelView3D`). */
	public function applyTo(scene:h3d.scene.Scene, ?engine:h3d.Engine, lightOnly:Bool = false):Void {
		for (held in scenes) {
			if (held.scene == scene) {
				if (engine != null)
					held.engine = engine;
				held.lightOnly = lightOnly;
				put(held);
				listed();
				return;
			}
		}
		// refused before anything of the look is in the scene or the scene among the look's: one taken
		// and then refused would be lit again at every `setParameter`, and refuse that for every scene
		final pbr = Std.downcast(scene.renderer, h3d.scene.pbr.Renderer);
		if (pbr == null)
			forwardLights(scene);
		else if (!Std.isOfType(scene.lightSystem, h3d.scene.pbr.LightSystem))
			throw builder.builderErrorAt(node, 'look #' + blockName + ': the PBR renderer needs PBR lights');
		final held:LookHeld3D = {
			scene: scene,
			pbr: pbr == null ? null : new PbrLook3D(pbr),
			sun: null,
			fog: null,
			sky: null,
			skyLight: null,
			engine: engine,
			lightOnly: lightOnly,
			mark: new LookMark3D(this),
			ambientWas: null,
			shadowsWas: null,
			backgroundWas: null,
			backgroundOf: null
		};
		scenes.push(held);
		scene.addChild(held.mark);
		listed();
		try {
			put(held);
		} catch (e:Dynamic) {
			removeFrom(scene);
			throw e;
		}
	}

	/** Takes this look off a scene: its sun, sky and fog go, and the scene's other light, its shadow and
	 *  the engine's background are as they were before the look set them. */
	public function removeFrom(scene:h3d.scene.Scene):Void {
		for (held in scenes.copy()) {
			if (held.scene != scene)
				continue;
			if (held.pbr != null)
				held.pbr.remove();
			final sun = held.sun;
			if (sun != null)
				sun.remove();
			final dome = held.sky;
			if (dome != null)
				dome.remove();
			final lights = Std.downcast(scene.lightSystem, LookLights3D);
			if (lights != null && lights.fog == held.fog)
				lights.fog = null;
			if (lights != null && lights.skyLight == held.skyLight)
				lights.skyLight = null;
			if (lights != null)
				ambientBack(held, lights);
			shadowsBack(held);
			backgroundBack(held);
			scenes.remove(held);
			held.mark.remove();
		}
		listed();
	}

	/** Listed for a hot reload while a scene it lights is drawn, as a thing is while it is in one: a
	 *  scene that leaves (a `view3d` out of its screen, disposed) does not keep its look. */
	function listed():Void {
		for (held in scenes)
			if (held.mark.lit()) {
				Live3D.add(this);
				return;
			}
		Live3D.remove(this);
	}

	static function ambientBack(held:LookHeld3D, lights:LookLights3D):Void {
		final was = held.ambientWas;
		if (was != null) {
			lights.ambientLight.load(was);
			held.ambientWas = null;
		}
	}

	static function shadowsBack(held:LookHeld3D):Void {
		final was = held.shadowsWas;
		if (was == null)
			return;
		held.shadowsWas = null;
		final pass = held.scene.renderer.getPass(h3d.pass.DefaultShadowMap);
		if (pass == null)
			return;
		pass.enabled = was.on;
		pass.size = was.size;
		pass.color.load(was.color);
		pass.power = was.power;
		pass.bias = was.bias;
		pass.blur.radius = was.soft;
	}

	static function backgroundBack(held:LookHeld3D):Void {
		final was = held.backgroundWas;
		final of = held.backgroundOf;
		if (was != null && of != null)
			of.backgroundColor = was;
		held.backgroundWas = null;
		held.backgroundOf = null;
	}

	/** The directional light owned by this look in a PBR scene. */
	public function pbrSunOf(scene:h3d.scene.Scene):Null<h3d.scene.pbr.DirLight> {
		for (held in scenes)
			if (held.scene == scene && held.pbr != null)
				return held.pbr.sun;
		return null;
	}

	/** The directional light owned by this look in a classic forward scene. */
	public function sunOf(scene:h3d.scene.Scene):Null<h3d.scene.fwd.DirLight> {
		for (held in scenes)
			if (held.scene == scene)
				return held.sun;
		return null;
	}

	/** The sky this look made in a scene, or null. */
	public function skyOf(scene:h3d.scene.Scene):Null<Sky3D> {
		for (held in scenes)
			if (held.scene == scene)
				return held.sky;
		return null;
	}

	override function read(lines:Array<Statement3D>):Void {
		// each kind's arguments as the lines that hold leave them, a later one over an earlier
		final said = new Map<String, Map<String, Array<ReferenceableValue>>>();
		final saidAt = new Map<String, Int>();
		for (line in lines) {
			switch line.kind {
				case S3Setting(key, args, off):
					saidAt.set(key, line.line);
					if (off) {
						said.remove(key);
						if (key == "shadows")
							said.set("shadows", ["none" => []]);
						continue;
					}
					var into = said.get(key);
					if (into == null || into.exists("none")) {
						into = new Map();
						said.set(key, into);
					}
					for (name => values in args)
						into.set(name, values);
				default:
			}
		}
		inline function at(key:String):Int {
			final l = saidAt.get(key);
			return l != null ? l : def.line;
		}
		inline function color(of:Map<String, Array<ReferenceableValue>>, fallback:Int):Int {
			final v = of.get("color");
			return v != null ? builder.resolveAsColorInteger(v[0]) & 0xFFFFFF : fallback;
		}
		inline function num(of:Map<String, Array<ReferenceableValue>>, name:String, fallback:Float):Float {
			final v = of.get(name);
			return v != null ? number(v[0]) : fallback;
		}

		final sun = said.get("sun");
		if (sun != null) {
			final d = sun.get("direction");
			final dir = d != null ? new h3d.Vector(number(d[0]), number(d[1]), number(d[2])) : new h3d.Vector(-0.5, -0.3, -0.8);
			if (dir.lengthSq() < 1e-9)
				throw fail(at("sun"), 'sun: direction(0, 0, 0) is no direction');
			sunDirection = dir;
			sunColor = color(sun, 0xFFFFFF);
			sunPower = num(sun, "power", 1.0);
			if (sunPower < 0)
				throw fail(at("sun"), 'sun: power ' + sunPower + ' is under 0');
		} else {
			sunDirection = null;
		}

		final shade = said.get("shadows");
		if (shade == null) {
			shadows = null;
		} else if (shade.exists("none")) {
			shadows = {off: true, size: 64, color: 0xFFFFFF, power: 30, bias: 0.01, soft: null};
		} else {
			final size = Std.int(num(shade, "size", 1024));
			if (size < 16 || size > 8192)
				throw fail(at("shadows"), 'shadows: ' + size + ' is not a size for what the shadow is drawn into (16 to 8192, 1024 or 2048 for most)');
			final soft:Null<Float> = shade.exists("soft") ? num(shade, "soft", 0) : null;
			if (soft != null && (soft < 0 || soft > 32))
				throw fail(at("shadows"), 'shadows: soft ' + soft + ' is not how far a shadow\'s edge is blurred (0 for a hard edge, to 32)');
			shadows = {off: false, size: size, color: color(shade, 0x000000), power: num(shade, "power", 30), bias: num(shade, "bias", 0.01), soft: soft};
		}

		final env = said.get("environment");
		if (env != null) {
			final file = env.get("file");
			final path = file != null ? builder.resolveAsString(file[0]) : "";
			if (StringTools.trim(path) == "")
				throw fail(at("environment"), "environment needs a panorama file");
			final power = num(env, "power", 1.);
			if (power < 0)
				throw fail(at("environment"), "environment power must be at least zero");
			environment = {file: path, power: power};
		} else {
			environment = null;
		}
		final exp = said.get("exposure"), glow = said.get("bloom");
		exposure = exp == null ? null : num(exp, "value", 0);
		bloom = glow == null ? null : num(glow, "amount", 0);
		if (bloom != null && bloom < 0)
			throw fail(at("bloom"), "bloom must be at least zero");

		final amb = said.get("ambient");
		ambient = amb != null ? color(amb, 0x808080) : null;
		final under = amb != null ? amb.get("ground") : null;
		ambientGround = under != null ? builder.resolveAsColorInteger(under[0]) & 0xFFFFFF : null;
		final back = said.get("background");
		background = back != null ? color(back, 0x000000) : null;

		final mist = said.get("fog");
		if (mist != null) {
			final from = num(mist, "from", 0);
			final to = num(mist, "to", from + 100);
			if (!(to > from) || from < 0)
				throw fail(at("fog"), 'fog: from ' + from + ' to ' + to + ' is no distance (from 0 or more, to farther)');
			fog = {color: color(mist, 0xFFFFFF), from: from, to: to};
		} else {
			fog = null;
		}

		final dome = said.get("sky");
		if (dome != null) {
			final top = color(dome, 0x3F7FD0);
			// with no horizon said, the fog's colour (what is far fades into the sky), else the background's, else the top's made paler
			final mistNow = fog;
			final far = dome.get("horizon");
			final horizon = far != null ? builder.resolveAsColorInteger(far[0]) & 0xFFFFFF : mistNow != null ? mistNow.color : back != null ? color(back, 0) : paler(top);
			final low = dome.get("below");
			final glow = num(dome, "glow", 1.0);
			if (glow < 0)
				throw fail(at("sky"), 'sky: glow ' + glow + ' is under 0');
			sky = {top: top, horizon: horizon, below: low != null ? builder.resolveAsColorInteger(low[0]) & 0xFFFFFF : horizon, glow: glow};
		} else {
			sky = null;
		}

		for (held in scenes)
			put(held);
	}

	/** A colour two thirds of the way to white. */
	static function paler(c:Int):Int {
		inline function part(shift:Int):Int
			return Std.int(((c >> shift) & 0xFF) + (255 - ((c >> shift) & 0xFF)) * 0.66);
		return (part(16) << 16) | (part(8) << 8) | part(0);
	}

	/** The scene's lights, when they are the ones a look sets (Heaps' forward lights, a look's own
	 *  among them); refused when the scene is lit another way. */
	function forwardLights(scene:h3d.scene.Scene):h3d.scene.fwd.LightSystem {
		final plain = Std.downcast(scene.lightSystem, h3d.scene.fwd.LightSystem);
		if (plain == null)
			throw builder.builderErrorAt(node, 'look #' + blockName + ': the scene is not lit by Heaps\' forward lights, which a look is for');
		return plain;
	}

	function put(held:LookHeld3D):Void {
		final scene = held.scene;
		// a scene that was emptied (`removeChildren`, a level cleared) has what the look keeps in it again
		if (held.mark.parent != scene)
			scene.addChild(held.mark);
		if (held.pbr != null)
			held.pbr.apply(this, scene, builder.resourceLoader, held.lightOnly, held.engine != null);
		else
			putForward(held);

		final dir = sunDirection;
		final dome = held.lightOnly ? null : sky;
		var ball = held.sky;
		if (dome != null) {
			if (ball == null) {
				ball = new Sky3D(scene);
				if (held.pbr != null) {
					// Use hardware depth without overwriting the scene depth sampled by fog.
					final pass = ball.material.mainPass;
					pass.setPassName("forwardAlpha");
					pass.layer = -100;
					final gamma = new h3d.shader.pbr.GammaCorrect();
					gamma.setPriority(-2);
					pass.addShader(gamma);
				}
				held.sky = ball;
			} else if (ball.parent != scene) {
				scene.addChild(ball);
			}
			ball.shader.top.load(Block3D.vector(dome.top));
			ball.shader.horizon.load(Block3D.vector(dome.horizon));
			ball.shader.below.load(Block3D.vector(dome.below));
			if (dir != null) {
				final to = dir.clone();
				to.normalize();
				ball.shader.sunWay.set(-to.x, -to.y, -to.z);
				ball.shader.sunColor.load(Block3D.vector(sunColor, dome.glow));
			} else {
				ball.shader.sunWay.set(0, 0, 1);
				ball.shader.sunColor.set(0, 0, 0);
			}
		} else if (ball != null) {
			ball.remove();
			held.sky = null;
		}

		final engine = held.engine;
		final back = background;
		if (engine != null && back != null) {
			if (held.backgroundOf != engine) {
				backgroundBack(held);
				held.backgroundWas = engine.backgroundColor;
				held.backgroundOf = engine;
			}
			engine.backgroundColor = 0xFF000000 | back;
		} else {
			backgroundBack(held);
		}
	}

	function putForward(held:LookHeld3D):Void {
		final scene = held.scene;
		final dir = sunDirection;
		var sun = held.sun;
		if (dir != null) {
			if (sun == null) {
				sun = new h3d.scene.fwd.DirLight(null, scene);
				sun.name = "sun";
				held.sun = sun;
			} else if (sun.parent != scene) {
				scene.addChild(sun);
			}
			sun.setDirection(dir);
			sun.color.load(Block3D.vector(sunColor, sunPower));
		} else if (sun != null) {
			sun.remove();
			held.sun = null;
		}

		var lights = Std.downcast(scene.lightSystem, LookLights3D);
		if (lights == null) {
			final plain = forwardLights(scene);
			lights = new LookLights3D();
			lights.ambientLight.load(plain.ambientLight);
			lights.maxLightsPerObject = plain.maxLightsPerObject;
			lights.perPixelLighting = plain.perPixelLighting;
			lights.additiveLighting = plain.additiveLighting;
			scene.lightSystem = lights;
		}
		final amb = ambient, under = ambientGround;
		if (amb != null && under != null) {
			// what faces down takes the ground's light: that is the scene's ambient, and the shader adds the rest by how far up a face looks
			var more = held.skyLight;
			if (more == null) {
				more = new SkyLight3D();
				held.skyLight = more;
			}
			final up = Block3D.vector(amb), down = Block3D.vector(under);
			if (held.ambientWas == null)
				held.ambientWas = lights.ambientLight.clone();
			lights.ambientLight.load(down);
			more.over.set(up.x - down.x, up.y - down.y, up.z - down.z);
			lights.skyLight = more;
		} else {
			if (amb != null) {
				if (held.ambientWas == null)
					held.ambientWas = lights.ambientLight.clone();
				lights.ambientLight.load(Block3D.vector(amb));
			} else {
				ambientBack(held, lights);
			}
			if (held.skyLight != null) {
				if (lights.skyLight == held.skyLight)
					lights.skyLight = null;
				held.skyLight = null;
			}
		}

		final mist = held.lightOnly ? null : fog;
		if (mist != null) {
			var shader = held.fog;
			if (shader == null) {
				shader = new Fog3D();
				held.fog = shader;
			}
			shader.color = Block3D.vector(mist.color);
			shader.from = mist.from;
			shader.range = mist.to - mist.from;
			lights.fog = shader;
			LookOutput3D.into(scene);
		} else if (held.fog != null) {
			if (lights.fog == held.fog)
				lights.fog = null;
			held.fog = null;
		}

		final shade = shadows;
		if (shade != null) {
			final pass = scene.renderer.getPass(h3d.pass.DefaultShadowMap);
			if (pass != null) {
				var was = held.shadowsWas;
				if (was == null) {
					was = {size: pass.size, color: pass.color.clone(), power: pass.power, bias: pass.bias, soft: pass.blur.radius, on: pass.enabled};
					held.shadowsWas = was;
				}
				// `shadows: none`: the pass draws nothing (and its colour, white, darkens nothing)
				pass.enabled = !shade.off;
				pass.size = shade.size;
				pass.color.load(Block3D.vector(shade.color));
				pass.power = shade.power;
				pass.bias = shade.bias;
				// with no `soft` said, the edge the scene had: one said by a line that no longer holds does not stay
				final soft = shade.soft;
				pass.blur.radius = soft != null ? soft : was.soft;
			}
		} else {
			shadowsBack(held);
		}
	}
}
