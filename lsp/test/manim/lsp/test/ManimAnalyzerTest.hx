package manim.lsp.test;

import manim.lsp.ManimAnalyzer;
import manim.lsp.LspTypes;
import bh.multianim.MultiAnimParser;

class ManimAnalyzerTest {
	public static function run():Void {
		LspTestRunner.suite("ManimAnalyzer");

		testValidFileNoDiagnostics();
		testInvalidFileDiagnostics();
		testSymbols();
		testProgrammable3D();
		testMotion3D();
		testCompletions();
		testReferenceCompletionLabels();
		testPathCompletionsSuggestOnlyParserKeywords();
		testHover();
		testStateAnimArguments();
		testDefinition();
		testDataEnumSymbols();
		testIntegerLiteralsAreThirtyTwoBits();
		testExportAndDocComments();
		testExportKeywordCompletionAndHover();
		testDocCommentHover();
		testSoundDocHover();
		testTilesetTransitionIgnore();
		testElementPropertyCompletionsIncludeSmooth();
	}

	/** A tileset's `transition a, b { autotile: … ignore: … }`: completed, hovered, and its errors said at the name ignored. */
	static function testTilesetTransitionIgnore():Void {
		final head = "version: 1.0\n#c autotile { format: blob47 tileSize: 8 demo: #E0C878, #00000000 }\n#t tileset {\n\ttileSize: 8\n\tatlas: \"fp\"\n\tterrain land { cells: \"grass\" }\n\tterrain sea { autotile: c }\n\tterrain shallows { autotile: c }\n\ttransition land, shallows {\n\t\t";
		final lines = head.split("\n");
		final items = ManimAnalyzer.getCompletions(head, lines.length - 1, lines[lines.length - 1].length);
		final labels = [for (item in items) item.label];
		LspTestRunner.assert(labels.contains("ignore") && labels.contains("autotile"), 'A tileset transition completes autotile and ignore (got ' + labels.join(", ") + ')');
		LspTestRunner.assert(!labels.contains("crossfade"), "and not a programmable transition's animations");
		final text = head + "autotile: c\n\t\tignore: sea\n\t}\n}\n";
		final ignoreLine = text.split("\n")[10];
		final hover = hoverText(text, 10, ignoreLine.indexOf("ignore") + 2);
		LspTestRunner.assert(hover != null && hover.indexOf("count as `b`") >= 0, 'Hover on ignore explains it (got $hover)');
		LspTestRunner.assertEqual(ManimAnalyzer.getDiagnostics(text, "t.manim").length, 0, "ignore: sea is a terrain below shallows: no diagnostics");
		final wrong = ManimAnalyzer.getDiagnostics(StringTools.replace(text, "ignore: sea", "ignore: lava"), "t.manim");
		LspTestRunner.assert(wrong.length > 0 && wrong[0].message.indexOf("tileset has no terrain lava") >= 0 && wrong[0].range.start.line == 10,
			'An ignored terrain the tileset has not is an error on its line (got ' + (wrong.length > 0 ? wrong[0].message + " at " + wrong[0].range.start.line : "none") + ')');
	}

	/** The parser on JS (the LSP, a browser build) reads integers as HashLink does. */
	static function testIntegerLiteralsAreThirtyTwoBits():Void {
		final result = bh.multianim.MacroManimParser.parseFile("version: 1.0\n#p programmable(c:color=0xFFFF0000) {\n\tbitmap(generated(color(1, 1, $c))): 0, 0\n}", "ints.manim", null);
		final colour:Null<Int> = switch result.nodes.get("p").type {
			case PROGRAMMABLE(_, defs, _): switch defs.get("c").defaultValue {
					case Value(v): v;
					default: null;
				}
			default: null;
		};
		LspTestRunner.assertEqual(colour, -65536, "0xFFFF0000 is opaque red, the same Int on JS as on HashLink");
		final diags = ManimAnalyzer.getDiagnostics("version: 1.0\n#p programmable(n:int=99999999999) {\n\tbitmap(generated(color(1, 1, #ffffff))): 0, 0\n}", "big.manim");
		LspTestRunner.assertGreater(diags.length, 0, "an integer past 32 bits is an error, not another number per target");
		// A hex number given to a float is its number on JS too (parseFloat reads "0x10" as 0 there)
		final floats = bh.multianim.MacroManimParser.parseFile("version: 1.0\n#p programmable(f:float=0x10) {\n\tbitmap(generated(color(1, 1, #ffffff))): 0, 0\n}", "floats.manim", null);
		final f:Null<Float> = switch floats.nodes.get("p").type {
			case PROGRAMMABLE(_, defs, _): switch defs.get("f").defaultValue {
					case ValueF(v): v;
					default: null;
				}
			default: null;
		};
		LspTestRunner.assertEqual(f, 16.0, "f:float=0x10 is 16 on JS as on HashLink");
	}

