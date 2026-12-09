package backend;

import lime.utils.Assets;
import openfl.utils.Assets as OpenFlAssets;
import haxe.Json;

import core.UniversalModLoader;
import core.VirtualModMounter;

typedef WeekFile =
{
	// JSON variables
	var songs:Array<Dynamic>;
	var weekCharacters:Array<String>;
	var weekBackground:String;
	var weekBefore:String;
	var storyName:String;
	var weekName:String;
	var freeplayColor:Array<Int>;
	var startUnlocked:Bool;
	var hiddenUntilUnlocked:Bool;
	var hideStoryMode:Bool;
	var hideFreeplay:Bool;
	var difficulties:String;
}

class WeekData {
	public static var weeksLoaded:Map<String, WeekData> = new Map<String, WeekData>();
	public static var weeksList:Array<String> = [];
	public var folder:String = '';
	
	// JSON variables
	public var songs:Array<Dynamic>;
	public var weekCharacters:Array<String>;
	public var weekBackground:String;
	public var weekBefore:String;
	public var storyName:String;
	public var weekName:String;
	public var freeplayColor:Array<Int>;
	public var startUnlocked:Bool;
	public var hiddenUntilUnlocked:Bool;
	public var hideStoryMode:Bool;
	public var hideFreeplay:Bool;
	public var difficulties:String;

	public var fileName:String;

	public static function createWeekFile():WeekFile {
		var weekFile:WeekFile = {
			songs: [["Bopeebo", "dad", [146, 113, 253]], ["Fresh", "dad", [146, 113, 253]], ["Dad Battle", "dad", [146, 113, 253]]],
			weekCharacters: ['dad', 'bf', 'gf'],
			weekBackground: 'stage',
			weekBefore: 'tutorial',
			storyName: 'Your New Week',
			weekName: 'Custom Week',
			freeplayColor: [146, 113, 253],
			startUnlocked: true,
			hiddenUntilUnlocked: false,
			hideStoryMode: false,
			hideFreeplay: false,
			difficulties: ''
		};
		return weekFile;
	}

	// HELP: Is there any way to convert a WeekFile to WeekData without having to put all variables there manually? I'm kind of a noob in haxe lmao
	public function new(weekFile:WeekFile, fileName:String) {
		// here ya go - MiguelItsOut
		for (field in Reflect.fields(weekFile))
			if(Reflect.fields(this).contains(field)) // Reflect.hasField() won't fucking work :/
				Reflect.setProperty(this, field, Reflect.getProperty(weekFile, field));

		this.fileName = fileName;
	}

	public static function reloadWeekFiles(isStoryMode:Null<Bool> = false)
	{
		weeksList = [];
		weeksLoaded.clear();
		#if MODS_ALLOWED
		var directories:Array<String> = [Paths.mods(), Paths.getSharedPath()];
		var originalLength:Int = directories.length;

		for (mod in Mods.parseList().enabled)
			directories.push(Paths.mods(mod + '/'));
		#else
		var directories:Array<String> = [Paths.getSharedPath()];
		var originalLength:Int = directories.length;
		#end

		var sexList:Array<String> = CoolUtil.coolTextFile(Paths.getSharedPath('weeks/weekList.txt'));
		for (i in 0...sexList.length) {
			for (j in 0...directories.length) {
				var fileToCheck:String = directories[j] + 'weeks/' + sexList[i] + '.json';
				if(!weeksLoaded.exists(sexList[i])) {
					var week:WeekFile = getWeekFile(fileToCheck);
					if(week != null) {
						var weekFile:WeekData = new WeekData(week, sexList[i]);

						#if MODS_ALLOWED
						if(j >= originalLength) {
							weekFile.folder = directories[j].substring(Paths.mods().length, directories[j].length-1);
						}
						#end

						if(weekFile != null && (isStoryMode == null || (isStoryMode && !weekFile.hideStoryMode) || (!isStoryMode && !weekFile.hideFreeplay))) {
							weeksLoaded.set(sexList[i], weekFile);
							weeksList.push(sexList[i]);
						}
					}
				}
			}
		}

		#if MODS_ALLOWED
		for (i in 0...directories.length) {
			var directory:String = directories[i] + 'weeks/';
			if(FileSystem.exists(directory)) {
				var listOfWeeks:Array<String> = CoolUtil.coolTextFile(directory + 'weekList.txt');
				for (daWeek in listOfWeeks)
				{
					var path:String = directory + daWeek + '.json';
					if(FileSystem.exists(path))
					{
						addWeek(daWeek, path, directories[i], i, originalLength);
					}
				}

				for (file in FileSystem.readDirectory(directory))
				{
					var path = haxe.io.Path.join([directory, file]);
					if (!FileSystem.isDirectory(path) && (file.endsWith('.json') || file.endsWith('.xml')))
					{
						addWeek(file.substr(0, file.lastIndexOf('.')), path, directories[i], i, originalLength);
					}
				}
			}
		}

		// Weeks coming from streamed / virtual mods.
		for (id in UniversalModLoader.getAllIds())
		{
			for (weekName in UniversalModLoader.listWeeks(id))
			{
				if (weeksLoaded.exists(weekName))
					continue;
				var path:String = UniversalModLoader.resolveModFile('weeks/$weekName.json', id);
				if (path == null)
					path = UniversalModLoader.resolveModFile('weeks/$weekName.xml', id);
				if (path == null)
					path = UniversalModLoader.resolveModFile('data/weeks/$weekName.json', id);
				if (path == null)
					continue;

				var week:WeekFile = getWeekFile(path);
				if (week == null)
					continue;
				var weekFile:WeekData = new WeekData(week, weekName);
				weekFile.folder = id;
				if (isStoryMode == null || (isStoryMode && !weekFile.hideStoryMode) || (!isStoryMode && !weekFile.hideFreeplay))
				{
					weeksLoaded.set(weekName, weekFile);
					weeksList.push(weekName);
				}
			}
		}
		#end

		addSyntheticModWeeks(isStoryMode);
	}

