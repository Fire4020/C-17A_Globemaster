local SPD_LIST  = {"SPD HOLD", "MACH HOLD", "SPD NAV", "EPR", "THR CLB", "THR IDLE", "TOGA"}
local VERT_LIST = {"ALT HOLD", "ALT CAP", "VERT SPD", "VNAV", "GS", "SPD", "ALT SEL", "TOGA"}
local LAT_LIST  = {"ROLL", "HDG HOLD", "LNAV", "LOC", "TOGA", "VOR 1", "VOR 2", "TACAN"}
local function idx(list, name) for i, v in ipairs(list) do if v == name then return i end end return 0 end

dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.script_path .. "command_defs.lua")

local dev = GetSelf()
local DT  = 0.05
make_default_activity(DT)
local crew = dofile(LockOn_Options.script_path .. "Systems/crew_share.lua")

local CMD = {}
for n = 1, 39 do
	local c = device_commands["Button_" .. n]
	CMD[c] = n
	dev:listen_command(c)
end

local P = {}
local function out(name, v)
	P[name] = P[name] or get_param_handle(name)
	P[name]:set(v)
end
local function pnum(name)
	P[name] = P[name] or get_param_handle(name)
	return tonumber(P[name]:get()) or 0
end
local function sensor(fn, default)
	local S = get_base_data and get_base_data()
	if not S or not S[fn] then return default end
	local ok, a, b, c = pcall(S[fn])
	if not ok or a == nil then ok, a, b, c = pcall(S[fn], S) end
	if ok and a ~= nil then return a, b, c end
	return default
end

local NAV_POS = 6
local R2D = 180 / math.pi
local BANK_LIM = 25
local S = {
	spd = 200, mach = 0.70, is_mach = false, thr = true,
	hdg = 360, alt = 3500, path = 3.0, vs = 0,
	nav_l = 4, nav_r = 4, ap = 0, ats = 0,          -- NAV SELECT: MSN
}
local TOG = {[2] = "CAGE_L", [4] = "RABA_L", [6] = "AD", [8] = "CAGE_R", [9] = "RABA_R", [39] = "API"}
local B = {DCLT_L = 0, DCLT_R = 0, TURB = 0, APPR = 0, FD_L = 1, FD_R = 1}
local fd_pending, fd_click_t = false, 0
for _n, name in pairs(TOG) do B[name] = 0 end

-- the AFCS
local A = {
	ap = false, ats = false,
	lat = "", lat_arm = "", vert = "", vert_arm = "", spd = "",
	bank_hold = 0, alt_tgt = 0, cap_lim = 1500, spd_vs = 0,
	ap_warn = false, ats_warn = false, aural = 0,
	bank_cmd = 0, vs_cmd = 0,
}

local AL = {armed = false, state = nil, tone = 0, knob_t = -10}

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
local function wrap180(a) return ((a + 540) % 360) - 180 end
local function wrap360(h)
	h = math.floor(h + 0.5) % 360
	return (h == 0) and 360 or h
end

-- the aircraft (each update)
local F = {}                         -- flight data
local ias_prev, acc = nil, 0
local function read_flight(trend)
	F.ias  = (sensor("getIndicatedAirSpeed", 0) or 0) * 1.943844
	F.mach = sensor("getMachNumber", 0) or 0
	F.alt  = (sensor("getBarometricAltitude", 0) or 0) * 3.280840
	F.vs   = (sensor("getVerticalVelocity", 0) or 0) * 196.8504
	F.ra   = (sensor("getRadarAltitude", 0) or 0) * 3.280840
	F.bank = (sensor("getRoll", 0) or 0) * R2D
	local hm = sensor("getMagneticHeading", nil)
	local ht = sensor("getHeading", 0) or 0
	ht = (360 - ht * R2D) % 360                       -- getHeading counts counter-clockwise
	F.hdg = hm and (hm * R2D) % 360 or ht
	local mv = wrap180(F.hdg - ht)                    -- magnetic - true
	local vx, _vy, vz = sensor("getSelfVelocity", nil)
	if type(vx) == "table" then vx, vz = vx.x or vx[1], vx.z or vx[3] end
	vx, vz = vx or 0, vz or 0
	F.gs = math.sqrt(vx * vx + vz * vz) * 1.943844
	F.trk = (F.gs > 30) and ((math.atan2(vz, vx) * R2D + mv + 360) % 360) or F.hdg
	F.wow = pnum("WOW") > 0.5
	F.air = not F.wow and F.ias > 60
	if trend then
		if ias_prev then acc = acc + ((F.ias - ias_prev) / DT - acc) * math.min(1, DT / 1.5) end
		ias_prev = F.ias
	end
	F.acc = acc
