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
			sounds(fullWithin: 2, silentPast: 12) { step: 'fx.step' }
		}

		#heard scene() {
			actor: walker(): 5, 0, 0
		}

		#plain programmable3d() {
			model: box(1, 1, 1)
			sounds { step: 'fx.step' }
		}

		#panel programmable(side:[left, right]=left) {
			bitmap(generated(color(4, 4, #FFFFFF))): 0, 0
		}

		#shot1 camera() { rig: fixed, position: 1, 2, 3, target: 0, 0, 0, along: walk, pathScale: 0.1 }
		#tour camera(go:bool=true) {
			rig: eye, height: 1
			@(go => true) along: climb, pathScale: 0.1, face: yes
		}

		#yard scene(walks:bool=true, way:[walk, climb]=walk) {
			guard: knight(): 1, 2, 3, turn: 90, scale: 2, along: $way, pathScale: 0.1, face: yes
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

	@Test
	public function testAPathsNumbersTakeFractions():Void {
		final source = "
			#fractions programmable(n: int = 5) { text(dd, 'x', #FFFFFF): 0, 0 }
			paths {
				#half path { lineTo(1.5, 2)  forward(-1.5)  lineAbs(0.25, -0.5, z: 1.5) }
				#bend path { forward(1.5)  arc(1.5, 90)  spiral(0.5, 1.5, 90)  wave(0.5, 2.5, 2) }
				#curl path { moveTo(0.5, 0.5)  bezier(1.5, 0, 0.75, 0.5)  bezierAbs(4.5, 0.5, 3.25, 1.5, 3.75, -0.5) }
				#whole path { lineTo(5 / 2, 0)  forward(7 div 2)  forward(3 * 0.5) }
			}
		";
		Assert.equals("", parseError(source));
		final paths = builderOf(source).getPaths();
		final half = paths.getPath("half");
		final l1 = 2.5, l2 = 1.5;
		near(1.5 * (1 - 1.5 / 2.5), half.getPoint((l1 + l2) / half.totalLength).x, "back 1.5 along a line to 1.5, 2", 1e-3);
		near(0.25, half.getPoint(1).x);
		near(-0.5, half.getPoint(1).y);
		near(1.5, half.getHeight(1));
		final bend = paths.getPath("bend");
		near(3.0, bend.getPoint((1.5 + 1.5 * Math.PI / 2) / bend.totalLength).x, "forward 1.5, then a quarter turn of radius 1.5", 1e-3);
		near(1.5, bend.getPoint((1.5 + 1.5 * Math.PI / 2) / bend.totalLength).y, "", 1e-3);
		final curl = paths.getPath("curl");
		near(0.5, curl.getPoint(0).x);
		near(4.5, curl.getPoint(1).x);
		near(0.5, curl.getPoint(1).y);
		// what was taken before gives what it gave: an expression of whole numbers is worked out as before
		final whole = paths.getPath("whole");
		near(2.5 + 3 + 1.5, whole.totalLength, "5 / 2 is 2.5 here as it was, 7 div 2 is 3, and 3 * 0.5 is 1.5");
		near(7, whole.getPoint(1).x);
		// a place of a 2D element takes whole numbers still
		Assert.stringContains("whole number", parseError("#a programmable() { text(dd, 'x', #FFFFFF): 1.5, 2 }"));
	}

	@Test
	public function testACurvesNumberMaySayItsAngle():Void {
		final source = "
			curves {
				#lean curve { points: [(0, 0), (0.5, 90deg), (1, 0.5turn)] }
				#sway curve { points: [(0, -45deg), (1, 1.5rad)] }
				#line curve { easing: linear }
				#round curve { scale: line, 360deg }
				#once curve { scale: line, 1turn }
				#swing curve { [0.0 .. 0.5] linear (0, 90deg), [0.5 .. 1.0] linear (90deg, -0.25turns) }
				#plain curve { points: [(0, 0), (1, 90)] }
			}
		";
		Assert.equals("", parseError(source));
		final builder = builderOf(source);
		// an angle with its unit is radians, which is what a rotationCurve is read as
		near(Math.PI / 2, builder.getCurve("lean").getValue(0.5), "90deg");
		near(Math.PI, builder.getCurve("lean").getValue(1), "0.5turn");
		near(-Math.PI / 4, builder.getCurve("sway").getValue(0), "-45deg");
		near(1.5, builder.getCurve("sway").getValue(1), "1.5rad is as written");
		near(Math.PI, builder.getCurve("round").getValue(0.5), "half of 360deg");
		near(2 * Math.PI, builder.getCurve("once").getValue(1), "1turn");
		near(Math.PI / 4, builder.getCurve("swing").getValue(0.25));
		near(-Math.PI / 2, builder.getCurve("swing").getValue(1));
		// a number with no unit is the number it was
		near(90, builder.getCurve("plain").getValue(1));
		// a time takes none
		Assert.notEquals("", parseError("curves { #a curve { points: [(0deg, 0), (1, 1)] } }"));
	}

	// ---- along a path ----

	@Test
	public function testAThingGoesAlongAPath():Void {
		final builder = builderOf(SET);
		// a path written in the world's own coordinates (a shot from one place to another) is gone along as
		// written, wherever the thing is when its ride is made
		final shot = new h3d.scene.Object();
		shot.setPosition(5, 6, 0);
		final flight = new Ride3D(builder.createProjectilePath("walk", new bh.base.FPoint(5, 6), new bh.base.FPoint(20, 6)), shot);
		near(5, shot.x, "at the path's start");
		near(6, shot.y);
		near(0, flight.x, "the path's 0, 0 is the world's until setOrigin says");
		flight.update(1.0);
		near(12.5, shot.x, "half way");
		near(6, shot.y);
		flight.update(1.5);
		Assert.isTrue(flight.done);
		near(20, shot.x, "at its end");
		near(6, shot.y);
		final thing = new h3d.scene.Object();
		thing.setRotation(0, 0, Math.PI / 2);
		thing.setScale(2);
		final ride = new Ride3D(builder.createAnimatedPath("climb"), thing);
		ride.setOrigin(1, 2, 3);
		ride.pathScale = 0.1;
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
	public function testA3DThingOfAGroupIsTakenOutAtItsEnd():Void {
		final tweens = new TweenManager();
		final parent = new h3d.scene.Object();
		final coin = new h3d.scene.Object(parent);
		final rise = tweens.createTween3D(coin, 0.5, [PlaceZ(4)]);
		rise.removeTargetOnComplete = true;
		tweens.group([rise]);
		tweens.update(0.5);
		near(4, coin.z);
		Assert.isNull(coin.parent, "removed when done, in a group as in a sequence");
	}

	@Test
	public function testATween3DRefusedTakesNothingFromThePool():Void {
		final builder = builderOf(SET);
		final tweens = new TweenManager();
		final lamp = builder.buildProgrammable3D("lamp");
		final refused = () -> tweens.createTween3D(lamp, 1, [PlaceZ(1), Parameter("nope", 1)]);
		Assert.stringContains("nope", errorOf(() -> refused()));
		final pooled = @:privateAccess bh.base.TweenManager.Tween._pool.length;
		final made = bh.base.TweenManager.Tween.creationCount;
		final entries = bh.base.TweenManager.TweenPropertyEntry.creationCount;
		for (i in 0...8)
			errorOf(() -> refused());
		Assert.equals(pooled, @:privateAccess bh.base.TweenManager.Tween._pool.length, "a tween refused where it is made goes back to the pool");
		Assert.equals(0, bh.base.TweenManager.Tween.creationCount - made, "and no tween is made in its place");
		Assert.equals(0, bh.base.TweenManager.TweenPropertyEntry.creationCount - entries, "nor its entries");
	}

	@Test
	public function testATweenGoesOnWhenItsShadersLineNoLongerHolds():Void {
		final builder = builderOf("
			#beacon programmable3d(lit:bool=true) {
				model: box(1, 1, 1)
				@(lit => true) shader flash(color: #FFFFFF, amount: 0.2)
			}
		");
		final tweens = new TweenManager();
		final beacon = builder.buildProgrammable3D("beacon");
		tweens.tween3D(beacon, 1.0, [ShaderInput("flash", "amount", 1)]);
		tweens.update(0.5);
		near(0.6, beacon.shaderInput("flash", "amount"));
		beacon.setParameter("lit", false);
		Assert.isNull(beacon.shaderInputNow("flash", "amount"), "no line of the shader holds");
		Assert.equals("", errorOf(() -> tweens.update(0.25)), "the tween goes on, and moves nothing");
		beacon.setParameter("lit", true);
		near(0.2, beacon.shaderInput("flash", "amount"), "its line holds again: what the line says");
		Assert.equals("", errorOf(() -> tweens.update(0.25)));
		near(1.0, beacon.shaderInput("flash", "amount"), "and the tween ends where it was going");

		// started while no line holds: from 0, and nothing is thrown
		beacon.setParameter("lit", false);
		Assert.equals("", errorOf(() -> {
			tweens.tween3D(beacon, 1.0, [ShaderInput("flash", "amount", 1)]);
			tweens.update(0.5);
		}));
		beacon.setParameter("lit", true);
		tweens.update(0.25);
		near(0.75, beacon.shaderInput("flash", "amount"));
		beacon.setShaderInput("flash", "amount", 0.3);
		near(0.3, beacon.shaderInput("flash", "amount"));
		beacon.setParameter("lit", false);
		Assert.equals("", errorOf(() -> beacon.setShaderInput("flash", "amount", 0.5)), "set by hand with no line holding: nothing");
		Assert.stringContains("no shader flash line holds", errorOf(() -> beacon.shaderInput("flash", "amount")), "asked what it is, it says none holds");
		Assert.stringContains("no number input", errorOf(() -> beacon.setShaderInput("flash", "color", 0.5)));
		// a shader the block has no line of at all is refused where the tween is made
		Assert.stringContains("has no shader outline line", errorOf(() -> tweens.tween3D(beacon, 1, [ShaderInput("outline", "size", 1)])));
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
		Assert.stringContains("no number input", errorOf(() -> tweens.tween3D(lamp, 1, [ShaderInput("flash", "color", 0)])), "refused where the tween is made");
		Assert.stringContains("no number input", errorOf(() -> lamp.shaderInput("flash", "color")));
		Assert.stringContains("no shader outline line holds", errorOf(() -> lamp.shaderInput("outline", "size")));
		Assert.stringContains("has no parameter \"nope\"", errorOf(() -> lamp.parameterNumber("nope")));
	}

	@Test
	public function testATweenOnAWholeNumberEndsOnItsTarget():Void {
		final builder = builderOf("
			#bar programmable3d(hp:int=0, n:uint=0, lv:0..10=10, tone:color=#FF0000, on:bool=false, mode:[a, b]=a) {
				model: box(1, 1, 1)
				scale: 1 + $hp * 0.01
			}
		");
		final bar = builder.buildProgrammable3D("bar");
		final tweens = new TweenManager();
		// an easing that ends a hair short of 1
		tweens.tween3D(bar, 1.0, [Parameter("hp", 50)], EaseInBack);
		for (i in 0...11)
			tweens.update(0.1);
		Assert.equals(50, (bar.getParameter("hp") : Int), "on its target, not one under it");
		tweens.tween3D(bar, 1.0, [Parameter("hp", 54)]);
		tweens.update(0.5);
		Assert.equals(52, (bar.getParameter("hp") : Int), "on its way, the nearest whole number");
		tweens.update(0.5);
		Assert.equals(54, (bar.getParameter("hp") : Int));
		// one that goes back before it goes on: a uint is not asked to go under 0, nor a range past its end
		tweens.tween3D(bar, 1.0, [Parameter("n", 8)], EaseInBack);
		tweens.tween3D(bar, 1.0, [Parameter("lv", 0)], EaseInBack);
		for (i in 0...11)
			tweens.update(0.1);
		Assert.equals(8, (bar.getParameter("n") : Int));
		Assert.equals(0, (bar.getParameter("lv") : Int));
		tweens.tween3D(bar, 1.0, [Parameter("lv", 10)], EaseOutBack);
		for (i in 0...11)
			tweens.update(0.1);
		Assert.equals(10, (bar.getParameter("lv") : Int));

		// what is no number is refused where the tween is made, not at its first frame
		final tone:Dynamic = bar.getParameter("tone");
		Assert.stringContains("has no parameter \"nope\"", errorOf(() -> tweens.tween3D(bar, 1, [Parameter("nope", 1)])));
		Assert.stringContains("is no number", errorOf(() -> tweens.tween3D(bar, 1, [Parameter("mode", 1)])), "an enum");
		Assert.stringContains("is no number", errorOf(() -> tweens.tween3D(bar, 1, [Parameter("on", 1)])), "a bool");
		Assert.stringContains("is no number", errorOf(() -> tweens.tween3D(bar, 1, [Parameter("tone", 1)])), "a colour: half way between two is no colour");
		tweens.update(0.1);
		Assert.isTrue(tone == bar.getParameter("tone"), "and nothing of it was started");
	}

	// ---- an enum whose choices are numbers or bools ----

	@Test
	public function testABlocksNumberAndBoolChoicesAreTakenAsSuch():Void {
		final crate = BuilderTestBase.builderFromSource("
			#crate programmable3d(size:[1, 2, 4]=1, off:[true, false]=false) {
				model: box(1, 1, 1)
				@(size=>1) scale: 1
				@(size=>2) scale: 2
				@(size=>4) scale: 4
				@(off=>true) scale: 8
			}
		").buildProgrammable3D("crate", ["size" => 2]);
		function wide():Float {
			final b = crate.getBounds();
			return Math.round(b.xMax - b.xMin);
		}
		Assert.equals(2.0, wide(), "a build's 2 is the choice 2, not the one at index 2");
		crate.setParameter("size", 4);
		Assert.equals(4.0, wide(), "4 is a choice, past the indices");
		crate.setParameter("size", 0);
		Assert.equals(1.0, wide(), "0 is no choice: an index");
		Assert.isTrue(crate.acceptsParameterValue("off", true) && crate.acceptsParameterValue("size", 4));
		Assert.isFalse(crate.acceptsParameterValue("size", 7));
		crate.setParameter("off", true);
		Assert.equals(8.0, wide(), "a Bool is the choice of its name");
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
		Assert.equals(1, log.plays("fx.step").length);
		near(0, log.plays("fx.step")[0].pan);

		// a thing in a view is heard from the view's camera, whatever the game's world is heard from
		final s2d = new h2d.Scene();
		final view = new bh.ui.View3D(32, 32, s2d);
		view.s3d.camera.pos.set(0, -10, 0);
		view.s3d.camera.target.set(0, 0, 0);
		view.s3d.camera.update();
		final shown = builder.buildProgrammable3D("walker");
		view.add(shown);
		shown.setPosition(5, 0, 0);
		log.entries.resize(0);
		@:privateAccess shown.fire("step");
		Assert.equals(1, log.plays("fx.step").length, "heard: it is 11 from the view's camera, and 30 from the game's ear");
		near(side * 5 / d, log.plays("fx.step")[0].pan, "on the side the view shows it");
		// another camera for the view's things, and one for a scene's
		final near2 = new h3d.Camera();
		near2.pos.set(5, -1, 0);
		near2.target.set(5, 0, 0);
		near2.up.set(0, 0, 1);
		near2.update();
		view.listener = near2;
		log.entries.resize(0);
		@:privateAccess shown.fire("step");
		near(0, log.plays("fx.step")[0].pan, "heard from the view's listener: straight ahead of it");
		view.listener = null;
		final stage = builder.buildScene3D("heard");
		view.show(stage);
		final actor = stage.programmable("actor");
		log.entries.resize(0);
		@:privateAccess actor.fire("step");
		near(side * 5 / d, log.plays("fx.step")[0].pan, "a scene's things from its view's camera");
		stage.listener = near2;
		log.entries.resize(0);
		@:privateAccess actor.fire("step");
		near(0, log.plays("fx.step")[0].pan, "or from the scene's own");
		log.entries.resize(0);
		@:privateAccess shown.fire("step");
		near(side * 5 / d, log.plays("fx.step")[0].pan, "which is not the view's other things'");
		// a scene in the game's own scene: the game's listener, or the scene's
		final field = builder.buildScene3D("heard");
		field.addTo(s3d);
		final runner = field.programmable("actor");
		runner.setPosition(0, 30, 0);
		log.entries.resize(0);
		@:privateAccess runner.fire("step");
		near(0, log.plays("fx.step")[0].pan, "heard from the game's ear, 1 away");
		field.listener = camera;
		log.entries.resize(0);
		@:privateAccess runner.fire("step");
		Assert.equals(0, log.plays("fx.step").length, "from the scene's own: 40 away, past far");
		field.remove();
		bh.multianim.Programmable3D.listener = null;
		view.dispose();
	}

	/** A thing's turn round z, x or y as seen, degrees between -180 and 180. */
	static function turnOf(thing:h3d.scene.Object, axis:String):Float {
		final e = thing.getRotationQuat().toEuler();
		return hxd.Math.radToDeg(axis == "x" ? e.x : axis == "y" ? e.y : e.z);
	}

	@Test
	public function testTurnsOfOneThingShareItsRotation():Void {
		final tweens = new bh.base.TweenManager();
		// (in a scene: the angles of an object of the game's own are kept while it is in one)
		final world = new h3d.scene.Scene();
		// round z and round x, each in a tween of its own: both hold
		final door = new h3d.scene.Object(world);
		tweens.tween3D(door, 1, [Turn(90)]);
		tweens.tween3D(door, 1, [TurnX(40)]);
		tweens.update(0.5);
		near(45, turnOf(door, "z"), "half way round z", 0.01);
		near(20, turnOf(door, "x"), "and half way round x, in another tween", 0.01);
		tweens.update(0.5);
		near(90, turnOf(door, "z"), "", 0.01);
		near(40, turnOf(door, "x"), "", 0.01);
		// one started while another runs keeps what the other has turned so far
		tweens.tween3D(door, 1, [Turn(0)]);
		tweens.update(0.5);
		tweens.tween3D(door, 0.5, [TurnX(0)]);
		tweens.update(0.25);
		near(22.5, turnOf(door, "z"), "", 0.01);
		near(20, turnOf(door, "x"), "", 0.01);
		tweens.update(0.25);
		near(0, turnOf(door, "z"), "", 0.01);
		near(0, turnOf(door, "x"), "", 0.01);

		// a turn goes on from the angle the thing was last given, past 180: 200 to 220 is 20, not 380
		final coin = new h3d.scene.Object(world);
		tweens.tween3D(coin, 1, [Turn(200)]);
		tweens.update(1);
		near(-160, turnOf(coin, "z"), "at 200", 0.01);
		tweens.tween3D(coin, 1, [Turn(220)]);
		tweens.update(0.5);
		near(-150, turnOf(coin, "z"), "half way from 200 to 220 is 210, not the long way round", 0.01);
		tweens.update(0.5);
		near(-140, turnOf(coin, "z"), "", 0.01);
		// and once round is once round
		final wheel = new h3d.scene.Object(world);
		tweens.tween3D(wheel, 1, [Turn(360)]);
		tweens.update(0.25);
		near(90, turnOf(wheel, "z"), "a quarter of the way to 360", 0.01);
		tweens.update(0.5);
		near(-90, turnOf(wheel, "z"), "three quarters", 0.01);
		tweens.update(0.25);
		near(0, turnOf(wheel, "z"), "", 0.01);
		tweens.tween3D(wheel, 1, [Turn(720)]);
		tweens.update(0.25);
		near(90, turnOf(wheel, "z"), "and once more round from 360", 0.01);
		tweens.update(0.75);

		// a thing a scene's line turned: from the angle the line says
		final builder = builderOf(SET + "#spun scene() { pole: box(1, 1, 1): 0, 0, 0, turn: 200 }");
		final scene = builder.buildScene3D("spun");
		final pole = scene.thing("pole");
		tweens.tween3D(pole, 1, [Turn(220)]);
		tweens.update(0.5);
		near(-150, turnOf(pole, "z"), "a scene's turn: 200 is where it starts from", 0.01);
		tweens.update(0.5);

		// a thing turned by the game's own code has no angle but what is seen: -180 to 180
		final plain = new h3d.scene.Object(world);
		plain.setRotation(0, 0, hxd.Math.degToRad(200));
		tweens.tween3D(plain, 1, [Turn(-150)]);
		tweens.update(0.5);
		near(-155, turnOf(plain, "z"), "read as -160", 0.01);
		tweens.update(0.5);
		// turned by its own code after a tween: the tween's angle is not kept over it
		plain.setRotation(0, 0, hxd.Math.degToRad(10));
		tweens.tween3D(plain, 1, [Turn(20)]);
		tweens.update(0.5);
		near(15, turnOf(plain, "z"), "", 0.01);
		tweens.update(0.5);
	}

	@Test
	public function testATurnByGoesRoundEveryTime():Void {
		final tweens = new bh.base.TweenManager();
		final world = new h3d.scene.Scene();
		final wheel = new h3d.scene.Object(world);
		// to an angle: once round, and the same angle again moves nothing
		tweens.tween3D(wheel, 1, [Turn(360)]);
		tweens.update(1);
		tweens.tween3D(wheel, 1, [Turn(360)]);
		tweens.update(0.25);
		near(0, turnOf(wheel, "z"), "at 360 already: Turn(360) again stands still", 0.01);
		tweens.update(0.75);
		// by an amount: once round every time
		for (round in 0...3) {
			tweens.tween3D(wheel, 1, [TurnBy(360)]);
			tweens.update(0.25);
			near(90, turnOf(wheel, "z"), "a quarter of the way round, time " + round, 0.01);
			tweens.update(0.75);
			near(0, turnOf(wheel, "z"), "", 0.01);
		}
		// from where it is when the tween starts, the other way and round the other axes
		final lid = new h3d.scene.Object(world);
		tweens.tween3D(lid, 1, [Turn(200)]);
		tweens.update(1);
		tweens.tween3D(lid, 1, [TurnBy(-30), TurnXBy(40)]);
		tweens.update(0.5);
		near(185, bh.base.TweenManager.Turns3D.of(lid).z, "15 back from 200", 0.01);
		near(20, bh.base.TweenManager.Turns3D.of(lid).x, "", 0.01);
		tweens.update(0.5);
		near(170, bh.base.TweenManager.Turns3D.of(lid).z, "", 0.01);
		tweens.tween3D(lid, 1, [TurnYBy(10)]);
		tweens.update(1);
		near(10, bh.base.TweenManager.Turns3D.of(lid).y, "", 0.01);
		near(40, bh.base.TweenManager.Turns3D.of(lid).x, "the others stay", 0.01);
		// in a sequence each step goes by its amount from where the one before left it
		final cog = new h3d.scene.Object(world);
		tweens.sequence([tweens.createTween3D(cog, 1, [TurnBy(90)]), tweens.createTween3D(cog, 1, [TurnBy(90)])]);
		tweens.update(1);
		tweens.update(1);
		near(180, bh.base.TweenManager.Turns3D.of(cog).z, "two quarter turns, one after the other", 0.01);
		// two that overlap both count: a second click before the first turn is over
		final knob = new h3d.scene.Object(world);
		tweens.tween3D(knob, 1, [TurnBy(90)]);
		tweens.update(0.5);
		tweens.tween3D(knob, 1, [TurnBy(90)]);
		tweens.update(0.5);
		near(135, bh.base.TweenManager.Turns3D.of(knob).z, "45 of the first, then 45 of each", 0.01);
		tweens.update(0.5);
		near(180, bh.base.TweenManager.Turns3D.of(knob).z, "a second begun half way: both quarter turns", 0.01);
		final dial = new h3d.scene.Object(world);
		tweens.tween3D(dial, 1, [TurnBy(90)]);
		tweens.tween3D(dial, 1, [TurnBy(90)]);
		tweens.update(1);
		near(180, bh.base.TweenManager.Turns3D.of(dial).z, "two started at once", 0.01);
		// one finished before its time adds what it had left, over what another has added since
		final hand = new h3d.scene.Object(world);
		tweens.tween3D(hand, 1, [TurnBy(90)]);
		tweens.update(0.5);
		tweens.tween3D(hand, 1, [TurnBy(-30)]);
		tweens.update(0.5);
		near(75, bh.base.TweenManager.Turns3D.of(hand).z, "90 forward and 15 back", 0.01);
		tweens.update(0.5);
		near(60, bh.base.TweenManager.Turns3D.of(hand).z, "", 0.01);
		final early = tweens.createTween3D(hand, 1, [TurnBy(100)]);
		early.step(0.25);
		tweens.tween3D(hand, 1, [TurnBy(10)]);
		tweens.update(1);
		early.finish();
		near(170, bh.base.TweenManager.Turns3D.of(hand).z, "60, 25 of a hundred, ten of another, and the 75 left", 0.01);
		// and an eased one adds the same in all, however its easing goes on the way
		final eased = new h3d.scene.Object(world);
		tweens.tween3D(eased, 1, [TurnBy(90)], EaseOutBack);
		tweens.tween3D(eased, 1, [TurnBy(90)], EaseInCubic);
		for (i in 0...10)
			tweens.update(0.1);
		tweens.update(0.1);
		near(180, bh.base.TweenManager.Turns3D.of(eased).z, "", 0.01);
	}

	@Test
	public function testAnglesAreKeptWithTheirThingsAndFreedWithThem():Void {
		final Turns = bh.base.TweenManager.Turns3D;
		Turns.sweep();
		final before = Turns.kept();
		final tweens = new bh.base.TweenManager();
		// what a scene places, and a programmable3d: none of them in the list, turned or not
		final builder = builderOf(SET + "
			#turnCrate programmable3d() { model: box(1, 1, 1) }
			#turnYard scene() {
				a: turnCrate(): 0, 0, 0, turn: 200
				b: box(1, 1, 1): 2, 0, 0, turn: 200
				c: box(1, 1, 1): 4, 0, 0
			}
		");
		final scene = builder.buildScene3D("turnYard");
		final world = new h3d.scene.Scene();
		world.addChild(scene.root);
		Assert.equals(before, Turns.kept(), "a scene's things are in no list: their angles are freed with the scene");
		for (name in ["a", "b"]) {
			final thing = scene.thing(name);
			tweens.tween3D(thing, 1, [Turn(220)]);
			tweens.update(0.5);
			near(-150, turnOf(thing, "z"), name + ": from the 200 its line says, half way to 220", 0.01);
			tweens.update(0.5);
			tweens.tween3D(thing, 1, [Turn(240)]);
			tweens.update(0.5);
			near(-130, turnOf(thing, "z"), name + ": and on from 220", 0.01);
			tweens.update(0.5);
		}
		final alone = builder.buildProgrammable3D("turnCrate");
		world.addChild(alone);
		tweens.tween3D(alone, 1, [Turn(200)]);
		tweens.update(1);
		tweens.tween3D(alone, 1, [Turn(220)]);
		tweens.update(0.5);
		near(-150, turnOf(alone, "z"), "a programmable3d keeps its own", 0.01);
		tweens.update(0.5);
		Assert.equals(before, Turns.kept(), "none of these is in the list");

		// an object of the game's own: in the list while it is in a scene that is shown
		final plain = new h3d.scene.Object(world);
		tweens.tween3D(plain, 1, [Turn(200)]);
		tweens.update(1);
		Assert.equals(before + 1, Turns.kept());
		// its tween cut short by its leaving: forgotten there
		tweens.tween3D(plain, 1, [Turn(220)]);
		tweens.update(0.5);
		plain.remove();
		tweens.update(0.1);
		Assert.equals(before, Turns.kept(), "gone from the list when its tween ends with its leaving");
		// one whose tweens are over, and whose scene goes after: dropped when the list is looked through
		final other = new h3d.scene.Object(world);
		tweens.tween3D(other, 1, [Turn(200)]);
		tweens.update(1);
		Assert.equals(before + 1, Turns.kept());
		other.remove();
		for (i in 0...300)
			tweens.update(0.01);
		Assert.equals(before, Turns.kept(), "which a tween manager does by itself as it updates");
		// and it is read as it stands when it comes back
		world.addChild(other);
		tweens.tween3D(other, 1, [Turn(-150)]);
		tweens.update(0.5);
		near(-155, turnOf(other, "z"), "read as -160 again", 0.01);
		tweens.update(0.5);
		other.remove();
		Turns.sweep();
		Assert.equals(before, Turns.kept());
	}

	@Test
	public function testATweenEndsWhenItsThingLeavesItsScene():Void {
		final tweens = new bh.base.TweenManager();
		final s3d = new h3d.scene.Scene();
		final thing = new h3d.scene.Object();
		var done = 0;
		// made before the thing is in a scene: it runs
		tweens.tween3D(thing, 1, [PlaceX(10)]).setOnComplete(() -> done++);
		tweens.update(0.1);
		near(1, thing.x, "a tween made before its thing is in a scene runs");
		s3d.addChild(thing);
		tweens.update(0.1);
		near(2, thing.x);
		// moved to another parent: kept
		final holder = new h3d.scene.Object(s3d);
		holder.addChild(thing);
		tweens.update(0.1);
		near(3, thing.x, "a thing put under another parent keeps its tweens");
		Assert.isTrue(tweens.hasTweens3D(thing));
		// out of its scene: ended, and not as if it had reached its end
		thing.remove();
		tweens.update(0.1);
		near(3, thing.x, "out of its scene it is moved no more");
		Assert.isFalse(tweens.hasTweens3D(thing), "its tween is gone");
		s3d.addChild(thing);
		tweens.update(0.1);
		near(3, thing.x, "for good");
		Assert.equals(0, done, "ended, not finished: nobody is told it is complete");

		// a view that leaves its screen: the tweens on its things end (the screen's own 2D ones do)
		final s2d = new h2d.Scene();
		final view = new bh.ui.View3D(16, 16, s2d);
		final inView = new h3d.scene.Object(view.s3d);
		tweens.tween3D(inView, 1, [PlaceX(10)]);
		tweens.update(0.1);
		near(1, inView.x);
		// (the view under another 2D parent: still on the screen)
		final layer = new h2d.Object(s2d);
		layer.addChild(view);
		tweens.update(0.1);
		near(2, inView.x, "a view moved in its screen keeps them");
		layer.remove();
		tweens.update(0.1);
		near(2, inView.x, "a view out of its screen: its things' tweens end");
		Assert.isFalse(tweens.hasTweens3D(inView));

		// in a sequence: a step whose thing left before its turn is passed over, the rest runs
		final a = new h3d.scene.Object(s3d);
		final b = new h3d.scene.Object(s3d);
		var ended = 0;
		tweens.sequence([tweens.createTween3D(a, 0.2, [PlaceX(1)]), tweens.createTween3D(b, 0.2, [PlaceX(1)]), tweens.createTween3D(a, 0.2, [PlaceX(2)])])
			.setOnComplete(() -> ended++);
		tweens.update(0.1);
		b.remove();
		tweens.update(0.2);
		tweens.update(0.2);
		tweens.update(0.2);
		near(0, b.x, "the thing that left is not moved");
		near(2, a.x, "the steps on the other ran");
		Assert.equals(1, ended);
		// and a sequence whose things have all left ends as one cancelled does
		ended = 0;
		tweens.sequence([tweens.createTween3D(a, 0.2, [PlaceX(5)])]).setOnComplete(() -> ended++);
		a.remove();
		tweens.update(0.3);
		near(2, a.x);
		Assert.equals(0, ended, "nobody is told a sequence that moved nothing is complete");
		view.dispose();
	}

	@Test
	public function testWhatSoundsFromAPlaceRefuse():Void {
		final thing = "#a programmable3d() { model: box(1, 1, 1)  ";
		Assert.stringContains("unknown \"loud\"", parseError(thing + "sounds(loud: 2) { step: 'fx.step' } }"));
		Assert.stringContains("silentPast is farther", parseError(thing + "sounds(fullWithin: 5, silentPast: 2) { step: 'fx.step' } }"));
		Assert.stringContains("plain number", parseError("#a programmable3d(n:float=1) { model: box(1, 1, 1)  sounds(fullWithin: $n) { step: 'fx.step' } }"));
		Assert.stringContains("fullWithin given twice", parseError(thing + "sounds(fullWithin: 1, fullWithin: 2) { step: 'fx.step' } }"));
		// the names they had say their new ones
		Assert.stringContains("near: is now fullWithin:", parseError(thing + "sounds(near: 1) { step: 'fx.step' } }"));
		Assert.stringContains("far: is now silentPast:", parseError(thing + "sounds(far: 9) { step: 'fx.step' } }"));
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
			#shot camera() { rig: fixed, position: 0, 0, 5, along: walk, pathScale: " + unit + " }
			#yard scene() {
				camera: shot
				guard: crate(): 1, 0, 0, along: walk, pathScale: " + unit + "
			}
		";
	}

	#if MULTIANIM_DEV
	// the list of what is in use is a dev build's, as the hot reload is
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
	#end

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
		near(1, ride.pathScale);
		Assert.isFalse(ride.paused);
		final scene = builder.buildScene3D("yard");
		Assert.equals(Ride3DFace.Keep, scene.ride("plain").face, "a scene's along: with no face");
		near(1, scene.ride("plain").pathScale, "and no unit");
		final rig = builder.buildCamera3D("shot1");
		Assert.isFalse(@:privateAccess rig.faceAlong, "a camera's along: with no face");
		near(1, @:privateAccess builderOf(SET + "#bare camera() { along: walk }").buildCamera3D("bare").ride.pathScale);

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
		near(bh.multianim.MacroManimParser.HEARD_NEAR_3D, heard.fullWithin);
		near(bh.multianim.MacroManimParser.HEARD_FAR_3D, heard.silentPast);
		near(1, heard.fullWithin);
		near(50, heard.silentPast);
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
		Assert.stringContains("pathScale and face go with along", parseError("#a scene() { sphere(1): 0, 0, 0, pathScale: 2 }"));
		// the name it had says its new one, in a scene and on a camera
		Assert.stringContains("unit: is now pathScale:", parseError(SET + "#a scene() { sphere(1): 0, 0, 0, along: walk, unit: 2 }"));
		Assert.stringContains("unit: is now pathScale:", parseError(SET + "#a camera() { along: walk, unit: 2 }"));
		Assert.stringContains("no animatedPath \"nope\"", errorOf(() -> builderOf(SET + "#a scene() { sphere(1): 0, 0, 0, along: nope }").buildScene3D("a")));
		Assert.stringContains("no animatedPath \"knight\"",
			errorOf(() -> builderOf(SET + "#a scene(on:bool=false) { @(on => true) sphere(1): 0, 0, 0, along: knight }").buildScene3D("a")));
		Assert.stringContains("is not a size", errorOf(() -> builderOf(SET + "#a scene() { sphere(1): 0, 0, 0, along: walk, pathScale: 0 }").buildScene3D("a")));
		Assert.stringContains("no animatedPath \"nope\"", errorOf(() -> builderOf(SET + "#a camera() { along: nope }").buildCamera3D("a")));
		Assert.stringContains("pathScale and face go with along", errorOf(() -> builderOf(SET + "#a camera() { pathScale: 2 }").buildCamera3D("a")));
	}
}
