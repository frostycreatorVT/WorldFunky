package states;

import backend.WeekData;
import backend.Highscore;
import backend.Song;
import backend.Song.SwagSong;

import objects.HealthIcon;
import objects.MusicPlayer;

import substates.GameplayChangersSubstate;
import substates.ResetScoreSubState;

import flixel.math.FlxMath;
import flixel.util.FlxSpriteUtil;

/**
 * V-Slice inspired Freeplay screen.
 *
 * Songs are shown as capsule cards with health icons and engine tags. The
 * right panel follows the current selection with the week/character art, live
 * BPM, best score, rank and the five standard difficulties. Everything is
 * laid out for a 1280x720 window and works with keyboard, gamepad and touch.
 */
class FreeplayState extends MusicBeatState
{
	public static inline var LIST_X:Float = 48;
	public static inline var CARD_W:Float = 700;
	public static inline var CARD_H:Float = 76;
	public static inline var CARD_GAP:Float = 88;
	public static inline var CARD_TOP:Float = 176;

	static inline var PANEL_X:Float = 802;
	static inline var PANEL_Y:Float = 104;
	static inline var PANEL_W:Float = 430;
	static inline var PANEL_H:Float = 440;

	var songs:Array<SongMetadata> = [];

	public static var curSelected:Int = 0;
	var lerpSelected:Float = 0;
	var curDifficulty:Int = -1;
	private static var lastDifficultyName:String = Difficulty.getDefault();

	/** Set by the GameBanana browser after mounting a freshly downloaded mod. */
	public static var universalModId:String = '';

	var scoreBG:FlxSprite;
	var scoreText:FlxText;
	var diffText:FlxText;
	var lerpScore:Int = 0;
	var lerpRating:Float = 0;
	var intendedScore:Int = 0;
	var intendedRating:Float = 0;

	private var iconArray:Array<HealthIcon> = [];
	private var cards:Array<SongCard> = [];

	var instPlaying:Int = -1;
	var holdTime:Float = 0;
	var leaving:Bool = false;

	var bg:FlxSprite;
	var intendedColor:Int;
	var colorTween:FlxTween;

	var headerLogo:FlxText;
	var headerSub:FlxText;

	var rightPanel:FlxSprite;
	var panelIcon:HealthIcon;
	var panelTitle:FlxText;
	var panelWeek:FlxText;
	var panelBpm:FlxText;
	var panelRank:FlxText;
	var panelRating:FlxText;
	var panelTagBG:FlxSprite;
	var panelTag:FlxText;
	var panelEngineLine:FlxText;

	var diffPills:Array<FlxSprite> = [];
	var diffLabels:Array<FlxText> = [];

	var missingTextBG:FlxSprite;
	var missingText:FlxText;

	var bottomString:String;
	var bottomText:FlxText;
	var bottomBG:FlxSprite;

	var player:MusicPlayer;