end

-- helpers
local function alert(which)
	if which == "ap" then A.ap_warn = true else A.ats_warn = true end
	A.aural = A.aural + 1
end
local drop_switch, dropping = false, false           -- AP switch
local drop_ats, ats_switch_to = false, nil           -- ATS switch: the same
local switch_to = nil
local function ap_off(warn)
	if not A.ap then return end
	A.ap = false
	if warn ~= false then alert("ap") end
	if S.ap == 1 then drop_switch = true end
end
local function base_spd()
	if A.spd_sel == "SPD NAV" or A.spd_sel == "EPR" then return A.spd_sel end
	return S.is_mach and "MACH HOLD" or "SPD HOLD"
end
local function ats_off(warn)
	if not A.ats then return end
	A.ats = false
	if A.spd == "THR CLB" or A.spd == "THR IDLE" then A.spd = base_spd() end
	if warn ~= false then alert("ats") end
	if S.ats == 1 then drop_ats = true end              -- the ATS switch springs back to OFF
end
local function sync_vs()                             -- the VERT SPD wheel to the present rate
	S.vs = clamp(math.floor(F.vs / 100 + 0.5) * 100, -6000, 6000)
end
local function spd_limits()
	local vmax = pnum("AFCS_VMAX")
	if vmax < 60 then vmax = 350 end
	return pnum("AFCS_VMIN"), vmax
end
local function protect(tgt)
	local vmin, vmax = spd_limits()
	tgt = math.min(tgt, vmax - 5)
	if vmin > 60 then tgt = math.max(tgt, vmin + 5) end
	return tgt
end
local function speed_target_raw()
	if A.spd == "TOGA" then return A.toga_spd or F.ias end
	local nav = A.spd == "SPD NAV" or ((A.spd == "THR CLB" or A.spd == "THR IDLE") and A.spd_sel == "SPD NAV")
	if nav and pnum("FMS_SPD_TGT") > 60 then return pnum("FMS_SPD_TGT") end
	if S.is_mach then
		if F.mach > 0.1 then return F.ias * S.mach / F.mach end
		return F.ias
	end
	return S.spd
end
local function speed_target() return protect(speed_target_raw()) end
-- the pitch / roll modes when the F/D or AP comes on with none
local function default_modes()
	if A.lat == "" then
		A.lat = "ROLL"; A.bank_hold = (math.abs(F.bank) < 6) and 0 or clamp(F.bank, -30, 30)
	end
	if A.vert == "" then
		if math.abs(F.vs) < 300 then A.vert = "ALT HOLD"; A.alt_tgt = F.alt
		else A.vert = "VERT SPD"; sync_vs() end
	end
end
local function lnav_ok() return pnum("FMS_XTK_OK") > 0.5 and F.air end
local CRS_SLOT = {["VOR 1"] = 1, ["VOR 2"] = 2, ["TACAN"] = 3}
local function navc(mode, key) return pnum("NAVC_" .. CRS_SLOT[mode] .. "_" .. key) end
local function navc_ok(mode) return CRS_SLOT[mode] ~= nil and navc(mode, "OK") > 0.5 and F.air end
local function tac_aa()
	if pnum("TAC_AA_ON") > 0.5 and pnum("TAC_AA_BRG_OK") > 0.5 and F.air then return pnum("TAC_AA_BRG") end
	return nil
end
local function nav_source()
	local n = S.nav_l
	if n == 4 then return "LNAV" end
	if n == 5 then return (pnum("ILS_OK") > 0.5) and "LOC" or "VOR 1" end
	if n == 6 then return "VOR 2" end
	if n == 1 or n == 2 then return "TACAN" end
	return nil                                             -- SKE: not modelled
end
local function vnav_ok() return pnum("FMS_VDEV_OK") > 0.5 and F.air end
local function ils_ok() return pnum("ILS_OK") > 0.5 end

-- TOGA
local fd_turn_on = false                             -- the F/D to come on (next update)
local function toga_engage()
	A.toga_pending = false
	B.APPR = 0
	A.lat, A.lat_arm, A.vert, A.vert_arm = "TOGA", "", "TOGA", ""
	A.toga_trk = F.trk
	A.toga_spd = clamp(F.ias, 120, 250)
	A.spd_vs = math.max(F.vs, 1000)
	if A.ats then A.spd = "TOGA" end
	A.toga_gnd = false
end
local function toga_air()
	if A.ap or pnum("FD_ON") > 0.5 then toga_engage()
	elseif not A.toga_pending then fd_turn_on = true; A.toga_pending = true end
