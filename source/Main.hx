package;

#if android
import android.content.Context;
#end

import debug.FPSCounter;

import flixel.graphics.FlxGraphic;
import flixel.FlxGame;
import flixel.FlxState;
import haxe.io.Path;
import openfl.Assets;
import openfl.Lib;
import openfl.display.Sprite;
import openfl.events.Event;
import openfl.display.StageScaleMode;
import lime.app.Application;
import states.TitleState;

#if linux
import lime.graphics.Image;
#end

//crash handler stuff
#if CRASH_HANDLER
import openfl.events.UncaughtErrorEvent;
import haxe.CallStack;
import haxe.io.Path;
#end

#if linux
@:cppInclude('./external/gamemode_client.h')
@:cppFileCode('
	#define GAMEMODE_AUTO
')
#end

class Main extends Sprite
{
	static var initialStateClass:Class<FlxState> = TitleState;

	var game = {
		width: 1280, // WINDOW width
		height: 720, // WINDOW height
		initialState: initialStateClass, // initial game state
		zoom: -1.0, // game state bounds
		framerate: 60, // default framerate
		skipSplash: true, // if the default flixel splash screen should be skipped
		startFullscreen: false // if the game should start at fullscreen mode
	};

	public static var fpsVar:FPSCounter;

	// You can pretty much ignore everything from here on - your code should go in your states.

	public static function main():Void
	{
		Lib.current.addChild(new Main());
	}

	public function new()
	{
		super();

		// Credits to MAJigsaw77 (he's the og author for this code)
		#if android
		Sys.setCwd(Path.addTrailingSlash(Context.getExternalFilesDir()));
		#elseif ios
		Sys.setCwd(lime.system.System.applicationStorageDirectory);
		#end

		if (stage != null)
		{
			init();
		}
		else
		{
			addEventListener(Event.ADDED_TO_STAGE, init);
		}
	}

	private function init(?E:Event):Void
	{
		if (hasEventListener(Event.ADDED_TO_STAGE))
		{
			removeEventListener(Event.ADDED_TO_STAGE, init);
		}

		setupGame();
	}

	private function setupGame():Void
	{
		var stageWidth:Int = Lib.current.stage.stageWidth;
		var stageHeight:Int = Lib.current.stage.stageHeight;

		if (game.zoom == -1.0)
		{
			var ratioX:Float = stageWidth / game.width;
			var ratioY:Float = stageHeight / game.height;
			game.zoom = Math.min(ratioX, ratioY);
			game.width = Math.ceil(stageWidth / game.zoom);
			game.height = Math.ceil(stageHeight / game.zoom);
		}
	
		// Fresh downloads must never fail because a writable folder is missing.
		ensureRuntimeDirectories();

		// Preferences have to be ready BEFORE any core system or state reads
		// ClientPrefs.data. This is the startup null-reference fix.
		ClientPrefs.ensureLoaded();

		// Prepare the universal mod layer before any state touches Paths/Mods.
		core.VirtualModMounter.init();
		core.UniversalModLoader.init();
		core.SafeMode.init();
		core.PerformanceScaler.init();
		core.EditorPluginManager.init();
		Application.current.onExit.add(function(_:Int)
		{
			core.VirtualModMounter.shutdown();
		});

		#if sys
		// Native drag & drop: drop a .zip, .rar or .7z mod onto the window.
		Application.current.window.onDropFile.add(function(file:String)
		{
			handleDroppedArchive(file);
		});
		#end

		#if LUA_ALLOWED Lua.set_callbacks_function(cpp.Callable.fromStaticFunction(psychlua.CallbackHandler.call)); #end
		Controls.instance = new Controls();
		#if ACHIEVEMENTS_ALLOWED Achievements.load(); #end

		addChild(new FlxGame(game.width, game.height, game.initialState, #if (flixel < "5.0.0") game.zoom, #end game.framerate, game.framerate, game.skipSplash, game.startFullscreen));

		// FlxGame now exists; safe to apply the user's saved framerate.
		ClientPrefs.applyFramerate();

		#if !mobile
		fpsVar = new FPSCounter(10, 3, 0xFFFFFF);
		addChild(fpsVar);
		Lib.current.stage.align = "tl";
		Lib.current.stage.scaleMode = StageScaleMode.NO_SCALE;
		if(fpsVar != null) {
			fpsVar.visible = ClientPrefs.data.showFPS;
		}
		#end

		#if linux
		var icon = Image.fromFile("icon.png");
		Lib.current.stage.window.setIcon(icon);
		#end

		#if html5
		FlxG.autoPause = false;
		FlxG.mouse.visible = false;
		#end
		
		#if CRASH_HANDLER
		Lib.current.loaderInfo.uncaughtErrorEvents.addEventListener(UncaughtErrorEvent.UNCAUGHT_ERROR, onCrash);
		#end

		#if DISCORD_ALLOWED
		DiscordClient.prepare();
		#end

		// shader coords fix
		FlxG.signals.gameResized.add(function (w, h) {
		     if (FlxG.cameras != null) {
			   for (cam in FlxG.cameras.list) {
				if (cam != null && cam.filters != null)
					resetSpriteCache(cam.flashSprite);
			   }
			}

			if (FlxG.game != null)
			resetSpriteCache(FlxG.game);
		});
	}

	#if sys
	/**
	 * Creates every writable folder World Funky expects. A clean zip download
	 * has none of these, so this runs before any system scans for content.
	 */
	static function ensureRuntimeDirectories():Void
	{
		var folders:Array<String> = ['mods', 'plugins', 'crash', 'mods/stages', 'mods/data', 'mods/images'];
		for (folder in folders)
		{
			try
			{
				if (!sys.FileSystem.exists(folder))
					sys.FileSystem.createDirectory(folder);
			}
			catch (e:Dynamic)
			{
				trace('Could not create folder $folder: $e');
			}
		}
	}

	static function handleDroppedArchive(file:String):Void
	{
		var lower:String = file == null ? '' : file.toLowerCase();
		if (!(lower.endsWith('.zip') || lower.endsWith('.rar') || lower.endsWith('.7z')))
		{
			core.SafeMode.warn('Only .zip, .rar and .7z mod archives can be dropped onto the window.');
			return;
		}

		var mount:Dynamic = lower.endsWith('.zip')
			? core.VirtualModMounter.mountZipFile(file)
			: core.VirtualModMounter.mountArchiveFile(file);

		if (mount == null)
		{
			core.SafeMode.warn(core.VirtualModMounter.lastError == null
				? 'The dropped archive could not be mounted.'
				: core.VirtualModMounter.lastError);
			return;
		}

		core.UniversalModLoader.refresh();
		core.EditorPluginManager.init(true);
		core.SafeMode.warn('Archive mounted successfully. Opening Free Play.');
		backend.MusicBeatState.switchState(new states.FreeplayState());
	}
	#end

	static function resetSpriteCache(sprite:Sprite):Void {
		@:privateAccess {
		        sprite.__cacheBitmap = null;
			sprite.__cacheBitmapData = null;
		}
	}

	// Code was entirely made by sqirra-rng for their fnf engine named "Izzy Engine", big props to them!!!
	// very cool person for real they don't get enough credit for their work
	#if CRASH_HANDLER
	function onCrash(e:UncaughtErrorEvent):Void
	{
		var errMsg:String = "";
		var path:String;
		var callStack:Array<StackItem> = CallStack.exceptionStack(true);
		var dateNow:String = Date.now().toString();

		dateNow = dateNow.replace(" ", "_");
		dateNow = dateNow.replace(":", "'");

		path = "./crash/" + "WorldFunky_" + dateNow + ".txt";

		for (stackItem in callStack)
		{
			switch (stackItem)
			{
				case FilePos(s, file, line, column):
					errMsg += file + " (line " + line + ")\n";
				default:
					Sys.println(stackItem);
			}
		}

		errMsg += "\nUncaught Error: " + e.error + "\nWorld Funky recovered what it could. Please include this log when reporting the issue.\n\n> Crash Handler written by: sqirra-rng";

		if (!FileSystem.exists("./crash/"))
			FileSystem.createDirectory("./crash/");

		File.saveContent(path, errMsg + "\n");

		Sys.println(errMsg);
		Sys.println("Crash dump saved in " + Path.normalize(path));

		Application.current.window.alert(errMsg, "Error!");
		#if DISCORD_ALLOWED
		DiscordClient.shutdown();
		#end
		Sys.exit(1);
	}
	#end
}
