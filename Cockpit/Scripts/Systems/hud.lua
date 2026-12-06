-- C-17A HUD data device
local ROLL_SIGN  =  1     -- horizon rotation direction
local SLIP_SIGN  = -1
local FPM_X_SIGN = -1
local HDG_FROM_SENSOR_CCW = false
                                   -- true showed 080 when flying 280

dofile(LockOn_Options.script_path .. "command_defs.lua")
local dev = GetSelf()
local DT  = 0.02
make_default_activity(DT)

local CMD_HUD, CMD_HUD_CP = device_commands.Button_1, device_commands.Button_2
local CMD_BRT_UP, CMD_BRT_DN = device_commands.Button_3, device_commands.Button_4
local CMD_BRT_KNOB, CMD_BRT_KNOB_CP = device_commands.Button_5, device_commands.Button_6
for _i, c in ipairs({CMD_HUD, CMD_HUD_CP, CMD_BRT_UP, CMD_BRT_DN, CMD_BRT_KNOB, CMD_BRT_KNOB_CP}) do dev:listen_command(c) end
local hud_knob, hud_cp_knob, hud_started = 0, 0, false
local BRT_DAY, BRT_NIGHT = 0.85, 0.35
local trim, trim_cp, brt_dir = {day = 1.0, night = 1.0}, {day = 1.0, night = 1.0}, 0
function SetCommand(command, value)
	if command == CMD_HUD then hud_knob = value
	elseif command == CMD_HUD_CP then hud_cp_knob = value
	elseif command == CMD_BRT_KNOB or command == CMD_BRT_KNOB_CP then
		local t = (command == CMD_BRT_KNOB) and trim or trim_cp
		local v = 0.4 + 1.2 * (1 - math.max(0, math.min(1, value)))    -- argument 1 = dim, 0 = bright
		t.day, t.night = v, v
	elseif command == CMD_BRT_UP or command == CMD_BRT_DN then
		brt_dir = (value > 0.5) and ((command == CMD_BRT_UP) and 1 or -1) or 0
	end
end
local function daylight()
	local t = 0
	if get_absolute_model_time then local ok, v = pcall(get_absolute_model_time); if ok and v then t = v end end
	local lon = 0
	local okc, x, _y, z = pcall(function() return get_base_data().getSelfCoordinates() end)
	if okc and x and lo_to_geo_coords then
		local ok, g = pcall(lo_to_geo_coords, x, z)
		if ok and type(g) == "table" then lon = g.lon or g[2] or 0 end
	end
	local solar_h = ((t / 3600) + lon / 15) % 24
	return solar_h > 6.5 and solar_h < 18.5
end
local function hud_brightness(knob, trim)
	local pos = math.floor(knob * 3 + 0.5)         -- 0 OFF 1 NIGHT 2 AUTO 3 DAY
	local mode = (pos == 1) and "night" or ((pos == 2) and (daylight() and "day" or "night") or "day")
	local rate = (pos == 2) and 0.2 or 0.4          -- per s; limited in AUTO
	trim[mode] = math.max(0.4, math.min(1.6, trim[mode] + brt_dir * rate * DT))
	local b = ((mode == "night") and BRT_NIGHT or BRT_DAY) * trim[mode]
	return math.max(0.1, math.min(1, b))
end

local S = get_base_data()

local P = {}
local function out(name, v)
	P[name] = P[name] or get_param_handle(name)
	P[name]:set(v)
end
local function get(fn, default)                -- call a sensor getter if this DCS has it
	local f = S[fn]
	if f then
		local ok, v = pcall(f)
		if ok and v then return v end
	end
	return default
end

local p_ac = get_param_handle("LEFT_AC_BUS")   -- pilot HUD: left AC buses (1 / 2 GEN BUS)
local p_irs_on  = get_param_handle("IRS_ACTIVE")
local p_att_ok  = get_param_handle("IRS_ATT_OK")
local p_hdg_ok  = get_param_handle("IRS_HDG_OK")
local p_no_taxi = get_param_handle("IRS_NO_TAXI")
local P_HDGSEL = get_param_handle("HDG_SEL")
local AP_MODES = {"SPD_MODE", "SPD_ARM", "VERT_MODE", "VERT_ARM", "LAT_MODE", "LAT_ARM"}
local P_AP = {}
for _, m in ipairs(AP_MODES) do P_AP[m] = get_param_handle("AP_" .. m) end
local R2D  = 180 / math.pi
-- flight director / LNAV / VNAV (Systems/mcd_fpl.lua)
local P_FD = {}
for _, n in ipairs({"AFCS_FD_LAT", "AFCS_FD_ROLL", "AFCS_FD_VERT", "AFCS_FD_FPA", "FMS_DTK", "FMS_XTK",
                    "FMS_XTK_OK", "FMS_VDEV", "FMS_VDEV_OK", "FMS_VNAV_MODE", "SKE_GUIDE", "AFCS_SPD_TGT",
                    "AFCS_FMA_PR", "AFCS_APPR", "ILS_OK", "ILS_LOC_DEV", "ILS_GS_OK", "ILS_GS_DEV", "AFCS_NAV_L",
                    "AFCS_FD_L", "AFCS_FD_R", "TCAS_GUIDE"}) do
	P_FD[n] = get_param_handle(n)
end
local function fd(n) return tonumber(P_FD[n]:get()) or 0 end
local P_NS = {}
local function ns(n)
	P_NS[n] = P_NS[n] or get_param_handle(n)
	return tonumber(P_NS[n]:get()) or 0
