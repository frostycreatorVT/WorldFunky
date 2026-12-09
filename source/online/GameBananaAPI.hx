package online;

import core.EngineDetector;
import core.UniversalTypes.GameBananaFile;
import core.UniversalTypes.GameBananaMod;
import haxe.Http;
import haxe.Json;

/**
 * Dependency free client for the public GameBanana API v11.
 *
 * The endpoints in this file are deliberately kept clean and URL encoded.
 * `_idGameRow=8694` is Friday Night Funkin'. A configurable `corsProxyUrl`
 * keeps the same code usable on HTML5, where gamebanana.com does not send CORS
 * headers for arbitrary origins.
 */
class GameBananaAPI
{
	public static inline var API_ROOT:String = 'https://gamebanana.com/apiv11';
	public static inline var FNF_GAME_ID:Int = 8694;

	public static var corsProxyUrl:String = '';
	public static var userAgent:String = 'WorldFunky/1.0';
	public static var lastError:String = null;
	public static var lastUrl:String = '';

	/**
	 * Loads one page of mods. An empty `query` uses the FNF submit feed, while
	 * a non-empty query uses the GameBanana search endpoint.
	 */
	public static function browse(?query:String = '', ?page:Int = 1, ?perPage:Int = 15, ?onSuccess:Array<GameBananaMod>->Void = null,
			?onError:String->Void = null, ?sort:String = 'default'):Void
	{
		if (page < 1)
			page = 1;
		if (perPage < 1)
			perPage = 15;

		var url:String = buildUrl(query, page, perPage, sort);
		requestJson(url, function(json:Dynamic)
		{
			var result:Array<GameBananaMod> = parseIndex(json);
			lastError = null;
			if (onSuccess != null)
				onSuccess(result);
		}, function(error:String)
		{
			lastError = error;
			if (onError != null)
				onError(error);
		});
	}

	/** Builds the exact public API URL used for a feed or a search request. */
	public static function buildUrl(?query:String = '', ?page:Int = 1, ?perPage:Int = 15, ?sort:String = 'default'):String
	{
		if (page < 1)
			page = 1;
		if (perPage < 1)
			perPage = 15;

		if (query != null && query.length > 0)
			return proxify(searchUrl(query, page));

		return proxify(feedUrl(page, perPage));
	}

	public static function feedUrl(page:Int = 1, perPage:Int = 15):String
	{
		return API_ROOT + '/Game/' + FNF_GAME_ID + '/Subfeed?_nPage=' + page + '&_nPerpage=' + perPage
			+ '&_csvModelInclusions=Mod';
	}

	public static function searchUrl(query:String, page:Int = 1):String
	{
		return API_ROOT + '/Util/Search/Results?_sSearchString=' + StringTools.urlEncode(query)
			+ '&_idGameRow=' + FNF_GAME_ID + '&_sModelName=Mod&_nPage=' + page;
	}

	public static function downloadPageUrl(modId:Int):String
	{
		return API_ROOT + '/Mod/' + modId + '/DownloadPage';
	}

	/**
	 * Adds the configured CORS proxy. `{url}` is replaced when present,
	 * otherwise the url is appended url-encoded.
	 */
	public static function proxify(url:String):String
	{
		lastUrl = url;
		if (corsProxyUrl == null || corsProxyUrl.length == 0)
			return url;

		if (corsProxyUrl.indexOf('{url}') > -1)
			return corsProxyUrl.split('{url}').join(StringTools.urlEncode(url));

		if (corsProxyUrl.indexOf('%s') > -1)
			return corsProxyUrl.split('%s').join(StringTools.urlEncode(url));

		return corsProxyUrl + StringTools.urlEncode(url);
	}

	public static function parseIndex(json:Dynamic):Array<GameBananaMod>
	{
		var result:Array<GameBananaMod> = [];
		if (json == null)
			return result;

		var records:Dynamic = Reflect.field(json, '_aRecords');
		if (records == null)
			records = json;
		if (!Std.isOfType(records, Array))
			return result;

		for (record in (cast records:Array<Dynamic>))
		{
			var mod:GameBananaMod = parseRecord(record);
			if (mod != null)
				result.push(mod);
		}
		return result;
	}

	public static function totalRecords(json:Dynamic):Int
	{
		if (json == null)
			return 0;
		var metadata:Dynamic = Reflect.field(json, '_aMetadata');
		if (metadata == null)
			return 0;
		var value:Dynamic = Reflect.field(metadata, '_nRecordCount');
		return value == null ? 0 : Std.parseInt(Std.string(value));
	}

