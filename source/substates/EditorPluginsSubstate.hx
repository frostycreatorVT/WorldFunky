package substates;

import core.EditorPluginManager;

import flixel.FlxG;
import flixel.text.FlxText;
import flixel.util.FlxColor;

/**
 * In-editor Plugins ON/OFF panel. Safe Mode keeps broken plugin scripts from
 * closing the editor.
 */
class EditorPluginsSubstate extends MusicBeatSubstate
{
	var entries:Array<FlxText> = [];
	var curSelected:Int = 0;

	override function create()
	{
		var shade:FlxSprite = new FlxSprite().makeGraphic(FlxG.width, FlxG.height, 0xCC000000);
		shade.scrollFactor.set();
		add(shade);

		var title:FlxText = new FlxText(40, 30, FlxG.width - 80, 'EDITOR PLUGINS', 42);
		title.setFormat(Paths.font('vcr.ttf'), 42, 0x8CEBFF, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		add(title);

		EditorPluginManager.init();
		if (EditorPluginManager.plugins.length == 0)
		{
			var empty:FlxText = new FlxText(40, 105, FlxG.width - 80,
				'No plugins found.\n\nAdd a folder with plugin.json to the plugins/ directory,\nor mount a plugin pack as a .zip, .rar or .7z archive.', 22);
			empty.setFormat(Paths.font('vcr.ttf'), 22, FlxColor.WHITE, LEFT);
			add(empty);
		}
		else
		{
			for (i in 0...EditorPluginManager.plugins.length)
			{
				var plugin = EditorPluginManager.plugins[i];
				var label:FlxText = new FlxText(50, 105 + (i * 46), FlxG.width - 100,
					(plugin.enabled ? '[ON ]  ' : '[OFF]  ') + plugin.name + '  —  ' + plugin.description, 20);
				label.setFormat(Paths.font('vcr.ttf'), 20, FlxColor.WHITE, LEFT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
				label.borderSize = 1;
				entries.push(label);
				add(label);
			}
			changeSelection(0);
		}

		var help:FlxText = new FlxText(40, FlxG.height - 64, FlxG.width - 80,
			'UP / DOWN: select    ENTER: toggle ON/OFF    ESC: close', 18);
		help.setFormat(Paths.font('vcr.ttf'), 18, 0xFFFFCC66, CENTER);
		add(help);
		super.create();
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if (FlxG.keys.justPressed.ESCAPE || controls.BACK)
		{
			close();
			return;
		}
		if (entries.length == 0)
			return;
		if (FlxG.keys.justPressed.UP)
			changeSelection(-1);
		if (FlxG.keys.justPressed.DOWN)
			changeSelection(1);
		if (FlxG.keys.justPressed.ENTER || controls.ACCEPT)
		{
			var plugin = EditorPluginManager.plugins[curSelected];
			EditorPluginManager.setEnabled(plugin.id, !plugin.enabled);
			refresh();
			FlxG.sound.play(Paths.sound('scrollMenu'));
		}
	}

	function changeSelection(change:Int):Void
	{
		curSelected = (curSelected + change + entries.length) % entries.length;
		for (i in 0...entries.length)
			entries[i].color = i == curSelected ? 0xFFFFCC66 : FlxColor.WHITE;
	}

	function refresh():Void
	{
		for (i in 0...entries.length)
		{
			var plugin = EditorPluginManager.plugins[i];
			entries[i].text = (plugin.enabled ? '[ON ]  ' : '[OFF]  ') + plugin.name + '  —  ' + plugin.description;
		}
		changeSelection(0);
	}
}
