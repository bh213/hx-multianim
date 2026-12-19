import bh.base.TileMap;

/**
	A map's rows changed in place by its setters, for the checks of chunks and changes: a case built,
	changed to another and back, must draw as it did built fresh.
**/
class MapEdits {
	/** The chunk size the checks draw in: a map's chunks small, so a change redraws only some of them. **/
	public static inline var CHUNK = 2;

	public static function isDigit(c:String):Bool
		return c.length == 1 && c.charCodeAt(0) >= "0".code && c.charCodeAt(0) <= "9".code;

	/** `target` with `other`'s character where both are `plain` (rows of one size). **/
	public static function mix(target:Array<String>, other:Array<String>, plain:String->Bool):Array<String> {
		final out = [];
		for (y in 0...target.length) {
			final b = new StringBuf();
			for (x in 0...target[y].length) {
				final t = target[y].charAt(x), o = y < other.length ? other[y].charAt(x) : "";
				b.add(o != "" && plain(t) && plain(o) ? o : t);
			}
			out.push(b.toString());
		}
		return out;
	}

	/** Every level of `to` that differs from `from` set on the map (`setLevel`, a digit); how many. **/
	public static function levels(map:TileMap, from:Array<String>, to:Array<String>):Int {
		var n = 0;
		for (y in 0...to.length)
			for (x in 0...to[y].length)
				if (from[y].charAt(x) != to[y].charAt(x)) {
					map.setLevel(x, y, Std.parseInt(to[y].charAt(x)));
					n++;
				}
		return n;
	}

	/** Every terrain of `to` that differs from `from` set on the map (`setTerrain`); how many. **/
	public static function terrain(map:TileMap, from:Array<String>, to:Array<String>):Int {
		var n = 0;
		for (y in 0...to.length)
			for (x in 0...to[y].length)
				if (from[y].charAt(x) != to[y].charAt(x)) {
					map.setTerrain(x, y, to[y].charAt(x));
					n++;
				}
		return n;
	}

	/**
		A layer's cells of `to` that differ from `from` set on the map (`setCell`): every one taken off
		first, then the new ones placed, so an object of several cells is never placed over one still there.
	**/
	public static function layer(map:TileMap, name:String, from:Array<String>, to:Array<String>):Int {
		var n = 0;
		for (y in 0...to.length)
			for (x in 0...to[y].length)
				if (from[y].charAt(x) != to[y].charAt(x) && from[y].charAt(x) != " ") {
					map.setCell(name, x, y, " ");
					n++;
				}
		for (y in 0...to.length)
			for (x in 0...to[y].length)
				if (from[y].charAt(x) != to[y].charAt(x) && to[y].charAt(x) != " ") {
					map.setCell(name, x, y, to[y].charAt(x));
					n++;
				}
		return n;
	}

	/** A corner layer's posts of `to` that differ from `from` set on the map (`setCornerCell`), taken off first; how many. **/
	public static function corners(map:TileMap, name:String, from:Array<String>, to:Array<String>):Int {
		var n = 0;
		for (pass in 0...2)
			for (y in 0...to.length)
				for (x in 0...to[y].length) {
					final a = from[y].charAt(x), b = to[y].charAt(x);
					if (a == b)
						continue;
					if (pass == 0 && a != " ") {
						map.setCornerCell(name, x, y, " ");
						n++;
					} else if (pass == 1 && b != " ") {
						map.setCornerCell(name, x, y, b);
						n++;
					}
				}
		return n;
	}

	/**
		How many pixels of the rectangle differ between two pictures of one size, and a picture of them:
		`base` greyed where they agree, magenta where they do not (null `base`: no picture).
	**/
	public static function compare(a:hxd.Pixels, b:hxd.Pixels, x0:Int, y0:Int, w:Int, h:Int, ?base:hxd.Pixels):{bad:Int, diff:Null<hxd.Pixels>} {
		var bad = 0;
		final diff = base == null ? null : hxd.Pixels.alloc(w, h, BGRA);
		for (y in 0...h)
			for (x in 0...w) {
				final same = a.getPixel(x0 + x, y0 + y) == b.getPixel(x0 + x, y0 + y);
				if (!same)
					bad++;
				if (diff != null) {
					final c = base.getPixel(x0 + x, y0 + y);
					final l = Std.int((((c >> 16) & 255) * 3 + ((c >> 8) & 255) * 6 + (c & 255)) / 10 * 0.4);
					diff.setPixel(x, y, !same ? 0xFFFF00FF : (c >>> 24) == 0 ? 0 : 0xFF000000 | (l << 16) | (l << 8) | l);
				}
			}
		return {bad: bad, diff: diff};
	}
}
