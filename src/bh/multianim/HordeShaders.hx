package bh.multianim;

/**
	Where a figure of a `Horde` stands and how it is posed: the joints' matrices are read from a picture
	(`HordeModels` makes it), a row a frame, so that every figure drawn in one call has a pose of its own.
	The card itself mixes a frame with the next one: the picture is smoothed down its columns, and a
	row between two frames is asked for. While a figure goes from one clip to another a second pose is
	read and the two are mixed.

	The skin's result is already in the world: the object's own matrix is not used. Everything that is a
	figure's own is a parameter here, also what only another of these shaders shows: Heaps' batch gives
	such parameters to the shaders that come before its own, and what comes after the lights does not.
**/
class HordeSkin extends hxsl.Shader {
	static var SRC = {
		@global var camera:{
			var viewProj:Mat4;
			var position:Vec3;
		};
		@input var input:{
			var position:Vec3;
			var normal:Vec3;
			var uv:Vec2;
			var weights:Vec3;
			var indexes:Bytes4;
			/** The normal of all the faces that meet here, however hard the edge: what a line is pushed out along. */
			var hull:Vec3;
		};
		/** The figure's line is drawn, not the figure. */
		@const var outer:Bool;
		/** Parts of a figure may be left out: it is dissolving, or half there. */
		@const var cut:Bool;
		@const var velocity:Bool;
		@param var poses:Sampler2D;
		/** One over the picture's width and height. */
		@param var texel:Vec2;
		/** The model's first column in the picture. */
		@param var firstColumn:Float;
		@perInstance @param var lastPlace:Vec4;
		@perInstance @param var lastPose:Vec4;
		@perInstance @param var lastState:Vec4;
		/** x, y, z, size */
		@perInstance @param var place:Vec4;
		/** the turn's cosine and sine, the row of the pose, the row of the pose it comes from */
		@perInstance @param var pose:Vec4;
		/** how much of the pose it comes from, how much of the figure is there, how far it is dissolved, greyed */
		@perInstance @param var state:Vec4;
		/** the owner's colour, and a number of the figure's own for how it dissolves */
		@perInstance @param var owner:Vec4;
		/** a colour it is painted over with, and how much */
		@perInstance @param var tint:Vec4;
		/** a colour round its edges, and how strong */
		@perInstance @param var rim:Vec4;
		/** a colour over all of it, and how much */
		@perInstance @param var flash:Vec4;
		/** the colour of its line, and how many pixels wide */
		@perInstance @param var line:Vec4;
		var previousTransformedPosition:Vec3;
		var calculatedUV:Vec2;
		var transformedPosition:Vec3;
		var transformedNormal:Vec3;
		/** How near the edge of what has dissolved: 1 at it. */
		var figureBurn:Float;
		var figureUV:Vec2;
		var figureState:Vec4;
		var figureOwner:Vec3;
		var figureTint:Vec4;
		var figurePoint:Vec3;
		var figureRim:Vec4;
		var figureFlash:Vec4;
		var figureLine:Vec4;
		var figureSize:Float;

		/** One of the three rows of a joint's matrix. */
		function read(column:Float, v:Float):Vec4 {
			return poses.getLod(vec2(column * texel.x, v), 0.);
		}

		function __init__() {
			figureBurn = 0.;
			calculatedUV = input.uv;
		}

		function deform(location:Vec4, rows:Vec4, blend:Float):Vec3 {
			var columns = vec4(float(int(input.indexes.x)), float(int(input.indexes.y)), float(int(input.indexes.z)), float(int(input.indexes.w))) * 3.
				+ vec4(firstColumn + 0.5, firstColumn + 0.5, firstColumn + 0.5, firstColumn + 0.5);
			var share = vec4(input.weights, 1. - input.weights.x - input.weights.y - input.weights.z);
			var v = (rows.z + 0.5) * texel.y;
			// the joints that count most come first: what follows one that counts for nothing does not either
			var x = read(columns.x, v) * share.x;
			var y = read(columns.x + 1., v) * share.x;
			var z = read(columns.x + 2., v) * share.x;
			if (share.y > 0.) {
				x += read(columns.y, v) * share.y;
				y += read(columns.y + 1., v) * share.y;
				z += read(columns.y + 2., v) * share.y;
				if (share.z > 0.) {
					x += read(columns.z, v) * share.z;
					y += read(columns.z + 1., v) * share.z;
					z += read(columns.z + 2., v) * share.z;
					if (share.w > 0.) {
						x += read(columns.w, v) * share.w;
						y += read(columns.w + 1., v) * share.w;
						z += read(columns.w + 2., v) * share.w;
					}
				}
			}
			if (blend > 0.) {
				var u = (rows.w + 0.5) * texel.y;
				var bx = read(columns.x, u) * share.x;
				var by = read(columns.x + 1., u) * share.x;
				var bz = read(columns.x + 2., u) * share.x;
				if (share.y > 0.) {
					bx += read(columns.y, u) * share.y;
					by += read(columns.y + 1., u) * share.y;
					bz += read(columns.y + 2., u) * share.y;
					if (share.z > 0.) {
						bx += read(columns.z, u) * share.z;
						by += read(columns.z + 1., u) * share.z;
						bz += read(columns.z + 2., u) * share.z;
						if (share.w > 0.) {
							bx += read(columns.w, u) * share.w;
							by += read(columns.w + 1., u) * share.w;
							bz += read(columns.w + 2., u) * share.w;
						}
					}
				}
				x = mix(x, bx, blend);
				y = mix(y, by, blend);
				z = mix(z, bz, blend);
			}
			var at = vec4(input.position, 1.);
			var p = vec3(x.dot(at), y.dot(at), z.dot(at)) * location.w;
			var world = vec3(p.x * rows.x - p.y * rows.y, p.x * rows.y + p.y * rows.x, p.z) + location.xyz;
			var way = outer ? input.hull : input.normal;
			var n = vec3(x.xyz.dot(way), y.xyz.dot(way), z.xyz.dot(way));
			transformedNormal = vec3(n.x * rows.x - n.y * rows.y, n.x * rows.y + n.y * rows.x, n.z).normalize();
			return world;
		}

		function vertex() {
			if (velocity)
				previousTransformedPosition = deform(lastPlace, lastPose, lastState.x);
			transformedPosition = deform(place, pose, state.x);
			if (!velocity)
				previousTransformedPosition = transformedPosition;
			figureUV = input.uv;
			figureState = state;
			figureOwner = owner.rgb;
			figureTint = tint;
			figureRim = rim;
			figureFlash = flash;
			figureLine = line;
			figureSize = place.w;
			if (cut)
				figurePoint = input.position + vec3(owner.w, owner.w * 1.7, 0.);
		}

	};