	public static function parseRecord(record:Dynamic):GameBananaMod
	{
		if (record == null)
			return null;

		var idValue:Int = intField(record, ['_idRow', 'id']);
		var name:String = stringField(record, ['_sName', 'name'], idValue > 0 ? 'Mod #' + idValue : 'Unknown mod');

		var submitter:Dynamic = Reflect.field(record, '_aSubmitter');
		var author:String = submitter == null ? '' : stringField(submitter, ['_sName', 'name'], '');
		if (author.length == 0)
			author = stringField(record, ['_sOwner', '_sUsername', 'author'], 'Unknown author');

		var category:Dynamic = Reflect.field(record, '_aSubCategory');
		if (category == null)
			category = Reflect.field(record, '_aCategory');
		if (category == null)
			category = Reflect.field(record, '_aRootCategory');
		var categoryName:String = '';
		if (category != null)
		{
			if (Std.isOfType(category, String))
				categoryName = cast category;
			else
				categoryName = stringField(category, ['_sName', 'name'], '');
		}
		if (categoryName.length == 0)
			categoryName = 'FNF Mod';

		var imageUrl:String = parseImage(record);
		var parsedFile:GameBananaFile = findArchiveFile(Reflect.field(record, '_aFiles'));

		var downloadUrl:String = parsedFile == null ? '' : parsedFile.url;
		var fileName:String = parsedFile == null ? '' : parsedFile.name;
		var fileSize:Int = parsedFile == null ? 0 : parsedFile.size;

		var profileUrl:String = normalizeUrl(stringField(record, ['_sProfileUrl', 'profile'], ''));
		var description:String = stringField(record, ['_sDescription', 'description'], '');

		var mod:GameBananaMod =
		{
			id: idValue,
			name: name,
			author: author,
			category: categoryName,
			profileUrl: profileUrl,
			imageUrl: imageUrl,
			downloadUrl: downloadUrl,
			fileName: fileName,
			fileSize: fileSize,
			dateAdded: intField(record, ['_tsDateAdded', 'date']),
			likeCount: intField(record, ['_nLikeCount', 'likes']),
			engineHint: guessEngine(name + ' ' + categoryName + ' ' + description)
		};
		return mod;
	}

	/**
	 * Loads the DownloadPage for a mod and returns the first valid archive.
	 * This is required for feed entries that do not include `_aFiles`.
	 */
	public static function fetchDownloadPage(modId:Int, onSuccess:GameBananaFile->Void, onError:String->Void):Void
	{
		if (modId <= 0)
		{
			onError('Invalid GameBanana mod id.');
			return;
		}

		requestJson(downloadPageUrl(modId), function(json:Dynamic)
		{
			var files:Dynamic = json == null ? null : Reflect.field(json, '_aFiles');
			var archive:GameBananaFile = findArchiveFile(files);
			if (archive == null)
			{
				onError('No downloadable .zip, .rar or .7z archive was found for this mod.');
				return;
			}
			onSuccess(archive);
		}, onError);
	}

	/**
	 * Ensures a mod has a usable download URL, fetching the DownloadPage when
	 * the feed only supplied metadata. The same mod instance is updated.
	 */
	public static function resolveDownload(mod:GameBananaMod, onSuccess:GameBananaMod->Void, onError:String->Void):Void
	{
		if (mod == null)
		{
			onError('Invalid mod.');
			return;
		}

		if (mod.downloadUrl != null && mod.downloadUrl.length > 0)
		{
			onSuccess(mod);
			return;
		}

		fetchDownloadPage(mod.id, function(archive:GameBananaFile)
		{
			mod.downloadUrl = archive.url;
			mod.fileName = archive.name;
			if (archive.size > 0)
				mod.fileSize = archive.size;
			onSuccess(mod);
		}, onError);
	}

	/** Extracts the first archive entry from an `_aFiles` payload. */
	public static function findArchiveFile(files:Dynamic):GameBananaFile
	{
		if (files == null)
			return null;
		if (Std.isOfType(files, Array))
		{
			for (entry in (cast files:Array<Dynamic>))
			{
				var archive:GameBananaFile = parseFile(entry);
				if (archive != null)
					return archive;
			}
		}
		return null;
	}

	public static function parseFile(file:Dynamic):GameBananaFile
	{
		if (file == null)
			return null;

		var name:String = stringField(file, ['_sFile', 'name', '_sFilename'], '');
		var lower:String = name.toLowerCase();
		if (!(lower.endsWith('.zip') || lower.endsWith('.rar') || lower.endsWith('.7z')))
			return null;

		var url:String = normalizeUrl(stringField(file, ['_sDownloadUrl', '_sUrl', 'download', 'url'], ''));
		var idValue:Int = intField(file, ['_idRow', 'id']);
		if (url.length == 0 && idValue > 0)
			url = 'https://gamebanana.com/dl/' + idValue;
		if (url.length == 0)
			return null;

		return {
			id: idValue,
			name: name,
			url: url,
			size: intField(file, ['_nFilesize', '_nFileSize', 'size'])
		};
	}

