package bh.base;

// https://www.codeandweb.com/texturepacker/documentation/custom-exporter#preparations-before-creating-your-own-exporter
import h2d.ScaleGrid;
import bh.stateanim.AnimationFrame;
import bh.base.Smooth.SmoothTextures;

/** `framed`: drawn alone in its untrimmed frame (`origin: frame`), see `AnimationFrame.framed`. **/
typedef AtlasEntry = { t : h2d.Tile, width : Int, height : Int, offsetX: Int, offsetY:Int, split:Array<Int>, ?framed:Bool };

/** Whether an `origin:` value places the picture in its frame: `frame` or `trimmed`, any other an error. **/
function originIsFrame(value:String, where:String):Bool {
	return switch StringTools.trim(value) {
		case "frame": true;
		case "trimmed": false;
		case other: throw where + ': origin is frame or trimmed, got "' + other + '"';
	}
}

interface IAtlas2 {
	function get(name:String):AnimationFrame;
	function getAnim(?name:String):Array<AnimationFrame>;
	/** Frame `index` (0: a name's first) of `name` as the atlas holds it, nothing made: null when the
	 *  name or the frame is not in the atlas. */
	function getEntry(name:String, index:Int):Null<AtlasEntry>;
	/** A `ScaleGrid` of frame `index` (0 by default) of the nine-patch `name`; null when the name
	 *  or the frame is not in the atlas; throws when the entry has no (or a bad) `split`. */
	function getNinePatch(name:String, ?index:Int):ScaleGrid;
	/** How many frames the name has (0 when it is not in the atlas). */
	function ninePatchFrameCount(name:String):Int;
	function getContents():Map<String, Array<AtlasEntry>>;
	/** The image file a picture of this atlas is cut from (its page), for reading its pixels on the
	 *  CPU (an RPG Maker autotile's block); null when unknown. */
	function pagePathOf(tile:h2d.Tile):Null<String>;
}

/** The `ScaleGrid` for one atlas entry, or null for a missing one. Shared by every atlas. */
function ninePatchOfEntry(name:String, entries:Null<Array<AtlasEntry>>, index:Int):Null<ScaleGrid> {
	if (entries == null || index < 0 || index >= entries.length)
		return null;
	final t = entries[index];
	if (t == null)
		return null;
	final splitLen = t.split.length;
	if (splitLen > 0) {
		if (splitLen != 4)
			throw '$name has invalid 9-patch: ' + t.split;
		return new ScaleGrid(t.t, t.split[0], t.split[2], t.split[1], t.split[3]);
	}
	throw '$name is not a 9-patch';
}

class InlineAtlas2 implements IAtlas2 {
	var contents:Map<String, Array<AtlasEntry>>;
	final pagePath:Null<String>;

	/** `pagePath`: the image every entry is cut from, when known. */
	public function new(contents:Map<String, Array<AtlasEntry>>, ?pagePath:String) {
		this.contents = contents;
		this.pagePath = pagePath;
	}

	public function pagePathOf(tile:h2d.Tile):Null<String> {
		return pagePath;
	}

	public function getEntry(name:String, index:Int):Null<AtlasEntry> {
		final c = contents.get(name);
		return c == null || index < 0 || index >= c.length ? null : c[index];
	}

	static function toAnimationFrame(content:AtlasEntry):AnimationFrame {
		return new AnimationFrame(content.t, 0, content.offsetX, content.offsetY, content.width, content.height, content.framed == true);
	}

	public function get(name:String):AnimationFrame {
		var c = contents.get(name);
		if (c == null) return null;
		var t = c[0];
		if (t == null) return null;
		return toAnimationFrame(t);
	}

	public function getAnim(?name:String):Array<AnimationFrame> {
		if (name == null) {
			var cont = contents.keys();
			name = cont.next();
			if (cont.hasNext())
				throw "Atlas has several items in it";
		}
		var c = contents.get(name);
		if (c == null) return null;
		return [for (t in c) if (t == null) null else toAnimationFrame(t)];
	}

	public function getNinePatch(name:String, ?index:Int):ScaleGrid {
		return ninePatchOfEntry(name, contents.get(name), index ?? 0);
	}

	public function ninePatchFrameCount(name:String):Int {
		final c = contents.get(name);
		return c == null ? 0 : c.length;
	}

	public function getContents():Map<String, Array<AtlasEntry>> {
		return contents;
	}
}

class Atlas2 extends hxd.res.Resource.Resource implements IAtlas2 {

	var contents : Map<String,Array<AtlasEntry>>;
	var sourceTiles : Array<h2d.Tile>;
	/** Each page's image file, as `sourceTiles`. */
	var sourcePaths : Array<String> = [];

	public function pagePathOf(tile:h2d.Tile):Null<String> {
		getContents();
		final texture = tile.getTexture();
		for (i in 0...sourceTiles.length)
			if (sourceTiles[i].getTexture() == texture)
				return sourcePaths[i];
		return null;
	}

    function toAnimationFrame(content) {
        return  new AnimationFrame(content.t, 0, content.offsetX, content.offsetY, content.width, content.height, content.framed == true);
    }

	 public static function toAtlas2(resource:hxd.res.Any) {
		return hxd.Res.loader.loadCache(resource.entry.path, bh.base.Atlas2);
	 }

	public function getSourceTile():h2d.Tile {
		getContents();
		return sourceTiles != null && sourceTiles.length > 0 ? sourceTiles[0] : null;
	}

	public function getEntry(name:String, index:Int):Null<AtlasEntry> {
		final c = getContents().get(name);
		return c == null || index < 0 || index >= c.length ? null : c[index];
	}

