import bh.base.FPoint;
import bh.base.ResourceLoader.CachingResourceLoader;
import bh.base.TweenManager;
import bh.multianim.MultiAnimBuilder;
import bh.paths.AnimatedPath;
import bh.paths.MultiAnimPaths.Path;
import bh.paths.MultiAnimPaths.SinglePath;
import bh.stateanim.AnimParser;
import bh.ui.screens.ScreenManager;
import h2d.Object;
import sys.io.File;

/** Standalone checks for the 2026-12-19 report. Run from the repository root. */
@:access(bh.ui.screens.ScreenManager)
class ReviewProbe {
	static var failures = 0;
	static var ran = 0;
	static var errors:Array<String> = [];
	static final selected = Sys.args();

	static function main() {
		run("H01", chainedTweens);
		run("H02", recycledTween);
		run("H03", sharedPlaylist);
		run("H04", failedReload);
		run("M05", loopingPath);
		run("M06", instantStep);
		run("M07", selectorKey);
		run("M08", combinations);
		run("M09", loopTint);
		run("M10", reattachedBatch);
		run("M11", lateViewFeatures);
		if (ran == 0 || selected.length > 0) {
			Sys.println('Unknown or repeated case ID(s): ' + selected.join(", "));
			Sys.exit(2);
		}
		Sys.println('$failures of $ran cases failed');
		Sys.exit(failures == 0 ? 0 : 1);
	}

	static final all = selected.length == 0;

	static function run(id:String, check:Void->Void) {
		if (!all && !selected.remove(id)) return;
		ran++;
		errors = [];
		try check() catch (e:Dynamic) {
			errors.push('unexpected error: $e');
		}
		if (errors.length == 0)
			Sys.println('PASS $id');
		else {
			failures++;
			Sys.println('FAIL $id  ' + errors.join(" | "));
		}
	}

	static function expect(ok:Bool, message:String) {
		if (!ok) errors.push(message);
	}

	static function example(name:String):String {
		return File.getContent("todo/review-2026-12-19/examples/" + name);
	}

	static function parse(name:String) {
		final loader = new CachingResourceLoader();
		// No pixel data needed. The tests inspect event data, playback and tint.
		loader.loadTileImpl = _ -> @:privateAccess new h2d.Tile(null, 0, 0, 10, 10);
		return AnimParser.parseString(example(name), name, loader);
	}

	static function chainedTweens() {
		final manager = new TweenManager();
		final obj = new Object();
		var count = 0;
		function again() {
			count++;
			// Bound the reproduction even when every new tween receives the original dt.
			if (count < 50) manager.moveTo(obj, count + 1, 0, 0.1).setOnComplete(again);
		}
		manager.moveTo(obj, 1, 0, 0.1).setOnComplete(again);
		manager.update(0.11);
		expect(count == 1, 'expected 1 callback in 110ms, got $count');
		expect(manager.hasTweens(obj), "next tween should still be active");
		manager.clear();
	}

	static function recycledTween() {
		final manager = new TweenManager();
		final parent = new Object();
		final child = new Object(parent);
		manager.fadeIn(new Object(), 0.1).setOnComplete(() -> {
			manager.clear();
			manager.fadeOut(child, 1, null, true);
		});
		manager.update(0.2);
		expect(child.parent == parent, "new fade target immediately lost its parent");
		manager.update(1);
		expect(child.parent == null, "completed fade should remove its target");
	}

	static function sharedPlaylist() {
		final parser = parse("shared.anim");
		final a = parser.createAnimSM([]);
		final b = parser.createAnimSM([]);
		var damage:Null<String> = null;
		var x = -1;
		a.onAnimationEvent = e -> switch e {
			case TriggerData(_, data): data.set("damage", "99");
			case PointEvent(_, point): point.x = 99;
			default:
		};
		b.onAnimationEvent = e -> switch e {
			case TriggerData(_, data): damage = data.get("damage");
			case PointEvent(_, point): x = point.x;
			default:
		};
		a.play("test");
		b.play("test");
		expect(damage == "5", 'second instance expected damage 5, got $damage');
		expect(x == 1, 'second instance expected point.x 1, got $x');
		expect(a.clip.filter != null && b.clip.filter != null && a.clip.filter != b.clip.filter,
			"expected two independent brightness filters");
	}

