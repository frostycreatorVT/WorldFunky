package states;

import flixel.FlxObject;
import flixel.addons.transition.FlxTransitionableState;
import flixel.effects.FlxFlicker;
import lime.app.Application;
import states.editors.MasterEditorMenu;
import options.OptionsState;

class MainMenuState extends MusicBeatState
{
	public static var psychEngineVersion:String = '0.7.3'; // This is also used for Discord RPC
	public static var curSelected:Int = 0;

	var menuItems:FlxTypedGroup<FlxSprite>;

	static inline var SUPPORT_URL:String = 'https://ko-fi.com/frostycreationvt';

	var optionShit:Array<String> = [
		'story_mode',
		'freeplay',
		'gamebanana',
		#if MODS_ALLOWED 'mods', #end
		#if ACHIEVEMENTS_ALLOWED 'awards', #end
		'credits',
		'support',
		'options'
	];

	var magenta:FlxSprite;
	var camFollow:FlxObject;
	var menuGlows:FlxTypedGroup<FlxSprite>;
	var menuLabels:Array<FlxText> = [];
	var menuBaseScale:Array<Float> = [];
	var menuCustom:Array<Bool> = [];

	override function create()
	{
		#if MODS_ALLOWED
		Mods.pushGlobalMods();
		#end
		Mods.loadTopMod();

		#if DISCORD_ALLOWED
		// Updating Discord Rich Presence
		DiscordClient.changePresence("In the Menus", null);
		#end

		transIn = FlxTransitionableState.defaultTransIn;
		transOut = FlxTransitionableState.defaultTransOut;

		persistentUpdate = persistentDraw = true;

		var yScroll:Float = Math.max(0.25 - (0.05 * (optionShit.length - 4)), 0.1);
		var bg:FlxSprite = new FlxSprite(-80).loadGraphic(Paths.image('menuBG'));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		bg.scrollFactor.set(0, yScroll);
		bg.setGraphicSize(Std.int(bg.width * 1.175));
		bg.updateHitbox();
		bg.screenCenter();
		add(bg);

		camFollow = new FlxObject(0, 0, 1, 1);
		add(camFollow);

		magenta = new FlxSprite(-80).loadGraphic(Paths.image('menuDesat'));
		magenta.antialiasing = ClientPrefs.data.antialiasing;
		magenta.scrollFactor.set(0, yScroll);
		magenta.setGraphicSize(Std.int(magenta.width * 1.175));
		magenta.updateHitbox();
		magenta.screenCenter();
		magenta.visible = false;
		magenta.color = 0xFFfd719b;
		add(magenta);

		menuGlows = new FlxTypedGroup<FlxSprite>();
		add(menuGlows);
		menuItems = new FlxTypedGroup<FlxSprite>();
		add(menuItems);

		// Fit every menu entry inside 1280x720, including the custom Ko-fi and
		// GameBanana panels. The version labels live below the last slot.
		var menuCount:Int = optionShit.length > 0 ? optionShit.length : 1;
		var spacing:Float = Math.min(112, (FlxG.height - 128) / menuCount);
		var startY:Float = (FlxG.height - spacing * menuCount) * 0.5 + 4;
		var panelHeight:Float = Math.max(52, spacing - 8);
		var maxItemHeight:Float = Math.max(44, spacing - 6);
		var menuScroll:Float = 0.08;

		for (i in 0...optionShit.length)
		{
			var slotY:Float = startY + i * spacing;
			var isSupport:Bool = optionShit[i] == 'support';
			var isCustom:Bool = optionShit[i] == 'gamebanana' || isSupport;

			var menuItem:FlxSprite = new FlxSprite(0, slotY);
			menuItem.antialiasing = ClientPrefs.data.antialiasing;
			menuItem.scrollFactor.set(0, menuScroll);
			menuLabels.push(null);
			menuCustom.push(isCustom);

			if (isCustom)
			{
				menuItem.makeGraphic(470, Std.int(panelHeight), isSupport ? 0xFF713257 : 0xFF3C3C64);
				menuItem.updateHitbox();
				menuItem.screenCenter(X);
				menuItem.y = slotY + (spacing - menuItem.height) * 0.5;
				menuItems.add(menuItem);
				menuBaseScale.push(1);

				var labelText:String = isSupport ? '♥ Support Me!  /  Ko-fi' : 'GAMEBANANA';
				var labelColor:FlxColor = isSupport ? 0xFFFF9BC6 : FlxColor.WHITE;
				var labelSize:Int = Std.int(Math.min(30, panelHeight * 0.44));
				var panelLabel:FlxText = new FlxText(0, menuItem.y + (menuItem.height - labelSize) * 0.5, 0, labelText, labelSize);
				panelLabel.setFormat(Paths.font('vcr.ttf'), labelSize, labelColor, CENTER);
				panelLabel.scrollFactor.set(0, menuScroll);
				panelLabel.screenCenter(X);
				menuLabels[i] = panelLabel;
				add(panelLabel);
			}
			else
			{
				menuItem.frames = Paths.getSparrowAtlas('mainmenu/menu_' + optionShit[i]);
				menuItem.animation.addByPrefix('idle', optionShit[i] + " basic", 24);
				menuItem.animation.addByPrefix('selected', optionShit[i] + " white", 24);
				menuItem.animation.play('idle');
				menuItem.updateHitbox();

				var fit:Float = Math.min(1, maxItemHeight / Math.max(1, menuItem.height));
				fit = Math.min(fit, 980 / Math.max(1, menuItem.width));
				menuItem.setGraphicSize(Std.int(menuItem.width * fit), Std.int(menuItem.height * fit));
				menuItem.updateHitbox();
				menuItem.screenCenter(X);
				menuItem.y = slotY + (spacing - menuItem.height) * 0.5;
				menuItems.add(menuItem);
				menuBaseScale.push(fit);
			}

			var glowWidth:Float = Math.min(560, menuItem.width + 40);
			var glowHeight:Float = menuItem.height + 14;
			var glow:FlxSprite = new FlxSprite(menuItem.x - (glowWidth - menuItem.width) * 0.5, menuItem.y - 7)
				.makeGraphic(Std.int(glowWidth), Std.int(glowHeight), 0xFF7DEBFF);
			glow.scrollFactor.set(0, menuScroll);
			glow.alpha = 0;
			glow.blend = openfl.display.BlendMode.ADD;
			menuGlows.add(glow);
		}

		var psychVer:FlxText = new FlxText(12, FlxG.height - 44, 0, "World Funky Engine v" + psychEngineVersion, 12);
		psychVer.scrollFactor.set();
		psychVer.setFormat("VCR OSD Mono", 16, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(psychVer);
		var fnfVer:FlxText = new FlxText(12, FlxG.height - 24, 0, "Friday Night Funkin' v" + Application.current.meta.get('version'), 12);
		fnfVer.scrollFactor.set();
		fnfVer.setFormat("VCR OSD Mono", 16, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(fnfVer);
		changeItem();

		#if ACHIEVEMENTS_ALLOWED
		// Unlocks "Freaky on a Friday Night" achievement if it's a Friday and between 18:00 PM and 23:59 PM
		var leDate = Date.now();
		if (leDate.getDay() == 5 && leDate.getHours() >= 18)
			Achievements.unlock('friday_night_play');

		#if MODS_ALLOWED
		Achievements.reloadList();
		#end
		#end

		var pads:mobile.AdaptiveControls = mobile.AdaptiveControls.attach(FlxG.camera, false);
		var acceptCurrent = function()
		{
			if (selectedSomethin)
				return;
			FlxG.sound.play(Paths.sound('confirmMenu'));
			if (optionShit[curSelected] == 'support')
				FlxG.openURL(SUPPORT_URL);
			else
			{
				selectedSomethin = true;
				openSelected();
			}
		};
		pads.onAccept = acceptCurrent;
		pads.onBack = function()
		{
			if (selectedSomethin)
				return;
			selectedSomethin = true;
			FlxG.sound.play(Paths.sound('cancelMenu'));
			MusicBeatState.switchState(new TitleState());
		};
		pads.onScroll = function(direction:Int)
		{
			if (selectedSomethin)
				return;
			changeItem(direction);
		};
		pads.onTap = function(_x:Float, y:Float)
		{
			if (selectedSomethin)
				return;
			var index:Int = Std.int((y - startY) / spacing);
			if (index < 0 || index >= optionShit.length)
				return;
			if (index == curSelected)
				acceptCurrent();
			else
			{
				curSelected = index;
				changeItem(0);
			}
		};

		super.create();

		FlxG.camera.follow(camFollow, null, 9);
	}

	var selectedSomethin:Bool = false;

	override function update(elapsed:Float)
	{
		if (FlxG.sound.music != null && FlxG.sound.music.volume < 0.8)
		{
			FlxG.sound.music.volume += 0.5 * elapsed;
			if (FreeplayState.vocals != null)
				FreeplayState.vocals.volume += 0.5 * elapsed;
		}

		if (!selectedSomethin)
		{
			if (controls.UI_UP_P)
				changeItem(-1);

			if (controls.UI_DOWN_P)
				changeItem(1);

			if (controls.BACK)
			{
				selectedSomethin = true;
				FlxG.sound.play(Paths.sound('cancelMenu'));
				MusicBeatState.switchState(new TitleState());
			}

			if (controls.ACCEPT)
			{
				FlxG.sound.play(Paths.sound('confirmMenu'));
				if (optionShit[curSelected] == 'support')
				{
					FlxG.openURL(SUPPORT_URL);
				}
				else
				{
					selectedSomethin = true;

					if (ClientPrefs.data.flashing)
						FlxFlicker.flicker(magenta, 1.1, 0.15, false);

					FlxFlicker.flicker(menuItems.members[curSelected], 1, 0.06, false, false, function(flick:FlxFlicker)
					{
						openSelected();
					});

					for (i in 0...menuItems.members.length)
					{
						if (i == curSelected)
							continue;
						FlxTween.tween(menuItems.members[i], {alpha: 0}, 0.4, {
							ease: FlxEase.quadOut,
							onComplete: function(twn:FlxTween)
							{
								menuItems.members[i].kill();
							}
						});
					}
				}
			}
			#if desktop
			if (controls.justPressed('debug_1'))
			{
				selectedSomethin = true;
				MusicBeatState.switchState(new MasterEditorMenu());
			}
			#end
		}

		if (menuGlows != null)
		{
			var lerpVal:Float = Math.min(1, elapsed * 11);
			for (i in 0...menuItems.members.length)
			{
				var item:FlxSprite = menuItems.members[i];
				var glow:FlxSprite = menuGlows.members[i];
				if (item == null || glow == null) continue;

				var hovered:Bool = FlxG.mouse.x >= item.x - 30 && FlxG.mouse.x <= item.x + item.width + 30
					&& FlxG.mouse.y >= item.y - 12 && FlxG.mouse.y <= item.y + item.height + 12;
				var selected:Bool = i == curSelected;
				var targetAlpha:Float = selected ? 0.52 : 0;
				if (hovered) targetAlpha += 0.26;
				var targetScale:Float = selected ? 1.05 : (hovered ? 1.025 : 1);

				glow.alpha = FlxMath.lerp(glow.alpha, targetAlpha, lerpVal);
				glow.scale.x = FlxMath.lerp(glow.scale.x, targetScale, lerpVal);
				glow.scale.y = FlxMath.lerp(glow.scale.y, targetScale, lerpVal);

				if (menuLabels[i] != null)
				{
					menuLabels[i].scale.x = FlxMath.lerp(menuLabels[i].scale.x, targetScale, lerpVal);
					menuLabels[i].scale.y = FlxMath.lerp(menuLabels[i].scale.y, targetScale, lerpVal);
				}
			}
		}

		super.update(elapsed);
	}

	function openSelected():Void
	{
		switch (optionShit[curSelected])
		{
			case 'story_mode':
				MusicBeatState.switchState(new StoryMenuState());
			case 'freeplay':
				MusicBeatState.switchState(new FreeplayState());
			case 'gamebanana':
				MusicBeatState.switchState(new GameBananaBrowserState());

			#if MODS_ALLOWED
			case 'mods':
				MusicBeatState.switchState(new ModsMenuState());
			#end

			#if ACHIEVEMENTS_ALLOWED
			case 'awards':
				MusicBeatState.switchState(new AchievementsMenuState());
			#end

			case 'credits':
				MusicBeatState.switchState(new CreditsState());
			case 'support':
				FlxG.openURL(SUPPORT_URL);
			case 'options':
				MusicBeatState.switchState(new OptionsState());
				OptionsState.onPlayState = false;
				if (PlayState.SONG != null)
				{
					PlayState.SONG.arrowSkin = null;
					PlayState.SONG.splashSkin = null;
					PlayState.stageUI = 'normal';
				}
		}
	}

	function changeItem(huh:Int = 0)
	{
		FlxG.sound.play(Paths.sound('scrollMenu'));

		var previous:FlxSprite = menuItems.members[curSelected];
		if (previous != null)
		{
			if (!menuCustom[curSelected])
				previous.animation.play('idle');
			previous.updateHitbox();
			previous.screenCenter(X);
			FlxTween.tween(previous.scale, {x: menuBaseScale[curSelected], y: menuBaseScale[curSelected]}, 0.16, {ease: FlxEase.quadOut});
		}

		curSelected += huh;

		if (curSelected >= menuItems.length)
			curSelected = 0;
		if (curSelected < 0)
			curSelected = menuItems.length - 1;

		var selectedItem:FlxSprite = menuItems.members[curSelected];
		if (!menuCustom[curSelected])
			selectedItem.animation.play('selected');
		selectedItem.updateHitbox();
		selectedItem.screenCenter(X);
		var base:Float = menuBaseScale[curSelected];
		FlxTween.tween(selectedItem.scale, {x: base * 1.045, y: base * 1.045}, 0.22, {ease: FlxEase.backOut});
		if (menuGlows.members[curSelected] != null)
			FlxTween.tween(menuGlows.members[curSelected], {alpha: 0.62}, 0.2, {ease: FlxEase.quadOut});

		camFollow.setPosition(selectedItem.getGraphicMidpoint().x,
			selectedItem.getGraphicMidpoint().y - (menuItems.length > 4 ? menuItems.length * 8 : 0));
	}
}
