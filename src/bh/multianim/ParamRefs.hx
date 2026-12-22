package bh.multianim;

import bh.multianim.CoordinateSystems;
import bh.multianim.MultiAnimParser;

private typedef AddRef = (String, Array<String>) -> Void;

/**
 * Dependencies of the parsed tree, shared by incremental builds and macro generation.
 * Expressions can refer to an @final, element reads depend on that element's inputs,
 * and condition keys, iterators and tile variables name parameters directly.
 * The builder resolves names in the live context. Codegen resolves them as it walks.
 */
@:nullSafety
class ParamRefs {
	public static final raw = new ParamRefs(append, append, append, false);

	final addReference:AddRef;
	final addElement:AddRef;
	final addName:AddRef;
	final includeSlotConditions:Bool;

	public function new(addReference:AddRef, addElement:AddRef, addName:AddRef, includeSlotConditions:Bool) {
		this.addReference = addReference;
		this.addElement = addElement;
		this.addName = addName;
		this.includeSlotConditions = includeSlotConditions;
	}

	static function append(name:String, refs:Array<String>):Void {
		if (!refs.contains(name)) refs.push(name);
	}

	/** Collect parameter references from a ReferenceableValue tree */
	public function expression(rv:Null<ReferenceableValue>, result:Array<String>):Void {
		if (rv == null) return;
		switch rv {
			case RVReference(ref): addReference(ref, result);
			case EBinop(_, e1, e2): expression(e1, result); expression(e2, result);
			case RVParenthesis(e): expression(e, result);
			case RVTernary(cond, t, f): expression(cond, result); expression(t, result); expression(f, result);
			case EUnaryOp(_, e): expression(e, result);
			// arrayRef may name an array-valued param; non-param names are dormant triggers.
			case RVElementOfArray(arrayRef, idx): addReference(arrayRef, result); expression(idx, result);
			// $hero.out(…), $player.extraPoint(…): the element's name, which a context expands to the params that
			// decide what is read of it (extFeeds)
			case RVMethodCall(ref, "out" | "point" | "extraPoint", args):
				addElement(ref, result);
				for (a in args) expression(a, result);
			case RVMethodCall(_, _, args): for (a in args) expression(a, result);
			case RVChainedMethodCall(base, _, args):
				expression(base, result);
				for (a in args) expression(a, result);
			case RVCallbacks(name, defaultValue):
				expression(name, result);
				if (defaultValue != null) expression(defaultValue, result);
			case RVCallbacksWithIndex(name, index, defaultValue):
				expression(name, result);
				expression(index, result);
				if (defaultValue != null) expression(defaultValue, result);
			case RVColor(_, _, index): expression(index, result);
			case RVColorXY(_, _, x, y): expression(x, result); expression(y, result);
			case RVArray(refArr): for (e in refArr) expression(e, result);
			case RVInteger(_) | RVFloat(_) | RVString(_) | RVArrayReference(_) | RVPropertyAccess(_, _):
		}
	}

	/** Collects parameter references from a ConditionalValues (e.g. $ref in CoRange bounds). */
	public function condition(cv:ConditionalValues, result:Array<String>):Void {
		switch cv {
			case CoRange(from, to, _, _):
				if (from != null) expression(from, result);
				if (to != null) expression(to, result);
			case CoNot(inner):
				condition(inner, result);
			case CoAnyOf(values):
				for (v in values) condition(v, result);
			case CoTrue(expr):
				expression(expr, result);
			case CoEnums(_) | CoIndex(_, _) | CoValue(_) | CoFlag(_) | CoAny | CoStringValue(_):
		}
	}

