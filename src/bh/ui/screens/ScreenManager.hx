package bh.ui.screens;

import hxd.fs.BytesFileSystem.BytesFileEntry;
import hxd.res.Resource;
import bh.multianim.MultiAnimBuilder;
import bh.base.ParseError;
import bh.multianim.BuilderError;
import bh.stateanim.AnimParser;
import bh.ui.controllers.UIController;
import bh.ui.screens.UIScreen;
import bh.base.HeapsUtils.solidBitmap;
import bh.base.ResourceLoader;
import bh.base.TweenManager;
import bh.base.TweenManager.TweenProperty;
import bh.ui.screens.ScreenTransition;
import bh.ui.screens.UIScreen.ModalOverlayConfig;
import bh.multianim.MultiAnimParser.EasingType;
import byte.ByteData;
import haxe.io.Bytes;
#if js
import haxe.Http;
#end

using bh.base.Atlas2;

#if js
@:native("FileLoader")
extern class FileLoader {
	public static function load(url:String):js.lib.ArrayBuffer;
}
#end

/** Global scene layer indices for ScreenManager. All values must satisfy content < master < overlay < dialog. */
typedef SceneLayerConfig = {
	/** Main game screen layer (default 2). */
	var ?content:Int;
	/** Persistent overlay screen layer, e.g. top bar (default 4). */
	var ?master:Int;
	/** Modal darkening overlay layer (default 5). */
	var ?overlay:Int;
	/** Modal dialog screen layer (default 6). */
	var ?dialog:Int;
}

private enum ScreenManagerMode {
	None;
	Single(single:UIScreen);
	MasterAndSingle(master:UIScreen, single:UIScreen);
	Dialog(dialog:UIScreen, caller:UIScreen, previousMode:ScreenManagerMode, dialogName:String);
}

/** Event payload for screen mode changes. */
typedef ScreenChangeEvent = {
	/** "switch", "dialog_open", or "dialog_close" */
	action:String,
	/** New mode string ("none", "single", "masterAndSingle", "dialog:<name>") */
	mode:String,
	/** Previous mode string */
	previousMode:String,
	/** Screen names entering the scene */
	entering:Array<String>,
	/** Screen names leaving the scene */
	leaving:Array<String>,
	/** Dialog name (for dialog_open/dialog_close), null otherwise */
	dialogName:Null<String>,
}

typedef ScreenChangeListener = (event:ScreenChangeEvent) -> Void;

/** What `ScreenManager.showing()` reports. Fields are null when that part is not showing. */
typedef ScreensShowing = {
	/** The main screen: the `Single` screen, or the single of `MasterAndSingle` — also while a dialog is open over it. */
	base:Null<UIScreen>,
	/** The master of `MasterAndSingle` — also while a dialog is open over it. */
	master:Null<UIScreen>,
	/** The open dialog (the top one when a dialog was opened over another). */
	dialog:Null<UIScreen>,
	/** The open dialog's name, as passed to `modalDialog`. */
	dialogName:Null<String>,
}

@:nullSafety
@:allow(bh.ui.screens.UIScreen)
@:allow(bh.ui.ControllerEventHandler)
@:allow(bh.multianim.dev.DevBridge)
class ScreenManager {
	/** The loader every `.manim` and `.anim` is loaded through: a game makes an `.anim`'s state machine with `loader.createAnimSM(file, selector)`. */
	public final loader:CachingResourceLoader;
	final handler:ControllerEventHandler;
	var mode:ScreenManagerMode = None;
	var activeScreens(default, null):Array<UIScreen> = [];
	var activeScreenControllers:Array<UIScreen> = [];
	final window:hxd.Window;
	final app:hxd.App;
	final configuredScreens:Map<String, UIScreen> = [];
	final failedScreens:Map<String, String> = [];
	var builders:Map<hxd.res.Resource, MultiAnimBuilder> = [];
	/** The imported files whose cursor and audio blocks are taken (`takeFileBlocks`). */
	final importsTaken:Array<MultiAnimBuilder> = [];
	// The files this manager watches for hot reload (dispose stops watching them)
	final watchedResources:Array<hxd.res.Resource> = [];
	public var tweens(default, null):TweenManager = new TweenManager();
	/** Paused or not, and how fast the game runs: the DevBridge's pause sets it, a game's own pause
	 *  and slow motion set it, and services (sound) listen. A signal only; nothing here stops for it. */
	public var clock(default, null):bh.base.Clock = new bh.base.Clock();
	/** The game's sounds, played by name (`audio.play("ui.click")`) from the `sounds` blocks of the
	 *  files loaded here, through Heaps unless `audio.backend` is swapped (a `LogBackend` for tests). */
	public var audio(default, null):bh.audio.Audio;
	var screenChangeListeners:Array<ScreenChangeListener> = [];
	public var isTransitioning(default, null):Bool = false;
	var transitionCleanup:Null<Void -> Void> = null;
	/** Bumped when an animated transition starts and when finalizeTransition ends one: the onComplete
	 *  of an ended transition must not run the cleanup of the transition that replaced it. */
	var transitionSerial:Int = 0;
	/** The running transition's tweens and the `generation` each had when started (a finished
	 *  tween goes back to the pool), so finalizeTransition can jump them to their end. */
	final transitionTweens:Array<Tween> = [];
	final transitionTweenGenerations:Array<Int> = [];
	var modalOverlay:Null<h2d.Bitmap> = null;
	var modalOverlayTargetAlpha:Float = 0.0;
	var modalOverlayBlurTargets:Array<{root:h2d.Object, saved:Null<h2d.filter.Filter>}> = [];
	/** The shader over the whole stage, or none: `setStageShader`. */
	public var stageShader(default, null):Null<h2d.filter.Filter> = null;
	/** The shader a screen that says none of its own shows under (`UIScreenBase.screenShader`). */
	public var defaultScreenShader:Null<h2d.filter.Filter> = null;
	/** Seconds one screen's shader gives way to the next's in. */
	public var screenShaderFade:Float = 0.25;
	/** Set once a screen or the default has said a shader: from then on every mode change puts the
	 *  screens' own on, none included. Before, the stage's shader is left to the game. */
	var screenShadersUsed = false;
	var stageFade:Null<bh.base.filters.StageFade> = null;
	var stageFadeLeft:Float = 0;
	var stageFadeLength:Float = 0;
	final sceneLayers:{content:Int, master:Int, overlay:Int, dialog:Int};
	#if MULTIANIM_DEV
	var hotReloadRegistry:bh.multianim.dev.HotReload.ReloadableRegistry = new bh.multianim.dev.HotReload.ReloadableRegistry();
	var fileChangeDetector:bh.multianim.dev.HotReload.FileChangeDetector = new bh.multianim.dev.HotReload.FileChangeDetector();
	var reloadListeners:Array<bh.multianim.dev.HotReload.ReloadListener> = [];
	var builderConsumers:Array<bh.multianim.dev.HotReload.IBuilderConsumer> = [];
	var screenSourceMap:Map<String, Array<UIScreen>> = []; // resource path → screens that loaded it
	var currentlyLoadingScreen:Null<UIScreen> = null;
	public var devBridge(default, null):Null<bh.multianim.dev.DevBridge> = null;
	#end

	public function new(app:hxd.App, ?loader, ?sceneLayerConfig:SceneLayerConfig) {
		this.app = app;
		this.loader = loader ?? createLoader();
		this.audio = new bh.audio.Audio(new bh.audio.HeapsBackend(this.loader));
		this.audio.clock = clock;
		// an .anim's sounds { } play through it, as the loader makes the state machines
		this.loader.audio = this.audio;
		this.window = hxd.Window.getInstance();
		final sl = sceneLayerConfig;
		final content = sl?.content ?? 2;
		final master = sl?.master ?? 4;
		final overlay = sl?.overlay ?? 5;
		final dialog = sl?.dialog ?? 6;
		if (!(content < master && master < overlay && overlay < dialog))
			throw 'SceneLayerConfig: must satisfy content($content) < master($master) < overlay($overlay) < dialog($dialog)';
		this.sceneLayers = {content: content, master: master, overlay: overlay, dialog: dialog};
		this.handler = new ControllerEventHandler(app.s2d, window, this);
		#if MULTIANIM_DEV
		this.loader.hotReloadRegistry = hotReloadRegistry;
		this.loader.fileChangeDetector = fileChangeDetector;
		this.onReload = (?resource) -> {
			hotReload(resource);
		};
		this.devBridge = new bh.multianim.dev.DevBridge(this);
		if (bh.multianim.dev.DevBridge.autoStart) this.devBridge.start();
		#end
	}

	/** Done with this manager: it no longer hears the window's input nor watches its files for hot
	 *  reload, its stage shader comes off the stage (a filter the game put there since is left) and, in
	 *  a dev build, its DevBridge stops. Screens, sound and tweens are left as they are. */
	public function dispose():Void {
		handler.dispose();
		takeStageShaderOff();
		// A disposed manager reloads nothing: the files it watched are watched no more
		for (resource in watchedResources)
			resource.watch(null);
		watchedResources.resize(0);
		#if MULTIANIM_DEV
		final bridge = devBridge;
		if (bridge != null) {
			bridge.stop();
			devBridge = null;
		}
		#end
	}

	public var sceneWidth(get, never):Float;
	public var sceneHeight(get, never):Float;

	function get_sceneWidth():Float {
		return app.s2d.width;
	}

	function get_sceneHeight():Float {
		return app.s2d.height;
	}

	function modeToString(m:ScreenManagerMode):String {
		return switch m {
			case None: "none";
			case Single(_): "single";
			case MasterAndSingle(_, _): "masterAndSingle";
			case Dialog(_, _, _, dialogName): 'dialog:$dialogName';
		};
	}

	function resolveScreenName(s:UIScreen):String {
		for (name => screen in configuredScreens) {
			if (screen == s) return name;
		}
		return "unknown";
	}

	public function addScreenChangeListener(listener:ScreenChangeListener):Void {
		screenChangeListeners.push(listener);
	}

	public function removeScreenChangeListener(listener:ScreenChangeListener):Void {
		screenChangeListeners.remove(listener);
	}

	/** The music of a mode: a dialog's own, else its caller's; a master-and-single's single's, else
	 *  the master's. Null when no screen says. */
	/** What the screens of a mode say (`of` a screen's `screenMusic` or `screenAmbience`): a dialog's
	 *  own, else its caller's; a single's, else the master's; null when none says anything. */
	function screenAudioFor(screenMode:ScreenManagerMode, of:UIScreenBase->Null<String>):Null<String> {
		function say(screen:UIScreen):Null<String>
			return Std.isOfType(screen, UIScreenBase) ? of(cast(screen, UIScreenBase)) : null;
		return switch screenMode {
			case None: null;
			case Single(single): say(single);
			case MasterAndSingle(master, single): say(single) ?? say(master);
			case Dialog(dialog, _, previousMode, _): say(dialog) ?? screenAudioFor(previousMode, of);
		};
	}

	function musicFor(screenMode:ScreenManagerMode):Null<String> {
		return screenAudioFor(screenMode, s -> s.screenMusic);
	}

	function ambienceFor(screenMode:ScreenManagerMode):Null<String> {
		return screenAudioFor(screenMode, s -> s.screenAmbience);
	}

	/** As the mode changes: the `dialog` snapshot on under a dialog and off after it, the music the
	 *  screens say crossfaded to, and the ambience they say held ("none" stops either; no word keeps
	 *  what plays). */
	function applyScreenAudio(newMode:ScreenManagerMode):Void {
		if (audio.hasSnapshot(bh.audio.Audio.DIALOG_SNAPSHOT))
			audio.snapshot(bh.audio.Audio.DIALOG_SNAPSHOT, newMode.match(Dialog(_, _, _, _)));
		final music = musicFor(newMode);
		if (music == "none")
			audio.stopMusic();
		else if (music != null)
			audio.playMusic(music);
		final ambience = ambienceFor(newMode);
		if (ambience == "none")
			audio.stopAmbience();
		else if (ambience != null)
			audio.playAmbience(ambience);
	}

	/** The shader a mode is shown under: a dialog its caller's, a master-and-single the single's, a
	 *  screen its own, else the default; none for a screen that says it is off. */
	function screenShaderFor(screenMode:ScreenManagerMode):Null<h2d.filter.Filter> {
		function of(screen:UIScreen):Null<h2d.filter.Filter> {
			if (!Std.isOfType(screen, UIScreenBase))
				return defaultScreenShader;
			final base:UIScreenBase = cast screen;
			if (base.screenShaderOff)
				return null;
			return base.screenShader ?? defaultScreenShader;
		}
		return switch screenMode {
			case None: null;
			case Single(single): of(single);
			case MasterAndSingle(_, single): of(single);
			case Dialog(_, _, previousMode, _): screenShaderFor(previousMode);
		};
	}

