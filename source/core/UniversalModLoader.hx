package core;

import core.UniversalTypes.MountResult;
import core.UniversalTypes.UniversalMod;
import haxe.io.Bytes;

/**
 * Universal mod registry.
 *
 * Scans `mods/`, the streaming cache and the RAM file system, detects the
 * engine that produced each mod and exposes a single resolution API used by
 * `Paths`, `Mods`, the menus and `PlayState`.
 */
class UniversalModLoader
{
	public static var mods:Map<String, UniversalMod> = new Map<String, UniversalMod>();
	public static var order:Array<String> = [];
	static var initialized:Bool = false;
	static var enabledState:Map<String, Bool> = new Map<String, Bool>();
	public static var lastError:String = null;

	public static inline var MODS_FOLDER:String = 'mods';
	public static inline var MODS_LIST:String = 'modsList.txt';

	public static function init(?force:Bool = false):Void
	{
		if (initialized && !force)
			return;
		initialized = true;
		refresh();
	}

	/**
	 * Full rescan: physical mods, cached (streamed) mods and already mounted
	 * virtual mods are merged into the registry.
	 */
	public static function refresh():Void
	{
		lastError = null;
		loadEnabledState();

		var keep:Map<String, UniversalMod> = new Map<String, UniversalMod>();
		for (id in mods.keys())
		{
			var mod:UniversalMod = mods.get(id);
			if (mod != null && mod.virtual && !VirtualFileSystem.exists('mods/$id'))
				continue;
			keep.set(id, mod);
		}

		mods = keep;
		order = [];

		scanModsFolder();
		scanCacheFolder();
		scanMemoryMounts();

		for (id in mods.keys())
			if (!order.contains(id))
				order.push(id);
		order.sort(Reflect.compare);
	}

	static function scanModsFolder():Void
	{
		#if sys
		if (!FileSystem.exists(MODS_FOLDER))
			return;

		var entries:Array<String>;
		try
		{
			entries = FileSystem.readDirectory(MODS_FOLDER);
		}
		catch (e:Dynamic)
		{
			lastError = 'Could not read the mods folder: $e';
			return;
		}

		for (entry in entries)
		{
			var folder:String = MODS_FOLDER + '/' + entry;
			if (!FileSystem.isDirectory(folder))
				continue;
			if (isReservedFolder(entry))
				continue;

			var mount:MountResult = VirtualModMounter.mountDirectory(folder, entry);
			if (mount != null)
				registerMount(mount, false);
		}
		#end
	}

	static function scanCacheFolder():Void
	{
		#if sys
		var cache:String = VirtualModMounter.cacheRoot();
		if (!FileSystem.exists(cache))
			return;

		var entries:Array<String>;
		try
		{
			entries = FileSystem.readDirectory(cache);
		}
		catch (e:Dynamic)
		{
			return;
		}

		for (entry in entries)
		{
			var folder:String = cache + '/' + entry;
			if (!FileSystem.isDirectory(folder))
				continue;
			var mount:MountResult = VirtualModMounter.mountDirectory(folder, entry);
			if (mount != null)
			{
				mount.root = folder;
				registerMount(mount, true);
			}
		}
		#end
	}

	static function scanMemoryMounts():Void
	{
		for (mount in VirtualModMounter.listMounts())
		{
			if (mount.virtual)
				registerMount(mount, true);
		}
	}

