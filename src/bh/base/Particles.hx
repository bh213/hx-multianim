package bh.base;

/**
	The particle emission pattern modes. See `ParticleGroup.emitMode`.
**/
enum PartEmitMode {
	/**
		A single Point, that emits in all directions.
		Parametrized with `emitDistance` and `emitDistanceRandom` which specify the distance from the emission point.
	**/
	Point(emitDistance:Float,  emitDistanceRandom:Float);
	/**
		A cone, parametrized with `emitAngle` and `emitDistance`.
	**/
	Cone(emitDistance:Float, emitDistanceRandom:Float, emitConeAngle:Float, emitConeAngleRandom:Float);
	/**
		A box, parametrized with `emitDist` and `emitDistY`.
	**/
	Box(width:Float, height:Float, emitConeAngle:Float, emitConeAngleRandom:Float, center:Bool);
	/**
		Emit from the edge of a circle/ring.
	**/
	Circle(radius:Float, radiusRandom:Float, emitConeAngle:Float, emitConeAngleRandom:Float);
	/**
		Emit along a named path. Particles spawn at random positions along the path.
	**/
	ManimPath(path:bh.paths.MultiAnimPaths.Path);
	/**
		Emit along a named path with velocity following the path tangent direction.
	**/
	ManimPathTangent(path:bh.paths.MultiAnimPaths.Path);
}

/**
	Force field types that can affect particles.
**/
enum ForceField {
	/**
		Attracts particles toward a point.
	**/
	Attractor(x:Float, y:Float, strength:Float, radius:Float);
	/**
		Repels particles from a point.
	**/
	Repulsor(x:Float, y:Float, strength:Float, radius:Float);
	/**
		Creates a spinning vortex effect.
	**/
	Vortex(x:Float, y:Float, strength:Float, radius:Float);
	/**
		Constant directional wind force.
	**/
	Wind(vx:Float, vy:Float);
	/**
		Turbulence/noise-based displacement.
	**/
	Turbulence(strength:Float, scale:Float, speed:Float);
	/**
		Guides particles toward a path and along its tangent direction.
		attractStrength pulls toward nearest point on path.
		flowStrength pushes along path's tangent direction.
	**/
	PathGuide(path:bh.paths.MultiAnimPaths.Path, attractStrength:Float, flowStrength:Float, radius:Float);
}

/**
	Sub-emitter trigger conditions.
**/
enum SubEmitTrigger {
	OnBirth;
	OnDeath;
	OnCollision;
	OnInterval(interval:Float);
}

/**
	Sub-emitter configuration.
**/
typedef SubEmitter = {
	var groupId:String;
	var trigger:SubEmitTrigger;
	var probability:Float;
	var inheritVelocity:Float;
	var offsetX:Float;
	var offsetY:Float;
	var burstCount:Int;
}

/**
	Animation state for particles (pre-extracted tiles from AnimSM).
**/
typedef ParticleAnimState = {
	var name:String;
	var tiles:Array<h2d.Tile>;
	var fps:Float;
	var startLifeRate:Float;
}

/**
	Collision/bounds behavior.
**/
enum BoundsMode {
	None;
	Kill;
	Bounce(damping:Float);
	Wrap;
}

@:access(bh.base.Particles.ParticleGroup)
@:nullSafety(Strict)
private class Particle extends h2d.SpriteBatch.BatchElement {

	var group : ParticleGroup;
	public var vx : Float = 0;
	public var vy : Float = 0;
	public var vSize : Float = 0;
	public var vr : Float = 0;
	public var maxLife : Float = 1;
	public var life : Float = 0;
	public var delay : Float = 0;

	// Set by init() when emitFilter rejects the particle. Suppresses OnBirth/OnDeath
	// sub-emitter triggers so rejections don't cascade into an explosive spawn loop.
	public var rejected : Bool = false;

	// For sub-emitter interval tracking
	public var lastSubEmitTime : Float = 0;

	// Unique seed for turbulence variation per particle
	public var noiseSeed : Float = 0;

	// Base scale for size curve calculations (per-particle)
	public var baseScaleX : Float = 1;
	public var baseScaleY : Float = 1;

	// Current AnimSM state index (for lifetime-driven animation states)
	public var currentAnimStateIndex : Int = 0;

	// Pin currentAnimStateIndex against the per-frame natural-advance loop.
	// Set by applyAnimEventOverride; cleared on init() (spawn/recycle) AND, when the
	// override is releasable (see below), one-shot in update() once lifetime progression
	// passes the end of the pinned state's window. Without the pin, an override that
	// targets a state with a startLifeRate lower than the natural-by-time index would
	// be clobbered on the very next tick — the impact / bounce anim would flicker for
	// one frame.
	public var animOverrideActive : Bool = false;

	// Distinguishes a "play-through" override (release the pin once the lifetime crosses
	// the end of the override target's window, so e.g. an onBounce → impact mid-life
	// trigger plays through once and then resumes lifetime-driven advance — otherwise a
	// long-lived bouncing particle would freeze on the impact frame forever) from a
	// "sticky" override (hold the pin until reinit). Set by applyAnimEventOverride: true
	// when the override fires while the target state's window is still current/ahead
	// (timeNormalized < overrideEnd), false when it targets a state whose window is
	// already in the past (a deliberate late-life override into an earlier state, which
	// must persist). onDeath needs no release either way — the particle recycles/frees.
	public var animOverrideReleasable : Bool = false;

	// Current color curve segment index (monotonic advance; avoids O(N) rescan per frame)
	public var currentColorSegmentIndex : Int = 0;

	// The particle's own colour, multiplied into the group's colour curve (or drawn as is
	// when the group has no colorStops): the group's `tint` when it is born, a burst's own
	// tint over that, and its parent's when a sub-emitter spawned it. 1, 1, 1 is no tint.
	public var tintR : Float = 1;
	public var tintG : Float = 1;
	public var tintB : Float = 1;

	public function new(group:ParticleGroup) {
		super(null);
		this.group = group;
		this.noiseSeed = group.rand() * 1000;
	}

