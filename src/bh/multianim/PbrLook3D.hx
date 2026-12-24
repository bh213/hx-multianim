package bh.multianim;

import h3d.impl.RendererFX;
import h3d.mat.Texture;
import h3d.pass.ScreenFx;
import h3d.scene.pbr.Environment;
import h3d.scene.pbr.Renderer;
import h3d.shader.ScreenShader;

/** One binding per scene. Keep the renderer, original environment and loader-owned textures intact. */
class PbrLook3D implements RendererFX {
	public var sun(default, null):Null<h3d.scene.pbr.DirLight>;
	public var enabled:Bool = true;

	final renderer:Renderer;
	var oldExposure:Null<Float>;
	var oldSky:Null<SkyMode>;
	var oldEnv:Null<Environment>;
	var owned:Null<Environment>;
	var gradient:Null<Texture>;
	var pending:Null<Texture>;
	var power = 1.;
	var ambient:Null<Int>;
	var ground:Null<Int>;
	var fog:Null<ScreenFx<DistanceFog>>;
	var bloom:Null<ScreenFx<h3d.shader.Bloom>>;
	var blur:Null<h3d.pass.Blur>;

	public function new(renderer:Renderer) {
		this.renderer = renderer;
		renderer.effects.push(this);
	}

	public function apply(look:Look3D, scene:h3d.scene.Scene, loader:bh.base.ResourceLoader, lightOnly:Bool, background:Bool) {
		setEnvironment(look, loader);
		if (look.sunDirection == null) {
			if (sun != null) {
				sun.remove();
				sun = null;
			}
		} else {
			if (sun == null) {
				sun = new h3d.scene.pbr.DirLight(null, scene);
				sun.name = "sun";
			} else if (sun.parent != scene)
				scene.addChild(sun);
			sun.setDirection(look.sunDirection);
			sun.color.setColor(look.sunColor);
			sun.power = look.sunPower;
			final s = look.shadows, map = sun.shadows;
			if (s == null || s.off) {
				map.mode = None;
			} else {
				map.mode = Dynamic;
				map.size = s.size;
				map.bias = s.bias;
				map.power = s.power;
				map.blur.radius = s.soft ?? 5.;
				map.samplingKind = map.blur.radius > 0 ? ESM : None;
			}
		}

		if (!lightOnly && look.exposure != null) {
			if (oldExposure == null) oldExposure = renderer.exposure;
			renderer.exposure = look.exposure;
		} else if (oldExposure != null) {
			renderer.exposure = oldExposure;
			oldExposure = null;
		}
		if (!lightOnly && (look.sky != null || (background && look.background != null))) {
			if (oldSky == null) oldSky = renderer.skyMode;
			renderer.skyMode = look.sky != null ? Hide : Background;
		} else if (oldSky != null) {
			renderer.skyMode = oldSky;
			oldSky = null;
		}

		final mist = lightOnly ? null : look.fog;
		if (mist != null) {
			if (fog == null) {
				fog = new ScreenFx(new DistanceFog());
				fog.pass.setBlendMode(Alpha);
			}
			fog.shader.tint.setColor(mist.color);
			fog.shader.near = mist.from;
			fog.shader.invRange = 1. / (mist.to - mist.from);
		} else if (fog != null) {
			fog.dispose();
			fog = null;
		}

		final amount = lightOnly ? 0. : look.bloom ?? 0.;
		if (amount > 0) {
			if (bloom == null) {
				bloom = new ScreenFx(new h3d.shader.Bloom());
				bloom.shader.power = 2.;
				blur = new h3d.pass.Blur(3.);
			}
			bloom.shader.amount = amount;
		} else {
			removeBloom();
		}
	}

	function setEnvironment(look:Look3D, loader:bh.base.ResourceLoader) {
		final env = look.environment;
		if (env == null && look.ambient == null) {
			releaseEnvironment();
			return;
		}
		var source:Texture;
		if (env != null) {
			source = loader.loadTile(env.file).getTexture();
			if (source.width != source.height * 2 || source.flags.has(Cube))
				throw 'Look3D environment "' + env.file + '" needs a 2:1 panorama';
		} else {
			if (gradient != null && ambient == look.ambient && ground == look.ambientGround && !gradient.isDisposed()) {
				// A pending panorama can be switched off before the browser finishes decoding it.
				pending = null;
				return;
			}
			source = panorama(look.ambient, look.ambientGround ?? look.ambient);
		}
		power = env == null ? 1. : env.power;
		if (owned != null && owned.source == source) {
			owned.power = power;
			pending = null;
			return;
		}
		if (source.flags.has(Loading)) {
			// WebGL images can finish decoding after the look is applied.
			pending = source;
			return;
		}
		install(source, env == null);
		ambient = look.ambient;
		ground = look.ambientGround;
	}

