package bh.test.examples;

import utest.Assert;
import bh.test.BuilderTestBase;
import bh.multianim.BuilderError;

/**
 * `setParameter` on an enum parameter takes a value of the enum, by name or by its index, and
 * nothing else, in the runtime builder and in codegen alike (as the build does): an unknown name
 * or an index past the values is refused with `invalid_param_value`, and what is drawn stays as it
 * was. The template mixes the enum in an enum match (`@(status=>v)`) and in numeric arms
 * (`@(status >= 0)`, `@(status => 0..2)`), which the value must keep answering.
 *
 * Companion fixture: test/examples/116-enumNumericConditional/enumNumericConditional.manim
 */
class EnumNumericConditionalTest extends BuilderTestBase {
	static inline var FIXTURE = "test/examples/116-enumNumericConditional/enumNumericConditional.manim";
	static inline var PROG = "enumNumericConditional";

	function createMp():bh.test.MultiProgrammable {
		return new bh.test.MultiProgrammable(TestResourceLoader.createLoader(false));
	}

	// Visible bitmaps split by tile width: enum arms emit width 10, numeric arms emit width 20.
	static function countByWidth(obj:h2d.Object):{enumArms:Int, numericArms:Int} {
		var enumArms = 0;
		var numericArms = 0;
		for (b in BuilderTestBase.findVisibleBitmapDescendants(obj)) {
			final w = Std.int(b.tile.width);
			if (w == 10) enumArms++;
			else if (w == 20) numericArms++;
		}
		return {enumArms: enumArms, numericArms: numericArms};
	}

	/** The code of what `fn` threw: a BuilderError's, "(none)" for another throw, null for none. */
	static function codeOf(fn:Void -> Void):Null<String> {
		try {
			fn();
			return null;
		} catch (e:BuilderError) {
			return e.code ?? "(none)";
		} catch (e:Dynamic) {
			return "(not a BuilderError: " + Std.string(e) + ")";
		}
	}

	function checkRefusesValuesOutsideTheEnum(setParameter:(String, Dynamic) -> Void, root:h2d.Object, label:String):Void {
		var counts = countByWidth(root);
		Assert.equals(1, counts.enumArms, '$label: status=normal lights one enum arm');
		Assert.equals(2, counts.numericArms, '$label: status=normal lights @(>= 0) and @(=> 0..2)');

		Assert.equals("invalid_param_value", codeOf(() -> setParameter("status", "disabled")), '$label: a name the enum has not is refused');
		Assert.equals("invalid_param_value", codeOf(() -> setParameter("status", 7)), '$label: an index past the values is refused');
		Assert.equals("invalid_param_value", codeOf(() -> setParameter("status", -1)), '$label: a negative index is refused');
		counts = countByWidth(root);
		Assert.equals(1, counts.enumArms, '$label: a refused value leaves the enum arm as it was');
		Assert.equals(2, counts.numericArms, '$label: and the numeric arms');

		setParameter("status", "hover");
		counts = countByWidth(root);
		Assert.equals(1, counts.enumArms, '$label: a value of the enum is taken after a refused one');
		Assert.equals(2, counts.numericArms, '$label: hover (index 1) lights @(>= 0) and @(=> 0..2)');
		setParameter("status", 2);
		Assert.equals(1, countByWidth(root).enumArms, '$label: an index of the enum is taken');
	}

	@Test
	public function testRuntime_RefusesValuesOutsideTheEnum():Void {
		final result = BuilderTestBase.buildFromFile(FIXTURE, PROG, null, Incremental);
		checkRefusesValuesOutsideTheEnum(result.setParameter, result.object, "builder");
	}

	@Test
	public function testCodegen_RefusesValuesOutsideTheEnum():Void {
		final inst:Dynamic = createMp().enumNumericConditional.create();
		checkRefusesValuesOutsideTheEnum((k, v) -> inst.setParameter(k, v), cast inst, "codegen");
	}

	// ==================== Choices that are numbers or bools ====================

