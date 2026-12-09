package core;

import haxe.io.Bytes;
import haxe.io.BytesInput;
import haxe.zip.Entry;
import haxe.zip.Reader as ZipReader;
import haxe.zip.Tools as ZipTools;

/**
 * In-memory virtual file system.
 *
 * It is the storage layer used when a mod archive has to be mounted without
 * touching the disk (HTML5) or while an archive is still being streamed.
 * Every path is normalized to a relative, forward-slashed, root-less key
 * (for example `mods/my-mod/images/icon.png`).
 */
class VirtualFileSystem
{
	public static inline var SCHEME:String = 'vmod://';

	static var files:Map<String, Bytes> = new Map<String, Bytes>();
	static var archives:Array<String> = [];

	/**
	 * Lowercase key -> real key. Mods are often authored on Windows and
	 * reference `Song/Inst.ogg` when the archive stored `song/inst.ogg`.
	 * Linux, macOS and Android are case-sensitive, so the virtual FS resolves
	 * lookups through this index instead of failing.
	 */
	static var caseIndex:Map<String, String> = new Map<String, String>();

	/**
	 * Normalizes a path and resolves `.` / `..` segments so that a malicious
	 * archive can never escape its mount prefix.
	 */
	public static function normalize(path:String):String
	{
		if (path == null)
			return '';
		var raw:String = path.replace('\\', '/').trim();
		var parts:Array<String> = raw.split('/');
		var stack:Array<String> = [];
		for (part in parts)
		{
			if (part.length == 0 || part == '.')
				continue;
			if (part == '..')
			{
				if (stack.length > 0)
					stack.pop();
				continue;
			}
			stack.push(part);
		}
		return stack.join('/');
	}

	public static function mountBytes(path:String, data:Bytes):Void
	{
		if (data == null)
			return;
		storeBytes(normalize(path), data);
	}

	/** Stores bytes and keeps the case-insensitive lookup index in sync. */
	static function storeBytes(key:String, data:Bytes):Void
	{
		if (key == null || key.length == 0 || data == null)
			return;
		files.set(key, data);
		caseIndex.set(key.toLowerCase(), key);
	}

	/** Returns the real stored key for `path`, ignoring casing. */
	public static function resolveKey(path:String):String
	{
		var key:String = normalize(path);
		if (key.length == 0)
			return null;
		if (files.exists(key))
			return key;
		return caseIndex.get(key.toLowerCase());
	}

	public static function mountText(path:String, text:String):Void
	{
		mountBytes(path, Bytes.ofString(text == null ? '' : text));
	}

	public static function exists(path:String):Bool
	{
		return resolveKey(path) != null;
	}

	public static function isDirectory(path:String):Bool
	{
		var prefix:String = normalize(path);
		var resolvedPrefix:String = resolveKey(prefix);
		if (resolvedPrefix != null)
			prefix = resolvedPrefix;
		if (prefix.length > 0 && !prefix.endsWith('/'))
			prefix += '/';
		if (prefix.length == 0)
			return files.keys().hasNext();
		for (key in files.keys())
			if (key.startsWith(prefix))
				return true;
		return false;
	}

	public static function readBytes(path:String):Bytes
	{
		var key:String = resolveKey(path);
		return key == null ? null : files.get(key);
	}

	public static function readText(path:String):String
	{
		var data:Bytes = readBytes(path);
		return data == null ? null : data.toString();
	}

	public static function getSize(path:String):Int
	{
		var data:Bytes = readBytes(path);
		return data == null ? 0 : data.length;
	}

	/**
	 * Lists every file below `prefix`. Returned paths are relative to the prefix.
	 */
	public static function list(?prefix:String = ''):Array<String>
	{
		var base:String = normalize(prefix);
		if (base.length > 0 && !base.endsWith('/'))
			base += '/';
		var result:Array<String> = [];
		for (key in files.keys())
			if (key.startsWith(base))
				result.push(key.substr(base.length));
		result.sort(Reflect.compare);
		return result;
	}

	public static function keys():Array<String>
	{
		var result:Array<String> = [];
		for (key in files.keys())
			result.push(key);
		result.sort(Reflect.compare);
		return result;
	}

	public static function remove(path:String):Bool
	{
		var key:String = resolveKey(path);
		if (key == null)
			key = normalize(path);
		var removed:Bool = files.remove(key);
		if (removed)
			caseIndex.remove(key.toLowerCase());
		if (isDirectory(key))
		{
			var prefix:String = key.endsWith('/') ? key : key + '/';
			for (entry in keys())
				if (entry.startsWith(prefix))
				{
					removed = files.remove(entry) || removed;
					caseIndex.remove(entry.toLowerCase());
				}
		}
		return removed;
	}

	public static function clear():Void
	{
		files.clear();
		caseIndex.clear();
		archives = [];
	}

	public static function fileCount():Int
	{
		var count:Int = 0;
		for (key in files.keys())
			count++;
		return count;
	}

