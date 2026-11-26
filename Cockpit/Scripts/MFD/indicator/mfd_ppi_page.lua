-- MFD PPI: the FSR (full screen radar) / PPI TAWS formats - radar ground map or TAWS terrain
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
MFD_PREFIX  = "mfd_ppi"
MFD_PAGE_ID = 7
dofile(LockOn_Options.script_path .. "MFD/indicator/mfd_common.lua")
dofile(LockOn_Options.script_path .. "MFD/indicator/mfd_route.lua")
dofile(LockOn_Options.script_path .. "MFD/indicator/mfd_radar_grid.lua")
local A = MFD_A
local LW, SM = 0.008, mfd_textdef(0.040)
local LEVEL = 6
local CY = -0.043

mfd_mesh({{-0.98, -0.84}, {-0.98, 0.84}, {0.98, 0.84}, {0.98, -0.84}}, {0, 1, 2, 0, 2, 3}, MFD_MAT.white, 0, 0,
         {isvisible = false, isdraw = true, h_clip_relation = h_clip_relations.REWRITE_LEVEL, level = LEVEL})
local function clip(parent, extra)
	local x = {h_clip_relation = h_clip_relations.COMPARE, level = LEVEL, parent_element = parent}
	if extra then for k, v in pairs(extra) do x[k] = v end end
	return x
end

mfd_radar_texture(clip)
local CY_T, R_T = 0.12, 0.50
local function aircraft(x, y, parent)
	local e = {parent_element = parent}
	mfd_line(x, y + 0.06, x, y - 0.06, 0.012, MFD_MAT.white, e)
	mfd_line(x - 0.045, y + 0.01, x + 0.045, y + 0.01, 0.012, MFD_MAT.white, e)
	mfd_line(x - 0.02, y - 0.05, x + 0.02, y - 0.05, 0.010, MFD_MAT.white, e)
end
for _i, L in ipairs({{0, CY, 0.62}, {1, CY_T, R_T}}) do
	local g = mfd_group(0, 0, {element_params = {"PPI" .. SIDE_SFX .. "_TAWS"},
	                           controllers = {{"parameter_in_range", 0, L[1] - 0.5, L[1] + 0.5}}}).name
	local cy, r = L[2], L[3]
	mfd_arc(0, cy, r, LW, 90, 360, MFD_MAT.white, clip(g))
	mfd_dashed_arc(0, cy, r / 2, LW, 90, 360, 6, 6, MFD_MAT.white, clip(g))
	mfd_ptext(MFCP_P .. "MAPRNG", "%.0f", -0.74 * r, cy + 0.74 * r, SM, MFD_FONT.white, "RightCenter", nil, clip(g))
	aircraft(0, cy, g)
end
-- route: one group at the FSR position, moved up with PPI_TAWS
local ref = mfd_group(0, CY, {element_params = {"PPI" .. SIDE_SFX .. "_TAWS"},
                              controllers = {{"move_up_down_using_parameter", 0, (CY_T - CY) * MFD_SC}}}).name
if ROUTE_IN_TEXTURE then
	mfd_route_labels("PPI" .. SIDE_SFX, ref, clip)
else
	mfd_route("PPI" .. SIDE_SFX, ref, clip)
end
mfd_text("PPI", -0.85, 0.70 * A, mfd_textdef(0.055), MFD_FONT.white, "LeftCenter")
mfd_radar_status(0.85, 0.70 * A, "RightCenter", 0.95, -0.55)
