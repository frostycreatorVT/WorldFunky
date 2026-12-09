package core;

import haxe.CallStack;
import flixel.FlxG;
import flixel.FlxState;
import flixel.group.FlxGroup;
import flixel.text.FlxText;
import flixel.tweens.FlxTween;
import flixel.util.FlxColor;
import flixel.util.FlxTimer;
#if sys
import sys.FileSystem;
import sys.io.File;
#end

/**
 * Anti-crash layer for World Funky.
 *
 * Scripts, plugins and optional systems are executed through `guard()`. If a
 * Lua/HScript/plugin call throws, the error is converted into a clean English
 * toast and the game keeps running instead of closing.
 *
 * Every warning and recovered error is appended to `crash/safemode.log` with
 * a timestamp and the full Haxe call stack. Recovered errors are also shown
 * on screen with the complete trace so a null reference can be traced back to
 * the exact file and line without attaching a debugger.
 */
class SafeMode
{
	public static var enabled:Bool = false;
	public static var recoveredErrors:Int = 0;
	public static var logFile:String = './crash/safemode.log';

	static var toastGroup:FlxGroup;
	static var toastOwner:FlxState;
	static var toasts:Array<FlxText> = [];
	static var pendingToasts:Array<{message:String, isError:Bool}> = [];
	static var currentError:FlxText = null;

	public static function init():Void
	{
		ClientPrefs.ensureLoaded();
		enabled = ClientPrefs.data.safeMode != false; // defaults to ON
		writeEntry('INFO', 'SafeMode', 'Safe Mode initialized.', null);
	}

	/**
	 * Runs an action and returns `fallback` if anything goes wrong. Safe Mode
	 * only controls the toast; errors are always caught so an optional script
	 * can never close the game.
	 */
	public static function guard(context:String, action:Void->Dynamic, ?fallback:Dynamic = null):Dynamic
	{
		try
		{
			return action();
		}
		catch (e:Dynamic)
		{
			var stack:String = '';
			try
			{
				// Captured inside the catch block while the exception stack is
				// still available. This is the full trace written to disk and
				// shown on screen.
				stack = CallStack.toString(CallStack.exceptionStack(true));
			}
			catch (stackError:Dynamic)
			{
				stack = '';
			}
			report(context, e, stack);
			return fallback;
		}
	}

	/**
	 * Reports a recovered error. When `stack` is omitted the current exception
	 * stack is used if available, otherwise the current call stack.
	 */
	public static function report(context:String, error:Dynamic, ?stack:String = null):Void
	{
		recoveredErrors++;
		var detail:String = Std.string(error);
		var trace:String = stack == null ? '' : stack;
		if (trace.length == 0)
			trace = exceptionStack();

		writeEntry('ERROR', context, detail, trace);

		var display:String = 'RECOVERED FROM ' + context + ':\n' + detail;
		if (trace.length > 0)
			display += '\n\n' + trace;
		display += '\n\nFull log: ' + logFile;
		showToast(display, true);
	}

	public static function warn(message:String):Void
	{
		writeEntry('WARN', 'SafeMode.warn', message, currentStack());
		showToast(message, false);
	}

	/**
	 * Queues a toast until a real FlxState exists. This matters during
	 * `Main.setupGame()`: FlxG.state is a getter for `FlxG.game._state`, and
	 * FlxG.game is still null there, so touching it directly throws a
	 * `Null Object Reference` during startup.
	 */
	public static function showToast(message:String, isError:Bool = false):Void
	{
		var owner:FlxState = currentState();
		if (owner == null)
		{
			pendingToasts.push({message: message, isError: isError});
			return;
		}
		showToastNow(owner, message, isError);
	}

