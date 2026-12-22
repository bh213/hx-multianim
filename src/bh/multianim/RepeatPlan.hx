package bh.multianim;

import bh.multianim.MultiAnimParser;

/** T is an integer at runtime, a possible constant when folding, or generated code. */
typedef RepeatAxis<T> = {
	final count:T;
	final start:T;
	final step:T;
	final dx:T;
	final dy:T;
}

/** One repeat operation, with its rebuild inputs separated from the scalar
 *  values that can be compared before replacing its children. */
@:nullSafety
class RepeatPlan {
	public final triggers:Array<String>;
	public final forced:Array<String>;

	function new(scalars:Array<String>, forced:Array<String>) {
		this.forced = forced;
		triggers = scalars.copy();
		for (name in forced)
			if (!triggers.contains(name)) triggers.push(name);
	}

	/** For code generation, which emits every such body as a runtime rebuild. `refs` resolves the
	 *  names in the scope being generated, so nothing is kept. */
	public static function generated(node:Node, refs:ParamRefs):RepeatPlan {
		final names = collect(node, refs);
		return new RepeatPlan(names.inputs, names.contents);
	}

	/**
	 * For a live build: `live` resolves names in the enclosing context. A fixed iterator
	 * with no changing gates can let its children track their own updates.
	 */
	public static function built(node:Node, live:Array<String> -> Array<String>):RepeatPlan {
		final names = namesOf(node);
		final scalars = live(names.inputs);
		// A parameter may affect both an iterator and its body. Even if the
		// count and offsets did not change, its uses in the body still matter.
		final rebuild = scalars.length != 0 || live(names.gates).length != 0;
		return new RepeatPlan(scalars, rebuild ? live(names.contents) : []);
	}

	/** The names as parsed, walked once per parsed repeat and not to be changed. */
	static function namesOf(node:Node):RepeatNames {
		final cached = node.cachedRepeatNames;
		if (cached != null) return cached;
		final names = collect(node, ParamRefs.raw);
		node.cachedRepeatNames = names;
		return names;
	}

	static function collect(node:Node, refs:ParamRefs):RepeatNames {
		final inputs:Array<String> = [];
		final contents:Array<String> = [];
		function axis(type:RepeatType) {
			// A new array or frame selector can give different items at the same length.
			switch type {
				case StepIterator(_, _, _) | RangeIterator(_, _, _): refs.iterator(type, inputs);
				case ArrayIterator(_, _) | StateAnimIterator(_, _, _, _): refs.iterator(type, contents);
				case LayoutIterator(_) | TilesIterator(_, _, _, _):
			}
		}
		switch node.type {
			case REPEAT(_, type): axis(type);
			case REPEAT2D(_, _, x, y): axis(x); axis(y);
			default: throw new BuilderError("expected a repeat", node);
		}
		final gates = contents.copy();
		for (child in node.children) refs.conditions(child, gates);
		refs.subtree(node.children, contents);
		return {inputs: inputs, gates: gates, contents: contents};
	}

	public static function rangeCount(start:Int, end:Int, step:Int, ?node:Node):Int {
		if (step == 0) throw new BuilderError("range step must not be 0", node);
		return Math.ceil((end - start) / step);
	}

	/** Lower a numeric iterator once, preserving the evaluation order of its operands.
	 *  Generic: HashLink boxes every value of a plain type parameter. Not in a macro, whose
	 *  interpreter does not find a copy made after it loaded the class. */
	#if !macro @:generic #end public static function axis<T>(type:RepeatType, zero:T, one:T, resolve:ReferenceableValue -> T, range:(T, T, T) -> T):RepeatAxis<T> {
		return switch type {
			case StepIterator(x, y, repeats):
				final count = resolve(repeats);
				final dx = x == null ? zero : resolve(x);
				final dy = y == null ? zero : resolve(y);
				{count: count, start: zero, step: one, dx: dx, dy: dy};
			case RangeIterator(from, to, increment):
				final start = resolve(from);
				final end = resolve(to);
				final step = resolve(increment);
				{count: range(start, end, step), start: start, step: step, dx: zero, dy: zero};
			default: throw new BuilderError("expected a step or range iterator");
		}
	}
}
