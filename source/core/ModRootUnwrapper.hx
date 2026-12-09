package core;

/**
 * Finds the real mod root inside an extracted archive.
 *
 * GameBanana uploads and hand-made packs are frequently wrapped one or more
 * times (`ModArchive/ActualModFolder/data/...`,
 * `ModArchive/mods/ActualModFolder/...`, `ModArchive/assets/data/...`).
 * The rest of the engine expects paths relative to the folder that directly
 * contains `data/`, `songs/`, `weeks/`, `images/`, `pack.json`, or an
 * `assets/` tree, so this helper strips every wrapper in one pass.
 */
class ModRootUnwrapper
{
	static inline var MAX_SCAN_DEPTH:Int = 8;

	/** Marker folders/files that identify a usable engine root. */
	static var MARKERS:Array<String> = [
		'pack.json',
		'mod.json',
		'_polymod_meta.json',
		'meta.json',
		'data',
		'songs',
		'weeks',
		'images',
		'characters',
		'stages',
		'charts',
		'shared',
		'music',
		'sounds',
		'assets'
	];

	/**
	 * Returns the directory prefix (without trailing slash) that should be used
	 * as the mod root. Returns an empty string when the archive is already
	 * root-less. When no engine marker is present at all, a single common
	 * top-level wrapper folder is removed if one exists.
	 */
	public static function findRoot(files:Array<String>):String
	{
		var normalized:Array<String> = [];
		if (files != null)
		{
			for (raw in files)
			{
				var path:String = VirtualFileSystem.normalize(raw);
				if (path.length > 0)
					normalized.push(path);
			}
		}
		if (normalized.length == 0)
			return '';

		var candidates:Array<String> = [''];
		for (file in normalized)
		{
			var segments:Array<String> = file.split('/');
			var limit:Int = segments.length - 1;
			if (limit > MAX_SCAN_DEPTH)
				limit = MAX_SCAN_DEPTH;
			var prefix:String = '';
			for (i in 0...limit)
			{
				prefix = prefix.length == 0 ? segments[i] : prefix + '/' + segments[i];
				if (!candidates.contains(prefix))
					candidates.push(prefix);
			}
		}

		var best:String = null;
		var bestScore:Int = 0;
		for (candidate in candidates)
		{
			var score:Int = scoreRoot(normalized, candidate);
			if (score <= 0)
				continue;
			// Deeper roots win ties: that is exactly the inner mod folder.
			score = score * 100 + candidate.length;
			if (score > bestScore)
			{
				bestScore = score;
				best = candidate;
			}
		}

		if (best != null)
			return best;

		// No known marker: still unwrap a single common folder so standalone
		// songs and unusual legacy packs can be scanned by the engine.
		return commonRoot(normalized);
	}

	/** Removes `root/` from every file path. */
	public static function strip(files:Array<String>, root:String):Array<String>
	{
		if (files == null)
			return [];
		var base:String = VirtualFileSystem.normalize(root);
		if (base.length == 0)
			return files.copy();

		var prefix:String = base + '/';
		var result:Array<String> = [];
		for (file in files)
		{
			var path:String = VirtualFileSystem.normalize(file);
			if (path.length == 0)
				continue;
			if (path == base)
				continue;
			if (path.startsWith(prefix))
				result.push(path.substr(prefix.length));
		}
		return result;
	}

	/**
	 * Scores how strongly `root` looks like a real engine root. Higher is
	 * better. Direct game folders beat nested `assets/` wrappers, while
	 * `pack.json` remains the strongest possible signal.
	 */
	static function scoreRoot(files:Array<String>, root:String):Int
	{
		var prefix:String = root.length == 0 ? '' : root + '/';
		var direct:Map<String, Bool> = new Map<String, Bool>();
		var visible:Int = 0;

		for (file in files)
		{
			var relative:String;
			if (prefix.length == 0)
				relative = file;
			else
			{
				if (!file.startsWith(prefix))
					continue;
				relative = file.substr(prefix.length);
			}
			if (relative.length == 0)
				continue;

			var slash:Int = relative.indexOf('/');
			var top:String = (slash < 0 ? relative : relative.substr(0, slash)).toLowerCase();
			direct.set(top, true);
			visible++;
		}

		if (visible == 0)
			return 0;

		var score:Int = 0;
		if (direct.exists('pack.json'))
			score += 1000;
		if (direct.exists('_polymod_meta.json'))
			score += 950;
		if (direct.exists('mod.json'))
			score += 900;
		if (direct.exists('meta.json'))
			score += 850;
		if (direct.exists('data'))
			score += 800;
		if (direct.exists('songs'))
			score += 700;
		if (direct.exists('weeks'))
			score += 600;
		if (direct.exists('images'))
			score += 500;
		if (direct.exists('characters'))
			score += 420;
		if (direct.exists('stages'))
			score += 400;
		if (direct.exists('charts'))
			score += 380;
		if (direct.exists('shared'))
			score += 360;
		if (direct.exists('music') || direct.exists('sounds'))
			score += 300;
		if (direct.exists('assets'))
			score += assetsPayload(files, prefix) ? 450 : 200;

		return score * 10 + valueCount(direct);
	}

	/** Checks whether an `assets/` wrapper actually contains game content. */
	static function assetsPayload(files:Array<String>, prefix:String):Bool
	{
		var assetsPrefix:String = prefix + 'assets/';
		for (file in files)
		{
			if (!file.startsWith(assetsPrefix))
				continue;
			var relative:String = file.substr(assetsPrefix.length).toLowerCase();
			if (relative.startsWith('data/')
				|| relative.startsWith('songs/')
				|| relative.startsWith('weeks/')
				|| relative.startsWith('images/')
				|| relative.startsWith('shared/')
				|| relative.startsWith('characters/')
				|| relative.startsWith('stages/')
				|| relative.startsWith('music/'))
				return true;
		}
		return false;
	}

	static function valueCount(map:Map<String, Bool>):Int
	{
		var count:Int = 0;
		for (key in map.keys())
			if (MARKERS.contains(key))
				count++;
		return count;
	}

	static function commonRoot(files:Array<String>):String
	{
		if (files.length == 0)
			return '';
		var first:String = files[0];
		var slash:Int = first.indexOf('/');
		if (slash < 0)
			return '';
		var candidate:String = first.substr(0, slash);
		for (file in files)
			if (!file.startsWith(candidate + '/'))
				return '';
		return candidate;
	}
}
