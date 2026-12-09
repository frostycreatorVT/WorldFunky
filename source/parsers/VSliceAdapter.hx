package parsers;

import core.EngineDetector;
import parsers.ChartModel.UniversalChart;
import parsers.ChartModel.UniversalNote;
import parsers.ChartModel.UniversalSection;

/**
 * Reader for V-Slice / P-Slice charts (`<song>-chart.json` + `<song>-metadata.json`).
 *
 * Both the pre-1.0 `{song:{...}}` layout and the modern
 * `{notes:{bpm, speed, sections:[...]}}` layout are supported.
 */
class VSliceAdapter
{
	public static function parse(raw:Dynamic, ?metadata:Dynamic = null, ?engine:String = null, ?source:String = '', ?chartName:String = null, ?difficulty:String = null):UniversalChart
	{
		if (raw == null && metadata == null)
			return null;

		var meta:Dynamic = metadata;
		if (meta == null && raw != null)
		{
			var maybeMeta:Dynamic = PsychAdapter.get(raw, ['metadata', 'meta']);
			if (maybeMeta != null)
				meta = maybeMeta;
		}

		var name:String = chartName != null ? chartName : '';
		if ((name == null || name.length == 0) && meta != null)
			name = ChartModel.asString(PsychAdapter.get(meta, ['songName', 'title', 'name', 'song']), '');
		if ((name == null || name.length == 0) && raw != null)
			name = ChartModel.asString(PsychAdapter.get(raw, ['songName', 'song', 'name']), 'Unknown');

		var chart:UniversalChart = ChartModel.create(name);
		chart.engine = engine == null ? EngineDetector.VSLICE : engine;
		chart.source = source;
		// Set before scrollSpeed variations are resolved.
		if (difficulty != null && difficulty.length > 0)
			chart.difficulty = difficulty.toLowerCase();

		var container:Dynamic = raw;

		if (container != null)
		{
			var legacySong:Dynamic = Reflect.field(container, 'song');
			if (legacySong != null && Reflect.isObject(legacySong) && Reflect.field(legacySong, 'notes') != null)
			{
				var converted:UniversalChart = PsychAdapter.parse(container, chart.engine, source, name);
				if (converted != null && difficulty != null && difficulty.length > 0)
					converted.difficulty = difficulty.toLowerCase();
				if (converted != null && metadata == null)
					return converted;
				container = legacySong;
			}
		}

		var notesContainer:Dynamic = container != null ? PsychAdapter.get(container, ['notes']) : null;

		// Some conversions bundle every difficulty in one file:
		// `notes: { easy: {...}, normal: {...}, erect: {...} }`.
		// Pick the requested variant before reading bpm/sections.
		if (notesContainer != null && Reflect.isObject(notesContainer) && !Std.isOfType(notesContainer, Array))
		{
			var directSections:Dynamic = PsychAdapter.get(notesContainer, ['sections', 'notes']);
			if (directSections == null)
			{
				var variant:Dynamic = selectDifficultyVariant(notesContainer, chart.difficulty);
				if (variant != null)
					notesContainer = variant;
			}
		}

		chart.bpm = 100;
		chart.speed = 1;

		var sectionsSource:Array<Dynamic> = null;

		if (notesContainer != null && Reflect.isObject(notesContainer) && !Std.isOfType(notesContainer, Array))
		{
			chart.bpm = ChartModel.asFloat(PsychAdapter.get(notesContainer, ['bpm']), 100);
			chart.speed = ChartModel.asFloat(PsychAdapter.get(notesContainer, ['speed', 'scrollSpeed']), 1);
			sectionsSource = cast PsychAdapter.get(notesContainer, ['sections', 'notes']);
		}
		else if (Std.isOfType(notesContainer, Array))
		{
			sectionsSource = cast notesContainer;
		}

		if (container != null)
		{
			if (chart.bpm <= 0)
				chart.bpm = ChartModel.asFloat(PsychAdapter.get(container, ['bpm']), 100);
			if (chart.speed <= 0)
				chart.speed = ChartModel.asFloat(PsychAdapter.get(container, ['speed']), 1);
		}

		var scrollSpeed:Dynamic = container != null ? PsychAdapter.get(container, ['scrollSpeed']) : null;
		if (scrollSpeed != null)
		{
			if (Reflect.isObject(scrollSpeed) && !Std.isOfType(scrollSpeed, Array))
			{
				var variations:Dynamic = scrollSpeed;
				var variation:String = chart.difficulty;
				var value:Dynamic = Reflect.field(variations, variation);
				if (value == null && variation == 'nightmare')
					value = Reflect.field(variations, 'erect');
				if (value == null)
					value = PsychAdapter.get(variations, ['normal', 'default']);
				if (value != null)
					chart.speed = ChartModel.asFloat(value, chart.speed);
			}
			else
			{
				chart.speed = ChartModel.asFloat(scrollSpeed, chart.speed);
			}
		}

		if (chart.bpm <= 0)
			chart.bpm = 100;
		if (chart.speed <= 0)
			chart.speed = 1;

		var characters:Dynamic = meta != null ? PsychAdapter.get(meta, ['characters', 'playData']) : null;
		if (characters != null)
		{
			chart.player1 = ChartModel.asString(PsychAdapter.get(characters, ['player', 'player1', 'bf']), 'bf');
			chart.player2 = ChartModel.asString(PsychAdapter.get(characters, ['opponent', 'player2', 'dad']), 'dad');
			chart.gfVersion = ChartModel.asString(PsychAdapter.get(characters, ['girlfriend', 'gf', 'player3']), 'gf');
		}

		chart.player1 = ChartModel.asString(PsychAdapter.get(meta, ['player1']), chart.player1);
		chart.player2 = ChartModel.asString(PsychAdapter.get(meta, ['player2']), chart.player2);
		chart.gfVersion = ChartModel.asString(PsychAdapter.get(meta, ['gfVersion', 'player3', 'gf']), chart.gfVersion);
		chart.stage = ChartModel.asString(PsychAdapter.get(meta, ['stage']), '');
		if (meta != null)
		{
			chart.arrowSkin = optionalString(PsychAdapter.get(meta, ['noteStyle', 'arrowSkin']));
			var needsVoices:Dynamic = PsychAdapter.get(meta, ['needsVoices']);
			if (needsVoices != null)
				chart.needsVoices = ChartModel.asBool(needsVoices, true);
		}
		if (container != null)
		{
			chart.player1 = ChartModel.asString(PsychAdapter.get(container, ['player1']), chart.player1);
			chart.player2 = ChartModel.asString(PsychAdapter.get(container, ['player2']), chart.player2);
			chart.gfVersion = ChartModel.asString(PsychAdapter.get(container, ['gfVersion', 'player3']), chart.gfVersion);
			var containerStage:Dynamic = PsychAdapter.get(container, ['stage']);
			if (containerStage != null)
				chart.stage = ChartModel.asString(containerStage, chart.stage);
			var containerVoices:Dynamic = PsychAdapter.get(container, ['needsVoices']);
			if (containerVoices != null)
				chart.needsVoices = ChartModel.asBool(containerVoices, chart.needsVoices);
		}

		if (sectionsSource == null)
			sectionsSource = [];

		var bpmChanges:Array<{time:Float, bpm:Float}> = readBpmChanges(notesContainer);
		if (bpmChanges.length == 0)
			bpmChanges = readBpmChanges(container);
		if (bpmChanges.length > 0 && bpmChanges[0].time <= 0 && bpmChanges[0].bpm > 0)
			chart.bpm = bpmChanges[0].bpm;

		var time:Float = 0;
		var lastBpm:Float = chart.bpm;
		for (rawSection in sectionsSource)
		{
			if (rawSection == null)
				continue;

			var mustHit:Bool = ChartModel.asBool(PsychAdapter.get(rawSection, ['mustHitSection', 'mustHit']), true);
			var section:UniversalSection = ChartModel.section(time, mustHit);
			section.altAnim = ChartModel.asBool(PsychAdapter.get(rawSection, ['altAnim']), false);
			section.gfSection = ChartModel.asBool(PsychAdapter.get(rawSection, ['gfSection']), false);

			var activeBpm:Float = bpmAt(bpmChanges, time, lastBpm);
			var rawBpm:Dynamic = PsychAdapter.get(rawSection, ['bpm']);
			var sectionBpm:Float = rawBpm == null ? activeBpm : ChartModel.asFloat(rawBpm, activeBpm);
			if (sectionBpm <= 0)
				sectionBpm = activeBpm;
			section.bpm = sectionBpm;
			section.changeBPM = ChartModel.asBool(PsychAdapter.get(rawSection, ['changeBPM']), false)
				|| Math.abs(sectionBpm - lastBpm) > 0.001;

			var beats:Float = ChartModel.asFloat(PsychAdapter.get(rawSection, ['sectionBeats', 'beats']), 4);
			if (beats <= 0)
				beats = 4;
			time += (60 / sectionBpm) * 1000 * beats;
			lastBpm = sectionBpm;

			var sectionNotes:Array<Dynamic> = cast PsychAdapter.get(rawSection, ['sectionNotes', 'notes']);
			if (sectionNotes != null)
			{
				for (rawNote in sectionNotes)
				{
					if (rawNote == null)
						continue;
					var note:UniversalNote = readNote(rawNote);
					if (note != null)
						section.notes.push(note);
				}
			}
			chart.sections.push(section);
		}

		var events:Array<Dynamic> = container != null ? cast PsychAdapter.get(container, ['events']) : null;
		if (events != null)
		{
			for (rawEvent in events)
			{
				if (rawEvent == null)
					continue;
				var eventTime:Float = ChartModel.asFloat(PsychAdapter.get(rawEvent, ['t', 'time', 'strumTime']), 0);
				var eventName:String = ChartModel.asString(PsychAdapter.get(rawEvent, ['e', 'event', 'name']), '');
				if (eventName.length == 0)
					continue;
				var values:Dynamic = PsychAdapter.get(rawEvent, ['v', 'value', 'values']);
				var pair:Array<String> = eventValues(eventName, values);
				PsychAdapter.addEvent(chart, eventTime, translateEventName(eventName), pair[0], pair[1]);
			}
		}

		return chart;
	}

