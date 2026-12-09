package parsers;

import backend.Song.SwagSong;
import core.EngineDetector;
import core.UniversalModLoader;
import parsers.ChartModel.UniversalChart;

/**
 * Resolves a chart for a song no matter which engine produced it, and converts
 * it into the `SwagSong` structure used by `PlayState`.
 */
class UniversalChartParser
{
	public static var lastEngine:String = EngineDetector.UNKNOWN;
	public static var lastSource:String = '';
	public static var lastError:String = null;
	public static var lastMod:String = '';

	/**
	 * Returns a chart ready for `PlayState`, or `null` when nothing was found.
	 */
	public static function load(song:String, ?modId:String = null, ?difficulty:String = null):SwagSong
	{
		var chart:UniversalChart = loadUniversal(song, modId, difficulty);
		if (chart == null)
			return null;
		return ChartConverter.toSwagSong(chart, song);
	}

	public static function loadUniversal(song:String, ?modId:String = null, ?difficulty:String = null):UniversalChart
	{
		lastError = null;
		lastSource = '';
		lastMod = modId == null ? '' : modId;

		if (song == null || song.length == 0)
		{
			lastError = 'Missing song name.';
			return null;
		}

		var formatted:String = normalizeSong(song);
		var diff:String = difficulty == null ? null : difficulty.toLowerCase();

		var modList:Array<String> = modId != null ? [modId] : UniversalModLoader.getEnabledIds();

		for (currentMod in modList)
		{
			var mod:core.UniversalTypes.UniversalMod = UniversalModLoader.getMod(currentMod);
			if (mod == null)
				continue;

			var engine:String = mod.engine;
			var candidates:Array<String> = candidatePaths(formatted, engine, diff);

			for (candidate in candidates)
			{
				if (!UniversalModLoader.modFileExists(currentMod, candidate))
					continue;

				var raw:String = UniversalModLoader.readModText(currentMod, candidate);
				if (raw == null || raw.length == 0)
					continue;

				var metaRaw:String = null;
				var metaPaths:Array<String> = metadataPathsFor(candidate, formatted);
				for (metaPath in metaPaths)
				{
					if (UniversalModLoader.modFileExists(currentMod, metaPath))
					{
						metaRaw = UniversalModLoader.readModText(currentMod, metaPath);
						break;
					}
				}

				var chart:UniversalChart = parseText(raw, engine, currentMod + ':' + candidate, formatted, metaRaw, diff);
				if (chart != null)
				{
					mergeEventsFile(chart, currentMod, formatted, engine, diff);
					lastMod = currentMod;
					return chart;
				}
			}

			// Fuzzy fallback: find any chart shaped file whose name matches the song.
			var fuzzy:String = findChartFile(mod, formatted, diff);
			if (fuzzy != null)
			{
				var raw:String = UniversalModLoader.readModText(currentMod, fuzzy);
				if (raw != null)
				{
					var chart:UniversalChart = parseText(raw, engine, currentMod + ':' + fuzzy, formatted, null, diff);
					if (chart != null)
					{
						mergeEventsFile(chart, currentMod, formatted, engine, diff);
						lastMod = currentMod;
						return chart;
					}
				}
			}
		}

		// Last resort: the vanilla assets shipped with the engine (or its webfiles).
		var baseCandidates:Array<String> = candidatePaths(formatted, EngineDetector.PSYCH_07, diff);
		for (candidate in baseCandidates)
		{
			var raw:String = Paths.getTextFromFile(candidate);
			if (raw == null || raw.length == 0)
				continue;
			var chart:UniversalChart = parseText(raw, EngineDetector.PSYCH_07, 'assets:' + candidate, formatted, null, diff);
			if (chart != null)
			{
				mergeEventsFile(chart, null, formatted, EngineDetector.PSYCH_07, diff);
				lastMod = '';
				return chart;
			}
		}

		lastError = 'No chart was found for "$song".';
		return null;
	}

