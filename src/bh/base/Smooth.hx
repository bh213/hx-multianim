package bh.base;

/**
	Atlas pages that asked to be drawn smoothed: an `.atlas2` page whose header says `smooth: yes`
	(or `no`). A drawable that says nothing of its own (`smooth` null) draws a page's pictures as
	the page asks, read on every draw by Heaps' `RenderContext.beforeDraw` (`SmoothTextureFilter`, a
	build macro from `AtlasMacroInit.init()`), else as the scene's `defaultSmooth` says.
**/
class SmoothTextures {
	static var any = false;
	static final pages = new haxe.ds.ObjectMap<h3d.mat.Texture, Bool>();

	/** A page's texture asks to be drawn smoothed (`true`) or not. */
	public static function set(texture:h3d.mat.Texture, smooth:Bool):Void {
		pages.set(texture, smooth);
		any = true;
	}

	/** A page read again (a hot reload of its `.atlas2`): what its header asked before is dropped,
	 *  so a header that no longer says `smooth:` draws as the scene says. */
	public static function forget(texture:h3d.mat.Texture):Void {
		pages.remove(texture);
	}

	/** How a texture is drawn by a drawable that says nothing: as its page asks, else `fallback`. */
	public static inline function smoothFor(texture:h3d.mat.Texture, fallback:Bool):Bool {
		if (!any)
			return fallback;
		final asked:Null<Bool> = pages.get(texture);
		return asked == null ? fallback : asked;
	}
}

/**
	`smooth: yes | no` on what an element drew: the object itself, the drawables it holds that say
	nothing of their own (a stateanim's clips, a container's children built before it), and a tile
	map's every chunk, now and as they are drawn later. The builder and codegen call it for every
	element whose own `smooth`, or the nearest enclosing element's, is set.
**/
class SmoothTools {
	public static function apply(object:h2d.Object, smooth:Bool):Void {
		if (Std.isOfType(object, TileMap))
			(cast object : TileMap).smooth = smooth;
		if (Std.isOfType(object, h2d.Drawable))
			(cast object : h2d.Drawable).smooth = smooth;
		for (c in object)
			inner(c, smooth);
	}

	static function inner(o:h2d.Object, smooth:Bool):Void {
		if (Std.isOfType(o, TileMap)) {
			final map:TileMap = cast o;
			if (map.smooth == null)
				map.smooth = smooth;
		}
		if (Std.isOfType(o, h2d.Drawable)) {
			final d:h2d.Drawable = cast o;
			if (d.smooth == null)
				d.smooth = smooth;
		}
		for (c in o)
			inner(c, smooth);
	}
}
