dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
SetScale(FOV)

local A  = GetAspect()
local sc = GetScale()

local DIGITS_X = 0.80
local ROW_Y    = -0.06            -- vertical centre (FOV units)
local CAPS     = 0.42             -- character height (FOV units)
local WIN      = {x1 = -0.96, x2 = 0.96, y1 = -0.61, y2 = 0.49}   -- the window (dimming layers)
local SEG      = {CAPS / 0.625 * sc, CAPS / 0.625 * 0.5 * sc, 0.06 * CAPS * sc, 0}
local FONT     = "afcs_lcd"

local root = CreateElement "ceSimple"
root.name           = "ldg_alt_root"
root.element_params = {"PRESS_LDG_SHOW"}
root.controllers    = {{"parameter_in_range", 0, 0.5, 1.5}}
Add(root)

local t = CreateElement "ceStringPoly"
t.name           = "ldg_alt_value"
t.material       = FONT
t.stringdefs     = SEG
t.alignment      = "RightCenter"
t.init_pos       = {DIGITS_X, ROW_Y, 0}
t.additive_alpha = true
t.use_mipfilter  = true
t.parent_element = root.name
t.element_params = {"PRESS_LDG_ALT"}
t.controllers    = {{"text_using_parameter", 0, 0}}
t.formats        = {"%.0f"}
Add(t)

for k = 1, 5 do
	local e = CreateElement "ceMeshPoly"
	e.name           = "ldg_alt_dim_" .. k
	e.primitivetype  = "triangles"
	e.vertices       = {{WIN.x1, WIN.y1}, {WIN.x1, WIN.y2}, {WIN.x2, WIN.y2}, {WIN.x2, WIN.y1}}
	e.indices        = {0, 1, 2, 0, 2, 3}
	e.material       = (k == 5) and "ro_black" or "ro_dim"
	e.additive_alpha = false
	e.element_params = {"LIGHT_PED_DIGIT_STEP"}
	e.controllers    = {{"parameter_in_range", 0, k - 0.5, 99}}
	e.parent_element = root.name
	Add(e)
end