	static final DOCUMENTED = "version: 1.0\n"
		+ "/// A knight that walks and stands.\n"
		+ "#knight export programmable(\n"
		+ "\t/// What the knight is doing\n"
		+ "\tstate:[idle, /// stands still\n"
		+ "\t\twalk] = idle,\n"
		+ "\thp:uint = 3 /// hit points\n"
		+ ") {\n"
		+ "\t@(state=>walk) bitmap(generated(color($hp, 10, #FF0000))): 0, 0\n"
		+ "}\n"
		+ "#helper programmable(hp:uint = 1 /// the helper's own hp\n"
		+ ") {\n"
		+ "\tbitmap(generated(color($hp, 2, #FFFFFF))): 0, 0\n"
		+ "}\n"
		+ "#plain programmable(hp:uint = 1) {\n"
		+ "\tbitmap(generated(color($hp, 2, #FFFFFF))): 0, 0\n"
		+ "}\n";

	static function hoverText(text:String, line:Int, character:Int):Null<String> {
		final hover = ManimAnalyzer.getHover(text, "test.manim", line, character);
		return hover == null ? null : hover.contents.value;
	}

	static function testExportAndDocComments():Void {
		final diags = ManimAnalyzer.getDiagnostics(DOCUMENTED, "test.manim");
		LspTestRunner.assertEqual(diags.length, 0, "A file with export and /// docs produces no diagnostics");

		var knightDetail:Null<String> = null;
		var helperDetail:Null<String> = null;
		for (s in ManimAnalyzer.getSymbols(DOCUMENTED, "test.manim")) {
			if (s.name == "knight") knightDetail = s.detail;
			if (s.name == "helper") helperDetail = s.detail;
		}
		LspTestRunner.assert(knightDetail != null && StringTools.startsWith(knightDetail, "export"), 'An exported block says so in the outline (got $knightDetail)');
		LspTestRunner.assert(helperDetail == null || !StringTools.startsWith(helperDetail, "export"), "A block not exported does not");

		final misplaced = ManimAnalyzer.getDiagnostics("version: 1.0\n#a programmable() {\n\t#b export bitmap(generated(color(2, 2, #FF0000))): 0, 0\n}", "test.manim");
		LspTestRunner.assertGreater(misplaced.length, 0, "export on an element inside a block is an error");
	}

	static function testExportKeywordCompletionAndHover():Void {
		var hasExport = false;
		for (item in ManimAnalyzer.getCompletions("version: 1.0\n", 1, 0))
			if (item.label == "export") hasExport = true;
		LspTestRunner.assert(hasExport, "Top-level completions include 'export'");

		// line 2 is "#knight export programmable(": "export" at characters 8..13
		final hover = hoverText(DOCUMENTED, 2, 10);
		LspTestRunner.assert(hover != null && hover.indexOf("Marks a root block as exported") >= 0, 'Hover on export explains it (got $hover)');
	}

