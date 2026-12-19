package bh.stateanim;

import bh.base.ParseError;
import bh.base.ParseError.ParseUnexpected;
import bh.base.ParsePosition;
import bh.base.Point;
#if (!macro && !noheaps)
import bh.base.Atlas2;
import bh.base.ResourceLoader;
import haxe.io.Bytes;
import bh.stateanim.AnimationSM;
import bh.base.filters.PixelOutline;
import bh.base.filters.PixelOutline.PixelOutlineFilterMode;
import bh.base.filters.ReplacePaletteShader;
#end

using StringTools;
using bh.base.MapTools;
using bh.multianim.ParseUtils;

@:nullSafety
enum APIdentifierType {
	AITString;
	AITParameter;
	AITQuotedString;
}

@:nullSafety
enum APToken {
	APEof;
	APOpen;
	APClosed;
	APComma;
	APColon;
	APSemiColon;
	APNumber(s:String); // integers and floats (#6)
	APIdentifier(s:String, keyword:Null<APKeywords>, identType:APIdentifierType);
	APCurlyClosed;
	APCurlyOpen;
	APBracketClosed;
	APBracketOpen;
	// APNewLine removed (#10) - newlines are now whitespace
	APDoubleDot;
	APAt;
	APArrow;
	APNotEquals;
	APGreater; // (#8)
	APLess; // (#8)
	APGreaterEq; // (#8)
	APLessEq; // (#8)
	APColor(i:Int); // (#11) #RRGGBB color literals
	APMinus; // (#7) unary minus before $ref
	APEquals; // (#7) = for @final assignment
}

@:nullSafety
enum AnimConditionalValue {
	ACVSingle(value:String);
	ACVMulti(values:Array<String>);
	ACVNot(inner:AnimConditionalValue);
	ACVCompare(op:AnimCompareOp, value:String); // (#8) @(level >= 3)
	ACVRange(min:String, max:String); // (#8) @(level => 1..5)
}

@:nullSafety
enum AnimCompareOp { // (#8)
	ACmpGte;
	ACmpLte;
	ACmpGt;
	ACmpLt;
}

@:nullSafety
typedef AnimConditionalSelector = Map<String, AnimConditionalValue>;

@:nullSafety
enum APKeywords {
	APSheet;
	APFile;
	APStates;
	APAllowedExtraPoints;
	APExtrapoints;
	APPlaylist;
	APCenter;
	APLoop;
	APAnimation;
	APName;
	APFps;
	APEvent;
	APDuration;
	APRandom;
	APFrames;
	APMetadata;
	APSounds;
	APAnim; // (#5) compact shorthand
	APFinal; // (#7) @final constants
	APElse; // (#1) @else
	APDefault; // (#1) @default
	APFilters; // (#12) filter declarations
	APFilter; // (#12) per-frame filter in playlist
	APNone; // (#12) filter none
	APFlipX; // (#13) horizontal flip
	APFlipY; // (#13) vertical flip
	APOffset; // a playlist line's frames drawn this many pixels over
	APLayers; // the file's layers, bottom first
	APLayer; // an animation's layer block
	APTimeline; // the layer whose frames are the animation's timeline
	APBlend; // a layer's blend mode
}

/**
 * Keyword metadata for LSP/tooling use.
 * Single source of truth for .anim keyword names, contexts, and descriptions.
 */
enum AnimKeywordContext {
	AKTopLevel;
	AKAnimationBody;
	AKPlaylistBody;
	AKFilterBody;
	AKConditional;
}

@:nullSafety
class AnimKeywordInfo {
	public final name:String;
	public final context:AnimKeywordContext;
	public final description:String;
	public final snippet:Null<String>;
	public final isBlock:Bool;

	public function new(name:String, context:AnimKeywordContext, description:String, ?snippet:String, isBlock:Bool = false) {
		this.name = name;
		this.context = context;
		this.description = description;
		this.snippet = snippet;
		this.isBlock = isBlock;
	}

	// All .anim keywords with metadata — add new keywords here
	public static final all:Array<AnimKeywordInfo> = [
		// Top-level declarations
		new AnimKeywordInfo("sheet", AKTopLevel, "Sprite sheet name", "sheet: "),
		new AnimKeywordInfo("states", AKTopLevel, "State variable declaration: `states: stateName(value1, value2)`", "states: "),
		new AnimKeywordInfo("center", AKTopLevel, "Default center point: `center: x,y`", "center: "),
		new AnimKeywordInfo("fps", AKTopLevel, "Default frames per second", "fps: "),
		new AnimKeywordInfo("loop", AKTopLevel, "Default loop count. `yes` = forever, number = N times", "loop: "),
		new AnimKeywordInfo("flipX", AKTopLevel, "Default horizontal flip (yes/no)", "flipX: yes"),
		new AnimKeywordInfo("flipY", AKTopLevel, "Default vertical flip (yes/no)", "flipY: yes"),
		new AnimKeywordInfo("allowedExtraPoints", AKTopLevel, "Declare valid extra point names for validation"),
		new AnimKeywordInfo("animation", AKTopLevel, "Named animation definition with playlist, extrapoints, and filters",
			"animation ${1:name} {\n\t$0\n}", true),
		new AnimKeywordInfo("anim", AKTopLevel, "One-liner animation shorthand: `anim name(fps:N, loop:yes): \"sheetName\"`",
			"anim ${1:name}(fps:${2:20}): \"${3:sheetName}\""),
		new AnimKeywordInfo("layers", AKTopLevel, "The file's layers, drawn bottom first: `layers: shadow, body, hat`. Before animations", "layers: "),
		new AnimKeywordInfo("metadata", AKTopLevel, "Typed key-value pairs (int, float, string, color, [list of words]). Supports state conditionals",
			"metadata {\n\t$0\n}", true),
		new AnimKeywordInfo("sounds", AKTopLevel, "The sound each event plays, by the screen manager's audio: `sounds { fire: \"fx.shot\" }`; `hold thrust: \"fx.engine\"` a sound held while that animation plays. Before animations",
			"sounds {\n\t${1:event}: \"${2:block.sound}\"\n\t$0\n}", true),
		// Animation body
		new AnimKeywordInfo("fps", AKAnimationBody, "Frames per second", "fps: "),
		new AnimKeywordInfo("loop", AKAnimationBody, "Loop count (yes = forever)", "loop: "),
		new AnimKeywordInfo("playlist", AKAnimationBody, "Frame playlist", "playlist {\n\tsheet: \"${1:name}\"\n\t$0\n}", true),
		new AnimKeywordInfo("extrapoints", AKAnimationBody, "Named points for effects/interactions. Supports state conditionals",
			"extrapoints {\n\t$0\n}", true),
		new AnimKeywordInfo("filters", AKAnimationBody, "Per-animation filter block with state conditionals",
			"filters {\n\t$0\n}", true),
		new AnimKeywordInfo("flipX", AKAnimationBody, "Horizontal flip (yes/no)", "flipX: yes"),
		new AnimKeywordInfo("flipY", AKAnimationBody, "Vertical flip (yes/no)", "flipY: yes"),
		new AnimKeywordInfo("center", AKAnimationBody, "This animation's center point, in place of the file's: `center: x,y`", "center: "),
		// Escaped newlines, never a literal spanning lines: a CRLF checkout would embed "\r\n" and the
		// packaged LSP server would differ from the one CI builds on Linux (the drift gate)
		new AnimKeywordInfo("layer", AKAnimationBody, "A layer's frames, in place of a playlist: `layer hat @(hat != none) { sheet: \"hat_walk\" }`",
			"layer ${1:name} {\n\tsheet: \"${2:name}\"\n\t$0\n}", true),
		new AnimKeywordInfo("timeline", AKAnimationBody, "The layer whose frames, durations and events are the animation's (default: the first in `layers:` order)", "timeline: "),
		// Playlist body
		new AnimKeywordInfo("sheet", AKPlaylistBody, "Sheet name. Supports `${stateName}` interpolation", "sheet: \""),
		new AnimKeywordInfo("event", AKPlaylistBody, "Event: `event <name>` (a trigger), `event <name> x, y`, `event <name> random x, y, radius`, or `event <name> { key:type => value }`"),
		new AnimKeywordInfo("filter", AKPlaylistBody, "Per-frame filter change"),
		new AnimKeywordInfo("blend", AKPlaylistBody, "In a layer block: how it is drawn, `blend: add` (alpha, add, multiply, screen, …)", "blend: "),
		new AnimKeywordInfo("offset", AKPlaylistBody, "After a `sheet:` or `file:` line: its frames drawn this many pixels over, `offset: x, y`", "offset: "),
		// Filter body
		new AnimKeywordInfo("tint", AKFilterBody, "Tint filter: `tint: #RRGGBB`", "tint: "),
		new AnimKeywordInfo("brightness", AKFilterBody, "Brightness filter: `brightness: 0.0-1.0`", "brightness: "),
		new AnimKeywordInfo("saturate", AKFilterBody, "Saturation filter", "saturate: "),
		new AnimKeywordInfo("grayscale", AKFilterBody, "Grayscale filter", "grayscale: "),
		new AnimKeywordInfo("hue", AKFilterBody, "Hue rotation filter", "hue: "),
		new AnimKeywordInfo("outline", AKFilterBody, "Outline filter: `outline: size, #color`", "outline: "),
		new AnimKeywordInfo("pixelOutline", AKFilterBody, "Pixel outline filter: `pixelOutline: #color`", "pixelOutline: "),
		new AnimKeywordInfo("replaceColor", AKFilterBody, "Color replacement: `replaceColor: [#src] => [#dst]`", "replaceColor: "),
		new AnimKeywordInfo("none", AKFilterBody, "Clear filters"),
		// Conditionals (usable in multiple contexts)
		new AnimKeywordInfo("@(", AKConditional, "Conditional: `@(state=>value)`", "@(${1:state}=>${2:value}) "),
		new AnimKeywordInfo("@else", AKConditional, "Else branch"),
		new AnimKeywordInfo("@else(", AKConditional, "Else-if with condition", "@else(${1:state}=>${2:value}) "),
		new AnimKeywordInfo("@default", AKConditional, "Default fallback"),
		new AnimKeywordInfo("@final", AKConditional, "Named constant", "@final ${1:NAME} = ${2:value}"),
		new AnimKeywordInfo("@name(", AKConditional,
			"Annotation for tools, before an animation or at the top level: `@from(\"walk.png\", grid: 32)`. Kept, never acted on",
			"@${1:name}(${2:value}) "),
	];

	public static function forContext(ctx:AnimKeywordContext):Array<AnimKeywordInfo> {
		return [for (k in all) if (k.context == ctx) k];
	}

	public static function findByName(name:String):Null<AnimKeywordInfo> {
		final lower = name.toLowerCase();
		for (k in all) {
			if (k.name.toLowerCase() == lower) return k;
		}
		return null;
	}
}

// ===================== Hand-coded Lexer =====================

@:nullSafety
private class AnimToken {
	public var type:APToken;
	public var line:Int;
	public var col:Int;
	/** Where the token is in the text, as offsets: `start` its first character, `end` just past its last. **/
	public var start:Int = 0;
	public var end:Int = 0;

	public function new(type:APToken, line:Int, col:Int) {
		this.type = type;
		this.line = line;
		this.col = col;
	}
}

private class AnimLexerHC {
	var src:String;
	var pos:Int;
	var len:Int;
	var line:Int;
	var col:Int;
	var lineStart:Int;
	var sourceName:String;

	public function new(src:String, sourceName:String) {
		this.src = src;
		this.pos = 0;
		this.len = src.length;
		this.line = 1;
		this.col = 1;
		this.lineStart = 0;
		this.sourceName = sourceName;
	}

	static final keywordMap:Map<String, APKeywords> = [
		"sheet" => APSheet, "file" => APFile, "states" => APStates,
		"allowedextrapoints" => APAllowedExtraPoints, "extrapoints" => APExtrapoints,
		"playlist" => APPlaylist, "center" => APCenter, "loop" => APLoop,
		"animation" => APAnimation, "name" => APName, "fps" => APFps,
		"event" => APEvent, "duration" => APDuration, "random" => APRandom,
		"frames" => APFrames, "metadata" => APMetadata, "sounds" => APSounds,
		"anim" => APAnim, "final" => APFinal,
		"else" => APElse, "default" => APDefault, "filters" => APFilters,
		"filter" => APFilter, "none" => APNone,
		"flipx" => APFlipX, "flipy" => APFlipY, "offset" => APOffset,
		"layers" => APLayers, "layer" => APLayer, "timeline" => APTimeline, "blend" => APBlend,
	];

	inline function ch():Int {
		return pos < len ? src.charCodeAt(pos) : -1;
	}

	static inline function isHexChar(c:Int):Bool {
		return (c >= '0'.code && c <= '9'.code) || (c >= 'a'.code && c <= 'f'.code) || (c >= 'A'.code && c <= 'F'.code);
	}

	public function nextToken():AnimToken {
		skipTrivia();
		final start = pos;
		final token = scanToken();
		token.start = start;
		token.end = pos;
		return token;
	}

	function skipTrivia():Void {
		// Skip spaces, tabs, newlines (#10 - newlines are now whitespace),
		// comments, and BOMs. Iterative on purpose: recursing per comment made
		// long comment runs in generated files a stack-overflow risk.
		while (pos < len) {
			final c = ch();
			if (c == ' '.code || c == '\t'.code) {
				pos++; col++;
			} else if (c == '\n'.code) {
				pos++; line++; col = 1; lineStart = pos;
			} else if (c == '\r'.code) {
				pos++;
				if (pos < len && ch() == '\n'.code) pos++;
				line++; col = 1; lineStart = pos;
			} else if (c == 0xFEFF) {
				// Byte-order mark: tolerated (editors prepend it), not a token.
				pos++; col++;
			} else if (c == '/'.code && pos + 1 < len && src.charCodeAt(pos + 1) == '/'.code) {
				// Line comment
				while (pos < len && ch() != '\n'.code && ch() != '\r'.code) { pos++; col++; }
			} else if (c == '/'.code && pos + 1 < len && src.charCodeAt(pos + 1) == '*'.code) {
				// Block comment
				final commentLine = line;
				final commentCol = col;
				pos += 2; col += 2;
				var blockClosed = false;
				while (pos < len) {
					if (ch() == '*'.code && pos + 1 < len && src.charCodeAt(pos + 1) == '/'.code) {
						pos += 2; col += 2;
						blockClosed = true;
						break;
					}
					if (ch() == '\n'.code) { line++; col = 1; lineStart = pos + 1; }
					else { col++; }
					pos++;
				}
				if (!blockClosed)
					throw '$sourceName:$commentLine:$commentCol: Unterminated block comment, missing closing */';
			} else break;
		}
	}

