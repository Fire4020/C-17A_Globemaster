-- Multifunction Control (MFC) panels (TO 1C-17A-1 Fig 1-182): what that side's MFD's show on
dofile(LockOn_Options.script_path .. "command_defs.lua")
dofile(LockOn_Options.script_path .. "Systems/mcd_charset.lua")

local dev = GetSelf()
local DT  = 0.1
local SIDE = MFCP_N or 1                      -- 1 pilot, 2 copilot
local PFX  = "MFCP_" .. SIDE .. "_"
local SFX  = (SIDE == 1) and "" or "R"         -- MAP / MAPR, PPI / PPIR, SKP / SKPR
make_default_activity(DT)

local CMD = {}
for n = 1, 30 do
	local c = device_commands["Button_" .. n]
	CMD[c] = n
	dev:listen_command(c)
end

local S = {CRS1 = 0, CRS2 = 0, PFP = 0, GRP = 0, TAC = 0, FPLN = 1, PPIPLN = 0, SEC = 0, TAZ = 0,
           RZTAC = 0, BCN = 0, TEST = 0, RDR = 1, ARPT = 0, NVAD = 0, DATA = 0, CDI = 0,
           NDREF = 0, SKEREF = 0, MAPRNG = 40, INTVL = 4000, HDGREF = 0}