	public function new()
		super();
}

/** The same discard test in color, shadow, effect and outline passes. */
class HordeCut extends hxsl.Shader {
	static var SRC = {
		var figureState:Vec4;
		var figurePoint:Vec3;
		var figureBurn:Float;

		function hash(p:Vec3):Float {
			var q = fract(p * vec3(0.1031, 0.1030, 0.0973));
			q += q.dot(q.yzx + vec3(33.33, 33.33, 33.33));
			return fract((q.x + q.y) * q.z);
		}

		function noise(p:Vec3):Float {
			var i = floor(p);
			var f = fract(p);
			f = f * f * (vec3(3., 3., 3.) - f * 2.);
			var a = mix(mix(hash(i), hash(i + vec3(1., 0., 0.)), f.x), mix(hash(i + vec3(0., 1., 0.)), hash(i + vec3(1., 1., 0.)), f.x), f.y);
			var b = mix(mix(hash(i + vec3(0., 0., 1.)), hash(i + vec3(1., 0., 1.)), f.x), mix(hash(i + vec3(0., 1., 1.)), hash(i + vec3(1., 1., 1.)), f.x), f.y);
			return mix(a, b, f.z);
		}

		function fragment() {
			// `__init__` is left out where a shader writes the value itself, also when it does so only now and
			// then: Apple's cards then had anything at all in it, and a figure half there was drawn in it
			figureBurn = 0.;
			// a pattern of holes on the screen for what is half there
			var grain = fract(52.9829189 * fract(fragCoord.x * 0.06711056 + fragCoord.y * 0.00583715));
			if (grain >= figureState.y)
				discard;
			if (figureState.z > 0.) {
				var n = noise(figurePoint * 7.) * 0.7 + noise(figurePoint * 19.) * 0.3;
				// the noise is between about 0.1 and 0.9: at 0 nothing is gone, at 1 all of it
				var left = (n - 0.08) / 0.84 - figureState.z * 1.02;
				if (left < 0.)
					discard;
				figureBurn = 1. - smoothstep(0., 0.13, left);
			}
		}
	};
}

class HordeSurface extends hxsl.Shader {
	static var SRC = {
		@input var input:{var paintUV:Vec2;};
		@const var painted:Bool;
		@param var palette:Sampler2D;
		@param var picture:Sampler2D;
		var figurePaint:Vec4;
		var figureUV:Vec2;
		var figureState:Vec4;
		var figureOwner:Vec3;
		var figureTint:Vec4;
		var pixelColor:Vec4;

		// Interpolate the colours of the vertices, never the addresses of palette entries.
		function vertex() {
			if (painted)
				figurePaint = palette.getLod(input.paintUV, 0.);
		}

		function fragment() {
			var c = picture.get(figureUV);
			if (painted)
				c *= figurePaint;
			// where the picture is see-through the owner's colour goes over what is painted there
			var paint = c.rgb * mix(figureOwner, vec3(1., 1., 1.), c.a);
			var light = paint.dot(vec3(0.299, 0.587, 0.114));
			paint = mix(paint, vec3(light, light, light) * 0.8, figureState.w);
			paint = mix(paint, figureTint.rgb * (0.3 + light), figureTint.a);
			pixelColor.rgb *= paint;
			pixelColor.a = 1.;
		}
	};
}