	static function failedReload() {
		// Isolate the real reload implementation from the window and network transports.
		final sm = Type.createEmptyInstance(ScreenManager);
		final loader = new CachingResourceLoader();
		Reflect.setField(sm, "loader", loader);
		Reflect.setField(sm, "importsTaken", new Array<MultiAnimBuilder>());
		sm.builders = [];
		sm.tweens = new TweenManager();
		sm.mode = None;
		sm.hotReloadRegistry = new bh.multianim.dev.HotReload.ReloadableRegistry();
		sm.fileChangeDetector = new bh.multianim.dev.HotReload.FileChangeDetector();
		sm.builderConsumers = [];
		sm.screenSourceMap = [];
		sm.reloadListeners = [];
		sm.audio = new bh.audio.Audio(new bh.audio.LogBackend());
		final texts = ["a.manim" => example("owner.manim"), "b.manim" => example("original.manim")];
		loader.loadMultiAnimImpl = path -> MultiAnimBuilder.load(byte.ByteData.ofString(texts[path]), loader, path);
		final resources = [for (path => body in texts) path => hxd.res.Any.fromBytes(path, haxe.io.Bytes.ofString(body))];
		sm.buildFromResource(resources["a.manim"], false);
		final b = resources["b.manim"];
		final before = sm.buildFromResource(b, false);
		final events = [];
		sm.addReloadListener(event -> events.push(event.getName()));
		try {
			final report = sm.hotReloadContent("b.manim", texts["a.manim"]);
			expect(report != null && !report.success && report.errors.length > 0, "missing failure report");
		} catch (e:Dynamic) {
			errors.push('exception escaped: $e');
		}
		expect(events.join(",") == "ReloadStarted,ReloadFailed", 'events: $events');
		expect(sm.buildFromResource(b, false) == before, "manager published rejected builder");
		expect(loader.loadMultiAnim("b.manim") == before, "loader published rejected builder");
		final reverted = sm.hotReloadContent("b.manim", texts["b.manim"]);
		expect(reverted != null && reverted.success, "revert failed");
		final restored = sm.buildFromResource(b, false);
		expect(restored.getParameterDefinitions("old").exists("value") && restored == loader.loadMultiAnim("b.manim"),
			"original programmable still missing or caches disagree after revert");
	}

	static function loopingPath() {
		for (mode in [AnimatedPathMode.Time(1), AnimatedPathMode.Distance(100)]) {
			final path = new Path([new SinglePath(new FPoint(0, 0), new FPoint(100, 0), Line)]);
			final anim = new AnimatedPath(path, mode);
			anim.loop = true;
			anim.addEvent(0.1, "hit");
			final events = [];
			anim.onEvent = (name, _) -> events.push(name);
			final state = anim.update(2.25);
			expect(state.cycle == 2 && Math.abs(state.rate - 0.25) < 1e-6,
				'$mode expected cycle 2 rate 0.25, got cycle ' + state.cycle + " rate " + state.rate);
			expect(events.join(",") == "pathStart,hit,cycleEnd,cycleStart,hit,cycleEnd,cycleStart,hit",
				'$mode events: $events');
		}
	}

	static function instantStep() {
		final manager = new TweenManager();
		final obj = new Object();
		manager.sequence([manager.createTween(obj, 0, [X(10)]), manager.createTween(obj, 1, [X(110)])]);
		manager.update(0.5);
		expect(Math.abs(obj.x - 60) < 1e-6, "expected x=60 at 500ms, got " + obj.x);
		manager.clear();
	}

