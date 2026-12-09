package parsers;

import core.EngineDetector;
import parsers.ChartModel.UniversalChart;
import parsers.ChartModel.UniversalNote;
import parsers.ChartModel.UniversalSection;

/**
 * Reader for Codename Engine charts (`songs/<song>/chart.json` + `meta.json`).
 *
 * Codename went through a few chart revisions; the parser accepts both the
 * object based note format and the Psych style `sectionNotes` arrays.
 */
class CodenameAdapter
{
	public static function parse(raw:Dynamic, ?metadata:Dynamic = null, ?source:String = '', ?chartName:String = null):UniversalChart
	{
		if (raw == null && metadata == null)
			return null;

		var name:String = chartName != null ? chartName : '';
		if ((name == null || name.length == 0) && metadata != null)
			name = ChartModel.asString(PsychAdapter.get(metadata, ['name', 'title', 'songName', 'song']), '');
		if ((name == null || name.length == 0) && raw != null)
			name = ChartModel.asString(PsychAdapter.get(raw, ['song', 'name', 'title']), 'Unknown');

		var data:Dynamic = raw;
		if (data != null)
		{
			var wrapped:Dynamic = Reflect.field(data, 'song');
			if (wrapped != null && Reflect.isObject(wrapped) && Reflect.field(wrapped, 'notes') != null)
				data = wrapped;
		}

		var chart:UniversalChart = ChartModel.create(name);
		chart.engine = EngineDetector.CODENAME;
		chart.source = source;

		chart.bpm = ChartModel.asFloat(PsychAdapter.get(data, ['bpm']), 100);
		if (metadata != null && chart.bpm <= 0)
			chart.bpm = ChartModel.asFloat(PsychAdapter.get(metadata, ['bpm']), 100);
		if (chart.bpm <= 0)
			chart.bpm = 100;

		chart.speed = ChartModel.asFloat(PsychAdapter.get(data, ['speed', 'scrollSpeed']), 1);
		if (metadata != null && chart.speed <= 0)
			chart.speed = ChartModel.asFloat(PsychAdapter.get(metadata, ['speed', 'scrollSpeed']), 1);
		if (chart.speed <= 0)
			chart.speed = 1;

		chart.player1 = ChartModel.asString(PsychAdapter.get(data, ['player1', 'player', 'bf']), 'bf');
		chart.player2 = ChartModel.asString(PsychAdapter.get(data, ['player2', 'opponent', 'dad']), 'dad');
		chart.gfVersion = ChartModel.asString(PsychAdapter.get(data, ['gfVersion', 'player3', 'gf']), 'gf');
		chart.stage = ChartModel.asString(PsychAdapter.get(data, ['stage']), '');

		if (metadata != null)
		{
			chart.player1 = ChartModel.asString(PsychAdapter.get(metadata, ['player1', 'player', 'bf']), chart.player1);
			chart.player2 = ChartModel.asString(PsychAdapter.get(metadata, ['player2', 'opponent', 'dad']), chart.player2);
			chart.gfVersion = ChartModel.asString(PsychAdapter.get(metadata, ['gfVersion', 'player3', 'gf']), chart.gfVersion);
			var metaStage:Dynamic = PsychAdapter.get(metadata, ['stage']);
			if (metaStage != null)
				chart.stage = ChartModel.asString(metaStage, chart.stage);

			var characters:Dynamic = PsychAdapter.get(metadata, ['characters']);
			if (characters != null)
			{
				chart.player1 = ChartModel.asString(PsychAdapter.get(characters, ['player', 'player1', 'bf']), chart.player1);
				chart.player2 = ChartModel.asString(PsychAdapter.get(characters, ['opponent', 'player2', 'dad']), chart.player2);
				chart.gfVersion = ChartModel.asString(PsychAdapter.get(characters, ['girlfriend', 'gf', 'player3']), chart.gfVersion);
			}

			var metaVoices:Dynamic = PsychAdapter.get(metadata, ['needsVoices']);
			if (metaVoices != null)
				chart.needsVoices = ChartModel.asBool(metaVoices, true);
		}

		var dataVoices:Dynamic = PsychAdapter.get(data, ['needsVoices']);
		if (dataVoices != null)
			chart.needsVoices = ChartModel.asBool(dataVoices, chart.needsVoices);

		chart.arrowSkin = optionalString(PsychAdapter.get(data, ['arrowSkin', 'noteStyle']));
		if (chart.arrowSkin == null && metadata != null)
			chart.arrowSkin = optionalString(PsychAdapter.get(metadata, ['noteStyle', 'arrowSkin']));

		var sectionsSource:Array<Dynamic> = cast PsychAdapter.get(data, ['notes', 'sections']);
		if (sectionsSource == null)
			sectionsSource = [];

		var time:Float = 0;
		for (rawSection in sectionsSource)
		{
			if (rawSection == null)
				continue;

			if (!Reflect.isObject(rawSection) || Std.isOfType(rawSection, Array))
				continue;

			var mustHit:Bool = ChartModel.asBool(PsychAdapter.get(rawSection, ['mustHitSection', 'mustHit', 'mustPress']), true);
			var section:UniversalSection = ChartModel.section(time, mustHit);
			section.altAnim = ChartModel.asBool(PsychAdapter.get(rawSection, ['altAnim']), false);
			section.gfSection = ChartModel.asBool(PsychAdapter.get(rawSection, ['gfSection']), false);
			section.bpm = ChartModel.asFloat(PsychAdapter.get(rawSection, ['bpm']), chart.bpm);
			section.changeBPM = ChartModel.asBool(PsychAdapter.get(rawSection, ['changeBPM']), false);

			var beats:Float = ChartModel.asFloat(PsychAdapter.get(rawSection, ['sectionBeats', 'beats', 'length']), 4);
			if (beats <= 0)
				beats = 4;
			time += (60 / (section.changeBPM && section.bpm > 0 ? section.bpm : chart.bpm)) * 1000 * beats;

			var sectionNotes:Array<Dynamic> = cast PsychAdapter.get(rawSection, ['sectionNotes', 'notes']);
			if (sectionNotes != null)
			{
				for (rawNote in sectionNotes)
				{
					var note:UniversalNote = readNote(rawNote);
					if (note != null)
						section.notes.push(note);
				}
			}
			chart.sections.push(section);
		}

		var events:Array<Dynamic> = cast PsychAdapter.get(data, ['events']);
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
					eventTime = ChartModel.asFloat(PsychAdapter.get(rawEvent, ['time', 't', 'strumTime']), 0);
					var eventName:String = ChartModel.asString(PsychAdapter.get(rawEvent, ['name', 'event', 'e']), '');
					if (eventName.length > 0)
					{
						var v1:String = ChartModel.asString(PsychAdapter.get(rawEvent, ['value1', 'v1']), '');
						var v2:String = ChartModel.asString(PsychAdapter.get(rawEvent, ['value2', 'v2']), '');
						var values:Dynamic = PsychAdapter.get(rawEvent, ['v', 'values']);
						if (values != null)
						{
							var pair:Array<String> = VSliceAdapter.eventValues(eventName, values);
							if (v1.length == 0)
								v1 = pair[0];
							if (v2.length == 0)
								v2 = pair[1];
						}
						PsychAdapter.addEvent(chart, eventTime, VSliceAdapter.translateEventName(eventName), v1, v2);
					}
				}

