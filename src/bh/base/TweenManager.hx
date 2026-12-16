package bh.base;

import bh.multianim.MultiAnimParser.EasingType;

using bh.base.TweenUtils;

enum TweenProperty {
	Alpha(to:Float);
	X(to:Float);
	Y(to:Float);
	ScaleX(to:Float);
	ScaleY(to:Float);
	Scale(to:Float);
	Rotation(to:Float);
	Custom(getter:Void -> Float, setter:Float -> Void, to:Float);
}

/**
	What of a 3D thing a tween moves (`TweenManager.tween3D`): a place, a turn, a size, a shader's
	input, a parameter. Angles are degrees, as every 3D angle in `.manim` is (a 2D `Rotation` is
	radians, as `h2d.Object.rotation` is). The names are not `TweenProperty`'s, so both can be written
	in one file.
**/
enum Tween3DProperty {
	PlaceX(to:Float);
	PlaceY(to:Float);
	PlaceZ(to:Float);
	/** Round z, as a scene's `turn:` is. From the angle the thing has, read between -180 and 180. */
	Turn(to:Float);
	TurnX(to:Float);
	TurnY(to:Float);
	/** Its size in every direction. */
	Size(to:Float);
	SizeX(to:Float);
	SizeY(to:Float);
	SizeZ(to:Float);
	/** A number a `shader` line of a `Programmable3D` takes, by the shader's name and the input's:
	 *  `ShaderInput("flash", "amount", 1)`. What the line says is back when the thing is read again. */
	ShaderInput(shader:String, input:String, to:Float);
	/** A number parameter of a `Programmable3D`, set every frame: everything the block makes of it follows. */
	Parameter(name:String, to:Float);
	Custom3D(getter:Void -> Float, setter:Float -> Void, to:Float);
}

enum SlideDirection {
	Left;
	Right;
	Up;
	Down;
}

private enum TweenPropertyKind {
	KAlpha;
	KX;
	KY;
	KScaleX;
	KScaleY;
	KRotation;
	KCustom(getter:Void -> Float, setter:Float -> Void);
	// a 3D thing's (Tween.target3D)
	K3X;
	K3Y;
	K3Z;
	K3TurnX;
	K3TurnY;
	K3TurnZ;
	K3ScaleX;
	K3ScaleY;
	K3ScaleZ;
	K3Shader(shader:String, input:String);
	K3Parameter(name:String);
}

// Public so tests can read `TweenPropertyEntry.creationCount`. Otherwise still an
// implementation detail of the Tween class — fields are not consumed externally.
class TweenPropertyEntry {
	// Allocation watchdog for tests. Gated behind MULTIANIM_ALLOC_TRACK so the
	// per-construction increment vanishes from production builds. With pooling,
	// `creationCount` only grows when the free-list is empty (initial fill or
	// burst beyond the high-water mark); steady-state UI churn produces 0.
	#if MULTIANIM_ALLOC_TRACK
	public static var creationCount:Int = 0;
	#end

	static var _pool:Array<TweenPropertyEntry> = [];

	public var kind:TweenPropertyKind;
	public var from:Float;
	public var to:Float;

	function new(kind:TweenPropertyKind, to:Float) {
		this.kind = kind;
		this.to = to;
		this.from = 0.0;
		#if MULTIANIM_ALLOC_TRACK
		creationCount++;
		#end
	}

	public static inline function acquire(kind:TweenPropertyKind, to:Float):TweenPropertyEntry {
		// pop() is Null<T>; narrow via explicit check rather than relying on length.
		var e = _pool.pop();
		if (e != null) {
			e.kind = kind;
			e.to = to;
			e.from = 0.0;
			return e;
		}
		return new TweenPropertyEntry(kind, to);
	}

	public static inline function release(entry:TweenPropertyEntry):Void {
		// KCustom holds two closures that may capture game state — reset to a
		// closure-free variant so released entries don't pin objects in memory.
		entry.kind = KAlpha;
		entry.from = 0.0;
		entry.to = 0.0;
		_pool.push(entry);
	}
}

private enum TweenHandle {
	HTween(tween:Tween);
	HSequence(seq:TweenSequence);
	HGroup(group:TweenGroup);
}

