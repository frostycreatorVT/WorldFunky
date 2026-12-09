package core;

import core.UniversalTypes.MountResult;
import core.ArchiveExtractor.ExtractedArchive;
import haxe.io.Bytes;
import haxe.io.BytesInput;
import haxe.io.Path;
import haxe.zip.Entry;
import haxe.zip.Reader as ZipReader;

/**
 * Mounts mod archives without any manual installation step.
 *
 * Native targets extract into `.cache/virtual_mods/<id>/` and are immediately
 * usable by the engine, while browser targets keep everything in RAM through
 * `VirtualFileSystem`. Mounted mods are registered into `UniversalModLoader`
 * so that `Paths` can resolve their assets transparently.
 */
class VirtualModMounter
{
	public static inline var CACHE_FOLDER:String = '.cache/virtual_mods';

	static var mounts:Map<String, MountResult> = new Map<String, MountResult>();
	static var sessionMounts:Array<String> = [];
	static var initialized:Bool = false;
	public static var lastError:String = null;
	public static var lastArchive:String = null;

	/**
	 * Prepares the cache folder and purges leftovers from previous sessions.
	 * Safe to call multiple times.
	 */
	public static function init(?purge:Bool = true):Void
	{
		if (initialized)
		{
			if (purge)
				cleanup(false);
			return;
		}

		#if sys
		if (!FileSystem.exists(CACHE_FOLDER))
			FileSystem.createDirectory(CACHE_FOLDER);
		#end

		initialized = true;
		if (purge)
			cleanup(false);
	}

	public static function cacheRoot():String
	{
		return CACHE_FOLDER;
	}

	public static function cacheFolder(id:String):String
	{
		return CACHE_FOLDER + '/' + sanitizeId(id);
	}

	/**
	 * Mounts a `.zip` file taken from the disk. The archive is extracted in the
	 * cache folder and registered as a virtual mod.
	 */
	public static function mountZipFile(zipPath:String, ?modId:String):MountResult
	{
		#if sys
		if (zipPath == null || !FileSystem.exists(zipPath))
		{
			lastError = 'Archive not found: $zipPath';
			return null;
		}

		init(false);
		var bytes:Bytes;
		try
		{
			bytes = File.getBytes(zipPath);
		}
		catch (e:Dynamic)
		{
			lastError = 'Could not read $zipPath ($e)';
			return null;
		}

		var id:String = modId != null ? sanitizeId(modId) : sanitizeId(Path.withoutExtension(Path.withoutDirectory(zipPath)));
		lastArchive = zipPath;
		return mountZipBytes(bytes, id, Path.withoutDirectory(zipPath));
		#else
		lastError = 'Opening archives from disk is not supported on this platform. Use a cloud download instead.';
		return null;
		#end
	}

	/**
	 * Mounts any supported archive (.zip, .rar, .7z) from disk. ZIP files use
	 * the built-in reader; RAR/7z use a local 7-Zip/UnRAR tool when available.
	 */
	public static function mountArchiveFile(archivePath:String, ?modId:String):MountResult
	{
		var extension:String = archivePath == null ? '' : Path.extension(archivePath).toLowerCase();
		if (extension == 'zip')
			return mountZipFile(archivePath, modId);
		if (extension != 'rar' && extension != '7z')
		{
			lastError = 'Unsupported archive type: .$extension (use .zip, .rar or .7z)';
			return null;
		}
		if (modId == null)
			modId = Path.withoutExtension(Path.withoutDirectory(archivePath));

		var id:String = sanitizeId(modId);
		lastArchive = archivePath;
		var extracted = ArchiveExtractor.extractFile(archivePath, id);
		if (extracted == null)
		{
			lastError = ArchiveExtractor.lastError;
			return null;
		}
		return registerExtracted(extracted, id, Path.withoutDirectory(archivePath));
	}

