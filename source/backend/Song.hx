package backend;

import haxe.Json;
import lime.utils.Assets;

import backend.Section;

typedef SwagSong =
{
	var song:String;
	var notes:Array<SwagSection>;
	var events:Array<Dynamic>;
	var bpm:Float;
	var needsVoices:Bool;
	var speed:Float;

	var player1:String;
	var player2:String;
	var gfVersion:String;
	var stage:String;

	@:optional var gameOverChar:String;
	@:optional var gameOverSound:String;
	@:optional var gameOverLoop:String;
	@:optional var gameOverEnd:String;
	
	@:optional var disableNoteRGB:Bool;

	@:optional var arrowSkin:String;
	@:optional var splashSkin:String;

	// World Funky no-code charting studio data
	@:optional var trailerMode:Bool;
	@:optional var cameraKeyframes:Array<Dynamic>;
	@:optional var effectsZones:Array<Dynamic>;
	@:optional var arrowMotion:Array<Dynamic>;

	// Erect / Nightmare metadata. Stored with Reflect so saveLevel() round-trips it.
	@:optional var chartDifficulty:String;
	@:optional var nativeErect:Bool;
	@:optional var nightmareChart:Bool;

	@:optional var visualBloom:Float;
	@:optional var visualChroma:Float;
	@:optional var visualTilt:Float;
	@:optional var visualZoomPulse:Float;
	@:optional var visualVhs:Float;
	@:optional var visualLetterbox:Float;
	@:optional var visualVignette:Float;
	@:optional var visualSplashBoost:Float;
}

class Song
{
	public var song:String;
	public var notes:Array<SwagSection>;
	public var events:Array<Dynamic>;
	public var bpm:Float;
	public var needsVoices:Bool = true;
	public var arrowSkin:String;
	public var splashSkin:String;
	public var gameOverChar:String;
	public var gameOverSound:String;
	public var gameOverLoop:String;
	public var gameOverEnd:String;
	public var disableNoteRGB:Bool = false;
	public var speed:Float = 1;
	public var stage:String;
	public var player1:String = 'bf';
	public var player2:String = 'dad';
	public var gfVersion:String = 'gf';

	private static function onLoadJson(songJson:Dynamic) // Convert old charts to newest format
	{
		if(songJson.gfVersion == null)
		{
			songJson.gfVersion = songJson.player3;
			songJson.player3 = null;
		}

		if(songJson.events == null)
		{
			songJson.events = [];
			for (secNum in 0...songJson.notes.length)
			{
				var sec:SwagSection = songJson.notes[secNum];

				var i:Int = 0;
				var notes:Array<Dynamic> = sec.sectionNotes;
				var len:Int = notes.length;
				while(i < len)
				{
					var note:Array<Dynamic> = notes[i];
					if(note[1] < 0)
					{
						songJson.events.push([note[0], [[note[2], note[3], note[4]]]]);
						notes.remove(note);
						len = notes.length;
					}
					else i++;
				}
			}
		}
	}

	public function new(song, notes, bpm)
	{
		this.song = song;
		this.notes = notes;
		this.bpm = bpm;
	}

	public static function loadFromJson(jsonInput:String, ?folder:String):SwagSong
	{
		var rawJson:String = null;

		var formattedFolder:String = folder == null ? '' : Paths.formatToSongPath(folder);
		var formattedSong:String = jsonInput == null ? '' : Paths.formatToSongPath(jsonInput);
		var chartKey:String = formattedFolder.length > 0 ? formattedFolder + '/' + formattedSong : formattedSong;

		// A plain song name is the Normal chart, not a difficulty suffix. This
		// keeps songs actually named "Hard" from being misdetected.
		var plainSong:Bool = formattedFolder.length > 0 && formattedSong == formattedFolder;
		var requestedDifficulty:String = plainSong ? null : Difficulty.fromFilePath(formattedSong);
		var baseSong:String = requestedDifficulty == null ? formattedSong : Difficulty.stripFilePath(formattedSong);
		if(baseSong.length == 0) baseSong = formattedFolder;

		#if MODS_ALLOWED
		var moddyFile:String = Paths.modsJson(chartKey);
		rawJson = readTextIfExists(moddyFile);
		#end

		if(rawJson == null)
		{
			var path:String = Paths.json(chartKey);
			#if sys
			if(Paths.pathExists(path))
				rawJson = readTextIfExists(path);
			else
				rawJson = readAssetText(path);
			#else
			rawJson = readAssetText(path);
			#end
		}

		if(rawJson == null || rawJson.length == 0)
			return loadUniversalChart(baseSong, jsonInput, requestedDifficulty);

		rawJson = rawJson.trim();
		while(rawJson.length > 0 && !rawJson.endsWith("}"))
			rawJson = rawJson.substr(0, rawJson.length - 1);
		if(rawJson.length == 0)
			return loadUniversalChart(baseSong, jsonInput, requestedDifficulty);

		var songJson:Dynamic = null;
		try
		{
			songJson = parseJSONshit(rawJson);
		}
		catch (e:Dynamic)
		{
			songJson = null;
		}
		if(songJson == null || songJson.notes == null)
			return loadUniversalChart(baseSong, jsonInput, requestedDifficulty);

		if(jsonInput != 'events') StageData.loadDirectory(songJson);
		onLoadJson(songJson);

		var swag:SwagSong = cast songJson;
		if(requestedDifficulty != null)
		{
			Reflect.setField(swag, 'chartDifficulty', requestedDifficulty);
			// A real `<song>-erect.json` / `<song>-nightmare.json` file is native.
			Reflect.setField(swag, 'nativeErect', isExtreme(requestedDifficulty));
			if(requestedDifficulty.toLowerCase() == 'nightmare')
				Reflect.setField(swag, 'nightmareChart', true);
		}
		return swag;
	}

