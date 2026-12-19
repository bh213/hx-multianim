package bh.paths;

import bh.base.FPoint;
import bh.paths.Curve.ICurve;
import bh.paths.MultiAnimPaths.Path;

enum AnimatedPathMode {
	Distance(baseSpeed:Float);
	Time(duration:Float);
}

@:structInit
class AnimatedPathState {
	// Allocation watchdog for tests. Gated behind MULTIANIM_ALLOC_TRACK so the
	// per-construction increment vanishes from production builds. Each AnimatedPath
	// constructs ONE state and then mutates it in place across all updates — this
	// counter exists to verify that contract holds (per-frame allocation == 0).
	#if MULTIANIM_ALLOC_TRACK
	public static var creationCount:Int = 0;
	#end

	/** Mutated in-place on each update. Clone if you need to store across frames. */
	public var position:FPoint;
	public var angle:Float;
	public var rate:Float;
	public var speed:Float;
	public var scale:Float;
	public var alpha:Float;
	public var rotation:Float;
	public var color:Int;
	public var done:Bool;
	public var cycle:Int;
	public var custom:Map<String, Float>;

	/** The path's height here (its `z:`), and how it climbs, in radians (positive going up). Both 0
	 *  on a path with no heights: what a 3D thing riding the path reads beside `position` and `angle`. */
	public var height:Float = 0.;
	public var pitch:Float = 0.;

	public function new(position:FPoint, angle:Float, rate:Float, speed:Float, scale:Float, alpha:Float, rotation:Float, color:Int, done:Bool, cycle:Int,
			custom:Map<String, Float>) {
		this.position = position;
		this.angle = angle;
		this.rate = rate;
		this.speed = speed;
		this.scale = scale;
		this.alpha = alpha;
		this.rotation = rotation;
		this.color = color;
		this.done = done;
		this.cycle = cycle;
		this.custom = custom;
		#if MULTIANIM_ALLOC_TRACK
		creationCount++;
		#end
	}
}

enum CurveSlot {
	Speed;
	Scale;
	Alpha;
	Rotation;
	Progress; // time mode only: maps timeRate -> pathRate
	Color; // maps rate -> 0..1 interpolation between startColor and endColor
}

@:structInit
private class CurveSegment {
	public var startRate:Float;
	public var curve:ICurve;
}

@:structInit
private class ColorCurveSegment {
	public var startRate:Float;
	public var curve:ICurve;
	public var startColor:Int;
	public var endColor:Int;
}

@:structInit
private class TimedEvent {
	public var atRate:Float;
	public var eventName:String;
}

// Parallel insertion-ordered binding for custom curves. Iterating a Map via
// `for (k => v in map)` on HL allocates a fresh keyValueIterator on every call
// (even for empty maps); iterating an Array compiles to an indexed loop with
// no per-call allocation. Public so the allocation watchdog tests can read
// creationCount — matches the AnimatedPathState pattern in this file.
@:structInit
class CustomCurveBinding {
	#if MULTIANIM_ALLOC_TRACK
	public static var creationCount:Int = 0;
	#end

	public var name:String;
	public var segments:Array<CurveSegment>;

	public function new(name:String, segments:Array<CurveSegment>) {
		this.name = name;
		this.segments = segments;
		#if MULTIANIM_ALLOC_TRACK
		creationCount++;
		#end
	}
}

@:nullSafety
class AnimatedPath {
	/** `state.color` without a color curve: opaque white (colors are 0xAARRGGBB). */
	public static inline final DEFAULT_COLOR:Int = 0xFFFFFFFF;

	public final path:Path;
	final mode:AnimatedPathMode;
	final pathLength:Float;

	/** The most cycles of a loop one `update` goes through; what is left of a longer time is the next update's. */
	public static inline final MAX_CYCLES_PER_UPDATE = 100000;

