package core;

import flixel.FlxG;

/**
 * Keeps World Funky smooth on mixed hardware.
 *
 * Legacy Low-End Mode applies the safe quality preset immediately. Auto
 * Performance Scaler watches the real frame time and temporarily disables
 * expensive effects when the game drops below the target framerate, restoring
 * quality once the framerate recovers.
 */
class PerformanceScaler
{
	public static var activeLowQuality:Bool = false;
	static var originalAntialiasing:Bool = true;
	static var originalShaders:Bool = true;
	static var captured:Bool = false;
	static var frameCount:Int = 0;
	static var frameTotal:Float = 0;
	static var cooldown:Float = 0;

	public static function init():Void
	{
		if (captured)
			return;
		ClientPrefs.ensureLoaded();
		originalAntialiasing = ClientPrefs.data.antialiasing != false;
		originalShaders = ClientPrefs.data.shaders != false;
		captured = true;

		if (ClientPrefs.data.legacyLowEnd == true)
			applyLowQuality();
	}

	public static function update(elapsed:Float):Void
	{
		if (ClientPrefs.data.legacyLowEnd)
		{
			applyLowQuality();
			return;
		}

		if (!ClientPrefs.data.autoPerformance || elapsed <= 0 || elapsed > 0.25)
			return;

		frameCount++;
		frameTotal += elapsed;
		if (frameCount < 90)
			return;

		var fps:Float = frameCount / frameTotal;
		frameCount = 0;
		frameTotal = 0;
		if (cooldown > 0)
		{
			cooldown -= 1;
			return;
		}

		if (fps < 45)
			applyLowQuality();
		else if (fps > 57)
			restoreQuality();
	}

	public static function applyLowQuality():Void
	{
		if (activeLowQuality)
			return;
		if (!captured)
			init();
		activeLowQuality = true;
		cooldown = 3;
		ClientPrefs.data.antialiasing = false;
		ClientPrefs.data.shaders = false;
		SafeMode.warn('Performance scaler enabled low-end visuals to keep gameplay smooth.');
	}

	public static function restoreQuality():Void
	{
		if (!activeLowQuality || ClientPrefs.data.legacyLowEnd)
			return;
		activeLowQuality = false;
		cooldown = 3;
		ClientPrefs.data.antialiasing = originalAntialiasing;
		ClientPrefs.data.shaders = originalShaders;
		SafeMode.warn('Performance recovered. Full visual quality restored.');
	}
}
