-- Fuel tank quantity readouts (1-4 TANK), one display across all four windows
dofile(LockOn_Options.common_script_path .. "devices_defs.lua")

indicator_type = indicator_types.COMMON
purposes       = {render_purpose.GENERAL}

page_subsets = {
	[1] = LockOn_Options.script_path .. "Readouts/indicator/fuel_readout_page.lua",
}
pages       = { {1} }
init_pageID = 1
