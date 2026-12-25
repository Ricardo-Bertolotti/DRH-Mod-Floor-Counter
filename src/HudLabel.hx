package mods.floor_counter;

import facade.Locale;
import starling.display.DisplayObject;
import starling.display.DisplayObjectContainer;
import uI.hud.starlingConverted.ArtDisplay;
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
	static inline final LABEL:String = "label_floor";

	/** The kill switch icons beside the label, which the game fills in Ultimate Rampage. */
	static final ICONS:Array<String> = ["floor_modifier01", "floor_modifier02", "floor_modifier03", "floor_modifier04"];

	var target:Null<StarlingText>;

	/** Those icons of the HUD the label is in. */
	var icons:Array<ArtDisplay> = [];

	/** How far above the label's place the icons go, clear of its text: the same in both HUD styles. */
	static inline final RISE:Float = 42;

	/** The icons are above the text. */
	var placed:Bool = false;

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

	/**
	 * The game shows an Ultimate Rampage run's kill switches right after its short "FLOOR4", where Dungeon
	 * Timer's clocks run under them. They get their place above the text once, while the game still hides
	 * them, and keep it on every floor. It comes from the HUD's layout, not from the text or the pictures,
	 * whose sizes change; icons the game already puts higher stay there.
	 */
	public function placeIcons(above:Bool):Void {
		if (target == null || icons.length == 0 || placed == above)
			return;
		lift(above ? Math.min(0, target.y - RISE - icons[0].y) : 0);
		placed = above;
	}

	/** Moves the icons up or down from the game's place for them; what the mouse finds and their tooltips follow. */
	function lift(y:Float):Void
		for (icon in icons)
			icon.setHudOffset(0, y);

	/** Puts the icons back and lets go of the HUD, so the game can free it. */
	public function forget():Void {
		lift(0);
		target = null;
		icons = [];
		placed = false;
	}

	/** The floor part the label starts with, or "" when it does not start with one. */
	function leading(value:Null<String>):String {
		return value != null && floorPart.match(value) ? floorPart.matched(0) : "";
	}

	/** The label once the game has written a floor in it. */
	function label(root:Null<DisplayObject>):Null<StarlingText> {
		// The HUD's tree is walked at most twice a second while its label is missing.
		if (!held() && haxe.Timer.stamp() - lastSearch >= 0.5)
			find(root);
		return held() && leading(target.text) != "" ? target : null;
	}

	/** The label found is still in the HUD on the screen. */
	public function held():Bool
		return target != null && target.stage != null;

	/** Takes the label and the icons of the HUD now under `root`. */
	public function find(root:Null<DisplayObject>):Void {
		forget();
		lastSearch = haxe.Timer.stamp();
		if (root != null && prefix != "")
			target = search(root);
		if (target != null)
			for (name in ICONS) {
				var icon = Std.downcast(target.parent.getChildByName(name), ArtDisplay);
				if (icon != null)
					icons.push(icon);
			}
	}

	function search(node:DisplayObject):Null<StarlingText> {
		if (Std.isOfType(node, StarlingText))
			return node.name == LABEL ? cast node : null;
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
