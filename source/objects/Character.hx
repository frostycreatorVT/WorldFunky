package objects;

import backend.animation.PsychAnimationController;

import flixel.util.FlxSort;
import flixel.util.FlxDestroyUtil;

import openfl.utils.AssetType;
import openfl.utils.Assets;
import haxe.Json;

import backend.Song;
import backend.Section;
import states.stages.objects.TankmenBG;

typedef CharacterFile = {
	var animations:Array<AnimArray>;
	var image:String;
	var scale:Float;
	var sing_duration:Float;
	var healthicon:String;

	var position:Array<Float>;
	var camera_position:Array<Float>;

	var flip_x:Bool;
	var no_antialiasing:Bool;
	var healthbar_colors:Array<Int>;
	var vocals_file:String;
	@:optional var _editor_isPlayer:Null<Bool>;
}

typedef AnimArray = {
	var anim:String;
	var name:String;
	var fps:Int;
	var loop:Bool;
	var indices:Array<Int>;
	var offsets:Array<Int>;
}

class Character extends FlxSprite
{
	/**
	 * In case a character is missing, it will use this on its place
	**/
	public static final DEFAULT_CHARACTER:String = 'bf';

	public var animOffsets:Map<String, Array<Dynamic>>;
	public var debugMode:Bool = false;
	public var extraData:Map<String, Dynamic> = new Map<String, Dynamic>();

	public var isPlayer:Bool = false;
	public var curCharacter:String = DEFAULT_CHARACTER;

	public var holdTimer:Float = 0;
	public var heyTimer:Float = 0;
	public var specialAnim:Bool = false;
	public var animationNotes:Array<Dynamic> = [];
	public var stunned:Bool = false;
	public var singDuration:Float = 4; //Multiplier of how long a character holds the sing pose
	public var idleSuffix:String = '';
	public var danceIdle:Bool = false; //Character use "danceLeft" and "danceRight" instead of "idle"
	public var skipDance:Bool = false;

	public var healthIcon:String = 'face';
	public var animationsArray:Array<AnimArray> = [];

	public var positionArray:Array<Float> = [0, 0];
	public var cameraPosition:Array<Float> = [0, 0];
	public var healthColorArray:Array<Int> = [255, 0, 0];

	public var hasMissAnimations:Bool = false;
	public var vocalsFile:String = '';

	//Used on Character Editor
	public var imageFile:String = '';
	public var jsonScale:Float = 1;
	public var noAntialiasing:Bool = false;
	public var originalFlipX:Bool = false;
	public var editorIsPlayer:Null<Bool> = null;

	public function new(x:Float, y:Float, ?character:String = 'bf', ?isPlayer:Bool = false)
	{
		super(x, y);

		animation = new PsychAnimationController(this);

		animOffsets = new Map<String, Array<Dynamic>>();
		curCharacter = character;
		this.isPlayer = isPlayer;
		switch (curCharacter)
		{
			//case 'your character name in case you want to hardcode them instead':

			default:
				// Psych stores characters in `characters/`, while V-Slice and
				// several modern engines use `data/characters/`. Both layouts
				// (and the `assets/` alias) are resolved transparently.
				var characterText:String = Paths.getTextFromFile('characters/$curCharacter.json');
				if (characterText == null)
					characterText = Paths.getTextFromFile('data/characters/$curCharacter.json');

				if (characterText == null)
				{
					characterText = Paths.getTextFromFile('characters/' + DEFAULT_CHARACTER + '.json', true); //If a character couldn't be found, change him to BF just to prevent a crash
					color = FlxColor.BLACK;
					alpha = 0.6;
				}

				try
				{
					loadCharacterFile(Json.parse(characterText));
				}
				catch(e:Dynamic)
				{
					trace('Error loading character file of "$character": $e');
				}
		}

		if(animOffsets.exists('singLEFTmiss') || animOffsets.exists('singDOWNmiss') || animOffsets.exists('singUPmiss') || animOffsets.exists('singRIGHTmiss')) hasMissAnimations = true;
		recalculateDanceIdle();
		dance();

		switch(curCharacter)
		{
			case 'pico-speaker':
				skipDance = true;
				loadMappedAnims();
				playAnim("shoot1");
		}
	}

