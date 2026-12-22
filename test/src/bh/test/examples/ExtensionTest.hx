package bh.test.examples;

import utest.Assert;
import bh.multianim.BuilderError;
import bh.multianim.ExtCatalog;
import bh.multianim.Extensions;
import bh.multianim.LiveProgrammable;
import bh.test.BuilderTestBase.BuildMode;
import bh.test.ext.StubInfo;
import bh.test.ext.StubPoint;

/** One built programmable, from the builder or from codegen, as a test reads it. **/
private typedef Built = {
	root:h2d.Object,
	live:LiveProgrammable,
	ext:(name:String) -> Null<ExtElement>,
	extAt:(name:String, index:Int) -> Null<ExtElement>,
	extAt2:(name:String, x:Int, y:Int) -> Null<ExtElement>,
};

/**
	Integration points (`ext`), through the test point `stub` (`bh.test.ext.StubPoint`, described at compile time by
	`StubInfo.describe()` in test-common.hxml): every case built by the builder and by codegen alike.

	Fixture: test/examples/215-extension/extension.manim
**/
class ExtensionTest extends BuilderTestBase {
	static inline var PATH = "test/examples/215-extension/extension.manim";

	function setup():Void {
		StubInfo.describe();
		StubPoint.install();
		Extensions.whenMissing = Fail;
	}

	function teardown():Void {
		StubInfo.describe();
		StubPoint.install();
		Extensions.whenMissing = Fail;
	}

	function createMp():bh.test.MultiProgrammable {
		return new bh.test.MultiProgrammable(TestResourceLoader.createLoader(false));
	}

	function builder(name:String):Built {
		final r = BuilderTestBase.buildFromFile(PATH, name, null, Incremental);
		return {
			root: r.object,
			live: r,
			ext: n -> r.getExt(n),
			extAt: (n, i) -> r.getExtByIndex(n, i),
			extAt2: (n, x, y) -> r.getExtByIndex(n, x, y),
		};
	}

	function codegen(name:String):Built {
		final mp = createMp();
		final inst:Dynamic = switch name {
			case "extHero": mp.extHero.create();
			case "extFlow": mp.extFlow.create();
			case "extRepeat": mp.extRepeat.create();
			case "extArms": mp.extArms.create();
			case "extLook": mp.extLook.create();
			case "extLivePoint": mp.extLivePoint.create();
			case "extNested": mp.extNested.create();
			case "extSwitch": mp.extSwitch.create();
			case "extArmInput": mp.extArmInput.create();
			case "extMixed": mp.extMixed.create();
			case "extGrid": mp.extGrid.create();
			case "extGridN": mp.extGridN.create();
			case "extNames": mp.extNames.create();
			case "extNamedColor": mp.extNamedColor.create();
			case "extMoved": mp.extMoved.create();
			case "extRepeatN": mp.extRepeatN.create();
			default: throw "no " + name;
		};
		return {
			root: cast inst,
			live: cast inst,
			ext: n -> inst.getExt(n),
			// (through Dynamic every argument is passed)
			extAt: (n, i) -> inst.getExtByIndex(n, i, null),
			extAt2: (n, x, y) -> inst.getExtByIndex(n, x, y),
		};
	}

	function both(name:String, check:(b:Built, how:String) -> Void):Void {
		check(builder(name), "builder");
		check(codegen(name), "codegen");
	}

	static function stub(e:Null<ExtElement>):StubElement {
		Assert.notNull(e);
		return cast e.handle;
	}

	static function text(b:Built, name:String):String {
		final t:h2d.Text = cast b.live.getNamedDrawn(name);
		return t.text;
	}

	static function at(b:Built, name:String):String {
		final o = b.live.getNamedDrawn(name);
		return o.x + "," + o.y;
	}

	// ---- By itself: inputs from parameters, settled outputs read ----

