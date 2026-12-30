		package bh.paths;

import bh.multianim.CoordinateSystems;
import bh.multianim.CoordinateSystems.Coordinates;
import bh.multianim.MultiAnimParser;
import bh.multianim.MultiAnimBuilder;
import bh.base.FPoint;
using bh.base.TweenUtils;

enum PathType {
	Checkpoint(name:String);
	Line;
	Arc(center:FPoint, startAngle:Float, radius:Float, angleDelta:Float);
	Bezier3(control1:FPoint, control2:FPoint, control3:FPoint);
	Bezier4(control1:FPoint, control2:FPoint, control3:FPoint, control4:FPoint);
	Spiral(center:FPoint, startAngle:Float, radiusStart:Float, radiusEnd:Float, angleDelta:Float);
	Wave(amplitude:Float, wavelength:Float, count:Float, dirAngle:Float);
}

/** How to transform a path relative to start/end points. */
enum PathNormalization {
	/** Maps path's (0,0)→endpoint onto startPoint→endPoint via scale+rotation+translation.
	 *  Best for open paths with a clear start→end direction. */
	Stretch(startPoint:FPoint, endPoint:FPoint);

	/** Scales path so its extent fits targetDist, centers geometric midpoint between start and end.
	 *  Best for closed paths (circuit, star, circle). */
	FitCenter(startPoint:FPoint, endPoint:FPoint);

	/** No scaling. Translates path origin to position, rotates by angle (radians). */
	Anchor(position:FPoint, angle:Float);

	/** Scales path to fit inside the axis-aligned bounding box defined by topLeft→bottomRight.
	 *  No rotation — the two points define a rectangle. */
	FitBounds(topLeft:FPoint, bottomRight:FPoint);
}

@:nullSafety
class MultiAnimPaths {
	final pathDefs:PathsDef;
	final builder:MultiAnimBuilder;

	public function new(pathDefs:PathsDef, builder:MultiAnimBuilder) {
		this.pathDefs = pathDefs;
		this.builder = builder;
	}

