package bh.base;

import bh.multianim.BuilderError;

/**
	A shape's edge style, `edge: rough(amount, step, seed: n) fringe(length, step, seed: n)` on a
	`graphics()` shape, resolved: a NaN step is no rough outline (or no fringe); a step given is above 0.
**/
class RoughEdgeSpec {
	public var roughAmount(default, null):Float;
	public var roughStep(default, null):Float;
	public var roughSeed(default, null):Int;
	public var fringeLength(default, null):Float;
	public var fringeStep(default, null):Float;
	public var fringeSeed(default, null):Int;

	// Watchdog for tests, gated behind MULTIANIM_ALLOC_TRACK so production builds carry no count: a
	// codegen redraw (every setParameter of an animated width) takes the shared spec, never a new one.
	#if MULTIANIM_ALLOC_TRACK
	public static var creationCount:Int = 0;
	#end

	public function new(roughAmount:Float, roughStep:Float, roughSeed:Int, fringeLength:Float, fringeStep:Float, fringeSeed:Int) {
		set(roughAmount, roughStep, roughSeed, fringeLength, fringeStep, fringeSeed);
		#if MULTIANIM_ALLOC_TRACK
		creationCount++;
		#end
	}

	public function set(roughAmount:Float, roughStep:Float, roughSeed:Int, fringeLength:Float, fringeStep:Float, fringeSeed:Int):RoughEdgeSpec {
		this.roughAmount = roughAmount;
		this.roughStep = roughStep;
		this.roughSeed = roughSeed;
		this.fringeLength = fringeLength;
		this.fringeStep = fringeStep;
		this.fringeSeed = fringeSeed;
		return this;
	}

	// One spec for a draw that sets it and passes it straight on (codegen's redraw): single-threaded,
	// and a draw reads it before it returns, never keeping it, so one instance serves every shape.
	static var sharedSpec:Null<RoughEdgeSpec>;

	/**
		The shared spec set to these values, for a draw that passes it on at once (a redraw makes no spec).
		Never keep it: the next call sets it again.
	**/
	public static function shared(roughAmount:Float, roughStep:Float, roughSeed:Int, fringeLength:Float, fringeStep:Float, fringeSeed:Int):RoughEdgeSpec {
		var s = sharedSpec;
		if (s == null) {
			s = new RoughEdgeSpec(roughAmount, roughStep, roughSeed, fringeLength, fringeStep, fringeSeed);
			sharedSpec = s;
			return s;
		}
		return s.set(roughAmount, roughStep, roughSeed, fringeLength, fringeStep, fringeSeed);
	}
}

/**
	A `graphics()` shape drawn with a rough or furry edge (`edge: rough(…) fringe(…)`), the same from the
	builder and from codegen.

	The shape's outline is a run of pieces (a rectangle's four sides, a round rectangle's sides and
	corners, an ellipse's one loop, a polygon's sides, a line). `rough` puts a point every `step` pixels
	along each piece, from its start, and moves each across the outline by up to `amount` pixels (a
	piece's first point, a corner, both ways), by a hash of the seed, the piece's number and the point's:
	the same every time it is drawn, and a piece that grows gains points at its far end while the rest
	stay where they were. A filled shape is filled to the moved outline. `fringe` puts a tuft every `step`
	pixels along each piece (from half a step in), in the shape's colour, pointing outward, `length`
	pixels long or down to half that (past a stroke's edge on an outlined shape); on a line, on either
	side in turn. Tufts stand on the rough outline
	when there is one.

	Drawing allocates nothing once its buffers have grown to the largest shape drawn: the outline and
	the moved points are kept in static flat buffers (`src`, `mx`/`my`/`md`), written by index.
**/
class RoughEdge {
	/** The most points a piece may be cut into: a step far smaller than the piece is a mistake, not a look. **/
	static inline final MAX_POINTS = 20000;

	// Watchdogs for tests, gated behind MULTIANIM_ALLOC_TRACK so production builds carry no count:
	// `searchSteps`, the steps taken along a piece finding where a point or a tuft stands, and
	// `bufferGrowths`, the writes past a buffer's end (each may grow it), both of which a redraw on
	// every setParameter (an animated width) pays each time.
	#if MULTIANIM_ALLOC_TRACK
	public static var searchSteps:Int = 0;
	public static var bufferGrowths:Int = 0;
	#end

