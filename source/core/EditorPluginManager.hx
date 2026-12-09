package core;

import haxe.Json;
import haxe.io.Path;
#if sys
import sys.io.File;
import sys.FileSystem;
#end

typedef EditorPlugin =
{
	var id:String;
	var name:String;
	var description:String;
	var author:String;
	var version:String;
	var script:String;
	var folder:String;
	var enabled:Bool;
	var loaded:Bool;
	var error:String;
	var buttons:Array<Dynamic>;
	var effectPresets:Array<String>;
	var arrowPresets:Array<String>;
	var instance:Dynamic;
}

/**
 * No-code editor extensions for World Funky.
 *
 * Plugins live in `plugins/<name>/plugin.json` and may register custom editor
 * buttons, Effects Zone presets and Arrow Motion patterns through HScript or
 * Lua. Plugin packs mounted by `VirtualModMounter` are scanned as well. Every
 * plugin call is isolated by `SafeMode`, so a broken plugin can never crash an
 * editor.
 */
class EditorPluginManager
{
	public static var plugins:Array<EditorPlugin> = [];
	public static var lastError:String = null;
	static var initialized:Bool = false;

	// Used when the save file is not bound yet (early startup). Once the save
	// is available the map is copied across, so no plugin state is ever lost.
	static var memoryStates:Map<String, Bool> = new Map<String, Bool>();

	static function getStates():Map<String, Bool>
	{
		if (FlxG.save.data == null)
			return memoryStates;
		var states:Map<String, Bool> = FlxG.save.data.pluginStates;
		if (states == null)
		{
			states = new Map<String, Bool>();
			for (key => value in memoryStates)
				states.set(key, value);
			FlxG.save.data.pluginStates = states;
		}
		return states;
	}

	public static function init(?reload:Bool = false):Void
	{
		if (initialized && !reload)
			return;
		initialized = true;
		plugins = [];
		lastError = null;

		getStates();

		#if sys
		if (FileSystem.exists('plugins'))
		{
			for (entry in FileSystem.readDirectory('plugins'))
			{
				var folder:String = 'plugins/' + entry;
				if (FileSystem.isDirectory(folder))
					loadPlugin(folder, null);
			}
		}
		#end

		var mounts:Array<Dynamic> = VirtualModMounter.listMounts();
		if (mounts == null)
			return;
		for (mount in mounts)
		{
			if (mount == null)
				continue;
			var id:String = Reflect.hasField(mount, 'id') ? Std.string(Reflect.field(mount, 'id')) : '';
			if (id.indexOf('plugin') < 0)
				continue;
			var root:String = Reflect.hasField(mount, 'root') ? Std.string(Reflect.field(mount, 'root')) : null;
			if (root == null || root.length == 0)
				continue;
			loadPlugin(root, mount);
		}
	}

	static function loadPlugin(folder:String, mount:Dynamic):Void
	{
		var manifestText:String = readFile(folder, mount, 'plugin.json');
		if (manifestText == null)
			return;

		var manifest:Dynamic = null;
		try
		{
			manifest = Json.parse(manifestText);
		}
		catch (e:Dynamic)
		{
			lastError = 'Invalid plugin manifest in $folder: $e';
			return;
		}

		var id:String = strField(manifest, 'id', Path.withoutDirectory(folder));
		if (id.length == 0)
			id = Path.withoutDirectory(folder);

		var states:Map<String, Bool> = getStates();
		var plugin:EditorPlugin =
		{
			id: id,
			name: strField(manifest, 'name', id),
			description: strField(manifest, 'description', 'No description provided.'),
			author: strField(manifest, 'author', 'Unknown'),
			version: strField(manifest, 'version', '1.0.0'),
			script: strField(manifest, 'script', ''),
			folder: folder,
			enabled: states.exists(id) ? states.get(id) : strField(manifest, 'enabled', 'true') == 'true',
			loaded: false,
			error: '',
			buttons: parseArray(manifest, 'buttons'),
			effectPresets: parseStrings(manifest, 'effectPresets'),
			arrowPresets: parseStrings(manifest, 'arrowPresets'),
			instance: null
		};

		plugins.push(plugin);
		if (plugin.enabled)
			loadScript(plugin, mount);
	}

	static function strField(data:Dynamic, field:String, fallback:String):String
	{
		if (data == null || !Reflect.hasField(data, field))
			return fallback;
		var value:Dynamic = Reflect.field(data, field);
		return value == null ? fallback : Std.string(value);
	}

	static function parseArray(data:Dynamic, field:String):Array<Dynamic>
	{
		if (data == null || !Reflect.hasField(data, field))
			return [];
		var value:Dynamic = Reflect.field(data, field);
		return Std.isOfType(value, Array) ? value : [];
	}

	static function parseStrings(data:Dynamic, field:String):Array<String>
	{
		var result:Array<String> = [];
		for (item in parseArray(data, field))
			result.push(Std.string(item));
		return result;
	}

