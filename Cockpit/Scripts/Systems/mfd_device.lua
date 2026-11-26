-- MFD device (one per MFD): power knob + page selection from the bezel buttons, brightness
dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.script_path .. "command_defs.lua")

local dev = GetSelf()
local DT  = 0.1
make_default_activity(DT)

local P = get_param_handle
local KG_TO_LB = 2.204623

-- page selection
local N    = MFD_N or 1
local BASE = 100 + 6 * (N - 1)
local function btn(k) return device_commands["Button_" .. (BASE + k)] end
local CMD = {[btn(0)] = "PFD", [btn(1)] = "ND", [btn(2)] = "PPI", [btn(3)] = "ENG", [btn(4)] = "CFG"}
local DEFAULT_PAGE = ({[1] = 4, [2] = 2, [3] = 3, [4] = 8})[N] or 1
local SIDE = (N <= 2) and 1 or 2
for c in pairs(CMD) do dev:listen_command(c) end
local page = 1
local last_nd = 5                -- ND formats: 5 COMPASS, 6 MAP, 13 CHART
local last_ppi = 7
local p_page = P("MFD_" .. N .. "_PAGE")
local p_tcas_ta = P("TCAS_TA")

MFD_TEST_ON_BATTERY = false
local CMD_KNOB = btn(5)
dev:listen_command(CMD_KNOB)
local knob = -1                 -- -1 OFF, 0 NIGHT, 1 DAY
local knob_synced = false
local p_pwr, p_brt = P("MFD_" .. N .. "_POWER"), P("MFD_" .. N .. "_BRT")
local p_knob = P("MFD_" .. N .. "_KNOB")
local p_dim, p_bkg_dim = P("MFD_" .. N .. "_DIM"), P("MFD_" .. N .. "_BKG_DIM")
local p_bus = P((SIDE == 1) and "BUS_AV_AC_2" or "BUS_AV_AC_3")
local p_batt, p_dc = P("BATTERY_ON"), P("DC_POWER")
local p_mfc_test = P("MFCP_" .. SIDE .. "_TEST")

local RBASE = 200 + 4 * (N - 1)
local ROCK = {}
for k = 0, 3 do
	local c = device_commands["Button_" .. (RBASE + k)]
	ROCK[c] = k
	dev:listen_command(c)
end
local held = {[0] = false, false, false, false}
local level = {[0] = 1.0, [1] = 1.0}
local bkg = 1.0                         -- BKGND level 0..1
local RATE = 0.5                        -- per second while a rocker is held
local NIGHT_BASE = 0.35                 -- NIGHT range: at most 35 % of DAY
local LN_DIM = math.log(1 - 21 / 255)       -- one dark layer (materials.lua mfd_dim)
local function steps(b)                 -- brightness 0..1 -> dark layers 0..20
	if b <= 0.0 then return 20 end
	return math.max(0, math.min(20, math.floor(math.log(b) / LN_DIM + 0.5)))
end

function SetCommand(command, value)
	if ROCK[command] then held[ROCK[command]] = value > 0; return end
	if command == CMD_KNOB then                    -- the click animates the arg; follow it
		knob = math.max(-1, math.min(1, math.floor(value + 0.5)))
		return
	end
	local b = CMD[command]
	if not b or value <= 0 then return end          -- act on press only
	if b == "ENG" then page = (page >= 1 and page <= 2) and page + 1 or 1
	elseif b == "ND" then
		if page == 5 then page = 6 elseif page == 6 then page = 13 elseif page == 13 then page = 5
		else page = last_nd end
		last_nd = page
	elseif b == "PPI" then                          -- recalls the last PPI format, then cycles
		if page == 11 then page = 7 elseif page == 7 then page = 10 elseif page == 10 then page = 11
		elseif p_tcas_ta:get() > 0.5 then page = 11
		else page = last_ppi end
		last_ppi = page
	elseif b == "PFD" then page = 8
	elseif b == "CFG" then page = 4 end
	p_page:set(page)
end

-- data
local EPR_LIMIT, EPR_RATING = 1.47, 1.47
local function epr_of_n1(n1)
	if n1 < 25 then return 1.0 + 0.02 * math.max(0, n1) / 25 end   -- 1.00 stopped, 1.02 at idle
	local f = math.max(0, math.min(1, (n1 - 25) / 75))
	return 1.02 + 0.60 * f ^ 1.4