end
local function toga()
	if F.air then toga_air()
	else A.toga_gnd = not A.toga_gnd end
end

-- buttons
local function press(n)
	local guide = A.ap or pnum("FD_ON") > 0.5
	if TOG[n] then                                           -- CAGE / RA/BA / A/D: on / off
		B[TOG[n]] = 1 - B[TOG[n]]
	elseif n == 1 or n == 7 then                                 -- F/D: this side's director display
		local k = (n == 1) and "FD_L" or "FD_R"
		B[k] = 1 - B[k]
		fd_pending = true
	elseif n == 5 then B.DCLT_L = (B.DCLT_L + 1) % 3
	elseif n == 10 then B.DCLT_R = (B.DCLT_R + 1) % 3
	elseif n == 18 then B.TURB = 1 - B.TURB
	elseif n == 20 then A.ap_warn, A.ats_warn = false, false; AL.armed = false   -- ALERT RESET
	elseif n == 21 then                                      -- MACH/IAS: same speed, other units
		if F.ias > 60 and F.mach > 0.1 then
			if S.is_mach then S.spd = clamp(math.floor(S.mach * F.ias / F.mach + 0.5), 100, 450)
			else S.mach = clamp(math.floor(S.spd * F.mach / F.ias * 100 + 0.5) / 100, 0.20, 0.90) end
		end
		S.is_mach = not S.is_mach
		if A.spd == "SPD HOLD" or A.spd == "MACH HOLD" then A.spd = S.is_mach and "MACH HOLD" or "SPD HOLD" end
	elseif n == 22 then S.thr = not S.thr                    -- THR/PITCH
	elseif n == 11 or n == 12 or n == 13 then                -- EPR / SPD HOLD / SPD NAV: the speed mode
		A.spd_sel = (n == 11) and "EPR" or ((n == 13) and "SPD NAV" or "HOLD")
		A.spd = base_spd()
		if n == 12 and not S.thr and guide and F.air and math.abs(S.alt - F.alt) > 250 then
			default_modes()
			A.vert = "SPD"; A.spd_vs = F.vs; A.vert_arm = "ALT SEL"
		end
	elseif n == 3 then                                       -- APPR
		B.APPR = 1 - B.APPR
		if B.APPR == 1 and guide then
			default_modes()
			A.lat_arm = "LOC"; A.vert_arm = "GS"
		else
			B.APPR = 0
			if A.lat_arm == "LOC" then A.lat_arm = "" end
			if A.vert_arm == "GS" then A.vert_arm = "" end
			if A.lat == "LOC" then A.lat = "ROLL"; A.bank_hold = 0 end
			if A.vert == "GS" then A.vert = "VERT SPD"; sync_vs() end
		end
	elseif guide then
		default_modes()
		if n == 14 then                                      -- HDG HOLD
			if A.lat == "HDG HOLD" then A.lat = "ROLL"; A.bank_hold = 0 else A.lat = "HDG HOLD" end
			if A.lat_arm == "LNAV" then A.lat_arm = "" end
		elseif n == 15 then                                  -- LNAV: what NAV SELECT picks
			local src = nav_source()
			if src and (A.lat == src or A.lat_arm == src) then   -- again: off
				if A.lat == src then A.lat = "ROLL"; A.bank_hold = 0 end
				A.lat_arm = ""
			elseif src == "LNAV" then
				if lnav_ok() then A.lat = "LNAV"; A.lat_arm = "" else A.lat_arm = "LNAV" end
			elseif src == "LOC" then
				A.lat_arm = "LOC"
			elseif src then
				if src == "TACAN" and tac_aa() then A.lat = src; A.lat_arm = ""
				elseif navc_ok(src) and math.abs(navc(src, "XTK")) < 2 then A.lat = src; A.lat_arm = ""
				else A.lat_arm = src end
			end
		elseif n == 16 then                                  -- ALT HOLD
			if math.abs(S.alt - F.alt) > 250 then
				local up = S.alt > F.alt
				if S.vs == 0 or (S.vs > 0) ~= up then S.vs = up and 1500 or -1500 end
				A.vert = "VERT SPD"; A.vert_arm = "ALT SEL"
			else
				A.vert = "ALT HOLD"; A.alt_tgt = F.alt; A.vert_arm = (A.vert_arm == "GS") and "GS" or ""
			end
		elseif n == 19 then                                  -- SPLIT AXIS: VERT SPD
			A.vert = "VERT SPD"; A.split = true
			if A.vert_arm ~= "GS" then A.vert_arm = "" end
		elseif n == 17 then                                  -- VNAV
			if vnav_ok() then A.vert = "VNAV"; if A.vert_arm ~= "GS" then A.vert_arm = "" end end
		end
	end
