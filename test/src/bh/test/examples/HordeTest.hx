package bh.test.examples;

import bh.base.Model3D;
import bh.multianim.Horde;
import bh.multianim.HordeMaterials;
import bh.multianim.HordeModels;
import bh.multianim.HordeShaders;
import utest.Assert;

/**
 * Many animated figures of one model in one call (`Horde`), and the models they are drawn from
 * (`HordeModels`). The model is `test/horde/peg.py`'s: a peg 1.8 tall of two joints, with an arm
 * that points where it looks.
 */
class HordeTest extends utest.Test {
	static final LEVELS = ["", ".mid", ".far"];

	// Heaps stops a program whose tests take too long in one frame on a busy machine
	function setup():Void
		hxd.System.timeoutTick();

	static function file(name:String):Model3D
		return Model3D.ofHmd(name, hxd.Res.load("horde/" + name + ".hmd").toModel().toHmd());

	static function models(?options:HordeModelOptions):HordeModels {
		final set = new HordeModels();
		set.add("peg", [for (l in LEVELS) file("peg" + l)], options);
		return set;
	}

	/** A horde in a scene, whose time goes on only by `update`. */
	static function hordeOf(set:HordeModels, ?materials:HordeMaterials):Horde {
		final s3d = new h3d.scene.Scene();
		final horde = new Horde(s3d, set, materials);
		horde.auto = false;
		horde.fade = 0;
		if (Std.isOfType(s3d.lightSystem, h3d.scene.fwd.LightSystem))
			cast(s3d.lightSystem, h3d.scene.fwd.LightSystem).ambientLight.set(1, 1, 1);
		s3d.camera.up.set(0, 1, 0);
		s3d.camera.target.set(0, 0, 0);
		s3d.camera.pos.set(0, 0, 20);
		s3d.camera.fovY = 30;
		s3d.camera.zNear = 1;
		s3d.camera.zFar = 100;
		return horde;
	}

	/** What the horde's scene looks like, 128 by 128, over black, about 10.7 units each way. */
	static function picture(horde:Horde):hxd.Pixels {
		final engine = h3d.Engine.getCurrent();
		final into = new h3d.mat.Texture(128, 128, [Target]);
		into.depthBuffer = new h3d.mat.Texture(128, 128, [Target], Depth24Stencil8);
		final s3d = horde.getScene();
		s3d.camera.screenRatio = 1;
		engine.pushTarget(into);
		engine.clear(0xFF000000, 1);
		s3d.render(engine);
		engine.popTarget();
		// popTarget defers the rebind. Readbacks must not restore a disposed depth buffer.
		@:privateAccess engine.flushTarget();
		final p = into.capturePixels();
		into.depthBuffer.dispose();
		into.dispose();
		return p;
	}

	/** The colour where a point is seen: from above, x to the left and y up. */
	static function at(p:hxd.Pixels, x:Float, y:Float, z:Float = 1.8):Int {
		final scale = 64 / (Math.tan(15 * Math.PI / 180) * (20 - z));
		return p.getPixel(Math.round(64 - x * scale), Math.round(64 - y * scale)) & 0xFFFFFF;
	}

	static function end(horde:Horde):Void {
		final s3d = horde.getScene();
		horde.dispose();
		horde.models.dispose();
		s3d.dispose();
	}

	static function near(a:Int, b:Int, ?why:String, ?pos:haxe.PosInfos):Void {
		var off = 0;
		for (s in [0, 8, 16]) {
			final d = Std.int(Math.abs(((a >> s) & 255) - ((b >> s) & 255)));
			if (d > off)
				off = d;
		}
		Assert.isTrue(off <= 4, (why == null ? "" : why + ": ") + "0x" + StringTools.hex(a, 6) + " beside 0x" + StringTools.hex(b, 6), pos);
	}

	static function errorOf(f:Void->Void):String {
		try {
			f();
		} catch (e) {
			return e.message;
		}
		return "";
	}

	// ---- the models

	public function testAModelIsReadWithItsLevelsAndClips():Void {
		final set = models(), m = set.get("peg");
		Assert.equals(3, m.shapes.length);
		Assert.isTrue(m.shapes[0].triCount() > m.shapes[1].triCount() && m.shapes[1].triCount() > m.shapes[2].triCount());
		Assert.same(["root", "top"], m.jointNames);
		Assert.floatEquals(1.8, m.height, 0.01);
		Assert.same(["idle", "walk", "attack", "hit", "death"], [for (c in m.clips) c.name]);
		Assert.floatEquals(1, m.clip("attack").seconds, 0.001);
		Assert.floatEquals(0.5, m.clip("walk").seconds, 0.001);
		Assert.isTrue(m.clip("walk").loops && m.clip("idle").loops);
		Assert.isFalse(m.clip("attack").loops || m.clip("death").loops);
		Assert.isFalse(m.bothSides);
		// its arm is 0.9 from its middle, and it lies down backwards
		Assert.isTrue(m.reach > 0.9 && m.reach < 3.5, "reach " + m.reach);
		set.dispose();
	}

	public function testThePosesAreTheClips():Void {
		final set = models(), m = set.get("peg");
		final head = new h3d.col.Point(0, 0, 1.8);
		head.transform(m.skinOf(1, m.clip("attack").first + 12, new h3d.Matrix()));
		Assert.floatEquals(0.9, head.x, 0.01);
		Assert.floatEquals(0, head.y, 0.01);
		Assert.floatEquals(0.9, head.z, 0.01);
		// between two frames
		final half = new h3d.col.Point(0, 0, 1.8);
		half.transform(m.skinOf(1, m.clip("attack").first + 6, new h3d.Matrix()));
		final more = new h3d.col.Point(0, 0, 1.8);
		more.transform(m.skinOf(1, m.clip("attack").first + 6.5, new h3d.Matrix()));
		Assert.isTrue(more.x > half.x && more.x < half.x + 0.1);
		set.dispose();
	}

