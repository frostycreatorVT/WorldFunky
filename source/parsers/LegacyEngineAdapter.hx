package parsers;

import core.EngineDetector;
import parsers.ChartModel.UniversalChart;

/**
 * Compatibility layer for the legacy chart formats used by Kade Engine,
 * Forever Engine, FPS Plus and YoshiCrafter Engine.
 *
 * All of them are Psych-like, but each one moved a few fields around; this
 * adapter normalizes those differences before handing the chart over to
 * `PsychAdapter`.
 */
class LegacyEngineAdapter
{
	public static function parse(raw:Dynamic, ?engine:String = null, ?source:String = '', ?chartName:String = null):UniversalChart
	{
		if (raw == null)
			return null;

		var normalized:Dynamic = raw;

		// Some legacy builds wrap the chart in a "songData" object.
		var songData:Dynamic = Reflect.field(raw, 'songData');
		if (songData != null && Reflect.isObject(songData))
			normalized = songData;

		var chart:UniversalChart = PsychAdapter.parse(normalized, engine == null ? EngineDetector.KADE : engine, source, chartName);
		if (chart == null)
			return null;

		var actualEngine:String = engine == null ? EngineDetector.KADE : engine;
		chart.engine = actualEngine;

		// Kade / FPS Plus use "player3" and "noteStyle".
		var player3:Dynamic = PsychAdapter.get(normalized, ['player3', 'gfVersion', 'gf']);
		if (player3 != null)
			chart.gfVersion = ChartModel.asString(player3, chart.gfVersion);

		var noteStyle:Dynamic = PsychAdapter.get(normalized, ['noteStyle', 'arrowSkin', 'arrowskin']);
		if (noteStyle != null)
			chart.arrowSkin = ChartModel.asString(noteStyle, chart.arrowSkin);

		var splashSkin:Dynamic = PsychAdapter.get(normalized, ['splashSkin', 'splashskin']);
		if (splashSkin != null)
			chart.splashSkin = ChartModel.asString(splashSkin, chart.splashSkin);

		// Forever stores the scroll speed as "scrollSpeed" and sometimes as a string.
		var scrollSpeed:Dynamic = PsychAdapter.get(normalized, ['scrollSpeed', 'speed']);
		if (scrollSpeed != null)
			chart.speed = ChartModel.asFloat(scrollSpeed, chart.speed);
		if (chart.speed <= 0)
			chart.speed = 1;

		var bpm:Dynamic = PsychAdapter.get(normalized, ['bpm']);
		if (bpm != null)
			chart.bpm = ChartModel.asFloat(bpm, chart.bpm);
		if (chart.bpm <= 0)
			chart.bpm = 100;

		var stage:Dynamic = PsychAdapter.get(normalized, ['stage']);
		if (stage != null)
			chart.stage = ChartModel.asString(stage, chart.stage);

		var needsVoices:Dynamic = PsychAdapter.get(normalized, ['needsVoices']);
		if (needsVoices != null)
			chart.needsVoices = ChartModel.asBool(needsVoices, chart.needsVoices);

		// YoshiCrafter / FPS Plus charts may nest sections inside "notes.sections".
		if (chart.sections.length == 0)
		{
			var notesContainer:Dynamic = PsychAdapter.get(normalized, ['notes']);
			if (notesContainer != null && Reflect.isObject(notesContainer) && !Std.isOfType(notesContainer, Array))
			{
				var converted:UniversalChart = CodenameAdapter.parse(normalized, null, source, chartName);
				if (converted != null && converted.sections.length > 0)
				{
					converted.engine = actualEngine;
					converted.player1 = chart.player1;
					converted.player2 = chart.player2;
					converted.gfVersion = chart.gfVersion;
					converted.speed = chart.speed;
					converted.bpm = chart.bpm;
					converted.stage = chart.stage;
					converted.arrowSkin = chart.arrowSkin;
					return converted;
				}
			}
		}

		// Forever / Kade events can also live in a sibling "events" object with a
		// "song" wrapper, which PsychAdapter already reads. Nothing else to do.
		return chart;
	}
}