end

-- knobs
local t_now, t_last = 0, {}
local t_run, knob_pos = {}, {}
local t_dir = {}
local function steps(n, value)
	local dir = (value > 0) and 1 or -1
	if t_last[n] == t_now then return 0 end              -- the rest of this update's burst
	local fast = t_last[n] and (t_now - t_last[n]) < 0.15 and t_dir[n] == dir
	t_last[n], t_dir[n] = t_now, dir
	t_run[n] = fast and (t_run[n] or 0) + 1 or 0
	if n == 30 then return dir end
	return dir * ((t_run[n] >= 15) and 5 or 1)
end
local function nav_step(i, d) return clamp(i + d, 1, NAV_POS) end

local function publish_panel()
	out("SPD_SEL", S.spd)
	out("AFCS_SPD_MACH", S.is_mach and 1 or 0)
	out("AFCS_MACH_X1000", math.floor(S.mach * 1000 + 0.5))
	out("AFCS_THR", S.thr and 1 or 0)
	out("HDG_SEL", S.hdg)
	out("ALT_SEL", S.alt)
	out("AFCS_APPR_PATH", S.path)
	out("AFCS_VS", S.vs)
	out("AFCS_VS_ABS", math.abs(S.vs))
	out("AFCS_VS_DIR", (S.vs > 0 and 1) or (S.vs < 0 and -1) or 0)
	out("AFCS_NAV_L", S.nav_l)
	out("AFCS_NAV_R", S.nav_r)
	out("AFCS_NAV_L_ARG", (S.nav_l - 1) / (NAV_POS - 1))
	out("AFCS_NAV_L_POS", S.nav_l - 1); out("AFCS_NAV_R_POS", S.nav_r - 1)   -- 0 TAC .. 5 VOR/ILS 2 (Paper)
	out("AFCS_NAV_R_ARG", (S.nav_r - 1) / (NAV_POS - 1))
	out("AFCS_AP_SW", S.ap)
	out("AFCS_ATS_SW", S.ats)
	for name, v in pairs(B) do out("AFCS_" .. name, v) end
end

local function ap_engage()
	if A.ap then return end
	if F.air and F.ias > 100 and (F.ra > 200 or F.ra < 1) then
		A.ap = true; A.ap_warn = false
		default_modes()
	else
		drop_switch = true                                   -- not allowed: the switch springs back
	end
end

function SetCommand(command, value)
	local n = CMD[command]
	if not n then return end
	crew.touch()
	read_flight(false)
	if n <= 22 or n == 39 then
		if value > 0 then press(n) end
	elseif n == 23 or n == 24 then
		local i = math.floor(clamp(value, 0, 1) * (NAV_POS - 1) + 0.5) + 1
		if n == 23 then S.nav_l = i else S.nav_r = i end
	elseif n == 29 then                                     -- AP switch
		if value > 0 then A.eng_n = (A.eng_n or 0) + 1; out("AFCS_ENG_PRESS", A.eng_n) end   -- (FCC hydraulic preflight BIT: Systems/fcs_actr.lua)
		if value > 0 then S.ap = 1; ap_engage()
		else S.ap = 0; if not dropping then ap_off(true) end; drop_switch = false end
	elseif n == 37 then                                     -- ATS switch
		if value > 0 then
			A.eng_n = (A.eng_n or 0) + 1; out("AFCS_ENG_PRESS", A.eng_n)
			S.ats = 1
			if F.air then
				A.ats = true; A.ats_warn = false
				if A.spd == "" then A.spd = base_spd() end
			else drop_ats = true end                          -- only in the air: springs back
		else
			S.ats = 0; drop_ats = false
			if not dropping then ats_off(true) end
		end
	elseif n == 38 then                                     -- TOGA (throttle button)
		if value > 0 then toga() end
	elseif n == 33 then                                     -- AP disconnect (stick): again silences
		if value > 0 and pnum("TCAS_RA_ON") > 0.5 then A.tcas = true end
		-- (also starts the FCC electric preflight BIT with its PREFLT switchlight held: Systems/fcs_actr.lua)
		if value > 0 then A.ap_disc_n = (A.ap_disc_n or 0) + 1; out("AP_DISC_PRESS", A.ap_disc_n) end
		if A.ap then ap_off(true) else A.ap_warn = false end
	elseif n == 34 then                                     -- ATS disconnect (throttle)
		A.ats_disc_n = (A.ats_disc_n or 0) + 1; out("ATS_DISC_PRESS", A.ats_disc_n)
		if A.ats then ats_off(true) else A.ats_warn = false end
	elseif n == 35 then                                     -- ATS on / off (key)
		ats_switch_to = (S.ats == 1) and 0 or 1
	elseif n == 36 then                                     -- AP on / off (key): moves the switch
		switch_to = (S.ap == 1) and 0 or 1
	else
		if value == 0 then return end
		if pnum("C17_CREW_REMOTE") > 0.5 then return end
		local k = steps(n, value)
		if k == 0 then return end
		if n == 25 then
			if S.is_mach then S.mach = clamp(S.mach + 0.01 * k, 0.20, 0.90); crew.up("afcs_mach", S.mach)
			else S.spd = clamp(S.spd + k, 100, 450); crew.up("afcs_spd", S.spd) end
		elseif n == 26 then S.alt = clamp(S.alt + 100 * k, 0, 50000); AL.armed = true; AL.knob_t = t_now; crew.up("afcs_alt", S.alt)
		elseif n == 27 then S.hdg = wrap360(S.hdg + k); crew.up("afcs_hdg", S.hdg)
		elseif n == 28 then S.path = clamp(math.floor((S.path + 0.1 * k) * 10 + 0.5) / 10, 1.0, 9.9); crew.up("afcs_path", S.path)
		elseif n == 30 then S.vs = clamp(S.vs + 100 * k, -6000, 6000); crew.up("afcs_vs", S.vs) end
	end
	publish_panel()
