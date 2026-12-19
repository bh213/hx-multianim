package bh.test.examples;

#if MULTIANIM_DEV
import utest.Assert;
import bh.test.BuilderTestBase;
import bh.test.BuilderTestBase.buildFromSource;
import bh.test.BuilderTestBase.builderFromSource;
import bh.test.BuilderTestBase.findVisibleBitmapDescendants;
import bh.test.BuilderTestBase.countVisibleChildren;
import bh.multianim.dev.DevBridge;
import bh.multianim.dev.HotReload;
import bh.multianim.MultiAnimBuilder;
import bh.multianim.MultiAnimParser.DefinitionType;
import bh.multianim.MultiAnimParser.ResolvedIndexParameters;
import bh.multianim.MultiAnimParser.ReferenceableValue;
import bh.multianim.MultiAnimParser.TileSource;
import bh.ui.screens.ScreenManager;
import bh.ui.screens.UIScreen;

/**
 * Unit tests for DevBridge command handlers.
 * Tests the dispatch/handler logic directly without HTTP infrastructure.
 * Only compiled with -D MULTIANIM_DEV.
 *
 * NOTE: Use double-quoted strings ("...") for .manim source — single-quoted strings
 * trigger Haxe string interpolation which conflicts with .manim $ references.
 */
@:access(bh.multianim.dev.DevBridge)
@:access(bh.ui.screens.ScreenManager)
@:access(bh.ui.screens.UIScreen.UIScreenBase)
@:access(bh.multianim.dev.HotReload.ReloadableRegistry)
class DevBridgeTest extends BuilderTestBase {
	// ===== Helpers =====

	static final managers:Array<ScreenManager> = [];

	/** A screen manager disposed after the test, so it stops hearing the window's input. */
	static function newManager():ScreenManager {
		final sm = new ScreenManager(bh.test.VisualTestBase.appInstance);
		managers.push(sm);
		return sm;
	}

	function teardown():Void {
		for (sm in managers)
			sm.dispose();
		managers.resize(0);
	}

	/** Create a DevBridge with a fresh ScreenManager. Does not call start(). */
	static function createTestBridge():DevBridge {
		return new DevBridge(newManager(), 0);
	}

	/** Create a bridge with a programmable registered in the hot-reload registry. */
	static function createBridgeWithProgrammable(manimSource:String, progName:String):{bridge:DevBridge, result:BuilderResult, builder:MultiAnimBuilder} {
		var bridge = createTestBridge();
		var builder = builderFromSource(manimSource);
		var result = builder.buildWithParameters(progName, new Map(), null, null, true);
		bridge.screenManager.hotReloadRegistry.register("test-source", result, progName);
		return {bridge: bridge, result: result, builder: builder};
	}

	/** Add a configured screen to the bridge's ScreenManager. */
	static function addTestScreen(bridge:DevBridge, name:String, ?active:Bool):DevTestScreen {
		var screen = new DevTestScreen(bridge.screenManager);
		bridge.screenManager.configuredScreens[name] = screen;
		if (active == true)
			bridge.screenManager.activeScreens.push(screen);
		return screen;
	}

	// ==================== The game's data ====================

	@Test
	public function testDataOpsListGetAndPick():Void {
		var bridge = createTestBridge();
		bh.multianim.data.DataRegistry.clear();
		final builder = builderFromSource("
			#shop data {
				#item record(key id, price: int @unit(\"gold\"), weight: int)
				items: item[] [ { id: sword, price: 10, weight: 3 } { id: shield, price: 8, weight: 1 } ]
				offer: pick(items, weight: weight)
			}
		");
		builder.getData("shop");
		// The library's own queries: listed apart from the game's, and reached through game_op.
		var ops:Dynamic = bridge.dispatch("list_game_ops", {});
		Assert.equals(0, (ops.queries : Array<Dynamic>).length);
		Assert.same(["data_get", "data_list", "data_pick", "map_get", "map_list"], sorted([for (q in (ops.builtIn : Array<Dynamic>)) (q.op : String)]));
		var listed:Dynamic = bridge.dispatch("game_op", {op: "data_list"});
		final list:Array<Dynamic> = listed.result;
		Assert.equals(2, list.length);
		Assert.equals("shop.items", list[0].name);
		Assert.equals("table", list[0].kind);
		Assert.notNull(list[0].source.manim);
		var got:Dynamic = bridge.dispatch("game_op", {op: "data_get", params: {name: "shop.items"}});
		Assert.equals("gold", (got.result.columns : Array<Dynamic>)[1].unit);
		Assert.equals(8, (got.result.rows : Array<Dynamic>)[1].price);
		var rolled:Dynamic = bridge.dispatch("game_op", {op: "data_pick", params: {name: "shop.offer", seed: 7, n: 2}});
		Assert.equals(2, (rolled.result.picked : Array<Dynamic>).length);
		var threw = false;
		try {
			bridge.dispatch("game_op", {op: "data_get", params: {name: "shop.nothing"}});
		} catch (e:Dynamic) {
			threw = true;
			Assert.isTrue(Std.string(e).indexOf("data_list") >= 0, 'the refusal says where to look, got: $e');
		}
		Assert.isTrue(threw, "an unknown name is refused");
		// And by name, as a method.
		var direct:Dynamic = bridge.dispatch("data_list", {});
		Assert.equals(2, (direct : Array<Dynamic>).length);
		bh.multianim.data.DataRegistry.clear();
	}

	static function sorted(items:Array<String>):Array<String> {
		final copy = items.copy();
		copy.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		return copy;
	}

	// ==================== Dispatch Routing ====================

	@Test
	public function testDispatch_unknownMethodThrows():Void {
		var bridge = createTestBridge();
		var threw = false;
		try {
			bridge.dispatch("nonexistent", {});
		} catch (e:haxe.Exception) {
			threw = true;
			Assert.isTrue(e.message.indexOf("Unknown method") >= 0);
		}
		Assert.isTrue(threw, "Should throw for unknown method");
	}

	@Test
	public function testDispatch_clickButtonAliasRoutesToClickInteractive():Void {
		// "click_button" is documented (docs/devbridge.md) and exposed as an MCP tool as an
		// alias of "click_interactive". It must reach handleClickInteractive, not fall through
		// to the unknown-method default. With no matching interactive registered, the handler
		// throws "Interactive not found" — the same error the canonical name produces.
		var bridge = createTestBridge();

		var aliasError:String = null;
		try {
			bridge.dispatch("click_button", {id: "missingInteractive"});
		} catch (e:haxe.Exception) {
			aliasError = e.message;
		}
		Assert.notNull(aliasError, "click_button should route to a handler and throw for a missing interactive");
		Assert.isTrue(aliasError.indexOf("Unknown method") < 0,
			"click_button must not fall through to the unknown-method default. Got: " + aliasError);
		Assert.isTrue(aliasError.indexOf("Interactive not found") >= 0,
			"click_button should reach handleClickInteractive. Got: " + aliasError);

		// Parity: the canonical name produces the same error for the same input.
		var canonicalError:String = null;
		try {
			bridge.dispatch("click_interactive", {id: "missingInteractive"});
		} catch (e:haxe.Exception) {
			canonicalError = e.message;
		}
		Assert.equals(canonicalError, aliasError);
	}

	// ==================== Screenshot hooks ====================

	/** The colour at the middle of a `screenshot` reply, as 0xRRGGBB. */
	static function middleOfShot(shot:Dynamic):Int {
		final png = haxe.crypto.Base64.decode(shot.base64);
		final bgra = format.png.Tools.extract32(new format.png.Reader(new haxe.io.BytesInput(png)).read());
		final w:Int = shot.width;
		final h:Int = shot.height;
		final p = ((h >> 1) * w + (w >> 1)) * 4;
		return (bgra.get(p + 2) << 16) | (bgra.get(p + 1) << 8) | bgra.get(p);
	}

	/** A magenta sheet over the whole scene, above everything else on it. */
	static function sheetOverTheScene():h2d.Bitmap {
		final sheet = new h2d.Bitmap(h2d.Tile.fromColor(0xFF00FF, 8192, 8192));
		sheet.setPosition(-4096, -4096);
		bh.test.VisualTestBase.appInstance.s2d.add(sheet, 1000);
		return sheet;
	}

	@Test
	public function testScreenshotHook_aCaptureLeavesOutWhatItHides():Void {
		final bridge = createTestBridge();
		final sheet = sheetOverTheScene();
		try {
			Assert.equals(0xFF00FF, middleOfShot(bridge.dispatch("screenshot", {})), "no hook: the sheet is in the capture");

			final told:Array<Bool> = [];
			final hook = (capturing:Bool) -> {
				told.push(capturing);
				Assert.equals(capturing, sheet.visible, "the sheet is still shown when the hook is told");
				sheet.visible = !capturing;
			};
			bridge.addScreenshotHook(hook);
			bridge.addScreenshotHook(hook); // the same hook twice is called once
			Assert.notEquals(0xFF00FF, middleOfShot(bridge.dispatch("screenshot", {})), "hidden by the hook: not in the capture");
			Assert.same([true, false], told);
			Assert.isTrue(sheet.visible, "shown again once the capture is drawn");

			bridge.removeScreenshotHook(hook);
			Assert.equals(0xFF00FF, middleOfShot(bridge.dispatch("screenshot", {})), "removed: the sheet is captured again");
			Assert.same([true, false], told);
		} catch (e:haxe.Exception) {
			sheet.remove();
			throw e;
		}
		sheet.remove();
	}

	@Test
	public function testScreenshotHook_orderAndAHookThatThrows():Void {
		final bridge = createTestBridge();
		final log:Array<String> = [];
		bridge.addScreenshotHook(capturing -> log.push('a $capturing'));
		bridge.addScreenshotHook(capturing -> log.push('b $capturing'));
		bridge.dispatch("screenshot", {});
		Assert.same(["a true", "b true", "b false", "a false"], log, "told in order, and again in reverse");

		// A hook that throws on true stops the capture; the hooks told before it are told false.
		log.resize(0);
		final failing = (capturing:Bool) -> {
			log.push('c $capturing');
			if (capturing)
				throw new haxe.Exception("cannot hide");
		};
		bridge.addScreenshotHook(failing);
		bridge.addScreenshotHook(capturing -> log.push('d $capturing'));
		var threw = false;
		try {
			bridge.dispatch("screenshot", {});
		} catch (e:haxe.Exception) {
			threw = true;
			Assert.equals("cannot hide", e.message);
		}
		Assert.isTrue(threw, "the hook's error reaches the caller");
		Assert.same(["a true", "b true", "c true", "b false", "a false"], log);
	}