	/**
	 * Universal loader for V-Slice, Psych, Codename and legacy engines.
	 * Erect and Nightmare first try their native `-erect` / `-nightmare`
	 * charts, then fall back to a procedural Hard-chart upgrade.
	 */
	static function loadUniversalChart(baseSong:String, jsonInput:String, ?requestedDifficulty:String = null):SwagSong
	{
		var modId:String = Mods.currentModDirectory;
		var mod:String = (modId != null && modId.length > 0) ? modId : null;
		var diffLower:String = requestedDifficulty == null ? null : requestedDifficulty.toLowerCase();

		var chart:SwagSong = null;
		var baseDifficulty:String = requestedDifficulty;
		var foundRequestedNative:Bool = false;

		if(diffLower == null || diffLower == 'easy' || diffLower == 'normal' || diffLower == 'hard')
		{
			chart = parsers.UniversalChartParser.load(baseSong, mod, diffLower);
		}
		else if(diffLower == 'erect')
		{
			chart = parsers.UniversalChartParser.load(baseSong, mod, 'erect');
			if(chart != null)
				foundRequestedNative = true;
			else
			{
				chart = parsers.UniversalChartParser.load(baseSong, mod, 'hard');
				baseDifficulty = 'Hard';
			}
		}
		else if(diffLower == 'nightmare')
		{
			chart = parsers.UniversalChartParser.load(baseSong, mod, 'nightmare');
			if(chart != null)
			{
				foundRequestedNative = true;
				baseDifficulty = 'Nightmare';
			}
			else
			{
				chart = parsers.UniversalChartParser.load(baseSong, mod, 'erect');
				baseDifficulty = 'Erect';
				if(chart == null)
				{
					chart = parsers.UniversalChartParser.load(baseSong, mod, 'hard');
					baseDifficulty = 'Hard';
				}
			}
		}
		else
		{
			chart = parsers.UniversalChartParser.load(baseSong, mod, diffLower);
		}

		if(chart == null)
			return null;

		var sourceLower:String = parsers.UniversalChartParser.lastSource == null ? '' : parsers.UniversalChartParser.lastSource.toLowerCase();
		var sourceHasErect:Bool = sourceLower.indexOf('-erect') >= 0 || sourceLower.indexOf('erect-chart') >= 0;
		var sourceHasNightmare:Bool = sourceLower.indexOf('-nightmare') >= 0 || sourceLower.indexOf('nightmare-chart') >= 0;
		var sourceSuffix:String = requestedDifficulty == null ? '' : '-' + Paths.formatToSongPath(requestedDifficulty);
		var sourceIsRequested:Bool = sourceSuffix.length > 0 && sourceLower.indexOf(sourceSuffix) >= 0;

		// A generic chart found by the fuzzy fallback is not a native extreme
		// chart, so it must still receive the procedural upgrade.
		if(diffLower == 'nightmare' && !foundRequestedNative && !sourceHasNightmare && chart != null)
			baseDifficulty = sourceHasErect ? 'Erect' : 'Hard';
		if(diffLower == 'erect' && !foundRequestedNative && !sourceHasErect && chart != null)
			baseDifficulty = 'Hard';

		var nativeTarget:Bool = foundRequestedNative || sourceIsRequested || baseDifficulty == requestedDifficulty;

		if(requestedDifficulty != null)
		{
			Reflect.setField(chart, 'chartDifficulty', requestedDifficulty);
			if(isExtreme(requestedDifficulty))
			{
				Reflect.setField(chart, 'nativeErect', nativeTarget);
				if(nativeTarget)
				{
					if(diffLower == 'nightmare')
						Reflect.setField(chart, 'nightmareChart', true);
				}
				else
					chart = upgradeChart(chart, requestedDifficulty, baseDifficulty);
			}
		}

		if(jsonInput != 'events') StageData.loadDirectory(chart);
		onLoadJson(chart);
		return chart;
	}

