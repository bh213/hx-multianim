package bh.test.examples;

import utest.Assert;
import bh.stateanim.AnimParser;
import bh.stateanim.AnimParser.AnimMetadata;
import bh.stateanim.AnimParser.AnimParserResult;
import bh.stateanim.AnimationSM.AnimationFrameState;
import bh.stateanim.AnimationSM.AnimationPlaylistEvent;

/**
 * Tests for .anim parser: conditionals, metadata API, and AnimationSM state machine.
 */
class AnimParserTest extends utest.Test {
	// ===== countStateMatch unit tests =====

	@Test
	public function testMatchSingleValue() {
		var condSelector:AnimConditionalSelector = ["direction" => ACVSingle("l")];
		var runtimeState:AnimationStateSelector = ["direction" => "l"];
		Assert.equals(1, AnimParser.countStateMatch(condSelector, runtimeState));
	}

	@Test
	public function testMatchSingleValueMismatch() {
		var condSelector:AnimConditionalSelector = ["direction" => ACVSingle("l")];
		var runtimeState:AnimationStateSelector = ["direction" => "r"];
		Assert.isTrue(AnimParser.countStateMatch(condSelector, runtimeState) < 0);
	}

	@Test
	public function testMatchNegation() {
		var condSelector:AnimConditionalSelector = ["direction" => ACVNot(ACVSingle("l"))];
		var runtimeState:AnimationStateSelector = ["direction" => "r"];
		Assert.equals(1, AnimParser.countStateMatch(condSelector, runtimeState));
	}

	@Test
	public function testMatchNegationFails() {
		var condSelector:AnimConditionalSelector = ["direction" => ACVNot(ACVSingle("l"))];
		var runtimeState:AnimationStateSelector = ["direction" => "l"];
		Assert.isTrue(AnimParser.countStateMatch(condSelector, runtimeState) < 0);
	}

	@Test
	public function testMatchMultiValue() {
		var condSelector:AnimConditionalSelector = ["direction" => ACVMulti(["l", "r"])];
		var runtimeState:AnimationStateSelector = ["direction" => "l"];
		Assert.equals(1, AnimParser.countStateMatch(condSelector, runtimeState));

		runtimeState = ["direction" => "r"];
		Assert.equals(1, AnimParser.countStateMatch(condSelector, runtimeState));
	}

	@Test
	public function testMatchMultiValueMismatch() {
		var condSelector:AnimConditionalSelector = ["direction" => ACVMulti(["l", "r"])];
		var runtimeState:AnimationStateSelector = ["direction" => "u"];
		Assert.isTrue(AnimParser.countStateMatch(condSelector, runtimeState) < 0);
	}

	@Test
	public function testMatchNegatedMultiValue() {
		var condSelector:AnimConditionalSelector = ["direction" => ACVNot(ACVMulti(["l", "r"]))];
		var runtimeState:AnimationStateSelector = ["direction" => "u"];
		Assert.equals(1, AnimParser.countStateMatch(condSelector, runtimeState));

		runtimeState = ["direction" => "l"];
		Assert.isTrue(AnimParser.countStateMatch(condSelector, runtimeState) < 0);
	}

	@Test
	public function testMatchEmptyCondSelector() {
		var condSelector:AnimConditionalSelector = [];
		var runtimeState:AnimationStateSelector = ["direction" => "l"];
		Assert.equals(0, AnimParser.countStateMatch(condSelector, runtimeState));
	}

	@Test
	public function testMatchMultipleConditions() {
		var condSelector:AnimConditionalSelector = [
			"direction" => ACVSingle("l"),
			"color" => ACVSingle("red")
		];
		var runtimeState:AnimationStateSelector = ["direction" => "l", "color" => "red"];
		Assert.equals(2, AnimParser.countStateMatch(condSelector, runtimeState));
	}

	// ===== matchConditionalValue unit tests =====

	@Test
	public function testMatchConditionalValueSingle() {
		Assert.isTrue(AnimParser.matchConditionalValue(ACVSingle("l"), "l"));
		Assert.isFalse(AnimParser.matchConditionalValue(ACVSingle("l"), "r"));
	}

	@Test
	public function testMatchConditionalValueMulti() {
		Assert.isTrue(AnimParser.matchConditionalValue(ACVMulti(["l", "r"]), "l"));
		Assert.isTrue(AnimParser.matchConditionalValue(ACVMulti(["l", "r"]), "r"));
		Assert.isFalse(AnimParser.matchConditionalValue(ACVMulti(["l", "r"]), "u"));
	}

	@Test
	public function testMatchConditionalValueNot() {
		Assert.isTrue(AnimParser.matchConditionalValue(ACVNot(ACVSingle("l")), "r"));
		Assert.isFalse(AnimParser.matchConditionalValue(ACVNot(ACVSingle("l")), "l"));
	}

	@Test
	public function testMatchConditionalValueCompareGte() {
		Assert.isTrue(AnimParser.matchConditionalValue(ACVCompare(ACmpGte, "3"), "3"));
		Assert.isTrue(AnimParser.matchConditionalValue(ACVCompare(ACmpGte, "3"), "5"));
		Assert.isFalse(AnimParser.matchConditionalValue(ACVCompare(ACmpGte, "3"), "2"));
	}

	@Test
	public function testMatchConditionalValueCompareLte() {
		Assert.isTrue(AnimParser.matchConditionalValue(ACVCompare(ACmpLte, "3"), "3"));
		Assert.isTrue(AnimParser.matchConditionalValue(ACVCompare(ACmpLte, "3"), "1"));
		Assert.isFalse(AnimParser.matchConditionalValue(ACVCompare(ACmpLte, "3"), "5"));
	}

	@Test
	public function testMatchConditionalValueCompareGt() {
		Assert.isTrue(AnimParser.matchConditionalValue(ACVCompare(ACmpGt, "3"), "4"));
		Assert.isFalse(AnimParser.matchConditionalValue(ACVCompare(ACmpGt, "3"), "3"));
		Assert.isFalse(AnimParser.matchConditionalValue(ACVCompare(ACmpGt, "3"), "2"));
	}

	@Test
	public function testMatchConditionalValueCompareLt() {
		Assert.isTrue(AnimParser.matchConditionalValue(ACVCompare(ACmpLt, "3"), "2"));
		Assert.isFalse(AnimParser.matchConditionalValue(ACVCompare(ACmpLt, "3"), "3"));
		Assert.isFalse(AnimParser.matchConditionalValue(ACVCompare(ACmpLt, "3"), "4"));
	}

	@Test
	public function testMatchConditionalValueCompareNonNumeric() {
		// Non-numeric values should return false for comparisons
		Assert.isFalse(AnimParser.matchConditionalValue(ACVCompare(ACmpGte, "3"), "abc"));
		Assert.isFalse(AnimParser.matchConditionalValue(ACVCompare(ACmpGte, "abc"), "3"));
	}

	@Test
	public function testMatchConditionalValueRange() {
		Assert.isTrue(AnimParser.matchConditionalValue(ACVRange("1", "5"), "1"));
		Assert.isTrue(AnimParser.matchConditionalValue(ACVRange("1", "5"), "3"));
		Assert.isTrue(AnimParser.matchConditionalValue(ACVRange("1", "5"), "5"));
		Assert.isFalse(AnimParser.matchConditionalValue(ACVRange("1", "5"), "0"));
		Assert.isFalse(AnimParser.matchConditionalValue(ACVRange("1", "5"), "6"));
	}

	@Test
	public function testMatchConditionalValueRangeNonNumeric() {
		Assert.isFalse(AnimParser.matchConditionalValue(ACVRange("1", "5"), "abc"));
	}

	// ===== countStateMatch with Compare/Range =====

	@Test
	public function testMatchCompareInStateSelector() {
		var condSelector:AnimConditionalSelector = ["level" => ACVCompare(ACmpGte, "3")];
		var runtimeState:AnimationStateSelector = ["level" => "5"];
		Assert.equals(1, AnimParser.countStateMatch(condSelector, runtimeState));

		runtimeState = ["level" => "1"];
		Assert.isTrue(AnimParser.countStateMatch(condSelector, runtimeState) < 0);
	}

	@Test
	public function testMatchRangeInStateSelector() {
		var condSelector:AnimConditionalSelector = ["level" => ACVRange("2", "8")];
		var runtimeState:AnimationStateSelector = ["level" => "5"];
		Assert.equals(1, AnimParser.countStateMatch(condSelector, runtimeState));

		runtimeState = ["level" => "10"];
		Assert.isTrue(AnimParser.countStateMatch(condSelector, runtimeState) < 0);
	}

	// ===== .anim parse integration tests =====

	static function parseAnimExpectingSuccess(animSource:String):AnimParserResult {
		try {
			var input = byte.ByteData.ofString(animSource);
			var loader = new bh.base.ResourceLoader.CachingResourceLoader();
			return AnimParser.parseFile(input, "test-input", loader);
		} catch (e:Dynamic) {
			Assert.fail('Unexpected parse error: $e');
			return null;
		}
	}

	static function parseAnimExpectingError(animSource:String):String {
		try {
			var input = byte.ByteData.ofString(animSource);
			var loader = new bh.base.ResourceLoader.CachingResourceLoader();
			AnimParser.parseFile(input, "test-input", loader);
			return null;
		} catch (e:Dynamic) {
			return Std.string(e);
		}
	}

	@Test
	public function testParseBasicConditional() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
states: direction(l, r)
animation @(direction=>l) {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
animation @(direction=>r) {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.notNull(result, "Basic @(state=>value) conditional should parse");
		Assert.notNull(result.definedStates);
		Assert.notNull(result.definedStates["direction"]);
		Assert.equals(2, result.definedStates["direction"].length);
	}

	@Test
	public function testParseNotEqualsConditional() {
		// @(direction != l) matches direction=r
		var result = parseAnimExpectingSuccess('
sheet: testSheet
states: direction(l, r)
allowedExtraPoints: [fire]
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
    extrapoints {
        @(direction=>l) fire: -5, -19
        @(direction != l) fire: 5, -19
    }
}
');
		Assert.notNull(result, "@(state != value) negation should parse");
		Assert.notNull(result.definedStates);
		Assert.notNull(result.definedStates["direction"]);
	}

	@Test
	public function testParseMultiValueConditional() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
states: direction(l, r, u, d)
animation @(direction=>[l,r]) {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle_lr"
    }
}
animation @(direction=>[u,d]) {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle_ud"
    }
}
');
		Assert.notNull(result, "@(state=>[v1,v2]) multi-value should parse");
		Assert.notNull(result.definedStates["direction"]);
		Assert.equals(4, result.definedStates["direction"].length);
	}

	@Test
	public function testParseNotEqualsMultiValueConditional() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
states: direction(l, r, u, d)
animation @(direction != [u,d]) {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle_lr"
    }
}
animation @(direction=>[u,d]) {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle_ud"
    }
}
');
		Assert.notNull(result, "@(state != [v1,v2]) negated multi-value should parse");
		Assert.notNull(result.definedStates["direction"]);
	}

	@Test
	public function testParseNotEqualsInMetadata() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
states: direction(l, r)
metadata {
    @(direction=>l) offsetX: -5
    @(direction != l) offsetX: 5
}
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.notNull(result, "@(state != value) should work in metadata");
		Assert.notNull(result.metadata);
		Assert.equals(-5, result.metadata.getIntOrDefault("offsetX", 0, ["direction" => "l"]));
		Assert.equals(5, result.metadata.getIntOrDefault("offsetX", 0, ["direction" => "r"]));
	}

	@Test
	public function testParseInvalidStateInConditional() {
		var error = parseAnimExpectingError('
sheet: testSheet
states: direction(l, r)
animation @(direction=>x) {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.notNull(error, "Should throw error for undefined state value 'x'");
		Assert.stringContains("x", error);
	}

	@Test
	public function testParseInvalidStateInMultiValue() {
		var error = parseAnimExpectingError('
sheet: testSheet
states: direction(l, r)
animation @(direction=>[l,x]) {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.notNull(error, "Should throw error for undefined state value 'x' in multi-value");
		Assert.stringContains("x", error);
	}

	// ===== Additional .anim parse positive tests =====

	@Test
	public function testParseComparisonConditional() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
states: level(1, 2, 3, 4, 5)
animation @(level >= 3) {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_high"
    }
}
animation @(level < 3) {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_low"
    }
}
');
		Assert.notNull(result, "@(state >= N) comparison should parse");
		Assert.notNull(result.definedStates["level"]);
		Assert.equals(5, result.definedStates["level"].length);
	}

	@Test
	public function testParseComparisonConditionalNegativeInteger() {
		// Regression: comparison conditionals used expectIdentifier() which
		// rejected a leading minus, so @(level >= -1) failed to parse.
		// expectSignedIdentifier() now accepts an optional leading APMinus.
		// -2 keeps the @(level < -1) arm reachable — the reachability validation
		// rejects animations that can never be selected for any declared state.
		var result = parseAnimExpectingSuccess('
sheet: testSheet
states: level(-2, -1, 0, 1, 2)
animation @(level >= -1) {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_high"
    }
}
animation @(level < -1) {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_neg"
    }
}
');
		Assert.notNull(result, "@(state >= -N) negative comparison should parse");
		// Verify the comparison value is preserved with its sign — match runtime
		// state "0" against the >= -1 selector and assert it succeeds.
		Assert.isTrue(AnimParser.matchConditionalValue(ACVCompare(ACmpGte, "-1"), "0"));
		Assert.isTrue(AnimParser.matchConditionalValue(ACVCompare(ACmpGte, "-1"), "-1"));
		Assert.isFalse(AnimParser.matchConditionalValue(ACVCompare(ACmpGte, "-1"), "-2"));
	}

	@Test
	public function testParseConditionalDuplicateStateKeyRejected() {
		// Regression: stacking two conditionals on the same state key
		// (`@(level >= 3) @(level <= 5)`) used to silently overwrite the first
		// entry in the conditional map, so only the last comparison applied.
		// Parser now rejects duplicate keys with a clear error.
		var error = parseAnimExpectingError('
sheet: testSheet
states: level(1, 2, 3, 4, 5)
animation @(level >= 3) @(level <= 5) {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_mid"
    }
}
');
		Assert.notNull(error, "Should error on duplicate state key in stacked conditionals");
		Assert.stringContains("level", error);
		Assert.stringContains("duplicate", error);
	}

	@Test
	public function testParseRangeConditional() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
