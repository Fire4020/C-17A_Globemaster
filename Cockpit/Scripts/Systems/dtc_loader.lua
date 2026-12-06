-- C-17A data transfer cartridge (DTC) loader

local M = {}
M.TYPE = "C-17A_GM"     -- our unit type (C-17A_GM.lua)
local set_param, get_param

local DTC_LOG = false
local LOG = false
local function L(msg)
	if not LOG then return end
	if not DTC_LOG then return end
	msg = "C17_DTC: " .. tostring(msg)
	if log and log.write then
		pcall(log.write, "C17_DTC", log.INFO, msg)
	else
		print(msg)
	end
end
M.log = L

-- small helpers
local function deep_merge(dst, src)
	for k, v in pairs(src) do
		if type(v) == "table" and type(dst[k]) == "table" and k ~= "presets" and k ~= "waypoints" then
			deep_merge(dst[k], v)
		else
			dst[k] = v
		end
	end
	return dst
end

local function load_file(path)
	if not loadfile then return nil end
	local chunk = loadfile(path)
	if not chunk then return nil end
	local env = {}
	if setfenv then setfenv(chunk, env) end
	local ok, err = pcall(chunk)
	if not ok then
		L("error in " .. path .. ": " .. tostring(err))
		return nil
	end
	return type(env.cartridge) == "table" and env.cartridge or nil
end

