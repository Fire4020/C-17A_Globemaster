-- Flight management (loaded by Systems/mcd_device.lua, one for all four MCDs): the route
local M = {}
local DB = dofile(LockOn_Options.script_path .. "Systems/nav_db.lua")
local AD = dofile(LockOn_Options.script_path .. "Systems/mcd_airdrop.lua")   -- airdrop (A/D mode)
local DIAG = false
M.DB = DB
local R_EARTH_NM = 3440.065
local D2R, R2D = math.pi / 180, 180 / math.pi
local atan2 = math.atan2 or math.atan
local NM_M, FT_M = 1852, 0.3048

-- state
M.rt = {}
M.active = 1              -- active waypoint (index in M.rt)
M.from = nil
M.mod = nil               -- MOD route: {rt, active, from}
M.legs_pg, M.sel, M.gen_seen = 1, 1, -1
M.fd_on = true
M.crz_alt = nil
M.des_angle = 3.0         -- VNAV descent angle (deg)
M.hold = nil
M.hold_in = {crs = nil, turn = 1, mins = 1.0}   -- HOLD page entries
M.fix = nil               -- FIX page: {name, lat, lon}
-- default DEP DIST 5 NM, FAF DIST 10 NM
M.da = {dep_apt = nil, dep_rwy = nil, arr_apt = nil, arr_rwy = nil, dep_dist = 5, faf_dist = 10}
M.msg = nil
M.OPT_DEF = {auto = true, trans = 1, dist = 1.0, maxlead = 8, bank = 25, icpt = 45}
M.opt = {}
for k, v in pairs(M.OPT_DEF) do M.opt[k] = v end
local seq_said = nil
M.reserve = 20000         -- FUEL PLAN reserve (lb)
M.mins = nil
M.sec, M.sec_pg = {}, 1
local ll_count = 0
M.name_h, M.name_set = {}, {}
local unable_said = false

local function pnum(name) return tonumber(get_param_handle(name):get()) or 0 end
local function pstr(name) local v = get_param_handle(name):get(); return type(v) == "string" and v or "" end

local function sensor(fn)
	local S = get_base_data and get_base_data()
	if not S or not S[fn] then return nil end
	local ok, a, b, c = pcall(S[fn])
	if not ok or a == nil then ok, a, b, c = pcall(S[fn], S) end
	if ok then return a, b, c end
	return nil
end
local function own_latlon()
	local x, y, z = sensor("getSelfCoordinates")
	if not x or not lo_to_geo_coords then return nil end
	local ok, g = pcall(lo_to_geo_coords, x, z)
	if ok and type(g) == "table" then return g.lat or g[1], g.lon or g[2], x, z end
	return nil
end
local function velocity()                                -- north, east (m/s)
	local vx, vy, vz = sensor("getSelfVelocity")
	if type(vx) == "table" then vx, vz = vx.x or vx[1], vx.z or vx[3] end
	return vx or 0, vz or 0
end
local function magvar()                                  -- magnetic - true heading (deg)
	local t, m = sensor("getHeading"), sensor("getMagneticHeading")
	if not t or not m then return 0 end
	t = 2 * math.pi - t
	return (((m - t) * R2D + 540) % 360) - 180
end
local function wrap180(a) return ((a + 540) % 360) - 180 end
local function clamp(v, lo, hi) return v < lo and lo or (v > hi and hi or v) end

-- great circle distance (NM) and initial true course (deg)
local function dist_crs(la1, lo1, la2, lo2)
	local p1, p2, dl = la1 * D2R, la2 * D2R, (lo2 - lo1) * D2R
	local a = math.sin((p2 - p1) / 2) ^ 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ^ 2
	local d = 2 * R_EARTH_NM * math.asin(math.min(1, math.sqrt(a)))
	local y = math.sin(dl) * math.cos(p2)
	local x = math.cos(p1) * math.sin(p2) - math.sin(p1) * math.cos(p2) * math.cos(dl)
	return d, (atan2(y, x) * R2D + 360) % 360
end
-- point d NM from (la, lo) on true course c
local function offset(la, lo, c, d)
	local p1, l1, dr, th = la * D2R, lo * D2R, d / R_EARTH_NM, c * D2R
	local p2 = math.asin(math.sin(p1) * math.cos(dr) + math.cos(p1) * math.sin(dr) * math.cos(th))
	local l2 = l1 + atan2(math.sin(th) * math.sin(dr) * math.cos(p1), math.cos(dr) - math.sin(p1) * math.sin(p2))
	return p2 * R2D, ((l2 * R2D + 540) % 360) - 180
end
local function leg_geom(la, lo, A, B)
	local dab, cab = dist_crs(A.lat, A.lon, B.lat, B.lon)
	local dap, cap = dist_crs(A.lat, A.lon, la, lo)
	local e = (cap - cab) * D2R
	local xtk = math.asin(clamp(math.sin(dap / R_EARTH_NM) * math.sin(e), -1, 1)) * R_EARTH_NM
	local atd = dap * math.cos(e)
	if dab < 0.05 then local d, c = dist_crs(la, lo, B.lat, B.lon); return 0, d, c end
	local ala, alo = offset(A.lat, A.lon, cab, clamp(atd, 0, dab))
	local _d, cnow = dist_crs(ala, alo, B.lat, B.lon)
	if dab - atd < 0.5 then cnow = cab end
	return xtk, dab - atd, cnow
end

local function lo_xz(lat, lon)
	local la, lo, x, z = own_latlon()
	if not la then return 0, 0 end
	local gx = x + (lat - la) * 60 * NM_M
	local gz = z + (lon - lo) * 60 * NM_M * math.cos(la * D2R)
	local rx, rz = DB.xz_of(lat, lon, gx, gz)
	if rx then return rx, rz end
	return gx, gz
end

local function copy_rt(rt)
	local t = {}
	for i, w in ipairs(rt) do
		local ad
		if w.ad then ad = {}; for k, v in pairs(w.ad) do ad[k] = v end end
		t[i] = {name = w.name, lat = w.lat, lon = w.lon, alt = w.alt, spd = w.spd, fo = w.fo, x = w.x, z = w.z, ad = ad,
		        typ = w.typ, gen = w.gen, elev = w.elev}
	end
	return t
end

