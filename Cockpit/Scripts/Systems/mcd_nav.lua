local M = {}

M.EMIT1, M.EMIT2, M.CEMIT = 110, 111, 112
M.TACADF, M.MLS, M.NCTL, M.MAGVAR = 113, 114, 115, 116
M.GPWS = 26
M.IFF, M.COMM2 = 120, 121
M.RZ_MENU, M.RZ_DATA, M.RZ_PROG = 30, 117, 118
M.IRS, M.IRS2 = 7, 17
local PAGES = {}
for _i, p in ipairs({110, 111, 112, 113, 114, 115, 116, 26, 120, 121, 30, 117, 118}) do PAGES[p] = true end
function M.is_page(p) return PAGES[p] == true end

local S = {
	ra1 = 0, ra2 = 0, dme1 = 0, dme2 = 0, wx = 0, tac = 0, aero = 1, ske = 0,
	iff = 0, tcas = 0, bcn = 0, troop = 0, auto = 0, mics = 0,
	tac_mode = 2, tac_ant = 1, tac_agc = 1, adf_mode = 2, adf_tone = 1,
	gps1 = 1, gps2 = 1, mv_man = false, mv = 0,
	gpws_tac = 0, gpws_alt = 500, taws_mch = 300, flap_ovrd = 0, gpws_off = 0, warn_off = 0,
	iff_c = 1, iff_s = 1, rz_calls = 1,
}
local tac_test, adf_test = 0, 0                 -- s left (not shared)
M.S = S

local function dev_cmd(devname, n, v)
	local d = GetDevice and devices[devname] and GetDevice(devices[devname])
	if not d then return end
	pcall(function() d:SetCommand(device_commands["Button_" .. n], v) end)
end
local function num(s)
	if not s or not s:match("^[+-]?%d*%.?%d+$") then return nil end
	return tonumber(s)
end
local function flip(k) S[k] = 1 - S[k] end

local function cnc_tac() dev_cmd("CNC_LEFT", 201, S.tac_mode) end
local function cnc_adf() dev_cmd("CNC_LEFT", 202, S.adf_mode) end

function M.emcon_all(v)
	for _i, k in ipairs({"ra1", "ra2", "dme1", "dme2", "wx", "tac", "aero", "ske",
	                     "iff", "tcas", "bcn", "troop", "auto", "mics"}) do S[k] = v end
end

