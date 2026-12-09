package states.editors;

import backend.StageData;
import backend.Song.SwagSong;
import flixel.addons.ui.*;
import flixel.math.FlxMath;
import flixel.ui.FlxButton;
import haxe.Json;

#if sys
import sys.io.File;
import sys.FileSystem;
#end

/**
 * Lightweight, code-free stage editor for World Funky.
 *
 * It edits the same stage JSON files used by PlayState and exposes the same
 * plugin panel/hooks as the other editors.
 */
class StageEditorState extends MusicBeatState
{
	static inline var STAGES_FOLDER:String = 'mods/stages';

	var stageNames:Array<String> = [
		'stage', 'spooky', 'philly', 'limo', 'mall', 'mallEvil', 'school', 'schoolEvil', 'tank'
	];

	var stageName:String = 'stage';
	var stageData:Dynamic;

	var UI_box:FlxUITabMenu;
	var statusText:FlxText;
	var touchBar:mobile.EditorTouchBar;

	var stageDropDown:FlxUIDropDownMenu;
	var stageNameInput:FlxUIInputText;
	var zoomStepper:FlxUINumericStepper;
	var camSpeedStepper:FlxUINumericStepper;
	var boyfriendX:FlxUINumericStepper;
	var boyfriendY:FlxUINumericStepper;
	var opponentX:FlxUINumericStepper;
	var opponentY:FlxUINumericStepper;
	var girlfriendX:FlxUINumericStepper;
	var girlfriendY:FlxUINumericStepper;
	var hideGirlfriend:FlxUICheckBox;
	var pixelStage:FlxUICheckBox;

	override function create()
	{
		var bg:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, 0xFF181428);
		bg.scrollFactor.set();
		add(bg);

