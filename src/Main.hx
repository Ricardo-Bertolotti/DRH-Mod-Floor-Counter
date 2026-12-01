package mods.floor_counter;

import brain.gameObject.GameObject;
import haxe.Json;
import mods.api.Context;
import mods.api.Mod;
import mods.api.dungeon.Floor;
import mods.api.settings.Choice;
import mods.api.settings.Flag;
import openfl.display.Sprite;
import openfl.events.MouseEvent;
import openfl.filters.GlowFilter;
import openfl.geom.Point;
import openfl.text.TextField;
import openfl.text.TextFieldAutoSize;
import openfl.text.TextFormat;

/**
 * Shows the current floor and the dungeon's last floor, as "FLOOR 1/4".
 *
 * Four settings in the game's MODS tab:
 * - Show floor counter: everything below needs it on.
 * - Mode: "original" (the game's own HUD floor label gets the last floor too), "custom" (a counter of
 *   the mod's own, placed anywhere), or "both".
 * - Allow move: drag the custom counter as often as wanted; turning it off locks it again. Its place
 *   is saved.
 * - Text size: the custom counter's only; the HUD label keeps the game's own.
 * Allow move and Text size are for the custom counter: the api cannot grey an option out, so while the
 * counter is hidden or in Original mode, a change to them is undone at once.
 *
 * The current floor comes from the stable api (`Floor.number`). The last floor is not in the api yet:
 * it is read from the game's floor object (`getMaxFloorNum()`, the number the game's floor-ending
 * screen shows), found through the core's `objectReady` event; the HUD label is reached through the
 * facade's public HUD layer. Those reads are why the mod is `extends`. It changes nothing but the floor
 * label's text, and sends nothing.
 */
class Main extends Mod {
	static inline var MARGIN:Float = 16;

	static inline var PADDING:Float = 6;

	/**
	 * The custom counter's text sizes. A choice rather than a slider: the MODS page draws a slider's
	 * number against its arrow, and a choice's value centred between its arrows.
	 */
	static final TEXT_SIZES:Array<String> = ["14", "18", "22", "26", "30", "36", "42", "48"];

	static inline var TEXT_SIZE:String = "26";

	/** Seconds the HUD gets to show its floor label before the custom counter stands in for it. */
	static inline var HUD_GRACE:Float = 5;

	var ctx:Context;

	var enabled:Flag;

	var mode:Choice;

	var move:Flag;

	/** The custom counter's text size; the HUD label keeps the game's own. */
	var size:Choice;

	/** The text size last accepted, put back when a change comes while the custom counter is locked. */
	var acceptedSize:String = TEXT_SIZE;

	var hud:Null<HudLabel>;

	/** The custom counter: a box holding the text, dragged as one while moving is allowed. */
	var box:Sprite;

	var label:TextField;

	/** The last floor of each game floor object seen, by object id, kept until that object is gone. */
	var totals:Map<String, Int> = new Map();

	/** The custom counter's saved top-left corner in overlay coordinates; null for the default place. */
	var saved:Null<{x:Float, y:Float}>;

	var dragOffset:Null<Point>;

	var timer:Null<haxe.Timer>;

	/** The HUD label could not be found on this floor: the custom counter stands in for it. */
	var hudMissing:Bool = false;

	/**
	 * When the HUD label was last written, or the floor started, by `haxe.Timer.stamp()`. The label is
	 * missing only once it has not been seen for HUD_GRACE seconds in a row: it comes a moment after the
	 * floor starts, and may be rebuilt or briefly off the stage.
	 */
	var hudSeen:Float = 0;

	/** Whether the box was last drawn with its moving frame. */
	var wasFramed:Bool = false;

	/** The texts last logged, so each change is logged once. */
	var loggedHud:String = "";

	var loggedCounter:String = "";

	/** An option is being set back by the mod itself: its change is not the player's. */
	var reverting:Bool = false;