function M.lsk(page, k, s)
	local del = (s == "DELETE")
	if k == 12 and page ~= M.EMIT1 and page ~= M.COMM2 then return "back" end
	if page == M.EMIT1 then
		local key = ({[1] = "ra1", [2] = "dme1", [3] = "wx", [4] = "tac", [5] = "aero",
		              [7] = "ra2", [8] = "dme2", [9] = "ske"})[k]
		if key then flip(key); return nil end
		if k == 12 then return "back" end
	elseif page == M.EMIT2 then
		if k == 1 then M.emcon_all(1) elseif k == 2 then M.emcon_all(0) end
	elseif page == M.CEMIT then
		local key = ({[1] = "iff", [2] = "tcas", [3] = "bcn", [4] = "troop", [5] = "auto", [7] = "mics"})[k]
		if key then flip(key) end
	elseif page == M.TACADF then
		if k == 1 then S.tac_mode = (S.tac_mode + 1) % 5; cnc_tac()          -- R T/R AR AT/R OFF
		elseif k == 2 then S.tac_ant = S.tac_ant % 3 + 1                    -- A U L
		elseif k == 3 then flip("tac_agc")
		elseif k == 4 then S.adf_mode = (S.adf_mode + 1) % 3; cnc_adf()      -- ANT ADF OFF
		elseif k == 5 then flip("adf_tone")
		elseif k == 8 then if S.tac_mode > 0 then tac_test = 8 end
		elseif k == 10 then if S.adf_mode > 0 then adf_test = 8 end
		elseif k == 11 then tac_test, adf_test = 0, 0 end
	elseif page == M.NCTL then
		if k == 1 then flip("gps1") elseif k == 2 then flip("gps2")
		elseif k == 4 then return M.MAGVAR end
	elseif page == M.MAGVAR then
		if k == 1 then
			if del then S.mv_man = false; return "ok" end
			if s == "" then S.mv_man = not S.mv_man; return nil end
			local h, v = s:match("^([EW])(%d+%.?%d*)$")
			v = h and tonumber(v) * ((h == "W") and -1 or 1) or num(s)
			if not v or math.abs(v) > 90 then return "bad" end
			S.mv, S.mv_man = v, true
			return "ok"
		end
	elseif page == M.GPWS then
		if k == 1 then flip("gpws_tac")
		elseif k == 2 or k == 3 then
			if s == "" then return nil end
			if del then if k == 2 then S.gpws_alt = 500 else S.taws_mch = 300 end; return "ok" end
			local v = num(s)
			if k == 2 then if v and v >= 50 and v <= 1500 then S.gpws_alt = math.floor(v) return "ok" end
			else if v and v >= 50 and v <= 700 then S.taws_mch = math.floor(v) return "ok" end end
			return "bad"
		elseif k == 4 then flip("flap_ovrd")
		elseif k == 5 then flip("gpws_off")
		elseif k == 7 then flip("warn_off") end
	elseif page == M.IFF then
		if k == 1 then dev_cmd("CNC_LEFT", 203, (M.iff_stb and 0) or 1)    -- NORM <-> STBY
		elseif k == 2 then
			if s == "" then return nil end
			if not s:match("^[0-7][0-7][0-7][0-7]$") then return "bad" end
			dev_cmd("CNC_LEFT", 204, tonumber(s)); return "ok"
		elseif k == 3 then flip("iff_c")
		elseif k == 4 then flip("iff_s")
		elseif k == 5 then dev_cmd("CNC_LEFT", 205, 1) end                 -- EMERG toggle
	elseif page == M.COMM2 then
		if k == 1 then return M.IFF elseif k == 2 then return M.CEMIT elseif k == 3 then return M.EMIT1 end
		if k == 12 then return "back" end
	elseif page == M.RZ_MENU then
		if k == 1 then return M.RZ_DATA elseif k == 2 then return M.RZ_PROG end
	elseif page == M.RZ_DATA then
		if k == 1 then
			if s == "" then return nil end
			local ch, xy = s:match("^(%d+)([XY]?)$")
			ch = tonumber(ch)
			if not ch or ch < 1 or ch > 126 then return "bad" end
			dev_cmd("CNC_LEFT", 206, ch + ((xy == "Y") and 1000 or 0)); return "ok"
		elseif k == 2 then
			S.tac_mode = (S.tac_mode == 4) and 3 or 4; cnc_tac()           -- AT/R <-> AR
		elseif k == 7 then flip("rz_calls") end
	end
	return nil
end

local NAVS = {M.IRS, M.IRS2, M.TACADF, M.MLS, M.NCTL}
function M.step(page, dir)
	for i, p in ipairs(NAVS) do
		if p == page then return NAVS[(i - 1 + dir) % 5 + 1] end
	end
	if page == M.EMIT1 then return M.EMIT2 elseif page == M.EMIT2 then return M.EMIT1 end
	if page == M.COMM2 then return 3 end
	return nil
end
function M.steps(page)
	for _i, p in ipairs(NAVS) do if p == page then return true end end
	return page == M.EMIT1 or page == M.EMIT2 or page == M.COMM2
end

function M.update(dt)
	tac_test = math.max(0, tac_test - dt)
	adf_test = math.max(0, adf_test - dt)
end