end

-- the modes, each update
local function lateral()
	-- arms
	if A.lat_arm == "LNAV" and lnav_ok() then A.lat = "LNAV"; A.lat_arm = "" end
	if A.lat_arm == "LOC" and ils_ok() and math.abs(pnum("ILS_LOC_DEV")) < 2.5 then A.lat = "LOC"; A.lat_arm = "" end
	-- VOR / TACAN course: captured within 2 NM of it
	if CRS_SLOT[A.lat_arm] and navc_ok(A.lat_arm) and math.abs(navc(A.lat_arm, "XTK")) < 2 then
		A.lat = A.lat_arm; A.lat_arm = ""
	end
	if A.lat_arm == "TACAN" and tac_aa() then A.lat = "TACAN"; A.lat_arm = "" end
	local aa = (A.lat == "TACAN") and tac_aa() or nil
	if CRS_SLOT[A.lat] and not aa and not navc_ok(A.lat) then A.lat = "ROLL"; A.bank_hold = 0 end
	if A.lat == "LNAV" and not lnav_ok() then A.lat = "ROLL"; A.bank_hold = 0 end
	if A.lat == "LOC" and not ils_ok() then A.lat = "ROLL"; A.bank_hold = 0 end
	local b = 0
	if A.lat == "ROLL" then b = A.bank_hold
	elseif A.lat == "HDG HOLD" then b = clamp(1.2 * wrap180(S.hdg - F.hdg), -BANK_LIM, BANK_LIM)
	elseif A.lat == "LNAV" then b = clamp(pnum("FD_ROLL_CMD"), -BANK_LIM, BANK_LIM)
	elseif A.lat == "LOC" then
		local xtk = pnum("ILS_XTK")
		local want = pnum("ILS_CRS") - clamp(xtk * 60, -30, 30)
		b = clamp(1.6 * wrap180(want - F.trk), -BANK_LIM, BANK_LIM)
	elseif aa then                                               -- A/A TACAN: at its bearing
		b = clamp(1.6 * wrap180(aa - F.trk), -BANK_LIM, BANK_LIM)
	elseif CRS_SLOT[A.lat] then
		local xtk = navc(A.lat, "XTK")
		local want = navc(A.lat, "CRS") - clamp(xtk * 30, -45, 45)
		b = clamp(1.6 * wrap180(want - F.trk), -BANK_LIM, BANK_LIM)
	elseif A.lat == "TOGA" then                                   -- the track it had, gently
		b = clamp(1.2 * wrap180((A.toga_trk or F.trk) - F.trk), -15, 15)
	end
	A.bank_cmd = b
end

local function capture_alt(vs_now)
	A.vert = "ALT CAP"; A.alt_tgt = S.alt; A.vert_arm = ""
	A.cap_lim = math.max(math.abs(vs_now), 300)
end

