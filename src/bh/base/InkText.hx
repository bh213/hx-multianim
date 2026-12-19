package bh.base;

/**
 * A text that centres and right-aligns its lines by their ink, not their advances. Heaps aligns a
 * line by the sum of its letters' advances, and the last letter's advance carries the space after
 * it, so centred text sits up to a pixel or two left of the middle, by how much each font leaves
 * before and after its letters (`FontManager.inkAlignWidth`). Left-aligned text is as Heaps draws it.
 * A letter wider than `maxWidth` at the start of a line stays on that line, overflowing the box:
 * Heaps' wrap puts an empty line before it (a big glyph in a narrow box drew a line lower).
 * The `.manim` builder and the codegen draw every `text(...)` with it.
 */
class InkText extends h2d.Text {
	override function splitRawText(text:String, leftMargin = 0., afterData = 0., ?font:h2d.Font, ?sizes:Array<Float>, ?prevChar:Int = -1) {
		var out = super.splitRawText(text, leftMargin, afterData, font, sizes, prevChar);
		if (realMaxWidth >= 0 && leftMargin == 0)
			out = dropEmptyWrapLines(text, out, sizes);
		if (sizes == null) return out;
		final k = switch textAlign {
			case Center | MultilineCenter: 0.5;
			case Right | MultilineRight: 1.0;
			default: return out;
		}
		final f = font != null ? font : this.font;
		// a line of `out` for each size, read in place: no array of them, no string a line
		var count = 1;
		var at = out.indexOf("\n");
		while (at >= 0) {
			count++;
			at = out.indexOf("\n", at + 1);
		}
		if (count != sizes.length) return out;
		var start = 0;
		for (i in 0...count) {
			var end = out.indexOf("\n", start);
			if (end < 0) end = out.length;
			sizes[i] += FontManager.inkAlignWidthIn(f, out, start, end, k, letterSpacing);
			start = end + 1;
		}
		return out;
	}

	/**
		`out` without the empty lines Heaps' wrap makes before a letter wider than `maxWidth` at a line's
		start: a line break it put in (not one of `text`'s, nor a space it broke at) where the line so far
		is empty. Each such line's size is the letter's advance and the next line's leaves it out, so the
		two sizes are joined. `out` itself when there is none (the common case: no string made).
	**/
	static function dropEmptyWrapLines(text:String, out:String, sizes:Null<Array<Float>>):String {
		if (out.length == text.length && out.indexOf("\n") == text.indexOf("\n"))
			return out;
		var buf:Null<StringBuf> = null;
		var i = 0;
		var line = 0;
		var lineEmpty = true;
		for (j in 0...out.length) {
			final oc = StringTools.fastCodeAt(out, j);
			final sc = i < text.length ? StringTools.fastCodeAt(text, i) : -1;
			if (oc == sc) {
				i++;
				if (oc == "\n".code) {
					line++;
					lineEmpty = true;
				} else
					lineEmpty = false;
				if (buf != null) buf.addChar(oc);
				continue;
			}
			if (oc != "\n".code)
				return out; // not a wrap of text as Heaps makes one: leave it as it is
			if (sc == " ".code) {
				// a space the wrap broke at
				i++;
				line++;
				lineEmpty = true;
				if (buf != null) buf.addChar(oc);
				continue;
			}
			if (lineEmpty) {
				// put in before a letter wider than the box: the letter stays on this line
				if (buf == null) {
					buf = new StringBuf();
					buf.addSub(out, 0, j);
				}
				if (sizes != null && line + 1 < sizes.length) {
					sizes[line] += sizes[line + 1];
					sizes.splice(line + 1, 1);
				}
				continue;
			}
			line++;
			lineEmpty = true;
			if (buf != null) buf.addChar(oc);
		}
		return buf == null ? out : buf.toString();
	}
}