	public function testFacingAndSizeAreTheModels():Void {
		final set = models({facing: 90, size: 2}), m = set.get("peg");
		Assert.floatEquals(3.6, m.height, 0.02);
		// it bends the way it looks, which its file has along x and the options say is along y
		final head = new h3d.col.Point(0, 0, 1.8);
		head.transform(m.skinOf(1, m.clip("attack").first + 12, new h3d.Matrix()));
		Assert.floatEquals(0, head.x, 0.02);
		Assert.floatEquals(-1.8, head.y, 0.02);
		set.dispose();
	}

	public function testAModelWithNoJoints():Void {
		final set = models();
		set.add("post", [file("post")]);
		final m = set.get("post");
		Assert.equals(1, m.clips.length);
		Assert.equals("idle", m.clips[0].name);
		final horde = hordeOf(set);
		final f = horde.add("post");
		f.setPosition(2, 1);
		f.owner = 0xFFFFFF;
		horde.update(3);
		final p = picture(horde);
		Assert.isTrue(at(p, 2.6, 1, 1.5) != 0, "it is drawn");
		Assert.equals(0, at(p, 0, 0));
		end(horde);
	}

	public function testColoursOnThePointsAreAPicture():Void {
		final set = new HordeModels();
		final asked:Array<Int> = [];
		set.add("plain", [file("painted")]);
		set.add("owned", [file("painted")], {
			paint: c -> {
				asked.push(c);
				return c == 0xFF0000 ? 0xFF102030 : 0;
			}
		});
		// a linear 0.216 is half on the screen
		Assert.equals("ff0000 008000", [for (c in asked) StringTools.hex(c, 6).toLowerCase()].join(" "));
		function colours(id:String):Array<Int> {
			final p = set.get(id).texture.capturePixels();
			return [p.getPixel(0, 0), p.getPixel(1, 0)];
		}
		Assert.same([0xFFFF0000, 0xFF008000], colours("plain"));
		Assert.same([0xFF102030, 0x00000000], colours("owned"), "alpha 0 is where the owner's colour goes");
		set.dispose();
	}

	public function testLodValidationAndTextureOwnership():Void {
		final set = new HordeModels(), source = file("peg");
		final borrowed = new h3d.mat.Texture(4, 4);
		final textured = new Model3D("custom", () -> {
			final root = source.makeObject();
			root.getMeshes()[0].material.texture = borrowed;
			return root;
		}, source.loadAnimation, source.animationNames);
		Assert.stringContains("UVs", errorOf(() -> set.add("mixed", [textured, file("painted")])));
		Assert.isFalse(borrowed.isDisposed());
		Assert.isFalse(set.has("mixed"));
		set.add("borrowed", [textured]);
		final palette = set.add("painted", [file("painted"), file("painted")]).texture;
		set.dispose();
		Assert.isFalse(borrowed.isDisposed());
		Assert.isTrue(palette.isDisposed());
		borrowed.dispose();
	}

	#if horde_glb_tests
	public function testGlbColoursWithUVs():Void {
		final set = new HordeModels();
		Assert.stringContains("maximum 256", errorOf(() -> set.addGlb("large", [haxe.Resource.getBytes("tooManyJoints")])));
		final m = set.addGlb("paint", [haxe.Resource.getBytes("paintUV"), haxe.Resource.getBytes("paintUV")]);
		Assert.notNull(m.palette);
		Assert.equals(2, m.shapes.length);
		final h = hordeOf(set);
		h.shadows = false;
		final f = h.add("paint");
		f.size = 3;
		f.hold(0);
		final p = picture(h);
		near(at(p, 1.8, 0, 4.5), 0x008000);
		p.dispose();
		end(h);
	}
	#end

	public function testWhatIsNoModelIsSaid():Void {
		final set = models();
		Assert.stringContains("already", errorOf(() -> set.add("peg", [file("peg")])));
		Assert.stringContains("no file", errorOf(() -> set.add("none", [])));
		Assert.stringContains("there are: peg", errorOf(() -> set.get("wolf")));
		Assert.stringContains("0 meshes", errorOf(() -> set.add("empty", [new Model3D("empty", () -> new h3d.scene.Object(), n -> null, () -> [])])));
		final f = hordeOf(set).add("peg");
		Assert.stringContains("no clip \"dance\"", errorOf(() -> f.play("dance")));
		end(f.horde);
	}

	public function testTheOrderOfTrianglesKeepsThemAndCostsLess():Void {
		// a sheet of 20 by 20 squares, its triangles in a bad order
		final index = [], w = 21;
		for (k in 0...400) {
			final s = (k * 137) % 400, a = Std.int(s / 20) * w + s % 20;
			for (v in [a, a + 1, a + w, a + 1, a + w + 1, a + w])
				index.push(v);
		}
		final out = MeshOrder.triangles(index, w * w);
		function sorted(list:Array<Int>):Array<String> {
			final all = [
				for (t in 0...Std.int(list.length / 3)) {
					// a triangle may begin at another of its points, but goes round the same way
					final a = list[t * 3], b = list[t * 3 + 1], c = list[t * 3 + 2];
					a < b && a < c ? a + "," + b + "," + c : b < a && b < c ? b + "," + c + "," + a : c + "," + a + "," + b;
				}
			];
			all.sort(Reflect.compare);
			return all;
		}
		Assert.same(sorted(index), sorted(out));
		Assert.isTrue(MeshOrder.cost(out) < 0.9, "cost " + MeshOrder.cost(out));
		Assert.isTrue(MeshOrder.cost(index) > 1.5);
	}

