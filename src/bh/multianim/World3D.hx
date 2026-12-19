package bh.multianim;

/** The ground of a world: given a place (`x`, `y`), the height of the ground there, with the way the
 *  ground faces put into `normal` (given as straight up: flat ground leaves it). */
typedef Ground3D = (x:Float, y:Float, normal:h3d.Vector) -> Float;

/**
	What 3D things are in, asked on their behalf for the ground they stand on and the camera they are
	heard from. A `Scene3D`'s root is one, and a `bh.ui.View3D`'s scene: each has a `ground` and a
	`listener` for its own things.

	A thing asks from itself outwards: its own `ground`, then the scene it was stood in by, then the
	view that shows it, then the game's (`Programmable3D.worldGround`, `Programmable3D.listener`). A
	view is a world apart: what is in it never asks the game's, so a portrait in a menu is not laid on
	the hills of the level behind it, nor heard from the level's camera.
**/
interface World3D {
	/** The ground for what is under this, or null when it has none of its own. */
	function groundOfWorld():Null<Ground3D>;

	/** The camera what is under this is heard from, or null when it has none of its own. */
	function listenerOfWorld():Null<h3d.Camera>;

	/** True for a world apart from the game's: nothing past it is asked. */
	function isWorldApart():Bool;

	/** False when what is under this is drawn no more (a view out of its screen). */
	function isWorldShown():Bool;
}

/** What a thing's world answers for it (`World3D`). */
class Worlds3D {
	/** The ground under a thing with none of its own: its scene's, its view's, else the game's
	 *  (`Programmable3D.worldGround`); null for none. */
	public static function groundOf(thing:h3d.scene.Object):Null<Ground3D> {
		var at = thing.parent;
		while (at != null) {
			if (Std.isOfType(at, World3D)) {
				final world:World3D = cast at;
				final own = world.groundOfWorld();
				if (own != null)
					return own;
				if (world.isWorldApart())
					return null;
			}
			at = at.parent;
		}
		return Programmable3D.worldGround;
	}

	/** The camera a thing is heard from: its scene's, its view's (a view with none said: the view's
	 *  own camera), else the game's (`Programmable3D.listener`), else the camera of the Heaps scene it
	 *  is in; null when it is in none. */
	public static function listenerOf(thing:h3d.scene.Object):Null<h3d.Camera> {
		var at = thing.parent;
		var top:h3d.scene.Object = thing;
		var apart = false;
		while (at != null) {
			if (!apart && Std.isOfType(at, World3D)) {
				final world:World3D = cast at;
				final own = world.listenerOfWorld();
				if (own != null)
					return own;
				if (world.isWorldApart())
					apart = true;
			}
			top = at;
			at = at.parent;
		}
		if (!apart) {
			final game = Programmable3D.listener;
			if (game != null)
				return game;
		}
		final scene = Std.downcast(top, h3d.scene.Scene);
		return scene != null ? scene.camera : null;
	}

	/** Whether a thing is in a scene that is shown: under a Heaps scene, and that scene not a view's
	 *  that is out of its screen. */
	public static function inScene(thing:h3d.scene.Object):Bool {
		var top = thing;
		var up = top.parent;
		while (up != null) {
			top = up;
			up = top.parent;
		}
		if (!Std.isOfType(top, h3d.scene.Scene))
			return false;
		if (Std.isOfType(top, World3D)) {
			final world:World3D = cast top;
			return world.isWorldShown();
		}
		return true;
	}
}
