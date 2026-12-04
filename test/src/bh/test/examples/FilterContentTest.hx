package bh.test.examples;

import utest.Assert;
import bh.test.BuilderTestBase;
import bh.test.BuilderTestBase.buildFromSource;

/**
 * What a filter does with what it is put on, drawn into a picture: a glow round filled shapes, a
 * mask inside a filtered layer.
 */
class FilterContentTest extends BuilderTestBase {
	/** An object drawn alone into a `w` by `h` picture cleared to transparent (filters too), as 0xAARRGGBB. **/
	static function drawn(o:h2d.Object, w:Int, h:Int):hxd.Pixels {
		final scene = new h2d.Scene();
		scene.addChild(o);
		scene.syncOnly(0);
		final texture = new h3d.mat.Texture(w, h, [Target]);
		texture.clear(0, 0);
		o.drawTo(texture);
		final pixels = texture.capturePixels();
		texture.dispose();
		o.remove();
		scene.dispose();
		pixels.convert(BGRA);
		return pixels;
	}

	static inline function alphaOf(c:Int):Int
		return (c >>> 24) & 0xFF;

	// glow() on filled vector shapes lights round their outline: far from the shape, still inside
	// the filter's bounds, nothing is drawn
	@Test
	public function testGlowOnFilledShapesFollowsTheirOutline():Void {
		final built = buildFromSource('
			#g programmable() {
				layers() {
					filter: glow(#FFF4D6, 0.6, 4, 1, 1)
					graphics(ellipse(#D9579B, filled, 6, 5)): 0, 0
					graphics(polygon(#6B1E3A, filled, 4, 0, 0, -3, -4, 0, 0, 3)): 0, 0
				}
			}
		', "g");
		built.object.setPosition(20, 20);
		final pixels = drawn(built.object, 40, 40);
		Assert.equals(0xFFD9579B, pixels.getPixel(17, 23), "the body as drawn");
		Assert.isTrue(alphaOf(pixels.getPixel(27, 20)) > 0, "the glow just past the rim");
		// the corners of the filter's bounds: the ellipse is 6 by 5, the glow 4 out, the bounds 8 out
		for (p in [[7, 8], [32, 8], [7, 31], [32, 31]])
			Assert.equals(0, alphaOf(pixels.getPixel(p[0], p[1])), "no glow at " + p[0] + ", " + p[1] + " (" + StringTools.hex(pixels.getPixel(p[0], p[1]), 8) + ")");
	}

	// The same glow inside a layer with shader filters round it (a creature's flash and shimmer), at
	// scale 5, and in a group with a pulse
	@Test
	public function testGlowOnFilledShapesFollowsTheirOutlineNestedAndGrouped():Void {
		for (filter in ["glow(#FFF4D6, 0.6, 4, 1, 1)", "group(glow(#FFF4D6, 0.6, 4, 1, 1), pulse(color: #FFF4D6, amount: 0.35, speed: 0.5))"]) {
			final built = buildFromSource('
				#g programmable() {
					point {
						scale: 5
						layers() {
							filter: group(flash(color: #FFF4D6, amount: 0), shimmer(color: #FFF4D6, strength: 0, width: 0.3, every: 1.2))
							layers() {
								filter: $filter
								graphics(ellipse(#D9579B, filled, 6, 5)): 0, 0
							}
						}
					}
				}
			', "g");
			built.object.setPosition(100, 100);
			final pixels = drawn(built.object, 200, 200);
			Assert.equals(0xFFD9579B, pixels.getPixel(100, 100), filter + ": the body as drawn");
			for (p in [[45, 50], [155, 50], [45, 150], [155, 150]])
				Assert.isTrue(alphaOf(pixels.getPixel(p[0], p[1])) < 0x40, filter + ": no box at " + p[0] + ", " + p[1] + " (" + StringTools.hex(pixels.getPixel(p[0], p[1]), 8) + ")");
		}
	}

	// A mask inside a filtered layer clips where it is drawn, the layer's content reaching left of it
	@Test
	public function testAMaskInsideAFilterClipsWhereItIsDrawn():Void {
		final built = buildFromSource('
			#m programmable() {
				layers() {
					filter: brightness(1)
					bitmap(generated(color(4, 4, #0000FF))): -30, 0
					mask(20, 10) {
						pos: 10, 0
						bitmap(generated(color(40, 40, #FF0000))): 0, 0
					}
				}
			}
		', "m");
		built.object.setPosition(40, 10);
		final pixels = drawn(built.object, 100, 40);
		Assert.equals(0xFF0000FF, pixels.getPixel(11, 11), "the blue square left of the mask");
		Assert.equals(0xFFFF0000, pixels.getPixel(55, 15), "inside the mask: red");
		Assert.equals(0, alphaOf(pixels.getPixel(75, 15)), "right of the mask: clipped");
		Assert.equals(0, alphaOf(pixels.getPixel(55, 25)), "below the mask: clipped");
	}

	// The same with the filtered layer flipped (scaleX -1): the mask clips where it is drawn, mirrored
	@Test
	public function testAMaskInsideAFlippedFilterClipsWhereItIsDrawn():Void {
		final built = buildFromSource('
			#m programmable() {
				layers() {
					filter: brightness(1)
					mask(20, 10) {
						pos: 10, 0
						bitmap(generated(color(40, 40, #FF0000))): 0, 0
					}
				}
			}
		', "m");
		// control: the same flipped filtered layer with no mask draws its red from 50 down to 10
		final plain = buildFromSource('
			#p programmable() {
				layers() {
					filter: brightness(1)
					bitmap(generated(color(40, 40, #FF0000))): 10, 0
				}
			}
		', "p");
		plain.object.scaleX = -1;
		plain.object.setPosition(60, 10);
		final plainPixels = drawn(plain.object, 100, 40);
		Assert.equals(0xFFFF0000, plainPixels.getPixel(40, 15), "precondition: a flipped filtered layer draws (alpha along y 15: "
			+ [for (x in 0...12) StringTools.hex(alphaOf(plainPixels.getPixel(x * 5, 15)), 2)].join(" ") + ")");

		built.object.scaleX = -1;
		built.object.setPosition(60, 10);
		final pixels = drawn(built.object, 100, 40);
		// the mask from 10 to 30 is 50 down to 30 flipped about 60; the red runs on to 10
		final row = [for (x in 0...12) StringTools.hex(alphaOf(pixels.getPixel(x * 5, 15)), 2)].join(" ");
		Assert.equals(0xFFFF0000, pixels.getPixel(40, 15), "inside the mask: red (alpha every 5 px along y 15: " + row + ")");
		Assert.equals(0, alphaOf(pixels.getPixel(20, 15)), "past the mask's far side: clipped");
		Assert.equals(0, alphaOf(pixels.getPixel(40, 25)), "below the mask: clipped");
	}

	// A mask drawn into a texture (drawTo) from a zoomed scene, with no filter: it clips where it is
	// drawn in the texture, not where the zoomed screen would have it
	@Test
	public function testAMaskDrawnIntoATextureFromAZoomedSceneClipsWhereItIsDrawn():Void {
		final built = buildFromSource('
			#m programmable() {
				mask(20, 10) {
					pos: 10, 0
					bitmap(generated(color(40, 40, #FF0000))): 0, 0
				}
			}
		', "m");
		final scene = new h2d.Scene();
		scene.scaleMode = Zoom(2);
		built.object.setPosition(20, 10);
		scene.addChild(built.object);
		scene.syncOnly(0);
		final texture = new h3d.mat.Texture(100, 40, [Target]);
		texture.clear(0, 0);
		built.object.drawTo(texture);
		final pixels = texture.capturePixels();
		texture.dispose();
		scene.dispose();
		pixels.convert(BGRA);
		// the mask from 30 to 50 by 10 to 20 in the texture
		Assert.equals(0xFFFF0000, pixels.getPixel(35, 15), "inside the mask: red");
		Assert.equals(0, alphaOf(pixels.getPixel(55, 15)), "right of the mask: clipped");
		Assert.equals(0, alphaOf(pixels.getPixel(35, 25)), "below the mask: clipped");
	}

	// The same through a scene zoomed by 1.5 (a page zoom that is not whole), drawn as the screen is
	@Test
	public function testAMaskInsideAFilterClipsWhereItIsDrawnInAZoomedScene():Void {
		final built = buildFromSource('
			#m programmable() {
				layers() {
					filter: brightness(1)
					mask(20, 10) {
						pos: 10, 0
						bitmap(generated(color(40, 40, #FF0000))): 0, 0
					}
				}
			}
		', "m");
		final engine = h3d.Engine.getCurrent();
		final scene = new h2d.Scene();
		scene.scaleMode = Zoom(1.5);
		built.object.setPosition(20, 20);
		scene.addChild(built.object);
		scene.syncOnly(0);
		final texture = new h3d.mat.Texture(engine.width, engine.height, [Target]);
		engine.pushTarget(texture);
		engine.clear(0, 1);
		scene.render(engine);
		engine.popTarget();
		final pixels = texture.capturePixels();
		texture.dispose();
		scene.dispose();
		pixels.convert(BGRA);
		// at 1.5: the mask from 30 to 50 by 20 to 30 is 45 to 75 by 30 to 45 on screen
		Assert.equals(0xFFFF0000, pixels.getPixel(48, 33), "inside the mask, near its left");
		Assert.equals(0xFFFF0000, pixels.getPixel(72, 42), "inside the mask, near its bottom right");
		Assert.equals(0, alphaOf(pixels.getPixel(80, 33)), "right of the mask: clipped");
		Assert.equals(0, alphaOf(pixels.getPixel(48, 50)), "below the mask: clipped");
	}

	static function isRed(c:Int):Bool
		return alphaOf(c) >= 0x80 && ((c >> 16) & 0xFF) >= 0x80;

	/** The box round every red pixel, as "x first..last, y first..last". **/
	static function redBox(p:hxd.Pixels):String {
		var x0 = p.width, y0 = p.height, x1 = -1, y1 = -1;
		for (y in 0...p.height)
			for (x in 0...p.width)
				if (isRed(p.getPixel(x, y))) {
					if (x < x0) x0 = x;
					if (x > x1) x1 = x;
					if (y < y0) y0 = y;
					if (y > y1) y1 = y;
				}
		return "x " + x0 + ".." + x1 + ", y " + y0 + ".." + y1;
	}

	/** A scene drawn as the screen is, zoomed, into a picture the window's size; `stageFilter` puts a filter on the whole scene drawn at a whole resolution and scaled smoothly, as a page zoom does. **/
	static function drawnOnScreen(o:h2d.Object, zoom:Float, stageFilter = false):hxd.Pixels {
		final engine = h3d.Engine.getCurrent();
		final scene = new h2d.Scene();
		scene.scaleMode = Zoom(zoom);
		if (stageFilter) {
			final f = new StageTexture();
			f.resolutionScale = Math.ceil(zoom);
			f.smooth = true;
			scene.filter = f;
		}
		scene.addChild(o);
		scene.syncOnly(0);
		final texture = new h3d.mat.Texture(engine.width, engine.height, [Target]);
		engine.pushTarget(texture);
		engine.clear(0, 1);
		scene.render(engine);
		engine.popTarget();
		final pixels = texture.capturePixels();
		texture.dispose();
		o.remove();
		scene.dispose();
		pixels.convert(BGRA);
		return pixels;
	}

	// A mask's edges at a scale that is not whole (a zoomed scene, a scaled object) fall where the
	// same area drawn unmasked has its edges, on the screen and into a texture, in a filter or not:
	// none of its last row or column of pixels is cut off
	@Test
	public function testAMaskAtAFractionalScaleClipsWhereTheAreaIsDrawn():Void {
		final masked = "mask(40, 20) { bitmap(generated(color(80, 80, #FF0000))): 0, 0 }";
		final plain = "bitmap(generated(color(40, 20, #FF0000))): 0, 0";
		final ways:Array<{name:String, filtered:Bool, draw:h2d.Object->hxd.Pixels}> = [
			{name: "on a screen zoomed 1.5", filtered: false, draw: o -> drawnOnScreen(o, 1.5)},
			{name: "on a screen zoomed 1.5, in a filtered layer", filtered: true, draw: o -> drawnOnScreen(o, 1.5)},
			{name: "on a screen zoomed 1.5, the stage drawn through a filter", filtered: false, draw: o -> drawnOnScreen(o, 1.5, true)},
			{name: "on the screen, scaled 1.37", filtered: false, draw: o -> {
				o.setScale(1.37);
				drawnOnScreen(o, 1);
			}},
			{name: "into a texture, scaled 1.37", filtered: false, draw: o -> {
				o.setScale(1.37);
				drawn(o, 100, 60);
			}},
		];
		for (way in ways) {
			final boxes = [for (body in [plain, masked]) {
				final built = buildFromSource("#m programmable() { " + (way.filtered ? "layers() { filter: brightness(1) " + body + " }" : body) + " }", "m");
				built.object.setPosition(11.3, 10.6);
				redBox(way.draw(built.object));
			}];
			Assert.equals(boxes[0], boxes[1], way.name + ": the masked area ends where the area drawn unmasked does (unmasked " + boxes[0] + ", masked " + boxes[1] + ")");
		}
	}

	// A scene captured into a picture of its own size (captureBitmap) with a window of another size:
	// a mask clips at its size in the picture, not scaled by the window's size over the scene's
	@Test
	public function testAMaskInACapturedSceneClipsAtItsSizeWhateverTheWindowSize():Void {
		final engine = h3d.Engine.getCurrent();
		final boxes = [for (body in [
			"bitmap(generated(color(40, 20, #FF0000))): 0, 0",
			"mask(40, 20) { bitmap(generated(color(80, 80, #FF0000))): 0, 0 }"
		]) {
			final built = buildFromSource("#m programmable() { " + body + " }", "m");
			built.object.setPosition(10, 10);
			final scene = new h2d.Scene();
			// a quarter of the window across and down, as a stage drawn in a page smaller or larger than it
			scene.scaleMode = Stretch(Std.int(engine.width / 4), Std.int(engine.height / 4));
			scene.addChild(built.object);
			scene.syncOnly(0);
			final captured = scene.captureBitmap();
			final texture = captured.tile.getTexture();
			final pixels = texture.capturePixels();
			texture.dispose();
			scene.dispose();
			pixels.convert(BGRA);
			redBox(pixels);
		}];
		Assert.equals("x 10..49, y 10..29", boxes[0], "precondition: the unmasked area as drawn");
		Assert.equals(boxes[0], boxes[1], "the masked area as the unmasked one (unmasked " + boxes[0] + ", masked " + boxes[1] + ")");
	}
}

/** Draws the stage into its own texture at a whole resolution, scaled smoothly: a stage filter as a page zoom uses. **/
private class StageTexture extends h2d.filter.Filter {
	public function new() {
		super();
	}
}