	/**
	 * Adds or refreshes a mount in the registry. `fromCache` is only used to
	 * decide whether the mod should stay enabled by default.
	 */
	public static function registerMount(mount:MountResult, ?fromCache:Bool = true):UniversalMod
	{
		if (mount == null || mount.id == null)
			return null;

		var id:String = mount.id;
		var files:Array<String> = mount.files == null ? [] : mount.files;
		var engine:String = mount.engine == null ? EngineDetector.detect(files) : mount.engine;

		var pack:Dynamic = readModJson(id, 'pack.json', mount.root);
		var polymod:Dynamic = readModJson(id, '_polymod_meta.json', mount.root);
		var codenameMeta:Dynamic = readModJson(id, 'meta.json', mount.root);

		var name:String = id;
		var author:String = '';
		var version:String = '';
		var description:String = '';

		if (pack != null)
		{
			name = chartString(pack, ['name', 'title'], name);
			author = chartString(pack, ['author', 'artist'], author);
			version = chartString(pack, ['version'], version);
			description = chartString(pack, ['description'], description);
		}
		if (polymod != null)
		{
			name = chartString(polymod, ['title', 'name'], name);
			version = chartString(polymod, ['mod_version', 'api_version'], version);
			description = chartString(polymod, ['description'], description);
			var contributors:Dynamic = Reflect.field(polymod, 'contributors');
			if (contributors != null && Std.isOfType(contributors, Array))
			{
				var list:Array<Dynamic> = cast contributors;
				for (entry in list)
				{
					if (entry == null)
						continue;
					var contributorName:String = chartString(entry, ['name'], '');
					if (contributorName.length > 0)
					{
						author = author.length == 0 ? contributorName : author + ', ' + contributorName;
					}
				}
			}
		}
		if (codenameMeta != null)
		{
			name = chartString(codenameMeta, ['name', 'title'], name);
			author = chartString(codenameMeta, ['author', 'artist'], author);
			version = chartString(codenameMeta, ['version'], version);
			description = chartString(codenameMeta, ['description'], description);
		}

		var songs:Array<String> = detectSongs(files, engine);
		var weeks:Array<String> = detectWeeks(files);
		var icon:String = detectIcon(id, files);

		var enabled:Bool = true;
		if (enabledState.exists(id))
			enabled = enabledState.get(id);
		else if (fromCache)
			enabled = true;

		var mod:UniversalMod =
		{
			id: id,
			name: name,
			author: author,
			version: version,
			description: description,
			root: mount.root,
			engine: engine,
			virtual: mount.virtual,
			enabled: enabled,
			files: files,
			songs: songs,
			weeks: weeks,
			icon: icon,
			pack: pack,
			archive: mount.archive,
			installedAt: Date.now().getTime()
		};

		mods.set(id, mod);
		if (!order.contains(id))
			order.push(id);
		return mod;
	}

	public static function unregister(id:String):Void
	{
		mods.remove(id);
		order.remove(id);
	}

	public static function getMods():Array<UniversalMod>
	{
		init();
		var result:Array<UniversalMod> = [];
		for (id in order)
		{
			var mod:UniversalMod = mods.get(id);
			if (mod != null)
				result.push(mod);
		}
		return result;
	}

	public static function getMod(id:String):UniversalMod
	{
		if (id == null)
			return null;
		init();
		return mods.get(VirtualModMounter.sanitizeId(id));
	}

	public static function existsMod(id:String):Bool
	{
		return getMod(id) != null;
	}

	public static function getAllIds():Array<String>
	{
		init();
		return order.copy();
	}

	public static function getEnabledIds():Array<String>
	{
		init();
		var result:Array<String> = [];
		// Enabled mods in modsList order first, virtual mounts right after.
		for (id in order)
		{
			var mod:UniversalMod = mods.get(id);
			if (mod != null && mod.enabled)
				result.push(id);
		}
		return result;
	}

	/**
	 * Resolves a mod relative path (for example `images/icon.png`) to something
	 * the engine can open. Returns `null` when the file does not exist.
	 */
	public static function resolveModFile(relative:String, ?modId:String = null):String
	{
		if (relative == null || relative.length == 0)
			return null;
		init();

		var normalized:String = VirtualFileSystem.normalize(relative);

		if (modId != null && modId.length > 0)
			return resolveInMod(VirtualModMounter.sanitizeId(modId), normalized);

		for (id in getEnabledIds())
		{
			var found:String = resolveInMod(id, normalized);
			if (found != null)
				return found;
		}

		for (id in order)
		{
			var found:String = resolveInMod(id, normalized);
			if (found != null)
				return found;
		}
		return null;
	}