	// ---- what a figure does

	public function testAClipPlaysOnceTellsItsEventAndGoesBack():Void {
		final horde = hordeOf(models()), f = horde.add("peg"), told = [];
		Assert.equals("idle", f.clip);
		f.play("attack", {onEvent: n -> told.push(n + "@" + Math.round(f.progress * 10)), onEnd: () -> told.push("end")});
		for (_ in 0...4)
			horde.update(0.1);
		Assert.same([], told);
		horde.update(0.1);
		Assert.equals(1, told.length);
		Assert.equals("hit@5", told[0]);
		for (_ in 0...7)
			horde.update(0.1);
		Assert.equals("end", told[1]);
		Assert.equals(2, told.length);
		Assert.equals("idle", f.clip);
		end(horde);
	}

	public function testEventsSeeTheirPoseAndCanStopTheClock():Void {
		final h = hordeOf(models({events: ["attack" => [
			{name: "end", at: 1.}, {name: "hit", at: 0.45}, {name: "start", at: 0.}
		]]}));
		final f = h.add("peg"), told = [];
		f.play("attack", {onEvent: name -> {
			told.push(name);
			if (name == "hit") {
				Assert.floatEquals(0.45, f.progress);
				final p = f.point("top");
				f.hold(0.45);
				Assert.floatEquals(f.point("top").x, p.x, 0.000001);
			}
		}});
		h.update(0.9);
		Assert.same(["start", "hit"], told);
		Assert.isTrue(f.paused);
		Assert.floatEquals(0.45, f.progress);
		f.paused = false;
		h.update(0.55);
		Assert.same(["start", "hit", "end"], told);
		Assert.equals("idle", f.clip);
		told.resize(0);
		f.play("attack", {onEvent: name -> told.push(name)});
		h.update(0.45);
		Assert.same(["start", "hit"], told);
		h.update(0.01);
		Assert.equals(2, told.length);
		end(h);
	}

	public function testManyLoopsKeepTheirEventsAndPhase():Void {
		final h = hordeOf(models({events: ["walk" => [{name: "step", at: 0.1}]]}));
		final f = h.add("peg");
		var count = 0;
		f.play("walk", {onEvent: _ -> count++});
		h.update(5.1);
		Assert.equals(11, count);
		Assert.floatEquals(0.2, f.progress, 0.0001);
		f.play("walk");
		h.update(100.1);
		Assert.floatEquals(0.4, f.progress, 0.0001);
		end(h);
	}

	public function testALongFrameSkipsNothing():Void {
		final horde = hordeOf(models()), f = horde.add("peg"), told = [];
		f.play("attack", {onEvent: n -> told.push(n), onEnd: () -> told.push("end")});
		horde.update(5);
		Assert.same(["hit", "end"], told);
		f.play("walk", {loop: true, onEvent: n -> told.push(n)});
		horde.update(1.6);
		Assert.floatEquals(0.2, f.progress, 0.001);
		end(horde);
	}

	public function testSpeedAndSeconds():Void {
		final horde = hordeOf(models()), f = horde.add("peg");
		Assert.floatEquals(1, f.seconds("attack"), 0.001);
		f.play("attack", {speed: 2});
		horde.update(0.25);
		Assert.floatEquals(0.5, f.progress, 0.001);
		f.play("attack", {seconds: 4, from: 0.5});
		horde.update(1);
		Assert.floatEquals(0.75, f.progress, 0.001);
		horde.speed = 0;
		horde.update(1);
		Assert.floatEquals(0.75, f.progress, 0.001);
		horde.speed = 1;
		f.paused = true;
		horde.update(1);
		Assert.floatEquals(0.75, f.progress, 0.001);
		end(horde);
	}

	public function testAClipThatIsPlayedEveryFrameGoesOn():Void {
		final horde = hordeOf(models()), f = horde.add("peg");
		for (_ in 0...3) {
			f.play("walk");
			horde.update(0.1);
		}
		Assert.floatEquals(0.6, f.progress, 0.001);
		f.play("walk", {again: true});
		Assert.floatEquals(0, f.progress, 0.001);
		// one that plays once begins again each time
		f.play("attack");
		horde.update(0.3);
		f.play("attack");
		Assert.floatEquals(0, f.progress, 0.001);
		end(horde);
	}

	public function testDeathStaysAndThenSaysWhatIsNext():Void {
		final horde = hordeOf(models()), f = horde.add("peg");
		f.play("death");
		horde.update(3);
		Assert.equals("death", f.clip);
		Assert.floatEquals(1, f.progress, 0.001);
		f.play("hit", {then: "walk"});
		horde.update(0.3);
		Assert.equals("walk", f.clip);
		f.play("hit", {then: ""});
		horde.update(3);
		Assert.equals("hit", f.clip);
		Assert.floatEquals(1, f.progress, 0.001);
		end(horde);
	}

	public function testAClipItHasNotIsAnothers():Void {
		final horde = hordeOf(models()), f = horde.add("peg");
		Assert.isFalse(f.can("shoot"));
		f.play("shoot");
		Assert.equals("attack", f.clip);
		f.play("run");
		Assert.equals("walk", f.clip);
		end(horde);
	}

