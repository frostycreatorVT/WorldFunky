package core;

#if sys
import sys.FileSystem;
#end

/**
 * Case-insensitive fallback for native file paths.
 *
 * Windows resolves `Song/Inst.ogg` and `song/inst.ogg` to the same file, but
 * Linux, macOS and Android do not. Mods are commonly authored on Windows with
 * inconsistent casing, so every native asset lookup goes through this helper.
 *
 * The method returns the path with the real on-disk casing, or `null` when no
 * matching entry exists. Exact matches are returned immediately, which keeps
 * the common case cheap.
 */
class CaseInsensitivePath
{
	public static function resolve(path:String):String
	{
		#if sys
		if (path == null || path.length == 0)
			return null;
		if (FileSystem.exists(path))
			return path;

		var normalized:String = path.replace('\\', '/');
		var prefix:String = '';
		var rest:String = normalized;

		// Preserve Windows drive letters and POSIX roots.
		if (normalized.length >= 2 && normalized.charAt(1) == ':')
		{
			prefix = normalized.substr(0, 2) + '/';
			rest = normalized.substr(2);
			if (rest.startsWith('/'))
				rest = rest.substr(1);
		}
		else if (normalized.startsWith('/'))
		{
			prefix = '/';
			rest = normalized.substr(1);
		}
		else if (normalized.startsWith('./'))
		{
			rest = normalized.substr(2);
		}

		var parts:Array<String> = rest.split('/');
		var current:String = prefix;
		var stack:Array<String> = [];

		for (part in parts)
		{
			if (part == null || part.length == 0 || part == '.')
				continue;
			if (part == '..')
			{
				if (stack.length > 0)
					stack.pop();
				continue;
			}

			var base:String = current;
			if (stack.length > 0)
				base = current + stack.join('/');
			if (base.length == 0)
				base = '.';

			var found:String = null;
			try
			{
				if (!FileSystem.exists(base) || !FileSystem.isDirectory(base))
					return null;
				for (entry in FileSystem.readDirectory(base))
				{
					if (entry.toLowerCase() == part.toLowerCase())
					{
						found = entry;
						break;
					}
				}
			}
			catch (e:Dynamic)
			{
				return null;
			}

			if (found == null)
				return null;
			stack.push(found);
		}

		if (stack.length == 0)
			return null;

		var joined:String = stack.join('/');
		if (prefix.length == 0)
			return joined;
		if (prefix.endsWith('/'))
			return prefix + joined;
		return prefix + '/' + joined;
		#else
		return null;
		#end
	}

	public static function exists(path:String):Bool
	{
		return resolve(path) != null;
	}
}