	public var loop:Bool = false;
	public var pingPong:Bool = false;
	/** Override the animatedPath's duration at runtime. Only applies to Time mode. */
	public var durationOverride:Null<Float> = null;
	/** Distance mode: screen distance per unit of path length, for a caller that draws the path
	 *  scaled (the card hand stretches a raw path to where a card flies). The speed is then in
	 *  screen units, so a longer flight takes longer. 1 = the path as it is. */
	public var distanceScale:Float = 1.0;

	var time:Float = 0.;
	var distance:Float = 0.;
	var isDone:Bool = false;
	var started:Bool = false;
	var cycleCount:Int = 0;
	var reversed:Bool = false;

	// Curve segments per slot (sorted by startRate)
	var speedCurveSegments:Array<CurveSegment> = [];
	var scaleCurveSegments:Array<CurveSegment> = [];
	var alphaCurveSegments:Array<CurveSegment> = [];
	var rotationCurveSegments:Array<CurveSegment> = [];
	var progressCurveSegments:Array<CurveSegment> = [];
	var colorCurveSegments:Array<ColorCurveSegment> = [];
	var customCurves:Array<CustomCurveBinding> = [];

	// Timed events (sorted by atRate)
	var timedEvents:Array<TimedEvent> = [];
	var currentEventIndex:Int = 0;

	// Cached state
	var currentState:AnimatedPathState;

	public dynamic function onUpdate(state:AnimatedPathState):Void {}

	public dynamic function onEvent(eventName:String, state:AnimatedPathState):Void {}

	public function new(path:Path, mode:AnimatedPathMode) {
		this.path = path;
		this.mode = mode;
		this.pathLength = path.totalLength;
		// A zero-length path (Stretch(p, p)) is fine — the object stays at p while its curves
		// play — but a path without segments has no position at all.
		if (path.singlePaths.length == 0) throw 'animated path needs a path with at least one segment';
		this.currentState = {
			position: new FPoint(0, 0),
			angle: 0.,
			rate: 0.,
			speed: 0.,
			scale: 1.,
			alpha: 1.,
			rotation: 0.,
			color: DEFAULT_COLOR,
			done: false,
			cycle: 0,
			custom: []
		};
	}

	public function addCurveSegment(slot:CurveSlot, startRate:Float, curve:ICurve):Void {
		if (slot == Color) throw 'addCurveSegment() does not support Color slot — use addColorCurveSegment(startRate, curve, startColor, endColor) instead';
		var segments = getSegmentsForSlot(slot);
		insertSorted(segments, {startRate: startRate, curve: curve});
	}

	/** Whether a color curve drives `color` (without one it stays DEFAULT_COLOR). */
	public inline function hasColorCurve():Bool {
		return colorCurveSegments.length > 0;
	}

	/** Add a color curve segment with per-segment start/end colors, 0xAARRGGBB: every channel,
	 *  alpha included, is interpolated. */
	public function addColorCurveSegment(startRate:Float, curve:ICurve, startColor:Int, endColor:Int):Void {
		var left = 0;
		var right = colorCurveSegments.length;
		while (left < right) {
			var mid = Std.int((left + right) / 2);
			if (colorCurveSegments[mid].startRate < startRate)
				left = mid + 1;
			else
				right = mid;
		}
		colorCurveSegments.insert(left, {startRate: startRate, curve: curve, startColor: startColor, endColor: endColor});
	}

	public function addCustomCurveSegment(name:String, startRate:Float, curve:ICurve):Void {
		var segments:Null<Array<CurveSegment>> = null;
		for (i in 0...customCurves.length) {
			if (customCurves[i].name == name) {
				segments = customCurves[i].segments;
				break;
			}
		}
		if (segments == null) {
			segments = [];
			customCurves.push(new CustomCurveBinding(name, segments));
		}
		insertSorted(segments, {startRate: startRate, curve: curve});
	}

	public function addEvent(atRate:Float, eventName:String):Void {
		var left = 0;
		var right = timedEvents.length;
		while (left < right) {
			var mid = Std.int((left + right) / 2);
			if (timedEvents[mid].atRate < atRate)
				left = mid + 1;
			else
				right = mid;
		}
		timedEvents.insert(left, {atRate: atRate, eventName: eventName});
	}