	override function create()
	{
		persistentUpdate = true;
		PlayState.isStoryMode = false;
		WeekData.reloadWeekFiles(false);

		#if DISCORD_ALLOWED
		DiscordClient.changePresence("In the Menus", null);
		#end

		for (i in 0...WeekData.weeksList.length)
		{
			if (weekIsLocked(WeekData.weeksList[i]))
				continue;

			var weekId:String = WeekData.weeksList[i];
			var leWeek:WeekData = WeekData.weeksLoaded.get(weekId);
			var weekLabel:String = leWeek.weekName != null && leWeek.weekName.length > 0 ? leWeek.weekName : weekId;

			WeekData.setDirectoryFromWeek(leWeek);
			for (song in leWeek.songs)
			{
				var colors:Array<Int> = song[2];
				if (colors == null || colors.length < 3)
					colors = [146, 113, 253];
				addSong(song[0], i, song[1], FlxColor.fromRGB(colors[0], colors[1], colors[2]), weekLabel);
			}
		}

		Mods.loadTopMod();

		// Every enabled universal mod is listed even without a week file. This
		// makes freshly downloaded / drag-and-dropped packs playable instantly.
		for (id in core.UniversalModLoader.getEnabledIds())
		{
			var mod = core.UniversalModLoader.getMod(id);
			if (mod == null)
				continue;

			var color:Int = core.EngineDetector.color(mod.engine);
			var label:String = mod.name != null && mod.name.length > 0 ? mod.name : id;
			Mods.currentModDirectory = id;
			for (songName in core.UniversalModLoader.listSongs(id))
			{
				if (!hasSong(songName))
					addSong(songName, WeekData.weeksList.length, 'bf', color, label);
			}
		}
		Mods.currentModDirectory = '';

		bg = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		add(bg);
		bg.screenCenter();

		// Header: bold wordmark plus a small subtitle.
		headerLogo = new FlxText(44, 22, 0, 'FREEPLAY', 58);
		headerLogo.setFormat(Paths.font('vcr.ttf'), 58, 0xFFF9CF51, LEFT, FlxTextBorderStyle.OUTLINE, 0xFF201030);
		headerLogo.borderSize = 5;
		add(headerLogo);

		headerSub = new FlxText(48, 92, 0, 'WORLD FUNKY  //  SONG LIBRARY', 16);
		headerSub.setFormat(Paths.font('vcr.ttf'), 16, 0xFFCFD8FF);
		headerSub.alpha = 0.85;
		add(headerSub);

		var headerBar:FlxSprite = new FlxSprite(48, 120).makeGraphic(700, 4, 0xFFF9CF51);
		headerBar.alpha = 0.85;
		add(headerBar);

		// Song capsule cards.
		for (i in 0...songs.length)
		{
			var card:SongCard = new SongCard(songs[i], i);
			cards.push(card);
			add(card);
		}

		buildRightPanel();

		scoreText = new FlxText(PANEL_X + 130, PANEL_Y + 292, 160, '', 18);
		scoreText.setFormat(Paths.font('vcr.ttf'), 18, FlxColor.WHITE, CENTER);
		scoreText.scrollFactor.set();
		add(scoreText);

		diffText = new FlxText(0, 0, 0, '', 1);
		diffText.alpha = 0;
		add(diffText);

		scoreBG = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
		scoreBG.alpha = 0;
		add(scoreBG);

		missingTextBG = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, FlxColor.BLACK);
		missingTextBG.alpha = 0.6;
		missingTextBG.visible = false;
		add(missingTextBG);

		missingText = new FlxText(50, 0, FlxG.width - 100, '', 24);
		missingText.setFormat(Paths.font('vcr.ttf'), 24, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		missingText.scrollFactor.set();
		missingText.visible = false;
		add(missingText);

		bottomBG = new FlxSprite(0, FlxG.height - 42).makeGraphic(FlxG.width, 42, 0xFF0C0C14);
		bottomBG.alpha = 0.92;
		add(bottomBG);

		bottomString = 'TAP A SONG TO SELECT   -   ACCEPT TO PLAY   -   SPACE PREVIEW   -   CTRL CHANGERS   -   RESET SCORE';
		bottomText = new FlxText(12, bottomBG.y + 12, FlxG.width - 24, bottomString, 15);
		bottomText.setFormat(Paths.font('vcr.ttf'), 15, FlxColor.WHITE, CENTER);
		bottomText.scrollFactor.set();
		add(bottomText);

		if (songs.length > 0)
		{
			if (curSelected >= songs.length)
				curSelected = 0;
			bg.color = songs[curSelected].color;
			intendedColor = bg.color;
			lerpSelected = curSelected;
		}
		else
		{
			curSelected = 0;
			lerpSelected = 0;
		}

		curDifficulty = Difficulty.getIndex(lastDifficultyName);

		player = new MusicPlayer(this);
		add(player);

		if (songs.length > 0)
		{
			changeSelection(0, false);
			updateTexts();
		}
		else
		{
			missingText.text = 'NO SONGS FOUND\n\nDrop a mod archive on the window or use the GameBanana browser.';
			missingText.screenCenter(Y);
			missingText.visible = true;
			missingTextBG.visible = true;
		}

		super.create();

		var pads:mobile.AdaptiveControls = mobile.AdaptiveControls.attach(FlxG.camera, false);
		pads.onAccept = function()
		{
			if (!leaving && !player.playingMusic)
				enterSelectedSong();
		};
		pads.onBack = function() handleBack();
		pads.onScroll = function(direction:Int)
		{
			if (!leaving && !player.playingMusic)
				changeSelection(direction);
		};
		pads.onTap = function(x:Float, y:Float) handleTap(x, y);
	}