@:nullSafety
class Tween {
	// Allocation watchdog for tests. Gated behind MULTIANIM_ALLOC_TRACK so the
	// per-construction increment vanishes from production builds. With pooling,
	// `creationCount` only grows when the free-list is empty (initial fill or
	// burst beyond the high-water mark); steady-state UI churn produces 0.
	#if MULTIANIM_ALLOC_TRACK
	public static var creationCount:Int = 0;
	#end

	static var _pool:Array<Tween> = [];

	public var target(default, null):h2d.Object;
	/** The 3D thing a tween made by `tween3D` moves (its `target` is then a 2D object that is nowhere);
	    null for a 2D tween. */
	public var target3D(default, null):Null<h3d.scene.Object> = null;
	/** A curve of the file in place of the easing (`builder.getCurve("name")`): its value at the
	    tween's time, 0 to 1, is how far the tween is. Null, as given: the easing. */
	public var curve:Null<bh.paths.Curve.ICurve> = null;
	public var duration(default, null):Float;
	public var elapsed(default, null):Float = 0.0;
	public var onComplete:Null<Void -> Void> = null;
	public var cancelled(default, null):Bool = false;
	/** It reached its end: a step finished it, or `finish()`. A zero-duration tween is complete
	    after its first step, though its `elapsed` never passes its `duration`. */
	public var completed(default, null):Bool = false;
	/** Changes every time this instance goes back to the pool. A finished or cancelled Tween is
	    reused for a later tween(), so code that keeps a Tween past its end records `generation`
	    when it starts it and only touches it (cancel/finish) while the two still match. */
	public var generation(default, null):Int = 0;
	/** Guards against double-release into the shared pool. A completion callback
	    that runs clear() recycles the still-completing handle, then control
	    returns to update() which recycles it again — without this flag the same
	    instance lands in _pool twice and two later acquire() calls alias it. */
	@:allow(bh.base.TweenManager)
	var pooled:Bool = false;

	var easing:Null<EasingType>;
	var entries:Array<TweenPropertyEntry>;
	var initialized:Bool = false;
	/** A 3D thing's turn round x, y and z as the tween has it, radians: one is tweened, the others kept. */
	var euler:Null<h3d.Vector> = null;
	static var nowhere:Null<h2d.Object> = null;
	/** When true, the first step() discards its dt to avoid a large initial
	    jump after expensive frame operations (e.g. adding scene roots). */
	public var skipFirstDt:Bool = false;
	/** When true, TweenManager.update() removes target from its parent after
	    onComplete fires. Set by fadeOut(removeOnComplete=true) in lieu of a
	    per-call `() -> target.remove()` closure. Skipped on cancellation, so
	    behavior matches the prior closure-on-onComplete path exactly. */
	public var removeTargetOnComplete:Bool = false;

	public function new(target:h2d.Object, duration:Float, properties:Array<TweenProperty>, ?easing:EasingType) {
		this.target = target;
		this.duration = duration;
		this.easing = easing;
		this.entries = [];
		#if MULTIANIM_ALLOC_TRACK
		creationCount++;
		#end
		loadProperties(properties);
	}

	public static inline function acquire(target:h2d.Object, duration:Float, properties:Array<TweenProperty>,
			?easing:EasingType):Tween {
		var t = _pool.pop();
		if (t != null) {
			t.target = target;
			t.duration = duration;
			t.easing = easing;
			t.elapsed = 0.0;
			t.onComplete = null;
			t.cancelled = false;
			t.completed = false;
			t.initialized = false;
			t.skipFirstDt = false;
			t.removeTargetOnComplete = false;
			t.pooled = false;
			t.target3D = null;
			t.curve = null;
			t.loadProperties(properties);
			return t;
		}
		return new Tween(target, duration, properties, easing);
	}