	public function reset():Void {
		time = 0.;
		distance = 0.;
		isDone = false;
		started = false;
		currentEventIndex = 0;
		cycleCount = 0;
		reversed = false;
	}

	/** Returns the same `AnimatedPathState` instance held by this path. The state
	 *  is mutated in-place by `update()` / `seek()` / `computeState()` — do not
	 *  cache the returned reference across frames or across other calls on this
	 *  path. Read field values into locals (or copy into a caller-owned state)
	 *  before any further call into this AnimatedPath. See `AnimatedPathState`
	 *  class doc for the in-place-mutation contract. */
	public function getState():AnimatedPathState {
		return currentState;
	}

	/** Compute and return the path state at an arbitrary rate (0..1) without
	 *  advancing internal time/distance or firing events. The returned reference
	 *  IS the path's `currentState` — the same instance returned by `getState()`
	 *  / `update()`. The next call to any of those methods overwrites these
	 *  fields in place; copy values out before the next call if you need them.
	 *  See `AnimatedPathState` class doc. */
	public function seek(rate:Float):AnimatedPathState {
		computeState(rate);
		return currentState;
	}

	/** Advance the path by `dt` and return the path's `currentState`. The returned
	 *  reference IS the path's `currentState` — the same instance returned by
	 *  `getState()` / `seek()`. The next call to any of those methods overwrites
	 *  these fields in place; copy values out before the next call if you need
	 *  them. See `AnimatedPathState` class doc. */
	public function update(dt:Float):AnimatedPathState {
		if (isDone) return currentState;
		if (dt <= 0) return currentState;

		if (!started) {
			started = true;
			computeState(0.);
			fireEvent("pathStart");
			onUpdate(currentState);
		}

		time += dt;

		var rate:Float;
		var effectiveSpeed:Float;
		var modeComplete = false;

		switch mode {
			case Distance(baseSpeed):
				var currentRate = getDistanceRate();
				// The speed curve maps PATH POSITION rate -> multiplier, like every
				// other curve slot — mirror it during reversed (pingPong) cycles.
				var speedMultiplier = evaluateCurveSlot(speedCurveSegments, if (reversed) 1.0 - currentRate else currentRate);
				effectiveSpeed = baseSpeed * speedMultiplier;
				distance += dt * effectiveSpeed / distanceScale;
				rate = getDistanceRate();
				modeComplete = rate >= 1.0;

			case Time(baseDuration):
				var duration = if (durationOverride != null) durationOverride else baseDuration;
				var timeRate = Math.min(time / duration, 1.0);
				// Progress curve maps time-rate to path-rate
				rate = if (progressCurveSegments.length > 0)
					evaluateCurveSlot(progressCurveSegments, timeRate)
				else
					timeRate;
				effectiveSpeed = if (time > 0) pathLength * rate / time else 0.;
				// In Time mode, done when time elapses — not when rate overshoots
				// (progress curves like EaseOutElastic overshoot past 1.0 to create bounce)
				modeComplete = timeRate >= 1.0;
		}

		// A long update may cross several cycles of a loop: each one's events, its end and the next
		// one's start happen in order, and what is left of the time is spent in the last.
		var wraps = 0;
		while (true) {
			// Fire events up to current progress. An event's atRate marks a PATH
			// POSITION: in reversed (pingPong) cycles the position sweeps 1 -> 0,
			// so events trigger in descending atRate order, each when the object
			// actually passes its position — and the delivered state is computed
			// at that position.
			while (currentEventIndex < timedEvents.length) {
				final ev = if (reversed) timedEvents[timedEvents.length - 1 - currentEventIndex] else timedEvents[currentEventIndex];
				final triggerProgress = if (reversed) 1.0 - ev.atRate else ev.atRate;
				if (pingPong && cycleCount > 0 && triggerProgress <= 0.0) {
					// Once per pass: an event at the turnaround point was fired as the
					// leg before arrived there; the leg leaving it does not fire it again.
					currentEventIndex++;
				} else if (triggerProgress <= rate) {
					computeState(ev.atRate);
					currentState.speed = effectiveSpeed;
					currentState.cycle = cycleCount;
					fireEvent(ev.eventName);
					currentEventIndex++;
				} else
					break;
			}

			if (!modeComplete)
				break;

			if (!(loop || pingPong)) {
				computeState(1.0);
				currentState.speed = effectiveSpeed;
				currentState.cycle = cycleCount;
				currentState.done = true;
				fireEvent("pathEnd");
				onUpdate(currentState);
				isDone = true;
				return currentState;
			}

			// Complete this cycle
			computeState(if (reversed) 0. else 1.0);
			currentState.speed = effectiveSpeed;
			currentState.cycle = cycleCount;
			fireEvent("cycleEnd");
			onUpdate(currentState);

			// Start new cycle
			cycleCount++;
			currentEventIndex = 0;
			switch mode {
				case Time(baseDuration): time -= if (durationOverride != null) durationOverride else baseDuration;
				case Distance(_): distance -= pathLength;
			}
			if (pingPong) reversed = !reversed;
			// cycleStart announces the NEW cycle: deliver its starting state
			// (start-of-cycle position, new cycle index) — not the end state
			// of the cycle that just finished.
			computeState(if (reversed) 1.0 else 0.0);
			currentState.speed = effectiveSpeed;
			currentState.cycle = cycleCount;
			fireEvent("cycleStart");
			// Re-compute rate for remainder of this frame. The time left may be another whole cycle,
			// gone through in turn. A cycle that takes no time, or has no length, is never used up:
			// one of those an update; and no more than MAX_CYCLES_PER_UPDATE of any, so that a time
			// that is no number of seconds ends too.
			wraps++;
			var consumable:Bool;
			switch mode {
				case Distance(baseSpeed):
					rate = getDistanceRate();
					consumable = pathLength > 0;
					modeComplete = rate >= 1.0;
				case Time(baseDuration):
					var duration = if (durationOverride != null) durationOverride else baseDuration;
					var timeRate = Math.min(time / duration, 1.0);
					rate = if (progressCurveSegments.length > 0) evaluateCurveSlot(progressCurveSegments, timeRate) else timeRate;
					consumable = duration > 0;
					// (Time mode is done when its time is, not when a progress curve passes 1)
					modeComplete = timeRate >= 1.0;
			}
			if (modeComplete && (!consumable || wraps >= MAX_CYCLES_PER_UPDATE)) {
				// at the new cycle's end and not to be gone round again now: its events and its end
				// are the next update's
				if (reversed) rate = 1.0 - rate;
				computeState(rate);
				currentState.speed = effectiveSpeed;
				currentState.cycle = cycleCount;
				onUpdate(currentState);
				return currentState;
			}
		}

		if (reversed) rate = 1.0 - rate;
		computeState(rate);
		currentState.speed = effectiveSpeed;
		currentState.cycle = cycleCount;
		onUpdate(currentState);
		return currentState;
	}

