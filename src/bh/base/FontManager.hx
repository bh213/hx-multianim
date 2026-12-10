package bh.base;

/** A font's ink measured in its `.fnt`'s pixels at its own size, from the top of the line. */
typedef FontMetrics = {
	/** The capitals' ink top. */
	var capTop:Float;
	/** The capitals' ink height: `capTop + capHeight` is the baseline. */
	var capHeight:Float;
	/** The small letters' ink height above the baseline ('x'). */
	var ?xHeight:Null<Float>;
	/** How far g, j, p, q and y reach below the baseline. */
	var ?descent:Null<Float>;
}

class FontManager {
	private static var fontRegistry:Map<String, h2d.Font> = new Map();
	/** The offset each font was registered with, and the glyph offset it had before, for unregisterFont. */
	private static var fontOffsets:Map<String, {wasX:Float, wasY:Float, offsetY:Float}> = new Map();

	/**
	 * Register a font with an optional offset to normalize positioning.
	 * Use offsetX/offsetY to adjust glyph positions so text at (0,0) starts at the top-left.
	 * This is useful for fonts with built-in padding or baseline offsets that get multiplied by scale.
	 * offsetX moves left-aligned text alone: centred and right-aligned text is placed by its ink
	 * (`inkAlignWidth`), wherever the offset puts the glyphs.
	 * The offset changes the `h2d.Font` itself; `unregisterFont` takes it off again.
	 */
	public static function registerFont(name:String, font:h2d.Font, offsetX:Float = 0, offsetY:Float = 0) {
		var lowerName = name.toLowerCase();
		if (fontRegistry.exists(lowerName)) {
			throw 'Font "$name" is already registered. Use a different name or unregister the existing font first.';
		}
		if (offsetX != 0 || offsetY != 0) {
			fontOffsets.set(lowerName, {wasX: @:privateAccess font.offsetX, wasY: @:privateAccess font.offsetY, offsetY: offsetY});
			font.setOffset(offsetX, offsetY);
			@:privateAccess font.baseLine +=offsetY;
			@:privateAccess font.lineHeight +=offsetY;
		}
		fontRegistry.set(lowerName, font);
	}



	/** Removes a font, so its name can be registered again (a second font of a taken name is an
	 *  error), and takes off the offset it was registered with; returns whether it was there. The
	 *  metrics it was given (`setMetrics`) go with the last name it is registered under, and the font
	 *  is held no more. */
	public static function unregisterFont(name:String):Bool {
		final lowerName = name.toLowerCase();
		final font = fontRegistry.get(lowerName);
		final offset = fontOffsets.get(lowerName);
		if (font != null && offset != null) {
			font.setOffset(offset.wasX, offset.wasY);
			@:privateAccess font.baseLine -= offset.offsetY;
			@:privateAccess font.lineHeight -= offset.offsetY;
		}
		fontOffsets.remove(lowerName);
		final removed = fontRegistry.remove(lowerName);
		if (font != null) {
			var held = false;
			for (other in fontRegistry)
				if (other == font) {
					held = true;
					break;
				}
			if (!held) measured.remove(font);
		}
		return removed;
	}

	public static function getFontByName(name:String):h2d.Font {
		var font = fontRegistry.get(name.toLowerCase());
		if (font == null) {
			throw 'Font not found: $name. Make sure to register the font first using registerFont().';
		}
		return font;
	}
	
	/** Measured ink metrics given to a font (`setMetrics`), by font: a glyph's box is not its ink in a
	 *  distance-field font, whose glyphs carry their blur as padding on every side. */
	private static var measured:haxe.ds.ObjectMap<h2d.Font, FontMetrics> = new haxe.ds.ObjectMap();

	/**
	 * Gives a font the metrics of its ink, measured in the pixels of its `.fnt` at the `.fnt`'s own size
	 * (the font's size when it was loaded): `capTop`, `capHeight`, `xHeight` and `descent` then come
	 * from them, scaled to the size the font is drawn at (an SDF font resized by `toSdfFont(size)`), with
	 * the offset the font was registered with. Null takes them away. Nothing reads them for a font by
	 * itself: a `.fnt` may carry them on its `info` line, and the game gives them (`setMetricsFromFnt`,
	 * or `metricsOfFnt` on the file's text). `unregisterFont` takes them away with the font's last name.
	 */
	public static function setMetrics(font:h2d.Font, metrics:Null<FontMetrics>):Void {
		if (font == null) return;
		if (metrics == null) measured.remove(font) else measured.set(font, metrics);
	}

