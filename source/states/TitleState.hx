package states;

import backend.WeekData;
import backend.Highscore;

import flixel.input.keyboard.FlxKey;
import flixel.addons.transition.FlxTransitionableState;
import flixel.graphics.frames.FlxAtlasFrames;
import flixel.graphics.frames.FlxFrame;
import flixel.group.FlxGroup;
import flixel.input.gamepad.FlxGamepad;
import flixel.text.FlxText;
import haxe.Json;

import openfl.Assets;
import openfl.display.Bitmap;
import openfl.display.BitmapData;

import shaders.ColorSwap;

import states.StoryMenuState;
import states.OutdatedState;
import states.MainMenuState;

typedef TitleData =
{
	titlex:Float,
	titley:Float,
	startx:Float,
	starty:Float,
	gfx:Float,
	gfy:Float,
	backgroundSprite:String,
	bpm:Float
}

class TitleState extends MusicBeatState
{
	public static var muteKeys:Array<FlxKey> = [FlxKey.ZERO];
	public static var volumeDownKeys:Array<FlxKey> = [FlxKey.NUMPADMINUS, FlxKey.MINUS];
	public static var volumeUpKeys:Array<FlxKey> = [FlxKey.NUMPADPLUS, FlxKey.PLUS];

	public static var initialized:Bool = false;

	var blackScreen:FlxSprite;
	var credGroup:FlxGroup;
	var credTextShit:Alphabet;
	var textGroup:FlxGroup;
	var ngSpr:FlxSprite;

	// World Funky title-screen polish: layered parallax, glow particles and logo.
	var wfLayers:Array<FlxSprite> = [];
	var wfParticles:Array<FlxSprite> = [];
	var wfGlow:FlxText;
	var wfLogo:FlxText;
	var wfBeatPulse:Float = 0;
	
	var titleTextColors:Array<FlxColor> = [0xFF33FFFF, 0xFF3333CC];
	var titleTextAlphas:Array<Float> = [1, .64];

	var curWacky:Array<String> = [];

	var wackyImage:FlxSprite;

	#if TITLE_SCREEN_EASTER_EGG
	var easterEggKeys:Array<String> = [
		'SHADOW', 'RIVER', 'BBPANZU'
	];
	var allowedKeys:String = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
	var easterEggKeysBuffer:String = '';
	#end

	var mustUpdate:Bool = false;
	var touchEnter:Bool = false;

	var titleJSON:TitleData;

	public static var updateVersion:String = '';