end

local p_n1, p_thr, p_ff = {}, {}, {}
local p_epr, p_epr_st, p_epr_cmd = {}, {}, {}
for n = 1, 4 do
	p_n1[n], p_thr[n], p_ff[n] = P("ENG_N1_" .. n), P("THROTTLE_" .. n), P("ENG_FF_" .. n)
	p_epr[n], p_epr_st[n], p_epr_cmd[n] = P("EPR_" .. n), P("EPR_ST_" .. n), P("EPR_CMD_" .. n)
end
local p_lim, p_rat = P("EPR_LIMIT"), P("EPR_RATING")
local p_rfrac = P("ENG_RATING_FRAC")
local p_n2, p_rpm = {}, {}
for n = 1, 4 do p_n2[n], p_rpm[n] = P("ENG_N2_" .. n), P("ENG_RPM_" .. n) end
local p_any_rpm = P("ENG_ANY_RPM")
local RPM_SHOWN = 1.0
local p_ffk, p_ffr = P("FF_TOT_K"), P("FF_TOT_R")
local p_spl, p_flaps, p_gear, p_wow, p_ias, p_brake =
	P("SPOILERS_POS"), P("FLAPS_POS"), P("GEAR_POS"), P("WOW"), P("IAS_KT"), P("BRAKE")
local p_detent, p_slatpos = P("FLAP_DETENT"), P("SLATS_POS")
local p_fidx_set = P("FLAP_INDEX_SET")
local p_spmode, p_ftext, p_findex, p_slats, p_gst =
	P("SPOILER_MODE"), P("FLAPS_TEXT"), P("FLAP_INDEX"), P("SLATS_EXT"), P("GEAR_ST")
local p_bt = {}
for i = 1, 12 do p_bt[i] = P("BRAKE_TEMP_" .. i) end
local p_bt_max = P("BRAKE_TEMP_MAX")
local p_trims = {P("RUD_TRIM"), P("STAB_TRIM"), P("AIL_TRIM")}
local p_trim_in = {P("TRIM_RUD"), P("TRIM_STAB"), P("TRIM_AIL")}
local p_hdgsel, p_range = P("HDG_SEL"), P("ND_RANGE")

local p_ias, p_alt = P("HUD_IAS"), P("HUD_ALT")
local ALT_PFX = (N <= 2) and "PFD_ALT_" or "PFDR_ALT_"
local p_raba, p_ra = P((N <= 2) and "AFCS_RABA_L" or "AFCS_RABA_R"), P("RADAR_ALT_FT")
local p_spd_frac, p_alt_frac = P("PFD_SPD_FRAC"), P(ALT_PFX .. "FRAC")
local p_spd_l, p_alt_l = {}, {}
for k = -5, 5 do p_spd_l[k] = P("PFD_SPD_L" .. k) end
for k = -4, 4 do p_alt_l[k] = P(ALT_PFX .. "L" .. k) end
local p_alt_hund, p_alt_tens = P(ALT_PFX .. "HUND"), P(ALT_PFX .. "TENS")
local p_spd_sel, p_alt_sel = P("SPD_SEL"), P("ALT_SEL")
local function update_pfd()
	local ias = math.max(0, p_ias:get())
	local b = math.floor(ias / 20)
	p_spd_frac:set(ias / 20 - b)
	for k = -5, 5 do
		local v = (b + k) * 20
		p_spd_l[k]:set(v)
	end
	local alt = p_alt:get()
	if (tonumber(p_raba:get()) or 0) > 0.5 then alt = tonumber(p_ra:get()) or 0 end
	local a = math.floor(alt / 500)
	p_alt_frac:set(alt / 500 - a)
	for k = -4, 4 do p_alt_l[k]:set((a + k) * 500) end
	local r = math.floor(alt / 20 + 0.5) * 20                    -- last two digits in 20 ft steps
	p_alt_hund:set(math.floor(r / 100))
	p_alt_tens:set(r % 100)
end

local AMBIENT_C = 15
local brake_t = AMBIENT_C

