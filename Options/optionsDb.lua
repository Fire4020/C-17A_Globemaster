-- C-17A special options (Options > Special > C-17A)
local DbOption = require('Options.DbOption')
local i18n     = require('i18n')
local _        = i18n.ptranslate

pcall(function()
	local dir = rawget(_G, "modulelocation")
	if type(dir) ~= "string" then return end
	local f = loadfile(dir .. "/Options/c17_hook_loader.lua")
	if f then pcall(f, dir) end
end)

return
{
	PaperWheelMode  = DbOption.new():setValue(0):combo({
		DbOption.Item(_('Tap (press to open, press to choose)')):Value(0),
		DbOption.Item(_('Hold (hold to open, release to choose)')):Value(1),
	}),
	PaperHeadSelect = DbOption.new():setValue(1):combo({
		DbOption.Item(_('Head (look at an item)')):Value(1),
		DbOption.Item(_('Keys only')):Value(0),
	}),
	CrewChief = DbOption.new():setValue(1):combo({
		DbOption.Item(_('Animated (walks round, pulls the chocks)')):Value(1),
		DbOption.Item(_('Off (chocks removed at once)')):Value(0),
	}),
	HeadBob = DbOption.new():setValue(50):combo({
		DbOption.Item(_('Full')):Value(100),
		DbOption.Item(_('Light')):Value(50),
		DbOption.Item(_('Off')):Value(0),
	}),
}