	override public function create():Void
	{
		// Preferences must exist before ANY title-screen logic touches them.
		ClientPrefs.ensureLoaded();
		ClientPrefs.applyFramerate();
		var saveData:Dynamic = FlxG.save.data; // may be null if storage is unavailable
		Paths.clearStoredMemory();

		#if LUA_ALLOWED
		Mods.pushGlobalMods();
		#end
		Mods.loadTopMod();

		FlxG.fixedTimestep = false;
		FlxG.game.focusLostFramerate = 60;
		FlxG.keys.preventDefaultKeys = [TAB];

		curWacky = FlxG.random.getObject(getIntroTextShit());

		super.create();

		if (!ClientPrefs.data.setupComplete)
		{
			FlxTransitionableState.skipNextTransOut = true;
			FlxTransitionableState.skipNextTransIn = true;
			MusicBeatState.switchState(new FirstTimeSetupState());
			return;
		}

		core.SafeMode.init();
		core.PerformanceScaler.init();
		core.EditorPluginManager.init();

		#if CHECK_FOR_UPDATES
		if(ClientPrefs.data.checkForUpdates && !closedState) {
			trace('checking for update');
			var http = new haxe.Http("https://raw.githubusercontent.com/ShadowMario/FNF-PsychEngine/main/gitVersion.txt");

			http.onData = function (data:String)
			{
				updateVersion = data.split('\n')[0].trim();
				var curVersion:String = MainMenuState.psychEngineVersion.trim();
				trace('version online: ' + updateVersion + ', your version: ' + curVersion);
				if(updateVersion != curVersion) {
					trace('versions arent matching!');
					mustUpdate = true;
				}
			}

			http.onError = function (error) {
				trace('error: $error');
			}

			http.request();
		}
		#end

		Highscore.load();

		// Title layout is optional: a missing or damaged file must not stop boot.
		titleJSON = {
			titlex: 0, titley: 0, startx: 0, starty: 0,
			gfx: 400, gfy: 130, backgroundSprite: '', bpm: 100
		};
		try
		{
			var rawTitle:String = Paths.getTextFromFile('images/gfDanceTitle.json');
			if (rawTitle != null && rawTitle.trim().length > 0)
			{
				var parsed:Dynamic = tjson.TJSON.parse(rawTitle);
				if (parsed != null)
				{
					var number = function(field:String, fallback:Float):Float
					{
						if (!Reflect.hasField(parsed, field))
							return fallback;
						var value:Dynamic = Reflect.field(parsed, field);
						if (value == null)
							return fallback;
						var parsedNumber:Float = Std.parseFloat(Std.string(value));
						return Math.isNaN(parsedNumber) ? fallback : parsedNumber;
					};

					titleJSON.titlex = number('titlex', titleJSON.titlex);
					titleJSON.titley = number('titley', titleJSON.titley);
					titleJSON.startx = number('startx', titleJSON.startx);
					titleJSON.starty = number('starty', titleJSON.starty);
					titleJSON.gfx = number('gfx', titleJSON.gfx);
					titleJSON.gfy = number('gfy', titleJSON.gfy);
					titleJSON.bpm = number('bpm', titleJSON.bpm);
					if (titleJSON.bpm <= 0)
						titleJSON.bpm = 100;

					if (Reflect.hasField(parsed, 'backgroundSprite'))
					{
						var sprite:Dynamic = Reflect.field(parsed, 'backgroundSprite');
						if (sprite != null)
							titleJSON.backgroundSprite = Std.string(sprite);
					}
				}
			}
		}
		catch (e:Dynamic)
		{
			trace('Using default title layout: $e');
		}

		#if TITLE_SCREEN_EASTER_EGG
		if (saveData != null)
		{
			if (saveData.psychDevsEasterEgg == null) saveData.psychDevsEasterEgg = ''; //Crash prevention
			switch(Std.string(saveData.psychDevsEasterEgg).toUpperCase())
			{
				case 'SHADOW':
					titleJSON.gfx += 210;
					titleJSON.gfy += 40;
				case 'RIVER':
					titleJSON.gfx += 180;
					titleJSON.gfy += 40;
				case 'BBPANZU':
					titleJSON.gfx += 45;
					titleJSON.gfy += 100;
			}
		}
		#end

		if(!initialized)
		{
			if(saveData != null && saveData.fullscreen)
			{
				FlxG.fullscreen = saveData.fullscreen;
				//trace('LOADED FULLSCREEN SETTING!!');
			}
			persistentUpdate = true;
			persistentDraw = true;
		}

		if (saveData != null && saveData.weekCompleted != null)
		{
			StoryMenuState.weekCompleted = saveData.weekCompleted;
		}

		FlxG.mouse.visible = false;
		#if FREEPLAY
		MusicBeatState.switchState(new FreeplayState());
		#elseif CHARTING
		MusicBeatState.switchState(new ChartingState());
		#else
		if((saveData == null || saveData.flashing == null) && !FlashingState.leftState) {
			FlxTransitionableState.skipNextTransIn = true;
			FlxTransitionableState.skipNextTransOut = true;
			MusicBeatState.switchState(new FlashingState());
		} else {
			if (initialized)
				startIntro();
			else
			{
				new FlxTimer().start(1, function(tmr:FlxTimer)
				{
					startIntro();
				});
			}
		}
		#end
	}

