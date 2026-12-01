package mods.floor_counter;

import facade.Locale;
import starling.display.DisplayObject;
import starling.display.DisplayObjectContainer;
import uI.hud.starlingConverted.StarlingText;

/**
 * The game's own "FLOOR n" text in its HUD, found through public display-tree reads only, and given the
 * last floor too. The HUD writes its text once per floor; `write` is called often and only changes it
 * when its floor part differs, so the HUD's own rewrite on the next floor is followed.
 *
 * Other mods may add to the same label after the floor (Dungeon Timer adds its clocks: "FLOOR1  01:19 |
 * DUNGEON ..."). The label is still recognized by its start, and only the floor part is written: such a
 * mod takes the new text as its base and adds its part again, so both show and neither undoes the other.
 */
class HudLabel {
	var target:Null<StarlingText>;

	/** The last floor text written into the game's label, for the mod's log. */
	public var written(default, null):String = "";

	/** The game's label before the number, as it shows it, such as "FLOOR". */
	public var prefix(default, null):String;

	/** The prefix and a space, as this mod writes it: "FLOOR 1/2" rather than the game's "FLOOR1". */
	public var spaced(default, null):String;

	/** The floor part at the start of the label: the prefix, maybe a space, digits, maybe "/" and digits. */
	var floorPart:EReg;

	var lastSearch:Float = -1;

	public function new() {
		prefix = Locale.getString("UI_HUD_FLOOR_LABEL");
		if (prefix == null)
			prefix = "";
		spaced = StringTools.endsWith(prefix, " ") ? prefix : prefix + " ";
		floorPart = new EReg("^" + escape(StringTools.rtrim(prefix)) + " ?[0-9]+(/[0-9]+)?(?=\\s|$)", "");
	}

	/** Shows `current/last` in the game's label, or just `current` when `last` is 0. */
	public function write(root:Null<DisplayObject>, current:Int, last:Int):Bool {
		var text = label(root);
		if (text == null)
			return false;
		var value = spaced + current + (last > 0 ? "/" + last : "");
		if (leading(text.text) != value) {
			text.setText(value);
			written = value;
		}
		return true;
	}

	/** Puts the game's own floor text back, the number alone. */
	public function restore(root:Null<DisplayObject>, current:Int):Void {
		var text = label(root);
		if (text == null || current <= 0)
			return;
		var value = prefix + current;
		if (leading(text.text) != value)
			text.setText(value);
	}

	/** Back in town the HUD is gone: lets go of its label, so the game can free it. */
	public function forget():Void
		target = null;

	/** The floor part the label starts with, or "" when it does not start with one. */
	function leading(value:Null<String>):String {
		return value != null && floorPart.match(value) ? floorPart.matched(0) : "";
	}

	function label(root:Null<DisplayObject>):Null<StarlingText> {
		if (target != null && target.stage != null && leading(target.text) != "")
			return target;
		target = null;
		// The HUD's tree is walked at most twice a second while its label is missing.
		var now = haxe.Timer.stamp();
		if (root == null || prefix == "" || now - lastSearch < 0.5)
			return null;
		lastSearch = now;
		target = search(root);
		return target;
	}

	function search(node:DisplayObject):Null<StarlingText> {
		if (Std.isOfType(node, StarlingText)) {
			var text:StarlingText = cast node;
			return leading(text.text) != "" ? text : null;
		}
		if (!Std.isOfType(node, DisplayObjectContainer))
			return null;
		var container:DisplayObjectContainer = cast node;
		for (i in 0...container.numChildren) {
			var hit = search(container.getChildAt(i));
			if (hit != null)
				return hit;
		}
		return null;
	}

	static function escape(value:String):String {
		return ~/([.*+?^${}()|\[\]\\\/])/g.replace(value, "\\$1");
	}
}
