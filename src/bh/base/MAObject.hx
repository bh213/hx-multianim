package bh.base;

import bh.base.FontManager;
import bh.base.HeapsUtils.solidBitmap;
import bh.multianim.MultiAnimParser.ResolvedSettings;
import h2d.Font;
import h2d.Object;
import h2d.col.Bounds;

@:nullSafety
enum MultiAnimObjectData {
	MAInteractive(width:Int, height:Int, identifier:String, metadata:ResolvedSettings);
    MADraggable(width:Int, height:Int);
}

@:nullSafety
class MAObject extends h2d.Object {
	// Mutable so incremental updates (builder trackExpression / codegen exprUpdate) can rewrite
	// MAInteractive(w, h, ...) when a $param-driven size changes. Hit tests, getBoundsRec, and
	// wrapper w/h consumers re-read this on every call, so reassignment propagates naturally.
	public var multiAnimType:MultiAnimObjectData;

	/** An interactive whose shape is not its rectangle (a 3D thing's, found by a ray:
	 *  `bh.ui.UIInteractives3D`) answers here whether a point of the scene is on it; null, the rectangle. */
	public var hitTest:Null<(x:Float, y:Float) -> Bool> = null;

    
	public function new(maType, debug:Bool, ?parent) {
		super(parent);
		multiAnimType = maType;

        switch maType {
            case MAInteractive(width, height, identifier, _):
                if (debug) {
                    var bitmap = solidBitmap(0x80FF8000, width, height, this);
                    var font = hxd.res.DefaultFont.get();
                    var text = new h2d.Text(font, bitmap);
                    text.text = 'interactive $identifier';
                    text.textAlign = Center;
                    text.y = height/2 - text.textHeight/2;
                    text.maxWidth = width;
                }
            case MADraggable(width, height):
                if (debug) {
                    var bitmap = solidBitmap(0x80FF8000, width, height, this);
                    var font = hxd.res.DefaultFont.get();
                    var text = new h2d.Text(font, bitmap);
                    text.text = 'draggable';
                    text.textAlign = Center;
                    text.y = height/2 - text.textHeight/2;
                    text.maxWidth = width;
                }
        }
        
	}

    override function getBoundsRec(relativeTo:Object, out:Bounds, forSize:Bool) {
        super.getBoundsRec(relativeTo, out, forSize);

        switch multiAnimType {
            case MAInteractive(width, height, _, _):
                addBounds(relativeTo, out, 0, 0, width, height);
            case MADraggable(width, height):
                
        }
    }
}
