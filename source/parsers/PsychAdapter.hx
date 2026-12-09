package parsers;

import core.EngineDetector;
import parsers.ChartModel.UniversalChart;
import parsers.ChartModel.UniversalNote;
import parsers.ChartModel.UniversalSection;

/**
 * Reader for the chart format shared by Psych Engine 0.5/0.6/0.7/1.0 and by
 * every fork that kept the `{ "song": { ... } }` layout.
 */
class PsychAdapter
{
	public static function parse(raw:Dynamic, ?engine:String = null, ?source:String = '', ?chartName:String = null):UniversalChart
	{
		if (raw == null)
			return null;

		var data:Dynamic = Reflect.field(raw, 'song');
		if (data == null || !Reflect.isObject(data) || Reflect.field(data, 'notes') == null)
			data = raw;

		var chart:UniversalChart = ChartModel.create(chartName != null ? chartName : ChartModel.asString(Reflect.field(data, 'song'), 'Unknown'));
		chart.engine = engine == null ? EngineDetector.PSYCH_07 : engine;
		chart.source = source;

		chart.bpm = ChartModel.asFloat(get(data, ['bpm']), 100);
		if (chart.bpm <= 0)
			chart.bpm = 100;
		chart.speed = ChartModel.asFloat(get(data, ['speed', 'scrollSpeed']), 1);
		if (chart.speed <= 0)
			chart.speed = 1;

		chart.player1 = ChartModel.asString(get(data, ['player1', 'player']), 'bf');
		chart.player2 = ChartModel.asString(get(data, ['player2', 'opponent']), 'dad');
		chart.gfVersion = ChartModel.asString(get(data, ['gfVersion', 'player3', 'gf']), 'gf');
		chart.stage = ChartModel.asString(get(data, ['stage']), '');
		chart.needsVoices = ChartModel.asBool(get(data, ['needsVoices']), true);
		chart.arrowSkin = optionalString(get(data, ['arrowSkin']));
		chart.splashSkin = optionalString(get(data, ['splashSkin']));
		chart.difficulty = ChartModel.asString(get(data, ['difficulty']), 'normal');

		var sections:Array<Dynamic> = cast get(data, ['notes', 'sections']);
		if (sections == null)
			sections = [];

		var time:Float = 0;
		for (rawSection in sections)
		{
			if (rawSection == null)
				continue;
			var section:UniversalSection = ChartModel.section(time, ChartModel.asBool(get(rawSection, ['mustHitSection', 'mustHit']), true));
			section.altAnim = ChartModel.asBool(get(rawSection, ['altAnim']), false);
			section.gfSection = ChartModel.asBool(get(rawSection, ['gfSection']), false);
			section.bpm = ChartModel.asFloat(get(rawSection, ['bpm']), chart.bpm);
			section.changeBPM = ChartModel.asBool(get(rawSection, ['changeBPM']), false);

			var beats:Float = ChartModel.asFloat(get(rawSection, ['sectionBeats']), 4);
			if (beats <= 0)
				beats = 4;
			time += (60 / (section.changeBPM && section.bpm > 0 ? section.bpm : chart.bpm)) * 1000 * beats;

			var sectionNotes:Array<Dynamic> = cast get(rawSection, ['sectionNotes', 'notes']);
			if (sectionNotes == null)
				sectionNotes = [];

			for (rawNote in sectionNotes)
			{
				if (rawNote == null)
					continue;
				var noteTime:Float = 0;
				var noteData:Int = 0;
				var sustain:Float = 0;
				var noteType:String = '';

				if (Std.isOfType(rawNote, Array))
				{
					var values:Array<Dynamic> = cast rawNote;
					noteTime = ChartModel.asFloat(values[0], 0);
					noteData = ChartModel.asInt(values[1], 0);
					sustain = ChartModel.asFloat(values[2], 0);
					if (values.length > 3)
						noteType = ChartModel.asString(values[3], '');

					// Negative note data stores an inline event (pre-0.5 charts).
					if (noteData < 0 && values.length > 3)
					{
						var eventName:String = ChartModel.asString(values[2], '');
						var value1:String = ChartModel.asString(values[3], '');
						var value2:String = values.length > 4 ? ChartModel.asString(values[4], '') : '';
						addEvent(chart, noteTime, eventName, value1, value2);
						continue;
					}
				}
				else
				{
					noteTime = ChartModel.asFloat(get(rawNote, ['strumTime', 'time', 't']), 0);
					noteData = ChartModel.asInt(get(rawNote, ['noteData', 'data', 'd']), 0);
					sustain = ChartModel.asFloat(get(rawNote, ['sustainLength', 'sustain', 'sus', 's']), 0);
					noteType = ChartModel.asString(get(rawNote, ['noteType', 'type', 'k']), '');
				}

				if (noteData < 0)
					continue;
				if (noteType == null)
					noteType = '';

				var note:UniversalNote =
				{
					time: noteTime,
					data: noteData % 8,
					sustain: sustain,
					type: noteType,
					player: noteData > 3 ? 1 : 0
				};
				section.notes.push(note);
			}

			chart.sections.push(section);
		}

		var events:Array<Dynamic> = cast get(data, ['events']);
		if (events != null)
		{
			for (rawEvent in events)
			{
				if (rawEvent == null)
					continue;
				var eventTime:Float = 0;
				var subEvents:Array<Dynamic> = null;

				if (Std.isOfType(rawEvent, Array))
				{
					var values:Array<Dynamic> = cast rawEvent;
					eventTime = ChartModel.asFloat(values[0], 0);
					subEvents = cast (values.length > 1 ? values[1] : null);
				}
				else
				{
					eventTime = ChartModel.asFloat(get(rawEvent, ['time', 't', 'strumTime']), 0);
					subEvents = cast get(rawEvent, ['events', 'subEvents', 'e']);
				}

				if (subEvents == null)
					continue;
				for (sub in subEvents)
				{
					if (sub == null)
						continue;
					var name:String = '';
					var value1:String = '';
					var value2:String = '';
					if (Std.isOfType(sub, Array))
					{
						var values:Array<Dynamic> = cast sub;
						name = ChartModel.asString(values[0], '');
						value1 = values.length > 1 ? ChartModel.asString(values[1], '') : '';
						value2 = values.length > 2 ? ChartModel.asString(values[2], '') : '';
					}
					else
					{
						name = ChartModel.asString(get(sub, ['name', 'event', 'e']), '');
						value1 = ChartModel.asString(get(sub, ['value1', 'v1', 'v']), '');
						value2 = ChartModel.asString(get(sub, ['value2', 'v2']), '');
					}
					if (name.length > 0)
						addEvent(chart, eventTime, name, value1, value2);
				}
			}
		}

		return chart;
	}

	public static function addEvent(chart:UniversalChart, time:Float, name:String, value1:String, value2:String):Void
	{
		if (name == null || name.length == 0)
			return;
		for (existing in chart.events)
		{
			if (Math.abs(ChartModel.asFloat(existing[0], -99999) - time) < 0.001)
			{
				var list:Array<Dynamic> = cast existing[1];
				list.push([name, value1, value2]);
				return;
			}
		}
		chart.events.push([time, [[name, value1, value2]]]);
	}

	public static function get(data:Dynamic, fields:Array<String>):Dynamic
	{
		if (data == null)
			return null;
		for (field in fields)
		{
			var value:Dynamic = Reflect.field(data, field);
			if (value != null)
				return value;
		}
		return null;
	}

	static function optionalString(value:Dynamic):String
	{
		if (value == null)
			return null;
		var text:String = Std.string(value);
		return text.length > 0 ? text : null;
	}
}
