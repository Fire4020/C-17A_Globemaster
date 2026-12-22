-- C-17A cockpit sounds
local dev = GetSelf()
local DT  = 0.1
make_default_activity(DT)

local WACS_FAIL_GAP = 0.6
local DEBUG = false
local function note(s) if DEBUG then pcall(print_message_to_user, "C-17 sound: " .. s) end end

local SOUNDS = {
	hum       = {"Aircrafts/C-17A/c17_transformer_hum", "COCKPIT"},
	tone      = {"Aircrafts/C-17A/c17_warning_tone",    "HEADPHONES"},
	wacs_fail = {"Aircrafts/C-17A/c17_wacs_fail",       "HEADPHONES"},
}
local VOICE_FILES = {"2500_Call", "1000_Call", "500_Call", "400_Call", "300_Call", "200_Call",
	"100_Call", "30_Call", "20_Call", "10_Call", "Overspeed", "Flaps_Overspeed_Warning",
	"Landing_Gear_Overspeed", "Sink_Rate", "Sinking_Warning", "To_Low_Gear_Warning",
	"Flaps_Warning", "Stall_Warning", "Spoilers_Warning", "Minimums_Callout", "50_Call", "40_Call",
	"Autopilot_Warning_Callout", "Autothrottle_Warning_Callout", "Altitude_Callout",
	"30_Minute_Callout", "20_Minute_Callout", "10_Minute_Callout", "6_Minute_Callout", "1_Minute_Callout",
	"30_Seconds_Callout", "10_Seconds_Callout", "Number_1", "Number_2", "Number_3", "Number_4",
	"Green_Light_Callout", "Red_Light_Callout", "Missile_Launch_Callout", "Fuel_Tank_Pressure_Warning",
	"Cabin_Altitude_Callout", "TCAS_Traffic", "Terrain_Warning", "Terrain_Ahead_Callout",
	"Obstacle_Ahead_Callout", "Terrain_Fly_Up_Callout",
	"Fire_Num_1_Engine", "Fire_Num_2_Engine", "Fire_Num_3_Engine", "Fire_Num_4_Engine"}
-- TCAS "TRAFFIC, TRAFFIC" (Systems/tcas.lua TCAS_AURAL)
local TCAS_SOUND = true
local OPTIONAL_FILES = {"Glide_Slope_Callout", "Too_Low_Power_Callout", "TCAS_Climb", "TCAS_Descend",
	"TCAS_Clear_Of_Conflict", "TCAS_Monitor_Vertical_Speed", "TCAS_Adjust_Vertical_Speed",
	"TCAS_Maintain_Vertical_Speed"}
