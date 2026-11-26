MFD_ROUTE_ENABLED = true             -- false: no route at all
MFD_ROUTE_LEGS    = true             -- false: waypoints only (if it misbehaves)
MFD_ROUTE_WPTS    = true             -- false: legs only
local SC = MFD_SC
local STEP, NSEG = 0.16, 23
local LW = 0.007
local MAG, WHT, CYN = "mfd_line_magenta", MFD_MAT.white, MFD_MAT.cyan

local function leg_line(len_from, len_to, mat, parent, clip, cond_param, lo)
	mfd_line(0, len_from, 0, len_to, LW, mat, clip(parent, {additive_alpha = false,
		element_params = {cond_param}, controllers = {{"parameter_in_range", 0, lo, 99}}}))
end

ROUTE_IN_TEXTURE = true
function mfd_route_labels(P, parent, clip, numfont)
	if not MFD_ROUTE_ENABLED then return end
	local on = mfd_group(0, 0, {parent_element = parent, element_params = {P .. "_ON", MFCP_P .. "DATA"},
	                            controllers = {{"parameter_in_range", 0, 0.5, 1.5}, {"parameter_in_range", 1, 0.5, 1.5}}}).name
	for i = 1, 10 do
		local p = P .. "_W" .. i .. "_"
		local g = mfd_group(0, 0, {parent_element = on, element_params = {p .. "X", p .. "Y", p .. "ON"},
			controllers = {{"move_left_right_using_parameter", 0, SC}, {"move_up_down_using_parameter", 1, SC},
			               {"parameter_in_range", 2, 0.5, 1.5}}}).name
		mfd_ptext(p .. "N", "%.0f", 0.035, 0.030, mfd_textdef(0.034), numfont or MFD_FONT.white, "LeftCenter", nil, clip(g))
	end
end

function mfd_route(P, parent, clip, numfont, mod, opts)
	if not MFD_ROUTE_ENABLED then return end
	local STEP, NSEG = STEP, NSEG
	if mod then STEP, NSEG = 0.24, 16 end
	local NLEGS, NWPTS = 9, 10
	if opts then STEP, NSEG, NLEGS, NWPTS = opts.step or STEP, opts.nseg or NSEG, opts.legs or NLEGS, opts.wpts or NWPTS end
	local on = mfd_group(0, 0, {parent_element = parent, element_params = {P .. "_ON"},
	                            controllers = {{"parameter_in_range", 0, 0.5, 1.5}}}).name
	if MFD_ROUTE_LEGS then
		for j = 1, NLEGS do
			local p = P .. "_L" .. j .. "_"
			local mat = mod and CYN or ((j == 1) and MAG or WHT)
			local at = mfd_group(0, 0, {parent_element = on, element_params = {p .. "X", p .. "Y", p .. "ON"},
				controllers = {{"move_left_right_using_parameter", 0, SC}, {"move_up_down_using_parameter", 1, SC},
				               {"parameter_in_range", 2, 0.5, 1.5}}}).name
			local g = mfd_group(0, 0, {parent_element = at, element_params = {p .. "ROT"},
				controllers = {{"rotate_using_parameter", 0, 1}}}).name
			for s = 0, NSEG - 1 do
				leg_line(s * STEP, (s + 1) * STEP, mat, g, clip, p .. "LEN", (s + 1) * STEP - 0.0005)
			end
			-- from the end, pointing back along the leg: the last STEP
			local at2 = mfd_group(0, 0, {parent_element = on, element_params = {p .. "EX", p .. "EY", p .. "ON"},
				controllers = {{"move_left_right_using_parameter", 0, SC}, {"move_up_down_using_parameter", 1, SC},
				               {"parameter_in_range", 2, 0.5, 1.5}}}).name
			local g2 = mfd_group(0, 0, {parent_element = at2, element_params = {p .. "ROT"},
				controllers = {{"rotate_using_parameter", 0, 1}}}).name
			leg_line(-STEP, 0, mat, g2, clip, p .. "LEN", STEP - 0.0005)
			local q = STEP / 4
			for s = 0, 2 do leg_line(s * q, (s + 1) * q, mat, g, clip, p .. "LEN", (s + 1) * q - 0.0005) end
			leg_line(-q, 0, mat, g2, clip, p .. "LEN", q - 0.0005)
		end
	end
	if MFD_ROUTE_WPTS then
		for i = 1, NWPTS do
			local p = P .. "_W" .. i .. "_"
			local mat = mod and CYN or ((i == 1) and MAG or WHT)
			local g = mfd_group(0, 0, {parent_element = on, element_params = {p .. "X", p .. "Y", p .. "ON"},
				controllers = {{"move_left_right_using_parameter", 0, SC}, {"move_up_down_using_parameter", 1, SC},
				               {"parameter_in_range", 2, 0.5, 1.5}}}).name
			-- 4-point star: two thin diamonds, one mesh
			local s, t = 0.030, 0.008
			mfd_mesh({{0, s}, {-t, 0}, {0, -s}, {t, 0}, {-s, 0}, {0, t}, {s, 0}, {0, -t}},
			         {0, 1, 2, 0, 2, 3, 4, 5, 6, 4, 6, 7}, mat, 0, 0, clip(g))
			if not mod then mfd_ptext(p .. "N", "%.0f", 0.035, 0.030, mfd_textdef(0.034), numfont or MFD_FONT.white, "LeftCenter",
			          {MFCP_P .. "DATA", 0.5, 1.5}, clip(g)) end
		end
	end
end