		var title:FlxText = new FlxText(30, 22, 600, 'WORLD FUNKY — STAGE EDITOR', 34);
		title.setFormat(Paths.font('vcr.ttf'), 34, 0x8CEBFF, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		title.borderSize = 3;
		add(title);

		statusText = new FlxText(30, FlxG.height - 92, FlxG.width - 60, '', 18);
		statusText.setFormat(Paths.font('vcr.ttf'), 18, 0xFFFFCC66, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(statusText);

		var tabs = [
			{name: 'Stage', label: 'Stage'},
			{name: 'Plugins', label: 'Plugins'}
		];
		UI_box = new FlxUITabMenu(null, tabs, true);
		UI_box.resize(330, 400);
		UI_box.x = 900;
		UI_box.y = 80;
		UI_box.scrollFactor.set();
		add(UI_box);

		loadStage(stageName);
		addStageUI();
		addPluginsUI();
		refreshUI();

		core.EditorPluginManager.init();
		core.EditorPluginManager.triggerHook('stage', 'onStageEditorCreate', [stageName]);
		statusText.text = 'Editing $stageName. Changes are saved into mods/stages/';

		FlxG.mouse.visible = true;
		super.create();

		touchBar = mobile.EditorTouchBar.attach(this, playtestStage, saveStage, function() zoomStage(0.1), function() zoomStage(-0.1), exitEditor);
	}

	function zoomStage(amount:Float):Void
	{
		stageData.defaultZoom = Math.max(0.1, Math.min(3, stageData.defaultZoom + amount));
		zoomStepper.value = stageData.defaultZoom;
		statusText.text = 'Default zoom: ' + FlxMath.roundDecimal(stageData.defaultZoom, 2) + 'x';
	}

	/** Saves the stage, then launches a short tutorial-chart preview. */
	function playtestStage():Void
	{
		saveStage();
		var chart:SwagSong = backend.Song.loadFromJson('tutorial');
		if (chart == null)
		{
			statusText.text = 'Playtest needs the built-in tutorial chart.';
			return;
		}
		chart.stage = stageName;
		states.PlayState.SONG = chart;
		states.PlayState.isStoryMode = false;
		states.PlayState.chartingMode = false;
		states.PlayState.trailerMode = false;
		states.LoadingState.loadAndSwitchState(new states.PlayState());
	}

	function exitEditor():Void
	{
		FlxG.mouse.visible = false;
		MusicBeatState.switchState(new MasterEditorMenu());
	}

	function loadStage(name:String):Void
	{
		stageName = name;
		var loaded:Dynamic = StageData.getStageFile(name);
		stageData = loaded == null ? StageData.dummy() : loaded;
		if (stageData.boyfriend == null) stageData.boyfriend = [770, 100];
		if (stageData.opponent == null) stageData.opponent = [100, 100];
		if (stageData.girlfriend == null) stageData.girlfriend = [400, 130];
		if (stageData.camera_boyfriend == null) stageData.camera_boyfriend = [0, 0];
		if (stageData.camera_opponent == null) stageData.camera_opponent = [0, 0];
		if (stageData.camera_girlfriend == null) stageData.camera_girlfriend = [0, 0];
		if (stageData.camera_speed == null) stageData.camera_speed = 1;
		refreshUI();
	}

	function stepper(name:String, x:Float, y:Float, step:Float, value:Float, min:Float, max:Float, decimals:Int):FlxUINumericStepper
	{
		var result:FlxUINumericStepper = new FlxUINumericStepper(x, y, step, value, min, max, decimals);
		result.name = name;
		return result;
	}

	function addStageUI():Void
	{
		var tab:FlxUI = new FlxUI(null, UI_box);
		tab.name = 'Stage';

		stageDropDown = new FlxUIDropDownMenu(10, 35, FlxUIDropDownMenu.makeStrIdLabelArray(stageNames, true), function(stage:String)
		{
			loadStage(stage);
		});
		stageNameInput = new FlxUIInputText(10, 80, 290, stageName, 8);

		zoomStepper = stepper('stage_zoom', 10, 125, 0.01, 0.9, 0.1, 3, 2);
		camSpeedStepper = stepper('stage_cam_speed', 170, 125, 0.05, 1, 0, 5, 2);

		boyfriendX = stepper('stage_bf_x', 10, 170, 10, 770, -2000, 2000, 0);
		boyfriendY = stepper('stage_bf_y', 170, 170, 10, 100, -2000, 2000, 0);
		opponentX = stepper('stage_opp_x', 10, 215, 10, 100, -2000, 2000, 0);
		opponentY = stepper('stage_opp_y', 170, 215, 10, 100, -2000, 2000, 0);
		girlfriendX = stepper('stage_gf_x', 10, 260, 10, 400, -2000, 2000, 0);
		girlfriendY = stepper('stage_gf_y', 170, 260, 10, 130, -2000, 2000, 0);

		hideGirlfriend = new FlxUICheckBox(10, 305, null, null, 'Hide Girlfriend', 150);
		hideGirlfriend.callback = function()
		{
			stageData.hide_girlfriend = hideGirlfriend.checked;
		};
		pixelStage = new FlxUICheckBox(170, 305, null, null, 'Pixel Stage', 150);
		pixelStage.callback = function()
		{
			stageData.isPixelStage = pixelStage.checked;
		};

		var saveButton:FlxButton = new FlxButton(10, 345, 'Save Stage JSON', function()
		{
			saveStage();
		});

		tab.add(new FlxText(10, 15, 0, 'Base Stage:', 14));
		tab.add(new FlxText(10, 62, 0, 'Stage Name / Directory:', 12));
		tab.add(new FlxText(10, 110, 0, 'Default Zoom:', 12));
		tab.add(new FlxText(170, 110, 0, 'Camera Speed:', 12));
		tab.add(new FlxText(10, 155, 0, 'Boyfriend X:', 12));
		tab.add(new FlxText(170, 155, 0, 'Boyfriend Y:', 12));
		tab.add(new FlxText(10, 200, 0, 'Opponent X:', 12));
		tab.add(new FlxText(170, 200, 0, 'Opponent Y:', 12));
		tab.add(new FlxText(10, 245, 0, 'Girlfriend X:', 12));
		tab.add(new FlxText(170, 245, 0, 'Girlfriend Y:', 12));
		tab.add(stageDropDown);
		tab.add(stageNameInput);
		tab.add(zoomStepper);
		tab.add(camSpeedStepper);
		tab.add(boyfriendX);
		tab.add(boyfriendY);
		tab.add(opponentX);
		tab.add(opponentY);
		tab.add(girlfriendX);
		tab.add(girlfriendY);
		tab.add(hideGirlfriend);
		tab.add(pixelStage);
		tab.add(saveButton);
		UI_box.addGroup(tab);
	}

	function addPluginsUI():Void
	{
		var tab:FlxUI = new FlxUI(null, UI_box);
		tab.name = 'Plugins';
		tab.add(new FlxText(10, 10, 0, 'Stage Editor Plugins', 18));
		tab.add(new FlxButton(10, 45, 'Plugins ON / OFF', function()
		{
			openSubState(new substates.EditorPluginsSubstate());
		}));

		var buttons:Array<Dynamic> = core.EditorPluginManager.getButtons('stage');
		var yPos:Float = 90;
		for (button in buttons)
		{
			if (yPos > 340)
				break;
			var id:String = Reflect.hasField(button, 'id') ? Std.string(Reflect.field(button, 'id')) : '';
			var label:String = Reflect.hasField(button, 'label') ? Std.string(Reflect.field(button, 'label')) : id;
			var pluginButton:FlxButton = new FlxButton(10, yPos, label, function()
			{
				core.EditorPluginManager.runButton(id);
			});
			tab.add(pluginButton);
			yPos += 40;
		}
		UI_box.addGroup(tab);
	}

	function refreshUI():Void
	{
		if (UI_box == null || stageData == null || stageDropDown == null)
			return;
		stageDropDown.selectedLabel = stageName;
		stageNameInput.text = stageData.directory == null ? stageName : Std.string(stageData.directory);
		zoomStepper.value = stageData.defaultZoom;
		camSpeedStepper.value = stageData.camera_speed;
		boyfriendX.value = stageData.boyfriend[0];
		boyfriendY.value = stageData.boyfriend[1];
		opponentX.value = stageData.opponent[0];
		opponentY.value = stageData.opponent[1];
		girlfriendX.value = stageData.girlfriend[0];
		girlfriendY.value = stageData.girlfriend[1];
		hideGirlfriend.checked = stageData.hide_girlfriend == true;
		pixelStage.checked = stageData.isPixelStage == true;
	}

	function saveStage():Void
	{
		var name:String = stageNameInput.text.trim();
		if (name.length == 0)
			name = stageName;
		stageName = name;
		stageData.directory = name;

		core.EditorPluginManager.triggerHook('stage', 'onStageSave', [stageData]);
		var data:String = Json.stringify(stageData, null, '\t');

		#if sys
		try
		{
			if (!FileSystem.exists(STAGES_FOLDER))
				FileSystem.createDirectory(STAGES_FOLDER);
			File.saveContent(STAGES_FOLDER + '/' + name + '.json', data);
			statusText.text = 'Saved $name to $STAGES_FOLDER';
			FlxG.sound.play(Paths.sound('confirmMenu'));
		}
		catch (e:Dynamic)
		{
			statusText.text = 'Could not save stage: $e';
			core.SafeMode.warn('Could not save the stage. Check the English message at the bottom of the editor.');
		}
		#else
		statusText.text = 'Saving stage JSON is only available in the Windows build.';
		core.SafeMode.warn('Stage saving is not available on this platform.');
		#end
	}

	override function getEvent(id:String, sender:Dynamic, data:Dynamic, ?params:Array<Dynamic>)
	{
		if (id == FlxUINumericStepper.CHANGE_EVENT && (sender is FlxUINumericStepper))
		{
			var nums:FlxUINumericStepper = cast sender;
			switch (nums.name)
			{
				case 'stage_zoom':
					stageData.defaultZoom = nums.value;
				case 'stage_cam_speed':
					stageData.camera_speed = nums.value;
				case 'stage_bf_x':
					stageData.boyfriend[0] = nums.value;
				case 'stage_bf_y':
					stageData.boyfriend[1] = nums.value;
				case 'stage_opp_x':
					stageData.opponent[0] = nums.value;
				case 'stage_opp_y':
					stageData.opponent[1] = nums.value;
				case 'stage_gf_x':
					stageData.girlfriend[0] = nums.value;
				case 'stage_gf_y':
					stageData.girlfriend[1] = nums.value;
			}
		}
		else if (id == FlxUIInputText.CHANGE_EVENT && (sender is FlxUIInputText))
		{
			if (sender == stageNameInput)
				stageData.directory = stageNameInput.text;
		}
		super.getEvent(id, sender, data, params);
	}

	override function update(elapsed:Float)
	{
		if (controls.BACK)
			exitEditor();
		super.update(elapsed);
	}
}
