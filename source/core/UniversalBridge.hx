package core;

import core.UniversalTypes.UniversalEventRecord;

#if LUA_ALLOWED
import psychlua.FunkinLua;
#end
#if HSCRIPT_ALLOWED
import psychlua.HScript;
#end

typedef UniversalListener =
{
	var id:Int;
	var name:String;
	var callback:Dynamic;
	var origin:String;
	var scriptSide:Bool;
};

/**
 * Global event bus and cross-engine script bridge.
 *
 * Mods written for different engines can exchange events and shared variables
 * during the same song: Psych Lua scripts, HScript scripts, V-Slice style
 * events and native Haxe code all go through this bus.
 */
class UniversalBridge
{
	public static var listeners:Array<UniversalListener> = [];
	public static var sharedVars:Map<String, Dynamic> = new Map<String, Dynamic>();
	public static var history:Array<UniversalEventRecord> = [];
	public static var verbose:Bool = false;
	public static var dispatchDepth:Int = 0;

	static var nextListenerId:Int = 0;
	static var luaShimInstalled:Map<String, Bool> = new Map<String, Bool>();
	static var suppressNotify:Int = 0;

	static inline var HISTORY_LIMIT:Int = 200;

	static var LUA_SHIM:String = '
universalListeners = universalListeners or {}
function onUniversalEvent(name, func)
	if type(name) ~= "string" or type(func) ~= "function" then return false end
	universalListeners[name] = universalListeners[name] or {}
	table.insert(universalListeners[name], func)
	return true
end
function __universalDispatch(name, v1, v2)
	local result = nil
	local list = universalListeners[name]
	if list then
		for i = 1, #list do
			local value = list[i](v1, v2)
			if value ~= nil then result = value end
		end
	end
	local wildcard = universalListeners["*"]
	if wildcard then
		for i = 1, #wildcard do
			local value = wildcard[i](name, v1, v2)
			if value ~= nil then result = value end
		end
	end
	return result
end
function universalLog(text) debugPrint(tostring(text)) end
';

	public static function reset():Void
	{
		listeners = [];
		sharedVars = new Map<String, Dynamic>();
		history = [];
		luaShimInstalled = new Map<String, Bool>();
		nextListenerId = 0;
		dispatchDepth = 0;
		suppressNotify = 0;
	}

	public static function getActiveEngine():String
	{
		var mod:UniversalTypes.UniversalMod = UniversalModLoader.getMod(Mods.currentModDirectory);
		return mod == null ? EngineDetector.PSYCH_07 : mod.engine;
	}

	public static function getEngineOfMod(modId:String):String
	{
		var mod:UniversalTypes.UniversalMod = UniversalModLoader.getMod(modId);
		return mod == null ? EngineDetector.UNKNOWN : mod.engine;
	}

	/**
	 * Broadcasts an event to every listener (Lua, HScript, Haxe) and forwards it
	 * to the running song when the target engine can handle it.
	 */
	public static function emitUniversalEvent(name:String, ?value1:Dynamic = '', ?value2:Dynamic = '', ?origin:String = 'script'):Bool
	{
		if (name == null || name.length == 0)
			return false;
		if (dispatchDepth > 8)
		{
			if (verbose)
				trace('UniversalBridge: recursion limit reached for "$name"');
			return false;
		}

		var v1:String = value1 == null ? '' : Std.string(value1);
		var v2:String = value2 == null ? '' : Std.string(value2);

		dispatchDepth++;
		dispatch(name, v1, v2, origin);

		// Also broadcast the cross-engine alias so scripts written for the other
		// engine can react to the same beat.
		var alias:String = translateToVSlice(name);
		if (alias != name)
			dispatch(alias, v1, v2, origin);

		var psychName:String = translateToPsych(name);
		if (psychName != null && PlayState.instance != null)
		{
			suppressNotify++;
			try
			{
				PlayState.instance.triggerEvent(psychName, v1, v2, Conductor.songPosition);
			}
			catch (e:Dynamic)
			{
				trace('UniversalBridge: triggerEvent($psychName) failed: $e');
			}
			suppressNotify--;
		}

		dispatchDepth--;
		return true;
	}