	/**
	 * Parses a raw chart string. `engine` is only a hint: the shape of the JSON
	 * always wins, so a Psych chart inside a V-Slice mod still works.
	 */
	public static function parseText(raw:String, ?engine:String = null, ?source:String = '', ?chartName:String = null, ?metaRaw:String = null, ?difficulty:String = null):UniversalChart
	{
		if (raw == null || raw.length == 0)
			return null;

		var json:Dynamic = parseJson(raw);
		if (json == null)
		{
			lastError = 'Invalid JSON: $source';
			return null;
		}

		var meta:Dynamic = null;
		if (metaRaw != null && metaRaw.length > 0)
			meta = parseJson(metaRaw);

		var actualEngine:String = engine == null || engine == EngineDetector.UNKNOWN ? detectShape(json, meta) : engine;
		var chart:UniversalChart = null;

		switch (actualEngine)
		{
			case EngineDetector.VSLICE, EngineDetector.PSLICE:
				chart = VSliceAdapter.parse(json, meta, actualEngine, source, chartName, difficulty);
				if (chart == null || chart.sections.length == 0)
				{
					var fallback:UniversalChart = PsychAdapter.parse(json, actualEngine, source, chartName);
					if (fallback != null && fallback.sections.length > 0)
						chart = fallback;
				}
			case EngineDetector.CODENAME:
				chart = CodenameAdapter.parse(json, meta, source, chartName);
				if (chart == null || chart.sections.length == 0)
				{
					var fallback:UniversalChart = PsychAdapter.parse(json, actualEngine, source, chartName);
					if (fallback != null && fallback.sections.length > 0)
						chart = fallback;
				}
			case EngineDetector.KADE, EngineDetector.FOREVER, EngineDetector.FPS_PLUS, EngineDetector.YOSHI:
				chart = LegacyEngineAdapter.parse(json, actualEngine, source, chartName);
			default:
				chart = PsychAdapter.parse(json, actualEngine, source, chartName);
		}

		if (chart == null)
			return null;

		// Requested difficulty wins over whatever the file guessed. This also
		// makes V-Slice scrollSpeed variations select `erect` correctly.
		if (difficulty != null && difficulty.length > 0)
			chart.difficulty = difficulty.toLowerCase();

		if (chart.song == null || chart.song.length == 0)
			chart.song = chartName != null ? chartName : 'Unknown';
		if (chart.bpm <= 0)
			chart.bpm = 100;
		if (chart.speed <= 0)
			chart.speed = 1;

		chart.engine = actualEngine;
		chart.source = source;
		lastEngine = actualEngine;
		lastSource = source;
		return chart;
	}

	public static function detectShape(json:Dynamic, ?meta:Dynamic = null):String
	{
		if (json == null)
			return EngineDetector.UNKNOWN;

		var notes:Dynamic = PsychAdapter.get(json, ['notes']);
		var innerSong:Dynamic = Reflect.field(json, 'song');

		if (innerSong != null && Reflect.isObject(innerSong) && Reflect.field(innerSong, 'notes') != null)
		{
			var innerNotes:Dynamic = PsychAdapter.get(innerSong, ['notes']);
			if (innerNotes != null && Reflect.isObject(innerNotes) && !Std.isOfType(innerNotes, Array))
				return EngineDetector.VSLICE;
			return EngineDetector.PSYCH_07;
		}

		if (notes != null && Reflect.isObject(notes) && !Std.isOfType(notes, Array))
			return EngineDetector.VSLICE;

		if (meta != null && PsychAdapter.get(meta, ['timeFormat', 'songName']) != null)
			return EngineDetector.VSLICE;

		if (PsychAdapter.get(json, ['scrollSpeed']) != null && Std.isOfType(PsychAdapter.get(json, ['scrollSpeed']), String) == false)
			return EngineDetector.VSLICE;

		if (PsychAdapter.get(json, ['sectionBeats']) != null)
			return EngineDetector.KADE;

		return EngineDetector.PSYCH_07;
	}

	static function mergeEventsFile(chart:UniversalChart, modId:String, song:String, engine:String, ?difficulty:String):Void
	{
		var candidates:Array<String> = [
			'data/$song/events.json',
			'data/songs/$song/events.json',
			'songs/$song/events.json'
		];

		for (candidate in candidates)
		{
			var raw:String = null;
			if (modId != null && UniversalModLoader.modFileExists(modId, candidate))
				raw = UniversalModLoader.readModText(modId, candidate);
			else if (modId == null)
				raw = Paths.getTextFromFile(candidate);

			if (raw == null || raw.length == 0)
				continue;

			var json:Dynamic = parseJson(raw);
			if (json == null)
				continue;

			var eventsChart:UniversalChart = PsychAdapter.parse(json, engine, candidate, song);
			if (eventsChart == null)
				continue;

			for (event in eventsChart.events)
			{
				var merged:Bool = false;
				for (existing in chart.events)
				{
					if (Math.abs(ChartModel.asFloat(existing[0], 0) - ChartModel.asFloat(event[0], 0)) < 0.001)
					{
						var sourceList:Array<Dynamic> = cast event[1];
						var targetList:Array<Dynamic> = cast existing[1];
						for (sub in sourceList)
							targetList.push(sub);
						merged = true;
						break;
					}
				}
				if (!merged)
					chart.events.push(event);
			}
			return;
		}
	}