	public function getPath(name:String, ?normalization:PathNormalization):Path {
		// Look up before touching builder state — the not-found throw must not leak the scratch map
		final def = pathDefs.get(name);
		if (def == null)
			throw 'path not found: $name';

		final oldIndexed = builder.indexedParams;
		builder.indexedParams = [];

		var gridCoordinateSystem:Null<GridCoordinateSystem> = null;
		var hexCoordinateSystem:Null<HexCoordinateSystem> = null;

		inline function resolveCoordinate(pos:Coordinates):FPoint {
			return builder.calculatePosition(pos, gridCoordinateSystem, hexCoordinateSystem);
		}

		inline function resolveNumber(value:ReferenceableValue):Float {
			return builder.resolveAsNumber(value);
		}

		var singlePaths:Array<SinglePath> = [];
		var point = new FPoint(0, 0);
		var angle:Float = 0.;

		// Heights (`z:`): where the path is now, how it climbs at the end of the last segment (rise
		// over the distance along the ground, what smoothing carries on from), and what the command
		// being read has written. All of it stays 0 and null for a path with no `z:`.
		var height:Float = 0.;
		var climb:Float = 0.;
		var saidEnd:Null<Float> = null;
		var saidControl1:Null<Float> = null;
		var saidControl2:Null<Float> = null;

		// A `z:` is a climb from where the path is for a relative command, a height for an absolute one
		inline function heightOf(said:Null<Float>, absolute:Bool, unsaid:Float):Float {
			return if (said == null) unsaid else if (absolute) said else height + said;
		}

		inline function climbOver(ground:Float, from:Float, to:Float):Float {
			return if (ground > 1e-10) (to - from) / ground else 0.;
		}

		try for (path in def) {
			switch path {
				case Heights(end, control1, control2):
					saidEnd = if (end == null) null else resolveNumber(end);
					saidControl1 = if (control1 == null) null else resolveNumber(control1);
					saidControl2 = if (control2 == null) null else resolveNumber(control2);
					continue;

				case LineTo(end, mode):
					var end = resolveCoordinate(end);
					var finalEnd = switch(mode) {
						case PCMAbsolute: end;
						case PCMRelative|null: new FPoint(point.x + end.x, point.y + end.y);
					};
					final endHeight = heightOf(saidEnd, mode == PCMAbsolute, height);
					singlePaths.push(new SinglePath(point, finalEnd, Line).withHeights(height, endHeight));
					angle = hxd.Math.atan2(finalEnd.y - point.y, finalEnd.x - point.x);
					climb = climbOver(hxd.Math.distance(finalEnd.x - point.x, finalEnd.y - point.y), height, endHeight);
					height = endHeight;
					point = finalEnd;

				case Forward(distance):
					var distance = resolveNumber(distance);
					var end = new FPoint(point.x + distance * Math.cos(angle), point.y + distance * Math.sin(angle));
					final endHeight = heightOf(saidEnd, false, height);
					singlePaths.push(new SinglePath(point, end, Line).withHeights(height, endHeight));
					climb = climbOver(Math.abs(distance), height, endHeight);
					height = endHeight;
					point = end;
				case TurnDegrees(angleDelta):
					var angleDelta = resolveNumber(angleDelta);
					angle = hxd.Math.angle(angle + hxd.Math.degToRad(angleDelta));

				case Arc(radius, angleDelta):
					var radius = resolveNumber(radius);
					var angleDeltaF = resolveNumber(angleDelta);
					var angleDeltaRad = hxd.Math.degToRad(angleDeltaF);

					// Perpendicular direction: +90° for CCW, -90° for CW
					var perpAngle = hxd.Math.angle(angle + (angleDeltaF > 0 ? Math.PI / 2 : -Math.PI / 2));
					var centerX = point.x + radius * Math.cos(perpAngle);
					var centerY = point.y + radius * Math.sin(perpAngle);
					var center = new FPoint(centerX, centerY);

					// Start angle for the arc (from center to start point)
					var startAngle = Math.atan2(point.y - centerY, point.x - centerX);
					var endAngle = startAngle + angleDeltaRad;

					var end = new FPoint(
						centerX + radius * Math.cos(endAngle),
						centerY + radius * Math.sin(endAngle)
					);
					final endHeight = heightOf(saidEnd, false, height);
					singlePaths.push(new SinglePath(point, end, Arc(center, startAngle, radius, angleDeltaF)).withHeights(height, endHeight));

					// Update direction for next segment
					angle = hxd.Math.angle(angle + angleDeltaRad);
					climb = climbOver(Math.abs(radius * angleDeltaRad), height, endHeight);
					height = endHeight;
					point = end;

				case Checkpoint(name):
					singlePaths.push(new SinglePath(point, point, Checkpoint(name)).withHeights(height, height));

				case Bezier2To(end, control, mode, smoothing):
					var end = resolveCoordinate(end);
					var control = resolveCoordinate(control);
					var finalEnd = switch(mode) {
						case PCMAbsolute: end;
						case PCMRelative|null: new FPoint(point.x + end.x, point.y + end.y);
					};
					var finalControl = switch(mode) {
						case PCMAbsolute: control;
						case PCMRelative|null: new FPoint(point.x + control.x, point.y + control.y);
					};
					
					// Heights: a control with none written is halfway between its ends', and the point
					// smoothing adds carries on the climb the path came in with
					final absolute = mode == PCMAbsolute;
					final endHeight = heightOf(saidEnd, absolute, height);
					final controlHeight = heightOf(saidControl1, absolute, (height + endHeight) / 2);

					var pxDistance = getSmoothingDistance(smoothing, point, finalControl);
					if (pxDistance > 0) {
						// Calculate PX (additional control point) to ensure smooth angle transition
						// PX should be positioned so that the tangent at the start point matches the current angle
						var px = new FPoint(
							point.x + pxDistance * Math.cos(angle),
							point.y + pxDistance * Math.sin(angle)
						);
						
						singlePaths.push(new SinglePath(point, finalEnd, Bezier3(px, finalControl, finalEnd)).withHeights(height, endHeight,
							height + pxDistance * climb, controlHeight));
					} else {
						// No smoothing - use original bezier2 as bezier3 with control point at start
						singlePaths.push(new SinglePath(point, finalEnd, Bezier3(point, finalControl, finalEnd)).withHeights(height, endHeight, height,
							controlHeight));
					}
					// For cubic bezier, the tangent at the end point is from control to end point
					angle = hxd.Math.atan2(finalEnd.y - finalControl.y, finalEnd.x - finalControl.x);
					climb = climbOver(hxd.Math.distance(finalEnd.x - finalControl.x, finalEnd.y - finalControl.y), controlHeight, endHeight);
					height = endHeight;
					point = finalEnd;

				case Bezier3To(end, control1, control2, mode, smoothing):
					var end = resolveCoordinate(end);
					var control1 = resolveCoordinate(control1);
					var control2 = resolveCoordinate(control2);
					var finalEnd = switch(mode) {
						case PCMAbsolute: end;
						case PCMRelative|null: new FPoint(point.x + end.x, point.y + end.y);
					};
					var finalControl1 = switch(mode) {
						case PCMAbsolute: control1;
						case PCMRelative|null: new FPoint(point.x + control1.x, point.y + control1.y);
					};
					var finalControl2 = switch(mode) {
						case PCMAbsolute: control2;
						case PCMRelative|null: new FPoint(point.x + control2.x, point.y + control2.y);
					};
					
					// Heights: controls with none written are a third and two thirds of the way between the ends'
					final absolute = mode == PCMAbsolute;
					final endHeight = heightOf(saidEnd, absolute, height);
					final control1Height = heightOf(saidControl1, absolute, height + (endHeight - height) / 3);
					final control2Height = heightOf(saidControl2, absolute, height + (endHeight - height) * 2 / 3);

					var pxDistance = getSmoothingDistance(smoothing, point, finalControl1);
					if (pxDistance > 0) {
						// Calculate PX (additional control point) to ensure smooth angle transition
						// PX should be positioned so that the tangent at the start point matches the current angle
						var px = new FPoint(
							point.x + pxDistance * Math.cos(angle),
							point.y + pxDistance * Math.sin(angle)
						);
						
						singlePaths.push(new SinglePath(point, finalEnd, Bezier4(px, finalControl1, finalControl2, finalEnd)).withHeights(height, endHeight,
							height + pxDistance * climb, control1Height, control2Height));
					} else {
						// No smoothing - use original bezier3 as bezier4 with control point at start
						singlePaths.push(new SinglePath(point, finalEnd, Bezier4(point, finalControl1, finalControl2, finalEnd)).withHeights(height, endHeight,
							height, control1Height, control2Height));
					}
					// For quartic bezier, the tangent at the end point is from control2 to end point
					angle = hxd.Math.atan2(finalEnd.y - finalControl2.y, finalEnd.x - finalControl2.x);
					climb = climbOver(hxd.Math.distance(finalEnd.x - finalControl2.x, finalEnd.y - finalControl2.y), control2Height, endHeight);
					height = endHeight;
					point = finalEnd;

				case Close:
					// Close back to start of first segment in this path, and to its height
					var closeTarget = if (singlePaths.length > 0) singlePaths[0].start else new FPoint(0, 0);
					final endHeight = if (singlePaths.length > 0) singlePaths[0].z0 else 0.;
					singlePaths.push(new SinglePath(point, closeTarget, Line).withHeights(height, endHeight));
					angle = hxd.Math.atan2(closeTarget.y - point.y, closeTarget.x - point.x);
					climb = climbOver(hxd.Math.distance(closeTarget.x - point.x, closeTarget.y - point.y), height, endHeight);
					height = endHeight;
					point = closeTarget;

				case MoveTo(target, mode):
					var target = resolveCoordinate(target);
					var finalTarget = switch(mode) {
						case PCMAbsolute: target;
						case PCMRelative|null: new FPoint(point.x + target.x, point.y + target.y);
					};
					final endHeight = heightOf(saidEnd, mode == PCMAbsolute, height);
					angle = hxd.Math.atan2(finalTarget.y - point.y, finalTarget.x - point.x);
					climb = climbOver(hxd.Math.distance(finalTarget.x - point.x, finalTarget.y - point.y), height, endHeight);
					height = endHeight;
					point = finalTarget;

				case Spiral(radiusStart, radiusEnd, angleDelta):
					var rStart = resolveNumber(radiusStart);
					var rEnd = resolveNumber(radiusEnd);
					var angleDeltaF = resolveNumber(angleDelta);
					var angleDeltaRad = hxd.Math.degToRad(angleDeltaF);

					// Center is perpendicular to current direction, at distance radiusStart
					var perpAngle = hxd.Math.angle(angle + (angleDeltaF > 0 ? Math.PI / 2 : -Math.PI / 2));
					var centerX = point.x + rStart * Math.cos(perpAngle);
					var centerY = point.y + rStart * Math.sin(perpAngle);
					var center = new FPoint(centerX, centerY);

					// Start angle (from center to start point)
					var startAngle = Math.atan2(point.y - centerY, point.x - centerX);
					var endAngle = startAngle + angleDeltaRad;

					// End point: center + radiusEnd at endAngle
					var endPt = new FPoint(
						centerX + rEnd * Math.cos(endAngle),
						centerY + rEnd * Math.sin(endAngle)
					);
					final endHeight = heightOf(saidEnd, false, height);
					final spiral = new SinglePath(point, endPt, Spiral(center, startAngle, rStart, rEnd, angleDeltaF)).withHeights(height, endHeight);
					singlePaths.push(spiral);

					angle = hxd.Math.angle(angle + angleDeltaRad);
					climb = climbOver(spiral.groundLength(), height, endHeight);
					height = endHeight;
					point = endPt;

				case Wave(amplitude, wavelength, count):
					var amp = resolveNumber(amplitude);
					var wl = resolveNumber(wavelength);
					var cnt = resolveNumber(count);
					var totalLength = wl * cnt;

					// A fractional cycle count ends mid-oscillation: the trace at
					// rate 1.0 carries a residual lateral offset of
					// amp * sin(cnt * 2π). The recorded endpoint (next segment's
					// start, Stretch normalization anchor) must include it or the
					// trace jumps at the segment boundary.
					var residualLateral = amp * Math.sin(cnt * 2 * Math.PI);
					var endPt = new FPoint(
						point.x + totalLength * Math.cos(angle) - residualLateral * Math.sin(angle),
						point.y + totalLength * Math.sin(angle) + residualLateral * Math.cos(angle)
					);
					final endHeight = heightOf(saidEnd, false, height);
					singlePaths.push(new SinglePath(point, endPt, Wave(amp, wl, cnt, angle)).withHeights(height, endHeight));
					// Wave ends in same direction, angle doesn't change
					climb = climbOver(Math.abs(totalLength), height, endHeight);
					height = endHeight;
					point = endPt;
			}
			// What a command wrote is its own
			saidEnd = null;
			saidControl1 = null;
			saidControl2 = null;
		} catch (e:Dynamic) {
			// A throwing $ref resolution must not leave the scratch map installed on the
			// builder — that would corrupt every later build in the session
			builder.indexedParams = oldIndexed;
			throw e;
		}

		builder.indexedParams = oldIndexed;
		var path = new Path(singlePaths);
		if (normalization != null) {
			return path.applyTransform(normalization);
		}
		return path;
	}

