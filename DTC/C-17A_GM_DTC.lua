-- C-17A_GM page for ED's DTC manager (mission editor > EDIT > DTC, and in-game DTC)

local TYPE = "C-17A_GM"

local SAVER, SAVER_ERR = nil, nil
do
	local units = type(DB) == "table" and DB.unit_by_type
	local u = type(units) == "table" and units[TYPE]
	local dir = type(u) == "table" and u.C17_mod_path
	if type(DB) ~= "table" then
		SAVER_ERR = "not available in the mission editor"
	elseif type(dir) ~= "string" or dir == "" then
		SAVER_ERR = "mod path not found"
	elseif type(dofile) ~= "function" then
		SAVER_ERR = "no dofile"
	else
		local m = dofile(dir .. "/DTC/dtc_save.lua")
		if type(m) == "table" and type(m.send) == "function" then SAVER = m
		else SAVER_ERR = "dtc_save.lua not loaded" end
	end
end

-- pages
local RADIOS = {
	COM1 = {lo = 30.0,  hi = 399.975, n = 20, act = 118.25, stby = 126.4,
	        presets = {251.0, 264.0, 265.0, 256.0, 254.0, 250.0, 270.0, 257.0, 255.0, 262.0,
	                   259.0, 268.0, 269.0, 260.0, 263.0, 261.0, 267.0, 251.5, 253.0, 266.0}},
	COM2 = {lo = 30.0,  hi = 399.975, n = 20, act = 121.5, stby = 124.3,
	        presets = {124.3, 121.5, 118.25, 126.4, 119.1, 120.6, 122.8, 127.5, 132.3, 135.9,
	                   118.0, 118.5, 119.0, 119.5, 120.0, 120.5, 121.0, 121.9, 123.45, 128.0}},
	UHF  = {lo = 225.0, hi = 399.975, n = 10, act = 243.0, stby = 251.0,
	        presets = {243.0, 251.0, 255.5, 260.0, 265.0, 270.0, 275.0, 280.0, 285.0, 290.0}},
	VHF  = {lo = 30.0,  hi = 87.975,  n = 10, act = 40.0, stby = 30.0,
	        presets = {30.0, 35.0, 40.0, 45.0, 50.0, 55.0, 60.0, 65.0, 70.0, 75.0}},
	HF   = {lo = 2.0,   hi = 29.999,  n = 10, act = 11.175, stby = 8.992,
	        presets = {11.175, 8.992, 6.712, 4.724, 13.2, 15.016, 17.994, 5.696, 9.025, 3.023}},
}
local RADIO_ORDER = {"COM1", "COM2", "UHF", "VHF", "HF"}
local FPLN_PLANS = 7
local TACT_PLAN = 7
local WPN_PLAN = 8
local WPN_MAX = 9
local function is_pts(p) return p == TACT_PLAN or p == WPN_PLAN end       -- a list of points, not a route
local TACT_TYPES = {
	{id = "TAZ",   text = "TAZ - threat / avoidance zone"},
	{id = "GRP",   text = "GRP - ground reference point"},
	{id = "TOWER", text = "TOWER - obstruction"},
	{id = "BLDG",  text = "BLDG - building"},
	{id = "CABLE", text = "CABLE - wires / cable"},
	{id = "STRUC", text = "STRUC - structure"},
	{id = "MOBIL", text = "MOBIL - mobile obstruction"},
	{id = "UNK",   text = "UNK - unknown obstruction"},
}
local TACT_INDEX = {}
for i, t in ipairs(TACT_TYPES) do TACT_INDEX[t.id] = i end
local function tact_kind(wp)
	if wp.kind and TACT_INDEX[wp.kind] then return wp.kind end
	if (wp.spd or 0) > 0 then return "TAZ" end
	if TACT_INDEX[wp.name or ""] and wp.name ~= "TAZ" and wp.name ~= "GRP" then return wp.name end
	return "GRP"
end
local fp_tact = false
local fp_route_plan = 2
local fp_new_kind = 1
local FPLN_MAX_WPTS = 50

-- partition drop-down: id, panel, its tabs (page names), text
local PARTITIONS = {
	{id = 1, panel = "pCOMM",  pages = {"COM1", "COM2", "UHF", "VHF", "HF"}, text = "Communications (COMM)"},
	{id = 2, panel = "pNAV",   pages = {"VORILS", "TACAN", "ADF"},           text = "Navigation (NAV)"},
	{id = 3, panel = "pIDENT", pages = {"IFF"},                              text = "Identification (IFF)"},
	{id = 4, panel = "pFPLN",  pages = {"ROUTE", "TACT", "WPN", "DA"},       text = "Flight Plan (FPLN)"},
}

data = {}
sections = {"Radio", "NAV"}

-- defaults
local function default_data()
	local d = {COMM = {}, type = TYPE, name = "", terrain = ""}
	for _, r in ipairs(RADIO_ORDER) do
		local def = RADIOS[r]
		local c = {act = def.act, stby = def.stby, skip = false}
		for i = 1, def.n do c["Channel_" .. i] = {freq = def.presets[i]} end
		d.COMM[r] = c
	end
	d.NAV   = {act = 110.30, stby = 113.90, crs = 0, skip = false}
	d.TACAN = {act = "71X", stby = "29X", skip = false}
	d.ADF   = {act = 375, stby = 1000, skip = false}
	d.IFF   = {mode3a = "4543", stby = "3703", standby = true, skip = false}
	d.FPLN  = {skip = false, load_plan = 1, plans = {}}
	for i = 1, FPLN_PLANS do d.FPLN.plans[i] = {name = (i == 1) and "ME ROUTE" or "", waypoints = {}} end
	d.FPLN.plans[TACT_PLAN].name = "TACTICAL"
	d.FPLN.plans[WPN_PLAN] = {name = "RD TARGETS", waypoints = {}}
	return d
end

-- validation
local function freq_in(lo, hi)
	return function(t)
		local v = tonumber(t)
		if v and v >= lo and v <= hi then return v end
		return nil
	end
end

local function valid_tacan(t)
	local ch, band = tostring(t or ""):upper():match("^%s*(%d+)%s*([XY]?)%s*$")
	ch = tonumber(ch)
	if not ch or ch < 1 or ch > 126 then return nil end
	return ch .. (band ~= "" and band or "X")
end

local function valid_iff(t)
	return tostring(t or ""):match("^%s*([0-7][0-7][0-7][0-7])%s*$")
end

local function valid_course(t)
	local v = tonumber(t)
	return v and math.floor(v) % 360 or nil
end

local function valid_khz(t)
	local v = tonumber(t)
	if v and v >= 190 and v <= 1750 then return math.floor(v) end
	return nil
end

local function valid_lat(t) local v = tonumber(t); return (v and v >= -90 and v <= 90) and v or nil end
local function valid_lon(t) local v = tonumber(t); return (v and v >= -180 and v <= 180) and v or nil end
local function valid_alt(t) local v = tonumber(t); return (v and v >= -1500 and v <= 60000) and math.floor(v) or nil end
local function valid_name(t)
	local s = tostring(t or ""):upper():gsub("[^%w%-_ ]", ""):sub(1, 8)
	return s
end

-- widgets <-> data
local function set_text(name, v) onAction(name, "setText", v == nil and "" or tostring(v)) end
local function f3(v) return v and string.format("%.3f", v) or "" end

