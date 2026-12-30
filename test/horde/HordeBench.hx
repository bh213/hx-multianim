import bh.multianim.Horde;
import bh.multianim.HordeModels;
import bh.base.Model3D;
#if !horde_baseline
import bh.multianim.HordeMaterials;
#end

/** Fixed workload for comparisons. See docs/horde.md. No sound or user input. */
class HordeBench extends hxd.App {
	static inline final MODELS = 8;
	static var ids:Array<String>;
	static var pipeline:String;
	static var count:Int;
	static var directory:String;
	static var output:String;

	static function main() {
		final args = Sys.args();
		pipeline = args[0];
		count = Std.parseInt(args[1]);
		directory = args[2];
		output = args[3];
		if (directory != null && directory != "-") {
			// each model's finest level is name.glb
			ids = [for (f in sys.FileSystem.readDirectory(directory)) if (StringTools.endsWith(f, ".glb")) f.substr(0, f.length - 4)];
			ids = ids.filter(n -> n.indexOf(".") < 0);
			ids.sort(Reflect.compare);
			ids.resize(Std.int(Math.min(ids.length, MODELS)));
			if (ids.length == 0) throw "No name.glb in " + directory;
		} else
			ids = [for (i in 0...MODELS) "peg" + i];
		switch pipeline {
			case "forward":
			case "deferred", "pbr-forward": h3d.mat.PbrMaterialSetup.set();
			default: throw "Use forward, deferred or pbr-forward";
		}
		new HordeBench();
	}

	var crowd:TimedHorde;
	var target:h3d.mat.Texture;
	final cpu:Array<Float> = [];
	final elapsed:Array<Float> = [];
	final one = h2d.col.IBounds.fromValues(0, 0, 1, 1);
	var frame = 0;
	static inline final WARMUP = 48;
	static inline final GROUP = 8;
	static inline final SAMPLES = 40;

	override function init() {
		hxd.Res.initLocal();
		hxd.Window.getInstance().vsync = false;
		final set = new HordeModels();
		for (id in ids) {
			#if heaps_gltf
			if (directory != null && directory != "-") {
				set.addGlb(id, [for (l in ["", ".mid", ".far"]) sys.io.File.getBytes(directory + "/" + id + l + ".glb")]);
				continue;
			}
			#end
			set.add(id, [for (l in ["", ".mid", ".far"]) Model3D.ofHmd(id, hxd.Res.load("horde/peg" + l + ".hmd").toModel().toHmd())]);
		}
		final dir = new h3d.Vector(-0.5, 0.55, -0.75);
		if (pipeline == "forward") {
			final sun = new h3d.scene.fwd.DirLight(dir, s3d);
			s3d.lightSystem.shadowLight = sun;
			s3d.renderer.getPass(h3d.pass.DefaultShadowMap).size = 2048;
		} else {
			final sun = new h3d.scene.pbr.DirLight(dir, s3d);
			sun.power = 2;
			sun.shadows.mode = Dynamic;
			sun.shadows.size = 2048;
		}
		final g = new h3d.prim.Cube(60, 60, 1);
		g.unindex();
		g.addNormals();
		g.addUVs();
		final ground = new h3d.scene.Mesh(g, s3d);
		ground.setPosition(-30, -30, -1);
		ground.material.color.setColor(0xFF6E8A4A);
		ground.material.castShadows = false;
		ground.material.receiveShadows = true;
		s3d.camera.zNear = 1;
		s3d.camera.zFar = 200;
		s3d.camera.fovY = 30;
		final a = 52 * Math.PI / 180;
		s3d.camera.target.set(0, 0.5, 0);
		s3d.camera.pos.set(0, 0.5 + Math.cos(a) * 26, Math.sin(a) * 26);
		#if horde_baseline
		crowd = new TimedHorde(s3d, set);
		#else
		crowd = new TimedHorde(s3d, set, pipeline == "pbr-forward" ? new PbrHordeMaterials(true) : null);
		#end
		crowd.auto = false;
		final rnd = new hxd.Rand(7);
		for (i in 0...count) {
			final u = Std.int(i / 6), k = i % 6, row = Std.int(u / 15);
			final f = crowd.add(ids[u % ids.length]);
			f.size = 0.42;
			f.setPosition((u % 15 - 7) * 2 + (k % 3 - 1) * 0.55, (row - 1.5 * Math.ceil(count / 6) / 45) * 2.7 + (Std.int(k / 3) - 0.5) * 0.7);
			f.turn = row % 2 == 0 ? Math.PI / 2 : -Math.PI / 2;
			f.owner = row % 2 == 0 ? 0x2870FF : 0xD83030;
			f.play(i % 3 == 0 ? "idle" : "walk", {again: true, fade: 0, from: rnd.rand()});
			if (i % 6 == 0) f.outline = 0xFFD23A;
			if (i % 19 == 0) f.rim(0x44CCFF);
			if (i % 29 == 0) f.flash(0xFF8030, 0.65, 0);
			if (i % 31 == 0) f.opacity = 0.65;
		}
		target = new h3d.mat.Texture(engine.width, engine.height, [Target]);
		target.depthBuffer = new h3d.mat.Texture(engine.width, engine.height, [Target], Depth24Stencil8);
	}

	static function percentile(values:Array<Float>, p:Float) {
		final a = values.copy();
		a.sort((x, y) -> x < y ? -1 : x > y ? 1 : 0);
		return Math.round(a[Std.int(a.length * p)] * 1000) / 1000;
	}

	override function render(e:h3d.Engine) {
		if (target == null || !crowd.models.ready) return;
		hxd.System.timeoutTick();
		final start = haxe.Timer.stamp();
		var calls = 0;
		for (i in 0...GROUP) {
			final at = haxe.Timer.stamp();
			crowd.update(1 / 60);
			final updateTime = haxe.Timer.stamp() - at;
			s3d.setElapsedTime(1 / 60);
			e.pushTarget(target);
			e.clear(0xFF222222, 1);
			final first = e.drawCalls;
			s3d.render(e);
			calls = e.drawCalls - first;
			e.popTarget();
			if (frame >= WARMUP) cpu.push((crowd.took + updateTime) * 1000);
			frame++;
		}
		// Synchronize once per group. This measures throughput including CPU submission and the readback.
		target.capturePixels(0, 0, one).dispose();
		final end = haxe.Timer.stamp();
		if (frame > WARMUP) elapsed.push((end - start) * 1000 / GROUP);
		if (frame == WARMUP && output != null) {
			final pixels = target.capturePixels();
			sys.io.File.saveBytes(output, pixels.toPNG());
			pixels.dispose();
			Sys.exit(0);
		}
		if (elapsed.length == SAMPLES) {
			Sys.println(haxe.Json.stringify({pipeline: pipeline, count: count, shown: crowd.shown, calls: crowd.calls, totalCalls: calls,
				triangles: crowd.triangles, width: target.width, height: target.height,
				cpu: percentile(cpu, .5), cpu95: percentile(cpu, .95), ms: percentile(elapsed, .5), ms95: percentile(elapsed, .95),
				frameSamples: cpu, groupSamples: elapsed}));
			Sys.exit(0);
		}
	}
}

private class TimedHorde extends Horde {
	public var took = 0.;
	override function gather(ctx:h3d.scene.RenderContext) {
		final t = haxe.Timer.stamp();
		super.gather(ctx);
		took = haxe.Timer.stamp() - t;
	}
}
