package bh.multianim;

import bh.base.FPoint;
import bh.multianim.MultiAnimParser;
import bh.base.Hex;

enum OffsetParity {
	EVEN;
	ODD;
}

/** The point a value chain stands for, as the coordinate parser reads the same text: so the builder
	and codegen take `.x`/`.y` of `$hex.cube(1, -1, 0).hexCorner(0, 1.0)` or `$grid.pos(1, 2).offset(3, 4)`
	with the code that places an element there (`calculatePosition`, `coordsToXYExprs`). */
class CoordinateChains {
	/** The coordinates of `rv` (an `RVMethodCall`, or an `RVChainedMethodCall` of `.hexCorner`,
		`.hexEdge`, `.offset` after one), or null for what is no point (`$ctx.font("dd")`, an extraPoint). */
	public static function ofChain(rv:ReferenceableValue):Null<Coordinates> {
		return switch rv {
			case RVMethodCall(ref, method, args): ofCall(ref, method, args);
			case RVChainedMethodCall(base, method, args):
				final inner = ofChain(base);
				if (inner == null)
					null;
				else switch inner {
					// A named system wraps the whole chain, as the coordinate parser's wrapNamed
					case NAMED_COORD(name, coord):
						final c = chained(coord, method, args);
						c == null ? null : NAMED_COORD(name, c);
					default: chained(inner, method, args);
				}
			default: null;
		};
	}

	static function chained(base:Coordinates, method:String, args:Array<ReferenceableValue>):Null<Coordinates> {
		return switch method {
			case "hexCorner" | "hexEdge" if (args.length == 1 || args.length == 2):
				final factor = args.length == 2 ? args[1] : RVFloat(1.0);
				switch base {
					case SELECTED_HEX_CUBE(_, _, _) | SELECTED_HEX_OFFSET(_, _, _) | SELECTED_HEX_DOUBLED(_, _) | SELECTED_HEX_PIXEL(_, _):
						method == "hexCorner" ? SELECTED_HEX_CELL_CORNER(base, args[0], factor) : SELECTED_HEX_CELL_EDGE(base, args[0], factor);
					default: null;
				}
			case "offset" if (args.length == 2): WITH_OFFSET(base, args[0], args[1]);
			default: null;
		};
	}

	static function ofCall(ref:String, method:String, args:Array<ReferenceableValue>):Null<Coordinates> {
		final plainHex = ref == "hex" || ref == "ctx.hex";
		final plainGrid = ref == "grid" || ref == "ctx.grid";
		inline function factorAt(i:Int):ReferenceableValue
			return args.length > i ? args[i] : RVFloat(1.0);
		final coord:Null<Coordinates> = if (method == "pos") {
			if (plainHex) null;
			else if (args.length == 4) WITH_OFFSET(SELECTED_GRID_POSITION(args[0], args[1]), args[2], args[3]);
			else if (args.length == 2) SELECTED_GRID_POSITION(args[0], args[1]);
			else null;
		} else if (plainGrid) {
			null;
		} else switch method {
			case "cube" if (args.length == 3): SELECTED_HEX_CUBE(args[0], args[1], args[2]);
			case "offset" if (args.length == 2): SELECTED_HEX_OFFSET(args[0], args[1], EVEN);
			case "offset" if (args.length == 3):
				switch args[2] {
					case RVString("even"): SELECTED_HEX_OFFSET(args[0], args[1], EVEN);
					case RVString("odd"): SELECTED_HEX_OFFSET(args[0], args[1], ODD);
					default: null;
				}
			case "doubled" if (args.length == 2): SELECTED_HEX_DOUBLED(args[0], args[1]);
			case "pixel" if (args.length == 2): SELECTED_HEX_PIXEL(args[0], args[1]);
			case "corner" if (args.length == 1 || args.length == 2): SELECTED_HEX_CORNER(args[0], factorAt(1));
			case "edge" if (args.length == 1 || args.length == 2): SELECTED_HEX_EDGE(args[0], factorAt(1));
			default: null;
		};
		if (coord == null)
			return null;
		return plainHex || plainGrid ? coord : NAMED_COORD(ref, coord);
	}
}

enum CoordinateSystemDef {
	NamedGrid(system:GridCoordinateSystem);
	NamedHex(system:HexCoordinateSystem);
}

