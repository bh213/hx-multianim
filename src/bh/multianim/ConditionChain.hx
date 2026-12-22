package bh.multianim;

import bh.multianim.MultiAnimParser;

#if macro
private typedef Predicate = haxe.macro.Expr;
#else
private typedef Predicate = Bool;
#end

/**
 * Lower the siblings in order. An @else belongs to the most recent @(),
 * while @default considers all chains since the last break. The macro builds
 * boolean expressions with the same short-circuit order as the live builder.
 */
@:nullSafety
class ConditionChain {
	final test:(Map<String, ConditionalValues>, Bool) -> Predicate;
	var previous:Predicate;
	var any:Predicate;

	public function new(test:(Map<String, ConditionalValues>, Bool) -> Predicate) {
		this.test = test;
		reset();
	}

	/** Start over, as before the first of a run of siblings. */
	public inline function reset():Void {
		previous = literal(false);
		any = previous;
	}

	#if !macro
	/** What the siblings so far decided. A walk that goes into a child's own siblings keeps it and
	 *  resumes from it, so one chain serves the whole tree with nothing made per container. */
	public inline function mark():Int {
		return (previous ? 1 : 0) | (any ? 2 : 0);
	}

	public inline function resume(mark:Int):Void {
		previous = mark & 1 != 0;
		any = mark & 2 != 0;
	}
	#end

	public function next(guard:NodeConditionalValues):Predicate {
		return switch guard {
			case Conditional(values, anyMode):
				previous = test(values, anyMode);
				any = either(any, previous);
				previous;
			case ConditionalElse(values):
				// Do not even resolve an out-of-scope value in a losing arm.
				#if !macro
				if (previous) return false;
				#end
				final matches = values == null ? literal(true) : test(values, false);
				final take = afterMiss(previous, matches);
				previous = either(previous, matches);
				any = either(any, take);
				take;
			case ConditionalDefault:
				final take = afterMiss(any, literal(true));
				reset();
				take;
			case NoConditional:
				reset();
				literal(true);
		}
	}

	public static inline function lower(n:Float, bound:Float, exclusive:Bool):Bool {
		return exclusive ? n > bound : n >= bound;
	}

	public static inline function upper(n:Float, bound:Float, exclusive:Bool):Bool {
		return exclusive ? n < bound : n <= bound;
	}

	static inline function literal(value:Bool):Predicate {
		#if macro
		return macro $v{value};
		#else
		return value;
		#end
	}

	static inline function either(a:Predicate, b:Predicate):Predicate {
		#if macro
		return macro ($a || $b);
		#else
		return a || b;
		#end
	}

	static inline function afterMiss(prior:Predicate, current:Predicate):Predicate {
		#if macro
		return macro (!$prior && $current);
		#else
		return !prior && current;
		#end
	}
}
