-- CNC (right / copilot) display
dofile(LockOn_Options.common_script_path .. "devices_defs.lua")

indicator_type = indicator_types.COMMON
purposes       = {render_purpose.GENERAL}

page_subsets = {
	[1] = LockOn_Options.script_path .. "CNC/indicator/cnc_page_r.lua"
}
pages       = { {1} }
init_pageID = 1
