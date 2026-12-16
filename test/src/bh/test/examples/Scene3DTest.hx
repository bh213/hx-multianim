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
		final root = new h3d.scene.Object();
		root.name = name;
		final mesh = new h3d.scene.Mesh(cube, root);
		mesh.name = name + "Mesh";
		final blade = new h3d.scene.Mesh(cube, root);
		blade.name = "Blade";
		blade.material.name = "Steel";
		return root;
	}

	function builderOf(source:String, file:String = "test-scene3d"):MultiAnimBuilder {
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
		return MultiAnimBuilder.load(byte.ByteData.ofString("version: 1.0\n" + StringTools.replace(source, "'", '"')), loader, file);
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
		Assert.isFalse(sky.material.mainPass.enableLights, "the sky is not lit, so no fog is on it");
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
		Assert.equals(0xFF000000, view.background);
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

		Assert.stringContains("plain numbers", parseError("#a programmable3d(s:float=1) { model: box(1, $s, 1) }"));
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
	public function testAnOutlineIsASecondPass():Void {
		final hero = builderOf(PAINTED).buildProgrammable3D("hero");
		final body = hero.model.getObjectByName("knightMesh").getMaterials()[0];
		Assert.equals(1, body.getPasses().filter(p -> p.name == "default").length);
		hero.setParameter("lined", true);
		final passes = body.getPasses().filter(p -> p.name == "default");
		Assert.equals(2, passes.length, "the model drawn once more");
		final outline = passes[1].getShader(h3d.shader.Outline);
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
	public function testWhatAMaterialRefuses():Void {
		Assert.stringContains("unknown blend \"glow\"", parseError("#a programmable3d() { model: 'a' material: blend: glow }"));
		Assert.stringContains("expected alpha, blend, color, shadows, texture, unlit", parseError("#a programmable3d() { model: 'a' material: shiny: yes }"));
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
			@(named => true) pin head: bar(value => 7), near: 5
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
		near(0.5, tag.object.scaleX, "near: its own size at that distance, smaller farther");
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
			@(swing => true) beam hand: tip, width: 3, color: #FF4040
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
		Assert.isFalse(sparkMaterial.mainPass.enableLights, "pieces have their own colours: no light, no fog");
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
		near(3, beam.width);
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
		Assert.stringContains("expected alpha, blend, color, duration, end, width", parseError("#a programmable3d() { model: 'a' point h: 0, 0, 0 trail h: length: 2 }"));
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
	public function testAPictureAlongABeam():Void {
		final builder = builderOf("
			#ray programmable3d(lit:bool=true, rate:float=0.5) {
				model: box(1, 1, 1)
				point a: 0, 0, 0
				point b: 4, 0, 0
				@(lit => true) beam a: b, width: 10, texture: 'beam.png', every: 2, scroll: $rate, color: #FF8040, alpha: 0.5, blend: add
				@(lit => false) beam a: b, width: 3, near: 5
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
		near(5, plain.near);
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
}
