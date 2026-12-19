package bh.base;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;

/**
	A drawable that says nothing of its own (`smooth` null) draws an atlas page's pictures as the
	page asks (`smooth: yes` in its `.atlas2` header, `SmoothTextures`), else as the scene's
	`defaultSmooth` says. Heaps' `h2d.RenderContext.beforeDraw` sets the texture's filter on every
	draw from the drawable's `smooth` or the scene's default alone; this build macro, put on
	`RenderContext` by `AtlasMacroInit.init()`, lets the page's choice stand between the two. Compile
	with `-D multianim_heaps_smooth` to keep Heaps' `beforeDraw` whole.
**/
class SmoothTextureFilter {
	public static function init():Void {
		if (Context.defined("multianim_heaps_smooth")) return;
		haxe.macro.Compiler.addMetadata("@:build(bh.base.SmoothTextureFilter.build())", "h2d.RenderContext");
	}

	public static function build():Array<Field> {
		final fields = Context.getBuildFields();
		var done = false;
		function rewrite(e:Expr):Expr {
			return switch e.expr {
				case EBinop(OpAssign, {expr: EField({expr: EConst(CIdent("texture"))}, "filter", _)}, _):
					done = true;
					macro texture.filter = (currentObj.smooth == null ? bh.base.Smooth.SmoothTextures.smoothFor(texture, defaultSmooth) : (currentObj.smooth : Bool)) ? Linear : Nearest;
				default:
					ExprTools.map(e, rewrite);
			}
		}
		for (field in fields) {
			if (field.name != "beforeDraw")
				continue;
			switch field.kind {
				case FFun(fn) if (fn.expr != null):
					fn.expr = rewrite(fn.expr);
				default:
			}
		}
		if (!done)
			Context.warning("hx-multianim: h2d.RenderContext.beforeDraw is no longer as it was; an atlas page's smooth: is not read", Context.currentPos());
		return fields;
	}
}
#end