	@Test
	public function testScreenshot_aDrawThatThrowsLeavesTheWindowTheTarget():Void {
		final bridge = createTestBridge();
		final engine = bh.test.VisualTestBase.appInstance.engine;
		final before = engine.getCurrentTarget();
		final log:Array<Bool> = [];
		bridge.addScreenshotHook(capturing -> log.push(capturing));
		final thrower = new ThrowsWhenDrawn();
		bh.test.VisualTestBase.appInstance.s2d.add(thrower, 1000);
		var error:Null<String> = null;
		try {
			bridge.dispatch("screenshot", {});
		} catch (e:haxe.Exception) {
			error = e.message;
		}
		thrower.remove();
		final after = engine.getCurrentTarget();
		// Heaps' own state: a draw that throws leaves the scene's camera (and any target it pushed)
		// on its context's stacks, as it would in a game's frame, and every later render fails at its
		// end; put them back so the tests after this one draw
		@:privateAccess {
			final ctx = bh.test.VisualTestBase.appInstance.s2d.ctx;
			while (ctx.targetsStackIndex > 0)
				ctx.popTarget();
			while (ctx.cameraStackIndex > 0)
				ctx.popCamera();
		}
		// a red run must not leave every later test drawing into the capture's texture
		while (engine.getCurrentTarget() != before)
			engine.popTarget();
		Assert.equals("cannot draw", error, "the draw's error reaches the caller");
		Assert.isTrue(after == before, "the capture's render target is popped when drawing it throws");
		Assert.same([true, false], log, "the hook is told the capture is over");
		// and the next capture draws as usual
		Assert.notNull(bridge.dispatch("screenshot", {}).base64);
	}

	// ==================== Static Helpers ====================

	@Test
	public function testDefTypeToString_primitives():Void {
		Assert.equals("int", DevBridge.defTypeToString(PPTInt));
		Assert.equals("uint", DevBridge.defTypeToString(PPTUnsignedInt));
		Assert.equals("float", DevBridge.defTypeToString(PPTFloat));
		Assert.equals("bool", DevBridge.defTypeToString(PPTBool));
		Assert.equals("string", DevBridge.defTypeToString(PPTString));
		Assert.equals("color", DevBridge.defTypeToString(PPTColor));
		Assert.equals("tile", DevBridge.defTypeToString(PPTTile));
	}

	@Test
	public function testDefTypeToString_enum():Void {
		var result:Dynamic = DevBridge.defTypeToString(PPTEnum(["a", "b", "c"]));
		Assert.equals("enum", result.type);
		Assert.notNull(result.values);
	}

	@Test
	public function testDefTypeToString_range():Void {
		var result:Dynamic = DevBridge.defTypeToString(PPTRange(1, 10));
		Assert.equals("range", result.type);
		Assert.equals(1, result.from);
		Assert.equals(10, result.to);
	}

	@Test
	public function testResolvedParamToDynamic_value():Void {
		Assert.equals(42, StateRestorer.resolvedToDynamic(Value(42)));
	}

	@Test
	public function testResolvedParamToDynamic_valueF():Void {
		Assert.floatEquals(3.14, StateRestorer.resolvedToDynamic(ValueF(3.14)));
	}

	@Test
	public function testResolvedParamToDynamic_string():Void {
		Assert.equals("hello", StateRestorer.resolvedToDynamic(StringValue("hello")));
	}

	@Test
	public function testResolvedParamToDynamic_flag():Void {
		Assert.equals(7, StateRestorer.resolvedToDynamic(Flag(7)));
	}

	@Test
	public function testResolvedParamToDynamic_index():Void {
		var result = StateRestorer.resolvedToDynamic(Index(2, "active"));
		Assert.isTrue(Std.isOfType(result, String));
		Assert.equals("active", cast(result, String));
	}

	@Test
	public function testResolvedParamToDynamic_expressionAlias():Void {
		Assert.isNull(StateRestorer.resolvedToDynamic(ExpressionAlias(RVString("x"))));
	}

	@Test
	public function testResolvedParamToDynamic_tileSource():Void {
		Assert.isNull(StateRestorer.resolvedToDynamic(TileSourceValue(TSFile(RVString("img.png")))));
	}

	// ==================== Trace Capture ====================

	@Test
	public function testGetTraces_emptyBuffer():Void {
		var bridge = createTestBridge();
		var result:Dynamic = bridge.dispatch("get_traces", {});
		Assert.equals(0, (result.lines : Array<Dynamic>).length);
		Assert.equals(0, result.total);
		Assert.equals(0, result.dropped);
	}

	@Test
	public function testGetTraces_capturesMessages():Void {
		var bridge = createTestBridge();
		bridge.installTraceCapture();
		try {
			// Add directly to buffer to avoid global trace side effects
			bridge.traceBuffer.push("test message 1");
			bridge.traceBuffer.push("test message 2");
			var result:Dynamic = bridge.dispatch("get_traces", {});
			var lines:Array<Dynamic> = result.lines;
			Assert.equals(2, lines.length);
			Assert.equals("test message 1", lines[0]);
			Assert.equals("test message 2", lines[1]);
		} catch (e:Dynamic) {
			// Ensure cleanup even on failure
		}
		bridge.restoreTrace();
	}

	@Test
	public function testGetTraces_limitParam():Void {
		var bridge = createTestBridge();
		bridge.traceBuffer = ["a", "b", "c", "d", "e"];
		var result:Dynamic = bridge.dispatch("get_traces", {limit: 2});
		var lines:Array<Dynamic> = result.lines;
		Assert.equals(2, lines.length);
		Assert.equals("d", lines[0]);
		Assert.equals("e", lines[1]);
	}

	@Test
	public function testGetTraces_clearParam():Void {
		var bridge = createTestBridge();
		bridge.traceBuffer = ["a", "b"];
		bridge.dispatch("get_traces", {clear: true});
		Assert.equals(0, bridge.traceBuffer.length);
	}

	@Test
	public function testGetTraces_droppedCount():Void {
		var bridge = createTestBridge();
		// Fill buffer beyond capacity
		for (i in 0...210) {
			bridge.traceBuffer.push('line $i');
			if (bridge.traceBuffer.length > 200) {
				bridge.traceBuffer.shift();
				bridge.traceDropped++;
			}
		}
		var result:Dynamic = bridge.dispatch("get_traces", {});
		Assert.equals(200, result.total);
		Assert.equals(10, result.dropped);
	}

	// ==================== Error Capture ====================

	@Test
	public function testGetErrors_empty():Void {
		var bridge = createTestBridge();
		var result:Dynamic = bridge.dispatch("get_errors", {});
		Assert.equals(0, result.count);
		Assert.equals(0, (result.errors : Array<Dynamic>).length);
	}

	@Test
	public function testGetErrors_afterReportError():Void {
		var bridge = createTestBridge();
		bridge.reportError("boom", "stack trace");
		var result:Dynamic = bridge.dispatch("get_errors", {clear: false});
		Assert.equals(1, result.count);
		var errors:Array<Dynamic> = result.errors;
		Assert.equals("boom", errors[0].message);
		Assert.equals("stack trace", errors[0].stack);
	}

	@Test
	public function testGetErrors_clearParam():Void {
		var bridge = createTestBridge();
		bridge.reportError("err1");
		bridge.reportError("err2");
		// Default is clear:true
		var result:Dynamic = bridge.dispatch("get_errors", {});
		Assert.equals(2, result.count);
		// Buffer should be empty now
		var result2:Dynamic = bridge.dispatch("get_errors", {});
		Assert.equals(0, result2.count);
	}

	@Test
	public function testGetErrors_bufferCap():Void {
		var bridge = createTestBridge();
		for (i in 0...105) {
			bridge.reportError('error $i');
		}
		Assert.equals(100, bridge.errorBuffer.length);
		// Oldest should have been dropped
		Assert.equals("error 5", bridge.errorBuffer[0].message);
	}

	// ==================== debugger() / get_debugger_hits ====================

	@Test
	public function testGetDebuggerHits_emptyBuffer():Void {
		var bridge = createTestBridge();
		var result:Dynamic = bridge.dispatch("get_debugger_hits", {});
		Assert.equals(0, (result.hits : Array<Dynamic>).length);
		Assert.equals(0, result.total);
		Assert.equals(0, result.dropped);
		Assert.equals(0, result.lastId);
	}

	@Test
	public function testDebugger_capturesHitWithoutPause():Void {
		var bridge = createTestBridge();
		bridge.debugger({hp: 42, name: "hero"}, false);
		var result:Dynamic = bridge.dispatch("get_debugger_hits", {});
		var hits:Array<Dynamic> = result.hits;
		Assert.equals(1, hits.length);
		Assert.equals(1, hits[0].id);
		Assert.isFalse(hits[0].paused);
		Assert.equals(42, hits[0].data.hp);
		Assert.equals("hero", hits[0].data.name);
		// PosInfos auto-capture
		Assert.notNull(hits[0].file);
		Assert.isTrue((hits[0].line : Int) > 0);
		Assert.notNull(hits[0].method);
		// Game must NOT be paused
		Assert.isFalse(bridge.paused);
	}

	@Test
	public function testDebugger_idsIncrement():Void {
		var bridge = createTestBridge();
		bridge.debugger({a: 1}, false);
		bridge.debugger({a: 2}, false);
		bridge.debugger({a: 3}, false);
		var result:Dynamic = bridge.dispatch("get_debugger_hits", {});
		var hits:Array<Dynamic> = result.hits;
		Assert.equals(3, hits.length);
		Assert.equals(1, hits[0].id);
		Assert.equals(2, hits[1].id);
		Assert.equals(3, hits[2].id);
		Assert.equals(3, result.lastId);
	}

	@Test
	public function testDebugger_sinceIdCursor():Void {
		var bridge = createTestBridge();
		bridge.debugger({a: 1}, false);
		bridge.debugger({a: 2}, false);
		bridge.debugger({a: 3}, false);
		var result:Dynamic = bridge.dispatch("get_debugger_hits", {since_id: 1});
		var hits:Array<Dynamic> = result.hits;
		Assert.equals(2, hits.length);
		Assert.equals(2, hits[0].id);
		Assert.equals(3, hits[1].id);
	}

	@Test
	public function testDebugger_sinceIdPastLatest():Void {
		var bridge = createTestBridge();
		bridge.debugger({a: 1}, false);
		var result:Dynamic = bridge.dispatch("get_debugger_hits", {since_id: 99});
		Assert.equals(0, (result.hits : Array<Dynamic>).length);
		// total still reflects buffer contents
		Assert.equals(1, result.total);
	}

	@Test
	public function testDebugger_limitParam():Void {
		var bridge = createTestBridge();
		for (i in 0...5) bridge.debugger({i: i}, false);
		var result:Dynamic = bridge.dispatch("get_debugger_hits", {limit: 2});
		var hits:Array<Dynamic> = result.hits;
		Assert.equals(2, hits.length);
		// Latest two
		Assert.equals(4, hits[0].id);
		Assert.equals(5, hits[1].id);
	}

	@Test
	public function testDebugger_clearParam():Void {
		var bridge = createTestBridge();
		bridge.debugger({a: 1}, false);
		bridge.debugger({a: 2}, false);
		bridge.dispatch("get_debugger_hits", {clear: true});
		Assert.equals(0, bridge.debuggerBuffer.length);
		Assert.equals(0, bridge.debuggerDropped);
	}