	@Test
	public function testBuiltWithItsInputs():Void {
		both("extHero", (b, how) -> {
			final before = StubElement.made;
			final e = stub(b.ext("hero"));
			Assert.equals(before, StubElement.made, how + ": made once, at the build");
			Assert.equals("chars/hero.stub", e.file, how);
			Assert.equals("idle", e.values.get("animation"), how);
			Assert.floatEquals(1.0, e.values.get("speed"), how);
			Assert.same(["base", "none"], e.values.get("skins"), how);
			Assert.equals("calm", e.values.get("mode"), how);
			Assert.equals(3, e.values.get("count"), how);
			Assert.equals(0xFFFF0000, e.values.get("color"), how);
			final att:Map<String, String> = e.values.get("attachments");
			Assert.equals("sword", att.get("hand"), how);
			Assert.isFalse(e.values.exists("loop"), how + ": an input not written is not given");
			Assert.same([], e.setCalls, how);
			// settled outputs at the build
			Assert.equals("1.5", text(b, "dur"), how + ": $hero.out(\"duration\")");
			Assert.equals("13,20", at(b, "spark"), how + ": $hero.point(\"hand\") where the ext draws it");
		});
	}

	@Test
	public function testAPointFollowsAnExtAParameterMoves():Void {
		both("extMoved", (b, how) -> {
			Assert.equals("13,20", at(b, "spark"), how);
			b.live.setParameter("px", 20);
			Assert.equals("23,20", at(b, "spark"), how + ": the hand where the ext stands now");
		});
	}

	@Test
	public function testCodegenTypedHandle():Void {
		final mp = createMp();
		final inst = mp.extHero.create();
		final e:StubElement = inst.extHandle_hero();
		Assert.equals("idle", e.animation());
	}

	@Test
	public function testInputSetInPlaceOutputsAgain():Void {
		both("extHero", (b, how) -> {
			final e = stub(b.ext("hero"));
			final made = StubElement.made;
			b.live.setParameter("anim", "walk");
			Assert.equals(made, StubElement.made, how + ": set in place, never made again");
			Assert.same(["animation"], e.setCalls, how + ": only the input the param feeds (mode stays calm: not written)");
			Assert.equals("walk", e.animation(), how);
			Assert.equals("0.8", text(b, "dur"), how + ": the duration worked out again");
			Assert.equals("15,22", at(b, "spark"), how + ": the hand worked out again");
			b.live.setParameter("fast", true);
			Assert.same(["animation", "speed"], e.setCalls, how);
			Assert.equals("0.4", text(b, "dur"), how);
			b.live.setParameter("anim", "attack");
			Assert.same(["animation", "speed", "animation", "mode"], e.setCalls, how + ": mode written when its value changes");
			Assert.equals("angry", e.values.get("mode"), how);
			b.live.setParameter("hat", "cape");
			Assert.same(["base", "cape"], e.values.get("skins"), how + ": a list input");
		});
	}

	@Test
	public function testUnrelatedParamWritesNothing():Void {
		both("extHero", (b, how) -> {
			final e = stub(b.ext("hero"));
			b.live.setParameter("label", "other");
			Assert.same([], e.setCalls, how);
			Assert.equals("other", text(b, "lbl"), how);
		});
	}

	@Test
	public function testUnboundInputLeftAlone():Void {
		both("extHero", (b, how) -> {
			final e = stub(b.ext("hero"));
			// game code drives an input the file leaves unbound
			e.set("loop", false);
			e.set("count", 9);
			b.live.setParameter("anim", "walk");
			b.live.setParameter("fast", true);
			Assert.equals(false, e.values.get("loop"), how);
			Assert.equals(9, e.values.get("count"), how + ": count is bound to no param, never written again");
			Assert.same(["loop", "count", "animation", "speed"], e.setCalls, how);
		});
	}

	@Test
	public function testLastWriteStands():Void {
		both("extHero", (b, how) -> {
			final e = stub(b.ext("hero"));
			e.set("animation", "attack");
			b.live.setParameter("label", "y");
			Assert.equals("attack", e.animation(), how + ": a param that feeds no input writes nothing");
			b.live.setParameter("anim", "walk");
			Assert.equals("walk", e.animation(), how + ": the param, written later, stands");
		});
	}

	// ---- In a flow, a repeat, arms; tinted and scaled ----

	@Test
	public function testBoxInAFlow():Void {
		both("extFlow", (b, how) -> {
			b.root.getBounds(); // the flow lays out
			final host = Extensions.hostOf([b.live.getNamedDrawn("hero")]);
			final bounds = host.getSize();
			Assert.floatEquals(40, bounds.width, how + ": size: 40, 12");
			Assert.floatEquals(12, bounds.height, how);
			// the box from the element's own top-left (-10, -30), 40 wide: a flow takes a child to its right edge (30)
			Assert.floatEquals(35, b.live.getNamedDrawn("after").x, how + ": the next item placed after its box, at " + b.live.getNamedDrawn("after").x);
		});
	}