local function vertical()
	-- GS capture (armed by APPR, once on the localizer)
	if A.vert_arm == "GS" and A.lat == "LOC" and pnum("ILS_GS_OK") > 0.5 and math.abs(pnum("ILS_GS_DEV")) < 0.2 then
		A.vert = "GS"; A.vert_arm = ""
	end
	if A.vert == "GS" and pnum("ILS_GS_OK") < 0.5 then A.vert = "VERT SPD"; sync_vs() end
	if A.vert == "VNAV" and not vnav_ok() then
		A.vnav_lost = (A.vnav_lost or 0) + DT
		if A.vnav_lost > 3 then A.vert = "VERT SPD"; sync_vs() end
	else A.vnav_lost = 0 end
	local v = 0
	if A.vert == "ALT HOLD" then v = clamp(3 * (A.alt_tgt - F.alt), -1000, 1000)
	elseif A.vert == "ALT CAP" then
		v = clamp(4 * (A.alt_tgt - F.alt), -A.cap_lim, A.cap_lim)
		if math.abs(A.alt_tgt - F.alt) < 40 then A.vert = "ALT HOLD" end
	elseif A.vert == "VERT SPD" then v = S.vs
	elseif A.vert == "VNAV" then
		v = (vnav_ok() and math.tan(pnum("FD_FPA_CMD") / R2D) or 0) * math.max(F.gs, 100) * 101.27
		local d = S.alt - F.alt
		if v > 0 then v = math.min(v, math.max(4 * d, 0))
		elseif v < 0 then v = math.max(v, math.min(4 * d, 0)) end
	elseif A.vert == "GS" then
		local path = -math.tan(pnum("ILS_GS_ANGLE") / R2D) * math.max(F.gs, 80) * 101.27
		v = path - clamp(4 * pnum("ILS_GS_HERR"), -800, 800)
	elseif A.vert == "TOGA" then
		-- go-around: climb, speed on pitch at the TOGA speed
		local tgt = protect(A.toga_spd or F.ias)
		A.spd_vs = clamp(A.spd_vs + (30 * (F.ias - tgt) + 300 * F.acc) * DT, 500, 3000)
		v = A.spd_vs
	elseif A.vert == "SPD" then
		local up = S.alt > F.alt
		local tgt = speed_target()
		A.spd_vs = A.spd_vs + (30 * (F.ias - tgt) + 300 * F.acc) * DT
		A.spd_vs = up and clamp(A.spd_vs, 200, 6000) or clamp(A.spd_vs, -6000, -500)
		v = A.spd_vs
	end
	A.prot = false
	if A.vert == "VERT SPD" or A.vert == "VNAV" then
		local vmin, vmax = spd_limits()
		if v < 0 and F.ias > vmax - 8 then
			v = v * clamp((vmax - 2 - F.ias) / 6, 0, 1); A.prot = true
			if F.ias > vmax then v = math.max(v, 100 * (F.ias - vmax)) end   -- over: climb off it
		end
		if vmin > 60 and v > 0 and F.ias < vmin + 10 then
			v = v * clamp((F.ias - vmin - 3) / 7, 0, 1); A.prot = true
		end
	end
	if A.vert == "VERT SPD" or A.vert == "VNAV" or A.vert == "SPD" or A.vert == "TOGA" then
		local d = S.alt - F.alt
		if A.vert_arm ~= "GS" then
			A.vert_arm = (math.abs(d) > 60 and v ~= 0 and (d > 0) == (v > 0)) and "ALT SEL" or ""
		end
		if A.vert ~= "VNAV" and A.vert_arm == "ALT SEL" and math.abs(d) < math.max(math.abs(F.vs) * 0.12, 80) then
			capture_alt(F.vs)
		end
	end
	A.vs_cmd = clamp(v, -6000, 6000)
end

local function thrust()
	if not A.ats then return -1, 0 end
	-- speed on pitch: full rating to climb, idle to descend
	if A.vert == "SPD" and (A.ap or pnum("FD_ON") > 0.5) then
		A.spd = (S.alt > F.alt) and "THR CLB" or "THR IDLE"
		return (A.spd == "THR CLB") and 1.0 or 0.0, speed_target()
	end
	if A.spd == "THR CLB" or A.spd == "THR IDLE" then A.spd = base_spd() end
	if A.spd == "TOGA" then
		if A.vert == "TOGA" then return 1.0, speed_target() end
		A.spd = base_spd()
	end
	if A.spd == "EPR" then return 1.0, speed_target() end
	return -1, speed_target()
end

