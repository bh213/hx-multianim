package bh.multianim;

import bh.multianim.MultiAnimParser;

/**
	`#name scene(params) { … }` built: a look, a camera and things stood at places, for what no sim
	knows of (a menu's backdrop, a character on a selection screen, a prize turning on a card).

	```
	#menu scene(hero: [knight, mage] = knight) {
	    look: dusk
	    camera: shot
	    ground: plane(40, 40): 0, 0, 0, color: #6E8A5C
	    @(hero => knight) knight(anim => idle): 0, 0, 0, turn: 30
	    @(hero => mage)   mage(anim => idle): 0, 0, 0, turn: 30
	    model("props/barrel.glb"): 2, 1, 0, scale: 1.2
	}
	```

	A thing is a `programmable3d` with its parameters (of an import: `external(kit), knight(anim => idle)`),
	a model by its file or a shape (`Shapes3D`), at `x, y, z` (z up), turned `turn` degrees round z,
	`scale` times its size. A name before it (`ground:`) is what `thing("ground")` finds it by. A thing
	is made when its line starts to hold and kept while it does; a `programmable3d`'s parameters are given again whenever the scene's are set.

	`along: round` after a place sends the thing along an `animatedPath` of the file from there
	(`Ride3D`): `guard: knight(): 0, 0, 0, along: round, pathScale: 0.1, face: yes`. `pathScale` is the units of
	the world one unit of the path is (1), `face` turns the thing the way the path heads (`yes`) and
	its nose with the path's climb too (`climb`); with no `face` it keeps its turn, as a 2D thing on a
	path does. `ride("guard")` is its ride, `onPathEvent` hears the path's events.

	```haxe
	final scene = builder.buildScene3D("menu");
	scene.addTo(s3d);                 // its things, and its look on Heaps' scene
	scene.update(dt, s3d.camera);     // every frame: its camera, and what goes along a path
	```
	`bh.ui.View3D` shows one inside a 2D screen.
**/
@:access(bh.multianim.MultiAnimBuilder)
@:access(bh.multianim.Programmable3D)
class Scene3D extends Block3D {
	/** What every thing of the scene is under. */
	public final root:h3d.scene.Object;

	/** The scene's look (`look: name`), or null. */
	public var look(default, null):Null<Look3D> = null;

	/** The scene's camera (`camera: name`), or null. */
	public var camera(default, null):Null<CameraRig3D> = null;

	/** The ground of the scene's things (`point name: ground`), in place of the view's that shows it or
	 *  the game's (`Programmable3D.worldGround`); null, as given: theirs. */
	public var ground:Null<World3D.Ground3D> = null;

	/** The camera the scene's things are heard from, in place of the view's or the game's
	 *  (`Programmable3D.listener`); null, as given: theirs. */
	public var listener:Null<h3d.Camera> = null;

	final placed:Map<Int, {key:String, name:Null<String>, object:h3d.scene.Object, thing:Null<Programmable3D>, turns:Null<bh.base.TweenManager.Turns3D>}> = [];
	/** What goes along a path, by its line: the path's name, and the ride. */
	final rides:Map<Int, {path:String, ride:Ride3D}> = [];

	/** Told of an event of a path a thing goes along (`pathStart`, `pathEnd`, `cycleStart`, `cycleEnd`
	 *  and the `animatedPath`'s own), with the name before the thing's line (null: none). */
	public dynamic function onPathEvent(thing:Null<String>, event:String, ride:Ride3D):Void {}
	var lookName:Null<String> = null;
	var cameraName:Null<String> = null;
	var s3d:Null<h3d.scene.Scene> = null;
	var engine:Null<h3d.Engine> = null;

	function new(builder:MultiAnimBuilder, name:String, node:Node, def:Block3DDef, ?parameters:Map<String, Dynamic>) {
		super(builder, "scene", name, node, def, parameters);
		root = new SceneRoot3D(this);
		root.name = name;
		for (line in def.statements) {
			switch line.kind {
				case S3Place(_, A3Thing(thingName, args, ext), _, _, _, _, _, _):
					// refused when built, whether its line holds now or not
					final target = try builder.importedBuilder(ext).getProgrammable3DDef(thingName) catch (e:BuilderError) throw fail(line.line, e.message);
					for (arg in args.keys())
						if (!target.def.parameters.exists(arg))
							throw fail(line.line, thingName + ': it has no parameter "' + arg + '"');
				default:
			}
			switch line.kind {
				case S3Place(_, _, _, _, _, _, _, along) if (along != null):
					switch along.path {
						case RVString(pathName): pathNamed(pathName, line.line);
						default:
					}
				default:
			}
		}
		apply();
	}