	private function getSmoothingDistance(smoothing:Null<bh.multianim.MultiAnimParser.SmoothingType>, start:FPoint, control:FPoint):Float {
		if (smoothing == null) {
			// Auto smoothing - use 50% of distance to control point
			return hxd.Math.distance(start.x - control.x, start.y - control.y) * 0.5;
		}
		
		return switch smoothing {
			case STNone: 0.0;
			case STAuto: hxd.Math.distance(start.x - control.x, start.y - control.y) * 0.5;
			case STDistance(value): 
				builder.resolveAsNumber(value);
		}
	}
}	
	




@:allow(bh.paths.MultiAnimPaths)
@:allow(bh.paths.AnimatedPath)
class Path {
	var singlePaths:Array<SinglePath>;
	var checkpoints:Map<String, Float> = [];
	var _scratch:FPoint = new FPoint(0, 0);
	public var totalLength:Float;
	public var endpoint:FPoint;

	/** Whether the path has heights: one written with a `z:` that is not 0. Its length is then
	 *  measured in three dimensions; a path with none is the flat path it always was. */
	public var tall(default, null):Bool = false;

	public function new(singlePaths:Array<SinglePath>, ?precomputedLengths:Array<Float>) {
		this.singlePaths = singlePaths;
		var currentLength = 0.;

		for (i in 0...singlePaths.length) {
			final singlePath = singlePaths[i];
			if (singlePath.tall)
				tall = true;
			final startOffset = currentLength;
			currentLength += if (precomputedLengths != null) precomputedLengths[i] else singlePath.length();
			singlePath.startRange = startOffset;
			singlePath.endRange = currentLength;
		}

		this.totalLength = currentLength;

		for (singlePath in singlePaths) {
			if (totalLength > 0) {
				singlePath.startRange /= totalLength;
				singlePath.endRange /= totalLength;
			} else {
				// Zero-length path (Stretch(p, p), a lone lineTo(0, 0)): there is no length to
				// divide by, and all its points coincide — every segment spans the whole range.
				singlePath.startRange = 0.;
				singlePath.endRange = 1.;
			}
			switch singlePath.path {
				case Checkpoint(name):
					if (checkpoints.exists(name))
						throw 'duplicate checkpoint: $name';
					checkpoints.set(name, singlePath.startRange);

				case _:
			}
		}
		this.singlePaths = this.singlePaths.filter(x-> !x.path.match(Checkpoint(_)));

		// Set endpoint as the end of the last SinglePath, or (0,0) if none
		if (this.singlePaths.length > 0) {
			this.endpoint = this.singlePaths[this.singlePaths.length - 1].getEndpoint();
		} else {
			this.endpoint = new FPoint(0, 0);
		}
	}

	/** Fast constructor for macro-generated code: singlePaths already have startRange/endRange
	 *  normalized, no checkpoints in array, endpoint and totalLength pre-computed. */
	public static function fromPrecomputed(singlePaths:Array<SinglePath>, totalLength:Float, checkpointNames:Array<String>,
			checkpointRates:Array<Float>, endpoint:FPoint):Path {
		var p = new Path([]);
		p.singlePaths = singlePaths;
		p.totalLength = totalLength;
		p.endpoint = endpoint;
		for (i in 0...checkpointNames.length) {
			p.checkpoints.set(checkpointNames[i], checkpointRates[i]);
		}
		return p;
	}


