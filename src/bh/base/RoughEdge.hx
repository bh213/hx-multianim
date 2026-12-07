package bh.base;

import bh.multianim.BuilderError;

/**
	A shape's edge style, `edge: rough(amount, step, seed: n) fringe(length, step, seed: n)` on a
	`graphics()` shape, resolved: a NaN step is no rough outline (or no fringe); a step given is above 0.
**/
class RoughEdgeSpec {
	public final roughAmount:Float;
	public final roughStep:Float;
	public final roughSeed:Int;
	public final fringeLength:Float;
	public final fringeStep:Float;
	public final fringeSeed:Int;

	public function new(roughAmount:Float, roughStep:Float, roughSeed:Int, fringeLength:Float, fringeStep:Float, fringeSeed:Int) {
		this.roughAmount = roughAmount;
		this.roughStep = roughStep;
		this.roughSeed = roughSeed;
		this.fringeLength = fringeLength;
		this.fringeStep = fringeStep;
		this.fringeSeed = fringeSeed;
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
**/
class RoughEdge {
	/** The most points a piece may be cut into: a step far smaller than the piece is a mistake, not a look. **/
	static inline final MAX_POINTS = 20000;

	public static function rect(g:h2d.Graphics, x:Float, y:Float, w:Float, h:Float, color:Int, lineWidth:Float, spec:RoughEdgeSpec):Void {
		render(g, [[x, y, x + w, y], [x + w, y, x + w, y + h], [x + w, y + h, x, y + h], [x, y + h, x, y]], true, color, lineWidth, spec);
	}

	public static function roundRect(g:h2d.Graphics, x:Float, y:Float, w:Float, h:Float, radius:Float, color:Int, lineWidth:Float, spec:RoughEdgeSpec):Void {
		var r = radius;
		if (r > w / 2) r = w / 2;
		if (r > h / 2) r = h / 2;
		if (r <= 0) {
			rect(g, x, y, w, h, color, lineWidth, spec);
			return;
		}
		final pieces:Array<Array<Float>> = [];
		inline function side(x0:Float, y0:Float, x1:Float, y1:Float)
			if (x0 != x1 || y0 != y1) pieces.push([x0, y0, x1, y1]);
		side(x + r, y, x + w - r, y);
		pieces.push(arcPoints(x + w - r, y + r, r, r, -Math.PI / 2, Math.PI / 2));
		side(x + w, y + r, x + w, y + h - r);
		pieces.push(arcPoints(x + w - r, y + h - r, r, r, 0, Math.PI / 2));
		side(x + w - r, y + h, x + r, y + h);
		pieces.push(arcPoints(x + r, y + h - r, r, r, Math.PI / 2, Math.PI / 2));
		side(x, y + h - r, x, y + r);
		pieces.push(arcPoints(x + r, y + r, r, r, Math.PI, Math.PI / 2));
		render(g, pieces, true, color, lineWidth, spec);
	}

	/** An ellipse (a circle when `rx == ry`) about (`cx`, `cy`), one piece from its rightmost point, clockwise. **/
	public static function ellipse(g:h2d.Graphics, cx:Float, cy:Float, rx:Float, ry:Float, color:Int, lineWidth:Float, spec:RoughEdgeSpec):Void {
		render(g, [arcPoints(cx, cy, rx, ry, 0, Math.PI * 2)], true, color, lineWidth, spec);
	}

	/** What `drawPie` draws: from the centre to the arc's start, the arc, and back (angles in radians). **/
	public static function pie(g:h2d.Graphics, cx:Float, cy:Float, radius:Float, start:Float, arc:Float, color:Int, lineWidth:Float, spec:RoughEdgeSpec):Void {
		final curve = arcPoints(cx, cy, radius, radius, start, arc);
		final n = curve.length;
		render(g, [[cx, cy, curve[0], curve[1]], curve, [curve[n - 2], curve[n - 1], cx, cy]], true, color, lineWidth, spec);
	}

	/** A polygon of `points` (x, y, x, y, …), closed. **/
	public static function polygon(g:h2d.Graphics, points:Array<Float>, color:Int, lineWidth:Float, spec:RoughEdgeSpec):Void {
		final n = points.length >> 1;
		if (n < 2)
			return;
		final pieces = [for (i in 0...n) [points[i * 2], points[i * 2 + 1], points[((i + 1) % n) * 2], points[((i + 1) % n) * 2 + 1]]];
		render(g, pieces, true, color, lineWidth, spec);
	}

	public static function line(g:h2d.Graphics, x0:Float, y0:Float, x1:Float, y1:Float, color:Int, lineWidth:Float, spec:RoughEdgeSpec):Void {
		render(g, [[x0, y0, x1, y1]], false, color, lineWidth, spec);
	}

	/** Points along an elliptic arc, about one every pixel and a half, from `start` over `arc` radians (clockwise on screen). **/
	static function arcPoints(cx:Float, cy:Float, rx:Float, ry:Float, start:Float, arc:Float):Array<Float> {
		final length = Math.abs(arc) * (Math.abs(rx) + Math.abs(ry)) / 2;
		var n = Math.ceil(length / 1.5);
		if (n < 8) n = 8;
		if (n > MAX_POINTS) n = MAX_POINTS;
		final out:Array<Float> = [];
		for (i in 0...n + 1) {
			final a = start + arc * i / n;
			out.push(cx + Math.cos(a) * rx);
			out.push(cy + Math.sin(a) * ry);
		}
		return out;
	}

	/**
		The outline of `pieces` (each a run of points, x, y, …, its last the next one's first), moved as
		`spec` says, drawn: filled (`lineWidth` below 0) or stroked, and the fringe's tufts over it.
	**/
	static function render(g:h2d.Graphics, pieces:Array<Array<Float>>, closed:Bool, color:Int, lineWidth:Float, spec:RoughEdgeSpec):Void {
		// a NaN step: that style is not given; one given is above 0
		final rough = spec.roughStep > 0;
		final fringe = spec.fringeStep > 0;
		if (spec.roughStep <= 0 || spec.fringeStep <= 0)
			throw BuilderError.of('graphics edge: ' + (spec.roughStep <= 0 ? 'rough' : 'fringe') + '\'s step is pixels between points, above 0, got '
				+ (spec.roughStep <= 0 ? spec.roughStep : spec.fringeStep), "graphics_edge");
		// outward is to the right of the way the outline runs where it runs clockwise on screen
		final outward = signedArea(pieces) >= 0 ? 1.0 : -1.0;
		// per piece: its moved points and how far along the piece each one stands
		final px:Array<Array<Float>> = [];
		final py:Array<Array<Float>> = [];
		final pd:Array<Array<Float>> = [];
		for (s in 0...pieces.length) {
			final piece = pieces[s];
			final length = pieceLength(piece);
			final xs:Array<Float> = [];
			final ys:Array<Float> = [];
			final ds:Array<Float> = [];
			if (rough) {
				final step = spec.roughStep;
				if (length / step > MAX_POINTS)
					throw BuilderError.of('graphics edge: rough step $step cuts a piece ' + Math.round(length) + ' pixels long into more than $MAX_POINTS points', "graphics_edge");
				var j = 0;
				// the last point stands at least half a step before the piece's end (the next corner): one
				// closer turns the outline so sharply there that a stroke's join spikes out
				while (j * step < length - step * 0.5 || j == 0) {
					final d = j * step;
					at(piece, d);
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
					xs.push(x);
					ys.push(y);
					ds.push(d);
					j++;
				}
			} else {
				var d = 0.0;
				var i = 0;
				while (i + 3 < piece.length) {
					xs.push(piece[i]);
					ys.push(piece[i + 1]);
					ds.push(d);
					d += Math.sqrt(sq(piece[i + 2] - piece[i]) + sq(piece[i + 3] - piece[i + 1]));
					i += 2;
				}
			}
			px.push(xs);
			py.push(ys);
			pd.push(ds);
		}
		// an open outline ends at its last piece's end, moved as a piece's first point is
		var endX = 0.0;
		var endY = 0.0;
		if (!closed) {
			final last = pieces[pieces.length - 1];
			endX = last[last.length - 2];
			endY = last[last.length - 1];
			if (rough) {
				endX += (hash(spec.roughSeed, pieces.length, 0) * 2 - 1) * spec.roughAmount;
				endY += (hash(spec.roughSeed ^ 0x5BD1E995, pieces.length, 0) * 2 - 1) * spec.roughAmount;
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
		for (s in 0...px.length) {
			final xs = px[s];
			final ys = py[s];
			for (i in 0...xs.length) {
				if (first) {
					g.moveTo(xs[i], ys[i]);
					first = false;
				} else if (xs[i] != lastX || ys[i] != lastY)
					g.lineTo(xs[i], ys[i]);
				lastX = xs[i];
				lastY = ys[i];
			}
		}
		if (closed)
			g.lineTo(px[0][0], py[0][0]);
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
		for (s in 0...pieces.length) {
			final length = pieceLength(pieces[s]);
			final step = spec.fringeStep;
			if (length / step > MAX_POINTS)
				throw BuilderError.of('graphics edge: fringe step $step cuts a piece ' + Math.round(length) + ' pixels long into more than $MAX_POINTS tufts', "graphics_edge");
			final xs = px[s];
			final ys = py[s];
			final ds = pd[s];
			// where the piece ends: the next piece's first point (or the open outline's end)
			final nextX = s + 1 < px.length ? px[s + 1][0] : (closed ? px[0][0] : endX);
			final nextY = s + 1 < py.length ? py[s + 1][0] : (closed ? py[0][0] : endY);
			var j = 0;
			while ((j + 0.5) * step < length) {
				final d = (j + 0.5) * step;
				// the moved outline's point at d, and its way there
				var k = 0;
				while (k + 1 < ds.length && ds[k + 1] <= d)
					k++;
				final ax = xs[k];
				final ay = ys[k];
				final bx = k + 1 < xs.length ? xs[k + 1] : nextX;
				final by = k + 1 < ys.length ? ys[k + 1] : nextY;
				final bd = k + 1 < ds.length ? ds[k + 1] : length;
				final f = bd > ds[k] ? (d - ds[k]) / (bd - ds[k]) : 0;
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

	/** The point `d` pixels along a piece (its last past its end) and the way it runs there, into `atX`, `atY`, `atNX`, `atNY`. **/
	static function at(piece:Array<Float>, d:Float):Void {
		var left = d;
		var i = 0;
		while (i + 3 < piece.length) {
			final dx = piece[i + 2] - piece[i];
			final dy = piece[i + 3] - piece[i + 1];
			final l = Math.sqrt(dx * dx + dy * dy);
			if (l > 0 && (left <= l || i + 5 >= piece.length)) {
				final f = left / l;
				atX = piece[i] + dx * f;
				atY = piece[i + 1] + dy * f;
				atNX = dx / l;
				atNY = dy / l;
				return;
			}
			left -= l;
			i += 2;
		}
		atX = piece[0];
		atY = piece[1];
	}

	static function pieceLength(piece:Array<Float>):Float {
		var length = 0.0;
		var i = 0;
		while (i + 3 < piece.length) {
			length += Math.sqrt(sq(piece[i + 2] - piece[i]) + sq(piece[i + 3] - piece[i + 1]));
			i += 2;
		}
		return length;
	}

	/** Twice the outline's area, positive where it runs clockwise on screen (y down). **/
	static function signedArea(pieces:Array<Array<Float>>):Float {
		var area = 0.0;
		for (piece in pieces) {
			var i = 0;
			while (i + 3 < piece.length) {
				area += piece[i] * piece[i + 3] - piece[i + 2] * piece[i + 1];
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