	@Test
	public function testOneAnIteration():Void {
		both("extRepeat", (b, how) -> {
			for (i in 0...3)
				Assert.equals(i, stub(b.extAt("hero", i)).values.get("count"), how + " [" + i + "]");
		});
	}

	@Test
	public function testOneAnArm():Void {
		both("extArms", (b, how) -> {
			Assert.equals("walk", stub(b.ext("hero")).animation(), how + ": the arm drawn");
			Assert.equals("5,-18", at(b, "spark"), how);
			b.live.setParameter("big", true);
			Assert.equals("attack", stub(b.ext("hero")).animation(), how + ": the other arm");
			Assert.equals("8,-25", at(b, "spark"), how + ": its point read again when the arm changes");
		});
	}

	@Test
	public function testTintedAndScaled():Void {
		both("extLook", (b, how) -> {
			final host = Extensions.hostOf([b.live.getNamedDrawn("hero")]);
			Assert.equals(0xFFFF0000, host.color.toColor(), how + ": tint: on the host");
			Assert.floatEquals(5, host.x, how);
			b.live.setParameter("s", 2.0);
			Assert.floatEquals(2, host.scaleX, how + ": scale: $s");
			// the tint goes to what the element draws when synced
			final s2d = VisualTestBase.appInstance.s2d;
			s2d.addChild(b.root);
			@:privateAccess host.sync(@:privateAccess s2d.ctx);
			b.root.remove();
			Assert.equals(0xFFFF0000, (cast stub(b.ext("hero")).object : h2d.Drawable).color.toColor(), how);
		});
	}

	// ---- In a container arm, a @switch arm, a repeat of a count from a parameter ----

	@Test
	public function testAnArmThatIsAContainer():Void {
		both("extNested", (b, how) -> {
			Assert.equals("walk", stub(b.ext("hero")).animation(), how + ": the arm drawn");
			Assert.equals("5,-18", at(b, "spark"), how);
			b.live.setParameter("big", true);
			Assert.equals("attack", stub(b.ext("hero")).animation(), how + ": the other arm's, not the hidden one's");
			Assert.equals("8,-25", at(b, "spark"), how + ": its point read again when the container's arm changes");
			b.live.setParameter("big", false);
			Assert.equals("walk", stub(b.ext("hero")).animation(), how + ": and back");
			Assert.equals("5,-18", at(b, "spark"), how);
		});
	}

	@Test
	public function testInASwitchArmSetInPlace():Void {
		both("extSwitch", (b, how) -> {
			final e = stub(b.ext("hero"));
			final made = StubElement.made;
			b.live.setParameter("anim", "walk");
			Assert.equals(made, StubElement.made, how + ": an input of an ext in a @switch arm is set in place, the arm not built again");
			Assert.isTrue(e == stub(b.ext("hero")), how + ": the same element");
			Assert.same(["animation"], e.setCalls, how);
			Assert.equals("0.8", text(b, "dur"), how + ": its duration read again, from outside the switch");
			// a param something else in the arm uses builds the arm again, and the element with it
			b.live.setParameter("label", "y");
			Assert.equals(made + 1, StubElement.made, how + ": the arm built again for its text");
			Assert.equals(1, e.disposals, how + ": the element it replaced disposed, once");
			Assert.equals("walk", stub(b.ext("hero")).animation(), how + ": the new one made with the input as it stands");
		});
	}

	@Test
	public function testInASwitchArmOutputsFollowTheArm():Void {
		both("extSwitch", (b, how) -> {
			final first = stub(b.ext("hero"));
			Assert.equals("1.5", text(b, "dur"), how);
			b.live.setParameter("mode", "b");
			Assert.equals("attack", stub(b.ext("hero")).animation(), how + ": the other arm's element");
			Assert.equals("0.5", text(b, "dur"), how + ": the duration read again when the arm changes");
			Assert.equals(1, first.disposals, how + ": the element of the arm taken away disposed, once");
			// an expression of an output and a param, worked out again on the param
			b.live.setParameter("k", 3);
			Assert.equals("1.5", text(b, "scaled"), how + ": 0.5 * 3");
		});
	}

