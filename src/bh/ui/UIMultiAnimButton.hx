package bh.ui;

import bh.base.CursorManager;
import bh.multianim.BuilderError;
import bh.multianim.MultiAnimBuilder;
import bh.multianim.MultiAnimBuilder.MultiAnimBuilder;
import bh.ui.UIElement;
import h2d.Object;
import h2d.col.Point;

class UIStandardMultiAnimButton implements UIElement implements UIElementDisablable implements StandardUIElementEvents implements UIElementCursor
		implements UIElementText implements UIElementRootSettings {
	final result:BuilderResult;

	public function getRootSettings():Null<bh.multianim.MultiAnimBuilder.BuilderResolvedSettings> {
		return result.rootSettings;
	}
	var buttonText:String;
	// A left press began on the button and has not been released yet
	var pressedOn = false;

	public var disabled(default, set):Bool = false;

	public static function create(builder:MultiAnimBuilder, name:String, buttonText:String, ?extraParams:Map<String, Dynamic>) {
		return new UIStandardMultiAnimButton(builder, name, buttonText, extraParams);
	}

	function new(builder:MultiAnimBuilder, name:String, buttonText:String, ?extraParams:Map<String, Dynamic>) {
		this.buttonText = buttonText;
		var params:Map<String, Dynamic> = ["buttonText" => buttonText, "status" => "normal"];
		// `disabled` only to a design that declares it (DEC-4): it is optional, as at run time
		if (builder.getParameterDefinitions(name).exists("disabled"))
			params.set("disabled", "false");
		if (extraParams != null) {
			for (key => value in extraParams)
				params.set(key, value);
		}
		this.result = builder.buildWithParameters(name, params, null, null, true);
	}

	public function setText(text:String) {
		this.buttonText = text;
		result.setParameter("buttonText", text);
	}

	public function getText():String {
		return buttonText;
	}

	/** Set a styling parameter on the underlying programmable (e.g.
		`tintColor`). Returns false (no-op) when the build has no such
		parameter, so it is safe to call against any button design — assert
		on the return value when the parameter is expected to exist. The
		widget-managed parameters `status`, `buttonText` and `disabled`
		are rejected: writing them here desyncs the widget's own state
		(`getText()`, the hover state machine, event gating) — use
		`setText()` / `disabled` instead. */
	public function setStyleParameter(name:String, value:Dynamic):Bool {
		switch name {
			case "status" | "buttonText" | "disabled":
				throw BuilderError.of('setStyleParameter("$name"): parameter is widget-managed — use setText()/disabled instead', "widget_managed_param");
			default:
		}
		if (!result.hasParameter(name))
			return false;
		result.setParameter(name, value);
		return true;
	}

	public function set_disabled(value:Bool):Bool {
		if (this.disabled != value) {
			this.disabled = value;
			pressedOn = false;
			result.beginUpdate();
			bh.ui.UIInteractiveSource.UIStatusTools.setStatus(result, value ? "disabled" : "normal");
			if (result.hasParameter("disabled"))
				result.setParameter("disabled", '$value');
			result.endUpdate();
		}
		return value;
	}

	public function getObject():Object {
		return result.object;
	}

	public function containsPoint(pos:Point):Bool {
		if (disabled) return false;
		return getObject().getBounds().contains(pos);
	}

	public function clear() {}

	public function getCursor():hxd.Cursor {
		if (disabled)
			return CursorManager.getDefaultCursor();
		return CursorManager.getDefaultInteractiveCursor();
	}

	public function onEvent(wrapper:UIElementEventWrapper) {
		if (this.disabled)
			return;
		switch wrapper.event {
			case OnPush(button):
				if (button == 0) {
					pressedOn = true;
					bh.ui.UIInteractiveSource.UIStatusTools.setStatus(result, "pressed");
				}
			case OnRelease(button):
				// A click is a left press and release on the button: not a release after a press
				// elsewhere, nor another mouse button
				if (button == 0) {
					final wasPressed = pressedOn;
					pressedOn = false;
					if (wasPressed)
						triggerClicked(wrapper.control);
					bh.ui.UIInteractiveSource.UIStatusTools.setStatus(result, "hover");
				}
			case OnReleaseOutside(button):
				if (button == 0)
					pressedOn = false;
				bh.ui.UIInteractiveSource.UIStatusTools.setStatus(result, "normal");
			case OnPushOutside(_):
			case OnEnter:
				bh.ui.UIInteractiveSource.UIStatusTools.setStatus(result, "hover");
				wrapper.control.pushEvent(UIHover(true), this);
			case OnLeave:
				bh.ui.UIInteractiveSource.UIStatusTools.setStatus(result, "normal");
				wrapper.control.pushEvent(UIHover(false), this);
			case OnKey(up, key):
			case OnWheel(dir):
			case OnMouseMove:
		}
	}

	function triggerClicked(controllable:Controllable) {
		onClick();
		controllable.pushEvent(UIClick, this);
	}

	public dynamic function onClick() {}
}