	public function loadCharacterFile(json:Dynamic)
	{
		isAnimateAtlas = false;

		var imageValue:Dynamic = readField(json, ['image', 'imageFile', 'image_file']);
		var imageKey:String = imageValue == null ? 'characters/BOYFRIEND' : Std.string(imageValue);

		#if flxanimate
		var animToFind:String = Paths.getPath('images/' + imageKey + '/Animation.json', TEXT, null, true);
		if (#if MODS_ALLOWED FileSystem.exists(animToFind) || #end Assets.exists(animToFind))
			isAnimateAtlas = true;
		#end

		scale.set(1, 1);
		updateHitbox();

		if(!isAnimateAtlas)
			frames = Paths.getAtlas(imageKey);
		#if flxanimate
		else
		{
			atlas = new FlxAnimate();
			atlas.showPivot = false;
			try
			{
				Paths.loadAnimateAtlas(atlas, imageKey);
			}
			catch(e:Dynamic)
			{
				FlxG.log.warn('Could not load atlas ${imageKey}: $e');
			}
		}
		#end

		imageFile = imageKey;

		var scaleValue:Dynamic = readField(json, ['scale', 'jsonScale']);
		jsonScale = scaleValue == null ? 1 : parsers.ChartModel.asFloat(scaleValue, 1);
		if(jsonScale != 1) {
			scale.set(jsonScale, jsonScale);
			updateHitbox();
		}

		// positioning
		var positionValue:Dynamic = readField(json, ['position', 'positionArray']);
		if (Std.isOfType(positionValue, Array))
			positionArray = cast positionValue;
		var cameraValue:Dynamic = readField(json, ['camera_position', 'cameraPosition']);
		if (Std.isOfType(cameraValue, Array))
			cameraPosition = cast cameraValue;

		// data
		var healthIconValue:Dynamic = readField(json, ['healthicon', 'healthIcon']);
		healthIcon = healthIconValue == null ? 'face' : Std.string(healthIconValue);

		var singValue:Dynamic = readField(json, ['sing_duration', 'singTime', 'singDuration']);
		singDuration = singValue == null ? 4 : parsers.ChartModel.asFloat(singValue, 4);

		var flipValue:Dynamic = readField(json, ['flip_x', 'flipX']);
		originalFlipX = (flipValue == true);
		// Standard FNF/Psych player orientation: the configured flip is the
		// "opponent" pose. Players are mirrored against it so a character such
		// as BF (flip_x: true) stands on the right and faces the opponent.
		flipX = originalFlipX != isPlayer;

		var colorsValue:Dynamic = readField(json, ['healthbar_colors', 'healthbarColors', 'healthColors']);
		healthColorArray = (colorsValue != null && Std.isOfType(colorsValue, Array) && colorsValue.length > 2)
			? cast colorsValue : [161, 161, 161];

		var vocalsValue:Dynamic = readField(json, ['vocals_file', 'vocalsFile']);
		vocalsFile = vocalsValue == null ? '' : Std.string(vocalsValue);
		editorIsPlayer = json._editor_isPlayer;

		// antialiasing
		var noAaValue:Dynamic = readField(json, ['no_antialiasing', 'noAntialiasing']);
		noAntialiasing = (noAaValue == true);
		antialiasing = ClientPrefs.data.antialiasing ? !noAntialiasing : false;

		// V-Slice character files use one shared `offsets` array as default.
		var defaultOffsets:Dynamic = readField(json, ['offsets', 'animationOffsets']);

		// animations
		var animationsValue:Dynamic = readField(json, ['animations']);
		animationsArray = Std.isOfType(animationsValue, Array) ? cast animationsValue : [];
		if(animationsArray != null && animationsArray.length > 0) {
			for (anim in animationsArray) {
				if (anim == null)
					continue;

				var animIdValue:Dynamic = readField(anim, ['anim', 'name']);
				var prefixValue:Dynamic = readField(anim, ['prefix', 'name', 'anim']);
				var animAnim:String = animIdValue == null ? '' : Std.string(animIdValue);
				var animName:String = prefixValue == null ? '' : Std.string(prefixValue);
				if (animAnim.length == 0 || animName.length == 0)
					continue;

				var fpsValue:Dynamic = readField(anim, ['fps']);
				var animFps:Int = fpsValue == null ? 24 : Std.int(parsers.ChartModel.asFloat(fpsValue, 24));
				if (animFps <= 0)
					animFps = 24;
				var loopValue:Dynamic = readField(anim, ['loop']);
				var animLoop:Bool = loopValue == null ? true : (loopValue == true); //Bruh
				var indicesValue:Dynamic = readField(anim, ['indices']);
				var animIndices:Array<Int> = Std.isOfType(indicesValue, Array) ? cast indicesValue : null;

				if(!isAnimateAtlas)
				{
					if(animIndices != null && animIndices.length > 0)
						animation.addByIndices(animAnim, animName, animIndices, "", animFps, animLoop);
					else
						animation.addByPrefix(animAnim, animName, animFps, animLoop);
				}
				#if flxanimate
				else
				{
					if(animIndices != null && animIndices.length > 0)
						atlas.anim.addBySymbolIndices(animAnim, animName, animIndices, animFps, animLoop);
					else
						atlas.anim.addBySymbol(animAnim, animName, animFps, animLoop);
				}
				#end

				var offsetsValue:Dynamic = readField(anim, ['offsets']);
				if (offsetsValue == null)
					offsetsValue = defaultOffsets;
				if(offsetsValue != null && Std.isOfType(offsetsValue, Array) && offsetsValue.length > 1)
					addOffset(animAnim, parsers.ChartModel.asFloat(offsetsValue[0], 0), parsers.ChartModel.asFloat(offsetsValue[1], 0));
				else addOffset(animAnim, 0, 0);
			}
		}
		#if flxanimate
		if(isAnimateAtlas) copyAtlasValues();
		#end
		//trace('Loaded file to character ' + curCharacter);
	}

	override function update(elapsed:Float)
	{
		if(isAnimateAtlas) atlas.update(elapsed);

		if(debugMode || (!isAnimateAtlas && animation.curAnim == null) || (isAnimateAtlas && atlas.anim.curSymbol == null))
		{
			super.update(elapsed);
			return;
		}

		if(heyTimer > 0)
		{
			var rate:Float = (PlayState.instance != null ? PlayState.instance.playbackRate : 1.0);
			heyTimer -= elapsed * rate;
			if(heyTimer <= 0)
			{
				var anim:String = getAnimationName();
				if(specialAnim && (anim == 'hey' || anim == 'cheer'))
				{
					specialAnim = false;
					dance();
				}
				heyTimer = 0;
			}
		}
		else if(specialAnim && isAnimationFinished())
		{
			specialAnim = false;
			dance();
		}
		else if (getAnimationName().endsWith('miss') && isAnimationFinished())
		{
			dance();
			finishAnimation();
		}

		switch(curCharacter)
		{
			case 'pico-speaker':
				if(animationNotes.length > 0 && Conductor.songPosition > animationNotes[0][0])
				{
					var noteData:Int = 1;
					if(animationNotes[0][1] > 2) noteData = 3;

					noteData += FlxG.random.int(0, 1);
					playAnim('shoot' + noteData, true);
					animationNotes.shift();
				}
				if(isAnimationFinished()) playAnim(getAnimationName(), false, false, animation.curAnim.frames.length - 3);
		}

		if (getAnimationName().startsWith('sing')) holdTimer += elapsed;
		else if(isPlayer) holdTimer = 0;

		if (!isPlayer && holdTimer >= Conductor.stepCrochet * (0.0011 #if FLX_PITCH / (FlxG.sound.music != null ? FlxG.sound.music.pitch : 1) #end) * singDuration)
		{
			dance();
			holdTimer = 0;
		}

		var name:String = getAnimationName();
		if(isAnimationFinished() && animOffsets.exists('$name-loop'))
			playAnim('$name-loop');

		super.update(elapsed);
	}

	inline public function isAnimationNull():Bool
		return !isAnimateAtlas ? (animation.curAnim == null) : (atlas.anim.curSymbol == null);

	inline public function getAnimationName():String
	{
		var name:String = '';
		@:privateAccess
		if(!isAnimationNull()) name = !isAnimateAtlas ? animation.curAnim.name : atlas.anim.lastPlayedAnim;
		return (name != null) ? name : '';
	}

	public function isAnimationFinished():Bool
	{
		if(isAnimationNull()) return false;
		return !isAnimateAtlas ? animation.curAnim.finished : atlas.anim.finished;
	}

	public function finishAnimation():Void
	{
		if(isAnimationNull()) return;

		if(!isAnimateAtlas) animation.curAnim.finish();
		else atlas.anim.curFrame = atlas.anim.length - 1;
	}

	public var animPaused(get, set):Bool;
	private function get_animPaused():Bool
	{
		if(isAnimationNull()) return false;
		return !isAnimateAtlas ? animation.curAnim.paused : atlas.anim.isPlaying;
	}
	private function set_animPaused(value:Bool):Bool
	{
		if(isAnimationNull()) return value;
		if(!isAnimateAtlas) animation.curAnim.paused = value;
		else
		{
			if(value) atlas.anim.pause();
			else atlas.anim.resume();
		} 

		return value;
	}

	public var danced:Bool = false;

	/**
	 * FOR GF DANCING SHIT
	 */
	public function dance()
	{
		if (!debugMode && !skipDance && !specialAnim)
		{
			if(danceIdle)
			{
				danced = !danced;

				if (danced)
					playAnim('danceRight' + idleSuffix);
				else
					playAnim('danceLeft' + idleSuffix);
			}
			else if(animOffsets.exists('idle' + idleSuffix)) {
					playAnim('idle' + idleSuffix);
			}
		}
	}

	public function playAnim(AnimName:String, Force:Bool = false, Reversed:Bool = false, Frame:Int = 0):Void
	{
		specialAnim = false;

		// When the sprite is mirrored, LEFT/RIGHT poses have to use the
		// opposite source frames or the character sings away from the note.
		var resolvedAnim:String = resolveAnimName(AnimName);
		if(!isAnimateAtlas) animation.play(resolvedAnim, Force, Reversed, Frame);
		else atlas.anim.play(resolvedAnim, Force, Reversed, Frame);

		if (animOffsets.exists(resolvedAnim))
		{
			var daOffset = animOffsets.get(resolvedAnim);
			offset.set(daOffset[0], daOffset[1]);
		}
		//else offset.set(0, 0);

		if (curCharacter.startsWith('gf-') || curCharacter == 'gf')
		{
			if (AnimName == 'singLEFT')
				danced = true;

			else if (AnimName == 'singRIGHT')
				danced = false;

			if (AnimName == 'singUP' || AnimName == 'singDOWN')
				danced = !danced;
		}
	}

	/**
	 * Maps a logical animation name to the frame set that reads correctly while
	 * `flipX` is active. Miss and `-alt` variants keep their suffixes.
	 */
	public function resolveAnimName(anim:String):String
	{
		if (!flipX || anim == null)
			return anim;

		if (anim.startsWith('singLEFT'))
			return 'singRIGHT' + anim.substr(8);
		if (anim.startsWith('singRIGHT'))
			return 'singLEFT' + anim.substr(9);

		return anim;
	}

	function loadMappedAnims():Void
	{
		try
		{
			var noteData:Array<SwagSection> = Song.loadFromJson('picospeaker', Paths.formatToSongPath(PlayState.SONG.song)).notes;
			for (section in noteData) {
				for (songNotes in section.sectionNotes) {
					animationNotes.push(songNotes);
				}
			}
			TankmenBG.animationNotes = animationNotes;
			animationNotes.sort(sortAnims);
		}
		catch(e:Dynamic) {}
	}

	function sortAnims(Obj1:Array<Dynamic>, Obj2:Array<Dynamic>):Int
	{
		return FlxSort.byValues(FlxSort.ASCENDING, Obj1[0], Obj2[0]);
	}

	public var danceEveryNumBeats:Int = 2;
	private var settingCharacterUp:Bool = true;
	public function recalculateDanceIdle() {
		var lastDanceIdle:Bool = danceIdle;
		danceIdle = (animOffsets.exists('danceLeft' + idleSuffix) && animOffsets.exists('danceRight' + idleSuffix));

		if(settingCharacterUp)
		{
			danceEveryNumBeats = (danceIdle ? 1 : 2);
		}
		else if(lastDanceIdle != danceIdle)
		{
			var calc:Float = danceEveryNumBeats;
			if(danceIdle)
				calc /= 2;
			else
				calc *= 2;

			danceEveryNumBeats = Math.round(Math.max(calc, 1));
		}
		settingCharacterUp = false;
	}

	public function addOffset(name:String, x:Float = 0, y:Float = 0)
	{
		animOffsets[name] = [x, y];
	}

	/** Returns the first non-null field from a dynamic JSON object. */
	static function readField(object:Dynamic, names:Array<String>):Dynamic
	{
		if (object == null)
			return null;
		for (name in names)
		{
			if (!Reflect.hasField(object, name))
				continue;
			var value:Dynamic = Reflect.field(object, name);
			if (value != null)
				return value;
		}
		return null;
	}

	public function quickAnimAdd(name:String, anim:String)
	{
		animation.addByPrefix(name, anim, 24, false);
	}

	// Atlas support
	// special thanks ne_eo for the references, you're the goat!!
	public var isAnimateAtlas:Bool = false;
	#if flxanimate
	public var atlas:FlxAnimate;
	public override function draw()
	{
		if(isAnimateAtlas)
		{
			copyAtlasValues();
			atlas.draw();
			return;
		}
		super.draw();
	}

	public function copyAtlasValues()
	{
		@:privateAccess
		{
			atlas.cameras = cameras;
			atlas.scrollFactor = scrollFactor;
			atlas.scale = scale;
			atlas.offset = offset;
			atlas.origin = origin;
			atlas.x = x;
			atlas.y = y;
			atlas.angle = angle;
			atlas.alpha = alpha;
			atlas.visible = visible;
			atlas.flipX = flipX;
			atlas.flipY = flipY;
			atlas.shader = shader;
			atlas.antialiasing = antialiasing;
			atlas.colorTransform = colorTransform;
			atlas.color = color;
		}
	}

	public override function destroy()
	{
		super.destroy();
		destroyAtlas();
	}

	public function destroyAtlas()
	{
		if (atlas != null)
			atlas = FlxDestroyUtil.destroy(atlas);
	}
	#end
}