	public function get( name : String) : AnimationFrame {
		var c = getContents().get(name);
		if( c == null )
			return null;
		var t = c[0];
		if( t == null )
			return null;
		return toAnimationFrame(t);
	}

	public function getNinePatch( name : String, ?index : Int) : ScaleGrid {
		return ninePatchOfEntry(name, getContents().get(name), index ?? 0);
	}

	public function ninePatchFrameCount( name : String) : Int {
		final c = getContents().get(name);
		return c == null ? 0 : c.length;
	}

	public function getAnim( ?name : String) : Array<AnimationFrame> {
		if( name == null ) {
			var cont = getContents().keys();
			name = cont.next();
			if( cont.hasNext() )
				throw "Atlas has several items in it " + Lambda.array( contents );
		}
		var c = getContents().get(name);
		if( c == null )
			return null;
		return [for( t in c ) if( t == null ) null else toAnimationFrame(t)];
	}


	public function getContents() {
		if( contents != null )
			return contents;

		contents = new Map();
		sourceTiles = [];
		sourcePaths = [];
		// Read by index: shift() copies the rest of a large array on every line, which made a
		// sheet of thousands of frames take seconds to read.
		var lines = entry.getText().split("\n");
		var count = lines.length;
		var i = 0;

		var basePath = entry.path.split("/");
		basePath.pop();
		var basePath = basePath.join("/");
		if( basePath.length > 0 ) basePath += "/";
		while( i < count ) {
			var line = StringTools.trim(lines[i++]);
			if ( line == "" ) continue;
            final tileFilename = basePath + line;
			var tileFile = hxd.res.Loader.currentInstance.load(tileFilename)?.toTile();
			if (tileFile == null) throw 'Could not load tile $tileFilename';
			sourceTiles.push(tileFile);
			sourcePaths.push(tileFilename);
			// `origin: frame` in a page's header: its pictures drawn alone in their untrimmed frames,
			// unless an entry says `origin: trimmed`
			var pageFramed = false;
			// read again (a hot reload): its `smooth:` is as this header says, none if it says none
			SmoothTextures.forget(tileFile.getTexture());
			while( i < count ) {
				if( lines[i].indexOf(":") < 0 ) break;
				var line = StringTools.trim(lines[i++]).split(": ");
				switch( line[0] ) {
				case "size":
					var wh = line[1].split(",");
					var parsedWidth = Std.parseInt(wh[0]);
                    var parsedHeight = Std.parseInt(wh[1]);
					if (parsedWidth != tileFile.width || parsedHeight != tileFile.height) throw 'file $tileFilename does not match';
				case "origin":
					pageFramed = originIsFrame(line[1], entry.path + " (" + tileFilename + ")");
				case "smooth":
					// `smooth: yes`: the page's pictures drawn smoothed (Linear) by an element that says
					// nothing of its own; `filter:` (TexturePacker's) is not read
					final smooth = switch StringTools.trim(line[1]).toLowerCase() {
						case "yes" | "true": true;
						case "no" | "false": false;
						case other: throw entry.path + " (" + tileFilename + '): smooth is yes or no, got "' + other + '"';
					};
					SmoothTextures.set(tileFile.getTexture(), smooth);
				default:
				}
			}
			while( i < count ) {
				var line = StringTools.trim(lines[i++]);
				if( line == "" ) break;
				var prop = line.split(": ");
				if( prop.length > 1 ) continue;
				var key = line;
				var tileX = 0, tileY = 0, tileW = 0, tileH = 0, origW = 0, origH = 0, index = 0, offsetX = 0, offsetY = 0;
				var split:Array<Int> = [];
				var framed = pageFramed;
				while( i < count ) {
					var line = StringTools.trim(lines[i]);
					var prop = line.split(": ");
					if( prop.length == 1 )
						break;
					i++;
					var v = prop[1];
					switch( prop[0] ) {
					case "rotate":
						if( v == "true" ) throw "Rotation not supported in atlas";
					case "xy":
						final vals = v.split(", ");
						tileX = Std.parseInt(vals[0]);
						tileY = Std.parseInt(vals[1]);
					case "size":
						final vals = v.split(", ");
						tileW = Std.parseInt(vals[0]);
						tileH = Std.parseInt(vals[1]);
					case "offset":
						final vals = v.split(", ");
						offsetX = Std.parseInt(vals[0]);
						offsetY = Std.parseInt(vals[1]);
					case "orig":
						final vals = v.split(", ");
						origW = Std.parseInt(vals[0]);
						origH = Std.parseInt(vals[1]);
					case "split":
						split = v.split(", ").map(x->{
							var num = Std.parseInt(x);
							if (num == null) throw 'not a number $x';
							return cast (num, Int);
						});
					case "index":
						index = Std.parseInt(v);
						if( index < 0 ) index = 0;
					case "origin":
						framed = originIsFrame(v, entry.path + " " + key);
					default:
						#if MULTIANIM_TRACE
						trace("Unknown prop " + prop[0]);
						#end
					}
				}

				var t = tileFile.sub(tileX, tileY, tileW, tileH, 0, 0);
				var tl = contents.get(key);
				if( tl == null ) {
					tl = [];
					contents.set(key, tl);
				}
				tl[index] = { t : t, width : origW, height : origH, offsetX:offsetX, offsetY:offsetY, split:split, framed:framed };
			}
		}

		// remove first element if index started at 1 instead of 0
		for( tl in contents )
			if( tl.length > 1 && tl[0] == null ) tl.shift();
		return contents;
	}
 
}