	var logoBl:FlxSprite;
	var gfDance:FlxSprite;
	var danceLeft:Bool = false;
	var titleText:FlxSprite;
	var swagShader:ColorSwap = null;

	function startIntro()
	{
		if (!initialized)
		{
			if(FlxG.sound.music == null) {
				safeMusic('freakyMenu', 0);
			}
		}

		Conductor.bpm = titleJSON.bpm;
		persistentUpdate = true;

		var bg:FlxSprite = new FlxSprite();
		bg.antialiasing = ClientPrefs.data.antialiasing;

		if (titleJSON.backgroundSprite != null && titleJSON.backgroundSprite.length > 0 && titleJSON.backgroundSprite != "none"){
			safeImage(bg, titleJSON.backgroundSprite, FlxG.width, FlxG.height, FlxColor.BLACK);
		}else{
			bg.makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
		}

		// bg.setGraphicSize(Std.int(bg.width * 0.6));
		// bg.updateHitbox();
		add(bg);
		buildTitleAtmosphere();

		logoBl = new FlxSprite(titleJSON.titlex, titleJSON.titley);
		var logoFrames = Paths.getSparrowAtlas('logoBumpin');
		logoBl.antialiasing = ClientPrefs.data.antialiasing;
		if (logoFrames != null)
		{
			logoBl.frames = logoFrames;
			logoBl.animation.addByPrefix('bump', 'logo bumpin', 24, false);
			logoBl.animation.play('bump');
		}
		else
			logoBl.makeGraphic(520, 160, FlxColor.TRANSPARENT);
		logoBl.updateHitbox();
		// logoBl.screenCenter();
		// logoBl.color = FlxColor.BLACK;
		buildWorldFunkyLogo();

		if(ClientPrefs.data.shaders) swagShader = new ColorSwap();
		gfDance = new FlxSprite(titleJSON.gfx, titleJSON.gfy);
		gfDance.antialiasing = ClientPrefs.data.antialiasing;

		var easterEgg:String = getSaveString('psychDevsEasterEgg');

		switch(easterEgg.toUpperCase())
		{
			// IGNORE THESE, GO DOWN A BIT
			#if TITLE_SCREEN_EASTER_EGG
			case 'SHADOW':
				var shadowFrames = Paths.getSparrowAtlas('ShadowBump');
				if (shadowFrames != null)
				{
					gfDance.frames = shadowFrames;
					gfDance.animation.addByPrefix('danceLeft', 'Shadow Title Bump', 24);
					gfDance.animation.addByPrefix('danceRight', 'Shadow Title Bump', 24);
				}
				else gfDance.makeGraphic(150, 200, FlxColor.TRANSPARENT);
			case 'RIVER':
				var riverFrames = Paths.getSparrowAtlas('RiverBump');
				if (riverFrames != null)
				{
					gfDance.frames = riverFrames;
					gfDance.animation.addByIndices('danceLeft', 'River Title Bump', [15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29], "", 24, false);
					gfDance.animation.addByIndices('danceRight', 'River Title Bump', [29, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14], "", 24, false);
				}
				else gfDance.makeGraphic(150, 200, FlxColor.TRANSPARENT);
			case 'BBPANZU':
				var bbFrames = Paths.getSparrowAtlas('BBBump');
				if (bbFrames != null)
				{
					gfDance.frames = bbFrames;
					gfDance.animation.addByIndices('danceLeft', 'BB Title Bump', [14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27], "", 24, false);
					gfDance.animation.addByIndices('danceRight', 'BB Title Bump', [27, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13], "", 24, false);
				}
				else gfDance.makeGraphic(150, 200, FlxColor.TRANSPARENT);
			#end

			default:
				var danceFrames = Paths.getSparrowAtlas('gfDanceTitle');
				if (danceFrames != null)
				{
					gfDance.frames = danceFrames;
					gfDance.animation.addByIndices('danceLeft', 'gfDance', [30, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14], "", 24, false);
					gfDance.animation.addByIndices('danceRight', 'gfDance', [15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29], "", 24, false);
				}
				else
					gfDance.makeGraphic(150, 200, FlxColor.TRANSPARENT);
		}

		add(gfDance);
		add(logoBl);
		if(swagShader != null)
		{
			gfDance.shader = swagShader.shader;
			logoBl.shader = swagShader.shader;
		}

		titleText = new FlxSprite(titleJSON.startx, titleJSON.starty);
		var titleFrames = Paths.getSparrowAtlas('titleEnter');
		if (titleFrames == null)
		{
			// Text-only fallback: no atlas, no crash, still playable.
			newTitle = false;
			titleText.makeGraphic(420, 90, FlxColor.TRANSPARENT);
		}
		else
		{
			titleText.frames = titleFrames;
			var animFrames:Array<FlxFrame> = [];
			@:privateAccess {
				titleText.animation.findByPrefix(animFrames, "ENTER IDLE");
				titleText.animation.findByPrefix(animFrames, "ENTER FREEZE");
			}

			if (animFrames.length > 0) {
				newTitle = true;

				titleText.animation.addByPrefix('idle', "ENTER IDLE", 24);
				titleText.animation.addByPrefix('press', ClientPrefs.data.flashing ? "ENTER PRESSED" : "ENTER FREEZE", 24);
			}
			else {
				newTitle = false;

				titleText.animation.addByPrefix('idle', "Press Enter to Begin", 24);
				titleText.animation.addByPrefix('press', "ENTER PRESSED", 24);
			}

			titleText.animation.play('idle');
		}
		titleText.updateHitbox();
		// titleText.screenCenter(X);
		add(titleText);

		var logo:FlxSprite = new FlxSprite();
		safeImage(logo, 'logo', 400, 160, FlxColor.TRANSPARENT);
		logo.antialiasing = ClientPrefs.data.antialiasing;
		logo.screenCenter();
		// add(logo);

		// FlxTween.tween(logoBl, {y: logoBl.y + 50}, 0.6, {ease: FlxEase.quadInOut, type: PINGPONG});
		// FlxTween.tween(logo, {y: logoBl.y + 50}, 0.6, {ease: FlxEase.quadInOut, type: PINGPONG, startDelay: 0.1});

		credGroup = new FlxGroup();
		add(credGroup);
		textGroup = new FlxGroup();

		blackScreen = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
		credGroup.add(blackScreen);

		credTextShit = new Alphabet(0, 0, "", true);
		credTextShit.screenCenter();

		// credTextShit.alignment = CENTER;

		credTextShit.visible = false;

		ngSpr = new FlxSprite(0, FlxG.height * 0.52);
		safeImage(ngSpr, 'newgrounds_logo', 200, 60, FlxColor.TRANSPARENT);
		add(ngSpr);
		ngSpr.visible = false;
		ngSpr.setGraphicSize(Std.int(ngSpr.width * 0.8));
		ngSpr.updateHitbox();
		ngSpr.screenCenter(X);
		ngSpr.antialiasing = ClientPrefs.data.antialiasing;

		if (initialized)
			skipIntro();
		else
			initialized = true;

		Paths.clearUnusedMemory();
		// credGroup.add(credTextShit);

		var pads:mobile.AdaptiveControls = mobile.AdaptiveControls.attach(FlxG.camera, false);
		pads.onAccept = function() touchEnter = true;
		pads.onTap = function(_x:Float, _y:Float) touchEnter = true;
	}

