package bh.base;

import bh.stateanim.AnimationFrame;

/**
	A bitmap of a sheet's picture. A picture whose atlas entry (or page) says `origin: frame` is drawn
	where it sat in its untrimmed frame (`placed`), aligned and pivoted over the frame, and whatever
	asks its size (`getSize`: a flow) gets the whole frame, not only what is visible of it; any other
	picture is drawn as an `h2d.Bitmap` draws it. The builder and codegen both make one for a
	`bitmap(sheet(…))`, so a sheet name a parameter changes can go from one kind to the other.
**/
@:nullSafety
class FramedBitmap extends h2d.Bitmap {
	var framed = false;
	var frameX = 0.;
	var frameY = 0.;
	var frameW = 0.;
	var frameH = 0.;

	/** `frame` when a picture of it is drawn in its frame: `origin: frame`, its untrimmed size known. Null otherwise. **/
	public static function framedOf(frame:Null<AnimationFrame>):Null<AnimationFrame> {
		return frame != null && frame.framed && frame.width > 0 && frame.height > 0 ? frame : null;
	}

	/** `framedOf` read from an atlas entry (`IAtlas2.getEntry`): a frame made only for a picture
	 *  drawn in its frame, nothing for any other. **/
	public static function framedOfEntry(entry:Null<bh.base.Atlas2.AtlasEntry>):Null<AnimationFrame> {
		return entry != null && entry.framed == true && entry.width > 0 && entry.height > 0 ? new AnimationFrame(entry.t, 0, entry.offsetX,
			entry.offsetY, entry.width, entry.height, true) : null;
	}

	/**
		A copy of `tile` (`frame`'s trimmed picture) drawn where it sat in `frame`, with the point (`ax`,
		`ay`) of the frame at the origin: 0 to 1 of the frame's width and height, so 0, 0 its top left,
		0.5, 0.5 its centre, a pivot's ratios. The offset's y is from the frame's bottom, as an atlas
		writes it.
	**/
	public static function placed(tile:h2d.Tile, frame:AnimationFrame, ax:Float, ay:Float):h2d.Tile {
		final top = frame.height - tile.height - frame.offsety;
		return tile.sub(0, 0, tile.width, tile.height, frame.offsetx - ax * frame.width, top - ay * frame.height);
	}

	/** Its size is `frame`'s, placed at (`ax`, `ay`) of it as `placed` places the picture; with null, its picture's. **/
	public function setFrame(frame:Null<AnimationFrame>, ax:Float, ay:Float):Void {
		mirrorTile = null; // a mirror is within the frame
		if (frame == null) {
			framed = false;
			return;
		}
		framed = true;
		frameW = frame.width;
		frameH = frame.height;
		frameX = -ax * frameW;
		frameY = -ay * frameH;
	}

	override function getBoundsRec(relativeTo:h2d.Object, out:h2d.col.Bounds, forSize:Bool) {
		super.getBoundsRec(relativeTo, out, forSize);
		// its size is the whole frame; what it covers (a hit test, a tooltip) is the picture alone
		if (framed && forSize)
			addBounds(relativeTo, out, frameX, frameY, frameW, frameH);
	}

	// `flipX:` / `flipY:` on the bitmap: drawn mirrored, its bounds and size as unmirrored
	var mirrorX = false;
	var mirrorY = false;
	// the mirrored copy drawn, made again when the tile (or its place) changes
	var mirrorOf:Null<h2d.Tile> = null;
	var mirrorDx = 0.;
	var mirrorDy = 0.;
	var mirrorU = 0.;
	var mirrorV = 0.;
	var mirrorW = 0.;
	var mirrorH = 0.;
	var mirrorTile:Null<h2d.Tile> = null;

	/** Its picture mirrored left to right (`x`) and top to bottom (`y`) where it is drawn: within its
	 *  frame for a picture drawn in its frame, else within the picture's own box. Tiles set later
	 *  (a parameter's) are drawn mirrored too. **/
	public function setMirror(x:Bool, y:Bool):Void {
		if (mirrorX == x && mirrorY == y) return;
		mirrorX = x;
		mirrorY = y;
		mirrorOf = null;
		mirrorTile = null;
	}

	/**
		A copy of `tile` mirrored within the box from `boxX`, `boxY`, `boxW` wide and `boxH` high (its
		own box when not given): drawn where the box was, reversed.
	**/
	public static function mirrored(tile:h2d.Tile, x:Bool, y:Bool, ?boxX:Float, ?boxY:Float, ?boxW:Float, ?boxH:Float):h2d.Tile {
		final m = tile.clone();
		if (x) {
			m.flipX();
			final bx:Float = boxX ?? tile.dx;
			final bw:Float = boxW ?? tile.width;
			m.dx = 2 * bx + bw - tile.dx - tile.width;
		}
		if (y) {
			m.flipY();
			final by:Float = boxY ?? tile.dy;
			final bh:Float = boxH ?? tile.height;
			m.dy = 2 * by + bh - tile.dy - tile.height;
		}
		return m;
	}

	override function draw(ctx:h2d.RenderContext) {
		final t = tile;
		if ((!mirrorX && !mirrorY) || t == null || width != null || height != null) {
			super.draw(ctx);
			return;
		}
		var m = mirrorTile;
		if (m == null || mirrorOf != t || mirrorDx != t.dx || mirrorDy != t.dy || mirrorU != t.x || mirrorV != t.y || mirrorW != t.width
			|| mirrorH != t.height) {
			m = framed ? mirrored(t, mirrorX, mirrorY, frameX, frameY, frameW, frameH) : mirrored(t, mirrorX, mirrorY);
			mirrorTile = m;
			mirrorOf = t;
			mirrorDx = t.dx;
			mirrorDy = t.dy;
			mirrorU = t.x;
			mirrorV = t.y;
			mirrorW = t.width;
			mirrorH = t.height;
		}
		emitTile(ctx, m);
	}
}
