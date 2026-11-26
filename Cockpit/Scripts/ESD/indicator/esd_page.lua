-- Engine Standby Display (MSFS C-17 manual 3.1.3): a low-power LCD that shows the engines
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
SetScale(FOV)

local A  = GetAspect()
local sc = GetScale()

-- layout (fractions of A)
local SIZE   = 1.0                         -- scales all text
local COL_X  = {-0.78, -0.44, 0.44, 0.78}  -- engine columns (centre of each number)
local ROW_Y  = {top = 0.66, n2 = 0.22, egt = -0.20, n1 = -0.62}
local FONT   = "esd_lcd"                   -- light grey LCD digits (materials.lua)
local FONT_D = "esd_lcd_dim"               -- the small labels

local function def(caps)
	local h = caps * A / 0.625
	return {h * sc, h * 0.5 * sc, 0.10 * caps * A * sc, 0}
end
local BIG   = def(0.21 * SIZE)             -- engine values
local EPRD  = def(0.15 * SIZE)             -- EPR values (4 characters: 1.47)
local MED   = def(0.19 * SIZE)             -- RTG value / mode
local SMALL = def(0.12 * SIZE)             -- labels

-- helpers
local root = CreateElement "ceSimple"
root.name           = "esd_root"
root.element_params = {"ESD_POWER"}
root.controllers    = {{"parameter_in_range", 0, 0.5, 1.5}}
Add(root)

local n = 0
local function text(value, x, y, d, font, align, params, ctl, fmt)
	n = n + 1
	local t = CreateElement "ceStringPoly"
	t.name           = "esd_txt_" .. n
	t.material       = font
	t.stringdefs     = d
	t.alignment      = align or "CenterCenter"
	t.init_pos       = {x, y * A, 0}
	t.additive_alpha = true
	t.use_mipfilter  = true
	t.parent_element = "esd_root"
	if params then
		t.element_params = params
		t.controllers    = ctl
	end
	if fmt then t.formats = {fmt} else t.value = value end
	Add(t)
end
local function ptext(param, fmt, x, y, d, cond)
	local params = {param}
	local ctl = {{"text_using_parameter", 0, 0}}
	if cond then params[2] = cond[1]; ctl[2] = {"parameter_in_range", 1, cond[2], cond[3]} end
	text(nil, x, y, d, FONT, "CenterCenter", params, ctl, fmt)
end

-- top line
text("RTG", -0.66, ROW_Y.top, SMALL, FONT_D, "RightCenter")
ptext("EPR_RATING", "%.2f", -0.44, ROW_Y.top, MED)
text("MODE", 0.28, ROW_Y.top, SMALL, FONT_D, "RightCenter")
local MODES = {"MAX", "INT", "MCT", "DRT", "MAN"}
for i, m in ipairs(MODES) do
	text(m, 0.48, ROW_Y.top, MED, FONT, "CenterCenter", {"ESD_MODE"}, {{"parameter_in_range", 0, i - 0.5, i + 0.5}})
end
-- engine rows
for e = 1, 4 do
	local x = COL_X[e]
	ptext("ENG_N2_" .. e, "%.0f", x, ROW_Y.n2, BIG, {"ESD_SEL", 0.5, 1.5})
	ptext("EPR_" .. e,    "%.2f", x, ROW_Y.n2, EPRD, {"ESD_SEL", 1.5, 2.5})
	ptext("ENG_EGT_" .. e, "%.0f", x, ROW_Y.egt, BIG)
	ptext("ENG_N1_" .. e,  "%.0f", x, ROW_Y.n1, BIG)
end
-- centre labels
text("N2",  0, ROW_Y.n2 + 0.08, SMALL, FONT_D)
text("EPR", 0, ROW_Y.n2 - 0.07, SMALL, FONT_D)
text("EGT", 0, ROW_Y.egt, SMALL, FONT_D)
text("N1",  0, ROW_Y.n1, SMALL, FONT_D)