	// The buffers a draw works in. Written and read within one public call, which calls nothing back
	// (Heaps' Graphics only): single-threaded, never re-entered, so one set serves every shape.
	// The outline: every piece's points (x, y, …) one after another, a piece's last point repeated as
	// the next one's first; piece `s` is `src[pieceStart[s] ... pieceStart[s + 1]]`.
	static final src:Array<Float> = [];
	static var srcLen = 0;
	static final pieceStart:Array<Int> = [0];
	static var pieceCount = 0;
	// Each piece's length, found once.
	static final pieceLen:Array<Float> = [];
	// The moved points, and how far along its piece each stands; piece `s`'s are `movedStart[s] ... movedStart[s + 1]`.
	static final mx:Array<Float> = [];
	static final my:Array<Float> = [];
	static final md:Array<Float> = [];
	static final movedStart:Array<Int> = [0];
	// A polygon's corners given one by one (`beginPolygon`, `polygonPoint`), x, y, …
	static final poly:Array<Float> = [];
	static var polyLen = 0;

	static inline function putF(a:Array<Float>, i:Int, v:Float):Void {
		#if MULTIANIM_ALLOC_TRACK
		if (i >= a.length) bufferGrowths++;
		#end
		a[i] = v;
	}

	static inline function putI(a:Array<Int>, i:Int, v:Int):Void {
		#if MULTIANIM_ALLOC_TRACK
		if (i >= a.length) bufferGrowths++;
		#end
		a[i] = v;
	}

	static inline function beginShape():Void {
		srcLen = 0;
		pieceCount = 0;
		pieceStart[0] = 0;
	}

	static inline function point(x:Float, y:Float):Void {
		putF(src, srcLen++, x);
		putF(src, srcLen++, y);
	}

	static inline function endPiece():Void {
		pieceCount++;
		putI(pieceStart, pieceCount, srcLen);
	}

	static inline function segment(x0:Float, y0:Float, x1:Float, y1:Float):Void {
		point(x0, y0);
		point(x1, y1);
		endPiece();
	}

	public static function rect(g:h2d.Graphics, x:Float, y:Float, w:Float, h:Float, color:Int, lineWidth:Float, spec:RoughEdgeSpec):Void {
		beginShape();
		segment(x, y, x + w, y);
		segment(x + w, y, x + w, y + h);
		segment(x + w, y + h, x, y + h);
		segment(x, y + h, x, y);
		render(g, true, color, lineWidth, spec);
	}

	public static function roundRect(g:h2d.Graphics, x:Float, y:Float, w:Float, h:Float, radius:Float, color:Int, lineWidth:Float, spec:RoughEdgeSpec):Void {
		var r = radius;
		if (r > w / 2) r = w / 2;
		if (r > h / 2) r = h / 2;
		if (r <= 0) {
			rect(g, x, y, w, h, color, lineWidth, spec);
			return;
		}
		beginShape();
		inline function side(x0:Float, y0:Float, x1:Float, y1:Float)
			if (x0 != x1 || y0 != y1) segment(x0, y0, x1, y1);
		side(x + r, y, x + w - r, y);
		arcPiece(x + w - r, y + r, r, r, -Math.PI / 2, Math.PI / 2);
		side(x + w, y + r, x + w, y + h - r);
		arcPiece(x + w - r, y + h - r, r, r, 0, Math.PI / 2);
		side(x + w - r, y + h, x + r, y + h);
		arcPiece(x + r, y + h - r, r, r, Math.PI / 2, Math.PI / 2);
		side(x, y + h - r, x, y + r);
		arcPiece(x + r, y + r, r, r, Math.PI, Math.PI / 2);
		render(g, true, color, lineWidth, spec);
	}

	/** An ellipse (a circle when `rx == ry`) about (`cx`, `cy`), one piece from its rightmost point, clockwise. **/
	public static function ellipse(g:h2d.Graphics, cx:Float, cy:Float, rx:Float, ry:Float, color:Int, lineWidth:Float, spec:RoughEdgeSpec):Void {
		beginShape();
		arcPiece(cx, cy, rx, ry, 0, Math.PI * 2);
		render(g, true, color, lineWidth, spec);
	}