	public static function candidatePaths(song:String, engine:String, ?difficulty:String):Array<String>
	{
		var result:Array<String> = [];
		var diff:String = difficulty == null ? '' : difficulty.toLowerCase();
		var diffPath:String = diff.length > 0 ? Paths.formatToSongPath(diff) : '';

		var push = function(path:String)
		{
			if (path != null && path.length > 0 && !result.contains(path))
				result.push(path);
		};

		// Difficulty-specific charts always win. V-Slice stores Erect as
		// `<song>-erect-chart.json`, so check that before the default chart.
		if (diffPath.length > 0)
		{
			push('data/songs/$song/charts/$diffPath.json');
			push('songs/$song/charts/$diffPath.json');
			push('data/songs/$song/$song-$diffPath-chart.json');
			push('data/songs/$song/$song-$diffPath.json');
			push('data/$song/$song-$diffPath.json');
			push('assets/data/$song/$song-$diffPath.json');
			push('songs/$song/$song-$diffPath.json');
			push('charts/$song-$diffPath.json');
		}

		if (EngineDetector.isVSliceFamily(engine))
		{
			push('data/songs/$song/charts/chart.json');
			push('songs/$song/charts/chart.json');
			push('data/songs/$song/$song-chart.json');
			push('data/songs/$song/chart.json');
			push('songs/$song/chart.json');
			push('data/songs/$song/$song.json');
			push('songs/$song/$song.json');
			push('data/songs/$song/song.json');
			push('songs/$song/song.json');
			push('data/songs/$song/events.json');
		}

		push('data/$song/$song.json');
		push('assets/data/$song/$song.json');
		push('data/$song/events.json');
		push('songs/$song/$song.json');
		push('charts/$song.json');

		return result;
	}

	public static function metadataPathFor(chartPath:String):String
	{
		var paths:Array<String> = metadataPathsFor(chartPath);
		return paths.length > 0 ? paths[0] : null;
	}

	public static function metadataPathsFor(chartPath:String, ?song:String = ''):Array<String>
	{
		var result:Array<String> = [];
		if (chartPath == null)
			return result;
		var push = function(path:String)
		{
			if (path != null && path.length > 0 && !result.contains(path))
				result.push(path);
		};

		if (chartPath.endsWith('-chart.json'))
			push(chartPath.substr(0, chartPath.length - '-chart.json'.length) + '-metadata.json');
		if (chartPath.endsWith('/chart.json'))
		{
			var folder:String = chartPath.substr(0, chartPath.length - '/chart.json'.length);
			push(folder + '/meta.json');
			push(folder + '/metadata.json');
		}

		var slash:Int = chartPath.lastIndexOf('/');
		var folder:String = slash >= 0 ? chartPath.substr(0, slash) : '';
		if (folder.endsWith('/charts'))
		{
			var songFolder:String = folder.substr(0, folder.length - '/charts'.length);
			if (song.length > 0)
				push(songFolder + '/$song-metadata.json');
			push(songFolder + '/meta.json');
			push(songFolder + '/metadata.json');
		}
		else if (folder.length > 0)
		{
			if (song.length > 0)
				push(folder + '/$song-metadata.json');
			push(folder + '/meta.json');
			push(folder + '/metadata.json');
		}
		return result;
	}

	static function findChartFile(mod:core.UniversalTypes.UniversalMod, song:String, ?difficulty:String):String
	{
		if (mod == null || mod.files == null)
			return null;

		var best:String = null;
		var bestScore:Int = -1;
		var diff:String = difficulty == null ? '' : Paths.formatToSongPath(difficulty.toLowerCase());

		for (raw in mod.files)
		{
			if (raw == null)
				continue;
			var path:String = raw.replace('\\', '/');
			var lower:String = path.toLowerCase();
			if (!lower.endsWith('.json'))
				continue;
			if (lower.indexOf('chart') < 0 && lower.indexOf('/data/') < 0 && !lower.startsWith('data/') && lower.indexOf('songs/') < 0)
				continue;

			var fileName:String = lower.substr(lower.lastIndexOf('/') + 1);
			var score:Int = 0;

			if (diff.length > 0)
			{
				if (fileName == song + '-' + diff + '-chart.json')
					score += 260;
				if (fileName == song + '-' + diff + '.json')
					score += 240;
				if (fileName.indexOf(song + '-' + diff) == 0)
					score += 120;
			}

			if (fileName == song + '.json')
				score += 120;
			if (fileName == song + '-chart.json')
				score += 130;
			if (fileName.indexOf(song) == 0)
				score += 60;
			if (lower.indexOf('events.json') > -1)
				score -= 200;
			if (lower.indexOf('meta.json') > -1 || lower.indexOf('metadata') > -1 && lower.indexOf('chart') < 0)
				score -= 150;

			if (score > bestScore)
			{
				bestScore = score;
				best = path;
			}
		}

		return bestScore > 0 ? best : null;
	}

	public static function parseJson(raw:String):Dynamic
	{
		var text:String = raw.trim();
		while (text.length > 0 && (text.charAt(text.length - 1) == '\u0000' || text.charCodeAt(text.length - 1) < 32))
			text = text.substr(0, text.length - 1);

		try
		{
			return tjson.TJSON.parse(text);
		}
		catch (e:Dynamic) {}

		try
		{
			return haxe.Json.parse(text);
		}
		catch (e:Dynamic) {}

		return null;
	}

	public static function normalizeSong(song:String):String
	{
		if (song == null)
			return '';
		return Paths.formatToSongPath(song);
	}
}