	function scanToken():AnimToken {
		final startLine = line;
		final startCol = col;

		if (pos >= len) return new AnimToken(APEof, startLine, startCol);

		final c = ch();

		// Two-char tokens (must check before single-char)
		if (c == '!'.code && pos + 1 < len && src.charCodeAt(pos + 1) == '='.code) { pos += 2; col += 2; return new AnimToken(APNotEquals, startLine, startCol); }
		if (c == '='.code && pos + 1 < len && src.charCodeAt(pos + 1) == '>'.code) { pos += 2; col += 2; return new AnimToken(APArrow, startLine, startCol); }
		if (c == '.'.code && pos + 1 < len && src.charCodeAt(pos + 1) == '.'.code) { pos += 2; col += 2; return new AnimToken(APDoubleDot, startLine, startCol); }
		if (c == '>'.code && pos + 1 < len && src.charCodeAt(pos + 1) == '='.code) { pos += 2; col += 2; return new AnimToken(APGreaterEq, startLine, startCol); } // (#8)
		if (c == '<'.code && pos + 1 < len && src.charCodeAt(pos + 1) == '='.code) { pos += 2; col += 2; return new AnimToken(APLessEq, startLine, startCol); } // (#8)

		// Single-char tokens
		switch (c) {
			case '('.code: pos++; col++; return new AnimToken(APOpen, startLine, startCol);
			case ')'.code: pos++; col++; return new AnimToken(APClosed, startLine, startCol);
			case '{'.code: pos++; col++; return new AnimToken(APCurlyOpen, startLine, startCol);
			case '}'.code: pos++; col++; return new AnimToken(APCurlyClosed, startLine, startCol);
			case '['.code: pos++; col++; return new AnimToken(APBracketOpen, startLine, startCol);
			case ']'.code: pos++; col++; return new AnimToken(APBracketClosed, startLine, startCol);
			case ','.code: pos++; col++; return new AnimToken(APComma, startLine, startCol);
			case ':'.code: pos++; col++; return new AnimToken(APColon, startLine, startCol);
			case ';'.code: pos++; col++; return new AnimToken(APSemiColon, startLine, startCol);
			case '@'.code: pos++; col++; return new AnimToken(APAt, startLine, startCol);
			case '>'.code: pos++; col++; return new AnimToken(APGreater, startLine, startCol); // (#8)
			case '<'.code: pos++; col++; return new AnimToken(APLess, startLine, startCol); // (#8)
			case '='.code: pos++; col++; return new AnimToken(APEquals, startLine, startCol); // (#7)
			default:
		}

		// Quoted string
		if (c == '"'.code) {
			pos++; col++;
			var buf = new StringBuf();
			var closed = false;
			while (pos < len) {
				final sc = ch();
				if (sc == '\\'.code && pos + 1 < len) {
					// \\, \n, the quote and \uXXXX, as in .manim (ParseUtils.stringEscape)
					final esc = ParseUtils.stringEscape(src, pos + 1, '"'.code);
					if (esc != null) { buf.add(esc.text); pos += 1 + esc.length; col += 1 + esc.length; continue; }
				}
				if (sc == '"'.code) { pos++; col++; closed = true; break; }
				// Embedded newlines are legal string content but must advance the
				// line counter, or every token after the string reports a stale line.
				if (sc == '\n'.code) { line++; col = 1; lineStart = pos + 1; }
				else col++;
				buf.addChar(sc);
				pos++;
			}
			// Without this, EOF inside a string silently swallowed the rest of the
			// file into one token and the parser failed far from the real mistake.
			if (!closed) {
				throw '$sourceName:$startLine:$startCol: Unterminated string, missing closing double quote';
			}
			return new AnimToken(APIdentifier(buf.toString(), null, AITQuotedString), startLine, startCol);
		}

		// Minus sign: produce APMinus if not followed by digit (digit case handled below as negative number) (#7)
		if (c == '-'.code) {
			if (pos + 1 < len && src.charCodeAt(pos + 1) >= '0'.code && src.charCodeAt(pos + 1) <= '9'.code) {
				// fall through to number parsing below
			} else {
				pos++; col++;
				return new AnimToken(APMinus, startLine, startCol);
			}
		}

		// Number (integer or float) (#6 adds float support)
		if ((c >= '0'.code && c <= '9'.code) || (c == '-'.code && pos + 1 < len && src.charCodeAt(pos + 1) >= '0'.code && src.charCodeAt(pos + 1) <= '9'.code)) {
			var start = pos;
			if (c == '-'.code) { pos++; col++; }
			while (pos < len && ch() >= '0'.code && ch() <= '9'.code) { pos++; col++; }
			// Float: decimal part (#6)
			if (pos < len && ch() == '.'.code && pos + 1 < len && src.charCodeAt(pos + 1) >= '0'.code && src.charCodeAt(pos + 1) <= '9'.code) {
				pos++; col++; // consume '.'
				while (pos < len && ch() >= '0'.code && ch() <= '9'.code) { pos++; col++; }
			}
			return new AnimToken(APNumber(src.substring(start, pos).replace("_", "")), startLine, startCol);
		}

		// Color literal: #RRGGBB or #RGB or #RRGGBBAA (#11)
		if (c == '#'.code) {
			pos++; col++;
			var hexStart = pos;
			while (pos < len && isHexChar(ch())) { pos++; col++; }
			final hexStr = src.substring(hexStart, pos);
			if (hexStr.length == 3) {
				// #RGB → 0xFFRRGGBB — bake opaque alpha, matching .manim strict-D
				// semantics (an alpha-0 int makes replaceColor write transparent
				// pixels and getColorOr* return invisible colors).
				final r = ("0x" + hexStr.charAt(0) + hexStr.charAt(0)).toInt();
				final g = ("0x" + hexStr.charAt(1) + hexStr.charAt(1)).toInt();
				final b = ("0x" + hexStr.charAt(2) + hexStr.charAt(2)).toInt();
				return new AnimToken(APColor(0xFF000000 | (r << 16) | (g << 8) | b), startLine, startCol);
			} else if (hexStr.length == 6) {
				// #RRGGBB → 0xFFRRGGBB — bake opaque alpha (strict-D parity).
				return new AnimToken(APColor(0xFF000000 | ("0x" + hexStr).toInt()), startLine, startCol);
			} else if (hexStr.length == 8) {
				// #RRGGBBAA → store as 0xAARRGGBB
				final rr = ("0x" + hexStr.substring(0, 2)).toInt();
				final gg = ("0x" + hexStr.substring(2, 4)).toInt();
				final bb = ("0x" + hexStr.substring(4, 6)).toInt();
				final aa = ("0x" + hexStr.substring(6, 8)).toInt();
				return new AnimToken(APColor((aa << 24) | (rr << 16) | (gg << 8) | bb), startLine, startCol);
			} else {
				// Unknown # sequence - treat as identifier starting with #
				return new AnimToken(APIdentifier("#" + hexStr, null, AITString), startLine, startCol);
			}
		}

		// Identifier (includes $)
		if (isIdentStart(c)) {
			var start = pos;
			pos++; col++;
			while (pos < len && isIdentContinue(ch())) { pos++; col++; }
			final s = src.substring(start, pos);
			final kw = keywordMap.get(s.toLowerCase());
			return new AnimToken(APIdentifier(s, kw, AITString), startLine, startCol);
		}

		// Unknown character — error loudly; silently skipping made typos
		// (stray backticks, smart quotes) vanish without a diagnostic.
		throw '$sourceName:$startLine:$startCol: Unknown character "' + String.fromCharCode(c) + '" (code $c)';
	}

	static inline function isIdentStart(c:Int):Bool {
		return (c >= 'a'.code && c <= 'z'.code) || (c >= 'A'.code && c <= 'Z'.code) || c == '_'.code || c == '$'.code;
	}

	static inline function isIdentContinue(c:Int):Bool {
		return (c >= 'a'.code && c <= 'z'.code) || (c >= 'A'.code && c <= 'Z'.code) || (c >= '0'.code && c <= '9'.code)
			|| c == '_'.code || c == '-'.code || c == '$'.code;
	}
}

// ===================== Types =====================

@:nullSafety
enum MetadataValue {
	MVInt(i:Int);
	MVFloat(f:Float); // (#6)
	MVString(s:String);
	MVColor(c:Int); // (#11) stored as 0xRRGGBB or 0xAARRGGBB
	MVList(values:Array<String>); // a list of words: `tags: [beast, wolf]`
}

@:nullSafety
typedef MetadataEntry = {
	var states:AnimConditionalSelector;
	var value:MetadataValue;
}

/**
	An annotation, `@name` or `@name(value, key: value, …)`, written at the top level of a file or
	before an animation. The engine keeps it for tools and never acts on it: `@from("walk.png",
	grid: 32)` can say where an animation's frames were cut from. Values are what metadata takes
	(numbers, strings, colours, `[lists]`), and a bare word is a string.
**/
@:nullSafety
typedef AnimAnnotation = {
	var name:String;
	/** The values without a key, in order. **/
	var args:Array<MetadataValue>;
	/** The values with a key: `grid: 32`. **/
	var named:Map<String, MetadataValue>;
	var line:Int;
	var col:Int;
}

/**
	Where a value is written in the text, so a tool can change it in place: `start` is the offset
	of its first character and `end` the offset just past its last. `path` names it:

	- `sheet`, `states`, `layers`, `center`, `fps`, `loop`, `flipX`, `flipY`, `allowedExtraPoints`, the
	  `metadata` block, and `metadata.<key>#<n>`, the value of the key's n-th entry
	- `@<name>#<n>`, a file annotation, whole
	- `animations.<i>`, the i-th animation block of the file, whole, and in it `.name`, `.fps`,
	  `.loop`, `.flipX`, `.flipY`, `.center`, `.@<name>#<n>`, `.extrapoints` (the block),
	  `.extrapoints.<point>#<n>` (the point's n-th coordinates), `.filters` (the block),
	  `.playlist#<p>` (the p-th playlist block) and in it `.<j>`, its j-th line, with `.sheet`,
	  `.file`, `.frames`, `.duration`, `.offset` and, for an event, `.at`; `.timeline`, and
	  `.layer.<name>#<n>` (the layer's n-th block) with `.blend` and its lines as a playlist's

	`#<n>` counts from 0 in the order the file has them, and `<i>` and `<j>` are indices into
	`LoadedAnimation.animations` and a playlist's `anims`.
**/
@:nullSafety
typedef AnimSpan = {
	var path:String;
	var start:Int;
	var end:Int;
	var line:Int;
	var col:Int;
}

/**
	What an .anim file says, as written: for tools, from `AnimParserResult.loaded()`. The arrays
	and maps are the parser's own; read them, never change them.
**/
@:nullSafety
typedef LoadedAnimation = {
	var sheet:Null<String>;
	var states:Map<String, Array<String>>;
	/** The states' names in the order `states:` writes them (`states` is a map, in no order). **/
	var stateOrder:Array<String>;
	/** `layers:`, bottom first; empty for a file without layers. **/
	var layers:Array<String>;
	var allowedExtraPoints:Array<String>;
	var ?center:Point;
	var ?metadata:AnimMetadata;
	/** Every metadata entry by key, in the order written, with the states it is for. **/
	var metadataEntries:Map<String, Array<MetadataEntry>>;
	var animations:Array<AnimationState>;
	/** The file-level `fps:`, `loop:`, `flipX:` and `flipY:`. **/
	var defaults:{fps:Null<Int>, loop:Null<Int>, flipX:Bool, flipY:Bool};
	/** The annotations at the top level of the file. An animation's are on the animation. **/
	var annotations:Array<AnimAnnotation>;
	var spans:Array<AnimSpan>;
	/** The `sounds { }` block: an event's name to the full name of the sound it plays; empty when none. **/
	var sounds:Map<String, String>;
	/** The `sounds { }` block's `hold` lines: an animation's name to the sound held while it plays; empty when none. **/
	var holds:Map<String, String>;
}

/**
 * Conditional matching logic, extracted so it's available in both
 * full parser (heaps) and LSP (noheaps) modes.
 */
class AnimConditionalMatcher {
	public static function matchConditionalValue(condValue:AnimConditionalValue, runtimeValue:String):Bool {
		return switch condValue {
			case ACVSingle(v): v == runtimeValue;
			case ACVMulti(vs): vs.contains(runtimeValue);
			case ACVNot(inner): !matchConditionalValue(inner, runtimeValue);
			case ACVCompare(op, cmpVal):
				final numRuntime = Std.parseFloat(runtimeValue);
				final numCmp = Std.parseFloat(cmpVal);
				if (Math.isNaN(numRuntime) || Math.isNaN(numCmp)) false;
				else switch op {
					case ACmpGte: numRuntime >= numCmp;
					case ACmpLte: numRuntime <= numCmp;
					case ACmpGt: numRuntime > numCmp;
					case ACmpLt: numRuntime < numCmp;
				};
			case ACVRange(minVal, maxVal):
				final numRuntime = Std.parseFloat(runtimeValue);
				final numMin = Std.parseFloat(minVal);
				final numMax = Std.parseFloat(maxVal);
				if (Math.isNaN(numRuntime) || Math.isNaN(numMin) || Math.isNaN(numMax)) false;
				else numRuntime >= numMin && numRuntime <= numMax;
		};
	}

	public static function countStateMatch(match:AnimConditionalSelector, selector:AnimationStateSelector):Int {
		var retVal = 0;
		for (key => value in selector) {
			final condVal = match.get(key);
			if (condVal != null) {
				if (matchConditionalValue(condVal, value))
					retVal++;
				else
					retVal -= 10000;
			}
		}
		return retVal;
	}
}

@:nullSafety
class AnimMetadata {
	final metadata:Map<String, Array<MetadataEntry>>;

	public function new(metadata:Map<String, Array<MetadataEntry>>) {
		this.metadata = metadata;
	}

	function findBestMatch(key:String, stateSelector:Null<AnimationStateSelector>):Null<MetadataValue> {
		if (metadata == null)
			return null;
		final entries = metadata[key];
		if (entries == null)
			return null;

		var bestScore = -1;
		var best:Null<MetadataEntry> = null;
		for (entry in entries) {
			final score = stateSelector != null ? AnimConditionalMatcher.countStateMatch(entry.states, stateSelector) : 0;
			if (score > bestScore) {
				best = entry;
				bestScore = score;
			}
		}
		return best != null ? best.value : null;
	}

	public function getIntOrDefault(key:String, defaultValue:Int, ?stateSelector:AnimationStateSelector):Int {
		final value = findBestMatch(key, stateSelector);
		if (value == null)
			return defaultValue;
		return switch value {
			case MVInt(i): i;
			case MVFloat(f): Std.int(f);
			case MVString(s): throw 'expected int for metadata key $key but was string $s';
			case MVColor(c): throw 'expected int for metadata key $key but was color $c';
			case MVList(vs): throw 'expected int for metadata key $key but was list $vs';
		};
	}

	public function getIntOrException(key:String, ?stateSelector:AnimationStateSelector):Int {
		final value = findBestMatch(key, stateSelector);
		if (value == null)
			throw 'metadata key $key not found';
		return switch value {
			case MVInt(i): i;
			case MVFloat(f): Std.int(f);
			case MVString(s): throw 'expected int for metadata key $key but was string $s';
			case MVColor(c): throw 'expected int for metadata key $key but was color $c';
			case MVList(vs): throw 'expected int for metadata key $key but was list $vs';
		};
	}

	public function getFloatOrDefault(key:String, defaultValue:Float, ?stateSelector:AnimationStateSelector):Float { // (#6)
		final value = findBestMatch(key, stateSelector);
		if (value == null)
			return defaultValue;
		return switch value {
			case MVInt(i): i;
			case MVFloat(f): f;
			case MVString(s): throw 'expected float for metadata key $key but was string $s';
			case MVColor(c): throw 'expected float for metadata key $key but was color $c';
			case MVList(vs): throw 'expected float for metadata key $key but was list $vs';
		};
	}

	public function getFloatOrException(key:String, ?stateSelector:AnimationStateSelector):Float { // (#6)
		final value = findBestMatch(key, stateSelector);
		if (value == null)
			throw 'metadata key $key not found';
		return switch value {
			case MVInt(i): i;
			case MVFloat(f): f;
			case MVString(s): throw 'expected float for metadata key $key but was string $s';
			case MVColor(c): throw 'expected float for metadata key $key but was color $c';
			case MVList(vs): throw 'expected float for metadata key $key but was list $vs';
		};
	}

	public function getStringOrDefault(key:String, defaultValue:String, ?stateSelector:AnimationStateSelector):String {
		final value = findBestMatch(key, stateSelector);
		if (value == null)
			return defaultValue;
		return switch value {
			case MVString(s): s;
			case MVInt(i): '$i';
			case MVFloat(f): '$f';
			case MVColor(c): '#' + StringTools.hex(c, 6);
			case MVList(vs): vs.join(", ");
		};
	}

	public function getStringOrException(key:String, ?stateSelector:AnimationStateSelector):String {
		final value = findBestMatch(key, stateSelector);
		if (value == null)
			throw 'metadata key $key not found';
		return switch value {
			case MVString(s): s;
			case MVInt(i): '$i';
			case MVFloat(f): '$f';
			case MVColor(c): '#' + StringTools.hex(c, 6);
			case MVList(vs): vs.join(", ");
		};
	}

	public function getColorOrDefault(key:String, defaultValue:Int, ?stateSelector:AnimationStateSelector):Int { // (#11)
		final value = findBestMatch(key, stateSelector);
		if (value == null)
			return defaultValue;
		return switch value {
			case MVColor(c): c;
			case MVInt(i): i;
			case MVString(s): throw 'expected color for metadata key $key but was string $s';
			case MVFloat(f): throw 'expected color for metadata key $key but was float $f';
			case MVList(vs): throw 'expected color for metadata key $key but was list $vs';
		};
	}