-- route load
local function reload()
	M.rt = {}
	for i = 1, pnum("DTC_WPT_COUNT") do
		local p = "DTC_WPT_" .. i .. "_"
		local name = pstr(p .. "NAME")
		M.rt[i] = {name = (name ~= "") and name:upper():sub(1, 6) or ("WPT" .. i), lat = pnum(p .. "LAT"),
		           lon = pnum(p .. "LON"), alt = pnum(p .. "ALT"), spd = pnum(p .. "SPD"), fo = false,
		           x = pnum(p .. "X"), z = pnum(p .. "Z")}
		local e = get_param_handle(p .. "ELEV"):get()
		if tonumber(e) and tonumber(e) > -9999 then M.rt[i].elev = tonumber(e) end    -- ground (ft)
		local s = pstr(p .. "AD")
		if s ~= "" then
			local v = {}
			for f in s:gmatch("[^|]+") do v[#v + 1] = tonumber(f) end
			local function g(k) local x = v[k]; if x and x >= 0 then return x end return nil end
			if #v >= 12 and (g(1) or 0) > 0 then
				M.rt[i].ad = {mode = g(1), load = g(2) or 1, load_set = g(2) ~= nil, alt = g(3), spd = g(4), crs_true = g(5), ipd = g(6),
				              run = g(7), esc = g(8), escd = g(9), rt = g(10), pass = g(11), rtw = g(12)}
			end
		end
	end
	M.active, M.from, M.mod, M.hold, M.past_end = 1, nil, nil, nil, false
	M.legs_pg, M.sel = 1, 1
	local la, lo = own_latlon()
	if la and #M.rt > 1 then
		local d = dist_crs(la, lo, M.rt[1].lat, M.rt[1].lon)
		if d < 3 then M.active = 2 end
	end
	if M.plan_drops then M.plan_drops() end
end

-- the route the pages show: MOD while there is one
local function shown() return M.mod and M.mod.rt or M.rt, M.mod and M.mod.active or M.active end
local function start_mod()
	if not M.mod then
		M.mod = {rt = copy_rt(M.rt), active = M.active, from = M.from}
	end
	return M.mod
end

-- entries
local function parse_latlon(s)
	local h1, rest = s:match("^([NS])(.+)$")
	if not h1 then return nil end
	local p = rest:find("[EW]")
	if not p then return nil end
	local a, h2, b = rest:sub(1, p - 1), rest:sub(p, p), rest:sub(p + 1)
	local function dm(str, ddig)
		if not str:match("^%d+%.?%d*$") then return nil end
		local ip = str:match("^(%d+)")
		if #ip == ddig then return tonumber(ip) end
		if #ip ~= ddig + 2 then return nil end
		local d, m = tonumber(str:sub(1, ddig)), tonumber(str:sub(ddig + 1))
		if not m or m >= 60 then return nil end
		return d + m / 60
	end
	local lat, lon = dm(a, 2), dm(b, 3)
	if not lat or not lon or lat > 90 or lon > 180 then return nil end
	if h1 == "S" then lat = -lat end
	if h2 == "W" then lon = -lon end
	return lat, lon
end
local function find_name(rt, name, from)
	for i = from or 1, #rt do if rt[i].name == name then return i end end
	for i = 1, (from or 1) - 1 do if rt[i].name == name then return i end end
	return nil
end
local function new_point(lat, lon)
	ll_count = ll_count % 99 + 1
	local x, z = lo_xz(lat, lon)
	return {name = string.format("LL%02d", ll_count), lat = lat, lon = lon, alt = 0, spd = 0, fo = false, x = x, z = z}
end
local function parse_spd_alt(s)
	local a, b = s:match("^([^/]*)/(.*)$")
	if not a then
		if s:match("^%d%d%d$") then a, b = s, "" else a, b = "", s end
	end
	local spd, alt
	if a ~= "" then
		spd = tonumber(a)
		if not spd or spd < 60 or spd > 500 or not a:match("^%d+$") then return nil end
	end
	if b ~= "" then
		local fl = b:match("^FL(%d+)$")
		if fl then alt = tonumber(fl) * 100
		elseif b:match("^%d+$") then alt = tonumber(b) else return nil end
		if alt > 60000 then return nil end
	end
	if not spd and not alt then return nil end
	return spd, alt
end

-- pages: LEGS / WAYPOINT DATA
function M.npages()
	local rt, act = shown()
	local n = #rt - act + 1
	return math.max(1, math.ceil(math.max(n, 0) / 5))
end
function M.page_step(dir)
	M.legs_pg = ((M.legs_pg - 1 + dir) % M.npages()) + 1
end
local function row_index(r)
	local _rt, act = shown()
	return act + (M.legs_pg - 1) * 5 + (r - 1)
end
function M.row_wpt(r)
	local rt = shown()
	local i = row_index(r)
	return (i <= #rt) and i or nil
end

local build_drop
local function drop_removed(m, w)
	if w and w.ad and w.ad.id and not w.ad.rep then build_drop(m, w.ad.id, magvar()) end
end

function M.legs_lsk(k, sp)
	if k == 6 then
		if M.mod then M.mod = nil; M.legs_pg = 1; return "ok" end
		return nil
	end
	if k > 12 or k == 12 then return nil end
	local r = (k <= 5) and k or (k - 6)
	local rt, act = shown()
	local i = row_index(r)
	if k <= 5 then
		if sp == "" then
			if i <= #rt then M.sel = i; return "wpt" end
			return nil
		end
		if sp == "DELETE" then
			if i > #rt then return "bad" end
			local m = start_mod()
			local gone = table.remove(m.rt, i)
			if #m.rt == 0 then m.active = 1
			elseif i == m.active then
				m.from = M.ppos_point()                -- the next one, straight from here
				if m.active > #m.rt then m.active = #m.rt end
			elseif i < m.active then m.active = m.active - 1 end
			drop_removed(m, gone)
			m.changed = true
			return "ok"
		end
		local m = start_mod()
		local j = find_name(m.rt, sp, m.active)
		local target = math.min(i, #m.rt + 1)
		if j then
			if j >= target then
				local gone = {}
				for _n = target, j - 1 do gone[#gone + 1] = table.remove(m.rt, target) end   -- straight to it
				if target == m.active then m.from = M.ppos_point() end
				for _n, w in ipairs(gone) do drop_removed(m, w) end
			else
				local w = m.rt[j]
				table.insert(m.rt, target, {name = w.name, lat = w.lat, lon = w.lon, alt = w.alt, spd = w.spd,
				                            fo = false, x = w.x, z = w.z, elev = w.elev})
				if target == m.active then m.from = M.ppos_point() end
			end
			m.changed = true
			return "ok"
		end
		local lat, lon = parse_latlon(sp)
		local np
		if lat then np = new_point(lat, lon)
		else
			local la0, lo0 = own_latlon()
			local f = DB.find(sp, la0, lo0)                 -- an airport (ICAO) or a navaid
			if f then np = new_point(f.lat, f.lon); np.name = f.ident:sub(1, 6) end
		end
		if not np then
			if not M.mod.changed then M.mod = nil end
			return "bad"
		end
		table.insert(m.rt, target, np)
		if target == m.active then m.from = M.ppos_point() end
		m.changed = true
		return "ok"
	end
	if sp == "" and i <= #rt then M.sel = i; return "ad" end
	if i > #rt or sp == "" or sp == "DELETE" then return sp == "DELETE" and "bad" or nil end
	local spd, alt = parse_spd_alt(sp)
	if not spd and not alt then return "bad" end
	local m = start_mod()
	if spd then m.rt[i].spd = spd end
	if alt then m.rt[i].alt = alt end
	m.changed = true
	return "ok"
end
function M.ppos_point()
	local la, lo = own_latlon()
	if la then return {lat = la, lon = lo} end
	return nil
end

function M.exec()
	if not M.mod then return false end
	M.rt, M.active, M.from = M.mod.rt, M.mod.active, M.mod.from
	M.past_end = false
	if M.mod.hold then M.hold = M.mod.hold end
	M.mod = nil
	local h = M.hold
	if h and h.lat then
		local w = M.rt[h.fix]
		if not (w and w.lat == h.lat and w.lon == h.lon) then
			local best
			for j, v in ipairs(M.rt) do
				if v.lat == h.lat and v.lon == h.lon and (not best or math.abs(j - h.fix) < math.abs(best - h.fix)) then best = j end
			end
			if best then h.fix = best
			elseif not h.active then M.hold = nil end           -- its waypoint is gone
		end
	end
	if M.active > #M.rt then M.active = math.max(1, #M.rt) end
	M.legs_pg = 1
	unable_said = false
	return true
end

-- WAYPOINT DATA: 5L fly-over / fly-by
function M.wpt_lsk(k)
	if k == 5 then
		local rt = shown()
		local w = rt[M.sel]
		if w then w.fo = not w.fo; return "ok" end
	end
	return nil
end
function M.select_row(r)
	local i = M.row_wpt(r)
	if i then M.sel = i; return true end
	return false
end
function M.sel_step(dir)
	local rt = shown()
	if #rt > 0 then M.sel = ((M.sel - 1 + dir) % #rt) + 1 end
end

-- the drop's route
local drop_n = 0
local function gen_point(name, lat, lon, typ, id, alt, spd, fo)
	local x, z = lo_xz(lat, lon)
	return {name = name, lat = lat, lon = lon, alt = alt or 0, spd = spd or 0, fo = fo or false, x = x, z = z,
	        typ = typ, gen = id}
end
local function has_gen(rt, id)
	for _i, w in ipairs(rt) do if w.gen == id then return true end end
	return false
end
function build_drop(m, id, mv)
	local act_gen = m.rt[m.active] and m.rt[m.active].gen == id
	local i = 1
	while i <= #m.rt do                                   -- out with the old ones
		if m.rt[i].gen == id then
			table.remove(m.rt, i)
			if i < m.active then m.active = m.active - 1 end
		else i = i + 1 end
	end
	if act_gen then m.from = M.ppos_point() end           -- flying to one: straight from here
	local pi
	for j, w in ipairs(m.rt) do if w.ad and w.ad.id == id and not w.ad.rep then pi = j; break end end
	if m.active > #m.rt then m.active = math.max(1, #m.rt) end
	if not pi then return end
	local P, ad = m.rt[pi], m.rt[pi].ad
	if (ad.mode or 0) == 0 then return pi end
	local prev, crs = m.rt[pi - 1], nil
	local prev_is_ip = prev and AD.is_ip(prev)
	if ad.crs then crs = (ad.crs - mv) % 360
	elseif prev then
		local d, c = dist_crs(prev.lat, prev.lon, P.lat, P.lon)
		if d > 0.05 then crs = c end
		if d > 0.05 and d <= AD.rv(ad, "ipd") + 0.5 then prev_is_ip = true end
	end
	if not crs then
		local la, lo = own_latlon()
		crs = 0
		if la then local _d, c = dist_crs(la, lo, P.lat, P.lon); crs = c end
	end
	if ad.alt and not P.elev then
		if not P.x then P.x, P.z = lo_xz(P.lat, P.lon) end
		local g = DB.ground_ft(P.x, P.z)
		if g then P.elev = math.floor(g + 0.5) end
	end
	if ad.alt and P.elev then P.alt = math.floor((P.elev + ad.alt) / 10 + 0.5) * 10 end
	P.spd = ad.spd or AD.LOADS[AD.load_of(ad)].spd
	local alt, spd = P.alt, P.spd
	local function ins(at, w)
		table.insert(m.rt, at, w)
		if at <= m.active and #m.rt > 1 then m.active = m.active + 1 end
	end
	-- IP
	local ip = prev
	if prev_is_ip then
		prev.spd = spd                                     -- the crew's own IP: drop speed from there
		if ad.alt and P.elev then prev.alt = alt end
	else
		local la, lo = offset(P.lat, P.lon, (crs + 180) % 360, AD.rv(ad, "ipd"))
		ip = gen_point("IP", la, lo, "IP", id, alt, spd)
		local to_pi = (m.active == pi)
		ins(pi, ip); pi = pi + 1
		if to_pi then
			local ola, olo = own_latlon()
			if ola then
				local d, c = dist_crs(ola, olo, ip.lat, ip.lon)
				if d > 0.3 and math.abs(wrap180(c - crs)) < 90 then m.active = pi - 1 end
			end
		end
	end
	-- after the PI: racetrack passes, then the escape
	local run, at = AD.rv(ad, "run"), pi + 1
	local function add(w) ins(at, w); at = at + 1 end
	local rtm = AD.rv(ad, "rt")
	if rtm > 0 then
		local sd, w = (rtm == 2) and -90 or 90, AD.rv(ad, "rtw")
		local kt = (ad.spd or AD.LOADS[AD.load_of(ad)].spd) * (1 + 0.02 * math.max(0, P.alt or 0) / 1000)
		w = math.max(w, 2.2 * kt * kt / (68625 * math.tan(25 * D2R)))
		for p = 2, AD.rv(ad, "pass") do
			local a1, o1 = offset(P.lat, P.lon, crs, run)
			local a2, o2 = offset(a1, o1, (crs + sd) % 360, w)
			local a4, o4 = offset(ip.lat, ip.lon, (crs + 180) % 360, run)
			local a3, o3 = offset(a4, o4, (crs + sd) % 360, w)
			add(gen_point("RT" .. p .. "A", a1, o1, "RT", id, alt, spd, true))
			add(gen_point("RT" .. p .. "B", a2, o2, "RT", id, alt, spd))
			add(gen_point("RT" .. p .. "C", a3, o3, "RT", id, alt, spd))
			add(gen_point("RT" .. p .. "D", a4, o4, "RT", id, alt, spd))
			add(gen_point("IP" .. p, ip.lat, ip.lon, "IP", id, alt, spd))
			local again = gen_point(P.name, P.lat, P.lon, nil, id, P.alt, P.spd, P.fo)
			again.ad = {}
			for k, v in pairs(ad) do again.ad[k] = v end
			again.ad.rep = true
			add(again)
		end
	end
	local esc = AD.rv(ad, "esc")
	if esc > 0 then
		local a1, o1 = offset(P.lat, P.lon, crs, run)
		add(gen_point("DZX", a1, o1, "DZX", id, alt, spd, true))
		local ec
		if ad.ecrs then ec = (ad.ecrs - mv) % 360
		elseif esc == 1 then ec = crs
		else ec = (crs + ((esc == 2) and -90 or 90)) % 360 end
		local a2, o2 = offset(a1, o1, ec, AD.rv(ad, "escd"))
		add(gen_point("ESC", a2, o2, "ESC", id, 0, 0))
	end
	return pi
end
function M.plan_drops()
	local list = {}
	for _i, w in ipairs(M.rt) do if w.ad and not w.ad.id and not w.ad.rep then list[#list + 1] = w end end
	if #list == 0 then return end
	local mv = magvar()
	local m = {rt = M.rt, active = M.active, from = M.from}
	for _i, w in ipairs(list) do
		local ad = w.ad
		if ad.crs_true then
			ad.crs = math.floor((ad.crs_true + mv) % 360 + 0.5)
			if ad.crs == 0 then ad.crs = 360 end
			ad.crs_true = nil
		end
		drop_n = drop_n + 1; ad.id = drop_n
		build_drop(m, ad.id, mv)
	end
	M.active, M.from = m.active, m.from
end

local function mod_wpt()
	local m = start_mod()
	local w = m.rt[M.sel]
	if not w then return nil end
	if w.ad and w.ad.rep then
		for j, v in ipairs(m.rt) do
			if v.ad and v.ad.id == w.ad.id and not v.ad.rep then M.sel = j; w = v; break end
		end
	end
	w.ad = w.ad or AD.settings(w) or {mode = 0, load = 1}
	return w, w.ad
end
local function rebuild_drop(w)
	local ad = w.ad
	if not ad then return end
	if ad.rep then return end
	if not ad.id then drop_n = drop_n + 1; ad.id = drop_n end
	local rt = shown()
	if (ad.mode or 0) == 0 and not has_gen(rt, ad.id) then return end
	local m = start_mod()
	M.sel = build_drop(m, ad.id, magvar()) or M.sel           -- the pages stay on the drop waypoint
	m.changed = true
end

-- 82 AIRDROP DATA
local function num(s) return tonumber(s) end
local function primary_wpt(rt, w)
	if w and w.ad and w.ad.rep then
		for j, v in ipairs(rt) do
			if v.ad and v.ad.id == w.ad.id and not v.ad.rep then M.sel = j; return v end
		end
	end
	return w
end
local function pair(s)
	local a, b = s:match("^([%d%.]*)/([%d%.]*)$")
	if not a then return nil end
	return (a ~= "") and tonumber(a) or false, (b ~= "") and tonumber(b) or false
end
function M.ad_lsk(k, sp)
	local rt = shown()
	local w = primary_wpt(rt, rt[M.sel])
	if not w then return nil end
	if k == 6 then return 80 end                                -- <LEGS
	if k == 12 then return nil end                              -- RETURN>
	w.ad = w.ad or AD.settings(w) or {mode = 0, load = 1}
	local ad = w.ad
	local del = (sp == "DELETE")
	if k == 7 then                                              -- RELEASE: OFF / CARP / HARP
		if sp ~= "" then return "bad" end
		w, ad = mod_wpt()
		ad.mode = ((ad.mode or 0) + 1) % 3
		rebuild_drop(w)
		return "ok"
	elseif k == 2 then                                          -- LOAD: PER / HE / CDS
		if sp ~= "" then return "bad" end
		w, ad = mod_wpt()
		ad.load = (AD.load_of(ad) % #AD.LOADS) + 1
		ad.load_set = true
		rebuild_drop(w)
		return "ok"
	end
	if sp == "" then return nil end
	if k == 8 then
		if del then w, ad = mod_wpt(); ad.alt = nil; rebuild_drop(w); return "ok" end
		local v = num(sp); if not v or v < 100 or v > 35000 then return "bad" end
		w, ad = mod_wpt()
		ad.alt = v
		rebuild_drop(w)
	elseif k == 3 then
		if del then w, ad = mod_wpt(); ad.spd = nil; rebuild_drop(w); return "ok" end
		local v = num(sp); if not v or v < 100 or v > 300 then return "bad" end
		w, ad = mod_wpt()
		ad.spd = v
		rebuild_drop(w)
	elseif k == 9 then                                          -- DZ CRS (deg magnetic)
		if del then w, ad = mod_wpt(); ad.crs = nil; rebuild_drop(w); return "ok" end
		local v = num(sp); if not v or v < 0 or v > 360 then return "bad" end
		w, ad = mod_wpt()
		ad.crs = v % 360
		rebuild_drop(w)
	elseif k == 4 or k == 10 then                               -- FTT / TFC, VD / ROF
		local k1, k2 = (k == 4) and "ftt" or "vd", (k == 4) and "tfc" or "rof"
		if del then ad[k1], ad[k2] = nil, nil; return "ok" end
		local a, b = pair(sp)
		if a == nil then return "bad" end
		if a then ad[k1] = a end
		if b then ad[k2] = b end
	elseif k == 5 then                                          -- GREEN (s)
		if del then ad.green = nil; return "ok" end
		local v = num(sp); if not v or v <= 0 or v > 120 then return "bad" end
		ad.green = v
	elseif k == 11 then                                         -- DZ WIND ddd/ss
		if del then ad.wdir, ad.wspd = nil, nil; return "ok" end
		local a, b = pair(sp)
		if not a or not b or a > 360 or b > 99 then return "bad" end
		ad.wdir, ad.wspd = a % 360, b
	else
		return nil
	end
	return "ok"
end

function M.ad2_lsk(k, sp)
	local rt = shown()
	local w = primary_wpt(rt, rt[M.sel])
	if not w then return nil end
	if k == 6 then return 80 end
	if k == 12 then return nil end
	w.ad = w.ad or AD.settings(w) or {mode = 0, load = 1}
	local ad = w.ad
	local del = (sp == "DELETE")
	if k == 7 then                                              -- EXIT: DOOR / RAMP (personnel)
		if sp ~= "" or AD.load_of(ad) ~= 1 then return "bad" end
		ad.exit = ((ad.exit or 1) == 1) and 2 or 1
		return "ok"
	end
	if sp == "" then return nil end
	if k == 1 then                                              -- FUZ STA
		if del then ad.fs = nil; return "ok" end
		local v = num(sp); if not v or v < 300 or v > 1400 then return "bad" end
		ad.fs = v
	elseif k == 2 then                                          -- EXIT TIME
		if del then ad.tex = nil; return "ok" end
		local v = num(sp); if not v or v < 0 or v > 30 then return "bad" end
		ad.tex = v
	elseif k == 8 then                                          -- DECK ANGLE (TO: range +-9 deg)
		if del then ad.deck = nil; return "ok" end
		local v = tonumber(sp); if not v or v < -9 or v > 9 then return "bad" end
		ad.deck = v
	else
		return nil
	end
	return "ok"
end

local RT_NEXT = {[0] = 2, [2] = 3, [3] = 0}
local AD3_NUM = {[1] = {"ipd", 0.5, 30}, [3] = {"pass", 2, 6}, [4] = {"rtw", 0.5, 10},
                 [8] = {"ecrs", 0, 360}, [9] = {"escd", 0.5, 30}, [10] = {"run", 0.5, 10}}
function M.ad3_lsk(k, sp)
	local rt = shown()
	if not rt[M.sel] then return nil end
	if k == 6 then return 80 end
	if k == 12 then return nil end
	local w, ad
	if k == 7 or k == 2 then                                    -- ESCAPE / RACETRACK: next
		if sp ~= "" then return "bad" end
		w, ad = mod_wpt()
		if k == 7 then ad.esc = (AD.rv(ad, "esc") + 1) % 4
		else ad.rt = RT_NEXT[AD.rv(ad, "rt")] or 0 end
		rebuild_drop(w)
		return "ok"
	end
	local f = AD3_NUM[k]
	if not f or sp == "" then return nil end
	if sp == "DELETE" then
		w, ad = mod_wpt(); ad[f[1]] = nil
	else
		local v = tonumber(sp)
		if not v or v < f[2] or v > f[3] then return "bad" end
		if f[1] == "pass" then v = math.floor(v + 0.5) end
		if f[1] == "ecrs" then v = v % 360 end
		w, ad = mod_wpt(); ad[f[1]] = v
	end
	rebuild_drop(w)
	return "ok"
end

-- FIX / HOLD / DEP ARR / VNAV pages
local function resolve(sp)                      -- a route name or a lat / lon -> point
	local rt = shown()
	local j = find_name(rt, sp)
	if j then return {name = rt[j].name, lat = rt[j].lat, lon = rt[j].lon}, j end
	local lat, lon = parse_latlon(sp)
	if lat then return {name = "FIX", lat = lat, lon = lon} end
	local la0, lo0 = own_latlon()
	local f = DB.find(sp, la0, lo0)
	if f then return {name = f.ident:sub(1, 6), lat = f.lat, lon = f.lon, db = true} end
	return nil
end
function M.fix_lsk(k, sp)
	if k == 1 then
		if sp == "DELETE" then M.fix = nil; return "ok" end
		if sp == "" then return nil end
		local p = resolve(sp)
		if not p then return "bad" end
		M.fix = p
		return "ok"
	elseif k == 3 and M.fix then                 -- <DIR TO the fix
		local m = start_mod()
		local j = find_name(m.rt, M.fix.name, m.active)
		if j and M.fix.name ~= "FIX" and not M.fix.db then
			for _n = m.active, j - 1 do table.remove(m.rt, m.active) end
		else
			local w = new_point(M.fix.lat, M.fix.lon)
			if M.fix.db then w.name = M.fix.name end
			table.insert(m.rt, m.active, w)
		end
		m.from = M.ppos_point()
		m.changed = true
		return 80                                -- to the LEGS page (MOD)
	end
	return nil
end

local function hold_points(h, rt)
	local w = rt[h.fix]
	if not w then return nil end
	local gs = math.max(140, M.gs or 0)
	local R = gs * gs / (68625 * math.tan(M.opt.bank * D2R))    -- turn radius (NM), gs kt
	local L = math.max(2, gs * h.mins / 60)                       -- leg length (NM)
	local out_crs = (h.crs + 180) % 360
	local side = (h.crs + 90 * h.turn) % 360
	local a_la, a_lo = offset(w.lat, w.lon, side, 2 * R)          -- abeam the fix, outbound side
	local b_la, b_lo = offset(a_la, a_lo, out_crs, L)
	local c_la, c_lo = offset(w.lat, w.lon, out_crs, L)           -- start of the inbound leg
	return {{lat = a_la, lon = a_lo}, {lat = b_la, lon = b_lo}, {lat = c_la, lon = c_lo}, {lat = w.lat, lon = w.lon}}
end
function M.hold_lsk(k, sp)
	local rt, act = shown()
	if k == 1 then                               -- HOLD FIX: a route waypoint
		if sp == "" or sp == "DELETE" then return sp == "DELETE" and "bad" or nil end
		local j = find_name(rt, sp, act)
		if not j then return "bad" end
		M.hold_in.fix = j
		return "ok"
	elseif k == 2 then                           -- INBD CRS / TURN: 270/L, 270, /R
		if sp == "" then return nil end
		local a, b = sp:match("^(%d*)/?([LR]?)$")
		if not a or (a == "" and b == "") then return "bad" end
		if a ~= "" then
			local c = tonumber(a)
			if c > 360 then return "bad" end
			M.hold_in.crs = (c - magvar()) % 360          -- entered magnetic, kept true
		end
		if b ~= "" then M.hold_in.turn = (b == "R") and 1 or -1 end
		return "ok"
	elseif k == 3 then                           -- LEG TIME (min)
		local v = tonumber(sp)
		if not v or v < 0.5 or v > 5 then return "bad" end
		M.hold_in.mins = v
		return "ok"
	elseif k == 5 then                           -- <HOLD AT / <EXIT HOLD
		if M.hold then
			local was_active = M.hold.active
			if was_active and M.active == M.hold.fix and M.active < #M.rt then M.active = M.active + 1 end
			M.hold = nil
			if was_active then M.from = M.ppos_point() end
			return "ok"
		end
		local fix = M.hold_in.fix or act
		if not rt[fix] then return "bad" end
		local crs = M.hold_in.crs
		if not crs then                          -- default: the course into the fix
			local A = (fix > 1) and rt[fix - 1] or M.ppos_point()
			if A then local _d, c = dist_crs(A.lat, A.lon, rt[fix].lat, rt[fix].lon); crs = c else crs = 0 end
		end
		local m = start_mod()
		m.hold = {fix = fix, crs = crs, turn = M.hold_in.turn, mins = M.hold_in.mins, active = false, leg = 4,
		          lat = rt[fix].lat, lon = rt[fix].lon}
		m.changed = true
		return "ok"
	end
	return nil
end

function M.dep_airport()
	if M.da.dep_apt then return DB.airport(M.da.dep_apt) end
	local w = M.rt[1]
	if w then local a = DB.nearest_airport(w.lat, w.lon, 5); if a then return a end end
	local la, lo = own_latlon()
	if la then return (DB.nearest_airport(la, lo, 5)) end
	return nil
end
function M.arr_airport()
	if M.da.arr_apt then return DB.airport(M.da.arr_apt) end
	local w = M.rt[#M.rt]
	if w and #M.rt > 1 then return (DB.nearest_airport(w.lat, w.lon, 5)) end
	return nil
end
function M.dep_runway()
	local a = M.dep_airport()
	if not a then return nil end
	if M.da.dep_rwy then return DB.runway(a, M.da.dep_rwy) end
	local la, lo = own_latlon()
	if la and pnum("WOW") > 0.5 and dist_crs(la, lo, a.lat, a.lon) < 3 then
		local h = sensor("getHeading")
		if h then
			local e, d = DB.runway_for_heading(a, (2 * math.pi - h) * R2D % 360)
			if e and d < 20 then return e end
		end
	end
	return nil
end
function M.arr_runway()
	local a = M.arr_airport()
	if a and M.da.arr_rwy then return DB.runway(a, M.da.arr_rwy) end
	return nil
end

function M.told_runway(sel)
	local air = pnum("WOW") < 0.5
	local e, apt, phase
	if sel then
		apt = DB.airport(sel.icao)
		e = apt and DB.runway(apt, sel.rwy)
		phase = 3
	else
		apt = air and M.arr_airport() or M.dep_airport()
		e = air and M.arr_runway() or M.dep_runway()
		phase = air and 2 or 1
	end
	if not e then return nil end
	local mv = magvar()
	local la, lo = own_latlon()
	local far = air or (la and dist_crs(la, lo, e.lat, e.lon) > 3) or false
	return {len = air and math.max(0, e.len - e.disp) or e.len, hdg = (e.hdg + mv + 360) % 360,
	        slope = e.slope, elev = e.elev, phase = phase, air = far,
	        label = ((apt and apt.icao or "") .. "/" .. e.id):sub(1, 8)}
end
function M.told_parse(sp, wind_dir, cur)
	sp = tostring(sp or ""):upper()
	local icao, rwy = sp:match("^(%u%w%w%w)/(%w+)$")
	if not icao then icao, rwy = sp:match("^(%u%w%w%w)(%d%d?[LCR]?)$") end
	if not icao then rwy = sp:match("^/(%w+)$"); icao = rwy and cur and cur.icao end
	if not icao then icao = sp:match("^(%u%w%w%w)$") end
	local apt = icao and DB.airport(icao)
	if not apt then return nil end
	if rwy then
		if not DB.runway(apt, rwy) then return nil end
		return {icao = apt.icao, rwy = rwy}
	end
	local e = DB.runway_for_heading(apt, ((wind_dir or 0) - magvar() + 360) % 360)
	if not e then return nil end
	return {icao = apt.icao, rwy = e.id}
end

local function insert_dep(m, e)
	local d = M.da
	local la, lo = offset(e.lat, e.lon, e.hdg, (e.len > 0 and e.len / 6076.12 or 0) + d.dep_dist)
	local w = new_point(la, lo); w.name = "DEP"
	w.alt = math.floor((e.elev + 1500) / 100 + 0.5) * 100
	table.insert(m.rt, 2, w)
	if m.active > 2 then m.active = m.active + 1 end
end
local function insert_arr(m, e)
	local d = M.da
	local gp = M.des_angle
	local la, lo = offset(e.lat, e.lon, (e.hdg + 180) % 360, d.faf_dist)
	local faf = new_point(la, lo); faf.name = "FAF"
	faf.alt = math.floor((e.elev + d.faf_dist * 6076.12 * math.tan(gp * D2R)) / 100 + 0.5) * 100
	local thr = new_point(e.lat, e.lon)
	thr.name = ("RW" .. e.id):sub(1, 6); thr.alt = math.floor(e.elev + 50); thr.fo = true
	local n = #m.rt
	local a = M.arr_airport()
	if a and m.rt[n] and dist_crs(m.rt[n].lat, m.rt[n].lon, a.lat, a.lon) < 5 then
		m.rt[n] = thr
		table.insert(m.rt, n, faf)
		if m.active > n then m.active = n end
	else
		m.rt[#m.rt + 1] = faf; m.rt[#m.rt + 1] = thr
	end
end

function M.plan_da()
	local s = pstr("DTC_WPT_DA")
	if s == "" then return end
	local v = {}
	for f in s:gmatch("[^|]+") do v[#v + 1] = f end
	if #v < 8 then return end
	local function code(k) local x = v[k]; if x and x ~= "-" then return x end return nil end
	local d = M.da
	DB.load()
	d.dep_apt, d.dep_rwy, d.arr_apt, d.arr_rwy = nil, nil, nil, nil
	local dep, arr = code(1), code(3)
	if dep and DB.airport(dep) then d.dep_apt = dep end
	if arr and DB.airport(arr) then d.arr_apt = arr end
	if not dep or d.dep_apt then
		local a, r = M.dep_airport(), code(2)
		if a and r and DB.runway(a, r) then d.dep_rwy = r:gsub("^RW", "") end
	end
	if not arr or d.arr_apt then
		local a, r = M.arr_airport(), code(4)
		if a and r and DB.runway(a, r) then d.arr_rwy = r:gsub("^RW", "") end
	end
	local dd, fd = tonumber(v[7]), tonumber(v[8])
	if dd and dd >= 1 and dd <= 30 then d.dep_dist = dd end
	if fd and fd >= 1 and fd <= 30 then d.faf_dist = fd end
	if #M.rt < 1 then return end
	local has = {}
	for _i, w in ipairs(M.rt) do has[w.name or ""] = true end
	if v[5] == "1" and not has.DEP and d.dep_rwy then
		local e = M.dep_runway()
		if e then insert_dep(M, e) end
	end
	if v[6] == "1" and not has.FAF and d.arr_rwy then
		local e = M.arr_runway()
		if e then insert_arr(M, e) end
	end
end

function M.da_lsk(k, sp)
	local d = M.da
	if k == 1 or k == 3 then
		local key = (k == 1) and "dep" or "arr"
		if sp == "" then return nil end
		if sp == "DELETE" then d[key .. "_apt"], d[key .. "_rwy"] = nil, nil; return "ok" end
		if not DB.airport(sp) then return "bad" end
		d[key .. "_apt"], d[key .. "_rwy"] = sp:upper(), nil
		return "ok"
	elseif k == 2 or k == 4 then                 -- DEP / ARR runway: 27, 27R, RW27
		local key = (k == 2) and "dep" or "arr"
		if sp == "" then return nil end
		if sp == "DELETE" then d[key .. "_rwy"] = nil; return "ok" end
		local a = (k == 2) and M.dep_airport() or M.arr_airport()
		if not a or not DB.runway(a, sp) then return "bad" end
		d[key .. "_rwy"] = sp:upper():gsub("^RW", "")
		return "ok"
	elseif k == 5 then
		local e = M.dep_runway()
		if not e or #shown() < 1 then return "bad" end
		local m = start_mod()
		insert_dep(m, e)
		m.changed = true
		return 80
	elseif k == 11 then
		local e = M.arr_runway()
		if not e or #shown() < 1 then return "bad" end
		local m = start_mod()
		insert_arr(m, e)
		m.changed = true
		return 80
	end
	return nil
end
function M.vnav_lsk(k, sp)
	if k == 1 then
		if sp == "DELETE" then M.crz_alt = nil; return "ok" end
		local fl = sp:match("^FL(%d+)$")
		local v = fl and tonumber(fl) * 100 or tonumber(sp)
		if not v or v < 1000 or v > 45000 then return "bad" end
		M.crz_alt = v
		return "ok"
	elseif k == 7 then
		local v = tonumber(sp)
		if not v or v < 1 or v > 6 then return "bad" end
		M.des_angle = v
		return "ok"
	end
	return nil
end

local OPT_NUM = {[3] = {"dist", 0.1, 20}, [4] = {"maxlead", 0.5, 20}, [7] = {"bank", 10, 30}, [8] = {"icpt", 15, 90}}
function M.opt_lsk(k, sp)
	local o = M.opt
	if k == 1 then
		if sp ~= "" then return "bad" end
		o.auto = not o.auto; seq_said = nil
		return "ok"
	elseif k == 2 then
		if sp ~= "" then return "bad" end
		o.trans = o.trans % 3 + 1
		return "ok"
	elseif OPT_NUM[k] then
		local f = OPT_NUM[k]
		if sp == "DELETE" then o[f[1]] = M.OPT_DEF[f[1]]; return "ok" end
		local v = tonumber(sp)
		if not v or v < f[2] or v > f[3] then return "bad" end
		o[f[1]] = v
		if k == 3 then o.trans = 2 end              -- a TRANS DIST entry selects DIST
		return "ok"
	elseif k == 9 then                                -- NEXT WPT
		if sp ~= "" then return "bad" end
		if M.active >= #M.rt then return "bad" end
		if M.hold and M.hold.active then M.hold = nil end
		M.active, M.from, M.legs_pg, M.past_end = M.active + 1, nil, 1, false
		if M.mod and M.mod.active < #M.mod.rt then M.mod.active, M.mod.from = M.mod.active + 1, nil end
		return "ok"
	end
	return nil
end

-- FUEL PLAN (page 25): 4L RESERVE (1000s of lb or lb), 6L PROGRESS
function M.fuel_lsk(k, sp)
	if k == 4 then
		if sp == "DELETE" then M.reserve = 20000; return "ok" end
		local v = tonumber(sp)
		if not v or v < 0 then return "bad" end
		if v < 1000 then v = v * 1000 end
		if v > 300000 then return "bad" end
		M.reserve = v
		return "ok"
	elseif k == 6 then return 48 end
	return nil
end
-- APPROACH (page 28): 5R MINIMUMS (ft), 6L DEP/ARR, 6R LDG DATA
function M.app_lsk(k, sp)
	if k == 11 then
		if sp == "DELETE" then M.mins = nil; return "ok" end
		local v = tonumber(sp)
		if not v or v < 0 or v > 15000 then return "bad" end
		M.mins = v
		return "ok"
	elseif k == 6 then return 49 elseif k == 12 then return 74 end
	return nil
end
-- PERFORMANCE (page 50): 6L VNAV
function M.prf_lsk(k, sp)
	if k == 6 then return 54 end
	return nil
end
function M.sec_npages() return math.max(1, math.ceil((#M.sec + 1) / 5)) end
function M.sec_step(dir) M.sec_pg = ((M.sec_pg - 1 + dir) % M.sec_npages()) + 1 end
function M.sec_lsk(k, sp)
	if k >= 1 and k <= 5 then
		local i = (M.sec_pg - 1) * 5 + k
		if sp == "" then return nil end
		if sp == "DELETE" then
			if not M.sec[i] then return "bad" end
			table.remove(M.sec, i)
			if M.sec_pg > M.sec_npages() then M.sec_pg = M.sec_npages() end
			return "ok"
		end
		local p
		local j = find_name(M.sec, sp)
		if j then local w = M.sec[j]; p = {name = w.name, lat = w.lat, lon = w.lon} else p = resolve(sp) end
		if not p then return "bad" end
		local np = {name = (p.name == "FIX") and nil or p.name, lat = p.lat, lon = p.lon, alt = 0, spd = 0, fo = false}
		np.x, np.z = lo_xz(p.lat, p.lon)
		if not np.name then ll_count = ll_count % 99 + 1; np.name = string.format("LL%02d", ll_count) end
		table.insert(M.sec, math.min(i, #M.sec + 1), np)
		return "ok"
	elseif k == 6 then                                   -- COPY ACTIVE
		if sp ~= "" then return "bad" end
		M.sec = copy_rt(M.rt); M.sec_pg = 1
		return "ok"
	elseif k == 12 then                                  -- ACTIVATE -> MOD
		if sp ~= "" or #M.sec == 0 then return "bad" end
		local rt = copy_rt(M.sec)
		local act = 1
		local la, lo = own_latlon()
		if la and #rt > 1 and dist_crs(la, lo, rt[1].lat, rt[1].lon) < 3 then act = 2 end
		M.mod = {rt = rt, active = act, from = M.ppos_point(), changed = true}
		M.legs_pg = 1
		return "ok"
	end
	return nil
end

-- names on the pages
function M.rows(page)
	local t = {}
	local rt = shown()
	if page == 80 then
		for r = 1, 5 do local i = M.row_wpt(r); t[r] = i and rt[i].name or "" end
	elseif (page == 81 or page == 82) and rt[M.sel] then
		t[1] = rt[M.sel].name
	elseif page == 48 then
		local a = M.active
		t[1] = M.rt[a] and M.rt[a].name or ""
		t[2] = M.rt[a + 1] and M.rt[a + 1].name or ""
		t[3] = (#M.rt > 0) and M.rt[#M.rt].name or ""
	elseif page == 44 then
		t[1] = M.fix and M.fix.name or ""
	elseif page == 52 then
		local fix = (M.hold and M.hold.fix) or M.hold_in.fix or M.active
		t[1] = rt[fix] and rt[fix].name or ""
	elseif page == 54 then
		t[3] = M.vnav_next_name or ""
	elseif page == 25 then
		t[2] = (#M.rt > 0) and M.rt[#M.rt].name or ""
	elseif page == 28 then
		local aa, ar = M.arr_airport(), M.arr_runway()
		t[1] = aa and aa.icao or ""
		t[2] = ar and ("RW" .. ar.id) or ""
	elseif page == 45 then
		for r = 1, 5 do local w = M.sec[(M.sec_pg - 1) * 5 + r]; t[r] = w and w.name or "" end
	elseif page == 49 then
		local da, aa = M.dep_airport(), M.arr_airport()
		local dr, ar = M.dep_runway(), M.arr_runway()
		t[1] = da and da.icao or ""
		t[2] = dr and ("RW" .. dr.id) or ""
		t[3] = aa and aa.icao or ""
		t[4] = ar and ("RW" .. ar.id) or ""
	end
	return t
end

-- update
local function hm(hours, prefix, out)
	local mins = math.floor(math.max(0, hours) * 60 + 0.5)
	out(prefix .. "_H", math.floor(mins / 60) % 100); out(prefix .. "_M", mins % 60)
end
local function eta_hhmm(hours)                   -- UTC hhmm of now + hours (model time)
	local t = 0
	if get_absolute_model_time then local ok, v = pcall(get_absolute_model_time); if ok and v then t = v end end
	local s = (t + hours * 3600) % 86400
	return math.floor(s / 3600) * 100 + math.floor(s % 3600 / 60)
end

local function sequence(la, lo, track, gs)
	if M.hold and M.hold.active then
		local h = M.hold
		local pts = h.pts
		local A = pts[(h.leg - 2) % 4 + 1]
		local B = pts[h.leg]
		local C = pts[h.leg % 4 + 1]
		local _x, togo, c1 = leg_geom(la, lo, A, B)
		local _d, c2 = dist_crs(B.lat, B.lon, C.lat, C.lon)
		local R = gs * gs / (68625 * math.tan(M.opt.bank * D2R))
		local lead = math.min(R * math.tan(math.min(math.abs(wrap180(c2 - c1)), 150) * D2R / 2), 4)
		if togo <= lead then h.leg = h.leg % 4 + 1 end
		return
	end
	local B = M.rt[M.active]
	if not B or M.active >= #M.rt then
		if B then
			local A0 = M.from or M.rt[M.active - 1]
			if A0 then local _x, tg = leg_geom(la, lo, A0, B); if tg < 0 then M.past_end = true end end
		end
		-- a hold at the last (or any) waypoint starts when it's reached
		if B and M.hold and not M.hold.active and M.hold.fix == M.active then
			local d = dist_crs(la, lo, B.lat, B.lon)
			if d < 1.0 then M.hold.active = true; M.hold.pts = hold_points(M.hold, M.rt); M.hold.leg = 1 end
		end
		return
	end
	local A = M.from or M.rt[M.active - 1] or {lat = la, lon = lo}
	local _x, togo, c1 = leg_geom(la, lo, A, B)
	local C = M.rt[M.active + 1]
	local _d, c2 = dist_crs(B.lat, B.lon, C.lat, C.lon)
	local lead = 0
	local holding_here = M.hold and not M.hold.active and M.hold.fix == M.active
	local ovfly = B.fo or M.opt.trans == 3
	if not ovfly and not holding_here then
		if M.opt.trans == 2 then
			lead = M.opt.dist                                    -- a set distance before it
		else
			local R = gs * gs / (68625 * math.tan(M.opt.bank * D2R))     -- turn radius (NM)
			lead = math.min(R * math.tan(math.min(math.abs(wrap180(c2 - c1)), 150) * D2R / 2), M.opt.maxlead)
		end
	end
	if togo <= math.max(lead, 0.05) or (ovfly and togo < 0) then
		if not M.opt.auto and not holding_here then          -- AUTO SEQ OFF: NEXT WPT on page 56
			if seq_said ~= M.active then seq_said = M.active; M.msg = "AUTO SEQ OFF" end
			return
		end
		if holding_here then
			M.hold.active = true; M.hold.pts = hold_points(M.hold, M.rt); M.hold.leg = 1
		else
			M.active = M.active + 1
			M.from = nil
			M.legs_pg = 1
		end
	end
end

-- distance along the route from here to each waypoint ahead (NM)
local function along(la, lo, rt, act, from)
	local D, d = {}, 0
	local pla, plo = la, lo
	for i = act, #rt do
		local w = rt[i]
		if pla then d = d + dist_crs(pla, plo, w.lat, w.lon) end
		D[i] = d
		pla, plo = w.lat, w.lon
	end
	return D
end

-- nearby airports / navaids
local NAV_KIND = {VOR = "V", VORDME = "V", VORTAC = "T", TACAN = "T", DME = "D", NDB = "N"}
M.nav_n, M.nav_seq = 0, 0
local function nav_near(out, la, lo)
	M.nav_n = M.nav_n + 1
	if M.nav_n < 150 or (M.nav_n - 150) % 40 ~= 0 or not la then return end
	DB.load()
	local cand = {}
	for _i, a in ipairs(DB.apts) do
		if math.abs(a.lat - la) < 6 and #a.rwys > 0 then
			if not a.longest then
				a.longest = 0
				for _j, r in ipairs(a.rwys) do a.longest = math.max(a.longest, tonumber(r[13]) or 0) end
			end
			if a.longest >= 3500 then
				local d = dist_crs(la, lo, a.lat, a.lon)
				if d <= 330 then cand[#cand + 1] = {k = "A", it = a, id = a.icao, d = d} end
			end
		end
	end
	for id, list in pairs(DB.navs or {}) do
		for _i, n in ipairs(list) do
			local k = NAV_KIND[n.type]
			if k and math.abs(n.lat - la) < 6 then
				local d = dist_crs(la, lo, n.lat, n.lon)
				if d <= ((k == "N") and 100 or 330) then cand[#cand + 1] = {k = k, it = n, id = id, d = d} end
			end
		end
	end
	table.sort(cand, function(p, q) return p.d < q.d end)
	local parts, na, nn, conv = {}, 0, 0, 0
	for _i, c in ipairs(cand) do
		local apt = c.k == "A"
		if (apt and na < 50) or (not apt and nn < 50) then
			local it = c.it
			if not it.x and conv < 25 then conv = conv + 1; it.x, it.z = lo_xz(it.lat, it.lon) end
			if it.x then
				if apt then na = na + 1 else nn = nn + 1 end
				local ident = tostring(c.id):upper():gsub("[^A-Z0-9]", ""):sub(1, 4)
				if ident == "" then ident = "~" end
				parts[#parts + 1] = string.format("%s %.0f %.0f %s", c.k, it.x, it.z, ident)
			end
		end
	end
	M.nav_seq = M.nav_seq + 1
	out("NAV_NEAR", M.nav_seq .. ";" .. table.concat(parts, ";"))
end

M.tuned_key, M.tuned = {}, {}
local function tuned(out, la, lo)
	if M.nav_n < 150 or M.nav_n % 10 ~= 5 or not la then return end
	DB.load()
	local mv = magvar()
	local want = {
		{f = pnum("CNC_VL_MHZ"), crs = pnum("CNC_VL_CRS"), vor = true},
		{f = pnum("CNC_VL2_MHZ"), crs = pnum("CNC_VL2_CRS"), vor = true},
		{f = (pnum("CNC_TAC_MODE") > 0.5) and pnum("CNC_TAC_CHAN") or 0, crs = pnum("CNC_TAC_CRS"), vor = false},
	}
	local parts = {}
	for slot, wnt in ipairs(want) do
		local key = string.format("%.3f", wnt.f)
		if M.tuned_key[slot] ~= key then                      -- new frequency: search again
			M.tuned_key[slot] = key
			local best, bd = nil, 300
			for id, list in pairs(DB.navs or {}) do
				for _i, n in ipairs(list) do
					local hit
					if wnt.vor then hit = (n.type == "VOR" or n.type == "VORDME" or n.type == "VORTAC") and math.abs((n.mhz or 0) - wnt.f) < 0.006
					else hit = (n.type == "TACAN" or n.type == "VORTAC") and tonumber(n.chan) == wnt.f end
					if hit and wnt.f > 0 then
						local d = dist_crs(la, lo, n.lat, n.lon)
						if d < bd then best, bd = n, d end
					end
				end
			end
			if not best and wnt.vor and wnt.f >= 108 and wnt.f < 112 then
				bd = 60
				for _i, l in ipairs(DB.ils or {}) do
					if math.abs((l.mhz or 0) - wnt.f) < 0.006 then
						local d = dist_crs(la, lo, l.lat, l.lon)
						if d < bd then best, bd = l, d end
					end
				end
				if best then best.loc = true end
			end
			if best and not best.x then best.x, best.z = lo_xz(best.lat, best.lon) end
			M.tuned[slot] = best
		end
		local n = M.tuned[slot]
		if n and n.x then
			local ident = tostring(n.ident or ""):upper():gsub("[^A-Z0-9]", ""):sub(1, 4)
			local crs_true = n.loc and (n.crs or 0) % 360 or (wnt.crs - mv + 360) % 360
			parts[#parts + 1] = string.format("%d %.0f %.0f %.1f %s", slot, n.x, n.z, crs_true,
			                                  ident ~= "" and ident or "~")
		end
	end
	out("NAV_TUNED", M.nav_n .. ";" .. table.concat(parts, ";"))
end

local function marker(out, x, z)
	local hit = 0
	local f = pnum("CNC_VL_MHZ")
	if x and f >= 108 and f < 112 then
		DB.load()
		local agl = (sensor("getRadarAltitude") or 0)
		local r = 500 + math.min(600, 0.35 * math.max(0, agl))
		for _i, m in ipairs(DB.markers or {}) do
			local dx, dz = m.x - x, m.z - z
			if dx * dx + dz * dz < r * r then hit = m.kind; break end
		end
	end
	out("PFD_MKR", hit)
end
local NAVC_CRS = {"CNC_VL_CRS", "CNC_VL2_CRS", "CNC_TAC_CRS"}
local function navc(out, x, z, mv)
	for slot = 1, 3 do
		local n, p = M.tuned[slot], "NAVC_" .. slot .. "_"
		if n and n.x and x and not n.loc then
			local crs = pnum(NAVC_CRS[slot])
			local c = (crs - mv) * D2R                              -- true course
			local rx, rz = x - n.x, z - n.z
			local d = math.sqrt(rx * rx + rz * rz) / NM_M
			out(p .. "XTK", (-rx * math.sin(c) + rz * math.cos(c)) / NM_M)
			out(p .. "CRS", crs); out(p .. "DIST", d)
			out(p .. "OK", (d < 200) and 1 or 0)
		else
			out(p .. "OK", 0)
		end
	end
end

M.ils_key, M.ils_sel, M.ils_retry = nil, nil, 0
local GS_ANGLE = 3.0
local function ils(out, la, lo, alt, mv)
	local f = pnum("CNC_VL_MHZ")
	local key = string.format("%.2f", f)
	M.ils_retry = M.ils_retry - 1
	if key ~= M.ils_key or (not M.ils_sel and M.ils_retry <= 0) then
		M.ils_key, M.ils_sel, M.ils_retry = key, nil, 50
		if la and f >= 108 and f < 112 then
			DB.load()
			local best, bd = nil, 60
			for _i, l in ipairs(DB.ils or {}) do
				if math.abs((l.mhz or 0) - f) < 0.006 then
					local d = dist_crs(la, lo, l.lat, l.lon)
					if d < bd then best, bd = l, d end
				end
			end
			if best then
				local thr
				local apt = DB.nearest_airport(best.lat, best.lon, 6)
				for _i, e in ipairs(apt and DB.runway_ends(apt) or {}) do
					if dist_crs(e.lat, e.lon, best.lat, best.lon) < 4 and math.abs(wrap180(e.hdg - best.crs)) < 15 then thr = e end
				end
				local g
				if thr then g = {}; g.lat, g.lon = offset(thr.lat, thr.lon, thr.hdg, 1000 / 6076.12); g.elev = thr.elev or 0 end
				M.ils_sel = {loc = best, gs = g}
			end
		end
	end
	local sel = M.ils_sel
	local ok, gs_ok = false, false
	if sel and la then
		local L = sel.loc
		local d, b = dist_crs(la, lo, L.lat, L.lon)
		local dev = wrap180(L.crs - b)
		ok = d < 25 and math.abs(dev) < 35
		out("ILS_LOC_DEV", dev); out("ILS_XTK", d * math.sin(dev * D2R))
		out("ILS_CRS", (L.crs + mv + 360) % 360); out("ILS_DIST", d)
		if ok and sel.gs then
			local dg, bg = dist_crs(la, lo, sel.gs.lat, sel.gs.lon)
			local along = dg * math.cos(wrap180(bg - L.crs) * D2R)      -- NM to go to the path's foot
			if along > 0.3 and math.abs(dev) < 10 then
				local dft = along * 6076.12
				local h = alt - sel.gs.elev
				gs_ok = true
				out("ILS_GS_DEV", math.atan2(h, dft) * R2D - GS_ANGLE)
				out("ILS_GS_HERR", h - dft * math.tan(GS_ANGLE * D2R))
			end
		end
	end
	out("ILS_OK", ok and 1 or 0); out("ILS_GS_OK", gs_ok and 1 or 0); out("ILS_GS_ANGLE", GS_ANGLE)
end

function M.update(out)
	local gen = pnum("DTC_WPT_GEN")
	if gen ~= M.gen_seen then M.gen_seen = gen; reload() end
	-- a cartridge LOAD's departure / arrival (after its route, above)
	local dgen = pnum("DTC_DA_GEN")
	if dgen ~= (M.da_gen_seen or 0) then M.da_gen_seen = dgen; M.plan_da() end
	local la, lo = own_latlon()
	nav_near(out, la, lo)
	tuned(out, la, lo)
	local mv = magvar()
	do local _la, _lo, ax, az = own_latlon(); navc(out, ax, az, mv); marker(out, ax, az) end
	local vn, ve = velocity()
	local gs = math.sqrt(vn * vn + ve * ve) * 1.943844
	M.gs = gs
	local track = (atan2(ve, vn) * R2D + 360) % 360
	local wow = pnum("WOW") > 0.5
	local alt = (sensor("getBarometricAltitude") or 0) / FT_M
	ils(out, la, lo, alt, mv)
	pcall(AD.update, out, {rt = M.rt, active = M.active, xz = lo_xz, dt = 0.1,
	                       ad = pnum("AFCS_AD") > 0.5, mv = mv})
	local vs = (sensor("getVerticalVelocity") or 0) * 196.8504
	local airborne = not wow and gs > 60

	if la and airborne and #M.rt > 0 then sequence(la, lo, track, math.max(gs, 120)) end

	-- pages: LEGS (the shown route)
	local rt, act = shown()
	if M.legs_pg > M.npages() then M.legs_pg = 1 end
	out("MCD_LEGS_PG", M.legs_pg); out("MCD_LEGS_NPG", M.npages())
	out("MCD_FPL_COUNT", #rt)
	out("MCD_FPL_MOD", M.mod and 1 or 0)
	local spd_now = (gs >= 60) and gs or nil
	local leg, cum_h = {}, 0
	local from = M.mod and M.mod.from or M.from
	local pla, plo = la, lo
	for i = act, #rt do
		local w = rt[i]
		local d, c = 0, 0
		if pla then d, c = dist_crs(pla, plo, w.lat, w.lon) end
		local spd = spd_now or ((w.spd > 60) and w.spd or 250)
		cum_h = cum_h + d / spd
		leg[i] = {d = d, crs = (c + mv + 360) % 360, h = cum_h}
		pla, plo = w.lat, w.lon
	end
	for r = 1, 5 do
		local i, p = M.row_wpt(r), "MCD_LEG_" .. r
		out(p .. "_ON", i and 1 or 0)
		if i then
			local w, l = rt[i], leg[i]
			out(p .. "_CRS", l.crs); out(p .. "_DIST", l.d); hm(l.h, p .. "_ETE", out)
			out(p .. "_SPD", w.spd); out(p .. "_ALT", w.alt); out(p .. "_FO", w.fo and 1 or 0)
			local s = AD.settings(w)
			out(p .. "_TYP", (s and s.mode) or 0)            -- 1 CARP, 2 HARP (tag left of the course)
		end
	end
	-- WAYPOINT DATA
	local w = rt[M.sel]
	out("MCD_W_ON", w and 1 or 0)
	if w then
		out("MCD_W_NUM", M.sel)
		local function split(v)
			v = math.abs(v); local d = math.floor(v); local md = math.floor((v - d) * 600 + 0.5) / 10
			if md >= 60 then md = md - 60; d = d + 1 end
			return d, md
		end
		local d, md = split(w.lat); out("MCD_W_LAT_N", w.lat >= 0 and 1 or 0); out("MCD_W_LAT_DMD", d); out("MCD_W_LAT_MD", md)
		d, md = split(w.lon); out("MCD_W_LON_E", w.lon >= 0 and 1 or 0); out("MCD_W_LON_DMD", d); out("MCD_W_LON_MD", md)
		out("MCD_W_POS_OK", 1)
		out("MCD_W_ALT", w.alt); out("MCD_W_SPD", w.spd); out("MCD_W_FO", w.fo and 1 or 0)
		local l = leg[M.sel]
		if l then
			out("MCD_W_DTG_ON", 1); out("MCD_W_CRS", l.crs)
			local dtg = 0
			for i = act, M.sel do dtg = dtg + leg[i].d end
			out("MCD_W_DTG", dtg); hm(l.h, "MCD_W_ETE", out)
		else
			out("MCD_W_DTG_ON", 0)
		end
	end

	do
		local s = w and AD.settings(w)
		out("MCD_AD_ON", w and 1 or 0)
		if w then
			local ad = s or {mode = 0, load = 1}
			out("MCD_AD_MODE", ad.mode or 0); out("MCD_AD_LOAD", AD.load_of(ad))
			out("MCD_AD_ALT", ad.alt or -1); out("MCD_AD_SPD", ad.spd or -1); out("MCD_AD_CRS", ad.crs or -1)
			out("MCD_AD_FTT", AD.value(ad, "ftt")); out("MCD_AD_TFC", AD.value(ad, "tfc"))
			out("MCD_AD_VD", AD.value(ad, "vd")); out("MCD_AD_ROF", AD.value(ad, "rof"))
			out("MCD_AD_GREEN", AD.value(ad, "green"))
			out("MCD_AD_WDIR", ad.wdir or -1); out("MCD_AD_WSPD", ad.wspd or -1)
			local tex, efs = AD.exit_time(ad)
			out("MCD_AD_FS", AD.value(ad, "fs")); out("MCD_AD_EXIT", (efs == 1384) and 2 or 1)
			out("MCD_AD_TEX", tex); out("MCD_AD_TEX_MAN", ad.tex and 1 or 0)
			out("MCD_AD_DECK", ad.deck or AD.LOADS[AD.load_of(ad)].deck)
			for _i, key in ipairs({"ipd", "esc", "rt", "pass", "rtw", "escd", "run"}) do
				out("MCD_AD_" .. key:upper(), AD.rv(ad, key))
			end
			out("MCD_AD_ECRS", ad.ecrs or -1)
			local prev = rt[M.sel - 1]
			local ok = ((ad.mode or 0) == 1 or ((ad.mode or 0) == 2 and AD.load_of(ad) ~= 1)) and (prev or ad.crs)
			out("MCD_AD_SOL", ok and 1 or 0)
			if ok then
				local px, pz = lo_xz(w.lat, w.lon)
				local dx, dz
				if ad.crs then
					local t = (ad.crs - mv) * D2R; dx, dz = math.cos(t), math.sin(t)
				else
					local ix, iz = lo_xz(prev.lat, prev.lon)
					dx, dz = px - ix, pz - iz
					local l = math.max(1, math.sqrt(dx * dx + dz * dz)); dx, dz = dx / l, dz / l
				end
				local _cx, _cz, along, lat, ttf, ft, drift = AD.solve(ad, px, pz, dx, dz, mv, w.alt)
				out("MCD_AD_FT", ft); out("MCD_AD_DRIFT", drift); out("MCD_AD_TTF", ttf)
				out("MCD_AD_ALONG", math.abs(along) / 0.9144); out("MCD_AD_ALONG_L", along < 0 and 1 or 0)
				out("MCD_AD_LAT", math.abs(lat) / 0.9144); out("MCD_AD_LAT_R", lat > 0 and 1 or 0)
			end
		end
	end

	-- route for the map formats: the ACTIVE route
	local mrt, mact = M.rt, M.active
	out("FPL_WPT_COUNT", #mrt)
	for i, p in ipairs(mrt) do
		if not p.x then p.x, p.z = lo_xz(p.lat, p.lon) end
		local q = "FPL_WPT_" .. i .. "_"
		out(q .. "X", p.x or 0); out(q .. "Z", p.z or 0)
		local h = M.name_h[i]
		if not h then h = get_param_handle(q .. "NAME"); M.name_h[i] = h end
		if M.name_set[i] ~= p.name then h:set(p.name); M.name_set[i] = p.name end
		out(q .. "SYM", AD.symbol(p))                -- 0 star, 1 square (IP), 2 triangle (drop)
		out(q .. "ALT", p.alt or 0); out(q .. "SPD", p.spd or 0)   -- its constraints (map: MFC DATA)
	end
	out("FPL_ACTIVE", mact); out("MCD_FPL_ACTIVE", mact)
	do
		local h = M.hold
		local w = h and mrt[h.fix]
		if w and w.x then
			local gs = math.max(140, M.gs or 0)
			out("FPL_HOLD_X", w.x); out("FPL_HOLD_Z", w.z)
			out("FPL_HOLD_CRS", h.crs); out("FPL_HOLD_TURN", h.turn)
			out("FPL_HOLD_R", gs * gs / (68625 * math.tan(M.opt.bank * D2R)))
			out("FPL_HOLD_L", math.max(2, gs * h.mins / 60))
		end
		out("FPL_HOLD_ON", (w and w.x) and 1 or 0)
	end
	out("FPL_MOD", M.mod and 1 or 0)
	if M.mod then
		local r = M.mod.rt
		out("FPL_MOD_WPT_COUNT", #r)
		for i, p in ipairs(r) do
			if not p.x then p.x, p.z = lo_xz(p.lat, p.lon) end
			out("FPL_MOD_WPT_" .. i .. "_X", p.x); out("FPL_MOD_WPT_" .. i .. "_Z", p.z)
			out("FPL_MOD_WPT_" .. i .. "_SYM", AD.symbol(p))
		end
		out("FPL_MOD_ACTIVE", M.mod.active)
		local mf = M.mod.from
		if mf and not mf.x then mf.x, mf.z = lo_xz(mf.lat, mf.lon) end
		out("FPL_MOD_FROM_ON", mf and 1 or 0); out("FPL_MOD_FROM_X", mf and mf.x or 0); out("FPL_MOD_FROM_Z", mf and mf.z or 0)
	else
		out("FPL_MOD_WPT_COUNT", 0)
	end

	-- lateral guidance
	local A, B
	if M.hold and M.hold.active and M.hold.pts then
		A, B = M.hold.pts[(M.hold.leg - 2) % 4 + 1], M.hold.pts[M.hold.leg]
	elseif M.rt[M.active] then
		B = M.rt[M.active]
		A = M.from or M.rt[M.active - 1]
	end
	local lat_ok = (la ~= nil) and B ~= nil
	local xtk, togo, dtk = 0, 0, track
	if lat_ok then
		if A then xtk, togo, dtk = leg_geom(la, lo, A, B)
		else togo, dtk = dist_crs(la, lo, B.lat, B.lon); xtk = 0 end
	end
	local fx, fz = 0, 0
	local from_on = (M.from ~= nil) or (M.hold and M.hold.active)
	if from_on and A then fx, fz = lo_xz(A.lat, A.lon) end
	out("FPL_FROM_ON", (from_on and A) and 1 or 0); out("FPL_FROM_X", fx); out("FPL_FROM_Z", fz)
	local roll_cmd = 0
	if lat_ok then
		local intercept = clamp(xtk * 30, -M.opt.icpt, M.opt.icpt)
		local want = dtk - intercept
		roll_cmd = clamp(1.6 * wrap180(want - track), -M.opt.bank, M.opt.bank)
	end
	local lnav = lat_ok and airborne
	out("FMS_XTK", xtk); out("FMS_XTK_OK", lat_ok and 1 or 0)
	out("FMS_DTK", (dtk + mv + 360) % 360)
	out("FMS_DTG", lat_ok and dist_crs(la, lo, B.lat, B.lon) or 0)
	out("FD_ON", M.fd_on and 1 or 0)
	out("FPL_OPT_AUTO", M.opt.auto and 1 or 0); out("FPL_OPT_TRANS", M.opt.trans)
	out("FPL_OPT_DIST", M.opt.dist); out("FPL_OPT_MAXLEAD", M.opt.maxlead)
	out("FPL_OPT_BANK", M.opt.bank); out("FPL_OPT_ICPT", M.opt.icpt)
	out("FPL_OPT_NEXT", (M.active < #M.rt) and 1 or 0)
	out("FD_LAT_VALID", (lnav and M.fd_on) and 1 or 0)
	out("FD_ROLL_CMD", roll_cmd)

	-- vertical guidance
	local grad = math.tan(M.des_angle * D2R) * 6076.12          -- ft per NM
	local D = la and along(la, lo, M.rt, M.active) or {}
	local nk                                                    -- next constraint
	for i = M.active, #M.rt do if M.rt[i].alt > 0 then nk = i; break end end
	local prev = M.rt[M.active - 1]
	if M.past_end then prev = M.rt[M.active] end
	local level = (prev and prev.alt > 0) and prev.alt or (M.crz_alt or alt)
	if nk then level = math.max(level, M.rt[nk].alt) end
	if M.crz_alt and nk and M.rt[nk].alt >= M.crz_alt then level = math.max(level, M.crz_alt) end
	local crz = level
	local desc_limit, tod = math.huge, nil
	for i = M.active, #M.rt do
		local c = M.rt[i]
		if c.alt > 0 and D[i] then
			desc_limit = math.min(desc_limit, c.alt + D[i] * grad)
			if crz > c.alt then
				local t = D[i] - (crz - c.alt) / grad
				if not tod or t < tod then tod = t end
			end
		end
	end
	local mode, target, vs_cmd = 0, alt, 0
	local gsf = math.max(gs, 120)
	local vnav_ok = la ~= nil and nk ~= nil
	if vnav_ok then
		local nalt = M.rt[nk].alt
		if M.past_end then
			mode, target = 2, nalt                                                       -- hold it
			vs_cmd = clamp(2 * (target - alt), -2000, 2500)
		elseif nalt > alt + 150 then
			mode, target = 1, math.min(nalt, crz > 0 and math.max(crz, nalt) or nalt)   -- CLB
			vs_cmd = clamp(3 * (target - alt), 300, 2500)
		elseif desc_limit < crz - 50 and desc_limit < alt + 300 then
			mode, target = 3, math.max(desc_limit, nalt)                                -- PTH
			vs_cmd = clamp(-grad * gsf / 60 + 2 * (target - alt), -4000, 1500)
			if target == nalt then vs_cmd = clamp(2 * (target - alt), -2000, 2000) end
		else
			mode, target = 2, math.min(crz, desc_limit)                                  -- CRZ
			vs_cmd = clamp(2 * (target - alt), -2000, 2500)
		end
	end
	local fpa_cmd = atan2(vs_cmd, gsf * 101.27) * R2D
	local vnav = vnav_ok and airborne
	out("FMS_VNAV_MODE", vnav and mode or 0)
	out("FMS_VDEV", alt - target); out("FMS_VDEV_OK", vnav and 1 or 0)
	out("FD_VERT_VALID", (vnav and M.fd_on) and 1 or 0)
	out("FD_FPA_CMD", fpa_cmd)
	local spd_def = (alt < 10000) and 250 or 300
	local wa, wp = M.rt[M.active], M.rt[M.active - 1]
	local spd_tgt = (wa and wa.spd > 60) and wa.spd or spd_def
	if wa and wa.spd > 60 and la and not M.past_end and not (M.hold and M.hold.active) then
		local from = (wp and wp.spd > 60) and wp.spd or spd_def
		if from > spd_tgt then
			local tas_k = 1 + 0.02 * math.max(0, alt) / 1000
			local decel_nm = (from - spd_tgt) / 0.9 * (from + spd_tgt) / 2 * tas_k / 3600 + 2
			if dist_crs(la, lo, wa.lat, wa.lon) > decel_nm then spd_tgt = from end
		end
	end
	out("FMS_SPD_TGT", spd_tgt)

	-- constraint check: the next altitude
	local unable = false
	if vnav_ok and D[nk] and D[nk] > 0.5 and airborne then
		local nalt = M.rt[nk].alt
		if nalt > alt + 300 then
			local gain = vs / (gsf / 60) * D[nk]                    -- ft gained by then at this VS
			unable = (alt + gain < nalt - 300) and vs < 6000
		elseif nalt < alt - 300 then
			unable = (alt - nalt) / D[nk] > 1.5 * grad
		end
	end
	if nk and D[nk] and not M.past_end then
		local n2
		for i = nk + 1, #M.rt do if M.rt[i].alt > 0 then n2 = i; break end end
		local steep = n2 and D[n2] and (M.rt[nk].alt - M.rt[n2].alt) > 1.5 * grad * math.max(D[n2] - D[nk], 0.1) + 300
		if steep and M.steep_said ~= n2 then M.steep_said = n2; M.msg = "STEEP DES " .. tostring(M.rt[n2].name):sub(1, 6) end
		if not steep and M.steep_said == n2 then M.steep_said = nil end
	end
	if unable and not unable_said then M.msg = "UNABLE NEXT ALT"; unable_said = true end
	if not unable then unable_said = false end

	-- VNAV page
	M.vnav_next_name = nk and M.rt[nk].name or nil
	out("MCD_VNAV_CRZ", crz); out("MCD_VNAV_CRZ_SET", M.crz_alt and 1 or 0)
	out("MCD_VNAV_ANGLE", M.des_angle)
	out("MCD_VNAV_MODE", vnav_ok and mode or 0)
	out("MCD_VNAV_SPD", spd_tgt)
	out("MCD_VNAV_NEXT_ON", nk and 1 or 0)
	out("MCD_VNAV_NEXT_ALT", nk and M.rt[nk].alt or 0)
	out("MCD_VNAV_TOD_ON", (tod and tod > 0) and 1 or 0)
	out("MCD_VNAV_TOD", tod or 0)
	out("MCD_VNAV_TOD_ETA", eta_hhmm((tod or 0) / gsf))
	local vs_req = 0
	if nk and D[nk] and D[nk] > 0.1 then vs_req = (M.rt[nk].alt - alt) / (D[nk] / (gsf / 60)) end
	out("MCD_VNAV_VS_REQ", vs_req)
	out("MCD_VNAV_VDEV", alt - target)
	out("MCD_VNAV_UNABLE", unable and 1 or 0)

	-- PROGRESS page (active route)
	local fuel = pnum("FUEL_TOTAL_LB")
	local ff = 0
	for e = 1, 4 do ff = ff + pnum("ENG_FF_PPH_" .. e) end
	ff = ff * (1 + pnum("TOLD_FF_FACTOR") / 100)                 -- PERF FACTORS fuel flow factor (%)
	local function at(i, p)
		local on = M.rt[i] ~= nil and D[i] ~= nil
		out(p .. "_ON", on and 1 or 0)
		if on then
			out(p .. "_DTG", D[i])
			local h = D[i] / gsf
			out(p .. "_ETA", eta_hhmm(h))
			out(p .. "_FUEL", math.max(0, fuel - ff * h) / 1000)
		end
	end
	at(M.active, "MCD_PROG_TO"); at(M.active + 1, "MCD_PROG_NX"); at(#M.rt, "MCD_PROG_DS")
	out("MCD_PROG_DTK", (dtk + mv + 360) % 360); out("MCD_PROG_TRK", (track + mv + 360) % 360)
	out("MCD_PROG_XTK", math.abs(xtk)); out("MCD_PROG_XTK_R", xtk >= 0 and 1 or 0)
	out("MCD_PROG_GS", gs)
	local tas = (sensor("getTrueAirSpeed") or 0) * 1.943844
	local hdg = sensor("getHeading")
	if hdg and tas > 60 then
		local h = (2 * math.pi - hdg)                        -- compass, radians (true)
		local an, ae = tas * math.cos(h), tas * math.sin(h)
		local wn, we = vn * 1.943844 - an, ve * 1.943844 - ae   -- wind vector (toward)
		local ws = math.sqrt(wn * wn + we * we)
		local wd = (atan2(-we, -wn) * R2D + mv + 360) % 360        -- from, magnetic
		out("MCD_PROG_WIND_ON", 1); out("MCD_PROG_WDIR", wd); out("MCD_PROG_WSPD", ws)
	else
		out("MCD_PROG_WIND_ON", 0)
	end
	out("MCD_PROG_TAS", tas)
	out("MCD_PROG_FUEL", fuel / 1000); out("MCD_PROG_FF", ff)

	-- FUEL PLAN (page 25)
	local ff_ok = ff > 500
	local nlast = #M.rt
	local dd = (nlast > 0) and D[nlast] or nil
	out("MCD_FP_FOB", fuel / 1000); out("MCD_FP_FF", ff); out("MCD_FP_FF_OK", ff_ok and 1 or 0)
	out("MCD_FP_RES", M.reserve / 1000)
	out("MCD_FP_DEST_ON", dd and 1 or 0)
	if dd then
		local h = dd / gsf
		local df = fuel - (ff_ok and ff or 0) * h
		out("MCD_FP_DIST", dd); hm(h, "MCD_FP_ETE", out)
		out("MCD_FP_DEST_FUEL", math.max(0, df) / 1000)
		out("MCD_FP_EXTRA", (df - M.reserve) / 1000)
		out("MCD_FP_SHORT", (df < M.reserve) and 1 or 0)
	else
		out("MCD_FP_SHORT", 0)
	end
	if ff_ok then
		local eh = fuel / ff
		hm(eh, "MCD_FP_END", out); out("MCD_FP_RANGE", eh * gsf)
	end

	-- PERFORMANCE (page 50)
	local gw = pnum("WB_GWT")
	out("MCD_PF_GW", gw / 1000); out("MCD_PF_GW_OK", gw > 1000 and 1 or 0)
	out("MCD_PF_CRZ_ON", M.crz_alt and 1 or 0); out("MCD_PF_CRZ", (M.crz_alt or 0) / 100)
	local T = math.max(216.65, 288.15 - 0.0019812 * alt)       -- ISA temperature (K)
	out("MCD_PF_MACH", tas / (661.47 * math.sqrt(T / 288.15)))
	out("MCD_PF_ALT", alt); out("MCD_PF_GS", gs)
	out("MCD_PF_SR_OK", (ff_ok and gs > 60) and 1 or 0)
	out("MCD_PF_SR", ff_ok and gs / ff * 1000 or 0)

	-- APPROACH (page 28)
	local aa, ar = M.arr_airport(), M.arr_runway()
	out("MCD_AP_APT", aa and 1 or 0); out("MCD_AP_RWY", ar and 1 or 0)
	if aa then
		out("MCD_AP_ELEV", (ar and ar.elev) or aa.elev or 0)
		local tla, tlo = (ar or aa).lat, (ar or aa).lon
		out("MCD_AP_DIST_ON", la and 1 or 0)
		if la then out("MCD_AP_DIST", dist_crs(la, lo, tla, tlo)) end
	end
	if ar then
		out("MCD_AP_LEN", ar.len or 0); out("MCD_AP_CRS", (ar.hdg + mv + 360) % 360)
		out("MCD_AP_ILS_ON", ar.ils and 1 or 0); out("MCD_AP_ILS", ar.ils or 0)
	end
	out("MCD_AP_MINS_ON", M.mins and 1 or 0); out("MCD_AP_MINS", M.mins or 0)
	out("APP_MINS_FT", M.mins or -1)

	-- SEC FLT PLN (page 45)
	if M.sec_pg > M.sec_npages() then M.sec_pg = M.sec_npages() end
	out("MCD_SEC_COUNT", #M.sec); out("MCD_SEC_PG", M.sec_pg); out("MCD_SEC_NPG", M.sec_npages())
	for r = 1, 5 do
		local i = (M.sec_pg - 1) * 5 + r
		local w, pw = M.sec[i], M.sec[i - 1]
		out("MCD_SEC_" .. r .. "_ON", w and 1 or 0)
		local leg = (w and pw) and true or false
		out("MCD_SEC_" .. r .. "_LEG", leg and 1 or 0)
		if leg then
			local d, c = dist_crs(pw.lat, pw.lon, w.lat, w.lon)
			out("MCD_SEC_" .. r .. "_DIST", d); out("MCD_SEC_" .. r .. "_CRS", (c + mv + 360) % 360)
		end
	end

	-- position check (DIAG: dcs.log C17_FPLDIAG, every 5 s)
	if DIAG and log and log.write then
		local now = os.clock()
		if now - (M.diag_t or -99) >= 5 then
			M.diag_t = now
			local x, y, z = sensor("getSelfCoordinates")
			local function W(s) pcall(log.write, "C17_FPLDIAG", log.INFO, s) end
			W(string.format("LNAV act %d/%d from %s to %s  xtk %.2f NM  togo %.1f  dtk %.0fT  trk %.0fT  roll cmd %.0f  hold %s  seq %s/%d",
				M.active, #M.rt, A and tostring(A.name or "PPOS") or "-", B and tostring(B.name) or "-",
				xtk, togo, dtk, track, roll_cmd, tostring(M.hold and M.hold.active), tostring(M.opt.auto), M.opt.trans))
			W(string.format("self xyz %s %s %s -> lat/lon %s %s  magvar %.1f  hdg %s mhdg %s",
				tostring(x), tostring(y), tostring(z), tostring(la), tostring(lo), mv,
				tostring(sensor("getHeading")), tostring(sensor("getMagneticHeading"))))
			local ag = DB.airport("LTAG")
			if ag and la then
				local d, c = dist_crs(la, lo, ag.lat, ag.lon)
				W(string.format("  LTAG db %.5f %.5f: %.1f NM brg %.0f T", ag.lat, ag.lon, d, c))
			end
			for i, w in ipairs(rt) do
				local d, c = 0, 0
				if la then d, c = dist_crs(la, lo, w.lat, w.lon) end
				local gl, go = DB.geo and DB.geo(w.x or 0, w.z or 0)
				W(string.format("  wpt %d%s %s lat/lon %.5f %.5f xz %.0f %.0f (xz->geo %s %s): %.1f NM %.0f T",
					i, (i == act) and "*" or "", tostring(w.name), w.lat or 0, w.lon or 0, w.x or 0, w.z or 0,
					tostring(gl), tostring(go), d, c))
			end
			if M.fix and la then
				local d, c = dist_crs(M.fix.lat, M.fix.lon, la, lo)
				W(string.format("  fix %s %.5f %.5f: from it %.1f NM %.0f T", tostring(M.fix.name), M.fix.lat, M.fix.lon, d, c))
			end
		end
	end

	-- FIX page
	out("MCD_FIX_ON", (M.fix and la) and 1 or 0)
	if M.fix and la then
		local d, c = dist_crs(M.fix.lat, M.fix.lon, la, lo)
		out("MCD_FIX_BRG_FR", (c + mv + 360) % 360); out("MCD_FIX_DIS", d)
		local _d2, c2 = dist_crs(la, lo, M.fix.lat, M.fix.lon)
		out("MCD_FIX_BRG_TO", (c2 + mv + 360) % 360)
		out("MCD_FIX_ETE", d / gsf * 60)
	end

	-- HOLD page
	local h = M.hold or (M.mod and M.mod.hold)
	out("MCD_HOLD_STATE", M.hold and (M.hold.active and 2 or 1) or ((M.mod and M.mod.hold) and 3 or 0))
	local hc = h and h.crs or M.hold_in.crs
	out("MCD_HOLD_CRS_ON", hc and 1 or 0); out("MCD_HOLD_CRS", hc and (hc + mv + 360) % 360 or 0)
	out("MCD_HOLD_TURN", (h and h.turn or M.hold_in.turn) > 0 and 1 or 0)
	out("MCD_HOLD_MINS", h and h.mins or M.hold_in.mins)

	-- DEP ARR page
	if not M.da_t or M.da_t > 1 then
		M.da_t = 0
		local da, aa, dr, ar = M.dep_airport(), M.arr_airport(), M.dep_runway(), M.arr_runway()
		for n, e in pairs({[1] = dr or false, [2] = ar or false}) do
			local q = "FPL_RWY" .. n .. "_"
			local rx, rz
			if e and e.lat then rx, rz = lo_xz(e.lat, e.lon) end
			out(q .. "ON", rx and 1 or 0)
			if rx then out(q .. "X", rx); out(q .. "Z", rz); out(q .. "HDG", e.hdg or 0); out(q .. "LEN", e.len or 0) end
		end
		out("MCD_DA_DEP_ON", da and 1 or 0); out("MCD_DA_DEP_ELEV", da and da.elev or 0)
		out("MCD_DA_DEPR_ON", dr and 1 or 0); out("MCD_DA_DEP_LEN", dr and dr.len or 0)
		out("MCD_DA_DEP_HDG", dr and (dr.hdg + mv + 360) % 360 or 0)
		out("MCD_DA_ARR_ON", aa and 1 or 0); out("MCD_DA_ARR_ELEV", aa and aa.elev or 0)
		out("MCD_DA_ARRR_ON", ar and 1 or 0); out("MCD_DA_ARR_LEN", ar and ar.len or 0)
		out("MCD_DA_ARR_HDG", ar and (ar.hdg + mv + 360) % 360 or 0)
		out("MCD_DA_ILS_ON", (ar and ar.ils) and 1 or 0); out("MCD_DA_ILS", ar and ar.ils or 0)
		out("MCD_DA_DEP_AUTO", M.da.dep_apt and 0 or 1); out("MCD_DA_ARR_AUTO", M.da.arr_apt and 0 or 1)
	end
	M.da_t = M.da_t + 0.1
end

function M.fd_toggle() M.fd_on = not M.fd_on end

return M
