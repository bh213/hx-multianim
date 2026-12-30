package bh.test.ext;

import bh.multianim.ExtCatalog;

/**
	The test integration point `stub`, described with no Heaps: `--macro bh.test.ext.StubInfo.describe()` in
	test-common.hxml describes it at compile time (so the macro checks its arguments and codegen knows its inputs),
	`StubPoint.install()` registers it at run time.
**/
class StubInfo {
	public static final INFO:ExtPointInfo = {
		name: "stub",
		says: "A test point: a box whose animations, skins and slots are named, with a hand that moves with the animation",
		library: "hx-multianim-stub",
		install: "bh.test.ext.StubPoint.install()",
		handle: "bh.test.ext.StubPoint.StubElement",
		files: [{input: "file", kind: "stub", extensions: ["stub"]}],
		inputs: [
			{name: "file", type: CFString, label: "File"},
			{name: "animation", type: CFString, defaultValue: "idle", namesOf: "animationNames", label: "Animation"},
			{name: "speed", type: CFFloat, defaultValue: 1.0, min: 0, max: 4, step: 0.1, label: "Speed"},
			{name: "loop", type: CFBool, defaultValue: true, label: "Loop"},
			{name: "skins", type: CFList, namesOf: "skinNames", label: "Skins"},
			{name: "mode", type: CFWord, defaultValue: "calm", choices: ["calm", "angry"], label: "Mode"},
			{name: "count", type: CFInt, defaultValue: 1, label: "Count"},
			{name: "color", type: CFColor, defaultValue: 0xFFFFFFFF, label: "Colour"},
			{name: "attachments", type: CFMap, namesOf: "slotNames", label: "Attachments"},
		],
		outputs: [
			{name: "animationNames", type: OutNames, settled: true, says: "The animations"},
			{name: "skinNames", type: OutNames, settled: true, says: "The skins"},
			{name: "slotNames", type: OutNames, settled: true, says: "The slots"},
			{name: "duration", type: OutFloat, settled: true, says: "The animation's length, in seconds at its speed"},
			{name: "size", type: OutSize, settled: true, says: "The box"},
			{name: "time", type: OutFloat, settled: false, says: "Seconds played"},
			{name: "tip", type: OutPoint, settled: false, says: "A point that moves as it plays (the element answers it)"},
		],
		events: [{name: "hit", says: "Halfway through attack"}],
		licence: {name: "MIT", url: "https://opensource.org/license/mit", personNeedsOne: false},
	};

	public static function describe():Void {
		ExtCatalog.describe(INFO);
	}
}
