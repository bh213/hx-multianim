package bh.test.examples;

import bh.base.Model3D;
import bh.multianim.CameraRig3D;
import bh.multianim.Look3D;
import bh.multianim.MultiAnimBuilder;
import bh.multianim.Particles3D;
import bh.multianim.Programmable3D;
import bh.multianim.Programmable3D.Beam3D;
import bh.multianim.Shapes3D;
import utest.Assert;

/**
 * What a 3D scene is made of beside its things: a `look`, a `camera`, a `scene` and the view that shows
 * one in a screen; shapes with no model file, materials, an outline, 2D pieces pinned over points,
 * `particles3d`, trails and beams. Models are made in code, so no model file is read.
 */
class Scene3DTest extends BuilderTestBase {
	static inline final SET = "
		#dusk look(time:[day, night]=day, mist:bool=true) {
			sun: direction(-1, 0, -1), color: #FF8040, power: 2
			shadows: 2048, color: #20283C, power: 20
			ambient: #404040
			background: #9FC4E0
			@(mist => true) fog: #9FC4E0, from: 40, to: 160
			@(time => night) sun: color: #405080
			@(time => night) background: #101828
		}

		#shot camera(close:bool=false) {
			rig: orbit, target: 0, 0, 1, distance: 6, tilt: 0, turn: 0, fov: 50
			@(close => true) distance: 3
		}

		#knight programmable3d(anim:[idle, walk]=idle, team:color=#C03030) {
			model: 'knight'
			shader tint(color: $team)
		}

		#crate programmable3d(team:color=#C08040) {
			model: box(1, 2, 3), color: $team
			interactive(mesh, 'crate')
		}

		#menu scene(hero:[knight, crate]=knight, team:color=#3060C0, barrel:bool=true) {
			look: dusk
			camera: shot
			ground: plane(40, 40): 0, 0, -0.5, color: #6E8A5C
			@(hero => knight) hero: knight(team => $team): 1, 2, 0, turn: 90
			@(hero => crate) hero: crate(team => $team): 1, 2, 0, scale: 2
			@(barrel => true) model('barrel'): 2, 1, 0, scale: 1.5
		}

		#bare scene() {
			ground: plane(4, 4): 0, 0, 0
		}

		#screen programmable(show:[menu, bare]=menu, w:int=64, fast:bool=false, see:bool=false) {
			#backdrop view3d($show, width: $w, height: 48, clear: $see): 0, 0
			@(fast => true) #quick view3d('bare', width: 8, height: 8, speed: 2): 70, 0
			#label bitmap(generated(color(4, 4, #FFFFFF))): 4, 4
		}
	";

	static function single(name:String):h3d.scene.Object {
		final cube = new h3d.prim.Cube();
		cube.addNormals();
		// a texture is drawn on it in a view: DirectX refuses a textured mesh with no uv
		cube.addUVs();
		final root = new h3d.scene.Object();
		root.name = name;
		final mesh = new h3d.scene.Mesh(cube, root);
		mesh.name = name + "Mesh";
		final blade = new h3d.scene.Mesh(cube, root);
		blade.name = "Blade";
		blade.material.name = "Steel";
		return root;
	}

	function builderOf(source:String, file:String = "test-scene3d", ?imports:Map<String, String>):MultiAnimBuilder {
		final loader = TestResourceLoader.createLoader(false);
		loader.loadModelImpl = file -> switch file {
			case "knight" | "barrel": new Model3D(file, () -> single(file), n -> null, () -> []);
			default: throw 'no model "' + file + '"';
		};
		final tileOf = loader.loadTileImpl;
		loader.loadTileImpl = file -> switch file {
			case "beam.png": h2d.Tile.fromTexture(new h3d.mat.Texture(8, 4));
			case "piece.png": h2d.Tile.fromTexture(new h3d.mat.Texture(8, 4)).sub(0, 0, 4, 4);
			default: tileOf(file);
		};
		function read(text:String, name:String):MultiAnimBuilder
			return MultiAnimBuilder.load(byte.ByteData.ofString("version: 1.0\n" + StringTools.replace(text, "'", '"')), loader, name);
		if (imports != null) {
			final files = imports;
			final own = loader.loadMultiAnimImpl;
			loader.loadMultiAnimImpl = name -> {
				final text = files.get(name);
				return text != null ? read(text, name) : own(name);
			};
		}
		return read(source, file);
	}

	static function errorOf(f:Void -> Void):String {
		try {
			f();
		} catch (e:Dynamic) {
			return Std.string(e);
		}
		return "";
	}

	static function parseError(source:String):String {
		final e = BuilderTestBase.parseExpectingError(StringTools.replace(source, "'", '"'));
		return e == null ? "" : e;
	}

	static function near(expected:Float, actual:Float, ?what:String, by:Float = 1e-4):Void {
		Assert.isTrue(Math.abs(expected - actual) <= by, (what == null ? "" : what + ": ") + "expected " + expected + ", got " + actual);
	}

	static function rgb(v:h3d.Vector):String {
		return Math.round(v.x * 255) + "," + Math.round(v.y * 255) + "," + Math.round(v.z * 255);
	}

	// ---- a look ----

	@Test
	public function testALookLightsASceneByItsParameters():Void {
		final builder = builderOf(SET);
		final look = builder.buildLook3D("dusk");
		final s3d = new h3d.scene.Scene();
		look.applyTo(s3d);

		final sun = look.sunOf(s3d);
		Assert.notNull(sun, "the sun is a light of the scene");
		Assert.isTrue(s3d == sun.parent);
		// #FF8040 at twice its strength
		Assert.equals("510,256,128", rgb(sun.color));
		final dir = sun.getAbsPos().front();
		dir.normalize();
		near(-0.7071, dir.x, "the sun's light goes where direction says");
		near(-0.7071, dir.z);

		final lights = Std.downcast(s3d.lightSystem, LookLights3D);
		Assert.notNull(lights, "the scene's lights are the look's");
		Assert.equals("64,64,64", rgb(lights.ambientLight));
		final fog = lights.fog;
		Assert.notNull(fog, "fog is on what the lights are on");
		Assert.equals("159,196,224", rgb(fog.color));
		near(40, fog.from);
		near(120, fog.range);

		final shadow = s3d.renderer.getPass(h3d.pass.DefaultShadowMap);
		Assert.equals(2048, shadow.size);
		Assert.equals("32,40,60", rgb(shadow.color));
		near(20, shadow.power);
		Assert.equals(0x9FC4E0, look.background);

		look.setParameter("time", "night");
		Assert.equals("128,160,256", rgb(sun.color), "a later line sets over an earlier one, argument by argument: the power stays");
		Assert.equals(0x101828, look.background);
		Assert.equals(sun, look.sunOf(s3d), "the same light");

		look.setParameter("mist", false);
		Assert.isNull(lights.fog, "a fog line that no longer holds takes the fog away");
		Assert.isNull(look.fog);
		look.setParameter("mist", true);
		Assert.notNull(lights.fog);

		look.removeFrom(s3d);
		Assert.isNull(sun.parent, "taken off the scene, its sun goes");
		Assert.isNull(lights.fog);
	}

	@Test
	public function testALookWithNoneTakesAway():Void {
		final builder = builderOf("
			#plain look(dark:bool=false) {
				sun: direction(0, 0, -1)
				shadows: 512
				fog: #FFFFFF, from: 1, to: 2
				@(dark => true) sun: none
				@(dark => true) shadows: none
				@(dark => true) fog: none
			}
			#bare look() { ambient: #FFFFFF }
		");
		final look = builder.buildLook3D("plain");
		final s3d = new h3d.scene.Scene();
		look.applyTo(s3d);
		Assert.notNull(look.sunOf(s3d));
		final shadow = s3d.renderer.getPass(h3d.pass.DefaultShadowMap);
		Assert.equals(512, shadow.size);
		look.setParameter("dark", true);
		Assert.isNull(look.sunOf(s3d), "sun: none");
		Assert.isNull(look.sunDirection);
		Assert.equals("255,255,255", rgb(shadow.color), "shadows: none darkens nothing");
		Assert.isFalse(shadow.enabled, "and the shadow's pass draws nothing");
		// drawn with the pass off: nothing is refused
		Shapes3D.make("box", [1, 1, 1], 0xFFFFFF, s3d);
		final engine = h3d.Engine.getCurrent();
		final into = new h3d.mat.Texture(16, 16, [Target]);
		into.depthBuffer = new h3d.mat.Texture(16, 16, Depth24Stencil8);
		s3d.camera.pos.set(0, -4, 0);
		s3d.camera.target.set(0, 0, 0);
		Assert.equals("", errorOf(() -> {
			engine.pushTarget(into);
			engine.clear(0xFF000000, 1);
			s3d.render(engine);
			engine.popTarget();
		}));
		Assert.isTrue((into.capturePixels().getPixel(8, 8) & 0xFF) > 40, "the box is drawn, lit by the light from everywhere");
		into.depthBuffer.dispose();
		into.dispose();
		look.setParameter("dark", false);
		Assert.isTrue(shadow.enabled, "the shadow is drawn again with its line");
		look.setParameter("dark", true);
		look.removeFrom(s3d);
		Assert.isTrue(shadow.enabled, "and when the look is taken off");
		look.applyTo(s3d);
		Assert.isNull(Std.downcast(s3d.lightSystem, LookLights3D).fog, "fog: none");

		// a look with no line of a kind leaves the scene what Heaps gave it
		final other = new h3d.scene.Scene();
		final bare = builder.buildLook3D("bare");
		bare.applyTo(other);
		Assert.isNull(bare.sunOf(other));
		Assert.isNull(bare.background);
		Assert.equals(1024, other.renderer.getPass(h3d.pass.DefaultShadowMap).size);
		Assert.equals("255,255,255", rgb(Std.downcast(other.lightSystem, LookLights3D).ambientLight));
	}

	@Test
	public function testALookPutsBackWhatALineThatNoLongerHoldsSet():Void {
		final builder = builderOf("
			#sky look(time:[day, night]=day) {
				sun: direction(0, 0, -1)
				@(time => night) ambient: #101020
				@(time => night) shadows: 512, color: #0000FF, power: 10, bias: 0.05, soft: 3
				@(time => night) background: #101828
			}
			#soft look(blurred:bool=true) {
				shadows: 256
				@(blurred => true) shadows: soft: 7
			}
			#two look(split:bool=true) {
				ambient: #808080
				@(split => true) ambient: #808080, ground: #404040
			}
		");
		final engine = h3d.Engine.getCurrent();
		final engineWas = engine.backgroundColor;
		engine.backgroundColor = 0xFF336699;
		final s3d = new h3d.scene.Scene();
		final shadow = s3d.renderer.getPass(h3d.pass.DefaultShadowMap);
		// what Heaps gives a scene, and a game's own setting among it
		shadow.power = 25;
		final ambientWas = rgb(cast(s3d.lightSystem, h3d.scene.fwd.LightSystem).ambientLight);
		final softWas = shadow.blur.radius;
		final biasWas = shadow.bias;
		final look = builder.buildLook3D("sky");
		look.applyTo(s3d, engine);
		final lights = Std.downcast(s3d.lightSystem, LookLights3D);
		function asItWas(when:String):Void {
			Assert.equals(ambientWas, rgb(lights.ambientLight), when + ": the light from everywhere");
			Assert.equals(1024, shadow.size, when + ": the shadow's size");
			Assert.equals("0,0,0", rgb(shadow.color), when + ": the shadow's colour");
			near(25, shadow.power, when + ": the shadow's power");
			near(biasWas, shadow.bias, when + ": the shadow's bias");
			near(softWas, shadow.blur.radius, when + ": the shadow's edge");
			Assert.equals(0xFF336699, engine.backgroundColor, when + ": the engine's background");
		}
		asItWas("by day, with no line of these");

		look.setParameter("time", "night");
		Assert.equals("16,16,32", rgb(lights.ambientLight));
		Assert.equals(512, shadow.size);
		Assert.equals("0,0,255", rgb(shadow.color));
		near(10, shadow.power);
		near(0.05, shadow.bias);
		near(3, shadow.blur.radius);
		Assert.equals(0xFF101828, engine.backgroundColor);

		look.setParameter("time", "day");
		asItWas("day again, the night's lines no longer holding");

		// taken off the scene while its lines hold: as it was too
		look.setParameter("time", "night");
		Assert.equals(512, shadow.size);
		look.removeFrom(s3d);
		asItWas("the look taken off");
		Assert.isNull(look.sunOf(s3d));

		// one argument of a line: a `soft` that no longer holds does not stay
		final soft = builder.buildLook3D("soft");
		soft.applyTo(s3d);
		near(7, shadow.blur.radius);
		Assert.equals(256, shadow.size);
		soft.setParameter("blurred", false);
		near(softWas, shadow.blur.radius, "the edge the scene had");
		Assert.equals(256, shadow.size, "the line that still holds stands");
		soft.removeFrom(s3d);

		// the light from the ground goes with its line, and the one colour is everywhere again
		final two = builder.buildLook3D("two");
		two.applyTo(s3d);
		Assert.equals("64,64,64", rgb(lights.ambientLight));
		Assert.notNull(lights.skyLight);
		two.setParameter("split", false);
		Assert.equals("128,128,128", rgb(lights.ambientLight));
		Assert.isNull(lights.skyLight);
		two.removeFrom(s3d);
		asItWas("every look taken off");
		engine.backgroundColor = engineWas;
	}

	#if MULTIANIM_DEV
	// the list of what is in use is a dev build's, as the hot reload is
	@Test
	public function testALookLeavesTheLiveListWithItsScene():Void {
		final builder = builderOf(SET);
		final s2d = new h2d.Scene();
		@:privateAccess s2d.onAdd();
		final view = new bh.ui.View3D(64, 48, s2d);
		final scene = builder.buildScene3D("menu");
		view.show(scene);
		final look = scene.look;
		Assert.notNull(look.sunOf(view.s3d), "it lights the view's scene from the start");
		s2d.syncOnly(0.016);
		Assert.isTrue(bh.multianim.Live3D.isListed(scene) && bh.multianim.Live3D.isListed(look), "listed while its scene is drawn");
		view.remove();
		Assert.isFalse(bh.multianim.Live3D.isListed(scene));
		Assert.isFalse(bh.multianim.Live3D.isListed(look), "its view out of the screen: the look is not kept");
		s2d.addChild(view);
		s2d.syncOnly(0.016);
		Assert.isTrue(bh.multianim.Live3D.isListed(look), "drawn again, it is back");
		view.dispose();
		Assert.isFalse(bh.multianim.Live3D.isListed(look), "and gone with a view that is disposed");

		// a look the game put on a view's scene itself
		final own = new bh.ui.View3D(8, 8, s2d);
		final dusk = builder.buildLook3D("dusk");
		dusk.applyTo(own.s3d);
		s2d.syncOnly(0.016);
		Assert.isTrue(bh.multianim.Live3D.isListed(dusk));
		own.dispose();
		Assert.isFalse(bh.multianim.Live3D.isListed(dusk));
		@:privateAccess s2d.onRemove();

		// a scene emptied (a level cleared): applied again, the look's sun is back and it is listed again
		final s3d = drawnScene();
		final again = builder.buildLook3D("dusk");
		again.applyTo(s3d);
		final sun = again.sunOf(s3d);
		s3d.removeChildren();
		Assert.isNull(sun.parent);
		Assert.isFalse(bh.multianim.Live3D.isListed(again));
		again.applyTo(s3d);
		Assert.isTrue(sun == again.sunOf(s3d) && s3d == sun.parent, "its sun is in the scene again");
		Assert.isTrue(bh.multianim.Live3D.isListed(again));
		again.removeFrom(s3d);
	}
	#end

	@Test
	public function testAViewUnderSomethingHiddenIsNotDrawn():Void {
		final builder = builderOf(SET);
		final s2d = new h2d.Scene();
		final group = new h2d.Object(s2d);
		final inner = new h2d.Object(group);
		final view = new CountedView3D(16, 16, inner);
		view.show(builder.buildScene3D("bare"));
		group.visible = false;
		for (i in 0...3)
			s2d.syncOnly(0.016);
		Assert.equals(0, view.drawn, "what it is under is hidden: its scene is not drawn");
		Assert.isNull(view.tile);
		group.visible = true;
		s2d.syncOnly(0.016);
		Assert.equals(1, view.drawn, "shown again, it is drawn");
		view.visible = false;
		s2d.syncOnly(0.016);
		Assert.equals(1, view.drawn, "nor when the view itself is hidden");
		view.visible = true;
		inner.visible = false;
		s2d.syncOnly(0.016);
		Assert.equals(1, view.drawn);
		view.dispose();
	}

	@Test
	public function testALookHasASkyTwoLightsAndASoftShadow():Void {
		final builder = builderOf("
			#day look(sunny:bool=true, clear:bool=true) {
				sun: direction(0, 0, -1), color: #FF8040
				shadows: 512, soft: 2
				ambient: #808080, ground: #404040
				fog: #C0D0E0, from: 1, to: 2
				@(clear => true) sky: #2040C0, glow: 2
				@(sunny => false) sun: none
			}
			#set look() {
				background: #102030
				ambient: #303030
				sky: #000000, horizon: #FFFFFF, below: #804020
			}
			#backed look() {
				background: #102030
				sky: #000000
			}
			#pale look() { sky: #000000 }
			#dusk0 look() { ambient: #111111 }
		");
		final look = builder.buildLook3D("day");
		final s3d = new h3d.scene.Scene();
		look.applyTo(s3d);
		final sky = look.skyOf(s3d);
		Assert.notNull(sky, "the sky is a thing of the scene");
		Assert.isTrue(s3d == sky.parent);
		Assert.equals("32,64,192", rgb(sky.shader.top));
		Assert.equals("192,208,224", rgb(sky.shader.horizon), "with no horizon said, the fog's colour");
		Assert.equals("192,208,224", rgb(sky.shader.below), "with no below said, the horizon's");
		Assert.equals("510,256,128", rgb(sky.shader.sunColor), "the sun's colour, glow times as strong");
		near(1, sky.shader.sunWay.z, "the sun is where its light comes from");
		Assert.isFalse(sky.material.mainPass.enableLights, "the sky is not lit, and is not marked for the fog");
		Assert.isFalse(sky.material.castShadows);

		final lights = Std.downcast(s3d.lightSystem, LookLights3D);
		Assert.equals("64,64,64", rgb(lights.ambientLight), "what faces down takes the ground's light");
		Assert.notNull(lights.skyLight);
		Assert.equals("64,64,64", rgb(lights.skyLight.over), "and what faces up that much more");
		Assert.equals(0x808080, look.ambient);
		Assert.equals(0x404040, look.ambientGround);
		near(2, s3d.renderer.getPass(h3d.pass.DefaultShadowMap).blur.radius, "soft is how far the shadow's edge is blurred");

		look.setParameter("sunny", false);
		Assert.equals("0,0,0", rgb(sky.shader.sunColor), "with no sun there is none in the sky");
		look.setParameter("clear", false);
		Assert.isNull(look.skyOf(s3d), "a sky line that no longer holds takes the sky away");
		Assert.isNull(sky.parent);
		look.setParameter("clear", true);
		Assert.notNull(look.skyOf(s3d));
		final again = look.skyOf(s3d);
		look.removeFrom(s3d);
		Assert.isNull(again.parent, "taken off the scene, its sky goes");
		Assert.isNull(lights.skyLight);

		// every colour said; one ambient colour is one light
		final other = new h3d.scene.Scene();
		final set = builder.buildLook3D("set");
		set.applyTo(other);
		Assert.equals("255,255,255", rgb(set.skyOf(other).shader.horizon));
		Assert.equals("128,64,32", rgb(set.skyOf(other).shader.below));
		Assert.isNull(Std.downcast(other.lightSystem, LookLights3D).skyLight);
		Assert.isNull(set.ambientGround);
		// drawn, not only made: DirectX refuses a mesh that lacks an input its shader reads (the sky's ball
		// had no normal), where WebGL draws it. Looking straight down, the colour below the horizon fills the picture.
		final engine = h3d.Engine.getCurrent();
		final into = new h3d.mat.Texture(16, 16, [Target]);
		into.depthBuffer = new h3d.mat.Texture(16, 16, Depth24Stencil8);
		other.camera.pos.set(0, 0, 10);
		other.camera.target.set(0, 0, 0);
		other.camera.up.set(0, 1, 0);
		engine.pushTarget(into);
		engine.clear(0xFF00FF00, 1);
		other.render(engine);
		engine.popTarget();
		final seen = into.capturePixels().getPixel(8, 8);
		Assert.isTrue(((seen >> 16) & 255) > 90 && ((seen >> 8) & 255) < 110 && (seen & 255) < 80, "the sky below the horizon is drawn: " + StringTools.hex(seen, 8));
		into.depthBuffer.dispose();
		into.dispose();
		// with no fog, the horizon is the background's colour, and with neither the top's made paler
		Assert.equals(0x102030, builder.buildLook3D("backed").sky.horizon);
		Assert.equals(0xA8A8A8, builder.buildLook3D("pale").sky.horizon);
		Assert.isNull(builder.buildLook3D("dusk0").sky);
	}

	@Test
	public function testWhatALookRefuses():Void {
		Assert.stringContains("sky: expected", parseError("#a look() { sky: #fff, sun: #fff }"));
		Assert.stringContains("is under 0", errorOf(() -> builderOf("#a look() { sky: #fff, glow: -1 }").buildLook3D("a")));
		Assert.stringContains("is not how far", errorOf(() -> builderOf("#a look() { shadows: 512, soft: 99 }").buildLook3D("a")));
		Assert.stringContains("unknown line \"moon\" in a look", parseError("#a look() { moon: #fff }"));
		Assert.stringContains("requires a #name", parseError("look() { ambient: #fff }"));
		Assert.stringContains("given twice", parseError("#a look() { fog: #fff, from: 1, from: 2 }"));
		Assert.stringContains("expected color, from, to, or none", parseError("#a look() { fog: #fff, near: 2 }"));
		Assert.stringContains("is no direction", errorOf(() -> builderOf("#a look() { sun: direction(0, 0, 0) }").buildLook3D("a")));
		Assert.stringContains("is no distance", errorOf(() -> builderOf("#a look() { fog: #fff, from: 10, to: 5 }").buildLook3D("a")));
		Assert.stringContains("is not a size", errorOf(() -> builderOf("#a look() { shadows: 4 }").buildLook3D("a")));
		Assert.stringContains("bloom must be at least zero", errorOf(() -> builderOf("#a look() { bloom: -1 }").buildLook3D("a")));
		Assert.stringContains("environment power must be at least zero",
			errorOf(() -> builderOf("#a look() { environment: 'sky.hdr', power: -1 }").buildLook3D("a")));
		Assert.stringContains("needs a panorama file", errorOf(() -> builderOf("#a look() { environment: '' }").buildLook3D("a")));
		Assert.stringContains("is not a look", errorOf(() -> builderOf(SET).buildLook3D("shot")));
		Assert.stringContains("not found", errorOf(() -> builderOf(SET).buildLook3D("nope")));
		// a refused value is not kept
		final look = builderOf("#a look(far:float=10) { fog: #fff, from: 5, to: $far }").buildLook3D("a");
		Assert.stringContains("is no distance", errorOf(() -> look.setParameter("far", 1)));
		near(10, look.fog.to, "the look is what it was");
		// a 2D build refuses it
		Assert.stringContains("buildLook3D", errorOf(() -> builderOf(SET).buildWithParameters("dusk", new Map())));
	}

	// ---- a camera ----

	@Test
	public function testAnOrbitGoesRoundItsTarget():Void {
		final builder = builderOf(SET);
		final rig = builder.buildCamera3D("shot");
		final cam = new h3d.Camera();
		rig.update(0.016, cam);
		near(6, cam.pos.x, "at its distance, along x with no turn");
		near(0, cam.pos.y);
		near(1, cam.pos.z, "level with the target with no tilt");
		near(1, cam.target.z);
		near(50, cam.fovY);

		rig.setParameter("close", true);
		rig.update(0.016, cam);
		near(3, cam.pos.x, "a parameter narrows a number");

		rig.turnBy(90);
		rig.update(0.016, cam);
		near(0, cam.pos.x, "a player's drag turns it");
		near(3, cam.pos.y);
		rig.tiltBy(30);
		rig.zoomBy(2);
		rig.update(0.016, cam);
		near(1 + 6 * 0.5, cam.pos.z, "tilted up and twice as far");
		rig.setParameter("close", false);
		rig.update(0.016, cam);
		near(1 + 12 * 0.5, cam.pos.z, "the drag is kept when the block is read again");
		rig.reset();
		rig.update(0.016, cam);
		near(6, cam.pos.x);

		// it follows a thing
		final thing = new h3d.scene.Object();
		thing.setPosition(10, 0, 0);
		rig.follow(thing);
		rig.update(0.016, cam);
		near(16, cam.pos.x, "round what it follows");
		near(10, cam.target.x);
	}

	@Test
	public function testASettingsOldNameSaysItsNewOne():Void {
		final thing = "#a programmable3d() { model: box(1, 1, 1)  point a: 0, 0, 0  point b: 1, 0, 0  ";
		Assert.stringContains("beam: width: is now pixelWidth:", parseError(thing + "beam a: b, width: 3 }"));
		Assert.stringContains("beam: near: is now fullSizeAt:", parseError(thing + "beam a: b, pixelWidth: 3, near: 5 }"));
		Assert.stringContains("pin: near: is now fullSizeAt:", parseError(thing + "pin a: tag(), near: 5 }"));
		Assert.stringContains("camera: unit: is now pathScale:", parseError("#a camera() { along: walk, unit: 2 }"));
		// the names that stay: a trail's width is in the world's units, a camera's near and far are what it draws between
		Assert.equals("", parseError(thing + "trail a: duration: 0.4, width: 0.3 }"));
		Assert.equals("", parseError("#a camera() { near: 0.5, far: 80 }"));
		// and a list of what a line takes names them as they are written
		Assert.stringContains("fullSizeAt", parseError(thing + "beam a: b, zzz: 3 }"));
		Assert.stringContains("pixelWidth", parseError(thing + "beam a: b, zzz: 3 }"));
	}

	@Test
	public function testTheOtherRigs():Void {
		final builder = builderOf("
			#still camera() { rig: fixed, position: 1, 2, 3, target: 4, 5, 6, near: 0.5, far: 80 }
			#chase camera() { rig: follow, distance: 4, tilt: 0, height: 1, ease: 0.5 }
			#eye camera(aim:bool=false) {
				rig: eye, height: 1.6, fov: 70
				@(aim => true) fov: 40
			}
			#turning camera() { rig: orbit, distance: 2, tilt: 0, spin: 90 }
			#flat camera() { rig: orbit, distance: 5, ortho: 10 }
		");
		final cam = new h3d.Camera();
		final still = builder.buildCamera3D("still");
		still.update(0.1, cam);
		Assert.equals("1,2,3 4,5,6", cam.pos.x + "," + cam.pos.y + "," + cam.pos.z + " " + cam.target.x + "," + cam.target.y + "," + cam.target.z);
		near(0.5, cam.zNear);
		near(80, cam.zFar);

		final chase = builder.buildCamera3D("chase");
		final thing = new h3d.scene.Object();
		chase.follow(thing);
		chase.facing = 0;
		chase.update(0.1, cam);
		near(-4, cam.pos.x, "behind what it follows, by the way that faces");
		near(1, cam.pos.z);
		near(1, cam.target.z, "looking at its height");
		chase.facing = 90;
		chase.update(0.5, cam);
		// half a second with ease 0.5: 1 - 1/e of the way
		final k = 1 - Math.exp(-1);
		near(-4 + 4 * k, cam.pos.x, "easing after it");
		near(-4 * k, cam.pos.y);
		chase.snap();
		chase.update(0.1, cam);
		near(-4, cam.pos.y, "after a cut it is there at once");
		// the game's last word: never under z = 2
		chase.keep = (at, looking) -> at.z = Math.max(at.z, 2);
		chase.update(0.1, cam);
		near(2, cam.pos.z, "kept where the game says");
		near(-4, cam.pos.y, "and nowhere else moved");
		near(1, cam.target.z);
		chase.keep = null;
		chase.snap();
		chase.update(0.1, cam);
		near(1, cam.pos.z);

		final eye = builder.buildCamera3D("eye");
		thing.setPosition(2, 3, 0);
		eye.follow(thing);
		eye.facing = 90;
		eye.pitch = 0;
		eye.update(0.1, cam);
		near(2, cam.pos.x);
		near(1.6, cam.pos.z, "from its height");
		near(4, cam.target.y, "looking the way it faces");
		near(1.6, cam.target.z);
		eye.pitch = 90;
		eye.update(0.1, cam);
		Assert.isTrue(cam.target.z > cam.pos.z + 0.9, "and up, held short of straight up");
		near(70, cam.fovY);
		eye.setParameter("aim", true);
		eye.update(0.1, cam);
		near(40, cam.fovY);

		// an eye's turn and tilt aim it from the file, and what the game says is added to them
		final aimed = builderOf(SET + "
			#aimed camera(down:float=0) { rig: eye, height: 1, turn: 90, tilt: $down }
			#level camera() { rig: eye, height: 1 }
		");
		final watch = aimed.buildCamera3D("aimed");
		watch.update(0.1, cam);
		near(0, cam.pos.x);
		near(0, cam.target.x, "turn: 90 looks along y", 1e-3);
		near(1, cam.target.y, "", 1e-3);
		near(1, cam.target.z, "level with no tilt", 1e-3);
		watch.setParameter("down", -30);
		watch.update(0.1, cam);
		near(1 - 0.5, cam.target.z, "tilt: -30 looks down", 1e-3);
		watch.facing = 90;
		watch.pitch = 30;
		watch.update(0.1, cam);
		near(-1, cam.target.x, "facing from code is added to the turn: 180", 1e-3);
		near(1, cam.target.z, "and pitch to the tilt: level again", 1e-3);
		watch.turnBy(-90);
		watch.update(0.1, cam);
		near(1, cam.target.y, "a drag turns it as it turns an orbit", 1e-3);
		// with neither written an eye looks along x, level: its tilt is not an orbit's 20
		final plain = aimed.buildCamera3D("level");
		plain.update(0.1, cam);
		near(1, cam.target.x, "", 1e-3);
		near(1, cam.target.z, "", 1e-3);

		final turning = builder.buildCamera3D("turning");
		turning.update(0, cam);
		near(2, cam.pos.x);
		turning.update(1, cam);
		near(0, cam.pos.x, "spin turns it by itself");
		near(2, cam.pos.y);

		final flat = builder.buildCamera3D("flat");
		flat.update(0.1, cam);
		Assert.notNull(cam.orthoBounds, "ortho: a camera with no perspective");
		near(10, cam.orthoBounds.ySize, "so many units top to bottom");
		still.update(0.1, cam);
		Assert.isNull(cam.orthoBounds);
	}

	@Test
	public function testACamerasDragStopsAndItsLookStands():Void {
		final builder = builderOf("
			#shot camera(far:bool=false, low:bool=false) {
				rig: orbit, distance: 6, tilt: 20, turn: 0
				@(far => true) target: 5, 0, 0
				@(low => true) rig: fixed, position: 1, 2, 3
			}
		");
		final rig = builder.buildCamera3D("shot");
		final cam = new h3d.Camera();
		rig.tiltBy(200);
		rig.tiltBy(-10);
		rig.update(0.016, cam);
		near(6 * Math.sin(hxd.Math.degToRad(79)), cam.pos.z, "a drag past the top is not kept: the way back starts at once");
		rig.tiltBy(-200);
		rig.update(0.016, cam);
		near(0, cam.pos.z, "and it stops at the ground");
		rig.tiltMin = -30;
		rig.tiltBy(-200);
		rig.update(0.016, cam);
		near(-3, cam.pos.z, "under it only when tiltMin says so");
		rig.tiltMin = 0;
		rig.reset();

		// what lookAt gave stands when the block is read again, until lookAsWritten
		rig.lookAt(50, 0, 0);
		rig.setParameter("low", true);
		near(50, rig.target.x);
		rig.setParameter("far", true);
		near(50, rig.target.x);
		rig.lookAsWritten();
		near(5, rig.target.x, "the block's target again");
		// a line that no longer holds does not stay
		rig.setParameter("far", false);
		near(0, rig.target.x);
		near(1, rig.position.x);
		rig.setParameter("low", false);
		near(6, rig.position.x);

		// with no time gone by, the camera stays where the shake had it
		rig.shake(0.5, 1);
		rig.update(0.1, cam);
		final x = cam.pos.x, y = cam.pos.y, z = cam.pos.z;
		Assert.isTrue(x != rig.at.x || y != rig.at.y || z != rig.at.z);
		rig.update(0, cam);
		rig.update(0, cam);
		Assert.isTrue(cam.pos.x == x && cam.pos.y == y && cam.pos.z == z, "a pause does not jitter");
		// one weaker does not take a stronger one's place
		rig.shake(0.001, 0.5);
		rig.update(0.1, cam);
		Assert.isTrue(Math.abs(cam.pos.x - rig.at.x) + Math.abs(cam.pos.y - rig.at.y) + Math.abs(cam.pos.z - rig.at.z) > 0.01, "the stronger shake goes on");
		for (i in 0...10)
			rig.update(0.1, cam);
		near(rig.at.x, cam.pos.x, "and ends in its own time");

		// the same shakes shake the same way: a capture is repeatable
		final one = builder.buildCamera3D("shot"), two = builder.buildCamera3D("shot");
		final c1 = new h3d.Camera(), c2 = new h3d.Camera();
		one.shake(1, 1);
		two.shake(1, 1);
		for (i in 0...3) {
			one.update(0.1, c1);
			two.update(0.1, c2);
			Assert.isTrue(c1.pos.x == c2.pos.x && c1.pos.y == c2.pos.y && c1.pos.z == c2.pos.z);
		}
		Assert.isTrue(c1.pos.x != one.at.x);
	}

	@Test
	public function testAnEyeLooksDownByADrag():Void {
		// an eye is not held over the ground as an orbit is: a player's drag looks down as it looks up
		final rig = builderOf("#fp camera() { rig: eye, height: 1 }").buildCamera3D("fp");
		final cam = new h3d.Camera();
		rig.tiltBy(-30);
		rig.update(0.1, cam);
		near(1 - 0.5, cam.target.z, "30 degrees down", 1e-3);
		rig.tiltBy(-200);
		rig.update(0.1, cam);
		Assert.isTrue(cam.target.z < cam.pos.z - 0.9, "held short of straight down: " + cam.target.z);
		rig.tiltBy(400);
		rig.update(0.1, cam);
		Assert.isTrue(cam.target.z > cam.pos.z + 0.9, "and short of straight up: " + cam.target.z);
	}

	@Test
	public function testAShakeFadesOutAndAPlaceIsFoundOnTheScreen():Void {
		final builder = builderOf(SET);
		final rig = builder.buildCamera3D("shot");
		final cam = new h3d.Camera();
		rig.shake(0.5, 1);
		var moved = 0.0;
		for (i in 0...5) {
			rig.update(0.1, cam);
			moved = Math.max(moved, Math.abs(cam.pos.x - 6) + Math.abs(cam.pos.y) + Math.abs(cam.pos.z - 1));
		}
		Assert.isTrue(moved > 0 && moved <= 1.5, "shaken by no more than its strength a way: " + moved);
		for (i in 0...8)
			rig.update(0.1, cam);
		near(6, cam.pos.x, "and still again when its time is up");
		near(6, rig.at.x, "where the rig put it, without the shake");

		cam.screenRatio = 2;
		final mid = CameraRig3D.screenOf(cam, 0, 0, 1, 200, 100);
		near(100, mid.x, "what it looks at is in the middle", 0.01);
		near(50, mid.y, null, 0.01);
		final above = CameraRig3D.screenOf(cam, 0, 0, 2, 200, 100);
		Assert.isTrue(above.y < 50, "up in the world is up on the screen");
		Assert.isNull(CameraRig3D.screenOf(cam, 20, 0, 1, 200, 100), "behind the camera is nowhere");
	}

	@Test
	public function testACameraRefusesWhatItsRigDoesNotUse():Void {
		// a setting the rig never reads was taken and did nothing
		var said = parseError("#a camera() { rig: orbit, position: 1, 2, 3 }");
		Assert.stringContains("position", said);
		Assert.stringContains("orbit", said, "it names the rig: " + said);
		Assert.stringContains("fixed", said, "and the rig the setting is for: " + said);
		said = parseError("#a camera() { rig: fixed, position: 1, 2, 3, distance: 4 }");
		Assert.stringContains("distance", said);
		Assert.stringContains("fixed", said);
		Assert.stringContains("position", parseError("#a camera() { position: 1, 2, 3 }"), "with no rig line it is an orbit");
		Assert.stringContains("spin", parseError("#a camera() { rig: follow, distance: 4, spin: 3 }"));
		Assert.stringContains("height", parseError("#a camera() { rig: fixed, position: 1, 2, 3, height: 2 }"));
		Assert.stringContains("distance", parseError("#a camera() { rig: eye, distance: 4 }"));
		Assert.stringContains("face", parseError("#a camera() { rig: orbit, along: walk, face: yes }"));
		// on the line it is written
		said = parseError("#a camera() {\n rig: orbit\n position: 1, 2, 3 }");
		Assert.isTrue(said.indexOf(":3:") >= 0 || said.indexOf(":4:") >= 0, "the line of the setting, not the block's: " + said);

		// under a condition a setting may be another arm's rig's: only what no rig the block can be uses is refused
		Assert.equals("", parseError("#a camera(c:bool=false) { rig: orbit, distance: 5\n @(c => true) rig: fixed, position: 1, 2, 3 }"));
		Assert.equals("", parseError("#a camera(c:bool=false) { rig: orbit, distance: 5, position: 1, 2, 3\n @(c => true) rig: fixed }"));
		// with no rig line that always holds, an orbit is one of them
		Assert.equals("", parseError("#a camera(c:bool=false) { distance: 5\n @(c => true) rig: fixed, position: 1, 2, 3 }"));
		said = parseError("#a camera(c:bool=false) { rig: orbit\n @(c => true) rig: follow, position: 1, 2, 3 }");
		Assert.stringContains("position", said);
		Assert.stringContains("orbit, follow", said, "the rigs it can be: " + said);
		// a rig from a parameter may be any
		Assert.equals("", parseError("#a camera(r:string='orbit') { rig: $r, position: 1, 2, 3, spin: 2 }"));
		// what every rig reads
		Assert.equals("", parseError("#a camera() { rig: fixed, position: 1, 2, 3, target: 0, 0, 0, fov: 40, near: 1, far: 9, ease: 1, ortho: 4 }"));
		Assert.equals("", parseError("#a camera() { rig: follow, distance: 4, tilt: 20, turn: 10, height: 1, along: walk, pathScale: 2, face: yes }"));
		Assert.equals("", parseError("#a camera() { rig: eye, height: 1.6, target: 0, 0, 0, along: walk, face: yes }"));
		Assert.equals("", parseError("#a camera() { rig: orbit, target: 0, 0, 1, distance: 6, tilt: 20, turn: 30, spin: 4, height: 1 }"));
	}

	@Test
	public function testWhatACameraRefuses():Void {
		Assert.stringContains("unknown rig \"crane\"", parseError("#a camera() { rig: crane }"));
		Assert.stringContains("expected", parseError("#a camera() { zoom: 2 }"));
		Assert.stringContains("is not an angle of view", errorOf(() -> builderOf("#a camera() { fov: 0 }").buildCamera3D("a")));
		Assert.stringContains("near is over 0", errorOf(() -> builderOf("#a camera() { near: 5, far: 2 }").buildCamera3D("a")));
		Assert.stringContains("is not a distance", errorOf(() -> builderOf("#a camera() { distance: 0 }").buildCamera3D("a")));
		Assert.stringContains("unknown rig", errorOf(() -> builderOf("#a camera(r:string='crane') { rig: $r }").buildCamera3D("a")));
		Assert.stringContains("is not a camera", errorOf(() -> builderOf(SET).buildCamera3D("dusk")));
	}

	// ---- a scene ----

	@Test
	public function testASceneStandsItsThings():Void {
		final builder = builderOf(SET);
		final scene = builder.buildScene3D("menu");
		Assert.equals(3, scene.things().length);
		final ground = Std.downcast(scene.thing("ground"), h3d.scene.Mesh);
		Assert.notNull(ground, "a shape, by the name before it");
		near(-0.5, ground.z);
		Assert.equals(0x6E8A5C, ground.material.color.toColor() & 0xFFFFFF);
		final hero = scene.programmable("hero");
		Assert.notNull(hero);
		Assert.equals("knight", hero.programmableName);
		Assert.equals("1,2,0", hero.x + "," + hero.y + "," + hero.z);
		near(Math.PI / 2, hero.getRotationQuat().toEuler().z, "turned round z");
		final tint = hero.model.getMaterials()[0].mainPass.getShader(Tint3D);
		Assert.equals("48,96,192", rgb(tint.color), "given the scene's parameter");
		final barrel = scene.things()[2];
		Assert.equals("barrel", barrel.name);
		near(1.5, barrel.scaleX);
		Assert.notNull(scene.look, "its look");
		Assert.notNull(scene.camera, "its camera");

		scene.setParameter("team", 0x00FF00);
		Assert.equals(hero, scene.programmable("hero"), "the same thing, its parameter set");
		Assert.equals("0,255,0", rgb(tint.color));

		scene.setParameter("hero", "crate");
		final crate = scene.programmable("hero");
		Assert.equals("crate", crate.programmableName, "another line holds: another thing stands there");
		Assert.isNull(hero.parent, "and the first is gone");
		near(2, crate.scaleX);
		Assert.equals(3, scene.things().length);
		Assert.equals(1, scene.programmables().length);
		scene.setParameter("barrel", false);
		Assert.equals(2, scene.things().length);
		Assert.isNull(barrel.parent);
	}

	@Test
	public function testASceneUnderAHeapsScene():Void {
		final builder = builderOf(SET);
		final scene = builder.buildScene3D("menu");
		final s3d = new h3d.scene.Scene();
		scene.addTo(s3d);
		Assert.isTrue(s3d == scene.root.parent);
		Assert.notNull(scene.look.sunOf(s3d), "its look is on the scene");
		scene.update(0.016, s3d.camera);
		near(6, s3d.camera.pos.x, "its camera moves the scene's");
		scene.camera.setParameter("close", true);
		scene.update(0.016, s3d.camera);
		near(3, s3d.camera.pos.x);
		final sun = scene.look.sunOf(s3d);
		scene.remove();
		Assert.isNull(scene.root.parent);
		Assert.isNull(sun.parent, "taken out, its sun goes with it");
	}

	@Test
	public function testWhatASceneRefuses():Void {
		Assert.stringContains("expected model", parseError("#a scene() { knight: 0, 0, 0 }"));
		Assert.stringContains("unknown \"spin\"", parseError("#a scene() { sphere(1): 0, 0, 0, spin: 4 }"));
		Assert.stringContains("color is a shape's", parseError("#a scene() { model('barrel'): 0, 0, 0, color: #fff }"));
		Assert.stringContains("box takes 3 numbers", parseError("#a scene() { box(1, 2): 0, 0, 0 }"));
		Assert.stringContains("not found", errorOf(() -> builderOf("#a scene() { nobody(): 0, 0, 0 }").buildScene3D("a")));
		Assert.stringContains("no parameter \"size\"", errorOf(() -> builderOf(SET + "#a scene() { knight(size => 2): 0, 0, 0 }").buildScene3D("a")));
		Assert.stringContains("look: ", errorOf(() -> builderOf("#a scene() { look: nope }").buildScene3D("a")));
		Assert.stringContains("is not a camera", errorOf(() -> builderOf(SET + "#a scene() { camera: dusk }").buildScene3D("a")));
		Assert.stringContains("is not a size", errorOf(() -> builderOf("#a scene(s:float=0) { sphere($s): 0, 0, 0 }").buildScene3D("a")));
		Assert.stringContains("buildScene3D", errorOf(() -> builderOf(SET).buildWithParameters("menu", new Map())));
	}

	@Test
	public function testWhatA3DLineIsGivenTwiceIsRefused():Void {
		// as a material's, a trail's or a look's setting is: the later one does not quietly win
		Assert.stringContains("given twice", parseError("#a programmable3d() { model: 'a' sounds { step: 'fx.a' step: 'fx.b' } }"), "an event of a sounds block");
		Assert.stringContains("given twice", parseError("#a programmable3d() { model: 'a' sounds { step: 'fx.a' } sounds { step: 'fx.b' } }"), "an event of two sounds blocks");
		Assert.stringContains("given twice", parseError("#a programmable3d() { model: 'a' animation walk: 'W', loop: yes, loop: no }"), "an animation's loop");
		Assert.stringContains("given twice", parseError("#a programmable3d() { model: 'a' animation walk: 'W', speed: 1, speed: 2 }"), "an animation's speed");
		Assert.stringContains("given twice", parseError("#a programmable3d() { model: 'a' point h: 0, 0, 0 attach h: model('b'), scale: 1, scale: 2 }"), "an attached model's scale");
		Assert.stringContains("given twice", parseError("#a programmable3d() { model: 'a' point h: 0, 0, 0 attach h: sphere(1), color: #FF0000, color: #00FF00 }"), "an attached shape's colour");
		Assert.stringContains("given twice", parseError("#a scene() { box(1, 1, 1): 0, 0, 0, turn: 10, turn: 20 }"), "a scene line's turn");
		Assert.stringContains("given twice", parseError("#a scene() { box(1, 1, 1): 0, 0, 0, scale: 1, scale: 2 }"), "a scene line's scale");
		Assert.stringContains("given twice", parseError("#a scene() { box(1, 1, 1): 0, 0, 0, color: #FF0000, color: #00FF00 }"), "a scene line's colour");
	}

	@Test
	public function testAThingIsNotNamedAsAShapeOrAWordOfAPlaceIs():Void {
		// where a thing is named (a scene's line, an attach line, model3d) these are read as a shape, a
		// file or an import: a block so named could never be placed
		for (word in ["box", "Sphere", "cylinder", "capsule", "plane", "model", "external"])
			Assert.stringContains("cannot be named", parseError("#" + word + " programmable3d() { model: box(1, 1, 1) }"), word);
		Assert.equals("", parseError("#boxes programmable3d() { model: box(1, 1, 1) }"), "a name that only begins as one is its own");
		Assert.equals("", parseError("#box programmable() { bitmap(generated(color(4, 4, #FFFFFF))): 0, 0 }"), "and a 2D block is named as it likes");
	}

	@Test
	public function testASceneLabelIsOneLinesUnlessOnlyOneOfThemHolds():Void {
		final crate = "#crate programmable3d() { model: box(1, 1, 1) }\n";
		Assert.stringContains("label \"a\"", parseError(crate + "#yard scene() { a: crate(): 0, 0, 0  a: crate(): 2, 0, 0 }"), "two lines that always hold");
		Assert.stringContains("label \"a\"", parseError(crate + "#yard scene(n:bool=false) { a: crate(): 0, 0, 0  @(n => true) a: crate(): 2, 0, 0 }"),
			"one that always holds and one that may");
		Assert.stringContains("label \"a\"",
			parseError(crate + "#yard scene(n:bool=false, m:bool=false) { @(n => true) a: crate(): 0, 0, 0  @(m => true) a: crate(): 2, 0, 0 }"),
			"two conditions that can both hold");
		Assert.equals("",
			parseError(crate + "#yard scene(side:[left, right]=left) { @(side => left) a: crate(): 0, 0, 0  @(side => right) a: crate(): 2, 0, 0 }"),
			"one parameter tested for two values: only one line holds");
		Assert.equals("", parseError(crate + "#yard scene(far:bool=false) { @(far => true) a: crate(): 0, 0, 0  @else a: crate(): 2, 0, 0 }"),
			"an @else of its line");
		Assert.equals("", parseError(crate + "#yard scene() { a: crate(): 0, 0, 0  b: crate(): 2, 0, 0  crate(): 4, 0, 0  crate(): 6, 0, 0 }"),
			"other labels, and lines with none");
	}

	// ---- things of an import ----

	static inline final KIT = "
		#guard programmable3d(team:color=#C08040, deep:float=1, armed:bool=false) {
			model: box(1, 2, $deep), color: $team
			point hand: 1, 0, 0
			@(armed => true) attach hand: sword(tone => $team)
		}
		#sword programmable3d(tone:color=#808080, size:float=1) {
			model: box(0.1, 0.1, 1), color: $tone
			scale: $size
		}
	";

	/** A file of its own with another `guard`, beside what it takes from two imports. */
	static inline final CAMP = "
		import 'kit.manim' as 'kit'
		import 'other.manim' as 'other'
		#guard programmable3d(team:color=#FFFFFF) { model: box(5, 5, 5), color: $team }
		#camp scene(team:color=#3060C0, armed:bool=false, second:bool=true) {
			ours: guard(team => $team): 0, 0, 0
			theirs: external(kit), guard(team => $team, armed => $armed): 3, 0, 0, turn: 90, scale: 2
			@(second => true) external(other), guard(): 6, 0, 0
		}
		#hero programmable3d(team:color=#3060C0, weapon:[none, sword, ball]=none, long:float=2) {
			model: 'knight'
			point hand: 0, 1, 0
			@(weapon => sword) attach hand: external(kit), sword(tone => $team, size => $long)
			@(weapon => ball) attach hand: sphere(0.2)
		}
	";

	static inline final OTHER = "#guard programmable3d() { model: sphere(1) }";

	function camp():MultiAnimBuilder {
		return builderOf(CAMP, "camp.manim", ["kit.manim" => KIT, "other.manim" => OTHER]);
	}

	static function tone(thing:Programmable3D):Int {
		return thing.model.getMaterials()[0].color.toColor() & 0xFFFFFF;
	}

	@Test
	public function testASceneStandsAThingOfAnImport():Void {
		final scene = camp().buildScene3D("camp");
		Assert.equals(3, scene.programmables().length);
		final ours = scene.programmable("ours"), theirs = scene.programmable("theirs"), third = scene.programmables()[2];
		near(5, Programmable3D.boxOf(ours).xSize, "the file's own guard");
		Assert.equals("guard", theirs.programmableName);
		Assert.equals("kit.manim", theirs.reloadSource(), "the import's, by the name of the file's own");
		Assert.equals("other.manim", third.reloadSource(), "and another import's of that name");
		Assert.equals(0x3060C0, tone(theirs), "given the scene's parameter");
		near(3, theirs.x);
		near(2, theirs.scaleX);
		near(Math.PI / 2, theirs.getRotationQuat().toEuler().z, "its place takes what any thing's does");

		scene.setParameter("team", 0x00FF00);
		scene.setParameter("armed", true);
		Assert.isTrue(theirs == scene.programmable("theirs"), "set in place");
		Assert.equals(0x00FF00, tone(theirs));
		final sword = Std.downcast(theirs.attachments("hand")[0], Programmable3D);
		Assert.notNull(sword, "what the import's own lines name is found in the import");
		Assert.equals(0x00FF00, tone(sword));

		scene.setParameter("second", false);
		Assert.isNull(third.parent, "taken out when its line no longer holds");
		scene.setParameter("second", true);
		Assert.equals("other.manim", scene.programmables()[2].reloadSource());
	}

	@Test
	public function testAThingOfAnImportInAHand():Void {
		final hero = camp().buildProgrammable3D("hero");
		Assert.equals(0, hero.attachments("hand").length);
		hero.setParameter("weapon", "sword");
		final sword = Std.downcast(hero.attachments("hand")[0], Programmable3D);
		Assert.notNull(sword);
		Assert.equals("sword", sword.programmableName);
		Assert.equals("kit.manim", sword.reloadSource());
		Assert.isTrue(hero.point("hand") == sword.parent);
		Assert.equals(0x3060C0, tone(sword), "its parameters are worked out among the owner's");
		near(2, sword.model.scaleX);
		hero.setParameter("team", 0x00FF00);
		hero.setParameter("long", 3);
		Assert.isTrue(sword == hero.attachments("hand")[0], "set in place");
		Assert.equals(0x00FF00, tone(sword));
		near(3, sword.model.scaleX);
		hero.setParameter("weapon", "ball");
		Assert.equals(1, hero.attachments("hand").length);
		Assert.isNull(sword.parent);

		// a thing may put on itself one of its own name from an import: it is not itself
		final twin = builderOf("
			import 'kit.manim' as 'kit'
			#sword programmable3d() { model: 'knight' point tip: 0, 0, 1 attach tip: external(kit), sword() }
		", "twin.manim", ["kit.manim" => KIT]).buildProgrammable3D("sword");
		Assert.equals(1, twin.attachments("tip").length);
	}

	@Test
	public function testWhatAThingOfAnImportRefuses():Void {
		function scene(line:String):String
			return "import 'kit.manim' as 'kit' #a scene(on:bool=false) { @(on => true) " + line + ": 0, 0, 0 }";
		function hand(what:String):String
			return "import 'kit.manim' as 'kit' #a programmable3d(on:bool=false) { model: box(1, 1, 1) point h: 0, 0, 0 @(on => true) attach h: " + what + " }";
		final files = ["kit.manim" => KIT];
		// when read
		for (text in [scene("external(kit), model('barrel')"), scene("external(kit), box(1, 1, 1)"), scene("external(kit), 'barrel'"),
			scene("external(kit), external(kit), guard()"), hand("external(kit), model('axe')"), hand("external(kit), sphere(1)")])
			Assert.stringContains("external(kit) is for a programmable3d of that file", errorOf(() -> builderOf(text, "bad", files)), text);
		Assert.stringContains("the file imports no \"kit\"", parseError("#a scene() { external(kit), guard(): 0, 0, 0 }"));
		Assert.stringContains("the file imports no \"kit\"", parseError("#a programmable3d() { model: 'a' point h: 0, 0, 0 attach h: external(kit), sword() }"));
		Assert.stringContains("takes its parameters in the brackets", errorOf(() -> builderOf(hand("external(kit), sword(), scale: 2"), "bad", files)));
		// when built, whether the line holds or not
		Assert.stringContains("\"nobody\" not found", errorOf(() -> builderOf(scene("external(kit), nobody()"), "bad", files).buildScene3D("a")));
		Assert.stringContains("no parameter \"hat\"", errorOf(() -> builderOf(scene("external(kit), guard(hat => 1)"), "bad", files).buildScene3D("a")));
		Assert.stringContains("\"nobody\" not found", errorOf(() -> builderOf(hand("external(kit), nobody()"), "bad", files).buildProgrammable3D("a")));
		Assert.stringContains("no parameter \"hat\" (", errorOf(() -> builderOf(hand("external(kit), sword(hat => 1)"), "bad", files).buildProgrammable3D("a")));
	}

	#if MULTIANIM_DEV
	// the list of what is in use is a dev build's, as the hot reload is
	@Test
	public function testAThingOfAnImportFollowsItsFile():Void {
		// (names no other test's live things have)
		// the import as it was: sizes in whole numbers
		final files = ["kit-live.manim" => StringTools.replace(StringTools.replace(KIT, "deep:float", "deep:int"), "size:float", "size:int")];
		final builder = builderOf("
			import 'kit-live.manim' as 'kit'
			#camp scene(long:float=2, tone:color=#3060C0) {
				theirs: external(kit), guard(deep => $long): 3, 0, 0
				hero: hero(tone => $tone, long => $long): 0, 0, 0
			}
			#hero programmable3d(tone:color=#3060C0, long:float=2) {
				model: 'knight'
				point hand: 0, 1, 0
				attach hand: external(kit), sword(tone => $tone, size => $long)
			}
		", "camp-live.manim", files);
		final scene = builder.buildScene3D("camp");
		final s3d = drawnScene();
		scene.addTo(s3d);
		final theirs = scene.programmable("theirs"), hero = scene.programmable("hero");
		final sword = Std.downcast(hero.attachments("hand")[0], Programmable3D);

		final next = builderOf(StringTools.replace(KIT, "box(1, 2, $deep)", "box(1, 4, $deep)"), "kit-live.manim");
		final done = bh.multianim.Live3D.builderReplaced("kit-live.manim", next);
		Assert.isTrue(done.indexOf("programmable3d:guard") >= 0 && done.indexOf("programmable3d:sword") >= 0, "both are read again: " + done.join(", "));
		Assert.isTrue(theirs == scene.programmable("theirs") && sword == hero.attachments("hand")[0], "in place");
		near(4, Programmable3D.boxOf(theirs.model).ySize, "as the import has it now");
		// the scene's own file was not read again, and its lines go on, by what the things' parameters are now:
		// a size is no longer a whole number
		scene.setParameter("long", 1.5);
		near(1.5, Programmable3D.boxOf(theirs.model).zSize, "in a scene");
		near(1.5, sword.model.scaleX, "in a hand");
		scene.setParameter("tone", 0x00FF00);
		Assert.equals(0x00FF00, tone(sword));
		scene.remove();
	}
	#end

	// ---- parameters ----

	@Test
	public function testWhatA3DBlockMakesOfAValue():Void {
		final builder = builderOf("
			#post programmable3d(h:float=1, n:int=3, tone:color=#FF0000, on:bool=false, lv:1..5=2) {
				model: box(1, 1, 1)
				point top: 0, 0, $h
				scale: $h
			}
			#sun look(power:float=1) { sun: direction(0, 0, -1), power: $power }
		");
		final post = builder.buildProgrammable3D("post");
		final look = builder.buildLook3D("sun");

		// a refused value: what the block made of the value before stands again
		post.setParameter("h", 1.5);
		Assert.stringContains("is not a size", errorOf(() -> post.setParameter("h", -0.5)));
		near(1.5, post.point("top").z, "the point's line was read with it before the scale's refused it");
		near(1.5, post.getParameter("h"));
		Assert.stringContains("is not a size", errorOf(() -> post.setParameters(["h" => -2, "n" => 4])));
		near(1.5, post.point("top").z);
		Assert.isNull(post.getParameter("n"));
		look.setParameter("power", 2);
		Assert.stringContains("is under 0", errorOf(() -> look.setParameter("power", -1)));
		near(2, look.sunPower, "a look's too");

		// kept as a 2D programmable keeps it
		post.setParameter("n", 2.5);
		Assert.isTrue(post.getParameter("n") == 2, "a whole number is kept whole: " + post.getParameter("n"));
		post.setParameter("n", "7");
		Assert.isTrue(post.getParameter("n") == 7 && !Std.isOfType(post.getParameter("n"), String));
		Assert.stringContains("not a whole number", errorOf(() -> post.setParameter("n", "seven")));
		Assert.isTrue(post.getParameter("n") == 7);
		post.setParameter("tone", "red");
		Assert.isTrue(post.getParameter("tone") == 0xFFFF0000, "a colour by its name is its number: " + post.getParameter("tone"));
		post.setParameter("tone", "#00FF00");
		Assert.isTrue(post.getParameter("tone") == 0xFF00FF00);
		Assert.stringContains("not a colour", errorOf(() -> post.setParameter("tone", "reddish")));
		post.setParameter("on", "yes");
		Assert.isTrue(post.getParameter("on") == true);
		post.setParameter("h", "2.5");
		near(2.5, post.getParameter("h"));
		Assert.stringContains("outside its range", errorOf(() -> post.setParameter("lv", 9)));
		final built = builder.buildProgrammable3D("post", ["n" => 4.9, "tone" => "blue"]);
		Assert.isTrue(built.getParameter("n") == 4 && built.getParameter("tone") == 0xFF0000FF, "and what it is built with");

		// a parameter it has not is refused by the block's own name
		Assert.stringContains("programmable3d #post has no parameter \"speed\" (h, lv, n, on, tone)", errorOf(() -> post.setParameter("speed", 2)));
		Assert.stringContains("look #sun has no parameter \"time\" (power)", errorOf(() -> look.setParameter("time", 1)));
		Assert.stringContains("programmable3d #post has no parameter \"speed\"", errorOf(() -> builder.buildProgrammable3D("post", ["speed" => 2])));
		Assert.stringContains("look #sun has no parameter \"time\"", errorOf(() -> builder.buildLook3D("sun", ["time" => 1])));

		// the value it has already: the block is not read again, and no one is told
		var told = 0;
		post.addRebuildListener(() -> told++);
		post.setParameter("h", 2);
		Assert.equals(1, told);
		post.setParameter("h", 2);
		post.setParameter("h", "2");
		post.setParameters(["h" => 2, "n" => 7]);
		Assert.equals(1, told, "set to what it is");
		post.setParameters(["h" => 2, "n" => 8]);
		Assert.equals(2, told);
		var lookTold = 0;
		look.addRebuildListener(() -> lookTold++);
		look.setParameter("power", 2);
		Assert.equals(0, lookTold);
		look.setParameter("power", 3);
		Assert.equals(1, lookTold);
	}

	@Test
	public function testAnElseGoesOnFromALineWithACondition():Void {
		Assert.stringContains("needs a line with a @() condition before it", parseError("#a programmable3d(x:bool=false) { model: 'a' @else scale: 2 }"));
		Assert.stringContains("the line before it has no condition", parseError("#a programmable3d(x:bool=false) { model: 'a' scale: 1 @else scale: 2 }"));
		Assert.stringContains("cannot follow a bare @else",
			parseError("#a programmable3d(x:bool=false) { model: 'a' @(x => true) scale: 1 @else scale: 2 @else scale: 3 }"));
		Assert.stringContains("cannot follow a bare @else",
			parseError("#a programmable3d(x:bool=false) { model: 'a' @(x => true) scale: 1 @default scale: 2 @default scale: 3 }"));
		Assert.stringContains("needs a line with a @() condition before it", parseError("#l look(x:bool=false) { @default ambient: #FFFFFF }"));
		Assert.stringContains("the line before it has no condition", parseError("#c camera(x:bool=false) { distance: 3 @else distance: 4 }"));
		Assert.equals("", parseError("#a programmable3d(x:bool=false, y:bool=false) { model: 'a' @(x => true) scale: 1 @else(y => true) scale: 2 @else scale: 3 }"));
		// a particles3d has no parameters: a reference in it is refused where it is read
		Assert.stringContains("unknown variable $n", parseError("#p programmable3d(n:int=3) { model: 'a' } #s particles3d { count: $n }"));
	}

	// ---- the view ----

	@Test
	public function testAViewShowsASceneInAScreen():Void {
		final builder = builderOf(SET);
		final view = new bh.ui.View3D(64, 48);
		final scene = builder.buildScene3D("menu");
		view.show(scene);
		Assert.equals(scene, view.scene);
		Assert.isTrue(view.s3d == scene.root.parent, "the scene is under the view's s3d");
		Assert.notNull(scene.look.sunOf(view.s3d));
		final other = builder.buildScene3D("menu", ["hero" => "crate"]);
		view.show(other);
		Assert.isNull(scene.root.parent, "one scene at a time");
		Assert.isTrue(view.s3d == other.root.parent);
		// its things take the pointer through the view's layer
		final source = view.pointer.addThing(other.programmable("hero"));
		Assert.equals(1, source.getInteractives().length);
		view.show(null);
		Assert.isNull(other.root.parent);
		view.dispose();
	}

	@Test
	public function testAViewIsAnElementOfA2DScreen():Void {
		final builder = builderOf(SET);
		// built whole: nothing to install, the view by its name
		final whole = builder.buildWithParameters("screen", new Map());
		final first = whole.getView3D("backdrop");
		Assert.equals(64, first.viewWidth);
		Assert.equals(48, first.viewHeight);
		Assert.equals("menu", first.scene.blockName);
		Assert.equals("menu", first.sceneName);
		Assert.equals(3, first.scene.things().length);
		Assert.isTrue(first.parent != null, "an element of the screen's tree");
		Assert.isTrue(whole.hasView3D("backdrop"));
		Assert.isFalse(whole.hasView3D("label"), "a bitmap is no view");
		Assert.stringContains("no view3d", errorOf(() -> whole.getView3D("label")));
		Assert.stringContains("not found", errorOf(() -> whole.getView3D("nothing")));

		// built to be changed: its values follow the parameters, in place
		final built = builder.buildWithParameters("screen", new Map(), null, null, true);
		final view = built.getView3D("backdrop");
		final menu = view.scene;
		Assert.equals(0xFF000000, view.background, "clear: no, from a parameter");
		built.setParameter("w", 128);
		Assert.isTrue(view == built.getView3D("backdrop"), "the same view, resized");
		Assert.equals(128, view.viewWidth);
		Assert.isTrue(menu == view.scene, "a size leaves the scene as it is");
		built.setParameter("see", true);
		Assert.equals(0, view.background, "clear: nothing behind");
		built.setParameter("show", "bare");
		Assert.isTrue(view == built.getView3D("backdrop"));
		Assert.equals("bare", view.scene.blockName);
		Assert.isNull(menu.root.parent, "the scene before is out of the view");
		Assert.equals(1, view.scene.things().length);
		// a view under @(): there while it holds
		Assert.isFalse(built.hasView3D("quick") && built.getView3D("quick").parent != null, "not drawn while its condition does not hold");
		built.setParameter("fast", true);
		final quick = built.getView3D("quick");
		Assert.equals(2.0, quick.speed);
		Assert.equals(8, quick.viewWidth);
		Assert.isTrue(quick != view);

		// refused
		Assert.stringContains("zzz", errorOf(() -> builderOf(SET + "\n#bad programmable() { view3d('zzz', width: 8, height: 8): 0, 0 }").buildWithParameters("bad", new Map())),
			"a scene the file has not");
		Assert.stringContains("whole pixels", errorOf(() -> builderOf(SET + "\n#bad programmable(w:int=0) { view3d('bare', width: $w, height: 8): 0, 0 }").buildWithParameters("bad", new Map())));
		Assert.stringContains("width and height", errorOf(() -> builderOf("#bad programmable() { view3d('bare', width: 8): 0, 0 }")));
		Assert.stringContains("unknown setting", errorOf(() -> builderOf("#bad programmable() { view3d('bare', width: 8, height: 8, zoom: 2): 0, 0 }")));
		Assert.stringContains("given twice", errorOf(() -> builderOf("#bad programmable() { view3d('bare', width: 8, height: 8, width: 2): 0, 0 }")));
		Assert.stringContains("needs the scene", errorOf(() -> builderOf("#bad programmable() { view3d(): 0, 0 }")));
		Assert.stringContains("imports no", errorOf(() -> builderOf("#bad programmable() { view3d(external(other), 'bare', width: 8, height: 8): 0, 0 }")));
	}

	// ---- shapes ----

	@Test
	public function testShapesAreTheirSizeRoundTheirMiddle():Void {
		function box(kind:String, sizes:Array<Float>):String {
			final b = Shapes3D.primitive(kind, sizes).getBounds();
			inline function r(v:Float)
				return Math.round(v * 100) / 100;
			return r(b.xMin) + ".." + r(b.xMax) + " " + r(b.yMin) + ".." + r(b.yMax) + " " + r(b.zMin) + ".." + r(b.zMax);
		}
		Assert.equals("-0.5..0.5 -1..1 -1.5..1.5", box("box", [1, 2, 3]));
		Assert.equals("-2..2 -2..2 -2..2", box("sphere", [2]));
		Assert.equals("-0.5..0.5 -0.5..0.5 -1.5..1.5", box("cylinder", [0.5, 3]));
		Assert.equals("-0.5..0.5 -0.5..0.5 -1..1", box("capsule", [0.5, 2]));
		Assert.equals("-2..2 -1..1 0..0", box("plane", [4, 2]));
		Assert.equals(Shapes3D.primitive("box", [1, 2, 3]), Shapes3D.primitive("box", [1, 2, 3]), "one primitive for a size, shared");

		// every triangle of ours goes round the way Heaps' own do: seen from outside
		final ours:Array<h3d.prim.Polygon> = [cast Shapes3D.primitive("cylinder", [0.5, 3]), cast Shapes3D.primitive("capsule", [0.5, 2])];
		final cube = new h3d.prim.Cube(2, 2, 2, true);
		function outward(p:h3d.prim.Polygon):Int {
			var out = 0, inward = 0;
			final n = p.idx != null ? p.idx.length : p.points.length;
			var i = 0;
			while (i + 2 < n) {
				final a = p.points[p.idx != null ? p.idx[i] : i], b = p.points[p.idx != null ? p.idx[i + 1] : i + 1],
					c = p.points[p.idx != null ? p.idx[i + 2] : i + 2];
				i += 3;
				final normal = b.sub(a).cross(c.sub(a));
				final mid = new h3d.col.Point((a.x + b.x + c.x) / 3, (a.y + b.y + c.y) / 3, (a.z + b.z + c.z) / 3);
				if (normal.dot(mid) >= 0) out++ else inward++;
			}
			return out > 0 && inward == 0 ? 1 : inward > 0 && out == 0 ? -1 : 0;
		}
		final heaps = outward(cube);
		Assert.notEquals(0, heaps);
		for (p in ours)
			Assert.equals(heaps, outward(p), "a shape of ours is wound as Heaps' cube is");

		Assert.stringContains("unknown shape", Shapes3D.refused("cone", [1]));
		Assert.stringContains("takes 3 numbers", Shapes3D.refused("box", [1]));
		Assert.stringContains("is not a size", Shapes3D.refused("sphere", [0]));
		Assert.stringContains("at least twice its radius", Shapes3D.refused("capsule", [1, 1.5]));
		Assert.isNull(Shapes3D.refused("capsule", [1, 2]));
	}

	@Test
	public function testShapesNoLongerUsedAreNotKeptForEver():Void {
		final s3d = drawnScene();
		final used = Shapes3D.make("box", [9, 8, 7], 0xFFFFFF, s3d);
		final before = @:privateAccess Shapes3D.count;
		// a size that is tweened: a shape for every value it takes
		for (i in 0...200)
			Shapes3D.primitive("sphere", [10 + i * 0.01]);
		final after = @:privateAccess Shapes3D.count;
		Assert.isTrue(after <= Math.max(before, 64) + 1, "those in no scene are dropped: " + before + " to " + after);
		Assert.isTrue(Shapes3D.primitive("box", [9, 8, 7]) == used.primitive, "one in a scene is kept");
		used.remove();
	}

	@Test
	public function testTrianglesOfMeshesNoLongerUsedAreNotKeptForEver():Void {
		final crate = builderOf(SET).buildProgrammable3D("crate");
		final s3d = drawnScene();
		s3d.addChild(crate);
		final ray = h3d.col.Ray.fromValues(10, 0, 0, -1, 0, 0);
		near(9.5, crate.meshDistance(ray));
		final before = @:privateAccess bh.multianim.Programmable3D.trianglesKept();
		// meshes that come and go (what a game puts on a thing and takes off): each one's triangles are read
		final many = 600 + before * 2;
		for (i in 0...many) {
			final mesh = new h3d.scene.Mesh(new h3d.prim.Cube(0.1, 0.1, 0.1), crate.model);
			crate.meshDistance(ray);
			mesh.remove();
		}
		final after = @:privateAccess bh.multianim.Programmable3D.trianglesKept();
		Assert.isTrue(after <= Math.max(256, before * 2) + 1, "those of meshes in no scene are dropped: " + before + " to " + after);
		near(9.5, crate.meshDistance(ray), "one in a scene is read as before");
		crate.remove();
	}

	@Test
	public function testWhatIsAttachedCountsByItsModelAlone():Void {
		final builder = builderOf("
			#ray programmable3d() {
				model: box(1, 1, 1)
				point a: 0, 0, 0
				point b: 40, 0, 0
				point tip: 0, 0, 0
				beam a: b, pixelWidth: 10, texture: 'beam.png'
				trail tip: duration: 0.4, width: 0.3
			}
			#holder programmable3d() {
				model: box(1, 1, 1)
				point side: 0, 0, 0
				attach side: ray()
				interactive(mesh, 'holder')
			}
		");
		final holder = builder.buildProgrammable3D("holder");
		final s3d = drawnScene();
		s3d.addChild(holder);
		final camera = s3d.camera;
		camera.pos.set(20, -50, 0);
		camera.target.set(20, 0, 0);
		camera.update();
		@:privateAccess s3d.ctx.frame++;
		@:privateAccess holder.syncRec(s3d.ctx);
		final ray:bh.multianim.Programmable3D = cast holder.attachments("side")[0];
		final beam:Beam3D = cast ray.getObjectByName("beam");
		Assert.isTrue(beam.ribbon.visible, "the beam's picture is laid, 40 units long");
		var meshes = 0;
		@:privateAccess bh.multianim.Programmable3D.meshesUnder(ray, mesh -> meshes++);
		Assert.equals(1, meshes, "of what is attached its model counts: not its beam's picture, nor its trail");
		holder.refreshBounds();
		near(1, holder.interactives()[0].box.xSize, "the box is round the two models");
		Assert.isTrue(holder.meshDistance(h3d.col.Ray.fromValues(10, -10, 0, 0, 1, 0)) < 0, "a ray through the beam meets no part of the thing");
		near(9.5, holder.meshDistance(h3d.col.Ray.fromValues(0, -10, 0, 0, 1, 0)), "one through the models does");
		holder.remove();
	}

	@Test
	public function testAViewWithNoClearShowsThe2DBehindIt():Void {
		final builder = builderOf(SET + "
			#behind programmable(solid:bool=true) {
				#plain view3d('bare', width: 16, height: 16): 0, 0
				#asked view3d('bare', width: 16, height: 16, clear: yes): 20, 0
				#black view3d('bare', width: 16, height: 16, clear: no): 40, 0
				#lit view3d('menu', width: 16, height: 16): 60, 0
				#set view3d('bare', width: 16, height: 16, clear: $solid): 80, 0
			}
		");
		final built = builder.buildWithParameters("behind", new Map(), null, null, true);
		Assert.equals(0, built.getView3D("plain").background, "nothing is drawn behind a scene that has nothing behind it");
		Assert.equals(0, built.getView3D("asked").background);
		Assert.equals(0xFF000000, built.getView3D("black").background, "clear: no is the way to ask for black behind it");
		Assert.equals(0, built.getView3D("set").background);
		built.setParameter("solid", false);
		Assert.equals(0xFF000000, built.getView3D("set").background);
		// a look's background is drawn whatever the view says (the menu's look has one)
		Assert.notNull(built.getView3D("lit").scene.look.background);
		// a view made in code is black behind until told otherwise, as it was
		Assert.equals(0xFF000000, new bh.ui.View3D(8, 8).background);
	}

	@Test
	public function testAViewWhoseSizeIsTweenedKeepsItsPicture():Void {
		final builder = builderOf(SET);
		final s2d = new h2d.Scene();
		final view = new bh.ui.View3D(100, 60, s2d);
		view.show(builder.buildScene3D("bare"));
		s2d.syncOnly(0.016);
		var last = @:privateAccess view.picture;
		// pixels of the picture for one of the view, at a scale of 1
		final per = last.width / 100;
		var made = 0;
		for (i in 1...21) {
			view.setScale(1 + i * 0.02);
			s2d.syncOnly(0.016);
			final now = @:privateAccess view.picture;
			if (now != last)
				made++;
			// (a view's picture is made before its place in the frame is worked out: by the scale of the frame before)
			Assert.isTrue(now.width >= Math.round(100 * per * (1 + (i - 1) * 0.02)) - 1, "never less sharp than its size asks");
			Assert.isTrue(Math.abs(now.width * 60 - now.height * 100) <= 320, "of the view's shape: " + now.width + " by " + now.height);
			last = now;
		}
		Assert.isTrue(made <= 3, "a scale that is tweened makes a picture now and then, not one a frame: " + made + " in 20 frames");
		near(100, view.tile.width, "shown at the view's size all the while");
		// at rest it is as large as the pixels it covers, as before
		for (i in 0...3)
			s2d.syncOnly(0.016);
		last = @:privateAccess view.picture;
		near(Math.round(100 * per * 1.4), last.width, "at rest", 1);
		near(Math.round(60 * per * 1.4), last.height, "at rest", 1);
		// and smaller again
		made = 0;
		for (i in 1...21) {
			view.setScale(1.4 - i * 0.02);
			s2d.syncOnly(0.016);
			final now = @:privateAccess view.picture;
			if (now != last)
				made++;
			last = now;
		}
		Assert.isTrue(made <= 3, "nor when it is made smaller: " + made);
		for (i in 0...3)
			s2d.syncOnly(0.016);
		near(Math.round(100 * per), @:privateAccess view.picture.width, "at rest", 1);
		view.dispose();

		// a view near the largest picture it takes: the room left is less one way than the other, and the
		// picture is of the view's shape all the same (the 3D would be drawn narrow and shown wide). On
		// the way its picture goes from twice the pixels it covers to those pixels (twice them fits no
		// longer), and back: that is a picture or two more, not one a frame, and never fewer pixels than
		// the screen's
		final zoom = s2d.viewportScaleX;
		final wide = new bh.ui.View3D(1600, 900, s2d);
		wide.show(builder.buildScene3D("bare"));
		s2d.syncOnly(0.016);
		last = @:privateAccess wide.picture;
		Assert.equals(Math.round(3200 * zoom), last.width, "twice its pixels while that fits");
		made = 0;
		for (i in 1...41) {
			wide.setScale(1 + i * 0.01);
			s2d.syncOnly(0.016);
			final now = @:privateAccess wide.picture;
			if (now != last)
				made++;
			last = now;
			Assert.isTrue(now.width <= wide.maxPicture && now.height <= wide.maxPicture);
			Assert.isTrue(now.width >= Math.round(1600 * zoom * (1 + (i - 1) * 0.01)) - 1, "never under the screen's pixels: " + now.width + " at " + i);
			Assert.isTrue(Math.abs(now.width * 900 - now.height * 1600) <= 5000, "of the view's shape: " + now.width + " by " + now.height);
		}
		Assert.isTrue(made <= 4, "past what fits twice over, a picture now and then still: " + made + " in 40 frames");
		for (i in 0...3)
			s2d.syncOnly(0.016);
		last = @:privateAccess wide.picture;
		near(Math.round(1600 * zoom * 1.4), last.width, "at rest past it, the pixels it covers", 1);
		made = 0;
		for (i in 1...41) {
			wide.setScale(1.4 - i * 0.01);
			s2d.syncOnly(0.016);
			final now = @:privateAccess wide.picture;
			if (now != last)
				made++;
			last = now;
			Assert.isTrue(now.width >= Math.round(1600 * zoom * (1.4 - (i - 1) * 0.01)) - 1, "never under the screen's pixels on the way back: " + now.width + " at " + i);
		}
		Assert.isTrue(made <= 4, "nor on the way back: " + made);
		for (i in 0...3)
			s2d.syncOnly(0.016);
		Assert.equals(Math.round(3200 * zoom), @:privateAccess wide.picture.width, "and twice its pixels again at rest");
		wide.dispose();
	}

	@Test
	public function testACameraStaysOverTheGroundWhenItsBlocksTiltFalls():Void {
		final builder = builderOf("
			#shot camera(low:bool=false) {
				rig: orbit, distance: 6, tilt: 20, turn: 0
				@(low => true) tilt: 0
			}
		");
		final rig = builder.buildCamera3D("shot");
		final cam = new h3d.Camera();
		rig.tiltBy(-200);
		rig.update(0.016, cam);
		near(0, cam.pos.z, "dragged down to the ground");
		rig.setParameter("low", true);
		rig.snap();
		rig.update(0.016, cam);
		near(0, cam.pos.z, "the block's tilt falls: the drag that was kept does not take it under");
		rig.setParameter("low", false);
		rig.snap();
		rig.update(0.016, cam);
		near(0, cam.pos.z, "and it is where the drag left it when the tilt is back");

		// a short strong shake and a long weak one: the long one goes on when the short one is over
		rig.shake(1, 0.2);
		rig.shake(0.3, 3);
		for (i in 0...5)
			rig.update(0.1, cam);
		final off = Math.abs(cam.pos.x - rig.at.x) + Math.abs(cam.pos.y - rig.at.y) + Math.abs(cam.pos.z - rig.at.z);
		Assert.isTrue(off > 0.001 && off <= 0.9, "the weak one is felt after the strong one: " + off);
		for (i in 0...30)
			rig.update(0.1, cam);
		near(rig.at.x, cam.pos.x, "over when the longest is");
	}

	@Test
	public function testAColourGivenAsANumberPastAnInt():Void {
		final post = builderOf("#post programmable3d(tone:color=#FF0000) { model: box(1, 1, 1), color: $tone }").buildProgrammable3D("post");
		// 0xFFFF0000 as a file of numbers gives it: no Int holds it as written
		post.setParameter("tone", 4294901760.0);
		Assert.equals(0xFFFF0000, (post.getParameter("tone") : Int), "the colour with its alpha");
		post.setParameter("tone", 255.0);
		Assert.equals(255, (post.getParameter("tone") : Int));
		Assert.stringContains("not a colour", errorOf(() -> post.setParameter("tone", 1e12)));
	}

	@Test
	public function testAnOrthoCameraHasItsViewsShapeOnItsFirstFrame():Void {
		final builder = builderOf("
			#flat camera() { rig: orbit, distance: 5, ortho: 10 }
			#wide scene() {
				camera: flat
				ground: plane(4, 4): 0, 0, 0
			}
		");
		final s2d = new h2d.Scene();
		final view = new bh.ui.View3D(200, 50, s2d);
		view.show(builder.buildScene3D("wide"));
		s2d.syncOnly(0.016);
		final seen = view.s3d.camera.orthoBounds;
		near(10, seen.ySize, "so many units top to bottom");
		near(40, seen.xSize, "and four times that across a view four times as wide as it is high, in its first frame");
		view.dispose();
	}

	static inline final SIZED = "
		#label programmable() { bitmap(generated(color(4, 4, #FFFFFF))): 0, 0 }
		#hat programmable3d() { model: sphere(0.2) }
		#block programmable3d(w:float=1, h:int=2, lit:bool=true, kind:[one, two]=one) {
			model: box($w, 1, $h * 2), color: #C08040
			material: unlit: yes
			shader tint(color: #FF8080)
			shader outline(color: #000000, size: 0.1)
			point top: 0, 0, 2
			attach top: hat()
			pin top: label()
			trail top: duration: 1
			interactive(mesh, 'block')
			interactive(bounds, 'all')
		}
		#pill programmable3d(r:float=0.5, tall:float=2) { model: capsule($r, $tall) }
	";

	@Test
	public function testAShapesSizeFromAParameterIsChangedInPlace():Void {
		final builder = builderOf(SIZED);
		final block = builder.buildProgrammable3D("block", ["w" => 3]);
		final s3d = drawnScene();
		s3d.addChild(block);
		block.setRotation(0, 0, 1);
		final mesh:h3d.scene.Mesh = cast block.model.getChildAt(0);
		near(3, mesh.primitive.getBounds().xSize, "built at the size given");
		near(4, mesh.primitive.getBounds().zSize, "a size may be worked out");
		final material = mesh.material, passes = material.getPasses().length;
		final shaders = [for (s in material.mainPass.getShaders()) s];
		final hat = block.attachments("top")[0];
		final pin = block.pinsNow()[0].object;
		final trail = @:privateAccess block.trails.iterator().next();
		final takes = block.interactives()[0], model = block.model;
		final was = mesh.primitive;

		block.setParameter("w", 5);
		Assert.isTrue(block.model == model && mesh == block.model.getChildAt(0), "the same mesh");
		near(5, mesh.primitive.getBounds().xSize);
		Assert.isTrue(mesh.primitive != was && was.refCount == 0, "and the size before is held by nothing");
		Assert.equals(1, mesh.primitive.refCount);
		Assert.isTrue(material == mesh.material && material.getPasses().length == passes, "its material, with its outline");
		Assert.same(shaders.length, [for (s in material.mainPass.getShaders()) s].length, "what its shader lines put on it");
		Assert.isFalse(material.mainPass.enableLights);
		Assert.isTrue(hat == block.attachments("top")[0] && pin == block.pinsNow()[0].object, "what is attached and pinned");
		Assert.isTrue(trail == @:privateAccess block.trails.iterator().next());
		near(1, block.getRotationQuat().toEuler().z, "its turn");
		// what takes the pointer is the shape as it is now
		block.setRotation(0, 0, 0);
		block.getAbsPos();
		Assert.isTrue(takes == block.interactives()[0]);
		near(7.5, takes.rayDistance(h3d.col.Ray.fromValues(10, 0, 0, -1, 0, 0)), "the face of a box 5 long");
		near(2.5, block.interactives()[1].box.xMax, "and so is the box round it");
		block.setParameter("w", 1);
		near(9.5, takes.rayDistance(h3d.col.Ray.fromValues(10, 0, 0, -1, 0, 0)));
		near(9.5, block.interactives()[1].rayDistance(h3d.col.Ray.fromValues(10, 0, 0, -1, 0, 0)));
		// another parameter makes no shape again
		final now = mesh.primitive;
		block.setParameter("kind", "two");
		Assert.isTrue(now == mesh.primitive);
		// a hot reload reads the size again, with the parameters it was given
		block.setParameter("w", 3);
		block.reloadFrom(builderOf(StringTools.replace(SIZED, "box($w, 1,", "box($w + 1, 1,")));
		near(4, (cast block.model.getChildAt(0) : h3d.scene.Mesh).primitive.getBounds().xSize);
		block.remove();
	}

	@Test
	public function testAShapeIsSizedWhateverTheGamePutsOnItsModel():Void {
		final block = builderOf(SIZED).buildProgrammable3D("block", ["w" => 3]);
		final mesh:h3d.scene.Mesh = cast block.model.getChildAt(0);
		// a marker of the game's, before the shape's own mesh
		block.model.addChildAt(new h3d.scene.Object(), 0);
		block.setParameter("w", 5);
		near(5, mesh.primitive.getBounds().xSize, "the shape's mesh, wherever it is among the model's children");
		block.remove();
	}

	@Test
	public function testAShapesSizeThatIsNoneIsRefusedAndLeavesTheThing():Void {
		final builder = builderOf(SIZED);
		final block = builder.buildProgrammable3D("block");
		final mesh:h3d.scene.Mesh = cast block.model.getChildAt(0);
		for (bad in [0.0, -2.0, Math.POSITIVE_INFINITY, Math.NaN]) {
			// what is no number at all is refused as a value before it is a size, the same on every platform
			Assert.stringContains(Math.isFinite(bad) ? "is not a size" : "not a number", errorOf(() -> block.setParameter("w", bad)), "" + bad);
			near(1, mesh.primitive.getBounds().xSize, "as it was");
			Assert.notEquals(bad, block.getParameter("w"));
		}
		block.setParameter("w", 2);
		near(2, mesh.primitive.getBounds().xSize, "and goes on");
		Assert.stringContains("is not a size", errorOf(() -> builder.buildProgrammable3D("block", ["w" => 0])));
		final pill = builder.buildProgrammable3D("pill");
		Assert.stringContains("twice its radius", errorOf(() -> pill.setParameter("r", 1.5)));
		pill.setParameters(["r" => 1.5, "tall" => 4]);
		near(4, (cast pill.model.getChildAt(0) : h3d.scene.Mesh).primitive.getBounds().zSize);
		Assert.stringContains("takes no condition", parseError("#a programmable3d(b:bool=true) { @(b => true) model: box(1, 1, 1) }"));
		Assert.stringContains("nope", parseError("#a programmable3d() { model: box(1, $nope, 1) }"));
	}

	@Test
	public function testAShapesSizeIsTweenedWithNoShapeKeptForEveryValue():Void {
		final builder = builderOf(SIZED);
		final block = builder.buildProgrammable3D("block");
		final s3d = drawnScene();
		s3d.addChild(block);
		final tweens = new bh.base.TweenManager();
		tweens.tween3D(block, 2, [Parameter("w", 9), PlaceZ(3)]);
		for (i in 0...200)
			tweens.update(0.01);
		near(9, (cast block.model.getChildAt(0) : h3d.scene.Mesh).primitive.getBounds().xSize);
		near(3, block.z, "what else the tween does goes on as the size changes");
		Assert.isTrue(@:privateAccess Shapes3D.count <= 65, "" + @:privateAccess Shapes3D.count);

		// many of it: the size it was built with, and every one follows
		final many = builder.buildMany3D("block", ["w" => 4]);
		s3d.addChild(many);
		many.add(0, 0, 0);
		s3d.syncOnly(0);
		near(4, @:privateAccess many.parts[0].batch.primitive.getBounds().xSize);
		many.thing.setParameter("w", 6);
		s3d.syncOnly(0);
		near(6, @:privateAccess many.parts[0].batch.primitive.getBounds().xSize);
		many.remove();
		block.remove();
	}

	@Test
	public function testAThingMadeOfAShape():Void {
		final builder = builderOf(SET);
		final crate = builder.buildProgrammable3D("crate");
		final mesh = crate.model.findAll(o -> Std.downcast(o, h3d.scene.Mesh))[0];
		Assert.equals(0xC08040, mesh.material.color.toColor() & 0xFFFFFF, "in its colour");
		crate.setParameter("team", 0x2040FF);
		Assert.equals(0x2040FF, mesh.material.color.toColor() & 0xFFFFFF);
		final b = mesh.primitive.getBounds();
		near(3, b.zSize);
		// it takes the pointer where it is drawn
		final hit = crate.interactives()[0].rayDistance(h3d.col.Ray.fromValues(10, 0, 0, -1, 0, 0));
		near(9.5, hit, "a ray meets the box's face");
		Assert.isTrue(crate.interactives()[0].rayDistance(h3d.col.Ray.fromValues(10, 0, 5, -1, 0, 0)) < 0, "and misses over it");
		// no file is asked for
		final needs = bh.multianim.ManimNeeds.ManimNeedsTools.needsOf(bh.multianim.MacroManimParser.parseFile("version: 1.0\n"
			+ StringTools.replace(SET, "'", '"'), "test", null));
		final models = needs.models.copy();
		models.sort(Reflect.compare);
		Assert.same(["barrel", "knight"], models, "a shape is no file; a scene's model is one: " + needs.models);

		Assert.stringContains("box takes 3 numbers", parseError("#a programmable3d() { model: box(1, 2) }"));
		Assert.stringContains("sphere takes 1 number", parseError("#a programmable3d() { model: sphere(1, 2) }"));
		Assert.stringContains("at least twice its radius", errorOf(() -> builderOf("#a programmable3d() { model: capsule(1, 1) }").buildProgrammable3D("a")));
	}

	@Test
	public function testAShapeInAHand():Void {
		final builder = builderOf("
			#hero programmable3d(gem:bool=true, glow:color=#FFD060, r:float=0.1) {
				model: 'knight'
				point hand: 1, 0, 0
				@(gem => true) attach hand: sphere($r), color: $glow
				shader tint(color: #808080)
			}
		");
		final hero = builder.buildProgrammable3D("hero");
		final gem = Std.downcast(hero.attachments("hand")[0], h3d.scene.Mesh);
		Assert.notNull(gem);
		Assert.equals(0xFFD060, gem.material.color.toColor() & 0xFFFFFF);
		Assert.notNull(gem.material.mainPass.getShader(Tint3D), "the thing's shaders are on it");
		hero.setParameter("glow", 0x00FF00);
		Assert.isTrue(gem == hero.attachments("hand")[0], "the same shape, in another colour");
		Assert.equals(0x00FF00, gem.material.color.toColor() & 0xFFFFFF);
		hero.setParameter("r", 0.5);
		Assert.isTrue(gem != hero.attachments("hand")[0], "another size is another shape");
		hero.setParameter("gem", false);
		Assert.equals(0, hero.attachments("hand").length);
		Assert.stringContains("a shape takes color", parseError("#a programmable3d() { model: 'a' point h: 0, 0, 0 attach h: sphere(1), scale: 2 }"));
	}

	// ---- materials ----

	static inline final PAINTED = "
		#ring programmable(w:uint=8, tone:color=#FF0000) {
			bitmap(generated(color($w, 4, $tone))): 0, 0
		}
		#hero programmable3d(look:[file, painted, ghost, marked]=file, team:color=#3060C0, w:uint=8, lined:bool=false) {
			model: 'knight'
			@(look => painted) material: color: $team, unlit: yes
			@(look => painted) material 'Blade': color: #FFFFFF, shadows: no
			@(look => ghost) material: alpha: 0.4
			@(look => ghost) material 'Steel': blend: add
			@(look => marked) material: texture: drawn('ring', 16, 8, w => $w, tone => $team)
			@(lined => true) shader outline(color: #FFD060, size: 0.05)
		}
	";

	@Test
	public function testMaterialLinesSetOverTheFilesOwn():Void {
		final hero = builderOf(PAINTED).buildProgrammable3D("hero");
		final body = hero.model.getObjectByName("knightMesh").getMaterials()[0];
		final blade = hero.model.getObjectByName("Blade").getMaterials()[0];
		Assert.equals(0xFFFFFF, body.color.toColor() & 0xFFFFFF);
		Assert.isTrue(body.mainPass.enableLights);
		Assert.isTrue(blade.castShadows);

		hero.setParameter("look", "painted");
		Assert.equals(0x3060C0, body.color.toColor() & 0xFFFFFF, "every material, in the colour");
		Assert.isFalse(body.mainPass.enableLights, "and not lit");
		Assert.isFalse(body.receiveShadows, "what is not lit takes no shadow");
		Assert.equals(0xFFFFFF, blade.color.toColor() & 0xFFFFFF, "a later line, on what the model names so");
		Assert.isFalse(blade.castShadows);
		hero.setParameter("team", 0xFF0000);
		Assert.equals(0xFF0000, body.color.toColor() & 0xFFFFFF);

		hero.setParameter("look", "ghost");
		near(0.4, body.color.a, "see-through");
		Assert.equals(0xFFFFFF, body.color.toColor() & 0xFFFFFF, "the painted colour is gone with its line");
		Assert.equals(h3d.mat.BlendMode.Alpha, body.blendMode, "which blends it");
		Assert.equals(h3d.mat.BlendMode.Add, blade.blendMode, "a material by its own name");
		Assert.isTrue(body.mainPass.enableLights);

		hero.setParameter("look", "file");
		near(1, body.color.a, "with no line, the file's own stand again");
		Assert.equals(h3d.mat.BlendMode.None, body.blendMode);
		Assert.equals(h3d.mat.BlendMode.None, blade.blendMode);
		Assert.isTrue(blade.castShadows);
		Assert.isTrue(body.receiveShadows);
	}

	@Test
	public function testATextureDrawnFromA2DProgrammable():Void {
		final hero = builderOf(PAINTED).buildProgrammable3D("hero", ["look" => "marked"]);
		final body = hero.model.getObjectByName("knightMesh").getMaterials()[0];
		final first = body.texture;
		Assert.notNull(first, "the programmable is drawn into a texture");
		Assert.equals("16x8", first.width + "x" + first.height);
		Assert.equals(h3d.mat.BlendMode.Alpha, body.blendMode, "a drawn picture has parts with nothing in them");
		final pixels = first.capturePixels();
		Assert.equals(0xFF3060C0, pixels.getPixel(2, 2), "what it draws is in it");
		Assert.equals(0, pixels.getPixel(12, 2) >>> 24, "and nothing where it draws nothing");
		hero.setParameter("lined", true);
		Assert.equals(first, body.texture, "drawn again only when what it is given changes");
		hero.setParameter("w", 14);
		Assert.notEquals(first, body.texture);
		Assert.isTrue(first.isDisposed(), "the old one freed");
		Assert.equals(0xFF3060C0, body.texture.capturePixels().getPixel(12, 2));
		final last = body.texture;
		hero.setParameter("look", "file");
		Assert.isNull(body.texture, "the file's own again");
		Assert.isTrue(last.isDisposed());
	}

	@Test
	public function testAThingASceneLetsGoIsFreedThoughTheSceneWasNeverDrawn():Void {
		// Heaps tells a thing nothing when it leaves a scene that was never drawn: the scene frees what
		// its thing holds on the GPU itself when the thing's line holds no more.
		final scene = builderOf(PAINTED + "
			#camp scene(on:bool=true) {
				@(on => true) a: hero(look => marked): 0, 0, 0
			}
		").buildScene3D("camp");
		final hero = scene.programmable("a");
		final texture = hero.model.getObjectByName("knightMesh").getMaterials()[0].texture;
		Assert.notNull(texture, "sanity: drawn");
		Assert.isFalse(texture.isDisposed());
		scene.setParameter("on", false);
		Assert.isNull(scene.programmable("a"), "sanity: the line holds no more");
		Assert.isTrue(texture.isDisposed(), "the picture drawn for the thing is freed with it");
	}

	@Test
	public function testAColourGivenFromCodeShowsInA3DThings2DArt():Void {
		// 0x3060C0 from code has nothing in its top byte, which 2D reads as see-through: a shape of the
		// thing shows it all the same, so its drawn texture and its pin do too
		final source = PAINTED + "
			#flag programmable(tone:color=#FF0000) {
				bitmap(generated(color(4, 4, $tone))): 0, 0
			}
			#bearer programmable3d(team:color=#C03030) {
				model: 'knight'
				point head: 0, 0, 2
				pin head: flag(tone => $team)
			}
			#troop scene(side:color=#C03030) {
				lead: hero(look => marked, team => $side): 0, 0, 0
			}
		";
		final builder = builderOf(source);
		function drawnBy(hero:Programmable3D):Int {
			return hero.model.getObjectByName("knightMesh").getMaterials()[0].texture.capturePixels().getPixel(2, 2);
		}
		final hero = builder.buildProgrammable3D("hero", ["look" => "marked", "team" => 0x30C060]);
		Assert.equals(0xFF30C060, drawnBy(hero), "given as the thing is built");
		hero.setParameter("team", 0xC06030);
		Assert.equals(0xFFC06030, drawnBy(hero), "and set after");
		hero.setParameter("team", 0x80C06030);
		Assert.equals(0x80, drawnBy(hero) >>> 24, "one that says how see-through it is stays so");
		hero.setParameter("team", 0);
		Assert.equals(0, drawnBy(hero) >>> 24, "and 0 is nothing at all");
		// through a scene's parameter and its line
		final scene = builder.buildScene3D("troop", ["side" => 0x30C060]);
		final lead = scene.programmable("lead");
		Assert.equals(0xFF30C060, lead != null ? drawnBy(lead) : 0);
		// a pin
		final bearer = builder.buildProgrammable3D("bearer", ["team" => 0x30C060]);
		function pinned():Int {
			return BuilderTestBase.findVisibleBitmapDescendants(bearer.pinsNow()[0].object)[0].tile.getTexture().capturePixels().getPixel(0, 0);
		}
		Assert.equals(0xFF30C060, pinned());
		bearer.setParameter("team", 0xC06030);
		Assert.equals(0xFFC06030, pinned());
		// 2D by itself reads a colour as it did: the top byte is how solid it is
		final flag = builder.buildWithParameters("flag", ["tone" => 0x30C060]);
		Assert.equals(0, BuilderTestBase.findVisibleBitmapDescendants(flag.object)[0].tile.getTexture().capturePixels().getPixel(0, 0) >>> 24);
	}

	@Test
	public function testADrawnTextureIsFreedWithItsThing():Void {
		final builder = builderOf(PAINTED);
		final s3d = drawnScene();
		final hero = builder.buildProgrammable3D("hero", ["look" => "marked"]);
		final body = hero.model.getObjectByName("knightMesh").getMaterials()[0];
		s3d.addChild(hero);
		final first = body.texture;
		Assert.isFalse(first.isDisposed());
		hero.remove();
		Assert.isTrue(first.isDisposed(), "out of its scene, the picture drawn for it is freed");
		s3d.addChild(hero);
		final again = body.texture;
		Assert.isTrue(again != null && !again.isDisposed(), "back in one, it is drawn again");
		Assert.equals(0xFF3060C0, again.capturePixels().getPixel(2, 2));
		hero.remove();
		Assert.isTrue(again.isDisposed());

		// many made and taken away leave none behind
		final kept:Array<h3d.mat.Texture> = [];
		for (i in 0...20) {
			final one = builder.buildProgrammable3D("hero", ["look" => "marked"]);
			s3d.addChild(one);
			kept.push(one.model.getObjectByName("knightMesh").getMaterials()[0].texture);
			one.remove();
		}
		Assert.equals(0, kept.filter(t -> !t.isDisposed()).length);

		// a value set while it is out of its scene draws nothing that would stay
		final out = builder.buildProgrammable3D("hero", ["look" => "marked"]);
		final outSkin = out.model.getObjectByName("knightMesh").getMaterials()[0];
		s3d.addChild(out);
		out.remove();
		final freed = outSkin.texture;
		out.setParameter("lined", true);
		Assert.isTrue(outSkin.texture == freed && freed.isDisposed(), "a parameter that leaves the picture as it is");
		out.setParameter("w", 12);
		Assert.isTrue(outSkin.texture == freed, "and one the picture is drawn from");
		s3d.addChild(out);
		Assert.isFalse(outSkin.texture.isDisposed(), "drawn when it is back, with the values it has then");
		Assert.equals(0xFF3060C0, outSkin.texture.capturePixels().getPixel(10, 2));
		out.remove();
		Assert.isTrue(outSkin.texture.isDisposed());
		// a line that starts to hold after it was disposed draws nothing either
		final gone = builder.buildProgrammable3D("hero");
		gone.dispose();
		gone.setParameter("look", "marked");
		Assert.isNull(gone.model.getObjectByName("knightMesh").getMaterials()[0].texture);

		// one never put in a scene: disposed by name
		final apart = builder.buildProgrammable3D("hero", ["look" => "marked"]);
		final held = apart.model.getObjectByName("knightMesh").getMaterials()[0].texture;
		apart.dispose();
		Assert.isTrue(held.isDisposed());

		// a view takes its things' pictures with it, and draws them again when it is back
		final s2d = new h2d.Scene();
		@:privateAccess s2d.onAdd();
		final view = new bh.ui.View3D(16, 16, s2d);
		final shown = builder.buildProgrammable3D("hero", ["look" => "marked"]);
		final skin = shown.model.getObjectByName("knightMesh").getMaterials()[0];
		view.add(shown);
		s2d.syncOnly(0.016);
		final inView = skin.texture;
		Assert.isFalse(inView.isDisposed());
		view.remove();
		Assert.isTrue(inView.isDisposed());
		s2d.addChild(view);
		s2d.syncOnly(0.016);
		Assert.isFalse(skin.texture.isDisposed(), "drawn again with its view");
		final last = skin.texture;
		view.dispose();
		Assert.isTrue(last.isDisposed());
		@:privateAccess s2d.onRemove();
	}

	@Test
	public function testAnOutlineIsASecondPass():Void {
		final hero = builderOf(PAINTED).buildProgrammable3D("hero");
		final body = hero.model.getObjectByName("knightMesh").getMaterials()[0];
		Assert.equals(1, body.getPasses().filter(p -> p.name == "default").length);
		hero.setParameter("lined", true);
		final passes = body.getPasses().filter(p -> p.name == "default");
		Assert.equals(2, passes.length, "the model drawn once more");
		final outline = passes[1].getShader(bh.multianim.Programmable3D.Outline3D);
		Assert.notNull(outline);
		Assert.equals("255,208,96", Math.round(outline.color.x * 255) + "," + Math.round(outline.color.y * 255) + "," + Math.round(outline.color.z * 255));
		near(0.05, outline.size);
		Assert.equals(h3d.mat.Data.Face.Front, passes[1].culling, "its back, a little larger");
		Assert.isFalse(passes[1].enableLights);
		hero.setParameter("team", 0x00FF00);
		Assert.equals(2, body.getPasses().filter(p -> p.name == "default").length, "one pass, however often the block is read");
		hero.setParameter("lined", false);
		Assert.equals(1, body.getPasses().filter(p -> p.name == "default").length, "gone with its line");
	}

	@Test
	public function testAnOutlineIsOnWhatIsAttachedAfterItsLine():Void {
		final builder = builderOf("
			#guard programmable3d(armed:bool=false) {
				model: 'knight'
				point hand: 1, 0, 1
				shader outline(color: #FFD060, size: 0.05)
				@(armed => true) attach hand: model('barrel')
			}
		");
		function lines(o:h3d.scene.Object):Int
			return o.getMaterials()[0].getPasses().filter(p -> p.name == "default").length;
		final guard = builder.buildProgrammable3D("guard", ["armed" => true]);
		Assert.equals(2, lines(guard.attachments("hand")[0]), "outlined when built, its line coming after the shader's");
		Assert.equals(2, lines(guard.model));
		guard.setParameter("armed", false);
		guard.setParameter("armed", true);
		Assert.equals(2, lines(guard.attachments("hand")[0]), "and when its line holds again");
		Assert.equals(2, lines(guard.model), "one outline, however often the block is read");
		near(0.05, guard.shaderInput("outline", "size"));
	}

	@Test
	public function testWhatAMaterialRefuses():Void {
		Assert.stringContains("unknown blend \"glow\"", parseError("#a programmable3d() { model: 'a' material: blend: glow }"));
		Assert.stringContains("expected alpha, blend, color, fog, shadows, texture, unlit", parseError("#a programmable3d() { model: 'a' material: shiny: yes }"));
		Assert.stringContains("no mesh or material named \"Cape\"", errorOf(() -> builderOf("#a programmable3d() { model: 'knight' material 'Cape': color: #fff }").buildProgrammable3D("a")));
		Assert.stringContains("Blade", errorOf(() -> builderOf("#a programmable3d() { model: 'knight' material 'Cape': color: #fff }").buildProgrammable3D("a")), "it lists what the model names");
		Assert.stringContains("alpha 2", errorOf(() -> builderOf("#a programmable3d() { model: 'knight' material: alpha: 2 }").buildProgrammable3D("a")));
		Assert.stringContains("no programmable \"nope\"", errorOf(() -> builderOf("#a programmable3d() { model: 'knight' material: texture: drawn('nope', 8, 8) }").buildProgrammable3D("a")));
		Assert.stringContains("no parameter \"size\"", errorOf(() -> builderOf(PAINTED + "#a programmable3d(x:bool=false) { model: 'knight' @(x => true) material: texture: drawn('ring', 8, 8, size => 2) }").buildProgrammable3D("a")),
			"refused when built, whether its line holds or not");
		Assert.stringContains("is not a width", errorOf(() -> builderOf("#a programmable3d() { model: 'knight' shader outline(size: 0) }").buildProgrammable3D("a")));
	}

	// ---- pins ----

	static inline final PINNED = "
		#bar programmable(value:uint=100) {
			bitmap(generated(color($value, 4, #40C040))): 0, 0
		}
		#knight programmable3d(hp:uint=80, named:bool=false) {
			model: 'knight'
			point head: 0, 0, 2
			pin head: bar(value => $hp), offset: -10, 4
			@(named => true) pin head: bar(value => 7), fullSizeAt: 5
		}
		#squad programmable3d() {
			model: 'knight'
			point side: 3, 0, 0
			attach side: knight(hp => 50)
		}
	";

	@Test
	public function testA2DPieceIsKeptOverAPoint():Void {
		final builder = builderOf(PINNED);
		final knight = builder.buildProgrammable3D("knight");
		Assert.isTrue(knight.hasPins());
		Assert.equals(1, knight.pinsNow().length);
		final pin = knight.pinsNow()[0];
		Assert.equals(knight.point("head"), pin.point);
		Assert.equals(80.0, BuilderTestBase.findVisibleBitmapDescendants(pin.object)[0].tile.width, "built with the thing's parameter");
		knight.setParameter("hp", 30);
		Assert.equals(pin, knight.pinsNow()[0], "the same piece");
		Assert.equals(30.0, BuilderTestBase.findVisibleBitmapDescendants(pin.object)[0].tile.width, "its parameter set in place");

		final s3d = new h3d.scene.Scene();
		s3d.addChild(knight);
		final cam = s3d.camera;
		cam.up.set(0, 0, 1);
		cam.pos.set(10, 0, 2);
		cam.target.set(0, 0, 2);
		cam.screenRatio = 2;
		final layer = new bh.ui.Pins3D(cam, 200, 100);
		layer.addThing(knight);
		layer.refresh();
		Assert.isTrue(layer == pin.object.parent, "in the layer over the picture");
		Assert.isTrue(pin.object.visible);
		Assert.equals(90.0, pin.object.x, "where its point is seen, moved by its offset");
		Assert.equals(54.0, pin.object.y);
		Assert.equals(1.0, pin.object.scaleX, "one size at any distance");

		knight.setParameter("named", true);
		layer.refresh();
		final tag = knight.pinsNow()[1];
		Assert.isTrue(layer == tag.object.parent);
		near(0.5, tag.object.scaleX, "fullSizeAt: its own size at that distance, smaller farther");
		cam.pos.set(1, 0, 2);
		layer.refresh();
		near(2, tag.object.scaleX, "and larger nearer, up to twice");
		knight.setParameter("named", false);
		layer.refresh();
		Assert.isNull(tag.object.parent, "gone with its line");

		cam.pos.set(-10, 0, 2);
		cam.target.set(-20, 0, 2);
		layer.refresh();
		Assert.isFalse(pin.object.visible, "hidden while its point is behind the camera");
		cam.pos.set(10, 0, 2);
		cam.target.set(0, 0, 2);
		layer.refresh();
		Assert.isTrue(pin.object.visible);
		knight.visible = false;
		layer.refresh();
		Assert.isFalse(pin.object.visible, "and while its thing is not shown");
		knight.visible = true;
		knight.remove();
		layer.refresh();
		Assert.isFalse(pin.object.visible, "or not in a scene");
		layer.removeThing(knight);
		layer.refresh();
		Assert.isNull(pin.object.parent);
	}

	@Test
	public function testPinsAreDrawnNearestOnTop():Void {
		final builder = builderOf(PINNED);
		final s3d = new h3d.scene.Scene();
		final cam = s3d.camera;
		cam.up.set(0, 0, 1);
		cam.pos.set(10, 0, 2);
		cam.target.set(0, 0, 2);
		cam.screenRatio = 2;
		final layer = new bh.ui.Pins3D(cam, 200, 100);
		final a = builder.buildProgrammable3D("knight");
		final b = builder.buildProgrammable3D("knight");
		final c = builder.buildProgrammable3D("knight");
		for (t in [a, b, c]) {
			s3d.addChild(t);
			layer.addThing(t);
		}
		// added a, b, c; a is the nearest to the camera and c the farthest
		a.setPosition(4, 0, 0);
		b.setPosition(0, 1, 0);
		c.setPosition(-5, -1, 0);
		layer.refresh();
		final pa = a.pinsNow()[0].object, pb = b.pinsNow()[0].object, pc = c.pinsNow()[0].object;
		function order():String
			return [for (i in 0...layer.numChildren) layer.getChildAt(i) == pa ? "a" : layer.getChildAt(i) == pb ? "b" : layer.getChildAt(i) == pc ? "c" : "?"].join("");
		Assert.equals("cba", order(), "the farthest is drawn first and the nearest last, over the others");
		// they move: c comes to the front
		c.setPosition(8, 0, 0);
		layer.refresh();
		Assert.equals("bac", order());
		// the camera goes round to the other side
		c.setPosition(-5, -1, 0);
		cam.pos.set(-10, 0, 2);
		layer.refresh();
		Assert.equals("abc", order(), "by where the camera is now");
		// two as far as each other keep the order they were added in
		cam.pos.set(10, 0, 2);
		a.setPosition(0, -1, 0);
		layer.refresh();
		Assert.equals("cab", order());
		// one whose point is behind the camera is hidden, and the rest are in order
		a.setPosition(20, 0, 0);
		layer.refresh();
		Assert.isFalse(pa.visible);
		Assert.isTrue(order().indexOf("c") < order().indexOf("b"));
		// nothing is made a frame: the lists the layer and a thing keep are the same ones
		final kept = @:privateAccess layer.found;
		final listed = @:privateAccess a.pinsListed;
		Assert.notNull(listed);
		layer.refresh();
		Assert.isTrue(kept == @:privateAccess layer.found);
		Assert.isTrue(listed == @:privateAccess a.pinsListed, "a thing lists its pins once, until a pin line starts or stops holding");
		a.setParameter("named", true);
		Assert.equals(2, a.pinsNow().length);
		a.setParameter("named", false);
		Assert.equals(1, a.pinsNow().length);
	}

	@Test
	public function testPinsOfWhatIsAttachedAndOfASceneInAView():Void {
		final builder = builderOf(PINNED + "
			#field scene() { knight(hp => 10): 0, 0, 0 }
		");
		final squad = builder.buildProgrammable3D("squad");
		Assert.isTrue(squad.hasPins(), "what is attached to it has pins");
		Assert.equals(1, squad.pinsNow().length);
		Assert.equals(50.0, BuilderTestBase.findVisibleBitmapDescendants(squad.pinsNow()[0].object)[0].tile.width);

		final view = new bh.ui.View3D(64, 48);
		view.show(builder.buildScene3D("field"));
		view.pins.refresh();
		Assert.equals(1, view.pins.numChildren, "a view keeps the pins of its scene's things");
		view.add(squad);
		view.pins.refresh();
		Assert.equals(2, view.pins.numChildren, "and of the things added to it");
		// taken out of the scene to be used again (a pool's), its pin is hidden and kept; put back, it is shown
		final kept = squad.pinsNow()[0].object;
		Assert.isTrue(kept.visible);
		squad.remove();
		view.pins.refresh();
		Assert.isFalse(kept.visible, "a thing out of its scene shows no pin");
		view.s3d.addChild(squad);
		view.pins.refresh();
		Assert.isTrue(kept.visible && kept.parent == view.pins, "put back, its pin is there again with nothing said to the layer");
		Assert.equals(2, view.pins.numChildren);
		// removeThing is the other half of add
		view.removeThing(squad);
		view.pins.refresh();
		Assert.isNull(squad.parent);
		Assert.equals(1, view.pins.numChildren);
		// one given to the layer before it is in a scene waits
		final early = builder.buildProgrammable3D("knight");
		view.pins.addThing(early);
		view.pins.refresh();
		Assert.equals(1, @:privateAccess view.pins.things.length);
		view.s3d.addChild(early);
		view.pins.refresh();
		Assert.equals(2, view.pins.numChildren);
		view.removeThing(early);
		view.pins.refresh();
		Assert.isNull(early.parent);
		Assert.equals(1, view.pins.numChildren);
		Assert.equals(0, @:privateAccess view.pins.things.length);
		view.dispose();

		Assert.stringContains("no point \"hat\"", parseError("#a programmable3d() { model: 'a' pin hat: bar() }"));
		Assert.stringContains("expected a programmable with its parameters", parseError("#a programmable3d() { model: 'a' point h: 0, 0, 0 pin h: bar }"));
		Assert.stringContains("no programmable \"nope\"", errorOf(() -> builderOf("#a programmable3d() { model: 'knight' point h: 0, 0, 0 pin h: nope() }").buildProgrammable3D("a")));
		Assert.stringContains("no parameter \"size\"", errorOf(() -> builderOf(PINNED + "#a programmable3d() { model: 'knight' point h: 0, 0, 0 pin h: bar(size => 2) }").buildProgrammable3D("a")));
	}

	// ---- particles ----

	static inline final SPARKS = "
		#sparks particles3d {
			count: 10
			loop: no
			maxLife: 1
			size: 0.5
			speed: 2
			emit: cone(0)
			direction: 0, 0, 1
			emitSync: 1
			fadeOut: 0.5
			colorStops: 0.0 #FF0000, 1.0 #0000FF
		}
		#smoke particles3d {
			count: 20, maxLife: 2, speed: 0, emit: sphere(1), gravity: 0, 0, -1, relative: yes, sizeCurve: linear
		}
		#knight programmable3d(hit:bool=false, swing:bool=false) {
			model: 'knight'
			point hand: 1, 0, 1
			point tip: 1, 0, 2
			@(hit => true) particles hand: sparks
			@(swing => true) trail tip: duration: 0.4, width: 0.3, color: #FFE080, blend: add
			@(swing => true) beam hand: tip, pixelWidth: 3, color: #FF4040
		}
	";

	static function pieces(p:Particles3D):Array<h3d.parts.Particle> {
		final out:Array<h3d.parts.Particle> = [];
		var at:h3d.parts.Particle = @:privateAccess (@:privateAccess p.parts).head;
		while (at != null) {
			out.push(at);
			at = at.next;
		}
		return out;
	}

	@Test
	public function testPiecesAreBornMoveAndEnd():Void {
		final builder = builderOf(SPARKS);
		final sparks = builder.buildParticles3D("sparks");
		sparks.setPosition(5, 0, 0);
		var ended = 0;
		sparks.onEnd = () -> ended++;
		Assert.equals(0, sparks.alive);
		sparks.advance(0.001);
		Assert.equals(10, sparks.alive, "emitSync 1: all born at once");
		final first = pieces(sparks)[0];
		near(5, first.x, "born where it is");
		near(0, first.z, null, 0.01);
		near(1, first.r, "the first colour");
		near(0, first.b, null, 0.01);
		sparks.advance(0.25);
		near(0.5, first.z, "along its direction at its speed", 0.01);
		near(0.5, first.size);
		near(1, first.a, "whole until it starts to go", 0.01);
		sparks.advance(0.5);
		near(0.25, first.r, "three quarters of the way to the last colour", 0.01);
		near(0.75, first.b, null, 0.01);
		near(0.5, first.a, "half faded, halfway from where it starts to go to its end", 0.01);
		Assert.isFalse(sparks.finished);
		sparks.advance(0.3);
		Assert.equals(0, sparks.alive, "their life is over");
		Assert.isTrue(sparks.finished, "loop: no, and every piece has lived");
		sparks.advance(0.3);
		Assert.equals(1, ended, "told once");
		sparks.restart();
		sparks.advance(0.001);
		Assert.equals(10, sparks.alive, "begun again");
	}

	@Test
	public function testPiecesHeldBackHaveNotEndedBeforeTheyBegin():Void {
		final sparks = builderOf(SPARKS).buildParticles3D("sparks");
		var ended = 0;
		sparks.onEnd = () -> ended++;
		// made for a burst the game lets out later
		sparks.emitting = false;
		sparks.advance(0.1);
		Assert.equals(0, ended, "no piece was born: none has ended");
		Assert.isFalse(sparks.finished);
		sparks.emitting = true;
		sparks.advance(0.001);
		Assert.equals(10, sparks.alive, "the burst");
		sparks.advance(1.1);
		Assert.equals(0, sparks.alive);
		Assert.equals(1, ended, "told when the burst is over");
	}

	@Test
	public function testPiecesTurnAndGrowWithWhatTheyAreOn():Void {
		// relative: yes (as given): the pieces move with what they are on, its turn and its size too
		final ring = builderOf("#r particles3d { count: 1, emitSync: 1, speed: 0, maxLife: 100, fadeIn: 0, emit: ring(1) }").buildParticles3D("r");
		ring.advance(0.001);
		final piece = pieces(ring)[0];
		final x0 = piece.x, y0 = piece.y;
		Assert.isTrue(Math.abs(x0) + Math.abs(y0) > 0.5, "sanity: born on the ring, off its middle");
		ring.setRotation(0, 0, Math.PI / 2);
		ring.advance(1e-6);
		near(-y0, piece.x, "a quarter turn round z with what it is on", 1e-3);
		near(x0, piece.y, null, 1e-3);
		ring.setScale(2);
		ring.advance(1e-6);
		near(-2 * y0, piece.x, "and twice as far from its middle when it is twice the size", 1e-3);
		near(2 * x0, piece.y, null, 1e-3);
	}

	@Test
	public function testAPieceFadesToAColourThatIsNotThere():Void {
		final builder = builderOf("
			#fade particles3d { count: 4, loop: no, maxLife: 1, speed: 0, emit: cone(0), emitSync: 1, fadeIn: 0, fadeOut: 1, colorStops: 0.0 #FFFFFF, 1.0 transparent }
		");
		final fade = builder.buildParticles3D("fade");
		fade.advance(0.001);
		final first = pieces(fade)[0];
		near(1, first.a, "whole at first", 0.01);
		fade.advance(0.5);
		near(0.5, first.a, "half way to a colour that is not there", 0.02);
		fade.advance(0.45);
		Assert.isTrue(first.a < 0.1, "and nearly gone at its end: " + first.a);
	}

	@Test
	public function testPiecesThatLoopFallAndMoveWithTheirThing():Void {
		final builder = builderOf(SPARKS);
		final smoke = builder.buildParticles3D("smoke");
		for (i in 0...40)
			smoke.advance(0.1);
		Assert.isTrue(smoke.alive > 10 && smoke.alive <= 20, "spread over a life, born again when they end: " + smoke.alive);
		Assert.isFalse(smoke.finished);
		for (p in pieces(smoke))
			Assert.isTrue(Math.sqrt(p.x * p.x + p.y * p.y) <= 1.001 && p.z <= 1.001, "born in the ball, pulled down");
		var fell = false;
		for (p in pieces(smoke))
			if (p.z < -1.001)
				fell = true;
		Assert.isTrue(fell, "gravity takes them under where they were born");
		// relative: yes moves them with what they are on
		final before = [for (p in pieces(smoke)) p.x];
		smoke.x = 100;
		smoke.advance(1e-6);
		final after = [for (p in pieces(smoke)) p.x];
		near(before[0] + 100, after[0], null, 0.01);
		// sizeCurve: linear, from nothing to its size
		for (p in pieces(smoke))
			near(0.2 * p.time, p.size, "its size by the curve", 0.001);
		smoke.emitting = false;
		for (i in 0...25)
			smoke.advance(0.1);
		Assert.equals(0, smoke.alive, "no new pieces while not emitting");
	}

	@Test
	public function testParticlesTrailsAndBeamsOnAThing():Void {
		final builder = builderOf(SPARKS);
		final knight = builder.buildProgrammable3D("knight");
		Assert.equals(0, knight.particlesOn("hand").length);
		knight.setParameter("hit", true);
		final first = knight.particlesOn("hand")[0];
		Assert.equals(knight.point("hand"), first.parent, "on its point");
		Assert.equals("sparks", first.particlesName);
		final sparkMaterial = (@:privateAccess first.parts).material;
		Assert.isFalse(sparkMaterial.mainPass.enableLights, "pieces have their own colours: no light");
		Assert.isFalse(sparkMaterial.castShadows);
		knight.setParameter("swing", true);
		Assert.equals(first, knight.particlesOn("hand")[0], "kept while its line holds");
		final trail = knight.point("tip").findAll(o -> Std.downcast(o, h3d.scene.Trail))[0];
		Assert.notNull(trail, "a ribbon behind the point");
		near(0.4, trail.duration);
		near(0.3, trail.sizeStart);
		Assert.equals(0xFFE080, trail.material.color.toColor() & 0xFFFFFF);
		Assert.equals(h3d.mat.BlendMode.Add, trail.material.blendMode);
		final beam = knight.findAll(o -> Std.downcast(o, Beam3D))[0];
		Assert.notNull(beam, "a line between two points");
		near(3, beam.pixelWidth);
		Assert.equals(0xFF4040, beam.color);

		knight.setParameter("hit", false);
		Assert.equals(0, knight.particlesOn("hand").length);
		Assert.isNull(first.parent);
		knight.setParameter("hit", true);
		Assert.notEquals(first, knight.particlesOn("hand")[0], "a line that holds again begins again");
		knight.setParameter("swing", false);
		Assert.isNull(trail.parent);
		Assert.isNull(beam.parent);
	}

	@Test
	public function testParticlesAndATrailRunOutWhenTheirLineHoldsNoMore():Void {
		final builder = builderOf("
			#smoke particles3d {
				count: 10, maxLife: 1, speed: 1, emit: sphere(0.1), relative: yes
			}
			#torch programmable3d(lit:bool=false, swing:bool=false) {
				model: box(1, 1, 1)
				point top: 0, 0, 1
				@(lit => true) particles top: smoke
				@(swing => true) trail top: duration: 0.4, width: 0.3
			}
		");
		final scene = new h3d.scene.Scene();
		// (as a scene that has been drawn: Heaps tells a thing it left its scene only then)
		@:privateAccess scene.onAdd();
		final torch = builder.buildProgrammable3D("torch");
		scene.addChild(torch);
		final top = torch.point("top");
		function trailsOn(o:h3d.scene.Object):Array<h3d.scene.Trail> {
			return o.findAll(t -> Std.downcast(t, h3d.scene.Trail));
		}

		// the pieces of a line that holds no more
		torch.setParameter("lit", true);
		final first = torch.particlesOn("top")[0];
		for (i in 0...20)
			scene.syncOnly(0.1);
		final inAir = first.alive;
		Assert.isTrue(inAir > 2, "pieces in the air: " + inAir);
		torch.setParameter("lit", false);
		Assert.equals(0, torch.particlesOn("top").length, "its line holds no more");
		Assert.equals(top, first.parent, "the pieces in the air stay on their point");
		Assert.equals(inAir, first.alive, "none is taken away");
		var last = first.alive, grew = false;
		for (i in 0...2) {
			scene.syncOnly(0.05);
			if (first.alive > last)
				grew = true;
			last = first.alive;
		}
		Assert.isFalse(grew, "no new one is made");
		Assert.isTrue(first.alive > 0, "some still in the air a tenth of a second on: " + first.alive);
		// the line holds again before they are out: a new one from nothing, beside them
		torch.setParameter("lit", true);
		final second = torch.particlesOn("top")[0];
		Assert.isTrue(second != first, "a line that holds again begins again");
		Assert.equals(0, second.alive, "from nothing");
		Assert.equals(top, first.parent, "beside the ones still in the air");
		for (i in 0...15)
			scene.syncOnly(0.1);
		Assert.equals(0, first.alive);
		Assert.isNull(first.parent, "taken away when the last has ended");
		Assert.equals(top, second.parent);
		Assert.isTrue(second.alive > 0);
		// one line has one set running out: an older one goes when the next starts
		torch.setParameter("lit", false);
		torch.setParameter("lit", true);
		final third = torch.particlesOn("top")[0];
		for (i in 0...5)
			scene.syncOnly(0.1);
		torch.setParameter("lit", false);
		Assert.isNull(second.parent, "the older of two goes at once");
		Assert.equals(top, third.parent);

		// a trail
		torch.setParameter("swing", true);
		final trail = trailsOn(top)[0];
		for (i in 0...5) {
			torch.x += 1;
			scene.syncOnly(0.05);
		}
		torch.setParameter("swing", false);
		Assert.equals(0, trailsOn(top).length, "its line holds no more");
		Assert.equals(scene, trail.getScene(), "the ribbon is left to run out");
		final at = trail.getAbsPos().tx;
		near(5, at, "where its point was");
		torch.x += 10;
		scene.syncOnly(0.05);
		// (what holds it is asked: Heaps' trail writes over its own place while it works its ribbon out)
		near(at, trail.parent.getAbsPos().tx, "and it grows no more: it stays there as its thing goes on");
		Assert.isFalse(trail.parent == top);
		torch.setParameter("swing", true);
		final again = trailsOn(top)[0];
		Assert.isTrue(again != null && again != trail, "a line that holds again has a ribbon of its own");
		Assert.equals(0, @:privateAccess again.points.length, "begun from nothing");
		for (i in 0...10)
			scene.syncOnly(0.05);
		Assert.isNull(trail.getScene(), "gone when its time is over");
		Assert.equals(1, trailsOn(scene).length, "one ribbon in the scene: the one whose line holds");
		Assert.equals(top, again.parent);

		// what is running out goes with a thing that leaves its scene
		torch.setParameter("lit", true);
		final lastSet = torch.particlesOn("top")[0];
		for (i in 0...5)
			scene.syncOnly(0.1);
		torch.setParameter("lit", false);
		torch.setParameter("swing", false);
		Assert.equals(top, lastSet.parent);
		Assert.equals(scene, again.getScene(), "a ribbon and pieces running out");
		torch.remove();
		Assert.isNull(lastSet.parent, "the pieces go with the thing");
		Assert.isNull(again.getScene(), "and the ribbon left under the scene");
		Assert.equals(0, trailsOn(scene).length);
		scene.addChild(torch);
		torch.setParameter("swing", true);
		final again = trailsOn(top)[0];

		// a thing that is in no scene has nothing to run out for
		torch.remove();
		final loose = torch.particlesOn("top").length;
		torch.setParameter("lit", true);
		final fourth = torch.particlesOn("top")[0];
		torch.setParameter("lit", false);
		Assert.isNull(fourth.parent, "out of a scene they are taken away at once");
		torch.setParameter("swing", false);
		Assert.isNull(again.parent);
		Assert.equals(0, loose);
	}

	@Test
	public function testWhatParticlesRefuse():Void {
		Assert.stringContains("unknown line \"wind\" in a particles3d", parseError("#a particles3d { wind: 2 }"));
		Assert.stringContains("3D pieces do not have yet", parseError("#a particles3d { forceFields: [] }"));
		Assert.stringContains("unknown emit \"line\"", parseError("#a particles3d { emit: line(2) }"));
		Assert.stringContains("emit box with 1 numbers", parseError("#a particles3d { emit: box(2) }"));
		Assert.stringContains("given twice", parseError("#a particles3d { count: 2 count: 3 }"));
		Assert.stringContains("takes three numbers", parseError("#a particles3d { gravity: 2 }"));
		Assert.stringContains("requires a #name", parseError("particles3d { count: 2 }"));
		Assert.stringContains("is not a number of pieces", errorOf(() -> builderOf("#a particles3d { count: 0 }").buildParticles3D("a")));
		Assert.stringContains("is no direction", errorOf(() -> builderOf("#a particles3d { direction: 0, 0, 0 }").buildParticles3D("a")));
		Assert.stringContains("is not a particles3d", errorOf(() -> builderOf(SET).buildParticles3D("dusk")));
		Assert.stringContains("particles: ", errorOf(() -> builderOf("#a programmable3d() { model: 'knight' point h: 0, 0, 0 particles h: nope }").buildProgrammable3D("a")));
		Assert.stringContains("no point \"tip\"", parseError("#a programmable3d() { model: 'a' point h: 0, 0, 0 beam h: tip }"));
		Assert.stringContains("expected alpha, blend, color, duration, end, fog, width", parseError("#a programmable3d() { model: 'a' point h: 0, 0, 0 trail h: length: 2 }"));
		Assert.stringContains("buildParticles3D", errorOf(() -> builderOf(SPARKS).buildWithParameters("sparks", new Map())));
	}

	// ---- a hot reload ----

	static inline final LIVE = "test-live3d";

	static inline final LIVE_A = "
		#dusk look() {
			ambient: #404040
			background: #102030
		}
		#shot camera() {
			rig: orbit, target: 0, 0, 0, distance: 6, tilt: 0, turn: 0
		}
		#puff particles3d {
			count: 5
			maxLife: 1
		}
		#crate programmable3d(team:color=#C08040, mode:[a, b]=a, gone:int=0) {
			model: box(1, 1, 1), color: $team
			point top: 0, 0, 1
			point side: 1, 0, 0
			particles top: puff
		}
		#menu scene(team:color=#3060C0) {
			look: dusk
			camera: shot
			one: crate(team => $team): 1, 0, 0
		}
	";

	static inline final LIVE_B = "
		#dusk look() {
			ambient: #808080
			background: #203040
		}
		#shot camera() {
			rig: orbit, target: 0, 0, 0, distance: 9, tilt: 0, turn: 0
		}
		#puff particles3d {
			count: 9
			maxLife: 2
		}
		#crate programmable3d(team:color=#C08040, mode:[a]=a) {
			model: sphere(0.5), color: $team
			point top: 0, 0, 2
			particles top: puff
		}
		#menu scene(team:color=#3060C0) {
			look: dusk
			camera: shot
			one: crate(team => $team): 4, 0, 0
			two: crate(): 0, 4, 0
		}
	";

	// ---- a hot reload ----

	/** A scene as one that has been drawn: what is in it knows it is in a scene. */
	static function drawnScene():h3d.scene.Scene {
		final s3d = new h3d.scene.Scene();
		@:privateAccess s3d.onAdd();
		return s3d;
	}

	@Test
	public function testAThingIsReadAgainFromItsFile():Void {
		final a = builderOf(LIVE_A, LIVE);
		final b = builderOf(LIVE_B, LIVE);
		final crate = a.buildProgrammable3D("crate", ["team" => 0x102030, "mode" => "b", "gone" => 3]);
		final top = crate.point("top");
		final marker = new h3d.scene.Object(top);
		final before = crate.model;
		var told = 0;
		crate.addRebuildListener(() -> told++);

		Assert.isTrue(crate.reloadFrom(b));
		Assert.isTrue(crate.model != before && before.parent == null, "its model is made again");
		Assert.isTrue(crate == crate.model.parent && crate.getChildAt(0) == crate.model, "and is its first child still");
		Assert.isTrue(Std.isOfType(crate.model, h3d.scene.Mesh) || crate.model.numChildren > 0);
		Assert.isTrue(top == crate.point("top"), "a point is the same object");
		Assert.isTrue(top == marker.parent, "with what the game put on it");
		near(2, top.z, "where the file says now");
		Assert.isFalse(crate.hasPoint("side"), "a point no longer written goes");
		Assert.equals(0x102030, crate.getParameter("team"), "a parameter given is kept");
		Assert.isNull(crate.getParameter("mode"), "an enum's value the file no longer has is left out");
		Assert.isNull(crate.getParameter("gone"), "and a parameter it no longer has");
		Assert.equals("16,32,48", rgb(crate.model.getMaterials()[0].color.toVector()), "read with what it was given");
		Assert.equals(1, crate.particlesOn("top").length);
		Assert.equals(9, @:privateAccess crate.particlesOn("top")[0].count, "what is on it is made from the file as it is now");
		Assert.equals(1, told, "who listens for a rebuild is told");
		Assert.isFalse(crate.reloadFrom(b), "read from this file already: nothing to do");

		// a file that no longer has it, or has it wrong: left as it was
		final model = crate.model;
		Assert.stringContains("not found", errorOf(() -> crate.reloadFrom(builderOf("#other programmable3d() { model: box(1, 1, 1) }", LIVE))));
		Assert.isTrue(model == crate.model, "its block gone: nothing touched");
		Assert.stringContains("no model", errorOf(() -> crate.reloadFrom(builderOf("#crate programmable3d() { model: 'nowhere' }", LIVE))));
		Assert.isTrue(crate == crate.model.parent, "refused when built: put back as it was");
		Assert.isTrue(top == crate.point("top"));
		crate.setParameter("team", 0x00FF00);
		Assert.equals("0,255,0", rgb(crate.model.getMaterials()[0].color.toVector()), "and its parameters set as before");
	}

	@Test
	public function testAReloadRefusedLeavesAPointWithWhatWasOnIt():Void {
		final crate = builderOf(LIVE_A, LIVE).buildProgrammable3D("crate");
		final side = crate.point("side");
		final marker = new h3d.scene.Object(side);
		// the file no longer writes the point, and a line of it is refused once its points are read
		final wrong = builderOf("#crate programmable3d() { model: box(1, 1, 1) point top: 0, 0, 1 point extra: 0, 1, 0 scale: 0 }", LIVE);
		Assert.stringContains("is not a size", errorOf(() -> crate.reloadFrom(wrong)));
		Assert.isTrue(crate.hasPoint("side") && side == crate.point("side"), "the point it had, not another of its name");
		Assert.isTrue(marker.parent == side && side.parent == crate, "with what the game put on it");
		Assert.isFalse(crate.hasPoint("extra"), "and no point of the file that was refused");
	}

	@Test
	public function testAThingDisposedFreesWhatIsDrawnForWhatItHolds():Void {
		// never in a scene, as one built to be measured: what is attached to it is not told it has left one
		final builder = builderOf(PAINTED + "
			#squad programmable3d() { model: box(1, 1, 1) point hand: 0, 0, 1 attach hand: hero(look => marked) }
		");
		final apart = builder.buildProgrammable3D("squad");
		final held = Std.downcast(apart.attachments("hand")[0], Programmable3D);
		final picture = held.model.getObjectByName("knightMesh").getMaterials()[0].texture;
		Assert.isTrue(picture != null && !picture.isDisposed(), "sanity: drawn for the thing in its hand");
		apart.dispose();
		Assert.isTrue(picture.isDisposed(), "freed with the thing that holds it");
	}

	@Test
	public function testATrailRunningOutOfAThingWithASizeKeepsItsTurnAlone():Void {
		final builder = builderOf("
			#torch programmable3d(swing:bool=false) {
				model: box(1, 1, 1)
				point top: 0, 0, 1
				@(swing => true) trail top: duration: 0.4, width: 0.3
			}
		");
		final scene = drawnScene();
		final torch = builder.buildProgrammable3D("torch");
		scene.addChild(torch);
		torch.setScale(2);
		torch.setRotation(0, 0, Math.PI / 2);
		torch.setParameter("swing", true);
		final trail = torch.point("top").findAll(t -> Std.downcast(t, h3d.scene.Trail))[0];
		for (i in 0...3) {
			torch.x += 1;
			scene.syncOnly(0.05);
		}
		torch.setParameter("swing", false);
		final hold = trail.parent;
		Assert.isFalse(hold == torch.point("top"), "sanity: left to run out");
		final q = hold.getRotationQuat();
		near(1, Math.sqrt(q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w), "what holds it is turned, and not sized or skewed by the thing's size", 1e-3);
		final m = hold.getAbsPos();
		near(0, m._11, "a quarter turn round z, as its point was", 1e-3);
		near(1, m._12, null, 1e-3);
		torch.remove();
	}

	#if MULTIANIM_DEV
	// the list of what is in use is a dev build's, as the hot reload is
	@Test
	public function testASceneIsReadAgainInPlace():Void {
		final a = builderOf(LIVE_A, LIVE);
		final b = builderOf(LIVE_B, LIVE);
		final scene = a.buildScene3D("menu", ["team" => 0x00FF00]);
		final s3d = drawnScene();
		scene.addTo(s3d);
		scene.update(0.016, s3d.camera);
		final root = scene.root;
		final one = scene.programmable("one");
		final look = scene.look;
		Assert.isTrue(bh.multianim.Live3D.isListed(scene), "a scene under a Heaps scene that is drawn is listed");
		Assert.isTrue(bh.multianim.Live3D.isListed(one) && bh.multianim.Live3D.isListed(look) && bh.multianim.Live3D.isListed(scene.camera));
		Assert.isTrue(bh.multianim.Live3D.isListed(one.particlesOn("top")[0]));

		final done = bh.multianim.Live3D.builderReplaced(LIVE, b);
		Assert.isTrue(done.indexOf("scene:menu") >= 0, "the scene is read again: " + done.join(", "));
		Assert.isTrue(done.indexOf("programmable3d:crate") < 0, "its things with it, not once more on their own: " + done.join(", "));
		Assert.isTrue(root == scene.root && s3d == root.parent, "its root stays where it was");
		Assert.isTrue(scene.programmable("one") != one && one.parent == null, "its things are made again");
		Assert.isFalse(bh.multianim.Live3D.isListed(one));
		near(4, scene.programmable("one").x, "where the file stands them now");
		Assert.notNull(scene.programmable("two"), "a thing the file has now");
		Assert.equals(0x00FF00, scene.getParameter("team"), "the scene's parameters are kept");
		Assert.equals(0x00FF00, scene.programmable("one").getParameter("team"));
		Assert.isTrue(scene.look != look && !bh.multianim.Live3D.isListed(look), "its look is made again");
		Assert.equals(0x808080, scene.look.ambient);
		scene.update(0.016, s3d.camera);
		near(9, s3d.camera.pos.x, "and its camera");
		Assert.equals(0, bh.multianim.Live3D.builderReplaced(LIVE, b).length, "read from this file already");

		scene.remove();
		Assert.isFalse(bh.multianim.Live3D.isListed(scene), "taken out, no longer listed");
		Assert.isFalse(bh.multianim.Live3D.isListed(scene.programmable("one")));
	}
	#end

	#if MULTIANIM_DEV
	// the list of what is in use is a dev build's, as the hot reload is
	@Test
	public function testWhatAGameBuiltIsReadAgainInPlace():Void {
		final a = builderOf(LIVE_A, LIVE);
		final b = builderOf(LIVE_B, LIVE);
		final s3d = drawnScene();
		final look = a.buildLook3D("dusk");
		look.applyTo(s3d);
		final rig = a.buildCamera3D("shot");
		rig.update(0.016, s3d.camera);
		final puff = a.buildParticles3D("puff");
		s3d.addChild(puff);
		final crate = a.buildProgrammable3D("crate");
		s3d.addChild(crate);
		final apart = a.buildProgrammable3D("crate");
		Assert.isFalse(bh.multianim.Live3D.isListed(apart), "a thing in no scene is not listed");
		for (i in 0...5)
			puff.advance(0.5);
		Assert.isTrue(puff.alive > 0);

		final done = bh.multianim.Live3D.builderReplaced(LIVE, b);
		for (label in ["look:dusk", "camera:shot", "particles3d:puff", "programmable3d:crate"])
			Assert.isTrue(done.indexOf(label) >= 0, label + " is read again: " + done.join(", "));
		Assert.equals(0x808080, look.ambient);
		near(9, rig.distance);
		Assert.equals(9, @:privateAccess puff.count);
		Assert.equals(0, puff.alive, "particles begin again with the recipe as it is now");
		Assert.equals(1, puff.numChildren, "with one object of pieces");
		for (i in 0...8)
			puff.advance(0.5);
		// how many are alive at one moment is by chance (each waits a random time to begin again): only the most is sure
		Assert.isTrue(puff.alive > 0 && puff.alive <= 9, "nine at most now: " + puff.alive);
		Assert.isFalse(crate.hasPoint("side"));
		Assert.isTrue(@:privateAccess apart.builder == a, "what is in no scene stays as it was built");

		// a file that has only some of them: the rest stay as they were and are said
		final failed:Array<String> = [];
		final less = builderOf("#dusk look() { ambient: #111111 } #puff particles3d { count: 0 }", LIVE);
		final some = bh.multianim.Live3D.builderReplaced(LIVE, less, (label, e) -> failed.push(label + ": " + Std.string(e)));
		Assert.equals("look:dusk", some.join(", "));
		Assert.equals(0x111111, look.ambient);
		// the camera, the thing, and the particles: the game's own and the ones on the thing
		Assert.equals(4, failed.length, failed.join(" | "));
		Assert.isTrue(failed.join(" | ").indexOf("particles3d:puff: ") >= 0 && failed.join(" | ").indexOf("is not a number of pieces") > 0, failed.join(" | "));
		Assert.equals(9, @:privateAccess puff.count, "a recipe refused: the pieces as they were");
		Assert.equals(1, puff.numChildren);
		puff.advance(0.1);
		near(9, rig.distance);
		// with no one to tell, the first error is thrown once the rest is read
		Assert.stringContains("not found", errorOf(() -> bh.multianim.Live3D.builderReplaced(LIVE, builderOf("#dusk look() { ambient: #222222 }", LIVE))));
		Assert.equals(0x222222, look.ambient);
		Assert.equals(0, bh.multianim.Live3D.builderReplaced("another.manim", b).length, "another file's reload reaches none of them");

		crate.remove();
		puff.remove();
		look.removeFrom(s3d);
		Assert.isFalse(bh.multianim.Live3D.isListed(crate) || bh.multianim.Live3D.isListed(puff) || bh.multianim.Live3D.isListed(look));
		// a camera is listed while it is updated
		Assert.isTrue(bh.multianim.Live3D.isListed(rig));
		@:privateAccess rig.updatedAt = hxd.Timer.frameCount - bh.multianim.Live3D.CAMERA_FRAMES - 1;
		bh.multianim.Live3D.builderReplaced("another.manim", b);
		Assert.isFalse(bh.multianim.Live3D.isListed(rig), "not updated for a while: dropped");
		rig.update(0.016, s3d.camera);
		Assert.isTrue(bh.multianim.Live3D.isListed(rig), "and back with its next update");
		@:privateAccess rig.updatedAt = hxd.Timer.frameCount - bh.multianim.Live3D.CAMERA_FRAMES - 1;
		bh.multianim.Live3D.builderReplaced("another.manim", b);
	}
	#end

	#if MULTIANIM_DEV
	// the list of what is in use is a dev build's, as the hot reload is
	@Test
	public function testAViewsSceneIsReadAgainInPlace():Void {
		final builder = builderOf(SET);
		final result = builder.buildWithParameters("screen", new Map(), null, null, true);
		final view = result.getView3D("backdrop");
		final scene = view.scene;
		// drawn once: its scene knows it is one
		@:privateAccess view.s3d.onAdd();
		Assert.isTrue(bh.multianim.Live3D.isListed(scene));
		final moved = builderOf(StringTools.replace(SET, "knight(team => $team): 1, 2, 0", "knight(team => $team): 7, 2, 0"));
		// (other tests' cameras of this file's name may be listed still: what they say is not this test's)
		Assert.isTrue(bh.multianim.Live3D.builderReplaced("test-scene3d", moved, (label, e) -> {}).indexOf("scene:menu") >= 0);
		Assert.isTrue(scene == view.scene && view.s3d == scene.root.parent, "the same scene, in the view still");
		near(7, scene.programmable("hero").x, "read from the file as it is now");
		result.setParameter("w", 32);
		Assert.isTrue(scene == view.scene, "a parameter of the screen leaves the scene it shows");
		Assert.equals(32, view.viewWidth);
		// a view out of its screen: its scene leaves with it, and nothing in it is read again
		@:privateAccess view.onRemove();
		Assert.isFalse(bh.multianim.Live3D.isListed(scene));
		view.dispose();
	}
	#end

	@Test
	public function testWhatParticlesHaveWhenNothingIsWritten():Void {
		// as a 2D particles has it (bh.base.Particles.ParticleGroup), but the two in units of the world
		final plain = builderOf("#plain particles3d { }").buildParticles3D("plain");
		final group = new bh.base.Particles.ParticleGroup("g", new bh.base.Particles(), []);
		@:privateAccess {
			Assert.equals(group.nparts, plain.count, "count");
			Assert.equals(100, plain.count);
			Assert.equals(group.emitLoop, plain.loop, "loop");
			Assert.isTrue(plain.loop);
			Assert.equals(group.isRelative, plain.relative, "relative");
			Assert.isTrue(plain.relative);
			near(group.life, plain.life, "maxLife");
			near(group.lifeRand, plain.lifeRandom, "lifeRandom");
			near(group.sizeRand, plain.sizeRandom, "sizeRandom");
			near(group.speedRand, plain.speedRandom, "speedRandom");
			near(group.fadeIn, plain.fadeIn, "fadeIn");
			near(0.2, plain.fadeIn);
			near(group.fadeOut, plain.fadeOut, "fadeOut");
			near(group.fadePower, plain.fadePower, "fadePower");
			near(group.emitSync, plain.emitSync, "emitSync");
			near(group.emitDelay, plain.emitDelay, "emitDelay");
			near(group.rotInit, plain.rotationInitial, "rotationInitial");
			near(group.rotSpeed, plain.rotationSpeed, "rotationSpeed");
			near(group.rotSpeedRand, plain.rotationSpeedRandom, "rotationSpeedRandom");
			near(group.gravity, Math.abs(plain.gx) + Math.abs(plain.gy) + Math.abs(plain.gz), "gravity");
			Assert.isTrue(group.blendMode == h2d.BlendMode.Alpha && plain.parts.material.blendMode == h3d.mat.BlendMode.Alpha, "blendMode");
			Assert.equals("point", plain.emitShape);
			// 3D's own: units of the world, where 2D's are the picture's size and pixels a second
			near(0.2, plain.size, "size");
			near(1, plain.speed, "speed");
		}
	}

	// ---- a point on the game's ground, a picture along a beam ----

	@Test
	public function testAPointLiesOnTheGamesGround():Void {
		final builder = builderOf("
			#unit programmable3d(far:bool=false) {
				model: box(1, 1, 1)
				point shadow: ground, 1, 0, 0.5
				point top: 0, 0, 2
				@(far => true) point shadow: ground
			}
		");
		final unit = builder.buildProgrammable3D("unit");
		final shadow = unit.point("shadow");
		unit.setPosition(10, 20, 3);
		// no ground given: where it is written, flat
		unit.layOnGround();
		near(1, shadow.x);
		near(0.5, shadow.z);
		near(3.5, shadow.getAbsPos().tz);

		// a slope rising along x: half as high as far, facing (-1, 0, 2)
		final root5 = Math.sqrt(5);
		final asked:Array<String> = [];
		Programmable3D.worldGround = (x, y, normal) -> {
			asked.push(x + "," + y);
			normal.set(-1, 0, 2);
			return x / 2;
		};
		unit.layOnGround();
		var at = shadow.getAbsPos();
		Assert.equals("11,20", asked[0], "asked about the place under where it is written");
		near(11 - 0.5 / root5, at.tx, "half a unit off the ground, the way the ground faces");
		near(20, at.ty);
		near(5.5 + 1 / root5, at.tz, "at the ground's height there, not the thing's");
		near(-1 / root5, at._31, "its up is the ground's");
		near(2 / root5, at._33);
		near(2 / root5, at._11, "its x the way the thing's is, along the ground");
		near(1 / root5, at._13);
		near(2, unit.point("top").z, "a point not written ground stays");
		near(5, unit.point("top").getAbsPos().tz);

		// the thing turned and twice its size: the point with it
		unit.setScale(2);
		unit.setRotation(0, 0, Math.PI / 2);
		unit.layOnGround();
		at = shadow.getAbsPos();
		near(10 - 1 / root5, at.tx, "under (1, 0) of the thing, which is (10, 22) of the world now");
		near(22, at.ty);
		near(5 + 2 / root5, at.tz);
		near(0, at._11, "its x the thing's, twice the size");
		near(2, at._12);

		// a thing's own ground over the world's; flat ground leaves the normal
		unit.ground = (x, y, normal) -> 7;
		unit.layOnGround();
		at = shadow.getAbsPos();
		near(7 + 1, at.tz);
		near(2, at._33, "flat: straight up");

		// its line read again (a parameter): under the thing's middle now
		unit.setParameter("far", true);
		unit.layOnGround();
		at = shadow.getAbsPos();
		near(10, at.tx);
		near(20, at.ty);
		near(7, at.tz);

		// the ground taken away: where it is written again
		unit.ground = null;
		Programmable3D.worldGround = null;
		unit.layOnGround();
		near(0, shadow.x);
		near(0, shadow.z);
		near(1, shadow.scaleX);
		near(3, shadow.getAbsPos().tz);

		Assert.stringContains("rotate", parseError("#a programmable3d() { model: 'a' point s: ground, 1, 0, 0, tilt: 2 }"));
	}

	@Test
	public function testABeamIsLaidInTheFrameItsEndsAreSet():Void {
		final source = "
			#ray programmable3d() {
				model: box(1, 1, 1)
				point a: 0, 0, 0
				point b: 4, 0, 0
				beam a: b, pixelWidth: 10, texture: 'beam.png', scroll: 0.5
			}
		";
		final ray = builderOf(source).buildProgrammable3D("ray");
		final s3d = drawnScene();
		s3d.addChild(ray);
		final camera = s3d.camera;
		camera.pos.set(2, -10, 0);
		camera.target.set(2, 0, 0);
		camera.update();
		final beam:Beam3D = cast ray.getObjectByName("beam");
		final picture = beam.ribbon;
		@:privateAccess ray.syncRec(s3d.ctx);
		Assert.isTrue(picture.visible, "there on its first frame");
		near(4, picture.getAbsPos()._11, "from end to end");
		// an end moves: the picture is there in that frame, and moved on once
		ray.point("b").setPosition(8, 0, 0);
		s3d.setElapsedTime(1);
		@:privateAccess s3d.ctx.frame++;
		@:privateAccess ray.syncRec(s3d.ctx);
		near(8, picture.getAbsPos()._11, "not a frame behind");
		near(0.5, beam.moved, "its picture moved on by one frame's time");
		ray.remove();

		// a beam's picture is a file the block needs
		final needs = bh.multianim.ManimNeeds.ManimNeedsTools.needsOf(bh.multianim.MacroManimParser.parseFile("version: 1.0\n"
			+ StringTools.replace(source, "'", '"'), "test", null));
		Assert.isTrue(needs.tiles.indexOf("beam.png") >= 0, "listed among its files: " + needs.tiles);
	}

	@Test
	public function testAPictureAlongABeam():Void {
		final builder = builderOf("
			#ray programmable3d(lit:bool=true, rate:float=0.5) {
				model: box(1, 1, 1)
				point a: 0, 0, 0
				point b: 4, 0, 0
				@(lit => true) beam a: b, pixelWidth: 10, texture: 'beam.png', every: 2, scroll: $rate, color: #FF8040, alpha: 0.5, blend: add
				@(lit => false) beam a: b, pixelWidth: 3, fullSizeAt: 5
			}
		");
		final ray = builder.buildProgrammable3D("ray");
		final s3d = drawnScene();
		s3d.addChild(ray);
		final camera = s3d.camera;
		camera.pos.set(2, -10, 0);
		camera.target.set(2, 0, 0);
		camera.fovY = 90;
		camera.update();
		final beam:Beam3D = cast ray.getObjectByName("beam");
		Assert.notNull(beam.texture);
		Assert.isTrue(beam.texture.wrap == h3d.mat.Data.Wrap.Repeat, "its picture is repeated along it");
		final picture = beam.ribbon;
		Assert.notNull(picture);
		// what a frame does: the ends from the points, then the picture laid for the camera
		@:privateAccess ray.syncRec(s3d.ctx);
		beam.place(camera, 100, 1.0);
		Assert.isTrue(picture.visible);
		var at = picture.getAbsPos();
		near(0, at.tx, "from its first end");
		near(4, at._11, "its length to its second");
		// 10 pixels of a view 100 high, 10 away at 90 degrees: 20 units top to bottom, so 2 units wide
		near(2, Math.sqrt(at._21 * at._21 + at._22 * at._22 + at._23 * at._23), "as wide as its pixels are there", 0.001);
		near(2, Math.abs(at._23), "across the way to the camera", 0.001);
		final uv = @:privateAccess beam.along;
		near(2, uv.uvScale.x, "once every 2 units along 4");
		near(0.5, beam.moved, "moved on by its scroll");
		near(-0.5, uv.uvDelta.x);
		beam.place(camera, 100, 1.0);
		near(0, beam.moved, "and round again");
		Assert.isTrue(picture.material.blendMode == h3d.mat.BlendMode.Add);
		near(0.5, picture.material.color.a);
		Assert.equals("255,128,64", rgb(picture.material.color.toVector()));
		ray.setParameter("rate", -0.25);
		beam.place(camera, 100, 1.0);
		near(0.75, beam.moved, "a scroll under 0 goes back");
		// seen from its end: nothing to lay
		camera.pos.set(-10, 0, 0);
		camera.update();
		beam.place(camera, 100, 0);
		Assert.isFalse(picture.visible);

		// the other line: plain, its width by the distance
		ray.setParameter("lit", false);
		final plain:Beam3D = cast ray.getObjectByName("beam");
		Assert.isTrue(plain != beam && beam.parent == null);
		Assert.isNull(plain.ribbon);
		near(5, plain.fullSizeAt);
		camera.pos.set(2, -10, 0);
		camera.update();
		@:privateAccess ray.syncRec(s3d.ctx);
		plain.place(camera, 100, 0);
		Assert.isTrue(@:privateAccess plain.x2 == 4);
		ray.remove();

		Assert.stringContains("is of a picture along the beam", parseError("#a programmable3d() { model: 'a' point h: 0, 0, 0 point t: 1, 0, 0 beam h: t, scroll: 2 }"));
		Assert.stringContains("not both", parseError("#a programmable3d() { model: 'a' point h: 0, 0, 0 point t: 1, 0, 0 beam h: t, texture: 'b.png', repeat: 2, every: 1 }"));
		Assert.stringContains("a piece of a sheet",
			errorOf(() -> builderOf("#a programmable3d() { model: 'knight' point h: 0, 0, 0 point t: 1, 0, 0 beam h: t, texture: 'piece.png' }").buildProgrammable3D("a")));
		Assert.stringContains("is not a number of times",
			errorOf(() -> builderOf("#a programmable3d() { model: 'knight' point h: 0, 0, 0 point t: 1, 0, 0 beam h: t, texture: 'beam.png', repeat: 0 }").buildProgrammable3D("a")));
	}

	/** The pictures a view's scene keeps for what it draws on the way (its shadow's maps) that are still held. */
	static function keptBy(view:bh.ui.View3D):Int {
		var held = 0;
		for (t in @:privateAccess view.s3d.ctx.textures.cache)
			if (t != null && @:privateAccess t.t != null)
				held++;
		return held;
	}

	static inline final PICK = "
		#shot camera() {
			rig: orbit, target: 0, 0, 0, distance: 10, tilt: 0, turn: 0, fov: 50
		}
		#ball programmable3d(status:[normal, hover, pressed]=normal, extra:bool=false) {
			model: box(1, 1, 1)
			interactive(sphere(1), 'ball', autoStatus => 'status')
			@(extra => true) interactive(sphere(0.2), 'dot'): 0, 0, 3
		}
		#cube programmable3d() {
			model: box(1, 1, 1)
			interactive(sphere(1), 'cube')
		}
		#plain programmable3d() {
			model: box(1, 1, 1)
		}
		#pick scene(which:[ball, cube]=ball) {
			camera: shot
			@(which => ball) hero: ball(): 0, 0, 0
			@(which => cube) hero: cube(): 0, 0, 0
			prop: plain(): 0, 3, 0
		}
		#page programmable(open:bool=true) {
			@(open => true) #backdrop view3d('pick', width: 200, height: 100): 0, 0
			interactive(20, 10, 'close'): 180, 90
		}
		#card programmable() {
			#face model3d(cube(), size: 40): 50, 50
		}
	";

	/** The wrappers of a screen that wrap this object: one, or it would get every event twice. */
	static function wrappersOf(screen:bh.test.UITestHarness.UITestScreen, object:bh.base.MAObject):Int {
		var n = 0;
		for (w in @:privateAccess screen.interactiveWrappers)
			if (w.interactive == object)
				n++;
		return n;
	}

	@Test
	public function testAScreenGetsAViewsInteractivesWithItsResult():Void {
		final builder = builderOf(PICK);
		final built = builder.buildWithParameters("page", new Map(), null, null, true);
		final screen = new bh.test.UITestHarness.UITestScreen();
		screen.getSceneRoot().addChild(built.object);
		screen.addInteractives(built, "menu");
		Assert.notNull(screen.getInteractive("menu.close"));
		Assert.notNull(screen.getInteractive("menu.ball"), "what the view's scene shows takes the pointer with the rest of the screen: nobody registers it by hand");

		final view = built.getView3D("backdrop");
		final scene = view.scene;
		view.s3d.camera.screenRatio = 2;
		scene.update(0, view.s3d.camera);
		view.s3d.camera.update();
		view.pointer.refresh();
		final controller = screen.getController();
		function wrap(kind:hxd.Event.EventKind, x:Float, y:Float):bh.ui.controllers.UIController.EventWrapper {
			return {sourceEvent: new hxd.Event(kind), mousePoint: new h2d.col.Point(x, y), scene: null, pointer: bh.ui.controllers.UIController.Pointer.mouse};
		}
		function move(x:Float, y:Float) controller.handleMove(new h2d.col.Point(x, y), wrap(EMove, x, y));
		function events():Array<String> {
			final out:Array<String> = [];
			for (e in screen.recordedEvents) {
				switch e.event {
					case UIInteractiveEvent(inner, id, _, _): out.push(Type.enumConstructor(inner) + " " + id);
					default:
				}
			}
			screen.clearEvents();
			return out;
		}
		move(100, 50);
		Assert.same(["UIEntering menu.ball"], events());
		final ball = scene.programmable("hero");
		Assert.equals("hover", ball.getParameter("status"), "autoStatus sets the thing's own parameter, not the screen's programmable's");
		move(2, 2);
		Assert.equals("normal", ball.getParameter("status"));
		events();

		// a line of the thing that starts to hold
		ball.setParameter("extra", true);
		Assert.notNull(screen.getInteractive("menu.dot"), "a line that starts to hold is the screen's at once");
		ball.setParameter("extra", false);
		Assert.isNull(screen.getInteractive("menu.dot"));

		// the scene swaps the thing: the screen has the one shown now
		scene.setParameter("which", "cube");
		Assert.isNull(screen.getInteractive("menu.ball"), "a thing the scene shows no more is not the screen's");
		Assert.notNull(screen.getInteractive("menu.cube"), "and the one in its place is");
		scene.setParameter("which", "ball");
		Assert.notNull(screen.getInteractive("menu.ball"));
		Assert.isNull(screen.getInteractive("menu.cube"));
		final again = scene.programmable("hero");
		view.pointer.refresh();
		move(100, 50);
		Assert.equals("hover", again.getParameter("status"), "the thing made again is the one that is driven");
		move(2, 2);

		// code that registers a thing by hand, as before the view did: it is not the screen's twice
		final byHand = view.pointer.addThing(again);
		screen.addInteractives(byHand, "hand");
		final object = byHand.getInteractives()[0];
		Assert.equals(1, wrappersOf(screen, object), "one wrapper for it");
		Assert.notNull(screen.getInteractive("hand.ball"));
		Assert.isNull(screen.getInteractive("menu.ball"), "under the name it was given by hand, and not with the result too");

		// the view hidden by its line: its things are not the screen's
		scene.setParameter("which", "cube");
		Assert.notNull(screen.getInteractive("menu.cube"));
		built.setParameter("open", false);
		Assert.isNull(screen.getInteractive("menu.cube"), "a view that is not shown gives nothing");
		Assert.notNull(screen.getInteractive("menu.close"));
		built.setParameter("open", true);
		Assert.notNull(screen.getInteractive("menu.cube"));

		// a model3d of a programmable3d: its lines too
		final card = builder.buildWithParameters("card", new Map(), null, null, true);
		screen.getSceneRoot().addChild(card.object);
		screen.addInteractives(card, "card");
		Assert.notNull(screen.getInteractive("card.cube"), "a model3d's thing takes the pointer with its result");
	}

	@Test
	public function testAViewMadeInCodeIsGivenToAScreenItself():Void {
		final builder = builderOf(PICK);
		final screen = new bh.test.UITestHarness.UITestScreen();
		final view = new bh.ui.View3D(200, 100, screen.getSceneRoot());
		Assert.equals(0, view.getInteractives().length);
		screen.addInteractives(view, "v");
		// a scene shown after: the screen is told
		final scene = builder.buildScene3D("pick");
		view.show(scene);
		Assert.notNull(screen.getInteractive("v.ball"), "its scene's things");
		Assert.equals(1, view.getInteractives().length, "a thing with no interactive line gives none");
		// a thing of the game's own
		final cube = builder.buildProgrammable3D("cube");
		view.add(cube);
		Assert.notNull(screen.getInteractive("v.cube"), "and the things added to it");
		view.removeThing(cube);
		Assert.isNull(screen.getInteractive("v.cube"));
		view.show(null);
		Assert.isNull(screen.getInteractive("v.ball"));
		// its parameters are its scene's
		view.show(scene);
		Assert.isTrue(view.hasParameter("which"));
		Assert.isFalse(view.hasParameter("nothing"));
		view.setParameter("which", "cube");
		Assert.notNull(screen.getInteractive("v.cube"));
		view.dispose();
	}

	@Test
	public function testAViewDisposedHearsItsThingsNoMore():Void {
		final builder = builderOf(PICK);
		final screen = new bh.test.UITestHarness.UITestScreen();
		final view = new bh.ui.View3D(200, 100, screen.getSceneRoot());
		screen.addInteractives(view, "v");
		// a thing of the game's own, which goes on when the view is gone
		final ball = builder.buildProgrammable3D("ball");
		view.add(ball);
		Assert.notNull(screen.getInteractive("v.ball"), "sanity: the view's thing is the screen's");
		var told = 0;
		view.addRebuildListener(() -> told++);
		view.dispose();
		ball.setParameter("extra", true);
		Assert.equals(0, told, "a view that is gone tells no one of a thing it showed");
		Assert.isNull(screen.getInteractive("v.dot"), "and gives its screen nothing more");
		Assert.equals(0, @:privateAccess ball.rebuildListeners.length, "nothing of the view is left on the thing");
	}

	@Test
	public function testALookRefusedByASceneGoesOnForTheOthers():Void {
		final look = builderOf(SET).buildLook3D("dusk");
		final lit = new h3d.scene.Scene();
		look.applyTo(lit);
		// a scene lit another way than by Heaps' forward lights: a look is not for it
		final other = new h3d.scene.Scene();
		other.lightSystem = new h3d.scene.LightSystem();
		Assert.stringContains("forward lights", errorOf(() -> look.applyTo(other)));
		Assert.equals(0, other.numChildren, "nothing of the look is left in the scene that refused it");
		Assert.equals("", errorOf(() -> look.setParameter("time", "night")), "and the look goes on for the scene it lights");
		Assert.equals("128,160,256", rgb(look.sunOf(lit).color), "by its parameters");
		look.removeFrom(lit);
	}

	static inline final NESTED = "
		#shot camera() {
			rig: orbit, target: 0, 0, 0, distance: 10, tilt: 0, turn: 0, fov: 50
		}
		#ball programmable3d(extra:bool=false) {
			model: box(1, 1, 1)
			interactive(sphere(1), 'ball')
			@(extra => true) interactive(sphere(0.2), 'dot'): 0, 0, 3
		}
		#pick scene(two:bool=false) {
			camera: shot
			hero: ball(): 0, 0, 0
			@(two => true) other: ball(extra => true): 3, 0, 0
		}
		#inner programmable() {
			#v view3d('pick', width: 100, height: 100): 0, 0
		}
		#viaStatic programmable() {
			staticRef(inner): 0, 0
		}
		#viaDynamic programmable() {
			dynamicRef(viaStatic): 0, 0
		}
		#viaSwitch programmable(m:[x, y]=x) {
			@switch(m) {
				x: #v view3d('pick', width: 100, height: 100): 0, 0;
				y: point: 0, 0;
			}
		}
		#viaRepeat programmable(n:int=1) {
			repeatable($i, step($n, dx: 100)) {
				view3d('pick', width: 100, height: 100): 0, 0
			}
		}
	";

	static function viewsUnder(o:h2d.Object, ?out:Array<bh.ui.View3D>):Array<bh.ui.View3D> {
		final found = out != null ? out : [];
		final view = Std.downcast(o, bh.ui.View3D);
		if (view != null)
			found.push(view);
		for (i in 0...o.numChildren)
			viewsUnder(o.getChildAt(i), found);
		return found;
	}

	@Test
	public function testAViewInsideARefAnArmOrARepeatTellsItsScreen():Void {
		final builder = builderOf(NESTED);
		for (name in ["inner", "viaStatic", "viaDynamic", "viaSwitch", "viaRepeat"]) {
			final built = builder.buildWithParameters(name, new Map(), null, null, true);
			final screen = new bh.test.UITestHarness.UITestScreen();
			screen.getSceneRoot().addChild(built.object);
			screen.addInteractives(built, "menu");
			var told = 0;
			built.addRebuildListener(() -> told++);
			Assert.notNull(screen.getInteractive("menu.ball"), name + ": the view's thing is the screen's");
			var view = viewsUnder(built.object)[0];

			// a line of the thing that starts to hold
			view.scene.programmable("hero").setParameter("extra", true);
			Assert.equals(1, told, name + ": the result's listeners are told once");
			Assert.notNull(screen.getInteractive("menu.dot"), name + ": a line that starts to hold is the screen's at once");
			view.scene.programmable("hero").setParameter("extra", false);
			Assert.equals(2, told, name);
			Assert.isNull(screen.getInteractive("menu.dot"), name + ": and gone when it holds no more");

			// the scene shows a second thing
			view.scene.setParameter("two", true);
			Assert.equals(3, told, name + ": told of a thing the scene starts to show");
			Assert.notNull(screen.getInteractive("menu.dot"), name);
			view.scene.setParameter("two", false);
			Assert.isNull(screen.getInteractive("menu.dot"), name);

			if (name == "viaSwitch") {
				// the arm away and back: the view made again tells as the first did
				built.setParameter("m", "y");
				Assert.isNull(screen.getInteractive("menu.ball"), "the arm away takes the view's things with it");
				built.setParameter("m", "x");
				Assert.notNull(screen.getInteractive("menu.ball"));
				view = viewsUnder(built.object)[0];
				told = 0;
				view.scene.programmable("hero").setParameter("extra", true);
				Assert.equals(1, told, "the view of an arm built again tells too");
				Assert.notNull(screen.getInteractive("menu.dot"));
			}
			if (name == "viaRepeat") {
				// one more turn of the repeat: its view tells as the first does
				built.setParameter("n", 2);
				final views = viewsUnder(built.object);
				Assert.equals(2, views.length);
				told = 0;
				views[1].scene.programmable("hero").setParameter("extra", true);
				Assert.equals(1, told, "the view of a repeat built again tells too");
				Assert.notNull(screen.getInteractive("menu.dot"));
			}
			built.object.remove();
		}
	}

	@Test
	public function testCopiesOfAThingThatShareAnIdAreWarnedOf():Void {
		final builder = builderOf("
			#shot camera() {
				rig: orbit, target: 0, 0, 0, distance: 10, tilt: 0, turn: 0, fov: 50
			}
			#lever programmable3d(status:[normal, hover, pressed]=normal) {
				model: box(1, 1, 1)
				interactive(bounds, 'base', autoStatus => 'status')
				interactive(sphere(0.2), 'base', autoStatus => 'status'): 0, 0, 1
			}
			#named programmable3d(id:string='x', status:[normal, hover, pressed]=normal) {
				model: box(1, 1, 1)
				interactive(bounds, $id, autoStatus => 'status')
			}
			#levers scene(two:bool=false) {
				camera: shot
				a: lever(): 0, -2, 0
				@(two => true) b: lever(): 0, 2, 0
			}
			#apart scene() {
				camera: shot
				a: named(id => 'a'): 0, -2, 0
				b: named(id => 'b'): 0, 2, 0
			}
			#page programmable() {
				#v view3d('levers', width: 200, height: 100): 0, 0
			}
			#apartPage programmable() {
				#v view3d('apart', width: 200, height: 100): 0, 0
			}
		");
		function warningsOf(fn:Void -> Void):Array<String> {
			final said:Array<String> = [];
			final before = bh.ui.UIRichInteractiveHelper.warn;
			bh.ui.UIRichInteractiveHelper.warn = message -> said.push(message);
			try {
				fn();
			} catch (e:Dynamic) {
				bh.ui.UIRichInteractiveHelper.warn = before;
				throw e;
			}
			bh.ui.UIRichInteractiveHelper.warn = before;
			return said;
		}
		final built = builder.buildWithParameters("page", new Map(), null, null, true);
		final screen = new bh.test.UITestHarness.UITestScreen();
		screen.getSceneRoot().addChild(built.object);
		var said = warningsOf(() -> screen.addInteractives(built, "menu"));
		Assert.equals(0, said.length, "two shapes of one thing with one id are that thing's: " + said.join(" | "));
		final view = built.getView3D("v");
		final a = view.scene.programmable("a");
		// its second copy appears
		said = warningsOf(() -> view.scene.setParameter("two", true));
		Assert.equals(1, said.length, "a second copy with the same id is warned of");
		if (said.length > 0)
			Assert.isTrue(said[0].indexOf("menu.base") >= 0, said[0]);
		final helper = screen.getAutoInteractiveHelper();
		Assert.notNull(helper);
		if (helper != null) {
			final bound = Std.downcast(helper.getSource("menu.base"), bh.ui.UIInteractives3D.UIInteractives3DSource);
			Assert.notNull(bound);
			if (bound != null)
				Assert.equals(a, bound.thing, "the first copy keeps the binding");
		}
		said = warningsOf(() -> {
			view.scene.setParameter("two", false);
			view.scene.setParameter("two", true);
		});
		Assert.equals(0, said.length, "once for an id");

		// the id from a parameter: each copy its own
		final apart = builder.buildWithParameters("apartPage", new Map(), null, null, true);
		final apartScreen = new bh.test.UITestHarness.UITestScreen();
		apartScreen.getSceneRoot().addChild(apart.object);
		said = warningsOf(() -> apartScreen.addInteractives(apart, "menu"));
		Assert.equals(0, said.length, said.join(" | "));
		Assert.notNull(apartScreen.getInteractive("menu.a"));
		Assert.notNull(apartScreen.getInteractive("menu.b"));
	}

	@Test
	public function testAViewIsAWorldApartFromTheGames():Void {
		final builder = builderOf("
			#unit programmable3d() {
				model: box(1, 1, 1)
				point shadow: ground, 1, 0, 0.5
			}
			#stand scene() {
				hero: unit(): 0, 0, 0
			}
		");
		Programmable3D.worldGround = (x, y, normal) -> 5;
		// in the game's own scene: on the game's ground
		final s3d = new h3d.scene.Scene();
		final unit = builder.buildProgrammable3D("unit");
		s3d.addChild(unit);
		unit.layOnGround();
		near(5.5, unit.point("shadow").getAbsPos().tz);
		// a portrait in a view is not: nobody asked for the game's hills under it
		final s2d = new h2d.Scene();
		final view = new bh.ui.View3D(32, 32, s2d);
		final portrait = builder.buildProgrammable3D("unit");
		view.add(portrait);
		portrait.layOnGround();
		near(0.5, portrait.point("shadow").getAbsPos().tz, "where it is written: a view's things are not on the game's ground");
		// a view's own ground, when it is given one
		view.ground = (x, y, normal) -> 2;
		portrait.layOnGround();
		near(2.5, portrait.point("shadow").getAbsPos().tz, "on the view's ground");
		// a scene shown in it: the view's, then its own over that, then a thing's own over both
		final stand = builder.buildScene3D("stand");
		view.show(stand);
		final hero = stand.programmable("hero");
		hero.layOnGround();
		near(2.5, hero.point("shadow").getAbsPos().tz, "a scene's things are on its view's ground");
		stand.ground = (x, y, normal) -> 3;
		hero.layOnGround();
		near(3.5, hero.point("shadow").getAbsPos().tz, "on the scene's own when it has one");
		portrait.layOnGround();
		near(2.5, portrait.point("shadow").getAbsPos().tz, "which is its things' alone");
		hero.ground = (x, y, normal) -> 9;
		hero.layOnGround();
		near(9.5, hero.point("shadow").getAbsPos().tz, "a thing's own ground is over them all");
		hero.ground = null;
		stand.ground = null;
		view.ground = null;
		hero.layOnGround();
		near(0.5, hero.point("shadow").getAbsPos().tz, "with none given, a view's scene has no ground");
		// the game's ground for a view that asks for it
		view.ground = Programmable3D.worldGround;
		hero.layOnGround();
		near(5.5, hero.point("shadow").getAbsPos().tz);

		// a scene in the game's own scene: the game's ground, or the scene's
		final yard = builder.buildScene3D("stand");
		yard.addTo(s3d);
		final guard = yard.programmable("hero");
		guard.layOnGround();
		near(5.5, guard.point("shadow").getAbsPos().tz, "a scene in the game's world is on the game's ground");
		yard.ground = (x, y, normal) -> 1;
		guard.layOnGround();
		near(1.5, guard.point("shadow").getAbsPos().tz);
		unit.layOnGround();
		near(5.5, unit.point("shadow").getAbsPos().tz, "the scene's ground is not the game's other things'");
		Programmable3D.worldGround = null;
		view.dispose();
	}

	@Test
	public function testAViewOutOfItsScreenKeepsNoShadowMaps():Void {
		final builder = builderOf(SET);
		final s2d = new h2d.Scene();
		final view = new bh.ui.View3D(64, 48, s2d);
		// its look has `shadows: 2048`
		view.show(builder.buildScene3D("menu"));
		s2d.syncOnly(0.016);
		final maps = @:privateAccess view.s3d.ctx.textures.cache.copy();
		Assert.isTrue(keptBy(view) > 0, "its shadow is drawn into maps of the view's own");
		view.remove();
		var left = 0;
		for (t in maps)
			if (t != null && @:privateAccess t.t != null)
				left++;
		Assert.equals(0, left, "out of its screen, a view holds none of them: a screen of views that is gone would keep them all");
		Assert.equals(0, keptBy(view));
		// and back in its screen it is drawn as before
		s2d.addChild(view);
		s2d.syncOnly(0.016);
		Assert.isTrue(keptBy(view) > 0, "made again when the view is back");
		view.dispose();
	}

	@Test
	public function testAViewsPictureIsNeverUnderTheScreensPixels():Void {
		final builder = builderOf(SET);
		final s2d = new h2d.Scene();
		final view = new bh.ui.View3D(1280, 720, s2d);
		view.show(builder.buildScene3D("bare"));
		// the screen's own pixels for one of the 2D scene's
		final zoom = s2d.viewportScaleX;
		inline function rested():h3d.mat.Texture {
			for (i in 0...3)
				s2d.syncOnly(0.016);
			return @:privateAccess view.picture;
		}
		function sized(scale:Float, times:Float, what:String):Void {
			view.setScale(scale / zoom);
			final p = rested();
			Assert.equals(Math.round(1280 * times), p.width, what + ": " + p.width + " by " + p.height);
			Assert.equals(Math.round(720 * times), p.height, what + ": " + p.width + " by " + p.height);
		}
		Assert.equals(4096, view.maxPicture);
		sized(1, 2, "twice its pixels, which fits whole");
		sized(1.5, 3, "and at one and a half times the size");
		sized(2, 2, "at twice the size its real pixels: twice those does not fit, and nothing between is taken");
		sized(3, 3, "its real pixels still");
		sized(4, 3.2, "only a view whose real pixels pass the largest picture is drawn smaller");
		view.sharpness = 1;
		sized(1, 1, "a sharpness of 1 is the pixels it covers");
		view.sharpness = 0.5;
		sized(1, 0.5, "and one a game set under 1 is the game's to have");
		view.dispose();
	}

	// ---- what a thing gains after it is in a view, and many put back in their scene ----

	static inline final LATE = "
		#bar programmable() {
			bitmap(generated(color(4, 4, #FFFFFF))): 0, 0
		}
		#unit programmable3d() {
			model: box(1, 1, 1)
			point head: 0, 0, 1
			pin head: bar()
		}
		#squad programmable3d(extra:bool=false) {
			model: box(1, 1, 1)
			point side: 3, 0, 0
			@(extra => true) attach side: unit()
		}
	";

	static inline final LATE_CLICKABLE = "
		#squad programmable3d() {
			model: box(1, 1, 1)
			interactive(sphere(1), 'ball')
		}
	";

	@Test
	public function testAViewKeepsThePinsAThingGainsAfterItWasAdded():Void {
		final builder = builderOf(LATE, "late-view");
		final squad = builder.buildProgrammable3D("squad");
		final listening = @:privateAccess squad.rebuildListeners.length;
		final view = new bh.ui.View3D(100, 100);
		view.add(squad);
		view.add(squad);
		Assert.isFalse(squad.hasPins(), "sanity: nothing pinned when it is added");
		squad.setParameter("extra", true);
		view.pins.refresh();
		Assert.equals(1, squad.pinsNow().length, "sanity: what is attached now has a pin");
		Assert.equals(1, view.pins.numChildren, "the view keeps the pin of what was attached after the thing was added");
		squad.setParameter("extra", false);
		view.pins.refresh();
		Assert.equals(0, view.pins.numChildren, "and it is gone with what it was on");
		view.removeThing(squad);
		Assert.equals(listening, @:privateAccess squad.rebuildListeners.length, "a thing taken out of the view is listened to no more");

		// a thing shown alone, at a size in pixels
		final alone = builder.buildProgrammable3D("squad");
		final model = new bh.ui.ModelView3D();
		model.setThing(alone);
		alone.setParameter("extra", true);
		model.pins.refresh();
		Assert.equals(1, model.pins.numChildren, "a model3d's thing too");
		model.setThing(null);
		Assert.equals(listening, @:privateAccess alone.rebuildListeners.length);
		model.dispose();

		view.add(squad);
		view.dispose();
		Assert.equals(listening, @:privateAccess squad.rebuildListeners.length, "nor is one of a view that is gone");
	}

	@Test
	public function testAViewKeepsThePinsAThingOfItsSceneGainsByItself():Void {
		final builder = builderOf(LATE + "
			#camp scene() {
				lead: squad(): 0, 0, 0
			}
		", "late-scene");
		final scene = builder.buildScene3D("camp");
		final lead = scene.programmable("lead");
		Assert.notNull(lead);
		final listening = @:privateAccess lead.rebuildListeners.length;
		final view = new bh.ui.View3D(100, 100);
		view.show(scene);
		Assert.isFalse(lead.hasPins(), "sanity: nothing pinned when the scene is shown");
		// the thing's own parameter, set by the game: the scene is not read again
		lead.setParameter("extra", true);
		view.pins.refresh();
		Assert.equals(1, lead.pinsNow().length, "sanity: what is attached now has a pin");
		Assert.equals(1, view.pins.numChildren, "the view keeps the pin a thing of its scene gained");
		view.show(null);
		Assert.equals(listening, @:privateAccess lead.rebuildListeners.length, "a scene shown no more is listened to no more");
		view.dispose();
	}

	@Test
	public function testAViewGivesThePointerTheInteractivesAThingGainsWhenItIsReadAgain():Void {
		final plain = builderOf(LATE, "late-view");
		final clickable = builderOf(LATE_CLICKABLE, "late-view");
		final squad = plain.buildProgrammable3D("squad");
		final view = new bh.ui.View3D(100, 100);
		var told = 0;
		view.addRebuildListener(() -> told++);
		view.add(squad);
		Assert.equals(0, view.getInteractives().length, "sanity: no interactive line yet");
		squad.reloadFrom(clickable);
		Assert.isTrue(squad.hasInteractives(), "sanity: the block read again has one");
		Assert.equals(1, view.getInteractives().length, "the view gives the pointer the line the thing has now");
		Assert.equals(1, told, "and says so once, for a screen to take it");
		squad.reloadFrom(plain);
		Assert.equals(0, view.getInteractives().length, "a block with the line no more gives none");
		view.dispose();
	}

	@Test
	public function testManyPutBackInTheirSceneAreDrawnAgain():Void {
		final s3d = drawnScene();
		final many = bh.multianim.Many3D.of(Shapes3D.make("box", [1, 1, 1], 0xFFFFFF), s3d);
		many.add(0, 0, 0);
		s3d.camera.pos.set(0, -4, 0);
		s3d.camera.target.set(0, 0, 0);
		final engine = h3d.Engine.getCurrent();
		final into = new h3d.mat.Texture(16, 16, [Target]);
		into.depthBuffer = new h3d.mat.Texture(16, 16, Depth24Stencil8);
		function drawn():Bool {
			engine.pushTarget(into);
			engine.clear(0xFF000000, 1);
			s3d.render(engine);
			engine.popTarget();
			return (into.capturePixels().getPixel(8, 8) & 0xFFFFFF) != 0;
		}
		Assert.isTrue(drawn(), "sanity: the box is drawn");
		many.remove();
		Assert.isFalse(drawn(), "sanity: out of the scene it is not");
		s3d.addChild(many);
		Assert.isTrue(drawn(), "put back where it was, with nothing moved, it is drawn again");
		Assert.isTrue(drawn(), "and in the frames after");
		many.remove();
		into.depthBuffer.dispose();
		into.dispose();
	}
}

/** A view that counts the times its scene is drawn. */
private class CountedView3D extends bh.ui.View3D {
	public var drawn = 0;

	override function beforeDraw(dt:Float):Void {
		drawn++;
	}
}