	/** As the mode changes: the screens' shader put on over the stage, crossfaded from the one before. */
	function applyScreenShader(newMode:ScreenManagerMode):Void {
		final wanted = screenShaderFor(newMode);
		if (!screenShadersUsed) {
			if (wanted == null && !hasScreenShaders(newMode))
				return;
			screenShadersUsed = true;
		}
		if (wanted != stageShader)
			setStageShader(wanted, screenShaderFade);
	}

	function hasScreenShaders(screenMode:ScreenManagerMode):Bool {
		if (defaultScreenShader != null)
			return true;
		return switch screenMode {
			case Single(s) | MasterAndSingle(_, s): Std.isOfType(s, UIScreenBase) && (cast(s, UIScreenBase).screenShader != null
					|| cast(s, UIScreenBase).screenShaderOff);
			case Dialog(_, _, previousMode, _): hasScreenShaders(previousMode);
			case None: false;
		};
	}

	function notifyScreenChange(previousMode:ScreenManagerMode, newMode:ScreenManagerMode,
			entering:Null<Array<UIScreen>>, leaving:Null<Array<UIScreen>>):Void {
		applyScreenAudio(newMode);
		applyScreenShader(newMode);
		if (screenChangeListeners.length == 0) return;
		var action = switch newMode {
			case Dialog(_, _, _, _): "dialog_open";
			case _ if (previousMode.match(Dialog(_, _, _, _))): "dialog_close";
			default: "switch";
		};
		var event:ScreenChangeEvent = {
			action: action,
			mode: modeToString(newMode),
			previousMode: modeToString(previousMode),
			entering: entering != null ? [for (s in entering) resolveScreenName(s)] : [],
			leaving: leaving != null ? [for (s in leaving) resolveScreenName(s)] : [],
			dialogName: switch newMode {
				case Dialog(_, _, _, name): name;
				default: switch previousMode {
					case Dialog(_, _, _, name): name;
					default: null;
				};
			},
		};
		for (listener in screenChangeListeners) listener(event);
	}

	static function createLoader() {
		final loader = new bh.base.ResourceLoader.CachingResourceLoader();

		loader.loadSheet2Impl = sheetName -> {
			#if hl
			return hxd.Res.load('$sheetName.atlas2').toAtlas2();
			#elseif js
			var resourceName = '$sheetName.atlas2';
			if (hxd.Res.loader.exists(resourceName)) {
				return hxd.Res.load(resourceName).toAtlas2();
			} else {
				var bytes = FileLoader.load(resourceName);
				var resource = hxd.res.Any.fromBytes(resourceName, Bytes.ofData(bytes));
				return resource.toAtlas2();
			}
			#else
			throw 'loadSheet2Impl not implemented for this target';
			#end
		};

		loader.loadSheetImpl = sheetName -> {
			#if hl
			return hxd.Res.loader.loadCache('$sheetName.atlas', hxd.res.Atlas);
			#elseif js
			var resourceName = '$sheetName.atlas';
			if (hxd.Res.loader.exists(resourceName)) {
				return hxd.Res.loader.loadCache(resourceName, hxd.res.Atlas);
			} else {
				var bytes = FileLoader.load(resourceName);
				var resource = hxd.res.Any.fromBytes(resourceName, Bytes.ofData(bytes));
				return resource.to(hxd.res.Atlas);
			}
			#else
			throw 'loadSheetImpl not implemented for this target';
			#end
		};

		loader.loadHXDResourceImpl = filename -> {
			#if hl
			return hxd.Res.load(filename);
			#elseif js
			if (hxd.Res.loader.exists(filename)) {
				return hxd.Res.load(filename);
			} else {
				var bytes = FileLoader.load(filename);
				return hxd.res.Any.fromBytes(filename, Bytes.ofData(bytes));
			}
			#else
			throw 'loadHXDResourceImpl not implemented for this target';
			#end
		};

		// An .anim is a resource as a .manim is: read where the .manim files and sheets are
		loader.loadAnimSMImpl = filename -> {
			var byteData:ByteData;
			#if hl
			byteData = ByteData.ofBytes(hxd.Res.load(filename).entry.getBytes());
			#elseif js
			if (hxd.Res.loader.exists(filename))
				byteData = ByteData.ofBytes(hxd.Res.load(filename).entry.getBytes());
			else
				byteData = ByteData.ofBytes(Bytes.ofData(FileLoader.load(filename)));
			#else
			throw 'loadAnimSMImpl not implemented for this target - filename: $filename';
			#end
			return AnimParser.parseFile(byteData, filename, loader);
		}

		loader.loadFontImpl = filename -> bh.base.FontManager.getFontByName(filename);

		loader.loadMultiAnimImpl = s -> {
			var byteData:ByteData;
			#if hl
			var r = hxd.Res.load(s);
			if (r == null)
				throw 'failed to load multianim $s';
			byteData = ByteData.ofBytes(r.entry.getBytes());
			#elseif js
			if (hxd.Res.loader.exists(s)) {
				var r = hxd.Res.load(s);
				if (r == null)
					throw 'failed to load multianim $s';
				byteData = ByteData.ofBytes(r.entry.getBytes());
			} else {
				var bytes = FileLoader.load(s);
				byteData = ByteData.ofBytes(Bytes.ofData(bytes));
			}
			#else
			throw 'loadMultiAnimImpl not implemented for this target';
			#end
			return MultiAnimBuilder.load(byteData, loader, s);
		}

		return loader;
	}

	public dynamic function onReload(?resource:hxd.res.Resource) {}

	/**
		A shader over the whole stage, every screen and dialog drawn under it, or none (null): one of
		the engine's (`FilterManager.buildCustomFilter("crt", [{name: "curve", value: 0.2}])`), a
		game's own, or any filter. It takes the place of the one there over `fade` seconds of the
		game's time, the two drawn and mixed, so a screen gives way to the next with its look; 0 is at
		once. The stage's filter (`app.s2d.filter`) is the manager's while one is set.
	**/
	public function setStageShader(filter:Null<h2d.filter.Filter>, fade:Float = 0.25):Void {
		final previous = stageShader;
		if (filter == previous && stageFade == null)
			return;
		stageShader = filter;
		if (fade <= 0 || previous == filter) {
			stageFade = null;
			setSceneFilter(filter);
			return;
		}
		final mix = new bh.base.filters.StageFade(previous, filter);
		stageFade = mix;
		stageFadeLeft = fade;
		stageFadeLength = fade;
		setSceneFilter(mix);
	}

	function stepStageFade(dt:Float):Void {
		final mix = stageFade;
		if (mix == null)
			return;
		stageFadeLeft -= dt;
		if (stageFadeLeft <= 0) {
			stageFade = null;
			setSceneFilter(stageShader);
			return;
		}
		mix.t = 1 - stageFadeLeft / stageFadeLength;
	}

	@:nullSafety(Off)
	function setSceneFilter(filter:Null<h2d.filter.Filter>):Void {
		app.s2d.filter = filter;
	}

	@:nullSafety(Off)
	function takeStageShaderOff():Void {
		final on = app.s2d.filter;
		if (on != null && (on == stageShader || on == stageFade))
			app.s2d.filter = null;
		stageShader = null;
		stageFade = null;
	}

	public function update(dt:Float):Void {
		fitModalOverlayToScene();
		// Shaders move by the game's own time: the dt it gives, slowed or stopped as it is
		bh.base.ShaderClock.advance(dt);
		// and so do the integration points in the scene (`ext`), on the same dt
		bh.multianim.Extensions.advance(dt);
		stepStageFade(dt);
		tweens.update(dt);
		audio.update(dt);
		#if MULTIANIM_DEV
		if (devBridge != null) devBridge.tick();
		#end
		for (screen in activeScreens) {
			final result = screen.getController().update(dt);
			switch result {
				case UIControllerRunning:
				case UIControllerFinished(result):
					switch mode {
						case Dialog(dialog, caller, previousMode, dialogName) if (dialog == screen):
							// A running transition (the dialog's own open, say) ends first: removing the
							// dialog cancels its tweens, which left the root part-faded and isTransitioning set.
							finalizeTransition();
							// Close first, then deliver: the handler sees the dialog gone, so a dialog it
							// opens goes over the screen below — not over this dialog, which delivered this
							// result again and was then removed by this close.
							updateScreenMode(previousMode);
							caller.onScreenEvent(UIOnControllerEvent(OnDialogResult(dialogName, result)), null);
						// Only the dialog's own controller closes it (UI-66): another screen still active
						// under it (the master of a MasterAndSingle) finishing is what it is without a dialog
						default: throw 'unhandled exit $result code from ' + screen.getController().getDebugName() + ' in $mode';
					}
			}
			screen.update(dt);
		}
	}

	public function buildFromResourceName(resourceName:String, enableReload:Bool):MultiAnimBuilder {
		final resource = this.loader.loadHXDResource(resourceName);
		return buildFromResource(resource, enableReload);
	}

	/** The loaded resource of the file at `path`. `hxd.Res.load` returns a new object on every call,
	 *  so `builders` holds one entry per file path and is matched by path, never by object. */
	function loadedResource(path:String):Null<hxd.res.Resource> {
		for (resource in builders.keys())
			if (resource.entry.path == path)
				return resource;
		return null;
	}

	public function buildFromResource(resource:hxd.res.Resource, enableReload:Bool):MultiAnimBuilder {
		#if MULTIANIM_DEV
		// Every screen that loads the file is recorded, cached builder or not, so a hot reload of
		// the file reloads all of them.
		final loadingScreen = currentlyLoadingScreen;
		if (loadingScreen != null) {
			final path = resource.entry.path;
			var list = screenSourceMap.get(path);
			if (list == null) {
				list = [];
				screenSourceMap.set(path, list);
			}
			if (!list.contains(loadingScreen))
				list.push(loadingScreen);
		}
		#end
		final known = loadedResource(resource.entry.path);
		if (known != null) {
			final cached = builders.get(known);
			if (cached != null)
				return cached;
		}
		if (enableReload) {
			resource.watch(() -> onReload(resource));
			watchedResources.push(resource);
		}

		var built = loader.loadMultiAnim(resource.entry.path);
		if (built == null)
			throw 'failed to load multianim ' + resource.name;
		// Auto-inject TweenManager for transition support in incremental builds
		built.tweenManager = tweens;
		takeFileBlocks(built);
		#if MULTIANIM_TRACE
		trace('Built ' + resource.entry.name + ' with reload $enableReload');
		#end
		builders.set(resource, built);
		#if MULTIANIM_DEV
		try {
			final content = resource.entry.getBytes().toString();
			fileChangeDetector.storeInitialHash(resource.entry.path, content);
		} catch (_) {}
		// and the text of what it imports, so a reload knows which of those files changed
		for (path => _ in importedOnly()) {
			if (fileChangeDetector.knows(path))
				continue;
			try {
				fileChangeDetector.storeInitialHash(path, loader.loadHXDResource(path).entry.getBytes().toString());
			} catch (_) {}
		}
		#end
		return built;
	}

	/** The `#name cursor { }` blocks of a loaded file and of the files it imports (theirs too, each
	 *  once) registered by name, so interactives' `cursor =>` metadata and `CursorManager.getCursor`
	 *  find them; their `sounds`, `music` and `mix` blocks taken by `audio`. A file taking its own
	 *  names again (a reload) replaces them, and drops those it has no more; a name another file
	 *  (an import, the importer, any other file loaded) has is an error naming both
	 *  (`RegisteredNames`). An import already taken is not
	 *  taken again, so reloading the file that imports it leaves its sounds playing. Returns how
	 *  many audio blocks were taken. */
	function takeFileBlocks(built:MultiAnimBuilder):Int {
		return takeBlocksOf(built, false, []);
	}

	// A method, not a local function of takeFileBlocks: a local function that calls itself fails
	// null safety on a compilation server's second compile (test/compile-server/twice.sh).
	// An import is counted as taken once its blocks are: one whose take threw is taken again by the
	// next file that names it. `cursorsBegun` and `soundsBegun`, when given, are told each builder as
	// its cursors and its audio blocks start to be taken (what a reload that fails puts back).
	function takeBlocksOf(b:MultiAnimBuilder, isImport:Bool, seen:Array<MultiAnimBuilder>, ?cursorsBegun:Array<MultiAnimBuilder>,
			?soundsBegun:Array<MultiAnimBuilder>):Int {
		if (seen.contains(b) || (isImport && importsTaken.contains(b)))
			return 0;
		seen.push(b);
		var taken = 0;
		for (imported in b.importedBuilders())
			taken += takeBlocksOf(imported, true, seen, cursorsBegun, soundsBegun);
		if (cursorsBegun != null)
			cursorsBegun.push(b);
		b.registerCursors();
		if (soundsBegun != null)
			soundsBegun.push(b);
		taken += audio.addBanks(b);
		if (isImport)
			importsTaken.push(b);
		return taken;
	}