	override function update(dt:Float):Bool {
		if (group.externallyDriven) {
			if (group._externalDt <= 0) return true;
			dt = group._externalDt;
		}
		if( delay > 0 ) {
			delay -= dt;
			if( delay <= 0 ){
				if (group.init(this)) {
					visible = true;
					group.triggerSubEmitters(this, OnBirth);
				} else {
					// Mirror burst path: rejected particles skip same-frame physics.
					// init() left visible=false / life=maxLife+1 / rejected=true; the
					// next update will free this particle through the rejection
					// short-circuit below — without paying for a physics tick.
					return true;
				}
			}
			else {
				visible = false;
				return true;
			}
		}

		// Short-circuit filter-rejected particles before physics. init() marked
		// this particle dead (life=maxLife+1, rejected=true, visible=false); the
		// burst / delayed-init paths deferred cleanup to this tick. Run the same
		// emitLoop/non-loop free logic the lifecycle branch uses, but skip the
		// full physics block (gravity, force fields, position, rotation, size,
		// alpha, color, sprite anim, bounds) that would otherwise execute on a
		// particle already known to be dead.
		if (rejected) {
			if (group.emitLoop) {
				if (group.shutdownActive && group.liveCount > group.shutdownTargetCount) {
					group.liveCount--;
					group.freeParticles.push(this);
					return false;
				}
				if (!group.init(this)) {
					group.liveCount--;
					group.freeParticles.push(this);
					return false;
				}
				delay = 0;
				return true;
			}
			group.liveCount--;
			group.freeParticles.push(this);
			return false;
		}

		var timeNormalized = life / maxLife;

		// Apply velocity curve if defined
		var velocityMult = group.getVelocityCurveValue(timeNormalized);

		// Base velocity changes
		var dv = Math.pow(1 + group.speedIncr, dt);
		vx *= dv;
		vy *= dv;

		// Apply gravity. Screen convention (matches the .manim direction
		// constants): 0 = right, π/2 = down — direction vector is (cos, sin).
		vx += group.gravity * dt * group.cosGravityAngle;
		vy += group.gravity * dt * group.sinGravityAngle;

		// Apply force fields
		group.applyForceFields(this, dt);

		// Update position with velocity curve modifier + shutdown speed
		var effectiveVx = vx * velocityMult * group.shutdownSpeedMult;
		var effectiveVy = vy * velocityMult * group.shutdownSpeedMult;

		x += effectiveVx * dt;
		y += effectiveVy * dt;
		life += dt;

		// Rotation
		if( group.rotAuto )
			rotation = Math.atan2(effectiveVy, effectiveVx) - group.forwardAngle + life * vr;
		else
			rotation += vr * dt;

		// Size with curve support + shutdown size
		var sizeMult = group.getSizeCurveValue(timeNormalized) * group.shutdownSizeMult;
		if (group.incrX)
			baseScaleX *= Math.pow(1 + vSize, dt);
		if (group.incrY)
			baseScaleY *= Math.pow(1 + vSize, dt);
		// Apply curve multiplier to base scale
		scaleX = baseScaleX * sizeMult;
		scaleY = baseScaleY * sizeMult;

		// Alpha fade + shutdown alpha
		if( timeNormalized < group.fadeIn )
			alpha = Math.pow(timeNormalized / group.fadeIn, group.fadePower);
		else if( timeNormalized > group.fadeOut )
			alpha = Math.pow((1 - timeNormalized) / (1 - group.fadeOut), group.fadePower);
		else
			alpha = 1;
		alpha *= group.shutdownAlphaMult;

		// Color interpolation — advance the cached segment index forward as rate crosses
		// each segment's startRate. Rate is monotonic during a particle's lifetime, so the
		// index never moves backwards; init() resets it to 0 on spawn/recycle.
		if (group.colorEnabled) {
			var segs = group.colorCurveSegments;
			var segCount = segs.length;
			if (segCount > 0) {
				var segIdx = currentColorSegmentIndex;
				while (segIdx + 1 < segCount && segs[segIdx + 1].startRate <= timeNormalized)
					segIdx++;
				currentColorSegmentIndex = segIdx;
				var segment = segs[segIdx];
				var segStart = segment.startRate;
				var segEnd = if (segIdx + 1 < segCount) segs[segIdx + 1].startRate else 1.0;
				var localT = if (segEnd <= segStart) 0. else (timeNormalized - segStart) / (segEnd - segStart);
				if (localT < 0) localT = 0;
				else if (localT > 1) localT = 1;
				var curveValue = segment.curve.getValue(localT);
				var col = group.lerpColor(segment.startColor, segment.endColor, curveValue);
				r = ((col >> 16) & 0xFF) / 255.0 * tintR;
				g = ((col >> 8) & 0xFF) / 255.0 * tintG;
				b = (col & 0xFF) / 255.0 * tintB;
			}
		} else {
			r = tintR;
			g = tintG;
			b = tintB;
		}

		// Sprite animation
		if (group.animStates.length > 0) {
			// AnimSM-driven: find active state by lifetime rate
			var stateIdx = currentAnimStateIndex;
			// An event override (e.g. onBounce → "impact") pins the state so the next
			// natural-advance pass can't immediately clobber it. A releasable (play-through)
			// pin is one-shot: release it once lifetime progression passes the END of the
			// pinned state's window, so the impact anim plays through once and then resumes
			// lifetime-driven advance. Without this release a long-lived bouncing particle
			// would freeze on the impact frame forever (localT clamps to 1.0) and never reach
			// its dying state. A non-releasable (sticky) pin — an override fired into a state
			// whose window is already in the past — holds until reinit. See animOverrideReleasable.
			if (animOverrideActive && animOverrideReleasable) {
				var overrideEnd = if (stateIdx + 1 < group.animStates.length) group.animStates[stateIdx + 1].startLifeRate else 1.0;
				if (timeNormalized >= overrideEnd) animOverrideActive = false;
			}
			// Skip the natural advance while an event override is still pinned —
			// otherwise the monotonic-forward walk would clobber overrides that target
			// a state earlier than the natural-by-time index.
			if (!animOverrideActive) {
				while (stateIdx + 1 < group.animStates.length && timeNormalized >= group.animStates[stateIdx + 1].startLifeRate) {
					stateIdx++;
				}
			}
			currentAnimStateIndex = stateIdx;
			var animState = group.animStates[stateIdx];
			if (animState.tiles.length > 0) {
				// Compute local time within this state
				var stateStart = animState.startLifeRate;
				var stateEnd = if (stateIdx + 1 < group.animStates.length) group.animStates[stateIdx + 1].startLifeRate else 1.0;
				var localT = if (stateEnd <= stateStart) 0. else (timeNormalized - stateStart) / (stateEnd - stateStart);
				localT = Math.min(Math.max(localT, 0.), 1.);
				var frameIndex = Std.int(localT * animState.tiles.length) % animState.tiles.length;
				t = animState.tiles[frameIndex];
			}
		} else if (group.animationRepeat > 0 && group.tiles.length > 1) {
			var animProgress = timeNormalized * group.animationRepeat;
			var frameIndex = Std.int(animProgress * group.tiles.length) % group.tiles.length;
			t = group.tiles[frameIndex];
		}

		// Bounds checking
		if (group.boundsMode != None) {
			if (!group.checkBounds(this)) {
				if (group.emitLoop) {
					if (group.shutdownActive && group.liveCount > group.shutdownTargetCount) {
						group.liveCount--;
						group.freeParticles.push(this);
						return false;
					}
					if (!group.init(this)) {
						// Recycle rejected by emitFilter — free instead of cycling
						// the rejected particle through init() forever.
						group.liveCount--;
						group.freeParticles.push(this);
						return false;
					}
					delay = 0;
					// Skip lifecycle check — local timeNormalized is now stale
					// relative to the freshly reset life, and would otherwise
					// double-init if the pre-update value was already > 1.
					return true;
				} else {
					group.liveCount--;
					group.freeParticles.push(this);
					return false;
				}
			}
		}

		// Sub-emitter interval check (skip rejected — they're dead pending cleanup;
		// life=maxLife+1 would otherwise trip every reasonable interval since
		// lastSubEmitTime starts at 0). Mirrors the !rejected guard on OnDeath below.
		if (!rejected)
			group.checkIntervalSubEmitters(this, timeNormalized);

		// Lifecycle
		if( timeNormalized > 1 ) {
			// Trigger OnDeath sub-emitters (skip for filter-rejected particles
			// to avoid an explosive spawn loop at the rejection boundary).
			if (!rejected) {
				group.triggerSubEmitters(this, OnDeath);
				group.applyAnimEventOverride(this, "onDeath");
			}

			if( group.emitLoop ) {
				if (group.shutdownActive && group.liveCount > group.shutdownTargetCount) {
					group.liveCount--;
					group.freeParticles.push(this);
					return false;
				}
				if (!group.init(this)) {
					// Recycle rejected by emitFilter — free instead of cycling
					// the rejected particle through init() forever (init resets
					// rejected=false on entry then sets it back to true on
					// reject, so the rejected flag never sticks across cycles).
					group.liveCount--;
					group.freeParticles.push(this);
					return false;
				}
				delay = 0;
			} else {
				group.liveCount--;
				group.freeParticles.push(this);
				return false;
			}
		}
		return true;
	}

}

/**
	An emitter of a single particle group. Part of `Particles` simulation system.
**/
@:access(h2d.SpriteBatch)
@:access(h2d.Object)
@:allow(bh.base.Particles)
@:allow(bh.multianim.MultiAnimBuilder)
@:nullSafety(Strict)
class ParticleGroup {

	/**
		Random number generator function returning values in [0, 1) range.
		Override to inject a deterministic random source (e.g. for testing).
	**/
	public var randomFunc : () -> Float = () -> hxd.Math.random();

	/**
		Optional filter called after a particle's world position is computed.
		Return true to keep the particle, false to discard it.
		Works for both relative and non-relative groups (world position is computed for the check).
	**/
	public var emitFilter : Null<(x:Float, y:Float) -> Bool> = null;

	inline function rand():Float return randomFunc();
	inline function srand():Float return randomFunc() * 2.0 - 1.0;
	inline function randInt(n:Int):Int return Std.int(randomFunc() * n);

