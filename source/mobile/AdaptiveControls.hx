package mobile;

import backend.ClientPrefs;
import backend.Paths;

import objects.Note;
import states.PlayState;

import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxSprite;
import flixel.group.FlxSpriteGroup;
import flixel.math.FlxRect;
import flixel.text.FlxText;
import flixel.util.FlxColor;

/**
 * Adaptive touch overlay used by phones, tablets and PC touchscreens.
 *
 * Gameplay uses four full-height vertical lanes with press highlights and a
 * small pause button. Menus use BACK/ACCEPT buttons, tap-to-select and
 * vertical swipe-to-scroll. The overlay is enabled by the "Touch Controls"
 * preference; phones and tablets default to ON while desktop defaults to OFF.
 *
 * The same class accepts mouse input, which keeps the layout testable on
 * desktop and usable with a stylus.
 */
class AdaptiveControls extends FlxSpriteGroup
{
	public static var instance:AdaptiveControls = null;

	public var onNotePress:Int->Void = null;
	public var onNoteRelease:Int->Void = null;
	public var onAccept:Void->Void = null;
	public var onBack:Void->Void = null;
	/** Vertical menu swipe. -1 = previous item, 1 = next item. */
	public var onScroll:Int->Void = null;
	/** Menu tap outside the BACK/ACCEPT buttons, in game coordinates. */
	public var onTap:Float->Float->Void = null;

	public var gameplay(default, set):Bool = true;
	public var enabled:Bool = true;

	var laneZones:Array<FlxRect> = [];
	var laneBases:Array<FlxSprite> = [];
	var laneGlows:Array<FlxSprite> = [];
	var laneLabels:Array<FlxText> = [];

	var acceptZone:FlxRect = new FlxRect(0, 0, 150, 72);
	var backZone:FlxRect = new FlxRect(0, 0, 150, 72);
	var pauseZone:FlxRect = new FlxRect(0, 0, 64, 56);

	var acceptButton:FlxSprite;
	var backButton:FlxSprite;
	var pauseButton:FlxSprite;
	var acceptLabel:FlxText;
	var backLabel:FlxText;
	var pauseLabel:FlxText;
	var hintText:FlxText;

	var pressedNotes:Array<Bool> = [false, false, false, false];
	var acceptPressed:Bool = false;
	var backPressed:Bool = false;

	// Pointer bookkeeping. Menu taps are only emitted when the finger did not
	// turn into a swipe, so scroll gestures never trigger a selection.
	var startX:Map<Int, Float> = new Map();
	var startY:Map<Int, Float> = new Map();
	var swiped:Map<Int, Bool> = new Map();
	var pointerLane:Map<Int, Int> = new Map();

	static inline var LANE_COUNT:Int = 4;
	static var LANE_COLORS:Array<Int> = [0xFFC24B99, 0xFF00FFFF, 0xFF12FA05, 0xFFF9393F];
	static inline var SWIPE_THRESHOLD:Float = 52;
	static inline var TAP_SLOP:Float = 28;

	public static function attach(camera:FlxCamera, ?gameplay:Bool = true):AdaptiveControls
	{
		ClientPrefs.ensureLoaded();

		if (instance != null)
		{
			try
			{
				instance.destroy();
			}
			catch (e:Dynamic) {}
		}

		instance = new AdaptiveControls(camera, gameplay);
		instance.enabled = ClientPrefs.data.touchControls == true;
		instance.applyEnabled();

		// Only insert into the state display list when the preference is on.
		// States can still assign callbacks safely when it is off.
		if (instance.enabled && FlxG.state != null)
			FlxG.state.add(instance);

		return instance;
	}

	public static function isEnabled():Bool
	{
		ClientPrefs.ensureLoaded();
		return ClientPrefs.data.touchControls == true;
	}