	function computeState(rate:Float):Void {
		currentState.rate = rate;
		path.getPointInto(rate, currentState.position);
		currentState.angle = path.getTangentAngle(rate);
		if (path.tall) {
			currentState.height = path.getHeight(rate);
			currentState.pitch = path.getPitch(rate);
		}
		currentState.scale = evaluateCurveSlot(scaleCurveSegments, rate);
		currentState.alpha = evaluateCurveSlot(alphaCurveSegments, rate);
		currentState.rotation = evaluateCurveSlotDefault(rotationCurveSegments, rate, 0.);
		if (colorCurveSegments.length > 0)
			currentState.color = evaluateColorCurve(rate);
		currentState.done = false;

		// Custom curves — indexed loop over parallel array; `for (k => v in map)`
		// allocates a fresh keyValueIterator per call on HL.
		for (i in 0...customCurves.length) {
			final binding = customCurves[i];
			currentState.custom.set(binding.name, evaluateCurveSlot(binding.segments, rate));
		}
	}

	function fireEvent(eventName:String):Void {
		onEvent(eventName, currentState);
	}

	inline function getDistanceRate():Float {
		// A zero-length path has no distance to cover: it is done at once, not never
		return if (pathLength <= 0) 1. else Math.min(distance / pathLength, 1.0);
	}