	#if MULTIANIM_DEV
	// The names a file read again and the imports it brings would take, checked before any is: a
	// name another file has is refused with nothing changed. A method for the reason above.
	function checkBlockNames(b:MultiAnimBuilder, isImport:Bool, seen:Array<MultiAnimBuilder>):Void {
		if (seen.contains(b) || (isImport && importsTaken.contains(b)))
			return;
		seen.push(b);
		for (imported in b.importedBuilders())
			checkBlockNames(imported, true, seen);
		b.checkCursorNames();
		final clash = audio.clashOf(b);
		if (clash != null)
			throw clash;
	}
	#end

	public function reload(?resource:hxd.res.Resource = null, throwOnError:Bool = true):{
		success:Bool,
		error:Null<String>,
		file:Null<String>,
		line:Null<Int>,
		col:Null<Int>
	} {
		final oldBuilders = builders.copy();
		builders.clear();
		// Before the files are built again, not after: the loader still held every file's builder,
		// and handed the old parse back for the first reload of a file.
		loader.clearCache();
		// The cache's builders are gone: an import is a new builder from here on, taken again
		importsTaken.resize(0);
		try {
			for (key => value in oldBuilders) {
				if (resource != null && key.entry.path != resource.entry.path)
					continue;
				#if MULTIANIM_TRACE
				trace('rebuild $key'); // don't trace $value, js gets stack overflow
				#end
				buildFromResource(key, true);
			}
		} catch (e) {
			#if MULTIANIM_DEV
			trace('ScreenManager.rebuildAll failed: $e');
			#end
			#if MULTIANIM_STRICT
			strictFail('builder rebuild', e);
			#end
			loader.clearCache();
			builders = oldBuilders;
			if (throwOnError)
				throw e;

			final thrown = thrownValue(e);
			if (Std.isOfType(thrown, ParseError)) {
				final parseError = cast(thrown, ParseError);
				return {
					success: false,
					error: parseError.toString(),
					file: parseError.pos.psource,
					line: parseError.pos.line,
					col: parseError.pos.col,
				}
			}

			if (Std.isOfType(thrown, BuilderError)) {
				final builderErr = cast(thrown, BuilderError);
				final pos = builderErr.parsedPos();
				return {
					success: false,
					error: builderErr.toString(),
					file: pos != null ? pos.file : null,
					line: pos != null ? pos.line : null,
					col: pos != null ? pos.col : null,
				}
			}

			return {
				success: false,
				error: e.toString(),
				file: null,
				line: null,
				col: null,
			}
		}

		var reloadedScreenNames = [];

		for (name => screen in configuredScreens) {
			screen.clear();
			try {
				#if MULTIANIM_DEV
				clearScreenFromSourceMap(screen);
				currentlyLoadingScreen = screen;
				#end
				screen.load();
				#if MULTIANIM_DEV
				currentlyLoadingScreen = null;
				#end
				failedScreens.remove(name);
			} catch (e) {
				#if MULTIANIM_DEV
				currentlyLoadingScreen = null;
				#end
				#if MULTIANIM_STRICT
				strictFail('screen "$name" (reload)', e);
				#end
				failedScreens[name] = e.toString();
				#if MULTIANIM_DEV
				trace('Failed to reload screen $name: $e');
				#end
				return {
					success: false,
					error: e.toString(),
					file: null,
					line: null,
					col: null,
				}
			}
			reloadedScreenNames.push(name);
		}
		updateScreenMode(this.mode);
		#if MULTIANIM_DEV
		trace('reloaded ' + reloadedScreenNames.join(","));
		#end
		return {
			success: true,
			error: null,
			file: null,
			line: null,
			col: null,
		}
	}

	public function addScreen(name:String, screen:UIScreen) {
		if (configuredScreens.exists(name))
			throw 'screen $name already exists';
		configuredScreens[name] = screen;
		try {
			#if MULTIANIM_DEV
			currentlyLoadingScreen = screen;
			#end
			screen.load();
			#if MULTIANIM_DEV
			currentlyLoadingScreen = null;
			#end
			failedScreens.remove(name);
		} catch (e) {
			#if MULTIANIM_DEV
			currentlyLoadingScreen = null;
			#end
			#if MULTIANIM_STRICT
			strictFail('screen "$name"', e);
			#end
			failedScreens[name] = e.toString();
			#if MULTIANIM_DEV
			trace('Failed to load screen $name: $e');
			#end
		}
		return screen;
	}

	public function getScreen(screenName:String):UIScreen {
		final screen = configuredScreens[screenName];
		if (screen == null)
			throw 'screen $screenName does not exist';
		return screen;
	}

	public function isScreenFailed(screen:UIScreen):Bool {
		return getScreenFailedError(screen) != null;
	}

	public function getScreenFailedError(screen:UIScreen):Null<String> {
		for (name => s in configuredScreens) {
			if (s == screen) {
				return failedScreens.get(name);
			}
		}
		return null;
	}

	/** What is showing now: the base screen, the master beside it and the open dialog. During an
	 *  animated switch this is the mode being switched to — the leaving screens are still drawn
	 *  until the transition ends, but they are no longer showing. */
	public function showing():ScreensShowing {
		var base:Null<UIScreen> = null;
		var master:Null<UIScreen> = null;
		switch baseMode(mode) {
			case Single(single):
				base = single;
			case MasterAndSingle(m, single):
				master = m;
				base = single;
			case None | Dialog(_, _, _, _):
		}
		return switch mode {
			case Dialog(dialog, _, _, dialogName): {base: base, master: master, dialog: dialog, dialogName: dialogName};
			default: {base: base, master: master, dialog: null, dialogName: null};
		};
	}

	/** Whether `screen` is one of those `showing()` reports: the base, the master or the open dialog.
	 *  A dialog covered by another dialog is not showing. */
	public function isShowing(screen:UIScreen):Bool {
		switch mode {
			case Dialog(dialog, _, _, _):
				if (screen == dialog)
					return true;
			default:
		}
		return switch baseMode(mode) {
			case Single(single): screen == single;
			case MasterAndSingle(master, single): screen == master || screen == single;
			case None | Dialog(_, _, _, _): false;
		};
	}

	/** The mode under every open dialog. */
	static function baseMode(m:ScreenManagerMode):ScreenManagerMode {
		return switch m {
			case Dialog(_, _, previousMode, _): baseMode(previousMode);
			default: m;
		};
	}

	/** Send a showing screen `UILeaving` and then `UIEntering(data)` without taking it out of the
	 *  scene, so it sets itself up afresh as if entered again. Works for the base, the master or the
	 *  open dialog; nothing else changes (mode, input routing, a dialog open over the screen). The
	 *  screen's tweens are cancelled between the two, as when a screen leaves. A running transition
	 *  is finished first. Throws when the screen is not showing. */
	public function reenter(screen:UIScreen, ?data:Dynamic):Void {
		finalizeTransition();
		if (!isShowing(screen))
			throw 'reenter: screen "' + resolveScreenName(screen) + '" is not showing';
		screen.getController().lifecycleEvent(LifecycleControllerFinished);
		screen.onScreenEvent(UILeaving, null);
		screen.onScreenEvent(UIOnControllerEvent(Leaving), null);
		tweens.cancelAllChildren(screen.getSceneRoot());
		screen.onScreenEvent(UIEntering(data), null);
		screen.onScreenEvent(UIOnControllerEvent(Entering), null);
		screen.getController().lifecycleEvent(LifecycleControllerStarted);
	}

	function assertScreenNotFailed(screen:UIScreen) {
		final error = getScreenFailedError(screen);
		if (error != null) {
			for (name => s in configuredScreens) {
				if (s == screen) {
					throw 'cannot activate failed screen "$name": $error';
				}
			}
		}
	}

	/** The dialog's exit response, cleared: a result is used once. The controller clears it itself
	 *  only in its own update(), which a dialog closed any other way no longer gets — the value then
	 *  closed the dialog again on the first update() of its next opening. */
	static function takeExitResponse(dialog:UIScreen):Null<Dynamic> {
		final controller = dialog.getController();
		final result = controller.exitResponse;
		controller.exitResponse = null;
		return result;
	}

	public function modalDialog(dialog:UIScreen, caller:UIScreen, dialogName:String, ?data:Dynamic) {
		// A running transition ends first, as on every other open and close: the cleanup of a close
		// still fading ran after this dialog was open, and took its root and its overlay away.
		finalizeTransition();
		// A result left from the previous opening (a screen switch closes a dialog without reading it).
		takeExitResponse(dialog);
		// Cleared before it is loaded, as a reload does (API-6): a dialog opened again is built once,
		// not over what its last opening built
		dialog.clear();
		dialog.load();
		// Run the mode transition first so Dialog→Dialog's removeModalOverlay() in updateScreenMode
		// tears down the previous overlay before we create a new one. Also means the new
		// dialog is already in activeScreens when we apply blur, so pass it to exclude.
		updateScreenMode(Dialog(dialog, caller, mode, dialogName), data);
		final overlayConfig = readOverlayConfig(dialog);
		if (overlayConfig != null) {
			modalOverlay = createModalOverlay(overlayConfig);
			if (overlayConfig.blur != null && overlayConfig.blur > 0)
				applyBlurToUnderlyingScreens(overlayConfig.blur, dialog);
			modalOverlay.alpha = modalOverlayTargetAlpha; // no transition — show immediately
		}
	}

	/** The mode below every dialog of this one: dialogs opened over dialogs each keep the mode they opened from. **/
	static function underDialogs(of:ScreenManagerMode):ScreenManagerMode {
		return switch of {
			case Dialog(_, _, previousMode, _): underDialogs(previousMode);
			default: of;
		}
	}