end
local NS_SLOT = {[5] = 1, [6] = 2, [1] = 3, [2] = 3}       -- NAV SELECT position -> NAVC slot
local function ncl(v, lo, hi) return v < lo and lo or (v > hi and hi or v) end
local function nav_src()
	local sel = math.floor(fd("AFCS_NAV_L") + 0.5)
	if sel == 5 and fd("ILS_OK") > 0.5 then
		return 4, ns("ILS_CRS"), true, ncl(-fd("ILS_LOC_DEV") / 1.25, -2.2, 2.2), ns("ILS_DIST")
	end
	local slot = NS_SLOT[sel]
	if slot then
		local p = "NAVC_" .. slot .. "_"
		local ok, d = ns(p .. "OK") > 0.5, ns(p .. "DIST")
		local deg = math.deg(math.atan2(ns(p .. "XTK"), math.max(d, 0.1)))
		local tm = ns("CNC_TAC_MODE")
		local dme = (slot == 1 and ns("EMCON_DME1") < 0.5) or (slot == 2 and ns("EMCON_DME2") < 0.5)
		            or (slot == 3 and (tm == 2 or tm == 4))
		return slot, ns(p .. "CRS"), ok, ncl(-deg / 5, -2.2, 2.2), d, dme
	end
	if sel == 3 then return 5, 0, false, 0, 0 end
	return 0, fd("FMS_DTK"), fd("FMS_XTK_OK") > 0.5, ncl(-fd("FMS_XTK") / 1.0, -2.2, 2.2), nil
end
local P_MINS = get_param_handle("APP_MINS_FT")
local p_wow = get_param_handle("WOW")
local p_gload = get_param_handle("G_LOAD")
local p_act_dist, p_act_on = get_param_handle("MAP_ACT_DIST"), get_param_handle("MAP_ACT_ON")   -- Systems/mfcp.lua
local nd_t = 0
local P_TUNED = get_param_handle("NAV_TUNED")      -- Systems/mcd_fpl.lua
local function clamp(v, lo, hi) return v < lo and lo or (v > hi and hi or v) end
local HUD_WIN_X, HUD_WIN_Y = 8, 8
local PFD_WIN_X, PFD_WIN_Y = 16, 15
local AOA0 = -2
local P_SPD, vsho = {}, nil
local mins_below, mins_t = false, 0
local PX = {gs_prev = nil, acc_f = 0, slow_along = nil, slow_t = 0}
function PX.hud_msg(out, t)
	PX.mh = PX.mh or {}
	local function n(p)
		PX.mh[p] = PX.mh[p] or get_param_handle(p)
		return tonumber(PX.mh[p]:get()) or 0
	end
	local warn = math.floor(n("PFD_WARN") + 0.5)          -- 1 ALS 2 TERRAIN 3 WINDSHEAR 4 EOCS
	local code, flash = 0, true
	if warn >= 1 and warn <= 3 then code = warn
	elseif n("TCAS_RA_ON") > 0.5 and n("TCAS_GUIDE") < 0.5 then code = 4   -- gone once TCAS guidance is selected
	elseif warn == 4 then code = 5
	else
		flash = false
		local ad, mins = math.floor(n("PFD_AD_MSG") + 0.5), math.floor(n("PFD_MINS_ANN") + 0.5)
		if n("HUD_NO_TAXI") > 0.5 then code = 6
		elseif ad >= 1 and ad <= 4 then code = 6 + ad
		elseif mins >= 1 and mins <= 3 then code = 10 + mins end
	end
	out("HUD_MSG", code)
	out("HUD_MSG_VIS", (not flash or math.floor(t * 4) % 2 == 0) and 1 or 0)
end
PX.href_h = get_param_handle("MFCP_1_HDGREF")
PX.hdgref_h = get_param_handle("PFD_HDG_REF")
function PX.ref_off(mag)
	local ref = math.floor((tonumber(PX.href_h:get()) or 0) + 0.5)
	if ref < 0 or ref > 2 then ref = 0 end
	PX.hdgref_h:set(ref)
	PX.mv_h = PX.mv_h or get_param_handle("MAGVAR_MAN")
	local man = (tonumber(PX.mv_h:get()) or 0) > 0.5
	if ref == 0 and not man then return 0 end
	local B = get_base_data and get_base_data()
	local okh, th = pcall(function() return B.getHeading() end)
	if not okh or not th then return 0 end
	local tru = ((2 * math.pi - th) * 180 / math.pi) % 360        -- getHeading() counts counter-clockwise
	if ref == 0 then
		local mv = tonumber(get_param_handle("MAGVAR_DEG"):get()) or 0
		return ((tru - mv - mag + 540) % 360) - 180
	end
	local off = ((tru - mag + 540) % 360) - 180
	if ref == 2 and lo_to_geo_coords then
		local okc, x, _y, z = pcall(function() return B.getSelfCoordinates() end)
		if okc and x then
			local ok, g = pcall(lo_to_geo_coords, x, z)
			if ok and type(g) == "table" then
				local lat, lon = g.lat or g[1] or 0, g.lon or g[2] or 0
				off = off + ((lat >= 0) and -lon or lon)
			end
		end
	end
	return off
end
local hdgsel_prev, hdgsel_t = nil, 0
local BACKSIDE_KT = 140
local clock, ias_prev, ias_acc = 0, nil, 0
local SPD_STEP, ALT_STEP, HDG_STEP = 50, 500, 10   -- label spacing on each tape

local function tape(prefix, value, step, kmin, kmax)
	local base = math.floor(value / step) * step
	out(prefix .. "_FRAC", (value - base) / step)
	for k = kmin, kmax do out(prefix .. "_L" .. k, base + k * step) end
end

