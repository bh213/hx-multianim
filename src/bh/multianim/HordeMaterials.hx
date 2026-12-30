package bh.multianim;

import bh.multianim.HordeModels;
import bh.multianim.HordeShaders;
import h3d.mat.Material;
import h3d.scene.RenderContext;

/** One instance per horde. The factory runs when a batch is created, never per figure.
 *  Override the material methods to customize the passes. Each must return a fresh material.
 *  Horde attaches skinning, cutout and surface shaders to the main pass. */
class HordeMaterials {
	public static function forScene(scene:h3d.scene.Scene):HordeMaterials {
		return Std.isOfType(scene.renderer, h3d.scene.pbr.Renderer) ? new PbrHordeMaterials() : new HordeMaterials();
	}

	/** When true, figures with effects also submit a depth-tested overlay after lighting. */
	public var separateEffects(default, null) = false;
	/** Keep every shadow caster when multiple lights can reach the same figure. */
	public var allCasters(default, null) = false;

	public function new() {}

	public function createBody(model:HordeModel, level:Int):Material {
		final m = Material.create();
		m.castShadows = false;
		m.receiveShadows = true;
		m.color.load(model.baseColor);
		m.mainPass.addShader(new HordeGlow());
		return m;
	}

	public function createShadow(model:HordeModel, level:Int):Material {
		final m = Material.create();
		m.receiveShadows = false;
		// The shadow pass filters on castShadows. Submit just the coarser mesh.
		m.castShadows = true;
		m.removePass(m.getPass("shadow"));
		m.mainPass.setPassName("shadow");
		m.mainPass.enableLights = false;
		return m;
	}

	public function createOutline(model:HordeModel, level:Int):Material {
		final m = Material.create();
		m.shadows = false;
		m.mainPass.enableLights = false;
		m.mainPass.culling = Front;
		Look3D.FogMark3D.put(m.mainPass, true);
		return m;
	}

	public function createEffects(model:HordeModel, level:Int):Material {
		throw "Separate effects require an overlay material";
	}

	/** A forward renderer that sets no shadow globals on a frame without a shadow pass (Heaps' own; the
	 *  pinned fork's does) leaves the last ones, whose map is gone. Set neutral values before drawing.
	 *  A real shadow pass overwrites them. */
	final noProjection = h3d.Matrix.I();

	public function begin(ctx:RenderContext, models:HordeModels):Void {
		final pass = ctx.scene.renderer.getPass(h3d.pass.DefaultShadowMap);
		if (pass == null)
			return;
		final g = ctx.globals;
		final packed = @:privateAccess pass.format == h3d.mat.Texture.nativeFormat;
		g.set("shadow.map", {texture: models.white(), channel: packed ? hxsl.Channel.PackedFloat : hxsl.Channel.R});
		g.set("shadow.viewProj", noProjection);
		g.set("shadow.color", pass.color);
		g.set("shadow.power", 0.);
		g.set("shadow.bias", 0.);
	}
}

/** Heaps PBR. The default writes the G-buffer. Pass true for the PBR renderer's forward lighting pass. */
class PbrHordeMaterials extends HordeMaterials {
	public final forward:Bool;

	public function new(forward:Bool = false) {
		super();
		this.forward = forward;
		separateEffects = true;
		allCasters = true;
	}

	override public function begin(ctx:RenderContext, models:HordeModels):Void {}

	override public function createBody(model:HordeModel, level:Int):Material {
		final m = Material.create();
		if (!Std.isOfType(m, h3d.mat.PbrMaterial))
			throw "Horde: initialize PbrMaterialSetup before loading models and creating the PBR scene";
		m.castShadows = false;
		m.mainPass.setPassName(forward ? "forward" : "default");
		m.color.load(model.baseColor);
		if (model.properties != null) {
			m.mainPass.removeShaders(h3d.shader.pbr.PropsValues);
			m.mainPass.addShader(model.properties.clone());
		}
		return m;
	}

	override public function createOutline(model:HordeModel, level:Int):Material {
		final m = Material.create();
		m.shadows = false;
		final p = m.mainPass;
		p.setPassName("forward");
		p.enableLights = false;
		p.culling = Front;
		final gamma = new h3d.shader.pbr.GammaCorrect();
		gamma.setPriority(-2);
		p.addShader(gamma);
		return m;
	}

	override public function createEffects(model:HordeModel, level:Int):Material {
		final m = Material.create();
		m.shadows = false;
		final p = m.mainPass;
		// Premultiplied flash/burn plus additive rims. Only shade pixels of the visible pose.
		p.setPassName("forwardAlpha");
		p.enableLights = false;
		p.depth(false, Equal);
		p.setBlendMode(AlphaAdd);
		final glow = new HordeGlow();
		glow.overlay = true;
		if (model.emission != null) {
			p.addShader(model.emission.clone());
			glow.emission = true;
		}
		p.addShader(glow);
		return m;
	}
}
