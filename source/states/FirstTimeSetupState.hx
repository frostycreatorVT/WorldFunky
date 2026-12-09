package states;

import flixel.FlxG;
import flixel.input.keyboard.FlxKey;
import flixel.text.FlxText;
import flixel.util.FlxColor;

/**
 * Friendly first-launch wizard. No code editing required: pick a keybind
 * preset, then tap SPACE with four metronome beats to calibrate note offset.
 */
class FirstTimeSetupState extends MusicBeatState
{
	var title:FlxText;
	var body:FlxText;
	var status:FlxText;

	var presetNames:Array<String> = ['DFJK', 'WASD', 'Arrows'];
	var presetIndex:Int = 0;

	var calibrating:Bool = false;
	var finished:Bool = false;
	var tapIndex:Int = 0;
	var startTime:Int = 0;
	var offsets:Array<Int> = [];
	var lastFeedback:String = '';

	static function safeFont():String
	{
		var font:String = Paths.font('vcr.ttf');
		return font != null && font.length > 0 ? font : null; // null = FlxText default
	}

	function safeSound(key:String):Void
	{
		var sound = Paths.sound(key);
		if (sound != null)
			FlxG.sound.play(sound);
	}

	override function create()
	{
		// The setup wizard is reached directly from a cold boot.
		ClientPrefs.ensureLoaded();
		FlxG.mouse.visible = false;
		var bg:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, 0xFF100A26);
		bg.scrollFactor.set();
		add(bg);

		title = new FlxText(0, 70, FlxG.width, 'WELCOME TO WORLD FUNKY', 64);
		title.setFormat(safeFont(), 64, 0x9BEBFF, CENTER, FlxTextBorderStyle.OUTLINE, 0xFF201050);
		title.borderSize = 6;
		add(title);

		body = new FlxText(0, 180, FlxG.width, '', 28);
		body.setFormat(safeFont(), 28, FlxColor.WHITE, CENTER);
		add(body);

		status = new FlxText(0, FlxG.height - 120, FlxG.width, '', 20);
		status.setFormat(safeFont(), 20, 0xFFFFCC66, CENTER);
		add(status);