	public function testWhatAClipTellsMayChangeTheHorde():Void {
		final horde = hordeOf(models()), a = horde.add("peg"), b = horde.add("peg"), c = horde.add("peg");
		var made:Null<Figure> = null;
		a.play("attack", {onEvent: _ -> a.remove(), onEnd: () -> Assert.fail("it is gone")});
		b.play("attack", {onEvent: _ -> b.play("death")});
		c.play("attack", {onEvent: _ -> {
			made = horde.add("peg");
			b.remove();
		}});
		for (_ in 0...15)
			horde.update(0.1);
		Assert.isTrue(a.removed && b.removed && !c.removed);
		Assert.equals(2, horde.figures.length);
		Assert.isTrue(made != null && horde.figures.indexOf(made) >= 0);
		Assert.equals("death", b.clip);
		horde.clear();
		Assert.equals(0, horde.figures.length);
		end(horde);
	}

	public function testDissolve():Void {
		final horde = hordeOf(models()), f = horde.add("peg");
		var gone = 0;
		f.dissolve(1, () -> gone++);
		horde.update(0.5);
		Assert.floatEquals(0.5, f.dissolved, 0.001);
		horde.update(0.6);
		Assert.floatEquals(1, f.dissolved, 0.001);
		Assert.equals(1, gone);
		f.dissolve(0.5, f.remove, 0);
		horde.update(0.6);
		Assert.isTrue(f.removed);
		Assert.equals(0, horde.figures.length);
		end(horde);
	}

	public function testAPointOfTheFigure():Void {
		final horde = hordeOf(models()), f = horde.add("peg");
		f.setPosition(3, 4);
		f.size = 2;
		f.face(3, 10);
		Assert.floatEquals(Math.PI / 2, f.turn, 0.001);
		f.play("attack");
		f.hold(0.5);
		final p = f.point("top");
		Assert.floatEquals(3, p.x, 0.02);
		Assert.floatEquals(4, p.y, 0.02);
		Assert.floatEquals(1.8, p.z, 0.02);
		Assert.isNull(f.point("tail"));
		Assert.floatEquals(3.6, f.top().z, 0.02);
		end(horde);
	}

	// ---- the pointer

	public function testTheNearestUnderARayIsFound():Void {
		final horde = hordeOf(models()), a = horde.add("peg"), b = horde.add("peg");
		b.setPosition(5, 0);
		function from(x:Float, y:Float, z:Float, dx:Float, dy:Float, dz:Float):h3d.col.Ray
			return h3d.col.Ray.fromValues(x, y, z, dx, dy, dz);
		Assert.isTrue(horde.pick(from(0, 0, 10, 0, 0, -1)) == a);
		Assert.isTrue(horde.pick(from(5, 0.1, 10, 0, 0, -1)) == b);
		Assert.isNull(horde.pick(from(2.5, 0, 10, 0, 0, -1)));
		// along both
		Assert.isTrue(horde.pick(from(-10, 0, 1, 1, 0, 0)) == a);
		Assert.isTrue(horde.pick(from(20, 0, 1, -1, 0, 0)) == b);
		Assert.isNull(horde.pick(from(-10, 0, 2.5, 1, 0, 0)), "over their heads");
		Assert.isTrue(horde.pick(from(-10, 0, 1, 1, 0, 0), f -> f != a) == b);
		a.opacity = 0;
		Assert.isTrue(horde.pick(from(-10, 0, 1, 1, 0, 0)) == b);
		a.opacity = 1;
		horde.visible = false;
		Assert.isNull(horde.pick(from(-10, 0, 1, 1, 0, 0)));
		horde.visible = true;
		final group = new h3d.scene.Object(horde.getScene());
		group.addChild(horde);
		group.visible = false;
		Assert.isNull(horde.pick(from(-10, 0, 1, 1, 0, 0)));
		group.visible = true;
		a.pickable = false;
		Assert.isTrue(horde.pick(from(-10, 0, 1, 1, 0, 0)) == b);
		b.visible = false;
		Assert.isNull(horde.pick(from(-10, 0, 1, 1, 0, 0)));
		end(horde);
	}

	public function testPickAtAPointOfTheScreen():Void {
		final horde = hordeOf(models()), f = horde.add("peg");
		f.setPosition(3, 2);
		picture(horde).dispose();
		final cam = horde.getScene().camera;
		final p = cam.project(3, 2, 1, 128, 128);
		Assert.isTrue(horde.pickAt(p.x, p.y, 128, 128) == f);
		Assert.isNull(horde.pickAt(10, 10, 128, 128));
		end(horde);
	}

	// ---- what is drawn

	public function testFiguresOfAModelAreOneCall():Void {
		final horde = hordeOf(models());
		for (i in 0...100) {
			final f = horde.add("peg");
			f.setPosition((i % 10) - 4.5, Std.int(i / 10) - 4.5);
			f.size = 0.5;
			f.owner = 0xFF0000 >> (8 * (i % 3));
			f.play(i % 2 == 0 ? "walk" : "attack");
		}
		horde.shadows = false;
		horde.update(0.2);
		picture(horde).dispose();
		Assert.equals(100, horde.shown);
		Assert.equals(1, horde.calls);
		// what is out of sight is not drawn
		for (i in 0...60)
			horde.figures[i].setPosition(200, 0);
		picture(horde).dispose();
		Assert.equals(40, horde.shown);
		Assert.equals(-1, horde.figures[0].level);
		horde.figures[70].visible = false;
		horde.figures[71].outline = 0xFFFFFF;
		picture(horde).dispose();
		Assert.equals(39, horde.shown);
		Assert.equals(2, horde.calls);
		end(horde);
	}

	public function testColourWithoutShadowsAndFirstNormalMap():Void {
		final set = models(), m = set.get("peg");
		m.baseColor.set(1, 0, 0, 1);
		@:privateAccess m.normalMap = h3d.mat.Texture.fromColor(0x8080FF);
		final h = hordeOf(set);
		h.shadows = false;
		h.detail = 100;
		h.prepare();
		picture(h).dispose();
		Assert.isTrue(@:privateAccess h.every[0].normals.normalMap);
		final f = h.add("peg");
		f.size = 3;
		f.hold(0);
		final p = picture(h);
		near(at(p, 1.8, 0, 4.5), 0xFF0000);
		p.dispose();
		end(h);
	}