	override public function reloadRank():Int {
		return Live3D.SCENE;
	}

	override function blockIn(next:MultiAnimBuilder):{node:Node, def:Block3DDef} {
		return next.getBlock3DDef(blockName, B3Scene, word);
	}

	/** A hot reload: the things stood there go, and the look and the camera, for the lines of the
	 *  file as it is now to make them again (a thing's line is known by its place in the block, and
	 *  the block is another). `root` stays, in the scene it is in. */
	override function forget():Void {
		for (p in placed)
			letGo(p);
		placed.clear();
		rides.clear();
		final was = look;
		final on = s3d;
		if (was != null && on != null)
			was.removeFrom(on);
		look = null;
		lookName = null;
		camera = null;
		cameraName = null;
	}

	/** Puts the scene under a Heaps scene: its things, and its look on it (with `engine`, the engine's
	 *  background follows the look's). */
	public function addTo(s3d:h3d.scene.Scene, ?engine:h3d.Engine):Void {
		final was = this.s3d;
		final l = look;
		if (was != null && was != s3d && l != null)
			l.removeFrom(was);
		this.s3d = s3d;
		this.engine = engine;
		s3d.addChild(root);
		if (l != null)
			l.applyTo(s3d, engine);
	}

	/** Takes the scene out of the Heaps scene it is under, with its look's sun and fog. */
	public function remove():Void {
		final was = s3d;
		final l = look;
		if (was != null && l != null)
			l.removeFrom(was);
		s3d = null;
		root.remove();
	}

	/** Every frame: what goes along a path moves on, and the scene's camera puts `camera` where its
	 *  rig says (nothing with no `camera:` line). */
	public function update(dt:Float, camera:h3d.Camera):Void {
		for (r in rides)
			r.ride.update(dt);
		final rig = this.camera;
		if (rig != null)
			rig.update(dt, camera);
	}

	/** The ride of a named line that goes `along:` a path, or null (no such line holds, or it has no path). */
	public function ride(name:String):Null<Ride3D> {
		for (index => p in placed)
			if (p.name == name) {
				final r = rides.get(index);
				return r != null ? r.ride : null;
			}
		return null;
	}

	/** The file has an `animatedPath` of this name, or the line is refused. */
	function pathNamed(pathName:String, line:Int):Void {
		final found = builder.multiParserResult.nodes.get(pathName);
		final is = found != null && found.type.match(ANIMATED_PATH(_));
		if (!is)
			throw fail(line, 'along: the file has no animatedPath "' + pathName + '"');
	}

	/** The angles of what a line placed, kept with its line (a `programmable3d` keeps its own): gone
	 *  with the scene, or when the line places something else. Null for what no line placed. Asked
	 *  by a tween, once as it starts: the scene's own lines go by their place in the block (`turnPlaced`). */
	@:allow(bh.multianim.SceneRoot3D)
	function turnsOfPlaced(object:h3d.scene.Object):Null<bh.base.TweenManager.Turns3D> {
		for (p in placed)
			if (p.object == object) {
				var t = p.turns;
				if (t == null) {
					t = new bh.base.TweenManager.Turns3D();
					p.turns = t;
				}
				return t;
			}
		return null;
	}

	/** Turns what the line at `index` placed to the line's angle round z, and keeps it as the thing's
	 *  angles, for a tween's `Turn` to go on from (`turn: 200` is 200, not -160). A line with no turn
	 *  keeps none until a tween asks for them. */
	function turnPlaced(index:Int, object:h3d.scene.Object, degrees:Float):Void {
		final p = placed.get(index);
		final thing = p != null ? p.thing : null;
		var t = thing != null ? thing.turns : (p != null ? p.turns : null);
		if (t == null) {
			if (degrees == 0 || p == null) {
				object.setRotation(0, 0, hxd.Math.degToRad(degrees));
				return;
			}
			t = new bh.base.TweenManager.Turns3D();
			if (thing != null)
				thing.turns = t;
			else
				p.turns = t;
		}
		t.x = 0;
		t.y = 0;
		t.z = degrees;
		t.apply(object);
	}