		// Save a sane default immediately, then let the player switch presets.
		applyPreset(presetIndex);
		ClientPrefs.data.setupComplete = true; // Marked as seen; saved after the wizard finishes.
		refreshText();
		super.create();
	}

	function refreshText():Void
	{
		if (calibrating)
		{
			body.text = '4-BEAT AUDIO CALIBRATION\n\nTap SPACE exactly with each metronome click.\n'
				+ 'Clicks heard: $tapIndex / 4\n$lastFeedback';
		}
		else
		{
			body.text = 'STEP 1 — CHOOSE YOUR KEYBIND PRESET\n\n'
				+ '  <  ' + presetNames[presetIndex] + '  >\n\n'
				+ 'DFJK   — D F J K\nWASD   — W A S D\nArrows — Arrow keys\n\n'
				+ 'TOUCH CONTROLS: ' + (ClientPrefs.data.touchControls ? 'ON' : 'OFF');
		}
		status.text = calibrating
			? 'Tap SPACE with each click. ESC skips calibration.'
			: 'LEFT / RIGHT: choose    ENTER or SPACE: start    C: calibrate    T: touch controls    ESC: skip';
	}

	override function update(elapsed:Float)
	{
		if (finished)
		{
			super.update(elapsed);
			return;
		}

		if (FlxG.keys.justPressed.LEFT)
		{
			presetIndex--;
			if (presetIndex < 0) presetIndex = presetNames.length - 1;
			applyPreset(presetIndex);
			safeSound('scrollMenu');
			refreshText();
		}
		if (FlxG.keys.justPressed.RIGHT)
		{
			presetIndex++;
			if (presetIndex >= presetNames.length) presetIndex = 0;
			applyPreset(presetIndex);
			safeSound('scrollMenu');
			refreshText();
		}

		if (!calibrating && (FlxG.keys.justPressed.ENTER || FlxG.keys.justPressed.SPACE))
			finishSetup();

		if (!calibrating && FlxG.keys.justPressed.C)
			startCalibration();

		if (!calibrating && FlxG.keys.justPressed.T)
		{
			ClientPrefs.data.touchControls = !ClientPrefs.data.touchControls;
			ClientPrefs.saveSettings();
			safeSound('scrollMenu');
			refreshText();
		}

		if (calibrating && FlxG.keys.justPressed.SPACE)
			registerTap();

		if (FlxG.keys.justPressed.ESCAPE || FlxG.keys.justPressed.BACKSPACE)
			finishSetup();

		super.update(elapsed);
	}

	function applyPreset(index:Int):Void
	{
		switch (index)
		{
			case 0: // DFJK
				setNotes(FlxKey.F, FlxKey.D, FlxKey.J, FlxKey.K);
			case 1: // WASD
				setNotes(FlxKey.W, FlxKey.A, FlxKey.S, FlxKey.D);
			case 2: // Arrows
				setNotes(FlxKey.UP, FlxKey.LEFT, FlxKey.DOWN, FlxKey.RIGHT);
		}
		if (Controls.instance != null)
			Controls.instance.keyboardBinds = ClientPrefs.keyBinds;
		ClientPrefs.saveSettings();
	}

	function setNotes(up:FlxKey, left:FlxKey, down:FlxKey, right:FlxKey):Void
	{
		ClientPrefs.keyBinds.set('note_up', [up]);
		ClientPrefs.keyBinds.set('note_left', [left]);
		ClientPrefs.keyBinds.set('note_down', [down]);
		ClientPrefs.keyBinds.set('note_right', [right]);
		ClientPrefs.keyBinds.set('ui_up', [up]);
		ClientPrefs.keyBinds.set('ui_left', [left]);
		ClientPrefs.keyBinds.set('ui_down', [down]);
		ClientPrefs.keyBinds.set('ui_right', [right]);
	}

	function startCalibration():Void
	{
		calibrating = true;
		tapIndex = 0;
		offsets = [];
		lastFeedback = 'Get ready...';
		startTime = Std.int(Date.now().getTime());
		refreshText();

		for (i in 0...4)
		{
			new FlxTimer().start(0.5 + (i * 0.5), function(_:FlxTimer)
			{
				safeSound('Metronome_Tick');
			});
		}
		new FlxTimer().start(3.2, function(_:FlxTimer)
		{
			if (calibrating)
				finishCalibration();
		});
	}

	function registerTap():Void
	{
		if (tapIndex >= 4)
			return;
		var expected:Int = startTime + Std.int((tapIndex + 1) * 500);
		var delta:Int = Std.int(Date.now().getTime()) - expected;
		if (Math.abs(delta) < 300)
		{
			offsets.push(delta);
			lastFeedback = delta > 0 ? 'A little late: $delta ms' : 'A little early: $delta ms';
		}
		else
			lastFeedback = 'Listen for the click and tap again.';
		tapIndex++;
		refreshText();
		if (tapIndex >= 4)
			finishCalibration();
	}

	function finishCalibration():Void
	{
		if (offsets.length > 0)
		{
			var total:Int = 0;
			for (offset in offsets)
				total += offset;
			ClientPrefs.data.noteOffset = Std.int(total / offsets.length);
		}
		else
			ClientPrefs.data.noteOffset = 0;
		finishSetup();
	}

	function finishSetup():Void
	{
		if (finished)
			return;
		finished = true;
		ClientPrefs.data.setupComplete = true;
		ClientPrefs.saveSettings();
		safeSound('confirmMenu');
		FlxG.camera.fade(FlxColor.BLACK, 0.7, false, function()
		{
			MusicBeatState.switchState(new TitleState());
		});
	}
}
