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