	static function testDocCommentHover():Void {
		final lines = DOCUMENTED.split("\n");
		final block = hoverText(DOCUMENTED, 2, 3); // on "#knight"
		LspTestRunner.assert(block != null && block.indexOf("A knight that walks and stands.") >= 0, 'Hover on a block shows its /// doc (got $block)');
		LspTestRunner.assert(block != null && block.indexOf("exported") >= 0, "and that it is exported");
		LspTestRunner.assert(block != null && block.indexOf("hit points") >= 0, "and its parameters' docs");

		final bodyLine = 8; // "\t@(state=>walk) bitmap(generated(color($hp, ..."
		final hpRef = hoverText(DOCUMENTED, bodyLine, lines[bodyLine].indexOf("$hp") + 2);
		LspTestRunner.assert(hpRef != null && hpRef.indexOf("hit points") >= 0, 'Hover on $$hp shows the parameter\'s doc (got $hpRef)');

		final hpDecl = hoverText(DOCUMENTED, 6, 2); // "\thp:uint = 3 /// hit points"
		LspTestRunner.assert(hpDecl != null && hpDecl.indexOf("hit points") >= 0, 'Hover on a parameter where it is declared shows its doc (got $hpDecl)');

		final stateDecl = hoverText(DOCUMENTED, 4, 3); // "\tstate:[idle, /// stands still"
		LspTestRunner.assert(stateDecl != null && stateDecl.indexOf("What the knight is doing") >= 0, 'Hover on an enum parameter shows its doc (got $stateDecl)');
		LspTestRunner.assert(stateDecl != null && stateDecl.indexOf("stands still") >= 0, "and its choices' docs");

		final idle = hoverText(DOCUMENTED, 4, lines[4].indexOf("idle") + 1);
		LspTestRunner.assert(idle != null && idle.indexOf("stands still") >= 0, 'Hover on a choice shows its doc (got $idle)');

		final helperLine = 12; // "\tbitmap(generated(color($hp, 2, ..." in #helper
		final helperHp = hoverText(DOCUMENTED, helperLine, lines[helperLine].indexOf("$hp") + 2);
		LspTestRunner.assert(helperHp != null && helperHp.indexOf("the helper's own hp") >= 0 && helperHp.indexOf("hit points") < 0,
			'Hover on $$hp in another block shows that block\'s parameter (got $helperHp)');

		final plainLine = 15; // "\tbitmap(generated(color($hp, 2, ..." in #plain, no docs
		final plainHp = hoverText(DOCUMENTED, plainLine, lines[plainLine].indexOf("$hp") + 2);
		LspTestRunner.assert(plainHp != null && plainHp.indexOf("**Parameter**") >= 0, 'A parameter without a doc keeps the plain hover (got $plainHp)');
	}

	static function testSoundDocHover():Void {
		final text = "version: 1.0\n#fx sounds {\n\t/// a sword hitting armour\n\thit { file: \"hit.wav\" }\n}\n#tunes music {\n\t/// the title theme\n\ttrack title { file: \"title.mp3\" }\n}\n";
		final hit = hoverText(text, 3, 2); // "\thit { …"
		LspTestRunner.assert(hit != null && hit.indexOf("a sword hitting armour") >= 0 && hit.indexOf("sound of") >= 0, 'Hover on a sound shows its /// doc (got $hit)');
		final title = hoverText(text, 7, 9); // "\ttrack title { …"
		LspTestRunner.assert(title != null && title.indexOf("the title theme") >= 0 && title.indexOf("track of") >= 0, 'Hover on a track shows its /// doc (got $title)');
	}

	static function testValidFileNoDiagnostics():Void {
		final text = "version: 1.0\n#test programmable(status:[normal,hover]=normal) {\n\tbitmap(generated(color(10, 10, #FF0000))): 0, 0\n}";
		final diags = ManimAnalyzer.getDiagnostics(text, "test.manim");
		LspTestRunner.assertEqual(diags.length, 0, "Valid .manim produces no diagnostics");
	}

	static function testInvalidFileDiagnostics():Void {
		final text = "version: 1.0\n#test programmable() {\n\tunknownElement(\n}";
		final diags = ManimAnalyzer.getDiagnostics(text, "test.manim");
		LspTestRunner.assertGreater(diags.length, 0, "Invalid .manim produces diagnostics");
		LspTestRunner.assertEqual(diags[0].severity, DiagnosticSeverity.Error, "Diagnostic is error severity");
	}