-- airdrop (HUD)
local AD_ROLL_SIGN, AD_TRK_ROT_SIGN = 1, 1
local P_AD = {}
local function adp(n) P_AD[n] = P_AD[n] or get_param_handle(n); return tonumber(P_AD[n]:get()) or 0 end
local function hud_project(ox, oy, oz, th, th_s, th_c, pit, rol, px, py, pz)
	local n, u, e = px - ox, py - oy, pz - oz
	local fh = n * th_c + e * th_s                       -- ahead, level
	local rh = -n * th_s + e * th_c                      -- right, level
	local cp, sp = math.cos(pit), math.sin(pit)
	local xb = fh * cp + u * sp                          -- along the boresight
	local zu = -fh * sp + u * cp                         -- up (wings level)
	local cr, sr = math.cos(rol), math.sin(rol)
	local rc = rh * cr - zu * sr
	local uc = rh * sr + zu * cr
	if xb < 1 then return 0, 0, false end
	return math.atan(rc / xb) * R2D, math.atan(uc / xb) * R2D, true
end
local function airdrop(pitch_deg, roll_rad)
	local on = adp("AD_ON") > 0.5
	local stt = adp("AD_STATE")
	local okc, ox, oy, oz = pcall(function() return S.getSelfCoordinates() end)
	if not on or not okc or not ox then
		out("HUD_AD_IP_ON", 0); out("HUD_AD_CARP_ON", 0); out("HUD_AD_TRK_ON", 0); out("HUD_AD_DATA", 0)
		out("HUD_AD_DECK_ON", adp("AFCS_AD") > 0.5 and 1 or 0)
		return
	end
	local ra = (get("getRadarAltitude", 0) or 0)
	local gy = oy - ra                                   -- the ground (flat under the aircraft)
	local th = 2 * math.pi - (get("getHeading", 0) or 0)
	local ts, tc = math.sin(th), math.cos(th)
	local pit, rol = pitch_deg / R2D, roll_rad * AD_ROLL_SIGN
	local function P(x, z) return hud_project(ox, oy, oz, th, ts, tc, pit, rol, x, gy, z) end
	local function lim(a) return math.abs(a) < 25 end
	-- IP: inbound to it
	local ix, iy, iv = P(adp("AD_IP_X"), adp("AD_IP_Z"))
	out("HUD_AD_IP_X", ix); out("HUD_AD_IP_Y", iy)
	out("HUD_AD_IP_ON", (stt == 1 and iv and lim(ix) and lim(iy)) and 1 or 0)
	-- past the IP: CARP, track, data
	local after = (stt >= 2)
	local cxp, czp = adp("AD_CARP_X"), adp("AD_CARP_Z")
	local cx, cy, cv = P(cxp, czp)
	out("HUD_AD_CARP_X", cx); out("HUD_AD_CARP_Y", cy)
	out("HUD_AD_CARP_ON", (after and cv and lim(cx) and lim(cy)) and 1 or 0)
	local dx, dz = adp("AD_DIR_X"), adp("AD_DIR_Z")
	local fx, fy, fv = P(cxp + dx * 60000, czp + dz * 60000)                 -- far: on the horizon
	local s = (ox - cxp) * dx + (oz - czp) * dz                                -- along the track
	local nx, ny, nv = P(cxp + dx * (s + 400), czp + dz * (s + 400))           -- base: just ahead
	out("HUD_AD_TRK_X", fx); out("HUD_AD_TRK_Y", fy)
	local tx, ty = nx, ny
	if cv and (fy - cy) > 0.5 then tx, ty = cx, cy end
	out("HUD_AD_TRK_ROT", math.atan2(ty - fy, tx - fx) * AD_TRK_ROT_SIGN)
	out("HUD_AD_TRK_ON", (after and fv and (nv or cv) and lim(fx) and lim(fy)) and 1 or 0)
	out("HUD_AD_DATA", after and 1 or 0)
	out("HUD_AD_TGO", adp("AD_TGO"))
	out("HUD_AD_DECK_ON", adp("AFCS_AD") > 0.5 and 1 or 0)
end

