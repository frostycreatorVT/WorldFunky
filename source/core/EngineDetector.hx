package core;

/**
 * Structural detection of the engine a mod was authored for.
 *
 * Detection only relies on relative file names (never on absolute paths), so
 * it works for physical folders, cache folders and RAM mounted archives.
 */
class EngineDetector
{
	public static inline var PSYCH_05:String = 'psych-0.5';
	public static inline var PSYCH_06:String = 'psych-0.6';
	public static inline var PSYCH_07:String = 'psych-0.7';
	public static inline var PSYCH_10:String = 'psych-1.0';
	public static inline var PSYCH_LEGACY:String = 'psych-legacy';
	public static inline var VSLICE:String = 'vslice';
	public static inline var PSLICE:String = 'pslice';
	public static inline var CODENAME:String = 'codename';
	public static inline var KADE:String = 'kade';
	public static inline var FOREVER:String = 'forever';
	public static inline var FPS_PLUS:String = 'fps-plus';
	public static inline var YOSHI:String = 'yoshi';
	public static inline var UNKNOWN:String = 'unknown';

	/**
	 * `files` must contain paths relative to the mod root with forward slashes.
	 */
	public static function detect(files:Array<String>):String
	{
		if (files == null || files.length == 0)
			return UNKNOWN;

		var hasPolymodMeta:Bool = false;
		var hasVSliceChart:Bool = false;
		var hasVSliceMetadata:Bool = false;
		var hasPSliceMarker:Bool = false;
		var hasCodenameConfig:Bool = false;
		var hasCodenameSongJSON:Bool = false;
		var hasChartsFolder:Bool = false;
		var hasPackJson:Bool = false;
		var hasCustomEvents:Bool = false;
		var hasCustomNoteTypes:Bool = false;
		var hasPsychSongJSON:Bool = false;
		var hasPsychOneSongJSON:Bool = false;
		var hasLegacySongJSON:Bool = false;
		var hasHxScript:Bool = false;
		var hasOffsets:Bool = false;
		var hasNoteStyle:Bool = false;
		var hasWeeksXML:Bool = false;
		var hasKadeState:Bool = false;
		var hasFpsPlus:Bool = false;

		for (raw in files)
		{
			if (raw == null)
				continue;
			var path:String = raw.replace('\\', '/').toLowerCase();
			var segments:Array<String> = path.split('/');
			var last:String = segments[segments.length - 1];
			var depth:Int = segments.length;

			if (last == '_polymod_meta.json')
				hasPolymodMeta = true;
			if (last.endsWith('-chart.json') && path.indexOf('songs/') > -1)
				hasVSliceChart = true;
			if (last.endsWith('-metadata.json') && path.indexOf('songs/') > -1)
				hasVSliceMetadata = true;
			if (last == 'polymod_meta.json' || last == 'p-slice.json' || last == '_pslice_meta.json')
				hasPSliceMarker = true;
			if (path.startsWith('data/config/') || path.indexOf('/data/config/') > -1)
				hasCodenameConfig = true;
			if (path.indexOf('charts/') > -1)
				hasChartsFolder = true;
			if (last == 'pack.json')
				hasPackJson = true;
			if (path.startsWith('custom_events/') || path.indexOf('/custom_events/') > -1)
				hasCustomEvents = true;
			if (path.startsWith('custom_notetypes/') || path.indexOf('/custom_notetypes/') > -1)
				hasCustomNoteTypes = true;
			if (last.endsWith('.hx'))
				hasHxScript = true;
			if (last == 'offsets.json' || last == 'offset.json')
				hasOffsets = true;
			if (last == 'notestyles.json' || last == 'notesplashdata.json' || last.indexOf('noteskin') > -1)
				hasNoteStyle = true;
			if (last.endsWith('.xml') && path.indexOf('weeks/') > -1)
				hasWeeksXML = true;
			if (last == 'menucharacters.txt' || last == 'songslist.txt')
				hasKadeState = true;

			if (last.endsWith('.json') && depth >= 3)
			{
				var parent:String = segments[depth - 2];
				var grand:String = depth >= 4 ? segments[depth - 3] : '';
				var base:String = last.substr(0, last.length - 5);
				if (grand == 'data' && base == parent)
				{
					hasPsychSongJSON = true;
					if (parent.endsWith('1') || parent.endsWith('2') || parent.endsWith('3'))
						hasPsychOneSongJSON = true;
				}
				if ((grand == 'assets' && depth >= 5 && segments[depth - 4] == 'data') && base == parent)
					hasLegacySongJSON = true;
				if (grand == 'songs' && segments[depth - 2] == base)
					hasCodenameSongJSON = true;
			}

			if (last == 'meta.json' && path.indexOf('songs/') > -1)
				hasCodenameSongJSON = true;
			if (last == 'songdata.json' || last == 'weekdata.json')
				hasKadeState = true;
			if (last == 'fpsplus.json' || last == 'fps_plus.json')
				hasFpsPlus = true;
		}

		if (hasPolymodMeta || hasVSliceChart || hasVSliceMetadata)
		{
			if (hasPSliceMarker || hasPolymodMeta && hasVSliceMetadata && !hasVSliceChart)
				return PSLICE;
			return VSLICE;
		}

		if (hasCodenameConfig || (hasCodenameSongJSON && hasChartsFolder && !hasPsychSongJSON))
			return CODENAME;

		if (hasPackJson || hasCustomEvents || hasCustomNoteTypes || hasPsychSongJSON || hasPsychOneSongJSON)
		{
			if (hasPsychOneSongJSON || hasCustomNoteTypes || hasCustomEvents)
				return PSYCH_07;
			if (hasCustomEvents)
				return PSYCH_06;
			if (hasPsychSongJSON)
				return PSYCH_07;
			return PSYCH_05;
		}

		if (hasFpsPlus)
			return FPS_PLUS;
		if (hasHxScript && (hasLegacySongJSON || hasChartsFolder))
			return YOSHI;
		if (hasOffsets && (hasLegacySongJSON || hasPsychSongJSON))
			return FOREVER;
		if (hasNoteStyle && (hasLegacySongJSON || hasChartsFolder))
			return FPS_PLUS;
		if (hasLegacySongJSON || hasChartsFolder || hasWeeksXML || hasKadeState)
			return KADE;

		return UNKNOWN;
	}