	public static function totalSize():Int
	{
		var size:Int = 0;
		for (key in files.keys())
			size += files.get(key).length;
		return size;
	}

	public static function getArchives():Array<String>
	{
		return archives.copy();
	}

	/**
	 * Reads a zip archive (or any signature compatible archive supported by
	 * `haxe.zip.Reader`) and mounts every regular file below `prefix`.
	 * Returns the list of mounted relative paths.
	 */
	public static function mountZip(data:Bytes, ?prefix:String = '', ?archiveName:String = null):Array<String>
	{
		var mounted:Array<String> = [];
		if (data == null || data.length == 0)
			return mounted;

		var root:String = normalize(prefix);
		var entries:List<Entry>;
		try
		{
			entries = new ZipReader(new BytesInput(data)).read();
		}
		catch (e:Dynamic)
		{
			return mounted;
		}

		for (entry in entries)
		{
			if (entry == null || entry.fileName == null)
				continue;
			var name:String = normalize(entry.fileName);
			if (name.length == 0 || entry.fileName.endsWith('/'))
				continue;
			if (isJunk(name))
				continue;
			if (entry.data == null || entry.data.length == 0)
				continue;

			var data:Bytes = entryBytes(entry);
			if (data == null)
				continue;

			var target:String = root.length > 0 ? '$root/$name' : name;
			storeBytes(target, data);
			mounted.push(target);
		}

		if (archiveName != null && mounted.length > 0)
			archives.push(archiveName);
		return mounted;
	}

	/**
	 * Mounts a zip while stripping every wrapper folder so the real mod root
	 * (`data/`, `songs/`, `weeks/`, `images/`, `pack.json`, `assets/`) becomes
	 * the virtual mount root. This is what GameBanana downloads need.
	 */
	public static function mountZipStripped(data:Bytes, ?prefix:String = '', ?archiveName:String = null):Array<String>
	{
		var mounted:Array<String> = [];
		if (data == null || data.length == 0)
			return mounted;

		var entries:List<Entry>;
		try
		{
			entries = new ZipReader(new BytesInput(data)).read();
		}
		catch (e:Dynamic)
		{
			return mounted;
		}

		var names:Array<String> = [];
		for (entry in entries)
		{
			if (entry == null || entry.fileName == null)
				continue;
			var name:String = normalize(entry.fileName);
			if (name.length == 0 || entry.fileName.endsWith('/') || isJunk(name))
				continue;
			names.push(name);
		}
		if (names.length == 0)
			return mounted;

		var sharedRoot:String = ModRootUnwrapper.findRoot(names);
		var root:String = normalize(prefix);
		var rootPrefix:String = sharedRoot.length > 0 ? sharedRoot + '/' : '';

		for (entry in entries)
		{
			if (entry == null || entry.fileName == null)
				continue;
			var name:String = normalize(entry.fileName);
			if (name.length == 0 || entry.fileName.endsWith('/') || isJunk(name))
				continue;
			if (entry.data == null || entry.data.length == 0)
				continue;

			var relative:String = name;
			if (rootPrefix.length > 0 && relative.startsWith(rootPrefix))
				relative = relative.substr(rootPrefix.length);
			else if (rootPrefix.length > 0 && sharedRoot.length > 0)
				continue;

			var entryData:Bytes = entryBytes(entry);
			if (entryData == null)
				continue;

			var target:String = root.length > 0 ? '$root/$relative' : relative;
			storeBytes(target, entryData);
			mounted.push(target);
		}

		if (archiveName != null && mounted.length > 0)
			archives.push(archiveName);
		return mounted;
	}

	/**
	 * Decompresses a ZIP entry safely. `haxe.zip` keeps deflated entries
	 * compressed after reading, so every consumer must use
	 * `haxe.zip.Tools.uncompress(entry)` (or `ZipReader.unzip`) before storing
	 * the bytes. This helper also tolerates damaged entries.
	 */
	public static function entryBytes(entry:Entry):Bytes
	{
		if (entry == null || entry.data == null)
			return null;
		if (!entry.compressed)
			return entry.data;

		try
		{
			ZipTools.uncompress(entry);
			return entry.data;
		}
		catch (e:Dynamic)
		{
			try
			{
				return ZipReader.unzip(entry);
			}
			catch (e2:Dynamic)
			{
				return null;
			}
		}
	}

	static function isJunk(name:String):Bool
	{
		var lower:String = name.toLowerCase();
		return lower.startsWith('__macosx/')
			|| lower.endsWith('/.ds_store')
			|| lower == '.ds_store'
			|| lower.endsWith('/thumbs.db')
			|| lower == 'thumbs.db';
	}

	/**
	 * Returns a `haxe.io.Bytes` copy of `data`, useful when a byte array owned
	 * by an external API must outlive the request that produced it.
	 */
	public static function copyBytes(data:Bytes):Bytes
	{
		if (data == null)
			return null;
		return data.sub(0, data.length);
	}
}
