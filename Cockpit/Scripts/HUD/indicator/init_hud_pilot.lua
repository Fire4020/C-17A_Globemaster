-- Pilot HUD
dofile(LockOn_Options.common_script_path .. "devices_defs.lua")

indicator_type = indicator_types.COLLIMATOR
purposes       = {render_purpose.GENERAL, render_purpose.HUD_ONLY_VIEW}

shaderLineParamsUpdatable  = true
shaderLineDefaultThickness = 1.1
shaderLineDefaultFuzziness = 0.65
shaderLineDrawAsWire       = false
shaderLineUseSpecularPass  = false

dynamically_update_geometry = false

page_subsets = {
	[1] = LockOn_Options.script_path .. "HUD/indicator/hud_page.lua",
}
pages       = { {1} }
init_pageID = 1