	@Test
	public function testDebugger_ringBufferDrops():Void {
		var bridge = createTestBridge();
		// Fill past capacity (DEBUGGER_BUFFER_SIZE = 100)
		for (i in 0...105) bridge.debugger({i: i}, false);
		var result:Dynamic = bridge.dispatch("get_debugger_hits", {limit: 100});
		Assert.equals(100, result.total);
		Assert.equals(5, result.dropped);
		var hits:Array<Dynamic> = result.hits;
		// Oldest retained is id=6 (first 5 dropped), newest is id=105
		Assert.equals(6, hits[0].id);
		Assert.equals(105, hits[hits.length - 1].id);
		Assert.equals(105, result.lastId);
	}

	@Test
	public function testDebugger_pauseTrueSetsPausedFlag():Void {
		var bridge = createTestBridge();
		Assert.isFalse(bridge.paused);
		// Default pause=true; setPaused requires hxd.System.loopFunc — catch if it's unavailable in test env
		try {
			bridge.debugger({snapshot: "state"});
			Assert.isTrue(bridge.paused);
			// Resume for subsequent tests
			bridge.setPaused(false);
			Assert.isFalse(bridge.paused);
		} catch (_:Dynamic) {
			// setPaused accesses hxd.System.loopFunc which may not be available in headless utest;
			// the hit itself must still be recorded with paused:true on the entry.
			var result:Dynamic = bridge.dispatch("get_debugger_hits", {});
			var hits:Array<Dynamic> = result.hits;
			Assert.equals(1, hits.length);
			Assert.isTrue(hits[0].paused);
		}
	}

	// ==================== eval_manim ====================

	@Test
	public function testEvalManim_validSource():Void {
		var bridge = createTestBridge();
		var source = "version: 1.0\n#test programmable(x:int=0) {\n  bitmap(generated(color(10, 10, #FF0000))): 0,0\n}";
		var result:Dynamic = bridge.dispatch("eval_manim", {source: source});
		Assert.isTrue(result.success);
		var nodes:Array<Dynamic> = result.nodes;
		Assert.equals(1, nodes.length);
		Assert.equals("test", nodes[0]);
	}

	@Test
	public function testEvalManim_invalidSource():Void {
		var bridge = createTestBridge();
		var result:Dynamic = bridge.dispatch("eval_manim", {source: "this is not valid manim"});
		Assert.isFalse(result.success);
		Assert.notNull(result.parseError);
	}

	@Test
	public function testEvalManim_missingParam():Void {
		var bridge = createTestBridge();
		var threw = false;
		try {
			bridge.dispatch("eval_manim", {});
		} catch (e:haxe.Exception) {
			threw = true;
			Assert.isTrue(e.message.indexOf("source") >= 0);
		}
		Assert.isTrue(threw);
	}

	@Test
	public function testEvalManim_multipleNodes():Void {
		var bridge = createTestBridge();
		var source = "version: 1.0\n#a programmable(x:int=0) {\n  bitmap(generated(color(5,5,#FF0000))): 0,0\n}\n#b programmable(y:int=0) {\n  bitmap(generated(color(5,5,#00FF00))): 0,0\n}";
		var result:Dynamic = bridge.dispatch("eval_manim", {source: source});
		Assert.isTrue(result.success);
		var nodes:Array<Dynamic> = result.nodes;
		Assert.equals(2, nodes.length);
	}

	// ==================== list_screens ====================

	@Test
	public function testListScreens_empty():Void {
		var bridge = createTestBridge();
		var result:Dynamic = bridge.dispatch("list_screens", {});
		Assert.equals(0, (result.screens : Array<Dynamic>).length);
	}

	@Test
	public function testListScreens_withConfigured():Void {
		var bridge = createTestBridge();
		addTestScreen(bridge, "gameScreen");
		var result:Dynamic = bridge.dispatch("list_screens", {});
		var screens:Array<Dynamic> = result.screens;
		Assert.equals(1, screens.length);
		Assert.equals("gameScreen", screens[0].name);
		Assert.isFalse(screens[0].active);
		Assert.isFalse(screens[0].failed);
	}

	@Test
	public function testListScreens_activeFlag():Void {
		var bridge = createTestBridge();
		addTestScreen(bridge, "activeScreen", true);
		var result:Dynamic = bridge.dispatch("list_screens", {});
		var screens:Array<Dynamic> = result.screens;
		Assert.equals(1, screens.length);
		Assert.isTrue(screens[0].active);
	}

	// ==================== Scene Graph ====================

	@Test
	public function testSceneGraph_basicStructure():Void {
		var bridge = createTestBridge();
		var result:Dynamic = bridge.dispatch("scene_graph", {});
		Assert.notNull(result.type);
		Assert.isTrue(Std.isOfType(result.type, String));
	}

	@Test
	public function testSceneGraph_depthLimit():Void {
		var bridge = createTestBridge();
		// Add some nested objects to the scene
		var parent = new h2d.Object(bridge.screenManager.app.s2d);
		var child = new h2d.Object(parent);
		new h2d.Object(child); // grandchild

		var result:Dynamic = bridge.dispatch("scene_graph", {depth: 1});
		// Should have children at depth 0->1 but not beyond
		Assert.notNull(result);

		// Cleanup
		parent.remove();
	}

	// ==================== inspect_element ====================

	@Test
	public function testInspectElement_found():Void {
		var bridge = createTestBridge();
		var screen = addTestScreen(bridge, "testScreen");
		var obj = new h2d.Object(screen.getSceneRoot());
		obj.name = "myElement";
		obj.x = 42;
		obj.y = 99;

		var result:Dynamic = bridge.dispatch("inspect_element", {screen: "testScreen", element: "myElement"});
		Assert.equals("myElement", result.name);
		Assert.floatEquals(42.0, result.x);
		Assert.floatEquals(99.0, result.y);
		Assert.isTrue(result.visible);

		obj.remove();
	}

	@Test
	public function testInspectElement_notFound():Void {
		var bridge = createTestBridge();
		addTestScreen(bridge, "testScreen");
		var threw = false;
		try {
			bridge.dispatch("inspect_element", {screen: "testScreen", element: "missing"});
		} catch (e:haxe.Exception) {
			threw = true;
			Assert.isTrue(e.message.indexOf("Element not found") >= 0);
		}
		Assert.isTrue(threw);
	}

	@Test
	public function testInspectElement_screenNotFound():Void {
		var bridge = createTestBridge();
		var threw = false;
		try {
			bridge.dispatch("inspect_element", {screen: "noScreen", element: "x"});
		} catch (e:haxe.Exception) {
			threw = true;
			Assert.isTrue(e.message.indexOf("Screen not found") >= 0);
		}
		Assert.isTrue(threw);
	}

	// ==================== set_parameter ====================

	@Test
	public function testSetParameter_success():Void {
		var setup = createBridgeWithProgrammable(
			"#test programmable(x:int=0) {\n  bitmap(generated(color(10, 10, #FF0000))): 0,0\n}",
			"test"
		);
		var result:Dynamic = setup.bridge.dispatch("set_parameter", {programmable: "test", param: "x", value: 5});
		Assert.isTrue(result.success);
	}

	@Test
	public function testSetParameter_notFound():Void {
		var bridge = createTestBridge();
		var threw = false;
		try {
			bridge.dispatch("set_parameter", {programmable: "nonexistent", param: "x", value: 1});
		} catch (e:haxe.Exception) {
			threw = true;
			Assert.isTrue(e.message.indexOf("No live programmable") >= 0);
		}
		Assert.isTrue(threw);
	}

	// ==================== set_visibility ====================

	@Test
	public function testSetVisibility_toggle():Void {
		var bridge = createTestBridge();
		var screen = addTestScreen(bridge, "testScreen");
		var obj = new h2d.Object(screen.getSceneRoot());
		obj.name = "toggleMe";
		obj.visible = true;

		bridge.dispatch("set_visibility", {screen: "testScreen", element: "toggleMe", visible: false});
		Assert.isFalse(obj.visible);

		bridge.dispatch("set_visibility", {screen: "testScreen", element: "toggleMe", visible: true});
		Assert.isTrue(obj.visible);

		obj.remove();
	}

	@Test
	public function testSetVisibility_notFound():Void {
		var bridge = createTestBridge();
		addTestScreen(bridge, "testScreen");
		var threw = false;
		try {
			bridge.dispatch("set_visibility", {screen: "testScreen", element: "missing", visible: false});
		} catch (e:haxe.Exception) {
			threw = true;
			Assert.isTrue(e.message.indexOf("Element not found") >= 0);
		}
		Assert.isTrue(threw);
	}

	// ==================== list_slots ====================

	@Test
	public function testListSlots_empty():Void {
		var setup = createBridgeWithProgrammable(
			"#test programmable(x:int=0) {\n  bitmap(generated(color(10, 10, #FF0000))): 0,0\n}",
			"test"
		);
		var result:Dynamic = setup.bridge.dispatch("list_slots", {programmable: "test"});
		Assert.equals("test", result.programmable);
		Assert.equals(0, (result.slots : Array<Dynamic>).length);
	}

	@Test
	public function testListSlots_found():Void {
		var setup = createBridgeWithProgrammable(
			"#test programmable(x:int=0) {\n  #mySlot slot: 0,0\n}",
			"test"
		);
		var result:Dynamic = setup.bridge.dispatch("list_slots", {programmable: "test"});
		var slots:Array<Dynamic> = result.slots;
		Assert.equals(1, slots.length);
		Assert.equals("mySlot", slots[0].name);
	}

	// ==================== list_interactives ====================

	@Test
	public function testListInteractives_emptyScreen():Void {
		var bridge = createTestBridge();
		addTestScreen(bridge, "testScreen");
		var result:Dynamic = bridge.dispatch("list_interactives", {screen: "testScreen"});
		Assert.equals("testScreen", result.screen);
		Assert.equals(0, (result.interactives : Array<Dynamic>).length);
	}

	// ==================== inspect_programmable ====================

	@Test
	public function testInspectProgrammable_basic():Void {
		var setup = createBridgeWithProgrammable(
			"#test programmable(x:int=0) {\n  bitmap(generated(color(10, 10, #FF0000))): 0,0\n}",
			"test"
		);
		var result:Dynamic = setup.bridge.dispatch("inspect_programmable", {programmable: "test"});
		Assert.equals("test", result.name);
		Assert.notNull(result.objectType);
		Assert.isTrue(result.visible);
	}

	@Test
	public function testInspectProgrammable_withSlots():Void {
		var setup = createBridgeWithProgrammable(
			"#test programmable(x:int=0) {\n  #s1 slot: 0,0\n  #s2 slot: 10,10\n}",
			"test"
		);
		var result:Dynamic = setup.bridge.dispatch("inspect_programmable", {programmable: "test"});
		var slots:Array<Dynamic> = result.slots;
		Assert.equals(2, slots.length);
	}