states: level(1, 2, 3, 4, 5)
animation @(level => 1..2) {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_low"
    }
}
animation @(level => 3..5) {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_high"
    }
}
');
		Assert.notNull(result, "@(state => 1..5) range should parse");
		Assert.notNull(result.definedStates["level"]);
	}

	@Test
	public function testParseMetadataWithTypes() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
metadata {
    offsetX: 10
    speed: 1.5
    label: "hello"
    tint: #FF0000
}
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.notNull(result, "Metadata with int, float, string, color should parse");
		Assert.notNull(result.metadata);
		Assert.equals(10, result.metadata.getIntOrDefault("offsetX", 0));
		Assert.floatEquals(1.5, result.metadata.getFloatOrDefault("speed", 0.0));
		Assert.equals("hello", result.metadata.getStringOrDefault("label", ""));
	}

	@Test
	public function testParseMetadataWithConditionals() {
		// Parse and verify metadata values are accessible
		var input = byte.ByteData.ofString('
sheet: testSheet
states: direction(l, r)
metadata {
    @(direction=>l) offsetX: -5
    @(direction=>r) offsetX: 5
    speed: 10
}
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		var loader = new bh.base.ResourceLoader.CachingResourceLoader();
		var result = AnimParser.parseFile(input, "test-input", loader);
		Assert.notNull(result.metadata, "Should have metadata");
		Assert.equals(-5, result.metadata.getIntOrDefault("offsetX", 0, ["direction" => "l"]));
		Assert.equals(5, result.metadata.getIntOrDefault("offsetX", 0, ["direction" => "r"]));
		Assert.equals(10, result.metadata.getIntOrDefault("speed", 0));
	}

	@Test
	public function testParseHeaderName() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
animation idle {
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.notNull(result, "Animation with header name should parse");
		var d:Dynamic = result;
		Assert.equals(1, d.animations.length);
		Assert.equals("idle", d.animations[0].name);
	}

	@Test
	public function testParseCenter() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
center: 32, 48
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.notNull(result, "center: x,y should parse");
		var d:Dynamic = result;
		Assert.notNull(d.center);
		Assert.equals(32, d.center.x);
		Assert.equals(48, d.center.y);
	}

	@Test
	public function testParseFileLevelDefaults() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
fps: 10
loop: yes
animation {
    name: idle
    playlist {
        sheet: "test_idle"
    }
}
animation {
    name: walk
    playlist {
        sheet: "test_walk"
    }
}
');
		Assert.notNull(result, "File-level fps/loop defaults should parse");
		var d:Dynamic = result;
		Assert.equals(10, d.defaultFps);
		Assert.equals(-1, d.defaultLoop);
		Assert.equals(2, d.animations.length);
	}

	@Test
	public function testParseLoopCount() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
animation {
    name: idle
    fps: 4
    loop: 3
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.notNull(result, "loop: N should parse");
		var d:Dynamic = result;
		Assert.equals(3, d.animations[0].loop);
	}

	@Test
	public function testParsePlaylistFrameRange() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
animation {
    name: dodge
    fps: 4
    playlist {
        sheet: "test_dodge" frames: 0..3
    }
}
');
		Assert.notNull(result, "playlist with frames: range should parse");
		var d:Dynamic = result;
		Assert.equals(1, d.animations.length);
		Assert.equals("dodge", d.animations[0].name);
	}

	@Test
	public function testParseEventBare() {
		// Bare event: just "event <name>" (no keyword after name)
		var result = parseAnimExpectingSuccess('
sheet: testSheet
animation {
    name: hit
    fps: 10
    loop: yes
    playlist {
        sheet: "test_hit"
        event hit
    }
}
');
		Assert.notNull(result, "bare event should parse");
		var d:Dynamic = result;
		Assert.equals("hit", d.animations[0].name);
	}

	@Test
	public function testParseEventRandomPoint() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
animation {
    name: hit
    fps: 10
    loop: yes
    playlist {
        sheet: "test_hit"
        event hit random 0,-10, 10
    }
}
');
		Assert.notNull(result, "event random with point and radius should parse");
		var d:Dynamic = result;
		Assert.equals("hit", d.animations[0].name);
	}

	@Test
	public function testParseEventPoint() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
animation {
    name: fire
    fps: 10
    playlist {
        sheet: "test_fire"
        event fire 5, -10
    }
}
');
		Assert.notNull(result, "event with point should parse");
		var d:Dynamic = result;
		Assert.equals("fire", d.animations[0].name);
	}

	@Test
	public function testParseElseConditionalInExtrapoints() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
states: direction(l, r)
allowedExtraPoints: [fire]
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
    extrapoints {
        @(direction=>l) fire: -5, -19
        @else fire: 5, -19
    }
}
');
		Assert.notNull(result, "@else in extrapoints should parse");
		Assert.notNull(result.definedStates["direction"]);
	}

	@Test
	public function testParseAnimShorthand() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