	/** A tween on a 3D thing, not started. */
	public static function acquire3D(target:h3d.scene.Object, duration:Float, properties:Array<Tween3DProperty>, ?easing:EasingType):Tween {
		var holder = nowhere;
		if (holder == null) {
			holder = new h2d.Object();
			nowhere = holder;
		}
		final t = acquire(holder, duration, [], easing);
		t.target3D = target;
		for (prop in properties) {
			switch prop {
				case PlaceX(to): t.entries.push(TweenPropertyEntry.acquire(K3X, to));
				case PlaceY(to): t.entries.push(TweenPropertyEntry.acquire(K3Y, to));
				case PlaceZ(to): t.entries.push(TweenPropertyEntry.acquire(K3Z, to));
				case Turn(to): t.entries.push(TweenPropertyEntry.acquire(K3TurnZ, to));
				case TurnX(to): t.entries.push(TweenPropertyEntry.acquire(K3TurnX, to));
				case TurnY(to): t.entries.push(TweenPropertyEntry.acquire(K3TurnY, to));
				case Size(to):
					t.entries.push(TweenPropertyEntry.acquire(K3ScaleX, to));
					t.entries.push(TweenPropertyEntry.acquire(K3ScaleY, to));
					t.entries.push(TweenPropertyEntry.acquire(K3ScaleZ, to));
				case SizeX(to): t.entries.push(TweenPropertyEntry.acquire(K3ScaleX, to));
				case SizeY(to): t.entries.push(TweenPropertyEntry.acquire(K3ScaleY, to));
				case SizeZ(to): t.entries.push(TweenPropertyEntry.acquire(K3ScaleZ, to));
				case ShaderInput(shader, input, to):
					thing3D(target, "ShaderInput");
					t.entries.push(TweenPropertyEntry.acquire(K3Shader(shader, input), to));
				case Parameter(name, to):
					thing3D(target, "Parameter");
					t.entries.push(TweenPropertyEntry.acquire(K3Parameter(name), to));
				case Custom3D(getter, setter, to): t.entries.push(TweenPropertyEntry.acquire(KCustom(getter, setter), to));
			}
		}
		return t;
	}

	static function thing3D(target:Null<h3d.scene.Object>, what:String):bh.multianim.Programmable3D {
		final thing:Null<bh.multianim.Programmable3D> = target != null ? Std.downcast((target : h3d.scene.Object), bh.multianim.Programmable3D) : null;
		if (thing == null)
			throw 'tween3D: $what is a Programmable3D\'s, and the target is not one';
		return thing;
	}

	/** Release a tween to the shared pool. Recycles owned entries internally
	    so callers only need release(). External references are typically nulled
	    by the time release runs (manager calls this after onComplete fires —
	    helpers like UIPanelHelper null their tracked tween in onComplete). */
	public static inline function release(tween:Tween):Void {
		// Idempotent: a reentrant clear() from a completion callback can release
		// the still-completing tween before update()'s own cleanup releases it.
		if (tween.pooled)
			return;
		tween.pooled = true;
		tween.generation++;
		tween.recycleEntries();
		// Drop callback so a pooled instance does not pin closure-captured state.
		tween.onComplete = null;
		tween.target3D = null;
		tween.curve = null;
		// `target` intentionally not nulled — type is non-nullable, pool depth
		// stays small in practice (typically 1-3 instances under steady churn),
		// and each pooled instance pins exactly one h2d.Object reference.
		_pool.push(tween);
	}

	inline function loadProperties(properties:Array<TweenProperty>):Void {
		for (prop in properties) {
			switch prop {
				case Alpha(to):
					entries.push(TweenPropertyEntry.acquire(KAlpha, to));
				case X(to):
					entries.push(TweenPropertyEntry.acquire(KX, to));
				case Y(to):
					entries.push(TweenPropertyEntry.acquire(KY, to));
				case ScaleX(to):
					entries.push(TweenPropertyEntry.acquire(KScaleX, to));
				case ScaleY(to):
					entries.push(TweenPropertyEntry.acquire(KScaleY, to));
				case Scale(to):
					entries.push(TweenPropertyEntry.acquire(KScaleX, to));
					entries.push(TweenPropertyEntry.acquire(KScaleY, to));
				case Rotation(to):
					entries.push(TweenPropertyEntry.acquire(KRotation, to));
				case Custom(getter, setter, to):
					entries.push(TweenPropertyEntry.acquire(KCustom(getter, setter), to));
			}
		}
	}

	/** Return all entries to the shared pool. Idempotent — safe to call twice. */
	public function recycleEntries():Void {
		for (entry in entries) {
			TweenPropertyEntry.release(entry);
		}
		// Empty in place rather than reallocating; subsequent step() calls will
		// see no entries and become no-ops, matching cancelled-tween semantics.
		entries.resize(0);
	}