	public function getColorOrException(key:String, ?stateSelector:AnimationStateSelector):Int { // (#11)
		final value = findBestMatch(key, stateSelector);
		if (value == null)
			throw 'metadata key $key not found';
		return switch value {
			case MVColor(c): c;
			case MVInt(i): i;
			case MVString(s): throw 'expected color for metadata key $key but was string $s';
			case MVFloat(f): throw 'expected color for metadata key $key but was float $f';
			case MVList(vs): throw 'expected color for metadata key $key but was list $vs';
		};
	}

	/** A list of words (`tags: [beast, wolf]`); a single string is a list of one. **/
	public function getListOrDefault(key:String, defaultValue:Array<String>, ?stateSelector:AnimationStateSelector):Array<String> {
		final value = findBestMatch(key, stateSelector);
		if (value == null)
			return defaultValue;
		return listOf(key, value);
	}

	public function getListOrException(key:String, ?stateSelector:AnimationStateSelector):Array<String> {
		final value = findBestMatch(key, stateSelector);
		if (value == null)
			throw 'metadata key $key not found';
		return listOf(key, value);
	}

	static function listOf(key:String, value:MetadataValue):Array<String> {
		return switch value {
			case MVList(vs): vs.copy();
			case MVString(s): [s];
			case MVInt(i): throw 'expected list for metadata key $key but was int $i';
			case MVFloat(f): throw 'expected list for metadata key $key but was float $f';
			case MVColor(c): throw 'expected list for metadata key $key but was color $c';
		};
	}
}

@:nullSafety
#if (!macro && !noheaps)
@:using(AnimParser.ExtraPointsHelper)
#end
typedef ExtraPoints = {
	var states:AnimConditionalSelector;
	var point:Point;
	var ?visited:Bool;
}

@:nullSafety
enum AnimPlaylistFrames {
	// `offset`: the line's frames drawn that many pixels over (`offset: x, y`), a nudge of the art
	SheetFrameAnim(name:String, durationMilliseconds:Null<Int>, ?offset:Point);
	SheetFrameAnimWithIndex(name:String, from:Null<Int>, to:Null<Int>, durationMilliseconds:Null<Int>, ?offset:Point);
	FileSingleFrame(filename:String, durationMilliseconds:Null<Int>, ?offset:Point);
	// `event name` (a trigger), `event name x, y`, `event name random x, y, radius`
	PlaylistTrigger(name:String);
	PlaylistPointEvent(name:String, point:Point);
	PlaylistRandomPointEvent(name:String, point:Point, radius:Float);
	PlaylistEventData(name:String, meta:Map<String, MetadataValue>); // (#9) event with typed metadata
	PlaylistFilter(filter:AnimFilterType); // (#12) per-frame filter change
}

@:nullSafety
typedef Playlist = {
	var states:AnimConditionalSelector;
	var anims:Array<AnimPlaylistFrames>;
	var ?visited:Bool;
}

@:nullSafety
enum AnimFilterType { // (#12)
	AFTint(color:Int);
	AFBrightness(v:Float);
	AFSaturate(v:Float);
	AFGrayscale(v:Float);
	AFHue(v:Float);
	AFOutline(size:Float, color:Int);
	AFPixelOutline(color:Int);
	AFReplaceColor(sourceColors:Array<Int>, replacementColors:Array<Int>);
	AFNone;
}

@:nullSafety
typedef AnimFilterEntry = { // (#12)
	var states:AnimConditionalSelector;
	var filter:AnimFilterType;
	// (#P3) Alternation group id. 0 = unconditional (always applies).
	// Positive = member of an alternation chain — exactly one entry per group fires,
	// chosen by best state match. A chain starts at an `@(cond)` entry and extends
	// through subsequent `@else` / `@else(cond)` / `@default` siblings.
	var ?group:Int;
}

@:nullSafety
typedef AnimationState = {
	var name:String;
	var states:AnimConditionalSelector;
	var fps:Null<Int>;
	var loop:Null<Int>; // -1 = forever, null = no loop, N = loop N times
	var extraPoint:Map<String, Array<ExtraPoints>>;
	var playlist:Array<Playlist>;
	var ?visited:Bool;
	var ?filters:Array<AnimFilterEntry>; // (#12)
	var ?flipX:Bool; // (#13) horizontal flip
	var ?flipY:Bool; // (#13) vertical flip
	// `center: x, y` in the animation: its frames, extra points and flip about it in place of the file's
	var ?center:Point;
	var ?annotations:Array<AnimAnnotation>; // written before the animation, kept for tools
	// A layered animation: every `layer` block, in the order written, the timeline's included, and
	// the timeline's name. `playlist` then holds the timeline's blocks, so it plays as a playlist does.
	var ?layers:Array<AnimLayer>;
	var ?timeline:String;
}

/**
	A `layer name @(cond) { … }` block of an animation: the frames of one of the file's `layers:`
	for the states it matches. `anims` holds only `sheet:` and `file:` lines, except in the timeline,
	which may have events and filters as a playlist does.
**/
@:nullSafety
typedef AnimLayer = {
	var name:String;
	var states:AnimConditionalSelector;
	var anims:Array<AnimPlaylistFrames>;
	/** `blend: add`: one of alpha, add, multiply, screen, alphaAdd, softAdd, alphaMultiply, erase, sub, max, min, none. **/
	var ?blend:String;
	var ?visited:Bool;
}

#if (!macro && !noheaps)
@:nullSafety
class ExtraPointsHelper {
	public static function toPoint(pt:ExtraPoints) {
		return new h2d.col.IPoint(pt.point.x, pt.point.y);
	}
}
#end

@:nullSafety
class AnimUnexpected<Token> extends ParseUnexpected<Token> {
	final message:String;

	public function new(token:Token, pos:ParsePosition, message) {
		super(token, pos);
		this.token = token;
		this.message = message;
	}

	override public function toString() {
		return '$message: unexpected $token at ' + this.pos.format();
	}
}

@:nullSafety
class InvalidSyntax extends ParseError {
	public var error:String;

	public function new(error, pos:ParsePosition) {
		super(pos);
		this.error = 'Error $error, ' + pos.format();
	}

	public override function toString() {
		return error;
	}
}

@:nullSafety
typedef AnimationStateSelector = Map<String, String>;

#if (!macro && !noheaps)
@:nullSafety
interface AnimParserResult {
	var definedStates(default, never):Map<String, Array<String>>;
	var metadata(default, never):Null<AnimMetadata>;
	/** The file's `sounds { }` block: an event's name to the full name of the sound it plays; empty when none. */
	var sounds(default, never):Map<String, String>;
	/** The block's `hold anim: "…"` lines: an animation's name to the sound held while it plays; empty when none. */
	var holds(default, never):Map<String, String>;

	function createAnimSM(stateSelector:AnimationStateSelector):AnimationSM;

	/** What the file says, as written, with its annotations and where each value is: for tools. **/
	function loaded():LoadedAnimation;
}
#end

// ===================== Parser =====================

/**
	An .anim file read and checked, with no Heaps: what it says (`loaded()`, `parseLoaded`) and which
	of its animations, playlists, layers and points a set of states picks (the static finders), for a
	tool, the LSP or `ManimNeeds`. `AnimParser` adds what plays it: frames from the loader's sheets
	and state machines.
**/
@:nullSafety
class AnimFileParser {
	var tokens:Array<AnimToken>;
	var tpos:Int;
	var sourceName:String;

	var animations:Array<AnimationState> = [];
	var animationNames:Array<String> = [];
	var allowedExtraPoints:Array<String> = [];
	public var definedStates(default, null):Map<String, Array<String>> = [];
	var definedStatesIndexes:Array<String> = [];
	var sheetName:Null<String> = null;
	var center:Null<Point> = null;
	var metadataMap:Map<String, Array<MetadataEntry>> = [];
	public var metadata(default, null):Null<AnimMetadata> = null;
	/** The file's `sounds { }` block: an event's name to the full name of the sound it plays. */
	public var sounds(default, null):Map<String, String> = [];
	/** The block's `hold anim: "…"` lines: an animation's name to the sound held while it plays. */
	public var holds(default, null):Map<String, String> = [];
	var soundsDefined:Bool = false;
	var constants:Map<String, Float> = []; // (#7) @final named constants
	var defaultFps:Null<Int> = null; // (#3) file-level fps default
	var defaultLoop:Null<Int> = null; // (#3) file-level loop default
	var defaultFlipX:Bool = false; // (#13) file-level flipX default
	var defaultFlipY:Bool = false; // (#13) file-level flipY default
	// For tools (loaded()): the file's own annotations, those read and not yet given to what
	// follows them, and where each value is written
	var annotations:Array<AnimAnnotation> = [];
	var layerNames:Array<String> = []; // `layers:`, bottom first
	var pendingAnnotations:Array<{annotation:AnimAnnotation, start:Int, end:Int}> = [];
	// Where each value is written: kept only when the parse is asked for it (`withSpans`), as only tools read it
	final withSpans:Bool;
	var spans:Array<AnimSpan> = [];

	// ===================== Token Access =====================

	inline function peek():APToken {
		return tokens[tpos].type;
	}

	function peekAt(offset:Int):APToken { // lookahead
		final idx = tpos + offset;
		return idx < tokens.length ? tokens[idx].type : APEof;
	}

	function advance():AnimToken {
		final t = tokens[tpos];
		if (tpos < tokens.length - 1) tpos++;
		return t;
	}

	function expect(type:APToken):Void {
		if (!Type.enumEq(peek(), type))
			syntaxError('expected $type, got ' + peek());
		advance();
	}

	function match(type:APToken):Bool {
		if (Type.enumEq(peek(), type)) {
			advance();
			return true;
		}
		return false;
	}

	function curPos():ParsePosition {
		final t = tokens[tpos];
		return new ParsePosition(sourceName, t.line, t.col);
	}

	function syntaxError(error:String, ?pos:ParsePosition):Dynamic {
		final p = pos != null ? pos : curPos();
		final err = new InvalidSyntax(error, p);
		#if MULTIANIM_DEV
		trace('AnimParser syntax error in $sourceName: $err');
		#end
		throw err;
	}

	function unexpectedError(?message:String):Dynamic {
		final err = new AnimUnexpected(peek(), curPos(), message ?? "unexpected");
		#if MULTIANIM_DEV
		trace('AnimParser unexpected token in $sourceName: $err');
		#end
		throw err;
	}

	// ===================== Entry Points =====================

	/** What an .anim file says, read with no Heaps (`loaded()`); throws as `AnimParser.parseString` does. `withSpans`: keep where each value is written. **/
	public static function parseLoaded(content:String, sourceName:String, withSpans = false):LoadedAnimation {
		final p = new AnimFileParser(tokenize(content, sourceName), sourceName, withSpans);
		p.parseChecked();
		return p.loaded();
	}

	static function tokenize(content:String, sourceName:String):Array<AnimToken> {
		final lexer = new AnimLexerHC(content, sourceName);
		var tokens:Array<AnimToken> = [];
		while (true) {
			final t = lexer.nextToken();
			tokens.push(t);
			if (Type.enumEq(t.type, APEof)) break;
		}
		return tokens;
	}

	function new(tokens:Array<AnimToken>, sourceName:String, withSpans:Bool) {
		this.tokens = tokens;
		this.tpos = 0;
		this.withSpans = withSpans;
		this.sourceName = sourceName;
	}

	/** `parse()`, its error rethrown as it is. **/
	function parseChecked():Void {
		try {
			parse();
		} catch (e:Dynamic) {
			// catch (e:Dynamic) on purpose: a typed `catch (e)` wraps thrown
			// values in haxe.ValueException on rethrow, which breaks
			// Std.isOfType(e, InvalidSyntax) classification at catch sites
			// (strict mode, hot reload, DevBridge).
			#if MULTIANIM_DEV
			trace('AnimParser.parseString failed for $sourceName: $e');
			#end
			throw e;
		}
	}

	// ===================== Main Parse =====================