	@Test
	public function testAFloatOutputInArithmetic():Void {
		both("extSwitch", (b, how) -> {
			Assert.equals("1.5", text(b, "scaled"), how + ": 1.5 * 1, not truncated to 1");
			b.live.setParameter("k", 2);
			Assert.equals("3", text(b, "scaled"), how + ": 1.5 * 2");
			b.live.setParameter("anim", "walk");
			Assert.equals("1.6", text(b, "scaled"), how + ": 0.8 * 2");
			Assert.equals("20 x 30", text(b, "box"), how + ": a size as text");
		});
	}

	@Test
	public function testAFloatOutputWhereAWholeNumberIsWanted():Void {
		both("extSwitch", (b, how) -> {
			// arithmetic written bare in a text is a whole number: worked out as a float and truncated once, as an
			// expression with a float literal is, not operand by operand (1.5 * 2 is 3, not 1 * 2)
			b.live.setParameter("k", 2);
			Assert.equals("3", text(b, "whole"), how + ": 1.5 * 2");
			b.live.setParameter("anim", "walk");
			Assert.equals("1", text(b, "whole"), how + ": 0.8 * 2 is 1.6, not 0 * 2");
		});
	}

	@Test
	public function testAnArmHiddenWhenBuiltWithABoundInput():Void {
		both("extArmInput", (b, how) -> {
			Assert.equals("0.8", text(b, "dur"), how);
			b.live.setParameter("big", true);
			Assert.equals("1.5", text(b, "dur"), how + ": the arm shown now, built when first shown");
			b.live.setParameter("anim", "attack");
			Assert.equals("attack", stub(b.ext("hero")).animation(), how);
			Assert.equals("0.5", text(b, "dur"), how + ": read again on an input of an arm that was not built when the reader was");
		});
	}

	@Test
	public function testANameWithASiteGeneratedAndOthersBuiltAtRunTime():Void {
		both("extMixed", (b, how) -> {
			Assert.equals("walk", stub(b.ext("hero")).animation(), how);
			Assert.equals("0.8", text(b, "dur"), how + ": the @switch arm's, read from outside");
			b.live.setParameter("mode", "b");
			Assert.equals("idle", stub(b.ext("hero")).animation(), how);
			Assert.equals("1.5", text(b, "dur"), how + ": the other arm of the switch");
			b.live.setParameter("big", true);
			Assert.equals("attack", stub(b.ext("hero")).animation(), how);
			Assert.equals("0.5", text(b, "dur"), how + ": the one outside the switch, now drawn");
			b.live.setParameter("big", false);
			Assert.equals("idle", stub(b.ext("hero")).animation(), how);
			Assert.equals("1.5", text(b, "dur"), how + ": the switch's again");
		});
	}

	@Test
	public function testOneACellOfAGridOfIterations():Void {
		for (name in ["extGrid", "extGridN"])
			both(name, (b, how) -> {
				Assert.equals(1, stub(b.extAt2("hero", 0, 1)).values.get("count"), name + " " + how);
				Assert.equals(10, stub(b.extAt2("hero", 1, 0)).values.get("count"), name + " " + how);
				Assert.equals(11, stub(b.extAt2("hero", 1, 1)).values.get("count"), name + " " + how);
			});
		both("extGridN", (b, how) -> {
			b.live.setParameter("n", 3);
			Assert.equals(21, stub(b.extAt2("hero", 2, 1)).values.get("count"), how + ": a cell of the column added");
		});
	}

	@Test
	public function testAnOutputThatIsNoNumber():Void {
		both("extNames", (b, how) -> {
			Assert.equals("idle, walk, attack", text(b, "names"), how + ": a list where text is wanted is its text");
			Assert.equals("idle, walk, attack2", text(b, "joined"), how + ": joined, as text beside a number is");
		});
		final fromBuilder = try {
			BuilderTestBase.buildFromFile(PATH, "extNamesAsNumber", null, Incremental);
			"";
		} catch (e:BuilderError) e.message;
		Assert.stringContains("animationNames", fromBuilder, "builder: a list where a number is wanted is refused, not read as 0");
		Assert.stringContains("not a number", fromBuilder);
		final fromCodegen = try {
			createMp().extNamesAsNumber.create();
			"";
		} catch (e:BuilderError) e.message;
		Assert.stringContains("animationNames", fromCodegen, "codegen: the same");
		Assert.stringContains("not a number", fromCodegen);
	}

