dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
MFD_PREFIX  = "mfd_chart"
MFD_PAGE_ID = 13
dofile(LockOn_Options.script_path .. "MFD/indicator/mfd_common.lua")
local SC = MFD_SC
local LW = 0.008
local W = MFD_MAT.white
local LEVEL = 6

mfd_mesh({{-1.0, -0.94}, {-1.0, 0.94}, {1.0, 0.94}, {1.0, -0.94}}, {0, 1, 2, 0, 2, 3}, W, 0, 0,
         {isvisible = false, isdraw = true, h_clip_relation = h_clip_relations.REWRITE_LEVEL, level = LEVEL})
local function clip(parent, extra)
	local x = {h_clip_relation = h_clip_relations.COMPARE, level = LEVEL, parent_element = parent}
	if extra then for k, v in pairs(extra) do x[k] = v end end
	return x
end

if RADAR_TEX_ENABLED ~= false then
	local e = CreateElement "ceTexPoly"
	e.name           = MFD_PREFIX .. "_" .. MFD_NUM .. "_texture"
	e.material       = "mfd_wxr_radar_nd" .. ((MFD_SIDE == 2) and "_r" or "")
	e.vertices       = {{-1.0, 0.94}, {1.0, 0.94}, {1.0, -0.94}, {-1.0, -0.94}}
	e.indices        = {0, 1, 2, 2, 3, 0}
	e.tex_coords     = {{0, 0}, {1, 0}, {1, 1}, {0, 1}}
	e.init_pos       = {0, 0, 0}
	e.parent_element = MFD_ROOT
	e.h_clip_relation, e.level = h_clip_relations.COMPARE, LEVEL
	Add(e)
end

local P = "CHT" .. SIDE_SFX .. "_AC_"
local at = mfd_group(0, 0, {element_params = {P .. "X", P .. "Y", P .. "ON"},
	controllers = {{"move_left_right_using_parameter", 0, SC}, {"move_up_down_using_parameter", 1, SC},
	               {"parameter_in_range", 2, 0.5, 1.5}}}).name
local rot = mfd_group(0, 0, {parent_element = at, element_params = {P .. "ROT"},
	controllers = {{"rotate_using_parameter", 0, 1}}}).name
mfd_lines({{0, 0.06, 0, -0.06}, {-0.045, 0.01, 0.045, 0.01}, {-0.02, -0.05, 0.02, -0.05}}, 0.011, W, clip(rot))

mfd_mfc_legend(-0.82, 0.84, false)

local HB = 0.84
mfd_rect(-0.10, HB - 0.045, 0.10, HB + 0.045, "mfd_black", {additive_alpha = false})
mfd_frame(-0.09, HB - 0.045, 0.09, HB + 0.045, LW, W)
mfd_ptext("HUD_HDG", "%03.0f", 0, HB, mfd_textdef(0.055), MFD_FONT.green, "CenterCenter", {"HUD_HDG_OK", 0.5, 1.5})
mfd_text("HDG", 0, HB, mfd_textdef(0.055), MFD_FONT.amber, "CenterCenter",
         {element_params = {"HUD_HDG_OK"}, controllers = {{"parameter_in_range", 0, -0.5, 0.5}}})

-- selected range (TO item 3), cyan, top line
mfd_ptext(MFCP_P .. "MAPRNG", "%.0f NM", 0.97, 0.86, mfd_textdef(0.040), MFD_FONT.cyan, "RightCenter")
mfd_ptext("MAP" .. SIDE_SFX .. "_ACT_DIST", "%.1f NM", -0.95, 0.57, mfd_textdef(0.040), MFD_FONT.white,
          "LeftCenter", {"MAP" .. SIDE_SFX .. "_ACT_ON", 0.5, 1.5})