	function buildTitleAtmosphere():Void
	{
		var layerColors:Array<FlxColor> = [0x110C35, 0x1C124E, 0x28175E];
		for (i in 0...layerColors.length)
		{
			var layer:FlxSprite = new FlxSprite(-160, -80).makeGraphic(FlxG.width + 320, FlxG.height + 160, layerColors[i]);
			layer.alpha = 0.12 + (i * 0.07);
			layer.scrollFactor.set(0.015 * (i + 1), 0.01 * (i + 1));
			layer.antialiasing = ClientPrefs.data.antialiasing;
			wfLayers.push(layer);
			add(layer);
		}

		for (i in 0...60)
		{
			var size:Int = Std.int(FlxG.random.float(2, 5));
			var particle:FlxSprite = new FlxSprite(FlxG.random.float(0, FlxG.width), FlxG.random.float(0, FlxG.height));
			particle.makeGraphic(size, size, FlxG.random.bool(50) ? 0xFF8CEBFF : 0xFFFF8FD2);
			particle.alpha = FlxG.random.float(0.25, 0.85);
			particle.blend = openfl.display.BlendMode.ADD;
			particle.scrollFactor.set(0.035, 0.02);
			particle.velocity.set(FlxG.random.float(-12, 12), -FlxG.random.float(18, 70));
			wfParticles.push(particle);
			add(particle);
		}
	}