	@Test
	public function testAColourByItsName():Void {
		both("extNamedColor", (b, how) -> {
			Assert.equals(0xFF000000, stub(b.ext("plain")).values.get("color"), how + ": black");
			Assert.equals(0xFF0000FF, stub(b.ext("hero")).values.get("color"), how + ": blue");
			b.live.setParameter("warm", true);
			Assert.equals(0xFFFF0000, stub(b.ext("hero")).values.get("color"), how + ": red, set in place");
		});
	}

	@Test
	public function testTypedHandleOfOneInASwitchArm():Void {
		final inst = createMp().extSwitch.create();
		final h:bh.test.ext.StubPoint.StubElement = inst.extHandle_hero();
		Assert.notNull(h, "codegen's typed getter reaches an ext the builder builds in a @switch arm");
		Assert.equals("idle", h.animation());
		inst.setParameter("mode", "b");
		Assert.equals("attack", inst.extHandle_hero().animation(), "the arm shown now");
	}

	@Test
	public function testOneAnIterationOfACountFromAParam():Void {
		both("extRepeatN", (b, how) -> {
			final first = stub(b.extAt("hero", 0));
			final second = stub(b.extAt("hero", 1));
			Assert.equals(1, second.values.get("count"), how);
			b.live.setParameter("n", 3);
			Assert.equals(2, stub(b.extAt("hero", 2)).values.get("count"), how + ": the new iteration");
			Assert.equals(1, first.disposals, how + ": an iteration built again disposes its element, once");
			Assert.equals(1, second.disposals, how);
		});
	}

	// ---- Bounds, the clock, disposal ----

	@Test
	public function testBoundsAreWhatIsDrawn():Void {
		both("extFlow", (b, how) -> {
			final host = Extensions.hostOf([b.live.getNamedDrawn("hero")]);
			// what a filter sizes its texture by: the drawing (20 x 30), not the box written (40 x 12)
			final drawn = host.getBounds(host);
			Assert.floatEquals(20, drawn.width, how + ": bounds are the drawing's, got " + drawn.width + " x " + drawn.height);
			Assert.floatEquals(30, drawn.height, how);
			Assert.floatEquals(40, host.getSize().width, how + ": its size, for a flow, is its box");
		});
	}

	@Test
	public function testAdvancedOnceWhenAnotherLeavesTheScene():Void {
		final b = builder("extRepeat");
		final e = [for (i in 0...3) stub(b.extAt("hero", i))];
		final s2d = VisualTestBase.appInstance.s2d;
		s2d.addChild(b.root);
		final first = b.live.getNamedDrawn("hero", 0);
		// an element's advance reaches game code (an event), which takes another element out of the scene
		e[1].onAdvance = () -> first.remove();
		Extensions.advance(0.5);
		b.root.remove();
		Assert.equals(1, e[1].advances, "advanced once in the frame it takes another out");
		Assert.equals(1, e[2].advances);
	}

	@Test
	public function testElementDisposedWhenItsBuildIsRefused():Void {
		StubElement.last = null;
		final err = catchBuild('#x programmable() {
			#h ext stub("f", animation: jump): 0, 0
		}');
		Assert.notNull(err);
		final e = StubElement.last;
		Assert.notNull(e, "the element was made before its names were checked");
		if (e != null)
			Assert.equals(1, e.disposals, "and disposed when the check refused it");
	}

	@Test
	public function testARefusedWriteIsGivenAgain():Void {
		final b = builder("extHero");
		final e = stub(b.ext("hero"));
		final host = Extensions.hostOf([b.live.getNamedDrawn("hero")]);
		final ctx = new ExtContext(TestResourceLoader.createLoader(false), "stub");
		StubElement.failSets = 1;
		var threw = false;
		try
			host.write("animation", "walk", ctx)
		catch (x:Dynamic)
			threw = true;
		StubElement.failSets = 0;
		Assert.isTrue(threw, "the element refused the write");
		host.write("animation", "walk", ctx);
		Assert.same(["animation", "animation"], e.setCalls, "a write the element refused is not taken as written");
		Assert.equals("walk", e.animation());
	}

	// ---- A description a file could not use ----