	/**
	 * Mounts any supported archive held in memory (cloud downloads).
	 */
	public static function mountArchiveBytes(bytes:Bytes, modId:String, ?archiveName:String):MountResult
	{
		var extension:String = archiveName == null ? '' : Path.extension(archiveName).toLowerCase();
		if (extension == 'zip' || extension.length == 0)
			return mountZipBytes(bytes, modId, archiveName);
		if (extension != 'rar' && extension != '7z')
		{
			lastError = 'Unsupported archive type: .$extension (use .zip, .rar or .7z)';
			return null;
		}

		var id:String = sanitizeId(modId);
		var extracted = ArchiveExtractor.extractBytes(bytes, id, archiveName);
		if (extracted == null)
		{
			lastError = ArchiveExtractor.lastError;
			return null;
		}
		return registerExtracted(extracted, id, archiveName);
	}

	static function registerExtracted(extracted:ExtractedArchive, id:String, archiveName:String):MountResult
	{
		if (extracted == null)
			return null;
		var files:Array<String> = [];
		for (file in extracted.files)
		{
			var normalized:String = VirtualFileSystem.normalize(file);
			if (normalized.length > 0)
				files.push(normalized);
		}
		if (files.length == 0)
		{
			lastError = 'The archive contains no usable files.';
			return null;
		}

		var result:MountResult =
		{
			id: id,
			root: extracted.root,
			virtual: false,
			files: files,
			fileCount: files.length,
			engine: EngineDetector.detect(files),
			archive: archiveName
		};
		mounts.set(id, result);
		if (!sessionMounts.contains(id))
			sessionMounts.push(id);
		UniversalModLoader.registerMount(result);
		lastError = null;
		return result;
	}

	/**
	 * Mounts an archive already held in memory (cloud streaming, web builds).
	 */
	public static function mountZipBytes(bytes:Bytes, modId:String, ?archiveName:String):MountResult
	{
		init(false);
		var id:String = sanitizeId(modId);
		if (id.length == 0)
			id = 'cloud-mod-' + Std.int(Date.now().getTime() / 1000);

		if (bytes == null || bytes.length == 0)
		{
			lastError = 'The archive is empty or invalid.';
			return null;
		}

		var result:MountResult = null;
		#if sys
		result = extractToCache(bytes, id, archiveName);
		#end

		if (result == null)
			result = extractToMemory(bytes, id, archiveName);

		if (result == null)
			return null;

		mounts.set(id, result);
		if (!sessionMounts.contains(id))
			sessionMounts.push(id);

		UniversalModLoader.registerMount(result);
		return result;
	}

	/**
	 * Registers an already existing folder (a normal folder inside `mods/`)
	 * without copying it. Used by the scanner for physical mods.
	 */
	public static function mountDirectory(folder:String, modId:String):MountResult
	{
		var id:String = sanitizeId(modId);
		var files:Array<String> = listFolder(folder);
		var result:MountResult =
		{
			id: id,
			root: folder,
			virtual: false,
			files: files,
			fileCount: files.length,
			engine: EngineDetector.detect(files),
			archive: null
		};
		mounts.set(id, result);
		return result;
	}

