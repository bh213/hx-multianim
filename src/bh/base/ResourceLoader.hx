package bh.base;

import bh.multianim.MultiAnimBuilder;
import bh.multianim.MultiAnimParser.GeneratedTileType;
import bh.multianim.MultiAnimParser.PlaceholderTypes;
import h2d.Font;
import bh.stateanim.AnimationSM;
import bh.stateanim.AnimParser.AnimationStateSelector;
import hxd.res.Atlas;
import h2d.Tile;
import bh.stateanim.AnimParser;

enum ResolvedGeneratedTileType {
    Cross(width:Int, height:Int, color:Int, thickness:Int);
	SolidColor(width:Int, height:Int, color:Int);
	SolidColorWithText(width:Int, height:Int, color:Int, text:String, textColor:Int, font:String);
	AutotileRegionSheet(baseTile:h2d.Tile, regionX:Int, regionY:Int, regionW:Int, regionH:Int, tileSize:Int, tileCount:Int, scale:Int, font:String, fontColor:Int, margin:Int, spacing:Int);
}

interface ResourceLoader {
    function loadSheet2(sheetName:String):bh.base.Atlas2;
    function loadSheet(sheetName:String):hxd.res.Atlas;
	function loadTile(filename:String):h2d.Tile;
    function loadMultiAnim(resourceFilename:String):MultiAnimBuilder;
    function loadHXDResource(filename:String):hxd.res.Any;
    function loadFont(font:String):h2d.Font;
    /** A sound by its resource path (`sound/coin.wav`), loaded once and shared: `play()` it as often
     *  as wanted, every play its own channel. */
    function loadSound(filename:String):hxd.res.Sound;
    /** The audio the sounds of an `.anim` file play through (the screen manager's); null where
     *  nothing plays (a loader of its own, a test). */
    function getAudio():Null<bh.audio.Audio>;
    /** A 3D model by its resource path (`chars/knight.hmd`), read once and shared: every
     *  `programmable3d` of it makes an object of its own from it. */
    function loadModel(filename:String):Model3D;
    function loadAnimParser(filename:String):AnimParserResult;
    function createAnimSM(filename:String, selector:AnimationStateSelector):AnimationSM;
    function getOrCreatePlaceholder(key: ResolvedGeneratedTileType, builder:ResolvedGeneratedTileType->h2d.Tile):h2d.Tile;
    /** A library's own cache on this loader, by the library's `name`: made by `make` the first time it is asked for,
     *  and dropped by `clearCache` (the next ask makes a new one). For a library that loads a kind of file of its own
     *  through the loader (an integration point's library, its files). */
    function libraryCache<T>(name:String, make:() -> T):T;
}


class CachingResourceLoader implements ResourceLoader {

	#if MULTIANIM_DEV
	public var hotReloadRegistry:Null<bh.multianim.dev.HotReload.ReloadableRegistry> = null;
	public var fileChangeDetector:Null<bh.multianim.dev.HotReload.FileChangeDetector> = null;

	/** Returns cached resource names by category. Used by DevBridge. */
	public function getCacheKeys():{sheets:Array<String>, fonts:Array<String>, manimFiles:Array<String>, animFiles:Array<String>, sounds:Array<String>} {
		var sheets:Array<String> = [];
		var fonts:Array<String> = [];
		var manimFiles:Array<String> = [];
		var animFiles:Array<String> = [];
		var sounds:Array<String> = [];
		for (name => _ in atlas2Cache) sheets.push(name);
		for (name => _ in atlasCache) sheets.push(name);
		for (name => _ in fontCache) fonts.push(name);
		for (name => _ in multiAnimCache) manimFiles.push(name);
		for (name => _ in animSMCache) animFiles.push(name);
		for (name => _ in soundCache) sounds.push(name);
		return {sheets: sheets, fonts: fonts, manimFiles: manimFiles, animFiles: animFiles, sounds: sounds};
	}
	#end

    var animSMCache:Map<String, AnimParserResult> = [];
    var soundCache:Map<String, hxd.res.Sound> = [];
    var modelCache:Map<String, Model3D> = [];
    var hmdCache:Null<h3d.prim.ModelCache> = null;

    /** The audio an `.anim`'s `sounds { }` play through; `ScreenManager` sets its own here. */
    public var audio:Null<bh.audio.Audio> = null;

    public function getAudio():Null<bh.audio.Audio> {
        return audio;
    }
    var multiAnimCache:Map<String, MultiAnimBuilder> = [];
    var tileCache:Map<String, h2d.Tile> = [];
    var placeholderCache:Map<ResolvedGeneratedTileType, h2d.Tile> = [];
    var atlas2Cache:Map<String, Atlas2> = [];
    var atlasCache:Map<String, Atlas> = [];
    var fontCache:Map<String, h2d.Font> = [];
    var multiAnimCycleDetection = [];
    var libraryCaches:Map<String, Dynamic> = [];
    public function new() {
    }

    public function libraryCache<T>(name:String, make:() -> T):T {
        if (libraryCaches.exists(name))
            return libraryCaches.get(name);
        final made = make();
        libraryCaches.set(name, made);
        return made;
    }

	
    public dynamic function loadSheet2Impl(sheetName:String):Atlas2 {
		throw new haxe.exceptions.NotImplementedException();
	}

	public dynamic function loadSheetImpl(sheetName:String):Atlas {
		throw new haxe.exceptions.NotImplementedException();
	}

