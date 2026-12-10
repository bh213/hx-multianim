package bh.multianim;

/**
 * Converts manim-native [tag]...[/] rich text markup to HTML for h2d.HtmlText.
 *
 * Supported markup:
 *   [styleName]...[/]            → <styleName>...</styleName>     (requires defineHtmlTag)
 *   [br]                         → <br/>                            (line break, self-closing)
 *   [img:name]                   → <img src="name"/>               (self-closing)
 *   [align:left|center|right]...[/] → <p align="...">...</p>
 *   [link:id]...[/]              → <a href="id">...</a>
 *   [/]                          → closes most recently opened tag (stack-based); given the declared
 *                                  style names, a [name] that is none of them is text, not a tag
 *   [[                           → literal [ (escape sequence)
 *
 * Colors and fonts are set via named styles (styles: {name: color(...) font(...)}).
 * Inline [c:] and [f:] are no longer supported.
 *
 * Works at both macro time and runtime (no runtime-only APIs).
 */
private enum MarkupPieceKind {
	MPText;
	MPRaw;
	MPOpen;
	MPClose;
}

/** One piece of a marked-up text while `convert` matches opening tags to their `[/]`. */
private typedef MarkupPiece = {
	final kind:MarkupPieceKind;
	final text:String;
	var tag:Null<String>;
	var matched:Bool;
	/** An opening tag as written, `[name]`: written back when nothing closes it. */
	final ?source:String;
	/** `[align:]`/`[link:]`: closed at the end when nothing closes it. */
	final ?autoClose:Bool;
}

class TextMarkupConverter {
	/** The style names a richText declares (`styles: {gold: …, dmg: …}`), as `convert` takes them:
	 *  joined with commas ("gold,dmg"). Null when it declares none. */
	public static function styleNamesOf(styles:Null<Array<MultiAnimParser.TextStyleDef>>):Null<String> {
		return styles == null ? null : [for (s in styles) s.name].join(",");
	}

	/** Whether `name` is one of the comma-joined `names`, without allocating. */
	static function listsName(names:String, name:String):Bool {
		var at = names.indexOf(name);
		while (at >= 0) {
			final end = at + name.length;
			if ((at == 0 || names.charCodeAt(at - 1) == ",".code) && (end == names.length || names.charCodeAt(end) == ",".code))
				return true;
			at = names.indexOf(name, at + 1);
		}
		return false;
	}