	#if sys
	static function extractToCache(bytes:Bytes, id:String, archiveName:String):MountResult
	{
		var folder:String = cacheFolder(id);
		try
		{
			if (FileSystem.exists(folder))
				deleteRecursive(folder);
			createRecursive(folder);

			var entries:List<Entry> = new ZipReader(new BytesInput(bytes)).read();
			var names:Array<String> = [];
			for (entry in entries)
			{
				if (entry == null || entry.fileName == null)
					continue;
				if (entry.fileName.endsWith('/'))
					continue;
				var name:String = VirtualFileSystem.normalize(entry.fileName);
				if (name.length == 0 || isJunk(name))
					continue;
				names.push(name);
			}
			if (names.length == 0)
			{
				lastError = 'The archive contains no usable files.';
				deleteRecursive(folder);
				return null;
			}

			var wrapperRoot:String = ModRootUnwrapper.findRoot(names);
			// Keep extraction and the reported file list identical even when a
			// wrapper root was removed.
			var files:Array<String> = [];
			for (entry in entries)
			{
				if (entry == null || entry.fileName == null)
					continue;
				if (entry.fileName.endsWith('/'))
					continue;

				var relative:String = VirtualFileSystem.normalize(entry.fileName);
				if (relative.length == 0 || isJunk(relative))
					continue;
				if (wrapperRoot.length > 0)
				{
					if (!relative.startsWith(wrapperRoot + '/'))
						continue;
					relative = relative.substr(wrapperRoot.length + 1);
				}
				if (relative.length == 0)
					continue;
				if (entry.data == null || entry.data.length == 0)
					continue;

				var data:Bytes = VirtualFileSystem.entryBytes(entry);
				if (data == null)
					continue;

				var target:String = folder + '/' + relative;
				createRecursive(Path.directory(target));
				File.saveBytes(target, data);
				if (!files.contains(relative))
					files.push(relative);
			}

			if (files.length == 0)
			{
				lastError = 'The archive contains no usable files.';
				deleteRecursive(folder);
				return null;
			}

			return
			{
				id: id,
				root: folder,
				virtual: false,
				files: files,
				fileCount: files.length,
				engine: EngineDetector.detect(files),
				archive: archiveName
			};
		}
		catch (e:Dynamic)
		{
			lastError = 'Extraction failed: $e';
			lastArchive = null;
			return null;
		}
	}
	#end

	static function extractToMemory(bytes:Bytes, id:String, archiveName:String):MountResult
	{
		var prefix:String = 'mods/' + id;
		var mounted:Array<String> = VirtualFileSystem.mountZipStripped(bytes, prefix, archiveName);
		if (mounted.length == 0)
			mounted = VirtualFileSystem.mountZip(bytes, prefix, archiveName);

		if (mounted.length == 0)
		{
			lastError = 'The archive could not be read: no files were mounted.';
			return null;
		}

		var files:Array<String> = [];
		for (entry in mounted)
		{
			var base:String = prefix + '/';
			files.push(entry.startsWith(base) ? entry.substr(base.length) : entry);
		}

		return
		{
			id: id,
			root: VirtualFileSystem.SCHEME + id,
			virtual: true,
			files: files,
			fileCount: files.length,
			engine: EngineDetector.detect(files),
			archive: archiveName
		};
	}

	/**
	 * Moves a mounted mod from the temporary cache to `mods/<id>/`, making it
	 * available on the next launch too.
	 */
	public static function saveModPermanently(modId:String, ?force:Bool = false):Bool
	{
		var id:String = sanitizeId(modId);
		var mount:MountResult = mounts.get(id);
		if (mount == null)
		{
			lastError = 'Mod is not mounted: $id';
			return false;
		}

		#if sys
		var target:String = 'mods/' + id;
		if (mount.root == target)
		{
			UniversalModLoader.setEnabled(id, true);
			return true;
		}

		if (FileSystem.exists(target) && !force)
		{
			lastError = 'The folder mods/$id already exists.';
			return false;
		}

		try
		{
			if (FileSystem.exists(target))
				deleteRecursive(target);
			copyRecursive(mount.root, target);

			var files:Array<String> = listFolder(target);
			var updated:MountResult =
			{
				id: id,
				root: target,
				virtual: false,
				files: files,
				fileCount: files.length,
				engine: mount.engine,
				archive: mount.archive
			};
			mounts.set(id, updated);
			sessionMounts.remove(id);
			UniversalModLoader.registerMount(updated);
			UniversalModLoader.setEnabled(id, true);
			lastError = null;
			return true;
		}
		catch (e:Dynamic)
		{
			lastError = 'Could not copy the mod into the mods folder: $e';
			return false;
		}
		#else
		// Browser builds have no persistent file system: the caller can still
		// keep the mod mounted for the current session.
		lastError = 'Offline saving is not available on this platform.';
		return false;
		#end
	}