local function alt_alert()
	if not AL.armed or not F.air or A.vert == "GS" or t_now - AL.knob_t < 1.5 then
		AL.state, AL.prev_d = nil, nil
		return
	end
	local d = math.abs(F.alt - S.alt)
	-- the inner zone grows with the rate of closing on it
	local closing = (S.alt - F.alt) * F.vs > 0
	local inner = 250 + (closing and math.abs(F.vs) * 0.05 or 0)
	if AL.state == nil then AL.state = (d <= 250) and "in" or ((d <= 1000) and "mid" or "out") end
	if AL.state == "out" then                        -- the tone crossing 1,000 ft inbound only
		if d <= 1000 and (AL.prev_d or 0) > 1000 then AL.state = "mid"; AL.tone = AL.tone + 1
		elseif d <= inner then AL.state = "in" end
	elseif AL.state == "mid" then
		if d <= inner then AL.state = "in" elseif d > 1000 then AL.state = "out" end
	elseif AL.state == "in" then
		if d > 250 then AL.state = "dev"; AL.tone = AL.tone + 1 end
	elseif AL.state == "dev" then
		if d <= 250 then AL.state = "in" elseif d > 750 then AL.state = "out" end
	end
	AL.prev_d = d
end

for _i, key in ipairs({"spd", "mach", "alt", "hdg", "path", "vs"}) do
	crew.on_up("afcs_" .. key, function(v)
		if type(v) ~= "number" then return end
		S[key] = v
		if key == "alt" then AL.armed = true; AL.knob_t = t_now end
		publish_panel()
	end)
end
crew.channel(1,
	function()
		return {S = S, B = B, A = crew.without(A, {toga_t = true}),
		        AL = {armed = AL.armed, state = AL.state, tone = AL.tone}}
	end,
	function(t)
		if type(t.S) ~= "table" or type(t.B) ~= "table" or type(t.A) ~= "table" then return end
		local ap0, ats0, nl0, nr0 = S.ap, S.ats, S.nav_l, S.nav_r
		crew.merge(S, t.S)
		crew.merge(B, t.B)
		crew.assign(A, t.A, {toga_t = true})
		if type(t.AL) == "table" then
			AL.armed, AL.state = t.AL.armed and true or false, t.AL.state
			if type(t.AL.tone) == "number" then AL.tone = t.AL.tone end
		end
		if S.ap ~= ap0 then crew.move(dev, device_commands.Button_29, S.ap) end
		if S.ats ~= ats0 then crew.move(dev, device_commands.Button_37, S.ats) end
		if S.nav_l ~= nl0 then crew.move(dev, device_commands.Button_23, (S.nav_l - 1) / (NAV_POS - 1)) end
		if S.nav_r ~= nr0 then crew.move(dev, device_commands.Button_24, (S.nav_r - 1) / (NAV_POS - 1)) end
		drop_switch, drop_ats, switch_to, ats_switch_to = false, false, nil, nil
	end)

local started = false
function post_initialize()
	publish_panel()
end

