package substates;

import states.StoryMenuState;
import states.FreeplayState;

import flixel.FlxG;
import flixel.text.FlxText;
import flixel.util.FlxColor;

/**
 * Custom game-over presentation for Eject Mode.
 */
class EjectedGameOverSubstate extends MusicBeatSubstate
{
	var ending:Bool = false;
	var title:FlxText;
	var reason:FlxText;

	var message:String;

	public function new(?reasonText:String = null)
	{
		super();
		message = reasonText == null ? 'Too many notes missed.' : reasonText;
	}

	override function create()
	{
		var bg:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, 0xDD08000E);
		bg.scrollFactor.set();
		add(bg);

		title = new FlxText(0, FlxG.height * 0.33, FlxG.width, 'EJECTED!', 110);
		title.setFormat(Paths.font('vcr.ttf'), 110, 0xFFFF3355, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		title.borderSize = 10;
		title.scrollFactor.set();
		add(title);

		reason = new FlxText(0, title.y + 130, FlxG.width, message + '\n\nPress ENTER to retry  /  ESC to return', 24);
		reason.setFormat(Paths.font('vcr.ttf'), 24, FlxColor.WHITE, CENTER, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		reason.borderSize = 2;
		reason.scrollFactor.set();
		add(reason);

		FlxG.camera.shake(0.012, 0.5);
		FlxG.camera.flash(0xFFFF3355, 0.35);
		FlxG.sound.play(Paths.sound('fnf_loss_sfx'));

		FlxTween.tween(title.scale, {x: 1.08, y: 1.08}, 0.12, {
			ease: FlxEase.quadOut,
			onComplete: function(_:FlxTween)
			{
				FlxTween.tween(title.scale, {x: 1, y: 1}, 0.12, {ease: FlxEase.quadIn});
			}
		});

		super.create();
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if (ending)
			return;

		if (controls.ACCEPT)
		{
			ending = true;
			FlxG.camera.fade(FlxColor.BLACK, 1.2, false, function()
			{
				MusicBeatState.resetState();
			});
		}
		else if (controls.BACK)
		{
			ending = true;
			FlxG.camera.fade(FlxColor.BLACK, 0.8, false, function()
			{
				PlayState.deathCounter = 0;
				PlayState.chartingMode = false;
				Mods.loadTopMod();
				if (PlayState.isStoryMode)
					MusicBeatState.switchState(new StoryMenuState());
				else
					MusicBeatState.switchState(new FreeplayState());
				FlxG.sound.playMusic(Paths.music('freakyMenu'));
			});
		}
	}
}