	static function testMotion3D():Void {
		final text = "version: 1.0\npaths {\n\tround path { arc(30, 360) }\n\tlob path { bezier(60, 0, z: 0, 30, 0, z: 40) }\n\tramp path { lineTo(30, 0, z: 4)  forward(10, z: -4)  moveAbs(0, 0, z: 2)  spiral(4, 8, 180, z: 3)  wave(2, 8, 2, z: 1) }\n}\n#walk animatedPath {\n\tpath: round\n\ttype: time\n\tduration: 6.0\n\tloop: true\n}\n#fx sounds {\n\tstep { file: \"sound/step.wav\" }\n}\n#guard programmable3d() {\n\tmodel: box(1, 1, 2)\n\tsounds(fullWithin: 2, silentPast: 40) { step: \"fx.step\" }\n}\n#sweep camera() {\n\trig: fixed, position: 0, -8, 4, along: walk, pathScale: 0.1\n}\n#tour camera() {\n\trig: eye, height: 1.6, along: walk, pathScale: 0.1, face: yes\n}\n#yard scene(way:[walk, other]=walk) {\n\tcamera: sweep\n\tone: guard(): 0, 0, 0, turn: 90, along: walk, pathScale: 0.1, face: yes\n\ttwo: sphere(0.3): 0, 0, 0, along: $way, face: climb, color: #FFD060\n}";
		final diags = ManimAnalyzer.getDiagnostics(text, "test.manim");
		LspTestRunner.assertEqual(diags.length, 0, "Paths with heights, things and cameras along a path and placed sounds produce no diagnostics" + (diags.length > 0 ? ": " + diags[0].message : ""));
		final noAlong = ManimAnalyzer.getDiagnostics("version: 1.0\n#a scene() {\n\tsphere(1): 0, 0, 0, pathScale: 2\n}", "test.manim");
		LspTestRunner.assert(noAlong.length > 0 && noAlong[0].message.indexOf("go with along") >= 0, "pathScale without along is an error that says so");
		final badFace = ManimAnalyzer.getDiagnostics("version: 1.0\n#a scene() {\n\tsphere(1): 0, 0, 0, along: walk, face: sideways\n}", "test.manim");
		LspTestRunner.assertGreater(badFace.length, 0, "face takes yes, no or climb");
		final badHeight = ManimAnalyzer.getDiagnostics("version: 1.0\npaths {\n\ta path { lineTo(1, 2, y: 3) }\n}", "test.manim");
		LspTestRunner.assertGreater(badHeight.length, 0, "a path's height is written z:");
		final badSounds = ManimAnalyzer.getDiagnostics("version: 1.0\n#g programmable3d() {\n\tmodel: box(1, 1, 1)\n\tsounds(fullWithin: 5, silentPast: 2) { step: \"fx.step\" }\n}", "test.manim");
		LspTestRunner.assert(badSounds.length > 0 && badSounds[0].message.indexOf("silentPast is farther") >= 0, "sounds heard from a place: silentPast is past fullWithin");
		final inPath = "version: 1.0\npaths {\n\ta path {\n\t\t\n\t}\n}";
		var line:Null<String> = null;
		for (item in ManimAnalyzer.getCompletions(inPath, 3, 2))
			if (item.label == "lineTo") line = item.detail;
		LspTestRunner.assert(line != null && line.indexOf("z:") >= 0, 'A path command\'s completion says how a height is written (got $line)');
	}