	public static function unmount(modId:String):Void
	{
		var id:String = sanitizeId(modId);
		var mount:MountResult = mounts.get(id);
		if (mount == null)
			return;

		#if sys
		if (!mount.virtual && mount.root.indexOf(CACHE_FOLDER) == 0 && FileSystem.exists(mount.root))
			deleteRecursive(mount.root);
		#end

		if (mount.virtual)
		{
			var prefix:String = 'mods/' + id;
			for (file in VirtualFileSystem.list(prefix))
				VirtualFileSystem.remove(prefix + '/' + file);
		}

		mounts.remove(id);
		sessionMounts.remove(id);
		UniversalModLoader.unregister(id);
	}

	public static function isMounted(modId:String):Bool
	{
		return mounts.exists(sanitizeId(modId));
	}

	public static function getMount(modId:String):MountResult
	{
		return mounts.get(sanitizeId(modId));
	}

	public static function listMounts():Array<MountResult>
	{
		var result:Array<MountResult> = [];
		for (id in mounts.keys())
			result.push(mounts.get(id));
		result.sort(function(a, b) return Reflect.compare(a.id, b.id));
		return result;
	}

	/**
	 * Removes temporary caches. When `purgeEverything` is true even the mods
	 * that are still mounted get dropped, which is what the application does
	 * when it closes.
	 */
	public static function cleanup(purgeEverything:Bool = false):Void
	{
		#if sys
		if (!FileSystem.exists(CACHE_FOLDER))
			return;

		var keep:Array<String> = [];
		if (!purgeEverything)
		{
			for (id in sessionMounts)
			{
				var mount:MountResult = mounts.get(id);
				if (mount != null && !mount.virtual && mount.root.indexOf(CACHE_FOLDER) == 0)
					keep.push(mount.root);
			}
		}

		for (entry in FileSystem.readDirectory(CACHE_FOLDER))
		{
			var full:String = CACHE_FOLDER + '/' + entry;
			var keepIt:Bool = false;
			for (kept in keep)
				if (kept == full)
					keepIt = true;
			if (!keepIt)
				safeDelete(full);
		}
		#else
		if (purgeEverything)
			VirtualFileSystem.clear();
		#end
	}

	public static function shutdown():Void
	{
		cleanup(true);
		mounts.clear();
		sessionMounts = [];
		VirtualFileSystem.clear();
	}

