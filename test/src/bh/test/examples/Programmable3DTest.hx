package bh.test.examples;

import bh.base.Model3D;
import bh.multianim.MultiAnimBuilder;
import bh.multianim.Programmable3D;
import h3d.anim.LinearAnimation;
import utest.Assert;

/**
 * `#name programmable3d(…) { … }`: a model with what it plays, which of its items it shows, where
 * things attach and how it is tinted, by parameters. The model is made in code (a body, a hand that
 * an animation moves, a sword and a shield hanging on the hand, a hat that hangs on nothing), so no
 * model file is read.
 */
class Programmable3DTest extends BuilderTestBase {
	static inline final KNIGHT = "
		#fx sounds {
			step { file: 'sound/step.wav' }
		}

		#knight programmable3d(anim:[idle, walk, throw]=idle, weapon:[none, sword, shield]=none, team:color=#C03030,
				hit:bool=false, size:float=0.5, hat:bool=false) {
			model: 'knight'
			scale: $size

			animation idle: 'Idle', loop: yes
			animation walk: 'Walk', loop: yes, speed: 2 { event step: 0.2, 0.7 }
			animation throw: 'Throw' { event release: 0.3 }
			play: $anim

			@(weapon => sword) part 'Sword'
			@(weapon => shield) part 'Shield'
			@(hat => true) part 'Hat'

			point hand: joint('Hand')
			point head: 0, 0, 1.8
			@(weapon => sword) point tip: joint('Hand'), 0, 0, 0.9

			shader tint(color: $team)
			@(hit => true) shader flash(color: #FFFFFF, amount: 0.6)

			sounds { step: 'fx.step' }
			metadata { radius: 0.4, kind: 'hero', mark: #00FF00, reach: $size * 2 }
		}
	";

	static inline final HERO = "
		#gem programmable3d(glow:color=#FFFFFF, size:float=1) {
			model: 'helmet'
			scale: $size
			shader tint(color: $glow)
		}

		#hero programmable3d(weapon:[none, axe, other]=none, file:string='axe', gem:bool=false, team:color=#C03030) {
			model: 'knight'
			point hand: joint('Hand'), 0, 0, 0.5, rotate: 90, 0, 0
			point head: 0, 0, 1.8
			@(weapon => axe) attach hand: model('axe'), scale: 2
			@(weapon => other) attach hand: model($file)
			@(gem => true) attach head: gem(glow => $team, size => 3)
			shader tint(color: $team)
		}
	";

	// ---- the model, made in code ----

	static function frames(count:Int, x:Int -> Float):haxe.ds.Vector<LinearFrame> {
		final v = new haxe.ds.Vector<LinearFrame>(count);
		for (i in 0...count) {
			final f = new LinearFrame();
			f.tx = x(i);
			f.ty = 0;
			f.tz = 0;
			f.qx = 0;
			f.qy = 0;
			f.qz = 0;
			f.qw = 1;
			f.sx = 1;
			f.sy = 1;
			f.sz = 1;
			v[i] = f;
		}
		return v;
	}

	static function clip(name:String, count:Int, reach:Float):LinearAnimation {
		// 10 frames a second: frame n is n tenths of a second in
		final a = new LinearAnimation(name, count, 10);
		a.addCurve("Hand", frames(count, i -> reach * i), true, false, false);
		return a;
	}

	static function makeObject():h3d.scene.Object {
		final cube = new h3d.prim.Cube();
		cube.addNormals();
		final root = new h3d.scene.Object();
		root.name = "Rig";
		final body = new h3d.scene.Mesh(cube, root);
		body.name = "Body";
		final hand = new h3d.scene.Object(root);
		hand.name = "Hand";
		for (item in ["Sword", "Shield"]) {
			final m = new h3d.scene.Mesh(cube, root);
			m.name = item;
			m.follow = hand;
		}
		final hat = new h3d.scene.Mesh(cube, root);
		hat.name = "Hat";
		return root;
	}

	/** A model of one mesh: something to put in a hand. */
	static function single(name:String):h3d.scene.Object {
		final cube = new h3d.prim.Cube();
		cube.addNormals();
		final root = new h3d.scene.Object();
		root.name = name;
		final mesh = new h3d.scene.Mesh(cube, root);
		mesh.name = name + "Mesh";
		return root;
	}

	/** A model of one triangle, standing in the plane x = 0: (0, 0, 0), (0, 1, 0), (0, 0, 1). Half of its box is empty. */
	static function wedge():h3d.scene.Object {
		final flat = new h3d.prim.Polygon([new h3d.col.Point(0, 0, 0), new h3d.col.Point(0, 1, 0), new h3d.col.Point(0, 0, 1)]);
		flat.addNormals();
		final root = new h3d.scene.Object();
		root.name = "wedge";
		final mesh = new h3d.scene.Mesh(flat, root);
		mesh.name = "wedgeMesh";
		return root;
	}

	/** The skinned mesh of the puppet made last. */
	static var puppetSkin:Null<h3d.scene.Skin> = null;

	/** A skinned model of two triangles in the plane x = 0, each moved by a joint of its own: the body's
	 *  (0, 0, 0), (0, 1, 0), (0, 0, 1) by "Body", the arm's (0, 2, 0), (0, 3, 0), (0, 2, 1) by "Arm", a child of it. */
	static function puppet():h3d.scene.Object {
		final flat = new h3d.prim.Polygon([
			new h3d.col.Point(0, 0, 0), new h3d.col.Point(0, 1, 0), new h3d.col.Point(0, 0, 1),
			new h3d.col.Point(0, 2, 0), new h3d.col.Point(0, 3, 0), new h3d.col.Point(0, 2, 1)
		]);
		flat.addNormals();
		final data = new h3d.anim.Skin("puppet", 6, 3);
		final body = new h3d.anim.Skin.Joint();
		body.index = 0;
		body.bindIndex = 0;
		body.name = "Body";
		body.defMat = h3d.Matrix.I();
		body.transPos = h3d.Matrix.I();
		final arm = new h3d.anim.Skin.Joint();
		arm.index = 1;
		arm.bindIndex = 1;
		arm.name = "Arm";
		arm.defMat = h3d.Matrix.I();
		arm.transPos = h3d.Matrix.I();
		arm.parent = body;
		body.subs.push(arm);
		data.setJoints([body, arm], [body]);
		@:privateAccess data.boundJoints = [body, arm];
		for (v in 0...6) {
			for (k in 0...3) {
				data.vertexWeights[v * 3 + k] = k == 0 ? 1 : 0;
				data.vertexJoints[v * 3 + k] = k == 0 ? (v < 3 ? 0 : 1) : -1;
			}
		}
		data.primitive = flat;
		final root = new h3d.scene.Object();
		root.name = "puppet";
		final skin = new h3d.scene.Skin(data, [h3d.mat.Material.create()], root);
		skin.name = "puppetSkin";
		puppetSkin = skin;
		return root;
	}

	static function model(name:String, clips:Array<LinearAnimation>):Model3D {
		final byName = [for (c in clips) c.name => c];
		return new Model3D(name, makeObject, n -> byName.get(n), () -> [for (c in clips) c.name]);
	}

	var asked:Array<String> = [];

	function builderOf(source:String):MultiAnimBuilder {
		final loader = TestResourceLoader.createLoader(false);
		asked = [];
		loader.loadModelImpl = file -> {
			asked.push(file);
			return switch file {
				case "knight": model(file, [clip("Idle", 10, 0), clip("Walk", 10, 1), clip("Throw", 5, 2)]);
				case "rig": model(file, [clip("Wave", 10, 3)]);
				case "axe" | "helmet": new Model3D(file, () -> single(file), n -> null, () -> []);
				case "wedge": new Model3D(file, wedge, n -> null, () -> []);
				case "puppet": new Model3D(file, puppet, n -> null, () -> []);
				default: throw 'no model "' + file + '"';
			};
		};
		return MultiAnimBuilder.load(byte.ByteData.ofString("version: 1.0\n" + StringTools.replace(source, "'", '"')), loader, "test-3d");
	}

	function knight(?params:Map<String, Dynamic>):Programmable3D {
		return builderOf(KNIGHT).buildProgrammable3D("knight", params);
	}

	/** Runs the thing's animation on as a scene does each frame, in steps of a 20th of a second. */
	static function run(thing:Programmable3D, seconds:Float):Void {
		var left = seconds;
		while (left > 1e-9) {
			var dt = left < 0.05 ? left : 0.05;
			left -= dt;
			while (dt > 0 && thing.model.currentAnimation != null)
				dt = thing.model.currentAnimation.update(dt);
		}
		final current = thing.model.currentAnimation;
		if (current != null)
			current.sync();
	}

	static function child(thing:Programmable3D, name:String):h3d.scene.Object {
		final o = thing.model.getObjectByName(name);
		if (o == null)
			throw 'no object "' + name + '"';
		return o;
	}

	/** Where the animation has put the hand: an animation writes an object's default transform. */
	static function handX(thing:Programmable3D):Float {
		final t = child(thing, "Hand").defaultTransform;
		return t == null ? 0 : t.tx;
	}

	static function shadersOf(thing:Programmable3D):Array<String> {
		final out:Array<String> = [];
		for (m in thing.model.getMaterials()) {
			final tint = m.mainPass.getShader(Tint3D);
			final flash = m.mainPass.getShader(Flash3D);
			var s = m.name == null ? "" : m.name;
			if (tint != null)
				s += " tint " + tint.color.r + "," + tint.color.g + "," + tint.color.b;
			if (flash != null)
				s += " flash " + flash.color.r + "," + flash.color.g + "," + flash.color.b + " x" + flash.amount;
			out.push(s);
		}
		return out;
	}

	/** Everything a thing is, in words: two things that say the same are the same thing. */
	static function describe(thing:Programmable3D):String {
		final out:Array<String> = [];
		out.push("scale " + thing.model.scaleX);
		for (item in ["Body", "Sword", "Shield", "Hat"])
			out.push(item + (child(thing, item).visible ? " shown" : " hidden"));
		for (p in ["hand", "head", "tip"]) {
			final o = thing.point(p);
			out.push(p + (o.visible ? " at " : " off ") + (o.follow != null ? o.follow.name : "origin") + " " + o.x + "," + o.y + "," + o.z);
		}
		out.push("shaders " + shadersOf(thing).join(" | "));
		final a = thing.model.currentAnimation;
		out.push("plays " + thing.animation() + (a == null ? "" : " " + a.name + " loop " + a.loop + " speed " + a.speed
			+ " events " + [for (i in 0...a.frameCount) if (a.getEvents() != null && a.getEvents()[i] != null) i + ":" + [for (event in a.getEvents()[i]) event.name].join("+")].join(" ")));
		out.push("meta " + thing.metaNumber("radius") + " " + thing.metaString("kind") + " " + StringTools.hex(thing.metaColor("mark"), 6) + " "
			+ thing.metaNumber("reach"));
		return out.join("\n");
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

	// ---- reading ----

	@Test
	public function testParsesBesideA2DProgrammable():Void {
		final builder = builderOf(KNIGHT + "
			#plate programmable(hp:uint=100) {
				bitmap(generated(color(40, 4, #40C040))): 0, 0
			}
		");
		final found = builder.getProgrammable3DDef("knight");
		Assert.equals("knight", found.def.model);
		Assert.isNull(found.def.clips);
		Assert.same(["anim", "weapon", "team", "hit", "size", "hat"], found.def.paramOrder);
		Assert.equals("fx.step", found.def.sounds.get("step"));
		Assert.equals(0, asked.length, "nothing is loaded until a thing is built");
		// the 2D programmable of the same file builds as ever
		Assert.notNull(builder.buildWithParameters("plate", new Map()).object);
	}

	@Test
	public function testNeedsNameTheModelsAndSounds():Void {
		final parsed = bh.multianim.MacroManimParser.parseFile("version: 1.0\n" + StringTools.replace("
			#a programmable3d() {
				model: 'chars/knight.glb'
				clips: 'rigs/medium.glb'
				sounds { step: 'fx.step' }
			}
			#b programmable3d() {
				model: 'chars/knight.glb'
			}
		", "'", '"'), "test", null);
		final needs = bh.multianim.ManimNeeds.ManimNeedsTools.needsOf(parsed);
		Assert.same(["chars/knight.glb", "rigs/medium.glb"], needs.models);
		Assert.isTrue(needs.sounds.indexOf("fx.step") >= 0);
	}

	@Test
	public function testWhatIsRefusedWhenRead():Void {
		Assert.stringContains("needs its model", parseError("#a programmable3d() { scale: 2 }"));
		Assert.stringContains("model given twice", parseError("#a programmable3d() { model: 'a' model: 'b' }"));
		Assert.stringContains("takes no condition", parseError("#a programmable3d(x:bool=false) { @(x => true) model: 'a' }"));
		Assert.stringContains("unknown line \"bitmap\"", parseError("#a programmable3d() { model: 'a' bitmap(generated(color(1, 1, #fff))): 0, 0 }"));
		Assert.stringContains("unknown 3D shader \"glow\"", parseError("#a programmable3d() { model: 'a' shader glow(color: #fff) }"));
		Assert.stringContains("no input \"size\"", parseError("#a programmable3d() { model: 'a' shader tint(size: 2) }"));
		Assert.stringContains("unknown \"pingpong\"", parseError("#a programmable3d() { model: 'a' animation run: 'Run', pingpong: yes }"));
		Assert.stringContains("root", parseError("#p programmable() { #a programmable3d() { model: 'a' } }"));
		Assert.stringContains("requires a #name", parseError("programmable3d() { model: 'a' }"));
	}

	@Test
	public function testA2DBuildRefusesIt():Void {
		final builder = builderOf(KNIGHT);
		Assert.stringContains("buildProgrammable3D", errorOf(() -> builder.buildWithParameters("knight", new Map())));
		Assert.stringContains("not a programmable3d", errorOf(() -> builder.buildProgrammable3D("fx")));
		Assert.stringContains("not found", errorOf(() -> builder.buildProgrammable3D("nobody")));
	}

	// ---- building ----

	@Test
	public function testBuiltWithItsDefaults():Void {
		final thing = knight();
		Assert.same(["knight"], asked);
		Assert.equals(thing.model, thing.getChildAt(0));
		Assert.floatEquals(0.5, thing.model.scaleX);
		Assert.isTrue(child(thing, "Body").visible, "what hangs on no joint and no part line names is always shown");
		Assert.isFalse(child(thing, "Sword").visible, "a block with part lines shows only the items whose lines hold");
		Assert.isFalse(child(thing, "Shield").visible);
		Assert.isFalse(child(thing, "Hat").visible, "named in a part line as text, so an item too");
		Assert.equals("idle", thing.animation());
		Assert.isTrue(thing.model.currentAnimation.loop);
		Assert.equals("Hand", thing.point("hand").follow.name);
		Assert.floatEquals(1.8, thing.point("head").z);
		Assert.isFalse(thing.point("tip").visible, "a point whose line does not hold is hidden with what hangs on it");
		Assert.same([" tint " + (0xC0 / 255) + "," + (0x30 / 255) + "," + (0x30 / 255)], [shadersOf(thing)[0]]);
		Assert.floatEquals(0.4, thing.metaNumber("radius"));
		Assert.equals("hero", thing.metaString("kind"));
		Assert.equals(0x00FF00, thing.metaColor("mark") & 0xFFFFFF);
		Assert.floatEquals(1.0, thing.metaNumber("reach"), "metadata may be worked out from a parameter");
		Assert.isFalse(thing.hasMeta("nothing"));
		Assert.floatEquals(7, thing.metaNumber("nothing", 7));
	}

	@Test
	public function testBuiltWithParameters():Void {
		final thing = knight(["weapon" => "sword", "anim" => "walk", "team" => 0x3060C0, "hit" => true, "size" => 2]);
		Assert.isTrue(child(thing, "Sword").visible);
		Assert.isFalse(child(thing, "Shield").visible);
		Assert.floatEquals(2, thing.model.scaleX);
		Assert.equals("walk", thing.animation());
		Assert.floatEquals(2, thing.model.currentAnimation.speed);
		Assert.isTrue(thing.point("tip").visible);
		Assert.floatEquals(0.9, thing.point("tip").z);
		final s = shadersOf(thing)[0];
		Assert.stringContains("tint " + (0x30 / 255), s);
		Assert.stringContains("flash 1,1,1 x0.6", s);
	}

	@Test
	public function testEveryMaterialGetsTheShaders():Void {
		final thing = knight(["hit" => true]);
		final all = shadersOf(thing);
		Assert.equals(4, all.length, "body, sword, shield and hat");
		for (s in all) {
			Assert.stringContains("tint", s);
			Assert.stringContains("flash", s);
		}
		thing.setParameter("hit", false);
		for (s in shadersOf(thing))
			Assert.isFalse(s.indexOf("flash") >= 0, "a shader whose line no longer holds is taken off");
		// two things of one model do not share a tint
		final other = knight(["team" => 0x00FF00]);
		Assert.stringContains("tint 0,1,0", shadersOf(other)[0]);
		Assert.stringContains("tint " + (0xC0 / 255), shadersOf(thing)[0]);
	}

	@Test
	public function testSetWhileShownIsBuiltWithIt():Void {
		final steps:Array<Map<String, Dynamic>> = [
			["weapon" => "sword"],
			["hit" => true],
			["anim" => "walk"],
			["team" => 0x3060C0],
			["size" => 1.5],
			["hat" => true],
			["weapon" => "shield"],
			["anim" => "throw"],
			["hit" => false],
			["weapon" => "none"],
			["anim" => "idle"],
			["hat" => false],
		];
		final thing = knight();
		final all:Map<String, Dynamic> = [];
		for (step in steps) {
			for (key => value in step) {
				thing.setParameter(key, value);
				all.set(key, value);
			}
			Assert.equals(describe(knight(all.copy())), describe(thing), "after " + step);
		}
		// several at once read the block once and come to the same
		final together = knight();
		together.setParameters(["weapon" => "sword", "anim" => "walk", "hit" => true]);
		Assert.equals(describe(knight(["weapon" => "sword", "anim" => "walk", "hit" => true])), describe(together));
	}

	@Test
	public function testElseAndDefaultAreReadAsIn2D():Void {
		final builder = builderOf("
			#t programmable3d(mode:[a, b, c]=a) {
				model: 'knight'
				@(mode => c) part 'Sword'
				@default part 'Shield'

				@(mode => a) scale: 1
				@else(mode => b) scale: 2
				@else scale: 3
			}
		");
		final thing = builder.buildProgrammable3D("t");
		Assert.floatEquals(1, thing.model.scaleX);
		Assert.isTrue(child(thing, "Shield").visible);
		thing.setParameter("mode", "b");
		Assert.floatEquals(2, thing.model.scaleX);
		thing.setParameter("mode", "c");
		Assert.floatEquals(3, thing.model.scaleX);
		Assert.isTrue(child(thing, "Sword").visible);
		Assert.isFalse(child(thing, "Shield").visible, "@default holds only when nothing before it did");
	}

	@Test
	public function testABlockWithNoPartLinesShowsEverything():Void {
		final thing = builderOf("#t programmable3d() { model: 'knight' }").buildProgrammable3D("t");
		for (item in ["Body", "Sword", "Shield", "Hat"])
			Assert.isTrue(child(thing, item).visible, item);
		Assert.isNull(thing.animation());
		Assert.isNull(thing.model.currentAnimation);
		Assert.floatEquals(1, thing.model.scaleX);
	}

	@Test
	public function testAPartNamedByAParameter():Void {
		final thing = builderOf("
			#t programmable3d(held:string='Sword') {
				model: 'knight'
				part $held
			}
		").buildProgrammable3D("t");
		Assert.isTrue(child(thing, "Sword").visible);
		Assert.isFalse(child(thing, "Shield").visible);
		Assert.isTrue(child(thing, "Hat").visible, "the hat hangs on no joint and no line names it: it is no item");
		thing.setParameter("held", "Shield");
		Assert.isFalse(child(thing, "Sword").visible);
		Assert.isTrue(child(thing, "Shield").visible);
		Assert.stringContains("no item of it", errorOf(() -> thing.setParameter("held", "Hat")));
		Assert.stringContains("nothing named \"Axe\"", errorOf(() -> thing.setParameter("held", "Axe")));
		Assert.equals("Shield", thing.getParameter("held"), "a refused value is not kept");
		Assert.isTrue(child(thing, "Shield").visible);
	}

	// ---- animations ----

	@Test
	public function testPlayChangesOnlyWhenItNamesAnother():Void {
		final thing = knight(["anim" => "walk"]);
		final first = thing.model.currentAnimation;
		run(thing, 0.25);
		Assert.floatEquals(5, first.frame, "half a second of the clip in a quarter, at speed 2");
		thing.setParameter("team", 0x00FF00);
		Assert.equals(first, thing.model.currentAnimation, "another parameter leaves the animation playing");
		Assert.floatEquals(5, first.frame);
		thing.setParameter("anim", "idle");
		Assert.notEquals(first, thing.model.currentAnimation);
		Assert.equals("Idle", thing.model.currentAnimation.name);
		Assert.floatEquals(0, thing.model.currentAnimation.frame);
	}

	@Test
	public function testTheAnimationMovesTheModel():Void {
		final thing = knight(["anim" => "throw"]);
		run(thing, 0.2);
		Assert.floatEquals(4, handX(thing), "the hand is at frame 2 of the throw");
	}

	@Test
	public function testEventsAtTheirTimes():Void {
		final thing = knight(["anim" => "walk"]);
		final heard:Array<String> = [];
		var clock = 0.0;
		thing.onEvent = name -> heard.push(name + "@" + Math.round(clock * 100));
		// at speed 2 the clip's 0.2 s and 0.7 s come at 0.1 s and 0.35 s, and again a lap later
		for (i in 0...11) {
			clock = (i + 1) * 0.05;
			run(thing, 0.05);
		}
		Assert.same(["step@10", "step@35"], heard, "one lap and a frame: each step once");
		clock = 0.6;
		run(thing, 0.05);
		Assert.same(["step@10", "step@35", "step@60"], heard, "and again in the next lap");
		// the events are this thing's own: the clip another thing plays has none of them
		final other = knight(["anim" => "idle"]);
		Assert.isTrue(other.model.currentAnimation.getEvents() == null || other.model.currentAnimation.getEvents().filter(e -> e != null).length == 0);
	}

	@Test
	public function testAnEventPastItsClipsEndIsRefused():Void {
		// the knight's Throw is five frames at ten a second: half a second long
		final late = "
			#knight programmable3d(anim:[idle, throw]=idle) {
				model: 'knight'
				animation idle: 'Idle', loop: yes
				animation throw: 'Throw' { event wind: 0.1 event release: 0.9 }
				play: $anim
			}
		";
		final said = errorOf(() -> builderOf(late).buildProgrammable3D("knight"));
		Assert.stringContains("event release at 0.9 is past the end of clip \"Throw\" (0.5 seconds", said,
			"refused when the thing is built, whether the animation plays then or not");
		Assert.stringContains("line 6", said, "at the animation's line: " + said);
		// at its end exactly is in it
		final atEnd = builderOf(StringTools.replace(late, "0.9", "0.5")).buildProgrammable3D("knight", ["anim" => "throw"]);
		final events = atEnd.model.currentAnimation.getEvents();
		Assert.same(["release"], [for (e in events[4]) e.name], "an event at the clip's end is told on its last frame");

		// a time from a parameter that goes past the end after the thing is built: said, not refused
		final byParameter = "
			#knight programmable3d(anim:[idle, throw]=throw, at:float=0.3, more:bool=false) {
				model: 'knight'
				animation idle: 'Idle', loop: yes
				animation throw: 'Throw' { event release: $at }
				@(more => true) animation wave: 'Walk' { event step: 4 }
				play: $anim
			}
		";
		final thing = builderOf(byParameter).buildProgrammable3D("knight");
		final warned:Array<String> = [];
		final before = Programmable3D.warn;
		Programmable3D.warn = message -> warned.push(message);
		try {
			thing.setParameter("at", 0.9);
			Assert.equals(1, warned.length, "a warning: " + warned.join(" | "));
			if (warned.length > 0) {
				Assert.stringContains("event release at 0.9 is past the end of clip \"Throw\" (0.5 seconds", warned[0]);
				Assert.stringContains("test-3d: programmable3d #knight, line 6", warned[0]);
			}
			Assert.equals(0.9, thing.getParameter("at"), "the value is kept");
			Assert.same(["release"], [for (e in thing.model.currentAnimation.getEvents()[4]) e.name], "and the event is told at the clip's end, as before");
			thing.setParameter("anim", "idle");
			thing.setParameter("anim", "throw");
			Assert.equals(1, warned.length, "once for an event at a time, not at every read");
			// a line that starts to hold later
			thing.setParameter("more", true);
			Assert.equals(2, warned.length);
			if (warned.length > 1)
				Assert.stringContains("event step at 4 is past the end of clip \"Walk\" (1 seconds", warned[1]);
		} catch (e:Dynamic) {
			Programmable3D.warn = before;
			throw e;
		}
		Programmable3D.warn = before;
	}

	@Test
	public function testAnEventPlaysItsSound():Void {
		final builder = builderOf(KNIGHT);
		final log = new bh.audio.LogBackend();
		final audio = new bh.audio.Audio(log);
		audio.addBanks(builder);
		cast(builder.resourceLoader, bh.base.ResourceLoader.CachingResourceLoader).audio = audio;
		final thing = builder.buildProgrammable3D("knight", ["anim" => "walk"]);
		run(thing, 0.2);
		Assert.equals(1, log.plays("fx.step").length);
		Assert.equals("sound/step.wav", log.plays("fx.step")[0].path);
	}

	@Test
	public function testAnAnimationThatEnds():Void {
		final thing = knight(["anim" => "throw"]);
		final ended:Array<String> = [];
		final heard:Array<String> = [];
		thing.onAnimationEnd = name -> ended.push(name);
		thing.onEvent = name -> heard.push(name);
		run(thing, 0.35);
		Assert.same(["release"], heard);
		Assert.isFalse(thing.isFinished());
		run(thing, 0.3);
		Assert.isTrue(thing.isFinished());
		Assert.same(["throw"], ended);
		run(thing, 0.5);
		Assert.same(["throw"], ended, "told once");
		// the same name set again changes nothing; replay throws again
		thing.setParameter("anim", "throw");
		Assert.isTrue(thing.isFinished());
		thing.replay();
		Assert.isFalse(thing.isFinished());
		run(thing, 0.6);
		Assert.same(["throw", "throw"], ended);
		Assert.same(["release", "release"], heard);
		// a looping one never finishes
		thing.setParameter("anim", "idle");
		run(thing, 3);
		Assert.isFalse(thing.isFinished());
		Assert.same(["throw", "throw"], ended);
	}

	@Test
	public function testBlendFadesIntoTheNext():Void {
		final thing = builderOf("
			#t programmable3d(anim:[idle, throw]=idle) {
				model: 'knight'
				animation idle: 'Idle', loop: yes
				animation throw: 'Throw'
				play: $anim, blend: 0.2
			}
		").buildProgrammable3D("t");
		Assert.equals("Idle", thing.model.currentAnimation.name, "nothing to fade from: it starts at once");
		run(thing, 0.1);
		thing.setParameter("anim", "throw");
		Assert.isOfType(thing.model.currentAnimation, h3d.anim.SmoothTarget);
		run(thing, 0.1);
		Assert.isOfType(thing.model.currentAnimation, h3d.anim.SmoothTarget);
		Assert.floatEquals(1, handX(thing), "half way from idle's 0 to the throw's 2 at its frame 1");
		run(thing, 0.15);
		Assert.equals("Throw", thing.model.currentAnimation.name, "the fade over, the animation itself plays on");
		Assert.floatEquals(2.5, thing.model.currentAnimation.frame);
	}

	@Test
	public function testClipsFromAnotherModel():Void {
		final thing = builderOf("
			#t programmable3d() {
				model: 'knight'
				clips: 'rig'
				animation wave: 'Wave', loop: yes
				play: wave
			}
		").buildProgrammable3D("t");
		Assert.same(["knight", "rig"], asked);
		Assert.equals("Wave", thing.model.currentAnimation.name);
		run(thing, 0.1);
		Assert.floatEquals(3, handX(thing), "the rig's clip moves this model's hand");
	}

	// ---- what is refused when built ----

	@Test
	public function testWhatIsRefusedWhenBuilt():Void {
		function build(body:String, ?params:Map<String, Dynamic>):String {
			return errorOf(() -> builderOf("#t programmable3d(anim:[idle, run]=idle) { model: 'knight' " + body + " }").buildProgrammable3D("t", params));
		}
		Assert.stringContains("nothing named \"Axe\" (its items: Shield, Sword)", build("part 'Axe'"));
		Assert.stringContains("has no clip \"Running\" (Idle, Walk, Throw)", build("animation idle: 'Running' play: idle"));
		Assert.stringContains("no animation \"run\" holds now (animations: idle)", build("animation idle: 'Idle' play: $anim", ["anim" => "run"]));
		Assert.stringContains("no joint or object \"Foot\"", build("point foot: joint('Foot')"));
		Assert.stringContains("is not a size", build("scale: 0"));
		Assert.stringContains("line 3", build("\n scale: -1"), "an error says its line");
		Assert.stringContains("no model \"dragon\"", errorOf(() -> builderOf("#t programmable3d() { model: 'dragon' }").buildProgrammable3D("t")));
		Assert.stringContains("programmable3d #t has no parameter \"speed\" (anim)", build("", ["speed" => 2]), "by the block's own name");
		final thing = knight();
		Assert.stringContains("no point \"foot\" (hand, head, tip)", errorOf(() -> thing.point("foot")));
		Assert.isFalse(thing.hasPoint("foot"));
		Assert.stringContains("programmable3d #knight has no parameter \"speed\" (anim, hat, hit, size, team, weapon)", errorOf(() -> thing.setParameter("speed", 2)));
		Assert.isNull(thing.getParameter("speed"));
	}

	// ---- attach ----

	function hero(?params:Map<String, Dynamic>):Programmable3D {
		return builderOf(HERO).buildProgrammable3D("hero", params);
	}

	/** A hero's points and what is on them, in words. */
	static function describeHero(thing:Programmable3D):String {
		final out:Array<String> = [];
		for (p in ["hand", "head"]) {
			final at = thing.point(p);
			final q = at.getRotationQuat();
			out.push(p + " " + at.x + "," + at.y + "," + at.z + " turned " + Math.round(q.x * 1000) + "," + Math.round(q.w * 1000));
			for (a in thing.attachments(p)) {
				final inner = Std.downcast(a, Programmable3D);
				out.push("  on " + p + ": " + a.name + " x" + a.scaleX + " under " + a.parent.name
					+ (inner == null ? "" : " [" + inner.programmableName + " x" + inner.model.scaleX + " " + shadersOf(inner).join("|") + "]"));
			}
		}
		out.push("shaders " + shadersOf(thing).join(" | "));
		return out.join("\n");
	}

	@Test
	public function testAModelAttachedToAPoint():Void {
		final thing = hero();
		Assert.equals(0, thing.attachments("hand").length);
		Assert.same(["knight"], asked, "a model no line holds for is not read");
		thing.setParameter("weapon", "axe");
		Assert.same(["knight", "axe"], asked);
		final axe = thing.attachments("hand")[0];
		Assert.equals("axe", axe.name);
		Assert.equals(thing.point("hand"), axe.parent, "it is the point's child, so it rides the joint with it");
		Assert.floatEquals(2, axe.scaleX);
		// another parameter leaves what is attached as it is
		thing.setParameter("team", 0x00FF00);
		Assert.equals(axe, thing.attachments("hand")[0]);
		// the line no longer holds: it is taken off
		thing.setParameter("weapon", "none");
		Assert.equals(0, thing.attachments("hand").length);
		Assert.isNull(axe.parent);
		// a point's place and turn
		final hand = thing.point("hand");
		Assert.floatEquals(0.5, hand.z);
		Assert.floatEquals(Math.sin(Math.PI / 4), hand.getRotationQuat().x, "rotate: 90, 0, 0 is a quarter turn about x");
		Assert.floatEquals(0, thing.point("head").getRotationQuat().x);
	}

	@Test
	public function testOwnShadersCoverAnAttachedModel():Void {
		final builder = builderOf("
			#gem programmable3d() { model: 'helmet' }
			#t programmable3d(hit:bool=false, held:bool=true, team:color=#FF0000) {
				model: 'knight'
				point hand: joint('Hand')
				point head: 0, 0, 1.8
				@(held => true) attach hand: model('axe')
				attach head: gem()
				shader tint(color: $team)
				@(hit => true) shader flash(color: #FFFFFF, amount: 0.5)
			}
		");
		final thing = builder.buildProgrammable3D("t");
		function onAxe():String {
			final m = thing.attachments("hand")[0].getMaterials()[0];
			final tint = m.mainPass.getShader(Tint3D);
			final flash = m.mainPass.getShader(Flash3D);
			return (tint == null ? "" : "tint " + tint.color.r + "," + tint.color.g + "," + tint.color.b) + (flash == null ? "" : " flash x" + flash.amount);
		}
		// a model attached by file is drawn as part of the thing: a shader line written after it covers it too
		Assert.equals("tint 1,0,0", onAxe());
		thing.setParameter("hit", true);
		Assert.equals("tint 1,0,0 flash x0.5", onAxe());
		thing.setParameter("team", 0x0000FF);
		Assert.equals("tint 0,0,1 flash x0.5", onAxe());
		// one attached while a shader holds has it from the start
		thing.setParameter("held", false);
		thing.setParameter("held", true);
		Assert.equals("tint 0,0,1 flash x0.5", onAxe());
		thing.setParameter("hit", false);
		Assert.equals("tint 0,0,1", onAxe());
		// another programmable3d has shader lines of its own, and takes none of its owner's
		final gem = Std.downcast(thing.attachments("head")[0], Programmable3D);
		Assert.notNull(gem);
		thing.setParameter("hit", true);
		for (m in gem.model.getMaterials()) {
			Assert.isNull(m.mainPass.getShader(Tint3D));
			Assert.isNull(m.mainPass.getShader(Flash3D));
		}
	}

	@Test
	public function testAnAttachedModelFollowsItsFile():Void {
		final thing = hero(["weapon" => "other"]);
		final first = thing.attachments("hand")[0];
		Assert.equals("axe", first.name);
		thing.setParameter("file", "helmet");
		final second = thing.attachments("hand")[0];
		Assert.equals("helmet", second.name);
		Assert.equals(1, thing.attachments("hand").length);
		Assert.isNull(first.parent, "the one before is taken off");
		Assert.stringContains("no model \"dragon\"", errorOf(() -> thing.setParameter("file", "dragon")));
		Assert.equals(second, thing.attachments("hand")[0], "a file that cannot be read leaves what was there");
		Assert.equals("helmet", thing.getParameter("file"));
	}

	@Test
	public function testAnotherProgrammable3DAttached():Void {
		final thing = hero(["gem" => true]);
		final gem = Std.downcast(thing.attachments("head")[0], Programmable3D);
		Assert.notNull(gem);
		Assert.equals("gem", gem.programmableName);
		Assert.equals(thing.point("head"), gem.parent);
		Assert.floatEquals(3, gem.model.scaleX, "given its parameters");
		Assert.stringContains("tint " + (0xC0 / 255), shadersOf(gem)[0], "worked out among the owner's parameters");
		// the owner's parameter set again: the same gem, given it again
		thing.setParameter("team", 0x0000FF);
		Assert.isTrue(gem == thing.attachments("head")[0], "the same gem");
		Assert.stringContains("tint 0,0,1", shadersOf(gem)[0]);
		thing.setParameter("gem", false);
		Assert.equals(0, thing.attachments("head").length);
		thing.setParameter("gem", true);
		Assert.isFalse(gem == thing.attachments("head")[0], "made anew when its line holds again");
	}

	@Test
	public function testAttachedSetWhileShownIsBuiltWithIt():Void {
		final steps:Array<Map<String, Dynamic>> = [
			["weapon" => "axe"],
			["gem" => true],
			["team" => 0x3060C0],
			["weapon" => "other"],
			["file" => "helmet"],
			["gem" => false],
			["weapon" => "none"],
			["gem" => true],
		];
		final thing = hero();
		final all:Map<String, Dynamic> = [];
		for (step in steps) {
			for (key => value in step) {
				thing.setParameter(key, value);
				all.set(key, value);
			}
			Assert.equals(describeHero(hero(all.copy())), describeHero(thing), "after " + step);
		}
		Assert.stringContains("on head: gem x1 under head [gem x3", describeHero(thing));
	}

	@Test
	public function testAttachRefusedWhenRead():Void {
		Assert.stringContains("has no point \"foot\" (points: hand)", parseError("#a programmable3d() { model: 'a' point hand: 0, 0, 0 attach foot: model('b') }"));
		Assert.stringContains("it has no point lines", parseError("#a programmable3d() { model: 'a' attach foot: model('b') }"));
		Assert.stringContains("given as size => value", parseError("#a programmable3d() { model: 'a' point hand: 0, 0, 0 attach hand: gem(size: 2) }"));
		Assert.stringContains("size given twice", parseError("#a programmable3d() { model: 'a' point hand: 0, 0, 0 attach hand: gem(size => 2, size => 3) }"));
		Assert.stringContains("comes rotate", parseError("#a programmable3d() { model: 'a' point hand: 0, 0, 0, spin: 1, 2, 3 }"));
		Assert.equals("", parseError("#a programmable3d() { model: 'a' attach hand: model('b') point hand: rotate: 0, 90, 0 }"), "a point may be written after what is attached to it");
	}

	@Test
	public function testAttachRefusedWhenBuilt():Void {
		function build(lines:String, ?params:Map<String, Dynamic>):String {
			return errorOf(() -> builderOf("
				#plate programmable() { bitmap(generated(color(4, 4, #FF0000))): 0, 0 }
				#gem programmable3d(size:float=1) { model: 'helmet' }
				#t programmable3d(on:bool=false) { model: 'knight' point hand: 0, 0, 0 " + lines + " }
			").buildProgrammable3D("t", params));
		}
		// what a line names is checked when the thing is built, whether the line holds or not
		Assert.stringContains("\"crown\" not found", build("@(on => true) attach hand: crown()"));
		Assert.stringContains("is not a programmable3d", build("@(on => true) attach hand: plate()"));
		Assert.stringContains("has no parameter \"glow\" (size)", build("@(on => true) attach hand: gem(glow => 2)"));
		Assert.stringContains("circular programmable3d reference: t attaches t", build("attach hand: t()"));
		Assert.equals("", build("@(on => true) attach hand: model('dragon')"), "a model is read when its line holds");
		Assert.stringContains("no model \"dragon\"", build("@(on => true) attach hand: model('dragon')", ["on" => true]));
		Assert.stringContains("is not a size", build("attach hand: model('axe'), scale: 0"));
	}

	@Test
	public function testNeedsNameAttachedModels():Void {
		final parsed = bh.multianim.MacroManimParser.parseFile("version: 1.0\n" + StringTools.replace("
			#a programmable3d(w:[axe, sword]=axe) {
				model: 'knight.glb'
				point hand: 0, 0, 0
				attach hand: model('weapons/' + $w + '.glb')
				attach hand: model('shield.glb')
			}
		", "'", '"'), "test", null);
		final needs = bh.multianim.ManimNeeds.ManimNeedsTools.needsOf(parsed);
		Assert.same(["knight.glb", "shield.glb", "weapons/axe.glb", "weapons/sword.glb"], needs.models);
		Assert.isFalse(needs.fromParameters);
	}

	// ---- interactive: a shape that takes the pointer ----

	static inline final CRATE = "
		#crate programmable3d(status:[normal, hover, pressed]=normal, open:bool=false, tag:string='crate', size:float=1) {
			model: 'axe'
			scale: $size
			point top: 0, 0, 2
			interactive(bounds, $tag, bind => 'status', kind => 'box')
			@(open => true) interactive(sphere(0.5), 'lid', debug): top
			interactive(box(1, 2, 4), 'far', events: [click]): 10, 0, 0
			@(status => hover) shader tint(color: #FFD060)
		}

		#ball programmable3d(status:[normal, hover, pressed]=normal, extra:bool=false) {
			model: 'axe'
			interactive(sphere(1), 'ball', autoStatus => 'status')
			@(extra => true) interactive(sphere(0.2), 'dot'): 0, 0, 3
		}

		#plate programmable() {
			interactive(200, 100, 'plate'): 0, 0
		}

		#doll programmable3d(core:bool=true) {
			model: 'axe'
			interactive(box(2, 2, 2), 'body')
			@(core => true) interactive(sphere(0.3), 'core')
		}
	";

	static function ray(x:Float, y:Float, z:Float, dx:Float, dy:Float, dz:Float):h3d.col.Ray {
		return h3d.col.Ray.fromValues(x, y, z, dx, dy, dz);
	}

	static function idsOf(thing:Programmable3D):Array<String> {
		return [for (t in thing.interactives()) t.id];
	}

	/** A scene seen from (-10, 0, 0) towards its middle, in a picture of 200 by 100. */
	static function sceneOf(things:Array<h3d.scene.Object>):h3d.scene.Scene {
		final scene = new h3d.scene.Scene();
		for (t in things)
			scene.addChild(t);
		scene.camera.pos.set(-10, 0, 0);
		scene.camera.target.set(0, 0, 0);
		scene.camera.screenRatio = 2;
		scene.camera.update();
		return scene;
	}

	@Test
	public function testInteractiveLinesHeld():Void {
		final crate = builderOf(CRATE).buildProgrammable3D("crate");
		Assert.same(["crate", "far"], idsOf(crate));
		final first = crate.interactives()[0];
		Assert.isTrue(first.owner == crate);
		Assert.equals("status", new bh.multianim.MultiAnimBuilder.BuilderResolvedSettings(first.metadata).getStringOrDefault("bind", ""));
		Assert.equals("box", new bh.multianim.MultiAnimBuilder.BuilderResolvedSettings(first.metadata).getStringOrDefault("kind", ""));
		Assert.isFalse(first.sphere);
		Assert.floatEquals(0, first.box.xMin, "bounds is the box round the model shown: a cube from 0 to 1");
		Assert.floatEquals(1, first.box.zMax);
		Assert.isTrue(first.space == crate);

		final far = crate.interactives()[1];
		Assert.floatEquals(-0.5, far.box.xMin, "a box has its middle on its place");
		Assert.floatEquals(1, far.box.yMax);
		Assert.floatEquals(2, far.box.zMax);
		Assert.floatEquals(10, far.space.x);
		Assert.equals(bh.ui.UIInteractiveWrapper.EVENT_CLICK,
			new bh.multianim.MultiAnimBuilder.BuilderResolvedSettings(far.metadata).getIntOrDefault("events", 0), "events: as a 2D interactive's");

		crate.setParameter("open", true);
		Assert.same(["crate", "lid", "far"], idsOf(crate));
		Assert.equals(first, crate.interactives()[0], "the same object while its id and metadata are the same");
		final lid = crate.interactives()[1];
		Assert.isTrue(lid.sphere);
		Assert.floatEquals(0.5, lid.radius);
		Assert.equals(crate.point("top"), lid.space, "on a point: it moves and turns with it");
		Assert.equals(1, crate.point("top").numChildren, "debug: the shape is outlined where it is");

		crate.setParameter("open", false);
		Assert.same(["crate", "far"], idsOf(crate));
		Assert.equals(0, crate.point("top").numChildren, "a line that no longer holds takes its outline with it");

		crate.setParameter("size", 2);
		Assert.equals(first, crate.interactives()[0]);
		Assert.floatEquals(2, first.box.xMax, "the model's box is taken again when the block is read");

		crate.setParameter("tag", "chest");
		Assert.same(["chest", "far"], idsOf(crate));
		Assert.notEquals(first, crate.interactives()[0], "another id is another interactive");
	}

	@Test
	public function testBoundsTakeWhatIsAttached():Void {
		final builder = builderOf(HERO + "
			#tall programmable3d(gem:bool=false) {
				model: 'knight'
				point head: 0, 0, 1.8
				@(gem => true) attach head: gem(size => 3)
				interactive(bounds, 'tall')
			}
		");
		final thing = builder.buildProgrammable3D("tall");
		final box = thing.interactives()[0].box;
		Assert.floatEquals(1, box.zMax);
		thing.setParameter("gem", true);
		Assert.floatEquals(4.8, box.zMax, "a cube of 3 on a point 1.8 up");
		Assert.floatEquals(3, box.xMax);
		thing.setParameter("gem", false);
		Assert.floatEquals(1, box.zMax);
	}

	@Test
	public function testBoundsAreOfTheMeshesShownAndTakenAgainAtTheNextFrame():Void {
		final builder = builderOf(HERO + "
			#tall programmable3d(lit:bool=false) {
				model: 'knight'
				interactive(bounds, 'tall', debug)
			}
		");
		final thing = builder.buildProgrammable3D("tall");
		final scene = sceneOf([thing]);
		final box = thing.interactives()[0].box;
		Assert.floatEquals(1, box.zMax, "the outline that debug draws is no part of the thing");
		Assert.floatEquals(0, box.zMin);

		// a parameter is set before the frame places the joints and what follows them:
		// the box is taken once more at the next frame
		thing.setParameter("lit", true);
		thing.model.z = 2;
		Assert.floatEquals(1, box.zMax);
		scene.syncOnly(0);
		Assert.floatEquals(3, box.zMax);
		Assert.floatEquals(2, box.zMin);

		// and not at every frame after it: from there refreshBounds() is the game's to call
		thing.model.z = 0;
		scene.syncOnly(0);
		Assert.floatEquals(3, box.zMax);
		thing.refreshBounds();
		Assert.floatEquals(1, box.zMax);

		// lines a game draws in the model are not its size
		final lines = new h3d.scene.Graphics(thing.model);
		lines.lineStyle(1, 0xFFFFFF);
		lines.moveTo(0, 0, 0);
		lines.lineTo(0, 0, 50);
		thing.refreshBounds();
		Assert.floatEquals(1, box.zMax);

		// nothing shown: a box of no size at the thing's own place, which no ray is asked about for long
		thing.model.visible = false;
		thing.refreshBounds();
		Assert.floatEquals(0, box.zMax);
		Assert.floatEquals(0, box.xMin);
		Assert.isTrue(box.xMax < 1e9, "never the endless box Heaps gives for a mesh it cannot measure");
	}

	@Test
	public function testARayMeetsAShape():Void {
		final crate = builderOf(CRATE).buildProgrammable3D("crate", ["open" => true]);
		sceneOf([crate]);
		final box = crate.interactives()[0];
		final lid = crate.interactives()[1];
		final far = crate.interactives()[2];

		Assert.floatEquals(5, box.rayDistance(ray(-5, 0.5, 0.5, 1, 0, 0)));
		Assert.floatEquals(0, box.rayDistance(ray(0.5, 0.5, 0.5, 1, 0, 0)), "from inside it: at once");
		Assert.equals(-1.0, box.rayDistance(ray(-5, 0.5, 0.5, -1, 0, 0)), "behind where the ray starts");
		Assert.equals(-1.0, box.rayDistance(ray(-5, 3, 0.5, 1, 0, 0)), "beside it");
		Assert.equals(-1.0, box.rayDistance(ray(-5, 3, 0.5, 0, 0, 1)), "along a side it is outside of");
		Assert.floatEquals(4, box.rayDistance(ray(0.5, 0.5, 5, 0, 0, -1)), "from above");
		Assert.floatEquals(Math.sqrt(2) * 3, box.rayDistance(ray(-3, 0.5, -3 + 0.001, 1, 0, 1)), 0.01, "at a slant");

		Assert.floatEquals(4.5, lid.rayDistance(ray(-5, 0, 2, 1, 0, 0)), "a sphere of 0.5 on a point 2 up");
		Assert.equals(-1.0, lid.rayDistance(ray(-5, 0, 2.6, 1, 0, 0)));
		Assert.floatEquals(0, lid.rayDistance(ray(0, 0, 2.1, 1, 0, 0)));

		Assert.floatEquals(14.5, far.rayDistance(ray(-5, 0.5, 0.5, 1, 0, 0)), "a box at 10, half a unit deep towards the ray");
		Assert.equals(-1.0, far.rayDistance(ray(-5, 1.5, 0.5, 1, 0, 0)));

		// the thing moved, turned and made bigger: the shapes with it
		crate.x = 3;
		Assert.floatEquals(8, box.rayDistance(ray(-5, 0.5, 0.5, 1, 0, 0)));
		crate.setScale(2);
		Assert.floatEquals(8, box.rayDistance(ray(-5, 0.5, 0.5, 1, 0, 0)));
		Assert.floatEquals(8, box.rayDistance(ray(-5, 1.9, 1.9, 1, 0, 0)), "twice the size");
		Assert.floatEquals(27, far.rayDistance(ray(-5, 0.5, 0.5, 1, 0, 0)), "at 3 + 2 x 10, one unit deep towards the ray");
		Assert.floatEquals(7, lid.rayDistance(ray(-5, 0, 4, 1, 0, 0)), "the point 4 up, the sphere 1 round it, the thing at 3: met at 2");
		crate.setScale(1);
		crate.setRotation(0, 0, Math.PI / 2);
		// a quarter turn about z: the cube from 0 to 1 in x is now from 0 to 1 in y, and from -1 to 0 in x
		Assert.floatEquals(7, box.rayDistance(ray(-5, 0.5, 0.5, 1, 0, 0)), 1e-6);
		Assert.equals(-1.0, far.rayDistance(ray(-5, 0.5, 0.5, 1, 0, 0)), "the box at 10 along x is now 10 along y");
	}

	static inline final FLAT = "
		#flat programmable3d(status:[normal, hover, pressed]=normal, extra:bool=false, boxed:bool=false) {
			model: 'wedge'
			point side: 0, 0, 5
			@(extra => true) attach side: model('wedge')
			@(boxed => false) interactive(mesh, 'flat', autoStatus => 'status')
			@(boxed => true) interactive(bounds, 'flat', autoStatus => 'status')
		}

		#puppet programmable3d(boxed:bool=false) {
			model: 'puppet'
			@(boxed => false) interactive(mesh, 'puppet')
			@(boxed => true) interactive(bounds, 'puppet')
		}
	";

	@Test
	public function testAMeshIsMetWhereItIsDrawn():Void {
		final builder = builderOf(CRATE + FLAT);
		final flat = builder.buildProgrammable3D("flat");
		sceneOf([flat]);
		final shape = flat.interactives()[0];
		Assert.isTrue(shape.mesh);
		Assert.floatEquals(1, shape.box.zMax, "the box round it is kept: what is asked first, and its rectangle");

		// the triangle (0, 0, 0), (0, 1, 0), (0, 0, 1): the half of its box where y + z is under 1
		Assert.floatEquals(5, shape.rayDistance(ray(-5, 0.2, 0.2, 1, 0, 0)));
		Assert.floatEquals(5, shape.rayDistance(ray(5, 0.2, 0.2, -1, 0, 0)), "from behind it too");
		Assert.equals(-1.0, shape.rayDistance(ray(-5, 0.8, 0.8, 1, 0, 0)), "in its box, and not on it");
		Assert.equals(-1.0, shape.rayDistance(ray(-5, 0.2, 0.2, -1, 0, 0)), "behind where the ray starts");
		Assert.equals(-1.0, shape.rayDistance(ray(-5, 3, 0.2, 1, 0, 0)), "beside its box");
		Assert.floatEquals(5, shape.rayDistance(ray(-5, 0.2, 0.2, 2, 0, 0)), "in units of the world, whatever the length of the ray's direction");
		Assert.floatEquals(5, flat.meshDistance(ray(-5, 0.2, 0.2, 1, 0, 0)), "asked of the thing itself");

		// the same line as a box: the whole of it
		flat.setParameter("boxed", true);
		final boxed = flat.interactives()[0];
		Assert.isFalse(boxed.mesh);
		Assert.floatEquals(5, boxed.rayDistance(ray(-5, 0.8, 0.8, 1, 0, 0)));
		flat.setParameter("boxed", false);
		final again = flat.interactives()[0];

		// the thing moved, turned and made bigger: its triangles with it
		flat.x = 3;
		Assert.floatEquals(8, again.rayDistance(ray(-5, 0.2, 0.2, 1, 0, 0)));
		flat.setScale(2);
		Assert.floatEquals(8, again.rayDistance(ray(-5, 0.8, 0.8, 1, 0, 0)), "twice the size: y + z under 2");
		Assert.equals(-1.0, again.rayDistance(ray(-5, 1.6, 1.6, 1, 0, 0)));
		flat.setScale(1);
		flat.x = 0;

		// what is attached is drawn as part of it
		Assert.equals(-1.0, again.rayDistance(ray(-5, 0.2, 5.2, 1, 0, 0)));
		flat.setParameter("extra", true);
		Assert.floatEquals(5, flat.interactives()[0].rayDistance(ray(-5, 0.2, 5.2, 1, 0, 0)));
		Assert.equals(-1.0, flat.interactives()[0].rayDistance(ray(-5, 0.8, 5.8, 1, 0, 0)));
		flat.setParameter("extra", false);
		Assert.equals(-1.0, flat.interactives()[0].rayDistance(ray(-5, 0.2, 5.2, 1, 0, 0)));

		// a part that is hidden is not met
		for (m in flat.model.getMeshes())
			m.visible = false;
		flat.refreshBounds();
		Assert.equals(-1.0, flat.interactives()[0].rayDistance(ray(-5, 0.2, 0.2, 1, 0, 0)));
	}

	@Test
	public function testWhatIsSeenPastAMeshTakesThePointer():Void {
		final builder = builderOf(CRATE + FLAT);
		final flat = builder.buildProgrammable3D("flat");
		final ball = builder.buildProgrammable3D("ball");
		// the ball behind the triangle, seen past its empty half
		ball.setPosition(4, 0.5, 0.5);
		final scene = sceneOf([flat, ball]);
		final picks = new bh.ui.UIInteractives3D(scene.camera, 200, 100);
		picks.addThing(flat);
		picks.addThing(ball);
		picks.refresh();
		picks.rayAt = (x, y) -> ray(-5, x, y, 1, 0, 0);

		Assert.equals("flat", picks.pick(0.2, 0.2).id);
		Assert.floatEquals(5, picks.pickedDistance);
		Assert.equals("ball", picks.pick(0.8, 0.8).id, "in the triangle's box, where the ball shows");
		Assert.isNull(picks.pick(0.2, 3));

		// as a box it covers the ball there
		flat.setParameter("boxed", true);
		Assert.equals("flat", picks.pick(0.8, 0.8).id);
	}

	@Test
	public function testASkinnedMeshIsMetWhereItsJointsHoldIt():Void {
		final builder = builderOf(FLAT);
		final thing = builder.buildProgrammable3D("puppet");
		final skin = puppetSkin;
		final scene = sceneOf([thing]);
		final shape = thing.interactives()[0];

		// as it stands in its file: the arm's triangle beside the body's
		Assert.floatEquals(5, shape.rayDistance(ray(-5, 0.2, 0.2, 1, 0, 0)), "the body");
		Assert.floatEquals(5, shape.rayDistance(ray(-5, 2.2, 0.2, 1, 0, 0)), "the arm");
		Assert.equals(-1.0, shape.rayDistance(ray(-5, 2.2, 2.2, 1, 0, 0)));
		Assert.floatEquals(3, shape.box.yMax);
		Assert.floatEquals(1, shape.box.zMax);

		// the arm's joint lifts it by 2: the pointer is on it where it is drawn now, and no longer where it was
		final lift = new h3d.Matrix();
		lift.initTranslation(0, 0, 2);
		@:privateAccess {
			skin.jointsData[1].currentRelPos = lift;
			skin.jointsUpdated = true;
		}
		Assert.equals(-1.0, shape.rayDistance(ray(-5, 2.2, 0.2, 1, 0, 0)), "where the arm was, at once");
		// the box round it is taken at a frame (by the layer), or by the code that asks before one
		thing.refreshBounds();
		Assert.floatEquals(5, shape.rayDistance(ray(-5, 2.2, 2.2, 1, 0, 0)), "the arm, lifted");
		Assert.equals(-1.0, shape.rayDistance(ray(-5, 2.2, 0.2, 1, 0, 0)), "where the arm was");
		Assert.floatEquals(5, shape.rayDistance(ray(-5, 0.2, 0.2, 1, 0, 0)), "the body stayed");
		Assert.floatEquals(3, shape.box.zMax, "the box is round the pose");

		// the body's joint moves both
		final aside = new h3d.Matrix();
		aside.initTranslation(0, 10, 0);
		@:privateAccess {
			skin.jointsData[0].currentRelPos = aside;
			skin.jointsUpdated = true;
		}
		thing.refreshBounds();
		Assert.equals(-1.0, shape.rayDistance(ray(-5, 0.2, 0.2, 1, 0, 0)));
		Assert.floatEquals(5, shape.rayDistance(ray(-5, 10.2, 0.2, 1, 0, 0)));
		Assert.floatEquals(5, shape.rayDistance(ray(-5, 12.2, 2.2, 1, 0, 0)));
		Assert.floatEquals(13, shape.box.yMax);
		Assert.floatEquals(10, shape.box.yMin);

		// the thing moved: its joints with it
		thing.x = 3;
		Assert.floatEquals(8, shape.rayDistance(ray(-5, 10.2, 0.2, 1, 0, 0)));
		thing.x = 0;

		// `bounds` of a skinned mesh is the box round its pose too
		thing.setParameter("boxed", true);
		final boxed = thing.interactives()[0];
		Assert.floatEquals(13, boxed.box.yMax);
		Assert.floatEquals(3, boxed.box.zMax);
		Assert.floatEquals(5, boxed.rayDistance(ray(-5, 12.8, 2.8, 1, 0, 0)), "a box: its empty corners too");
		@:privateAccess {
			skin.jointsData[0].currentRelPos = null;
			skin.jointsData[1].currentRelPos = null;
			skin.jointsUpdated = true;
		}
		final picks = new bh.ui.UIInteractives3D(scene.camera, 200, 100);
		picks.addThing(thing);
		picks.refresh();
		Assert.floatEquals(3, boxed.box.yMax, "the layer takes it again every frame");
		Assert.floatEquals(1, boxed.box.zMax);
	}

	@Test
	public function testInteractiveRefused():Void {
		Assert.stringContains("unknown shape \"cone\"", parseError("#a programmable3d() { model: 'a' interactive(cone(1), 'x') }"));
		Assert.stringContains("(mesh, bounds, box(x, y, z), sphere(r))", parseError("#a programmable3d() { model: 'a' interactive(cone(1), 'x') }"));
		Assert.stringContains("takes no place", parseError("#a programmable3d() { model: 'a' interactive(bounds, 'x'): 0, 0, 1 }"));
		Assert.stringContains("mesh is the model itself and takes no place", parseError("#a programmable3d() { model: 'a' interactive(mesh, 'x'): 0, 0, 1 }"));
		Assert.stringContains("interactive: this programmable3d has no point \"head\"", parseError("#a programmable3d() { model: 'a' interactive(sphere(1), 'x'): head }"));
		Assert.equals("", parseError("#a programmable3d() { model: 'a' interactive(sphere(1), 'x'): head point head: 0, 0, 1 }"), "a point may be written after what is on it");
		Assert.equals("", parseError("#a programmable3d(n:float=1) { model: 'a' interactive(box($n, $n * 2, 1), 'x', debug, tip => 'A box'): $n, 0, 0 }"));
		Assert.stringContains("interactive", parseError("#a programmable3d() { model: 'a' bitmap: 1 }"), "the lines a block takes are listed");
		function build(lines:String):String {
			return errorOf(() -> builderOf("#t programmable3d() { model: 'axe' " + lines + " }").buildProgrammable3D("t"));
		}
		Assert.stringContains("is not a size", build("interactive(box(1, 0, 1), 'x')"));
		Assert.stringContains("is not a size", build("interactive(sphere(-1), 'x')"));
	}

	@Test
	public function testOfAThingsShapesTheNearestWrittenOneTakesThePointer():Void {
		// rays along x from -5, through y and z as given; the model is a cube from 0 to 1 each way
		final builder = builderOf("
			#shapes programmable3d(order: [a, b] = a) {
				model: 'axe'
				@(order => a) interactive(box(1, 1, 1), 'front'): -2, 0, 0
				@(order => a) interactive(sphere(0.5), 'back'): 2, 0, 0
				@(order => b) interactive(sphere(0.5), 'back'): 2, 0, 0
				@(order => b) interactive(box(1, 1, 1), 'front'): -2, 0, 0
				interactive(bounds, 'body')
				interactive(box(1, 1, 1), 'left'): 0, 0, 3
				interactive(box(1, 1, 1), 'right'): 0, 0, 3
				interactive(sphere(0.3), 'far'): 3, 0.8, 0.8
				interactive(mesh, 'skin')
			}
		");
		final doll = builder.buildProgrammable3D("shapes");
		final scene = sceneOf([doll]);
		final picks = new bh.ui.UIInteractives3D(scene.camera, 200, 100);
		picks.addThing(doll);
		picks.refresh();
		picks.rayAt = (x, y) -> ray(-5, x, y, 1, 0, 0);
		Assert.equals("front", picks.pick(0.2, 0.2).id, "the nearer of two written shapes, though the other is written after it");
		Assert.floatEquals(2.5, picks.pickedDistance, "and how far it is");
		doll.setParameter("order", "b");
		picks.refresh();
		Assert.equals("front", picks.pick(0.2, 0.2).id, "and when it is written after it");
		// a written shape before the model's own (bounds, mesh), though the model is met first and written after
		Assert.equals("far", picks.pick(0.8, 0.8).id);
		Assert.isTrue(picks.pickedDistance > 7, "the ball's distance, not the model's: " + picks.pickedDistance);
		// two in one place: the one written last, as the later of two 2D elements is on top
		Assert.equals("right", picks.pick(0.2, 3).id);
		// where no written shape is met, the model's: of bounds and mesh the one written last
		Assert.equals("skin", picks.pick(0.6, 0.2).id);
		Assert.floatEquals(5, picks.pickedDistance);
		Assert.isNull(picks.pick(0.2, 8));
	}

	@Test
	public function testTheNearestThingTakesThePointer():Void {
		final builder = builderOf(CRATE);
		final near = builder.buildProgrammable3D("ball");
		final back = builder.buildProgrammable3D("ball");
		back.x = 5;
		final scene = sceneOf([near, back]);
		final picks = new bh.ui.UIInteractives3D(scene.camera, 200, 100);
		final nearSource = picks.addThing(near);
		final backSource = picks.addThing(back);
		Assert.equals(nearSource, picks.addThing(near), "a thing added twice is one source");
		picks.refresh();

		final nearBall = near.interactives()[0];
		final backBall = back.interactives()[0];
		Assert.equals(nearBall, picks.pick(100, 50));
		Assert.floatEquals(9, picks.pickedDistance, 0.1, "from the camera's near plane to the sphere");
		Assert.isNull(picks.pick(2, 2), "nothing in the corner");
		Assert.equals(-1.0, picks.pickedDistance);
		Assert.isNull(picks.pick(300, 50), "outside the picture");

		// each one's rectangle is round its shape as drawn: the nearer the bigger, both about the middle
		final nearObject = nearSource.getInteractives()[0];
		final backObject = backSource.getInteractives()[0];
		Assert.isTrue(nearObject.visible && backObject.visible);
		function size(o:bh.base.MAObject):{w:Int, h:Int} {
			return switch o.multiAnimType {
				case MAInteractive(w, h, _, _): {w: w, h: h};
				default: {w: -1, h: -1};
			};
		}
		Assert.isTrue(size(nearObject).w > size(backObject).w);
		Assert.floatEquals(100, nearObject.x + size(nearObject).w / 2, 1);
		Assert.floatEquals(50, nearObject.y + size(nearObject).h / 2, 1);
		Assert.isTrue(size(nearObject).w > 20 && size(nearObject).w < 100);
		Assert.floatEquals(size(nearObject).w, size(nearObject).h, 2, "a sphere seen straight on");

		// the hit test is the ray's, never the rectangle's
		final nearWrapper = new bh.ui.UIInteractiveWrapper(nearObject, "a", nearSource);
		final backWrapper = new bh.ui.UIInteractiveWrapper(backObject, "b", backSource);
		Assert.equals("a.ball", nearWrapper.id);
		Assert.isTrue(nearWrapper.containsPoint(new h2d.col.Point(100, 50)));
		Assert.isFalse(backWrapper.containsPoint(new h2d.col.Point(100, 50)), "behind the near one");
		Assert.isFalse(nearWrapper.containsPoint(new h2d.col.Point(nearObject.x + 1, nearObject.y + 1)), "in its rectangle's corner, off the sphere");

		// the layer may be anywhere in the 2D scene
		picks.x = 40;
		picks.y = 10;
		picks.refresh();
		Assert.isTrue(nearWrapper.containsPoint(new h2d.col.Point(140, 60)));
		Assert.isFalse(nearWrapper.containsPoint(new h2d.col.Point(100, 50 - 35)));
		picks.x = 0;
		picks.y = 0;

		near.visible = false;
		picks.refresh();
		Assert.equals(backBall, picks.pick(100, 50), "a hidden thing takes nothing");
		Assert.isFalse(nearObject.visible);
		Assert.isTrue(backWrapper.containsPoint(new h2d.col.Point(100, 50)));
		near.visible = true;

		near.remove();
		picks.refresh();
		Assert.equals(backBall, picks.pick(100, 50), "nor one out of its scene");
		scene.addChild(near);

		picks.allows = (hit, ray, distance) -> hit != nearBall;
		Assert.equals(backBall, picks.pick(100, 50), "what the game says is out of reach is left out");
		picks.allows = (hit, ray, distance) -> distance < 5;
		Assert.isNull(picks.pick(100, 50));
		picks.allows = (hit, ray, distance) -> true;

		// a game that holds the pointer looks through the picture's middle
		final own = picks.rayAt;
		picks.rayAt = (x, y) -> own(100, 50);
		Assert.equals(nearBall, picks.pick(3, 3));
		picks.rayAt = own;

		near.x = -30;
		picks.refresh();
		Assert.isFalse(nearObject.visible, "behind the camera: no rectangle");
		Assert.equals(backBall, picks.pick(100, 50));

		picks.removeThing(back);
		Assert.isNull(picks.pick(100, 50));
		Assert.isNull(backObject.parent);
	}

	@Test
	public function testOfOneThingsShapesTheLaterLineIsOnTop():Void {
		final builder = builderOf(CRATE);
		final doll = builder.buildProgrammable3D("doll");
		final scene = sceneOf([doll]);
		final picks = new bh.ui.UIInteractives3D(scene.camera, 200, 100);
		picks.addThing(doll);
		picks.refresh();
		Assert.equals("core", picks.pick(100, 50).id, "the ray goes through both, one inside the other: the one written last");
		Assert.floatEquals(9.6, picks.pickedDistance, 0.1, "how far its own shape is");
		Assert.equals("body", picks.pick(100, 42).id, "beside the core, through the body alone");
		doll.setParameter("core", false);
		Assert.equals("body", picks.pick(100, 50).id);
		doll.setParameter("core", true);

		// a nearer thing still covers it, whatever the farther one's lines
		final front = builder.buildProgrammable3D("doll", ["core" => false]);
		front.x = -4;
		scene.addChild(front);
		picks.addThing(front);
		picks.refresh();
		final hit = picks.pick(100, 50);
		Assert.isTrue(hit != null && hit.owner == front);
		Assert.equals("body", hit.id);
		picks.allows = (hit, ray, distance) -> hit.owner != front;
		Assert.equals("core", picks.pick(100, 50).id);
	}

	@Test
	public function testAScreenTakesThemAsAnyInteractive():Void {
		final builder = builderOf(CRATE);
		final near = builder.buildProgrammable3D("ball");
		final back = builder.buildProgrammable3D("ball");
		back.x = 5;
		final scene = sceneOf([near, back]);
		final screen = new bh.test.UITestHarness.UITestScreen();
		final picks = new bh.ui.UIInteractives3D(scene.camera, 200, 100, screen.getSceneRoot());
		final nearSource = picks.addThing(near);
		screen.addInteractives(nearSource, "a");
		screen.addInteractives(picks.addThing(back), "b");
		picks.refresh();

		final controller = screen.getController();
		function wrap(kind:hxd.Event.EventKind, x:Float, y:Float):bh.ui.controllers.UIController.EventWrapper {
			return {sourceEvent: new hxd.Event(kind), mousePoint: new h2d.col.Point(x, y), scene: null, pointer: bh.ui.controllers.UIController.Pointer.mouse};
		}
		function move(x:Float, y:Float) controller.handleMove(new h2d.col.Point(x, y), wrap(EMove, x, y));
		function click(x:Float, y:Float, release:Bool) controller.handleClick(new h2d.col.Point(x, y), 0, release, wrap(release ? ERelease : EPush, x, y));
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
		Assert.same(["UIEntering a.ball"], events());
		Assert.equals("hover", near.getParameter("status"), "autoStatus sets the thing's own parameter");
		Assert.isNull(back.getParameter("status"));
		Assert.isTrue(screen.getInteractive("a.ball").hovered);

		click(100, 50, false);
		Assert.equals("pressed", near.getParameter("status"));
		click(100, 50, true);
		Assert.isTrue(events().indexOf("UIClick a.ball") >= 0);
		Assert.equals("hover", near.getParameter("status"));

		// the near one steps aside: the one behind it is under the pointer now
		near.y = 20;
		picks.refresh();
		move(100, 51);
		Assert.same(["UILeaving a.ball", "UIEntering b.ball"], events());
		Assert.equals("normal", near.getParameter("status"));
		Assert.equals("hover", back.getParameter("status"));

		// a line that starts to hold is the screen's at once, and only then is the screen told
		var told = 0;
		nearSource.addRebuildListener(() -> told++);
		near.setParameter("status", "normal");
		Assert.equals(0, told, "the same lines: nothing to tell");
		Assert.isNull(screen.getInteractive("a.dot"));
		near.setParameter("extra", true);
		Assert.equals(1, told);
		Assert.notNull(screen.getInteractive("a.dot"));
		near.setParameter("extra", false);
		Assert.isNull(screen.getInteractive("a.dot"));

		// a disabled one lets the pointer through to nothing: the one behind is not under it
		move(2, 2);
		events();
		screen.getInteractive("b.ball").disabled = true;
		move(100, 50);
		Assert.same([], events());
		screen.getInteractive("b.ball").disabled = false;

		// what is drawn over the layer in 2D is over the 3D things for the pointer too
		final plate = builder.buildWithParameters("plate", new Map());
		screen.getSceneRoot().addChild(plate.object);
		screen.addInteractives(plate);
		move(100, 52);
		Assert.same(["UIEntering plate"], events());
		click(100, 52, false);
		click(100, 52, true);
		Assert.isTrue(events().indexOf("UIClick plate") >= 0);
		Assert.equals("normal", back.getParameter("status"));
	}
}
