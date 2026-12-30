package bh.test.examples;

import bh.multianim.Programmable3D;
import bh.test.BuilderTestBase;
import bh.test.TestResourceLoader;
import utest.Assert;

/**
 * A 3D scene beside codegen: a programmable that holds a `view3d` built by `@:manim` gives its view
 * typed and sets it in place, and `@:manim` on a 3D block (`programmable3d`, `look`, `camera`,
 * `scene`, `particles3d`) gives a typed factory and typed setters over what the builder builds.
 */
class Scene3DCodegenTest extends BuilderTestBase {
	function createMp():bh.test.MultiProgrammable {
		return new bh.test.MultiProgrammable(TestResourceLoader.createLoader(false));
	}

	@Test
	public function testAGeneratedScreenGivesItsViewTyped():Void {
		final page = createMp().scenePage.create();
		final view:bh.ui.View3D = page.getView3D("backdrop");
		Assert.equals(0, view.background, "with no clear: nothing is drawn behind the scene, as the builder's has it");
		Assert.equals(64, view.viewWidth);
		Assert.equals(48, view.viewHeight);
		Assert.equals("menu", view.sceneName);
		Assert.notNull(view.scene.programmable("hero"), "its scene is built, with its things");
		final scene = view.scene;

		page.setW(32);
		Assert.isTrue(view == page.getView3D("backdrop"), "a parameter sets the view in place");
		Assert.equals(32, view.viewWidth);
		Assert.isTrue(scene == view.scene, "its size leaves the scene it shows");

		page.setShow(bh.test.MultiProgrammable_ScenePage.Bare);
		Assert.equals("bare", view.sceneName, "another scene is shown in the same view");
		Assert.isNull(scene.root.parent);

		page.setFast(true);
		final quick = page.getView3D("quick");
		Assert.equals(8, quick.viewWidth);
		Assert.floatEquals(2.0, quick.speed);
		var said = "";
		try page.getView3D("label") catch (e:Dynamic) said = Std.string(e);
		Assert.stringContains("no view3d element", said);
	}

	@Test
	public function testAGeneratedScreenGivesAViewOfARepeatDrawnOrNot():Void {
		final page = createMp().sceneRow.create();
		final first = page.getView3D("cell", 0);
		final second = page.getView3D("cell", 1);
		Assert.equals(16, second.viewWidth);
		Assert.isTrue(first != second, "one a turn of the repeat");
		Assert.isTrue(page.getView3D("cell") == first, "by its name alone: the first");
		final shape = page.getModel3D("shape", 1);
		Assert.isTrue(shape != page.getModel3D("shape", 0));
		// a screen that is not shown yet (or is hidden): its views are given all the same, as a built screen's are
		page.visible = false;
		Assert.isTrue(page.getView3D("cell", 1) == second, "a view that is not drawn now is still the screen's view");
		Assert.isTrue(page.getView3D("cell", 0) == first);
		Assert.isTrue(page.getView3D("cell") == first);
		Assert.isTrue(page.getModel3D("shape", 1) == shape);
		page.visible = true;
		var said = "";
		try page.getView3D("cell", 7) catch (e:Dynamic) said = Std.string(e);
		Assert.stringContains("no view3d element", said);
		said = "";
		try page.getModel3D("cell", 1) catch (e:Dynamic) said = Std.string(e);
		Assert.stringContains("no model3d element", said);

		// a repeat as long as a parameter says
		final long = createMp().sceneRowOf.create();
		final third = long.getView3D("cell", 1);
		Assert.equals(16, third.viewWidth);
		long.visible = false;
		Assert.isTrue(long.getView3D("cell", 1) == third);
		Assert.isTrue(long.getView3D("cell", 0) != third);
	}