	@:nullSafety(Off)
	function parse():Void {
		var animationParsingStarted = false;
		while (true) {
			// Annotations belong to the animation that follows them; before anything else, to the file
			switch (peek()) {
				case APAt | APIdentifier(_, APAnimation | APAnim, AITString):
				default:
					attachAnnotations(annotations, "");
			}
			switch (peek()) {
				case APEof:
					break;
				case APIdentifier(_, APSheet, AITString):
					advance();
					expect(APColon);
					final value = spanned("sheet", expectIdentifier);
					if (animationParsingStarted) syntaxError("sheet must be defined before animations");
					if (sheetName != null) syntaxError("sheet already defined");
					sheetName = value;
				case APIdentifier(_, APStates, AITString):
					advance();
					expect(APColon);
					if (animationParsingStarted) syntaxError("states must be defined before animations");
					if (definedStates.count() > 0) syntaxError("states already defined");
					definedStates = spanned("states", parseAllStates);
				case APIdentifier(_, APAllowedExtraPoints, AITString):
					advance();
					expect(APColon);
					if (animationParsingStarted) syntaxError("allowedExtraPoints must be defined before animations");
					if (allowedExtraPoints.length > 0) syntaxError("allowedExtraPoints already defined");
					allowedExtraPoints = spanned("allowedExtraPoints", () -> {
						expect(APBracketOpen);
						parseListUntilBracket();
					});
				case APIdentifier(_, APLayers, AITString):
					advance();
					expect(APColon);
					if (animationParsingStarted) syntaxError("layers must be declared before animations");
					if (layerNames.length > 0) syntaxError("layers already declared");
					layerNames = spanned("layers", parseLayerNames);
				case APIdentifier(_, APCenter, AITString):
					advance();
					expect(APColon);
					if (center != null) syntaxError("center already defined");
					center = spanned("center", parseCoordinates);
				case APIdentifier(_, APMetadata, AITString):
					final blockToken = tpos;
					advance();
					expect(APCurlyOpen);
					if (animationParsingStarted) syntaxError("metadata must be defined before animations");
					if (metadataMap.count() > 0) syntaxError("metadata already defined");
					parseMetadata();
					markSpan("metadata", blockToken);
				case APIdentifier(_, APSounds, AITString):
					// sounds { fire: "fx.shot" }: the sound each event plays, through the loader's audio
					final blockToken = tpos;
					advance();
					expect(APCurlyOpen);
					if (animationParsingStarted) syntaxError("sounds must be defined before animations");
					if (soundsDefined) syntaxError("sounds already defined");
					soundsDefined = true;
					parseSounds();
					markSpan("sounds", blockToken);
				case APIdentifier(_, APFps, AITString): // (#3) file-level fps default
					advance();
					expect(APColon);
					if (animationParsingStarted) syntaxError("file-level fps default must be before animations");
					if (defaultFps != null) syntaxError("default fps already set");
					final parsedDefaultFps = spanned("fps", parseIntNumber);
					if (parsedDefaultFps <= 0) syntaxError("default fps must be greater than 0");
					defaultFps = parsedDefaultFps;
				case APIdentifier(_, APLoop, AITString): // (#3) file-level loop default
					advance();
					expect(APColon);
					if (animationParsingStarted) syntaxError("file-level loop default must be before animations");
					defaultLoop = spanned("loop", parseLoopValue);
				case APIdentifier(_, APFlipX, AITString): // (#13) file-level flipX default
					advance();
					expect(APColon);
					if (animationParsingStarted) syntaxError("file-level flipX default must be before animations");
					defaultFlipX = spanned("flipX", parseBoolValue);
				case APIdentifier(_, APFlipY, AITString): // (#13) file-level flipY default
					advance();
					expect(APColon);
					if (animationParsingStarted) syntaxError("file-level flipY default must be before animations");
					defaultFlipY = spanned("flipY", parseBoolValue);
				case APAt: // (#7) @final constants, or an annotation for tools
					final atToken = tpos;
					advance();
					switch peek() {
						case APIdentifier(_, APFinal, _): // @final name = expr
							attachAnnotations(annotations, "");
							advance();
							if (animationParsingStarted) syntaxError("@final must be declared before animations");
							final constName = expectIdentifier();
							expect(APEquals);
							final constVal = parseConstantExpr();
							if (constants.exists(constName)) syntaxError('@final "$constName" already defined');
							constants.set(constName, constVal);
						case APIdentifier(_, APElse | APDefault, _):
							unexpectedError("@else and @default belong to a condition, not the top level");
						case APIdentifier(_, _, AITString): // @name or @name(…)
							final annotation = parseAnnotation(atToken);
							pendingAnnotations.push({annotation: annotation, start: tokens[atToken].start, end: tokens[tpos - 1].end});
						default:
							unexpectedError("expected 'final' or an annotation name after @");
					}
				case APIdentifier(_, APAnimation, AITString): // full animation block
					final blockToken = tpos;
					final index = animations.length;
					final path = 'animations.$index';
					advance();
					animationParsingStarted = true;

					// (#2) Optional name in header: animation name { } or animation name @(cond) { }
					var headerName:Null<String> = null;
					switch [peek(), peekAt(1)] {
						case [APIdentifier(s, _, AITString), APCurlyOpen | APAt]:
							advance();
							headerName = s;
							markSpan('$path.name', tpos - 1);
						case _:
					}

					final animationStates = parseStates(); // (#1) handles @else, @default
					for (key => value in animationStates) {
						parserValidateConditionalState(definedStates, key, value);
					}
					expect(APCurlyOpen);
					final startOfAnim = curPos();
					var parsedAnim = parseAnimation(definedStates, animationStates, allowedExtraPoints, path, headerName);
					final animFps = parsedAnim.fps ?? defaultFps;
					if (animFps == null) syntaxError("fps expected (set fps in animation body or as file-level default)", startOfAnim);
					var anim:AnimationState = {
						states: animationStates,
						name: parsedAnim.name,
						loop: parsedAnim.loop ?? defaultLoop,
						fps: animFps,
						extraPoint: parsedAnim.extraPoints,
						playlist: parsedAnim.playlist,
						filters: parsedAnim.filters,
						flipX: parsedAnim.flipX ?? defaultFlipX,
						flipY: parsedAnim.flipY ?? defaultFlipY,
						center: parsedAnim.center,
						annotations: [],
						layers: parsedAnim.layers.length > 0 ? parsedAnim.layers : null,
						timeline: parsedAnim.timeline,
					};
					animations.push(anim);
					markSpan(path, blockToken);
					attachAnnotations(anim.annotations, '$path.');
				case APIdentifier(_, APAnim, AITString): // (#5) compact shorthand: anim name(fps:N, loop:yes): "sheet"
					final blockToken = tpos;
					final index = animations.length;
					advance();
					animationParsingStarted = true;
					parseAnimShorthand('animations.$index');
					markSpan('animations.$index', blockToken);
					attachAnnotations(animations[index].annotations, 'animations.$index.');
				default:
					unexpectedError();
			}
		}

		// Post-parse validation
		for (anim => _ in holds)
			if (!animationNames.contains(anim))
				syntaxError('sounds: hold $anim: no animation $anim (' + animationNames.join(", ") + ')');
		// Only the states a condition names decide what is picked: the others stay at their first
		// value, so a file with many states and few conditions is checked in few steps
		final allStates = try createAllStates(definedStates, conditionedStates(animations)) catch (e:String) syntaxError(e);
		#if MULTIANIM_DEV
		if (allStates.length > 50) {
			trace('Warning: large number of states in AnimParser: ' + allStates.length);
		}
		#end

		for (state in allStates) {
			for (name in animationNames) {
				// findBestStateMatch throws a plain String on ambiguous selectors —
				// convert it into a positioned InvalidSyntax so strict mode, hot
				// reload, and DevBridge catch sites get a structured diagnostic.
				var anim = try findAnimationInternal(name, state, animations) catch (e:String) syntaxError(e);
				// An animation with no arm for these states is left out of their machine
				// (an enemy on the heroes' sheet has fewer animations); the reachability
				// pass below still rejects one that matches no states at all.
				if (anim == null) continue;
				anim.visited = true;

				for (ePoint in allowedExtraPoints) {
					var p = try findExtraPoint(ePoint, state, anim, definedStates) catch (e:String) syntaxError(e);
					if (p != null) p.visited = true;
				}

				var playlist = try findPlaylist(state, anim, definedStates) catch (e:String) syntaxError(e);
				if (playlist == null)
					syntaxError(anim.timeline != null ? 'the timeline of ' + anim.name + ', layer ' + anim.timeline + ', has no block for $state' : 'no playlist for $state, id ' + anim.name);
				else playlist.visited = true;

				final animLayers = anim.layers;
				if (animLayers != null)
					for (layerName in layerNames) {
						if (layerName == anim.timeline) continue;
						final blocks = animLayers.filter(l -> l.name == layerName);
						if (blocks.length == 0) continue;
						final block = try findBestStateMatch(blocks, state, 'layer $layerName of ' + anim.name) catch (e:String) syntaxError(e);
						if (block != null) block.visited = true;
					}
			}
		}

		// `visited` is a null-default optional field — unvisited entries hold null,
		// and `null == false` is false, so `== false` checks can never fire. Compare
		// against `!= true` so fully-shadowed entries are rejected as intended.
		for (anim in animations) {
			if (anim.visited != true) syntaxError('animation ' + anim.name + ' not reachable');
			for (ek => ev in anim.extraPoint) {
				for (ePoint in ev) {
					if (ePoint.visited != true)
						syntaxError('Extra point $ek in anim ' + anim.name + ' not reachable ' + ePoint.states);
				}
			}
			for (pl in anim.playlist) {
				if (pl.visited != true)
					syntaxError('Playlist in anim ' + anim.name + ' not reachable ' + pl.states);
			}
			final animLayers = anim.layers;
			if (animLayers != null)
				for (l in animLayers)
					if (l.name != anim.timeline && l.visited != true)
						syntaxError('Layer ' + l.name + ' in anim ' + anim.name + ' not reachable ' + l.states);
		}

		// Comparison/range conditionals evaluate operands numerically at match
		// time and silently fail on NaN — an arm comparing a state whose
		// declared values are all non-numeric can never match. Reject at parse.
		for (anim in animations) {
			validateComparisonConditionals(anim.states, 'animation ' + anim.name);
			for (pl in anim.playlist)
				validateComparisonConditionals(pl.states, 'playlist in animation ' + anim.name);
			for (ek => ev in anim.extraPoint)
				for (ePoint in ev)
					validateComparisonConditionals(ePoint.states, 'extra point $ek in animation ' + anim.name);
			if (anim.filters != null)
				for (f in anim.filters)
					validateComparisonConditionals(f.states, 'filter in animation ' + anim.name);
		}
		this.metadata = metadataMap.count() > 0 ? new AnimMetadata(metadataMap) : null;
	}

	// ===================== For Tools =====================

	public function loaded():LoadedAnimation {
		return {
			sheet: sheetName,
			states: definedStates,
			stateOrder: definedStatesIndexes,
			layers: layerNames,
			allowedExtraPoints: allowedExtraPoints,
			center: center,
			metadata: metadata,
			metadataEntries: metadataMap,
			animations: animations,
			defaults: {fps: defaultFps, loop: defaultLoop, flipX: defaultFlipX, flipY: defaultFlipY},
			annotations: annotations,
			spans: spans,
			sounds: sounds,
			holds: holds,
		};
	}

	/** Records that the tokens from `fromToken` to the last one read are where `path` is written. **/
	function markSpan(path:String, fromToken:Int):Void {
		if (!withSpans)
			return;
		final first = tokens[fromToken];
		final last = tokens[tpos > fromToken ? tpos - 1 : fromToken];
		spans.push({path: path, start: first.start, end: last.end, line: first.line, col: first.col});
	}

	/** Parses one value with `parse` and records where it is written as `path`. **/
	inline function spanned<T>(path:String, parse:() -> T):T {
		final from = tpos;
		final value = parse();
		markSpan(path, from);
		return value;
	}

	/** Gives the annotations read so far to `to`, the file's or an animation's, `pathPrefix` naming it in spans. **/
	function attachAnnotations(to:Null<Array<AnimAnnotation>>, pathPrefix:String):Void {
		if (to == null || pendingAnnotations.length == 0)
			return;
		for (pending in pendingAnnotations) {
			final name = pending.annotation.name;
			var n = 0;
			for (a in to)
				if (a.name == name) n++;
			to.push(pending.annotation);
			if (withSpans)
				spans.push({path: '$pathPrefix@$name#$n', start: pending.start, end: pending.end, line: pending.annotation.line, col: pending.annotation.col});
		}
		pendingAnnotations = [];
	}

	/** `name` or `name(value, key: value, …)`, the `@` at `atToken` already read. **/
	function parseAnnotation(atToken:Int):AnimAnnotation {
		final name = expectIdentifier();
		final args:Array<MetadataValue> = [];
		final named:Map<String, MetadataValue> = [];
		if (match(APOpen)) {
			var first = true;
			while (!match(APClosed)) {
				if (!first) expect(APComma);
				first = false;
				switch [peek(), peekAt(1)] {
					case [APIdentifier(key, _, AITString), APColon]:
						advance();
						advance();
						if (named.exists(key)) syntaxError('annotation @$name: "$key" is given twice');
						named.set(key, parseAnnotationValue(name));
					default:
						args.push(parseAnnotationValue(name));
				}
			}
		}
		final at = tokens[atToken];
		return {name: name, args: args, named: named, line: at.line, col: at.col};
	}

	function parseAnnotationValue(annotationName:String):MetadataValue {
		switch peek() {
			case APNumber(s):
				advance();
				return s.contains(".") ? MVFloat(Std.parseFloat(s)) : MVInt(s.toInt());
			case APIdentifier(s, _, AITString | AITQuotedString): // a string, or a bare word read as one
				advance();
				return MVString(s);
			case APColor(c):
				advance();
				return MVColor(c);
			case APBracketOpen:
				advance();
				return MVList(parseWordList());
			default:
				return unexpectedError('annotation @$annotationName: expected a number, a string, a word, a colour or a [list]');
		}
	}

	/** `a, "b c", 3]`, the `[` already read: the words of a list, as strings. **/
	function parseWordList():Array<String> {
		final words:Array<String> = [];
		if (match(APBracketClosed))
			return words;
		while (true) {
			words.push(expectIdentifier());
			if (match(APComma)) continue;
			expect(APBracketClosed);
			return words;
		}
	}

	// ===================== Parse Helpers =====================

	function expectIdentifier():String {
		switch (peek()) {
			case APIdentifier(s, _, AITString | AITQuotedString):
				advance();
				return s;
			case APNumber(s):
				advance();
				return s;
			default:
				return syntaxError('expected identifier, got ' + peek());
		}
	}

	// (#6) Parse a number (integer or float) and return as string
	function parseIntNumber():Int {
		switch peek() {
			case APNumber(s):
				advance();
				return Std.parseInt(s) ?? syntaxError('expected integer, got "$s"');
			default:
				return unexpectedError("expected integer number");
		}
	}

	// (#7) Parse a constant expression: number, -number, $ref, -$ref
	@:nullSafety(Off)
	function parseConstantExpr():Float {
		var isNeg = match(APMinus);
		switch peek() {
			case APNumber(s):
				advance();
				final f = Std.parseFloat(s);
				return isNeg ? -f : f;
			case APIdentifier(s, _, AITString) if (s.charAt(0) == '$'):
				advance();
				final refName = s.substring(1);
				final cv = constants.get(refName);
				if (cv == null) syntaxError('constant "$refName" not defined. Defined constants: ' + ([for (k in constants.keys()) k]));
				return isNeg ? -(cv : Float) : (cv : Float);
			default:
				return unexpectedError("expected number or $constant");
		}
	}

	// (#6) Parse coordinate component: integer, float-rounded-to-int, or $ref
	function parseIntCoord():Int {
		return Std.int(parseConstantExpr());
	}

	function parseCoordinates():Point {
		final x = parseIntCoord();
		expect(APComma);
		final y = parseIntCoord();
		return {x: x, y: y};
	}

	// (#3) Parse a loop value (yes/no/number)
	@:nullSafety(Off)
	function parseLoopValue():Null<Int> {
		switch peek() {
			case APIdentifier("true" | "yes", _, _):
				advance();
				return -1;
			case APIdentifier("false" | "no", _, _):
				advance();
				return null;
			case APNumber(number):
				advance();
				final cnt = Std.parseInt(number);
				if (cnt == null || cnt <= 0) syntaxError("loop counter must be greater than 0");
				return cnt;
			default:
				return unexpectedError("expected loop value (yes/no/true/false/number)");
		}
	}

	function parseBoolValue():Bool { // (#13) yes/no/true/false
		switch peek() {
			case APIdentifier("true" | "yes", _, _):
				advance();
				return true;
			case APIdentifier("false" | "no", _, _):
				advance();
				return false;
			default:
				return unexpectedError("expected yes/no/true/false");
		}
	}

	function parseAllStates():Map<String, Array<String>> {
		var states:Map<String, Array<String>> = [];
		switch (peek()) {
			case APIdentifier(stateName, _, _):
				advance();
				expect(APOpen);
				var list = parseList();
				if (states.exists(stateName)) syntaxError('State $stateName already defined');
				states.set(stateName, list);
				definedStatesIndexes.push(stateName);
				while (match(APComma)) {
					switch (peek()) {
						case APIdentifier(sn, _, _):
							advance();
							expect(APOpen);
							var l = parseList();
							if (states.exists(sn)) syntaxError('State $sn already defined');
							states.set(sn, l);
							definedStatesIndexes.push(sn);
						default:
							break;
					}
				}
			default:
				unexpectedError("expected state definition");
		}
		return states;
	}

	// Reject comparison/range conditionals that can never match: non-numeric
	// operands, or a state whose declared values are all non-numeric (matching
	// parses both sides with Std.parseFloat and silently fails on NaN).
	function validateComparisonConditionals(selector:Null<AnimConditionalSelector>, context:String):Void {
		if (selector == null)
			return;
		for (stateName => cond in selector)
			validateComparisonConditionalValue(stateName, cond, context);
	}

	function validateComparisonConditionalValue(stateName:String, cond:AnimConditionalValue, context:String):Void {
		switch cond {
			case ACVCompare(_, v):
				if (Math.isNaN(Std.parseFloat(v)))
					syntaxError('$context: comparison operand "$v" for state "$stateName" is not numeric — the condition can never match');
				requireNumericStateValue(stateName, context);
			case ACVRange(min, max):
				if (Math.isNaN(Std.parseFloat(min)) || Math.isNaN(Std.parseFloat(max)))
					syntaxError('$context: range bounds "$min".."$max" for state "$stateName" are not numeric — the condition can never match');
				requireNumericStateValue(stateName, context);
			case ACVNot(inner):
				validateComparisonConditionalValue(stateName, inner, context);
			default:
		}
	}

	function requireNumericStateValue(stateName:String, context:String):Void {
		final values = definedStates.get(stateName);
		if (values == null)
			return; // unknown state names are diagnosed elsewhere
		for (v in values)
			if (!Math.isNaN(Std.parseFloat(v)))
				return;
		syntaxError('$context: state "$stateName" has no numeric declared values (' + values.join(", ") + ') — a comparison/range condition on it can never match');
	}

	// (#1) parseStates: handles @(cond), @else, @else(cond), @default
	function parseStates():AnimConditionalSelector {
		var states:AnimConditionalSelector = [];
		while (true) {
			switch (peek()) {
				case APAt:
					advance();
					switch peek() {
						case APIdentifier(_, APElse, _): // @else or @else(cond)
							advance();
							// A preceding @(cond) in the same header would be silently
							// discarded below — the combination has no defined meaning.
							if (states.keys().hasNext())
								syntaxError("@else cannot follow @(...) in the same header — for AND put the conditions in one @(a => x, b => y), or use @else on its own");
							if (match(APOpen)) {
								// @else(condition) - parse just that condition
								var elseStates:AnimConditionalSelector = [];
								parseConditionalState(elseStates);
								return elseStates;
							}
							return []; // bare @else = empty selector (fallback, matches everything)
						case APIdentifier(_, APDefault, _): // @default
							advance();
							// Same silent-discard hazard as @else above.
							if (states.keys().hasNext())
								syntaxError("@default cannot follow @(...) in the same header — remove the condition or the @default");
							return []; // empty selector (matches everything, lowest priority)
						case APOpen: // @(cond)
							advance();
							parseConditionalState(states);
						default:
							return unexpectedError("expected (, else, or default after @");
					}
				default:
					return states;
			}
		}
	}

