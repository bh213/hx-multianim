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
}
