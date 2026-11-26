-- MFD ENGINE OIL page (ENG page 3): PRESS PSI, TEMP degC, QTY QTS arc gauges per engine
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
MFD_PREFIX  = "mfd_oil"
MFD_PAGE_ID = 3
dofile(LockOn_Options.script_path .. "MFD/indicator/mfd_common.lua")
local A = MFD_A

local SIZE  = 1.0
local R     = 0.185 * SIZE
local O = {r = R, w = 0.011 * SIZE, a0 = 205, sweep = 170, rot_sign = -1,
           val_def = mfd_textdef(0.052 * SIZE)}
local COL_X = {-0.76, -0.31, 0.31, 0.76}
local LBL   = mfd_textdef(0.045 * SIZE)
local LINE  = 0.075 * SIZE

local ROWS = {
	{y =  0.36, g = {param = "ENG_OIL_PRESS", max = 250, marks = {{70, "red"}}},                  l = {"PRESS", "PSI"}},
	{y = -0.02, g = {param = "ENG_OIL_TEMP",  max = 200, marks = {{163, "amber"}, {177, "red"}}}, l = {"TEMP", "C"}, deg = true},
	{y = -0.39, g = {param = "ENG_OIL_QTY",   max = 23,  marks = {{4, "amber"}}},                 l = {"QTY", "QTS"}},
}
local FUEL_Y = -0.66

mfd_text("ENGINE OIL", 0, 0.70 * A, mfd_textdef(0.050 * SIZE), MFD_FONT.white)

for _, row in ipairs(ROWS) do
	local cy = row.y * A
	for e = 1, 4 do mfd_gauge(row.g, e, COL_X[e], cy, O) end
	local n = #row.l
	for i, s in ipairs(row.l) do
		local y = cy + R * 0.35 + (n - 1) * LINE / 2 - (i - 1) * LINE
		mfd_text(s, (row.deg and i == n) and 0.010 or 0, y, LBL, MFD_FONT.white)
		if row.deg and i == n then mfd_text("o", -0.028, y + 0.02, mfd_textdef(0.026 * SIZE), MFD_FONT.white) end
	end
end

mfd_text("FUEL", 0, FUEL_Y * A + LINE / 2, LBL, MFD_FONT.white)
mfd_text("USED", 0, FUEL_Y * A - LINE / 2, LBL, MFD_FONT.white)
for e = 1, 4 do
	mfd_ptext("ENG_FUEL_USED_" .. e, "%04.0f", COL_X[e], FUEL_Y * A, mfd_textdef(0.046 * SIZE), MFD_FONT.cyan,
	          "CenterCenter", {"ENG_RPM_" .. e, 0.5, 1.5})              -- blank with the engine stopped
end
