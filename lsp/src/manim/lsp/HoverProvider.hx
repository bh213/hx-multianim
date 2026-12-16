package manim.lsp;

import bh.multianim.ManimKeywordInfo;
import bh.multianim.MacroManimParser;
import bh.multianim.MultiAnimParser.Definition;
import bh.multianim.MultiAnimParser.MultiAnimResult;
import bh.multianim.MultiAnimParser.Node;
import manim.lsp.LspTypes;

using StringTools;

/**
 * Provides hover documentation for .manim keywords and constructs.
 * Derives docs from parser enums via ManimKeywordInfo where possible, and shows the file's own
 * `///` doc comments for its root blocks, their parameters and enum choices.
 */
class HoverProvider {
	/** `line` (0-based) is the cursor's: with it a parameter or a choice is looked up in the root
	 *  block the cursor is in. */
	public static function getHover(word:String, text:String, uri:String, line:Int = -1):Null<LspHover> {
		final cleanWord = if (word.startsWith("$") || word.startsWith("#") || word.startsWith("@"))
			word.substr(1)
		else
			word;

		// What the file's own `///` docs say of the block, parameter or choice under the cursor
		final documented = documentedHover(word, cleanWord, text, line);
		if (documented != null)
			return {contents: {kind: "markdown", value: documented}};

		final doc = lookupKeyword(word) ?? lookupKeyword(cleanWord);
		if (doc != null)
			return {contents: {kind: "markdown", value: doc}};

		// Color literal
		if (word.startsWith("#") && (word.length == 4 || word.length == 7 || word.length == 9)) {
			final isHex = ~/^#[0-9a-fA-F]+$/.match(word);
			if (isHex)
				return {contents: {kind: "markdown", value: 'Color: `$word`'}};
		}

		// $parameter reference — look up type from file
		if (word.startsWith("$")) {
			final paramInfo = findParamInfo(cleanWord, text);
			if (paramInfo != null) return {contents: {kind: "markdown", value: paramInfo}};
		}

		return null;
	}

	/** A hover from the file's `///` doc comments: a root block by its name (`#knight`, or a bare
	 *  `knight` as `staticRef(knight)` writes it), shown when it has a doc or is exported; a
	 *  parameter (`$hp`, or `hp` where it is declared) or a choice of an enum parameter of the root
	 *  block the cursor is in, shown when it has a doc. Null when the file does not parse. */
	static function documentedHover(word:String, name:String, text:String, line:Int):Null<String> {
		final result:Null<MultiAnimResult> = try MacroManimParser.parseFile(text, "hover", null) catch (_:Dynamic) null;
		if (result == null) return null;
		final isRef = word.startsWith("$");
		if (!isRef) {
			final node = result.nodes.get(name);
			if (node != null && (node.doc != null || node.exported == true))
				return blockHover(name, node);
		}
		if (line < 0) return null;
		final blockName = enclosingRootBlock(text, line);
		final block = blockName == null ? null : result.nodes.get(blockName);
		if (block == null) return null;
		// a sound of a bank, or a track of a music block, by its name
		switch block.type {
			case SOUNDS(_) | MUSIC(_) if (!isRef):
				final soundDoc = bh.multianim.MultiAnimParser.MultiAnimResultTools.soundDocOf(result, blockName, name);
				if (soundDoc != null)
					return '**$name** — ' + (block.type.match(MUSIC(_)) ? 'track' : 'sound') + ' of `#$blockName`\n\n$soundDoc';
			default:
		}
		final defs = switch block.type {
			case PROGRAMMABLE(_, defs, _): defs;
			case PROGRAMMABLE3D(def3D): def3D.parameters;
			case BLOCK3D(_, defB3): defB3.parameters;
			default: null;
		};
		if (defs == null) return null;
		final def = defs.get(name);
		if (def != null && (def.doc != null || def.choiceDocs != null))
			return paramHover(def);
		if (isRef) return null;
		for (d in defs) {
			final choiceDoc = d.choiceDocs?.get(name);
			if (choiceDoc != null)
				return '**$name** — choice of `$$' + d.name + '`\n\n$choiceDoc';
		}
		return null;
	}

