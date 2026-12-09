package online;

import core.UniversalModLoader;
import core.UniversalTypes.GameBananaMod;
import core.UniversalTypes.MountResult;
import core.VirtualModMounter;
import haxe.io.Bytes;
import openfl.events.Event;
import openfl.events.IOErrorEvent;
import openfl.events.ProgressEvent;
import openfl.net.URLLoader;
import openfl.net.URLLoaderDataFormat;
import openfl.net.URLRequest;

/**
 * Streams a GameBanana archive into the game and mounts it without requiring
 * the player to unpack or copy anything.
 *
 * Native builds unpack the downloaded bytes into `.cache/virtual_mods`; HTML5
 * keeps them in `VirtualFileSystem`. In both cases the mod is registered with
 * `UniversalModLoader` as soon as the transfer completes, so the menus and
 * `Paths` pick it up immediately.
 */
class CloudModStreamer
{
	public static var isDownloading:Bool = false;
	public static var progress:Float = 0;
	public static var bytesLoaded:Int = 0;
	public static var bytesTotal:Int = 0;
	public static var lastError:String = null;
	public static var activeMod:GameBananaMod = null;
	public static var lastMount:MountResult = null;

	static var request:URLLoader = null;
	static var onProgressCallback:Float->Void = null;
	static var onCompleteCallback:MountResult->Void = null;
	static var onErrorCallback:String->Void = null;
	static var cancelled:Bool = false;

	/**
	 * Starts an asynchronous download. Returns false when a transfer is already
	 * running or when the record has no usable download link.
	 */
	public static function stream(mod:GameBananaMod, ?onProgress:Float->Void, ?onComplete:MountResult->Void, ?onError:String->Void):Bool
	{
		if (mod == null)
			return fail('Invalid mod.');

		// Feed records often contain only metadata. Resolve the DownloadPage
		// first so `_aFiles` can provide the real archive link.
		if (mod.downloadUrl == null || mod.downloadUrl.length == 0)
		{
			GameBananaAPI.resolveDownload(mod, function(resolved:GameBananaMod)
			{
				beginDownload(resolved, onProgress, onComplete, onError);
			}, function(error:String)
			{
				cancel();
				lastError = error;
				if (onError != null)
					onError(error);
			});
			return true;
		}

		return beginDownload(mod, onProgress, onComplete, onError);
	}

	static function beginDownload(mod:GameBananaMod, ?onProgress:Float->Void, ?onComplete:MountResult->Void, ?onError:String->Void):Bool
	{
		var url:String = GameBananaAPI.proxify(mod.downloadUrl == null ? '' : mod.downloadUrl);
		if (url.length == 0)
			return fail('No download link is available for "${mod.name}".');

		cancel();
		lastError = null;
		lastMount = null;
		activeMod = mod;
		progress = 0;
		bytesLoaded = 0;
		bytesTotal = mod.fileSize > 0 ? mod.fileSize : 0;
		isDownloading = true;
		cancelled = false;
		onProgressCallback = onProgress;
		onCompleteCallback = onComplete;
		onErrorCallback = onError;

		request = new URLLoader();
		request.dataFormat = URLLoaderDataFormat.BINARY;

		request.addEventListener(ProgressEvent.PROGRESS, function(event:ProgressEvent)
		{
			bytesLoaded = Math.round(event.bytesLoaded);
			bytesTotal = Math.round(event.bytesTotal) > 0 ? Math.round(event.bytesTotal) : bytesTotal;
			progress = bytesTotal > 0 ? Math.min(1, bytesLoaded / bytesTotal) : 0;
			if (onProgressCallback != null)
				onProgressCallback(progress);
		});

		request.addEventListener(Event.COMPLETE, function(_)
		{
			var current:URLLoader = request;
			request = null;
			if (!isDownloading || cancelled)
				return;

			var bytes:Bytes = ImageLoader.byteArrayToBytes(current.data);
			if (bytes == null || bytes.length == 0)
			{
				fail('The downloaded archive is empty.');
				return;
			}

			bytesLoaded = bytes.length;
			bytesTotal = bytes.length;
			progress = 1;
			if (onProgressCallback != null)
				onProgressCallback(1);

			var id:String = modId(mod);
			var mount:MountResult = VirtualModMounter.mountArchiveBytes(bytes, id, mod.fileName);
			if (mount == null)
			{
				fail(VirtualModMounter.lastError == null ? 'Could not mount the archive.' : VirtualModMounter.lastError);
				return;
			}

			UniversalModLoader.refresh();
			lastMount = mount;
			isDownloading = false;
			activeMod = mod;
			if (onCompleteCallback != null)
				onCompleteCallback(mount);
		});

		request.addEventListener(IOErrorEvent.IO_ERROR, function(event:IOErrorEvent)
		{
			fail('Download failed: ' + (event.text == null ? 'network error' : event.text));
		});

		try
		{
			request.load(new URLRequest(url));
		}
		catch (e:Dynamic)
		{
			fail('Download request failed: $e');
		}
		return true;
	}

	/**
	 * Aborts the active transfer. Already downloaded bytes are discarded; a
	 * previously mounted mod is left untouched.
	 */
	public static function cancel():Void
	{
		if (request != null)
		{
			cancelled = true;
			try
			{
				request.close();
			}
			catch (e:Dynamic) {}
			request = null;
		}
		isDownloading = false;
		progress = 0;
		bytesLoaded = 0;
		onProgressCallback = null;
		onCompleteCallback = null;
		onErrorCallback = null;
	}

	static function fail(message:String):Bool
	{
		lastError = message;
		isDownloading = false;
		request = null;
		if (onErrorCallback != null)
			onErrorCallback(message);
		onProgressCallback = null;
		onCompleteCallback = null;
		onErrorCallback = null;
		return false;
	}

	/** Stable id used for both the cache folder and the virtual mount. */
	public static function modId(mod:GameBananaMod):String
	{
		if (mod == null)
			return '';
		return VirtualModMounter.sanitizeId('gb' + mod.id + '-' + mod.name);
	}

	public static function isMounted(mod:GameBananaMod):Bool
	{
		return mod != null && VirtualModMounter.isMounted(modId(mod));
	}

	public static function saveOffline(mod:GameBananaMod):Bool
	{
		return VirtualModMounter.saveModPermanently(modId(mod));
	}

	public static function formatProgress():String
	{
		if (!isDownloading)
			return '';
		if (bytesTotal > 0)
			return GameBananaAPI.formatSize(bytesLoaded) + ' / ' + GameBananaAPI.formatSize(bytesTotal)
				+ ' (' + Math.round(progress * 100) + '%)';
		return GameBananaAPI.formatSize(bytesLoaded);
	}
}
