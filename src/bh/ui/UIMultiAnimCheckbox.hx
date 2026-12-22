package bh.ui;

import bh.base.CursorManager;
import bh.multianim.MultiAnimBuilder;
import bh.multianim.MultiAnimBuilder.MultiAnimBuilder;
import bh.ui.UIElement;
import h2d.Object;
import h2d.col.Point;

@:nullSafety
class UIStandardMultiCheckbox implements UIElement implements UIElementDisablable implements UIElementSelectable implements StandardUIElementEvents
		implements UIElementNumberValue implements UIElementCursor implements UIElementRootSettings {
	final result:BuilderResult;

	public function getRootSettings():Null<bh.multianim.MultiAnimBuilder.BuilderResolvedSettings> {
		return result.rootSettings;
	}

	public var disabled(default, set):Bool = false;
	public var selected(default, set):Bool = false;
	public var ignoreSelectEvents = false;
	/** False when a widget made of this checkbox (a radio group's button) says its changes itself:
	 *  no `UIToggle` is pushed to the screen, `onToggle` still runs. */
	public var pushesScreenEvents:Bool = true;

	public function clear() {}

	public function getCursor():hxd.Cursor {
		if (disabled)
			return CursorManager.getDefaultCursor();
		return CursorManager.getDefaultInteractiveCursor();
	}

	public function set_disabled(value:Bool):Bool {
		if (this.disabled != value) {
			this.disabled = value;
			result.beginUpdate();
			bh.ui.UIInteractiveSource.UIStatusTools.setStatus(result, value ? "disabled" : "normal");
			if (result.hasParameter("disabled"))
				result.setParameter("disabled", '$value');
			result.endUpdate();
		}
		return value;
	}

	public function set_selected(value:Bool):Bool {
		if (this.selected != value) {
			this.selected = value;
			result.setParameter("checked", '$value');
		}
		return value;
	}

	public static function create(builder:MultiAnimBuilder, name, checked, ?extraParams:Null<Map<String, Dynamic>>) {
		return new UIStandardMultiCheckbox(builder, name, checked, extraParams);
	}

	function new(builder:MultiAnimBuilder, name:String, startsChecked:Bool, ?extraParams:Null<Map<String, Dynamic>>) {
		var params:Map<String, Dynamic> = ["status" => "normal", "checked" => '$startsChecked'];
		// `disabled` only to a design that declares it (DEC-4): it is optional, as at run time
		if (builder.getParameterDefinitions(name).exists("disabled"))
			params.set("disabled", "false");
		if (extraParams != null)
			for (key => value in extraParams)
				params.set(key, value);
		this.result = builder.buildWithParameters(name, params, null, null, true);
		this.selected = startsChecked;
	}

	public function getObject():Object {
		return result.object;
	}

	public function containsPoint(pos:Point):Bool {
		return getObject().getBounds().contains(pos);
	}

	public function onEvent(wrapper:UIElementEventWrapper) {
		if (this.disabled)
			return;
		switch wrapper.event {
			case OnPush(button):
				if (button == 0 && !ignoreSelectEvents) {
					this.selected = !this.selected;
					result.beginUpdate();
					bh.ui.UIInteractiveSource.UIStatusTools.setStatus(result, "pressed");
					result.setParameter("checked", '' + this.selected);
					result.endUpdate();
					triggerToggle(this.selected, wrapper.control);
				}
			case OnRelease(button):
				bh.ui.UIInteractiveSource.UIStatusTools.setStatus(result, "normal");
			case OnReleaseOutside(_):
			case OnPushOutside(_):
			case OnEnter:
				bh.ui.UIInteractiveSource.UIStatusTools.setStatus(result, "hover");
			case OnLeave:
				bh.ui.UIInteractiveSource.UIStatusTools.setStatus(result, "normal");
			case OnKey(up, key):
			case OnWheel(dir):
			case OnMouseMove:
		}
	}

	function triggerToggle(checked, controllable:Controllable) {
		onToggle(checked);
		onInternalToggle(checked, controllable);
		if (pushesScreenEvents)
			controllable.pushEvent(UIToggle(checked), this);
	}

	public dynamic function onToggle(checked:Bool) {}

	@:allow(bh.ui.UIMultiAnimRadioButtons)
	dynamic function onInternalToggle(checked:Bool, controllable:Controllable) {}

	public function setIntValue(v:Int) {
		selected = v != 0;
	}

	public function getIntValue():Int {
		return selected ? 1 : 0;
	}
}