	public function coordinates(coord:Null<Coordinates>, result:Array<String>):Void {
		if (coord == null) return;
		switch coord {
			case ZERO:
			case OFFSET(x, y): expression(x, result); expression(y, result);
			case LAYOUT(_, index): if (index != null) expression(index, result);
			case SELECTED_GRID_POSITION(x, y): expression(x, result); expression(y, result);
			case SELECTED_HEX_CUBE(q, r, s): expression(q, result); expression(r, result); expression(s, result);
			case SELECTED_HEX_OFFSET(col, row, _): expression(col, result); expression(row, result);
			case SELECTED_HEX_DOUBLED(col, row): expression(col, result); expression(row, result);
			case SELECTED_HEX_PIXEL(x, y): expression(x, result); expression(y, result);
			case SELECTED_HEX_CORNER(count, factor): expression(count, result); expression(factor, result);
			case SELECTED_HEX_EDGE(dir, factor): expression(dir, result); expression(factor, result);
			case SELECTED_HEX_CELL_CORNER(cell, cornerIndex, factor):
				coordinates(cell, result); expression(cornerIndex, result); expression(factor, result);
			case SELECTED_HEX_CELL_EDGE(cell, direction, factor):
				coordinates(cell, result); expression(direction, result); expression(factor, result);
			case NAMED_COORD(_, coord): coordinates(coord, result);
			case WITH_OFFSET(base, offsetX, offsetY):
				coordinates(base, result); expression(offsetX, result); expression(offsetY, result);
			// the element's name, expanded by a context to the params that decide its point (extFeeds)
			case EXTRA_POINT_REF(elementName, _, fallback):
				addElement(elementName, result);
				if (fallback != null) coordinates(fallback, result);
			case EXTRA_POINT_ANIM(_, _, _, selector, fallback):
				if (selector != null) for (_ => v in selector) expression(v, result);
				if (fallback != null) coordinates(fallback, result);
			// the ext's name, expanded likewise
			case EXT_POINT(elementName, _):
				addElement(elementName, result);
		}
	}

	public function filter(filterType:Null<FilterType>, result:Array<String>):Void {
		if (filterType == null) return;
		switch (filterType) {
			case FilterNone:
			case FilterGroup(filters):
				for (f in filters) filter(f, result);
			case FilterOutline(size, color):
				expression(size, result);
				expression(color, result);
			case FilterSaturate(v):
				expression(v, result);
			case FilterBrightness(v):
				expression(v, result);
			case FilterGrayscale(v):
				expression(v, result);
			case FilterHue(v):
				expression(v, result);
			case FilterGlow(color, alpha, radius, gain, quality, _, _):
				expression(color, result);
				expression(alpha, result);
				expression(radius, result);
				expression(gain, result);
				expression(quality, result);
			case FilterBlur(radius, gain, quality, linear):
				expression(radius, result);
				expression(gain, result);
				expression(quality, result);
				expression(linear, result);
			case FilterDropShadow(distance, angle, color, alpha, radius, gain, quality, _):
				expression(distance, result);
				expression(angle, result);
				expression(color, result);
				expression(alpha, result);
				expression(radius, result);
				expression(gain, result);
				expression(quality, result);
			case FilterPixelOutline(mode, _):
				switch (mode) {
					case POKnockout(color, knockout):
						expression(color, result);
						expression(knockout, result);
					case POInlineColor(color, inlineColor):
						expression(color, result);
						expression(inlineColor, result);
				}
			case FilterPaletteReplace(_, _, sourceRow, replacementRow):
				expression(sourceRow, result);
				expression(replacementRow, result);
			case FilterColorListReplace(sourceColors, replacementColors):
				for (c in sourceColors) expression(c, result);
				for (c in replacementColors) expression(c, result);
			case FilterCustom(_, args):
				for (a in args) expression(a.value, result);
		}
	}

	public function graphicsElement(element:GraphicsElement, result:Array<String>):Void {
		switch element {
			case GERect(color, style, width, height):
				expression(color, result); expression(width, result); expression(height, result);
				graphicsStyle(style, result);
			case GEPolygon(color, style, points):
				expression(color, result); graphicsStyle(style, result);
				for (p in points) coordinates(p, result);
			case GECircle(color, style, radius):
				expression(color, result); expression(radius, result);
				graphicsStyle(style, result);
			case GEEllipse(color, style, width, height):
				expression(color, result); expression(width, result); expression(height, result);
				graphicsStyle(style, result);
			case GEArc(color, style, radius, startAngle, arcAngle):
				expression(color, result); expression(radius, result);
				expression(startAngle, result); expression(arcAngle, result);
				graphicsStyle(style, result);
			case GERoundRect(color, style, width, height, radius):
				expression(color, result); expression(width, result); expression(height, result);
				expression(radius, result); graphicsStyle(style, result);
			case GELine(color, lineWidth, start, end):
				expression(color, result); expression(lineWidth, result);
				coordinates(start, result); coordinates(end, result);
		}
	}

	/** The params a shape's `edge:` uses (none for a plain edge). **/
	public function graphicsEdge(edge:Null<GraphicsEdge>, result:Array<String>):Void {
		if (edge == null)
			return;
		for (style in [edge.rough, edge.fringe])
			if (style != null) {
				expression(style.size, result);
				expression(style.step, result);
				expression(style.seed, result);
			}
	}