	public inline function getCheckpoint(name:String):Float {
		var retVal = checkpoints.get(name);
		if (retVal == null)
			throw 'checkpoint not found: $name';
		return retVal;
	}

	public function drawToGraphics(g:h2d.Graphics) {
		var pixels = toPixelsLine();
		for (i in 0...pixels.length-1) {
			final pt = pixels[i];
			final pt1 = pixels[i+1];
			g.moveTo(pt.x, pt.y);
			g.lineTo(pt1.x, pt1.y);
		}
	}

	public function toPixelsLine() {
		var retVal:Array<FPoint> = [];
		for (path in singlePaths) {
			retVal = retVal.concat(path.toPixelArray());
		}
		return retVal;
	}

	public function getPoint(rate:Float) {
		for (singlePath in singlePaths) {
			if (covers(singlePath, rate)) {
				return singlePath.getPoint(localRate(singlePath, rate));
			}
		}
		// Extrapolate beyond [0, 1] using first/last segment (e.g. for overshooting progress curves)
		if (rate > 1.0 && singlePaths.length > 0) {
			var last = singlePaths[singlePaths.length - 1];
			return last.getPoint(localRate(last, rate));
		}
		if (rate < 0.0 && singlePaths.length > 0) {
			var first = singlePaths[0];
			return first.getPoint(localRate(first, rate));
		}
		throw 'rate out of range: $rate';
	}

	/** Get analytical tangent angle (radians) at the given rate (0..1). */
	public function getTangentAngle(rate:Float):Float {
		for (singlePath in singlePaths) {
			if (covers(singlePath, rate)) {
				return singlePath.getTangentAngle(localRate(singlePath, rate));
			}
		}
		// Extrapolate beyond [0, 1] using first/last segment
		if (rate > 1.0 && singlePaths.length > 0) {
			var last = singlePaths[singlePaths.length - 1];
			return last.getTangentAngle(localRate(last, rate));
		}
		if (rate < 0.0 && singlePaths.length > 0) {
			var first = singlePaths[0];
			return first.getTangentAngle(localRate(first, rate));
		}
		throw 'rate out of range: $rate';
	}

	/** The height at the given rate (0..1): what the path's `z:` say, 0 on a path with none. */
	public function getHeight(rate:Float):Float {
		if (!tall)
			return 0.;
		for (singlePath in singlePaths) {
			if (covers(singlePath, rate)) {
				return singlePath.getHeight(localRate(singlePath, rate));
			}
		}
		if (rate > 1.0 && singlePaths.length > 0) {
			var last = singlePaths[singlePaths.length - 1];
			return last.getHeight(localRate(last, rate));
		}
		if (rate < 0.0 && singlePaths.length > 0) {
			var first = singlePaths[0];
			return first.getHeight(localRate(first, rate));
		}
		throw 'rate out of range: $rate';
	}

	/** How the path climbs at the given rate (0..1), in radians: 0 on the level, positive going up,
	 *  negative coming down. Read from the path a little before and after (no allocation). */
	public function getPitch(rate:Float):Float {
		if (!tall || singlePaths.length == 0)
			return 0.;
		final step = 1e-3;
		final before = Math.max(0., Math.min(1., rate) - step);
		final after = Math.min(1., Math.max(0., rate) + step);
		getPointInto(before, _scratch);
		final x = _scratch.x;
		final y = _scratch.y;
		final z = getHeight(before);
		getPointInto(after, _scratch);
		return Math.atan2(getHeight(after) - z, hxd.Math.distance(_scratch.x - x, _scratch.y - y));
	}

	/** Whether `rate` falls on this segment. A zero-length segment inside a longer path (a leading
	 *  `lineTo(0, 0)`) spans no rates: the neighbouring segment holds the same point, and a tangent. */
	static inline function covers(singlePath:SinglePath, rate:Float):Bool {
		return rate >= singlePath.startRange && rate <= singlePath.endRange && singlePath.endRange > singlePath.startRange;
	}

	/** `rate` as the segment's own 0..1 rate. A zero-width segment (reached only when extrapolating
	 *  past either end) is one point: 0, not 0 / 0 = NaN. */
	static inline function localRate(singlePath:SinglePath, rate:Float):Float {
		final width = singlePath.endRange - singlePath.startRange;
		return if (width > 0) (rate - singlePath.startRange) / width else 0.;
	}

	public function getEndpoint():FPoint {
		return endpoint;
	}

	/** Write point at rate into the given FPoint (no allocation). */
	public function getPointInto(rate:Float, out:FPoint):Void {
		for (singlePath in singlePaths) {
			if (covers(singlePath, rate)) {
				singlePath.getPointInto(localRate(singlePath, rate), out);
				return;
			}
		}
		if (rate > 1.0 && singlePaths.length > 0) {
			var last = singlePaths[singlePaths.length - 1];
			last.getPointInto(localRate(last, rate), out);
			return;
		}
		if (rate < 0.0 && singlePaths.length > 0) {
			var first = singlePaths[0];
			first.getPointInto(localRate(first, rate), out);
			return;
		}
		throw 'rate out of range: $rate';
	}

	/** Find the rate (0..1) on this path closest to the given world point.
	 *  Uses coarse sampling followed by golden-section refinement. */
	public function getClosestRate(point:FPoint):Float {
		return getClosestRateXY(point.x, point.y);
	}