fps: 10
anim idle(loop: yes): "test_idle"
anim walk: "test_walk"
anim hit(fps: 20, loop: 2): "test_hit"
');
		Assert.notNull(result, "anim shorthand should parse");
		var d:Dynamic = result;
		Assert.equals(3, d.animations.length);
		Assert.equals("idle", d.animations[0].name);
		Assert.equals("walk", d.animations[1].name);
		Assert.equals("hit", d.animations[2].name);
	}

	@Test
	public function testParseFinalConstants() {
		var result = parseAnimExpectingSuccess("
sheet: testSheet
@final OFFSET_X = 5
@final OFFSET_Y = -10
allowedExtraPoints: [fire]
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: \"test_idle\"
    }
    extrapoints {
        fire: $OFFSET_X, $OFFSET_Y
    }
}
");
		Assert.notNull(result, "@final constants should parse");
		var d:Dynamic = result;
		Assert.floatEquals(5.0, d.constants.get("OFFSET_X"));
		Assert.floatEquals(-10.0, d.constants.get("OFFSET_Y"));
	}

	@Test
	public function testParseStateInterpolation() {
		var result = parseAnimExpectingSuccess("
sheet: testSheet
states: direction(l, r)
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: \"test_${direction}_idle\"
    }
}
");
		Assert.notNull(result, "state interpolation in sheet names should parse");
		Assert.notNull(result.definedStates["direction"]);
		var d:Dynamic = result;
		Assert.equals(1, d.animations.length);
		Assert.equals("idle", d.animations[0].name);
	}

	// ===== Additional .anim parse negative tests =====

	@Test
	public function testParseEmptyAnimation() {
		var error = parseAnimExpectingError('
sheet: testSheet
animation {
}
');
		Assert.notNull(error, "Should error when animation body has no name/playlist");
		Assert.stringContains("name", error);
	}

	@Test
	public function testParseMissingFps() {
		var error = parseAnimExpectingError('
sheet: testSheet
animation {
    name: idle
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.notNull(error, "Should error when fps is not set anywhere");
		Assert.stringContains("fps", error);
	}

	@Test
	public function testParseMissingPlaylist() {
		var error = parseAnimExpectingError('
sheet: testSheet
animation {
    name: idle
    fps: 4
    loop: yes
}
');
		Assert.notNull(error, "Should error when playlist is missing");
		Assert.stringContains("playlist", error);
	}

	@Test
	public function testParseMissingAnimName() {
		var error = parseAnimExpectingError('
sheet: testSheet
animation {
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.notNull(error, "Should error when animation name is missing");
		Assert.stringContains("name", error);
	}

	@Test
	public function testParseDuplicateSheet() {
		var error = parseAnimExpectingError('
sheet: testSheet
sheet: testSheet2
animation {
    name: idle
    fps: 4
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.notNull(error, "Should error on duplicate sheet declaration");
		Assert.stringContains("sheet", error);
	}

	@Test
	public function testParseDuplicateStates() {
		var error = parseAnimExpectingError('
sheet: testSheet
states: direction(l, r)
states: color(red, blue)
animation {
    name: idle
    fps: 4
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.notNull(error, "Should error on duplicate states declaration");
		Assert.stringContains("states", error);
	}

	@Test
	public function testParseExtraPointNotDeclared() {
		var error = parseAnimExpectingError('
sheet: testSheet
allowedExtraPoints: [fire]
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
    extrapoints {
        missile: 5, -10
    }
}
');
		Assert.notNull(error, "Should error when extra point is not in allowedExtraPoints");
		Assert.stringContains("missile", error);
	}

	@Test
	public function testParseInvalidFps() {
		var error = parseAnimExpectingError('
sheet: testSheet
animation {
    name: idle
    fps: 0
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.notNull(error, "Should error when fps is 0");
		Assert.stringContains("fps", error);
	}

	@Test
	public function testParseInvalidLoopCount() {
		var error = parseAnimExpectingError('
sheet: testSheet
animation {
    name: idle
    fps: 4
    loop: 0
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.notNull(error, "Should error when loop count is 0");
		Assert.stringContains("loop", error);
	}

	@Test
	public function testParseUndeclaredState() {
		var error = parseAnimExpectingError('
sheet: testSheet
states: direction(l, r)
animation @(color=>red) {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.notNull(error, "Should error on undeclared state name");
		Assert.stringContains("color", error);
	}

	@Test
	public function testParseDuplicateFinalConstant() {
		var error = parseAnimExpectingError('
sheet: testSheet
@final X = 5
@final X = 10
animation {
    name: idle
    fps: 4
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.notNull(error, "Should error on duplicate @final constant");
		Assert.stringContains("X", error);
	}

	@Test
	public function testParseUndefinedConstantRef() {
		var error = parseAnimExpectingError("
sheet: testSheet
allowedExtraPoints: [fire]
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: \"test_idle\"
    }
    extrapoints {
        fire: $UNDEFINED, 0
    }
}
");
		Assert.notNull(error, "Should error on undefined $constant reference");
		Assert.stringContains("UNDEFINED", error);
	}

	@Test
	public function testParseSheetAfterAnimation() {
		var error = parseAnimExpectingError('
sheet: testSheet
animation {
    name: idle
    fps: 4
    playlist {
        sheet: "test_idle"
    }
}
sheet: anotherSheet
');
		Assert.notNull(error, "Should error when sheet: appears after animation");
		Assert.stringContains("sheet", error);
	}

	// ===== AnimMetadata API tests =====

	static function parseAnimWithMetadata(animSource:String):AnimMetadata {
		var input = byte.ByteData.ofString(animSource);
		var loader = new bh.base.ResourceLoader.CachingResourceLoader();
		var result = AnimParser.parseFile(input, "test-input", loader);
		Assert.notNull(result.metadata, "Should have metadata");
		return result.metadata;
	}

	@Test
	public function testMetadataGetIntOrDefault() {
		var meta = parseAnimWithMetadata('
sheet: testSheet
metadata {
    health: 100
    speed: 5
}
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.equals(100, meta.getIntOrDefault("health", 0));
		Assert.equals(5, meta.getIntOrDefault("speed", 0));
		Assert.equals(42, meta.getIntOrDefault("missing", 42));
	}

	@Test
	public function testMetadataGetIntOrException() {
		var meta = parseAnimWithMetadata('
sheet: testSheet
metadata {
    health: 100
}
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.equals(100, meta.getIntOrException("health"));
		var threw = false;
		try {
			meta.getIntOrException("missing");
		} catch (e:Dynamic) {
			threw = true;
		}
		Assert.isTrue(threw, "getIntOrException should throw for missing key");
	}

	@Test
	public function testMetadataGetIntWithStateSelector() {
		var meta = parseAnimWithMetadata('
sheet: testSheet
states: direction(l, r)
metadata {
    @(direction=>l) offsetX: -5
    @(direction=>r) offsetX: 5
    health: 100
}
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.equals(-5, meta.getIntOrDefault("offsetX", 0, ["direction" => "l"]));
		Assert.equals(5, meta.getIntOrDefault("offsetX", 0, ["direction" => "r"]));
		// Without selector, should still find unconditional entry
		Assert.equals(100, meta.getIntOrDefault("health", 0));
		Assert.equals(100, meta.getIntOrDefault("health", 0, ["direction" => "l"]));
	}

	@Test
	public function testMetadataGetFloatOrDefault() {
		var meta = parseAnimWithMetadata('
sheet: testSheet
metadata {
    speed: 1.5
    intVal: 10
}
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.floatEquals(1.5, meta.getFloatOrDefault("speed", 0.0));
		// Int should be returned as float
		Assert.floatEquals(10.0, meta.getFloatOrDefault("intVal", 0.0));
		Assert.floatEquals(3.14, meta.getFloatOrDefault("missing", 3.14));
	}

	@Test
	public function testMetadataGetFloatOrException() {
		var meta = parseAnimWithMetadata('
sheet: testSheet
metadata {
    speed: 2.5
}
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.floatEquals(2.5, meta.getFloatOrException("speed"));
		var threw = false;
		try {
			meta.getFloatOrException("missing");
		} catch (e:Dynamic) {
			threw = true;
		}
		Assert.isTrue(threw, "getFloatOrException should throw for missing key");
	}

	@Test
	public function testMetadataGetStringOrDefault() {
		var meta = parseAnimWithMetadata('
sheet: testSheet
metadata {
    label: "hello"
    count: 42
    rate: 1.5
}
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.equals("hello", meta.getStringOrDefault("label", ""));
		// Int/Float should be convertible to string
		Assert.equals("42", meta.getStringOrDefault("count", ""));
		Assert.equals("1.5", meta.getStringOrDefault("rate", ""));
		Assert.equals("default", meta.getStringOrDefault("missing", "default"));
	}

	@Test
	public function testStringEscapesAreTheSameAsInManim() {
		// \\, \n, \" and \uXXXX, as .manim takes them (PRS-25); a \\ before the closing quote is a
		// backslash and the quote still closes the string
		var meta = parseAnimWithMetadata('
sheet: testSheet
metadata {
    label: "a\\nb \\"q\\" back\\\\slash \\u0041 \\t"
    path: "dir\\\\"
    after: 7
}
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.equals("a\nb \"q\" back\\slash A \\t", meta.getStringOrDefault("label", ""));
		Assert.equals("dir\\", meta.getStringOrDefault("path", ""));
		Assert.equals(7, meta.getIntOrDefault("after", 0), "the string closed at its quote");
	}

	@Test
	public function testAFileStartingWithAByteOrderMarkParses() {
		final result = parseAnimExpectingSuccess(String.fromCharCode(0xFEFF) + '
sheet: testSheet
animation {
    name: idle
    fps: 4
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.notNull(result);
	}

	@Test
	public function testMetadataGetStringOrException() {
		var meta = parseAnimWithMetadata('
sheet: testSheet
metadata {
    label: "world"
}
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.equals("world", meta.getStringOrException("label"));
		var threw = false;
		try {
			meta.getStringOrException("missing");
		} catch (e:Dynamic) {
			threw = true;
		}
		Assert.isTrue(threw, "getStringOrException should throw for missing key");
	}

	@Test
	public function testMetadataGetStringWithStateSelector() {
		var meta = parseAnimWithMetadata('
sheet: testSheet
states: direction(l, r)
metadata {
    @(direction=>l) facing: "left"
    @(direction=>r) facing: "right"
}
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.equals("left", meta.getStringOrDefault("facing", "", ["direction" => "l"]));
		Assert.equals("right", meta.getStringOrDefault("facing", "", ["direction" => "r"]));
	}

	@Test
	public function testMetadataGetColorOrDefault() {
		var meta = parseAnimWithMetadata('
sheet: testSheet
metadata {
    tint: #FF0000
}
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		// #FF0000 bakes opaque alpha (strict-D parity) → 0xFFFF0000.
		Assert.equals(0xFFFF0000, meta.getColorOrDefault("tint", 0));
		Assert.equals(0xFFFFFF, meta.getColorOrDefault("missing", 0xFFFFFF));
	}

	@Test
	public function testMetadataGetColorOrException() {
		var meta = parseAnimWithMetadata('
sheet: testSheet
metadata {
    tint: #00FF00
}
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		// #00FF00 bakes opaque alpha (strict-D parity) → 0xFF00FF00.
		Assert.equals(0xFF00FF00, meta.getColorOrException("tint"));
		var threw = false;
		try {
			meta.getColorOrException("missing");
		} catch (e:Dynamic) {
			threw = true;
		}
		Assert.isTrue(threw, "getColorOrException should throw for missing key");
	}

	@Test
	public function testMetadataTypeMismatchIntFromString() {
		var meta = parseAnimWithMetadata('
sheet: testSheet
metadata {
    label: "hello"
}
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		var threw = false;
		try {
			meta.getIntOrDefault("label", 0);
		} catch (e:Dynamic) {
			threw = true;
		}
		Assert.isTrue(threw, "getIntOrDefault should throw for string value");
	}

	@Test
	public function testMetadataTypeMismatchColorFromString() {
		var meta = parseAnimWithMetadata('
sheet: testSheet
metadata {
    label: "hello"
}
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		var threw = false;
		try {
			meta.getColorOrDefault("label", 0);
		} catch (e:Dynamic) {
			threw = true;
		}
		Assert.isTrue(threw, "getColorOrDefault should throw for string value");
	}

	@Test
	public function testMetadataBestMatchPriority() {
		// More specific state match should win over less specific
		var meta = parseAnimWithMetadata('
sheet: testSheet
states: direction(l, r), color(red, blue)
metadata {
    score: 1
    @(direction=>l) score: 10
    @(direction=>l) @(color=>red) score: 100
}
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		// Two-state match should win over single-state match
		Assert.equals(100, meta.getIntOrDefault("score", 0, ["direction" => "l", "color" => "red"]));
		// Single-state match should win over unconditional
		Assert.equals(10, meta.getIntOrDefault("score", 0, ["direction" => "l", "color" => "blue"]));
	}

	@Test
	public function testMetadataCommaFormIsStacking() {
		// DEC-7: `.manim`'s comma form `@(a => x, b => y)` is accepted in `.anim` too, the same
		// as stacking `@(a => x) @(b => y)`
		var meta = parseAnimWithMetadata('
sheet: testSheet
states: direction(l, r), color(red, blue)
metadata {
    score: 1
    @(direction=>l) score: 10
    @(direction=>l, color=>red) score: 100
    @(direction => r, color != red) bonus: 7
}
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.equals(100, meta.getIntOrDefault("score", 0, ["direction" => "l", "color" => "red"]), "both hold: the two-state match");
		Assert.equals(10, meta.getIntOrDefault("score", 0, ["direction" => "l", "color" => "blue"]), "one holds: the one-state match");
		Assert.equals(7, meta.getIntOrDefault("bonus", 0, ["direction" => "r", "color" => "blue"]), "a negation after the comma");
		Assert.equals(0, meta.getIntOrDefault("bonus", 0, ["direction" => "r", "color" => "red"]), "the negation fails");
	}

	@Test
	public function testCommaFormInHeadersPlaylistsAndExtraPoints() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
states: direction(l, r), level(1, 2, 3)
allowedExtraPoints: [fire]
animation @(direction=>l, level >= 2) {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_a"
    }
}
animation @default {
    name: idle
    fps: 4
    loop: yes
    playlist @(direction=>r, level=>[1, 2]) {
        sheet: "test_b"
    }
    playlist @else(direction=>r, level=>3) {
        sheet: "test_c"
    }
    playlist @default {
        sheet: "test_d"
    }
    extrapoints {
        @(direction=>l, level=>1..2) fire: 1, 2
        @default fire: 0, 0
    }
}
');
		Assert.notNull(result, "the comma form parses in an animation header, a playlist, an @else and extra points");
	}

	@Test
	public function testCommaFormDuplicateStateRejected() {
		var error = parseAnimExpectingError('
sheet: testSheet
states: level(1, 2, 3, 4, 5)
animation @(level >= 3, level <= 5) {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_mid"
    }
}
');
		Assert.notNull(error, "one state twice in one @(...) is an error, as when stacked");
		Assert.stringContains("duplicate", error);
	}

	@Test
	public function testMetadataNullSelector() {
		var meta = parseAnimWithMetadata('
sheet: testSheet
metadata {
    health: 100
}
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		// Null state selector should match unconditional entries
		Assert.equals(100, meta.getIntOrDefault("health", 0, null));
	}

	// ===== AnimationSM unit tests =====

	@Test
	public function testAnimSMAddAndPlay() {
		var sm = new bh.stateanim.AnimationSM([]);
		var dummyTile = h2d.Tile.fromColor(0xFF0000, 8, 8);
		var frame = new bh.stateanim.AnimationFrame(dummyTile, 0.1, 0, 0, 8, 8);
		sm.addAnimationState("idle", [Frame(frame)], -1, []);
		sm.play("idle");
		Assert.equals("idle", sm.getCurrentAnimName());
	}

	@Test
	public function testAnimSMPlayUnknownThrows() {
		var sm = new bh.stateanim.AnimationSM([]);
		var threw = false;
		try {
			sm.play("nonexistent");
		} catch (e:Dynamic) {
			threw = true;
		}
		Assert.isTrue(threw, "play() should throw for unknown animation");
	}

	@Test
	public function testAnimSMDuplicateStateThrows() {
		var sm = new bh.stateanim.AnimationSM([]);
		var dummyTile = h2d.Tile.fromColor(0xFF0000, 8, 8);
		var frame = new bh.stateanim.AnimationFrame(dummyTile, 0.1, 0, 0, 8, 8);
		sm.addAnimationState("idle", [Frame(frame)], -1, []);
		var threw = false;
		try {
			sm.addAnimationState("idle", [Frame(frame)], -1, []);
		} catch (e:Dynamic) {
			threw = true;
		}
		Assert.isTrue(threw, "addAnimationState should throw on duplicate name");
	}

	@Test
	public function testAnimSMIsFinishedNoLoop() {
		var sm = new bh.stateanim.AnimationSM([], true);
		var dummyTile = h2d.Tile.fromColor(0xFF0000, 8, 8);
		var frame = new bh.stateanim.AnimationFrame(dummyTile, 0.1, 0, 0, 8, 8);
		sm.addAnimationState("once", [Frame(frame)], 0, []);
		sm.play("once");
		Assert.isFalse(sm.isFinished());
		sm.update(0.2); // advance past frame duration
		Assert.isTrue(sm.isFinished());
	}

	@Test
	public function testAnimSMIsFinishedInfiniteLoop() {
		var sm = new bh.stateanim.AnimationSM([], true);
		var dummyTile = h2d.Tile.fromColor(0xFF0000, 8, 8);
		var frame = new bh.stateanim.AnimationFrame(dummyTile, 0.1, 0, 0, 8, 8);
		sm.addAnimationState("loop", [Frame(frame)], -1, []);
		sm.play("loop");
		sm.update(1.0);
		Assert.isFalse(sm.isFinished());
	}

	@Test
	public function testAnimSMFinishedCallback() {
		var sm = new bh.stateanim.AnimationSM([], true);
		var dummyTile = h2d.Tile.fromColor(0xFF0000, 8, 8);
		var frame = new bh.stateanim.AnimationFrame(dummyTile, 0.1, 0, 0, 8, 8);
		sm.addAnimationState("once", [Frame(frame)], 0, []);
		var finished = false;
		sm.onFinished = function() { finished = true; };
		sm.play("once");
		sm.update(0.2);
		Assert.isTrue(finished, "onFinished should fire when animation ends");
	}

	@Test
	public function testAnimSMEventCallback() {
		var sm = new bh.stateanim.AnimationSM([], true);
		var dummyTile = h2d.Tile.fromColor(0xFF0000, 8, 8);
		var frame = new bh.stateanim.AnimationFrame(dummyTile, 0.1, 0, 0, 8, 8);
		var events:Array<bh.stateanim.AnimationSM.AnimationEvent> = [];
		sm.onAnimationEvent = function(e) { events.push(e); };
		sm.addAnimationState("fire", [
			Frame(frame),
			Event(Trigger("hit")),
			Frame(frame)
		], 0, []);
		sm.play("fire");
		sm.update(0.15); // past first frame, trigger event
		Assert.equals(1, events.length);
		switch events[0] {
			case Trigger(data): Assert.equals("hit", data);
			default: Assert.fail("Expected Trigger event");
		}
	}

	@Test
	public function testAnimSMPaused() {
		var sm = new bh.stateanim.AnimationSM([], true);
		var dummyTile = h2d.Tile.fromColor(0xFF0000, 8, 8);
		var frame = new bh.stateanim.AnimationFrame(dummyTile, 0.5, 0, 0, 8, 8);
		sm.addAnimationState("idle", [Frame(frame)], 0, []);
		sm.play("idle");
		sm.paused = true;
		sm.update(1.0);
		Assert.isFalse(sm.isFinished(), "Paused animation should not advance");
	}

	@Test
	public function testAnimSMGetExtraPoint() {
		var sm = new bh.stateanim.AnimationSM([], true);
		var dummyTile = h2d.Tile.fromColor(0xFF0000, 8, 8);
		var frame = new bh.stateanim.AnimationFrame(dummyTile, 0.1, 0, 0, 8, 8);
		var extraPts:Map<String, h2d.col.IPoint> = ["fire" => new h2d.col.IPoint(5, -10)];
		sm.addAnimationState("idle", [Frame(frame)], -1, extraPts);
		sm.play("idle");
		var pt = sm.getExtraPoint("fire");
		Assert.notNull(pt);
		Assert.equals(5, pt.x);
		Assert.equals(-10, pt.y);
		Assert.isNull(sm.getExtraPoint("nonexistent"));
	}

	@Test
	public function testAnimSMLoopCount() {
		var sm = new bh.stateanim.AnimationSM([], true);
		var dummyTile = h2d.Tile.fromColor(0xFF0000, 8, 8);
		var frame = new bh.stateanim.AnimationFrame(dummyTile, 0.1, 0, 0, 8, 8);
		sm.addAnimationState("blink", [Frame(frame)], 2, []);
		sm.play("blink");
		Assert.isFalse(sm.isFinished());
		sm.update(0.15); // loop 1
		Assert.isFalse(sm.isFinished());
		sm.update(0.1); // loop 2
		Assert.isFalse(sm.isFinished());
		sm.update(0.1); // done
		Assert.isTrue(sm.isFinished());
	}

	@Test
	public function testAnimSMNoCurrentAnim() {
		var sm = new bh.stateanim.AnimationSM([]);
		Assert.isNull(sm.getCurrentAnimName());
		Assert.isTrue(sm.isFinished());
	}

	@Test
	public function testAnimSMGetExtraPointNames() {
		var sm = new bh.stateanim.AnimationSM([], true);
		var dummyTile = h2d.Tile.fromColor(0xFF0000, 8, 8);
		var frame = new bh.stateanim.AnimationFrame(dummyTile, 0.1, 0, 0, 8, 8);
		var extraPts:Map<String, h2d.col.IPoint> = [
			"fire" => new h2d.col.IPoint(5, -10),
			"targeting" => new h2d.col.IPoint(0, -12)
		];
		sm.addAnimationState("idle", [Frame(frame)], -1, extraPts);
		sm.play("idle");
		var names = sm.getExtraPointNames();
		Assert.equals(2, names.length);
		Assert.isTrue(names.contains("fire"));
		Assert.isTrue(names.contains("targeting"));
	}

	@Test
	public function testAnimSMPointEvent() {
		var sm = new bh.stateanim.AnimationSM([], true);
		var dummyTile = h2d.Tile.fromColor(0xFF0000, 8, 8);
		var frame = new bh.stateanim.AnimationFrame(dummyTile, 0.1, 0, 0, 8, 8);
		var events:Array<bh.stateanim.AnimationSM.AnimationEvent> = [];
		sm.onAnimationEvent = function(e) { events.push(e); };
		sm.addAnimationState("fire", [
			Frame(frame),
			Event(PointEvent("muzzle", new h2d.col.IPoint(10, -5)))
		], 0, []);
		sm.play("fire");
		sm.update(0.15);
		Assert.equals(1, events.length);
		switch events[0] {
			case PointEvent(name, pt):
				Assert.equals("muzzle", name);
				Assert.equals(10, pt.x);
				Assert.equals(-5, pt.y);
			default: Assert.fail("Expected PointEvent");
		}
	}

	@Test
	public function testAnimSMRandomPointEvent() {
		var sm = new bh.stateanim.AnimationSM([], true);
		sm.randomFunc = function() { return 0.5; }; // deterministic
		var dummyTile = h2d.Tile.fromColor(0xFF0000, 8, 8);
		var frame = new bh.stateanim.AnimationFrame(dummyTile, 0.1, 0, 0, 8, 8);
		var events:Array<bh.stateanim.AnimationSM.AnimationEvent> = [];
		sm.onAnimationEvent = function(e) { events.push(e); };
		sm.addAnimationState("hit", [
			Frame(frame),
			Event(RandomPointEvent("spark", new h2d.col.IPoint(0, 0), 10.0))
		], 0, []);
		sm.play("hit");
		sm.update(0.15);
		Assert.equals(1, events.length);
		switch events[0] {
			case PointEvent(name, pt):
				Assert.equals("spark", name);
				// With random=0.5: angle=PI, radius=5 => x=~-5, y=~0
				Assert.isTrue(pt != null);
			default: Assert.fail("Expected PointEvent from random");
		}
	}

	@Test
	public function testAnimSMEventOpensPlaylist() {
		// An event before the first frame: fired as the animation starts, then the frame shows.
		// It used to be read over and over until the loop guard threw "animation loop detected".
		var sm = new bh.stateanim.AnimationSM([], true);
		var dummyTile = h2d.Tile.fromColor(0xFF0000, 8, 8);
		var frame = new bh.stateanim.AnimationFrame(dummyTile, 0.1, 0, 0, 8, 8);
		var events:Array<bh.stateanim.AnimationSM.AnimationEvent> = [];
		sm.onAnimationEvent = function(e) { events.push(e); };
		sm.addAnimationState("fire", [
			Event(PointEvent("muzzle", new h2d.col.IPoint(48, -1))),
			Frame(frame),
			Event(PointEvent("muzzle", new h2d.col.IPoint(35, -1))),
			Frame(frame)
		], 0, []);
		sm.play("fire");
		Assert.equals(1, events.length, "the opening event fires as the animation starts");
		Assert.notNull(sm.getCurrentFrame(), "and the first frame shows");
		sm.update(0.15);
		Assert.equals(2, events.length, "the next frame's event fires as it comes up");
		switch events[1] {
			case PointEvent(name, pt):
				Assert.equals("muzzle", name);
				Assert.equals(35, pt.x);
			default: Assert.fail("Expected PointEvent");
		}
	}

	@Test
	public function testAnimSMLoopingEventOpensPlaylist() {
		// Looping back to an opening event goes through it again, once per loop.
		var sm = new bh.stateanim.AnimationSM([], true);
		var dummyTile = h2d.Tile.fromColor(0xFF0000, 8, 8);
		var frame = new bh.stateanim.AnimationFrame(dummyTile, 0.1, 0, 0, 8, 8);
		var ticks = 0;
		sm.onAnimationEvent = function(e) { ticks++; };
		sm.addAnimationState("idle", [Event(Trigger("tick")), Frame(frame)], -1, []);
		sm.play("idle");
		Assert.equals(1, ticks);
		sm.update(0.25);
		Assert.equals(3, ticks, "one tick per pass through the playlist");
	}

	@Test
	public function testAnimSMPlayFromOpeningEventShowsNewAnimFirstFrame() {
		// A handler that switches animation on an opening event: the new animation starts at its
		// own first frame, not one past it.
		var sm = new bh.stateanim.AnimationSM([], true);
		var first = new bh.stateanim.AnimationFrame(h2d.Tile.fromColor(0xFF0000, 8, 8), 0.1, 0, 0, 8, 8);
		var second = new bh.stateanim.AnimationFrame(h2d.Tile.fromColor(0x00FF00, 8, 8), 0.1, 0, 0, 8, 8);
		var opening = new bh.stateanim.AnimationFrame(h2d.Tile.fromColor(0x0000FF, 8, 8), 0.1, 0, 0, 8, 8);
		sm.addAnimationState("start", [Event(Trigger("go")), Frame(opening)], 0, []);
		sm.addAnimationState("next", [Frame(first), Frame(second)], 0, []);
		sm.onAnimationEvent = function(e) {
			if (sm.getCurrentAnimName() == "start")
				sm.play("next");
		};
		sm.play("start");
		Assert.equals("next", sm.getCurrentAnimName());
		Assert.equals(0, sm.currentStateIndex, "the new animation is on its first state");
		Assert.isTrue(sm.getCurrentFrame() != null && sm.getCurrentFrame().tile == first.tile, "and shows its first frame");
	}

	@Test
	public function testAnimSMPlayFromOpeningEventDoesNotFinishOneFrameAnim() {
		// Same switch into a one-frame, non-looping animation: it must show its frame for the
		// frame's duration, not report finished straight away.
		var sm = new bh.stateanim.AnimationSM([], true);
		var only = new bh.stateanim.AnimationFrame(h2d.Tile.fromColor(0xFF0000, 8, 8), 0.1, 0, 0, 8, 8);
		var opening = new bh.stateanim.AnimationFrame(h2d.Tile.fromColor(0x0000FF, 8, 8), 0.1, 0, 0, 8, 8);
		sm.addAnimationState("start", [Event(Trigger("go")), Frame(opening)], 0, []);
		sm.addAnimationState("single", [Frame(only)], 0, []);
		var finished = 0;
		sm.onFinished = function() finished++;
		sm.onAnimationEvent = function(e) {
			if (sm.getCurrentAnimName() == "start")
				sm.play("single");
		};
		sm.play("start");
		Assert.equals(0, finished, "a one-frame animation just started is not finished");
		Assert.isFalse(sm.isFinished());
		sm.update(0.15);
		Assert.equals(1, finished, "it finishes once its frame has shown");
	}

	// ===== Full integration: parse .anim and create AnimSM =====

	@Test
	public function testParseMetadataConditionalFullExample() {
		var input = byte.ByteData.ofString('
sheet: testSheet
states: direction(l, r)
metadata {
    @(direction=>l) offsetX: -5
    @(direction=>r) offsetX: 5
}
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		var loader = new bh.base.ResourceLoader.CachingResourceLoader();
		var result = AnimParser.parseFile(input, "test-input", loader);
		Assert.notNull(result.definedStates);
		Assert.notNull(result.definedStates["direction"]);
		Assert.equals(2, result.definedStates["direction"].length);
		Assert.notNull(result.metadata);
		Assert.equals(-5, result.metadata.getIntOrDefault("offsetX", 0, ["direction" => "l"]));
		Assert.equals(5, result.metadata.getIntOrDefault("offsetX", 0, ["direction" => "r"]));
	}

	// ===== AnimMetadata state-selector API (additional coverage) =====

	@Test
	public function testMetadataGetFloatWithStateSelector() {
		// Existing tests cover float without state selector; this tests float WITH state
		var input = byte.ByteData.ofString('
sheet: testSheet
states: size(small, large)
metadata {
    @(size=>small) scale: 0.5
    @(size=>large) scale: 2.0
}
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		var loader = new bh.base.ResourceLoader.CachingResourceLoader();
		var result = AnimParser.parseFile(input, "test-input", loader);
		var meta = result.metadata;
		Assert.notNull(meta);
		Assert.floatEquals(0.5, meta.getFloatOrDefault("scale", 1.0, ["size" => "small"]));
		Assert.floatEquals(2.0, meta.getFloatOrDefault("scale", 1.0, ["size" => "large"]));
		Assert.floatEquals(1.0, meta.getFloatOrDefault("missing", 1.0));
	}

	@Test
	public function testMetadataGetColorWithStateSelector() {
		// Existing testMetadataGetColorOrDefault tests color without state; this tests WITH state
		var input = byte.ByteData.ofString('
sheet: testSheet
states: type(fire, ice)
metadata {
    @(type=>fire) tint: #FF0000
    @(type=>ice) tint: #0000FF
}
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		var loader = new bh.base.ResourceLoader.CachingResourceLoader();
		var result = AnimParser.parseFile(input, "test-input", loader);
		var meta = result.metadata;
		Assert.notNull(meta);
		// Color literals bake opaque alpha (strict-D parity).
		Assert.equals(0xFFFF0000, meta.getColorOrDefault("tint", 0, ["type" => "fire"]));
		Assert.equals(0xFF0000FF, meta.getColorOrDefault("tint", 0, ["type" => "ice"]));
		Assert.equals(0xFFFFFF, meta.getColorOrDefault("missing", 0xFFFFFF));
	}

	@Test
	public function testMetadataExceptionMessageContent() {
		// Existing testMetadataGetIntOrException checks throws but not message content
		var input = byte.ByteData.ofString('
sheet: testSheet
metadata {
    damage: 50
}
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		var loader = new bh.base.ResourceLoader.CachingResourceLoader();
		var result = AnimParser.parseFile(input, "test-input", loader);
		var meta = result.metadata;
		Assert.notNull(meta);
		Assert.equals(50, meta.getIntOrException("damage"));
		var threw = false;
		try {
			meta.getIntOrException("missing");
		} catch (e:Dynamic) {
			threw = true;
			Assert.stringContains("missing", Std.string(e));
		}
		Assert.isTrue(threw, "getIntOrException should throw for missing key");
	}

	// ===== .anim filter parsing tests (#12) =====

	@Test
	public function testFilterTint() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
animation {
    name: idle
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
    filters {
        tint: #FF0000
    }
}
');
		Assert.notNull(result, "tint filter should parse");
		var d:Dynamic = result;
		Assert.notNull(d.animations[0].filters);
		Assert.equals(1, d.animations[0].filters.length);
	}

	@Test
	public function testFilterBrightness() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
animation {
    name: idle
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
    filters {
        brightness: 0.8
    }
}
');
		Assert.notNull(result, "brightness filter should parse");
		var d:Dynamic = result;
		Assert.notNull(d.animations[0].filters);
		Assert.equals(1, d.animations[0].filters.length);
	}

	@Test
	public function testFilterSaturate() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
animation {
    name: idle
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
    filters {
        saturate: 0.5
    }
}
');
		Assert.notNull(result, "saturate filter should parse");
		var d:Dynamic = result;
		Assert.notNull(d.animations[0].filters);
		Assert.equals(1, d.animations[0].filters.length);
	}

	@Test
	public function testFilterGrayscale() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
animation {
    name: idle
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
    filters {
        grayscale: 1.0
    }
}
');
		Assert.notNull(result, "grayscale filter should parse");
		var d:Dynamic = result;
		Assert.notNull(d.animations[0].filters);
		Assert.equals(1, d.animations[0].filters.length);
	}

	@Test
	public function testFilterHue() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
animation {
    name: idle
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
    filters {
        hue: 90.0
    }
}
');
		Assert.notNull(result, "hue filter should parse");
		var d:Dynamic = result;
		Assert.notNull(d.animations[0].filters);
		Assert.equals(1, d.animations[0].filters.length);
	}

	@Test
	public function testFilterOutline() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
animation {
    name: idle
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
    filters {
        outline: 2.0, #FFFF00
    }
}
');
		Assert.notNull(result, "outline filter should parse");
		var d:Dynamic = result;
		Assert.notNull(d.animations[0].filters);
		Assert.equals(1, d.animations[0].filters.length);
	}

	@Test
	public function testFilterPixelOutline() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
animation {
    name: idle
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
    filters {
        pixelOutline: #00FF00
    }
}
');
		Assert.notNull(result, "pixelOutline filter should parse");
		var d:Dynamic = result;
		Assert.notNull(d.animations[0].filters);
		Assert.equals(1, d.animations[0].filters.length);
	}

	@Test
	public function testFilterReplaceColor() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
animation {
    name: idle
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
    filters {
        replaceColor: [#FF0000, #00FF00] => [#0000FF, #FFFF00]
    }
}
');
		Assert.notNull(result, "replaceColor filter should parse");
		var d:Dynamic = result;
		Assert.notNull(d.animations[0].filters);
		Assert.equals(1, d.animations[0].filters.length);
	}

	@Test
	public function testFilterMultiple() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
animation {
    name: idle
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
    filters {
        tint: #FF4444
        brightness: 0.8
        outline: 1.0, #FFFFFF
    }
}
');
		Assert.notNull(result, "multiple filters should parse");
		var d:Dynamic = result;
		Assert.notNull(d.animations[0].filters);
		Assert.equals(3, d.animations[0].filters.length);
	}

	@Test
	public function testFilterWithConditionals() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
states: level(1, 2, 3, 4, 5)
animation {
    name: idle
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
    filters {
        @(level >= 3) outline: 2.0, #FFFF00
        @else pixelOutline: #00FF00
        tint: #FF0000
    }
}
');
		Assert.notNull(result, "filters with state conditionals should parse");
		var d:Dynamic = result;
		Assert.notNull(d.animations[0].filters);
		Assert.equals(3, d.animations[0].filters.length);
	}

	@Test
	public function testFilterWithDefault() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
states: team(red, blue)
animation {
    name: idle
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
    filters {
        @(team=>red) tint: #FF0000
        @(team=>blue) tint: #0000FF
        @default tint: #FFFFFF
    }
}
');
		Assert.notNull(result, "filters with @default should parse");
		var d:Dynamic = result;
		Assert.notNull(d.animations[0].filters);
		Assert.equals(3, d.animations[0].filters.length);
	}

	@Test
	public function testFilterNone() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
animation {
    name: idle
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
    filters {
        none
    }
}
');
		Assert.notNull(result, "filter none should parse");
		var d:Dynamic = result;
		Assert.notNull(d.animations[0].filters);
		Assert.equals(1, d.animations[0].filters.length);
	}

	@Test
	public function testPlaylistFilter() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
animation {
    name: hit
    fps: 10
    playlist {
        sheet: "test_hit_01"
        filter tint: #FF0000
        sheet: "test_hit_02"
        filter none
        sheet: "test_hit_03"
    }
}
');
		Assert.notNull(result, "playlist filter entries should parse");
		var d:Dynamic = result;
		Assert.equals("hit", d.animations[0].name);
	}

	@Test
	public function testPlaylistFilterMultiple() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
animation {
    name: hit
    fps: 10
    playlist {
        filter tint: #FF0000
        filter outline: 1.0, #FFFFFF
        sheet: "test_hit_01"
        filter none
        sheet: "test_hit_02"
    }
}
');
		Assert.notNull(result, "multiple playlist filter entries should parse");
		var d:Dynamic = result;
		Assert.equals("hit", d.animations[0].name);
	}

	@Test
	public function testFilterUnknownType() {
		var error = parseAnimExpectingError('
sheet: testSheet
animation {
    name: idle
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
    filters {
        blur: 5.0
    }
}
');
		Assert.notNull(error, "unknown filter type should fail");
		Assert.stringContains("blur", error);
	}

	@Test
	public function testFilterOutlineMissingColor() {
		var error = parseAnimExpectingError('
sheet: testSheet
animation {
    name: idle
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
    filters {
        outline: 1.0
    }
}
');
		Assert.notNull(error, "outline missing color should fail");
		Assert.stringContains("expected", error);
	}

	@Test
	public function testFilterReplaceColorMismatchLength() {
		var error = parseAnimExpectingError('
sheet: testSheet
animation {
    name: idle
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
    filters {
        replaceColor: [#FF0000, #00FF00] => [#0000FF]
    }
}
');
		Assert.notNull(error, "replaceColor length mismatch should fail");
		Assert.stringContains("replaceColor", error);
	}

	@Test
	public function testFilterNegativeFloat() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
animation {
    name: idle
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
    filters {
        brightness: -0.5
    }
}
');
		Assert.notNull(result, "negative float in filter should parse");
		var d:Dynamic = result;
		Assert.notNull(d.animations[0].filters);
		Assert.equals(1, d.animations[0].filters.length);
	}

	// ===== @default conditional tests =====

	@Test
	public function testDefaultConditionalInExtrapoints() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
states: direction(l, r, u, d)
allowedExtraPoints: [fire]
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
    extrapoints {
        @(direction=>l) fire: -5, -19
        @(direction=>r) fire: 5, -19
        @default fire: 0, -19
    }
}
');
		Assert.notNull(result, "@default in extrapoints should parse");
		Assert.notNull(result.definedStates["direction"]);
		Assert.equals(4, result.definedStates["direction"].length);
	}

	@Test
	public function testDefaultConditionalInMetadata() {
		var input = byte.ByteData.ofString('
sheet: testSheet
states: team(red, blue, green)
metadata {
    @(team=>red) tint: #FF0000
    @(team=>blue) tint: #0000FF
    @default tint: #FFFFFF
    speed: 10
}
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		var loader = new bh.base.ResourceLoader.CachingResourceLoader();
		var result = AnimParser.parseFile(input, "test-input", loader);
		Assert.notNull(result.metadata, "Should have metadata");
		// Color literals bake opaque alpha (strict-D parity).
		Assert.equals(0xFFFF0000, result.metadata.getColorOrDefault("tint", 0, ["team" => "red"]));
		Assert.equals(0xFF0000FF, result.metadata.getColorOrDefault("tint", 0, ["team" => "blue"]));
		Assert.equals(0xFFFFFFFF, result.metadata.getColorOrDefault("tint", 0, ["team" => "green"]));
		Assert.equals(10, result.metadata.getIntOrDefault("speed", 0));
	}

	@Test
	public function testDefaultConditionalInPlaylist() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
states: team(red, blue, green)
animation {
    name: idle
    fps: 4
    loop: yes
    playlist @(team=>red) {
        sheet: "test_idle_red"
    }
    playlist @default {
        sheet: "test_idle_default"
    }
}
');
		Assert.notNull(result, "@default in playlist should parse");
		var d:Dynamic = result;
		Assert.equals(1, d.animations.length);
	}

	@Test
	public function testElseAndDefaultCombined() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
states: level(1, 2, 3, 4, 5)
allowedExtraPoints: [fire]
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
    extrapoints {
        @(level=>1) fire: -5, -19
        @else(level=>2) fire: 5, -19
        @default fire: 0, -10
    }
}
');
		Assert.notNull(result, "@else and @default combined in extrapoints should parse");
		Assert.equals(5, result.definedStates["level"].length);
	}

	// ===== Typed event metadata tests =====

	@Test
	public function testEventMetadataTrigger() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
animation {
    name: hit
    fps: 10
    playlist {
        sheet: "test_hit"
        event impact { damage:int => 5, element => "fire" }
    }
}
');
		Assert.notNull(result, "trigger event with typed metadata should parse");
		var d:Dynamic = result;
		Assert.equals("hit", d.animations[0].name);
	}

	// Note: `event name x,y { meta }` and `event name random x,y,r { meta }`
	// are rejected at parse time — the runtime event payload cannot carry both,
	// and the point/random spec used to be silently dropped. Covered by
	// testEventWithPointSpecAndMetadataBlockIsRejected.

	@Test
	public function testEventMetadataAllTypes() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
animation {
    name: hit
    fps: 10
    playlist {
        sheet: "test_hit"
        event hit { damage:int => 42, speed:float => 1.5, label => "crit", tint => #FF0000, active => true }
    }
}
');
		Assert.notNull(result, "event metadata with int, float, string, color, bool types should parse");
		var d:Dynamic = result;
		Assert.equals("hit", d.animations[0].name);
	}

	// ===== Playlist reachability validation (bug 1.1) =====

	@Test
	public function testUnreachablePlaylistWithNoExtraPointsDetected() {
		// Bug: playlist validation is nested inside the extraPoint loop.
		// When an animation has 0 extra points, the playlist validation is
		// skipped entirely. This test has an unreachable playlist @(direction=>up)
		// but no extra points — should still be caught.
		var error = parseAnimExpectingError('
sheet: testSheet
states: direction(l, r)
animation {
    name: idle
    fps: 4
    loop: yes
    playlist @(direction=>l) {
        sheet: "test_idle_l"
    }
    playlist @(direction=>r) {
        sheet: "test_idle_r"
    }
    playlist @(direction=>up) {
        sheet: "test_idle_up"
    }
}
');
		Assert.notNull(error, "Unreachable playlist with no extra points should be detected");
	}

	@Test
	public function testReachablePlaylistWithNoExtraPointsStillPasses() {
		// Verify that the fix doesn't break valid animations with no extra points.
		var result = parseAnimExpectingSuccess('
sheet: testSheet
states: direction(l, r)
animation {
    name: idle
    fps: 4
    loop: yes
    playlist @(direction=>l) {
        sheet: "test_idle_l"
    }
    playlist @(direction=>r) {
        sheet: "test_idle_r"
    }
}
');
		Assert.notNull(result, "Valid animation with no extra points should parse");
	}

	// ===== Unterminated block comment tests =====

	@Test
	public function testUnterminatedBlockComment() {
		var error = parseAnimExpectingError('
sheet: testSheet
/* this comment is never closed
animation idle {
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
}
');
		Assert.notNull(error, "Should throw error for unterminated block comment");
		Assert.stringContains("Unterminated block comment", error);
	}

	@Test
	public function testUnterminatedBlockCommentAtEof() {
		var error = parseAnimExpectingError('
sheet: testSheet
animation idle {
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
}
/*
');
		Assert.notNull(error, "Should throw error for unterminated block comment at EOF");
		Assert.stringContains("Unterminated block comment", error);
	}

	// ===== Color literal alpha semantics (strict-D parity with .manim) =====

	@Test
	public function testAnimColorLiteralsBakeOpaqueAlpha() {
		// .manim strict-D bakes 0xFF alpha on 3- and 6-digit CSS color forms.
		// .anim color literals must match — otherwise replaceColor writes fully
		// transparent pixels and getColorOr* returns alpha-0 ints.
		var meta = parseAnimWithMetadata('
sheet: testSheet
metadata {
    tint: #FF0000
    shade: #F00
}
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.equals(0xFF, meta.getColorOrException("tint") >>> 24,
			'#FF0000 must carry baked opaque alpha (0xFFFF0000), got 0x' + (StringTools.hex(meta.getColorOrException("tint"), 8)));
		Assert.equals(0xFF, meta.getColorOrException("shade") >>> 24,
			'#F00 must carry baked opaque alpha (0xFFFF0000), got 0x' + (StringTools.hex(meta.getColorOrException("shade"), 8)));
	}

	@Test
	public function testAnimEightDigitColorKeepsExplicitAlpha() {
		// Pin: the 8-digit #RRGGBBAA form already stores explicit alpha — the
		// opaque-alpha bake for short forms must not disturb it.
		var meta = parseAnimWithMetadata('
sheet: testSheet
metadata {
    glow: #FF000080
}
animation {
    name: idle
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
    }
}
');
		Assert.equals(0x80, meta.getColorOrException("glow") >>> 24,
			'#FF000080 must keep its explicit alpha 0x80, got 0x' + (StringTools.hex(meta.getColorOrException("glow"), 8)));
	}

	// ===== Per-instance extraPoints / filters (load cache must not share mutable state) =====

	@Test
	public function testCreateAnimSMInstancesDoNotShareExtraPointsOrFilters() {
		// The load() cache may share immutable parse data, but each AnimationSM
		// must get its own extraPoints IPoint map and its own filter instance —
		// otherwise mutating one SM corrupts every SM built from the same cache.
		var input = byte.ByteData.ofString('
sheet: crew2
allowedExtraPoints: [pt]
states: direction(l, r)
fps: 4
animation walk {
    fps: 4
    loop: yes
    playlist { sheet: "marine_' + ("${direction}") + '_idle" }
    extrapoints { pt: 3, 4 }
    filters { brightness: 0.8 }
}
');
		var loader:bh.base.ResourceLoader = bh.test.TestResourceLoader.createLoader(false);
		var parsed = AnimParser.parseFile(input, "test-input", loader);
		var sm1 = parsed.createAnimSM(["direction" => "l"]);
		var sm2 = parsed.createAnimSM(["direction" => "l"]);

		var p1 = sm1.getExtraPointForAnim("pt", "walk");
		var p2 = sm2.getExtraPointForAnim("pt", "walk");
		Assert.notNull(p1);
		Assert.notNull(p2);
		p1.x = 999;
		Assert.equals(3, p2.x,
			"mutating one AnimationSM's extra point must not corrupt another SM built from the same parse result");

		@:privateAccess var f1 = sm1.animationStates.get("walk").filter;
		@:privateAccess var f2 = sm2.animationStates.get("walk").filter;
		Assert.notNull(f1);
		Assert.isFalse(f1 == f2, "each AnimationSM must receive its own filter instance, not a shared cached one");
	}

	// ===== Event point/random spec combined with metadata block =====

	@Test
	public function testEventWithPointSpecAndMetadataBlockIsRejected() {
		// `event name x,y { meta }` parses today but silently DROPS the point
		// spec — the event is delivered with metadata only. Until the event
		// payload can carry both, this must be a parse error, not silent data loss.
		var error = parseAnimExpectingError('
sheet: testSheet
states: direction(l, r)
animation idle {
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
        event boom 5,6 { power => 2 }
    }
}
');
		Assert.notNull(error, "event with BOTH a point spec and a metadata block must be rejected — the point is silently dropped today");

		var errorRandom = parseAnimExpectingError('
sheet: testSheet
states: direction(l, r)
animation idle {
    fps: 4
    loop: yes
    playlist {
        sheet: "test_idle"
        event boom random 5,6,10 { power => 2 }
    }
}
');
		Assert.notNull(errorRandom, "event with BOTH a random spec and a metadata block must be rejected — the random spec is silently dropped today");
	}

	// ===== Stacked condition + @else in one animation header =====

	@Test
	public function testConditionFollowedByElseInOneHeaderIsRejected() {
		// `animation name @(x=>a) @else(y=>b)` silently DISCARDS the first
		// condition today (parseStates returns only the @else selector). The
		// combination has no defined meaning and must be a parse error.
		// The @default sibling keeps state coverage complete, so nothing else
		// errors — today this parses fine with @(direction=>l) silently dropped.
		var error = parseAnimExpectingError('
sheet: testSheet
states: direction(l, r)
animation idle @(direction=>l) @else(direction=>r) {
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
}
animation idle @default {
    fps: 4
    loop: yes
    playlist { sheet: "test_idle_default" }
}
');
		Assert.notNull(error, "a condition followed by @else in the same animation header must be a parse error — the first condition is silently discarded today");
	}

	@Test
	public function testAmbiguousAnimationSelectorErrorIsStructured() {
		// When two animations tie for the best state match, parse-time
		// validation throws. That error must be a structured parser error
		// (positioned, typed) — not a raw string that catch sites (strict mode,
		// hot reload, DevBridge) cannot classify or position.
		// The multi-value arm and the single-value arm both match direction=l
		// with equal score.
		var caught:Dynamic = null;
		try {
			var input = byte.ByteData.ofString('
sheet: testSheet
states: direction(l, r)
animation idle @(direction=>[l, r]) {
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
}
animation idle @(direction=>l) {
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
}
');
			var loader = new bh.base.ResourceLoader.CachingResourceLoader();
			AnimParser.parseFile(input, "test-input", loader);
		} catch (e:Dynamic) {
			caught = e;
		}
		Assert.notNull(caught, "ambiguous selectors must throw");
		Assert.isTrue(Std.isOfType(caught, bh.base.ParseError),
			'ambiguity error must be a structured ParseError, got: $caught');
	}

	// ===== Comparison/range conditionals require numeric state values =====

	@Test
	public function testComparisonConditionalOnNonNumericStatesIsRejected() {
		// `@(level >= 3)` against `states: level(low, high)` can never match —
		// every declared value parses to NaN. That arm is silently dead today;
		// it must be a parse error.
		var error = parseAnimExpectingError('
sheet: testSheet
states: level(low, high)
animation idle @(level >= 3) {
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
}
animation idle @default {
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
}
');
		Assert.notNull(error, "comparison conditional on a state with only non-numeric declared values must be a parse error — the arm is silently dead today");

		var errorRange = parseAnimExpectingError('
sheet: testSheet
states: level(low, high)
animation idle @(level => 1..5) {
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
}
animation idle @default {
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
}
');
		Assert.notNull(errorRange, "range conditional on a state with only non-numeric declared values must be a parse error — the arm is silently dead today");
	}

	// ===== Long comment runs must lex iteratively =====

	@Test
	public function testManyConsecutiveCommentsParse() {
		// The lexer used to recurse once per comment — a long run of comments in
		// a generated file was a stack-overflow risk. Pin the iterative version.
		var buf = new StringBuf();
		buf.add('sheet: testSheet\n');
		for (i in 0...5000) {
			buf.add('// filler comment $i\n');
			buf.add('/* block $i */\n');
		}
		buf.add('animation idle {
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
}
');
		var result = parseAnimExpectingSuccess(buf.toString());
		Assert.notNull(result, "a file with 10k consecutive comments must lex without recursion issues");
	}

	// ===== Unknown characters must not be silently skipped =====

	@Test
	public function testAnimLexerRejectsUnknownCharacters() {
		// The lexer silently skips characters it does not recognize, so typos
		// like a stray backtick vanish without a diagnostic.
		var error = parseAnimExpectingError('
sheet: testSheet
animation idle {
    fps: 4 `
    loop: yes
    playlist { sheet: "test_idle" }
}
');
		Assert.notNull(error, "an unknown character (backtick) must produce a lexer error, not be silently skipped");
	}

	// ===== flipX / flipY tests (#13) =====

	@Test
	public function testParseFlipXInAnimation() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
animation idle {
    fps: 4
    loop: yes
    flipX: yes
    playlist { sheet: "test_idle" }
}
');
		Assert.notNull(result, "flipX in animation body should parse");
	}

	@Test
	public function testParseFlipYInAnimation() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
animation idle {
    fps: 4
    loop: yes
    flipY: yes
    playlist { sheet: "test_idle" }
}
');
		Assert.notNull(result, "flipY in animation body should parse");
	}

	@Test
	public function testParseFlipXFileLevelDefault() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
flipX: yes
animation idle {
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
}
');
		Assert.notNull(result, "file-level flipX default should parse");
	}

	@Test
	public function testParseFlipYFileLevelDefault() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
flipY: yes
animation idle {
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
}
');
		Assert.notNull(result, "file-level flipY default should parse");
	}

	@Test
	public function testParseFlipXInAnimShorthand() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
anim idle(fps:4, flipX:yes): "test_idle"
');
		Assert.notNull(result, "flipX in anim shorthand should parse");
	}

	@Test
	public function testParseFlipBothInAnimShorthand() {
		var result = parseAnimExpectingSuccess('
sheet: testSheet
anim idle(fps:4, flipX:yes, flipY:no): "test_idle"
');
		Assert.notNull(result, "flipX+flipY in anim shorthand should parse");
	}

	@Test
	public function testParseFlipXDuplicate() {
		var error = parseAnimExpectingError('
sheet: testSheet
animation idle {
    fps: 4
    loop: yes
    flipX: yes
    flipX: no
    playlist { sheet: "test_idle" }
}
');
		Assert.notNull(error, "duplicate flipX should error");
		Assert.stringContains("flipX already set", error);
	}

	@Test
	public function testParseFlipXAfterAnimations() {
		var error = parseAnimExpectingError('
sheet: testSheet
animation idle {
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
}
flipX: yes
');
		Assert.notNull(error, "file-level flipX after animations should error");
		Assert.stringContains("flipX", error);
	}

	static final ANIM_FLIPPED_POINT_EVENT = '
sheet: crew2
allowedExtraPoints: [fire]
center: 32, 48
fps: 4
animation shoot {
    flipX: yes
    playlist {
        event muzzle 10, -8
        sheet: marine_l_idle
    }
    extrapoints {
        fire: 10, -8
    }
}
';

	@Test
	public function testAFlippedAnimationsPointEventIsMirroredAsItsExtraPoint() {
		var loader:bh.base.ResourceLoader = bh.test.TestResourceLoader.createLoader(false);
		var parsed = AnimParser.parseFile(byte.ByteData.ofString(ANIM_FLIPPED_POINT_EVENT), "test-input", loader);
		var sm = parsed.createAnimSM([]);
		var fired:Null<h2d.col.IPoint> = null;
		sm.onAnimationEvent = e -> switch e {
			case PointEvent("muzzle", p): fired = p;
			default:
		};
		sm.play("shoot");
		final fire = sm.getExtraPoint("fire");
		Assert.notNull(fired, "the opening point event fired");
		Assert.notNull(fire);
		if (fired != null && fire != null) {
			Assert.equals(fire.x, fired.x, "flipX mirrors an event's point as it mirrors the extra point written the same");
			Assert.equals(fire.y, fired.y);
		}
	}

	// ===== Reachability: fully-shadowed animations/playlists must be rejected =====
	// The validation pass marks visited animations/extra points but compares
	// `visited == false` on a null-default optional field (`null == false` is false),
	// and never sets `visited` on playlists at all — so a selector that is shadowed
	// by a more specific sibling for every state parses silently.

	@Test
	public function testFullyShadowedAnimationIsRejected() {
		// The multi-value selector scores 1 for both states, the unconditional
		// `idle` scores 0 — it can never be selected.
		var error = parseAnimExpectingError('
sheet: testSheet
states: direction(l, r)
animation idle @(direction=>[l, r]) {
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
}
animation idle {
    fps: 4
    loop: yes
    playlist { sheet: "test_idle2" }
}
');
		Assert.notNull(error, "fully-shadowed animation must be a parse error");
		Assert.stringContains("not reachable", error);
	}

	@Test
	public function testFullyShadowedPlaylistIsRejected() {
		var error = parseAnimExpectingError('
sheet: testSheet
states: direction(l, r)
animation idle {
    fps: 4
    loop: yes
    playlist @(direction=>[l, r]) { sheet: "test_a" }
    playlist { sheet: "test_b" }
}
');
		Assert.notNull(error, "fully-shadowed playlist must be a parse error");
		Assert.stringContains("not reachable", error);
	}

	// ===== An animation defined for only some values of a state =====
	// Packs put enemies on the heroes' sheet with fewer animations. An animation
	// with no arm for a state value is simply absent from that state's machine.

	static final ANIM_MISSING_FOR_ONE_STATE = '
sheet: crew2
states: direction(l, r)
fps: 4
animation idle {
    loop: yes
    playlist @(direction => l) { sheet: "marine_l_idle" }
    playlist @else { sheet: "marine_r_idle" }
}
animation shooting @(direction != r) {
    loop: yes
    playlist { sheet: "marine_l_shooting" }
}
';

	@Test
	public function testAnimationMayBeLeftOutForSomeStates() {
		var error = parseAnimExpectingError(ANIM_MISSING_FOR_ONE_STATE);
		Assert.isNull(error, 'an animation with no arm for a state value must parse, got: $error');
	}

	@Test
	public function testStateWithoutTheAnimationLacksItInItsMachine() {
		var loader:bh.base.ResourceLoader = bh.test.TestResourceLoader.createLoader(false);
		var parsed = AnimParser.parseFile(byte.ByteData.ofString(ANIM_MISSING_FOR_ONE_STATE), "test-input", loader);

		var left = parsed.createAnimSM(["direction" => "l"]);
		Assert.isTrue(left.animationStates.exists("idle"));
		Assert.isTrue(left.animationStates.exists("shooting"), "the covered state has the animation");

		var right = parsed.createAnimSM(["direction" => "r"]);
		Assert.isTrue(right.animationStates.exists("idle"), "the other animations are still there");
		Assert.isFalse(right.animationStates.exists("shooting"), "the uncovered state has no such animation");
		Assert.raises(() -> right.play("shooting"), String);
		right.play("idle");
		Assert.notNull(@:privateAccess right.current);
	}

	// ===== Lexer: unterminated strings must error at the opening quote =====
	// The quoted-string loop falls out at EOF without an error, swallowing the rest
	// of the file into one token; the parser then fails far away (or not at all).

	@Test
	public function testUnterminatedStringIsRejected() {
		var error = parseAnimExpectingError('
sheet: testSheet
states: direction(l)
animation idle {
    fps: 4
    loop: yes
    playlist { sheet: "test_idle }
}
');
		Assert.notNull(error, "unterminated string must be a parse error");
		Assert.stringContains("Unterminated string", error);
	}

	@Test
	public function testNewlineInsideStringKeepsLineNumbersInSync() {
		// An embedded newline inside a quoted string must bump the lexer line
		// counter; the unknown-character error below sits on source line 5.
		var error = parseAnimExpectingError('sheet: testSheet\nstates: direction(l)\nmetadata { note: "two\nline" }\n`\n');
		Assert.notNull(error, "unknown character should produce a parse error");
		Assert.isTrue(error.indexOf("test-input:5:") >= 0,
			'Error must be reported on line 5 (the stray backtick), got: $error');
	}

	// ===== For tools: annotations, lists of words, where each value is written =====

	/** As a tool parses: with where each value is written. **/
	static function loadedOf(animSource:String):LoadedAnimation {
		try {
			final loader = new bh.base.ResourceLoader.CachingResourceLoader();
			return AnimParser.parseFile(byte.ByteData.ofString(animSource), "test-input", loader, true).loaded();
		} catch (e:Dynamic) {
			Assert.fail('Unexpected parse error: $e');
			return null;
		}
	}

	static function annotationNamed(list:Array<AnimAnnotation>, name:String):Null<AnimAnnotation> {
		for (a in list)
			if (a.name == name) return a;
		return null;
	}

	@Test
	public function testAnnotationsBelongToTheAnimationAfterThemOrToTheFile() {
		final loaded = loadedOf('
@pack("Creatures")
sheet: testSheet
@from("WolfIdle.png", grid: 32, rows: direction)
@note
animation idle {
    fps: 4
    loop: yes
    playlist { sheet: "test_idle" }
}
@from(layer: shadow, "ShadowWolf.png", merged, [a, b])
anim walk(fps:4): "test_walk"
@trailing(1.5, #FF0000)
');
		Assert.equals(2, loaded.annotations.length, "@pack before sheet: and @trailing after the last animation are the file's");
		Assert.same(MVString("Creatures"), annotationNamed(loaded.annotations, "pack").args[0]);
		Assert.same([MVFloat(1.5), MVColor(0xFFFF0000)], annotationNamed(loaded.annotations, "trailing").args);

		final idle = loaded.animations[0].annotations;
		Assert.equals(2, idle.length, "@from and @note belong to idle");
		final from = annotationNamed(idle, "from");
		Assert.same([MVString("WolfIdle.png")], from.args);
		Assert.same(MVInt(32), from.named.get("grid"));
		Assert.same(MVString("direction"), from.named.get("rows"), "a bare word is a string");
		Assert.equals(0, annotationNamed(idle, "note").args.length);
		Assert.equals(4, from.line, "an annotation says where it is");

		final walk = loaded.animations[1].annotations;
		Assert.equals(1, walk.length, "an annotation before an anim shorthand belongs to it");
		Assert.same(MVString("shadow"), walk[0].named.get("layer"));
		Assert.same([MVString("ShadowWolf.png"), MVString("merged"), MVList(["a", "b"])], walk[0].args);
	}

	@Test
	public function testBadAnnotationsAreErrors() {
		Assert.stringContains("belong to a condition", parseAnimExpectingError('
sheet: testSheet
@else
animation idle { fps: 4 playlist { sheet: "test_idle" } }
'));
		Assert.stringContains("given twice", parseAnimExpectingError('
sheet: testSheet
@from(grid: 8, grid: 16)
animation idle { fps: 4 playlist { sheet: "test_idle" } }
'));
		Assert.notNull(parseAnimExpectingError('
sheet: testSheet
@from("a.png" "b.png")
animation idle { fps: 4 playlist { sheet: "test_idle" } }
'), "arguments are separated by commas");
		Assert.notNull(parseAnimExpectingError('
sheet: testSheet
@(direction=>l)
animation idle { fps: 4 playlist { sheet: "test_idle" } }
'), "a condition is not an annotation");
	}

	@Test
	public function testMetadataTakesListsOfWords() {
		final parsed = parseAnimExpectingSuccess('
sheet: testSheet
metadata {
    tags: [beast, wolf, "big one", 3]
    kind: "sprite"
    none: []
}
animation idle { fps: 4 loop: yes playlist { sheet: "test_idle" } }
');
		final meta = parsed.metadata;
		Assert.same(["beast", "wolf", "big one", "3"], meta.getListOrException("tags"));
		Assert.same(["sprite"], meta.getListOrDefault("kind", []), "a single string is a list of one");
		Assert.same([], meta.getListOrException("none"));
		Assert.same(["x"], meta.getListOrDefault("missing", ["x"]));
		Assert.equals("beast, wolf, big one, 3", meta.getStringOrDefault("tags", ""));
		Assert.raises(() -> meta.getIntOrException("tags"));
		Assert.raises(() -> meta.getColorOrDefault("tags", 0));
	}

	@Test
	public function testLoadedSaysWhereEachValueIsWritten() {
		final source = '@pack("Creatures")
sheet: testSheet
allowedExtraPoints: [fire]
center: 16, 26
fps: 5
metadata {
    tags: [beast, wolf]
    tags: [pup]
}
@from("WolfIdle.png")
animation idle {
    loop: yes
    playlist {
        sheet: "test_idle" frames: 0..1 offset: 0, -1
        event step 3, 4
        sheet: "test_idle2", duration: 50ms
    }
    extrapoints { fire: 5, -3 }
}
anim walk(fps:4): "test_walk"
';
		final loaded = loadedOf(source);
		function text(path:String):Null<String> {
			for (s in loaded.spans)
				if (s.path == path) return source.substring(s.start, s.end);
			return null;
		}
		Assert.equals("testSheet", text("sheet"));
		Assert.equals("[fire]", text("allowedExtraPoints"));
		Assert.equals("16, 26", text("center"));
		Assert.equals("5", text("fps"));
		Assert.equals("[beast, wolf]", text("metadata.tags#0"));
		Assert.equals("[pup]", text("metadata.tags#1"), "a key written twice: #n counts its entries");
		Assert.isTrue(text("metadata").indexOf("metadata {") == 0);
		Assert.equals('@pack("Creatures")', text("@pack#0"));
		Assert.equals('@from("WolfIdle.png")', text("animations.0.@from#0"));
		Assert.equals("yes", text("animations.0.loop"));
		Assert.equals("idle", text("animations.0.name"));
		Assert.equals('"test_idle"', text("animations.0.playlist#0.0.sheet"));
		Assert.equals('sheet: "test_idle" frames: 0..1 offset: 0, -1', text("animations.0.playlist#0.0"));
		Assert.equals("0..1", text("animations.0.playlist#0.0.frames"));
		Assert.equals("0, -1", text("animations.0.playlist#0.0.offset"));
		Assert.equals("event step 3, 4", text("animations.0.playlist#0.1"));
		Assert.equals("3, 4", text("animations.0.playlist#0.1.at"));
		Assert.equals("50ms", text("animations.0.playlist#0.2.duration"));
		Assert.equals("5, -3", text("animations.0.extrapoints.fire#0"));
		Assert.isTrue(StringTools.startsWith(text("animations.0"), "animation idle {"));
		Assert.isTrue(StringTools.endsWith(text("animations.0"), "}"));
		Assert.equals("walk", text("animations.1.name"));
		Assert.equals("4", text("animations.1.fps"));
		Assert.equals('"test_walk"', text("animations.1.playlist#0.0.sheet"));
		Assert.equals('anim walk(fps:4): "test_walk"', text("animations.1"));

		Assert.equals(5, loaded.defaults.fps);
		Assert.equals("testSheet", loaded.sheet);
		Assert.equals(2, loaded.metadataEntries.get("tags").length);
		final lineOfFps = Lambda.find(loaded.spans, s -> s.path == "fps");
		Assert.equals(5, lineOfFps.line);
		Assert.equals(6, lineOfFps.col);

		// A game's parse keeps none: only a tool that asks for them gets them
		final played = parseAnimExpectingSuccess(source).loaded();
		Assert.equals(0, played.spans.length, "no spans unless asked for");
		Assert.equals(2, played.metadataEntries.get("tags").length, "the rest is there as it is");
		Assert.equals(1, played.annotations.length, "and so are the annotations");
	}

	@Test
	public function testPlaylistLineModifiersInAnyOrderOnce() {
		Assert.notNull(parseAnimExpectingSuccess('
sheet: testSheet
animation idle {
    fps: 4
    playlist {
        sheet: "a" offset: 1, 1 duration: 50ms frames: 0..1
        sheet: "b", frames: 0..0, duration: 20ms, offset: -2, 3
        file: "c.png" offset: 0, 1
        sheet: "d"
    }
}
'));
		Assert.stringContains("offset already set", parseAnimExpectingError('
sheet: testSheet
animation idle { fps: 4 playlist { sheet: "a" offset: 1, 1 offset: 2, 2 } }
'));
		Assert.notNull(parseAnimExpectingError('
sheet: testSheet
animation idle { fps: 4 playlist { file: "c.png" frames: 0..1 } }
'), "a file: line is one frame and takes no frames:");
	}

	@Test
	public function testPlaylistOffsetMovesTheFramesAndMirrorsWithFlip() {
		function firstTile(source:String):h2d.Tile {
			final loader:bh.base.ResourceLoader = bh.test.TestResourceLoader.createLoader(false);
			final parsed = AnimParser.parseFile(byte.ByteData.ofString(source), "test-input", loader);
			final sm = parsed.createAnimSM([]);
			for (state in sm.animationStates.get("idle").states)
				switch state {
					case Frame(f): return f.tile;
					default:
				}
			return null;
		}
		function anim(line:String, flip:String):String
			return 'sheet: crew2\ncenter: 16, 16\nanimation idle { fps: 4 flipX: $flip playlist { $line } }\n';

		final plain = firstTile(anim('sheet: "marine_l_dead"', "no"));
		final nudged = firstTile(anim('sheet: "marine_l_dead" offset: 3, -2', "no"));
		Assert.equals(plain.dx + 3, nudged.dx);
		Assert.equals(plain.dy - 2, nudged.dy);

		final flipped = firstTile(anim('sheet: "marine_l_dead"', "yes"));
		final flippedNudged = firstTile(anim('sheet: "marine_l_dead" offset: 3, -2', "yes"));
		Assert.equals(flipped.dx - 3, flippedNudged.dx, "the nudge is part of the art, so a flip mirrors it");
		Assert.equals(flipped.dy - 2, flippedNudged.dy);

		final again = firstTile(anim('sheet: "marine_l_dead"', "no"));
		Assert.equals(plain.dx, again.dx, "a nudge never moves the atlas's shared tile");
	}

	static function framesOf(source:String, animName:String):Array<bh.stateanim.AnimationFrame> {
		final loader:bh.base.ResourceLoader = bh.test.TestResourceLoader.createLoader(false);
		final sm = AnimParser.parseFile(byte.ByteData.ofString(source), "test-input", loader).createAnimSM([]);
		final frames:Array<bh.stateanim.AnimationFrame> = [];
		for (state in sm.animationStates.get(animName).states)
			switch state {
				case Frame(f): frames.push(f);
				default:
			}
		return frames;
	}

	@Test
	public function testTrimmedFramesKeepTheirPlaceWithoutACenter() {
		// Arrow_dir0 is trimmed (45x22 of 128x128, offset 20, 53): without center: its frames sit as
		// with a center of 0, 0, not at the trimmed rectangle's corner
		final none = framesOf('sheet: crew2\nanimation a { fps: 4 playlist { sheet: "Arrow_dir0" } }\n', "a");
		final zero = framesOf('sheet: crew2\ncenter: 0, 0\nanimation a { fps: 4 playlist { sheet: "Arrow_dir0" } }\n', "a");
		Assert.isTrue(zero[0].tile.dx != 0, "precondition: the trim moves the frame");
		for (i in 0...zero.length) {
			Assert.equals(zero[i].tile.dx, none[i].tile.dx, 'frame $i: its trim applied with no center');
			Assert.equals(zero[i].tile.dy, none[i].tile.dy);
		}
	}

	@Test
	public function testAConstructsCenterIsTheUntrimmedFramesMiddle() {
		final built = bh.test.BuilderTestBase.buildFromSource('
			#t programmable() {
				#a stateAnim construct("s", externallyDriven, "s" => sheet "crew2", Arrow_dir0, 10, center): 0, 0
			}
		', "t");
		final sm:bh.stateanim.AnimationSM = cast built.getNamedDrawn("a");
		final expected = framesOf('sheet: crew2\ncenter: 64, 64\nanimation a { fps: 4 playlist { sheet: "Arrow_dir0" } }\n', "a");
		var i = 0;
		for (state in sm.animationStates.get("s").states)
			switch state {
				case Frame(f):
					Assert.equals(expected[i].tile.dx, f.tile.dx, 'frame $i: centred on the 128x128 frame, not on its trimmed rectangle');
					Assert.equals(expected[i].tile.dy, f.tile.dy);
					i++;
				default:
			}
		Assert.isTrue(i > 0);
	}

	@Test
	public function testLayersFlipAboutOneAxis() {
		// The body is a 64x64 marine, the glow a 128x128 arrow: flipped, both mirror about the
		// timeline's footprint, so flipped dx + width + unflipped dx is the same for both
		function layered(flip:String):bh.stateanim.AnimationSM {
			final loader:bh.base.ResourceLoader = bh.test.TestResourceLoader.createLoader(false);
			final source = 'sheet: crew2\nlayers: body, glow\ncenter: 32, 48\nfps: 4\n'
				+ 'animation walk { flipX: $flip\n layer body { sheet: "marine_l_idle" }\n layer glow { sheet: "Arrow_dir0" frames: 0..3 }\n}\n';
			return AnimParser.parseFile(byte.ByteData.ofString(source), "test-input", loader).createAnimSM([]);
		}
		final plain = layered("no").animationStates.get("walk");
		final flipped = layered("yes").animationStates.get("walk");
		function firstFrame(states:Array<AnimationFrameState>):bh.stateanim.AnimationFrame {
			for (s in states)
				switch s {
					case Frame(f): return f;
					default:
				}
			return null;
		}
		final body = firstFrame(plain.states), bodyFlipped = firstFrame(flipped.states);
		final glow = plain.layers.frames[1][0], glowFlipped = flipped.layers.frames[1][0];
		final bodyAxis = bodyFlipped.tile.dx + bodyFlipped.tile.width + body.tile.dx;
		final glowAxis = glowFlipped.tile.dx + glowFlipped.tile.width + glow.tile.dx;
		Assert.floatEquals(bodyAxis, glowAxis, "the glow mirrors about the body's axis, not about its own frame");
	}

	@Test
	public function testAnAnimationsOwnCenterIsWhereItsFramesAreDrawnAbout() {
		// hx-multianim request 43: an animation's `center:` in place of the file's, its frames, extra
		// points and flip about it; the other animation keeps the file's
		final source = 'sheet: crew2\ncenter: 32, 48\nallowedExtraPoints: [tip]\nfps: 4\n'
			+ 'animation a { playlist { sheet: "Arrow_dir0" } extrapoints { tip: 10, 2 } }\n'
			+ 'animation b { center: 0, 12  flipX: no playlist { sheet: "Arrow_dir0" } extrapoints { tip: 10, 2 } }\n'
			+ 'animation c { flipX: yes center: 0, 12 playlist { sheet: "Arrow_dir0" } extrapoints { tip: 10, 2 } }\n';
		final fileCenter = framesOf('sheet: crew2\ncenter: 32, 48\nanimation x { fps: 4 playlist { sheet: "Arrow_dir0" } }\n', "x");
		final ownCenter = framesOf('sheet: crew2\ncenter: 0, 12\nanimation x { fps: 4 playlist { sheet: "Arrow_dir0" } }\n', "x");
		final ownCenterFlipped = framesOf('sheet: crew2\ncenter: 0, 12\nanimation x { fps: 4 flipX: yes playlist { sheet: "Arrow_dir0" } }\n', "x");
		final a = framesOf(source, "a"), b = framesOf(source, "b"), c = framesOf(source, "c");
		Assert.isTrue(a.length > 0 && a.length == b.length && b.length == c.length);
		Assert.isTrue(fileCenter[0].tile.dx != ownCenter[0].tile.dx, "precondition: the two centers draw the frame apart");
		for (i in 0...a.length) {
			Assert.equals(fileCenter[i].tile.dx, a[i].tile.dx, 'a, frame $i: about the file\'s center');
			Assert.equals(fileCenter[i].tile.dy, a[i].tile.dy);
			Assert.equals(ownCenter[i].tile.dx, b[i].tile.dx, 'b, frame $i: about its own center');
			Assert.equals(ownCenter[i].tile.dy, b[i].tile.dy);
			Assert.equals(ownCenterFlipped[i].tile.dx, c[i].tile.dx, 'c, frame $i: flipped about its own center');
			Assert.equals(ownCenterFlipped[i].tile.dy, c[i].tile.dy);
		}

		final loader:bh.base.ResourceLoader = bh.test.TestResourceLoader.createLoader(false);
		final parsed = AnimParser.parseFile(byte.ByteData.ofString(source), "test-input", loader, true);
		final sm = parsed.createAnimSM([]);
		// A 128x128 frame flipped about x = 0: the point 10 mirrors to 128 - 0 - 10
		Assert.equals(10, sm.animationStates.get("b").extraPoints.get("tip").x);
		Assert.equals(118, sm.animationStates.get("c").extraPoints.get("tip").x, "the extra point mirrors about the animation's center");
		final loaded = parsed.loaded();
		Assert.isNull(loaded.animations[0].center);
		Assert.equals(0, loaded.animations[1].center.x);
		Assert.equals(12, loaded.animations[1].center.y);
		Assert.isTrue(Lambda.exists(loaded.spans, s -> s.path == "animations.1.center"), "the animation's center has its span");

		Assert.raises(() -> AnimParser.parseFile(byte.ByteData.ofString('sheet: crew2\nanimation a { fps: 4 center: 1, 1 center: 2, 2 playlist { sheet: "Arrow_dir0" } }\n'),
			"test-input", loader), null, "center twice in an animation is an error");
	}

	@Test
	public function testAnAnimFilesStatesKeepTheirOrder() {
		final loader:bh.base.ResourceLoader = bh.test.TestResourceLoader.createLoader(false);
		final parsed = AnimParser.parseFile(byte.ByteData.ofString('sheet: crew2\nstates: weapon(gun, sword), facing(l, r), mood(calm, angry)\n'
			+ 'animation idle { fps: 4 playlist { sheet: "marine_$${facing}_idle" } }\n'), "test-input", loader);
		final loaded:Dynamic = parsed.loaded();
		Assert.same(["weapon", "facing", "mood"], loaded.stateOrder, "the states in the order written");
	}

	@Test
	public function testTheScreenManagersLoaderReadsAnAnimFromTheResources() {
		// marine.anim is a resource (test/res), not a file in the working directory: read as a .manim is
		final loader = @:privateAccess bh.ui.screens.ScreenManager.createLoader();
		final parsed = try loader.loadAnimParser("marine.anim") catch (e:Dynamic) {
			Assert.fail('the .anim was not read from the resources: $e');
			return;
		}
		Assert.notNull(parsed.createAnimSM(["direction" => "l"]));
	}

	// ===== a selector's cache entry =====

	/** An .anim with one state of `count` values (a0, a1, …) and, with `other`, a second one; the
	 *  values in `special` have a playlist of their own that fires `special`. */
	static function variantsAnim(count:Int, special:Array<Int>, other:Bool = false):String {
		var source = "sheet: mock\nstates: variant(" + [for (i in 0...count) "a" + i].join(", ") + ")" + (other ? ", other(x, y)" : "") + "\n";
		source += "animation test {\n\tfps: 10\n";
		for (i in special)
			source += "\tplaylist @(variant=>a" + i + ") {\n\t\tevent special 1,2\n\t\tfile: \"z.png\"\n\t}\n";
		source += "\tplaylist @default { file: \"a.png\" }\n}\n";
		return source;
	}

	static function variantsParser(source:String):AnimParserResult {
		final loader = new bh.base.ResourceLoader.CachingResourceLoader();
		loader.loadTileImpl = _ -> h2d.Tile.fromColor(0xFFFFFF, 10, 10);
		return AnimParser.parseFile(byte.ByteData.ofString(source), "test-input", loader);
	}

	static function firesSpecial(sm:bh.stateanim.AnimationSM):Bool {
		var fired = false;
		sm.onAnimationEvent = e -> switch e {
			case PointEvent("special", _): fired = true;
			default:
		};
		sm.play("test");
		return fired;
	}

	@Test
	public function testAStatesValuePast255IsItsOwnMachineWhateverWasLoadedBefore() {
		final source = variantsAnim(257, [256]);
		Assert.isTrue(firesSpecial(variantsParser(source).createAnimSM(["variant" => "a256"])), "sanity: a256 alone has its own playlist");

		final parsed = variantsParser(source);
		Assert.isFalse(firesSpecial(parsed.createAnimSM(["variant" => "a0"])), "sanity: a0 plays the default");
		Assert.isTrue(firesSpecial(parsed.createAnimSM(["variant" => "a256"])), "a256 after a0 plays its own playlist, not a0's");

		final reversed = variantsParser(source);
		Assert.isTrue(firesSpecial(reversed.createAnimSM(["variant" => "a256"])));
		Assert.isFalse(firesSpecial(reversed.createAnimSM(["variant" => "a0"])), "a0 after a256 plays the default, not a256's");

		final edge = variantsParser(variantsAnim(257, [255]));
		Assert.isTrue(firesSpecial(edge.createAnimSM(["variant" => "a255"])));
		Assert.isFalse(firesSpecial(edge.createAnimSM(["variant" => "a254"])));
		Assert.isFalse(firesSpecial(edge.createAnimSM(["variant" => "a256"])));
	}

	@Test
	public function testASelectorThatIsNotTheFilesIsRefusedWhateverWasLoadedBefore() {
		// a value the state has not, and a state left out, are errors when another machine's
		// animations are cached too: neither is given those of the selector it happens to look like
		final parsed = variantsParser(variantsAnim(257, [255], true));
		Assert.isTrue(firesSpecial(parsed.createAnimSM(["variant" => "a255", "other" => "x"])), "sanity");
		var unknown:Null<String> = null;
		try parsed.createAnimSM(["variant" => "nothing", "other" => "x"]) catch (e:Dynamic) unknown = Std.string(e);
		Assert.notNull(unknown, "a value the state does not have is refused");
		var missing:Null<String> = null;
		try parsed.createAnimSM(["other" => "x"]) catch (e:Dynamic) missing = Std.string(e);
		Assert.notNull(missing, "a selector with a state left out is refused");
	}

	// ===== more states than can be gone through =====

	static function flagsAnim(count:Int, body:String):String {
		return "sheet: mock\nstates: " + [for (i in 0...count) "flag" + i + "(on, off)"].join(", ") + "\n" + body;
	}

	@Test
	public function testStatesNoConditionNamesAreNotGoneThroughToCheckTheFile() {
		// 32 states of two values are 2^32 combinations, which is 0 in 32 bits: the one animation,
		// which every one of them reaches, was reported as reached by none
		final error = parseAnimExpectingError(flagsAnim(32, "animation test {\n\tfps: 10\n\tplaylist { file: \"a.png\" }\n}\n"));
		Assert.isNull(error, "a file whose states no condition names is checked without going through them: " + error);
		// conditions on two of the states: checked as before, the other thirty left alone
		final ambiguous = parseAnimExpectingError(flagsAnim(32, "animation test {\n\tfps: 10\n"
			+ "\tplaylist @(flag0=>on) { file: \"a.png\" }\n\tplaylist @(flag1=>on) { file: \"b.png\" }\n\tplaylist @default { file: \"c.png\" }\n}\n"));
		Assert.notNull(ambiguous, "two playlists that both match flag0 on, flag1 on");
		Assert.stringContains("ambiguous", ambiguous);
		final unreachable = parseAnimExpectingError(flagsAnim(32, "animation test {\n\tfps: 10\n"
			+ "\tplaylist @(flag0=>on) { file: \"a.png\" }\n\tplaylist @(flag0=>off) { file: \"b.png\" }\n\tplaylist @default { file: \"c.png\" }\n}\n"));
		Assert.notNull(unreachable, "a playlist no states reach is still found");
		Assert.stringContains("not reachable", unreachable);
	}

	@Test
	public function testTooManyCombinationsOfConditionedStatesIsSaidSo() {
		// every one of the 32 states is in a condition: too many to check, and the error says that,
		// not that the animation cannot be reached
		var body = "animation test {\n\tfps: 10\n";
		for (i in 0...32)
			body += "\tplaylist @(flag" + i + "=>on" + [for (j in 0...i) ", flag" + j + "=>off"].join("") + ") { file: \"a.png\" }\n";
		body += "\tplaylist @default { file: \"c.png\" }\n}\n";
		final error = parseAnimExpectingError(flagsAnim(32, body));
		Assert.notNull(error);
		Assert.isTrue(error.indexOf("not reachable") < 0, "not a wrong report of what is reached: " + error);
		Assert.stringContains("combinations", error);
	}
}