function update()
	t_now = t_now + DT
	read_flight(true)
	if drop_switch then                                     -- the AP switch back to OFF
		drop_switch = false
		dropping = true
		S.ap = 0
		pcall(function() dev:performClickableAction(device_commands.Button_29, 0, false) end)
		dropping = false
	end
	if drop_ats then                                        -- the ATS switch back to OFF
		drop_ats = false
		dropping = true
		S.ats = 0
		pcall(function() dev:performClickableAction(device_commands.Button_37, 0, false) end)
		dropping = false
	end
	if ats_switch_to then                                   -- ATS key: the switch moves (and acts)
		local v = ats_switch_to
		ats_switch_to = nil
		pcall(function() dev:performClickableAction(device_commands.Button_37, v, false) end)
	end
	if switch_to then                                       -- AP key: the switch moves (and acts)
		local v = switch_to
		switch_to = nil
		pcall(function() dev:performClickableAction(device_commands.Button_29, v, false) end)
	end
	if not started then
		started = true
		S.hdg = wrap360(F.hdg)                              -- the heading bug on the heading
		for _i, c in ipairs({device_commands.Button_23, device_commands.Button_24}) do
			pcall(function() dev:performClickableAction(c, (4 - 1) / (NAV_POS - 1), false) end)
		end
		publish_panel()
	end
	if fd_turn_on then
		fd_turn_on = false
		if pnum("FD_ON") < 0.5 then
			pcall(function() GetDevice(devices.MCD_1):performClickableAction(device_commands.Button_96, 1, false) end)
		end
	end
	if A.toga_gnd and F.air then toga_air() end            -- takeoff TOGA: from liftoff
	if A.toga_pending and t_now - (A.toga_t or t_now) > 2 then A.toga_pending = false; A.toga_gnd = false end
	if A.toga_pending and not A.toga_t then A.toga_t = t_now end
	if not A.toga_pending then A.toga_t = nil end
	local fd_on = pnum("FD_ON") > 0.5
	do
		local want = (B.FD_L + B.FD_R) > 0.5
		if fd_on == want then fd_pending = false
		elseif fd_pending then
			if t_now >= fd_click_t then
				fd_click_t = t_now + 0.5
				pcall(function() GetDevice(devices.MCD_1):performClickableAction(device_commands.Button_96, 1, false) end)
			end
		else
			B.FD_L, B.FD_R = fd_on and 1 or 0, fd_on and 1 or 0
		end
		out("AFCS_FD_L", B.FD_L); out("AFCS_FD_R", B.FD_R)
	end

	if A.ap and (pnum("AP_OVR") > 0.5 or F.wow) then ap_off(true) end
	if A.ats and (pnum("ATS_OVR") > 0.5 or F.wow) then ats_off(true) end
	-- GS: the AP lets go at 50 ft (the pilot lands)
	if A.ap and A.vert == "GS" and F.ra > 1 and F.ra < 50 then ap_off(true) end

	local guide = (A.ap or fd_on) and F.air
	if guide and A.toga_pending then toga_engage() end
	if guide then
		default_modes()
		lateral()
		vertical()
	else
		A.lat, A.lat_arm, A.vert, A.vert_arm = "", "", "", ""
		A.bank_cmd, A.vs_cmd = 0, 0
		if B.APPR == 1 and not F.air then B.APPR = 0 end
	end
	if pnum("TCAS_RA_ON") < 0.5 then A.tcas = false end
	if A.tcas then
		local z = math.floor(pnum("TCAS_RA_ZONE") + 0.5)
		local v = guide and A.vs_cmd or F.vs
		if z == 1 then v = 1500 elseif z == -1 then v = -1500
		elseif z == 3 then v = math.max(v, 0) elseif z == 4 then v = math.min(v, 0)
		elseif z == 5 then v = 250 elseif z == 6 then v = -250 end
		A.vs_cmd = clamp(v, -6000, 6000)
	end
	local lever, ias_tgt = thrust()
	alt_alert()
	crew.update()
	out("ALT_ALERT_TONE", AL.tone)
	out("ALT_ALERT_DEV", (AL.state == "dev") and 1 or 0)

	-- to the flight model
	out("AP_ENG", A.ap and 1 or 0)
	out("AP_BANK_CMD", A.bank_cmd)
	out("AP_VS_CMD", A.vs_cmd)
	out("AP_TURB", B.TURB)
	out("ATS_ENG", A.ats and 1 or 0)
	out("ATS_IAS_CMD", ias_tgt)
	out("ATS_LEVER_CMD", lever)
	-- to the displays
	out("AFCS_FD_LAT", (fd_on and A.lat ~= "") and 1 or 0)
	out("AFCS_FD_VERT", ((fd_on and A.vert ~= "") or A.tcas) and 1 or 0)
	out("TCAS_GUIDE", A.tcas and 1 or 0)
	out("AFCS_FD_ROLL", A.bank_cmd)
	out("AFCS_FD_FPA", math.atan2(A.vs_cmd, math.max(F.gs, 100) * 101.27) * R2D)
	out("AFCS_SPD_TGT", A.ats and ias_tgt or pnum("FMS_SPD_TGT"))
	out("AP_SPD_MODE", A.ats and idx(SPD_LIST, A.spd) or 0)
	out("AP_SPD_ARM", 0)
	out("AP_VERT_MODE", idx(VERT_LIST, A.vert)); out("AP_VERT_ARM", idx(VERT_LIST, A.vert_arm))
	out("AP_LAT_MODE", idx(LAT_LIST, A.lat));    out("AP_LAT_ARM", idx(LAT_LIST, A.lat_arm))
	out("AFCS_FMA_PR", guide and 1 or 0)
	out("AFCS_TOGA", ((guide and (A.lat == "TOGA" or A.vert == "TOGA")) or A.toga_gnd) and 1 or 0)
	out("AFCS_SPD_PROT", A.prot and 1 or 0)
	if A.vert ~= "VERT SPD" then A.split = false end
	out("AFCS_SPLIT", (guide and A.split) and 1 or 0)            -- SPLIT AXIS annunciator (arg 995)
	out("AFCS_FMA_T", A.ats and 1 or 0)
	out("AFCS_AP_BOX", A.ap and 1 or 0)
	out("AFCS_ATS_BOX", A.ats and 1 or 0)
	out("AFCS_AP_WARN", A.ap_warn and 1 or 0)
	out("AFCS_ATS_WARN", A.ats_warn and 1 or 0)
	out("AFCS_DISC_AURAL", A.aural)
	out("AFCS_AURAL_ON", (A.ap_warn or A.ats_warn) and 1 or 0)
	publish_panel()
end

need_to_be_closed = false