	final parts : Particles;
	final batch : h2d.SpriteBatch;
	var tiles : Array<h2d.Tile>;

	var started = false;
	var globalTime : Float = 0;
	var _scratch : FPoint = new FPoint(0, 0);
	/**
		The group name.
	**/
	public final id : String;
	/**
		Disabling the group immediately removes it from rendering and resets it's state.
	**/
	public var enabled(default, null) : Bool = true;
	/**
		When true, the group does not auto-update from the render loop.
		Use `advanceTime(dt)` to drive the simulation manually.
	**/
	public var externallyDriven : Bool = false;
	var _externalDt : Float = 0;
	/**
		Configures blending mode for this group.
	**/
	public var blendMode(default, set) : h2d.BlendMode = Alpha;

	/**
		Maximum number of particles alive at a time.
	**/
	public var nparts(default, null) : Int 		= 100;
	/**
		Initial particle X offset.
	**/
	public var dx(default, null) : Int 			= 0;
	/**
		Initial particle Y offset.
	**/
	public var dy(default, null) : Int 			= 0;

	/**
		If enabled, group will emit new particles indefinitely maintaining number of particles at `ParticleGroup.nparts`.
	**/
	public var emitLoop(default, null) : Bool 	= true;
	/**
		The pattern in which particles are emitted. See individual `PartEmitMode` values for more details.
	**/
	public var emitMode(default, null):PartEmitMode = Point(0., 50.);
	/**
		When enabled, particle rotation will match the particle movement direction angle.
	**/
	public var emitDirectionAsAngle(default, null) : Bool = false;
	/**
		Randomized synchronization delay before particle appears after being emitted.

		Usage note for non-relative mode: Particle will use configuration that was happened at time of emission, not when delay timer runs out.
	**/
	public var emitSync(default, null) : Float	= 0;
	/**
		Fixed delay before particle appears after being emitted.

		Usage note for non-relative mode: Particle will use configuration that was happened at time of emission, not when delay timer runs out.
	**/
	public var emitDelay(default, null) : Float	= 0;

	/**
		Initial particle size.
	**/
	public var size(default, null) : Float		= 1;
	/**
		If set, particle will change it's size with time.
	**/
	public var sizeIncr(default, null) : Float	= 0;
	/**
		If enabled, particle will increase on X-axis with `sizeIncr`.
	**/
	public var incrX(default, null) : Bool		= true;
	/**
		If enabled, particle will increase on Y-axis with `sizeIncr`.
	**/
	public var incrY(default, null) : Bool		= true;
	/**
		Additional random size increase when particle is created.
	**/
	public var sizeRand(default, null) : Float	= 0;

	/**
		Initial particle lifetime.
	**/
	public var life(default, null) : Float		= 1;
	/**
		Additional random lifetime increase when particle is created.
	**/
	public var lifeRand(default, null) : Float	= 0;

	/**
		Initial particle velocity.
	**/
	public var speed(default, null) : Float			= 50.;
	/**
		Additional random velocity increase when particle is created.
	**/
	public var speedRand(default, null) : Float		= 0;
	/**
		If set, particle velocity will change over time.
	**/
	public var speedIncr(default, null) : Float		= 0;
	/**
		Gravity applied to the particle.
	**/
	public var gravity(default, null) : Float		= 0;
	/**
		The gravity angle in radians. Screen convention matching the .manim
		direction constants: `0` points right, `π/2` points down (the default).
	**/
	public var gravityAngle(default, set) : Float 	= Math.PI / 2;
	var cosGravityAngle : Float = 0.0;  // cos(π/2) = 0 — no sideways drift by default
	var sinGravityAngle : Float = 1.0;  // sin(π/2) = 1 — default gravity falls down

	/**
		Initial particle rotation.
	**/
	public var rotInit(default, null) : Float	= 0;
	/**
		Initial rotation speed of the particle.
	**/
	public var rotSpeed(default, null) : Float	= 0;
	/**
		Additional random rotation speed when particle is created.
	**/
	public var rotSpeedRand(default, null):Float = 0;
	/**
		If enabled, particles will be automatically rotated in the direction of particle velocity.
	**/
	public var rotAuto							= false;
	/**
		Forward angle offset in radians for rotateAuto. Default 0 means sprite faces right.
	**/
	public var forwardAngle : Float				= 0;

	/**
		The time in seconds during which particle alpha fades in after being emitted.
	**/
	public var fadeIn : Float					= 0.2;
	/**
		The time in seconds at which particle will start to fade out before dying. Fade out time can be calculated with `lifetime - fadeOut`.
	**/
	public var fadeOut : Float					= 0.8;
	/**
		The exponent of the alpha transition speed on fade in and fade out.
	**/
	public var fadePower : Float				= 1;

	/**
		The amount of times the animations will loop during lifetime.
		Settings it to 0 will stop the animation playback and each particle will have a random frame assigned at emission time.
	**/
	public var animationRepeat(default,null) : Float	= 1;
	
	
	/**
		When enabled, causes particles to always render relative to the emitter position.
	**/
	public var isRelative(default, null) : Bool = true;

	// ========== NEW FEATURES ==========

	// ----- Color Interpolation -----
	/**
		A colour every particle born from now on is multiplied by (0xRRGGBB), over the group's
		`colorStops` or, with none, as its colour: one `sparks` group drawn in every brick's
		colour, an exhaust group in each ship's. Null is none. A burst's own tint
		(`emitBurstAt(…, tint)`) wins over it for the burst's particles; the particles already
		alive keep the tint they were born with.
	**/
	public var tint : Null<Int> = null;

	/**
		Enable color interpolation over particle lifetime.
	**/
	public var colorEnabled(default, null) : Bool = false;
	/**
		Color curve segments sorted by startRate. Uses AnimatedPath-style per-segment interpolation.
	**/
	var colorCurveSegments : Array<{startRate:Float, curve:bh.paths.Curve.ICurve, startColor:Int, endColor:Int}> = [];

	/** Add a color curve segment with per-segment start/end colors. Sorted by startRate. */
	public function addColorCurveSegment(startRate:Float, curve:bh.paths.Curve.ICurve, startColor:Int, endColor:Int):Void {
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
		colorEnabled = true;
	}

	// ----- Force Fields -----
	/**
		Array of force fields affecting this particle group. Mutable at runtime.
	**/
	public var forceFields : Array<ForceField> = [];

	public function addForceField(ff:ForceField):Void {
		forceFields.push(ff);
	}

	public function removeForceFieldAt(index:Int):Void {
		forceFields.splice(index, 1);
	}

	public function clearForceFields():Void {
		forceFields = [];
	}

	// ----- Curves -----
	/**
		Velocity multiplier curve over lifetime. null = no curve (constant 1.0).
	**/
	public var velocityCurve : Null<bh.paths.Curve.ICurve> = null;
	/**
		Size multiplier curve over lifetime. null = no curve (constant 1.0).
	**/
	public var sizeCurve : Null<bh.paths.Curve.ICurve> = null;

	// ----- Bounds/Collision -----
	/**
		How particles behave at boundaries.
	**/
	public var boundsMode(default, null) : BoundsMode = None;
	/**
		Boundary rectangle - minX. Defaults to -infinity (no box) so line-only
		bounds configurations are not clipped by an implicit box.
	**/
	public var boundsMinX(default, null) : Float = Math.NEGATIVE_INFINITY;
	/**
		Boundary rectangle - maxX. Defaults to +infinity (no box).
	**/
	public var boundsMaxX(default, null) : Float = Math.POSITIVE_INFINITY;
	/**
		Boundary rectangle - minY. Defaults to -infinity (no box).
	**/
	public var boundsMinY(default, null) : Float = Math.NEGATIVE_INFINITY;
	/**
		Boundary rectangle - maxY. Defaults to +infinity (no box).
	**/
	public var boundsMaxY(default, null) : Float = Math.POSITIVE_INFINITY;
	/**
		Line bounds. Each line has endpoints (x1,y1)-(x2,y2) and a precomputed outward normal (nx,ny).
		Particles on the normal side are in-bounds; those on the opposite side are out-of-bounds.
	**/
	public var boundsLines : Array<{x1:Float, y1:Float, x2:Float, y2:Float, nx:Float, ny:Float}> = [];