	public function setOnComplete(cb:Void -> Void):Tween {
		this.onComplete = cb;
		return this;
	}

	/** Eases the tween by a curve of the file in place of its easing (null: the easing again). */
	public function setCurve(curve:Null<bh.paths.Curve.ICurve>):Tween {
		this.curve = curve;
		return this;
	}

	public function cancel():Void {
		cancelled = true;
	}

	/** Cancel `t` only while it is still the tween that had `generation` — a kept reference to a
	    tween that has since finished (or been cancelled elsewhere) and gone back to the pool is
	    left alone, instead of cancelling whatever animation now reuses the instance. */
	public static function cancelIfCurrent(t:Null<Tween>, generation:Int):Void {
		if (t != null && t.generation == generation)
			t.cancel();
	}

	/** Fire onComplete and apply removeTargetOnComplete in that order. Called at
	    every per-tween completion site (HTween arm, sequence step/finish, group
	    step/finish) so the flag is honored uniformly whether the tween runs bare
	    or wrapped in a sequence/group. Not invoked on cancel — matches the prior
	    closure-on-onComplete behavior. */
	public function runCompletionHooks():Void {
		var cb = onComplete;
		if (cb != null)
			cb();
		if (removeTargetOnComplete) {
			final thing = target3D;
			if (thing != null)
				thing.remove();
			else
				target.remove();
		}
	}

	/** Captures current property values as "from". Called when the tween starts running. */
	public function init():Void {
		if (initialized)
			return;
		initialized = true;
		final thing = target3D;
		if (thing != null) {
			// its turn as three angles, read once: the ones not tweened stay as they are
			for (entry in entries) {
				switch entry.kind {
					case K3TurnX | K3TurnY | K3TurnZ:
						euler = thing.getRotationQuat().toEuler();
						break;
					default:
				}
			}
		}
		for (entry in entries) {
			entry.from = getPropertyValue(entry.kind);
		}
	}

	/** Advance the tween by dt. Returns true when the tween is complete. */
	public function step(dt:Float):Bool {
		if (cancelled)
			return true;
		if (!initialized)
			init();

		// Zero (or negative) duration is a "skip" intent — snap to the final
		// state and complete immediately. Without this, elapsed/duration is
		// 0/0=NaN (or Infinity for dt>0), clamp is not NaN-aware, and lerp
		// propagates NaN into target.alpha/x/y/scale/rotation.
		if (duration <= 0) {
			for (entry in entries) {
				setPropertyValue(entry.kind, entry.to);
			}
			elapsed = duration;
			completed = true;
			return true;
		}

		// When skipFirstDt is set, discard the first step's dt to avoid a
		// large initial jump (e.g. the frame that added new scene roots may
		// have caused a render spike).
		if (skipFirstDt) {
			skipFirstDt = false;
			return false;
		}

		elapsed += dt;
		var t = FloatTools.clamp(elapsed / duration, 0.0, 1.0);
		// Inline dispatch in lieu of an `easingFn:Float -> Float` closure that
		// previously had to be allocated per Tween (one of the per-call allocs
		// we're explicitly here to remove). Linear shortcut keeps the no-easing
		// path branch-free.
		final e = easing;
		final c = curve;
		var easedT = c != null ? c.getValue(t) : e == null ? t : FloatTools.applyEasing(e, t);

		for (entry in entries) {
			var value = FloatTools.lerp(easedT, entry.from, entry.to);
			setPropertyValue(entry.kind, value);
		}

		if (elapsed >= duration)
			completed = true;
		return completed;
	}

	/** Jump to the final state immediately. */
	public function finish():Void {
		if (!initialized)
			init();
		for (entry in entries) {
			setPropertyValue(entry.kind, entry.to);
		}
		elapsed = duration;
		completed = true;
	}

	function getPropertyValue(kind:TweenPropertyKind):Float {
		return switch kind {
			case KAlpha: target.alpha;
			case KX: target.x;
			case KY: target.y;
			case KScaleX: target.scaleX;
			case KScaleY: target.scaleY;
			case KRotation: target.rotation;
			case KCustom(getter, _): getter();
			default: getValue3D(kind);
		};
	}