	/** Equirectangular image, north pole at the top. Heaps filters it for diffuse and specular light. */
	static function panorama(top:Int, bottom:Int):Texture {
		final pixels = hxd.Pixels.alloc(32, 16, RGBA);
		for (y in 0...16) {
			final t = 0.5 - 0.5 * Math.cos((y + 0.5) * Math.PI / 16);
			final color = h3d.Vector.fromColor(top);
			color.lerp(color, h3d.Vector.fromColor(bottom), t);
			for (x in 0...32)
				pixels.setPixel(x, y, 0xFF000000 | color.toColor());
		}
		final tex = Texture.fromPixels(pixels);
		pixels.dispose();
		return tex;
	}

	function install(source:Texture, generated:Bool) {
		final next = generated ? new Environment(source, 8, 16, 5) : new Environment(source, 32, 128, 7);
		try {
			next.compute();
		} catch (e:Dynamic) {
			next.dispose();
			if (generated) source.dispose();
			throw e;
		}
		releaseEnvironment();
		oldEnv = renderer.env;
		owned = next;
		gradient = generated ? source : null;
		next.power = power;
		renderer.env = next;
	}

	function releaseEnvironment() {
		pending = null;
		if (owned != null) {
			if (renderer.env == owned) renderer.env = oldEnv;
			owned.dispose();
			owned = null;
			oldEnv = null;
		}
		if (gradient != null) {
			gradient.dispose();
			gradient = null;
		}
	}

	public function start(r:h3d.scene.Renderer) {
		if (pending != null && !pending.flags.has(Loading)) {
			final ready = pending;
			pending = null;
			install(ready, false);
		}
	}

	public function begin(r:h3d.scene.Renderer, step:Step) {}

	public function end(r:h3d.scene.Renderer, step:Step) {
		if (step != BeforeTonemapping || (fog == null && bloom == null))
			return;
		final ctx = @:privateAccess r.ctx;
		// HDR is bound here. Forward and deferred bodies have both written the depth map.
		if (fog != null) {
			fog.shader.depthTex = renderer.getPbrDepth();
			fog.shader.clearDepth = ctx.getDepthClearValue();
			fog.shader.inverse = ctx.camera.getInverseViewProj();
			fog.shader.eye.load(ctx.camera.pos);
			fog.render();
		}
		if (bloom != null) {
			final hdr:Texture = ctx.getGlobal("hdrMap");
			final small = ctx.textures.allocTarget("lookBloom", Std.int(Math.max(1, hdr.width >> 2)),
				Std.int(Math.max(1, hdr.height >> 2)), false, hdr.format);
			ctx.engine.pushTarget(small);
			bloom.shader.texture = hdr;
			bloom.render();
			ctx.engine.popTarget();
			blur.apply(ctx, small);
			h3d.pass.Copy.run(small, null, Add);
		}
	}

	function removeBloom() {
		if (bloom == null) return;
		bloom.dispose();
		blur.dispose();
		blur = null;
		bloom = null;
	}

	public function remove() {
		renderer.effects.remove(this);
		if (sun != null) sun.remove();
		sun = null;
		dispose();
	}

	public function dispose() {
		releaseEnvironment();
		if (oldExposure != null) renderer.exposure = oldExposure;
		if (oldSky != null) renderer.skyMode = oldSky;
		oldExposure = null;
		oldSky = null;
		if (fog != null) fog.dispose();
		fog = null;
		removeBloom();
	}

	public function modulate(t:Float):RendererFX return null;
	public function transition(r1:RendererFX, r2:RendererFX):RFXTransition return null;
}

private class DistanceFog extends ScreenShader {
	static var SRC = {
		@param var depthTex:Sampler2D;
		@param var clearDepth:Float;
		@param var inverse:Mat4;
		@param var eye:Vec3;
		@param var tint:Vec3;
		@param var near:Float;
		@param var invRange:Float;

		function fragment() {
			var depth = depthTex.get(calculatedUV).r;
			if (depth == clearDepth)
				discard;
			var p = vec4(uvToScreen(calculatedUV), depth, 1.) * inverse;
			var distance = (p.xyz / p.w - eye).length();
			pixelColor = vec4(tint * tint, clamp((distance - near) * invRange, 0., 1.));
		}
	};
}
