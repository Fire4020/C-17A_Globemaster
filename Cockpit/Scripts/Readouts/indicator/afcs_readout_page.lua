dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
SetScale(FOV)

local A  = GetAspect()
local sc = GetScale()

local ROW_Y   = -0.001
local CAPS    = 0.052             -- character height (FOV units)
local SEG     = {CAPS / 0.625 * sc, CAPS / 0.625 * 0.41 * sc, 0.06 * CAPS * sc, 0}
local FONT    = "afcs_lcd"

local MACH, THR = "AFCS_SPD_MACH", "AFCS_THR"
local WIN = {
	{name = "ias_thr",  x = -0.44, param = "SPD_SEL",         fmt = "%.0fTHR",   gate = {{MACH, -0.5, 0.5}, {THR, 0.5, 1.5}}},
	{name = "ias",      x = -0.44, param = "SPD_SEL",         fmt = "%.0f",      gate = {{MACH, -0.5, 0.5}, {THR, -0.5, 0.5}}},
	{name = "mach_thr", x = -0.44, param = "AFCS_MACH_X1000", fmt = "%03.0fTHR", gate = {{MACH, 0.5, 1.5}, {THR, 0.5, 1.5}}},
	{name = "mach",     x = -0.44, param = "AFCS_MACH_X1000", fmt = "%03.0f",    gate = {{MACH, 0.5, 1.5}, {THR, -0.5, 0.5}}},
	{name = "path",     x = -0.893, param = "AFCS_APPR_PATH", fmt = "%.1f", align = "CenterCenter", wscale = 0.8},
	{name = "hdg",      x = -0.11, param = "HDG_SEL",         fmt = "%03.0fM"},                             -- HDG (M: magnetic)
	{name = "vs_up",    x =  0.54, param = "AFCS_VS_ABS",     fmt = "UP %.0f",   gate = {{"AFCS_VS_DIR", 0.5, 1.5}}},   -- VERT SPD
	{name = "vs_dn",    x =  0.54, param = "AFCS_VS_ABS",     fmt = "DN %.0f",   gate = {{"AFCS_VS_DIR", -1.5, -0.5}}},
	{name = "vs_0",     x =  0.54, param = "AFCS_VS_ABS",     fmt = "%.0f",      gate = {{"AFCS_VS_DIR", -0.5, 0.5}}},
	{name = "alt",      x =  0.885, param = "ALT_SEL",        fmt = "%.0f"},                                -- ALT
}

local root = CreateElement "ceSimple"
root.name           = "afcs_ro_root"
root.element_params = {"LEFT_AC_BUS"}
root.controllers    = {{"parameter_in_range", 0, 0.5, 1.5}}
Add(root)

for _i, w in ipairs(WIN) do
	local t = CreateElement "ceStringPoly"
	t.name           = "afcs_ro_" .. w.name
	t.material       = FONT
	t.stringdefs     = w.wscale and {SEG[1], SEG[2] * w.wscale, SEG[3] * w.wscale, SEG[4]} or SEG
	t.alignment      = w.align or "RightCenter"
	t.init_pos       = {w.x, ROW_Y, 0}
	t.additive_alpha = true
	t.use_mipfilter  = true
	t.parent_element = root.name
	local ep, ctl = {w.param}, {{"text_using_parameter", 0, 0}}
	for g, gt in ipairs(w.gate or {}) do
		ep[g + 1]  = gt[1]
		ctl[g + 1] = {"parameter_in_range", g, gt[2], gt[3]}
	end
	t.element_params = ep
	t.controllers    = ctl
	t.formats        = {w.fmt}
	Add(t)
end

-- DIGIT knob dimming
local CELL = SEG[2] / sc + SEG[3] / sc
local DIM_WIN = {
	{x1 = -0.44 - 7 * CELL, x2 = -0.44 + CELL},          -- MACH/IAS
	{x1 = -0.95, x2 = -0.84},                            -- APPR PATH (its narrow window)
	{x1 = -0.11 - 5 * CELL, x2 = -0.11 + CELL},          -- HDG
	{x1 =  0.54 - 8 * CELL, x2 =  0.54 + CELL},          -- VERT SPD
	{x1 =  0.885 - 6 * CELL, x2 = 0.885 + CELL},         -- ALT
}
local DIM_H = CAPS * 1.1
for i, w in ipairs(DIM_WIN) do
	for k = 1, 5 do
		local e = CreateElement "ceMeshPoly"
		e.name           = "afcs_ro_dim_" .. i .. "_" .. k
		e.primitivetype  = "triangles"
		e.vertices       = {{w.x1, ROW_Y - DIM_H}, {w.x1, ROW_Y + DIM_H},
		                    {w.x2, ROW_Y + DIM_H}, {w.x2, ROW_Y - DIM_H}}
		e.indices        = {0, 1, 2, 0, 2, 3}
		e.material       = (k == 5) and "ro_black" or "ro_dim"
		e.additive_alpha = false
		e.element_params = {"LIGHT_GLARE_DIGIT_STEP"}
		e.controllers    = {{"parameter_in_range", 0, k - 0.5, 99}}
		e.parent_element = root.name
		Add(e)
	end
end