	/**
	 * Alternative locations used by different engines:
	 * - `assets/` for Kade/Forever/FPS Plus style roots
	 * - `shared/` for V-Slice shared assets
	 * - `songs/<song>/song/` for V-Slice song folders
	 */
	public static function assetAliases(relative:String):Array<String>
	{
		var result:Array<String> = [];
		if (relative == null || relative.length == 0)
			return result;

		var path:String = VirtualFileSystem.normalize(relative);
		if (path.length == 0)
			return result;

		var push = function(candidate:String)
		{
			if (candidate != null && candidate.length > 0 && !result.contains(candidate))
				result.push(candidate);
		};

		push(path);
		if (!path.startsWith('assets/'))
			push('assets/$path');
		if (!path.startsWith('shared/'))
			push('shared/$path');

		var lower:String = path.toLowerCase();
		if (lower.startsWith('songs/'))
		{
			var segments:Array<String> = path.split('/');
			if (segments.length >= 3)
			{
				var rest:String = segments.slice(2).join('/');
				push('songs/${segments[1]}/song/$rest');
				push('assets/songs/${segments[1]}/song/$rest');
			}
		}

		return result;
	}

	static function resolveInMod(id:String, relative:String):String
	{
		var mod:UniversalMod = mods.get(id);
		if (mod == null)
			return null;

		for (candidate in assetAliases(relative))
		{
			var resolved:String = resolveInModExact(mod, candidate);
			if (resolved != null)
				return resolved;
		}
		return null;
	}

	static function resolveInModExact(mod:UniversalMod, relative:String):String
	{
		var virtualPath:String = 'mods/${mod.id}/$relative';
		if (mod.virtual)
			return VirtualFileSystem.exists(virtualPath) ? VirtualFileSystem.SCHEME + mod.id + '/' + relative : null;

		#if sys
		var full:String = mod.root + '/' + relative;
		var resolved:String = core.CaseInsensitivePath.resolve(full);
		if (resolved != null && !FileSystem.isDirectory(resolved))
			return resolved;
		#end

		return VirtualFileSystem.exists(virtualPath) ? VirtualFileSystem.SCHEME + mod.id + '/' + relative : null;
	}

	public static function modFileExists(modId:String, relative:String):Bool
	{
		return resolveModFile(relative, modId) != null;
	}

	public static function readModText(modId:String, relative:String):String
	{
		var path:String = resolveModFile(relative, modId);
		if (path == null)
			return null;
		return readPathText(path);
	}

	public static function readModBytes(modId:String, relative:String):Bytes
	{
		var path:String = resolveModFile(relative, modId);
		if (path == null)
			return null;
		return readPathBytes(path);
	}

	public static function readPathText(path:String):String
	{
		if (path == null)
			return null;
		if (path.startsWith(VirtualFileSystem.SCHEME))
			return VirtualFileSystem.readText(vfsRelative(path));
		#if sys
		var resolved:String = core.CaseInsensitivePath.resolve(path);
		if (resolved != null)
		{
			try
			{
				return File.getContent(resolved);
			}
			catch (e:Dynamic)
			{
				return null;
			}
		}
		#end
		return null;
	}

	public static function readPathBytes(path:String):Bytes
	{
		if (path == null)
			return null;
		if (path.startsWith(VirtualFileSystem.SCHEME))
			return VirtualFileSystem.readBytes(vfsRelative(path));
		#if sys
		var resolved:String = core.CaseInsensitivePath.resolve(path);
		if (resolved != null)
		{
			try
			{
				return File.getBytes(resolved);
			}
			catch (e:Dynamic)
			{
				return null;
			}
		}
		#end
		return null;
	}

	public static function pathExists(path:String):Bool
	{
		if (path == null)
			return false;
		if (path.startsWith(VirtualFileSystem.SCHEME))
			return VirtualFileSystem.exists(vfsRelative(path));
		#if sys
		return core.CaseInsensitivePath.resolve(path) != null;
		#else
		return false;
		#end
	}

	/**
	 * Converts `vmod://<id>/<relative>` into the key used by the virtual FS.
	 */
	public static function vfsRelative(virtualPath:String):String
	{
		if (virtualPath == null || !virtualPath.startsWith(VirtualFileSystem.SCHEME))
			return virtualPath;
		var rest:String = virtualPath.substr(VirtualFileSystem.SCHEME.length);
		var slash:Int = rest.indexOf('/');
		if (slash < 0)
			return 'mods/' + rest;
		return 'mods/' + rest;
	}

