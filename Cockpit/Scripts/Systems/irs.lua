-- Inertial Reference System: four IRUs (device IRS)
dofile(LockOn_Options.script_path .. "command_defs.lua")

local dev = GetSelf()
local DT  = 0.1
make_default_activity(DT)

local CMD = {}
for _i, n in ipairs({1, 2, 3, 4, 11, 12, 13, 14, 15, 21, 22, 23, 24, 25}) do
	local c = device_commands["Button_" .. n]
	CMD[c] = n
	dev:listen_command(c)
end

local P = {}
local function out(name, v)
	P[name] = P[name] or get_param_handle(name)
	P[name]:set(v)
end
local function pget(name)
	P[name] = P[name] or get_param_handle(name)
	return tonumber(P[name]:get()) or 0
end

local OFF, PRE, ALIGN, DNAV, NAV, ATT = 0, 1, 2, 3, 4, 5
local BUS = {"BUS_DC_1", "BUS_AV_DC_2", "BUS_AV_DC_3", "BUS_DC_4"}
local PILOT_IRU = 1
local BATT_LIFE = 30 * 60          -- s (para 1-1536: at least 30 minutes)
local MOVE_KT   = 1.0              -- ground speed that counts as moving

local iru = {}
for n = 1, 4 do iru[n] = {sw = false, mode = OFF, t = 0, batt = 0, realign = false} end

-- aircraft state
local S = get_base_data and get_base_data()
local function sensor(fn)
	if not S or not S[fn] then return nil end
	local ok, a, b, c = pcall(S[fn])
	if not ok or a == nil then ok, a, b, c = pcall(S[fn], S) end
	if ok then return a, b, c end
	return nil
end
local function ground_kt()
	local vx, vy, vz = sensor("getSelfVelocity")
	if type(vx) == "table" then vx, vz = vx.x or vx[1], vx.z or vx[3] end
	if not vx then return 0 end
	return math.sqrt(vx * vx + (vz or 0) * (vz or 0)) * 1.943844
end
local function on_ground()
	if pget("EFM_ACTIVE") > 0.5 then return pget("WOW") > 0.5 end
	local ra = sensor("getRadarAltitude")
	return ra ~= nil and ra < 3
end
local function latitude()
	local x, y, z = sensor("getSelfCoordinates")
	if not x or not lo_to_geo_coords then return 30 end
	local ok, g = pcall(lo_to_geo_coords, x, z)
	if ok and type(g) == "table" then return g.lat or g[1] or 30 end
	return 30
end
-- GC alignment time and when DNAV becomes available, by latitude
local function align_times(lat)
	lat = math.abs(lat)
	local full = (lat <= 45) and 240 or (240 + math.min(1, (lat - 45) / 33) * 240)
	local dnav = (lat < 45) and 90 or 240
	return full, dnav
end

-- mode logic
local function available(u, lat)
	if u.mode ~= ALIGN then return nil end
	local full, dnav = align_times(lat)
	if u.t >= full then return NAV end
	if u.t >= dnav then return DNAV end
	return nil
end
local function confirm(n)
	local u = iru[n]
	if not on_ground() or ground_kt() > MOVE_KT then return end
	if u.mode == PRE or (u.mode == ATT and u.realign) then
		u.mode, u.t, u.realign = ALIGN, 0, false
	end
end
local function select_mode(n, lat)              -- MCD: enter the available nav mode
	local u = iru[n]
	local m = available(u, lat)
	if m then u.mode = m end
end

function SetCommand(command, value)
	local n = CMD[command]
	if not n then return end
	if n <= 4 then
		local u = iru[n]
		if value < -0.5 then
			u.sw = not u.sw
			pcall(function() dev:performClickableAction(command, u.sw and 1 or 0, false) end)   -- move the knob
		else
			u.sw = value > 0.5
		end
		out("IRS_SW_" .. n, u.sw and 1 or 0)
	elseif value > 0 then
		local lat = latitude()
		local k = n % 10
		for i = 1, 4 do
			if k == 5 or k == i then
				if n < 20 then confirm(i) else select_mode(i, lat) end
			end
		end
	end
end

function post_initialize()
	local birth = LockOn_Options.init_conditions and LockOn_Options.init_conditions.birth_place
	local hot = (birth == "GROUND_HOT" or birth == "AIR_HOT")
	for n = 1, 4 do
		local u = iru[n]
		u.sw, u.mode, u.t, u.batt, u.realign = hot, hot and NAV or OFF, 0, 0, false
		out("IRS_SW_" .. n, hot and 1 or 0)
		if hot then pcall(function() dev:performClickableAction(device_commands["Button_" .. n], 1, false) end) end
	end