	function getValue3D(kind:TweenPropertyKind):Float {
		final thing = target3D;
		if (thing == null)
			return 0.;
		final turn = euler;
		return switch kind {
			case K3X: thing.x;
			case K3Y: thing.y;
			case K3Z: thing.z;
			case K3TurnX: turn != null ? hxd.Math.radToDeg(turn.x) : 0.;
			case K3TurnY: turn != null ? hxd.Math.radToDeg(turn.y) : 0.;
			case K3TurnZ: turn != null ? hxd.Math.radToDeg(turn.z) : 0.;
			case K3ScaleX: thing.scaleX;
			case K3ScaleY: thing.scaleY;
			case K3ScaleZ: thing.scaleZ;
			case K3Shader(shader, input): thing3D(thing, "ShaderInput").shaderInput(shader, input);
			case K3Parameter(name): thing3D(thing, "Parameter").parameterNumber(name);
			default: 0.;
		};
	}

	function setValue3D(kind:TweenPropertyKind, value:Float):Void {
		final thing = target3D;
		if (thing == null)
			return;
		final turn = euler;
		switch kind {
			case K3X:
				thing.x = value;
			case K3Y:
				thing.y = value;
			case K3Z:
				thing.z = value;
			case K3TurnX | K3TurnY | K3TurnZ:
				if (turn != null) {
					final angle = hxd.Math.degToRad(value);
					switch kind {
						case K3TurnX: turn.x = angle;
						case K3TurnY: turn.y = angle;
						default: turn.z = angle;
					}
					thing.setRotation(turn.x, turn.y, turn.z);
				}
			case K3ScaleX:
				thing.scaleX = value;
			case K3ScaleY:
				thing.scaleY = value;
			case K3ScaleZ:
				thing.scaleZ = value;
			case K3Shader(shader, input):
				thing3D(thing, "ShaderInput").setShaderInput(shader, input, value);
			case K3Parameter(name):
				thing3D(thing, "Parameter").setParameter(name, value);
			default:
		}
	}

	function setPropertyValue(kind:TweenPropertyKind, value:Float):Void {
		switch kind {
			case KAlpha:
				target.alpha = value;
			case KX:
				target.x = value;
			case KY:
				target.y = value;
			case KScaleX:
				target.scaleX = value;
			case KScaleY:
				target.scaleY = value;
			case KRotation:
				target.rotation = value;
			case KCustom(_, setter):
				setter(value);
			default:
				setValue3D(kind, value);
		}
	}
}

@:nullSafety
class TweenSequence {
	public var tweens(default, null):Array<Tween>;
	public var onComplete:Null<Void -> Void> = null;
	public var cancelled(default, null):Bool = false;

	var currentIndex:Int = 0;

	public function new(tweens:Array<Tween>) {
		this.tweens = tweens;
	}

	public function setOnComplete(cb:Void -> Void):TweenSequence {
		this.onComplete = cb;
		return this;
	}

	public function cancel():Void {
		cancelled = true;
		for (tween in tweens)
			tween.cancel();
	}

	/** The manager is done with this sequence and returns its tweens to the pool. A kept
	    reference to the sequence then reaches none of them (they may run other animations). */
	@:allow(bh.base.TweenManager)
	function releaseTweens():Void {
		for (tween in tweens)
			Tween.release(tween);
		tweens = [];
		cancelled = true;
	}

	/** Advance the sequence. Returns true when all tweens are complete. */
	public function step(dt:Float):Bool {
		if (cancelled)
			return true;
		// Loop instead of recursing so that a huge dt spanning many short tweens
		// (debugger pause, paused tab) doesn't grow the native stack per tween.
		var remainingDt = dt;
		while (currentIndex < tweens.length) {
			var current = tweens[currentIndex];
			if (current.cancelled) {
				currentIndex++;
				continue;
			}
			current.init();
			if (!current.step(remainingDt))
				return false;
			current.runCompletionHooks();
			currentIndex++;
			remainingDt = current.elapsed - current.duration;
			if (remainingDt <= 0)
				break;
		}
		return currentIndex >= tweens.length;
	}