	function buildRightPanel():Void
	{
		// FlxSpriteUtil.drawRoundRect needs a pixel buffer; a blank FlxSprite
		// has pixels == null and throws a Null Object Reference on open.
		rightPanel = new FlxSprite().makeGraphic(Std.int(PANEL_W), Std.int(PANEL_H), FlxColor.TRANSPARENT, true);
		FlxSpriteUtil.drawRoundRect(rightPanel, 0, 0, PANEL_W, PANEL_H, 26, 26, 0xD914141E);
		rightPanel.updateHitbox();
		rightPanel.setPosition(PANEL_X, PANEL_Y);
		rightPanel.scrollFactor.set();
		add(rightPanel);

		var panelHeader:FlxText = new FlxText(PANEL_X + 20, PANEL_Y + 10, 0, 'NOW SELECTED', 13);
		panelHeader.setFormat(Paths.font('vcr.ttf'), 13, 0xFF9AA0C8);
		add(panelHeader);

		panelTagBG = new FlxSprite().makeGraphic(126, 26, 0xFF2A2A3A);
		panelTagBG.setPosition(PANEL_X + PANEL_W - 146, PANEL_Y + 10);
		add(panelTagBG);

		panelTag = new FlxText(PANEL_X + PANEL_W - 146, PANEL_Y + 15, 126, 'V-SLICE', 12);
		panelTag.setFormat(Paths.font('vcr.ttf'), 12, FlxColor.WHITE, CENTER);
		add(panelTag);

		panelIcon = new HealthIcon('bf');
		panelIcon.scrollFactor.set();
		add(panelIcon);

		panelTitle = new FlxText(PANEL_X + 20, PANEL_Y + 216, PANEL_W - 40, '', 26);
		panelTitle.setFormat(Paths.font('vcr.ttf'), 26, FlxColor.WHITE, CENTER);
		add(panelTitle);

		panelWeek = new FlxText(PANEL_X + 20, PANEL_Y + 250, PANEL_W - 40, '', 15);
		panelWeek.setFormat(Paths.font('vcr.ttf'), 15, 0xFFFFD86B, CENTER);
		add(panelWeek);

		var divider:FlxSprite = new FlxSprite(PANEL_X + 24, PANEL_Y + 280).makeGraphic(Std.int(PANEL_W - 48), 2, 0xFF3A3A50);
		add(divider);

		panelBpm = new FlxText(PANEL_X + 20, PANEL_Y + 292, 100, 'BPM\n--', 18);
		panelBpm.setFormat(Paths.font('vcr.ttf'), 18, FlxColor.WHITE, CENTER);
		add(panelBpm);

		panelRank = new FlxText(PANEL_X + 300, PANEL_Y + 292, 110, 'RANK\nN/A', 18);
		panelRank.setFormat(Paths.font('vcr.ttf'), 18, 0xFFF9CF51, CENTER);
		add(panelRank);

		panelRating = new FlxText(PANEL_X + 300, PANEL_Y + 340, 110, '0.00%', 13);
		panelRating.setFormat(Paths.font('vcr.ttf'), 13, 0xFFCFD8FF, CENTER);
		add(panelRating);

		var diffHeader:FlxText = new FlxText(PANEL_X + 20, PANEL_Y + 354, 0, 'DIFFICULTY', 13);
		diffHeader.setFormat(Paths.font('vcr.ttf'), 13, 0xFF9AA0C8);
		add(diffHeader);

		var names:Array<String> = Difficulty.defaultList;
		var pillW:Float = 72;
		var gap:Float = 4;
		for (i in 0...names.length)
		{
			var pill:FlxSprite = new FlxSprite().makeGraphic(Std.int(pillW), 32, FlxColor.TRANSPARENT, true);
			FlxSpriteUtil.drawRoundRect(pill, 0, 0, pillW, 32, 12, 12, 0xFF2A2A3A);
			pill.updateHitbox();
			pill.setPosition(PANEL_X + 20 + i * (pillW + gap), PANEL_Y + 378);
			pill.scrollFactor.set();
			add(pill);
			diffPills.push(pill);

			var label:FlxText = new FlxText(pill.x, pill.y + 9, pillW, names[i].toUpperCase(), 10);
			label.setFormat(Paths.font('vcr.ttf'), 10, 0xFFCFD8FF, CENTER);
			add(label);
			diffLabels.push(label);
		}

		panelEngineLine = new FlxText(PANEL_X + 20, PANEL_Y + 414, PANEL_W - 40, '', 12);
		panelEngineLine.setFormat(Paths.font('vcr.ttf'), 12, 0xFF7F86A8, CENTER);
		add(panelEngineLine);
	}