	/** What a line with this name before it stands there now, or null (its line does not hold). */
	public function thing(name:String):Null<h3d.scene.Object> {
		for (p in placed)
			if (p.name == name)
				return p.object;
		return null;
	}

	/** The `programmable3d` a named line stands there now, or null. */
	public function programmable(name:String):Null<Programmable3D> {
		for (p in placed)
			if (p.name == name)
				return p.thing;
		return null;
	}

	/** Every thing stood there now, in the order written. */
	public function things():Array<h3d.scene.Object> {
		final indexes = [for (i in placed.keys()) i];
		indexes.sort(Reflect.compare);
		final out:Array<h3d.scene.Object> = [];
		for (i in indexes) {
			final p = placed.get(i);
			if (p != null)
				out.push(p.object);
		}
		return out;
	}

	/** Every `programmable3d` stood there now, in the order written: what takes the pointer, what has pins. */
	public function programmables():Array<Programmable3D> {
		final indexes = [for (i in placed.keys()) i];
		indexes.sort(Reflect.compare);
		final out:Array<Programmable3D> = [];
		for (i in indexes) {
			final p = placed.get(i);
			final t = p != null ? p.thing : null;
			if (t != null)
				out.push(t);
		}
		return out;
	}

	override function read(lines:Array<Statement3D>):Void {
		final kept = new Map<Int, Bool>();
		var nextLook:Null<String> = null;
		var nextCamera:Null<String> = null;
		var lookAt = def.line, cameraAt = def.line;
		for (line in lines) {
			switch line.kind {
				case S3Setting("look", args, off):
					final v = args.get("name");
					nextLook = off || v == null ? null : builder.resolveAsString(v[0]);
					lookAt = line.line;
				case S3Setting("camera", args, off):
					final v = args.get("name");
					nextCamera = off || v == null ? null : builder.resolveAsString(v[0]);
					cameraAt = line.line;
				case S3Place(name, what, x, y, z, turn, scale, along):
					final index = def.statements.indexOf(line);
					final object = place(index, name, what, line);
					final px = x != null ? number(x) : 0, py = y != null ? number(y) : 0, pz = z != null ? number(z) : 0;
					object.setPosition(px, py, pz);
					turnPlaced(index, object, turn != null ? number(turn) : 0);
					final size = scale != null ? number(scale) : 1.0;
					if (!(size > 0))
						throw fail(line.line, 'scale: ' + size + ' is not a size (a number over 0)');
					object.setScale(size);
					kept.set(index, true);
					if (along != null) {
						// the line's place is where the path starts, its turn and size the thing's own
						final pathName = builder.resolveAsString(along.path);
						final unit = along.pathScale != null ? number(along.pathScale) : 1.0;
						if (!(unit > 0))
							throw fail(line.line, 'pathScale: ' + unit + ' is not a size (the units of the world one unit of the path is, over 0)');
						var now = rides.get(index);
						if (now == null || now.path != pathName || now.ride.target != object) {
							pathNamed(pathName, line.line);
							final path = try builder.createAnimatedPath(pathName) catch (e:BuilderError) throw fail(line.line, 'along: ' + e.message);
							final made = new Ride3D(path, object);
							path.onEvent = (event, _) -> onPathEvent(name, event, made);
							now = {path: pathName, ride: made};
							rides.set(index, now);
						}
						final r = now.ride;
						r.setOrigin(px, py, pz);
						r.pathScale = unit;
						r.face = switch along.face {
							case "yes": Heading;
							case "climb": Climb;
							default: Keep;
						}
						r.rebase();
						r.apply();
					} else {
						rides.remove(index);
					}
				default:
			}
		}
		for (index in [for (i in placed.keys()) i]) {
			if (!kept.exists(index)) {
				final gone = placed.get(index);
				if (gone != null)
					letGo(gone);
				placed.remove(index);
				rides.remove(index);
			}
		}

		if (nextLook != lookName) {
			final made = nextLook != null ? (try builder.buildLook3D(nextLook) catch (e:BuilderError) throw fail(lookAt, 'look: ' + e.message)) : null;
			final was = look;
			final on = s3d;
			if (was != null && on != null)
				was.removeFrom(on);
			look = made;
			lookName = nextLook;
			if (made != null && on != null)
				made.applyTo(on, engine);
		}
		if (nextCamera != cameraName) {
			camera = nextCamera != null ? (try builder.buildCamera3D(nextCamera) catch (e:BuilderError) throw fail(cameraAt, 'camera: ' + e.message)) : null;
			cameraName = nextCamera;
		}
	}

