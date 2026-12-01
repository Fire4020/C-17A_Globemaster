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
local CY, R = -0.86, 1.74
local CY_T, R_T = -0.78, 1.55      -- TAWS (TO Fig 1-220C)

mfd_mesh({{-1.0, -0.94}, {-1.0, 0.94}, {1.0, 0.94}, {1.0, -0.94}}, {0, 1, 2, 0, 2, 3}, MFD_MAT.white, 0, 0,
         {isvisible = false, isdraw = true, h_clip_relation = h_clip_relations.REWRITE_LEVEL, level = LEVEL})
local function clip(parent, extra)
	local x = {h_clip_relation = h_clip_relations.COMPARE, level = LEVEL, parent_element = parent}
	if extra then for k, v in pairs(extra) do x[k] = v end end
	return x
end
local function when(p, lo, hi, parent)
	return mfd_group(0, 0, {parent_element = parent, element_params = {p}, controllers = {{"parameter_in_range", 0, lo, hi}}}).name
end

mfd_radar_texture(clip)

local function aircraft(x, y, parent)
	local e = {parent_element = parent}
	mfd_line(x, y + 0.06, x, y - 0.06, 0.012, MFD_MAT.white, e)
	mfd_line(x - 0.045, y + 0.01, x + 0.045, y + 0.01, 0.012, MFD_MAT.white, e)
	mfd_line(x - 0.02, y - 0.05, x + 0.02, y - 0.05, 0.010, MFD_MAT.white, e)
end

-- FSR / TAWS
local function sector(view, cy, r_rng, taws)
	local g0 = when("PPI" .. SIDE_SFX .. "_TAWS", taws and 0.5 or -0.5, taws and 1.5 or 0.5)
	local segs = {}
	for _i, a in ipairs({-60, -30, 0, 30, 60}) do
		local s, c = math.sin(math.rad(a)), math.cos(math.rad(a))
		if taws then
			local d = 0.10
			while d < r_rng * 1.3 do
				local e = math.min(d + 0.035, r_rng * 1.3)
				segs[#segs + 1] = {d * s, cy + d * c, e * s, cy + e * c}
				d = d + 0.07
			end
		else
			segs[#segs + 1] = {0.10 * s, cy + 0.10 * c, r_rng * s, cy + r_rng * c}
		end
	end
	mfd_lines(segs, LW * 0.8, MFD_MAT.white, clip(g0))
	local LBL = mfd_textdef(0.038)
	for _i, set in ipairs({{n = 5, lo = 0, hi = 15}, {n = 4, lo = 15, hi = 999}}) do
		local g = when(MFCP_P .. "MAPRNG", set.lo, set.hi, g0)
		for k = 1, set.n do
			local r = r_rng * k / set.n
			if taws and k == set.n then
				mfd_arc(0, cy, r, LW, 180, 180, MFD_MAT.white, clip(g))
			else
				local dash = math.deg(0.035 / r)
				mfd_dashed_arc(0, cy, r, LW, 180, 180, dash, dash, MFD_MAT.white, clip(g))
			end
			local lx, ly
			if taws and r > 0.95 then
				lx, ly = -0.97, cy + math.sqrt(r * r - 0.95 * 0.95) + 0.04
				mfd_ptext("PPI" .. SIDE_SFX .. "_RL" .. k, "%.0f", lx, ly, LBL, MFD_FONT.white, "LeftCenter", nil, clip(g))
			else
				local a = math.rad(-30)
				lx, ly = r * math.sin(a) - 0.025, cy + r * math.cos(a) + 0.02
				mfd_ptext("PPI" .. SIDE_SFX .. "_RL" .. k, "%.0f", lx, ly, LBL, MFD_FONT.white, "RightCenter", nil, clip(g))
			end
		end
	end
	aircraft(0, cy, g0)
	return g0
end
local fsr = sector("fsr", CY, R, false)
sector("taws", CY_T, R_T, true)
do
	local HB = 0.86
	mfd_rect(-0.09, HB - 0.04, 0.09, HB + 0.04, "mfd_black", {parent_element = fsr, additive_alpha = false})
	mfd_frame(-0.08, HB - 0.04, 0.08, HB + 0.04, LW, MFD_MAT.white, {parent_element = fsr})
	mfd_ptext("HUD_HDG", "%03.0f", 0, HB, mfd_textdef(0.050), MFD_FONT.green, "CenterCenter", {"HUD_HDG_OK", 0.5, 1.5},
	          {parent_element = fsr})
	for i, t in ipairs({"M", "T", "G"}) do
		mfd_text(t, 0.10, HB, mfd_textdef(0.040), MFD_FONT.white, "LeftCenter", {parent_element = fsr,
		         element_params = {"PFD_HDG_REF"}, controllers = {{"parameter_in_range", 0, i - 1.5, i - 0.5}}})
	end
end

-- route: one group at the FSR position, moved up with PPI_TAWS
local ref = mfd_group(0, CY, {element_params = {"PPI" .. SIDE_SFX .. "_TAWS"},
                              controllers = {{"move_up_down_using_parameter", 0, (CY_T - CY) * MFD_SC}}}).name
if ROUTE_IN_TEXTURE then
	mfd_route_labels("PPI" .. SIDE_SFX, ref, clip)
else
	mfd_route("PPI" .. SIDE_SFX, ref, clip)
end
mfd_radar_status(0.97, 0.88, "RightCenter", 0.97, 0.80)
