dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
MFD_PREFIX  = "mfd_testfmt"
MFD_PAGE_ID = 9
dofile(LockOn_Options.script_path .. "MFD/indicator/mfd_common.lua")

local IN = 1.72 / 5.8                       -- units per inch
local SQ = 0.5 * IN
local XM, YM = 1.0, 0.86
local LW = 0.005
for i = -math.floor(XM / SQ), math.floor(XM / SQ) do mfd_line(i * SQ, -YM, i * SQ, YM, LW, MFD_MAT.white) end
for j = -math.floor(YM / SQ), math.floor(YM / SQ) do mfd_line(-XM, j * SQ, XM, j * SQ, LW, MFD_MAT.white) end
mfd_arc(0, 0, 0.5 * IN, 0.010, 360, 360, MFD_MAT.red)
mfd_arc(0, 0, 1.5 * IN, 0.010, 360, 360, MFD_MAT.green)
mfd_arc(0, 0, 2.5 * IN, 0.010, 360, 360, MFD_MAT.cyan)