	/** Find the rate (0..1) on this path closest to the given world coordinates.
	 *  Allocation-free variant of getClosestRate — reuses internal scratch FPoint. */
	public function getClosestRateXY(px:Float, py:Float):Float {
		if (singlePaths.length == 0) return 0.0;

		final scratch = _scratch;

		// Phase 1: Coarse sampling
		final samples = 50;
		var closestRate:Float = 0.0;
		var closestDistSq:Float = Math.POSITIVE_INFINITY;

		for (i in 0...samples + 1) {
			final rate = i / samples;
			getPointInto(rate, scratch);
			final dx = scratch.x - px;
			final dy = scratch.y - py;
			final distSq = dx * dx + dy * dy;
			if (distSq < closestDistSq) {
				closestDistSq = distSq;
				closestRate = rate;
			}
		}

		// Phase 2: Golden-section refinement around the closest sample
		final searchRadius = 1.0 / samples;
		var left = Math.max(0.0, closestRate - searchRadius);
		var right = Math.min(1.0, closestRate + searchRadius);
		final phi = (Math.sqrt(5.0) - 1.0) / 2.0;
		final tolerance = 1e-6;

		while (right - left > tolerance) {
			final mid1 = right - (right - left) * phi;
			final mid2 = left + (right - left) * phi;

			getPointInto(mid1, scratch);
			final dx1 = scratch.x - px;
			final dy1 = scratch.y - py;
			final distSq1 = dx1 * dx1 + dy1 * dy1;

			getPointInto(mid2, scratch);
			final dx2 = scratch.x - px;
			final dy2 = scratch.y - py;

			if (distSq1 < dx2 * dx2 + dy2 * dy2) {
				right = mid2;
			} else {
				left = mid1;
			}
		}

		return (left + right) / 2.0;
	}

	/** Apply a normalization transform to this path, returning a new transformed Path. */
	public function applyTransform(mode:PathNormalization):Path {
		return switch mode {
			case Stretch(startPoint, endPoint):
				applyStretch(startPoint, endPoint);
			case FitCenter(startPoint, endPoint):
				applyFitCenter(startPoint, endPoint);
			case Anchor(position, angle):
				applyAnchor(position, angle);
			case FitBounds(topLeft, bottomRight):
				applyFitBounds(topLeft, bottomRight);
		};
	}

	/** Stretch: maps (0,0)→endpoint onto startPoint→endPoint via scale+rotation+translation. */
	function applyStretch(startPoint:FPoint, endPoint:FPoint):Path {
		final targetDist = hxd.Math.distance(endPoint.x - startPoint.x, endPoint.y - startPoint.y);
		final targetAngle = Math.atan2(endPoint.y - startPoint.y, endPoint.x - startPoint.x);
		final rawDist = hxd.Math.distance(endpoint.x, endpoint.y);
		if (rawDist < 1e-10) return applyFitCenter(startPoint, endPoint); // degenerate: fallback

		final scale = targetDist / rawDist;
		final rawAngle = Math.atan2(endpoint.y, endpoint.x);
		final rotation = targetAngle - rawAngle;
		return transformAll(Math.cos(rotation), Math.sin(rotation), scale, startPoint.x, startPoint.y);
	}

	/** FitCenter: scales by max extent, centers geometric midpoint between start and end. */
	function applyFitCenter(startPoint:FPoint, endPoint:FPoint):Path {
		final targetDist = hxd.Math.distance(endPoint.x - startPoint.x, endPoint.y - startPoint.y);
		final targetAngle = Math.atan2(endPoint.y - startPoint.y, endPoint.x - startPoint.x);
		final maxExtent = computeMaxExtent();
		final scale = if (maxExtent > 1e-10) targetDist / (maxExtent * 2) else 1.0;

		// Scale + rotate around origin first, then compute center offset
		final cosA = Math.cos(targetAngle);
		final sinA = Math.sin(targetAngle);
		var scaled = transformAll(cosA, sinA, scale, 0, 0);

		// Compute geometric center of scaled path
		final center = scaled.computeCenter();
		final midX = (startPoint.x + endPoint.x) / 2;
		final midY = (startPoint.y + endPoint.y) / 2;

		// Translate so center maps to midpoint
		return scaled.translateAll(midX - center.x, midY - center.y);
	}

	/** Anchor: translate to position, rotate by angle. No scaling. */
	function applyAnchor(position:FPoint, angle:Float):Path {
		return transformAll(Math.cos(angle), Math.sin(angle), 1.0, position.x, position.y);
	}

	/** FitBounds: scale to fit inside axis-aligned bounding box, no rotation. */
	function applyFitBounds(topLeft:FPoint, bottomRight:FPoint):Path {
		// Normalize so min/max are correct regardless of point order
		final minX = Math.min(topLeft.x, bottomRight.x);
		final minY = Math.min(topLeft.y, bottomRight.y);
		final maxX = Math.max(topLeft.x, bottomRight.x);
		final maxY = Math.max(topLeft.y, bottomRight.y);

		final bounds = computeBounds();
		final pathW = bounds.maxX - bounds.minX;
		final pathH = bounds.maxY - bounds.minY;
		final boxW = maxX - minX;
		final boxH = maxY - minY;

		// Uniform scale to fit
		var scale:Float = 1.0;
		if (pathW > 1e-10 && pathH > 1e-10)
			scale = Math.min(boxW / pathW, boxH / pathH);
		else if (pathW > 1e-10)
			scale = boxW / pathW;
		else if (pathH > 1e-10)
			scale = boxH / pathH;

		// Scale around origin, then translate to center in box
		var scaled = transformAll(1.0, 0.0, scale, 0, 0);
		final scaledBounds = scaled.computeBounds();
		final scaledW = scaledBounds.maxX - scaledBounds.minX;
		final scaledH = scaledBounds.maxY - scaledBounds.minY;
		final tx = minX + (boxW - scaledW) / 2 - scaledBounds.minX;
		final ty = minY + (boxH - scaledH) / 2 - scaledBounds.minY;

		return scaled.translateAll(tx, ty);
	}

	/** Apply scale+rotation+translation to all segments. */
	function transformAll(cosA:Float, sinA:Float, scale:Float, tx:Float, ty:Float):Path {
		var transformed:Array<SinglePath> = [];
		for (sp in singlePaths) {
			transformed.push(sp.transform(cosA, sinA, scale, tx, ty));
		}
		return withCheckpointsOf(new Path(transformed));
	}

	/** Translate all segments by (dx, dy). */
	function translateAll(dx:Float, dy:Float):Path {
		var transformed:Array<SinglePath> = [];
		for (sp in singlePaths) {
			transformed.push(sp.transform(1.0, 0.0, 1.0, dx, dy));
		}
		return withCheckpointsOf(new Path(transformed));
	}

	/** `path` with this path's checkpoints: they are not segments (the constructor took them out),
	 *  and a uniform scale, a rotation and a move leave every rate where it was. */
	function withCheckpointsOf(path:Path):Path {
		for (name => rate in checkpoints)
			path.checkpoints.set(name, rate);
		return path;
	}