	/** Jump all remaining tweens to their final state. */
	public function finish():Void {
		if (cancelled)
			return;
		while (currentIndex < tweens.length) {
			var current = tweens[currentIndex];
			if (current.cancelled) {
				currentIndex++;
				continue;
			}
			current.init();
			current.finish();
			current.runCompletionHooks();
			currentIndex++;
		}
	}
}

@:nullSafety
class TweenGroup {
	public var tweens(default, null):Array<Tween>;
	public var onComplete:Null<Void -> Void> = null;
	public var cancelled(default, null):Bool = false;

	public function new(tweens:Array<Tween>) {
		this.tweens = tweens;
		for (tween in tweens)
			tween.init();
	}

	public function setOnComplete(cb:Void -> Void):TweenGroup {
		this.onComplete = cb;
		return this;
	}

	public function cancel():Void {
		cancelled = true;
		for (tween in tweens)
			tween.cancel();
	}

	/** See TweenSequence.releaseTweens. */
	@:allow(bh.base.TweenManager)
	function releaseTweens():Void {
		for (tween in tweens)
			Tween.release(tween);
		tweens = [];
		cancelled = true;
	}

	/** Advance all tweens. Returns true when all are complete. */
	public function step(dt:Float):Bool {
		if (cancelled)
			return true;

		var allDone = true;
		for (tween in tweens) {
			// `completed`, not `elapsed < duration`: a zero-duration tween's elapsed is never
			// below its duration, and it is still to be stepped once, to its end
			if (!tween.cancelled && !tween.completed) {
				if (tween.step(dt)) {
					// Per-tween onComplete is fired only in finish() for groups
					// (intentional pre-existing asymmetry with TweenSequence);
					// removeTargetOnComplete still has to fire wherever the tween
					// actually completes, otherwise the flag is silently dropped
					// for tweens wrapped in a group.
					if (tween.removeTargetOnComplete)
						tween.target.remove();
				} else {
					allDone = false;
				}
			}
		}
		return allDone;
	}

	/** Jump all tweens to their final state. */
	public function finish():Void {
		if (cancelled)
			return;
		for (tween in tweens) {
			if (tween.cancelled)
				continue;
			tween.init();
			tween.finish();
			tween.runCompletionHooks();
		}
	}
}

@:nullSafety
class TweenManager {
	var handles:Array<TweenHandle> = [];
	/** Bumped by clear(), so update() notices a clear() run from a completion callback. */
	var clearCount:Int = 0;

	public function new() {}

	/**
		Step all active tweens. Call from ScreenManager.update(dt).

		The ones done leave the list in order: two tweens of one property keep which of them is
		applied last (wins) when another one ends. Until the loop is over, the slots between
		`kept` and `i` hold handles already moved down or recycled; `hasTweens` passes over a
		recycled tween, and a callback that throws closes the list up before the error goes on.
	**/
	public function update(dt:Float):Void {
		final clears = clearCount;
		var i = 0;
		var kept = 0;
		try {
			while (i < handles.length) {
				var handle = handles[i];
				var done = false;
				switch handle {
					case HTween(tween):
						if (tween.cancelled) {
							done = true;
						} else if (tween.step(dt)) {
							done = true;
							tween.runCompletionHooks();
						}
					case HSequence(seq):
						if (seq.cancelled) {
							done = true;
						} else if (seq.step(dt)) {
							done = true;
							var cb = seq.onComplete;
							if (cb != null)
								cb();
						}
					case HGroup(group):
						if (group.cancelled) {
							done = true;
						} else if (group.step(dt)) {
							done = true;
							var cb = group.onComplete;
							if (cb != null)
								cb();
						}
				}
				// A callback ran clear(): every handle, this one included, is already recycled and
				// the list may hold tweens started after it. They run from the next update().
				if (clearCount != clears)
					return;
				if (done)
					recycleHandle(handle);
				else
					handles[kept++] = handle;
				i++;
			}
		} catch (e:haxe.Exception) {
			// The handle that threw stays, as it is not known to be done, and so do those after it
			if (clearCount == clears) {
				for (j in i...handles.length)
					handles[kept++] = handles[j];
				handles.resize(kept);
			}
			throw e;
		}
		handles.resize(kept);
	}

