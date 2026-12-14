package bh.test.examples;

import utest.Assert;
import bh.multianim.MultiAnimParser;
import bh.multianim.MultiAnimParser.MultiAnimResult;
import bh.multianim.MultiAnimParser.NodeType;
import bh.multianim.MultiAnimParser.ReferenceableValue;
import bh.multianim.MultiAnimParser.NodeConditionalValues;
import bh.multianim.MultiAnimParser.TransitionType;
import bh.multianim.MultiAnimParser.TransitionDirection;
import bh.multianim.MultiAnimParser.EasingType;
import bh.multianim.MultiAnimParser.FilterType;
import bh.multianim.MultiAnimParser.PixelOutlineModeDef;
import bh.multianim.MultiAnimParser.Node;
import bh.multianim.MultiAnimParser.ResolvedIndexParameters;
import bh.multianim.MultiAnimParser.DataValue;
import bh.test.BuilderTestBase;

/**
 * Non-visual tests that parse invalid .manim files and assert on parser errors.
 * These tests verify that the parser produces clear error messages for invalid syntax.
 */
class ParserErrorTest extends utest.Test {
	/**
	 * Helper: parse a .manim string and expect it to throw.
	 * Returns the error message string, or null if no error was thrown.
	 */
	static function parseExpectingError(manimSource:String):String {
		return doParse(manimSource, true);
	}

	/**
	 * Helper: parse raw .manim string without version header and expect it to throw.
	 */
	static function parseRawExpectingError(manimSource:String):String {
		return doParse(manimSource, false);
	}

	static function doParse(manimSource:String, addVersion:Bool):String {
		try {
			var source = addVersion ? 'version: 1.0\n$manimSource' : manimSource;
			var input = byte.ByteData.ofString(source);
			var loader = new bh.base.ResourceLoader.CachingResourceLoader();
			MultiAnimParser.parseFile(input, "test-input", loader);
			return null; // No error thrown
		} catch (e:InvalidSyntax) {
			return e.toString();
		} catch (e:Dynamic) {
			return Std.string(e);
		}
	}

	/**
	 * Helper: parse a .manim string and expect success (no error).
	 */
	static function parseExpectingSuccess(manimSource:String):Bool {
		try {
			var source = 'version: 1.0\n$manimSource';
			var input = byte.ByteData.ofString(source);
			var loader = new bh.base.ResourceLoader.CachingResourceLoader();
			MultiAnimParser.parseFile(input, "test-input", loader);
			return true;
		} catch (e:Dynamic) {
			trace('Unexpected parse error: $e');
			return false;
		}
	}

	/**
	 * Helper: parse a .manim string and return the parsed result for AST inspection.
	 */
	static function parseExpectingResult(manimSource:String):MultiAnimResult {
		try {
			var source = 'version: 1.0\n$manimSource';
			var input = byte.ByteData.ofString(source);
			var loader = new bh.base.ResourceLoader.CachingResourceLoader();
			return MultiAnimParser.parseFile(input, "test-input", loader);
		} catch (e:Dynamic) {
			trace('Unexpected parse error: $e');
			return null;
		}
	}

	// ===== @else / @default validation tests =====