	function buildWorldFunkyLogo():Void
	{
		wfGlow = new FlxText(0, 86, 0, 'WORLD FUNKY', 104);
		wfGlow.setFormat(Paths.font('vcr.ttf'), 104, 0x8CEBFF, CENTER, FlxTextBorderStyle.OUTLINE, 0xAA0077FF);
		wfGlow.borderSize = 10;
		wfGlow.screenCenter(X);
		wfGlow.alpha = 0.42;
		wfGlow.blend = openfl.display.BlendMode.ADD;
		wfGlow.antialiasing = ClientPrefs.data.antialiasing;
		add(wfGlow);

		wfLogo = new FlxText(0, 86, 0, 'WORLD FUNKY', 96);
		wfLogo.setFormat(Paths.font('vcr.ttf'), 96, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, 0xFF201050);
		wfLogo.borderSize = 7;
		wfLogo.screenCenter(X);
		wfLogo.antialiasing = ClientPrefs.data.antialiasing;
		add(wfLogo);
	}

	function pulseTitleScreen():Void
	{
		wfBeatPulse = 1;
		FlxTween.cancelTweensOf(FlxG.camera);
		FlxTween.tween(FlxG.camera, {zoom: 1.035}, 0.09, {ease: FlxEase.quadOut, onComplete: function(_:FlxTween)
		{
			FlxTween.tween(FlxG.camera, {zoom: 1}, 0.24, {ease: FlxEase.quadInOut});
		}});

		if (wfLogo != null)
		{
			FlxTween.cancelTweensOf(wfLogo.scale);
			wfLogo.scale.set(1.06, 1.06);
			FlxTween.tween(wfLogo.scale, {x: 1, y: 1}, 0.26, {ease: FlxEase.elasticOut});
		}
	}

	function getIntroTextShit():Array<Array<String>>
	{
		var firstArray:Array<String> = [];
		try
		{
			#if MODS_ALLOWED
			var found:Array<String> = Mods.mergeAllTextsNamed('data/introText.txt', Paths.getSharedPath());
			if (found != null)
				firstArray = found;
			#else
			var fullText:String = Assets.getText(Paths.txt('introText'));
			if (fullText != null)
				firstArray = fullText.split('\n');
			#end
		}
		catch (e:Dynamic)
		{
			trace('Could not read intro text, using fallback: $e');
		}

		if (firstArray.length < 2)
			firstArray = ['World Funky--Created by Frosty', 'Universal FNF Engine--No code required'];
		var swagGoodArray:Array<Array<String>> = [];

		for (i in firstArray)
		{
			var parts:Array<String> = i == null ? [] : i.split('--');
			while (parts.length < 2)
				parts.push('World Funky');
			swagGoodArray.push(parts);
		}

		return swagGoodArray;
	}