	static function blockHover(name:String, node:Node):String {
		final kind = switch node.type {
			case BLOCK3D(B3Look, _): "look";
			case BLOCK3D(B3Camera, _): "camera";
			case BLOCK3D(B3Scene, _): "scene";
			default: ManimKeywordInfo.elementName(Type.enumConstructor(node.type)) ?? "block";
		};
		final parts = ['**#$name** — ' + (node.exported == true ? 'exported $kind' : kind)];
		if (node.doc != null) parts.push(node.doc);
		switch node.type {
			case PROGRAMMABLE(_, defs, order):
				final documented = [
					for (p in order) {
						final d = defs.get(p);
						if (d != null && d.doc != null) ('- `$p:' + ManimKeywordInfo.paramTypeName(d.type) + '` — ' + oneLine(d.doc));
					}
				];
				if (documented.length > 0) parts.push(documented.join("\n"));
			case PROGRAMMABLE3D(def3D):
				parts.push('model `' + def3D.model + '`');
				final documented = [
					for (p in def3D.paramOrder) {
						final d = def3D.parameters.get(p);
						if (d != null && d.doc != null) ('- `$p:' + ManimKeywordInfo.paramTypeName(d.type) + '` — ' + oneLine(d.doc));
					}
				];
				if (documented.length > 0) parts.push(documented.join("\n"));
			default:
		}
		return parts.join("\n\n");
	}

	static function paramHover(def:Definition):String {
		final parts = ['**Parameter** `$$' + def.name + '`: `' + ManimKeywordInfo.paramTypeName(def.type) + '`'];
		if (def.doc != null) parts.push(def.doc);
		final choiceDocs = def.choiceDocs;
		if (choiceDocs != null)
			switch def.type {
				case PPTEnum(values):
					parts.push([for (v in values) if (choiceDocs.exists(v)) ('- `$v` — ' + (oneLine(choiceDocs.get(v))))].join("\n"));
				default:
			}
		return parts.join("\n\n");
	}

	static function oneLine(doc:String):String {
		return doc.split("\n").join(" ");
	}

	/** The root block the 0-based `line` is in: the last `#name` written at the top level
	 *  (outside every bracket, string and comment) on or before that line. */
	static function enclosingRootBlock(text:String, line:Int):Null<String> {
		var current:Null<String> = null;
		var depth = 0;
		var lineNo = 0;
		var i = 0;
		final n = text.length;
		while (i < n && lineNo <= line) {
			final c = text.charCodeAt(i);
			if (c == "\n".code) {
				lineNo++;
				i++;
				continue;
			}
			if (c == "/".code && i + 1 < n && text.charCodeAt(i + 1) == "/".code) {
				while (i < n && text.charCodeAt(i) != "\n".code)
					i++;
				continue;
			}
			if (c == "/".code && i + 1 < n && text.charCodeAt(i + 1) == "*".code) {
				i += 2;
				while (i + 1 < n && !(text.charCodeAt(i) == "*".code && text.charCodeAt(i + 1) == "/".code)) {
					if (text.charCodeAt(i) == "\n".code) lineNo++;
					i++;
				}
				i += 2;
				continue;
			}
			if (c == "\"".code || c == "'".code) {
				i++;
				while (i < n && text.charCodeAt(i) != c) {
					if (text.charCodeAt(i) == "\\".code) i++;
					else if (text.charCodeAt(i) == "\n".code) lineNo++;
					i++;
				}
				i++;
				continue;
			}
			if (c == "{".code || c == "(".code || c == "[".code) {
				depth++;
			} else if (c == "}".code || c == ")".code || c == "]".code) {
				if (depth > 0) depth--;
			} else if (c == "#".code && depth == 0) {
				var j = i + 1;
				while (j < n && isNameChar(text.charCodeAt(j)))
					j++;
				if (j > i + 1) current = text.substring(i + 1, j);
				i = j;
				continue;
			}
			i++;
		}
		return current;
	}

	static function isNameChar(c:Int):Bool {
		return (c >= "a".code && c <= "z".code) || (c >= "A".code && c <= "Z".code) || (c >= "0".code && c <= "9".code) || c == "_".code
			|| c == "-".code;
	}

