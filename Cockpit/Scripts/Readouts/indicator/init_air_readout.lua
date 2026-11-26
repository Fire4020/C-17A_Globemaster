-- Environmental panel readouts (SUPPLY PRESS, DISCH TEMP, SUPPLY / COMPT TEMP), placed by
dofile(LockOn_Options.common_script_path .. "devices_defs.lua")

indicator_type = indicator_types.COMMON
purposes       = {render_purpose.GENERAL}

page_subsets = {
	[1] = LockOn_Options.script_path .. "Readouts/indicator/air_readout_page.lua",
}
pages       = { {1} }
init_pageID = 1
