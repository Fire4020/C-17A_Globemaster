-- C-17A special options (Options > Special > C-17A)
local DbOption = require('Options.DbOption')
local i18n     = require('i18n')
local _        = i18n.ptranslate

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
}