	static function testProgrammable3D():Void {
		final text = "version: 1.0\n#knight programmable3d(anim:[idle, walk]=idle, team:color=#C03030) {\n\tmodel: \"chars/knight.hmd\"\n\tanimation walk: \"Walking_A\", loop: yes { event step: 0.1, 0.6 }\n\tplay: $anim, blend: 0.15\n\t@(anim => walk) part \"1H_Sword\"\n\tpoint hand: joint(\"handslot.r\")\n\tshader tint(color: $team)\n}\n#plate programmable() {\n\tbitmap(generated(color(4, 4, #FF0000))): 0, 0\n}";
		LspTestRunner.assertEqual(ManimAnalyzer.getDiagnostics(text, "test.manim").length, 0, "A programmable3d beside a programmable produces no diagnostics");
		var detail:Null<String> = null;
		for (s in ManimAnalyzer.getSymbols(text, "test.manim"))
			if (s.name == "knight" && s.kind == SymbolKind.Class) detail = s.detail;
		LspTestRunner.assertEqual(detail, "programmable3d(anim:[idle,walk], team:color)", "Symbol: a programmable3d with its parameters in the order written");
		final bad = ManimAnalyzer.getDiagnostics("version: 1.0\n#k programmable3d() {\n\tscale: 2\n}", "test.manim");
		LspTestRunner.assertGreater(bad.length, 0, "A programmable3d without its model is an error");
		final attached = "version: 1.0\n#gem programmable3d(glow:color=#FFFFFF) {\n\tmodel: \"gem.hmd\"\n}\n#k programmable3d(held:bool=false, team:color=#C03030) {\n\tmodel: \"k.hmd\"\n\tpoint hand: joint(\"hand\"), 0, 0, 0.5, rotate: 90, 0, 0\n\t@(held => true) attach hand: model(\"axe.hmd\"), scale: 2\n\tattach hand: gem(glow => $team)\n}";
		LspTestRunner.assertEqual(ManimAnalyzer.getDiagnostics(attached, "test.manim").length, 0, "attach lines on a declared point produce no diagnostics");
		final noPoint = ManimAnalyzer.getDiagnostics("version: 1.0\n#k programmable3d() {\n\tmodel: \"k.hmd\"\n\tattach hand: model(\"axe.hmd\")\n}", "test.manim");
		LspTestRunner.assertGreater(noPoint.length, 0, "attach to a point the block does not declare is an error");
		final taking = "version: 1.0\n#k programmable3d(status:[normal, hover]=normal) {\n\tmodel: \"k.hmd\"\n\tpoint head: 0, 0, 1.8\n\tinteractive(mesh, \"k\", autoStatus => \"status\")\n\tinteractive(bounds, \"box\")\n\t@(status => hover) interactive(sphere(0.4), \"head\", debug): head\n\tinteractive(box(1, 1, 2), \"far\"): 0, 0, 1\n}";
		LspTestRunner.assertEqual(ManimAnalyzer.getDiagnostics(taking, "test.manim").length, 0, "interactive lines of a programmable3d produce no diagnostics");
		final noShape = ManimAnalyzer.getDiagnostics("version: 1.0\n#k programmable3d() {\n\tmodel: \"k.hmd\"\n\tinteractive(cone(1), \"k\")\n}", "test.manim");
		LspTestRunner.assertGreater(noShape.length, 0, "an interactive with a shape that is not bounds, box or sphere is an error");
		final scene = "version: 1.0\n#sky look(time:[day, night]=day) {\n\tsun: direction(-0.6, -0.3, -0.8), color: #FFF4E0\n\tshadows: 2048\n\tambient: #8C96A8\n\tbackground: #9FC4E0\n\t@(time => night) fog: #101828, from: 8, to: 30\n}\n#shot camera(view:[wide, close]=wide) {\n\trig: orbit, target: 0, 0, 1, distance: 9, tilt: 14, turn: 205, fov: 40\n\t@(view => close) distance: 4\n}\n#bar programmable(value:0..100=100) {\n\tbitmap(generated(color(40, 3, #40D060))): 0, 0\n}\n#sparks particles3d {\n\tcount: 30\n\temit: cone(40)\n\tdirection: 0, 0, 1\n\tgravity: 0, 0, -9\n\tcolorStops: 0.0 #FFFFFF, 1.0 #FF5020\n}\n#crate programmable3d(tone:color=#A87840, hp:0..100=100, hit:bool=false) {\n\tmodel: box(1, 1, 1), color: $tone\n\tpoint top: 0, 0, 0.6\n\tpoint side: 0.6, 0, 0\n\tmaterial: alpha: 0.8, unlit: yes\n\tshader outline(color: $tone, size: 0.03)\n\tpin top: bar(value => $hp), offset: 0, -4, fullSizeAt: 9\n\t@(hit => true) particles top: sparks\n\ttrail top: duration: 0.3, width: 0.4\n\tbeam top: side, pixelWidth: 2, color: #FF5050\n\tattach side: sphere(0.1), color: #FFD060\n}\n#menu scene(tone:color=#A87840) {\n\tlook: sky\n\tcamera: shot\n\tground: plane(40, 40): 0, 0, 0, color: #6E8A5C\n\tbox1: crate(tone => $tone): 1, 0, 0.5, turn: 20\n}";
		final sceneDiags = ManimAnalyzer.getDiagnostics(scene, "test.manim");
		LspTestRunner.assertEqual(sceneDiags.length, 0, "A look, a camera, a particles3d, a thing of a shape and a scene produce no diagnostics" + (sceneDiags.length > 0 ? ": " + sceneDiags[0].message : ""));
		var details:Map<String, String> = [];
		for (s in ManimAnalyzer.getSymbols(scene, "test.manim"))
			details.set(s.name, s.detail);
		LspTestRunner.assertEqual(details.get("sky"), "look(time:[day,night])", "Symbol: a look with its parameters");
		LspTestRunner.assertEqual(details.get("shot"), "camera(view:[wide,close])", "Symbol: a camera with its parameters");
		LspTestRunner.assertEqual(details.get("menu"), "scene(tone:color)", "Symbol: a scene with its parameters");
		LspTestRunner.assertEqual(details.get("sparks"), "particles3d", "Symbol: a particles3d");
		// view3d: a scene shown in a 2D screen, an element like any other
		final screen = scene + "\n#page programmable(w:int=640, see:bool=false) {\n\t#backdrop view3d(\"menu\", width: $w, height: 360, speed: 0.5, clear: $see): 0, 0\n}";
		final screenDiags = ManimAnalyzer.getDiagnostics(screen, "test.manim");
		LspTestRunner.assertEqual(screenDiags.length, 0, "A view3d of a scene produces no diagnostics" + (screenDiags.length > 0 ? ": " + screenDiags[0].message : ""));
		var viewDetail:Null<String> = null;
		for (s in ManimAnalyzer.getSymbols(screen, "test.manim"))
			if (s.name == "page" && s.children != null)
				for (c in s.children)
					if (c.name == "#backdrop") viewDetail = c.detail;
		LspTestRunner.assertEqual(viewDetail, "view3d", "Symbol: a named view3d inside its programmable");
		final viewLine = screen.split("\n").length - 2;
		final viewHover = hoverText(screen, viewLine, 13);
		LspTestRunner.assert(viewHover != null && viewHover.indexOf("bh.ui.View3D") >= 0, 'Hover on view3d says what it is (got $viewHover)');
		final inPage = "version: 1.0\n#p programmable() {\n\t\n}";
		var viewSnippet:Null<String> = null;
		for (item in ManimAnalyzer.getCompletions(inPage, 2, 1))
			if (item.label == "view3d") viewSnippet = item.insertText;
		LspTestRunner.assert(viewSnippet != null && viewSnippet.indexOf("width:") >= 0, 'Element completions include view3d with its width and height (got $viewSnippet)');
		final noSize = ManimAnalyzer.getDiagnostics("version: 1.0\n#p programmable() {\n\tview3d(\"menu\", width: 64): 0, 0\n}", "test.manim");
		LspTestRunner.assertGreater(noSize.length, 0, "a view3d without its height is an error");
		final oldForm = ManimAnalyzer.getDiagnostics("version: 1.0\n#p programmable() {\n\text view3d(\"menu\", width: 64, height: 48): 0, 0\n}", "test.manim");
		LspTestRunner.assertGreater(oldForm.length, 0, "ext view3d is no longer written: view3d is an element of the language");
		final badLook = ManimAnalyzer.getDiagnostics("version: 1.0\n#sky look() {\n\tmoon: #FFFFFF\n}", "test.manim");
		LspTestRunner.assertGreater(badLook.length, 0, "an unknown line of a look is an error");
		final badShape = ManimAnalyzer.getDiagnostics("version: 1.0\n#k programmable3d() {\n\tmodel: box(1, 2)\n}", "test.manim");
		LspTestRunner.assertGreater(badShape.length, 0, "a box with two numbers is an error");
	}