local FIELDS = {}
local function field(widget, get, set, valid, fmt)
	FIELDS[#FIELDS + 1] = {w = widget, get = get, set = set, valid = valid, fmt = fmt or tostring}
end

for _, r in ipairs(RADIO_ORDER) do
	local def = RADIOS[r]
	local ok = freq_in(def.lo, def.hi)
	field("eb" .. r .. "_act",  function() return data.COMM[r].act end,  function(v) data.COMM[r].act = v end,  ok, f3)
	field("eb" .. r .. "_stby", function() return data.COMM[r].stby end, function(v) data.COMM[r].stby = v end, ok, f3)
	for i = 1, def.n do
		local key = "Channel_" .. i
		field("eb" .. r .. "_ch" .. i,
			function() return data.COMM[r][key] and data.COMM[r][key].freq end,
			function(v) data.COMM[r][key] = {freq = v} end, ok, f3)
	end
end
field("ebVORILS_act",  function() return data.NAV.act end,  function(v) data.NAV.act = v end,  freq_in(108.0, 117.95), function(v) return string.format("%.2f", v) end)
field("ebVORILS_stby", function() return data.NAV.stby end, function(v) data.NAV.stby = v end, freq_in(108.0, 117.95), function(v) return string.format("%.2f", v) end)
field("ebVORILS_crs",  function() return data.NAV.crs end,  function(v) data.NAV.crs = v end,  valid_course, function(v) return string.format("%03d", v) end)
field("ebTACAN_act",   function() return data.TACAN.act end,  function(v) data.TACAN.act = v end,  valid_tacan)
field("ebTACAN_stby",  function() return data.TACAN.stby end, function(v) data.TACAN.stby = v end, valid_tacan)
field("ebADF_act",     function() return data.ADF.act end,  function(v) data.ADF.act = v end,  valid_khz)
field("ebADF_stby",    function() return data.ADF.stby end, function(v) data.ADF.stby = v end, valid_khz)
field("ebIFF_m3a",     function() return data.IFF.mode3a end, function(v) data.IFF.mode3a = v end, valid_iff)
field("ebIFF_stby",    function() return data.IFF.stby end,   function(v) data.IFF.stby = v end,   valid_iff)

-- check boxes: widget, getter, setter
local CHECKS = {}
local function checkbox(widget, get, set) CHECKS[#CHECKS + 1] = {w = widget, get = get, set = set} end
for _, r in ipairs(RADIO_ORDER) do
	checkbox("cb" .. r .. "_skip", function() return data.COMM[r].skip end, function(v) data.COMM[r].skip = v end)
end
checkbox("cbVORILS_skip", function() return data.NAV.skip end,   function(v) data.NAV.skip = v end)
checkbox("cbTACAN_skip",  function() return data.TACAN.skip end, function(v) data.TACAN.skip = v end)
checkbox("cbADF_skip",    function() return data.ADF.skip end,   function(v) data.ADF.skip = v end)
checkbox("cbIFF_skip",    function() return data.IFF.skip end,   function(v) data.IFF.skip = v end)
checkbox("cbIFF_standby", function() return data.IFF.standby end, function(v) data.IFF.standby = v end)
checkbox("cbROUTE_skip",  function() return data.FPLN.skip end,  function(v) data.FPLN.skip = v end)

local function fill()
	for _, f in ipairs(FIELDS) do
		local v = f.get()
		set_text(f.w, v ~= nil and f.fmt(v) or "")
	end
	for _, c in ipairs(CHECKS) do onAction(c.w, "setState", c.get() and true or false) end
end

-- flight plans (F-14B(U) style)

local MAP_WPT_ICON  = {classKey = 'P0091000041'}
local MAP_TAZ_ICON  = {classKey = 'P0091000043'}     -- tactical tab: zones
local MAP_GRP_ICON  = {classKey = 'P0091001207'}     --               reference points / obstructions
local MAP_ROUTE_RGB = {255 / 255, 255 / 255, 255 / 255}
local NAME_MAX, PLAN_NAME_MAX = 8, 16

local fp_plan     = 2       -- plan shown in the editor
local fp_selected = nil     -- selected waypoint index
local fp_mode     = "edit"  -- "edit", "add", "pan"
local fp_drawn    = {}      -- map ids currently drawn
local fp_active   = false

local API = {
	addWaypoint = addWaypoint, updateWaypoint = updateWaypoint, removeWaypoint = removeWaypoint,
	setupDescriptorCallbacks = setupDescriptorCallbacks, setAddDTCWaypointState = setAddDTCWaypointState,
	setEditDTCWaypointState = setEditDTCWaypointState, setPanMapState = setPanMapState,
	convertMetersToLatLon = convertMetersToLatLon, convertLatLonToMeters = convertLatLonToMeters,
	getAltitude = getAltitude, getCoords_LatLonStandard = getCoords_LatLonStandard,
}

local function call(name, ...)
	local f = API[name]
	if type(f) ~= "function" then return nil end
	return f(...)
end

local function m_to_ft(m) return math.floor((tonumber(m) or 0) * 3.28084 + 0.5) end

local function plan() return data.FPLN.plans[fp_plan] end
local function editable() return fp_plan ~= 1 and not data.FPLN.skip end

local function parse_coord(str, limit)
	str = tostring(str or "")
	local dir, d, m, sec = str:match("^%s*([NSEWnsew])%s*(%d+)%s+(%d+)%s+([%d%.]+)%s*$")
	local v
	if dir then
		v = tonumber(d) + tonumber(m) / 60 + tonumber(sec) / 3600
		dir = dir:upper()
		if dir == "S" or dir == "W" then v = -v end
	else
		v = tonumber(str)
	end
	if v and math.abs(v) <= limit then return v end
	return nil
end

local function fmt_coord(wp)
	if wp.x and wp.y then
		local c = call("getCoords_LatLonStandard", wp.x, wp.y)
		if type(c) == "table" and c.lat and c.lon then
			return string.format("%s %02d %02d %02d", c.lat.d, c.lat.g, c.lat.m, c.lat.s),
			       string.format("%s %03d %02d %02d", c.lon.d, c.lon.g, c.lon.m, c.lon.s)
		end
	end
	local function dms(v, pos, neg, w)
		if not v then return "" end
		local h = v < 0 and neg or pos
		v = math.abs(v)
		local d = math.floor(v); local m = math.floor((v - d) * 60); local s = math.floor(((v - d) * 60 - m) * 60 + 0.5)
		if s == 60 then s = 0; m = m + 1 end
		if m == 60 then m = 0; d = d + 1 end
		return string.format("%s %0" .. w .. "d %02d %02d", h, d, m, s)
	end
	return dms(wp.lat, "N", "S", 2), dms(wp.lon, "E", "W", 3)
end

local function from_xy(wp, x, y)
	wp.x, wp.y = x, y
	local lat, lon = call("convertMetersToLatLon", x, y)
	if lat then wp.lat, wp.lon = lat, lon end
	local alt = call("getAltitude", x, y)
	if alt then wp.gnd = m_to_ft(alt) end
end

local function from_latlon(wp)
	if not (wp.lat and wp.lon) then return end
	local x, y = call("convertLatLonToMeters", wp.lat, wp.lon)
	if x then wp.x, wp.y = x, y end
end

-- airdrop at a waypoint
local AD_MODES = {"OFF", "CARP - computed release point", "HARP - high altitude release"}
local AD_LOADS = {{text = "PER - personnel", spd = 130}, {text = "HE - heavy equipment", spd = 150},
                  {text = "CDS - container delivery", spd = 145}}
local AD_ESC   = {"OFF", "STRAIGHT AHEAD", "LEFT", "RIGHT"}        -- esc 0, 1, 2, 3
local AD_RT    = {"OFF", "LEFT", "RIGHT"}                          -- rt 0, 2, 3
local AD_DEF   = {ipd = 6, run = 2, esc = 0, escd = 4, rt = 0, pass = 2, rtw = 2}   -- mcd_airdrop.lua A.ROUTE_DEF
local MAP_DROP_RGB = {255 / 255, 0 / 255, 255 / 255}
local AD_WIDGETS = {"sFPLN_ad", "sFPLN_adMode", "coLFPLN_adMode", "sFPLN_adLoad", "coLFPLN_adLoad",
                    "sFPLN_adAlt", "sbFPLN_adAlt", "sFPLN_adSpd", "sbFPLN_adSpd", "sFPLN_adCrs", "sbFPLN_adCrs",
                    "sFPLN_adIpd", "sbFPLN_adIpd", "sFPLN_adRun", "sbFPLN_adRun", "sFPLN_adEsc", "coLFPLN_adEsc",
                    "sFPLN_adEscd", "sbFPLN_adEscd", "sFPLN_adRt", "coLFPLN_adRt", "sFPLN_adPass", "sbFPLN_adPass",
                    "sFPLN_adRtw", "sbFPLN_adRtw", "sFPLN_adNote"}
local function ad_get(wp, key)
	local a = wp and wp.ad
	if a and a[key] ~= nil then return a[key] end
	return AD_DEF[key]
end
local function ad_on(wp) return wp and wp.ad and (wp.ad.mode or 0) > 0 end
local function ad_is_ip(wp) return wp and tostring(wp.name or ""):upper():sub(1, 2) == "IP" end
local function ad_offset(x, y, crs, nm)
	local r = math.rad(crs)
	return x + math.cos(r) * nm * 1852, y + math.sin(r) * nm * 1852
end
local function ad_route(wps, i)
	local P = wps[i]
	if not (ad_on(P) and P.x and P.y) then return nil end
	local ad, prev = P.ad, wps[i - 1]
	if prev and not (prev.x and prev.y) then prev = nil end
	local crs, own_ip = nil, ad_is_ip(prev)
	if ad.crs then crs = ad.crs % 360
	elseif prev then
		local dn, de = P.x - prev.x, P.y - prev.y
		local d = math.sqrt(dn * dn + de * de) / 1852
		if d > 0.05 then crs = math.deg(math.atan2(de, dn)) % 360 end
		if d > 0.05 and d <= ad_get(P, "ipd") + 0.5 then own_ip = true end
	end
	if not prev then own_ip = false end
	crs = crs or 0
	local r = {crs = crs, own_ip = own_ip, path = {}}
	if own_ip then r.ip = {x = prev.x, y = prev.y}
	else
		local x, y = ad_offset(P.x, P.y, crs + 180, ad_get(P, "ipd"))
		r.ip = {x = x, y = y}
	end
	local function add(pt, name) r.path[#r.path + 1] = {x = pt.x, y = pt.y, name = name} end
	add(r.ip, (not own_ip) and "IP" or nil)
	add(P, nil)
	local run, rtm = ad_get(P, "run"), ad_get(P, "rt")
	if rtm > 0 then
		local sd, w = (rtm == 2) and -90 or 90, ad_get(P, "rtw")
		local alt = (ad.alt and P.gnd) and (P.gnd + ad.alt) or (P.elev or 0)
		local kt = (ad.spd or AD_LOADS[ad.load or 1].spd) * (1 + 0.02 * math.max(0, alt) / 1000)
		w = math.max(w, 2.2 * kt * kt / (68625 * math.tan(math.rad(25))))
		local A, B, C, D = {}, {}, {}, {}
		A.x, A.y = ad_offset(P.x, P.y, crs, run)
		B.x, B.y = ad_offset(A.x, A.y, crs + sd, w)
		D.x, D.y = ad_offset(r.ip.x, r.ip.y, crs + 180, run)
		C.x, C.y = ad_offset(D.x, D.y, crs + sd, w)
		r.rt, r.rt_w = {A, B, C, D}, w
		for _p = 2, math.max(2, ad_get(P, "pass")) do
			add(A, "RT A"); add(B, "RT B"); add(C, "RT C"); add(D, "RT D"); add(r.ip, nil); add(P, nil)
		end
	end
	local esc = ad_get(P, "esc")
	if esc > 0 then
		local dzx, e = {}, {}
		dzx.x, dzx.y = ad_offset(P.x, P.y, crs, run)
		local ec = (esc == 1) and crs or (crs + ((esc == 2) and -90 or 90))
		e.x, e.y = ad_offset(dzx.x, dzx.y, ec, ad_get(P, "escd"))
		r.dzx, r.esc = dzx, e
		add(dzx, "DZX"); add(e, "ESC")
	end
	return r
end
local function leg_ends(wps, i)
	local a, b = wps[i], wps[i + 1]
	local ax, ay, bx, by = a.x, a.y, b.x, b.y
	local ra = ad_route(wps, i)
	if ra and ra.esc then ax, ay = ra.esc.x, ra.esc.y end
	local rb = ad_route(wps, i + 1)
	if rb and not rb.own_ip then bx, by = rb.ip.x, rb.ip.y end
	return ax, ay, bx, by
end

-- map drawing
local function clear_map()
	for id in pairs(fp_drawn) do call("removeWaypoint", id) end
	fp_drawn = {}
end

local function draw_ad()
	for id in pairs(fp_drawn) do
		if id:find("^FPLN_%d+_D") then call("removeWaypoint", id); fp_drawn[id] = nil end
	end
	if not fp_active or fp_plan == 1 or is_pts(fp_plan) then return end
	local wps = plan().waypoints
	for i = 1, #wps do
		local r = ad_route(wps, i)
		if r then
			local base, named = "FPLN_" .. fp_plan .. "_D" .. i .. "_", {}
			local k = 0
			for j = 1, #r.path - 1 do
				local a, b = r.path[j], r.path[j + 1]
				local again = r.rt and j > 6 and not (b.name == "DZX" or b.name == "ESC")
				if not again then
					k = k + 1
					local lid = base .. "L" .. k
					call("addWaypoint", lid, {x = a.x, y = a.y, line = {x2 = b.x, y2 = b.y}, color = MAP_DROP_RGB, interactive = false})
					fp_drawn[lid] = true
				end
			end
			for _j, pt in ipairs(r.path) do
				if pt.name and not named[pt.name] and not (pt.name == "DZX" and r.rt) then
					named[pt.name] = true
					local pid = base .. "P" .. pt.name:gsub(" ", "")
					local title = pt.name
					if pt.name == "RT A" and ad_get(wps[i], "pass") > 2 then title = "RT A  x" .. (ad_get(wps[i], "pass") - 1) end
					call("addWaypoint", pid, {x = pt.x, y = pt.y, icon = MAP_GRP_ICON,
						texts = {{title = title, offsetX = -17, offsetY = 16}}, interactive = false})
					fp_drawn[pid] = true
				end
			end
		end
	end
end

local function draw_map()
	clear_map()
	if not fp_active or fp_plan == 1 then return end
	local wps = plan().waypoints
	for i, wp in ipairs(wps) do
		if wp.x and wp.y then
			local id = "FPLN_" .. fp_plan .. "_" .. i
			local label = (wp.name and wp.name ~= "") and (i .. ":" .. wp.name) or tostring(i)
			if not is_pts(fp_plan) and ad_on(wp) then label = label .. ((wp.ad.mode == 2) and " HARP" or " CARP") end
			local icon = MAP_WPT_ICON
			if fp_plan == TACT_PLAN then
				local kd = tact_kind(wp)
				icon = (kd == "TAZ") and MAP_TAZ_ICON or MAP_GRP_ICON
				label = i .. ":" .. kd .. ((wp.name and wp.name ~= "" and wp.name ~= kd) and (" " .. wp.name) or "")
				if kd == "TAZ" then label = label .. " " .. (wp.spd or 0) .. "NM" end
			end
			if fp_plan == WPN_PLAN then icon = MAP_GRP_ICON; label = "TGT " .. i end
			call("addWaypoint", id, {x = wp.x, y = wp.y, icon = icon,
				texts = {{title = label, offsetX = -17, offsetY = 16}}, interactive = editable()})
			fp_drawn[id] = true
			local nx = (not is_pts(fp_plan)) and wps[i + 1]
			if nx and nx.x and nx.y then
				local lid = "FPLN_" .. fp_plan .. "_L" .. i
				local ax, ay, bx, by = leg_ends(wps, i)
				call("addWaypoint", lid, {x = ax, y = ay, line = {x2 = bx, y2 = by},
					color = MAP_ROUTE_RGB, interactive = false})
				fp_drawn[lid] = true
			end
		end
	end
	draw_ad()
end

local function draw_lines()
	local wps = plan().waypoints
	for i = 1, FPLN_MAX_WPTS do
		local lid = "FPLN_" .. fp_plan .. "_L" .. i
		if fp_drawn[lid] then call("removeWaypoint", lid); fp_drawn[lid] = nil end
	end
	for i = 1, is_pts(fp_plan) and 0 or (#wps - 1) do
		local a, b = wps[i], wps[i + 1]
		if a.x and b.x then
			local lid = "FPLN_" .. fp_plan .. "_L" .. i
			local ax, ay, bx, by = leg_ends(wps, i)
			call("addWaypoint", lid, {x = ax, y = ay, line = {x2 = bx, y2 = by}, color = MAP_ROUTE_RGB, interactive = false})
			fp_drawn[lid] = true
		end
	end
	draw_ad()
end

-- list / detail widgets
local function plan_label(i)
	local p = data.FPLN.plans[i]
	if i == 1 then return "1: " .. ((p.name ~= "" and p.name) or "ME ROUTE") end
	return i .. ": " .. ((p.name ~= "" and p.name) or ("PLAN " .. i))
end

local function leg(wps, i)
	local a, b = wps[i - 1], wps[i]
	if not (a and b and a.x and a.y and b.x and b.y) then return nil end
	local dn, de = b.x - a.x, b.y - a.y
	local crs = math.floor(math.deg(math.atan2(de, dn)) + 0.5) % 360
	if crs == 0 then crs = 360 end
	return crs, math.sqrt(dn * dn + de * de) / 1852
end

local function total_nm(wps)
	local t = 0
	for i = 2, #wps do local _, d = leg(wps, i); t = t + (d or 0) end
	return t
end

local clear_armed = false   -- "Clear Plan" wants a second click

local function refresh_grid()
	onAction("gFPLN_wpts", "removeAllRows")
	for i, wp in ipairs(plan().waypoints) do
		local lat, lon = fmt_coord(wp)
		onAction("gFPLN_wpts", "addRow", {
			{widget = "Static", text = tostring(i)},
			{widget = "Static", text = (fp_plan == WPN_PLAN) and ("TGT " .. i) or ((fp_plan == TACT_PLAN) and (tact_kind(wp) .. ((wp.name ~= "" and wp.name ~= tact_kind(wp)) and (" " .. wp.name) or "")) or (wp.name or ""))},
			{widget = "Static", text = lat},
			{widget = "Static", text = lon},
			{widget = "Static", text = (wp.elev or 0) ~= 0 and tostring(wp.elev) or ""},
			{widget = "Static", text = (wp.spd or 0) > 0 and tostring(wp.spd) or ""},
		})
	end
	if fp_selected then onAction("gFPLN_wpts", "selectRow", {fp_selected - 1}) end
	local n = #plan().waypoints
	local ctxt = string.format("Waypoints: %d / %d    Route %.1f NM", n, FPLN_MAX_WPTS, total_nm(plan().waypoints))
	if fp_plan == TACT_PLAN then ctxt = string.format("Tactical points: %d / %d", n, FPLN_MAX_WPTS) end
	if fp_plan == WPN_PLAN then ctxt = string.format("Targets: %d / %d", n, WPN_MAX) end
	onAction("sFPLN_count", "setText", fp_plan == 1 and "" or ctxt)
end

local refresh_ad
local function refresh_detail()
	local wp = fp_selected and plan().waypoints[fp_selected]
	local on = wp ~= nil and editable()
	for _, w in ipairs({"ebFPLN_name", "ebFPLN_lat", "ebFPLN_lon", "sbFPLN_elev", "sbFPLN_spd"}) do
		onAction(w, "setEnabled", on)
	end
	local gtxt, ltxt = "", ""
	-- TACTICAL tab: the point's type, and what its two numbers are
	if fp_plan == TACT_PLAN then
		local kd = wp and tact_kind(wp) or TACT_TYPES[fp_new_kind].id
		onAction("coLFPLN_type", "setEnabled", on)
		onAction("coLFPLN_type", "selectItem", TACT_INDEX[kd])
		onAction("sFPLN_elev", "setText", (kd == "TAZ") and "TOP ft" or ((kd == "GRP") and "ELEV ft" or "HGT ft"))
		onAction("sbFPLN_spd", "setEnabled", on and kd == "TAZ")
		onAction("ebFPLN_name", "setEnabled", on and (kd == "TAZ" or kd == "GRP"))
	end
	if fp_plan == WPN_PLAN then
		onAction("sFPLN_elev", "setText", "ELEV ft")
		onAction("sbFPLN_spd", "setEnabled", false)
		onAction("ebFPLN_name", "setEnabled", false)
	end
	if wp then
		gtxt = wp.gnd and string.format("Ground %d ft MSL   (airdrop DROP ALT is above this)", wp.gnd)
		       or "Ground height unknown - move the point on the map to read it"
		local crs, nm = leg(plan().waypoints, fp_selected)
		if crs then ltxt = string.format("Leg from %d: %03d T   %.1f NM", fp_selected - 1, crs, nm)
		elseif fp_selected == 1 then ltxt = "First waypoint" end
		if is_pts(fp_plan) then
			ltxt = ""
			gtxt = wp.gnd and string.format("Ground %d ft MSL", wp.gnd) or ""
		end
	end
	onAction("sFPLN_gnd", "setText", gtxt)
	onAction("sFPLN_leg", "setText", ltxt)
	refresh_ad()
	if not wp then
		for _, w in ipairs({"ebFPLN_name", "ebFPLN_lat", "ebFPLN_lon"}) do onAction(w, "setText", "") end
		onAction("sbFPLN_elev", "setValue", 0)
		onAction("sbFPLN_spd", "setValue", 0)
		return
	end
	local lat, lon = fmt_coord(wp)
	onAction("ebFPLN_name", "setText", wp.name or "")
	onAction("ebFPLN_lat", "setText", lat)
	onAction("ebFPLN_lon", "setText", lon)
	onAction("sbFPLN_elev", "setValue", wp.elev or 0)
	onAction("sbFPLN_spd", "setValue", wp.spd or 0)
end

function refresh_ad()
	local route = not is_pts(fp_plan) and fp_plan ~= 1
	for _, w in ipairs(AD_WIDGETS) do onAction(w, "setVisible", route) end
	if not route then return end
	local wp = fp_selected and plan().waypoints[fp_selected]
	local can = wp ~= nil and editable()
	local ad = wp and wp.ad
	local mode = (ad and ad.mode) or 0
	local on = can and mode > 0
	onAction("coLFPLN_adMode", "setEnabled", can)
	onAction("coLFPLN_adMode", "selectItem", mode + 1)
	onAction("coLFPLN_adLoad", "setEnabled", on)
	onAction("coLFPLN_adLoad", "selectItem", (ad and ad.load) or 1)
	local esc, rt = ad_get(wp, "esc"), ad_get(wp, "rt")
	onAction("coLFPLN_adEsc", "setEnabled", on)
	onAction("coLFPLN_adEsc", "selectItem", esc + 1)
	onAction("coLFPLN_adRt", "setEnabled", on)
	onAction("coLFPLN_adRt", "selectItem", (rt == 2) and 2 or ((rt == 3) and 3 or 1))
	onAction("sbFPLN_adAlt", "setEnabled", on);  onAction("sbFPLN_adAlt", "setValue", (ad and ad.alt) or 0)
	onAction("sbFPLN_adSpd", "setEnabled", on);  onAction("sbFPLN_adSpd", "setValue", (ad and ad.spd) or 0)
	onAction("sbFPLN_adCrs", "setEnabled", on);  onAction("sbFPLN_adCrs", "setValue", (ad and ad.crs) or 0)
	onAction("sbFPLN_adIpd", "setEnabled", on);  onAction("sbFPLN_adIpd", "setValue", ad_get(wp, "ipd"))
	onAction("sbFPLN_adRun", "setEnabled", on);  onAction("sbFPLN_adRun", "setValue", ad_get(wp, "run"))
	onAction("sbFPLN_adEscd", "setEnabled", on and esc > 0); onAction("sbFPLN_adEscd", "setValue", ad_get(wp, "escd"))
	onAction("sbFPLN_adPass", "setEnabled", on and rt > 0);  onAction("sbFPLN_adPass", "setValue", ad_get(wp, "pass"))
	onAction("sbFPLN_adRtw", "setEnabled", on and rt > 0);   onAction("sbFPLN_adRtw", "setValue", ad_get(wp, "rtw"))
	-- what the drop comes to, in words
	local note = ""
	if wp and mode > 0 then
		local r = ad_route(plan().waypoints, fp_selected)
		if r then
			local crs = math.floor(r.crs + 0.5) % 360
			if crs == 0 then crs = 360 end
			note = string.format("Drop track %03d T", crs)
			note = note .. (r.own_ip and ("   IP: waypoint " .. (fp_selected - 1)) or string.format("   IP %d NM before", ad_get(wp, "ipd")))
			if r.rt then note = note .. string.format("   racetrack %.1f NM wide", r.rt_w) end
			local spd = (ad and ad.spd) or AD_LOADS[(ad and ad.load) or 1].spd
			note = note .. "   " .. spd .. " kt"
		end
	elseif wp and fp_selected == 1 and can then
		note = "A drop takes its track from the waypoint before it, or from DZ CRS."
	end
	onAction("sFPLN_adNote", "setText", note)
end

local function set_mode(mode)
	fp_mode = mode
	onAction("btnFPLN_AddMap", "setState", mode == "add")
	onAction("btnFPLN_Edit", "setState", mode == "edit")
	onAction("btnFPLN_Pan", "setState", mode == "pan")
	if not fp_active then return end
	if mode == "pan" or not editable() then
		call("setupDescriptorCallbacks", nil, nil, nil, nil, nil)
		call("setPanMapState")
	else
		call("setupDescriptorCallbacks", onFPLNMapAdd, onFPLNMapMove, onFPLNMapSelect, nil, nil)
		if mode == "add" then call("setAddDTCWaypointState") else call("setEditDTCWaypointState") end
	end
end

local function refresh_plan_controls()
	local items = {}
	for i = 1, TACT_PLAN - 1 do items[i] = {text = plan_label(i), id = i} end
	onAction("coLFPLN_plan", "clear");  onAction("coLFPLN_plan", "add", items)
	onAction("coLFPLN_plan", "selectItem", fp_tact and fp_route_plan or fp_plan)
	onAction("coLFPLN_load", "clear");  onAction("coLFPLN_load", "add", items)
	onAction("coLFPLN_load", "selectItem", data.FPLN.load_plan)
	onAction("ebFPLN_planName", "setText", plan().name or "")
	onAction("ebFPLN_planName", "setEnabled", fp_plan ~= 1)
	onAction("sFPLN_slot1", "setVisible", fp_plan == 1)
	local can = editable()
	clear_armed = false
	onAction("btnFPLN_Clear", "setText", fp_tact and "Clear All" or "Clear Plan")
	onAction("sFPLN_help", "setVisible", fp_plan ~= 1)
	for _, w in ipairs({"gFPLN_wpts", "btnFPLN_AddMap", "btnFPLN_Del", "btnFPLN_Up", "btnFPLN_Down", "btnFPLN_Edit",
	                    "btnFPLN_Rev", "btnFPLN_Clear"}) do
		onAction(w, "setEnabled", can)
	end
	-- ROUTE tab / TACTICAL tab: the same page, different controls
	local tact = fp_tact
	for _, w in ipairs({"sFPLN_plan", "coLFPLN_plan", "sFPLN_planName", "ebFPLN_planName", "sFPLN_load", "coLFPLN_load",
	                    "btnFPLN_Rev", "sFPLN_leg"}) do
		onAction(w, "setVisible", not tact)
	end
	local wpn = fp_plan == WPN_PLAN
	onAction("sFPLN_type", "setVisible", tact and not wpn); onAction("coLFPLN_type", "setVisible", tact and not wpn)
	onAction("sROUTE_title", "setText", wpn and "RAPID DRAGON TARGETS  1 - 9" or (tact and "TACTICAL POINTS  (MFC TACT / GRP)" or "FLIGHT PLANS"))
	onAction("sFPLN_detail", "setText", tact and "SELECTED POINT" or "SELECTED WAYPOINT")
	onAction("sFPLN_elev", "setText", wpn and "ELEV ft" or (tact and "TOP ft" or "ALT ft"))
	onAction("sFPLN_spd", "setText", tact and "RAD NM" or "GS kt")
	onAction("sbFPLN_spd", "setStep", tact and 1 or 10)
	onAction("sbFPLN_elev", "setStep", 100)
	onAction("sFPLN_help", "setText", wpn
		and "Place on Map: targets 1 - 9, in this order. Every box: store 1 to TGT 1, 2 to TGT 2 ..."
		or (tact
		and "Place on Map: new points get the TYPE shown. Zones: RAD = radius NM, TOP = top altitude."
		or "Place on Map adds after the selected waypoint (or at the end)."))
	if tact and not wpn then
		local types = {}
		for i, t in ipairs(TACT_TYPES) do types[i] = {text = t.text, id = i} end
		onAction("coLFPLN_type", "clear"); onAction("coLFPLN_type", "add", types)
	end
end

local DA_DEF = {dep = "", dep_rwy = "", arr = "", arr_rwy = "", dep_pt = false, arr_pt = false, dep_dist = 5, faf_dist = 5}
local DA_TEXT = {{w = "ebDA_depApt", key = "dep", len = 4}, {w = "ebDA_depRwy", key = "dep_rwy", len = 5},
                 {w = "ebDA_arrApt", key = "arr", len = 4}, {w = "ebDA_arrRwy", key = "arr_rwy", len = 5}}
local DA_CHECK = {{w = "cbDA_depPt", key = "dep_pt"}, {w = "cbDA_arrPt", key = "arr_pt"}}
local DA_SPIN = {{w = "sbDA_depDist", key = "dep_dist"}, {w = "sbDA_arrDist", key = "faf_dist"}}
local function da_plan()
	return data.FPLN.plans[is_pts(fp_plan) and fp_route_plan or fp_plan]
end
local function da_get(key)
	local a = da_plan().da
	if a and a[key] ~= nil then return a[key] end
	return DA_DEF[key]
end
local function da_set(key, v)
	local p = da_plan()
	if not p.da then
		p.da = {}
		for k, d in pairs(DA_DEF) do p.da[k] = d end
	end
	p.da[key] = v
end
local function da_code(t, len) return (tostring(t or ""):upper():gsub("[^%u%d]", ""):sub(1, len)) end
local function refresh_da()
	local items = {}
	for i = 1, TACT_PLAN - 1 do items[i] = {text = plan_label(i), id = i} end
	local shown = is_pts(fp_plan) and fp_route_plan or fp_plan
	onAction("coLDA_plan", "clear"); onAction("coLDA_plan", "add", items)
	onAction("coLDA_plan", "selectItem", shown)
	local can = not data.FPLN.skip
	onAction("sDA_planNote", "setText", data.FPLN.skip and "The flight plan tab is set to \"Do not upload\": nothing here is loaded."
		or ((shown == data.FPLN.load_plan) and "This is the plan that loads into the aircraft."
		or ("Not the plan that loads into the aircraft (that is plan " .. data.FPLN.load_plan .. ").")))
	for _, f in ipairs(DA_TEXT) do onAction(f.w, "setText", da_get(f.key)); onAction(f.w, "setEnabled", can) end
	for _, c in ipairs(DA_CHECK) do onAction(c.w, "setState", da_get(c.key) and true or false); onAction(c.w, "setEnabled", can) end
	for _, s in ipairs(DA_SPIN) do onAction(s.w, "setValue", da_get(s.key)); onAction(s.w, "setEnabled", can) end
end

local function fpln_refresh()
	if fp_selected and (fp_selected < 1 or fp_selected > #plan().waypoints) then fp_selected = nil end
	refresh_plan_controls()
	refresh_da()
	refresh_grid()
	refresh_detail()
	draw_map()
end

-- map callbacks (global: the
function onFPLNMapAdd(x, y)
	if fp_mode ~= "add" or not editable() then return end
	local wps = plan().waypoints
	if #wps >= FPLN_MAX_WPTS or (fp_plan == WPN_PLAN and #wps >= WPN_MAX) then return end
	local wp = {name = "", elev = 0, spd = 0}
	from_xy(wp, x, y)
	if fp_plan == WPN_PLAN then
		wp.name = "TGT"
		if wp.gnd then wp.elev = wp.gnd end
		wps[#wps + 1] = wp
		fp_selected = #wps
		refresh_grid(); refresh_detail(); draw_map()
		return
	end
	if fp_plan == TACT_PLAN then                             -- a new tactical point: the type picked
		local kd = TACT_TYPES[fp_new_kind or 1].id
		wp.kind = kd
		wp.spd = (kd == "TAZ") and 5 or 0
		if kd ~= "TAZ" and kd ~= "GRP" then wp.name = kd end
		wps[#wps + 1] = wp
		fp_selected = #wps
		refresh_grid(); refresh_detail(); draw_map()
		return
	end
	local at = (fp_selected and fp_selected >= 1 and fp_selected <= #wps) and fp_selected + 1 or #wps + 1
	local prev = wps[at - 1]
	if prev then wp.elev, wp.spd = prev.elev or 0, prev.spd or 0 end
	table.insert(wps, at, wp)
	fp_selected = at
	refresh_grid(); refresh_detail(); draw_map()
end

function onFPLNMapMove(id, x, y)
	local p, i = tostring(id or ""):match("^FPLN_(%d+)_(%d+)$")
	p, i = tonumber(p), tonumber(i)
	if p ~= fp_plan or not editable() then return end
	local wp = plan().waypoints[i]
	if not wp then return end
	from_xy(wp, x, y)
	if fp_plan == WPN_PLAN and wp.gnd then wp.elev = wp.gnd end
	call("updateWaypoint", id, {x = x, y = y})
	draw_lines()
	if i == fp_selected then refresh_detail() end
	refresh_grid()
end

function onFPLNMapSelect(id)
	local p, i = tostring(id or ""):match("^FPLN_(%d+)_(%d+)$")
	p, i = tonumber(p), tonumber(i)
	if p ~= fp_plan or not plan().waypoints[i] then return end
	fp_selected = i
	onAction("gFPLN_wpts", "selectRow", {i - 1})
	refresh_detail()
end

-- widget callbacks
local function on_plan_select(self)
	local item = self:getSelectedItem()
	if not item then return end
	fp_plan, fp_selected = self:getItemIndex(item) + 1, nil
	fpln_refresh()
	set_mode("edit")
end

local function on_type_select(self)
	local item = self:getSelectedItem()
	if not item then return end
	fp_new_kind = self:getItemIndex(item) + 1
	if fp_mode == "add" then return end
	local wp = fp_selected and editable() and fp_plan == TACT_PLAN and plan().waypoints[fp_selected]
	if not wp then return end
	local kd = TACT_TYPES[fp_new_kind].id
	if kd == tact_kind(wp) then return end
	local was_vo = TACT_INDEX[wp.name or ""] ~= nil
	wp.kind = kd
	if kd == "TAZ" then
		if (wp.spd or 0) <= 0 then wp.spd = 5 end
		if was_vo then wp.name = "" end
	else
		wp.spd = 0
		if kd == "GRP" then if was_vo then wp.name = "" end else wp.name = kd end
	end
	refresh_grid(); refresh_detail(); draw_map()
end

local function on_load_select(self)
	local item = self:getSelectedItem()
	if item then data.FPLN.load_plan = math.min(TACT_PLAN - 1, self:getItemIndex(item) + 1) end
end

local function on_plan_name(self, focused)
	if focused or fp_plan == 1 then return end
	plan().name = tostring(self:getText() or ""):upper():sub(1, PLAN_NAME_MAX)
	refresh_plan_controls()
end

local function on_grid_click(self, x, y)
	local col, row = self:getMouseCursorColumnRow(x, y)
	if col and row and col > -1 and row > -1 then
		self:selectRow(row)
		fp_selected = row + 1
		refresh_detail()
	end
end

local function on_add_map(self)
	set_mode(self:getState() and editable() and "add" or "edit")
end
local function on_edit(self) set_mode("edit") end
local function on_pan(self) set_mode(self:getState() and "pan" or "edit") end

local function on_delete()
	if not editable() or not fp_selected then return end
	local wps = plan().waypoints
	table.remove(wps, fp_selected)
	if fp_selected > #wps then fp_selected = #wps > 0 and #wps or nil end
	refresh_grid(); refresh_detail(); draw_map()
end

local function move_selected(dir)
	if not editable() or not fp_selected then return end
	local wps, j = plan().waypoints, fp_selected + dir
	if j < 1 or j > #wps then return end
	wps[fp_selected], wps[j] = wps[j], wps[fp_selected]
	fp_selected = j
	refresh_grid(); refresh_detail(); draw_map()
end

local function selected_wp() return fp_selected and editable() and plan().waypoints[fp_selected] end

local function clean_name(t) return (tostring(t or ""):upper():gsub("[^%w%-_ ]", ""):sub(1, NAME_MAX)) end

local function on_name(self, focused)
	if focused then return end
	local wp = selected_wp()
	if not wp then return end
	wp.name = clean_name(self:getText())
	refresh_grid(); refresh_detail(); draw_map()
end

local function on_name_typed(self)
	local wp = selected_wp()
	if wp then wp.name = clean_name(self:getText()) end
end

local function on_plan_name_typed(self)
	if fp_plan ~= 1 and not is_pts(fp_plan) then plan().name = tostring(self:getText() or ""):upper():sub(1, PLAN_NAME_MAX) end
end

local function on_reverse()
	if not editable() then return end
	local wps, r = plan().waypoints, {}
	for i = #wps, 1, -1 do r[#r + 1] = wps[i] end
	for i = 1, #r do wps[i] = r[i] end
	if fp_selected then fp_selected = #wps + 1 - fp_selected end
	refresh_grid(); refresh_detail(); draw_map()
end

local function on_clear(self)
	if not editable() or #plan().waypoints == 0 then return end
	if not clear_armed then
		clear_armed = true
		self:setText("Confirm?")
		return
	end
	clear_armed = false
	self:setText("Clear Plan")
	plan().waypoints = {}
	fp_selected = nil
	refresh_grid(); refresh_detail(); draw_map()
end

local function on_coord(which, limit)
	return function(self, focused)
		if focused then return end
		local wp = selected_wp()
		if not wp then return end
		local v = parse_coord(self:getText(), limit)
		if v then
			wp[which] = v
			wp.lat, wp.lon = wp.lat or 0, wp.lon or 0
			from_latlon(wp)
			if wp.x and wp.y then
				local alt = call("getAltitude", wp.x, wp.y)
				if alt then wp.gnd = m_to_ft(alt) end
				if alt and fp_plan == WPN_PLAN then wp.elev = wp.gnd end
			end
			draw_map()
		end
		refresh_grid(); refresh_detail()
	end
end

local function on_spin(field, lo, hi)
	return function(self)
		local wp = selected_wp()
		if not wp then return end
		local v = tonumber(self:getValue())
		if v then wp[field] = math.max(lo, math.min(hi, math.floor(v))) end
		refresh_grid()
	end
end

local function ad_wp()
	local wp = selected_wp()
	if not wp or is_pts(fp_plan) then return nil end
	return wp
end
local function ad_changed()
	refresh_ad(); draw_map()
end
local function on_ad_combo(key, values)
	return function(self)
		local wp = ad_wp()
		local item = self:getSelectedItem()
		if not (wp and item) then return end
		local v = values[self:getItemIndex(item) + 1]
		if v == nil then return end
		if not wp.ad then
			if key ~= "mode" or v == 0 then return end
			wp.ad = {mode = 0, load = 3}
		end
		local now = wp.ad[key]
		if now == nil then now = AD_DEF[key] end
		if now == v then return end
		wp.ad[key] = v
		ad_changed()
	end
end
-- a number: none (nil) at or below 'none', else lo .. hi
local function on_ad_spin(key, lo, hi, none)
	return function(self)
		local wp = ad_wp()
		if not (wp and wp.ad) then return end
		local v = tonumber(self:getValue())
		if not v then return end
		v = math.floor(v)
		if none and v <= none then v = nil else v = math.max(lo, math.min(hi, v)) end
		local now = wp.ad[key]
		if now == nil then now = AD_DEF[key] end
		if now == v then return end
		wp.ad[key] = v
		ad_changed()
	end
end

local function on_send()
	local msg
	if SAVER then
		msg = SAVER.send(returnData(), TYPE)   -- never throws; returns a status line
	else
		msg = "Send unavailable (" .. (SAVER_ERR or "?") .. ") - use Export"
	end
	onAction("sSendC17", "setText", tostring(msg))
end

local function da_bind()
	onAction("coLDA_plan", "add_callback", {"onChange", function(self)
		local item = self:getSelectedItem()
		if not item then return end
		fp_plan, fp_selected = self:getItemIndex(item) + 1, nil
		fp_route_plan = fp_plan
		fpln_refresh()
		set_mode("edit")
	end})
	for _, f in ipairs(DA_TEXT) do
		onAction(f.w, "add_callback", {"onChange", function(self) da_set(f.key, da_code(self:getText(), f.len)) end})
		onAction(f.w, "add_callback", {"onFocus", function(self, focused)
			if not focused then self:setText(da_get(f.key)) end
		end})
	end
	for _, c in ipairs(DA_CHECK) do
		onAction(c.w, "add_callback", {"onChange", function(self) da_set(c.key, self:getState() and true or false) end})
	end
	for _, s in ipairs(DA_SPIN) do
		onAction(s.w, "setRange", {1, 30}); onAction(s.w, "setStep", 1)
		onAction(s.w, "add_callback", {"onChange", function(self)
			local v = tonumber(self:getValue())
			if v then da_set(s.key, math.max(1, math.min(30, math.floor(v)))) end
		end})
	end
end

local function fpln_bind()
	da_bind()
	onAction("coLFPLN_plan", "add_callback", {"onChange", on_plan_select})
	onAction("coLFPLN_load", "add_callback", {"onChange", on_load_select})
	onAction("coLFPLN_type", "add_callback", {"onChange", on_type_select})
	onAction("ebFPLN_planName", "add_callback", {"onFocus", on_plan_name})
	onAction("gFPLN_wpts", "addMouseDownCallback", {on_grid_click})
	onAction("btnFPLN_AddMap", "add_callback", {"onChange", on_add_map})
	onAction("btnFPLN_Edit", "add_callback", {"onChange", on_edit})
	onAction("btnFPLN_Pan", "add_callback", {"onChange", on_pan})
	onAction("btnFPLN_Del", "add_callback", {"onChange", on_delete})
	onAction("btnFPLN_Up", "add_callback", {"onChange", function() move_selected(-1) end})
	onAction("btnFPLN_Down", "add_callback", {"onChange", function() move_selected(1) end})
	onAction("ebFPLN_name", "add_callback", {"onFocus", on_name})
	onAction("ebFPLN_name", "add_callback", {"onChange", on_name_typed})
	onAction("ebFPLN_planName", "add_callback", {"onChange", on_plan_name_typed})
	onAction("btnFPLN_Rev", "add_callback", {"onChange", on_reverse})
	onAction("btnFPLN_Clear", "add_callback", {"onChange", on_clear})
	onAction("ebFPLN_lat", "add_callback", {"onFocus", on_coord("lat", 90)})
	onAction("ebFPLN_lon", "add_callback", {"onFocus", on_coord("lon", 180)})
	onAction("sbFPLN_elev", "setRange", {-1500, 60000}); onAction("sbFPLN_elev", "setStep", 100)
	onAction("sbFPLN_elev", "add_callback", {"onChange", on_spin("elev", -1500, 60000)})
	onAction("sbFPLN_spd", "setRange", {0, 600}); onAction("sbFPLN_spd", "setStep", 10)
	onAction("sbFPLN_spd", "add_callback", {"onChange", on_spin("spd", 0, 600)})
	-- the AIRDROP block
	local function items(list) local t = {}; for i, v in ipairs(list) do t[i] = {text = (type(v) == "table") and v.text or v, id = i} end; return t end
	onAction("coLFPLN_adMode", "clear"); onAction("coLFPLN_adMode", "add", items(AD_MODES))
	onAction("coLFPLN_adLoad", "clear"); onAction("coLFPLN_adLoad", "add", items(AD_LOADS))
	onAction("coLFPLN_adEsc", "clear");  onAction("coLFPLN_adEsc", "add", items(AD_ESC))
	onAction("coLFPLN_adRt", "clear");   onAction("coLFPLN_adRt", "add", items(AD_RT))
	onAction("coLFPLN_adMode", "add_callback", {"onChange", on_ad_combo("mode", {0, 1, 2})})
	onAction("coLFPLN_adLoad", "add_callback", {"onChange", on_ad_combo("load", {1, 2, 3})})
	onAction("coLFPLN_adEsc", "add_callback", {"onChange", on_ad_combo("esc", {0, 1, 2, 3})})
	onAction("coLFPLN_adRt", "add_callback", {"onChange", on_ad_combo("rt", {0, 2, 3})})
	local function spin(w, key, lo, hi, step, none)
		onAction(w, "setRange", {none or lo, hi}); onAction(w, "setStep", step)
		onAction(w, "add_callback", {"onChange", on_ad_spin(key, lo, hi, none)})
	end
	spin("sbFPLN_adAlt", "alt", 100, 35000, 50, 0)
	spin("sbFPLN_adSpd", "spd", 100, 250, 5, 0)
	spin("sbFPLN_adCrs", "crs", 1, 360, 1, 0)
	spin("sbFPLN_adIpd", "ipd", 1, 30, 1)
	spin("sbFPLN_adRun", "run", 0, 20, 1)
	spin("sbFPLN_adEscd", "escd", 1, 30, 1)
	spin("sbFPLN_adPass", "pass", 2, 6, 1)
	spin("sbFPLN_adRtw", "rtw", 1, 20, 1)
end

local function fpln_show(on)
	fp_active = on
	if on then
		fpln_refresh()
		set_mode("edit")
	else
		clear_map()
		call("setupDescriptorCallbacks", nil, nil, nil, nil, nil)
		call("setPanMapState")
	end
end

local function ad_clean(a)
	local function int(v, lo, hi)
		v = tonumber(v)
		if not v then return nil end
		v = math.floor(v + 0.5)
		if v < lo or v > hi then return nil end
		return v
	end
	local mode = int(a.mode, 0, 2)
	if not mode then return nil end
	local rt = int(a.rt, 0, 3)
	if rt == 1 then rt = 0 end
	return {mode = mode, load = int(a.load, 1, 3) or 3, alt = int(a.alt, 100, 35000), spd = int(a.spd, 100, 250),
	        crs = int(a.crs, 1, 360), ipd = int(a.ipd, 1, 30), run = int(a.run, 0, 20), esc = int(a.esc, 0, 3),
	        escd = int(a.escd, 1, 30), rt = rt, pass = int(a.pass, 2, 6), rtw = int(a.rtw, 1, 20)}
end

local function da_clean(a)
	if type(a) ~= "table" then return nil end
	local function dist(v, def)
		v = tonumber(v)
		if not v or v < 1 or v > 30 then return def end
		return math.floor(v + 0.5)
	end
	return {dep = da_code(a.dep, 4), dep_rwy = da_code(a.dep_rwy, 5), arr = da_code(a.arr, 4), arr_rwy = da_code(a.arr_rwy, 5),
	        dep_pt = a.dep_pt == true, arr_pt = a.arr_pt == true,
	        dep_dist = dist(a.dep_dist, DA_DEF.dep_dist), faf_dist = dist(a.faf_dist, DA_DEF.faf_dist)}
end

function fpln_set_data(src)
	local function bool(v) if v == true or v == false then return v end return nil end
	if bool(src.skip) ~= nil then data.FPLN.skip = src.skip end
	local lp = tonumber(src.load_plan)
	if lp and lp >= 1 and lp < TACT_PLAN then data.FPLN.load_plan = math.floor(lp) end
	local plans = src.plans
	if type(plans) ~= "table" and type(src.waypoints) == "table" then     -- old format
		plans = {[2] = {name = "", waypoints = src.waypoints}}
		if src.use_route == false then data.FPLN.load_plan = 2 end
	end
	if type(plans) ~= "table" then return end
	if type(plans[1]) == "table" then data.FPLN.plans[1].da = da_clean(plans[1].da) end
	for i = 2, FPLN_PLANS do
		local sp = plans[i]
		if type(sp) == "table" then
			local dp = data.FPLN.plans[i]
			if i ~= TACT_PLAN then dp.da = da_clean(sp.da) end
			dp.name = tostring(sp.name or ""):upper():sub(1, PLAN_NAME_MAX)
			if type(sp.waypoints) == "table" then
				for n = 1, FPLN_MAX_WPTS do
					local w = sp.waypoints[n]
					if type(w) ~= "table" then break end
					local lat, lon = tonumber(w.lat), tonumber(w.lon)
					if lat and lon and math.abs(lat) <= 90 and math.abs(lon) <= 180 then
						local wp = {name = tostring(w.name or ""):upper():sub(1, NAME_MAX),
						            lat = lat, lon = lon, x = tonumber(w.x), y = tonumber(w.y),
						            elev = math.floor(tonumber(w.elev or w.alt_ft) or 0),
						            gnd = tonumber(w.gnd) and math.floor(tonumber(w.gnd)) or nil,
						            kind = (i == TACT_PLAN and type(w.kind) == "string" and TACT_INDEX[w.kind]) and w.kind or nil,
						            spd = math.floor(tonumber(w.spd) or 0)}
						if not (wp.x and wp.y) then from_latlon(wp) end
						if i ~= TACT_PLAN and type(w.ad) == "table" then wp.ad = ad_clean(w.ad) end
						if i == TACT_PLAN and (w.kind == "TGT" or wp.name == "TGT") then      -- a Rapid Dragon target: to its own list
							local tg = data.FPLN.plans[WPN_PLAN].waypoints
							if #tg < WPN_MAX then wp.kind = nil; wp.name = "TGT"; wp.spd = 0; tg[#tg + 1] = wp end
						else
						dp.waypoints[#dp.waypoints + 1] = wp
						end
					end
				end
			end
		end
	end
end

-- tabs / partitions
local function set_tact_tab(which)
	if which == (fp_tact and fp_plan or nil) then return end
	if which then
		if not is_pts(fp_plan) then fp_route_plan = fp_plan end
		fp_plan = which
	else
		fp_plan = fp_route_plan
	end
	fp_tact = which ~= nil
	fp_selected = nil
	if fp_active then fpln_refresh(); set_mode("edit") end
end

local function show_page(partition, page)
	local fpln = partition.panel == "pFPLN"
	for _, p in ipairs(partition.pages) do
		local on = p == page
		if fpln then on = (p == "DA") == (page == "DA") and (p == "DA" or p == "ROUTE") end
		onAction("p" .. p, "setVisible", on)
		onAction("TGI_" .. p, "setState", p == page)
	end
	if fpln then
		set_tact_tab((page == "TACT") and TACT_PLAN or ((page == "WPN") and WPN_PLAN or nil))
		if page == "DA" then refresh_da() end
	end
end

local function show_partition(id)
	for _, part in ipairs(PARTITIONS) do
		onAction(part.panel, "setVisible", part.id == id)
		if part.id == id then show_page(part, part.pages[1]) end
	end
	fpln_show(id == 4)
end

local function on_tab(self)
	local w = self.wData
	if w then
		for _, part in ipairs(PARTITIONS) do
			if part.panel == w.partition then show_page(part, w.page) end
		end
	end
end

local function on_partition(self)
	local item = self:getSelectedItem()
	if item then show_partition(self:getItemIndex(item) + 1) end
end

local function bind_all()
	-- partition drop-down
	onAction("coL_UpperMenu", "clear")
	local items = {}
	for _, part in ipairs(PARTITIONS) do items[#items + 1] = {text = part.text, id = part.id} end
	onAction("coL_UpperMenu", "add", items)
	onAction("coL_UpperMenu", "selectItem", 1)
	onAction("coL_UpperMenu", "add_callback", {"onChange", on_partition})
	-- send button
	onAction("btnSendC17", "add_callback", {"onChange", on_send})
	onAction("sSendC17", "setText", SAVER and "" or ("Send unavailable (" .. (SAVER_ERR or "?") .. ")"))
	-- tabs
	for _, part in ipairs(PARTITIONS) do
		for _, page in ipairs(part.pages) do
			onAction("TGI_" .. page, "setWData", {partition = part.panel, page = page})
			onAction("TGI_" .. page, "add_callback", {"onShow", on_tab})
		end
	end
	for _, f in ipairs(FIELDS) do
		onAction(f.w, "add_callback", {"onChange", function(self)
			local v = f.valid(self:getText())
			if v ~= nil then f.set(v) end
		end})
		onAction(f.w, "add_callback", {"onFocus", function(self, focused)
			if focused then return end
			local v = f.get()
			self:setText(v ~= nil and f.fmt(v) or "")
		end})
	end
	fpln_bind()
	-- check boxes
	for _, c in ipairs(CHECKS) do
		onAction(c.w, "add_callback", {"onChange", function(self)
			c.set(self:getState() and true or false)
			if c.w == "cbROUTE_skip" then fpln_refresh(); set_mode(fp_mode) end
		end})
	end
end

-- DTC manager interface
function init(isLoadDefaults)
	clear_map()
	data = default_data()
	fp_plan, fp_selected = 2, nil
	fp_tact, fp_route_plan = false, 2
	bind_all()
	show_partition(1)
	fill()
	return true
end

function show(b)
	if b then
		fill()
		fpln_refresh()
	else
		clear_map()
	end
end

function returnData()
	data.terrain = (type(getCurrentTerrainID) == "function" and getCurrentTerrainID()) or ""
	local out, f, plans = {}, {}, {}
	for k, v in pairs(data) do out[k] = v end
	for k, v in pairs(data.FPLN) do f[k] = v end
	for i = 1, FPLN_PLANS do plans[i] = data.FPLN.plans[i] end
	local t7 = {}
	for k, v in pairs(data.FPLN.plans[TACT_PLAN]) do t7[k] = v end
	t7.waypoints = {}
	local tg = data.FPLN.plans[WPN_PLAN].waypoints
	for _, w in ipairs(tg) do
		local c = {}
		for k, v in pairs(w) do c[k] = v end
		c.name = "TGT"; c.kind = "TGT"; c.spd = 0
		t7.waypoints[#t7.waypoints + 1] = c
	end
	for _, w in ipairs(data.FPLN.plans[TACT_PLAN].waypoints) do
		if #t7.waypoints < FPLN_MAX_WPTS then t7.waypoints[#t7.waypoints + 1] = w end
	end
	plans[TACT_PLAN] = t7
	f.plans = plans
	out.FPLN = f
	return out
end

function getSections()
	return sections
end

function setData(tbl)
	clear_map()
	data = default_data()
	fp_plan, fp_selected = 2, nil
	fp_tact, fp_route_plan = false, 2
	if type(tbl) == "table" and tbl.type == TYPE then
		local function take(src, key, valid, dst, dkey)
			if type(src) == "table" and src[key] ~= nil then
				local v = valid(src[key])
				if v ~= nil then dst[dkey or key] = v end
			end
		end
		local function bool(v) if v == true or v == false then return v end return nil end
		if type(tbl.COMM) == "table" then
			for _, r in ipairs(RADIO_ORDER) do
				local src, dst, ok = tbl.COMM[r], data.COMM[r], freq_in(RADIOS[r].lo, RADIOS[r].hi)
				if type(src) == "table" then
					take(src, "act", ok, dst); take(src, "stby", ok, dst); take(src, "skip", bool, dst)
					for i = 1, RADIOS[r].n do
						local c = src["Channel_" .. i]
						local f = type(c) == "table" and ok(c.freq)
						if f then dst["Channel_" .. i] = {freq = f} end
					end
				end
			end
		end
		take(tbl.NAV, "act", freq_in(108.0, 117.95), data.NAV); take(tbl.NAV, "stby", freq_in(108.0, 117.95), data.NAV)
		take(tbl.NAV, "crs", valid_course, data.NAV); take(tbl.NAV, "skip", bool, data.NAV)
		take(tbl.TACAN, "act", valid_tacan, data.TACAN); take(tbl.TACAN, "stby", valid_tacan, data.TACAN); take(tbl.TACAN, "skip", bool, data.TACAN)
		take(tbl.ADF, "act", valid_khz, data.ADF); take(tbl.ADF, "stby", valid_khz, data.ADF); take(tbl.ADF, "skip", bool, data.ADF)
		take(tbl.IFF, "mode3a", valid_iff, data.IFF); take(tbl.IFF, "stby", valid_iff, data.IFF)
		take(tbl.IFF, "standby", bool, data.IFF); take(tbl.IFF, "skip", bool, data.IFF)
		if type(tbl.FPLN) == "table" then fpln_set_data(tbl.FPLN) end
		if data.FPLN.load_plan >= 2 then fp_plan = data.FPLN.load_plan end   -- open the plan that loads
		data.name = tbl.name or ""
	end
	fill()
	fpln_refresh()
end

function LoadUnitData(unit)
end