	function graphicsStyle(style:GraphicsStyle, result:Array<String>):Void {
		switch style {
			case GSLineWidth(lw): expression(lw, result);
			case GSFilled:
		}
	}

	public function tileSource(source:TileSource, result:Array<String>):Void {
		switch source {
			case TSFile(filename): expression(filename, result);
			case TSSheet(sheet, name): expression(sheet, result); expression(name, result);
			case TSSheetWithIndex(sheet, name, index): expression(sheet, result); expression(name, result); expression(index, result);
			case TSGenerated(type):
				switch type {
					case SolidColor(w, h, color): expression(w, result); expression(h, result); expression(color, result);
					case Cross(w, h, color, thickness): expression(w, result); expression(h, result); expression(color, result); expression(thickness, result);
					case SolidColorWithText(w, h, color, text, textColor, font):
						expression(w, result); expression(h, result); expression(color, result);
						expression(text, result); expression(textColor, result); expression(font, result);
					case ShaderGround(_, w, h, args):
						expression(w, result); expression(h, result);
						for (a in args) expression(a.value, result);
					case AutotileRef(autotileName, index):
						expression(autotileName, result); expression(index, result);
					case AutotileRegionSheet(autotileName, scale, font, fontColor):
						expression(autotileName, result); expression(scale, result);
						expression(font, result); expression(fontColor, result);
				}
			case TSReference(varName): addName(varName, result);
			case TSPivot(_, _, inner): tileSource(inner, result);
			#if (!macro && !noheaps)
			case TSTile(_):
			#end
		}
	}

	public function pixels(shapes:Array<PixelShapes>, result:Array<String>):Void {
		for (s in shapes) {
			switch s {
				case LINE(line):
					coordinates(line.start, result);
					coordinates(line.end, result);
					expression(line.color, result);
				case RECT(rect) | FILLED_RECT(rect):
					coordinates(rect.start, result);
					expression(rect.width, result);
					expression(rect.height, result);
					expression(rect.color, result);
				case PIXEL(pixel):
					coordinates(pixel.pos, result);
					expression(pixel.color, result);
			}
		}
	}

	/** The params an `ext` argument's value (and a list of pairs' keys) uses, added to `refs`. */
	public function extArgument(arg:ExtArg, refs:Array<String>):Void {
		expression(arg.value, refs);
		final keys = arg.keys;
		if (keys != null)
			for (k in keys)
				expression(k, refs);
	}

	/** Inputs to this arm's visibility, including only the prior arms it tests. */
	public function guard(node:Node, before:Int, sibling:Int -> Node):Array<String> {
		final refs:Array<String> = [];
		nodeConditions(node, refs);
		if (!node.conditionals.match(ConditionalElse(_) | ConditionalDefault)) return refs;
		var i = before;
		while (i > 0) {
			final prior = sibling(--i);
			if (prior.conditionals.match(NoConditional | ConditionalDefault)) break;
			nodeConditions(prior, refs);
			if (node.conditionals.match(ConditionalElse(_)) && prior.conditionals.match(Conditional(_, _))) break;
		}
		return refs;
	}

	static function conditionsOf(node:Node):Null<Map<String, ConditionalValues>> {
		return switch node.conditionals {
			case Conditional(values, _): values;
			case ConditionalElse(values): values;
			case ConditionalDefault | NoConditional: null;
		}
	}

	public function nodeConditions(node:Node, refs:Array<String>):Void {
		final values = conditionsOf(node);
		if (values != null)
			for (key => value in values) {
				addName(key, refs);
				condition(value, refs);
			}
	}

	// At runtime a parameterized slot has its own update context. The macro also
	// visits the slot body when computing the enclosing generated rebuild gate.
	function followConditions(node:Node):Bool {
		return includeSlotConditions || switch node.type {
			case SLOT(params, _): params == null;
			default: true;
		}
	}

	public function iterator(type:RepeatType, refs:Array<String>):Void {
		NodeValueTools.repeatValues(type, rv -> expression(rv, refs), name -> addName(name, refs));
	}

	/** Only the gates that can change the contents of a repeat. */
	public function conditions(node:Node, refs:Array<String>):Void {
		nodeConditions(node, refs);
		if (node.children != null && followConditions(node))
			for (child in node.children)
				conditions(child, refs);
	}