	override function closeSubState()
	{
		changeSelection(0, false);
		persistentUpdate = true;
		super.closeSubState();
	}

	public function addSong(songName:String, weekNum:Int, songCharacter:String, color:Int, ?weekLabel:String = 'FREEPLAY')
	{
		var meta:SongMetadata = new SongMetadata(songName, weekNum, songCharacter, color);
		meta.weekName = weekLabel;
		meta.engine = detectEngine(meta.folder);
		meta.engineTag = core.EngineDetector.shortLabel(meta.engine);
		songs.push(meta);
	}

	static function detectEngine(folder:String):String
	{
		if (folder != null && folder.length > 0)
		{
			var mod = core.UniversalModLoader.getMod(folder);
			if (mod != null && mod.engine != null && mod.engine.length > 0)
				return mod.engine;
		}
		return core.EngineDetector.VSLICE;
	}

	function hasSong(songName:String):Bool
	{
		var lower:String = songName.toLowerCase();
		for (entry in songs)
			if (entry.songName.toLowerCase() == lower)
				return true;
		return false;
	}

	function weekIsLocked(name:String):Bool
	{
		var leWeek:WeekData = WeekData.weeksLoaded.get(name);
		return (!leWeek.startUnlocked && leWeek.weekBefore.length > 0
			&& (!StoryMenuState.weekCompleted.exists(leWeek.weekBefore) || !StoryMenuState.weekCompleted.get(leWeek.weekBefore)));
	}

	public static var vocals:FlxSound = null;

	override function update(elapsed:Float)
	{
		if (FlxG.sound.music != null && FlxG.sound.music.volume < 0.7)
			FlxG.sound.music.volume += 0.5 * FlxG.elapsed;

		lerpScore = Math.floor(FlxMath.lerp(intendedScore, lerpScore, Math.exp(-elapsed * 24)));
		lerpRating = FlxMath.lerp(intendedRating, lerpRating, Math.exp(-elapsed * 12));

		if (Math.abs(lerpScore - intendedScore) <= 10)
			lerpScore = intendedScore;
		if (Math.abs(lerpRating - intendedRating) <= 0.01)
			lerpRating = intendedRating;

		var ratingSplit:Array<String> = Std.string(CoolUtil.floorDecimal(lerpRating * 100, 2)).split('.');
		if (ratingSplit.length < 2)
			ratingSplit.push('');
		while (ratingSplit[1].length < 2)
			ratingSplit[1] += '0';

		var shiftMult:Int = 1;
		if (FlxG.keys.pressed.SHIFT)
			shiftMult = 3;

		if (!player.playingMusic)
		{
			scoreText.text = 'BEST\n' + lerpScore;
			panelRank.text = 'RANK\n' + rankFor(lerpRating);
			panelRating.text = ratingSplit.join('.') + '%';
			positionHighscore();

			if (songs.length > 1)
			{
				if (FlxG.keys.justPressed.HOME)
				{
					curSelected = 0;
					changeSelection(0);
					holdTime = 0;
				}
				else if (FlxG.keys.justPressed.END)
				{
					curSelected = songs.length - 1;
					changeSelection(0);
					holdTime = 0;
				}
				if (controls.UI_UP_P)
				{
					changeSelection(-shiftMult);
					holdTime = 0;
				}
				if (controls.UI_DOWN_P)
				{
					changeSelection(shiftMult);
					holdTime = 0;
				}

				if (controls.UI_DOWN || controls.UI_UP)
				{
					var checkLastHold:Int = Math.floor((holdTime - 0.5) * 10);
					holdTime += elapsed;
					var checkNewHold:Int = Math.floor((holdTime - 0.5) * 10);

					if (holdTime > 0.5 && checkNewHold - checkLastHold > 0)
						changeSelection((checkNewHold - checkLastHold) * (controls.UI_UP ? -shiftMult : shiftMult));
				}

				if (FlxG.mouse.wheel != 0)
				{
					FlxG.sound.play(Paths.sound('scrollMenu'), 0.2);
					changeSelection(-shiftMult * FlxG.mouse.wheel, false);
				}
			}

			if (controls.UI_LEFT_P)
			{
				changeDiff(-1);
				_updateSongLastDifficulty();
			}
			else if (controls.UI_RIGHT_P)
			{
				changeDiff(1);
				_updateSongLastDifficulty();
			}
		}

		if (controls.BACK)
			handleBack();

		if (FlxG.keys.justPressed.CONTROL && !player.playingMusic)
		{
			persistentUpdate = false;
			openSubState(new GameplayChangersSubstate());
		}
		else if (FlxG.keys.justPressed.SPACE)
		{
			togglePreview();
		}
		else if (controls.ACCEPT && !player.playingMusic)
		{
			enterSelectedSong();
		}
		else if (controls.RESET && !player.playingMusic && songs.length > 0)
		{
			persistentUpdate = false;
			openSubState(new ResetScoreSubState(songs[curSelected].songName, curDifficulty, songs[curSelected].songCharacter));
			FlxG.sound.play(Paths.sound('scrollMenu'));
		}

		updateTexts(elapsed);
		super.update(elapsed);
	}

