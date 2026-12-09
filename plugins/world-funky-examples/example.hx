// World Funky editor plugin example (HScript).
// Functions are called by the editor through EditorPluginManager.

function onChartingCreate()
{
	trace('World Funky Examples plugin loaded in the Chart Editor.');
}

function onButton(id:String)
{
	trace('Example editor button pressed: ' + id);
}

function onEffectsPreset(name:String)
{
	trace('Example effect preset selected: ' + name);
}

function onArrowPreset(name:String)
{
	trace('Example arrow preset selected: ' + name);
}