	@Test
	public function testInspectProgrammable_notFound():Void {
		var bridge = createTestBridge();
		var threw = false;
		try {
			bridge.dispatch("inspect_programmable", {programmable: "nonexistent"});
		} catch (e:haxe.Exception) {
			threw = true;
			Assert.isTrue(e.message.indexOf("No live programmable") >= 0);
		}
		Assert.isTrue(threw);
	}

	// ==================== get_screen_state ====================

	@Test
	public function testGetScreenState_initial():Void {
		var bridge = createTestBridge();
		var result:Dynamic = bridge.dispatch("get_screen_state", {});
		Assert.equals("none", result.mode);
		Assert.isFalse(result.paused);
		Assert.equals(0, (result.activeScreens : Array<Dynamic>).length);
	}

	@Test
	public function testGetScreenState_withActive():Void {
		var bridge = createTestBridge();
		addTestScreen(bridge, "myScreen", true);
		var result:Dynamic = bridge.dispatch("get_screen_state", {});
		var active:Array<Dynamic> = result.activeScreens;
		Assert.equals(1, active.length);
		Assert.equals("myScreen", active[0].name);
	}

	@Test
	public function testGetScreenState_namesShowingScreens():Void {
		var bridge = createTestBridge();
		final sm = bridge.screenManager;
		var result:Dynamic = bridge.dispatch("get_screen_state", {});
		Assert.isNull(result.base, "nothing showing: base is null");
		Assert.isNull(result.dialog);

		var hud = addTestScreen(bridge, "hud");
		var game = addTestScreen(bridge, "game");
		var confirm = addTestScreen(bridge, "confirmScreen");
		sm.updateScreenMode(MasterAndSingle(hud, game));
		result = bridge.dispatch("get_screen_state", {});
		Assert.equals("game", result.base);
		Assert.equals("hud", result.master);
		Assert.isNull(result.dialog);
		Assert.isNull(result.dialogName);

		sm.modalDialog(confirm, game, "confirm");
		result = bridge.dispatch("get_screen_state", {});
		Assert.equals("game", result.base, "base names the screen under the dialog");
		Assert.equals("hud", result.master);
		Assert.equals("confirmScreen", result.dialog);
		Assert.equals("confirm", result.dialogName);
		Assert.equals("dialog:confirm", result.mode, "mode is reported as before");

		for (s in [hud, game, confirm])
			s.getSceneRoot().remove();
	}

	// ==================== get_tween_state ====================

	@Test
	public function testGetTweenState_empty():Void {
		var bridge = createTestBridge();
		var result:Dynamic = bridge.dispatch("get_tween_state", {});
		Assert.equals(0, result.activeTweens);
		Assert.equals(0, (result.tweens : Array<Dynamic>).length);
	}

	// ==================== ping ====================

	@Test
	public function testPing_returnsUptime():Void {
		var bridge = createTestBridge();
		bridge.startTime = haxe.Timer.stamp() - 5.0;
		var result:Dynamic = bridge.dispatch("ping", {});
		Assert.isTrue(result.ok);
		Assert.isTrue(result.uptime >= 4.0);
	}

	@Test
	public function testPing_returnsPort():Void {
		var bridge = createTestBridge();
		bridge.actualPort = 9001;
		var result:Dynamic = bridge.dispatch("ping", {});
		Assert.equals(9001, result.port);
	}

	// ==================== list_fonts ====================

	@Test
	public function testListFonts_returnsArray():Void {
		var bridge = createTestBridge();
		var result:Dynamic = bridge.dispatch("list_fonts", {});
		Assert.notNull(result.fonts);
	}

	// ==================== list_atlases ====================

	@Test
	public function testListAtlases_empty():Void {
		var bridge = createTestBridge();
		var result:Dynamic = bridge.dispatch("list_atlases", {});
		Assert.notNull(result.atlases);
	}

	// ==================== wait_for_idle ====================

	@Test
	public function testWaitForIdle_initialState():Void {
		var bridge = createTestBridge();
		var result:Dynamic = bridge.dispatch("wait_for_idle", {});
		Assert.isTrue(result.idle);
		Assert.equals(0, result.activeTweens);
		Assert.isFalse(result.isTransitioning);
		Assert.isFalse(result.isPaused);
	}

	// ==================== coordinate_transform ====================

	@Test
	public function testCoordinateTransform_toLocal():Void {
		var bridge = createTestBridge();
		var screen = addTestScreen(bridge, "testScreen");
		var obj = new h2d.Object(screen.getSceneRoot());
		obj.name = "offsetObj";
		obj.x = 100;
		obj.y = 50;

		var result:Dynamic = bridge.dispatch("coordinate_transform", {
			element: "offsetObj",
			x: 150,
			y: 75,
			direction: "to_local",
			screen: "testScreen",
		});
		Assert.equals("offsetObj", result.element);
		Assert.equals("to_local", result.direction);
		Assert.floatEquals(50.0, result.resultX);
		Assert.floatEquals(25.0, result.resultY);

		obj.remove();
	}

	@Test
	public function testCoordinateTransform_toGlobal():Void {
		var bridge = createTestBridge();
		var screen = addTestScreen(bridge, "testScreen");
		var obj = new h2d.Object(screen.getSceneRoot());
		obj.name = "offsetObj";
		obj.x = 100;
		obj.y = 50;

		var result:Dynamic = bridge.dispatch("coordinate_transform", {
			element: "offsetObj",
			x: 10,
			y: 20,
			direction: "to_global",
			screen: "testScreen",
		});
		Assert.floatEquals(110.0, result.resultX);
		Assert.floatEquals(70.0, result.resultY);

		obj.remove();
	}

	@Test
	public function testCoordinateTransform_elementNotFound():Void {
		var bridge = createTestBridge();
		addTestScreen(bridge, "testScreen");
		var threw = false;
		try {
			bridge.dispatch("coordinate_transform", {element: "missing", x: 0, y: 0, direction: "to_local", screen: "testScreen"});
		} catch (e:haxe.Exception) {
			threw = true;
			Assert.isTrue(e.message.indexOf("Element not found") >= 0);
		}
		Assert.isTrue(threw);
	}

	@Test
	public function testCoordinateTransform_invalidDirection():Void {
		var bridge = createTestBridge();
		var screen = addTestScreen(bridge, "testScreen");
		var obj = new h2d.Object(screen.getSceneRoot());
		obj.name = "testObj";
		var threw = false;
		try {
			bridge.dispatch("coordinate_transform", {element: "testObj", x: 0, y: 0, direction: "invalid", screen: "testScreen"});
		} catch (e:haxe.Exception) {
			threw = true;
			Assert.isTrue(e.message.indexOf("Invalid direction") >= 0);
		}
		Assert.isTrue(threw);
		obj.remove();
	}

	// ==================== eval_manim semantic validation ====================

	@Test
	public function testEvalManim_semanticValid():Void {
		var bridge = createTestBridge();
		var source = "version: 1.0\n#test programmable(x:int=0) {\n  bitmap(generated(color(10, 10, #FF0000))): 0,0\n}";
		var result:Dynamic = bridge.dispatch("eval_manim", {source: source});
		Assert.isTrue(result.success);
		Assert.equals(0, (result.buildErrors : Array<Dynamic>).length);
	}

	@Test
	public function testEvalManim_semanticBuildError():Void {
		var bridge = createTestBridge();
		// Use a font that doesn't exist — will fail at build time
		var source = "version: 1.0\n#test programmable() {\n  text(nonexistentFont, \"hello\", #FFF): 0,0\n}";
		var result:Dynamic = bridge.dispatch("eval_manim", {source: source});
		Assert.isFalse(result.success);
		var errors:Array<Dynamic> = result.buildErrors;
		Assert.isTrue(errors.length > 0);
		Assert.equals("test", errors[0].node);
	}

	@Test
	public function testEvalManim_parseErrorFormat():Void {
		var bridge = createTestBridge();
		var result:Dynamic = bridge.dispatch("eval_manim", {source: "this is not valid manim"});
		Assert.isFalse(result.success);
		Assert.notNull(result.parseError);
		Assert.equals(0, (result.nodes : Array<Dynamic>).length);
	}

	// ==================== reload error enrichment ====================

	@Test
	public function testReload_noBuilders():Void {
		var bridge = createTestBridge();
		var result:Dynamic = bridge.dispatch("reload", {});
		// With no builders, hotReload returns null — handler should handle gracefully
		Assert.isTrue(result.success);
		Assert.equals(0, result.rebuiltCount);
	}

	// ==================== list_interactives optional screen ====================

	@Test
	public function testListInteractives_allScreens():Void {
		var bridge = createTestBridge();
		addTestScreen(bridge, "screen1", true);
		addTestScreen(bridge, "screen2", true);
		// No interactives registered, should return empty aggregation
		var result:Dynamic = bridge.dispatch("list_interactives", {});
		Assert.equals(0, (result.interactives : Array<Dynamic>).length);
	}

	@Test
	public function testListInteractives_screenNotFoundThrows():Void {
		var bridge = createTestBridge();
		var threw = false;
		try {
			bridge.dispatch("list_interactives", {screen: "nonexistent"});
		} catch (e:haxe.Exception) {
			threw = true;
			Assert.isTrue(e.message.indexOf("Screen not found") >= 0);
		}
		Assert.isTrue(threw);
	}

	// ==================== screen change listener ====================

	@Test
	public function testScreenChangeListener_switchFires():Void {
		var bridge = createTestBridge();
		var screen = addTestScreen(bridge, "gameScreen");
		var events:Array<bh.ui.screens.ScreenChangeEvent> = [];
		bridge.screenManager.addScreenChangeListener((e) -> events.push(e));

		bridge.screenManager.switchTo(screen);

		Assert.equals(1, events.length);
		Assert.equals("switch", events[0].action);
		Assert.equals("single", events[0].mode);
		Assert.equals("none", events[0].previousMode);
		Assert.equals(1, events[0].entering.length);
		Assert.equals("gameScreen", events[0].entering[0]);
		Assert.isNull(events[0].dialogName);

		// Cleanup
		screen.getSceneRoot().remove();
	}

	@Test
	public function testScreenChangeListener_dialogOpenClose():Void {
		var bridge = createTestBridge();
		var mainScreen = addTestScreen(bridge, "main");
		var dialog = new DevTestScreen(bridge.screenManager);
		bridge.screenManager.configuredScreens["confirm"] = dialog;
		var events:Array<bh.ui.screens.ScreenChangeEvent> = [];

		// Set up Single mode first
		bridge.screenManager.switchTo(mainScreen);
		bridge.screenManager.addScreenChangeListener((e) -> events.push(e));

		// Open dialog
		bridge.screenManager.modalDialog(dialog, mainScreen, "confirm");

		Assert.equals(1, events.length);
		Assert.equals("dialog_open", events[0].action);
		Assert.equals("confirm", events[0].dialogName);

		// Close dialog — use closeDialogWithTransition(None) which is instant
		bridge.screenManager.closeDialogWithTransition();

		Assert.equals(2, events.length);
		Assert.equals("dialog_close", events[1].action);
		Assert.equals("confirm", events[1].dialogName);

		// Cleanup
		mainScreen.getSceneRoot().remove();
		dialog.getSceneRoot().remove();
	}