	/**
	 * Selects the requested difficulty from a bundled
	 * `notes: { easy: {...}, normal: {...} }` object.
	 */
	static function selectDifficultyVariant(map:Dynamic, difficulty:String):Dynamic
	{
		if (map == null)
			return null;

		var keys:Array<String> = [];
		if (difficulty != null && difficulty.length > 0)
			keys.push(difficulty.toLowerCase());
		keys.push('nightmare');
		keys.push('erect');
		keys.push('hard');
		keys.push('normal');
		keys.push('easy');

		for (key in keys)
		{
			if (!Reflect.hasField(map, key))
				continue;
			var value:Dynamic = Reflect.field(map, key);
			if (value == null || !Reflect.isObject(value) || Std.isOfType(value, Array))
				continue;
			if (PsychAdapter.get(value, ['sections', 'notes', 'timeChanges', 'bpm']) != null)
				return value;
		}
		return null;
	}

	/** Reads V-Slice `timeChanges` arrays into absolute millisecond entries. */
	static function readBpmChanges(source:Dynamic):Array<{time:Float, bpm:Float}>
	{
		var result:Array<{time:Float, bpm:Float}> = [];
		if (source == null)
			return result;

		var raw:Dynamic = PsychAdapter.get(source, ['timeChanges', 'bpmChanges', 'bpmChangeMap']);
		if (!Std.isOfType(raw, Array))
			return result;

		for (entry in cast(raw, Array<Dynamic>))
		{
			if (entry == null)
				continue;
			var t:Float = ChartModel.asFloat(PsychAdapter.get(entry, ['t', 'time', 'songTime', 'startTime']), -1);
			var bpm:Float = ChartModel.asFloat(PsychAdapter.get(entry, ['bpm', 'value']), 0);
			if (t < 0 || bpm <= 0)
				continue;
			result.push({time: t, bpm: bpm});
		}
		result.sort(function(a, b) return a.time < b.time ? -1 : (a.time > b.time ? 1 : 0));
		return result;
	}

