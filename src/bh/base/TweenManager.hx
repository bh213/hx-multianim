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
	/** To an angle round z, as a scene's `turn:` is, from the angle the thing was last given
	    (`Turns3D`): `Turn(360)` from 0 goes once round, and again from 360 moves nothing. */
	Turn(to:Float);
	TurnX(to:Float);
	TurnY(to:Float);
	/** By so many degrees round z from where the thing is turned: `TurnBy(360)` goes once round every
	    time, and two that overlap on one thing both count (each adds its amount as it goes). */
	TurnBy(by:Float);
	TurnXBy(by:Float);
	TurnYBy(by:Float);
	/** Its size in every direction. */
	Size(to:Float);
	SizeX(to:Float);
	SizeY(to:Float);
	SizeZ(to:Float);
	/** A number a `shader` line of a `Programmable3D` takes, by the shader's name and the input's:
	 *  `ShaderInput("flash", "amount", 1)`. What the line says is back when the thing is read again;
	 *  while no line of the shader holds, the tween goes on and moves nothing. */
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
	/** `to` is an amount to go by and no end (`TurnBy`): every step adds what it has gone since its
	    last one to the angle as it is then, so two that overlap on one thing both count. */
	public var by:Bool = false;
	/** How much of an amount to go by has been added so far. */
	public var gone:Float = 0.0;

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
			e.by = false;
			e.gone = 0.0;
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
		entry.by = false;
		entry.gone = 0.0;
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
	/** A 3D thing's turn round x, y and z, which every tween on the thing shares: one is tweened, the
	    others are as another tween, or the thing, has them. */
	var turns:Null<Turns3D> = null;
	/** A 3D thing's tween: its thing has been in a scene that is shown (when the tween was made, or at
	    a step since). Once it has, the tween ends when the thing is in none. */
	var seen3D:Bool = false;
	/** A 3D thing's tween that ended because its thing left its scene: cancelled, and not by anyone's
	    `cancel()`. A sequence or group whose tweens all ended so is cancelled with them. */
	@:allow(bh.base.TweenManager)
	var left3D:Bool = false;
	static var nowhere:Null<h2d.Object> = null;
	/** What a 3D tween is taken from the pool with: its entries are made from its own properties. */
	static final NO_PROPERTIES:Array<TweenProperty> = [];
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
			t.left3D = false;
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
		// refused here, not at the tween's first frame, and before a tween is taken from the pool (one
		// refused after would never go back to it): a shader the block has no line of or an input it
		// has not (a line that does not hold now is no error), a name the block has not, what is no number
		for (prop in properties) {
			switch prop {
				case ShaderInput(shader, input, _): thing3D(target, "ShaderInput").checkShaderInput(shader, input);
				case Parameter(name, _): thing3D(target, "Parameter").checkParameterNumber(name);
				default:
			}
		}
		final t = acquire(holder, duration, NO_PROPERTIES, easing);
		t.target3D = target;
		t.seen3D = bh.multianim.World3D.Worlds3D.inScene(target);
		for (prop in properties) {
			switch prop {
				case PlaceX(to): t.entries.push(TweenPropertyEntry.acquire(K3X, to));
				case PlaceY(to): t.entries.push(TweenPropertyEntry.acquire(K3Y, to));
				case PlaceZ(to): t.entries.push(TweenPropertyEntry.acquire(K3Z, to));
				case Turn(to): t.entries.push(TweenPropertyEntry.acquire(K3TurnZ, to));
				case TurnX(to): t.entries.push(TweenPropertyEntry.acquire(K3TurnX, to));
				case TurnY(to): t.entries.push(TweenPropertyEntry.acquire(K3TurnY, to));
				case TurnBy(by):
					final e = TweenPropertyEntry.acquire(K3TurnZ, by);
					e.by = true;
					t.entries.push(e);
				case TurnXBy(by):
					final e = TweenPropertyEntry.acquire(K3TurnX, by);
					e.by = true;
					t.entries.push(e);
				case TurnYBy(by):
					final e = TweenPropertyEntry.acquire(K3TurnY, by);
					e.by = true;
					t.entries.push(e);
				case Size(to):
					t.entries.push(TweenPropertyEntry.acquire(K3ScaleX, to));
					t.entries.push(TweenPropertyEntry.acquire(K3ScaleY, to));
					t.entries.push(TweenPropertyEntry.acquire(K3ScaleZ, to));
				case SizeX(to): t.entries.push(TweenPropertyEntry.acquire(K3ScaleX, to));
				case SizeY(to): t.entries.push(TweenPropertyEntry.acquire(K3ScaleY, to));
				case SizeZ(to): t.entries.push(TweenPropertyEntry.acquire(K3ScaleZ, to));
				case ShaderInput(shader, input, to): t.entries.push(TweenPropertyEntry.acquire(K3Shader(shader, input), to));
				case Parameter(name, to): t.entries.push(TweenPropertyEntry.acquire(K3Parameter(name), to));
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
		tween.turns = null;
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
		if (cb == null) {
			if (removeTargetOnComplete)
				removeTarget();
			return;
		}
		// The callback may clear() the manager and start a tween: this instance, back in the pool,
		// is then that tween, with its target and its flag. What is removed is this tween's own.
		final mine = generation;
		final remove = removeTargetOnComplete;
		final was = target;
		final was3D = target3D;
		cb();
		if (generation == mine) {
			if (removeTargetOnComplete)
				removeTarget();
		} else if (remove) {
			if (was3D != null)
				was3D.remove();
			else
				was.remove();
		}
	}

	/** Takes what the tween moves out of its parent: its 3D thing, or its 2D target (a 3D tween's is
	    an object that is nowhere). */
	@:allow(bh.base.TweenGroup)
	inline function removeTarget():Void {
		final thing = target3D;
		if (thing != null)
			thing.remove();
		else
			target.remove();
	}

	/** Captures current property values as "from". Called when the tween starts running. */
	public function init():Void {
		if (initialized)
			return;
		initialized = true;
		final thing = target3D;
		if (thing != null) {
			// its turn as three angles, the thing's own that every tween on it sets its part of: the
			// ones this tween does not move stay as they are, or go where another tween takes them
			for (entry in entries) {
				switch entry.kind {
					case K3TurnX | K3TurnY | K3TurnZ:
						turns = Turns3D.of(thing);
						break;
					default:
				}
			}
		}
		for (entry in entries)
			if (!entry.by)
				entry.from = getPropertyValue(entry.kind);
	}

	/** An entry as far as `k` of its way (0 to 1; an easing may pass both). An amount to go by adds what
	    it has gone since its last step to the value as it is now. */
	inline function setEntry(entry:TweenPropertyEntry, k:Float):Void {
		if (entry.by) {
			final gone = entry.to * k;
			setPropertyValue(entry.kind, getPropertyValue(entry.kind) + gone - entry.gone);
			entry.gone = gone;
		} else
			setPropertyValue(entry.kind, k == 1.0 ? entry.to : FloatTools.lerp(k, entry.from, entry.to));
	}

	/** Advance the tween by dt. Returns true when the tween is complete. */
	public function step(dt:Float):Bool {
		if (cancelled)
			return true;
		// a 3D thing that left its scene (taken out, its view's screen gone): the tween ends there, as
		// a screen's 2D tweens do when it goes. One put under another parent is in a scene still, and
		// one that was in none yet when the tween was made runs until it has been in one.
		final thing = target3D;
		if (thing != null) {
			if (bh.multianim.World3D.Worlds3D.inScene(thing))
				seen3D = true;
			else if (seen3D) {
				cancelled = true;
				left3D = true;
				// (its angles, where only the list keeps them, go with it: it is read as it stands if it comes back)
				Turns3D.forget(thing);
				return true;
			}
		}
		if (!initialized)
			init();

		// Zero (or negative) duration is a "skip" intent — snap to the final
		// state and complete immediately. Without this, elapsed/duration is
		// 0/0=NaN (or Infinity for dt>0), clamp is not NaN-aware, and lerp
		// propagates NaN into target.alpha/x/y/scale/rotation.
		if (duration <= 0) {
			for (entry in entries)
				setEntry(entry, 1.0);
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
			if (entry.by)
				setEntry(entry, easedT);
			else
				setPropertyValue(entry.kind, FloatTools.lerp(easedT, entry.from, entry.to));
		}

		if (elapsed >= duration)
			completed = true;
		return completed;
	}

	/** Jump to the final state immediately. */
	public function finish():Void {
		if (!initialized)
			init();
		for (entry in entries)
			setEntry(entry, 1.0);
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
		final turn = turns;
		return switch kind {
			case K3X: thing.x;
			case K3Y: thing.y;
			case K3Z: thing.z;
			case K3TurnX: turn != null ? turn.x : 0.;
			case K3TurnY: turn != null ? turn.y : 0.;
			case K3TurnZ: turn != null ? turn.z : 0.;
			case K3ScaleX: thing.scaleX;
			case K3ScaleY: thing.scaleY;
			case K3ScaleZ: thing.scaleZ;
			case K3Shader(shader, input):
				// from 0 when no line of the shader holds as the tween starts
				final now = thing3D(thing, "ShaderInput").shaderInputNow(shader, input);
				now != null ? now : 0.;
			case K3Parameter(name): thing3D(thing, "Parameter").parameterNumber(name);
			default: 0.;
		};
	}

	function setValue3D(kind:TweenPropertyKind, value:Float):Void {
		final thing = target3D;
		if (thing == null)
			return;
		final turn = turns;
		switch kind {
			case K3X:
				thing.x = value;
			case K3Y:
				thing.y = value;
			case K3Z:
				thing.z = value;
			case K3TurnX | K3TurnY | K3TurnZ:
				if (turn != null) {
					switch kind {
						case K3TurnX: turn.x = value;
						case K3TurnY: turn.y = value;
						default: turn.z = value;
					}
					turn.apply(thing);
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
				thing3D(thing, "Parameter").setParameterNumber(name, value);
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

/**
	What keeps the angles of 3D things itself, so they go when it does: a `Programmable3D` its own, a
	`Scene3D`'s root those of what its lines place. Null for a thing that is not one of its.
**/
interface TurnsKeeper3D {
	function turnsOf(thing:h3d.scene.Object):Null<Turns3D>;
}

/**
	A 3D thing's turn as the angles it was last given, degrees round x, y and z. A rotation says where
	a thing faces and not how it got there: read back, 200 degrees is -160 and a full turn is none. So
	what turns a thing by angles keeps them here (a tween's `Turn`, a scene's `turn:`, `Turns3D.turn`),
	and a turn goes on from them: `Turn(220)` on a thing at 200 goes 20, and `Turn(360)` from 0 once
	round. The tweens on one thing share them, so `Turn` and `TurnX` in two tweens each set their own.

	They are a thing's while its rotation is still the one they gave: a thing turned by other code
	since (`setRotation`) is read as it stands, each angle between -180 and 180.

	Where they are kept: with the thing when it is a `Programmable3D`, with its scene when a `scene`
	block's line placed it (`TurnsKeeper3D`), so they are freed with it. Any other object (one a game
	made itself) has them in a list here while it is in a scene that is shown: the list is looked
	through now and then and what is in no shown scene is dropped, so a thing taken out and put back
	later is read as it stands.
**/
@:nullSafety
class Turns3D {
	public var x:Float = 0;
	public var y:Float = 0;
	public var z:Float = 0;

	// the rotation the angles gave the thing
	var qx:Float = 0;
	var qy:Float = 0;
	var qz:Float = 0;
	var qw:Float = 1;

	/** The angles of things nothing else keeps them for. */
	static final known = new haxe.ds.ObjectMap<h3d.scene.Object, Turns3D>();
	/** Kept in the list before it is looked through for a new one. */
	static inline final KEPT = 32;
	/** The list is looked through once in this many updates of a tween manager. */
	static inline final EVERY = 256;
	static var count = 0;
	static var limit = KEPT;
	static var ticks = 0;

	public function new() {}

	/** How many things' angles the list keeps (a test reads it). */
	public static function kept():Int {
		return count;
	}

	static function find(thing:h3d.scene.Object):Turns3D {
		if (Std.isOfType(thing, TurnsKeeper3D)) {
			final own = (cast thing : TurnsKeeper3D).turnsOf(thing);
			if (own != null)
				return own;
		}
		final up = thing.parent;
		if (up != null && Std.isOfType(up, TurnsKeeper3D)) {
			final placed = (cast up : TurnsKeeper3D).turnsOf(thing);
			if (placed != null)
				return placed;
		}
		var t = known.get(thing);
		if (t == null) {
			if (count >= limit) {
				sweep();
				limit = count * 2 > KEPT ? count * 2 : KEPT;
			}
			t = new Turns3D();
			known.set(thing, t);
			count++;
		}
		return t;
	}

	/** A thing's angles as it is turned now: the ones it was last given, or read from its rotation
	    when other code turned it since. */
	public static function of(thing:h3d.scene.Object):Turns3D {
		final t = find(thing);
		if (!t.holds(thing))
			t.read(thing);
		return t;
	}

	/** Turns a thing to angles in degrees, and keeps them as its angles. */
	public static function turn(thing:h3d.scene.Object, x:Float, y:Float, z:Float):Void {
		final t = find(thing);
		t.x = x;
		t.y = y;
		t.z = z;
		t.apply(thing);
	}

	/** The list keeps a thing's angles no more: it is read as it stands when it is turned again. */
	public static function forget(thing:h3d.scene.Object):Void {
		if (known.remove(thing))
			count--;
	}

	/** Drops from the list every thing that is in no scene that is shown (taken out, its view's screen
	    gone). Done by itself as tween managers update; a game with none calls it, or `forget`. */
	public static function sweep():Void {
		if (count == 0)
			return;
		var gone:Null<Array<h3d.scene.Object>> = null;
		for (thing in known.keys())
			if (!bh.multianim.World3D.Worlds3D.inScene(thing)) {
				if (gone == null)
					gone = [];
				gone.push(thing);
			}
		if (gone == null)
			return;
		for (thing in gone)
			known.remove(thing);
		count -= gone.length;
	}

	@:allow(bh.base.TweenManager)
	static inline function tick():Void {
		if (count > 0 && ++ticks >= EVERY) {
			ticks = 0;
			sweep();
		}
	}

	/** Turns the thing by the angles as they are now. */
	public function apply(thing:h3d.scene.Object):Void {
		thing.setRotation(hxd.Math.degToRad(x), hxd.Math.degToRad(y), hxd.Math.degToRad(z));
		final q = thing.getRotationQuat();
		qx = q.x;
		qy = q.y;
		qz = q.z;
		qw = q.w;
	}

	function holds(thing:h3d.scene.Object):Bool {
		final q = thing.getRotationQuat();
		return Math.abs(q.x - qx) < 1e-6 && Math.abs(q.y - qy) < 1e-6 && Math.abs(q.z - qz) < 1e-6 && Math.abs(q.w - qw) < 1e-6;
	}

	function read(thing:h3d.scene.Object):Void {
		final q = thing.getRotationQuat();
		final e = q.toEuler();
		x = hxd.Math.radToDeg(e.x);
		y = hxd.Math.radToDeg(e.y);
		z = hxd.Math.radToDeg(e.z);
		qx = q.x;
		qy = q.y;
		qz = q.z;
		qw = q.w;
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
			if (current.cancelled) {
				// its 3D thing left its scene: passed over as one cancelled, and when every step's
				// thing has left the sequence is cancelled (steps cancelled one by one by `cancel()`
				// leave it to end as one that is done)
				if (TweenManager.allLeft(tweens)) {
					cancelled = true;
					return true;
				}
				currentIndex++;
				continue;
			}
			// What is left of the frame for the step after it. An instant step takes none of it;
			// read before the hooks, which may give the tween back to the pool (a clear())
			if (current.duration > 0)
				remainingDt = current.elapsed - current.duration;
			current.runCompletionHooks();
			currentIndex++;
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
					if (tween.removeTargetOnComplete && !tween.cancelled)
						tween.removeTarget();
				} else {
					allDone = false;
				}
			}
		}
		// every tween's 3D thing left its scene: the group is cancelled, as by cancelAll3D. Tweens
		// cancelled one by one by `cancel()` leave the group to end as one that is done, as a
		// sequence's do
		if (allDone && TweenManager.allLeft(tweens))
			cancelled = true;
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

		A tween started while this runs (by a completion callback) is first stepped by the next
		update(): stepped here it would take the whole frame's time again, and a callback that
		starts the next tween of a chain would end every one of them in one frame.
	**/
	public function update(dt:Float):Void {
		Turns3D.tick();
		final clears = clearCount;
		final end = handles.length;
		var i = 0;
		var kept = 0;
		try {
			while (i < end) {
				var handle = handles[i];
				var done = false;
				switch handle {
					case HTween(tween):
						if (tween.cancelled) {
							done = true;
						} else if (tween.step(dt)) {
							done = true;
							// (a step that found its 3D thing out of its scene cancelled it)
							if (!tween.cancelled)
								tween.runCompletionHooks();
						}
					case HSequence(seq):
						if (seq.cancelled) {
							done = true;
						} else if (seq.step(dt)) {
							done = true;
							var cb = seq.onComplete;
							if (cb != null && !seq.cancelled)
								cb();
						}
					case HGroup(group):
						if (group.cancelled) {
							done = true;
						} else if (group.step(dt)) {
							done = true;
							var cb = group.onComplete;
							if (cb != null && !group.cancelled)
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
		// those started during this update, after the ones kept
		for (j in end...handles.length)
			handles[kept++] = handles[j];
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

	@:allow(bh.base.TweenSequence)
	@:allow(bh.base.TweenGroup)
	static function allCancelled(tweens:Array<Tween>):Bool {
		for (tween in tweens)
			if (!tween.cancelled) return false;
		return true;
	}

	/** Every tween ended because its 3D thing left its scene (and there is one). */
	@:allow(bh.base.TweenSequence)
	@:allow(bh.base.TweenGroup)
	static function allLeft(tweens:Array<Tween>):Bool {
		for (tween in tweens)
			if (!tween.left3D) return false;
		return tweens.length > 0;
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