	public function testAllItMayLookLikeIsMadeReady():Void {
		final horde = hordeOf(models());
		horde.prepare();
		final p = picture(horde);
		// six ways to be drawn in each of three levels, and nothing to be seen
		Assert.equals(18, horde.calls);
		Assert.equals(0, horde.shown);
		for (y in 0...16)
			for (x in 0...16)
				if (p.getPixel(x * 8, y * 8) & 0xFFFFFF != 0)
					Assert.fail("something at " + x * 8 + ", " + y * 8);
		picture(horde).dispose();
		Assert.equals(0, horde.calls);
		Assert.stringContains("no model", errorOf(() -> horde.prepare(["wolf"])));
		end(horde);
	}

	/** What a pixel reads has been written on the way there: what has not is 0 on most cards, and anything on Apple's. */
	public function testNoPixelReadsWhatWasNotWritten():Void {
		final cache = @:privateAccess new hxsl.Cache();
		for (cut in [false, true]) {
			final skin = new HordeSkin();
			skin.cut = cut;
			final out = cache.getLinkShader([Value("output.color")], "output.position");
			var list = new hxsl.ShaderList(out);
			final shaders:Array<hxsl.Shader> = [skin, new HordeSurface(), new HordeNormals(), new HordeGlow(), new h3d.shader.BaseMesh()];
			if (cut)
				shaders.insert(1, new HordeCut());
			for (s in shaders) {
				s.updateConstants(new hxsl.Globals());
				list = new hxsl.ShaderList(s, list);
			}
			final made = cache.link(list, Default).fragment.data;
			final had = [for (v in made.vars) if (v.kind == Local) v.id => false];
			final wrong = [];
			for (f in made.funs)
				unwritten(f.expr, had, v -> wrong.push(v.name));
			Assert.isTrue(Lambda.exists(made.vars, v -> v.name == "figureBurn"));
			Assert.equals("", wrong.join(", "), cut ? "half there" : "whole");
		}
	}

	/** Goes through a shader in its order; `had` says of each value whether it is written by then, whatever way was taken. */
	static function unwritten(e:Null<hxsl.Ast.TExpr>, had:Map<Int, Bool>, found:hxsl.Ast.TVar->Void):Void {
		if (e == null)
			return;
		switch e.e {
			case TVar(v):
				if (had.get(v.id) == false)
					found(v);
			case TBinop(OpAssign, {e: TVar(v)}, value):
				unwritten(value, had, found);
				if (had.exists(v.id))
					had.set(v.id, true);
			case TIf(when, then, other):
				unwritten(when, had, found);
				final a = had.copy(), b = had.copy();
				unwritten(then, a, found);
				unwritten(other, b, found);
				for (id in [for (id in had.keys()) id])
					had.set(id, a.get(id) == true && b.get(id) == true);
			case TFor(_, _, loop):
				unwritten(loop, had.copy(), found);
			case TWhile(_, loop, _):
				unwritten(loop, had.copy(), found);
			default:
				hxsl.Ast.Tools.iter(e, one -> unwritten(one, had, found));
		}
	}

	public function testEachHasItsPlaceTurnAndColours():Void {
		final horde = hordeOf(models()), a = horde.add("peg"), b = horde.add("peg"), c = horde.add("peg");
		horde.shadows = false;
		a.setPosition(-3, 0);
		a.tint(0xFF0000, 1);
		b.setPosition(3, 0);
		b.flash(0x00FF00, 1, 0);
		c.setPosition(0, 3);
		c.turn = Math.PI / 2;
		for (f in horde.figures)
			f.hold(0);
		var p = picture(horde);
		final red = at(p, -2.4, 0, 1.5);
		Assert.isTrue((red >> 16) > 100 && (red & 0xFFFF) == 0, "its arm points along x: " + StringTools.hex(red, 6));
		Assert.equals(0, at(p, -3.6, 0, 1.5));
		near(0x00FF00, at(p, 3.6, 0, 1.5), "a flash is over the light");
		Assert.isTrue(at(p, 0, 3.6, 1.5) != 0, "turned a quarter it points along y");
		Assert.equals(0, at(p, 0.6, 3, 1.5));
		b.flash(0x00FF00, 1, 0.2);
		horde.update(0.1);
		p = picture(horde);
		Assert.isTrue(at(p, 3.6, 0, 1.5) != 0x00FF00);
		b.flash(0x00FF00, 0);
		b.grey = 1;
		b.owner = 0xFF0000;
		c.dissolved = 1;
		a.opacity = 0;
		horde.update(0.2);
		p = picture(horde);
		Assert.equals(1, horde.shown);
		Assert.equals(0, at(p, 0, 3));
		Assert.equals(0, at(p, -3, 0));
		final grey = at(p, 3.6, 0, 1.5);
		Assert.isTrue(grey != 0 && (grey >> 16) == (grey & 0xFF), "grey " + StringTools.hex(grey, 6));
		end(horde);
	}

	public function testAPoseIsDrawnAsItIsReckoned():Void {
		final horde = hordeOf(models()), f = horde.add("peg");
		horde.shadows = false;
		f.play("attack");
		f.hold(0.5);
		// bent forward its head is at 0.9 along x, 0.9 high
		var p = picture(horde);
		Assert.isTrue(at(p, 0.8, 0, 1.2) != 0);
		f.hold(0);
		p = picture(horde);
		Assert.equals(0, at(p, 1.1, 0, 1.2));
		// half way between two clips it is half way between their poses
		horde.fade = 1;
		f.paused = false;
		f.play("attack", {from: 0.5, fade: 0, speed: 0});
		f.play("death", {speed: 0});
		horde.update(0.5);
		p = picture(horde);
		Assert.isTrue(at(p, 0, 0) != 0);
		end(horde);
	}