	/**
	 * Called by `PlayState.triggerEvent` so maps events written for any engine
	 * are visible to universal listeners without re-triggering the game event.
	 */
	public static function notifyGameEvent(name:String, ?value1:String = '', ?value2:String = ''):Void
	{
		if (name == null || name.length == 0 || suppressNotify > 0)
			return;
		if (dispatchDepth > 8)
			return;

		var v1:String = value1 == null ? '' : value1;
		var v2:String = value2 == null ? '' : value2;

		dispatchDepth++;
		dispatch(name, v1, v2, 'game');
		var alias:String = translateToVSlice(name);
		if (alias != name)
			dispatch(alias, v1, v2, 'game');
		dispatchDepth--;
	}

	static function dispatch(name:String, value1:String, value2:String, origin:String):Void
	{
		history.push({name: name, value1: value1, value2: value2, origin: origin, timestamp: Conductor.songPosition});
		while (history.length > HISTORY_LIMIT)
			history.shift();

		if (verbose)
			trace('UniversalBridge [$origin] $name ($value1, $value2)');

		// Haxe / HScript callbacks registered through onUniversalEvent.
		var snapshot:Array<UniversalListener> = listeners.copy();
		for (listener in snapshot)
		{
			if (listener == null || listener.scriptSide)
				continue;
			if (listener.name != '*' && listener.name != name)
				continue;
			invoke(listener.callback, [value1, value2, name]);
		}

		// Lua scripts own their listener table inside the Lua state.
		#if LUA_ALLOWED
		if (PlayState.instance != null)
		{
			var luaList:Array<FunkinLua> = PlayState.instance.luaArray.copy();
			for (script in luaList)
			{
				if (script == null || script.closed || script.lua == null)
					continue;
				try
				{
					script.call('__universalDispatch', [name, value1, value2]);
				}
				catch (e:Dynamic)
				{
					trace('UniversalBridge: Lua dispatch failed on ${script.scriptName}: $e');
				}
			}
		}
		#end

		// HScript scripts receive the same dispatch entry point.
		#if HSCRIPT_ALLOWED
		if (PlayState.instance != null)
		{
			var scriptList:Array<HScript> = PlayState.instance.hscriptArray.copy();
			for (script in scriptList)
			{
				if (script == null)
					continue;
				try
				{
					if (script.exists('__universalDispatch'))
						script.call('__universalDispatch', [name, value1, value2]);
				}
				catch (e:Dynamic)
				{
					trace('UniversalBridge: HScript dispatch failed on ${script.origin}: $e');
				}
			}
		}
		#end
	}

	public static function onUniversalEvent(name:String, callback:Dynamic, ?origin:String = 'haxe', ?scriptSide:Bool = false):Int
	{
		if (name == null || callback == null)
			return -1;
		var id:Int = nextListenerId++;
		listeners.push({id: id, name: name, callback: callback, origin: origin, scriptSide: scriptSide});
		return id;
	}

	public static function offUniversalEvent(id:Int):Bool
	{
		for (i in 0...listeners.length)
		{
			if (listeners[i].id == id)
			{
				listeners.splice(i, 1);
				return true;
			}
		}
		return false;
	}

	public static function clearListeners(?origin:String = null):Void
	{
		if (origin == null)
		{
			listeners = [];
			return;
		}
		var kept:Array<UniversalListener> = [];
		for (listener in listeners)
			if (listener.origin != origin)
				kept.push(listener);
		listeners = kept;
		#if LUA_ALLOWED
		for (key in luaShimInstalled.keys())
			if (key.indexOf(origin) == 0)
				luaShimInstalled.remove(key);
		#end
	}

