package backend;

class Difficulty
{
	// Erect and Nightmare are available in every week and every song. Weeks may
	// still define their own list, but the universal difficulties are appended
	// when missing so no mod can silently hide them.
	public static var defaultList(default, never):Array<String> = [
		'Easy',
		'Normal',
		'Hard',
		'Erect',
		'Nightmare'
	];

	public static var list:Array<String> = ['Easy', 'Normal', 'Hard', 'Erect', 'Nightmare'];
	private static var defaultDifficulty(default, never):String = 'Normal'; //The chart that has no suffix and starting difficulty on Freeplay/Story Mode

	inline public static function getFilePath(num:Null<Int> = null):String
	{
		if(num == null) num = PlayState.storyDifficulty;
		if(list == null || list.length == 0) resetList();

		var index:Int = num == null ? getIndex(defaultDifficulty) : num;
		if(index < 0 || index >= list.length)
			index = getIndex(defaultDifficulty);
		if(index < 0) index = 0;

		var fileSuffix:String = list[index];
		if(fileSuffix == null) fileSuffix = defaultDifficulty;
		if(fileSuffix.toLowerCase() != defaultDifficulty.toLowerCase())
			fileSuffix = '-' + fileSuffix;
		else
			fileSuffix = '';
		return Paths.formatToSongPath(fileSuffix);
	}

	inline public static function loadFromWeek(week:WeekData = null)
	{
		if(week == null) week = WeekData.getCurrentWeek();

		var diffStr:String = week == null ? null : week.difficulties;
		if(diffStr != null && diffStr.trim().length > 0)
		{
			var diffs:Array<String> = [];
			for (raw in diffStr.split(','))
			{
				if (raw == null)
					continue;
				var clean:String = raw.trim();
				if (clean.length > 0)
					diffs.push(clean);
			}
			list = ensureAll(diffs);
		}
		else resetList();
	}

	inline public static function resetList()
	{
		list = defaultList.copy();
	}

	inline public static function copyFrom(diffs:Array<String>)
	{
		list = ensureAll(diffs);
	}

	inline public static function getString(num:Null<Int> = null):String
	{
		if(list == null || list.length == 0) resetList();
		var index:Int = num == null ? PlayState.storyDifficulty : num;
		if(index < 0 || index >= list.length) index = 0;
		return list[index];
	}

	inline public static function getDefault():String
	{
		return defaultDifficulty;
	}

	/** Case-insensitive index in the active list, or -1 when absent. */
	public static function indexOf(name:String):Int
	{
		if(name == null || list == null || list.length == 0)
			return -1;
		return getIndexIn(list, name);
	}

	/** Case-insensitive index that never returns -1 for a known difficulty. */
	public static function getIndex(name:String):Int
	{
		if(name == null || list == null || list.length == 0)
			return getIndexIn(defaultList, defaultDifficulty);
		var found:Int = getIndexIn(list, name);
		if(found < 0)
			found = getIndexIn(defaultList, name);
		return found < 0 ? 0 : found;
	}

	/** Canonical name from a chart suffix, e.g. `bopeebo-erect` -> `Erect`. */
	public static function fromFilePath(path:String):Null<String>
	{
		if(path == null || path.length == 0)
			return null;

		var formatted:String = Paths.formatToSongPath(path);
		// Longest first so `-nightmare` is not mistaken for a shorter suffix.
		var candidates:Array<String> = defaultList.copy();
		candidates.sort(function(a, b) return b.length - a.length);
		for (diff in candidates)
		{
			var suffix:String = '-' + Paths.formatToSongPath(diff);
			if(formatted.endsWith(suffix))
				return diff;
		}
		return null;
	}

	/** Removes a known difficulty suffix from a chart path. */
	public static function stripFilePath(path:String):String
	{
		var diff:String = fromFilePath(path);
		if(diff == null)
			return path;
		var suffix:String = '-' + Paths.formatToSongPath(diff);
		return path.substr(0, path.length - suffix.length);
	}

	/** Adds Easy/Normal/Hard/Erect/Nightmare to any custom week list. */
	public static function ensureAll(diffs:Array<String>):Array<String>
	{
		var result:Array<String> = [];
		if(diffs != null)
		{
			for (raw in diffs)
			{
				if(raw == null)
					continue;
				var clean:String = raw.trim();
				if(clean.length == 0)
					continue;
				var canonical:String = canonicalName(clean);
				if(getIndexIn(result, canonical) < 0)
					result.push(canonical);
			}
		}

		for (diff in defaultList)
			if(getIndexIn(result, diff) < 0)
				result.push(diff);
		return result;
	}

	static function canonicalName(name:String):String
	{
		var lower:String = name.toLowerCase();
		for (diff in defaultList)
			if(diff.toLowerCase() == lower)
				return diff;
		return name;
	}

	static function getIndexIn(source:Array<String>, name:String):Int
	{
		if(source == null || source.length == 0 || name == null)
			return -1;
		var lower:String = name.toLowerCase();
		for (i in 0...source.length)
			if(source[i] != null && source[i].toLowerCase() == lower)
				return i;
		return -1;
	}
}