	/** One `@(…)`'s conditions, after its `(`: `state => value`, and more after commas, all of which
	 *  must hold (`.manim`'s comma form, the same as stacking `@(a => x) @(b => y)`). */
	function parseConditionalState(states:AnimConditionalSelector):Void {
		while (true) {
			parseOneCondition(states);
			if (match(APComma)) continue;
			expect(APClosed);
			return;
		}
	}

	function parseOneCondition(states:AnimConditionalSelector):Void {
		final stateName = expectIdentifier();

		var condValue:AnimConditionalValue;
		switch (peek()) {
			case APArrow: // =>  — single value, multi-value [a,b], or range a..b
				advance();
				switch peek() {
					case APBracketOpen: // @(state=>[a,b])
						advance();
						condValue = ACVMulti(parseConditionalValueList());
					case APNumber(v):
						advance();
						if (match(APDoubleDot)) { // @(state=>1..5) range
							final val2 = expectIdentifier();
							condValue = ACVRange(v, val2);
						} else {
							condValue = ACVSingle(v);
						}
					case APIdentifier(v, _, AITString | AITQuotedString):
						advance();
						if (match(APDoubleDot)) { // @(state=>a..b) range
							final val2 = expectIdentifier();
							condValue = ACVRange(v, val2);
						} else {
							condValue = ACVSingle(v);
						}
					default:
						condValue = syntaxError("Expected value, [values], or range after =>");
				}
			case APNotEquals: // !=
				advance();
				var innerVal:AnimConditionalValue;
				switch peek() {
					case APBracketOpen:
						advance();
						innerVal = ACVMulti(parseConditionalValueList());
					case APIdentifier(value, _, AITString | AITQuotedString):
						advance();
						innerVal = ACVSingle(value);
					case APNumber(value):
						advance();
						innerVal = ACVSingle(value);
					default:
						innerVal = syntaxError("Expected value or [values] after !=");
				}
				condValue = ACVNot(innerVal);
			case APGreaterEq: // >= (#8)
				advance();
				condValue = ACVCompare(ACmpGte, expectSignedIdentifier());
			case APLessEq: // <= (#8)
				advance();
				condValue = ACVCompare(ACmpLte, expectSignedIdentifier());
			case APGreater: // > (#8)
				advance();
				condValue = ACVCompare(ACmpGt, expectSignedIdentifier());
			case APLess: // < (#8)
				advance();
				condValue = ACVCompare(ACmpLt, expectSignedIdentifier());
			default:
				condValue = syntaxError("Expected =>, !=, >=, <=, >, or < in conditional");
		}

		if (states.exists(stateName))
			syntaxError('duplicate state "$stateName" in conditional');
		states.set(stateName, condValue);
	}

	// Accepts an optional leading minus so comparisons like @(level >= -1) parse.
	function expectSignedIdentifier():String {
		final negative = match(APMinus);
		final s = expectIdentifier();
		return negative ? "-" + s : s;
	}

	function parseConditionalValueList():Array<String> {
		var values:Array<String> = [];
		while (true) {
			values.push(expectIdentifier());
			if (match(APComma)) continue;
			expect(APBracketClosed);
			return values;
		}
	}

	function parseList():Array<String> {
		var list:Array<String> = [];
		while (true) {
			list.push(expectIdentifier());
			if (match(APComma)) continue;
			expect(APClosed);
			return list;
		}
	}

	function parseListUntilBracket():Array<String> {
		var list:Array<String> = [];
		while (true) {
			final ident = expectIdentifier();
			if (list.contains(ident)) syntaxError('extra point $ident already defined');
			list.push(ident);
			if (match(APComma)) continue;
			expect(APBracketClosed);
			return list;
		}
	}

	/** `sounds { fire: "fx.shot"  hold thrust: "fx.engine" }`: an event's name to the full name of the
	 *  sound it plays, and `hold <animation>:` the sound held while that animation plays (started as it
	 *  starts, stopped as another starts or the sprite leaves the scene). */
	function parseSounds():Void {
		function soundName(what:String):String {
			return switch (peek()) {
				case APIdentifier(s, _, AITQuotedString) | APIdentifier(s, _, AITString):
					advance();
					s;
				default:
					syntaxError('sounds: $what: expected the sound\'s name in quotes ("block.sound")');
			};
		}
		while (true) {
			if (match(APCurlyClosed)) break;
			final key = expectIdentifier();
			if (key == "hold" && !peek().match(APColon)) {
				final anim = expectIdentifier();
				expect(APColon);
				final value = soundName('hold $anim');
				if (holds.exists(anim)) syntaxError('sounds: hold $anim is given twice');
				holds.set(anim, value);
				continue;
			}
			expect(APColon);
			final value = soundName(key);
			if (sounds.exists(key)) syntaxError('sounds: $key is given twice');
			sounds.set(key, value);
		}
	}

	function parseMetadata():Void {
		while (true) {
			if (match(APCurlyClosed)) break;
			final states = parseStates();
			final key = expectIdentifier();
			expect(APColon);
			final existing = metadataMap.get(key);
			final entry:MetadataEntry = {
				states: states,
				value: spanned('metadata.$key#' + (existing != null ? existing.length : 0), parseMetadataEntryValue)
			};
			if (existing != null) existing.push(entry);
			else metadataMap[key] = [entry];
		}
	}

	function parseMetadataEntryValue():MetadataValue {
		switch (peek()) {
			case APNumber(numStr):
				advance();
				// (#6) detect float vs int
				return numStr.contains(".") ? MVFloat(Std.parseFloat(numStr)) : MVInt(numStr.toInt());
			case APIdentifier(strVal, _, AITQuotedString):
				advance();
				return MVString(strVal);
			case APColor(c): // (#11)
				advance();
				return MVColor(c);
			case APBracketOpen: // a list of words: tags: [beast, wolf]
				advance();
				return MVList(parseWordList());
			default:
				return unexpectedError("Expected number, string, color or [list] value in metadata");
		}
	}

	/** `layers: shadow, body, hat`: each once, bottom first. **/
	function parseLayerNames():Array<String> {
		final names:Array<String> = [];
		while (true) {
			final layerName = expectIdentifier();
			if (names.contains(layerName)) syntaxError('layer $layerName is declared twice');
			names.push(layerName);
			if (!match(APComma)) return names;
		}
	}

	@:nullSafety(Off)
	function parseAnimation(statesDefinitions, animationStates, allowedExtraPointsList, path:String, ?headerName:String) {
		var extraPoints:Map<String, Array<ExtraPoints>> = [];
		var filters:Array<AnimFilterEntry> = []; // (#12)
		var flipX:Null<Bool> = null; // (#13)
		var flipY:Null<Bool> = null; // (#13)
		var ret = {
			loop: (null : Null<Int>),
			name: headerName, // (#2) name may come from header
			fps: (null : Null<Int>),
			extraPoints: extraPoints,
			playlist: ([] : Array<Playlist>),
			filters: filters,
			flipX: flipX,
			flipY: flipY,
			layers: ([] : Array<AnimLayer>),
			timeline: (null : Null<String>),
			center: (null : Null<Point>),
		};

		while (true) {
			switch (peek()) {
				case APCurlyClosed:
					advance();
					break;
				case APIdentifier(_, APName, AITString): // (#2) backward compat: name: inside body
					advance();
					expect(APColon);
					final bodyName = spanned('$path.name', expectIdentifier);
					if (ret.name != null && ret.name != bodyName)
						syntaxError('animation name "' + ret.name + '" (in header) conflicts with name: "$bodyName" (in body)');
					ret.name = bodyName;
					if (!animationNames.contains(ret.name)) animationNames.push(ret.name);
				case APIdentifier(_, APLoop, AITString):
					advance();
					expect(APColon);
					ret.loop = spanned('$path.loop', parseLoopValue);
				case APIdentifier(_, APFps, AITString):
					advance();
					expect(APColon);
					if (ret.fps != null) syntaxError("fps already set");
					final parsedFps = spanned('$path.fps', parseIntNumber);
					if (parsedFps <= 0) syntaxError("fps must be greater than 0");
					ret.fps = parsedFps;
				case APIdentifier(_, APExtrapoints, AITString):
					final blockToken = tpos;
					advance();
					expect(APCurlyOpen);
					if (extraPoints.count() > 0) syntaxError("extraPoints already defined");
					parseExtraPoints(statesDefinitions, animationStates, extraPoints, allowedExtraPointsList, '$path.extrapoints');
					if (extraPoints.count() == 0) syntaxError("extraPoints must not be empty");
					markSpan('$path.extrapoints', blockToken);
				case APIdentifier(_, APPlaylist, AITString):
					final blockToken = tpos;
					final playlistPath = '$path.playlist#' + ret.playlist.length;
					advance();
					final playlistStates = parseStates(); // (#1) @else/@default in playlist
					for (key => value in playlistStates)
						parserValidateConditionalState(statesDefinitions, key, value);
					checkForUnreachableState(animationStates, playlistStates);
					expect(APCurlyOpen);
					var playlist:Playlist = {anims: [], states: playlistStates};
					parseFrames(playlist.anims, playlistPath);
					ret.playlist.push(playlist);
					markSpan(playlistPath, blockToken);
				case APIdentifier(_, APTimeline, AITString):
					advance();
					expect(APColon);
					if (ret.timeline != null) syntaxError("timeline already set");
					final timelineName = spanned('$path.timeline', expectIdentifier);
					if (!layerNames.contains(timelineName))
						syntaxError('timeline $timelineName is not one of the layers (' + layerNames.join(", ") + ')');
					ret.timeline = timelineName;
				case APIdentifier(_, APLayer, AITString):
					final blockToken = tpos;
					advance();
					final layerName = expectIdentifier();
					if (layerNames.length == 0)
						syntaxError('layer $layerName: the file declares no layers (layers: shadow, body, …)');
					if (!layerNames.contains(layerName))
						syntaxError('layer $layerName is not one of the layers (' + layerNames.join(", ") + ')');
					final layerStates = parseStates();
					for (key => value in layerStates)
						parserValidateConditionalState(statesDefinitions, key, value);
					checkForUnreachableState(animationStates, layerStates);
					expect(APCurlyOpen);
					var written = 0;
					for (l in ret.layers)
						if (l.name == layerName) written++;
					final layerPath = '$path.layer.$layerName#$written';
					final layer:AnimLayer = {name: layerName, states: layerStates, anims: []};
					parseFrames(layer.anims, layerPath, layer);
					ret.layers.push(layer);
					markSpan(layerPath, blockToken);
				case APIdentifier(_, APFilters, AITString): // (#12) filter declarations
					final blockToken = tpos;
					advance();
					expect(APCurlyOpen);
					ret.filters = parseFilterBlock(statesDefinitions, animationStates);
					markSpan('$path.filters', blockToken);
				case APIdentifier(_, APFlipX, AITString): // (#13) horizontal flip
					advance();
					expect(APColon);
					if (ret.flipX != null) syntaxError("flipX already set");
					ret.flipX = spanned('$path.flipX', parseBoolValue);
				case APIdentifier(_, APFlipY, AITString): // (#13) vertical flip
					advance();
					expect(APColon);
					if (ret.flipY != null) syntaxError("flipY already set");
					ret.flipY = spanned('$path.flipY', parseBoolValue);
				case APIdentifier(_, APCenter, AITString): // the animation's own center, in place of the file's
					advance();
					expect(APColon);
					if (ret.center != null) syntaxError("center already set");
					ret.center = spanned('$path.center', parseCoordinates);
				default:
					unexpectedError();
			}
		}

		if (ret.name == null) syntaxError("animation name not set (use 'animation name { }' or 'name:' inside body)");
		if (!animationNames.contains(ret.name)) animationNames.push(ret.name);
		if (ret.layers.length > 0)
			resolveLayers(ret.name, ret);
		else if (ret.timeline != null)
			syntaxError('animation ' + ret.name + ': timeline: needs layer blocks');
		else if (layerNames.length > 0)
			syntaxError('animation ' + ret.name + ': the file has layers, so its frames are written in layer blocks, not a playlist');
		if (ret.playlist.length == 0) syntaxError("animation requires playlist (or, in a file with layers, layer blocks)");
		return ret;
	}

	/**
		A layered animation: its timeline (named, or the first of `layers:` it has a block of) becomes
		its playlist, so it plays and is checked as any playlist is; the other layers may only name
		frames, since the timeline alone says how long they last and what happens on them.
	**/
	function resolveLayers(animName:String, ret:{layers:Array<AnimLayer>, timeline:Null<String>, playlist:Array<Playlist>}):Void {
		if (ret.playlist.length > 0)
			syntaxError('animation $animName: a playlist or layer blocks, not both');
		var timeline = ret.timeline;
		if (timeline == null) {
			for (n in layerNames)
				if (timeline == null && Lambda.exists(ret.layers, l -> l.name == n)) timeline = n;
			ret.timeline = timeline;
		} else if (!Lambda.exists(ret.layers, l -> l.name == timeline))
			syntaxError('animation $animName: the timeline, $timeline, has no layer block');
		for (l in ret.layers) {
			if (l.name == timeline) {
				ret.playlist.push({anims: l.anims, states: l.states});
				continue;
			}
			for (entry in l.anims)
				switch entry {
					case SheetFrameAnim(_, d, _) | SheetFrameAnimWithIndex(_, _, _, d, _) | FileSingleFrame(_, d, _):
						if (d != null) syntaxError('animation $animName, layer ' + l.name + ': only the timeline ($timeline) sets durations');
					default:
						syntaxError('animation $animName, layer ' + l.name + ': only the timeline ($timeline) has events and filters');
				}
		}
	}

	// (#5) Parse compact animation shorthand: anim name(fps:N, loop:yes, flipX:yes, flipY:yes): "sheet"
	@:nullSafety(Off)
	function parseAnimShorthand(path:String):Void {
		final name = spanned('$path.name', expectIdentifier);
		var overrideFps:Null<Int> = null;
		var overrideLoop:Null<Int> = null;
		var overrideFlipX:Null<Bool> = null; // (#13)
		var overrideFlipY:Null<Bool> = null; // (#13)

		if (match(APOpen)) {
			var first = true;
			while (!match(APClosed)) {
				if (!first) expect(APComma);
				first = false;
				switch peek() {
					case APIdentifier(_, APFps, _):
						advance();
						expect(APColon);
						final fps = spanned('$path.fps', parseIntNumber);
						if (fps <= 0) syntaxError("fps must be greater than 0");
						overrideFps = fps;
					case APIdentifier(_, APLoop, _):
						advance();
						expect(APColon);
						overrideLoop = spanned('$path.loop', parseLoopValue);
					case APIdentifier(_, APFlipX, _): // (#13)
						advance();
						expect(APColon);
						overrideFlipX = spanned('$path.flipX', parseBoolValue);
					case APIdentifier(_, APFlipY, _): // (#13)
						advance();
						expect(APColon);
						overrideFlipY = spanned('$path.flipY', parseBoolValue);
					default:
						unexpectedError("expected fps, loop, flipX, or flipY modifier in anim shorthand");
				}
			}
		}

		expect(APColon);
		final sheetStr = spanned('$path.playlist#0.0.sheet', expectIdentifier);
		markSpan('$path.playlist#0.0', tpos - 1); // the shorthand's one line is its sheet
		final sheetPos = curPos();
		validateSheetName(sheetStr, sheetPos);
		if (layerNames.length > 0)
			syntaxError('anim $name: the file has layers, so its animations are written with layer blocks', sheetPos);

		final animFps = overrideFps ?? defaultFps;
		if (animFps == null) syntaxError('anim shorthand "$name" requires fps (set in modifiers or file-level default)');
		final animLoop:Null<Int> = overrideLoop ?? defaultLoop;

		final playlist:Playlist = {anims: [SheetFrameAnim(sheetStr, null)], states: []};
		final anim:AnimationState = {
			states: [],
			name: name,
			loop: animLoop,
			fps: animFps,
			extraPoint: [],
			playlist: [playlist],
			flipX: overrideFlipX ?? defaultFlipX,
			flipY: overrideFlipY ?? defaultFlipY,
			annotations: [],
		};
		if (!animationNames.contains(name)) animationNames.push(name);
		animations.push(anim);
	}