	/** Compute the maximum distance any point on this path is from the origin,
	 *  by sampling at regular intervals. */
	function computeMaxExtent():Float {
		var maxDist:Float = 0;
		final steps = 50;
		for (i in 0...steps + 1) {
			getPointInto(i / steps, _scratch);
			var d = hxd.Math.distance(_scratch.x, _scratch.y);
			if (d > maxDist) maxDist = d;
		}
		return maxDist;
	}

	/** Compute geometric center by sampling points along the path. */
	function computeCenter():FPoint {
		var sumX:Float = 0;
		var sumY:Float = 0;
		final steps = 50;
		for (i in 0...steps + 1) {
			getPointInto(i / steps, _scratch);
			sumX += _scratch.x;
			sumY += _scratch.y;
		}
		final n = steps + 1;
		return new FPoint(sumX / n, sumY / n);
	}

	/** Compute axis-aligned bounding box by sampling points along the path. */
	function computeBounds():{minX:Float, minY:Float, maxX:Float, maxY:Float} {
		var minX = Math.POSITIVE_INFINITY;
		var minY = Math.POSITIVE_INFINITY;
		var maxX = Math.NEGATIVE_INFINITY;
		var maxY = Math.NEGATIVE_INFINITY;
		final steps = 50;
		for (i in 0...steps + 1) {
			getPointInto(i / steps, _scratch);
			if (_scratch.x < minX) minX = _scratch.x;
			if (_scratch.y < minY) minY = _scratch.y;
			if (_scratch.x > maxX) maxX = _scratch.x;
			if (_scratch.y > maxY) maxY = _scratch.y;
		}
		return {minX: minX, minY: minY, maxX: maxX, maxY: maxY};
	}
}

@:allow(bh.paths.MultiAnimPaths)
class SinglePath {
	var startRange:Float = Math.NaN;
	var endRange:Float = Math.NaN;

	var path:PathType;
	var start:FPoint;
	var end:FPoint;

	/** Heights: at the start, at the end, and at a bezier's controls in the order its points are held.
	 *  All 0 for a flat segment, and `tall` says whether any is not. */
	var z0:Float = 0.;
	var z1:Float = 0.;
	var zc1:Float = 0.;
	var zc2:Float = 0.;
	var zc3:Float = 0.;
	var tall:Bool = false;

	public function new(start:FPoint, end:FPoint, path:PathType) {
		this.start = start;
		this.end = end;
		this.path = path;
	}

	/** This segment with its heights set: start, end, and a bezier's controls (its first, its second, its third). */
	public function withHeights(z0:Float, z1:Float, zc1:Float = 0., zc2:Float = 0., zc3:Float = 0.):SinglePath {
		this.z0 = z0;
		this.z1 = z1;
		this.zc1 = zc1;
		this.zc2 = zc2;
		this.zc3 = zc3;
		this.tall = z0 != 0. || z1 != 0. || zc1 != 0. || zc2 != 0. || zc3 != 0.;
		return this;
	}

	/** The height at the given local rate (0..1): straight from the start's to the end's, and a bezier's by its controls. */
	public function getHeight(rate:Float):Float {
		if (!tall)
			return 0.;
		switch (path) {
			case Checkpoint(_):
				return z0;
			case Bezier3(_, _, _):
				return rate.bezier3(z0, zc1, zc2, z1);
			case Bezier4(_, _, _, _):
				var mt = 1.0 - rate;
				var mt2 = mt * mt;
				var t2 = rate * rate;
				return mt2 * mt2 * z0 + 4 * mt2 * mt * rate * zc1 + 6 * mt2 * t2 * zc2 + 4 * mt * t2 * rate * zc3 + t2 * t2 * z1;
			default:
				return rate.lerp(z0, z1);
		}
	}

	/** Create a SinglePath with pre-computed normalized range values. */
	public static inline function withRange(start:FPoint, end:FPoint, path:PathType, startRange:Float, endRange:Float):SinglePath {
		var sp = new SinglePath(start, end, path);
		sp.startRange = startRange;
		sp.endRange = endRange;
		return sp;
	}