	public function testMoreThanACallHolds():Void {
		final horde = hordeOf(models());
		horde.shadows = false;
		for (i in 0...400) {
			final f = horde.add("peg");
			f.setPosition(-3, 0);
			f.hold(0);
		}
		final last = horde.figures[399];
		last.setPosition(3, 0);
		final p = picture(horde);
		Assert.equals(400, horde.shown);
		Assert.equals(3, horde.calls);
		Assert.isTrue(at(p, 3.6, 0, 1.5) != 0, "the last one is drawn");
		end(horde);
	}

	public function testLevelsOfDetailBySizeOnTheScreen():Void {
		final horde = hordeOf(models({detail: [60, 20, 0]})), f = horde.add("peg");
		horde.shadows = false;
		final cam = horde.getScene().camera;
		function level(far:Float):Int {
			cam.pos.set(0, 0, far);
			picture(horde).dispose();
			return f.level;
		}
		// 128 pixels high, 30 degrees: a peg of 1.8 at 10 (0.9 less to its middle) is 47 pixels
		Assert.equals(1, level(10));
		Assert.isTrue(Math.abs(f.pixels - 47) < 2, "pixels " + f.pixels);
		Assert.equals(0, level(6));
		Assert.equals(2, level(40));
		Assert.equals(1, level(17));
		// 58 pixels: the finest is kept a little past its line, and is not taken before it
		Assert.equals(1, level(8.3));
		Assert.equals(0, level(6));
		Assert.equals(0, level(8.3));
		horde.finest = 1;
		Assert.equals(1, level(6));
		horde.finest = 0;
		horde.detail = 0.2;
		Assert.equals(2, level(10));
		end(horde);
	}

	public function testAPictureWithNoPerspective():Void {
		final horde = hordeOf(models()), f = horde.add("peg"), other = horde.add("peg");
		horde.shadows = false;
		f.setPosition(3, 2);
		f.hold(0);
		f.size = 3;
		f.outline = 0xFFFF00;
		f.flash(0x0000FF, 1, 0);
		other.setPosition(30, 0);
		// from a slant, 16 units high: 8 pixels a unit
		final cam = horde.getScene().camera;
		cam.up.set(0, 0, 1);
		cam.pos.set(0, -14, 14);
		cam.orthoBounds = h3d.col.Bounds.fromValues(-8, -8, 1, 16, 16, 60);
		final p = picture(horde);
		Assert.equals(1, horde.shown);
		Assert.floatEquals(5.4 * 8, f.pixels, 0.2);
		final side = cam.project(3, 1.1, 1, 128, 128), out = cam.project(-3, 0, 0, 128, 128);
		Assert.equals(0x0000FF, p.getPixel(Std.int(side.x), Std.int(side.y)) & 0xFFFFFF);
		var blue = 0, yellow = 0;
		for (y in 0...128)
			for (x in 0...128)
				switch p.getPixel(x, y) & 0xFFFFFF {
					case 0x0000FF: blue++;
					case 0xFFFF00: yellow++;
					default:
				}
		// the line is round it, not over it
		Assert.isTrue(blue > 300 && yellow > 60 && yellow < blue, blue + " pixels of it, " + yellow + " of its line");
		Assert.isTrue(horde.pickAt(side.x, side.y, 128, 128) == f);
		Assert.isNull(horde.pickAt(out.x, out.y, 128, 128));
		end(horde);
	}

	public function testModelsAddedAndTakenAwayWhileAHordeIsDrawn():Void {
		final set = models(), horde = hordeOf(set), f = horde.add("peg");
		horde.shadows = false;
		f.play("attack");
		f.hold(0.5);
		final before = picture(horde);
		// the second one has more rows, so the first's go elsewhere in the picture
		set.add("big", [new Model3D("big", () -> file("peg").makeObject(), n -> file("peg").loadAnimation(n == "long" ? "attack" : n), () -> ["idle", "walk", "attack", "hit", "death", "long"])]);
		final after = picture(horde);
		Assert.isTrue(f.model.column + f.model.row > 0, "it was moved");
		near(at(before, 0.8, 0, 1.2), at(after, 0.8, 0, 1.2));
		Assert.isTrue(at(after, 0.8, 0, 1.2) != 0);
		set.remove("big");
		Assert.isFalse(set.has("big"));
		near(at(before, 0.8, 0, 1.2), at(picture(horde), 0.8, 0, 1.2));
		end(horde);
	}

	public function testReusingAnIdRetiresEverySharedBatch():Void {
		final set = models(), a = hordeOf(set), b = hordeOf(set);
		final old = a.add("peg");
		for (h in [a, b]) {
			h.detail = 100;
			h.shadows = false;
			h.prepare();
			picture(h).dispose();
			h.prepare(); // still queued when the model goes away
		}
		set.remove("peg");
		Assert.isTrue(old.removed);
		Assert.isNull(a.pick(h3d.col.Ray.fromValues(0, 0, 10, 0, 0, -1)));
		final replacement = set.add("peg", [file("post")]);
		for (h in [a, b]) {
			h.add("peg");
			picture(h).dispose();
			Assert.equals(1, h.shown);
			Assert.equals(1, h.calls);
			Assert.equals(replacement.shapes[0].triCount(), h.triangles);
			Assert.equals(1, @:privateAccess h.every.length);
		}
		final scene = b.getScene();
		b.dispose();
		scene.dispose();
		end(a);
	}