function post_initialize()
	local birth = LockOn_Options.init_conditions and LockOn_Options.init_conditions.birth_place
	knob = (birth == "GROUND_HOT" or birth == "AIR_HOT") and 1 or -1
	page = DEFAULT_PAGE
	p_page:set(page)
	p_range:set(40)
	for _, p in ipairs(p_trims) do p:set(0) end
end

function update()
	do  -- trim scales (CFG page)
		local function cl(v, lo, hi) return math.max(lo, math.min(hi, v)) end
		p_trims[1]:set(cl(p_trim_in[1]:get() * 2 / 1.29, -1, 1))
		p_trims[2]:set(cl(p_trim_in[2]:get() * 15, -5, 15))              -- deg NU
		p_trims[3]:set(cl(p_trim_in[3]:get() * 2, -1, 1))
	end
	if not knob_synced then
		knob_synced = true
		dev:performClickableAction(CMD_KNOB, knob, false)
	end
	local bus = p_bus:get() > 0.5
	if MFD_TEST_ON_BATTERY then bus = bus or p_batt:get() > 0.5 or p_dc:get() > 0.5 end
	p_pwr:set((bus and knob >= 0) and 1 or 0)
	p_knob:set(knob)
	-- brightness: the rockers move the level while held
	local m = (knob >= 1) and 1 or 0
	if held[0] then level[m] = math.min(1, level[m] + RATE * DT) end
	if held[1] then level[m] = math.max(0.05, level[m] - RATE * DT) end
	if held[2] then bkg = math.min(1, bkg + RATE * DT) end
	if held[3] then bkg = math.max(0, bkg - RATE * DT) end
	local b = level[m] * ((m == 1) and 1 or NIGHT_BASE)
	p_brt:set(b)
	p_dim:set(steps(b))
	p_bkg_dim:set(steps(bkg))
	p_page:set((p_mfc_test:get() > 0.5) and 9 or page)

	update_pfd()

	-- EPR page
	local ff_tot, any = 0, false
	for n = 1, 4 do
		local turning = p_n2[n]:get() > RPM_SHOWN
		p_rpm[n]:set(turning and 1 or 0)
		any = any or turning
		local epr = epr_of_n1(p_n1[n]:get())
		p_epr[n]:set(epr)
		local lim = p_lim:get(); if lim < 0.5 then lim = EPR_LIMIT end
		p_epr_st[n]:set(epr > lim and 1 or 0)
		local rf = p_rfrac:get(); if rf <= 0.05 then rf = 1 end      -- thrust rating (ESD mode)
		p_epr_cmd[n]:set(epr_of_n1(25 + 75 * rf * math.max(0, math.min(1, p_thr[n]:get()))))
		ff_tot = ff_tot + math.max(0, p_ff[n]:get()) * KG_TO_LB
	end
	p_any_rpm:set(any and 1 or 0)
	ff_tot = math.floor(ff_tot / 10 + 0.5) * 10
	p_ffk:set(math.floor(ff_tot / 1000)); p_ffr:set(ff_tot % 1000)

	-- CFG page
	local spl, flaps, wow = p_spl:get(), p_flaps:get(), p_wow:get() > 0.5
	local mode = 0
	local detent = math.floor(p_detent:get() + 0.5)      -- 0 UP, 1 0/EXT, 2 1/2, 3 3/4, 4 FULL
	if spl > 0.05 then mode = wow and 1 or (detent >= 3 and 3 or 2) end
	p_spmode:set(mode)
	p_ftext:set(detent >= 2 and detent - 1 or 0)
	p_findex:set(math.floor(p_fidx_set:get() + 0.5))
	p_slats:set(p_slatpos:get() > 0.5 and 1 or 0)
	local g = p_gear:get()
	p_gst:set(g > 0.99 and 2 or (g > 0.01 and 1 or 0))

	local heat = wow and (p_brake:get() * math.max(0, p_ias:get()) * 0.15) or 0   -- degC/s
	brake_t = brake_t + heat * DT - (brake_t - AMBIENT_C) * DT / 600
	for i = 1, 12 do p_bt[i]:set(math.floor(brake_t + 0.5)) end
	p_bt_max:set(math.floor(brake_t + 0.5))          -- the hottest brake (ENG formats)
end

need_to_be_closed = false
