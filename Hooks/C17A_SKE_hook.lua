-- C-17A Globemaster III: Stationkeeping Equipment (SKE) data hook (GameGUI hook)

local TYPE     = "C-17A_GM"
local PERIOD   = 1.5
local RANGE_M  = 20 * 1852     -- 20 NM
local TCAS_PERIOD  = 1.0       -- s
local TCAS_RANGE_M = 40 * 1852

local lfs = require('lfs')
local DIR = (lfs.writedir():gsub("[/\\]+$", ""):match("^(.*[/\\])[^/\\]+$") or lfs.writedir()) .. "DCS_C17/"
lfs.mkdir(DIR)
local HOOK_LOG = false
local function L(msg) if HOOK_LOG then log.write("C17_SKE_HOOK", log.INFO, tostring(msg)) end end

local EXPORT_CODE = [[
local function ske_type(n)
	n = tostring(n or "")
	return n:find("C%-17") ~= nil or n:find("C%-130") ~= nil or n:find("C130") ~= nil or n:find("KC%-130") ~= nil
end
local me = LoGetPlayerPlaneId and LoGetPlayerPlaneId()
local all = LoGetWorldObjects and LoGetWorldObjects()
if not me or type(all) ~= "table" then return "X\tNOEXPORT" end
local s = all[me]
if not s and LoGetSelfData then s = LoGetSelfData() end
if not s or not s.Position then return "X\tNOEXPORT" end
local function clean(v) return (tostring(v or ""):gsub("[\t\r\n]", " ")) end
local out = {string.format("S\t%d\t%.1f\t%.1f\t%.1f\t%.5f\t%s\t%s", me, s.Position.x, s.Position.y, s.Position.z,
	s.Heading or 0, clean(s.GroupName), clean(s.UnitName))}
for id, o in pairs(all) do
	if id ~= me and o.Position and o.CoalitionID == s.CoalitionID and ske_type(o.Name)
	   and not (o.Flags and o.Flags.Static) then
		local dx, dz = o.Position.x - s.Position.x, o.Position.z - s.Position.z
		if dx * dx + dz * dz < ]] .. RANGE_M .. [[ ^ 2 then
			out[#out + 1] = string.format("U\t%d\t%s\t%.1f\t%.1f\t%.1f\t%.5f\t%s\t%s\t%d", id, clean(o.Name),
				o.Position.x, o.Position.y, o.Position.z, o.Heading or 0, clean(o.GroupName), clean(o.UnitName),
				(o.Flags and o.Flags.Human) and 1 or 0)
		end
	end
end
return table.concat(out, "\n")
]]