do
	local dir = tostring(LockOn_Options and LockOn_Options.script_path or "") .. "../../Sounds/Effects/Aircrafts/C-17A/voice/"
	for _, f in ipairs(OPTIONAL_FILES) do
		local h = io and io.open and io.open(dir .. f .. ".ogg", "rb")
		if h then h:close(); VOICE_FILES[#VOICE_FILES + 1] = f end
	end
end
for _, f in ipairs(VOICE_FILES) do SOUNDS[f] = {"Aircrafts/C-17A/voice/" .. f, "HEADPHONES"} end

local snd = {}
local function make_sounds()
	local hosts = {
		COCKPIT    = create_sound_host("COCKPIT", "3D", 0, 0, 0),
		HEADPHONES = create_sound_host("HEADPHONES", "2D", 0, 0, 0),
	}
	for k, s in pairs(SOUNDS) do
		snd[k] = hosts[s[2]]:create_sound(s[1])
	end
end

local function play(k)
	local s = snd[k]
	if s then s:update(nil, 1.0, 0.0); s:play_once(); note(k) else note(k .. " NOT LOADED") end
end
local function loop(k, on)
	local s = snd[k]
	if not s then return end
	if on and not s:is_playing() then s:update(nil, 1.0, 0.0); s:play_continue(); note(k .. " loop")
	elseif not on and s:is_playing() then s:stop() end
end

local p_batt  = get_param_handle("BATTERY_ON")
local p_ac    = get_param_handle("AC_POWER")
local p_wacs_fail = get_param_handle("WACS_FAIL")
local p_wacs_sil  = get_param_handle("WACS_AURAL_SILENCED")
local p_mw        = get_param_handle("MASTER_WARNING")
local p_wtest     = get_param_handle("WACS_TEST")
local p_bus_batt  = get_param_handle("BUS_BATT")

-- voice warnings + callouts
local function P(n) return get_param_handle(n) end
local p_ias, p_mach, p_ra, p_alt = P("IAS_KT"), P("MACH"), P("RADAR_ALT_FT"), P("ALTITUDE_FT")
local p_aoa, p_stall_aoa, p_wow  = P("AOA_DEG"), P("STALL_AOA_DEG"), P("WOW")
local p_gear, p_flaps, p_spoil   = P("GEAR_POS"), P("FLAPS_POS"), P("SPOILERS_POS")
local p_flap_ovs                 = P("FLAP_OVERSPEED")
local p_mins                     = P("APP_MINS_FT")
local mins_armed, mins_due       = false, nil
local p_thr = {P("THROTTLE_1"), P("THROTTLE_2"), P("THROTTLE_3"), P("THROTTLE_4")}

local function ra_stby() return P("EMCON_RA1"):get() > 0.5 and P("EMCON_RA2"):get() > 0.5 end
local function gpws_inhibit()
	return P("GPWS_OFF"):get() > 0.5 or P("GPWS_WARN_OFF"):get() > 0.5 or ra_stby()
end
-- TAWS terrain alerts
local okT, Terrain = pcall(require, "terrain")
if not okT or type(Terrain) ~= "table" or type(Terrain.GetHeight) ~= "function" then Terrain = nil end
local TAWS = {warn = false, caut = false, say = 0, t = 0, w_n = 0, c_n = 0, obst = 0, osay = 0, o_n = 0, o_last = 0}
local OBST_AHEAD_M, OBST_SIDE_M = 300, 1000
local p_taws_obst, p_tact = P("TAWS_OBST"), P("TACT_PTS")
local obst_list, obst_seen = {}, nil
local TAWS_DT, TAWS_MARGIN_FT = 0.5, 100
local TAWS_CLIMB = {{react = 3.0, g = 0.25, climb = math.rad(6)}, {react = 2.0, g = 0.5, climb = math.rad(8)}}
local TAWS_LEAD, TAWS_AHEAD = 30, 40
local p_taws_caut, p_pfd_warn = P("TAWS_CAUT"), P("PFD_WARN")
local function taws_sensor(fn)
	local B = get_base_data and get_base_data()
	if not B or not B[fn] then return nil end
	local ok, a, b, c = pcall(B[fn])
	if not ok or a == nil then ok, a, b, c = pcall(B[fn], B) end
	if ok then return a, b, c end
	return nil
end
local function taws_climb(gam0, pr, n, dt, gs)
	local h, gam, o = 0, gam0, {[0] = 0}
	for i = 1, n do
		if i * dt > pr.react and gam < pr.climb then gam = math.min(pr.climb, gam + pr.g * 9.81 / gs * dt) end
		h = h + gs * math.tan(gam) * dt
		o[i] = h
	end
	return o
end
-- Minimum Clearance Height (ft) of the TAWS mode (Fig 1-220A)
local function taws_mch(mode)
	if mode == 3 then
		local d = (P("TAWS_APT_NM"):get() * 6076 - 1700) / (15 * 6076 - 1700)
		return math.floor(7 * math.max(0, math.min(1, d))) * 100
	elseif mode == 2 then return math.max(50, math.min(700, P("TAWS_MCH"):get())) end
	return 700
end
local function obst_parse()
	local v = p_tact:get()
	if type(v) ~= "string" or v == obst_seen then return end
	obst_seen, obst_list = v, {}
	for x, z, top in v:gmatch(";O ([%-%d%.]+) ([%-%d%.]+) [%-%d%.]+ ([%-%d%.]+)") do
		x, z, top = tonumber(x), tonumber(z), tonumber(top)
		if x and z and top then
			local ok, g = pcall(Terrain.GetHeight, x, z)
			obst_list[#obst_list + 1] = {x = x, z = z, top = ((ok and tonumber(g)) or 0) + top / 3.28084}
		end
	end
end
local function obst_eval()
	if not Terrain or P("GPWS_WARN_OFF"):get() > 0.5 or p_wow:get() > 0.5 then return 0 end
	obst_parse()
	if #obst_list == 0 then return 0 end
	local x, y, z = taws_sensor("getSelfCoordinates")
	local vx, vy, vz = taws_sensor("getSelfVelocity")
	if not x or not z or not vx or not vz then return 0 end
	local gs = math.sqrt(vx * vx + vz * vz)
	if gs < 40 then return 0 end
	local mode = math.floor(P("TAWS_MODE"):get() + 0.5)
	local mch = taws_mch(mode) / 3.28084
	local sides = not (mode == 3 and p_flaps:get() >= 0.74)
	local ux, uz = vx / gs, vz / gs
	local best, code = TAWS_LEAD, 0
	for _i, o in ipairs(obst_list) do
		local dx, dz = o.x - x, o.z - z
		local tt = (dx * ux + dz * uz) / gs             -- s to abeam
		local side = dz * ux - dx * uz
		if tt >= 0 and tt < best and math.abs(side) <= OBST_SIDE_M and y + vy * tt - o.top < mch then
			local c = (math.abs(side) <= OBST_AHEAD_M) and 11 or (side > 0 and 13 or 12)
			if c == 11 or sides then best, code = tt, c end
		end
	end
	return code
end
local function taws_eval()
	if not Terrain or P("GPWS_WARN_OFF"):get() > 0.5 or ra_stby() or p_wow:get() > 0.5 then return false, false end
	local x, y, z = taws_sensor("getSelfCoordinates")
	local vx, vy, vz = taws_sensor("getSelfVelocity")
	if not x or not z or not vx or not vz then return false, false end
	local gs = math.sqrt(vx * vx + vz * vz)
	if gs < 40 then return false, false end
	local mode = math.floor(P("TAWS_MODE"):get() + 0.5)
	local mch = taws_mch(mode)
	if mch <= 0 then return false, false end
	mch = mch / 3.28084
	local margin = TAWS_MARGIN_FT / 3.28084
	local ds = math.max(120, gs)
	local dt = ds / gs
	local nk, nj = math.floor(TAWS_LEAD / dt), math.ceil(TAWS_AHEAD / dt)
	local ux, uz = vx / gs, vz / gs
	local ter = {}
	for i = 0, nk + nj do
		local ok, h = pcall(Terrain.GetHeight, x + ux * ds * i, z + uz * ds * i)
		ter[i] = (ok and tonumber(h)) or 0
	end
	local pr = TAWS_CLIMB[mode == 2 and 2 or 1]
	local act = taws_climb(math.atan(vy / gs), pr, nj, dt, gs)
	local lvl = taws_climb(0, pr, nj, dt, gs)
	local function hit(k)
		local hk = y + vy * k * dt
		local agl = hk - ter[k]
		if k > 0 and agl < margin then return true end
		for j = 0, nj do
			if hk + act[j] - ter[k + j] < math.min(mch, agl + lvl[j] - margin) then return true end
		end
		return false
	end
	if hit(0) then return true, false end
	if mode ~= 3 then
		for k = 2, nk, 2 do if hit(k) then return false, true end end
	end
	return false, false
end
local function taws_update(powered)
	if not powered then
		TAWS.warn, TAWS.caut, TAWS.say, TAWS.w_n, TAWS.c_n = false, false, 0, 0, 0
		TAWS.obst, TAWS.osay, TAWS.o_n = 0, 0, 0
		p_taws_caut:set(0); p_pfd_warn:set(0); p_taws_obst:set(0)
		return
	end
	TAWS.t = TAWS.t + DT
	if TAWS.t < TAWS_DT then return end
	TAWS.t = 0
	local w, c = taws_eval()
	-- two looks in a row (1 s) to come on, two to go off
	TAWS.w_n = w and math.min(2, TAWS.w_n + 1) or math.max(-2, math.min(0, TAWS.w_n) - 1)
	TAWS.c_n = (c or w) and math.min(2, TAWS.c_n + 1) or math.max(-2, math.min(0, TAWS.c_n) - 1)
	if TAWS.w_n >= 2 then TAWS.warn = true elseif TAWS.w_n <= -2 then TAWS.warn = false end
	local caut_was = TAWS.caut
	if TAWS.c_n >= 2 then TAWS.caut = true elseif TAWS.c_n <= -2 then TAWS.caut = false end
	if TAWS.caut and not caut_was then TAWS.say = TAWS.warn and 0 or 2 end
	p_taws_caut:set((TAWS.caut and not TAWS.warn) and 1 or 0)
	local o = obst_eval()
	if o ~= 0 and o == TAWS.o_last then TAWS.o_n = math.min(2, math.max(0, TAWS.o_n) + 1)
	elseif o == 0 then TAWS.o_n = math.max(-2, math.min(0, TAWS.o_n) - 1)
	else TAWS.o_n = 1 end
	TAWS.o_last = o
	local was = TAWS.obst
	if TAWS.o_n >= 2 then TAWS.obst = o elseif TAWS.o_n <= -2 then TAWS.obst = 0 end
	if TAWS.obst == 11 and was ~= 11 then TAWS.osay = 2 end
	p_taws_obst:set(TAWS.obst)
end
local STALL_MARGIN = 2.5
local VMO, MMO     = 350, 0.825
local VLE          = 250      -- gear extended / operating

local st = {vs = 0, alt_prev = nil, takeoff = false, max_alt = 0, field_alt = 0, wow_prev = nil,
            cr = 0, ra_prev = nil, m2 = false, m5 = 0, m5_arm = false, toga_prev = false}
local function airborne() return p_wow:get() < 0.5 end
-- GPWS modes
local GP = {}
GP.ENV1    = {{1200, 50}, {3100, 750}, {8100, 3000}, {23655, 10000}}
GP.ENV2A   = {{1950, 50}, {2912, 437}, {40000, 6000}}
GP.ENV2A_X = {{1950, 50}, {2912, 437}, {6800, 2000}, {18000, 3000}, {36000, 6000}}
GP.ENV2B   = {{2203, 200}, {2499, 375}, {5267, 790}}
GP.ENV2B_X = {{1950, 50}, {3200, 790}}
-- the rate on an envelope's edge at a radar altitude
function GP.edge(env, ra)
	if ra <= env[1][2] then return env[1][1] end
	for i = 2, #env do
		local a, b = env[i - 1], env[i]
		if ra <= b[2] then return a[1] + (b[1] - a[1]) * (ra - a[2]) / (b[2] - a[2]) end
	end
	return env[#env][1]
end
function GP.tac() return P("GPWS_TAC"):get() > 0.5 end
function GP.top(normal)
	if GP.tac() then return math.max(50, math.min(normal, P("GPWS_TAC_ALT"):get())) end
	return normal
end
function GP.land_flaps() return P("FLAP_DETENT"):get() > 2.5 end     -- handle past 1/2
function GP.mode1()
	local ra = p_ra:get()
	return airborne() and ra >= 50 and ra <= 10000 and -st.vs >= GP.edge(GP.ENV1, ra)
end
-- once an update (it keeps the on / off state): modes 2A / 2B
function GP.mode2()
	local ra, cr = p_ra:get(), st.cr
	if not airborne() then return false end
	local a, x, lo, hi
	if not GP.land_flaps() then a, x, lo, hi = GP.ENV2A, GP.ENV2A_X, 50, GP.top(6000)
	else a, x, lo, hi = GP.ENV2B, GP.ENV2B_X, st.m2 and 50 or 200, 790 end
	return ra >= lo and ra <= hi and cr >= GP.edge(st.m2 and x or a, ra)
end
function GP.mode3b()
	local ra = p_ra:get()
	return st.takeoff and not GP.land_flaps() and ra >= 50 and ra <= GP.top(500)
		and st.max_alt - p_alt:get() >= 10 + (ra - 50) * 50 / 450
end
function GP.mode4ab()
	local ra = p_ra:get()
	if not airborne() or st.takeoff or p_gear:get() >= 0.95 or ra < 50 then return false end
	if GP.land_flaps() then return ra <= 250 end
	return ra <= GP.top(500) and p_ias:get() <= 250
end
function GP.mode4c()
	local ra = p_ra:get()
	return airborne() and not st.takeoff and not GP.tac() and P("GPWS_FLAP_OVRD"):get() < 0.5
		and p_gear:get() >= 0.95 and not GP.land_flaps() and ra >= 50 and ra <= 500
end
function GP.mode5()
	if not airborne() or p_gear:get() < 0.95 or P("ILS_GS_OK"):get() < 0.5 then st.m5_arm = false; return 0 end
	local dots = -P("ILS_GS_DEV"):get() / 0.35
	if math.abs(dots) < 1 then st.m5_arm = true end
	if not st.m5_arm then return 0 end
	local ra = p_ra:get()
	if dots >= 2 and ra <= 300 and ra >= math.max(50, 150 - (dots - 2) * 100 / 1.4) then return 2 end
	if dots >= 1.3 and ra <= 1000 and ra >= math.max(50, 150 - (dots - 1.3) * 100 / 1.4) then return 1 end
	return 0
end
function GP.update(inhibit)
	local ra, air = p_ra:get(), airborne()
	if st.ra_prev and air then
		local r = math.max(-60000, math.min(60000, -(ra - st.ra_prev) / DT * 60))
		st.cr = st.cr + (r - st.cr) * DT / 0.7
	else st.cr = 0 end
	st.ra_prev = ra
	local toga = P("AFCS_TOGA"):get() > 0.5
	if toga and not st.toga_prev and air and ra < 500 then      -- go-around: mode 3B as after takeoff
		st.takeoff = true; st.max_alt = p_alt:get(); st.field_alt = p_alt:get() - ra
	end
	st.toga_prev = toga
	if inhibit then st.m2, st.m5 = false, 0
	else st.m2 = GP.mode2(); st.m5 = GP.mode5() end
end
GP.RA_VOICE = {"TCAS_Climb", "TCAS_Descend", "TCAS_Clear_Of_Conflict", "TCAS_Monitor_Vertical_Speed",
	"TCAS_Adjust_Vertical_Speed"}
function GP.ra_call(t)
	local n = P("TCAS_RA_CALL"):get()
	if GP.ra_seen ~= nil and n ~= GP.ra_seen then
		local id = math.floor(P("TCAS_RA_CALL_ID"):get() + 0.5)
		local clip = GP.RA_VOICE[id]
		if (id == 1 or id == 2) and math.floor(P("TCAS_RA_TXT"):get() + 0.5) == 2 then clip = "TCAS_Maintain_Vertical_Speed" end
		local ra = p_ra:get()
		local low = (st.vs < 0 and ra < 400) or (st.vs >= 0 and ra < 600)
		if clip and not low then GP.ra_due, GP.ra_clip = t, clip end
	end
	GP.ra_seen = n
	if GP.ra_due and t - GP.ra_due > 3 then GP.ra_due = nil end
end
GP.silenced = {}
local function lever_avg()
	local s = 0
	for i = 1, 4 do s = s + p_thr[i]:get() end
	return s / 4
end

local WARNINGS = {
	{"Stall_Warning", function()
		local a_st = p_stall_aoa:get()
		return airborne() and a_st > 1 and p_ias:get() > 60 and p_aoa:get() > a_st - STALL_MARGIN
	end, 2.2},
	{"Terrain_Warning", function() return TAWS.warn end, 2.3},      -- "TERRAIN, TERRAIN" until corrected
	{"Terrain_Fly_Up_Callout", function() return st.m2 end, 2.9},   -- modes 2A / 2B (over all other modes)
	{"To_Low_Gear_Warning", function() return GP.mode4ab() end, 3.0}, -- modes 4A / 4B (over mode 1)
	{"Sinking_Warning", function() return GP.mode3b() end, 1.5},      -- mode 3B (over mode 1)
	{"Sink_Rate", function() return GP.mode1() end, 1.6},             -- mode 1
	{"Flaps_Warning", function() return GP.mode4c() end, 3.0},        -- mode 4C
	{"Too_Low_Power_Callout", function() return st.m5 == 2 end, 3.0}, -- mode 5B
	{"Glide_Slope_Callout", function() return st.m5 == 1 end, 3.0},   -- mode 5A
	{"Terrain_Ahead_Callout", function() return TAWS.caut and TAWS.say > 0 end, 2.0,
		function() TAWS.say = TAWS.say - 1 end},
	-- "OBSTACLE AHEAD": twice for each obstacle alert (Fig 1-207)
	{"Obstacle_Ahead_Callout", function() return TAWS.obst == 11 and TAWS.osay > 0 end, 2.0,
		function() TAWS.osay = TAWS.osay - 1 end},
	{"Overspeed", function()
		return p_ias:get() > VMO + 1 or p_mach:get() > MMO + 0.002
	end, 2.6},
	"CALLOUTS",
	{"Landing_Gear_Overspeed", function()
		return airborne() and p_gear:get() > 0.02 and p_ias:get() > VLE + 1
	end, 5.0},
	{"Flaps_Overspeed_Warning", function() return p_flap_ovs:get() > 0.5 end, 5.0},
	{"Spoilers_Warning", function()
		return not airborne() and p_spoil:get() > 0.05 and lever_avg() > 0.6
	end, 4.0},
}

local GPWS_MODES = {Sink_Rate = true, Sinking_Warning = true, To_Low_Gear_Warning = true, Flaps_Warning = true,
	Terrain_Fly_Up_Callout = true, Too_Low_Power_Callout = true, Glide_Slope_Callout = true}
GP.SILENCEABLE = {Terrain_Warning = true, Terrain_Ahead_Callout = true, Obstacle_Ahead_Callout = true}
for k in pairs(GPWS_MODES) do GP.SILENCEABLE[k] = true end
for _i, w in ipairs(WARNINGS) do
	if type(w) == "table" and GPWS_MODES[w[1]] then
		local f, name = w[2], w[1]
		w[2] = function()
			if gpws_inhibit() then return false end
			return f()
		end
	end
end
local p_gpws_lt = P("GPWS_ALERT")

local CALLOUTS = {2500, 1000, 500, 400, 300, 200, 100, 50, 40, 30, 20, 10}
local armed, due = {}, {}
local CALL_STALE = 1.0

local DUR = {["2500_Call"] = 1.50, ["1000_Call"] = 1.14, ["500_Call"] = 0.93, ["400_Call"] = 0.92,
	["300_Call"] = 1.03, ["200_Call"] = 1.02, ["100_Call"] = 0.96, ["30_Call"] = 0.57, ["20_Call"] = 0.58,
	["10_Call"] = 0.41, Overspeed = 1.91, Flaps_Overspeed_Warning = 2.94, Landing_Gear_Overspeed = 2.83,
	Sink_Rate = 0.74, Sinking_Warning = 0.59, To_Low_Gear_Warning = 2.17, Flaps_Warning = 2.27,
	Stall_Warning = 1.86, Spoilers_Warning = 2.05, tone = 0.80, wacs_fail = 2.04, Minimums_Callout = 0.75,
	["50_Call"] = 0.48, ["40_Call"] = 0.52, Autopilot_Warning_Callout = 1.95,
	Autothrottle_Warning_Callout = 2.02, Altitude_Callout = 1.81,
	["30_Minute_Callout"] = 2.29, ["20_Minute_Callout"] = 2.30, ["10_Minute_Callout"] = 2.13,
	["6_Minute_Callout"] = 2.23, ["1_Minute_Callout"] = 1.90, ["30_Seconds_Callout"] = 2.42,
	["10_Seconds_Callout"] = 2.26, Green_Light_Callout = 0.97, Red_Light_Callout = 0.90,
	Missile_Launch_Callout = 2.01, Fuel_Tank_Pressure_Warning = 2.53, Cabin_Altitude_Callout = 2.24,
	TCAS_Traffic = 1.11, Terrain_Warning = 1.53, Terrain_Ahead_Callout = 1.21,
	Obstacle_Ahead_Callout = 1.30, Terrain_Fly_Up_Callout = 2.24,
	Fire_Num_1_Engine = 2.91, Fire_Num_2_Engine = 2.98, Fire_Num_3_Engine = 2.98, Fire_Num_4_Engine = 2.87,
	Number_1 = 0.85, Number_2 = 0.85, Number_3 = 0.85, Number_4 = 0.85}
local voice_cur, voice_until, now = nil, 0, 0
local p_tcas_aural = P("TCAS_AURAL")
local tcas_seen, tcas_due = nil, nil
local MWS_QUIET = 8
local MWS_LAMP_TEST = 18
local p_mws_launch, p_mws_threat, p_mws_msg = P("MWS_LAUNCH"), P("MWS_THREAT"), P("MWS_MSG")
local mws_seen, mws_pending, mws_last, mws_due, mws_test_was = nil, false, -100, nil, false
local p_tank_press = P("OBIGGS_TANK_PRESS")
local tank_was, tank_due, tank_words = false, nil, false
local FIRE = {lt = {}, handle = {}, was = {false, false, false, false}, left = {0, 0, 0, 0}, mw_was = false}
for n = 1, 4 do FIRE.lt[n] = P("FIRE_PULL_LT_" .. n); FIRE.handle[n] = P("FIRE_HANDLE_" .. n) end
local p_cabin_low = P("PRESS_CABIN_LOW")
local cabin_was, cabin_due = false, nil
local next_ok = {}
local function voice_busy() return voice_cur ~= nil and now < voice_until end
local function voice(k) voice_cur = k; voice_until = now + (DUR[k] or 2.0) + 0.15; play(k) end

local p_afcs_n, p_afcs_on = P("AFCS_DISC_AURAL"), P("AFCS_AURAL_ON")
local p_ap_warn = P("AFCS_AP_WARN")
local p_alt_tone, p_alt_dev = P("ALT_ALERT_TONE"), P("ALT_ALERT_DEV")
local afcs_seen, afcs_step, afcs_word, afcs_reps, afcs_at = nil, nil, nil, 0, 0
local alt_seen, alt_tone_due, alt_dev_at = nil, nil, 0
local AD_CALLS = {
	{"tone", "30_Minute_Callout"}, {"tone", "20_Minute_Callout"}, {"tone", "10_Minute_Callout"},
	{"tone", "6_Minute_Callout"}, {"tone", "1_Minute_Callout"}, {"tone", "30_Seconds_Callout"},
	{"tone", "10_Seconds_Callout"}, {"tone", "Number_4"}, {"Number_3"}, {"Number_2"}, {"Number_1"},
	{"Green_Light_Callout"}, {"tone", "Red_Light_Callout"},
}
local p_ad_n, p_ad_call = P("AD_CALL_N"), P("AD_CALL")
local ad_seen, ad_q = nil, {}
local function afcs_voice(t)
	local n = p_afcs_n:get()
	if afcs_seen == nil then afcs_seen = n end
	if n ~= afcs_seen then
		afcs_seen = n
		afcs_step, afcs_reps, afcs_at = "tone", 3, t
		afcs_word = (p_ap_warn:get() > 0.5) and "Autopilot_Warning_Callout" or "Autothrottle_Warning_Callout"
	end
	if p_afcs_on:get() < 0.5 then afcs_step = nil end
	local a = p_alt_tone:get()
	if alt_seen == nil then alt_seen = a end
	if a ~= alt_seen then alt_seen = a; alt_tone_due = t end
	if alt_tone_due and t - alt_tone_due > 3 then alt_tone_due = nil end
	if afcs_step and t >= afcs_at then
		if afcs_step == "tone" then voice("tone"); afcs_step = "word"
		elseif afcs_reps > 0 then voice(afcs_word); afcs_reps = afcs_reps - 1; afcs_at = voice_until + 0.8
		else afcs_step = nil end
		return true
	end
	local an = p_ad_n:get()
	if ad_seen == nil then ad_seen = an end
	if an ~= ad_seen then
		ad_seen = an
		for _i, k in ipairs(AD_CALLS[math.floor(p_ad_call:get() + 0.5)] or {}) do ad_q[#ad_q + 1] = k end
	end
	if #ad_q > 0 then voice(table.remove(ad_q, 1)); return true end
	if alt_tone_due then alt_tone_due = nil; voice("tone"); alt_dev_at = voice_until + 0.3; return true end
	if p_alt_dev:get() > 0.5 and t >= alt_dev_at then
		voice("Altitude_Callout"); alt_dev_at = voice_until + 1.0; return true
	end
	return false
end

local function update_voice(t, powered)
	now = t
	local alt = p_alt:get()
	if st.alt_prev then st.vs = st.vs + ((alt - st.alt_prev) / DT * 60 - st.vs) * DT / 1.0 end
	st.alt_prev = alt

	local air = airborne()
	if air and st.wow_prev == true then st.takeoff = true; st.max_alt = alt; st.field_alt = alt end
	if not air or p_ra:get() > 1500 or alt - st.field_alt > 1500 then st.takeoff = false end
	if st.takeoff then st.max_alt = math.max(st.max_alt, alt) end
	st.wow_prev = not air

	GP.update(gpws_inhibit())
	GP.ra_call(t)
	do
		local n = P("AURAL_SIL_N"):get()
		if GP.sil_seen ~= nil and n ~= GP.sil_seen then
			for _i, w in ipairs(WARNINGS) do
				if type(w) == "table" and GP.SILENCEABLE[w[1]] and w[2]() then GP.silenced[w[1]] = true end
			end
		end
		GP.sil_seen = n
	end
	local ra = ra_stby() and 99999 or p_ra:get()
	for _, h in ipairs(CALLOUTS) do
		if ra > h + math.max(5, 0.1 * h) then armed[h] = true end
		if armed[h] and ra <= h and air and st.vs < 0 then armed[h] = nil; due[h] = t end
	end
	for h, at in pairs(due) do if t - at > CALL_STALE then due[h] = nil end end
	local mins = p_mins:get()
	if mins >= 0 then
		if alt > mins + 100 then mins_armed = true end
		if mins_armed and air and alt <= mins and st.vs < 0 then mins_armed = false; mins_due = t end
	else
		mins_armed = false
	end
	if mins_due and t - mins_due > CALL_STALE then mins_due = nil end
	local ta_n = p_tcas_aural:get()
	if tcas_seen ~= nil and ta_n ~= tcas_seen and TCAS_SOUND then tcas_due = t end
	tcas_seen = ta_n
	if tcas_due and t - tcas_due > 3 then tcas_due = nil end
	local launches = p_mws_launch:get()
	if mws_seen ~= nil and launches ~= mws_seen then mws_pending = true end
	mws_seen = launches
	if mws_pending and t - mws_last >= MWS_QUIET then
		mws_pending = false
		if p_mws_threat:get() > 0.5 then mws_due, mws_last = t, t end
	end
	local mws_test = math.abs(p_mws_msg:get() - MWS_LAMP_TEST) < 0.5
	if mws_test and not mws_test_was then mws_due, mws_last = t, t end   -- the power-on alert, once
	mws_test_was = mws_test
	if mws_due and t - mws_due > 3 then mws_due = nil end
	do
		local mw = p_mw:get() > 0.5
		local pressed = FIRE.mw_was and not mw
		FIRE.mw_was = mw
		for n = 1, 4 do
			local on = FIRE.lt[n]:get() > 0.5
			if on and not FIRE.was[n] then FIRE.left[n] = 2 end
			if not on or pressed or FIRE.handle[n]:get() > 0.5 then FIRE.left[n] = 0 end
			FIRE.was[n] = on
		end
	end
	local tank = p_tank_press:get() > 0.5
	if tank and not tank_was then tank_due = t end
	tank_was = tank
	if tank_due and t - tank_due > 5 then tank_due = nil end
	local cabin = p_cabin_low:get() > 0.5
	if cabin and not cabin_was then cabin_due = t end
	cabin_was = cabin
	if cabin_due and t - cabin_due > 5 then cabin_due = nil end

	local gp = false
	if powered then
		for _, w in ipairs(WARNINGS) do
			if type(w) == "table" and GPWS_MODES[w[1]] and w[2]() then gp = true; break end
		end
	end
	p_gpws_lt:set(gp and 1 or 0)
	taws_update(powered)
	P("PFD_WARN"):set((powered and (TAWS.warn or st.m2)) and 2 or 0)
	if not powered then
		GP.ra_due = nil; GP.silenced = {}
		if voice_busy() then snd[voice_cur]:stop(); voice_until = 0 end
		due = {}; mins_due = nil; tcas_due = nil; mws_due = nil; mws_pending = false; tank_due = nil; tank_words = false; cabin_due = nil
		return
	end
	if voice_busy() then return end
	for n = 1, 4 do
		if FIRE.left[n] > 0 then FIRE.left[n] = FIRE.left[n] - 1; voice("Fire_Num_" .. n .. "_Engine"); return end
	end
	if tank_words then tank_words = false; voice("Fuel_Tank_Pressure_Warning"); return end
	if tank_due then tank_due = nil; tank_words = true; voice("tone"); return end
	if cabin_due then cabin_due = nil; voice("Cabin_Altitude_Callout"); return end
	if mws_due then mws_due = nil; voice("Missile_Launch_Callout"); return end
	if GP.ra_due then
		local k = GP.ra_clip
		GP.ra_due = nil
		if snd[k] then voice(k); return end
	end
	if tcas_due then tcas_due = nil; voice("TCAS_Traffic"); return end
	for _, w in ipairs(WARNINGS) do
		if w == "CALLOUTS" then
			if mins_due then mins_due = nil; voice("Minimums_Callout"); return end
			for i = #CALLOUTS, 1, -1 do         -- the lowest height due is the newest
				local h = CALLOUTS[i]
				if due[h] then due = {}; voice(h .. "_Call"); return end
			end
		elseif w[2]() then
			if snd[w[1]] and not GP.silenced[w[1]] then
				if t >= (next_ok[w[1]] or 0) then
					next_ok[w[1]] = t + w[3]; voice(w[1])
					if w[4] then w[4]() end
				end
				return
			end
		else
			next_ok[w[1]] = nil
			GP.silenced[w[1]] = nil
		end
	end
	afcs_voice(t)
end

local t          = 0
local fail_next  = nil
local fail_at    = 0
local mw_was     = false
local prox_at    = 0
local p_ske_prox = get_param_handle("SKE_PROX_AURAL")
local p_ske_fci, ske_fci_seen = get_param_handle("SKE_FCI_TONE"), nil

function post_initialize()
	make_sounds()
	mw_was = p_mw:get() > 0.5
end

function update()
	t = t + DT
	loop("hum", p_batt:get() > 0.5 or p_ac:get() > 0.5)

	local fail = p_wacs_fail:get() > 0.5 and p_wacs_sil:get() < 0.5
	if fail then
		if not fail_next then fail_next, fail_at = "tone", t end
		if t >= fail_at then                        -- timed from the clip lengths (DUR)
			if fail_next == "tone" then play("tone"); fail_next = "words"
			else play("wacs_fail"); fail_next = "tone" end
			fail_at = t + DUR[fail_next == "words" and "tone" or "wacs_fail"] + WACS_FAIL_GAP
		end
	else
		if fail_next then
			if snd.tone then snd.tone:stop() end
			if snd.wacs_fail then snd.wacs_fail:stop() end
		end
		fail_next = nil
	end
	local mw = p_mw:get() > 0.5
	if mw and not mw_was and p_wtest:get() < 0.5 and not fail then play("tone") end
	mw_was = mw

	do
		local n = p_ske_fci:get()
		if ske_fci_seen ~= nil and n ~= ske_fci_seen and p_bus_batt:get() > 0.5 then play("tone") end
		ske_fci_seen = n
	end
	if p_ske_prox:get() > 0.5 and p_bus_batt:get() > 0.5 then
		if t >= prox_at then play("tone"); prox_at = t + DUR.tone + 0.7 end
	else
		prox_at = 0
	end

	-- voice callouts / warnings: the CAWS runs off the battery bus
	update_voice(t, p_bus_batt:get() > 0.5)
end

need_to_be_closed = false