	/**
		Sets the bounds after the group is built: how particles meet them and the box, a side left
		out (null) unbounded. A line only the game knows (a level's water, its floor) kills there,
		and the particles' `oncollision` sub-emitters fire at it. Lines (`addBoundsLine`) are kept;
		`clearBoundsLines()` takes them away. Read on every update, so it applies at once.
	**/
	public function setBounds(mode:BoundsMode, ?minX:Float, ?maxX:Float, ?minY:Float, ?maxY:Float):Void {
		boundsMode = mode;
		boundsMinX = minX ?? Math.NEGATIVE_INFINITY;
		boundsMaxX = maxX ?? Math.POSITIVE_INFINITY;
		boundsMinY = minY ?? Math.NEGATIVE_INFINITY;
		boundsMaxY = maxY ?? Math.POSITIVE_INFINITY;
	}

	/** Takes away every line boundary (`addBoundsLine`). */
	public function clearBoundsLines():Void {
		boundsLines.resize(0);
	}

	/**
		Sets the speed particles are born with after the group is built, and its random part when
		given (`speed * (1 + random * speedRand)`). Particles already alive keep theirs.
	**/
	public function setSpeed(speed:Float, ?speedRand:Float):Void {
		this.speed = speed;
		if (speedRand != null)
			this.speedRand = speedRand;
	}

	/** Add a line boundary. The "out" side is the left side of the direction from (x1,y1) to (x2,y2). */
	public function addBoundsLine(x1:Float, y1:Float, x2:Float, y2:Float):Void {
		var dx = x2 - x1;
		var dy = y2 - y1;
		var len = Math.sqrt(dx * dx + dy * dy);
		if (len < 1e-10) return;
		// Left-hand normal (outward = "kill" side)
		var nx = dy / len;
		var ny = -dx / len;
		boundsLines.push({x1: x1, y1: y1, x2: x2, y2: y2, nx: nx, ny: ny});
	}

	// ----- Sub-emitters -----
	/**
		Array of sub-emitter configurations.
	**/
	public var subEmitters(default, null) : Array<SubEmitter> = [];

	// ----- AnimSM Tile Source -----
	/**
		Animation states for particles, sorted by startLifeRate. When set, overrides simple tile animation.
	**/
	public var animStates : Array<ParticleAnimState> = [];
	/**
		Event-driven animation overrides. Maps trigger name ("onBounce", "onDeath") to anim state index.
	**/
	public var animEventOverrides : Map<String, Int> = new Map();

	// ----- AnimatedPath Integration -----
	/**
		Attached animated path — emitter position tracks this path.
	**/
	public var attachedPath : Null<bh.paths.AnimatedPath> = null;
	/**
		Spawn curve — modulates emission rate over attached path's lifetime.
	**/
	public var spawnCurve : Null<bh.paths.Curve.ICurve> = null;

	/** Accumulator for dynamic emission when spawnCurve is active. */
	var emissionAccumulator : Float = 0;

	// ----- Shutdown -----
	/**
		Configured shutdown duration (from .manim or API). Used as default when `shutdown()` is called without arguments.
	**/
	public var shutdownDuration(default, null) : Float = 0;
	/**
		Count curve for shutdown — maps shutdown progress (0..1) to "how much shutdown has progressed" (0..1).
		The alive fraction is `1.0 - curve(t)`. Standard easings work intuitively:
		easeOutQuad = fast initial die-off, easeInQuad = slow start then rapid.
		null = linear (default).
	**/
	public var shutdownCountCurve : Null<bh.paths.Curve.ICurve> = null;
	/**
		Alpha multiplier curve for shutdown. Same convention: `mult = 1.0 - curve(t)`.
	**/
	public var shutdownAlphaCurve : Null<bh.paths.Curve.ICurve> = null;
	/**
		Size multiplier curve for shutdown. Same convention: `mult = 1.0 - curve(t)`.
	**/
	public var shutdownSizeCurve : Null<bh.paths.Curve.ICurve> = null;
	/**
		Speed multiplier curve for shutdown. Same convention: `mult = 1.0 - curve(t)`.
	**/
	public var shutdownSpeedCurve : Null<bh.paths.Curve.ICurve> = null;

	/** Whether shutdown is currently active. */
	var shutdownActive : Bool = false;
	/** Set by shutdown(). A burst-driven group (nparts == 0) keeps its Particles container alive
	 *  while idle between bursts; once shut down, its empty batch lets the container end. */
	var shutdownRequested : Bool = false;
	/** Elapsed time since shutdown started. */
	var shutdownTime : Float = 0;
	/** Active shutdown duration (from shutdown() call or configured default). */
	var shutdownActiveDuration : Float = 0;
	/** Number of particles currently alive in the batch. */
	var liveCount : Int = 0;

	/**
		Pool of dead Particle instances available for reuse.
		Populated when a particle returns false from update() (non-loop death, bounds kill,
		or shutdown trim); drained by `allocParticle()` on the next emit. Looping particles
		that recycle in-place via `init(this)` never enter this list.

		Safe to reuse: when `update()` returns false, `SpriteBatch.sync()` calls `e.remove()`
		which delinks the element via `batch.delete(this)` and clears `e.batch` — so by the
		time `allocParticle()` pops a recycled particle, it is no longer in the batch's
		linked list and can be re-added cleanly via `batch.add(p)`.
	**/
	var freeParticles : Array<Particle> = [];

	/** Pop a recycled Particle from the free list, or allocate a fresh one.
		The pool is drained by every `start()` / `emitBurstAt()`; `init(p)` resets the
		bulk of per-particle state (life, position, velocity, color, anim/segment indices)
		so recycled particles start each lifetime cleanly. */
	function allocParticle():Particle {
		if (freeParticles.length > 0) {
			var p = freeParticles.pop();
			if (p != null) return p;
		}
		return new Particle(this);
	}

	// Precomputed per-frame shutdown values (updated in updateTime)
	var shutdownTargetCount : Int = 0;
	// Population baseline captured at shutdown() time. Uses max(nparts, liveCount) so
	// burst-only groups (nparts == 0) and burst-overflowed groups (liveCount > nparts)
	// shape correctly — using nparts alone would collapse shutdownTargetCount to 0
	// (or to nparts) on the first updateTime, ignoring the configured curve.
	var shutdownInitialCount : Int = 0;
	var shutdownAlphaMult : Float = 1.0;
	var shutdownSizeMult : Float = 1.0;
	var shutdownSpeedMult : Float = 1.0;

	inline function set_blendMode(v) { batch.blendMode = v; return blendMode = v; }
	
	inline function set_gravityAngle(v : Float) {
		cosGravityAngle = Math.cos(v);
		sinGravityAngle = Math.sin(v);
		return gravityAngle = v;
	}
	/**
		Create a new particle group instance.
		@param p The parent Particles instance. Group does not automatically adds itself to the Particles.
	**/
	@:nullSafety(Off)
	public function new(id:String, p:Particles, tiles:Array<h2d.Tile>) {
		this.id = id;
		this.parts = p;
		this.tiles = tiles;
		batch = new h2d.SpriteBatch(null, p);
		batch.visible = false;
		batch.hasRotationScale = true;
		batch.hasUpdate = true;
	}

	function start():Void {
		batch.clear();
		started = true;
		globalTime = 0;
		liveCount = nparts;
		for( i in 0...nparts ) {
			var p = allocParticle();
			p.delay = rand() * life * (1 - emitSync) + emitDelay;
			if (p.delay <= 0) {
				if (init(p)) {
					p.visible = true;
					triggerSubEmitters(p, OnBirth);
				}
			} else {
				// Not born yet: no tile until init() runs, so it must not be drawn. update()
				// hides a waiting particle too, but an externally driven group's update()
				// returns before that until its next advanceTime(), and a group started by
				// Particles.sync() is drawn before then (a second render in the same frame).
				p.visible = false;
			}
			batch.add(p);
		}
	}