	function parseExtraPoints(statesDefinitions:Map<String, Array<String>>, animationStates:AnimConditionalSelector,
			extraPoints:Map<String, Array<ExtraPoints>>, allowedExtraPointsList:Array<String>, path:String):Void {
		while (true) {
			if (match(APCurlyClosed)) break;
			final states = parseStates(); // (#1) @else/@default in extrapoints
			final pointName = expectIdentifier();
			expect(APColon);
			final written = extraPoints.get(pointName);
			final c = spanned('$path.$pointName#' + (written != null ? written.length : 0), parseCoordinates);

			if (allowedExtraPointsList.contains(pointName) == false)
				syntaxError('extraPoint $pointName not declared in allowedExtraPoints');
			for (key => value in states)
				parserValidateConditionalState(statesDefinitions, key, value);
			checkForUnreachableState(animationStates, states);

			var p = {states: states, point: c};
			final existing = extraPoints.get(pointName);
			if (existing != null) existing.push(p);
			else extraPoints.set(pointName, [p]);
		}
	}

	function parseFrames(anims:Array<AnimPlaylistFrames>, path:String, ?layer:AnimLayer):Void {
		while (true) {
			final entryToken = tpos;
			final entryPath = '$path.' + anims.length;
			switch (peek()) {
				case APCurlyClosed:
					advance();
					return;
				case APIdentifier(_, APBlend, AITString) if (layer != null):
					advance();
					expect(APColon);
					if (layer.blend != null) syntaxError("blend already set");
					final blend = spanned('$path.blend', expectIdentifier);
					if (bh.multianim.MacroCompatTypes.MacroBlendModes.fromName(blend) == null)
						syntaxError('blend: expected one of ' + bh.multianim.MacroCompatTypes.MacroBlendModes.NAMES.join(", ") + ', got $blend');
					layer.blend = blend;
					continue;
				case APIdentifier(_, APFile, AITString):
					advance();
					expect(APColon);
					switch (peek()) {
						case APIdentifier(frameFilename, _, AITQuotedString):
							advance();
							markSpan('$entryPath.file', tpos - 1);
							final modifiers = parseFrameModifiers(entryPath, false);
							anims.push(FileSingleFrame(frameFilename, modifiers.duration, modifiers.offset));
						default:
							unexpectedError("expected filename");
					}
				case APIdentifier(_, APEvent, AITString):
					advance();
					final eventName = expectIdentifier();
					switch (peek()) {
						case APIdentifier(_, APRandom, AITString):
							advance();
							final p = spanned('$entryPath.at', parseCoordinates);
							expect(APComma);
							switch (peek()) {
								case APNumber(randomRadius):
									advance();
									final r = Std.parseFloat(randomRadius);
									if (peek() == APCurlyOpen) {
										// The event payload cannot carry both a random spec
										// and metadata — accepting this used to silently
										// drop the random spec.
										syntaxError('event "$eventName": a random spec cannot be combined with a metadata block — use either "event name random x,y,r" or "event name { meta }"');
									}
									anims.push(PlaylistRandomPointEvent(eventName, p, r));
								default:
									unexpectedError("expected radius");
							}
						case APNumber(_):
							final p = spanned('$entryPath.at', parseCoordinates);
							if (peek() == APCurlyOpen) {
								// The event payload cannot carry both a point and
								// metadata — accepting this used to silently drop the point.
								syntaxError('event "$eventName": a point spec cannot be combined with a metadata block — use either "event name x,y" or "event name { meta }"');
							}
							anims.push(PlaylistPointEvent(eventName, p));
						case APSemiColon: // explicit statement terminator
							advance();
							anims.push(PlaylistTrigger(eventName));
						case APCurlyOpen: // (#9) metadata on bare trigger event
							advance();
							final meta = parseEventMeta();
							anims.push(PlaylistEventData(eventName, meta));
						default:
							// Bare trigger: self-terminated by next keyword, } or EOF
							anims.push(PlaylistTrigger(eventName));
					}
				case APIdentifier(_, APSheet, AITString):
					advance();
					expect(APColon);
					final frameName = spanned('$entryPath.sheet', expectIdentifier);
					final sheetPos = curPos();
					validateSheetName(frameName, sheetPos); // (#4) validate ${state} and error on $$
					final modifiers = parseFrameModifiers(entryPath, true);
					if (modifiers.from == null && modifiers.to == null)
						anims.push(SheetFrameAnim(frameName, modifiers.duration, modifiers.offset));
					else
						anims.push(SheetFrameAnimWithIndex(frameName, modifiers.from, modifiers.to, modifiers.duration, modifiers.offset));
				case APIdentifier(_, APFilter, AITString): // (#12) per-frame filter
					advance();
					final filter = parseFilterEntry();
					anims.push(PlaylistFilter(filter));
				default:
					unexpectedError();
			}
			markSpan(entryPath, entryToken);
		}
	}

	/**
		What may follow a `sheet:` or a `file:` line, each at most once, in any order, commas
		between optional: `frames: a..b` (sheet lines only), `duration: 50ms`, `offset: x, y`.
		The line ends at anything else: the next line's keyword, or the playlist's `}`.
	**/
	function parseFrameModifiers(entryPath:String, allowFrames:Bool):{from:Null<Int>, to:Null<Int>, duration:Null<Int>, offset:Null<Point>} {
		var from:Null<Int> = null;
		var to:Null<Int> = null;
		var duration:Null<Int> = null;
		var offset:Null<Point> = null;
		var sawFrames = false;
		while (true) {
			match(APComma); // optional comma
			switch (peek()) {
				case APIdentifier(_, APFrames, AITString) if (allowFrames):
					advance();
					expect(APColon);
					if (sawFrames) syntaxError("frames already set");
					sawFrames = true;
					final range = spanned('$entryPath.frames', parseFrameRange);
					from = range.from;
					to = range.to;
				case APIdentifier(_, APDuration, AITString):
					advance();
					expect(APColon);
					if (duration != null) syntaxError("duration already set");
					duration = spanned('$entryPath.duration', parseDurationValue);
				case APIdentifier(_, APOffset, AITString):
					advance();
					expect(APColon);
					if (offset != null) syntaxError("offset already set");
					offset = spanned('$entryPath.offset', parseCoordinates);
				default:
					return {from: from, to: to, duration: duration, offset: offset};
			}
		}
	}

	/** `frames: a..b`, after its colon: the first and last frame, each 0 or more. **/
	function parseFrameRange():{from:Int, to:Int} {
		switch (peek()) {
			case APNumber(startIndex):
				advance();
				final startN = Std.parseInt(startIndex) ?? 0;
				expect(APDoubleDot);
				switch (peek()) {
					case APNumber(endIndex):
						advance();
						final endN = Std.parseInt(endIndex) ?? 0;
						if (startN < 0) syntaxError('frame index must be non-negative, was $startN');
						if (endN < 0) syntaxError('frame index must be non-negative, was $endN');
						return {from: startN, to: endN};
					default:
						return unexpectedError("expected end index");
				}
			default:
				return unexpectedError("expected start index");
		}
	}

	// (#9) Parse typed event metadata: key => val, key:type => val, ...
	function parseEventMeta():Map<String, MetadataValue> {
		var meta:Map<String, MetadataValue> = [];
		while (true) {
			if (match(APCurlyClosed)) break;
			final key = expectIdentifier();
			// Optional type annotation: key:type => val
			var typeHint:Null<String> = null;
			if (match(APColon)) {
				typeHint = expectIdentifier();
			}
			expect(APArrow);
			var val:MetadataValue;
			switch peek() {
				case APNumber(s):
					advance();
					if (typeHint == "float" || s.contains(".")) {
						val = MVFloat(Std.parseFloat(s));
					} else {
						val = MVInt(s.toInt());
					}
				case APIdentifier(s, _, AITQuotedString):
					advance();
					val = MVString(s);
				case APIdentifier("true" | "false", _, _):
					final b = expectIdentifier();
					val = MVInt(b == "true" ? 1 : 0);
				case APColor(c): // (#11)
					advance();
					val = MVColor(c);
				default:
					val = unexpectedError("expected metadata value");
			}
			meta.set(key, val);
			match(APComma);
		}
		return meta;
	}

	// (#12) Parse filter declarations block with typed filters and state conditionals
	function parseFilterBlock(statesDefinitions, animationStates):Array<AnimFilterEntry> {
		var filters:Array<AnimFilterEntry> = [];
		// (#P3) Track alternation chains. A new `@(cond)` starts a new group; `@else` / `@default`
		// continue the current group; unconditional entries are group 0 (always apply).
		var currentGroup = 0;
		var nextGroupId = 1;
		while (!match(APCurlyClosed)) {
			// Peek to classify the entry BEFORE parseStates consumes tokens.
			var isElseOrDefault = false;
			var isExplicitCondition = false;
			if (Type.enumEq(peek(), APAt)) {
				switch peekAt(1) {
					case APIdentifier(_, APElse, _) | APIdentifier(_, APDefault, _):
						isElseOrDefault = true;
					case APOpen:
						isExplicitCondition = true;
					default:
				}
			}
			final states = parseStates();
			for (key => value in states)
				parserValidateConditionalState(statesDefinitions, key, value);
			checkForUnreachableState(animationStates, states);
			final filter = parseFilterEntry();
			var group:Int;
			if (isElseOrDefault) {
				// Continue current chain. If there's no preceding @(cond), start a standalone group
				// so the entry still resolves as a single-member alternation (never stacks with
				// subsequent unconditionals).
				if (currentGroup == 0) {
					currentGroup = nextGroupId++;
				}
				group = currentGroup;
			} else if (isExplicitCondition) {
				// New chain.
				currentGroup = nextGroupId++;
				group = currentGroup;
			} else {
				// Unconditional — breaks any in-progress chain and always applies.
				currentGroup = 0;
				group = 0;
			}
			filters.push({states: states, filter: filter, group: group});
		}
		return filters;
	}

	// (#12) Parse a single filter entry: type: params
	function parseFilterEntry():AnimFilterType {
		final filterName = expectIdentifier();
		switch filterName {
			case "none":
				return AFNone;
			case "tint":
				expect(APColon);
				return AFTint(expectColor());
			case "brightness":
				expect(APColon);
				return AFBrightness(expectFloat());
			case "saturate":
				expect(APColon);
				return AFSaturate(expectFloat());
			case "grayscale":
				expect(APColon);
				return AFGrayscale(expectFloat());
			case "hue":
				expect(APColon);
				return AFHue(expectFloat());
			case "outline":
				expect(APColon);
				final size = expectFloat();
				expect(APComma);
				final color = expectColor();
				return AFOutline(size, color);
			case "pixelOutline":
				expect(APColon);
				return AFPixelOutline(expectColor());
			case "replaceColor":
				expect(APColon);
				final sourceColors = parseFilterColorList();
				expect(APArrow);
				final replacementColors = parseFilterColorList();
				if (sourceColors.length != replacementColors.length)
					syntaxError('replaceColor: source and replacement color lists must have same length (' + sourceColors.length + ' vs ' + replacementColors.length + ')');
				return AFReplaceColor(sourceColors, replacementColors);
			default:
				return syntaxError('unknown filter type: $filterName');
		}
	}

	function expectColor():Int {
		switch peek() {
			case APColor(c):
				advance();
				return c;
			default:
				return unexpectedError("expected color (#RRGGBB)");
		}
	}

	function expectFloat():Float {
		final negative = match(APMinus);
		switch peek() {
			case APNumber(n):
				advance();
				final v = Std.parseFloat(n);
				return negative ? -v : v;
			default:
				return unexpectedError("expected number");
		}
	}

	// (#12) Parse [#color, #color, ...] list
	function parseFilterColorList():Array<Int> {
		expect(APBracketOpen);
		var colors:Array<Int> = [];
		while (!match(APBracketClosed)) {
			if (colors.length > 0) expect(APComma);
			colors.push(expectColor());
		}
		if (colors.length == 0) syntaxError("color list must not be empty");
		return colors;
	}

	function parseDurationValue():Null<Int> {
		switch (peek()) {
			case APNumber(duration):
				advance();
				switch (peek()) {
					case APIdentifier("ms", _, AITString):
						advance();
						final d = Std.parseInt(duration) ?? 0;
						if (d <= 0) return syntaxError("duration must be greater than 0");
						return d;
					default:
						final d = Std.parseInt(duration) ?? 0;
						if (d <= 0) return syntaxError("duration must be greater than 0");
						return d;
				}
			case APIdentifier(durationStr, _, AITString):
				advance();
				if (durationStr.endsWith("ms")) {
					final d = Std.parseInt(durationStr.substring(0, durationStr.length - 2)) ?? 0;
					if (d <= 0) syntaxError("duration must be greater than 0");
					return d;
				} else
					return syntaxError('expected <int>ms got $durationStr');
			default:
				return null;
		}
	}

	// (#4) Validate sheet name: validate ${state} references
	function validateSheetName(name:String, pos:ParsePosition):Void {
		// Validate ${stateName} references against defined states
		var j = 0;
		while (j < name.length) {
			if (name.charAt(j) == '$' && j + 1 < name.length && name.charAt(j + 1) == '{') {
				final end = name.indexOf('}', j + 2);
				if (end == -1) syntaxError('Unclosed $${...} in sheet name "$name"', pos);
				final stateName = name.substring(j + 2, end);
				if (!definedStates.exists(stateName))
					syntaxError('Unknown state "$stateName" in sheet name "$name". Defined states: [' + ([for (k in definedStates.keys()) k].join(", ")) + ']', pos);
				j = end + 1;
			} else {
				j++;
			}
		}
	}

	// ===================== State Validation =====================

	static function validateState(definedStates:Map<String, Array<String>>, name:String, value:String) {
		final vals = definedStates.get(name);
		if (vals == null)
			throw 'state $name not defined';
		if (vals.contains(value) == false)
			throw 'state $name does not allow value:$value';
	}

	static function validateStateSelector(definedStates:Map<String, Array<String>>, selector:AnimationStateSelector) {
		if (definedStates.count() != selector.count())
			throw 'invalid selector $selector for defined states $definedStates';
		for (key => value in definedStates) {
			final sv = selector.get(key);
			if (sv == null)
				throw 'key not defined: $key';
			if (value.contains(sv) == false)
				throw 'unknown state value $value not defined for key: $key: $definedStates';
		}
		for (key => value in selector) {
			final vals = definedStates.get(key);
			if (vals == null)
				throw 'unknown state key: $key';
			if (vals.contains(value) == false)
				throw 'unknown state value $value not defined for key: $key: $definedStates';
		}
	}

	function parserValidateState(animStates:Map<String, Array<String>>, name:String, value:String) {
		try {
			validateState(animStates, name, value);
		} catch (e) {
			syntaxError(e.message);
		}
	}

	function parserValidateConditionalState(animStates:Map<String, Array<String>>, name:String, value:AnimConditionalValue) {
		switch value {
			case ACVSingle(v):
				parserValidateState(animStates, name, v);
			case ACVMulti(values):
				for (v in values) parserValidateState(animStates, name, v);
			case ACVNot(inner):
				parserValidateConditionalState(animStates, name, inner);
			case ACVCompare(_, _) | ACVRange(_, _): // (#8) comparison ops: just check state name exists
				if (!animStates.exists(name))
					syntaxError('state "$name" not defined');
		}
	}

	function checkForUnreachableState(parentState:AnimConditionalSelector, childState:AnimConditionalSelector) {
		// Empty child state (@else/@default) is always reachable - skip check
		if (childState.count() == 0) return true;
		for (key => childValue in childState) {
			if (!parentState.exists(key)) continue;
			final parentValue = parentState[key];
			switch [parentValue, childValue] {
				case [ACVSingle(pv), ACVSingle(cv)]:
					if (pv != cv)
						syntaxError('unreachable state $childState, limited by $parentState');
					else
						syntaxError('useless state limit $childState, limited by $parentState');
				case _:
			}
		}
		return true;
	}