	/** What `drawPie` draws: from the centre to the arc's start, the arc, and back (angles in radians). **/
	public static function pie(g:h2d.Graphics, cx:Float, cy:Float, radius:Float, start:Float, arc:Float, color:Int, lineWidth:Float, spec:RoughEdgeSpec):Void {
		beginShape();
		// the centre to the arc's first point, filled in once the arc is written
		point(cx, cy);
		final spoke = srcLen;
		point(0, 0);
		endPiece();
		final arcFrom = srcLen;
		arcPiece(cx, cy, radius, radius, start, arc);
		final arcTo = srcLen;
		src[spoke] = src[arcFrom];
		src[spoke + 1] = src[arcFrom + 1];
		segment(src[arcTo - 2], src[arcTo - 1], cx, cy);
		render(g, true, color, lineWidth, spec);
	}

	/** A polygon of `points` (x, y, x, y, …), closed. **/
	public static function polygon(g:h2d.Graphics, points:Array<Float>, color:Int, lineWidth:Float, spec:RoughEdgeSpec):Void {
		polyLen = 0;
		for (v in points)
			putF(poly, polyLen++, v);
		endPolygon(g, color, lineWidth, spec);
	}

	/**
		A polygon given corner by corner, with no array of its own (codegen's redraw): `beginPolygon()`,
		`polygonPoint(x, y)` for each corner, then `endPolygon(…)` draws it, closed. Nothing else is drawn
		by `RoughEdge` between the first and the last.
	**/
	public static function beginPolygon():Void {
		polyLen = 0;
	}

	public static function polygonPoint(x:Float, y:Float):Void {
		putF(poly, polyLen++, x);
		putF(poly, polyLen++, y);
	}

	public static function endPolygon(g:h2d.Graphics, color:Int, lineWidth:Float, spec:RoughEdgeSpec):Void {
		final n = polyLen >> 1;
		if (n < 2)
			return;
		beginShape();
		for (i in 0...n) {
			final k = ((i + 1) % n) * 2;
			segment(poly[i * 2], poly[i * 2 + 1], poly[k], poly[k + 1]);
		}
		render(g, true, color, lineWidth, spec);
	}

	public static function line(g:h2d.Graphics, x0:Float, y0:Float, x1:Float, y1:Float, color:Int, lineWidth:Float, spec:RoughEdgeSpec):Void {
		beginShape();
		segment(x0, y0, x1, y1);
		render(g, false, color, lineWidth, spec);
	}

	/** A piece of points along an elliptic arc, about one every pixel and a half, from `start` over `arc` radians (clockwise on screen). **/
	static function arcPiece(cx:Float, cy:Float, rx:Float, ry:Float, start:Float, arc:Float):Void {
		final length = Math.abs(arc) * (Math.abs(rx) + Math.abs(ry)) / 2;
		var n = Math.ceil(length / 1.5);
		if (n < 8) n = 8;
		if (n > MAX_POINTS) n = MAX_POINTS;
		for (i in 0...n + 1) {
			final a = start + arc * i / n;
			point(cx + Math.cos(a) * rx, cy + Math.sin(a) * ry);
		}
		endPiece();
	}

