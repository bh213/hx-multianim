package bh.multianim;

@:nullSafety
class ParseUtils {
	/** Parses string to Int, throws if not a valid integer. Use when the lexer/parser guarantees the token is numeric. */
	public static function toInt(s:String):Int {
		final value = int32OrNull(s);
		if (value != null) return value;
		throw Std.parseInt(s) == null ? 'expected integer, got "$s"' : 'integer $s does not fit in 32 bits';
	}

	/** An integer literal as a 32-bit Int, the same on every target: decimal from -2147483648 to
	 *  2147483647, or `0x` hex of up to 8 digits taken as its bits (`0xFFFF0000` is -65536, as a
	 *  Heaps colour is). `Std.parseInt` alone clamps on HashLink and keeps the whole number on JS.
	 *  Null when `s` is not an integer or does not fit. */
	public static function int32OrNull(s:String):Null<Int> {
		final value = Std.parseInt(s);
		if (value == null) return null;
		final first = s.charAt(0);
		final body = first == "-" || first == "+" ? s.substr(1) : s;
		if (body.length > 1 && body.charAt(0) == "0" && (body.charAt(1) == "x" || body.charAt(1) == "X")) {
			var digits = body.substr(2);
			while (digits.length > 1 && digits.charAt(0) == "0")
				digits = digits.substr(1);
			if (digits.length > 8) return null;
			return value | 0;
		}
		final asFloat = Std.parseFloat(s);
		if (asFloat > 2147483647.0 || asFloat < -2147483648.0) return null;
		return value;
	}

	/** The escape a backslash starts in a quoted string, the same in `.manim` and `.anim`: `src` at `at`
	 *  is the character after the backslash. `\\`, `\n`, the string's own quote (`quote`) and `\uXXXX`
	 *  (four hex digits) are escapes; the text one stands for and the characters it takes after the
	 *  backslash are returned. Null for any other: the backslash stays as written. */
	public static function stringEscape(src:String, at:Int, quote:Int):Null<{text:String, length:Int}> {
		if (at >= src.length) return null;
		final c = src.charCodeAt(at);
		if (c == quote) return {text: String.fromCharCode(quote), length: 1};
		if (c == '\\'.code) return {text: "\\", length: 1};
		if (c == 'n'.code) return {text: "\n", length: 1};
		if (c == 'u'.code && at + 4 < src.length) {
			var code = 0;
			for (i in 1...5) {
				final h = src.charCodeAt(at + i) ?? 0;
				final digit = if (h >= '0'.code && h <= '9'.code) h - '0'.code
					else if (h >= 'a'.code && h <= 'f'.code) h - 'a'.code + 10
					else if (h >= 'A'.code && h <= 'F'.code) h - 'A'.code + 10
					else -1;
				if (digit < 0) return null;
				code = code * 16 + digit;
			}
			return {text: String.fromCharCode(code), length: 5};
		}
		return null;
	}
}
