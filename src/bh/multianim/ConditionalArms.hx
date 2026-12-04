package bh.multianim;

import bh.multianim.MultiAnimParser.Node;
import bh.multianim.MultiAnimParser.ConditionalValues;

/** Which nodes of a programmable are never shown together. Shared by the builder (at build time)
 *  and the codegen macro: no Heaps, parse tree only. */
class ConditionalArms {
	/** True when `a` and `b` sit in different arms of one @()/@else/@default chain (themselves or
	 *  through an ancestor), or under two sibling `@()` that test one parameter for values that
	 *  cannot both hold (`@(state=>waiting)`, `@(state=>flying)`): only one of them is ever shown,
	 *  so they may share an explicit `#name` — the shown arm's registration answers. Two other
	 *  `@()` are not exclusive (both may hold); an `@else` follows the `@()`/`@else` arms before it,
	 *  a `@default` every arm since the chain began. */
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
				return switch last.conditionals {
					case ConditionalElse(_):
						if (first.conditionals.match(NoConditional | ConditionalDefault)) false else {
							var ok = true;
							for (k in i + 1...j)
								if (!siblings[k].conditionals.match(ConditionalElse(_))) {
									ok = false;
									break;
								}
							ok;
						}
					case ConditionalDefault:
						var ok = true;
						for (k in i...j)
							if (!siblings[k].conditionals.match(Conditional(_, _) | ConditionalElse(_))) {
								ok = false;
								break;
							}
						ok;
					// two separate @() (each all of its tests): exclusive when they cannot both hold
					case Conditional(lastValues, false):
						switch first.conditionals {
							case Conditional(firstValues, false): disjoint(firstValues, lastValues);
							default: false;
						}
					default: false;
				};
			}
			x = p;
		}
		return false;
	}

	/** True when some parameter is tested for equality in both, with no value in common: the two
	 *  cannot both hold. Any other test (a range, a comparison, `!=`, a flag) may hold with anything. */
	static function disjoint(a:Map<String, ConditionalValues>, b:Map<String, ConditionalValues>):Bool {
		for (key => va in a) {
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