	function togglePreview():Void
	{
		if (songs.length == 0 || player.playingMusic)
			return;

		if (instPlaying != curSelected)
		{
			destroyFreeplayVocals();
			FlxG.sound.music.volume = 0;

			Mods.currentModDirectory = songs[curSelected].folder;
			var poop:String = Highscore.formatSong(songs[curSelected].songName.toLowerCase(), curDifficulty);
			try
			{
				PlayState.SONG = Song.loadFromJson(poop, songs[curSelected].songName.toLowerCase());
			}
			catch (e:Dynamic)
			{
				trace('Could not preview ${songs[curSelected].songName}: $e');
				return;
			}

			if (PlayState.SONG.needsVoices)
			{
				vocals = new FlxSound().loadEmbedded(Paths.voices(PlayState.SONG.song));
				FlxG.sound.list.add(vocals);
				vocals.persist = true;
				vocals.looped = true;
			}
			else if (vocals != null)
			{
				vocals.stop();
				vocals.destroy();
				vocals = null;
			}

			FlxG.sound.playMusic(Paths.inst(PlayState.SONG.song), 0.8);
			if (vocals != null)
			{
				vocals.play();
				vocals.volume = 0.8;
			}
			instPlaying = curSelected;

			player.playingMusic = true;
			player.curTime = 0;
			player.switchPlayMusic();
		}
		else if (instPlaying == curSelected && player.playingMusic)
		{
			player.pauseOrResume(player.paused);
		}
	}

	function handleBack():Void
	{
		if (leaving)
			return;

		if (player.playingMusic)
		{
			FlxG.sound.music.stop();
			destroyFreeplayVocals();
			FlxG.sound.music.volume = 0;
			instPlaying = -1;

			player.playingMusic = false;
			player.switchPlayMusic();

			FlxG.sound.playMusic(Paths.music('freakyMenu'), 0);
			FlxTween.tween(FlxG.sound.music, {volume: 1}, 1);
			return;
		}

		leaving = true;
		persistentUpdate = false;
		if (colorTween != null)
			colorTween.cancel();
		FlxG.sound.play(Paths.sound('cancelMenu'));
		MusicBeatState.switchState(new MainMenuState());
	}