end

local STAT_OF = {[OFF] = 1, [PRE] = 0, [DNAV] = 6, [NAV] = 5, [ATT] = 7}

function update()
	local gnd  = on_ground()
	local gs   = ground_kt()
	local lat  = latitude()
	local brakes_set = pget("BRAKE") >= 0.5 or pget("PARK_BRAKE") > 0.5   -- pedal or parking brake
	local select_all, first_realign, no_taxi = 0, 0, false

	for n = 1, 4 do
		local u = iru[n]
		local bus = pget(BUS[n]) > 0.5
		-- power
		local powered = bus
		if u.sw and not bus and (u.mode == NAV or u.mode == DNAV or u.mode == ATT) then
			u.batt = u.batt + DT
			powered = u.batt < BATT_LIFE
		elseif bus then
			u.batt = 0
		end
		if not u.sw or not powered then
			u.mode, u.t, u.realign = OFF, 0, false
		elseif u.mode == OFF then                    -- switched on / power back
			u.mode = gnd and PRE or ATT
			u.t = 0
		end
		-- alignment
		if u.mode == ALIGN then u.t = u.t + DT end
		if (u.mode == PRE or u.mode == ALIGN) and (gs > MOVE_KT or not gnd) then
			local m = available(u, lat)               -- moved before a mode was selected
			if m then u.mode = m
			else u.mode, u.realign = ATT, true end
		end
		if u.mode == ATT and not gnd then u.realign = false end
		-- outputs
		local m_av = available(u, lat)
		local stat = STAT_OF[u.mode] or 0
		if u.mode == ALIGN then
			stat = (m_av == NAV) and 4 or ((m_av == DNAV) and 3 or 2)
			select_all = math.max(select_all, stat >= 3 and stat or 0)
		end
		if (u.mode == PRE or u.mode == ALIGN) and gnd then no_taxi = true end
		if u.realign and first_realign == 0 then first_realign = n end
		out("IRS_MODE_" .. n, u.mode)
		out("IRS_STAT_" .. n, stat)
		out("IRS_PRE_" .. n, u.mode == PRE and 1 or 0)
		out("IRS_FOM_" .. n, (u.mode == NAV) and 1 or ((u.mode == DNAV) and 4 or 0))
		out("IRS_BATT_" .. n, (u.sw and not bus and u.mode ~= OFF) and 1 or 0)
		out("IRS_REALIGN_" .. n, u.realign and 1 or 0)
		do
			local full, dnav = align_times(lat)
			local al = u.mode == ALIGN
			local function tgo(t) if not al then return -1 end return math.max(0, math.ceil(t - u.t)) end
			local function mmss(name, v)
				out(name, v)
				out(name .. "_M", v >= 0 and math.floor(v / 60) or 0); out(name .. "_S", v >= 0 and v % 60 or 0)
			end
			mmss("IRS_T_" .. n, al and math.floor(u.t) or 0)
			mmss("IRS_DNAV_TGO_" .. n, tgo(dnav))
			mmss("IRS_NAV_TGO_" .. n, tgo(full))
		end
		local inop = u.mode == OFF and u.sw
		if u.mode == PRE or u.mode == ALIGN then inop = not brakes_set end
		if u.mode == ATT then inop = true end
		out("IRS_INOP_" .. n, inop and 1 or 0)
	end
	do
		local full, dnav = align_times(lat)
		out("IRS_LAT", math.abs(lat))
		out("IRS_FULL_M", math.floor(full / 60)); out("IRS_FULL_S", math.floor(full % 60))
		out("IRS_DNAV_M", math.floor(dnav / 60)); out("IRS_DNAV_S", math.floor(dnav % 60))
	end
	out("IRS_ACTIVE", 1)                           -- Systems/hud.lua gates the displays on us
	out("IRS_SELECT_ALL", select_all)
	out("IRS_REALIGN", first_realign)
	out("IRS_NO_TAXI", no_taxi and 1 or 0)
	local pm = iru[PILOT_IRU].mode
	out("IRS_ATT_OK", (pm ~= OFF) and 1 or 0)
	out("IRS_HDG_OK", (pm == NAV or pm == DNAV) and 1 or 0)
end

need_to_be_closed = false