	public static function getModRoot(id:String):String
	{
		var mod:UniversalMod = getMod(id);
		return mod == null ? null : mod.root;
	}

	public static function listSongs(?modId:String = null):Array<String>
	{
		init();
		var result:Array<String> = [];
		if (modId != null)
		{
			var mod:UniversalMod = getMod(modId);
			if (mod != null)
				for (song in mod.songs)
					if (!result.contains(song))
						result.push(song);
			return result;
		}

		for (id in order)
		{
			var mod:UniversalMod = mods.get(id);
			if (mod == null)
				continue;
			for (song in mod.songs)
				if (!result.contains(song))
					result.push(song);
		}
		return result;
	}

	public static function listWeeks(?modId:String = null):Array<String>
	{
		init();
		var result:Array<String> = [];
		if (modId != null)
		{
			var mod:UniversalMod = getMod(modId);
			if (mod != null)
				return mod.weeks.copy();
			return result;
		}

		for (id in order)
		{
			var mod:UniversalMod = mods.get(id);
			if (mod == null)
				continue;
			for (week in mod.weeks)
				if (!result.contains(week))
					result.push(week);
		}
		return result;
	}

	public static function setEnabled(id:String, enabled:Bool):Void
	{
		init();
		var mod:UniversalMod = mods.get(id);
		if (mod != null)
			mod.enabled = enabled;
		enabledState.set(id, enabled);
		saveEnabledState();
	}

	public static function toggleEnabled(id:String):Bool
	{
		var mod:UniversalMod = getMod(id);
		if (mod == null)
			return false;
		setEnabled(id, !mod.enabled);
		return mod.enabled;
	}

	static function loadEnabledState():Void
	{
		enabledState = new Map<String, Bool>();
		#if sys
		var raw:String = null;
		if (FileSystem.exists(MODS_LIST))
		{
			try
			{
				raw = File.getContent(MODS_LIST);
			}
			catch (e:Dynamic)
			{
				raw = null;
			}
		}
		if (raw == null)
			return;

		for (line in raw.split('\n'))
		{
			var trimmed:String = line.trim();
			if (trimmed.length == 0)
				continue;
			var parts:Array<String> = trimmed.split('|');
			var id:String = parts[0];
			var value:Bool = parts.length > 1 ? parts[1] == '1' : true;
			enabledState.set(id, value);
		}
		#end
	}

	static function saveEnabledState():Void
	{
		#if sys
		var lines:Array<String> = [];
		var written:Array<String> = [];

		for (id in order)
		{
			var mod:UniversalMod = mods.get(id);
			if (mod == null)
				continue;
			lines.push(id + '|' + (mod.enabled ? '1' : '0'));
			written.push(id);
		}
		for (id in enabledState.keys())
		{
			if (!written.contains(id))
				lines.push(id + '|' + (enabledState.get(id) ? '1' : '0'));
		}

		try
		{
			File.saveContent(MODS_LIST, lines.join('\n'));
		}
		catch (e:Dynamic)
		{
			lastError = 'Could not save modsList.txt: $e';
		}
		#end
	}