	static function recycleHandle(handle:TweenHandle):Void {
		// Tween.release recycles owned entries internally, then returns the
		// instance to the shared pool — replaces the prior recycleEntries-only
		// path so the Tween itself is also reused at steady state.
		switch handle {
			case HTween(tween):
				Tween.release(tween);
			case HSequence(seq):
				seq.releaseTweens();
			case HGroup(group):
				group.releaseTweens();
		}
	}

	/** Create and start a tween on a target object. */
	public function tween(target:h2d.Object, duration:Float, properties:Array<TweenProperty>, ?easing:EasingType):Tween {
		var t = Tween.acquire(target, duration, properties, easing);
		t.init();
		handles.push(HTween(t));
		return t;
	}

	/** Create a tween without starting it (for use in sequences). */
	public function createTween(target:h2d.Object, duration:Float, properties:Array<TweenProperty>, ?easing:EasingType):Tween {
		return Tween.acquire(target, duration, properties, easing);
	}

	/**
		Create and start a tween on a 3D thing: its place, its turn, its size, a shader's input, a
		parameter (`Tween3DProperty`). What a 2D tween has when nothing is given, it has: no easing is
		linear, a duration of 0 puts it at its end at once, and it starts from where the thing is.
		`setCurve(builder.getCurve("name"))` eases it by a curve of the file.

		```haxe
		tweens.tween3D(door, 0.4, [Turn(90)], EaseOutCubic);
		tweens.tween3D(knight, 0.2, [ShaderInput("flash", "amount", 0)]);
		tweens.tween3D(coin, 0.6, [PlaceZ(2), Size(0)]).setCurve(builder.getCurve("pop"));
		```
	**/
	public function tween3D(target:h3d.scene.Object, duration:Float, properties:Array<Tween3DProperty>, ?easing:EasingType):Tween {
		var t = Tween.acquire3D(target, duration, properties, easing);
		t.init();
		handles.push(HTween(t));
		return t;
	}

	/** Create a tween on a 3D thing without starting it (for use in sequences and groups, among 2D ones too). */
	public function createTween3D(target:h3d.scene.Object, duration:Float, properties:Array<Tween3DProperty>, ?easing:EasingType):Tween {
		return Tween.acquire3D(target, duration, properties, easing);
	}

	/** Cancel all tweens on a 3D thing. */
	public function cancelAll3D(target:h3d.scene.Object):Void {
		for (handle in handles) {
			switch handle {
				case HTween(tween):
					if (tween.target3D == target)
						tween.cancel();
				case HSequence(seq):
					for (tween in seq.tweens) {
						if (tween.target3D == target)
							tween.cancel();
					}
					if (allCancelled(seq.tweens))
						seq.cancel();
				case HGroup(group):
					for (tween in group.tweens) {
						if (tween.target3D == target)
							tween.cancel();
					}
					if (allCancelled(group.tweens))
						group.cancel();
			}
		}
	}

	/** Check if any tweens are on this 3D thing. */
	public function hasTweens3D(target:h3d.scene.Object):Bool {
		for (handle in handles) {
			switch handle {
				case HTween(tween):
					if (tween.target3D == target && !tween.cancelled && !tween.pooled && !tween.completed)
						return true;
				case HSequence(seq):
					if (!seq.cancelled) {
						for (tween in seq.tweens) {
							if (tween.target3D == target && !tween.cancelled && !tween.completed)
								return true;
						}
					}
				case HGroup(group):
					if (!group.cancelled) {
						for (tween in group.tweens) {
							if (tween.target3D == target && !tween.cancelled && !tween.completed)
								return true;
						}
					}
			}
		}
		return false;
	}

	/** Cancel a specific tween. */
	public function cancel(t:Tween):Void {
		t.cancel();
	}

	/** Cancel all tweens targeting a specific object. */
	public function cancelAll(target:h2d.Object):Void {
		for (handle in handles) {
			switch handle {
				case HTween(tween):
					if (tween.target == target)
						tween.cancel();
				case HSequence(seq):
					for (tween in seq.tweens) {
						if (tween.target == target)
							tween.cancel();
					}
					if (allCancelled(seq.tweens))
						seq.cancel();
				case HGroup(group):
					for (tween in group.tweens) {
						if (tween.target == target)
							tween.cancel();
					}
					if (allCancelled(group.tweens))
						group.cancel();
			}
		}
	}