	static final NUMBER_CHOICES = "
		#sized programmable(size:[1, 2, 4]=1) {
			@(size=>1) bitmap(generated(color(31, 10, #00ff00))): 0, 0
			@(size=>2) bitmap(generated(color(32, 10, #ffff00))): 0, 0
			@(size=>4) bitmap(generated(color(34, 10, #ff8800))): 0, 0
		}
	";

	static function widthsOf(obj:h2d.Object):String {
		return [for (b in BuilderTestBase.findVisibleBitmapDescendants(obj)) Std.int(b.tile.width)].join(",");
	}

	/** What `make` gives draws, or why it is refused. */
	static function drawnBy(make:Void -> h2d.Object):String {
		return try widthsOf(make()) catch (e:BuilderError) e.message;
	}

	@Test
	public function testABuildReadsANumberAsTheChoiceItNames():Void {
		function built(size:Dynamic):String
			return drawnBy(() -> BuilderTestBase.buildFromSource(NUMBER_CHOICES, "sized", ["size" => size], Incremental).object);
		Assert.equals("32", built(2), "2 is the choice 2, not the one at index 2");
		Assert.equals("34", built(4), "4 is a choice, past the indices");
		Assert.equals("31", built(0), "0 is no choice: an index");
		Assert.isTrue(built(7).indexOf("1, 2, 4") >= 0, "7 is neither: refused, with the choices");
	}

	@Test
	public function testSetParameterReadsANumberAsTheChoiceItNames():Void {
		final result = BuilderTestBase.buildFromSource(NUMBER_CHOICES, "sized", null, Incremental);
		function drawnAfter(size:Dynamic):String
			return drawnBy(() -> { result.setParameter("size", size); result.object; });
		Assert.equals("32", drawnAfter(2), "2 is the choice 2, as at a build");
		Assert.equals("34", drawnAfter(4), "4 is the choice 4");
		Assert.equals("31", drawnAfter(0), "0 is no choice: an index");
		Assert.equals("invalid_param_value", codeOf(() -> result.setParameter("size", 7)), "7 is neither");
		Assert.isTrue(result.acceptsParameterValue("size", 4), "acceptsParameterValue says what setParameter takes");
		Assert.isFalse(result.acceptsParameterValue("size", 7), "and what it refuses");
	}

	@Test
	public function testABoolIsTheChoiceOfItsName():Void {
		Assert.equals("50", drawnBy(() -> BuilderTestBase.buildFromFile(FIXTURE, "boolChoices", ["off" => true], Incremental).object), "at a build");
		final built = BuilderTestBase.buildFromFile(FIXTURE, "boolChoices", null, Incremental);
		final inst = createMp().boolChoices.create();
		Assert.equals("50", drawnBy(() -> { built.setParameter("off", true); built.object; }), "builder setParameter");
		Assert.equals("50", drawnBy(() -> { inst.setParameter("off", true); inst; }), "codegen setParameter");
		Assert.isTrue(built.acceptsParameterValue("off", true), "builder acceptsParameterValue");
		Assert.isTrue(inst.acceptsParameterValue("off", true), "codegen acceptsParameterValue");
		inst.setOff(1);
		Assert.equals("51", widthsOf(inst), "a typed setter takes the index");
	}

	/** A choice Haxe cannot name takes its parameter's name before it: `Size2`, `Zoom0_5`. */
	@Test
	public function testCodegen_NumberChoicesHaveConstants():Void {
		final inst = createMp().numberChoices.create();
		Assert.equals("31", widthsOf(inst), "the defaults");
		inst.setSize(bh.test.MultiProgrammable_NumberChoices.Size4);
		Assert.equals("34", widthsOf(inst), "a constant names its choice");
		inst.setSize(bh.test.MultiProgrammable_NumberChoices.Size1);
		inst.setLevel(bh.test.MultiProgrammable_NumberChoices.Level2);
		Assert.equals("31,42", widthsOf(inst), "two parameters with the same numbers keep them apart");
		inst.setZoom(bh.test.MultiProgrammable_NumberChoices.ZoomVeryBig);
		Assert.equals("31,42,60", widthsOf(inst), "a quoted choice with a space");
		Assert.equals(0, bh.test.MultiProgrammable_NumberChoices.Zoom0_5, "a fraction");
		inst.setSize(2);
		Assert.equals("34,42,60", widthsOf(inst), "a typed setter takes the index");
		inst.setParameter("size", 2);
		Assert.equals("32,42,60", widthsOf(inst), "setParameter takes the choice");
	}

	/** No generated field holds an index outside its enum, so numeric arms (`@(status < 0)`) need no guard. */
	@Test
	public function testCodegen_TypedSetterAndConstructorRefuseAStrayIndex():Void {
		final inst = createMp().enumNumericConditional.create();
		for (stray in [-2147483648, -1, 3]) {
			Assert.equals("invalid_param_value", codeOf(() -> inst.setStatus(stray)), "setStatus(" + stray + ")");
			Assert.equals("invalid_param_value", codeOf(() -> createMp().enumNumericConditional.create(stray)), "create(" + stray + ")");
		}
		Assert.equals(2, countByWidth(inst).numericArms, "the numeric arms stay as they were");
	}

	@Test
	public function testARefusedBuildValueIsNotBlamedOnSetParameter():Void {
		final source = "
			#inner programmable(size:[small, big]=small) { bitmap(generated(color(10, 10, #ff0000))): 0, 0 }
			#outer programmable() { staticRef(inner, size => huge): 0, 0 }
		";
		function messageOf(name:String, params:Map<String, Dynamic>):String
			return try { BuilderTestBase.buildFromSource(source, name, params); "(built)"; } catch (e:BuilderError) e.message;
		for (message in [messageOf("inner", ["size" => "huge"]), messageOf("outer", [])]) {
			Assert.isTrue(message.indexOf("huge") >= 0 && message.indexOf("small, big") >= 0, "names the value and the choices: " + message);
			Assert.isTrue(message.indexOf("setParameter") < 0, "nobody called setParameter: " + message);
		}
	}
}