	/**
	 * Standalone songs (no week JSON/XML) still need a Story Mode entry.
	 * Every enabled universal mod with songs not already covered by one of its
	 * own weeks gets a generated "mod week".
	 */
	static function addSyntheticModWeeks(isStoryMode:Null<Bool>):Void
	{
		for (id in UniversalModLoader.getEnabledIds())
		{
			var mod = UniversalModLoader.getMod(id);
			if (mod == null || mod.songs == null || mod.songs.length == 0)
				continue;

			var missing:Array<String> = [];
			for (song in mod.songs)
			{
				if (song == null || song.length == 0)
					continue;
				if (!songInModWeek(song, id))
					missing.push(song);
			}
			if (missing.length == 0)
				continue;

			var weekKey:String = 'mod_' + VirtualModMounter.sanitizeId(id);
			if (weeksLoaded.exists(weekKey))
				continue;

			var rgb:Array<Int> = colorToRgb(core.EngineDetector.color(mod.engine));
			var weekSongs:Array<Dynamic> = [];
			for (song in missing)
				weekSongs.push([song, 'dad', rgb]);

			var niceName:String = mod.name != null && mod.name.length > 0 ? mod.name : id;
			var weekFile:WeekFile =
			{
				songs: weekSongs,
				weekCharacters: ['dad', 'bf', 'gf'],
				weekBackground: 'stage',
				weekBefore: '',
				storyName: niceName,
				weekName: niceName,
				freeplayColor: rgb,
				startUnlocked: true,
				hiddenUntilUnlocked: false,
				hideStoryMode: false,
				hideFreeplay: false,
				difficulties: ''
			};

			var week:WeekData = new WeekData(weekFile, weekKey);
			week.folder = id;
			if (isStoryMode == null || (isStoryMode && !week.hideStoryMode) || (!isStoryMode && !week.hideFreeplay))
			{
				weeksLoaded.set(weekKey, week);
				weeksList.push(weekKey);
			}
		}
	}

	static function songInModWeek(song:String, modId:String):Bool
	{
		var lower:String = song.toLowerCase();
		for (weekName in weeksList)
		{
			var week:WeekData = weeksLoaded.get(weekName);
			if (week == null || week.folder != modId || week.songs == null)
				continue;
			for (entry in week.songs)
			{
				if (entry != null && Std.string(entry[0]).toLowerCase() == lower)
					return true;
			}
		}
		return false;
	}

	static function colorToRgb(color:Int):Array<Int>
	{
		return [(color >> 16) & 0xFF, (color >> 8) & 0xFF, color & 0xFF];
	}