	public function new(camera:FlxCamera, ?gameplay:Bool = true)
	{
		super();
		scrollFactor.set(0, 0);
		this.camera = camera == null ? FlxG.camera : camera;

		for (i in 0...LANE_COUNT)
		{
			var base:FlxSprite = new FlxSprite().makeGraphic(1, 1, LANE_COLORS[i]);
			base.scrollFactor.set(0, 0);
			base.camera = camera;
			laneBases.push(base);
			add(base);

			var glow:FlxSprite = new FlxSprite().makeGraphic(1, 1, 0xFFFFFFFF);
			glow.scrollFactor.set(0, 0);
			glow.camera = camera;
			glow.alpha = 0;
			glow.blend = openfl.display.BlendMode.ADD;
			laneGlows.push(glow);
			add(glow);

			var label:FlxText = new FlxText(0, 0, 1, ['LEFT', 'DOWN', 'UP', 'RIGHT'][i], 13);
			label.setFormat(Paths.font('vcr.ttf'), 13, FlxColor.WHITE, CENTER);
			label.scrollFactor.set(0, 0);
			label.camera = camera;
			label.alpha = 0.55;
			laneLabels.push(label);
			add(label);
		}

		acceptButton = new FlxSprite().makeGraphic(150, 72, 0xCC1E6B24);
		acceptButton.scrollFactor.set(0, 0);
		acceptButton.camera = camera;
		add(acceptButton);

		backButton = new FlxSprite().makeGraphic(150, 72, 0xCC8E1B1B);
		backButton.scrollFactor.set(0, 0);
		backButton.camera = camera;
		add(backButton);

		pauseButton = new FlxSprite().makeGraphic(64, 56, 0xCC101018);
		pauseButton.scrollFactor.set(0, 0);
		pauseButton.camera = camera;
		add(pauseButton);

		acceptLabel = new FlxText(0, 0, 150, 'ACCEPT', 20);
		acceptLabel.setFormat(Paths.font('vcr.ttf'), 20, FlxColor.WHITE, CENTER);
		acceptLabel.scrollFactor.set(0, 0);
		acceptLabel.camera = camera;
		add(acceptLabel);

		backLabel = new FlxText(0, 0, 150, 'BACK', 20);
		backLabel.setFormat(Paths.font('vcr.ttf'), 20, FlxColor.WHITE, CENTER);
		backLabel.scrollFactor.set(0, 0);
		backLabel.camera = camera;
		add(backLabel);

		pauseLabel = new FlxText(0, 0, 64, 'II', 20);
		pauseLabel.setFormat(Paths.font('vcr.ttf'), 20, FlxColor.WHITE, CENTER);
		pauseLabel.scrollFactor.set(0, 0);
		pauseLabel.camera = camera;
		add(pauseLabel);

		hintText = new FlxText(0, 0, FlxG.width, 'SWIPE TO SCROLL   -   TAP TO SELECT', 14);
		hintText.setFormat(Paths.font('vcr.ttf'), 14, 0xFFCFD8FF, CENTER);
		hintText.scrollFactor.set(0, 0);
		hintText.camera = camera;
		hintText.alpha = 0.7;
		add(hintText);

		set_gameplay(gameplay);
		applyEnabled();
	}

	function set_gameplay(value:Bool):Bool
	{
		gameplay = value;
		applyLayout();
		return value;
	}

	public function setGameplay(value:Bool):Void
	{
		set_gameplay(value);
	}

	public function setEnabled(value:Bool):Void
	{
		enabled = value;
		if (!enabled)
			releaseAll();
		applyEnabled();
	}

	function applyEnabled():Void
	{
		for (i in 0...LANE_COUNT)
		{
			if (laneBases[i] != null)
			{
				laneBases[i].visible = enabled && gameplay;
				laneGlows[i].visible = enabled && gameplay;
				laneLabels[i].visible = enabled && gameplay;
			}
		}
		acceptButton.visible = enabled && !gameplay;
		acceptLabel.visible = enabled && !gameplay;
		backButton.visible = enabled && !gameplay;
		backLabel.visible = enabled && !gameplay;
		pauseButton.visible = enabled && gameplay;
		pauseLabel.visible = enabled && gameplay;
		hintText.visible = enabled && !gameplay;

		if (!enabled)
		{
			for (glow in laneGlows)
				glow.alpha = 0;
			for (i in 0...pressedNotes.length)
				pressedNotes[i] = false;
		}
	}