	static function showToastNow(owner:FlxState, message:String, isError:Bool):Void
	{
		if (message == null)
			message = '';

		try
		{
			if (toastGroup == null || toastOwner != owner)
			{
				toastGroup = new FlxGroup();
				toastOwner = owner;
				toasts = [];
				currentError = null;
				owner.add(toastGroup);
			}

			// Only one error panel is kept; the newest error replaces the old
			// one so the complete stack is always readable.
			if (isError && currentError != null)
			{
				toastGroup.remove(currentError, true);
				toasts.remove(currentError);
				currentError = null;
			}

			var lineCount:Int = message.split('\n').length;
			var size:Int = isError ? (lineCount > 55 ? 8 : (lineCount > 40 ? 10 : 12)) : 18;
			var y:Float = isError ? 64 : 64 + (toasts.length * 34);
			var text:FlxText = new FlxText(20, y, FlxG.width - 40, message, size);
			text.setFormat(Paths.font('vcr.ttf'), size, isError ? 0xFFFF9090 : FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
			text.borderSize = 2;
			text.scrollFactor.set();
			text.wordWrap = true;
			text.alpha = 0;
			toastGroup.add(text);
			toasts.push(text);
			if (isError)
				currentError = text;

			// Errors stay on screen long enough to read the full trace; the
			// complete text is also appended to crash/safemode.log.
			var hold:Float = isError ? 30 : 4.5;
			FlxTween.tween(text, {alpha: 1}, 0.18, {ease: FlxEase.quadOut});
			FlxTween.tween(text, {y: text.y - 10}, 0.4, {ease: FlxEase.quadOut});

			new FlxTimer().start(hold, function(_:FlxTimer)
			{
				if (toastGroup == null)
					return;
				FlxTween.tween(text, {alpha: 0}, 0.3, {
					onComplete: function(_:FlxTween)
					{
						if (toastGroup != null)
							toastGroup.remove(text, true);
						toasts.remove(text);
						if (currentError == text)
							currentError = null;
					}
				});
			});
		}
		catch (e:Dynamic)
		{
			writeEntry('TOAST-ERROR', 'SafeMode.showToast', Std.string(e), currentStack());
		}
	}

	public static function update(elapsed:Float):Void
	{
		if (pendingToasts.length == 0)
			return;

		var owner:FlxState = currentState();
		if (owner == null)
			return;

		var pending:Array<{message:String, isError:Bool}> = pendingToasts;
		pendingToasts = [];
		for (item in pending)
			showToastNow(owner, item.message, item.isError);
	}

	/** Safe FlxG.state access; returns null before FlxGame exists. */
	static function currentState():FlxState
	{
		if (FlxG.game == null)
			return null;
		try
		{
			return FlxG.state;
		}
		catch (e:Dynamic)
		{
			return null;
		}
	}

	static function exceptionStack():String
	{
		try
		{
			var stack:String = CallStack.toString(CallStack.exceptionStack(true));
			if (stack != null && stack.length > 0)
				return stack;
		}
		catch (e:Dynamic) {}
		return currentStack();
	}

	static function currentStack():String
	{
		try
		{
			var stack:String = CallStack.toString(CallStack.callStack());
			return stack == null ? '' : stack;
		}
		catch (e:Dynamic)
		{
			return '';
		}
	}

	/** Appends one entry to crash/safemode.log and mirrors it to stdout. */
	static function writeEntry(level:String, context:String, message:String, stack:String):Void
	{
		var text:String = '[' + Date.now().toString() + '] [' + level + '] ' + context + ': ' + message + '\n';
		if (stack != null && stack.length > 0)
		{
			text += stack;
			if (text.charAt(text.length - 1) != '\n')
				text += '\n';
		}
		text += '----------------------------------------\n';

		#if sys
		try
		{
			var folder:String = haxe.io.Path.directory(logFile);
			if (folder.length > 0 && !FileSystem.exists(folder))
				FileSystem.createDirectory(folder);
			var handle = File.append(logFile, false);
			handle.writeString(text);
			handle.close();
		}
		catch (e:Dynamic)
		{
			Sys.println('SafeMode could not write ' + logFile + ': ' + e);
		}
		Sys.println(text);
		#else
		trace(text);
		#end
	}
}
