package bh.test.examples;

import bh.base.Model3D;
import bh.multianim.Look3D;
import bh.multianim.MultiAnimBuilder;
import bh.multianim.Programmable3D;
import utest.Assert;

/**
 * A `look`'s fog on what is not lit: the things a `.manim` file draws with no light (an `unlit`
 * material, particles, a beam, a trail, an outline) are as far in the fog as what is lit, `fog: no`
 * keeps one out of it, and what a game draws itself with no light stays as it is. Read from the
 * pixels: a thing in the middle of a small picture, so many units from the camera.
 */
class Fog3DTest extends BuilderTestBase {
	static inline final MIST = 0x204060;

	// the light from everywhere is white and there is no sun, so what is lit shows its own colour too
	static inline final SET = "
		#mist look(on:bool=true) {
			ambient: #FFFFFF
			shadows: none
			@(on => true) fog: #204060, from: 0, to: 20
		}
		#lit programmable3d(fog:bool=true, blend:[none, alpha, add]=none, a:float=1) {
			model: box(1, 8, 8), color: #C08040
			material: fog: $fog, blend: $blend, alpha: $a
		}
		#plain programmable3d() {
			model: box(1, 8, 8), color: #C08040
		}
		#unlit programmable3d(fog:bool=true, blend:[none, alpha, add]=none, a:float=1) {
			model: box(1, 8, 8), color: #C08040
			material: unlit: yes, fog: $fog, blend: $blend, alpha: $a
		}
		#sign programmable3d(glow:bool=true) {
			model: box(1, 8, 8), color: #C08040
			@(glow => true) material: unlit: yes, fog: no
		}
		#ray programmable3d(fog:bool=true, pic:bool=false) {
			model: box(0.001, 0.001, 0.001)
			point a: 0, -8, 0
			point b: 0, 8, 0
			@(pic => false) beam a: b, pixelWidth: 12, color: #C08040, fog: $fog
			@(pic => true) beam a: b, pixelWidth: 12, color: #C08040, texture: 'white.png', fog: $fog
		}
		#tail programmable3d(fog:bool=true) {
			model: box(0.001, 0.001, 0.001)
			point tip: 0, 0, 0
			trail tip: duration: 1000, width: 6, end: 6, color: #C08040, fog: $fog
		}
		#ring programmable3d(fog:bool=true, solid:bool=false) {
			model: sphere(1), color: #000000
			material: fog: $fog
			shader outline(color: #C08040, size: 1.5)
		}
		#hurt programmable3d() {
			model: sphere(1), color: #000000
			material: unlit: yes
			shader flash(color: #00FF00, amount: 1)
			shader outline(color: #C08040, size: 1.5)
		}
		#dots particles3d { count: 60  loop: no  emitSync: 1  maxLife: 100  size: 6  speed: 0  fadeIn: 0  fadeOut: 1  tiles: file('white.png')  blendMode: none }
		#seen particles3d { count: 60  loop: no  emitSync: 1  maxLife: 100  size: 6  speed: 0  fadeIn: 0  fadeOut: 1  tiles: file('white.png')  blendMode: none  fog: no }
		#sparks programmable3d(kind:[dots, seen]=dots) {
			model: box(0.001, 0.001, 0.001)
			point p: 0, 0, 0
			@(kind => dots) particles p: dots
			@(kind => seen) particles p: seen
		}
		#carrier programmable3d() {
			model: box(0.001, 0.001, 0.001)
			point p: 0, 0, 0
			attach p: model('lamp')
		}
		#place scene() {
			model('lamp'): 0, 0, 0
		}
	";

	/** A model whose file says it is not lit. */
	static function lamp():h3d.scene.Object {
		final root = new h3d.scene.Object();
		final mesh = bh.multianim.Shapes3D.make("box", [1, 8, 8], 0xC08040, root);
		mesh.material.mainPass.enableLights = false;
		return root;
	}

	static function builderOf(source:String):MultiAnimBuilder {
		final loader = TestResourceLoader.createLoader(false);
		loader.loadModelImpl = file -> new Model3D(file, lamp, n -> null, () -> []);
		final tileOf = loader.loadTileImpl;
		loader.loadTileImpl = file -> file == "white.png" ? h2d.Tile.fromTexture(h3d.mat.Texture.fromColor(0xFFFFFF)) : tileOf(file);
		return MultiAnimBuilder.load(byte.ByteData.ofString("version: 1.0\n" + StringTools.replace(source, "'", '"')), loader, "test-fog3d");
	}

	static function withArgs(pairs:Array<Dynamic>):Map<String, Dynamic> {
		final out = new Map<String, Dynamic>();
		var i = 0;
		while (i < pairs.length) {
			out.set(pairs[i], pairs[i + 1]);
			i += 2;
		}
		return out;
	}

	/** A scene with a look on it and a thing in its middle. */
	static function sceneOf(thing:h3d.scene.Object, look:Null<Look3D>):h3d.scene.Scene {
		final s3d = new h3d.scene.Scene();
		s3d.addChild(thing);
		if (look != null)
			look.applyTo(s3d);
		return s3d;
	}

	/** The picture of a scene with the camera `far` units from its middle, over a colour. */
	static function picture(s3d:h3d.scene.Scene, far:Float, back:Int = 0xFF000000, times:Int = 1):hxd.Pixels {
		final engine = h3d.Engine.getCurrent();
		final into = new h3d.mat.Texture(16, 16, [Target]);
		into.depthBuffer = new h3d.mat.Texture(16, 16, h3d.mat.Data.TextureFormat.Depth24Stencil8);
		s3d.camera.target.set(0, 0, 0);
		s3d.camera.pos.set(far, 0, 0);
		s3d.camera.zNear = 0.1;
		s3d.camera.zFar = 500;
		for (i in 0...times) {
			s3d.setElapsedTime(0.01);
			engine.pushTarget(into);
			engine.clear(back, 1);
			s3d.render(engine);
			engine.popTarget();
		}
		final p = into.capturePixels();
		into.depthBuffer.dispose();
		into.dispose();
		return p;
	}

	static function middle(s3d:h3d.scene.Scene, far:Float, back:Int = 0xFF000000, times:Int = 1):Int {
		return picture(s3d, far, back, times).getPixel(8, 8) & 0xFFFFFF;
	}

	static function mixed(a:Int, b:Int, t:Float):Int {
		inline function part(shift:Int):Int
			return Math.round(((a >> shift) & 0xFF) * (1 - t) + ((b >> shift) & 0xFF) * t) << shift;
		return part(16) | part(8) | part(0);
	}

	static function same(expected:Int, actual:Int, what:String, by:Int = 3):Void {
		var off = 0;
		for (shift in [16, 8, 0])
			off = Std.int(Math.max(off, Math.abs(((expected >> shift) & 0xFF) - ((actual >> shift) & 0xFF))));
		Assert.isTrue(off <= by, what + ": expected #" + StringTools.hex(expected, 6) + ", got #" + StringTools.hex(actual, 6));
	}

	@Test
	public function testWhatIsNotLitIsAsFarInTheFogAsWhatIs():Void {
		final builder = builderOf(SET);
		for (name in ["plain", "lit", "unlit"]) {
			final s3d = sceneOf(builder.buildProgrammable3D(name), builder.buildLook3D("mist"));
			// the box's face is half a unit nearer than its middle
			same(mixed(0xC08040, MIST, 0.25), middle(s3d, 5.5), name + " a quarter in the fog");
			same(mixed(0xC08040, MIST, 0.5), middle(s3d, 10.5), name + " half in it");
			same(MIST, middle(s3d, 30), name + " wholly in it");
			s3d.dispose();
		}
	}

	@Test
	public function testFogNoIsSeenThroughIt():Void {
		final builder = builderOf(SET);
		for (name in ["lit", "unlit"]) {
			final thing = builder.buildProgrammable3D(name, withArgs(["fog", false]));
			final s3d = sceneOf(thing, builder.buildLook3D("mist"));
			same(0xC08040, middle(s3d, 10.5), name + " with fog: no");
			thing.setParameter("fog", true);
			same(mixed(0xC08040, MIST, 0.5), middle(s3d, 10.5), name + " with the fog on it again");
			thing.setParameter("fog", false);
			same(0xC08040, middle(s3d, 30), name + " and off it");
			s3d.dispose();
		}
		// a line that no longer holds takes what it said of the fog with it
		final sign = builder.buildProgrammable3D("sign");
		final s3d = sceneOf(sign, builder.buildLook3D("mist"));
		same(0xC08040, middle(s3d, 10.5), "a sign that glows");
		sign.setParameter("glow", false);
		same(mixed(0xC08040, MIST, 0.5), middle(s3d, 10.5), "and one that does not");
		Assert.isNull(sign.model.getMaterials()[0].mainPass.getShader(FogMark3D), "what is lit needs no mark");
		s3d.dispose();
	}

	@Test
	public function testWhatGlowsFadesToNothing():Void {
		final builder = builderOf(SET);
		for (name in ["lit", "unlit"]) {
			final s3d = sceneOf(builder.buildProgrammable3D(name, withArgs(["blend", "add"])), builder.buildLook3D("mist"));
			same(0x101010 + 0x604020, middle(s3d, 10.5, 0xFF101010), name + " half as bright half way");
			same(0x101010, middle(s3d, 30, 0xFF101010), name + " adds nothing, wholly in the fog: not the fog's colour");
			s3d.dispose();
			final veil = sceneOf(builder.buildProgrammable3D(name, withArgs(["blend", "alpha", "a", 0.5])), builder.buildLook3D("mist"));
			same(mixed(0xFFFFFF, MIST, 0.5), middle(veil, 30, 0xFFFFFFFF), name + " see-through stays as see-through, in the fog's colour");
			veil.dispose();
		}
	}

	@Test
	public function testEveryWayOfPuttingAPixelOverThePicture():Void {
		final builder = builderOf(SET);
		final back = 0xFF6080A0;
		final modes:Array<h3d.mat.BlendMode> = [Add, SoftAdd, Multiply, AlphaMultiply, Erase, Screen, Sub, Max, Min];
		for (mode in modes) {
			final mesh = bh.multianim.Shapes3D.make("box", [1, 8, 8], 0xC08040);
			mesh.material.mainPass.enableLights = false;
			mesh.material.blendMode = mode;
			FogMark3D.put(mesh.material.mainPass, true);
			final s3d = sceneOf(mesh, builder.buildLook3D("mist"));
			same(back & 0xFFFFFF, middle(s3d, 30, back), mode.getName() + " wholly in the fog leaves what is behind it as it is");
			s3d.dispose();
		}
		// its alpha is in its colour already: nothing of it is seen where it is not, and the fog where it is
		final mesh = bh.multianim.Shapes3D.make("box", [1, 8, 8], 0xC08040);
		mesh.material.mainPass.enableLights = false;
		mesh.material.blendMode = AlphaAdd;
		mesh.material.color.a = 0.5;
		FogMark3D.put(mesh.material.mainPass, true);
		final s3d = sceneOf(mesh, builder.buildLook3D("mist"));
		same(mixed(back & 0xFFFFFF, MIST, 0.5), middle(s3d, 30, back), "AlphaAdd");
		s3d.dispose();
	}

	@Test
	public function testBeamsTrailsAndParticles():Void {
		final builder = builderOf(SET);
		final half = mixed(0xC08040, MIST, 0.5);
		for (pic in [false, true]) {
			final ray = builder.buildProgrammable3D("ray", withArgs(["pic", pic]));
			final s3d = sceneOf(ray, builder.buildLook3D("mist"));
			final what = pic ? "a beam with a picture" : "a beam";
			same(half, middle(s3d, 10, 0xFF000000, 2), what);
			ray.setParameter("fog", false);
			same(0xC08040, middle(s3d, 10, 0xFF000000, 2), what + " with fog: no");
			s3d.dispose();
		}
		for (fog in [true, false]) {
			final tail = builder.buildProgrammable3D("tail", withArgs(["fog", fog]));
			final s3d = sceneOf(tail, builder.buildLook3D("mist"));
			// a ribbon lies flat as its point does: turned, its face is to the camera
			tail.setRotation(Math.PI / 2, 0, 0);
			for (i in 0...21) {
				tail.setPosition(0, (i - 10) * 0.4, 0);
				picture(s3d, 10);
			}
			same(fog ? half : 0xC08040, middle(s3d, 10), "a trail" + (fog ? "" : " with fog: no"));
			s3d.dispose();
		}
		for (kind in ["dots", "seen"]) {
			final s3d = sceneOf(builder.buildProgrammable3D("sparks", withArgs(["kind", kind])), builder.buildLook3D("mist"));
			same(kind == "dots" ? mixed(0xFFFFFF, MIST, 0.5) : 0xFFFFFF, middle(s3d, 10, 0xFF000000, 3), "particles: " + kind);
			s3d.dispose();
		}
	}

	@Test
	public function testAPieceIsItsSizeInTheWorld():Void {
		final one = builderOf("#one particles3d { count: 1  loop: no  emitSync: 1  maxLife: 100  size: 1  speed: 0  fadeIn: 0  fadeOut: 1  tiles: file('white.png')  blendMode: none }")
			.buildParticles3D("one");
		final s3d = sceneOf(one, null);
		function lit(far:Float):{rows:Int, cols:Int} {
			final p = picture(s3d, far, 0xFF000000, 3);
			var rows = 0, cols = 0;
			for (i in 0...16) {
				if (p.getPixel(8, i) & 0xFFFFFF != 0)
					rows++;
				if (p.getPixel(i, 8) & 0xFFFFFF != 0)
					cols++;
			}
			return {rows: rows, cols: cols};
		}
		// one unit across, 4 away, seen at 45 degrees: 1 / (2 * 4 * tan(22.5)) of the picture's height, 4.8 of its 16 pixels
		s3d.camera.fovY = 45;
		final wide = lit(4);
		Assert.isTrue(wide.rows >= 4 && wide.rows <= 6, "a unit of the world at 45 degrees: " + wide.rows + " pixels of 16");
		Assert.equals(wide.rows, wide.cols, "as wide as it is high in a square picture, whatever the window's shape");
		// with no perspective, 4 units of the world top to bottom: a quarter of the picture
		s3d.camera.orthoBounds = h3d.col.Bounds.fromValues(-2, -2, 0, 4, 4, 100);
		final flat = lit(4);
		Assert.isTrue(flat.rows >= 3 && flat.rows <= 5, "a unit of the world of 4 with no perspective: " + flat.rows + " pixels of 16");
		s3d.dispose();
	}

	/** What was in the shadow map is gone a frame after it is no longer drawn: what is lit does not read it. */
	@Test
	public function testShadowsAreSwitchedOffWhileTheSceneIsDrawn():Void {
		final builder = builderOf(SET + "
			#day look(shade:bool=true) {
				sun: direction(-1, 0, 0), color: #FFFFFF
				ambient: #404040
				@(shade => true) shadows: 256
				@else shadows: none
			}");
		final thing = builder.buildProgrammable3D("plain");
		final look = builder.buildLook3D("day");
		final s3d = sceneOf(thing, look);
		final lit = middle(s3d, 10, 0xFF000000, 3);
		Assert.isTrue(((lit >> 16) & 0xFF) > 0x90, "lit: #" + StringTools.hex(lit, 6));
		look.setParameter("shade", false);
		same(lit, middle(s3d, 10, 0xFF000000, 3), "with shadows: none");
		look.setParameter("shade", true);
		same(lit, middle(s3d, 10, 0xFF000000, 3), "and with them again");
		for (m in thing.getMaterials())
			m.castShadows = false;
		same(lit, middle(s3d, 10, 0xFF000000, 3), "with nothing that casts one");
		s3d.dispose();
	}

	@Test
	public function testAnOutlineGoesWithWhatItIsRound():Void {
		final builder = builderOf(SET);
		final ring = builder.buildProgrammable3D("ring");
		final s3d = sceneOf(ring, null);
		// beside the box, where only the outline is
		function edge(far:Float):Int {
			final p = picture(s3d, far);
			return p.getPixel(8, 8 + beside(s3d, far)) & 0xFFFFFF;
		}
		same(0xC08040, edge(10), "with no look, the outline's colour");
		builder.buildLook3D("mist").applyTo(s3d);
		final fogged = edge(10);
		Assert.isTrue((fogged >> 16) < 0xA0 && (fogged & 0xFF) > 0x46, "in the fog as the box is: #" + StringTools.hex(fogged, 6));
		ring.setParameter("fog", false);
		same(0xC08040, edge(10), "a thing with fog: no has its outline out of it too");
		s3d.dispose();
	}

	@Test
	public function testWhatAModelFileSaysIsNotLitHasTheFog():Void {
		final builder = builderOf(SET);
		final half = mixed(0xC08040, MIST, 0.5);
		final carried = sceneOf(builder.buildProgrammable3D("carrier"), builder.buildLook3D("mist"));
		same(half, middle(carried, 10.5), "a model attached");
		carried.dispose();
		final s3d = new h3d.scene.Scene();
		builder.buildScene3D("place").addTo(s3d);
		builder.buildLook3D("mist").applyTo(s3d);
		same(half, middle(s3d, 10.5), "a model stood in a scene");
		s3d.dispose();
		final many = builder.buildMany3D("unlit");
		many.add(0, 0, 0);
		final crowd = sceneOf(many, builder.buildLook3D("mist"));
		same(half, middle(crowd, 10.5, 0xFF000000, 2), "many drawn together");
		crowd.dispose();
		final seen = builder.buildMany3D("unlit", withArgs(["fog", false]));
		seen.add(0, 0, 0);
		final clear = sceneOf(seen, builder.buildLook3D("mist"));
		same(0xC08040, middle(clear, 10.5, 0xFF000000, 2), "many with fog: no");
		clear.dispose();
		// and its shader lines and its outline, which Heaps' copy of a material leaves behind
		final hurt = builder.buildMany3D("hurt");
		hurt.add(0, 0, 0);
		final lined = sceneOf(hurt, null);
		final p = picture(lined, 10, 0xFF000000, 2);
		same(0x00FF00, p.getPixel(8, 8) & 0xFFFFFF, "many that flash");
		same(0xC08040, p.getPixel(8, 8 + beside(lined, 10)) & 0xFFFFFF, "many with an outline");
		lined.dispose();
	}

	static inline final SHADED = "
		#sunny look(fog:bool=false) {
			sun: direction(0.001, 0, -1)
			ambient: #FFFFFF
			shadows: 1024, color: #000000
			@(fog => true) fog: #204060, from: 0, to: 20
		}
		#post programmable3d() { model: box(1, 8, 8), color: #C08040 }
		#ball programmable3d() {
			model: sphere(1), color: #404040
			shader outline(color: #C08040, size: 1.5)
		}
		#roof programmable3d() { model: box(30, 30, 1) }
	";

	/** A thing in the shadow of a roof over it. */
	static function shaded(builder:MultiAnimBuilder, name:String, look:Look3D):h3d.scene.Scene {
		final s3d = sceneOf(builder.buildProgrammable3D(name), look);
		final roof = builder.buildProgrammable3D("roof");
		roof.setPosition(0, 0, 12);
		s3d.addChild(roof);
		return s3d;
	}

	@Test
	public function testAShadowIsOnWhatIsLitAndNotOnItsOutline():Void {
		final builder = builderOf(SHADED);
		final dark = shaded(builder, "ball", builder.buildLook3D("sunny"));
		final p = picture(dark, 10, 0xFF000000, 2);
		same(0x000000, p.getPixel(8, 8) & 0xFFFFFF, "the ball is in the roof's shadow");
		same(0xC08040, p.getPixel(8, 8 + beside(dark, 10)) & 0xFFFFFF, "its outline is one colour, in the shadow too");
		dark.dispose();
		// and the fog is over both
		final far = shaded(builder, "ball", builder.buildLook3D("sunny", withArgs(["fog", true])));
		final q = picture(far, 10, 0xFF000000, 2);
		// what is seen of it is its far side: a ball of 2.5 met 1.7 beside its middle, 11.6 units away
		same(mixed(0xC08040, MIST, 0.58), q.getPixel(8, 8 + beside(far, 10)) & 0xFFFFFF, "and the fog is on it");
		far.dispose();
	}

	@Test
	public function testTheFogIsOverAShadow():Void {
		final builder = builderOf(SHADED);
		final s3d = shaded(builder, "post", builder.buildLook3D("sunny", withArgs(["fog", true])));
		same(mixed(0x000000, MIST, 0.5), middle(s3d, 10.5, 0xFF000000, 2), "a thing in a shadow is half as dark half way in the fog");
		same(MIST, middle(s3d, 30, 0xFF000000, 2), "and the fog's colour wholly in it, not black");
		s3d.dispose();
	}

	@Test
	public function testAMarkAGamePutsOnAThingStays():Void {
		final builder = builderOf(SET);
		for (name in ["plain", "unlit", "sign"]) {
			final thing = builder.buildProgrammable3D(name, name == "sign" ? withArgs(["glow", false]) : null);
			final s3d = sceneOf(thing, builder.buildLook3D("mist"));
			FogMark3D.put(thing.model.getMaterials()[0].mainPass, false);
			same(0xC08040, middle(s3d, 10.5), name + " kept off it by the game");
			if (name == "sign") {
				// read again: a line that says nothing of the fog leaves what the game said, one that does is over it
				thing.setParameter("glow", true);
				thing.setParameter("glow", false);
				same(mixed(0xC08040, MIST, 0.5), middle(s3d, 10.5), "after a line of its own");
			} else if (name == "unlit") {
				thing.setParameter("a", 0.99);
				thing.setParameter("a", 1);
				same(mixed(0xC08040, MIST, 0.5), middle(s3d, 10.5), "its line says fog: $fog");
			} else {
				@:privateAccess thing.apply();
				same(0xC08040, middle(s3d, 10.5), "and still when its lines are read again");
			}
			s3d.dispose();
		}
	}

	@Test
	public function testManyKeepEveryShaderOfAMaterial():Void {
		// two of one kind, as a game may put
		final mesh = bh.multianim.Shapes3D.make("box", [1, 8, 8], 0xFFFFFF);
		mesh.material.mainPass.enableLights = false;
		for (c in [0xFF8080, 0x80FF80])
			mesh.material.mainPass.addShader(new h3d.shader.ColorMult()).color.setColor(0xFF000000 | c);
		final many = bh.multianim.Many3D.of(mesh);
		many.add(0, 0, 0);
		final s3d = sceneOf(many, null), alone = sceneOf(mesh, null);
		final one = middle(alone, 10, 0xFF000000, 2);
		Assert.isTrue((one & 0xFF) < ((one >> 16) & 0xFF) * 0.6, "both are on the one");
		same(one, middle(s3d, 10, 0xFF000000, 2), "and on the many");
		s3d.dispose();
		alone.dispose();
	}

	@Test
	public function testARendererOfAGamesOwnClassHasTheFog():Void {
		final builder = builderOf(SET);
		final s3d = new h3d.scene.Scene();
		s3d.renderer = new OwnRenderer();
		s3d.addChild(builder.buildProgrammable3D("unlit"));
		builder.buildLook3D("mist").applyTo(s3d);
		same(mixed(0xC08040, MIST, 0.5), middle(s3d, 10.5), "one that draws with Heaps' own pass");
		s3d.dispose();
	}

	/** The pixels from the middle to where only the outline of `ring` is. */
	static function beside(s3d:h3d.scene.Scene, far:Float):Int {
		return Math.round(1.7 * 16 / (2 * far * Math.tan(hxd.Math.degToRad(s3d.camera.fovY) / 2)));
	}

	@Test
	public function testWhatAGameDrawsItselfStaysAsItIs():Void {
		final builder = builderOf(SET);
		final mesh = bh.multianim.Shapes3D.make("box", [1, 8, 8], 0xC08040);
		mesh.material.mainPass.enableLights = false;
		final s3d = sceneOf(mesh, builder.buildLook3D("mist"));
		same(0xC08040, middle(s3d, 30), "a game's own sea, with a fog of its own perhaps");
		FogMark3D.put(mesh.material.mainPass, true);
		same(MIST, middle(s3d, 30), "until it asks");
		FogMark3D.put(mesh.material.mainPass, null);
		same(0xC08040, middle(s3d, 30), "and asks no more");
		s3d.dispose();
	}

	@Test
	public function testTheFogFollowsTheLook():Void {
		final builder = builderOf(SET);
		final look = builder.buildLook3D("mist", withArgs(["on", false]));
		final thing = builder.buildProgrammable3D("unlit");
		final s3d = sceneOf(thing, look);
		final draws = @:privateAccess s3d.renderer.defaultPass;
		Assert.isFalse(Std.isOfType(draws, LookOutput3D), "a look with no fog changes nothing of how a scene is drawn");
		same(0xC08040, middle(s3d, 10.5), "no fog");
		look.setParameter("on", true);
		same(mixed(0xC08040, MIST, 0.5), middle(s3d, 10.5), "fog");
		look.setParameter("on", false);
		same(0xC08040, middle(s3d, 10.5), "none again");
		look.setParameter("on", true);
		look.removeFrom(s3d);
		same(0xC08040, middle(s3d, 10.5), "the look taken off");
		// a thing that goes to another scene has that one's
		final other = sceneOf(new h3d.scene.Object(), look);
		other.addChild(thing);
		same(mixed(0xC08040, MIST, 0.5), middle(other, 10.5), "in a scene with fog");
		// what a game draws with is the game's
		final own = new h3d.scene.Scene();
		final pass = new OwnOutput("default");
		@:privateAccess own.renderer.defaultPass = pass;
		look.applyTo(own);
		Assert.isTrue(pass == @:privateAccess own.renderer.defaultPass);
		s3d.dispose();
		other.dispose();
		own.dispose();
	}

	@Test
	public function testAHotReloadReadsTheFogAgain():Void {
		final thing = builderOf(SET).buildProgrammable3D("unlit");
		final look = builderOf(SET).buildLook3D("mist");
		final s3d = sceneOf(thing, look);
		same(mixed(0xC08040, MIST, 0.5), middle(s3d, 10.5), "as written");
		thing.reloadFrom(builderOf(StringTools.replace(SET, "unlit: yes, fog: $fog", "unlit: yes, fog: no")));
		same(0xC08040, middle(s3d, 10.5), "with the line changed");
		s3d.dispose();
	}

	@Test
	public function testTheSettingIsRefusedWhereItIsNone():Void {
		final wrong = BuilderTestBase.parseExpectingError("#a programmable3d() { model: box(1, 1, 1)\n trail top: fogs: no }");
		Assert.isTrue(wrong != null && wrong.indexOf("fog") >= 0, "the settings a trail has are listed: " + wrong);
		final pin = BuilderTestBase.parseExpectingError("#t programmable() { }\n#a programmable3d() { model: box(1, 1, 1)\n point p: 0, 0, 0\n pin p: t(), fog: no }");
		Assert.isTrue(pin != null && pin.indexOf("fog") >= 0, "a pin is 2D: " + pin);
	}
}

private class OwnOutput extends h3d.pass.Output {}

private class OwnRenderer extends h3d.scene.fwd.Renderer {}
