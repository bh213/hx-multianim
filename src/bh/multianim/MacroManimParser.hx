package bh.multianim;

import bh.multianim.MultiAnimParser;
import bh.multianim.MultiAnimParser.CustomFilterArg;
import bh.multianim.MultiAnimParser.CustomFilterArgType;
import bh.multianim.MultiAnimParser.CustomFilterRef;
import bh.multianim.MultiAnimParser.InvalidSyntax;
import bh.base.ParsePosition;
import bh.multianim.CoordinateSystems;
import bh.multianim.MacroCompatTypes.MacroBlendMode;
import bh.multianim.MacroCompatTypes.MacroBlendModes;
import bh.multianim.MacroCompatTypes.MacroFlowLayout;
import bh.multianim.MacroCompatTypes.MacroFlowOverflow;
import bh.multianim.MacroCompatTypes.MacroFlowAlign;
import bh.multianim.layouts.LayoutTypes;
import bh.multianim.data.DataSchema;
import bh.base.Hex;

using StringTools;
using bh.multianim.ParseUtils;

// ===================== Token types for the hand-coded lexer =====================

@:nullSafety
private enum MacroTokenType {
	TEof;
	TOpen;          // (
	TClosed;        // )
	TBracketOpen;   // [
	TBracketClosed; // ]
	TCurlyOpen;     // {
	TCurlyClosed;   // }
	TComma;
	TAt;
	TExclamation;
	TQuestion;
	TColon;
	TDot;           // .
	TDoubleDot;     // ..
	TSemiColon;
	TArrow;         // =>
	TStar;
	TPercent;
	TPlus;
	TSlash;
	TMinus;
	TEquals;
	TLessThan;
	TGreaterThan;
	TLessEquals;
	TGreaterEquals;
	TNotEquals;     // !=
	TDoubleEquals;  // ==
	TPipe;          // |
	TInteger(s:String);
	TFloat(s:String);
	THexInteger(s:String);
	TIdentifier(s:String);
	TName(s:String);       // #name
	TReference(s:String);  // $ref
	TQuotedString(s:String);
}

@:nullSafety
private class Token {
	public var type:MacroTokenType;
	public var line:Int;
	public var col:Int;
	/** A `TReference` the lexer made of a bare name inside `${…}` (`${test}` for `${$test}`): it
	 *  stands for a name where one is wanted (`$ctx.font("x").lineHeight`), unlike a `$x` as written. */
	public var bareName:Bool = false;
	public function new(type:MacroTokenType, line:Int, col:Int) {
		this.type = type;
		this.line = line;
		this.col = col;
	}
	public function toString():String {
		return Std.string(type);
	}
}

/** A `///` comment as the lexer found it: its text (the `///` and one space or tab after it taken
 *  off, trailing whitespace too), its line, the index of the token after it, and whether a token
 *  ended on its line before it (a trailing doc: `walk /// 4 frames`). */
@:nullSafety
private typedef DocComment = {
	var text:String;
	var line:Int;
	var tokenIndex:Int;
	var trailing:Bool;
}

// Expression type discriminator for shared expression-parsing helpers
@:nullSafety
private enum ExprType {
	EInt;
	EFloat;
	EString;
	EAny;
}

// ===================== Lexer =====================

private class MacroLexer {
	var src:String;
	var pos:Int;
	var len:Int;
	var line:Int;
	var col:Int;
	var lineStart:Int;
	var sourceName:String;
	var pendingTokens:Array<Token> = [];
	/** Every `///` comment in the source, in order: the parser attaches each to the root block,
	 *  parameter or enum choice it documents, and drops the rest. */
	public final docComments:Array<DocComment> = [];
	var tokenCount = 0; // tokens returned so far: the index of the next one
	var lastTokenEndLine = 0; // the line the last token returned ends on (0 before the first)

	public function new(src:String, sourceName:String) {
		this.src = src;
		this.pos = 0;
		this.len = src.length;
		this.line = 1;
		this.col = 1;
		this.lineStart = 0;
		this.sourceName = sourceName;
	}

	public function nextToken():Token {
		final t = scanToken();
		tokenCount++;
		lastTokenEndLine = line;
		afterDot = t.type.match(TDot);
		return t;
	}

	/** The last token returned was a `.`: the name after it (a property, `$ctx.width`, `.y`) stops
	 *  at a `-`, so `$ctx.width-10` is a subtraction. Elsewhere a name keeps its dashes (asset names
	 *  like `peaberry-white-outline`). */
	var afterDot = false;

	/** A `///` comment's text: the space or tab after `///` and trailing whitespace (a CRLF
	 *  file's `\r`) taken off. */
	static function docText(raw:String):String {
		var s = raw.rtrim();
		if (s.startsWith(" ") || s.startsWith("\t")) s = s.substr(1);
		return s;
	}

	function scanToken():Token {
		if (pendingTokens.length > 0) return pendingTokens.shift();
		while (pos < len) {
			final startLine = line;
			final startCol = pos - lineStart + 1;
			final c = src.charCodeAt(pos);

			// Whitespace
			if (c == ' '.code || c == '\t'.code || c == '\r'.code) {
				pos++;
				continue;
			}
			// Newline
			if (c == '\n'.code) {
				pos++;
				line++;
				lineStart = pos;
				continue;
			}

			// Comments
			if (c == '/'.code && pos + 1 < len) {
				final c2 = src.charCodeAt(pos + 1);
				if (c2 == '/'.code) {
					// Line comment. Exactly three slashes make a doc comment, kept for the
					// parser (`////…` is a plain comment, as a ruled line of slashes is).
					final isDoc = pos + 2 < len && src.charCodeAt(pos + 2) == '/'.code
						&& !(pos + 3 < len && src.charCodeAt(pos + 3) == '/'.code);
					final commentStart = pos;
					pos += 2;
					while (pos < len && src.charCodeAt(pos) != '\n'.code)
						pos++;
					if (isDoc)
						docComments.push({
							text: docText(src.substring(commentStart + 3, pos)),
							line: startLine,
							tokenIndex: tokenCount,
							trailing: lastTokenEndLine == startLine
						});
					continue;
				}
				if (c2 == '*'.code) {
					// Block comment
					pos += 2;
					var blockClosed = false;
					while (pos + 1 < len) {
						if (src.charCodeAt(pos) == '*'.code && src.charCodeAt(pos + 1) == '/'.code) {
							pos += 2;
							blockClosed = true;
							break;
						}
						if (src.charCodeAt(pos) == '\n'.code) {
							line++;
							lineStart = pos + 1;
						}
						pos++;
					}
					if (!blockClosed)
						throw '$sourceName:$startLine:$startCol: Unterminated block comment, missing closing */';
					continue;
				}
			}

			// Two-character operators (must check before single-char)
			if (pos + 1 < len) {
				final c2 = src.charCodeAt(pos + 1);
				if (c == '='.code && c2 == '>'.code) { pos += 2; return new Token(TArrow, startLine, startCol); }
				if (c == '='.code && c2 == '='.code) { pos += 2; return new Token(TDoubleEquals, startLine, startCol); }
				if (c == '!'.code && c2 == '='.code) { pos += 2; return new Token(TNotEquals, startLine, startCol); }
				if (c == '<'.code && c2 == '='.code) { pos += 2; return new Token(TLessEquals, startLine, startCol); }
				if (c == '>'.code && c2 == '='.code) { pos += 2; return new Token(TGreaterEquals, startLine, startCol); }
				if (c == '.'.code && c2 == '.'.code) { pos += 2; return new Token(TDoubleDot, startLine, startCol); }
			}

			// Single-character tokens
			switch (c) {
				case '('.code: pos++; return new Token(TOpen, startLine, startCol);
				case ')'.code: pos++; return new Token(TClosed, startLine, startCol);
				case '['.code: pos++; return new Token(TBracketOpen, startLine, startCol);
				case ']'.code: pos++; return new Token(TBracketClosed, startLine, startCol);
				case '{'.code: pos++; return new Token(TCurlyOpen, startLine, startCol);
				case '}'.code: pos++; return new Token(TCurlyClosed, startLine, startCol);
				case ','.code: pos++; return new Token(TComma, startLine, startCol);
				case '@'.code: pos++; return new Token(TAt, startLine, startCol);
				case '?'.code: pos++; return new Token(TQuestion, startLine, startCol);
				case ':'.code: pos++; return new Token(TColon, startLine, startCol);
				case ';'.code: pos++; return new Token(TSemiColon, startLine, startCol);
				case '*'.code: pos++; return new Token(TStar, startLine, startCol);
				case '%'.code: pos++; return new Token(TPercent, startLine, startCol);
				case '+'.code: pos++; return new Token(TPlus, startLine, startCol);
				case '/'.code: pos++; return new Token(TSlash, startLine, startCol);
				case '-'.code: pos++; return new Token(TMinus, startLine, startCol);
				case '='.code: pos++; return new Token(TEquals, startLine, startCol);
				case '<'.code: pos++; return new Token(TLessThan, startLine, startCol);
				case '>'.code: pos++; return new Token(TGreaterThan, startLine, startCol);
				case '!'.code: pos++; return new Token(TExclamation, startLine, startCol);
				case '|'.code: pos++; return new Token(TPipe, startLine, startCol);
				default:
			}

			// Hex number: 0x...
			if (c == '0'.code && pos + 1 < len && (src.charCodeAt(pos + 1) == 'x'.code || src.charCodeAt(pos + 1) == 'X'.code)) {
				pos += 2;
				final hexStart = pos;
				while (pos < len) {
					final hc = src.charCodeAt(pos);
					if ((hc >= '0'.code && hc <= '9'.code) || (hc >= 'a'.code && hc <= 'f'.code) || (hc >= 'A'.code && hc <= 'F'.code) || hc == '_'.code) {
						pos++;
					} else break;
				}
				return new Token(THexInteger(src.substring(hexStart, pos)), startLine, startCol);
			}

			// Single dot (after double-dot and before number check — only when NOT followed by a digit)
			if (c == '.'.code && !(pos + 1 < len && src.charCodeAt(pos + 1) >= '0'.code && src.charCodeAt(pos + 1) <= '9'.code)) {
				pos++;
				return new Token(TDot, startLine, startCol);
			}

			// Number: integer or float
			if ((c >= '0'.code && c <= '9'.code) || (c == '.'.code && pos + 1 < len && src.charCodeAt(pos + 1) >= '0'.code && src.charCodeAt(pos + 1) <= '9'.code)) {
				final numStart = pos;
				var isFloat = c == '.'.code;
				pos++;
				while (pos < len) {
					final nc = src.charCodeAt(pos);
					if (nc >= '0'.code && nc <= '9'.code || nc == '_'.code) {
						pos++;
					} else if (nc == '.'.code && !isFloat && pos + 1 < len && src.charCodeAt(pos + 1) != '.'.code) {
						isFloat = true;
						pos++;
					} else break;
				}
				// An exponent: `1.0e56`, `3e55`, `2.5e-4` (a float), only when a digit follows the `e` or its sign
				if (pos < len && (src.charCodeAt(pos) == 'e'.code || src.charCodeAt(pos) == 'E'.code)) {
					var at = pos + 1;
					if (at < len && (src.charCodeAt(at) == '+'.code || src.charCodeAt(at) == '-'.code))
						at++;
					if (at < len && src.charCodeAt(at) >= '0'.code && src.charCodeAt(at) <= '9'.code) {
						pos = at;
						while (pos < len && src.charCodeAt(pos) >= '0'.code && src.charCodeAt(pos) <= '9'.code)
							pos++;
						isFloat = true;
					}
				}
				final numStr = src.substring(numStart, pos);
				return new Token(isFloat ? TFloat(numStr) : TInteger(numStr), startLine, startCol);
			}

			// Quoted string: "..."
			if (c == '"'.code) {
				pos++;
				var buf = new StringBuf();
				var closed = false;
				while (pos < len) {
					final sc = src.charCodeAt(pos);
					if (sc == '\\'.code && pos + 1 < len) {
						// \\, \n, the quote and \uXXXX, as in .anim (ParseUtils.stringEscape)
						final esc = ParseUtils.stringEscape(src, pos + 1, '"'.code);
						if (esc != null) { buf.add(esc.text); pos += 1 + esc.length; continue; }
						buf.addChar('\\'.code);
						pos++;
						continue;
					}
					if (sc == '"'.code) {
						pos++;
						closed = true;
						break;
					}
					if (sc == '\n'.code) { line++; lineStart = pos + 1; }
					buf.addChar(sc);
					pos++;
				}
				if (!closed) {
					throw '$sourceName:$startLine:$startCol: Unterminated string, missing closing double quote';
				}
				return new Token(TQuotedString(buf.toString()), startLine, startCol);
			}

			// Single-quoted string with interpolation: '...${expr}...'
			if (c == "'".code) {
				pos++;
				var buf = new StringBuf();
				var parts:Array<{isCode:Bool, text:String, codeLine:Int, codeCol:Int}> = [];
				var hasInterpolation = false;
				var closed = false;
				while (pos < len) {
					final sc = src.charCodeAt(pos);
					if (sc == '\\'.code && pos + 1 < len) {
						// \\, \n, the quote and \uXXXX, as in .anim (ParseUtils.stringEscape)
						final esc = ParseUtils.stringEscape(src, pos + 1, "'".code);
						if (esc != null) { buf.add(esc.text); pos += 1 + esc.length; continue; }
						buf.addChar('\\'.code);
						pos++;
						continue;
					}
					if (sc == "'".code) {
						pos++;
						closed = true;
						break;
					}
					// Check for ${...} interpolation
					if (sc == '$'.code && pos + 1 < len && src.charCodeAt(pos + 1) == '{'.code) {
						hasInterpolation = true;
						parts.push({isCode: false, text: buf.toString(), codeLine: 0, codeCol: 0});
						buf = new StringBuf();
						final interpLine = line;
						final interpCol = pos - lineStart + 1;
						pos += 2; // skip ${
						// Extract code until matching }
						var depth = 1;
						var codeStart = pos;
						while (pos < len && depth > 0) {
							final bc = src.charCodeAt(pos);
							if (bc == '{'.code) depth++;
							else if (bc == '}'.code) depth--;
							else if (bc == "'".code) {
								// Hit string terminator before closing } — interpolation is unclosed
								throw '$sourceName:$interpLine:$interpCol: Unclosed string interpolation, expected }';
							}
							// Newlines inside ${...} must advance the line counter, or every
							// token after this string reports a stale line number.
							else if (bc == '\n'.code) { line++; lineStart = pos + 1; }
							if (depth > 0) pos++;
						}
						if (depth > 0) {
							throw '$sourceName:$interpLine:$interpCol: Unclosed string interpolation, expected }';
						}
						final codeText = src.substring(codeStart, pos);
						if (StringTools.trim(codeText).length == 0) {
							throw '$sourceName:$interpLine:$interpCol: Empty expression in string interpolation';
						}
						parts.push({isCode: true, text: codeText, codeLine: interpLine, codeCol: interpCol});
						if (pos < len) pos++; // skip }
						continue;
					}
					if (sc == '\n'.code) { line++; lineStart = pos + 1; }
					buf.addChar(sc);
					pos++;
				}
				if (!closed) {
					throw '$sourceName:$startLine:$startCol: Unterminated string, missing closing single quote';
				}

				if (!hasInterpolation) {
					return new Token(TQuotedString(buf.toString()), startLine, startCol);
				}

				// Has interpolation — emit tokens for: "prefix" + expr + "suffix" + ...
				final remaining = buf.toString();
				if (remaining.length > 0) parts.push({isCode: false, text: remaining, codeLine: 0, codeCol: 0});

				// Build token list: parts joined with + operators, code parts re-lexed
				var filtered:Array<Token> = [];
				for (part in parts) {
					if (part.isCode) {
						// Re-lex the code section
						var codeTokens:Array<Token> = [];
						final subLexer = new MacroLexer(part.text, sourceName);
						while (true) {
							final st = subLexer.nextToken();
							if (Type.enumEq(st.type, TEof)) break;
							codeTokens.push(st);
						}
						if (codeTokens.length == 0) continue; // skip empty code
						// Adjust token positions to the interpolation start in the original
						// source. codeCol is the 1-based column of the `$`; the code text
						// starts two chars later (past `${`), and sub-lexer columns are
						// 1-based — hence the +1.
						for (ct in codeTokens) {
							ct.line = part.codeLine;
							ct.col = part.codeCol + 1 + ct.col;
						}
						// Inside ${...}, bare identifiers are parameter references
						// (allow ${test} as shorthand for ${$test})
						for (i in 0...codeTokens.length) {
							switch (codeTokens[i].type) {
								case TIdentifier(s) if (!isInterpolationKeyword(s)):
									final converted = new Token(TReference(s), codeTokens[i].line, codeTokens[i].col);
									converted.bareName = true;
									codeTokens[i] = converted;
								default:
							}
						}
						// Insert + before this part if there are preceding tokens
						if (filtered.length > 0) filtered.push(new Token(TPlus, startLine, startCol));
						// Wrap multi-token expressions in parentheses for correct precedence
						if (codeTokens.length > 1) {
							filtered.push(new Token(TOpen, startLine, startCol));
							for (t in codeTokens) filtered.push(t);
							filtered.push(new Token(TClosed, startLine, startCol));
						} else {
							for (t in codeTokens) filtered.push(t);
						}
					} else if (part.text.length > 0) {
						// Insert + before this part if there are preceding tokens
						if (filtered.length > 0) filtered.push(new Token(TPlus, startLine, startCol));
						filtered.push(new Token(TQuotedString(part.text), startLine, startCol));
					}
					// Skip empty string parts entirely
				}

				if (filtered.length == 0) return new Token(TQuotedString(""), startLine, startCol);
				final first = filtered.shift();
				for (t in filtered) pendingTokens.push(t);
				return first;
			}

			// #name
			if (c == '#'.code) {
				pos++;
				final idStart = pos;
				while (pos < len) {
					final ic = src.charCodeAt(pos);
					if ((ic >= 'a'.code && ic <= 'z'.code) || (ic >= 'A'.code && ic <= 'Z'.code) || (ic >= '0'.code && ic <= '9'.code) || ic == '_'.code || ic == '-'.code) {
						pos++;
					} else break;
				}
				return new Token(TName(src.substring(idStart, pos)), startLine, startCol);
			}

			// $reference
			if (c == '$'.code) {
				pos++;
				final idStart = pos;
				while (pos < len) {
					final ic = src.charCodeAt(pos);
					if ((ic >= 'a'.code && ic <= 'z'.code) || (ic >= 'A'.code && ic <= 'Z'.code) || (ic >= '0'.code && ic <= '9'.code) || ic == '_'.code) {
						pos++;
					} else break;
				}
				return new Token(TReference(src.substring(idStart, pos)), startLine, startCol);
			}

			// Identifier
			if ((c >= 'a'.code && c <= 'z'.code) || (c >= 'A'.code && c <= 'Z'.code) || c == '_'.code) {
				final idStart = pos;
				final dashes = !afterDot;
				pos++;
				while (pos < len) {
					final ic = src.charCodeAt(pos);
					if ((ic >= 'a'.code && ic <= 'z'.code) || (ic >= 'A'.code && ic <= 'Z'.code) || (ic >= '0'.code && ic <= '9'.code) || ic == '_'.code || (dashes && ic == '-'.code)) {
						pos++;
					} else break;
				}
				return new Token(TIdentifier(src.substring(idStart, pos)), startLine, startCol);
			}

			// Byte-order mark: tolerated (editors prepend it), not a token.
			if (c == 0xFEFF) {
				pos++;
				continue;
			}

			// Unknown character — error loudly; silently skipping made typos
			// (stray backticks, smart quotes) vanish without a diagnostic.
			throw '$sourceName:$startLine:$startCol: Unknown character "' + String.fromCharCode(c) + '" (code $c)';
		}
		return new Token(TEof, line, pos - lineStart + 1);
	}

	public function posString():String {
		return '$sourceName:$line';
	}

	static final interpolationKeywords = ["callback", "function", "div", "true", "false", "yes", "no"];

	static function isInterpolationKeyword(s:String):Bool {
		final lower = s.toLowerCase();
		for (kw in interpolationKeywords)
			if (lower == kw) return true;
		return false;
	}
}

// ===================== Parser =====================

@:nullSafety
class MacroManimParser {
	var tokens:Array<Token>;
	var tpos:Int;
	var sourceName:String;
	var nodes:Map<String, Node>;
	var imports:Map<String, Dynamic>;
	var importPaths:Map<String, String>; // alias -> path of every `import`, with or without a loader
	var resourceLoader:Dynamic;
	var uniqueCounter:Int;
	var currentName:Null<String>;
	var activeDefs:Null<ParametersDefinitions>; // null = not inside programmable, set to currentDefs when entering programmable scope
	var scopeVars:Null<Array<String>>; // loop vars, iterator output vars, @final vars (not in activeDefs)
	var activeFinals:Null<Map<String, SettingValueType>>; // @final names whose RHS is a direct literal, mapped to inferred SettingValueType — used by validateTypedMetadataRef
	var activeFinalNames:Null<Array<String>>; // every @final name in scope (literal and non-literal RHS) — used to reject @finals as conditional/@switch keys
	var namedCoordSystems:Null<Array<String>>; // names registered via hex: #name or grid: #name
	var namedElements:Null<Array<String>>; // names registered via #name element(...)
	var customFilterRefs:Array<CustomFilterRef>; // accumulated custom filter references for post-parse validation
	var groundTileAllowed:Bool = false; // generated(shader(…)) is read only as a bitmap's own tile (its shader is the bitmap's filter)
	var docsAt:Map<Int, Array<DocComment>>; // `///` comments by the index of the token after them
	var exports:Array<String>; // the root blocks marked `export`, in the order written

	static final defaultLayoutNodeName = "#defaultLayout";
	static final defaultPathNodeName = "#defaultPaths";
	static final defaultCurveNodeName = "#defaultCurves";

	function new(tokens:Array<Token>, sourceName:String, ?resourceLoader:Dynamic, ?docComments:Array<DocComment>) {
		this.tokens = tokens;
		this.tpos = 0;
		this.sourceName = sourceName;
		this.nodes = new Map();
		this.imports = new Map();
		this.importPaths = new Map();
		this.resourceLoader = resourceLoader;
		this.uniqueCounter = 654321;
		this.activeDefs = null;
		this.scopeVars = null;
		this.activeFinals = null;
		this.activeFinalNames = null;
		this.customFilterRefs = [];
		this.exports = [];
		this.docsAt = new Map();
		if (docComments != null)
			for (d in docComments) {
				final list = docsAt.get(d.tokenIndex);
				if (list == null) docsAt.set(d.tokenIndex, [d]) else list.push(d);
			}
	}

	static final implicitRefs = ["ctx", "grid", "hex"];

	function validateRef(name:String):Void {
		if (activeDefs == null) return; // not inside programmable, skip validation
		if (activeDefs.exists(name)) return;
		if (scopeVars != null && scopeVars.indexOf(name) >= 0) return;
		if (implicitRefs.indexOf(name) >= 0) return;
		if (namedCoordSystems != null && namedCoordSystems.indexOf(name) >= 0) return;
		if (namedElements != null && namedElements.indexOf(name) >= 0) return;
		final paramNames = [for (k in activeDefs.keys()) k];
		final allVars = scopeVars != null ? paramNames.concat(scopeVars) : paramNames;
		final available = allVars.length > 0 ? allVars.join(", ") : "(none)";
		error('unknown variable $$' + name + '. Available: ' + available);
	}

	// Rejects loop-variable / iterator-output names that collide with a
	// programmable parameter or an outer loop/@final name already in scope.
	// Collisions used to silently shadow the parameter and, after the loop
	// body, `indexedParams.remove(varName)` would erase it from the builder.
	function validateLoopVarName(name:String, currentDefs:ParametersDefinitions, kind:String):Void {
		if (currentDefs != null && currentDefs.exists(name))
			error('$kind loop variable $$' + name + ' shadows parameter $$' + name + ' of the enclosing programmable — pick a different name');
		if (scopeVars != null && scopeVars.indexOf(name) >= 0)
			error('$kind loop variable $$' + name + ' shadows an outer $$' + name + ' already in scope — pick a different name');
	}

	// `staticRef($x)` / `dynamicRef($x)` with `x` a parameter of the enclosing programmable place
	// the programmable that parameter's value names, so only a string or enum parameter can be
	// one. Any other type names no programmable: the build looked one up by the value ("1" for a
	// bool) and failed only where the site was first drawn — under a conditional, at its first
	// show, from inside setParameter. A loop variable or a @final names one by its value too. A
	// bare name (`dynamicRef(x)`) is always the programmable; a `$x` that is none of these is an
	// error, not the programmable `x`: it would become a parameter's value as soon as the file (or
	// one importing it) got a parameter called x.
	function validateRefTargetParam(kind:String, extRef:Null<String>, progRef:ReferenceableValue, refToken:Token, currentDefs:ParametersDefinitions):Void {
		final name = switch progRef {
			case RVReference(r): r;
			default: return;
		};
		final def = currentDefs != null ? currentDefs.get(name) : null;
		if (def == null) {
			if (scopeVars != null && scopeVars.indexOf(name) >= 0)
				return;
			final bare = extRef != null ? '$kind(external($extRef), $name' : '$kind($name';
			errorAtLine(refToken.line, refToken.col,
				'$kind: $$$name is no parameter, loop variable or @final here, so it names no programmable. To place the programmable $name, write $bare, ...) without the $$');
			return;
		}
		switch def.type {
			case PPTString | PPTEnum(_):
			case other:
				error('$kind($$$name): "$name" is a ' + definitionTypeName(other) + ' parameter, and only a string or enum parameter names the programmable to place. To place the programmable $name, write $kind($name, ...) without the $$, or give the parameter another name');
		}
	}

	// `#name[` read: the index (or the two of `#name[x, y]`) and the `]`. Each index is a
	// whole-number expression of the loop variables of the repeatables around the element, numbers
	// and @finals of those (`#card[$row * 3 + $c]`); a plain `$i` is a loop variable as before. A
	// parameter is refused: the index keys the element in the names, slots and dynamicRefs when it is
	// built, and a parameter can change after (neither backend keys an element again).
	function parseIndexedName(name:String, parent:Null<Node>, currentDefs:Null<ParametersDefinitions>):UpdatableNameType {
		final xAt = peekToken();
		final x = parseNameIndexExpr(name);
		var yAt:Null<Token> = null;
		var y:Null<ReferenceableValue> = null;
		if (match(TComma)) {
			yAt = peekToken();
			y = parseNameIndexExpr(name);
		}
		expect(TBracketClosed);
		final named = y == null ? UNTIndexed(name, x) : UNTIndexed2D(name, x, y);
		checkNameIndex(named, x, xAt, parent, currentDefs);
		if (y != null && yAt != null)
			checkNameIndex(named, y, yAt, parent, currentDefs);
		return named;
	}

	// `#name` inside nested repeatables: the inner variable alone recurs once per outer iteration,
	// so the message offers the one-list form an index expression gives, or a 2-D index.
	static function nestedRepeatHint(name:String, innerVar:String, outer:Null<Node>):String {
		var p = outer;
		while (p != null) {
			switch (p.type) {
				case REPEAT(outerVar, _):
					return ' (nested in repeatable($$$outerVar): number them as one list, #$name[$$$outerVar * N + $$$innerVar] with N the inner count, or #$name[$$$innerVar, $$$outerVar])';
				default:
			}
			p = p.parent;
		}
		return "";
	}

	// One index of `#name[...]`. Read without the usual reference check: checkNameIndex checks it
	// whole once read, and names the index as written and what an index can use.
	function parseNameIndexExpr(name:String):ReferenceableValue {
		switch (peek()) {
			case TBracketClosed | TComma:
				return error('#$name[]: expected an index inside the brackets: #$name[$$i], #$name[$$row * 3 + $$c] or #$name[$$x, $$y], with the loop variables of the repeatables around the element');
			default:
		}
		final savedDefs = activeDefs;
		activeDefs = null;
		final index = try parseExpr(EInt) catch (e:Dynamic) {
			activeDefs = savedDefs;
			throw e;
		}
		activeDefs = savedDefs;
		return index;
	}

	// An index uses loop variables, numbers and @finals of those, with + - * / % div, parentheses and
	// unary minus: what the builder works out with resolveAsInteger and codegen while it unrolls a
	// repeatable, each as a whole number, the same in both.
	function checkNameIndex(named:UpdatableNameType, index:ReferenceableValue, at:Token, parent:Null<Node>,
			currentDefs:Null<ParametersDefinitions>):Void {
		walkNameIndex(index, null, [], named, at, parent, currentDefs);
	}

	static function nameIndexUses(named:UpdatableNameType):String {
		final name = getNameString(named);
		return 'An index is a whole number worked out from the loop variables of the repeatables around the element, numbers and @finals of those, with + - * / % div and parentheses: #$name[$$i], #$name[$$row * 3 + $$c], #$name[$$x, $$y]';
	}

	static function nameIndexFixedWhenBuilt(named:UpdatableNameType):String {
		final name = getNameString(named);
		return 'an index is fixed when the element is built and a parameter can change after. Use loop variables, numbers and @finals of those (@final cols = 3, then #$name[$$row * $$cols + $$c]), or a 2-D index #$name[$$x, $$y]';
	}

	function failNameIndex(named:UpdatableNameType, at:Token, msg:String):Void {
		errorAtLine(at.line, at.col, indexedNameText(named) + ': $msg');
	}

	static function describeNameIndexPart(rv:ReferenceableValue):String {
		return switch rv {
			case RVFloat(f): '$f (not a whole number)';
			case RVString(s): '"$s" (a string)';
			case RVPropertyAccess(r, p): "$" + r + "." + p;
			case RVMethodCall(r, m, _): "$" + r + "." + m + "(…)";
			case RVChainedMethodCall(_, m, _): "." + m + "(…)";
			case RVElementOfArray(a, _): "$" + a + "[…]";
			case RVTernary(_, _, _): "a ?(…) … : … choice";
			case RVCallbacks(_, _) | RVCallbacksWithIndex(_, _, _): "a callback(…)";
			case RVColor(_, _) | RVColorXY(_, _, _): "a palette colour";
			case RVArray(_) | RVArrayReference(_): "an array";
			case EBinop(_, _, _): '"' + indexText(rv) + '" (a comparison)';
			default: indexText(rv);
		}
	}

	// One part of an index, and the parts of it. `finalName`: the @final whose value is being walked
	// (null for the index itself). A method, not a local function of checkNameIndex: a local function
	// that calls itself fails null safety on a compilation server's second compile
	// (test/compile-server/twice.sh).
	function walkNameIndex(rv:ReferenceableValue, finalName:Null<String>, chain:Array<String>, named:UpdatableNameType, at:Token,
			parent:Null<Node>, currentDefs:Null<ParametersDefinitions>):Void {
		switch rv {
			case RVInteger(_):
			case RVParenthesis(e) | EUnaryOp(_, e):
				walkNameIndex(e, finalName, chain, named, at, parent, currentDefs);
			case EBinop(OpAdd | OpSub | OpMul | OpDiv | OpIntegerDiv | OpMod, a, b):
				walkNameIndex(a, finalName, chain, named, at, parent, currentDefs);
				walkNameIndex(b, finalName, chain, named, at, parent, currentDefs);
			case RVReference(v):
				if (currentDefs != null && currentDefs.exists(v)) {
					if (finalName == null)
						failNameIndex(named, at, '$$$v is a parameter, and ' + nameIndexFixedWhenBuilt(named));
					else
						failNameIndex(named, at, '@final $$$finalName uses the parameter $$$v, and ' + nameIndexFixedWhenBuilt(named));
				}
				final finalExpr = finalExprInScope(v, parent);
				if (finalExpr != null) {
					if (chain.indexOf(v) < 0)
						walkNameIndex(finalExpr, v, chain.concat([v]), named, at, parent, currentDefs);
				} else if (scopeVars == null || !scopeVars.contains(v)) {
					if (finalName == null)
						failNameIndex(named, at, 'index variable $$$v is not a known loop variable or @final in this scope. ' + nameIndexUses(named));
					else
						failNameIndex(named, at, '@final $$$finalName uses $$$v, which is no loop variable or @final here. ' + nameIndexUses(named));
				}
			default:
				if (finalName == null)
					failNameIndex(named, at, describeNameIndexPart(rv) + ' cannot be an index. ' + nameIndexUses(named));
				else
					failNameIndex(named, at, '@final $$$finalName uses ' + describeNameIndexPart(rv) + ', which cannot be part of an index. ' + nameIndexUses(named));
		}
	}

	// The value of the @final `name` in scope where an element of `parent` is being read: the latest
	// one among the elements read before it in `parent` and each block around it. Null for a loop variable.
	static function finalExprInScope(name:String, parent:Null<Node>):Null<ReferenceableValue> {
		var p = parent;
		while (p != null) {
			var i = p.children.length - 1;
			while (i >= 0) {
				switch (p.children[i].type) {
					case FINAL_VAR(n, e) if (n == name):
						return e;
					default:
				}
				i--;
			}
			p = p.parent;
		}
		return null;
	}

	function iteratorOutputVars(rt:RepeatType):Array<String> {
		return switch rt {
			case ArrayIterator(valueVar, _): [valueVar];
			case StateAnimIterator(bitmapVar, _, _, _): [bitmapVar];
			case TilesIterator(bitmapVar, tilenameVar, _, _):
				tilenameVar != null ? [bitmapVar, tilenameVar] : [bitmapVar];
			case _: [];
		};
	}

	// ---- Token access ----

	inline function peek():MacroTokenType {
		return tokens[tpos].type;
	}

	inline function peekToken():Token {
		return tokens[tpos];
	}

	function advance():Token {
		final t = tokens[tpos];
		if (tpos < tokens.length - 1) tpos++;
		return t;
	}

	function expect(type:MacroTokenType):Void {
		final t = peek();
		if (!Type.enumEq(t, type))
			error('expected $type, got $t');
		advance();
	}

	function expectKeyword(keyword:String):Void {
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, keyword)):
				advance();
			default:
				error('expected "$keyword", got ' + peek());
		}
	}

	function match(type:MacroTokenType):Bool {
		if (Type.enumEq(peek(), type)) {
			advance();
			return true;
		}
		return false;
	}

	function error(msg:String):Dynamic {
		final t = peekToken();
		throw new InvalidSyntax('$sourceName: $msg', new ParsePosition(sourceName, t.line, t.col));
	}

	function posString():String {
		final t = peekToken();
		return '$sourceName:' + t.line + ':' + t.col;
	}

	// ---- Utility ----

	function eatSemicolon():Void {
		match(TSemiColon);
	}

	function eatComma():Void {
		match(TComma);
	}

	function generateUniqueName(id:Int, name:String, typeName:String):String {
		return name + '_' + typeName + '_$id';
	}

	// ---- Doc comments (`///`) ----
	//
	// A `///` comment documents a root block, a parameter, or a choice of an enum parameter:
	// the `///` lines directly above it (each on the line right above the next, the last on the
	// line right above it: a blank line or any other line between breaks the run) or, for a
	// parameter or a choice, one `///` trailing it on the line where it ends (right after it, or
	// after the comma that follows it). Leading lines come first, a trailing one last, joined with
	// "\n"; blank `///` lines at either end are dropped. A `///` that documents none of these is
	// a comment like any other, as is one inside an expression, a string or a block comment.

	/** The `///` lines directly above the token at `index`, joined; null when there are none. */
	function leadingDoc(index:Int):Null<String> {
		final list = docsAt.get(index);
		if (list == null) return null;
		var expected = tokens[index].line - 1;
		final lines:Array<String> = [];
		var i = list.length - 1;
		while (i >= 0) {
			final d = list[i];
			if (d.trailing || d.line != expected) break;
			lines.unshift(d.text);
			expected--;
			i--;
		}
		return joinDocLines(lines);
	}

	/** The `///` trailing the item that ends with the token at `lastIndex`, on that token's line:
	 *  right after it, or after the comma that follows it; null when there is none. */
	function trailingDoc(lastIndex:Int):Null<String> {
		final line = tokens[lastIndex].line;
		final next = lastIndex + 1;
		final doc = trailingDocBefore(next, line);
		if (doc != null) return doc;
		if (next < tokens.length && Type.enumEq(tokens[next].type, TComma))
			return trailingDocBefore(next + 1, line);
		return null;
	}

	function trailingDocBefore(index:Int, line:Int):Null<String> {
		final list = docsAt.get(index);
		if (list == null) return null;
		for (d in list)
			if (d.trailing && d.line == line) return joinDocLines([d.text]);
		return null;
	}

	/** The doc of an item whose first token is at `first` and last at `last`: its leading lines,
	 *  then its trailing one. */
	function itemDoc(first:Int, last:Int):Null<String> {
		final leading = leadingDoc(first);
		final trailing = trailingDoc(last);
		return leading == null ? trailing : trailing == null ? leading : leading + "\n" + trailing;
	}

	static function joinDocLines(lines:Array<String>):Null<String> {
		var from = 0;
		var to = lines.length;
		while (from < to && lines[from].trim() == "") from++;
		while (to > from && lines[to - 1].trim() == "") to--;
		return from < to ? lines.slice(from, to).join("\n") : null;
	}

	/** Every `external(alias)` written, where: each must be an alias the file imports (checked at the end
	 *  of the parse, as an import may come after its use). */
	var externalAliases:Array<{alias:String, line:Int, col:Int}> = [];

	/** The alias in `external(alias)`, kept to be checked against the file's imports. */
	function externalAlias():String {
		final at = peekToken();
		final alias = expectIdentifierOrString();
		externalAliases.push({alias: alias, line: at.line, col: at.col});
		return alias;
	}

	function checkExternalAliases():Void {
		for (e in externalAliases)
			if (!importPaths.exists(e.alias)) {
				final known = [for (k in importPaths.keys()) k];
				known.sort(Reflect.compare);
				errorAtLine(e.line, e.col, 'external(' + e.alias + '): the file imports no "' + e.alias + '" (import "file.manim" as "' + e.alias + '")'
					+ (known.length > 0 ? '; it imports ' + known.join(", ") : ""));
			}
	}

	/** The word an element starts with (`bitmap`), for an error that shows how to write it. */
	function elementWord(index:Int):String {
		return switch tokens[index].type {
			case TIdentifier(s): s;
			default: "element";
		}
	}

	/** A root block's own: `export` (its name in `exports`, in the order written) and its doc,
	 *  the `///` lines above its first token. */
	function markRootBlock(node:Node, name:String, firstIndex:Int, exported:Bool):Void {
		if (exported) {
			node.exported = true;
			exports.push(name);
		}
		final doc = leadingDoc(firstIndex);
		if (doc != null) node.doc = doc;
	}

	// ---- Keyword lookup ----

	static function isKeyword(s:String, kw:String):Bool {
		return s.toLowerCase() == kw.toLowerCase();
	}

	// ---- Integer/Float parsing helpers ----

	function stringToInt(s:String):Int {
		// Handle underscore separators
		return int32(s.split("_").join(""));
	}

	/** An integer literal as the same 32-bit Int on every target; past 32 bits an error here, at its
	 *  place, rather than a clamped (HashLink) or whole (JS) number. */
	function int32(s:String):Int {
		final value = ParseUtils.int32OrNull(s);
		if (value != null) return value;
		return error(Std.parseInt(s) == null ? 'expected integer, got "$s"' : 'integer $s does not fit in 32 bits (-2147483648 to 2147483647, or 0x and up to 8 hex digits)');
	}

	function stringToFloat(s:String):Float {
		final cleaned = s.split("_").join("");
		final f = Std.parseFloat(cleaned);
		if (Math.isNaN(f)) error('expected float, got $s');
		return f;
	}

	// ===================== Expression Parsing (Pratt) =====================
	//
	// Pratt-style precedence climbing:
	//   parseAtom(t)              — type-dispatched primary parser (literals,
	//                                ternary, unary minus, parens, callbacks,
	//                                $ref + index/method chains, arrays for EAny).
	//   parseExpression(minBp,t)  — operator loop driven by infixBp().
	//
	// Precedence (highest binding first):
	//   *  /  %  div                 lbp 30
	//   +  -                         lbp 20
	//   == != <  >  <= >=            lbp 10
	// All operators are left-associative (rbp = lbp + 1).
	// Unary minus is parsed as part of the atom, not in the operator loop.

	inline function infixBp(token:MacroTokenType):Null<{lbp:Int, rbp:Int, op:RvOp}> {
		return switch (token) {
			case TStar:          {lbp: 30, rbp: 31, op: OpMul};
			case TSlash:         {lbp: 30, rbp: 31, op: OpDiv};
			case TPercent:       {lbp: 30, rbp: 31, op: OpMod};
			case TIdentifier(s) if (isKeyword(s, "div")): {lbp: 30, rbp: 31, op: OpIntegerDiv};
			case TPlus:          {lbp: 20, rbp: 21, op: OpAdd};
			case TMinus:         {lbp: 20, rbp: 21, op: OpSub};
			case TDoubleEquals:  {lbp: 10, rbp: 11, op: OpEq};
			case TNotEquals:     {lbp: 10, rbp: 11, op: OpNotEq};
			case TLessThan:      {lbp: 10, rbp: 11, op: OpLess};
			case TGreaterThan:   {lbp: 10, rbp: 11, op: OpGreater};
			case TLessEquals:    {lbp: 10, rbp: 11, op: OpLessEq};
			case TGreaterEquals: {lbp: 10, rbp: 11, op: OpGreaterEq};
			default: null;
		};
	}

	// Public entry point used inside ternary / bracket-index / unary-minus paren contexts.
	inline function parseExpr(t:ExprType):ReferenceableValue {
		return parseExpression(0, t);
	}

	function parseExpression(minBp:Int, t:ExprType):ReferenceableValue {
		return parseExpressionFromAtom(parseAtom(t), minBp, t);
	}

	// Run the Pratt operator loop with a pre-built lhs atom. Used by call sites
	// that have already consumed an atom-shaped token (e.g. parseXY peeking at $ref).
	function parseExpressionFromAtom(lhs:ReferenceableValue, minBp:Int, t:ExprType):ReferenceableValue {
		while (true) {
			final bp = infixBp(peek());
			if (bp == null || bp.lbp < minBp) return lhs;
			advance();
			final rhs = parseExpression(bp.rbp, t);
			lhs = EBinop(bp.op, lhs, rhs);
		}
	}

	inline function parseAtom(t:ExprType):ReferenceableValue {
		return switch (t) {
			case EInt: parseAtomInt();
			case EFloat: parseAtomFloat();
			case EString: parseAtomString();
			case EAny: parseAtomAny();
		};
	}

	// Shared: ternary ?(cond) ifTrue : ifFalse — caller already consumed TQuestion
	function parseTernaryExpr(t:ExprType):ReferenceableValue {
		expect(TOpen);
		final cond = parseAnything();
		expect(TClosed);
		final ifTrue = parseExpr(t);
		expect(TColon);
		final ifFalse = parseExpr(t);
		return RVTernary(cond, ifTrue, ifFalse);
	}

	// Shared: $ref with optional [$idx] bracket index and .property chain
	function parseRefExpr(s:String, idxType:ExprType):ReferenceableValue {
		validateRef(s);
		if (match(TBracketOpen)) {
			final idx = parseExpr(idxType);
			expect(TBracketClosed);
			return RVElementOfArray(s, idx);
		}
		if (match(TDot)) {
			return parsePropertyOrMethodChain(s);
		}
		return RVReference(s);
	}

	// Shared: unary minus on $ref with optional [$idx] bracket index and .property chain
	function parseUnaryMinusRef(s:String, idxType:ExprType):ReferenceableValue {
		validateRef(s);
		if (match(TBracketOpen)) {
			final idx = parseExpr(idxType);
			expect(TBracketClosed);
			return EUnaryOp(OpNeg, RVElementOfArray(s, idx));
		}
		if (match(TDot)) {
			return EUnaryOp(OpNeg, parsePropertyOrMethodChain(s));
		}
		return EUnaryOp(OpNeg, RVReference(s));
	}

	function parseAtomInt():ReferenceableValue {
		switch (peek()) {
			case TQuestion:
				advance();
				return parseTernaryExpr(EInt);
			case TIdentifier(s) if (isKeyword(s, "callback")):
				advance();
				return parseCallback();
			case TMinus:
				advance();
				switch (peek()) {
					case TInteger(n):
						advance();
						return RVInteger(-stringToInt(n));
					case THexInteger(n):
						advance();
						return RVInteger(-stringToInt("0x" + n));
					case TReference(s):
						advance();
						return parseUnaryMinusRef(s, EInt);
					case TOpen:
						advance();
						final e = parseExpression(0, EInt);
						expect(TClosed);
						return EUnaryOp(OpNeg, RVParenthesis(e));
					case TFloat(n) if (fractionsAlone || floatBesideOperator(false)):
						advance();
						return RVFloat(-stringToFloat(n));
					case TFloat(n):
						return error('expected a whole number, got -$n: a float can be part of an expression here ($$r * -$n), not alone');
					default:
						return error('expected value after unary minus');
				}
			case TInteger(n):
				advance();
				return RVInteger(stringToInt(n));
			case THexInteger(n):
				advance();
				return RVInteger(stringToInt("0x" + n));
			case TReference(s):
				advance();
				return parseRefExpr(s, EInt);
			case TOpen:
				advance();
				final e = parseExpression(0, EInt);
				expect(TClosed);
				return RVParenthesis(e);
			case TFloat(n) if (fractionsAlone || floatBesideOperator(true)):
				// a float in an expression (`$r * 0.8`): the whole expression is worked out as a float and truncated
				// (in a path, whose numbers are never truncated, a float alone too: `forward(1.5)`)
				advance();
				return RVFloat(stringToFloat(n));
			case TFloat(n):
				return error('expected a whole number, got $n: a float can be part of an expression here ($$r * $n), not alone');
			default:
				return error('expected integer or expression, got ' + peek());
		}
	}

	/** A number with a fraction may stand alone where a whole number is read: set while a path's
	 *  commands are read, whose numbers are worked out as they are written and never cut to whole
	 *  ones (`lineTo(1.5, 2)`, `forward(1.5)`, `arc(1.5, 90)`). What was taken before reads as before. */
	var fractionsAlone = false;

	/** Whether the float literal at the current token is part of an expression: an operator before it
	 *  (`$r * 0.8`; not when `afterOperator` is false, as after a unary minus) or after it (`0.8 * $r`). */
	function floatBesideOperator(afterOperator:Bool):Bool {
		if (afterOperator && tpos > 0 && infixBp(tokens[tpos - 1].type) != null)
			return true;
		return tpos + 1 < tokens.length && infixBp(tokens[tpos + 1].type) != null;
	}


	function parseAtomFloat():ReferenceableValue {
		switch (peek()) {
			case TQuestion:
				advance();
				return parseTernaryExpr(EFloat);
			case TIdentifier(s) if (isKeyword(s, "callback")):
				advance();
				return parseCallback();
			case TMinus:
				advance();
				switch (peek()) {
					case TInteger(n) | TFloat(n):
						advance();
						return RVFloat(-stringToFloat(n));
					case TReference(s):
						advance();
						return parseUnaryMinusRef(s, EInt);
					case TOpen:
						advance();
						final e = parseExpression(0, EFloat);
						expect(TClosed);
						return EUnaryOp(OpNeg, RVParenthesis(e));
					default:
						return error('expected value after unary minus');
				}
			case TInteger(n) | TFloat(n):
				advance();
				return RVFloat(stringToFloat(n));
			case TReference(s):
				advance();
				return parseRefExpr(s, EInt);
			case TOpen:
				advance();
				final e = parseExpression(0, EFloat);
				expect(TClosed);
				return RVParenthesis(e);
			default:
				return error('expected float or expression, got ' + peek());
		}
	}


	// Parses an angle value with optional unit suffix (deg/rad/turn) and direction constants.
	// Returns value in degrees (for backward compat — builder applies degToRad).
	// Bare numbers are treated as degrees.
	function parseAngleOrReference():ReferenceableValue {
		// Check for named direction constants
		switch (peek()) {
			case TIdentifier(s):
				final lower = s.toLowerCase();
				switch (lower) {
					case "right":
						advance();
						return parseAngleNextExpression(RVFloat(0));
					case "down":
						advance();
						return parseAngleNextExpression(RVFloat(90));
					case "left":
						advance();
						return parseAngleNextExpression(RVFloat(180));
					case "up":
						advance();
						return parseAngleNextExpression(RVFloat(270));
					default:
				}
			default:
		}
		final value = parseFloatOrReference();
		return applyAngleUnit(value);
	}

	// After parsing a base angle value, check for unit suffix and apply conversion.
	function applyAngleUnit(value:ReferenceableValue):ReferenceableValue {
		switch (peek()) {
			case TIdentifier(s):
				final lower = s.toLowerCase();
				switch (lower) {
					case "deg":
						advance();
						return value; // already degrees
					case "rad":
						advance();
						// Convert radians to degrees: value * (180 / PI). Written as a literal, not
						// `180.0 / PI`: the compiler prints a folded float differently on Windows and
						// Linux, and the packaged LSP server (vscode/server/server.js) must build the
						// same on both for the CI drift gate.
						return EBinop(OpMul, value, RVFloat(57.29577951308232));
					case "turn" | "turns":
						advance();
						// Convert turns to degrees: value * 360
						return EBinop(OpMul, value, RVFloat(360.0));
					default:
						return value; // no unit suffix, bare number = degrees
				}
			default:
				return value; // no unit suffix, bare number = degrees
		}
	}

	// Handle expressions after a direction constant (e.g. "down + 10deg")
	function parseAngleNextExpression(value:ReferenceableValue):ReferenceableValue {
		switch (peek()) {
			case TPlus:
				advance();
				final rhs = parseAngleOrReference();
				return EBinop(OpAdd, value, rhs);
			case TMinus:
				advance();
				final rhs = parseAngleOrReference();
				return EBinop(OpSub, value, rhs);
			default:
				return value;
		}
	}

	function parseAtomString():ReferenceableValue {
		switch (peek()) {
			case TQuestion:
				advance();
				return parseTernaryExpr(EString);
			case TIdentifier(s) if (isKeyword(s, "callback")):
				advance();
				return parseCallback();
			case TMinus:
				advance();
				switch (peek()) {
					case TInteger(n) | TFloat(n):
						advance();
						return RVString('-' + n);
					default:
						return error('expected number after minus in string context');
				}
			case TInteger(n) | TFloat(n):
				advance();
				// Check for number-prefixed identifiers like "3x5" for font names
				switch (peek()) {
					case TIdentifier(s2):
						advance();
						return RVString(n + s2);
					default:
						return RVString(n);
				}
			case THexInteger(n):
				advance();
				return RVString("0x" + n);
			case TQuotedString(s):
				advance();
				return RVString(s);
			case TIdentifier(s):
				advance();
				return RVString(s);
			case TName(s):
				advance();
				return RVString(s);
			case TReference(s):
				advance();
				validateRef(s);
				if (match(TBracketOpen)) {
					final idx = parseIntegerOrReference();
					expect(TBracketClosed);
					return RVElementOfArray(s, idx);
				}
				// $hero.out("duration"), $ctx.width: a property or method of a reference, as in a number
				if (match(TDot)) return parsePropertyOrMethodChain(s);
				return RVReference(s);
			case TOpen:
				advance();
				final e = parseAnything();
				expect(TClosed);
				return RVParenthesis(e);
			default:
				return error('expected string or reference, got ' + peek());
		}
	}


	function parseAtomAny():ReferenceableValue {
		switch (peek()) {
			case TQuestion:
				advance();
				return parseTernaryExpr(EAny);
			case TIdentifier(s) if (isKeyword(s, "callback")):
				advance();
				return parseCallback();
			case TMinus:
				advance();
				switch (peek()) {
					case TInteger(n):
						advance();
						return RVInteger(-stringToInt(n));
					case THexInteger(n):
						advance();
						return RVInteger(-stringToInt("0x" + n));
					case TFloat(n):
						advance();
						return RVFloat(-stringToFloat(n));
					case TReference(s):
						advance();
						return parseUnaryMinusRef(s, EAny);
					case TOpen:
						advance();
						final e = parseAnything();
						expect(TClosed);
						return EUnaryOp(OpNeg, RVParenthesis(e));
					default:
						return error('expected value after unary minus');
				}
			case TInteger(n):
				advance();
				return RVInteger(stringToInt(n));
			case THexInteger(n):
				advance();
				return RVInteger(stringToInt("0x" + n));
			case TFloat(n):
				advance();
				return RVFloat(stringToFloat(n));
			case TReference(s):
				advance();
				return parseRefExpr(s, EAny);
			case TQuotedString(s):
				advance();
				return RVString(s);
			case TIdentifier(s):
				advance();
				return RVString(s);
			case TName(s):
				// TName is #xxx - try as color first (#f00, #FF0000, etc.)
				final c = tryStringToColor("#" + s);
				advance();
				if (c != null) return RVInteger(c);
				return RVString(s);
			case TOpen:
				advance();
				final e = parseAnything();
				expect(TClosed);
				return RVParenthesis(e);
			case TBracketOpen:
				advance();
				final arr:Array<ReferenceableValue> = [];
				while (!match(TBracketClosed)) {
					if (arr.length > 0) expect(TComma);
					arr.push(parseAnything());
				}
				return RVArray(arr);
			default:
				return error('expected value or expression, got ' + peek());
		}
	}

	function parseIntegerOrReference():ReferenceableValue {
		return parseExpression(0, EInt);
	}

	function parseFloatOrReference():ReferenceableValue {
		return parseExpression(0, EFloat);
	}

	function parseStringOrReference():ReferenceableValue {
		return parseExpression(0, EString);
	}

	function parseAnything():ReferenceableValue {
		return parseExpression(0, EAny);
	}

	function parseCallback():ReferenceableValue {
		expect(TOpen);
		final name = parseStringOrReference();
		var index:Null<ReferenceableValue> = null;
		if (match(TComma)) {
			index = parseIntegerOrReference();
		}
		expect(TClosed);
		var defaultValue:Null<ReferenceableValue> = null;
		if (match(TEquals)) {
			defaultValue = parseStringOrReference();
		}
		if (index != null) return RVCallbacksWithIndex(name, index, defaultValue);
		return RVCallbacks(name, defaultValue);
	}

	function parsePropertyOrMethodChain(ref:String):ReferenceableValue {
		final ident = expectIdentifierOrString();
		if (match(TOpen)) {
			// Method call: $ref.method(args...)
			final args:Array<ReferenceableValue> = [];
			if (!match(TClosed)) {
				args.push(parseAnything());
				while (match(TComma)) {
					args.push(parseAnything());
				}
				expect(TClosed);
			}
			var base:ReferenceableValue = RVMethodCall(ref, ident, args);
			// Check for further chaining: $hex.cube(0,1,-1).hexCorner(0, 1.1).x
			while (match(TDot)) {
				final nextIdent = expectIdentifierOrString();
				if (match(TOpen)) {
					final nextArgs:Array<ReferenceableValue> = [];
					if (!match(TClosed)) {
						nextArgs.push(parseAnything());
						while (match(TComma)) {
							nextArgs.push(parseAnything());
						}
						expect(TClosed);
					}
					base = RVChainedMethodCall(base, nextIdent, nextArgs);
				} else {
					// Terminal property: .x, .y
					base = RVChainedMethodCall(base, nextIdent, []);
				}
			}
			return base;
		} else {
			// $ctx.hex or $ctx.grid → sub-object, check for further chaining
			if (ref == "ctx" && (ident == "hex" || ident == "grid")) {
				if (match(TDot)) {
					return parsePropertyOrMethodChain("ctx." + ident);
				}
			}
			// Simple property: $ref.width, $ref.height
			return RVPropertyAccess(ref, ident);
		}
	}

	// ===================== Color Parsing =====================

	function parseColorOrReference():ReferenceableValue {
		switch (peek()) {
			case TQuestion:
				advance();
				expect(TOpen);
				final cond = parseAnything();
				expect(TClosed);
				final ifTrue = parseColorOrReference();
				expect(TColon);
				final ifFalse = parseColorOrReference();
				return RVTernary(cond, ifTrue, ifFalse);
			case TIdentifier(s) if (isKeyword(s, "palette")):
				advance();
				expect(TOpen);
				var externalReference:Null<String> = null;
				switch (peek()) {
					case TIdentifier(s2) if (isKeyword(s2, "external")):
						advance();
						expect(TOpen);
						externalReference = externalAlias();
						expect(TClosed);
						expect(TComma);
					default:
				}
				final paletteName = expectIdentifierOrString();
				expect(TComma);
				final index = parseIntegerOrReference();
				if (match(TComma)) {
					final row = parseIntegerOrReference();
					expect(TClosed);
					return RVColorXY(externalReference, paletteName, index, row);
				}
				expect(TClosed);
				return RVColor(externalReference, paletteName, index);
			default:
				final color = tryParseColor();
				if (color != null) return RVInteger(color);
				return parseIntegerOrReference();
		}
	}

	function tryParseColor():Null<Int> {
		switch (peek()) {
			case THexInteger(n):
				final c = tryStringToColor("0x" + n.split("_").join(""));
				if (c != null) { advance(); return c; }
				return null;
			case TName(s):
				final c = tryStringToColor("#" + s);
				if (c != null) { advance(); return c; }
				if (s.length != 3 && s.length != 6 && s.length != 8) {
					error('Invalid color \'#$s\' — expected #RGB (3), #RRGGBB (6), or #RRGGBBAA (8) hex digits');
				}
				if (!isHexDigits(s)) {
					var bad = "";
					for (i in 0...s.length)
						if (!isHexDigits(s.charAt(i))) {
							bad = s.charAt(i);
							break;
						}
					error('Invalid color \'#$s\' — \'$bad\' is not a hex digit (0-9, A-F)');
				}
				return null;
			case TIdentifier(s):
				final c = tryStringToColor(s);
				if (c != null) { advance(); return c; }
				return null;
			default:
				return null;
		}
	}

	public static function tryStringToColor(s:String):Null<Int> {
		if (s == null) return null;
		// Named colors and `#` CSS-shorthand forms bake 0xFF alpha here (except
		// `transparent`), since a 3/6-digit web color literal implies opacity.
		// `0x` literals follow Heaps' AARRGGBB convention and are preserved as
		// typed — the top byte IS alpha, even if it's zero. To write opaque red,
		// use `#FF0000` or `0xFFFF0000`; `0xFF0000` is transparent red.
		var color = switch (s.toLowerCase()) {
			case "transparent": 0x00000000;
			case "maroon": 0xFF800000;
			case "red": 0xFFFF0000;
			case "orange": 0xFFFFA500;
			case "yellow": 0xFFFFFF00;
			case "olive": 0xFF808000;
			case "green": 0xFF008000;
			case "lime": 0xFF00FF00;
			case "purple": 0xFF800080;
			case "fuchsia": 0xFFFF00FF;
			case "teal": 0xFF008080;
			case "cyan" | "aqua": 0xFF00FFFF;
			case "blue": 0xFF0000FF;
			case "navy": 0xFF000080;
			case "black": 0xFF000000;
			case "gray": 0xFF808080;
			case "silver": 0xFFC0C0C0;
			case "white": 0xFFFFFFFF;
			case "gold": 0xFFFFD700;
			case "brown": 0xFF8B4513;
			case "pink": 0xFFFFC0CB;
			case "coral": 0xFFFF7F50;
			case "crimson": 0xFFDC143C;
			case "indigo": 0xFF4B0082;
			case "darkgray": 0xFF404040;
			case "lightgray": 0xFFD0D0D0;
			case "skyblue": 0xFF87CEEB;
			case "forestgreen": 0xFF228B22;
			case "tomato": 0xFFFF6347;
			case "wheat": 0xFFF5DEB3;
			case "slate": 0xFF708090;
			default: null;
		}
		if (color != null) return color;
		if (s.startsWith("0x")) {
			// `0x` literals are Heaps AARRGGBB — preserved exactly. `0xFF0000` is
			// transparent red (top byte = 0); use `#FF0000` or `0xFFFF0000` for opaque.
			// As its 32 bits on every target (JS would read 0xFFFF0000 as 4294901760).
			// Every digit must be hex: Std.parseInt stops at the first that is not
			if (!isHexDigits(s.substring(2))) return null;
			return ParseUtils.int32OrNull(s);
		}
		if (s.startsWith("#")) {
			final colorStr = s.substring(1);
			// `#FFFFOO` is no colour (Std.parseInt would read `FFFF` and stop)
			if (!isHexDigits(colorStr)) return null;
			final colorVal = Std.parseInt("0x" + colorStr);
			if (colorStr.length == 3 && colorVal != null) {
				// #RGB → 0xFFRRGGBB (expand and bake alpha)
				var r = colorVal >> 8;
				var g = (colorVal & 0xF0) >> 4;
				var b = colorVal & 0xF;
				r |= r << 4;
				g |= g << 4;
				b |= b << 4;
				return 0xFF000000 | (r << 16) | (g << 8) | b;
			}
			if (colorStr.length == 8 && colorVal != null) {
				// #RRGGBBAA (CSS convention) → AARRGGBB (Heaps convention)
				final aa = colorVal & 0xFF;
				final rrggbb = colorVal >>> 8;
				return (aa << 24) | rrggbb;
			}
			if (colorStr.length != 6 || colorVal == null) return null; // Only accept 3, 6, or 8 hex digits
			// #RRGGBB → 0xFFRRGGBB (bake alpha)
			return 0xFF000000 | colorVal;
		}
		return ParseUtils.int32OrNull(s);
	}

	/** Not empty, and every character a hex digit. */
	public static function isHexDigits(s:String):Bool {
		if (s.length == 0) return false;
		for (i in 0...s.length) {
			final c = StringTools.fastCodeAt(s, i);
			if (!((c >= "0".code && c <= "9".code) || (c >= "a".code && c <= "f".code) || (c >= "A".code && c <= "F".code)))
				return false;
		}
		return true;
	}

	// ===================== Coordinate Parsing =====================

	function parseXY():Coordinates {
		var coord:Coordinates = switch (peek()) {
			case TReference(s):
				// Check if this is $ref.method() (coordinate method chain), a scalar
				// $ref.property used as the X value, or just $ref as part of OFFSET.
				advance();
				if (match(TDot)) {
					validateRef(s);
					// A full coordinate method chain has an argument list after the
					// identifier ($grid.pos(1, 2)); extraPoint and $ctx.hex/$ctx.grid
					// are chains too. A bare property ($grid.width, $ctx.height) is a
					// scalar — parse it as the X value so the X position accepts the
					// same expressions the Y position already does. $ctx.font("name").lineHeight
					// (or .baseLine, .capTop, .capHeight) is a scalar too, despite its argument list.
					// A chain whose point is followed by `.x` / `.y` ($grid.pos(1, 2).x) is a scalar
					// too, and so is any other $ctx method ($ctx.random(0, 10)), as in the Y position
					final isCoordChain = switch peek() {
						case TIdentifier(m):
							if (isKeyword(m, "extrapoint")) true;
							else if (s == "ctx" && (m == "hex" || m == "grid")) !chainEndsInAxis(tpos);
							else if (s == "ctx") false;
							else if (tpos + 1 < tokens.length) switch tokens[tpos + 1].type {
								case TOpen: !chainEndsInAxis(tpos);
								default: false;
							} else false;
						default: false;
					};
					if (isCoordChain) {
						parseCoordinateMethodChain(s);
					} else {
						final x = parseExpressionFromAtom(parsePropertyOrMethodChain(s), 0, EInt);
						expect(TComma);
						final y = parseIntegerOrReference();
						OFFSET(x, y);
					}
				} else {
					validateRef(s);
					// Not a dot — this is a plain reference used in OFFSET(x, y) position
					// Put back as an expression and parse as OFFSET
					final x = parseExpressionFromAtom(RVReference(s), 0, EInt);
					expect(TComma);
					final y = parseIntegerOrReference();
					OFFSET(x, y);
				}
			case TIdentifier(s) if (isKeyword(s, "extrapoint")):
				advance();
				parseExtraPointFromAnim();
			case TIdentifier(s) if (isKeyword(s, "layout")):
				advance();
				expect(TOpen);
				final layoutName = expectIdentifierOrString();
				if (match(TComma)) {
					final index = parseIntegerOrReference();
					expect(TClosed);
					LAYOUT(layoutName, index);
				} else {
					expect(TClosed);
					LAYOUT(layoutName, null);
				}
			default:
				final x = parseIntegerOrReference();
				expect(TComma);
				final y = parseIntegerOrReference();
				OFFSET(x, y);
		};
		// Check for .offset(x, y) suffix on any coordinate
		if (match(TDot)) {
			final method = expectIdentifierOrString();
			if (!isKeyword(method, "offset"))
				error('Unknown coordinate suffix: .$method. Expected .offset(x, y)');
			expect(TOpen);
			final ox = parseFloatOrReference();
			expect(TComma);
			final oy = parseFloatOrReference();
			expect(TClosed);
			coord = WITH_OFFSET(coord, ox, oy);
		}
		return coord;
	}

	/** Looking ahead from `from` (the name after `$ref.`): names and dots up to the first argument
	 *  list, past it and every further `.method(args)`, then `.x` or `.y` — a point's coordinate, a scalar. */
	function chainEndsInAxis(from:Int):Bool {
		var i = from;
		while (i < tokens.length) {
			switch tokens[i].type {
				case TIdentifier(_) | TDot: i++;
				case TOpen: break;
				default: return false;
			}
		}
		// Every `.method(args)` of the chain ($hex.cube(…).hexCorner(…).x), then `.x` / `.y`
		while (true) {
			var depth = 0;
			while (i < tokens.length) {
				switch tokens[i].type {
					case TOpen: depth++;
					case TClosed:
						depth--;
						if (depth == 0) break;
					case TEof: return false;
					default:
				}
				i++;
			}
			if (i + 2 >= tokens.length) return false;
			if (!Type.enumEq(tokens[i + 1].type, TDot)) return false;
			final callsAgain = i + 3 < tokens.length && Type.enumEq(tokens[i + 3].type, TOpen);
			switch tokens[i + 2].type {
				case TIdentifier(axis) if (!callsAgain): return axis == "x" || axis == "y";
				case TIdentifier(_): i += 3; // the next argument list
				default: return false;
			}
		}
	}

	function parseCoordinateMethodChain(ref:String):Coordinates {
		// ref is "hex", "grid", "localhex", "ctx", etc.
		// For $ctx.hex / $ctx.grid, resolve the sub-object first
		var effectiveRef = ref;
		if (ref == "ctx") {
			final sub = expectIdentifierOrString();
			if (sub != "hex" && sub != "grid") {
				error('$$ctx.$sub is not a coordinate system. Use $$ctx.hex or $$ctx.grid in position context');
			}
			expect(TDot);
			effectiveRef = sub; // now parse as if $hex.method() or $grid.method()
		}

		final method = expectIdentifierOrString();

		// Extra point method — $ref.extraPoint("pointName" [, fallback: coords])
		if (isKeyword(method, "extrapoint")) {
			expect(TOpen);
			final pointName = expectIdentifierOrString();
			var fallback:Null<Coordinates> = null;
			if (match(TComma)) {
				expectKeyword("fallback");
				expect(TColon);
				fallback = parseXY();
			}
			expect(TClosed);
			return EXTRA_POINT_REF(ref, pointName, fallback);
		}

		// An integration point's settled point — $hero.point("hand_r"): where the `ext` named hero draws it
		if (method == "point" && namedElements != null && namedElements.indexOf(ref) >= 0) {
			expect(TOpen);
			final pointName = expectIdentifierOrString();
			expect(TClosed);
			return EXT_POINT(ref, pointName);
		}

		expect(TOpen);

		// Grid methods
		final _namedCoordSystems = namedCoordSystems;
		final isNamed = _namedCoordSystems != null && _namedCoordSystems.indexOf(effectiveRef) >= 0;
		inline function wrapNamed(coord:Coordinates):Coordinates {
			return if (isNamed) NAMED_COORD(effectiveRef, coord) else coord;
		}
		if (effectiveRef == "grid" || (isNamed && method == "pos")) {
			switch (method) {
				case "pos":
					final x = parseIntegerOrReference();
					expect(TComma);
					final y = parseIntegerOrReference();
					if (match(TComma)) {
						final ox = parseIntegerOrReference();
						expect(TComma);
						final oy = parseIntegerOrReference();
						expect(TClosed);
						return wrapNamed(WITH_OFFSET(SELECTED_GRID_POSITION(x, y), ox, oy));
					}
					expect(TClosed);
					return wrapNamed(SELECTED_GRID_POSITION(x, y));
				default:
					return error('Unknown grid method: $method');
			}
		}

		// Hex methods
		if (effectiveRef == "hex" || isNamed) {
			var cellCoord:Null<Coordinates> = null;
			switch (method) {
				case "cube":
					final q = parseFloatOrReference();
					expect(TComma);
					final r = parseFloatOrReference();
					expect(TComma);
					final s = parseFloatOrReference();
					expect(TClosed);
					cellCoord = SELECTED_HEX_CUBE(q, r, s);

				case "offset":
					final col = parseIntegerOrReference();
					expect(TComma);
					final row = parseIntegerOrReference();
					var parity:OffsetParity = EVEN;
					if (match(TComma)) {
						final parityIdent = expectIdentifierOrString();
						parity = switch (parityIdent) {
							case "even": EVEN;
							case "odd": ODD;
							default: error('Expected "even" or "odd", got: $parityIdent');
						};
					}
					expect(TClosed);
					cellCoord = SELECTED_HEX_OFFSET(col, row, parity);

				case "doubled":
					final col = parseIntegerOrReference();
					expect(TComma);
					final row = parseIntegerOrReference();
					expect(TClosed);
					cellCoord = SELECTED_HEX_DOUBLED(col, row);

				case "pixel":
					final x = parseFloatOrReference();
					expect(TComma);
					final y = parseFloatOrReference();
					expect(TClosed);
					cellCoord = SELECTED_HEX_PIXEL(x, y);

				case "corner":
					final idx = parseIntegerOrReference();
					final factor = if (match(TComma)) parseFloatOrReference() else RVFloat(1.0);
					expect(TClosed);
					return wrapNamed(SELECTED_HEX_CORNER(idx, factor));

				case "edge":
					final dir = parseIntegerOrReference();
					final factor = if (match(TComma)) parseFloatOrReference() else RVFloat(1.0);
					expect(TClosed);
					return wrapNamed(SELECTED_HEX_EDGE(dir, factor));

				default:
					return error('Unknown hex method: $method');
			}

			if (cellCoord == null) return error('Unknown hex method: $method');
			// Check for chained .hexCorner() / .hexEdge() after any cell addressing method
			if (match(TDot)) {
				return wrapNamed(parseHexCellChain(cellCoord));
			}
			return wrapNamed(cellCoord);
		}

		return error('Unknown coordinate system: $effectiveRef');
	}

	function parseHexCellChain(cell:Coordinates):Coordinates {
		final chainMethod = expectIdentifierOrString();
		expect(TOpen);
		switch (chainMethod) {
			case "hexCorner":
				final idx = parseIntegerOrReference();
				final factor = if (match(TComma)) parseFloatOrReference() else RVFloat(1.0);
				expect(TClosed);
				return SELECTED_HEX_CELL_CORNER(cell, idx, factor);
			case "hexEdge":
				final dir = parseIntegerOrReference();
				final factor = if (match(TComma)) parseFloatOrReference() else RVFloat(1.0);
				expect(TClosed);
				return SELECTED_HEX_CELL_EDGE(cell, dir, factor);
			case "offset":
				// The pixel-offset suffix every coordinate takes; the hex cell
				// chain consumed the dot before parseCoordinates' own check saw it
				final ox = parseFloatOrReference();
				expect(TComma);
				final oy = parseFloatOrReference();
				expect(TClosed);
				return WITH_OFFSET(cell, ox, oy);
			default:
				return error('Unknown hex chain method: $chainMethod. Expected hexCorner, hexEdge or offset');
		}
	}

	// extraPoint("file.anim", "animName", "pointName", "key"=>"value"..., [fallback: coords])
	function parseExtraPointFromAnim():Coordinates {
		expect(TOpen);
		final filename = expectIdentifierOrString();
		expect(TComma);
		final animName = expectIdentifierOrString();
		expect(TComma);
		final pointName = expectIdentifierOrString();
		var selector:Map<String, ReferenceableValue> = new Map();
		var fallback:Null<Coordinates> = null;
		while (match(TComma)) {
			// Check for "fallback:" keyword
			switch (peek()) {
				case TIdentifier(s) if (isKeyword(s, "fallback")):
					advance();
					expect(TColon);
					fallback = parseXY();
				default:
					final key = expectIdentifierOrString();
					expect(TArrow);
					final val = parseStringOrReference();
					selector.set(key, val);
			}
		}
		expect(TClosed);
		return EXTRA_POINT_ANIM(filename, animName, pointName, selector, fallback);
	}

	// ===================== Helpers =====================

	function parseInteger():Int {
		switch (peek()) {
			case TMinus:
				advance();
				switch (peek()) {
					case TInteger(n):
						advance();
						return -stringToInt(n);
					default:
						return error('expected integer');
				}
			case TInteger(n):
				advance();
				return stringToInt(n);
			case THexInteger(n):
				advance();
				return stringToInt("0x" + n);
			default:
				return error('expected integer, got ' + peek());
		}
	}

	function parseFloat_():Float {
		var sign = 1.0;
		if (match(TMinus)) sign = -1.0;
		switch (peek()) {
			case TInteger(n) | TFloat(n):
				advance();
				return sign * stringToFloat(n);
			default:
				return error('expected number, got ' + peek());
		}
	}

	function parseBool():Bool {
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "yes") || isKeyword(s, "true")):
				advance();
				return true;
			case TIdentifier(s) if (isKeyword(s, "no") || isKeyword(s, "false")):
				advance();
				return false;
			case TInteger(s) if (s == "1"):
				advance();
				return true;
			case TInteger(s) if (s == "0"):
				advance();
				return false;
			default:
				return error("expected true/false, 0/1 or yes/no");
		}
	}

	function parseBoolOrReference():ReferenceableValue {
		switch (peek()) {
			case TReference(s):
				advance();
				validateRef(s);
				return RVReference(s);
			case TIdentifier(s) if (isKeyword(s, "yes") || isKeyword(s, "true")):
				advance();
				return RVInteger(1);
			case TIdentifier(s) if (isKeyword(s, "no") || isKeyword(s, "false")):
				advance();
				return RVInteger(0);
			case TInteger(s) if (s == "1"):
				advance();
				return RVInteger(1);
			case TInteger(s) if (s == "0"):
				advance();
				return RVInteger(0);
			default:
				return error("expected true/false, 0/1, yes/no, or $$reference");
		}
	}

	function expectIdentifierOrString():String {
		switch (peek()) {
			case TIdentifier(s):
				advance();
				return s;
			case TQuotedString(s):
				advance();
				return s;
			case TReference(s) if (peekToken().bareName):
				// Inside ${} interpolation, bare identifiers are converted to TReference
				// by the lexer. Accept them here so method/property names work in interpolated expressions.
				advance();
				return s;
			case TReference(s):
				// A `$x` as written where a name is wanted (`layout($n)`, `palette($pal, 0)`,
				// `@final $X = 1`) was taken as the name "x": no parameter reaches it here (PRS-14)
				return error("$" + s + ' is a reference, but a name is wanted here: write the name itself ('
					+ s + ' or "' + s + '"); a parameter cannot choose it');
			default:
				return error('expected identifier or string, got ' + peek());
		}
	}

	function expectReference():String {
		switch (peek()) {
			case TReference(s):
				advance();
				return s;
			default:
				return error('expected $$reference, got ' + peek());
		}
	}

	function expectReferenceOrIdentifier():String {
		switch (peek()) {
			case TReference(s):
				advance();
				return s;
			case TIdentifier(s):
				advance();
				return s;
			default:
				return error('expected reference or identifier, got ' + peek());
		}
	}

	function expectReferenceOrIdentifierAsRV():ReferenceableValue {
		switch (peek()) {
			case TReference(s):
				advance();
				return RVReference(s);
			case TIdentifier(s):
				advance();
				return RVString(s);
			default:
				return error('expected reference or identifier, got ' + peek());
		}
	}

	// ===================== Tile Source =====================

	function parseTileSource():TileSource {
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "center")):
				advance();
				expect(TOpen);
				final allowed = groundTileAllowed;
				groundTileAllowed = false;
				final inner = parseTileSource();
				groundTileAllowed = allowed;
				expect(TClosed);
				if (inner.match(TSPivot(_, _, _)))
					return error('center(...): nested pivot/center is not allowed (outer would override inner)');
				return TSPivot(0.5, 0.5, inner);
			case TIdentifier(s) if (isKeyword(s, "pivot")):
				advance();
				expect(TOpen);
				final px = parseFloat_();
				expect(TComma);
				final py = parseFloat_();
				expect(TComma);
				final allowed = groundTileAllowed;
				groundTileAllowed = false;
				final inner = parseTileSource();
				groundTileAllowed = allowed;
				expect(TClosed);
				if (px < 0.0 || px > 1.0 || py < 0.0 || py > 1.0)
					return error('pivot($px, $py, ...): pivot ratios must be in range 0..1');
				if (inner.match(TSPivot(_, _, _)))
					return error('pivot(...): nested pivot/center is not allowed (outer pivot would override inner)');
				return TSPivot(px, py, inner);
			case TIdentifier(s) if (isKeyword(s, "file")):
				advance();
				expect(TOpen);
				final filename = parseStringOrReference();
				expect(TClosed);
				return TSFile(filename);
			case TIdentifier(s) if (isKeyword(s, "generated")):
				advance();
				expect(TOpen);
				final genType = parseGeneratedTileType();
				expect(TClosed);
				return TSGenerated(genType);
			case TIdentifier(s) if (isKeyword(s, "sheet")):
				advance();
				expect(TOpen);
				final sheet = parseStringOrReference();
				expect(TComma);
				final name = parseStringOrReference();
				if (match(TComma)) {
					final index = parseIntegerOrReference();
					expect(TClosed);
					return TSSheetWithIndex(sheet, name, index);
				}
				expect(TClosed);
				return TSSheet(sheet, name);
			case TReference(s):
				advance();
				validateRef(s);
				return TSReference(s);
			default:
				// bare sheetName, tileName [, index]
				final sheet = parseStringOrReference();
				expect(TComma);
				final name = parseStringOrReference();
				if (match(TComma)) {
					final index = parseIntegerOrReference();
					return TSSheetWithIndex(sheet, name, index);
				}
				return TSSheet(sheet, name);
		}
	}

	function parseGeneratedTileType():GeneratedTileType {
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "shader")):
				// shader(name, width, height, args…): a ground drawn by one of the engine's shaders or a registered one
				if (!groundTileAllowed)
					error('generated(shader(…)) is only a bitmap\'s own tile, bitmap(generated(shader(water, 320, 180))), its shader the bitmap\'s filter: not inside center() or pivot() (align with bitmap(…, center)), nor a parameter\'s value, particles\' tiles or a placeholder');
				advance();
				expect(TOpen);
				final shaderPos = posString();
				final shaderName = expectIdentifierOrString().toLowerCase();
				expect(TComma);
				final w = parseIntegerOrReference();
				expect(TComma);
				final h = parseIntegerOrReference();
				final args = parseCustomFilterArgs(false);
				customFilterRefs.push({
					name: shaderName,
					argCount: args.length,
					argTypes: [for (a in args) a.type],
					args: args,
					pos: shaderPos,
				});
				return ShaderGround(shaderName, w, h, args);
			case TIdentifier(s) if (isKeyword(s, "cross")):
				advance();
				expect(TOpen);
				final w = parseIntegerOrReference();
				expect(TComma);
				final h = parseIntegerOrReference();
				expect(TComma);
				final color = parseColorOrReference();
				var thickness:ReferenceableValue = RVInteger(1);
				if (match(TComma)) thickness = parseIntegerOrReference();
				expect(TClosed);
				return Cross(w, h, color, thickness);
			case TIdentifier(s) if (isKeyword(s, "color")):
				advance();
				expect(TOpen);
				final w = parseIntegerOrReference();
				expect(TComma);
				final h = parseIntegerOrReference();
				var color:ReferenceableValue = RVInteger(0xFFFF0000); // opaque red: a colour is drawn with its alpha (DEC-9)
				if (match(TComma)) color = parseColorOrReference();
				expect(TClosed);
				return SolidColor(w, h, color);
			case TIdentifier(s) if (isKeyword(s, "colorwithtext")):
				advance();
				expect(TOpen);
				final w = parseIntegerOrReference();
				expect(TComma);
				final h = parseIntegerOrReference();
				expect(TComma);
				final color = parseColorOrReference();
				expect(TComma);
				final text = parseAnything();
				expect(TComma);
				final textColor = parseColorOrReference();
				expect(TComma);
				final font = parseStringOrReference();
				expect(TClosed);
				return SolidColorWithText(w, h, color, text, textColor, font);
			case TIdentifier(s) if (isKeyword(s, "autotile")):
				advance();
				expect(TOpen);
				final name = parseStringOrReference();
				expect(TComma);
				final index = parseIntegerOrReference();
				expect(TClosed);
				return AutotileRef(name, index);
			case TIdentifier(s) if (isKeyword(s, "autotileregionsheet")):
				advance();
				expect(TOpen);
				final name = parseStringOrReference();
				expect(TComma);
				final atScale = parseAnything();
				expect(TComma);
				final font = parseStringOrReference();
				expect(TComma);
				final fontColor = parseColorOrReference();
				expect(TClosed);
				return AutotileRegionSheet(name, atScale, font, fontColor);
			default:
				return error("unknown generated tile type");
		}
	}

	// ===================== programmable3d =====================

	/** The shaders a `programmable3d` puts on its model, each with the inputs it takes
	 *  (`Programmable3D` makes them). */
	public static final SHADERS_3D:Map<String, Array<String>> = ["tint" => ["color"], "flash" => ["color", "amount"], "outline" => ["color", "size"]];

	/** A `material` line's arguments, each with its kind (`parseSettings3D`). */
	public static final MATERIAL_3D:Map<String, String> = ["color" => "c", "texture" => "t", "unlit" => "b", "alpha" => "n", "blend" => "s", "shadows" => "b", "fog" => "b"];

	public static final BLENDS_3D = ["none", "alpha", "add"];

	/** A `trail` line's arguments. */
	public static final TRAIL_3D:Map<String, String> = ["duration" => "n", "width" => "n", "end" => "n", "color" => "c", "alpha" => "n", "blend" => "s", "fog" => "b"];

	/** A `beam` line's arguments. */
	public static final BEAM_3D:Map<String, String> = [
		"pixelwidth" => "n", "color" => "c", "alpha" => "n", "blend" => "s", "fullsizeat" => "n",
		"texture" => "s", "repeat" => "n", "every" => "n", "scroll" => "n", "fog" => "b"
	];

	/** A `pin` line's arguments, after what is pinned. */
	public static final PIN_3D:Map<String, String> = ["offset" => "2", "fullsizeat" => "n"];

	static inline final LINES_3D = "model, clips, scale, animation, play, part, point, attach, material, shader, pin, particles, trail, beam, interactive, sounds, metadata";

	/** `@(…)`, `@all(…)`, `@any(…)`, `@else`, `@else(…)` or `@default` before a line of a `programmable3d`. */
	function parseCondition3D(defs:ParametersDefinitions, before:Array<Statement3D>):NodeConditionalValues {
		final cond = readCondition3D(defs);
		// as over a 2D element's children: an @else or @default goes on from a line with a condition
		switch (cond) {
			case ConditionalElse(_) | ConditionalDefault:
				if (before.length == 0)
					error("@else/@default needs a line with a @() condition before it");
				switch (before[before.length - 1].conditionals) {
					case NoConditional: error("@else/@default: the line before it has no condition");
					case ConditionalElse(null) | ConditionalDefault:
						error("@else/@default cannot follow a bare @else or @default: nothing is left for it");
					default:
				}
			default:
		}
		return cond;
	}

	function readCondition3D(defs:ParametersDefinitions):NodeConditionalValues {
		if (!match(TAt)) return NoConditional;
		switch (peek()) {
			case TOpen:
				advance();
				return Conditional(parseConditionalParameters(defs), false);
			case TIdentifier(s) if (isKeyword(s, "if") || isKeyword(s, "all")):
				advance();
				expect(TOpen);
				return Conditional(parseConditionalParameters(defs), false);
			case TIdentifier(s) if (isKeyword(s, "any")):
				advance();
				expect(TOpen);
				return Conditional(parseConditionalParameters(defs), true);
			case TIdentifier(s) if (isKeyword(s, "else")):
				advance();
				return match(TOpen) ? ConditionalElse(parseConditionalParameters(defs)) : ConditionalElse(null);
			case TIdentifier(s) if (isKeyword(s, "default")):
				advance();
				return ConditionalDefault;
			default:
				return error("a line of a programmable3d takes @(…), @all(…), @any(…), @else or @default before it, got @" + peek());
		}
	}

	/** `rotate` comes next: a point's turn, after its place or alone. */
	function isRotate3D():Bool {
		return switch (peek()) {
			case TIdentifier(s): isKeyword(s, "rotate");
			default: false;
		}
	}
	/** The body of `#name programmable3d(params) { … }`, after its `{`. The lines are read one by
	 *  one, each with the condition written before it; `model`, `clips`, `sounds` and `metadata` are
	 *  the whole thing's and take none. */
	function parseProgrammable3D(defs:ParametersDefinitions, order:Array<String>, line:Int):Programmable3DDef {
		final def:Programmable3DDef = {
			parameters: defs,
			paramOrder: order,
			model: "",
			shape: null,
			clips: null,
			statements: [],
			sounds: new Map(),
			metadata: new Map(),
			line: line,
		};
		var hasModel = false;
		final pointNames:Array<String> = [];
		final attaches:Array<{point:String, line:Int, col:Int, what:String}> = [];
		while (!match(TCurlyClosed)) {
			final at = peekToken();
			final cond = parseCondition3D(defs, def.statements);
			final keyAt = peekToken();
			final key = switch (peek()) {
				case TIdentifier(s):
					advance();
					s.toLowerCase();
				default:
					error('expected a line of a programmable3d ($LINES_3D), got ' + peek());
			}
			inline function whole() {
				if (!cond.match(NoConditional))
					errorAtLine(at.line, at.col, '$key is the whole programmable3d\'s: it takes no condition');
			}
			inline function add(kind:Statement3DKind) {
				def.statements.push({conditionals: cond, kind: kind, line: keyAt.line});
			}
			switch (key) {
				case "model":
					whole();
					expect(TColon);
					if (hasModel) errorAtLine(keyAt.line, keyAt.col, "model given twice: a programmable3d is one model");
					final shapeAt = peekToken();
					final shapeArity = switch (peek()) {
						case TIdentifier(s) if (tpos + 1 < tokens.length && tokens[tpos + 1].type.match(TOpen)): SHAPES_3D.get(s.toLowerCase());
						default: null;
					}
					if (shapeArity != null) {
						// model: box(1, 1, 1), color: #C08040
						final shapeKind = expectIdentifierOrString().toLowerCase();
						expect(TOpen);
						final sizes:Array<ReferenceableValue> = [];
						final shapeTakes = 'model: $shapeKind takes $shapeArity ' + (shapeArity == 1 ? "number" : "numbers") + ' ($SHAPES_3D_SAID)';
						for (i in 0...shapeArity) {
							if (i > 0 && !match(TComma))
								errorAtLine(shapeAt.line, shapeAt.col, shapeTakes);
							sizes.push(parseFloatOrReference());
						}
						if (!match(TClosed))
							errorAtLine(shapeAt.line, shapeAt.col, shapeTakes);
						var shapeColor:Null<ReferenceableValue> = null;
						if (match(TComma)) {
							expectKeyword("color");
							expect(TColon);
							shapeColor = parseColorOrReference();
						}
						final written:Array<String> = [];
						for (s in sizes) {
							switch (s) {
								case RVFloat(f): written.push(Std.string(f));
								case RVInteger(n): written.push(Std.string(n));
								default:
							}
						}
						def.model = written.length == sizes.length ? shapeKind + "(" + written.join(", ") + ")" : shapeKind;
						def.shape = {kind: shapeKind, sizes: sizes, color: shapeColor};
					} else {
						def.model = expectIdentifierOrString();
					}
					hasModel = true;
				case "clips":
					whole();
					expect(TColon);
					if (def.clips != null) errorAtLine(keyAt.line, keyAt.col, "clips given twice");
					def.clips = expectIdentifierOrString();
				case "scale":
					expect(TColon);
					add(S3Scale(parseFloatOrReference()));
				case "animation":
					// animation walk: "Walking_A", loop: yes, speed: 1.2 { event step: 0.1, 0.6 }
					final name = expectIdentifierOrString();
					expect(TColon);
					final clip = parseStringOrReference();
					var loop = false;
					var loopSaid = false;
					var speed:Null<ReferenceableValue> = null;
					while (match(TComma)) {
						final optAt = peekToken();
						final opt = expectIdentifierOrString().toLowerCase();
						expect(TColon);
						switch (opt) {
							case "loop" if (loopSaid): errorAtLine(optAt.line, optAt.col, 'animation $name: loop given twice');
							case "speed" if (speed != null): errorAtLine(optAt.line, optAt.col, 'animation $name: speed given twice');
							case "loop":
								loop = parseBool();
								loopSaid = true;
							case "speed": speed = parseFloatOrReference();
							default: errorAtLine(optAt.line, optAt.col, 'animation $name: unknown "$opt" (loop: yes | no, speed: number)');
						}
					}
					final events:Array<AnimationEvent3D> = [];
					if (match(TCurlyOpen)) {
						while (!match(TCurlyClosed)) {
							expectKeyword("event");
							final eventName = expectIdentifierOrString();
							expect(TColon);
							final times = [parseFloatOrReference()];
							while (match(TComma)) times.push(parseFloatOrReference());
							events.push({name: eventName, at: times});
							eatSemicolon();
						}
					}
					add(S3Animation(name, clip, loop, speed, events));
				case "play":
					expect(TColon);
					final animation = parseStringOrReference();
					var blend:Null<ReferenceableValue> = null;
					if (match(TComma)) {
						expectKeyword("blend");
						expect(TColon);
						blend = parseFloatOrReference();
					}
					add(S3Play(animation, blend));
				case "part":
					match(TColon);
					final names = [parseStringOrReference()];
					while (match(TComma)) names.push(parseStringOrReference());
					add(S3Part(names));
				case "point":
					// point hand: joint("handslot.r")[, x, y, z]   or   point top: x, y, z   or   point shadow: ground[, x, y, z]
					final name = expectIdentifierOrString();
					expect(TColon);
					var joint:Null<ReferenceableValue> = null;
					var x:Null<ReferenceableValue> = null, y:Null<ReferenceableValue> = null, z:Null<ReferenceableValue> = null;
					var offset = true;
					var onGround = false;
					switch (peek()) {
						case TIdentifier(s) if (isKeyword(s, "joint")):
							advance();
							expect(TOpen);
							joint = parseStringOrReference();
							expect(TClosed);
							offset = match(TComma);
						case TIdentifier(s) if (isKeyword(s, "ground")):
							// on the game's ground under the thing (or under x, y of it, z off the ground), tilted to it
							advance();
							onGround = true;
							offset = match(TComma);
						default:
					}
					var rotate:Null<Array<ReferenceableValue>> = null;
					if (offset && !isRotate3D()) {
						x = parseFloatOrReference();
						expect(TComma);
						y = parseFloatOrReference();
						expect(TComma);
						z = parseFloatOrReference();
						offset = match(TComma);
					}
					if (offset) {
						// rotate: x, y, z in degrees, after the place or alone
						if (!isRotate3D())
							errorAtLine(keyAt.line, keyAt.col, 'point $name: after its place comes rotate: x, y, z');
						advance();
						expect(TColon);
						final rx = parseFloatOrReference();
						expect(TComma);
						final ry = parseFloatOrReference();
						expect(TComma);
						rotate = [rx, ry, parseFloatOrReference()];
					}
					if (pointNames.indexOf(name) < 0) pointNames.push(name);
					add(S3Point(name, joint, x, y, z, rotate, onGround));
				case "attach":
					// attach hand: model("weapons/axe.glb")[, scale: n]   or   attach hand: crate(size => 2)
					// or, of an import, attach hand: external(kit), crate(size => 2)
					final pointAt = peekToken();
					final pointName = expectIdentifierOrString();
					expect(TColon);
					var what = parseWhat3D("attach");
					while (match(TComma)) {
						final optAt = peekToken();
						final opt = expectIdentifierOrString().toLowerCase();
						expect(TColon);
						what = switch [what, opt] {
							case [A3Model(_, had), "scale"] if (had != null): errorAtLine(optAt.line, optAt.col, 'attach: scale given twice');
							case [A3Shape(_, _, had), "color"] if (had != null): errorAtLine(optAt.line, optAt.col, 'attach: color given twice');
							case [A3Model(file, _), "scale"]: A3Model(file, parseFloatOrReference());
							case [A3Shape(kind, sizes, _), "color"]: A3Shape(kind, sizes, parseColorOrReference());
							case [A3Model(_, _), _]: errorAtLine(optAt.line, optAt.col, 'attach: a model takes scale: n, not "$opt"');
							case [A3Shape(_, _, _), _]: errorAtLine(optAt.line, optAt.col, 'attach: a shape takes color: #RRGGBB, not "$opt"');
							case [A3Thing(name, _, _), _]:
								errorAtLine(optAt.line, optAt.col, 'attach $name: another programmable3d takes its parameters in the brackets, and nothing after them');
						}
					}
					add(S3Attach(pointName, what));
					attaches.push({point: pointName, line: pointAt.line, col: pointAt.col, what: "attach"});
				case "shader":
					final kindAt = peekToken();
					final kind = expectIdentifierOrString().toLowerCase();
					final known = SHADERS_3D.get(kind);
					final inputs:Array<String> = known != null ? known
						: errorAtLine(kindAt.line, kindAt.col, 'unknown 3D shader "$kind" (' + [for (k in SHADERS_3D.keys()) k].join(", ") + ')');
					expect(TOpen);
					final args = new Map<String, ReferenceableValue>();
					var first = true;
					while (!match(TClosed)) {
						if (!first) expect(TComma);
						first = false;
						final inputAt = peekToken();
						final input = expectIdentifierOrString().toLowerCase();
						if (inputs.indexOf(input) < 0)
							errorAtLine(inputAt.line, inputAt.col, 'shader $kind has no input "$input" (' + inputs.join(", ") + ')');
						if (args.exists(input)) errorAtLine(inputAt.line, inputAt.col, 'shader $kind: $input given twice');
						expect(TColon);
						args.set(input, input == "color" ? parseColorOrReference() : parseFloatOrReference());
					}
					add(S3Shader(kind, args));
				case "material":
					// material ["Blade"]: color: #C08040, texture: "wood.png", unlit: yes, alpha: 0.6, blend: add, shadows: no
					var target:Null<ReferenceableValue> = null;
					switch (peek()) {
						case TQuotedString(_) | TReference(_): target = parseStringOrReference();
						default:
					}
					expect(TColon);
					drawn3D = null;
					final read = parseSettings3D("material", MATERIAL_3D, null, false);
					checkBlend3D("material", read.args, keyAt);
					add(S3Material(target, read.args, drawn3D));
					drawn3D = null;
				case "pin":
					// pin head: healthBar(value => $hp), offset: 0, -12, near: 8
					final pointAt = peekToken();
					final pointName = expectIdentifierOrString();
					expect(TColon);
					final pinnedAt = peekToken();
					final pinned = expectIdentifierOrString();
					if (!match(TOpen))
						errorAtLine(pinnedAt.line, pinnedAt.col, 'pin: expected a programmable with its parameters, $pinned(param => value)');
					final args = parseArgs3D('pin $pinned');
					final options = match(TComma) ? parseSettings3D("pin", PIN_3D, null, false).args : new Map<String, Array<ReferenceableValue>>();
					add(S3Pin(pointName, pinned, args, options));
					attaches.push({point: pointName, line: pointAt.line, col: pointAt.col, what: "pin"});
				case "particles":
					// particles hand: sparks
					final pointAt = peekToken();
					final pointName = expectIdentifierOrString();
					expect(TColon);
					add(S3Particles(pointName, switch (peek()) {
						case TIdentifier(name):
							advance();
							RVString(name);
						default: parseStringOrReference();
					}));
					attaches.push({point: pointName, line: pointAt.line, col: pointAt.col, what: "particles"});
				case "trail":
					// trail tip: duration: 0.3, width: 0.25, color: #FFE080
					final pointAt = peekToken();
					final pointName = expectIdentifierOrString();
					final read = match(TColon) ? parseSettings3D("trail", TRAIL_3D, null, false).args : new Map<String, Array<ReferenceableValue>>();
					checkBlend3D("trail", read, keyAt);
					add(S3Trail(pointName, read));
					attaches.push({point: pointName, line: pointAt.line, col: pointAt.col, what: "trail"});
				case "beam":
					// beam hand: tip, width: 0.05, color: #FF4040
					final fromAt = peekToken();
					final from = expectIdentifierOrString();
					expect(TColon);
					final toAt = peekToken();
					final to = expectIdentifierOrString();
					final read = match(TComma) ? parseSettings3D("beam", BEAM_3D, null, false).args : new Map<String, Array<ReferenceableValue>>();
					checkBlend3D("beam", read, keyAt);
					if (!read.exists("texture"))
						for (word in ["repeat", "every", "scroll"])
							if (read.exists(word))
								errorAtLine(keyAt.line, keyAt.col, 'beam: $word is of a picture along the beam (texture: "file")');
					if (read.exists("repeat") && read.exists("every"))
						errorAtLine(keyAt.line, keyAt.col, 'beam: repeat (so many times along the beam) or every (once every so many units), not both');
					add(S3Beam(from, to, read));
					attaches.push({point: from, line: fromAt.line, col: fromAt.col, what: "beam"});
					attaches.push({point: to, line: toAt.line, col: toAt.col, what: "beam"});
				case "interactive":
					// interactive(mesh | bounds | box(x, y, z) | sphere(r), "id"[, debug][, key => value …])[: point | : x, y, z]
					expect(TOpen);
					final shapeAt = peekToken();
					final shapeName = expectIdentifierOrString().toLowerCase();
					final shape:Shape3D = switch (shapeName) {
						case "mesh": H3Mesh;
						case "bounds": H3Bounds;
						case "box":
							expect(TOpen);
							final bx = parseFloatOrReference();
							expect(TComma);
							final by = parseFloatOrReference();
							expect(TComma);
							final bz = parseFloatOrReference();
							expect(TClosed);
							H3Box(bx, by, bz);
						case "sphere":
							expect(TOpen);
							final radius = parseFloatOrReference();
							expect(TClosed);
							H3Sphere(radius);
						default:
							errorAtLine(shapeAt.line, shapeAt.col, 'interactive: unknown shape "$shapeName" (mesh, bounds, box(x, y, z), sphere(r))');
					}
					expect(TComma);
					final id = parseStringOrReference();
					var debug = false;
					var metadata:Null<Array<{key:ReferenceableValue, type:SettingValueType, value:ReferenceableValue}>> = null;
					if (match(TComma)) {
						switch (peek()) {
							case TIdentifier(d) if (isKeyword(d, "debug")):
								advance();
								debug = true;
								if (match(TComma)) metadata = parseInteractiveMetadata();
							default:
								metadata = parseInteractiveMetadata();
						}
					}
					expect(TClosed);
					var place:Place3D = P3Origin;
					if (match(TColon)) {
						final placeAt = peekToken();
						switch (peek()) {
							case TIdentifier(_) | TQuotedString(_):
								final pointName = expectIdentifierOrString();
								place = P3Point(pointName);
								attaches.push({point: pointName, line: placeAt.line, col: placeAt.col, what: "interactive"});
							default:
								final px = parseFloatOrReference();
								expect(TComma);
								final py = parseFloatOrReference();
								expect(TComma);
								place = P3At(px, py, parseFloatOrReference());
						}
						if (shape.match(H3Bounds))
							errorAtLine(placeAt.line, placeAt.col, "interactive: bounds is the model's own box and takes no place; give a box or a sphere one");
						if (shape.match(H3Mesh))
							errorAtLine(placeAt.line, placeAt.col, "interactive: mesh is the model itself and takes no place; give a box or a sphere one");
					}
					add(S3Interactive(shape, id, debug, metadata, place));
				case "sounds":
					whole();
					if (match(TOpen)) {
						// sounds(fullWithin: 2, silentPast: 40) { … }: heard from where the thing is
						var near = HEARD_NEAR_3D, far = HEARD_FAR_3D;
						var nearSaid = false, farSaid = false;
						while (!match(TClosed)) {
							final optAt = peekToken();
							final opt = expectIdentifierOrString().toLowerCase();
							expect(TColon);
							final numberAt = peekToken();
							final value:Float = switch (parseFloatOrReference()) {
								case RVFloat(f): f;
								case RVInteger(i): i;
								default: errorAtLine(numberAt.line, numberAt.col, 'sounds: $opt is a plain number (units of the world)');
							}
							switch (opt) {
								case "fullwithin" if (!nearSaid):
									near = value;
									nearSaid = true;
								case "silentpast" if (!farSaid):
									far = value;
									farSaid = true;
								case "fullwithin": errorAtLine(optAt.line, optAt.col, 'sounds: fullWithin given twice');
								case "silentpast": errorAtLine(optAt.line, optAt.col, 'sounds: silentPast given twice');
								case "near": errorAtLine(optAt.line, optAt.col, 'sounds: near: is now fullWithin: (at full volume within so many units of the camera)');
								case "far": errorAtLine(optAt.line, optAt.col, 'sounds: far: is now silentPast: (not heard past so many units from the camera)');
								default: errorAtLine(optAt.line, optAt.col, 'sounds: unknown "$opt" (fullWithin: n, silentPast: n, units of the world from the camera)');
							}
							if (!match(TComma) && !peek().match(TClosed))
								error("sounds: expected , or ) after " + opt);
						}
						if (near < 0 || !(far > near))
							errorAtLine(keyAt.line, keyAt.col, 'sounds: fullWithin $near, silentPast $far: fullWithin is 0 or more and silentPast is farther');
						def.heard = {fullWithin: near, silentPast: far};
					}
					expect(TCurlyOpen);
					while (!match(TCurlyClosed)) {
						final eventAt = peekToken();
						final eventName = expectIdentifierOrString();
						expect(TColon);
						if (def.sounds.exists(eventName)) errorAtLine(eventAt.line, eventAt.col, 'sounds: $eventName given twice');
						def.sounds.set(eventName, expectIdentifierOrString());
						if (!match(TComma)) eatSemicolon();
					}
				case "metadata":
					whole();
					expect(TCurlyOpen);
					while (!match(TCurlyClosed)) {
						final entryAt = peekToken();
						final entry = expectIdentifierOrString();
						expect(TColon);
						if (def.metadata.exists(entry)) errorAtLine(entryAt.line, entryAt.col, 'metadata $entry given twice');
						def.metadata.set(entry, switch (peek()) {
							case TQuotedString(_): M3String(parseStringOrReference());
							case TName(_): M3Color(parseColorOrReference());
							default: M3Number(parseFloatOrReference());
						});
						if (!match(TComma)) eatSemicolon();
					}
				default:
					errorAtLine(keyAt.line, keyAt.col, 'unknown line "$key" in a programmable3d ($LINES_3D)');
			}
			eatSemicolon();
		}
		if (!hasModel)
			errorAtLine(line, 0, 'a programmable3d needs its model: model: "file"');
		for (a in attaches)
			if (pointNames.indexOf(a.point) < 0)
				errorAtLine(a.line, a.col, a.what + ': this programmable3d has no point "' + a.point + '" ('
					+ (pointNames.length == 0 ? "it has no point lines" : "points: " + pointNames.join(", ")) + ')');
		return def;
	}

	/** The shapes that need no file, each with how many numbers it takes. */
	public static final SHAPES_3D:Map<String, Int> = ["box" => 3, "sphere" => 1, "cylinder" => 2, "capsule" => 2, "plane" => 2];

	public static inline final SHAPES_3D_SAID = "box(x, y, z), sphere(r), cylinder(r, height), capsule(r, height), plane(x, y)";

	/** What is put somewhere in 3D: `model("file")`, a shape (`SHAPES_3D`), or another `programmable3d` with
	 *  its parameters, `name(param => value, …)`, of an import when written `external(alias), name(…)`. */
	function parseWhat3D(context:String):Attach3D {
		final externalAt = peekToken();
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "external")):
				advance();
				expect(TOpen);
				final alias = externalAlias();
				expect(TClosed);
				expect(TComma);
				final said = '$context: external($alias) is for a programmable3d of that file, external($alias), name(param => value); a model\'s file and a shape need none';
				// (a `model3d`'s file is a text with no word before it)
				switch (peek()) {
					case TIdentifier(next) if (!isKeyword(next, "external")):
					default: errorAtLine(externalAt.line, externalAt.col, said);
				}
				return switch (parseWhat3D(context)) {
					case A3Thing(name, args, _): A3Thing(name, args, alias);
					default: errorAtLine(externalAt.line, externalAt.col, said);
				}
			default:
		}
		final whatAt = peekToken();
		final expected = '$context: expected model("file"), a shape ($SHAPES_3D_SAID) or a programmable3d with its parameters, name(param => value) (of an import: external(alias), name(param => value))';
		final what = switch (peek()) {
			case TIdentifier(s):
				advance();
				s;
			default: errorAtLine(whatAt.line, whatAt.col, expected + ', got ' + peek());
		}
		if (!match(TOpen))
			errorAtLine(whatAt.line, whatAt.col, expected);
		if (isKeyword(what, "model")) {
			final file = parseStringOrReference();
			expect(TClosed);
			return A3Model(file, null);
		}
		final arity = SHAPES_3D.get(what.toLowerCase());
		if (arity != null) {
			final sizes:Array<ReferenceableValue> = [];
			final takes = '$context: ' + what.toLowerCase() + ' takes $arity ' + (arity == 1 ? "number" : "numbers") + ' ($SHAPES_3D_SAID)';
			for (i in 0...arity) {
				if (i > 0 && !match(TComma))
					errorAtLine(whatAt.line, whatAt.col, takes);
				sizes.push(parseFloatOrReference());
			}
			if (!match(TClosed))
				errorAtLine(whatAt.line, whatAt.col, takes);
			return A3Shape(what.toLowerCase(), sizes, null);
		}
		return A3Thing(what, parseArgs3D('$context $what'), null);
	}

	/** `param => value, …)`: the parameters given to another block, after its `(`. */
	function parseArgs3D(context:String):Map<String, ReferenceableValue> {
		final args = new Map<String, ReferenceableValue>();
		while (!match(TClosed)) {
			final argAt = peekToken();
			final arg = expectIdentifierOrString();
			if (args.exists(arg)) errorAtLine(argAt.line, argAt.col, '$context: $arg given twice');
			if (!match(TArrow))
				errorAtLine(argAt.line, argAt.col, '$context: a parameter is given as $arg => value');
			args.set(arg, isPaletteCallNext() ? parseColorOrReference() : parseAnything());
			eatComma();
		}
		return args;
	}

	/** `texture: drawn("name", w, h, …)` of the settings read last, for the line that reads them. */
	var drawn3D:Null<Drawn3D> = null;

	/** `blend:` names one of `BLENDS_3D`. */
	function checkBlend3D(what:String, args:Map<String, Array<ReferenceableValue>>, at:Token):Void {
		final blend = args.get("blend");
		if (blend == null) return;
		switch (blend[0]) {
			case RVString(name) if (BLENDS_3D.indexOf(name.toLowerCase()) < 0):
				errorAtLine(at.line, at.col, '$what: unknown blend "$name" (' + BLENDS_3D.join(", ") + ')');
			default:
		}
	}

	/** A setting of a 3D line that has another name now, by the line: the old word is refused with the new one. */
	public static final RENAMED_3D:Map<String, Map<String, String>> = [
		"pin" => ["near" => "fullSizeAt"],
		"beam" => ["near" => "fullSizeAt", "width" => "pixelWidth"],
		"camera" => ["unit" => "pathScale"],
	];

	/** A setting's word as it is written in the reference: they are read whatever their capitals. */
	static function shown3D(key:String):String {
		return switch (key) {
			case "fullsizeat": "fullSizeAt";
			case "pixelwidth": "pixelWidth";
			case "pathscale": "pathScale";
			default: key;
		}
	}

	/** The arguments of a setting line, after its `:`. `spec` gives each argument's kind: `n` a number,
	 *  `c` a colour, `s` a name, `b` yes or no, `2` two numbers, `v` three numbers, `V` three numbers in
	 *  brackets (`direction(x, y, z)`), `t` a texture (a file, or `drawn("name", w, h, …)` left in `drawn3D`).
	 *  `main` is the argument a first value with no name is (`fog: #9FC4E0, from: 40`). */
	function parseSettings3D(what:String, spec:Map<String, String>, main:Null<String>,
			allowNone:Bool):{args:Map<String, Array<ReferenceableValue>>, off:Bool} {
		final args = new Map<String, Array<ReferenceableValue>>();
		switch (peek()) {
			case TIdentifier(s) if (allowNone && isKeyword(s, "none")):
				advance();
				return {args: args, off: true};
			default:
		}
		final said = [for (k in spec.keys()) shown3D(k)];
		said.sort(Reflect.compare);
		final renamed = RENAMED_3D.get(what);
		var first = true;
		while (true) {
			final at = peekToken();
			final named = switch (peek()) {
				case TIdentifier(s):
					final kind = spec.get(s.toLowerCase());
					kind != null && (kind == "V" ? (tpos + 1 < tokens.length && tokens[tpos + 1].type.match(TOpen)) : isNamedParamNext());
				default: false;
			}
			if (!named && renamed != null)
				switch (peek()) {
					case TIdentifier(s) if (renamed.exists(s.toLowerCase()) && isNamedParamNext()):
						final next = renamed.get(s.toLowerCase());
						final now:String = next != null ? next : s;
						errorAtLine(at.line, at.col, what + ': ' + s + ': is now ' + now + ': (the same number, under a name that says what it is)');
					default:
				}
			var key:String;
			if (named) {
				key = expectIdentifierOrString().toLowerCase();
				if (spec.get(key) != "V") expect(TColon);
			} else if (first && main != null) {
				key = main;
			} else {
				key = errorAtLine(at.line, at.col, '$what: expected ' + said.join(", ") + (allowNone ? ", or none" : "") + ', got ' + peek());
			}
			if (args.exists(key)) errorAtLine(at.line, at.col, what + ': ' + shown3D(key) + ' given twice');
			inline function three():Array<ReferenceableValue> {
				final x = parseFloatOrReference();
				expect(TComma);
				final y = parseFloatOrReference();
				expect(TComma);
				return [x, y, parseFloatOrReference()];
			}
			args.set(key, switch (spec.get(key)) {
				case "c": [parseColorOrReference()];
				case "s":
					switch (peek()) {
						case TIdentifier(name):
							advance();
							[RVString(name)];
						default: [parseStringOrReference()];
					}
				case "v": three();
				case "b": [parseBoolOrReference()];
				case "2":
					final x = parseFloatOrReference();
					expect(TComma);
					[x, parseFloatOrReference()];
				case "t":
					switch (peek()) {
						case TIdentifier(word) if (isKeyword(word, "drawn")):
							// texture: drawn("ring", 64, 64, color => $team)
							advance();
							expect(TOpen);
							final name = expectIdentifierOrString();
							expect(TComma);
							final w = parseFloatOrReference();
							expect(TComma);
							final h = parseFloatOrReference();
							eatComma();
							drawn3D = {name: name, width: w, height: h, args: parseArgs3D('$what: drawn $name')};
							[];
						default: [parseStringOrReference()];
					}
				case "V":
					expect(TOpen);
					final v = three();
					expect(TClosed);
					v;
				default: [parseFloatOrReference()];
			});
			first = false;
			if (!match(TComma)) break;
		}
		return {args: args, off: false};
	}

	/** `sounds(…)` of a `programmable3d`, when a distance is not written: full volume within `near`
	 *  units of the camera, none past `far`. */
	public static inline final HEARD_NEAR_3D = 1.0;

	public static inline final HEARD_FAR_3D = 50.0;

	/** A `look`'s lines, each with what it takes. */
	public static final LOOK_3D:Map<String, {spec:Map<String, String>, main:Null<String>, none:Bool}> = [
		"sun" => {spec: ["direction" => "V", "color" => "c", "power" => "n"], main: null, none: true},
		"shadows" => {spec: ["size" => "n", "color" => "c", "power" => "n", "bias" => "n", "soft" => "n"], main: "size", none: true},
		"environment" => {spec: ["file" => "s", "power" => "n"], main: "file", none: true},
		"exposure" => {spec: ["value" => "n"], main: "value", none: true},
		"bloom" => {spec: ["amount" => "n"], main: "amount", none: true},
		"ambient" => {spec: ["color" => "c", "ground" => "c"], main: "color", none: false},
		"background" => {spec: ["color" => "c"], main: "color", none: false},
		"sky" => {spec: ["color" => "c", "horizon" => "c", "below" => "c", "glow" => "n"], main: "color", none: true},
		"fog" => {spec: ["color" => "c", "from" => "n", "to" => "n"], main: "color", none: true},
	];

	static inline final LOOK_3D_SAID = "sun, shadows, ambient, background, sky, fog, environment, exposure, bloom";

	/** A `camera`'s numbers, each with its kind. */
	public static final CAMERA_3D:Map<String, String> = [
		"rig" => "s", "fov" => "n", "near" => "n", "far" => "n", "height" => "n", "distance" => "n", "tilt" => "n", "turn" => "n", "ease" => "n",
		"spin" => "n", "ortho" => "n", "target" => "v", "position" => "v", "along" => "s", "pathscale" => "n", "face" => "b",
	];

	public static final CAMERA_RIGS_3D = ["fixed", "orbit", "follow", "eye"];

	/** The settings each rig of a `camera` reads, beside those every rig does (`CAMERA_ANY_RIG_3D`). */
	public static final CAMERA_RIG_READS_3D:Map<String, Array<String>> = [
		"fixed" => ["position", "target"],
		"orbit" => ["target", "distance", "tilt", "turn", "spin", "height"],
		"follow" => ["target", "distance", "tilt", "turn", "height", "face"],
		"eye" => ["target", "height", "tilt", "turn", "face"],
	];

	public static final CAMERA_ANY_RIG_3D = ["rig", "fov", "near", "far", "ease", "ortho", "along", "pathscale"];

	/**
		A `camera`'s settings that no rig the block can be reads are refused: `position` on an orbit
		was taken and did nothing. The rigs it can be are those its `rig:` lines write, and an orbit
		when none of them holds always (under a condition a setting may be another arm's rig's). A
		`rig:` from a parameter may be any, and nothing is refused.
	**/
	function checkCameraRig3D(def:Block3DDef):Void {
		final rigs:Array<String> = [];
		var always = false;
		for (line in def.statements) {
			switch (line.kind) {
				case S3Setting(_, args, _):
					final rig = args.get("rig");
					if (rig == null)
						continue;
					switch (rig[0]) {
						case RVString(name):
							final lower = name.toLowerCase();
							if (rigs.indexOf(lower) < 0)
								rigs.push(lower);
						default:
							return;
					}
					if (line.conditionals.match(NoConditional))
						always = true;
				default:
			}
		}
		if (!always && rigs.indexOf("orbit") < 0)
			rigs.unshift("orbit");
		for (line in def.statements) {
			switch (line.kind) {
				case S3Setting(_, args, _):
					for (key in args.keys()) {
						if (CAMERA_ANY_RIG_3D.indexOf(key) >= 0)
							continue;
						var read = false;
						for (r in rigs) {
							final reads = CAMERA_RIG_READS_3D.get(r);
							if (reads != null && reads.indexOf(key) >= 0)
								read = true;
						}
						if (read)
							continue;
						final of:Array<String> = [];
						for (r in CAMERA_RIGS_3D) {
							final reads = CAMERA_RIG_READS_3D.get(r);
							if (reads != null && reads.indexOf(key) >= 0)
								of.push(r);
						}
						final mine = rigs.length == 1 ? 'a rig that is ' + rigs[0] : 'the rigs this camera can be (' + rigs.join(", ") + ')';
						final first = CAMERA_RIG_READS_3D.get(rigs[0]);
						final reads = rigs.length == 1 && first != null ? '; ' + rigs[0] + ' reads ' + first.join(", ") : '';
						errorAtLine(line.line, 1, 'camera: ' + key + ' does nothing on ' + mine + ': it is read by ' + of.join(", ") + reads);
					}
				default:
			}
		}
	}

	/** The body of `#name look(…) { … }`, `#name camera(…) { … }` or `#name scene(…) { … }`, after its `{`. */
	function parseBlock3D(kind:Block3DKind, defs:ParametersDefinitions, order:Array<String>, line:Int):Block3DDef {
		final def:Block3DDef = {parameters: defs, paramOrder: order, statements: [], line: line};
		while (!match(TCurlyClosed)) {
			final cond = parseCondition3D(defs, def.statements);
			final keyAt = peekToken();
			inline function add(k:Statement3DKind) {
				def.statements.push({conditionals: cond, kind: k, line: keyAt.line});
			}
			switch (kind) {
				case B3Look:
					final key = switch (peek()) {
						case TIdentifier(s):
							advance();
							s.toLowerCase();
						default: error('expected a line of a look ($LOOK_3D_SAID), got ' + peek());
					}
					final lookLine = LOOK_3D.get(key);
					final known = lookLine != null ? lookLine : errorAtLine(keyAt.line, keyAt.col, 'unknown line "$key" in a look ($LOOK_3D_SAID)');
					expect(TColon);
					final read = parseSettings3D(key, known.spec, known.main, known.none);
					add(S3Setting(key, read.args, read.off));
				case B3Camera:
					final read = parseSettings3D("camera", CAMERA_3D, null, false);
					final rig = read.args.get("rig");
					if (rig != null) {
						switch (rig[0]) {
							case RVString(name) if (CAMERA_RIGS_3D.indexOf(name.toLowerCase()) < 0):
								errorAtLine(keyAt.line, keyAt.col, 'camera: unknown rig "$name" (' + CAMERA_RIGS_3D.join(", ") + ')');
							default:
						}
					}
					add(S3Setting("camera", read.args, false));
				case B3Scene:
					final settles = switch (peek()) {
						case TIdentifier(s) if ((isKeyword(s, "look") || isKeyword(s, "camera")) && isNamedParamNext()): s.toLowerCase();
						default: null;
					}
					if (settles != null) {
						advance();
						expect(TColon);
						final read = parseSettings3D(settles, ["name" => "s"], "name", true);
						add(S3Setting(settles, read.args, read.off));
					} else {
						// ground: plane(40, 40): a name for what is stood there (Scene3D.thing("ground"))
						var label:Null<String> = null;
						switch (peek()) {
							case TIdentifier(s) if (isNamedParamNext()):
								advance();
								expect(TColon);
								label = s;
							default:
						}
						var what = parseWhat3D("scene");
						var x:Null<ReferenceableValue> = null, y:Null<ReferenceableValue> = null, z:Null<ReferenceableValue> = null;
						var turn:Null<ReferenceableValue> = null, scale:Null<ReferenceableValue> = null;
						var alongPath:Null<ReferenceableValue> = null, unit:Null<ReferenceableValue> = null, face:Null<String> = null;
						if (match(TColon)) {
							x = parseFloatOrReference();
							expect(TComma);
							y = parseFloatOrReference();
							expect(TComma);
							z = parseFloatOrReference();
						}
						final optsSaid:Array<String> = [];
						while (match(TComma)) {
							final optAt = peekToken();
							final opt = expectIdentifierOrString().toLowerCase();
							expect(TColon);
							// each once: the later one does not quietly win
							if (optsSaid.indexOf(opt) >= 0)
								errorAtLine(optAt.line, optAt.col, 'scene: $opt given twice');
							optsSaid.push(opt);
							switch (opt) {
								case "turn": turn = parseFloatOrReference();
								case "scale": scale = parseFloatOrReference();
								case "along":
									alongPath = switch (peek()) {
										case TIdentifier(pathName):
											advance();
											RVString(pathName);
										default: parseStringOrReference();
									}
								case "pathscale": unit = parseFloatOrReference();
								case "unit": errorAtLine(optAt.line, optAt.col, 'scene: unit: is now pathScale: (the units of the world one unit of the path is)');
								case "face":
									face = switch (peek()) {
										case TIdentifier(word) if (isKeyword(word, "climb")):
											advance();
											"climb";
										default: parseBool() ? "yes" : null;
									}
								case "color":
									what = switch (what) {
										case A3Shape(shape, sizes, _): A3Shape(shape, sizes, parseColorOrReference());
										default: errorAtLine(optAt.line, optAt.col, "scene: color is a shape's; a model has its own, and a programmable3d a shader line");
									}
								default: errorAtLine(optAt.line, optAt.col,
										'scene: unknown "$opt" after a place (turn: degrees, scale: n, color: #RRGGBB for a shape, along: an animatedPath with pathScale: n and face: yes or climb)');
							}
						}
						if (alongPath == null && (unit != null || face != null))
							errorAtLine(keyAt.line, keyAt.col, "scene: pathScale and face go with along: (the animatedPath the thing goes along)");
						add(S3Place(label, what, x, y, z, turn, scale, alongPath != null ? {path: alongPath, pathScale: unit, face: face} : null));
						// a label names one thing (`scene.thing(label)`): two lines share one only when
						// no more than one of them ever holds
						final named = label;
						if (named != null) {
							final last = def.statements.length - 1;
							for (k in 0...last) {
								switch (def.statements[k].kind) {
									case S3Place(other, _, _, _, _, _, _, _) if (other == named
										&& !ConditionalArms.exclusiveLines([for (s in def.statements) s.conditionals], k, last, defs)):
										errorAtLine(keyAt.line, keyAt.col,
											'scene: label "$named" is also the label of line ' + def.statements[k].line
											+ ', and both lines can hold: a label names one thing, so two lines share one only as arms of one @()/@else chain, or under one parameter tested for two values');
									default:
								}
							}
						}
					}
			}
			eatSemicolon();
		}
		if (kind == B3Camera)
			checkCameraRig3D(def);
		return def;
	}

	/** A `particles3d`'s numbers, each with how many it takes. */
	public static final PARTICLES_3D:Map<String, Int> = [
		"count" => 1, "maxlife" => 1, "liferandom" => 1, "size" => 1, "sizerandom" => 1, "speed" => 1, "speedrandom" => 1, "drag" => 1,
		"fadein" => 1, "fadeout" => 1, "fadepower" => 1, "emitsync" => 1, "emitdelay" => 1, "rotationinitial" => 1, "rotationspeed" => 1,
		"rotationspeedrandom" => 1, "gravity" => 3, "direction" => 3,
	];

	/** Where a `particles3d`'s pieces are born, each with the fewest and the most numbers it takes. */
	public static final EMIT_3D:Map<String, Array<Int>> = ["point" => [0, 0], "sphere" => [1, 1], "cone" => [1, 2], "box" => [3, 3], "ring" => [1, 1]];

	static inline final EMIT_3D_SAID = "point, sphere(r), cone(degrees[, r]), box(x, y, z), ring(r)";

	static inline final PARTICLES_3D_SAID = "count, loop, relative, maxLife, lifeRandom, size, sizeRandom, sizeCurve, speed, speedRandom, velocityCurve, drag, direction, gravity, emit, emitSync, emitDelay, fadeIn, fadeOut, fadePower, rotationInitial, rotationSpeed, rotationSpeedRandom, colorStops, tiles, blendMode, fog";

	/** The body of `#name particles3d { … }`, after its `{`. */
	function parseParticles3D(line:Int):Particles3DDef {
		final def:Particles3DDef = {
			values: new Map(),
			emit: "point",
			loop: true,
			relative: true,
			tiles: [],
			blendMode: null,
			colorStops: null,
			sizeCurve: null,
			velocityCurve: null,
			fog: true,
			line: line,
		};
		final seen:Array<String> = [];
		while (!match(TCurlyClosed)) {
			final keyAt = peekToken();
			final key = switch (peek()) {
				case TIdentifier(s):
					advance();
					s.toLowerCase();
				default: error('expected a line of a particles3d ($PARTICLES_3D_SAID), got ' + peek());
			}
			expect(TColon);
			if (seen.indexOf(key) >= 0) errorAtLine(keyAt.line, keyAt.col, 'particles3d: $key given twice');
			seen.push(key);
			final arity = PARTICLES_3D.get(key);
			if (arity != null) {
				final values:Array<ReferenceableValue> = [];
				for (i in 0...arity) {
					if (i > 0 && !match(TComma))
						errorAtLine(keyAt.line, keyAt.col, 'particles3d: $key takes three numbers, x, y, z');
					values.push(parseFloatOrReference());
				}
				def.values.set(key, values);
			} else switch (key) {
				case "loop": def.loop = parseBool();
				case "relative": def.relative = parseBool();
				case "fog": def.fog = parseBool();
				case "tiles": def.tiles = parseTileSources();
				case "blendmode":
					final bm = tryParseBlendMode();
					if (bm == null) errorAtLine(keyAt.line, keyAt.col, "particles3d: unknown blend mode");
					def.blendMode = bm;
				case "colorstops": def.colorStops = parseColorStops();
				case "sizecurve": def.sizeCurve = parseCurveNameOrEasing();
				case "velocitycurve": def.velocityCurve = parseCurveNameOrEasing();
				case "emit":
					final shapeAt = peekToken();
					final shape = expectIdentifierOrString().toLowerCase();
					final emitTakes = EMIT_3D.get(shape);
					final takes:Array<Int> = emitTakes != null ? emitTakes : errorAtLine(shapeAt.line, shapeAt.col, 'particles3d: unknown emit "$shape" ($EMIT_3D_SAID)');
					final numbers:Array<ReferenceableValue> = [];
					if (match(TOpen)) {
						while (!match(TClosed)) {
							if (numbers.length > 0) expect(TComma);
							numbers.push(parseFloatOrReference());
						}
					}
					if (numbers.length < takes[0] || numbers.length > takes[1])
						errorAtLine(shapeAt.line, shapeAt.col, 'particles3d: emit $shape with ' + numbers.length + ' numbers ($EMIT_3D_SAID)');
					def.emit = shape;
					def.values.set("emit", numbers);
				case "forcefields" | "bounds" | "subemitters" | "attachto" | "spawncurve" | "animfile" | "animselector" | "rotateauto" | "forwardangle" |
					"gravityangle" | "speedincrease" | "externallydriven" | "shutdown" | "animationrepeat" | "onbounce" | "ondeath":
					errorAtLine(keyAt.line, keyAt.col, 'particles3d: "$key" is a 2D particles line that 3D pieces do not have yet ($PARTICLES_3D_SAID)');
				default:
					errorAtLine(keyAt.line, keyAt.col, 'unknown line "$key" in a particles3d ($PARTICLES_3D_SAID)');
			}
			if (!match(TComma)) eatSemicolon();
		}
		return def;
	}

	// ===================== Parameter Definitions =====================

	function parseDefines():{defs:ParametersDefinitions, order:Array<String>} {
		var defines:ParametersDefinitions = new Map();
		var order:Array<String> = [];
		if (match(TClosed)) return {defs: defines, order: order};
		while (true) {
			final first = tpos;
			final def = parseDefine();
			final doc = itemDoc(first, tpos - 1);
			if (doc != null) def.doc = doc;
			if (defines.exists(def.name)) error('parameter ' + def.name + ' already defined');
			defines.set(def.name, def);
			order.push(def.name);
			if (match(TClosed)) return {defs: defines, order: order};
			expect(TComma);
		}
	}

	function parseDefine():Definition {
		final paramName = expectIdentifierOrString();
		if (implicitRefs.indexOf(paramName) >= 0)
			error('$$' + paramName + ' is a reserved name and cannot be used as a parameter');
		// Shorthand: name="default" (string type with default)
		if (match(TEquals)) {
			switch (peek()) {
				case TQuotedString(s):
					advance();
					return {name: paramName, type: PPTString, defaultValue: StringValue(s)};
				default:
			}
		}
		if (!match(TColon)) {
			return {name: paramName, type: PPTString, defaultValue: StringValue("")};
		}
		// Parse type
		final def:Definition = {name: paramName, type: PPTInt, defaultValue: null};
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "hexdirection")):
				advance();
				def.type = PPTHexDirection;
			case TIdentifier(s) if (isKeyword(s, "griddirection")):
				advance();
				def.type = PPTGridDirection;
			case TIdentifier(s) if (isKeyword(s, "int")):
				advance();
				def.type = PPTInt;
			case TIdentifier(s) if (isKeyword(s, "float")):
				advance();
				def.type = PPTFloat;
			case TIdentifier(s) if (isKeyword(s, "uint")):
				advance();
				def.type = PPTUnsignedInt;
			case TIdentifier(s) if (isKeyword(s, "bool")):
				advance();
				def.type = PPTBool;
			case TIdentifier(s) if (isKeyword(s, "string")):
				advance();
				def.type = PPTString;
				def.defaultValue = StringValue("");
			case TIdentifier(s) if (isKeyword(s, "color")):
				advance();
				def.type = PPTColor;
			case TIdentifier(s) if (isKeyword(s, "array")):
				advance();
				def.type = PPTArray;
			case TIdentifier(s) if (isKeyword(s, "tile")):
				advance();
				def.type = PPTTile;
			case TIdentifier(s) if (isKeyword(s, "flags")):
				advance();
				expect(TOpen);
				final bits = parseInteger();
				expect(TClosed);
				def.type = PPTFlags(bits);
			case TBracketOpen:
				advance();
				var enumNames:Array<String> = [];
				final choiceAt:Array<Int> = []; // the token of each choice, for its `///` doc
				var lastWasComma = true; // start true to allow first value
				while (true) {
					switch (peek()) {
						case TBracketClosed:
							advance();
							break;
						case TComma:
							if (lastWasComma) error("double comma in enum definition");
							advance();
							lastWasComma = true;
						case TIdentifier(s):
							choiceAt.push(tpos);
							advance();
							if (enumNames.indexOf(s) >= 0) error('enum value "$s" already defined');
							enumNames.push(s);
							lastWasComma = false;
						case TQuotedString(s):
							choiceAt.push(tpos);
							advance();
							if (enumNames.indexOf(s) >= 0) error('enum value "$s" already defined');
							enumNames.push(s);
							lastWasComma = false;
						case TInteger(s) | TFloat(s):
							choiceAt.push(tpos);
							advance();
							if (enumNames.indexOf(s) >= 0) error('enum value "$s" already defined');
							enumNames.push(s);
							lastWasComma = false;
						default:
							error('unexpected token in enum definition: ' + peek());
					}
				}
				def.type = PPTEnum(enumNames);
				for (i in 0...enumNames.length) {
					final doc = itemDoc(choiceAt[i], choiceAt[i]);
					if (doc == null) continue;
					var choiceDocs = def.choiceDocs;
					if (choiceDocs == null) {
						choiceDocs = new Map();
						def.choiceDocs = choiceDocs;
					}
					choiceDocs.set(enumNames[i], doc);
				}
			case TInteger(_) | TMinus:
				// Range: from..to
				final from = parseInteger();
				expect(TDoubleDot);
				final to = parseInteger();
				def.type = PPTRange(from, to);
			default:
				error('unknown parameter type: ' + peek());
		}
		// Default value
		parseDefaultParameterValue(def);
		return def;
	}

	function parseDefaultParameterValue(param:Definition):Void {
		if (!match(TEquals)) return;
		switch (param.type) {
			case PPTTile:
				error('tile parameter "' + param.name + '" cannot have a default value');
			case PPTColor:
				final c = tryParseColor();
				if (c != null) { param.defaultValue = Value(c); return; }
				param.defaultValue = Value(parseInteger());
			case PPTArray:
				param.defaultValue = ArrayString(parseStringArray());
			default:
				var s:Null<String> = null;
				// What the number was written as: a fraction is no integer's default, a hex number is a
				// float's number (parseFloat reads "0x10" as 0 on JS)
				var fraction = false;
				var hex = false;
				switch (peek()) {
					case TIdentifier(str):
						advance();
						s = str;
					case TQuotedString(str):
						advance();
						s = str;
					// Number tokens keep their `_` digit separators; strip them as stringToInt/stringToFloat do.
					case THexInteger(str):
						advance();
						s = '0x' + str.split("_").join("");
						hex = true;
					case TMinus:
						advance();
						switch (peek()) {
							case TInteger(n):
								advance();
								s = '-' + n.split("_").join("");
							case TFloat(n):
								advance();
								s = '-' + n.split("_").join("");
								fraction = true;
							default: error("expected number after minus");
						}
					case TInteger(n):
						advance();
						s = n.split("_").join("");
					case TFloat(n):
						advance();
						s = n.split("_").join("");
						fraction = true;
					default:
						error('unexpected default value: ' + peek());
				}
				if (s == null) error('unexpected default value: ' + peek());
				final _s:String = s ?? "";
				switch (param.type) {
					case PPTInt | PPTUnsignedInt | PPTRange(_, _) | PPTHexDirection | PPTGridDirection | PPTFlags(_) if (fraction):
						error('parameter "' + param.name + '" takes an integer: its default $_s is not one');
					case PPTFloat if (hex):
						param.defaultValue = ValueF(int32(_s));
						return;
					default:
				}
				param.defaultValue = dynamicValueToIndex(param.name, param.type, _s);
		}
	}

	function dynamicValueToIndex(name:String, type:DefinitionType, value:String):ResolvedIndexParameters {
		return switch (type) {
			case PPTEnum(values):
				if (!values.contains(value)) error('enum "$name" does not contain value "$value"');
				Index(values.indexOf(value), value);
			case PPTRange(from, to):
				// A default within the range, as every value given later (DEC-4)
				final n = int32(value);
				if (n < from || n > to) error('default $n of "$name" is outside its range $from..$to');
				Value(n);
			case PPTInt:
				Value(int32(value));
			case PPTUnsignedInt:
				final n = int32(value);
				if (n < 0) error('default $n of "$name" is below 0, and a uint is not');
				Value(n);
			case PPTFloat:
				final f = Std.parseFloat(value);
				if (Math.isNaN(f)) error('expected float for default');
				ValueF(f);
			case PPTBool:
				switch (value.toLowerCase()) {
					case "true" | "yes" | "1": Value(1);
					case "false" | "no" | "0": Value(0);
					default: error('invalid bool default: $value'); Value(0);
				}
			case PPTString: StringValue(value);
			case PPTColor:
				final c = tryStringToColor(value);
				if (c != null) Value(c) else Value(int32(value));
			case PPTHexDirection | PPTGridDirection:
				Value(int32(value));
			case PPTFlags(bits):
				Flag(int32(value));
			case PPTArray:
				error('array default requires bracket syntax: [val1, val2, ...]');
			case PPTTile:
				TileSourceValue(TSFile(RVString(value)));
		}
	}

	function parseStringArray():Array<String> {
		expect(TBracketOpen);
		var arr:Array<String> = [];
		while (!match(TBracketClosed)) {
			if (arr.length > 0) expect(TComma);
			switch (peek()) {
				case TInteger(n) | TFloat(n):
					advance();
					arr.push(n);
				default:
					arr.push(expectIdentifierOrString());
			}
		}
		return arr;
	}

	// ===================== Conditional Parsing =====================

	// Reject enum members that don't exist in the parameter's declared enum (typos).
	// Multi-value [a,b] and pipe @switch arms build CoEnums from raw lexemes; without this
	// an unknown name silently diverges — codegen matches enum index 0, builder never matches.
	// String params accept any value; loop vars (no def) have no type to validate against.
	/** An operand of a comparison or a range of `paramName` (`>=`, `<`, `a..b`): its parameter holds a
	 *  number (an enum its value's index; a loop variable, untyped, may), and the operand is a number or a
	 *  `$reference`, or for an enum one of its names, which stands for that name's index. */
	function numericOperand(paramName:String, defs:ParametersDefinitions, what:String, rv:Null<ReferenceableValue>):Null<ReferenceableValue> {
		final def = defs.get(paramName);
		final names:Null<Array<String>> = def == null ? null : switch (def.type) {
			case PPTEnum(values): values;
			case PPTInt | PPTUnsignedInt | PPTRange(_, _) | PPTFloat | PPTFlags(_) | PPTHexDirection | PPTGridDirection | PPTColor: null;
			default: error('$what needs a numeric or enum parameter: "$paramName" is ' + definitionTypeName(def.type));
		}
		if (rv == null)
			return null;
		return switch (rv) {
			case RVString(s) if (names != null && names.contains(s)): RVInteger(names.indexOf(s));
			case RVString(s) if (names != null): error('$what of "$paramName": "$s" is not one of its values (' + names.join(", ") + '), a number or a $$reference');
			case RVString(s): error('$what of "$paramName": "$s" is not a number or a $$reference');
			default: rv;
		}
	}

	/** `bit[n]` tests an integer: a parameter whose value is one (a loop variable, untyped, may be). */
	function checkBitTest(paramName:String, defs:ParametersDefinitions):Void {
		final def = defs.get(paramName);
		if (def != null)
			switch (def.type) {
				case PPTInt | PPTUnsignedInt | PPTRange(_, _) | PPTFlags(_) | PPTHexDirection | PPTGridDirection:
				default:
					error('bit[] tests an integer parameter: "$paramName" is ' + definitionTypeName(def.type));
			}
	}

	function validateConditionalEnumValues(paramName:String, defs:ParametersDefinitions, values:Array<String>):Void {
		final def = defs.get(paramName);
		if (def == null) return;
		switch (def.type) {
			case PPTEnum(members):
				for (v in values)
					if (!members.contains(v))
						error('conditional value "$v" is not a valid value for enum parameter "$paramName", expected one of: ' + members.join(", "));
			default:
		}
	}

	// A condition that is an expression of loop variables and numbers (`@($b % 2 == 0)`,
	// `@($c * 2 + 1 > 9)`, `@($i == 2)`): one starting with a number, or with a `$name` followed by
	// arithmetic or `==`. `$x != v`, `$x > v` and the rest stay the plain tests they were.
	function conditionIsExpression():Bool {
		return switch (peek()) {
			case TInteger(_) | TFloat(_): true;
			case TReference(_) if (tpos + 1 < tokens.length):
				switch (tokens[tpos + 1].type) {
					case TStar | TSlash | TPercent | TPlus | TMinus | TDoubleEquals: true;
					case TIdentifier(s) if (isKeyword(s, "div")): true;
					default: false;
				}
			default: false;
		}
	}

	static function testedTwice(key:String):String {
		return 'loop variable "$key" is tested twice in one condition: a condition takes one expression per loop variable (@($$$key % 6 == 0) for "every second and every third")';
	}

	static final conditionExpressionUses = 'A condition that is an expression compares loop variables and numbers, with + - * / % div and parentheses, and is worked out once as each iteration is built: @($$b % 2 == 0), @($$c * 2 + 1 > 9)';

	// The expression of a condition: a comparison at the top, loop variables and numbers on each side.
	// Its key is its first loop variable. A parameter is refused: the condition is worked out as the
	// iteration is built, and a parameter can change after.
	function checkConditionExpression(expr:ReferenceableValue, at:Token, defs:ParametersDefinitions):String {
		final shown = '@(' + indexText(expr) + ')';
		final sides = switch expr {
			case EBinop(OpEq | OpNotEq | OpLess | OpGreater | OpLessEq | OpGreaterEq, a, b): [a, b];
			default:
				errorAtLine(at.line, at.col, '$shown: a condition that is an expression compares two sides with ==, !=, <, >, <= or >=. ' + conditionExpressionUses);
				[];
		};
		final vars:Array<String> = [];
		for (side in sides)
			walkConditionExpression(side, shown, at, defs, vars);
		if (vars.length == 0)
			errorAtLine(at.line, at.col, '$shown uses no loop variable, so it is the same for every element. ' + conditionExpressionUses);
		return vars[0];
	}

	// A method, not a local function: one that calls itself fails null safety on a compilation
	// server's second compile (test/compile-server/twice.sh).
	function walkConditionExpression(rv:ReferenceableValue, shown:String, at:Token, defs:ParametersDefinitions, vars:Array<String>):Void {
		switch rv {
			case RVInteger(_) | RVFloat(_):
			case RVParenthesis(e) | EUnaryOp(_, e):
				walkConditionExpression(e, shown, at, defs, vars);
			case EBinop(OpAdd | OpSub | OpMul | OpDiv | OpIntegerDiv | OpMod, a, b):
				walkConditionExpression(a, shown, at, defs, vars);
				walkConditionExpression(b, shown, at, defs, vars);
			case RVReference(v):
				if (defs.exists(v))
					errorAtLine(at.line, at.col, '$shown: $$$v is a parameter, and a condition that is an expression takes only loop variables and numbers: it is worked out as each iteration is built, and a parameter can change after. Test a parameter on its own: @($v >= 3), @($v => [a, b])');
				if (activeFinalNames != null && activeFinalNames.contains(v))
					errorAtLine(at.line, at.col, '$shown: $$$v is a @final, and a condition that is an expression takes only loop variables and numbers. ' + conditionExpressionUses);
				if (scopeVars == null || !scopeVars.contains(v))
					errorAtLine(at.line, at.col, '$shown: $$$v is no loop variable here. ' + conditionExpressionUses);
				if (vars.indexOf(v) < 0) vars.push(v);
			default:
				errorAtLine(at.line, at.col, '$shown: ' + indexText(rv) + ' cannot be part of it. ' + conditionExpressionUses);
		}
	}

	function parseConditionalParameters(defs:ParametersDefinitions):Map<String, ConditionalValues> {
		var result:Map<String, ConditionalValues> = new Map();
		while (true) {
			if (match(TClosed)) {
				// Empty would be always true for @()/@all(), never true for @any().
				if (!result.keys().hasNext()) error("empty conditional — list at least one condition, e.g. @(param=>value)");
				return result;
			}
			if (result.keys().hasNext()) expect(TComma);

			if (conditionIsExpression()) {
				final at = peekToken();
				final expr = parseAnything();
				final key = checkConditionExpression(expr, at, defs);
				if (result.exists(key))
					errorAtLine(at.line, at.col, testedTwice(key));
				result.set(key, CoTrue(expr));
				continue;
			}

			final paramName = switch (peek()) {
				case TReference(s):
					advance();
					s;
				default:
					expectIdentifierOrString();
			};

			// Validate parameter — accept both programmable params and repeatable loop vars
			if (!defs.exists(paramName) && (scopeVars == null || !scopeVars.contains(paramName)))
				error('conditional parameter "$paramName" does not have definition');
			// @final constants have no runtime value slot — matchSingleCondition (runtime) has
			// no ExpressionAlias case and codegen's condMapToExpr emits a reference to a
			// non-existent field. Reject at parse time with a clear, actionable message.
			if (activeFinalNames != null && activeFinalNames.contains(paramName))
				error('conditional key "$paramName" is a @final constant — @final cannot be used as a conditional key (no runtime value slot). Use a programmable parameter instead.');
			if (result.exists(paramName)) {
				switch result.get(paramName) {
					case CoTrue(_): error(testedTwice(paramName));
					default:
				}
				error('conditional parameter "$paramName" already defined');
			}

			// Check for comparison operators
			switch (peek()) {
				case TGreaterEquals:
					advance();
					final val = numericOperand(paramName, defs, ">=", parseAnything());
					result.set(paramName, CoRange(val, null, false, false));
				case TLessEquals:
					advance();
					final val = numericOperand(paramName, defs, "<=", parseAnything());
					result.set(paramName, CoRange(null, val, false, false));
				case TGreaterThan:
					advance();
					final val = numericOperand(paramName, defs, ">", parseAnything());
					result.set(paramName, CoRange(val, null, true, false));
				case TLessThan:
					advance();
					final val = numericOperand(paramName, defs, "<", parseAnything());
					result.set(paramName, CoRange(null, val, false, true));
				case TNotEquals:
					advance();
					// Negated match
					switch (peek()) {
						case TBracketOpen:
							advance();
							var enums:Array<String> = [];
							while (!match(TBracketClosed)) {
								if (enums.length > 0) eatComma();
								enums.push(parseConditionalValue());
							}
							result.set(paramName, CoNot(makeBracketMultiValue(paramName, defs, enums)));
						default:
							final val = parseConditionalValue();
							validateConditionalEnumValues(paramName, defs, [val]);
							final paramDef = defs.get(paramName);
							final cv = paramDef != null ? stringToConditional(val, paramDef.type) : stringToConditionalGeneric(val);
							result.set(paramName, CoNot(cv));
					}
				case TArrow:
					advance();
					// Match
					switch (peek()) {
						case TStar:
							advance();
							result.set(paramName, CoAny);
						case TBracketOpen:
							advance();
							var enums:Array<String> = [];
							while (!match(TBracketClosed)) {
								if (enums.length > 0) eatComma();
								enums.push(parseConditionalValue());
							}
							result.set(paramName, makeBracketMultiValue(paramName, defs, enums));
						case TExclamation:
							// Backward compat: @(param => !value) negate syntax
							advance();
							final val = parseConditionalValue();
							validateConditionalEnumValues(paramName, defs, [val]);
							final paramDef = defs.get(paramName);
							final cv = paramDef != null ? stringToConditional(val, paramDef.type) : stringToConditionalGeneric(val);
							result.set(paramName, CoNot(cv));
						default:
							// Check for backward compat keywords
							switch (peek()) {
								case TIdentifier(s) if (isKeyword(s, "greaterthanorequal")):
									advance();
									final val = numericOperand(paramName, defs, ">=", parseAnything());
									result.set(paramName, CoRange(val, null, false, false));
								case TIdentifier(s) if (isKeyword(s, "lessthanorequal")):
									advance();
									final val = numericOperand(paramName, defs, "<=", parseAnything());
									result.set(paramName, CoRange(null, val, false, false));
								case TIdentifier(s) if (isKeyword(s, "bit")):
									advance();
									checkBitTest(paramName, defs);
									expect(TBracketOpen);
									final bitIndex = parseInteger();
									expect(TBracketClosed);
									result.set(paramName, CoFlag(1 << bitIndex));
								case TIdentifier(s) if (isKeyword(s, "between")):
									advance();
									final from = numericOperand(paramName, defs, "a range", parseAnything());
									expect(TDoubleDot);
									final to = numericOperand(paramName, defs, "a range", parseAnything());
									result.set(paramName, CoRange(from, to, false, false));
								default:
									// Could be a range: from..to
									final val = parseAnything();
									// Check for range
									if (match(TDoubleDot)) {
										final to = numericOperand(paramName, defs, "a range", parseAnything());
										result.set(paramName, CoRange(numericOperand(paramName, defs, "a range", val), to, false, false));
									} else {
										final valStr = rvToCondString(val);
										validateConditionalEnumValues(paramName, defs, [valStr]);
										final paramDef = defs.get(paramName);
										if (paramDef != null) {
											final cv = stringToConditional(valStr, paramDef.type);
											result.set(paramName, cv);
										} else {
											final cv2 = stringToConditionalGeneric(valStr);
											result.set(paramName, cv2);
										}
									}
							}
					}
				default:
					error('expected =>, !=, >=, <=, > or < after parameter name');
			}
		}
	}

	function parseConditionalValue():String {
		switch (peek()) {
			case TMinus:
				advance();
				switch (peek()) {
					case TInteger(n):
						advance();
						return '-$n';
					case TFloat(n):
						advance();
						return '-$n';
					default:
						return error("expected number after minus");
				}
			case TInteger(n) | TFloat(n):
				advance();
				return n;
			case THexInteger(n):
				advance();
				return '0x$n';
			case TIdentifier(s):
				advance();
				return s;
			case TQuotedString(s):
				advance();
				return s;
			default:
				return error('expected conditional value, got ' + peek());
		}
	}

	function stringToConditional(val:String, type:DefinitionType):ConditionalValues {
		return switch (type) {
			case PPTEnum(values):
				if (values.contains(val))
					CoIndex(values.indexOf(val), val);
				else
					CoStringValue(val);
			case PPTBool:
				switch (val.toLowerCase()) {
					case "true" | "yes" | "1": CoValue(1);
					case "false" | "no" | "0": CoValue(0);
					// A non-boolean string previously fell to CoStringValue: the builder
					// silently never matched (Std.string(0/1) != "maybe") and codegen emitted
					// `_field == "maybe"` over an Int field (Int == String compile error that
					// broke the whole @:manim build). Reject at parse time, parallel to the
					// PPTFloat guard.
					default: error('non-boolean conditional value "$val" for a bool parameter — use true/false (or yes/no, 1/0)');
				}
			case PPTInt | PPTUnsignedInt | PPTRange(_, _) | PPTHexDirection | PPTGridDirection:
				// Numeric param types only match numeric conditional values. A non-numeric
				// string previously fell to CoStringValue: the builder silently never matched
				// and codegen emitted `_field == "foo"` over an Int field (Int == String
				// compile error). Reject at parse time, parallel to the PPTFloat/PPTBool guards.
				final n = Std.parseInt(val);
				if (n != null) CoValue(n) else
					error('non-numeric conditional value "$val" for a numeric parameter — int/uint/range/direction parameters only match numeric values, not strings');
			case PPTFlags(bits):
				// Flags only match numeric values or bit[N] tests. A non-numeric
				// string previously fell to CoStringValue: the builder silently
				// never matched and codegen emitted `_field == "foo"` over an Int
				// field (compile error). Reject at parse time, parallel to the
				// PPTFloat/PPTBool/PPTInt guards.
				final n = Std.parseInt(val);
				if (n != null) CoFlag(n) else
					error('non-numeric conditional value "$val" for a flags parameter — flags parameters only match numeric values or bit[N] tests');
			case PPTColor:
				final c = tryStringToColor(val);
				if (c != null) CoValue(c) else CoValue(int32(val));
			case PPTString:
				// String params always compare as strings. Without this, an
				// integer-parseable value (e.g. `@(version => 2)`) fell into the
				// `default` Std.parseInt branch and produced CoValue(int): the
				// builder then threw 'invalid param types' against a StringValue and
				// codegen emitted `String == Int` (compile error).
				CoStringValue(val);
			case PPTFloat:
				// Equality conditionals (=> / !=) are unsupported for float params —
				// float equality is unreliable and the builder/codegen backends
				// diverge (builder throws, codegen silently matches). Comparisons
				// (>=, <=, >, <) and ranges (a..b) do not route through here and
				// remain supported. Consistent with @switch rejecting float params.
				error('float parameters do not support equality conditionals (=> / !=) — float equality is unreliable; use a comparison (>=, <=, >, <) or a range (a..b) instead');
			default:
				final n = Std.parseInt(val);
				if (n != null) CoValue(n) else CoStringValue(val);
		}
	}

	/** Converts a string value to ConditionalValues without type info (for loop vars). Tries integer first. */
	function stringToConditionalGeneric(val:String):ConditionalValues {
		final n = Std.parseInt(val);
		return if (n != null) CoValue(n) else CoStringValue(val);
	}

	/**
	 * Builds a type-aware multi-value conditional from a parsed bracket list `[a, b, ...]`,
	 * mirroring the single-value routing: enum params keep raw-string CoEnums (codegen's
	 * enumValueToIndex maps each name to its index, builder matches Index/StringValue as-is),
	 * while every other discrete type — string, int/uint, color, bool, flags, and loop vars
	 * with no definition — routes each value through stringToConditional and ORs them via
	 * CoAnyOf. Without this, bracket conditionals diverge between builder and codegen: bool
	 * never matches at runtime, int collapses to `== 0` in codegen, and string CoEnums fails
	 * to compile in codegen (`String == 0`).
	 */
	function makeBracketMultiValue(paramName:String, defs:ParametersDefinitions, values:Array<String>):ConditionalValues {
		validateConditionalEnumValues(paramName, defs, values);
		final paramDef = defs.get(paramName);
		if (paramDef == null)
			return CoAnyOf([for (v in values) stringToConditionalGeneric(v)]);
		return switch (paramDef.type) {
			case PPTEnum(_): CoEnums(values);
			default: CoAnyOf([for (v in values) stringToConditional(v, paramDef.type)]);
		}
	}

	/** Converts a simple ReferenceableValue back to a string for stringToConditional fallback. */
	function rvToCondString(rv:ReferenceableValue):String {
		return switch rv {
			case RVInteger(i): Std.string(i);
			case RVFloat(f): Std.string(f);
			case RVString(s): s;
			default: error('expected simple value for conditional, got $rv');
		}
	}

	// ===================== Blend Mode =====================

	function tryParseBlendMode():Null<MacroBlendMode> {
		switch (peek()) {
			case TIdentifier(s):
				final bm = MacroBlendModes.fromName(s);
				if (bm != null) { advance(); return bm; }
				return null;
			default: return null;
		}
	}

	// ===================== HAlign / VAlign =====================

	function parseHAlign():Null<HorizontalAlign> {
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "left")): advance(); return Left;
			case TIdentifier(s) if (isKeyword(s, "right")): advance(); return Right;
			case TIdentifier(s) if (isKeyword(s, "center")): advance(); return Center;
			default: return null;
		}
	}

	function parseVAlign():Null<VerticalAlign> {
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "top")): advance(); return Top;
			case TIdentifier(s) if (isKeyword(s, "bottom")): advance(); return Bottom;
			case TIdentifier(s) if (isKeyword(s, "center")): advance(); return Center;
			default: return null;
		}
	}

	// ===================== Filter =====================

	@:nullSafety(Off)
	function parseFilter():FilterType {
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "none")):
				advance();
				return FilterNone;
			case TIdentifier(s) if (isKeyword(s, "group")):
				advance();
				expect(TOpen);
				var filters:Array<FilterType> = [];
				while (!match(TClosed)) {
					if (filters.length > 0) eatComma();
					filters.push(parseFilter());
				}
				return FilterGroup(filters);
			case TIdentifier(s) if (isKeyword(s, "outline")):
				advance();
				expect(TOpen);
				if (isNamedParamNext()) {
					final results = parseOptionalParams([
						ParseFloatOrReference("size"),
						ParseCustom("color", parseColorOrReference),
					]);
					return FilterOutline(
						cast results.get("size") ?? RVFloat(1.),
						cast results.get("color") ?? RVInteger(0xFF000000)
					);
				}
				final size = parseFloatOrReference();
				expect(TComma);
				final color = parseColorOrReference();
				expect(TClosed);
				return FilterOutline(size, color);
			case TIdentifier(s) if (isKeyword(s, "saturate")):
				advance();
				expect(TOpen);
				if (isNamedParamNext()) {
					final results = parseOptionalParams([
						ParseFloatOrReference("value"),
					]);
					return FilterSaturate(cast results.get("value") ?? RVFloat(1.));
				}
				final value = parseFloatOrReference();
				expect(TClosed);
				return FilterSaturate(value);
			case TIdentifier(s) if (isKeyword(s, "brightness")):
				advance();
				expect(TOpen);
				if (isNamedParamNext()) {
					final results = parseOptionalParams([
						ParseFloatOrReference("value"),
					]);
					return FilterBrightness(cast results.get("value") ?? RVFloat(1.));
				}
				final value = parseFloatOrReference();
				expect(TClosed);
				return FilterBrightness(value);
			case TIdentifier(s) if (isKeyword(s, "grayscale")):
				advance();
				expect(TOpen);
				if (isNamedParamNext()) {
					final results = parseOptionalParams([
						ParseFloatOrReference("value"),
					]);
					return FilterGrayscale(cast results.get("value") ?? RVFloat(1.));
				}
				final value = parseFloatOrReference();
				expect(TClosed);
				return FilterGrayscale(value);
			case TIdentifier(s) if (isKeyword(s, "hue")):
				advance();
				expect(TOpen);
				if (isNamedParamNext()) {
					final results = parseOptionalParams([
						ParseFloatOrReference("value"),
					]);
					return FilterHue(cast results.get("value") ?? RVFloat(0.));
				}
				final value = parseFloatOrReference();
				expect(TClosed);
				return FilterHue(value);
			case TIdentifier(s) if (isKeyword(s, "blur")):
				advance();
				expect(TOpen);
				if (isNamedParamNext()) {
					final results = parseOptionalParams([
						ParseFloatOrReference("radius"),
						ParseFloatOrReference("gain"),
						ParseFloatOrReference("quality"),
						ParseFloatOrReference("linear"),
					]);
					return FilterBlur(
						cast results.get("radius") ?? RVFloat(1.),
						cast results.get("gain") ?? RVFloat(1.),
						cast results.get("quality") ?? RVFloat(1.),
						cast results.get("linear") ?? RVFloat(0.)
					);
				}
				final radius = parseFloatOrReference();
				expect(TComma);
				final gain = parseFloatOrReference();
				var quality = RVFloat(1.);
				var linear = RVFloat(0.);
				if (match(TComma)) {
					quality = parseFloatOrReference();
					if (match(TComma)) linear = parseFloatOrReference();
				}
				expect(TClosed);
				return FilterBlur(radius, gain, quality, linear);
			case TIdentifier(s) if (isKeyword(s, "glow")):
				advance();
				expect(TOpen);
				if (isNamedParamNext()) {
					final results = parseOptionalParams([
						ParseFloatOrReference("alpha"),
						ParseFloatOrReference("radius"),
						ParseFloatOrReference("gain"),
						ParseFloatOrReference("quality"),
						ParseBool("smoothColor"),
						ParseBool("knockout"),
						ParseCustom("color", parseColorOrReference),
					]);
					return FilterGlow(
						cast results.get("color") ?? RVInteger(0xFFFFFF),
						cast results.get("alpha") ?? RVFloat(1.),
						cast results.get("radius") ?? RVFloat(1.),
						cast results.get("gain") ?? RVFloat(1.),
						cast results.get("quality") ?? RVFloat(1.),
						results.exists("smoothColor") ? cast(results.get("smoothColor"), Bool) : false,
						results.exists("knockout") ? cast(results.get("knockout"), Bool) : false
					);
				}
				final color = parseColorOrReference();
				expect(TComma);
				final alpha = parseFloatOrReference();
				expect(TComma);
				final radius = parseFloatOrReference();
				var gain = RVFloat(1.);
				var quality = RVFloat(1.);
				var smoothColor = false;
				var knockout = false;
				if (match(TComma)) gain = parseFloatOrReference();
				if (match(TComma)) quality = parseFloatOrReference();
				expect(TClosed);
				return FilterGlow(color, alpha, radius, gain, quality, smoothColor, knockout);
			case TIdentifier(s) if (isKeyword(s, "dropshadow")):
				advance();
				expect(TOpen);
				if (isNamedParamNext()) {
					final results = parseOptionalParams([
						ParseFloatOrReference("distance"),
						ParseCustom("angle", parseAngleOrReference),
						ParseFloatOrReference("alpha"),
						ParseFloatOrReference("radius"),
						ParseCustom("color", parseColorOrReference),
						ParseFloatOrReference("gain"),
						ParseFloatOrReference("quality"),
						ParseBool("smoothColor"),
					]);
					return FilterDropShadow(
						cast results.get("distance") ?? RVFloat(1.),
						cast results.get("angle") ?? RVFloat(0.785),
						cast results.get("color") ?? RVInteger(0),
						cast results.get("alpha") ?? RVFloat(1.),
						cast results.get("radius") ?? RVFloat(1.),
						cast results.get("gain") ?? RVFloat(1.),
						cast results.get("quality") ?? RVFloat(1.),
						results.exists("smoothColor") ? cast(results.get("smoothColor"), Bool) : false
					);
				}
				final distance = parseFloatOrReference();
				expect(TComma);
				final angle = parseAngleOrReference();
				expect(TComma);
				final color = parseColorOrReference();
				expect(TComma);
				final alpha = parseFloatOrReference();
				var radius = RVFloat(1.);
				var gain = RVFloat(1.);
				var quality = RVFloat(1.);
				var smoothColor = false;
				if (match(TComma)) radius = parseFloatOrReference();
				if (match(TComma)) gain = parseFloatOrReference();
				if (match(TComma)) quality = parseFloatOrReference();
				expect(TClosed);
				return FilterDropShadow(distance, angle, color, alpha, radius, gain, quality, smoothColor);
			case TIdentifier(s) if (isKeyword(s, "pixeloutline")):
				advance();
				expect(TOpen);
				var mode:PixelOutlineModeDef;
				switch (peek()) {
					case TIdentifier(s2) if (isKeyword(s2, "knockout")):
						advance();
						expect(TComma);
						final color = parseColorOrReference();
						expect(TComma);
						final knockoutVal = parseFloatOrReference();
						mode = POKnockout(color, knockoutVal);
					case TIdentifier(s2) if (isKeyword(s2, "inlinecolor")):
						advance();
						expect(TComma);
						final color = parseColorOrReference();
						expect(TComma);
						final inlineColor = parseColorOrReference();
						mode = POInlineColor(color, inlineColor);
					default:
						return error("expected knockout or inlineColor in pixelOutline");
				}
				var smoothColor = false;
				if (match(TComma)) {
					switch (peek()) {
						case TIdentifier(s2) if (isKeyword(s2, "smoothcolor")):
							advance();
							smoothColor = true;
						default:
					}
				}
				expect(TClosed);
				return FilterPixelOutline(mode, smoothColor);
			case TIdentifier(s) if (isKeyword(s, "replacepalette")):
				advance();
				expect(TOpen);
				// a palette of another file: replacePalette(external(alias), name, from, to), as palette(external(alias), name, i)
				var externalReference:Null<String> = null;
				switch (peek()) {
					case TIdentifier(s2) if (isKeyword(s2, "external")):
						advance();
						expect(TOpen);
						externalReference = externalAlias();
						expect(TClosed);
						expect(TComma);
					default:
				}
				final paletteName = expectIdentifierOrString();
				expect(TComma);
				final sourceRow = parseIntegerOrReference();
				expect(TComma);
				final replacementRow = parseIntegerOrReference();
				expect(TClosed);
				return FilterPaletteReplace(externalReference, paletteName, sourceRow, replacementRow);
			case TIdentifier(s) if (isKeyword(s, "replacecolor")):
				advance();
				expect(TOpen);
				expect(TBracketOpen);
				final sources = parseColorsList(TBracketClosed);
				eatComma();
				expect(TBracketOpen);
				final replacements = parseColorsList(TBracketClosed);
				expect(TClosed);
				return FilterColorListReplace(sources, replacements);
			case TIdentifier(s):
				// Unknown identifier — treat as custom filter
				final filterName = s.toLowerCase();
				final filterPos = posString();
				advance();
				expect(TOpen);
				final args = parseCustomFilterArgs(true);
				customFilterRefs.push({
					name: filterName,
					argCount: args.length,
					argTypes: [for (a in args) a.type],
					args: args,
					pos: filterPos,
				});
				return FilterCustom(filterName, args);
			default:
				return error('unknown filter type: ' + peek());
		}
	}

	static function isShaderGround(ts:TileSource):Bool {
		return ts.match(TSGenerated(ShaderGround(_, _, _, _)));
	}

	/** A ground's shader is its bitmap's filter: a `filter:` on the bitmap, or on an `apply` in it, would take its place. */
	function rejectFilterOnGround(node:Node):Void {
		final target = node.type.match(APPLY) ? node.parent : node;
		if (target != null && target.type.match(BITMAP(TSGenerated(ShaderGround(_, _, _, _)), _, _)))
			error('a ground\'s shader is its bitmap\'s filter: a filter: here would take its place (put the ground in a layers() and the filter on that)');
	}

	/**
		A filter's arguments up to the closing bracket, by name (`crt(curve: 0.2, scanlines: 0.5)`) or by
		position, a name after positions. `first`: none read yet (a filter's list); else each follows a comma.
	**/
	function parseCustomFilterArgs(first:Bool):Array<CustomFilterArg> {
		final args:Array<CustomFilterArg> = [];
		while (!match(TClosed)) {
			if (!first || args.length > 0) eatComma();
			var argName:Null<String> = null;
			if (isNamedParamNext()) {
				argName = expectIdentifierOrString();
				expect(TColon);
			}
			final arg = parseCustomFilterArg();
			if (argName != null) arg.name = argName;
			args.push(arg);
		}
		return args;
	}

	function parseCustomFilterArg():CustomFilterArg {
		// Detect type from token: color (#hex), bool (true/false/yes/no), or float (everything else including $ref)
		switch (peek()) {
			case THexInteger(_) | TName(_):
				// Try color first
				final color = tryParseColor();
				if (color != null) return {value: RVInteger(color), type: CFColor};
				// Not a color — fall through to float
				return {value: parseFloatOrReference(), type: CFFloat};
			case TIdentifier(s) if (isKeyword(s, "true") || isKeyword(s, "yes")):
				advance();
				return {value: RVFloat(1.0), type: CFBool};
			case TIdentifier(s) if (isKeyword(s, "false") || isKeyword(s, "no")):
				advance();
				return {value: RVFloat(0.0), type: CFBool};
			case TIdentifier(s) if (isKeyword(s, "palette") && tpos + 1 < tokens.length && tokens[tpos + 1].type.match(TOpen)):
				// a palette's colour, as every other colour takes it: `palette(name, 3)`, `palette(external(alias), name, 3)`
				return {value: parseColorOrReference(), type: CFColor};
			case TIdentifier(s) if (isKeyword(s, "external")):
				// a palette of another file: `palette: external(alias), name`, the word `alias.name`
				advance();
				expect(TOpen);
				final alias = externalAlias();
				expect(TClosed);
				expect(TComma);
				final name = expectIdentifierOrString();
				return {value: RVString('$alias.$name'), type: CFWord};
			case TIdentifier(s) if (!isKeyword(s, "callback")):
				// A word: one of a parameter's choices, or a palette's name (checked against the filter's parameters).
				// `callback(…)` stays a number, as parseFloatOrReference reads it
				advance();
				return {value: RVString(s), type: CFWord};
			default:
				return {value: parseFloatOrReference(), type: CFFloat};
		}
	}

	function parseColorsList(endToken:MacroTokenType):Array<ReferenceableValue> {
		var colors:Array<ReferenceableValue> = [];
		while (true) {
			if (Type.enumEq(peek(), endToken)) {
				advance();
				break;
			}
			if (colors.length > 0) eatComma();
			colors.push(parseColorOrReference());
		}
		return colors;
	}

	function isNamedParamNext():Bool {
		switch (peek()) {
			case TIdentifier(_):
				// Save position to peek ahead
				final saved = tpos;
				advance();
				final isColon = Type.enumEq(peek(), TColon);
				tpos = saved; // restore
				return isColon;
			default: return false;
		}
	}

	// ===================== Integration Points =====================

	/**
		An `ext`'s arguments up to the closing bracket: by name (`animation: "idle"`) or by position, a name after
		positions; each any value (a `$param`, an expression, a ternary, a quoted or built text), a list `[a, b]` or a
		list of pairs `[hand => "sword"]`; `size: w, h` the box it takes. Checked against the point's description when
		one is known (`ExtCatalog`, described by its library at compile time or registered at run time); with none,
		building checks them.
	**/
	function parseExtArgs(pointName:String):Array<ExtArg> {
		expect(TOpen);
		final args:Array<ExtArg> = [];
		while (!match(TClosed)) {
			if (args.length > 0) expect(TComma);
			if (match(TClosed)) break;
			final at = peekToken();
			var argName:Null<String> = null;
			if (isNamedParamNext()) {
				argName = expectIdentifierOrString();
				expect(TColon);
			} else if (Lambda.exists(args, a -> a.name != null))
				errorAtLine(at.line, at.col, 'ext $pointName: an argument by position after one by name');
			if (argName == "size") {
				if (Lambda.exists(args, a -> a.name == "size"))
					errorAtLine(at.line, at.col, 'ext $pointName: "size" given twice');
				final w = parseFloatOrReference();
				expect(TComma);
				final h = parseFloatOrReference();
				args.push({name: "size", value: RVArray([w, h]), line: at.line});
				continue;
			}
			if (argName != null && Lambda.exists(args, a -> a.name == argName))
				errorAtLine(at.line, at.col, 'ext $pointName: "$argName" given twice');
			final arg:ExtArg = switch peek() {
				case TBracketOpen: parseExtList(pointName, at.line);
				default: {value: parseAnything(), line: at.line};
			};
			if (argName != null) arg.name = argName;
			args.push(arg);
		}
		checkExtArgs(pointName, args);
		return args;
	}

	static inline final VIEW3D_SAID = "width, height, speed, clear";

	/**
		`view3d([external(alias), ]"scene", width: w, height: h[, speed: n][, clear: no])`, after the word: the
		import the scene is in when it is not this file, the scene's name (a text or a `$param`), then settings
		by name in any order, each once. `width` and `height` are needed.
	**/
	function parseView3D(line:Int):View3DDef {
		expect(TOpen);
		switch peek() {
			case TClosed: errorAtLine(line, 0, 'view3d needs the scene it shows: view3d("name", width: w, height: h)');
			default:
		}
		var extRef:Null<String> = null;
		switch peek() {
			case TIdentifier(s) if (isKeyword(s, "external")):
				advance();
				expect(TOpen);
				extRef = externalAlias();
				expect(TClosed);
				expect(TComma);
			default:
		}
		if (isNamedParamNext())
			errorAtLine(line, 0, 'view3d: the scene\'s name comes first, with no word before it: view3d("name", width: w, height: h)');
		final scene = parseStringOrReference();
		var width:Null<ReferenceableValue> = null;
		var height:Null<ReferenceableValue> = null;
		var speed:Null<ReferenceableValue> = null;
		var clear:Null<ReferenceableValue> = null;
		final seen:Array<String> = [];
		while (!match(TClosed)) {
			expect(TComma);
			if (match(TClosed)) break;
			final at = peekToken();
			if (!isNamedParamNext())
				errorAtLine(at.line, at.col, 'view3d: after the scene\'s name every setting has its word (' + VIEW3D_SAID + ')');
			// in any case, as every other word of the language
			final written = expectIdentifierOrString();
			final key = written.toLowerCase();
			expect(TColon);
			if (seen.indexOf(key) >= 0)
				errorAtLine(at.line, at.col, 'view3d: "$written" given twice');
			seen.push(key);
			switch key {
				case "width": width = parseIntegerOrReference();
				case "height": height = parseIntegerOrReference();
				case "speed": speed = parseFloatOrReference();
				case "clear": clear = parseBoolOrReference();
				default: errorAtLine(at.line, at.col, 'view3d: unknown setting "$written" (it has ' + VIEW3D_SAID + ')');
			}
		}
		final w0 = width;
		final h0 = height;
		final w:ReferenceableValue = w0 != null ? w0 : errorAtLine(line, 0, 'view3d needs its width and height in pixels: view3d("name", width: 640, height: 360)');
		final h:ReferenceableValue = h0 != null ? h0 : errorAtLine(line, 0, 'view3d needs its width and height in pixels: view3d("name", width: 640, height: 360)');
		return {scene: scene, width: w, height: h, externalReference: extRef, speed: speed, clear: clear, line: line};
	}

	static inline final MODEL3D_SAID = "size, pixelsPerUnit, turn, tilt, roll, pitch, look, pixels, pad, center, speed, color";
	static inline final MODEL3D_SHOWN = 'model3d("file.glb", size: 96), model3d(name(param => value), size: 96) or model3d(box(1, 1, 1), size: 96)';

	/**
		`model3d([external(alias), ]what, size: n | pixelsPerUnit: n[, …])`, after the word: what is shown (a model's file as a text or a
		`$param`, a `programmable3d` of the file with its parameters, a shape), then settings by name in any
		order, each once. One of `size` and `pixelsPerUnit` is needed, not both. `external(alias)`
		names the import a `programmable3d` is in.
	**/
	function parseModel3D(line:Int):Model3DDef {
		expect(TOpen);
		switch peek() {
			case TClosed: errorAtLine(line, 0, 'model3d needs what it shows: ' + MODEL3D_SHOWN);
			default:
		}
		if (isNamedParamNext())
			errorAtLine(line, 0, 'model3d: what it shows comes first, with no word before it: ' + MODEL3D_SHOWN);
		var what:Attach3D = switch peek() {
			case TIdentifier(_): parseWhat3D("model3d");
			default: A3Model(parseStringOrReference(), null);
		}
		final said = new Map<String, ReferenceableValue>();
		while (!match(TClosed)) {
			expect(TComma);
			if (match(TClosed)) break;
			final at = peekToken();
			if (!isNamedParamNext())
				errorAtLine(at.line, at.col, 'model3d: after what it shows every setting has its word (' + MODEL3D_SAID + ')');
			// in any case, as every other word of the language
			final written = expectIdentifierOrString();
			final key = written.toLowerCase();
			expect(TColon);
			if (said.exists(key))
				errorAtLine(at.line, at.col, 'model3d: "$written" given twice');
			switch key {
				case "size", "pixelsperunit", "turn", "tilt", "roll", "pitch", "pad", "speed": said.set(key, parseFloatOrReference());
				case "unit": errorAtLine(at.line, at.col, 'model3d: unit: is now pixelsPerUnit: (the pixels one unit of the thing is)');
				case "look": said.set(key, parseStringOrReference());
				case "pixels", "center": said.set(key, parseBoolOrReference());
				case "color":
					what = switch what {
						case A3Shape(kind, sizes, _): A3Shape(kind, sizes, parseColorOrReference());
						default: errorAtLine(at.line, at.col, 'model3d: color is a shape\'s (box, sphere, cylinder, capsule, plane); a model has its file\'s colours');
					}
					said.set(key, RVInteger(0));
				default: errorAtLine(at.line, at.col, 'model3d: unknown setting "$written" (it has ' + MODEL3D_SAID + ')');
			}
		}
		if (said.exists("size") && said.exists("pixelsperunit"))
			errorAtLine(line, 0, 'model3d takes size (the pixels its longest side is) or pixelsPerUnit (the pixels one of its units is), not both');
		if (!said.exists("size") && !said.exists("pixelsperunit"))
			errorAtLine(line, 0, 'model3d needs its size in pixels: model3d("file.glb", size: 96), or pixelsPerUnit: n for the pixels one of its units is');
		return {
			what: what, size: said.get("size"), pixelsPerUnit: said.get("pixelsperunit"), turn: said.get("turn"), tilt: said.get("tilt"), roll: said.get("roll"),
			pitch: said.get("pitch"), look: said.get("look"), pixels: said.get("pixels"), pad: said.get("pad"), center: said.get("center"),
			speed: said.get("speed"), line: line,
		};
	}

	/** `[a, b]`, or a list of pairs `[hand => "sword", hat => none]` (all pairs or none). **/
	function parseExtList(pointName:String, line:Int):ExtArg {
		expect(TBracketOpen);
		final values:Array<ReferenceableValue> = [];
		final keys:Array<ReferenceableValue> = [];
		while (!match(TBracketClosed)) {
			if (values.length > 0) expect(TComma);
			if (match(TBracketClosed)) break;
			final first = parseAnything();
			if (match(TArrow)) {
				if (values.length > keys.length) error('ext $pointName: a list of pairs (a => b) is all pairs');
				keys.push(first);
				values.push(parseAnything());
			} else {
				if (keys.length > 0) error('ext $pointName: a list of pairs (a => b) is all pairs');
				values.push(first);
			}
		}
		return keys.length > 0 ? {value: RVArray(values), keys: keys, line: line} : {value: RVArray(values), line: line};
	}

	/** The arguments against the point's description, when one is known here: every name an input, no more by
		position than it has, a written word one of its choices, a written text where a number is wanted refused. **/
	function checkExtArgs(pointName:String, args:Array<ExtArg>):Void {
		final info = ExtCatalog.find(pointName);
		if (info == null) return;
		// an unknown name, more by position than inputs, an input given twice (by position and by name too)
		final defs = ExtCatalog.inputsOfArgs(info, [for (a in args) a.name], (i, what) -> errorAtLine(args[i].line, 1, 'ext $pointName $what'));
		for (n in 0...args.length) {
			final a = args[n];
			final def = defs[n];
			if (def == null) continue;
			final isList = a.value.match(RVArray(_));
			switch def.type {
				case CFList:
					if (a.keys != null) errorAtLine(a.line, 1, 'ext $pointName input "' + def.name + '" is a list of names, not of pairs');
				case CFMap:
					// pairs, or the empty list; a word, a text or a $param is no list of pairs
					if (a.keys == null && !a.value.match(RVArray([])))
						errorAtLine(a.line, 1, 'ext $pointName input "' + def.name + '" is a list of pairs ([a => b])');
				default:
					if (isList) errorAtLine(a.line, 1, 'ext $pointName input "' + def.name + '" is one ' + ShaderCatalog.typeName(def.type) + ', not a list');
			}
			switch [def.type, a.value] {
				case [CFFloat | CFInt, RVString(s)] if (Std.parseFloat(s) != Std.parseFloat(s)):
					errorAtLine(a.line, 1, 'ext $pointName input "' + def.name + '" is a number, not "$s"');
				case [CFBool, RVString(s)] if (["true", "false", "yes", "no"].indexOf(s.toLowerCase()) < 0):
					errorAtLine(a.line, 1, 'ext $pointName input "' + def.name + '" is yes or no, not "$s"');
				case [CFWord, RVString(s)] if (def.choices != null && def.choices.indexOf(s) < 0):
					errorAtLine(a.line, 1, 'ext $pointName input "' + def.name + '" is one of ' + def.choices.join(", ") + ', not "$s"');
				default:
			}
		}
	}

	// ===================== Layout Content =====================

	function parseLayoutContent():Null<LayoutContent> {
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "point")):
				advance();
				expect(TColon);
				final xy = parseXY();
				return LayoutPoint(xy);
			default:
				return null;
		}
	}

	// ===================== Layouts Parsing =====================

	function parseLayouts():LayoutsDef {
		var layouts:LayoutsDef = new Map();
		var offsets:Array<bh.base.Point> = [new bh.base.Point(0, 0)];
		var currentGrid:Null<GridCoordinateSystem> = null;
		var currentHex:Null<HexCoordinateSystem> = null;

		while (true) {
			switch (peek()) {
				case TIdentifier(s) if (isKeyword(s, "grid")):
					advance();
					expect(TColon);
					final spacingX = parseInteger();
					expect(TComma);
					final spacingY = parseInteger();
					eatSemicolon();
					expect(TCurlyOpen);
					currentGrid = {spacingX: spacingX, spacingY: spacingY};
					currentHex = null;
					parseLayoutEntries(layouts, offsets, currentGrid, currentHex);
					currentGrid = null;
				case TIdentifier(s) if (isKeyword(s, "hexgrid")):
					advance();
					expect(TColon);
					final orientation = parseHexOrientation();
					expect(TOpen);
					final w = parseFloat_();
					expect(TComma);
					final h = parseFloat_();
					expect(TClosed);
					eatSemicolon();
					expect(TCurlyOpen);
					currentHex = {hexLayout: HexLayout.createFromFloats(orientation, w, h)};
					currentGrid = null;
					parseLayoutEntries(layouts, offsets, currentGrid, currentHex);
					currentHex = null;
				case TIdentifier(s) if (isKeyword(s, "offset")):
					advance();
					expect(TColon);
					final ox = parseInteger();
					expect(TComma);
					final oy = parseInteger();
					eatSemicolon();
					expect(TCurlyOpen);
					offsets.push(new bh.base.Point(ox, oy));
					parseLayoutEntries(layouts, offsets, currentGrid, currentHex);
					offsets.pop();
				case TName(_):
					parseLayoutEntry(layouts, offsets, currentGrid, currentHex);
				case TCurlyClosed:
					advance();
					return layouts;
				default:
					error('unexpected token in layouts: ' + peek());
			}
		}
	}

	function parseHexOrientation():bh.base.Hex.HexOrientation {
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "flat")):
				advance();
				return FLAT;
			case TIdentifier(s) if (isKeyword(s, "pointy")):
				advance();
				return POINTY;
			default:
				error("expected flat or pointy");
				return FLAT; // unreachable
		}
	}

	function parseLayoutEntries(layouts:LayoutsDef, offsets:Array<bh.base.Point>,
			grid:Null<GridCoordinateSystem>, hex:Null<HexCoordinateSystem>):Void {
		while (true) {
			switch (peek()) {
				case TName(_):
					parseLayoutEntry(layouts, offsets, grid, hex);
				case TIdentifier(s) if (isKeyword(s, "grid")):
					advance();
					expect(TColon);
					final spacingX = parseInteger();
					expect(TComma);
					final spacingY = parseInteger();
					eatSemicolon();
					expect(TCurlyOpen);
					final nestedGrid:GridCoordinateSystem = {spacingX: spacingX, spacingY: spacingY};
					parseLayoutEntries(layouts, offsets, nestedGrid, null);
				case TIdentifier(s) if (isKeyword(s, "hexgrid")):
					advance();
					expect(TColon);
					final orientation = parseHexOrientation();
					expect(TOpen);
					final w = parseFloat_();
					expect(TComma);
					final h = parseFloat_();
					expect(TClosed);
					eatSemicolon();
					expect(TCurlyOpen);
					final nestedHex:HexCoordinateSystem = {hexLayout: HexLayout.createFromFloats(orientation, w, h)};
					parseLayoutEntries(layouts, offsets, null, nestedHex);
				case TIdentifier(s) if (isKeyword(s, "offset")):
					advance();
					expect(TColon);
					final ox = parseInteger();
					expect(TComma);
					final oy = parseInteger();
					eatSemicolon();
					expect(TCurlyOpen);
					offsets.push(new bh.base.Point(ox, oy));
					parseLayoutEntries(layouts, offsets, grid, hex);
					offsets.pop();
				case TCurlyClosed:
					advance();
					return;
				default:
					error('unexpected token in layout entries: ' + peek());
			}
		}
	}

	function parseLayoutEntry(layouts:LayoutsDef, offsets:Array<bh.base.Point>,
			grid:Null<GridCoordinateSystem>, hex:Null<HexCoordinateSystem>):Void {
		switch (peek()) {
			case TName(name):
				advance();
				var layoutType:Null<LayoutsType> = null;
				// Try single point first
				final content = parseLayoutContent();
				if (content != null) {
					layoutType = Single(content);
				} else {
					// sequence, list, or cells
					switch (peek()) {
						case TIdentifier(s) if (isKeyword(s, "sequence")):
							advance();
							expect(TOpen);
							final varName = expectReferenceOrIdentifier();
							expect(TColon);
							final from = parseInteger();
							expect(TDoubleDot);
							final to = parseInteger();
							expect(TClosed);
							final lc = parseLayoutContent();
							if (lc == null) { error("layout content expected"); return; }
							layoutType = Sequence(varName, from, to, lc);
						case TIdentifier(s) if (isKeyword(s, "list")):
							advance();
							expect(TCurlyOpen);
							var contentList:Array<LayoutContent> = [];
							while (true) {
								final lc = parseLayoutContent();
								if (lc != null) {
									eatSemicolon();
									contentList.push(lc);
								} else {
									break;
								}
							}
							expect(TCurlyClosed);
							layoutType = List(contentList);
						case TIdentifier(s) if (isKeyword(s, "cells")):
							advance();
							expect(TOpen);
							var cols = 0;
							var rows = 0;
							var cellWidth = 0;
							var cellHeight = 0;
							for (_ in 0...4) {
								final key = expectIdentifierOrString();
								expect(TColon);
								final val = parseInteger();
								switch (key) {
									case "cols": cols = val;
									case "rows": rows = val;
									case "cellWidth": cellWidth = val;
									case "cellHeight": cellHeight = val;
									default: error('unknown cells param: $key');
								}
								match(TComma);
							}
							expect(TClosed);
							layoutType = Grid(cols, rows, cellWidth, cellHeight);
						default:
							error("expected sequence, list, cells, or point");
					}
				}
				// Parse optional align: suffix
				if (layoutType == null) { error('expected layout content for $name'); return; }
				final align = parseLayoutAlign();
				eatSemicolon();
				if (layouts.exists(name))
					error('layout "$name" already defined — duplicate names silently shadow each other');
				layouts.set(name, {name: name, type: cast layoutType, grid: grid, hex: hex, offset: foldOffsets(offsets),
					alignX: align.alignX, alignY: align.alignY});
			default:
				error('expected layout name (#name), got ' + peek());
		}
	}

	function parseLayoutAlign():{alignX:LayoutAlignX, alignY:LayoutAlignY} {
		var alignX:LayoutAlignX = Left;
		var alignY:LayoutAlignY = Top;
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "align")):
				advance();
				expect(TColon);
				var hasCenter = false;
				var setX = false;
				var setY = false;
				var count = 0;
				while (true) {
					if (count > 0 && !match(TComma)) break;
					switch (peek()) {
						case TIdentifier(v) if (isKeyword(v, "center")):
							advance();
							if (setX || setY) error("center cannot be combined with other align values");
							hasCenter = true;
							alignX = LayoutAlignX.Center;
							alignY = LayoutAlignY.Center;
							setX = true;
							setY = true;
						case TIdentifier(v) if (isKeyword(v, "centerX")):
							advance();
							if (hasCenter) error("center cannot be combined with other align values");
							if (setX) error("duplicate X alignment");
							alignX = LayoutAlignX.Center;
							setX = true;
						case TIdentifier(v) if (isKeyword(v, "right")):
							advance();
							if (hasCenter) error("center cannot be combined with other align values");
							if (setX) error("duplicate X alignment");
							alignX = LayoutAlignX.Right;
							setX = true;
						case TIdentifier(v) if (isKeyword(v, "centerY")):
							advance();
							if (hasCenter) error("center cannot be combined with other align values");
							if (setY) error("duplicate Y alignment");
							alignY = LayoutAlignY.Center;
							setY = true;
						case TIdentifier(v) if (isKeyword(v, "bottom")):
							advance();
							if (hasCenter) error("center cannot be combined with other align values");
							if (setY) error("duplicate Y alignment");
							alignY = LayoutAlignY.Bottom;
							setY = true;
						default:
							if (count == 0) error('unknown align value: ' + peek());
							break;
					}
					count++;
				}
			default:
		}
		return {alignX: alignX, alignY: alignY};
	}

	function foldOffsets(offsets:Array<bh.base.Point>):bh.base.Point {
		var x = 0;
		var y = 0;
		for (o in offsets) { x += o.x; y += o.y; }
		return new bh.base.Point(x, y);
	}

	// ===================== Node Parsing =====================

	function createNode(type:NodeType, parent:Null<Node>, conditional:NodeConditionalValues,
			scale:Null<ReferenceableValue>, rotation:Null<ReferenceableValue>, alpha:Null<ReferenceableValue>, tint:Null<ReferenceableValue>,
			layerIndex:Int, updatableName:UpdatableNameType):Node {
		uniqueCounter++;
		final nameStr = switch (updatableName) {
			case UNTObject(n): n;
			case UNTUpdatable(n): n;
			case UNTIndexed(n, _): n;
			case UNTIndexed2D(n, _, _): n;
		}
		return {
			pos: ZERO,
			scale: scale,
			rotation: rotation,
			alpha: alpha,
			tint: tint,
			layer: layerIndex,
			gridCoordinateSystem: null,
			hexCoordinateSystem: null,
			namedCoordinateSystems: null,
			blendMode: null,
			filter: null,
			parent: parent,
			updatableName: updatableName,
			type: type,
			children: [],
			conditionals: conditional,
			// The kind's constructor name and the counter: the counter makes it unique, and a
			// printed payload (Std.string(type)) is not the same in the codegen macro's parse as
			// at run time (a struct's fields print in another order), so a node codegen looks up
			// by name at run time (findNodeByUniqueName: a named element in a param-dependent
			// repeat, a tilegroup) was not found and nothing was drawn; a SWITCH's arms, with their
			// parent back-pointers, would also recurse unbounded.
			uniqueNodeName: generateUniqueName(uniqueCounter, nameStr, Type.enumConstructor(type)),
			settings: null,
			transitions: null,
			flowProperties: null,
			cachedRelevantParamRefs: null,
			#if MULTIANIM_DEV
			parserPos: posString()
			#end
		};
	}

	@:nullSafety(Off)
	function parseNode(updatableName:UpdatableNameType, parent:Null<Node>, currentDefs:ParametersDefinitions):Node {
		// Reset reference validation scope for each root-level node
		if (parent == null) { activeDefs = null; scopeVars = null; activeFinals = null; activeFinalNames = null; namedElements = null; namedCoordSystems = null; }
		var layerIndex = -1;
		var alpha:Null<ReferenceableValue> = null;
		var scale:Null<ReferenceableValue> = null;
		var scaleY:Null<ReferenceableValue> = null;
		var flipX = false;
		var flipY = false;
		var rotation:Null<ReferenceableValue> = null;
		var tint:Null<ReferenceableValue> = null;
		var conditional:NodeConditionalValues = NoConditional;
		var flowHAlign:Null<MacroFlowAlign> = null;
		var flowVAlign:Null<MacroFlowAlign> = null;
		var flowOffsetX:Null<ReferenceableValue> = null;
		var flowOffsetY:Null<ReferenceableValue> = null;
		var flowIsAbsolute = false;
		var hasFlowProps = false;

		// Parameterized-slot scope save (set by the slot case, consumed after
		// parseNodes() parses the slot body). See the slot case for rationale.
		var slotScopeSaved = false;
		var slotSavedCurrentDefs:ParametersDefinitions = null;
		var slotSavedActiveDefs:Null<ParametersDefinitions> = null;
		var slotSavedScopeVars:Null<Array<String>> = null;
		var slotSavedActiveFinals:Null<Map<String, SettingValueType>> = null;
		var slotSavedActiveFinalNames:Null<Array<String>> = null;
		var slotSavedNamedElements:Null<Array<String>> = null;

		// Parse @ prefix (conditionals, layer, alpha, scale, tint, flow properties)
		if (match(TAt)) {
			var atCount = 0;
			while (true) {
				switch (peek()) {
					case TIdentifier(s) if (isKeyword(s, "if") || isKeyword(s, "all")):
						if (!conditional.match(NoConditional)) error("stacked conditionals are not allowed — use @all() or @any() with comma-separated parameters");
						advance();
						expect(TOpen);
						conditional = Conditional(parseConditionalParameters(currentDefs), false);
						atCount++;
					case TIdentifier(s) if (isKeyword(s, "any")):
						if (!conditional.match(NoConditional)) error("stacked conditionals are not allowed — use @all() or @any() with comma-separated parameters");
						advance();
						expect(TOpen);
						conditional = Conditional(parseConditionalParameters(currentDefs), true);
						atCount++;
					case TOpen:
						if (!conditional.match(NoConditional)) error("stacked conditionals are not allowed — use @all() or @any() with comma-separated parameters");
						advance();
						conditional = Conditional(parseConditionalParameters(currentDefs), false);
						atCount++;
					case TIdentifier(s) if (isKeyword(s, "layer")):
						advance();
						expect(TOpen);
						layerIndex = parseInteger();
						expect(TClosed);
						atCount++;
					case TIdentifier(s) if (isKeyword(s, "alpha")):
						advance();
						expect(TOpen);
						alpha = parseFloatOrReference();
						expect(TClosed);
						atCount++;
					case TIdentifier(s) if (isKeyword(s, "tint")):
						advance();
						expect(TOpen);
						tint = parseColorOrReference();
						expect(TClosed);
						atCount++;
					case TIdentifier(s) if (isKeyword(s, "scale")):
						advance();
						expect(TOpen);
						scale = parseFloatOrReference();
						// `@scale(sx, sy)`: each axis its own
						if (match(TComma)) scaleY = parseFloatOrReference();
						expect(TClosed);
						atCount++;
					case TIdentifier(s) if (isKeyword(s, "flipX")):
						advance();
						flipX = true;
						atCount++;
					case TIdentifier(s) if (isKeyword(s, "flipY")):
						advance();
						flipY = true;
						atCount++;
					case TIdentifier(s) if (isKeyword(s, "rotate")):
						advance();
						expect(TOpen);
						rotation = parseAngleOrReference();
						expect(TClosed);
						atCount++;
					case TIdentifier(s) if (isKeyword(s, "else")):
						if (!conditional.match(NoConditional)) error("stacked conditionals are not allowed — use @all() or @any() with comma-separated parameters");
						advance();
						if (match(TOpen)) {
							conditional = ConditionalElse(parseConditionalParameters(currentDefs));
						} else {
							conditional = ConditionalElse(null);
						}
						atCount++;
					case TIdentifier(s) if (isKeyword(s, "default")):
						if (!conditional.match(NoConditional)) error("stacked conditionals are not allowed — use @all() or @any() with comma-separated parameters");
						advance();
						conditional = ConditionalDefault;
						atCount++;
					case TIdentifier(s) if (isKeyword(s, "switch")):
						if (atCount > 0) error("@switch cannot be combined with other @ modifiers");
						if (parent == null) error("@switch cannot be used at root level");
						// A #name in front of @switch was previously parsed and silently
						// discarded — the block registers nothing under that name.
						if (!updatableName.match(UNTObject(null)))
							error("#name cannot be applied to @switch — name the elements inside the arms instead");
						advance();
						expect(TOpen);
						// The key is a parameter: `@switch($state)` as `@switch(state)`, as `@($state => …)` takes it
						final switchParam = switch (peek()) {
							case TReference(s):
								advance();
								s;
							default:
								expectIdentifierOrString();
						};
						// @final constants have no runtime value slot — matchSingleCondition has
						// no ExpressionAlias case and codegen's condMapToExpr emits a reference
						// to a non-existent field. Reject at parse time with a clear message
						// instead of the generic "does not have definition".
						if (activeFinalNames != null && activeFinalNames.contains(switchParam))
							error('@switch key "$switchParam" is a @final constant — @final cannot be used as a @switch key (no runtime value slot). Use a programmable parameter instead.');
						final switchDef = currentDefs.get(switchParam);
						if (switchDef == null)
							error('@switch parameter "$switchParam" does not have definition');
						switch (switchDef.type) {
							case PPTFloat:
								error('@switch parameter "$switchParam" has non-discrete type Float — @switch requires a discrete type (enum, int, string, color, bool, or range)');
							case PPTTile:
								error('@switch parameter "$switchParam" has type Tile which cannot be matched — @switch requires a discrete type');
							case PPTFlags(_):
								error('@switch parameter "$switchParam" has type Flags which is not supported by @switch — use @(param => bit[N]) instead');
							case PPTArray:
								error('@switch parameter "$switchParam" has type Array which cannot be matched — @switch requires a discrete type');
							default:
						}
						expect(TClosed);
						expect(TCurlyOpen);
						parseSwitchArms(parent, switchParam, currentDefs);
						return null;
					// `@flow.halign(…)`: a flow property only when a `.` follows; `@(cond) flow(…)` is
					// the element, after a conditional as after none
					case TIdentifier(s) if (isKeyword(s, "flow") && tpos + 1 < tokens.length && tokens[tpos + 1].type.match(TDot)):
						advance();
						expect(TDot);
						final flowProp = expectIdentifierOrString();
						switch (flowProp.toLowerCase()) {
							case "halign":
								expect(TOpen);
								flowHAlign = parseFlowAlign();
								expect(TClosed);
							case "valign":
								expect(TOpen);
								flowVAlign = parseFlowAlign();
								expect(TClosed);
							case "offset":
								expect(TOpen);
								flowOffsetX = parseIntegerOrReference();
								expect(TComma);
								flowOffsetY = parseIntegerOrReference();
								expect(TClosed);
							case "absolute":
								flowIsAbsolute = true;
							default:
								error('unknown flow property: $flowProp (expected halign, valign, offset, absolute)');
						}
						hasFlowProps = true;
						atCount++;
					case TIdentifier(s) if (isKeyword(s, "final")):
						// A @final is always unconditional — a preceding conditional or
						// inline property was previously parsed and silently discarded.
						if (atCount > 0)
							error("@final cannot be combined with other @ modifiers or conditionals — a @final is always unconditional");
						advance();
						final name = expectIdentifierOrString();
						expect(TEquals);
						final expr = parseAnything();
						if (scopeVars != null) scopeVars.push(name);
						if (activeFinalNames != null) activeFinalNames.push(name);
						final finalLiteralType = inferFinalLiteralType(expr);
						if (finalLiteralType != null && activeFinals != null) activeFinals.set(name, finalLiteralType);
						return createNode(FINAL_VAR(name, expr), parent, NoConditional, null, null, null, null, -1, UNTObject(name));
					case TAt:
						advance(); // allow @alpha(0.5) @scale(0.25) chaining
					default:
						break;
				}
			}
			if (atCount == 0) error("expected conditional or inline property after @");
		}

		// Validate @else/@default
		switch (conditional) {
			case ConditionalElse(_) | ConditionalDefault:
				if (parent == null) error("@else/@default cannot be used on root elements");
				if (parent.children.length == 0) error("@else/@default requires a preceding sibling with a @() conditional");
				switch (parent.children[parent.children.length - 1].conditionals) {
					case NoConditional: error("@else/@default: previous sibling has no conditional");
					case ConditionalElse(null) | ConditionalDefault:
						error("@else/@default cannot follow a terminal @else or @default — the preceding arm is unconditional");
					default:
				}
			default:
		}

		// Validate @flow.* properties require a flow ancestor
		if (hasFlowProps) {
			var p = parent;
			var foundFlow = false;
			while (p != null) {
				switch (p.type) {
					case FLOW(_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _):
						foundFlow = true;
						break;
					case REPEAT(_, _) | REPEAT2D(_, _, _, _):
						p = p.parent; // transparent — children go into parent container
					default:
						break; // opaque container — flow properties won't apply
				}
			}
			if (!foundFlow) error("@flow.* properties can only be used on direct children of a flow element");
		}

		// Allow #name after @ modifiers: @(condition) #name element(...)
		switch (peek()) {
			case TName(name):
				if (!updatableName.match(UNTObject(null))) error('#$name: element already has a name');
				advance();
				updatableName = UNTObject(name);
				if (match(TOpen)) {
					switch (peek()) {
						case TIdentifier(s) if (isKeyword(s, "updatable")):
							advance();
							updatableName = UNTUpdatable(name);
						default:
					}
					expect(TClosed);
				} else if (match(TBracketOpen)) {
					updatableName = parseIndexedName(name, parent, currentDefs);
				}
				// Validate: #name (non-indexed) is not allowed inside repeatable
				switch (updatableName) {
					case UNTObject(_) | UNTUpdatable(_):
						var checkNode = parent;
						while (checkNode != null) {
							switch (checkNode.type) {
								case REPEAT(varName, _):
									error('#$name requires indexed form #$name[$$' + varName + '] inside repeatable' + nestedRepeatHint(name, varName, checkNode.parent));
								case REPEAT2D(varNameX, varNameY, _, _):
									error('#$name requires indexed form #$name[$$' + varNameX + ', $$' + varNameY + '] inside repeatable2d');
								default:
							}
							checkNode = checkNode.parent;
						}
					default:
				}
			default:
		}

		// Track named elements for reference validation (e.g. $name.extraPoint())
		switch (updatableName) {
			case UNTObject(name) | UNTUpdatable(name) if (name != null):
				if (namedElements != null && namedElements.indexOf(name) < 0)
					namedElements.push(name);
			default:
		}

		// Parse node type
		final node:Node = switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "bitmap")):
				advance();
				expect(TOpen);
				groundTileAllowed = true;
				final ts = parseTileSource();
				groundTileAllowed = false;
				if (isShaderGround(ts)) {
					// A tilegroup bakes its bitmaps' tiles: no filter, so no shader
					var p = parent;
					while (p != null) {
						switch p.type {
							case TILEGROUP | PROGRAMMABLE(true, _, _):
								error('generated(shader(…)) cannot be drawn in a tilegroup: its tiles are baked, with no filter to draw the shader');
							default:
						}
						p = p.parent;
					}
				}
				var hAlign:HorizontalAlign = Left;
				var vAlign:VerticalAlign = Top;
				if (match(TComma)) {
					final h = parseHAlign();
					if (h != null) {
						hAlign = h;
						if (match(TComma)) {
							final v = parseVAlign();
							if (v != null) vAlign = v;
						} else if (hAlign == Center) vAlign = Center;
					}
				}
				expect(TClosed);
				createNode(BITMAP(ts, hAlign, vAlign), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);

			case TIdentifier(s) if (isKeyword(s, "ninepatch")):
				advance();
				expect(TOpen);
				// The sheet and the cell are string expressions, as bitmap(sheet(…)) takes them:
				// a literal, a $param, or `"button_" + $style + "_hover"`.
				final sheet = parseStringOrReference();
				expect(TComma);
				final tilename = parseStringOrReference();
				expect(TComma);
				final width = parseIntegerOrReference();
				expect(TComma);
				final height = parseIntegerOrReference();
				// After the size, in any order, each once: `stretch` | `tile` (how the middle and
				// edges fill), `index: n` (a frame of an indexed name), `fps: n` (play the frames).
				var mode:Null<NinePatchMode> = null;
				var npIndex:Null<ReferenceableValue> = null;
				var npFps:Null<ReferenceableValue> = null;
				while (match(TComma)) {
					switch (peek()) {
						case TIdentifier(w) if (isKeyword(w, "stretch") || isKeyword(w, "tile")):
							if (mode != null) error('ninepatch: stretch or tile given twice');
							advance();
							mode = isKeyword(w, "stretch") ? NPStretch : NPTile;
						case TIdentifier(w) if (isKeyword(w, "index")):
							if (npIndex != null) error('ninepatch: index given twice');
							advance();
							expect(TColon);
							npIndex = parseIntegerOrReference();
						case TIdentifier(w) if (isKeyword(w, "fps")):
							if (npFps != null) error('ninepatch: fps given twice');
							advance();
							expect(TColon);
							npFps = parseFloatOrReference();
						default:
							error('ninepatch: expected stretch, tile, index: or fps: after the size, got ' + peek());
					}
				}
				expect(TClosed);
				createNode(NINEPATCH(sheet, tilename, width, height, mode, npIndex, npFps), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);

			case TIdentifier(s) if (isKeyword(s, "text")):
				advance();
				expect(TOpen);
				final fontname = parseStringOrReference();
				expect(TComma);
				final text = parseStringOrReference();
				expect(TComma);
				final color = parseColorOrReference();
				var halign:Null<HorizontalAlign> = null;
				var textAlignWidth:TextAlignWidth = TAWAuto;
				var letterSpacing:Float = 0.;
				var lineSpacing:Float = 0.;
				var lineBreak:Bool = true;
				var dropShadowXY:Null<bh.base.FPoint> = null;
				var dropShadowColor:Int = 0;
				var dropShadowAlpha:Float = 0.5;
				var autoFitFonts:Null<Array<ReferenceableValue>> = null;
				var autoFitMode:Null<AutoFitMode> = null;
				if (match(TComma)) {
					halign = parseHAlign();
					if (halign != null && match(TComma)) {
						// Check for grid or maxWidth
						switch (peek()) {
							case TIdentifier(gs) if (isKeyword(gs, "grid")):
								advance();
								textAlignWidth = TAWGrid;
							case TInteger(_), TMinus, THexInteger(_), TReference(_), TQuestion:
								textAlignWidth = TAWValue(parseIntegerOrReference());
							default:
						}
					}
				}
				// Parse remaining optional named params until )
				while (true) {
					if (match(TClosed)) break;
					eatComma();
					if (match(TClosed)) break;
					if (isNamedParamNext()) {
						final pname = expectIdentifierOrString();
						expect(TColon);
						switch (pname.toLowerCase()) {
							case "letterspacing": letterSpacing = parseFloat_();
							case "linespacing": lineSpacing = parseFloat_();
							case "linebreak": lineBreak = parseBool();
							case "styles", "images", "condensewhite":
								error('text() does not support rich text features. Use richText() instead.');
							case "autofit":
								final af = parseAutoFit();
								autoFitFonts = af.fonts;
								autoFitMode = af.mode;
							case "dropshadowxy":
								final dx = parseFloat_();
								expect(TComma);
								final dy = parseFloat_();
								dropShadowXY = {x: dx, y: dy};
							case "dropshadowcolor":
								final c = tryParseColor();
								if (c != null) dropShadowColor = c;
								else error("expected color value for dropShadowColor");
							case "dropshadowalpha": dropShadowAlpha = parseFloat_();
							default: error('unknown text param: $pname');
						}
					} else break;
				}

				if (autoFitFonts != null) {
					switch autoFitMode {
						case AFWidth, AFFillWidth:
							if (textAlignWidth == TAWAuto)
								error("autoFit: width mode requires maxWidth to be set");
						default:
					}
				}

				final textDef:TextDef = {
					fontName: fontname, text: text, color: color, halign: halign,
					textAlignWidth: textAlignWidth, letterSpacing: letterSpacing, lineSpacing: lineSpacing,
					lineBreak: lineBreak, dropShadowXY: dropShadowXY, dropShadowColor: dropShadowColor, dropShadowAlpha: dropShadowAlpha,
					styles: null, images: null, condenseWhite: null, hasMarkup: false,
					autoFitFonts: autoFitFonts, autoFitMode: autoFitMode
				};
				createNode(TEXT(textDef), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);

			case TIdentifier(s) if (isKeyword(s, "richtext")):
				advance();
				expect(TOpen);
				final fontname = parseStringOrReference();
				expect(TComma);
				final text = parseStringOrReference();
				expect(TComma);
				final color = parseColorOrReference();
				var halign:Null<HorizontalAlign> = null;
				var textAlignWidth:TextAlignWidth = TAWAuto;
				var letterSpacing:Float = 0.;
				var lineSpacing:Float = 0.;
				var lineBreak:Bool = true;
				var styles:Null<Array<TextStyleDef>> = null;
				var images:Null<Array<TextImageDef>> = null;
				var condenseWhite:Null<Bool> = null;
				var dropShadowXY:Null<bh.base.FPoint> = null;
				var dropShadowColor:Int = 0;
				var dropShadowAlpha:Float = 0.5;
				var autoFitFonts:Null<Array<ReferenceableValue>> = null;
				var autoFitMode:Null<AutoFitMode> = null;
				if (match(TComma)) {
					halign = parseHAlign();
					if (halign != null && match(TComma)) {
						// Check for grid or maxWidth
						switch (peek()) {
							case TIdentifier(gs) if (isKeyword(gs, "grid")):
								advance();
								textAlignWidth = TAWGrid;
							case TInteger(_), TMinus, THexInteger(_), TReference(_), TQuestion:
								textAlignWidth = TAWValue(parseIntegerOrReference());
							default:
						}
					}
				}
				// Parse remaining optional named params until )
				while (true) {
					if (match(TClosed)) break;
					eatComma();
					if (match(TClosed)) break;
					if (isNamedParamNext()) {
						final pname = expectIdentifierOrString();
						expect(TColon);
						switch (pname.toLowerCase()) {
							case "letterspacing": letterSpacing = parseFloat_();
							case "linespacing": lineSpacing = parseFloat_();
							case "linebreak": lineBreak = parseBool();
							case "styles": styles = parseTextStyles();
							case "images": images = parseTextImages();
							case "condensewhite": condenseWhite = parseBool();
							case "autofit":
								final af = parseAutoFit();
								autoFitFonts = af.fonts;
								autoFitMode = af.mode;
							case "dropshadowxy":
								final dx = parseFloat_();
								expect(TComma);
								final dy = parseFloat_();
								dropShadowXY = {x: dx, y: dy};
							case "dropshadowcolor":
								final c = tryParseColor();
								if (c != null) dropShadowColor = c;
								else error("expected color value for dropShadowColor");
							case "dropshadowalpha": dropShadowAlpha = parseFloat_();
							default: error('unknown richText param: $pname');
						}
					} else break;
				}

				if (autoFitFonts != null) {
					switch autoFitMode {
						case AFWidth, AFFillWidth:
							if (textAlignWidth == TAWAuto)
								error("autoFit: width mode requires maxWidth to be set");
						default:
					}
				}

				// Auto-detect markup in literal text
				var hasMarkup = false;
				switch (text) {
					case RVString(s): hasMarkup = TextMarkupConverter.hasMarkup(s);
					default:
				}

				// Validate [styleName] references against defined styles for literal text
				if (styles != null) {
					switch (text) {
						case RVString(s):
							final styleNames = [for (st in styles) st.name];
							for (ref in TextMarkupConverter.extractStyleReferences(s)) {
								if (styleNames.indexOf(ref) < 0) {
									error('unknown style "[$ref]" in text markup; defined styles: [' + styleNames.join(", ") + ']');
								}
							}
						default:
					}
				}

				final richTextDef:TextDef = {
					fontName: fontname, text: text, color: color, halign: halign,
					textAlignWidth: textAlignWidth, letterSpacing: letterSpacing, lineSpacing: lineSpacing,
					lineBreak: lineBreak, dropShadowXY: dropShadowXY, dropShadowColor: dropShadowColor, dropShadowAlpha: dropShadowAlpha,
					styles: styles, images: images, condenseWhite: condenseWhite, hasMarkup: hasMarkup,
					autoFitFonts: autoFitFonts, autoFitMode: autoFitMode
				};
				createNode(RICHTEXT(richTextDef), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);

			case TIdentifier(s) if (isKeyword(s, "apply")):
				advance();
				createNode(APPLY, parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);

			case TIdentifier(s) if (isKeyword(s, "point")):
				advance();
				if (match(TOpen)) expect(TClosed);
				createNode(POINT, parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);

			case TIdentifier(s) if (isKeyword(s, "layers")):
				advance();
				if (match(TOpen)) expect(TClosed);
				createNode(LAYERS, parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);

			case TIdentifier(s) if (isKeyword(s, "ext")):
				final extLine = peekToken().line;
				advance();
				final pointAt = peekToken();
				final pointName = expectIdentifierOrString();
				if (pointName == "view3d")
					errorAtLine(pointAt.line, pointAt.col, 'view3d is an element of the language, written without ext: view3d("name", width: w, height: h)');
				if (pointName == "model3d")
					errorAtLine(pointAt.line, pointAt.col, 'model3d is an element of the language, written without ext: model3d("file.glb", size: 96)');
				final extArgs = parseExtArgs(pointName);
				createNode(EXTENSION(pointName, extArgs, extLine), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);

			case TIdentifier(s) if (isKeyword(s, "view3d")):
				final viewLine = peekToken().line;
				advance();
				createNode(VIEW3D(parseView3D(viewLine)), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);

			case TIdentifier(s) if (isKeyword(s, "model3d")):
				final modelLine = peekToken().line;
				advance();
				createNode(MODEL3D(parseModel3D(modelLine)), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);

			case TIdentifier(s) if (isKeyword(s, "mask")):
				advance();
				expect(TOpen);
				final w = parseIntegerOrReference();
				expect(TComma);
				final h = parseIntegerOrReference();
				expect(TClosed);
				createNode(MASK(w, h), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);

			case TIdentifier(s) if (isKeyword(s, "spacer")):
				advance();
				expect(TOpen);
				final spacerW = parseIntegerOrReference();
				expect(TComma);
				final spacerH = parseIntegerOrReference();
				expect(TClosed);
				createNode(SPACER(spacerW, spacerH), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);

			case TIdentifier(s) if (isKeyword(s, "slot")):
				advance();
				if (updatableName.match(UNTObject(null)))
					error("slot requires a #name prefix");
				if (match(TOpen)) {
					final parsed = parseDefines();
					// Parameterized slots are an isolated scope: save the outer
					// scope state (activeDefs/scopeVars/namedElements are parser
					// instance fields, currentDefs is this function's local),
					// install the slot's scope, then restore after parseNodes()
					// consumes the body. Without this push/pop, the slot's param
					// list replaces the outer scope and nothing following the
					// slot inside the same block can see the enclosing
					// programmable's params, repeatable loop vars, or @final vars.
					slotSavedCurrentDefs = currentDefs;
					slotSavedActiveDefs = activeDefs;
					slotSavedScopeVars = scopeVars;
					slotSavedActiveFinals = activeFinals;
					slotSavedActiveFinalNames = activeFinalNames;
					slotSavedNamedElements = namedElements;
					slotScopeSaved = true;
					currentDefs = parsed.defs;
					activeDefs = parsed.defs;
					// Enclosing @final constants stay visible inside the slot body —
					// the builder merges them into the slot's param map, and
					// buildSlotContent replays them for setParameter rebuilds.
					// Enclosing params and loop vars stay hidden: a slot rebuild
					// only receives the slot's own parameters.
					scopeVars = slotSavedActiveFinalNames != null ? slotSavedActiveFinalNames.copy() : [];
					activeFinals = new Map();
					if (slotSavedActiveFinals != null)
						for (k => v in slotSavedActiveFinals)
							activeFinals.set(k, v);
					activeFinalNames = slotSavedActiveFinalNames != null ? slotSavedActiveFinalNames.copy() : [];
					namedElements = [];
					createNode(SLOT(parsed.defs, parsed.order), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);
				} else {
					createNode(SLOT(null, null), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);
				}

			case TIdentifier(s) if (isKeyword(s, "slotContent") || isKeyword(s, "slotcontent")):
				advance();
				// Validate: must be inside a SLOT node
				var insideSlot = false;
				var checkNode = parent;
				while (checkNode != null) {
					switch (checkNode.type) {
						case SLOT(_, _):
							insideSlot = true;
							break;
						default:
					}
					checkNode = checkNode.parent;
				}
				if (!insideSlot)
					error("slotContent can only be used inside a slot body");
				createNode(SLOT_CONTENT, parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);

			case TIdentifier(s) if (isKeyword(s, "interactive")):
				advance();
				expect(TOpen);
				final w = parseIntegerOrReference();
				expect(TComma);
				final h = parseIntegerOrReference();
				expect(TComma);
				final id = parseStringOrReference();
				var debug = false;
				var metadata:Null<Array<{key:ReferenceableValue, type:SettingValueType, value:ReferenceableValue}>> = null;
				if (match(TComma)) {
					switch (peek()) {
						case TIdentifier(d) if (isKeyword(d, "debug")):
							advance();
							debug = true;
							if (match(TComma)) {
								metadata = parseInteractiveMetadata();
							}
						default:
							metadata = parseInteractiveMetadata();
					}
				}
				expect(TClosed);
				createNode(INTERACTIVE(w, h, id, debug, metadata), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);

			case TIdentifier(s) if (isKeyword(s, "flow")):
				advance();
				expect(TOpen);
				// Parse named optional params
				var maxWidth:Null<ReferenceableValue> = null;
				var maxHeight:Null<ReferenceableValue> = null;
				var minWidth:Null<ReferenceableValue> = null;
				var minHeight:Null<ReferenceableValue> = null;
				var lineHeight:Null<ReferenceableValue> = null;
				var colWidth:Null<ReferenceableValue> = null;
				var layout:Null<MacroFlowLayout> = null;
				var paddingLeft:Null<ReferenceableValue> = null;
				var paddingRight:Null<ReferenceableValue> = null;
				var paddingTop:Null<ReferenceableValue> = null;
				var paddingBottom:Null<ReferenceableValue> = null;
				var hSpacing:Null<ReferenceableValue> = null;
				var vSpacing:Null<ReferenceableValue> = null;
				var debug = false;
				var multiline = false;
				var bgSheet:Null<ReferenceableValue> = null;
				var bgTile:Null<ReferenceableValue> = null;
				var bgMode:Null<NinePatchMode> = null;
				var overflow:Null<MacroFlowOverflow> = null;
				var fillWidth = false;
				var fillHeight = false;
				var reverse = false;
				var hAlign:Null<MacroFlowAlign> = null;
				var vAlign:Null<MacroFlowAlign> = null;
				while (!match(TClosed)) {
					eatComma();
					if (match(TClosed)) break;
					if (!isNamedParamNext()) {
						if (!match(TComma)) {
							error('unexpected token in flow parameters: ' + peek());
						}
						continue;
					}
					final pname = expectIdentifierOrString();
					expect(TColon);
					switch (pname.toLowerCase()) {
						case "maxwidth": maxWidth = parseIntegerOrReference();
						case "maxheight": maxHeight = parseIntegerOrReference();
						case "minwidth": minWidth = parseIntegerOrReference();
						case "minheight": minHeight = parseIntegerOrReference();
						case "lineheight": lineHeight = parseIntegerOrReference();
						case "colwidth": colWidth = parseIntegerOrReference();
						case "layout": layout = parseFlowOrientation();
						case "paddingleft": paddingLeft = parseIntegerOrReference();
						case "paddingright": paddingRight = parseIntegerOrReference();
						case "paddingtop": paddingTop = parseIntegerOrReference();
						case "paddingbottom": paddingBottom = parseIntegerOrReference();
						case "horizontalspacing": hSpacing = parseIntegerOrReference();
						case "verticalspacing": vSpacing = parseIntegerOrReference();
						case "padding":
							final p = parseIntegerOrReference();
							paddingLeft = p; paddingRight = p; paddingTop = p; paddingBottom = p;
						case "debug": debug = parseBool();
						case "multiline": multiline = parseBool();
						case "background":
							expectKeyword("ninepatch");
							expect(TOpen);
							bgSheet = parseStringOrReference();
							expect(TComma);
							bgTile = parseStringOrReference();
							// A flow's background stretches unless told `tile` (Heaps' Flow default).
							if (match(TComma)) {
								switch (peek()) {
									case TIdentifier(w) if (isKeyword(w, "stretch")): advance(); bgMode = NPStretch;
									case TIdentifier(w) if (isKeyword(w, "tile")): advance(); bgMode = NPTile;
									default: error('flow background: expected stretch or tile, got ' + peek());
								}
							}
							expect(TClosed);
						case "overflow": overflow = parseFlowOverflow();
						case "fillwidth": fillWidth = parseBool();
						case "fillheight": fillHeight = parseBool();
						case "reverse": reverse = parseBool();
						case "horizontalalign": hAlign = parseFlowAlign();
						case "verticalalign": vAlign = parseFlowAlign();
						default: error('unknown flow param: $pname');
					}
				}
				createNode(FLOW(maxWidth, maxHeight, minWidth, minHeight, lineHeight, colWidth, layout, paddingTop, paddingBottom, paddingLeft, paddingRight, hSpacing, vSpacing, debug, multiline, bgSheet, bgTile, overflow, fillWidth, fillHeight, reverse, hAlign, vAlign, bgMode), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);

			case TIdentifier(s) if (isKeyword(s, "programmable")):
				advance();
				// Root-only guard (matches palette/paths/curves/animatedPath): a nested
				// programmable would silently clobber the outer programmable's scope
				// (activeDefs/scopeVars/@finals/named elements) with no restore.
				if (parent != null)
					error("programmable must be a root node — programmables cannot be nested; embed one via staticRef/dynamicRef instead");
				// Check for tilegroup
				var isTileGroup = false;
				switch (peek()) {
					case TIdentifier(s2) if (isKeyword(s2, "tilegroup")):
						advance();
						isTileGroup = true;
					default:
				}
				if (updatableName.match(UNTObject(null)))
					error("programmable requires a #name prefix");
				expect(TOpen);
				final parsed = parseDefines();
				currentDefs = parsed.defs;
				activeDefs = parsed.defs;
				scopeVars = [];
				activeFinals = new Map();
				activeFinalNames = [];
				namedElements = [];
				createNode(PROGRAMMABLE(isTileGroup, parsed.defs, parsed.order), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);

			case TIdentifier(s) if (isKeyword(s, "programmable3d")):
				// #knight programmable3d(anim: [idle, walk] = idle) { model: "knight.glb" … }: a 3D thing
				// of one model, with a programmable's parameters, expressions and conditions.
				advance();
				if (parent != null)
					error("programmable3d must be a root node");
				if (updatableName.match(UNTObject(null)))
					error("programmable3d requires a #name prefix");
				if (!conditional.match(NoConditional))
					error("a programmable3d takes no condition: put it on the lines inside");
				// where a thing is named (a scene's line, an attach line, model3d) these words are read as
				// a shape, a model's file or an import: a block so named could never be put anywhere
				switch (updatableName) {
					case UNTObject(named3D) | UNTUpdatable(named3D) if (named3D != null
						&& (SHAPES_3D.exists(named3D.toLowerCase()) || isKeyword(named3D, "model") || isKeyword(named3D, "external"))):
						error('a programmable3d cannot be named "$named3D": where a thing is named, that word is a shape ($SHAPES_3D_SAID), a model\'s file (model("file")) or an import (external(alias))');
					default:
				}
				final line3D = peekToken().line;
				expect(TOpen);
				final parsed3D = parseDefines();
				currentDefs = parsed3D.defs;
				activeDefs = parsed3D.defs;
				scopeVars = [];
				activeFinals = new Map();
				activeFinalNames = [];
				namedElements = [];
				expect(TCurlyOpen);
				final def3D = parseProgrammable3D(parsed3D.defs, parsed3D.order, line3D);
				return createNode(PROGRAMMABLE3D(def3D), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);

			case TIdentifier(s) if (parent == null && (isKeyword(s, "look") || isKeyword(s, "camera") || isKeyword(s, "scene"))
				&& tpos + 1 < tokens.length && tokens[tpos + 1].type.match(TOpen)):
				// #dusk look(time: [day, night] = day) { … }, #eye camera() { … }, #menu scene() { … }:
				// what a 3D scene is lit with, seen through and set with, each with a programmable's parameters.
				advance();
				final word = s.toLowerCase();
				final kind3D:Block3DKind = word == "look" ? B3Look : word == "camera" ? B3Camera : B3Scene;
				if (updatableName.match(UNTObject(null)))
					error('$word requires a #name prefix');
				if (!conditional.match(NoConditional))
					error('a $word takes no condition: put it on the lines inside');
				final lineB3 = peekToken().line;
				expect(TOpen);
				final parsedB3 = parseDefines();
				currentDefs = parsedB3.defs;
				activeDefs = parsedB3.defs;
				scopeVars = [];
				activeFinals = new Map();
				activeFinalNames = [];
				namedElements = [];
				expect(TCurlyOpen);
				final defB3 = parseBlock3D(kind3D, parsedB3.defs, parsedB3.order, lineB3);
				return createNode(BLOCK3D(kind3D, defB3), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);

			case TIdentifier(s) if (parent == null && isKeyword(s, "particles3d")):
				// #sparks particles3d { count: 40  emit: cone(25)  gravity: 0, 0, -9.8 }: pieces in a 3D scene
				advance();
				if (updatableName.match(UNTObject(null)))
					error("particles3d requires a #name prefix");
				if (!conditional.match(NoConditional))
					error("a particles3d takes no condition: put it on the particles line of a programmable3d");
				final lineP3 = peekToken().line;
				expect(TCurlyOpen);
				// it has no parameters: a `$name` in it is refused here, not when it is built
				activeDefs = new Map();
				final defP3 = parseParticles3D(lineP3);
				return createNode(PARTICLES3D(defP3), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);

			case TIdentifier(s) if (isKeyword(s, "layouts")):
				advance();
				refuseBlockName("layouts", updatableName);
				expect(TCurlyOpen);
				final layoutsDef = parseLayouts();
				final n = createNode(RELATIVE_LAYOUTS(layoutsDef), parent, conditional, scale, rotation, alpha, tint, layerIndex, switch (updatableName) {
					case UNTObject(_): UNTObject(defaultLayoutNodeName);
					case UNTUpdatable(_): UNTUpdatable(defaultLayoutNodeName);
					case UNTIndexed(_, _): UNTObject(defaultLayoutNodeName);
					case UNTIndexed2D(_, _, _): UNTObject(defaultLayoutNodeName);
				});
				return n; // skip position/children parsing

			case TIdentifier(s) if (isKeyword(s, "particles")):
				advance();
				expect(TCurlyOpen);
				final p = parseParticles();
				final n = createNode(PARTICLES(p), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);
				return n;

			case TIdentifier(s) if (isKeyword(s, "staticRef")):
				advance();
				expect(TOpen);
				var extRef:Null<String> = null;
				switch (peek()) {
					case TIdentifier(s2) if (isKeyword(s2, "external")):
						advance();
						expect(TOpen);
						extRef = externalAlias();
						expect(TClosed);
						expect(TComma);
					default:
				}
				final refToken = peekToken();
				final progRef = expectReferenceOrIdentifierAsRV();
				validateRefTargetParam("staticRef", extRef, progRef, refToken, currentDefs);
				var params:Map<String, ReferenceableValue> = new Map();
				var hidden:Null<HiddenLayers> = null;
				if (match(TComma)) {
					final args = parseReferenceParams("staticRef");
					params = args.params;
					hidden = args.hidden;
				}
				expect(TClosed);
				final refNode = createNode(STATIC_REF(extRef, progRef, params), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);
				if (hidden != null)
					refNode.hiddenLayers = hidden;
				refNode;

			case TIdentifier(s) if (isKeyword(s, "dynamicRef")):
				advance();
				expect(TOpen);
				var extRef:Null<String> = null;
				switch (peek()) {
					case TIdentifier(s2) if (isKeyword(s2, "external")):
						advance();
						expect(TOpen);
						extRef = externalAlias();
						expect(TClosed);
						expect(TComma);
					default:
				}
				final refToken = peekToken();
				final progRef = expectReferenceOrIdentifierAsRV();
				validateRefTargetParam("dynamicRef", extRef, progRef, refToken, currentDefs);
				var params:Map<String, ReferenceableValue> = new Map();
				var hidden:Null<HiddenLayers> = null;
				if (match(TComma)) {
					final args = parseReferenceParams("dynamicRef");
					params = args.params;
					hidden = args.hidden;
				}
				expect(TClosed);
				final refNode = createNode(DYNAMIC_REF(extRef, progRef, params), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);
				if (hidden != null)
					refNode.hiddenLayers = hidden;
				refNode;

			case TIdentifier(s) if (isKeyword(s, "placeholder")):
				advance();
				expect(TOpen);
				final type = switch (peek()) {
					case TIdentifier(s2) if (isKeyword(s2, "error")): advance(); PHError;
					case TIdentifier(s2) if (isKeyword(s2, "nothing")): advance(); PHNothing;
					default: PHTileSource(parseTileSource());
				}
				expect(TComma);
				var source:PlaceholderReplacementSource = null;
				switch (peek()) {
					case TIdentifier(s2) if (isKeyword(s2, "callback")):
						advance();
						expect(TOpen);
						final name = parseStringOrReference();
						if (match(TComma)) {
							final idx = parseIntegerOrReference();
							expect(TClosed);
							source = PRSCallbackWithIndex(name, idx);
						} else {
							expect(TClosed);
							source = PRSCallback(name);
						}
					case TIdentifier(s2) if (isKeyword(s2, "builderparameter")):
						advance();
						expect(TOpen);
						final name = parseStringOrReference();
						expect(TClosed);
						source = PRSBuilderParameterSource(name);
					default:
						error("expected callback or builderParameter");
				}
				expect(TClosed);
				createNode(PLACEHOLDER(type, source), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);

			case TIdentifier(s) if (isKeyword(s, "repeatable2d")):
				advance();
				expect(TOpen);
				final varNameX = expectReferenceOrIdentifier();
				expect(TComma);
				final varNameY = expectReferenceOrIdentifier();
				expect(TComma);
				final repeatTypeX = parseRepeatIterator(currentDefs);
				expect(TComma);
				final repeatTypeY = parseRepeatIterator(currentDefs);
				expect(TClosed);
				validateLoopVarName(varNameX, currentDefs, "repeatable2d");
				validateLoopVarName(varNameY, currentDefs, "repeatable2d");
				if (varNameX == varNameY)
					error('repeatable2d loop variables must be distinct, got $$' + varNameX + ' twice');
				final iterVarsX = iteratorOutputVars(repeatTypeX);
				final iterVarsY = iteratorOutputVars(repeatTypeY);
				for (v in iterVarsX) {
					validateLoopVarName(v, currentDefs, "repeatable2d iterator");
					if (v == varNameX || v == varNameY)
						error('repeatable2d iterator output $$' + v + ' collides with loop variable $$' + v);
				}
				for (v in iterVarsY) {
					validateLoopVarName(v, currentDefs, "repeatable2d iterator");
					if (v == varNameX || v == varNameY)
						error('repeatable2d iterator output $$' + v + ' collides with loop variable $$' + v);
					if (iterVarsX.indexOf(v) >= 0)
						error('repeatable2d iterator outputs collide on $$' + v);
				}
				if (iterVarsX.length == 2 && iterVarsX[0] == iterVarsX[1])
					error('repeatable2d X iterator outputs collide on $$' + iterVarsX[0]);
				if (iterVarsY.length == 2 && iterVarsY[0] == iterVarsY[1])
					error('repeatable2d Y iterator outputs collide on $$' + iterVarsY[0]);
				createNode(REPEAT2D(varNameX, varNameY, repeatTypeX, repeatTypeY), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);

			case TIdentifier(s) if (isKeyword(s, "repeatable")):
				advance();
				expect(TOpen);
				final varName = expectReferenceOrIdentifier();
				expect(TComma);
				final repeatType = parseRepeatIterator(currentDefs);
				expect(TClosed);
				validateLoopVarName(varName, currentDefs, "repeatable");
				final iterVars = iteratorOutputVars(repeatType);
				for (v in iterVars) {
					validateLoopVarName(v, currentDefs, "repeatable iterator");
					if (v == varName)
						error('repeatable iterator output $$' + v + ' collides with loop variable $$' + varName);
				}
				if (iterVars.length == 2 && iterVars[0] == iterVars[1])
					error('repeatable iterator outputs collide on $$' + iterVars[0]);
				createNode(REPEAT(varName, repeatType), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);

			case TIdentifier(s) if (isKeyword(s, "stateanim")):
				advance();
				// Check if construct variant (stateAnim construct(...))
				switch (peek()) {
					case TIdentifier(s2) if (isKeyword(s2, "construct")):
						advance();
						expect(TOpen);
						final initialState = parseStringOrReference();
						eatComma();
						// Check for optional externallyDriven flag
						var externallyDriven = false;
						switch (peek()) {
							case TIdentifier(s3) if (isKeyword(s3, "externallydriven")):
								advance();
								externallyDriven = true;
								eatComma();
							default:
						}
						final constructs = parseStateAnimConstruct();
						createNode(STATEANIM_CONSTRUCT(initialState, constructs, externallyDriven), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);
					default:
						expect(TOpen);
						// the file as any string: written out, or built from parameters and loop variables
						final filename = parseStringOrReference();
						expect(TComma);
						final initialState = parseStringOrReference();
						var selector:Map<String, ReferenceableValue> = new Map();
						var seek:Null<StateAnimSeek> = null;
						var hidden:Null<HiddenLayers> = null;
						while (match(TComma)) {
							final keyLine = peekToken().line;
							final key = expectIdentifierOrString();
							// The stateanim's own arguments: `frame: $k` / `progress: $t` with a colon, `hide => [a, b]`
							// with a list. Any other `key => value` selects a state of the .anim (one named hide too)
							if (match(TColon)) {
								final isFrame = isKeyword(key, "frame");
								if (!isFrame && !isKeyword(key, "progress"))
									error('stateanim: unknown argument "$key:" (frame: $$k or progress: $$t hold it at a frame); a state of the .anim is selected with $key => value');
								if (seek != null)
									error('stateanim: frame: and progress: say where it is held: give one of them, once');
								seek = isFrame ? SAFrame(parseIntegerOrReference()) : SAProgress(parseFloatOrReference());
								continue;
							}
							expect(TArrow);
							if (isKeyword(key, "hide") && peek().match(TBracketOpen)) {
								if (hidden != null)
									error('stateanim: hide => [...] given twice: name every layer in one list');
								hidden = parseHiddenLayers("stateanim", keyLine);
								continue;
							}
							final val = parseStringOrReference();
							selector.set(key, val);
						}
						expect(TClosed);
						final animNode = createNode(STATEANIM(filename, initialState, selector, seek), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);
						if (hidden != null)
							animNode.hiddenLayers = hidden;
						animNode;
				}

			case TIdentifier(s) if (isKeyword(s, "tilegroup")):
				advance();
				createNode(TILEGROUP, parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);

			case TIdentifier(s) if (isKeyword(s, "graphics")):
				advance();
				expect(TOpen);
				final elements = parseGraphicsElements();
				createNode(GRAPHICS(elements), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);

			case TIdentifier(s) if (isKeyword(s, "cursor")):
				// #name cursor { pointer: sheet("ui", "hand"), hot: 3, 1  sword: file("sword.png") }
				// Bitmap cursors from the file's art; the screen manager registers them by name
				// when the file loads, so `cursor => "sword"` on an interactive finds them.
				advance();
				if (currentName == null) error("cursor requires a #name");
				if (parent != null) error("cursor must be a root node");
				expect(TCurlyOpen);
				final cursors:Array<CursorDef> = [];
				while (!match(TCurlyClosed)) {
					final entryLine = peekToken().line;
					final cursorName = expectIdentifierOrString();
					expect(TColon);
					final cursorTile = parseTileSource();
					var hotX = 0, hotY = 0;
					if (match(TComma)) {
						expectKeyword("hot");
						expect(TColon);
						hotX = parseInteger();
						expect(TComma);
						hotY = parseInteger();
					}
					if (hotX < 0 || hotY < 0) error('cursor "$cursorName": hot: x, y must not be negative');
					for (c in cursors)
						if (c.name.toLowerCase() == cursorName.toLowerCase()) error('cursor "$cursorName" is defined twice');
					cursors.push({name: cursorName, tile: cursorTile, hotX: hotX, hotY: hotY, line: entryLine});
					match(TSemiColon);
				}
				if (cursors.length == 0) error("cursor block has no cursors (name: tileSource[, hot: x, y])");
				final cursorNode = createNode(CURSORS(cursors), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);
				return cursorNode;

			case TIdentifier(s) if (isKeyword(s, "sounds")):
				// #ui sounds { bus: ui  click { file: "sound/click.wav" }  … }: a bank of sounds
				// the screen manager's `audio` plays by name (`ui.click`) once the file loads.
				advance();
				if (currentName == null) error("sounds requires a #name");
				if (parent != null) error("sounds must be a root node");
				expect(TCurlyOpen);
				final soundsDef = parseSounds(currentName);
				return createNode(SOUNDS(soundsDef), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);

			case TIdentifier(s) if (isKeyword(s, "mix")):
				// #main mix { bus sfx { voices: 24 }  vca Effects: sfx, ui  snapshot paused { sfx: pause, fade: 200ms } }
				advance();
				if (currentName == null) error("mix requires a #name");
				if (parent != null) error("mix must be a root node");
				expect(TCurlyOpen);
				final mixDef = parseMix(currentName);
				return createNode(MIX(mixDef), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);

			case TIdentifier(s) if (isKeyword(s, "music")):
				// #music music { bus: music  track title { file: "music/title.mp3", loop: yes } }
				advance();
				if (currentName == null) error("music requires a #name");
				if (parent != null) error("music must be a root node");
				expect(TCurlyOpen);
				final musicDef = parseMusic(currentName);
				return createNode(MUSIC(musicDef), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);

			case TIdentifier(s) if (isKeyword(s, "palette")):
				advance();
				if (currentName == null) error("palette requires a #name");
				if (parent != null) error("palette must be a root node");
				// Three forms: palette { colors }, palette(2d:width) { colors }, palette(file:filename)
				final paletteNode:Node = switch (peek()) {
					case TOpen:
						advance();
						switch (peek()) {
							case TInteger("2"):
								// `2d` lexes as TInteger("2") + TIdentifier("d") — identifiers
								// cannot start with a digit — so match the token pair.
								advance();
								switch (peek()) {
									case TIdentifier(d) if (d.toLowerCase() == "d"):
										advance();
									default:
										error("expected 2d or file in palette()");
								}
								expect(TColon);
								final width = parseInteger();
								expect(TClosed);
								expect(TCurlyOpen);
								final colors = parseColorsList(TCurlyClosed);
								createNode(PALETTE(PaletteColors2D(colors, width)), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);
							case TIdentifier(s2) if (isKeyword(s2, "file")):
								advance();
								expect(TColon);
								final filename = parseStringOrReference();
								expect(TClosed);
								createNode(PALETTE(PaletteImageFile(filename)), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);
							default:
								error("expected 2d or file in palette()");
						}
					case TCurlyOpen:
						advance();
						final colors = parseColorsList(TCurlyClosed);
						createNode(PALETTE(PaletteColors(colors)), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);
					default:
						error("expected { or ( after palette");
				};
				return paletteNode;

			case TIdentifier(s) if (isKeyword(s, "pixels")):
				advance();
				expect(TOpen);
				final shapes = parsePixelShapes();
				createNode(PIXELS(shapes), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);

			case TIdentifier(s) if (isKeyword(s, "paths")):
				advance();
				refuseBlockName("paths", updatableName);
				if (currentName == null) currentName = "paths";
				if (parent != null) error("paths must be a root node");
				expect(TCurlyOpen);
				final pathsDef = parsePaths();
				final n = createNode(PATHS(pathsDef), parent, conditional, scale, rotation, alpha, tint, layerIndex, switch (updatableName) {
					case UNTObject(_): UNTObject(defaultPathNodeName);
					case UNTUpdatable(_): UNTUpdatable(defaultPathNodeName);
					case UNTIndexed(_, _): UNTObject(defaultPathNodeName);
					case UNTIndexed2D(_, _, _): UNTObject(defaultPathNodeName);
				});
				return n;

			case TIdentifier(s) if (isKeyword(s, "animated_path") || isKeyword(s, "animatedPath") || isKeyword(s, "animatedpath")):
				advance();
				if (currentName == null) error("animated_path requires a #name");
				if (parent != null) error("animated_path must be a root node");
				expect(TCurlyOpen);
				final apDef = parseAnimatedPath();
				final n = createNode(ANIMATED_PATH(apDef), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);
				return n;

			case TIdentifier(s) if (isKeyword(s, "curves")):
				advance();
				refuseBlockName("curves", updatableName);
				if (currentName == null) currentName = "curves";
				if (parent != null) error("curves must be a root node");
				expect(TCurlyOpen);
				final curvesDef = parseCurves();
				final n = createNode(CURVES(curvesDef), parent, conditional, scale, rotation, alpha, tint, layerIndex, switch (updatableName) {
					case UNTObject(_): UNTObject(defaultCurveNodeName);
					case UNTUpdatable(_): UNTUpdatable(defaultCurveNodeName);
					case UNTIndexed(_, _): UNTObject(defaultCurveNodeName);
					case UNTIndexed2D(_, _, _): UNTObject(defaultCurveNodeName);
				});
				return n;

			case TIdentifier(s) if (isKeyword(s, "tileset")):
				advance();
				if (currentName == null) error("tileset requires a #name");
				if (parent != null) error("tileset must be a root node");
				expect(TCurlyOpen);
				final n = createNode(TILESET(parseTileset()), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);
				return n;

			case TIdentifier(s) if (isKeyword(s, "tilemap")):
				advance();
				switch (peek()) {
					case TCurlyOpen: // #name tilemap { … }: a map
						if (currentName == null) error("tilemap requires a #name");
						if (parent != null) error("a tilemap { } definition must be a root node; place it with tilemap(name)");
						final tilemapLine = peekToken().line;
						advance();
						final tmDef:TilemapDef = {
							tileset: "",
							width: 0,
							height: 0,
							legend: new Map(),
							terrain: [],
							levels: [],
							levelLegend: new Map(),
							levelPlatforms: new Map(),
							layers: [],
							marks: [],
							line: tilemapLine,
						};
						final n = createNode(TILEMAP(tmDef), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);
						parseTilemap(tmDef, n, currentDefs);
						return n;
					default: // tilemap(name) or tilemap(external(file), name): places a map
						expect(TOpen);
						// tilemap(fill(…)): a map of one terrain made here (a map may be named fill: then no "(" follows)
						final isFill = switch [peek(), tpos + 1 < tokens.length ? tokens[tpos + 1].type : TEof] {
							case [TIdentifier(f), TOpen] if (isKeyword(f, "fill")): true;
							default: false;
						};
						if (isFill) {
							advance();
							final fill = parseTilemapFill();
							expect(TClosed);
							createNode(TILEMAP_FILL(fill.extRef, fill.tileset, fill.terrain, fill.cols, fill.rows), parent, conditional, scale, rotation, alpha, tint,
								layerIndex, updatableName);
						} else {
							var extRef:Null<String> = null;
							switch (peek()) {
								case TIdentifier(s2) if (isKeyword(s2, "external")):
									advance();
									expect(TOpen);
									extRef = externalAlias();
									expect(TClosed);
									expect(TComma);
								default:
							}
							final mapName = expectIdentifierOrString();
							expect(TClosed);
							createNode(TILEMAP_REF(extRef, mapName), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);
						}
				}

			case TIdentifier(s) if (isKeyword(s, "autotile")):
				advance();
				if (currentName == null) error("autotile requires a #name");
				if (parent != null) error("autotile must be a root node");
				expect(TCurlyOpen);
				final atDef = parseAutotile();
				final n = createNode(AUTOTILE(atDef), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);
				return n;

			case TIdentifier(s) if (isKeyword(s, "atlas2")):
				advance();
				if (currentName == null) error("atlas2 requires a #name");
				if (parent != null) error("atlas2 must be a root node");
				final a2Def = parseAtlas2();
				final n = createNode(ATLAS2(a2Def), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);
				return n;

			case TIdentifier(s) if (isKeyword(s, "data")):
				advance();
				if (currentName == null) error("data requires a #name");
				if (parent != null) error("data must be a root node");
				expect(TCurlyOpen);
				final dataDef = parseData();
				final n = createNode(DATA(dataDef), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);
				return n;

			// Standalone graphics shortcuts: rect(), line(), circle(), polygon(), ellipse(), roundrect()
			case TIdentifier(s) if (isKeyword(s, "rect") || isKeyword(s, "circle") || isKeyword(s, "line")
				|| isKeyword(s, "polygon") || isKeyword(s, "ellipse") || isKeyword(s, "roundrect") || isKeyword(s, "arc")):
				advance();
				// These are shorthand for graphics(shape(...))
				// parseGraphics* functions call parseOptionalElementPos() which would consume the node position.
				// We use element.pos as the node position instead.
				final element = switch (s.toLowerCase()) {
					case "rect": parseGraphicsRect();
					case "circle": parseGraphicsCircle();
					case "line": parseGraphicsLine();
					case "polygon": parseGraphicsPolygon();
					case "ellipse": parseGraphicsEllipse();
					case "roundrect": parseGraphicsRoundRect();
					case "arc": parseGraphicsArc();
					default: error('unexpected graphics shorthand: $s'); null;
				};
				// Extract the element position as node position, reset element pos to ZERO
				final nodePos = element.pos;
				element.pos = ZERO;
				final n = createNode(GRAPHICS([element]), parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);
				n.pos = nodePos;
				eatSemicolon();
				return n;

			case TIdentifier(s) if (isKeyword(s, "transition")):
				advance();
				// Modifiers were previously parsed and silently discarded — the block
				// is declarative and unconditional.
				if (!conditional.match(NoConditional) || alpha != null || scale != null || rotation != null || tint != null || layerIndex != -1 || hasFlowProps)
					error("@ modifiers are not supported on transition {} — transition declarations are unconditional");
				expect(TCurlyOpen);
				if (parent == null) error("transition must be inside a programmable");
				final transParamDefs = switch (parent.type) {
					case PROGRAMMABLE(_, defs, _): defs;
					default: error("transition block only valid inside programmable"); null;
				}
				if (parent.transitions == null) parent.transitions = new Map();
				while (!match(TCurlyClosed)) {
					final paramName = expectIdentifierOrString();
					if (transParamDefs != null && !transParamDefs.exists(paramName))
						error('transition references unknown parameter "$paramName"');
					expect(TColon);
					final transType = parseTransitionType();
					if (parent.transitions.exists(paramName))
						error('duplicate transition for parameter "$paramName"');
					parent.transitions.set(paramName, transType);
					// Warn if slide() transition is used inside a flow() ancestor
					switch (transType) {
						case TransSlide(_, _, _, _):
							var p = parent.parent;
							while (p != null) {
								switch (p.type) {
									case FLOW(_, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _, _):
										#if MULTIANIM_DEV
										trace('Warning: $sourceName: slide() transition inside flow() may not work as expected — flow recalculates child positions each frame');
										#end
										break;
									default:
								}
								p = p.parent;
							}
						default:
					}
					eatComma();
				}
				return null;

			case TIdentifier(s) if (isKeyword(s, "settings")):
				advance();
				// Modifiers were previously parsed and silently discarded — the block
				// is declarative and unconditional.
				if (!conditional.match(NoConditional) || alpha != null || scale != null || rotation != null || tint != null || layerIndex != -1 || hasFlowProps)
					error("@ modifiers are not supported on settings {} — settings are static and unconditional");
				expect(TCurlyOpen);
				if (parent == null) error("settings must have a parent");
				if (parent.settings == null) parent.settings = new Map();
				while (!match(TCurlyClosed)) {
					var key = expectIdentifierOrString();
					// Support dotted keys for sub-component targeting: item.fontColor, scrollbar.thickness
					if (match(TDot)) {
						final suffix = expectIdentifierOrString();
						key = key + "." + suffix;
					}
					switch (peek()) {
						case TColon:
							advance();
							final tv = parseTypedSettingValue();
							if (parent.settings.exists(key)) error('setting $key already defined');
							parent.settings.set(key, {type: tv.type, value: tv.value});
						case TArrow:
							advance();
							final value = parseAnything();
							if (parent.settings.exists(key)) error('setting $key already defined');
							parent.settings.set(key, {type: inferSettingType(value), value: value});
						default:
							error('expected :type=> or => after setting key');
					}
					eatComma();
				}
				return null;

			case TCurlyOpen if (!conditional.match(NoConditional)):
				// Conditional block: @(cond) { ... }, @else { ... }, @default { ... }
				advance();
				final wrapper = createNode(POINT, parent, conditional, scale, rotation, alpha, tint, layerIndex, updatableName);
				parseNodes(wrapper, currentDefs);
				finishTransform(wrapper, scale, scaleY, flipX, flipY);
				return wrapper;

			case TIdentifier(s) if (isKeyword(s, "export")):
				// Not a kind: the export marker, met where parseNodes does not take it
				error(parent == null
					? "export goes right after a root block's #name, before its kind: #name export programmable(...)"
					: "only a root block can be exported — export goes between a root block's #name and its kind: #name export programmable(...)");

			default:
				error('expected valid node type, got ' + peek());
		}

		// Apply per-element flow properties parsed from @ prefix
		if (hasFlowProps)
			node.flowProperties = NodeFlowPropertiesTools.create(flowHAlign, flowVAlign, flowOffsetX, flowOffsetY, flowIsAbsolute);

		// Position or children
		switch (peek()) {
			case TColon:
				advance();
				node.pos = parseXY();
				eatSemicolon();
				switch (peek()) {
					case TCurlyOpen:
						// `elem(...): x, y { filter: ... }`: the block would be read as a node of its own.
						error("an element with a { } block takes its position inside the block as pos: x, y, not before it: text(...) { filter: outline(...)  pos: 15, 94 }");
					default:
				}
			case TSemiColon:
				advance();
				node.pos = ZERO;
			case TCurlyOpen:
				advance();
				// Track loop variables in scope for repeatable/repeatable2d bodies
				var loopVarsToPop = 0;
				if (scopeVars != null) {
					switch (node.type) {
						case REPEAT(varName, repeatType):
							scopeVars.push(varName);
							loopVarsToPop = 1;
							// Also track iterator output variables
							switch (repeatType) {
								case TilesIterator(bitmapVar, tilenameVar, _, _):
									scopeVars.push(bitmapVar); loopVarsToPop++;
									if (tilenameVar != null) { scopeVars.push(tilenameVar); loopVarsToPop++; }
								case StateAnimIterator(bitmapVar, _, _, _):
									scopeVars.push(bitmapVar); loopVarsToPop++;
								case ArrayIterator(valueVar, _):
									scopeVars.push(valueVar); loopVarsToPop++;
								default:
							}
						case REPEAT2D(varNameX, varNameY, repeatTypeX, repeatTypeY):
							scopeVars.push(varNameX);
							scopeVars.push(varNameY);
							loopVarsToPop = 2;
							for (v in iteratorOutputVars(repeatTypeX)) { scopeVars.push(v); loopVarsToPop++; }
							for (v in iteratorOutputVars(repeatTypeY)) { scopeVars.push(v); loopVarsToPop++; }
						default:
					}
				}
				parseNodes(node, currentDefs);
				for (_ in 0...loopVarsToPop) scopeVars.pop();
			case TEof:
				error("unexpected end of file");
			default:
				error('expected : or { or ;, got ' + peek());
		}

		// Restore the outer scope saved by a parameterized slot — must run for ALL
		// terminators. A bodyless slot (`: x,y` / `;`) has no `{` branch, and leaving
		// the slot's param scope installed makes every following sibling lose the
		// enclosing programmable's params, loop vars, and @finals.
		if (slotScopeSaved) {
			currentDefs = slotSavedCurrentDefs;
			activeDefs = slotSavedActiveDefs;
			scopeVars = slotSavedScopeVars;
			activeFinals = slotSavedActiveFinals;
			activeFinalNames = slotSavedActiveFinalNames;
			namedElements = slotSavedNamedElements;
			slotScopeSaved = false;
		}

		finishTransform(node, scale, scaleY, flipX, flipY);
		return node;
	}

	/**
		A node's scale and flips once it is read: the prefix's (`@scale(sx, sy)`, `@flipX`) with its
		block's (`scale:`, `flipX:`), the block's winning where both say. A bitmap keeps its flips
		(`node.flipX`/`flipY`: its picture mirrored where it is drawn); on anything else a flip becomes a
		negative scale on that axis, about its origin, so each backend's scale handling draws it.
	**/
	function finishTransform(node:Node, prefixScale:Null<ReferenceableValue>, prefixScaleY:Null<ReferenceableValue>, prefixFlipX:Bool,
			prefixFlipY:Bool):Void {
		// the prefix's y scale while the x scale is still the prefix's (a block's `scale:` sets both)
		if (prefixScaleY != null && prefixScale != null && node.scale == prefixScale && node.scaleY == null)
			node.scaleY = prefixScaleY;
		final fx:Bool = node.flipX ?? prefixFlipX;
		final fy:Bool = node.flipY ?? prefixFlipY;
		if (node.type.match(BITMAP(_, _, _))) {
			node.flipX = fx ? true : null;
			node.flipY = fy ? true : null;
			return;
		}
		node.flipX = null;
		node.flipY = null;
		if (!fx && !fy) return;
		final sx:ReferenceableValue = node.scale ?? RVFloat(1.0);
		final sy:ReferenceableValue = node.scaleY ?? sx;
		node.scale = fx ? negated(sx) : sx;
		node.scaleY = fy ? negated(sy) : sy;
	}

	static function negated(v:ReferenceableValue):ReferenceableValue {
		return switch v {
			case RVFloat(f): RVFloat(-f);
			case RVInteger(i): RVInteger(-i);
			default: EBinop(OpMul, RVFloat(-1.0), RVParenthesis(v));
		}
	}

	// ===================== Repeat Iterator =====================

	/** A `range` step. A literal 0 never advances (the builder's iteration count divides by
	 *  it), so it is rejected here; a `$param` step of 0 is caught when the range is built. */
	function parseRangeStep():ReferenceableValue {
		final step = parseIntegerOrReference();
		switch (step) {
			case RVInteger(0): error("range step must not be 0");
			default:
		}
		return step;
	}

	/** +1 or -1: the direction a `range` step counts in. Folded for a literal step, otherwise
	 *  an expression resolved with the step (`$step < 0 ? -1 : 1`). */
	static function rangeStepDirection(step:ReferenceableValue):ReferenceableValue {
		return switch (step) {
			case RVInteger(s): RVInteger(s < 0 ? -1 : 1);
			default: RVTernary(EBinop(OpLess, step, RVInteger(0)), RVInteger(-1), RVInteger(1));
		};
	}

	function parseRepeatIterator(defs:ParametersDefinitions):RepeatType {
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "step")):
				advance();
				expect(TOpen);
				final count = parseIntegerOrReference();
				expect(TComma);
				// Parse named params dx:, dy:
				var dx:Null<ReferenceableValue> = null;
				var dy:Null<ReferenceableValue> = null;
				while (!match(TClosed)) {
					eatComma();
					if (match(TClosed)) break;
					final pname = expectIdentifierOrString();
					expect(TColon);
					switch (pname.toLowerCase()) {
						case "dx": dx = parseIntegerOrReference();
						case "dy": dy = parseIntegerOrReference();
						default: error('unknown step param: $pname');
					}
				}
				return StepIterator(dx, dy, count);
			case TIdentifier(s) if (isKeyword(s, "layout")):
				advance();
				expect(TOpen);
				final layoutName = expectIdentifierOrString();
				if (match(TComma))
					error('layout iterator takes a single argument: layout("$layoutName"). The two-argument form is no longer supported');
				expect(TClosed);
				return LayoutIterator(layoutName);
			case TIdentifier(s) if (isKeyword(s, "array")):
				advance();
				expect(TOpen);
				final valueVar = expectReferenceOrIdentifier();
				expect(TComma);
				final arrayName = expectReferenceOrIdentifier();
				expect(TClosed);
				return ArrayIterator(valueVar, arrayName);
			case TIdentifier(s) if (isKeyword(s, "range")):
				advance();
				expect(TOpen);
				switch (peek()) {
					case TIdentifier(fromId) if (isKeyword(fromId, "from")):
						// Named syntax: range(from: X, to: Y) or range(from: X, until: Y [, step: S])
						advance();
						expect(TColon);
						final start = parseIntegerOrReference();
						expect(TComma);
						final endKeyword = expectIdentifierOrString();
						expect(TColon);
						final endVal = parseIntegerOrReference();
						final inclusive = switch (endKeyword.toLowerCase()) {
							case "to": true;
							case "until": false;
							default: error('expected "to" or "until", got "$endKeyword"'); false;
						};
						var step:ReferenceableValue = RVInteger(1);
						if (match(TComma)) {
							final stepKeyword = expectIdentifierOrString();
							if (!isKeyword(stepKeyword, "step")) error('expected "step", got "$stepKeyword"');
							expect(TColon);
							step = parseRangeStep();
						}
						expect(TClosed);
						// `to:` is inclusive in either direction: the exclusive end is one past it
						// in the step's direction (+1 counting up, -1 counting down)
						final end = inclusive ? EBinop(OpAdd, endVal, rangeStepDirection(step)) : endVal;
						return RangeIterator(start, end, step);
					default:
						// Positional syntax: range(start, end [, step])
						final start = parseIntegerOrReference();
						expect(TComma);
						final end = parseIntegerOrReference();
						if (match(TComma)) {
							final step = parseRangeStep();
							expect(TClosed);
							return RangeIterator(start, end, step);
						}
						expect(TClosed);
						return RangeIterator(start, end, RVInteger(1));
				}
			case TIdentifier(s) if (isKeyword(s, "stateanim")):
				advance();
				expect(TOpen);
				final bitmapVar = expectReferenceOrIdentifier();
				expect(TComma);
				final animFile = expectIdentifierOrString();
				expect(TComma);
				final animName = parseStringOrReference();
				var selector:Map<String, ReferenceableValue> = new Map();
				while (match(TComma)) {
					final key = expectIdentifierOrString();
					expect(TArrow);
					final val = parseStringOrReference();
					selector.set(key, val);
				}
				expect(TClosed);
				return StateAnimIterator(bitmapVar, animFile, animName, selector);
			case TIdentifier(s) if (isKeyword(s, "tiles")):
				advance();
				expect(TOpen);
				final bitmapVar = expectReferenceOrIdentifier();
				expect(TComma);
				return parseTilesIteratorArgs(bitmapVar, defs);
			default:
				return error("expected iterator type: step, layout, array, range, stateanim, tiles");
		}
	}

	function parseTilesIteratorArgs(bitmapVar:String, defs:ParametersDefinitions):RepeatType {
		switch (peek()) {
			case TIdentifier(s):
				// Could be tilename var: tiles($bmp, $tilename, "sheet")
				// or directly a quoted string
				advance();
				expect(TComma);
				final sheetName = expectIdentifierOrString();
				expect(TClosed);
				return TilesIterator(bitmapVar, s, sheetName, null);
			case TQuotedString(sheetName):
				advance();
				if (match(TComma)) {
					final filter = expectIdentifierOrString();
					expect(TClosed);
					return TilesIterator(bitmapVar, null, sheetName, filter);
				}
				expect(TClosed);
				return TilesIterator(bitmapVar, null, sheetName, null);
			case TReference(tilename):
				advance();
				expect(TComma);
				final sheetName = expectIdentifierOrString();
				expect(TClosed);
				return TilesIterator(bitmapVar, tilename, sheetName, null);
			default:
				return error("expected sheet name or tilename variable");
		}
	}

	// ===================== Particles =====================

	function parseParticles():ParticlesDef {
		var p:ParticlesDef = {
			count: null, loop: null, relative: null, externallyDriven: null, emitDelay: null, emitSync: null,
			maxLife: null, lifeRandom: null, size: null, sizeRandom: null, blendMode: null,
			speed: null, speedRandom: null, speedIncrease: null, gravity: null, gravityAngle: null,
			fadeIn: null, fadeOut: null, fadePower: null, tiles: [], emit: Point(RVFloat(0), RVFloat(0)),
			rotationInitial: null, rotationSpeed: null, rotationSpeedRandom: null, rotateAuto: null, forwardAngle: null,
			colorStops: null,
			forceFields: null, velocityCurve: null, sizeCurve: null,
			boundsMode: null, boundsMinX: null, boundsMaxX: null, boundsMinY: null, boundsMaxY: null, boundsLines: null,
			subEmitters: null, animationRepeat: null,
			attachTo: null, spawnCurve: null,
			animFile: null, animSelector: null, animStates: null, animEventOverrides: null,
			shutdown: null
		};
		while (!match(TCurlyClosed)) {
			// Check for rate-based actions: 0.0: colorCurve: ...
			switch (peek()) {
				case TFloat(_) | TInteger(_):
					final rate = parseFloatOrReference();
					expect(TColon);
					parseParticleRateAction(rate, p);
					eatSemicolon();
					continue;
				default:
			}
			if (!isNamedParamNext()) {
				if (!match(TComma) && !match(TSemiColon)) {
					error('unexpected token in particles block: ' + peek());
				}
				continue;
			}
			final name = expectIdentifierOrString();
			expect(TColon);
			switch (name.toLowerCase()) {
				case "count": p.count = parseIntegerOrReference();
				case "loop": p.loop = parseBool();
				case "relative": p.relative = parseBool();
				case "externallydriven": p.externallyDriven = parseBool();
				case "maxlife": p.maxLife = parseFloatOrReference();
				case "liferandom" | "liferand": p.lifeRandom = parseFloatOrReference();
				case "size": p.size = parseFloatOrReference();
				case "sizerandom" | "sizerand": p.sizeRandom = parseFloatOrReference();
				case "speed": p.speed = parseFloatOrReference();
				case "speedrandom" | "speedrand": p.speedRandom = parseFloatOrReference();
				case "speedincrease" | "speedincr" | "acceleration": p.speedIncrease = parseFloatOrReference();
				case "gravity": p.gravity = parseFloatOrReference();
				case "gravityangle": p.gravityAngle = parseAngleOrReference();
				case "fadein": p.fadeIn = parseFloatOrReference();
				case "fadeout": p.fadeOut = parseFloatOrReference();
				case "fadepower": p.fadePower = parseFloatOrReference();
				case "rotationspeed" | "rotspeed": p.rotationSpeed = parseAngleOrReference();
				case "rotationspeedrandom" | "rotspeedrand" | "rotationspeedrand": p.rotationSpeedRandom = parseAngleOrReference();
				case "rotationinitial" | "rotinitial": p.rotationInitial = parseAngleOrReference();
				case "rotateauto" | "autorotate": p.rotateAuto = parseBool();
				case "forwardangle": p.forwardAngle = parseAngleOrReference();
				case "emitdelay" | "delay": p.emitDelay = parseFloatOrReference();
				case "emitsync": p.emitSync = parseFloatOrReference();
				case "animationrepeat" | "animrepeat": p.animationRepeat = parseFloatOrReference();
				case "attachto": p.attachTo = expectIdentifierOrString();
				case "spawncurve": p.spawnCurve = parseCurveNameOrEasing();
				case "animfile": p.animFile = expectIdentifierOrString();
				case "animselector":
					if (p.animSelector == null) p.animSelector = new Map();
					final key = expectIdentifierOrString();
					expect(TArrow);
					final val = expectIdentifierOrString();
					p.animSelector.set(key, val);
				case "onbounce":
					final animActionName = expectIdentifierOrString();
					if (isKeyword(animActionName, "anim")) {
						expect(TOpen);
						final animName = expectIdentifierOrString();
						expect(TClosed);
						if (p.animEventOverrides == null) p.animEventOverrides = [];
						p.animEventOverrides.push({trigger: "onBounce", animName: animName});
					} else error('expected anim("name") after onBounce:');
				case "ondeath":
					final animActionName2 = expectIdentifierOrString();
					if (isKeyword(animActionName2, "anim")) {
						expect(TOpen);
						final animName = expectIdentifierOrString();
						expect(TClosed);
						if (p.animEventOverrides == null) p.animEventOverrides = [];
						p.animEventOverrides.push({trigger: "onDeath", animName: animName});
					} else error('expected anim("name") after onDeath:');
				case "blendmode":
					final bm = tryParseBlendMode();
					if (bm == null) error("unknown blend mode");
					p.blendMode = bm;
				case "tiles":
					p.tiles = parseTileSources();
				case "emit":
					p.emit = parseEmitMode();
				case "sizecurve":
					p.sizeCurve = parseCurveNameOrEasing();
				case "velocitycurve":
					p.velocityCurve = parseCurveNameOrEasing();
				case "colorstops":
					p.colorStops = parseColorStops();
				case "forcefields":
					p.forceFields = parseForceFields();
				case "bounds":
					parseBoundsCombined(p);
				case "subemitters":
					p.subEmitters = parseSubEmitters();
				case "shutdown":
					p.shutdown = parseParticleShutdown();
				default:
					// Skip unknown params
					parseStringOrReference();
			}
			eatSemicolon();
		}
		return p;
	}

	function parseParticleShutdown():ParticleShutdownDef {
		var sd:ParticleShutdownDef = {
			duration: null, curve: null, alphaCurve: null, sizeCurve: null, speedCurve: null
		};
		expect(TCurlyOpen);
		while (!match(TCurlyClosed)) {
			if (!isNamedParamNext()) {
				if (!match(TComma) && !match(TSemiColon)) {
					error('unexpected token in shutdown block: ' + peek());
				}
				continue;
			}
			final name = expectIdentifierOrString();
			expect(TColon);
			switch (name.toLowerCase()) {
				case "duration": sd.duration = parseFloatOrReference();
				case "curve": sd.curve = parseCurveNameOrEasing();
				case "alphacurve": sd.alphaCurve = parseCurveNameOrEasing();
				case "sizecurve": sd.sizeCurve = parseCurveNameOrEasing();
				case "speedcurve": sd.speedCurve = parseCurveNameOrEasing();
				default: error('unknown shutdown property: $name');
			}
			eatSemicolon();
		}
		return sd;
	}

	function parseParticleRateAction(atRate:ReferenceableValue, p:ParticlesDef):Void {
		final actionName = expectIdentifierOrString();
		switch (actionName.toLowerCase()) {
			case "anim":
				expect(TOpen);
				final animName = expectIdentifierOrString();
				expect(TClosed);
				if (p.animStates == null) p.animStates = [];
				p.animStates.push({atRate: atRate, animName: animName});
			default:
				error('unknown particle rate action: $actionName');
		}
	}

	// styles: {damage: color(#FF0000), gold: color(#FFD700) font("boldFont"), emphasis: font("italicFont"), highlight: color($hlColor)}
	function parseTextStyles():Array<TextStyleDef> {
		expect(TCurlyOpen);
		var styles:Array<TextStyleDef> = [];
		while (!match(TCurlyClosed)) {
			if (styles.length > 0) {
				eatComma();
				if (match(TCurlyClosed)) break;
			}
			final name = expectIdentifierOrString();
			expect(TColon);
			var color:Null<ReferenceableValue> = null;
			var fontName:Null<ReferenceableValue> = null;

			// Parse color() and/or font() in any order
			for (_ in 0...2) {
				switch (peek()) {
					case TIdentifier(s) if (isKeyword(s, "color")):
						advance();
						expect(TOpen);
						switch (peek()) {
							case TReference(_), TQuestion:
								color = parseColorOrReference();
							default:
								final c = tryParseColor();
								if (c != null) color = RVInteger(c);
								else error("expected color value inside color()");
						}
						expect(TClosed);
					case TIdentifier(s) if (isKeyword(s, "font")):
						advance();
						expect(TOpen);
						switch (peek()) {
							case TQuotedString(s2):
								advance();
								fontName = RVString(s2);
							case TReference(r):
								advance();
								fontName = RVReference(r);
							default:
								error('expected font name string or $$param inside font()');
						}
						expect(TClosed);
					default:
						break;
				}
			}

			if (color == null && fontName == null)
				error('style "$name" must have at least color() or font() — example: styles: {$name: color(#FF0000) font("myFont")}');

			styles.push({name: name, color: color, fontName: fontName});
		}
		return styles;
	}

	// images: {gold: file("gold.png"), sword: sheet("items", "sword_16") middle 2.0}
	function parseTextImages():Array<TextImageDef> {
		expect(TCurlyOpen);
		var images:Array<TextImageDef> = [];
		while (!match(TCurlyClosed)) {
			if (images.length > 0) {
				eatComma();
				if (match(TCurlyClosed)) break;
			}
			final name = expectIdentifierOrString();
			expect(TColon);
			final ts = parseTileSource();
			var valign:Null<String> = null;
			var spacing:Null<Float> = null;

			// Optional: valign (top/middle/bottom)
			switch (peek()) {
				case TIdentifier(s) if (s == "top" || s == "middle" || s == "bottom"):
					advance();
					valign = s;
				default:
			}
			// Optional: spacing (only if comma-separated within the same entry, before next entry)
			// Peek for a float — but be careful not to consume the comma that separates entries
			switch (peek()) {
				case TFloat(_), TInteger(_):
					spacing = parseFloat_();
				default:
			}

			images.push({name: name, tileSource: ts, valign: valign, spacing: spacing});
		}
		return images;
	}

	// autoFit: width [dd_small, dd_tiny]
	// autoFit: box(200, 60) [dd_small, dd_tiny]
	// autoFit: fill [dd_large, dd, dd_small]
	// autoFit: fill box(200, 80) [dd_large, dd, dd_small]
	function parseAutoFit():{fonts:Array<ReferenceableValue>, mode:AutoFitMode} {
		var fill = false;
		var mode:AutoFitMode = AFWidth;

		// Parse mode keywords: fill, width, box(w, h)
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "fill")):
				advance();
				fill = true;
			default:
		}

		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "width")):
				advance();
				mode = if (fill) AFFillWidth else AFWidth;
			case TIdentifier(s) if (isKeyword(s, "box")):
				advance();
				expect(TOpen);
				final w = parseIntegerOrReference();
				expect(TComma);
				final h = parseIntegerOrReference();
				expect(TClosed);
				mode = if (fill) AFFillBox(w, h) else AFBox(w, h);
			default:
				if (fill) {
					mode = AFFillWidth;
				} else {
					error('autoFit: expected "width", "box(w, h)", or "fill"');
				}
		}

		// Parse font list: [font1, font2, ...]
		expect(TBracketOpen);
		var fonts:Array<ReferenceableValue> = [];
		while (!match(TBracketClosed)) {
			if (fonts.length > 0) {
				eatComma();
				if (match(TBracketClosed)) break;
			}
			fonts.push(parseStringOrReference());
		}
		if (fonts.length == 0) error("autoFit: font list must not be empty");

		return {fonts: fonts, mode: mode};
	}

	// colorStops: 0.0 #FF0000, 0.5 #00FF00 easeInQuad, 1.0 #0000FF
	function parseColorStops():Array<ParticleColorStop> {
		var stops:Array<ParticleColorStop> = [];
		while (true) {
			final rate = parseFloatOrReference();
			final color = parseColorOrReference();
			// Optional curve name/easing after color (interpolation to next stop)
			var curveName:Null<String> = null;
			var inlineEasing:Null<EasingType> = null;
			switch (peek()) {
				case TIdentifier(s):
					// Check if this is an easing name or a named curve
					final easing = tryMatchEasingName(s);
					if (easing != null) {
						advance();
						inlineEasing = easing;
					} else if (!isNamedParamNext()) {
						// Could be a named curve from curves{}, but not a particle property
						advance();
						curveName = s;
					}
				default:
			}
			stops.push({rate: rate, color: color, curveName: curveName, inlineEasing: inlineEasing});
			if (!match(TComma)) break;
		}
		return stops;
	}

	function parseTileSources():Array<TileSource> {
		var tiles:Array<TileSource> = [];
		while (true) {
			switch (peek()) {
				case TIdentifier(s) if (isKeyword(s, "file") || isKeyword(s, "generated") || isKeyword(s, "sheet") || isKeyword(s, "center") || isKeyword(s, "pivot")):
					tiles.push(parseTileSource());
				case TReference(_):
					tiles.push(parseTileSource());
				default:
					break;
			}
		}
		return tiles;
	}

	function parseEmitMode():ParticlesEmitMode {
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "point")):
				advance();
				expect(TOpen);
				return parseEmitModeNamed("point");
			case TIdentifier(s) if (isKeyword(s, "cone")):
				advance();
				expect(TOpen);
				return parseEmitModeNamed("cone");
			case TIdentifier(s) if (isKeyword(s, "box")):
				advance();
				expect(TOpen);
				return parseEmitModeNamed("box");
			case TIdentifier(s) if (isKeyword(s, "circle")):
				advance();
				expect(TOpen);
				return parseEmitModeNamed("circle");
			case TIdentifier(s) if (isKeyword(s, "path")):
				advance();
				expect(TOpen);
				final pathName = expectIdentifierOrString();
				var tangent = false;
				if (match(TComma)) {
					final flag = expectIdentifierOrString();
					if (isKeyword(flag, "tangent")) tangent = true;
					else error('unknown path emit flag: $flag, expected "tangent"');
				}
				expect(TClosed);
				return tangent ? ManimPathTangent(pathName) : ManimPath(pathName);
			default:
				return error("expected emit mode: point, cone, box, circle, path");
		}
	}

	function parseEmitModeNamed(mode:String):ParticlesEmitMode {
		var dist:ReferenceableValue = RVFloat(0);
		var distRand:ReferenceableValue = RVFloat(0);
		var angle:ReferenceableValue = RVFloat(0);
		var angleSpread:ReferenceableValue = RVFloat(0);
		var w:ReferenceableValue = RVFloat(0);
		var h:ReferenceableValue = RVFloat(0);
		var r:ReferenceableValue = RVFloat(0);
		var rRand:ReferenceableValue = RVFloat(0);
		var center = false;
		while (!match(TClosed)) {
			eatComma();
			if (match(TClosed)) break;
			final pname = expectIdentifierOrString();
			expect(TColon);
			switch (pname.toLowerCase()) {
				case "dist" | "distance":
					dist = parseFloatOrReference();
				case "distrand" | "distrandom" | "distancerandom":
					distRand = parseFloatOrReference();
				case "angle":
					angle = parseAngleOrReference();
				case "anglespread" | "anglerand" | "anglerandom":
					angleSpread = parseAngleOrReference();
				case "w" | "width":
					w = parseFloatOrReference();
				case "h" | "height":
					h = parseFloatOrReference();
				case "r" | "radius":
					r = parseFloatOrReference();
				case "rrand" | "radiusrandom" | "rrandom":
					rRand = parseFloatOrReference();
				case "center" | "centered":
					center = parseBool();
				default:
					error('unknown emit parameter: $pname');
			}
		}
		switch (mode) {
			case "point":
				return Point(dist, distRand);
			case "cone":
				return Cone(dist, distRand, angle, angleSpread);
			case "box":
				return Box(w, h, angle, angleSpread, center);
			case "circle":
				return Circle(r, rRand, angle, angleSpread);
			default:
				return error('internal: unknown emit mode $mode');
		}
	}

	// ===================== Particle Curves & Force Fields =====================

	function parseCurvePoints():Array<ParticleCurvePoint> {
		expect(TBracketOpen);
		var points:Array<ParticleCurvePoint> = [];
		while (!match(TBracketClosed)) {
			if (points.length > 0) expect(TComma);
			expect(TOpen);
			final time = parseFloatOrReference();
			expect(TComma);
			final value = parseCurveValue();
			expect(TClosed);
			points.push({time: time, value: value});
		}
		return points;
	}

	/**
		A curve's value: a number, which may say it is an angle (`90deg`, `1.5rad`, `0.25turn`) and is
		then radians, what a `rotationCurve` is read as in 2D and 3D. A number with no unit is the
		number written. (The literals are written out, not worked out by the compiler: see `applyAngleUnit`.)
	**/
	function parseCurveValue():ReferenceableValue {
		final value = parseFloatOrReference();
		switch (peek()) {
			case TIdentifier(s):
				switch (s.toLowerCase()) {
					case "deg":
						advance();
						return EBinop(OpMul, value, RVFloat(0.017453292519943295));
					case "rad":
						advance();
						return value;
					case "turn" | "turns":
						advance();
						return EBinop(OpMul, value, RVFloat(6.283185307179586));
					default:
				}
			default:
		}
		return value;
	}

	function parseForceFields():Array<ParticleForceFieldDef> {
		expect(TBracketOpen);
		var fields:Array<ParticleForceFieldDef> = [];
		while (!match(TBracketClosed)) {
			if (fields.length > 0) expect(TComma);
			switch (peek()) {
				case TIdentifier(s) if (isKeyword(s, "turbulence")):
					advance();
					expect(TOpen);
					final strength = parseFloatOrReference();
					expect(TComma);
					final scale = parseFloatOrReference();
					expect(TComma);
					final speed = parseFloatOrReference();
					expect(TClosed);
					fields.push(FFTurbulence(strength, scale, speed));
				case TIdentifier(s) if (isKeyword(s, "wind")):
					advance();
					expect(TOpen);
					final vx = parseFloatOrReference();
					expect(TComma);
					final vy = parseFloatOrReference();
					expect(TClosed);
					fields.push(FFWind(vx, vy));
				case TIdentifier(s) if (isKeyword(s, "vortex")):
					advance();
					expect(TOpen);
					final x = parseFloatOrReference();
					expect(TComma);
					final y = parseFloatOrReference();
					expect(TComma);
					final strength = parseFloatOrReference();
					expect(TComma);
					final radius = parseFloatOrReference();
					expect(TClosed);
					fields.push(FFVortex(x, y, strength, radius));
				case TIdentifier(s) if (isKeyword(s, "attractor")):
					advance();
					expect(TOpen);
					final x = parseFloatOrReference();
					expect(TComma);
					final y = parseFloatOrReference();
					expect(TComma);
					final strength = parseFloatOrReference();
					expect(TComma);
					final radius = parseFloatOrReference();
					expect(TClosed);
					fields.push(FFAttractor(x, y, strength, radius));
				case TIdentifier(s) if (isKeyword(s, "repulsor")):
					advance();
					expect(TOpen);
					final x = parseFloatOrReference();
					expect(TComma);
					final y = parseFloatOrReference();
					expect(TComma);
					final strength = parseFloatOrReference();
					expect(TComma);
					final radius = parseFloatOrReference();
					expect(TClosed);
					fields.push(FFRepulsor(x, y, strength, radius));
				case TIdentifier(s) if (isKeyword(s, "pathguide")):
					advance();
					expect(TOpen);
					final pathName = expectIdentifierOrString();
					expect(TComma);
					final attractStrength = parseFloatOrReference();
					expect(TComma);
					final flowStrength = parseFloatOrReference();
					expect(TComma);
					final radius = parseFloatOrReference();
					expect(TClosed);
					fields.push(FFPathGuide(pathName, attractStrength, flowStrength, radius));
				default:
					error('unknown force field type: ' + peek());
			}
		}
		return fields;
	}

	function parseBoundsMode():ParticleBoundsModeDef {
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "kill")):
				advance();
				return BMKill;
			case TIdentifier(s) if (isKeyword(s, "wrap")):
				advance();
				return BMWrap;
			case TIdentifier(s) if (isKeyword(s, "bounce")):
				advance();
				expect(TOpen);
				final damping = parseFloatOrReference();
				expect(TClosed);
				return BMBounce(damping);
			case TIdentifier(s) if (isKeyword(s, "none")):
				advance();
				return BMNone;
			default:
				return error('unknown bounds mode: ' + peek());
		}
	}

	// bounds: kill, box(x: -50, y: -50, w: 250, h: 250), line(0, 0, 100, 0)
	function parseBoundsCombined(p:ParticlesDef):Void {
		p.boundsMode = parseBoundsMode();
		while (match(TComma)) {
			switch (peek()) {
				case TIdentifier(s) if (isKeyword(s, "box")):
					advance();
					expect(TOpen);
					if (isNamedParamNext()) {
						final results = parseOptionalParams([
							ParseFloatOrReference("x"),
							ParseFloatOrReference("y"),
							ParseFloatOrReference("w"),
							ParseFloatOrReference("h"),
						]);
						final x:ReferenceableValue = cast results.get("x") ?? RVFloat(0);
						final y:ReferenceableValue = cast results.get("y") ?? RVFloat(0);
						final w:ReferenceableValue = cast results.get("w") ?? RVFloat(0);
						final h:ReferenceableValue = cast results.get("h") ?? RVFloat(0);
						p.boundsMinX = x;
						p.boundsMinY = y;
						p.boundsMaxX = EBinop(OpAdd, x, w);
						p.boundsMaxY = EBinop(OpAdd, y, h);
					} else {
						// box(x, y, w, h) positional
						final x = parseFloatOrReference();
						expect(TComma);
						final y = parseFloatOrReference();
						expect(TComma);
						final w = parseFloatOrReference();
						expect(TComma);
						final h = parseFloatOrReference();
						expect(TClosed);
						p.boundsMinX = x;
						p.boundsMinY = y;
						p.boundsMaxX = EBinop(OpAdd, x, w);
						p.boundsMaxY = EBinop(OpAdd, y, h);
					}
				case TIdentifier(s) if (isKeyword(s, "line")):
					advance();
					expect(TOpen);
					final x1 = parseFloatOrReference();
					expect(TComma);
					final y1 = parseFloatOrReference();
					expect(TComma);
					final x2 = parseFloatOrReference();
					expect(TComma);
					final y2 = parseFloatOrReference();
					expect(TClosed);
					if (p.boundsLines == null) p.boundsLines = [];
					p.boundsLines.push({x1: x1, y1: y1, x2: x2, y2: y2});
				default:
					error('expected box() or line() in bounds definition, got: ' + peek());
			}
		}
	}

	function parseSubEmitters():Array<ParticleSubEmitterDef> {
		expect(TBracketOpen);
		var emitters:Array<ParticleSubEmitterDef> = [];
		while (!match(TBracketClosed)) {
			if (emitters.length > 0) expect(TComma);
			expect(TCurlyOpen);
			var groupId:Null<String> = null;
			var trigger:Null<ParticleSubEmitTriggerDef> = null;
			var probability:ReferenceableValue = RVFloat(1.0);
			var inheritVelocity:Null<ReferenceableValue> = null;
			var offsetX:Null<ReferenceableValue> = null;
			var offsetY:Null<ReferenceableValue> = null;
			var burstCount:Null<ReferenceableValue> = null;
			while (!match(TCurlyClosed)) {
				final name = expectIdentifierOrString();
				expect(TColon);
				switch (name.toLowerCase()) {
					case "groupid": groupId = expectIdentifierOrString();
					case "trigger":
						final t = expectIdentifierOrString();
						trigger = switch (t.toLowerCase()) {
							case "onbirth": SETOnBirth;
							case "ondeath": SETOnDeath;
							case "oncollision": SETOnCollision;
							case "oninterval":
								expect(TOpen);
								final interval = parseFloatOrReference();
								expect(TClosed);
								SETOnInterval(interval);
							default: error('unknown sub-emitter trigger: $t');
						};
					case "probability": probability = parseFloatOrReference();
					case "inheritvelocity": inheritVelocity = parseFloatOrReference();
					case "offsetx": offsetX = parseFloatOrReference();
					case "offsety": offsetY = parseFloatOrReference();
					case "burstcount": burstCount = parseFloatOrReference();
					default: parseStringOrReference(); // skip unknown
				}
				// Fields are separated by `,` (documented form) or `;`.
				if (!match(TComma)) eatSemicolon();
			}
			if (groupId == null) { error('subEmitter requires groupId'); continue; }
			if (trigger == null) { error('subEmitter requires trigger'); continue; }
			emitters.push({groupId: cast groupId, trigger: cast trigger, probability: probability,
				inheritVelocity: inheritVelocity, offsetX: offsetX, offsetY: offsetY, burstCount: burstCount});
		}
		return emitters;
	}

	// ===================== Reference Parameters =====================

	/** A ref's arguments `name => value`; `hide => [a, b]` (a list) is the layers of the stateanims it
	 *  draws left out (`hide => $list`, or any value that is not a list, is an argument, as before). */
	function parseReferenceParams(what:String):{params:Map<String, ReferenceableValue>, hidden:Null<HiddenLayers>} {
		var params:Map<String, ReferenceableValue> = new Map();
		var hidden:Null<HiddenLayers> = null;
		while (true) {
			switch (peek()) {
				case TClosed:
					return {params: params, hidden: hidden};
				case TIdentifier(name):
					final nameLine = peekToken().line;
					advance();
					expect(TArrow);
					if (isKeyword(name, "hide") && peek().match(TBracketOpen)) {
						if (hidden != null)
							error('$what: hide => [...] given twice: name every layer in one list');
						hidden = parseHiddenLayers(what, nameLine);
					} else
						params.set(name, isPaletteCallNext() ? parseColorOrReference() : parseAnything());
					eatComma();
				default:
					return {params: params, hidden: hidden};
			}
		}
	}

	/** A palette's colour comes next, `palette(look, 3)` or `palette(external(pal), look, 3)`: a ref's
	 *  argument takes one as every other colour does (the word `palette` alone stays a value). */
	function isPaletteCallNext():Bool {
		return switch (peek()) {
			case TIdentifier(s): isKeyword(s, "palette") && tpos + 1 < tokens.length && tokens[tpos + 1].type.match(TOpen);
			default: false;
		}
	}

	/** `hide => [weapon_front, weapon_back]`: layers of a .anim by name, as its `layers:` line writes
	 *  them, each once. `what` is the element it is written on, for the errors. */
	function parseHiddenLayers(what:String, line:Int):HiddenLayers {
		expect(TBracketOpen);
		final names:Array<String> = [];
		while (!match(TBracketClosed)) {
			if (names.length > 0) {
				expect(TComma);
				if (match(TBracketClosed))
					break;
			}
			switch (peek()) {
				case TIdentifier(_) | TQuotedString(_):
				case TReference(r):
					error('$what: hide => [...] names layers as the .anim\'s layers: line writes them, not $$$r: hide => [weapon_front, weapon_back]');
				default:
					error('$what: hide => [...] takes the names of layers of the .anim: hide => [weapon_front, weapon_back]');
			}
			final name = expectIdentifierOrString();
			if (names.contains(name))
				error('$what: hide => [...] names layer "$name" twice');
			names.push(name);
		}
		if (names.length == 0)
			error('$what: hide => [] hides nothing: name the layers, hide => [weapon_front, weapon_back], or leave it out');
		return {names: names, line: line};
	}

	// ===================== Interactive Metadata =====================

	function parseInteractiveMetadata():Null<Array<{key:ReferenceableValue, type:SettingValueType, value:ReferenceableValue}>> {
		var metadata:Array<{key:ReferenceableValue, type:SettingValueType, value:ReferenceableValue}> = [];
		while (true) {
			switch (peek()) {
				case TClosed:
					return metadata.length == 0 ? null : metadata;
				case TIdentifier(name):
					advance();
					if (isKeyword(name, "events")) {
						metadata.push(parseInteractiveEventsMetadata());
					} else {
						// Support dotted keys for per-state metadata: cursor.hover, cursor.disabled
						var key = name;
						if (match(TDot)) {
							final suffix = expectIdentifierOrString();
							key = key + "." + suffix;
						}
						metadata.push(parseMetadataValue(RVString(key)));
					}
					eatComma();
				case TReference(name):
					advance();
					metadata.push(parseMetadataValue(RVReference(name)));
					eatComma();
				default:
					return metadata.length == 0 ? null : metadata;
			}
		}
	}

	function parseInteractiveEventsMetadata():{key:ReferenceableValue, type:SettingValueType, value:ReferenceableValue} {
		expect(TColon);
		expect(TBracketOpen);
		var flags = 0;
		while (!match(TBracketClosed)) {
			final eventName = expectIdentifierOrString();
			switch (eventName.toLowerCase()) {
				case "hover": flags |= 1;
				case "click": flags |= 2;
				case "push": flags |= 4;
				default: error('unknown event type "$eventName", expected hover, click, or push');
			}
			eatComma();
		}
		return {key: RVString("events"), type: SVTInt, value: RVInteger(flags)};
	}

	function parseTypedSettingValue():{type:SettingValueType, value:ReferenceableValue} {
		final typeName = switch (peek()) {
			case TIdentifier(_) | TQuotedString(_): expectIdentifierOrString();
			default: error('expected a type after ":" (int, float, string, color or bool), as in key:int => 1; or no type: key => 1');
		};
		expect(TArrow);
		return switch (typeName.toLowerCase()) {
			case "int": {type: SVTInt, value: parseIntegerOrReference()};
			case "float": {type: SVTFloat, value: parseFloatOrReference()};
			case "string": {type: SVTString, value: parseStringOrReference()};
			case "color": {type: SVTColor, value: parseColorOrReference()};
			case "bool": {type: SVTBool, value: parseBoolOrReference()};
			default: error('expected int, float, string, color, or bool after : in typed value');
		};
	}

	function inferSettingType(value:ReferenceableValue):SettingValueType {
		return switch (value) {
			case RVInteger(_): SVTInt;
			case RVFloat(_): SVTFloat;
			case RVString(s) if (s.toLowerCase() == "true" || s.toLowerCase() == "false"): SVTBool;
			default: SVTString;
		};
	}

	function parseMetadataValue(key:ReferenceableValue):{key:ReferenceableValue, type:SettingValueType, value:ReferenceableValue} {
		switch (peek()) {
			case TColon:
				advance();
				final tv = parseTypedSettingValue();
				validateTypedMetadataRef(key, tv.type, tv.value);
				return {key: key, type: tv.type, value: tv.value};
			case TArrow:
				advance();
				final value = parseAnything();
				return {key: key, type: inferSettingType(value), value: value};
			default:
				return error("expected :type=> or => after metadata key");
		}
	}

	// Rejects typed metadata `key:type => $param` when the param's declared type cannot be
	// represented as the metadata type without a coercion that would diverge between the
	// runtime builder (lenient resolveAs*()) and the macro codegen (strict RSV<Type>(_field)).
	// Also validates `@final` refs when the @final's RHS is a direct literal (SettingValueType
	// inferred at parse time via inferFinalLiteralType). Skipped for loop vars, $ctx, and
	// @finals with non-literal RHS (inferred type unknown → no check, matches prior behavior).
	function validateTypedMetadataRef(key:ReferenceableValue, metaType:SettingValueType, value:ReferenceableValue):Void {
		switch (value) {
			case RVReference(name):
				if (activeDefs == null) return; // outside programmable scope — skip
				final keyName = switch (key) {
					case RVString(s): s;
					case RVReference(r): "$" + r;
					default: Std.string(key);
				};
				if (activeDefs.exists(name)) {
					final def = activeDefs.get(name);
					if (def == null) return;
					if (isMetaTypeCompatibleWithParam(metaType, def.type)) return;
					final metaName = settingValueTypeName(metaType);
					final paramName = definitionTypeName(def.type);
					error('metadata "$keyName" declared as :$metaName cannot reference param "$name" of type :$paramName — '
						+ 'runtime and codegen resolve this incompatibly. Use an untyped "$keyName => $$$name" or match the param type.');
				}
				if (activeFinals != null) {
					final finalType = activeFinals.get(name);
					if (finalType != null) {
						if (isMetaTypeCompatibleWithFinalType(metaType, finalType)) return;
						final metaName = settingValueTypeName(metaType);
						final finalName = settingValueTypeName(finalType);
						error('metadata "$keyName" declared as :$metaName cannot reference @final "$name" of type :$finalName — '
							+ 'runtime and codegen resolve this incompatibly. Use an untyped "$keyName => $$$name" or match the @final literal type.');
					}
				}
				// loop var / non-literal @final / $ctx — unchecked (type unknown at parse time)
			default:
		}
	}

	// Infer a SettingValueType from a literal RHS of `@final NAME = <expr>`. Returns null
	// when the expression is not a direct literal (binops, refs, ternaries, etc.) — those
	// remain unchecked, as today.
	static function inferFinalLiteralType(expr:ReferenceableValue):Null<SettingValueType> {
		return switch (expr) {
			case RVInteger(_): SVTInt;
			case RVFloat(_): SVTFloat;
			case RVString(s) if (s.toLowerCase() == "true" || s.toLowerCase() == "false"): SVTBool;
			case RVString(_): SVTString;
			default: null;
		};
	}

	// Mirrors isMetaTypeCompatibleWithParam for @final literals. SettingValueType vs
	// SettingValueType — SVTColor never appears here (color literals parse as RVInteger
	// → SVTInt), so its arm is omitted but the matrix structure matches the param one.
	static function isMetaTypeCompatibleWithFinalType(metaType:SettingValueType, finalType:SettingValueType):Bool {
		return switch (metaType) {
			case SVTInt | SVTColor:
				switch (finalType) {
					case SVTInt | SVTColor | SVTBool: true;
					default: false;
				}
			case SVTFloat:
				switch (finalType) {
					case SVTInt | SVTFloat | SVTColor | SVTBool: true;
					default: false;
				}
			case SVTBool:
				switch (finalType) {
					case SVTBool | SVTInt | SVTColor: true;
					default: false;
				}
			case SVTString: true; // any literal stringifies cleanly
		};
	}

	static function isMetaTypeCompatibleWithParam(metaType:SettingValueType, paramType:DefinitionType):Bool {
		return switch (metaType) {
			case SVTInt | SVTColor:
				switch (paramType) {
					case PPTInt | PPTUnsignedInt | PPTRange(_, _) | PPTColor | PPTBool
						| PPTHexDirection | PPTGridDirection: true;
					default: false;
				}
			case SVTFloat:
				switch (paramType) {
					case PPTFloat | PPTInt | PPTUnsignedInt | PPTRange(_, _) | PPTColor | PPTBool
						| PPTHexDirection | PPTGridDirection: true;
					default: false;
				}
			case SVTBool:
				switch (paramType) {
					case PPTBool | PPTInt | PPTUnsignedInt | PPTRange(_, _)
						| PPTHexDirection | PPTGridDirection: true;
					default: false;
				}
			case SVTString:
				// Anything that runtime's resolveAsString can stringify without hitting its
				// `default: throw` branch. Excludes PPTFlags (Flag storage), PPTArray
				// (ArrayString storage), PPTTile (TileSourceValue storage).
				switch (paramType) {
					case PPTFlags(_) | PPTArray | PPTTile: false;
					default: true;
				}
		};
	}

	static function settingValueTypeName(t:SettingValueType):String {
		return switch (t) {
			case SVTInt: "int";
			case SVTFloat: "float";
			case SVTString: "string";
			case SVTColor: "color";
			case SVTBool: "bool";
		};
	}

	static function definitionTypeName(t:DefinitionType):String {
		return switch (t) {
			case PPTInt: "int";
			case PPTUnsignedInt: "uint";
			case PPTFloat: "float";
			case PPTString: "string";
			case PPTColor: "color";
			case PPTBool: "bool";
			case PPTEnum(_): "enum";
			case PPTRange(_, _): "range";
			case PPTFlags(_): "flags";
			case PPTArray: "array";
			case PPTTile: "tile";
			case PPTHexDirection: "hexDirection";
			case PPTGridDirection: "gridDirection";
		};
	}

	// ===================== Flow Orientation =====================

	function parseFlowOrientation():MacroFlowLayout {
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "horizontal")): advance(); return MFLHorizontal;
			case TIdentifier(s) if (isKeyword(s, "vertical")): advance(); return MFLVertical;
			case TIdentifier(s) if (isKeyword(s, "stack")): advance(); return MFLStack;
			default: return error("expected horizontal, vertical, or stack");
		}
	}

	function parseFlowOverflow():MacroFlowOverflow {
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "expand")): advance(); return MFOExpand;
			case TIdentifier(s) if (isKeyword(s, "limit")): advance(); return MFOLimit;
			case TIdentifier(s) if (isKeyword(s, "scroll")): advance(); return MFOScroll;
			case TIdentifier(s) if (isKeyword(s, "hidden")): advance(); return MFOHidden;
			default: return error("expected expand, limit, scroll, or hidden");
		}
	}

	function parseFlowAlign():MacroFlowAlign {
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "left")): advance(); return MFALeft;
			case TIdentifier(s) if (isKeyword(s, "right")): advance(); return MFARight;
			case TIdentifier(s) if (isKeyword(s, "middle")): advance(); return MFAMiddle;
			case TIdentifier(s) if (isKeyword(s, "top")): advance(); return MFATop;
			case TIdentifier(s) if (isKeyword(s, "bottom")): advance(); return MFABottom;
			default: return error("expected left, right, middle, top, or bottom");
		}
	}

	// ===================== Parse Nodes (children block) =====================

	@:nullSafety(Off)
	function parseNodes(node:Null<Node>, defs:ParametersDefinitions):Void {
		while (true) {
			switch (peek()) {
				case TCurlyClosed:
					advance();
					return;
				case TEof:
					if (node != null) error("unexpected end of file");
					return;
				case TSemiColon:
					advance();
					continue;
				// Properties
				case TIdentifier(s) if (isKeyword(s, "pos") || isKeyword(s, "position")):
					advance();
					expect(TColon);
					if (node == null) error("position not supported on root elements");
					node.pos = parseXY();
					eatSemicolon();
				case TIdentifier(s) if (isKeyword(s, "grid")):
					advance();
					expect(TColon);
					if (node == null) error("grid not supported on root");
					// Check for #name
					var gridName:Null<String> = null;
					switch (peek()) {
						case TName(n):
							advance();
							gridName = n;
						default:
					}
					final w = parseInteger();
					expect(TComma);
					final h = parseInteger();
					eatSemicolon();
					final gridSystem:GridCoordinateSystem = {spacingX: w, spacingY: h};
					node.gridCoordinateSystem = gridSystem;
					if (gridName != null) {
						if (node.namedCoordinateSystems == null) node.namedCoordinateSystems = new Map();
						node.namedCoordinateSystems.set(gridName, NamedGrid(gridSystem));
						if (namedCoordSystems == null) namedCoordSystems = [];
						namedCoordSystems.push(gridName);
					}
				case TIdentifier(s) if (isKeyword(s, "hex")):
					if (isPropertyColon()) {
						advance();
						expect(TColon);
						if (node == null) error("hex not supported on root");
						// Check for #name
						var hexName:Null<String> = null;
						switch (peek()) {
							case TName(n):
								advance();
								hexName = n;
							default:
						}
						final orientation = parseHexOrientation();
						expect(TOpen);
						final w = parseFloat_();
						expect(TComma);
						final h = parseFloat_();
						expect(TClosed);
						eatSemicolon();
						final hexSystem:HexCoordinateSystem = {hexLayout: HexLayout.createFromFloats(orientation, w, h)};
						node.hexCoordinateSystem = hexSystem;
						if (hexName != null) {
							if (node.namedCoordinateSystems == null) node.namedCoordinateSystems = new Map();
							node.namedCoordinateSystems.set(hexName, NamedHex(hexSystem));
							if (namedCoordSystems == null) namedCoordSystems = [];
							namedCoordSystems.push(hexName);
						}
					} else {
						parseChildNode(node, defs);
					}
				case TIdentifier(s) if (isKeyword(s, "scale")):
					// Check if this is "scale: value" (property) or used as node
					if (isPropertyColon()) {
						advance();
						expect(TColon);
						if (node == null) error("scale not supported on root");
						node.scale = parseFloatOrReference();
						// `scale: sx, sy`: each axis its own (a negative one mirrors about the origin)
						node.scaleY = match(TComma) ? parseFloatOrReference() : null;
						eatSemicolon();
					} else {
						parseChildNode(node, defs);
					}
				case TIdentifier(s) if ((isKeyword(s, "flipX") || isKeyword(s, "flipY")) && isPropertyColon()):
					// `flipX: yes`: a bitmap's picture mirrored where it is drawn, anything else about its
					// origin (finishTransform, when the node ends)
					advance();
					expect(TColon);
					if (node == null) error('$s not supported on root');
					final on = parseBool();
					if (isKeyword(s, "flipX")) node.flipX = on else node.flipY = on;
					eatSemicolon();
				case TIdentifier(s) if (isKeyword(s, "rotate")):
					if (isPropertyColon()) {
						advance();
						expect(TColon);
						if (node == null) error("rotate not supported on root");
						node.rotation = parseAngleOrReference();
						eatSemicolon();
					} else {
						parseChildNode(node, defs);
					}
				case TIdentifier(s) if (isKeyword(s, "alpha")):
					if (isPropertyColon()) {
						advance();
						expect(TColon);
						if (node == null) error("alpha not supported on root");
						node.alpha = parseFloatOrReference();
						eatSemicolon();
					} else {
						parseChildNode(node, defs);
					}
				case TIdentifier(s) if (isKeyword(s, "tint")):
					if (isPropertyColon()) {
						advance();
						expect(TColon);
						if (node == null) error("tint not supported on root");
						node.tint = parseColorOrReference();
						eatSemicolon();
					} else {
						parseChildNode(node, defs);
					}
				case TIdentifier(s) if (isKeyword(s, "filter")):
					if (isPropertyColon()) {
						advance();
						expect(TColon);
						if (node == null) error("filter not supported on root");
						rejectFilterOnGround(node);
						node.filter = parseFilter();
						eatSemicolon();
					} else {
						parseChildNode(node, defs);
					}
				case TIdentifier(s) if (isKeyword(s, "layer")):
					if (isPropertyColon()) {
						advance();
						expect(TColon);
						if (node == null) error("layer not supported on root");
						node.layer = parseInteger();
						eatSemicolon();
					} else {
						parseChildNode(node, defs);
					}
				case TIdentifier(s) if (isKeyword(s, "smooth")):
				if (isPropertyColon()) {
					// how its pictures are sampled: yes Linear, no Nearest (pixel art), its children too
					advance();
					expect(TColon);
					if (node == null) error("smooth not supported on root");
					node.smooth = parseBool();
					eatSemicolon();
				} else {
					parseChildNode(node, defs);
				}
				case TIdentifier(s) if (isKeyword(s, "blendmode")):
				if (isPropertyColon()) {
					advance();
					expect(TColon);
					if (node == null) error("blendMode not supported on root");
					final bm = tryParseBlendMode();
					if (bm == null) error("unknown blend mode");
					node.blendMode = bm;
					eatSemicolon();
				} else {
					parseChildNode(node, defs);
				}
				case TIdentifier(s) if (isKeyword(s, "import")):
					// An import reaches the whole file: written in a body (an @() arm's), it would read as
					// belonging to it
					if (node != null) error("import goes at the top level of a file, not in a body");
					advance();
					final file = expectIdentifierOrString();
					expectKeyword("as");
					final aliasAt = peekToken();
					final importName = expectIdentifierOrString();
					eatSemicolon();
					if (importPaths.exists(importName))
						errorAtLine(aliasAt.line, aliasAt.col,
							'import alias "$importName" is already taken by import "' + importPaths.get(importName) + '": give each import its own alias');
					// kept with or without a loader, so a tool lists what the file imports from the parse alone
					importPaths.set(importName, file);
					if (resourceLoader != null) {
						final loadedFile:Dynamic = resourceLoader.loadMultiAnim(file);
						if (loadedFile == null) error('could not load multiAnim file $file');
						imports.set(importName, loadedFile);
					}
				case TName(name):
					final nameIndex = tpos;
					advance();
					currentName = name;
					// Check for (updatable) or [$var] modifier
					var nameType:UpdatableNameType = UNTObject(name);
					if (match(TOpen)) {
						switch (peek()) {
							case TIdentifier(s) if (isKeyword(s, "updatable")):
								advance();
								nameType = UNTUpdatable(name);
							default:
						}
						expect(TClosed);
					} else if (match(TBracketOpen)) {
						// #name[$i], #name[$row * 3 + $c] or #name[$x, $y] — indexed named element
						nameType = parseIndexedName(name, node, defs);
					}
					// Validate: #name (non-indexed) is not allowed inside repeatable
					switch (nameType) {
						case UNTObject(_) | UNTUpdatable(_):
							var checkNode = node;
							while (checkNode != null) {
								switch (checkNode.type) {
									case REPEAT(varName, _):
										error('#$name requires indexed form #$name[$$' + varName + '] inside repeatable' + nestedRepeatHint(name, varName, checkNode.parent));
									case REPEAT2D(varNameX, varNameY, _, _):
										error('#$name requires indexed form #$name[$$' + varNameX + ', $$' + varNameY + '] inside repeatable2d');
									default:
								}
								checkNode = checkNode.parent;
							}
						default:
					}
					// `#name export kind…`: the root block is marked exported. Never a kind before,
					// so no name changes meaning: `#export programmable()` is still a block named
					// export, and an element may still be named #export.
					var exported = false;
					switch (peek()) {
						case TIdentifier(s) if (isKeyword(s, "export")):
							if (node != null)
								error('#$name: only a root block can be exported — export goes between a root block\'s #name and its kind: #name export programmable(...)');
							advance();
							exported = true;
						default:
					}
					final newNode = parseNode(nameType, node, defs);
					currentName = null;
					if (newNode != null) {
						if (node == null) {
							addNode(name, newNode);
							markRootBlock(newNode, name, nameIndex, exported);
						} else node.children.push(newNode);
					}
				default:
					// Unnamed node
					final firstIndex = tpos;
					final newNode = parseNode(UNTObject(null), node, defs);
					// The name an unnamed `paths`/`curves` gives itself is that block's only
					if (node == null)
						currentName = null;
					if (newNode != null) {
						if (node == null) {
							final n = switch (newNode.updatableName) {
								case UNTObject(n): n;
								case UNTUpdatable(n): n;
								case UNTIndexed(n, _): n;
								case UNTIndexed2D(n, _, _): n;
							}
							if (n == null) {
								final at = tokens[firstIndex];
								errorAtLine(at.line, at.col, 'a root element needs a #name (#name ' + elementWord(firstIndex) + '…), or goes inside a programmable');
							}
							addNode(n, newNode);
							markRootBlock(newNode, n, firstIndex, false);
						} else {
							node.children.push(newNode);
						}
					}
			}
		}
	}

	@:nullSafety(Off)
	function parseSwitchArms(parent:Node, paramName:String, defs:ParametersDefinitions):Void {
		final arms:Array<SwitchArm> = [];
		final paramType = defs.get(paramName).type;
		final isNumericParam = switch paramType {
			case PPTInt | PPTUnsignedInt | PPTRange(_, _): true;
			default: false;
		};
		var hasDefault = false;
		while (!match(TCurlyClosed)) {
			// Skip stray semicolons
			if (match(TSemiColon)) continue;

			// Parse arm pattern
			var pattern:Null<ConditionalValues> = null; // null = default

			switch (peek()) {
				case TIdentifier(s) if (isKeyword(s, "default")):
					if (hasDefault) error("@switch has multiple default arms");
					hasDefault = true;
					advance();
					// pattern stays null = default
				case TLessEquals:
					if (!isNumericParam) error('@switch range arm (<=) requires a numeric parameter; "$paramName" is not numeric');
					advance();
					final val = parseIntegerOrReference();
					pattern = CoRange(null, val, false, false);
				case TGreaterEquals:
					if (!isNumericParam) error('@switch range arm (>=) requires a numeric parameter; "$paramName" is not numeric');
					advance();
					final val = parseIntegerOrReference();
					pattern = CoRange(val, null, false, false);
				case TLessThan:
					if (!isNumericParam) error('@switch range arm (<) requires a numeric parameter; "$paramName" is not numeric');
					advance();
					final val = parseIntegerOrReference();
					pattern = CoRange(null, val, false, true);
				case TGreaterThan:
					if (!isNumericParam) error('@switch range arm (>) requires a numeric parameter; "$paramName" is not numeric');
					advance();
					final val = parseIntegerOrReference();
					pattern = CoRange(val, null, true, false);
				default:
					// Parse value(s): value1 | value2 | ...  or range: from..to
					final values:Array<String> = [];
					values.push(parseSwitchArmValue());
					// Check for range: value..value
					if (match(TDoubleDot)) {
						if (!isNumericParam) error('@switch range arm (..) requires a numeric parameter; "$paramName" is not numeric');
						final toStr = parseSwitchArmValue();
						pattern = CoRange(parseRV(values[0]), parseRV(toStr), false, false);
					} else if (Type.enumEq(peek(), TPipe)) {
						// Pipe-separated values: value1 | value2 | value3
						while (match(TPipe)) {
							values.push(parseSwitchArmValue());
						}
						// PPTEnum matches correctly via raw-string CoEnums (Index runtime parameter
						// compares to the lexeme as-is, codegen maps each value to its enum index).
						// Every other discrete type routes each value through stringToConditional to
						// get a typed inner conditional, OR'd via CoAnyOf. String params in particular
						// must NOT use CoEnums: codegen's all-enum switch resolves arm values with
						// findEnumIndex (Std.parseInt), which drops non-numeric string arms and emits
						// `case <int>:` over a String subject for numeric ones — so a string pipe arm
						// silently never matched. CoAnyOf(CoStringValue) compiles to plain string
						// equality on both backends.
						switch (paramType) {
							case PPTEnum(_):
								validateConditionalEnumValues(paramName, defs, values);
								pattern = CoEnums(values);
							default:
								final inner:Array<ConditionalValues> = [];
								for (v in values) inner.push(stringToConditional(v, paramType));
								pattern = CoAnyOf(inner);
						}
					} else {
						// Single value — route through stringToConditional for type-aware matching.
						// This makes @switch on PPTColor/PPTBool/PPTEnum produce the same conditional
						// as @(p => value), instead of a string-only CoEnums that fails to match
						// integer-backed values (color, bool).
						validateConditionalEnumValues(paramName, defs, [values[0]]);
						pattern = stringToConditional(values[0], paramType);
					}
			}

			// Parse arm body: either ':' for single element, or '{' for block
			// Collect children into a temporary container
			final tempContainer = createNode(POINT, parent, NoConditional, null, null, null, null, -1, UNTObject(null));
			switch (peek()) {
				case TColon:
					advance();
					final armNode = parseNode(UNTObject(null), tempContainer, defs);
					if (armNode != null) tempContainer.children.push(armNode);
				case TCurlyOpen:
					advance();
					parseNodes(tempContainer, defs);
				default:
					error('expected : or { after switch arm pattern');
			}
			arms.push({pattern: pattern, children: tempContainer.children});
		}
		if (arms.length == 0) error("@switch requires at least one arm");
		final switchNode = createNode(SWITCH(paramName, arms), parent, NoConditional, null, null, null, null, -1, UNTObject(null));
		parent.children.push(switchNode);
	}

	function parseSwitchArmValue():String {
		switch (peek()) {
			case TIdentifier(s):
				advance();
				return s;
			case TInteger(n):
				advance();
				return n;
			case TQuotedString(s):
				advance();
				return s;
			case THexInteger(n):
				// Hex literal (e.g. 0xFF0000) — normalize for stringToConditional color parser
				advance();
				return '0x$n';
			case TName(s):
				// #RGB / #RRGGBB / #RRGGBBAA color literal
				advance();
				return '#$s';
			case TMinus:
				advance();
				switch (peek()) {
					case TInteger(n):
						advance();
						return '-$n';
					default:
						error("expected integer after -");
						return "";
				}
			default:
				error('expected value in switch arm, got ' + peek());
				return "";
		}
	}

	function parseRV(s:String):ReferenceableValue {
		final i = Std.parseInt(s);
		if (i != null) return RVInteger(i);
		error('expected integer in range, got "$s"');
		return RVInteger(0);
	}

	@:nullSafety(Off)
	function parseChildNode(node:Null<Node>, defs:ParametersDefinitions):Void {
		final newNode = parseNode(UNTObject(null), node, defs);
		if (newNode != null) {
			if (node != null) node.children.push(newNode);
		}
	}

	function isPropertyColon():Bool {
		final saved = tpos;
		advance();
		final isColon = Type.enumEq(peek(), TColon);
		tpos = saved;
		return isColon;
	}

	/**
		`paths`, `curves` and `layouts` are one block of each per file, found by the file's default
		name (`animatedPath`, `getPaths()`, `layout(…)` look there): a `#name` on one would register it
		under that name, where nothing finds it, so it is refused (PRS-21).
	**/
	function refuseBlockName(kind:String, updatableName:UpdatableNameType):Void {
		final name:Null<String> = switch (updatableName) {
			case UNTObject(n) | UNTUpdatable(n): n;
			case UNTIndexed(n, _) | UNTIndexed2D(n, _, _): n;
		};
		if (name != null)
			error('#$name $kind: a $kind block takes no name — write $kind { … } (one per file; its entries carry the names)');
	}

	/** The format this parser reads: `version: 1.0` up to `1.FORMAT_MINOR` (DEC-6). **/
	public static final FORMAT_MAJOR = 1;

	public static final FORMAT_MINOR = 0;

	/**
		A file's `version:` is read as `major.minor`: the same major and a minor up to the newest this
		parser knows pass; a newer minor says which format it needs, another major is refused.
	**/
	function checkFormatVersion(v:String):Void {
		final reads = FORMAT_MAJOR + "." + FORMAT_MINOR;
		final parts = v.split(".");
		final major:Null<Int> = parts.length == 2 ? Std.parseInt(parts[0]) : null;
		final minor:Null<Int> = parts.length == 2 && ~/^[0-9]+$/.match(parts[1]) ? Std.parseInt(parts[1]) : null;
		if (major == null || minor == null)
			error('version $v is not a format version: write version: $reads');
		else if (major != FORMAT_MAJOR)
			error('version $v is not a format this library reads (it reads ' + FORMAT_MAJOR + '.0 to $reads)');
		else if (minor > FORMAT_MINOR)
			error('the file needs format $v, this library reads up to $reads: update the library');
	}

	function addNode(name:String, node:Node):Void {
		if (nodes.exists(name)) error('duplicate node #$name');
		nodes.set(name, node);
	}

	// ===================== Main Entry Points =====================

	function parse():MultiAnimResult {
		// Version header
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "version")):
				advance();
				expect(TColon);
				switch (peek()) {
					case TFloat(v):
						advance();
						checkFormatVersion(v);
					case TInteger(v):
						advance();
						checkFormatVersion(v + ".0");
					default:
						error("expected version number");
				}
			default:
				error("Missing version declaration. Files must start with 'version: 1.0'");
		}

		// Parse root nodes
		parseNodes(null, new Map());

		// Check for EOF
		switch (peek()) {
			case TEof:
			default:
				error('unexpected content after main body: ' + peek());
		}
		checkExternalAliases();

		return {
			nodes: nodes,
			imports: imports,
			customFilterRefs: customFilterRefs,
			importPaths: importPaths,
			exports: exports
		};
	}

	// ===================== Graphics =====================

	function parseGraphicsElements():Array<PositionedGraphicsElement> {
		final elements:Array<PositionedGraphicsElement> = [];
		while (true) {
			eatComma();
			switch (peek()) {
				case TClosed:
					advance();
					return elements;
				case TIdentifier(s) if (isKeyword(s, "rect")):
					advance();
					elements.push(parseGraphicsRect());
				case TIdentifier(s) if (isKeyword(s, "circle")):
					advance();
					elements.push(parseGraphicsCircle());
				case TIdentifier(s) if (isKeyword(s, "roundrect")):
					advance();
					elements.push(parseGraphicsRoundRect());
				case TIdentifier(s) if (isKeyword(s, "ellipse")):
					advance();
					elements.push(parseGraphicsEllipse());
				case TIdentifier(s) if (isKeyword(s, "arc")):
					advance();
					elements.push(parseGraphicsArc());
				case TIdentifier(s) if (isKeyword(s, "line")):
					advance();
					elements.push(parseGraphicsLine());
				case TIdentifier(s) if (isKeyword(s, "polygon")):
					advance();
					elements.push(parseGraphicsPolygon());
				case TSemiColon:
					advance();
				default:
					error('expected graphics element or ), got ' + peek());
					return elements;
			}
		}
		return elements;
	}

	function parseGraphicsStyle():GraphicsStyle {
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "filled")):
				advance();
				return GSFilled;
			case TInteger(n):
				advance();
				return GSLineWidth(RVInteger(stringToInt(n)));
			case TFloat(n):
				advance();
				return GSLineWidth(RVFloat(stringToFloat(n)));
			default:
				final rv = parseIntegerOrReference();
				return GSLineWidth(rv);
		}
	}

	function parseGraphicsRect():PositionedGraphicsElement {
		expect(TOpen);
		final color = parseColorOrReference();
		expect(TComma);
		final style = parseGraphicsStyle();
		expect(TComma);
		final width = parseIntegerOrReference();
		expect(TComma);
		final height = parseIntegerOrReference();
		final edge = parseGraphicsEdgeAndClose("rect");
		final pos = parseOptionalElementPos();
		return {element: GERect(color, style, width, height), pos: pos, edge: edge};
	}

	function parseGraphicsCircle():PositionedGraphicsElement {
		expect(TOpen);
		final color = parseColorOrReference();
		expect(TComma);
		final style = parseGraphicsStyle();
		expect(TComma);
		final radius = parseFloatOrReference();
		final edge = parseGraphicsEdgeAndClose("circle");
		final pos = parseOptionalElementPos();
		return {element: GECircle(color, style, radius), pos: pos, edge: edge};
	}

	function parseGraphicsRoundRect():PositionedGraphicsElement {
		expect(TOpen);
		final color = parseColorOrReference();
		expect(TComma);
		final style = parseGraphicsStyle();
		expect(TComma);
		final width = parseIntegerOrReference();
		expect(TComma);
		final height = parseIntegerOrReference();
		expect(TComma);
		final radius = parseIntegerOrReference();
		final edge = parseGraphicsEdgeAndClose("roundrect");
		final pos = parseOptionalElementPos();
		return {element: GERoundRect(color, style, width, height, radius), pos: pos, edge: edge};
	}

	/** `ellipse(color, style, rx, ry)`: centred on its position, as a circle is, `rx` and `ry` its radii. */
	function parseGraphicsEllipse():PositionedGraphicsElement {
		expect(TOpen);
		final color = parseColorOrReference();
		expect(TComma);
		final style = parseGraphicsStyle();
		expect(TComma);
		final radiusX = parseIntegerOrReference();
		expect(TComma);
		final radiusY = parseIntegerOrReference();
		final edge = parseGraphicsEdgeAndClose("ellipse");
		final pos = parseOptionalElementPos();
		return {element: GEEllipse(color, style, radiusX, radiusY), pos: pos, edge: edge};
	}

	function parseGraphicsArc():PositionedGraphicsElement {
		expect(TOpen);
		final color = parseColorOrReference();
		expect(TComma);
		final style = parseGraphicsStyle();
		expect(TComma);
		final radius = parseFloatOrReference();
		expect(TComma);
		final startAngle = parseAngleOrReference();
		expect(TComma);
		final arcAngle = parseAngleOrReference();
		final edge = parseGraphicsEdgeAndClose("arc");
		final pos = parseOptionalElementPos();
		return {element: GEArc(color, style, radius, startAngle, arcAngle), pos: pos, edge: edge};
	}

	function parseGraphicsLine():PositionedGraphicsElement {
		expect(TOpen);
		final color = parseColorOrReference();
		expect(TComma);
		final lineWidth = parseFloatOrReference();
		expect(TComma);
		final start = parseXY();
		expect(TComma);
		final end = parseXY();
		final edge = parseGraphicsEdgeAndClose("line");
		final pos = parseOptionalElementPos();
		return {element: GELine(color, lineWidth, start, end), pos: pos, edge: edge};
	}

	function parseGraphicsPolygon():PositionedGraphicsElement {
		expect(TOpen);
		final color = parseColorOrReference();
		expect(TComma);
		final style = parseGraphicsStyle();
		expect(TComma);
		// Parse comma-separated x,y pairs until )
		final points:Array<Coordinates> = [];
		var edge:Null<GraphicsEdge> = null;
		while (!match(TClosed)) {
			eatComma();
			if (match(TClosed)) break;
			switch (peek()) {
				case TIdentifier(s) if (isKeyword(s, "edge")):
					// edge: after the points, the last argument; it reads the polygon's ")"
					edge = parseGraphicsEdgeRest("polygon");
					break;
				default:
			}
			final x = parseFloatOrReference();
			expect(TComma);
			final y = parseFloatOrReference();
			points.push(OFFSET(x, y));
		}
		final pos = parseOptionalElementPos();
		return {element: GEPolygon(color, style, points), pos: pos, edge: edge};
	}

	/** A shape's optional last argument, `, edge: rough(…) fringe(…)`, and the shape's `)`. **/
	function parseGraphicsEdgeAndClose(shape:String):Null<GraphicsEdge> {
		if (match(TClosed))
			return null;
		expect(TComma);
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "edge")):
			default:
				error('$shape: expected edge: or ")", got ' + peek());
		}
		return parseGraphicsEdgeRest(shape);
	}

	/** `edge: rough(amount, step[, seed: n]) fringe(length, step[, seed: n])`, either or both, up to and with the shape's `)`. **/
	function parseGraphicsEdgeRest(shape:String):GraphicsEdge {
		advance(); // edge
		expect(TColon);
		final edge:GraphicsEdge = {};
		while (!match(TClosed)) {
			switch (peek()) {
				case TIdentifier(s) if (isKeyword(s, "rough")):
					advance();
					if (edge.rough != null) error('$shape: edge: rough is given twice');
					edge.rough = parseGraphicsEdgeStyle(shape, "rough", "amount");
				case TIdentifier(s) if (isKeyword(s, "fringe")):
					advance();
					if (edge.fringe != null) error('$shape: edge: fringe is given twice');
					edge.fringe = parseGraphicsEdgeStyle(shape, "fringe", "length");
				default:
					error('$shape: edge: is rough(amount, step) or fringe(length, step), or both (rough(1, 5) fringe(3, 4)), got ' + peek());
			}
		}
		if (edge.rough == null && edge.fringe == null)
			error('$shape: edge: needs rough(amount, step) or fringe(length, step)');
		return edge;
	}

	/** `(size, step[, seed: n])` of `rough` or `fringe`; a literal step at or below 0 is an error here, one from a parameter when drawn. **/
	function parseGraphicsEdgeStyle(shape:String, kind:String, sizeName:String):GraphicsEdgeStyle {
		expect(TOpen);
		final size = parseFloatOrReference();
		expect(TComma);
		final step = parseFloatOrReference();
		var seed:ReferenceableValue = RVInteger(0);
		if (match(TComma)) {
			switch (peek()) {
				case TIdentifier(s) if (isKeyword(s, "seed")):
					advance();
					expect(TColon);
				default:
			}
			seed = parseIntegerOrReference();
		}
		expect(TClosed);
		final literal:Null<Float> = switch step {
			case RVInteger(v): v;
			case RVFloat(v): v;
			default: null;
		};
		if (literal != null && literal <= 0)
			error('$shape: edge: $kind($sizeName, step): the step is pixels between points, above 0, got $literal');
		return {size: size, step: step, seed: seed};
	}

	/** Parse optional `: x, y` position after a graphics element, defaulting to ZERO */
	function parseOptionalElementPos():Coordinates {
		if (match(TColon)) {
			return parseXY();
		}
		return ZERO;
	}

	// ===================== Pixel Shapes =====================

	/** A pixel shape's arguments in parentheses, `pixel(x, y, c)`, or bare, `pixel x, y, c`. The
	 *  parentheses are the arguments' only when a comma stands inside them at their own depth: a bare
	 *  shape may start with a bracketed expression, `line ($a + 1) * 2, 0, …`. Takes the `(` when so. **/
	function matchShapeArgsOpen():Bool {
		if (!peek().match(TOpen))
			return false;
		var depth = 0;
		var i = tpos;
		while (i < tokens.length) {
			switch (tokens[i].type) {
				case TOpen:
					depth++;
				case TClosed:
					depth--;
					if (depth == 0)
						return false;
				case TComma if (depth == 1):
					advance();
					return true;
				case TEof:
					return false;
				default:
			}
			i++;
		}
		return false;
	}

	function parsePixelShapes():Array<PixelShapes> {
		var shapes:Array<PixelShapes> = [];
		while (!match(TClosed)) {
			eatComma();
			eatSemicolon();
			if (match(TClosed)) break;
			switch (peek()) {
				case TIdentifier(s) if (isKeyword(s, "line")):
					advance();
					final paren = matchShapeArgsOpen();
					final start = parseXY();
					expect(TComma);
					final end = parseXY();
					expect(TComma);
					final color = parseColorOrReference();
					if (paren) expect(TClosed);
					shapes.push(LINE({start: start, end: end, color: color}));
				case TIdentifier(s) if (isKeyword(s, "rect")):
					advance();
					final paren = matchShapeArgsOpen();
					final start = parseXY();
					expect(TComma);
					final width = parseIntegerOrReference();
					expect(TComma);
					final height = parseIntegerOrReference();
					expect(TComma);
					final color = parseColorOrReference();
					if (paren) expect(TClosed);
					shapes.push(RECT({start: start, width: width, height: height, color: color}));
				case TIdentifier(s) if (isKeyword(s, "filledrect")):
					advance();
					final paren = matchShapeArgsOpen();
					final start = parseXY();
					expect(TComma);
					final width = parseIntegerOrReference();
					expect(TComma);
					final height = parseIntegerOrReference();
					expect(TComma);
					final color = parseColorOrReference();
					if (paren) expect(TClosed);
					shapes.push(FILLED_RECT({start: start, width: width, height: height, color: color}));
				case TIdentifier(s) if (isKeyword(s, "pixel")):
					advance();
					final paren = matchShapeArgsOpen();
					final pos = parseXY();
					expect(TComma);
					final color = parseColorOrReference();
					if (paren) expect(TClosed);
					shapes.push(PIXEL({pos: pos, color: color}));
				default:
					error('unexpected pixel shape: ' + peek());
			}
		}
		return shapes;
	}

	// ===================== StateAnim Construct =====================

	function parseStateAnimConstruct():Map<String, StateAnimConstruct> {
		var constructs:Map<String, StateAnimConstruct> = new Map();
		while (!match(TClosed)) {
			eatComma();
			if (match(TClosed)) break;
			final stateName = expectIdentifierOrString();
			expect(TArrow);
			// expect "sheet"
			switch (peek()) {
				case TIdentifier(s) if (isKeyword(s, "sheet")):
					advance();
				default:
					error("expected 'sheet' in construct");
			}
			final sheet = expectIdentifierOrString();
			expect(TComma);
			// The tile name is a string as any other: built from parameters in single quotes
			// ('body_${dir}_human') or with + ("body_" + $dir)
			final name = parseStringOrReference();
			switch (peek()) {
				case TReference(_):
					error('stateanim construct "$stateName": a tile name built from parameters is a single-quoted string, \'body_$${dir}_human\' (or "body_" + $$dir); written bare, the name ends where its $$ starts');
				default:
			}
			expect(TComma);
			final fps = parseIntegerOrReference();
			eatComma();
			var loop = false;
			var center = false;
			// Parse optional flags
			while (true) {
				switch (peek()) {
					case TIdentifier(s) if (isKeyword(s, "loop")):
						advance();
						loop = true;
						eatComma();
					case TIdentifier(s) if (isKeyword(s, "center")):
						advance();
						center = true;
						eatComma();
					default:
						break;
				}
			}
			if (constructs.exists(stateName))
				error('stateanim construct "$stateName" already defined — duplicate names silently shadow each other');
			constructs.set(stateName, IndexedSheet(sheet, name, fps, loop, center));
		}
		return constructs;
	}

	// ===================== Paths =====================

	function parsePaths():PathsDef {
		final was = fractionsAlone;
		fractionsAlone = true;
		final paths = try parsePathsBody() catch (e:Dynamic) {
			fractionsAlone = was;
			throw e;
		}
		fractionsAlone = was;
		return paths;
	}

	function parsePathsBody():PathsDef {
		var paths:PathsDef = new Map();
		while (!match(TCurlyClosed)) {
			final pathName = switch (peek()) {
				case TName(s): advance(); s;
				default: expectIdentifierOrString();
			};
			// expect "path" keyword
			switch (peek()) {
				case TIdentifier(s) if (isKeyword(s, "path")):
					advance();
				default:
					error("expected 'path' keyword");
			}
			expect(TCurlyOpen);
			var pathElements:Array<ParsedPaths> = [];
			while (!match(TCurlyClosed)) {
				eatSemicolon();
				if (match(TCurlyClosed)) break;
				switch (peek()) {
					case TIdentifier(s) if (isKeyword(s, "forward")):
						advance();
						expect(TOpen);
						final distance = parseIntegerOrReference();
						pushPathHeights(pathElements, parsePathHeight(), null, null);
						expect(TClosed);
						pathElements.push(Forward(distance));
					case TIdentifier(s) if (isKeyword(s, "turn")):
						advance();
						expect(TOpen);
						final angle = parseAngleOrReference();
						expect(TClosed);
						pathElements.push(TurnDegrees(angle));
					case TIdentifier(s) if (isKeyword(s, "arc")):
						advance();
						expect(TOpen);
						final radius = parseIntegerOrReference();
						expect(TComma);
						final angleDelta = parseAngleOrReference();
						pushPathHeights(pathElements, parsePathHeight(), null, null);
						expect(TClosed);
						pathElements.push(Arc(radius, angleDelta));
					case TIdentifier(s) if (isKeyword(s, "lineto")):
						advance();
						expect(TOpen);
						final end = parseXY();
						pushPathHeights(pathElements, parsePathHeight(), null, null);
						expect(TClosed);
						pathElements.push(LineTo(end, PCMRelative));
					case TIdentifier(s) if (isKeyword(s, "lineabs")):
						advance();
						expect(TOpen);
						final end = parseXY();
						pushPathHeights(pathElements, parsePathHeight(), null, null);
						expect(TClosed);
						pathElements.push(LineTo(end, PCMAbsolute));
					case TIdentifier(s) if (isKeyword(s, "checkpoint")):
						advance();
						expect(TOpen);
						final cpName = expectIdentifierOrString();
						expect(TClosed);
						pathElements.push(Checkpoint(cpName));
					case TIdentifier(s) if (isKeyword(s, "close")):
						advance();
						pathElements.push(Close);
					case TIdentifier(s) if (isKeyword(s, "moveto")):
						advance();
						expect(TOpen);
						final mode = parseCoordinateMode();
						final target = parseXY();
						pushPathHeights(pathElements, parsePathHeight(), null, null);
						expect(TClosed);
						pathElements.push(MoveTo(target, mode));
					case TIdentifier(s) if (isKeyword(s, "moveabs")):
						advance();
						expect(TOpen);
						final target = parseXY();
						pushPathHeights(pathElements, parsePathHeight(), null, null);
						expect(TClosed);
						pathElements.push(MoveTo(target, PCMAbsolute));
					case TIdentifier(s) if (isKeyword(s, "spiral")):
						advance();
						expect(TOpen);
						final radiusStart = parseIntegerOrReference();
						expect(TComma);
						final radiusEnd = parseIntegerOrReference();
						expect(TComma);
						final angleDelta = parseAngleOrReference();
						pushPathHeights(pathElements, parsePathHeight(), null, null);
						expect(TClosed);
						pathElements.push(Spiral(radiusStart, radiusEnd, angleDelta));
					case TIdentifier(s) if (isKeyword(s, "wave")):
						advance();
						expect(TOpen);
						final amplitude = parseIntegerOrReference();
						expect(TComma);
						final wavelength = parseIntegerOrReference();
						expect(TComma);
						final count = parseIntegerOrReference();
						pushPathHeights(pathElements, parsePathHeight(), null, null);
						expect(TClosed);
						pathElements.push(Wave(amplitude, wavelength, count));
					case TIdentifier(s) if (isKeyword(s, "bezierabs")):
						advance();
						expect(TOpen);
						final end = parseXY();
						final zEnd = parsePathHeight();
						expect(TComma);
						final control1 = parseXY();
						final zControl1 = parsePathHeight();
						if (match(TClosed)) {
							pushPathHeights(pathElements, zEnd, zControl1, null);
							pathElements.push(Bezier2To(end, control1, PCMAbsolute, null));
						} else {
							expect(TComma);
							switch (peek()) {
								case TIdentifier(s2) if (isKeyword(s2, "smoothing")):
									final smoothing = parsePathSmoothing();
									expect(TClosed);
									pushPathHeights(pathElements, zEnd, zControl1, null);
									pathElements.push(Bezier2To(end, control1, PCMAbsolute, smoothing));
								default:
									final control2 = parseXY();
									pushPathHeights(pathElements, zEnd, zControl1, parsePathHeight());
									if (match(TClosed)) {
										pathElements.push(Bezier3To(end, control1, control2, PCMAbsolute, null));
									} else {
										expect(TComma);
										final smoothing = parsePathSmoothing();
										expect(TClosed);
										pathElements.push(Bezier3To(end, control1, control2, PCMAbsolute, smoothing));
									}
							}
						}
					case TIdentifier(s) if (isKeyword(s, "bezier")):
						advance();
						expect(TOpen);
						final bezierMode = parseCoordinateMode();
						final end = parseXY();
						final zEnd = parsePathHeight();
						expect(TComma);
						final control1 = parseXY();
						final zControl1 = parsePathHeight();
						if (match(TClosed)) {
							pushPathHeights(pathElements, zEnd, zControl1, null);
							pathElements.push(Bezier2To(end, control1, bezierMode, null));
						} else {
							expect(TComma);
							// Check for smoothing or second control point
							switch (peek()) {
								case TIdentifier(s2) if (isKeyword(s2, "smoothing")):
									final smoothing = parsePathSmoothing();
									expect(TClosed);
									pushPathHeights(pathElements, zEnd, zControl1, null);
									pathElements.push(Bezier2To(end, control1, bezierMode, smoothing));
								default:
									final control2 = parseXY();
									pushPathHeights(pathElements, zEnd, zControl1, parsePathHeight());
									if (match(TClosed)) {
										pathElements.push(Bezier3To(end, control1, control2, bezierMode, null));
									} else {
										expect(TComma);
										final smoothing = parsePathSmoothing();
										expect(TClosed);
										pathElements.push(Bezier3To(end, control1, control2, bezierMode, smoothing));
									}
							}
						}
					default:
						error('unexpected path element: ' + peek());
				}
			}
			if (paths.exists(pathName))
				error('path "$pathName" already defined — duplicate names silently shadow each other');
			paths.set(pathName, pathElements);
		}
		return paths;
	}

	/** `, z: n` after a path's point or numbers: a height. Null when none is written, and nothing is read. */
	function parsePathHeight():Null<ReferenceableValue> {
		if (!Type.enumEq(peek(), TComma) || tpos + 2 >= tokens.length)
			return null;
		switch (tokens[tpos + 1].type) {
			case TIdentifier(s) if (s == "z" || s == "Z"):
			default:
				return null;
		}
		if (!Type.enumEq(tokens[tpos + 2].type, TColon))
			return null;
		advance();
		advance();
		advance();
		return parseFloatOrReference();
	}

	/** The heights of the command about to be pushed, when it has any. */
	function pushPathHeights(into:Array<ParsedPaths>, end:Null<ReferenceableValue>, control1:Null<ReferenceableValue>,
			control2:Null<ReferenceableValue>):Void {
		if (end != null || control1 != null || control2 != null)
			into.push(Heights(end, control1, control2));
	}

	function parseCoordinateMode():Null<PathCoordinateMode> {
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "absolute")):
				advance();
				expect(TComma);
				return PCMAbsolute;
			case TIdentifier(s) if (isKeyword(s, "relative")):
				advance();
				expect(TComma);
				return PCMRelative;
			default:
				return null;
		}
	}

	function parsePathSmoothing():Null<SmoothingType> {
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "smoothing")):
				advance();
				expect(TColon);
				switch (peek()) {
					case TIdentifier(s2) if (isKeyword(s2, "auto")):
						advance();
						return STAuto;
					case TIdentifier(s2) if (isKeyword(s2, "none")):
						advance();
						return STNone;
					default:
						return STDistance(parseFloatOrReference());
				}
			default:
				return null;
		}
	}

	// ===================== Animated Path =====================

	@:nullSafety(Off)
	function parseAnimatedPath():AnimatedPathDef {
		var curveAssignments:Array<AnimatedPathCurveAssignment> = [];
		var events:Array<AnimatedPathTimedEvent> = [];
		var mode:Null<AnimatedPathModeType> = null;
		var speed:Null<ReferenceableValue> = null;
		var duration:Null<ReferenceableValue> = null;
		var pathName:Null<String> = null;
		var loop:Bool = false;
		var pingPong:Bool = false;

		while (!match(TCurlyClosed)) {
			switch (peek()) {
				// type: distance | time
				case TIdentifier(s) if (isKeyword(s, "type")):
					advance();
					expect(TColon);
					final modeStr = expectIdentifierOrString();
					mode = switch (modeStr.toLowerCase()) {
						case "distance": APDistance;
						case "time": APTime;
						default: error('expected "distance" or "time", got "$modeStr"');
					};
				// speed: <float>
				case TIdentifier(s) if (isKeyword(s, "speed")):
					advance();
					expect(TColon);
					speed = parseFloatOrReference();
				// duration: <float>
				case TIdentifier(s) if (isKeyword(s, "duration")):
					advance();
					expect(TColon);
					duration = parseFloatOrReference();
				// loop: true|false
				case TIdentifier(s) if (isKeyword(s, "loop")):
					advance();
					expect(TColon);
					loop = parseBool();
				// pingPong: true|false
				case TIdentifier(s) if (isKeyword(s, "pingpong")):
					advance();
					expect(TColon);
					pingPong = parseBool();
				// path: <pathName>
				case TIdentifier(s) if (isKeyword(s, "path")):
					advance();
					expect(TColon);
					pathName = expectIdentifierOrString();
				// easing: <easingType> (shorthand for 0.0: progressCurve: <easing>)
				case TIdentifier(s) if (isKeyword(s, "easing")):
					advance();
					expect(TColon);
					final easingType = parseEasingType();
					curveAssignments.push({at: Rate(RVFloat(0.0)), slot: APProgress, curveName: null, inlineEasing: easingType});
				default:
					// Rate or checkpoint: <float>: ... or <identifier>: ...
					var at:AnimatedPathTime;
					switch (peek()) {
						case TFloat(_) | TInteger(_):
							final rate = parseFloatOrReference();
							at = Rate(rate);
						case TIdentifier(_) | TQuotedString(_):
							final cpName = expectIdentifierOrString();
							at = Checkpoint(cpName);
						default:
							error('expected rate, checkpoint, type, speed, path, or duration, got ' + peek());
							return {mode: mode, speed: speed, duration: duration, pathName: pathName != null ? pathName : "", curveAssignments: curveAssignments, events: events, loop: loop, pingPong: pingPong};
					}
					expect(TColon);
					// Parse comma-separated list of actions at this time point
					parseAnimatedPathActions(at, curveAssignments, events);
			}
		}
		if (pathName == null) error("animatedPath requires a 'path:' field");

		// Validate path exists and checkpoint references are valid
		var pathCheckpoints:Array<String> = [];
		var pathsNode = nodes.get(defaultPathNodeName);
		if (pathsNode != null) {
			switch (pathsNode.type) {
				case PATHS(pathsDef):
					var pathElements = pathsDef.get(pathName);
					if (pathElements == null) error('path "$pathName" not found in paths block');
					for (el in pathElements) {
						switch (el) {
							case Checkpoint(cpName): pathCheckpoints.push(cpName);
							default:
						}
					}
				default:
			}
		} else {
			error("animatedPath requires a paths block to be defined before it");
		}

		// Validate checkpoint references in curve assignments and events
		for (ca in curveAssignments) {
			switch (ca.at) {
				case Checkpoint(cpName):
					if (pathCheckpoints.indexOf(cpName) < 0)
						error('checkpoint "$cpName" not found in path "$pathName" (available: ' + pathCheckpoints.join(", ") + ')');
				default:
			}
		}
		for (ev in events) {
			switch (ev.at) {
				case Checkpoint(cpName):
					if (pathCheckpoints.indexOf(cpName) < 0)
						error('checkpoint "$cpName" not found in path "$pathName" (available: ' + pathCheckpoints.join(", ") + ')');
				default:
			}
		}

		return {mode: mode, speed: speed, duration: duration, pathName: pathName, curveAssignments: curveAssignments, events: events, loop: loop, pingPong: pingPong};
	}

	/** Parse a curve name or inline easing after a curve slot colon.
	 *  Returns {curveName, inlineEasing} — exactly one is non-null. */
	function parseCurveNameOrEasing():{curveName:Null<String>, inlineEasing:Null<EasingType>} {
		final name = expectIdentifierOrString();
		final easing = tryMatchEasingName(name);
		return if (easing != null) {curveName: null, inlineEasing: easing} else {curveName: name, inlineEasing: null};
	}

	function parseAnimatedPathActions(at:AnimatedPathTime, curveAssignments:Array<AnimatedPathCurveAssignment>, events:Array<AnimatedPathTimedEvent>):Void {
		while (true) {
			switch (peek()) {
				case TIdentifier(s) if (isKeyword(s, "event")):
					advance();
					expect(TOpen);
					final eventName = expectIdentifierOrString();
					expect(TClosed);
					events.push({at: at, eventName: eventName});
				case TIdentifier(s) if (isKeyword(s, "speedcurve")):
					advance();
					expect(TColon);
					final c = parseCurveNameOrEasing();
					curveAssignments.push({at: at, slot: APSpeed, curveName: c.curveName, inlineEasing: c.inlineEasing});
				case TIdentifier(s) if (isKeyword(s, "scalecurve")):
					advance();
					expect(TColon);
					final c = parseCurveNameOrEasing();
					curveAssignments.push({at: at, slot: APScale, curveName: c.curveName, inlineEasing: c.inlineEasing});
				case TIdentifier(s) if (isKeyword(s, "alphacurve")):
					advance();
					expect(TColon);
					final c = parseCurveNameOrEasing();
					curveAssignments.push({at: at, slot: APAlpha, curveName: c.curveName, inlineEasing: c.inlineEasing});
				case TIdentifier(s) if (isKeyword(s, "rotationcurve")):
					advance();
					expect(TColon);
					final c = parseCurveNameOrEasing();
					curveAssignments.push({at: at, slot: APRotation, curveName: c.curveName, inlineEasing: c.inlineEasing});
				case TIdentifier(s) if (isKeyword(s, "progresscurve")):
					advance();
					expect(TColon);
					final c = parseCurveNameOrEasing();
					curveAssignments.push({at: at, slot: APProgress, curveName: c.curveName, inlineEasing: c.inlineEasing});
				case TIdentifier(s) if (isKeyword(s, "colorcurve")):
					advance();
					expect(TColon);
					final c = parseCurveNameOrEasing();
					expect(TComma);
					final startColor = parseColorOrReference();
					expect(TComma);
					final endColor = parseColorOrReference();
					curveAssignments.push({at: at, slot: APColor(startColor, endColor), curveName: c.curveName, inlineEasing: c.inlineEasing});
				case TIdentifier(s) if (isKeyword(s, "custom")):
					advance();
					expect(TOpen);
					final customName = expectIdentifierOrString();
					expect(TClosed);
					expect(TColon);
					final c = parseCurveNameOrEasing();
					curveAssignments.push({at: at, slot: APCustom(customName), curveName: c.curveName, inlineEasing: c.inlineEasing});
				default:
					error('expected curve assignment or event, got ' + peek());
					return;
			}
			// Check for comma to continue parsing more actions at this time point
			if (!match(TComma)) return;
		}
	}

	// ===================== Easing =====================

	function parseEasingType():EasingType {
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "linear")): advance(); return Linear;
			case TIdentifier(s) if (isKeyword(s, "easeinquad")): advance(); return EaseInQuad;
			case TIdentifier(s) if (isKeyword(s, "easeoutquad")): advance(); return EaseOutQuad;
			case TIdentifier(s) if (isKeyword(s, "easeinoutquad")): advance(); return EaseInOutQuad;
			case TIdentifier(s) if (isKeyword(s, "easeincubic")): advance(); return EaseInCubic;
			case TIdentifier(s) if (isKeyword(s, "easeoutcubic")): advance(); return EaseOutCubic;
			case TIdentifier(s) if (isKeyword(s, "easeinoutcubic")): advance(); return EaseInOutCubic;
			case TIdentifier(s) if (isKeyword(s, "easeinback")): advance(); return EaseInBack;
			case TIdentifier(s) if (isKeyword(s, "easeoutback")): advance(); return EaseOutBack;
			case TIdentifier(s) if (isKeyword(s, "easeinoutback")): advance(); return EaseInOutBack;
			case TIdentifier(s) if (isKeyword(s, "easeoutbounce")): advance(); return EaseOutBounce;
			case TIdentifier(s) if (isKeyword(s, "easeoutelastic")): advance(); return EaseOutElastic;
			case TIdentifier(s) if (isKeyword(s, "cubicbezier")):
				advance();
				expect(TOpen);
				final x1 = parseFloat_();
				expect(TComma);
				final y1 = parseFloat_();
				expect(TComma);
				final x2 = parseFloat_();
				expect(TComma);
				final y2 = parseFloat_();
				expect(TClosed);
				return CubicBezier(x1, y1, x2, y2);
			default:
				return error('expected easing type, got ' + peek());
		}
	}

	/** Check if a string identifier is a known easing name. Returns null if not. */
	public static function tryMatchEasingName(s:String):Null<EasingType> {
		return switch (s.toLowerCase()) {
			case "linear": Linear;
			case "easeinquad": EaseInQuad;
			case "easeoutquad": EaseOutQuad;
			case "easeinoutquad": EaseInOutQuad;
			case "easeincubic": EaseInCubic;
			case "easeoutcubic": EaseOutCubic;
			case "easeinoutcubic": EaseInOutCubic;
			case "easeinback": EaseInBack;
			case "easeoutback": EaseOutBack;
			case "easeinoutback": EaseInOutBack;
			case "easeoutbounce": EaseOutBounce;
			case "easeoutelastic": EaseOutElastic;
			default: null;
		};
	}

	// ===================== Transitions =====================

	function parseTransitionType():TransitionType {
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "none")):
				advance();
				return TransNone;
			case TIdentifier(s) if (isKeyword(s, "fade")):
				advance();
				return parseTransitionArgs((dur, eas) -> TransFade(dur, eas));
			case TIdentifier(s) if (isKeyword(s, "crossfade")):
				advance();
				return parseTransitionArgs((dur, eas) -> TransCrossfade(dur, eas));
			case TIdentifier(s) if (isKeyword(s, "flipx")):
				advance();
				return parseTransitionArgs((dur, eas) -> TransFlipX(dur, eas));
			case TIdentifier(s) if (isKeyword(s, "flipy")):
				advance();
				return parseTransitionArgs((dur, eas) -> TransFlipY(dur, eas));
			case TIdentifier(s) if (isKeyword(s, "slide")):
				advance();
				expect(TOpen);
				final dir = parseTransitionDirection();
				expect(TComma);
				final dur = parseFloat_();
				var dist:Null<Float> = null;
				var eas:Null<EasingType> = null;
				if (match(TComma)) {
					// Next token could be a number (distance) or an identifier (easing)
					switch (peek()) {
						case TInteger(_) | TFloat(_) | TMinus:
							dist = parseFloat_();
							if (match(TComma)) eas = parseEasingType();
						default:
							eas = parseEasingType();
					}
				}
				expect(TClosed);
				return TransSlide(dir, dur, dist, eas);
			default:
				return error('expected transition type (none, fade, crossfade, flipX, flipY, slide), got ' + peek());
		}
	}

	function parseTransitionArgs(ctor:(Float, Null<EasingType>) -> TransitionType):TransitionType {
		expect(TOpen);
		final dur = parseFloat_();
		var eas:Null<EasingType> = null;
		if (match(TComma)) eas = parseEasingType();
		expect(TClosed);
		return ctor(dur, eas);
	}

	function parseTransitionDirection():TransitionDirection {
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "left")): advance(); return TDLeft;
			case TIdentifier(s) if (isKeyword(s, "right")): advance(); return TDRight;
			case TIdentifier(s) if (isKeyword(s, "up")): advance(); return TDUp;
			case TIdentifier(s) if (isKeyword(s, "down")): advance(); return TDDown;
			default: return error('expected direction (left, right, up, down), got ' + peek());
		}
	}

	// ===================== Curves =====================

	function parseCurves():CurvesDef {
		var curves:CurvesDef = new Map();
		while (!match(TCurlyClosed)) {
			final curveName = switch (peek()) {
				case TName(s): advance(); s;
				default: expectIdentifierOrString();
			};
			// expect "curve" keyword
			switch (peek()) {
				case TIdentifier(s) if (isKeyword(s, "curve")):
					advance();
				default:
					error("expected 'curve' keyword");
			}
			expect(TCurlyOpen);
			var easing:Null<EasingType> = null;
			var points:Null<Array<ParticleCurvePoint>> = null;
			var segments:Null<Array<CurveSegmentDef>> = null;
			var operation:Null<CurveOperation> = null;
			var segExplicit:Array<Bool> = [];
			while (!match(TCurlyClosed)) {
				eatSemicolon();
				if (match(TCurlyClosed)) break;
				switch (peek()) {
					case TIdentifier(s) if (isKeyword(s, "easing")):
						advance();
						expect(TColon);
						easing = parseEasingType();
					case TIdentifier(s) if (isKeyword(s, "points")):
						advance();
						expect(TColon);
						points = parseCurvePoints();
					case TIdentifier(s) if (isKeyword(s, "multiply")):
						advance();
						expect(TColon);
						expect(TBracketOpen);
						var names:Array<String> = [];
						while (!match(TBracketClosed)) {
							if (names.length > 0) expect(TComma);
							names.push(expectIdentifierOrString());
						}
						if (names.length < 2) error("multiply requires at least 2 curve names");
						operation = Multiply(names);
					case TIdentifier(s) if (isKeyword(s, "apply")):
						advance();
						expect(TColon);
						final innerName = expectIdentifierOrString();
						expect(TComma);
						final outerName = expectIdentifierOrString();
						operation = Compose(outerName, innerName);
					case TIdentifier(s) if (isKeyword(s, "invert")):
						advance();
						expect(TColon);
						final invertCurveName = expectIdentifierOrString();
						operation = Invert(invertCurveName);
					case TIdentifier(s) if (isKeyword(s, "scale")):
						advance();
						expect(TColon);
						final scaleCurveName = expectIdentifierOrString();
						expect(TComma);
						final factor = parseCurveValue();
						operation = Scale(scaleCurveName, factor);
					case TBracketOpen:
						if (segments == null) segments = [];
						var explicit = [false];
						segments.push(parseCurveSegment(explicit));
						segExplicit.push(explicit[0]);
						eatComma(); // segments may be comma-separated (documented form)
					default:
						error('expected easing, points, multiply, apply, invert, scale, or segment [start..end] in curve definition, got ' + peek());
				}
			}
			if (operation != null && (easing != null || points != null || segments != null))
				error("cannot mix curve operation with easing/points/segments");
			if (segments != null && (easing != null || points != null))
				error("cannot mix segments with easing/points in the same curve");
			// Auto-chain segments without explicit values: each gets equal fraction of 0..1 output
			if (segments != null && segments.length > 1) {
				var allImplicit = true;
				for (e in segExplicit) if (e) { allImplicit = false; break; }
				if (allImplicit) {
					var n = segments.length;
					for (i in 0...n) {
						segments[i].valueStart = RVFloat(i / n);
						segments[i].valueEnd = RVFloat((i + 1) / n);
					}
				}
			}
			if (curves.exists(curveName))
				error('curve "$curveName" already defined — duplicate names silently shadow each other');
			curves.set(curveName, {easing: easing, points: points, segments: segments, operation: operation});
		}
		return curves;
	}

	function parseCurveSegment(explicitOut:Array<Bool>):CurveSegmentDef {
		expect(TBracketOpen);
		final timeStart = parseFloatOrReference();
		expect(TDoubleDot);
		final timeEnd = parseFloatOrReference();
		expect(TBracketClosed);
		final easing = parseEasingType();
		var valueStart:ReferenceableValue = RVFloat(0.0);
		var valueEnd:ReferenceableValue = RVFloat(1.0);
		if (match(TOpen)) {
			valueStart = parseCurveValue();
			expect(TComma);
			valueEnd = parseCurveValue();
			expect(TClosed);
			explicitOut[0] = true;
		}
		return {
			timeStart: timeStart,
			timeEnd: timeEnd,
			easing: easing,
			valueStart: valueStart,
			valueEnd: valueEnd
		};
	}

	// ===================== Autotile =====================

	function parseAutotile():AutotileDef {
		var format:Null<AutotileFormat> = null;
		var source:Null<AutotileSource> = null;
		var tileSize:Null<ReferenceableValue> = null;
		var mapping:Null<Map<Int, Int>> = null;
		var alternates:Null<Map<Int, Array<Int>>> = null;
		var transforms:Null<Map<Int, Array<Int>>> = null;
		var region:Null<Array<ReferenceableValue>> = null;
		var margin:Null<ReferenceableValue> = null;
		var spacing:Null<ReferenceableValue> = null;
		var allowPartialMapping:Bool = false;
		var rpgKind:Null<RpgMakerAutotile> = null;
		var blockX:Null<Int> = null;
		var blockY = 0;
		// hex64: the sheet's side for each bit, as our direction numbers, and whether a bit is set where
		// the neighbour is another terrain (`facing: other`)
		var sides:Null<Array<Int>> = null;
		var hexSides:Null<String> = null;
		var facingOther = false;
		var collide:Null<Map<Int, TileCollide>> = null;

		function setSource(s:AutotileSource) {
			if (source != null)
				error("autotile has more than one source (use exactly one of sheet:, file:, tiles:, demo:)");
			source = s;
		}

		while (!match(TCurlyClosed)) {
			switch (peek()) {
				case TIdentifier(s) if (isKeyword(s, "format")):
					advance();
					expect(TColon);
					switch (peek()) {
						case TIdentifier(s2) if (isKeyword(s2, "cross")):
							advance();
							format = Cross;
						case TIdentifier(s2) if (isKeyword(s2, "blob47")):
							advance();
							format = Blob47;
						case TIdentifier(s2) if (isKeyword(s2, "corner")):
							advance();
							format = Corner;
						case TIdentifier(s2) if (isKeyword(s2, "hex64")):
							advance();
							format = Hex64;
						case TIdentifier(s2) if (isKeyword(s2, "connect16")):
							advance();
							format = Connect16;
						default:
							error("expected cross, blob47, corner, hex64 or connect16");
					}
				case TIdentifier(s) if (isKeyword(s, "sheet")):
					advance();
					expect(TColon);
					final sheet = parseStringOrReference();
					expect(TComma);
					switch (peek()) {
						case TIdentifier(s2) if (isKeyword(s2, "prefix")):
							advance();
							expect(TColon);
							final prefix = parseStringOrReference();
							setSource(ATSAtlas(sheet, prefix));
						case TIdentifier(s2) if (isKeyword(s2, "name")):
							advance();
							expect(TColon);
							final name = parseStringOrReference();
							setSource(ATSAtlasIndexed(sheet, name));
						case TIdentifier(s2) if (isKeyword(s2, "region")):
							error('autotile "sheet: ..., region: [...]" is not supported - use file: "image.png" with region: [x, y, w, h]');
						default:
							error("expected prefix: or name: after sheet");
					}
				case TIdentifier(s) if (isKeyword(s, "file")):
					advance();
					expect(TColon);
					final filename = parseStringOrReference();
					setSource(ATSFile(filename));
				case TIdentifier(s) if (isKeyword(s, "tiles")):
					advance();
					expect(TColon);
					final tiles = parseTileSources();
					if (tiles.length == 0)
						error("autotile tiles: needs at least one tile source");
					setSource(ATSTiles(tiles));
				case TIdentifier(s) if (isKeyword(s, "demo")):
					advance();
					expect(TColon);
					final edgeColor = parseColorOrReference();
					expect(TComma);
					final fillColor = parseColorOrReference();
					setSource(ATSDemo(edgeColor, fillColor));
				case TIdentifier(s) if (isKeyword(s, "tilesize")):
					advance();
					expect(TColon);
					tileSize = parseIntegerOrReference();
				case TIdentifier(s) if (isKeyword(s, "depth")):
					error("autotile depth: was removed (elevation rendering is not supported)");
				case TIdentifier(s) if (isKeyword(s, "mapping")):
					advance();
					expect(TColon);
					expect(TBracketOpen);
					final parsed = parseAutotileMapping();
					mapping = parsed.mapping;
					alternates = parsed.alternates;
					transforms = parsed.transforms;
				case TIdentifier(s) if (isKeyword(s, "margin")):
					advance();
					expect(TColon);
					if (margin != null) error("autotile margin already set");
					margin = parseIntegerOrReference();
				case TIdentifier(s) if (isKeyword(s, "spacing")):
					advance();
					expect(TColon);
					if (spacing != null) error("autotile spacing already set");
					spacing = parseIntegerOrReference();
				case TIdentifier(s) if (isKeyword(s, "allowpartialmapping")):
					advance();
					expect(TColon);
					allowPartialMapping = parseBool();
				case TIdentifier(s) if (isKeyword(s, "sides")):
					// hex64: the side each bit of the sheet's index stands for, bit 0 first
					advance();
					expect(TColon);
					if (sides != null) error("autotile sides: already set");
					final names:Array<String> = [];
					while (names.length < 6) {
						if (names.length > 0) eatComma();
						names.push(expectIdentifierOrString().toLowerCase());
					}
					final parsedSides = hexSidesOf(names);
					sides = parsedSides.directions;
					hexSides = parsedSides.orientation;
				case TIdentifier(s) if (isKeyword(s, "facing")):
					// hex64: a bit set where the neighbour is the same terrain (the default) or another
					advance();
					expect(TColon);
					final word = expectIdentifierOrString().toLowerCase();
					facingOther = switch word {
						case "same": false;
						case "other": true;
						default: error('autotile facing: same or other, got "$word"');
					};
				case TIdentifier(s) if (isKeyword(s, "collide")):
					// the shape of the cell each piece is drawn on, by index
					advance();
					if (collide != null) error("autotile collide { } is given twice");
					collide = parseAutotileCollide();
				case TIdentifier(s) if (isKeyword(s, "rpgmaker")):
					// an RPG Maker block assembled quarter by quarter into the 47 blob tiles
					advance();
					expect(TColon);
					if (rpgKind != null) error("autotile rpgmaker: already set");
					final kind = expectIdentifierOrString().toLowerCase();
					rpgKind = switch kind {
						case "floor": RMFloor;
						case "wall": RMWall;
						case "waterfall": RMWaterfall;
						default: error('autotile rpgmaker: floor, wall or waterfall, got "$kind"');
					};
				case TIdentifier(s) if (isKeyword(s, "block")):
					// where the RPG Maker block is on the sheet, in tiles from its top left
					advance();
					expect(TColon);
					if (blockX != null) error("autotile block: already set");
					blockX = parseInteger();
					expect(TComma);
					blockY = parseInteger();
					if (blockX < 0 || blockY < 0) error("autotile block: is a place on the sheet, in tiles, 0 or more");
				case TIdentifier(s) if (isKeyword(s, "region")):
					advance();
					expect(TColon);
					expect(TBracketOpen);
					region = [];
					while (!match(TBracketClosed)) {
						eatComma();
						if (match(TBracketClosed)) break;
						region.push(parseIntegerOrReference());
					}
					if (region.length != 4)
						error('autotile region: expects [x, y, width, height], got ' + region.length + ' values');
				default:
					error('unexpected autotile property: ' + peek());
			}
		}

		if (format == null) { error("autotile requires format"); return cast null; }
		if (source == null) { error("autotile requires a source (sheet:, file:, tiles: or demo:)"); return cast null; }
		if (tileSize == null) { error("autotile requires tileSize"); return cast null; }

		final fmt:AutotileFormat = cast format;
		final src:AutotileSource = cast source;
		if (region != null) {
			switch (src) {
				case ATSFile(_):
				default: error("autotile region: only applies to a file: source");
			}
		}
		if (margin != null || spacing != null) {
			switch (src) {
				case ATSFile(_):
				default: error("autotile margin: and spacing: only apply to a file: source (an atlas names its tiles where they are)");
			}
		}
		if (blockX != null && rpgKind == null)
			error("autotile block: places an RPG Maker block (rpgmaker: floor, wall or waterfall)");
		if (rpgKind != null) {
			switch (src) {
				case ATSFile(_) | ATSAtlasIndexed(_, _):
				default: error("autotile rpgmaker: reads a sheet: a file: or a sheet: with name:");
			}
			if (fmt != Blob47)
				error("autotile rpgmaker: is assembled into the 47 blob tiles: format: blob47");
			if (mapping != null)
				error("autotile rpgmaker: makes every shape from the block: no mapping:");
			if (region != null || margin != null || spacing != null)
				error("autotile rpgmaker: takes block: for where the block is, not region:, margin: or spacing:");
			switch (tileSize) {
				case RVInteger(n) if (n % 2 != 0):
					error('autotile rpgmaker: tileSize must be even (a quarter piece is half a tile), got $n');
				default:
			}
		}
		final shapes = collide;
		if (shapes != null) {
			if (fmt == Corner)
				error("autotile collide { }: the corner format draws its pieces on the corners between cells, so a piece is no cell's; give the terrain a collide:");
			final count = switch (fmt) {
				case Cross: bh.base.Autotile.CROSS_TILE_COUNT;
				case Blob47: bh.base.Autotile.BLOB47_TILE_COUNT;
				case Corner: bh.base.Autotile.CORNER_TILE_COUNT;
				case Hex64: bh.base.Autotile.HEX64_TILE_COUNT;
				case Connect16: bh.base.Autotile.CONNECT16_TILE_COUNT;
			};
			for (k => shape in shapes) {
				if (k < 0 || k >= count)
					error('autotile collide: index $k is not one of this format\'s (0-' + (count - 1) + ')');
				if (fmt == Hex64 && collideNeedsSquare(shape))
					error('autotile collide: index $k: a hex64 piece is full or none; half, slope, oneway and poly are in the square cell\'s terms');
				// a tileSize a number: its pieces' box is known here (any other is the builder's to check)
				switch (tileSize) {
					case RVInteger(n): oneWayInsetFits('autotile collide $k', shape, n, n, "piece");
					default:
				}
			}
		}
		if ((sides != null || facingOther) && fmt != Hex64)
			error("autotile sides: and facing: say how a hex64 sheet numbers its tiles; this autotile is not hex64");
		if (sides != null || facingOther) {
			switch (src) {
				case ATSDemo(_, _): error("autotile demo: draws its own tiles, numbered as the engine numbers them: no sides: or facing:");
				default:
			}
		}
		if (mapping != null) {
			switch (src) {
				case ATSDemo(_, _): error("autotile demo: source generates its own tiles and does not take mapping:");
				default:
			}
			final indexCount = switch (fmt) {
				case Cross: bh.base.Autotile.CROSS_TILE_COUNT;
				case Blob47: bh.base.Autotile.BLOB47_TILE_COUNT;
				case Corner: bh.base.Autotile.CORNER_TILE_COUNT;
				case Hex64: bh.base.Autotile.HEX64_TILE_COUNT;
				case Connect16: bh.base.Autotile.CONNECT16_TILE_COUNT;
			};
			for (key => target in mapping) {
				if (key < 0 || key >= indexCount)
					error('autotile mapping key $key is not a valid index for this format (0-' + (indexCount - 1) + ')');
				if (target < 0)
					error('autotile mapping $key:$target - source index must be >= 0');
			}
			if (alternates != null)
				for (key => more in alternates)
					for (target in more)
						if (target < 0)
							error('autotile mapping $key: a source index must be >= 0, got $target');
		}
		// a hex64 autotile is laid on hexes, which a quarter turn does not keep (a half turn does)
		if (fmt == Hex64 && transforms != null)
			for (key => turns in transforms)
				for (turn in turns)
					if ((bh.base.Autotile.rotationOf(turn) & 1) != 0)
						error('autotile mapping $key: a hex64 piece is laid on a hex, which a quarter turn (rot90, rot270) does not keep; flipX, flipY and rot180 do');

		if (sides != null || facingOther) {
			// the sheet's numbering made ours: mapping, alternates and transforms are keyed by the sheet's
			// index as written, and come out keyed by the engine's (`Autotile.getHexIndex`)
			final order:Array<Int> = sides ?? [0, 1, 2, 3, 4, 5];
			final byIndex = new Map<Int, Int>();
			final moreByIndex = new Map<Int, Array<Int>>();
			final turnsByIndex = new Map<Int, Array<Int>>();
			for (ours in 0...bh.base.Autotile.HEX64_TILE_COUNT) {
				final sheet = bh.base.Autotile.hexSheetIndex(ours, order, facingOther);
				if (mapping == null) {
					byIndex.set(ours, sheet);
					continue;
				}
				final target = mapping.get(sheet);
				if (target == null)
					continue;
				byIndex.set(ours, target);
				final more = alternates != null ? alternates.get(sheet) : null;
				if (more != null)
					moreByIndex.set(ours, more);
				final turns = transforms != null ? transforms.get(sheet) : null;
				if (turns != null)
					turnsByIndex.set(ours, turns);
			}
			mapping = byIndex;
			alternates = alternates != null ? moreByIndex : null;
			transforms = transforms != null ? turnsByIndex : null;
		}

		return {
			format: fmt,
			source: src,
			tileSize: cast tileSize,
			hexSides: hexSides,
			mapping: mapping,
			alternates: alternates,
			transforms: transforms,
			region: region,
			margin: margin,
			spacing: spacing,
			allowPartialMapping: allowPartialMapping,
			rpgmaker: rpgKind == null ? null : {kind: rpgKind, blockX: blockX ?? 0, blockY: blockY},
			collide: collide
		};
	}

	/**
		The six side names of a hex64 `sides:` as the engine's direction numbers (`TileGrid`: pointy NE 0,
		E 1, SE 2, SW 3, W 4, NW 5; flat N 0, NE 1, SE 2, S 3, SW 4, NW 5), and the hexes they are of: E
		and W name a pointy hex's sides, N and S a flat one's. Each side once.
	**/
	function hexSidesOf(names:Array<String>):{directions:Array<Int>, orientation:String} {
		final pointy = names.contains("e") || names.contains("w");
		final flat = names.contains("n") || names.contains("s");
		if (pointy && flat)
			error("autotile sides: are a pointy hex's (ne, e, se, sw, w, nw) or a flat one's (n, ne, se, s, sw, nw), not both: " + names.join(", "));
		if (!pointy && !flat)
			error("autotile sides: name all six sides: a pointy hex's ne, e, se, sw, w, nw or a flat one's n, ne, se, s, sw, nw");
		final all = pointy ? ["ne", "e", "se", "sw", "w", "nw"] : ["n", "ne", "se", "s", "sw", "nw"];
		final directions:Array<Int> = [];
		for (n in names) {
			final d = all.indexOf(n);
			if (d < 0)
				error('autotile sides: "$n" is not a side of a ' + (pointy ? "pointy" : "flat") + ' hex (' + all.join(", ") + ')');
			if (directions.contains(d))
				error('autotile sides: "$n" is named twice; each of the six sides once, bit 0 first');
			directions.push(d);
		}
		return {directions: directions, orientation: pointy ? "pointy" : "flat"};
	}

	/**
		Two entry forms, may be mixed: `target` (key = position in the list) or `key:target`. A target
		may be several, `7 | 8 | 9`: the first goes to `mapping`, the rest to `alternates`, and a
		position draws one of them by turns (a source index given twice is drawn that much more often).
	**/
	function parseAutotileMapping():{mapping:Map<Int, Int>, alternates:Null<Map<Int, Array<Int>>>, transforms:Null<Map<Int, Array<Int>>>} {
		var map:Map<Int, Int> = new Map();
		var alternates:Null<Map<Int, Array<Int>>> = null;
		var transforms:Null<Map<Int, Array<Int>>> = null;
		var seqIdx = 0;
		while (!match(TBracketClosed)) {
			eatComma();
			if (match(TBracketClosed)) break;
			final idx = parseInteger();
			var key = seqIdx;
			var target = idx;
			if (match(TColon)) {
				key = idx;
				target = parseInteger();
			}
			if (map.exists(key))
				error('autotile mapping has more than one entry for index $key');
			map.set(key, target);
			final turned = [parseAutotileTransform(key)];
			if (match(TPipe)) {
				final more:Array<Int> = [];
				do {
					more.push(parseInteger());
					turned.push(parseAutotileTransform(key));
				} while (match(TPipe));
				if (alternates == null)
					alternates = new Map();
				alternates.set(key, more);
			}
			if (Lambda.exists(turned, t -> t != 0)) {
				if (transforms == null)
					transforms = new Map();
				transforms.set(key, turned);
			}
			seqIdx++;
		}
		return {mapping: map, alternates: alternates, transforms: transforms};
	}

	/** After a source index: `flipX`, `flipY` and one of `rot90`, `rot180`, `rot270`, in any order, each once. **/
	function parseAutotileTransform(key:Int):Int {
		return parseTurnWords('autotile mapping $key');
	}

	/** `flipX`, `flipY` and one of `rot90`, `rot180`, `rot270`, in any order, each once: `Autotile.transform`'s bits, 0 for none. **/
	function parseTurnWords(what:String):Int {
		var flipX = false;
		var flipY = false;
		var turns = -1;
		while (true) {
			switch (peek()) {
				case TIdentifier(s) if (isKeyword(s, "flipx")):
					advance();
					if (flipX) error('$what: flipX given twice');
					flipX = true;
				case TIdentifier(s) if (isKeyword(s, "flipy")):
					advance();
					if (flipY) error('$what: flipY given twice');
					flipY = true;
				case TIdentifier(s) if (isKeyword(s, "rot90") || isKeyword(s, "rot180") || isKeyword(s, "rot270")):
					advance();
					if (turns >= 0) error('$what: one rotation only (rot90, rot180 or rot270)');
					turns = isKeyword(s, "rot90") ? 1 : isKeyword(s, "rot180") ? 2 : 3;
				default:
					return bh.base.Autotile.transform(flipX, flipY, turns < 0 ? 0 : turns);
			}
		}
	}

	/** Whether the next token is a turn word (`flipX`, `flipY`, `rot90`, `rot180`, `rot270`). **/
	function atTurnWord():Bool {
		return switch (peek()) {
			case TIdentifier(s): isKeyword(s, "flipx") || isKeyword(s, "flipy") || isKeyword(s, "rot90") || isKeyword(s, "rot180") || isKeyword(s, "rot270");
			default: false;
		};
	}

	// ===================== Sounds =====================

	/** A number with an optional unit written against it: `-3db`, `30ms`, `0.5s`, `70%`, `5`.
	 *  The unit is "" when none, "%" for a percent sign. */
	function parseUnitNumber():{value:Float, unit:String} {
		final value = parseFloat_();
		var unit = "";
		switch (peek()) {
			case TPercent:
				advance();
				unit = "%";
			case TIdentifier(u) if (u.toLowerCase() == "db" || u.toLowerCase() == "ms" || u.toLowerCase() == "s"):
				advance();
				unit = u.toLowerCase();
			default:
		}
		return {value: value, unit: unit};
	}

	/** `a..b` or `a`, each with a unit or not; a unit on one side holds for both. Units allowed are
	 *  `allowed`; a bare number takes `bare`. The values come back in `unit`. */
	function parseUnitRange(what:String, allowed:Array<String>, bare:String):{min:Float, max:Float, unit:String} {
		final a = parseUnitNumber();
		var b = a;
		if (match(TDoubleDot))
			b = parseUnitNumber();
		var unit = a.unit != "" ? a.unit : b.unit;
		if (unit == "")
			unit = bare;
		if (!allowed.contains(unit))
			error('$what: expected a number in ' + allowed.join(" or ") + ', got "$unit"');
		if (a.unit != "" && b.unit != "" && a.unit != b.unit)
			error('$what: both ends of a range take the same unit, got ' + a.unit + ' and ' + b.unit);
		final min = a.value, max = b.value;
		if (max < min)
			error('$what: a range runs low to high, got $min..$max');
		return {min: min, max: max, unit: unit};
	}

	/** Seconds from a time written as `30ms`, `0.3s` or a bare number of milliseconds. */
	function parseSecondsRange(what:String):{min:Float, max:Float} {
		final r = parseUnitRange(what, ["ms", "s"], "ms");
		if (r.min < 0)
			error('$what: a time is not negative');
		final k = r.unit == "s" ? 1.0 : 0.001;
		return {min: r.min * k, max: r.max * k};
	}

	/** `#name sounds { bus: ui  param surface: [stone, grass]  name @(cond) { file: "…", … } }` */
	function parseSounds(blockName:String):SoundsDef {
		final def:SoundsDef = {bus: null, params: [], defs: new Map(), sounds: []};

		// `file:`, `files:`, `pick:`, `volume:`, `pitch:`, `delay:`, `chance:` of a layer, or of a
		// sound written with its own files. Returns whether the key was one of these.
		function parseLayerKey(key:String, layer:SoundLayerDef, where:String, inLayer:Bool):Bool {
			switch (key.toLowerCase()) {
				case "file":
					expect(TColon);
					if (layer.files.length > 0) error('$where: files given twice');
					layer.files = [expectIdentifierOrString()];
				case "files":
					expect(TColon);
					if (layer.files.length > 0) error('$where: files given twice');
					layer.files = parseStringArray();
					if (layer.files.length == 0) error('$where: files: [] is empty');
				case "pick":
					expect(TColon);
					final how = expectIdentifierOrString().toLowerCase();
					layer.pick = switch how {
						case "random": PickRandom;
						case "shuffle": PickShuffle;
						case "turn": PickTurn;
						default: error('$where: pick: random, shuffle or turn, got "$how"');
					};
				case "volume":
					expect(TColon);
					final r = parseUnitRange('$where: volume', ["db"], "db");
					layer.volumeMinDb = r.min;
					layer.volumeMaxDb = r.max;
				case "pitch":
					expect(TColon);
					// `-5%..5%` a shift, `1.2` a rate, `0.9..1.1` a range of rates
					final r = parseUnitRange('$where: pitch', ["%", ""], "");
					if (r.unit == "%") {
						layer.pitchMin = 1 + r.min / 100;
						layer.pitchMax = 1 + r.max / 100;
					} else {
						layer.pitchMin = r.min;
						layer.pitchMax = r.max;
					}
					if (layer.pitchMin <= 0) error('$where: a pitch stays above zero');
				case "delay":
					if (!inLayer) error('$where: delay: is a layer\'s (put the files in a layer)');
					expect(TColon);
					final r = parseSecondsRange('$where: delay');
					layer.delayMin = r.min;
					layer.delayMax = r.max;
				case "chance":
					if (!inLayer) error('$where: chance: is a layer\'s (put the files in a layer)');
					expect(TColon);
					final r = parseUnitRange('$where: chance', ["%", ""], "");
					if (r.min != r.max) error('$where: chance is one number');
					layer.chance = r.unit == "%" ? r.min / 100 : r.min;
					if (layer.chance < 0 || layer.chance > 1) error('$where: chance is 0% to 100%');
				case "loop":
					// `loop: yes`: round and round until the sound is stopped (a hum, an engine)
					expect(TColon);
					layer.loop = parseBool();
				case "on":
					// `on: stop`: played as the sound stops, in place of starting with it (an engine's cut-off)
					if (!inLayer) error('$where: on: is a layer\'s (put the files in a layer)');
					expect(TColon);
					final when = expectIdentifierOrString().toLowerCase();
					layer.onStop = switch when {
						case "start": false;
						case "stop": true;
						default: error('$where: on: start or stop, got "$when"');
					};
				default:
					return false;
			}
			match(TComma);
			return true;
		}

		function newLayer(name:String, line:Int):SoundLayerDef {
			return {
				name: name, files: [], pick: PickRandom, volumeMinDb: 0, volumeMaxDb: 0, pitchMin: 1, pitchMax: 1,
				delayMin: 0, delayMax: 0, chance: 1, loop: false, onStop: false, line: line
			};
		}

		function parseSound(name:String, conditional:NodeConditionalValues, line:Int):SoundDef {
			final where = '$blockName.$name';
			final own = newLayer("", line);
			final sound:SoundDef = {
				name: name, bus: null, layers: [], voices: 0, steal: StealOldest, cooldown: 0, priority: 1,
				fadeIn: 0, fadeOut: 0, conditional: conditional, line: line
			};
			var ownKeys = false;
			while (!match(TCurlyClosed)) {
				final keyLine = peekToken().line;
				final key = expectIdentifierOrString();
				switch (key.toLowerCase()) {
					case "layer":
						final layerName = expectIdentifierOrString();
						for (l in sound.layers)
							if (l.name == layerName) error('$where: layer $layerName is given twice');
						expect(TCurlyOpen);
						final layer = newLayer(layerName, keyLine);
						while (!match(TCurlyClosed)) {
							final k = expectIdentifierOrString();
							if (!parseLayerKey(k, layer, '$where layer $layerName', true))
								error('$where layer $layerName: unknown key "$k" (file, files, pick, volume, pitch, delay, chance, loop, on)');
						}
						if (layer.files.length == 0) error('$where layer $layerName: no file');
						if (layer.loop && layer.onStop) error('$where layer $layerName: a layer on: stop plays once, it cannot loop');
						sound.layers.push(layer);
					case "bus":
						expect(TColon);
						sound.bus = expectIdentifierOrString();
						match(TComma);
					case "voices":
						expect(TColon);
						sound.voices = parseInteger();
						if (sound.voices < 0) error('$where: voices is 0 (no limit) or more');
						match(TComma);
					case "steal":
						expect(TColon);
						final how = expectIdentifierOrString().toLowerCase();
						sound.steal = switch how {
							case "oldest": StealOldest;
							case "quietest": StealQuietest;
							case "none": StealNone;
							default: error('$where: steal: oldest, quietest or none, got "$how"');
						};
						match(TComma);
					case "cooldown":
						expect(TColon);
						final r = parseSecondsRange('$where: cooldown');
						if (r.min != r.max) error('$where: cooldown is one time');
						sound.cooldown = r.min;
						match(TComma);
					case "pan":
						// where it is heard, -1 wholly left to 1 wholly right (a range rolled once a play);
						// any pan, `pan: 0` too, makes the sound pannable (setPan on its plays)
						expect(TColon);
						final r = parseUnitRange('$where: pan', [""], "");
						if (r.min < -1 || r.max > 1) error('$where: pan is -1 (left) to 1 (right), got ' + r.min + (r.min == r.max ? "" : '..' + r.max));
						sound.pan = {min: r.min, max: r.max};
						match(TComma);
					case "priority":
						expect(TColon);
						final p = expectIdentifierOrString().toLowerCase();
						sound.priority = switch p {
							case "low": 0;
							case "normal": 1;
							case "high": 2;
							default: error('$where: priority: low, normal or high, got "$p"');
						};
						match(TComma);
					case "fade":
						expect(TColon);
						var any = false;
						while (true) {
							switch (peek()) {
								case TIdentifier(d) if (isKeyword(d, "in") || isKeyword(d, "out")):
									advance();
									final r = parseSecondsRange('$where: fade $d');
									if (r.min != r.max) error('$where: fade $d is one time');
									if (isKeyword(d, "in")) sound.fadeIn = r.min else sound.fadeOut = r.min;
									any = true;
								default:
									break;
							}
						}
						if (!any) error('$where: fade: in <time> and/or out <time>');
						match(TComma);
					default:
						if (!parseLayerKey(key, own, where, false))
							error('$where: unknown key "$key" (file, files, pick, volume, pitch, loop, bus, voices, steal, cooldown, priority, fade, pan, layer)');
						ownKeys = true;
				}
			}
			if (own.files.length > 0) {
				if (sound.layers.length > 0) error('$where: a sound has its own files or layers, not both');
				sound.layers.push(own);
			} else if (ownKeys && sound.layers.length > 0) {
				error('$where: volume, pitch and pick go on the layers when a sound has layers');
			}
			if (sound.layers.length == 0) error('$where: no file (file: "…", files: […] or a layer { })');
			var startsWith = 0;
			for (l in sound.layers)
				if (!l.onStop) startsWith++;
			if (startsWith == 0) error('$where: every layer is on: stop, nothing plays at the start');
			return sound;
		}

		while (!match(TCurlyClosed)) {
			final line = peekToken().line;
			switch (peek()) {
				case TSemiColon:
					advance();
				case TIdentifier(s) if (isKeyword(s, "bus") && isPropertyColon()):
					advance();
					expect(TColon);
					if (def.bus != null) error('$blockName: bus given twice');
					def.bus = expectIdentifierOrString();
					match(TComma);
				case TIdentifier(s) if (isKeyword(s, "param")):
					advance();
					final paramName = expectIdentifierOrString();
					expect(TColon);
					final values = parseStringArray();
					if (values.length == 0) error('$blockName: param $paramName: [] names no values');
					if (def.defs.exists(paramName)) error('$blockName: param $paramName is given twice');
					def.params.push({name: paramName, values: values, line: line});
					def.defs.set(paramName, {name: paramName, type: PPTEnum(values), defaultValue: Index(0, values[0])});
					match(TComma);
				default:
					final first = tpos;
					final soundName = expectIdentifierOrString();
					var conditional:NodeConditionalValues = NoConditional;
					if (match(TAt)) {
						expect(TOpen);
						final conditions = parseConditionalParameters(def.defs);
						for (paramName => cv in conditions) {
							if (!def.defs.exists(paramName))
								error('$blockName.$soundName: @($paramName => …) names no param of the block (param $paramName: [a, b] above it)');
							switch cv {
								case CoEnums(_) | CoIndex(_, _) | CoStringValue(_) | CoAny | CoNot(_) | CoAnyOf(_):
								default:
									error('$blockName.$soundName: a variant is chosen by a param\'s label, @($paramName => stone) or [stone, dirt]');
							}
						}
						conditional = Conditional(conditions, false);
					}
					for (other in def.sounds)
						if (other.name == soundName && other.conditional.match(NoConditional) && conditional.match(NoConditional))
							error('$blockName.$soundName is given twice (variants take a @(param => label) each)');
					expect(TCurlyOpen);
					final sound = parseSound(soundName, conditional, line);
					// its `///` lines right above it, or one after its `}` on that line
					final doc = itemDoc(first, tpos - 1);
					if (doc != null) sound.doc = doc;
					def.sounds.push(sound);
			}
		}
		if (def.sounds.length == 0) error('$blockName: sounds block has no sounds (name { file: "…" })');
		return def;
	}

	/** `#main mix { bus music  bus sfx { voices: 24 }  vca Music: music  snapshot paused { sfx: pause, music: -6db lowpass 0.3, fade: 200ms } }` */
	function parseMix(blockName:String):MixDef {
		final def:MixDef = {buses: [], vcas: [], snapshots: []};
		function hasBus(name:String):Bool {
			for (b in def.buses)
				if (b.name == name)
					return true;
			return false;
		}
		while (!match(TCurlyClosed)) {
			final line = peekToken().line;
			switch (peek()) {
				case TSemiColon:
					advance();
				case TIdentifier(s) if (isKeyword(s, "bus")):
					advance();
					final busName = expectIdentifierOrString();
					if (hasBus(busName)) error('$blockName: bus $busName is given twice');
					var voices = 0;
					if (match(TCurlyOpen)) {
						while (!match(TCurlyClosed)) {
							final key = expectIdentifierOrString();
							switch (key.toLowerCase()) {
								case "voices":
									expect(TColon);
									voices = parseInteger();
									if (voices < 0) error('$blockName: bus $busName: voices is 0 (no limit) or more');
								default:
									error('$blockName: bus $busName: unknown key "$key" (voices)');
							}
							match(TComma);
						}
					}
					def.buses.push({name: busName, voices: voices, line: line});
					match(TComma);
				case TIdentifier(s) if (isKeyword(s, "vca")):
					advance();
					final vcaName = expectIdentifierOrString();
					for (v in def.vcas)
						if (v.name == vcaName) error('$blockName: vca $vcaName is given twice');
					expect(TColon);
					final buses:Array<String> = [];
					while (true) {
						final busName = expectIdentifierOrString();
						if (!hasBus(busName)) error('$blockName: vca $vcaName: no bus $busName (bus $busName above it)');
						if (buses.contains(busName)) error('$blockName: vca $vcaName: bus $busName twice');
						buses.push(busName);
						if (!match(TComma)) break;
						switch (peek()) {
							case TIdentifier(n) if (!isKeyword(n, "bus") && !isKeyword(n, "vca") && !isKeyword(n, "snapshot")):
							case TQuotedString(_):
							default: break;
						}
					}
					def.vcas.push({name: vcaName, buses: buses, line: line});
				case TIdentifier(s) if (isKeyword(s, "snapshot")):
					advance();
					final snapName = expectIdentifierOrString();
					for (sn in def.snapshots)
						if (sn.name == snapName) error('$blockName: snapshot $snapName is given twice');
					expect(TCurlyOpen);
					final snap:MixSnapshotDef = {name: snapName, buses: [], fade: 0, line: line};
					final where = '$blockName: snapshot $snapName';
					while (!match(TCurlyClosed)) {
						final key = expectIdentifierOrString();
						expect(TColon);
						if (isKeyword(key, "fade")) {
							final r = parseSecondsRange('$where: fade');
							if (r.min != r.max) error('$where: fade is one time');
							snap.fade = r.min;
							match(TComma);
							continue;
						}
						if (!hasBus(key)) error('$where: no bus $key (bus $key above it)');
						for (b in snap.buses)
							if (b.bus == key) error('$where: bus $key twice');
						final changes:Array<MixChange> = [];
						// pause | <n>db | lowpass <0..1> | pitch clock, until a comma, the next key or the end
						while (true) {
							switch (peek()) {
								case TMinus | TInteger(_) | TFloat(_):
									final n = parseUnitNumber();
									if (n.unit != "db" && n.unit != "") error('$where: $key: a level is in db, got "' + n.unit + '"');
									changes.push(ChangeVolume(n.value));
								case TIdentifier(w) if (isKeyword(w, "pause")):
									advance();
									changes.push(ChangePause);
								case TIdentifier(w) if (isKeyword(w, "lowpass")):
									advance();
									final g = parseFloat_();
									if (g < 0 || g > 1) error('$where: $key: lowpass keeps a share of the highs, 0 to 1');
									changes.push(ChangeLowPass(g));
								case TIdentifier(w) if (isKeyword(w, "pitch")):
									advance();
									expectKeyword("clock");
									changes.push(ChangePitchClock);
								case TComma:
									advance();
									break;
								case TCurlyClosed:
									break;
								case TIdentifier(_) | TQuotedString(_) if (isPropertyColon()):
									break;
								default:
									error('$where: $key: expected pause, a level in db, lowpass <share> or pitch clock, got ' + peek());
							}
						}
						if (changes.length == 0) error('$where: $key: says nothing (pause, -6db, lowpass 0.3, pitch clock)');
						snap.buses.push({bus: key, changes: changes});
					}
					if (snap.buses.length == 0) error('$where: changes no bus');
					def.snapshots.push(snap);
				default:
					error('$blockName: expected bus, vca or snapshot, got ' + peek());
			}
		}
		if (def.buses.length == 0) error('$blockName: mix block has no buses (bus sfx)');
		return def;
	}

	/** `#music music { bus: music  track title { file: "music/title.mp3", loop: yes } }` */
	function parseMusic(blockName:String):MusicDef {
		final def:MusicDef = {bus: null, tracks: []};
		while (!match(TCurlyClosed)) {
			final line = peekToken().line;
			switch (peek()) {
				case TSemiColon:
					advance();
				case TIdentifier(s) if (isKeyword(s, "bus") && isPropertyColon()):
					advance();
					expect(TColon);
					if (def.bus != null) error('$blockName: bus given twice');
					def.bus = expectIdentifierOrString();
					match(TComma);
				case TIdentifier(s) if (isKeyword(s, "track")):
					final first = tpos;
					advance();
					final trackName = expectIdentifierOrString();
					for (t in def.tracks)
						if (t.name == trackName) error('$blockName.$trackName is given twice');
					expect(TCurlyOpen);
					var file:Null<String> = null;
					var loop = true;
					var loopFrom:Null<Float> = null;
					while (!match(TCurlyClosed)) {
						final key = expectIdentifierOrString();
						expect(TColon);
						switch (key.toLowerCase()) {
							case "file":
								if (file != null) error('$blockName.$trackName: file given twice');
								file = expectIdentifierOrString();
							case "loop":
								loop = parseBool();
							case "loopfrom":
								// where every repeat starts, past an intro the first play has: `18.04s`, `500ms`
								if (loopFrom != null) error('$blockName.$trackName: loopFrom given twice');
								final at = parseSecondsRange('$blockName.$trackName: loopFrom');
								if (at.min != at.max) error('$blockName.$trackName: loopFrom is one time, not a range');
								loopFrom = at.min;
							default:
								error('$blockName.$trackName: unknown key "$key" (file, loop, loopFrom)');
						}
						match(TComma);
					}
					final trackFile:String = file != null ? file : error('$blockName.$trackName: no file');
					if (loopFrom != null && !loop) error('$blockName.$trackName: loopFrom is where a repeat starts, and the track does not repeat (loop: no)');
					final doc = itemDoc(first, tpos - 1);
					final track:MusicTrackDef = {name: trackName, file: trackFile, loop: loop, line: line};
					if (loopFrom != null) track.loopFrom = loopFrom;
					if (doc != null) track.doc = doc;
					def.tracks.push(track);
				default:
					error('$blockName: expected bus: or track name { }, got ' + peek());
			}
		}
		if (def.tracks.length == 0) error('$blockName: music block has no tracks (track title { file: "…" })');
		return def;
	}

	// ---- Tilesets and tile maps ----

	/** `#name tileset { … }`, after its `{`. **/
	function parseTileset():TilesetDef {
		var tileSize:Null<Int> = null;
		var atlas:Null<String> = null;
		var edge:Null<String> = null;
		final edges:Map<String, String> = [];
		final terrains:Array<TilesetTerrainDef> = [];
		final transitions:Array<TilesetTransitionDef> = [];
		// where each transition's ignored terrains are written, for errors found once every terrain is known
		final transitionIgnoreAt:Array<Array<Token>> = [];
		final rises:Array<TilesetRiseDef> = [];
		final platforms:Array<TilesetPlatformDef> = [];
		final cells:Array<TilesetCellDef> = [];
		final ramps:Array<TilesetRampDef> = [];
		final cuts:Array<TilesetCutDef> = [];
		final bridges:Array<TilesetBridgeDef> = [];
		// `rise <n> | rise any`, then the terrain it is for when it is for one, then its `{ … }`
		function parseRise(platform:Null<String>):Void {
			var rise = 0;
			switch (peek()) {
				case TIdentifier(a) if (isKeyword(a, "any")):
					advance();
				default:
					rise = parseInteger();
					if (rise <= 0) error("a rise is 1 level or more (or any)");
			}
			var riseTerrain:Null<String> = null;
			if (!match(TCurlyOpen)) {
				if (platform != null) error('platform $platform: a platform\'s rise is its own, whatever terrain is under it');
				riseTerrain = expectIdentifierOrString();
				expect(TCurlyOpen);
			}
			final riseName = (platform != null ? 'platform $platform: ' : "") + (rise == 0 ? "any" : Std.string(rise)) + (riseTerrain != null ? ' $riseTerrain' : "");
			final parsed = parseTilesetRise(rise, riseTerrain, riseName);
			parsed.platform = platform;
			for (r in rises)
				if (r.rise == rise && r.toward == parsed.toward && r.terrain == riseTerrain && r.platform == platform)
					error('rise $riseName toward ' + parsed.toward + ' is defined twice');
			rises.push(parsed);
		}
		var grid:Null<TilesetGridDef> = null;
		var tileOffsetX:Null<Int> = null;
		var tileOffsetY:Null<Int> = null;
		var lift:Null<Int> = null;
		var levelBlockW:Null<Int> = null;
		var levelBlockH:Null<Int> = null;
		while (!match(TCurlyClosed)) {
			switch (peek()) {
				case TIdentifier(s) if (isKeyword(s, "levelblock")):
					// levelBlock: w, h - levels change a block of w x h cells at a time, blocks on multiples of it
					advance();
					expect(TColon);
					if (levelBlockW != null) error("levelBlock already set");
					final w = parseInteger();
					expect(TComma);
					final h = parseInteger();
					if (w < 1 || h < 1) error('levelBlock: a block is 1 cell or more each way, got $w, $h');
					if (w == 1 && h == 1) error("levelBlock: 1, 1 is every cell on its own, which levels are already; leave levelBlock: out");
					levelBlockW = w;
					levelBlockH = h;
				case TIdentifier(s) if (isKeyword(s, "tilesize")):
					advance();
					expect(TColon);
					if (tileSize != null) error("tileSize already set");
					if (grid != null) error("tileSize: and grid: both say the size of a cell: give grid: alone");
					final size = parseInteger();
					if (size <= 0) error("tileSize must be greater than 0");
					tileSize = size;
				case TIdentifier(s) if (isKeyword(s, "grid")):
					advance();
					expect(TColon);
					if (grid != null) error("grid already set");
					if (tileSize != null) error("tileSize: and grid: both say the size of a cell: give grid: alone");
					grid = parseTilesetGrid();
				case TIdentifier(s) if (isKeyword(s, "tileoffset")):
					advance();
					expect(TColon);
					if (tileOffsetX != null) error("tileOffset already set");
					tileOffsetX = parseInteger();
					expect(TComma);
					tileOffsetY = parseInteger();
				case TIdentifier(s) if (isKeyword(s, "lift")):
					advance();
					expect(TColon);
					if (lift != null) error("lift already set");
					final pixels = parseInteger();
					if (pixels < 0) error("lift is 0 pixels a level or more");
					lift = pixels;
				case TIdentifier(s) if (isKeyword(s, "atlas")):
					advance();
					expect(TColon);
					atlas = expectIdentifierOrString();
				case TIdentifier(s) if (isKeyword(s, "edge")):
					advance();
					if (match(TColon)) {
						if (edge != null) error("edge already set");
						edge = expectIdentifierOrString();
					} else {
						// edge <terrain>: <autotile> - the outline where that terrain is on top
						final edgeTerrain = expectIdentifierOrString();
						expect(TColon);
						if (edges.exists(edgeTerrain)) error('edge $edgeTerrain already set');
						edges.set(edgeTerrain, expectIdentifierOrString());
					}
				case TIdentifier(s) if (isKeyword(s, "terrain")):
					advance();
					final terrainName = expectIdentifierOrString();
					if (terrainName == "none") error('"none" means no terrain in a legend; name the terrain otherwise');
					if (terrainName.indexOf("+") >= 0) error('terrain $terrainName: a "+" joins a cell\'s terrain and its overlays in a legend; name the terrain otherwise');
					for (t in terrains)
						if (t.name == terrainName) error('terrain $terrainName is defined twice');
					expect(TCurlyOpen);
					terrains.push(parseTilesetTerrain(terrainName));
				case TIdentifier(s) if (isKeyword(s, "transition")):
					advance();
					final from = expectIdentifierOrString();
					expect(TComma);
					final to = expectIdentifierOrString();
					for (t in transitions)
						if (t.from == from && t.to == to) error('transition $from, $to is defined twice');
					expect(TCurlyOpen);
					final autotiles:Array<String> = [];
					final ignore:Array<String> = [];
					final ignoreAt:Array<Token> = [];
					var ignoreSet = false;
					while (!match(TCurlyClosed)) {
						switch (peek()) {
							case TIdentifier(s2) if (isKeyword(s2, "autotile")):
								advance();
								expect(TColon);
								parseNameList(autotiles);
							case TIdentifier(s2) if (isKeyword(s2, "ignore")):
								// ignore: c, d - terrains below `to` that count as `to` where it meets `from`
								advance();
								expect(TColon);
								if (ignoreSet) error('transition $from, $to: ignore: is given twice; name every terrain in one (ignore: a, b)');
								ignoreSet = true;
								do {
									final at = peekToken();
									final name = expectIdentifierOrString();
									// `none`: the map's edge and its cells of no terrain count as `to` too
									if (name == "none" && from == "none")
										errorAtLine(at.line, at.col, 'transition $from, $to: ignore: none - none is the terrain the edge is drawn toward; leave it out of ignore:');
									if (name == to)
										errorAtLine(at.line, at.col, 'transition $from, $to: ignore: $to is the transition\'s own terrain; leave it out (ignore: names terrains below $to that count as $to)');
									if (name == from)
										errorAtLine(at.line, at.col, 'transition $from, $to: ignore: $from is the terrain the edge is drawn toward; leave it out of ignore:');
									if (ignore.contains(name))
										errorAtLine(at.line, at.col, 'transition $from, $to: ignore: names $name twice; name it once');
									ignore.push(name);
									ignoreAt.push(at);
								} while (match(TComma));
							default:
								error('unexpected transition property: ' + peek() + ' (a transition has autotile: only, or autotile: and ignore:)');
						}
					}
					if (autotiles.length == 0) error('transition $from, $to needs autotile:');
					transitionIgnoreAt.push(ignoreAt);
					transitions.push({from: from, to: to, autotiles: autotiles, ignore: ignore});
				case TIdentifier(s) if (isKeyword(s, "rise")):
					advance();
					parseRise(null);
				case TIdentifier(s) if (isKeyword(s, "platform")):
					advance();
					final platformName = expectIdentifierOrString();
					for (p in platforms)
						if (p.name == platformName) error('platform $platformName is defined twice');
					expect(TCurlyOpen);
					var platformEdge:Null<String> = null;
					while (!match(TCurlyClosed)) {
						switch (peek()) {
							case TIdentifier(s2) if (isKeyword(s2, "edge")):
								advance();
								expect(TColon);
								if (platformEdge != null) error('platform $platformName: edge already set');
								platformEdge = expectIdentifierOrString();
							case TIdentifier(s2) if (isKeyword(s2, "rise")):
								advance();
								parseRise(platformName);
							default:
								error('unexpected platform property: ' + peek() + ' (edge: and rise <n> { })');
						}
					}
					platforms.push({name: platformName, edge: platformEdge});
				case TIdentifier(s) if (isKeyword(s, "cell")):
					advance();
					final cellName = expectIdentifierOrString();
					for (c in cells)
						if (c.name == cellName) error('cell $cellName is defined twice');
					expect(TCurlyOpen);
					cells.push(parseTilesetCell(cellName));
				case TIdentifier(s) if (isKeyword(s, "ramp")):
					advance();
					final rampName = expectIdentifierOrString();
					for (r in ramps)
						if (r.name == rampName) error('ramp $rampName is defined twice');
					expect(TCurlyOpen);
					ramps.push(parseTilesetRamp(rampName));
				case TIdentifier(s) if (isKeyword(s, "cut")):
					advance();
					final cutName = expectIdentifierOrString();
					for (x in cuts)
						if (x.name == cutName) error('cut $cutName is defined twice');
					expect(TCurlyOpen);
					cuts.push(parseTilesetCut(cutName));
				case TIdentifier(s) if (isKeyword(s, "bridge")):
					advance();
					final bridgeName = expectIdentifierOrString();
					for (x in bridges)
						if (x.name == bridgeName) error('bridge $bridgeName is defined twice');
					expect(TCurlyOpen);
					bridges.push(parseTilesetBridge(bridgeName));
				default:
					error('unexpected tileset property: ' + peek());
			}
		}
		if (tileSize == null && grid == null) error("tileset requires tileSize (or grid:)");
		if (atlas == null) error("tileset requires atlas");
		final gridKind = grid != null ? grid.kind : "orthogonal";
		if (lift != null && gridKind == "orthogonal")
			error("lift: is for the isometric and hex grids: on the orthogonal grid nothing is lifted");
		// A terrain drawn among the actors: on the square grid only, and after every terrain drawn on
		// the ground, which is under all the actors and so under it
		var firstSorted:Null<TilesetTerrainDef> = null;
		for (t in terrains) {
			if (t.sorted == true) {
				if (gridKind != "orthogonal")
					error('terrain ' + t.name + ': draw: sorted is for the square grid; off the square grid the ground is drawn back to front already, and a raised cell stands among the actors (levels and lift:)');
				if (firstSorted == null)
					firstSorted = t;
			} else if (firstSorted != null)
				error('terrain ' + t.name + ' is drawn on the ground, under the actors, so under terrain ' + firstSorted.name
					+ ', which is sorted among them: write it before ' + firstSorted.name + ' (a tileset\'s terrains are drawn bottom first)');
		}
		// The overlays (over: true): after every ground terrain, which they are drawn over; each joins
		// other overlays only; none of them a ground's edge, rise or transition
		var firstOverlay:Null<TilesetTerrainDef> = null;
		var overlayCount = 0;
		final overlayNames:Array<String> = [];
		for (t in terrains) {
			if (t.over == true) {
				if (firstOverlay == null) firstOverlay = t;
				overlayCount++;
				overlayNames.push(t.name);
			} else if (firstOverlay != null)
				error('terrain ' + t.name + ' is a ground terrain after overlay ' + firstOverlay.name + ': write the overlays (over: true) after every ground terrain, which they are drawn over');
		}
		if (overlayCount > TilemapLegendTools.MAX_OVERLAYS)
			error('a tileset has at most ' + TilemapLegendTools.MAX_OVERLAYS + ' overlays (over: true), this one $overlayCount');
		for (t in terrains) {
			final joins = t.joins;
			if (joins != null)
				for (j in joins) {
					if (j == t.name) error('terrain ' + t.name + ': joins: ' + j + ' is the terrain itself; joins: names other overlays');
					if (!overlayNames.contains(j))
						error('terrain ' + t.name + ': joins: ' + j + ' is no overlay of this tileset (' + (overlayNames.length > 1 ? overlayNames.filter(n -> n != t.name).join(", ") : "it has no other") + ')');
				}
		}
		for (t in terrains) {
			final mouth = t.mouth;
			if (mouth == null || mouth.length == 0)
				continue;
			if (gridKind != "hex")
				error('terrain ' + t.name + ': mouth: is for a hex grid (grid: hex, …), where a hex64 river ends in one side toward the water');
			for (m in mouth) {
				if (m == t.name) error('terrain ' + t.name + ': mouth: ' + m + ' is the terrain itself; mouth: names the water it runs into');
				final i = Lambda.findIndex(terrains, x -> x.name == m);
				if (i < 0) error('terrain ' + t.name + ': mouth: tileset has no terrain ' + m);
				if (terrains[i].over == true) error('terrain ' + t.name + ': mouth: ' + m + ' is an overlay (over: true); a mouth opens toward a cell\'s ground');
			}
		}
		for (edgeTerrain in edges.keys())
			if (overlayNames.contains(edgeTerrain))
				error('edge $edgeTerrain: $edgeTerrain is an overlay (over: true); a level\'s outline is its ground terrain\'s');
		for (r in rises) {
			final riseTerrain = r.terrain;
			if (riseTerrain != null && overlayNames.contains(riseTerrain))
				error('rise ' + (r.rise == 0 ? "any" : Std.string(r.rise)) + ' $riseTerrain: $riseTerrain is an overlay (over: true); a rise is for a ground terrain');
		}
		for (t in transitions)
			for (name in [t.from, t.to].concat(t.ignore))
				if (overlayNames.contains(name))
					error('transition ' + t.from + ', ' + t.to + ': $name is an overlay (over: true), drawn over its own cells alone; a transition is between ground terrains');
		// which way a rise's side may face depends on the grid, said anywhere in the block
		final towards = switch gridKind {
			case "isometric": ["down", "se", "sw"];
			case "hex": grid != null && grid.pointy == true ? ["down", "lower", "se", "sw"] : ["down", "lower", "se", "s", "sw"];
			default: ["down", "up", "left", "right"];
		};
		for (r in rises) {
			if (!towards.contains(r.toward))
				error('rise ' + (r.rise == 0 ? "any" : Std.string(r.rise)) + ': toward: on the $gridKind grid is ' + towards.slice(0, -1).join(", ") + ' or ' + towards[towards.length - 1] + ', got ' + r.toward);
			if (r.toward == "lower")
				r.toward = "down";
			if (gridKind != "orthogonal" && (r.outerLeft != null || r.outerRight != null || r.innerLeft != null || r.innerRight != null
				|| r.singleInnerLeft != null || r.singleInnerRight != null || r.singleInner != null))
				error('rise ' + (r.rise == 0 ? "any" : Std.string(r.rise)) + ': outerLeft:, outerRight:, innerLeft:, innerRight:, singleInnerLeft:, singleInnerRight: and singleInner: are for the square grid; off it a raised cell is lifted and shows its own faces');
			if (gridKind != "orthogonal" && (r.lefts != null || r.rights != null))
				error('rise ' + (r.rise == 0 ? "any" : Std.string(r.rise)) + ': left: and right: of several pieces are for the square grid; off it a raised cell is lifted, a piece a level');
			if (r.foot == true && gridKind == "orthogonal")
				error('rise ' + (r.rise == 0 ? "any" : Std.string(r.rise)) + ': foot: is for the isometric and hex grids, where a side is a piece a level; on the square grid a rise of that many levels draws its own foot in its span: frames');
			if (r.span == 0) {
				if (gridKind == "orthogonal")
					error('rise ' + (r.rise == 0 ? "any" : Std.string(r.rise)) + ' needs side: and span:');
				r.span = 1;
			}
		}
		for (i in 0...rises.length)
			for (j in 0...i)
				if (rises[i].rise == rises[j].rise && rises[i].toward == rises[j].toward && rises[i].terrain == rises[j].terrain
					&& rises[i].platform == rises[j].platform)
					error('rise ' + (rises[i].rise == 0 ? "any" : Std.string(rises[i].rise)) + ' toward ' + rises[i].toward + ' is defined twice');
		// A tileset of things to place only (trees, houses, furniture) has no terrain: its maps are
		// all `none`, with its cells in layers, drawn over another tileset's ground.
		// (off the square grid a raised cell is lifted and shows its sides: no outline is needed)
		if (Lambda.exists(rises, r -> r.platform == null) && edge == null && !edges.keys().hasNext() && (grid == null || grid.kind == "orthogonal"))
			error("a tileset with rises needs edge: the autotile that outlines a higher level");
		for (edgeTerrain in edges.keys())
			if (Lambda.findIndex(terrains, x -> x.name == edgeTerrain) < 0) error('edge $edgeTerrain: tileset has no terrain $edgeTerrain');
		if (levelBlockW != null && gridKind != "orthogonal")
			error("levelBlock: is for the square grid, whose blocks of cells line up");
		// rim: names a ground terrain of this tileset with no rim: of its own
		for (t in terrains) {
			final rim = t.rim;
			if (rim == null)
				continue;
			if (t.over == true)
				error('terrain ' + t.name + ': rim: is for a ground terrain; an overlay is drawn over its own cells, its ground\'s rim under it');
			if (rim == t.name)
				error('terrain ' + t.name + ': rim: ' + rim + ' is the terrain itself; rim: names the terrain drawn in its place on a level\'s rim');
			final i = Lambda.findIndex(terrains, x -> x.name == rim);
			if (i < 0)
				error('terrain ' + t.name + ': rim: tileset has no terrain ' + rim);
			if (terrains[i].over == true)
				error('terrain ' + t.name + ': rim: ' + rim + ' is an overlay (over: true); a cell on a rim takes a ground terrain');
			if (terrains[i].rim != null)
				error('terrain ' + t.name + ': rim: ' + rim + ' has a rim: of its own (' + terrains[i].rim + '); name the terrain a rim is drawn with');
		}
		for (c in cells) {
			final counted = c.countsAs;
			if (counted == null)
				continue;
			if (Lambda.findIndex(terrains, x -> x.name == counted) < 0)
				error('cell ' + c.name + ': countsAs: tileset has no terrain $counted');
			// overlays come after every ground: a cell counted as one would be every ground at once
			if (overlayNames.contains(counted))
				error('cell ' + c.name + ': countsAs: $counted is an overlay (over: true); a cell counts as a ground terrain for the autotiles around it');
		}
		for (r in rises) {
			final riseTerrain = r.terrain;
			if (riseTerrain != null && Lambda.findIndex(terrains, x -> x.name == riseTerrain) < 0)
				error('rise ' + (r.rise == 0 ? "any" : Std.string(r.rise)) + ' $riseTerrain: tileset has no terrain $riseTerrain');
		}
		if (ramps.length > 0 && gridKind != "orthogonal")
			error('ramp ' + ramps[0].name + ': ramps are for the square grid; off it a raised cell is lifted and shows its own faces');
		if (cuts.length > 0 && gridKind != "orthogonal")
			error('cut ' + cuts[0].name + ': cuts are for the square grid; off it a raised cell is lifted and shows its own faces');
		if (bridges.length > 0 && gridKind != "orthogonal")
			error('bridge ' + bridges[0].name + ': bridges are for the square grid; off it a raised cell is lifted, and a bridge would have to be too');
		if (gridKind != "orthogonal") {
			// half, slope, oneway and poly are in the square cell's terms
			final squareOnly = (what:String) -> error(what + ': collide: on the $gridKind grid is full or none; half, slope, oneway and poly are in the square cell\'s terms');
			for (t in terrains)
				if (collideNeedsSquare(t.collide)) squareOnly('terrain ' + t.name);
			for (r in rises) {
				if (collideNeedsSquare(r.collide)) squareOnly('rise ' + (r.rise == 0 ? "any" : Std.string(r.rise)));
				if (r.collidePieces != null)
					error('rise ' + (r.rise == 0 ? "any" : Std.string(r.rise)) + ': collide { } by piece is for the square grid; off it a raised cell shows one side a face, collide: names its shape');
			}
			for (c in cells)
				if (collideNeedsSquare(c.collide)) squareOnly('cell ' + c.name);
		} else {
			// a one-way's surface is set in from its side: short of the far side of its box
			final cellW:Int = grid != null ? grid.width : cast tileSize;
			final cellH:Int = grid != null ? grid.height : cast tileSize;
			for (t in terrains)
				oneWayInsetFits('terrain ' + t.name, t.collide, cellW, cellH, "cell");
			for (r in rises) {
				final riseName = 'rise ' + (r.rise == 0 ? "any" : Std.string(r.rise));
				oneWayInsetFits(riseName, r.collide, cellW, cellH, "cell");
				final pieces = r.collidePieces;
				if (pieces != null)
					for (piece => shape in pieces)
						oneWayInsetFits('$riseName $piece', shape, cellW, cellH, "cell");
			}
			for (r in ramps)
				oneWayInsetFits('ramp ' + r.name, r.collide, cellW, cellH, "cell");
			for (b in bridges)
				oneWayInsetFits('bridge ' + b.name, b.collide, cellW, cellH, "cell");
			for (c in cells) {
				final cw:Int = c.width ?? 1;
				final ch:Int = c.height ?? 1;
				oneWayInsetFits('cell ' + c.name, c.collide, cellW * cw, cellH * ch, cw > 1 || ch > 1 ? "footprint" : "cell");
			}
		}
		for (p in platforms)
			if (p.edge == null && !Lambda.exists(rises, r -> r.platform == p.name))
				error('platform ' + p.name + ' needs edge: (the autotile its top is drawn with) or a rise');
		// by rise, the smallest first, `any` last
		rises.sort((a, b) -> (a.rise == 0 ? 0x7FFFFFFF : a.rise) - (b.rise == 0 ? 0x7FFFFFFF : b.rise));
		for (ti in 0...transitions.length) {
			final t = transitions[ti];
			final toIndex = Lambda.findIndex(terrains, x -> x.name == t.to);
			if (toIndex < 0) error('transition ' + t.from + ', ' + t.to + ': tileset has no terrain ' + t.to);
			final to = terrains[toIndex];
			// a `cells:` terrain takes one still autotile, drawn over its frames where it meets `from`
			if (to.autotiles.length == 0 && t.autotiles.length != 1)
				error('transition ' + t.from + ', ' + t.to + ': terrain ' + t.to + ' is drawn from cells:, still, so its transition is one autotile, drawn over its cells where they meet ' + t.from);
			if (to.autotiles.length > 0 && t.autotiles.length != to.autotiles.length)
				error('transition ' + t.from + ', ' + t.to + ': ' + t.autotiles.length + ' autotile(s) for terrain ' + t.to + ', which has ' + to.autotiles.length + ' (one a frame)');
			if (t.from != "none") {
				final fromIndex = Lambda.findIndex(terrains, x -> x.name == t.from);
				if (fromIndex < 0) error('transition ' + t.from + ', ' + t.to + ': tileset has no terrain ' + t.from + ' (or none)');
				if (fromIndex >= toIndex)
					error('transition ' + t.from + ', ' + t.to + ': ' + t.from + ' is drawn over ' + t.to + '; a transition is from the terrain below to the one above it');
			}
			for (k in 0...t.ignore.length) {
				final name = t.ignore[k];
				if (name == "none")
					continue;
				final at = transitionIgnoreAt[ti][k];
				final ignoredIndex = Lambda.findIndex(terrains, x -> x.name == name);
				if (ignoredIndex < 0)
					errorAtLine(at.line, at.col,
						'transition ' + t.from + ', ' + t.to + ': ignore: tileset has no terrain $name (it has ' + ([for (x in terrains) x.name].join(", ")) + ')');
				if (ignoredIndex > toIndex)
					errorAtLine(at.line, at.col,
						'transition ' + t.from + ', ' + t.to + ': ignore: $name is drawn over ' + t.to + ', so it counts as ' + t.to + ' already; leave it out of ignore:');
			}
		}
		return {
			tileSize: grid != null ? grid.width : cast tileSize,
			grid: grid,
			tileOffsetX: tileOffsetX,
			tileOffsetY: tileOffsetY,
			lift: lift,
			atlas: cast atlas,
			edge: edge,
			edges: edges,
			terrains: terrains,
			transitions: transitions,
			rises: rises,
			platforms: platforms,
			cells: cells,
			ramps: ramps,
			cuts: cuts,
			bridges: bridges,
			levelBlockW: levelBlockW,
			levelBlockH: levelBlockH
		};
	}

	/** After `collide:`: none, full, half <side>, slope <corner>, oneway <side> or poly(x, y, …), in the cell's own square. **/
	function parseTileCollide(owner:String):TileCollide {
		final word = expectIdentifierOrString().toLowerCase();
		return switch word {
			case "none": CollideNone;
			case "full": CollideFull;
			case "half": CollideHalf(parseCollideSide(owner, "half"));
			case "oneway":
				final side = parseCollideSide(owner, "oneway");
				CollideOneWay(side, parseOneWayInset(owner, side));
			case "slope":
				final name = expectIdentifierOrString().toLowerCase();
				final corner = COLLIDE_CORNERS.indexOf(name);
				if (corner < 0)
					error('$owner: collide: slope is followed by the corner that is solid (nw, ne, se or sw), got $name');
				CollideSlope(corner);
			case "poly":
				expect(TOpen);
				final points:Array<Float> = [];
				while (!match(TClosed)) {
					if (points.length > 0)
						expect(TComma);
					points.push(parseFloat_());
				}
				if (points.length % 2 != 0)
					error('$owner: collide: poly( ) is x, y of each point in turn, pixels from the cell\'s top left; got ' + points.length + ' numbers');
				if (points.length < 6)
					error('$owner: collide: poly( ) is 3 points or more (x, y in turn), got ' + Std.int(points.length / 2));
				CollidePoly(points);
			default:
				error('$owner: collide: is none, full, half <side>, slope <corner>, oneway <side> or poly(x, y, …), got $word');
		};
	}

	static final COLLIDE_SIDES = ["top", "right", "bottom", "left"];
	static final COLLIDE_CORNERS = ["nw", "ne", "se", "sw"];

	function parseCollideSide(owner:String, shape:String):Int {
		final name = expectIdentifierOrString().toLowerCase();
		final side = COLLIDE_SIDES.indexOf(name);
		if (side < 0)
			error('$owner: collide: $shape is followed by ' + (shape == "half" ? 'the side of the cell that is solid' : 'the side it is solid to what comes in through')
				+ ' (top, right, bottom or left), got $name');
		return side;
	}

	/**
		The inset a `oneway <side>` may be followed by: whole pixels its surface is set in from that
		side, 0 with none. In an autotile's `collide { }` the next entry's index is a number too: a
		number followed by `:` or `..` is that index, any other the inset (`6: oneway top 4, 7: full`).
	**/
	function parseOneWayInset(owner:String, side:Int):Int {
		switch (peek()) {
			case TInteger(_):
				final after = tokens[tpos + 1 < tokens.length ? tpos + 1 : tpos].type;
				switch (after) {
					case TColon | TDoubleDot: return 0;
					default:
				}
				return parseInteger();
			case TMinus:
				final inset = parseInteger();
				return error('$owner: collide: oneway ' + COLLIDE_SIDES[side] + ' is followed by how many pixels its surface is set in from that side, 0 or more; got $inset');
			case TFloat(n):
				return error('$owner: collide: oneway ' + COLLIDE_SIDES[side] + ' is followed by how many whole pixels its surface is set in from that side; got $n');
			default:
				return 0;
		}
	}

	/** A one-way's inset is less than its box across that side (`w` x `h` pixels; `box` names it: cell, footprint or piece), or nothing of it is left. **/
	function oneWayInsetFits(owner:String, c:Null<TileCollide>, w:Int, h:Int, box:String):Void {
		switch (c) {
			case null:
			case CollideOneWay(side, inset):
				final upright = side == 0 || side == 2;
				final across = upright ? h : w;
				if (inset >= across)
					error('$owner: collide: oneway ' + COLLIDE_SIDES[side] + ' $inset sets its surface $inset px in from the ' + COLLIDE_SIDES[side] + ', and its $box is $across px '
						+ (upright ? "high" : "wide") + ': an inset is less than that');
			default:
		}
	}

	/** Whether a shape is drawn in the square's own terms (any but full and none), for the square grid alone. **/
	static function collideNeedsSquare(c:Null<TileCollide>):Bool {
		return switch c {
			case null | CollideNone | CollideFull: false;
			default: true;
		};
	}

	/**
		`collide { 0: full, 1..4: half top, 5, 7: slope ne }` in an autotile: indices (one, several
		comma-separated, or a range `a..b`) and the shape of the cell its piece is drawn on.
	**/
	function parseAutotileCollide():Map<Int, TileCollide> {
		expect(TCurlyOpen);
		final shapes = new Map<Int, TileCollide>();
		while (!match(TCurlyClosed)) {
			eatComma();
			if (match(TCurlyClosed))
				break;
			final keys:Array<Int> = [];
			do {
				final from = parseInteger();
				if (match(TDoubleDot)) {
					final to = parseInteger();
					if (to < from) error('autotile collide: $from..$to runs backwards; write the lower index first');
					for (k in from...to + 1)
						keys.push(k);
				} else
					keys.push(from);
			} while (match(TComma));
			expect(TColon);
			final shape = parseTileCollide("autotile collide " + keys[0]);
			for (k in keys) {
				if (shapes.exists(k)) error('autotile collide: index $k is given twice');
				shapes.set(k, shape);
			}
		}
		return shapes;
	}

	/**
		`bridge name { ew: "deck" left: "deckL" right: "deckR" under: "legs" underLeft: "legsL" underRight: "legsR" span: 1
		ns: "deckV" top: "deckT" bottom: "deckB" metadata { … } }`: laid over lower cells where a map's levels put it.
	**/
	function parseTilesetBridge(name:String):TilesetBridgeDef {
		final pieces:Map<String, String> = [];
		final keys = ["ew", "left", "right", "under", "underleft", "underright", "ns", "top", "bottom"];
		final written = ["ew", "left", "right", "under", "underLeft", "underRight", "ns", "top", "bottom"];
		var span:Null<Int> = null;
		var collide:Null<TileCollide> = null;
		var metadata:Map<String, ParsedSettingValue> = new Map();
		while (!match(TCurlyClosed)) {
			switch (peek()) {
				case TIdentifier(s) if (isKeyword(s, "collide")):
					advance();
					expect(TColon);
					if (collide != null) error('bridge $name' + ': collide: is given twice');
					collide = parseTileCollide('bridge $name');
				case TIdentifier(s) if (isKeyword(s, "span")):
					advance();
					expect(TColon);
					if (span != null) error('bridge $name: span: is given twice');
					final n = parseInteger();
					if (n < 1) error('bridge $name: span: is 1 cell or more, got $n');
					span = n;
				case TIdentifier(s) if (isKeyword(s, "metadata")):
					advance();
					metadata = parseTileMetadata();
				case TIdentifier(s) if (keys.contains(s.toLowerCase())):
					final key = s.toLowerCase();
					final label = written[keys.indexOf(key)];
					advance();
					expect(TColon);
					if (pieces.exists(key)) error('bridge $name: $label: is given twice');
					pieces.set(key, expectIdentifierOrString());
				default:
					error('unexpected bridge property: ' + peek() + ' (ew:, left:, right:, under:, underLeft:, underRight:, span:, ns:, top:, bottom:, collide: and metadata { })');
			}
		}
		if (!pieces.exists("ew") && !pieces.exists("ns"))
			error('bridge $name needs ew: (its deck running east-west) or ns: (north-south), or both: the atlas names drawn on its cells, a frame a row across its width');
		for (k in ["left", "right", "under", "underleft", "underright"])
			if (pieces.exists(k) && !pieces.exists("ew"))
				error('bridge $name: ' + written[keys.indexOf(k)] + ': is a piece of a bridge running east-west; give ew: too');
		for (k in ["top", "bottom"])
			if (pieces.exists(k) && !pieces.exists("ns"))
				error('bridge $name: $k: is a piece of a bridge running north-south; give ns: too');
		for (k in ["underleft", "underright"])
			if (pieces.exists(k) && !pieces.exists("under"))
				error('bridge $name: ' + written[keys.indexOf(k)] + ': is an end of under:, which the bridge has not (give under: too)');
		if (span != null && !pieces.exists("under"))
			error('bridge $name: span: is how many cells under: is drawn over; give under: too');
		return {
			name: name,
			ew: pieces.get("ew"),
			left: pieces.get("left"),
			right: pieces.get("right"),
			under: pieces.get("under"),
			underLeft: pieces.get("underleft"),
			underRight: pieces.get("underright"),
			ns: pieces.get("ns"),
			top: pieces.get("top"),
			bottom: pieces.get("bottom"),
			span: span != null ? span : 1,
			collide: collide,
			metadata: metadata
		};
	}

	/**
		`ramp name { piece: "stairs" left: "stairsL" right: "stairsR" single: "stairs1" top: "stairsTop" metadata { … } }`:
		drawn in a rise's side's place where a map's levels put it; `top:` (with `topLeft:`, `topRight:`, `topSingle:`) on
		the higher cell it hangs from, in place of the level's edge there; the overlays (`outerLeft:` … `topBesideRight:`)
		over what is drawn around it.
	**/
	function parseTilesetRamp(name:String):TilesetRampDef {
		var piece:Null<String> = null;
		var left:Null<String> = null;
		var right:Null<String> = null;
		var single:Null<String> = null;
		var top:Null<String> = null;
		var topLeft:Null<String> = null;
		var topRight:Null<String> = null;
		var topSingle:Null<String> = null;
		// drawn over what is there: the flight's ends beside lower ground, the level's cells beside it
		final overlays:Map<String, String> = [];
		var collide:Null<TileCollide> = null;
		var metadata:Map<String, ParsedSettingValue> = new Map();
		while (!match(TCurlyClosed)) {
			switch (peek()) {
				case TIdentifier(s) if (isKeyword(s, "collide")):
					advance();
					expect(TColon);
					if (collide != null) error('ramp $name' + ': collide: is given twice');
					collide = parseTileCollide('ramp $name');
				case TIdentifier(s) if (isKeyword(s, "piece")):
					advance();
					expect(TColon);
					if (piece != null) error('ramp $name: piece: is given twice');
					piece = expectIdentifierOrString();
				case TIdentifier(s) if (isKeyword(s, "left")):
					advance();
					expect(TColon);
					left = expectIdentifierOrString();
				case TIdentifier(s) if (isKeyword(s, "right")):
					advance();
					expect(TColon);
					right = expectIdentifierOrString();
				case TIdentifier(s) if (isKeyword(s, "single")):
					advance();
					expect(TColon);
					single = expectIdentifierOrString();
				case TIdentifier(s) if (isKeyword(s, "top")):
					advance();
					expect(TColon);
					if (top != null) error('ramp $name: top: is given twice');
					top = expectIdentifierOrString();
				case TIdentifier(s) if (isKeyword(s, "topLeft")):
					advance();
					expect(TColon);
					topLeft = expectIdentifierOrString();
				case TIdentifier(s) if (isKeyword(s, "topRight")):
					advance();
					expect(TColon);
					topRight = expectIdentifierOrString();
				case TIdentifier(s) if (isKeyword(s, "topSingle")):
					advance();
					expect(TColon);
					topSingle = expectIdentifierOrString();
				case TIdentifier(s) if (RAMP_OVERLAYS.contains(s.toLowerCase())):
					advance();
					expect(TColon);
					final key = s.toLowerCase();
					if (overlays.exists(key)) error('ramp $name: $s: is given twice');
					overlays.set(key, expectIdentifierOrString());
				case TIdentifier(s) if (isKeyword(s, "metadata")):
					advance();
					metadata = parseTileMetadata();
				default:
					error('unexpected ramp property: ' + peek()
						+ ' (piece:, left:, right:, single:, top:, topLeft:, topRight:, topSingle:, outerLeft:, outerRight:, topOuterLeft:, '
						+ 'topOuterRight:, besideLeft:, besideRight:, topBesideLeft:, topBesideRight:, collide: and metadata { })');
			}
		}
		if (piece == null)
			error('ramp $name needs piece: (the atlas name drawn in the side\'s place, a frame a cell of its span)');
		if (top == null && (topLeft != null || topRight != null || topSingle != null))
			error('ramp $name: topLeft:, topRight: and topSingle: are the ends of top:, which it needs (the piece on the higher cell over the ramp\'s middle)');
		return {
			name: name,
			piece: cast piece,
			left: left,
			right: right,
			single: single,
			top: top,
			topLeft: topLeft,
			topRight: topRight,
			topSingle: topSingle,
			outerLeft: overlays.get("outerleft"),
			outerRight: overlays.get("outerright"),
			topOuterLeft: overlays.get("topouterleft"),
			topOuterRight: overlays.get("topouterright"),
			besideLeft: overlays.get("besideleft"),
			besideRight: overlays.get("besideright"),
			topBesideLeft: overlays.get("topbesideleft"),
			topBesideRight: overlays.get("topbesideright"),
			collide: collide,
			metadata: metadata
		};
	}

	static final RAMP_OVERLAYS = ["outerleft", "outerright", "topouterleft", "topouterright", "besideleft", "besideright", "topbesideleft",
		"topbesideright"];

	/**
		`cut name { nw: "a" ne: "b" sw: "c", "d" se: "e", "f" faceSW: "g", "h" faceSE: "i", "j" }`: a
		level's corner cut on a slant, each corner's pieces left to right as drawn (one for 45°, two for
		2:1), the faces under a bottom corner and `swJoin:`/`seJoin:` (a bottom corner in a staircase)
		as many as its pieces.
	**/
	function parseTilesetCut(name:String):TilesetCutDef {
		final pieces:Map<String, Array<String>> = [];
		final keys = ["nw", "ne", "sw", "se", "facesw", "facese", "swjoin", "sejoin"];
		final written = ["nw", "ne", "sw", "se", "faceSW", "faceSE", "swJoin", "seJoin"];
		while (!match(TCurlyClosed)) {
			final key:Null<String> = switch (peek()) {
				case TIdentifier(s) if (keys.contains(s.toLowerCase())): s.toLowerCase();
				default: null;
			}
			if (key == null)
				error('unexpected cut property: ' + peek() + ' (nw:, ne:, sw:, se:, faceSW:, faceSE:, swJoin: and seJoin:)');
			final k:String = cast key;
			advance();
			expect(TColon);
			final label = written[keys.indexOf(k)];
			if (pieces.exists(k)) error('cut $name: $label: is given twice (several pieces are one list: $label: "a", "b")');
			final list:Array<String> = [];
			parseNameList(list);
			if (list.length > 2) error('cut $name: $label: has ' + list.length + ' pieces; a cut is 45° (one piece) or 2:1 (two)');
			pieces.set(k, list);
		}
		if (!pieces.exists("nw") && !pieces.exists("ne") && !pieces.exists("sw") && !pieces.exists("se"))
			error('cut $name needs a corner\'s pieces: nw:, ne:, sw: or se: (left to right as drawn, one for 45°, two for 2:1)');
		for (pair in [["facesw", "sw"], ["facese", "se"], ["swjoin", "sw"], ["sejoin", "se"]]) {
			final face = pieces.get(pair[0]);
			if (face == null)
				continue;
			final label = written[keys.indexOf(pair[0])];
			final corner = pieces.get(pair[1]);
			if (corner == null)
				error('cut $name: $label: is ' + (pair[0].indexOf("join") > 0 ? 'the ' + pair[1] + ' corner in a staircase' : 'the side under the ' + pair[1] + ' corner')
					+ ', which the cut has not (give ' + pair[1] + ': too)');
			else if (corner.length != face.length)
				error('cut $name: $label: has ' + face.length + ' piece(s), ' + pair[1] + ': ' + corner.length + '; one a cell, as many as the corner\'s');
		}
		return {
			name: name,
			nw: pieces.get("nw"),
			ne: pieces.get("ne"),
			sw: pieces.get("sw"),
			se: pieces.get("se"),
			faceSW: pieces.get("facesw"),
			faceSE: pieces.get("facese"),
			swJoin: pieces.get("swjoin"),
			seJoin: pieces.get("sejoin")
		};
	}

	/** `orthogonal, w, h` | `isometric, w, h` | `hex, w, h, pointy|flat, odd|even[, side]`, after `grid:`. **/
	function parseTilesetGrid():TilesetGridDef {
		final kind = expectIdentifierOrString().toLowerCase();
		if (kind != "orthogonal" && kind != "isometric" && kind != "hex")
			error('grid: is orthogonal, isometric or hex, got $kind');
		expect(TComma);
		final width = parseInteger();
		expect(TComma);
		final height = parseInteger();
		if (width <= 0 || height <= 0) error('grid: a cell is 1 pixel or more a side, got ' + width + 'x$height');
		if (kind != "hex")
			return {kind: kind, width: width, height: height};
		expect(TComma);
		final orientation = expectIdentifierOrString().toLowerCase();
		if (orientation != "pointy" && orientation != "flat") error('grid: a hex is pointy or flat, got $orientation');
		expect(TComma);
		final parity = expectIdentifierOrString().toLowerCase();
		if (parity != "odd" && parity != "even") error('grid: a hex grid pushes the odd or the even ' + (orientation == "pointy" ? "rows" : "columns") + ', got $parity');
		final pointy = orientation == "pointy";
		var side:Null<Int> = null;
		if (match(TComma)) {
			final across = pointy ? height : width;
			final length = parseInteger();
			if (length < 0 || length >= across)
				error('grid: a $orientation hex $across pixels ' + (pointy ? "high" : "wide") + ' has sides of 0 to ' + (across - 1) + ' pixels, got $length');
			side = length;
		}
		return {kind: kind, width: width, height: height, pointy: pointy, odd: parity == "odd", side: side};
	}

	/** `a, b, "c"`: one name or more. **/
	function parseNameList(into:Array<String>):Void {
		into.push(expectIdentifierOrString());
		while (match(TComma))
			into.push(expectIdentifierOrString());
	}

	function parseTilesetTerrain(name:String):TilesetTerrainDef {
		final autotiles:Array<String> = [];
		var cells:Null<String> = null;
		var duration:Null<Int> = null;
		var sorted = false;
		var over = false;
		var offsetX:Null<Int> = null;
		var offsetY:Null<Int> = null;
		final joins:Array<String> = [];
		final mouth:Array<String> = [];
		var collide:Null<TileCollide> = null;
		var rim:Null<String> = null;
		var metadata:Map<String, ParsedSettingValue> = new Map();
		while (!match(TCurlyClosed)) {
			switch (peek()) {
				case TIdentifier(s) if (isKeyword(s, "collide")):
					advance();
					expect(TColon);
					if (collide != null) error('terrain $name' + ': collide: is given twice');
					collide = parseTileCollide('terrain $name');
				case TIdentifier(s) if (isKeyword(s, "rim")):
					// rim: grass - on a raised level's rim this terrain is that one (art with a grass top only)
					advance();
					expect(TColon);
					if (rim != null) error('terrain $name: rim: is given twice');
					rim = expectIdentifierOrString();
				case TIdentifier(s) if (isKeyword(s, "autotile")):
					advance();
					expect(TColon);
					parseNameList(autotiles);
				case TIdentifier(s) if (isKeyword(s, "offset")):
					// pixels its tiles (and its transitions') are moved, past the tileset's tileOffset: a
					// frame taller than its cell standing on it, a plank overhanging it
					advance();
					expect(TColon);
					if (offsetX != null) error('terrain $name: offset already set');
					offsetX = parseInteger();
					expect(TComma);
					offsetY = parseInteger();
				case TIdentifier(s) if (isKeyword(s, "over")):
					// over: true - an overlay, drawn over its own cells only, on a cell's ground
					advance();
					expect(TColon);
					over = parseBool();
				case TIdentifier(s) if (isKeyword(s, "joins")):
					// joins: a, b - the overlays an overlay's autotile counts as its own
					advance();
					expect(TColon);
					if (joins.length > 0) error('terrain $name: joins: is given twice; name every overlay in one (joins: a, b)');
					parseNameList(joins);
				case TIdentifier(s) if (isKeyword(s, "mouth")):
					// mouth: lake, sea - a river's end opens one side into these grounds
					advance();
					expect(TColon);
					if (mouth.length > 0) error('terrain $name: mouth: is given twice; name every terrain in one (mouth: lake, sea)');
					parseNameList(mouth);
				case TIdentifier(s) if (isKeyword(s, "draw")):
					// ground: under every actor (the default); sorted: among them, a row of cells an object sorted by its bottom
					advance();
					expect(TColon);
					final where = expectIdentifierOrString();
					if (where != "ground" && where != "sorted")
						error('terrain $name: draw: is ground (under the actors, the default) or sorted (among them, each row sorted by its bottom), got $where');
					sorted = where == "sorted";
				case TIdentifier(s) if (isKeyword(s, "cells")):
					advance();
					expect(TColon);
					cells = expectIdentifierOrString();
				case TIdentifier(s) if (isKeyword(s, "duration")):
					advance();
					expect(TColon);
					final ms = parseInteger();
					if (ms <= 0) error("duration must be greater than 0 (milliseconds a frame)");
					duration = ms;
				case TIdentifier(s) if (isKeyword(s, "metadata")):
					advance();
					metadata = parseTileMetadata();
				default:
					error('unexpected terrain property: ' + peek());
			}
		}
		if ((autotiles.length == 0) == (cells == null))
			error('terrain $name needs autotile: or cells:, one of them');
		if (duration != null && autotiles.length < 2)
			error('terrain $name: duration: is for an animated terrain, one autotile a frame');
		if (autotiles.length > 1 && duration == null)
			error('terrain $name: an animated terrain needs duration: (milliseconds a frame)');
		if (joins.length > 0 && !over)
			error('terrain $name: joins: is for an overlay (over: true); a ground terrain counts every terrain above it already');
		if (mouth.length > 0 && autotiles.length == 0)
			error('terrain $name: mouth: opens the end of a line drawn by an autotile (a river) into water; this terrain is drawn from cells:');
		return {
			name: name,
			autotiles: autotiles,
			cells: cells,
			duration: duration,
			sorted: sorted,
			over: over,
			joins: joins,
			mouth: mouth,
			offsetX: offsetX,
			offsetY: offsetY,
			collide: collide,
			rim: rim,
			metadata: metadata
		};
	}

	function parseTilesetRise(riseLevels:Int, terrain:Null<String>, rise:String):TilesetRiseDef {
		final sides:Array<String> = [];
		// the ends, one piece or several in reading order (`left: "a", "b"`: the run's first two cells)
		final lefts:Array<String> = [];
		final rights:Array<String> = [];
		var single:Null<String> = null;
		// the corners: a wedge past a run's end where the ground falls away beside it (outer, one piece
		// or several across), the end piece of a run that stops against ground as high as its top (inner)
		final corners:Map<String, String> = [];
		final outerLefts:Array<String> = [];
		final outerRights:Array<String> = [];
		var span:Null<Int> = null;
		var foot:Null<Bool> = null;
		var toward = "down";
		var collide:Null<TileCollide> = null;
		var collidePieces:Null<Map<String, TileCollide>> = null;
		var metadata:Map<String, ParsedSettingValue> = new Map();
		while (!match(TCurlyClosed)) {
			switch (peek()) {
				case TIdentifier(s) if (isKeyword(s, "collide")):
					advance();
					if (peek().match(TCurlyOpen)) {
						if (collidePieces != null) error('rise $rise' + ': collide { } is given twice');
						collidePieces = parseRiseCollide(rise);
					} else {
						expect(TColon);
						if (collide != null) error('rise $rise' + ': collide: is given twice');
						collide = parseTileCollide('rise $rise');
					}
				case TIdentifier(s) if (isKeyword(s, "edge")):
					error('rise $rise: edge: is the tileset\'s; write it beside tileSize: (edge: name, or edge <terrain>: name for one terrain)');
				case TIdentifier(s) if (isKeyword(s, "side")):
					advance();
					expect(TColon);
					if (sides.length > 0) error('rise $rise: side: is given twice (several are one list: side: "a", "b")');
					parseNameList(sides);
				case TIdentifier(s) if (isKeyword(s, "left") || isKeyword(s, "right") || isKeyword(s, "outerleft") || isKeyword(s, "outerright")):
					// one piece, or several in reading order: the run's first (or last) cells, a wedge's cells across
					advance();
					expect(TColon);
					final list = isKeyword(s, "left") ? lefts : isKeyword(s, "right") ? rights : isKeyword(s, "outerleft") ? outerLefts : outerRights;
					if (list.length > 0) error('rise $rise: $s: is given twice (several are one list: $s: "a", "b")');
					parseNameList(list);
				case TIdentifier(s) if (isKeyword(s, "single")):
					advance();
					expect(TColon);
					single = expectIdentifierOrString();
				case TIdentifier(s) if (isKeyword(s, "innerleft")
					|| isKeyword(s, "innerright") || isKeyword(s, "singleinnerleft") || isKeyword(s, "singleinnerright")
					|| isKeyword(s, "singleinner")):
					advance();
					expect(TColon);
					final key = s.toLowerCase();
					if (corners.exists(key)) error('rise $rise: $s: is given twice');
					corners.set(key, expectIdentifierOrString());
				case TIdentifier(s) if (isKeyword(s, "span")):
					advance();
					expect(TColon);
					final cells = parseInteger();
					if (cells <= 0) error("span is 1 cell or more");
					span = cells;
				case TIdentifier(s) if (isKeyword(s, "foot")):
					// foot: yes - each piece's last frame is drawn where the side meets the ground (lifted grids)
					advance();
					expect(TColon);
					if (foot != null) error('rise $rise: foot: is given twice');
					foot = parseBool();
				case TIdentifier(s) if (isKeyword(s, "toward")):
					advance();
					expect(TColon);
					// which of these the tileset's grid takes is checked with the whole tileset read
					toward = expectIdentifierOrString().toLowerCase();
					if (!["down", "up", "left", "right", "se", "sw", "s", "lower"].contains(toward))
						error('rise $rise: toward: is down, up, left or right (se, sw, s or lower on the isometric and hex grids), got $toward');
				case TIdentifier(s) if (isKeyword(s, "metadata")):
					advance();
					metadata = parseTileMetadata();
				default:
					error('unexpected rise property: ' + peek());
			}
		}
		// span: may be left out on the isometric and hex grids (a piece a level); the tileset says which it is on
		if (sides.length == 0)
			error('rise $rise needs side: and span:');
		if (collidePieces != null)
			for (piece in collidePieces.keys()) {
				final has = switch piece {
					case "side": true;
					case "left": lefts.length > 0;
					case "right": rights.length > 0;
					case "single": single != null;
					case "outerLeft": outerLefts.length > 0;
					case "outerRight": outerRights.length > 0;
					default: corners.exists(piece.toLowerCase());
				};
				if (!has)
					error('rise $rise: collide { $piece: … } names a piece the rise has not: give it $piece: first');
			}
		return {
			rise: riseLevels,
			terrain: terrain,
			side: sides[0],
			sides: sides,
			// the single fields are the piece at the run's very end, the wedge's beside it
			left: lefts.length > 0 ? lefts[0] : null,
			right: rights.length > 0 ? rights[rights.length - 1] : null,
			lefts: lefts.length > 1 ? lefts : null,
			rights: rights.length > 1 ? rights : null,
			single: single,
			outerLeft: outerLefts.length > 0 ? outerLefts[outerLefts.length - 1] : null,
			outerRight: outerRights.length > 0 ? outerRights[0] : null,
			outerLefts: outerLefts.length > 1 ? outerLefts : null,
			outerRights: outerRights.length > 1 ? outerRights : null,
			innerLeft: corners.get("innerleft"),
			innerRight: corners.get("innerright"),
			singleInnerLeft: corners.get("singleinnerleft"),
			singleInnerRight: corners.get("singleinnerright"),
			singleInner: corners.get("singleinner"),
			span: span != null ? span : 0,
			foot: foot,
			toward: toward,
			collide: collide,
			collidePieces: collidePieces,
			metadata: metadata,
		};
	}

	static final RISE_COLLIDE_PIECES = [
		"side", "left", "right", "single", "outerLeft", "outerRight", "innerLeft", "innerRight", "singleInnerLeft", "singleInnerRight", "singleInner"
	];

	/**
		`collide { side: full  left, outerLeft: slope ne }` in a rise: the shape of the cell each piece of
		its side is drawn on (one name or several comma-separated), over its `collide:`.
	**/
	function parseRiseCollide(rise:String):Map<String, TileCollide> {
		expect(TCurlyOpen);
		final shapes = new Map<String, TileCollide>();
		while (!match(TCurlyClosed)) {
			eatComma();
			if (match(TCurlyClosed))
				break;
			final keys:Array<String> = [];
			do {
				final word = expectIdentifierOrString();
				final at = Lambda.findIndex(RISE_COLLIDE_PIECES, p -> p.toLowerCase() == word.toLowerCase());
				if (at < 0)
					error('rise $rise: collide { } takes the pieces of its side: ' + RISE_COLLIDE_PIECES.join(', ') + '; got $word');
				keys.push(RISE_COLLIDE_PIECES[at]);
			} while (match(TComma));
			expect(TColon);
			final shape = parseTileCollide('rise $rise ' + keys[0]);
			for (k in keys) {
				if (shapes.exists(k)) error('rise $rise: collide { } gives $k twice');
				shapes.set(k, shape);
			}
		}
		return shapes;
	}

	function parseTilesetCell(name:String):TilesetCellDef {
		var draw:Null<String> = null;
		var width:Null<Int> = null;
		var height:Null<Int> = null;
		var anchorX:Null<Int> = null;
		var anchorY:Null<Int> = null;
		var offsetX:Null<Int> = null;
		var offsetY:Null<Int> = null;
		var fps:Null<Float> = null;
		var countsAs:Null<String> = null;
		var autotile:Null<String> = null;
		var collide:Null<TileCollide> = null;
		var metadata:Map<String, ParsedSettingValue> = new Map();
		while (!match(TCurlyClosed)) {
			switch (peek()) {
				case TIdentifier(s) if (isKeyword(s, "collide")):
					advance();
					expect(TColon);
					if (collide != null) error('cell $name' + ': collide: is given twice');
					collide = parseTileCollide('cell $name');
				case TIdentifier(s) if (isKeyword(s, "draw")):
					advance();
					expect(TColon);
					draw = parseTilemapDraw('cell $name');
				case TIdentifier(s) if (isKeyword(s, "autotile")):
					// drawn by a connect16 autotile, joined to the same cell beside it, not by frames of its name
					advance();
					expect(TColon);
					if (autotile != null) error('cell $name: autotile already set');
					autotile = expectIdentifierOrString();
				case TIdentifier(s) if (isKeyword(s, "countsAs")):
					// its cells count as that ground terrain for the autotiles around them, which is not drawn under it
					advance();
					expect(TColon);
					if (countsAs != null) error('cell $name: countsAs already set');
					countsAs = expectIdentifierOrString();
				case TIdentifier(s) if (isKeyword(s, "joins")):
					error('cell $name: joins: is an overlay terrain\'s (the overlays its autotile counts as its own); a cell names the ground terrain it counts as with countsAs:');
				case TIdentifier(s) if (isKeyword(s, "offset")):
					// pixels its picture is moved, past the tileset's tileOffset
					advance();
					expect(TColon);
					if (offsetX != null) error('cell $name: offset already set');
					offsetX = parseInteger();
					expect(TComma);
					offsetY = parseInteger();
				case TIdentifier(s) if (isKeyword(s, "fps")):
					// its frames an animation, played in a loop, in place of variants by position
					advance();
					expect(TColon);
					if (fps != null) error('cell $name: fps already set');
					final rate = parseFloat_();
					if (rate <= 0) error('cell $name: fps is more than 0 (frames a second), got $rate');
					fps = rate;
				case TIdentifier(s) if (isKeyword(s, "size")):
					advance();
					expect(TColon);
					if (width != null) error('cell $name: size already set');
					width = parseInteger();
					expect(TComma);
					height = parseInteger();
					if (width <= 0 || height <= 0) error('cell $name: size is a width and a height in cells, each 1 or more');
				case TIdentifier(s) if (isKeyword(s, "anchor")):
					advance();
					expect(TColon);
					if (anchorX != null) error('cell $name: anchor already set');
					anchorX = parseInteger();
					expect(TComma);
					anchorY = parseInteger();
				case TIdentifier(s) if (isKeyword(s, "metadata")):
					advance();
					metadata = parseTileMetadata();
				default:
					error('unexpected cell property: ' + peek());
			}
		}
		if (anchorX != null && width == null)
			error('cell $name: anchor: is for a cell with a size: (an object of several cells)');
		if (fps != null && draw == "side")
			error('cell $name: fps: plays its frames, but a cell drawn in place of a side uses them otherwise: on a lifted map its frames are its pieces a level');
		if (autotile != null) {
			// its piece is picked by the cells beside it: one cell, frames of its own neither played nor in a side's place
			if (width != null) error('cell $name: autotile: draws one cell (or corner) a piece; size: is for an object of several cells');
			if (fps != null) error('cell $name: autotile: picks its piece by the cells beside it; fps: plays frames of its name');
			if (draw == "side") error('cell $name: autotile: is drawn on its cell or corner, not in place of a side (draw: side)');
			if (countsAs != null) error('cell $name: autotile: joins the same cell beside it; countsAs: is for a cell drawn by its frames');
		}
		if (width != null) {
			final w:Int = width;
			final h:Int = height ?? 1;
			if (anchorX == null) {
				anchorX = 0;
				anchorY = h - 1;
			}
			final ax:Int = anchorX;
			final ay:Int = anchorY ?? 0;
			if (ax < 0 || ay < 0 || ax >= w || ay >= h)
				error('cell $name: anchor $ax, $ay is outside its ' + w + 'x$h cells (from 0, 0 at the top left)');
			if (draw == null)
				draw = "actors";
		}
		return {
			name: name,
			draw: draw,
			width: width,
			height: height,
			anchorX: anchorX,
			anchorY: anchorY,
			offsetX: offsetX,
			offsetY: offsetY,
			fps: fps,
			countsAs: countsAs,
			autotile: autotile,
			collide: collide,
			metadata: metadata
		};
	}

	/**
		`draw:` of a layer or a cell: where it is drawn among what else the map draws. `side`: in place
		of a rise's side where it covers one (the side is not drawn there), in the side's order.
	**/
	function parseTilemapDraw(what:String):String {
		final where = expectIdentifierOrString();
		// `sorted` is the word, as a terrain's; `actors`, the older one, means the same and is what the map reads
		if (where == "sorted")
			return "actors";
		if (where != "under" && where != "over" && where != "top" && where != "actors" && where != "side")
			error('$what: draw: is under (the actors), over (them), top (above everything), side (in place of a rise\'s side it covers) or sorted (among them, sorted by its feet; also written actors), got $where');
		return where;
	}

	/**
		`{ key:type => value, key => value }`: what the game reads of a cell, written as settings and an
		interactive's metadata are, and read the same way (`BuilderResolvedSettings`). A tileset has no
		parameters, so a value is a literal.
	**/
	function parseTileMetadata():Map<String, ParsedSettingValue> {
		final metadata:Map<String, ParsedSettingValue> = new Map();
		expect(TCurlyOpen);
		while (!match(TCurlyClosed)) {
			final key = expectIdentifierOrString();
			if (metadata.exists(key)) error('metadata $key is given twice');
			final entry = parseMetadataValue(RVString(key));
			switch (entry.value) {
				case RVInteger(_) | RVFloat(_) | RVString(_):
				default: error('metadata $key: a tileset has no parameters, so its metadata is a number, a string or a yes/no');
			}
			metadata.set(key, {type: entry.type, value: entry.value});
			eatComma();
		}
		return metadata;
	}

	/**
		`fill([external(imp),] tileset, terrain: t, cols: c, rows: r)` of `tilemap(…)`, after `fill`: the
		three given once each, in any order. A literal size below one cell is known here; the terrain is
		checked by the builder, since the tileset may be in another file.
	**/
	function parseTilemapFill():{extRef:Null<String>, tileset:String, terrain:ReferenceableValue, cols:ReferenceableValue, rows:ReferenceableValue} {
		expect(TOpen);
		var extRef:Null<String> = null;
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "external")):
				advance();
				expect(TOpen);
				extRef = externalAlias();
				expect(TClosed);
				expect(TComma);
			default:
		}
		final tileset = expectIdentifierOrString();
		var terrain:Null<ReferenceableValue> = null;
		var cols:Null<ReferenceableValue> = null;
		var rows:Null<ReferenceableValue> = null;
		while (match(TComma)) {
			switch (peek()) {
				case TIdentifier(w) if (isKeyword(w, "terrain")):
					if (terrain != null) error('tilemap(fill($tileset)): terrain: given twice');
					advance();
					expect(TColon);
					terrain = parseStringOrReference();
				case TIdentifier(w) if (isKeyword(w, "cols") || isKeyword(w, "rows")):
					final isCols = isKeyword(w, "cols");
					if ((isCols ? cols : rows) != null) error('tilemap(fill($tileset)): $w: given twice');
					advance();
					expect(TColon);
					final value = parseIntegerOrReference();
					switch (value) {
						case RVInteger(n) if (n < 1): error('tilemap(fill($tileset)): $w: is $n; a fill is 1 cell or more a side');
						default:
					}
					if (isCols) cols = value else rows = value;
				default:
					error('tilemap(fill($tileset)): expected terrain:, cols: or rows:, got ' + peek());
			}
		}
		expect(TClosed);
		final t = terrain;
		final c = cols;
		final r = rows;
		if (t == null || c == null || r == null)
			return error('tilemap(fill($tileset)) needs terrain:, cols: and rows:');
		return {extRef: extRef, tileset: tileset, terrain: t, cols: c, rows: r};
	}

	/** `#name tilemap { … }`, after its `{`; decor is parsed into the map's node as children. **/
	function parseTilemap(def:TilemapDef, node:Node, defs:ParametersDefinitions):Void {
		var sizeSet = false;
		// Where each row is written, for the errors below
		final terrainPos:Array<TilemapRowAt> = [];
		final levelsPos:Array<TilemapRowAt> = [];
		final layerPos:Map<String, Array<TilemapRowAt>> = [];
		while (!match(TCurlyClosed)) {
			switch (peek()) {
				case TIdentifier(s) if (isKeyword(s, "tileset")):
					advance();
					expect(TColon);
					switch (peek()) {
						case TIdentifier(s2) if (isKeyword(s2, "external")):
							advance();
							expect(TOpen);
							def.tilesetImport = externalAlias();
							expect(TClosed);
							expect(TComma);
						default:
					}
					def.tileset = expectIdentifierOrString();
					// `tileset: plains, swamp`: the grounds of several tilesets, each later one's over the earlier's
					while (peek() == TComma) {
						advance();
						var more:TilemapTilesetRef = {tileset: ""};
						switch (peek()) {
							case TIdentifier(s2) if (isKeyword(s2, "external")):
								advance();
								expect(TOpen);
								more.tilesetImport = externalAlias();
								expect(TClosed);
								expect(TComma);
							default:
						}
						more.tileset = expectIdentifierOrString();
						final same = more.tileset == def.tileset && more.tilesetImport == def.tilesetImport
							|| Lambda.exists(def.moreTilesets ?? [], m -> m.tileset == more.tileset && m.tilesetImport == more.tilesetImport);
						if (same) error('tileset: ' + more.tileset + ' is named twice');
						if (def.moreTilesets == null) def.moreTilesets = [];
						def.moreTilesets.push(more);
					}
				case TIdentifier(s) if (isKeyword(s, "size")):
					advance();
					expect(TColon);
					def.width = parseInteger();
					expect(TComma);
					def.height = parseInteger();
					if (def.width <= 0 || def.height <= 0) error("size is a width and a height, each 1 cell or more");
					sizeSet = true;
				case TIdentifier(s) if (isKeyword(s, "legend")):
					advance();
					parseTilemapLegend(def.legend, true);
				case TIdentifier(s) if (isKeyword(s, "terrain")):
					advance();
					expect(TColon);
					parseTilemapRows(def.terrain, terrainPos);
				case TIdentifier(s) if (isKeyword(s, "levels")):
					advance();
					// `levels: [rows]` of digits, or `levels { legend { "A": 10 } rows: [...] }` for more
					if (match(TCurlyOpen)) {
						while (!match(TCurlyClosed)) {
							switch (peek()) {
								case TIdentifier(s2) if (isKeyword(s2, "legend")):
									advance();
									if (def.levelRamps == null) def.levelRamps = new Map();
									if (def.levelCuts == null) def.levelCuts = new Map();
									if (def.levelBridges == null) def.levelBridges = new Map();
								parseTilemapLevelLegend(def.levelLegend, def.levelPlatforms, cast def.levelRamps, cast def.levelCuts, cast def.levelBridges);
								case TIdentifier(s2) if (isKeyword(s2, "rows")):
									advance();
									expect(TColon);
									parseTilemapRows(def.levels, levelsPos);
								default:
									error('unexpected levels property: ' + peek() + ' (legend { } and rows: [ ])');
							}
						}
					} else {
						expect(TColon);
						parseTilemapRows(def.levels, levelsPos);
					}
				case TIdentifier(s) if (isKeyword(s, "layer")):
					advance();
					final layerName = expectIdentifierOrString();
					for (l in def.layers)
						if (l.name == layerName) error('layer $layerName is defined twice');
					expect(TCurlyOpen);
					final layer:TilemapLayerDef = {name: layerName, legend: new Map(), rows: [], draw: "under"};
					final rowsAt:Array<TilemapRowAt> = [];
					layerPos.set(layerName, rowsAt);
					while (!match(TCurlyClosed)) {
						switch (peek()) {
							case TIdentifier(s2) if (isKeyword(s2, "sheet")):
								advance();
								expect(TColon);
								layer.sheet = expectIdentifierOrString();
							case TIdentifier(s2) if (isKeyword(s2, "draw")):
								advance();
								expect(TColon);
								layer.draw = parseTilemapDraw('layer $layerName');
							case TIdentifier(s2) if (isKeyword(s2, "on")):
								// its rows a character a cell, or a corner between cells
								advance();
								expect(TColon);
								final on = expectIdentifierOrString();
								if (on != "cells" && on != "corners")
									error('layer $layerName: on: is cells (a character a cell, the default) or corners (a character a corner between cells, (width + 1) x (height + 1)), got $on');
								layer.on = on == "corners" ? "corners" : null;
							case TIdentifier(s2) if (isKeyword(s2, "legend")):
								advance();
								if (layer.turns == null) layer.turns = new Map();
								parseTilemapLegend(layer.legend, false, layer.turns);
								if (!layer.turns.iterator().hasNext()) layer.turns = null;
							case TIdentifier(s2) if (isKeyword(s2, "rows")):
								advance();
								expect(TColon);
								parseTilemapRows(layer.rows, rowsAt);
							case TIdentifier(s2) if (isKeyword(s2, "seed")):
								advance();
								expect(TColon);
								if (layer.seed != null) error('layer $layerName: seed: is given twice');
								layer.seed = parseInteger();
							case TIdentifier(s2) if (isKeyword(s2, "offset")):
								// pixels its pictures are moved, where its cells stay
								advance();
								expect(TColon);
								if (layer.offsetX != null) error('layer $layerName: offset: is given twice');
								layer.offsetX = parseInteger();
								expect(TComma);
								layer.offsetY = parseInteger();
							case TIdentifier(s2) if (isKeyword(s2, "parallax")):
								// how fast it scrolls with the view: one factor, or one for x and one for y
								advance();
								expect(TColon);
								if (layer.parallaxX != null) error('layer $layerName: parallax: is given twice');
								final px = parseFloat_();
								final py = match(TComma) ? parseFloat_() : px;
								if (px < 0 || py < 0)
									error('layer $layerName: parallax: is 0 or more (1 scrolls with the map, 0.5 at half its speed, 0 stays on screen), got ' + (px < 0 ? px : py));
								layer.parallaxX = px;
								layer.parallaxY = py;
							case TIdentifier(s2) if (isKeyword(s2, "rule")):
								advance();
								if (layer.rules == null) layer.rules = [];
								final rules:Array<TilemapRuleDef> = cast layer.rules;
								rules.push(parseTilemapRule(layerName));
							default:
								error('unexpected tilemap layer property: ' + peek() + ' (sheet:, draw:, on:, legend { }, rows:, offset:, parallax:, rule { } and seed:)');
						}
					}
					if (layer.on == "corners" && layer.draw == "side")
						error('layer $layerName: on: corners draws on the corners between cells, not in place of a side (draw: side)');
					if (layer.on == "corners" && layer.rules != null)
						error('layer $layerName: on: corners has its posts written in its rows; a rule { } places cells on cells');
					if (layer.on == "corners" && layer.turns != null)
						error('layer $layerName: on: corners draws each post by its autotile, joined to the posts beside it; a post is not flipped or turned');
					if (layer.seed != null && layer.rules == null)
						error('layer $layerName: seed: is for its rules\' draws, and it has no rule { }');
					def.layers.push(layer);
				case TIdentifier(s) if (isKeyword(s, "decor")):
					advance();
					expect(TCurlyOpen);
					parseNodes(node, defs);
				case TIdentifier(s) if (isKeyword(s, "marks")):
					advance();
					expect(TCurlyOpen);
					while (!match(TCurlyClosed)) {
						final markName = expectIdentifierOrString();
						for (m in def.marks)
							if (m.name == markName) error('mark $markName is defined twice');
						expect(TColon);
						final x = parseInteger();
						expect(TComma);
						final y = parseInteger();
						final mark:TilemapMarkDef = {name: markName, x: x, y: y};
						if (match(TComma)) {
							mark.w = parseInteger();
							expect(TComma);
							mark.h = parseInteger();
						}
						def.marks.push(mark);
						eatSemicolon();
					}
				default:
					error('unexpected tilemap property: ' + peek());
			}
		}
		if (def.tileset == "") error("tilemap requires tileset:");
		if (!sizeSet) error("tilemap requires size: width, height");
		if (def.terrain.length == 0) error("tilemap requires terrain: rows");
		checkTilemapRows(def, "terrain", def.terrain, terrainPos, c -> def.legend.exists(c), "is not in the legend");
		if (def.levels.length > 0)
			checkTilemapRows(def, "levels", def.levels, levelsPos, c -> (c >= "0" && c <= "9") || def.levelLegend.exists(c),
				"is not a level (a digit, or a character of the levels legend)");
		for (l in def.layers) {
			// a layer of rules alone: rows of spaces, which the rules fill
			if (l.rules != null && l.rows.length == 0)
				for (_ in 0...def.height)
					l.rows.push(StringTools.lpad("", " ", def.width));
			final legend = l.legend;
			final rowsAt = layerPos.get(l.name) ?? [];
			if (l.on == "corners")
				checkTilemapRows(def, 'layer ' + l.name + ' (on corners)', l.rows, rowsAt, c -> c == " " || legend.exists(c), "is not in the layer's legend (a space is no post)", 1);
			else
				checkTilemapRows(def, 'layer ' + l.name, l.rows, rowsAt, c -> c == " " || legend.exists(c), "is not in the layer's legend (a space is no cell)");
		}
		for (m in def.marks) {
			final w = m.w != null ? m.w : 1;
			final h = m.h != null ? m.h : 1;
			if (m.x < 0 || m.y < 0 || m.x + w > def.width || m.y + h > def.height)
				error('mark ' + m.name + ' is outside the ' + def.width + 'x' + def.height + ' map');
		}
	}

	/**
		After `rule`: `{ on: grass  beside: water  not beside: rock  level: 0..1  chance: 8%  cell: reeds 3 | lily }`,
		and the one neighbour in a direction, `above: none  not left: water` (above, below, left, right).
		The names (terrains, or `none`) are checked by the builder, which knows the tileset and its grid.
	**/
	function parseTilemapRule(layer:String):TilemapRuleDef {
		final what = 'layer $layer: rule';
		final line = peekToken().line;
		expect(TCurlyOpen);
		final rule:TilemapRuleDef = {on: [], chance: 1.0, cells: [], weights: [], line: line};
		var chanceSet = false;
		while (!match(TCurlyClosed)) {
			switch (peek()) {
				case TIdentifier(s) if (isKeyword(s, "on")):
					advance();
					expect(TColon);
					if (rule.on.length > 0) error('$what: on: is given twice');
					rule.on = parseTilemapRuleNames(what, "on");
				case TIdentifier(s) if (isKeyword(s, "beside")):
					advance();
					expect(TColon);
					if (rule.beside != null) error('$what: beside: is given twice');
					rule.beside = parseTilemapRuleNames(what, "beside");
				case TIdentifier(s) if (isKeyword(s, "not")):
					advance();
					// -1 beside, 0 to 3 a direction
					var dir = -2;
					switch (peek()) {
						case TIdentifier(s2) if (isKeyword(s2, "beside")):
							dir = -1;
						case TIdentifier(s2):
							final d = RULE_DIRECTIONS.indexOf(s2.toLowerCase());
							if (d >= 0) dir = d;
						default:
					}
					if (dir == -2)
						error('$what: not is followed by beside:, above:, below:, left: or right: (not beside: water), got ' + peek());
					advance();
					expect(TColon);
					if (dir >= 0)
						parseTilemapRuleToward(what, rule, dir, true);
					else {
						if (rule.notBeside != null) error('$what: not beside: is given twice');
						rule.notBeside = parseTilemapRuleNames(what, "not beside");
					}
				case TIdentifier(s) if (RULE_DIRECTIONS.contains(s.toLowerCase())):
					advance();
					expect(TColon);
					parseTilemapRuleToward(what, rule, RULE_DIRECTIONS.indexOf(s.toLowerCase()), false);
				case TIdentifier(s) if (isKeyword(s, "level")):
					advance();
					expect(TColon);
					if (rule.levelMin != null) error('$what: level: is given twice');
					final low = parseInteger();
					final high = match(TDoubleDot) ? parseInteger() : low;
					if (high < low) error('$what: level: $low..$high runs backwards; write the lower level first');
					rule.levelMin = low;
					rule.levelMax = high;
				case TIdentifier(s) if (isKeyword(s, "chance")):
					advance();
					expect(TColon);
					if (chanceSet) error('$what: chance: is given twice');
					chanceSet = true;
					final n = parseUnitNumber();
					if (n.unit != "%" && n.unit != "")
						error('$what: chance: is a percent (8%) or a fraction (0.08), got ' + n.value + n.unit);
					final chance = n.unit == "%" ? n.value / 100 : n.value;
					if (chance <= 0 || chance > 1)
						error('$what: chance: is more than 0 and at most 100% (or 1), got ' + n.value + n.unit);
					rule.chance = chance;
				case TIdentifier(s) if (isKeyword(s, "cell")):
					advance();
					expect(TColon);
					if (rule.cells.length > 0) error('$what: cell: is given twice; one cell: takes several, a | between them (cell: flower | mushroom)');
					do {
						final name = expectIdentifierOrString();
						final turn = parseTurnWords('$what: cell: $name');
						for (k in 0...rule.cells.length)
							if (rule.cells[k] == name && (rule.turns == null ? 0 : rule.turns[k]) == turn)
								error('$what: cell: $name' + (turn != 0 ? ' turned so' : '') + ' is given twice');
						final weight:Float = switch (peek()) {
							case TInteger(_) | TFloat(_): parseFloat_();
							default: 1.0;
						};
						if (weight <= 0) error('$what: cell: $name\'s weight is more than 0, got $weight');
						if (turn != 0 && rule.turns == null)
							rule.turns = [for (_ in rule.cells) 0];
						final ruleTurns = rule.turns;
						if (ruleTurns != null) ruleTurns.push(turn);
						rule.cells.push(name);
						rule.weights.push(weight);
					} while (match(TPipe));
				default:
					error('$what: unexpected property ' + peek() + ' (on:, beside:, not beside:, above:, below:, left:, right: and their not forms, level:, chance: and cell:)');
			}
		}
		if (rule.on.length == 0) error('$what: on: is required, the terrains its cells are placed on');
		if (rule.cells.length == 0) error('$what: cell: is required, the cells it places (cell: flower 3 | mushroom)');
		return rule;
	}

	// a rule's directions, by `TilemapRuleToward.dir`
	static final RULE_DIRECTIONS = ["above", "right", "below", "left"];

	/** After `above:` (or `not above:`, any of the four): the names its one neighbour there is, or is not; each given once. **/
	function parseTilemapRuleToward(what:String, rule:TilemapRuleDef, dir:Int, not:Bool):Void {
		final key = (not ? "not " : "") + RULE_DIRECTIONS[dir];
		final had = rule.toward;
		final toward:Array<TilemapRuleToward> = had != null ? had : [];
		rule.toward = toward;
		for (t in toward)
			if (t.dir == dir && t.not == not) error('$what: $key: is given twice');
		toward.push({dir: dir, not: not, names: parseTilemapRuleNames(what, key)});
	}

	/** `grass, dirt`: names after a rule's key, up to the next key (a name followed by a colon). **/
	function parseTilemapRuleNames(what:String, key:String):Array<String> {
		final names = [expectIdentifierOrString()];
		while (Type.enumEq(peek(), TComma) && tpos + 2 < tokens.length && !Type.enumEq(tokens[tpos + 2].type, TColon)) {
			advance();
			final name = expectIdentifierOrString();
			if (names.contains(name)) error('$what: $key: $name is given twice');
			names.push(name);
		}
		return names;
	}

	/**
		`{ ".": grass, "=": water + boardwalk }`. In the terrain legend (`overlays`) a value is a terrain (or
		`none`) and the overlays on it, each after a `+`, kept as `water+boardwalk`; the builder, which
		knows the tileset, checks which is which.
	**/
	function parseTilemapLegend(into:Map<String, String>, overlays = false, ?turns:Map<String, Int>):Void {
		expect(TCurlyOpen);
		while (!match(TCurlyClosed)) {
			final key:String = switch (peek()) {
				case TQuotedString(k):
					advance();
					k;
				default:
					error('a legend key is one character in quotes: ".": ground');
			};
			if (key.length != 1) error('a legend key is one character, got "$key"');
			if (into.exists(key)) error('"$key" is in the legend twice');
			expect(TColon);
			final names = [expectIdentifierOrString()];
			while (match(TPlus)) {
				if (!overlays) error('"$key": a layer\'s cell is one name; a "+" puts overlays on a terrain in the map\'s terrain legend');
				final name = expectIdentifierOrString();
				if (name == "none") error('"$key": none is no overlay; it is a cell with no ground, written first (none + boardwalk)');
				if (names.contains(name)) error('"$key": $name is given twice');
				names.push(name);
			}
			if (atTurnWord()) {
				final turnsInto = turns;
				if (turnsInto == null)
					error('"$key": a terrain is not flipped or turned; a layer\'s cell is ("<": tree flipX)');
				else {
					final turn = parseTurnWords('"$key": ' + names[0]);
					if (turn != 0) turnsInto.set(key, turn);
				}
			}
			into.set(key, names.join("+"));
			eatComma();
		}
	}

	/** `{ "A": 10, "B": 11 }`: a character of the levels rows and the level it stands for; a digit is its own level and cannot be given another. **/
	function parseTilemapLevelLegend(into:Map<String, Int>, platforms:Map<String, String>, ramps:Map<String, String>, cuts:Map<String, String>,
			bridges:Map<String, String>):Void {
		expect(TCurlyOpen);
		while (!match(TCurlyClosed)) {
			final key:String = switch (peek()) {
				case TQuotedString(k):
					advance();
					k;
				default:
					error('a levels legend key is one character in quotes: "A": 10');
			};
			if (key.length != 1) error('a levels legend key is one character, got "$key"');
			if (key >= "0" && key <= "9") error('a digit is its own level; "$key" cannot stand for another');
			if (into.exists(key)) error('"$key" is in the levels legend twice');
			expect(TColon);
			// a level, a level and the platform it is of (`"c": 1 canopy`), or a platform alone, one level up;
			// or a ramp of the tileset (`"/": ramp stairs`, at level 0 unless a level is given), or a cut
			// corner (`"/": cut slope`, at level 1 unless a level is given), or a bridge (`"=": bridge planks`,
			// its cells' ground at level 0 unless a level is given)
			var level = 1;
			var levelGiven = false;
			switch (peek()) {
				case TInteger(_) | TMinus:
					level = parseInteger();
					levelGiven = true;
					if (level < 0) error('a level is 0 or more, got $level for "$key"');
				default:
			}
			switch (peek()) {
				case TIdentifier(_) | TQuotedString(_):
					final name = expectIdentifierOrString();
					var rampName:Null<String> = null;
					var cutName:Null<String> = null;
					var bridgeName:Null<String> = null;
					if (name == "ramp" || name == "cut" || name == "bridge")
						// a name, not quoted: a quoted string there is the legend's next key
						switch (peek()) {
							case TIdentifier(_):
								if (name == "ramp")
									rampName = expectIdentifierOrString();
								else if (name == "cut")
									cutName = expectIdentifierOrString();
								else
									bridgeName = expectIdentifierOrString();
							default:
						}
					if (rampName != null) {
						if (!levelGiven) level = 0;
						ramps.set(key, rampName);
					} else if (bridgeName != null) {
						if (!levelGiven) level = 0;
						bridges.set(key, bridgeName);
					} else if (cutName != null) {
						if (level < 1) error('"$key": a cut is on a raised cell, 1 level up or more');
						cuts.set(key, cutName);
					} else {
						if (level < 1) error('"$key": a platform is 1 level up or more');
						platforms.set(key, name);
					}
				default:
			}
			into.set(key, level);
			eatComma();
		}
	}

	function parseTilemapRows(rows:Array<String>, pos:Array<TilemapRowAt>):Void {
		if (rows.length > 0) error("rows already set");
		expect(TBracketOpen);
		while (!match(TBracketClosed)) {
			final t = peekToken();
			switch (peek()) {
				case TQuotedString(row):
					advance();
					rows.push(row);
					pos.push({line: t.line, col: t.col});
				default:
					error('a row is a quoted string of characters, one a cell: "..~~.."');
			}
			eatComma();
		}
	}

	/** Rows as many and as long as the map is (`extra`: one more each way, a corners layer's), each character `ok`. **/
	function checkTilemapRows(def:TilemapDef, what:String, rows:Array<String>, pos:Array<TilemapRowAt>, ok:String->Bool, bad:String, extra = 0):Void {
		final height = def.height + extra;
		final width = def.width + extra;
		final ofH = extra > 0 ? ', so $height (its corners, one more than its cells)' : '';
		final ofW = extra > 0 ? ', so $width (its corners, one more than its cells)' : '';
		if (rows.length != height) {
			final at = pos.length > 0 ? pos[pos.length - 1] : {line: def.line != null ? def.line : 0, col: 1};
			errorAtLine(at.line, at.col, '$what has ' + rows.length + ' rows, the map is ' + def.height + ' high' + ofH);
		}
		for (r in 0...rows.length) {
			final row = rows[r];
			if (row.length != width)
				errorAtLine(pos[r].line, pos[r].col, '$what row ' + (r + 1) + ' is ' + row.length + ' characters, the map is ' + def.width + ' wide' + ofW);
			for (i in 0...row.length) {
				final c = row.charAt(i);
				if (!ok(c))
					errorAtLine(pos[r].line, pos[r].col + 1 + i, '$what row ' + (r + 1) + ': "$c" $bad');
			}
		}
	}

	// ===================== Atlas2 =====================

	function parseAtlas2():Atlas2Def {
		expect(TOpen);
		var source:Atlas2Source;
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "sheet")):
				advance();
				expect(TOpen);
				final sheetName = parseStringOrReference();
				expect(TClosed);
				expect(TClosed);
				source = A2SSheet(sheetName);
			default:
				final filename = parseStringOrReference();
				expect(TClosed);
				source = A2SFile(filename);
		}

		expect(TCurlyOpen);
		var entries:Array<Atlas2EntryDef> = [];
		while (!match(TCurlyClosed)) {
			final name = expectIdentifierOrString();
			expect(TColon);
			final x = parseInteger();
			expect(TComma);
			final y = parseInteger();
			expect(TComma);
			final w = parseInteger();
			expect(TComma);
			final h = parseInteger();

			var entry:Atlas2EntryDef = {name: name, x: x, y: y, w: w, h: h};

			// Parse optional properties
			while (match(TComma)) {
				switch (peek()) {
					case TIdentifier(s) if (isKeyword(s, "offset")):
						advance();
						expect(TColon);
						entry.offsetX = parseInteger();
						expect(TComma);
						entry.offsetY = parseInteger();
					case TIdentifier(s) if (isKeyword(s, "orig")):
						advance();
						expect(TColon);
						entry.origW = parseInteger();
						expect(TComma);
						entry.origH = parseInteger();
					case TIdentifier(s) if (isKeyword(s, "split")):
						advance();
						expect(TColon);
						entry.split = [parseInteger()];
						for (_ in 0...3) {
							expect(TComma);
							entry.split.push(parseInteger());
						}
					case TIdentifier(s) if (isKeyword(s, "index")):
						advance();
						expect(TColon);
						entry.index = parseInteger();
					case TIdentifier(s) if (isKeyword(s, "origin")):
						// drawn alone in its untrimmed frame (`frame`) or as trimmed (`trimmed`, the default)
						advance();
						expect(TColon);
						switch (peek()) {
							case TIdentifier(v) if (isKeyword(v, "frame")):
								advance();
								entry.framed = true;
							case TIdentifier(v) if (isKeyword(v, "trimmed")):
								advance();
								entry.framed = false;
							default:
								error('atlas2 entry $name: origin is frame or trimmed, got ' + peek());
						}
					default:
						break;
				}
			}
			entries.push(entry);
		}

		return {source: source, entries: entries};
	}

	// ===================== Data =====================

	/** The rows the block being read names by id (`ref card agree`), checked once all of it is read. */
	var dataRefs:Array<{record:String, id:String, line:Int, col:Int}> = [];

	function parseData():DataDef {
		final blockLine = peekToken().line;
		var enums:Map<String, DataEnumDef> = new Map();
		var records:Map<String, DataRecordDef> = new Map();
		var fields:Array<DataFieldDef> = [];
		var picks:Array<DataPickDef> = [];
		dataRefs = [];

		while (!match(TCurlyClosed)) {
			eatSemicolon();
			if (match(TCurlyClosed)) break;

			switch (peek()) {
				case TName(name):
					advance();
					// Peek next keyword to dispatch between record and enum
					switch (peek()) {
						case TIdentifier(s) if (isKeyword(s, "record")):
							// #name record(...) — record type definition
							advance();
							expect(TOpen);
							if (records.exists(name)) error('record type "$name" already defined');
							if (enums.exists(name)) error('"$name" is already defined as an enum');
							final recordFields = parseDataRecordFields(name, enums, records);
							var key:Null<String> = null;
							for (f in recordFields)
								if (f.key == true) key = f.name;
							records.set(name, key != null ? {name: name, fields: recordFields, key: key} : {name: name, fields: recordFields});
						case TIdentifier(s) if (isKeyword(s, "enum")):
							// #name enum(...) — enum type definition
							advance();
							expect(TOpen);
							final enumValues = parseDataEnumValues();
							if (enums.exists(name)) error('enum type "$name" already defined');
							if (records.exists(name)) error('"$name" is already defined as a record');
							enums.set(name, {name: name, values: enumValues});
						default:
							error('expected "record" or "enum" after #$name');
					}

				default:
					// Regular field: [@annotations] name: [type] value, or name: pick(table, …)
					final meta = parseDataMetaList();
					final start = peekToken();
					final fieldName = expectIdentifierOrString();
					expect(TColon);
					for (f in fields)
						if (f.name == fieldName) error('field "$fieldName" is in this data block twice');
					for (p in picks)
						if (p.name == fieldName) error('field "$fieldName" is in this data block twice');
					// The annotations it knows are checked as on a field of a record: a @range holds for the value
					if (isDataPickAhead()) {
						checkDataMeta('pick $fieldName', null, meta, enums);
						final pick = parseDataPick(fieldName, start.line);
						if (meta.length > 0) pick.meta = meta;
						picks.push(pick);
					} else {
						final at = peekToken();
						final field = parseDataField(fieldName, enums, records);
						checkDataMeta(fieldName, field.type, meta, enums);
						checkDataRange(meta, fieldName, field.value, at);
						field.line = start.line;
						if (meta.length > 0) field.meta = meta;
						fields.push(field);
					}
			}
			eatSemicolon();
		}

		final data:DataDef = {enums: enums, records: records, fields: fields, picks: picks, line: blockLine};
		checkDataRefs(data);
		for (pick in picks)
			checkDataPick(pick, data);
		return data;
	}

	function parseDataEnumValues():Array<String> {
		var result:Array<String> = [];
		if (match(TClosed)) return result;
		while (true) {
			final value = expectIdentifierOrString();
			if (result.contains(value)) error('duplicate enum value "$value"');
			result.push(value);
			if (match(TClosed)) return result;
			expect(TComma);
		}
	}

	/** A record's fields. `key id` is the field its rows are found by: an array of the record is a
	 *  table. A field may be followed by annotations: `cost: int @range(0, 3) @unit("energy")`. */
	function parseDataRecordFields(recordName:String, enums:Map<String, DataEnumDef>, records:Map<String, DataRecordDef>):Array<DataRecordField> {
		var result:Array<DataRecordField> = [];
		if (match(TClosed)) return result;
		var keyName:Null<String> = null;
		var refsItself = false;
		while (true) {
			final isOptional = match(TQuestion);
			// `key id` (a word after the keyword) is the key; `key: int` is a field called key.
			var isKey = false;
			switch (peek()) {
				case TIdentifier(s) if (isKeyword(s, "key") && tpos + 1 < tokens.length):
					switch (tokens[tpos + 1].type) {
						case TIdentifier(_) | TQuotedString(_):
							if (isOptional) error('a key cannot be optional: every row has one');
							advance();
							isKey = true;
						default:
					}
				default:
			}
			final fieldName = expectIdentifierOrString();
			for (f in result)
				if (f.name == fieldName) error('field "$fieldName" is in record "$recordName" twice');
			var fieldType:DataValueType = DVTString;
			if (isKey) {
				if (keyName != null) error('record "$recordName" has two keys, $keyName and $fieldName: a row is found by one');
				keyName = fieldName;
				// `key id` is a word; `key id: string` says so
				if (match(TColon)) {
					fieldType = parseDataType(enums, records, recordName);
					if (!Type.enumEq(fieldType, DVTString)) error('key "$fieldName" of record "$recordName" is a string: an id is a word');
				}
			} else {
				expect(TColon);
				fieldType = parseDataType(enums, records, recordName);
			}
			if (refersTo(fieldType, recordName)) refsItself = true;
			final field:DataRecordField = {name: fieldName, type: fieldType, optional: isOptional};
			if (isKey) field.key = true;
			final meta = parseDataMetaList();
			if (meta.length > 0) {
				checkDataMeta('$recordName.$fieldName', fieldType, meta, enums, field);
				field.meta = meta;
			}
			result.push(field);
			if (match(TClosed)) break;
			expect(TComma);
		}
		if (refsItself && keyName == null)
			error('record "$recordName" refers to its own rows, so it needs a key to name them by: key id');
		return result;
	}

	static function refersTo(type:DataValueType, recordName:String):Bool {
		return switch (type) {
			case DVTRef(r): r == recordName;
			case DVTArray(e): refersTo(e, recordName);
			default: false;
		};
	}

	/** Parse a type keyword: int, float, string, bool, color, enum name, a record name, or `ref <record>`
	 *  (the id of a row of a record with a key; `selfName` is the record being defined, whose rows
	 *  it may name). If followed by [], it becomes an array type. */
	function parseDataType(enums:Map<String, DataEnumDef>, records:Map<String, DataRecordDef>, ?selfName:String):DataValueType {
		final typeName = expectIdentifierOrString();
		var baseType:DataValueType = switch (typeName.toLowerCase()) {
			case "int": DVTInt;
			case "float": DVTFloat;
			case "string": DVTString;
			case "bool": DVTBool;
			case "color" if (!records.exists(typeName) && !enums.exists(typeName)): DVTColor;
			case "ref" if (!records.exists(typeName) && !enums.exists(typeName)):
				final target = expectIdentifierOrString();
				final def = records.get(target);
				if (def == null && target != selfName)
					error('ref $target: there is no record "$target"; a record is defined before a ref to it, but for its own rows');
				if (def != null && def.key == null)
					error('ref $target: record "$target" has no key, so its rows cannot be named; give it one: key id');
				DVTRef(target);
			default:
				if (enums.exists(typeName)) DVTEnum(typeName)
				else if (records.exists(typeName)) DVTRecord(typeName)
				else error('unknown type "$typeName" (if this is an enum or record, it must be defined before use)');
		};
		// Check for [] suffix making it an array type
		if (match(TBracketOpen)) {
			expect(TBracketClosed);
			return DVTArray(baseType);
		}
		return baseType;
	}

	/** Annotations: `@name` or `@name(value, …)`, as many as are written. */
	function parseDataMetaList():Array<DataMeta> {
		final result:Array<DataMeta> = [];
		while (match(TAt)) {
			final name = expectIdentifierOrString();
			final args:Array<DataValue> = [];
			if (match(TOpen)) {
				while (!match(TClosed)) {
					eatComma();
					if (match(TClosed)) break;
					args.push(parseDataMetaArg());
				}
			}
			result.push({name: name, args: args});
		}
		return result;
	}

	/** A number, a quoted string, or true or false, when one comes next; null, with nothing read, otherwise. */
	function parseDataScalar():Null<DataValue> {
		switch (peek()) {
			case TInteger(n):
				advance();
				return DVInt(stringToInt(n));
			case TFloat(n):
				advance();
				return DVFloat(stringToFloat(n));
			case TMinus:
				advance();
				switch (peek()) {
					case TInteger(n):
						advance();
						return DVInt(-stringToInt(n));
					case TFloat(n):
						advance();
						return DVFloat(-stringToFloat(n));
					default:
						return error('expected number after minus');
				}
			case TQuotedString(s):
				advance();
				return DVString(s);
			case TIdentifier(s) if (isKeyword(s, "true") || isKeyword(s, "false")):
				return DVBool(parseBool());
			default:
				return null;
		}
	}

	/** An annotation's argument: a number (`0x18` too: its 32 bits as written, which is what a colour's
	 *  `0xAARRGGBB` is), a string, true or false, a colour (`#FFF4D6`), or a bare word (a string; a colour's
	 *  name is one). */
	function parseDataMetaArg():DataValue {
		final scalar = parseDataScalar();
		if (scalar != null) return scalar;
		switch (peek()) {
			case THexInteger(n):
				advance();
				return DVInt(stringToInt("0x" + n));
			case TName(_):
				return DVInt(parseDataColor());
			case TIdentifier(s):
				advance();
				return DVString(s);
			default:
				return error('expected a number, a word or a string in an annotation');
		}
	}

	/** The annotations the parser knows are checked where they are written: `@range(min, max)` and
	 *  `@step(n)` on a number, `@unit(…)` and `@says(…)` with one word or string, and `@default(v)`
	 *  on an optional field of a record (`field`), of its type, filled in where a row leaves the field
	 *  out. `type` is null for a pick, which has no number of its own. Any other is kept as it is, for
	 *  tools to read. */
	function checkDataMeta(where:String, type:Null<DataValueType>, meta:Array<DataMeta>, enums:Map<String, DataEnumDef>, ?field:DataRecordField):Void {
		final numeric = type != null && switch (type) {
			case DVTInt | DVTFloat | DVTArray(DVTInt) | DVTArray(DVTFloat): true;
			default: false;
		};
		for (m in meta) {
			switch (m.name) {
				case "range":
					if (!numeric) error('@range on $where: only a number has a range');
					final lo = m.args.length == 2 ? dataNumberOf(m.args[0]) : null;
					final hi = m.args.length == 2 ? dataNumberOf(m.args[1]) : null;
					if (lo == null || hi == null) error('@range on $where takes two numbers: @range(0, 10)');
					else if (lo > hi) error('@range on $where: $lo is more than $hi');
				case "step":
					if (!numeric) error('@step on $where: only a number has a step');
					final step = m.args.length == 1 ? dataNumberOf(m.args[0]) : null;
					if (step == null || step <= 0) error('@step on $where takes one number above 0');
				case "unit" | "says":
					final word = m.args.length == 1 ? switch (m.args[0]) {
						case DVString(_): true;
						default: false;
					} : false;
					if (!word) error('@' + m.name + ' on $where takes one word or string: @' + m.name + '("…")');
				case "default":
					if (field == null) error('@default on $where: a field of the block is written with its value; a default is for an optional field of a record');
					else {
						if (!field.optional) error('@default on $where: a field every row has has no default; make it optional: ?' + field.name);
						if (m.args.length != 1) error('@default on $where takes one value');
						m.args[0] = dataDefaultOf(where, field.type, m.args[0], enums);
					}
				default:
			}
		}
		// A default is what a row that leaves the field out holds: it keeps to the range as a written value does.
		final fallback = dataMetaOf(meta, "default");
		final range = dataMetaOf(meta, "range");
		if (fallback != null && range != null) {
			final n = dataNumberOf(fallback.args[0]);
			final lo = dataNumberOf(range.args[0]);
			final hi = dataNumberOf(range.args[1]);
			if (n != null && lo != null && hi != null && (n < lo || n > hi))
				error('@default on $where: $n is outside its @range($lo, $hi)');
		}
	}

	/** A default as the field's type has it: a number, a word, a yes-no, or one of an enum's values. */
	function dataDefaultOf(where:String, type:DataValueType, arg:DataValue, enums:Map<String, DataEnumDef>):DataValue {
		switch [type, arg] {
			case [DVTInt, DVInt(_)] | [DVTFloat, DVFloat(_)] | [DVTString, DVString(_)] | [DVTBool, DVBool(_)]:
				return arg;
			case [DVTFloat, DVInt(v)]:
				return DVFloat(v);
			case [DVTColor, DVInt(_)]:
				return arg;
			case [DVTColor, DVString(name)] if (tryStringToColor(name) != null):
				final named:Int = cast tryStringToColor(name);
				return DVInt(named);
			case [DVTEnum(enumName), DVString(v)]:
				validateEnumValue(enumName, v, enums);
				return DVEnumValue(enumName, v);
			default:
				return error('@default on $where: a default is a number, a word, true or false, a colour, or one of an enum\'s values, of the field\'s type');
		}
	}

	static function dataNumberOf(value:Null<DataValue>):Null<Float> {
		if (value == null) return null;
		return switch (value) {
			case DVInt(v): v;
			case DVFloat(v): v;
			default: null;
		};
	}

	static function dataMetaOf(meta:Null<Array<DataMeta>>, name:String):Null<DataMeta> {
		if (meta == null) return null;
		for (m in meta)
			if (m.name == name) return m;
		return null;
	}

	/** A row's id, or a ref's: a word, or a string for an id a word cannot be (one that starts with a digit). */
	function parseDataId(what:String):String {
		switch (peek()) {
			case TIdentifier(s) | TQuotedString(s):
				advance();
				return s;
			default:
				return error('$what: expected an id (a word, or a string)');
		}
	}

	function errorAtLine(line:Int, col:Int, msg:String):Dynamic {
		throw new InvalidSyntax('$sourceName: $msg', new ParsePosition(sourceName, line, col));
	}

	/** Parse a data field value, inferring type from value or using explicit type prefix for records/enums. */
	function parseDataField(fieldName:String, enums:Map<String, DataEnumDef>, records:Map<String, DataRecordDef>):DataFieldDef {
		// Check if next token is an identifier that could be a type prefix (record/enum name)
		switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "true") || isKeyword(s, "false")):
				// Bool value
				final boolVal = parseBool();
				return {name: fieldName, type: DVTBool, value: DVBool(boolVal)};

			case TIdentifier(s) if (isKeyword(s, "color") && !records.exists(s) && !enums.exists(s)):
				// color #FFF4D6, or color[] [ … ]
				advance();
				if (match(TBracketOpen)) {
					expect(TBracketClosed);
					expect(TBracketOpen);
					return {name: fieldName, type: DVTArray(DVTColor), value: DVArray(parseDataArrayElements(DVTColor, enums, records))};
				}
				return {name: fieldName, type: DVTColor, value: DVInt(parseDataColor())};

			case TIdentifier(s) if (enums.exists(s)):
				// Enum type prefix: enumName value or enumName[] [...]
				advance();
				switch (peek()) {
					case TBracketOpen:
						// enumName[] [ ... ]
						advance();
						expect(TBracketClosed);
						expect(TBracketOpen);
						final elements = parseDataArrayElements(DVTEnum(s), enums, records);
						return {name: fieldName, type: DVTArray(DVTEnum(s)), value: DVArray(elements)};
					default:
						// enumName value
						final valueStr = expectIdentifierOrString();
						validateEnumValue(s, valueStr, enums);
						return {name: fieldName, type: DVTEnum(s), value: DVEnumValue(s, valueStr)};
				}

			case TIdentifier(s):
				// Could be: recordName { ... } or recordName[] [ ... ]
				final saved = tpos;
				advance();
				switch (peek()) {
					case TCurlyOpen:
						// recordName { ... }
						advance();
						final recordDef = records.get(s);
						if (recordDef == null) { error('unknown record type "$s"'); return cast null; }
						final recordValue = parseDataRecordValue(s, recordDef, enums, records);
						return {name: fieldName, type: DVTRecord(s), value: recordValue};
					case TBracketOpen:
						// recordName[] [ ... ] — with a key, a table: each row may carry annotations
						advance();
						expect(TBracketClosed);
						expect(TBracketOpen);
						// int[] [ ... ] (float, string, bool): an array of that type, empty or not
						final scalar = records.exists(s) ? null : scalarDataType(s);
						if (scalar != null)
							return {name: fieldName, type: DVTArray(scalar), value: DVArray(parseDataArrayElements(scalar, enums, records))};
						final rowMeta:Array<Array<DataMeta>> = [];
						final elements = parseDataArrayElements(DVTRecord(s), enums, records, rowMeta);
						final field:DataFieldDef = {name: fieldName, type: DVTArray(DVTRecord(s)), value: DVArray(elements)};
						for (m in rowMeta)
							if (m.length > 0) {
								field.rowMeta = rowMeta;
								break;
							}
						return field;
					default:
						// Not a type prefix, restore position
						tpos = saved;
				}

			default:
		}

		// Infer type from value
		final scalar = parseDataScalar();
		if (scalar != null) {
			final value:DataValue = scalar;
			return {name: fieldName, type: inferDataValueType(value), value: value};
		}
		switch (peek()) {
			case TBracketOpen:
				final at = peekToken();
				advance();
				// Array literal — its element type from all its elements
				final elements = parseDataArrayInferred(records);
				final elemType = inferredArrayType(fieldName, elements, at);
				return {name: fieldName, type: DVTArray(elemType), value: DVArray(elements)};
			default:
				return error('expected value in data field "$fieldName"');
		}
	}

	function parseDataRecordValue(recordName:String, recordDef:DataRecordDef, enums:Map<String, DataEnumDef>,
			records:Map<String, DataRecordDef>):DataValue {
		var fieldValues:Map<String, DataValue> = new Map();
		while (!match(TCurlyClosed)) {
			eatComma();
			if (match(TCurlyClosed)) break;
			final name = expectIdentifierOrString();
			expect(TColon);
			// Find expected type from record definition
			var recordField:Null<DataRecordField> = null;
			for (rf in recordDef.fields) {
				if (rf.name == name) {
					recordField = rf;
					break;
				}
			}
			if (recordField == null) { error('unknown field "$name" in record "$recordName"'); return DVInt(0); }
			final at = peekToken();
			final value = recordField.key == true ? DVString(parseDataId('key "$name" of record "$recordName"')) : parseDataValueOfType(recordField.type, enums, records);
			if (fieldValues.exists(name)) error('duplicate field "$name" in record');
			checkDataRange(recordField.meta, name, value, at, recordName);
			fieldValues.set(name, value);
		}
		// Validate all required fields present (optional fields can be omitted, and take their @default)
		for (rf in recordDef.fields) {
			if (fieldValues.exists(rf.name)) continue;
			if (!rf.optional) error('missing required field "' + rf.name + '" in record "$recordName"');
			final fallback = dataMetaOf(rf.meta, "default");
			if (fallback != null && fallback.args.length == 1) fieldValues.set(rf.name, fallback.args[0]);
		}
		return DVRecord(recordName, fieldValues);
	}

	/** A number outside the `@range` its field says is an error where it is written: in a row of
	 *  `inRecord`, or as a field of the block when that is null. */
	function checkDataRange(meta:Null<Array<DataMeta>>, name:String, value:DataValue, at:Token, ?inRecord:String):Void {
		final range = dataMetaOf(meta, "range");
		if (range == null || range.args.length != 2) return;
		final lo = dataNumberOf(range.args[0]);
		final hi = dataNumberOf(range.args[1]);
		if (lo == null || hi == null) return;
		final values:Array<DataValue> = switch (value) {
			case DVArray(elements): elements;
			default: [value];
		};
		for (v in values) {
			final n = dataNumberOf(v);
			if (n != null && (n < lo || n > hi)) {
				final inWhat = inRecord != null ? " in a " + inRecord : "";
				errorAtLine(at.line, at.col, '$name is $n$inWhat, outside its @range($lo, $hi)');
			}
		}
	}

	function parseDataValueOfType(type:DataValueType, enums:Map<String, DataEnumDef>, records:Map<String, DataRecordDef>):DataValue {
		return switch (type) {
			case DVTInt: DVInt(parseInteger());
			case DVTFloat: DVFloat(parseFloat_());
			case DVTString:
				switch (peek()) {
					case TQuotedString(s): advance(); DVString(s);
					default: error('expected string value'); DVString("");
				}
			case DVTBool: DVBool(parseBool());
			case DVTColor: DVInt(parseDataColor());
			case DVTEnum(enumName):
				final valueStr = expectIdentifierOrString();
				validateEnumValue(enumName, valueStr, enums);
				DVEnumValue(enumName, valueStr);
			case DVTRecord(recordName):
				expect(TCurlyOpen);
				final recordDef = records.get(recordName);
				if (recordDef == null) { error('unknown record type "$recordName"'); return DVInt(0); }
				parseDataRecordValue(recordName, recordDef, enums, records);
			case DVTArray(elemType):
				expect(TBracketOpen);
				DVArray(parseDataArrayElements(elemType, enums, records));
			case DVTRef(recordName):
				// Checked when the whole block is read: the row may come later in the file.
				final at = peekToken();
				final id = parseDataId('ref $recordName');
				dataRefs.push({record: recordName, id: id, line: at.line, col: at.col});
				DVRef(recordName, id);
		};
	}

	/** An array's elements. `rowMeta`, for an array of records, takes each row's annotations
	 *  (`@by(claude) { … }`); a record with a key makes the array a table, whose ids are unique. */
	function parseDataArrayElements(elemType:DataValueType, enums:Map<String, DataEnumDef>,
			records:Map<String, DataRecordDef>, ?rowMeta:Array<Array<DataMeta>>):Array<DataValue> {
		var result:Array<DataValue> = [];
		final keyed:Null<DataRecordDef> = switch (elemType) {
			case DVTRecord(r):
				final def = records.get(r);
				def != null && def.key != null ? def : null;
			default: null;
		};
		final seen:Map<String, Bool> = new Map();
		while (!match(TBracketClosed)) {
			eatComma();
			if (match(TBracketClosed)) break;
			final at = peekToken();
			final meta = parseDataMetaList();
			if (meta.length > 0 && rowMeta == null)
				errorAtLine(at.line, at.col, 'annotations go before a row of a table of records: @by(claude) { … }');
			final rowAt = peekToken();
			final value = parseDataValueOfType(elemType, enums, records);
			if (rowMeta != null) rowMeta.push(meta);
			if (keyed != null) {
				final id = DataSchema.rowId(value, keyed);
				if (id != null) {
					if (seen.exists(id)) errorAtLine(rowAt.line, rowAt.col, '"$id" is the id of two rows of ' + keyed.name);
					seen.set(id, true);
				}
			}
			result.push(value);
		}
		return result;
	}

	/** Every ref names a row of a table of its record in this block, wherever in the block the row
	 *  is, and one row: an id that two tables of the record both have would leave the ref naming either. */
	function checkDataRefs(data:DataDef):Void {
		if (dataRefs.length == 0) return;
		// Each record's ids, and the tables holding a row of each
		final holders:Map<String, Map<String, Array<String>>> = new Map();
		for (field in data.fields) {
			final def = DataSchema.tableRecord(data, field);
			if (def == null) continue;
			var ids = holders.get(def.name);
			if (ids == null) {
				ids = new Map();
				holders.set(def.name, ids);
			}
			for (row in DataSchema.rowsOf(field)) {
				final id = DataSchema.rowId(row, def);
				if (id == null) continue;
				final tables = ids.get(id);
				if (tables == null) ids.set(id, [field.name]);
				else tables.push(field.name);
			}
		}
		for (ref in dataRefs) {
			final ids = holders.get(ref.record);
			final tables = ids == null ? null : ids.get(ref.id);
			if (ids == null)
				errorAtLine(ref.line, ref.col, 'ref ' + ref.record + ' "' + ref.id + '": this data block has no table of ' + ref.record + ' rows');
			else if (tables == null)
				errorAtLine(ref.line, ref.col, 'ref ' + ref.record + ' "' + ref.id + '": no ' + ref.record + ' row has that id');
			else if (tables.length > 1)
				errorAtLine(ref.line, ref.col,
					'ref ' + ref.record + ' "' + ref.id + '": ' + tables.join(" and ") + ' both have a row of that id, so the ref could name either; give one of them another id');
		}
		dataRefs = [];
	}

	/** `pick(` starts a pick; a record or an enum named pick is followed by `{`, `[` or a value. */
	function isDataPickAhead():Bool {
		return switch (peek()) {
			case TIdentifier(s) if (isKeyword(s, "pick")):
				tpos + 1 < tokens.length && Type.enumEq(tokens[tpos + 1].type, TOpen);
			default: false;
		};
	}

	/** `pick(all, weight: weight, draws: 3, repeats: no)` or `pick(loot, chance: chance, otherwise: nothing)`:
	 *  how a table is drawn from. `weight: tier.weight` reads the weight of the row a ref field links to. */
	function parseDataPick(name:String, line:Int):DataPickDef {
		advance(); // pick
		expect(TOpen);
		final over = expectIdentifierOrString();
		var by:Null<String> = null;
		var through:Null<String> = null;
		var chance = false;
		var draws = 1;
		var repeats = false;
		var otherwise:Null<String> = null;
		while (match(TComma)) {
			final option = expectIdentifierOrString();
			expect(TColon);
			switch (option.toLowerCase()) {
				case "weight" | "chance":
					if (by != null) error('pick $name goes by one column: weight: or chance:, once');
					chance = option.toLowerCase() == "chance";
					final column = expectIdentifierOrString();
					if (match(TDot)) {
						through = column;
						by = expectIdentifierOrString();
					} else
						by = column;
				case "draws":
					draws = parseInteger();
					if (draws < 1) error('pick $name: draws is how many rows one draw takes, 1 or more');
				case "repeats":
					repeats = parseBool();
				case "otherwise":
					otherwise = parseDataId('pick $name, otherwise');
				default:
					error('pick $name: unknown option "$option"; a pick takes weight: or chance:, draws:, repeats: and otherwise:');
			}
		}
		expect(TClosed);
		final column:String = by == null ? error('pick $name: say what it goes by, weight: <column> or chance: <column>') : by;
		if (otherwise != null && !chance) error('pick $name: otherwise is the row that takes what the chances leave, so it goes with chance:');
		final pick:DataPickDef = {name: name, over: over, by: column, chance: chance, draws: draws, repeats: repeats, line: line};
		if (through != null) pick.through = through;
		if (otherwise != null) pick.otherwise = otherwise;
		return pick;
	}

	/** A pick draws from a table of this block, by a number of its rows (or of the rows they link
	 *  to), and chances add up to 1 at most: what they leave is the otherwise row's, or nothing. */
	function checkDataPick(pick:DataPickDef, data:DataDef):Void {
		final fail = (msg:String) -> errorAtLine(pick.line, 1, 'pick ' + pick.name + ': $msg');
		final table = DataSchema.fieldNamed(data, pick.over);
		if (table == null) {
			fail('there is no field "' + pick.over + '" to draw from');
			return;
		}
		final def = DataSchema.tableRecord(data, table);
		if (def == null) {
			fail(pick.over + ' is not a table: a pick draws from an array of a record with a key');
			return;
		}
		// Whose rows hold the number: the table's own, or those a ref field links them to, in any table
		// of their record (a ref names a row of one of them).
		var holder:DataRecordDef = def;
		final linkedRows:Map<String, DataValue> = new Map();
		final through = pick.through;
		if (through != null) {
			final target = DataSchema.throughRecord(data, pick);
			final targetDef = target == null ? null : data.records.get(target);
			if (target == null || targetDef == null) {
				fail(def.name + ' has no ref field "$through" to read ' + pick.by + ' through');
				return;
			}
			holder = targetDef;
			final tables = DataSchema.tablesOf(data, target);
			if (tables.length == 0) {
				fail('this data block has no table of $target rows for $through to link to');
				return;
			}
			for (linked in tables)
				for (row in DataSchema.rowsOf(linked)) {
					final id = DataSchema.rowId(row, targetDef);
					if (id != null) linkedRows.set(id, row);
				}
		}
		var column:Null<DataRecordField> = null;
		for (f in holder.fields)
			if (f.name == pick.by) column = f;
		if (column == null) {
			fail(holder.name + ' has no field "' + pick.by + '"');
			return;
		}
		switch (column.type) {
			case DVTInt | DVTFloat:
			default:
				fail(holder.name + '.' + pick.by + ' is not a number, so it cannot be a ' + (pick.chance ? "chance" : "weight"));
		}
		final rows = DataSchema.rowsOf(table);
		final otherwise = pick.otherwise;
		if (otherwise != null) {
			var found = false;
			for (row in rows)
				if (DataSchema.rowId(row, def) == otherwise) found = true;
			if (!found) fail('otherwise "$otherwise" is not a row of ' + pick.over);
		}
		if (!pick.chance) return;
		// The chances besides otherwise add up to 1 at most.
		var sum = 0.0;
		for (row in rows) {
			if (otherwise != null && DataSchema.rowId(row, def) == otherwise) continue;
			var source:Null<DataValue> = row;
			if (through != null)
				source = switch (row) {
					case DVRecord(_, f):
						switch (f.get(through)) {
							case DVRef(_, id): linkedRows.get(id);
							default: null;
						}
					default: null;
				};
			final share = switch (source) {
				case DVRecord(_, f): dataNumberOf(f.get(pick.by));
				default: null;
			};
			if (share != null && share > 0) sum += share;
		}
		if (sum > 1 + 1e-9) fail('the chances add up to ' + (Math.round(sum * 1000) / 1000) + ', more than 1');
	}

	function validateEnumValue(enumName:String, value:String, enums:Map<String, DataEnumDef>):Void {
		final def = enums.get(enumName);
		if (def == null) { error('unknown enum type "$enumName"'); return; }
		if (!def.values.contains(value))
			error('invalid value "$value" for enum "$enumName", expected one of: ' + def.values.join(", "));
	}

	function parseDataArrayInferred(records:Map<String, DataRecordDef>):Array<DataValue> {
		var result:Array<DataValue> = [];
		while (!match(TBracketClosed)) {
			eatComma();
			if (match(TBracketClosed)) break;
			final scalar = parseDataScalar();
			if (scalar == null) error('expected value in array literal');
			else result.push(scalar);
		}
		return result;
	}

	/** `int`, `float`, `string`, `bool` or `color` before `[] [ … ]`: the type of a typed scalar array. */
	function scalarDataType(word:String):Null<DataValueType> {
		return if (isKeyword(word, "int")) DVTInt else if (isKeyword(word, "float")) DVTFloat else if (isKeyword(word, "string")) DVTString else
			if (isKeyword(word, "bool")) DVTBool else if (isKeyword(word, "color")) DVTColor else null;
	}

	/** A colour value of a data block, as a colour is written anywhere in a .manim. */
	function parseDataColor():Int {
		final color = tryParseColor();
		if (color == null)
			return error('expected a colour: #RRGGBB, #RGB, #RRGGBBAA, 0xAARRGGBB or a colour\'s name (white, gold, …)');
		return color;
	}

	static function dataTypeWord(type:DataValueType):String {
		return switch (type) {
			case DVTInt: "int";
			case DVTFloat: "float";
			case DVTString: "string";
			case DVTBool: "bool";
			case DVTColor: "color";
			default: Std.string(type);
		}
	}

	/** An untyped array's element type, from all its elements: an int among floats is a float (read as
	 *  one); any other mix is an error, and so is an empty one, which nothing types (`int[] []` does). */
	function inferredArrayType(fieldName:String, elements:Array<DataValue>, at:Token):DataValueType {
		if (elements.length == 0)
			errorAtLine(at.line, at.col, 'data field "$fieldName": an empty array needs its type: int[] [], float[] [], string[] [] or bool[] []');
		var type = inferDataValueType(elements[0]);
		for (e in elements) {
			final t = inferDataValueType(e);
			if (Type.enumEq(t, type))
				continue;
			if ((t == DVTInt && type == DVTFloat) || (t == DVTFloat && type == DVTInt)) {
				type = DVTFloat;
				continue;
			}
			errorAtLine(at.line, at.col, 'data field "$fieldName": a mixed array of ' + dataTypeWord(type) + ' and ' + dataTypeWord(t));
		}
		if (type == DVTFloat)
			for (i in 0...elements.length)
				switch (elements[i]) {
					case DVInt(v): elements[i] = DVFloat(v);
					default:
				}
		return type;
	}

	function inferDataValueType(value:DataValue):DataValueType {
		return switch (value) {
			case DVInt(_): DVTInt;
			case DVFloat(_): DVTFloat;
			case DVString(_): DVTString;
			case DVBool(_): DVTBool;
			case DVEnumValue(enumName, _): DVTEnum(enumName);
			case DVRecord(name, _): DVTRecord(name);
			case DVArray(elements): DVTArray(if (elements.length > 0) inferDataValueType(elements[0]) else DVTInt);
			case DVRef(recordName, _): DVTRef(recordName);
		};
	}

	// ===================== Optional Params (for filters) =====================

	function parseOptionalParams(defs:Array<OptionalParametersParsing>):Map<String, Dynamic> {
		var results:Map<String, Dynamic> = new Map();
		while (!match(TClosed)) {
			eatComma();
			if (match(TClosed)) break;
			final pname = expectIdentifierOrString();
			expect(TColon);
			var found = false;
			for (d in defs) {
				final defName = switch (d) {
					case ParseInteger(n) | ParseIntegerOrReference(n) | ParseFloat(n) |
						ParseFloatOrReference(n) | ParseBool(n) | ParseCustom(n, _) | ParseColor(n): n;
				};
				if (isKeyword(pname, defName)) {
					if (results.exists(defName)) error('named parameter "$defName" already defined');
					switch (d) {
						case ParseInteger(n):
							results.set(n, parseInteger());
						case ParseIntegerOrReference(n):
							results.set(n, parseIntegerOrReference());
						case ParseFloat(n):
							results.set(n, parseFloat_());
						case ParseFloatOrReference(n):
							results.set(n, parseFloatOrReference());
						case ParseBool(n):
							results.set(n, parseBool());
						case ParseCustom(n, parse):
							results.set(n, parse());
						case ParseColor(n):
							results.set(n, parseColorOrReference());
					}
					found = true;
					break;
				}
			}
			if (!found) error('unknown named parameter: $pname');
		}
		return results;
	}

	// ===================== Public API =====================

	public static function parseFile(content:String, sourceName:String, ?resourceLoader:Dynamic):MultiAnimResult {
		// Tokenize
		final lexer = new MacroLexer(content, sourceName);
		var tokens:Array<Token> = [];
		while (true) {
			final t = lexer.nextToken();
			tokens.push(t);
			if (Type.enumEq(t.type, TEof)) break;
		}

		// Parse
		final parser = new MacroManimParser(tokens, sourceName, resourceLoader, lexer.docComments);
		return parser.parse();
	}
}

/** Where a row of a tile map is written: the parse's own, for its errors. **/
private typedef TilemapRowAt = {
	var line:Int;
	var col:Int;
}