	function enterSelectedSong():Void
	{
		if (leaving || songs.length == 0 || player.playingMusic)
			return;

		var songLowercase:String = Paths.formatToSongPath(songs[curSelected].songName);
		var poop:String = Highscore.formatSong(songLowercase, curDifficulty);
		try
		{
			PlayState.SONG = Song.loadFromJson(poop, songLowercase);
			PlayState.isStoryMode = false;
			PlayState.storyDifficulty = curDifficulty;
			if (colorTween != null)
				colorTween.cancel();
			leaving = true;
			persistentUpdate = false;
		}
		catch (e:Dynamic)
		{
			trace('ERROR! $e');
			var errorStr:String = e.toString();
			if (errorStr.startsWith('[file_contents,assets/data/'))
				errorStr = 'Missing file: ' + errorStr.substring(34, errorStr.length - 1);
			missingText.text = 'ERROR WHILE LOADING CHART:\n$errorStr';
			missingText.screenCenter(Y);
			missingText.visible = true;
			missingTextBG.visible = true;
			FlxG.sound.play(Paths.sound('cancelMenu'));
			return;
		}

		LoadingState.loadAndSwitchState(new PlayState());
		FlxG.sound.music.volume = 0;

		destroyFreeplayVocals();
		#if (MODS_ALLOWED && DISCORD_ALLOWED)
		DiscordClient.loadModRPC();
		#end
	}

	function handleTap(x:Float, y:Float):Void
	{
		if (leaving || player.playingMusic || songs.length == 0)
			return;

		for (i in 0...diffPills.length)
		{
			var pill:FlxSprite = diffPills[i];
			if (x >= pill.x && x <= pill.x + pill.width && y >= pill.y && y <= pill.y + pill.height)
			{
				selectDifficultyByName(Difficulty.defaultList[i]);
				return;
			}
		}

		var index:Int = Math.round(lerpSelected + (y - CARD_TOP) / CARD_GAP);
		if (index >= 0 && index < songs.length)
		{
			if (index == curSelected)
				enterSelectedSong();
			else
			{
				curSelected = index;
				changeSelection(0);
			}
		}
	}

	function selectDifficultyByName(name:String):Void
	{
		var index:Int = Difficulty.getIndex(name);
		if (index < 0 || index == curDifficulty)
			return;
		curDifficulty = index;
		changeDiff();
		_updateSongLastDifficulty();
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
	}

	public static function destroyFreeplayVocals()
	{
		if (vocals != null)
		{
			vocals.stop();
			vocals.destroy();
		}
		vocals = null;
	}

	function changeDiff(change:Int = 0)
	{
		if (player.playingMusic || songs.length == 0)
			return;

		curDifficulty += change;

		if (curDifficulty < 0)
			curDifficulty = Difficulty.list.length - 1;
		if (curDifficulty >= Difficulty.list.length)
			curDifficulty = 0;

		#if !switch
		intendedScore = Highscore.getScore(songs[curSelected].songName, curDifficulty);
		intendedRating = Highscore.getRating(songs[curSelected].songName, curDifficulty);
		#end

		lastDifficultyName = Difficulty.getString(curDifficulty);
		diffText.text = lastDifficultyName.toUpperCase();

		refreshPanelInfo();
		positionHighscore();
		missingText.visible = false;
		missingTextBG.visible = false;
	}

	function changeSelection(change:Int = 0, playSound:Bool = true)
	{
		if (player.playingMusic || songs.length == 0)
			return;

		_updateSongLastDifficulty();
		if (playSound)
			FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);

		var lastList:Array<String> = Difficulty.list;
		curSelected += change;

		if (curSelected < 0)
			curSelected = songs.length - 1;
		if (curSelected >= songs.length)
			curSelected = 0;

		var newColor:Int = songs[curSelected].color;
		if (newColor != intendedColor)
		{
			if (colorTween != null)
				colorTween.cancel();
			intendedColor = newColor;
			colorTween = FlxTween.color(bg, 1, bg.color, intendedColor, {
				onComplete: function(twn:FlxTween)
				{
					colorTween = null;
				}
			});
		}

		Mods.currentModDirectory = songs[curSelected].folder;
		PlayState.storyWeek = songs[curSelected].week;
		Difficulty.loadFromWeek();