	static function detectSongs(files:Array<String>, engine:String):Array<String>
	{
		var result:Array<String> = [];

		for (raw in files)
		{
			if (raw == null)
				continue;
			var path:String = raw.replace('\\', '/');
			var lower:String = path.toLowerCase();
			if (!lower.endsWith('.json'))
				continue;
			if (lower.indexOf('events.json') > -1)
				continue;

			var segments:Array<String> = lower.split('/');
			var length:Int = segments.length;
			if (length < 3)
				continue;
			var fileName:String = segments[length - 1];
			var folder:String = segments[length - 2];
			var parent:String = length >= 4 ? segments[length - 3] : '';

			var isChart:Bool = false;
			var songId:String = '';

			if (fileName.endsWith('-chart.json'))
			{
				songId = folder;
				isChart = parent == 'songs';
			}
			else if (fileName == 'chart.json' && parent == 'songs')
			{
				songId = folder;
				isChart = true;
			}
			else if (parent == 'songs' && (fileName == folder + '.json' || fileName == 'song.json' || fileName.indexOf(folder + '-') == 0))
			{
				// `data/songs/<song>/<song>.json`, `song.json` and difficulty
				// variants placed directly inside the song folder.
				songId = folder;
				isChart = true;
			}
			else if (folder == 'charts' && length >= 4)
			{
				// V-Slice / Codename: `data/songs/<song>/charts/<diff>.json`
				// and `songs/<song>/charts/<diff>.json`.
				var grandParent:String = segments[length - 4];
				var greatGrandParent:String = length >= 5 ? segments[length - 5] : '';
				if (grandParent == 'songs' || (grandParent == 'data' && greatGrandParent == 'songs'))
				{
					songId = parent;
					isChart = true;
				}
			}
			else if (parent == 'data' && fileName.indexOf(folder) == 0)
			{
				songId = folder;
				isChart = true;
			}

			if (!isChart || songId.length == 0)
				continue;
			if (songId == 'events' || songId == 'weeklist')
				continue;

			if (!result.contains(songId))
				result.push(songId);
		}

		result.sort(Reflect.compare);
		return result;
	}

	static function detectWeeks(files:Array<String>):Array<String>
	{
		var result:Array<String> = [];
		for (raw in files)
		{
			if (raw == null)
				continue;
			var lower:String = raw.replace('\\', '/').toLowerCase();
			if (!lower.endsWith('.json') && !lower.endsWith('.xml'))
				continue;
			var segments:Array<String> = lower.split('/');
			var length:Int = segments.length;
			if (length < 3)
				continue;
			var fileName:String = segments[length - 1];
			var folder:String = segments[length - 2];
			if (folder != 'weeks' && folder != 'data')
				continue;
			if (fileName == 'weeklist.json' || fileName == 'events.json' || fileName.endsWith('list.json'))
				continue;
			var weekName:String = fileName.substr(0, fileName.lastIndexOf('.'));
			if (weekName.length == 0 || weekName == 'weeklist' || weekName == 'events')
				continue;
			if (!result.contains(weekName))
				result.push(weekName);
		}
		result.sort(Reflect.compare);
		return result;
	}

	static function detectIcon(id:String, files:Array<String>):String
	{
		var preferred:Array<String> = ['icon.png', 'icon/icon.png', 'assets/icon.png', 'images/icon.png'];
		for (candidate in preferred)
			if (files.contains(candidate))
				return candidate;

		for (raw in files)
		{
			if (raw == null)
				continue;
			var lower:String = raw.toLowerCase();
			if (lower.endsWith('icon.png'))
				return raw;
		}
		return null;
	}

	static function readModJson(id:String, relative:String, ?root:String = null):Dynamic
	{
		var text:String = readModText(id, relative);
		if (text == null && root != null)
		{
			if (root.startsWith(VirtualFileSystem.SCHEME))
			{
				text = VirtualFileSystem.readText('mods/$id/$relative');
			}
			#if sys
			else
			{
				var full:String = root + '/' + relative;
				if (FileSystem.exists(full))
				{
					try
					{
						text = File.getContent(full);
					}
					catch (e:Dynamic)
					{
						text = null;
					}
				}
			}
			#end
		}
		if (text == null || text.length == 0)
			return null;
		try
		{
			return tjson.TJSON.parse(text);
		}
		catch (e:Dynamic)
		{
			return null;
		}
	}

	static function chartString(data:Dynamic, fields:Array<String>, defaultValue:String):String
	{
		if (data == null)
			return defaultValue;
		for (field in fields)
		{
			var value:Dynamic = Reflect.field(data, field);
			if (value != null && Std.string(value).length > 0)
				return Std.string(value);
		}
		return defaultValue;
	}

	static function isReservedFolder(name:String):Bool
	{
		var reserved:Array<String> = [
			'characters', 'custom_events', 'custom_notetypes', 'data', 'songs', 'music', 'sounds',
			'shaders', 'videos', 'images', 'stages', 'weeks', 'fonts', 'scripts', 'achievements'
		];
		return reserved.contains(name.toLowerCase());
	}
}
