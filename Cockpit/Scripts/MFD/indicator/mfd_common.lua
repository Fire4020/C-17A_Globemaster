-- Shared drawing helpers for the MFD pages (dofile'd by each page after elements_defs.lua)
SetScale(FOV)
MFD_A  = GetAspect()
MFD_SC = GetScale()

MFD_MAT = {
	white = "mfd_line_white",
	green = "mfd_line_green",
	amber = "mfd_line_amber",
	red   = "mfd_line_red",
	cyan  = "mfd_line_cyan",
}
MFD_FONT = {white = "mfd_white", green = "mfd_green", amber = "mfd_amber", red = "mfd_red", cyan = "mfd_cyan"}
MFD_STATE_COL = {[0] = "green", [1] = "amber", [2] = "red"}

function mfd_textdef(caps)
	local h = caps / 0.625
	return {h * MFD_SC, h * 0.5 * MFD_SC, 0.12 * caps * MFD_SC, 0}
end

local N   = MFD_N or 1
local PFX = (MFD_PREFIX or "mfd") .. "_" .. N

MFD_SIDE = (N <= 2) and 1 or 2
MFCP_P   = "MFCP_" .. MFD_SIDE .. "_"          -- that side's MFC selections
SIDE_SFX = (MFD_SIDE == 1) and "" or "R"
MFD_NUM  = N

MFD_Y_OFFSET = -0.12

local pwr = CreateElement "ceSimple"
pwr.name           = PFX .. "_power"
pwr.init_pos       = {0, MFD_Y_OFFSET, 0}
pwr.element_params = {"MFD_" .. N .. "_POWER"}
pwr.controllers    = {{"parameter_in_range", 0, 0.5, 1.5}}
Add(pwr)

local root = CreateElement "ceSimple"
root.name           = PFX .. "_root"
root.parent_element = pwr.name
if MFD_PAGE_ID then
	root.element_params = {"MFD_" .. N .. "_PAGE"}
	root.controllers    = {{"parameter_in_range", 0, MFD_PAGE_ID - 0.5, MFD_PAGE_ID + 0.5}}
end
Add(root)
MFD_ROOT = root.name

local n_el = 0
local function uid(s) n_el = n_el + 1; return PFX .. "_" .. s .. "_" .. n_el end

local function finish(e, x)
	if x then for k, v in pairs(x) do e[k] = v end end
	Add(e)
	return e
end

function mfd_group(x, y, extra)
	local g = CreateElement "ceSimple"
	g.name           = uid("grp")
	g.init_pos       = {x or 0, y or 0, 0}
	g.parent_element = MFD_ROOT
	return finish(g, extra)
end

function mfd_mesh(verts, idx, mat, x, y, extra)
	local e = CreateElement "ceMeshPoly"
	e.name           = uid("mesh")
	e.primitivetype  = "triangles"
	e.vertices       = verts
	e.indices        = idx
	e.material       = mat
	e.init_pos       = {x or 0, y or 0, 0}
	e.parent_element = MFD_ROOT
	e.additive_alpha = true
	return finish(e, extra)
end

function mfd_text(str, x, y, def, font, align, extra)
	local t = CreateElement "ceStringPoly"
	t.name           = uid("txt")
	t.material       = font
	t.stringdefs     = def
	t.alignment      = align or "CenterCenter"
	t.init_pos       = {x, y, 0}
	t.value          = str
	t.additive_alpha = true
	t.use_mipfilter  = true
	t.parent_element = MFD_ROOT
	return finish(t, extra)
end

MFD_DIM_STEPS = 20
function mfd_dim_layers(param, x0, x1, y0, y1, extra)
	for k = 1, MFD_DIM_STEPS do
		local x = {additive_alpha = false, element_params = {param},
		           controllers = {{"parameter_in_range", 0, k - 0.5, 99}}}
		if extra then for key, v in pairs(extra) do x[key] = v end end
		mfd_mesh({{x0, y1}, {x1, y1}, {x1, y0}, {x0, y0}}, {0, 1, 2, 0, 2, 3}, "mfd_dim", 0, 0, x)
	end
end

function mfd_ptext(param, fmt, x, y, def, font, align, cond, extra)
	local x2 = {element_params = {param}, controllers = {{"text_using_parameter", 0, 0}}, formats = {fmt}}
	if cond then
		x2.element_params[2] = cond[1]
		x2.controllers[2]    = {"parameter_in_range", 1, cond[2], cond[3]}
	end
	if extra then for k, v in pairs(extra) do x2[k] = v end end
	return mfd_text(nil, x, y, def, font, align, x2)
end

-- filled rectangle
function mfd_rect(x1, y1, x2, y2, mat, extra)
	return mfd_mesh({{x1, y1}, {x1, y2}, {x2, y2}, {x2, y1}}, {0, 1, 2, 0, 2, 3}, mat, 0, 0, extra)
end

-- straight line of width w
function mfd_line(x1, y1, x2, y2, w, mat, extra)
	local dx, dy = x2 - x1, y2 - y1
	local l = math.sqrt(dx * dx + dy * dy)
	if l == 0 then return end
	local px, py = -dy / l * w / 2, dx / l * w / 2
	return mfd_mesh({{x1 + px, y1 + py}, {x2 + px, y2 + py}, {x2 - px, y2 - py}, {x1 - px, y1 - py}},
	                {0, 1, 2, 0, 2, 3}, mat, 0, 0, extra)
end

function mfd_lines(segs, w, mat, extra)
	local v, idx = {}, {}
	for _i, sg in ipairs(segs) do
		local x1, y1, x2, y2 = sg[1], sg[2], sg[3], sg[4]
		local dx, dy = x2 - x1, y2 - y1
		local l = math.sqrt(dx * dx + dy * dy)
		if l > 0 then
			local px, py = -dy / l * w / 2, dx / l * w / 2
			local b = #v
			v[b + 1] = {x1 + px, y1 + py}; v[b + 2] = {x2 + px, y2 + py}
			v[b + 3] = {x2 - px, y2 - py}; v[b + 4] = {x1 - px, y1 - py}
			idx[#idx + 1] = b; idx[#idx + 1] = b + 1; idx[#idx + 1] = b + 2
			idx[#idx + 1] = b; idx[#idx + 1] = b + 2; idx[#idx + 1] = b + 3
		end
	end
	if #v == 0 then return end
	return mfd_mesh(v, idx, mat, 0, 0, extra)
end

-- rectangle outline (one element)
function mfd_frame(x1, y1, x2, y2, w, mat, extra)
	return mfd_lines({{x1, y1, x2, y1}, {x2, y1, x2, y2}, {x2, y2, x1, y2}, {x1, y2, x1, y1}}, w, mat, extra)
end

-- arc from angle a1 (deg, CCW from +x) clockwise by sw (deg)
function mfd_arc(cx, cy, r, w, a1, sw, mat, extra)
	local N, v, idx = math.max(8, math.floor(sw / 5)), {}, {}
	for i = 0, N do
		local a = math.rad(a1 - sw * i / N)
		local c, s = math.cos(a), math.sin(a)
		v[#v + 1] = {(r - w / 2) * c, (r - w / 2) * s}
		v[#v + 1] = {(r + w / 2) * c, (r + w / 2) * s}
		if i > 0 then
			local k = 2 * i
			idx[#idx + 1] = k - 2; idx[#idx + 1] = k - 1; idx[#idx + 1] = k + 1
			idx[#idx + 1] = k - 2; idx[#idx + 1] = k + 1; idx[#idx + 1] = k
		end
	end
	return mfd_mesh(v, idx, mat, cx, cy, extra)
end

function mfd_dashed_arc(cx, cy, r, w, a1, sw, dash, gap, mat, extra)
	local v, idx = {}, {}
	local a = a1
	while a > a1 - sw do
		local d = math.min(dash, a - (a1 - sw))
		local n = math.max(1, math.floor(d / 5 + 0.5))
		local b = #v
		for i = 0, n do
			local t = math.rad(a - d * i / n)
			local c, s = math.cos(t), math.sin(t)
			v[#v + 1] = {(r - w / 2) * c, (r - w / 2) * s}
			v[#v + 1] = {(r + w / 2) * c, (r + w / 2) * s}
			if i > 0 then
				local k = b + 2 * i
				idx[#idx + 1] = k - 2; idx[#idx + 1] = k - 1; idx[#idx + 1] = k + 1
				idx[#idx + 1] = k - 2; idx[#idx + 1] = k + 1; idx[#idx + 1] = k
			end
		end
		a = a - dash - gap
	end
	return mfd_mesh(v, idx, mat, cx, cy, extra)
end

-- radial bar from r0 to r1 at angle a (deg)
function mfd_radial(cx, cy, a, r0, r1, w, mat, extra)
	local c, s = math.cos(math.rad(a)), math.sin(math.rad(a))
	local px, py = -s * w / 2, c * w / 2
	return mfd_mesh({
		{r0 * c + px, r0 * s + py}, {r1 * c + px, r1 * s + py},
		{r1 * c - px, r1 * s - py}, {r0 * c - px, r0 * s - py},
	}, {0, 1, 2, 0, 2, 3}, mat, cx, cy, extra)
end

-- white aircraft-position cross (ND / PPI)
function mfd_aircraft(x, y, s, mat)
	mfd_line(x, y + 0.06 * s, x, y - 0.06 * s, 0.012 * s, mat)
	mfd_line(x - 0.045 * s, y + 0.01 * s, x + 0.045 * s, y + 0.01 * s, 0.012 * s, mat)
	mfd_line(x - 0.02 * s, y - 0.05 * s, x + 0.02 * s, y - 0.05 * s, 0.010 * s, mat)
end

function mfd_gauge(g, eng, cx, cy, o)
	mfd_arc(cx, cy, o.r, o.w, o.a0, o.sweep, MFD_MAT.white)
	for _, m in ipairs(g.marks or {}) do
		local a = o.a0 - o.sweep * m[1] / g.max
		mfd_radial(cx, cy, a, o.r, o.r * 1.22, o.w * 1.4, MFD_MAT[m[2]], m[3] and {
			element_params = {m[3][1] .. "_" .. eng}, controllers = {{"parameter_in_range", 0, m[3][2], m[3][3]}}})
	end
	local p_val, p_st = g.param .. "_" .. eng, g.param .. "_ST_" .. eng
	local live = mfd_group(0, 0, {element_params = {"ENG_RPM_" .. eng},
	                              controllers = {{"parameter_in_range", 0, 0.5, 1.5}}})
	for st, col in pairs(MFD_STATE_COL) do
		mfd_radial(cx, cy, o.a0, 0, o.r * 0.95, o.w * 1.2, MFD_MAT[col], {
			parent_element = live.name,
			element_params = {p_st, p_val},
			controllers    = {{"parameter_in_range", 0, st - 0.5, st + 0.5},
			                  {"rotate_using_parameter", 1, o.rot_sign * math.rad(o.sweep) / g.max}},
		})
		mfd_ptext(p_val, g.fmt or "%.0f", cx + o.r * 0.95, cy - o.r * 0.45, o.val_def, MFD_FONT[col],
		          "RightCenter", {p_st, st - 0.5, st + 0.5}, {parent_element = live.name})
	end
end

-- "NOT AVAILABLE" style placeholder text block
function mfd_placeholder(title, lines)
	mfd_text(title, 0, 0.10, mfd_textdef(0.070), MFD_FONT.white)
	for i, s in ipairs(lines or {}) do
		mfd_text(s, 0, 0.10 - 0.11 * i, mfd_textdef(0.045), MFD_FONT.cyan)
	end
end

function mfd_polyline(pts, w, mat, extra, closed)
	local n = #pts
	local v, idx = {}, {}
	local function dir(i, j)
		local dx, dy = pts[j][1] - pts[i][1], pts[j][2] - pts[i][2]
		local l = math.sqrt(dx * dx + dy * dy); if l == 0 then return 0, 0 end
		return dx / l, dy / l
	end
	for i = 1, n do
		local ip, inx = i - 1, i + 1
		if closed then ip = (ip < 1) and n or ip; inx = (inx > n) and 1 or inx end
		local ax, ay, bx, by = 0, 0, 0, 0
		if ip >= 1 then ax, ay = dir(ip, i) end
		if inx <= n then bx, by = dir(i, inx) end
		if ip < 1 then ax, ay = bx, by end
		if inx > n then bx, by = ax, ay end
		local nx, ny = -(ay + by), ax + bx                  -- the corner's bisector normal
		local nl_ = math.sqrt(nx * nx + ny * ny)
		if nl_ < 1e-6 then nx, ny = -ay, ax; nl_ = 1 end
		nx, ny = nx / nl_, ny / nl_
		local c = nx * -ay + ny * ax                        -- cos of the half angle
		local k = (w / 2) / math.max(0.3, math.abs(c))
		v[#v + 1] = {pts[i][1] + nx * k, pts[i][2] + ny * k}
		v[#v + 1] = {pts[i][1] - nx * k, pts[i][2] - ny * k}
	end
	local last = closed and n or n - 1
	for i = 1, last do
		local a0, b0 = 2 * (i - 1), 2 * (i % n)
		idx[#idx + 1] = a0; idx[#idx + 1] = a0 + 1; idx[#idx + 1] = b0 + 1
		idx[#idx + 1] = a0; idx[#idx + 1] = b0 + 1; idx[#idx + 1] = b0
	end
	return mfd_mesh(v, idx, mat, 0, 0, extra)
end

function mfd_mfc_legend(x0, y0, plans)
	local P = MFCP_P
	local s, lw = 0.040, 0.006
	local dx = 2.8 * s                              -- slot to slot (both rows)
	local yl = y0 - 1.0 * s                         -- the letters' centre line
	local y2 = y0 - 3.3 * s                         -- second row
	local function on(p, lo, hi)
		return {parent_element = mfd_group(0, 0, {element_params = {P .. p}, controllers = {{"parameter_in_range", 0, lo, hi}}}).name}
	end
	local function circle(t, cx, cy, r, n, dash)
		for k = 0, n - 1, dash and 2 or 1 do
			local a1, a2 = 2 * math.pi * k / n, 2 * math.pi * (k + 1) / n
			t[#t + 1] = {cx + r * math.cos(a1), cy + r * math.sin(a1), cx + r * math.cos(a2), cy + r * math.sin(a2)}
		end
		return t
	end
	local function star(cx, cy)
		local r = 1.05 * s
		local tips = {{0, r}, {r, 0}, {0, -r}, {-r, 0}}
		local t = {}
		for k = 1, 4 do
			local a, b = tips[k], tips[k % 4 + 1]
			for i = 0, 7 do
				local u = i / 8
				t[#t + 1] = {cx + ((1 - u) ^ 2 * a[1] + u * u * b[1]), cy + ((1 - u) ^ 2 * a[2] + u * u * b[2])}
			end
		end
		return t
	end
	local LT = mfd_textdef(0.034)
	local x = x0
	if plans then
		mfd_polyline(star(x, y0 + 0.25 * s), lw, "mfd_line_magenta", on("FPLN", 0.5, 3.5), true)
		mfd_text("A", x - 0.75 * s, yl, LT, MFD_FONT.white, "CenterCenter", on("FPLN", 0.5, 2.5))
		mfd_text("P", x + 0.75 * s, yl, LT, MFD_FONT.white, "CenterCenter", on("FPLN", 1.5, 3.5))
		x = x + dx * 1.1
		mfd_polyline(star(x, y0 + 0.25 * s), lw, MFD_MAT.cyan, on("SEC", 0.5, 1.5), true)
		mfd_text("S", x - 0.75 * s, yl, LT, MFD_FONT.cyan, "CenterCenter", on("SEC", 0.5, 1.5))
		x = x + dx
	end
	for _i, c in ipairs({{"CRS1", "1"}, {"CRS2", "2"}, {"TAC", "T"}}) do
		local e = on(c[1], 0.5, 1.5)
		local ax, ay, bx, by = x - 1.0 * s, yl - 0.1 * s, x + 0.9 * s, y0 + 0.8 * s
		local ux, uy = bx - ax, by - ay
		local ul = math.sqrt(ux * ux + uy * uy); ux, uy = ux / ul, uy / ul
		local L, sa, ca = 0.55 * s, math.sin(math.rad(28)), math.cos(math.rad(28))
		mfd_lines({{ax, ay, bx - ux * lw, by - uy * lw}}, lw, MFD_MAT.white, e)
		mfd_polyline({{bx - L * (ux * ca - uy * sa), by - L * (uy * ca + ux * sa)}, {bx, by},
		              {bx - L * (ux * ca + uy * sa), by - L * (uy * ca - ux * sa)}}, lw, MFD_MAT.white, e)
		mfd_text(c[2], x + 0.75 * s, yl, LT, MFD_FONT.white, "CenterCenter", e)
		x = x + dx
	end
	do                                               -- #: two upright, two level lines
		local h, w = 0.55 * s, 0.5 * s
		mfd_lines({{x - 0.22 * s, yl - h, x - 0.22 * s, yl + h}, {x + 0.22 * s, yl - h, x + 0.22 * s, yl + h},
		           {x - w, yl + 0.2 * s, x + w, yl + 0.2 * s}, {x - w, yl - 0.2 * s, x + w, yl - 0.2 * s}},
		          lw, MFD_MAT.cyan, on("DATA", 0.5, 1.5))
	end
	-- second row (starts a little left of the first)
	x = x0 - 0.75 * dx
	mfd_lines(circle(circle({}, x, y2, 0.75 * s, 16), x, y2, 0.55 * s, 14), lw, MFD_MAT.cyan, on("NVAD", 1.5, 3.5))   -- NDB
	x = x + dx
	do
		local r, t = 0.45 * s, {}
		local v = {}
		for k = 0, 5 do v[k + 1] = {x + r * math.cos(math.rad(60 * k)), y2 + r * math.sin(math.rad(60 * k))} end
		for k = 1, 6 do local a, b = v[k], v[k % 6 + 1]; t[#t + 1] = {a[1], a[2], b[1], b[2]} end
		for _i, k in ipairs({1, 3, 5}) do            -- upper right, upper left and bottom edges
			local a, b = v[k], v[k % 6 + 1]
			local mx, my = (a[1] + b[1]) / 2 - x, (a[2] + b[2]) / 2 - y2
			local ml = math.sqrt(mx * mx + my * my)
			local nx, ny = mx / ml * r * 0.95, my / ml * r * 0.95
			t[#t + 1] = {a[1], a[2], a[1] + nx, a[2] + ny}; t[#t + 1] = {b[1], b[2], b[1] + nx, b[2] + ny}
			t[#t + 1] = {a[1] + nx, a[2] + ny, b[1] + nx, b[2] + ny}
		end
		mfd_lines(t, lw, MFD_MAT.cyan, on("NVAD", 0.5, 2.5))
	end
	x = x + dx
	mfd_lines(circle({}, x, y2, 0.75 * s, 16), lw, MFD_MAT.cyan, on("ARPT", 0.5, 1.5))
	x = x + dx
	mfd_lines(circle({{x - 0.8 * s, y2 - 0.75 * s, x, y2 + 0.75 * s}, {x, y2 + 0.75 * s, x + 0.8 * s, y2 - 0.75 * s}},
	                 x, y2 - 0.45 * s, 0.14 * s, 6), lw, MFD_MAT.cyan, on("GRP", 0.5, 1.5))
	x = x + dx
	mfd_lines(circle({}, x, y2, 0.72 * s, 16, true), lw, MFD_MAT.amber, on("TAZ", 0.5, 1.5))
end