				if (subEvents == null)
					continue;

				for (sub in subEvents)
				{
					if (sub == null)
						continue;
					var name:String = '';
					var v1:String = '';
					var v2:String = '';
					if (Std.isOfType(sub, Array))
					{
						var values:Array<Dynamic> = cast sub;
						name = ChartModel.asString(values[0], '');
						v1 = values.length > 1 ? ChartModel.asString(values[1], '') : '';
						v2 = values.length > 2 ? ChartModel.asString(values[2], '') : '';
					}
					else
					{
						name = ChartModel.asString(PsychAdapter.get(sub, ['name', 'event', 'e']), '');
						v1 = ChartModel.asString(PsychAdapter.get(sub, ['value1', 'v1']), '');
						v2 = ChartModel.asString(PsychAdapter.get(sub, ['value2', 'v2']), '');
					}
					if (name.length > 0)
						PsychAdapter.addEvent(chart, eventTime, VSliceAdapter.translateEventName(name), v1, v2);
				}
			}
		}

		return chart;
	}

	public static function readNote(rawNote:Dynamic):UniversalNote
	{
		if (rawNote == null)
			return null;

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
		}
		else
		{
			noteTime = ChartModel.asFloat(PsychAdapter.get(rawNote, ['time', 't', 'strumTime']), 0);
			noteData = ChartModel.asInt(PsychAdapter.get(rawNote, ['data', 'd', 'noteData', 'direction']), 0);
			sustain = ChartModel.asFloat(PsychAdapter.get(rawNote, ['sustainLength', 'sus', 'sustain', 'length', 's']), 0);
			noteType = ChartModel.asString(PsychAdapter.get(rawNote, ['type', 'k', 'noteType', 'kind']), '');
		}

		if (noteData < 0)
			return null;
		if (noteType == null)
			noteType = '';

		return
		{
			time: noteTime,
			data: noteData % 8,
			sustain: sustain,
			type: noteType,
			player: noteData > 3 ? 1 : 0
		};
	}

	static function optionalString(value:Dynamic):String
	{
		if (value == null)
			return null;
		var text:String = Std.string(value);
		return text.length > 0 ? text : null;
	}
}