	/** The metrics a font was given, or null. */
	public static function metricsOf(font:h2d.Font):Null<FontMetrics> {
		return font == null ? null : measured.get(font);
	}

	/**
	 * Gives a font the metrics its `.fnt` carries on its `info` line (`metricsOfFnt`): `fnt` is the
	 * resource the font was made from (`hxd.Res.fonts.exo2.toSdfFont(20, …)` and `hxd.Res.fonts.exo2`).
	 * Returns whether it carried any; a `.fnt` without them leaves the font as it was.
	 */
	public static function setMetricsFromFnt(font:h2d.Font, fnt:hxd.res.Resource):Bool {
		if (font == null || fnt == null) return false;
		final metrics = metricsOfFnt(fnt.entry.getText());
		if (metrics == null) return false;
		setMetrics(font, metrics);
		return true;
	}

	/**
	 * The ink metrics a `.fnt` carries on its `info` line:
	 * `capTop=9 capHeight=21 xHeight=15 descent=6`; null when it has no `capTop` and `capHeight`.
	 * Works on BMFont's text form; the other forms carry none.
	 */
	public static function metricsOfFnt(text:Null<String>):Null<FontMetrics> {
		if (text == null) return null;
		final end = text.indexOf("\n");
		final info = end < 0 ? text : text.substring(0, end);
		if (!StringTools.startsWith(StringTools.trim(info), "info")) return null;
		function value(key:String):Null<Float> {
			final re = new EReg("\\b" + key + "=(-?[0-9.]+)", "");
			return re.match(info) ? Std.parseFloat(re.matched(1)) : null;
		}
		final top = value("capTop");
		final height = value("capHeight");
		if (top == null || height == null) return null;
		return {capTop: top, capHeight: height, xHeight: value("xHeight"), descent: value("descent")};
	}

	/** How much the font was scaled since it was loaded (an SDF font at another size). */
	static inline function scaleOf(font:h2d.Font):Float {
		final initial = @:privateAccess font.initSize;
		return initial > 0 ? font.size / initial : 1.0;
	}

	/** Where the capital letters start, from the top of the line, a whole number. With measured
	 *  metrics (`setMetrics`), the ink's top; else the glyph box of 'H' (its BMFont `yoffset`); 0 for a
	 *  font without 'H'. It includes the offset the font was registered with.
	 *  `$ctx.font("name").capTop` in `.manim` (builder and codegen both call this). */
	public static function capTop(font:h2d.Font):Float {
		final m = metricsOf(font);
		if (m != null) return Math.floor(m.capTop * scaleOf(font) + @:privateAccess font.offsetY);
		if (!font.hasChar("H".code)) return 0;
		return Math.floor(font.getChar("H".code).t.dy);
	}

	/** How tall the capital letters are, a whole number, so that `capTop + capHeight` is their bottom
	 *  (the baseline). With measured metrics, the ink's; else the glyph box of 'H' (BMFont `height`);
	 *  the font's `baseLine` for a font without 'H'.
	 *  `$ctx.font("name").capHeight` in `.manim` (builder and codegen both call this). */
	public static function capHeight(font:h2d.Font):Float {
		final m = metricsOf(font);
		if (m != null) {
			final s = scaleOf(font);
			final offsetY = @:privateAccess font.offsetY;
			return Math.ceil((m.capTop + m.capHeight) * s + offsetY) - Math.floor(m.capTop * s + offsetY);
		}
		if (!font.hasChar("H".code)) return font.baseLine;
		final t = font.getChar("H".code).t;
		return Math.ceil(t.dy + t.height) - Math.floor(t.dy);
	}

	/** How tall the small letters are, from the baseline up, a whole number: the measured `xHeight`,
	 *  else the glyph box of 'x', else two thirds of `capHeight`. `$ctx.font("name").xHeight`. */
	public static function xHeight(font:h2d.Font):Float {
		final m = metricsOf(font);
		if (m != null && m.xHeight != null) return Math.round(m.xHeight * scaleOf(font));
		if (font.hasChar("x".code) && font.hasChar("H".code)) {
			final x = font.getChar("x".code).t;
			final h = font.getChar("H".code).t;
			return Math.round(h.dy + h.height - x.dy);
		}
		return Math.round(capHeight(font) * 2 / 3);
	}