	override public function init(ctx:Context):Void {
		this.ctx = ctx;

		// Short texts: the MODS page fits about 19 characters in a flag's label, cuts a choice's longer
		// values, and shows two lines of a flag's description (a choice shows none).
		enabled = ctx.settings.flag("enabled", "Show floor counter", "FLOOR current/last in dungeons.", true);
		mode = ctx.settings.choice("mode", "Mode", "Original: the game's HUD. Custom: a movable counter. Both.", [
			{value: "original", label: "Original"},
			{value: "custom", label: "Custom"},
			{value: "both", label: "Both"}
		], "original");
		move = ctx.settings.flag("move", "Allow move", "Custom or Both only. Turn off to lock.", false);
		size = ctx.settings.choice("text_size", "Text size", "Size of the custom counter's text.", [for (s in TEXT_SIZES) {value: s, label: s}],
			TEXT_SIZE);

		if (move.value && locked())
			move.value = false;
		acceptedSize = size.value;
		saved = loadPosition();

		box = new Sprite();
		box.mouseChildren = false;
		box.visible = false;
		label = new TextField();
		label.selectable = false;
		label.mouseEnabled = false;
		label.autoSize = TextFieldAutoSize.LEFT;
		applySize();
		label.filters = [new GlowFilter(0x000000, 1, 4, 4, 6)];
		label.x = PADDING;
		label.y = PADDING;
		box.addChild(label);
		ctx.overlay.addChild(box);
		box.addEventListener(MouseEvent.MOUSE_DOWN, startDrag);

		enabled.onChange(function(on) {
			ctx.log("show floor counter: " + on);
			lockMoveIfNeeded();
			refresh();
		});
		mode.onChange(function(value) {
			ctx.log("mode: " + value);
			lockMoveIfNeeded();
			refresh();
		});
		move.onChange(function(on) {
			if (reverting)
				return;
			if (on && locked()) {
				ctx.log("allow move is locked: " + lockReason());
				revert(function() move.value = false);
				return;
			}
			ctx.log("allow move: " + on);
			if (!on && dragOffset != null)
				stopDrag(null);
			refresh();
		});
		size.onChange(function(value) {
			if (reverting)
				return;
			if (locked()) {
				ctx.log("text size is locked: " + lockReason());
				revert(function() size.value = acceptedSize);
				return;
			}
			acceptedSize = value;
			ctx.log("text size: " + value);
			applySize();
			refresh();
		});

		// The game's floor object: its last floor is read once it is ready, the same moment the api
		// builds its own Floor from it, in either order.
		ctx.core.onObjectReady(function(object:GameObject) {
			if (!Std.isOfType(object, distributedObjects.Floor))
				return;
			var floor:distributedObjects.Floor = cast object;
			totals.set(Std.string(floor.id), (floor.getMaxFloorNum() : Int));
			refresh();
		});
		ctx.core.onObjectGone(function(object:GameObject) {
			if (Std.isOfType(object, distributedObjects.Floor))
				totals.remove(Std.string(object.id));
		});

		ctx.onFloorEnter(function(_) {
			hudMissing = false;
			hudSeen = haxe.Timer.stamp();
			follow(true);
			refresh();
		});
		ctx.onFloorExit(function(_) refresh());
		ctx.onTownEnter(function() {
			follow(false);
			if (hud != null)
				hud.forget();
			refresh();
		});
	}

	/** Allow move and Text size are the custom counter's: locked while it is hidden or in Original mode. */
	function locked():Bool {
		return !enabled.value || mode.value == "original";
	}

	function lockReason():String {
		return !enabled.value ? "turn Show floor counter on first" : "Custom or Both only";
	}

	/** Stops moving when the custom counter goes away, which locks it. */
	function lockMoveIfNeeded():Void {
		if (move.value && locked())
			revert(function() move.value = false);
		if (dragOffset != null && locked())
			stopDrag(null);
	}

	/** Sets an option back without taking it for the player's change. */
	function revert(set:Void->Void):Void {
		reverting = true;
		try {
			set();
		} catch (e:Dynamic) {
			reverting = false;
			throw e;
		}
		reverting = false;
	}

	override public function ready(ctx:Context):Void {
		hud = new HudLabel();
		if (ctx.state.floor != null)
			follow(true);
	}

	/**
	 * The HUD rewrites its label once per floor, after the floor starts: follow it four times a second,
	 * in a dungeon only. In town nothing runs; the options and floor events refresh on their own.
	 */
	function follow(on:Bool):Void {
		if (timer != null)
			timer.stop();
		timer = null;
		if (on) {
			timer = new haxe.Timer(250);
			timer.run = refresh;
		}
	}

	override public function dispose():Void {
		follow(false);
		var floor = ctx.state.floor;
		if (hud != null && floor != null)
			hud.restore(hudRoot(), floor.number);
	}

	function refresh():Void {
		var floor:Null<Floor> = ctx.state.floor;
		var current = floor == null ? 0 : floor.number;
		var last = 0;
		if (floor != null && totals.exists(Std.string(floor.id)))
			last = totals.get(Std.string(floor.id));

		var inHud = enabled.value && (mode.value == "original" || mode.value == "both");
		if (hud != null && current > 0) {
			if (inHud) {
				if (hud.write(hudRoot(), current, last)) {
					hudSeen = haxe.Timer.stamp();
					if (hudMissing) {
						hudMissing = false;
						ctx.log("the game's floor label is back");
					}
					if (hud.written != loggedHud) {
						loggedHud = hud.written;
						ctx.log("HUD label: " + loggedHud + " (" + floor.map + ")");
					}
				} else if (!hudMissing && haxe.Timer.stamp() - hudSeen > HUD_GRACE) {
					hudMissing = true;
					ctx.log("the game's floor label was not found for " + HUD_GRACE + " s: showing the custom counter instead");
				}
			} else {
				hudSeen = haxe.Timer.stamp();
				hudMissing = false;
				hud.restore(hudRoot(), current);
			}
		}

		// The custom counter: in a dungeon when chosen (or standing in for a missing HUD label), and
		// anywhere while it is being moved, with a sample text in town.
		var custom = enabled.value && (mode.value == "custom" || mode.value == "both");
		var boxShown = enabled.value && ((move.value && custom) || (current > 0 && (custom || (inHud && hudMissing))));
		var prefix = hud != null ? hud.spaced : "FLOOR ";
		var text = current > 0 ? prefix + current + (last > 0 ? "/" + last : "") : prefix + "1/4";
		var framed = boxShown && move.value;
		if (boxShown && current > 0 && text != loggedCounter) {
			loggedCounter = text;
			ctx.log("counter: " + text + " (" + floor.map + ")");
		}
		if (boxShown && (label.text != text || framed != wasFramed)) {
			label.text = text;
			wasFramed = framed;
			drawBox();
		}
		// Not while it is being dragged: the drag places it.
		if (boxShown && dragOffset == null)
			place();
		box.visible = boxShown;
		box.mouseEnabled = boxShown && move.value;
		box.buttonMode = boxShown && move.value;
	}

