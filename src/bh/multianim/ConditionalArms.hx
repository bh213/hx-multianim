package bh.multianim;

import bh.multianim.MultiAnimParser.Node;
import bh.multianim.MultiAnimParser.ConditionalValues;
import bh.multianim.MultiAnimParser.NodeConditionalValues;
import bh.multianim.MultiAnimParser.ParametersDefinitions;

/** Which nodes of a programmable are never shown together. Shared by the builder (at build time)
 *  and the codegen macro: no Heaps, parse tree only. */
class ConditionalArms {
	/** True when `a` and `b` sit in different arms of one @()/@else/@default chain (themselves or
	 *  through an ancestor), or under two sibling `@()` that test one parameter for values that
	 *  cannot both hold (`@(state=>waiting)`, `@(state=>flying)`): only one of them is ever shown,
	 *  so they may share an explicit `#name` — the shown arm's registration answers. Two other
	 *  `@()` are not exclusive (both may hold); an `@else` follows the `@()`/`@else` arms before it,
	 *  a `@default` every arm since the chain began. A test on a loop variable makes no arms
	 *  exclusive: each iteration of the repeat may show another. */
	public static function exclusive(a:Null<Node>, b:Null<Node>):Bool {
		if (a == null || b == null || a == b) return false;
		var x:Node = a;
		while (x.parent != null) {
			final p = x.parent;
			// the child of p that is b or holds b
			var y:Null<Node> = b;
			while (y != null && y.parent != p)
				y = y.parent;
			if (y != null) {
				if (y == x) return false; // b is under a: nested, not exclusive
				final siblings = p.children;
				var i = siblings.indexOf(x);
				var j = siblings.indexOf(y);
				if (i < 0 || j < 0) return false;
				if (i > j) {
					final t = i;
					i = j;
					j = t;
				}
				final first = siblings[i];
				final last = siblings[j];
				// An arm that tests a loop variable (a key that is no parameter) is shown in some
				// iterations of its repeat and another arm in others: together, whatever the chain says
				final params = parametersAt(p);
				return switch last.conditionals {
					case ConditionalElse(_):
						if (first.conditionals.match(NoConditional | ConditionalDefault)) false else {
							var ok = true;
							for (k in i + 1...j)
								if (!siblings[k].conditionals.match(ConditionalElse(_))) {
									ok = false;
									break;
								}
							// the @else follows its chain back to the @() that opens it
							var head = i;
							while (head > 0 && siblings[head].conditionals.match(ConditionalElse(_)))
								head--;
							ok && !testsLoopVariable(siblings, head, j, params);
						}
					case ConditionalDefault:
						var ok = true;
						for (k in i...j)
							if (!siblings[k].conditionals.match(Conditional(_, _) | ConditionalElse(_))) {
								ok = false;
								break;
							}
						// the @default follows every conditional sibling since the run began
						var head = i;
						while (head > 0 && siblings[head - 1].conditionals.match(Conditional(_, _) | ConditionalElse(_)))
							head--;
						ok && !testsLoopVariable(siblings, head, j, params);
					// two separate @() (each all of its tests): exclusive when they cannot both hold
					case Conditional(lastValues, false):
						switch first.conditionals {
							case Conditional(firstValues, false): disjoint(firstValues, lastValues, params);
							default: false;
						}
					default: false;
				};
			}
			x = p;
		}
		return false;
	}

	/** As `exclusive`, for two lines of a flat list (a 3D block's, each with the condition written
	 *  before it): true when no more than one of the lines at `a` and `b` ever holds. There are no
	 *  loop variables there. */
	public static function exclusiveLines(lines:Array<NodeConditionalValues>, a:Int, b:Int, params:Null<ParametersDefinitions>):Bool {
		if (a == b) return false;
		final i = a < b ? a : b;
		final j = a < b ? b : a;
		return switch lines[j] {
			case ConditionalElse(_):
				if (lines[i].match(NoConditional | ConditionalDefault)) false else {
					var ok = true;
					for (k in i + 1...j)
						if (!lines[k].match(ConditionalElse(_))) {
							ok = false;
							break;
						}
					ok;
				}
			case ConditionalDefault:
				var ok = true;
				for (k in i...j)
					if (!lines[k].match(Conditional(_, _) | ConditionalElse(_))) {
						ok = false;
						break;
					}
				ok;
			case Conditional(lastValues, false):
				switch lines[i] {
					case Conditional(firstValues, false): disjoint(firstValues, lastValues, params);
					default: false;
				}
			default: false;
		};
	}

	/** True when a conditional among `siblings[from..to]` tests a loop variable: a key that is not
	 *  one of `params` (conditional keys are parameters or loop variables; a `@final` is refused). */
	static function testsLoopVariable(siblings:Array<Node>, from:Int, to:Int, params:Null<ParametersDefinitions>):Bool {
		for (k in from...to + 1) {
			switch siblings[k].conditionals {
				case Conditional(values, _) | ConditionalElse(values):
					if (values != null)
						for (key in values.keys())
							if (!isParameter(key, params))
								return true;
				default:
			}
		}
		return false;
	}

	static inline function isParameter(key:String, params:Null<ParametersDefinitions>):Bool {
		return params != null && params.exists(key);
	}

	/** The parameters of the programmable, or the parameterized slot, `node` is in or is. */
	static function parametersAt(node:Node):Null<ParametersDefinitions> {
		var n:Null<Node> = node;
		while (n != null) {
			switch n.type {
				case PROGRAMMABLE(_, defs, _):
					return defs;
				case SLOT(defs, _) if (defs != null):
					return defs;
				default:
			}
			n = n.parent;
		}
		return null;
	}

	/** True when some parameter (one of `params`) is tested for equality in both, with no value in
	 *  common: the two cannot both hold. Any other test (a range, a comparison, `!=`, a flag) may hold
	 *  with anything, and a loop variable has another value in another iteration. */
	static function disjoint(a:Map<String, ConditionalValues>, b:Map<String, ConditionalValues>, params:Null<ParametersDefinitions>):Bool {
		for (key => va in a) {
			if (!isParameter(key, params))
				continue;
			final vb = b.get(key);
			if (vb == null)
				continue;
			final sa = valuesOf(va);
			final sb = valuesOf(vb);
			if (sa == null || sb == null)
				continue;
			var overlap = false;
			for (v in sa)
				if (sb.contains(v)) {
					overlap = true;
					break;
				}
			if (!overlap)
				return true;
		}
		return false;
	}

	/** The values an equality test lets through, as text (an enum's by name; one parameter's tests
	 *  are all of one form, as the parser makes them by its type), or null for any other test. */
	static function valuesOf(cv:ConditionalValues):Null<Array<String>> {
		return switch cv {
			case CoEnums(a): a;
			case CoIndex(_, v): [v];
			case CoStringValue(s): [s];
			case CoValue(n): [Std.string(n)];
			case CoAnyOf(values):
				final all:Array<String> = [];
				for (v in values) {
					final s = valuesOf(v);
					if (s == null)
						return null;
					for (x in s)
						all.push(x);
				}
				all;
			default: null;
		};
	}
}