	/**
		The outline in `src` (its pieces, each a run of points, its last the next one's first), moved as
		`spec` says, drawn: filled (`lineWidth` below 0) or stroked, and the fringe's tufts over it.
	**/
	static function render(g:h2d.Graphics, closed:Bool, color:Int, lineWidth:Float, spec:RoughEdgeSpec):Void {
		// a NaN step: that style is not given; one given is above 0
		final rough = spec.roughStep > 0;
		final fringe = spec.fringeStep > 0;
		if (spec.roughStep <= 0 || spec.fringeStep <= 0)
			throw BuilderError.of('graphics edge: ' + (spec.roughStep <= 0 ? 'rough' : 'fringe') + '\'s step is pixels between points, above 0, got '
				+ (spec.roughStep <= 0 ? spec.roughStep : spec.fringeStep), "graphics_edge");
		// outward is to the right of the way the outline runs where it runs clockwise on screen
		final outward = signedArea() >= 0 ? 1.0 : -1.0;
		// per piece: its moved points and how far along the piece each one stands
		var moved = 0;
		movedStart[0] = 0;
		for (s in 0...pieceCount) {
			final ps = pieceStart[s];
			final pe = pieceStart[s + 1];
			final length = pieceLength(ps, pe);
			putF(pieceLen, s, length);
			if (rough) {
				final step = spec.roughStep;
				if (length / step > MAX_POINTS)
					throw BuilderError.of('graphics edge: rough step $step cuts a piece ' + Math.round(length) + ' pixels long into more than $MAX_POINTS points', "graphics_edge");
				var j = 0;
				// the points go along the piece in order: each found from where the last one was
				atSeg = ps;
				atStart = 0.0;
				// the last point stands at least half a step before the piece's end (the next corner): one
				// closer turns the outline so sharply there that a stroke's join spikes out
				while (j * step < length - step * 0.5 || j == 0) {
					final d = j * step;
					at(ps, pe, d);
					var x = atX;
					var y = atY;
					final off = (hash(spec.roughSeed, s, j) * 2 - 1) * spec.roughAmount;
					if (j == 0) {
						// a piece's first point (a corner) moves both ways
						x += off;
						y += (hash(spec.roughSeed ^ 0x5BD1E995, s, j) * 2 - 1) * spec.roughAmount;
					} else {
						x += atNY * off;
						y -= atNX * off;
					}
					putF(mx, moved, x);
					putF(my, moved, y);
					putF(md, moved, d);
					moved++;
					j++;
				}
			} else {
				var d = 0.0;
				var i = ps;
				while (i + 3 < pe) {
					putF(mx, moved, src[i]);
					putF(my, moved, src[i + 1]);
					putF(md, moved, d);
					moved++;
					d += Math.sqrt(sq(src[i + 2] - src[i]) + sq(src[i + 3] - src[i + 1]));
					i += 2;
				}
			}
			putI(movedStart, s + 1, moved);
		}
		// an open outline ends at its last piece's end, moved as a piece's first point is
		var endX = 0.0;
		var endY = 0.0;
		if (!closed) {
			endX = src[srcLen - 2];
			endY = src[srcLen - 1];
			if (rough) {
				endX += (hash(spec.roughSeed, pieceCount, 0) * 2 - 1) * spec.roughAmount;
				endY += (hash(spec.roughSeed ^ 0x5BD1E995, pieceCount, 0) * 2 - 1) * spec.roughAmount;
			}
		}

		final alpha = HeapsUtils.alphaOf(color);
		if (lineWidth < 0)
			g.beginFill(color, alpha);
		else
			g.lineStyle(lineWidth, color, alpha);
		var first = true;
		var lastX = 0.0;
		var lastY = 0.0;
		for (i in 0...moved) {
			final x = mx[i];
			final y = my[i];
			if (first) {
				g.moveTo(x, y);
				first = false;
			} else if (x != lastX || y != lastY)
				g.lineTo(x, y);
			lastX = x;
			lastY = y;
		}
		if (closed)
			g.lineTo(mx[0], my[0]);
		else
			g.lineTo(endX, endY);
		if (lineWidth < 0)
			g.endFill();
		else
			g.lineStyle();

		if (!fringe)
			return;
		g.beginFill(color, alpha);
		// a stroked outline's tufts reach their length past the stroke's edge, not half hidden in it
		final reach = lineWidth > 0 ? lineWidth / 2 : 0.0;
		for (s in 0...pieceCount) {
			final length = pieceLen[s];
			final step = spec.fringeStep;
			if (length / step > MAX_POINTS)
				throw BuilderError.of('graphics edge: fringe step $step cuts a piece ' + Math.round(length) + ' pixels long into more than $MAX_POINTS tufts', "graphics_edge");
			final ms = movedStart[s];
			final me = movedStart[s + 1];
			// where the piece ends: the next piece's first point (or the open outline's end)
			final nextX = s + 1 < pieceCount ? mx[me] : (closed ? mx[0] : endX);
			final nextY = s + 1 < pieceCount ? my[me] : (closed ? my[0] : endY);
			var j = 0;
			// the tufts go along the piece in order: each found from the point the last one stood after
			var k = ms;
			while ((j + 0.5) * step < length) {
				final d = (j + 0.5) * step;
				// the moved outline's point at d, and its way there
				while (k + 1 < me && md[k + 1] <= d) {
					#if MULTIANIM_ALLOC_TRACK
					searchSteps++;
					#end
					k++;
				}
				final ax = mx[k];
				final ay = my[k];
				final bx = k + 1 < me ? mx[k + 1] : nextX;
				final by = k + 1 < me ? my[k + 1] : nextY;
				final bd = k + 1 < me ? md[k + 1] : length;
				final f = bd > md[k] ? (d - md[k]) / (bd - md[k]) : 0;
				final baseX = ax + (bx - ax) * f;
				final baseY = ay + (by - ay) * f;
				var tx = bx - ax;
				var ty = by - ay;
				final tl = Math.sqrt(tx * tx + ty * ty);
				if (tl > 0) {
					tx /= tl;
					ty /= tl;
					// out of a closed shape; either side of a line in turn
					final side = closed ? outward : (j % 2 == 0 ? 1.0 : -1.0);
					final nx = ty * side;
					final ny = -tx * side;
					final len = spec.fringeLength * (0.5 + 0.5 * hash(spec.fringeSeed, s, j));
					final lean = (hash(spec.fringeSeed ^ 0x27D4EB2F, s, j) * 2 - 1) * 0.4 * len;
					var half = (step < len ? step : len) * 0.35;
					if (half < 0.75) half = 0.75;
					g.moveTo(baseX - tx * half, baseY - ty * half);
					g.lineTo(baseX + nx * (len + reach) + tx * lean, baseY + ny * (len + reach) + ty * lean);
					g.lineTo(baseX + tx * half, baseY + ty * half);
				}
				j++;
			}
		}
		g.endFill();
	}