	@Test
	public function testAGeneratedScreensViewGivesItsInteractives():Void {
		final page = createMp().pickPage.create();
		final screen = new bh.test.UITestHarness.UITestScreen();
		screen.getSceneRoot().addChild(page);
		screen.addInteractives(page, "menu");
		Assert.notNull(screen.getInteractive("menu.close"));
		Assert.notNull(screen.getInteractive("menu.knob"), "what the view's scene shows is the screen's with the page's own");
		Assert.notNull(screen.getInteractive("menu.lever"), "and what a model3d shows");
		final view = page.getView3D("backdrop");
		final scene = view.scene;
		final knob = scene.programmable("first");

		// the pointer over it: autoStatus sets the thing's own parameter
		view.s3d.camera.screenRatio = 2;
		scene.update(0, view.s3d.camera);
		view.s3d.camera.update();
		view.pointer.refresh();
		final controller = screen.getController();
		function move(x:Float, y:Float)
			controller.handleMove(new h2d.col.Point(x, y), {
				sourceEvent: new hxd.Event(EMove),
				mousePoint: new h2d.col.Point(x, y),
				scene: null,
				pointer: bh.ui.controllers.UIController.Pointer.mouse
			});
		move(100, 50);
		Assert.equals("hover", knob.getParameter("status"));
		move(2, 2);
		Assert.equals("normal", knob.getParameter("status"));

		// a line of the thing that starts to hold, told to the screen by the view
		knob.setParameter("extra", true);
		Assert.notNull(screen.getInteractive("menu.dot"));
		knob.setParameter("extra", false);
		Assert.isNull(screen.getInteractive("menu.dot"));

		// registered by hand, as code written before the view did it: the screen's once
		final byHand = view.pointer.addThing(knob);
		screen.addInteractives(byHand, "hand");
		final object = byHand.getInteractives()[0];
		var wrappers = 0;
		for (w in @:privateAccess screen.interactiveWrappers)
			if (w.interactive == object)
				wrappers++;
		Assert.equals(1, wrappers, "one wrapper for it");
		Assert.notNull(screen.getInteractive("hand.knob"));
		Assert.isNull(screen.getInteractive("menu.knob"));

		Assert.equals(2, page.getInteractives().length, "the page's own and the model3d's: the one given by hand is not listed with them");
	}

	static function viewsUnder(o:h2d.Object, ?out:Array<bh.ui.View3D>):Array<bh.ui.View3D> {
		final found = out != null ? out : [];
		final view = Std.downcast(o, bh.ui.View3D);
		if (view != null)
			found.push(view);
		for (i in 0...o.numChildren)
			viewsUnder(o.getChildAt(i), found);
		return found;
	}

	/** A page whose view is not its own field: the screen has the view's things, and is told when
	 *  they are others. Gives how many times the page's listeners ran for one change. */
	function nested(name:String, page:h2d.Object, source:bh.ui.UIInteractiveSource):bh.test.UITestHarness.UITestScreen {
		final screen = new bh.test.UITestHarness.UITestScreen();
		screen.getSceneRoot().addChild(page);
		screen.addInteractives(source, "menu");
		var told = 0;
		source.addRebuildListener(() -> told++);
		Assert.notNull(screen.getInteractive("menu.knob"), name + ": the view's thing is the screen's");
		final view = viewsUnder(page)[0];
		view.scene.programmable("first").setParameter("extra", true);
		Assert.equals(1, told, name + ": the page's listeners are told once");
		Assert.notNull(screen.getInteractive("menu.dot"), name + ": a line that starts to hold is the screen's at once");
		view.scene.programmable("first").setParameter("extra", false);
		Assert.isNull(screen.getInteractive("menu.dot"), name);
		view.scene.setParameter("two", true);
		Assert.notNull(screen.getInteractive("menu.lever"), name + ": a thing the scene starts to show");
		view.scene.setParameter("two", false);
		Assert.isNull(screen.getInteractive("menu.lever"), name);
		return screen;
	}

	@Test
	public function testAGeneratedViewInARefAnArmOrARepeatTellsItsScreen():Void {
		final mp = createMp();
		final byRef = mp.pickByRef.create();
		nested("staticRef", byRef, byRef);

		final byArm = mp.pickByArm.create();
		var screen = nested("@switch arm", byArm, byArm);
		byArm.setParameter("m", "y");
		Assert.isNull(screen.getInteractive("menu.knob"), "the arm away takes the view's things with it");
		byArm.setParameter("m", "x");
		Assert.notNull(screen.getInteractive("menu.knob"));
		viewsUnder(byArm)[0].scene.programmable("first").setParameter("extra", true);
		Assert.notNull(screen.getInteractive("menu.dot"), "the view of an arm built again tells too");

		final byRepeat = mp.pickByRepeat.create();
		screen = nested("repeat", byRepeat, byRepeat);
		// (two views of one scene: two knobs with one id, which is warned of, and is not what is tried here)
		final warn = bh.ui.UIRichInteractiveHelper.warn;
		bh.ui.UIRichInteractiveHelper.warn = _ -> {};
		byRepeat.setN(2);
		bh.ui.UIRichInteractiveHelper.warn = warn;
		final views = viewsUnder(byRepeat);
		Assert.equals(2, views.length);
		views[1].scene.programmable("first").setParameter("extra", true);
		Assert.notNull(screen.getInteractive("menu.dot"), "the view of a repeat built again tells too");
	}