	public function testRemovedDuringSyncCanBeDrawnAgain():Void {
		final h = hordeOf(models()), scene = h.getScene(), f = h.add("peg");
		h.shadows = false;
		picture(h).dispose();
		Assert.equals(1, h.calls);
		f.play("attack", {onEvent: _ -> h.remove()});
		h.auto = true;
		scene.setElapsedTime(0.5);
		picture(h).dispose();
		Assert.isNull(h.getScene());
		scene.addChild(h);
		h.auto = false;
		picture(h).dispose();
		Assert.equals(1, h.calls);
		end(h);
	}

	public function testExtraInstanceParameter():Void {
		final h = hordeOf(models(), new ExtraMaterials());
		final f = h.add("peg");
		f.size = 3;
		f.hold(0);
		final p = picture(h);
		near(0x00FFFF, at(p, 1.8, 0, 4.5));
		p.dispose();
		end(h);
	}

	public function testDeferredPbr():Void
		checkPbr(false);

	public function testPbrLook():Void {
		final original = h3d.mat.MaterialSetup.current;
		h3d.mat.PbrMaterialSetup.set();
		try {
			checkPbrLook(false);
			checkPbrLook(true);
		} catch (e:Dynamic) {
			h3d.mat.MaterialSetup.current = original;
			throw e;
		}
		h3d.mat.MaterialSetup.current = original;
	}

