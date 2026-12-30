package bh.test.examples;

import utest.Assert;
import bh.audio.Audio;
import bh.audio.LogBackend;
import bh.stateanim.AnimationSM;
import bh.stateanim.AnimationFrame;
import bh.test.BuilderTestBase;
import bh.test.UITestHarness;
import bh.test.UITestHarness.MockControllable;
import bh.ui.UIElement;
import bh.ui.UIInteractiveWrapper;
import bh.ui.UIRichInteractiveHelper;
import bh.multianim.MultiAnimBuilder.BuilderResult;
import bh.ui.UIMultiAnimButton.UIStandardMultiAnimButton;
import bh.ui.screens.ScreenManager;
import bh.ui.screens.UIScreen;

/**
 * Sound with no code: the widgets' sounds from the `ui` bank and an element's `sound.<key>`
 * setting, an `.anim`'s `sounds { }` played by the state machine, music by screen (`music =>`)
 * crossfaded on a switch with the `dialog` snapshot under a dialog, and the DevBridge's audio ops.
 */
class AudioScreenTest extends utest.Test {
	static final WIDGETS = '
		#button programmable(buttonText:string=Click, status:[normal,hover,pressed]=normal, disabled:bool=false) {
			bitmap(generated(color(100, 30, #444444))): 0, 0
		}
		#quiet programmable(buttonText:string=Click, status:[normal,hover,pressed]=normal, disabled:bool=false) {
			bitmap(generated(color(100, 30, #444444))): 0, 0
			settings { sound.click => none, sound.hover => "fx.explosion" }
		}
		#panel programmable() {
			interactive(40, 20, "buy", sound.click => "ui.change"): 0, 0
		}
		#menu programmable() {
			bitmap(generated(color(10, 10, #222222))): 0, 0
			settings { music => "music.play" }
		}
		#hangar programmable() {
			bitmap(generated(color(10, 10, #222222))): 0, 0
			settings { ambience => "amb.hum" }
		}
		#titleKey programmable(buttonText:string=Click, status:[normal,hover,pressed]=normal, disabled:bool=false) {
			bitmap(generated(color(40, 20, #444444))): 0, 0
			settings { music.click => "music.title" }
		}
		#playKey programmable(buttonText:string=Click, status:[normal,hover,pressed]=normal, disabled:bool=false) {
			bitmap(generated(color(40, 20, #444444))): 0, 0
			settings { music.click => "music.play", sound.click => "ui.change" }
		}
		#jukebox programmable() {
			interactive(40, 20, "title", music.click => "music.title"): 0, 0
			interactive(40, 20, "play", music.click => "music.play"): 50, 0
		}
	';

	/** Jukebox keys that show their status: one wired by the screen, one by a helper of the game's. */
	static final KEYS = "
		#autoKey programmable(status:[normal,hover,pressed]=normal, track:string=\"music.title\") {
			interactive(40, 20, \"key\", autoStatus => \"status\", music.click => $track): 0, 0
		}
		#boundKey programmable(status:[normal,hover,pressed]=normal, track:string=\"music.title\") {
			interactive(40, 20, \"key\", bind => \"status\", music.click => $track): 0, 0
		}
	";

	final managers:Array<ScreenManager> = [];

	function teardown():Void {
		for (sm in managers)
			sm.dispose();
		managers.resize(0);
	}

	/** A screen manager playing into a log, with the test file's banks, mix and music; disposed
	 *  after the test, so it stops hearing the window's input. */
	function manager():{sm:ScreenManager, log:LogBackend} {
		final sm = new ScreenManager(bh.test.VisualTestBase.appInstance);
		managers.push(sm);
		final log = new LogBackend();
		sm.audio.backend = log;
		sm.audio.randomFunc = () -> 0.0;
		sm.buildFromResourceName("sounds-block.manim", false);
		log.clear();
		return {sm: sm, log: log};
	}

	// ==================== Widgets ====================

	@Test
	public function testAButtonsHoverAndClickPlayTheUiBankWithNoCode():Void {
		final m = manager();
		final screen = new SoundTestScreen(m.sm);
		final button = UIStandardMultiAnimButton.create(BuilderTestBase.builderFromSource(WIDGETS), "button", "Buy");
		screen.dispatchScreenEvent(UIHover(true), button);
		Assert.equals(1, m.log.plays("ui.hover").length, "the pointer came: ui.hover");
		screen.dispatchScreenEvent(UIHover(false), button);
		Assert.equals(1, m.log.plays().length, "leaving is silent");
		screen.dispatchScreenEvent(UIClick, button);
		Assert.equals(1, m.log.plays("ui.click").length);
		screen.dispatchScreenEvent(UIChangeValue(3), button);
		Assert.equals(1, m.log.plays("ui.change").length);
		screen.dispatchScreenEvent(UIChangeFloatValue(3), button);
		Assert.equals(1, m.log.plays("ui.change").length, "a slider's float beside its int: one sound");
		screen.dispatchScreenEvent(UIToggle(true), button);
		screen.dispatchScreenEvent(UIOpen, button);
		Assert.equals(3, m.log.plays().length, "toggle and open: the ui bank has neither, nothing plays");
		Assert.equals(7, screen.recordedEvents.length, "the screen still hears every event");
	}

	@Test
	public function testAWidgetsOwnSettingSaysItsSoundOrNone():Void {
		final m = manager();
		final screen = new SoundTestScreen(m.sm);
		final quiet = UIStandardMultiAnimButton.create(BuilderTestBase.builderFromSource(WIDGETS), "quiet", "Buy");
		screen.dispatchScreenEvent(UIClick, quiet);
		Assert.equals(0, m.log.plays().length, "sound.click => none");
		screen.dispatchScreenEvent(UIHover(true), quiet);
		Assert.equals(1, m.log.plays("fx.explosion").length, "sound.hover names another sound");
		Assert.equals(0, m.log.plays("ui.hover").length);
	}

	@Test
	public function testAnInteractivesMetadataSaysItsSound():Void {
		final m = manager();
		final screen = new SoundTestScreen(m.sm);
		final result = BuilderTestBase.builderFromSource(WIDGETS).buildWithParameters("panel", []);
		final wrapper = new UIInteractiveWrapper(result.interactives[0], null);
		final mock = new MockControllable();
		UITestHarness.simulateClick(wrapper, mock);
		Assert.isTrue(mock.recordedEvents.length > 0);
		for (e in mock.recordedEvents)
			screen.dispatchScreenEvent(e.event, wrapper);
		Assert.equals(1, m.log.plays("ui.change").length, "sound.click => \"ui.change\" in the interactive's metadata");
		Assert.equals(0, m.log.plays("ui.click").length);
	}

	// ==================== A jukebox's keys (hx-multianim request 44) ====================

	@Test
	public function testAWidgetsMusicClickPlaysCrossfadesAndStopsATrack():Void {
		final m = manager();
		final screen = new SoundTestScreen(m.sm);
		final builder = BuilderTestBase.builderFromSource(WIDGETS);
		final title = UIStandardMultiAnimButton.create(builder, "titleKey", "Title");
		final play = UIStandardMultiAnimButton.create(builder, "playKey", "Play");
		final before = m.sm.audio.history.length;

		screen.dispatchScreenEvent(UIClick, title);
		Assert.equals("music.title", m.sm.audio.musicPlaying, "the first key plays its track");
		Assert.equals(1, m.log.plays("music.title").length);
		Assert.equals(0, m.log.plays("ui.click").length, "a jukebox's key plays no ui.click");

		screen.dispatchScreenEvent(UIClick, play);
		Assert.equals("music.play", m.sm.audio.musicPlaying, "the second crossfades to its own");
		Assert.equals(1, m.log.stops("music.title").length, "the first fades out");
		Assert.floatEquals(Audio.MUSIC_CROSSFADE, m.log.stops("music.title")[0].fade);
		Assert.floatEquals(Audio.MUSIC_CROSSFADE, m.log.plays("music.play")[0].fade, "as it fades in");
		Assert.equals(1, m.log.plays("ui.change").length, "a key's own sound.click plays beside its track");

		screen.dispatchScreenEvent(UIClick, play);
		Assert.isNull(m.sm.audio.musicPlaying, "a click on the track that plays stops the music");
		Assert.equals(1, m.log.stops("music.play").length);

		final said = [for (l in m.sm.audio.history.slice(before)) if (l.kind == "music") (l.name + ' ' + l.detail)];
		Assert.equals(3, said.length, 'the history says each: $said');
		Assert.isTrue(StringTools.startsWith(said[0], "music.title crossfade"));
		Assert.isTrue(StringTools.startsWith(said[1], "music.play crossfade"));
		Assert.equals("music.play stopped", said[2]);
		Assert.equals(3, screen.recordedEvents.length, "the screen still hears every click");
	}

	@Test
	public function testAnInteractivesMusicClickIsAJukeboxKey():Void {
		final m = manager();
		final screen = new SoundTestScreen(m.sm);
		final result = BuilderTestBase.builderFromSource(WIDGETS).buildWithParameters("jukebox", []);
		final keys = [for (i in result.interactives) new UIInteractiveWrapper(i, null)];
		function click(i:Int):Void {
			final mock = new MockControllable();
			UITestHarness.simulateClick(keys[i], mock);
			for (e in mock.recordedEvents)
				screen.dispatchScreenEvent(e.event, keys[i]);
		}
		click(0);
		Assert.equals("music.title", m.sm.audio.musicPlaying);
		click(1);
		Assert.equals("music.play", m.sm.audio.musicPlaying, "crossfaded to the other key's track");
		click(1);
		Assert.isNull(m.sm.audio.musicPlaying, "and stopped by it again");
		click(0);
		Assert.equals("music.title", m.sm.audio.musicPlaying, "a key plays again after a stop");
		Assert.equals(0, m.log.plays("ui.click").length, "no ui.click from a jukebox's key");
		Assert.isFalse(m.sm.audio.toggleMusic("music.title"), "toggleMusic: the one heard stops");
		Assert.isTrue(m.sm.audio.toggleMusic("music.title"), "and plays again");
		Assert.isTrue(m.sm.audio.isMusicPlaying("music.title"));
		Assert.isFalse(m.sm.audio.isMusicPlaying("music.play"));
	}

	/** The pointer's events on a screen's key, as a mouse gives them, then a frame. */
	static function pointer(screen:SoundTestScreen, id:String, enter:Bool, click:Bool, leave:Bool, ?helper:UIRichInteractiveHelper):Void {
		final key = screen.getInteractive(id);
		Assert.notNull(key, 'no key $id');
		final mock = new MockControllable();
		if (enter)
			UITestHarness.simulateEnter(key, mock);
		if (click)
			UITestHarness.simulateClick(key, mock);
		if (leave)
			UITestHarness.simulateLeave(key, mock);
		for (e in mock.recordedEvents) {
			screen.dispatchScreenEvent(e.event, key);
			if (helper != null)
				helper.handleEvent(e.event);
		}
		screen.update(0);
	}

	static function status(result:BuilderResult):String {
		return result.getParameterValues().get("status");
	}

	@Test
	public function testAJukeboxKeyIsShownPressedWhileItsTrackPlays():Void {
		final m = manager();
		// a track that does not loop: it ends by itself
		m.sm.audio.addMusic("jingles", {bus: null, tracks: [{name: "win", file: "music/win.mp3", loop: false, line: 0}]});
		final screen = new SoundTestScreen(m.sm);
		final builder = BuilderTestBase.builderFromSource(KEYS);
		final title = builder.buildWithParameters("autoKey", ["track" => "music.title"], null, null, true);
		final play = builder.buildWithParameters("autoKey", ["track" => "music.play"], null, null, true);
		final win = builder.buildWithParameters("autoKey", ["track" => "jingles.win"], null, null, true);
		screen.addInteractives(title, "title");
		screen.addInteractives(play, "play");
		screen.addInteractives(win, "win");

		pointer(screen, "title.key", true, true, false);
		Assert.equals("music.title", m.sm.audio.musicPlaying);
		Assert.equals("pressed", status(title), "pressed while its track plays, the pointer still on it");
		Assert.isTrue(screen.isKeyHeld("title.key"));
		pointer(screen, "title.key", false, false, true);
		Assert.equals("pressed", status(title), "the pointer leaving leaves it pressed");

		pointer(screen, "play.key", true, true, true);
		Assert.equals("normal", status(title), "let go as another key's track takes over");
		Assert.isFalse(screen.isKeyHeld("title.key"));
		Assert.equals("pressed", status(play));

		pointer(screen, "win.key", true, true, true);
		Assert.equals("normal", status(play));
		Assert.equals("pressed", status(win));
		m.log.update(2.0);
		screen.update(0);
		Assert.equals("normal", status(win), "let go as its track ends (it does not loop)");

		m.sm.audio.playMusic("music.title");
		screen.update(0);
		Assert.equals("pressed", status(title), "pressed while its track plays, whoever started it");
		pointer(screen, "title.key", true, true, false);
		Assert.isNull(m.sm.audio.musicPlaying, "a click on it stops the music");
		Assert.equals("hover", status(title), "let go, the pointer on it");
		m.sm.audio.playMusic("music.title");
		screen.update(0);
		m.sm.audio.stopMusic();
		screen.update(0);
		Assert.equals("hover", status(title), "let go as the music stops");
	}

	@Test
	public function testAJukeboxKeyAGameBindsIsHeldToo():Void {
		final m = manager();
		final screen = new SoundTestScreen(m.sm);
		final builder = BuilderTestBase.builderFromSource(KEYS);
		final title = builder.buildWithParameters("boundKey", ["track" => "music.title"], null, null, true);
		final play = builder.buildWithParameters("boundKey", ["track" => "music.play"], null, null, true);
		screen.addInteractives(title, "title");
		screen.addInteractives(play, "play");
		// the game's own helper drives `bind`; the screen holds its key down all the same
		final helper = new UIRichInteractiveHelper(screen);
		helper.register(title, "title");

		pointer(screen, "title.key", true, true, true, helper);
		Assert.equals("pressed", status(title), "the helper's hover and normal show pressed while the track plays");
		pointer(screen, "title.key", true, false, true, helper);
		Assert.equals("pressed", status(title));

		m.sm.audio.playMusic("music.play");
		screen.update(0);
		Assert.equals("normal", status(title), "let go as another track takes over");
		Assert.equals("pressed", status(play), "a key no helper binds is shown pressed by the screen");
		m.sm.audio.stopMusic();
		screen.update(0);
		Assert.equals("normal", status(play));
	}

	@Test
	public function testAScreenWithNoManagerIsSilent():Void {
		final screen = new bh.test.UITestHarness.UITestScreen();
		final button = UIStandardMultiAnimButton.create(BuilderTestBase.builderFromSource(WIDGETS), "button", "Buy");
		screen.dispatchScreenEvent(UIClick, button);
		Assert.equals(1, screen.recordedEvents.length, "nothing to play through; the event still arrives");
	}

	// ==================== An .anim's sounds ====================

	static function createFrame(duration:Float):AnimationFrame {
		return new AnimationFrame(h2d.Tile.fromColor(0xFF0000, 16, 16), duration, 0, 0, 16, 16);
	}

	@Test
	public function testAStateMachinePlaysItsEventsSounds():Void {
		final log = new LogBackend();
		final audio = new Audio(log);
		audio.randomFunc = () -> 0.0;
		audio.addBank("fx", BuilderTestBase.builderFromSource('#fx sounds { shot { file: "sound/shot.wav" } }').buildSounds("fx"));
		final sm = new AnimationSM(new Map(), true);
		sm.sounds = ["fire" => "fx.shot"];
		sm.audio = audio;
		sm.addAnimationState("fire", [Frame(createFrame(0.001)), Event(Trigger("fire")), Event(Trigger("flash")), Frame(createFrame(0.1))], 0, new Map());
		var heard = 0;
		sm.onAnimationEvent = e -> heard++;
		sm.play("fire");
		sm.update(0.01);
		Assert.equals(2, heard, "the game's handler hears both events");
		Assert.equals(1, log.plays("fx.shot").length, "fire plays its sound");
		Assert.equals(1, log.plays().length, "flash has none");
	}

	@Test
	public function testTheAnimFilesSoundsBlockIsParsed():Void {
		final loader = bh.test.TestResourceLoader.createLoader();
		final src = 'sheet: "crew2"\nfps: 10\nsounds {\n\tfire: "fx.shot"\n\tstep: "fx.step"\n}\nanimation idle { playlist { sheet: "idle" frames: 0..1 } }\n';
		var parsed:Null<bh.stateanim.AnimParser.AnimParserResult> = null;
		var error = "";
		try {
			parsed = bh.stateanim.AnimParser.parseString(src, "snd-test.anim", loader);
		} catch (e:Dynamic) {
			error = Std.string(e);
		}
		if (parsed != null) {
			Assert.equals("fx.shot", parsed.sounds.get("fire"));
			Assert.equals("fx.step", parsed.sounds.get("step"));
		} else {
			// the sheet or its frames are not in the test resources: the block itself still parsed
			Assert.isTrue(error.indexOf("sounds") < 0, 'the error is about the sheet, not the sounds block: $error');
		}
		var said = "";
		try {
			bh.stateanim.AnimParser.parseString('sheet: "crew2"\nsounds { fire: "a"  fire: "b" }\n', "twice.anim", loader);
		} catch (e:Dynamic) {
			said = Std.string(e);
		}
		Assert.isTrue(said.indexOf("twice") >= 0, 'an event twice: $said');
	}

	// ==================== A sound held by a sprite ====================

	@Test
	public function testAStateMachineHoldsASoundWhileItsAnimationPlays():Void {
		final log = new LogBackend();
		final audio = new Audio(log);
		audio.randomFunc = () -> 0.0;
		audio.addBank("eng", BuilderTestBase.builderFromSource('#eng sounds { hum { file: "sound/hum.wav", loop: yes } }').buildSounds("eng"));
		final sm = new AnimationSM(new Map(), true);
		sm.holds = ["thrust" => "eng.hum"];
		sm.audio = audio;
		sm.addAnimationState("thrust", [Frame(createFrame(0.1))], 0, new Map());
		sm.addAnimationState("idle", [Frame(createFrame(0.1))], 0, new Map());
		final stage = bh.test.VisualTestBase.appInstance.s2d;
		stage.addChild(sm);

		sm.play("thrust");
		Assert.equals(1, log.plays("eng.hum").length, "held as the animation starts");
		Assert.isTrue(log.plays("eng.hum")[0].loop);
		Assert.notNull(sm.heldSound);
		Assert.equals("eng.hum", sm.heldSound.name);
		sm.play("thrust");
		Assert.equals(1, log.plays("eng.hum").length, "the same animation again keeps the hold");
		Assert.equals(0, log.stops().length);
		sm.play("idle");
		Assert.equals(1, log.stops("eng.hum").length, "let go as another animation starts");
		Assert.isNull(sm.heldSound);
		sm.play("thrust");
		Assert.equals(2, log.plays("eng.hum").length);
		sm.remove();
		Assert.equals(2, log.stops("eng.hum").length, "let go as the sprite leaves the scene");
		stage.addChild(sm);
		Assert.equals(3, log.plays("eng.hum").length, "held again as it comes back, still on the animation");
		sm.remove();
		Assert.equals(3, log.stops("eng.hum").length);
	}

	@Test
	public function testAHeldSoundWaitsForTheSpriteToBeInTheScene():Void {
		final log = new LogBackend();
		final audio = new Audio(log);
		audio.randomFunc = () -> 0.0;
		audio.addBank("eng", BuilderTestBase.builderFromSource('#eng sounds { hum { file: "sound/hum.wav", loop: yes } }').buildSounds("eng"));
		final sm = new AnimationSM(new Map(), true);
		sm.holds = ["thrust" => "eng.hum"];
		sm.audio = audio;
		sm.addAnimationState("thrust", [Frame(createFrame(0.1))], 0, new Map());

		sm.play("thrust");
		Assert.equals(0, log.plays("eng.hum").length, "a sprite out of the scene holds nothing: no removal would ever stop it");
		final stage = bh.test.VisualTestBase.appInstance.s2d;
		stage.addChild(sm);
		Assert.equals(1, log.plays("eng.hum").length, "held as the sprite comes into the scene");
		sm.remove();
		Assert.equals(1, log.stops("eng.hum").length);
	}

	@Test
	public function testAnExtraPointOfAnAnimFilePlaysNoneOfItsSounds():Void {
		final log = new LogBackend();
		final audio = new Audio(log);
		audio.randomFunc = () -> 0.0;
		audio.addBank("fx", BuilderTestBase.builderFromSource('#fx sounds { shot { file: "sound/shot.wav" } }').buildSounds("fx"));
		audio.addBank("eng", BuilderTestBase.builderFromSource('#eng sounds { hum { file: "sound/hum.wav", loop: yes } }').buildSounds("eng"));
		final loader = bh.test.TestResourceLoader.createLoader();
		loader.audio = audio;
		// An animation that opens on a sound event and holds a looping sound
		final anim = 'sheet: crew2\nallowedExtraPoints: [muzzle]\ncenter: 32, 48\nfps: 4\n'
			+ 'sounds {\n\tfire: "fx.shot"\n\thold idle: "eng.hum"\n}\n'
			+ 'animation idle {\n\tloop: yes\n\tplaylist {\n\t\tevent fire\n\t\tsheet: marine_l_idle\n\t}\n\textrapoints { muzzle: 7, -9 }\n}\n';
		loader.loadAnimSMImpl = filename -> bh.stateanim.AnimParser.parseString(anim, filename, loader);
		final source = "version: 1.0\n#marker programmable() {\n\tbitmap(generated(color(2, 2, #ffffff))): extraPoint(\"held.anim\", \"idle\", \"muzzle\")\n}\n";
		final builder = bh.multianim.MultiAnimBuilder.load(byte.ByteData.ofString(source), loader, "extra-point-sounds");

		final result = builder.buildWithParameters("marker", []);
		Assert.notNull(result.object);
		Assert.equals(0, log.plays().length, "reading where a point is plays nothing: no event sound, no held loop nobody can stop");
	}

	@Test
	public function testTheAnimFilesHoldIsParsed():Void {
		final src = 'sheet: "crew2"\nfps: 10\nsounds {\n\tfire: "fx.shot"\n\thold idle: "eng.hum"\n}\nanimation idle { playlist { sheet: "idle" frames: 0..1 } }\n';
		final parsed = bh.stateanim.AnimParser.parseString(src, "hold-test.anim", null);
		Assert.equals("fx.shot", parsed.sounds.get("fire"));
		Assert.equals("eng.hum", parsed.holds.get("idle"));
		Assert.equals("eng.hum", parsed.loaded().holds.get("idle"));

		function refused(src:String, why:String, says:String):Void {
			var said = "";
			try {
				bh.stateanim.AnimParser.parseString(src, "hold-refused.anim", null);
			} catch (e:Dynamic) {
				said = Std.string(e);
			}
			Assert.isTrue(said.indexOf(says) >= 0, '$why: the error says "$says": $said');
		}
		refused('sheet: "crew2"\nfps: 10\nsounds { hold walk: "eng.hum" }\nanimation idle { playlist { sheet: "idle" frames: 0..1 } }\n',
			"a hold on an animation the file has not", "walk");
		refused('sheet: "crew2"\nfps: 10\nsounds { hold idle: "a"  hold idle: "b" }\nanimation idle { playlist { sheet: "idle" frames: 0..1 } }\n',
			"an animation held twice", "twice");
		refused('sheet: "crew2"\nfps: 10\nsounds { hold idle: 42 }\nanimation idle { playlist { sheet: "idle" frames: 0..1 } }\n',
			"a sound's name not in quotes", "quotes");
	}

	// ==================== Ambience by screen ====================

	@Test
	public function testAmbienceFollowsTheScreens():Void {
		final m = manager();
		final hangar = new SoundTestScreen(m.sm);
		hangar.screenAmbience = "amb.hum";
		final bay = new SoundTestScreen(m.sm);
		bay.screenAmbience = "amb.hum";
		final bridge = new SoundTestScreen(m.sm);
		bridge.screenAmbience = "amb.wind";
		final silent = new SoundTestScreen(m.sm);
		final quiet = new SoundTestScreen(m.sm);
		quiet.screenAmbience = "none";
		m.sm.addScreen("hangar", hangar);
		m.sm.addScreen("bay", bay);
		m.sm.addScreen("bridge", bridge);
		m.sm.addScreen("silent", silent);
		m.sm.addScreen("quiet", quiet);

		m.sm.switchTo(hangar);
		Assert.equals("amb.hum", m.sm.audio.ambiencePlaying);
		Assert.equals(1, m.log.plays("amb.hum").length);
		Assert.isTrue(m.log.plays("amb.hum")[0].loop);
		Assert.equals("sfx", m.log.plays("amb.hum")[0].bus, "a sound's bus, not the music's");

		m.sm.switchTo(bay);
		Assert.equals(1, m.log.plays("amb.hum").length, "the same ambience plays on");
		Assert.equals(0, m.log.stops().length);

		m.sm.switchTo(bridge);
		Assert.equals(1, m.log.stops("amb.hum").length, "another: the hum stops");
		Assert.equals(1, m.log.plays("amb.wind").length);

		m.sm.switchTo(silent);
		Assert.equals("amb.wind", m.sm.audio.ambiencePlaying, "a screen that says nothing keeps what plays");

		m.sm.switchTo(quiet);
		Assert.isNull(m.sm.audio.ambiencePlaying, "none stops it");
		Assert.equals(1, m.log.stops("amb.wind").length);
	}

	@Test
	public function testADialogKeepsItsCallersAmbience():Void {
		final m = manager();
		final hangar = new SoundTestScreen(m.sm);
		hangar.screenAmbience = "amb.hum";
		final dialog = new SoundTestScreen(m.sm);
		m.sm.addScreen("hangar", hangar);
		m.sm.addScreen("dialog", dialog);
		m.sm.switchTo(hangar);
		m.sm.modalDialog(dialog, hangar, "options");
		Assert.equals("amb.hum", m.sm.audio.ambiencePlaying, "the caller's ambience plays on");
		Assert.equals(1, m.log.plays("amb.hum").length);
		Assert.equals(0, m.log.stops().length);
		m.sm.closeDialogWithTransition();
		Assert.equals("amb.hum", m.sm.audio.ambiencePlaying);
		Assert.equals(1, m.log.plays("amb.hum").length);
	}

	@Test
	public function testAScreenReadsItsAmbienceFromItsSettings():Void {
		final m = manager();
		final screen = new SoundTestScreen(m.sm);
		Assert.isNull(screen.screenAmbience);
		screen.addBuilderResult(BuilderTestBase.builderFromSource(WIDGETS).buildWithParameters("hangar", []));
		Assert.equals("amb.hum", screen.screenAmbience, "settings { ambience => \"amb.hum\" }");
		Assert.isNull(screen.screenMusic, "says nothing of music");
	}

	// ==================== Music by screen ====================

	@Test
	public function testMusicFollowsTheScreensAndCrossfades():Void {
		final m = manager();
		final menu = new SoundTestScreen(m.sm);
		menu.screenMusic = "music.title";
		final play = new SoundTestScreen(m.sm);
		play.screenMusic = "music.play";
		final silent = new SoundTestScreen(m.sm);
		final quiet = new SoundTestScreen(m.sm);
		quiet.screenMusic = "none";
		m.sm.addScreen("menu", menu);
		m.sm.addScreen("play", play);
		m.sm.addScreen("silent", silent);
		m.sm.addScreen("quiet", quiet);

		m.sm.switchTo(menu);
		Assert.equals("music.title", m.sm.audio.musicPlaying);
		var plays = m.log.plays("music.title");
		Assert.equals(1, plays.length);
		Assert.equals("music/title.mp3", plays[0].path);
		Assert.equals("music", plays[0].bus, "the music bus");
		Assert.floatEquals(Audio.MUSIC_CROSSFADE, plays[0].fade, "faded in");

		m.sm.switchTo(play);
		Assert.equals("music.play", m.sm.audio.musicPlaying);
		Assert.equals(1, m.log.stops("music.title").length, "the title fades out");
		Assert.floatEquals(Audio.MUSIC_CROSSFADE, m.log.stops("music.title")[0].fade);
		Assert.equals(1, m.log.plays("music.play").length);

		m.sm.switchTo(silent);
		Assert.equals("music.play", m.sm.audio.musicPlaying, "a screen that says nothing keeps what plays");
		Assert.equals(1, m.log.stops().length);

		m.sm.switchTo(play);
		Assert.equals(1, m.log.plays("music.play").length, "the same track plays on");

		m.sm.switchTo(quiet);
		Assert.isNull(m.sm.audio.musicPlaying, "none stops it");
		Assert.equals(1, m.log.stops("music.play").length);
	}

	@Test
	public function testADialogDucksTheMusicAndKeepsItsCallers():Void {
		final m = manager();
		final menu = new SoundTestScreen(m.sm);
		menu.screenMusic = "music.title";
		final dialog = new SoundTestScreen(m.sm);
		m.sm.addScreen("menu", menu);
		m.sm.addScreen("dialog", dialog);
		m.sm.switchTo(menu);
		Assert.isFalse(m.sm.audio.isSnapshotOn("dialog"));
		m.sm.modalDialog(dialog, menu, "options");
		Assert.isTrue(m.sm.audio.isSnapshotOn("dialog"), "the dialog snapshot is on under a dialog");
		Assert.equals("music.title", m.sm.audio.musicPlaying, "the caller's music plays on");
		Assert.equals(1, m.log.plays("music.title").length);
		m.sm.closeDialogWithTransition();
		Assert.isFalse(m.sm.audio.isSnapshotOn("dialog"), "and off after it");
		Assert.equals("music.title", m.sm.audio.musicPlaying);
	}

	@Test
	public function testAScreenReadsItsMusicFromItsSettings():Void {
		final m = manager();
		final screen = new SoundTestScreen(m.sm);
		Assert.isNull(screen.screenMusic);
		screen.addBuilderResult(BuilderTestBase.builderFromSource(WIDGETS).buildWithParameters("menu", []));
		Assert.equals("music.play", screen.screenMusic, "settings { music => \"music.play\" }");
		screen.addBuilderResult(BuilderTestBase.builderFromSource(WIDGETS).buildWithParameters("button", ["buttonText" => "x"]));
		Assert.equals("music.play", screen.screenMusic, "the first that says it");
	}

	@Test
	public function testAScreenMayNameItsOwnControlsMusicSoundAndVolume():Void {
		final m = manager();
		final builder = BuilderTestBase.builderFromSource(WIDGETS);
		final screen = new SoundControlsScreen(m.sm);
		screen.music = UIStandardMultiAnimButton.create(builder, "button", "Music");
		screen.addBuilderResult(builder.buildWithParameters("menu", []));
		m.sm.addScreen("options", screen);
		m.sm.switchTo(screen);
		Assert.notNull(screen.music, "the screen's own field holds its control");
		Assert.equals("music.play", m.sm.audio.musicPlaying, "settings { music => } still gives the screen its music");
	}

	@Test
	public function testAnUnknownTrackIsAnError():Void {
		final m = manager();
		var said = "";
		try {
			m.sm.audio.playMusic("music.credits");
		} catch (e:String) {
			said = e;
		}
		Assert.isTrue(said.indexOf("music.play, music.title") >= 0, said);
		Assert.same(["music.play", "music.title"], m.sm.audio.trackNames());
	}

	@Test
	public function testTheHistoryKeepsWhatHappened():Void {
		final m = manager();
		final audio = m.sm.audio;
		final before = audio.history.length;
		audio.play("ui.click");
		audio.setVca("Music", 0.5);
		audio.snapshot("dialog", true);
		audio.playMusic("music.title");
		audio.stop("ui.click");
		final lines = audio.history.slice(before);
		Assert.same(["play", "vca", "snapshot", "music", "stop"], [for (l in lines) l.kind]);
		Assert.equals("ui.click", lines[0].name);
		Assert.equals("sound/click.wav", lines[0].detail);
		Assert.equals("0.5", lines[1].detail);
		Assert.equals("on", lines[2].detail);
		Assert.isTrue(lines[4].id > lines[0].id, "ids grow");
		Assert.equals(lines.length, audio.historySince(lines[0].id - 1).length);
		Assert.equals(0, audio.historySince(lines[4].id).length);
	}

	@Test
	public function testStopAllWritesAHistoryLine():Void {
		final m = manager();
		final audio = m.sm.audio;
		audio.play("ui.click");
		audio.play("ui.hover");
		final before = audio.history.length;
		Assert.equals(2, audio.stopAll());
		final lines = audio.history.slice(before);
		Assert.equals(1, lines.length, "one line for the lot");
		Assert.equals("stop", lines[0].kind);
		Assert.equals("*", lines[0].name);
		Assert.equals("2", lines[0].detail);
		Assert.equals(0, audio.stopAll(), "nothing alive");
		Assert.equals(before + 1, audio.history.length, "stopping nothing writes nothing");
	}

	#if MULTIANIM_DEV
	@Test
	public function testTheDevBridgeSeesAndSetsTheSound():Void {
		final m = manager();
		final bridge = new bh.multianim.dev.DevBridge(m.sm, 0);
		@:privateAccess {
			final state:Dynamic = bridge.dispatch("audio_state", {});
			final banks:Array<String> = state.banks;
			banks.sort(Reflect.compare);
			Assert.same(["amb", "fx", "ui"], banks);
			Assert.isTrue((state.sounds : Array<String>).contains("ui.click"));
			Assert.equals(3, (state.mix.buses : Array<Dynamic>).length);
			Assert.same(["music.play", "music.title"], state.tracks);
			Assert.isNull(state.music);
			Assert.equals("bh.audio.LogBackend", state.backend);

			final heard:Array<Dynamic> = [];
			bridge.registerListeners();
			m.sm.audio.onHistory = e -> heard.push(e);
			final done:Dynamic = bridge.dispatch("audio_set", {play: "ui.click", vca: "Music", value: 0.25, snapshot: "dialog", on: true, music: "music.title", ambience: "amb.hum"});
			Assert.equals(5, (done.done : Array<String>).length);
			Assert.equals(1, m.log.plays("ui.click").length);
			Assert.floatEquals(0.25, m.sm.audio.getVca("Music"));
			Assert.isTrue(m.sm.audio.isSnapshotOn("dialog"));
			Assert.equals("music.title", m.sm.audio.musicPlaying);
			Assert.equals("amb.hum", m.sm.audio.ambiencePlaying);
			Assert.equals(6, heard.length, "every line of the history is told (the ambience's play and its own line)");
			final after:Dynamic = bridge.dispatch("audio_state", {});
			Assert.equals("amb.hum", after.ambience);

			final log:Dynamic = bridge.dispatch("audio_log", {since: 0});
			final entries:Array<Dynamic> = log.entries;
			Assert.isTrue(entries.length >= 4);
			final later:Dynamic = bridge.dispatch("audio_log", {since: entries[entries.length - 1].id});
			Assert.equals(0, (later.entries : Array<Dynamic>).length);

			var threw = false;
			try {
				bridge.dispatch("audio_set", {});
			} catch (e:Dynamic) {
				threw = true;
			}
			Assert.isTrue(threw, "nothing to do is an error");
			bridge.unregisterListeners();
		}
	}

	@Test
	public function testTheDevBridgeShowsEachPlaysPan():Void {
		final m = manager();
		final bridge = new bh.multianim.dev.DevBridge(m.sm, 0);
		final click = m.sm.audio.play("ui.click");
		click.setPan(-0.25);
		@:privateAccess {
			final state:Dynamic = bridge.dispatch("audio_state", {});
			final listed:Array<Dynamic> = state.instances;
			final shown:Dynamic = Lambda.find(listed, (i:Dynamic) -> i.name == "ui.click");
			Assert.notNull(shown, "the play is listed");
			if (shown != null)
				Assert.floatEquals(-0.25, shown.pan, "with its pan");
		}
	}
	#end
}

private class SoundTestScreen extends UIScreenBase {
	public var recordedEvents:Array<UIScreenEvent> = [];

	public function new(sm:ScreenManager) {
		super(sm);
	}

	public function load():Void {}

	public function onScreenEvent(event:UIScreenEvent, source:Null<UIElement>):Void {
		recordedEvents.push(event);
	}
}

/** A screen whose controls are named after what they do, as `macroBuildWithParameters` keys them. */
private class SoundControlsScreen extends UIScreenBase {
	public var music:Null<UIStandardMultiAnimButton> = null;
	public var sound:Null<UIStandardMultiAnimButton> = null;
	public var volume:Null<UIStandardMultiAnimButton> = null;

	public function new(sm:ScreenManager) {
		super(sm);
	}

	public function load():Void {}

	public function onScreenEvent(event:UIScreenEvent, source:Null<UIElement>):Void {}
}