	/**
		Emit a burst of particles at a specific position with optional inherited velocity.
		Creates particles on-the-fly and adds them to the batch. `tint` (0xRRGGBB) colours
		the burst's particles: multiplied into the group's `colorStops`, or their colour when
		the group has none; null leaves them the group's `tint`, if any.
	**/
	public function emitBurstAt(atX:Float, atY:Float, inheritVx:Float, inheritVy:Float, count:Int, ?tint:Int):Void {
		if (tint == null)
			emitBurstTinted(atX, atY, inheritVx, inheritVy, count, -1, -1, -1);
		else
			emitBurstTinted(atX, atY, inheritVx, inheritVy, count, ((tint >> 16) & 0xFF) / 255.0, ((tint >> 8) & 0xFF) / 255.0, (tint & 0xFF) / 255.0);
	}

	/**
		The burst with its tint as floats; a negative tint is none (the group's `tint`, or the
		parent's for a sub-emitter, stands). Sub-emitters pass their parent's through here.
	**/
	function emitBurstTinted(atX:Float, atY:Float, inheritVx:Float, inheritVy:Float, count:Int, tintR:Float, tintG:Float, tintB:Float):Void {
		if (!started) {
			// Note: batch.visible must stay false — group batches are children of
			// the Particles object but are drawn explicitly in Particles.draw();
			// a visible batch would be rendered a second time by the child pass.
			if (nparts > 0) {
				// A group of its own particles starts as sync() would have: sync() starts only a
				// group not started yet, so marking it started here left it without them for good.
				// Switched off, it is left for sync() to start once it is on (which clears the
				// burst, never drawn while it was off).
				if (enabled)
					start();
			} else {
				started = true;
				globalTime = 0;
			}
		}
		for (i in 0...count) {
			var p = allocParticle();
			var accepted = init(p);
			if (accepted) {
				// Apply burst-position offset only to live particles. Rejected
				// particles are already marked dead by init(); writing the offset
				// onto them would just clobber the rejection-state position/velocity
				// that the next-update rejection short-circuit relies on observing.
				p.x += atX;
				p.y += atY;
				p.vx += inheritVx;
				p.vy += inheritVy;
				if (tintR >= 0) {
					p.tintR = tintR;
					p.tintG = tintG;
					p.tintB = tintB;
				}
				p.visible = true;
				triggerSubEmitters(p, OnBirth);
			}
			batch.add(p);
			// Count every batched particle so the rejection short-circuit (or
			// death-branch) decrement balances out. Stillborn (filter-rejected)
			// particles still hit update() — via the rejected short-circuit at the
			// top of Particle.update — which performs the matching liveCount--.
			// Gating the increment on `accepted` would drift liveCount negative
			// across rejection-heavy bursts and poison shutdownTargetCount
			// (= liveCount at shutdown()).
			liveCount++;
		}
	}

	/**
		Emit a burst of particles at the emitter's current position.
	**/
	public function emitBurst(count:Int, ?tint:Int):Void {
		emitBurstAt(0, 0, 0, 0, count, tint);
	}

	/**
		Gracefully stop a looping emitter. Existing particles finish their lifecycle naturally.

		Without duration: sets `emitLoop = false` — particles die at their natural rate.
		With duration: activates a timed shutdown that curves particle count (and optionally alpha/size/speed)
		over the specified duration. Particles that reach end-of-life during shutdown are selectively
		not recycled based on the count curve. After the curve reaches zero, remaining particles
		enter natural die-off.

		No-op on non-looping groups, apart from marking a burst-driven group (`nparts == 0`) done so
		its `Particles` container ends once its particles die. `emitBurstAt()` still works after shutdown.

		@param duration Shutdown duration in seconds. null or 0 = instant (emitLoop = false).
		@param curve Count curve override. null = use configured `shutdownCountCurve`, or linear default.
	**/
	public function shutdown(?duration:Float, ?curve:bh.paths.Curve.ICurve):Void {
		shutdownRequested = true;
		if (!emitLoop) return;
		final dur = duration != null ? duration : shutdownDuration;
		if (dur <= 0) {
			emitLoop = false;
			return;
		}
		shutdownActive = true;
		shutdownTime = 0;
		shutdownActiveDuration = dur;
		if (curve != null) shutdownCountCurve = curve;
		// Precompute initial values
		shutdownTargetCount = liveCount;
		shutdownInitialCount = liveCount > nparts ? liveCount : nparts;
		shutdownAlphaMult = 1.0;
		shutdownSizeMult = 1.0;
		shutdownSpeedMult = 1.0;
	}

	/** Whether this group is currently in the shutdown phase. */
	public function isShuttingDown():Bool {
		return shutdownActive;
	}

	/** Get shutdown progress as 0..1 (0 = just started, 1 = complete). Returns 0 if not shutting down. */
	public function getShutdownRate():Float {
		if (!shutdownActive) return 0;
		return Math.min(shutdownTime / shutdownActiveDuration, 1.0);
	}