	public function updateScreenMode(newScreenMode:ScreenManagerMode, ?data:Dynamic) {
		final previousMode = mode;

		// Validate that no failed screens are being activated
		switch newScreenMode {
			case None:
			case Single(single):
				assertScreenNotFailed(single);
			case MasterAndSingle(master, single):
				assertScreenNotFailed(master);
				assertScreenNotFailed(single);
			case Dialog(dialog, caller, previousMode, dialogName):
				assertScreenNotFailed(dialog);
		}

		function addScreen(newScreen, layer) {
			app.s2d.add(newScreen.getSceneRoot(), layer);
			this.activeScreens.push(newScreen);
		}
		function removeScreen(screen:UIScreen) {
			tweens.cancelAllChildren(screen.getSceneRoot());
			this.activeScreens.remove(screen);
			screen.getSceneRoot().remove();
		}

		var addedScreens:Null<Map<UIScreen, Int>> = null;
		var removedScreens:Null<Array<UIScreen>> = null;
		var overrideActiveScreenControllers:Null<Array<UIScreen>> = null;

		final layerContent = sceneLayers.content;
		final layerMaster = sceneLayers.master;
		final layerDialog = sceneLayers.dialog;
		switch mode {
			case None:
				switch newScreenMode {
					case None:

					case Single(single):
						addedScreens = [single => layerContent];
					case MasterAndSingle(master, single):
						addedScreens = [master => layerMaster, single => layerContent];
					case Dialog(dialog, caller, previousMode, dialogName):
						addedScreens = [dialog => layerDialog];
				}
			case Single(oldSingle):
				switch newScreenMode {
					case None:
						removedScreens = [oldSingle];
					case Single(single):
						if (single != oldSingle) {
							removedScreens = [oldSingle];
							addedScreens = [single => layerContent];
						}
					case MasterAndSingle(master, single):
						if (master == oldSingle) throw 'Single -> MasterAndSingle: switching single with master';
						removedScreens = [];
						addedScreens = [master => layerMaster];
						if (single != oldSingle) {
							removedScreens.push(oldSingle);
							addedScreens.set(single, layerContent);
						}

					case Dialog(dialog, caller, previousMode, dialogName):
						addedScreens = [dialog => layerDialog];
						overrideActiveScreenControllers = [dialog];
				}
			case MasterAndSingle(oldMaster, oldSingle):
				switch newScreenMode {
					case None:
						removedScreens = [oldMaster, oldSingle];
					case Single(single):
						removedScreens = [];
						if (oldSingle != single) {
							removedScreens.push(oldSingle);
							addedScreens = [single => layerContent];
						}
						if (single == oldMaster)
							throw 'MasterAndSingle -> Single: switching master to single';
						removedScreens.push(oldMaster);

					case MasterAndSingle(master, single):
						removedScreens = [];
						addedScreens = [];
						if (oldMaster != master) {
							removedScreens = [oldMaster];
							addedScreens = [master => layerMaster];
						}
						if (oldSingle != single) {
							removedScreens.push(oldSingle);
							addedScreens.set(single, layerContent);
						}
						if (single == oldMaster || master == oldSingle) throw 'MasterAndSingle -> MasterAndSingle: mismatching master/single';
					case Dialog(dialog, caller, previousMode, dialogName):
						addedScreens = [dialog => layerDialog];
						// Non-blocking modal over MasterAndSingle: both dialog and oldMaster receive controller events.
						// Single-mode dialogs block instead (see the Single branch above). Documented in
						// .claude/rules/runtime-systems.md "Event routing while dialog is open".
						overrideActiveScreenControllers = [dialog, oldMaster];
				}

			case Dialog(oldDialog, caller, previousMode, dialogName):
				// The overlay is removed per-branch below: the same-dialog refresh
				// (reload with a dialog open) must keep it alive.
				switch newScreenMode {
					case None:
						removeModalOverlay();
						removedScreens = [oldDialog];
						// Also remove underlying screens that were kept in scene while dialog was open
						switch underDialogs(previousMode) {
							case Single(single): removedScreens.push(single);
							case MasterAndSingle(master, single): removedScreens.push(master); removedScreens.push(single);
							default:
						}

					case Single(single):
						removeModalOverlay();
						removedScreens = [oldDialog];
						if (!activeScreens.contains(single))
							addedScreens = [single => layerContent];
						else
							overrideActiveScreenControllers = [single];
						// Remove screens from previousMode that aren't part of newScreenMode
						switch underDialogs(previousMode) {
							case MasterAndSingle(master, _oldSingle):
								if (master != single) removedScreens.push(master);
								if (_oldSingle != single) removedScreens.push(_oldSingle);
							case Single(_oldSingle):
								if (_oldSingle != single) removedScreens.push(_oldSingle);
							default:
						}
					case MasterAndSingle(master, single):
						removeModalOverlay();
						removedScreens = [oldDialog];
						addedScreens = [];
						if (!activeScreens.contains(single))
							addedScreens.set(single, layerContent);
						if (!activeScreens.contains(master))
							addedScreens.set(master, layerMaster);
						// Restore controllers for screens already in scene
						overrideActiveScreenControllers = [single, master];
						// Remove screens from previousMode that aren't part of newScreenMode
						switch underDialogs(previousMode) {
							case MasterAndSingle(_oldMaster, _oldSingle):
								if (_oldMaster != master && _oldMaster != single) removedScreens.push(_oldMaster);
								if (_oldSingle != single && _oldSingle != master) removedScreens.push(_oldSingle);
							case Single(_oldSingle):
								if (_oldSingle != single && _oldSingle != master) removedScreens.push(_oldSingle);
							default:
						}

					case Dialog(newDialog, newCaller, newPreviousMode, newDialogName):
						if (newDialog == oldDialog) {
							// Same-dialog refresh — what reload() triggers via
							// updateScreenMode(mode) with a dialog open. The dialog is
							// not closing or being covered: keep it in scene (no
							// UILeaving/UIEntering round trip), keep the modal overlay,
							// keep controllers, and deliver no OnDialogResult.
						} else {
							removeModalOverlay();
							removedScreens = [oldDialog];
							addedScreens = [newDialog => layerDialog];
							overrideActiveScreenControllers = [newDialog];
							// Distinguish closing back to an underlying dialog from
							// opening a new dialog over this one: when returning, the
							// target dialog is the one captured as this dialog's
							// previousMode — and closeDialogWithTransition delivers
							// OnDialogResult for the closing dialog itself, after this
							// switch. Firing here as well double-delivered it (a
							// purchase-confirm handler ran twice).
							final returningToUnderlying = switch previousMode {
								case Dialog(prevDialog, _, _, _): prevDialog == newDialog;
								default: false;
							};
							if (!returningToUnderlying) {
								// Opening a new dialog over this one: the covered
								// dialog's OnDialogResult fires now (documented in
								// runtime-systems.md "Dialog over dialog"). Taken, not
								// read: the covered dialog comes back when this one
								// closes and would deliver it again.
								final result = takeExitResponse(oldDialog);
								caller.onScreenEvent(UIOnControllerEvent(OnDialogResult(dialogName, result)), null);
							}
						}
				}
		}
		if (removedScreens != null)
			for (screen in removedScreens) {
				screen.getController().lifecycleEvent(LifecycleControllerFinished);
				this.activeScreenControllers.remove(screen);
				screen.onScreenEvent(UILeaving, null);
				screen.onScreenEvent(UIOnControllerEvent(Leaving), null);
				removeScreen(screen);
			}
		if (addedScreens != null) {
			for (screen => layerIndex in addedScreens) {
				final controller = screen.getController();
				addScreen(screen, layerIndex);
				screen.onScreenEvent(UIEntering(data), null);
				screen.onScreenEvent(UIOnControllerEvent(Entering), null);
				controller.lifecycleEvent(LifecycleControllerStarted);
				if (overrideActiveScreenControllers == null) {
					this.activeScreenControllers.push(screen);
				}
			}
		}

		if (overrideActiveScreenControllers != null)
			activeScreenControllers = overrideActiveScreenControllers;

		mode = newScreenMode;
		notifyScreenChange(previousMode, newScreenMode,
			addedScreens != null ? [for (s in addedScreens.keys()) s] : null, removedScreens);
	}

	/** Finalize any in-progress transition immediately (jump to end state). */
	public function finalizeTransition():Void {
		if (!isTransitioning)
			return;
		// Jump overlay to final state before cleanup
		final overlay = modalOverlay;
		if (overlay != null) {
			tweens.cancelAll(overlay);
			// Its fade ends at once: at the opened dialog's alpha. A closing dialog's overlay jumps to its
			// own and the cleanup below then removes it (or shows the revived dialog's in its place).
			overlay.alpha = modalOverlayTargetAlpha;
		}
		// Jump the transition's own tweens to their end. Left running, an entering root went on
		// animating after the transition was over — against the next transition on the same root —
		// or kept its part-faded state when a close removed it.
		for (i in 0...transitionTweens.length) {
			final tween = transitionTweens[i];
			if (tween.generation == transitionTweenGenerations[i]) {
				tween.finish();
				tween.cancel();
			}
		}
		clearTransitionTweens();
		transitionSerial++;
		final cleanup = transitionCleanup;
		isTransitioning = false;
		transitionCleanup = null;
		if (cleanup != null)
			cleanup();
	}

	function trackTransitionTween(tween:Tween):Void {
		transitionTweens.push(tween);
		transitionTweenGenerations.push(tween.generation);
	}

	function clearTransitionTweens():Void {
		transitionTweens.resize(0);
		transitionTweenGenerations.resize(0);
	}

	/** The tween a screen gives for its own enter (or exit) in a built-in transition, or null for the
	 *  transition's (`UIScreenBase.onEnterTransition`/`onExitTransition`). */
	function screenOwnTween(screen:UIScreen, enter:Bool):Null<Tween> {
		if (!Std.isOfType(screen, UIScreenBase))
			return null;
		final base:UIScreenBase = cast screen;
		return enter ? base.onEnterTransition(tweens) : base.onExitTransition(tweens);
	}

	/** Puts back the scale and rotation `root` has now: a screen's own exit tween may change them, and
	 *  the cleanup resets only alpha and position. */
	static function transformRestore(root:h2d.Object):Void -> Void {
		final scaleX = root.scaleX;
		final scaleY = root.scaleY;
		final rotation = root.rotation;
		return () -> {
			root.scaleX = scaleX;
			root.scaleY = scaleY;
			root.rotation = rotation;
		};
	}

	/** Tracks `tween` as part of the running transition, which ends once it has: its own `onComplete`
	 *  (a screen's tween may have one) still runs first. One already completed counts as ended. */
	function followTransitionTween(tween:Tween, ending:TransitionEnding):Void {
		trackTransitionTween(tween);
		if (tween.completed)
			return;
		ending.pending++;
		final own = tween.onComplete;
		tween.setOnComplete(() -> {
			if (own != null)
				own();
			ending.ended();
		});
	}

	/** Switch to a new screen mode with an optional visual transition.
	 *  Optional `data` is passed to entering screens via `UIEntering(data)` event. */
	public function switchScreen(newScreenMode:ScreenManagerMode, ?transition:ScreenTransition, ?data:Dynamic):Void {
		if (transition == null || transition.match(None)) {
			finalizeTransition();
			updateScreenMode(newScreenMode, data);
			return;
		}

		// If already transitioning, finalize immediately
		finalizeTransition();

		// If currently in Dialog mode, close the dialog instantly first so the
		// transition runs from the underlying mode (not from the dialog overlay).
		switch mode {
			case Dialog(_, _, _, _):
				closeDialogWithTransition(None);
				// A dialog under that one is shown again by the close, with its overlay and blur; the
				// switch below takes that dialog away too, and nothing on that path removes an overlay.
				removeModalOverlay();
				// Going to a screen, every dialog under it goes as well: what is compared below is the
				// screen they lay over, which otherwise stayed active, or was made active twice.
				if (!newScreenMode.match(Dialog(_, _, _, _)) && mode.match(Dialog(_, _, _, _)))
					updateScreenMode(underDialogs(mode));
			default:
		}

		// Validate
		switch newScreenMode {
			case ScreenManagerMode.None:
			case Single(single):
				assertScreenNotFailed(single);
			case MasterAndSingle(master, single):
				assertScreenNotFailed(master);
				assertScreenNotFailed(single);
			case Dialog(dialog, caller, previousMode, dialogName):
				assertScreenNotFailed(dialog);
		}

		// Compute diff: what screens to add and remove
		var screensToAdd:Map<UIScreen, Int> = [];
		var screensToRemove:Array<UIScreen> = [];

		computeScreenDiff(mode, newScreenMode, sceneLayers.content, sceneLayers.master, sceneLayers.dialog, screensToAdd, screensToRemove);

		if (screensToRemove.length == 0 && Lambda.count(screensToAdd) == 0) {
			// No actual change
			mode = newScreenMode;
			return;
		}

		// Add new screens to scene and fire lifecycle events
		for (screen => layerIndex in screensToAdd) {
			app.s2d.add(screen.getSceneRoot(), layerIndex);
			this.activeScreens.push(screen);
			screen.onScreenEvent(UIEntering(data), null);
			screen.onScreenEvent(UIOnControllerEvent(Entering), null);
			screen.getController().lifecycleEvent(LifecycleControllerStarted);
			this.activeScreenControllers.push(screen);
		}

		// Remove old screens from update loop and input routing (but keep roots in scene for animation)
		for (screen in screensToRemove) {
			this.activeScreens.remove(screen);
			this.activeScreenControllers.remove(screen);
		}

		// When opening a dialog, only the dialog should receive input — restrict
		// controllers so the underlying screens can't be clicked during the transition.
		switch newScreenMode {
			case Dialog(dialog, _, _, _):
				activeScreenControllers = [dialog];
			default:
		}

		isTransitioning = true;

		// Build cleanup function that removes old screens after animation
		final oldMode = mode;
		// What a leaving screen's own exit tween changed besides alpha and position, put back (filled
		// by executeTransition before any tween can end)
		final restores:Array<Void -> Void> = [];
		transitionCleanup = () -> {
			for (restore in restores)
				restore();
			for (screen in screensToRemove) {
				screen.getController().lifecycleEvent(LifecycleControllerFinished);
				screen.onScreenEvent(UILeaving, null);
				screen.onScreenEvent(UIOnControllerEvent(Leaving), null);
				tweens.cancelAllChildren(screen.getSceneRoot());
				// Reset any transition-applied properties
				screen.getSceneRoot().alpha = 1.0;
				screen.getSceneRoot().x = 0;
				screen.getSceneRoot().y = 0;
				screen.getSceneRoot().remove();
			}
		};

		mode = newScreenMode;
		notifyScreenChange(oldMode, newScreenMode, [for (s in screensToAdd.keys()) s], screensToRemove);

		// Execute the visual transition
		executeTransition(transition, screensToRemove, screensToAdd, restores);
	}

	/** Convenience: switch to a Single screen with optional transition.
	 *  Optional `data` is passed to the screen via `UIEntering(data)` event. */
	public function switchTo(screen:UIScreen, ?data:Dynamic, ?transition:ScreenTransition):Void {
		switchScreen(Single(screen), transition, data);
	}