	/**
	 * Convert [tag]...[/] markup to HTML.
	 * If no markup found, returns input unchanged.
	 * `styleNames`, the declared styles joined with commas (`styleNamesOf`): a `[name]` that is none
	 * of them is text ("[gold]Press [A] to jump[/]": `[A]` stays, `[/]` closes `[gold]`). Null: any
	 * `[name]` is a style.
	 */
	public static function convert(text:String, ?styleNames:String):String {
		if (text == null || text.length == 0) return text;

		// Escape XML special characters before markup conversion.
		// Input text uses [markup] not <html>, so any literal <, >, & must be escaped
		// to prevent h2d.HtmlText's XML parser from misinterpreting them.
		text = escapeXmlChars(text);

		if (text.indexOf("[") < 0) return text;

		// Two passes. First the text is cut into pieces and every opening tag is matched to the
		// `[/]` that closes it (stack-based). Then the pieces are written out: a `[styleName]` that
		// nothing closes is plain text ("Press [A] to jump"), not an HTML tag Heaps cannot parse; an
		// `[align:]` or `[link:]` left open is closed at the end; a `[/]` with nothing open is dropped.
		final pieces:Array<MarkupPiece> = [];
		final open:Array<MarkupPiece> = [];
		var plain = new StringBuf();
		function flushPlain() {
			final s = plain.toString();
			if (s.length > 0) pieces.push({kind: MPText, text: s, tag: null, matched: false});
			plain = new StringBuf();
		}
		var i = 0;
		final len = text.length;
		while (i < len) {
			final ch = text.charCodeAt(i);
			if (ch == "[".code && i + 1 < len && text.charCodeAt(i + 1) == "[".code) {
				// [[ → literal [
				plain.add("[");
				i += 2;
				continue;
			}
			if (ch != "[".code) {
				plain.addChar(ch);
				i++;
				continue;
			}
			final closeIdx = text.indexOf("]", i + 1);
			if (closeIdx < 0) {
				plain.addChar(ch);
				i++;
				continue;
			}
			final tag = text.substring(i + 1, closeIdx);
			final source = text.substring(i, closeIdx + 1);
			final piece:Null<MarkupPiece> = if (tag == "br") {
				{kind: MPRaw, text: "<br/>", tag: null, matched: true};
			} else if (tag == "/") {
				{kind: MPClose, text: source, tag: null, matched: false};
			} else if (StringTools.startsWith(tag, "img:")) {
				{kind: MPRaw, text: '<img src="' + tag.substring(4) + '"/>', tag: null, matched: true};
			} else if (StringTools.startsWith(tag, "align:")) {
				{kind: MPOpen, text: '<p align="' + tag.substring(6) + '">', tag: "p", matched: false, source: source, autoClose: true};
			} else if (StringTools.startsWith(tag, "link:")) {
				{kind: MPOpen, text: '<a href="' + tag.substring(5) + '">', tag: "a", matched: false, source: source, autoClose: true};
			} else if (isValidStyleName(tag) && (styleNames == null || listsName(styleNames, tag))) {
				// Named style: [damage] → <damage>, [b] → <_s_b> (escape HTML built-ins)
				final safeTag = escapeStyleName(tag);
				{kind: MPOpen, text: "<" + safeTag + ">", tag: safeTag, matched: false, source: source, autoClose: false};
			} else null;
			if (piece == null) {
				// Not a recognized tag — literal [ and go on after it
				plain.addChar(ch);
				i++;
				continue;
			}
			flushPlain();
			pieces.push(piece);
			switch piece.kind {
				case MPOpen:
					open.push(piece);
				case MPClose:
					final opener = open.pop();
					if (opener != null) {
						opener.matched = true;
						piece.matched = true;
						piece.tag = opener.tag;
					}
				default:
			}
			i = closeIdx + 1;
		}
		flushPlain();

		final buf = new StringBuf();
		final autoClosed:Array<String> = [];
		for (piece in pieces) {
			switch piece.kind {
				case MPText:
					buf.add(piece.text);
				case MPRaw:
					buf.add(piece.text);
				case MPOpen:
					if (piece.matched) buf.add(piece.text);
					else if (piece.autoClose == true) {
						buf.add(piece.text);
						autoClosed.push(piece.tag ?? "");
					} else buf.add(piece.source);
				case MPClose:
					if (piece.matched) {
						buf.add("</");
						buf.add(piece.tag);
						buf.add(">");
					}
			}
		}
		// Left open: innermost first
		var k = autoClosed.length;
		while (k > 0) {
			k--;
			buf.add("</");
			buf.add(autoClosed[k]);
			buf.add(">");
		}
		return buf.toString();
	}

	/**
	 * Check if a text string contains any [markup] patterns.
	 * To avoid false positives from natural text like "[red]" or "[note]",
	 * standalone [styleName] only counts as markup if there's also a [/] close tag.
	 * Self-closing tags ([img:], [align:], [link:]) are detected independently.
	 */
	public static function hasMarkup(text:String):Bool {
		if (text == null) return false;
		if (text.indexOf("[") < 0) return false;

		// Quick checks for definitive markup indicators
		var hasCloseTag = text.indexOf("[/]") >= 0;
		var hasSpecial = false;
		var idx = text.indexOf("[");
		while (idx >= 0 && idx + 1 < text.length) {
			// Skip [[ escape sequences
			if (text.charCodeAt(idx + 1) == "[".code) {
				idx = text.indexOf("[", idx + 2);
				continue;
			}
			var closeIdx = text.indexOf("]", idx + 1);
			if (closeIdx > idx + 1) {
				var tag = text.substring(idx + 1, closeIdx);
				if (tag == "br" || StringTools.startsWith(tag, "img:") || StringTools.startsWith(tag, "align:")
					|| StringTools.startsWith(tag, "link:")) {
					hasSpecial = true;
					break;
				}
			}
			idx = text.indexOf("[", idx + 1);
		}
		return hasCloseTag || hasSpecial;
	}