	function applyLayout():Void
	{
		var screenW:Float = FlxG.width;
		var screenH:Float = FlxG.height;

		// Gameplay lanes sit exactly under the four player receptors so the
		// touch targets follow the same 112px*ratio spacing as the notes.
		var laneWidth:Float = screenW / LANE_COUNT;
		var laneBaseX:Float = 0;
		if (gameplay)
		{
			laneWidth = Note.swagWidth;
			var strumX:Float = ClientPrefs.data.middleScroll ? PlayState.STRUM_X_MIDDLESCROLL : PlayState.STRUM_X;
			laneBaseX = strumX + 50 + (screenW / 2);
		}

		for (i in 0...LANE_COUNT)
		{
			var x:Float = laneBaseX + i * laneWidth;
			var width:Float = (i == LANE_COUNT - 1 && !gameplay) ? screenW - x : laneWidth;
			laneBases[i].setPosition(x, 0);
			laneBases[i].setGraphicSize(Std.int(width), Std.int(screenH));
			laneBases[i].updateHitbox();
			laneBases[i].alpha = 0.10;

			laneGlows[i].setPosition(x, 0);
			laneGlows[i].setGraphicSize(Std.int(width), Std.int(screenH));
			laneGlows[i].updateHitbox();

			laneLabels[i].setPosition(x, screenH - 28);
			laneLabels[i].fieldWidth = width;
			laneLabels[i].x = x;

			if (laneZones.length <= i)
				laneZones.push(new FlxRect());
			laneZones[i].set(x, 0, width, screenH);
		}

		var margin:Float = 20;
		backZone.set(margin, screenH - 96, 150, 72);
		acceptZone.set(screenW - margin - 150, screenH - 96, 150, 72);
		pauseZone.set(screenW - 76, 10, 64, 56);

		backButton.setPosition(backZone.x, backZone.y);
		acceptButton.setPosition(acceptZone.x, acceptZone.y);
		pauseButton.setPosition(pauseZone.x, pauseZone.y);

		backLabel.setPosition(backZone.x, backZone.y + 24);
		acceptLabel.setPosition(acceptZone.x, acceptZone.y + 24);
		pauseLabel.setPosition(pauseZone.x, pauseZone.y + 17);
		hintText.setPosition(0, screenH - 132);
		hintText.fieldWidth = screenW;
		hintText.x = 0;
	}

	override function update(elapsed:Float)
	{
		// Never fight with an open submenu (pause, options panel, reset prompt).
		if (FlxG.state != null && FlxG.state.subState != null)
		{
			super.update(elapsed);
			return;
		}

		if (enabled)
		{
			#if mobile
			for (touch in FlxG.touches.list)
			{
				if (touch.justPressed)
					handlePress(touch.id, touch.x, touch.y);
				else if (touch.pressed)
					handleMove(touch.id, touch.x, touch.y);

				if (touch.justReleased)
					handleRelease(touch.id, touch.x, touch.y);
			}

			// A cancelled gesture may never emit justReleased.
			for (id in pointerLane.keys())
				if (!touchStillActive(id))
					releaseLane(id);
			#end

			#if desktop
			if (FlxG.mouse.justPressed)
				handlePress(-1, FlxG.mouse.x, FlxG.mouse.y);
			else if (FlxG.mouse.pressed)
				handleMove(-1, FlxG.mouse.x, FlxG.mouse.y);

			if (FlxG.mouse.justReleased)
				handleRelease(-1, FlxG.mouse.x, FlxG.mouse.y);
			else if (!FlxG.mouse.pressed && pointerLane.exists(-1))
				releaseLane(-1);
			#end
		}

		super.update(elapsed);
	}

	#if mobile
	function touchStillActive(id:Int):Bool
	{
		for (touch in FlxG.touches.list)
			if (touch.id == id && (touch.pressed || touch.justPressed))
				return true;
		return false;
	}
	#end