	// What `at` found: a point along a piece and the way the piece runs there (a unit vector).
	// Written and read within `render`, which calls nothing back: single-threaded, never re-entered.
	static var atX = 0.0;
	static var atY = 0.0;
	static var atNX = 1.0;
	static var atNY = 0.0;
	// Where `at` left off: the segment it found (its first number's index in `src`) and how far along
	// the piece that segment starts. Set to the piece's start before its first point; `d` only grows.
	static var atSeg = 0;
	static var atStart = 0.0;

	/**
		The point `d` pixels along the piece `src[ps ... pe]` (its last past its end) and the way it runs
		there, into `atX`, `atY`, `atNX`, `atNY`; looked for from where the last call found its point
		(`atSeg`, `atStart`), so the points of a piece in order are one walk along it.
	**/
	static function at(ps:Int, pe:Int, d:Float):Void {
		var i = atSeg;
		var start = atStart;
		while (i + 3 < pe) {
			#if MULTIANIM_ALLOC_TRACK
			searchSteps++;
			#end
			final dx = src[i + 2] - src[i];
			final dy = src[i + 3] - src[i + 1];
			final l = Math.sqrt(dx * dx + dy * dy);
			if (l > 0 && (d - start <= l || i + 5 >= pe)) {
				final f = (d - start) / l;
				atX = src[i] + dx * f;
				atY = src[i + 1] + dy * f;
				atNX = dx / l;
				atNY = dy / l;
				atSeg = i;
				atStart = start;
				return;
			}
			start += l;
			i += 2;
		}
		atX = src[ps];
		atY = src[ps + 1];
	}

	static function pieceLength(ps:Int, pe:Int):Float {
		var length = 0.0;
		var i = ps;
		while (i + 3 < pe) {
			length += Math.sqrt(sq(src[i + 2] - src[i]) + sq(src[i + 3] - src[i + 1]));
			i += 2;
		}
		return length;
	}

	/** Twice the outline's area, positive where it runs clockwise on screen (y down). **/
	static function signedArea():Float {
		var area = 0.0;
		for (s in 0...pieceCount) {
			final pe = pieceStart[s + 1];
			var i = pieceStart[s];
			while (i + 3 < pe) {
				area += src[i] * src[i + 3] - src[i + 2] * src[i + 1];
				i += 2;
			}
		}
		return area;
	}

	static inline function sq(v:Float):Float
		return v * v;

	/** Between 0 (included) and 1 (excluded), the same on every target for the same three numbers. **/
	public static function hash(seed:Int, a:Int, b:Int):Float {
		var h = seed ^ imul((a + 0x9E3779B9) | 0, 0x85EBCA6B) ^ imul((b + 0x7F4A7C15) | 0, 0xC2B2AE35);
		h = imul(h ^ (h >>> 16), 0x7FEB352D);
		h = imul(h ^ (h >>> 15), 0x846CA68B);
		h = h ^ (h >>> 16);
		return (h < 0 ? h + 4294967296.0 : h * 1.0) / 4294967296.0;
	}

	// 32-bit multiply on every target (an Int product is a double on JS)
	static inline function imul(a:Int, b:Int):Int {
		return (((a & 0xffff) * b) + ((((a >>> 16) * b) & 0xffff) << 16)) | 0;
	}
}