class HordeNormals extends hxsl.Shader {
	static var SRC = {
		@global var camera:{var position:Vec3;};
		@param var bothSides:Float;
		@const var normalMap:Bool;
		@param var bumps:Sampler2D;
		var figureUV:Vec2;
		var transformedNormal:Vec3;
		var transformedPosition:Vec3;

		function fragment() {
			if (bothSides > 0. && transformedNormal.dot(camera.position - transformedPosition) < 0.)
				transformedNormal = transformedNormal * -1.;
			if (normalMap) {
				// the picture's own directions on the surface, from how it goes across the pixels: no tangents to pose
				var dp1 = dFdx(transformedPosition);
				var dp2 = dFdy(transformedPosition);
				var du1 = dFdx(figureUV);
				var du2 = dFdy(figureUV);
				var n = transformedNormal.normalize();
				var a = dp2.cross(n);
				var b = n.cross(dp1);
				var side = sign(dp1.dot(a));
				var t = (a * du1.x + b * du2.x) * side;
				var s = (a * du1.y + b * du2.y) * side;
				var big = max(max(t.dot(t), s.dot(s)), 1e-20);
				var m = bumps.get(figureUV).xyz * 2. - vec3(1., 1., 1.);
				transformedNormal = ((t * m.x - s * m.y) * inversesqrt(big) + n * m.z).normalize();
			}
		}
	};
}

/** What is put on a figure after the light: a rim round it, a flash, the glow where it burns away. */
class HordeGlow extends hxsl.Shader {
	static var SRC = {
		@global var camera:{
			var position:Vec3;
		};
		/** The colour of a figure's edge as it dissolves. */
		@param var burn:Vec3;
		@const var overlay:Bool;
		@const var emission:Bool;
		/** The light on the edges of every figure. */
		@param var edge:Vec3;
		var transformedPosition:Vec3;
		var transformedNormal:Vec3;
		var pixelColor:Vec4;
		var figureBurn:Float;
		var figureRim:Vec4;
		var figureFlash:Vec4;
		function fragment() {
			var away = 1. - abs(transformedNormal.normalize().dot((camera.position - transformedPosition).normalize()));
			if (overlay) {
				// AlphaAdd combines additive light and a partial replacement color in one pass.
				pixelColor = emission ? vec4(pixelColor.rgb, 0.) : vec4(0., 0., 0., 0.);
				pixelColor.a = mix(figureFlash.a, 1., figureBurn);
			}
			pixelColor.rgb += edge * smoothstep(0.55, 1., away);
			pixelColor.rgb += figureRim.rgb * (figureRim.a * smoothstep(0.4, 1., away));
			pixelColor.rgb = mix(pixelColor.rgb, figureFlash.rgb, figureFlash.a);
			pixelColor.rgb = mix(pixelColor.rgb, burn, figureBurn);
		}
	};

	public function new() {
		super();
		burn.set(1.0, 0.62, 0.2);
		// after the lights and the shadow, before a look's fog
		setPriority(-50);
	}
}

/** The line round a figure: its back faces pushed out as many pixels as asked, in one colour, and drawn as
 *  if they stood a little behind it, so that only its outer edge has a line. */
class HordeLine extends hxsl.Shader {
	static var SRC = {
		@global var camera:{
			var viewProj:Mat4;
			var position:Vec3;
		};
		/** How large a pixel is, at a distance of 1. */
		@param var pixel:Float;
		/** How far behind the figure the line is, for a figure of size 1. */
		@param var behind:Float;
		var transformedPosition:Vec3;
		var transformedNormal:Vec3;
		var projectedPosition:Vec4;
		var pixelColor:Vec4;
		var figureLine:Vec4;
		var figureSize:Float;
		function vertex() {
			var far = (vec4(transformedPosition, 1.) * camera.viewProj).w;
			transformedPosition += transformedNormal * (figureLine.w * pixel * far);
			projectedPosition = vec4(transformedPosition, 1.) * camera.viewProj;
			var back = vec4(transformedPosition + (transformedPosition - camera.position).normalize() * (behind * figureSize), 1.) * camera.viewProj;
			projectedPosition.z = back.z / back.w * projectedPosition.w;
		}
		function fragment() {
			pixelColor.rgb = figureLine.rgb;
			pixelColor.a = 1.;
		}
	};
}