	function handlePress(id:Int, x:Float, y:Float):Void
	{
		startX.set(id, x);
		startY.set(id, y);
		swiped.set(id, false);

		if (gameplay)
		{
			if (pointIn(pauseZone, x, y))
			{
				backPressed = true;
				pauseButton.alpha = 1;
				if (onBack != null)
					onBack();
				return;
			}

			var lane:Int = laneAt(x, y);
			if (lane >= 0)
			{
				pointerLane.set(id, lane);
				pressedNotes[lane] = true;
				laneGlows[lane].alpha = 0.32;
				if (onNotePress != null)
					onNotePress(lane);
			}
			return;
		}

		if (pointIn(acceptZone, x, y))
		{
			acceptPressed = true;
			acceptButton.alpha = 1;
			if (onAccept != null)
				onAccept();
			return;
		}
		if (pointIn(backZone, x, y))
		{
			backPressed = true;
			backButton.alpha = 1;
			if (onBack != null)
				onBack();
		}
	}

	function handleMove(id:Int, x:Float, y:Float):Void
	{
		if (gameplay || swiped.get(id) == true)
			return;
		var sx:Float = startX.exists(id) ? startX.get(id) : x;
		var sy:Float = startY.exists(id) ? startY.get(id) : y;
		var dx:Float = x - sx;
		var dy:Float = y - sy;

		if (Math.abs(dy) >= SWIPE_THRESHOLD && Math.abs(dy) > Math.abs(dx))
		{
			swiped.set(id, true);
			if (onScroll != null)
				onScroll(dy < 0 ? -1 : 1);
		}
	}

	function handleRelease(id:Int, x:Float, y:Float):Void
	{
		releaseLane(id);

		if (!gameplay)
		{
			if (acceptPressed)
			{
				acceptPressed = false;
				acceptButton.alpha = 0.85;
			}
			if (backPressed)
			{
				backPressed = false;
				backButton.alpha = 0.85;
			}

			var sx:Float = startX.exists(id) ? startX.get(id) : x;
			var sy:Float = startY.exists(id) ? startY.get(id) : y;
			var wasSwipe:Bool = swiped.get(id) == true;
			var moved:Float = Math.abs(x - sx) + Math.abs(y - sy);

			if (!wasSwipe && moved <= TAP_SLOP && !pointIn(acceptZone, x, y) && !pointIn(backZone, x, y))
			{
				if (onTap != null)
					onTap(x, y);
			}
		}
		else if (backPressed)
		{
			backPressed = false;
			pauseButton.alpha = 0.85;
		}

		startX.remove(id);
		startY.remove(id);
		swiped.remove(id);
	}

	function releaseLane(id:Int):Void
	{
		if (!pointerLane.exists(id))
			return;
		var lane:Int = pointerLane.get(id);
		pointerLane.remove(id);
		releaseNote(lane);
	}

	function releaseAll():Void
	{
		for (i in 0...pressedNotes.length)
			if (pressedNotes[i])
				releaseNote(i);
		pointerLane.clear();
		startX.clear();
		startY.clear();
		swiped.clear();
		acceptPressed = backPressed = false;
	}

	function laneAt(x:Float, y:Float):Int
	{
		for (i in 0...laneZones.length)
			if (pointIn(laneZones[i], x, y))
				return i;
		return -1;
	}

	static function pointIn(rect:FlxRect, x:Float, y:Float):Bool
	{
		return rect != null && x >= rect.x && x <= rect.x + rect.width && y >= rect.y && y <= rect.y + rect.height;
	}

	function releaseNote(index:Int):Void
	{
		if (index < 0 || index >= pressedNotes.length || !pressedNotes[index])
			return;
		pressedNotes[index] = false;
		laneGlows[index].alpha = 0;
		if (onNoteRelease != null)
			onNoteRelease(index);
	}

	override function destroy():Void
	{
		if (instance == this)
			instance = null;
		onNotePress = null;
		onNoteRelease = null;
		onAccept = null;
		onBack = null;
		onScroll = null;
		onTap = null;
		super.destroy();
	}
}