	@Test
	public function testDescribeRefusesWhatAFileCannotGive():Void {
		function info(inputs:Array<bh.multianim.ShaderCatalog.ShaderParamInfo>):ExtPointInfo
			return {
				name: "bad",
				says: "",
				library: "x",
				install: "x",
				files: [],
				inputs: inputs,
				outputs: [],
				events: [],
				licence: {name: "MIT", url: "", personNeedsOne: false},
			};
		function refused(i:ExtPointInfo):String {
			final said = try {
				ExtCatalog.describe(i);
				"";
			} catch (e:Dynamic) Std.string(e);
			ExtCatalog.forget("bad");
			return said;
		}
		Assert.stringContains("size", refused(info([{name: "size", type: CFFloat}])), "an input named size: `size:` is the element's box");
		Assert.stringContains("palette", refused(info([{name: "colors", type: CFPalette}])), "a palette input: a point takes none");
		Assert.equals("", refused(info([{name: "speed", type: CFFloat}])));
	}

	@Test
	public function testAMapThatIsNoPairsAtBuild():Void {
		ExtCatalog.forget("stub"); // the parse cannot check it: the build does
		final err = catchBuild('#x programmable() {
			#h ext stub("f", attachments: sword): 0, 0
		}');
		StubInfo.describe();
		Assert.notNull(err, "a map input given a word is refused, not taken as an empty map");
		if (err != null) {
			Assert.equals("ext_input", err.code);
			Assert.stringContains("list of pairs", err.message);
		}
	}

	@Test
	public function testAnErrorCarriesWhereTheExtIs():Void {
		final err = catchBuild('#x programmable() {
			point: 0, 0
			#h ext stub("f", animation: jump): 0, 0
		}');
		Assert.notNull(err);
		#if MULTIANIM_DEV
		if (err != null) {
			final pos = err.parsedPos();
			Assert.notNull(pos, "an ext's error carries its node: a tool gets file, line and column");
			if (pos != null)
				Assert.isTrue(pos.line > 1, "line " + pos.line);
		}
		#end
	}

	// ---- The screen's clock ----

	@Test
	public function testAdvancedInTheSceneOnly():Void {
		final b = builder("extHero");
		final e = stub(b.ext("hero"));
		Extensions.advance(0.5);
		Assert.floatEquals(0, e.time, "not in a scene: not advanced");
		final s2d = VisualTestBase.appInstance.s2d;
		s2d.addChild(b.root);
		Extensions.advance(0.5);
		Assert.floatEquals(0.5, e.time, "in the scene");
		b.root.remove();
		Extensions.advance(0.5);
		Assert.floatEquals(0.5, e.time, "taken out: not advanced");
	}

	@Test
	public function testLiveOutputNotInAnExpression():Void {
		final err = catchBuild('#x programmable() {
			#h ext stub("f"): 0, 0
			text(dd, $$h.out("time"), #FFFFFF): 0, 0
		}');
		Assert.notNull(err);
		Assert.stringContains("live", err.message);
	}

	@Test
	public function testLivePointNotInAnExpression():Void {
		// the stub answers "tip", but its description lists it as live: refused as out() refuses a live output
		for (how in ["builder", "codegen"]) {
			var err:Null<BuilderError> = null;
			try {
				how == "builder" ? builder("extLivePoint") : codegen("extLivePoint");
			} catch (e:BuilderError) {
				err = e;
			}
			Assert.notNull(err, how + ": a live point read in an expression is an error");
			if (err != null) {
				Assert.equals("ext_output", err.code, how);
				Assert.stringContains('point "tip" is live', err.message, how);
				Assert.stringContains("through the handle", err.message, how);
			}
		}
	}

	// ---- Errors ----

	@Test
	public function testUnknownNameListsTheNames():Void {
		final err = catchBuild('#x programmable(a:string="jump") {
			#h ext stub("f", animation: $$a): 0, 0
		}');
		Assert.notNull(err);
		Assert.stringContains('"jump" is not one of the file\'s animationNames: idle, walk, attack', err.message);
		// and when a param brings one later
		final r = BuilderTestBase.buildFromSource('#x programmable(a:string="hat") {
			#h ext stub("f", skins: [$$a]): 0, 0
		}', "x", null, Incremental);
		final failed = try {
			r.setParameter("a", "crown");
			null;
		} catch (e:BuilderError) e;
		Assert.notNull(failed);
		Assert.stringContains("skinNames: base, none, hat, cape", failed.message);
	}

	@Test
	public function testUnknownInputAtBuild():Void {
		ExtCatalog.forget("stub"); // the parse cannot check it: the build does
		final src = '#x programmable() {
			#h ext stub("f", jump: 3): 0, 0
		}';
		final parsed = try {
			BuilderTestBase.builderFromSource(src);
			true;
		} catch (e:Dynamic) false;
		Assert.isTrue(parsed, "parsed with no description known");
		StubInfo.describe();
		ExtCatalog.forget("stub");
		final err = catchBuild(src);
		Assert.notNull(err);
		Assert.stringContains('no input "jump"', err.message);
	}