	/** How far letters such as g, p and y reach below the baseline, a whole number: the measured
	 *  `descent`, else the glyph boxes of g, j, p, q and y below that of 'H', else 0.
	 *  `$ctx.font("name").descent`. */
	public static function descent(font:h2d.Font):Float {
		final m = metricsOf(font);
		if (m != null && m.descent != null) return Math.round(m.descent * scaleOf(font));
		if (!font.hasChar("H".code)) return 0;
		final h = font.getChar("H".code).t;
		var lowest = h.dy + h.height;
		for (c in ["g".code, "j".code, "p".code, "q".code, "y".code]) {
			if (!font.hasChar(c)) continue;
			final t = font.getChar(c).t;
			if (t.dy + t.height > lowest) lowest = t.dy + t.height;
		}
		return Math.round(lowest - (h.dy + h.height));
	}

	/**
	 * How much to change a line's width (its advances, as Heaps measures it to align it) so that its
	 * ink, not its advances, is centred (`k` 0.5) or right-aligned (`k` 1): the space before its first
	 * letter counts on the left and the space after its last on the right, spaces at its ends, their
	 * kerning and letter spacing included, from the glyphs' boxes. A distance field's padding is the
	 * same on both sides, so it drops out of a centre; a right edge takes it from `inkPad` (measured
	 * metrics only). The offset the font was registered with is in every glyph's box, so it drops out
	 * too: it moves left-aligned text alone. 0 for a line with no letters.
	 */
	public static function inkAlignWidth(font:h2d.Font, line:String, k:Float, letterSpacing:Float = 0):Float {
		return inkAlignWidthIn(font, line, 0, line.length, k, letterSpacing);
	}

	/** `inkAlignWidth` for the line that is `text` from `start` up to `end`: no string is made of it. */
	public static function inkAlignWidthIn(font:h2d.Font, text:String, start:Int, end:Int, k:Float, letterSpacing:Float = 0):Float {
		var first = -1, last = -1;
		for (i in start...end) {
			final c = StringTools.fastCodeAt(text, i);
			if (c == " ".code || c == "\t".code || c == "\r".code) continue;
			if (first < 0) first = i;
			last = i;
		}
		if (first < 0) return 0;
		// as Heaps lays the line out: each glyph's advance, and its kerning after the one before it
		var lead = 0.0;
		var prev = -1;
		for (i in start...first) {
			final c = StringTools.fastCodeAt(text, i);
			final e = font.getChar(c);
			lead += e.width + e.getKerningOffset(prev) + letterSpacing;
			prev = c;
		}
		final f = font.getChar(StringTools.fastCodeAt(text, first));
		lead += f.getKerningOffset(prev) + f.t.dx;
		prev = StringTools.fastCodeAt(text, last);
		final l = font.getChar(prev);
		var trail = l.width - (l.t.dx + l.t.width) + letterSpacing;
		for (i in last + 1...end) {
			final c = StringTools.fastCodeAt(text, i);
			final e = font.getChar(c);
			trail += e.width + e.getKerningOffset(prev) + letterSpacing;
			prev = c;
		}
		// The ink's own lead and trail are the boxes' and the padding: it cancels in a centre (k 0.5).
		return lead * (2 - 2 * k) - trail + inkPad(font) * (1 - 2 * k);
	}

	/**
	 * The padding a distance field's glyph boxes carry around their ink on every side (its blur), at
	 * the size the font is drawn: how far the measured capitals' ink starts below 'H''s box. 0 for a
	 * font that is not a distance field, one without measured metrics (`setMetrics`), or without 'H'.
	 */
	public static function inkPad(font:h2d.Font):Float {
		final m = metricsOf(font);
		if (m == null || !font.hasChar("H".code)) return 0;
		switch font.type {
			case SignedDistanceField(_, _, _):
			default: return 0;
		}
		final pad = m.capTop * scaleOf(font) + @:privateAccess font.offsetY - font.getChar("H".code).t.dy;
		return pad > 0 ? pad : 0;
	}

	public static function getRegisteredFontNames():Array<String> {
		final keys = [for (k in fontRegistry.keys()) k];
		keys.sort((a, b) -> a < b ? -1 : 1);
		return keys;
	}

}