	static function readFile(folder:String, mount:Dynamic, file:String):String
	{
		if (mount != null && Reflect.hasField(mount, 'virtual') && Reflect.field(mount, 'virtual') == true)
		{
			var id:String = Reflect.hasField(mount, 'id') ? Std.string(Reflect.field(mount, 'id')) : Path.withoutDirectory(folder);
			return VirtualFileSystem.readText('mods/' + id + '/' + file);
		}

		#if sys
		try
		{
			var path:String = folder + '/' + file;
			if (FileSystem.exists(path))
				return File.getContent(path);
		}
		catch (e:Dynamic)
		{
			lastError = 'Could not read $folder/$file: $e';
		}
		#end
		return null;
	}

	static function loadScript(plugin:EditorPlugin, mount:Dynamic):Void
	{
		if (plugin.script.length == 0)
		{
			plugin.loaded = true;
			return;
		}

		var scriptPath:String = materializeScript(plugin, mount);
		if (scriptPath == null)
		{
			plugin.error = 'Plugin script was not found.';
			return;
		}

		var ext:String = Path.extension(scriptPath).toLowerCase();
		SafeMode.guard('Loading plugin ${plugin.name}', function()
		{
			#if HSCRIPT_ALLOWED
			if (ext == 'hx' || ext == 'hscript')
			{
				plugin.instance = new psychlua.HScript(null, scriptPath);
				plugin.loaded = true;
				return plugin.instance;
			}
			#end
			#if LUA_ALLOWED
			if (ext == 'lua')
			{
				plugin.instance = new psychlua.FunkinLua(scriptPath);
				plugin.loaded = true;
				return plugin.instance;
			}
			#end
			plugin.error = 'No script runtime is available for .$ext files.';
			return null;
		});
	}

	static function materializeScript(plugin:EditorPlugin, mount:Dynamic):String
	{
		var direct:String = plugin.folder + '/' + plugin.script;
		#if sys
		if (FileSystem.exists(direct))
			return direct;

		var text:String = readFile(plugin.folder, mount, plugin.script);
		if (text == null)
			return null;
		var targetFolder:String = VirtualModMounter.cacheFolder('_plugins/' + plugin.id);
		if (!FileSystem.exists(targetFolder))
		{
			FileSystem.createDirectory(VirtualModMounter.cacheRoot());
			FileSystem.createDirectory(targetFolder);
		}
		var target:String = targetFolder + '/' + Path.withoutDirectory(plugin.script);
		File.saveContent(target, text);
		return target;
		#else
		return direct;
		#end
	}

	public static function setEnabled(id:String, enabled:Bool):Void
	{
		for (plugin in plugins)
		{
			if (plugin.id != id)
				continue;
			plugin.enabled = enabled;
			var states:Map<String, Bool> = getStates();
			states.set(id, enabled);
			if (FlxG.save.data != null)
				FlxG.save.flush();
			if (enabled && !plugin.loaded)
				loadScript(plugin, null);
			return;
		}
	}

	public static function getButtons(?editor:String):Array<Dynamic>
	{
		var result:Array<Dynamic> = [];
		for (plugin in plugins)
		{
			if (!plugin.enabled || plugin.buttons == null)
				continue;
			for (button in plugin.buttons)
			{
				var target:String = strField(button, 'editor', 'any');
				if (editor != null && target != 'any' && target.toLowerCase() != editor.toLowerCase())
					continue;
				result.push(button);
			}
		}
		return result;
	}

	public static function getEffectPresets():Array<String>
	{
		var result:Array<String> = [];
		for (plugin in plugins)
			if (plugin.enabled && plugin.effectPresets != null)
				for (preset in plugin.effectPresets)
					if (preset != null && !result.contains(preset)) result.push(preset);
		return result;
	}

	public static function getArrowPresets():Array<String>
	{
		var result:Array<String> = [];
		for (plugin in plugins)
			if (plugin.enabled && plugin.arrowPresets != null)
				for (preset in plugin.arrowPresets)
					if (preset != null && !result.contains(preset)) result.push(preset);
		return result;
	}

	public static function runButton(id:String):Void
	{
		for (plugin in plugins)
		{
			if (!plugin.enabled || plugin.buttons == null)
				continue;
			for (button in plugin.buttons)
			{
				if (strField(button, 'id', '') != id)
					continue;
				invoke(plugin, strField(button, 'function', 'onButton'), [id]);
				return;
			}
		}
	}

	public static function triggerHook(editor:String, hook:String, args:Array<Dynamic> = null):Void
	{
		if (args == null)
			args = [];
		for (plugin in plugins)
			if (plugin.enabled)
				invoke(plugin, hook, args);
	}

	static function invoke(plugin:EditorPlugin, functionName:String, args:Array<Dynamic>):Dynamic
	{
		if (plugin.instance == null || functionName.length == 0)
			return null;
		return SafeMode.guard('Plugin ${plugin.name} (${functionName})', function()
		{
			var method:Dynamic = Reflect.field(plugin.instance, 'call');
			if (method == null)
				return null;
			return Reflect.callMethod(plugin.instance, method, [functionName, args]);
		});
	}
}