	/** The names the conditions under `scope` use, worked out once per parsed scope. */
	public static function visibilityOf(scope:Node):VisibilityNames {
		final cached = scope.cachedVisibilityNames;
		if (cached != null) return cached;
		final names:Array<String> = [];
		final settled = visibilityOfAll(scope.children, names);
		final made:VisibilityNames = {names: names, settled: settled};
		scope.cachedVisibilityNames = made;
		return made;
	}

	/** Adds the names the conditions of `nodes` and all under them use; whether all are settled. */
	static function visibilityOfAll(nodes:Null<Array<Node>>, names:Array<String>):Bool {
		if (nodes == null) return true;
		var settled = true;
		for (node in nodes) {
			raw.nodeConditions(node, names);
			final values = conditionsOf(node);
			if (values != null)
				for (value in values)
					if (!conditionIsSettled(value)) settled = false;
			if (!visibilityOfAll(node.children, names)) settled = false;
		}
		return settled;
	}

	static function conditionIsSettled(cv:ConditionalValues):Bool {
		return switch cv {
			case CoRange(from, to, _, _): isSettled(from) && isSettled(to);
			case CoNot(inner): conditionIsSettled(inner);
			case CoAnyOf(values): !Lambda.exists(values, v -> !conditionIsSettled(v));
			case CoTrue(expr): isSettled(expr);
			case CoEnums(_) | CoIndex(_, _) | CoValue(_) | CoFlag(_) | CoAny | CoStringValue(_): true;
		};
	}

	/** Worked out of literals and named values alone. */
	static function isSettled(rv:Null<ReferenceableValue>):Bool {
		if (rv == null) return true;
		return switch rv {
			case RVInteger(_) | RVFloat(_) | RVString(_) | RVReference(_): true;
			case RVParenthesis(e) | EUnaryOp(_, e): isSettled(e);
			case EBinop(_, a, b): isSettled(a) && isSettled(b);
			case RVTernary(cond, t, f): isSettled(cond) && isSettled(t) && isSettled(f);
			default: false;
		};
	}

	/** Everything that can require rebuilding a switch arm or repeat body.
	 *  Shader values and bound extension arguments updated in place are excluded.
	 *  Tile dimensions, file arguments and other uses of the same params still count. */
	public function subtree(nodes:Array<Node>, refs:Array<String>, ?shaders:Array<Node>, ?boundInputs:Array<ExtArg>):Void {
		for (node in nodes)
			walk(node, refs, true, shaders, boundInputs);
	}

	/** Callers tracking enclosing gates separately still need a nested switch's own gates. */
	public function nodeValues(node:Node):Array<String> {
		final refs:Array<String> = [];
		walk(node, refs, false, null, null);
		return refs;
	}

