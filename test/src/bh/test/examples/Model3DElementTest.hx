package bh.test.examples;

import bh.base.Model3D;
import bh.multianim.CameraRig3D;
import bh.multianim.MultiAnimBuilder;
import bh.ui.ModelView3D;
import utest.Assert;

/**
 * `model3d(…)`: one 3D thing in a 2D screen at a size in pixels. What it shows (a model's file, a
 * `programmable3d`, a shape), how its picture is sized and placed, how it is turned and seen, its light,
 * and its values set in place by the programmable's parameters. Models are made in code, so no model
 * file is read.
 */
class Model3DElementTest extends BuilderTestBase {
	static inline final SET = "
		#dusk look() {
			sun: direction(-1, 0, -1), color: #FF8040
			ambient: #404040
			background: #9FC4E0
		}

		#crate programmable3d(team:color=#C08040, big:bool=false) {
			model: box(1, 1, 1), color: $team
			@(big => true) scale: 2
		}

		#page programmable(which:[plane, tank]=plane, px:float=40, heading:float=0, bank:float=0, team:color=#3060C0,
				lit:bool=false, mid:bool=false, crisp:bool=false, big:bool=false) {
			#file model3d($which, size: $px, turn: $heading, roll: $bank, tilt: 90, center: $mid, pixels: $crisp): 100, 60
			@(lit => true) #thing model3d(crate(team => $team, big => $big), size: 20, look: 'dusk'): 20, 20
			@(lit => false) #thing model3d(crate(team => $team, big => $big), size: 20): 20, 20
			#shape model3d(box(1, 2, 3), size: 30, color: $team, pad: 0, speed: 0.5): 60, 20
			#scaled model3d(box(1, 2, 3), pixelsPerUnit: 7, pitch: 15): 60, 60
			#label bitmap(generated(color(4, 4, #FFFFFF))): 4, 4
		}
	";

	/** A cube from 0, 0, 0 to 1, 1, 1; the tank is one twice as long. */
	static function single(name:String):h3d.scene.Object {
		final cube = new h3d.prim.Cube(name == "tank" ? 2 : 1, 1, 1);
		cube.addNormals();
		final root = new h3d.scene.Object();
		root.name = name;
		new h3d.scene.Mesh(cube, root);
		return root;
	}

	function builderOf(source:String, ?imports:Map<String, String>):MultiAnimBuilder {
		final loader = TestResourceLoader.createLoader(false);
		loader.loadModelImpl = file -> switch file {
			case "plane" | "tank": new Model3D(file, () -> single(file), n -> null, () -> []);
			default: throw 'no model "' + file + '"';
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
		return read(source, "test-model3d");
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

	static function near(expected:Float, actual:Float, ?what:String, by:Float = 1e-3):Void {
		Assert.isTrue(Math.abs(expected - actual) <= by, (what == null ? "" : what + ": ") + "expected " + expected + ", got " + actual);
	}

	@Test
	public function testAModelThatCannotBeLoadedIsABuildersError():Void {
		final builder = builderOf("
			#lost programmable() { #m model3d('nope', size: 20): 0, 0 }
			#gone programmable3d() { model: 'nope' }
			#held programmable3d() {
				model: box(1, 1, 1)
				point hand: 0, 0, 0
				attach hand: model('nope')
			}
			#yard scene() { a: model('nope'): 0, 0, 0 }
		");
		function refused(what:String, f:Void -> Void):Void {
			var caught:Dynamic = null;
			try
				f()
			catch (e:Dynamic)
				caught = e;
			Assert.isTrue(Std.isOfType(caught, bh.multianim.BuilderError), what + ": the builder's own error, with the line that asked for it: " + caught);
			Assert.stringContains("nope", Std.string(caught), what + " names the file");
		}
		refused("a model3d", () -> builder.buildWithParameters("lost", new Map()));
		refused("a programmable3d's model", () -> builder.buildProgrammable3D("gone"));
		refused("an attached model", () -> builder.buildProgrammable3D("held"));
		refused("a scene's model", () -> builder.buildScene3D("yard"));
	}

	@Test
	public function testNeedsNameAModel3DsFileByEveryValueItCanHave():Void {
		final parsed = bh.multianim.MacroManimParser.parseFile("version: 1.0\n" + StringTools.replace("
			#page programmable(which:[plane, tank]=plane) {
				#a model3d($which, size: 20): 0, 0
				#b model3d('m/' + $which + '.glb', size: 20): 30, 0
				#c model3d('crate.glb', size: 20): 60, 0
			}
		", "'", '"'), "test", null);
		final needs = bh.multianim.ManimNeeds.ManimNeedsTools.needsOf(parsed);
		Assert.same(["crate.glb", "m/plane.glb", "m/tank.glb", "plane", "tank"], needs.models, "the files a parameter can name, as an attach line's are: " + needs.models);
		Assert.isFalse(needs.fromParameters);
	}

	@Test
	public function testSettingsAreReadInAnyCase():Void {
		Assert.equals("", parseError("#p programmable() { model3d('plane', Size: 20, Turn: 90, PixelS: yes): 0, 0 }"), "a model3d's settings, as every other word of the language");
		Assert.equals("", parseError("#p programmable() { model3d('plane', PIXELSPERUNIT: 8): 0, 0 }"));
		Assert.stringContains("given twice", parseError("#p programmable() { model3d('plane', size: 20, Size: 30): 0, 0 }"));
		Assert.equals("", parseError("#s scene() { a: box(1, 1, 1): 0, 0, 0 }\n#p programmable() { view3d('s', Width: 8, HEIGHT: 8, Speed: 2): 0, 0 }"),
			"and a view3d's");
		Assert.stringContains("given twice", parseError("#s scene() { a: box(1, 1, 1): 0, 0, 0 }\n#p programmable() { view3d('s', width: 8, Width: 8, height: 8): 0, 0 }"));
	}

	@Test
	public function testAModelUnderSomethingHiddenIsNotDrawn():Void {
		final built = builderOf(SET).buildWithParameters("page", new Map());
		final s2d = new h2d.Scene();
		final group = new h2d.Object(s2d);
		group.addChild(built.object);
		final file = built.getModel3D("file");
		group.visible = false;
		s2d.syncOnly(0.016);
		Assert.isNull(file.tile, "what it is under is hidden: no picture is drawn");
		group.visible = true;
		s2d.syncOnly(0.016);
		Assert.notNull(file.tile);
		built.object.remove();
	}

	/** Where a place of the thing's own space is in the picture, as the view stands now. */
	static function seen(view:ModelView3D, x:Float, y:Float, z:Float):h2d.col.Point {
		@:privateAccess view.beforeDraw(0);
		// the thing's own space is turned, and moved so that its place is the picture's middle
		final at = new h3d.Vector(x, y, z);
		@:privateAccess at.transform(view.seat.getAbsPos());
		final p = CameraRig3D.screenOf(view.s3d.camera, at.x, at.y, at.z, view.viewWidth, view.viewHeight);
		return p != null ? p : new h2d.col.Point(-1, -1);
	}

	@Test
	public function testItIsSizedInPixelsAndPlacedByItsOrigin():Void {
		final built = builderOf(SET).buildWithParameters("page", new Map(), null, null, true);
		final file = built.getModel3D("file");
		Assert.notNull(file.thing, "its model is made");
		Assert.isNull(file.programmable, "a file's own object is no programmable3d");
		// a cube of 1: 40 pixels its longest side is 40 pixels a unit
		near(40, file.pixelsPerUnit);
		// room for the cube turned any way round its origin (a corner): twice the root of 3, and 2 pixels a side
		Assert.equals(143, file.viewWidth);
		Assert.equals(143, file.viewHeight);
		Assert.isTrue(built.hasModel3D("file"));
		Assert.isFalse(built.hasModel3D("label"), "a bitmap is no model3d");
		Assert.stringContains("no model3d", errorOf(() -> built.getModel3D("label")));
		Assert.stringContains("not found", errorOf(() -> built.getModel3D("nothing")));
		Assert.isTrue(built.getView3D("file") == file, "it is a view3d too");

		// its origin is the middle of the picture, and the picture is moved so the element's place is that
		final o = seen(file, 0, 0, 0);
		near(71.5, o.x);
		near(71.5, o.y);
		final t = file.tile;
		Assert.isNull(t, "no picture before it is drawn");
		// and it says where it is all the same: the square its size says, where the cube is drawn
		final box = file.getBounds(built.object);
		near(100, box.xMin);
		near(60, box.yMin);
		near(40, box.width);
		near(40, box.height);
		Assert.equals(100.0, file.x);
		Assert.equals(60.0, file.y);
		near(71.5, @:privateAccess file.originX);

		// another size: the same thing, measured again
		final thing = file.thing;
		built.setParameter("px", 20);
		near(20, file.pixelsPerUnit);
		Assert.equals(74, file.viewWidth);
		Assert.isTrue(thing == file.thing, "its size leaves the thing it shows");

		// placed by its middle: half the room is needed
		built.setParameter("mid", true);
		Assert.equals(39, file.viewWidth);
		final m = seen(file, 0.5, 0.5, 0.5);
		near(19.5, m.x);
		near(19.5, m.y);

		// another file: another thing, sized by its own longest side
		built.setParameter("which", "tank");
		Assert.isTrue(thing != file.thing);
		Assert.isNull(thing.parent, "the one shown before is gone");
		near(10, file.pixelsPerUnit, "a tank 2 long at 20 pixels");
	}

	static inline final ARMED = "
		#hero programmable3d(armed:bool=false, big:bool=false, team:color=#C08040) {
			model: box(1, 1, 1), color: $team
			point hand: 0.5, 0, 0.5
			@(armed => true) attach hand: box(3, 0.2, 0.2)
			@(big => true) scale: 2
		}
		#heroes programmable(sword:bool=false, big:bool=false) {
			#plain model3d(hero(), size: 40): 0, 0
			#armed model3d(hero(armed => true), size: 40): 0, 0
			#large model3d(hero(big => true), size: 40): 0, 0
			#set model3d(hero(armed => $sword, big => $big), size: 40, center: yes): 0, 0
			#byUnit model3d(hero(armed => true), pixelsPerUnit: 10): 0, 0
			#armedMid model3d(hero(armed => true), size: 40, center: yes): 0, 0
		}
	";

	@Test
	public function testOneBlockHasOneSizeWhateverItsParameters():Void {
		// a cube of 1, and in its hand a sword 3 long: measured with the sword it would be a third the size
		final built = builderOf(ARMED).buildWithParameters("heroes", new Map(), null, null, true);
		final plain = built.getModel3D("plain"), armed = built.getModel3D("armed"), large = built.getModel3D("large");
		near(40, plain.pixelsPerUnit);
		near(40, armed.pixelsPerUnit, "built with its sword: the pixels a unit is are the block's, with its parameters as written");
		near(40, large.pixelsPerUnit, "and built twice the size: twice as large on the screen, at the same pixels a unit");
		// the picture has room for what it holds all the same: the sword reaches 2 from the cube's corner
		Assert.isTrue(armed.viewWidth > plain.viewWidth, "room for the sword: " + armed.viewWidth + " over " + plain.viewWidth);
		Assert.isTrue(armed.viewWidth >= 2 * 2 * 40, "it reaches 2 units from its place: " + armed.viewWidth);
		Assert.isTrue(large.viewWidth > plain.viewWidth);
		// a parameter set after: the same scale, and room made
		final set = built.getModel3D("set");
		near(40, set.pixelsPerUnit);
		final before = set.viewWidth;
		built.setParameter("sword", true);
		near(40, set.pixelsPerUnit, "its sword in hand leaves its size");
		Assert.isTrue(set.viewWidth > before, "and the picture grows to hold it: " + set.viewWidth + " over " + before);
		final held = set.viewWidth;
		built.setParameter("sword", false);
		Assert.equals(held, set.viewWidth, "room once made is kept: no picture is made again as the sword comes and goes");
		// where it is placed by its middle, the middle is the block's too: the cube's (its own origin), sword or none
		final middle = seen(set, 0, 0, 0);
		near(set.viewWidth / 2, middle.x, "the cube's middle is the element's place", 0.01);
		built.setParameter("sword", true);
		final still = seen(set, 0, 0, 0);
		near(set.viewWidth / 2, still.x, "and stays so with the sword", 0.01);
		// built with the sword from the start, the same: not the middle of cube and sword together, half a unit along
		final armedMid = built.getModel3D("armedMid");
		near(armedMid.viewWidth / 2, seen(armedMid, 0, 0, 0).x, "built with its sword", 0.01);
		near(40, armedMid.getBounds(built.object).width, "and the room it takes is the cube's");
		// pixelsPerUnit: is the scale as written
		near(10, built.getModel3D("byUnit").pixelsPerUnit);
	}

	@Test
	public function testAThingWhoseShapeGrowsKeepsItsScaleAndHasRoom():Void {
		final built = builderOf("
			#bar programmable3d(long:float=1) { model: box($long, 1, 1) }
			#page programmable(long:float=1) { #bar model3d(bar(long => $long), size: 40): 50, 50 }
		").buildWithParameters("page", ["long" => 2], null, null, true);
		final bar = built.getModel3D("bar");
		near(40, bar.pixelsPerUnit, "its block's own size, with its parameters as written");
		final shown = bar.programmable, before = bar.viewWidth;
		built.setParameter("long", 8);
		Assert.isTrue(shown == bar.programmable);
		near(40, bar.pixelsPerUnit, "longer, at the same pixels a unit");
		Assert.isTrue(bar.viewWidth > before && bar.viewWidth >= 8 * 40, "and its picture holds it: " + bar.viewWidth + " over " + before);
	}

	@Test
	public function testItTakesTheRoomItsSizeSays():Void {
		final builder = builderOf(SET + ARMED + "
			#row programmable() {
				flow(layout: horizontal) {
					#first model3d(box(1, 1, 1), size: 40): 0, 0
					#second model3d(box(1, 1, 1), size: 40): 0, 0
					#third model3d(hero(armed => true), size: 40, center: yes): 0, 0
				}
			}
		");
		final built = builder.buildWithParameters("page", new Map(), null, null, true);
		final file = built.getModel3D("file");
		// a cube from its origin to 1, seen from above (tilt: 90) at 40 pixels: the square it is drawn in
		var box = file.getBounds(built.object);
		near(100, box.xMin);
		near(60, box.yMin);
		near(40, box.width, "its size, not its picture's (which has room for it turned any way)");
		near(40, box.height);
		Assert.isTrue(file.viewWidth > 100, "the picture is larger, and may draw past the box: " + file.viewWidth);
		// placed by its middle, the square is round its place
		built.setParameter("mid", true);
		box = file.getBounds(built.object);
		near(80, box.xMin);
		near(40, box.yMin);
		near(40, box.width);
		// turned, it takes the same room: a layout does not move as a thing turns
		built.setParameter("heading", 45);
		near(40, file.getBounds(built.object).width);
		// drawn, the same
		final s2d = new h2d.Scene();
		s2d.addChild(built.object);
		s2d.syncOnly(0.016);
		Assert.notNull(file.tile);
		box = file.getBounds(built.object);
		near(80, box.xMin, "with its picture drawn");
		near(40, box.width);
		built.object.remove();
		// pixelsPerUnit: its longest side in pixels (a box 1 by 2 by 3 at 7 a unit), seen from its side: z up
		final scaled = built.getModel3D("scaled");
		box = scaled.getBounds(built.object);
		near(21, box.width);
		near(21, box.height);
		near(60 - 10.5, box.xMin, "the box's middle is on its place");

		// in a flow each takes its size, one after the other
		final row = builder.buildWithParameters("row", new Map());
		final first = row.getModel3D("first"), second = row.getModel3D("second"), third = row.getModel3D("third");
		near(120, row.object.getBounds(row.object).width, "three of 40");
		final a = first.getBounds(row.object), b = second.getBounds(row.object), c = third.getBounds(row.object);
		near(40, a.width);
		near(a.xMax, b.xMin, "the second begins where the first ends");
		near(b.xMax, c.xMin);
		near(40, c.width, "a hero with a sword takes a hero's room: the sword is drawn past it");
		near(0, a.xMin, "the first begins where the row does, its middle 20 along");
		near(20, first.x);
	}

	@Test
	public function testItShowsAThingOfAnImport():Void {
		final kit = "
			#guard programmable3d(team:color=#C08040, big:bool=false) {
				model: box(1, 2, 1), color: $team
				@(big => true) scale: 2
			}
		";
		final builder = builderOf("
			import 'kit.manim' as 'kit'
			#crate programmable3d() { model: box(1, 1, 1) }
			#post programmable(team:color=#3060C0, big:bool=false) {
				#theirs model3d(external(kit), guard(team => $team, big => $big), size: 40): 0, 0
				#ours model3d(crate(), size: 40): 50, 0
			}
		", ["kit.manim" => kit]);
		final built = builder.buildWithParameters("post", new Map(), null, null, true);
		final theirs = built.getModel3D("theirs");
		final made = theirs.programmable;
		Assert.notNull(made, "a programmable3d of the import");
		final guard:bh.multianim.Programmable3D = cast made;
		Assert.equals("guard", guard.name);
		near(20, theirs.pixelsPerUnit, "2 long at 40 pixels");
		built.setParameter("big", true);
		Assert.isTrue(guard == theirs.programmable, "its parameters are set in place");
		near(4, bh.multianim.Programmable3D.boxOf(guard).ySize, "twice the size");
		near(20, theirs.pixelsPerUnit, "and its size on the screen is its block's still");
		Assert.notNull(built.getModel3D("ours").programmable);

		Assert.stringContains("kit", errorOf(() -> builderOf("#bad programmable() { model3d(external(kit), guard(), size: 8): 0, 0 }").buildWithParameters("bad", new Map())),
			"an import the file has not");
		Assert.stringContains("not found", errorOf(() -> builderOf("
			import 'kit.manim' as 'kit'
			#bad programmable() { model3d(external(kit), nobody(), size: 8): 0, 0 }", ["kit.manim" => kit]).buildWithParameters("bad", new Map())));
		Assert.stringContains("no parameter", errorOf(() -> builderOf("
			import 'kit.manim' as 'kit'
			#bad programmable() { model3d(external(kit), guard(hat => 1), size: 8): 0, 0 }", ["kit.manim" => kit]).buildWithParameters("bad", new Map())));
		Assert.stringContains("programmable3d", parseError("#bad programmable() { model3d(external(kit), 'plane', size: 8): 0, 0 }"), "only a programmable3d is another file's");
		Assert.stringContains("programmable3d", parseError("#bad programmable() { model3d(external(kit), box(1, 1, 1), size: 8): 0, 0 }"));
	}

	@Test
	public function testUnitGivesSeveralThingsOneScale():Void {
		final built = builderOf(SET).buildWithParameters("page", new Map(), null, null, true);
		final scaled = built.getModel3D("scaled");
		near(7, scaled.pixelsPerUnit);
		near(15, scaled.pitch);
		final shape = built.getModel3D("shape");
		// a box 1 by 2 by 3 at 30 pixels: 10 a unit, its middle on its place, no room round it
		near(10, shape.pixelsPerUnit);
		Assert.equals(38, shape.viewWidth);
		near(0.5, shape.speed);
		final mesh = Std.downcast(shape.thing, h3d.scene.Mesh);
		Assert.notNull(mesh);
		final c = mesh.material.color;
		Assert.isTrue(c.r < 0.25 && c.b > 0.7, "a shape's colour");
		built.setParameter("team", 0xFF0000);
		Assert.isTrue(mesh == shape.thing, "a colour leaves the shape");
		Assert.isTrue(mesh.material.color.r > 0.99 && mesh.material.color.b < 0.01);
	}

	@Test
	public function testHowItIsSeen():Void {
		final built = builderOf(SET).buildWithParameters("page", new Map(), null, null, true);
		final view = built.getModel3D("scaled");
		view.pitch = 0;
		final mid = view.viewWidth / 2;
		// as a sprite that faces right: its nose (x) to the right, its up (z) up, its right wing (y) towards the viewer
		var p = seen(view, 1, 0, 0);
		near(mid + 7, p.x, "its nose to the right");
		near(mid, p.y);
		p = seen(view, 0, 0, 1);
		near(mid, p.x);
		near(mid - 7, p.y, "its up up");
		p = seen(view, 0, 1, 0);
		near(mid, p.x);
		near(mid, p.y, "its right wing towards the viewer");

		// from above: its nose still to the right, its right wing down the screen
		view.tilt = 90;
		p = seen(view, 1, 0, 0);
		near(mid + 7, p.x);
		near(mid, p.y);
		p = seen(view, 0, 1, 0);
		near(mid, p.x);
		near(mid + 7, p.y, "its right wing down the screen");

		// turned a quarter round its up, from above: its nose where its right wing was
		view.turn = 90;
		p = seen(view, 1, 0, 0);
		near(mid, p.x);
		near(mid + 7, p.y);

		// its nose lifted, level: straight up at 90
		view.turn = 0;
		view.tilt = 0;
		view.pitch = 90;
		p = seen(view, 1, 0, 0);
		near(mid, p.x);
		near(mid - 7, p.y, "its nose straight up");
		p = seen(view, 0, 1, 0);
		near(mid, p.x);
		near(mid, p.y, "its wing stays where it was");

		// banked round its nose, level: its right wing straight down at 90, its nose where it was
		view.pitch = 0;
		view.roll = 90;
		p = seen(view, 0, 1, 0);
		near(mid, p.x);
		near(mid + 7, p.y, "its right wing straight down");
		p = seen(view, 1, 0, 0);
		near(mid + 7, p.x, "its nose stays where it was");
		near(mid, p.y);

		// read from the thing outwards: banked, then its nose lifted, it still rolls round its own nose
		view.pitch = 90;
		p = seen(view, 1, 0, 0);
		near(mid, p.x);
		near(mid - 7, p.y, "its nose up, banked or not");
	}

	@Test
	public function testItsValuesAreSetInPlace():Void {
		final built = builderOf(SET).buildWithParameters("page", new Map(), null, null, true);
		final file = built.getModel3D("file");
		near(90, file.tilt);
		near(0, file.turn);
		Assert.isFalse(file.pixelated);
		Assert.isTrue(file.smooth);
		built.setParameter("heading", 135);
		built.setParameter("bank", -20);
		built.setParameter("crisp", true);
		Assert.isTrue(file == built.getModel3D("file"), "the same view");
		near(135, file.turn);
		near(-20, file.roll);
		Assert.isTrue(file.pixelated, "drawn at the screen's pixels");
		Assert.isFalse(file.smooth, "and not smoothed");
		Assert.equals(143, file.viewWidth, "turning it leaves its size");

		// a programmable3d is given its parameters in place
		final thing = built.getModel3D("thing");
		final crate = thing.programmable;
		Assert.notNull(crate);
		Assert.equals("crate", crate.programmableName);
		Assert.equals(0x3060C0, (crate.getParameter("team") : Int) & 0xFFFFFF, "the screen's parameter, given to the thing");
		near(20, thing.pixelsPerUnit);
		built.setParameter("team", 0x00FF00);
		Assert.isTrue(crate == thing.programmable, "the same thing");
		Assert.equals(0x00FF00, crate.getParameter("team"));
		built.setParameter("big", true);
		near(2.0, crate.model.scaleX);
		near(20, thing.pixelsPerUnit, "a parameter of the thing leaves its size as it was fitted");
	}

	@Test
	public function testItsLight():Void {
		final built = builderOf(SET).buildWithParameters("page", new Map(), null, null, true);
		final alone = built.getModel3D("thing");
		Assert.isNull(alone.look, "with no look, a light of its own");
		Assert.notNull(@:privateAccess alone.ownLight);
		Assert.equals(0, alone.background >>> 24, "nothing behind it");
		// Heaps' shadow is black: left on, every face the light does not meet would be
		Assert.floatEquals(1.0, shadowOf(alone), "and no shadow");
		Assert.isFalse(alone.s3d.renderer.getPass(h3d.pass.DefaultShadowMap).enabled, "nor anything drawn for one");

		built.setParameter("lit", true);
		final lit = built.getModel3D("thing");
		Assert.isTrue(lit != alone, "another arm");
		Assert.notNull(lit.look);
		Assert.equals("dusk", lit.lookKey);
		Assert.isNull(@:privateAccess lit.ownLight, "the look's sun in place of its own light");
		Assert.notNull(lit.look.sunOf(lit.s3d));
		Assert.floatEquals(1.0, shadowOf(lit), "under a look with no shadows line, no shadow either");
		Assert.isFalse(lit.s3d.renderer.getPass(h3d.pass.DefaultShadowMap).enabled);
		Assert.equals(0, lit.background >>> 24, "a look's background is a scene's: still nothing behind it");
	}

	/** What a shadow leaves of a colour in a view: 1 is no shadow. */
	static function shadowOf(view:bh.ui.ModelView3D):Float {
		final pass = view.s3d.renderer.getPass(h3d.pass.DefaultShadowMap);
		return pass != null ? pass.color.r : -1.0;
	}

	@Test
	public function testWhatIsRefused():Void {
		Assert.stringContains("needs what it shows", parseError("#bad programmable() { model3d(): 0, 0 }"));
		Assert.stringContains("needs its size", parseError("#bad programmable() { model3d('plane'): 0, 0 }"));
		Assert.stringContains("not both", parseError("#bad programmable() { model3d('plane', size: 8, pixelsPerUnit: 2): 0, 0 }"));
		Assert.stringContains("unit: is now pixelsPerUnit:", parseError("#bad programmable() { model3d('plane', unit: 2): 0, 0 }"), "the name it had says its new one");
		Assert.stringContains("unknown setting", parseError("#bad programmable() { model3d('plane', size: 8, zoom: 2): 0, 0 }"));
		Assert.stringContains("given twice", parseError("#bad programmable() { model3d('plane', size: 8, size: 9): 0, 0 }"));
		Assert.stringContains("comes first", parseError("#bad programmable() { model3d(size: 8): 0, 0 }"));
		Assert.stringContains("color is a shape's", parseError("#bad programmable() { model3d('plane', size: 8, color: #FF0000): 0, 0 }"));
		Assert.stringContains("without ext", parseError("#bad programmable() { ext model3d('plane', size: 8): 0, 0 }"));

		final map = new Map<String, Dynamic>();
		Assert.stringContains("more than 0", errorOf(() -> builderOf("#bad programmable(s:float=0) { model3d('plane', size: $s): 0, 0 }").buildWithParameters("bad", map)));
		Assert.stringContains("zzz", errorOf(() -> builderOf("#bad programmable() { model3d('zzz', size: 8): 0, 0 }").buildWithParameters("bad", map)));
		Assert.stringContains("not found", errorOf(() -> builderOf("#bad programmable() { model3d(nobody(), size: 8): 0, 0 }").buildWithParameters("bad", map)));
		Assert.stringContains("no parameter", errorOf(() -> builderOf(SET + "\n#bad programmable() { model3d(crate(hat => 1), size: 8): 0, 0 }").buildWithParameters("bad", map)));
		Assert.stringContains("look", errorOf(() -> builderOf(SET + "\n#bad programmable() { model3d(crate(), size: 8, look: 'noon'): 0, 0 }").buildWithParameters("bad", map)));
		Assert.stringContains("0 or more", errorOf(() -> builderOf("#bad programmable() { model3d('plane', size: 8, pad: -1): 0, 0 }").buildWithParameters("bad", map)));
	}

	@Test
	public function testALargeOneIsDrawnSmallerNotCutOff():Void {
		final s2d = new h2d.Scene();
		final view = new ModelView3D(s2d);
		view.setThing(single("plane"));
		near(3000, view.fit(3000), "the pixels a unit is are as asked");
		// room for the cube turned any way round its origin: twice the root of 3 times 3000, and 2 pixels a side
		Assert.equals(10397, view.viewWidth, "the view is as large as the thing needs, past the largest picture");
		Assert.equals(10397, view.viewHeight);
		final far = seen(view, 1, 1, 1);
		Assert.isTrue(far.x > 0 && far.x < view.viewWidth && far.y > 0 && far.y < view.viewHeight, "its far corner is in the view: " + far);
		s2d.syncOnly(0.016);
		final picture = @:privateAccess view.picture;
		Assert.isTrue(picture.width <= view.maxPicture && picture.height <= view.maxPicture, "its picture is no larger than a picture may be: it is drawn smaller");
		near(10397, view.tile.width, "and shown at the view's size");
		view.dispose();
	}

	@Test
	public function testItsShadowIsDrawnOnlyForALookThatSaysOne():Void {
		final builder = builderOf(SET + "
			#noon look(shade:bool=true) {
				sun: direction(-1, 0, -1)
				@(shade => true) shadows: 512, color: #202020
			}
			#mist look() {
				sun: direction(-1, 0, -1)
				sky: #3F7FD0
				fog: #00FF00, from: 0.1, to: 1
			}
		");
		final view = new ModelView3D();
		view.setThing(single("plane"));
		view.fit(40);
		final pass = view.s3d.renderer.getPass(h3d.pass.DefaultShadowMap);
		Assert.isFalse(pass.enabled, "with no look nothing is drawn for a shadow: a hundred of them would each draw one for nothing");
		Assert.floatEquals(1.0, shadowOf(view));

		view.setLook(builder.buildLook3D("dusk"), "dusk");
		Assert.isFalse(pass.enabled, "nor under a look with no shadows line");
		Assert.floatEquals(1.0, shadowOf(view), "which darkens nothing");

		final noon = builder.buildLook3D("noon");
		view.setLook(noon, "noon");
		Assert.isTrue(pass.enabled, "a look that says shadows has one");
		Assert.equals(512, pass.size);
		noon.setParameter("shade", false);
		Assert.isFalse(pass.enabled, "and when its line holds no longer, none again");
		Assert.floatEquals(1.0, shadowOf(view));
		noon.setParameter("shade", true);
		Assert.isTrue(pass.enabled);

		view.setLook(null);
		Assert.isFalse(pass.enabled, "the look taken off: its own light, and no shadow");
		Assert.floatEquals(1.0, shadowOf(view));
		view.dispose();
	}

	@Test
	public function testALooksSkyAndFogAreNotDrawnBehindIt():Void {
		final builder = builderOf(SET + "
			#mist look() {
				sun: direction(-1, 0, -1)
				sky: #3F7FD0
				fog: #00FF00, from: 0.1, to: 1
			}
		");
		final mist = builder.buildLook3D("mist");
		// in a scene the look has both
		final scene = new h3d.scene.Scene();
		mist.applyTo(scene);
		Assert.notNull(mist.skyOf(scene));
		Assert.notNull(Std.downcast(scene.lightSystem, bh.multianim.Look3D.LookLights3D).fog);

		final view = new ModelView3D();
		view.setThing(single("plane"));
		view.fit(40);
		view.setLook(mist, "mist");
		Assert.notNull(mist.sunOf(view.s3d), "a thing is lit by the look's sun");
		Assert.isNull(mist.skyOf(view.s3d), "and has no sky behind it");
		final lights = Std.downcast(view.s3d.lightSystem, bh.multianim.Look3D.LookLights3D);
		Assert.isTrue(lights == null || lights.fog == null, "nor fog over it");
		// the scene keeps its own
		Assert.notNull(mist.skyOf(scene));
		mist.removeFrom(scene);
		scene.dispose();
		view.dispose();
	}
}
