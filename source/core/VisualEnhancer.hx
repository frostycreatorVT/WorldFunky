package core;

import flixel.FlxG;
import flixel.FlxSprite;
import flixel.FlxState;
import flixel.group.FlxSpriteGroup;
import flixel.tweens.FlxTween;
import flixel.util.FlxColor;

typedef VisualProfile =
{
	var name:String;
	var bloom:Float;
	var chroma:Float;
	var tilt:Float;
	var zoomPulse:Float;
	var vhs:Float;
	var letterbox:Float;
	var vignette:Float;
	var splashBoost:Float;
}

/**
 * Per-week/per-song visual polish. Profiles are generated from the song name
 * so every week/song gets its own look, and a chart can override every value
 * from the Effects Zone tab without writing code.
 */
class VisualEnhancer
{
	public static var current(default, null):VisualProfile;
	public static var enabled:Bool = true;

	static var group:FlxSpriteGroup;
	static var bloom:FlxSprite;
	static var scanlines:FlxSprite;
	static var glitch:FlxSprite;
	static var chromaLeft:FlxSprite;
	static var chromaRight:FlxSprite;
	static var topBar:FlxSprite;
	static var bottomBar:FlxSprite;
	static var vignetteTop:FlxSprite;
	static var vignetteBottom:FlxSprite;
	static var vignetteLeft:FlxSprite;
	static var vignetteRight:FlxSprite;
	static var pulse:Float = 0;
	static var beatCount:Int = 0;

	public static function setup(state:FlxState, songName:String):Void
	{
		if (state == null)
			return;

		group = new FlxSpriteGroup();
		state.add(group);

		bloom = makeOverlay(FlxG.width, FlxG.height, 0x35B8FF, 0);
		scanlines = makeOverlay(FlxG.width, FlxG.height, 0x101026, 0);
		glitch = makeOverlay(FlxG.width, FlxG.height, 0xFF2AA5, 0);
		chromaLeft = makeOverlay(8, FlxG.height, 0xFF004DFF, 0);
		chromaRight = makeOverlay(8, FlxG.height, 0xFF00FFD2, 0);
		topBar = makeOverlay(FlxG.width, 42, FlxColor.BLACK, 0);
		bottomBar = makeOverlay(FlxG.width, 42, FlxColor.BLACK, 0);
		vignetteTop = makeOverlay(FlxG.width, 70, FlxColor.BLACK, 0);
		vignetteBottom = makeOverlay(FlxG.width, 70, FlxColor.BLACK, 0);
		vignetteLeft = makeOverlay(70, FlxG.height, FlxColor.BLACK, 0);
		vignetteRight = makeOverlay(70, FlxG.height, FlxColor.BLACK, 0);

		topBar.y = 0;
		bottomBar.y = FlxG.height - 42;
		chromaRight.x = FlxG.width - 8;

		applyProfile(profileForSong(songName));
	}

	static function makeOverlay(width:Int, height:Int, color:FlxColor, alpha:Float):FlxSprite
	{
		var sprite:FlxSprite = new FlxSprite().makeGraphic(width, height, color);
		sprite.alpha = alpha;
		sprite.scrollFactor.set();
		sprite.blend = openfl.display.BlendMode.ADD;
		group.add(sprite);
		return sprite;
	}

	public static function applyChartData(song:Dynamic):Void
	{
		if (song == null)
			return;
		var profile:VisualProfile = profileForSong(Reflect.hasField(song, 'song') ? Std.string(Reflect.field(song, 'song')) : '');
		profile.bloom = getFloat(song, 'visualBloom', profile.bloom);
		profile.chroma = getFloat(song, 'visualChroma', profile.chroma);
		profile.tilt = getFloat(song, 'visualTilt', profile.tilt);
		profile.zoomPulse = getFloat(song, 'visualZoomPulse', profile.zoomPulse);
		profile.vhs = getFloat(song, 'visualVhs', profile.vhs);
		profile.letterbox = getFloat(song, 'visualLetterbox', profile.letterbox);
		profile.vignette = getFloat(song, 'visualVignette', profile.vignette);
		profile.splashBoost = getFloat(song, 'visualSplashBoost', profile.splashBoost);
		applyProfile(profile);
	}

	static function getFloat(song:Dynamic, field:String, fallback:Float):Float
	{
		if (!Reflect.hasField(song, field))
			return fallback;
		var value:Dynamic = Reflect.field(song, field);
		return value == null ? fallback : Std.parseFloat(Std.string(value));
	}