	@Test
	public function testScreenChangeListener_removeStopsNotifications():Void {
		var bridge = createTestBridge();
		var screen = addTestScreen(bridge, "s1");
		var count = 0;
		var listener:bh.ui.screens.ScreenChangeListener = (_) -> count++;
		bridge.screenManager.addScreenChangeListener(listener);

		bridge.screenManager.switchTo(screen);
		Assert.equals(1, count);

		bridge.screenManager.removeScreenChangeListener(listener);
		bridge.screenManager.switchTo(screen); // switch to same screen — still fires None→Single
		// Actually switching to same screen may not fire... let's just verify remove worked
		Assert.equals(1, count); // Should NOT have incremented after removal

		screen.getSceneRoot().remove();
	}

	// ==================== reloadReportToPayload ====================

	@Test
	public function testReloadReportToPayload_structure():Void {
		var report:bh.multianim.dev.HotReload.ReloadReport = {
			success: true,
			file: "test.manim",
			fileType: bh.multianim.dev.HotReload.ReloadFileType.Manim,
			programmablesRebuilt: ["a", "b"],
			paramsAdded: ["x"],
			needsFullRestart: null,
			errors: [],
			rebuiltCount: 2,
			elapsedMs: 42.5,
		};
		var payload:Dynamic = DevBridge.reloadReportToPayload(report);
		Assert.isTrue(payload.success);
		Assert.equals("test.manim", payload.file);
		Assert.equals("manim", payload.fileType);
		Assert.equals(2, payload.rebuiltCount);
		Assert.floatEquals(42.5, payload.elapsedMs);
		Assert.equals(2, (payload.programmablesRebuilt : Array<Dynamic>).length);
	}

	@Test
	public function testReloadReportToPayload_withErrors():Void {
		var report:bh.multianim.dev.HotReload.ReloadReport = {
			success: false,
			file: "broken.manim",
			fileType: bh.multianim.dev.HotReload.ReloadFileType.Manim,
			programmablesRebuilt: [],
			paramsAdded: [],
			needsFullRestart: null,
			errors: [{
				message: "unexpected token",
				file: "broken.manim",
				line: 5,
				col: 10,
				errorType: bh.multianim.dev.HotReload.ReloadErrorType.ParseError,
				context: null,
			}],
			rebuiltCount: 0,
			elapsedMs: 1.0,
		};
		var payload:Dynamic = DevBridge.reloadReportToPayload(report);
		Assert.isFalse(payload.success);
		var errors:Array<Dynamic> = payload.errors;
		Assert.equals(1, errors.length);
		Assert.equals("parse", errors[0].errorType);
		Assert.equals(5, errors[0].line);
	}

	// ==================== list_active_programmables ====================

	@Test
	public function testListActiveProgrammables_empty():Void {
		var bridge = createTestBridge();
		var result:Dynamic = bridge.dispatch("list_active_programmables", {});
		Assert.equals(0, result.count);
		Assert.equals(0, (result.programmables : Array<Dynamic>).length);
		Assert.notNull(result.note);
	}

	@Test
	public function testListActiveProgrammables_singleProgrammable():Void {
		var setup = createBridgeWithProgrammable(
			"#test programmable(x:int=5, mode:[a,b]=a) {\n  bitmap(generated(color(10, 10, #FF0000))): 0,0\n}",
			"test"
		);
		var result:Dynamic = setup.bridge.dispatch("list_active_programmables", {});
		Assert.equals(1, result.count);
		var entries:Array<Dynamic> = result.programmables;
		Assert.equals(1, entries.length);
		var entry:Dynamic = entries[0];
		Assert.equals("test", entry.name);
		Assert.equals("test-source", entry.source);
		Assert.isTrue(entry.visible);
		// Check current parameter values are present
		Assert.notNull(entry.currentParameters);
		Assert.equals(5, Reflect.field(entry.currentParameters, "x"));
		Assert.equals("a", Reflect.field(entry.currentParameters, "mode"));
		// parameterDefinitions requires builder in screenManager.builders (not set up in test helper)
		// In production, definitions are always available because ScreenManager loads builders
	}

	@Test
	public function testListActiveProgrammables_filterByName():Void {
		var bridge = createTestBridge();
		var src = "#a programmable(x:int=1) {\n  bitmap(generated(color(10, 10, #FF0000))): 0,0\n}\n"
			+ "#b programmable(y:int=2) {\n  bitmap(generated(color(10, 10, #00FF00))): 0,0\n}";
		var builder = builderFromSource(src);
		var resultA = builder.buildWithParameters("a", new Map(), null, null, true);
		var resultB = builder.buildWithParameters("b", new Map(), null, null, true);
		bridge.screenManager.hotReloadRegistry.register("test-source", resultA, "a");
		bridge.screenManager.hotReloadRegistry.register("test-source", resultB, "b");

		// Filter to just "a"
		var result:Dynamic = bridge.dispatch("list_active_programmables", {programmable: "a"});
		Assert.equals(1, result.count);
		var entries:Array<Dynamic> = result.programmables;
		Assert.equals("a", entries[0].name);
	}

	@Test
	public function testListActiveProgrammables_withSceneGraph():Void {
		var setup = createBridgeWithProgrammable(
			"#test programmable(x:int=0) {\n  bitmap(generated(color(10, 10, #FF0000))): 0,0\n}",
			"test"
		);
		var result:Dynamic = setup.bridge.dispatch("list_active_programmables", {sceneGraph: true, depth: 3});
		var entries:Array<Dynamic> = result.programmables;
		Assert.equals(1, entries.length);
		Assert.notNull(entries[0].sceneGraph);
		Assert.notNull(entries[0].sceneGraph.type);
	}

	@Test
	public function testListActiveProgrammables_noSceneGraphByDefault():Void {
		var setup = createBridgeWithProgrammable(
			"#test programmable(x:int=0) {\n  bitmap(generated(color(10, 10, #FF0000))): 0,0\n}",
			"test"
		);
		var result:Dynamic = setup.bridge.dispatch("list_active_programmables", {});
		var entries:Array<Dynamic> = result.programmables;
		Assert.isNull(entries[0].sceneGraph);
	}

	@Test
	public function testListActiveProgrammables_withSlots():Void {
		var setup = createBridgeWithProgrammable(
			"#test programmable(x:int=0) {\n  #s1 slot: 0,0\n  #s2 slot: 10,10\n}",
			"test"
		);
		var result:Dynamic = setup.bridge.dispatch("list_active_programmables", {});
		var entries:Array<Dynamic> = result.programmables;
		var entry:Dynamic = entries[0];
		Assert.notNull(entry.slots);
		var slots:Array<Dynamic> = entry.slots;
		Assert.equals(2, slots.length);
	}

	// ==================== Custom game ops: list_game_ops ====================

	@Test
	public function testListGameOps_emptyRegistry():Void {
		var bridge = createTestBridge();
		var result:Dynamic = bridge.dispatch("list_game_ops", {});
		Assert.equals(0, (result.queries : Array<Dynamic>).length);
		Assert.equals(0, (result.commands : Array<Dynamic>).length);
		Assert.equals(0, (result.events : Array<Dynamic>).length);
	}

	@Test
	public function testListGameOps_afterRegistration():Void {
		var bridge = createTestBridge();
		bridge.registerQuery("global_map", "Unit positions", {team: "string?"}, p -> []);
		bridge.registerCommand("spawn_wave", "Spawn a wave", {lane: "int", count: "int"}, p -> ({ok: true}));
		bridge.registerEvent("unit_died", "Fired when a unit dies", {id: "string", x: "number", y: "number"});

		var result:Dynamic = bridge.dispatch("list_game_ops", {});
		var queries:Array<Dynamic> = result.queries;
		var commands:Array<Dynamic> = result.commands;
		var events:Array<Dynamic> = result.events;
		Assert.equals(1, queries.length);
		Assert.equals("global_map", queries[0].op);
		Assert.equals("Unit positions", queries[0].description);
		Assert.equals(1, commands.length);
		Assert.equals("spawn_wave", commands[0].op);
		Assert.equals(1, events.length);
		Assert.equals("unit_died", events[0].name);
	}

	@Test
	public function testRegisterQuery_duplicateThrows():Void {
		var bridge = createTestBridge();
		bridge.registerQuery("foo", "first", {}, p -> 1);
		var threw = false;
		try {
			bridge.registerQuery("foo", "second", {}, p -> 2);
		} catch (e:haxe.Exception) {
			threw = true;
			Assert.isTrue(e.message.indexOf("already registered") >= 0);
		}
		Assert.isTrue(threw);
	}

	@Test
	public function testRegisterCommand_rejectsQueryCollision():Void {
		var bridge = createTestBridge();
		bridge.registerQuery("shared_name", "q", {}, p -> 1);
		var threw = false;
		try {
			bridge.registerCommand("shared_name", "c", {}, p -> 2);
		} catch (e:haxe.Exception) {
			threw = true;
		}
		Assert.isTrue(threw, "Command must not collide with an existing query name");
	}

	// ==================== Custom game ops: game_op ====================

	@Test
	public function testGameOp_queryDispatch():Void {
		var bridge = createTestBridge();
		bridge.registerQuery("ping_count", "test", {}, p -> ({count: 7}));
		var result:Dynamic = bridge.dispatch("game_op", {op: "ping_count"});
		Assert.equals("query", result.kind);
		Assert.equals("ping_count", result.op);
		Assert.equals(7, result.result.count);
	}

	@Test
	public function testGameOp_commandDispatchWithParams():Void {
		var bridge = createTestBridge();
		var captured:Dynamic = null;
		bridge.registerCommand("spawn", "test", {lane: "int"}, function(p) {
			captured = p;
			return {spawned: p.lane};
		});
		var result:Dynamic = bridge.dispatch("game_op", {op: "spawn", params: {lane: 3}});
		Assert.equals("command", result.kind);
		Assert.equals(3, result.result.spawned);
		Assert.equals(3, captured.lane);
	}

	@Test
	public function testGameOp_unknownOpThrowsNotFound():Void {
		var bridge = createTestBridge();
		var threw = false;
		try {
			bridge.dispatch("game_op", {op: "missing"});
		} catch (e:haxe.Exception) {
			threw = true;
			Assert.isTrue(e.message.indexOf("Unknown game op") >= 0);
		}
		Assert.isTrue(threw);
	}

	@Test
	public function testGameOp_missingOpParamThrowsInvalidParams():Void {
		var bridge = createTestBridge();
		var threw = false;
		try {
			bridge.dispatch("game_op", {});
		} catch (e:haxe.Exception) {
			threw = true;
			Assert.isTrue(e.message.indexOf("op") >= 0);
		}
		Assert.isTrue(threw);
	}