	// ===================== Static Utility Methods =====================

	public static inline function matchConditionalValue(condValue:AnimConditionalValue, runtimeValue:String):Bool {
		return AnimConditionalMatcher.matchConditionalValue(condValue, runtimeValue);
	}

	public static inline function countStateMatch(match:AnimConditionalSelector, selector:AnimationStateSelector):Int {
		return AnimConditionalMatcher.countStateMatch(match, selector);
	}

	public static function findPlaylist(stateSelector:AnimationStateSelector, animation:AnimationState, definedStates:Map<String, Array<String>>) {
		validateStateSelector(definedStates, stateSelector);
		return findBestStateMatch(animation.playlist, stateSelector, 'playlist: ' + animation.name);
	}

	public static function findExtraPoint(extraPointName:String, stateSelector:AnimationStateSelector, animation:AnimationState,
			definedStates:Map<String, Array<String>>) {
		validateStateSelector(definedStates, stateSelector);
		final allExtraPoints = animation.extraPoint.get(extraPointName);
		if (allExtraPoints == null) return null;
		return findBestStateMatch(allExtraPoints, stateSelector, 'extraPoint: $extraPointName');
	}

	public static function findAnimation(name:String, stateSelector:AnimationStateSelector, definedStates, animations) {
		validateStateSelector(definedStates, stateSelector);
		return findAnimationInternal(name, stateSelector, animations);
	}

	public static function findAnimationInternal(name:String, stateSelector:AnimationStateSelector, animations:Array<AnimationState>) {
		return findBestStateMatch(animations.filter(a -> a.name == name), stateSelector, 'animation: $name');
	}

	/** Of `items`, the one whose states match the selector best; throws on a tie. **/
	public static function findBestStateMatch<T:{var states:AnimConditionalSelector;}>(items:Array<T>, stateSelector:AnimationStateSelector,
			ambiguityContext:String):Null<T> {
		var bestScore = -1;
		var best2Score = -1;
		var best:Null<T> = null;
		var best2:Null<T> = null;
		for (item in items) {
			final count = countStateMatch(item.states, stateSelector);
			if (count > bestScore) {
				best2Score = bestScore;
				best2 = best;
				best = item;
				bestScore = count;
			} else if (bestScore == count) {
				best2 = best;
				best = item;
				best2Score = bestScore;
			}
		}
		if (best != null && best2 != null && best2Score == bestScore)
			throw 'ambiguous $ambiguityContext: ' + best.states + ' vs ' + best2.states + ' selector: $stateSelector';
		return best;
	}

	/** The most combinations of states `createAllStates` makes: more is an error that says so. **/
	public static inline final MAX_STATE_COMBINATIONS = 65536;

	/** The states a condition of the animations names (on an animation, a playlist, an extra point,
	 *  a layer): the ones whose values decide what a selector picks. **/
	public static function conditionedStates(animations:Array<AnimationState>):Array<String> {
		final named:Array<String> = [];
		for (anim in animations) {
			noteStates(anim.states, named);
			for (pl in anim.playlist)
				noteStates(pl.states, named);
			for (_ => points in anim.extraPoint)
				for (point in points)
					noteStates(point.states, named);
			final layers = anim.layers;
			if (layers != null)
				for (layer in layers)
					noteStates(layer.states, named);
		}
		return named;
	}

	static function noteStates(selector:Null<AnimConditionalSelector>, into:Array<String>):Void {
		if (selector == null)
			return;
		for (key in selector.keys())
			if (!into.contains(key))
				into.push(key);
	}

	/**
		Every combination of the states' values, one selector each. With `only`, every combination
		of those states alone, each other state at its first value in all of them. More than
		`MAX_STATE_COMBINATIONS` is refused (a String thrown) before any is made.
	**/
	public static function createAllStates(statesDefinitions:Map<String, Array<String>>, ?only:Array<String>):Array<AnimationStateSelector> {
		var totalStates = 1;
		var stateValuesCount:Array<Int> = [];
		var stateKeys:Array<String> = [];
		var stateValues:Array<Array<String>> = [];
		var fixedKeys:Array<String> = [];
		var fixedValues:Array<String> = [];
		var retVal:Array<AnimationStateSelector> = [];
		for (key => value in statesDefinitions) {
			if (only != null && !only.contains(key) && value.length > 0) {
				fixedKeys.push(key);
				fixedValues.push(value[0]);
				continue;
			}
			// (checked before the product is made: in 32 bits it wraps, to 0 for 32 states of two values)
			if (value.length > 0 && totalStates > Std.int(MAX_STATE_COMBINATIONS / value.length))
				throw 'too many combinations of states to go through: more than $MAX_STATE_COMBINATIONS, of ' + stateKeys.concat([key]).join(", ")
					+ (only != null ? ' (the states its conditions name)' : '') + '. Name fewer states in conditions, or give them fewer values';
			totalStates *= value.length;
			stateValuesCount.push(value.length);
			stateKeys.push(key);
			stateValues.push(value);
		}
		for (i in 0...totalStates) {
			final x:AnimationStateSelector = [];
			var ci = i;
			for (ki in 0...stateKeys.length) {
				final vi = ci % stateValuesCount[ki];
				ci = Std.int(ci / stateValuesCount[ki]);
				x.set(stateKeys[ki], stateValues[ki][vi]);
			}
			for (fi in 0...fixedKeys.length)
				x.set(fixedKeys[fi], fixedValues[fi]);
			retVal.push(x);
		}
		return retVal;
	}
}

#if (!macro && !noheaps)
/** An .anim file (`AnimFileParser`) with what plays it: its frames from the loader's sheets, and state machines. **/
@:nullSafety
class AnimParser extends AnimFileParser implements AnimParserResult {
	// Cache holds immutable parse data only — filters are stored as their
	// DEFINITIONS and resolved per AnimationSM in load(); extraPoints are copied
	// per SM there too. Never hand a cached mutable instance to an SM.
	var cache:Map<String, Array<{name:String, states:Array<AnimationFrameState>, loopCount:Int, extraPoints:Map<String, h2d.col.IPoint>, filters:Null<Array<AnimFilterEntry>>, layers:Null<AnimationLayerFrames>, playlistFilters:Null<Array<AnimFilterType>>}>> = [];
	final resourceLoader:bh.base.ResourceLoader;

	/** `withSpans`: keep where each value is written, for a tool that changes one in place (`loaded().spans`). **/
	public static function parseFile(input:byte.ByteData, sourceName:String, resourceLoader, withSpans = false):AnimParserResult {
		return parseString(input.readString(0, input.length), sourceName, resourceLoader, withSpans);
	}

	/** `withSpans`: keep where each value is written, for a tool that changes one in place (`loaded().spans`). **/
	public static function parseString(content:String, sourceName:String, resourceLoader, withSpans = false):AnimParserResult {
		final p = new AnimParser(AnimFileParser.tokenize(content, sourceName), sourceName, resourceLoader, withSpans);
		p.parseChecked();
		return p;
	}

	function new(tokens:Array<AnimToken>, sourceName:String, resourceLoader, withSpans:Bool) {
		super(tokens, sourceName, withSpans);
		this.resourceLoader = resourceLoader;
	}

	public static inline function matchConditionalValue(condValue:AnimConditionalValue, runtimeValue:String):Bool {
		return AnimConditionalMatcher.matchConditionalValue(condValue, runtimeValue);
	}

	public static inline function countStateMatch(match:AnimConditionalSelector, selector:AnimationStateSelector):Int {
		return AnimConditionalMatcher.countStateMatch(match, selector);
	}

	// ===================== Runtime Methods =====================

	/** `footprint`: a layer's frames flip about the timeline's axis, this untrimmed size, whatever their own. **/
	function createStates(anims:Array<AnimPlaylistFrames>, anim:AnimationState, stateSelector:AnimationStateSelector,
			?footprint:{w:Float, h:Float}):Array<AnimationFrameState> {
		// Typed: left to inference, `??` gives `Point` in some builds and null safety refuses it
		final _center:Null<Point> = anim.center ?? center; // the animation's own, else the file's
		final _sheetName = sheetName;
		if (_sheetName == null) throw 'sheet not set';
		final _fps = anim.fps;
		if (_fps == null) throw 'fps not set for animation ' + anim.name;
		final _flipX = anim.flipX == true; // (#13)
		final _flipY = anim.flipY == true; // (#13)

		// (#4) Replace ${key} with state value
		function replaceState(inputStr:String, stateSelector:AnimationStateSelector):String {
			var result = inputStr;
			for (key => value in stateSelector) {
				final pattern = "${" + key + "}";
				result = result.replace(pattern, value);
			}
			return result;
		}

		// (#13) Clone tile before flipping to avoid mutating shared atlas tiles.
		// Heaps' tile.flipX/Y mirrors around the pivot. We additionally shift by
		// (orig - 2*center) so the sprite stays in the same untrimmed screen footprint
		// regardless of where the pivot sits within the untrimmed area.
		function maybeFlipClone(tile:h2d.Tile, origW:Float, origH:Float):h2d.Tile {
			if (!_flipX && !_flipY) return tile;
			if (footprint != null) {
				origW = footprint.w;
				origH = footprint.h;
			}
			var cloned = tile.clone();
			final cx:Float = _center != null ? _center.x : 0;
			final cy:Float = _center != null ? _center.y : 0;
			if (_flipX) {
				cloned.flipX();
				cloned.dx += origW - 2 * cx;
			}
			if (_flipY) {
				cloned.flipY();
				cloned.dy += origH - 2 * cy;
			}
			return cloned;
		}

		function tileToFrame(tile:h2d.Tile, duration:Float, offset:Null<Point>):AnimationFrameState {
			if (_center != null) {
				tile.dx = -_center.x;
				tile.dy = -_center.y;
			}
			if (offset != null) {
				// A nudge, before any flip, so it mirrors with the art
				tile = tile.clone();
				tile.dx += offset.x;
				tile.dy += offset.y;
			}
			// Raw single-frame tiles have no trim — orig dimensions == tile dimensions
			final outTile = maybeFlipClone(tile, tile.width, tile.height);
			return Frame(new AnimationFrame(outTile, duration, 0, 0, outTile.iwidth, outTile.iheight));
		}

		function AFtoFrame(f:AnimationFrame, duration:Float, offset:Null<Point>):AnimationFrameState {
			// A trimmed frame keeps its place in its untrimmed frame, about the center or, with none,
			// its top-left corner
			f = _center != null ? f.placedAbout(_center.x, _center.y) : f.placedAbout(0, 0);
			if (offset != null) {
				// A nudge, before any flip, so it mirrors with the art; a clone, as above
				final tile = f.tile.clone();
				tile.dx += offset.x;
				tile.dy += offset.y;
				f = f.cloneWithNewTile(tile);
			}
			if (_flipX || _flipY) {
				// f.width / f.height = untrimmed (orig) dimensions from atlas
				return Frame(f.cloneWithNewTile(maybeFlipClone(f.tile, f.width, f.height)).cloneWithDuration(duration));
			}
			return Frame(f.cloneWithDuration(duration));
		}

		var retVal = [];
		final duration = 1.0 / _fps;
		for (frames in anims) {
			switch frames {
				case SheetFrameAnim(name, overrideDuration, offset):
					final expandedName = replaceState(name, stateSelector);
					final sheet = resourceLoader.loadSheet2(_sheetName);
					if (sheet == null) throw 'sheet $_sheetName not found';
					var tiles = sheet.getAnim(expandedName);
					if (tiles == null) throw 'tiles $name->$expandedName not found';
					final _od = overrideDuration;
					var d = _od == null ? duration : _od / 1000.0;
					retVal = retVal.concat(Lambda.map(tiles, t -> AFtoFrame(t, d, offset)));
				case SheetFrameAnimWithIndex(name, from, to, overrideDuration, offset):
					final sheet = resourceLoader.loadSheet2(_sheetName);
					if (sheet == null) throw 'sheet $_sheetName not found';
					final expandedName = replaceState(name, stateSelector);
					final animTiles = sheet.getAnim(expandedName);
					if (animTiles == null) throw 'tiles $name->$expandedName not found';
					final _od = overrideDuration;
					var d = _od == null ? duration : _od / 1000.0;
					for (i in 0...animTiles.length) {
						if ((from == null || i >= from) && (to == null || i <= to)) {
							retVal.push(AFtoFrame(animTiles[i], d, offset));
						}
					}
				case FileSingleFrame(filename, overrideDuration, offset):
					final _od = overrideDuration;
					var d = _od == null ? duration : _od / 1000.0;
					retVal.push(tileToFrame(resourceLoader.loadTile(filename), d, offset));
				case PlaylistTrigger(name):
					retVal.push(Event(Trigger(name)));
				case PlaylistPointEvent(name, p):
					retVal.push(Event(PointEvent(name, new h2d.col.IPoint(p.x, p.y))));
				case PlaylistRandomPointEvent(name, p, radius):
					retVal.push(Event(RandomPointEvent(name, new h2d.col.IPoint(p.x, p.y), radius)));
				case PlaylistEventData(name, meta): // (#9) convert MetadataValue map to String map for AnimationSM
					var strMeta:Map<String, String> = [];
					for (k => v in meta) {
						strMeta.set(k, switch v {
							case MVInt(i): Std.string(i);
							case MVFloat(f): Std.string(f);
							case MVString(s): s;
							case MVColor(c): '#' + StringTools.hex(c, 6);
							case MVList(vs): vs.join(","); // never parsed in an event's data; for completeness
						});
					}
					retVal.push(Event(TriggerData(name, strMeta)));
				case PlaylistFilter(filterType): // (#12) per-frame filter change
					final builtFilter = buildAnimFilter(filterType);
					final tint:Null<Int> = switch filterType {
						case AFTint(c): c;
						default: null;
					};
					retVal.push(SetFilter(builtFilter, tint));
			}
		}
		// (#13) When flipping in place, all frames must share the same untrimmed
		// footprint — extrapoints are per-animation (not per-frame) and mirror
		// around a single origW/origH, so mixed sizes would desync the points
		// from the visuals as the animation plays. A layer's frames flip about the timeline's
		// footprint instead, whatever their own sizes.
		if ((_flipX || _flipY) && footprint == null) {
			var firstW:Int = -1;
			var firstH:Int = -1;
			for (s in retVal) {
				switch s {
					case Frame(f):
						if (firstW < 0) {
							firstW = f.width;
							firstH = f.height;
						} else if (f.width != firstW || f.height != firstH) {
							throw 'anim ' + anim.name + ': flipX/flipY requires all frames to share untrimmed size '
								+ '(got ' + f.width + 'x' + f.height + ', expected ' + firstW + 'x$firstH)';
						}
					default:
				}
			}
			if (firstW < 0) {
				throw 'anim ' + anim.name + ': flipX/flipY enabled but no Frame states found';
			}
		}
		return retVal;
	}

	/** A selector's key in the cache: each state's value by its index, the states in the order
	 *  written. Of a selector that is the file's (`validateStateSelector`). **/
	function selectorKey(selector:AnimationStateSelector):String {
		final key = new StringBuf();
		for (name in definedStatesIndexes) {
			final vals = definedStates.get(name);
			final value = selector.get(name);
			key.add(vals != null && value != null ? vals.indexOf(value) : -1);
			key.addChar(",".code);
		}
		return key.toString();
	}

	/**
		An animation's states for one machine. The frames are the cache's; what a handler is handed,
		or the machine puts on its clip, is this machine's own: an event's point and data, and a
		playlist filter (made from its definition, in the order the playlist writes them). An
		animation with none of these (`playlistFilters` null) gives every machine the cached states.
	**/
	static function ownStates(states:Array<AnimationFrameState>, playlistFilters:Null<Array<AnimFilterType>>):Array<AnimationFrameState> {
		if (playlistFilters == null)
			return states;
		final own:Array<AnimationFrameState> = [];
		var filterIndex = 0;
		for (s in states)
			own.push(switch s {
				case Event(PointEvent(name, p)): Event(PointEvent(name, new h2d.col.IPoint(p.x, p.y)));
				case Event(TriggerData(name, meta)): Event(TriggerData(name, meta.copy()));
				case SetFilter(_, tint): SetFilter(buildAnimFilter(playlistFilters[filterIndex++]), tint);
				default: s;
			});
		return own;
	}

