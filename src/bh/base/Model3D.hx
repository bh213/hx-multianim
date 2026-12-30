package bh.base;

/**
	A 3D model as a `programmable3d` uses one: something that makes its object as often as asked and
	gives its animations by name. hx-multianim reads no model format itself; a loader's
	`loadModelImpl` makes one of these from whatever reads the game's models (Heaps' own HMD by
	default, `Model3D.ofHmd`; a glTF reader such as heaps-gltf in a game that uses one).

	```haxe
	loader.loadModelImpl = file -> {
		final m = hxd.fmt.gltf.GltfModel.fromBytes(file, hxd.Res.load(file).entry.getBytes());
		return new bh.base.Model3D(file, () -> m.makeObject(false), name -> m.loadAnimation(name), () -> m.animationNames());
	};
	```
**/
class Model3D {
	/** The file it was read from, for messages. */
	public final name:String;

	final make:Void -> h3d.scene.Object;
	final animation:String -> Null<h3d.anim.Animation>;
	final names:Void -> Array<String>;

	/**
		`make`: a new object each call, with materials of its own (a `programmable3d` puts its shaders
		on them). `animation`: the animation of that name, not yet an instance; the same one may be
		given every call. `names`: every animation's name.
	**/
	public function new(name:String, make:Void -> h3d.scene.Object, animation:String -> Null<h3d.anim.Animation>, names:Void -> Array<String>) {
		this.name = name;
		this.make = make;
		this.animation = animation;
		this.names = names;
	}

	public function makeObject():h3d.scene.Object {
		return make();
	}

	public function animationNames():Array<String> {
		return names();
	}

	/** The animation of that name, or null when the model has none of it. */
	public function loadAnimation(name:String):Null<h3d.anim.Animation> {
		if (names().indexOf(name) < 0)
			return null;
		return animation(name);
	}

	/** A model of Heaps' own format. `loadTexture` gives a texture by the path the model names it
	 *  with; without it every texture is Heaps' magenta. */
	public static function ofHmd(name:String, lib:hxd.fmt.hmd.Library, ?loadTexture:String -> h3d.mat.Texture):Model3D {
		return new Model3D(name, () -> lib.makeObject(loadTexture), n -> lib.loadAnimation(n), () -> [for (a in lib.header.animations) a.name]);
	}
}