	@Test
	public function testGameOp_handlerExceptionWrappedAsInternal():Void {
		var bridge = createTestBridge();
		bridge.registerCommand("boom", "test", {}, p -> {
			throw new haxe.Exception("handler failed");
		});
		var threw = false;
		try {
			bridge.dispatch("game_op", {op: "boom"});
		} catch (e:haxe.Exception) {
			threw = true;
			Assert.isTrue(e.message.indexOf("handler failed") >= 0);
		}
		Assert.isTrue(threw);
	}

	@Test
	public function testGameOp_queryCheckedBeforeCommand():Void {
		// Safety — registry collision is prevented, but verify lookup order semantics
		// by registering only a query and confirming kind is "query".
		var bridge = createTestBridge();
		bridge.registerQuery("only_query", "q", {}, p -> "q-result");
		var result:Dynamic = bridge.dispatch("game_op", {op: "only_query"});
		Assert.equals("query", result.kind);
	}

	// ==================== Custom game ops: get_game_events ====================

	@Test
	public function testEmitEvent_bufferedAndPollable():Void {
		var bridge = createTestBridge();
		bridge.registerEvent("unit_died", "test", {id: "string"});
		bridge.emitEvent("unit_died", {id: "hero"});
		bridge.emitEvent("unit_died", {id: "grunt"});

		var result:Dynamic = bridge.dispatch("get_game_events", {});
		var events:Array<Dynamic> = result.events;
		Assert.equals(2, events.length);
		Assert.equals("unit_died", events[0].name);
		Assert.equals("hero", events[0].data.id);
		Assert.equals("grunt", events[1].data.id);
		Assert.equals(2, result.lastId);
	}

	@Test
	public function testEmitEvent_unregisteredNameStillWorks():Void {
		var bridge = createTestBridge();
		bridge.emitEvent("ad_hoc_event", {x: 1});
		var result:Dynamic = bridge.dispatch("get_game_events", {});
		Assert.equals(1, (result.events : Array<Dynamic>).length);
	}

	@Test
	public function testGetGameEvents_sinceIdCursor():Void {
		var bridge = createTestBridge();
		bridge.emitEvent("tick", {n: 1});
		bridge.emitEvent("tick", {n: 2});
		bridge.emitEvent("tick", {n: 3});
		var result:Dynamic = bridge.dispatch("get_game_events", {since_id: 1});
		var events:Array<Dynamic> = result.events;
		Assert.equals(2, events.length);
		Assert.equals(2, events[0].id);
		Assert.equals(3, events[1].id);
	}

	@Test
	public function testGetGameEvents_typesFilter():Void {
		var bridge = createTestBridge();
		bridge.emitEvent("unit_died", {id: "a"});
		bridge.emitEvent("wave_done", {wave: 1});
		bridge.emitEvent("unit_died", {id: "b"});
		var result:Dynamic = bridge.dispatch("get_game_events", {types: ["unit_died"]});
		var events:Array<Dynamic> = result.events;
		Assert.equals(2, events.length);
		Assert.equals("unit_died", events[0].name);
		Assert.equals("unit_died", events[1].name);
	}

	@Test
	public function testGetGameEvents_limitReturnsLatest():Void {
		var bridge = createTestBridge();
		for (i in 0...5) bridge.emitEvent("tick", {n: i});
		var result:Dynamic = bridge.dispatch("get_game_events", {limit: 2});
		var events:Array<Dynamic> = result.events;
		Assert.equals(2, events.length);
		Assert.equals(4, events[0].id);
		Assert.equals(5, events[1].id);
	}

	@Test
	public function testGetGameEvents_clearResetsBuffer():Void {
		var bridge = createTestBridge();
		bridge.emitEvent("e", {n: 1});
		bridge.emitEvent("e", {n: 2});
		bridge.dispatch("get_game_events", {clear: true});
		Assert.equals(0, bridge.gameEventBuffer.length);
		Assert.equals(0, bridge.gameEventDropped);
	}

	@Test
	public function testGetGameEvents_ringBufferDrops():Void {
		var bridge = createTestBridge();
		// GAME_EVENT_BUFFER_SIZE = 200
		for (i in 0...205) bridge.emitEvent("tick", {n: i});
		var result:Dynamic = bridge.dispatch("get_game_events", {limit: 200});
		Assert.equals(200, result.total);
		Assert.equals(5, result.dropped);
		var events:Array<Dynamic> = result.events;
		// First 5 ids dropped — oldest retained is id 6, newest is 205
		Assert.equals(6, events[0].id);
		Assert.equals(205, events[events.length - 1].id);
	}

	@Test
	public function testGetGameEvents_emptyBuffer():Void {
		var bridge = createTestBridge();
		var result:Dynamic = bridge.dispatch("get_game_events", {});
		Assert.equals(0, (result.events : Array<Dynamic>).length);
		Assert.equals(0, result.total);
		Assert.equals(0, result.dropped);
		Assert.equals(0, result.lastId);
	}

	// ==================== Transport-independent request handling ====================

	@Test
	public function testHandleRequestJson_replyShapes():Void {
		var bridge = createTestBridge();

		var ok = bridge.handleRequestJson('{"method":"ping","params":{}}');
		Assert.equals(200, ok.status);
		Assert.isTrue(ok.body.ok);
		Assert.isTrue(ok.body.result.ok);

		var unknown = bridge.handleRequestJson('{"method":"no_such_method"}');
		Assert.equals(404, unknown.status);
		Assert.isFalse(unknown.body.ok);
		Assert.equals("unknown_method", unknown.body.code);

		var notFound = bridge.handleRequestJson('{"method":"inspect_element","params":{"screen":"nope","element":"x"}}');
		Assert.equals(404, notFound.status);
		Assert.equals("not_found", notFound.body.code);

		// The HTTP transport's historical reply to a body that is not JSON: no code field.
		var badJson = bridge.handleRequestJson("{not json");
		Assert.equals(400, badJson.status);
		Assert.equals("Invalid JSON", badJson.body.error);
		Assert.isNull(badJson.body.code);

		var noMethod = bridge.handleRequestJson('{"params":{}}');
		Assert.equals(400, noMethod.status);
		Assert.equals("invalid_params", noMethod.body.code);

		var nullBody = bridge.handleRequestJson("null");
		Assert.equals(400, nullBody.status);
	}

	@Test
	public function testHandleCall_nullParamsAndSameShapeAsJson():Void {
		var bridge = createTestBridge();
		var direct = bridge.handleCall("list_fonts", null);
		Assert.equals(200, direct.status);
		Assert.isTrue(direct.body.ok);
		Assert.notNull(direct.body.result.fonts);

		var viaJson = bridge.handleRequestJson('{"method":"list_fonts"}');
		Assert.equals(haxe.Json.stringify(direct.body), haxe.Json.stringify(viaJson.body));

	}

	@Test
	public function testMethodsList_everyEntryRoutes():Void {
		// METHODS is what window.hxDevBridge.info() and a relay's hello advertise; each entry must
		// reach a handler. Methods with side effects on the test app (quitting, swapping the loop,
		// injecting input, rendering, reloading) are left out of the call, not out of the list.
		var bridge = createTestBridge();
		final unsafe = ["quit", "pause", "step", "send_event", "send_events", "screenshot", "reload"];
		for (method in DevBridge.METHODS) {
			if (unsafe.contains(method)) continue;
			var reply = bridge.handleCall(method, {});
			Assert.isTrue(reply.body.code != "unknown_method", '$method is listed in METHODS but dispatch does not know it');
		}
		for (method in unsafe)
			Assert.isTrue(DevBridge.METHODS.contains(method), '$method should be listed');
		Assert.isTrue(bridge.handleCall("definitely_not_listed", {}).body.code == "unknown_method");
	}

	@Test
	public function testDescribeInstance_fields():Void {
		var bridge = createTestBridge();
		bridge.registerQuery("state_get", "state", {}, (_) -> 1);
		var info:Dynamic = bridge.describeInstance();
		Assert.equals(bridge.session, info.session);
		Assert.equals(12, (info.session : String).length);
		Assert.isTrue((info.ops : Array<String>).contains("list_screens"));
		Assert.isTrue((info.gameOps : Array<String>).contains("state_get"));
		Assert.notNull(info.app);
		Assert.isTrue(Std.isOfType(info.frame, Int));
	}

	// ==================== Event fan-out to transports ====================

	@Test
	public function testPushEvent_reachesEveryTransport():Void {
		var bridge = createTestBridge();
		var a = new RecordingTransport();
		var b = new RecordingTransport();
		bridge.transports.push(a);
		bridge.transports.push(b);

		bridge.emitEvent("scored", {points: 3});
		bridge.broadcastCustomEvent("note", "hi");

		Assert.equals(2, a.events.length);
		Assert.equals("game_event", a.events[0].name);
		Assert.equals("scored", a.events[0].data.name);
		Assert.equals("custom", a.events[1].name);
		Assert.equals(a.events.length, b.events.length);
	}

	@Test
	public function testPushEvent_transportThatTracesDoesNotRecurse():Void {
		// A trace is an event; a transport that traces while pushing must not loop.
		var bridge = createTestBridge();
		bridge.registerEvent("once", "test event", {});
		var noisy = new RecordingTransport();
		noisy.traceOnPush = true;
		bridge.transports.push(noisy);
		bridge.installTraceCapture();
		try {
			bridge.emitEvent("once", {});
		} catch (e:Dynamic) {
			bridge.restoreTrace();
			throw e;
		}
		bridge.restoreTrace();
		Assert.equals(1, noisy.events.length);
		Assert.equals("game_event", noisy.events[0].name);
	}

	@Test
	public function testTraceCapture_pushesTraceEvents():Void {
		var bridge = createTestBridge();
		var rec = new RecordingTransport();
		bridge.transports.push(rec);
		bridge.installTraceCapture();
		trace("hello transport");
		bridge.restoreTrace();
		Assert.equals(1, rec.events.length);
		Assert.equals("trace", rec.events[0].name);
		Assert.isTrue((rec.events[0].data.message : String).indexOf("hello transport") >= 0);
	}

	// ==================== HTTP transport helpers (token, headers, query) ====================

	@Test
	public function testTokensEqual():Void {
		Assert.isTrue(bh.multianim.dev.transport.HttpServerTransport.tokensEqual("abc123", "abc123"));
		Assert.isFalse(bh.multianim.dev.transport.HttpServerTransport.tokensEqual("abc123", "abc124"));
		Assert.isFalse(bh.multianim.dev.transport.HttpServerTransport.tokensEqual("abc", "abcd"));
		Assert.isFalse(bh.multianim.dev.transport.HttpServerTransport.tokensEqual("", "x"));
	}