		var savedDiff:String = songs[curSelected].lastDifficulty;
		var lastDiff:Int = Difficulty.list.indexOf(lastDifficultyName);
		if (savedDiff != null && !lastList.contains(savedDiff) && Difficulty.list.contains(savedDiff))
			curDifficulty = Math.round(Math.max(0, Difficulty.list.indexOf(savedDiff)));
		else if (lastDiff > -1)
			curDifficulty = lastDiff;
		else if (Difficulty.list.contains(Difficulty.getDefault()))
			curDifficulty = Math.round(Math.max(0, Difficulty.defaultList.indexOf(Difficulty.getDefault())));
		else
			curDifficulty = 0;

		refreshPanelInfo();
		changeDiff();
		_updateSongLastDifficulty();
	}

	inline private function _updateSongLastDifficulty()
	{
		if (songs.length > 0 && curSelected >= 0 && curSelected < songs.length)
			songs[curSelected].lastDifficulty = Difficulty.getString(curDifficulty);
	}

	function refreshPanelInfo():Void
	{
		if (songs.length == 0 || curSelected < 0 || curSelected >= songs.length)
			return;

		var meta:SongMetadata = songs[curSelected];

		if (meta.bpm <= 0 && !meta.bpmLoaded)
		{
			meta.bpmLoaded = true;
			try
			{
				Mods.currentModDirectory = meta.folder;
				var poop:String = Highscore.formatSong(meta.songName.toLowerCase(), curDifficulty);
				var chart:SwagSong = Song.loadFromJson(poop, meta.songName.toLowerCase());
				if (chart != null && chart.bpm > 0)
					meta.bpm = chart.bpm;
			}
			catch (e:Dynamic) {}
		}

		panelTitle.text = meta.songName;
		panelWeek.text = meta.weekName;
		panelBpm.text = 'BPM\n' + (meta.bpm > 0 ? Std.string(meta.bpm) : '--');
		panelTag.text = meta.engineTag;
		panelTag.color = core.EngineDetector.color(meta.engine);
		panelTagBG.color = 0xFF23233A;
		panelEngineLine.text = core.EngineDetector.label(meta.engine) + '  //  ' + meta.songCharacter.toUpperCase();

		panelIcon.changeIcon(meta.songCharacter);
		panelIcon.setGraphicSize(150);
		panelIcon.updateHitbox();
		panelIcon.setPosition(PANEL_X + (PANEL_W - panelIcon.width) * 0.5, PANEL_Y + 36);

		var current:String = Difficulty.getString(curDifficulty);
		for (i in 0...diffPills.length)
		{
			var selected:Bool = Difficulty.defaultList[i].toLowerCase() == current.toLowerCase();
			var color:Int = selected ? difficultyColor(i) : 0xFF2A2A3A;
			diffPills[i].color = color;
			diffLabels[i].color = selected ? FlxColor.WHITE : 0xFFCFD8FF;
			diffLabels[i].alpha = selected ? 1 : 0.7;
		}
	}

	static function difficultyColor(index:Int):Int
	{
		return switch (index)
		{
			case 0: 0xFF2E9E4F; // Easy
			case 1: 0xFF2D7DD2; // Normal
			case 2: 0xFFD64545; // Hard
			case 3: 0xFF9B51E0; // Erect
			default: 0xFF7A1F3D; // Nightmare
		}
	}

	static function rankFor(rating:Float):String
	{
		if (rating <= 0.0001)
			return 'N/A';
		var pct:Float = rating * 100;
		if (pct >= 100)
			return 'S+';
		if (pct >= 95)
			return 'S';
		if (pct >= 90)
			return 'A';
		if (pct >= 80)
			return 'B';
		if (pct >= 70)
			return 'C';
		if (pct >= 60)
			return 'D';
		return 'E';
	}

	private function positionHighscore()
	{
		if (scoreText != null)
		{
			scoreText.x = PANEL_X + 130;
			scoreText.y = PANEL_Y + 292;
			scoreText.fieldWidth = 160;
		}
		if (scoreBG != null)
		{
			scoreBG.setPosition(0, 0);
			scoreBG.scale.set(1, 1);
		}
		if (diffText != null)
			diffText.setPosition(0, 0);
	}

	public function updateTexts(elapsed:Float = 0.0)
	{
		lerpSelected = FlxMath.lerp(curSelected, lerpSelected, Math.exp(-elapsed * 9.6));

		for (i in 0...cards.length)
		{
			var card:SongCard = cards[i];
			var delta:Float = i - lerpSelected;
			var y:Float = CARD_TOP + delta * CARD_GAP;
			card.y = y;
			card.visible = y > 120 && y < FlxG.height - 48;
			card.alpha = Math.max(0.2, 0.9 - Math.min(0.55, Math.abs(delta) * 0.12));
			if (i == curSelected)
				card.alpha = 1;
			card.setSelected(i == curSelected);
		}

		for (i in 0...iconArray.length)
			iconArray[i].alpha = (i == curSelected) ? 1 : 0.6;
	}

	override function destroy():Void
	{
		super.destroy();

		universalModId = '';
		FlxG.autoPause = ClientPrefs.data.autoPause;
		if (!FlxG.sound.music.playing)
			FlxG.sound.playMusic(Paths.music('freakyMenu'));
	}
}