	@Test
	public function testNotInstalledFails():Void {
		Extensions.unregister("stub");
		final err = catchBuild('#x programmable() {
			#h ext stub("f"): 0, 0
		}');
		Assert.notNull(err);
		Assert.equals("ext_not_installed", err.code);
		Assert.stringContains("ext stub needs hx-multianim-stub: add the library and call bh.test.ext.StubPoint.install()", err.message);
		final unknown = catchBuild('#x programmable() {
			ext nothingLikeIt(): 0, 0
		}');
		Assert.notNull(unknown);
		Assert.stringContains('ext nothingLikeIt is not installed', unknown.message);
	}

	@Test
	public function testNotInstalledBox():Void {
		Extensions.unregister("stub");
		Extensions.whenMissing = Box;
		both("extFlow", (b, how) -> {
			Assert.isNull(b.ext("hero"), how + ": no element");
			final host = Extensions.hostOf([b.live.getNamedDrawn("hero")]);
			Assert.notNull(host, how);
			Assert.isNull(host.element, how);
			final bounds = host.getSize();
			Assert.floatEquals(40, bounds.width, how + ": the marked box, its size written");
			Assert.floatEquals(12, bounds.height, how);
			Assert.isTrue(host.numChildren > 0, how + ": something drawn");
		});
	}

	// ---- Parse checks, with the description known ----

	@Test
	public function testParseChecks():Void {
		for (c in [
			{src: 'ext stub(jump: 3)', says: 'has no input "jump": its inputs are file, animation'},
			{src: 'ext stub("f", speed: fast)', says: 'input "speed" is a number'},
			{src: 'ext stub("f", mode: wild)', says: 'is one of calm, angry, not "wild"'},
			{src: 'ext stub("f", loop: maybe)', says: 'is yes or no'},
			{src: 'ext stub("f", skins: [a => b])', says: 'is a list of names, not of pairs'},
			{src: 'ext stub("f", attachments: [a, b])', says: 'is a list of pairs'},
			{src: 'ext stub("f", count: [1, 2])', says: 'is one int, not a list'},
			{src: 'ext stub("f", "idle", 1, yes, [], calm, 1, #FFF, [], 9)', says: 'takes 9 inputs'},
			{src: 'ext stub(animation: idle, "f")', says: 'by position after one by name'},
			{src: 'ext stub("f", count: 1, count: 2)', says: 'given twice'},
			{src: 'ext stub("f", file: "g")', says: 'given twice'},
			{src: 'ext stub("f", size: 1, 2, size: 3, 4)', says: 'given twice'},
			{src: 'ext stub("f", attachments: sword)', says: 'is a list of pairs'},
		]) {
			final err = try {
				BuilderTestBase.builderFromSource('#x programmable() {\n' + c.src + '\n}');
				null;
			} catch (e:Dynamic) Std.string(e);
			Assert.notNull(err, c.src + ": refused at parse");
			if (err != null)
				Assert.stringContains(c.says, err, c.src);
		}
	}

	// ---- What a file needs ----

	@Test
	public function testNeeds():Void {
		final parsed = bh.multianim.MacroManimParser.parseFile(sys.io.File.getContent(PATH), PATH, null);
		final needs = bh.multianim.ManimNeeds.ManimNeedsTools.needsOf(parsed);
		Assert.same(["stub"], needs.exts);
		Assert.same(["chars/a.stub", "chars/hero.stub"], needs.extFiles.get("stub"));
	}

	function catchBuild(src:String):Null<BuilderError> {
		return try {
			BuilderTestBase.buildFromSource(src, "x", null, Incremental);
			null;
		} catch (e:BuilderError) e;
	}
}