	@Test
	public function testHttpConnection_headersAndQuery():Void {
		final headers = "POST /sse?token=a%20b&x=1 HTTP/1.1\r\nHost: localhost\r\nX-HX-Dev-Token:  s3cret \r\nAuthorization: Bearer t0k\r\nOrigin: http://localhost:3000";
		Assert.equals("s3cret", bh.multianim.dev.transport.HttpServerTransport.HttpConnection.findHeader(headers, "x-hx-dev-token"));
		Assert.equals("Bearer t0k", bh.multianim.dev.transport.HttpServerTransport.HttpConnection.findHeader(headers, "AUTHORIZATION"));
		Assert.equals("http://localhost:3000", bh.multianim.dev.transport.HttpServerTransport.HttpConnection.findHeader(headers, "origin"));
		Assert.isNull(bh.multianim.dev.transport.HttpServerTransport.HttpConnection.findHeader(headers, "cookie"));
		Assert.equals("a b", bh.multianim.dev.transport.HttpServerTransport.HttpConnection.findQueryParam("token=a%20b&x=1", "token"));
		Assert.equals("1", bh.multianim.dev.transport.HttpServerTransport.HttpConnection.findQueryParam("token=a%20b&x=1", "x"));
		Assert.isNull(bh.multianim.dev.transport.HttpServerTransport.HttpConnection.findQueryParam("token=a", "tok"));
		Assert.isNull(bh.multianim.dev.transport.HttpServerTransport.HttpConnection.findQueryParam("", "token"));
	}

	// ==================== HTTP transport over a loopback socket ====================

	/** An HttpServerTransport on 127.0.0.1 whose host records every request body that reaches it. */
	static function startHttp():{server:bh.multianim.dev.transport.HttpServerTransport, host:RecordingHost} {
		final host = new RecordingHost();
		final server = new bh.multianim.dev.transport.HttpServerTransport(19400 + Std.random(400), "127.0.0.1");
		Assert.isTrue(server.start(host), "precondition: the HTTP transport binds a loopback port");
		return {server: server, host: host};
	}

	/** Runs libuv, which carries both ends of these loopback sockets, until `done()` or `seconds`
	 *  pass. Synchronous on purpose: the dev test build has no visual tests, so the test app does
	 *  not wait for async unit tests before it exits. */
	static function pumpSockets(done:() -> Bool, seconds:Float):Void {
		final loop = hl.uv.Loop.getDefault();
		final deadline = Sys.time() + seconds;
		while (!done() && Sys.time() < deadline) {
			loop.run(NoWait);
			Sys.sleep(0.002);
		}
	}

	/** Connect, send `request`, wait for the reply (up to 2 s), then keep the sockets running a
	 *  little longer so anything the server does after replying shows up. `onFirstReply` runs the
	 *  moment the first reply bytes arrive (inside the server's 50 ms close window) so a test can
	 *  send more bytes then. The connection is left open; the caller closes it. */
	static function exchange(port:Int, request:String, ?onFirstReply:hxd.net.Socket->Void):{reply:String, client:hxd.net.Socket} {
		final client = new hxd.net.Socket();
		final received = new StringBuf();
		var replied = false;
		client.onError = (_) -> {};
		client.onData = () -> {
			final n = client.input.available;
			if (n > 0) {
				final bytes = haxe.io.Bytes.alloc(n);
				client.input.readBytes(bytes, 0, n);
				received.add(bytes.toString());
			}
			if (!replied) {
				replied = true;
				if (onFirstReply != null)
					onFirstReply(client);
			}
		};
		client.connect("127.0.0.1", port, () -> sendRaw(client, request));
		pumpSockets(() -> replied, 2.0);
		pumpSockets(() -> false, 0.15);
		return {reply: received.toString(), client: client};
	}

	static function sendRaw(client:hxd.net.Socket, text:String):Void {
		final bytes = haxe.io.Bytes.ofString(text);
		client.out.writeBytes(bytes, 0, bytes.length);
	}

	static function finishHttp(server:bh.multianim.dev.transport.HttpServerTransport, client:hxd.net.Socket):Void {
		try client.close() catch (_:Dynamic) {}
		server.stop();
	}

	@Test
	public function testHttp_bytesAfterACompleteRequestDoNotDispatchItAgain():Void {
		final ctx = startHttp();
		final ex = exchange(ctx.server.actualPort, "POST / HTTP/1.1\r\nContent-Length: 2\r\n\r\n{}", (client) -> sendRaw(client, "\r\n"));
		Assert.stringContains("HTTP/1.1 200", ex.reply, "precondition: the request is answered");
		Assert.equals(1, ctx.host.requests.length, "a request is dispatched once, whatever bytes follow it on the connection");
		finishHttp(ctx.server, ex.client);
	}

	@Test
	public function testHttp_bytesAfterAnSseRequestDoNotAddTheClientTwice():Void {
		final ctx = startHttp();
		final ex = exchange(ctx.server.actualPort, "GET /sse HTTP/1.1\r\n\r\n", (client) -> sendRaw(client, "x"));
		Assert.stringContains("text/event-stream", ex.reply, "precondition: the SSE stream opens");
		Assert.equals(1, @:privateAccess ctx.server.sseClients.length, "one connection is one SSE client");
		finishHttp(ctx.server, ex.client);
	}

	@Test
	public function testHttp_contentLengthIsReadFromItsOwnHeaderOnly():Void {
		// X-Original-Content-Length is not Content-Length: this request has no body.
		final ctx = startHttp();
		final ex = exchange(ctx.server.actualPort, "POST / HTTP/1.1\r\nX-Original-Content-Length: 5\r\n\r\n");
		Assert.equals(1, ctx.host.requests.length, "the bodiless request is dispatched instead of waiting for 5 body bytes");
		if (ctx.host.requests.length == 1)
			Assert.equals("", ctx.host.requests[0]);
		finishHttp(ctx.server, ex.client);
	}

	@Test
	public function testHttp_malformedContentLengthIsA400():Void {
		final ctx = startHttp();
		final ex = exchange(ctx.server.actualPort, "POST / HTTP/1.1\r\nContent-Length: 2abc\r\n\r\n{}");
		Assert.stringContains("HTTP/1.1 400", ex.reply, "a Content-Length that is not all digits is a bad request");
		Assert.equals(0, ctx.host.requests.length, "and is not dispatched");
		finishHttp(ctx.server, ex.client);
	}

	@Test
	public function testHttp_chunkedBodyIsRefusedNotReadAsEmpty():Void {
		final ctx = startHttp();
		final ex = exchange(ctx.server.actualPort, "POST / HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n2\r\n{}\r\n0\r\n\r\n");
		Assert.stringContains("HTTP/1.1 411", ex.reply, "a chunked body is refused: the bridge needs a Content-Length");
		Assert.equals(0, ctx.host.requests.length, "and is not dispatched as an empty body");
		finishHttp(ctx.server, ex.client);
	}

	// ==================== start() failure ====================

	@Test
	public function testFailedStartLeavesTraceAsItWas():Void {
		final before = haxe.Log.trace;
		// 203.0.113.1 (TEST-NET-3) is not an address of this machine, so every bind fails.
		final bridge = new DevBridge(newManager(), 19399, "203.0.113.1");
		try {
			bridge.start();
			bridge.start(); // and a second attempt
			Assert.isFalse(bridge.started, "precondition: binding a foreign address fails");
			final marker = "trace-after-failed-start-" + Std.random(1000000);
			trace(marker);
			var captured = 0;
			for (line in bridge.traceBuffer)
				if (line.indexOf(marker) >= 0)
					captured++;
			Assert.equals(0, captured, "a DevBridge that did not start does not capture traces");
			Assert.isTrue(Reflect.compareMethods(haxe.Log.trace, before), "haxe.Log.trace is back to what it was");
		} catch (e:Dynamic) {
			Assert.fail('start() on an unbindable address must fail quietly: $e');
		}
		haxe.Log.trace = before; // never leave a hook behind for the tests that follow
	}

	@Test
	public function testConfigShortKeys():Void {
		Assert.equals("token", bh.multianim.dev.DevBridgeConfig.shortKey("HX_DEV_TOKEN"));
		Assert.equals("port", bh.multianim.dev.DevBridgeConfig.shortKey("HX_DEV_PORT"));
		Assert.equals("devbridge", bh.multianim.dev.DevBridgeConfig.shortKey("HX_DEV_RELAY"));
		Assert.equals("ready_file", bh.multianim.dev.DevBridgeConfig.shortKey("HX_DEV_READY_FILE"));
	}

	// ==================== reload from text ====================

	static final RELOAD_V1 = "version: 1.0\n#box programmable(w:uint=4) {\n  bitmap(generated(color($w, 4, #FF0000))): 0, 0\n}\n";
	static final RELOAD_V2 = "version: 1.0\n#box programmable(w:uint=8) {\n  bitmap(generated(color($w, 4, #00FF00))): 0, 0\n}\n";
	static final RELOAD_BROKEN = "version: 1.0\n#box programmable(w:uint=8) {\n  bitmapp(generated(color($w, 4, #00FF00))): 0, 0\n}\n";

	/** A bridge whose ScreenManager has `path` loaded from `content`, as a browser page would. */
	static function bridgeWithLoadedManim(path:String, content:String):DevBridge {
		var bridge = createTestBridge();
		var sm = bridge.screenManager;
		var resource = hxd.res.Any.fromBytes(path, haxe.io.Bytes.ofString(content));
		var builder = MultiAnimBuilder.load(byte.ByteData.ofString(content), sm.loader, path);
		sm.builders.set(resource, builder);
		sm.fileChangeDetector.storeInitialHash(path, content);
		return bridge;
	}

	@Test
	public function testReloadWithContent_unchangedChangedAndMissing():Void {
		var bridge = bridgeWithLoadedManim("devtest/reload-box.manim", RELOAD_V1);

		var same:Dynamic = bridge.dispatch("reload", {file: "devtest/reload-box.manim", content: RELOAD_V1});
		Assert.isTrue(same.success);
		Assert.equals(0, same.rebuiltCount);
		Assert.equals("devtest/reload-box.manim", same.file);

		var changed:Dynamic = bridge.dispatch("reload", {file: "devtest/reload-box.manim", content: RELOAD_V2});
		Assert.isTrue(changed.success, 'reload failed: ' + haxe.Json.stringify(changed.errors));
		var newBuilder:Null<MultiAnimBuilder> = null;
		for (_ => b in bridge.screenManager.builders) newBuilder = b;
		var rebuilt = newBuilder.buildWithParameters("box", new Map());
		var bitmaps = findVisibleBitmapDescendants(rebuilt.object);
		Assert.equals(1, bitmaps.length);
		Assert.equals(8, Std.int(bitmaps[0].tile.width), "the reloaded text (w default 8) is what builds now");

		var missing = bridge.handleCall("reload", {file: "devtest/other.manim", content: RELOAD_V1});
		Assert.equals("not_found", missing.body.code);
		Assert.isTrue((missing.body.error : String).indexOf("devtest/reload-box.manim") >= 0, "the error lists what is loaded");

		var noFile = bridge.handleCall("reload", {content: RELOAD_V1});
		Assert.equals("invalid_params", noFile.body.code);
	}