	public dynamic function loadTileImpl(filename:String):Tile {
		var res:hxd.res.Any = loadHXDResourceImpl(filename);
        if (res == null) throw 'could not load resource "$filename';
        return res.toTile();
	}

    public dynamic function loadMultiAnimImpl(name:String):MultiAnimBuilder {
        throw new haxe.exceptions.NotImplementedException();
    }

    public dynamic function loadHXDResourceImpl(filename:String):hxd.res.Any {
		throw new haxe.exceptions.NotImplementedException();
	}

    public dynamic function loadFontImpl(font:String):h2d.Font {
		throw new haxe.exceptions.NotImplementedException();
	}

    /** Reads the sound through `loadHXDResourceImpl` (hxd.Res on HashLink, an embedded resource or
     *  the page's file loader on JS), so a loader that loads any resource loads sounds too; replace
     *  it to fetch sounds from elsewhere. */
    public dynamic function loadSoundImpl(filename:String):hxd.res.Sound {
        var res:hxd.res.Any = loadHXDResourceImpl(filename);
        if (res == null) throw 'could not load sound "$filename"';
        return res.toSound();
    }

    /** Reads the model as Heaps' own format (HMD, or what Heaps converts to it) through
     *  `loadHXDResourceImpl`, its textures by the paths it names beside it. Replace it to read
     *  another format: return a `Model3D` over whatever reads it (a glTF reader, say). */
    public dynamic function loadModelImpl(filename:String):Model3D {
        var res:hxd.res.Any = loadHXDResourceImpl(filename);
        if (res == null) throw 'could not load model "$filename"';
        final model = res.toModel();
        var cache = hmdCache;
        if (cache == null) {
            cache = new h3d.prim.ModelCache();
            hmdCache = cache;
        }
        final models = cache;
        return Model3D.ofHmd(filename, models.loadLibrary(model), path -> models.loadTexture(model, path));
    }

	public dynamic function loadAnimSMImpl(filename:String):AnimParserResult {
		throw new haxe.exceptions.NotImplementedException();
	}

    function  cachedGet<T, K>(cache:Map<K, T>, cacheKey:K, get:K->Null<T>) {
        var value = cache.get(cacheKey);
        if (value == null) {
            value = get(cacheKey);
            cache.set(cacheKey, value);
        }
        return value;
    }
    
    
    public function loadSheet2(sheetName:String):Atlas2 {
        return cachedGet(atlas2Cache, sheetName, sheetName->loadSheet2Impl(sheetName));
	}

	public function loadSheet(sheetName:String):Atlas {
        return cachedGet(atlasCache, sheetName, sheetName->loadSheetImpl(sheetName));
	}

	public function loadTile(filename:String):Tile {
        var tile = cachedGet(tileCache, filename, filename->loadTileImpl(filename));
        return tile.clone();
	}

    public function loadFont(fontName:String):h2d.Font {
        return cachedGet(fontCache, fontName, fontname->loadFontImpl(fontname));
	}

    public function loadSound(filename:String):hxd.res.Sound {
        return cachedGet(soundCache, filename, filename->loadSoundImpl(filename));
	}

    public function loadModel(filename:String):Model3D {
        return cachedGet(modelCache, filename, filename->loadModelImpl(filename));
	}

    public function loadAnimParser(filename:String):AnimParserResult {
        return cachedGet(animSMCache, filename, filename->loadAnimSMImpl(filename));
    }
	public function createAnimSM(filename:String, selector:AnimationStateSelector):AnimationSM {
        try {
            final parser = loadAnimParser(filename);
            return parser.createAnimSM(selector);
        } catch(e) {
            throw 'could not load animSM "$filename": $e';
        }
	}

    public function clearCache() {
        animSMCache.clear();
        tileCache.clear();
        atlasCache.clear();
        atlas2Cache.clear();
        fontCache.clear();
        soundCache.clear();
        // Dropped, not disposed: an object built before the reload still draws from them
        modelCache.clear();
        hmdCache = null;
        placeholderCache.clear();
        multiAnimCache.clear();
        multiAnimCycleDetection = [];
        // Dropped, not disposed: an object built before the reload may still draw from what they hold
        libraryCaches.clear();
    }

	public function getOrCreatePlaceholder(key:ResolvedGeneratedTileType, builderFunction:ResolvedGeneratedTileType -> Tile):Tile {
        return cachedGet(placeholderCache, key, builderFunction);
	}

	public function loadHXDResource(filename:String):hxd.res.Any {
		return loadHXDResourceImpl(filename);
	}

    public function loadMultiAnim(resourceFilename:String):MultiAnimBuilder {

        var key = resourceFilename;
        if (multiAnimCycleDetection.contains(key)) throw 'cyclic dependency in multiAnim $key: path $multiAnimCycleDetection';
        multiAnimCycleDetection.push(key);

        var retVal = try {
            cachedGet(multiAnimCache, key, k ->loadMultiAnimImpl(k));
        } catch (e) {
            // A failed load must leave the path, or every retry reports a cyclic dependency.
            multiAnimCycleDetection.remove(key);
            throw e;
        }

        multiAnimCycleDetection.remove(key);
        return retVal;
    }

	#if MULTIANIM_DEV
	public function replaceMultiAnim(path:String, builder:MultiAnimBuilder):Void {
		final was = multiAnimCache.get(path);
		multiAnimCache.set(path, builder);
		// every loaded file that imports this one builds from it as read again
		for (other in multiAnimCache)
			if (other != builder)
				other.importReplaced(path, was, builder);
	}
	#end
}
