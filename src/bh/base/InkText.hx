package bh.base;

/**
 * A text that centres and right-aligns its lines by their ink, not their advances. Heaps aligns a
 * line by the sum of its letters' advances, and the last letter's advance carries the space after
 * it, so centred text sits up to a pixel or two left of the middle, by how much each font leaves
 * before and after its letters (`FontManager.inkAlignWidth`). Left-aligned text is as Heaps draws it.
 *
 * It breaks its lines itself, since Heaps' own wrap differs from version to version: at a space,
 * which is left out, or inside a word wider than `maxWidth`. A letter wider than `maxWidth` at the
 * start of a line stays on that line, overflowing the box.
 * The `.manim` builder and the codegen draw every `text(...)` with it.
 */
class InkText extends h2d.Text {
	override function splitRawText(text:String, leftMargin = 0., afterData = 0., ?font:h2d.Font, ?sizes:Array<Float>, ?prevChar:Int = -1) {
		// margins are for the pieces of an HtmlText, which this is not
		if (leftMargin != 0 || afterData != 0)
			return super.splitRawText(text, leftMargin, afterData, font, sizes, prevChar);
		final f = font != null ? font : this.font;
		final out = wrap(text, f, sizes, prevChar);
		if (sizes == null) return out;
		final k = switch textAlign {
			case Center | MultilineCenter: 0.5;
			case Right | MultilineRight: 1.0;
			default: return out;
		}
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
		`text` with a line end where a line goes past `maxWidth`, and each line's width into `sizes`: its
		letters' advances with their kerning, and `letterSpacing` after every one, the last too.
	**/
	function wrap(text:String, font:h2d.Font, sizes:Null<Array<Float>>, prevChar:Null<Int>):String {
		final limited = realMaxWidth >= 0;
		if (!limited && sizes == null)
			return text;
		final breaks = limited && lineBreak;
		final charset = font.charset;
		final length = text.length;
		var out:Null<StringBuf> = null; // none while no line was broken: `text` is it
		var from = 0; // what of `text` is not in `out` yet
		var lineStart = 0;
		var x = 0.;
		var prev = prevChar ?? -1;
		var open = length > 0; // false when a break took the last letter: no line after it
		for (i in 0...length) {
			final c = StringTools.fastCodeAt(text, i);
			if (c == "\n".code) {
				if (sizes != null) sizes.push(x);
				lineStart = i + 1;
				x = 0;
				prev = -1;
				continue;
			}
			final e = font.getChar(c);
			final after = x + e.width + e.getKerningOffset(prev) + letterSpacing;
			if (breaks && mayBreakAfter(charset, text, i)) {
				if (!nextFits(text, i + 1, font, after, c)) {
					final space = charset.isSpace(c);
					if (sizes != null) sizes.push(space ? x : after);
					if (out == null) out = new StringBuf();
					out.addSub(text, from, (space ? i : i + 1) - from);
					open = i + 1 < length;
					if (open) out.addChar("\n".code);
					from = lineStart = i + 1;
					x = 0;
					prev = -1;
					continue;
				}
			} else if (breaks && after > realMaxWidth && i > lineStart) {
				// inside a word wider than the box: this letter begins the next line (a space, before a
				// mark no line may begin with, is left out)
				final space = charset.isSpace(c);
				if (sizes != null) sizes.push(x);
				if (out == null) out = new StringBuf();
				out.addSub(text, from, i - from);
				out.addChar("\n".code);
				from = lineStart = space ? i + 1 : i;
				x = space ? 0 : e.width + letterSpacing;
				prev = space ? -1 : c;
				continue;
			}
			x = after;
			prev = c;
		}
		if (open && sizes != null) sizes.push(x);
		if (out == null) return text;
		out.addSub(text, from, length - from);
		return out.toString();
	}

	/** Whether a line may end after the letter at `i`: a space, or a letter of a script without them. */
	static inline function mayBreakAfter(charset:hxd.Charset, text:String, i:Int):Bool {
		return charset.isBreakChar(StringTools.fastCodeAt(text, i))
			&& (i + 1 >= text.length || !charset.isComplementChar(StringTools.fastCodeAt(text, i + 1)));
	}

	/** Whether what comes before the next break, from `i` on, fits on a line that is `x` wide so far. */
	function nextFits(text:String, i:Int, font:h2d.Font, x:Float, prev:Int):Bool {
		final charset = font.charset;
		while (x <= realMaxWidth && i < text.length) {
			final c = StringTools.fastCodeAt(text, i);
			if (c == "\n".code || charset.isSpace(c)) break;
			final e = font.getChar(c);
			x += e.width + e.getKerningOffset(prev) + letterSpacing;
			prev = c;
			if (mayBreakAfter(charset, text, i)) break;
			i++;
		}
		return x <= realMaxWidth;
	}
}
