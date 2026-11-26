-- CMDS Control Display Unit display (TO 1C-17A-1 Figure 1-227, items 2, 4 and 5)
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
SetScale(FOV)

local A  = GetAspect()
local sc = GetScale()

-- layout (tune in game)
local STATUS_Y = 0.50
local INV_Y    = -0.50
local STATUS = {                         -- window centre x, text, font
	{x = -0.69, text = "NO GO",        font = "mws_amber"},
	{x = -0.33, text = "GO",           font = "mws_green", param = "CMDS_GO"},
	{x =  0.49, text = "DISPENSE RDY", font = "mws_green", param = "CMDS_RDY"},
}
STATUS[1].param = "CMDS_NOGO"
local FIELD_X  = {-0.675, -0.211, 0.253, 0.738}   -- inventory field centres: O1, O2, CH, FL
local FIELD_W  = 0.36                    -- one field's width (4 characters)
local CAPS_ST  = 0.42                    -- letter height, STATUS (fraction of A)
local CAPS_INV = 0.50                    -- letter height, inventory (fraction of A)
local FONT_INV = "mws_green"

local function def(caps)
	local h = caps * A / 0.625
	return {h * sc, h * 0.5 * sc, 0.10 * caps * A * sc, 0}
end

local root = CreateElement "ceSimple"
root.name           = "cmds_root"
root.element_params = {"CMDS_DISP"}
root.controllers    = {{"parameter_in_range", 0, 0.5, 2.5}}
Add(root)

local n = 0
local function text(t)
	n = n + 1
	local e = CreateElement "ceStringPoly"
	e.name           = "cmds_txt_" .. n
	e.material       = t.font
	e.stringdefs     = t.def
	e.alignment      = t.align or "CenterCenter"
	e.init_pos       = {t.x, t.y * A, 0}
	e.additive_alpha = true
	e.use_mipfilter  = true
	e.parent_element = "cmds_root"
	e.element_params = t.params
	e.controllers    = t.ctl
	if t.fmt then e.formats = {t.fmt} else e.value = t.value end
	Add(e)
end

-- STATUS legends
local DST = def(CAPS_ST)
for _, s in ipairs(STATUS) do
	text{x = s.x, y = STATUS_Y, value = s.text, font = s.font, def = DST,
	     params = {s.param}, ctl = {{"parameter_in_range", 0, 0.5, 1.5}}}
end

local DINV = def(CAPS_INV)
local CHAR = (CAPS_INV * A / 0.625) * 0.5 + 0.10 * CAPS_INV * A      -- one character's pitch
for i = 1, 4 do
	local right = FIELD_X[i] + FIELD_W / 2
	local left  = FIELD_X[i] - FIELD_W / 2
	local q, lo = "CMDS_Q" .. i, "CMDS_LO" .. i
	text{x = right, y = INV_Y, font = FONT_INV, def = DINV, align = "RightCenter", fmt = "%.0f",
	     params = {"CMDS_DISP", q},
	     ctl = {{"parameter_in_range", 0, 0.5, 1.5}, {"parameter_in_range", 1, -0.5, 1e6},
	            {"text_using_parameter", 1, 0}}}
	-- "Lo"
	text{x = left, y = INV_Y, value = "Lo", font = FONT_INV, def = DINV, align = "LeftCenter",
	     params = {"CMDS_DISP", lo},
	     ctl = {{"parameter_in_range", 0, 0.5, 1.5}, {"parameter_in_range", 1, 0.5, 1.5}}}
	-- BIT: every segment
	text{x = right, y = INV_Y, value = "8888", font = FONT_INV, def = DINV, align = "RightCenter",
	     params = {"CMDS_DISP"}, ctl = {{"parameter_in_range", 0, 1.5, 2.5}}}
end