	/** Current BPM at an absolute song position. */
	static function bpmAt(changes:Array<{time:Float, bpm:Float}>, time:Float, fallback:Float):Float
	{
		var current:Float = fallback > 0 ? fallback : 100;
		for (change in changes)
		{
			if (change.time > time + 0.5)
				break;
			current = change.bpm;
		}
		return current > 0 ? current : 100;
	}

	static function readNote(rawNote:Dynamic):UniversalNote
	{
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
			noteTime = ChartModel.asFloat(PsychAdapter.get(rawNote, ['t', 'time', 'strumTime']), 0);
			noteData = ChartModel.asInt(PsychAdapter.get(rawNote, ['d', 'data', 'noteData']), 0);
			sustain = ChartModel.asFloat(PsychAdapter.get(rawNote, ['sus', 'sustainLength', 'sustain', 'l']), 0);
			noteType = ChartModel.asString(PsychAdapter.get(rawNote, ['k', 'type', 'noteType']), '');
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

	/**
	 * V-Slice events use a named parameter object. This converts the common
	 * ones into Psych style `value1`/`value2` pairs.
	 */
	public static function eventValues(name:String, values:Dynamic):Array<String>
	{
		var v1:String = '';
		var v2:String = '';
		if (values == null)
			return [v1, v2];

		if (!Reflect.isObject(values) || Std.isOfType(values, Array))
			return [ChartModel.asString(values, ''), ''];

		switch (name)
		{
			case 'Change Character':
				v1 = ChartModel.asString(PsychAdapter.get(values, ['char', 'character', 'target', 'who']), '0');
				v2 = ChartModel.asString(PsychAdapter.get(values, ['to', 'character', 'name']), '');
			case 'Play Animation':
				// Psych expects value1 = animation name, value2 = target character,
				// while V-Slice stores the target first.
				v1 = ChartModel.asString(PsychAdapter.get(values, ['anim', 'animation', 'name']), '');
				v2 = ChartModel.asString(PsychAdapter.get(values, ['target', 'char', 'character']), '');
			case 'Camera Follow Pos' | 'Focus Camera':
				v1 = ChartModel.asString(PsychAdapter.get(values, ['x']), '');
				v2 = ChartModel.asString(PsychAdapter.get(values, ['y']), '');
			case 'Add Camera Zoom' | 'Zoom Camera':
				v1 = ChartModel.asString(PsychAdapter.get(values, ['zoom', 'amount']), '');
				v2 = ChartModel.asString(PsychAdapter.get(values, ['duration', 'time']), '');
			case 'Play Sound':
				v1 = ChartModel.asString(PsychAdapter.get(values, ['sound', 'name']), '');
				v2 = ChartModel.asString(PsychAdapter.get(values, ['volume']), '1');
			case 'Change Scroll Speed':
				v1 = ChartModel.asString(PsychAdapter.get(values, ['speed']), '');
				v2 = ChartModel.asString(PsychAdapter.get(values, ['duration', 'time']), '');
			case 'Screen Shake':
				v1 = ChartModel.asString(PsychAdapter.get(values, ['duration', 'time']), '0.5');
				v2 = ChartModel.asString(PsychAdapter.get(values, ['intensity', 'strength']), '0.05');
			case 'Set Camera Bop':
				v1 = ChartModel.asString(PsychAdapter.get(values, ['intensity', 'rate']), '');
			case 'Hey!':
				v1 = ChartModel.asString(PsychAdapter.get(values, ['char', 'character']), '1');
			case 'Play Video':
				v1 = ChartModel.asString(PsychAdapter.get(values, ['video', 'path', 'name']), '');
			case 'Kill Henchmen':
				v1 = '';

			default:
				v1 = ChartModel.asString(PsychAdapter.get(values, ['value1', 'v1', 'value', 'x', 'name']), '');
				v2 = ChartModel.asString(PsychAdapter.get(values, ['value2', 'v2', 'y']), '');
				if (v1.length == 0)
				{
					var fields:Array<String> = Reflect.fields(values);
					for (field in fields)
					{
						var value:Dynamic = Reflect.field(values, field);
						if (Std.isOfType(value, String) || Std.isOfType(value, Int) || Std.isOfType(value, Float))
						{
							if (v1.length == 0)
								v1 = Std.string(value);
							else if (v2.length == 0)
								v2 = Std.string(value);
						}
					}
				}
		}
		return [v1, v2];
	}

	public static function translateEventName(name:String):String
	{
		return switch (name)
		{
			case 'Focus Camera': 'Camera Follow Pos';
			case 'Zoom Camera': 'Add Camera Zoom';
			case 'Camera Zoom': 'Add Camera Zoom';
			default: name;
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