	/** Open a modal dialog with an optional transition. */
	public function modalDialogWithTransition(dialog:UIScreen, caller:UIScreen, dialogName:String, ?data:Dynamic,
			?transition:ScreenTransition):Void {
		// A result left from the previous opening (see modalDialog).
		takeExitResponse(dialog);
		dialog.clear(); // as modalDialog
		dialog.load();
		// Run the screen transition first so Dialog→Dialog's auto-close
		// (switchScreen → closeDialogWithTransition(None)) tears down the previous overlay
		// before we create a new one.
		switchScreen(Dialog(dialog, caller, mode, dialogName), transition, data);
		final overlayConfig = readOverlayConfig(dialog);
		if (overlayConfig != null) {
			modalOverlay = createModalOverlay(overlayConfig);
			if (overlayConfig.blur != null && overlayConfig.blur > 0)
				applyBlurToUnderlyingScreens(overlayConfig.blur, dialog);
			tweenOverlayIn(overlayConfig, transition);
		}
	}

	/** Close the current dialog with an optional transition. Returns to previous mode. */
	public function closeDialogWithTransition(?transition:ScreenTransition):Void {
		// A running transition (the dialog's own open, say) ends first — on the instant path too:
		// removing the dialog cancels its tweens, which left the root part-faded and isTransitioning set.
		finalizeTransition();
		switch mode {
			case Dialog(dialog, caller, previousMode, dialogName):
				final result = takeExitResponse(dialog);
				// A dialog under this one is shown again with its own overlay: only one overlay is
				// kept, and this dialog's took the place of the one under it when it opened.
				final underneath = switch previousMode {
					case Dialog(prevDialog, _, _, _): prevDialog;
					default: null;
				};
				if (transition == null || transition.match(None)) {
					removeModalOverlay();
					// Close first, then deliver (see update()).
					updateScreenMode(previousMode);
					if (underneath != null) showOverlayOf(underneath);
					caller.onScreenEvent(UIOnControllerEvent(OnDialogResult(dialogName, result)), null);
					return;
				}
				// Animated close: transition the dialog out, then restore previous mode
				isTransitioning = true;
				final dialogRoot = dialog.getSceneRoot();

				// Remove dialog from active lists
				this.activeScreens.remove(dialog);
				this.activeScreenControllers.remove(dialog);

				// Restore previous mode's controllers for input
				switch previousMode {
					case Single(single):
						if (!activeScreenControllers.contains(single))
							activeScreenControllers.push(single);
					case MasterAndSingle(master, single):
						if (!activeScreenControllers.contains(master))
							activeScreenControllers.push(master);
						if (!activeScreenControllers.contains(single))
							activeScreenControllers.push(single);
					case Dialog(prevDialog, _, _, _):
						// Unlike Single/MasterAndSingle (whose screens stay in scene
						// while a dialog is open), a previous dialog was removed from the
						// scene when this dialog opened over it — so it must be re-added,
						// not just have its controller restored. Mirrors the instant-close
						// path, which routes through updateScreenMode's Dialog -> Dialog branch.
						if (!activeScreens.contains(prevDialog)) {
							app.s2d.add(prevDialog.getSceneRoot(), sceneLayers.dialog);
							activeScreens.push(prevDialog);
							prevDialog.onScreenEvent(UIEntering(null), null);
							prevDialog.onScreenEvent(UIOnControllerEvent(Entering), null);
							prevDialog.getController().lifecycleEvent(LifecycleControllerStarted);
						}
						activeScreenControllers = [prevDialog];
					default:
				}

				// Tween overlay out; with a dialog under this one that dims the screen, only down to its
				// alpha: its own overlay takes this one's place when the fade ends, with no flash between.
				final overlayConfig = readOverlayConfig(dialog);
				final underneathConfig = underneath != null ? readOverlayConfig(underneath) : null;
				if (overlayConfig != null)
					tweenOverlayOut(overlayConfig, transition, underneathConfig != null ? (underneathConfig.alpha ?? 0.5) : 0.0);

				final restores:Array<Void -> Void> = []; // see switchScreen
				transitionCleanup = () -> {
					for (restore in restores)
						restore();
					removeModalOverlay();
					if (underneath != null) showOverlayOf(underneath);
					dialog.getController().lifecycleEvent(LifecycleControllerFinished);
					dialog.onScreenEvent(UILeaving, null);
					dialog.onScreenEvent(UIOnControllerEvent(Leaving), null);
					tweens.cancelAllChildren(dialogRoot);
					dialogRoot.alpha = 1.0;
					dialogRoot.x = 0;
					dialogRoot.y = 0;
					dialogRoot.remove();
					caller.onScreenEvent(UIOnControllerEvent(OnDialogResult(dialogName, result)), null);
				};

				mode = previousMode;
				notifyScreenChange(Dialog(dialog, caller, previousMode, dialogName), previousMode, null, [dialog]);

				// Animate only the dialog root out
				executeExitTransition(transition, dialog, restores);

			default:
				throw 'closeDialogWithTransition called but not in Dialog mode';
		}
	}

	/** Compute which screens to add and remove for a mode transition. */
	function computeScreenDiff(
		oldMode:ScreenManagerMode,
		newMode:ScreenManagerMode,
		layerContent:Int,
		layerMaster:Int,
		layerDialog:Int,
		screensToAdd:Map<UIScreen, Int>,
		screensToRemove:Array<UIScreen>
	):Void {
		switch oldMode {
			case ScreenManagerMode.None:
				switch newMode {
					case Single(single):
						screensToAdd.set(single, layerContent);
					case MasterAndSingle(master, single):
						screensToAdd.set(master, layerMaster);
						screensToAdd.set(single, layerContent);
					case Dialog(dialog, _, _, _):
						screensToAdd.set(dialog, layerDialog);
					case ScreenManagerMode.None:
				}
			case Single(oldSingle):
				switch newMode {
					case ScreenManagerMode.None:
						screensToRemove.push(oldSingle);
					case Single(single):
						if (single != oldSingle) {
							screensToRemove.push(oldSingle);
							screensToAdd.set(single, layerContent);
						}
					case MasterAndSingle(master, single):
						// The instant path's guards (updateScreenMode): a screen that changes role
						// would be both added and removed — detached by the cleanup yet still active.
						if (master == oldSingle) throw 'Single -> MasterAndSingle: switching single with master';
						screensToAdd.set(master, layerMaster);
						if (single != oldSingle) {
							screensToRemove.push(oldSingle);
							screensToAdd.set(single, layerContent);
						}
					case Dialog(dialog, _, _, _):
						screensToAdd.set(dialog, layerDialog);
				}
			case MasterAndSingle(oldMaster, oldSingle):
				switch newMode {
					case ScreenManagerMode.None:
						screensToRemove.push(oldMaster);
						screensToRemove.push(oldSingle);
					case Single(single):
						if (single == oldMaster) throw 'MasterAndSingle -> Single: switching master to single';
						screensToRemove.push(oldMaster);
						if (oldSingle != single) {
							screensToRemove.push(oldSingle);
							screensToAdd.set(single, layerContent);
						}
					case MasterAndSingle(master, single):
						if (single == oldMaster || master == oldSingle) throw 'MasterAndSingle -> MasterAndSingle: mismatching master/single';
						if (oldMaster != master) {
							screensToRemove.push(oldMaster);
							screensToAdd.set(master, layerMaster);
						}
						if (oldSingle != single) {
							screensToRemove.push(oldSingle);
							screensToAdd.set(single, layerContent);
						}
					case Dialog(dialog, _, _, _):
						screensToAdd.set(dialog, layerDialog);
				}
			case Dialog(oldDialog, _, _, _):
				switch newMode {
					case ScreenManagerMode.None:
						screensToRemove.push(oldDialog);
					case Single(single):
						screensToRemove.push(oldDialog);
						screensToAdd.set(single, layerContent);
					case MasterAndSingle(master, single):
						screensToRemove.push(oldDialog);
						screensToAdd.set(single, layerContent);
						screensToAdd.set(master, layerMaster);
					case Dialog(dialog, _, _, _):
						screensToRemove.push(oldDialog);
						screensToAdd.set(dialog, layerDialog);
				}
		}
	}

	/** Execute the visual transition animation. */
	function executeTransition(transition:ScreenTransition, screensToRemove:Array<UIScreen>, screensToAdd:Map<UIScreen, Int>,
			restores:Array<Void -> Void>):Void {
		// Use scene (logical) dimensions — not window pixels — so slides
		// match the coordinate space screens are laid out in.
		final screenWidth:Float = app.s2d.width;
		final screenHeight:Float = app.s2d.height;

		final serial = ++transitionSerial;
		final onComplete = () -> {
			// Ended by finalizeTransition, which ran this transition's cleanup: transitionCleanup
			// now belongs to a later transition.
			if (serial != transitionSerial)
				return;
			clearTransitionTweens();
			final cleanup = transitionCleanup;
			isTransitioning = false;
			transitionCleanup = null;
			if (cleanup != null)
				cleanup();
		};

		// Helper: create all enter/exit tweens for a directional transition. A screen's own tween
		// (`onEnterTransition`/`onExitTransition`, UI-45) takes the place of the default for its root;
		// the transition ends when the last of them does, whatever their lengths.
		// skipFirstDt avoids a stutter on the first frame after scene graph changes.
		inline function createDirectionalTweens(
			duration:Float,
			easing:Null<bh.multianim.MultiAnimParser.EasingType>,
			enterProp:h2d.Object -> TweenProperty,
			enterStart:h2d.Object -> Void,
			exitProp:h2d.Object -> TweenProperty
		):Void {
			final ending = new TransitionEnding(onComplete);
			for (screen => _ in screensToAdd) {
				final root = screen.getSceneRoot();
				final own = screenOwnTween(screen, true);
				if (own != null) {
					followTransitionTween(own, ending);
					continue;
				}
				enterStart(root);
				final tween = tweens.tween(root, duration, [enterProp(root)], easing);
				tween.skipFirstDt = true;
				followTransitionTween(tween, ending);
			}
			for (screen in screensToRemove) {
				final root = screen.getSceneRoot();
				final restore = transformRestore(root);
				final own = screenOwnTween(screen, false);
				if (own != null) {
					restores.push(restore);
					followTransitionTween(own, ending);
					continue;
				}
				final tween = tweens.tween(root, duration, [exitProp(root)], easing);
				tween.skipFirstDt = true;
				followTransitionTween(tween, ending);
			}
			ending.started();
		}

		switch transition {
			case Fade(duration, easing):
				createDirectionalTweens(duration, easing,
					(_) -> Alpha(1.0),
					(root) -> root.alpha = 0.0,
					(_) -> Alpha(0.0)
				);

			case SlideLeft(duration, easing):
				createDirectionalTweens(duration, easing,
					(_) -> X(0.0),
					(root) -> root.x = screenWidth,
					(_) -> X(-screenWidth)
				);

			case SlideRight(duration, easing):
				createDirectionalTweens(duration, easing,
					(_) -> X(0.0),
					(root) -> root.x = -screenWidth,
					(_) -> X(screenWidth)
				);

			case SlideUp(duration, easing):
				createDirectionalTweens(duration, easing,
					(_) -> Y(0.0),
					(root) -> root.y = screenHeight,
					(_) -> Y(-screenHeight)
				);

			case SlideDown(duration, easing):
				createDirectionalTweens(duration, easing,
					(_) -> Y(0.0),
					(root) -> root.y = -screenHeight,
					(_) -> Y(screenHeight)
				);

			case Custom(fn):
				var oldRoot:Null<h2d.Object> = null;
				var newRoot:Null<h2d.Object> = null;
				if (screensToRemove.length > 0)
					oldRoot = screensToRemove[0].getSceneRoot();
				for (s => _ in screensToAdd) {
					newRoot = s.getSceneRoot();
					break;
				}
				if (oldRoot != null && newRoot != null)
					fn(tweens, oldRoot, newRoot, onComplete);
				else
					onComplete();

			case None:
				onComplete();
		}
	}

	/** Execute an exit-only transition on a single root (used for dialog close). */
	function executeExitTransition(transition:ScreenTransition, screen:UIScreen, restores:Array<Void -> Void>):Void {
		final root = screen.getSceneRoot();
		// Use scene (logical) dimensions — not window pixels — so slides
		// match the coordinate space screens are laid out in.
		final screenWidth:Float = app.s2d.width;
		final screenHeight:Float = app.s2d.height;

		final serial = ++transitionSerial;
		final onComplete = () -> {
			// Ended by finalizeTransition (see executeTransition).
			if (serial != transitionSerial)
				return;
			clearTransitionTweens();
			final cleanup = transitionCleanup;
			isTransitioning = false;
			transitionCleanup = null;
			if (cleanup != null)
				cleanup();
		};

		// The screen's own exit tween in place of a built-in one (UI-45); a Custom transition is its own
		switch transition {
			case Fade(_, _) | SlideLeft(_, _) | SlideRight(_, _) | SlideUp(_, _) | SlideDown(_, _):
				final restore = transformRestore(root);
				final own = screenOwnTween(screen, false);
				if (own != null) {
					restores.push(restore);
					final ending = new TransitionEnding(onComplete);
					followTransitionTween(own, ending);
					ending.started();
					return;
				}
			default:
		}
		switch transition {
			case Fade(duration, easing):
				trackTransitionTween(tweens.tween(root, duration, [Alpha(0.0)], easing).setOnComplete(onComplete));
			case SlideLeft(duration, easing):
				trackTransitionTween(tweens.tween(root, duration, [X(-screenWidth)], easing).setOnComplete(onComplete));
			case SlideRight(duration, easing):
				trackTransitionTween(tweens.tween(root, duration, [X(screenWidth)], easing).setOnComplete(onComplete));
			case SlideUp(duration, easing):
				trackTransitionTween(tweens.tween(root, duration, [Y(-screenHeight)], easing).setOnComplete(onComplete));
			case SlideDown(duration, easing):
				trackTransitionTween(tweens.tween(root, duration, [Y(screenHeight)], easing).setOnComplete(onComplete));
			case Custom(fn):
				fn(tweens, root, root, onComplete);
			case None:
				onComplete();
		}
	}