	static function testSymbols():Void {
		final text = "version: 1.0\n#myWidget programmable(count:int=0) {\n\tbitmap(generated(color(10, 10, #FF0000))): 0, 0\n}\n#myData data {\n\tkey: 42\n}\n@final MAX_SIZE = 100";
		final syms = ManimAnalyzer.getSymbols(text, "test.manim");
		LspTestRunner.assertGreater(syms.length, 0, "Symbols extracted from valid .manim");

		var foundProg = false;
		var foundData = false;
		var foundFinal = false;
		for (s in syms) {
			if (s.name == "myWidget" && s.kind == SymbolKind.Class) foundProg = true;
			if (s.name == "myData" && s.kind == SymbolKind.Struct) foundData = true;
			if (s.name == "MAX_SIZE" && s.kind == SymbolKind.Constant) foundFinal = true;
		}
		LspTestRunner.assert(foundProg, "Symbol: programmable 'myWidget' found as Class");
		LspTestRunner.assert(foundData, "Symbol: data 'myData' found as Struct");
		LspTestRunner.assert(foundFinal, "Symbol: @final 'MAX_SIZE' found as Constant");
	}

	/** Inside a programmable, the element properties offered include `smooth:` beside `filter:` and `blendMode:`. */
	static function testElementPropertyCompletionsIncludeSmooth():Void {
		final text = "version: 1.0
#p programmable() {
	
}";
		final labels = [for (item in ManimAnalyzer.getCompletions(text, 2, 1)) item.label];
		LspTestRunner.assert(labels.contains("filter:"), 'Element completions include filter: (got ' + labels.join(", ") + ')');
		LspTestRunner.assert(labels.contains("smooth:"), 'Element completions include smooth: (got ' + labels.join(", ") + ')');
	}

	static function testCompletions():Void {
		final text = "version: 1.0\n";
		final items = ManimAnalyzer.getCompletions(text, 1, 0);
		LspTestRunner.assertGreater(items.length, 0, "Top-level completions returned");

		var hasProgrammable = false;
		for (item in items) {
			if (item.label == "programmable") hasProgrammable = true;
		}
		LspTestRunner.assert(hasProgrammable, "Top-level completions include 'programmable'");
	}

	static function testReferenceCompletionLabels():Void {
		// Each declared parameter must complete as "$<paramName>". A string-
		// interpolation escape bug ('$$name' == literal "$name") once labeled
		// every parameter completion with the same literal string.
		final text = "version: 1.0\n#w programmable(hp:int=0, mode:[a,b]=a) {\n\tbitmap(generated(color($";
		final lines = text.split("\n");
		final items = ManimAnalyzer.getCompletions(text, 2, lines[2].length);
		LspTestRunner.assertGreater(items.length, 0, "Reference completions returned after '$'");

		var hasHp = false;
		var hasMode = false;
		var hasLiteralName = false;
		for (item in items) {
			if (item.label == "$hp") hasHp = true;
			if (item.label == "$mode") hasMode = true;
			if (item.label == "$name") hasLiteralName = true;
		}
		LspTestRunner.assert(hasHp, "Reference completions include '$hp' for param hp");
		LspTestRunner.assert(hasMode, "Reference completions include '$mode' for param mode");
		LspTestRunner.assert(!hasLiteralName, "No completion may carry the literal label '$name'");
	}

	static function testPathCompletionsSuggestOnlyParserKeywords():Void {
		// Every suggested path command must be accepted by the parser.
		// "quadratic" is not a parser keyword — quadratic curves are the
		// 2-point form of bezier(...).
		final text = "version: 1.0\npaths {\n\t#arc path {\n\t\t\n\t}\n}";
		final items = ManimAnalyzer.getCompletions(text, 3, 2);
		LspTestRunner.assertGreater(items.length, 0, "Path completions returned inside a path body");

		var hasQuadratic = false;
		var hasBezier = false;
		for (item in items) {
			if (item.label == "quadratic") hasQuadratic = true;
			if (item.label == "bezier") hasBezier = true;
		}
		LspTestRunner.assert(hasBezier, "Path completions include 'bezier'");
		LspTestRunner.assert(!hasQuadratic, "'quadratic' is not parseable and must not be suggested");
	}

	static function testHover():Void {
		final text = "version: 1.0\nprogrammable";
		final hover = ManimAnalyzer.getHover(text, "test.manim", 1, 5);
		LspTestRunner.assert(hover != null, "Hover returned for 'programmable' keyword");
	}

	/** stateanim's frame:, progress: and hide => [...]: parsed without diagnostics, explained on hover. */
	static function testStateAnimArguments():Void {
		final text = "version: 1.0\n"
			+ "#fig programmable(k:int=0) {\n"
			+ "\tstateanim(\"hero.anim\", \"walk\", direction=>l, frame: $k, hide => [weapon_front, weapon_back]): 0, 0\n"
			+ "\tstateanim(\"hero.anim\", \"walk\", progress: 0.5): 0, 0\n"
			+ "}\n"
			+ "#p programmable() {\n"
			+ "\tstaticRef(fig, hide => [weapon_front]): 0, 0\n"
			+ "}\n";
		final diags = ManimAnalyzer.getDiagnostics(text, "test.manim");
		LspTestRunner.assertEqual(diags.length, 0, "frame:, progress: and hide => [...] parse with no diagnostics");
		final lines = text.split("\n");
		final frame = hoverText(text, 2, lines[2].indexOf("frame") + 1);
		LspTestRunner.assert(frame != null && frame.indexOf("seekFrame") >= 0, 'Hover on frame explains it (got $frame)');
		final hide = hoverText(text, 2, lines[2].indexOf("hide") + 1);
		LspTestRunner.assert(hide != null && hide.indexOf("layers") >= 0, 'Hover on hide explains it (got $hide)');
		final progress = hoverText(text, 3, lines[3].indexOf("progress") + 1);
		LspTestRunner.assert(progress != null && progress.indexOf("seekProgress") >= 0, 'Hover on progress explains it (got $progress)');
		final twice = ManimAnalyzer.getDiagnostics("version: 1.0\n#p programmable() {\n\tstateanim(\"a.anim\", \"s\", frame: 1, progress: 0.5): 0, 0\n}", "test.manim");
		LspTestRunner.assertGreater(twice.length, 0, "frame: and progress: together are an error");
	}

	static function testDataEnumSymbols():Void {
		final text = 'version: 1.0\n#items data {\n\t#rarity enum(common, rare, legendary)\n\t#stats record(hp:int, atk:int)\n\tname: "sword"\n\tgrade: rarity common\n}';
		final diags = ManimAnalyzer.getDiagnostics(text, "test.manim");
		LspTestRunner.assertEqual(diags.length, 0, "Data block with enum produces no diagnostics");

		final syms = ManimAnalyzer.getSymbols(text, "test.manim");
		var foundData = false;
		var foundEnum = false;
		var foundRecord = false;
		var foundField = false;
		for (s in syms) {
			if (s.name == "items" && s.kind == SymbolKind.Struct) {
				foundData = true;
				if (s.children != null) {
					for (c in s.children) {
						if (c.name == "#rarity" && c.kind == SymbolKind.Enum) foundEnum = true;
						if (c.name == "#stats" && c.kind == SymbolKind.Struct) foundRecord = true;
						if (c.name == "name" && c.kind == SymbolKind.Field) foundField = true;
					}
				}
			}
		}
		LspTestRunner.assert(foundData, "Symbol: data 'items' found");
		LspTestRunner.assert(foundEnum, "Symbol: enum '#rarity' found as child of data");
		LspTestRunner.assert(foundRecord, "Symbol: record '#stats' found as child of data");
		LspTestRunner.assert(foundField, "Symbol: field 'name' found as child of data");
	}

	static function testDefinition():Void {
		final text = "version: 1.0\n#test programmable(myParam:int=0) {\n\tbitmap(generated(color(10, 10, #FF0000))): 0, 0\n}";
		// Try go-to-definition — should not crash
		final loc = ManimAnalyzer.getDefinition(text, "test.manim", 2, 29);
		LspTestRunner.assert(true, "Definition lookup does not crash");
	}
}
