-- APU readout: % RPM (top window) and EGT degC (bottom window), 7-segment LED digits
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
SetScale(FOV)

local A  = GetAspect()
local sc = GetScale()

-- layout
local ROWS = {
	{param = "APU_RPM_READOUT", y =  0.565 * A},   -- top window: % RPM
	{param = "APU_EGT_READOUT", y = -0.585 * A},   -- bottom window: EGT degC
}
local DIGITS  = 3                 -- digits per window
local RIGHT_X = 0.80              -- right edge of the last digit
local DIGIT_H = 0.40 * A          -- lit digit height
local CELL_H  = DIGIT_H / 0.78
local CELL_W  = DIGIT_H * 0.65 / 0.8125
local GAP     = DIGIT_H * 1.2 - CELL_W
local SEG     = {CELL_H * sc, CELL_W * sc, GAP * sc, 0}   -- {cell h, cell w, gap, line gap} m

local GHOST   = true

-- power gate
local root = CreateElement "ceSimple"
root.name           = "apu_ro_root"
root.element_params = {"APU_READOUT_POWER"}
root.controllers    = {{"parameter_in_range", 0, 0.5, 1.5}}
Add(root)

local function digits(name, y, font, value, param)
	local t = CreateElement "ceStringPoly"
	t.name           = name
	t.material       = font
	t.stringdefs     = SEG
	t.alignment      = "RightCenter"
	t.init_pos       = {RIGHT_X, y, 0}
	t.additive_alpha = true
	t.use_mipfilter  = true
	t.parent_element = "apu_ro_root"
	if param then
		t.element_params = {param}
		t.controllers    = {{"text_using_parameter", 0, 0}}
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

for i, r in ipairs(ROWS) do
	if GHOST then digits("apu_ro_ghost_" .. i, r.y, "seg_ghost", string.rep("8", DIGITS)) end
	digits("apu_ro_val_" .. i, r.y, "seg_green", nil, r.param)
end
-- DIGIT dimming over each window's digits (after the digits)
for i, r in ipairs(ROWS) do
	digit_dim(RIGHT_X - DIGITS * (CELL_W + GAP), r.y - CELL_H / 2, RIGHT_X + GAP / 2, r.y + CELL_H / 2, "apu_ro_root")
end
