-- Mission Computer Display 3 (copilot, lower)
dofile(LockOn_Options.common_script_path .. "devices_defs.lua")

indicator_type = indicator_types.COMMON
purposes       = {render_purpose.GENERAL}

MCD_N = 3
page_subsets = {
	[1] = LockOn_Options.script_path .. "MCD/indicator/mcd_page_3.lua",
}
pages       = { {1} }
init_pageID = 1