	function walk(node:Node, refs:Array<String>, withConditions:Bool, shaders:Null<Array<Node>>, boundInputs:Null<Array<ExtArg>>):Void {
		if (withConditions) nodeConditions(node, refs);
		final shaderSetInPlace = shaders != null && shaders.contains(node);
		final value = (rv:Null<ReferenceableValue>) -> expression(rv, refs);
		final tile = (ts:TileSource) -> tileSource(ts, refs);
		// A value, so the compiler holds the switch to every NodeType
		final kindRead:Bool = switch node.type {
			case FLOW(maxW, maxH, minW, minH, lineH, colW, _, padTop, padBottom, padLeft, padRight, hSpacing, vSpacing, _, _, bgSheet, bgTile, _, _, _, _, _, _, _):
				for (v in [maxW, maxH, minW, minH, lineH, colW, padTop, padBottom, padLeft, padRight, hSpacing, vSpacing, bgSheet, bgTile])
					value(v);
				true;
			case SPACER(w, h):
				value(w);
				value(h);
				true;
			case MASK(w, h):
				value(w);
				value(h);
				true;
			case BITMAP(tileSource, _, _):
				switch tileSource {
					case TSGenerated(ShaderGround(_, w, h, _)) if (shaderSetInPlace):
						// its size makes the tile again; its shader's values are set in place
						value(w);
						value(h);
					default:
						tile(tileSource);
				}
				true;
			case TEXT(t) | RICHTEXT(t):
				NodeValueTools.textValues(t, value, tile);
				true;
			case NINEPATCH(sheet, tilename, width, height, _, index, fps):
				value(sheet);
				value(tilename);
				value(width);
				value(height);
				value(index);
				value(fps);
				true;
			case GRAPHICS(elements):
				for (item in elements) {
					coordinates(item.pos, refs);
					graphicsElement(item.element, refs);
					graphicsEdge(item.edge, refs);
				}
				true;
			case PIXELS(shapes):
				pixels(shapes, refs);
				true;
			case PARTICLES(particles):
				NodeValueTools.particlesValues(particles, value, tile);
				true;
			case REPEAT(_, repeatType):
				iterator(repeatType, refs);
				true;
			case REPEAT2D(_, _, repeatTypeX, repeatTypeY):
				iterator(repeatTypeX, refs);
				iterator(repeatTypeY, refs);
				true;
			case STATIC_REF(_, programmableRef, parameters) | DYNAMIC_REF(_, programmableRef, parameters):
				// Keys are the target's param names; the values carry this programmable's refs
				value(programmableRef);
				for (v in parameters)
					value(v);
				true;
			case INTERACTIVE(width, height, id, _, metadata):
				value(width);
				value(height);
				value(id);
				if (metadata != null)
					for (entry in metadata) {
						value(entry.key);
						value(entry.value);
					}
				true;
			case STATEANIM(filename, initialState, selector, seek):
				value(filename);
				value(initialState);
				if (selector != null)
					for (v in selector)
						value(v);
				if (seek != null)
					value(StateAnimSeekTools.value(seek));
				true;
			case STATEANIM_CONSTRUCT(initialState, construct, _):
				value(initialState);
				if (construct != null)
					for (c in construct)
						switch c {
							case IndexedSheet(_, animName, fps, _, _):
								value(animName);
								value(fps);
						}
				true;
			case PLACEHOLDER(type, source):
				switch type {
					case PHTileSource(ts): tile(ts);
					case PHError | PHNothing:
				}
				switch source {
					case PRSCallback(n) | PRSBuilderParameterSource(n):
						value(n);
					case PRSCallbackWithIndex(n, index):
						value(n);
						value(index);
				}
				true;
			case TILEMAP_FILL(_, _, terrain, cols, rows):
				value(terrain);
				value(cols);
				value(rows);
				true;
			case VIEW3D(def):
				for (v in [def.scene, def.width, def.height, def.speed, def.clear])
					value(v);
				true;
			case MODEL3D(def):
				for (v in Model3DTools.values(def))
					value(v);
				true;
			case FINAL_VAR(_, v):
				// What uses the @final uses its params: the alias is not defined yet where its body
				// was never built (a @switch arm or a deferred conditional shown later)
				value(v);
				true;
			case SWITCH(paramName, arms):
				addName(paramName, refs);
				for (arm in arms) {
					if (arm.pattern != null) condition(arm.pattern, refs);
					subtree(arm.children, refs, shaders, boundInputs);
				}
				true;
			case EXTENSION(_, args, _):
				for (arg in args)
					if (boundInputs == null || !boundInputs.contains(arg))
						extArgument(arg, refs);
				true;
			case POINT | LAYERS | APPLY | TILEGROUP | SLOT(_, _) | SLOT_CONTENT | TILEMAP_REF(_, _):
				// Nothing written in the payload (an apply's values are its node's, a slot's params its own)
				true;
			case PROGRAMMABLE(_, _, _) | RELATIVE_LAYOUTS(_) | PATHS(_) | ANIMATED_PATH(_) | CURVES(_) | PALETTE(_) | CURSORS(_) | SOUNDS(_)
				| MIX(_) | MUSIC(_) | AUTOTILE(_) | TILESET(_) | TILEMAP(_) | ATLAS2(_) | DATA(_) | PROGRAMMABLE3D(_) | BLOCK3D(_, _) | PARTICLES3D(_):
				// Root blocks: never built as an element of a programmable
				true;
		}
		coordinates(node.pos, refs);
		// Extended property refs
		value(node.scale);
		value(node.scaleY);
		value(node.rotation);
		value(node.alpha);
		value(node.tint);
		if (node.filter != null && !shaderSetInPlace) filter(node.filter, refs);
		final flowProps = node.flowProperties;
		if (flowProps != null) {
			value(flowProps.offsetX);
			value(flowProps.offsetY);
		}
		final settings = node.settings;
		if (settings != null)
			for (s in settings)
				value(s.value);
		if (node.children != null) {
			final childConditions = withConditions && followConditions(node);
			for (child in node.children)
				walk(child, refs, childConditions, shaders, boundInputs);
		}
	}
}
