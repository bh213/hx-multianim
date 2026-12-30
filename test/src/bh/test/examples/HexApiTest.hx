package bh.test.examples;

import utest.Assert;
import bh.base.Hex;
import bh.base.Hex.OffsetCoord;
import bh.base.Hex.HexLayout;
import bh.base.GridDirection;

/**
 * Unit tests for the public Hex coordinate-conversion API.
 */
class HexApiTest extends utest.Test {
	@Test
	public function testToOffsetCoordinatesRoundTripsThroughOddQConversion():Void {
		// OffsetCoord conversions require the parity constant EVEN (+1) or
		// ODD (-1). toOffsetCoordinates() must commit to one parity so the
		// result round-trips through the matching qoffsetToCube call. Passing
		// the invalid offset 0 happens to mimic ODD for positive columns but
		// diverges on negative odd columns — silently corrupting coordinates.
		final samples = [
			new Hex(0, 0, 0),
			new Hex(1, 0, -1),
			new Hex(2, -1, -1),
			new Hex(5, -2, -3),
			new Hex(-1, 0, 1),
			new Hex(-3, 1, 2),
		];
		for (hex in samples) {
			final oc = hex.toOffsetCoordinates();
			final back = OffsetCoord.qoffsetToCube(OffsetCoord.ODD, oc);
			Assert.equals(hex.q, back.q, 'q must round-trip for hex ' + hex.toString() + ', got ' + back.toString());
			Assert.equals(hex.r, back.r, 'r must round-trip for hex ' + hex.toString() + ' through odd-q offset coordinates, got ' + back.toString());
		}
	}

	@Test
	public function testDirectionToAngleReflectsLayoutOrientation():Void {
		// POINTY layouts start half a hex-side rotated from FLAT layouts
		// (start_angle 0.5 in 1/6-turn units = 30°). directionToAngle must
		// reflect the layout's orientation, not report the same angle for both.
		final flat = HexLayout.createFromFloats(FLAT, 20, 20);
		final pointy = HexLayout.createFromFloats(POINTY, 20, 20);

		final flatDeg:Float = flat.directionToAngle(DIRECTION_RIGHT).degreesValue();
		final pointyDeg:Float = pointy.directionToAngle(DIRECTION_RIGHT).degreesValue();

		Assert.floatEquals(30.0, (pointyDeg - flatDeg + 360) % 360, 0.001,
			'POINTY direction angle must be offset 30° from FLAT (start_angle), got flat=$flatDeg pointy=$pointyDeg');
	}

	@Test
	public function testTheEdgeTowardADirectionFacesThatNeighbourOnBothLayouts():Void {
		// BLD-30: on a flat layout `polygonEdge(h, d)` (`$hex.edge(d)`) and `outline()` took the edge
		// toward d+1: they paired corners d and d+1, right only for pointy.
		for (orientation in [POINTY, FLAT]) {
			final layout = HexLayout.createFromFloats(orientation, 20, 20);
			final center = layout.hexToPixel(Hex.zero());
			for (direction in GridDirection.allDirections()) {
				final d = direction.toInt();
				final neighbour = layout.hexToPixel(Hex.add(Hex.zero(), direction.toHex()));
				final edge = layout.polygonEdge(Hex.zero(), d);
				// the edge's middle lies half way to the neighbour's centre
				Assert.floatEquals((neighbour.x - center.x) / 2, edge.x - center.x, 0.001, orientation + " edge " + d + " x");
				Assert.floatEquals((neighbour.y - center.y) / 2, edge.y - center.y, 0.001, orientation + " edge " + d + " y");
			}
			// one hex's outline: six edges, each in the order of the directions
			final outline = layout.outline([Hex.zero()]);
			Assert.equals(12, outline.length, orientation + ": two corners per edge");
			for (direction in GridDirection.allDirections()) {
				final i = direction.toInt();
				final edge = layout.polygonEdge(Hex.zero(), i);
				Assert.floatEquals(edge.x, (outline[i * 2].x + outline[i * 2 + 1].x) / 2, 0.001, orientation + " outline edge " + i + " x");
				Assert.floatEquals(edge.y, (outline[i * 2].y + outline[i * 2 + 1].y) / 2, 0.001, orientation + " outline edge " + i + " y");
			}
			// two neighbours' outline leaves out the edge they share
			final pair = layout.outline([Hex.zero(), new Hex(1, 0, -1)]);
			Assert.equals(20, pair.length, orientation + ": the shared edge is left out of both");
		}
	}
}
