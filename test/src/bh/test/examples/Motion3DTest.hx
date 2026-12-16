package bh.test.examples;

import bh.base.FPoint;
import bh.base.Model3D;
import bh.base.TweenManager;
import bh.multianim.MultiAnimBuilder;
import bh.multianim.Ride3D;
import utest.Assert;

/**
 * What moves a 3D thing: paths with heights, an `animatedPath` under a thing of a scene, under a
 * camera and under any object (`Ride3D`), tweens on 3D things, a sound heard from where its thing
 * is, and many of one thing. Models are made in code, so no model file is read.
 */
class Motion3DTest extends BuilderTestBase {
	static inline final SET = "
		paths {
			flat path { lineTo(100, 0) }
			ramp path { lineTo(30, 0, z: 40) }
			lob path { bezier(60, 0, z: 0, 30, 0, z: 40) }
			stairs path { lineTo(10, 0)  lineTo(0, 10, z: 5)  lineAbs(0, 0, z: 2)  close }
			helix path { arc(10, 360, z: 20) }
			hop path { moveAbs(5, 5, z: 3)  forward(10, z: 4)  checkpoint(top)  forward(10, z: -4) }
		}

		curves {
			grow curve { points: [(0, 0), (1, 1)] }
		}

		#walk animatedPath {
			path: flat
			type: time
			duration: 2.0
		}
		#climb animatedPath {
			path: ramp
			type: distance
			speed: 25
		}
		#shot animatedPath {
			path: lob
			type: time
			duration: 1.0
			0.5: event('top')
		}
		#sized animatedPath {
			path: flat
			type: time
			duration: 1.0
			0.0: scaleCurve: grow, rotationCurve: grow
		}
		#round animatedPath {
			path: helix
			type: time
			duration: 4.0
			loop: true
		}

		#knight programmable3d(team:color=#C03030) {
			model: 'knight'
		}

		#fx sounds {
			step { file: 'sound/step.wav' }
		}

		#lamp programmable3d(glow:float=0.2, side:[left, right]=left) {
			model: box(1, 1, 1)
			shader flash(color: #FFFFFF, amount: $glow)
			@(side => right) scale: 2
		}

		#walker programmable3d() {
			model: box(1, 1, 1)
			sounds(near: 2, far: 12) { step: 'fx.step' }
		}

		#plain programmable3d() {
			model: box(1, 1, 1)
			sounds { step: 'fx.step' }
		}

		#panel programmable(side:[left, right]=left) {
			bitmap(generated(color(4, 4, #FFFFFF))): 0, 0
		}

		#shot1 camera() { rig: fixed, position: 1, 2, 3, target: 0, 0, 0, along: walk, unit: 0.1 }
		#tour camera(go:bool=true) {
			rig: eye, height: 1
			@(go => true) along: climb, unit: 0.1, face: yes
		}

		#yard scene(walks:bool=true, way:[walk, climb]=walk) {
			guard: knight(): 1, 2, 3, turn: 90, scale: 2, along: $way, unit: 0.1, face: yes
			@(walks => true) arrow: box(1, 1, 1): 0, 0, 0, along: shot, face: climb
			still: sphere(1): 5, 5, 5
			plain: box(1, 1, 1): 0, 0, 0, along: walk
		}
	";

	static function single(name:String):h3d.scene.Object {
		final cube = new h3d.prim.Cube();
		cube.addNormals();
		final root = new h3d.scene.Object();
		root.name = name;
		new h3d.scene.Mesh(cube, root);
		return root;
	}

	function builderOf(source:String, file:String = "test-motion3d"):MultiAnimBuilder {
		final loader = TestResourceLoader.createLoader(false);
		loader.loadModelImpl = file -> switch file {
			case "knight": new Model3D(file, () -> single(file), n -> null, () -> []);
			default: throw 'no model "' + file + '"';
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

	/** Where a thing's own x axis points in the world. */
	static function nose(o:h3d.scene.Object):h3d.Vector {
		final v = new h3d.Vector(1, 0, 0);
		v.transform3x3(o.getAbsPos());
		v.normalize();
		return v;
	}

	// ---- a path with heights ----

	@Test
	public function testAPathWithNoHeightsIsTheFlatPathItWas():Void {
		final paths = builderOf(SET).getPaths();
		final flat = paths.getPath("flat");
		Assert.isFalse(flat.tall);
		near(100, flat.totalLength);
		near(0, flat.getHeight(0.5));
		near(0, flat.getPitch(0.5));
		final state = builderOf(SET).createAnimatedPath("walk").update(1.0);
		near(50, state.position.x);
		near(0, state.height, "no height on a flat path");
		near(0, state.pitch);
	}

	@Test
	public function testALineClimbs():Void {
		final ramp = builderOf(SET).getPaths().getPath("ramp");
		Assert.isTrue(ramp.tall);
		near(50, ramp.totalLength, "measured in three dimensions: 30 along, 40 up");
		near(20, ramp.getHeight(0.5));
		near(15, ramp.getPoint(0.5).x);
		near(Math.atan2(40, 30), ramp.getPitch(0.5), "how it climbs", 1e-3);

		// a speed is along the path, its climb with it: 25 a second over a length of 50
		final ap = builderOf(SET).createAnimatedPath("climb");
		final state = ap.update(1.0);
		near(15, state.position.x);
		near(20, state.height);
		near(Math.atan2(40, 30), state.pitch, null, 1e-3);
		ap.update(1.0);
		Assert.isTrue(ap.getState().done);
		near(40, ap.getState().height);
	}

	@Test
	public function testABeziersControlsHaveHeights():Void {
		final lob = builderOf(SET).getPaths().getPath("lob");
		Assert.isTrue(lob.tall);
		near(0, lob.getHeight(0), "from the ground");
		near(0, lob.getHeight(1), "to the ground");
		Assert.isTrue(lob.getHeight(0.5) > 10, "over it between: " + lob.getHeight(0.5));
		Assert.isTrue(lob.getPitch(0.1) > 0 && lob.getPitch(0.9) < 0, "up, then down");
		Assert.isTrue(lob.totalLength > 60, "longer than its shadow on the ground");
	}

	@Test
	public function testRelativeAndAbsoluteHeightsAndClose():Void {
		final stairs = builderOf(SET).getPaths().getPath("stairs");
		// lineTo(10, 0) flat, lineTo(0, 10, z: 5) climbs 5, lineAbs(0, 0, z: 2) comes down to 2, close goes back to 0
		final l1 = 10.0, l2 = Math.sqrt(100 + 25), l3 = Math.sqrt(200 + 9), l4 = 2.0;
		near(l1 + l2 + l3 + l4, stairs.totalLength);
		near(0, stairs.getHeight(l1 / stairs.totalLength), "the first line is on the ground");
		near(5, stairs.getHeight((l1 + l2) / stairs.totalLength), "a relative z: is a climb", 1e-3);
		near(2, stairs.getHeight((l1 + l2 + l3) / stairs.totalLength), "an absolute one a height", 1e-3);
		near(0, stairs.getHeight(1), "close comes back to the height the path began at");

		final helix = builderOf(SET).getPaths().getPath("helix");
		near(Math.sqrt(Math.pow(2 * Math.PI * 10, 2) + 400), helix.totalLength, "a turn that climbs", 1e-3);
		near(10, helix.getHeight(0.5));

		final hop = builderOf(SET).getPaths().getPath("hop");
		near(3, hop.getHeight(0), "moveAbs sets the height the path is at");
		near(7, hop.getHeight(hop.getCheckpoint("top")), "a checkpoint keeps its rate on a path with heights", 1e-3);
		near(3, hop.getHeight(1));
	}

	@Test
	public function testHeightsGrowWithThePath():Void {
		final paths = builderOf(SET).getPaths();
		final ramp = paths.getPath("ramp", Stretch(new FPoint(0, 0), new FPoint(0, 60)));
		near(60, ramp.getPoint(1).y, "stretched to twice its length along the ground");
		near(80, ramp.getHeight(1), "its heights with it");
		near(100, ramp.totalLength);
	}

	@Test
	public function testWhatAHeightRefuses():Void {
		Assert.stringContains("expected", parseError("paths { a path { lineTo(1, 2, y: 3) } }"));
		Assert.equals("", parseError("paths { a path { lineTo(1, 2, z: 3)  bezier(4, 0, z: 1, 2, 0)  bezierAbs(8, 0, 6, 0, z: 2, 7, 0, z: 3, smoothing: none)  spiral(1, 4, 90, z: 2)  wave(2, 8, 2, z: 1)  moveTo(1, 1, z: 1) } }"));
	}

	// ---- along a path ----

	@Test
	public function testAThingGoesAlongAPath():Void {
		final builder = builderOf(SET);
		final thing = new h3d.scene.Object();
		thing.setRotation(0, 0, Math.PI / 2);
		thing.setScale(2);
		final ride = new Ride3D(builder.createAnimatedPath("climb"), thing);
		ride.setOrigin(1, 2, 3);
		ride.unit = 0.1;
		ride.apply();
		near(1, thing.x, "at the path's start before the first update");
		near(3, thing.z);
		ride.update(1.0);
		near(1 + 1.5, thing.x, "the path's place, in units of the world, from where it starts");
		near(2, thing.y);
		near(3 + 2, thing.z, "and its height");
		near(2, thing.scaleX, "its own size is kept");
		near(0, nose(thing).x, "and its own turn: nothing turns a thing along a path unless face says");
		near(1, nose(thing).y);
		near(0, ride.heading);
		near(hxd.Math.radToDeg(Math.atan2(40, 30)), ride.climb, null, 0.1);
		Assert.isFalse(ride.done);
		ride.update(1.0);
		Assert.isTrue(ride.done);

		final faced = new h3d.scene.Object();
		final r2 = new Ride3D(builder.createAnimatedPath("climb"), faced);
		r2.face = Climb;
		r2.update(1.0);
		near(0.6, nose(faced).x, "nose along the path: 30 along", 1e-2);
		near(0.8, nose(faced).z, "and 40 up", 1e-2);
		r2.face = Heading;
		r2.apply();
		near(1, nose(faced).x, "the heading alone is round z");
		near(0, nose(faced).z);

		// the curves 2D's helpers apply: scale over its own size, rotation (radians, round z) over its own turn
		final sized = new h3d.scene.Object();
		sized.setScale(3);
		final r3 = new Ride3D(builder.createAnimatedPath("sized"), sized);
		r3.update(0.5);
		near(1.5, sized.scaleX, "scaleCurve over its own size");
		near(Math.cos(0.5), nose(sized).x, "rotationCurve turns it round z");
		near(Math.sin(0.5), nose(sized).y);
		r3.restart();
		near(0, sized.x);

		final bare = new Ride3D(builder.createAnimatedPath("walk"));
		bare.update(1.0);
		near(50, bare.at.x, "with nothing to move it is read");
	}

	@Test
	public function testAScenesThingGoesAlongAPath():Void {
		final builder = builderOf(SET);
		final scene = builder.buildScene3D("yard");
		final s3d = new h3d.scene.Scene();
		scene.addTo(s3d);
		final guard = scene.programmable("guard");
		final ride = scene.ride("guard");
		Assert.notNull(ride, "a line with along: has a ride");
		Assert.isNull(scene.ride("still"), "one with none has none");
		near(1, guard.x, "where its line stands it, the path's start");
		final heard:Array<String> = [];
		scene.onPathEvent = (thing, event, _) -> heard.push(thing + ":" + event);

		scene.update(0.5, s3d.camera);
		Assert.isTrue(scene.thing("arrow").z > 10, "a path's heights are up: " + scene.thing("arrow").z);
		Assert.isTrue(nose(scene.thing("arrow")).z != 0, "face: climb tips its nose with the path");
		scene.update(0.5, s3d.camera);
		near(1 + 5, guard.x, "walk: 100 in 2 seconds, a tenth of a unit each");
		near(2, guard.y);
		near(3, guard.z);
		near(2, guard.scaleX, "the line's scale is the thing's own");
		near(0, nose(guard).x, "face: yes turns it the way the path heads, over the line's turn");
		near(1, nose(guard).y);
		near(0, scene.thing("arrow").z, "the shot is back on the ground at its end");
		final plain = scene.thing("plain");
		near(50, plain.x, "unit is 1 when not written");
		near(1, nose(plain).x, "and with no face it keeps its turn");
		Assert.isTrue(heard.indexOf("guard:pathStart") >= 0 && heard.indexOf("arrow:top") >= 0 && heard.indexOf("arrow:pathEnd") >= 0,
			"the path's events: " + heard.join(", "));

		// a parameter that leaves the path alone leaves the ride going
		scene.setParameter("walks", false);
		Assert.isNull(scene.thing("arrow"));
		Assert.isTrue(ride == scene.ride("guard"));
		near(6, guard.x, "read again, it is where the path has it");
		// one that names another path starts on it
		scene.setParameter("way", "climb");
		Assert.isTrue(ride != scene.ride("guard"));
		near(1, guard.x);
		scene.update(1.0, s3d.camera);
		near(1 + 1.5, guard.x);
		near(3 + 2, guard.z);
		scene.remove();
	}

	@Test
	public function testACameraGoesAlongAPath():Void {
		final builder = builderOf(SET);
		final camera = new h3d.Camera();
		final rig = builder.buildCamera3D("shot1");
		Assert.notNull(rig.ride);
		rig.update(1.0, camera);
		near(1 + 5, camera.pos.x, "a fixed rig's place goes along the path from its position");
		near(2, camera.pos.y);
		near(3, camera.pos.z);
		near(0, camera.target.x, "looking at its target still");

		final tour = builder.buildCamera3D("tour");
		tour.update(1.0, camera);
		near(1.5, camera.pos.x, "any other rig's target goes along it");
		near(2 + 1, camera.pos.z, "the path's height under the eye's");
		Assert.isTrue(camera.target.x > camera.pos.x, "face: yes looks the way the path heads");
		tour.setParameter("go", false);
		Assert.isNull(tour.ride);
		tour.update(1.0, camera);
		near(0, camera.pos.x);
	}

	// ---- tweens ----

	@Test
	public function testATweenMovesA3DThing():Void {
		final builder = builderOf(SET);
		final tweens = new TweenManager();
		final thing = new h3d.scene.Object();
		thing.setPosition(1, 2, 3);
		tweens.tween3D(thing, 1.0, [PlaceX(5), PlaceZ(7), Turn(90), Size(2)]);
		Assert.isTrue(tweens.hasTweens3D(thing));
		tweens.update(0.5);
		near(3, thing.x, "from where it is, evenly with no easing");
		near(2, thing.y, "what is not named stays");
		near(5, thing.z);
		near(Math.cos(Math.PI / 4), nose(thing).x, "a turn is degrees round z");
		near(Math.sin(Math.PI / 4), nose(thing).y);
		near(1.5, thing.scaleX);
		near(1.5, thing.scaleZ);
		tweens.update(0.5);
		near(5, thing.x);
		near(1, nose(thing).y);
		near(2, thing.scaleY);
		Assert.isFalse(tweens.hasTweens3D(thing), "done");

		// what a 2D tween has when nothing is given: a duration of 0 is at its end at once
		tweens.tween3D(thing, 0, [PlaceX(9)]);
		tweens.update(0.016);
		near(9, thing.x);
		// and an easing is the easing a 2D tween has
		final flat = new h2d.Object();
		thing.x = 0;
		tweens.tween(flat, 1.0, [X(10)], EaseOutCubic);
		tweens.tween3D(thing, 1.0, [PlaceX(10)], EaseOutCubic);
		tweens.update(0.3);
		Assert.isTrue(flat.x > 3.5, "eased: " + flat.x);
		near(flat.x, thing.x, "the same easing");
		tweens.clear();

		// a curve of the file in place of the easing
		thing.y = 0;
		tweens.tween3D(thing, 1.0, [PlaceY(10)]).setCurve(builder.getCurve("grow"));
		tweens.update(0.25);
		near(2.5, thing.y, "by the file's curve");
		tweens.cancelAll3D(thing);
		tweens.update(0.25);
		near(2.5, thing.y, "cancelled");
		Assert.isFalse(tweens.hasTweens3D(thing));

		// a turn round another axis keeps the others
		final door = new h3d.scene.Object();
		door.setRotation(0, 0, Math.PI / 2);
		tweens.tween3D(door, 1.0, [TurnY(-90)]);
		tweens.update(1.0);
		near(0, nose(door).x);
		near(0, nose(door).y);
		near(1, nose(door).z, "tipped up, still turned round z");

		// in a sequence, among 2D ones, and taken out at its end
		final parent = new h3d.scene.Object();
		final coin = new h3d.scene.Object(parent);
		final last = tweens.createTween3D(coin, 0.5, [PlaceZ(4)]);
		last.removeTargetOnComplete = true;
		tweens.sequence([tweens.createTween(flat, 0.5, [X(0)]), last]);
		tweens.update(0.5);
		near(0, coin.z, "its turn has not come");
		tweens.update(0.25);
		near(2, coin.z);
		tweens.update(0.25);
		near(4, coin.z);
		Assert.isNull(coin.parent, "removed when done");
	}

	@Test
	public function testATweenMovesAShadersInputAndAParameter():Void {
		final builder = builderOf(SET);
		final tweens = new TweenManager();
		final lamp = builder.buildProgrammable3D("lamp");
		near(0.2, lamp.shaderInput("flash", "amount"));
		near(0.2, lamp.parameterNumber("glow"), "a parameter's default is the number it has");
		tweens.tween3D(lamp, 1.0, [Parameter("glow", 1.0)]);
		tweens.update(0.5);
		near(0.6, lamp.parameterNumber("glow"));
		near(0.6, lamp.shaderInput("flash", "amount"), "what the block makes of the parameter follows");
		tweens.update(0.5);
		near(1.0, lamp.shaderInput("flash", "amount"));

		tweens.tween3D(lamp, 1.0, [ShaderInput("flash", "amount", 0)]);
		tweens.update(0.5);
		near(0.5, lamp.shaderInput("flash", "amount"), "the shader's input by name, from what it is");
		near(1.0, lamp.parameterNumber("glow"), "the parameter is not touched");
		tweens.update(0.5);
		near(0, lamp.shaderInput("flash", "amount"));
		lamp.setParameter("glow", 0.4);
		near(0.4, lamp.shaderInput("flash", "amount"), "read again, the line's value is back");

		Assert.stringContains("is a Programmable3D's", errorOf(() -> tweens.tween3D(new h3d.scene.Object(), 1, [ShaderInput("flash", "amount", 0)])));
		Assert.stringContains("no number input", errorOf(() -> lamp.shaderInput("flash", "color")));
		Assert.stringContains("no shader outline line holds", errorOf(() -> lamp.shaderInput("outline", "size")));
		Assert.stringContains("has no parameter \"nope\"", errorOf(() -> lamp.parameterNumber("nope")));
	}

	// ---- an enum by its index ----

	@Test
	public function testAnEnumTakesItsIndexAsA2DProgrammablesDoes():Void {
		final builder = builderOf(SET);
		final lamp = builder.buildProgrammable3D("lamp");
		Assert.isTrue(lamp.acceptsParameterValue("side", 1));
		lamp.setParameter("side", 1);
		Assert.equals("right", lamp.getParameter("side"), "kept as its name");
		near(2, lamp.model.scaleX, "and the block read with it");
		lamp.setParameters(["side" => 0]);
		near(1, lamp.model.scaleX);
		Assert.isFalse(lamp.acceptsParameterValue("side", 2));
		final refused = errorOf(() -> lamp.setParameter("side", 2));
		Assert.stringContains("the enum has 2 values (left, right)", refused);
		Assert.equals("left", lamp.getParameter("side"), "a refused index is not kept");

		// the words a 2D programmable's setParameter refuses one with
		final panel = builder.buildWithParameters("panel", new Map(), null, null, true);
		panel.setParameter("side", 1);
		Assert.stringContains("the enum has 2 values (left, right)", errorOf(() -> panel.setParameter("side", 2)));

		// a scene, a camera and a look share the code
		final scene = builder.buildScene3D("yard");
		scene.setParameter("way", 1);
		Assert.equals("climb", scene.getParameter("way"));
		Assert.notNull(scene.ride("guard"));
		Assert.stringContains("the enum has 2 values (walk, climb)", errorOf(() -> scene.setParameter("way", 5)));
		Assert.equals("climb", scene.getParameter("way"));
	}

	// ---- a sound from a place ----

	@Test
	public function testASoundIsHeardFromWhereItsThingIs():Void {
		final builder = builderOf(SET);
		final log = new bh.audio.LogBackend();
		final audio = new bh.audio.Audio(log);
		audio.addBanks(builder);
		cast(builder.resourceLoader, bh.base.ResourceLoader.CachingResourceLoader).audio = audio;
		final s3d = new h3d.scene.Scene();
		final camera = s3d.camera;
		camera.pos.set(0, -10, 0);
		camera.target.set(0, 0, 0);
		camera.up.set(0, 0, 1);
		camera.update();

		// with no place written a 3D thing's sound is a 2D thing's: as loud as it is, in the middle
		final plain = builder.buildProgrammable3D("plain");
		s3d.addChild(plain);
		plain.setPosition(5, 0, 0);
		@:privateAccess plain.fire("step");
		Assert.equals(1, log.plays("fx.step").length);
		Assert.isNull(log.plays("fx.step")[0].pan, "not placed");
		Assert.equals(0, [for (e in log.entries) if (e.kind == "volume" || e.kind == "pan") e].length, "and its volume is not touched");

		final walker = builder.buildProgrammable3D("walker");
		s3d.addChild(walker);
		walker.setPosition(5, 0, 0);
		// the side of the picture it is seen on is the side it is heard on
		final seen = bh.multianim.CameraRig3D.screenOf(camera, 5, 0, 0, 100, 100);
		final side = seen != null && seen.x > 50 ? 1 : -1;
		log.entries.resize(0);
		@:privateAccess walker.fire("step");
		final d = Math.sqrt(125);
		final played = log.plays("fx.step");
		Assert.equals(1, played.length);
		near(side * 5 / d, played[0].pan, "heard on the side it is seen on, by the angle it is at");
		final level = [for (e in log.entries) if (e.kind == "volume") e];
		Assert.equals(1, level.length);
		near(played[0].volume * (1 - (d - 2) / 10), level[0].volume, "quieter with distance: full within near, none past far");

		// it follows the thing while it sounds
		log.entries.resize(0);
		walker.setPosition(-1, -9, 0);
		@:privateAccess walker.hearAgain();
		final pans = [for (e in log.entries) if (e.kind == "pan") e];
		Assert.isTrue(pans.length == 1 && pans[0].pan * side < 0, "now on the other side: " + pans[0].pan);
		final levels = [for (e in log.entries) if (e.kind == "volume") e];
		near(played[0].volume, levels[0].volume, "within near: as loud as it is");

		// past far nothing is played
		log.entries.resize(0);
		walker.setPosition(0, 30, 0);
		@:privateAccess walker.fire("step");
		Assert.equals(0, log.plays("fx.step").length);

		// another camera to hear from
		final ear = new h3d.Camera();
		ear.pos.set(0, 29, 0);
		ear.target.set(0, 40, 0);
		ear.up.set(0, 0, 1);
		ear.update();
		bh.multianim.Programmable3D.listener = ear;
		@:privateAccess walker.fire("step");
		bh.multianim.Programmable3D.listener = null;
		Assert.equals(1, log.plays("fx.step").length);
		near(0, log.plays("fx.step")[0].pan);
	}

	@Test
	public function testWhatSoundsFromAPlaceRefuse():Void {
		final thing = "#a programmable3d() { model: box(1, 1, 1)  ";
		Assert.stringContains("unknown \"loud\"", parseError(thing + "sounds(loud: 2) { step: 'fx.step' } }"));
		Assert.stringContains("far is farther", parseError(thing + "sounds(near: 5, far: 2) { step: 'fx.step' } }"));
		Assert.stringContains("plain number", parseError("#a programmable3d(n:float=1) { model: box(1, 1, 1)  sounds(near: $n) { step: 'fx.step' } }"));
		Assert.stringContains("near given twice", parseError(thing + "sounds(near: 1, near: 2) { step: 'fx.step' } }"));
		Assert.equals("", parseError(thing + "sounds() { step: 'fx.step' } }"));
	}

	// ---- a hot reload ----

	static inline final LIVE = "live-motion3d";

	static function live(length:Int, unit:String):String {
		return "
			paths { flat path { lineTo(" + length + ", 0) } }
			#walk animatedPath {
				path: flat
				type: time
				duration: 2.0
			}
			#crate programmable3d() { model: box(1, 1, 1) }
			#shot camera() { rig: fixed, position: 0, 0, 5, along: walk, unit: " + unit + " }
			#yard scene() {
				camera: shot
				guard: crate(): 1, 0, 0, along: walk, unit: " + unit + "
			}
		";
	}

	@Test
	public function testWhatGoesAlongAPathIsReadAgainFromItsFile():Void {
		final a = builderOf(live(100, "0.1"), LIVE);
		final b = builderOf(live(200, "0.2"), LIVE);
		final scene = a.buildScene3D("yard");
		final s3d = drawnScene();
		scene.addTo(s3d);
		scene.update(1.0, s3d.camera);
		near(1 + 5, scene.thing("guard").x);
		near(5, s3d.camera.pos.x);
		final ride = scene.ride("guard");

		final done = bh.multianim.Live3D.builderReplaced(LIVE, b);
		Assert.isTrue(done.indexOf("scene:yard") >= 0, "the scene is read again: " + done.join(", "));
		Assert.isTrue(scene.ride("guard") != null && scene.ride("guard") != ride, "its ride is made again, of the path as the file has it now");
		near(1, scene.thing("guard").x, "from the path's start");
		scene.update(1.0, s3d.camera);
		near(1 + 20, scene.thing("guard").x, "the path and the unit the file has now");
		near(20, s3d.camera.pos.x, "and its camera's");
		scene.remove();
	}

	// ---- what is there when nothing is written ----

	@Test
	public function testWhatMotionHasWhenNothingIsWrittenIsWhat2DHas():Void {
		final builder = builderOf(SET);
		// an animatedPath is the block 2D has: it does not loop or turn back, and a slot with no curve is 1 (a rotation 0)
		final path = builder.createAnimatedPath("walk");
		Assert.isFalse(path.loop);
		Assert.isFalse(path.pingPong);
		final state = path.update(1.0);
		near(1, state.scale);
		near(1, state.alpha);
		near(0, state.rotation);
		near(0, state.height, "a path with no z: is on the ground");

		// a thing on a path: the place, the scale and the rotation curve, and no turn along the path, as 2D's helpers
		final ride = new Ride3D(builder.createAnimatedPath("walk"), new h3d.scene.Object());
		Assert.equals(Ride3DFace.Keep, ride.face);
		near(1, ride.unit);
		Assert.isFalse(ride.paused);
		final scene = builder.buildScene3D("yard");
		Assert.equals(Ride3DFace.Keep, scene.ride("plain").face, "a scene's along: with no face");
		near(1, scene.ride("plain").unit, "and no unit");
		final rig = builder.buildCamera3D("shot1");
		Assert.isFalse(@:privateAccess rig.faceAlong, "a camera's along: with no face");
		near(1, @:privateAccess builderOf(SET + "#bare camera() { along: walk }").buildCamera3D("bare").ride.unit);

		// a tween: no easing is linear, it starts from where the thing is, and it does not take its thing away
		final tweens = new TweenManager();
		final flat = new h2d.Object();
		final thing = new h3d.scene.Object();
		flat.x = 2;
		thing.x = 2;
		tweens.tween(flat, 1.0, [X(10)]);
		final t = tweens.tween3D(thing, 1.0, [PlaceX(10)]);
		Assert.isFalse(t.removeTargetOnComplete);
		Assert.isNull(t.curve);
		tweens.update(0.25);
		near(4, flat.x);
		near(flat.x, thing.x, "as the 2D tween beside it");

		// a sound: where its thing is only when the thing says so
		Assert.isNull(@:privateAccess builder.buildProgrammable3D("plain").def.heard, "sounds { } is played as a 2D thing's");
		final heard = @:privateAccess builderOf("#a programmable3d() { model: box(1, 1, 1)  sounds() { step: 'fx.step' } }").buildProgrammable3D("a").def.heard;
		near(bh.multianim.MacroManimParser.HEARD_NEAR_3D, heard.near);
		near(bh.multianim.MacroManimParser.HEARD_FAR_3D, heard.far);
		near(1, heard.near);
		near(50, heard.far);
	}

	// ---- many of one thing ----

	static function drawnScene():h3d.scene.Scene {
		final s3d = new h3d.scene.Scene();
		@:privateAccess s3d.onAdd();
		return s3d;
	}

	@Test
	public function testManyOfOneThingAreDrawnTogether():Void {
		final builder = builderOf(SET);
		final many = builder.buildMany3D("lamp");
		final s3d = drawnScene();
		s3d.addChild(many);
		Assert.equals(1, many.batches(), "one mesh, one batch for all of them");
		Assert.notNull(many.thing);
		Assert.isFalse(many.thing.visible, "the thing itself is not drawn");
		final batch = @:privateAccess many.parts[0].batch;

		final a = many.add(1, 2, 3, 90, 2);
		final b = many.add(4, 0, 0);
		Assert.equals(2, many.count);
		s3d.syncOnly(0);
		Assert.equals(2, batch.instanceCount);
		final box = batch.primitive.getBounds();
		near(4.5, box.xMax, "a box of 1 at 4");
		near(4, box.zMax, "one twice its size at a height of 3");
		near(0, box.xMin, "turned, it is as wide");
		near(-0.5, box.zMin);

		many.place(b, 10, 0, 0);
		many.tint(b, 0xFF0000);
		s3d.syncOnly(0);
		near(10.5, batch.primitive.getBounds().xMax, "moved");
		many.removeAt(a);
		Assert.equals(1, many.count);
		Assert.isFalse(many.has(a));
		s3d.syncOnly(0);
		Assert.equals(1, batch.instanceCount);
		Assert.equals(a, many.add(0, 0, 0), "what a removed one was known by is given again");
		Assert.stringContains("no thing 7", errorOf(() -> many.place(7, 0, 0, 0)));

		// the thing's parameters are every one's
		many.thing.setParameter("side", "right");
		final again = @:privateAccess many.parts[0].batch;
		Assert.isTrue(again != batch && batch.parent == null, "read again, drawn again");
		s3d.syncOnly(0);
		Assert.equals(2, again.instanceCount);
		near(11, again.primitive.getBounds().xMax, "the block's scale: 2");

		// the whole lot moves with what holds it
		many.x = 100;
		s3d.syncOnly(0);
		near(111, again.primitive.getBounds().xMax);
		many.clear();
		Assert.equals(0, many.count);

		// of any object as it stands
		final plain = bh.multianim.Many3D.of(bh.multianim.Shapes3D.make("sphere", [1], 0x00FF00), s3d);
		Assert.equals(1, plain.batches());
		Assert.isNull(plain.thing);
		plain.add(0, 0, 0);
		s3d.syncOnly(0);
		near(1, @:privateAccess plain.parts[0].batch.primitive.getBounds().zMax);
	}

	@Test
	public function testWhatAlongRefuses():Void {
		Assert.stringContains("unit and face go with along", parseError("#a scene() { sphere(1): 0, 0, 0, unit: 2 }"));
		Assert.stringContains("no animatedPath \"nope\"", errorOf(() -> builderOf(SET + "#a scene() { sphere(1): 0, 0, 0, along: nope }").buildScene3D("a")));
		Assert.stringContains("no animatedPath \"knight\"",
			errorOf(() -> builderOf(SET + "#a scene(on:bool=false) { @(on => true) sphere(1): 0, 0, 0, along: knight }").buildScene3D("a")));
		Assert.stringContains("is not a size", errorOf(() -> builderOf(SET + "#a scene() { sphere(1): 0, 0, 0, along: walk, unit: 0 }").buildScene3D("a")));
		Assert.stringContains("no animatedPath \"nope\"", errorOf(() -> builderOf(SET + "#a camera() { along: nope }").buildCamera3D("a")));
		Assert.stringContains("unit and face go with along", errorOf(() -> builderOf(SET + "#a camera() { unit: 2 }").buildCamera3D("a")));
	}
}
