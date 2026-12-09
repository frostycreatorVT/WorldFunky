package core;

import haxe.io.Bytes;
import haxe.io.BytesInput;
import haxe.io.Path;
import haxe.zip.Entry;
import haxe.zip.Reader as ZipReader;
#if sys
import sys.io.File;
import sys.FileSystem;
#end

typedef ExtractedArchive =
{
	var root:String;
	var files:Array<String>;
}

typedef ExtractorSpec =
{
	var command:String;
	var prefix:Array<String>;
	/** True when the command is Windows bsdtar (`tar.exe -xf ... -C ...`). */
	var tar:Bool;
}

/**
 * Extracts `.zip`, `.rar` and `.7z` packs.
 *
 * ZIP files use the built-in `haxe.zip` reader whenever possible. When a
 * third-party tool is required, the engine tries a bundled/system 7-Zip or
 * UnRAR first, then the Windows `tar.exe` (bsdtar) fallback, which can read
 * zip, 7z and most rar archives. Extracted wrapper folders are removed with
 * `ModRootUnwrapper` before the mod is registered.
 *
 * Missing tools produce a clean English error instead of crashing.
 */
class ArchiveExtractor
{
	public static var lastError:String = null;

	public static var supported:Bool = #if sys true #else false #end;

	public static function extractFile(archivePath:String, modId:String):ExtractedArchive
	{
		#if sys
		lastError = null;
		if (archivePath == null || !FileSystem.exists(archivePath))
		{
			lastError = 'Archive not found: $archivePath';
			return null;
		}

		var ext:String = Path.extension(archivePath).toLowerCase();
		if (ext != 'zip' && ext != 'rar' && ext != '7z')
		{
			lastError = 'Unsupported archive type: .$ext (use .zip, .rar or .7z)';
			return null;
		}

		var folder:String = VirtualModMounter.cacheFolder(modId) + '_external';
		try
		{
			if (FileSystem.exists(folder))
				deleteRecursive(folder);
			FileSystem.createDirectory(folder);

			var extractedOk:Bool = false;
			var spec:ExtractorSpec = findExtractor(ext);
			if (spec != null)
				extractedOk = runExtractor(spec, archivePath, folder) == 0;

			// tar (macOS/Linux) and tar.exe (Windows) read zip, 7z and most
			// rar archives. They are the cross-platform fallback when 7-Zip or
			// UnRAR is not installed.
			if (!extractedOk)
			{
				var tar:String = findTar();
				if (tar != null && (spec == null || spec.command != tar))
				{
					resetFolder(folder);
					extractedOk = Sys.command(tar, ['-xf', archivePath, '-C', folder]) == 0;
				}
			}

			// macOS/Linux commonly ship `unzip` even when tar is busybox-based.
			if (!extractedOk && ext == 'zip')
			{
				var unzip:String = findUnzip();
				if (unzip != null)
				{
					resetFolder(folder);
					extractedOk = Sys.command(unzip, ['-o', '-q', archivePath, '-d', folder]) == 0;
				}
			}

			// Last resort for ZIP: the built-in reader works even on systems
			// without any external tool.
			if (!extractedOk && ext == 'zip')
			{
				resetFolder(folder);
				extractedOk = extractZipNative(archivePath, folder);
			}

			if (!extractedOk)
			{
				lastError = 'Extraction failed for .$ext. Install 7-Zip / unrar / tar / unzip or place 7za in the bin folder.';
				deleteRecursive(folder);
				return null;
			}

			var found:Array<String> = listFiles(folder, '');
			if (found.length == 0)
			{
				lastError = 'The archive contains no usable files.';
				deleteRecursive(folder);
				return null;
			}

			var root:String = folder;
			var files:Array<String> = found;
			var wrapper:String = ModRootUnwrapper.findRoot(found);
			if (wrapper.length > 0)
			{
				root = folder + '/' + wrapper;
				files = ModRootUnwrapper.strip(found, wrapper);
			}

			if (files.length == 0)
			{
				lastError = 'The archive contains no usable files.';
				deleteRecursive(folder);
				return null;
			}

			return {root: root, files: files};
		}
		catch (e:Dynamic)
		{
			lastError = 'Extraction failed: $e';
			return null;
		}
		#else
		lastError = 'Archive extraction is not available on this platform.';
		return null;
		#end
	}

	public static function extractBytes(bytes:Bytes, modId:String, archiveName:String):ExtractedArchive
	{
		#if sys
		if (bytes == null || bytes.length == 0)
		{
			lastError = 'The downloaded archive is empty.';
			return null;
		}

		var ext:String = Path.extension(archiveName == null ? '' : archiveName).toLowerCase();
		if (ext != 'zip' && ext != 'rar' && ext != '7z')
			ext = '7z';

		VirtualModMounter.init(false);
		var incoming:String = VirtualModMounter.cacheRoot() + '/_incoming';
		if (!FileSystem.exists(incoming))
			FileSystem.createDirectory(incoming);
		var safeName:String = VirtualModMounter.sanitizeId(modId) + '.' + ext;
		var temporary:String = incoming + '/' + safeName;
		try
		{
			File.saveBytes(temporary, bytes);
			var result:ExtractedArchive = extractFile(temporary, modId);
			try
			{
				if (FileSystem.exists(temporary))
					FileSystem.deleteFile(temporary);
			}
			catch (e:Dynamic) {}
			return result;
		}
		catch (e:Dynamic)
		{
			lastError = 'Could not prepare the archive: $e';
			return null;
		}
		#else
		lastError = 'Archive extraction is not available on this platform.';
		return null;
		#end
	}