	function checkPbrLook(forward:Bool):Void {
		final loader = new bh.base.ResourceLoader.CachingResourceLoader();
		final pixels = hxd.Pixels.alloc(16, 8, RGBA);
		pixels.clear(0xFF80A080);
		final panorama = h3d.mat.Texture.fromPixels(pixels);
		pixels.dispose();
		loader.loadTileImpl = file -> h2d.Tile.fromTexture(panorama);
		final source = "version: 1.0
		#day look(mist:bool=true, glow:bool=false, night:bool=false) {
			sun: direction(0, 0, -1), color: #FFF0EE, power: 2
			shadows: 256, soft: 2
			ambient: #607890, ground: #503020
			sky: #0033FF, horizon: #0033FF, below: #0033FF, glow: 0
			@(mist => true) fog: #00FF00, from: 1, to: 5
			@(glow => true) bloom: 0.4
			@(night => true) sun: none
			@(night => true) sky: none
			@(night => true) exposure: -0.5
			@(night => true) environment: \"night.hdr\", power: 0.7
		}";
		final builder = bh.multianim.MultiAnimBuilder.load(byte.ByteData.ofString(source), loader, "test-pbr-look");
		final look = builder.buildLook3D("day");
		final h = hordeOf(models(), forward ? new PbrHordeMaterials(true) : null);
		final f = h.add("peg");
		f.size = 3;
		f.hold(0);
		final s = h.getScene(), r = cast(s.renderer, h3d.scene.pbr.Renderer);
		final env = r.env, n = r.effects.length;
		r.exposure = 0.2;
		r.skyMode = Env;
		look.applyTo(s);
		final sky = r.env;
		panorama.flags.set(Loading);
		look.setParameter("night", true);
		Assert.isTrue(r.env == sky);
		look.setParameter("night", false);
		panorama.flags.unset(Loading);
		Assert.isTrue(sky != env);
		Assert.equals(256, look.pbrSunOf(s).shadows.size);
		Assert.equals(2., look.pbrSunOf(s).shadows.blur.radius);
		Assert.equals(n + 1, r.effects.length);
		final fogged = picture(h);
		Assert.isTrue(r.env == sky, "cancel pending environment");
		final green = at(fogged, 1.8, 0, 4.5);
		final blue = at(fogged, -2, -2);
		Assert.isTrue((green & 0xFF00) > 0x9000 && (green >> 16) < 20 && (green & 255) < 20, "fog " + StringTools.hex(green, 6));
		Assert.isTrue((blue & 255) > 140 && (blue >> 16) < 20, "sky " + StringTools.hex(blue, 6));
		fogged.dispose();
		look.setParameter("mist", false);
		f.flash(0xFF0000, 1, 0);
		final clear = picture(h);
		final red = at(clear, 1.8, 0, 4.5);
		Assert.isTrue((red >> 16) > 140 && (red & 255) < 20, "clear " + StringTools.hex(red, 6));
		look.setParameter("glow", true);
		final bright = picture(h);
		var brighter = false;
		for (y in 0...128)
			for (x in 0...128)
				if ((bright.getPixel(x, y) >> 16 & 255) > (clear.getPixel(x, y) >> 16 & 255) + 2)
					brighter = true;
		Assert.isTrue(brighter, "bloom");
		clear.dispose();
		bright.dispose();
		Assert.isTrue(sky == r.env);
		look.setParameter("night", true);
		Assert.isNull(look.pbrSunOf(s));
		Assert.isNull(look.skyOf(s));
		Assert.equals(-0.5, r.exposure);
		Assert.isTrue(r.env.source == panorama);
		Assert.equals(0.7, r.env.power);
		picture(h).dispose();
		look.setParameter("night", false);
		Assert.isFalse(panorama.isDisposed());
		Assert.equals(0.2, r.exposure);
		look.applyTo(s, null, true);
		Assert.isNull(look.skyOf(s));
		Assert.equals(n + 1, r.effects.length);
		look.removeFrom(s);
		Assert.isTrue(env == r.env);
		Assert.equals(n, r.effects.length);
		Assert.equals(h3d.scene.pbr.Renderer.SkyMode.Env, r.skyMode);
		Assert.isNull(look.pbrSunOf(s));
		panorama.dispose();
		end(h);
	}

	public function testForwardPbr():Void
		checkPbr(true);

	function checkPbr(forward:Bool):Void {
		final original = h3d.mat.MaterialSetup.current;
		h3d.mat.PbrMaterialSetup.set();
		try {
			final h = hordeOf(models(), forward ? new PbrHordeMaterials(true) : null);
			final s = h.getScene();
			@:privateAccess cast(s.renderer, h3d.scene.pbr.Renderer).enableFXAA = false;
			@:privateAccess h.models.get("peg").texture = h3d.mat.Texture.fromColor(0xFFFFFF, 0);
			final sun = new h3d.scene.pbr.DirLight(new h3d.Vector(0, 0, -1), s);
			sun.power = 1.5;
			sun.shadows.mode = Dynamic;
			sun.shadows.size = 256;
			final f = h.add("peg");
			f.size = 3;
			f.hold(0);
			f.flash(0x00FF00, 1, 0);
			final p = picture(h);
			final green = at(p, 1.8, 0, 4.5);
			Assert.isTrue((green & 0xFF00) > 0xA000 && (green & 0xFF00FF) < 0x200000 && (green & 255) < 32, StringTools.hex(green, 6));
			Assert.equals(3, h.calls);
			p.dispose();
			f.flash(0, 0);
			final lit = picture(h);
			Assert.equals(2, h.calls);
			final body = at(lit, 1.8, 0, 4.5);
			Assert.isTrue(body != green && body != 0 && body != at(lit, -1.8, 0, 4.5), StringTools.hex(body, 6));
			lit.dispose();
			f.owner = 0xFF0000;
			final painted = picture(h);
			final red = at(painted, 1.8, 0, 4.5);
			Assert.isTrue((red >> 16) > (red & 255) + 35, "owner " + StringTools.hex(red, 6));
			painted.dispose();
			f.outline = 0xFFFF00;
			f.opacity = 0.5;
			f.rim(0xFF0000);
			picture(h).dispose();
			Assert.equals(4, h.calls);
			f.dissolved = 0.5;
			picture(h).dispose();
			Assert.equals(3, h.calls);
			if (!forward) {
				final renderer = cast(s.renderer, h3d.scene.pbr.Renderer);
				f.opacity = 1;
				f.dissolved = 0;
				f.outline = null;
				f.rim(0, 0);
				@:privateAccess s.ctx.computeVelocity = true;
				picture(h).dispose();
				f.x = 0.5;
				@:privateAccess s.ctx.computeVelocity = true;
				picture(h).dispose();
				final motion = @:privateAccess renderer.textures.velocity.capturePixels();
				var moving = false;
				for (i in 0...motion.width * motion.height) {
					final dx = hxd.BufferFormat.float16to32(motion.bytes.getUInt16(i * 4));
					if (Math.abs(dx) > 0.01 && Math.abs(dx) < 0.2) {
						moving = true;
						break;
					}
				}
				Assert.isTrue(moving, "previous figure position contributes to velocity");
				motion.dispose();
			}
			end(h);
		} catch (e) {
			h3d.mat.MaterialSetup.current = original;
			throw e;
		}
		h3d.mat.MaterialSetup.current = original;
	}

	public function testFirstFrameIncludesOffscreenCasters():Void {
		final h = hordeOf(models()), f = h.add("peg");
		f.hold(0);
		f.setPosition(-7.8, 0);
		new h3d.scene.fwd.DirLight(new h3d.Vector(3, 0, -1), h.getScene());
		picture(h).dispose();
		Assert.equals(0, h.shown);
		Assert.equals(1, h.calls, "shadow caster submitted before Heaps selects the shadow light");
		end(h);
	}

	public function testAShadowFallsAndGoes():Void {
		final horde = hordeOf(models()), f = horde.add("peg");
		final s3d = horde.getScene();
		cast(s3d.lightSystem, h3d.scene.fwd.LightSystem).ambientLight.set(0.5, 0.5, 0.5);
		new h3d.scene.fwd.DirLight(new h3d.Vector(1, 0, -1), s3d);
		final ground = new h3d.prim.Cube(30, 30, 1);
		ground.unindex();
		ground.addNormals();
		ground.addUVs();
		final m = new h3d.scene.Mesh(ground, s3d);
		m.setPosition(-15, -15, -1);
		m.material.castShadows = false;
		m.material.receiveShadows = true;
		f.hold(0);
		var p = picture(horde);
		Assert.isTrue((at(p, 1.2, 0, 0) & 0xFF) < (at(p, -1.2, 0, 0) & 0xFF) - 20, "shadow " + StringTools.hex(at(p, 1.2, 0, 0)) + " light " + StringTools.hex(at(p, -1.2, 0, 0)));
		Assert.equals(2, horde.calls);
		// nothing throws one any more: no shadow is left behind, and the ground is still drawn
		horde.shadows = false;
		p = picture(horde);
		near(at(p, -1.2, 0, 0), at(p, 1.2, 0, 0), "the shadow is gone");
		horde.shadows = true;
		f.remove();
		p = picture(horde);
		near(at(p, -1.2, 0, 0), at(p, 1.2, 0, 0), "and with the figure too");
		end(horde);
	}
}

private class ExtraColor extends hxsl.Shader {
	static var SRC = {
		@perInstance @param var extra:Vec4;
		var pixelColor:Vec4;
		function fragment() {
			pixelColor = extra;
		}
	};
}

private class ExtraMaterials extends HordeMaterials {
	override public function createBody(model:HordeModel, level:Int):h3d.mat.Material {
		final m = super.createBody(model, level);
		final color = new ExtraColor();
		color.extra.set(0, 1, 1, 1);
		color.setPriority(-10);
		m.mainPass.addShader(color);
		return m;
	}
}