	// Returns true if the particle was accepted, false if the emitFilter rejected it.
	// Callers must gate OnBirth sub-emitter triggers on the return value, otherwise
	// rejections cascade into an explosive spawn loop at the rejection boundary.
	function init( p : Particle ):Bool {
		var g = this;
		p.rejected = false;
		var size = g.size * (1 + srand() * g.sizeRand);
		srand(); // preserved to keep RNG determinism for reference snapshots
		var vrot = g.rotSpeed * (1 + rand() * g.rotSpeedRand) * (srand() < 0 ? -1 : 1);
		// lifeRandom past 1 can draw a factor below 0: such a particle lives the shortest time, not a
		// negative one (life / maxLife would never pass 1 and it would never die). Not 0 either, so
		// life / maxLife is a number on its first update
		var life = g.life * Math.max(1e-6, 1 + srand() * g.lifeRand);

		var speed = g.speed * (1 + srand() * g.speedRand);
		if( g.life == 0 )
			life = 1e10;
		p.x = dx;
		p.y = dy;

		switch( g.emitMode ) {

			case Point(emitDistance, emitdistanceRandom):
				p.vx = srand();
				p.vy = srand();
				var len = hxd.Math.sqrt(p.vx * p.vx + p.vy * p.vy);
				if (len > 0) speed *= 1 / len;

				final r = emitDistance + emitdistanceRandom * rand();
				p.x += p.vx * r;
				p.y += p.vy * r;

			case Cone(emitDistance, emitDistanceRandom, emitConeAngle, emitConeAngleRandom):
				final phi = hxd.Math.angle(emitConeAngle + emitConeAngleRandom * srand());
				p.vx = Math.cos(phi);
				p.vy = Math.sin(phi);

				final r = emitDistance + emitDistanceRandom * rand();
				p.x += p.vx * r;
				p.y += p.vy * r;

			case Box(width, height, emitConeAngle, emitConeAngleRandom, center):
				if (center) {
					p.x += width * (rand() - 0.5);
					p.y += height * (rand() - 0.5);
				} else {
					p.x += width * rand();
					p.y += height * rand();
				}

				final phi = hxd.Math.angle(emitConeAngle + emitConeAngleRandom * srand());
				p.vx = Math.cos(phi);
				p.vy = Math.sin(phi);

			case ManimPath(path):
				var rate = rand();
				path.getPointInto(rate, _scratch);
				p.x += _scratch.x;
				p.y += _scratch.y;
				// Random velocity direction
				p.vx = srand();
				p.vy = srand();
				var len = hxd.Math.sqrt(p.vx * p.vx + p.vy * p.vy);
				if (len > 0) speed *= 1 / len;

			case ManimPathTangent(path):
				var rate = rand();
				path.getPointInto(rate, _scratch);
				p.x += _scratch.x;
				p.y += _scratch.y;
				// Velocity follows path tangent
				var tangent = path.getTangentAngle(rate);
				p.vx = Math.cos(tangent);
				p.vy = Math.sin(tangent);

			case Circle(radius, radiusRandom, emitConeAngle, emitConeAngleRandom):
				var angle = rand() * Math.PI * 2;
				var r = radius + radiusRandom * rand();
				p.x += Math.cos(angle) * r;
				p.y += Math.sin(angle) * r;

				// If emitConeAngle is 0, emit outward from circle center
				var phi:Float;
				if (emitConeAngle == 0 && emitConeAngleRandom == 0) {
					phi = angle; // Radial outward
				} else {
					phi = hxd.Math.angle(emitConeAngle + emitConeAngleRandom * srand());
				}
				p.vx = Math.cos(phi);
				p.vy = Math.sin(phi);
		}

		p.scale = size;
		p.baseScaleX = size;
		p.baseScaleY = size;
		p.vSize = g.sizeIncr;
		p.vr = vrot;

		// Handle animation frame selection
		if (tiles.length > 0) {
			if (animationRepeat == 0 && tiles.length > 1) {
				// Random frame when animation is disabled
				p.t = tiles[randInt(tiles.length)];
			} else {
				p.t = tiles[0];
			}
		}

		p.vx *= speed;
		p.vy *= speed;
		p.life = 0;
		p.maxLife = life;
		p.lastSubEmitTime = 0;

		var initRot = emitDirectionAsAngle ? Math.atan2(p.vy, p.vx) : srand() * Math.PI * g.rotInit;
		p.rotation = initRot;

		// Initialize color from first color curve segment
		if (colorEnabled && colorCurveSegments.length > 0) {
			var initColor = colorCurveSegments[0].startColor;
			p.r = ((initColor >> 16) & 0xFF) / 255.0;
			p.g = ((initColor >> 8) & 0xFF) / 255.0;
			p.b = (initColor & 0xFF) / 255.0;
		}

		// The group's tint, or none: a recycled particle never keeps a burst's.
		final groupTint = tint;
		if (groupTint != null) {
			p.tintR = ((groupTint >> 16) & 0xFF) / 255.0;
			p.tintG = ((groupTint >> 8) & 0xFF) / 255.0;
			p.tintB = (groupTint & 0xFF) / 255.0;
		} else {
			p.tintR = 1;
			p.tintG = 1;
			p.tintB = 1;
		}

		// Reset per-particle monotonic caches so recycled particles restart at the
		// first segment / first anim state instead of getting stuck on the last one.
		p.currentColorSegmentIndex = 0;
		p.currentAnimStateIndex = 0;
		p.animOverrideActive = false;
		p.animOverrideReleasable = false;

		if ( !isRelative ) {
			var parts = this.parts;
			parts.syncPos(); // Ensure absolute transform is current before using absX/absY/mat*

			// Effective transform applied at emit. Without an anchor this is the parts
			// container's full absolute transform (legacy screen-space bake). With an
			// anchor it is R = worldAnchor⁻¹ ∘ parts.abs — i.e. parts' transform expressed
			// in worldAnchor's local frame, so emit positions, velocity, scale, and
			// rotation land in that frame and render-through-anchor recovers world-space.
			var rA = parts.matA;
			var rB = parts.matB;
			var rC = parts.matC;
			var rD = parts.matD;
			var rX = parts.absX;
			var rY = parts.absY;
			var anchor = this.parts.worldAnchor;
			if (anchor != null) {
				anchor.syncPos();
				var wa = anchor.matA, wb = anchor.matB, wc = anchor.matC, wd = anchor.matD;
				var det = wa * wd - wb * wc;
				var invDet = det != 0 ? 1.0 / det : 0.0;
				rA = (wd * parts.matA - wc * parts.matB) * invDet;
				rB = (wa * parts.matB - wb * parts.matA) * invDet;
				rC = (wd * parts.matC - wc * parts.matD) * invDet;
				rD = (wa * parts.matD - wb * parts.matC) * invDet;
				var dx = parts.absX - anchor.absX;
				var dy = parts.absY - anchor.absY;
				rX = (wd * dx - wc * dy) * invDet;
				rY = (wa * dy - wb * dx) * invDet;
			}

			var px = p.x;
			p.x = px * rA + p.y * rC + rX;
			p.y = px * rB + p.y * rD + rY;
			// Column norms = world lengths of the local x- and y-axes after the
			// effective transform. (Row norms only happen to coincide for pure
			// rotation or uniform scale.)
			var scX = Math.sqrt((rA * rA) + (rB * rB)) * size;
			var scY = Math.sqrt((rC * rC) + (rD * rD)) * size;
			p.scaleX = scX;
			p.scaleY = scY;
			p.baseScaleX = scX;
			p.baseScaleY = scY;
			var absRot = Math.atan2(rB, rA);
			p.rotation += absRot;

			var cos = Math.cos(absRot);
			var sin = Math.sin(absRot);
			px = p.vx;
			p.vx = px * cos - p.vy * sin;
			p.vy = px * sin + p.vy * cos;
		}

		// Apply emission filter — discard particles outside allowed regions
		var filter = emitFilter;
		if (filter != null) {
			// For relative particles, compute world position for the check
			var wx = p.x;
			var wy = p.y;
			if (isRelative) {
				var parts = this.parts;
				parts.syncPos();
				wx = p.x * parts.matA + p.y * parts.matC + parts.absX;
				wy = p.x * parts.matB + p.y * parts.matD + parts.absY;
			}
			if (!filter(wx, wy)) {
				p.visible = false;
				p.life = p.maxLife + 1;
				p.rejected = true;
				return false;
			}
		}
		return true;
	}

	// ========== Helper Functions ==========

	inline function lerpColor(c1:Int, c2:Int, t:Float):Int {
		var r1 = (c1 >> 16) & 0xFF;
		var g1 = (c1 >> 8) & 0xFF;
		var b1 = c1 & 0xFF;
		var r2 = (c2 >> 16) & 0xFF;
		var g2 = (c2 >> 8) & 0xFF;
		var b2 = c2 & 0xFF;
		var r = Std.int(r1 + (r2 - r1) * t);
		var g = Std.int(g1 + (g2 - g1) * t);
		var b = Std.int(b1 + (b2 - b1) * t);
		return (r << 16) | (g << 8) | b;
	}

	/**
		Get velocity curve value at normalized time.
	**/
	public function getVelocityCurveValue(t:Float):Float {
		return velocityCurve != null ? velocityCurve.getValue(t) : 1.0;
	}

	/**
		Get size curve value at normalized time.
	**/
	public function getSizeCurveValue(t:Float):Float {
		return sizeCurve != null ? sizeCurve.getValue(t) : 1.0;
	}

	/**
		Apply all force fields to a particle.
	**/
	public function applyForceFields(p:Particle, dt:Float):Void {
		var fields = forceFields;
		if (fields == null || fields.length == 0) return;

		for (ff in fields) {
			switch (ff) {
				case Attractor(fx, fy, strength, radius):
					applyPointForce(p, fx, fy, strength, radius, dt, false);

				case Repulsor(fx, fy, strength, radius):
					applyPointForce(p, fx, fy, strength, radius, dt, true);

				case Vortex(fx, fy, strength, radius):
					var dx = fx - p.x;
					var dy = fy - p.y;
					var dist = Math.sqrt(dx * dx + dy * dy);
					if (dist < radius && dist > 0) {
						var factor = (1 - dist / radius) * strength * dt;
						// Perpendicular force for rotation
						p.vx += -dy / dist * factor;
						p.vy += dx / dist * factor;
					}

				case Wind(wx, wy):
					p.vx += wx * dt;
					p.vy += wy * dt;

				case Turbulence(strength, scale, speed):
					// Simple noise-based turbulence using sine waves
					var time = globalTime * speed + p.noiseSeed;
					var noiseX = Math.sin(p.x * scale + time) * Math.cos(p.y * scale * 0.7 + time * 1.3);
					var noiseY = Math.cos(p.x * scale * 0.8 + time * 1.1) * Math.sin(p.y * scale + time);
					p.vx += noiseX * strength * dt;
					p.vy += noiseY * strength * dt;

				case PathGuide(path, attractStrength, flowStrength, radius):
					var closestRate = path.getClosestRateXY(p.x, p.y);
					path.getPointInto(closestRate, _scratch);
					var dx = _scratch.x - p.x;
					var dy = _scratch.y - p.y;
					var dist = Math.sqrt(dx * dx + dy * dy);
					if (dist < radius) {
						var falloff = (1.0 - dist / radius);
						// Attract toward path
						if (attractStrength != 0 && dist > 1e-6) {
							var af = falloff * attractStrength * dt / dist;
							p.vx += dx * af;
							p.vy += dy * af;
						}
						// Flow along tangent
						if (flowStrength != 0) {
							var tangent = path.getTangentAngle(closestRate);
							var ff = falloff * flowStrength * dt;
							p.vx += Math.cos(tangent) * ff;
							p.vy += Math.sin(tangent) * ff;
						}
					}
			}
		}
	}

