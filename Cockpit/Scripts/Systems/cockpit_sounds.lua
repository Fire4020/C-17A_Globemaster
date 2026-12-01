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
	"Cabin_Altitude_Callout"}
local TCAS_SOUND = false
if TCAS_SOUND then VOICE_FILES[#VOICE_FILES + 1] = "TCAS_Traffic" end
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
local function gpws_4a_ft()
	if P("GPWS_TAC"):get() > 0.5 then return math.max(50, P("GPWS_TAC_ALT"):get()) end
	return 500
end
local STALL_MARGIN = 2.5
local VMO, MMO     = 350, 0.825
local VLE          = 250      -- gear extended / operating

local st = {vs = 0, alt_prev = nil, takeoff = false, max_alt = 0, field_alt = 0, wow_prev = nil}
local function airborne() return p_wow:get() < 0.5 end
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
	{"Sink_Rate", function()
		local ra = p_ra:get()
		return airborne() and ra > 50 and ra < 2500 and -st.vs > 1400 + 1.45 * ra
	end, 1.6},
	{"Sinking_Warning", function()    -- mode 3: losing height after takeoff
		local ra = p_ra:get()
		return st.takeoff and ra > 30 and ra < 1500 and st.max_alt - p_alt:get() > math.max(20, 0.1 * ra)
	end, 1.5},
	{"To_Low_Gear_Warning", function() -- mode 4A: low, slow, gear not down
		return airborne() and not st.takeoff and p_ra:get() < gpws_4a_ft() and p_gear:get() < 0.95
			and p_ias:get() < 190 and st.vs < 0
	end, 3.0},
	{"Flaps_Warning", function()
		return airborne() and not st.takeoff and p_ra:get() < 245 and p_gear:get() >= 0.95
			and p_flaps:get() < 0.74 and p_ias:get() < 159 and st.vs < 0
	end, 3.0},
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

local GPWS_MODES = {Sink_Rate = true, Sinking_Warning = true, To_Low_Gear_Warning = true, Flaps_Warning = true}
for _i, w in ipairs(WARNINGS) do
	if type(w) == "table" and GPWS_MODES[w[1]] then
		local f, name = w[2], w[1]
		w[2] = function()
			if gpws_inhibit() or (name == "Flaps_Warning" and P("GPWS_FLAP_OVRD"):get() > 0.5) then return false end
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
	if not powered then
		if voice_busy() then snd[voice_cur]:stop(); voice_until = 0 end
		due = {}; mins_due = nil; tcas_due = nil; mws_due = nil; mws_pending = false; tank_due = nil; tank_words = false; cabin_due = nil
		return
	end
	if voice_busy() then return end
	if tank_words then tank_words = false; voice("Fuel_Tank_Pressure_Warning"); return end
	if tank_due then tank_due = nil; tank_words = true; voice("tone"); return end
	if cabin_due then cabin_due = nil; voice("Cabin_Altitude_Callout"); return end
	if mws_due then mws_due = nil; voice("Missile_Launch_Callout"); return end
	if tcas_due then tcas_due = nil; voice("TCAS_Traffic"); return end
	for _, w in ipairs(WARNINGS) do
		if w == "CALLOUTS" then
			if mins_due then mins_due = nil; voice("Minimums_Callout"); return end
			for i = #CALLOUTS, 1, -1 do         -- the lowest height due is the newest
				local h = CALLOUTS[i]
				if due[h] then due = {}; voice(h .. "_Call"); return end
			end
		elseif w[2]() then
			if t >= (next_ok[w[1]] or 0) then next_ok[w[1]] = t + w[3]; voice(w[1]) end
			return
		else
			next_ok[w[1]] = nil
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

	if p_ske_prox:get() > 0.5 and p_bus_batt:get() > 0.5 then
		if t >= prox_at then play("tone"); prox_at = t + DUR.tone + 0.7 end
	else
		prox_at = 0
	end

	-- voice callouts / warnings: the CAWS runs off the battery bus
	update_voice(t, p_bus_batt:get() > 0.5)
end

need_to_be_closed = false