local function try(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, r = pcall(fn, ...)
	if ok then return r end
	return nil
end

local function num(v)
	if type(v) == "number" then return v end
	if type(v) == "string" then return tonumber((v:gsub(",", "."))) end
	return nil
end

-- "71X" / "71 y" / 71 -> 71, false|true
function M.parse_tacan(v)
	if type(v) == "number" then return math.floor(v), false end
	if type(v) ~= "string" then return nil end
	local ch, band = v:upper():match("^%s*(%d+)%s*([XY]?)%s*$")
	ch = tonumber(ch)
	if not ch or ch < 1 or ch > 126 then return nil end
	return ch, band == "Y"
end

-- 4 octal digits only (0-7)
function M.parse_iff(v)
	local s = type(v) == "number" and string.format("%04d", v) or (type(v) == "string" and v:match("^%s*(%d%d%d%d)%s*$"))
	if not s or s:find("[89]") then return nil end
	return tonumber(s)
end

-- mission sources
local function preset_list(radio)
	if type(radio) ~= "table" then return nil end
	local ch = radio.channels or radio.Channels or radio
	if type(ch) ~= "table" then return nil end
	local out = {}
	for i = 1, 40 do
		local c = ch[i]
		local f = num(c) or (type(c) == "table" and num(c.frequency or c.freq or c.default))
		if not f then break end
		if f > 1000 then f = f / 1e6 end   -- Hz -> MHz if it came in Hz
		out[i] = f
	end
	return #out > 0 and out or nil
end

local function from_radio_presets(cart)
	local radios = try(get_aircraft_mission_data, "Radio")
	if type(radios) ~= "table" then return false end
	local any = false
	for idx, name in ipairs({"COM1", "COM2"}) do
		local list = preset_list(radios[idx])
		if list then
			cart[name] = cart[name] or {}
			cart[name].presets = list
			cart[name].act  = list[1]
			cart[name].stby = list[2] or cart[name].stby
			any = true
			L(name .. " presets from mission: " .. #list .. " (ACT " .. list[1] .. ")")
		end
	end
	return any
end

local function prop(id)
	local v = try(get_aircraft_property, id)
	if v == nil then v = try(get_aircraft_property_or_nil, id) end
	return v
end

local function from_properties(cart)
	local any = false
	local tac = prop("DTC_TACAN")
	if tac ~= nil and M.parse_tacan(tac) then cart.TACAN = cart.TACAN or {}; cart.TACAN.act = tac; any = true end
	local iff = prop("DTC_IFF_M3A")
	if iff ~= nil and M.parse_iff(iff) then cart.IFF = cart.IFF or {}; cart.IFF.mode3a = M.parse_iff(iff); any = true end
	local vor = num(prop("DTC_VOR1"))
	if vor and vor >= 108 and vor <= 117.95 then cart.NAV = cart.NAV or {}; cart.NAV.act = vor; any = true end
	local crs = num(prop("DTC_VOR1_CRS"))
	if crs then cart.NAV = cart.NAV or {}; cart.NAV.crs = math.floor(crs) % 360; any = true end
	local adf = num(prop("DTC_ADF"))
	if adf and adf >= 190 and adf <= 1750 then cart.ADF = cart.ADF or {}; cart.ADF.act = adf; any = true end
	local route = prop("DTC_LOAD_ROUTE")
	if route ~= nil then cart.load_route = (route == true or route == 1 or route == "1" or route == "true") end
	if any then L("properties from mission: TACAN " .. tostring(tac) .. ", IFF " .. tostring(iff)) end
	return any
end

DTC_BUILT_PLAN_REVERSED = false
local function plan_order(pts)
	if not DTC_BUILT_PLAN_REVERSED then return pts end
	local r = {}
	for i = #pts, 1, -1 do r[#r + 1] = pts[i] end
	for i, w in ipairs(r) do                          -- default names follow the new order
		if type(w.name) == "string" and w.name:match("^WPT%d+$") then w.name = "WPT" .. i end
	end
	return r
end

local function from_route(cart)
	if cart.load_route == false then return false end
	local route = try(get_mission_route)
	if type(route) ~= "table" then return false end
	local pts = {}
	for i, p in ipairs(route) do
		if type(p) == "table" then
			local x, z = num(p.x), num(p.y or p.z)
			local w = {name = p.name or ("WPT" .. i), x = x, z = z, alt_ft = (num(p.alt) or 0) * 3.28084}
			if tostring(p.alt_type or ""):upper() == "RADIO" then w.alt_ft = 0 end
			local v = (num(p.speed) or 0) * 1.943844 / (1 + 0.02 * math.max(0, w.alt_ft) / 1000)
			if v >= 100 and v <= 400 then w.spd_kt = math.floor(v / 5 + 0.5) * 5 end
			if x and z then
				local geo = try(lo_to_geo_coords, x, z)
				if type(geo) == "table" then w.lat, w.lon = geo.lat or geo[1], geo.lon or geo[2] end
			end
			pts[#pts + 1] = w
		end
	end
	if #pts == 0 then return false end
	cart.waypoints = pts
	L("flight plan from mission route: " .. #pts .. " points")
	return true
end

local function apply_ed_dtc(cart, found)
	local d = type(found.data) == "table" and found.data or found
	local any = false
	local function use(t) return type(t) == "table" and not t.skip end

	if type(d.COMM) == "table" then
		for _, name in ipairs({"COM1", "COM2", "UHF", "VHF", "HF"}) do
			local src = d.COMM[name]
			if use(src) then
				local c = cart[name] or {}
				c.act, c.stby = num(src.act) or c.act, num(src.stby) or c.stby
				local list = {}
				for i = 1, 20 do
					local ch = src["Channel_" .. i]
					local f = type(ch) == "table" and num(ch.freq)
					if not f then break end
					list[i] = f
				end
				if #list > 0 then c.presets = list end
				cart[name] = c
				any = true
			end
		end
	end
	if use(d.NAV) then
		cart.NAV = cart.NAV or {}
		cart.NAV.act, cart.NAV.stby = num(d.NAV.act) or cart.NAV.act, num(d.NAV.stby) or cart.NAV.stby
		cart.NAV.crs = num(d.NAV.crs) or cart.NAV.crs
		any = true
	end
	if use(d.TACAN) then cart.TACAN = {act = d.TACAN.act, stby = d.TACAN.stby}; any = true end
	if use(d.ADF) then cart.ADF = {act = num(d.ADF.act), stby = num(d.ADF.stby)}; any = true end
	if use(d.IFF) then cart.IFF = {mode3a = d.IFF.mode3a, stby = d.IFF.stby, standby = d.IFF.standby}; any = true end
	if use(d.FPLN) then
		local lp = tonumber(d.FPLN.load_plan) or 1
		local p = type(d.FPLN.plans) == "table" and d.FPLN.plans[lp]
		if lp > 1 and type(p) == "table" and type(p.waypoints) == "table" and #p.waypoints > 0 then
			local pts = {}
			for i, w in ipairs(p.waypoints) do
				pts[i] = {name = (w.name ~= "" and w.name) or ("WPT" .. i), lat = num(w.lat), lon = num(w.lon),
				          x = num(w.x), z = num(w.y), alt_ft = num(w.elev) or 0, elev_ft = num(w.gnd), spd_kt = num(w.spd) or 0}
			end
			cart.load_route = false
			cart.waypoints = plan_order(pts)
			L("flight plan from ED DTC plan " .. lp .. " (" .. tostring(p.name) .. "): " .. #pts .. " points")
		end
		cart.da = ""
		if type(p) == "table" and type(p.da) == "table" and lp < 7 then
			local a = p.da
			local function code(v, len)
				v = tostring(v or ""):upper():gsub("[^%u%d]", ""):sub(1, len)
				return (v ~= "") and v or "-"
			end
			local function dist(v) v = num(v); return (v and v >= 1 and v <= 30) and math.floor(v + 0.5) or -1 end
			cart.da = table.concat({code(a.dep, 4), code(a.dep_rwy, 5), code(a.arr, 4), code(a.arr_rwy, 5),
			                        a.dep_pt and 1 or 0, a.arr_pt and 1 or 0, dist(a.dep_dist), dist(a.faf_dist)}, "|")
		end
		local tp = type(d.FPLN.plans) == "table" and d.FPLN.plans[7]
		if type(tp) == "table" and type(tp.waypoints) == "table" then
			cart.tact = {}
			for i, w in ipairs(tp.waypoints) do
				cart.tact[#cart.tact + 1] = {name = w.name, x = num(w.x), z = num(w.y), rad = num(w.spd) or 0, top = num(w.elev) or 0,
				                             kind = w.kind}
			end
		end
		any = true
	end
	return any
end

-- ED DTC cartridge files

local function json_decode(str)
	local pos = 1
	local function ws() pos = str:find("[^ \t\r\n]", pos) or (#str + 1) end
	local value
	local function err(m) error("JSON " .. m .. " at " .. pos) end
	local function string_()
		local out, i = {}, pos + 1
		while true do
			local c = str:sub(i, i)
			if c == "" then err("unterminated string") end
			if c == '"' then pos = i + 1; return table.concat(out) end
			if c == "\\" then
				local n = str:sub(i + 1, i + 1)
				local map = {b = "\b", f = "\f", n = "\n", r = "\r", t = "\t"}
				if n == "u" then
					local code = tonumber(str:sub(i + 2, i + 5), 16) or 63
					out[#out + 1] = code < 128 and string.char(code) or "?"
					i = i + 6
				else
					out[#out + 1] = map[n] or n
					i = i + 2
				end
			else
				out[#out + 1] = c
				i = i + 1
			end
		end
	end
	function value()
		ws()
		local c = str:sub(pos, pos)
		if c == "{" then
			local t = {}
			pos = pos + 1; ws()
			if str:sub(pos, pos) == "}" then pos = pos + 1; return t end
			while true do
				ws()
				if str:sub(pos, pos) ~= '"' then err("expected key") end
				local k = string_()
				ws()
				if str:sub(pos, pos) ~= ":" then err("expected ':'") end
				pos = pos + 1
				local v = value()
				t[tonumber(k) or k] = v      -- "1": {...} (numeric keys) -> t[1]
				ws()
				local d = str:sub(pos, pos); pos = pos + 1
				if d == "}" then return t end
				if d ~= "," then err("expected ',' or '}'") end
			end
		elseif c == "[" then
			local t = {}
			pos = pos + 1; ws()
			if str:sub(pos, pos) == "]" then pos = pos + 1; return t end
			while true do
				t[#t + 1] = value()
				ws()
				local d = str:sub(pos, pos); pos = pos + 1
				if d == "]" then return t end
				if d ~= "," then err("expected ',' or ']'") end
			end
		elseif c == '"' then
			return string_()
		elseif str:sub(pos, pos + 3) == "true" then pos = pos + 4; return true
		elseif str:sub(pos, pos + 4) == "false" then pos = pos + 5; return false
		elseif str:sub(pos, pos + 3) == "null" then pos = pos + 4; return nil
		else
			local num_s = str:match("^-?%d+%.?%d*[eE]?[-+]?%d*", pos)
			if not num_s or num_s == "" then err("unexpected '" .. c .. "'") end
			pos = pos + #num_s
			return tonumber(num_s)
		end
	end
	return value()
end
M.json_decode = json_decode

local function read_file(path)
	if not (io and io.open) then return nil end
	local f = io.open(path, "rb")
	if not f then return nil end
	local s = f:read("*a")
	f:close()
	return s
end

local function mission_dirs()
	local dirs = {}
	local tmp = (os and os.getenv) and (os.getenv("TEMP") or os.getenv("TMP"))
	if tmp then dirs[#dirs + 1] = tmp .. "/DCS/Mission/" end
	local lt = lfs and try(lfs.tempdir)
	if lt then dirs[#dirs + 1] = lt .. "/Mission/" end
	return dirs
end

local function own_position()
	local sd = try(get_base_data)
	if sd and sd.getSelfCoordinates then
		local ok, x, y, z = pcall(sd.getSelfCoordinates, sd)
		if ok and x then return x, z end
	end
	return nil
end

local function find_dtc_units(mission, type_name)
	local found = {}
	local coal = type(mission) == "table" and mission.coalition
	if type(coal) ~= "table" then return found end
	for _, side in pairs(coal) do
		for _, country in ipairs((type(side) == "table" and side.country) or {}) do
			local planes = country.plane
			for _, group in ipairs((type(planes) == "table" and planes.group) or {}) do
				for _, unit in ipairs(group.units or {}) do
					if unit.type == type_name and type(unit.DTC) == "table" then
						found[#found + 1] = unit
					end
				end
			end
		end
	end
	return found
end

local function cartridge_from_mission_files(type_name)
	for _, dir in ipairs(mission_dirs()) do
		local src = read_file(dir .. "mission")
		if src then
			local chunk = loadstring and loadstring(src)
			if chunk then
				local env = {}
				if setfenv then setfenv(chunk, env) end
				local ok = pcall(chunk)
				local units = ok and find_dtc_units(env.mission, type_name) or {}
				local best, best_d
				local px, pz = own_position()
				for _, u in ipairs(units) do
					local d = (u.skill == "Player" or u.skill == "Client") and 0 or 1e12
					if px and u.x and u.y then d = d + (u.x - px) ^ 2 + (u.y - pz) ^ 2 end
					if not best or d < best_d then best, best_d = u, d end
				end
				if best then
					local carts = best.DTC.Cartridges or {}
					local pick
					for _, c in ipairs(carts) do if c.default then pick = c end end
					pick = pick or carts[1]
					if pick and pick.name then
						local js = read_file(dir .. "DTC/" .. pick.name .. ".dtc")
						if js then
							local okj, t = pcall(json_decode, js)
							if okj and type(t) == "table" then
								L("cartridge '" .. pick.name .. "' read from " .. dir .. "DTC/")
								return t, best.DTC.AutoLoad ~= false, dir .. "DTC/" .. pick.name .. ".dtc"
							end
							L("cartridge '" .. pick.name .. "' is not valid JSON: " .. tostring(t))
						else
							L("cartridge file DTC/" .. pick.name .. ".dtc not found in " .. dir)
						end
					end
				end
			end
		end
	end
	return nil
end

-- the DTC slot
M.slot = nil

function M.insert_slot(t, why)
	if type(t) ~= "table" then return false end
	local d = type(t.data) == "table" and t.data or t
	if d.type and d.type ~= M.TYPE then L("slot: cartridge is for '" .. tostring(d.type) .. "' - not taken"); return false end
	M.slot = t
	L("slot: '" .. tostring(t.name or d.name) .. "' put in (" .. tostring(why) .. ") - press DTC LOAD to load it")
	return true
end

function M.insert_mission_default()
	local file, _, path = cartridge_from_mission_files(M.TYPE)
	if file then
		if file.type and file.type ~= M.TYPE then
			L("mission cartridge is for '" .. tostring(file.type) .. "', not " .. M.TYPE)
			return false
		end
		M.request_efm_insert(path)
		M.insert_slot(file, "mission default")
		return true
	end
	for _, key in ipairs({"DTC", "dtc", "DataCartridge"}) do
		local v = try(get_aircraft_mission_data, key)
		if type(v) == "table" then
			-- handed over in memory only: the EFM can't see this one (no file)
			L("no mission cartridge file; DCS handed DTC data under '" .. key .. "'")
			M.insert_slot(v, "mission data")
			return true
		end
	end
	L("no default cartridge for this aircraft in the mission - STANDARD blank cartridge in the slot")
	return false
end

function M.load_key()
	if M.efm_active() then
		set_param("DTC_LOAD_FROM", ((tonumber(get_param("C17_CREW_REMOTE")) or 0) > 0.5) and 1 or 0)
		set_param("DTC_LOAD_REQ", (tonumber(get_param("DTC_LOAD_REQ")) or 0) + 1)
		L("DTC LOAD: asked the EFM to load the slot ('" .. tostring(get_param("DTC_SLOT_NAME")) .. "')")
		return nil
	end
	return M.load({manual = true})
end

-- EFM cartridge store
set_param = function(name, v) local h = get_param_handle and get_param_handle(name); if h then h:set(v) end end
get_param = function(name) local h = get_param_handle and get_param_handle(name); return h and h:get() or 0 end

function M.efm_active() return (tonumber(get_param("EFM_ACTIVE")) or 0) > 0.5 end

function M.c17_dir()
	local w = lfs and try(lfs.writedir)
	if w then
		local parent = w:gsub("[/\\]+$", ""):match("^(.*[/\\])[^/\\]+$")
		if parent then return parent .. "DCS_C17/" end
	end
	local home = (os and os.getenv) and os.getenv("USERPROFILE")
	return home and (home .. "/Saved Games/DCS_C17/") or nil
end

-- tell the EFM where our folder and DCS's folder are
function M.publish_live_dir()
	local d = M.c17_dir()
	if d then set_param("DTC_LIVE_DIR", d) end
	local w = lfs and try(lfs.writedir)
	if w then set_param("DTC_DCS_DIR", w) end
end

-- hand the EFM a cartridge file for its slot (not loaded)
function M.request_efm_insert(path)
	if not path then return end
	M.publish_live_dir()
	set_param("DTC_MISSION_FILE", path)
	set_param("DTC_MISSION_REQ", (tonumber(get_param("DTC_MISSION_REQ")) or 0) + 1)
	L("mission cartridge " .. path .. " -> EFM slot")
end

function M.from_efm()
	local function n(k) return tonumber(get_param(k)) or 0 end
	local cart = {}
	for _, r in ipairs({"COM1", "COM2", "UHF", "VHF", "HF"}) do
		if n("DTC_" .. r .. "_SKIP") < 0.5 then
			local c = {act = n("DTC_" .. r .. "_ACT"), stby = n("DTC_" .. r .. "_STBY")}
			local nch = n("DTC_" .. r .. "_NCH")
			if nch > 0 then
				c.presets = {}
				for i = 1, nch do c.presets[i] = n("DTC_" .. r .. "_CH" .. i) end
			end
			cart[r] = c
		end
	end
	if n("DTC_NAV_SKIP") < 0.5 then cart.NAV = {act = n("DTC_NAV_ACT"), stby = n("DTC_NAV_STBY"), crs = n("DTC_NAV_CRS")} end
	if n("DTC_TACAN_SKIP") < 0.5 then
		local t = {}
		if n("DTC_TACAN_CH") > 0 then t.act = string.format("%d%s", n("DTC_TACAN_CH"), n("DTC_TACAN_Y") > 0.5 and "Y" or "X") end
		if n("DTC_TACAN_STBY_CH") > 0 then t.stby = string.format("%d%s", n("DTC_TACAN_STBY_CH"), n("DTC_TACAN_STBY_Y") > 0.5 and "Y" or "X") end
		cart.TACAN = t
	end
	if n("DTC_ADF_SKIP") < 0.5 then cart.ADF = {act = n("DTC_ADF_ACT"), stby = n("DTC_ADF_STBY")} end
	if n("DTC_IFF_SKIP") < 0.5 then
		cart.IFF = {mode3a = n("DTC_IFF_M3A") > 0 and n("DTC_IFF_M3A") or nil,
		            stby = n("DTC_IFF_STBY") > 0 and n("DTC_IFF_STBY") or nil,
		            standby = n("DTC_IFF_STANDBY") > 0.5}
	end
	local count = n("DTC_FPLN_COUNT")
	if n("DTC_FPLN_SKIP") < 0.5 and n("DTC_FPLN_PLAN") > 1 and count > 0 then
		local pts = {}
		for i = 1, count do
			local p = "DTC_FPLN_" .. i .. "_"
			local name = get_param(p .. "NAME")
			pts[i] = {name = (type(name) == "string" and name ~= "") and name or ("WPT" .. i),
			          lat = n(p .. "LAT"), lon = n(p .. "LON"), x = n(p .. "X"), z = n(p .. "Z"),
			          alt_ft = n(p .. "ALT"), spd_kt = n(p .. "SPD"),
			          elev_ft = (n("DTC_FPLN_HAS_GND") > 0.5 and n(p .. "GND") > -9999) and n(p .. "GND") or nil}
			local ad = get_param(p .. "AD")
			if type(ad) == "string" and ad ~= "" then pts[i].ad = ad end
		end
		cart.waypoints = plan_order(pts)
		cart.load_route = false
	end
	if n("DTC_FPLN_SKIP") < 0.5 then
		local da = get_param("DTC_FPLN_DA")
		cart.da = (type(da) == "string") and da or ""
	end
	-- the tactical points (plan 7; EFM DTC_TACT_*)
	if n("DTC_FPLN_SKIP") < 0.5 and n("DTC_TACT_HAS") > 0.5 then
		cart.tact = {}
		for i = 1, n("DTC_TACT_COUNT") do
			local p = "DTC_TACT_" .. i .. "_"
			local nm = get_param(p .. "NAME")
			cart.tact[i] = {name = (type(nm) == "string") and nm or "", x = n(p .. "X"), z = n(p .. "Z"),
			                rad = n(p .. "RAD"), top = n(p .. "ALT")}
		end
	end
	local name = get_param("DTC_NAME")
	L("applying cartridge '" .. tostring(name) .. "' from the EFM (load #" .. n("DTC_GEN") .. ")")
	return cart
end

-- in-mission DTC (DCS's own data)
local function fingerprint(v, depth)
	depth = depth or 0
	if type(v) ~= "table" then return type(v) .. ":" .. tostring(v) end
	if depth > 12 then return "{...}" end
	local keys = {}
	for k in pairs(v) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	local parts = {}
	for _, k in ipairs(keys) do parts[#parts + 1] = tostring(k) .. "=" .. fingerprint(v[k], depth + 1) end
	return "{" .. table.concat(parts, ",") .. "}"
end

local mission_fp, mission_checks = nil, 0
function M.mission_dtc_changed()
	local v = try(get_aircraft_mission_data, "DTC")
	if type(v) ~= "table" then return nil end
	local fp = fingerprint(v)
	if mission_fp == nil then mission_fp = fp; return nil end
	mission_checks = mission_checks + 1
	if mission_checks == 30 then L("in-mission DTC: watching DCS's cockpit DTC data for changes") end
	if fp == mission_fp then return nil end
	mission_fp = fp
	L("in-mission DTC: DCS updated the cockpit DTC data (rearm window closed) - loading it")
	return v
end

-- departure / arrival -> parameters
function M.publish_da(cart)
	if type(cart.da) ~= "string" then return end
	get_param_handle("DTC_WPT_DA"):set(cart.da)
	local gen = get_param_handle("DTC_DA_GEN")
	gen:set((tonumber(gen:get()) or 0) + 1)
end

-- flight plan -> parameters
function M.publish_route(cart)
	local pts = cart.waypoints or {}
	local function set(name, v) get_param_handle(name):set(v) end
	set("DTC_WPT_COUNT", #pts)
	for i, w in ipairs(pts) do
		local p = "DTC_WPT_" .. i .. "_"
		set(p .. "LAT", w.lat or 0)
		set(p .. "LON", w.lon or 0)
		set(p .. "ALT", w.alt_ft or 0)
		set(p .. "ELEV", w.elev_ft or -99999)                 -- ground elevation (ft), -99999 unknown
		set(p .. "SPD", w.spd_kt or 0)
		set(p .. "X",   w.x or 0)
		set(p .. "Z",   w.z or 0)
		set(p .. "NAME", tostring((w.name and w.name ~= "") and w.name or ("WPT" .. i)))
		set(p .. "AD", (type(w.ad) == "string") and w.ad or "")
	end
	local gen = get_param_handle("DTC_WPT_GEN")
	gen:set((tonumber(gen:get()) or 0) + 1)
	M.publish_tact(cart)
end

function M.publish_tact(cart)
	local function is_tgt(t) return t.kind == "TGT" or tostring(t.name or ""):upper() == "TGT" end
	do
		local nt = 0
		for _i, t in ipairs(cart.tact or {}) do
			if is_tgt(t) and t.x and t.z and (t.x ~= 0 or t.z ~= 0) and nt < 9 then
				nt = nt + 1
				local y = (t.top or 0) * 0.3048
				if y == 0 then
					local ok, T = pcall(require, "terrain")
					if ok and type(T) == "table" and type(T.GetHeight) == "function" then
						local ok2, h = pcall(T.GetHeight, t.x, t.z)
						if ok2 and type(h) == "number" and h > -500 and h < 9000 then y = h end
					end
				end
				get_param_handle("RD_TGT" .. nt .. "_X"):set(t.x); get_param_handle("RD_TGT" .. nt .. "_Y"):set(y); get_param_handle("RD_TGT" .. nt .. "_Z"):set(t.z)
			end
		end
		get_param_handle("RD_TGT_N"):set(nt)
		if nt > 0 then L("Rapid Dragon targets from the cartridge: " .. nt) end
	end
	if cart.tact then
		local VO = {TOWER = true, BLDG = true, CABLE = true, STRUC = true, MOBIL = true, UNK = true}
		local parts, nt, ng = {}, 0, 0
		for _i, t in ipairs(cart.tact) do
			if t.x and t.z and (t.x ~= 0 or t.z ~= 0) and #parts < 40 and not is_tgt(t) then
				local id = tostring(t.name or ""):upper():gsub("[^A-Z0-9]", ""):sub(1, 5)
				local kind = t.kind
				if kind ~= "TAZ" and kind ~= "GRP" and not VO[kind or ""] then
					kind = ((t.rad or 0) > 0) and "TAZ" or (VO[id] and id or "GRP")
				end
				local k = (kind == "TAZ") and "T" or ((kind == "GRP") and "G" or "O")
				if k == "T" then nt = nt + 1 elseif k == "G" then ng = ng + 1 end
				if k == "O" then id = kind
				elseif id == "" then id = string.format((k == "T") and "T%02d" or "G%02d", (k == "T") and nt or ng) end
				parts[#parts + 1] = string.format("%s %.0f %.0f %.1f %.0f %s", k, t.x, t.z, (k == "T") and (t.rad or 0) or 0, t.top or 0, id)
			end
		end
		local seq = get_param_handle("TACT_SEQ")
		seq:set((tonumber(seq:get()) or 0) + 1)
		get_param_handle("TACT_PTS"):set(tostring(seq:get()) .. ";" .. table.concat(parts, ";"))
	end
end

-- main entry
function M.load(opts)
	local cart, used = {}, {}

	local base = LockOn_Options and LockOn_Options.script_path or ""
	local def = load_file(base .. "DTC/default_cartridge.lua")
	if def then deep_merge(cart, def); used[#used + 1] = "defaults" end

	local c17 = M.c17_dir()
	if c17 then
		local user = load_file(c17 .. "cartridge.lua")
		if user then deep_merge(cart, user); used[#used + 1] = "DCS_C17 cartridge.lua" end
	end

	if from_radio_presets(cart) then used[#used + 1] = "mission radio presets" end
	if from_properties(cart)    then used[#used + 1] = "mission properties" end
	if opts and opts.manual then
		-- DTC LOAD without the EFM: the slot on top
		if M.slot and apply_ed_dtc(cart, M.slot) then used[#used + 1] = "DTC slot" end
	elseif not M.started then
		M.started = true
		M.insert_mission_default()             -- slot only, not loaded
	end
	if from_route(cart)         then used[#used + 1] = "mission route" end

	L((opts and opts.manual and "DTC LOAD (no EFM): " or "start-up values from: ") .. (#used > 0 and table.concat(used, ", ") or "nothing"))
	cart.sources = used
	return cart
end

return M