class SongMetadata
{
	public var songName:String = "";
	public var week:Int = 0;
	public var songCharacter:String = "";
	public var color:Int = -7179779;
	public var folder:String = "";
	public var lastDifficulty:String = null;
	public var weekName:String = 'FREEPLAY';
	public var engine:String = core.EngineDetector.VSLICE;
	public var engineTag:String = 'V-SLICE';
	public var bpm:Float = 0;
	public var bpmLoaded:Bool = false;

	public function new(song:String, week:Int, songCharacter:String, color:Int)
	{
		this.songName = song;
		this.week = week;
		this.songCharacter = songCharacter;
		this.color = color;
		this.folder = Mods.currentModDirectory;
		if (this.folder == null)
			this.folder = '';
	}
}

/**
 * One capsule card in the Freeplay list. The group is moved as a single unit
 * so the icon, title and engine tag always stay together.
 */
class SongCard extends FlxSpriteGroup
{
	var bg:FlxSprite;
	var accent:FlxSprite;
	var title:FlxText;
	var tag:FlxText;
	var icon:HealthIcon;
	var engineColor:Int = 0xFFAB47BC;
	var selected:Bool = false;

	public function new(meta:SongMetadata, index:Int)
	{
		super(FreeplayState.LIST_X, 0);

		bg = new FlxSprite();
		bg.makeGraphic(Std.int(FreeplayState.CARD_W), Std.int(FreeplayState.CARD_H), FlxColor.TRANSPARENT);
		FlxSpriteUtil.drawRoundRect(bg, 0, 0, FreeplayState.CARD_W, FreeplayState.CARD_H, 22, 22, FlxColor.WHITE);
		bg.updateHitbox();
		bg.color = 0xFF232330;
		add(bg);

		engineColor = core.EngineDetector.color(meta.engine);
		accent = new FlxSprite();
		accent.makeGraphic(10, Std.int(FreeplayState.CARD_H) - 20, FlxColor.TRANSPARENT);
		FlxSpriteUtil.drawRoundRect(accent, 0, 0, 10, FreeplayState.CARD_H - 20, 5, 5, FlxColor.WHITE);
		accent.updateHitbox();
		accent.color = engineColor;
		accent.setPosition(12, 10);
		add(accent);

		icon = new HealthIcon(meta.songCharacter);
		icon.setGraphicSize(52);
		icon.updateHitbox();
		icon.setPosition(30, (FreeplayState.CARD_H - icon.height) * 0.5);
		add(icon);

		title = new FlxText(96, 12, 470, meta.songName, 24);
		title.setFormat(Paths.font('vcr.ttf'), 24, FlxColor.WHITE, LEFT);
		add(title);

		tag = new FlxText(FreeplayState.CARD_W - 158, 28, 144, meta.engineTag, 12);
		tag.setFormat(Paths.font('vcr.ttf'), 12, engineColor, RIGHT);
		add(tag);

		setSelected(index == FreeplayState.curSelected);
	}

	public function setSelected(value:Bool):Void
	{
		if (selected == value)
			return;
		selected = value;
		bg.color = selected ? 0xFFF4F4F4 : 0xFF232330;
		title.color = selected ? 0xFF101018 : FlxColor.WHITE;
		tag.color = selected ? 0xFF303040 : engineColor;
		accent.color = engineColor;
	}
}