	/** What stood on a line that holds no more goes: a thing of the file with what it holds on the GPU,
	 *  which Heaps frees only for what leaves a scene that was drawn. */
	static function letGo(gone:{object:h3d.scene.Object, thing:Null<Programmable3D>}):Void {
		final thing = gone.thing;
		if (thing != null)
			thing.dispose();
		else
			gone.object.remove();
	}

	/** A line that holds: what it names stands there, made when the line starts to hold (or names
	 *  another file or shape), kept while it does. */
	function place(index:Int, name:Null<String>, what:Attach3D, line:Statement3D):h3d.scene.Object {
		final now = placed.get(index);
		inline function put(key:String, make:Void -> h3d.scene.Object):h3d.scene.Object {
			if (now != null && now.key == key && now.thing == null)
				return now.object;
			final made = make();
			if (now != null)
				now.object.remove();
			root.addChild(made);
			placed.set(index, {key: key, name: name, object: made, thing: null, turns: null});
			return made;
		}
		switch what {
			case A3Model(file, _):
				final fileName = builder.resolveAsString(file);
				return put("model:" + fileName, () -> {
					// a file the loader cannot give is the line's error
					final made = try builder.resourceLoader.loadModel(fileName).makeObject() catch (e:BuilderError) throw e catch (e:Dynamic) throw fail(line.line, Std.string(e));
					Look3D.FogMark3D.putOnUnlit(made);
					return made;
				});

			case A3Shape(kind, sizes, color):
				final numbers = [for (s in sizes) number(s)];
				final why = Shapes3D.refused(kind, numbers);
				if (why != null)
					throw fail(line.line, why);
				final tone = color != null ? builder.resolveAsColorInteger(color) & 0xFFFFFF : 0xFFFFFF;
				final object = put("shape:" + kind + ":" + numbers.join(","), () -> Shapes3D.make(kind, numbers));
				final mesh = Std.downcast(object, h3d.scene.Mesh);
				if (mesh != null)
					mesh.material.color.setColor(0xFF000000 | tone);
				return object;

			case A3Thing(thingName, args, ext):
				final from = builder.importedBuilder(ext);
				final key = "thing:" + (ext != null ? ext + "." : "") + thingName;
				final thing = now != null && now.key == key ? now.thing : null;
				// one that stands there is asked itself: its file may have been read again since this one's was
				final defs = thing != null ? thing.def.parameters : from.getProgrammable3DDef(thingName).def.parameters;
				final values = new Map<String, Dynamic>();
				for (arg => value in args) {
					final argDef = defs.get(arg);
					if (argDef == null)
						throw fail(line.line, thingName + ': it has no parameter "' + arg + '"');
					// worked out here, among the scene's parameters, and given as plain values
					values.set(arg, builder.resolveAsParameterType(value, argDef.type, node));
				}
				if (thing != null) {
					thing.setParameters(values);
					return thing;
				}
				final made = from.buildProgrammable3D(thingName, values);
				if (now != null)
					now.object.remove();
				root.addChild(made);
				placed.set(index, {key: key, name: name, object: made, thing: made, turns: null});
				return made;
		}
	}
}

/** A scene's root: tells the scene when it is under a Heaps scene that is drawn, and when it leaves it,
 *  and answers its things with the scene's ground and listener. */
private class SceneRoot3D extends h3d.scene.Object implements World3D implements bh.base.TweenManager.TurnsKeeper3D {
	final scene:Scene3D;

	public function turnsOf(thing:h3d.scene.Object):Null<bh.base.TweenManager.Turns3D> {
		return scene.turnsOfPlaced(thing);
	}

	public function new(scene:Scene3D) {
		super();
		this.scene = scene;
	}

	public function groundOfWorld():Null<World3D.Ground3D> {
		return scene.ground;
	}

	public function listenerOfWorld():Null<h3d.Camera> {
		return scene.listener;
	}

	public function isWorldApart():Bool {
		return false;
	}

	public function isWorldShown():Bool {
		return true;
	}

	override function onAdd() {
		super.onAdd();
		Live3D.add(scene);
	}

	override function onRemove() {
		Live3D.remove(scene);
		super.onRemove();
	}
}