	/** Cancel all tweens targeting the given root or any of its descendants. */
	public function cancelAllChildren(root:h2d.Object):Void {
		for (handle in handles) {
			switch handle {
				case HTween(tween):
					if (isChildOf(tween.target, root))
						tween.cancel();
				case HSequence(seq):
					for (tween in seq.tweens) {
						if (isChildOf(tween.target, root))
							tween.cancel();
					}
					if (allCancelled(seq.tweens))
						seq.cancel();
				case HGroup(group):
					for (tween in group.tweens) {
						if (isChildOf(tween.target, root))
							tween.cancel();
					}
					if (allCancelled(group.tweens))
						group.cancel();
			}
		}
	}

	/** Cancel all active tweens. Safe from a completion callback: the list is emptied in place
	    and the update() running the callback stops there. */
	public function clear():Void {
		clearCount++;
		for (handle in handles) {
			switch handle {
				case HTween(tween):
					tween.cancel();
				case HSequence(seq):
					seq.cancel();
				case HGroup(group):
					group.cancel();
			}
			recycleHandle(handle);
		}
		handles.resize(0);
	}

	/** Check if any tweens target this object. */
	public function hasTweens(target:h2d.Object):Bool {
		for (handle in handles) {
			switch handle {
				case HTween(tween):
					// a pooled tween is one update() has finished with, its slot not yet closed up;
					// a completed one is in its own onComplete — it animates nothing either, as a
					// sequence member that completed (below)
					if (tween.target == target && !tween.cancelled && !tween.pooled && !tween.completed)
						return true;
				// a tween that finished inside a sequence or group still running animates nothing
				case HSequence(seq):
					if (!seq.cancelled) {
						for (tween in seq.tweens) {
							if (tween.target == target && !tween.cancelled && !tween.completed)
								return true;
						}
					}
				case HGroup(group):
					if (!group.cancelled) {
						for (tween in group.tweens) {
							if (tween.target == target && !tween.cancelled && !tween.completed)
								return true;
						}
					}
			}
		}
		return false;
	}

	/** Start a sequence of tweens (run one after another). */
	public function sequence(tweens:Array<Tween>):TweenSequence {
		var seq = new TweenSequence(tweens);
		handles.push(HSequence(seq));
		return seq;
	}

	/** Start a group of tweens (run in parallel). */
	public function group(tweens:Array<Tween>):TweenGroup {
		var grp = new TweenGroup(tweens);
		handles.push(HGroup(grp));
		return grp;
	}

	// ==================== Convenience methods ====================

	/** Fade alpha from current to 1.0. */
	public function fadeIn(target:h2d.Object, duration:Float, ?easing:EasingType):Tween {
		return tween(target, duration, [Alpha(1.0)], easing);
	}

	/** Fade alpha from current to 0.0. Optionally remove the object when done. */
	public function fadeOut(target:h2d.Object, duration:Float, ?easing:EasingType, removeOnComplete:Bool = false):Tween {
		var t = tween(target, duration, [Alpha(0.0)], easing);
		// Flag instead of `setOnComplete(() -> target.remove())` — the closure
		// captured `target` and was allocated per call, defeating Tween pooling
		// for fadeOut-heavy paths (panel/tooltip close, screen transitions).
		// TweenManager.update applies this after onComplete fires.
		if (removeOnComplete) {
			t.removeTargetOnComplete = true;
		}
		return t;
	}

	/** Move to a target position. */
	public function moveTo(target:h2d.Object, x:Float, y:Float, duration:Float, ?easing:EasingType):Tween {
		return tween(target, duration, [X(x), Y(y)], easing);
	}

	/** Scale uniformly to a target value. */
	public function scaleTo(target:h2d.Object, scale:Float, duration:Float, ?easing:EasingType):Tween {
		return tween(target, duration, [Scale(scale)], easing);
	}

	// ==================== Internal ====================

	static function allCancelled(tweens:Array<Tween>):Bool {
		for (tween in tweens)
			if (!tween.cancelled) return false;
		return true;
	}

	static function isChildOf(obj:h2d.Object, root:h2d.Object):Bool {
		var current:Null<h2d.Object> = obj;
		while (current != null) {
			if (current == root)
				return true;
			current = current.parent;
		}
		return false;
	}
}
