package mobile;

import backend.ClientPrefs;
import backend.Paths;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxState;
import flixel.group.FlxSpriteGroup;
import flixel.text.FlxText;
import flixel.util.FlxColor;

/**
 * Compact touch / mouse toolbar shared by the chart, character and stage
 * editors. It is only created when the "Touch Controls" preference is on, so
 * keyboard users keep the original editor layout untouched.
 *
 * The bar owns a small clickable region in the bottom-left corner. Editors can
 * call `contains()` before running their own grid hit-testing to avoid adding
 * a note behind a button.
 */
class EditorTouchBar extends FlxSpriteGroup
{
	public var onPlaytest:Void->Void = null;
	public var onSave:Void->Void = null;
	public var onZoomIn:Void->Void = null;
	public var onZoomOut:Void->Void = null;
	public var onExit:Void->Void = null;

	static inline var BAR_HEIGHT:Int = 36;
	static inline var GAP:Int = 6;
	static inline var MARGIN:Int = 18;

	var buttons:Array<EditorBarButton> = [];
	var barWidth:Float = 0;

	public function new(onPlaytest:Void->Void, onSave:Void->Void, onZoomIn:Void->Void, onZoomOut:Void->Void, onExit:Void->Void)
	{
		super();
		scrollFactor.set(0, 0);
		this.onPlaytest = onPlaytest;
		this.onSave = onSave;
		this.onZoomIn = onZoomIn;
		this.onZoomOut = onZoomOut;
		this.onExit = onExit;

		var labels:Array<String> = ['PLAYTEST', 'SAVE', 'ZOOM +', 'ZOOM -', 'EXIT'];
		var widths:Array<Int> = [118, 82, 88, 88, 82];
		for (width in widths)
			barWidth += width + GAP;
		barWidth -= GAP;

		var startX:Float = MARGIN;
		var y:Float = FlxG.height - BAR_HEIGHT - MARGIN;
		for (i in 0...labels.length)
		{
			var button:EditorBarButton = new EditorBarButton(labels[i], startX, y, widths[i], BAR_HEIGHT);
			buttons.push(button);
			add(button.background);
			add(button.label);
			startX += widths[i] + GAP;
		}
	}

	/** Creates the bar only when touch controls are enabled. */
	public static function attach(state:FlxState, onPlaytest:Void->Void, onSave:Void->Void, onZoomIn:Void->Void, onZoomOut:Void->Void,
			onExit:Void->Void):EditorTouchBar
	{
		ClientPrefs.ensureLoaded();
		if (ClientPrefs.data.touchControls != true)
			return null;

		var bar:EditorTouchBar = new EditorTouchBar(onPlaytest, onSave, onZoomIn, onZoomOut, onExit);
		if (state != null)
			state.add(bar);
		return bar;
	}

	public function contains(x:Float, y:Float):Bool
	{
		for (button in buttons)
			if (button.contains(x, y))
				return true;
		return false;
	}

	override function update(elapsed:Float):Void
	{
		for (button in buttons)
			button.reset();

		var pressed:Bool = false;
		var px:Float = 0;
		var py:Float = 0;

		#if mobile
		for (touch in FlxG.touches.list)
		{
			if (touch.justPressed)
			{
				pressed = true;
				px = touch.x;
				py = touch.y;
				break;
			}
		}
		#else
		if (FlxG.mouse.justPressed)
		{
			pressed = true;
			px = FlxG.mouse.x;
			py = FlxG.mouse.y;
		}
		#end

		if (pressed)
		{
			for (i in 0...buttons.length)
			{
				if (!buttons[i].contains(px, py))
					continue;
				buttons[i].flash();
				trigger(i);
				break;
			}
		}

		super.update(elapsed);
	}

	function trigger(index:Int):Void
	{
		switch (index)
		{
			case 0:
				if (onPlaytest != null) onPlaytest();
			case 1:
				if (onSave != null) onSave();
			case 2:
				if (onZoomIn != null) onZoomIn();
			case 3:
				if (onZoomOut != null) onZoomOut();
			case 4:
				if (onExit != null) onExit();
		}
	}

	override function destroy():Void
	{
		onPlaytest = null;
		onSave = null;
		onZoomIn = null;
		onZoomOut = null;
		onExit = null;
		for (button in buttons)
			button.destroy();
		buttons = [];
		super.destroy();
	}
}

class EditorBarButton
{
	public var background:FlxSprite;
	public var label:FlxText;

	static inline var BASE_COLOR:Int = 0xE01B1B2E;
	static inline var HOVER_COLOR:Int = 0xE03A3A66;
	static inline var PRESS_COLOR:Int = 0xE0F9CF51;

	public function new(text:String, x:Float, y:Float, width:Int, height:Int)
	{
		background = new FlxSprite(x, y).makeGraphic(width, height, BASE_COLOR);
		background.scrollFactor.set();
		label = new FlxText(x, y + 9, width, text, 13);
		label.setFormat(Paths.font('vcr.ttf'), 13, FlxColor.WHITE, CENTER);
		label.scrollFactor.set();
	}

	public function contains(x:Float, y:Float):Bool
	{
		return x >= background.x && x <= background.x + background.width && y >= background.y && y <= background.y + background.height;
	}

	public function flash():Void
	{
		background.color = PRESS_COLOR;
		background.alpha = 0.85;
		background.scale.set(0.97, 0.97);
	}

	public function reset():Void
	{
		background.color = BASE_COLOR;
		background.alpha = 1;
		background.scale.set(1, 1);
	}

	public function destroy():Void
	{
		background.destroy();
		label.destroy();
	}
}
