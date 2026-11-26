-- MFD PPI SKE format (page 10), TO 1C-17A-1 Fig 1-262, from Systems/ske.lua
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
MFD_PREFIX  = "mfd_ppiske"
MFD_PAGE_ID = 10
dofile(LockOn_Options.script_path .. "MFD/indicator/mfd_common.lua")
dofile(LockOn_Options.script_path .. "MFD/indicator/mfd_route.lua")
local A, SC = MFD_A, MFD_SC
local LW = 0.008
local W, C, R, M = MFD_MAT.white, MFD_MAT.cyan, MFD_MAT.red, "mfd_line_magenta"
local SM, MD = mfd_textdef(0.036), mfd_textdef(0.044)
local RING_U = 0.17                       -- units per ring (Systems/ske.lua RING_U)
local LEVEL = 6

-- clip everything below to the visible glass
mfd_mesh({{-0.98, -0.84}, {-0.98, 0.84}, {0.98, 0.84}, {0.98, -0.84}}, {0, 1, 2, 0, 2, 3}, W, 0, 0,
         {isvisible = false, isdraw = true, h_clip_relation = h_clip_relations.REWRITE_LEVEL, level = LEVEL})
local function clip(parent, extra)
	local x = {h_clip_relation = h_clip_relations.COMPARE, level = LEVEL, parent_element = parent}
	if extra then for k, v in pairs(extra) do x[k] = v end end
	return x
end

-- reference point (moves with the MFC selection)
local ref = mfd_group(0, 0, {element_params = {(MFD_SIDE == 1) and "SKE_REF_POS" or "SKPR_REF"},
                             controllers = {{"move_up_down_using_parameter", 0, 0.45 * A * SC}}}).name
for k = 1, 4 do
	mfd_dashed_arc(0, 0, k * RING_U, LW * 0.8, 360, 360, 5, 5, W, clip(ref))
	local a = math.rad(225)
	mfd_ptext("TCAS" .. SIDE_SFX .. "_RL" .. k, "%.0f", math.cos(a) * k * RING_U, math.sin(a) * k * RING_U - 0.03, SM,
	          MFD_FONT.white, "CenterCenter", nil, clip(ref))
