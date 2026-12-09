-- World Funky editor plugin example (Lua).
function onCharacterEditorCreate()
	trace('Lua Motion Demo loaded in the Character Editor.')
end

function onStageEditorCreate()
	trace('Lua Motion Demo loaded in the Stage Editor.')
end

function onArrowPreset(name)
	trace('Lua arrow preset selected: ' .. name)
end
