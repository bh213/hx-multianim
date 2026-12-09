package bh.base;

/**
 * A text that centres and right-aligns its lines by their ink, not their advances. Heaps aligns a
 * line by the sum of its letters' advances, and the last letter's advance carries the space after
 * it, so centred text sits up to a pixel or two left of the middle, by how much each font leaves
 * before and after its letters (`FontManager.inkAlignWidth`). Left-aligned text is as Heaps draws it.
 * The `.manim` builder and the codegen draw every `text(...)` with it.
 */
class InkText extends h2d.Text {
	override function splitRawText(text:String, leftMargin = 0., afterData = 0., ?font:h2d.Font, ?sizes:Array<Float>, ?prevChar:Int = -1) {
		final out = super.splitRawText(text, leftMargin, afterData, font, sizes, prevChar);
		if (sizes == null) return out;
		final k = switch textAlign {
			case Center | MultilineCenter: 0.5;
			case Right | MultilineRight: 1.0;
			default: return out;
		}
		final f = font != null ? font : this.font;
		final lines = out.split("\n");
		if (lines.length != sizes.length) return out;
		for (i in 0...lines.length)
			sizes[i] += FontManager.inkAlignWidth(f, lines[i], k, letterSpacing);
		return out;
	}
}
