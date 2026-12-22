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

	/**
	 * For a live build, resolve names in the enclosing context. A fixed iterator
	 * with no changing gates can let its children track their own updates.
	 * Codegen calls this only for bodies it emits as runtime rebuilds.
	 */
	public function new(node:Node, refs:ParamRefs, ?live:Array<String> -> Array<String>) {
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
		final scalars = live == null ? inputs : live(inputs);
		var rebuild = true;
		if (live != null && scalars.length == 0) {
			for (child in node.children) refs.conditions(child, contents);
			rebuild = live(contents).length != 0;
		}
		// A parameter may affect both an iterator and its body. Even if the
		// count and offsets did not change, its uses in the body still matter.
		if (rebuild) refs.subtree(node.children, contents);
		forced = live == null ? contents : (rebuild ? live(contents) : []);
		triggers = scalars;
		for (name in forced)
			if (!triggers.contains(name)) triggers.push(name);
	}

	public static function rangeCount(start:Int, end:Int, step:Int, ?node:Node):Int {
		if (step == 0) throw new BuilderError("range step must not be 0", node);
		return Math.ceil((end - start) / step);
	}

	/** Lower a numeric iterator once, preserving the evaluation order of its operands.
	 *  Generic: HashLink boxes every value of a plain type parameter. */
	@:generic public static function axis<T>(type:RepeatType, zero:T, one:T, resolve:ReferenceableValue -> T, range:(T, T, T) -> T):RepeatAxis<T> {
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