	@Test
	public function testElseWithoutPrecedingSibling() {
		var error = parseExpectingError('
			#test programmable(mode:[on,off]=on) {
				@else bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(error, "Should throw error for @else without preceding sibling");
		Assert.isTrue(error.indexOf("@else/@default requires a preceding sibling") >= 0,
			'Error should mention preceding sibling requirement, got: $error');
	}

	@Test
	public function testDefaultWithoutPrecedingSibling() {
		var error = parseExpectingError('
			#test programmable(mode:[on,off]=on) {
				@default bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(error, "Should throw error for @default without preceding sibling");
		Assert.isTrue(error.indexOf("@else/@default requires a preceding sibling") >= 0,
			'Error should mention preceding sibling requirement, got: $error');
	}

	@Test
	public function testElseAfterUnconditionalSibling() {
		var error = parseExpectingError('
			#test programmable(mode:[on,off]=on) {
				bitmap(generated(color(10, 10, #f00))): 0,0
				@else bitmap(generated(color(10, 10, #f00))): 0,10
			}
		');
		Assert.notNull(error, "Should throw error for @else after unconditional sibling");
		Assert.isTrue(error.indexOf("previous sibling has no conditional") >= 0,
			'Error should mention previous sibling has no conditional, got: $error');
	}

	@Test
	public function testDefaultAfterUnconditionalSibling() {
		var error = parseExpectingError('
			#test programmable(mode:[on,off]=on) {
				bitmap(generated(color(10, 10, #f00))): 0,0
				@default bitmap(generated(color(10, 10, #f00))): 0,10
			}
		');
		Assert.notNull(error, "Should throw error for @default after unconditional sibling");
		Assert.isTrue(error.indexOf("previous sibling has no conditional") >= 0,
			'Error should mention previous sibling has no conditional, got: $error');
	}

	@Test
	public function testElseOnRootElement() {
		var error = parseExpectingError('
			#test programmable(mode:[on,off]=on) {
				@(mode=>on) bitmap(generated(color(10, 10, #f00))): 0,0
			}
			@else #test2 programmable() {
			}
		');
		Assert.notNull(error, "Should throw error for @else on root element");
		Assert.stringContains("root", error);
	}

	@Test
	public function testElseAfterBareElse() {
		var error = parseExpectingError('
			#test programmable(mode:[a,b,c]=a) {
				@(mode=>a) bitmap(generated(color(10, 10, #f00))): 0,0
				@else bitmap(generated(color(10, 10, #f00))): 0,10
				@else bitmap(generated(color(10, 10, #f00))): 0,20
			}
		');
		Assert.notNull(error, "Should throw error for @else after terminal (bare) @else");
		Assert.stringContains("cannot follow", error);
	}

	@Test
	public function testDefaultAfterBareElse() {
		var error = parseExpectingError('
			#test programmable(mode:[a,b,c]=a) {
				@(mode=>a) bitmap(generated(color(10, 10, #f00))): 0,0
				@else bitmap(generated(color(10, 10, #f00))): 0,10
				@default bitmap(generated(color(10, 10, #f00))): 0,20
			}
		');
		Assert.notNull(error, "Should throw error for @default after terminal (bare) @else");
		Assert.stringContains("cannot follow", error);
	}

	@Test
	public function testElseAfterDefault() {
		var error = parseExpectingError('
			#test programmable(mode:[a,b,c]=a) {
				@(mode=>a) bitmap(generated(color(10, 10, #f00))): 0,0
				@default bitmap(generated(color(10, 10, #f00))): 0,10
				@else bitmap(generated(color(10, 10, #f00))): 0,20
			}
		');
		Assert.notNull(error, "Should throw error for @else after @default");
		Assert.stringContains("cannot follow", error);
	}

	@Test
	public function testDefaultAfterDefault() {
		var error = parseExpectingError('
			#test programmable(mode:[a,b,c]=a) {
				@(mode=>a) bitmap(generated(color(10, 10, #f00))): 0,0
				@default bitmap(generated(color(10, 10, #f00))): 0,10
				@default bitmap(generated(color(10, 10, #f00))): 0,20
			}
		');
		Assert.notNull(error, "Should throw error for @default after @default");
		Assert.stringContains("cannot follow", error);
	}

	@Test
	public function testRepeatableLoopVarShadowsParameter() {
		var error = parseExpectingError("
			#test programmable(cost:0..5=3) {
				repeatable($cost, step($cost, dx:-12)) {
					pos: 0, 0
					bitmap(generated(color(10, 10, #f00)))
				}
			}
		");
		Assert.notNull(error, "Should throw when repeatable loop var matches a parameter");
		Assert.stringContains("shadows parameter", error);
		Assert.stringContains("cost", error);
	}

	@Test
	public function testRepeatable2dLoopVarShadowsParameter() {
		var error = parseExpectingError("
			#test programmable(col:int=0) {
				repeatable2d($col, $row, range(0, 3), range(0, 3)) {
					bitmap(generated(color(10, 10, #f00))): 0, 0
				}
			}
		");
		Assert.notNull(error, "Should throw when repeatable2d loop var matches a parameter");
		Assert.stringContains("shadows parameter", error);
	}

	@Test
	public function testRepeatable2dLoopVarsMustBeDistinct() {
		var error = parseExpectingError("
			#test programmable() {
				repeatable2d($i, $i, range(0, 3), range(0, 3)) {
					bitmap(generated(color(10, 10, #f00))): 0, 0
				}
			}
		");
		Assert.notNull(error, "Should throw when repeatable2d X and Y loop vars are identical");
		Assert.stringContains("distinct", error);
	}

	@Test
	public function testRepeatableIteratorOutputShadowsParameter() {
		var error = parseExpectingError("
			#test programmable(entry:string=\"x\", names:array=[a,b,c]) {
				repeatable($i, array($entry, $names)) {
					bitmap(generated(color(10, 10, #f00))): 0, 0
				}
			}
		");
		Assert.notNull(error, "Should throw when iterator value var matches a parameter");
		Assert.stringContains("shadows parameter", error);
	}

	@Test
	public function testRepeatableIteratorOutputCollidesWithLoopVar() {
		var error = parseExpectingError("
			#test programmable(names:array=[a,b,c]) {
				repeatable($i, array($i, $names)) {
					bitmap(generated(color(10, 10, #f00))): 0, 0
				}
			}
		");
		Assert.notNull(error, "Should throw when iterator output shares name with loop var");
		Assert.stringContains("collides", error);
	}

	@Test
	public function testValidElseAfterConditional() {
		var result = parseExpectingResult('
			#test programmable(mode:[on,off]=on) {
				@(mode=>on) bitmap(generated(color(10, 10, #f00))): 0,0
				@else bitmap(generated(color(10, 10, #f00))): 0,10
			}
		');
		Assert.notNull(result, "Valid @else after conditional should parse successfully");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		Assert.equals(2, node.children.length);
		Assert.isTrue(node.children[0].conditionals.match(Conditional(_, _)), "first child should have @() conditional");
		Assert.isTrue(node.children[1].conditionals.match(ConditionalElse(_)), "second child should have @else conditional");
	}

	@Test
	public function testValidElseIfChain() {
		var result = parseExpectingResult('
			#test programmable(level:uint=1) {
				@(level=>0) bitmap(generated(color(10, 10, #f00))): 0,0
				@else(level=>1) bitmap(generated(color(10, 10, #f00))): 0,10
				@else(level=>2) bitmap(generated(color(10, 10, #f00))): 0,20
				@else bitmap(generated(color(10, 10, #f00))): 0,30
			}
		');
		Assert.notNull(result, "Valid else-if chain should parse successfully");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		Assert.equals(4, node.children.length);
		Assert.isTrue(node.children[0].conditionals.match(Conditional(_, _)), "first should be @()");
		Assert.isTrue(node.children[1].conditionals.match(ConditionalElse(_)), "second should be @else()");
		Assert.isTrue(node.children[2].conditionals.match(ConditionalElse(_)), "third should be @else()");
		Assert.isTrue(node.children[3].conditionals.match(ConditionalElse(_)), "fourth should be @else");
	}

	@Test
	public function testValidDefaultAfterConditionals() {
		var result = parseExpectingResult('
			#test programmable(mode:[idle,hover,pressed,disabled]=idle) {
				@(mode=>idle) bitmap(generated(color(10, 10, #f00))): 0,0
				@(mode=>hover) bitmap(generated(color(10, 10, #f00))): 0,10
				@default bitmap(generated(color(10, 10, #f00))): 0,20
			}
		');
		Assert.notNull(result, "Valid @default after conditionals should parse successfully");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		Assert.equals(3, node.children.length);
		Assert.isTrue(node.children[2].conditionals.match(ConditionalDefault), "third child should be @default");
	}

	// ===== Conditional parameter validation tests =====

	@Test
	public function testConditionalWithUndefinedParameter() {
		var error = parseExpectingError('
			#test programmable(mode:[on,off]=on) {
				@(nonexistent=>on) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(error, "Should throw error for undefined conditional parameter");
		Assert.isTrue(error.indexOf("does not have definition") >= 0,
			'Error should mention missing parameter definition, got: $error');
	}

	@Test
	public function testConditionalWithDuplicateParameter() {
		var error = parseExpectingError('
			#test programmable(mode:[on,off]=on) {
				@(mode=>on, mode=>off) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(error, "Should throw error for duplicate conditional parameter");
		Assert.isTrue(error.indexOf("already defined") >= 0,
			'Error should mention parameter already defined, got: $error');
	}

	// ===== General syntax error tests =====

	@Test
	public function testEmptyProgrammable() {
		var success = parseExpectingSuccess('
			#test programmable() {
			}
		');
		Assert.isTrue(success, "Empty programmable should parse successfully");
	}

	@Test
	public function testUnclosedBrace() {
		var error = parseExpectingError('
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))): 0,0
		');
		Assert.notNull(error, "Should throw error for unclosed brace");
		Assert.stringContains("end of file", error);
	}

	@Test
	public function testMissingElementName() {
		var error = parseExpectingError('
			programmable() {
			}
		');
		Assert.notNull(error, "Should throw error for missing # element name");
		Assert.isTrue(error.indexOf("programmable requires a #name prefix") >= 0,
			'Error should mention missing #name prefix, got: $error');
	}

	@Test
	public function testDuplicateParameterName() {
		var error = parseExpectingError('
			#test programmable(mode:[on,off]=on, mode:[a,b]=a) {
			}
		');
		Assert.notNull(error, "Should throw error for duplicate parameter name");
		Assert.isTrue(error.indexOf("already defined") >= 0,
			'Error should mention parameter already defined, got: $error');
	}

	@Test
	public function testDoubleCommaInEnum() {
		var error = parseExpectingError('
			#test programmable(mode:[on,,off]=on) {
			}
		');
		Assert.notNull(error, "Should throw error for double comma in enum");
		Assert.isTrue(error.indexOf("double comma") >= 0,
			'Error should mention double comma, got: $error');
	}

	@Test
	public function testDuplicateEnumValue() {
		var error = parseExpectingError('
			#test programmable(mode:[on,off,on]=on) {
			}
		');
		Assert.notNull(error, "Should throw error for duplicate enum value");
		Assert.isTrue(error.indexOf("already defined") >= 0,
			'Error should mention value already defined, got: $error');
	}

	// ===== @() inline property tests =====

	@Test
	public function testAtSignWithoutContent() {
		var error = parseExpectingError('
			#test programmable(mode:[on,off]=on) {
				@ bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(error, "Should throw error for bare @ without conditional or inline property");
		Assert.stringContains("after @", error);
	}

	// ===== Nested conditional tests (valid) =====

	@Test
	public function testElseAfterElse() {
		var success = parseExpectingSuccess('
			#test programmable(mode:[a,b,c]=a) {
				@(mode=>a) bitmap(generated(color(10, 10, #f00))): 0,0
				@else(mode=>b) bitmap(generated(color(10, 10, #f00))): 0,10
				@else bitmap(generated(color(10, 10, #f00))): 0,20
			}
		');
		Assert.isTrue(success, "@else after @else should parse successfully");
	}

	@Test
	public function testDefaultAfterElse() {
		var success = parseExpectingSuccess('
			#test programmable(mode:[a,b,c]=a) {
				@(mode=>a) bitmap(generated(color(10, 10, #f00))): 0,0
				@else(mode=>b) bitmap(generated(color(10, 10, #f00))): 0,10
				@default bitmap(generated(color(10, 10, #f00))): 0,20
			}
		');
		Assert.isTrue(success, "@default after @else should parse successfully");
	}

	@Test
	public function testMultipleConditionalGroups() {
		var success = parseExpectingSuccess('
			#test programmable(mode:[on,off]=on, state:[a,b]=a) {
				@(mode=>on) bitmap(generated(color(10, 10, #f00))): 0,0
				@else bitmap(generated(color(10, 10, #f00))): 0,10
				@(state=>a) bitmap(generated(color(10, 10, #f00))): 0,20
				@else bitmap(generated(color(10, 10, #f00))): 0,30
			}
		');
		Assert.isTrue(success, "Multiple conditional groups should parse successfully");
	}

	// ===== Missing version declaration tests =====

	@Test
	public function testMissingVersionDeclaration() {
		var error = parseRawExpectingError('
			#test programmable() {
			}
		');
		Assert.notNull(error, "Should throw error for missing version declaration");
		Assert.isTrue(error.indexOf("Missing version declaration") >= 0,
			'Error should mention missing version declaration, got: $error');
		Assert.isTrue(error.indexOf("version: 1.0") >= 0,
			'Error should mention the required version syntax, got: $error');
	}

	// ===== Block comment tests =====

	@Test
	public function testBlockCommentInProgrammable() {
		var success = parseExpectingSuccess('
			/* This is a block comment */
			#test programmable() {
				/* comment inside programmable */
				bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.isTrue(success, "Block comments should be allowed in .manim files");
	}

	@Test
	public function testMultiLineBlockComment() {
		var success = parseExpectingSuccess('
			/*
			  Multi-line
			  block comment
			*/
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.isTrue(success, "Multi-line block comments should parse successfully");
	}

	@Test
	public function testBlockCommentWithStars() {
		var success = parseExpectingSuccess('
			/**
			 * Javadoc-style comment
			 * with stars
			 */
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.isTrue(success, "Block comments with extra stars should parse successfully");
	}

	// ===== Named filter parameter tests =====

	@Test
	public function testNamedFilterParamsOutline() {
		var success = parseExpectingSuccess('
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))) {
					filter: outline(size: 2, color: #ff0000)
					pos: 0,0
				}
			}
		');
		Assert.isTrue(success, "Named params for outline filter should parse successfully");
	}

	@Test
	public function testNamedFilterParamsBlur() {
		var success = parseExpectingSuccess('
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))) {
					filter: blur(radius: 2, gain: 1.5)
					pos: 0,0
				}
			}
		');
		Assert.isTrue(success, "Named params for blur filter should parse successfully");
	}

	@Test
	public function testNamedFilterParamsBlurWithQuality() {
		var success = parseExpectingSuccess('
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))) {
					filter: blur(radius: 2, gain: 1.5, quality: 2, linear: 1.0)
					pos: 0,0
				}
			}
		');
		Assert.isTrue(success, "Named params for blur filter with quality/linear should parse successfully");
	}

	@Test
	public function testNamedFilterParamsBrightness() {
		var success = parseExpectingSuccess('
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))) {
					filter: brightness(value: 1.5)
					pos: 0,0
				}
			}
		');
		Assert.isTrue(success, "Named params for brightness filter should parse successfully");
	}

	@Test
	public function testNamedFilterParamsSaturate() {
		var success = parseExpectingSuccess('
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))) {
					filter: saturate(value: 0.5)
					pos: 0,0
				}
			}
		');
		Assert.isTrue(success, "Named params for saturate filter should parse successfully");
	}

	@Test
	public function testPositionalFilterParamsStillWork() {
		var success = parseExpectingSuccess('
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))) {
					filter: outline(2, #ff0000)
					pos: 0,0
				}
				bitmap(generated(color(10, 10, #f00))) {
					filter: blur(2, 1.5)
					pos: 0,10
				}
				bitmap(generated(color(10, 10, #f00))) {
					filter: brightness(1.5)
					pos: 0,20
				}
				bitmap(generated(color(10, 10, #f00))) {
					filter: saturate(0.5)
					pos: 0,30
				}
			}
		');
		Assert.isTrue(success, "Positional filter params should still work");
	}

	@Test
	public function testNamedFilterDuplicateParam() {
		var error = parseExpectingError('
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))) {
					filter: blur(radius: 2, radius: 3)
					pos: 0,0
				}
			}
		');
		Assert.notNull(error, "Should throw error for duplicate named filter param");
		Assert.isTrue(error.indexOf("already defined") >= 0,
			'Error should mention param already defined, got: $error');
	}

	// ===== Symbolic conditional operator tests =====

	@Test
	public function testSymbolicGreaterEquals() {
		var success = parseExpectingSuccess('
			#test programmable(val:0..100=50) {
				@(val >= 30) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.isTrue(success, "@(val >= 30) should parse successfully");
	}

	@Test
	public function testSymbolicLessEquals() {
		var success = parseExpectingSuccess('
			#test programmable(val:0..100=50) {
				@(val <= 30) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.isTrue(success, "@(val <= 30) should parse successfully");
	}

	@Test
	public function testSymbolicGreaterThan() {
		var success = parseExpectingSuccess('
			#test programmable(val:0..100=50) {
				@(val > 30) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.isTrue(success, "@(val > 30) should parse successfully");
	}

	@Test
	public function testSymbolicLessThan() {
		var success = parseExpectingSuccess('
			#test programmable(val:0..100=50) {
				@(val < 30) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.isTrue(success, "@(val < 30) should parse successfully");
	}

	@Test
	public function testSymbolicNotEquals() {
		var success = parseExpectingSuccess('
			#test programmable(mode:[on,off]=on) {
				@(mode != off) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.isTrue(success, "@(mode != off) should parse successfully");
	}

	@Test
	public function testBareRangeAfterArrow() {
		var success = parseExpectingSuccess('
			#test programmable(val:0..100=50) {
				@(val => 10..30) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.isTrue(success, "@(val => 10..30) bare range should parse successfully");
	}

	@Test
	public function testNegativeValueSymbolic() {
		var success = parseExpectingSuccess('
			#test programmable(val:-50..150=50) {
				@(val <= -1) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.isTrue(success, "@(val <= -1) with negative should parse successfully");
	}

	@Test
	public function testNegativeBareRange() {
		var success = parseExpectingSuccess('
			#test programmable(val:-50..150=50) {
				@(val => -10..100) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.isTrue(success, "@(val => -10..100) negative bare range should parse successfully");
	}

	@Test
	public function testBackwardCompatGreaterThanOrEqual() {
		var success = parseExpectingSuccess('
			#test programmable(val:0..100=50) {
				@(val => greaterThanOrEqual 30) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.isTrue(success, "Old greaterThanOrEqual syntax should still work");
	}

	@Test
	public function testBackwardCompatLessThanOrEqual() {
		var success = parseExpectingSuccess('
			#test programmable(val:0..100=50) {
				@(val => lessThanOrEqual 30) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.isTrue(success, "Old lessThanOrEqual syntax should still work");
	}

	@Test
	public function testBackwardCompatBetween() {
		var success = parseExpectingSuccess('
			#test programmable(val:0..100=50) {
				@(val => between 10..30) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.isTrue(success, "Old between syntax should still work");
	}

	@Test
	public function testBackwardCompatNegateArrow() {
		var success = parseExpectingSuccess('
			#test programmable(mode:[on,off]=on) {
				@(mode => !off) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.isTrue(success, "Old @(param => !value) negate syntax should still work");
	}

	@Test
	public function testSymbolicWithCombinedConditions() {
		var success = parseExpectingSuccess('
			#test programmable(hp:0..100=50, mode:[attack,defend]=attack) {
				@(hp >= 30, mode => attack) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.isTrue(success, "Mixed symbolic and arrow conditions should parse successfully");
	}

	@Test
	public function testNotEqualsWithArray() {
		var success = parseExpectingSuccess('
			#test programmable(mode:[a,b,c,d]=a) {
				@(mode != [a, b]) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.isTrue(success, "@(mode != [a, b]) should parse successfully");
	}

	// ===== Data block validation tests =====

	@Test
	public function testDataRequiresName() {
		var error = parseExpectingError('data { maxLevel: 5 }');
		Assert.notNull(error, "Should throw error for data without #name");
		Assert.isTrue(error.indexOf("data requires a #name") >= 0,
			'Error should mention #name requirement, got: $error');
	}

	@Test
	public function testDataNotNested() {
		var error = parseExpectingError('
			#outer programmable() {
				#inner data { maxLevel: 5 }
			}
		');
		Assert.notNull(error, "Should throw error for nested data");
		Assert.isTrue(error.indexOf("data must be a root node") >= 0,
			'Error should mention root node requirement, got: $error');
	}

	@Test
	public function testDataDuplicateRecord() {
		var error = parseExpectingError('
			#test data {
				#tier record(name: string, cost: int)
				#tier record(name: string, dmg: float)
			}
		');
		Assert.notNull(error, "Should throw error for duplicate record");
		Assert.isTrue(error.indexOf("already defined") >= 0,
			'Error should mention "already defined", got: $error');
	}

	@Test
	public function testDataUnknownRecordType() {
		var error = parseExpectingError('
			#test data {
				#tier record(name: string, cost: int)
				value: unknown { name: "x", cost: 1 }
			}
		');
		Assert.notNull(error, "Should throw error for unknown record type");
		Assert.isTrue(error.indexOf('unknown record type') >= 0,
			'Error should mention "unknown record type", got: $error');
	}

	@Test
	public function testDataMissingRecordField() {
		var error = parseExpectingError('
			#test data {
				#tier record(name: string, cost: int)
				value: tier { name: "x" }
			}
		');
		Assert.notNull(error, "Should throw error for missing required field");
		Assert.isTrue(error.indexOf("missing required field") >= 0,
			'Error should mention "missing required field", got: $error');
	}

	@Test
	public function testDataUnknownFieldInRecord() {
		var error = parseExpectingError('
			#test data {
				#tier record(name: string, cost: int)
				value: tier { name: "x", cost: 5, unknown: 3 }
			}
		');
		Assert.notNull(error, "Should throw error for unknown field in record");
		Assert.isTrue(error.indexOf('unknown field') >= 0,
			'Error should mention "unknown field", got: $error');
	}

	@Test
	public function testDataDuplicateFieldInRecord() {
		var error = parseExpectingError('
			#test data {
				#tier record(name: string, cost: int)
				value: tier { name: "x", cost: 5, name: "y" }
			}
		');
		Assert.notNull(error, "Should throw error for duplicate field in record");
		Assert.isTrue(error.indexOf('duplicate field') >= 0,
			'Error should mention "duplicate field", got: $error');
	}

	@Test
	public function testDataParseSuccess() {
		var result = parseExpectingResult('
			#test data {
				maxLevel: 5
				name: "Warrior"
				costs: [10, 20, 40, 80]
			}
		');
		Assert.notNull(result, "Simple data block should parse successfully");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		Assert.isTrue(node.type.match(DATA(_)), "should be DATA node");
	}

	@Test
	public function testDataWithRecords() {
		var success = parseExpectingSuccess('
			#upgrades data {
				#tier record(name: string, cost: int, dmg: float)
				maxLevel: 5
				tiers: tier[] [
					{ name: "Bronze", cost: 10, dmg: 1.0 }
					{ name: "Silver", cost: 20, dmg: 1.5 }
				]
				defaultTier: tier { name: "None", cost: 0, dmg: 0.0 }
			}
		');
		Assert.isTrue(success, "Data block with records should parse successfully");
	}

	@Test
	public function testDataBoolAndFloat() {
		var success = parseExpectingSuccess('
			#config data {
				enabled: true
				speed: 3.5
				ratio: -0.5
				count: -10
			}
		');
		Assert.isTrue(success, "Data block with bools and floats should parse successfully");
	}

	@Test
	public function testDataOptionalField() {
		var success = parseExpectingSuccess('
			#test data {
				#tier record(name: string, cost: int, ?dmg: float)
				value: tier { name: "x", cost: 5 }
			}
		');
		Assert.isTrue(success, "Data block with optional field omitted should parse successfully");
	}

	@Test
	public function testDataOptionalFieldProvided() {
		var success = parseExpectingSuccess('
			#test data {
				#tier record(name: string, ?cost: int, ?dmg: float)
				value: tier { name: "x", cost: 5, dmg: 1.0 }
			}
		');
		Assert.isTrue(success, "Data block with optional fields provided should parse successfully");
	}

	@Test
	public function testDataRequiredFieldStillRequired() {
		var error = parseExpectingError('
			#test data {
				#tier record(name: string, cost: int, ?dmg: float)
				value: tier { cost: 5 }
			}
		');
		Assert.notNull(error, "Should throw error for missing required field");
		Assert.isTrue(error.indexOf("missing required field") >= 0,
			'Error should mention "missing required field", got: $error');
	}

	// ===== Data block enum tests =====

	@Test
	public function testDataEnumInvalidValue() {
		var error = parseExpectingError('
			#test data {
				#rarity enum(common, uncommon, rare)
				value: rarity unknown
			}
		');
		Assert.notNull(error, "Should throw error for invalid enum value");
		Assert.isTrue(error.indexOf('invalid value') >= 0,
			'Error should mention "invalid value", got: $error');
	}

	@Test
	public function testDataEnumDuplicateValue() {
		var error = parseExpectingError('
			#test data {
				#rarity enum(common, rare, common)
			}
		');
		Assert.notNull(error, "Should throw error for duplicate enum value");
		Assert.isTrue(error.indexOf('duplicate enum value') >= 0,
			'Error should mention "duplicate enum value", got: $error');
	}

	@Test
	public function testDataEnumRecordNameCollision() {
		var error = parseExpectingError('
			#test data {
				#tier enum(a, b, c)
				#tier record(name: string)
			}
		');
		Assert.notNull(error, "Should throw error for enum/record name collision");
		Assert.isTrue(error.indexOf('already defined') >= 0,
			'Error should mention "already defined", got: $error');
	}

	@Test
	public function testDataEnumDuplicateDefinition() {
		var error = parseExpectingError('
			#test data {
				#rarity enum(common, rare)
				#rarity enum(epic, legendary)
			}
		');
		Assert.notNull(error, "Should throw error for duplicate enum definition");
		Assert.isTrue(error.indexOf('already defined') >= 0,
			'Error should mention "already defined", got: $error');
	}

	@Test
	public function testDataEnumInvalidValueInRecord() {
		var error = parseExpectingError('
			#test data {
				#rarity enum(common, rare)
				#item record(name: string, rarity: rarity)
				sword: item { name: "Sword", rarity: epic }
			}
		');
		Assert.notNull(error, "Should throw error for invalid enum value in record");
		Assert.isTrue(error.indexOf('invalid value') >= 0,
			'Error should mention "invalid value", got: $error');
	}

	@Test
	public function testDataEnumInvalidValueInArray() {
		var error = parseExpectingError('
			#test data {
				#element enum(fire, water)
				elements: element[] [fire, earth]
			}
		');
		Assert.notNull(error, "Should throw error for invalid enum value in array");
		Assert.isTrue(error.indexOf('invalid value') >= 0,
			'Error should mention "invalid value", got: $error');
	}

	@Test
	public function testDataEnumForwardReference() {
		var error = parseExpectingError('
			#test data {
				#item record(name: string, rarity: rarity)
				#rarity enum(common, rare)
			}
		');
		Assert.notNull(error, "Forward-referenced type in data block should fail");
		Assert.stringContains("unknown type", error);
	}

	@Test
	public function testDataEnumParseSuccess() {
		var success = parseExpectingSuccess('
			#test data {
				#rarity enum(common, uncommon, rare)
				#element enum(fire, water, earth)
				#item record(name: string, rarity: rarity, ?element: element)
				defaultRarity: rarity common
				elements: element[] [fire, water]
				sword: item { name: "Sword", rarity: rare, element: fire }
				shield: item { name: "Shield", rarity: common }
			}
		');
		Assert.isTrue(success, "Data block with enums should parse successfully");
	}

	// ===== @final tests =====

	@Test
	public function testFinalBasicInteger() {
		var success = parseExpectingSuccess('
			#test programmable(x:uint=10) {
				@final doubled = $$x * 2
				bitmap(generated(color($$doubled, $$doubled, #f00))): 0, 0
			}
		');
		Assert.isTrue(success, "@final with integer expression should parse");
	}

	@Test
	public function testFinalChaining() {
		var success = parseExpectingSuccess('
			#test programmable(x:uint=10, y:uint=20) {
				@final cx = $$x + 5
				@final cy = $$y + 5
				@final offset = $$cx + $$cy
				bitmap(generated(color($$offset, $$offset, #f00))): 0, 0
			}
		');
		Assert.isTrue(success, "@final chaining (referencing other finals) should parse");
	}

	@Test
	public function testFinalWithString() {
		var success = parseExpectingSuccess('
			#test programmable(name:string="test") {
				@final label = "hello"
				bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		');
		Assert.isTrue(success, "@final with string value should parse");
	}

	@Test
	public function testFinalWithColor() {
		var success = parseExpectingSuccess('
			#test programmable() {
				@final bg = #FF0000
				bitmap(generated(color(10, 10, $$bg))): 0, 0
			}
		');
		Assert.isTrue(success, "@final with color value should parse");
	}

	@Test
	public function testFinalWithArray() {
		var success = parseExpectingSuccess('
			#test programmable(x:uint=5, y:uint=10) {
				@final coords = [$$x, $$y, 15]
				bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		');
		Assert.isTrue(success, "@final with array expression should parse");
	}

	@Test
	public function testFinalWithTernary() {
		var success = parseExpectingSuccess('
			#test programmable(big:bool=true) {
				@final size = ?($$big) 100 : 50
				bitmap(generated(color($$size, $$size, #f00))): 0, 0
			}
		');
		Assert.isTrue(success, "@final with ternary expression should parse");
	}

	@Test
	public function testFinalInsideFlow() {
		var success = parseExpectingSuccess('
			#test programmable(x:uint=5) {
				@final outer = $$x * 2
				flow() {
					@final inner = $$outer + 1
					bitmap(generated(color($$inner, $$inner, #f00))): 0, 0
				}
				bitmap(generated(color($$outer, $$outer, #00f))): 10, 10
			}
		');
		Assert.isTrue(success, "@final with nested scoping should parse");
	}

	@Test
	public function testFinalInsideRepeatable() {
		var success = parseExpectingSuccess('
			#test programmable() {
				repeatable($$i, step(3, dx: 20)) {
					@final pos = $$i * 30 + 5
					bitmap(generated(color(10, 10, #f00))): $$pos, 0
				}
			}
		');
		Assert.isTrue(success, "@final inside repeatable should parse");
	}

	// ===== String interpolation tests =====

	@Test
	public function testInterpolationSimpleRef() {
		// Note: double-quoted Haxe strings to avoid Haxe interpolating $name
		var success = parseExpectingSuccess("
			#test programmable(name:string=\"hi\") {
				text(dd, '${$name}', #ffffffff): 0, 0
			}
		");
		Assert.isTrue(success, "Simple string interpolation '${" + "$" + "param}' should parse");
	}

	@Test
	public function testInterpolationWithPrefix() {
		var success = parseExpectingSuccess("
			#test programmable(name:string=\"hi\") {
				text(dd, 'hello ${$name}', #ffffffff): 0, 0
			}
		");
		Assert.isTrue(success, "Interpolation with prefix text should parse");
	}

	@Test
	public function testInterpolationWithSuffix() {
		var success = parseExpectingSuccess("
			#test programmable(name:string=\"hi\") {
				text(dd, '${$name} world', #ffffffff): 0, 0
			}
		");
		Assert.isTrue(success, "Interpolation with suffix text should parse");
	}

	@Test
	public function testInterpolationWithPrefixAndSuffix() {
		var success = parseExpectingSuccess("
			#test programmable(name:string=\"hi\") {
				text(dd, 'hello ${$name} world', #ffffffff): 0, 0
			}
		");
		Assert.isTrue(success, "Interpolation with surrounding text should parse");
	}

	@Test
	public function testInterpolationMultiple() {
		var success = parseExpectingSuccess("
			#test programmable(a:uint=1, b:uint=2) {
				text(dd, '${$a} and ${$b}', #ffffffff): 0, 0
			}
		");
		Assert.isTrue(success, "Multiple interpolations in one string should parse");
	}

	@Test
	public function testInterpolationWithExpression() {
		var success = parseExpectingSuccess("
			#test programmable(x:uint=5) {
				text(dd, 'val=${$x * 2}', #ffffffff): 0, 0
			}
		");
		Assert.isTrue(success, "Interpolation with arithmetic expression should parse");
	}

	@Test
	public function testInterpolationAdjacentToText() {
		var success = parseExpectingSuccess("
			#test programmable(x:uint=5) {
				text(dd, 'count:${$x}items', #ffffffff): 0, 0
			}
		");
		Assert.isTrue(success, "Interpolation directly adjacent to text should parse");
	}

	@Test
	public function testInterpolationConsecutive() {
		var success = parseExpectingSuccess("
			#test programmable(a:uint=1, b:uint=2) {
				text(dd, '${$a}${$b}', #ffffffff): 0, 0
			}
		");
		Assert.isTrue(success, "Consecutive interpolations with no separator should parse");
	}

	@Test
	public function testSingleQuoteNoInterpolation() {
		var success = parseExpectingSuccess("
			#test programmable() {
				text(dd, 'plain text', #ffffffff): 0, 0
			}
		");
		Assert.isTrue(success, "Single-quoted string without interpolation should still work");
	}

	@Test
	public function testSingleQuoteDollarWithoutBrace() {
		var success = parseExpectingSuccess("
			#test programmable() {
				text(dd, '$5 price', #ffffffff): 0, 0
			}
		");
		Assert.isTrue(success, "Dollar sign not followed by { should be treated as literal text");
	}

	@Test
	public function testInterpolationInRepeatable() {
		var success = parseExpectingSuccess("
			#test programmable(count:uint=3) {
				repeatable($i, step($count, dx: 20)) {
					text(dd, 'item ${$i}', #ffffffff): 0, 0
				}
			}
		");
		Assert.isTrue(success, "Interpolation with loop variable in repeatable should parse");
	}

	@Test
	public function testInterpolationInRepeatable2d() {
		var success = parseExpectingSuccess("
			#test programmable(cols:uint=3, rows:uint=2) {
				repeatable2d($cx, $cy, step($cols, dx: 30), step($rows, dy: 20)) {
					text(dd, '${$cx}/${$cy}', #ffffffff): 0, 0
				}
			}
		");
		Assert.isTrue(success, "Interpolation in repeatable2d with loop variables should parse");
	}

	@Test
	public function testInterpolationMixedWithConcat() {
		var success = parseExpectingSuccess("
			#test programmable(name:string=\"hi\") {
				text(dd, \"prefix:\" + '${$name}', #ffffffff): 0, 0
			}
		");
		Assert.isTrue(success, "Interpolated string used with + concatenation should parse");
	}

	// ===== Bare identifier interpolation (${name} shorthand for ${$name}) =====
	// Note: Haxe double-quoted strings "" have NO interpolation, single-quoted '' do

	@Test
	public function testInterpolationBareIdentifier() {
		var success = parseExpectingSuccess("
			#test programmable(name:string=\"hi\") {
				text(dd, '${name}', #ffffffff): 0, 0
			}
		");
		Assert.isTrue(success, "Bare identifier in interpolation should be treated as reference");
	}

	@Test
	public function testInterpolationBareIdentifierWithPrefix() {
		var success = parseExpectingSuccess("
			#test programmable(name:string=\"hi\") {
				text(dd, 'hello ${name}', #ffffffff): 0, 0
			}
		");
		Assert.isTrue(success, "Bare identifier with prefix text should parse");
	}

	@Test
	public function testInterpolationBareArithmetic() {
		var success = parseExpectingSuccess("
			#test programmable(x:uint=5) {
				text(dd, 'val=${x * 2}', #ffffffff): 0, 0
			}
		");
		Assert.isTrue(success, "Bare identifier with arithmetic should parse");
	}

	@Test
	public function testInterpolationBareMultipleVars() {
		var success = parseExpectingSuccess("
			#test programmable(a:uint=1, b:uint=2) {
				text(dd, '${a} and ${b}', #ffffffff): 0, 0
			}
		");
		Assert.isTrue(success, "Multiple bare identifiers in interpolation should parse");
	}

	@Test
	public function testInterpolationBareExpression() {
		var success = parseExpectingSuccess("
			#test programmable(a:uint=1, b:uint=2) {
				text(dd, '${a + b}', #ffffffff): 0, 0
			}
		");
		Assert.isTrue(success, "Bare identifier expression in interpolation should parse");
	}

	@Test
	public function testInterpolationDivOperator() {
		var success = parseExpectingSuccess("
			#test programmable(value:uint=100) {
				text(dd, '${value div 10}', #ffffffff): 0, 0
			}
		");
		Assert.isTrue(success, "div operator inside string interpolation should parse");
	}

	@Test
	public function testInterpolationArithmeticAdd() {
		var success = parseExpectingSuccess("
			#test programmable(value:uint=77) {
				text(dd, '${value + 10}', #ffffffff): 0, 0
			}
		");
		Assert.isTrue(success, "Addition inside string interpolation should parse");
	}

	@Test
	public function testInterpolationWithSuffixText() {
		var success = parseExpectingSuccess("
			#test programmable(x:uint=5) {
				text(dd, 'prefix ${x + 1} suffix', #ffffffff): 0, 0
			}
		");
		Assert.isTrue(success, "Multi-token interpolation with prefix and suffix text should parse");
	}

	@Test
	public function testInterpolationErrorPositionNotLine1() {
		// Error inside interpolation should report the actual line, not line 1
		var error = parseExpectingError("
			#test programmable(x:uint=5) {
				bitmap(generated(color(10, 10, #ff0000))): 0, 0
				bitmap(generated(color(10, 10, #00ff00))): 0, 20
				text(dd, 'value: ${$oops}', #ffffffff): 0, 40
			}
		");
		Assert.notNull(error, "Should throw error for undefined variable in interpolation");
		// The error should NOT report line 1 (sub-lexer default) — it should report the actual line
		Assert.isFalse(error.indexOf("test-input:1:") >= 0,
			'Error position should not be line 1 (sub-lexer default), got: $error');
		Assert.isTrue(error.indexOf("test-input:") >= 0,
			'Error should contain a file:line reference, got: $error');
	}

	@Test
	public function testInterpolationBareMixedWithDollar() {
		var success = parseExpectingSuccess("
			#test programmable(a:uint=1, b:uint=2) {
				text(dd, '${a} and ${$b}', #ffffffff): 0, 0
			}
		");
		Assert.isTrue(success, "Mixing bare and dollar-prefixed refs should parse");
	}

	@Test
	public function testInterpolationBareWithDoubleQuotedString() {
		var success = parseExpectingSuccess("
			#test programmable(x:uint=5) {
				text(dd, 'prefix ${x + \"items\"}', #ffffffff): 0, 0
			}
		");
		Assert.isTrue(success, "Bare identifier with double-quoted string concat should parse");
	}

	@Test
	public function testInterpolationBareInRepeatable() {
		var success = parseExpectingSuccess("
			#test programmable(count:uint=3) {
				repeatable($i, step($count, dx: 20)) {
					text(dd, 'item ${i}', #ffffffff): 0, 0
				}
			}
		");
		Assert.isTrue(success, "Bare loop variable in interpolation should parse");
	}

	@Test
	public function testInterpolationBareInRepeatable2d() {
		var success = parseExpectingSuccess("
			#test programmable(cols:uint=3, rows:uint=2) {
				repeatable2d($cx, $cy, step($cols, dx: 30), step($rows, dy: 20)) {
					text(dd, '${cx}x${cy}', #ffffffff): 0, 0
				}
			}
		");
		Assert.isTrue(success, "Bare loop variables in repeatable2d interpolation should parse");
	}

	@Test
	public function testInterpolationBareUndefinedVar() {
		var error = parseExpectingError("
			#test programmable(x:uint=5) {
				text(dd, '${oops}', #ffffffff): 0, 0
			}
		");
		Assert.notNull(error, "Bare undefined variable in interpolation should throw error");
		Assert.isTrue(error.indexOf("unknown variable") >= 0,
			'Error should mention unknown variable, got: $error');
		Assert.isTrue(error.indexOf("oops") >= 0,
			'Error should name the bad variable, got: $error');
	}

	@Test
	public function testInterpolationBareCallbackPreserved() {
		var success = parseExpectingSuccess("
			#test programmable(x:uint=5) {
				text(dd, '${callback(\"test\")}', #ffffffff): 0, 0
			}
		");
		Assert.isTrue(success, "callback keyword inside interpolation should be preserved");
	}

	// ===== String interpolation error tests =====

	@Test
	public function testInterpolationUnclosedBrace() {
		var error = parseExpectingError("
			#test programmable(x:uint=5) {
				text(dd, 'hello ${$x', #ffffffff): 0, 0
			}
		");
		Assert.notNull(error, "Should throw error for unclosed interpolation");
		Assert.isTrue(error.indexOf("Unclosed string interpolation") >= 0,
			'Error should mention unclosed interpolation, got: $error');
	}

	@Test
	public function testInterpolationEmpty() {
		var error = parseExpectingError("
			#test programmable() {
				text(dd, 'hello ${}', #ffffffff): 0, 0
			}
		");
		Assert.notNull(error, "Should throw error for empty interpolation");
		Assert.isTrue(error.indexOf("Empty expression") >= 0,
			'Error should mention empty expression, got: $error');
	}

	@Test
	public function testInterpolationEmptyWhitespace() {
		var error = parseExpectingError("
			#test programmable() {
				text(dd, 'hello ${  }', #ffffffff): 0, 0
			}
		");
		Assert.notNull(error, "Should throw error for whitespace-only interpolation");
		Assert.isTrue(error.indexOf("Empty expression") >= 0,
			'Error should mention empty expression, got: $error');
	}

	@Test
	public function testInterpolationUnclosedString() {
		var error = parseExpectingError("
			#test programmable(x:uint=5) {
				text(dd, 'hello ${$x}
			}
		");
		Assert.notNull(error, "Should throw error for unterminated interpolated string");
		Assert.isTrue(error.indexOf("Unterminated string") >= 0,
			'Error should mention unterminated string, got: $error');
	}

	@Test
	public function testInterpolationUnclosedBraceMessage() {
		var error = parseExpectingError("
			#test programmable(x:uint=5) {
				text(dd, 'value: ${$x + 1', #ffffffff): 0, 0
			}
		");
		Assert.notNull(error, "Should throw error for unclosed interpolation with expression");
		Assert.isTrue(error.indexOf("expected }") >= 0,
			'Error should tell user to close with }, got: $error');
	}

	@Test
	public function testInterpolationNestedUnclosed() {
		// ${  with { inside but no matching }
		var error = parseExpectingError("
			#test programmable(x:uint=5) {
				text(dd, 'test ${$x + {1', #ffffffff): 0, 0
			}
		");
		Assert.notNull(error, "Should throw error for unclosed nested braces in interpolation");
		Assert.isTrue(error.indexOf("Unclosed string interpolation") >= 0,
			'Error should mention unclosed interpolation, got: $error');
	}

	// ===== Undefined variable reference tests =====

	@Test
	public function testUndefinedVarInText() {
		var error = parseExpectingError("
			#test programmable(x:uint=5) {
				text(dd, $nonexistent, #ffffffff): 0, 0
			}
		");
		Assert.notNull(error, "Should throw error for undefined variable in text");
		Assert.isTrue(error.indexOf("unknown variable") >= 0,
			'Error should mention unknown variable, got: $error');
		Assert.isTrue(error.indexOf("nonexistent") >= 0,
			'Error should name the bad variable, got: $error');
	}

	@Test
	public function testUndefinedVarShowsAvailable() {
		var error = parseExpectingError("
			#test programmable(hp:uint=100, mode:[a,b]=a) {
				text(dd, $typo, #ffffffff): 0, 0
			}
		");
		Assert.notNull(error, "Should throw error for undefined variable");
		Assert.isTrue(error.indexOf("hp") >= 0,
			'Error should list available variables including hp, got: $error');
		Assert.isTrue(error.indexOf("mode") >= 0,
			'Error should list available variables including mode, got: $error');
	}

	@Test
	public function testUndefinedVarInInterpolation() {
		var error = parseExpectingError("
			#test programmable(x:uint=5) {
				text(dd, 'value: ${$oops}', #ffffffff): 0, 0
			}
		");
		Assert.notNull(error, "Should throw error for undefined variable in interpolated string");
		Assert.isTrue(error.indexOf("unknown variable") >= 0,
			'Error should mention unknown variable, got: $error');
		Assert.isTrue(error.indexOf("oops") >= 0,
			'Error should name the bad variable, got: $error');
	}

	@Test
	public function testUndefinedVarInPosition() {
		var error = parseExpectingError("
			#test programmable(x:uint=5) {
				bitmap(generated(color(10, 10, #f00))): $missing, 0
			}
		");
		Assert.notNull(error, "Should throw error for undefined variable in position");
		Assert.isTrue(error.indexOf("unknown variable") >= 0,
			'Error should mention unknown variable, got: $error');
	}

	@Test
	public function testUndefinedVarInAlpha() {
		var error = parseExpectingError("
			#test programmable(x:uint=5) {
				@alpha($nope) bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		");
		Assert.notNull(error, "Should throw error for undefined variable in alpha");
		Assert.isTrue(error.indexOf("unknown variable") >= 0,
			'Error should mention unknown variable, got: $error');
	}

	@Test
	public function testDefinedParamIsValid() {
		var success = parseExpectingSuccess("
			#test programmable(x:uint=5, label:string=\"hi\") {
				text(dd, $label, #ffffffff): $x, 0
			}
		");
		Assert.isTrue(success, "Defined parameters should be valid references");
	}

	@Test
	public function testLoopVarIsValid() {
		var success = parseExpectingSuccess("
			#test programmable(count:uint=3) {
				repeatable($i, step($count, dx: 20)) {
					text(dd, $i, #ffffffff): 0, 0
				}
			}
		");
		Assert.isTrue(success, "Loop variable should be valid inside repeatable body");
	}

	@Test
	public function testLoopVarNotValidOutsideScope() {
		var error = parseExpectingError("
			#test programmable(count:uint=3) {
				repeatable($i, step($count, dx: 20)) {
					bitmap(generated(color(10, 10, #f00))): 0, 0
				}
				text(dd, $i, #ffffffff): 0, 50
			}
		");
		Assert.notNull(error, "Loop variable should not be valid outside repeatable body");
		Assert.isTrue(error.indexOf("unknown variable") >= 0,
			'Error should mention unknown variable, got: $error');
	}

	@Test
	public function testIteratorOutputVarIsValid() {
		var success = parseExpectingSuccess("
			#test programmable() {
				repeatable($index, tiles($bmp, \"crew2\", \"Arrow_dir0\")) {
					bitmap($bmp): $index * 40, 0;
				}
			}
		");
		Assert.isTrue(success, "Iterator output variable $bmp should be valid inside repeatable body");
	}

	@Test
	public function testFinalVarIsValid() {
		var success = parseExpectingSuccess('
			#test programmable(x:uint=10) {
				@final doubled = $$x * 2
				bitmap(generated(color($$doubled, $$doubled, #f00))): 0, 0
			}
		');
		Assert.isTrue(success, "@final variable should be valid as reference");
	}

	@Test
	public function testFinalVarNotValidBeforeDeclaration() {
		var error = parseExpectingError('
			#test programmable(x:uint=10) {
				bitmap(generated(color($$later, $$later, #f00))): 0, 0
				@final later = $$x * 2
			}
		');
		Assert.notNull(error, "@final variable should not be valid before its declaration");
		Assert.isTrue(error.indexOf("unknown variable") >= 0,
			'Error should mention unknown variable, got: $error');
	}

	@Test
	public function testRepeatable2dVarsValid() {
		var success = parseExpectingSuccess("
			#test programmable(cols:uint=3, rows:uint=2) {
				repeatable2d($cx, $cy, step($cols, dx: 30), step($rows, dy: 20)) {
					text(dd, '${$cx}/${$cy}', #ffffffff): 0, 0
				}
			}
		");
		Assert.isTrue(success, "Both 2d loop variables should be valid inside body");
	}

	@Test
	public function testRepeatable2dIteratorOutputVarIsValid() {
		var success = parseExpectingSuccess("
			#test programmable() {
				repeatable2d($x, $y, tiles($bmp, \"crew2\", \"Arrow_dir0\"), range(0, 3)) {
					bitmap($bmp): $x * 40, $y * 40;
				}
			}
		");
		Assert.isTrue(success, "Iterator output variable $bmp from X iterator should be valid inside repeatable2d body");
	}

	@Test
	public function testRepeatable2dIteratorOutputVarFromYIsValid() {
		var success = parseExpectingSuccess("
			#test programmable(items:array=[a,b,c]) {
				repeatable2d($x, $y, range(0, 3), array($val, $items)) {
					text(dd, $val, #ffffffff): $x * 40, $y * 20;
				}
			}
		");
		Assert.isTrue(success, "Iterator output variable $val from Y array iterator should be valid inside repeatable2d body");
	}

	@Test
	public function testNestedRepeatableScope() {
		var success = parseExpectingSuccess("
			#test programmable(n:uint=3) {
				repeatable($i, step($n, dx: 40)) {
					repeatable($j, step($n, dy: 20)) {
						text(dd, $i, #ffffffff): 0, 0
						text(dd, $j, #ffffffff): 10, 0
					}
				}
			}
		");
		Assert.isTrue(success, "Outer loop variable should be accessible in inner repeatable");
	}

	@Test
	public function testNonProgrammableNoValidation() {
		// Data blocks and other non-programmable types should not trigger validation
		var success = parseExpectingSuccess('
			#test data {
				maxLevel: 5
			}
		');
		Assert.isTrue(success, "Non-programmable blocks should parse without variable validation");
	}

	@Test
	public function testNameWithoutIndexInsideRepeatable() {
		var error = parseExpectingError("
			#test programmable(n:uint=3) {
				repeatable($i, step($n, dx: 40)) {
					#label text(f3x5, $i, #ffffffff): 0, 0
				}
			}
		");
		Assert.notNull(error, "Should throw error for #name without [$i] inside repeatable");
		Assert.isTrue(error.indexOf("requires indexed form") >= 0,
			'Error should mention indexed form, got: $error');
	}

	@Test
	public function testNameWithoutIndexInsideNestedRepeatable() {
		var error = parseExpectingError("
			#test programmable(n:uint=3) {
				repeatable($i, step($n, dx: 40)) {
					repeatable($j, step($n, dy: 20)) {
						#icon bitmap(generated(color(10, 10, #ff0000))): 0, 0
					}
				}
			}
		");
		Assert.notNull(error, "Should throw error for #name without index in nested repeatable");
		Assert.isTrue(error.indexOf("requires indexed form") >= 0,
			'Error should mention indexed form, got: $error');
	}

	@Test
	public function testIndexedNameInsideRepeatableIsValid() {
		var success = parseExpectingSuccess("
			#test programmable(n:uint=3) {
				repeatable($i, step($n, dx: 40)) {
					#label[$i] text(f3x5, $i, #ffffffff): 0, 0
				}
			}
		");
		Assert.isTrue(success, "#name[$i] inside repeatable should be valid");
	}

	@Test
	public function testNameOutsideRepeatableIsValid() {
		var success = parseExpectingSuccess("
			#test programmable() {
				#header text(f3x5, \"hello\", #ffffffff): 0, 0
			}
		");
		Assert.isTrue(success, "#name outside repeatable should be valid");
	}

	// ===== Text maxWidth reference tests =====

	@Test
	public function testTextMaxWidthLiteral() {
		var success = parseExpectingSuccess('
			#test programmable() {
				text(dd, "hello", #ffffff, center, 100): 0, 0
			}
		');
		Assert.isTrue(success, "Text with literal maxWidth should parse successfully");
	}

	@Test
	public function testTextMaxWidthReference() {
		var success = parseExpectingSuccess("
			#test programmable(w:uint=40) {
				text(dd, \"hello\", #ffffff, center, $w): 0, 0
			}
		");
		Assert.isTrue(success, "Text with reference maxWidth should parse successfully");
	}

	@Test
	public function testTextMaxWidthExpression() {
		var success = parseExpectingSuccess("
			#test programmable(w:uint=40) {
				text(dd, \"hello\", #ffffff, center, $w * 2): 0, 0
			}
		");
		Assert.isTrue(success, "Text with expression maxWidth should parse successfully");
	}

	@Test
	public function testTextMaxWidthUndefinedRef() {
		var error = parseExpectingError("
			#test programmable(w:uint=40) {
				text(dd, \"hello\", #ffffff, center, $undefined): 0, 0
			}
		");
		Assert.notNull(error, "Should throw error for undefined reference in text maxWidth");
		Assert.isTrue(error.indexOf("unknown variable") >= 0,
			'Error should mention unknown variable, got: $error');
	}

	@Test
	public function testTextMaxWidthWithInterpolatedText() {
		var success = parseExpectingSuccess("
			#test programmable(w:uint=40) {
				text(dd, '${$w}', #ffffff, center, $w): 0, 0
			}
		");
		Assert.isTrue(success, "Text with interpolated text value and reference maxWidth should parse successfully");
	}

	@Test
	public function testTextMaxWidthGrid() {
		var success = parseExpectingSuccess('
			#test programmable() {
				text(dd, "hello", #ffffff, center, grid): 0, 0
			}
		');
		Assert.isTrue(success, "Text with grid maxWidth should still parse successfully");
	}

	// ===== Tile parameter type tests =====

	@Test
	public function testTileParameterTypeParsesSuccessfully() {
		var success = parseExpectingSuccess('
			#test programmable(icon:tile) {
				bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		');
		Assert.isTrue(success, "tile parameter type should parse successfully");
	}

	@Test
	public function testTileParameterCannotHaveDefault() {
		var error = parseExpectingError('
			#test programmable(icon:tile="something") {
				bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		');
		Assert.notNull(error, "Should throw error for tile parameter with default value");
		Assert.isTrue(error.indexOf("cannot have a default") >= 0,
			'Error should mention tile cannot have default, got: $error');
	}

	@Test
	public function testTileParameterWithBitmapRef() {
		var success = parseExpectingSuccess('
			#test programmable(icon:tile) {
				bitmap($$icon): 0, 0
			}
		');
		Assert.isTrue(success, "tile parameter used as bitmap source via $$ref should parse");
	}

	@Test
	public function testMultipleTileParameters() {
		var success = parseExpectingSuccess('
			#test programmable(icon:tile, bg:tile, mode:[a,b]=a) {
				bitmap($$icon): 0, 0
				bitmap($$bg): 30, 0
			}
		');
		Assert.isTrue(success, "Multiple tile parameters should parse successfully");
	}

	// ===== Coordinate system & property access syntax tests =====

	@Test
	public function testCtxReservedAsParameterName() {
		var error = parseExpectingError('
			#test programmable(ctx:uint=0) {
				bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		');
		Assert.notNull(error, "Should throw error for ctx as parameter name");
		Assert.stringContains("reserved", error);
	}

	@Test
	public function testGridPosParseSuccess() {
		var result = parseExpectingResult('
			#test programmable(n:uint=0) {
				grid: 20, 20
				bitmap(generated(color(10, 10, #f00))): $$grid.pos($$n, 0)
			}
		');
		Assert.notNull(result, "grid.pos() coordinate should parse");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		Assert.isTrue(node.type.match(PROGRAMMABLE(_, _, _)), "should be PROGRAMMABLE");
		Assert.equals(1, node.children.length);
		Assert.isTrue(node.children[0].type.match(BITMAP(_, _, _)), "child should be BITMAP");
	}

	@Test
	public function testGridPosWithOffsetParseSuccess() {
		var success = parseExpectingSuccess('
			#test programmable(n:uint=0) {
				grid: 20, 20
				bitmap(generated(color(10, 10, #f00))): $$grid.pos($$n, 0, 5, 3)
			}
		');
		Assert.isTrue(success, "grid.pos() with offset should parse");
	}

	@Test
	public function testGridPropertyWidthParseSuccess() {
		var success = parseExpectingSuccess('
			#test programmable(n:uint=0) {
				grid: 20, 15
				bitmap(generated(color($$grid.width, $$grid.height, #f00))): 0, 0
			}
		');
		Assert.isTrue(success, "grid.width/height properties should parse");
	}

	@Test
	public function testHexCubeParseSuccess() {
		var result = parseExpectingResult('
			#test programmable(n:uint=0) {
				hex: pointy(16, 16)
				bitmap(generated(color(10, 10, #f00))): $$hex.cube(0, 0, 0)
			}
		');
		Assert.notNull(result, "hex.cube() coordinate should parse");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		Assert.isTrue(node.type.match(PROGRAMMABLE(_, _, _)), "should be PROGRAMMABLE");
		Assert.equals(1, node.children.length);
		Assert.isTrue(node.children[0].type.match(BITMAP(_, _, _)), "child should be BITMAP");
	}

	@Test
	public function testHexCornerParseSuccess() {
		var success = parseExpectingSuccess('
			#test programmable(n:uint=0) {
				hex: pointy(16, 16)
				bitmap(generated(color(10, 10, #f00))): $$hex.corner($$n, 1.0)
			}
		');
		Assert.isTrue(success, "hex.corner() coordinate should parse");
	}

	@Test
	public function testHexEdgeParseSuccess() {
		var success = parseExpectingSuccess('
			#test programmable(n:uint=0) {
				hex: pointy(16, 16)
				bitmap(generated(color(10, 10, #f00))): $$hex.edge($$n, 0.5)
			}
		');
		Assert.isTrue(success, "hex.edge() coordinate should parse");
	}

	@Test
	public function testHexOffsetParseSuccess() {
		var success = parseExpectingSuccess('
			#test programmable(n:uint=0) {
				hex: pointy(16, 16)
				bitmap(generated(color(10, 10, #f00))): $$hex.offset($$n, 0, even)
			}
		');
		Assert.isTrue(success, "hex.offset() coordinate should parse");
	}

	@Test
	public function testHexDoubledParseSuccess() {
		var success = parseExpectingSuccess('
			#test programmable(n:uint=0) {
				hex: pointy(16, 16)
				bitmap(generated(color(10, 10, #f00))): $$hex.doubled($$n, 0)
			}
		');
		Assert.isTrue(success, "hex.doubled() coordinate should parse");
	}

	@Test
	public function testHexPixelParseSuccess() {
		var success = parseExpectingSuccess('
			#test programmable(n:uint=0) {
				hex: pointy(16, 16)
				bitmap(generated(color(10, 10, #f00))): $$hex.pixel(100, 200)
			}
		');
		Assert.isTrue(success, "hex.pixel() coordinate should parse");
	}

	@Test
	public function testHexWidthHeightParseSuccess() {
		var success = parseExpectingSuccess('
			#test programmable() {
				hex: pointy(16, 16)
				bitmap(generated(color($$hex.width, $$hex.height, #f00))): 0, 0
			}
		');
		Assert.isTrue(success, "hex.width/height properties should parse");
	}

	@Test
	public function testNamedGridSystemParseSuccess() {
		var success = parseExpectingSuccess('
			#test programmable(n:uint=0) {
				grid: #small 10, 10
				grid: #big 40, 40
				bitmap(generated(color(10, 10, #f00))): $$small.pos($$n, 0)
				bitmap(generated(color(10, 10, #00f))): $$big.pos($$n, 0)
			}
		');
		Assert.isTrue(success, "Named grid coordinate systems should parse");
	}

	@Test
	public function testNamedHexSystemParseSuccess() {
		var success = parseExpectingSuccess('
			#test programmable(n:uint=0) {
				hex: #myHex pointy(16, 16)
				bitmap(generated(color(10, 10, #f00))): $$myHex.cube(0, 0, 0)
			}
		');
		Assert.isTrue(success, "Named hex coordinate system should parse");
	}

	@Test
	public function testMixedNamedSystemsParseSuccess() {
		var success = parseExpectingSuccess('
			#test programmable(n:uint=0) {
				grid: #g 20, 20
				hex: #h flat(12, 12)
				bitmap(generated(color(10, 10, #f00))): $$g.pos($$n, 0)
				bitmap(generated(color(10, 10, #00f))): $$h.cube(0, 0, 0)
			}
		');
		Assert.isTrue(success, "Mixed named grid+hex systems should parse");
	}

	@Test
	public function testCoordinateXYExtractionParseSuccess() {
		var success = parseExpectingSuccess('
			#test programmable(n:uint=0) {
				grid: 20, 15
				bitmap(generated(color($$grid.pos($$n, 0).x, $$grid.pos($$n, 0).y, #f00))): 0, 0
			}
		');
		Assert.isTrue(success, "Coordinate .x/.y extraction should parse");
	}

	@Test
	public function testHexCornerXYExtractionParseSuccess() {
		var success = parseExpectingSuccess('
			#test programmable(n:uint=0) {
				hex: pointy(16, 16)
				bitmap(generated(color($$hex.corner($$n, 1.0).x, $$hex.corner($$n, 1.0).y, #f00))): 0, 0
			}
		');
		Assert.isTrue(success, "Hex corner .x/.y extraction should parse");
	}

	@Test
	public function testCtxWidthHeightParseSuccess() {
		var success = parseExpectingSuccess('
			#test programmable() {
				bitmap(generated(color($$ctx.width, $$ctx.height, #f00))): 0, 0
			}
		');
		Assert.isTrue(success, "ctx.width/height properties should parse");
	}

	@Test
	public function testCtxRandomParseSuccess() {
		var success = parseExpectingSuccess('
			#test programmable() {
				bitmap(generated(color($$ctx.random(5, 20), 10, #f00))): 0, 0
			}
		');
		Assert.isTrue(success, "ctx.random() method should parse");
	}

	@Test
	public function testHexOffsetOddParseSuccess() {
		var success = parseExpectingSuccess('
			#test programmable(n:uint=0) {
				hex: flat(16, 16)
				bitmap(generated(color(10, 10, #f00))): $$hex.offset($$n, 0, odd)
			}
		');
		Assert.isTrue(success, "hex.offset() with odd parity should parse");
	}

	@Test
	public function testGridPosXYInExpressionValue() {
		// .x/.y extraction used in expression context (bitmap dimensions), not as position
		var success = parseExpectingSuccess('
			#test programmable(n:uint=0) {
				grid: 20, 15
				bitmap(generated(color($$grid.pos($$n, 0).x + 5, $$grid.pos($$n, 0).y + 3, #f00))): 0, 0
			}
		');
		Assert.isTrue(success, "grid.pos().x/y as expression values should parse");
	}

	// ===== Settings: dotted key parsing =====

	@Test
	public function testSettingsDottedKeyParses() {
		var success = parseExpectingSuccess('
			#test programmable() {
				placeholder(generated(cross(10, 10, white)), builderParameter("x")) {
					settings {
						item.fontColor: int => 0xff0000,
						scrollbar.thickness: int => 6
					}
				}
			}
		');
		Assert.isTrue(success, "Dotted setting keys should parse successfully");
	}

	@Test
	public function testSettingsDottedKeyWithStringType() {
		var success = parseExpectingSuccess('
			#test programmable() {
				placeholder(generated(cross(10, 10, white)), builderParameter("x")) {
					settings {
						item.font: string => "dd",
						panel.mode => "custom"
					}
				}
			}
		');
		Assert.isTrue(success, "Dotted setting keys with string type should parse");
	}

	@Test
	public function testSettingsMixedDottedAndPlain() {
		var success = parseExpectingSuccess('
			#test programmable() {
				placeholder(generated(cross(10, 10, white)), builderParameter("x")) {
					settings {
						buildName => "myBtn",
						width: int => 300,
						item.fontColor: int => 0xff0000
					}
				}
			}
		');
		Assert.isTrue(success, "Mixed dotted and plain setting keys should parse");
	}

	// ===== Layout align tests =====

	@Test
	public function testLayoutAlignCenterX() {
		var success = parseExpectingSuccess("
			layouts {
				#pos point: 100, 50 align: centerX
			}
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))): layout(pos)
			}
		");
		Assert.isTrue(success, "Layout align: centerX should parse");
	}

	@Test
	public function testLayoutAlignRightBottom() {
		var success = parseExpectingSuccess("
			layouts {
				#pos point: 10, 10 align: right, bottom
			}
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))): layout(pos)
			}
		");
		Assert.isTrue(success, "Layout align: right, bottom should parse");
	}

	@Test
	public function testLayoutAlignCenter() {
		var success = parseExpectingSuccess("
			layouts {
				#pos point: 0, 0 align: center
			}
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))): layout(pos)
			}
		");
		Assert.isTrue(success, "Layout align: center should parse");
	}

	@Test
	public function testLayoutAlignCenterY() {
		var success = parseExpectingSuccess("
			layouts {
				#pos point: 50, 0 align: centerY
			}
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))): layout(pos)
			}
		");
		Assert.isTrue(success, "Layout align: centerY should parse");
	}

	@Test
	public function testLayoutAlignOnCells() {
		var success = parseExpectingSuccess("
			layouts {
				#grid cells(cols: 3, rows: 2, cellWidth: 50, cellHeight: 50) align: right, bottom
			}
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))): layout(grid, 0)
			}
		");
		Assert.isTrue(success, "Layout align on cells should parse");
	}

	@Test
	public function testLayoutAlignOnSequence() {
		var success = parseExpectingSuccess("
			layouts {
				grid: 32, 32 {
					#slots sequence($i: 0..5) point: $i * 32, 0 align: centerX
				}
			}
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))): layout(slots, 0)
			}
		");
		Assert.isTrue(success, "Layout align on sequence should parse");
	}

	@Test
	public function testLayoutAlignOnList() {
		var success = parseExpectingSuccess("
			layouts {
				#pts list {
					point: 10, 10
					point: 20, 20
				} align: bottom
			}
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))): layout(pts, 0)
			}
		");
		Assert.isTrue(success, "Layout align on list should parse");
	}

	@Test
	public function testLayoutAlignNoAlign() {
		var success = parseExpectingSuccess("
			layouts {
				#pos point: 100, 50
			}
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))): layout(pos)
			}
		");
		Assert.isTrue(success, "Layout without align should parse");
	}

	@Test
	public function testLayoutAlignDuplicateX() {
		var error = parseExpectingError("
			layouts {
				#pos point: 10, 10 align: right, centerX
			}
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))): layout(pos)
			}
		");
		Assert.notNull(error, "Should throw error for duplicate X alignment");
		Assert.isTrue(error.indexOf("duplicate X alignment") >= 0,
			'Error should mention duplicate X alignment, got: $error');
	}

	@Test
	public function testLayoutAlignDuplicateY() {
		var error = parseExpectingError("
			layouts {
				#pos point: 10, 10 align: bottom, centerY
			}
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))): layout(pos)
			}
		");
		Assert.notNull(error, "Should throw error for duplicate Y alignment");
		Assert.isTrue(error.indexOf("duplicate Y alignment") >= 0,
			'Error should mention duplicate Y alignment, got: $error');
	}

	@Test
	public function testLayoutAlignCenterCombined() {
		var error = parseExpectingError("
			layouts {
				#pos point: 10, 10 align: center, right
			}
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))): layout(pos)
			}
		");
		Assert.notNull(error, "Should throw error for center combined with other values");
		Assert.isTrue(error.indexOf("center cannot be combined") >= 0,
			'Error should mention center cannot be combined, got: $error');
	}

	@Test
	public function testLayoutAlignCenterAfterOther() {
		var error = parseExpectingError("
			layouts {
				#pos point: 10, 10 align: right, center
			}
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))): layout(pos)
			}
		");
		Assert.notNull(error, "Should throw error for center after other align value");
		Assert.isTrue(error.indexOf("center cannot be combined") >= 0,
			'Error should mention center cannot be combined, got: $error');
	}

	// ===== .offset(x, y) suffix tests =====

	@Test
	public function testOffsetOnLayout() {
		var success = parseExpectingSuccess("
			layouts {
				#pos point: 10, 10
			}
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))): layout(pos).offset(5, 10)
			}
		");
		Assert.isTrue(success, "layout().offset() should parse successfully");
	}

	@Test
	public function testOffsetOnGridPos() {
		var success = parseExpectingSuccess("
			#test programmable() {
				grid: 32, 32
				bitmap(generated(color(10, 10, #f00))): " + "$" + "grid.pos(1, 2).offset(3, 4)
			}
		");
		Assert.isTrue(success, "grid.pos().offset() should parse successfully");
	}

	@Test
	public function testOffsetOnHexCell() {
		var success = parseExpectingSuccess("
			#test programmable() {
				hex: pointy(16, 16)
				bitmap(generated(color(10, 10, #f00))): " + "$" + "hex.cube(0, 3, -3).offset(0, 0)
				bitmap(generated(color(10, 10, #f00))): " + "$" + "hex.offset(1, 2, odd).offset(1, 1)
			}
		");
		Assert.isTrue(success, "hex cell coordinates should take the .offset(x, y) suffix");
	}


	@Test
	public function testOffsetInvalidSuffix() {
		var error = parseExpectingError("
			layouts {
				#pos point: 10, 10
			}
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))): layout(pos).foo(1, 2)
			}
		");
		Assert.notNull(error, "Should throw error for unknown coordinate suffix");
		Assert.isTrue(error.indexOf("Unknown coordinate suffix") >= 0,
			'Error should mention unknown coordinate suffix, got: $error');
	}

	// ===== @(condition) #name — name after conditional =====

	@Test
	public function testConditionalBeforeNameParseSuccess() {
		var success = parseExpectingSuccess("
			#test programmable(mode:[on,off]=on) {
				@(mode=>on) #myElement bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		");
		Assert.isTrue(success, "@(condition) #name element should parse");
	}

	@Test
	public function testConditionalBeforeNameWithUpdatable() {
		var success = parseExpectingSuccess("
			#test programmable(mode:[on,off]=on) {
				@(mode=>on) #myElement(updatable) bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		");
		Assert.isTrue(success, "@(condition) #name(updatable) element should parse");
	}

	@Test
	public function testConditionalBeforeNameWithIndex() {
		var success = parseExpectingSuccess("
			#test programmable(mode:[on,off]=on, count:uint=3) {
				repeatable($i, step($count, dx: 20)) {
					@(mode=>on) #myElement[$i] bitmap(generated(color(10, 10, #f00))): 0, 0
				}
			}
		");
		Assert.isTrue(success, "@(condition) #name[$i] element should parse");
	}

	@Test
	public function testElseBeforeNameParseSuccess() {
		var success = parseExpectingSuccess("
			#test programmable(mode:[on,off]=on) {
				@(mode=>on) bitmap(generated(color(10, 10, #f00))): 0, 0
				@else #fallback bitmap(generated(color(10, 10, #00f))): 0, 0
			}
		");
		Assert.isTrue(success, "@else #name element should parse");
	}

	@Test
	public function testDefaultBeforeNameParseSuccess() {
		var success = parseExpectingSuccess("
			#test programmable(mode:[on,off,other]=on) {
				@(mode=>on) bitmap(generated(color(10, 10, #f00))): 0, 0
				@default #fallback bitmap(generated(color(10, 10, #00f))): 0, 0
			}
		");
		Assert.isTrue(success, "@default #name element should parse");
	}

	@Test
	public function testConditionalBeforeNameWithAlphaScale() {
		var success = parseExpectingSuccess("
			#test programmable(mode:[on,off]=on) {
				@(mode=>on) @alpha(0.5) @scale(2) #myElement bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		");
		Assert.isTrue(success, "@(condition) @alpha @scale #name element should parse");
	}

	// ===== @rotate parsing tests =====

	@Test
	public function testRotateInlinePrefix() {
		var success = parseExpectingSuccess("
			#test programmable() {
				@rotate(45) bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		");
		Assert.isTrue(success, "@rotate(45) should parse");
	}

	@Test
	public function testRotateWithDegSuffix() {
		var success = parseExpectingSuccess("
			#test programmable() {
				@rotate(90deg) bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		");
		Assert.isTrue(success, "@rotate(90deg) should parse");
	}

	@Test
	public function testRotatePropertySyntax() {
		var success = parseExpectingSuccess("
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))) {
					rotate: 45deg
					pos: 0, 0
				}
			}
		");
		Assert.isTrue(success, "rotate: 45deg property syntax should parse");
	}

	@Test
	public function testRotateCombinedWithAlphaScale() {
		var success = parseExpectingSuccess("
			#test programmable(mode:[on,off]=on) {
				@(mode=>on) @alpha(0.5) @scale(2) @rotate(90deg) #myElement bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		");
		Assert.isTrue(success, "@(condition) @alpha @scale @rotate #name element should parse");
	}

	@Test
	public function testRotateWithDirectionConstant() {
		var success = parseExpectingSuccess("
			#test programmable() {
				@rotate(down) bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		");
		Assert.isTrue(success, "@rotate(down) should parse");
	}

	// ===== Particles block error recovery tests =====

	@Test
	public function testParticlesUnexpectedTokenError() {
		var error = parseExpectingError('
			#test programmable() {
				#fx particles {
					count: 10
					[invalid]
				}
			}
		');
		Assert.notNull(error, "Should throw error for unexpected token in particles block");
		Assert.isTrue(error.indexOf("unexpected token") >= 0,
			'Error should mention unexpected token, got: $error');
	}

	@Test
	public function testParticlesValidBasicBlock() {
		var success = parseExpectingSuccess('
			#test programmable() {
				#fx particles {
					count: 50
					maxLife: 2.0
					speed: 100
					emit: point(dist: 0, distRand: 0)
					tiles: generated(color(4, 4, #ff0000))
				}
			}
		');
		Assert.isTrue(success, "Basic particles block should parse successfully");
	}

	// ===== Flow unexpected token error test =====

	@Test
	public function testFlowUnexpectedTokenError() {
		var error = parseExpectingError('
			#test programmable() {
				flow([invalid]) {
				}
			}
		');
		Assert.notNull(error, "Should throw error for unexpected token in flow parameters");
		Assert.stringContains("unexpected token", error);
	}

	@Test
	public function testConditionalBeforeNameDuplicateNameError() {
		var error = parseExpectingError("
			#test programmable(mode:[on,off]=on) {
				#outer @(mode=>on) #inner bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		");
		Assert.notNull(error, "Should throw error when both #outer and #inner names provided");
		Assert.isTrue(error.indexOf("already has a name") >= 0,
			'Error should mention duplicate name, got: $error');
	}

	// ===== Particles renames: angle units =====

	@Test
	public function testParticlesAngleUnitDeg() {
		Assert.isTrue(parseExpectingSuccess("
			#test programmable() {
				point {
					pos: 0, 0
					particles {
						count: 10
						tiles: file(\"test.png\")
						gravityAngle: 90deg
						rotationSpeed: 45deg
						forwardAngle: 270deg
					}
				}
			}
		"), "Angle deg suffix should parse");
	}

	@Test
	public function testParticlesAngleUnitRad() {
		Assert.isTrue(parseExpectingSuccess("
			#test programmable() {
				point {
					pos: 0, 0
					particles {
						count: 10
						tiles: file(\"test.png\")
						gravityAngle: 1.57rad
					}
				}
			}
		"), "Angle rad suffix should parse");
	}

	@Test
	public function testParticlesAngleUnitTurn() {
		Assert.isTrue(parseExpectingSuccess("
			#test programmable() {
				point {
					pos: 0, 0
					particles {
						count: 10
						tiles: file(\"test.png\")
						gravityAngle: 0.25turn
					}
				}
			}
		"), "Angle turn suffix should parse");
	}

	@Test
	public function testParticlesDirectionConstants() {
		Assert.isTrue(parseExpectingSuccess("
			#test programmable() {
				point {
					pos: 0, 0
					particles {
						count: 10
						tiles: file(\"test.png\")
						gravityAngle: down
						forwardAngle: up
					}
				}
			}
		"), "Direction constants should parse");
	}

	@Test
	public function testParticlesDirectionWithOffset() {
		Assert.isTrue(parseExpectingSuccess("
			#test programmable() {
				point {
					pos: 0, 0
					particles {
						count: 10
						tiles: file(\"test.png\")
						gravityAngle: down + 10deg
					}
				}
			}
		"), "Direction with offset should parse");
	}

	// ===== Particles renames: property aliases =====

	@Test
	public function testParticlesAliases() {
		Assert.isTrue(parseExpectingSuccess("
			#test programmable() {
				point {
					pos: 0, 0
					particles {
						count: 10
						tiles: file(\"test.png\")
						lifeRand: 0.5
						sizeRand: 0.3
						speedRand: 0.2
						speedIncr: 5
						rotSpeed: 90
						rotSpeedRand: 10
						rotInitial: 45
						autoRotate: true
						delay: 0.1
						animRepeat: 2
					}
				}
			}
		"), "Property aliases should parse");
	}

	// ===== Particles renames: named emit parameters =====

	@Test
	public function testEmitNamedParams() {
		Assert.isTrue(parseExpectingSuccess("
			#test programmable() {
				point {
					pos: 0, 0
					particles {
						count: 10
						tiles: file(\"test.png\")
						emit: cone(dist: 50, distRand: 10, angle: right, angleSpread: 90deg)
					}
				}
			}
		"), "Named emit params should parse");
	}

	@Test
	public function testEmitBoxCenter() {
		Assert.isTrue(parseExpectingSuccess("
			#test programmable() {
				point {
					pos: 0, 0
					particles {
						count: 10
						tiles: file(\"test.png\")
						emit: box(w: 100, h: 100, center: true, angle: down, angleSpread: 45deg)
					}
				}
			}
		"), "Named emit box with center should parse");
	}

	// ===== Particles renames: bounds combined syntax =====

	@Test
	public function testBoundsCombined() {
		Assert.isTrue(parseExpectingSuccess("
			#test programmable() {
				point {
					pos: 0, 0
					particles {
						count: 10
						tiles: file(\"test.png\")
						bounds: kill, box(0, 0, 800, 600)
					}
				}
			}
		"), "Combined bounds syntax should parse");
	}

	@Test
	public function testBoundsCombinedNamed() {
		Assert.isTrue(parseExpectingSuccess("
			#test programmable() {
				point {
					pos: 0, 0
					particles {
						count: 10
						tiles: file(\"test.png\")
						bounds: bounce(0.6), box(x: -50, y: -50, w: 250, h: 250), line(0, 0, 100, 0)
					}
				}
			}
		"), "Combined bounds with named box and line should parse");
	}

	// ===== Particles renames: colorStops =====

	@Test
	public function testColorStops() {
		Assert.isTrue(parseExpectingSuccess("
			#test programmable() {
				point {
					pos: 0, 0
					particles {
						count: 10
						tiles: file(\"test.png\")
						colorStops: 0.0 #FF0000, 1.0 #0000FF
					}
				}
			}
		"), "Simple colorStops should parse");
	}

	@Test
	public function testColorStopsWithEasing() {
		Assert.isTrue(parseExpectingSuccess("
			#test programmable() {
				point {
					pos: 0, 0
					particles {
						count: 10
						tiles: file(\"test.png\")
						colorStops: 0.0 #FF4400, 0.5 #FFAA00 easeInQuad, 1.0 #FFFF88
					}
				}
			}
		"), "ColorStops with easing should parse");
	}

	// ===== Angle units in other contexts =====

	@Test
	public function testGraphicsArcAngleUnits() {
		Assert.isTrue(parseExpectingSuccess("
			#test programmable() {
				graphics(
					arc(#ff0000, filled, 50, 0deg, 90deg): 100, 100;
				): 0, 0
			}
		"), "Graphics arc with angle units should parse");
	}

	// ===== Graphics edge: rough, fringe =====

	@Test
	public function testGraphicsEdgeParsesOnEveryShape() {
		Assert.isTrue(parseExpectingSuccess("
			#test programmable(a:float=1, s:int=2) {
				graphics(
					rect(#ff0000, filled, 40, 20, edge: rough($a, 4, seed: $s)): 0, 0;
					roundrect(#ff0000, 2, 40, 20, 4, edge: fringe(3, 4)): 0, 0;
					circle(#ff0000, filled, 10, edge: rough(1, 3) fringe(2, 3, 9)): 0, 0;
					ellipse(#ff0000, filled, 10, 6, edge: fringe(2, 3) rough(1, 3)): 0, 0;
					arc(#ff0000, 2, 10, 0, 90, edge: rough(1, 3)): 0, 0;
					polygon(#ff0000, filled, 0, 0, 10, 0, 5, 8, edge: fringe(2, 3)): 0, 0;
					line(#ff0000, 1, 0, 0, 10, 0, edge: fringe(2, 3)): 0, 0
				): 0, 0
			}
		"), "edge: should parse on every shape");
	}

	@Test
	public function testGraphicsEdgeErrors() {
		function check(shape:String, expected:String, label:String) {
			final err = parseExpectingError("
				#test programmable() {
					graphics(" + shape + "): 0, 0
				}
			");
			Assert.notNull(err, label + ": should fail");
			if (err != null)
				Assert.isTrue(err.indexOf(expected) >= 0, label + ": expected '" + expected + "' in: " + err);
		}
		check("rect(#ff0000, filled, 40, 20, edge: )", "needs rough(amount, step) or fringe(length, step)", "empty edge");
		check("rect(#ff0000, filled, 40, 20, edge: rough(1, 3) rough(2, 3))", "rough is given twice", "rough twice");
		check("circle(#ff0000, filled, 10, edge: fringe(1, 3) fringe(2, 3))", "fringe is given twice", "fringe twice");
		check("rect(#ff0000, filled, 40, 20, edge: wobble(1, 3))", "edge: is rough(amount, step) or fringe(length, step)", "unknown style");
		check("rect(#ff0000, filled, 40, 20, edge: rough(1, 0))", "the step is pixels between points, above 0", "zero step");
		check("line(#ff0000, 1, 0, 0, 10, 0, edge: fringe(2, -1))", "the step is pixels between points, above 0", "negative step");
		check("rect(#ff0000, filled, 40, 20, 7)", "expected edge: or \")\"", "an extra argument");
	}

	@Test
	public function testDropShadowAngleUnit() {
		Assert.isTrue(parseExpectingSuccess("
			#test programmable() {
				bitmap(generated(color(50, 50, #ff0000))): 0, 0
				filter: dropShadow(distance: 5, angle: 45deg, color: #000000, alpha: 0.5)
			}
		"), "DropShadow with angle unit should parse");
	}

	// ==================== Named range syntax ====================

	@Test
	public function testNamedRangeInclusiveParsesOk() {
		Assert.isTrue(parseExpectingSuccess('
			#test programmable() {
				repeatable($$i, range(from: 0, to: 5)) {
					bitmap(generated(color(10, 10, #f00))): 0, 0
				}
			}
		'), "Named range with from/to should parse");
	}

	@Test
	public function testNamedRangeExclusiveParsesOk() {
		Assert.isTrue(parseExpectingSuccess('
			#test programmable() {
				repeatable($$i, range(from: 0, until: 5)) {
					bitmap(generated(color(10, 10, #f00))): 0, 0
				}
			}
		'), "Named range with from/until should parse");
	}

	@Test
	public function testNamedRangeWithStepParsesOk() {
		Assert.isTrue(parseExpectingSuccess('
			#test programmable() {
				repeatable($$i, range(from: 0, to: 10, step: 2)) {
					bitmap(generated(color(10, 10, #f00))): 0, 0
				}
			}
		'), "Named range with from/to/step should parse");
	}

	@Test
	public function testNamedRangeWithParamRefParsesOk() {
		Assert.isTrue(parseExpectingSuccess('
			#test programmable(n:uint=5) {
				repeatable($$i, range(from: 0, to: $$n)) {
					bitmap(generated(color(10, 10, #f00))): 0, 0
				}
			}
		'), "Named range with param reference should parse");
	}

	@Test
	public function testNamedRangeInvalidEndKeyword() {
		final err = parseExpectingError('
			#test programmable() {
				repeatable($$i, range(from: 0, end: 5)) {
					bitmap(generated(color(10, 10, #f00))): 0, 0
				}
			}
		');
		Assert.notNull(err, "Named range with invalid keyword 'end' should fail");
		Assert.isTrue(err.indexOf("to") >= 0 || err.indexOf("until") >= 0, 'Error should mention "to" or "until": $err');
	}

	@Test
	public function testNamedRangeInvalidStepKeyword() {
		final err = parseExpectingError('
			#test programmable() {
				repeatable($$i, range(from: 0, to: 10, stride: 2)) {
					bitmap(generated(color(10, 10, #f00))): 0, 0
				}
			}
		');
		Assert.notNull(err, "Named range with invalid keyword 'stride' should fail");
		Assert.isTrue(err.indexOf("step") >= 0, 'Error should mention "step": $err');
	}

	@Test
	public function testNamedRangeNegativeStartParsesOk() {
		Assert.isTrue(parseExpectingSuccess('
			#test programmable() {
				repeatable($$i, range(from: -3, to: 3)) {
					bitmap(generated(color(10, 10, #f00))): 0, 0
				}
			}
		'), "Named range with negative start should parse");
	}

	@Test
	public function testPositionalRangeWithStepParsesOk() {
		Assert.isTrue(parseExpectingSuccess('
			#test programmable() {
				repeatable($$i, range(0, 10, 3)) {
					bitmap(generated(color(10, 10, #f00))): 0, 0
				}
			}
		'), "Positional range with step should parse");
	}

	// ==================== Malformed expression tests ====================

	@Test
	public function testUnaryMinusWithoutValue() {
		var error = parseExpectingError('
			#test programmable(x:uint=10) {
				@final v = -
				bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		');
		Assert.notNull(error, "Should throw error for unary minus without value");
		Assert.isTrue(error.indexOf("expected value after unary minus") >= 0,
			'Error should mention unary minus, got: $error');
	}

	@Test
	public function testGarbageInNumericPosition() {
		var error = parseExpectingError('
			#test programmable() {
				bitmap(generated(color(abc, 10, #f00))): 0, 0
			}
		');
		Assert.notNull(error, "Should throw error for non-numeric in numeric position");
		Assert.stringContains("expected integer", error);
	}

	@Test
	public function testMalformedTernaryMissingColon() {
		var error = parseExpectingError('
			#test programmable(big:bool=true) {
				@final size = ?($$big) 100
				bitmap(generated(color($$size, $$size, #f00))): 0, 0
			}
		');
		Assert.notNull(error, "Should throw error for ternary missing colon/false branch");
		Assert.stringContains("Colon", error);
	}

	@Test
	public function testIncompleteArithmeticExpression() {
		var error = parseExpectingError('
			#test programmable(x:uint=10) {
				bitmap(generated(color($$x + , 10, #f00))): 0, 0
			}
		');
		Assert.notNull(error, "Should throw error for incomplete arithmetic (trailing +)");
		Assert.stringContains("expected", error);
	}

	@Test
	public function testUnaryMinusWithoutValueInFloat() {
		var error = parseExpectingError('
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))) {
					pos: 0, 0
					alpha: -
				}
			}
		');
		Assert.notNull(error, "Should throw error for unary minus without value in float context");
		Assert.stringContains("unary minus", error);
	}

	// ==================== Invalid type tests ====================

	@Test
	public function testInvalidColorFormat() {
		var error = parseExpectingError('
			#test programmable() {
				bitmap(generated(color(10, 10, #GGGG))): 0, 0
			}
		');
		Assert.notNull(error, "Should throw error for invalid color format");
		Assert.stringContains("Invalid color", error);
	}

	@Test
	public function testInvalidColorDigitCount() {
		var error = parseExpectingError('
			#test programmable() {
				bitmap(generated(color(10, 10, #FF00))): 0, 0
			}
		');
		Assert.notNull(error, "Should throw error for color with wrong digit count");
		Assert.isTrue(error.indexOf("Invalid color") >= 0,
			'Error should mention invalid color, got: $error');
	}

	@Test
	public function testUnknownParameterType() {
		var error = parseExpectingError('
			#test programmable(x:foobar=1) {
				bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		');
		Assert.notNull(error, "Should throw error for unknown parameter type");
		Assert.isTrue(error.indexOf("unknown parameter type") >= 0,
			'Error should mention unknown parameter type, got: $error');
	}

	@Test
	public function testInvalidBoolDefault() {
		var error = parseExpectingError('
			#test programmable(flag:bool=maybe) {
				bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		');
		Assert.notNull(error, "Should throw error for invalid bool default");
		Assert.isTrue(error.indexOf("invalid bool default") >= 0,
			'Error should mention invalid bool default, got: $error');
	}

	@Test
	public function testInvalidFloatDefault() {
		var error = parseExpectingError('
			#test programmable(speed:float=abc) {
				bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		');
		Assert.notNull(error, "Should throw error for invalid float default");
		Assert.isTrue(error.indexOf("expected float for default") >= 0,
			'Error should mention expected float, got: $error');
	}

	@Test
	public function testEnumDefaultNotInValues() {
		var error = parseExpectingError('
			#test programmable(mode:[a,b]=c) {
				bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		');
		Assert.notNull(error, "Should throw error for enum default not in values");
		Assert.isTrue(error.indexOf("does not contain value") >= 0,
			'Error should mention value not in enum, got: $error');
	}

	@Test
	public function testUnknownFilterType() {
		// Unknown filter names are now parsed as custom filters (FilterCustom).
		// They no longer cause parse errors — validation happens at build time.
		// Verify that a non-identifier token (e.g. a number) still causes a parse error.
		var error = parseExpectingError('
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))) {
					filter: 123
					pos: 0, 0
				}
			}
		');
		Assert.notNull(error, "Should throw error for non-identifier filter");
		Assert.isTrue(error.indexOf("unknown filter type") >= 0,
			'Error should mention unknown filter type, got: $$error');
	}

	@Test
	public function testUnknownGeneratedTileType() {
		var error = parseExpectingError('
			#test programmable() {
				bitmap(generated(hexagon(10, 10, #f00))): 0, 0
			}
		');
		Assert.notNull(error, "Should throw error for unknown generated tile type");
		Assert.isTrue(error.indexOf("unknown generated tile type") >= 0,
			'Error should mention unknown generated tile type, got: $error');
	}

	// ==================== Duplicate tests (additional) ====================

	@Test
	public function testDuplicateRootNodeName() {
		var error = parseExpectingError('
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))): 0, 0
			}
			#test programmable() {
				bitmap(generated(color(10, 10, #00f))): 0, 0
			}
		');
		Assert.notNull(error, "Should throw error for duplicate root node #name");
		Assert.isTrue(error.indexOf("duplicate node") >= 0,
			'Error should mention duplicate node, got: $error');
	}

	@Test
	public function testDuplicateSettingKey() {
		var error = parseExpectingError('
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))): 0, 0
				settings {
					buildName => "test"
					buildName => "test2"
				}
			}
		');
		Assert.notNull(error, "Should throw error for duplicate setting key");
		Assert.isTrue(error.indexOf("already defined") >= 0,
			'Error should mention already defined, got: $error');
	}

	// ==================== Circular / self-reference tests ====================

	@Test
	public function testFinalSelfReference() {
		// @final referencing itself — should fail at parse or build time
		var error = parseExpectingError('
			#test programmable() {
				@final x = $$x + 1
				bitmap(generated(color($$x, $$x, #f00))): 0, 0
			}
		');
		// The parser's variable validation should catch $$x as undefined at this point
		Assert.notNull(error, "Should throw error for @final self-reference");
		Assert.isTrue(error.indexOf("unknown variable") >= 0,
			'Error should mention unknown variable, got: $error');
	}

	@Test
	public function testFinalForwardReference() {
		// @final referencing a later @final — $$y is not yet defined when $$x is parsed
		var error = parseExpectingError('
			#test programmable() {
				@final x = $$y + 1
				@final y = 10
				bitmap(generated(color($$x, $$x, #f00))): 0, 0
			}
		');
		Assert.notNull(error, "Should throw error for @final forward reference");
		Assert.isTrue(error.indexOf("unknown variable") >= 0,
			'Error should mention unknown variable, got: $error');
	}

	@Test
	public function testUndefinedRefInExpression() {
		var error = parseExpectingError('
			#test programmable(x:uint=10) {
				bitmap(generated(color($$y, 10, #f00))): 0, 0
			}
		');
		Assert.notNull(error, "Should throw error for undefined $$y reference");
		Assert.isTrue(error.indexOf("unknown variable") >= 0,
			'Error should mention unknown variable, got: $error');
	}

	@Test
	public function testUndefinedRefInFinalExpression() {
		var error = parseExpectingError('
			#test programmable(x:uint=10) {
				@final v = $$x + $$z
				bitmap(generated(color($$v, 10, #f00))): 0, 0
			}
		');
		Assert.notNull(error, "Should throw error for undefined $$z in @final");
		Assert.isTrue(error.indexOf("unknown variable") >= 0,
			'Error should mention unknown variable, got: $error');
	}

	// ===== Rich text markup tests =====

	@Test
	public function testRichTextStylesColorOnly() {
		var success = parseExpectingSuccess('
			#test programmable() {
				richText(dd, "hello [damage]world[/]", white, left, 200,
					styles: {damage: color(#FF0000)}): 0, 0
			}
		');
		Assert.isTrue(success, "styles with color() should parse");
	}

	@Test
	public function testRichTextStylesFontOnly() {
		var success = parseExpectingSuccess('
			#test programmable() {
				richText(dd, "hello [em]world[/]", white, left, 200,
					styles: {em: font("dd")}): 0, 0
			}
		');
		Assert.isTrue(success, "styles with font() only should parse");
	}

	@Test
	public function testRichTextStylesColorAndFont() {
		var success = parseExpectingSuccess('
			#test programmable() {
				richText(dd, "hello [gold]100g[/]", white, left, 200,
					styles: {gold: color(#FFD700) font("dd")}): 0, 0
			}
		');
		Assert.isTrue(success, "styles with color() and font() should parse");
	}

	@Test
	public function testRichTextStylesMultiple() {
		var success = parseExpectingSuccess('
			#test programmable() {
				richText(dd, "[a]x[/] [b]y[/] [c]z[/]", white, left, 200,
					styles: {a: color(#FF0000), b: color(#00FF00) font("dd"), c: font("dd")}): 0, 0
			}
		');
		Assert.isTrue(success, "multiple styles should parse");
	}

	@Test
	public function testRichTextStylesNamedColor() {
		var success = parseExpectingSuccess('
			#test programmable() {
				richText(dd, "[fire]flames[/]", white, left, 200,
					styles: {fire: color(red)}): 0, 0
			}
		');
		Assert.isTrue(success, "styles with named color should parse");
	}

	@Test
	public function testRichTextStyleNoColorNoFont() {
		var error = parseExpectingError('
			#test programmable() {
				richText(dd, "hello", white, left, 200,
					styles: {bad: }): 0, 0
			}
		');
		Assert.notNull(error, "Should throw error for style with no color() or font()");
		Assert.stringContains("color()", error);
	}

	@Test
	public function testRichTextUnknownStyleRef() {
		var error = parseExpectingError('
			#test programmable() {
				richText(dd, "hello [unknown]world[/]", white, left, 200,
					styles: {damage: color(#FF0000)}): 0, 0
			}
		');
		Assert.notNull(error, "Should throw error for unknown style reference");
		Assert.isTrue(error.indexOf("unknown style") >= 0,
			'Error should mention unknown style, got: $error');
	}


	@Test
	public function testRichTextImageParses() {
		var success = parseExpectingSuccess('
			#test programmable() {
				richText(dd, "Cost [img:coin] 100", white, left, 200,
					images: {coin: generated(color(14, 14, #FFD700))}): 0, 0
			}
		');
		Assert.isTrue(success, "image markup should parse");
	}

	@Test
	public function testRichTextAlignParses() {
		var success = parseExpectingSuccess('
			#test programmable() {
				richText(dd, "left\n[align:center]center[/]", white, left, 200): 0, 0
			}
		');
		Assert.isTrue(success, "align markup should parse");
	}

	@Test
	public function testRichTextLinkParses() {
		var success = parseExpectingSuccess('
			#test programmable() {
				richText(dd, "[link:shop]click[/]", white, left, 200): 0, 0
			}
		');
		Assert.isTrue(success, "link markup should parse");
	}

	@Test
	public function testRichTextCondenseWhiteParses() {
		var success = parseExpectingSuccess('
			#test programmable() {
				richText(dd, "spaces   here", white, left, 200, condenseWhite: true): 0, 0
			}
		');
		Assert.isTrue(success, "condenseWhite should parse");
	}

	@Test
	public function testRichTextNestingParses() {
		var success = parseExpectingSuccess('
			#test programmable() {
				richText(dd, "[damage]crit [highlight]50[/] dmg[/]", white, left, 200,
					styles: {damage: color(#FF0000), highlight: color(yellow)}): 0, 0
			}
		');
		Assert.isTrue(success, "nested markup should parse");
	}

	@Test
	public function testPlainTextParses() {
		var success = parseExpectingSuccess('
			#test programmable() {
				text(dd, "plain text no markup", white, left, 200): 0, 0
			}
		');
		Assert.isTrue(success, "plain text should parse");
	}

	@Test
	public function testTextRejectsStyles() {
		var error = parseExpectingError('
			#test programmable() {
				text(dd, "hello", white, left, 200,
					styles: {warn: color(#FF0000)}): 0, 0
			}
		');
		Assert.notNull(error, "text() should reject styles");
		Assert.isTrue(error.indexOf("richText") >= 0,
			'Error should mention richText(), got: $error');
	}

	@Test
	public function testTextRejectsImages() {
		var error = parseExpectingError('
			#test programmable() {
				text(dd, "hello", white, left, 200,
					images: {coin: generated(color(14, 14, #FFD700))}): 0, 0
			}
		');
		Assert.notNull(error, "text() should reject images");
		Assert.isTrue(error.indexOf("richText") >= 0,
			'Error should mention richText(), got: $error');
	}

	@Test
	public function testTextRejectsCondenseWhite() {
		var error = parseExpectingError('
			#test programmable() {
				text(dd, "hello", white, left, 200, condenseWhite: true): 0, 0
			}
		');
		Assert.notNull(error, "text() should reject condenseWhite");
		Assert.isTrue(error.indexOf("richText") >= 0,
			'Error should mention richText(), got: $error');
	}

	@Test
	public function testRichTextStylesBracketSyntaxFails() {
		var error = parseExpectingError('
			#test programmable() {
				richText(dd, "hello", white, left, 200,
					styles: [damage #FF0000]): 0, 0
			}
		');
		Assert.notNull(error, "Should throw error for bracket syntax on styles");
		Assert.stringContains("expected", error);
	}

	@Test
	public function testRichTextOldStyleSyntaxFails() {
		var error = parseExpectingError('
			#test programmable() {
				richText(dd, "[warn]Warning[/]", white, left, 200,
					styles: {warn: #FF4444}): 0, 0
			}
		');
		Assert.notNull(error, "Should throw error for old style syntax (bare color without color())");
		Assert.stringContains("color()", error);
	}

	@Test
	public function testRichTextStylesMultipleColors() {
		var success = parseExpectingSuccess('
			#test programmable() {
				richText(dd, "[warn]Warning:[/] costs [price]100g[/]", white, left, 200,
					styles: {warn: color(#FF4444), price: color(gold)}): 0, 0
			}
		');
		Assert.isTrue(success, "styles with color() function should parse");
	}

	// ===== Coordinate system negative tests =====

	@Test
	public function testGridUnknownMethod() {
		var error = parseExpectingError('
			#test programmable() {
				grid: 20, 20
				bitmap(generated(color(10, 10, #f00))): $$grid.invalid(0, 0)
			}
		');
		Assert.notNull(error, "Should throw error for unknown grid method");
		Assert.stringContains("Unknown grid method", error);
	}

	@Test
	public function testHexUnknownMethod() {
		var error = parseExpectingError('
			#test programmable() {
				hex: pointy(16, 16)
				bitmap(generated(color(10, 10, #f00))): $$hex.invalid(0, 0)
			}
		');
		Assert.notNull(error, "Should throw error for unknown hex method");
		Assert.stringContains("Unknown hex method", error);
	}

	@Test
	public function testUnknownCoordinateSystem() {
		var error = parseExpectingError('
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))): $$unknown.pos(0, 0)
			}
		');
		Assert.notNull(error, "Should throw error for unknown coordinate system");
		Assert.isTrue(error.indexOf("unknown") >= 0,
			'Error should mention the unknown coordinate system, got: $$error');
	}

	@Test
	public function testGridNotOnRoot() {
		var error = parseExpectingError('
			grid: 20, 20
		');
		Assert.notNull(error, "Should throw error for grid on root level");
		Assert.stringContains("grid not supported on root", error);
	}

	@Test
	public function testHexNotOnRoot() {
		var error = parseExpectingError('
			hex: pointy(16, 16)
		');
		Assert.notNull(error, "Should throw error for hex on root level");
		Assert.stringContains("hex not supported on root", error);
	}

	@Test
	public function testUnknownHexChainMethod() {
		var error = parseExpectingError('
			#test programmable() {
				hex: pointy(16, 16)
				bitmap(generated(color(10, 10, #f00))): $$hex.cube(1, 0, -1).invalid(0, 1)
			}
		');
		Assert.notNull(error, "Should throw error for unknown hex chain method");
		Assert.isTrue(error.indexOf("invalid") >= 0 || error.indexOf("unknown") >= 0 || error.indexOf("Unknown") >= 0,
			'Error should mention the unknown method, got: $$error');
	}

	// ===== @all error cases =====

	@Test
	public function testAllParseSuccess() {
		var success = parseExpectingSuccess("
			#test programmable(status:[idle,hover]=idle) {
				@all(status=>hover) bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		");
		Assert.isTrue(success, "@all should parse successfully");
	}

	@Test
	public function testAllWithElse() {
		var success = parseExpectingSuccess("
			#test programmable(status:[idle,hover]=idle) {
				@all(status=>hover) bitmap(generated(color(10, 10, #f00))): 0, 0
				@else bitmap(generated(color(20, 20, #00f))): 0, 0
			}
		");
		Assert.isTrue(success, "@all with @else should parse successfully");
	}

	@Test
	public function testAllMissingParen() {
		var error = parseExpectingError("
			#test programmable(status:[idle,hover]=idle) {
				@all bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		");
		Assert.notNull(error, "Should throw error for @all without parens");
		Assert.isTrue(error.indexOf("(") >= 0 || error.indexOf("expected") >= 0 || error.indexOf("paren") >= 0,
			'Error should mention expected parenthesis, got: $$error');
	}

	@Test
	public function testAllUnknownParam() {
		var error = parseExpectingError("
			#test programmable(status:[idle,hover]=idle) {
				@all(unknown=>value) bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		");
		Assert.notNull(error, "Should throw error for @all with undefined parameter");
		Assert.isTrue(error.indexOf("unknown") >= 0 || error.indexOf("Unknown") >= 0 || error.indexOf("param") >= 0,
			'Error should mention the unknown parameter, got: $$error');
	}

	// ===== import statement error cases =====

	@Test
	public function testImportMissingAs() {
		var error = parseExpectingError('
			import "file.manim"
		');
		Assert.notNull(error, "Should throw error for import without as");
		Assert.isTrue(error.indexOf("as") >= 0 || error.indexOf("expected") >= 0 || error.indexOf("import") >= 0,
			'Error should mention expected "as" keyword, got: $$error');
	}

	@Test
	public function testImportMissingFilename() {
		var error = parseExpectingError('
			import as "name"
		');
		Assert.notNull(error, "Should throw error for import without filename");
		Assert.isTrue(error.indexOf("expected") >= 0 || error.indexOf("filename") >= 0 || error.indexOf("import") >= 0 || error.indexOf("string") >= 0,
			'Error should mention expected filename, got: $$error');
	}

	@Test
	public function testImportFileNotFound() {
		var error = parseExpectingError('
			import "nonexistent-file.manim" as "ext"
		');
		Assert.notNull(error, "Should throw error for import with missing file");
		Assert.isTrue(error.indexOf("nonexistent") >= 0 || error.indexOf("import") >= 0 || error.indexOf("load") >= 0 || error.indexOf("not found") >= 0 || error.indexOf("file") >= 0,
			'Error should mention the file not found, got: $error');
	}

	// ===== Transition block tests =====

	@Test
	public function testTransitionValidFade() {
		var result = parseExpectingResult('
			#test programmable(status:[normal,hover]=normal) {
				transition {
					status: fade(0.2)
				}
				@(status=>normal) bitmap(generated(color(10, 10, #f00))): 0,0
				@(status=>hover) bitmap(generated(color(10, 10, #0f0))): 0,0
			}
		');
		Assert.notNull(result);
		var node = result.nodes.get("test");
		Assert.notNull(node);
		Assert.notNull(node.transitions);
		var trans = node.transitions.get("status");
		Assert.notNull(trans);
		Assert.isTrue(trans.match(TransFade(0.2, null)));
	}

	@Test
	public function testTransitionValidCrossfadeWithEasing() {
		var result = parseExpectingResult('
			#test programmable(status:[normal,hover,pressed]=normal) {
				transition {
					status: crossfade(0.1, easeOutQuad)
				}
				@(status=>normal) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(result);
		var node = result.nodes.get("test");
		Assert.notNull(node);
		Assert.notNull(node.transitions);
		var trans = node.transitions.get("status");
		Assert.notNull(trans);
		Assert.isTrue(trans.match(TransCrossfade(0.1, _)));
	}

	@Test
	public function testTransitionValidFlipX() {
		var result = parseExpectingResult('
			#test programmable(checked:bool=false) {
				transition {
					checked: flipX(0.15, easeOutQuad)
				}
				@(checked => true) bitmap(generated(color(10, 10, #f00))): 0,0
				@default bitmap(generated(color(10, 10, #0f0))): 0,0
			}
		');
		Assert.notNull(result);
		var node = result.nodes.get("test");
		Assert.notNull(node);
		var trans = node.transitions.get("checked");
		Assert.notNull(trans);
		Assert.isTrue(trans.match(TransFlipX(0.15, _)));
	}

	@Test
	public function testTransitionValidFlipY() {
		var result = parseExpectingResult('
			#test programmable(checked:bool=false) {
				transition {
					checked: flipY(0.3)
				}
				@(checked => true) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(result);
		var node = result.nodes.get("test");
		var trans = node.transitions.get("checked");
		Assert.notNull(trans);
		Assert.isTrue(trans.match(TransFlipY(0.3, null)));
	}

	@Test
	public function testTransitionValidSlide() {
		var result = parseExpectingResult('
			#test programmable(visible:bool=true) {
				transition {
					visible: slide(left, 0.25, easeInOutCubic)
				}
				@(visible => true) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(result);
		var node = result.nodes.get("test");
		var trans = node.transitions.get("visible");
		Assert.notNull(trans);
		Assert.isTrue(trans.match(TransSlide(TDLeft, 0.25, _, _)));
	}

	@Test
	public function testTransitionSlideWithDistance() {
		var result = parseExpectingResult('
			#test programmable(visible:bool=true) {
				transition {
					visible: slide(right, 0.3, 80)
				}
				@(visible => true) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(result);
		var node = result.nodes.get("test");
		var trans = node.transitions.get("visible");
		Assert.notNull(trans);
		switch (trans) {
			case TransSlide(dir, dur, dist, eas):
				Assert.equals(TDRight, dir);
				Assert.floatEquals(0.3, dur);
				Assert.floatEquals(80.0, dist);
				Assert.isNull(eas);
			default:
				Assert.fail("Expected TransSlide");
		}
	}

	@Test
	public function testTransitionSlideWithDistanceAndEasing() {
		var result = parseExpectingResult('
			#test programmable(visible:bool=true) {
				transition {
					visible: slide(down, 0.5, 120, easeOutBack)
				}
				@(visible => true) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(result);
		var node = result.nodes.get("test");
		var trans = node.transitions.get("visible");
		Assert.notNull(trans);
		switch (trans) {
			case TransSlide(dir, dur, dist, eas):
				Assert.equals(TDDown, dir);
				Assert.floatEquals(0.5, dur);
				Assert.floatEquals(120.0, dist);
				Assert.equals(EaseOutBack, eas);
			default:
				Assert.fail("Expected TransSlide");
		}
	}

	@Test
	public function testTransitionSlideNoDistanceNoEasing() {
		var result = parseExpectingResult('
			#test programmable(visible:bool=true) {
				transition {
					visible: slide(up, 0.2)
				}
				@(visible => true) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(result);
		var node = result.nodes.get("test");
		var trans = node.transitions.get("visible");
		Assert.notNull(trans);
		switch (trans) {
			case TransSlide(dir, dur, dist, eas):
				Assert.equals(TDUp, dir);
				Assert.floatEquals(0.2, dur);
				Assert.isNull(dist);
				Assert.isNull(eas);
			default:
				Assert.fail("Expected TransSlide");
		}
	}

	@Test
	public function testTransitionValidNone() {
		var result = parseExpectingResult('
			#test programmable(status:[a,b]=a) {
				transition {
					status: none
				}
				bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(result);
		var node = result.nodes.get("test");
		var trans = node.transitions.get("status");
		Assert.notNull(trans);
		Assert.isTrue(trans.match(TransNone));
	}

	@Test
	public function testTransitionMultipleParams() {
		var result = parseExpectingResult('
			#test programmable(status:[normal,hover]=normal, checked:bool=false) {
				transition {
					status: crossfade(0.1)
					checked: flipX(0.15)
				}
				@(status=>normal) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(result);
		var node = result.nodes.get("test");
		Assert.notNull(node.transitions);
		Assert.isTrue(node.transitions.get("status").match(TransCrossfade(0.1, null)));
		Assert.isTrue(node.transitions.get("checked").match(TransFlipX(0.15, null)));
	}

	@Test
	public function testTransitionErrorUnknownParameter() {
		var error = parseExpectingError('
			#test programmable(status:[a,b]=a) {
				transition {
					nonexistent: fade(0.2)
				}
				bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(error);
		Assert.isTrue(error.indexOf("nonexistent") >= 0, 'Error should mention unknown param, got: $error');
	}

	@Test
	public function testTransitionErrorDuplicate() {
		var error = parseExpectingError('
			#test programmable(status:[a,b]=a) {
				transition {
					status: fade(0.2)
					status: crossfade(0.1)
				}
				bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(error);
		Assert.isTrue(error.indexOf("duplicate") >= 0 || error.indexOf("already") >= 0, 'Error should mention duplicate, got: $error');
	}

	@Test
	public function testTransitionErrorOutsideProgrammable() {
		var error = parseExpectingError('
			transition {
				status: fade(0.2)
			}
		');
		Assert.notNull(error);
		Assert.isTrue(error.indexOf("programmable") >= 0, 'Error should mention programmable, got: $error');
	}

	@Test
	public function testTransitionErrorInvalidType() {
		var error = parseExpectingError('
			#test programmable(status:[a,b]=a) {
				transition {
					status: wobble(0.2)
				}
				bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(error);
		Assert.isTrue(error.indexOf("transition type") >= 0 || error.indexOf("expected") >= 0, 'Error should mention invalid type, got: $error');
	}

	@Test
	public function testTransitionErrorInvalidEasing() {
		var error = parseExpectingError('
			#test programmable(status:[a,b]=a) {
				transition {
					status: fade(0.2, unknownEasing)
				}
				bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(error, "Should throw error for invalid easing name in transition");
		Assert.isTrue(error.indexOf("easing") >= 0 || error.indexOf("expected") >= 0,
			'Error should mention invalid easing, got: $error');
	}

	@Test
	public function testTransitionSlideDirections() {
		for (dir in ["left", "right", "up", "down"]) {
			var result = parseExpectingResult('
				#test programmable(v:bool=true) {
					transition {
						v: slide($dir, 0.3)
					}
					bitmap(generated(color(10, 10, #f00))): 0,0
				}
			');
			Assert.notNull(result, 'slide($dir) should parse');
		}
	}

	// ===== Named element reference validation tests =====

	@Test
	public function testNamedElementExtraPointRefParses() {
		var success = parseExpectingSuccess("
			#test programmable() {
				#player stateanim(\"marine.anim\", \"idle\", direction=>\"l\"): 100, 200
				bitmap(generated(color(5, 5, #FF0000))): $player.extraPoint(\"targeting\")
			}
		");
		Assert.isTrue(success, "Named element extraPoint ref should parse");
	}

	@Test
	public function testNamedElementExtraPointXYExtraction() {
		var success = parseExpectingSuccess("
			#test programmable() {
				#player stateanim(\"marine.anim\", \"idle\", direction=>\"l\"): 100, 200
				text(dd, '${$player.extraPoint(\"targeting\").x},${$player.extraPoint(\"targeting\").y}', #FF0000): 0, 0
			}
		");
		Assert.isTrue(success, "extraPoint .x/.y extraction in text interpolation should parse");
	}

	@Test
	public function testNamedElementExtraPointWithFallbackInInterpolation() {
		var success = parseExpectingSuccess("
			#test programmable() {
				#player stateanim(\"marine.anim\", \"idle\", direction=>\"l\"): 100, 200
				text(dd, '${$player.extraPoint(\"nonexistent\", 99, 88).x}', #FF0000): 0, 0
			}
		");
		Assert.isTrue(success, "extraPoint with fallback args in interpolation should parse");
	}

	@Test
	public function testNamedElementExtraPointWithArithmetic() {
		var success = parseExpectingSuccess("
			#test programmable() {
				@final OX = 50
				#player stateanim(\"marine.anim\", \"idle\", direction=>\"l\"): 100, 200
				text(dd, '${$player.extraPoint(\"targeting\").x + $OX}', #FF0000): 0, 0
			}
		");
		Assert.isTrue(success, "extraPoint .x with arithmetic in interpolation should parse");
	}

	@Test
	public function testNamedElementUnknownRefFails() {
		var error = parseExpectingError("
			#test programmable() {
				#player stateanim(\"marine.anim\", \"idle\", direction=>\"l\"): 100, 200
				bitmap(generated(color(5, 5, #FF0000))): $unknown.extraPoint(\"targeting\")
			}
		");
		Assert.notNull(error, "Unknown element ref should fail");
		Assert.isTrue(error.indexOf("unknown variable") >= 0,
			'Error should mention unknown variable, got: $error');
		Assert.isTrue(error.indexOf("unknown") >= 0,
			'Error should name the bad reference, got: $error');
	}

	@Test
	public function testNamedElementUnknownRefInInterpolationFails() {
		var error = parseExpectingError("
			#test programmable() {
				#player stateanim(\"marine.anim\", \"idle\", direction=>\"l\"): 100, 200
				text(dd, '${$ghost.extraPoint(\"fire\").x}', #FF0000): 0, 0
			}
		");
		Assert.notNull(error, "Unknown element ref in interpolation should fail");
		Assert.isTrue(error.indexOf("unknown variable") >= 0,
			'Error should mention unknown variable, got: $error');
	}

	@Test
	public function testNamedElementForwardRefFails() {
		var error = parseExpectingError("
			#test programmable() {
				bitmap(generated(color(5, 5, #FF0000))): $player.extraPoint(\"targeting\")
				#player stateanim(\"marine.anim\", \"idle\", direction=>\"l\"): 100, 200
			}
		");
		Assert.notNull(error, "Forward reference to named element should fail");
		Assert.isTrue(error.indexOf("unknown variable") >= 0,
			'Error should mention unknown variable, got: $error');
	}

	// ===== Unterminated block comment tests =====

	@Test
	public function testUnterminatedBlockComment() {
		var error = parseExpectingError('
			/* This comment is never closed
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(error, "Should throw error for unterminated block comment");
		Assert.stringContains("Unterminated block comment", error);
	}

	// ===== @switch positive tests =====

	@Test
	public function testSwitchBasicEnum() {
		var result = parseExpectingResult('
			#test programmable(state:[idle, active, error]=idle) {
				@switch(state) {
					idle: bitmap(generated(color(10, 10, #666)));
					active: bitmap(generated(color(10, 10, #060)));
					error: bitmap(generated(color(10, 10, #600)));
				}
			}
		');
		Assert.notNull(result, "Basic @switch should parse successfully");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		Assert.equals(1, node.children.length, "SWITCH is a single child");
		Assert.isTrue(node.children[0].type.match(SWITCH(_, _)), "child should be SWITCH node");
		switch (node.children[0].type) {
			case SWITCH(paramName, arms):
				Assert.equals("state", paramName);
				Assert.equals(3, arms.length, "should have 3 arms");
				// Single-value arms route through stringToConditional — PPTEnum → CoIndex
				Assert.isTrue(arms[0].pattern.match(CoIndex(0, "idle")), "first arm should be CoIndex(0, idle)");
				Assert.isTrue(arms[1].pattern.match(CoIndex(1, "active")), "second arm should be CoIndex(1, active)");
				Assert.isTrue(arms[2].pattern.match(CoIndex(2, "error")), "third arm should be CoIndex(2, error)");
			default:
		}
	}

	@Test
	public function testSwitchWithDefault() {
		var result = parseExpectingResult('
			#test programmable(state:[idle, hover, pressed]=idle) {
				@switch(state) {
					idle: bitmap(generated(color(10, 10, #666)));
					hover: bitmap(generated(color(10, 10, #060)));
					default: bitmap(generated(color(10, 10, #600)));
				}
			}
		');
		Assert.notNull(result, "@switch with default should parse successfully");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		Assert.equals(1, node.children.length);
		switch (node.children[0].type) {
			case SWITCH(paramName, arms):
				Assert.equals(3, arms.length);
				Assert.notNull(arms[0].pattern, "first arm has pattern");
				Assert.notNull(arms[1].pattern, "second arm has pattern");
				Assert.isNull(arms[2].pattern, "third arm is default (null pattern)");
			default: Assert.fail("expected SWITCH node");
		}
	}

	@Test
	public function testSwitchMultiValuePipe() {
		var result = parseExpectingResult('
			#test programmable(level:[low, medium, high, critical]=low) {
				@switch(level) {
					low | medium: bitmap(generated(color(10, 10, #036)));
					high | critical: bitmap(generated(color(10, 10, #630)));
				}
			}
		');
		Assert.notNull(result, "@switch with pipe multi-value should parse successfully");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		Assert.equals(1, node.children.length);
		switch (node.children[0].type) {
			case SWITCH(_, arms): Assert.equals(2, arms.length);
			default: Assert.fail("expected SWITCH node");
		}
	}

	@Test
	public function testSwitchBlockArms() {
		var result = parseExpectingResult('
			#test programmable(mode:[a, b]=a) {
				@switch(mode) {
					a {
						bitmap(generated(color(10, 10, #600)));
						text(m3x6, "A", white, center, 10):0,0;
					}
					b {
						bitmap(generated(color(10, 10, #060)));
						text(m3x6, "B", white, center, 10):0,0;
					}
				}
			}
		');
		Assert.notNull(result, "@switch with block arms should parse successfully");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		Assert.equals(1, node.children.length);
		switch (node.children[0].type) {
			case SWITCH(_, arms):
				Assert.equals(2, arms.length);
				Assert.equals(2, arms[0].children.length, "arm a should have 2 children");
				Assert.isTrue(arms[0].children[0].type.match(BITMAP(_, _, _)), "arm a first child should be BITMAP");
				Assert.isTrue(arms[0].children[1].type.match(TEXT(_)), "arm a second child should be TEXT");
				Assert.equals(2, arms[1].children.length, "arm b should have 2 children");
				Assert.isTrue(arms[1].children[0].type.match(BITMAP(_, _, _)), "arm b first child should be BITMAP");
				Assert.isTrue(arms[1].children[1].type.match(TEXT(_)), "arm b second child should be TEXT");
			default: Assert.fail("expected SWITCH node");
		}
	}

	@Test
	public function testSwitchRangeArm() {
		var result = parseExpectingResult('
			#test programmable(temp:-50..150) {
				@switch(temp) {
					<= -1: bitmap(generated(color(10, 10, #48f)));
					0..100: bitmap(generated(color(10, 10, #06a)));
					>= 101: bitmap(generated(color(10, 10, #888)));
				}
			}
		');
		Assert.notNull(result, "@switch with range arms should parse successfully");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		switch (node.children[0].type) {
			case SWITCH(_, arms): Assert.equals(3, arms.length);
			default: Assert.fail("expected SWITCH node");
		}
	}

	@Test
	public function testSwitchStrictComparisons() {
		var result = parseExpectingResult('
			#test programmable(val:0..100) {
				@switch(val) {
					< 10: bitmap(generated(color(10, 10, #f00)));
					> 90: bitmap(generated(color(10, 10, #0f0)));
					default: bitmap(generated(color(10, 10, #888)));
				}
			}
		');
		Assert.notNull(result, "@switch with < and > should parse successfully");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		switch (node.children[0].type) {
			case SWITCH(_, arms): Assert.equals(3, arms.length);
			default: Assert.fail("expected SWITCH node");
		}
	}

	@Test
	public function testSwitchNestedConditionals() {
		var result = parseExpectingResult('
			#test programmable(status:[normal, hover]=normal, enabled:[on, off]=on) {
				@switch(status) {
					normal {
						@(enabled=>on) bitmap(generated(color(10, 10, #060)));
						@(enabled=>off) bitmap(generated(color(10, 10, #333)));
					}
					hover {
						@(enabled=>on) bitmap(generated(color(10, 10, #090)));
						@else bitmap(generated(color(10, 10, #444)));
					}
				}
			}
		');
		Assert.notNull(result, "@switch with nested @() should parse successfully");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		switch (node.children[0].type) {
			case SWITCH(_, arms):
				Assert.equals(2, arms.length);
				Assert.equals(2, arms[0].children.length, "normal arm should have 2 nested conditionals");
				Assert.isTrue(arms[0].children[0].conditionals.match(Conditional(_, _)), "normal first should be Conditional");
				Assert.isTrue(arms[0].children[0].type.match(BITMAP(_, _, _)), "normal first should be BITMAP");
				Assert.isTrue(arms[0].children[1].conditionals.match(Conditional(_, _)), "normal second should be Conditional");
				Assert.equals(2, arms[1].children.length, "hover arm should have 2 nested conditionals");
				Assert.isTrue(arms[1].children[0].conditionals.match(Conditional(_, _)), "hover first should be Conditional");
				Assert.isTrue(arms[1].children[1].conditionals.match(ConditionalElse(_)), "hover second should be ConditionalElse");
			default: Assert.fail("expected SWITCH node");
		}
	}

	@Test
	public function testSwitchMixedArmStyles() {
		var result = parseExpectingResult('
			#test programmable(mode:[a, b, c]=a) {
				@switch(mode) {
					a: bitmap(generated(color(10, 10, #600)));
					b {
						bitmap(generated(color(10, 10, #060)));
						text(m3x6, "B", white, center, 10):0,0;
					}
					default: bitmap(generated(color(10, 10, #006)));
				}
			}
		');
		Assert.notNull(result, "@switch with mixed : and {} arms should parse successfully");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		switch (node.children[0].type) {
			case SWITCH(_, arms):
				Assert.equals(3, arms.length);
				Assert.equals(1, arms[0].children.length, "arm a should have 1 child");
				Assert.isTrue(arms[0].children[0].type.match(BITMAP(_, _, _)), "arm a child should be BITMAP");
				Assert.equals(2, arms[1].children.length, "arm b should have 2 children");
				Assert.isTrue(arms[1].children[0].type.match(BITMAP(_, _, _)), "arm b first child should be BITMAP");
				Assert.isTrue(arms[1].children[1].type.match(TEXT(_)), "arm b second child should be TEXT");
				Assert.equals(1, arms[2].children.length, "default arm should have 1 child");
				Assert.isNull(arms[2].pattern, "default arm should have null pattern");
			default: Assert.fail("expected SWITCH node");
		}
	}

	@Test
	public function testSwitchNegativeIntegerArm() {
		var result = parseExpectingResult('
			#test programmable(temp:-50..50) {
				@switch(temp) {
					-10: bitmap(generated(color(10, 10, #00f)));
					0: bitmap(generated(color(10, 10, #0f0)));
					10: bitmap(generated(color(10, 10, #f00)));
				}
			}
		');
		Assert.notNull(result, "@switch with negative integer arm should parse successfully");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		switch (node.children[0].type) {
			case SWITCH(_, arms): Assert.equals(3, arms.length);
			default: Assert.fail("expected SWITCH node");
		}
	}

	@Test
	public function testSwitchMultipleSwitchBlocks() {
		var result = parseExpectingResult('
			#test programmable(state:[idle, active]=idle) {
				@switch(state) {
					idle: bitmap(generated(color(10, 10, #666)));
					active: bitmap(generated(color(10, 10, #060)));
				}
				@switch(state) {
					idle: text(m3x6, "IDLE", white, center, 60):0,8;
					active: text(m3x6, "ACTIVE", white, center, 60):0,8;
				}
			}
		');
		Assert.notNull(result, "Multiple @switch blocks should parse successfully");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		// 2 SWITCH nodes
		Assert.equals(2, node.children.length);
		Assert.isTrue(node.children[0].type.match(SWITCH(_, _)));
		Assert.isTrue(node.children[1].type.match(SWITCH(_, _)));
	}

	@Test
	public function testSwitchThreeWayPipe() {
		var result = parseExpectingResult('
			#test programmable(state:[a, b, c, d, e]=a) {
				@switch(state) {
					a | b | c: bitmap(generated(color(10, 10, #060)));
					d | e: bitmap(generated(color(10, 10, #600)));
				}
			}
		');
		Assert.notNull(result, "@switch with 3-way pipe should parse successfully");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		switch (node.children[0].type) {
			case SWITCH(_, arms): Assert.equals(2, arms.length);
			default: Assert.fail("expected SWITCH node");
		}
	}

	@Test
	public function testSwitchColorParam() {
		// @switch on PPTColor with #RGB literal arms. Single-value arms route through
		// stringToConditional which parses the hex color into CoValue(argb).
		var result = parseExpectingResult('
			#test programmable(tint:color=#FFFFFF) {
				@switch(tint) {
					#FF0000: bitmap(generated(color(10, 10, #600)));
					#00FF00: bitmap(generated(color(10, 10, #060)));
					default: bitmap(generated(color(10, 10, #666)));
				}
			}
		');
		Assert.notNull(result, "@switch on color param should parse");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		switch (node.children[0].type) {
			case SWITCH(_, arms):
				Assert.equals(3, arms.length);
				// PPTColor single-value arms must produce CoValue so they actually match
				// the runtime Value(argb) representation — not CoEnums of strings.
				Assert.isTrue(arms[0].pattern.match(CoValue(_)), "color arm should be CoValue");
				Assert.isTrue(arms[1].pattern.match(CoValue(_)), "color arm should be CoValue");
				Assert.isNull(arms[2].pattern, "default arm");
			default: Assert.fail("expected SWITCH node");
		}
	}

	@Test
	public function testSwitchStringParam() {
		// @switch on PPTString with quoted-string arms.
		var result = parseExpectingResult('
			#test programmable(label:string="idle") {
				@switch(label) {
					"hello world": bitmap(generated(color(10, 10, #600)));
					"other": bitmap(generated(color(10, 10, #060)));
				}
			}
		');
		Assert.notNull(result, "@switch on string param with quoted-string arms should parse");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		switch (node.children[0].type) {
			case SWITCH(_, arms):
				Assert.equals(2, arms.length);
				Assert.isTrue(arms[0].pattern.match(CoStringValue("hello world")), "first arm should match quoted string");
				Assert.isTrue(arms[1].pattern.match(CoStringValue("other")), "second arm should match quoted string");
			default: Assert.fail("expected SWITCH node");
		}
	}

	@Test
	public function testSwitchBoolParam() {
		// @switch on PPTBool — with the old CoEnums-based arms this would silently never match
		// because Std.string(1) != "true". The fix routes through stringToConditional → CoValue.
		var result = parseExpectingResult('
			#test programmable(enabled:bool=true) {
				@switch(enabled) {
					true: bitmap(generated(color(10, 10, #060)));
					false: bitmap(generated(color(10, 10, #600)));
				}
			}
		');
		Assert.notNull(result, "@switch on bool param should parse");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		switch (node.children[0].type) {
			case SWITCH(_, arms):
				Assert.equals(2, arms.length);
				Assert.isTrue(arms[0].pattern.match(CoValue(1)), "true arm should match CoValue(1)");
				Assert.isTrue(arms[1].pattern.match(CoValue(0)), "false arm should match CoValue(0)");
			default: Assert.fail("expected SWITCH node");
		}
	}

	@Test
	public function testSwitchRejectsFloatParam() {
		var error = parseExpectingError('
			#test programmable(value:float=0.0) {
				@switch(value) {
					default: bitmap(generated(color(10, 10, #600)));
				}
			}
		');
		Assert.notNull(error, "Should throw error for @switch on float param");
		Assert.isTrue(error.indexOf("non-discrete type Float") >= 0,
			'Error should mention non-discrete Float, got: $error');
	}

	@Test
	public function testSwitchRejectsTileParam() {
		var error = parseExpectingError('
			#test programmable(img:tile) {
				@switch(img) {
					default: bitmap(generated(color(10, 10, #600)));
				}
			}
		');
		Assert.notNull(error, "Should throw error for @switch on tile param");
		Assert.isTrue(error.indexOf("type Tile") >= 0,
			'Error should mention Tile type, got: $error');
	}

	@Test
	public function testSwitchRejectsFlagsParam() {
		// PPTFlags needs CoFlag matching; @switch arm grammar can't express flag tests.
		var error = parseExpectingError('
			#test programmable(perms:flags(3)) {
				@switch(perms) {
					default: bitmap(generated(color(10, 10, #600)));
				}
			}
		');
		Assert.notNull(error, "Should throw error for @switch on flags param");
		Assert.isTrue(error.indexOf("Flags") >= 0,
			'Error should mention Flags type, got: $error');
	}

	@Test
	public function testSwitchRejectsRangeArmOnStringParam() {
		// Range/comparison arms only make sense for numeric params. A string param
		// with a `<= N` arm used to parse silently and produce a nonsensical pattern.
		var error = parseExpectingError('
			#test programmable(label:string="idle") {
				@switch(label) {
					<= 10: bitmap(generated(color(10, 10, #600)));
					default: bitmap(generated(color(10, 10, #666)));
				}
			}
		');
		Assert.notNull(error, "Should throw error for numeric range arm on string param");
		Assert.isTrue(error.indexOf("requires a numeric parameter") >= 0,
			'Error should mention numeric requirement, got: $error');
	}

	@Test
	public function testSwitchRejectsRangeArmOnColorParam() {
		var error = parseExpectingError('
			#test programmable(tint:color=#FFFFFF) {
				@switch(tint) {
					0..100: bitmap(generated(color(10, 10, #600)));
					default: bitmap(generated(color(10, 10, #666)));
				}
			}
		');
		Assert.notNull(error, "Should throw error for a..b range arm on color param");
		Assert.isTrue(error.indexOf("requires a numeric parameter") >= 0,
			'Error should mention numeric requirement, got: $error');
	}

	@Test
	public function testSwitchRejectsArrayParam() {
		// Regression: PPTArray hit the `default:` branch in @switch's type
		// gate, so @switch on a `:array` param parsed silently and emitted
		// arms that could never match. Now rejected at parse time.
		var error = parseExpectingError('
			#test programmable(items:array) {
				@switch(items) {
					default: bitmap(generated(color(10, 10, #600)));
				}
			}
		');
		Assert.notNull(error, "Should throw error for @switch on array param");
		Assert.isTrue(error.indexOf("Array") >= 0,
			'Error should mention Array type, got: $error');
	}

	// ===== Conditional block @(cond) { ... } tests =====

	@Test
	public function testConditionalBlock() {
		var result = parseExpectingResult('
			#test programmable(mode:[a, b, c]=a) {
				@(mode=>a) {
					bitmap(generated(color(10, 10, #600)));
					text(m3x6, "A", white, center, 10):0,0;
				}
				@else {
					bitmap(generated(color(10, 10, #060)));
				}
			}
		');
		Assert.notNull(result, "@(cond) { ... } block should parse successfully");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		Assert.equals(2, node.children.length);
		// Block wraps in POINT
		Assert.isTrue(node.children[0].type.match(POINT), "conditional block should be POINT wrapper");
		Assert.isTrue(node.children[0].conditionals.match(Conditional(_, _)), "should have Conditional");
		Assert.equals(2, node.children[0].children.length, "block should have 2 children");
		Assert.isTrue(node.children[0].children[0].type.match(BITMAP(_, _, _)), "first child should be BITMAP");
		Assert.isTrue(node.children[0].children[1].type.match(TEXT(_)), "second child should be TEXT");
		Assert.isTrue(node.children[1].type.match(POINT), "else block should be POINT wrapper");
		Assert.isTrue(node.children[1].conditionals.match(ConditionalElse(_)), "should have ConditionalElse");
		Assert.equals(1, node.children[1].children.length, "else block should have 1 child");
		Assert.isTrue(node.children[1].children[0].type.match(BITMAP(_, _, _)), "else child should be BITMAP");
	}

	@Test
	public function testConditionalBlockDefault() {
		var result = parseExpectingResult('
			#test programmable(state:[idle, hover, pressed]=idle) {
				@(state=>idle) bitmap(generated(color(10, 10, #666)));
				@(state=>hover) bitmap(generated(color(10, 10, #060)));
				@default {
					bitmap(generated(color(10, 10, #600)));
					text(m3x6, "DEF", white, center, 10):0,0;
				}
			}
		');
		Assert.notNull(result, "@default { ... } block should parse successfully");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		Assert.equals(3, node.children.length);
		Assert.isTrue(node.children[2].type.match(POINT), "default block should be POINT wrapper");
		Assert.isTrue(node.children[2].conditionals.match(ConditionalDefault), "should have ConditionalDefault");
		Assert.equals(2, node.children[2].children.length, "default block should have 2 children");
		Assert.isTrue(node.children[2].children[0].type.match(BITMAP(_, _, _)), "default first child should be BITMAP");
		Assert.isTrue(node.children[2].children[1].type.match(TEXT(_)), "default second child should be TEXT");
	}

	@Test
	public function testConditionalBlockElseIf() {
		var result = parseExpectingResult('
			#test programmable(mode:[a, b, c]=a) {
				@(mode=>a) {
					bitmap(generated(color(10, 10, #600)));
				}
				@else(mode=>b) {
					bitmap(generated(color(10, 10, #060)));
					text(m3x6, "B", white, center, 10):0,0;
				}
				@default {
					bitmap(generated(color(10, 10, #006)));
				}
			}
		');
		Assert.notNull(result, "@else(cond) { ... } block should parse successfully");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		Assert.equals(3, node.children.length);
		Assert.isTrue(node.children[0].conditionals.match(Conditional(_, _)), "first should be Conditional");
		Assert.isTrue(node.children[0].type.match(POINT), "first block should be POINT wrapper");
		Assert.equals(1, node.children[0].children.length, "first block should have 1 child");
		Assert.isTrue(node.children[0].children[0].type.match(BITMAP(_, _, _)), "first block child should be BITMAP");
		Assert.isTrue(node.children[1].type.match(POINT), "else-if block should be POINT wrapper");
		Assert.isTrue(node.children[1].conditionals.match(ConditionalElse(_)), "should have ConditionalElse with condition");
		Assert.equals(2, node.children[1].children.length, "else-if block should have 2 children");
		Assert.isTrue(node.children[1].children[0].type.match(BITMAP(_, _, _)), "else-if first child should be BITMAP");
		Assert.isTrue(node.children[1].children[1].type.match(TEXT(_)), "else-if second child should be TEXT");
		Assert.isTrue(node.children[2].conditionals.match(ConditionalDefault), "third should be ConditionalDefault");
		Assert.isTrue(node.children[2].type.match(POINT), "default block should be POINT wrapper");
		Assert.equals(1, node.children[2].children.length, "default block should have 1 child");
		Assert.isTrue(node.children[2].children[0].type.match(BITMAP(_, _, _)), "default child should be BITMAP");
	}

	@Test
	public function testConditionalBlockWithNestedConditionals() {
		var result = parseExpectingResult('
			#test programmable(mode:[a, b]=a, style:[dark, light]=dark) {
				@(mode=>a) {
					@(style=>dark) bitmap(generated(color(10, 10, #400)));
					@(style=>light) bitmap(generated(color(10, 10, #f66)));
					text(m3x6, "A", white, center, 10):0,0;
				}
				@else {
					bitmap(generated(color(10, 10, #060)));
				}
			}
		');
		Assert.notNull(result, "conditional block with inner @() should parse successfully");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		Assert.equals(2, node.children.length);
		Assert.equals(3, node.children[0].children.length, "block should have 3 children (2 conditional + 1 unconditional)");
		Assert.isTrue(node.children[0].children[0].conditionals.match(Conditional(_, _)), "first inner @() should be Conditional");
		Assert.isTrue(node.children[0].children[0].type.match(BITMAP(_, _, _)), "first inner child should be BITMAP");
		Assert.isTrue(node.children[0].children[1].conditionals.match(Conditional(_, _)), "second inner @() should be Conditional");
		Assert.isTrue(node.children[0].children[1].type.match(BITMAP(_, _, _)), "second inner child should be BITMAP");
		Assert.isTrue(node.children[0].children[2].conditionals.match(NoConditional), "text should be unconditional");
		Assert.isTrue(node.children[0].children[2].type.match(TEXT(_)), "unconditional child should be TEXT");
		Assert.isTrue(node.children[1].type.match(POINT), "else block should be POINT wrapper");
		Assert.equals(1, node.children[1].children.length, "else block should have 1 child");
		Assert.isTrue(node.children[1].children[0].type.match(BITMAP(_, _, _)), "else child should be BITMAP");
	}

	@Test
	public function testConditionalBlockInBlock() {
		var result = parseExpectingResult('
			#test programmable(tier:[free, paid, vip]=free, enabled:[yes, no]=yes) {
				@(tier=>free) {
					bitmap(generated(color(10, 10, #333)));
				}
				@else {
					@(enabled=>yes) {
						bitmap(generated(color(10, 10, #060)));
					}
					@else {
						bitmap(generated(color(10, 10, #600)));
					}
				}
			}
		');
		Assert.notNull(result, "block-in-block should parse successfully");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		Assert.equals(2, node.children.length);
		// Outer @else block contains inner conditional blocks
		final elseBlock = node.children[1];
		Assert.isTrue(elseBlock.type.match(POINT), "outer else should be POINT wrapper");
		Assert.equals(2, elseBlock.children.length, "outer else should have 2 children (inner conditional blocks)");
		Assert.isTrue(elseBlock.children[0].conditionals.match(Conditional(_, _)), "inner first should be Conditional");
		Assert.isTrue(elseBlock.children[0].type.match(POINT), "inner conditional block should be POINT");
		Assert.equals(1, elseBlock.children[0].children.length, "inner conditional block should have 1 child");
		Assert.isTrue(elseBlock.children[0].children[0].type.match(BITMAP(_, _, _)), "inner conditional child should be BITMAP");
		Assert.isTrue(elseBlock.children[1].conditionals.match(ConditionalElse(_)), "inner second should be ConditionalElse");
		Assert.isTrue(elseBlock.children[1].type.match(POINT), "inner else block should be POINT");
		Assert.equals(1, elseBlock.children[1].children.length, "inner else block should have 1 child");
		Assert.isTrue(elseBlock.children[1].children[0].type.match(BITMAP(_, _, _)), "inner else child should be BITMAP");
	}

	@Test
	public function testConditionalBlockMixedWithSingleElement() {
		var result = parseExpectingResult('
			#test programmable(state:[idle, hover, pressed]=idle) {
				@(state=>idle) bitmap(generated(color(10, 10, #666)));
				@else(state=>hover) {
					bitmap(generated(color(10, 10, #060)));
					text(m3x6, "HOVER", white, center, 10):0,0;
				}
				@default bitmap(generated(color(10, 10, #600)));
			}
		');
		Assert.notNull(result, "mixed single-element and block conditionals should parse successfully");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		Assert.equals(3, node.children.length);
		Assert.isTrue(node.children[0].conditionals.match(Conditional(_, _)), "first is single-element Conditional");
		Assert.isTrue(node.children[0].type.match(BITMAP(_, _, _)), "first should be BITMAP directly");
		Assert.isTrue(node.children[1].type.match(POINT), "second is block else-if");
		Assert.isTrue(node.children[1].conditionals.match(ConditionalElse(_)), "second has ConditionalElse");
		Assert.equals(2, node.children[1].children.length, "block should have 2 children");
		Assert.isTrue(node.children[1].children[0].type.match(BITMAP(_, _, _)), "block first child should be BITMAP");
		Assert.isTrue(node.children[1].children[1].type.match(TEXT(_)), "block second child should be TEXT");
		Assert.isTrue(node.children[2].conditionals.match(ConditionalDefault), "third is single-element default");
		Assert.isTrue(node.children[2].type.match(BITMAP(_, _, _)), "third should be BITMAP directly");
	}

	@Test
	public function testBareBlockWithoutConditionalFails() {
		var error = parseExpectingError('
			#test programmable(mode:[a, b]=a) {
				{
					bitmap(generated(color(10, 10, #f00)));
				}
			}
		');
		Assert.notNull(error, "bare { ... } without conditional should fail");
	}

	// ===== @switch negative tests =====

	@Test
	public function testSwitchAtRootLevel() {
		var error = parseExpectingError('
			#test programmable() {
				pos: 0, 0
			}
			@switch(x) {
				a: bitmap(generated(color(10, 10, #f00)));
			}
		');
		Assert.notNull(error, "@switch at root level should fail");
		Assert.stringContains("root", error);
	}

	@Test
	public function testSwitchEmptyBlock() {
		var error = parseExpectingError('
			#test programmable(state:[a, b]=a) {
				@switch(state) {
				}
			}
		');
		Assert.notNull(error, "@switch with empty block should fail");
		Assert.stringContains("at least one arm", error);
	}

	@Test
	public function testSwitchMissingParentheses() {
		var error = parseExpectingError('
			#test programmable(state:[a, b]=a) {
				@switch {
					a: bitmap(generated(color(10, 10, #f00)));
				}
			}
		');
		Assert.notNull(error, "@switch without parentheses should fail");
	}

	@Test
	public function testSwitchMissingBrace() {
		var error = parseExpectingError('
			#test programmable(state:[a, b]=a) {
				@switch(state)
					a: bitmap(generated(color(10, 10, #f00)));
			}
		');
		Assert.notNull(error, "@switch without opening brace should fail");
	}

	@Test
	public function testSwitchCombinedWithAlpha() {
		var error = parseExpectingError('
			#test programmable(state:[a, b]=a) {
				@alpha(0.5) @switch(state) {
					a: bitmap(generated(color(10, 10, #f00)));
				}
			}
		');
		Assert.notNull(error, "@switch combined with @alpha should fail");
		Assert.stringContains("cannot be combined", error);
	}

	@Test
	public function testSwitchCombinedWithScale() {
		var error = parseExpectingError('
			#test programmable(state:[a, b]=a) {
				@scale(2) @switch(state) {
					a: bitmap(generated(color(10, 10, #f00)));
				}
			}
		');
		Assert.notNull(error, "@switch combined with @scale should fail");
		Assert.stringContains("cannot be combined", error);
	}

	@Test
	public function testSwitchCombinedWithConditional() {
		var error = parseExpectingError('
			#test programmable(state:[a, b]=a, x:bool=true) {
				@(x=>true) @switch(state) {
					a: bitmap(generated(color(10, 10, #f00)));
				}
			}
		');
		Assert.notNull(error, "@switch combined with @() conditional should fail");
		Assert.stringContains("cannot be combined", error);
	}

	@Test
	public function testSwitchArmMissingBody() {
		var error = parseExpectingError('
			#test programmable(state:[a, b]=a) {
				@switch(state) {
					a
				}
			}
		');
		Assert.notNull(error, "@switch arm without : or { should fail");
	}

	@Test
	public function testSwitchUndefinedParameter() {
		var error = parseExpectingError('
			#test programmable(state:[a, b]=a) {
				@switch(typo) {
					a: bitmap(generated(color(10, 10, #f00)));
				}
			}
		');
		Assert.notNull(error, "@switch with undefined parameter should fail");
		Assert.stringContains("does not have definition", error);
	}

	@Test
	public function testSwitchRangeNonInteger() {
		var error = parseExpectingError('
			#test programmable(level:uint=0) {
				@switch(level) {
					foo..10: bitmap(generated(color(10, 10, #f00)));
				}
			}
		');
		Assert.notNull(error, "@switch range with non-integer boundary should fail");
		Assert.stringContains("expected integer", error);
	}

	@Test
	public function testSwitchDuplicateDefault() {
		var error = parseExpectingError('
			#test programmable(state:[idle, active]=idle) {
				@switch(state) {
					idle: bitmap(generated(color(10, 10, #666)));
					default: bitmap(generated(color(10, 10, #060)));
					default: bitmap(generated(color(10, 10, #600)));
				}
			}
		');
		Assert.notNull(error, "@switch with multiple default arms should fail");
		Assert.stringContains("multiple default", error);
	}

	@Test
	public function testUnterminatedBlockCommentAtEof() {
		var error = parseExpectingError('
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))): 0,0
			}
			/*
		');
		Assert.notNull(error, "Should throw error for unterminated block comment at EOF");
		Assert.stringContains("Unterminated block comment", error);
	}

	@Test
	public function testAConditionExpressionUsesLoopVariablesAndCompares() {
		final ok = parseExpectingError("
			#test programmable(n:uint=4) {
				repeatable($b, range(0, $n)) {
					@($b % 2 == 0) bitmap(generated(color(4, 4, #f00))): 0, 0
					@($b * 2 + 1 > 3, n => 4) bitmap(generated(color(4, 4, #f00))): 0, 0
				}
			}
		");
		Assert.isNull(ok, "an expression of a loop variable, beside a parameter's test");
		final parameter = parseExpectingError("
			#test programmable(n:uint=4) {
				repeatable($b, range(0, 3)) {
					@($n % 2 == 0) bitmap(generated(color(4, 4, #f00))): 0, 0
				}
			}
		");
		Assert.notNull(parameter);
		if (parameter != null) Assert.stringContains("loop variables", parameter);
		final mixed = parseExpectingError("
			#test programmable(n:uint=4) {
				repeatable($b, range(0, 3)) {
					@($b + $n == 3) bitmap(generated(color(4, 4, #f00))): 0, 0
				}
			}
		");
		Assert.notNull(mixed, "a parameter inside the expression");
		if (mixed != null) Assert.stringContains("$n is a parameter", mixed);
		final noCompare = parseExpectingError("
			#test programmable() {
				repeatable($b, range(0, 3)) {
					@($b % 2) bitmap(generated(color(4, 4, #f00))): 0, 0
				}
			}
		");
		Assert.notNull(noCompare);
		if (noCompare != null) Assert.stringContains("compares", noCompare);
		final twice = parseExpectingError("
			#test programmable() {
				repeatable($b, range(0, 3)) {
					@($b % 2 == 0, $b > 1) bitmap(generated(color(4, 4, #f00))): 0, 0
				}
			}
		");
		Assert.notNull(twice, "two tests of one loop variable in one condition");
		if (twice != null) Assert.stringContains("one expression", twice);
	}

	@Test
	public function testStackedConditionalsThrowsError() {
		var error = parseExpectingError('
			#test programmable(paramA:uint=0, paramB:uint=0) {
				@(paramA > 0) @(paramB > 0) bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		');
		Assert.notNull(error, "stacked @() @() should throw error");
		Assert.stringContains("stacked conditionals", error);
	}

	@Test
	public function testStackedIfAndBareConditionalThrowsError() {
		var error = parseExpectingError('
			#test programmable(paramA:uint=0, paramB:uint=0) {
				@if(paramA > 0) @(paramB > 0) bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		');
		Assert.notNull(error, "stacked @if() @() should throw error");
		Assert.stringContains("stacked conditionals", error);
	}

	@Test
	public function testStackedAllAndAnyThrowsError() {
		var error = parseExpectingError('
			#test programmable(paramA:uint=0, paramB:uint=0) {
				@all(paramA > 0) @any(paramB > 0) bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		');
		Assert.notNull(error, "stacked @all() @any() should throw error");
		Assert.stringContains("stacked conditionals", error);
	}

	@Test
	public function testAnyParsesSuccessfully() {
		var result = parseExpectingResult('
			#test programmable(mode:[a, b]=a, style:[dark, light]=dark) {
				@any(mode=>a, style=>dark) bitmap(generated(color(10, 10, #f00))): 0, 0
				@else bitmap(generated(color(10, 10, #0f0))): 0, 0
			}
		');
		Assert.notNull(result, "@any() should parse successfully");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		Assert.equals(2, node.children.length);
		switch (node.children[0].conditionals) {
			case Conditional(map, anyMode):
				Assert.isTrue(map.exists("mode"), "@any should have mode param");
				Assert.isTrue(map.exists("style"), "@any should have style param");
				Assert.isTrue(anyMode, "@any should be anyMode=true (OR semantics)");
			default:
				Assert.fail("expected Conditional");
		}
	}

	@Test
	public function testAllParsesSuccessfully() {
		var result = parseExpectingResult('
			#test programmable(mode:[a, b]=a, style:[dark, light]=dark) {
				@all(mode=>a, style=>dark) bitmap(generated(color(10, 10, #f00))): 0, 0
				@default bitmap(generated(color(10, 10, #0f0))): 0, 0
			}
		');
		Assert.notNull(result, "@all() should parse successfully");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		Assert.equals(2, node.children.length);
		switch (node.children[0].conditionals) {
			case Conditional(map, anyMode):
				Assert.isTrue(map.exists("mode"), "@all should have mode param");
				Assert.isTrue(map.exists("style"), "@all should have style param");
				Assert.isFalse(anyMode, "@all should be anyMode=false (AND semantics)");
			default:
				Assert.fail("expected Conditional");
		}
	}

	@Test
	public function testAnyWithOtherModifiers() {
		var result = parseExpectingResult('
			#test programmable(mode:[a, b]=a) {
				@any(mode=>a) @alpha(0.5) bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		');
		Assert.notNull(result, "@any() combined with @alpha() should parse");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		Assert.equals(1, node.children.length);
		Assert.isTrue(node.children[0].conditionals.match(Conditional(_, _)), "should have Conditional");
	}

	@Test
	public function testAnyMissingParen() {
		var error = parseExpectingError("
			#test programmable(status:[idle,hover]=idle) {
				@any bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		");
		Assert.notNull(error, "Should throw error for @any without parens");
		Assert.isTrue(error.indexOf("(") >= 0 || error.indexOf("expected") >= 0 || error.indexOf("paren") >= 0,
			'Error should mention expected parenthesis, got: $$error');
	}

	@Test
	public function testAnyUnknownParam() {
		var error = parseExpectingError("
			#test programmable(status:[idle,hover]=idle) {
				@any(unknown=>value) bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		");
		Assert.notNull(error, "Should throw error for @any with undefined parameter");
		Assert.isTrue(error.indexOf("unknown") >= 0 || error.indexOf("Unknown") >= 0 || error.indexOf("param") >= 0,
			'Error should mention the unknown parameter, got: $$error');
	}

	@Test
	public function testAnyWithElse() {
		var success = parseExpectingSuccess("
			#test programmable(status:[idle,hover]=idle) {
				@any(status=>hover) bitmap(generated(color(10, 10, #f00))): 0, 0
				@else bitmap(generated(color(20, 20, #00f))): 0, 0
			}
		");
		Assert.isTrue(success, "@any with @else should parse successfully");
	}

	@Test
	public function testIfstrictRemovedThrowsError() {
		var error = parseExpectingError('
			#test programmable(mode:[a, b]=a, style:[dark, light]=dark) {
				@ifstrict(mode=>a, style=>dark) bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		');
		Assert.notNull(error, "@ifstrict should no longer be recognized");
	}

	// ===== Bug P1: Negative hex integer in EAny context =====
	// parseAnything() (EAny) merges TInteger|THexInteger and calls stringToInt(n)
	// without prepending "0x". Compare parseIntegerOrReference which splits the cases.
	// So -0xFF resolves "FF".toInt() → null/0 instead of -255.
	@Test
	public function testNegativeHexInteractiveMetadata() {
		var result = parseExpectingResult('
			#test programmable() {
				interactive(10, 10, "hit", threshold => -0xFF): 0, 0
			}
		');
		Assert.notNull(result, "Parse should succeed");
		var node = result.nodes.get("test");
		Assert.notNull(node);
		Assert.equals(1, node.children.length);
		var interactive = node.children[0];
		Assert.isTrue(interactive.type.match(INTERACTIVE(_, _, _, _, _)), "child should be INTERACTIVE");

		switch interactive.type {
			case INTERACTIVE(_, _, _, _, metadata):
				Assert.notNull(metadata);
				Assert.equals(1, metadata.length);
				var entry = metadata[0];
				switch entry.value {
					case RVInteger(n):
						Assert.equals(-255, n, 'Expected -0xFF to resolve to -255, got $n');
					default:
						Assert.fail('Expected RVInteger, got ' + entry.value);
				}
			default:
				Assert.fail("Expected INTERACTIVE");
		}
	}

	// ===== Bug P2: Unterminated double-quoted string silently succeeds =====
	// Double-quoted string tokenizer has no EOF check — when closing " is missing,
	// the loop exits at EOF and returns a TQuotedString with partial content,
	// producing confusing downstream errors. Single-quoted path (line 319-321)
	// correctly throws "Unterminated string".
	@Test
	public function testUnterminatedDoubleQuotedString() {
		var error = parseExpectingError('
			#test programmable() {
				text(dd, "unterminated string here, #ffffffff): 0, 0
			}
		');
		Assert.notNull(error, "Should throw error for unterminated double-quoted string");
		Assert.isTrue(error.indexOf("Unterminated string") >= 0,
			'Error should mention unterminated string, got: $error');
	}

	@Test
	public function testUnterminatedDoubleQuotedStringAtEof() {
		var error = parseExpectingError('
			#test programmable() {
				text(dd, "unterminated');
		Assert.notNull(error, "Should throw error when EOF reached inside a double-quoted string");
		Assert.isTrue(error.indexOf("Unterminated string") >= 0,
			'Error should mention unterminated string, got: $error');
	}

	// ===== @final as conditional key — rejected at parse time =====
	// @final constants have no runtime value slot — matchSingleCondition (runtime) has no
	// ExpressionAlias case and codegen's condMapToExpr generates a reference to a non-existent
	// field. Must be rejected at parse time with a clear, actionable message naming the @final.

	@Test
	public function testFinalAsConditionalKeyRejected() {
		var error = parseExpectingError('
			#test programmable(mode:[on,off]=on) {
				@final MY_FINAL = 3
				@(MY_FINAL => 3) bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		');
		Assert.notNull(error, "Should reject @final as conditional key");
		Assert.isTrue(error.indexOf("MY_FINAL") >= 0,
			'Error should name the offending @final "MY_FINAL", got: $error');
		Assert.isTrue(error.indexOf("@final") >= 0,
			'Error should mention "@final" to explain what is wrong, got: $error');
	}

	@Test
	public function testFinalAsIfConditionalKeyRejected() {
		var error = parseExpectingError('
			#test programmable(mode:[on,off]=on) {
				@final MY_FINAL = 3
				@if(MY_FINAL => 3) bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		');
		Assert.notNull(error, "Should reject @final as @if conditional key");
		Assert.isTrue(error.indexOf("MY_FINAL") >= 0,
			'Error should name the offending @final "MY_FINAL", got: $error');
		Assert.isTrue(error.indexOf("@final") >= 0,
			'Error should mention "@final", got: $error');
	}

	@Test
	public function testFinalAsAnyConditionalKeyRejected() {
		var error = parseExpectingError('
			#test programmable(mode:[on,off]=on) {
				@final MY_FINAL = 3
				@any(MY_FINAL => 3, mode => on) bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		');
		Assert.notNull(error, "Should reject @final used as key inside @any(...)");
		Assert.isTrue(error.indexOf("MY_FINAL") >= 0,
			'Error should name the offending @final "MY_FINAL", got: $error');
		Assert.isTrue(error.indexOf("@final") >= 0,
			'Error should mention "@final", got: $error');
	}

	@Test
	public function testFinalAsAllConditionalKeyRejected() {
		var error = parseExpectingError('
			#test programmable(mode:[on,off]=on) {
				@final MY_FINAL = 3
				@all(MY_FINAL => 3, mode => on) bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		');
		Assert.notNull(error, "Should reject @final used as key inside @all(...)");
		Assert.isTrue(error.indexOf("MY_FINAL") >= 0,
			'Error should name the offending @final "MY_FINAL", got: $error');
		Assert.isTrue(error.indexOf("@final") >= 0,
			'Error should mention "@final", got: $error');
	}

	@Test
	public function testFinalAsElseConditionalKeyRejected() {
		var error = parseExpectingError('
			#test programmable(mode:[on,off]=on) {
				@final MY_FINAL = 3
				@(mode => on) bitmap(generated(color(10, 10, #f00))): 0, 0
				@else(MY_FINAL => 3) bitmap(generated(color(20, 20, #00f))): 0, 20
			}
		');
		Assert.notNull(error, "Should reject @final used as key inside @else(...)");
		Assert.isTrue(error.indexOf("MY_FINAL") >= 0,
			'Error should name the offending @final "MY_FINAL", got: $error');
		Assert.isTrue(error.indexOf("@final") >= 0,
			'Error should mention "@final", got: $error');
	}

	@Test
	public function testFinalAsSwitchKeyRejected() {
		var error = parseExpectingError('
			#test programmable(mode:[on,off]=on) {
				@final MY_FINAL = 3
				@switch(MY_FINAL) {
					3: bitmap(generated(color(10, 10, #f00))): 0, 0
					default: bitmap(generated(color(20, 20, #00f))): 0, 0
				}
			}
		');
		Assert.notNull(error, "Should reject @final as @switch key");
		Assert.isTrue(error.indexOf("MY_FINAL") >= 0,
			'Error should name the offending @final "MY_FINAL", got: $error');
		Assert.isTrue(error.indexOf("@final") >= 0,
			'Error should mention "@final", got: $error');
	}

	@Test
	public function testFinalWithNonLiteralRhsAsConditionalKeyRejected() {
		// @final with non-literal RHS (e.g. referencing another param) is NOT tracked in
		// activeFinals (only literal-RHS @finals are). The rejection must still apply — the
		// parser must reject ALL @finals as conditional keys regardless of RHS literalness.
		var error = parseExpectingError("
			#test programmable(x:uint=10, mode:[on,off]=on) {
				@final DERIVED = $x * 2
				@(DERIVED => 20) bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		");
		Assert.notNull(error, "Should reject @final with non-literal RHS as conditional key");
		Assert.isTrue(error.indexOf("DERIVED") >= 0,
			'Error should name the offending @final "DERIVED", got: $error');
		Assert.isTrue(error.indexOf("@final") >= 0,
			'Error should mention "@final", got: $error');
	}

	// ===== pixelOutline smoothColor flag parser tests =====

	static function findFirstPixelOutlineFilter(node:Null<Node>):Null<FilterType> {
		if (node == null) return null;
		if (node.filter != null) {
			switch node.filter {
				case FilterPixelOutline(_, _): return node.filter;
				default:
			}
		}
		for (child in node.children) {
			final hit = findFirstPixelOutlineFilter(child);
			if (hit != null) return hit;
		}
		return null;
	}

	@Test
	public function testPixelOutlineKnockoutWithoutSmoothColor() {
		final result = parseExpectingResult('
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))) {
					filter: pixelOutline(knockout, #ff0000, 0.5)
					pos: 0,0
				}
			}
		');
		Assert.notNull(result, "parse should succeed");
		final filter = findFirstPixelOutlineFilter(result.nodes.get("test"));
		Assert.notNull(filter, "expected a FilterPixelOutline node");
		switch filter {
			case FilterPixelOutline(POKnockout(_, _), smoothColor):
				Assert.isFalse(smoothColor, "smoothColor must default to false when keyword is absent");
			default:
				Assert.fail('expected FilterPixelOutline(POKnockout(...), false), got $filter');
		}
	}

	@Test
	public function testPixelOutlineKnockoutWithSmoothColor() {
		final result = parseExpectingResult('
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))) {
					filter: pixelOutline(knockout, #ff0000, 0.5, smoothColor)
					pos: 0,0
				}
			}
		');
		Assert.notNull(result, "parse should succeed");
		final filter = findFirstPixelOutlineFilter(result.nodes.get("test"));
		Assert.notNull(filter, "expected a FilterPixelOutline node");
		switch filter {
			case FilterPixelOutline(POKnockout(_, _), smoothColor):
				Assert.isTrue(smoothColor, "trailing smoothColor keyword must set the flag to true");
			default:
				Assert.fail('expected FilterPixelOutline(POKnockout(...), true), got $filter');
		}
	}

	@Test
	public function testPixelOutlineInlineColorWithSmoothColor() {
		final result = parseExpectingResult('
			#test programmable() {
				bitmap(generated(color(10, 10, #f00))) {
					filter: pixelOutline(inlineColor, #ff0000, #00ff00, smoothColor)
					pos: 0,0
				}
			}
		');
		Assert.notNull(result, "parse should succeed");
		final filter = findFirstPixelOutlineFilter(result.nodes.get("test"));
		Assert.notNull(filter, "expected a FilterPixelOutline node");
		switch filter {
			case FilterPixelOutline(POInlineColor(_, _), smoothColor):
				Assert.isTrue(smoothColor, "trailing smoothColor keyword must set the flag for inlineColor mode too");
			default:
				Assert.fail('expected FilterPixelOutline(POInlineColor(...), true), got $filter');
		}
	}

	// ===== Unknown enum value in a conditional must be rejected at parse time =====
	// A typo'd enum member in a multi-value / pipe conditional otherwise diverges between
	// builder (silently never matches) and codegen (matches enum index 0). Reject it instead.

	@Test
	public function testMultiValueMatchConditionalRejectsUnknownEnumValue() {
		var error = parseExpectingError('
			#test programmable(status:[normal,hover,pressed]=normal) {
				@(status => [normal, hbover]) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(error, "Unknown enum value in @(p => [..]) should be rejected at parse time");
		Assert.isTrue(error.indexOf("hbover") >= 0,
			'Error should name the offending value "hbover", got: $error');
	}

	// ===== Parameterized slot bodies: enclosing @final constants stay in scope =====
	// @final is an immutable named constant of the enclosing programmable body. Slot
	// bodies are an isolated PARAMETER scope (enclosing params stay invisible — a slot
	// rebuild only receives its own params), but constants are safe to share and the
	// builder already merges them into the slot's param map at build time.

	@Test
	public function testSlotBodyCanReferenceEnclosingFinal() {
		var success = parseExpectingSuccess("
			#test programmable(x:uint=5) {
				@final OFF = 7
				#s slot(v:int=0) {
					bitmap(generated(color(10, 10, #f00))): $OFF, 0
				}
			}
		");
		Assert.isTrue(success, "enclosing @final constant should be referenceable inside a parameterized slot body");
	}

	@Test
	public function testSlotBodyStillRejectsEnclosingParam() {
		// Guard: the param isolation is intentional (slot rebuilds only carry slot
		// params) and must survive the @final scope change.
		var error = parseExpectingError("
			#test programmable(x:uint=5) {
				#s slot(v:int=0) {
					bitmap(generated(color(10, 10, #f00))): $x, 0
				}
			}
		");
		Assert.notNull(error, "enclosing programmable params must stay invisible inside a parameterized slot body");
		Assert.isTrue(error.indexOf("unknown variable") >= 0,
			'Error should mention unknown variable, got: $error');
	}

	@Test
	public function testMultiValueNegatedConditionalRejectsUnknownEnumValue() {
		var error = parseExpectingError('
			#test programmable(status:[normal,hover,pressed]=normal) {
				@(status != [normal, hbover]) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(error, "Unknown enum value in @(p != [..]) should be rejected at parse time");
		Assert.isTrue(error.indexOf("hbover") >= 0,
			'Error should name the offending value "hbover", got: $error');
	}

	@Test
	public function testSwitchPipeArmRejectsUnknownEnumValue() {
		var error = parseExpectingError('
			#test programmable(status:[normal,hover,pressed]=normal) {
				@switch(status) {
					normal | hbover { bitmap(generated(color(10, 10, #f00))): 0,0 }
					default { bitmap(generated(color(20, 20, #00f))): 0,0 }
				}
			}
		');
		Assert.notNull(error, "Unknown enum value in @switch pipe arm should be rejected at parse time");
		Assert.isTrue(error.indexOf("hbover") >= 0,
			'Error should name the offending value "hbover", got: $error');
	}

	// Single-value forms must reject typo'd enum members too: they otherwise route through
	// stringToConditional → CoStringValue, which the builder silently never matches and codegen
	// turns into an Int == String compile error (the same divergence the multi-value tests guard).

	@Test
	public function testSingleValueMatchConditionalRejectsUnknownEnumValue() {
		var error = parseExpectingError('
			#test programmable(status:[normal,hover,pressed]=normal) {
				@(status => hbover) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(error, "Unknown enum value in @(p => value) should be rejected at parse time");
		Assert.isTrue(error.indexOf("hbover") >= 0,
			'Error should name the offending value "hbover", got: $error');
	}

	@Test
	public function testSingleValueNegatedConditionalRejectsUnknownEnumValue() {
		var error = parseExpectingError('
			#test programmable(status:[normal,hover,pressed]=normal) {
				@(status != hbover) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(error, "Unknown enum value in @(p != value) should be rejected at parse time");
		Assert.isTrue(error.indexOf("hbover") >= 0,
			'Error should name the offending value "hbover", got: $error');
	}

	@Test
	public function testSwitchSingleArmRejectsUnknownEnumValue() {
		var error = parseExpectingError('
			#test programmable(status:[normal,hover,pressed]=normal) {
				@switch(status) {
					hbover: bitmap(generated(color(10, 10, #f00))): 0,0
					default { bitmap(generated(color(20, 20, #00f))): 0,0 }
				}
			}
		');
		Assert.notNull(error, "Unknown enum value in @switch single-value arm should be rejected at parse time");
		Assert.isTrue(error.indexOf("hbover") >= 0,
			'Error should name the offending value "hbover", got: $error');
	}

	// Float params support comparison/range conditionals but NOT equality (=>) — float
	// equality is unreliable and the codegen/builder backends diverge on it. Rejected at
	// parse time, consistent with @switch already rejecting float parameters.
	public function testFloatParamEqualityConditionalRejected() {
		var error = parseExpectingError('
			#test programmable(weight:float=1.0) {
				@(weight => 1) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(error, "@(floatParam => N) equality must be rejected at parse time");
		if (error != null)
			Assert.isTrue(error.toLowerCase().indexOf("float") >= 0,
				'Float equality reject message should mention float; got: $error');
	}

	public function testFloatParamNegatedEqualityConditionalRejected() {
		var error = parseExpectingError('
			#test programmable(weight:float=1.0) {
				@(weight != 1) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(error, "@(floatParam != N) equality must be rejected at parse time");
	}

	public function testFloatParamComparisonConditionalStillParses() {
		Assert.isTrue(parseExpectingSuccess('
			#test programmable(weight:float=1.0) {
				@(weight >= 1) bitmap(generated(color(10, 10, #f00))): 0,0
				@(weight => 0..2) bitmap(generated(color(10, 10, #0f0))): 0,0
			}
		'), "@(floatParam >= N) and @(floatParam => a..b) must still parse");
	}

	// Numeric params (int / uint / range / hexDirection / gridDirection) only match numeric
	// conditional values, and bool params only match true/false. A non-numeric / non-boolean
	// string routed through stringToConditional → CoStringValue, which the builder silently never
	// matched and codegen turned into an `Int == String` compile error that broke the whole @:manim
	// build. Rejected at parse time, symmetric with the float-equality and unknown-enum guards above.

	@Test
	public function testNumericParamRejectsNonNumericConditionalValue() {
		var error = parseExpectingError('
			#test programmable(hp:0..100=50) {
				@(hp => foo) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(error, "@(numericParam => nonNumericString) must be rejected at parse time, not routed to a never-matching/compile-error string conditional");
		if (error != null)
			Assert.isTrue(error.indexOf("foo") >= 0, 'Error should name the offending value "foo", got: $error');
	}

	@Test
	public function testNumericParamRejectsNonNumericQuotedConditionalValue() {
		var error = parseExpectingError('
			#test programmable(hp:int=50) {
				@(hp => "foo") bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(error, "@(intParam => \"foo\") quoted string must be rejected at parse time");
	}

	@Test
	public function testNumericParamRejectsNonNumericSwitchArm() {
		var error = parseExpectingError('
			#test programmable(hp:int=50) {
				@switch(hp) {
					foo: bitmap(generated(color(10, 10, #f00))): 0,0
					default { bitmap(generated(color(20, 20, #00f))): 0,0 }
				}
			}
		');
		Assert.notNull(error, "non-numeric @switch arm on a numeric param must be rejected at parse time");
		if (error != null)
			Assert.isTrue(error.indexOf("foo") >= 0, 'Error should name the offending value "foo", got: $error');
	}

	@Test
	public function testNumericParamRejectsNonNumericBracketValue() {
		var error = parseExpectingError('
			#test programmable(hp:int=50) {
				@(hp => [foo, bar]) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(error, "@(numericParam => [nonNumeric, ...]) multi-value must be rejected at parse time");
	}

	@Test
	public function testBoolParamRejectsNonBooleanConditionalValue() {
		var error = parseExpectingError('
			#test programmable(on:bool=true) {
				@(on => maybe) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(error, "@(boolParam => nonBoolean) must be rejected at parse time");
		if (error != null)
			Assert.isTrue(error.indexOf("maybe") >= 0, 'Error should name the offending value "maybe", got: $error');
	}

	// Controls: valid numeric / bool conditional values must still parse (guard against over-rejection).
	@Test
	public function testNumericParamAcceptsNumericConditionalValue() {
		Assert.isTrue(parseExpectingSuccess('
			#test programmable(hp:0..100=50) {
				@(hp => 50) bitmap(generated(color(10, 10, #f00))): 0,0
				@(hp => [10, 20]) bitmap(generated(color(10, 10, #0f0))): 0,0
			}
		'), "numeric conditional values (single and bracket) must still parse");
	}

	@Test
	public function testBoolParamAcceptsBooleanConditionalValue() {
		Assert.isTrue(parseExpectingSuccess('
			#test programmable(on:bool=true) {
				@(on => true) bitmap(generated(color(10, 10, #f00))): 0,0
				@(on => false) bitmap(generated(color(10, 10, #0f0))): 0,0
			}
		'), "boolean conditional values (true/false) must still parse");
	}

	// ==================== Duplicate top-level names must be rejected ====================
	// A second declaration with the same name silently overwrites the first
	// today (map.set with no exists() check) — typos and copy-paste mistakes
	// vanish without a diagnostic. Parameters, settings, and record fields
	// already reject duplicates; these registries must match.

	@Test
	public function testDuplicatePathNameIsRejected() {
		var error = parseExpectingError('
			paths {
				#route path { lineTo(100, 0) }
				#route path { lineTo(0, 100) }
			}
			#test programmable() { bitmap(generated(color(1, 1, #000))): 0,0 }
		');
		Assert.notNull(error, "two paths named #route must be a parse error — the second silently overwrites the first today");
	}

	@Test
	public function testDuplicateCurveNameIsRejected() {
		var error = parseExpectingError('
			curves {
				#ease curve { easing: easeInQuad }
				#ease curve { easing: easeOutQuad }
			}
			#test programmable() { bitmap(generated(color(1, 1, #000))): 0,0 }
		');
		Assert.notNull(error, "two curves named #ease must be a parse error — the second silently overwrites the first today");
	}

	@Test
	public function testDuplicateLayoutNameIsRejected() {
		var error = parseExpectingError('
			layouts {
				#spot list {
					point: 10, 10
				}
				#spot list {
					point: 20, 20
				}
			}
			#test programmable() { bitmap(generated(color(1, 1, #000))): 0,0 }
		');
		Assert.notNull(error, "two layout entries named #spot must be a parse error — the second silently overwrites the first today");
	}

	// ==================== Unknown characters must not be silently skipped ====================

	@Test
	public function testManimLexerRejectsUnknownCharacters() {
		var error = parseExpectingError('
			#test programmable() {
				` bitmap(generated(color(10, 10, #f00))): 0,0
			}
		');
		Assert.notNull(error, "an unknown character (backtick) must produce a lexer error, not be silently skipped");
	}

	// ==================== flags conditionals: non-numeric values ====================

	@Test
	public function testFlagsParamRejectsNonNumericConditionalValue() {
		// Same divergence class the PPTBool/PPTInt/PPTFloat guards were added
		// for: a non-numeric flags value falls to CoStringValue — the builder
		// silently never matches while codegen emits an Int == String compile
		// error that breaks the whole @:manim build.
		var error = parseExpectingError("
			#test programmable(f:flags(4)=0) {
				@(f => banana) bitmap(generated(color(10, 10, #f00))): 0,0
			}
		");
		Assert.notNull(error, "@(flagsParam => nonNumeric) must be rejected at parse time");
	}

	// ==================== Coordinate X expression parity with Y ====================

	@Test
	public function testCoordinateXAcceptsGridPropertyExpression() {
		// $grid.width parses as the Y coordinate but not as the X coordinate —
		// parseXY handles the two positions asymmetrically. Both must accept the
		// same coordinate expressions.
		Assert.isTrue(parseExpectingSuccess("
			#test programmable() {
				grid: 10, 10
				bitmap(generated(color(10, 10, #f00))): $grid.width, 5
			}
		"), "$grid.width must be accepted as the X coordinate (it already parses as Y)");
	}

	// ===== Parameterized slot without a {} body must not leak its param scope =====
	// The slot case saves the enclosing scope and installs the slot's param scope, but the
	// restore only runs in the `{` body branch. A bodyless parameterized slot (`: x,y` or `;`
	// terminator) leaves the slot scope installed, so siblings lose the enclosing
	// programmable's params, loop vars, and @finals.

	@Test
	public function testParameterizedSlotWithoutBodyKeepsOuterParamScope() {
		Assert.isTrue(parseExpectingSuccess("
			#test programmable(title:string=\"hi\") {
				#s slot(p:[a,b]=a): 0, 0
				text(dd, $title, #ffffff): 0, 10
			}
		"), "sibling after a bodyless parameterized slot (positioned form) must still see outer params");
		Assert.isTrue(parseExpectingSuccess("
			#test programmable(title:string=\"hi\") {
				#s slot(p:[a,b]=a);
				text(dd, $title, #ffffff): 0, 10
			}
		"), "sibling after a bodyless parameterized slot (semicolon form) must still see outer params");
	}

	// ===== Multi-line ${...} interpolation must keep lexer line numbers in sync =====
	// The ${...} code scan advances over newlines without bumping the lexer's line counter,
	// so every token after the string reports a stale line number.

	@Test
	public function testMultilineInterpolationKeepsLineNumbersInSync() {
		// Source line 6 holds the bogus element; the interpolation spans lines 3-5.
		var error = parseRawExpectingError("version: 1.0\n#t programmable(a:int=5) {\n\t@final S = '${\n$a\n}'\n\tbogus_element_xyz(1)\n}");
		Assert.notNull(error, "bogus element should produce a parse error");
		Assert.isTrue(error.indexOf("test-input:6:") >= 0,
			'Error must be reported on line 6 (the bogus element), got: $error');
	}

	// ===== @ modifiers must not be silently discarded =====
	// A conditional in front of @final / transition{} / settings{} parses fine and is then
	// silently thrown away; #name in front of @switch is likewise dropped. All must be
	// parse errors — the author asked for something the parser cannot honor.

	@Test
	public function testConditionalOnFinalRejected() {
		var error = parseExpectingError('
			#test programmable(mode:[on,off]=on) {
				@(mode => on) @final X = 3
				bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		');
		Assert.notNull(error, "@(cond) @final must be a parse error, not a silently unconditional @final");
		if (error != null)
			Assert.isTrue(error.indexOf("@final") >= 0, 'Error should mention @final, got: $error');
	}

	@Test
	public function testConditionalOnTransitionBlockRejected() {
		var error = parseExpectingError('
			#test programmable(mode:[on,off]=on) {
				@(mode => on) transition { mode: fade(0.1) }
				bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		');
		Assert.notNull(error, "@(cond) transition {} must be a parse error, not silently unconditional");
		if (error != null)
			Assert.isTrue(error.indexOf("transition") >= 0, 'Error should mention transition, got: $error');
	}

	@Test
	public function testConditionalOnSettingsBlockRejected() {
		var error = parseExpectingError('
			#test programmable(mode:[on,off]=on) {
				@(mode => on) settings { width => 5 }
				bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		');
		Assert.notNull(error, "@(cond) settings {} must be a parse error, not silently unconditional");
		if (error != null)
			Assert.isTrue(error.indexOf("settings") >= 0, 'Error should mention settings, got: $error');
	}

	@Test
	public function testNameOnSwitchRejected() {
		var error = parseExpectingError('
			#test programmable(mode:[on,off]=on) {
				#foo @switch(mode) {
					on: bitmap(generated(color(10, 10, #f00)));
					off: bitmap(generated(color(10, 10, #0f0)));
				}
			}
		');
		Assert.notNull(error, "#name on @switch must be a parse error, not silently dropped");
		if (error != null)
			Assert.isTrue(error.indexOf("@switch") >= 0, 'Error should mention @switch, got: $error');
	}

	// ===== Nested programmable must be rejected =====
	// The programmable case installs a fresh scope (activeDefs/scopeVars/@finals/named
	// elements) with no save/restore — nesting silently clobbers the outer programmable's
	// scope. Other root-only blocks (palette, paths, curves, animatedPath) already guard.

	@Test
	public function testNestedProgrammableRejected() {
		var error = parseExpectingError('
			#outer programmable(a:int=1) {
				#inner programmable(b:int=2) {
					bitmap(generated(color(10, 10, #f00))): 0, 0
				}
			}
		');
		Assert.notNull(error, "programmable nested inside a programmable must be rejected");
		if (error != null)
			Assert.isTrue(error.indexOf("root") >= 0,
				'Error should say programmable must be a root node, got: $error');
	}

	// ===== 2D palette declaration =====
	// `2d` lexes as TInteger("2") + TIdentifier("d"); the palette( branch only matched a
	// single TIdentifier("2d") token, so the documented 2D palette form could never parse
	// and PaletteColors2D was unreachable except via palette(file:...).

	@Test
	public function test2dPaletteDeclarationParses() {
		var result = parseExpectingResult("
			#pal palette(2d: 4) {
				#ff0000 #00ff00 #0000ff #ffff00
				#ff00ff #00ffff #ffffff #000000
			}
		");
		Assert.notNull(result, "palette(2d: width) { colors } must parse");
		if (result != null)
			Assert.notNull(result.nodes.get("pal"), "2D palette node should be registered under its #name");
	}

	// ===== @else / @default must not silently replace a condition on the same element =====

	@Test
	public function testConditionalFollowedByElseOrDefaultRejected() {
		for (terminal in ["@else", "@default"]) {
			var error = parseExpectingError('
				#test programmable(mode:[on,off]=on) {
					@(mode=>on) bitmap(generated(color(10, 10, #f00))): 0, 0
					@(mode=>off) $terminal bitmap(generated(color(10, 10, #0f0))): 0, 10
				}
			');
			Assert.notNull(error, '@(cond) $terminal must be a parse error, not an unconditional $terminal arm');
			if (error != null)
				Assert.stringContains("stacked conditionals", error);
		}
	}

	// ===== An empty condition list is rejected =====

	@Test
	public function testEmptyConditionalRejected() {
		for (form in ["@()", "@if()", "@all()", "@any()"]) {
			var error = parseExpectingError('
				#test programmable(mode:[on,off]=on) {
					$form bitmap(generated(color(10, 10, #f00))): 0, 0
				}
			');
			Assert.notNull(error, '$form must be a parse error (it would be always true, or for @any always false)');
			if (error != null)
				Assert.stringContains("empty", error);
		}
	}

	// ===== Parameter defaults accept _ digit separators like every other number =====

	@Test
	public function testParameterDefaultsStripDigitSeparators() {
		final defs = BuilderTestBase.builderFromSource("
			#test programmable(n:int=1_000, neg:int=-2_000, f:float=1_000.5, c:color=0xFF_00FF00) {
				bitmap(generated(color(10, 10, #f00))): 0, 0
			}
		").getParameterDefinitions("test");
		Assert.isTrue(Type.enumEq(ResolvedIndexParameters.Value(1000), defs.get("n").defaultValue),
			'n:int=1_000 must default to 1000, got ' + defs.get("n").defaultValue);
		Assert.isTrue(Type.enumEq(ResolvedIndexParameters.Value(-2000), defs.get("neg").defaultValue),
			'neg:int=-2_000 must default to -2000, got ' + defs.get("neg").defaultValue);
		Assert.isTrue(Type.enumEq(ResolvedIndexParameters.ValueF(1000.5), defs.get("f").defaultValue),
			'f:float=1_000.5 must default to 1000.5, got ' + defs.get("f").defaultValue);
		Assert.isTrue(Type.enumEq(ResolvedIndexParameters.Value(0xFF00FF00), defs.get("c").defaultValue),
			'c:color=0xFF_00FF00 must default to 0xFF00FF00, got ' + defs.get("c").defaultValue);
	}

	// ===== PRS-9: a mistyped colour is an error, not another colour =====

	@Test
	public function testMistypedHexColourRejected() {
		for (bad in ["FFFFOO", "FF00G0", "FF0000ZZ", "FGF"]) {
			final err = parseExpectingError('
				#test programmable() {
					bitmap(generated(color(10, 10, #' + bad + '))): 0, 0
				}
			');
			Assert.notNull(err, '#' + bad + ' must not parse as a colour');
			if (err != null)
				Assert.isTrue(err.indexOf("not a hex digit") >= 0, '#' + bad + ': ' + err);
		}
		final err = parseExpectingError('
			#test programmable(c:color=#FFFFOO) {
				bitmap(generated(color(10, 10, $$c))): 0, 0
			}
		');
		Assert.notNull(err, "a parameter default #FFFFOO must not parse");
		Assert.isNull(bh.multianim.MacroManimParser.tryStringToColor("#FFFFOO"));
		Assert.isNull(bh.multianim.MacroManimParser.tryStringToColor("#FF0000ZZ"));
		Assert.isNull(bh.multianim.MacroManimParser.tryStringToColor("0xFF00GG00"));
		Assert.equals(0xFFFF0000, bh.multianim.MacroManimParser.tryStringToColor("#FF0000"));
		Assert.equals(0x80FF0000, bh.multianim.MacroManimParser.tryStringToColor("#FF000080"));
	}

	// ===== PRS-14: a $param where a literal name is wanted is an error, not that name =====

	@Test
	public function testReferenceWhereANameIsWantedRejected() {
		final cases = [
			'#test programmable(n:string="a") {
				bitmap(generated(color(1, 1, #f00))): layout($$n)
			}',
			'#test programmable(pal:string="main") {
				bitmap(generated(color(4, 4, palette($$pal, 0)))): 0, 0
			}',
			'#test programmable() {
				@final $$X = 1
				bitmap(generated(color(10, 10, #f00))): 0, 0
			}',
		];
		for (src in cases) {
			final err = parseExpectingError(src);
			Assert.notNull(err, 'must not parse: ' + src);
			if (err != null)
				Assert.isTrue(err.indexOf("a name is wanted here") >= 0, err);
		}
		// Inside ${…} a bare name is still a name where one is wanted
		Assert.isTrue(parseExpectingSuccess("
			#test programmable() {
				text(dd, '${ctx.font(\"dd\").lineHeight}', #fff): 0, 0
			}
		"));
	}

	// A @switch's key is a parameter: `@switch($state)` names it, as `@($state => …)` does
	@Test
	public function testSwitchOnAReferenceParsesAndSwitches() {
		final src = "
			#test programmable(state:[idle, busy]=idle) {
				@switch($state) {
					idle: #idleMark bitmap(generated(color(1, 1, #f00))): 0, 0;
					busy: #busyMark bitmap(generated(color(1, 1, #0f0))): 0, 0;
				}
			}
		";
		final err = parseExpectingError(src);
		Assert.isNull(err, "@switch($state) must parse: " + err);
		if (err != null)
			return;
		final r = BuilderTestBase.buildFromSource(src, "test", null, bh.test.BuilderTestBase.BuildMode.Incremental);
		Assert.notNull(r.getNamedDrawn("idleMark"), "idle shown first");
		r.setParameter("state", "busy");
		Assert.notNull(r.getNamedDrawn("busyMark"), "busy shown after setParameter");
		Assert.isNull(r.getNamedDrawn("idleMark"), "idle no longer drawn");
	}

	// A hex cell chain ending in `.x` is a scalar in the X position, as it is in the Y position
	@Test
	public function testHexCellChainWithAnAxisInTheXPosition() {
		final src = "
			#test programmable() {
				hex: pointy(16, 16)
				#inX bitmap(generated(color(1, 1, #f00))): $hex.cube(1, -1, 0).hexCorner(0, 1.0).x, 0
				#inY bitmap(generated(color(1, 1, #f00))): 0, $hex.cube(1, -1, 0).hexCorner(0, 1.0).x
			}
		";
		final err = parseExpectingError(src);
		Assert.isNull(err, "a chain ending in .x must parse in the X position: " + err);
		if (err != null)
			return;
		final r = BuilderTestBase.buildFromSource(src, "test");
		final inX = r.getNamedDrawn("inX");
		final inY = r.getNamedDrawn("inY");
		Assert.notNull(inX);
		Assert.notNull(inY);
		if (inX != null && inY != null) {
			Assert.notEquals(0.0, inY.y, "precondition: the corner's x is not 0");
			Assert.equals(inY.y, inX.x, "the same value in either position");
		}
	}

	// ===== The documented comma-separated subEmitters form parses =====

	@Test
	public function testSubEmittersCommaSeparatedFieldsParse() {
		var result = parseExpectingResult('
			#test programmable() {
				#fx particles {
					count: 10
					tiles: generated(color(4, 4, #ff0000))
					subEmitters: [
						{
							groupId: "sparkGroup",
							trigger: ondeath,
							probability: 0.8,
							inheritVelocity: 0.5,
							offsetX: 10,
							offsetY: 0
						},
						{ groupId: "smoke", trigger: onbirth, burstCount: 2 }
					]
				}
			}
		');
		Assert.notNull(result, "the documented comma-separated subEmitters form must parse");
		if (result == null)
			return;
		var subEmitters:Null<Array<bh.multianim.MultiAnimParser.ParticleSubEmitterDef>> = null;
		for (child in result.nodes.get("test").children)
			switch child.type {
				case PARTICLES(def): subEmitters = def.subEmitters;
				default:
			}
		Assert.notNull(subEmitters, "the particles node should carry its sub-emitters");
		if (subEmitters != null) {
			Assert.equals(2, subEmitters.length);
			Assert.equals("sparkGroup", subEmitters[0].groupId);
			Assert.notNull(subEmitters[0].offsetY, "the last comma-separated field must be parsed too");
			Assert.equals("smoke", subEmitters[1].groupId);
			Assert.notNull(subEmitters[1].burstCount);
		}
	}

	// ===== A bezier with a missing ) is an error, not a dropped path segment =====

	@Test
	public function testMalformedBezierRejected() {
		for (command in ["bezier", "bezierAbs"]) {
			var error = parseExpectingError('
				paths {
					#p path {
						$command(10, 0, 5, -5
						lineTo(20, 0)
					}
				}
			');
			Assert.notNull(error, '$command( without ) must be a parse error, not silently dropped from the path');
		}
	}

	// ===== The documented comma-separated curve segments parse =====

	@Test
	public function testCommaSeparatedCurveSegmentsParse() {
		final source = "
			curves {
				#c curve { [0.0 .. 0.5] easeInQuad, [0.5 .. 1.0] easeOutQuad }
			}
		";
		Assert.isTrue(parseExpectingSuccess(source), "comma-separated curve segments (documented form) must parse");
		if (parseExpectingSuccess(source))
			Assert.floatEquals(0.5, BuilderTestBase.builderFromSource(source).getCurve("c").getValue(0.5),
				"two auto-chained segments meet at 0.5");
	}

	// ===== The card-hand setup in .claude/rules/runtime-systems.md parses =====
	// Agents copy that snippet verbatim; keep this copy in step with it.

	@Test
	public function testCardHandSetupSnippetParses() {
		Assert.isTrue(parseExpectingSuccess('
			paths {
				#cardArc path {
					lineTo(0, -30)
					bezier(100, 0, 50, -60)
				}
				#handShape path {
					bezier(800, 0, 400, -80)
				}
			}
			#drawPath animatedPath {
				path: cardArc
				type: time
				duration: 0.3
				easing: easeOutBack
			}
			#discardPath animatedPath {
				path: cardArc
				type: time
				duration: 0.25
				easing: easeInQuad
			}
			#returnPath animatedPath {
				path: cardArc
				type: time
				duration: 0.2
				easing: easeOutCubic
			}
			#rearrangePath animatedPath {
				path: cardArc
				type: time
				duration: 0.15
				easing: easeInOutCubic
			}

			#arrowSegment programmable(valid:bool=false) {
				@(valid=>true) graphics(line(#44FF44, 2.0, 0, 0, 12, 0)): 0, 0
				@else graphics(line(#FF4444, 2.0, 0, 0, 12, 0)): 0, 0
			}
			#arrowHead programmable(valid:bool=false) {
				@(valid=>true) graphics(line(#44FF44, 2.0, 0, -4, 8, 0); line(#44FF44, 2.0, 0, 4, 8, 0)): 0, 0
				@else graphics(line(#FF4444, 2.0, 0, -4, 8, 0); line(#FF4444, 2.0, 0, 4, 8, 0)): 0, 0
			}

			#card programmable(status:[normal,hover,pressed,disabled]=normal, name:string="") {
				interactive(80, 110, "card", bind => "status", events: [hover, click, push]): 0, 0
				@(status=>hover) apply { filter: glow(#FFFF00, 0.6, 10) }
				@(status=>disabled) apply { filter: group(brightness(0.5), grayscale(0.8)) }
				ninepatch(cards, cardBg, 80, 110): 0, 0
			}
		'), "the card-hand .manim setup in the rules file must parse");
	}

	// Mirrors the FloatingTextHelper usage pattern in the same rules file.
	@Test
	public function testFloatingTextSnippetParses() {
		Assert.isTrue(parseExpectingSuccess('
			paths { #dmgPath path { bezier(60, -25, 30, -50) } }
			curves { #dmgAlpha curve { points: [(0, 1.0), (0.6, 0.8), (1.0, 0.0)] } }
			#dmgAnim animatedPath {
				path: dmgPath
				duration: 1.0
				0.0: alphaCurve: dmgAlpha
			}
		'), "the FloatingTextHelper .manim usage in the rules file must parse");
	}

	// ===== An integer literal is 32 bits on every target =====

	@Test
	public function testAnIntegerLiteralPastThirtyTwoBitsIsAnError():Void {
		final error = parseExpectingError("#p programmable(n:int=99999999999) {\n\tbitmap(generated(color(1, 1, #ffffff))): 0, 0\n}");
		Assert.notNull(error, "an integer default past 32 bits must be refused, not clamped (HashLink) or kept whole (JS)");
		if (error != null)
			Assert.stringContains("99999999999", error);
	}

	// ===== A $ref target names a programmable by a string or enum parameter only =====

	@Test
	public function testRefNamingANonStringParameterIsAParseError() {
		// `dynamicRef($x)` / `staticRef($x)` with `x` a parameter of the enclosing programmable
		// places the programmable that parameter's value names. A bool's value names none: under
		// a conditional the first show threw inside setParameter, and getDynamicRef("panel") then
		// reported the site missing every frame. Say so as the file is read, shown or not.
		final dynamicError = parseExpectingError("
			#panel programmable(kind:[lobby,results]=lobby) {
				bitmap(generated(color(10, 10, #ff0000))): 0, 0
			}
			#arena programmable(panel:bool=false) {
				@(panel=>true) #panel dynamicRef($panel, kind=>lobby): 560, 110
			}
		");
		Assert.notNull(dynamicError, "dynamicRef($panel) with panel a bool parameter should not parse");
		Assert.stringContains("\"panel\" is a bool parameter", dynamicError ?? "");
		Assert.stringContains("dynamicRef(panel", dynamicError ?? "");

		final staticError = parseExpectingError("
			#badge programmable() {
				bitmap(generated(color(10, 10, #ff0000))): 0, 0
			}
			#arena programmable(badge:uint=0) {
				staticRef($badge): 0, 0
			}
		");
		Assert.notNull(staticError, "staticRef($badge) with badge a uint parameter should not parse");
		Assert.stringContains("\"badge\" is a uint parameter", staticError ?? "");
		Assert.stringContains("staticRef(badge", staticError ?? "");

		// A string or enum parameter names the programmable to place; a bare name is the programmable.
		Assert.isTrue(parseExpectingSuccess("
			#a programmable() {
				bitmap(generated(color(10, 10, #ff0000))): 0, 0
			}
			#b programmable() {
				bitmap(generated(color(10, 10, #00ff00))): 0, 0
			}
			#host programmable(which:[a,b]=a, target:string=\"b\", a:bool=false) {
				dynamicRef($which): 0, 0
				staticRef($target): 0, 10
				@(a=>true) #shown dynamicRef(a): 0, 20
			}
		"), "string and enum parameters, and a bare programmable name, still parse");
	}

	@Test
	public function testARefTargetWithADollarMustBeAParameterLoopVariableOrFinal() {
		// `$card` that is none of these used to place a programmable called card, and placed what
		// a parameter says instead as soon as the file (or a file importing it) got one named card
		final staticError = parseExpectingError("
			#card programmable() {
				bitmap(generated(color(10, 10, #ff0000))): 0, 0
			}
			#hand programmable() {
				staticRef($card): 0, 0
			}
		");
		Assert.notNull(staticError, "staticRef($card) with no card in scope should not parse");
		Assert.stringContains("$card", staticError ?? "");
		Assert.stringContains("staticRef(card", staticError ?? "");

		final dynamicError = parseExpectingError("
			#card programmable(n:uint=1) {
				bitmap(generated(color(10, 10, #ff0000))): 0, 0
			}
			#hand programmable() {
				dynamicRef($card, n=>2): 0, 0
			}
		");
		Assert.notNull(dynamicError, "dynamicRef($card) with no card in scope should not parse");
		Assert.stringContains("dynamicRef(card", dynamicError ?? "");

		// A slot body sees its own parameters, not the programmable's
		final slotError = parseExpectingError("
			#card programmable() {
				bitmap(generated(color(10, 10, #ff0000))): 0, 0
			}
			#hand programmable(which:string=\"card\") {
				#s slot(on:bool=false) {
					staticRef($which): 0, 0
				}
			}
		");
		Assert.notNull(slotError, "a slot body's $which is not the programmable's parameter");

		Assert.isTrue(parseExpectingSuccess("
			#a programmable() {
				bitmap(generated(color(10, 10, #ff0000))): 0, 0
			}
			#b programmable() {
				bitmap(generated(color(10, 10, #00ff00))): 0, 0
			}
			#host programmable(which:[a,b]=a, names:array=[a, b]) {
				@final fixed = \"b\"
				staticRef($which): 0, 0
				staticRef($fixed): 0, 10
				dynamicRef($fixed): 0, 20
				repeatable($i, array($name, $names)) {
					staticRef($name): 0, 30
				}
				staticRef(a): 0, 40
			}
		"), "a parameter, an @final, a loop variable and a bare name all parse");
	}

	// ===== Root elements, parameter defaults, conditions, data arrays, imports =====

	/** A parse with no loader, as the LSP and tools do: imports are listed, never loaded. The error, or null. */
	static function parseWithoutLoader(source:String):Null<Dynamic> {
		try {
			MultiAnimParser.parseFile(byte.ByteData.ofString('version: 1.0\n$source'), "test-input", null);
			return null;
		} catch (e:Dynamic) {
			return e;
		}
	}

	static function lineOf(error:Dynamic):Int {
		return Std.isOfType(error, bh.base.ParseError) ? (error : bh.base.ParseError).pos.line : -1;
	}

	static function definitionOf(result:MultiAnimResult, programmable:String, param:String):Null<bh.multianim.MultiAnimParser.Definition> {
		return switch result.nodes.get(programmable).type {
			case PROGRAMMABLE(_, params, _): params.get(param);
			default: null;
		}
	}

	static function dataFieldOf(result:MultiAnimResult, block:String, field:String):Null<bh.multianim.MultiAnimParser.DataFieldDef> {
		return switch result.nodes.get(block).type {
			case DATA(def): Lambda.find(def.fields, f -> f.name == field);
			default: null;
		}
	}

	@Test
	public function testARootElementWithNoNameIsAnErrorAtIt() {
		final err = parseWithoutLoader("\n\nbitmap(generated(color(1, 1, #f00))): 0, 0");
		Assert.notNull(err, "an unnamed root element does not parse");
		Assert.stringContains("#name", Std.string(err));
		Assert.equals(4, lineOf(err), "the error is at the element");
		// The name an unnamed paths block takes is not carried to the next root block
		final leak = parseWithoutLoader("paths { #p path { lineTo(1, 0) } }\nsounds { hit { file: \"a.wav\" } }");
		Assert.stringContains("sounds requires a #name", Std.string(leak));
	}

	@Test
	public function testANumericDefaultIsReadAsItsType() {
		final body = "{ bitmap(generated(color(1, 1, #f00))): 0, 0 }";
		Assert.stringContains("integer", parseExpectingError('#t programmable(n:int=1.5) $body'), "a float is no int default");
		Assert.stringContains("integer", parseExpectingError('#t programmable(u:uint=2.9) $body'), "nor a uint one");
		final result = parseExpectingResult('#t programmable(f:float=0x10, g:float=2, h:float=-1.5, n:int=-3, c:uint=0x10) $body');
		Assert.notNull(result);
		Assert.same(ValueF(16.0), definitionOf(result, "t", "f").defaultValue, "a hex float default is its number");
		Assert.same(ValueF(2.0), definitionOf(result, "t", "g").defaultValue);
		Assert.same(ValueF(-1.5), definitionOf(result, "t", "h").defaultValue);
		Assert.same(Value(-3), definitionOf(result, "t", "n").defaultValue);
		Assert.same(Value(16), definitionOf(result, "t", "c").defaultValue);
	}

	@Test
	public function testAComparisonOrBitTestIsCheckedAgainstItsParameter() {
		final body = "bitmap(generated(color(1, 1, #f00))): 0, 0";
		// An enum compares by its value's index: one of its names stands for its index, any other word is refused
		final byName = parseExpectingResult('#t programmable(status:[normal, hover]=normal) { @(status >= hover) $body }');
		Assert.notNull(byName);
		final cond = switch byName.nodes.get("t").children[0].conditionals {
			case Conditional(values, _): values.get("status");
			default: null;
		};
		Assert.equals("CoRange(RVInteger(1),null,false,false)", Std.string(cond), "hover is index 1");
		Assert.stringContains("sideways", parseExpectingError('#t programmable(status:[normal, hover]=normal) { @(status >= sideways) $body }'),
			"a word the enum has not is refused");
		Assert.stringContains("numeric", parseExpectingError('#t programmable(s:string="x") { @(s >= 3) $body }'), "no ordering of a string");
		Assert.stringContains("abc", parseExpectingError('#t programmable(n:int=1) { @(n >= abc) $body }'), "a word is no number");
		Assert.stringContains("a", parseExpectingError('#t programmable(n:int=1) { @(n => a..b) $body }'), "nor a range of words");
		Assert.stringContains("bit", parseExpectingError('#t programmable(s:string="x") { @(s => bit[1]) $body }'), "no bit test on a string");
		Assert.stringContains("bit", parseExpectingError('#t programmable(f:float=1.0) { @(f => bit[1]) $body }'), "nor on a float");
		Assert.isTrue(parseExpectingSuccess("#t programmable(n:int=1, f:float=0.5, m:flags(4)=0, lim:int=2) {
			@(n >= 3) " + body + "
			@(f < 0.5) " + body + "
			@(m => bit[2]) " + body + "
			@(n => bit[0]) " + body + "
			@(n => 1..$lim) " + body + "
			@(n >= $lim) " + body + "
			repeatable($i, step(3, dx: 1)) { @($i >= 1) " + body + " }
		}"), "numbers, ranges and $references on numeric parameters and loop variables, bit tests on integers, still parse");
	}

	@Test
	public function testADataArrayIsTypedByAllItsElements() {
		final result = parseExpectingResult("#d data {\n xs: [1, 2.5]\n ys: int[] []\n zs: string[] [\"a\", \"b\"]\n }");
		Assert.notNull(result);
		final xs = dataFieldOf(result, "d", "xs");
		Assert.equals("DVTArray(DVTFloat)", Std.string(xs.type), "an int beside a float makes a float array");
		Assert.isTrue(xs.value.match(DVArray([DVFloat(_), DVFloat(_)])), "its int read as a float");
		Assert.equals("DVTArray(DVTInt)", Std.string(dataFieldOf(result, "d", "ys").type), "an empty array typed as written");
		Assert.equals("DVTArray(DVTString)", Std.string(dataFieldOf(result, "d", "zs").type));
		Assert.stringContains("mixed", parseExpectingError("#d data {\n xs: [1, \"a\", true]\n }"));
		Assert.stringContains("empty", parseExpectingError("#d data {\n xs: []\n }"));
	}

	@Test
	public function testAnImportAliasIsTakenOnceAtTheTopLevel() {
		final body = "#t programmable() { bitmap(generated(color(1, 1, #f00))): 0, 0 }";
		final twice = parseWithoutLoader('import "a.manim" as "kit"\nimport "b.manim" as "kit"\n$body');
		Assert.notNull(twice, "an alias given twice does not parse");
		Assert.stringContains("kit", Std.string(twice));
		final inBody = parseWithoutLoader("#t programmable(m:[a, b]=a) {\n @(m=>a) {\n import \"a.manim\" as \"kit\"\n }\n }");
		Assert.notNull(inBody, "an import in a body does not parse");
		Assert.stringContains("top level", Std.string(inBody));
	}

	@Test
	public function testAnExternalAliasIsCheckedAgainstTheImports() {
		final typo = parseWithoutLoader('import "a.manim" as "kit"\n#t programmable() {\n staticRef(external(kti), card): 0, 0\n}');
		Assert.notNull(typo, "an alias the file does not import does not parse");
		Assert.stringContains("kti", Std.string(typo));
		Assert.equals(4, lineOf(typo), "the error is at the alias");
		Assert.isNull(parseWithoutLoader('#t programmable() {\n dynamicRef(external(kit), card): 0, 0\n}\nimport "a.manim" as "kit"'),
			"an alias imported further down the file is fine");
	}

	@Test
	public function testANamedPathsCurvesOrLayoutsBlockIsAnError() {
		for (kind in ["paths", "curves", "layouts"]) {
			final error = parseExpectingError("#mine " + kind + " {
}");
			Assert.notNull(error, "#mine " + kind + " {} does not parse");
			Assert.stringContains("takes no name", error);
			Assert.stringContains(kind + " {", error, "the error shows the form to write");
		}
		Assert.isTrue(parseExpectingSuccess("paths {
 #arc path {
 lineTo(10, 0)
 }
}
curves {
 #c curve { easing: easeInQuad }
}"),
			"the unnamed blocks still parse");
	}

	@Test
	public function testTheVersionHeaderTakesUpToTheNewestKnownMinor() {
		final body = "
#t programmable() { bitmap(generated(color(1, 1, #f00))): 0, 0 }";
		Assert.isNull(parseRawExpectingError("version: 1.0" + body), "1.0 is read");
		Assert.isNull(parseRawExpectingError("version: 1" + body), "1 is read as 1.0");
		final newer = parseRawExpectingError("version: 1.3" + body);
		Assert.notNull(newer, "a newer minor is refused");
		Assert.stringContains("needs format 1.3", newer);
		Assert.stringContains("reads up to 1.0", newer);
		final major = parseRawExpectingError("version: 2.0" + body);
		Assert.notNull(major, "another major is refused");
		Assert.stringContains("not a format this library reads", major);
		final old = parseRawExpectingError("version: 0.5" + body);
		Assert.notNull(old, "a pre-1.0 format is refused");
		Assert.stringContains("not a format this library reads", old);
	}
}
