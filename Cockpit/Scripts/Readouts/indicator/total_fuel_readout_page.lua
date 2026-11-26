dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
SetScale(FOV)

local A  = GetAspect()
local sc = GetScale()

-- layout (nudge to fit)
local DIGITS   = 6
local DIGIT_H  = 0.29             -- lit digit height (FOV units)
local PITCH    = 0.28             -- digit to digit
local RIGHT_X  = 0.86             -- right edge of the last digit
local ROW_Y    = 0.055
local LOW_X, LOW_Y = 1.55, 0.0
local CELL_H   = DIGIT_H / 0.78
local CELL_W   = DIGIT_H * 0.65 / 0.8125
local GAP      = PITCH - CELL_W
local SEG      = {CELL_H * sc, CELL_W * sc, GAP * sc, 0}
local GHOST    = true             -- dim unlit "888888" behind the digits

local root = CreateElement "ceSimple"
root.name           = "tfi_root"
root.element_params = {"FUEL_READOUT_POWER"}
root.controllers    = {{"parameter_in_range", 0, 0.5, 1.5}}
Add(root)

local function digits(name, font, value, param)
	local t = CreateElement "ceStringPoly"
	t.name           = name
	t.material       = font
	t.stringdefs     = SEG
	t.alignment      = "RightCenter"
	t.init_pos       = {RIGHT_X, ROW_Y * A, 0}
	t.additive_alpha = true
	t.use_mipfilter  = true
	t.parent_element = "tfi_root"
	if param then
		t.element_params = {param, "FUEL_RO_VALID"}
		t.controllers    = {{"text_using_parameter", 0, 0}, {"parameter_in_range", 1, 0.5, 1.5}}
		t.formats        = {"%.0f"}
	else
		t.value = value
	end
	Add(t)
end
if GHOST then digits("tfi_ghost", "seg_ghost", string.rep("8", DIGITS)) end
digits("tfi_val", "seg_grey", nil, "FUEL_TOTAL_LB")     -- light grey, as the AFCS windows

-- LOW light (amber)
local h = DIGIT_H * 0.8
local low = CreateElement "ceStringPoly"
low.name           = "tfi_low"
low.material       = "mfd_amber"
low.stringdefs     = {h / 0.625 * sc, h / 0.625 * 0.5 * sc, 0.1 * h * sc, 0}
low.alignment      = "CenterCenter"
low.init_pos       = {LOW_X, LOW_Y * A, 0}
low.value          = "LOW"
low.additive_alpha = true
low.parent_element = "tfi_root"
low.element_params = {"FUEL_LOW"}
low.controllers    = {{"parameter_in_range", 0, 0.5, 1.5}}
Add(low)