enum Coordinates {
	ZERO;
	OFFSET(x:ReferenceableValue, y:ReferenceableValue);
	LAYOUT(layoutName:String, index:Null<ReferenceableValue>);
	SELECTED_GRID_POSITION(gridX:ReferenceableValue, gridY:ReferenceableValue);
	SELECTED_HEX_CORNER(count:ReferenceableValue, factor:ReferenceableValue);
	SELECTED_HEX_EDGE(direction:ReferenceableValue, factor:ReferenceableValue);
	SELECTED_HEX_CUBE(q:ReferenceableValue, r:ReferenceableValue, s:ReferenceableValue);
	SELECTED_HEX_OFFSET(col:ReferenceableValue, row:ReferenceableValue, parity:OffsetParity);
	SELECTED_HEX_DOUBLED(col:ReferenceableValue, row:ReferenceableValue);
	SELECTED_HEX_PIXEL(x:ReferenceableValue, y:ReferenceableValue);
	SELECTED_HEX_CELL_CORNER(cell:Coordinates, cornerIndex:ReferenceableValue, factor:ReferenceableValue);
	SELECTED_HEX_CELL_EDGE(cell:Coordinates, direction:ReferenceableValue, factor:ReferenceableValue);
	NAMED_COORD(name:String, coord:Coordinates);
	WITH_OFFSET(base:Coordinates, offsetX:ReferenceableValue, offsetY:ReferenceableValue);
	EXTRA_POINT_REF(elementName:String, pointName:String, fallback:Null<Coordinates>);
	EXTRA_POINT_ANIM(filename:String, animName:String, pointName:String, selector:Map<String, ReferenceableValue>,
		fallback:Null<Coordinates>);
	/** `$hero.point("hand_r")`: a settled output of the integration point named `hero` (`ext`), where it draws the
	 *  point; worked out when it is built and again when an input of it changes. */
	EXT_POINT(elementName:String, pointName:String);
}

@:using(bh.multianim.CoordinateSystems.HexCoordinateSystemHelper)
typedef HexCoordinateSystem = {
	var hexLayout:HexLayout;
}

@:using(bh.multianim.CoordinateSystems)
typedef GridCoordinateSystem = {
	var spacingX:Int;
	var spacingY:Int;
}

function resolveAsGrid(system:GridCoordinateSystem, gridX:Int, gridY:Int, offsetX:Int = 0, offsetY:Int = 0):FPoint {
	return {x: system.spacingX * gridX + offsetX, y: system.spacingY * gridY + offsetY};
}

class HexCoordinateSystemHelper {
	inline static function returnPosition(x, y):FPoint {
		return {x: x, y: y};
	}

	public static function resolveAsHexEdge(system:HexCoordinateSystem, direction:Int, factor:Float) {
		final pos = system.hexLayout.polygonEdge(Hex.zero(), direction, factor);
		return returnPosition(pos.x, pos.y);
	}

	public static function resolveAsHexPosition(system:HexCoordinateSystem, hex:Hex) {
		final pos = system.hexLayout.hexToPixel(hex);
		return returnPosition(pos.x, pos.y);
	}

	public static function resolveAsHexCorner(system:HexCoordinateSystem, count, factor) {
		final pos = system.hexLayout.polygonCorner(Hex.zero(), count, factor);
		return returnPosition(pos.x, pos.y);
	}

	public static function resolveAsHexCellCorner(system:HexCoordinateSystem, hex:Hex, count:Int, factor:Float) {
		final pos = system.hexLayout.polygonCorner(hex, count, factor);
		return returnPosition(pos.x, pos.y);
	}

	public static function resolveAsHexCellEdge(system:HexCoordinateSystem, hex:Hex, direction:Int, factor:Float) {
		final pos = system.hexLayout.polygonEdge(hex, direction, factor);
		return returnPosition(pos.x, pos.y);
	}

	public static function resolveHexCube(system:HexCoordinateSystem, q:Float, r:Float, s:Float):FPoint {
		final hex = if (q == Math.ffloor(q) && r == Math.ffloor(r) && s == Math.ffloor(s)) {
			new Hex(Std.int(q), Std.int(r), Std.int(s));
		} else {
			new FractionalHex(q, r, s).round();
		}
		final pos = system.hexLayout.hexToPixel(hex);
		return returnPosition(pos.x, pos.y);
	}

	public static function resolveHexOffset(system:HexCoordinateSystem, col:Int, row:Int, parity:OffsetParity):FPoint {
		final parityVal = switch (parity) {
			case EVEN: OffsetCoord.EVEN;
			case ODD: OffsetCoord.ODD;
		};
		final hex = switch (system.hexLayout.orientation) {
			case POINTY: OffsetCoord.roffsetToCube(parityVal, new OffsetCoord(col, row));
			case FLAT: OffsetCoord.qoffsetToCube(parityVal, new OffsetCoord(col, row));
		};
		final pos = system.hexLayout.hexToPixel(hex);
		return returnPosition(pos.x, pos.y);
	}

	public static function resolveHexDoubled(system:HexCoordinateSystem, col:Int, row:Int):FPoint {
		final hex = switch (system.hexLayout.orientation) {
			case POINTY: DoubledCoord.rdoubledToCube(new DoubledCoord(col, row));
			case FLAT: DoubledCoord.qdoubledToCube(new DoubledCoord(col, row));
		};
		final pos = system.hexLayout.hexToPixel(hex);
		return returnPosition(pos.x, pos.y);
	}

	public static function resolveHexPixel(system:HexCoordinateSystem, x:Float, y:Float):FPoint {
		final hex = system.hexLayout.pixelToHex(new FPoint(x, y)).round();
		final pos = system.hexLayout.hexToPixel(hex);
		return returnPosition(pos.x, pos.y);
	}

	public static function resolveHexToHex(system:HexCoordinateSystem, q:Float, r:Float, s:Float):Hex {
		if (q == Math.ffloor(q) && r == Math.ffloor(r) && s == Math.ffloor(s)) {
			return new Hex(Std.int(q), Std.int(r), Std.int(s));
		}
		return new FractionalHex(q, r, s).round();
	}
}

