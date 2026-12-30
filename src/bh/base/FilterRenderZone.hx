package bh.base;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;

/**
	A mask (`h2d.Mask`, a list's clip) clips where it is drawn, wherever it is drawn into. Heaps'
	`h2d.RenderContext.setRZ` gets three things wrong, and this build macro, put on `RenderContext` by
	`AtlasMacroInit.init()`, puts them right:
	- Inside a filter it maps the zone into the filter's texture and then through the screen's
	  viewport as well (`scene.viewportA * engine.width / 2`, `viewportX`), as if it were drawing to
	  the screen, and never takes away where the filter's texture starts: a mask under a filter clipped
	  off to the side by the content left of it, and at a page zoom that is not whole by the zoom
	  again. The zone goes through the target the filter draws into (its own view, `pushTarget`'s)
	  instead, and so for any texture drawn into (`drawTo` from a zoomed scene too).
	- To the screen it takes the window's size (`engine.width`) for the size of what is drawn into,
	  which a texture pushed on the engine is not: `Scene.captureBitmap` draws the scene into a
	  texture of the scene's size, and a mask there clipped at its size times the window's over the
	  scene's (a quarter of it in a window half the size). The zone goes through the target the
	  engine draws into, the window when there is none.
	- It cuts the zone's left edge and its width down to whole pixels each, so at a scale that is not
	  whole (a zoomed scene, a scaled object) the right and bottom edges came up to two pixels short of
	  what the mask holds. Each edge is put where the GPU puts the edge of something drawn there: the
	  first pixel whose centre is inside.
	A flipped object's zone is put the right way round. Compile with `-D multianim_heaps_render_zone`
	to keep Heaps' `setRZ` whole.
**/
class FilterRenderZone {
	public static function init():Void {
		if (Context.defined("multianim_heaps_render_zone")) return;
		haxe.macro.Compiler.addMetadata("@:build(bh.base.FilterRenderZone.build())", "h2d.RenderContext");
	}

	public static function build():Array<Field> {
		final fields = Context.getBuildFields();
		for (field in fields) {
			if (field.name != "setRZ")
				continue;
			switch field.kind {
				case FFun(fn) if (fn.expr != null && fn.args.length == 4 && haxe.macro.ExprTools.toString(fn.expr).indexOf("filterMatrixA") >= 0):
					final heaps = fn.expr;
					fn.expr = macro {
						hasRenderZone = true;
						renderX = x;
						renderY = y;
						renderW = w;
						renderH = h;
						final x2 = x + w;
						final y2 = y + h;
						// the zone's corners in the pixels of what is drawn into
						var ax:Float, ay:Float, bx:Float, by:Float;
						if (curTarget != null) {
							// Into a texture (a filter's, drawTo's): the zone in the filtered object's
							// frame (the filter matrix, the identity outside a filter), then through
							// that target's view
							final fa = baseShader.filterMatrixA;
							final fb = baseShader.filterMatrixB;
							final rx1 = x * fa.x + y * fa.y + fa.z;
							final ry1 = x * fb.x + y * fb.y + fb.z;
							final rx2 = x2 * fa.x + y2 * fa.y + fa.z;
							final ry2 = x2 * fb.x + y2 * fb.y + fb.z;
							final halfW = curTarget.width / 2;
							final halfH = curTarget.height / 2;
							ax = (rx1 * viewA + viewX + 1) * halfW;
							ay = (ry1 * viewD + viewY + 1) * halfH;
							bx = (rx2 * viewA + viewX + 1) * halfW;
							by = (ry2 * viewD + viewY + 1) * halfH;
						} else if (inFilter == null) {
							// To the screen, or a texture pushed on the engine (Scene.captureBitmap):
							// through the scene's viewport into the pixels of that target
							final target = engine.getCurrentTarget();
							final halfW = (target != null ? target.width : engine.width) / 2;
							final halfH = (target != null ? target.height : engine.height) / 2;
							ax = (x * scene.viewportA + scene.viewportX + 1) * halfW;
							ay = (y * scene.viewportD + scene.viewportY + 1) * halfH;
							bx = (x2 * scene.viewportA + scene.viewportX + 1) * halfW;
							by = (y2 * scene.viewportD + scene.viewportY + 1) * halfH;
						} else {
							$heaps;
							return;
						}
						// a flipped object (a negative scale) puts the far corner first: a zone of
						// negative size, which the driver refuses, leaving the last one on. Each edge
						// on the first pixel whose centre is inside, as a drawn edge is
						final px1 = Math.ceil(Math.min(ax, bx) - 0.5);
						final py1 = Math.ceil(Math.min(ay, by) - 0.5);
						final px2 = Math.ceil(Math.max(ax, bx) - 0.5);
						final py2 = Math.ceil(Math.max(ay, by) - 0.5);
						engine.setRenderZone(px1, py1, px2 - px1, py2 - py1);
					};
					return fields;
				default:
			}
		}
		Context.warning("hx-multianim: h2d.RenderContext.setRZ is no longer as it was; a mask clips where Heaps puts it", Context.currentPos());
		return fields;
	}
}
#end