	/** The playlist's filters in the order written when a machine needs its states for itself
	 *  (`ownStates`), else null. **/
	static function playlistFiltersOf(anims:Array<AnimPlaylistFrames>, states:Array<AnimationFrameState>):Null<Array<AnimFilterType>> {
		var needed = false;
		for (s in states)
			switch s {
				case Event(PointEvent(_, _)) | Event(TriggerData(_, _)): needed = true;
				case SetFilter(filter, _) if (filter != null): needed = true;
				default:
			}
		if (!needed)
			return null;
		final types:Array<AnimFilterType> = [];
		for (a in anims)
			switch a {
				case PlaylistFilter(type): types.push(type);
				default:
			}
		return types;
	}

	// (#12) Build a Heaps filter from an AnimFilterType. Returns null for tint (handled separately) and none.
	public static function buildAnimFilter(filter:AnimFilterType):Null<h2d.filter.Filter> {
		return switch filter {
			case AFTint(_): null;
			case AFNone: null;
			case AFBrightness(v):
				var m = new h3d.Matrix();
				m.identity();
				// Documented as a multiplier (0 = black, 1 = normal). Heaps'
				// colorLightness is an additive offset — scale the diagonal instead.
				m._11 = v;
				m._22 = v;
				m._33 = v;
				new h2d.filter.ColorMatrix(m);
			case AFSaturate(v):
				var m = new h3d.Matrix();
				m.identity();
				// Documented scale: 0 = grayscale, 1 = normal. Heaps'
				// colorSaturate adds 1 internally, so shift by -1.
				m.colorSaturate(v - 1.0);
				new h2d.filter.ColorMatrix(m);
			case AFGrayscale(v):
				var m = new h3d.Matrix();
				m.identity();
				m.colorSaturate(-v);
				new h2d.filter.ColorMatrix(m);
			case AFHue(v):
				var m = new h3d.Matrix();
				m.identity();
				// Documented in degrees; colorHue expects radians.
				m.colorHue(hxd.Math.degToRad(v));
				new h2d.filter.ColorMatrix(m);
			case AFOutline(size, color):
				new h2d.filter.Outline(size, color);
			case AFPixelOutline(color):
				new PixelOutline(Knockout(color, 1.0), false);
			case AFReplaceColor(src, dst):
				ReplacePaletteShader.createAsColorsFilter(src, dst);
		};
	}

	// (#12) Resolve animation-level filters against state selector.
	// Returns matching filters and optional tint color.
	// (#P3) Entries tagged with a non-zero `group` form exclusive alternation chains —
	// only the best-scoring entry per group fires. Untagged / group-0 entries are
	// unconditional and always apply. Preserves original entry order in the output.
	static function resolveAnimFilters(filters:Null<Array<AnimFilterEntry>>,
			stateSelector:AnimationStateSelector):{filter:Null<h2d.filter.Filter>, tintColor:Null<Int>} {
		if (filters == null || filters.length == 0) return {filter: null, tintColor: null};

		// First pass: pick the winning entry index per alternation group.
		var groupWinner:Map<Int, Int> = new Map();
		var groupBestScore:Map<Int, Int> = new Map();
		for (i in 0...filters.length) {
			final entry = filters[i];
			final g = entry.group != null ? entry.group : 0;
			if (g == 0) continue;
			final score = countStateMatch(entry.states, stateSelector);
			if (score < 0) continue;
			final prev = groupBestScore.get(g);
			if (prev == null || score > prev) {
				groupBestScore.set(g, score);
				groupWinner.set(g, i);
			}
		}

		var tintColor:Null<Int> = null;
		var heapsFilters:Array<h2d.filter.Filter> = [];
		for (i in 0...filters.length) {
			final entry = filters[i];
			final g = entry.group != null ? entry.group : 0;
			var shouldApply = false;
			if (g == 0) {
				// Unconditional — apply only if the (possibly empty) selector matches.
				shouldApply = countStateMatch(entry.states, stateSelector) >= 0;
			} else {
				shouldApply = groupWinner.get(g) == i;
			}
			if (!shouldApply) continue;
			switch entry.filter {
				case AFTint(color):
					tintColor = color;
				case AFNone: // skip
				default:
					final f = buildAnimFilter(entry.filter);
					if (f != null) heapsFilters.push(f);
			}
		}
		var filter:Null<h2d.filter.Filter> = null;
		if (heapsFilters.length == 1)
			filter = heapsFilters[0];
		else if (heapsFilters.length > 1) {
			var group = new h2d.filter.Group();
			for (f in heapsFilters) group.add(f);
			filter = group;
		}
		return {filter: filter, tintColor: tintColor};
	}

	public function load(stateSelector:AnimationStateSelector, animSM:AnimationSM) {
		// Before the cache is asked: a selector that is not the file's (a value a state has not, a
		// state left out) has no key of its own
		AnimFileParser.validateStateSelector(definedStates, stateSelector);
		var hex = selectorKey(stateSelector);
		if (!cache.exists(hex)) {
			var cacheArray = [];
			for (name in animationNames) {
				final anim = AnimFileParser.findAnimation(name, stateSelector, definedStates, animations);
				if (anim == null) continue; // defined for other states only: not in this machine
				final playlist = AnimFileParser.findPlaylist(stateSelector, anim, definedStates);
				if (playlist == null) throw 'null playlist for anim $name';
				var states = createStates(playlist.anims, anim, stateSelector);
				final extraPoints = new Map<String, h2d.col.IPoint>();
				final _flipX = anim.flipX == true; // (#13)
				final _flipY = anim.flipY == true; // (#13)
				// (#13) For Option B "flip in place", mirror extrapoints around the untrimmed
				// screen center, not the pivot. createStates() validates that all frames share
				// untrimmed size when flipping, so any Frame's dimensions are authoritative.
				var origW:Float = 0;
				var origH:Float = 0;
				if (_flipX || _flipY) {
					var found = false;
					for (s in states) {
						if (found) continue;
						switch s {
							case Frame(f):
								origW = f.width;
								origH = f.height;
								found = true;
							default:
						}
					}
					if (!found) throw 'anim $name: flipX/flipY enabled but no Frame states found';
				}
				final animCenter:Null<Point> = anim.center ?? center; // the animation's own, else the file's
				final cx:Float = animCenter != null ? animCenter.x : 0;
				final cy:Float = animCenter != null ? animCenter.y : 0;
				// (#13) Mirror around untrimmed screen center, matching Option B tile flip
				inline function mirrored(p:h2d.col.IPoint):h2d.col.IPoint {
					if (!_flipX && !_flipY)
						return p;
					final m = p.clone();
					if (_flipX) m.x = Math.round(origW - 2 * cx - p.x);
					if (_flipY) m.y = Math.round(origH - 2 * cy - p.y);
					return m;
				}
				for (pointName in allowedExtraPoints) {
					var pt = AnimFileParser.findExtraPoint(pointName, stateSelector, anim, definedStates);
					if (pt != null)
						extraPoints.set(pointName, mirrored(pt.toPoint()));
				}
				// An event's point is a point of the art, as an extra point is: it flips with it
				if (_flipX || _flipY)
					states = [
						for (s in states)
							switch s {
								case Event(PointEvent(eventName, p)): Event(PointEvent(eventName, mirrored(p)));
								case Event(RandomPointEvent(eventName, p, radius)): Event(RandomPointEvent(eventName, mirrored(p), radius));
								default: s;
							}
					];
				final loopCount:Int = anim.loop ?? 0;
				cacheArray.push({name: name, states: states, loopCount: loopCount, extraPoints: extraPoints, filters: anim.filters,
					layers: layerFramesOf(anim, states, stateSelector), playlistFilters: playlistFiltersOf(playlist.anims, states)});
			}
			cache.set(hex, cacheArray);
		}

		final cacheEntries = cache.get(hex);
		if (cacheEntries == null) throw 'cache miss for hex $hex';
		for (e in cacheEntries) {
			// Filters and extra points are mutable runtime state — build/copy them
			// per AnimationSM. Handing out the cached instances let one SM's
			// mutations (moved points, tweaked filter params) corrupt every SM
			// sharing this cache entry. So are an event's point and data and a
			// playlist's filters (ownStates); the frames are shared.
			final pts = new Map<String, h2d.col.IPoint>();
			for (k => p in e.extraPoints)
				pts.set(k, new h2d.col.IPoint(p.x, p.y));
			final resolved = resolveAnimFilters(e.filters, stateSelector);
			animSM.addAnimationState(e.name, ownStates(e.states, e.playlistFilters), e.loopCount, pts, resolved.filter, resolved.tintColor, e.layers);
		}
	}

	/**
		A layered animation's other layers for these states: one frame per frame of the timeline,
		for every layer of the file (null where the layer draws nothing, and for the timeline's own).
	**/
	function layerFramesOf(anim:AnimationState, timelineStates:Array<AnimationFrameState>, stateSelector:AnimationStateSelector):Null<AnimationLayerFrames> {
		final animLayers = anim.layers;
		if (animLayers == null || layerNames.length == 0)
			return null;
		var timelineFrames = 0;
		// Every layer flips about the timeline's axis: its untrimmed size
		var footprint:Null<{w:Float, h:Float}> = null;
		for (s in timelineStates)
			switch s {
				case Frame(f):
					if (footprint == null) footprint = {w: f.width, h: f.height};
					timelineFrames++;
				default:
			}
		final frames:Array<Null<Array<AnimationFrame>>> = [];
		final blends:Array<Null<h2d.BlendMode>> = [];
		var timelineIndex = -1;
		for (li in 0...layerNames.length) {
			final layerName = layerNames[li];
			final blocks = animLayers.filter(l -> l.name == layerName);
			final block = blocks.length == 0 ? null : AnimFileParser.findBestStateMatch(blocks, stateSelector, 'layer $layerName of ' + anim.name);
			final blendName = block != null ? block.blend : null;
			blends.push(blendName != null ? blendModeOf(blendName) : null);
			if (layerName == anim.timeline) {
				timelineIndex = li;
				frames.push(null);
				continue;
			}
			if (block == null) {
				frames.push(null);
				continue;
			}
			final layerFrames:Array<AnimationFrame> = [];
			for (s in createStates(block.anims, anim, stateSelector, footprint))
				switch s {
					case Frame(f): layerFrames.push(f);
					default:
				}
			if (layerFrames.length != timelineFrames)
				throw 'anim ' + anim.name + ': layer $layerName has ' + layerFrames.length + ' frames and the timeline, ' + anim.timeline + ', has $timelineFrames, for $stateSelector';
			frames.push(layerFrames);
		}
		return {frames: frames, blends: blends, timeline: timelineIndex};
	}

	/** A layer's `blend:`, which the parse checked; a name it does not know is an error, never quietly alpha. **/
	static function blendModeOf(name:String):h2d.BlendMode {
		final mode = bh.multianim.MacroCompatTypes.MacroBlendModes.fromName(name);
		if (mode == null)
			throw 'blend: expected one of ' + bh.multianim.MacroCompatTypes.MacroBlendModes.NAMES.join(", ") + ', got $name';
		return bh.multianim.MacroCompatTypes.MacroCompatConvert.toH2dBlendMode(mode);
	}

	public function createAnimSM(stateSelector:AnimationStateSelector):AnimationSM {
		var animSM = new AnimationSM(stateSelector);
		animSM.source = this;
		// The file's sounds play through the loader's audio (the screen manager's), with no game code.
		if (soundsDefined) {
			animSM.sounds = sounds;
			animSM.holds = holds;
			if (resourceLoader != null)
				animSM.audio = resourceLoader.getAudio();
		}
		if (layerNames.length > 0)
			animSM.setupLayers(layerNames);
		load(stateSelector, animSM);
		return animSM;
	}
}
#end

/**
 * Lightweight .anim validator for LSP/noheaps mode.
 * Tokenizes via AnimLexerHC, validates structure (matching braces,
 * known top-level keywords), and extracts symbols.
 * Does NOT build runtime objects — just checks syntax.
 */
class AnimParserLsp {
	var tokens:Array<AnimToken>;
	var tpos:Int;
	var sourceName:String;

	public var animationNames(default, null):Array<String> = [];
	public var stateDeclarations(default, null):Array<{name:String, values:Array<String>}> = [];
	public var hasMetadata(default, null):Bool = false;
	public var constants(default, null):Array<String> = [];

	public function new(src:String, sourceName:String) {
		this.sourceName = sourceName;
		final lexer = new AnimLexerHC(src, sourceName);
		tokens = [];
		while (true) {
			final t = lexer.nextToken();
			tokens.push(t);
			if (t.type == APEof) break;
		}
		tpos = 0;
	}

	inline function peek():APToken {
		return tokens[tpos].type;
	}

	function advance():Void {
		if (tpos < tokens.length - 1) tpos++;
	}

	function currentPos():ParsePosition {
		return new ParsePosition(sourceName, tokens[tpos].line, tokens[tpos].col);
	}

	function match(expected:APToken):Bool {
		if (peek() == expected) {
			advance();
			return true;
		}
		return false;
	}

	function skipBlock():Void {
		var depth = 1;
		while (depth > 0 && peek() != APEof) {
			switch (peek()) {
				case APCurlyOpen: depth++;
				case APCurlyClosed: depth--;
				default:
			}
			if (depth > 0) advance();
		}
		if (peek() == APCurlyClosed) advance();
	}

	function skipToNextTopLevel():Void {
		while (peek() != APEof) {
			switch (peek()) {
				case APIdentifier(_, kw, _) if (kw != null): return;
				case APAt: return;
				default: advance();
			}
		}
	}

	/**
	 * Validate the .anim file structure. Throws InvalidSyntax or AnimUnexpected on errors.
	 */
	public function validate():Void {
		while (peek() != APEof) {
			switch (peek()) {
				case APIdentifier(_, keyword, _):
					switch (keyword) {
						case APAnimation:
							advance();
							switch (peek()) {
								case APIdentifier(name, _, _):
									animationNames.push(name);
									advance();
								default:
									throw new InvalidSyntax("expected animation name", currentPos());
							}
							if (!match(APCurlyOpen)) throw new InvalidSyntax("expected '{' after animation name", currentPos());
							skipBlock();
						case APAnim:
							advance();
							switch (peek()) {
								case APIdentifier(name, _, _):
									animationNames.push(name);
									advance();
								default:
									throw new InvalidSyntax("expected anim name", currentPos());
							}
							skipToNextTopLevel();
						case APMetadata:
							advance();
							hasMetadata = true;
							if (!match(APCurlyOpen)) throw new InvalidSyntax("expected '{' after metadata", currentPos());
							skipBlock();
						case APSounds:
							advance();
							if (!match(APCurlyOpen)) throw new InvalidSyntax("expected '{' after sounds", currentPos());
							skipBlock();
						case APStates:
							advance();
							if (!match(APColon)) throw new InvalidSyntax("expected ':' after states", currentPos());
							switch (peek()) {
								case APIdentifier(name, _, _):
									advance();
									final values:Array<String> = [];
									if (match(APOpen)) {
										while (peek() != APClosed && peek() != APEof) {
											switch (peek()) {
												case APIdentifier(v, _, _):
													values.push(v);
													advance();
												case APComma:
													advance();
												default:
													advance();
											}
										}
										match(APClosed);
									}
									stateDeclarations.push({name: name, values: values});
								default:
							}
						case APSheet | APCenter | APFps | APLoop | APAllowedExtraPoints | APFlipX | APFlipY | APLayers:
							advance();
							if (!match(APColon)) throw new InvalidSyntax("expected ':'", currentPos());
							skipToNextTopLevel();
						default:
							advance();
					}
				case APAt:
					advance();
					switch (peek()) {
						case APIdentifier(_, APFinal, _):
							advance();
							switch (peek()) {
								case APIdentifier(name, _, _):
									constants.push(name);
									advance();
								default:
							}
							skipToNextTopLevel();
						default:
							advance();
					}
				default:
					advance();
			}
		}
	}
}