	@Test
	public function testAGeneratedScreenGivesItsModelTyped():Void {
		final page = createMp().modelPage.create();
		final thing:bh.ui.ModelView3D = page.getModel3D("thing");
		final crate = thing.programmable;
		Assert.notNull(crate, "its programmable3d is built");
		Assert.equals("crate", crate.programmableName);
		Assert.equals(0x3060C0, (crate.getParameter("team") : Int) & 0xFFFFFF, "the page's parameter, given to the thing");
		Assert.floatEquals(30.0, thing.pixelsPerUnit, "a box of 1 at 30 pixels");
		Assert.floatEquals(90.0, thing.tilt);
		Assert.equals("dusk", thing.lookKey);
		Assert.notNull(thing.look);

		page.setHeading(45);
		page.setTeam(0x00FF00);
		page.setPx(10);
		Assert.isTrue(thing == page.getModel3D("thing"), "a parameter sets the view in place");
		Assert.isTrue(crate == thing.programmable, "and leaves the thing it shows");
		Assert.floatEquals(45.0, thing.turn);
		Assert.equals(0x00FF00, (crate.getParameter("team") : Int) & 0xFFFFFF);
		Assert.floatEquals(10.0, thing.pixelsPerUnit);

		page.setBig(true);
		final block = page.getModel3D("block");
		Assert.floatEquals(4.0, block.pixelsPerUnit);
		Assert.isTrue(block.pixelated);
		final mesh = Std.downcast(block.thing, h3d.scene.Mesh);
		Assert.notNull(mesh, "a shape");
		Assert.isTrue(mesh.material.color.g > 0.99, "its colour from the page's parameter");
		var said = "";
		try page.getModel3D("label") catch (e:Dynamic) said = Std.string(e);
		Assert.stringContains("no model3d element", said);
	}

	@Test
	public function testAThingOf3DIsTyped():Void {
		final mp = createMp();
		final crate = mp.sceneCrate.create(0x102030);
		final thing:Programmable3D = crate;
		Assert.equals("crate", thing.programmableName);
		Assert.equals(0x102030, crate.getParameter("team"), "given as written");
		Assert.floatEquals(1.0, crate.model.scaleX);

		crate.setSize(bh.test.MultiProgrammable_SceneCrate.Big);
		Assert.floatEquals(2.0, crate.model.scaleX, "an enum by its constant");
		crate.setLit(true);
		Assert.equals(1, crate.particlesOn("top").length, "a bool as a Bool");
		crate.setTeam(0x00FF00);
		final c = crate.model.getMaterials()[0].color;
		Assert.isTrue(c.r < 0.01 && c.g > 0.99 && c.b < 0.01, "a colour as an Int");
		Assert.isTrue(crate.built == thing, "and it is the builder's thing");

		final big = mp.sceneCrate.create(0xFFFFFF, bh.test.MultiProgrammable_SceneCrate.Big, true);
		Assert.floatEquals(2.0, big.model.scaleX, "every parameter in create, in the order written");
		Assert.equals(1, big.particlesOn("top").length);
	}

	@Test
	public function testAShapesSizeIsATypedParameter():Void {
		final mp = createMp();
		final plank = mp.scenePlank.create();
		final mesh:h3d.scene.Mesh = cast plank.model.getChildAt(0);
		Assert.floatEquals(4.0, mesh.primitive.getBounds().xSize, "twice what the parameter says");
		plank.setLong(3);
		plank.setThick(5);
		Assert.isTrue(mesh == plank.model.getChildAt(0));
		Assert.floatEquals(6.0, mesh.primitive.getBounds().xSize);
		Assert.floatEquals(5.0, mesh.primitive.getBounds().zSize);

		// and given by a page that shows it, as the builder's page does
		final page = mp.plankPage.create();
		final thing = page.getModel3D("thing");
		final shown = thing.programmable;
		final wide = thing.viewWidth;
		page.setLong(6);
		Assert.isTrue(shown == thing.programmable, "the thing stays");
		Assert.floatEquals(12.0, Programmable3D.boxOf(shown).xSize);
		Assert.floatEquals(10.0, thing.pixelsPerUnit);
		Assert.isTrue(thing.viewWidth > wide, "its picture has room for it: " + thing.viewWidth + " over " + wide);
	}

	@Test
	public function testAGeneratedScreenShowsAThingOfAnImport():Void {
		final page = createMp().plankPage.create();
		final theirs = page.getModel3D("theirs");
		final guard = theirs.programmable;
		Assert.notNull(guard, "a programmable3d of the import");
		Assert.equals("guard", guard.programmableName);
		Assert.equals(0x3060C0, (guard.getParameter("team") : Int) & 0xFFFFFF, "with the page's parameters");
		Assert.floatEquals(20.0, theirs.pixelsPerUnit, "2 long at 40 pixels, as its block is written");
		page.setTeam(0x00FF00);
		page.setLong(4);
		Assert.isTrue(guard == theirs.programmable, "set in place");
		Assert.equals(0x00FF00, (guard.getParameter("team") : Int) & 0xFFFFFF);
		Assert.floatEquals(4.0, Programmable3D.boxOf(guard).ySize);
		Assert.floatEquals(20.0, theirs.pixelsPerUnit);
	}