	public function getPoint(rate:Float):FPoint {
		switch (path) {
			case Checkpoint(name):
				return start.clone();
			case Line:
				return new FPoint(rate.lerp(start.x, end.x), rate.lerp(start.y, end.y));
			case Arc(center, startAngle, radius, angleDelta):
				var angleDeltaRad = hxd.Math.degToRad(angleDelta);
				var currentAngle = startAngle + angleDeltaRad * rate;
				return new FPoint(
					center.x + radius * Math.cos(currentAngle),
					center.y + radius * Math.sin(currentAngle)
				);
			case Bezier3(control1, control2, control3):
				return new FPoint(rate.bezier3(start.x, control1.x, control2.x, end.x),
					rate.bezier3(start.y, control1.y, control2.y, end.y));
			case Bezier4(control1, control2, control3, control4):
				// Quartic Bernstein: (1-t)^4*P0 + 4*(1-t)^3*t*P1 + 6*(1-t)^2*t^2*P2 + 4*(1-t)*t^3*P3 + t^4*P4
				var mt = 1.0 - rate;
				var mt2 = mt * mt;
				var t2 = rate * rate;
				return new FPoint(
					mt2 * mt2 * start.x + 4 * mt2 * mt * rate * control1.x + 6 * mt2 * t2 * control2.x + 4 * mt * t2 * rate * control3.x + t2 * t2 * end.x,
					mt2 * mt2 * start.y + 4 * mt2 * mt * rate * control1.y + 6 * mt2 * t2 * control2.y + 4 * mt * t2 * rate * control3.y + t2 * t2 * end.y);
			case Spiral(center, startAngle, radiusStart, radiusEnd, angleDelta):
				var angleDeltaRad = hxd.Math.degToRad(angleDelta);
				var currentAngle = startAngle + angleDeltaRad * rate;
				var r = rate.lerp(radiusStart, radiusEnd);
				return new FPoint(
					center.x + r * Math.cos(currentAngle),
					center.y + r * Math.sin(currentAngle)
				);
			case Wave(amplitude, wavelength, count, dirAngle):
				var totalLength = wavelength * count;
				var forward = rate * totalLength;
				var phase = rate * count * 2 * Math.PI;
				var lateral = amplitude * Math.sin(phase);
				var cosD = Math.cos(dirAngle);
				var sinD = Math.sin(dirAngle);
				return new FPoint(
					start.x + forward * cosD - lateral * sinD,
					start.y + forward * sinD + lateral * cosD
				);
		}
	}
	/** Write point at rate into the given FPoint (no allocation). */
	public function getPointInto(rate:Float, out:FPoint):Void {
		switch (path) {
			case Checkpoint(name):
				out.x = start.x;
				out.y = start.y;
			case Line:
				out.x = rate.lerp(start.x, end.x);
				out.y = rate.lerp(start.y, end.y);
			case Arc(center, startAngle, radius, angleDelta):
				var angleDeltaRad = hxd.Math.degToRad(angleDelta);
				var currentAngle = startAngle + angleDeltaRad * rate;
				out.x = center.x + radius * Math.cos(currentAngle);
				out.y = center.y + radius * Math.sin(currentAngle);
			case Bezier3(control1, control2, control3):
				out.x = rate.bezier3(start.x, control1.x, control2.x, end.x);
				out.y = rate.bezier3(start.y, control1.y, control2.y, end.y);
			case Bezier4(control1, control2, control3, control4):
				var mt = 1.0 - rate;
				var mt2 = mt * mt;
				var t2 = rate * rate;
				out.x = mt2 * mt2 * start.x + 4 * mt2 * mt * rate * control1.x + 6 * mt2 * t2 * control2.x + 4 * mt * t2 * rate * control3.x + t2 * t2 * end.x;
				out.y = mt2 * mt2 * start.y + 4 * mt2 * mt * rate * control1.y + 6 * mt2 * t2 * control2.y + 4 * mt * t2 * rate * control3.y + t2 * t2 * end.y;
			case Spiral(center, startAngle, radiusStart, radiusEnd, angleDelta):
				var angleDeltaRad = hxd.Math.degToRad(angleDelta);
				var currentAngle = startAngle + angleDeltaRad * rate;
				var r = rate.lerp(radiusStart, radiusEnd);
				out.x = center.x + r * Math.cos(currentAngle);
				out.y = center.y + r * Math.sin(currentAngle);
			case Wave(amplitude, wavelength, count, dirAngle):
				var totalLength = wavelength * count;
				var forward = rate * totalLength;
				var phase = rate * count * 2 * Math.PI;
				var lateral = amplitude * Math.sin(phase);
				var cosD = Math.cos(dirAngle);
				var sinD = Math.sin(dirAngle);
				out.x = start.x + forward * cosD - lateral * sinD;
				out.y = start.y + forward * sinD + lateral * cosD;
		}
	}

	/** Analytical tangent angle (radians) at the given local rate (0..1). */
	public function getTangentAngle(rate:Float):Float {
		switch (path) {
			case Checkpoint(_):
				return 0.;
			case Line:
				return Math.atan2(end.y - start.y, end.x - start.x);
			case Arc(center, startAngle, radius, angleDelta):
				var angleDeltaRad = hxd.Math.degToRad(angleDelta);
				var currentAngle = startAngle + angleDeltaRad * rate;
				// Tangent is perpendicular to radius; direction depends on CW/CCW
				if (angleDelta > 0)
					return currentAngle + Math.PI / 2;
				else
					return currentAngle - Math.PI / 2;
			case Bezier3(control1, control2, control3):
				// Cubic bezier derivative: 3(1-t)^2(P1-P0) + 6(1-t)t(P2-P1) + 3t^2(P3-P2)
				// Points: P0=start, P1=control1, P2=control2, P3=end
				var t = rate;
				var mt = 1.0 - t;
				var dx = 3 * mt * mt * (control1.x - start.x) + 6 * mt * t * (control2.x - control1.x) + 3 * t * t * (end.x - control2.x);
				var dy = 3 * mt * mt * (control1.y - start.y) + 6 * mt * t * (control2.y - control1.y) + 3 * t * t * (end.y - control2.y);
				return Math.atan2(dy, dx);
			case Bezier4(control1, control2, control3, control4):
				// Quartic bezier derivative: 4 control points -> cubic derivative
				// Points: P0=start, P1=control1, P2=control2, P3=control3, P4=end
				var t = rate;
				var mt = 1.0 - t;
				var mt2 = mt * mt;
				var t2 = t * t;
				var dx = 4 * mt2 * mt * (control1.x - start.x) + 12 * mt2 * t * (control2.x - control1.x)
					+ 12 * mt * t2 * (control3.x - control2.x) + 4 * t2 * t * (end.x - control3.x);
				var dy = 4 * mt2 * mt * (control1.y - start.y) + 12 * mt2 * t * (control2.y - control1.y)
					+ 12 * mt * t2 * (control3.y - control2.y) + 4 * t2 * t * (end.y - control3.y);
				return Math.atan2(dy, dx);
			case Spiral(center, startAngle, radiusStart, radiusEnd, angleDelta):
				var angleDeltaRad = hxd.Math.degToRad(angleDelta);
				var currentAngle = startAngle + angleDeltaRad * rate;
				var r = rate.lerp(radiusStart, radiusEnd);
				var dr = radiusEnd - radiusStart; // dr/dt (normalized)
				// dx/dt = dr*cos(a) - r*angleDeltaRad*sin(a), dy/dt = dr*sin(a) + r*angleDeltaRad*cos(a)
				var cosA = Math.cos(currentAngle);
				var sinA = Math.sin(currentAngle);
				var dx = dr * cosA - r * angleDeltaRad * sinA;
				var dy = dr * sinA + r * angleDeltaRad * cosA;
				return Math.atan2(dy, dx);
			case Wave(amplitude, wavelength, count, dirAngle):
				var totalLength = wavelength * count;
				// forward component: constant = totalLength
				// lateral component: amplitude * sin(rate * count * 2pi)
				// d(lateral)/d(rate) = amplitude * count * 2pi * cos(rate * count * 2pi)
				var phase = rate * count * 2 * Math.PI;
				var dLateral = amplitude * count * 2 * Math.PI * Math.cos(phase);
				var cosD = Math.cos(dirAngle);
				var sinD = Math.sin(dirAngle);
				var dx = totalLength * cosD - dLateral * sinD;
				var dy = totalLength * sinD + dLateral * cosD;
				return Math.atan2(dy, dx);
		}
	}

