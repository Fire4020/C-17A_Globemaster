-- Navigation database for the mission computer (loaded by Systems/mcd_fpl.lua)
local M = {}
local DUMP = false
local D2R = math.pi / 180
local R_NM = 3440.065

local function dist_nm(la1, lo1, la2, lo2)
	local p1, p2, dl = la1 * D2R, la2 * D2R, (lo2 - lo1) * D2R
	local a = math.sin((p2 - p1) / 2) ^ 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ^ 2
	return 2 * R_NM * math.asin(math.min(1, math.sqrt(a)))
end
local atan2 = math.atan2 or math.atan
local function crs_deg(la1, lo1, la2, lo2)                 -- initial true course
	local p1, p2, dl = la1 * D2R, la2 * D2R, (lo2 - lo1) * D2R
	local y = math.sin(dl) * math.cos(p2)
	local x = math.cos(p1) * math.sin(p2) - math.sin(p1) * math.cos(p2) * math.cos(dl)
	return (atan2(y, x) / D2R + 360) % 360
end
local function L(msg)
	if DUMP and log and log.write then pcall(log.write, "C17_NAVDB", log.INFO, tostring(msg)) end
end
local function keys(t)
	local k = {}
	if type(t) == "table" then for n, v in pairs(t) do k[#k + 1] = tostring(n) .. ":" .. type(v) end end
	table.sort(k)
	return table.concat(k, ",")
end
local function rwnorm(id)
	return (tostring(id or ""):upper():gsub("^RW", ""):gsub("^0(%d)", "%1"))
end
local function geo(x, z)
	if not lo_to_geo_coords then return nil end
	local ok, g = pcall(lo_to_geo_coords, x, z)
	if ok and type(g) == "table" then return g.lat or g[1], g.lon or g[2] end
	return nil
end

M.geo = geo
function M.xz_of(lat, lon, x, z)
	for _it = 1, 8 do
		local la0, lo0 = geo(x, z)
		if not la0 then return nil end
		local dla, dlo = lat - la0, lon - lo0
		if math.abs(dla) < 1e-8 and math.abs(dlo) < 1e-8 then break end
		local la1, lo1 = geo(x + 1000, z)
		local la2, lo2 = geo(x, z + 1000)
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

M.apts, M.by_icao, M.navs = {}, {}, {}
M.loaded = false

local BT = {VOR = 1, DME = 2, VOR_DME = 3, TACAN = 4, VORTAC = 5, HOMER = 8, AIRPORT_HOMER = 4104,
            AIRPORT_HOMER_WITH_MARKER = 4136, ILS_LOC = 16640, ICLS_LOC = 131328}
local NAV_KIND = {[1] = "VOR", [2] = "DME", [3] = "VORDME", [4] = "TACAN", [5] = "VORTAC", [8] = "NDB",
                  [4104] = "NDB", [4136] = "NDB"}

function M.load()
	if M.loaded then return end
	M.loaded = true
	-- the airport list
	local ok, list = pcall(dofile, LockOn_Options.script_path .. "Systems/airport_db.lua")
	if ok and type(list) == "table" then
		for _i, a in ipairs(list) do
			local apt = {icao = a[1], name = a[2], lat = a[3], lon = a[4], elev = a[5], rwys = {}}
			for _j, r in ipairs(a[6]) do apt.rwys[#apt.rwys + 1] = r end
			M.apts[#M.apts + 1] = apt
			M.by_icao[apt.icao] = M.by_icao[apt.icao] or apt
		end
	end
	local okT, T = pcall(require, "terrain")
	if not okT or type(T) ~= "table" then L("terrain module not available"); return end
	-- DCS airfields
	local okA, ads = false, nil
	if T.GetTerrainConfig then okA, ads = pcall(T.GetTerrainConfig, "Airdromes") end
	if okA and type(ads) == "table" then
		local first = true
		for id, ad in pairs(ads) do
			if type(ad) == "table" and ad.reference_point and not ad.abandoned then
				if first then L("airdrome fields: " .. keys(ad)); first = false end
				local rp = ad.reference_point
				local la, lo = geo(rp.x or rp[1], rp.y or rp.z or rp[2])
				local nm = (type(ad.names) == "table" and (ad.names.en or ad.names[1])) or ad.display_name or ad.name or tostring(id)
				if type(nm) == "table" then nm = nm[1] end
				nm = tostring(nm)
				if la then
					local best, bd = nil, 4
					for _i, a in ipairs(M.apts) do
						local d = dist_nm(la, lo, a.lat, a.lon)
						if d < bd then best, bd = a, d end
					end
					local rl = nil
					if T.getRunwayList and ad.roadnet then
						local okR, r = pcall(T.getRunwayList, ad.roadnet)
						if okR and type(r) == "table" then rl = r end
					end
					local apt = best
					if apt then
						apt.dcs_name = nm
						L(string.format("airdrome %s -> %s (%.1f NM)", nm, apt.icao, bd))
					else
						-- not in the list: from DCS
						local code = type(ad.code) == "string" and ad.code ~= "" and ad.code:upper() or nm:upper():gsub("[^A-Z0-9]", ""):sub(1, 4)
						apt = {icao = code, name = nm, lat = la, lon = lo, elev = 0, rwys = {}, dcs_only = true}
						if ad.height then apt.elev = ad.height / 0.3048 end
						M.apts[#M.apts + 1] = apt
						M.by_icao[code] = M.by_icao[code] or apt
						L(string.format("airdrome %s: not in the airport list, added as %s", nm, code))
					end
					if type(ad.code) == "string" and ad.code ~= "" then        -- DCS's own ICAO too
						M.by_icao[ad.code:upper()] = M.by_icao[ad.code:upper()] or apt
					end
					for _k, rw in pairs(rl or {}) do
						local la1, lo1 = geo(tonumber(rw.edge1x) or 0, tonumber(rw.edge1y) or 0)
						local la2, lo2 = geo(tonumber(rw.edge2x) or 0, tonumber(rw.edge2y) or 0)
						if la1 and la2 and rw.edge1x then
							local n1, n2 = rwnorm(rw.edge1name), rwnorm(rw.edge2name)
							local h1 = crs_deg(la1, lo1, la2, lo2)
							local num1 = tonumber(n1:match("^(%d+)"))
							if num1 and math.abs(((num1 * 10 - h1 + 540) % 360) - 180) > 90 then
								la1, lo1, la2, lo2 = la2, lo2, la1, lo1
								h1 = crs_deg(la1, lo1, la2, lo2)
							end
							local len = dist_nm(la1, lo1, la2, lo2) * 6076.12
							local e1, e2 = apt.elev, apt.elev
							if T.GetHeight then
								local ok1, hh1 = pcall(T.GetHeight, tonumber(rw.edge1x), tonumber(rw.edge1y))
								local ok2, hh2 = pcall(T.GetHeight, tonumber(rw.edge2x), tonumber(rw.edge2y))
								if ok1 and hh1 then e1 = hh1 / 0.3048 end
								if ok2 and hh2 then e2 = hh2 / 0.3048 end
							end
							local found = false
							for _j, r in ipairs(apt.rwys) do
								local a1, a2 = rwnorm(r[1]), rwnorm(r[7])
								if (a1 == n1 and a2 == n2) or (a1 == n2 and a2 == n1) then
									local s = (a1 == n1)
									local p, q = s and 0 or 6, s and 6 or 0
									r[2 + p], r[3 + p], r[4 + p], r[5 + p] = la1, lo1, e1, h1
									r[2 + q], r[3 + q], r[4 + q], r[5 + q] = la2, lo2, e2, (h1 + 180) % 360
									r[13] = len
									r.dcs = true
									found = true
								end
							end
							if not found then
								apt.rwys[#apt.rwys + 1] = {tostring(rw.edge1name or ""), la1, lo1, e1, h1, 0,
								                           tostring(rw.edge2name or ""), la2, lo2, e2, (h1 + 180) % 360, 0, len, 0, dcs = true}
							end
							L(string.format("  runway %s/%s %.0f ft hdg %.0f%s", n1, n2, len, h1, found and "" or " (DCS only)"))
						end
					end
					if rl then
						for _k, rw in pairs(rl) do L("  runway fields: " .. keys(rw)); break end
					end
				end
			end
		end
	else
		L("no Airdromes from the terrain module")
	end
	-- DCS beacons
	local okB, bs = false, nil
	if T.getBeacons then okB, bs = pcall(T.getBeacons) end
	M.ils = {}
	M.markers = {}
	if okB and type(bs) == "table" then
		local first = true
		for _k, b in pairs(bs) do
			if type(b) == "table" then
				if first then L("beacon fields: " .. keys(b)); first = false end
				local la, lo
				if type(b.positionGeo) == "table" then la, lo = b.positionGeo.latitude, b.positionGeo.longitude end
				if not la and type(b.position) == "table" then
					local p = b.position
					if p.latitude then la, lo = p.latitude, p.longitude
					else la, lo = geo(p[1] or p.x, p[3] or p.z) end
				end
				local t = tonumber(b.type) or 0
				if (t == 16408 or t == 16424 or t == 4136) and type(b.position) == "table" then
					local mx, mz = tonumber(b.position[1] or b.position.x), tonumber(b.position[3] or b.position.z)
					if mx and mz then M.markers[#M.markers + 1] = {x = mx, z = mz, kind = (t == 16424) and 2 or 1} end
				end
				if la and (t == BT.ILS_LOC or t == BT.ICLS_LOC) then
					M.ils[#M.ils + 1] = {lat = la, lon = lo, mhz = (tonumber(b.frequency) or 0) / 1e6,
					                     crs = ((tonumber(b.direction) or 0) + 180) % 360, ident = tostring(b.callsign or "")}
				elseif la and NAV_KIND[t] and b.callsign and b.callsign ~= "" then
					local id = tostring(b.callsign):upper()
					M.navs[id] = M.navs[id] or {}
					table.insert(M.navs[id], {kind = "NAV", ident = id, type = NAV_KIND[t], lat = la, lon = lo,
					                          mhz = (tonumber(b.frequency) or 0) / 1e6, chan = b.channel,
					                          name = tostring(b.display_name or "")})
				end
			end
		end
		L(string.format("%d airports, %d ILS, navaids loaded", #M.apts, #M.ils))
	end
end

local terrain_mod = nil
function M.ground_ft(x, z)
	if not x or not z then return nil end
	if terrain_mod == nil then
		local ok, T = pcall(require, "terrain")
		terrain_mod = (ok and type(T) == "table" and type(T.GetHeight) == "function") and T or false
	end
	if not terrain_mod then return nil end
	local ok, h = pcall(terrain_mod.GetHeight, x, z)
	if ok and type(h) == "number" and h > -500 and h < 9000 then return h * 3.28084 end
	return nil
end

function M.airport(icao)
	M.load()
	return M.by_icao[tostring(icao or ""):upper()]
end
function M.nearest_airport(lat, lon, max_nm)
	M.load()
	local best, bd = nil, max_nm or 30
	for _i, a in ipairs(M.apts) do
		local d = dist_nm(lat, lon, a.lat, a.lon)
		if d < bd and #a.rwys > 0 then best, bd = a, d end
	end
	return best, bd
end

function M.find(ident, near_lat, near_lon)
	M.load()
	ident = tostring(ident or ""):upper()
	local a = M.by_icao[ident]
	if a then return {kind = "APT", ident = a.icao, lat = a.lat, lon = a.lon, elev = a.elev, apt = a} end
	local list = M.navs[ident]
	if list then
		local best, bd = list[1], math.huge
		if near_lat then
			for _i, n in ipairs(list) do
				local d = dist_nm(near_lat, near_lon, n.lat, n.lon)
				if d < bd then best, bd = n, d end
			end
		end
		return best
	end
	return nil
end

local function norm(id)
	id = tostring(id or ""):upper():gsub("^RW", ""):gsub("^0(%d)", "%1")
	return id
end
local function ils_for(lat, lon, hdg)
	for _i, l in ipairs(M.ils or {}) do
		if dist_nm(lat, lon, l.lat, l.lon) < 4 and math.abs(((l.crs - hdg + 540) % 360) - 180) < 15 then return l.mhz end
	end
	return nil
end
local function end_of(r, which)
	local o = (which == 1) and 0 or 6
	local other = (which == 1) and 6 or 0
	local e = {id = r[1 + o], lat = r[2 + o], lon = r[3 + o], elev = r[4 + o], hdg = r[5 + o], disp = r[6 + o],
	           len = r[13], width = r[14]}
	local far_elev = r[4 + other]
	e.slope = (e.len > 0) and (far_elev - e.elev) / e.len * 100 or 0
	e.ils = ils_for(e.lat, e.lon, e.hdg)
	return e
end
function M.runway(apt, id)
	if not apt then return nil end
	local want = norm(id)
	for _i, r in ipairs(apt.rwys) do
		if norm(r[1]) == want then return end_of(r, 1) end
		if norm(r[7]) == want then return end_of(r, 2) end
	end
	return nil
end
-- every runway end of apt
function M.runway_ends(apt)
	local t = {}
	for _i, r in ipairs(apt and apt.rwys or {}) do t[#t + 1] = end_of(r, 1); t[#t + 1] = end_of(r, 2) end
	return t
end
function M.runway_for_heading(apt, hdg)
	local best, bd = nil, 360
	for _i, e in ipairs(M.runway_ends(apt)) do
		local d = math.abs(((e.hdg - hdg + 540) % 360) - 180)
		if d < bd then best, bd = e, d end
	end
	return best, bd
end

return M