	private static function addWeek(weekToCheck:String, path:String, directory:String, i:Int, originalLength:Int)
	{
		if(!weeksLoaded.exists(weekToCheck))
		{
			var week:WeekFile = getWeekFile(path);
			if(week != null)
			{
				var weekFile:WeekData = new WeekData(week, weekToCheck);
				if(i >= originalLength)
				{
					#if MODS_ALLOWED
					weekFile.folder = directory.substring(Paths.mods().length, directory.length-1);
					#end
				}
				if((PlayState.isStoryMode && !weekFile.hideStoryMode) || (!PlayState.isStoryMode && !weekFile.hideFreeplay))
				{
					weeksLoaded.set(weekToCheck, weekFile);
					weeksList.push(weekToCheck);
				}
			}
		}
	}

	private static function getWeekFile(path:String):WeekFile {
		var rawJson:String = Paths.readTextFile(path);
		#if !MODS_ALLOWED
		if(rawJson == null && OpenFlAssets.exists(path)) {
			rawJson = Assets.getText(path);
		}
		#else
		if(OpenFlAssets.exists(path)) {
			rawJson = Assets.getText(path);
		}
		#end

		if(rawJson != null && rawJson.length > 0) {
			if (path != null && path.toLowerCase().endsWith('.xml'))
			{
				var fallback:String = haxe.io.Path.withoutExtension(haxe.io.Path.withoutDirectory(path));
				return parseWeekXml(rawJson, fallback);
			}
			return cast tjson.TJSON.parse(rawJson);
		}
		return null;
	}

	/**
	 * Codename Engine stores weeks as XML on some versions. The parser accepts
	 * both attribute (`<song name="Bopeebo" character="dad"/>`) and child
	 * (`<song><name>Bopeebo</name></song>`) forms.
	 */
	static function parseWeekXml(raw:String, fallbackName:String):WeekFile
	{
		if (raw == null || raw.indexOf('<') < 0)
			return null;

		var weekTag:String = '';
		var weekAttrRegex:EReg = new EReg('<week\\b([^>]*)>', 'i');
		if (weekAttrRegex.match(raw))
			weekTag = weekAttrRegex.matched(1);

		var songs:Array<Dynamic> = [];
		var songRegex:EReg = new EReg('<song\\b([^>]*?)(?:/>|>([\\s\\S]*?)<\\/song\\s*>)', 'gi');
		while (songRegex.match(raw))
		{
			var attrs:String = songRegex.matched(1);
			var body:String = null;
			try body = songRegex.matched(2) catch (e:Dynamic) {}

			var songName:String = xmlAttr(attrs, ['name', 'song', 'id', 'title']);
			if (songName == null)
				songName = xmlChild(body, ['name', 'song', 'id', 'title']);
			if (songName == null || songName.length == 0)
				continue;

			var character:String = xmlAttr(attrs, ['character', 'char', 'icon']);
			if (character == null)
				character = xmlChild(body, ['character', 'char', 'icon']);
			if (character == null || character.length == 0)
				character = 'dad';

			var colorText:String = xmlAttr(attrs, ['color', 'freeplayColor']);
			if (colorText == null)
				colorText = xmlChild(body, ['color', 'freeplayColor']);
			songs.push([songName, character, parseXmlColor(colorText, [146, 113, 253])]);
		}

		if (songs.length == 0)
			return null;

		var title:String = xmlAttr(weekTag, ['weekName', 'storyName', 'name', 'title']);
		if (title == null)
			title = xmlChild(raw, ['weekName', 'storyName', 'name', 'title']);
		if (title == null || title.length == 0)
			title = fallbackName != null && fallbackName.length > 0 ? fallbackName : 'Codename Week';

		var background:String = xmlAttr(weekTag, ['weekBackground', 'background', 'stage']);
		if (background == null)
			background = xmlChild(raw, ['weekBackground', 'background', 'stage']);
		if (background == null || background.length == 0)
			background = 'stage';

		var before:String = xmlAttr(weekTag, ['weekBefore', 'week_before', 'before']);
		if (before == null)
			before = xmlChild(raw, ['weekBefore', 'week_before', 'before']);
		if (before == null)
			before = '';

		var charactersText:String = xmlAttr(weekTag, ['weekCharacters', 'characters']);
		if (charactersText == null)
			charactersText = xmlChild(raw, ['weekCharacters', 'characters']);
		var weekCharacters:Array<String> = ['dad', 'bf', 'gf'];
		if (charactersText != null && charactersText.length > 0)
		{
			var parsed:Array<String> = [];
			for (part in charactersText.split(','))
			{
				var value:String = StringTools.trim(part);
				if (value.length > 0)
					parsed.push(value);
			}
			if (parsed.length > 0)
				weekCharacters = parsed;
		}
		else
		{
			weekCharacters = [Std.string(songs[0][1]), 'bf', 'gf'];
		}

		var colorText:String = xmlAttr(weekTag, ['freeplayColor', 'color']);
		if (colorText == null)
			colorText = xmlChild(raw, ['freeplayColor', 'color']);
		var color:Array<Int> = parseXmlColor(colorText, [146, 113, 253]);

		var startUnlocked:Bool = xmlBool(weekTag, raw, ['startUnlocked', 'start_unlocked'], true);
		var hideStory:Bool = xmlBool(weekTag, raw, ['hideStoryMode', 'hide_story'], false);
		var hideFreeplay:Bool = xmlBool(weekTag, raw, ['hideFreeplay', 'hide_freeplay'], false);

		var weekFile:WeekFile =
		{
			songs: songs,
			weekCharacters: weekCharacters,
			weekBackground: background,
			weekBefore: before,
			storyName: title,
			weekName: title,
			freeplayColor: color,
			startUnlocked: startUnlocked,
			hiddenUntilUnlocked: false,
			hideStoryMode: hideStory,
			hideFreeplay: hideFreeplay,
			difficulties: ''
		};
		return weekFile;
	}