local TCAS_CODE = [[
local me = LoGetPlayerPlaneId and LoGetPlayerPlaneId()
local all = LoGetWorldObjects and LoGetWorldObjects()
if not me or type(all) ~= "table" then return "X\tNOEXPORT" end
local s = all[me]
if not s and LoGetSelfData then s = LoGetSelfData() end
if not s or not s.Position then return "X\tNOEXPORT" end
local t = (LoGetModelTime and LoGetModelTime()) or 0
C17_TCAS_PREV = C17_TCAS_PREV or {}
local prev, now = C17_TCAS_PREV, {}
local function vel(id, p)
	local q = prev[id]
	now[id] = {p.x, p.y, p.z, t}
	if q and t > q[4] + 0.05 and t - q[4] < 5 then
		local dt = t - q[4]
		return (p.x - q[1]) / dt, (p.y - q[2]) / dt, (p.z - q[3]) / dt
	end
	return 0, 0, 0
end
local ov = LoGetVectorVelocity and LoGetVectorVelocity()
local out = {string.format("S\t%.1f\t%.1f\t%.1f\t%.5f\t%.2f\t%.2f\t%.2f", s.Position.x, s.Position.y, s.Position.z,
	s.Heading or 0, ov and ov.x or 0, ov and ov.y or 0, ov and ov.z or 0)}
for id, o in pairs(all) do
	-- hostile coalition: left out (a real TCAS sees only aircraft whose transponders answer,
	-- and hostile aircraft don't squawk); friendly and neutral aircraft are all taken as squawking
	local hostile = o.CoalitionID and s.CoalitionID and o.CoalitionID ~= s.CoalitionID
	                and o.CoalitionID ~= 0 and s.CoalitionID ~= 0
	if id ~= me and not hostile and o.Position and o.Type and o.Type.level1 == 1 and not (o.Flags and o.Flags.Static) then
		local dx, dz = o.Position.x - s.Position.x, o.Position.z - s.Position.z
		if dx * dx + dz * dz < ]] .. TCAS_RANGE_M .. [[ ^ 2 then
			local vx, vy, vz = vel(id, o.Position)
			local agl = -1
			if LoGetAltitude then
				local ok, g = pcall(LoGetAltitude, o.Position.x, o.Position.z)
				if ok and type(g) == "number" then agl = o.Position.y - g end
			end
			out[#out + 1] = string.format("A\t%d\t%.1f\t%.1f\t%.1f\t%.2f\t%.2f\t%.2f\t%.1f", id, o.Position.x, o.Position.y,
				o.Position.z, vx, vy, vz, agl)
		end
	end
end
C17_TCAS_PREV = now
return table.concat(out, "\n")
]]

local PAPER_DEVICE = 28
local HEAD_CODE = [[
local c = LoGetCameraPosition and LoGetCameraPosition()
local s = LoGetSelfData and LoGetSelfData()
if not c or not c.x or not s then return "" end
local BANK_SIGN = 1
local h, p, b = s.Heading or 0, s.Pitch or 0, BANK_SIGN * (s.Bank or 0)
local ch, sh, cp, sp, cb, sb = math.cos(h), math.sin(h), math.cos(p), math.sin(p), math.cos(b), math.sin(b)
local f  = {cp * ch, sp, cp * sh}                -- forward (x north, y up, z east)
local r0 = {-sh, 0, ch}                          -- right, wings level
local u0 = {-sp * ch, cp, -sp * sh}              -- up, wings level
local r = {r0[1] * cb - u0[1] * sb, r0[2] * cb - u0[2] * sb, r0[3] * cb - u0[3] * sb}
local u = {u0[1] * cb + r0[1] * sb, u0[2] * cb + r0[2] * sb, u0[3] * cb + r0[3] * sb}
local v = c.x
local fx = v.x * f[1] + v.y * f[2] + v.z * f[3]
local fy = v.x * u[1] + v.y * u[2] + v.z * u[3]
local fz = v.x * r[1] + v.y * r[2] + v.z * r[3]
local atan2 = math.atan2 or math.atan
local d = GetDevice and GetDevice(__DEV__)
if not d then return "" end
d:performClickableAction(10331, math.deg(atan2(fz, fx)) / 180)
d:performClickableAction(10332, math.deg(atan2(fy, math.sqrt(fx * fx + fz * fz))) / 90)
return "ok"
]]
local WANT_CODE = [[
local t = list_cockpit_params and list_cockpit_params()
if type(t) ~= "string" then return "0" end
local v = t:match("PAPER_HEAD_WANT:%s*([%-%d%.]+)")
local d = t:match("PAPER_DEV:%s*([%-%d%.]+)")
return ((v and tonumber(v) and tonumber(v) > 0.5) and "1" or "0") .. ":" .. (d or "")
]]
local HEAD_PERIOD, FLAG_PERIOD = 1 / 30, 0.25
local head_on, head_next_t, flag_next_t = false, 0, 0
local function head_wanted()
	local ok_t, t = pcall(DCS.getPlayerUnitType)
	if not ok_t or t ~= TYPE then return false end
	local ok, v = pcall(net.dostring_in, "export", WANT_CODE)
	if not ok or type(v) ~= "string" then return false end
	local want, dev = v:match("^(%d):?(.*)$")
	dev = tonumber(dev)
	if dev and dev >= 1 then PAPER_DEVICE = math.floor(dev + 0.5) end
	return want == "1"
end
local function sample_head()
	pcall(net.dostring_in, "export", (HEAD_CODE:gsub("__DEV__", tostring(PAPER_DEVICE))))
end

local function write_file(path, text)
	local tmp = path .. ".tmp"
	local f = io.open(tmp, "wb")
	if not f then return false end
	f:write(text); f:close()
	os.remove(path)
	return os.rename(tmp, path)
end

-- air-to-air TACAN
local TACAN_BEACONS, TACAN_CODE = {}, nil
local function clean(v) return (tostring(v or ""):gsub("[\t\r\n]", " ")) end
local function find_beacons()
	TACAN_BEACONS, TACAN_CODE = {}, nil
	local ok, m = pcall(DCS.getCurrentMission)
	if not ok or type(m) ~= "table" then return end
	m = (type(m.mission) == "table") and m.mission or m
	if type(m.coalition) ~= "table" then return end
	for _side, coal in pairs(m.coalition) do
		for _i, country in ipairs((type(coal) == "table" and coal.country) or {}) do
			for _k, cat in ipairs({"plane", "helicopter"}) do
				local groups = type(country[cat]) == "table" and country[cat].group or {}
				for _g, grp in ipairs(groups) do
					local names, first = {}, nil
					for _u, u in ipairs(grp.units or {}) do
						if u.unitId then names[tonumber(u.unitId)] = u.name end
						first = first or u.name
					end
					local function walk(t, depth)
						if type(t) ~= "table" or depth > 14 then return end
						if t.id == "ActivateBeacon" and type(t.params) == "table" then
							local p = t.params
							local ch = tonumber(p.channel)
							if ch and (p.type == nil or tonumber(p.type) == 4) then
								local unit = names[tonumber(p.unitId or -1)] or first
								if unit then
									TACAN_BEACONS[#TACAN_BEACONS + 1] = {unit = unit, ch = ch,
										band = (tostring(p.modeChannel or "X"):upper() == "Y") and "Y" or "X",
										brg = (p.bearing == false) and 0 or 1, cs = clean(p.callsign ~= "" and p.callsign or "~")}
								end
							end
						end
						for _key, v in pairs(t) do walk(v, depth + 1) end
					end
					walk(grp.route, 0); walk(grp.tasks, 0)
				end
			end
		end
	end
	if #TACAN_BEACONS == 0 then return end
	-- unit name -> beacon indices, for the export state
	local byname = {}
	for i, b in ipairs(TACAN_BEACONS) do
		byname[b.unit] = byname[b.unit] or {}
		table.insert(byname[b.unit], i)
	end
	local w = {}
	for name, idx in pairs(byname) do w[#w + 1] = string.format("[%q] = {%s}", name, table.concat(idx, ",")) end
	TACAN_CODE = "local W = {" .. table.concat(w, ", ") .. "}\n" .. [[
local me = LoGetPlayerPlaneId and LoGetPlayerPlaneId()
local all = LoGetWorldObjects and LoGetWorldObjects()
if not me or type(all) ~= "table" then return "X\tNOEXPORT" end
local s = all[me]
if not s and LoGetSelfData then s = LoGetSelfData() end
if not s or not s.Position then return "X\tNOEXPORT" end
local t = (LoGetModelTime and LoGetModelTime()) or 0
C17_TAC_PREV = C17_TAC_PREV or {}
local prev, now = C17_TAC_PREV, {}
local ov = LoGetVectorVelocity and LoGetVectorVelocity()
local out = {string.format("S\t%.1f\t%.1f\t%.1f\t%.2f\t%.2f\t%.2f", s.Position.x, s.Position.y, s.Position.z,
	ov and ov.x or 0, ov and ov.y or 0, ov and ov.z or 0)}
for id, o in pairs(all) do
	local idx = o.UnitName and W[o.UnitName]
	if idx and id ~= me and o.Position then
		local p, q = o.Position, prev[id]
		now[id] = {p.x, p.y, p.z, t}
		local vx, vy, vz = 0, 0, 0
		if q and t > q[4] + 0.05 and t - q[4] < 5 then
			local dt = t - q[4]
			vx, vy, vz = (p.x - q[1]) / dt, (p.y - q[2]) / dt, (p.z - q[3]) / dt
		end
		for _i, i in ipairs(idx) do
			out[#out + 1] = string.format("B\t%d\t%.1f\t%.1f\t%.1f\t%.2f\t%.2f\t%.2f", i, p.x, p.y, p.z, vx, vy, vz)
		end
	end
end
C17_TAC_PREV = now
return table.concat(out, "\n")
]]
	L("TACAN beacons in the mission: " .. #TACAN_BEACONS)
end

local tacan_seq = 0
local function sample_tacan()
	local ok_t, t = pcall(DCS.getPlayerUnitType)
	if not ok_t or t ~= TYPE then return end
	local body = ""
	if TACAN_CODE then
		local ok, b = pcall(net.dostring_in, "export", TACAN_CODE)
		if not ok or type(b) ~= "string" or b == "" then b = "X\tNOEXPORT" end
		-- "B <index> ..." -> "B <channel> <X|Y> <bearing> <callsign> ..."
		body = b:gsub("B\t(%d+)\t", function(i)
			local bc = TACAN_BEACONS[tonumber(i)]
			if not bc then return "Z\t" end
			return string.format("B\t%d\t%s\t%d\t%s\t", bc.ch, bc.band, bc.brg, bc.cs)
		end)
	end
	tacan_seq = tacan_seq + 1
	local mt = (DCS.getModelTime and DCS.getModelTime()) or 0
	write_file(DIR .. "tacan.txt", string.format("T\t%d\t%.2f\n", tacan_seq, mt) .. body .. "\n")
end

local sim_running, next_t, seq, warned = false, 0, 0, false
local tcas_next_t, tcas_seq = 0, 0

local function sample()
	local ok_t, t = pcall(DCS.getPlayerUnitType)
	if not ok_t or t ~= TYPE then return end
	local ok, body = pcall(net.dostring_in, "export", EXPORT_CODE)
	if not ok or type(body) ~= "string" or body == "" then
		body = "X\tNOEXPORT"
		if not warned then warned = true; L("export state gave no data: " .. tostring(body)) end
	end
	seq = seq + 1
	local mt = (DCS.getModelTime and DCS.getModelTime()) or 0
	write_file(DIR .. "ske.txt", string.format("T\t%d\t%.2f\n", seq, mt) .. body .. "\n")
end

local function sample_tcas()
	local ok_t, t = pcall(DCS.getPlayerUnitType)
	if not ok_t or t ~= TYPE then return end
	local ok, body = pcall(net.dostring_in, "export", TCAS_CODE)
	if not ok or type(body) ~= "string" or body == "" then body = "X\tNOEXPORT" end
	tcas_seq = tcas_seq + 1
	local mt = (DCS.getModelTime and DCS.getModelTime()) or 0
	write_file(DIR .. "tcas.txt", string.format("T\t%d\t%.2f\n", tcas_seq, mt) .. body .. "\n")
end

local callbacks = {}
function callbacks.onSimulationStart()
	sim_running, next_t, warned, tcas_next_t = true, 0, false, 0
	local okb, errb = pcall(find_beacons)
	if not okb then L("beacon search failed: " .. tostring(errb)) end
	L("C-17A SKE hook active, writing " .. DIR .. "ske.txt")
end
function callbacks.onSimulationStop()
	sim_running = false
	os.remove(DIR .. "ske.txt")
	os.remove(DIR .. "tcas.txt")
	os.remove(DIR .. "tacan.txt")
end
function callbacks.onSimulationFrame()
	if not sim_running then return end
	local t = DCS.getRealTime()
	if t >= flag_next_t then flag_next_t = t + FLAG_PERIOD; head_on = head_wanted() end
	if head_on and t >= head_next_t then
		head_next_t = t + HEAD_PERIOD
		local okh, errh = pcall(sample_head)
		if not okh then L("head sample failed: " .. tostring(errh)) end
	end
	if t >= tcas_next_t then
		tcas_next_t = t + TCAS_PERIOD
		local ok2, err2 = pcall(sample_tcas)
		if not ok2 then L("TCAS sample failed: " .. tostring(err2)) end
		local ok3, err3 = pcall(sample_tacan)
		if not ok3 then L("TACAN sample failed: " .. tostring(err3)) end
	end
	if t < next_t then return end
	next_t = t + PERIOD
	local ok, err = pcall(sample)
	if not ok then L("sample failed: " .. tostring(err)) end
end
DCS.setUserCallbacks(callbacks)
L("loaded")