	public static function callOriginListeners(origin:String, name:String, value1:String, value2:String):Dynamic
	{
		var result:Dynamic = null;
		for (listener in listeners)
		{
			if (listener.origin != origin)
				continue;
			if (listener.name != '*' && listener.name != name)
				continue;
			var value:Dynamic = invoke(listener.callback, [value1, value2, name]);
			if (value != null)
				result = value;
		}
		return result;
	}

	public static function setSharedVar(name:String, value:Dynamic):Bool
	{
		if (name == null || name.length == 0)
			return false;
		sharedVars.set(name, value);
		if (verbose)
			trace('UniversalBridge: shared "$name" = $value');
		return true;
	}

	public static function getSharedVar(name:String, ?defaultValue:Dynamic = null):Dynamic
	{
		if (name == null)
			return defaultValue;
		return sharedVars.exists(name) ? sharedVars.get(name) : defaultValue;
	}

	public static function hasSharedVar(name:String):Bool
	{
		return name != null && sharedVars.exists(name);
	}

	public static function removeSharedVar(name:String):Bool
	{
		if (name == null || !sharedVars.exists(name))
			return false;
		sharedVars.remove(name);
		return true;
	}

	public static function getSharedVarNames():Array<String>
	{
		var result:Array<String> = [];
		for (key in sharedVars.keys())
			result.push(key);
		result.sort(Reflect.compare);
		return result;
	}

	public static function getHistory(?limit:Int = 20):Array<UniversalEventRecord>
	{
		var result:Array<UniversalEventRecord> = [];
		var start:Int = history.length - limit;
		if (start < 0)
			start = 0;
		for (i in start...history.length)
			result.push(history[i]);
		return result;
	}

	/**
	 * Installs the universal API into a Psych Lua script.
	 */
	public static function attachLua(script:Dynamic):Void
	{
		#if LUA_ALLOWED
		var lua:FunkinLua = cast script;
		if (lua == null || lua.lua == null)
			return;

		var key:String = lua.scriptName == null ? 'lua' : lua.scriptName;
		if (luaShimInstalled.exists(key))
			return;
		luaShimInstalled.set(key, true);

		var origin:String = lua.modFolder == null ? key : lua.modFolder;

		lua.addLocalCallback('emitUniversalEvent', function(name:String, ?value1:Dynamic = '', ?value2:Dynamic = ''):Bool
		{
			return emitUniversalEvent(name, value1, value2, origin);
		});
		lua.addLocalCallback('setSharedVar', function(name:String, value:Dynamic):Bool return setSharedVar(name, value));
		lua.addLocalCallback('getSharedVar', function(name:String, ?defaultValue:Dynamic = null):Dynamic return getSharedVar(name, defaultValue));
		lua.addLocalCallback('hasSharedVar', function(name:String):Bool return hasSharedVar(name));
		lua.addLocalCallback('removeSharedVar', function(name:String):Bool return removeSharedVar(name));
		lua.addLocalCallback('getSharedVarNames', function():Array<String> return getSharedVarNames());
		lua.addLocalCallback('universalEngine', function():String return getActiveEngine());
		lua.addLocalCallback('getModEngine', function(modId:String):String return getEngineOfMod(modId));
		lua.addLocalCallback('universalLog', function(text:Dynamic):Void trace('[Universal] ' + Std.string(text)));
		lua.addLocalCallback('getEngineName', function():String return EngineDetector.label(getActiveEngine()));
		lua.addLocalCallback('onUniversalEventHaxe', function(name:String, callback:Dynamic):Int
		{
			return onUniversalEvent(name, callback, origin);
		});
		lua.addLocalCallback('clearUniversalEvents', function():Void clearListeners(origin));
		lua.addLocalCallback('getUniversalMods', function():Array<String> return UniversalModLoader.getEnabledIds());

		try
		{
			LuaL.dostring(lua.lua, LUA_SHIM);
		}
		catch (e:Dynamic)
		{
			trace('UniversalBridge: unable to install the Lua shim: $e');
		}
		#end
	}