function M.publish(out)
	local g = function(n) return tonumber(get_param_handle(n):get()) or 0 end
	for _i, k in ipairs({"ra1", "ra2", "dme1", "dme2", "wx", "tac", "aero", "ske",
	                     "iff", "tcas", "bcn", "troop", "auto", "mics"}) do
		out("EMCON_" .. k:upper(), S[k])
	end
	local all = 1
	for _i, k in ipairs({"ra1", "ra2", "dme1", "dme2", "wx", "tac", "aero", "ske"}) do if S[k] == 0 then all = 0 end end
	out("EMCON_ACTIVE", all)
	-- the TACAN / ADF page follows the CNC (both set them)
	local cm = g("CNC_TAC_SEL")
	S.tac_mode = math.floor(cm + 0.5)
	local am = g("CNC_ADF_MODE")
	S.adf_mode = math.floor(am + 0.5)
	out("TAC_PG_MODE", S.tac_mode); out("TAC_ANT", S.tac_ant); out("TAC_AGC", S.tac_agc)
	out("ADF_PG_MODE", S.adf_mode); out("ADF_TONE", S.adf_tone)
	out("TAC_TEST", tac_test > 0 and 1 or 0); out("ADF_TEST", adf_test > 0 and 1 or 0)
	out("GPS1_IN", S.gps1); out("GPS2_IN", S.gps2)
	out("MAGVAR_MAN", S.mv_man and 1 or 0); out("MAGVAR_DEG", S.mv); out("MAGVAR_ABS", math.abs(S.mv))
	out("GPWS_TAC", S.gpws_tac); out("GPWS_TAC_ALT", S.gpws_alt); out("TAWS_MCH", S.taws_mch)
	out("GPWS_FLAP_OVRD", S.flap_ovrd); out("GPWS_OFF", S.gpws_off); out("GPWS_WARN_OFF", S.warn_off)
	out("IFF_C_OUT", 1 - S.iff_c); out("IFF_S_OUT", 1 - S.iff_s); out("RZ_AID_CALLS", S.rz_calls)
	M.iff_stb = g("CNC_IFF_STB") > 0.5
	local rng = g("TAC_AA_DME")
	local ok = g("TAC_AA_DME_OK") > 0.5
	if ok and M.rng_prev then
		local c = (M.rng_prev - rng) / 0.1 * 3600            -- NM per hour (update every 0.1 s)
		M.clos = (M.clos or 0) + (c - (M.clos or 0)) * 0.05
	else
		M.clos = 0
	end
	M.rng_prev = ok and rng or nil
	out("RZ_CLOSURE", M.clos or 0)
	M.prog2(out, g)
	out("RZ_TTG_MIN", (ok and (M.clos or 0) > 10) and math.min(999, rng / M.clos * 60) or 0)
end

local p2 = {}
function M.prog2(out, g)
	local bd = get_base_data and get_base_data()
	local function sens(f) local ok, a, b, c = pcall(function() return bd[f]() end); if ok then return a, b, c end end
	local ok_sat = g("EFM_ACTIVE") > 0.5
	local sat, mach = g("ADC_SAT_C"), g("MACH")
	local tat = (sat + 273.15) * (1 + 0.2 * mach * mach) - 273.15
	local alt_ft = g("ALTITUDE_FT")
	local isa = 15 - 1.98 * math.min(alt_ft, 36089) / 1000
	out("PG2_SAT_OK", ok_sat and 1 or 0); out("PG2_SAT", sat); out("PG2_TAT", tat); out("PG2_ISA", sat - isa)
	local tas = bd and sens("getTrueAirSpeed") or 0
	local vx, _vy, vz = 0, 0, 0
	if bd then vx, _vy, vz = sens("getSelfVelocity") end
	vx, vz = vx or 0, vz or 0
	local th = bd and sens("getHeading") or 0
	th = (2 * math.pi - (th or 0)) % (2 * math.pi)          -- compass, true
	local wn, we = vx - tas * math.cos(th), vz - tas * math.sin(th)   -- wind blowing toward (m/s)
	local wkt = math.sqrt(wn * wn + we * we) * 1.943844
	local wfrom = (math.deg(math.atan2(-we, -wn)) + 360) % 360
	out("PG2_TAS", tas * 1.943844); out("PG2_GS", math.sqrt(vx * vx + vz * vz) * 1.943844)
	out("PG2_WIND_OK", (g("WOW") < 0.5 and tas * 1.943844 > 60) and 1 or 0)
	out("PG2_WIND_DIR", (wfrom < 0.5) and 360 or wfrom)
	out("PG2_MACH", mach)
	local ff = 0
	for e = 1, 4 do ff = ff + g("ENG_FF_PPH_" .. e) end
	out("PG2_FF", ff); out("PG2_FOB", g("FUEL_TOTAL_LB") / 1000)
end

function M.state() return S end
function M.restore(t)
	if type(t) ~= "table" then return end
	for k, v in pairs(t) do if S[k] ~= nil and type(v) == type(S[k]) then S[k] = v end end
end

return M