	public static function sanitizeId(name:String):String
	{
		if (name == null)
			return '';
		var lower:String = name.toLowerCase();
		if (lower.endsWith('.zip'))
			lower = lower.substr(0, lower.length - 4);
		var out:String = '';
		for (i in 0...lower.length)
		{
			var c:String = lower.charAt(i);
			if ((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-' || c == '_')
				out += c;
			else if (c == ' ' || c == '.')
				out += '-';
		}
		while (out.indexOf('--') > -1)
			out = out.replace('--', '-');
		if (out.startsWith('-'))
			out = out.substr(1);
		if (out.endsWith('-'))
			out = out.substr(0, out.length - 1);
		return out;
	}

	static function isJunk(path:String):Bool
	{
		var p:String = path.toLowerCase();
		return p.startsWith('__macosx/') || p == '.ds_store' || p.endsWith('/.ds_store')
			|| p == 'thumbs.db' || p.endsWith('/thumbs.db');
	}

	#if sys
	public static function listFolder(folder:String):Array<String>
	{
		var result:Array<String> = [];
		if (!FileSystem.exists(folder) || !FileSystem.isDirectory(folder))
			return result;

		var pending:Array<String> = [''];
		while (pending.length > 0)
		{
			var relative:String = pending.shift();
			var current:String = relative.length == 0 ? folder : folder + '/' + relative;
			var entries:Array<String>;
			try
			{
				entries = FileSystem.readDirectory(current);
			}
			catch (e:Dynamic)
			{
				continue;
			}

			for (entry in entries)
			{
				var rel:String = relative.length == 0 ? entry : relative + '/' + entry;
				var full:String = folder + '/' + rel;
				if (FileSystem.isDirectory(full))
					pending.push(rel);
				else
					result.push(rel);
			}

			if (result.length > 60000)
				break;
		}

		result.sort(Reflect.compare);
		return result;
	}

	public static function readFolderText(folder:String, relative:String):String
	{
		var full:String = folder + '/' + relative;
		if (!FileSystem.exists(full))
			return null;
		try
		{
			return File.getContent(full);
		}
		catch (e:Dynamic)
		{
			return null;
		}
	}

	static function createRecursive(folder:String):Void
	{
		if (folder == null || folder.length == 0 || FileSystem.exists(folder))
			return;
		createRecursive(Path.directory(folder));
		FileSystem.createDirectory(folder);
	}

	/**
	 * Windows' legacy file APIs stop at MAX_PATH (260 characters), and mod
	 * caches routinely contain deeper paths. Resolve relative paths and add
	 * the `\\?\` prefix before handing them to the system API.
	 */
	static function longPath(path:String):String
	{
		#if windows
		if (path == null || path.length == 0)
			return path;

		var isAbsolute:Bool = (path.length > 1 && path.charAt(1) == ':')
			|| path.startsWith('\\\\') || path.startsWith('//');
		var absolute:String = isAbsolute ? path : FileSystem.fullPath(path);
		absolute = absolute.split('/').join('\\');

		if (absolute.startsWith('\\\\?\\'))
			return absolute;
		if (absolute.startsWith('\\\\'))
			return '\\\\?\\UNC\\' + absolute.substr(2);
		if (absolute.length >= 240)
			return '\\\\?\\' + absolute;
		return absolute;
		#else
		return path;
		#end
	}

	/**
	 * Best-effort deletion used for cache maintenance. A locked, unreadable or
	 * over-long entry must never block startup or shutdown, so every failure is
	 * logged and ignored.
	 */
	public static function safeDelete(path:String):Void
	{
		#if sys
		try
		{
			var target:String = longPath(path);
			if (!FileSystem.exists(target))
				return;

			if (FileSystem.isDirectory(target))
				deleteRecursive(path);
			else
				FileSystem.deleteFile(target);
		}
		catch (e:Dynamic)
		{
			Sys.println('[VirtualModMounter] Could not delete $path: $e');
		}
		#end
	}

	static function deleteRecursive(folder:String):Void
	{
		var target:String = longPath(folder);
		if (!FileSystem.exists(target))
			return;

		if (!FileSystem.isDirectory(target))
		{
			try
			{
				FileSystem.deleteFile(target);
			}
			catch (e:Dynamic)
			{
				Sys.println('[VirtualModMounter] Could not delete $folder: $e');
			}
			return;
		}

		for (entry in FileSystem.readDirectory(target))
		{
			var full:String = folder + '/' + entry;
			try
			{
				if (FileSystem.isDirectory(longPath(full)))
					deleteRecursive(full);
				else
					FileSystem.deleteFile(longPath(full));
			}
			catch (e:Dynamic)
			{
				Sys.println('[VirtualModMounter] Could not delete $full: $e');
			}
		}

		try
		{
			FileSystem.deleteDirectory(target);
		}
		catch (e:Dynamic)
		{
			Sys.println('[VirtualModMounter] Could not remove folder $folder: $e');
		}
	}

	static function copyRecursive(from:String, to:String):Void
	{
		if (FileSystem.isDirectory(from))
		{
			createRecursive(to);
			for (entry in FileSystem.readDirectory(from))
				copyRecursive(from + '/' + entry, to + '/' + entry);
		}
		else
		{
			createRecursive(Path.directory(to));
			File.copy(from, to);
		}
	}
	#else
	/** Web builds have no disk; list the files mounted in RAM instead. */
	public static function listFolder(folder:String):Array<String>
	{
		return VirtualFileSystem.list(folder);
	}
	#end
}