	inline function applyPointForce(p:Particle, fx:Float, fy:Float, strength:Float, radius:Float, dt:Float, repel:Bool):Void {
		var dx = fx - p.x;
		var dy = fy - p.y;
		var dist = Math.sqrt(dx * dx + dy * dy);
		if (dist < radius && dist > 0) {
			var factor = (1 - dist / radius) * strength * dt / dist;
			if (repel) factor = -factor;
			p.vx += dx * factor;
			p.vy += dy * factor;
		}
	}

	/**
		Check bounds and handle collision/wrapping.
	**/
	public function checkBounds(p:Particle):Bool {
		switch (boundsMode) {
			case None:
				return true;

			case Kill:
				if (p.x < boundsMinX || p.x > boundsMaxX || p.y < boundsMinY || p.y > boundsMaxY) {
					triggerSubEmitters(p, OnCollision);
					return false;
				}
				// Check line bounds
				for (line in boundsLines) {
					var dot = (p.x - line.x1) * line.nx + (p.y - line.y1) * line.ny;
					if (dot < 0) {
						triggerSubEmitters(p, OnCollision);
						return false;
					}
				}
				return true;

			case Bounce(damping):
				var collided = false;
				if (p.x < boundsMinX) {
					p.x = boundsMinX;
					p.vx = -p.vx * damping;
					collided = true;
				} else if (p.x > boundsMaxX) {
					p.x = boundsMaxX;
					p.vx = -p.vx * damping;
					collided = true;
				}
				if (p.y < boundsMinY) {
					p.y = boundsMinY;
					p.vy = -p.vy * damping;
					collided = true;
				} else if (p.y > boundsMaxY) {
					p.y = boundsMaxY;
					p.vy = -p.vy * damping;
					collided = true;
				}
				// Check line bounds
				for (line in boundsLines) {
					var dot = (p.x - line.x1) * line.nx + (p.y - line.y1) * line.ny;
					if (dot < 0) {
						// Reflect velocity across line normal
						var vDot = p.vx * line.nx + p.vy * line.ny;
						p.vx = (p.vx - 2 * vDot * line.nx) * damping;
						p.vy = (p.vy - 2 * vDot * line.ny) * damping;
						// Push particle back to line surface
						p.x -= dot * line.nx;
						p.y -= dot * line.ny;
						collided = true;
					}
				}
				if (collided) {
					triggerSubEmitters(p, OnCollision);
					applyAnimEventOverride(p, "onBounce");
				}
				return true;

			case Wrap:
				// An axis with a side left out (setBounds) has no width to wrap across: left alone
				var width = boundsMaxX - boundsMinX;
				var height = boundsMaxY - boundsMinY;
				if (Math.isFinite(width) && width > 0) {
					if (p.x < boundsMinX) p.x += width;
					else if (p.x > boundsMaxX) p.x -= width;
				}
				if (Math.isFinite(height) && height > 0) {
					if (p.y < boundsMinY) p.y += height;
					else if (p.y > boundsMaxY) p.y -= height;
				}
				// Line bounds don't apply to wrap mode
				return true;
		}
	}

	/**
		Trigger sub-emitters with matching trigger condition.
	**/
	public function triggerSubEmitters(p:Particle, trigger:SubEmitTrigger):Void {
		var emitters = subEmitters;
		if (emitters == null || emitters.length == 0) return;

		for (se in emitters) {
			if (!matchesTrigger(se.trigger, trigger)) continue;
			if (rand() > se.probability) continue;

			// Find the sub-emitter group
			var subGroup = parts.getGroup(se.groupId);
			if (subGroup == null) continue;

			// Spawn particles from sub-group at parent particle's location, in its colour
			subGroup.emitBurstTinted(
				p.x + se.offsetX,
				p.y + se.offsetY,
				p.vx * se.inheritVelocity,
				p.vy * se.inheritVelocity,
				se.burstCount,
				p.tintR, p.tintG, p.tintB
			);
		}
	}

	function matchesTrigger(configured:SubEmitTrigger, actual:SubEmitTrigger):Bool {
		// Constructor-identity comparison: every matching arm was "same constructor"
		// (OnInterval ignored its payload). Avoids the per-call array that
		// `switch [configured, actual]` would allocate on this sub-emitter-event hot path.
		return Type.enumIndex(configured) == Type.enumIndex(actual);
	}

	/**
		Apply an event-driven animation override to a particle.
		If the trigger matches a registered override, switches the particle to that anim state.
	**/
	public function applyAnimEventOverride(p:Particle, triggerName:String):Void {
		var stateIndex = animEventOverrides.get(triggerName);
		if (stateIndex != null && stateIndex < animStates.length) {
			p.currentAnimStateIndex = stateIndex;
			// Pin against the next tick's natural-advance loop, which would otherwise
			// walk forward by lifetime rate and clobber the override on the very next
			// frame whenever the override targets an earlier state index.
			p.animOverrideActive = true;
			// Releasable (play-through) only when the override target's window is still
			// current/ahead at fire time. If lifetime has already passed the end of that
			// window (a deliberate late-life override into an earlier state), keep it sticky.
			final overrideEnd = if (stateIndex + 1 < animStates.length) animStates[stateIndex + 1].startLifeRate else 1.0;
			final timeNormalized = p.maxLife > 0 ? p.life / p.maxLife : 0.0;
			p.animOverrideReleasable = timeNormalized < overrideEnd;
			// Update tile immediately
			var animState = animStates[stateIndex];
			if (animState.tiles.length > 0) {
				p.t = animState.tiles[0];
			}
		}
	}

	/**
		Check and trigger interval-based sub-emitters.
	**/
	public function checkIntervalSubEmitters(p:Particle, timeNormalized:Float):Void {
		var emitters = subEmitters;
		if (emitters == null || emitters.length == 0) return;

		for (se in emitters) {
			switch (se.trigger) {
				case OnInterval(interval):
					if (p.life - p.lastSubEmitTime >= interval) {
						p.lastSubEmitTime = p.life;
						if (rand() <= se.probability) {
							var subGroup = parts.getGroup(se.groupId);
							if (subGroup != null) {
								subGroup.emitBurstTinted(
									p.x + se.offsetX,
									p.y + se.offsetY,
									p.vx * se.inheritVelocity,
									p.vy * se.inheritVelocity,
									se.burstCount,
									p.tintR, p.tintG, p.tintB
								);
							}
						}
					}
				case _:
			}
		}
	}

	/**
		Update global time, animated path tracking, and spawn curve emission.
	**/
	public function updateTime(dt:Float):Void {
		globalTime += dt;

		// Update shutdown state
		if (shutdownActive) {
			shutdownTime += dt;
			var rate = Math.min(shutdownTime / shutdownActiveDuration, 1.0);

			// Count curve: alive fraction = 1.0 - curveValue(rate)
			var countProgress = if (shutdownCountCurve != null) shutdownCountCurve.getValue(rate) else rate;
			var aliveFraction = Math.max(0, 1.0 - countProgress);
			shutdownTargetCount = Math.round(shutdownInitialCount * aliveFraction);

			// Multiplier curves
			if (shutdownAlphaCurve != null)
				shutdownAlphaMult = Math.max(0, 1.0 - shutdownAlphaCurve.getValue(rate));
			if (shutdownSizeCurve != null)
				shutdownSizeMult = Math.max(0, 1.0 - shutdownSizeCurve.getValue(rate));
			if (shutdownSpeedCurve != null)
				shutdownSpeedMult = Math.max(0, 1.0 - shutdownSpeedCurve.getValue(rate));

			// Once curve says 0 particles and duration elapsed, switch to natural die-off.
			// Reset the shutdown multipliers so any remaining live particles finish
			// their lifetime at full alpha/size/speed instead of inheriting terminal (~0) values.
			if (rate >= 1.0 && shutdownTargetCount <= 0) {
				emitLoop = false;
				shutdownActive = false;
				shutdownAlphaMult = 1.0;
				shutdownSizeMult = 1.0;
				shutdownSpeedMult = 1.0;
			}
		}

		// Update attached animated path. Gated on `enabled` so a disabled group does
		// not fire path events or trigger spawn-curve emission — matches start() and
		// draw(), which already skip disabled groups.
		if (attachedPath != null && enabled) {
			var state = attachedPath.update(dt);
			dx = Std.int(state.position.x);
			dy = Std.int(state.position.y);

			// Dynamic emission via spawn curve
			if (spawnCurve != null) {
				var rate = spawnCurve.getValue(state.rate);
				emissionAccumulator += rate * nparts * dt / life;
				while (emissionAccumulator >= 1.0) {
					emissionAccumulator -= 1.0;
					emitBurst(1);
				}
			}
		}
	}