	public function toPixelArray():Array<FPoint> {
		
		return switch path {
			case Line: 
				[start, end];
			case Arc(center, startAngle, radius, angleDelta):
				var arcLength = length();
				// Calculate steps based on arc length: approximately 1 point per pixel
				// For very small arcs, ensure at least 3 points for smooth rendering
				var steps = hxd.Math.imax(3, cast arcLength);
				[for(i in 0...steps + 1) getPoint(1.0*i/steps)];
			case Bezier3(control1, control2, control3):
				var steps = hxd.Math.imax(8, cast length() / 4);
				[for(i in 0...steps + 1) getPoint(1.0*i/steps)];
			case Bezier4(control1, control2, control3, control4):
				var steps = hxd.Math.imax(12, cast length() / 4);
				[for(i in 0...steps + 1) getPoint(1.0*i/steps)];
			case Spiral(center, startAngle, radiusStart, radiusEnd, angleDelta):
				var steps = hxd.Math.imax(8, cast length() / 4);
				[for(i in 0...steps + 1) getPoint(1.0*i/steps)];
			case Wave(amplitude, wavelength, count, dirAngle):
				var steps = hxd.Math.imax(12, cast length() / 2);
				[for(i in 0...steps + 1) getPoint(1.0*i/steps)];
			default:
				var steps = hxd.Math.imax(2, cast length() / 4);
				[for(i in 0...steps + 1) getPoint(1.0*i/steps)];
		}
		
	}

	/** The segment's length: along the ground for a flat one, in three dimensions for one with heights. */
	public function length():Float {
		if (!tall)
			return groundLength();
		return switch path {
			case Line | Arc(_, _, _, _):
				// A straight climb, and a turn that climbs evenly: the ground's length and the climb at a right angle
				final ground = groundLength();
				final rise = z1 - z0;
				Math.sqrt(ground * ground + rise * rise);
			case Checkpoint(_): 0;
			case Bezier3(_, _, _): estimateLength(8, true);
			case Bezier4(_, _, _, _): estimateLength(12, true);
			case Spiral(_, _, _, _, _): estimateLength(16, true);
			case Wave(_, _, count, _): estimateLength(cast hxd.Math.imax(16, Math.ceil(count * 8)), true);
		}
	}

	function estimateLength(steps:Int, withHeight:Bool):Float {
		var length = 0.;
		var lastX = start.x;
		var lastY = start.y;
		var lastZ = z0;
		var scratch = new FPoint(0, 0);
		for (i in 1...steps + 1) {
			getPointInto(i / steps, scratch);
			final dx = lastX - scratch.x;
			final dy = lastY - scratch.y;
			if (withHeight) {
				final z = getHeight(i / steps);
				length += Math.sqrt(dx * dx + dy * dy + (lastZ - z) * (lastZ - z));
				lastZ = z;
			} else
				length += hxd.Math.distance(dx, dy);
			lastX = scratch.x;
			lastY = scratch.y;
		}
		return length;
	}

	/** The segment's length along the ground, its heights left out: what `length()` always was. */
	public function groundLength():Float {
		function estimate(steps:Int) {
			var length = 0.;
			var lastX = start.x;
			var lastY = start.y;
			var scratch = new FPoint(0, 0);
			for (i in 1...steps + 1) {
				getPointInto(i / steps, scratch);
				length += hxd.Math.distance(lastX - scratch.x, lastY - scratch.y);
				lastX = scratch.x;
				lastY = scratch.y;
			}
			return length;
		}

		return switch path {
			case Line:
				hxd.Math.distance(start.x - end.x, start.y - end.y);
			case Arc(center, startAngle, radius, angleDelta):
				var angleDeltaRad = hxd.Math.degToRad(angleDelta);
				radius * Math.abs(angleDeltaRad);
			case Bezier3(control1, control2, control3):
				estimate(8);
			case Bezier4(control1, control2, control3, control4):
				estimate(12);
			case Spiral(center, startAngle, radiusStart, radiusEnd, angleDelta):
				estimate(16);
			case Wave(amplitude, wavelength, count, dirAngle):
				estimate(cast hxd.Math.imax(16, Math.ceil(count * 8)));
			case Checkpoint(_): 0;
		}
	}

	public function getEndpoint():FPoint {
		return end;
	}

	/** Create a transformed copy: scale, rotate, then translate all points. */
	public function transform(cosA:Float, sinA:Float, scale:Float, tx:Float, ty:Float):SinglePath {
		inline function tp(p:FPoint):FPoint {
			final sx = p.x * scale;
			final sy = p.y * scale;
			return new FPoint(sx * cosA - sy * sinA + tx, sx * sinA + sy * cosA + ty);
		}

		final newStart = tp(start);
		final newEnd = tp(end);
		final newPath:PathType = switch path {
			case Checkpoint(name): Checkpoint(name);
			case Line: Line;
			case Arc(center, startAngle, radius, angleDelta):
				final rotation = Math.atan2(sinA, cosA);
				Arc(tp(center), startAngle + rotation, radius * scale, angleDelta);
			case Bezier3(c1, c2, c3): Bezier3(tp(c1), tp(c2), tp(c3));
			case Bezier4(c1, c2, c3, c4): Bezier4(tp(c1), tp(c2), tp(c3), tp(c4));
			case Spiral(center, startAngle, radiusStart, radiusEnd, angleDelta):
				final rotation = Math.atan2(sinA, cosA);
				Spiral(tp(center), startAngle + rotation, radiusStart * scale, radiusEnd * scale, angleDelta);
			case Wave(amplitude, wavelength, count, dirAngle):
				final rotation = Math.atan2(sinA, cosA);
				Wave(amplitude * scale, wavelength * scale, count, dirAngle + rotation);
		};
		// Heights grow with the path: a scale is the same in every direction
		return new SinglePath(newStart, newEnd, newPath).withHeights(z0 * scale, z1 * scale, zc1 * scale, zc2 * scale, zc3 * scale);
	}
}