	public static function profileForSong(songName:String):VisualProfile
	{
		var name:String = songName == null ? '' : songName.toLowerCase();
		if (name.indexOf('philly') >= 0 || name.indexOf('metro') >= 0)
			return {name: 'Neon City', bloom: 0.16, chroma: 0.3, tilt: 0, zoomPulse: 0.012, vhs: 0.05, letterbox: 0, vignette: 0.12, splashBoost: 0.2};
		if (name.indexOf('evil') >= 0 || name.indexOf('nightmare') >= 0 || name.indexOf('ex')
			>= 0)
			return {name: 'Nightmare', bloom: 0.12, chroma: 0.8, tilt: 0.45, zoomPulse: 0.022, vhs: 0.28, letterbox: 0.25, vignette: 0.4, splashBoost: 0.5};
		if (name.indexOf('tutorial') >= 0)
			return {name: 'Training', bloom: 0.08, chroma: 0.1, tilt: 0, zoomPulse: 0.006, vhs: 0, letterbox: 0, vignette: 0.05, splashBoost: 0.1};
		if (name.indexOf('fresh') >= 0 || name.indexOf('lofi') >= 0)
			return {name: 'Dream Pop', bloom: 0.22, chroma: 0.15, tilt: 0, zoomPulse: 0.01, vhs: 0.08, letterbox: 0, vignette: 0.1, splashBoost: 0.3};
		return {name: 'World Funky', bloom: 0.13, chroma: 0.25, tilt: 0.12, zoomPulse: 0.012, vhs: 0.04, letterbox: 0, vignette: 0.14, splashBoost: 0.2};
	}

	public static function applyProfile(profile:VisualProfile):Void
	{
		if (profile == null)
			return;
		current = profile;
		if (bloom == null)
			return;
		enabled = ClientPrefs.data.visualEffects;
		bloom.alpha = enabled ? profile.bloom : 0;
		chromaLeft.alpha = enabled ? profile.chroma * 0.22 : 0;
		chromaRight.alpha = enabled ? profile.chroma * 0.22 : 0;
		scanlines.alpha = enabled ? profile.vhs * 0.28 : 0;
		glitch.alpha = 0;
		topBar.alpha = enabled ? profile.letterbox : 0;
		bottomBar.alpha = enabled ? profile.letterbox : 0;
		vignetteTop.alpha = enabled ? profile.vignette : 0;
		vignetteBottom.alpha = enabled ? profile.vignette : 0;
		vignetteLeft.alpha = enabled ? profile.vignette : 0;
		vignetteRight.alpha = enabled ? profile.vignette : 0;
	}

	public static function onBeat(beat:Int):Void
	{
		if (!enabled || current == null)
			return;
		beatCount = beat;
		pulse = 1;
		if (current.zoomPulse > 0 && FlxG.camera != null)
		{
			var targetZoom:Float = FlxG.camera.zoom + current.zoomPulse;
			FlxTween.tween(FlxG.camera, {zoom: targetZoom}, 0.08, {ease: FlxEase.quadOut, onComplete: function(_:FlxTween)
			{
				FlxTween.tween(FlxG.camera, {zoom: targetZoom - current.zoomPulse}, 0.22, {ease: FlxEase.quadInOut});
			}});
		}
		if (current.tilt > 0 && FlxG.camera != null)
		{
			var targetAngle:Float = (beat % 2 == 0) ? -current.tilt : current.tilt;
			FlxTween.tween(FlxG.camera, {angle: targetAngle}, 0.09, {ease: FlxEase.quadOut, onComplete: function(_:FlxTween)
			{
				FlxTween.tween(FlxG.camera, {angle: 0}, 0.24, {ease: FlxEase.quadInOut});
			}});
		}
		if (current.vhs > 0 && glitch != null && beat % 4 == 0)
		{
			glitch.alpha = current.vhs * 0.35;
			glitch.x = FlxG.random.float(-12, 12);
			FlxTween.tween(glitch, {alpha: 0, x: 0}, 0.18, {ease: FlxEase.quadOut});
		}
	}

	public static function update(elapsed:Float):Void
	{
		if (!enabled || current == null || bloom == null)
			return;

		pulse = Math.max(0, pulse - elapsed * 4);
		bloom.alpha = current.bloom + (pulse * 0.07);
		chromaLeft.x = -8 - (pulse * 6);
		chromaRight.x = FlxG.width - 8 + (pulse * 6);
		if (current.vhs > 0)
			scanlines.y = (scanlines.y + elapsed * 22) % 4;
	}

	public static function splashAmount():Float
	{
		return enabled && current != null ? current.splashBoost : 0;
	}
}
