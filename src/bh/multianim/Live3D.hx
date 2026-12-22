package bh.multianim;

/**
	What is made of a 3D block of a `.manim` (a `programmable3d`, a `look`, a `camera`, a `scene`, a
	`particles3d`) and follows its file when the file is read again: a hot reload.
**/
interface Reloadable3D {
	/** The file its block is in, as a reload names it (the builder's `sourceName`). */
	function reloadSource():String;

	/** What it is called in a reload's report: `scene:menu`. */
	function reloadLabel():String;

	/** When it is read among the others of its file: `Live3D.SCENE` first. */
	function reloadRank():Int;

	/** Reads it again from its file as `next` has it. False when it is read from `next` already. */
	function reloadFrom(next:MultiAnimBuilder):Bool;

	/** True when it is no longer in use and has taken itself for unlisted (a camera not updated for a
	 *  while); false for what leaves the list by leaving its scene. */
	function reloadStale():Bool;
}

/**
	The 3D things in use now, for a hot reload: as `bh.base.TileMap` lists the maps in a scene, so a
	file read again reaches what was built from it without the game's help.

	In a build with `-D MULTIANIM_DEV` only, as the hot reload itself: without it nothing is listed,
	nothing is kept of what a game builds, and `builderReplaced` reads nothing again (a thing's own
	`reloadFrom` still does).

	- A `programmable3d` and a `particles3d` are listed while they are in a scene that is drawn.
	- A `scene` while its `root` is.
	- A `look` while a scene it lights is drawn (from `applyTo` to `removeFrom`, and not while the
	  scene is out of what draws it: a `view3d` out of its screen).
	- A `camera` while it is updated (one not updated for `CAMERA_FRAMES` frames is dropped, and
	  listed again by its next `update`).

	`ScreenManager.hotReload` calls `builderReplaced` for the file it read again; a game with a loop of
	its own calls it with the builder it loaded. Each is read again in place: the same object, its
	parameters kept. A scene first, which makes its things, its look and its camera again from the new
	file; then the looks, the cameras, the things and the particles still listed.
**/
class Live3D {
	public static inline final SCENE = 0;
	public static inline final LOOK = 1;
	public static inline final CAMERA = 2;
	public static inline final THING = 3;
	public static inline final PARTICLES = 4;

	/** A camera not updated for this many frames is no longer listed. */
	public static inline final CAMERA_FRAMES = 600;

	#if !MULTIANIM_DEV
	public static inline function add(thing:Reloadable3D):Void {}

	public static inline function remove(thing:Reloadable3D):Void {}

	public static inline function isListed(thing:Reloadable3D):Bool
		return false;

	public static inline function count(?path:String):Int
		return 0;

	public static function builderReplaced(path:String, next:MultiAnimBuilder, ?failed:(label:String, error:Dynamic) -> Void):Array<String> {
		return [];
	}
	#else
	static final live = new haxe.ds.ObjectMap<{}, Reloadable3D>();

	public static function add(thing:Reloadable3D):Void {
		if (thing.reloadRank() == CAMERA)
			sweep();
		live.set(cast thing, thing);
	}

	/** Drops what says it is no longer in use. */
	static function sweep():Void {
		for (t in [for (t in live) t])
			if (t.reloadStale())
				live.remove(cast t);
	}

	public static function remove(thing:Reloadable3D):Void {
		live.remove(cast thing);
	}

	public static function isListed(thing:Reloadable3D):Bool {
		return live.exists(cast thing);
	}

	/** How many are listed, of `path` when given. */
	public static function count(?path:String):Int {
		var n = 0;
		for (t in live)
			if (path == null || t.reloadSource() == path)
				n++;
		return n;
	}

	/**
		A file was read again: everything listed that was built from `path` is read again from `next`.
		Returns what was read again, by its label (`scene:menu`, `programmable3d:knight`). One that
		cannot be read (its block gone from the file, a line refused) is left as it was and given to
		`failed` with the error; with no `failed` the error is thrown once the rest is read.
	**/
	public static function builderReplaced(path:String, next:MultiAnimBuilder, ?failed:(label:String, error:Dynamic) -> Void):Array<String> {
		sweep();
		final found:Array<Reloadable3D> = [for (t in live) if (t.reloadSource() == path) t];
		haxe.ds.ArraySort.sort(found, (a, b) -> a.reloadRank() - b.reloadRank());
		final done:Array<String> = [];
		var first:Dynamic = null;
		for (t in found) {
			// taken out of what it was under by one read before it: a scene's thing, a thing's attachment
			if (!isListed(t))
				continue;
			try {
				if (t.reloadFrom(next))
					done.push(t.reloadLabel());
			} catch (e:Dynamic) {
				if (failed != null)
					failed(t.reloadLabel(), e);
				else if (first == null)
					first = e;
			}
		}
		if (first != null)
			throw first;
		return done;
	}
	#end
}