	public static function guessEngine(text:String):String
	{
		var lower:String = text.toLowerCase();
		if (lower.indexOf('v-slice') > -1 || lower.indexOf('vslice') > -1)
			return EngineDetector.VSLICE;
		if (lower.indexOf('p-slice') > -1 || lower.indexOf('pslice') > -1)
			return EngineDetector.PSLICE;
		if (lower.indexOf('codename') > -1)
			return EngineDetector.CODENAME;
		if (lower.indexOf('kade') > -1)
			return EngineDetector.KADE;
		if (lower.indexOf('forever') > -1)
			return EngineDetector.FOREVER;
		if (lower.indexOf('fps plus') > -1 || lower.indexOf('fps+') > -1)
			return EngineDetector.FPS_PLUS;
		if (lower.indexOf('yoshi') > -1)
			return EngineDetector.YOSHI;
		if (lower.indexOf('psych 0.5') > -1)
			return EngineDetector.PSYCH_05;
		if (lower.indexOf('psych 0.6') > -1)
			return EngineDetector.PSYCH_06;
		if (lower.indexOf('psych 1.0') > -1)
			return EngineDetector.PSYCH_10;
		if (lower.indexOf('psych') > -1)
			return EngineDetector.PSYCH_07;
		return EngineDetector.UNKNOWN;
	}

	public static function requestJson(url:String, onSuccess:Dynamic->Void, onError:String->Void):Void
	{
		lastUrl = url;
		var request:Http = new Http(url);
		request.setHeader('User-Agent', userAgent);
		request.setHeader('Accept', 'application/json');

		var failed:Bool = false;
		request.onStatus = function(status:Int)
		{
			if (status >= 400 && !failed)
			{
				failed = true;
				onError('HTTP Error #' + status);
			}
		};

		request.onData = function(raw:String)
		{
			if (failed)
				return;
			if (raw == null || raw.length == 0)
			{
				failed = true;
				onError('Empty response from GameBanana.');
				return;
			}
			try
			{
				var json:Dynamic = Json.parse(raw);
				if (json == null)
				{
					failed = true;
					onError('Could not read the GameBanana response.');
					return;
				}
				onSuccess(json);
			}
			catch (e:Dynamic)
			{
				failed = true;
				onError('Could not read the GameBanana response: ' + Std.string(e));
			}
		};

		request.onError = function(error:String)
		{
			if (failed)
				return;
			failed = true;
			if (error == null || error.length == 0)
				onError('Network error: could not reach GameBanana.');
			else
				onError('Network error: ' + error);
		};

		try
		{
			request.request(false);
		}
		catch (e:Dynamic)
		{
			if (!failed)
				onError('Network request failed: ' + Std.string(e));
		}
	}

	public static function fetchProfile(username:String, onSuccess:Dynamic->Void, onError:String->Void):Void
	{
		var url:String = proxify(API_ROOT + '/Member/ProfilePage?_sName=' + StringTools.urlEncode(username));
		requestJson(url, onSuccess, onError);
	}

	static function parseImage(record:Dynamic):String
	{
		var media:Dynamic = Reflect.field(record, '_aPreviewMedia');
		if (media == null)
			return '';

		var images:Dynamic = Reflect.field(media, '_aImages');
		if (images == null || !Std.isOfType(images, Array))
			return '';

		var list:Array<Dynamic> = cast images;
		if (list.length == 0)
			return '';

		var image:Dynamic = list[0];
		if (image == null)
			return '';

		var direct:String = normalizeUrl(stringField(image, ['_sUrl', 'url'], ''));
		if (direct.length > 0)
			return direct;

		var base:String = stringField(image, ['_sBaseUrl', 'base'], '');
		var file:String = stringField(image, ['_sFile', '_sFile220', '_sFile100', 'file'], '');
		if (base.length == 0 || file.length == 0)
			return '';

		if (file.startsWith('http://') || file.startsWith('https://'))
			return file;

		if (base.endsWith('/'))
			base = base.substr(0, base.length - 1);
		if (file.startsWith('/'))
			file = file.substr(1);
		return base + '/' + file;
	}

	static function normalizeUrl(url:String):String
	{
		if (url == null)
			return '';
		url = StringTools.trim(url);
		if (url.length == 0)
			return '';
		if (url.startsWith('//'))
			return 'https:' + url;
		if (url.startsWith('/'))
			return 'https://gamebanana.com' + url;
		return url;
	}

	static function stringField(data:Dynamic, fields:Array<String>, defaultValue:String):String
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

	static function intField(data:Dynamic, fields:Array<String>):Int
	{
		if (data == null)
			return 0;
		for (field in fields)
		{
			var value:Dynamic = Reflect.field(data, field);
			if (value == null)
				continue;
			if (Std.isOfType(value, Int))
				return cast value;
			var parsed:Null<Int> = Std.parseInt(Std.string(value));
			if (parsed != null)
				return parsed;
		}
		return 0;
	}

	public static function formatSize(bytes:Int):String
	{
		if (bytes <= 0)
			return '? MB';
		var mb:Float = bytes / (1024 * 1024);
		if (mb < 1)
			return Std.string(Math.round(bytes / 1024)) + ' KB';
		return CoolUtil.floorDecimal(mb, 1) + ' MB';
	}
}
