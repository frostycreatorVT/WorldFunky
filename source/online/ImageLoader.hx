package online;

import haxe.io.Bytes;
import openfl.net.URLLoader;
import openfl.net.URLLoaderDataFormat;
import openfl.net.URLRequest;
import openfl.display.BitmapData;
import openfl.events.Event;
import openfl.events.IOErrorEvent;
import openfl.events.ProgressEvent;

/**
 * Asynchronous bitmap downloader used by the GameBanana browser for covers.
 *
 * Downloads raw bytes and decodes them with `BitmapData.fromBytes`, which works
 * both on native targets and on HTML5 builds without requiring CORS-enabled
 * `Loader` support.
 */
class ImageLoader
{
	static var cache:Map<String, BitmapData> = new Map<String, BitmapData>();
	static var pending:Array<URLLoader> = [];
	public static var lastError:String = null;
	static var maxCacheSize:Int = 48;

	public static function load(url:String, onLoaded:BitmapData->Void, ?onError:String->Void = null, ?corsProxy:String = ''):Void
	{
		if (url == null || url.length == 0)
		{
			if (onError != null)
				onError('URL immagine vuoto');
			return;
		}

		var finalUrl:String = url;
		if (corsProxy != null && corsProxy.length > 0)
			finalUrl = applyProxy(url, corsProxy);

		if (cache.exists(finalUrl))
		{
			if (onLoaded != null)
				onLoaded(cache.get(finalUrl));
			return;
		}

		var request:URLLoader = new URLLoader();
		request.dataFormat = URLLoaderDataFormat.BINARY;
		pending.push(request);

		request.addEventListener(Event.COMPLETE, function(_)
		{
			removePending(request);
			try
			{
				var bytes:Bytes = byteArrayToBytes(cast request.data);
				var bitmap:BitmapData = bytes == null ? null : BitmapData.fromBytes(bytes);
				if (bitmap == null)
				{
					lastError = 'Could not decode image: $url';
					if (onError != null)
						onError(lastError);
					return;
				}
				trimCache();
				cache.set(finalUrl, bitmap);
				if (onLoaded != null)
					onLoaded(bitmap);
			}
			catch (e:Dynamic)
			{
				lastError = 'Immagine non valida ($url): $e';
				if (onError != null)
					onError(lastError);
			}
		});

		request.addEventListener(IOErrorEvent.IO_ERROR, function(event:IOErrorEvent)
		{
			removePending(request);
			lastError = 'Download immagine fallito: ${event.text}';
			if (onError != null)
				onError(lastError);
		});

		try
		{
			request.load(new URLRequest(finalUrl));
		}
		catch (e:Dynamic)
		{
			removePending(request);
			lastError = 'Image request failed: $e';
			if (onError != null)
				onError(lastError);
		}
	}

	public static function getCached(url:String):BitmapData
	{
		return cache.get(url);
	}

	public static function clear():Void
	{
		for (bitmap in cache)
		{
			if (bitmap != null)
				bitmap.dispose();
		}
		cache = new Map<String, BitmapData>();
	}

	public static function cachedCount():Int
	{
		var count:Int = 0;
		for (key in cache.keys())
			count++;
		return count;
	}

	static function trimCache():Void
	{
		while (cachedCount() >= maxCacheSize)
		{
			var removed:Bool = false;
			for (key in cache.keys())
			{
				var bitmap:BitmapData = cache.get(key);
				if (bitmap != null)
					bitmap.dispose();
				cache.remove(key);
				removed = true;
				break;
			}
			if (!removed)
				break;
		}
	}

	static function removePending(request:URLLoader):Void
	{
		if (pending.contains(request))
			pending.remove(request);
	}

	public static function cancelAll():Void
	{
		for (request in pending.copy())
		{
			try
			{
				request.close();
			}
			catch (e:Dynamic) {}
		}
		pending = [];
	}

	public static function applyProxy(url:String, proxy:String):String
	{
		if (proxy == null || proxy.length == 0)
			return url;
		if (proxy.indexOf('{url}') > -1)
			return proxy.split('{url}').join(StringTools.urlEncode(url));
		if (proxy.indexOf('%s') > -1)
			return proxy.split('%s').join(StringTools.urlEncode(url));
		return proxy + StringTools.urlEncode(url);
	}

	public static function byteArrayToBytes(data:Dynamic):Bytes
	{
		if (data == null)
			return null;
		if (Std.isOfType(data, Bytes))
			return cast data;

		// Some targets hand back an openfl ByteArray instead of haxe.io.Bytes.
		// Read it through its ByteArray API and copy it into haxe.io.Bytes.
		var input:openfl.utils.ByteArray = cast data;
		if (input == null)
			return null;

		var oldPosition:Int = input.position;
		input.position = 0;
		var output:Bytes = Bytes.alloc(input.length);
		for (i in 0...input.length)
			output.set(i, input.readByte());
		input.position = oldPosition;
		return output;
	}
}