	static function selectorKey() {
		final parser = parse("variants.anim");
		parser.createAnimSM(["variant" => "a0"]);
		final warm = parser.createAnimSM(["variant" => "a256"]);
		final cold = parse("variants.anim").createAnimSM(["variant" => "a256"]);
		for (sm in [cold, warm]) {
			var fired = false;
			sm.onAnimationEvent = e -> switch e {
				case PointEvent("special", _): fired = true;
				default:
			};
			sm.play("test");
			expect(fired, (sm == cold ? "cold" : "warm") + " cache missed a256 special event");
		}
	}

	static function combinations() {
		// Exactly 32 binary dimensions overflow to zero on the affected HL build.
		// Do not reduce the count on that build. Smaller products may exhaust memory.
		try {
			parse("flags.anim");
		} catch (e:bh.stateanim.AnimParser.InvalidSyntax) {
			// Either validate symbolically or explicitly diagnose a state-space limit.
			final msg = e.error.toLowerCase();
			expect(~/state|combination|selector/.match(msg) && ~/limit|too many|exceed|overflow|large|maximum/.match(msg),
				"expected valid parse or explicit state limit, got " + e.error);
		}
	}

	static function loopTint() {
		final sm = parse("loop.anim").createAnimSM([]);
		sm.play("walk");
		final first = sm.clip.color.g;
		sm.update(0.11);
		expect(first == 1 && sm.clip.color.g == 0, "expected white then red");
		sm.update(0.10);
		final looped = sm.clip.color.g;
		sm.seekFrame(0);
		expect(looped == first && looped == sm.clip.color.g,
			'green at first frame: initial $first, looped $looped, seek ' + sm.clip.color.g);
	}

	static function headlessEngine() {
		if (h3d.Engine.getCurrent() != null) return;
		final engine = Type.createEmptyInstance(h3d.Engine);
		@:privateAccess h3d.Engine.CURRENT = engine;
		final driver = new h3d.impl.NullDriver();
		engine.setDriver(driver);
		@:privateAccess engine.mem = new h3d.impl.MemoryManager(driver);
		@:privateAccess engine.mem.init();
		@:privateAccess engine.width = 800;
		@:privateAccess engine.height = 600;
		@:privateAccess engine.textureColorCache = [];
		@:privateAccess engine.resCache = [];
	}

	static function reattachedBatch() {
		headlessEngine();
		final scene = new h3d.scene.Scene();
		final many = bh.multianim.Many3D.of(bh.multianim.Shapes3D.make("box", [1, 1, 1]), scene);
		final id = many.add(0, 0, 0);
		@:privateAccess scene.onAdd();
		function hasPasses() {
			@:privateAccess many.sync(scene.ctx);
			return @:privateAccess many.parts[0].batch.dataPasses != null;
		}
		expect(hasPasses(), "initial batch has no render passes");
		many.remove();
		scene.addChild(many);
		expect(hasPasses(), "unchanged batch lost its render passes on reattachment");
		many.place(id, 1, 2, 3);
		expect(hasPasses(), "moving the instance did not restore passes");
	}

	static function lateViewFeatures() {
		headlessEngine();
		final loader = new CachingResourceLoader();
		function build(file:String) {
			return MultiAnimBuilder.load(byte.ByteData.ofString(example(file)), loader, "squad.manim");
		}
		final builder = build("attachment.manim");
		final squad = builder.buildProgrammable3D("squad");
		final view = new bh.ui.View3D(100, 100);
		view.add(squad);
		squad.setParameter("extra", true);
		view.pins.refresh();
		expect(squad.pinsNow().length == 1 && view.pins.numChildren == 1,
			"expected one attachment pin, view has " + view.pins.numChildren);
		final next = build("clickable.manim");
		squad.reloadFrom(next);
		expect(squad.hasInteractives() && view.getInteractives().length == 1,
			"expected one click target, view has " + view.getInteractives().length);
		final control = new bh.ui.View3D(100, 100);
		control.add(builder.buildProgrammable3D("squad", ["extra" => true]));
		control.pins.refresh();
		control.add(next.buildProgrammable3D("squad"));
		expect(control.pins.numChildren == 1 && control.getInteractives().length == 1, "initial registration control failed");
	}
}