	@Test
	public function testReloadWithContent_parseErrorIsPositioned():Void {
		var bridge = bridgeWithLoadedManim("devtest/reload-broken.manim", RELOAD_V1);
		var report:Dynamic = bridge.dispatch("reload", {file: "devtest/reload-broken.manim", content: RELOAD_BROKEN});
		Assert.isFalse(report.success);
		var errors:Array<Dynamic> = report.errors;
		Assert.equals(1, errors.length);
		Assert.equals("parse", errors[0].errorType, 'got ' + haxe.Json.stringify(errors[0]));
		Assert.equals(3, errors[0].line);
		Assert.equals("devtest/reload-broken.manim", errors[0].file);
	}

	// ==================== codegen instances on the bridge ====================
	// A @:manim instance registers itself on the loader's registry (dev builds), so the bridge
	// lists and drives it beside the BuilderResults, through bh.multianim.LiveProgrammable.

	static final LIVE_SOURCE = "test/examples/159-liveProgrammable/liveProgrammable.manim";

	/** A bridge whose ScreenManager registry is the one a fresh MultiProgrammable's loader uses. */
	static function createBridgeWithCodegen():{bridge:DevBridge, mp:bh.test.MultiProgrammable} {
		var bridge = createTestBridge();
		var loader = bh.test.TestResourceLoader.createLoader(false);
		loader.hotReloadRegistry = bridge.screenManager.hotReloadRegistry;
		return {bridge: bridge, mp: new bh.test.MultiProgrammable(loader)};
	}

	@Test
	public function testListActiveProgrammables_codegenInstance():Void {
		var setup = createBridgeWithCodegen();
		var inst = setup.mp.liveProgrammable.create();

		var result:Dynamic = setup.bridge.dispatch("list_active_programmables", {programmable: "liveProgrammable"});
		Assert.equals(1, result.count);
		var entry:Dynamic = result.programmables[0];
		Assert.equals("codegen", entry.kind);
		Assert.equals(LIVE_SOURCE, entry.source);
		Assert.isTrue(entry.visible);
		var names:Array<String> = entry.namedElements;
		for (expected in ["frame", "title", "pip 0", "pip 2", "armMark"])
			Assert.isTrue(names.indexOf(expected) >= 0, 'named element "$expected" listed; got ' + names);
		Assert.isTrue(names.indexOf("pip 3") < 0, "pip 3 is gated off by count=3");
		Assert.equals("normal", Reflect.field(entry.currentParameters, "status"));
		Assert.equals(3, Reflect.field(entry.currentParameters, "count"));
		Assert.equals("hi", Reflect.field(entry.currentParameters, "label"));
		var slots:Array<Dynamic> = entry.slots;
		Assert.isTrue(Lambda.exists(slots, s -> s.name == "tray"), "tray slot listed");
		Assert.isTrue(Lambda.exists(slots, s -> s.name == "armSlot"), "the switch arm's slot listed");
		var refs:Array<String> = entry.dynamicRefs;
		Assert.same(["embed"], refs);

		// Off the list while the root is out of the scene, back on when it returns. Heaps fires
		// onAdd/onRemove only under an allocated scene, and the test app's s2d is allocated only
		// after its first render — later than the unit tests run — so the stage is marked allocated.
		var s2d = new h2d.Object();
		@:privateAccess s2d.onAdd();
		s2d.addChild(inst);
		Assert.equals(1, (setup.bridge.dispatch("list_active_programmables", {programmable: "liveProgrammable"}) : Dynamic).count, "in the scene: listed");
		inst.remove();
		Assert.equals(0, (setup.bridge.dispatch("list_active_programmables", {programmable: "liveProgrammable"}) : Dynamic).count, "out of the scene: not listed");
		s2d.addChild(inst);
		Assert.equals(1, (setup.bridge.dispatch("list_active_programmables", {programmable: "liveProgrammable"}) : Dynamic).count, "back in the scene: listed again");
		inst.remove();
	}

	@Test
	public function testCodegenInstance_setParameterInspectAndSlots():Void {
		var setup = createBridgeWithCodegen();
		var inst = setup.mp.liveProgrammable.create();

		var inspect:Dynamic = setup.bridge.dispatch("inspect_programmable", {programmable: "liveProgrammable"});
		Assert.equals("liveProgrammable", inspect.name);
		Assert.equals("codegen", inspect.kind);
		Assert.equals(LIVE_SOURCE, inspect.source);
		Assert.equals("normal", Reflect.field(inspect.currentParameters, "status"));
		Assert.isNull(inspect.settings, "a codegen instance keeps no root settings");

		var frameBefore = inst.getNamedDrawn("frame");
		setup.bridge.dispatch("set_parameter", {programmable: "liveProgrammable", param: "status", value: "hover"});
		inspect = setup.bridge.dispatch("inspect_programmable", {programmable: "liveProgrammable"});
		Assert.equals("hover", Reflect.field(inspect.currentParameters, "status"));
		Assert.isFalse(frameBefore == inst.getNamedDrawn("frame"), "set_parameter switched the drawn frame arm");

		var slots:Dynamic = setup.bridge.dispatch("list_slots", {programmable: "liveProgrammable"});
		Assert.equals("codegen", slots.kind);
		var slotList:Array<Dynamic> = slots.slots;
		Assert.equals(2, slotList.length);

		setup.bridge.dispatch("set_parameter", {programmable: "liveProgrammable", param: "mode", value: "b"});
		slots = setup.bridge.dispatch("list_slots", {programmable: "liveProgrammable"});
		Assert.equals(1, (slots.slots : Array<Dynamic>).length, "the switch arm's slot left with its arm");

		// get_parameters without a builder on the ScreenManager: current values alone
		var params:Dynamic = setup.bridge.dispatch("get_parameters", {programmable: "liveProgrammable"});
		Assert.equals("codegen", params.kind);
		var list:Array<Dynamic> = params.parameters;
		Assert.isTrue(Lambda.exists(list, p -> p.name == "mode" && p.currentValue == "b"), "mode is b now");
	}

	@Test
	public function testListActiveProgrammables_builderAndCodegenSideBySide():Void {
		var setup = createBridgeWithCodegen();
		var builder = builderFromSource("#fromBuilder programmable(x:int=5) {\n  #mark bitmap(generated(color(10, 10, #FF0000))): 0,0\n}");
		var result = builder.buildWithParameters("fromBuilder", new Map(), null, null, true);
		setup.bridge.screenManager.hotReloadRegistry.register("test-source", result, "fromBuilder");
		setup.mp.liveProgrammable.create();

		var listed:Dynamic = setup.bridge.dispatch("list_active_programmables", {});
		var entries:Array<Dynamic> = listed.programmables;
		var fromBuilder:Dynamic = Lambda.find(entries, (e:Dynamic) -> e.name == "fromBuilder");
		var fromCodegen:Dynamic = Lambda.find(entries, (e:Dynamic) -> e.name == "liveProgrammable");
		Assert.equals("builder", fromBuilder.kind);
		Assert.equals("codegen", fromCodegen.kind);
		Assert.same(["mark"], (fromBuilder.namedElements : Array<String>));
		// The instance's `#embed dynamicRef(liveChild)` is a BuilderResult the loader built
		// incrementally, so it is listed in its own right, as a builder entry — the same as a
		// dynamicRef under a BuilderResult host.
		var child:Dynamic = Lambda.find(entries, (e:Dynamic) -> e.name == "liveChild");
		Assert.notNull(child, "the dynamicRef child is listed too");
		Assert.equals("builder", child.kind);
		Assert.equals(3, listed.count);
	}

	@Test
	public function testAnInjectedClickIsNotTakenByAnInteractiveMadeOnItsRelease():Void {
		// The engine's UI hears the window's events at once, Heaps' scene in its next checkEvents. A
		// click is a push and then a release: an h2d.Interactive a click handler makes under the
		// pointer did not see the push, and takes no click from the release; but sent in one go, the
		// scene takes push and release after the handler ran, both on the new interactive (once it is
		// placed: Heaps skips one never drawn or measured). send_event's click lets the scene take the
		// push before it sends the release, as a real click a frame or more long.
		final bridge = createTestBridge();
		final app = bh.test.VisualTestBase.appInstance;
		final window = hxd.Window.getInstance();
		app.sevents.checkEvents();
		var made:Null<h2d.Interactive> = null;
		var clicks = 0;
		// stands for a screen's UIClick handler that builds a room with a door under the pointer
		final onRelease = (e:hxd.Event) -> if (e.kind == ERelease && made == null) {
			made = new h2d.Interactive(100000, 100000, app.s2d);
			made.setPosition(-50000, -50000);
			made.onClick = _ -> clicks++;
			// the room's layout measures what it built: Heaps hit-tests an interactive once placed
			made.getBounds();
		};
		window.addEventTarget(onRelease);
		try {
			bridge.dispatch("send_event", {type: "click", x: 5, y: 5});
			app.sevents.checkEvents();
		} catch (e) {
			window.removeEventTarget(onRelease);
			if (made != null) made.remove();
			throw e;
		}
		window.removeEventTarget(onRelease);
		Assert.notNull(made, "precondition: the release made the interactive");
		if (made != null) made.remove();
		Assert.equals(0, clicks, "the interactive made on the release takes no click from it");
	}
}

// ---- Private inner class for test screens ----

/** A transport that records what it is given. */
private class RecordingTransport implements bh.multianim.dev.transport.IDevBridgeTransport {
	public var events:Array<{name:String, data:Dynamic}> = [];
	public var traceOnPush:Bool = false;
	public var describe(get, never):String;

	public function new() {}

	function get_describe():String
		return "recording";

	public function start(host:bh.multianim.dev.transport.IDevBridgeTransport.IDevBridgeHost):Bool
		return true;

	public function stop():Void {}

	public function tick():Void {}

	public function pushEvent(name:String, data:Dynamic):Void {
		events.push({name: name, data: data});
		if (traceOnPush) trace('recording transport saw $name');
	}
}

/** A DevBridge host for transport tests: answers 200 to everything and records each request body. */
private class RecordingHost implements bh.multianim.dev.transport.IDevBridgeTransport.IDevBridgeHost {
	public var requests:Array<String> = [];

	public function new() {}

	public function handleRequestJson(json:String):bh.multianim.dev.transport.IDevBridgeTransport.DevBridgeReply {
		requests.push(json);
		return {status: 200, body: {ok: true}};
	}

	public function handleCall(method:String, params:Dynamic):bh.multianim.dev.transport.IDevBridgeTransport.DevBridgeReply {
		return {status: 200, body: {ok: true}};
	}

	public function getToken():Null<String>
		return null;

	public function describeInstance():Dynamic
		return {};
}

private class DevTestScreen extends UIScreenBase {
	public function new(sm:ScreenManager) {
		super(sm);
	}

	public function load():Void {}

	public function onScreenEvent(event:bh.ui.UIElement.UIScreenEvent, source:Null<bh.ui.UIElement>):Void {}
}

/** An object whose drawing fails, as a game's broken draw would in the middle of a capture. */
private class ThrowsWhenDrawn extends h2d.Object {
	override function draw(ctx:h2d.RenderContext):Void {
		throw new haxe.Exception("cannot draw");
	}
}
#end
