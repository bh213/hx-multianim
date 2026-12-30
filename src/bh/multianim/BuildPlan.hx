package bh.multianim;

import bh.multianim.MultiAnimParser;

/** Where a nine-patch is placed determines its fallback when both modes are absent. */
enum NinePatchUse {
	Image;
	Background;
	TileGroup;
}

/**
 * The checked inputs to a programmable. Preserve declaration order within each
 * group. The factory needs required arguments first, the builder only needs
 * the defaults. Neither backend should have to reinterpret a parsed default.
 * Child operations are lowered in their own scope by ConditionChain and RepeatPlan.
 */
@:nullSafety
class BuildPlan {
	public final parameters:ParametersDefinitions;
	public final arguments:Array<String>;
	final defaults:Array<Definition> = [];

	/** Parsed definitions are immutable. Recompiling a file replaces its nodes
	 *  and their plans together. No supplied values or loop bindings are cached. */
	public static function of(node:Node, definitions:ParametersDefinitions):BuildPlan {
		final cached = node.cachedBuildPlan;
		if (cached != null && cached.parameters == definitions) return cached;
		final order = switch node.type {
			case PROGRAMMABLE(_, _, names): names;
			case PROGRAMMABLE3D(def): def.paramOrder;
			case BLOCK3D(_, def): def.paramOrder;
			case SLOT(_, names): names;
			default: null;
		}
		final plan = new BuildPlan(definitions, order ?? [for (name in definitions.keys()) name], node);
		node.cachedBuildPlan = plan;
		return plan;
	}

	public function new(definitions:ParametersDefinitions, order:Array<String>, ?node:Node) {
		parameters = definitions;
		arguments = [];
		final seen = new Map<String, Bool>();
		for (name in order) {
			if (seen.exists(name))
				throw new BuilderError('duplicate parameter "$name"', node, "invalid_param");
			seen.set(name, true);
			final def = definitions.get(name);
			if (def == null || def.name != name)
				throw new BuilderError('missing definition for parameter "$name"', node, "invalid_param");
			final value = def.defaultValue;
			if (value == null)
				arguments.push(name);
			else {
				if (!validDefault(def.type, value))
					throw new BuilderError('invalid default for parameter "$name"', node, "invalid_param_value");
				defaults.push(def);
			}
		}
		for (name in definitions.keys())
			if (!seen.exists(name))
				throw new BuilderError('missing declaration order for "$name"', node, "invalid_param");
		for (def in defaults) arguments.push(def.name);
	}

	static function validDefault(type:DefinitionType, value:ResolvedIndexParameters):Bool {
		return switch type {
			case PPTEnum(names): switch value {
				case Index(i, word): i >= 0 && i < names.length && names[i] == word;
				default: false;
			}
			case PPTRange(_, _) | PPTUnsignedInt | PPTInt | PPTColor | PPTHexDirection | PPTGridDirection:
				switch value {
					case Value(n): ParamValues.wholeNumberFits(type, n);
					default: false;
				}
			case PPTFloat: switch value {
				case ValueF(n): Math.isFinite(n);
				default: false;
			}
			case PPTBool: value.match(Value(0 | 1));
			case PPTFlags(_): value.match(Flag(_));
			case PPTString: value.match(StringValue(_));
			case PPTArray: value.match(ArrayString(_));
			case PPTTile: false; // Tile parameters cannot declare a default.
		}
	}

	public function fillDefaults(target:Map<String, ResolvedIndexParameters>, shadow:Bool = false):Void {
		for (def in defaults) {
			final value = def.defaultValue;
			if (value != null && (shadow || !target.exists(def.name)))
				target.set(def.name, switch value {
					case ArrayString(items): ArrayString(items.copy());
					default: value;
				});
		}
	}

	/** Explicit mode wins even when an unused setting would be invalid. */
	public static function ninePatchTiled(root:Null<Node>, mode:Null<NinePatchMode>, use:NinePatchUse):Bool {
		if (mode == null && root != null && root.settings != null) {
			final setting = root.settings.get("ninepatch");
			if (setting != null)
				mode = switch setting.value {
					case RVString(word): switch word.toLowerCase() {
						case "tile": NPTile;
						case "stretch": NPStretch;
						default: throw new BuilderError('settings { ninepatch => $word }: expected stretch or tile', root, "ninepatch_mode");
					}
					default: throw new BuilderError("settings { ninepatch }: expected stretch or tile", root, "ninepatch_mode");
				}
		}
		return switch mode {
			case NPTile: true;
			case NPStretch: false;
			case null: use == Image;
		}
	}
}