	/** Evaluate curve segments at given rate. Returns 1.0 if no segments. */
	function evaluateCurveSlot(segments:Array<CurveSegment>, rate:Float):Float {
		return evaluateCurveSlotDefault(segments, rate, 1.0);
	}

	/** Evaluate curve segments at given rate with custom default. */
	function evaluateCurveSlotDefault(segments:Array<CurveSegment>, rate:Float, defaultValue:Float):Float {
		if (segments.length == 0) return defaultValue;

		// Find active segment: largest startRate <= rate
		var activeIndex = -1;
		for (i in 0...segments.length) {
			if (segments[i].startRate <= rate)
				activeIndex = i;
			else
				break;
		}

		if (activeIndex < 0) return defaultValue;

		var segment = segments[activeIndex];
		var segStart = segment.startRate;
		var segEnd = if (activeIndex + 1 < segments.length) segments[activeIndex + 1].startRate else 1.0;

		var localT = if (segEnd <= segStart) 0. else (rate - segStart) / (segEnd - segStart);
		localT = Math.min(Math.max(localT, 0.), 1.);

		return segment.curve.getValue(localT);
	}

	function getSegmentsForSlot(slot:CurveSlot):Array<CurveSegment> {
		return switch slot {
			case Speed: speedCurveSegments;
			case Scale: scaleCurveSegments;
			case Alpha: alphaCurveSegments;
			case Rotation: rotationCurveSegments;
			case Progress: progressCurveSegments;
			case Color: throw "Use addColorCurveSegment() for Color slot";
		};
	}

	/** Evaluate per-segment color curve: find active segment, evaluate curve, lerp between segment's colors. */
	function evaluateColorCurve(rate:Float):Int {
		// Find active segment: largest startRate <= rate
		var activeIndex = -1;
		for (i in 0...colorCurveSegments.length) {
			if (colorCurveSegments[i].startRate <= rate)
				activeIndex = i;
			else
				break;
		}

		if (activeIndex < 0) return DEFAULT_COLOR;

		var segment = colorCurveSegments[activeIndex];
		var segStart = segment.startRate;
		var segEnd = if (activeIndex + 1 < colorCurveSegments.length) colorCurveSegments[activeIndex + 1].startRate else 1.0;

		var localT = if (segEnd <= segStart) 0. else (rate - segStart) / (segEnd - segStart);
		localT = Math.min(Math.max(localT, 0.), 1.);

		var curveValue = segment.curve.getValue(localT);
		return lerpColor(segment.startColor, segment.endColor, curveValue);
	}

	static inline function lerpColor(c1:Int, c2:Int, t:Float):Int {
		var a1 = (c1 >>> 24) & 0xFF;
		var a2 = (c2 >>> 24) & 0xFF;
		var r1 = (c1 >> 16) & 0xFF;
		var g1 = (c1 >> 8) & 0xFF;
		var b1 = c1 & 0xFF;
		var r2 = (c2 >> 16) & 0xFF;
		var g2 = (c2 >> 8) & 0xFF;
		var b2 = c2 & 0xFF;
		var r = Std.int(r1 + (r2 - r1) * t);
		var g = Std.int(g1 + (g2 - g1) * t);
		var b = Std.int(b1 + (b2 - b1) * t);
		var a = Std.int(a1 + (a2 - a1) * t);
		return (a << 24) | (r << 16) | (g << 8) | b;
	}

	function insertSorted(segments:Array<CurveSegment>, segment:CurveSegment):Void {
		var left = 0;
		var right = segments.length;
		while (left < right) {
			var mid = Std.int((left + right) / 2);
			if (segments[mid].startRate < segment.startRate)
				left = mid + 1;
			else
				right = mid;
		}
		segments.insert(left, segment);
	}
}