	/** Asset lookups can return null in stripped or damaged installs. */
	function safeImage(sprite:FlxSprite, key:String, width:Int, height:Int, color:Int):Void
	{
		var graphic = Paths.image(key);
		if (graphic != null)
			sprite.loadGraphic(graphic);
		else
			sprite.makeGraphic(width, height, color);
	}

	function safeMusic(key:String, volume:Float = 1):Void
	{
		var music = Paths.music(key);
		if (music != null)
			FlxG.sound.playMusic(music, volume);
	}

	function safeSound(key:String, volume:Float = 1):FlxSound
	{
		var sound = Paths.sound(key);
		if (sound == null)
			return null;
		return FlxG.sound.play(sound, volume);
	}

	function getSaveString(field:String):String
	{
		var data:Dynamic = FlxG.save.data;
		if (data == null)
			return '';
		var value:Dynamic = Reflect.field(data, field);
		return value == null ? '' : Std.string(value);
	}

	function setSaveString(field:String, value:String):Void
	{
		var data:Dynamic = FlxG.save.data;
		if (data != null)
			Reflect.setField(data, field, value);
	}

	var transitioning:Bool = false;
	private static var playJingle:Bool = false;
	
	var newTitle:Bool = false;
	var titleTimer:Float = 0;

	override function update(elapsed:Float)
	{
		if (FlxG.sound.music != null)
			Conductor.songPosition = FlxG.sound.music.time;
		// FlxG.watch.addQuick('amp', FlxG.sound.music.amplitude);

		var pressedEnter:Bool = FlxG.keys.justPressed.ENTER || controls.ACCEPT || touchEnter;
		touchEnter = false;

		#if mobile
		for (touch in FlxG.touches.list)
		{
			if (touch.justPressed)
			{
				pressedEnter = true;
			}
		}
		#end

		var gamepad:FlxGamepad = FlxG.gamepads.lastActive;

		if (gamepad != null)
		{
			if (gamepad.justPressed.START)
				pressedEnter = true;

			#if switch
			if (gamepad.justPressed.B)
				pressedEnter = true;
			#end
		}
		
		if (newTitle) {
			titleTimer += FlxMath.bound(elapsed, 0, 1);
			if (titleTimer > 2) titleTimer -= 2;
		}

		// EASTER EGG

		if (initialized && !transitioning && skippedIntro)
		{
			if (newTitle && !pressedEnter)
			{
				var timer:Float = titleTimer;
				if (timer >= 1)
					timer = (-timer) + 2;
				
				timer = FlxEase.quadInOut(timer);
				
				titleText.color = FlxColor.interpolate(titleTextColors[0], titleTextColors[1], timer);
				titleText.alpha = FlxMath.lerp(titleTextAlphas[0], titleTextAlphas[1], timer);
			}
			
			if(pressedEnter)
			{
				titleText.color = FlxColor.WHITE;
				titleText.alpha = 1;
				
				if(titleText != null) titleText.animation.play('press');

				FlxG.camera.flash(ClientPrefs.data.flashing ? FlxColor.WHITE : 0x4CFFFFFF, 1);
				safeSound('confirmMenu', 0.7);

				transitioning = true;
				// FlxG.sound.music.stop();

				new FlxTimer().start(1, function(tmr:FlxTimer)
				{
					if (mustUpdate) {
						MusicBeatState.switchState(new OutdatedState());
					} else {
						MusicBeatState.switchState(new MainMenuState());
					}
					closedState = true;
				});
				// FlxG.sound.play(Paths.music('titleShoot'), 0.7);
			}
			#if TITLE_SCREEN_EASTER_EGG
			else if (FlxG.keys.firstJustPressed() != FlxKey.NONE)
			{
				var keyPressed:FlxKey = FlxG.keys.firstJustPressed();
				var keyName:String = Std.string(keyPressed);
				if(allowedKeys.contains(keyName)) {
					easterEggKeysBuffer += keyName;
					if(easterEggKeysBuffer.length >= 32) easterEggKeysBuffer = easterEggKeysBuffer.substring(1);
					//trace('Test! Allowed Key pressed!!! Buffer: ' + easterEggKeysBuffer);

					for (wordRaw in easterEggKeys)
					{
						var word:String = wordRaw.toUpperCase(); //just for being sure you're doing it right
						if (easterEggKeysBuffer.contains(word))
						{
							//trace('YOOO! ' + word);
							if (getSaveString('psychDevsEasterEgg') == word)
								setSaveString('psychDevsEasterEgg', '');
							else
								setSaveString('psychDevsEasterEgg', word);
							FlxG.save.flush();

							safeSound('ToggleJingle');

							var black:FlxSprite = new FlxSprite(0, 0).makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
							black.alpha = 0;
							add(black);

							FlxTween.tween(black, {alpha: 1}, 1, {onComplete:
								function(twn:FlxTween) {
									FlxTransitionableState.skipNextTransIn = true;
									FlxTransitionableState.skipNextTransOut = true;
									MusicBeatState.switchState(new TitleState());
								}
							});
							if (FlxG.sound.music != null) FlxG.sound.music.fadeOut();
							if(FreeplayState.vocals != null)
							{
								FreeplayState.vocals.fadeOut();
							}
							closedState = true;
							transitioning = true;
							playJingle = true;
							easterEggKeysBuffer = '';
							break;
						}
					}
				}
			}
			#end
		}

		if (initialized && pressedEnter && !skippedIntro)
		{
			skipIntro();
		}

		if(swagShader != null)
		{
			if(controls.UI_LEFT) swagShader.hue -= elapsed * 0.1;
			if(controls.UI_RIGHT) swagShader.hue += elapsed * 0.1;
		}

		for (particle in wfParticles)
		{
			if (particle.y < -12)
			{
				particle.y = FlxG.height + 12;
				particle.x = FlxG.random.float(0, FlxG.width);
				particle.velocity.x = FlxG.random.float(-12, 12);
			}
			if (particle.x < -20) particle.x = FlxG.width + 20;
			else if (particle.x > FlxG.width + 20) particle.x = -20;
		}

		if (wfBeatPulse > 0)
		{
			wfBeatPulse = Math.max(0, wfBeatPulse - elapsed * 3.5);
			if (wfGlow != null) wfGlow.alpha = 0.28 + (wfBeatPulse * 0.32);
		}

		super.update(elapsed);
	}

