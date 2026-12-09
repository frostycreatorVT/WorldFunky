package parsers;

import backend.Section.SwagSection;
import backend.Song.SwagSong;
import core.EngineDetector;
import core.UniversalModLoader;
import parsers.ChartModel.UniversalChart;
import parsers.ChartModel.UniversalNote;
import parsers.ChartModel.UniversalSection;

/**
 * Compatibility facade for chart conversion.
 *
 * Some mods, HScript files and older forks call a `ChartConverter` helper to
 * turn a chart from another engine into the Psych `SwagSong` layout. World
 * Funky routes those calls through `UniversalChartParser` and `ChartModel` so
 * every supported format (V-Slice, P-Slice, Psych, Codename, Kade/Forever)
 * shares one code path.
 */
class ChartConverter
{
	/** Parses a raw chart string and converts it to the engine's SwagSong. */
	public static function convert(raw:String, ?engine:String = null, ?source:String = '', ?chartName:String = null, ?metaRaw:String = null,
			?difficulty:String = null):SwagSong
	{
		var chart:UniversalChart = fromRaw(raw, engine, source, chartName, metaRaw, difficulty);
		if (chart == null)
			return null;
		return toSwagSong(chart, chartName);
	}

	/** Parses a raw chart into the engine independent universal model. */
	public static function fromRaw(raw:String, ?engine:String = null, ?source:String = '', ?chartName:String = null, ?metaRaw:String = null,
			?difficulty:String = null):UniversalChart
	{
		return UniversalChartParser.parseText(raw, engine, source, chartName, metaRaw, difficulty);
	}

	/**
	 * Reads a chart from a native path, a virtual mod path or an embedded
	 * asset and converts it. Returns `null` when the file is missing.
	 */
	public static function convertFile(path:String, ?engine:String = null, ?chartName:String = null, ?difficulty:String = null):SwagSong
	{
		var chart:UniversalChart = readChart(path, engine, chartName, difficulty);
		if (chart == null)
			return null;
		return toSwagSong(chart, chartName);
	}

	/** Reads a chart file into the universal model. */
	public static function readChart(path:String, ?engine:String = null, ?chartName:String = null, ?difficulty:String = null):UniversalChart
	{
		if (path == null || path.length == 0)
			return null;

		var raw:String = UniversalModLoader.readPathText(path);
		if (raw == null || raw.length == 0)
			raw = Paths.getTextFromFile(path);
		if (raw == null || raw.length == 0)
			return null;

		var resolvedName:String = chartName != null ? chartName : fileName(path);
		var metaPath:String = UniversalChartParser.metadataPathFor(path);
		var metaRaw:String = null;
		if (metaPath != null)
			metaRaw = UniversalModLoader.readPathText(metaPath);
		if (metaRaw == null && metaPath != null)
			metaRaw = Paths.getTextFromFile(metaPath);

		return fromRaw(raw, engine, path, resolvedName, metaRaw, difficulty);
	}

	public static function toSwagSong(chart:UniversalChart, ?fallbackName:String = null):SwagSong
	{
		if (chart == null)
			return null;
		return ChartModel.toSwagSong(chart, fallbackName);
	}

	/**
	 * Converts an in-memory SwagSong back into the universal model. Useful for
	 * editor tools and plugin bridges that need engine independent data.
	 */
	public static function fromSwagSong(swag:SwagSong, ?engine:String = null, ?source:String = ''):UniversalChart
	{
		if (swag == null)
			return null;

		var chart:UniversalChart = ChartModel.create(swag.song);
		chart.bpm = swag.bpm > 0 ? swag.bpm : 100;
		chart.speed = swag.speed > 0 ? swag.speed : 1;
		chart.player1 = swag.player1;
		chart.player2 = swag.player2;
		chart.gfVersion = swag.gfVersion;
		chart.stage = swag.stage;
		chart.needsVoices = swag.needsVoices;
		chart.engine = engine == null ? EngineDetector.PSYCH_07 : engine;
		chart.source = source;
		chart.arrowSkin = swag.arrowSkin;
		chart.splashSkin = swag.splashSkin;
		chart.difficulty = swag.chartDifficulty == null ? 'normal' : swag.chartDifficulty;
		chart.nativeExtreme = swag.nativeErect == true;
		if (swag.events != null)
			for (event in swag.events)
				chart.events.push(cast event);

		if (swag.notes == null)
			return chart;

		for (section in swag.notes)
		{
			if (section == null)
				continue;
			var converted:UniversalSection = ChartModel.section(0, section.mustHitSection);
			converted.altAnim = section.altAnim;
			converted.gfSection = section.gfSection;
			converted.bpm = section.bpm;
			converted.changeBPM = section.changeBPM;

			if (section.sectionNotes != null)
			{
				for (rawNote in section.sectionNotes)
				{
					if (rawNote == null || !Std.isOfType(rawNote, Array))
						continue;
					var data:Array<Dynamic> = cast rawNote;
					var note:UniversalNote =
					{
						time: ChartModel.asFloat(data[0], 0),
						data: ChartModel.asInt(data[1], 0),
						sustain: ChartModel.asFloat(data[2], 0),
						type: data.length > 3 ? ChartModel.asString(data[3]) : '',
						player: 0
					};
					converted.notes.push(note);
				}
			}

			chart.sections.push(converted);
		}

		ChartModel.sortNotes(chart);
		return chart;
	}

	static function fileName(path:String):String
	{
		if (path == null)
			return 'Unknown';
		var normalized:String = path.replace('\\', '/');
		var name:String = normalized.substr(normalized.lastIndexOf('/') + 1);
		var dot:Int = name.lastIndexOf('.');
		if (dot > 0)
			name = name.substr(0, dot);
		return name.length > 0 ? name : 'Unknown';
	}
}