function update()
	if not hud_started then
		hud_started = true
		pcall(function() dev:performClickableAction(device_commands.Button_5, 0.5, false) end)
		pcall(function() dev:performClickableAction(device_commands.Button_6, 0.5, false) end)
		local birth = LockOn_Options.init_conditions and LockOn_Options.init_conditions.birth_place
		if birth ~= "GROUND_COLD" then
			pcall(function() dev:performClickableAction(CMD_HUD, 1, false) end)
			pcall(function() dev:performClickableAction(CMD_HUD_CP, 1, false) end)
		end
	end
	out("HUD_POWER", (p_ac:get() > 0.5 and hud_knob > 0.15) and 1 or 0)
	out("HUD_BRT", hud_brightness(hud_knob, trim))
	out("HUD_CP_POWER", (p_ac:get() > 0.5 and hud_cp_knob > 0.15) and 1 or 0)
	out("HUD_CP_BRT", hud_brightness(hud_cp_knob, trim_cp))
	out("HUD_KNOB", hud_knob); out("HUD_CP_KNOB", hud_cp_knob)
	local irs = p_irs_on:get() > 0.5
	out("HUD_ATT_OK", (not irs or p_att_ok:get() > 0.5) and 1 or 0)
	out("HUD_HDG_OK", (not irs or p_hdg_ok:get() > 0.5) and 1 or 0)
	out("HUD_NO_TAXI", (irs and p_no_taxi:get() > 0.5) and 1 or 0)

	local pitch = get("getPitch", 0) * R2D
	local roll  = get("getRoll", 0)
	local hdg   = (get("getMagneticHeading", nil) or get("getHeading", 0)) * R2D
	if HDG_FROM_SENSOR_CCW then hdg = 360 - hdg end
	hdg = hdg % 360
	local ias   = get("getIndicatedAirSpeed", 0) * 1.943844        -- m/s -> kt
	local alt   = get("getBarometricAltitude", 0) * 3.280840       -- m -> ft
	local vs    = get("getVerticalVelocity", 0) * 196.8504         -- m/s -> ft/min
	local mach  = get("getMachNumber", 0)
	local aoa   = get("getAngleOfAttack", 0) * R2D
	local slip  = get("getAngleOfSlide", 0) * R2D

	out("HUD_PITCH", pitch)
	out("HUD_ROLL", roll * ROLL_SIGN)
	out("PFD_SLIP", clamp(slip / 5, -1, 1) * SLIP_SIGN)
	local fpv_on = ias >= 60
	local fx, fy = 0, 0
	if ias > 40 then fx, fy = slip * FPM_X_SIGN, -aoa end
	clock = clock + DT
	local function park(pfx, xl, yl)
		local px, py = clamp(fx, -xl, xl), clamp(fy, -yl, yl)
		local n = ((px ~= fx) and 1 or 0) + ((py ~= fy) and 1 or 0)
		local vis = fpv_on and (n == 0 or math.floor(clock * 2 * n * 2) % 2 == 0)
		return px, py, vis
	end
	local hx, hy, hvis = park("HUD", HUD_WIN_X, HUD_WIN_Y)
	out("HUD_FPM_X", hx); out("HUD_FPM_Y", hy); out("HUD_FPM_VIS", hvis and 1 or 0)
	out("HUD_FPV_ON", fpv_on and 1 or 0)
	local px, py, pvis = park("PFD", PFD_WIN_X, PFD_WIN_Y)
	out("PFD_FPV_X", px); out("PFD_FPV_Y", py); out("PFD_FPV_VIS", pvis and 1 or 0)

	do
		local mins = tonumber(P_MINS:get()) or -1
		local below = mins >= 0 and ias >= 60 and alt <= mins
		out("PFD_MINS_STATE", (mins < 0) and 0 or (below and 2 or 1))
		if below and not mins_below then mins_t = 10 end
		mins_below = below
		mins_t = math.max(0, mins_t - DT)
		out("PFD_MINS_ANN", mins_t > 0 and 1 or 0)
		local baro = (tonumber(get_param_handle("AFCS_RABA_L"):get()) or 0) < 0.5
		out("PFD_AREF_ON", (mins >= 0 and baro) and 1 or 0)
		out("PFD_AREF_FT", clamp(mins - alt, -3000, 3000)); out("PFD_AREF_LTR", 2)
	end
	do
		do
			local along
			if adp("AD_SLOW_ON") > 0.5 then
				local okc, ox, _oy, oz = pcall(function() return S.getSelfCoordinates() end)
				if okc and ox then
					local dx, dz = ox - adp("AD_SLOW_X"), oz - adp("AD_SLOW_Z")
					local ux, uz = adp("AD_SLOW_DX"), adp("AD_SLOW_DZ")
					local a, l = dx * ux + dz * uz, math.abs(-dx * uz + dz * ux)
					if l < 5556 then along = a end
				end
			end
			if along and PX.slow_along and PX.slow_along < 0 and along >= 0 then PX.slow_t = 10 end
			PX.slow_along = along
			PX.slow_t = math.max(0, PX.slow_t - DT)
		end
		local msg, ttg = 0, 0
		if adp("AD_GREEN") > 0.5 then msg = 3
		elseif adp("AD_RED") > 0.5 then msg = 4
		elseif adp("AD_ON") > 0.5 and math.floor(adp("AD_STATE") + 0.5) == 2 then
			ttg = adp("AD_TGO")
			if ttg > 0 and ttg <= 60 then msg = 2 end
		end
		if msg == 0 and PX.slow_t > 0 then msg = 1 end
		out("PFD_AD_MSG", msg); out("PFD_AD_TTG", math.ceil(ttg))
		local spcl = 0
		if adp("TCAS_RA_ON") > 0.5 then
			spcl = ({[1] = 2, [2] = 3, [3] = 4})[math.floor(adp("TCAS_RA_TXT") + 0.5)] or 0
		elseif adp("TAWS_OBST") > 10.5 then spcl = math.floor(adp("TAWS_OBST") + 0.5)   -- 11 OBST AHEAD 12 LEFT 13 RIGHT
		elseif adp("TAWS_CAUT") > 0.5 then spcl = 14      -- TER AHEAD (Systems/cockpit_sounds.lua)
		elseif adp("TCAS_TA") > 0.5 then spcl = 1 end
		out("PFD_SPCL", spcl)
		PX.hud_msg(out, clock)
	end
	out("HUD_IAS", ias)
	out("HUD_ALT", alt)
	local raba = (tonumber(get_param_handle("AFCS_RABA_L"):get()) or 0) > 0.5
	local ra_ft = (get("getRadarAltitude", 0) or 0) * 3.280840
	local alt_hud = raba and ra_ft or alt
	out("HUD_ALT_PRI", alt_hud); out("HUD_RABA", raba and 1 or 0)
	local dclt = tonumber(get_param_handle("AFCS_DCLT_L"):get()) or 0
	out("HUD_DCLT", dclt); out("HUD_TAPES_ON", (dclt < 0.5) and 1 or 0)
	out("HUD_GFPV", tonumber(get_param_handle("AFCS_CAGE_L"):get()) or 0)
	do
		local raba_r = (tonumber(get_param_handle("AFCS_RABA_R"):get()) or 0) > 0.5
		out("HUD_CP_ALT_PRI", raba_r and ra_ft or alt); out("HUD_CP_RABA", raba_r and 1 or 0)
		local dclt_r = tonumber(get_param_handle("AFCS_DCLT_R"):get()) or 0
		out("HUD_CP_DCLT", dclt_r); out("HUD_CP_TAPES_ON", (dclt_r < 0.5) and 1 or 0)
		out("HUD_CP_GFPV", tonumber(get_param_handle("AFCS_CAGE_R"):get()) or 0)
	end
	out("HUD_VS", math.floor(vs / 10 + 0.5) * 10)
	out("HUD_MACH100", mach * 100)
	out("HUD_MACH1000", math.floor(mach * 1000 + 0.5))
	local g = tonumber(p_gload:get()) or 1
	out("PFD_G", g)
	local g_show = (p_wow:get() < 0.5) and (g >= 1.4 or g <= 0.8)
	out("PFD_G_ST", g_show and ((g > 2.25 or g < -1.0) and 2 or 1) or 0)    -- 0 hidden, 1 green, 2 yellow
	do
		local function pv(n) P_SPD[n] = P_SPD[n] or get_param_handle(n); return tonumber(P_SPD[n]:get()) or 0 end
		local wow = pv("WOW") > 0.5
		-- stick shaker
		local a_st = pv("STALL_AOA_DEG")
		local shk_on = (not wow) and ias > 60 and a_st > 1
		if shk_on then
			local r = math.max(0.05, (aoa - AOA0) / (a_st - AOA0))
			local v = 1.1 * ias * math.sqrt(math.min(r, 4))
			vsho = vsho and (vsho + (v - vsho) * math.min(1, DT * 1.5)) or v
			out("PFD_SHK_KT", clamp(vsho - ias, -150, 150))
		else vsho = nil end
		out("PFD_SHK_ON", shk_on and 1 or 0)
		-- maximum allowable airspeed
		local mok = mach > 0.2 and ias > 60
		local function mlim(lim) return mok and (ias * lim / mach) or 9999 end
		local vmax = math.min(350, mlim(0.825))
		local det = pv("FLAP_DETENT")
		local flaps = pv("FLAPS_POS") > 0.02
		if flaps or det >= 2 then
			local lim = ({[2] = 250, [3] = 190, [4] = 175})[math.floor(det + 0.5)] or 250
			vmax = math.min(vmax, lim, mlim(0.62))
		end
		if pv("SLATS_POS") > 0.02 then vmax = math.min(vmax, 280, mlim(0.62)) end
		if pv("GEAR_POS") > 0.02 then vmax = math.min(vmax, 250) end          -- VLE (cockpit_sounds.lua)
		out("AFCS_VMAX", vmax); out("AFCS_VMIN", (shk_on and vsho) or 0)
		out("PFD_VMAX_KT", clamp(vmax - ias, -150, 150))
		out("PFD_VMAX_ST", (ias >= vmax) and 2 or 1)
		out("PFD_IAS_RED", (ias >= vmax) and 1 or 0)
		-- bugs
		local vr = pv("TOLD_VROT")
		out("PFD_BUG_R_ON", (wow and vr > 40) and 1 or 0)
		out("PFD_BUG_R_KT", clamp(vr - ias, -150, 150))
		local vapp = (det >= 3.5) and pv("TOLD_LF_VREF") or pv("TOLD_L34_VREF")
		out("PFD_BUG_A_ON", ((not wow) and det >= 2.5 and vapp > 40) and 1 or 0)
		out("PFD_BUG_A_KT", clamp(vapp - ias, -150, 150))
		local slats = pv("SLATS_POS") > 0.02
		local cfg = (det >= 3.5) and 1.0 or ((det >= 2.5) and 1.05 or ((det >= 1.5 and flaps) and 1.12 or (slats and 1.25 or 1.40)))
		local vs_now = (shk_on and vsho) and vsho / 1.1 or nil
		local ext = flaps or slats
		local vf = vs_now and 1.2 * vs_now * 1.25 / cfg or 0
		local vsr = vs_now and 1.2 * vs_now * 1.40 / cfg or 0
		local vm = vs_now and 1.3 * vs_now or 0
		out("PFD_BUG_F_ON", (vs_now and flaps) and 1 or 0); out("PFD_BUG_F_KT", clamp(vf - ias, -150, 150))
		out("PFD_BUG_S_ON", (vs_now and ext) and 1 or 0);   out("PFD_BUG_S_KT", clamp(vsr - ias, -150, 150))
		local m_dup = ext and (math.abs(vm - vf) < 2 or math.abs(vm - vsr) < 2)
		out("PFD_BUG_M_ON", (vs_now and not m_dup) and 1 or 0); out("PFD_BUG_M_KT", clamp(vm - ias, -150, 150))
		local vgo = pv("TOLD_VGO")
		if vr > 40 and vgo > vr then vgo = vr end
		local g_on = wow and vgo > 40 and pv("TOLD_VGO_OK") > 0.5
		out("PFD_BUG_G_ON", g_on and 1 or 0); out("PFD_BUG_G_KT", clamp(vgo - ias, -150, 150))
		if g_on and math.abs(vgo - vr) < 0.5 then out("PFD_BUG_R_ON", 0) end
		local vc = pv("TOLD_VMCO")
		local c_on = pv("AFCS_TOGA") > 0.5 and vc > 40
		out("PFD_BUG_C_ON", c_on and 1 or 0); out("PFD_BUG_C_KT", clamp(vc - ias, -150, 150))
		do
			local list = {}
			local function add(id, on, v) if on and math.abs(v - ias) > 38 then list[#list + 1] = {id, v} end end
			add("G", g_on, vgo)
			add("C", c_on, vc)
			add("R", wow and vr > 40 and not (g_on and math.abs(vgo - vr) < 0.5), vr)
			add("A", (not wow) and det >= 2.5 and vapp > 40, vapp)
			add("F", vs_now and flaps, vf); add("S", vs_now and ext, vsr); add("M", vs_now and not m_dup, vm)
			table.sort(list, function(a, b) return a[2] < b[2] end)
			local row = {}
			for i, b in ipairs(list) do if i <= 3 then row[b[1]] = i; out("PFD_STK_" .. b[1] .. "_KT", b[2]) end end
			for _i, id in ipairs({"G", "R", "C", "F", "S", "A", "M"}) do out("PFD_STK_" .. id, row[id] or 0) end
			local all = {}
			local function add1(id, on, v) if on then all[#all + 1] = {id, v} end end
			add1("G", g_on, vgo); add1("C", c_on, vc)
			add1("R", wow and vr > 40 and not (g_on and math.abs(vgo - vr) < 0.5), vr)
			add1("A", (not wow) and det >= 2.5 and vapp > 40, vapp)
			add1("F", vs_now and flaps, vf); add1("S", vs_now and ext, vsr); add1("M", vs_now and not m_dup, vm)
			table.sort(all, function(a, b) return a[2] < b[2] end)
			local row1 = {}
			for i, b in ipairs(all) do if i <= 5 then row1[b[1]] = i; out("HUD_STK1_" .. b[1] .. "_KT", b[2]) end end
			for _i, id in ipairs({"G", "R", "C", "F", "S", "A", "M"}) do out("HUD_STK1_" .. id, row1[id] or 0) end
		end
	end
	P_SPD.SPD_SEL = P_SPD.SPD_SEL or get_param_handle("SPD_SEL")
	P_SPD.ALT_SEL = P_SPD.ALT_SEL or get_param_handle("ALT_SEL")
	out("PFD_SSEL_KT", (tonumber(P_SPD.SPD_SEL:get()) or 0) - ias)
	out("PFD_ASEL_FT", (tonumber(P_SPD.ALT_SEL:get()) or 0) - alt)
	do
		local hs = tonumber(P_HDGSEL:get()) or 0
		if hdgsel_prev == nil then hdgsel_prev = hs end
		if hs ~= hdgsel_prev then hdgsel_prev, hdgsel_t = hs, 3 end
		hdgsel_t = math.max(0, (hdgsel_t or 0) - DT)
		out("PFD_HDGSEL_CHG", hdgsel_t > 0 and 1 or 0)
	end
	local href = PX.ref_off(hdg)                           -- heading reference (above PX)
	local hdg_d = (hdg + href) % 360                       -- the heading as shown
	out("HUD_HDG", hdg_d)

	out("HUD_VS_PTR", math.max(-2.3, math.min(2.3, vs / 1000 * 0.92)))
	local d = ((P_HDGSEL:get() - hdg + 540) % 360) - 180
	out("HUD_HDG_BUG", math.max(-4.4, math.min(4.4, d * 0.18)))
	out("ND_HSEL_F", math.max(-45, math.min(45, d))); out("ND_HSEL_C", math.max(-60, math.min(60, d)))
	do
		local lat, vert = fd("AFCS_FD_LAT") > 0.5, fd("AFCS_FD_VERT") > 0.5
		local roll_deg = roll * R2D * ROLL_SIGN
		local fpa = (ias > 40) and (pitch - aoa) or pitch
		local fd_l, fd_r = fd("AFCS_FD_L") > 0.5, fd("AFCS_FD_R") > 0.5
		local tg = fd("TCAS_GUIDE") > 0.5
		out("HUD_FD_LAT", (lat and fd_l) and 1 or 0); out("HUD_FD_VERT", (vert and (fd_l or tg)) and 1 or 0)
		out("HUD_CP_FD_LAT", (lat and fd_r) and 1 or 0); out("HUD_CP_FD_VERT", (vert and (fd_r or tg)) and 1 or 0)
		out("HUD_FD_ROLL", clamp((fd("AFCS_FD_ROLL") - roll_deg) * 0.12, -3, 3))
		out("HUD_FD_PITCH", clamp(fd("AFCS_FD_FPA") - fpa, -5, 5))
		local acc = (ias - (ias_prev or ias)) / DT
		ias_prev = ias
		ias_acc = ias_acc + (acc - ias_acc) * math.min(1, DT / 1.5)
		local tgt = fd("AFCS_SPD_TGT")
		local won = (lat or vert) and tgt > 60 and ias >= 60
		out("HUD_WORM_ON", (won and fd_l) and 1 or 0); out("HUD_CP_WORM_ON", (won and fd_r) and 1 or 0)
		out("HUD_WORM", won and clamp((ias - tgt) / 20 + ias_acc / 2, -1, 1) or 0)
		out("HUD_WORM_SIDE", (won and ias < BACKSIDE_KT) and 1 or 0)
		out("PFD_FD_LAT", (lat and fd_l) and 1 or 0); out("PFD_FD_VERT", (vert and (fd_l or tg)) and 1 or 0)
		out("PFD_CP_FD_LAT", (lat and fd_r) and 1 or 0); out("PFD_CP_FD_VERT", (vert and (fd_r or tg)) and 1 or 0)
		out("PFD_FD_X", clamp((fd("AFCS_FD_ROLL") - roll_deg) * 0.006, -0.18, 0.18))
		out("PFD_FD_Y", clamp((fd("AFCS_FD_FPA") - fpa) * 0.029, -0.20, 0.20))
		local dtk = ((fd("FMS_DTK") - hdg + 540) % 360) - 180
		out("HUD_DTK_BUG", clamp(dtk * 0.18, -4.4, 4.4))
		out("PFD_DTK_REL", clamp(dtk, -31, 31) / 10)
		local ske = fd("SKE_GUIDE") > 0.5
		out("PFD_LNAV_DEV_ON", (fd("FMS_XTK_OK") > 0.5 and not ske) and 1 or 0)
		local nsrc, _ncrs, nok, ndev = nav_src()
		local gid = (nsrc == 0) and (nok and 1 or 0) or ((nok and nsrc <= 4) and nsrc + 2 or 0)
		out("PFD_GID", ske and 2 or gid)
		out("HUD_API_ON", (ns("AFCS_API") > 0.5 and p_wow:get() < 0.5 and ns("AFCS_TOGA") < 0.5) and 1 or 0)
		out("HUD_FOM_ON", (fd("AFCS_APPR") > 0.5 or ns("AFCS_AD") > 0.5) and 1 or 0)
		-- bank limit arcs: 33.25 deg with the F/D / AP engaged, else 60
		out("PFD_BANKLIM", fd("AFCS_FMA_PR") > 0.5 and 1 or 0)
		out("PFD_LNAV_DEV", clamp(-fd("FMS_XTK") / 1.0, -2.2, 2.2))     -- 1 NM a dot
		out("PFD_VNAV_DEV_ON", (fd("FMS_VDEV_OK") > 0.5 and not ske) and 1 or 0)
		out("PFD_VNAV_DEV", clamp(-fd("FMS_VDEV") / 200, -2.2, 2.2))   -- 200 ft a dot
		if fd("ILS_OK") > 0.5 and (fd("AFCS_APPR") > 0.5 or math.floor(fd("AFCS_NAV_L") + 0.5) == 5) then
			out("PFD_LNAV_DEV_ON", 1); out("PFD_LNAV_DEV", clamp(-fd("ILS_LOC_DEV") / 1.25, -2.2, 2.2))
			local g = fd("ILS_GS_OK") > 0.5
			out("PFD_VNAV_DEV_ON", g and 1 or 0)
			if g then out("PFD_VNAV_DEV", clamp(-fd("ILS_GS_DEV") / 0.35, -2.2, 2.2)) end
		end
		if nsrc >= 1 and nsrc <= 3 and nok and not ske then out("PFD_LNAV_DEV_ON", 1); out("PFD_LNAV_DEV", ndev) end
		out("PFD_VNAV_MODE", vert and fd("FMS_VNAV_MODE") or 0)
	end
	nd_t = nd_t + DT
	if nd_t >= 0.2 then
		nd_t = 0
		local ok, vx, _vy, vz = pcall(function() return S.getSelfVelocity() end)
		if not ok or not vx then vx, vz = 0, 0 end
		local th = 2 * math.pi - (get("getHeading", 0) or 0)                  -- true heading (rad)
		local gs = math.sqrt(vx * vx + vz * vz)                                -- m/s
		local gs_kt = gs * 1.943844
		local trk_ok = gs_kt > 30
		local rel = 0
		if trk_ok then rel = ((math.atan2(vz, vx) - th) * R2D + 540) % 360 - 180 end
		out("ND_TRK_OK", trk_ok and 1 or 0); out("ND_TRK_REL", rel)
		out("ND_DA", math.min(90, math.abs(rel))); out("ND_DA_R", (rel >= 0) and 1 or 0)
		out("ND_GS", gs_kt)
		do
			local a = PX.gs_prev and (gs_kt - PX.gs_prev) / 0.2 or 0
			PX.gs_prev = gs_kt
			PX.acc_f = PX.acc_f + (a - PX.acc_f) * 0.3
			out("PFD_ACCEL_ON", gs_kt > 30 and 1 or 0)
			out("PFD_ACCEL", clamp(PX.acc_f / 4, -1, 1))
			local d = gs_kt - ias
			local mode = fd("AFCS_APPR") > 0.5 or ns("AFCS_AD") > 0.5
			out("PFD_GSREF_ON", (mode and p_wow:get() < 0.5 and math.abs(d) < 38) and 1 or 0)
			out("PFD_GSREF_KT", d)
		end
		do
			local st, tgo = math.floor(ns("AD_STATE") + 0.5), ns("AD_TGO")
			local on = ns("AD_ON") > 0.5 and (((st == 1 or st == 2) and tgo <= 60) or st == 3)
			out("ND_AD_TMR_ON", on and 1 or 0); out("ND_AD_TMR_ACT", on and 1 or 0)
			out("ND_AD_TMR_MIN", math.floor(tgo / 60)); out("ND_AD_TMR_SEC", math.floor(tgo % 60))
			local bcn = ns("TAC_AA_ON") > 0.5 and ns("TAC_AA_DME_OK") > 0.5
			out("ND_BCN_RNG_ON", bcn and 1 or 2); out("ND_BCN_RNG", bcn and math.min(300, ns("TAC_AA_DME")) or 0)
			out("PFD_RA_FAIL", (ns("EMCON_RA1") > 0.5 and ns("EMCON_RA2") > 0.5) and 1 or 0)
		end
		local tas = get("getTrueAirSpeed", 0) or 0
		local wind_ok = p_wow:get() < 0.5 and tas * 1.943844 > 60
		local ch, sh = math.cos(th), math.sin(th)
		local wn, we = vx - tas * ch, vz - tas * sh                           -- wind blowing toward (m/s)
		local ht = (wn * ch + we * sh) * 1.943844                              -- + tailwind
		local xw = (-wn * sh + we * ch) * 1.943844                             -- + blowing to the right
		out("ND_WIND_OK", wind_ok and 1 or 0)
		out("ND_HT", math.min(299, math.abs(ht))); out("ND_HT_TAIL", (ht >= 0) and 1 or 0)
		out("ND_XW", math.min(299, math.abs(xw))); out("ND_XW_R", (xw >= 0) and 1 or 0)
		out("ND_HT_ON", (wind_ok and math.abs(ht) >= 4) and 1 or 0)
		out("ND_XW_ON", (wind_ok and math.abs(xw) >= 4) and 1 or 0)
		local nsrc, ncrs, nok, ndev, ndist, ndme = nav_src()
		local act_on = p_act_on:get() > 0.5
		local ncrs_d = (ncrs + href) % 360
		out("ND_SRC", nsrc); out("ND_DTK", (math.floor(ncrs_d + 0.5) % 360 == 0) and 360 or ncrs_d)
		out("ND_CDI_OK", nok and 1 or 0); out("ND_CDI_DEV", ndev)
		out("ND_CRS_ON", ((nsrc == 0 and act_on) or (nsrc ~= 0 and nok)) and 1 or 0)
		local sdist = ndist or (tonumber(p_act_dist:get()) or 0)
		local sdist_on = (nsrc == 0 and act_on) or (nsrc ~= 0 and nok and (ndme or nsrc > 3))
		out("ND_SRC_DIST", sdist); out("ND_DIST_ON", sdist_on and 1 or 0)
		local dtk_rel = ((ncrs - hdg + 540) % 360) - 180
		out("ND_DTK_REL", dtk_rel)
		out("ND_DTK_F", clamp(dtk_rel, -45, 45)); out("ND_DTK_C", clamp(dtk_rel, -60, 60))
		local okc, ox, _oy, oz = pcall(function() return S.getSelfCoordinates() end)
		local tv = P_TUNED:get()
		local seen = {}
		if okc and ox and type(tv) == "string" then
			for slot, nx, nz in tv:gmatch(";(%d) (%-?%d+) (%-?%d+)") do
				local b = math.atan2(tonumber(nz) - oz, tonumber(nx) - ox)
				out("ND_BRG" .. slot .. "_REL", ((b - th) * R2D + 540) % 360 - 180)
				seen[tonumber(slot)] = true
			end
		end
		for k = 1, 3 do out("ND_BRG" .. k .. "_ON", seen[k] and 1 or 0) end
		local bslot = ({[1] = 1, [2] = 2, [3] = 3, [4] = 1})[nsrc]
		local sel, brel
		if nsrc == 0 then sel = seen[1] and 1 or (seen[2] and 2 or (seen[3] and 3 or nil))
		elseif bslot and seen[bslot] then sel = bslot end
		if sel then brel = ns("ND_BRG" .. sel .. "_REL")
		elseif nsrc == 3 and ns("TAC_AA_ON") > 0.5 and ns("TAC_AA_BRG_OK") > 0.5 then
			brel = ((ns("TAC_AA_BRG") - hdg + 540) % 360) - 180
		end
		out("ND_BRGS_ON", brel and 1 or 0)
		if brel then out("ND_BRGS_REL", brel) end
		local tf = 0
		if nsrc >= 1 and nsrc <= 3 and nok and sel then
			tf = (math.abs(((hdg + brel - ncrs + 540) % 360) - 180) < 90) and 1 or 2
		end
		out("ND_TOFROM", tf)
		out("ND_CRSBOX_ON", (nsrc >= 1 and nsrc <= 4) and 1 or 0)
		local first = math.ceil((hdg_d - 60) / 30) * 30
		for i = 1, 5 do
			local d = first + 30 * (i - 1)
			local rel = d - hdg_d
			local L = "ND_L" .. i .. "_"
			out(L .. "V", math.floor((d % 360) / 10 + 0.5))
			out(L .. "S", math.sin(rel / R2D)); out(L .. "C", math.cos(rel / R2D))
			out(L .. "REL", rel)
		end
		local dist = sdist
		local ete_on = nsrc == 0 and sdist_on and gs_kt > 30
		local mins = ete_on and dist / gs_kt * 60 or 0
		if nsrc == 0 and ns("AD_STATE") == 3 then ete_on = true; mins = ns("AD_TGO") / 60 end
		out("ND_ETE_YEL", (ete_on and mins < 2) and 1 or 0)          -- yellow inside 2 minutes
		local lat = ns("AP_LAT_MODE")
		out("ND_SRC_ENG", (lat == ({[0] = 3, [1] = 6, [2] = 7, [3] = 8, [4] = 4})[nsrc]) and 1 or 0)
		out("ND_ETE_ON", (ete_on and mins < 20 * 60) and 1 or 0)
		out("ND_ETE_H", math.floor(mins / 60)); out("ND_ETE_M", math.floor(mins % 60))
		out("ND_ETE_LT1", (mins < 1) and 1 or 0); out("ND_ETE_S", math.floor(mins * 60))   -- under 1 min: 0M<ss>
	end

	airdrop(pitch, roll)

	-- flight mode annunciators (Systems/afcscp.lua AP_*)
	for _, m in ipairs(AP_MODES) do out("HUD_" .. m, P_AP[m]:get()) end

	tape("HUD_SPD", ias, SPD_STEP, -3, 3)
	tape("HUD_ALT", alt_hud, ALT_STEP, -3, 3)
	local base = math.floor(hdg_d / HDG_STEP)
	out("HUD_HDG_FRAC", hdg_d / HDG_STEP - base)
	for k = -4, 4 do
		local v = (base + k) % 36
		if v == 0 then v = 36 end
		out("HUD_HDG_L" .. k, v)
	end
end

need_to_be_closed = false