	function createCoolText(textArray:Array<String>, ?offset:Float = 0)
	{
		for (i in 0...textArray.length)
		{
			var money:Alphabet = new Alphabet(0, 0, textArray[i], true);
			money.screenCenter(X);
			money.y += (i * 60) + 200 + offset;
			if(credGroup != null && textGroup != null) {
				credGroup.add(money);
				textGroup.add(money);
			}
		}
	}

	function addMoreText(text:String, ?offset:Float = 0)
	{
		if(textGroup != null && credGroup != null) {
			var coolText:Alphabet = new Alphabet(0, 0, text, true);
			coolText.screenCenter(X);
			coolText.y += (textGroup.length * 60) + 200 + offset;
			credGroup.add(coolText);
			textGroup.add(coolText);
		}
	}

	function deleteCoolText()
	{
		while (textGroup.members.length > 0)
		{
			credGroup.remove(textGroup.members[0], true);
			textGroup.remove(textGroup.members[0], true);
		}
	}

	private var sickBeats:Int = 0; //Basically curBeat but won't be skipped if you hold the tab or resize the screen
	public static var closedState:Bool = false;
	override function beatHit()
	{
		super.beatHit();

		if(logoBl != null)
			logoBl.animation.play('bump', true);
		pulseTitleScreen();

		if(gfDance != null) {
			danceLeft = !danceLeft;
			if (danceLeft)
				gfDance.animation.play('danceRight');
			else
				gfDance.animation.play('danceLeft');
		}

		if(!closedState) {
			sickBeats++;
			switch (sickBeats)
			{
				case 1:
					//FlxG.sound.music.stop();
					safeMusic('freakyMenu', 0);
					if (FlxG.sound.music != null) FlxG.sound.music.fadeIn(4, 0, 0.7);
				case 2:
					#if PSYCH_WATERMARKS
					createCoolText(['World Funky by'], 40);
					#else
					createCoolText(['ninjamuffin99', 'phantomArcade', 'kawaisprite', 'evilsk8er']);
					#end
				case 4:
					#if PSYCH_WATERMARKS
					addMoreText('FrostyCreatorVT', 40);
					addMoreText('Universal Engine', 40);
					#else
					addMoreText('present');
					#end
				case 5:
					deleteCoolText();
				case 6:
					#if PSYCH_WATERMARKS
					createCoolText(['Built with'], -40);
					#else
					createCoolText(['In association', 'with'], -40);
					#end
				case 8:
					addMoreText('Friday Night Funkin', -40);
					ngSpr.visible = true;
				case 9:
					deleteCoolText();
					ngSpr.visible = false;
				case 10:
					createCoolText([curWacky[0]]);
				case 12:
					addMoreText(curWacky[1]);
				case 13:
					deleteCoolText();
				case 14:
					addMoreText('Friday');
				case 15:
					addMoreText('Night');
				case 16:
					addMoreText('Funkin'); // credTextShit.text += '\nFunkin';

				case 17:
					skipIntro();
			}
		}
	}