	// ==================== Modal Overlay ====================

	/**
	 * A dialog shown again once the dialog over it closes gets its own overlay back at once, with
	 * its blur: opening the dialog over it had taken that overlay away. Nothing for a dialog with none.
	 */
	function showOverlayOf(dialog:UIScreen):Void {
		final config = readOverlayConfig(dialog);
		if (config == null) return;
		removeModalOverlay();
		modalOverlay = createModalOverlay(config);
		if (config.blur != null && config.blur > 0 && activeScreens.contains(dialog))
			applyBlurToUnderlyingScreens(config.blur, dialog);
		modalOverlay.alpha = modalOverlayTargetAlpha;
	}

	function readOverlayConfig(dialog:UIScreen):Null<ModalOverlayConfig> {
		if (Std.isOfType(dialog, UIScreenBase)) {
			return cast(dialog, UIScreenBase).modalOverlayConfig;
		}
		return null;
	}

	function createModalOverlay(config:ModalOverlayConfig):h2d.Bitmap {
		final color = config.color ?? 0x000000;
		// config.color is documented as 0xRRGGBB; bake opaque alpha for the tile — bitmap.alpha is tweened.
		// Sized to the scene rather than a fixed 4096×4096: a 5K canvas or an AutoZoom-scaled
		// scene on a hi-DPI display is wider than that. update() refits it when the scene size changes.
		final overlay = solidBitmap(color | 0xFF000000, Std.int(sceneWidth), Std.int(sceneHeight));
		overlay.alpha = 0.0;
		app.s2d.add(overlay, sceneLayers.overlay);
		modalOverlayTargetAlpha = config.alpha ?? 0.5;
		return overlay;
	}

	/**
	 * Keep the modal overlay covering the whole scene after a resize.
	 *
	 * Polled from `update()` rather than registered as a `hxd.Window` resize
	 * listener: `addResizeEvent` prepends (`List.push`), so a listener added after
	 * the engine's own would run before that one has called `s2d.checkResize()`
	 * and read the previous scene size — and a `scaleMode` change resizes the
	 * scene with no window event at all. `update()` runs after both, before the
	 * frame renders, and costs two compares when nothing changed.
	 */
	function fitModalOverlayToScene():Void {
		final overlay = modalOverlay;
		if (overlay == null) return;
		final w = sceneWidth;
		final h = sceneHeight;
		if (overlay.tile.width == w && overlay.tile.height == h) return;
		// scaleToSize keeps the 1×1 solid texture's UVs, the way Tile.fromColor sizes it; setSize would rewrite them.
		overlay.tile.scaleToSize(w, h);
	}

	function removeModalOverlay():Void {
		final overlay = modalOverlay;
		if (overlay == null) return;
		tweens.cancelAll(overlay);
		overlay.remove();
		modalOverlay = null;
		modalOverlayTargetAlpha = 0.0;
		restoreBlurTargets();
	}

	// Restore blur filters. `filter` is typed non-null but accepts null at runtime to clear the
	// filter, so null safety is off here. On the method, not on a block around the loop: a
	// compilation server's second compile no longer honours it there (test/compile-server/twice.sh).
	@:nullSafety(Off)
	function restoreBlurTargets():Void {
		for (entry in modalOverlayBlurTargets) {
			entry.root.filter = entry.saved;
		}
		modalOverlayBlurTargets = [];
	}

	/**
	 * Apply a blur filter to every currently active screen, optionally skipping one.
	 *
	 * `exclude` is intended for the dialog being opened: callers (`modalDialog`,
	 * `modalDialogWithTransition`) commit the mode transition FIRST so the new
	 * dialog is already in `activeScreens` by the time this runs, and then pass
	 * it here to skip blurring itself. If the ordering is ever reversed, an
	 * `exclude` that isn't yet in `activeScreens` would silently become a no-op
	 * and the wrong screens would get blurred — so we assert the membership
	 * invariant to fail loudly on a bad refactor.
	 */
	function applyBlurToUnderlyingScreens(blurRadius:Float, ?exclude:UIScreen):Void {
		if (exclude != null && !activeScreens.contains(exclude))
			throw 'applyBlurToUnderlyingScreens: exclude screen is not in activeScreens — '
				+ 'caller must commit the mode transition before applying blur';
		for (screen in activeScreens) {
			if (exclude != null && screen == exclude) continue;
			final root = screen.getSceneRoot();
			modalOverlayBlurTargets.push({root: root, saved: root.filter});
			root.filter = new h2d.filter.Blur(blurRadius, 1.0, 1.0);
		}
	}

	function getTransitionDurationAndEasing(transition:ScreenTransition):{duration:Float, easing:Null<EasingType>} {
		return switch transition {
			case Fade(duration, easing): {duration: duration, easing: easing};
			case SlideLeft(duration, easing): {duration: duration, easing: easing};
			case SlideRight(duration, easing): {duration: duration, easing: easing};
			case SlideUp(duration, easing): {duration: duration, easing: easing};
			case SlideDown(duration, easing): {duration: duration, easing: easing};
			case Custom(_): {duration: 0.3, easing: null};
			case None: {duration: 0.0, easing: null};
		};
	}

	function tweenOverlayIn(config:ModalOverlayConfig, ?transition:ScreenTransition):Void {
		final overlay = modalOverlay;
		if (overlay == null) return;
		final targetAlpha = config.alpha ?? 0.5;
		if (transition == null || transition.match(None)) {
			overlay.alpha = targetAlpha;
			return;
		}
		final te = getTransitionDurationAndEasing(transition);
		final duration = config.fadeIn ?? te.duration;
		if (duration <= 0) {
			overlay.alpha = targetAlpha;
			return;
		}
		final tween = tweens.tween(overlay, duration, [Alpha(targetAlpha)], te.easing);
		tween.skipFirstDt = true;
	}

	/** Fade the overlay to `toAlpha`. Above 0 another dialog's overlay replaces it in the cleanup, so
	 *  with no fade to run it is left as it is rather than removed. */
	function tweenOverlayOut(config:ModalOverlayConfig, ?transition:ScreenTransition, toAlpha:Float = 0.0):Void {
		final overlay = modalOverlay;
		if (overlay == null) return;
		final replaced = toAlpha > 0;
		if (transition == null || transition.match(None)) {
			if (!replaced) removeModalOverlay();
			return;
		}
		final te = getTransitionDurationAndEasing(transition);
		final duration = config.fadeOut ?? te.duration;
		if (duration <= 0) {
			if (!replaced) removeModalOverlay();
			return;
		}
		tweens.cancelAll(overlay);
		tweens.tween(overlay, duration, [Alpha(toAlpha)], te.easing);
		// Actual removal happens in transitionCleanup
	}

	#if MULTIANIM_DEV
	public function hotReload(?resource:hxd.res.Resource):bh.multianim.dev.HotReload.ReloadReport {
		finalizeTransition();
		final startTime = haxe.Timer.stamp();

		// Determine which files to process
		// Matched by path: a caller's resource (DevBridge `reload {file}`) is a new object.
		var filesToProcess:Array<{resource:hxd.res.Resource, path:String}> = [];
		for (key => _ in builders) {
			if (resource != null && key.entry.path != resource.entry.path)
				continue;
			filesToProcess.push({resource: key, path: key.entry.path});
		}

		var lastReport:Null<bh.multianim.dev.HotReload.ReloadReport> = null;

		for (fileEntry in filesToProcess) {
			final path = fileEntry.path;

			// 1. Read file content via Heaps entry (uses absolute path internally)
			#if hl
			var content:String;
			try {
				content = fileEntry.resource.entry.getBytes().toString();
			} catch (_) {
				trace('[HotReload] Failed to read file: $path');
				continue;
			}
			final report = hotReloadFile(fileEntry.resource, path, content, startTime);
			if (report != null)
				lastReport = lastReport == null ? report : mergeReloadReports(lastReport, report);
			#end // hl
		}

		// A file the game never loaded itself, only an `import` of one it did, is read again as well.
		// Looked for after the files above: one of them read again may have loaded its imports anew.
		#if hl
		for (path => imported in importedOnly()) {
			if (resource != null && path != resource.entry.path)
				continue;
			var content:String;
			try {
				content = loader.loadHXDResource(path).entry.getBytes().toString();
			} catch (_) {
				trace('[HotReload] Failed to read file: $path');
				continue;
			}
			final report = hotReloadFile(null, path, content, startTime, imported);
			if (report != null)
				lastReport = lastReport == null ? report : mergeReloadReports(lastReport, report);
		}
		#end // hl

		if (lastReport == null)
			lastReport = unchangedReloadReport(resource != null ? resource.entry.path : "");

		return lastReport;
	}

	/** Reloads a loaded `.manim` from text the caller supplies instead of reading the file: a
	 *  browser page cannot read the file, so the DevBridge's `reload` passes `{file, content}` here.
	 *  Returns null when no loaded builder came from `path` (the resource path, e.g. `ui/menu.manim`). */
	public function hotReloadContent(path:String, content:String):Null<bh.multianim.dev.HotReload.ReloadReport> {
		for (resource => _ in builders) {
			if (resource.entry.path != path)
				continue;
			finalizeTransition();
			final report = hotReloadFile(resource, resource.entry.path, content, haxe.Timer.stamp());
			return report != null ? report : unchangedReloadReport(resource.entry.path);
		}
		// a file only imported, by its path as the import writes it
		final imported = importedOnly().get(path);
		if (imported != null) {
			finalizeTransition();
			final report = hotReloadFile(null, path, content, haxe.Timer.stamp(), imported);
			return report != null ? report : unchangedReloadReport(path);
		}
		return null;
	}

	/** The resource path of every loaded `.manim`, for an error that names what can be reloaded: the
	 *  files the game loaded, then those only imported by them. */
	public function loadedManimPaths():Array<String> {
		final paths = [for (resource => _ in builders) resource.entry.path];
		for (path => _ in importedOnly())
			paths.push(path);
		return paths;
	}

	/** The files the loaded files import (and those import) that the game did not load itself, each
	 *  by its path as the import writes it, with the builder made of it: a reload reads them too. */
	function importedOnly():Map<String, MultiAnimBuilder> {
		final found = new Map<String, MultiAnimBuilder>();
		final seen:Array<MultiAnimBuilder> = [];
		for (b in builders)
			importsOf(b, found, seen);
		for (resource in builders.keys())
			found.remove(resource.entry.path);
		return found;
	}

	/** Every builder in use: of the files the game loaded and of all they import. */
	function everyBuilder():Array<MultiAnimBuilder> {
		final seen:Array<MultiAnimBuilder> = [];
		final found = new Map<String, MultiAnimBuilder>();
		for (b in builders)
			importsOf(b, found, seen);
		return seen;
	}

	// A method, not a local function: one that calls itself fails null safety on a compilation
	// server's second compile (test/compile-server/twice.sh).
	static function importsOf(b:MultiAnimBuilder, found:Map<String, MultiAnimBuilder>, seen:Array<MultiAnimBuilder>):Void {
		if (seen.contains(b))
			return;
		seen.push(b);
		for (path => imported in b.importedFiles()) {
			found.set(path, imported);
			importsOf(imported, found, seen);
		}
	}

	/** One report for a reload of several files: it fails when any failed (with every file's errors),
	 *  and lists what each rebuilt — a later file's success no longer hides an earlier failure. */
	static function mergeReloadReports(a:bh.multianim.dev.HotReload.ReloadReport,
			b:bh.multianim.dev.HotReload.ReloadReport):bh.multianim.dev.HotReload.ReloadReport {
		return {
			success: a.success && b.success,
			file: a.file + ", " + b.file,
			fileType: b.fileType,
			programmablesRebuilt: a.programmablesRebuilt.concat(b.programmablesRebuilt),
			paramsAdded: a.paramsAdded.concat(b.paramsAdded),
			needsFullRestart: a.needsFullRestart != null ? a.needsFullRestart : b.needsFullRestart,
			errors: a.errors.concat(b.errors),
			rebuiltCount: a.rebuiltCount + b.rebuiltCount,
			elapsedMs: Math.max(a.elapsedMs, b.elapsedMs),
		};
	}