	function hudRoot():Null<starling.display.DisplayObject> {
		var game = ctx.core.facade;
		if (game == null || game.starlingLayerManager == null)
			return null;
		return game.starlingLayerManager.hudLayer;
	}

	/** Gives the custom counter's text the size chosen, and resizes its box to it. */
	function applySize():Void {
		var points = Std.parseInt(size.value);
		if (points == null || TEXT_SIZES.indexOf(size.value) < 0)
			points = Std.parseInt(TEXT_SIZE);
		var format = new TextFormat("_sans", points, 0xFFFFFF, true);
		label.defaultTextFormat = format;
		label.setTextFormat(format);
		drawBox();
	}

	/** A gold frame around the counter while it can be moved, so it is clear what to drag. */
	function drawBox():Void {
		var g = box.graphics;
		g.clear();
		var w = label.width + PADDING * 2;
		var h = label.height + PADDING * 2;
		if (move.value) {
			g.lineStyle(2, 0xFFD700, 1);
			g.beginFill(0x000000, 0.45);
		} else {
			// Invisible, but keeps the box's size for placing it.
			g.beginFill(0x000000, 0);
		}
		g.drawRect(0, 0, w, h);
		g.endFill();
	}

	function place():Void {
		var w = box.width;
		var h = box.height;
		var x = saved == null ? (ctx.viewWidth - w) / 2 : saved.x;
		var y = saved == null ? MARGIN : saved.y;
		box.x = clamp(x, 0, ctx.viewWidth - w);
		box.y = clamp(y, 0, ctx.viewHeight - h);
	}

	function startDrag(e:MouseEvent):Void {
		if (!move.value || box.stage == null)
			return;
		e.stopPropagation();
		var at = ctx.overlay.globalToLocal(new Point(e.stageX, e.stageY));
		dragOffset = new Point(at.x - box.x, at.y - box.y);
		box.stage.addEventListener(MouseEvent.MOUSE_MOVE, drag);
		box.stage.addEventListener(MouseEvent.MOUSE_UP, stopDrag);
	}

	function drag(e:MouseEvent):Void {
		if (dragOffset == null)
			return;
		var at = ctx.overlay.globalToLocal(new Point(e.stageX, e.stageY));
		box.x = clamp(at.x - dragOffset.x, 0, ctx.viewWidth - box.width);
		box.y = clamp(at.y - dragOffset.y, 0, ctx.viewHeight - box.height);
	}

	function stopDrag(e:MouseEvent):Void {
		if (box.stage != null) {
			box.stage.removeEventListener(MouseEvent.MOUSE_MOVE, drag);
			box.stage.removeEventListener(MouseEvent.MOUSE_UP, stopDrag);
		}
		if (dragOffset == null)
			return;
		dragOffset = null;
		saved = {x: box.x, y: box.y};
		savePosition();
		ctx.log("custom counter moved to " + Math.round(box.x) + ", " + Math.round(box.y));
		// Stays movable until the player turns Allow move off, which locks it again.
		refresh();
	}

	function clamp(value:Float, low:Float, high:Float):Float {
		return high < low ? low : Math.max(low, Math.min(high, value));
	}

	function positionFile():String {
		return ctx.data + "/position.json";
	}

	function loadPosition():Null<{x:Float, y:Float}> {
		try {
			if (!sys.FileSystem.exists(positionFile()))
				return null;
			var read:Dynamic = Json.parse(sys.io.File.getContent(positionFile()));
			if (read == null)
				return null;
			var x = Std.parseFloat(Std.string(read.x));
			var y = Std.parseFloat(Std.string(read.y));
			if (Math.isNaN(x) || Math.isNaN(y))
				return null;
			return {x: x, y: y};
		} catch (e:Dynamic) {
			ctx.log("position.json unreadable, using the default place: " + e);
			return null;
		}
	}

	function savePosition():Void {
		try {
			if (saved != null)
				sys.io.File.saveContent(positionFile(), Json.stringify({x: Math.round(saved.x), y: Math.round(saved.y)}));
		} catch (e:Dynamic) {
			ctx.log("could not save the position: " + e);
		}
	}
}