	/**
	 * Installs the universal API (plus a set of Psych compatible helpers) into
	 * an HScript script.
	 */
	public static function attachHScript(script:Dynamic):Void
	{
		#if HSCRIPT_ALLOWED
		var hs:HScript = cast script;
		if (hs == null)
			return;

		var origin:String = hs.origin == null ? 'hscript' : hs.origin;

		hs.set('emitUniversalEvent', function(name:String, ?value1:Dynamic = '', ?value2:Dynamic = ''):Bool
		{
			return emitUniversalEvent(name, value1, value2, origin);
		});
		hs.set('onUniversalEvent', function(name:String, callback:Dynamic):Int
		{
			return onUniversalEvent(name, callback, origin, true);
		});
		hs.set('offUniversalEvent', function(id:Int):Bool return offUniversalEvent(id));
		hs.set('clearUniversalEvents', function():Void clearListeners(origin));
		hs.set('setSharedVar', function(name:String, value:Dynamic):Bool return setSharedVar(name, value));
		hs.set('getSharedVar', function(name:String, ?defaultValue:Dynamic = null):Dynamic return getSharedVar(name, defaultValue));
		hs.set('hasSharedVar', function(name:String):Bool return hasSharedVar(name));
		hs.set('removeSharedVar', function(name:String):Bool return removeSharedVar(name));
		hs.set('universalEngine', function():String return getActiveEngine());
		hs.set('getModEngine', function(modId:String):String return getEngineOfMod(modId));
		hs.set('universalLog', function(text:Dynamic):Void trace('[Universal] ' + Std.string(text)));
		hs.set('__universalDispatch', function(name:String, ?value1:Dynamic = '', ?value2:Dynamic = ''):Dynamic
		{
			return callOriginListeners(origin, name, value1 == null ? '' : Std.string(value1), value2 == null ? '' : Std.string(value2));
		});

		installEngineAliases(hs);
		#end
	}

	/**
	 * Makes the most used Psych Lua functions available to HScript scripts and
	 * vice versa, so mods written for different engines can call each other.
	 */
	static function installEngineAliases(hs:Dynamic):Void
	{
		#if HSCRIPT_ALLOWED
		var script:HScript = cast hs;

		script.set('playSound', function(path:String, ?volume:Float = 1):Void
		{
			FlxG.sound.play(Paths.sound(path), volume);
		});
		script.set('playMusic', function(path:String, ?volume:Float = 1, ?loop:Bool = true):Void
		{
			FlxG.sound.playMusic(Paths.music(path), volume, loop);
		});
		script.set('cameraShake', function(camera:String, intensity:Float, duration:Float):Void
		{
			var cam:FlxCamera = camera == 'hud' ? PlayState.instance.camHUD : PlayState.instance.camGame;
			if (cam != null)
				cam.shake(intensity, duration);
		});
		script.set('cameraFlash', function(camera:String, color:String, duration:Float, ?forced:Bool = true):Void
		{
			var cam:FlxCamera = camera == 'hud' ? PlayState.instance.camHUD : PlayState.instance.camGame;
			if (cam != null)
				cam.flash(FlxColor.fromString(color), duration, null, forced);
		});
		script.set('setHealth', function(value:Float):Void
		{
			if (PlayState.instance != null)
				PlayState.instance.health = value;
		});
		script.set('addHealth', function(value:Float):Void
		{
			if (PlayState.instance != null)
				PlayState.instance.health += value;
		});
		script.set('getHealth', function():Float return PlayState.instance == null ? 0 : PlayState.instance.health);
		script.set('setScore', function(value:Int):Void
		{
			if (PlayState.instance != null)
				PlayState.instance.songScore = value;
		});
		script.set('getSongPosition', function():Float return Conductor.songPosition);
		script.set('getProperty', function(variable:String):Dynamic
		{
			if (PlayState.instance == null)
				return null;
			var split:Array<String> = variable.split('.');
			var target:Dynamic = PlayState.instance;
			for (i in 0...split.length - 1)
				target = Reflect.getProperty(target, split[i]);
			return Reflect.getProperty(target, split[split.length - 1]);
		});
		script.set('setProperty', function(variable:String, value:Dynamic):Void
		{
			if (PlayState.instance == null)
				return;
			var split:Array<String> = variable.split('.');
			var target:Dynamic = PlayState.instance;
			for (i in 0...split.length - 1)
				target = Reflect.getProperty(target, split[i]);
			Reflect.setProperty(target, split[split.length - 1], value);
		});
		script.set('triggerEvent', function(name:String, ?value1:String = '', ?value2:String = ''):Void
		{
			if (PlayState.instance != null)
				PlayState.instance.triggerEvent(name, value1, value2, Conductor.songPosition);
		});
		script.set('addCharacterToList', function(name:String, type:Int):Void
		{
			if (PlayState.instance != null)
				PlayState.instance.addCharacterToList(name, type);
		});
		script.set('debugPrint', function(text:Dynamic, ?color:Int = 0xFFFFFFFF):Void
		{
			if (PlayState.instance != null)
				PlayState.instance.addTextToDebug(Std.string(text), color);
		});
		script.set('getUniversalMods', function():Array<String> return UniversalModLoader.getEnabledIds());
		script.set('getModSongs', function(?modId:String = null):Array<String> return UniversalModLoader.listSongs(modId));
		script.set('getModWeeks', function(?modId:String = null):Array<String> return UniversalModLoader.listWeeks(modId));
		#end
	}