	function unchangedReloadReport(path:String):bh.multianim.dev.HotReload.ReloadReport {
		return {
			success: true,
			file: path,
			fileType: bh.multianim.dev.HotReload.ReloadFileType.Manim,
			programmablesRebuilt: [],
			paramsAdded: [],
			needsFullRestart: null,
			errors: [],
			rebuiltCount: 0,
			elapsedMs: 0,
		};
	}

	// Only a dynamicRef child is rebuilt with its host: a result the game put in a slot of another
	// is under it too, but nothing rebuilds it but its own handle. A method, not a local function
	// of hotReloadFile: a local function that calls itself fails null safety on a compilation
	// server's second compile (test/compile-server/twice.sh).
	static function isDynamicRefChildOf(child:BuilderResult, host:BuilderResult):Bool {
		final refs = host.dynamicRefs;
		if (refs == null) return false;
		for (arr in refs)
			for (r in arr)
				if (r == child || isDynamicRefChildOf(child, r))
					return true;
		return false;
	}

	/** Reloads one loaded `.manim` from `content`. Returns null when the content is unchanged
	 *  (same hash as when last loaded), else the report it also sent to the reload listeners.
	 *  `resource` is the file's among `builders`; null for a file the game did not load itself, only
	 *  imported by one it did, whose builder is then `importedAs`. */
	function hotReloadFile(resource:Null<hxd.res.Resource>, path:String, content:String, startTime:Float,
			?importedAs:MultiAnimBuilder):Null<bh.multianim.dev.HotReload.ReloadReport> {

		// 2. Content hash check — skip if unchanged
		if (!fileChangeDetector.hasChanged(path, content))
			return null;

		// 3. Notify ReloadStarted
		notifyReloadListeners(bh.multianim.dev.HotReload.ReloadEvent.ReloadStarted(path, bh.multianim.dev.HotReload.ReloadFileType.Manim));

		// 4. Try re-parse
		var newBuilder:MultiAnimBuilder;
		try {
			final byteData = ByteData.ofString(content);
			newBuilder = MultiAnimBuilder.load(byteData, loader, path);
		} catch (e:Dynamic) {
			// catch (e:Dynamic): a bare `catch (e)` wraps the parser's InvalidSyntax (not a
			// haxe.Exception) in haxe.ValueException, and the report loses its type and position.
			final report = makeHotReloadFailReport(path, e);
			notifyReloadListeners(bh.multianim.dev.HotReload.ReloadEvent.ReloadFailed(report));
			return report;
		}

		// 5. Signature check for each live handle
		final handles = hotReloadRegistry.getHandles(path);
		final oldBuilder:Null<MultiAnimBuilder> = resource != null ? builders.get(resource) : importedAs;
		var needsRestart:Null<String> = null;
		var paramsAdded:Array<String> = [];

		if (oldBuilder != null) {
			for (handle in handles) {
				// reloadable=false handles never rebuild, so their signature
				// compatibility must not block the reload of everything else.
				if (!handle.result.reloadable)
					continue;
				final oldDefs = oldBuilder.getParameterDefinitions(handle.programmableName);
				final newDefs = newBuilder.getParameterDefinitions(handle.programmableName);
				final restartReason = bh.multianim.dev.HotReload.SignatureChecker.check(oldDefs, newDefs);
				if (restartReason != null) {
					needsRestart = restartReason;
					break;
				}
				for (added in bh.multianim.dev.HotReload.SignatureChecker.getAddedParams(oldDefs, newDefs))
					if (!paramsAdded.contains(added))
						paramsAdded.push(added);
			}
		}

		if (needsRestart != null) {
			final restartMsg:String = needsRestart;
			final report:bh.multianim.dev.HotReload.ReloadReport = {
				success: false,
				file: path,
				fileType: bh.multianim.dev.HotReload.ReloadFileType.Manim,
				programmablesRebuilt: [],
				paramsAdded: [],
				needsFullRestart: restartMsg,
				errors: [{
					message: restartMsg,
					file: path,
					line: 0,
					col: 0,
					errorType: bh.multianim.dev.HotReload.ReloadErrorType.SignatureIncompatible,
					context: null,
				}],
				rebuiltCount: 0,
				elapsedMs: 0,
			};
			notifyReloadListeners(bh.multianim.dev.HotReload.ReloadEvent.ReloadNeedsRestart(report));
			return report;
		}

		// 6. Replace cached builder; the file's cursors are registered again and its sounds, mix and
		// music blocks taken again (a bank of the same name replaced; a cursor, bank or music block
		// the file dropped is removed, its name free; the mix keeps its VCA levels and snapshots on).
		// The screens' audio is applied again, as a mode change would: a `dialog` snapshot the
		// reload added goes on under an open dialog.
		// The file's builder from now on: what is built from it animates its transitions, as with
		// the builder buildFromResource made
		newBuilder.tweenManager = tweens;
		// a file that imports this one builds from it as read again: what a line of it names when it
		// starts to hold is the import's block as it is now. Every builder in use, an import's too
		// (listed before this file's builder is replaced: one only imported is reached through the old)
		final importers = everyBuilder();
		// Its blocks are taken before it is anyone's builder: a file that cannot take them (a name
		// another file has, a block that cannot be built, a cursor's tile) is refused as one that does
		// not parse is, the file as it was. The manager, the loader and the files that import it keep
		// the builder they had, and the hash stays the accepted text's, so the file set back to it is
		// unchanged and the next edit is read.
		final importsWere = importsTaken.copy();
		final cursorsBegun:Array<MultiAnimBuilder> = [];
		final soundsBegun:Array<MultiAnimBuilder> = [];
		var taken:Int;
		try {
			checkBlockNames(newBuilder, resource == null, []);
			// an import's blocks are taken as an import's: once, whichever file names it next
			if (resource == null && oldBuilder != null)
				importsTaken.remove(oldBuilder);
			taken = takeBlocksOf(newBuilder, resource == null, [], cursorsBegun, soundsBegun);
		} catch (e:Dynamic) {
			final report = makeHotReloadFailReport(path, e);
			report.errors[0].context = "blocks";
			try {
				// what the refused file had begun to take is put back: its own blocks the old builder's
				// again, an import it alone brought dropped (one in use before keeps what it has)
				importsTaken.resize(0);
				for (b in importsWere)
					importsTaken.push(b);
				for (b in cursorsBegun) {
					if (b == newBuilder) {
						if (oldBuilder != null)
							oldBuilder.registerCursors();
						else
							bh.base.CursorManager.unregisterDroppedBy(b.sourceName, []);
					} else if (!importers.contains(b))
						bh.base.CursorManager.unregisterDroppedBy(b.sourceName, []);
				}
				for (b in soundsBegun) {
					if (b == newBuilder && oldBuilder != null)
						audio.addBanks(oldBuilder);
					else if (b == newBuilder || !importers.contains(b))
						audio.dropBlocksOf(b.sourceName);
				}
			} catch (again:Dynamic) {
				report.errors.push(makeHotReloadFailError(path, "putting the file's blocks back", again));
			}
			notifyReloadListeners(bh.multianim.dev.HotReload.ReloadEvent.ReloadFailed(report));
			return report;
		}
		if (resource != null)
			builders.set(resource, newBuilder);
		loader.replaceMultiAnim(path, newBuilder);
		for (other in importers)
			if (other != newBuilder)
				other.importReplaced(path, oldBuilder, newBuilder);
		if (taken > 0)
			applyScreenAudio(mode);

		// 7. Update content hash
		fileChangeDetector.updateHash(path, content);

		// 8. Notify transient-build consumers. The builder is swapped already: what fails here fails
		// the report and leaves that consumer as it was, and the rest of the reload goes on.
		final replacedErrors:Array<bh.multianim.dev.HotReload.ReloadError> = [];
		for (consumer in builderConsumers) {
			try {
				consumer.onBuilderReplaced(path, newBuilder);
			} catch (e:Dynamic) {
				replacedErrors.push(makeHotReloadFailError(path, "builder consumer", e));
			}
		}
		// The tile maps from this file in a scene are read again in place (rows, tileset, decor; the
		// actors stay), as consumers are. Called once the screens of this file are reloaded: their
		// load() builds its maps anew from the new builder and the old ones leave the scene, so none is
		// drawn twice (and refreshTilemap leaves a map already read from this parse alone). A map that
		// cannot be read fails the report and stays as it was.
		function refreshTilemaps():Void {
			bh.base.TileMap.builderReplaced(path, map -> {
				try {
					newBuilder.refreshTilemap(map);
				} catch (e:Dynamic) {
					replacedErrors.push(makeHotReloadFailError(path, 'tilemap:' + map.mapName, e));
				}
			});
		}

		// The 3D things from this file in use are read again in place, as the tile maps are (a scene
		// with its things, a look, a camera, a thing, particles: `Live3D`). Called once the screens of
		// this file are reloaded: a screen's own view3d is built anew by its load(), and the old one
		// has left the scene. One that cannot be read fails the report and stays as it was.
		function refresh3D():Void {
			bh.multianim.Live3D.builderReplaced(path, newBuilder, (label, e) -> replacedErrors.push(makeHotReloadFailError(path, label, e)));
		}

		// 9. Determine reload strategy: per-file nuclear for screens, in-place for non-screen handles.
		// A copy: reloading a screen removes it from this list and its load() adds it back.
		final screensForFile = screenSourceMap.get(path)?.copy();

		if (screensForFile != null && screensForFile.length > 0) {
			// Per-file nuclear: clear + reload only affected screens
			trace('[HotReload] Reloading ' + screensForFile.length + ' screen(s) for $path');

			// Unregister all handles for this path to prevent stale sentinel firing during clear
			for (handle in handles)
				hotReloadRegistry.unregister(handle);

			loader.clearCache();
			var screenErrors:Array<bh.multianim.dev.HotReload.ReloadError> = [];
			for (screen in screensForFile) {
				for (name => s in configuredScreens) {
					if (s == screen) {
						screen.clear();
						clearScreenFromSourceMap(screen);
						currentlyLoadingScreen = screen;
						try {
							screen.load();
							failedScreens.remove(name);
						} catch (e:Dynamic) {
							failedScreens[name] = Std.string(e);
							trace('[HotReload] Failed to reload screen $name: $e');
							screenErrors.push(makeHotReloadFailError(path, 'screen:$name', e));
						}
						currentlyLoadingScreen = null;
						break;
					}
				}
			}
			// A screen whose re-entry throws fails the report like one whose load threw
			try {
				updateScreenMode(this.mode);
			} catch (e:Dynamic) {
				screenErrors.push(makeHotReloadFailError(path, "screen mode", e));
			}
			refreshTilemaps();
			refresh3D();

			// A screen that failed to reload retries on the next reload of the same text.
			final errors = replacedErrors.concat(screenErrors);
			if (errors.length > 0)
				fileChangeDetector.invalidate(path);
			final elapsed = (haxe.Timer.stamp() - startTime) * 1000;
			final report:bh.multianim.dev.HotReload.ReloadReport = {
				success: errors.length == 0,
				file: path,
				fileType: bh.multianim.dev.HotReload.ReloadFileType.Manim,
				programmablesRebuilt: [],
				paramsAdded: paramsAdded,
				needsFullRestart: null,
				errors: errors,
				rebuiltCount: 0,
				elapsedMs: elapsed,
			};
			notifyReloadListeners(errors.length == 0
				? bh.multianim.dev.HotReload.ReloadEvent.ReloadSucceeded(report)
				: bh.multianim.dev.HotReload.ReloadEvent.ReloadFailed(report));
			return report;
		}

		refreshTilemaps();
		refresh3D();

		if (handles.length == 0) {
			// No screens and no handles: transient builds only, builder already replaced
			trace('[HotReload] Builder replaced for $path (no screens or handles)');
			final elapsed = (haxe.Timer.stamp() - startTime) * 1000;
			final report:bh.multianim.dev.HotReload.ReloadReport = {
				success: replacedErrors.length == 0,
				file: path,
				fileType: bh.multianim.dev.HotReload.ReloadFileType.Manim,
				programmablesRebuilt: [],
				paramsAdded: paramsAdded,
				needsFullRestart: null,
				errors: replacedErrors,
				rebuiltCount: 0,
				elapsedMs: elapsed,
			};
			if (report.success)
				notifyReloadListeners(bh.multianim.dev.HotReload.ReloadEvent.ReloadSucceeded(report));
			else {
				fileChangeDetector.invalidate(path);
				notifyReloadListeners(bh.multianim.dev.HotReload.ReloadEvent.ReloadFailed(report));
			}
			return report;
		}

		// 10. In-place rebuild for non-screen incremental handles
		final rebuiltNames:Array<String> = [];
		var buildErrors:Array<bh.multianim.dev.HotReload.ReloadError> = replacedErrors.copy();
		var pendingCallbacks:Array<bh.multianim.dev.HotReload.ReloadReport->Void> = [];

		// A dynamicRef child of another result reloaded here is rebuilt with it (and the kept child
		// adopts the rebuilt one): rebuilding it on its own first would be thrown away. Its handle is
		// taken over by the rebuilt child's, or released below when its site is gone.
		function isUnder(obj:h2d.Object, ancestor:h2d.Object):Bool {
			var p = obj.parent;
			while (p != null) {
				if (p == ancestor) return true;
				p = p.parent;
			}
			return false;
		}
		final nestedHandles:Array<bh.multianim.dev.HotReload.ReloadableHandle> = [];
		for (handle in handles)
			for (other in handles)
				if (other != handle && isUnder(handle.result.object, other.result.object)
					&& isDynamicRefChildOf(handle.result, other.result)) {
					nestedHandles.push(handle);
					break;
				}
		final hostResults:Array<BuilderResult> = [];

		for (handle in handles) {
			if (nestedHandles.contains(handle))
				continue;
			// let go since the list was taken (a 3D thing read again above made its pins anew): it is
			// no one's to build again
			if (handle.disposed)
				continue;
			final oldResult = handle.result;

			// result.reloadable = false is the documented opt-out
			// (docs/hot-reload.md): callers set it after buildWithParameters
			// returns, so it must be honored here, per reload. The handle stays
			// registered — flipping the flag back to true re-enables reload.
			if (!oldResult.reloadable)
				continue;

			// Snapshot state
			final snapshot = bh.multianim.dev.HotReload.StateSnapshotter.capture(oldResult);

			// Build the replacement and restore its state first; the live result is not touched
			// until that succeeded. Wrap params to reuse captured placeholder objects instead of
			// re-invoking callbacks (the wrapped callbacks move them into the new tree, so a failed
			// build puts them back). devBuilderParams works even for non-incremental builds.
			var rebuilt:BuilderResult;
			var builtForCleanup:Null<BuilderResult> = null;
			final oldBuilderParams = oldResult.devBuilderParams;
			final capturedPlaceholders = oldResult.devCapturedPlaceholders;
			final placeholderHomes = bh.multianim.dev.HotReload.PlaceholderReuser.recordHomes(capturedPlaceholders ?? []);
			final reloadBuilderParams = if (oldBuilderParams != null && capturedPlaceholders != null && capturedPlaceholders.length > 0)
				bh.multianim.dev.HotReload.PlaceholderReuser.wrapBuilderParams(oldBuilderParams, capturedPlaceholders);
			else
				oldBuilderParams;
			try {
				final built = newBuilder.buildWithParameters(
					handle.programmableName,
					bh.multianim.dev.HotReload.StateRestorer.snapshotToInputMap(snapshot.params, newBuilder.getParameterDefinitions(handle.programmableName)),
					reloadBuilderParams,
					null,
					true
				);
				builtForCleanup = built;
				bh.multianim.dev.HotReload.StateRestorer.restoreState(built, snapshot);
				rebuilt = built;
			} catch (e) {
				// The live result stays as it was: registered, its tree and slot contents in place.
				bh.multianim.dev.HotReload.PlaceholderReuser.putBack(placeholderHomes);
				final failed = builtForCleanup;
				if (failed != null && failed.reloadHandle != null)
					hotReloadRegistry.unregister(failed.reloadHandle);
				buildErrors.push(makeHotReloadFailError(path, handle.programmableName, e));
				continue;
			}

			// Commit. The new result auto-registered itself; the stable result is registered again below.
			if (rebuilt.reloadHandle != null) {
				bh.multianim.dev.HotReload.ReloadableRegistry.removeSentinel(rebuilt.object);
				hotReloadRegistry.unregister(rebuilt.reloadHandle);
			}
			bh.multianim.dev.HotReload.ReloadableRegistry.removeSentinel(oldResult.object);
			hotReloadRegistry.unregister(handle);

			// Lift slot contents (the result's and its dynamicRef children's) out of the old tree
			// without Heaps' onRemove teardown, show the rebuilt root inside the stable object the
			// game holds, then put the contents into the new (now live) slots.
			bh.multianim.dev.HotReload.StateRestorer.detachSlotContents(snapshot);
			final stableObject = oldResult.object;
			bh.multianim.dev.HotReload.SceneSwapper.nest(stableObject, rebuilt.object, oldResult.devBuilderRootProps);
			bh.multianim.dev.HotReload.StateRestorer.moveSlotContents(rebuilt, snapshot);

			// Adopt non-scene internals (incrementalContext, names, slots, etc.) but keep
			// oldResult.object — the stable scene node, now a plain container of the rebuilt root.
			oldResult.adoptFrom(rebuilt);
			oldResult.object = stableObject;
			oldResult.devBuilderRootProps = [];

			// Re-register the stable result (plants sentinel on oldResult.object)
			oldResult.reloadHandle = hotReloadRegistry.register(path, oldResult, handle.programmableName);

			hostResults.push(oldResult);

			// Listeners that track the result's interactives (screen sync, card-hand resync) see the
			// rebuilt objects now. One that throws fails the report (and the same text is tried again)
			// but stops neither the other listeners' results nor the rest of the reload.
			try {
				oldResult.fireRebuildListeners();
			} catch (e:Dynamic) {
				buildErrors.push(makeHotReloadFailError(path, handle.programmableName + " rebuild listener", e));
			}

			// Fire onReload callback if set (for any extra game-side bookkeeping)
			final reloadCb = oldResult.onReload;
			if (reloadCb != null) {
				final stableResult = oldResult;
				pendingCallbacks.push((report) -> {
					try {
						reloadCb(stableResult, report);
					} catch (cbError) {
						trace('[HotReload] onReload callback threw: $cbError');
					}
				});
			}

			rebuiltNames.push(handle.programmableName);
		}

		// The handle of a nested child the rebuild discarded (its site gone, or its result not taken
		// over by a kept one) is released: its old tree is out of every live result
		for (nested in nestedHandles) {
			if (nested.disposed) continue;
			var live = false;
			for (host in hostResults)
				if (isUnder(nested.result.object, host.object)) {
					live = true;
					break;
				}
			if (!live && hostResults.length > 0)
				hotReloadRegistry.unregister(nested);
		}

		final elapsed = (haxe.Timer.stamp() - startTime) * 1000;
		final lastReport:bh.multianim.dev.HotReload.ReloadReport = {
			success: buildErrors.length == 0,
			file: path,
			fileType: bh.multianim.dev.HotReload.ReloadFileType.Manim,
			programmablesRebuilt: rebuiltNames,
			paramsAdded: paramsAdded,
			needsFullRestart: null,
			errors: buildErrors,
			rebuiltCount: rebuiltNames.length,
			elapsedMs: elapsed,
		};

		// Fire deferred onReload callbacks with final report
		for (cb in pendingCallbacks)
			cb(lastReport);

		// A result that failed to rebuild still shows the old text: forget the new text's hash so
		// reloading the same text retries instead of reporting it unchanged.
		if (!lastReport.success)
			fileChangeDetector.invalidate(path);

		if (lastReport.success)
			notifyReloadListeners(bh.multianim.dev.HotReload.ReloadEvent.ReloadSucceeded(lastReport));
		else
			notifyReloadListeners(bh.multianim.dev.HotReload.ReloadEvent.ReloadFailed(lastReport));
		return lastReport;
	}