	/**
	 * Extract all [styleName] references from text (not img:, align:, link:).
	 * Used for parse-time validation against defined styles.
	 */
	public static function extractStyleReferences(text:String):Array<String> {
		var refs:Array<String> = [];
		if (text == null) return refs;
		var idx = text.indexOf("[");
		while (idx >= 0 && idx + 1 < text.length) {
			// Skip [[ escape sequences
			if (idx + 1 < text.length && text.charCodeAt(idx + 1) == "[".code) {
				idx = text.indexOf("[", idx + 2);
				continue;
			}
			var closeIdx = text.indexOf("]", idx + 1);
			if (closeIdx > idx + 1) {
				var tag = text.substring(idx + 1, closeIdx);
				if (tag != "/" && tag != "br" && !StringTools.startsWith(tag, "img:")
					&& !StringTools.startsWith(tag, "align:") && !StringTools.startsWith(tag, "link:") && isValidStyleName(tag)) {
					refs.push(tag);
				}
			}
			idx = text.indexOf("[", closeIdx > idx ? closeIdx : idx + 1);
		}
		return refs;
	}

	/**
	 * Resolve a color string to #RRGGBB hex format.
	 * Accepts: #RGB, #RRGGBB, #RRGGBBAA, named colors (red, blue, etc.)
	 */
	public static function resolveColorToHex(colorStr:String):String {
		if (colorStr == null || colorStr.length == 0) return "#000000";

		// Already a hex color
		if (StringTools.startsWith(colorStr, "#")) {
			var hex = colorStr.substring(1);
			if (hex.length == 3) {
				// #RGB → #RRGGBB
				return "#" + hex.charAt(0) + hex.charAt(0) + hex.charAt(1) + hex.charAt(1) + hex.charAt(2) + hex.charAt(2);
			}
			if (hex.length == 6) return colorStr;
			if (hex.length == 8) return "#" + hex.substring(0, 6); // strip alpha
			return colorStr;
		}

		// Try named color via MacroManimParser.tryStringToColor
		var resolved = MacroManimParser.tryStringToColor(colorStr);
		if (resolved != null) {
			// 0xAARRGGBB → #RRGGBB
			return "#" + StringTools.hex(resolved & 0xFFFFFF, 6);
		}

		// Fallback: return as-is (let Heaps try to parse it)
		return colorStr;
	}

	/** Escape a style name that collides with built-in HtmlText tags (b, i, bold, italic, font).
	 *  Returns the safe internal name for use in HTML output and defineHtmlTag. */
	public static function escapeStyleName(name:String):String {
		return if (isReservedHtmlTag(name)) "_s_" + name else name;
	}

	static function isReservedHtmlTag(name:String):Bool {
		return name == "b" || name == "i" || name == "u" || name == "s"
			|| name == "bold" || name == "italic"
			|| name == "font";
	}

	static function escapeXmlChars(text:String):String {
		if (text.indexOf("&") < 0 && text.indexOf("<") < 0 && text.indexOf(">") < 0) return text;
		var buf = new StringBuf();
		for (i in 0...text.length) {
			switch (text.charCodeAt(i)) {
				case "&".code:
					buf.add("&amp;");
				case "<".code:
					buf.add("&lt;");
				case ">".code:
					buf.add("&gt;");
				default:
					buf.addChar(text.charCodeAt(i));
			}
		}
		return buf.toString();
	}

	static function isValidStyleName(name:String):Bool {
		if (name.length == 0) return false;
		// First character must be a letter or underscore (not a digit)
		var first = name.charCodeAt(0);
		if (!((first >= "a".code && first <= "z".code) || (first >= "A".code && first <= "Z".code) || first == "_".code)) return false;
		for (i in 1...name.length) {
			var c = name.charCodeAt(i);
			if (!((c >= "a".code && c <= "z".code) || (c >= "A".code && c <= "Z".code) || (c >= "0".code && c <= "9".code) || c == "_".code)) {
				return false;
			}
		}
		return true;
	}
}