	static function xmlAttr(tag:String, names:Array<String>):String
	{
		if (tag == null)
			return null;
		for (name in names)
		{
			var regex:EReg = new EReg('\\b' + name + '\\s*=\\s*["\\\']([^"\\\']*)["\\\']', 'i');
			if (regex.match(tag))
				return decodeXml(regex.matched(1)).trim();
		}
		return null;
	}

	static function xmlChild(body:String, names:Array<String>):String
	{
		if (body == null)
			return null;
		for (name in names)
		{
			var regex:EReg = new EReg('<' + name + '\\b[^>]*>([\\s\\S]*?)<\\/' + name + '\\s*>', 'i');
			if (regex.match(body))
			{
				var text:String = new EReg('<[^>]+>', 'g').replace(regex.matched(1), '');
				return decodeXml(text).trim();
			}
		}
		return null;
	}

	static function xmlBool(tag:String, raw:String, names:Array<String>, fallback:Bool):Bool
	{
		var value:String = xmlAttr(tag, names);
		if (value == null)
			value = xmlChild(raw, names);
		if (value == null)
			return fallback;
		var lower:String = value.toLowerCase();
		return lower == 'true' || lower == '1' || lower == 'yes';
	}

	static function parseXmlColor(value:String, fallback:Array<Int>):Array<Int>
	{
		if (value == null)
			return fallback;
		var text:String = StringTools.trim(value);
		if (text.startsWith('#'))
			text = text.substr(1);
		if (text.length == 6)
		{
			var r:Null<Int> = Std.parseInt('0x' + text.substr(0, 2));
			var g:Null<Int> = Std.parseInt('0x' + text.substr(2, 2));
			var b:Null<Int> = Std.parseInt('0x' + text.substr(4, 2));
			if (r != null && g != null && b != null)
				return [r, g, b];
		}
		var parts:Array<String> = text.split(',');
		if (parts.length >= 3)
		{
			var r:Null<Int> = Std.parseInt(StringTools.trim(parts[0]));
			var g:Null<Int> = Std.parseInt(StringTools.trim(parts[1]));
			var b:Null<Int> = Std.parseInt(StringTools.trim(parts[2]));
			if (r != null && g != null && b != null)
				return [r, g, b];
		}
		return fallback;
	}

	static function decodeXml(value:String):String
	{
		if (value == null)
			return '';
		var text:String = value;
		text = StringTools.replace(text, '&amp;', '&');
		text = StringTools.replace(text, '&lt;', '<');
		text = StringTools.replace(text, '&gt;', '>');
		text = StringTools.replace(text, '&quot;', '"');
		text = StringTools.replace(text, '&apos;', "'");
		return text;
	}

	//   FUNCTIONS YOU WILL PROBABLY NEVER NEED TO USE

	//To use on PlayState.hx or Highscore stuff
	public static function getWeekFileName():String {
		return weeksList[PlayState.storyWeek];
	}

	//Used on LoadingState, nothing really too relevant
	public static function getCurrentWeek():WeekData {
		return weeksLoaded.get(weeksList[PlayState.storyWeek]);
	}

	public static function setDirectoryFromWeek(?data:WeekData = null) {
		Mods.currentModDirectory = '';
		if(data != null && data.folder != null && data.folder.length > 0) {
			Mods.currentModDirectory = data.folder;
		}
	}
}
