-- Environmental panel readouts, 3-digit 7-segment LEDs (values: Systems/air_system.lua)
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
SetScale(FOV)

local sc = GetScale()

-- layout
local WINDOWS = {
	{param = "AIR_RO_SUP_PRESS_L", x = -0.663, y = -0.008},   -- SUPPLY PRESS PSI (left)
	{param = "AIR_RO_SUP_PRESS_R", x =  0.990, y = -0.006},   -- SUPPLY PRESS PSI (right)
	{param = "AIR_RO_DISCH_T_L", x = -0.279, y = -0.208},   -- L PACK DISCH TEMP F
	{param = "AIR_RO_DISCH_T_R", x =  0.458, y = -0.209},   -- R PACK DISCH TEMP F
	{param = "AIR_RO_SUP_T_1", x = -0.675, y = -0.428},   -- FLT COMPT SUPPLY TEMP
	{param = "AIR_RO_COMPT_T_1", x = -0.672, y = -0.610},   -- FLT COMPT COMPT TEMP
	{param = "AIR_RO_SUP_T_2", x = -0.030, y = -0.429},   -- CREW REST SUPPLY TEMP
	{param = "AIR_RO_COMPT_T_2", x = -0.029, y = -0.609},   -- CREW REST COMPT TEMP
	{param = "AIR_RO_SUP_T_3", x =  0.644, y = -0.428},   -- CARGO SUPPLY TEMP
	{param = "AIR_RO_COMPT_T_3", x =  0.645, y = -0.610},   -- CARGO COMPT TEMP
}
local INVALID_BELOW = -9000
local DIGITS  = 3
local DIGIT_H = 0.044
local CELL_H  = DIGIT_H / 0.78
local CELL_W  = DIGIT_H * 0.65 / 0.8125
local GAP     = DIGIT_H * 1.2 - CELL_W
local SEG     = {CELL_H * sc, CELL_W * sc, GAP * sc, 0}   -- {cell h, cell w, gap, line gap} m
local GHOST   = true              -- dim unlit "888" behind the digits

-- power gate
local root = CreateElement "ceSimple"
root.name           = "air_ro_root"
root.element_params = {"AIR_RO_POWER"}
root.controllers    = {{"parameter_in_range", 0, 0.5, 1.5}}
Add(root)

local function digits(name, x, y, font, value, param)
	local t = CreateElement "ceStringPoly"
	t.name           = name
	t.material       = font
	t.stringdefs     = SEG
	t.alignment      = "RightCenter"
	t.init_pos       = {x, y, 0}
	t.additive_alpha = true
	t.use_mipfilter  = true
	t.parent_element = "air_ro_root"
	if param and value then
		t.value          = value
		t.element_params = {param}
		t.controllers    = {{"parameter_in_range", 0, -1e9, INVALID_BELOW}}
	elseif param then
		t.element_params = {param}
		t.controllers    = {{"text_using_parameter", 0, 0}, {"parameter_in_range", 0, INVALID_BELOW, 1e9}}
		t.formats        = {"%.0f"}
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
	if GHOST then digits("air_ro_ghost_" .. i, w.x, w.y, "seg_ghost", string.rep("8", DIGITS)) end
	digits("air_ro_val_" .. i, w.x, w.y, "seg_green", nil, w.param)
	digits("air_ro_dash_" .. i, w.x, w.y, "seg_green", string.rep("-", DIGITS), w.param)
end
-- DIGIT dimming over each window's digits (after the digits)
for i, w in ipairs(WINDOWS) do
	digit_dim(w.x - DIGITS * (CELL_W + GAP), w.y - CELL_H / 2, w.x + GAP / 2, w.y + CELL_H / 2, "air_ro_root")
end
