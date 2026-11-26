-- MFD 4 (copilot outboard)
dofile(LockOn_Options.common_script_path .. "devices_defs.lua")

indicator_type = indicator_types.COMMON
purposes       = {render_purpose.GENERAL}

local path = LockOn_Options.script_path .. "MFD/indicator/pages_mfd4/"
page_subsets = {
	[1] = path .. "mfd_epr_page.lua",
	[2] = path .. "mfd_eng_page.lua",
	[3] = path .. "mfd_eng_oil_page.lua",
	[4] = path .. "mfd_cfg_page.lua",
	[5] = path .. "mfd_nd_page.lua",
	[6] = path .. "mfd_ndmap_page.lua",
	[7] = path .. "mfd_ppi_page.lua",
	[8] = path .. "mfd_pfd_page.lua",
	[9] = path .. "mfd_testfmt_page.lua",
	[10] = path .. "mfd_ppiske_page.lua",
	[11] = path .. "mfd_tcas_page.lua",          -- PPI TCAS (page 11, Systems/tcas.lua)
	[13] = path .. "mfd_chart_page.lua",         -- ND CHART (page 13, Systems/mfcp.lua)
	[12] = path .. "mfd_dim_page.lua",           -- brightness: drawn last, over every page
}
pages       = { {1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 12} }
init_pageID = 1