	/**
	 * Converts a V-Slice / P-Slice / Codename event name into the Psych name.
	 * Returns `null` when the event has no Psych equivalent.
	 */
	public static function translateToPsych(name:String):String
	{
		if (name == null)
			return null;
		return switch (name)
		{
			case 'Focus Camera': 'Camera Follow Pos';
			case 'Zoom Camera' | 'Camera Zoom': 'Add Camera Zoom';
			case 'Play Animation': 'Play Animation';
			case 'Change Character': 'Change Character';
			case 'Hey!' | 'Hey': 'Hey!';
			case 'Play Sound': 'Play Sound';
			case 'Change Scroll Speed': 'Change Scroll Speed';
			case 'Screen Shake': 'Screen Shake';
			case 'Set Camera Bop': null;
			case 'Play Video': null;
			case 'Kill Henchmen': null;
			default: name;
		};
	}

	public static function translateToVSlice(name:String):String
	{
		if (name == null)
			return name;
		return switch (name)
		{
			case 'Camera Follow Pos': 'Focus Camera';
			case 'Add Camera Zoom': 'Zoom Camera';
			case 'Change Character': 'Change Character';
			case 'Play Animation': 'Play Animation';
			case 'Hey!': 'Hey!';
			case 'Play Sound': 'Play Sound';
			case 'Change Scroll Speed': 'Change Scroll Speed';
			case 'Screen Shake': 'Screen Shake';
			default: name;
		};
	}

	static function invoke(callback:Dynamic, args:Array<Dynamic>):Dynamic
	{
		if (callback == null)
			return null;
		try
		{
			return Reflect.callMethod(null, callback, args);
		}
		catch (e:Dynamic) {}

		try
		{
			var fn:Dynamic = callback;
			return Reflect.callMethod(fn, null, args);
		}
		catch (e:Dynamic) {}

		try
		{
			var fn:Dynamic = callback;
			return fn(args[0], args[1]);
		}
		catch (e:Dynamic) {}

		return null;
	}

	/**
	 * Summarizes the current bridge state for the debug overlay.
	 */
	public static function describe():String
	{
		return 'engine=${EngineDetector.shortLabel(getActiveEngine())} listeners=${listeners.length} vars=${sharedVars.keys().hasNext() ? getSharedVarNames().length : 0} events=${history.length}';
	}
}