	/**
	 * Turns any Hard (or native Erect) chart into a denser extreme chart.
	 * Deterministic: the same chart always upgrades to the same notes.
	 */
	static function upgradeChart(chart:SwagSong, targetDifficulty:String, ?sourceDifficulty:String = null):SwagSong
	{
		if(chart == null)
			return null;

		var copy:SwagSong = cast Json.parse(Json.stringify(chart));
		var target:String = targetDifficulty.toLowerCase();
		var source:String = sourceDifficulty == null ? 'hard' : sourceDifficulty.toLowerCase();

		var speedBoost:Float = target == 'nightmare' ? 1.10 : 1.18;
		var currentSpeed:Float = copy.speed > 0 ? copy.speed : 1;
		copy.speed = currentSpeed * speedBoost;

		Reflect.setField(copy, 'chartDifficulty', targetDifficulty);
		Reflect.setField(copy, 'nativeErect', false);
		if(target == 'nightmare')
			Reflect.setField(copy, 'nightmareChart', true);

		var addChance:Int = target == 'nightmare' ? 3 : 4;
		if(source == 'erect') addChance = target == 'nightmare' ? 2 : 3;

		if(copy.notes != null)
		{
			for (section in copy.notes)
			{
				if(section == null || section.sectionNotes == null)
					continue;

				var notes:Array<Dynamic> = section.sectionNotes;
				var bpm:Float = section.changeBPM && section.bpm > 0 ? section.bpm : copy.bpm;
				if(bpm <= 0) bpm = 100;
				var beatMs:Float = 60000 / bpm;
				var additions:Array<Dynamic> = [];

				for (i in 0...notes.length)
				{
					var note:Array<Dynamic> = cast notes[i];
					if(note == null || note.length < 2)
						continue;

					var noteTime:Float = parsers.ChartModel.asFloat(note[0], -1);
					var noteData:Int = parsers.ChartModel.asInt(note[1], -1);
					if(noteTime < 0 || noteData < 0 || noteData > 3)
						continue;

					var noteType:String = note.length > 3 ? parsers.ChartModel.asString(note[3], '') : '';
					if(noteType != null && noteType.length > 0)
						continue; // never duplicate Hurt/Alt notes

					var index:Int = i + 1;
					var shouldAdd:Bool = (index % addChance) == 0;
					if(target == 'nightmare' && (index % 5) == 0)
						shouldAdd = true;
					if(!shouldAdd)
						continue;

					var offset:Float = beatMs * (((index % 2) == 0) ? 0.5 : 0.25);
					var extraTime:Float = noteTime + offset;
					var extraData:Int = (noteData + (((index % 2) == 0) ? 1 : 3)) % 4;
					if(hasNoteNear(notes, extraTime, extraData, 40))
						continue;
					if(hasNoteNear(notes, extraTime, noteData, 40))
						continue;

					additions.push([extraTime, extraData, 0, '']);
				}

				for (extra in additions)
					notes.push(extra);
				notes.sort(function(a:Dynamic, b:Dynamic):Int
				{
					var aTime:Float = parsers.ChartModel.asFloat(a[0], 0);
					var bTime:Float = parsers.ChartModel.asFloat(b[0], 0);
					return aTime < bTime ? -1 : (aTime > bTime ? 1 : 0);
				});
			}
		}

		return copy;
	}

	static function hasNoteNear(notes:Array<Dynamic>, time:Float, data:Int, tolerance:Float):Bool
	{
		if(notes == null)
			return false;
		for (raw in notes)
		{
			var note:Array<Dynamic> = cast raw;
			if(note == null || note.length < 2)
				continue;
			if(parsers.ChartModel.asInt(note[1], -1) != data)
				continue;
			if(Math.abs(parsers.ChartModel.asFloat(note[0], -9999) - time) <= tolerance)
				return true;
		}
		return false;
	}

	static function isExtreme(difficulty:String):Bool
	{
		if(difficulty == null)
			return false;
		var lower:String = difficulty.toLowerCase();
		return lower == 'erect' || lower == 'nightmare';
	}

	static function readTextIfExists(path:String):String
	{
		if(path == null || path.length == 0 || !Paths.pathExists(path))
			return null;
		try
		{
			var text:String = Paths.readTextFile(path);
			return text == null ? null : text.trim();
		}
		catch (e:Dynamic)
		{
			return null;
		}
	}

	static function readAssetText(path:String):String
	{
		if(path == null || path.length == 0)
			return null;
		try
		{
			var text:String = Assets.getText(path);
			return text == null ? null : text.trim();
		}
		catch (e:Dynamic)
		{
			return null;
		}
	}

	public static function parseJSONshit(rawJson:String):SwagSong
	{
		return cast Json.parse(rawJson).song;
	}
}