	/**
		Manually advance the simulation by `dt` seconds.
		Use when `externallyDriven` is true.

		Multiple calls between renders accumulate: emission runs per call
		(each with its own `dt`), and the accumulated total is applied as
		a single physics step to live particles at the next `sync()`.
		The accumulator is zeroed in `Particles.draw()` once consumed.
	**/
	public function advanceTime(dt:Float):Void {
		if (!started && enabled) start();
		_externalDt += dt;
		updateTime(dt);
	}

}

/**
	A 2D particle system with wide range of customizability.

	The Particles instance can contain multiple `ParticleGroup` instances - each of which works independently from one another.

	To simplify designing of the particles [HIDE](https://github.com/HeapsIO/hide/) contains a dedicated 2D particle editor and
	stores the particle data in a JSON format, which then can be loaded with the `Particles.load` method:
	```haxe
	var part = new h2d.Particles();
	part.load(haxe.Json.parse(hxd.Res.my_parts_file.entry.getText()), hxd.Res.my_parts_file.entry.path);
	```
**/
@:access(h2d.SpriteBatch)
@:nullSafety(Strict)
class Particles extends h2d.Drawable {

	static inline var VERSION = 1;

	final groups : Map<String, ParticleGroup>;
	// Parallel insertion-ordered list iterated in sync()/draw(). Iterating a Map
	// on HL allocates a fresh hashmap iterator per for-in (~3 allocs); iterating
	// an Array compiles to an indexed loop with no per-call allocation. The Map
	// stays for O(1) id lookup in getGroup()/addGroup()/removeGroup().
	//
	// removeGroup() does an O(n) groupList.remove(g). Acceptable because: group
	// counts are tiny (<10 typical), remove is per-effect-cleanup not per-frame,
	// and draw() depends on stable insertion order for z-layering between groups
	// (swap-remove would visibly reshuffle). O(1) remove would require a doubly-
	// linked list, which costs cache locality on the per-frame draw/sync loop —
	// a worse trade than the linear scan it replaces.
	final groupList : Array<ParticleGroup> = [];

	// Set once any group's batch holds a live particle, cleared when onEnd() fires.
	// Gates onEnd() so a freshly-created container or a burst-only group
	// (nparts == 0, awaiting emitBurstAt) is not auto-removed on the first sync
	// just because no particles exist yet — distinguishes "not started" from "done" —
	// and so onEnd() fires once per live → empty transition, not on every idle frame.
	var hasEmittedAny:Bool = false;

	/**
		Designated world-space anchor for non-relative groups. When non-null, groups
		with `isRelative = false` bake emit positions into `worldAnchor`'s local frame
		(instead of full scene space) and render through `worldAnchor`'s transform.

		Use case: a per-emitter trail parented to a moving sprite. Set `worldAnchor`
		to the scene's world-root (the object below the camera). Trail particles spawn
		at the emitter's current world position, stay where spawned in world space,
		and follow camera pan/zoom correctly — instead of sliding against the world
		when the camera moves.

		Null (default) preserves legacy screen-space baking and identity draw.
	**/
	public var worldAnchor : Null<h2d.Object> = null;

	/**
		Create a new Particles instance.
		@param parent An optional parent `h2d.Object` instance to which Particles adds itself if set.
	**/
	public function new( ?parent:h2d.Object ) {
		super(parent);
		groups = [];
	}




	/**
		Add new particle group to the Particles.

		@returns Added ParticleGroup instance.
	**/
	public function addGroup( g : ParticleGroup ):ParticleGroup {
		if (groups.exists(g.id)) throw 'group ' + g.id + ' already exists';
		groups.set(g.id, g);
		groupList.push(g);
		return g;
	}

	/**
		Removes the group from the Particles.
	**/
	public function removeGroup( id:String ):Void {
		var g = groups.get(id);
		if (g != null) {
			g.batch.clear();
			g.batch.remove();
			g.freeParticles.resize(0);
			groupList.remove(g);
		}
		groups.remove(id);
	}

	/**
		Returns a group with a specified name or `null` if none found.
	**/
	public function getGroup( id : String ):Null<ParticleGroup> {
		return groups.get(id);
	}

	/**
		Set the random number generator function for all particle groups.
		The function should return values in [0, 1) range.
	**/
	public function setRandomFunc(func:() -> Float):Void {
		for (g in groupList) g.randomFunc = func;
	}

	/**
		Gracefully stop all groups. See `ParticleGroup.shutdown()` for details.
		The existing `onEnd()` callback fires automatically once the last particle
		across all groups dies (via the existing `sync()` check).

		@param duration Shutdown duration override. null = use each group's configured default.
		@param curve Count curve override. null = use each group's configured curve.
	**/
	public function shutdown(?duration:Float, ?curve:bh.paths.Curve.ICurve):Void {
		for (g in groupList) g.shutdown(duration, curve);
	}

	/**
		Manually advance all externally-driven groups by `dt` seconds.
	**/
	public function advanceTime(dt:Float):Void {
		for (g in groupList)
			if (g.externallyDriven)
				g.advanceTime(dt);
	}

	override function sync(ctx:h2d.RenderContext):Void {
		super.sync(ctx);
		var isDone = true;
		// Only a group that emits on its own (nparts > 0) or was shut down can finish the container.
		// A burst-driven group (count: 0 — emitBurst/emitBurstAt/sub-emitter bursts only) is idle,
		// not done, when its batch empties: a shared burst container must survive between bursts.
		var canEnd = false;
		var dt = ctx.elapsedTime;
		for( g in groupList ) {
			if ( !g.started && g.enabled ) g.start();
			if (!g.externallyDriven)
				g.updateTime(dt);
			if (g.batch.first != null) {
				isDone = false;
				hasEmittedAny = true;
			}
			if (g.nparts > 0 || g.shutdownRequested) canEnd = true;
		}
		if (isDone && hasEmittedAny && canEnd) {
			hasEmittedAny = false;
			onEnd();
		}
	}

	public dynamic function onEnd():Void {
		this.remove();
	}

	override function draw(ctx:h2d.RenderContext):Void {
		var old = blendMode;
		var realX : Float = absX;
		var realY : Float = absY;
		var realA : Float = matA;
		var realB : Float = matB;
		var realC : Float = matC;
		var realD : Float = matD;

		for( g in groupList )
			if( g.enabled ) {
				blendMode = g.batch.blendMode;
				if ( g.isRelative ) {
					g.batch.drawWith(ctx, this);
				} else {
					var anchor = worldAnchor;
					if (anchor != null) {
						anchor.syncPos();
						matA = anchor.matA;
						matB = anchor.matB;
						matC = anchor.matC;
						matD = anchor.matD;
						absX = anchor.absX;
						absY = anchor.absY;
					} else {
						matA = 1;
						matB = 0;
						matC = 0;
						matD = 1;
						absX = 0;
						absY = 0;
					}
					g.batch.drawWith(ctx, this);
					matA = realA;
					matB = realB;
					matC = realC;
					matD = realD;
					absX = realX;
					absY = realY;
				}
			}
		blendMode = old;
		for (g in groupList)
			if (g.externallyDriven) g._externalDt = 0;
	}

	/**
		Returns an Iterator of particle groups within Particles.
	**/
	public inline function getGroups():Iterator<ParticleGroup> {
		return groupList.iterator();
	}

}