end
do
	local rose = mfd_group(0, 0, {parent_element = ref, element_params = {"HUD_HDG", "HUD_HDG_OK"},
		controllers = {{"rotate_using_parameter", 0, math.rad(1)}, {"parameter_in_range", 1, 0.5, 1.5}}}).name
	local RR = 0.80
	mfd_arc(0, 0, RR, LW, 360, 360, W, clip(rose))
	local ticks = {}                        -- all 36 ticks in one element
	for d = 0, 350, 10 do
		local a = math.rad(90 - d)
		local l = (d % 30 == 0) and 0.045 or 0.025
		ticks[#ticks + 1] = {math.cos(a) * RR, math.sin(a) * RR, math.cos(a) * (RR - l), math.sin(a) * (RR - l)}
	end
	mfd_lines(ticks, LW, W, clip(rose))
	for d = 0, 330, 30 do
		local a = math.rad(90 - d)
		do
			mfd_text(string.format("%02d", d / 10), math.cos(a) * (RR - 0.085), math.sin(a) * (RR - 0.085), SM,
			         MFD_FONT.white, "CenterCenter", clip(rose))
		end
	end
end
-- aircraft reference symbol
do
	local e = clip(ref)
	mfd_line(0, 0.05, 0, -0.05, 0.010, W, e)
	mfd_line(-0.04, 0.01, 0.04, 0.01, 0.010, W, e)
	mfd_line(-0.018, -0.04, 0.018, -0.04, 0.008, W, e)
end
mfd_route("SKP" .. SIDE_SFX, ref, clip, nil, false, {legs = 3, step = 0.32, nseg = 12, wpts = 4})
-- proximity strobes
for k = 1, 5 do
	local g = mfd_group(0, 0, {parent_element = ref, element_params = {"SKE_ST" .. k .. "_ROT", "SKE_ST" .. k .. "_ON"},
		controllers = {{"rotate_using_parameter", 0, 1}, {"parameter_in_range", 1, 0.5, 1.5}}}).name
	mfd_line(0, 0.06, 0, 2.0, 0.008, R, clip(g))
end
-- formation aircraft
for i = 1, 17 do
	local p = ((MFD_SIDE == 1) and "SKE_T" or "SKER_T") .. i .. "_"   -- this side's scale (Systems/ske.lua)
	local t = mfd_group(0, 0, {parent_element = ref, element_params = {p .. "X", p .. "Y", p .. "SYM"},
		controllers = {{"move_left_right_using_parameter", 0, SC}, {"move_up_down_using_parameter", 1, SC},
		               {"parameter_in_range", 2, 0.5, 2.5}}}).name
	local function on(param, lo, hi) return clip(t, {element_params = {param}, controllers = {{"parameter_in_range", 0, lo, hi}}}) end
	mfd_frame(-0.022, -0.022, 0.022, 0.022, LW, C, on(p .. "SYM", 0.5, 1.5))
	mfd_arc(0, 0, 0.024, LW, 360, 360, C, on(p .. "SYM", 1.5, 2.5))
	mfd_rect(-0.006, -0.006, 0.006, 0.006, C, on(p .. "MST", 0.5, 1.5))
end

-- heading box
local HB = 0.70 * A
mfd_rect(-0.10, HB - 0.045, 0.10, HB + 0.045, "mfd_black", {additive_alpha = false})
mfd_frame(-0.09, HB - 0.045, 0.09, HB + 0.045, LW, W)
mfd_ptext("HUD_HDG", "%03.0f", 0, HB, mfd_textdef(0.055), MFD_FONT.white, "CenterCenter", {"HUD_HDG_OK", 0.5, 1.5})
mfd_text("M", 0.12, HB, SM, MFD_FONT.white, "LeftCenter")

local function diamond(x, y, param, okparam, horiz, parent)
	local ctl = horiz and "move_left_right_using_parameter" or "move_up_down_using_parameter"
	local g = mfd_group(x, y, {parent_element = parent, element_params = {param, okparam},
		controllers = {{ctl, 0, 0.10 * SC}, {"parameter_in_range", 1, 0.5, 1.5}}}).name
	local s = 0.026
	mfd_mesh({{0, s}, {-s, 0}, {0, -s}, {s, 0}}, {0, 1, 2, 0, 2, 3}, M, 0, 0, {parent_element = g})
end
do
	local g = mfd_group(0, 0, {element_params = {"SKE_ROLE"}, controllers = {{"parameter_in_range", 0, 1.5, 3.5}}}).name
	local X = -0.86
	mfd_text("LTRK", X - 0.03, 0.31, SM, MFD_FONT.white, "LeftCenter", {parent_element = g})
	for _i, k in ipairs({-2, -1, 1, 2}) do
		mfd_text(k > 0 and "+" or "-", X, k * 0.10, MD, MFD_FONT.white, "CenterCenter", {parent_element = g})
	end
	mfd_frame(X - 0.022, -0.012, X + 0.022, 0.012, LW, W, {parent_element = g})
	mfd_text("1K", X - 0.03, -0.31, SM, MFD_FONT.white, "LeftCenter", {parent_element = g})
	diamond(X, 0, "SKE_DEV_L", "SKE_DEV_L_OK", false, g)
end
do  -- VERT (right)
	local X = 0.86
	mfd_text("VERT", X + 0.03, 0.31, SM, MFD_FONT.white, "RightCenter")
	for _i, k in ipairs({-2, -1, 1, 2}) do mfd_arc(X, k * 0.10, 0.011, LW, 360, 360, W) end
	mfd_frame(X - 0.022, -0.012, X + 0.022, 0.012, LW, W)
	mfd_text("200", X + 0.03, -0.31, SM, MFD_FONT.white, "RightCenter",
	         {element_params = {"SKE_VERT"}, controllers = {{"parameter_in_range", 0, -0.5, 0.5}}})
	mfd_text("5K", X + 0.03, -0.31, SM, MFD_FONT.white, "RightCenter",
	         {element_params = {"SKE_VERT"}, controllers = {{"parameter_in_range", 0, 0.5, 1.5}}})
	diamond(X, 0, "SKE_DEV_V", "SKE_DEV_V_OK", false)
end
do  -- XTRK (bottom)
	local Y = -0.76
	mfd_text("XTRK", -0.30, Y, SM, MFD_FONT.white, "RightCenter")
	for _i, k in ipairs({-2, -1, 1, 2}) do mfd_arc(k * 0.10, Y, 0.011, LW, 360, 360, W) end
	mfd_frame(-0.012, Y - 0.022, 0.012, Y + 0.022, LW, W)
	mfd_text("1K", 0.30, Y, SM, MFD_FONT.white, "LeftCenter",
	         {element_params = {"SKE_XRES"}, controllers = {{"parameter_in_range", 0, -0.5, 1.5}}})
	mfd_text("2K", 0.30, Y, SM, MFD_FONT.white, "LeftCenter",
	         {element_params = {"SKE_XRES"}, controllers = {{"parameter_in_range", 0, 1.5, 2.5}}})
	diamond(0, Y, "SKE_DEV_X", "SKE_DEV_X_OK", true)
end

-- annunciations
local WARN = {"NO SKE DATA", "IN TEST", "NO DROP", "OVERRUN", "SLOW PREP"}
for v, s in ipairs(WARN) do
	mfd_text(s, 0, 0.40 * A, MD, MFD_FONT.amber, "CenterCenter",
	         {element_params = {"SKE_WARN"}, controllers = {{"parameter_in_range", 0, v - 0.5, v + 0.5}}})
end
mfd_text("MASTER", 0.95, HB - 0.08, SM, MFD_FONT.cyan, "RightCenter",
         {element_params = {"SKE_MST"}, controllers = {{"parameter_in_range", 0, 0.5, 1.5}}})
mfd_text("MASTER LOST", 0.95, HB - 0.08, SM, MFD_FONT.amber, "RightCenter",
         {element_params = {"SKE_MST"}, controllers = {{"parameter_in_range", 0, 1.5, 2.5}}})
mfd_ptext("SKE_GS", "GS %3.0f", -0.95, -0.80, SM, MFD_FONT.white, "LeftCenter", {"SKE_DATA", 0.5, 1.5})