local MAP_RNGS = {5, 10, 20, 40, 80, 160, 320}
local RING_INTVLS = {1000, 2000, 4000, 8000, 16000}
local function step_rng(list, v, d)
	for i, r in ipairs(list) do if r == v then return list[math.max(1, math.min(#list, i + d))] end end
	return v
end
local function knob_val(list, v)
	for i, r in ipairs(list) do if r == v then return (i - 1) / (#list - 1) end end
	return 0
end
local function knob_pick(list, pos)
	local i = math.floor(math.max(0, math.min(1, pos)) * (#list - 1) + 0.5) + 1
	return list[i]
end
local KNOB_RNG, KNOB_INTVL = device_commands.Button_27, device_commands.Button_28
local function move_knob(cmd, pos)
	pcall(function() dev:performClickableAction(cmd, pos, false) end)
end
local TOGGLE = {[1] = "CRS1", [2] = "CRS2", [3] = "PFP", [4] = "GRP", [5] = "TAC", [7] = "PPIPLN",
                [8] = "SEC", [10] = "TAZ", [11] = "RZTAC", [15] = "ARPT", [17] = "DATA", [18] = "CDI"}
local CYCLE  = {[6] = {"FPLN", 4}, [12] = {"BCN", 4}, [14] = {"RDR", 3}, [16] = {"NVAD", 4}}

local P = {}
local function publish()
	for k, v in pairs(S) do
		P[k] = P[k] or get_param_handle(PFX .. k)
		P[k]:set(v)
	end
end

function SetCommand(command, value)
	local n = CMD[command]
	if not n then return end
	if n == 13 then S.TEST = (value > 0) and 1 or 0; publish(); return end   -- held
	if n == 27 then S.MAPRNG = knob_pick(MAP_RNGS, value); publish(); return end
	if n == 28 then S.INTVL = knob_pick(RING_INTVLS, value); publish(); return end
	if n == 29 then                                                          -- HDG REF SEL: a click a step
		if value > 0 then S.HDGREF = math.min(2, S.HDGREF + 1) end   -- right click: next, stops at G
		publish(); return
	end
	if n == 30 then                                                          -- left click: back, stops at M
		if value > 0 then S.HDGREF = math.max(0, S.HDGREF - 1) end
		publish(); return
	end
	if value <= 0 then return end                                            -- act on the press
	if TOGGLE[n] then
		local k = TOGGLE[n]; S[k] = 1 - S[k]
	elseif CYCLE[n] then
		local k, m = CYCLE[n][1], CYCLE[n][2]; S[k] = (S[k] + 1) % m
	elseif n == 9 then                                                       -- DCLT
		S.DATA, S.NVAD, S.ARPT, S.GRP, S.TAZ, S.SEC, S.BCN = 0, 0, 0, 0, 0, 0, 0
	elseif n == 19 or n == 20 then S.NDREF  = math.max(0, math.min(2, S.NDREF  + ((n == 19) and 1 or -1)))
	elseif n == 21 or n == 22 then S.SKEREF = math.max(0, math.min(2, S.SKEREF + ((n == 21) and 1 or -1)))
	elseif n == 23 or n == 24 then
		S.MAPRNG = step_rng(MAP_RNGS, S.MAPRNG, (n == 23) and 1 or -1)
		move_knob(KNOB_RNG, knob_val(MAP_RNGS, S.MAPRNG))
	elseif n == 25 or n == 26 then
		S.INTVL = step_rng(RING_INTVLS, S.INTVL, (n == 25) and 1 or -1)
		move_knob(KNOB_INTVL, knob_val(RING_INTVLS, S.INTVL))
	end
	publish()
end

-- flight plan on the formats
local NM = 1852
local A_MFD = 0.86
local ND_REF, ND_K = 0.44, 1.16
local OUT = {}
local function out(name, v)
	OUT[name] = OUT[name] or get_param_handle(name)
	OUT[name]:set(v)
end
local function pnum(name) return tonumber(get_param_handle(name):get()) or 0 end
local function sensor(fn)
	local B = get_base_data and get_base_data()
	if not B or not B[fn] then return nil end
	local ok, a, b, c = pcall(B[fn])
	if not ok or a == nil then ok, a, b, c = pcall(B[fn], B) end
	if ok then return a, b, c end
	return nil
end
local atan2 = math.atan2 or math.atan

local function trim(x1, y1, x2, y2, xmin, xmax, ymin, ymax)
	local dx, dy = x2 - x1, y2 - y1
	local t0, t1 = 0, 1
	for _i, pq in ipairs({{-dx, x1 - xmin}, {dx, xmax - x1}, {-dy, y1 - ymin}, {dy, ymax - y1}}) do
		local p, q = pq[1], pq[2]
		if p == 0 then
			if q < 0 then return nil end
		else
			local r = q / p
			if p < 0 then if r > t1 then return nil elseif r > t0 then t0 = r end
			else if r < t0 then return nil elseif r < t1 then t1 = r end end
		end
	end
	return x1 + t0 * dx, y1 + t0 * dy, x1 + t1 * dx, y1 + t1 * dy
end

local function project(P, pts, k, ref, show, ry)
	out(P .. "_ON", show and 1 or 0)
	out(P .. "_REF", ref)
	ry = ry or ref * 0.45 * A_MFD
	local xmin, xmax, ymin, ymax = -1.25, 1.25, -1.25 - ry, 1.25 - ry
	for i = 1, 10 do
		local p = pts.w[i]
		local on = show and p ~= nil
		local x, y = 0, 0
		if on then x, y = p.r * k, p.f * k; on = x > xmin and x < xmax and y > ymin and y < ymax end
		out(P .. "_W" .. i .. "_ON", on and 1 or 0)
		if on then out(P .. "_W" .. i .. "_X", x); out(P .. "_W" .. i .. "_Y", y); out(P .. "_W" .. i .. "_N", p.n) end
	end
	for j = 1, 9 do
		local L = pts.l[j]
		local on = show and L ~= nil
		local x1, y1, x2, y2
		if on then
			x1, y1, x2, y2 = trim(L[1].r * k, L[1].f * k, L[2].r * k, L[2].f * k, xmin, xmax, ymin, ymax)
			on = x1 ~= nil
		end
		out(P .. "_L" .. j .. "_ON", on and 1 or 0)
		if on then
			local dx, dy = x2 - x1, y2 - y1
			out(P .. "_L" .. j .. "_X", x1); out(P .. "_L" .. j .. "_Y", y1)
			out(P .. "_L" .. j .. "_ROT", atan2(-dx, dy))
			out(P .. "_L" .. j .. "_EX", x2); out(P .. "_L" .. j .. "_EY", y2)
			out(P .. "_L" .. j .. "_LEN", math.sqrt(dx * dx + dy * dy))
		end
	end
end

local function wpt_ident(n)
	local v = n and n > 0 and get_param_handle("FPL_WPT_" .. n .. "_NAME"):get()
	if type(v) ~= "string" then return "~" end
	v = v:upper():gsub("[^A-Z0-9%./%-%+]", ""):sub(1, 6)
	return (v ~= "") and v or "~"
end
local function tex_block(pts, mod, k, ry, show, show_mod, show_pri)
	if not show then return "0 0 0 0", {} end
	local xmin, xmax, ymin, ymax = -1.25, 1.25, -1.25 - ry, 1.25 - ry
	local L, Wp, Nm = {}, {}, {}
	local function legs(p, col)
		for j = 1, 9 do
			local l = p.l[j]
			if l then
				local x1, y1, x2, y2 = trim(l[1].r * k, l[1].f * k, l[2].r * k, l[2].f * k, xmin, xmax, ymin, ymax)
				if x1 then L[#L + 1] = string.format("%.4f %.4f %.4f %.4f %d", x1, y1, x2, y2, col(j)) end
			end
		end
	end
	local function wps(p, col, named)
		for i = 1, 10 do
			local w = p.w[i]
			if w then
				local x, y = w.r * k, w.f * k
				if x > xmin and x < xmax and y > ymin and y < ymax then
					Wp[#Wp + 1] = string.format("%.4f %.4f %d", x, y, col(i) + 10 * math.floor((w.sym or 0) + 0.5))
					Nm[#Nm + 1] = named and wpt_ident(w.n) or "~"
				end
			end
		end
		local cp = named and p.carp
		if cp then
			local x, y = cp.r * k, cp.f * k
			if x > xmin and x < xmax and y > ymin and y < ymax then
				Wp[#Wp + 1] = string.format("%.4f %.4f %d", x, y, 1 + 30); Nm[#Nm + 1] = "CARP"
			end
		end
	end
	if show_mod then legs(mod, function() return 2 end); wps(mod, function() return 2 end, false) end
	if show_pri ~= false then
		legs(pts, function() return 1 end)
		wps(pts, function(i) return (i == 1) and 1 or 0 end, true)
	end
	return string.format("1 %.4f %d %s %d %s", ry, #L, table.concat(L, " "), #Wp, table.concat(Wp, " ")), Nm
end

local function drop_block(p, k, ry, show)
	local sp = p.slow
	if not show or not sp or S.MAPRNG > 80 then return "" end
	local x, y = sp.r * k, sp.f * k
	if not (x > -1.25 and x < 1.25 and y > -1.25 - ry and y < 1.25 - ry) then return "" end
	return string.format(" D 1 %.4f %.4f %.3f %.3f DZ/ENTRY", x, y, sp.ur, sp.uf)
end

local nav_list, nav_seen = {}, nil
local function nav_parse()
	local v = get_param_handle("NAV_NEAR"):get()
	if type(v) ~= "string" or v == nav_seen then return end
	nav_seen = v
	nav_list = {}
	for kind, x, z, id in v:gmatch(";(%a) (%-?%d+) (%-?%d+) ([^;%s]+)") do
		nav_list[#nav_list + 1] = {k = kind, x = tonumber(x), z = tonumber(z), id = id}
	end
end
local function tuned_block(x, z, hdg, k)
	local v = get_param_handle("NAV_TUNED"):get()
	if type(v) ~= "string" then return " C 0" end
	local show = {[1] = S.CRS1 == 1, [2] = S.CRS2 == 1, [3] = S.TAC == 1}
	local c, s = math.cos(hdg), math.sin(hdg)
	local out_t = {}
	for slot, nx, nz, crs, id in v:gmatch(";(%d) (%-?%d+) (%-?%d+) ([%d%.]+) ([^;%s]+)") do
		slot = tonumber(slot)
		if show[slot] then
			local dn, de = (tonumber(nx) - x) / NM, (tonumber(nz) - z) / NM
			local rel = (tonumber(crs) - hdg * 180 / math.pi + 540) % 360 - 180
			out_t[#out_t + 1] = string.format("%.4f %.4f %.1f %d %s", (-dn * s + de * c) * k, (dn * c + de * s) * k, rel, slot, id)
		end
	end
	return " C " .. #out_t .. ((#out_t > 0) and (" " .. table.concat(out_t, " ")) or "")
end
local NAV_SHOW = {[1] = {V = true, T = true, D = true}, [2] = {V = true, T = true, D = true, N = true}, [3] = {N = true}}
local function nav_block(x, z, c, s, k, ry, extra)
	local want = NAV_SHOW[S.NVAD] or {}
	if S.ARPT == 1 then want.A = true end
	local out_t, n = {}, 0
	for _i, it in ipairs(extra or {}) do n = n + 1; out_t[n] = it end      -- ND CHART grid labels first
	for _i, it in ipairs(nav_list) do
		if want[it.k] and n < 40 then
			local dn, de = (it.x - x) / NM, (it.z - z) / NM
			local px, py = (-dn * s + de * c) * k, (dn * c + de * s) * k
			if px > -1.0 and px < 1.0 and ry + py > -0.94 and ry + py < 0.94 then
				n = n + 1
				out_t[n] = string.format("%s %.4f %.4f %s", it.k, px, py, it.id)
			end
		end
	end
	if S.ARPT == 1 then want.A = nil end
	return " # " .. n .. (n > 0 and (" " .. table.concat(out_t, " ")) or "")
end
local tact_list, tact_seen = {}, nil
local function tact_parse()
	local v = get_param_handle("TACT_PTS"):get()
	if type(v) ~= "string" or v == tact_seen then return end
	tact_seen = v
	tact_list = {}
	for kind, tx, tz, rad, top, id in v:gmatch(";(%a) (%-?%d+) (%-?%d+) ([%d%.]+) (%-?%d+) ([^;%s]+)") do
		tact_list[#tact_list + 1] = {k = kind, x = tonumber(tx), z = tonumber(tz), rad = tonumber(rad), top = tonumber(top), id = id}
	end
end
local function tact_block(x, z, c, s, k, ry)
	tact_parse()
	if #tact_list == 0 or (S.TAZ ~= 1 and S.GRP ~= 1) then return "" end
	local alt_ft = (sensor("getBarometricAltitude") or 0) * 3.28084
	local out_t = {}
	for _i, t in ipairs(tact_list) do
		local on = (t.k == "T" and S.TAZ == 1) or ((t.k == "G" or t.k == "O") and S.GRP == 1)
		if on and #out_t < 24 then
			local dn, de = (t.x - x) / NM, (t.z - z) / NM
			local px, py = (-dn * s + de * c) * k, (dn * c + de * s) * k
			local r = (t.k == "T") and t.rad * k or 0
			if px > -1.0 - r and px < 1.0 + r and ry + py > -0.94 - r and ry + py < 0.94 + r then
				out_t[#out_t + 1] = string.format("%s %.4f %.4f %.4f %d %d %s", t.k, px, py, r,
					(t.top > 0 and alt_ft > t.top) and 1 or 0, (S.DATA == 1) and t.top or 0, (S.DATA == 1) and t.id or "~")
			end
		end
	end
	if #out_t == 0 then return "" end
	return " Z " .. #out_t .. " " .. table.concat(out_t, " ")
end
local function map_extras(pts, x, z, hdg, k, ry, pri)
	local labels, segs = {}, {}
	local c, s = math.cos(hdg), math.sin(hdg)
	local function disp(wx, wz)
		local dn, de = (wx - x) / NM, (wz - z) / NM
		return (-dn * s + de * c) * k, (dn * c + de * s) * k
	end
	local function dirv(b)
		local n, e = math.cos(math.rad(b)), math.sin(math.rad(b))
		return -n * s + e * c, n * c + e * s
	end
	local function seg(x1, y1, x2, y2, col)
		if math.max(math.abs(x1), math.abs(y1), math.abs(x2), math.abs(y2)) < 3 then
			segs[#segs + 1] = string.format("%.4f %.4f %.4f %.4f %d", x1, y1, x2, y2, col)
		end
	end
	local function glass(px, py) return px > -0.98 and px < 0.98 and ry + py > -0.92 and ry + py < 0.92 end
	if pri and pnum("FPL_HOLD_ON") > 0.5 then
		local fx, fy = disp(pnum("FPL_HOLD_X"), pnum("FPL_HOLD_Z"))
		local crs, turn = pnum("FPL_HOLD_CRS"), (pnum("FPL_HOLD_TURN") < 0) and -1 or 1
		local R, L = pnum("FPL_HOLD_R") * k, pnum("FPL_HOLD_L") * k
		if S.MAPRNG > 80 then R, L = 0.035, 0.14 end
		local ux, uy = dirv(crs)                     -- inbound course
		local vx, vy = dirv(crs + 90 * turn)
		local ex, ey = fx - L * ux, fy - L * uy      -- start of the inbound leg
		seg(ex, ey, fx, fy, 1)
		seg(fx + 2 * R * vx, fy + 2 * R * vy, ex + 2 * R * vx, ey + 2 * R * vy, 1)
		local function half(ox, oy, sg)              -- a half circle round (ox, oy), 4 pieces
			local px, py
			for i = 0, 4 do
				local t = math.pi * i / 4
				local qx = ox + sg * R * (-vx * math.cos(t) + ux * math.sin(t))
				local qy = oy + sg * R * (-vy * math.cos(t) + uy * math.sin(t))
				if px then seg(px, py, qx, qy, 1) end
				px, py = qx, qy
			end
		end
		half(fx + R * vx, fy + R * vy, 1); half(ex + R * vx, ey + R * vy, -1)
	end
	local function along(d)
		local a = {f = 0, r = 0}
		local order = {pts.w[1]}
		for i = 3, 10 do order[#order + 1] = pts.w[i] end
		for _i, w in ipairs(order) do
			local lf, lr = w.f - a.f, w.r - a.r
			local len = math.sqrt(lf * lf + lr * lr)
			if d <= len and len > 0 then return (a.r + lr * d / len) * k, (a.f + lf * d / len) * k end
			d = d - len; a = w
		end
	end
	local function soft(d, name)
		local px, py = along(d)
		if px and glass(px, py) then
			for _i, q in ipairs({{0.007, 0}, {0, 0.007}, {-0.007, 0}, {0, -0.007}, {0.007, 0}}) do
				seg(px, py, px + q[1], py + q[2], 1)          -- a small filled dot
			end
			labels[#labels + 1] = string.format("G %.4f %.4f %s", px - 0.020 - 0.029 * #name, py + 0.005, name)
		end
	end
	if pri and pts.w[1] then
		if pnum("MCD_VNAV_TOD_ON") > 0.5 then soft(pnum("MCD_VNAV_TOD"), "TD") end
		local crz = pnum("MCD_VNAV_CRZ")
		local alt = (sensor("getBarometricAltitude") or 0) * 3.28084
		local vs = (sensor("getVerticalVelocity") or 0) * 196.85
		local gs = pnum("ND_GS")
		if crz > 1000 and alt < crz - 300 and vs >= 300 and gs > 60 then
			soft((crz - alt) / vs * gs / 60, "TC")
		end
	end
	if pri and S.MAPRNG <= 80 and pnum("AD_SLOW_ON") > 0.5 then
		local px, py = disp(pnum("AD_SLOW_X"), pnum("AD_SLOW_Z"))
		local un, ue = pnum("AD_SLOW_DX"), pnum("AD_SLOW_DZ")
		local ux, uy = -un * s + ue * c, un * c + ue * s
		local nx, ny = -uy, ux
		if glass(px, py) then
			for _i, o in ipairs({0.012, -0.012}) do
				local tx, ty = px + ux * o, py + uy * o
				seg(tx - ux * 0.02 + nx * 0.016, ty - uy * 0.02 + ny * 0.016, tx, ty, 1)
				seg(tx - ux * 0.02 - nx * 0.016, ty - uy * 0.02 - ny * 0.016, tx, ty, 1)
			end
		end
	end
	if S.ARPT == 1 then
		for n = 1, 2 do
			local q = "FPL_RWY" .. n .. "_"
			if pnum(q .. "ON") > 0.5 then
				local tx, ty = disp(pnum(q .. "X"), pnum(q .. "Z"))
				if glass(tx, ty) then
					local ux, uy = dirv(pnum(q .. "HDG"))
					local len = math.max(pnum(q .. "LEN") / 6076.12 * k, 0.08)
					local hw = math.max(len * 0.03, 0.009)
					local px, py = -uy * hw, ux * hw
					local ex, ey = tx + ux * len, ty + uy * len
					seg(tx + px, ty + py, ex + px, ey + py, 1); seg(tx - px, ty - py, ex - px, ey - py, 1)
				end
			end
		end
	end
	if pri and S.DATA == 1 then
		for i = 1, 10 do
			local w = pts.w[i]
			if w and w.n > 0 then
				local px, py = w.r * k, w.f * k
				local alt, spd = pnum("FPL_WPT_" .. w.n .. "_ALT"), pnum("FPL_WPT_" .. w.n .. "_SPD")
				if glass(px, py) and (alt > 0 or spd > 0) then
					local tx, ty = px + 0.035, py - 0.034
					if alt > 0 then
						local t = (alt >= 18000) and string.format("FL%03d", math.floor(alt / 100 + 0.5)) or string.format("%d", alt)
						labels[#labels + 1] = string.format("G %.4f %.4f %s", tx, ty, t)
						local wd = 0.029 * #t - 0.006
						seg(tx, ty + 0.026, tx + wd, ty + 0.026, 0); seg(tx, ty - 0.026, tx + wd, ty - 0.026, 0)
						ty = ty - 0.062
					end
					if spd > 0 then labels[#labels + 1] = string.format("G %.4f %.4f %d", tx, ty, spd) end
				end
			end
		end
	end
	return labels, segs
end
local tex_seq = 0
local TEX_HOLD, life_t = 10, 0
local SIDE_MFDS = (SIDE == 1) and {1, 2} or {3, 4}
local function side_shows(pg)
	for _i, n in ipairs(SIDE_MFDS) do
		if pnum("MFD_" .. n .. "_POWER") > 0.5 and pnum("MFD_" .. n .. "_PAGE") == pg then return true end
	end
	return false
end

-- ND CHART (page 13)
local function geo_of(x, z)
	if not lo_to_geo_coords then return nil end
	local ok, g = pcall(lo_to_geo_coords, x, z)
	if ok and type(g) == "table" then return g.lat or g[1], g.lon or g[2] end
	return nil
end
local function xz_of(lat, lon, x, z)
	for _it = 1, 6 do
		local la0, lo0 = geo_of(x, z)
		if not la0 then return nil end
		local dla, dlo = lat - la0, lon - lo0
		if math.abs(dla) < 1e-7 and math.abs(dlo) < 1e-7 then break end
		local la1, lo1 = geo_of(x + 1000, z)
		local la2, lo2 = geo_of(x, z + 1000)
		if not la1 or not la2 then return nil end
		local a, b = (la1 - la0) / 1000, (la2 - la0) / 1000
		local c, d = (lo1 - lo0) / 1000, (lo2 - lo0) / 1000
		local det = a * d - b * c
		if det == 0 then return nil end
		x = x + (d * dla - b * dlo) / det
		z = z + (-c * dla + a * dlo) / det
	end
	return x, z
end
local GRID_TOP = 0.76                                -- top of the gridded area (units)
local GRID_STEPS = {1, 2, 5, 10, 15, 20, 30, 60, 120, 180, 300, 600}   -- minutes of arc
local function grid_step(m)
	for _i, v in ipairs(GRID_STEPS) do if v >= m then return v end end
	return 600
end
local function grid_label(m, pos, neg)
	local a = math.abs(m)
	local d, mi = math.floor(a / 60), a % 60
	return ((m >= 0) and pos or neg) .. d .. ((mi > 0) and string.format("%02d", mi) or "")
end
local grid_cache = {}
local function chart_grid(cx, cz, k)
	local key = string.format("%.0f %.0f %.5f", cx, cz, k)
	if grid_cache.key == key then return grid_cache.lines, grid_cache.labels end
	local la0, lo0 = geo_of(cx, cz)
	if not la0 then return " L 0", {} end
	local hx, hy = 1.0 / k, 0.94 / k                       -- NM to the glass edges
	local cl = math.max(0.15, math.cos(math.rad(la0)))
	local dlat, dlon = grid_step(hy * 2 / 5), grid_step(hx * 2 / 5 / cl)   -- about five lines each way
	local function P(lat, lon)                                -- -> units east / north of the centre
		local gx = cx + (lat - la0) * 60 * NM
		local gz = cz + (lon - lo0) * 60 * NM * cl
		local x, z = xz_of(lat, lon, gx, gz)
		x, z = x or gx, z or gz
		return (z - cz) / NM * k, (x - cx) / NM * k
	end
	local segs, labels = {}, {}
	local function seg(a, b)
		local x1, y1, x2, y2 = trim(a[1], a[2], b[1], b[2], -1.0, 1.0, -0.94, GRID_TOP)
		if x1 then segs[#segs + 1] = string.format("%.4f %.4f %.4f %.4f", x1, y1, x2, y2) end
	end
	local function cross(pts, ax, v)
		for i = 1, #pts - 1 do
			local a, b = pts[i], pts[i + 1]
			if (a[ax] - v) * (b[ax] - v) <= 0 and a[ax] ~= b[ax] then
				local t = (v - a[ax]) / (b[ax] - a[ax])
				return a[3 - ax] + t * (b[3 - ax] - a[3 - ax])
			end
		end
	end
	local ext_lat, ext_lon = hy * 1.4 / 60, hx * 1.4 / 60 / cl   -- degrees beyond the edges
	local m0, m1 = math.floor((la0 - ext_lat) * 60 / dlat) * dlat, math.ceil((la0 + ext_lat) * 60 / dlat) * dlat
	for m = m0, m1, dlat do                                    -- parallels: 6 pieces (curved on a chart)
		if math.abs(m) < 90 * 60 then
			local pts = {}
			for i = 0, 6 do
				local x, y = P(m / 60, lo0 - ext_lon + 2 * ext_lon * i / 6)
				pts[#pts + 1] = {x, y}
			end
			for i = 1, 6 do seg(pts[i], pts[i + 1]) end
			local y = cross(pts, 1, -0.95)
			if y and y > -0.86 and y < 0.55 then
				labels[#labels + 1] = string.format("G -0.95 %.4f %s", y + 0.025, grid_label(m, "N", "S"))
			end
		end
	end
	local n0, n1 = math.floor((lo0 - ext_lon) * 60 / dlon) * dlon, math.ceil((lo0 + ext_lon) * 60 / dlon) * dlon
	for m = n0, n1, dlon do                                    -- meridians: 2 pieces
		local lon = ((m / 60 + 540) % 360) - 180
		local pts = {}
		for i = 0, 2 do
			local x, y = P(la0 - ext_lat + ext_lat * i, m / 60)
			pts[#pts + 1] = {x, y}
		end
		for i = 1, 2 do seg(pts[i], pts[i + 1]) end
		local x = cross(pts, 2, GRID_TOP)
		if x and x > -0.28 and x < 0.80 and math.abs(x) > 0.16 then
			labels[#labels + 1] = string.format("G %.4f 0.7900 %s", x + 0.012, grid_label(math.floor(lon * 60 + 0.5), "E", "W"))
		end
	end
	grid_cache = {key = key, lines = " L " .. #segs .. ((#segs > 0) and (" " .. table.concat(segs, " ")) or ""), labels = labels}
	return grid_cache.lines, labels
end

local route_t = 0
local function route_pts(pfx, x, z, c, s)
	local pts = {w = {}, l = {}}
	local count = pnum(pfx .. "WPT_COUNT")
	if count < 1 then return pts, nil end
	local act = math.max(1, math.min(count, math.floor(pnum(pfx .. "ACTIVE") + 0.5)))
	local function at(i)
		local p = pfx .. "WPT_" .. i .. "_"
		local dn, de = (pnum(p .. "X") - x) / NM, (pnum(p .. "Z") - z) / NM
		return {f = dn * c + de * s, r = -dn * s + de * c, n = i, sym = pnum(p .. "SYM")}
	end
	pts.w[1] = at(act)
	if act > 1 then pts.w[2] = at(act - 1) end
	for i = 3, 10 do if act + i - 2 <= count then pts.w[i] = at(act + i - 2) end end
	local from = {f = 0, r = 0, n = 0}
	if pnum(pfx .. "FROM_ON") > 0.5 then                             -- DIRECT TO / hold: from there
		local dn, de = (pnum(pfx .. "FROM_X") - x) / NM, (pnum(pfx .. "FROM_Z") - z) / NM
		from = {f = dn * c + de * s, r = -dn * s + de * c, n = 0}
	elseif pts.w[2] then from = pts.w[2] end
	if pfx == "FPL_" and pnum("AD_MAP_ON") > 0.5 then
		local dn, de = (pnum("AD_MAP_X") - x) / NM, (pnum("AD_MAP_Z") - z) / NM
		pts.carp = {f = dn * c + de * s, r = -dn * s + de * c}
	end
	if pfx == "FPL_" and pnum("AD_SLOW_ON") > 0.5 then
		local dn, de = (pnum("AD_SLOW_X") - x) / NM, (pnum("AD_SLOW_Z") - z) / NM
		local un, ue = pnum("AD_SLOW_DX"), pnum("AD_SLOW_DZ")
		pts.slow = {f = dn * c + de * s, r = -dn * s + de * c, uf = un * c + ue * s, ur = -un * s + ue * c}
	end
	if pfx == "FPL_" and pnum("AD_PI_ON") > 0.5 then
		local dn, de = (pnum("AD_PI_X") - x) / NM, (pnum("AD_PI_Z") - z) / NM
		local un, ue = pnum("AD_DIR_X"), pnum("AD_DIR_Z")
		pts.pi = {f = dn * c + de * s, r = -dn * s + de * c, uf = un * c + ue * s, ur = -un * s + ue * c,
		          run = pnum("AD_RUN")}
	end
	pts.l[1] = {from, pts.w[1]}                                       -- the active leg
	local prev = pts.w[1]
	for j = 2, 9 do
		local w = pts.w[j + 1]
		if w then pts.l[j] = {prev, w}; prev = w end
	end
	return pts, act
end

local function route()
	local x, _y, z = sensor("getSelfCoordinates")
	local hdg = sensor("getHeading")
	if hdg then hdg = (2 * math.pi - hdg) % (2 * math.pi) end
	local pts, mod = {w = {}, l = {}}, {w = {}, l = {}}
	local act
	local act_name = "~"
	if x and hdg then
		local c, s = math.cos(hdg), math.sin(hdg)
		pts, act = route_pts("FPL_", x, z, c, s)
		if pnum("FPL_MOD") > 0.5 then mod = route_pts("FPL_MOD_", x, z, c, s) end
	end
	if act then
		-- active waypoint readout
		local w = pts.w[1]
		local name = get_param_handle("FPL_WPT_" .. act .. "_NAME"):get()
		if type(name) ~= "string" or name == "" then name = "WPT" .. act end
		act_name = name:upper():gsub("[^A-Z0-9%./%-%+]", ""):sub(1, 6)
		if act_name == "" then act_name = "~" end
		local codes = mcd_encode(name, 6)
		for i = 1, 6 do out("MAP" .. SFX .. "_ACT_C" .. i, codes[i]) end
		out("MAP" .. SFX .. "_ACT_DIST", math.sqrt(w.f * w.f + w.r * w.r))
		out("MAP" .. SFX .. "_ACT_ON", 1)
	else
		out("MAP" .. SFX .. "_ACT_ON", 0)
	end
	out("MAP" .. SFX .. "_RNG_HALF", S.MAPRNG / 2)
	local fpln_pri  = (S.FPLN == 1 or S.FPLN == 2)
	local fpln_prov = (S.FPLN == 2 or S.FPLN == 3)
	local fpln = fpln_pri or fpln_prov
	project("MAP" .. SFX, pts, ND_K / S.MAPRNG, S.NDREF - 1, fpln_pri, (S.NDREF - 1) * ND_REF)
	local has_mod = mod.w[1] ~= nil
	project("MAP" .. SFX .. "M", mod, ND_K / S.MAPRNG, S.NDREF - 1, fpln_prov and has_mod, (S.NDREF - 1) * ND_REF)
	local taws = (S.RDR == 2)
	out("PPI" .. SFX .. "_TAWS", taws and 1 or 0)
	project("PPI" .. SFX, pts, (taws and 1.55 or 1.74) / S.MAPRNG, 0, S.PPIPLN == 1, taws and -0.78 or -0.86)
	project("PPI" .. SFX .. "M", mod, (taws and 1.55 or 1.74) / S.MAPRNG, 0, S.PPIPLN == 1 and has_mod, taws and -0.78 or -0.86)
	do
		local step = ({[5] = 1, [10] = 2, [20] = 5, [40] = 10, [80] = 20, [160] = 40, [320] = 80})[S.MAPRNG] or S.MAPRNG / 4
		for k = 1, 5 do out("PPI" .. SFX .. "_RL" .. k, k * step) end
	end
	project("SKP" .. SFX, pts, 0.17 / (S.INTVL / 6076.12), S.SKEREF - 1, S.PPIPLN == 1)   -- PPI SKE rings
	do
		local q = (MFCP_N == 2) and "SKER_CARP_" or "SKE_CARP_"
		local on = x and hdg and pnum("AD_ON") > 0.5
		if on then
			local k = 0.17 / S.INTVL * 3.28084           -- units per metre
			local dn, de = pnum("AD_CARP_X") - x, pnum("AD_CARP_Z") - z
			local c, s = math.cos(hdg), math.sin(hdg)
			local px, py = (-dn * s + de * c) * k, (dn * c + de * s) * k
			local ry = (S.SKEREF - 1) * 0.45 * 0.86
			on = math.abs(px) < 0.98 and ry + py > -0.92 and ry + py < 0.92
			out(q .. "X", px); out(q .. "Y", py)
			local rot = math.deg(atan2(pnum("AD_DIR_Z"), pnum("AD_DIR_X")) - hdg)
			out(q .. "ROT", (rot + 540) % 360 - 180)
		end
		out(q .. "ON", on and 1 or 0)
	end
	if life_t <= TEX_HOLD then return end
	tex_seq = tex_seq + 1
	local map_k, ppi_k = ND_K / S.MAPRNG, (taws and 1.55 or 1.74) / S.MAPRNG
	local nd_ry = (S.NDREF - 1) * ND_REF
	local map_on = side_shows(6)
	local chart = (not map_on) and side_shows(13) and x ~= nil and hdg ~= nil
	local nd_blk, nd_names, navs, grid = nil, nil, " # 0", ""
	local drops = ""
	local ex_labels, ex_segs                        -- map_extras(): the ND MAP only
	if chart then
		local snap = S.MAPRNG * 0.25 * NM
		local cx, cz = math.floor(x / snap + 0.5) * snap, math.floor(z / snap + 0.5) * snap
		local count = pnum("FPL_WPT_COUNT")
		if count >= 1 then
			local a = math.max(1, math.min(count, math.floor(pnum("FPL_ACTIVE") + 0.5)))
			local ci = math.max(1, math.min(count, a + (math.max(1, pnum("MCD_LEGS_PG")) - 1) * 5))
			cx, cz = pnum("FPL_WPT_" .. ci .. "_X"), pnum("FPL_WPT_" .. ci .. "_Z")
		end
		local ck = 2.0 / S.MAPRNG
		local cpts = route_pts("FPL_", cx, cz, 1, 0)
		local cmod = has_mod and route_pts("FPL_MOD_", cx, cz, 1, 0) or {w = {}, l = {}}
		nd_blk, nd_names = tex_block(cpts, cmod, ck, 0, fpln, fpln_prov and has_mod, fpln_pri)
		drops = drop_block(cpts, ck, 0, fpln_pri)
		local labels
		grid, labels = chart_grid(cx, cz, ck)
		nav_parse()
		navs = nav_block(cx, cz, 1, 0, ck, 0, labels) .. tuned_block(cx, cz, 0, ck) .. tact_block(cx, cz, 1, 0, ck, 0)
		local ax, ay = (z - cz) / NM * ck, (x - cx) / NM * ck
		out("CHT" .. SFX .. "_AC_X", ax); out("CHT" .. SFX .. "_AC_Y", ay)
		out("CHT" .. SFX .. "_AC_ROT", -hdg)
		out("CHT" .. SFX .. "_AC_ON", (math.abs(ax) < 0.97 and math.abs(ay) < 0.90) and 1 or 0)
	else
		out("CHT" .. SFX .. "_AC_ON", 0)
		nd_blk, nd_names = tex_block(pts, mod, map_k, nd_ry, fpln and map_on, fpln_prov and has_mod, fpln_pri)
		drops = drop_block(pts, map_k, nd_ry, fpln_pri and map_on)
		if x and hdg and map_on then
			nav_parse()
			ex_labels, ex_segs = map_extras(pts, x, z, hdg, map_k, nd_ry, fpln_pri)
			navs = nav_block(x, z, math.cos(hdg), math.sin(hdg), map_k, nd_ry, ex_labels) .. tuned_block(x, z, hdg, map_k)
			       .. tact_block(x, z, math.cos(hdg), math.sin(hdg), map_k, nd_ry)
		end
	end
	local pfp = ""
	if x and hdg and map_on and S.PFP == 1 and S.NDREF < 2 then
		local vn, _vy, ve = sensor("getSelfVelocity")
		if type(vn) == "table" then vn, ve = vn.x or vn[1], vn.z or vn[3] end
		vn, ve = vn or 0, ve or 0
		local gs = math.sqrt(vn * vn + ve * ve)
		if gs > 15 then
			local roll = sensor("getRoll") or 0
			local w = 9.81 * math.tan(math.max(-1.2, math.min(1.2, roll))) / gs   -- rad/s, + right
			local ang = atan2(ve, vn) - hdg                                      -- track off the heading
			local px, py, P = 0, 0, {}
			for _t = 1, 12 do                                                    -- 12 x 5 s
				px, py = px + gs * 5 * math.sin(ang), py + gs * 5 * math.cos(ang)
				ang = ang + w * 5
				P[#P + 1] = string.format("%.4f %.4f", px / NM * map_k, py / NM * map_k)
			end
			pfp = " P " .. #P .. " " .. table.concat(P, " ")
		end
	end
	local xs = ""
	if x and hdg and map_on then
		local X = {}
		local function add(f1, r1, f2, r2, col)
			local x1, y1, x2, y2 = r1 * map_k, f1 * map_k, r2 * map_k, f2 * map_k
			if math.max(math.abs(x1), math.abs(y1), math.abs(x2), math.abs(y2)) < 3 and #X < 14 then
				X[#X + 1] = string.format("%.4f %.4f %.4f %.4f %d", x1, y1, x2, y2, col)
			end
		end
		local d = pts.pi
		if d and fpln_pri then
			local function at(a, b) return d.f + a * d.uf - b * d.ur, d.r + a * d.ur + b * d.uf end
			local function seg(a1, b1, a2, b2, col)
				local f1, r1 = at(a1, b1); local f2, r2 = at(a2, b2)
				add(f1, r1, f2, r2, col)
			end
			local run = math.max(0.5, d.run or 2)
			if S.MAPRNG <= 20 then
				seg(-0.25, -0.25, run, -0.25, 1); seg(run, -0.25, run, 0.25, 1)
				seg(run, 0.25, -0.25, 0.25, 1);   seg(-0.25, 0.25, -0.25, -0.25, 1)
			end
			if S.MAPRNG <= 40 then
				local a0 = -1
				if pts.slow then a0 = math.min(-0.25, (pts.slow.f - d.f) * d.uf + (pts.slow.r - d.r) * d.ur) end
				seg(a0, -3, run, -3, 3); seg(a0, 3, run, 3, 3)
			end
		end
		if S.PFP == 1 and S.NDREF < 2 then
			local vn, _vy, ve = sensor("getSelfVelocity")
			if type(vn) == "table" then vn, ve = vn.x or vn[1], vn.z or vn[3] end
			vn, ve = vn or 0, ve or 0
			local gs = math.sqrt(vn * vn + ve * ve) * 1.943844
			local vs = (sensor("getVerticalVelocity") or 0) * 196.85
			local dalt = pnum("ALT_SEL") - (sensor("getBarometricAltitude") or 0) * 3.28084
			if gs > 60 and math.abs(vs) > 200 and dalt * vs > 0 and math.abs(dalt) > 200 then
				local R = dalt / vs * gs / 60                                        -- NM
				local trk = atan2(ve, vn) - hdg
				if R * map_k < 1.8 then
					local pf, pr
					for i = -4, 4 do
						local a = trk + math.rad(5 * i)
						local f, r = R * math.cos(a), R * math.sin(a)
						if pf then add(pf, pr, f, r, 0) end
						pf, pr = f, r
					end
				end
			end
		end
		for _i, g in ipairs(ex_segs or {}) do if #X < 64 then X[#X + 1] = g end end
		if #X > 0 then xs = " X " .. #X .. " " .. table.concat(X, " ") end
	end
	local ppi_blk = tex_block(pts, mod, ppi_k, taws and -0.78 or -0.86, S.PPIPLN == 1 and side_shows(7), has_mod)
	out("RTE" .. SFX .. "_TEX", tex_seq
		.. "|" .. nd_blk .. " " .. ((map_on or chart) and act_name or "~")
		.. " @ " .. #nd_names .. ((#nd_names > 0) and (" " .. table.concat(nd_names, " ")) or "")
		.. navs .. pfp .. drops .. xs .. grid
		.. "|" .. ppi_blk)
end

function post_initialize() publish(); route() end
local shown_prev = -1
local knobs_synced = false
function update()
	life_t = life_t + DT
	if not knobs_synced then
		knobs_synced = true
		move_knob(KNOB_RNG, knob_val(MAP_RNGS, S.MAPRNG))
		move_knob(KNOB_INTVL, knob_val(RING_INTVLS, S.INTVL))
	end
	route_t = route_t + DT
	local shown = (side_shows(6) and 1 or 0) + (side_shows(7) and 2 or 0) + (side_shows(13) and 4 or 0)
	if route_t >= 0.2 or shown ~= shown_prev then route_t = 0; shown_prev = shown; route() end
end

need_to_be_closed = false