	@Test
	public function testATypedSceneAndThingHaveThingsOfAnImport():Void {
		inline function team(thing:Programmable3D):Int
			return (thing.getParameter("team") : Int) & 0xFFFFFF;
		function carried(by:Programmable3D):Programmable3D
			return Std.downcast(by.attachments("top")[0], Programmable3D);
		final mp = createMp();
		final post = mp.scenePost.create();
		final guard = post.programmable("theirs");
		Assert.equals("guard", guard.programmableName);
		Assert.floatEquals(3.0, Programmable3D.boxOf(guard).ySize);
		post.setTeam(0x00FF00);
		Assert.isTrue(guard == post.programmable("theirs"), "set in place");
		Assert.equals(0x00FF00, team(guard));
		Assert.equals(0x00FF00, team(carried(post.programmable("carrier"))));

		final carrier = mp.sceneCarrier.create();
		final onTop = carried(carrier);
		Assert.equals(0x3060C0, team(onTop));
		carrier.setTeam(0xFF0000);
		Assert.isTrue(onTop == carried(carrier));
		Assert.equals(0xFF0000, team(onTop));
	}

	@Test
	public function testAnglesInACurveAndFractionsInAPathAreGeneratedAsBuilt():Void {
		final mp = createMp();
		final loader = TestResourceLoader.createLoader(false);
		final builder = loader.loadMultiAnim("test/examples/218-scene3d/scene3d.manim");
		Assert.floatEquals(Math.PI / 2, mp.plankPage.getCurve_lean().getValue(0.5), "90deg");
		Assert.floatEquals(Math.PI, mp.plankPage.getCurve_lean().getValue(1), "0.5turn");
		Assert.floatEquals(1.5, mp.plankPage.getCurve_swing().getValue(1), "1.5rad");
		for (i in 0...11) {
			final t = i / 10;
			Assert.floatEquals(builder.getCurve("lean").getValue(t), mp.plankPage.getCurve_lean().getValue(t), "lean at " + t);
			Assert.floatEquals(builder.getCurve("swing").getValue(t), mp.plankPage.getCurve_swing().getValue(t), "swing at " + t);
		}
		final end = mp.plankPage.getPath_hill().getPoint(1);
		Assert.floatEquals(6.0, end.x, "4.5 and then 1.5");
		Assert.floatEquals(2.25, end.y);
		final ours = builder.createAnimatedPath("climb"), theirs = mp.plankPage.createAnimatedPath_climb();
		for (i in 0...11) {
			final a = ours.seek(i / 10), x = a.position.x, y = a.position.y, r = a.rotation;
			final b = theirs.seek(i / 10);
			Assert.floatEquals(x, b.position.x, "x at " + i);
			Assert.floatEquals(y, b.position.y, "y at " + i);
			Assert.floatEquals(r, b.rotation, "turn at " + i);
		}
		Assert.floatEquals(Math.PI, theirs.seek(1).rotation);
	}

	@Test
	public function testALookACameraASceneAndParticlesAreTyped():Void {
		final mp = createMp();
		final look = mp.sceneLook.create(bh.test.MultiProgrammable_SceneLook.Night);
		Assert.equals(0x101828, look.background);
		Assert.isNull(look.fog);
		look.setMist(true);
		Assert.notNull(look.fog);
		look.setTime(bh.test.MultiProgrammable_SceneLook.Day);
		Assert.equals(0x9FC4E0, look.background);

		final rig = mp.sceneCamera.create();
		Assert.floatEquals(6.0, rig.distance);
		rig.setFar(9);
		Assert.floatEquals(9.0, rig.distance);
		rig.setClose(true);
		Assert.floatEquals(3.0, rig.distance);

		final scene = mp.sceneMenu.create();
		Assert.floatEquals(1.0, scene.programmable("hero").x);
		scene.setHero(bh.test.MultiProgrammable_SceneMenu.Two);
		Assert.floatEquals(2.0, scene.programmable("hero").x);
		scene.setTeam(0xFF0000);
		Assert.equals(0xFF0000, scene.programmable("hero").getParameter("team"));
		Assert.equals(0x404040, scene.look.ambient);

		final puff = mp.scenePuff.create();
		final parts:bh.multianim.Particles3D = puff;
		Assert.equals("puff", parts.particlesName);
		Assert.equals(12, @:privateAccess parts.count);
	}
}