	public static function label(engine:String):String
	{
		return switch (engine)
		{
			case PSYCH_05: 'Psych Engine 0.5';
			case PSYCH_06: 'Psych Engine 0.6';
			case PSYCH_07: 'Psych Engine 0.7';
			case PSYCH_10: 'Psych Engine 1.0';
			case PSYCH_LEGACY: 'Psych Engine (legacy)';
			case VSLICE: 'V-Slice (Base Game)';
			case PSLICE: 'P-Slice';
			case CODENAME: 'Codename Engine';
			case KADE: 'Kade Engine';
			case FOREVER: 'Forever Engine';
			case FPS_PLUS: 'FPS Plus';
			case YOSHI: 'YoshiCrafter Engine';
			default: 'Unknown engine';
		};
	}

	public static function shortLabel(engine:String):String
	{
		return switch (engine)
		{
			case PSYCH_05, PSYCH_06, PSYCH_07, PSYCH_10, PSYCH_LEGACY: 'PSYCH';
			case VSLICE: 'V-SLICE';
			case PSLICE: 'P-SLICE';
			case CODENAME: 'CODENAME';
			case KADE: 'KADE';
			case FOREVER, FPS_PLUS, YOSHI: 'LEGACY';
			default: 'LEGACY';
		};
	}

	public static function color(engine:String):Int
	{
		return switch (engine)
		{
			case PSYCH_05, PSYCH_06, PSYCH_07, PSYCH_10, PSYCH_LEGACY: 0xFF29B6F6;
			case VSLICE: 0xFFAB47BC;
			case PSLICE: 0xFFEC407A;
			case CODENAME: 0xFFFFA726;
			case KADE: 0xFF66BB6A;
			case FOREVER: 0xFFEF5350;
			case FPS_PLUS: 0xFF26C6DA;
			case YOSHI: 0xFFFFCA28;
			default: 0xFF9E9E9E;
		};
	}

	/**
	 * True when the engine stores charts in the Psych / Kade `data/<song>/<song>.json`
	 * layout (with optional difficulty suffixes).
	 */
	public static function usesPsychLayout(engine:String):Bool
	{
		return switch (engine)
		{
			case PSYCH_05, PSYCH_06, PSYCH_07, PSYCH_10, PSYCH_LEGACY, KADE, FOREVER, FPS_PLUS, YOSHI: true;
			default: false;
		};
	}

	public static function isVSliceFamily(engine:String):Bool
	{
		return engine == VSLICE || engine == PSLICE || engine == CODENAME;
	}
}