	var skippedIntro:Bool = false;
	var increaseVolume:Bool = false;
	function skipIntro():Void
	{
		if (!skippedIntro)
		{
			if (playJingle) //Ignore deez
			{
				var easteregg:String = getSaveString('psychDevsEasterEgg').toUpperCase();

				var sound:FlxSound = null;
				switch(easteregg)
				{
					case 'RIVER':
						sound = safeSound('JingleRiver');
					case 'SHADOW':
						safeSound('JingleShadow');
					case 'BBPANZU':
						sound = safeSound('JingleBB');

					default: //Go back to normal ugly ass boring GF
						remove(ngSpr);
						remove(credGroup);
						FlxG.camera.flash(FlxColor.WHITE, 2);
						skippedIntro = true;
						playJingle = false;

						safeMusic('freakyMenu', 0);
						if (FlxG.sound.music != null) FlxG.sound.music.fadeIn(4, 0, 0.7);
						return;
				}

				transitioning = true;
				if(easteregg == 'SHADOW')
				{
					new FlxTimer().start(3.2, function(tmr:FlxTimer)
					{
						remove(ngSpr);
						remove(credGroup);
						FlxG.camera.flash(FlxColor.WHITE, 0.6);
						transitioning = false;
					});
				}
				else
				{
					remove(ngSpr);
					remove(credGroup);
					FlxG.camera.flash(FlxColor.WHITE, 3);
					if (sound != null)
						sound.onComplete = function() {
							safeMusic('freakyMenu', 0);
							if (FlxG.sound.music != null) FlxG.sound.music.fadeIn(4, 0, 0.7);
							transitioning = false;
						};
					else
					{
						safeMusic('freakyMenu', 0);
						if (FlxG.sound.music != null) FlxG.sound.music.fadeIn(4, 0, 0.7);
						transitioning = false;
					}
				}
				playJingle = false;
			}
			else //Default! Edit this one!!
			{
				remove(ngSpr);
				remove(credGroup);
				FlxG.camera.flash(FlxColor.WHITE, 4);

				var easteregg:String = getSaveString('psychDevsEasterEgg').toUpperCase();
				#if TITLE_SCREEN_EASTER_EGG
				if(easteregg == 'SHADOW')
				{
					if (FlxG.sound.music != null) FlxG.sound.music.fadeOut();
					if(FreeplayState.vocals != null)
					{
						FreeplayState.vocals.fadeOut();
					}
				}
				#end
			}
			skippedIntro = true;
		}
	}
}