	static function findParamInfo(paramName:String, text:String):Null<String> {
		final pattern = new EReg('\\b$paramName\\s*:\\s*(\\w+|\\[[^\\]]*\\]|\\d+\\.\\.\\d+)', '');
		if (pattern.match(text)) {
			final matched = pattern.matched(0);
			return '**Parameter** `$$$paramName`\n\n`$matched`';
		}
		return null;
	}

	static function lookupKeyword(word:String):Null<String> {
		// Try element names (from NodeType via ManimKeywordInfo)
		for (ctor in ManimKeywordInfo.allElementCtors) {
			if (ManimKeywordInfo.elementName(ctor) == word) {
				return '**$word** — ' + ManimKeywordInfo.elementDescription(ctor);
			}
		}

		// Try filter names (from FilterType — exhaustive switch)
		for (filterType in ManimKeywordInfo.completableFilters) {
			if (ManimKeywordInfo.filterName(filterType) == word) {
				return '**$word** filter — ' + ManimKeywordInfo.filterDescription(filterType);
			}
		}

		// The engine's shaders, by name in any case
		final shader = bh.multianim.ShaderCatalog.find(word);
		if (shader != null)
			return '**' + shader.name + '** — ' + ManimKeywordInfo.shaderDescription(shader);

		// Try param types (from DefinitionType — exhaustive switch)
		for (defType in ManimKeywordInfo.simpleParamTypes) {
			if (ManimKeywordInfo.paramTypeName(defType) == word) {
				return '**$word** — ' + ManimKeywordInfo.paramTypeDescription(defType);
			}
		}

		// Try easing names (from EasingType — exhaustive switch)
		for (easing in ManimKeywordInfo.allEasings) {
			if (ManimKeywordInfo.easingName(easing) == word) {
				return '**$word** — Easing function';
			}
		}

		// stateanim's own arguments (frame:, progress:, hide => [...])
		for (arg in ManimKeywordInfo.stateAnimArguments) {
			if (arg.name == word) {
				return '**$word** — ' + arg.description + '\n\n```manim\n' + arg.usage + '\n```';
			}
		}

		// Try transition types (from TransitionType — exhaustive switch)
		for (trans in ManimKeywordInfo.allTransitions) {
			if (ManimKeywordInfo.transitionName(trans) == word) {
				return '**$word** — ' + ManimKeywordInfo.transitionDescription(trans);
			}
		}

		// Remaining keywords not covered by enums
		return switch (word) {
			case "record": "**record** — Named record type in data block\n\n```manim\n#name record(field:type, ...)\n```";
			case "enum": "**enum** — Named enum type in data block\n\n```manim\n#name enum(val1, val2, ...)\n```";
			case "settings": "**settings** — Component settings block\n\n```manim\nsettings {\n  key:type => value\n}\n```";
			case "transition": "**transition** — Animated transitions for parameter changes\n\n```manim\ntransition {\n  param: crossfade(0.1, easeOutQuad)\n}\n```\n\nIn a tileset, where terrain `b` meets terrain `a` (below it, or `none`), an autotile drawn over `b`'s own:\n\n```manim\ntransition land, shallows { autotile: coast  ignore: sea }\n```";
			case "ignore": "**ignore** — In a tileset's `transition a, b { }`: terrains below `b` that count as `b`. A cell of `b` that also touches them still meets `a`, and no edge is drawn toward them\n\n```manim\ntransition land, shallows { autotile: coast  ignore: sea }\n```";
			case "over": "**over** — `over: true` on a tileset's terrain: an overlay, drawn over its own cells alone, on their ground. A map's legend puts it after the ground (`\"=\": water + boardwalk`), several in the tileset's order; nothing is drawn under it but that ground. Listed after every ground terrain\n\n```manim\nterrain boardwalk { autotile: walk  over: true }\n```";
			case "sides": "**sides** — On a `hex64` autotile: the side each bit of the sheet's index stands for, bit 0 first, so a sheet numbered its own way is read as it is. `e`/`w` name a pointy hex's sides, `n`/`s` a flat one's; a tile map on the other kind is an error. A `mapping:` beside it is keyed by the sheet's index\n\n```manim\n#grass autotile { format: hex64 tileSize: 16 file: \"grass.png\" sides: e, se, sw, w, nw, ne }\n```";
			case "facing": "**facing** — On a `hex64` autotile: `same` (default) sets a bit where that neighbour is the same terrain; `other` where it is another — a shore drawn on land, picked by the sides that face water\n\n```manim\n#coast autotile { format: hex64 tileSize: 32 file: \"coast.png\" sides: e, se, sw, w, nw, ne facing: other }\n```";
			case "mouth": "**mouth** — On a hex tileset's terrain drawn by a hex64 autotile (a river): the grounds its end runs into. A cell of it with at most one neighbour of its own, beside one of them, takes one side more toward it (the one most nearly opposite its own neighbour), so the river opens into the lake instead of ending in a spring pool\n\n```manim\nterrain river { autotile: river  over: true  mouth: shallow, deep }\n```";
			case "joins": "**joins** — On an overlay (`over: true`): the overlays whose cells its autotile counts as its own, so no edge is drawn toward them. It is still drawn on its own cells alone. A tileset `cell` says `countsAs:` instead\n\n```manim\nterrain walkNS { autotile: ns  over: true  joins: walkEW }\n```";
			case "countsAs": "**countsAs** — On a tileset `cell` (every grid): the ground terrain its cells count as for the autotiles around them; that terrain is not drawn under it. Not an overlay\n\n```manim\ncell slope { size: 1, 2  countsAs: ground }\n```";
			case "rim": "**rim** — On a tileset's ground terrain: the terrain it is drawn as on a raised level's rim (a cell of the level with a lower one of its 8 around it), for a cliff whose top is drawn for that terrain alone. Its tiles, its level's edge and sides, metadata and collision are that terrain's there; `terrainAt` still says its own, `drawnTerrainAt` the one drawn\n\n```manim\nterrain dirt { autotile: dirtCorner  rim: grass }\n```";
			case "levelBlock": "**levelBlock** — In a tileset (square grid): levels are whole blocks of w x h cells, on multiples of the block from the map's top left. A map's levels rows go in whole blocks (`tilemap_level_block`) and `setLevel` changes the block a cell is in. For an edge whose pieces cannot draw a ledge or a step narrower than that\n\n```manim\nlevelBlock: 3, 2\n```";
			case "foot": "**foot** — In a rise (isometric and hex grids): `foot: yes` draws each piece's last frame on the band of the side that meets the ground in front, the frames before it from the top down above it (the last of those again); a side one level high is its foot alone. Without it the frames go from the top down, the last again below them. Not on the square grid, where a rise of that many levels draws its own foot in its `span:` frames

```manim
rise any { side: \"cliff\" foot: yes }
```";
			case "ramp": "**ramp** — In a tileset (square grid): stairs or a ramp drawn in place of a rise's side, over its `span` cells. A map marks it in its levels' legend on the first cell below a higher edge; ramp cells side by side are one flight (`left`, `right` its ends, `single` one cell wide). The edge opens over it\n\n```manim\nramp stairs { piece: \"stairs\" left: \"stairsL\" right: \"stairsR\" single: \"stairs1\" }\nlevels { legend { \"/\": ramp stairs } rows: [ … ] }\n```";
			case "parallax": "**parallax** — In a tile map's layer: how fast it scrolls with the view, `parallax: 0.5` or `parallax: 0.5, 1` (x, y). 1 is the map's own speed, 0.5 half of it (far away), 0 held on screen, more than 1 faster (in front): the layer is moved by `(1 - f)` times the view's top-left (`cull`'s, or the scene's seen through the map). Its cells are read where its rows put them. Square grid; its cells drawn under, over or on top (`draw:`). With `offset: x, y` its pictures are moved by whole pixels.\n\n```manim\nlayer clouds {\n    draw: top\n    parallax: 0.5\n    offset: 0, -8\n}\n```";
			case "rot90" | "rot180" | "rot270": "**" + word + "** — A turn clockwise (90, 180 or 270 degrees), with `flipX` / `flipY`, any order, each once: the frame flipped, then turned. In an autotile's `mapping:` after a source index; in a tile map layer's legend after a cell's name (`\"q\": trackBend rot90`) and in a rule's `cell:`: the cell drawn so, its `collide:` shape turned with it, `objectAt(...).turn` the words. A quarter turn on the square grid, of square frames.

```manim
legend { \"<\": sign flipX, \"|\": track rot90 }
```";
			case "rule": "**rule** — In a tile map's layer: cells it places by the terrain, where its rows leave a space. `on:` the terrains (an overlay where the cell has one, else its ground), `beside:` / `not beside:` its neighbours' terrains, `above:` / `below:` / `left:` / `right:` (and `not above:` …) the one neighbour that way on the screen (square grid), `level:` its level (`0..2`), `chance:` of one at all, `cell:` the cells by weight. `none` in any of those lists is a cell with no terrain, and what is outside the map (`on: none  below: grass`: the air right over the ground). Rules go in order, each on the cells no earlier one filled; the rows and `setCell` are the map's own. The layer's `seed:` makes the draws: the same map every build; `setTerrain`/`setLevel` place them again near the change.\n\n```manim\nlayer plants {\n    seed: 3\n    rule { on: water  beside: grass  chance: 45%  cell: reeds }\n    rule { on: grass  chance: 30%  cell: flower 2 | tuft }\n    rule { on: none  below: grass  chance: 35%  cell: pebble }\n}\n```";
			case "collide": "**collide** — In a tileset's terrain, rise, ramp, bridge or cell: how its cells collide. `full`, `none` (clears what is under it), `half top|right|bottom|left`, `slope nw|ne|se|sw` (the solid corner), `oneway top|right|bottom|left` (solid to what comes in through that side; `oneway top 6` its surface 6 px in from that side, a deck drawn below the cell's top), `poly(x, y, …)` (pixels from the cell's top left). In an autotile, `collide { 46: full, 0..15: half top }` by piece (with `allowPartialMapping`, an index that draws another's tile takes that one's shape unless it has its own). A later source wins (terrain, overlays, side, layer cells); `map.collisionAt(cx, cy, ?level)`, `map.solidAt(x, y, ?level)`. Off the square grid full or none.\n\n```manim\nterrain water { autotile: shore  collide: full }\ncell fence { collide: half bottom }\n```";
			case "bridge": "**bridge** — In a tileset (square grid): a walk over lower cells between two cells of one higher level. A map marks it on the lower cells in its levels' legend; a run of them across or down with ground of one higher level past both ends stands at that level. East-west: `ew` (`left`, `right` at its ends), `under` below it over `span` cells (`underLeft`, `underRight`); north-south: `ns` (`top`, `bottom`). A piece's frames are its rows across the width. The rim stays whole and no side falls on it; drawn among the actors, so one passes under it (`setActorLevel(actor, level)` draws one on its deck); `bridgeAt(x, y)`\n\n```manim\nbridge planks { ew: \"plank\" left: \"plankL\" right: \"plankR\" under: \"legs\" ns: \"plankV\" }\nlevels { legend { \"=\": bridge planks } rows: [ … ] }\n```";
			case "cut": "**cut** — In a tileset (square grid): a raised level's corner cut on a slant. Each corner's pieces left to right as drawn, one for 45°, two for 2:1 (the second on the rim cell beside the corner); `faceSW`/`faceSE` drawn in place of the side under a bottom corner. A map marks it on the corner cell in its levels' legend; cuts on a staircase make one slant\n\n```manim\ncut slope { nw: \"nw\" ne: \"ne\" sw: \"sw\" se: \"se\" faceSW: \"fSW\" faceSE: \"fSE\" }\ncut gentle { nw: \"nw2a\", \"nw2b\" }\nlevels { legend { \"/\": cut slope } rows: [ … ] }\n```";
			case "singleInnerLeft" | "singleInnerRight" | "singleInner": "**" + word + "** — In a rise (square grid): a side one cell wide whose left / right / both ends stop against something nearer than the face (ground as high as the top beside the cell past the end, or a higher cell past it), in place of `single`\n\n```manim\nrise 1 { side: \"face\" single: \"face1\" singleInnerLeft: \"face1InL\" singleInnerRight: \"face1InR\" singleInner: \"face1In\" span: 1 }\n```";
			case "topOuterLeft" | "topOuterRight" | "besideLeft" | "besideRight" | "topBesideLeft" | "topBesideRight": "**" + word + "** — In a ramp (square grid), drawn over what is there: `outerLeft`/`outerRight` on a flight's end cells and `topOuterLeft`/`topOuterRight` on its top where the higher cell beside that end is lower; `besideLeft`/`besideRight` on the side's cells and `topBesideLeft`/`topBesideRight` on the higher cell, over its edge, just left / right of a flight (the steps stand lower than the level beside them)\n\n```manim\nramp stairs { piece: \"stairs\" outerLeft: \"stairsOutL\" topOuterLeft: \"topOutL\" besideLeft: \"faceByL\" topBesideLeft: \"rimByL\" }\n```";
			case "swJoin" | "seJoin": "**" + word + "** — In a cut (square grid): drawn in place of `sw` / `se` (as many pieces) where a staircase's slant goes on from the corner into the same cut's corner a run across and a row up, so there is no outline where the slant leaves the cell\n\n```manim\ncut slope { sw: \"sw\" se: \"se\" swJoin: \"swJ\" seJoin: \"seJ\" }\n```";
			case "corners": "**on: corners** — A tile map layer whose rows are the corners between cells, (width + 1) x (height + 1): each character a post, drawn by its cell's connect16 autotile joined to the posts beside it, centred on the corner (a fence along the cells' edges)\n\n```manim\ncell fence { autotile: fence16 }\nlayer fences { on: corners legend { \"+\": fence } rows: [ … ] }\n```";
			case "on": "**on** — In a tile map layer: `on: cells` (a character a cell, the default) or `on: corners` (a character a corner between cells, (width + 1) x (height + 1) rows: fences along the cells' edges)\n\nIn a sound's `layer`: `on: stop`, played as a held sound is stopped";
			case "rough": "**rough** — In a graphics shape's `edge:`: `rough(amount, step[, seed: n])`, a point every `step` pixels along the outline, each moved up to `amount` pixels across it, the same every draw for one seed\n\n```manim\nrect(#C04040, filled, $w, 24, edge: rough(1.5, 4, seed: 3))\n```";
			case "fringe": "**fringe** — In a graphics shape's `edge:`: `fringe(length, step[, seed: n])`, tufts up to `length` pixels long every `step` pixels along the outline, outward, in the shape's colour (on a line, on both sides)\n\n```manim\nroundrect(#40A040, filled, 40, 24, 6, edge: fringe(3, 4))\n```";
			case "import": "**import** — Import external .manim file\n\n```manim\nimport \"file.manim\" as \"name\"\n```";
			case "export": '**export** — ' + ManimKeywordInfo.exportDescription + '\n\n```manim\n/// The knight, walking or standing\n#knight export programmable(state:[idle, walk]=idle) {\n  ...\n}\n```';
			case "version": "**version** — File format header: `version: 1.0`. A file needing a newer `1.x` than the library reads, or another major, is an error that names the format";
			case "@final" | "final": "**@final** — Immutable named constant: `@final NAME = 42`";
			case "@else" | "else": "**@else** — Matches when preceding @() didn't match\n\nBlock form: `@else { ... }` or `@else(cond) { ... }`";
			case "@default" | "default": "**@default** — Final fallback (always matches)\n\nBlock form: `@default { ... }`";
			case "@if": "**@if** — Explicit conditional (same as `@()`)\n\nBlock form: `@if(cond) { ... }`";
			case "@all": "**@all** — Match when ALL listed conditions match (AND, same as `@()`)\n\nBlock form: `@all(cond) { ... }`";
			case "@any": "**@any** — Match when ANY listed condition matches (OR)\n\nBlock form: `@any(cond) { ... }`";
			case "@switch" | "switch": "**@switch** — Switch block on parameter\n\n```manim\n@switch(param) {\n  value1: element(...);\n  value2 | value3: element(...);\n  <= 10: element(...);\n  0..100: element(...);\n  default: element(...);\n}\n```";
			case "grid": "**$grid** — Grid coordinate system\n\n`$grid.pos(x, y)`, `$grid.width`, `$grid.height`";
			case "hex": "**$hex** — Hexagonal coordinate system\n\n`$hex.cube(q, r, s)`, `$hex.corner(index, scale)`";
			case "ctx": "**$ctx** — Context properties\n\n`$ctx.width`, `$ctx.height`, `$ctx.random(min, max)`";
			default: null;
		};
	}
}