	#if sys
	static function runExtractor(spec:ExtractorSpec, archivePath:String, folder:String):Int
	{
		var args:Array<String> = spec.prefix.copy();
		if (spec.tar)
		{
			args = ['-xf', archivePath, '-C', folder];
		}
		else if (spec.command.toLowerCase().indexOf('unrar') >= 0)
		{
			args.push(archivePath);
			args.push(folder + '/');
		}
		else
		{
			args.push('-o' + folder);
			args.push(archivePath);
		}
		return Sys.command(spec.command, args);
	}

	static function resetFolder(folder:String):Void
	{
		if (FileSystem.exists(folder))
			deleteRecursive(folder);
		FileSystem.createDirectory(folder);
	}

	static function extractZipNative(archivePath:String, folder:String):Bool
	{
		try
		{
			var entries:List<Entry> = new ZipReader(new BytesInput(File.getBytes(archivePath))).read();
			for (entry in entries)
			{
				if (entry == null || entry.fileName == null)
					continue;
				if (entry.fileName.endsWith('/'))
					continue;
				var relative:String = VirtualFileSystem.normalize(entry.fileName);
				if (relative.length == 0 || isJunk(relative))
					continue;
				if (entry.data == null || entry.data.length == 0)
					continue;

				var data:Bytes = VirtualFileSystem.entryBytes(entry);
				if (data == null)
					continue;

				var target:String = folder + '/' + relative;
				createRecursive(Path.directory(target));
				File.saveBytes(target, data);
			}
			return listFiles(folder, '').length > 0;
		}
		catch (e:Dynamic)
		{
			return false;
		}
	}

	static function findExtractor(ext:String):ExtractorSpec
	{
		var sevenZipArgs:Array<String> = ['x', '-y'];
		var rarArgs:Array<String> = ['x', '-y'];

		#if windows
		var candidates:Array<String> = [
			'bin/7za.exe',
			'bin/7z.exe',
			'C:/Program Files/7-Zip/7z.exe',
			'C:/Program Files (x86)/7-Zip/7z.exe',
			'bin/unrar.exe',
			'7za.exe',
			'7z.exe',
			'unrar.exe'
		];
		#else
		var candidates:Array<String> = ['bin/7za', 'bin/7z', 'bin/unrar', '7za', '7z', 'unrar'];
		#end

		for (candidate in candidates)
		{
			var isUnrar:Bool = candidate.toLowerCase().indexOf('unrar') >= 0;
			var available:Bool = (candidate.indexOf('/') >= 0 || candidate.indexOf('\\') >= 0)
				? FileSystem.exists(candidate)
				: commandExists(candidate);
			if (!available)
				continue;
			if (isUnrar)
			{
				if (ext == 'rar')
					return {command: candidate, prefix: rarArgs, tar: false};
				continue;
			}
			return {command: candidate, prefix: sevenZipArgs, tar: false};
		}

		var tar:String = findTar();
		if (tar != null)
			return {command: tar, prefix: [], tar: true};
		return null;
	}

	static function findTar():String
	{
		#if windows
		var candidates:Array<String> = ['C:/Windows/System32/tar.exe', 'tar.exe', 'tar'];
		#else
		var candidates:Array<String> = ['tar'];
		#end
		for (candidate in candidates)
		{
			var available:Bool = candidate.indexOf('/') >= 0 ? FileSystem.exists(candidate) : commandExists(candidate);
			if (available)
				return candidate;
		}
		return null;
	}

	static function findUnzip():String
	{
		var candidates:Array<String> = ['unzip'];
		for (candidate in candidates)
		{
			if (commandExists(candidate))
				return candidate;
		}
		return null;
	}

	static function commandExists(command:String):Bool
	{
		try
		{
			#if windows
			return Sys.command('where', [command]) == 0;
			#else
			return Sys.command('which', [command]) == 0;
			#end
		}
		catch (e:Dynamic)
		{
			return false;
		}
	}

	static function listFiles(root:String, relative:String):Array<String>
	{
		var result:Array<String> = [];
		var current:String = relative.length == 0 ? root : root + '/' + relative;
		for (entry in FileSystem.readDirectory(current))
		{
			if (entry == '.' || entry == '..' || entry.indexOf('.cache') == 0)
				continue;
			var childRelative:String = relative.length == 0 ? entry : relative + '/' + entry;
			var child:String = root + '/' + childRelative;
			if (FileSystem.isDirectory(child))
				result = result.concat(listFiles(root, childRelative));
			else
				result.push(childRelative.replace('\\', '/'));
		}
		return result;
	}

	static function createRecursive(path:String):Void
	{
		if (path == null || path.length == 0 || path == '.' || FileSystem.exists(path))
			return;
		createRecursive(Path.directory(path));
		FileSystem.createDirectory(path);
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

	static function deleteRecursive(path:String):Void
	{
		// Cache entries can exceed Windows' MAX_PATH; the mounter performs the
		// long-path-aware, failure-tolerant deletion.
		VirtualModMounter.safeDelete(path);
	}
	#end
}