	public function addReloadListener(listener:bh.multianim.dev.HotReload.ReloadListener):Void {
		reloadListeners.push(listener);
	}

	public function removeReloadListener(listener:bh.multianim.dev.HotReload.ReloadListener):Void {
		reloadListeners.remove(listener);
	}

	public function addBuilderConsumer(consumer:bh.multianim.dev.HotReload.IBuilderConsumer):Void {
		builderConsumers.push(consumer);
	}

	public function removeBuilderConsumer(consumer:bh.multianim.dev.HotReload.IBuilderConsumer):Void {
		builderConsumers.remove(consumer);
	}

	function notifyReloadListeners(event:bh.multianim.dev.HotReload.ReloadEvent):Void {
		for (l in reloadListeners)
			l(event);
	}

	function makeHotReloadFailError(path:String, context:String, e:Dynamic):bh.multianim.dev.HotReload.ReloadError {
		e = thrownValue(e);
		if (Std.isOfType(e, ParseError)) {
			final ex = cast(e, ParseError);
			return {
				message: ex.toString(),
				file: ex.pos.psource,
				line: ex.pos.line,
				col: ex.pos.col,
				errorType: bh.multianim.dev.HotReload.ReloadErrorType.ParseError,
				context: context,
			};
		} else if (Std.isOfType(e, BuilderError)) {
			final ex = cast(e, BuilderError);
			final pos = ex.parsedPos();
			return {
				message: ex.toString(),
				file: pos != null ? pos.file : path,
				line: pos != null ? pos.line : 0,
				col: pos != null ? pos.col : 0,
				errorType: bh.multianim.dev.HotReload.ReloadErrorType.BuildError,
				context: context,
			};
		} else {
			final ex:Null<haxe.Exception> = Std.downcast(e, haxe.Exception);
			final msg = ex != null ? ex.message + '\n' + ex.stack : Std.string(e);
			return {
				message: msg,
				file: path,
				line: 0,
				col: 0,
				errorType: bh.multianim.dev.HotReload.ReloadErrorType.BuildError,
				context: context,
			};
		}
	}

	function makeHotReloadFailReport(path:String, e:Dynamic):bh.multianim.dev.HotReload.ReloadReport {
		return {
			success: false,
			file: path,
			fileType: bh.multianim.dev.HotReload.ReloadFileType.Manim,
			programmablesRebuilt: [],
			paramsAdded: [],
			needsFullRestart: null,
			errors: [makeHotReloadFailError(path, "parse", e)],
			rebuiltCount: 0,
			elapsedMs: 0,
		};
	}

	function clearScreenFromSourceMap(screen:UIScreen):Void {
		for (path => list in screenSourceMap) {
			list.remove(screen);
			if (list.length == 0)
				screenSourceMap.remove(path);
		}
	}
	#end

	/** The value that was thrown. A bare `catch (e)` wraps a thrown value that is not a
	 *  haxe.Exception (the parsers' ParseError subclasses) in haxe.ValueException. */
	static function thrownValue(e:Dynamic):Dynamic {
		return Std.isOfType(e, haxe.ValueException) ? (cast e : haxe.ValueException).value : e;
	}

	#if MULTIANIM_STRICT
	function strictFail(context:String, e:Dynamic):Void {
		var msg = new StringBuf();
		msg.add("=== MANIM STRICT ERROR ===\n");
		msg.add('context: $context\n');

		e = thrownValue(e);
		if (Std.isOfType(e, ParseError)) {
			final err = cast(e, ParseError);
			msg.add('file: ' + err.pos.psource + '\n');
			msg.add('line: ' + err.pos.line + '\n');
			msg.add('col: ' + err.pos.col + '\n');
			msg.add('error: ' + err.toString() + '\n');
		} else if (Std.isOfType(e, BuilderError)) {
			final err = cast(e, BuilderError);
			final pos = err.parsedPos();
			if (pos != null) {
				msg.add('file: ' + pos.file + '\n');
				msg.add('line: ' + pos.line + '\n');
				msg.add('col: ' + pos.col + '\n');
			}
			if (err.code != null) msg.add('code: ' + err.code + '\n');
			msg.add('error: ' + err.toString() + '\n');
		} else {
			msg.add('error: $e\n');
		}

		msg.add("=== END MANIM STRICT ERROR ===\n");
		#if sys
		Sys.stderr().writeString(msg.toString());
		Sys.stderr().flush();
		Sys.exit(1);
		#else
		// No stderr or exit code in a browser page: keep the report and fail loudly instead.
		throw new haxe.Exception(msg.toString());
		#end
	}
	#end
}

/** Counts the tweens of a transition still running and ends it after the last: the count starts at
 *  one for the setting-up, so a tween that ends while the others are made cannot end it early. */
private class TransitionEnding {
	public var pending = 1;
	final onEnd:Void -> Void;

	public function new(onEnd:Void -> Void) {
		this.onEnd = onEnd;
	}

	/** Every tween is made. */
	public function started():Void {
		ended();
	}

	public function ended():Void {
		pending--;
		if (pending == 0)
			onEnd();
	}
}
