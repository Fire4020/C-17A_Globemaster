-- Fuel tank quantity readouts: 1 TANK
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
SetScale(FOV)

local A  = GetAspect()
local sc = GetScale()

-- layout
local TANKS = {
	{param = "FUEL_RO_TANK_1", center_x = -0.845},
	{param = "FUEL_RO_TANK_2", center_x = -0.405},
	{param = "FUEL_RO_TANK_3", center_x =  0.425},
	{param = "FUEL_RO_TANK_4", center_x =  0.850},
}
local DIGITS   = 5
local WINDOW_W = 0.30             -- width of one tank window (FOV x units)
local ROW_Y    = 0.0
local DIGIT_H  = WINDOW_W * 0.85 / (DIGITS * 1.2 - 0.55)   -- lit digit height
local CELL_H   = DIGIT_H / 0.78
local CELL_W   = DIGIT_H * 0.65 / 0.8125
local GAP      = DIGIT_H * 1.2 - CELL_W
local SEG      = {CELL_H * sc, CELL_W * sc, GAP * sc, 0}

local GHOST    = true             -- dim unlit "88888" behind the digits
local INVALID_BELOW = -9000

-- power gate
local root = CreateElement "ceSimple"
root.name           = "fuel_ro_root"
root.element_params = {"FUEL_READOUT_POWER"}
root.controllers    = {{"parameter_in_range", 0, 0.5, 1.5}}
Add(root)

local function digits(name, x, font, value, param)
	local t = CreateElement "ceStringPoly"
	t.name           = name
	t.material       = font
	t.stringdefs     = SEG
	t.alignment      = "CenterCenter"
	t.init_pos       = {x, ROW_Y * A, 0}
	t.additive_alpha = true
	t.use_mipfilter  = true
	t.parent_element = "fuel_ro_root"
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

for i, tk in ipairs(TANKS) do
	if GHOST then digits("fuel_ro_ghost_" .. i, tk.center_x, "seg_ghost", string.rep("8", DIGITS)) end
	digits("fuel_ro_val_" .. i, tk.center_x, "seg_green", nil, tk.param)
	digits("fuel_ro_dash_" .. i, tk.center_x, "seg_green", string.rep("-", DIGITS), tk.param)
end
-- DIGIT dimming over each window's digits (after the digits)
for i, tk in ipairs(TANKS) do
	local hw = DIGITS * (CELL_W + GAP) / 2
	digit_dim(tk.center_x - hw, ROW_Y * A - CELL_H / 2, tk.center_x + hw, ROW_Y * A + CELL_H / 2, "fuel_ro_root")
end
