package parsers;

import backend.Section.SwagSection;
import backend.Song.SwagSong;

typedef UniversalNote =
{
	var time:Float;
	var data:Int;
	var sustain:Float;
	var type:String;
	var player:Int;
};

typedef UniversalSection =
{
	var startTime:Float;
	var mustHit:Bool;
	var altAnim:Bool;
	var gfSection:Bool;
	var bpm:Float;
	var changeBPM:Bool;
	var notes:Array<UniversalNote>;
};

typedef UniversalChart =
{
	var song:String;
	var bpm:Float;
	var speed:Float;
	var player1:String;
	var player2:String;
	var gfVersion:String;
	var stage:String;
	var needsVoices:Bool;
	var sections:Array<UniversalSection>;
	var events:Array<Array<Dynamic>>;
	var engine:String;
	var source:String;
	var difficulty:String;
	var nativeExtreme:Bool;
	var arrowSkin:String;
	var splashSkin:String;
};

/**
 * Engine independent chart representation. Every adapter converts its source
 * format into this model and `toSwagSong` converts it back into the structure
 * `PlayState` already knows how to consume.
 */
class ChartModel
{
	public static function create(?song:String = 'Unknown'):UniversalChart
	{
		return
		{
			song: song,
			bpm: 100,
			speed: 1,
			player1: 'bf',
			player2: 'dad',
			gfVersion: 'gf',
			stage: '',
			needsVoices: true,
			sections: [],
			events: [],
			engine: core.EngineDetector.UNKNOWN,
			source: '',
			difficulty: 'normal',
			nativeExtreme: false,
			arrowSkin: null,
			splashSkin: null
		};
	}

	public static function section(startTime:Float, mustHit:Bool):UniversalSection
	{
		return
		{
			startTime: startTime,
			mustHit: mustHit,
			altAnim: false,
			gfSection: false,
			bpm: 0,
			changeBPM: false,
			notes: []
		};
	}

	public static function clone(chart:UniversalChart):UniversalChart
	{
		var copy:UniversalChart =
		{
			song: chart.song,
			bpm: chart.bpm,
			speed: chart.speed,
			player1: chart.player1,
			player2: chart.player2,
			gfVersion: chart.gfVersion,
			stage: chart.stage,
			needsVoices: chart.needsVoices,
			sections: [],
			events: chart.events.copy(),
			engine: chart.engine,
			source: chart.source,
			difficulty: chart.difficulty,
			nativeExtreme: chart.nativeExtreme,
			arrowSkin: chart.arrowSkin,
			splashSkin: chart.splashSkin
		};

		for (section in chart.sections)
		{
			var s:UniversalSection = ChartModel.section(section.startTime, section.mustHit);
			s.altAnim = section.altAnim;
			s.gfSection = section.gfSection;
			s.bpm = section.bpm;
			s.changeBPM = section.changeBPM;
			for (note in section.notes)
				s.notes.push({time: note.time, data: note.data, sustain: note.sustain, type: note.type, player: note.player});
			copy.sections.push(s);
		}
		return copy;
	}

	/**
	 * Sorts every section by note time. Required because several engines store
	 * notes in authoring order instead of chronological order.
	 */
	public static function sortNotes(chart:UniversalChart):Void
	{
		for (section in chart.sections)
			section.notes.sort(function(a, b) return a.time < b.time ? -1 : (a.time > b.time ? 1 : 0));
	}

	public static function totalNotes(chart:UniversalChart):Int
	{
		var total:Int = 0;
		for (section in chart.sections)
			total += section.notes.length;
		return total;
	}

	public static function toSwagSong(chart:UniversalChart, ?fallbackName:String = null):SwagSong
	{
		sortNotes(chart);

		var swagSections:Array<SwagSection> = [];
		var bpm:Float = chart.bpm > 0 ? chart.bpm : 100;
		var beatsPerSection:Float = 4;

		for (section in chart.sections)
		{
			var sectionNotes:Array<Dynamic> = [];
			for (note in section.notes)
			{
				sectionNotes.push([note.time, note.data, note.sustain, note.type == null ? '' : note.type]);
			}

			var sectionBpm:Float = section.changeBPM && section.bpm > 0 ? section.bpm : bpm;
			swagSections.push({
				sectionNotes: sectionNotes,
				sectionBeats: beatsPerSection,
				mustHitSection: section.mustHit,
				gfSection: section.gfSection,
				bpm: sectionBpm,
				changeBPM: section.changeBPM,
				altAnim: section.altAnim
			});
		}

		if (swagSections.length == 0)
		{
			swagSections.push({
				sectionNotes: [],
				sectionBeats: 4,
				mustHitSection: true,
				gfSection: false,
				bpm: bpm,
				changeBPM: false,
				altAnim: false
			});
		}

		var events:Array<Dynamic> = [];
		for (event in chart.events)
			events.push(event);

		var songName:String = chart.song != null && chart.song.length > 0 ? chart.song : (fallbackName != null ? fallbackName : 'Unknown');

		var swag:SwagSong =
		{
			song: songName,
			notes: swagSections,
			events: events,
			bpm: bpm,
			needsVoices: chart.needsVoices,
			speed: chart.speed > 0 ? chart.speed : 1,
			player1: chart.player1 != null && chart.player1.length > 0 ? chart.player1 : 'bf',
			player2: chart.player2 != null && chart.player2.length > 0 ? chart.player2 : 'dad',
			gfVersion: chart.gfVersion != null && chart.gfVersion.length > 0 ? chart.gfVersion : 'gf',
			stage: chart.stage == null ? '' : chart.stage,
			arrowSkin: chart.arrowSkin,
			splashSkin: chart.splashSkin
		};

		Reflect.setField(swag, 'chartDifficulty', chart.difficulty);
		Reflect.setField(swag, 'nativeErect', chart.nativeExtreme == true);
		return swag;
	}

	public static function event(time:Float, name:String, value1:String, value2:String):Array<Dynamic>
	{
		return [time, [[name, value1, value2]]];
	}

	public static function asFloat(value:Dynamic, defaultValue:Float = 0):Float
	{
		if (value == null)
			return defaultValue;
		if (Std.isOfType(value, Int) || Std.isOfType(value, Float))
			return cast value;
		var parsed:Null<Float> = Std.parseFloat(Std.string(value));
		return parsed == null || Math.isNaN(parsed) ? defaultValue : parsed;
	}

	public static function asInt(value:Dynamic, defaultValue:Int = 0):Int
	{
		if (value == null)
			return defaultValue;
		if (Std.isOfType(value, Int))
			return cast value;
		var parsed:Null<Int> = Std.parseInt(Std.string(value));
		return parsed == null ? defaultValue : parsed;
	}

	public static function asBool(value:Dynamic, defaultValue:Bool = false):Bool
	{
		if (value == null)
			return defaultValue;
		if (Std.isOfType(value, Bool))
			return cast value;
		var text:String = Std.string(value).toLowerCase();
		return text == 'true' || text == '1';
	}

	public static function asString(value:Dynamic, defaultValue:String = ''):String
	{
		if (value == null)
			return defaultValue;
		var text:String = Std.string(value);
		return text;
	}
}
