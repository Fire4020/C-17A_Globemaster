-- Hydraulic panel readouts, 7-segment LEDs (values: Systems/hyd_system.lua)
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
SetScale(FOV)

local sc = GetScale()

-- layout
local Y_TOP, Y_PRESS = 0.280, -0.356
local WINDOWS = {
	-- TEMP degC (3 digits: "-20" .. "120")
	{param = "HYD_RO_TEMP_1", x = -0.785, y = Y_TOP, n = 3},
	{param = "HYD_RO_TEMP_2", x = -0.301, y = Y_TOP, n = 3},
	{param = "HYD_RO_TEMP_3", x =  0.182, y = Y_TOP, n = 3},
	{param = "HYD_RO_TEMP_4", x =  0.676, y = Y_TOP, n = 3},
	-- QTY GAL ("9.0"): tenths, 2 digits + point
	{param = "HYD_RO_QTY10_1",  x = -0.554, y = Y_TOP, n = 2, fmt = "%02.0f", point = true},
	{param = "HYD_RO_QTY10_2",  x = -0.068, y = Y_TOP, n = 2, fmt = "%02.0f", point = true},
	{param = "HYD_RO_QTY10_3",  x =  0.417, y = Y_TOP, n = 2, fmt = "%02.0f", point = true},
	{param = "HYD_RO_QTY10_4",  x =  0.913, y = Y_TOP, n = 2, fmt = "%02.0f", point = true},
	-- PRESS PSI (4 digits)
	{param = "HYD_RO_PRESS_1", x = -0.667, y = Y_PRESS, n = 4},
	{param = "HYD_RO_PRESS_2", x = -0.179, y = Y_PRESS, n = 4},
	{param = "HYD_RO_PRESS_3", x =  0.314, y = Y_PRESS, n = 4},
	{param = "HYD_RO_PRESS_4", x =  0.889, y = Y_PRESS, n = 4},
}
local INVALID_BELOW = -9000
local DIGIT_H = 0.039             -- lit digit height (windows ~0.075 high)
local CELL_H  = DIGIT_H / 0.78
local CELL_W  = DIGIT_H * 0.65 / 0.8125
local GAP     = DIGIT_H * 1.2 - CELL_W
local PITCH   = CELL_W + GAP
local SEG     = {CELL_H * sc, CELL_W * sc, GAP * sc, 0}   -- {cell h, cell w, gap, line gap} m
local GHOST   = true              -- dim unlit "888" behind the digits

-- power gate
local root = CreateElement "ceSimple"
root.name           = "hyd_ro_root"
root.element_params = {"HYD_RO_POWER"}
root.controllers    = {{"parameter_in_range", 0, 0.5, 1.5}}
Add(root)

local function digits(name, x, y, font, value, param, fmt)
	local t = CreateElement "ceStringPoly"
	t.name           = name
	t.material       = font
	t.stringdefs     = SEG
	t.alignment      = "RightCenter"
	t.init_pos       = {x, y, 0}
	t.additive_alpha = true
	t.use_mipfilter  = true
	t.parent_element = "hyd_ro_root"
	if param and value then
		t.value          = value
		t.element_params = {param}
		t.controllers    = {{"parameter_in_range", 0, -1e9, INVALID_BELOW}}
	elseif param then
		t.element_params = {param}
		t.controllers    = {{"text_using_parameter", 0, 0}, {"parameter_in_range", 0, INVALID_BELOW, 1e9}}
		t.formats        = {fmt or "%.0f"}
	else
		t.value = value
	end
	Add(t)
end

-- DIGIT knob dimming
local DIM_PAD_X, DIM_PAD_Y = 0.8, 0.35
local function digit_dim(x1, y1, x2, y2, parent)
	for k = 1, 5 do
		local e = CreateElement "ceMeshPoly"
		e.name           = parent .. "_dim_" .. x1 .. "_" .. y1 .. "_" .. k
		e.primitivetype  = "triangles"
		local px, py = DIM_PAD_X * CELL_W, DIM_PAD_Y * CELL_H   -- out to the window's edges
		e.vertices       = {{x1 - px, y1 - py}, {x1 - px, y2 + py}, {x2 + px, y2 + py}, {x2 + px, y1 - py}}
		e.indices        = {0, 1, 2, 0, 2, 3}
		e.material       = (k == 5) and "ro_black" or "ro_dim"
		e.additive_alpha = false
		e.element_params = {"LIGHT_OVHD_DIGIT_STEP"}
		e.controllers    = {{"parameter_in_range", 0, k - 0.5, 99}}
		e.parent_element = parent
		Add(e)
	end
end

for i, w in ipairs(WINDOWS) do
	local right = w.x + w.n * PITCH / 2 - GAP / 2
	if GHOST then digits("hyd_ro_ghost_" .. i, right, w.y, "seg_ghost", string.rep("8", w.n)) end
	digits("hyd_ro_val_" .. i, right, w.y, "seg_green", nil, w.param, w.fmt)
	digits("hyd_ro_dash_" .. i, right, w.y, "seg_green", string.rep("-", w.n), w.param)
	if w.point then digits("hyd_ro_point_" .. i, right + CELL_W * 4 / 64 + GAP / 2, w.y, "seg_green", ". ") end
end
-- DIGIT dimming over each window's digits (after the digits)
for i, w in ipairs(WINDOWS) do
	local right = w.x + w.n * PITCH / 2 - GAP / 2
	digit_dim(right - w.n * PITCH, w.y - CELL_H / 2, right + GAP / 2, w.y + CELL_H / 2, "hyd_ro_root")
end
