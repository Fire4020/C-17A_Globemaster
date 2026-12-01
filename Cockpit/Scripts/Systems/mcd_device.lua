dofile(LockOn_Options.script_path .. "command_defs.lua")
dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.script_path .. "Systems/mcd_charset.lua")
local TOLD = dofile(LockOn_Options.script_path .. "Systems/mcd_told.lua")
local FPL  = dofile(LockOn_Options.script_path .. "Systems/mcd_fpl.lua")
local COMM = dofile(LockOn_Options.script_path .. "Systems/mcd_comm.lua")
local WB   = dofile(LockOn_Options.script_path .. "Systems/mcd_wb.lua")
local SKEP = dofile(LockOn_Options.script_path .. "Systems/mcd_ske.lua")
local NAV  = dofile(LockOn_Options.script_path .. "Systems/mcd_nav.lua")

local dev = GetSelf()
local DT  = 0.1
local crew = dofile(LockOn_Options.script_path .. "Systems/crew_share.lua")
make_default_activity(DT)

local CMD = {}                                      -- command -> {head, key}
local HEAD_BASE = {0, 100, 120, 140}
for h = 1, 4 do
	for i = 1, 18 do
		local c = device_commands["Button_" .. (HEAD_BASE[h] + i)]
		CMD[c] = {h, i}
		dev:listen_command(c)
	end
end
local FWDAFT = {[device_commands.Button_90] = 1, [device_commands.Button_91] = 2}   -- MCK side
local BRT = {}
for h = 1, 4 do
	local c = device_commands["Button_" .. (91 + h)]
	BRT[c] = h
	dev:listen_command(c)
end
for c in pairs(FWDAFT) do dev:listen_command(c) end
local CMD_FD = device_commands.Button_96            -- flight director on / off (key binding)
dev:listen_command(CMD_FD)
-- MCK keys: Button_30 + (n - 1)
MCK_KEYS = {"DIRECT", "PROG", "FLTPLN", "PRFM", "SKEXMIT", "EXEC", "SECPLN", "TOLD", "POSFIX", "MENU",
            "HFCC", "EMCON", "SCZERO", "MINUS", "PLUS"}
for c in ("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"):gmatch(".") do MCK_KEYS[#MCK_KEYS + 1] = c end
for _i, k in ipairs({"DOT", "PLUS_MINUS", "SP", "DEL", "SLASH", "CLR"}) do MCK_KEYS[#MCK_KEYS + 1] = k end
local MCK = {}                                      -- command -> {side, key name}
for n, name in ipairs(MCK_KEYS) do
	for side, base in ipairs({29, 299}) do
		local c = device_commands["Button_" .. (base + n)]
		MCK[c] = {side, name}
		dev:listen_command(c)
	end
end
local kbd = {1, 3}
local AFT_MCDS = {1, 3}
local wb_stat_prev = nil
local knob = {1, 1, 1, 1}
local knob_synced = false

local P = {}
local function out(name, v)
	P[name] = P[name] or get_param_handle(name)
	P[name]:set(v)
end
local p_bus = {get_param_handle("BUS_AV_AC_2"), get_param_handle("BUS_AV_AC_3")}
local function bus_ok(h) return p_bus[(h <= 2) and 1 or 2]:get() > 0.5 end
local function head_on(h) return bus_ok(h) and knob[h] > 0.02 end
local LN_DIM = math.log(1 - 21 / 255)       -- one dark layer (materials.lua mfd_dim)
local BRT_MIN = 0.18
local function dim_steps(b)                         -- brightness 0..1 -> dark layers 0..20
	if b <= 0.0 then return 20 end
	return math.max(0, math.min(20, math.floor(math.log(b) / LN_DIM + 0.5)))
end

local MSN1, MSN2, COMM1, SKE, SUMMARY, MSN_INIT, IRS = 1, 2, 3, 4, 5, 6, 7
local IRS2 = 17
local RADIO, PRESETS = 90, 91
local TCAS_PG = 92
local tcas_sel, tcas_alt_act, tcas_zone = 1, 0, 0     -- TCAS MODES: TA/RA, RELATIVE, NORM
local tcas_test = 0
local WT_CG = 100
local INDEX = 40
local DTC_PAGE = 60
local TOLD_INDEX, TOLD_INIT1, TOLD_INIT2, TO_DATA, LDG_DATA = 70, 71, 72, 73, 74
local LEGS, WPT_DATA = 80, 81
local AD_PG, AD_PG2, AD_PG3 = 82, 83, 84
local FIX_PG, PROG_PG, DEPARR_PG, HOLD_PG, VNAV_PG = 44, 48, 49, 52, 54
local OPT_PG = 56                                   -- FLT PLN OPTIONS (INDEX 6R)
local FUEL_PG, APP_PG, SEC_PG, PRF_PG = 25, 28, 45, 50     -- MSN 5L, MSN 2R, INDEX 5L, INDEX 4R
local TX_PAGES = {[LEGS] = true, [WPT_DATA] = true, [AD_PG] = true, [AD_PG2] = true, [AD_PG3] = true, [FIX_PG] = true, [PROG_PG] = true, [HOLD_PG] = true, [VNAV_PG] = true,
                  [DEPARR_PG] = true, [25] = true, [28] = true, [45] = true}
local FKEY_PAGE = {DIRECT = 80, PROG = 48, FLTPLN = 80, PRFM = 50, SECPLN = 45, TOLD = 70, POSFIX = 44,
                   MENU = 40}
local PROG2_PG = 119                                -- PROGRESS 2 (UP / DOWN from PROGRESS)
local TOLD_CFG, TOLD_PERF = 75, 77                  -- STD / NON-STD CONFIG, PERF FACTORS
local TOLD_LOOP = {71, 72, 74}                      -- T/O DATA 1, TOLD DATA 2, LANDING DATA 3

-- scratchpad
local scratch, scratch_msg = "", nil
local function scratch_text() return scratch_msg or scratch end

local dtc_stat, dtc_wait, dtc_gen0 = 0, 0, 0
local function pnum(name) return tonumber(get_param_handle(name):get()) or 0 end
local function dtc_load()
	local cnc = GetDevice and GetDevice(devices.CNC_LEFT)
	if not cnc then dtc_stat = 3; return end
	dtc_gen0 = pnum("DTC_GEN")
	get_param_handle("DTC_LOADED"):set(0)
	local ok = pcall(function() cnc:SetCommand(device_commands.Button_61, 1) end)
	dtc_stat, dtc_wait = ok and 1 or 3, 0
end
local function dtc_update()
	if dtc_stat ~= 1 then return end
	dtc_wait = dtc_wait + DT
	local efm = pnum("EFM_ACTIVE") > 0.5
	if (efm and pnum("DTC_GEN") > dtc_gen0 and pnum("DTC_LUA_ACK") >= pnum("DTC_GEN"))
	   or (not efm and pnum("DTC_LOADED") > 0.5) then
		dtc_stat = 2
	elseif dtc_wait > 5 then
		dtc_stat = 3                                  -- nothing came back (CNC off / booting?)
	end
end
local page, mode, back = INDEX, "MSN", INDEX         -- the MCD starts on INDEX
local H = {}
for h = 1, 4 do H[h] = {page = INDEX, mode = "MSN", back = INDEX, scratch = "", msg = nil} end
local cur = 1
local function with_head(h, fn)
	cur = h
	page, mode, back, scratch, scratch_msg = H[h].page, H[h].mode, H[h].back, H[h].scratch, H[h].msg
	fn()
	H[h].page, H[h].mode, H[h].back, H[h].scratch, H[h].msg = page, mode, back, scratch, scratch_msg
end
local ovht = true
local ske_msg_prev = 0

local function go(p, from) back = from or page; page = p end
local function index_page() return (page == SUMMARY) and COMM1 or INDEX end

local function key(k)
	if     k == 14 then mode = "MSN";  go(MSN1)
	elseif k == 13 then mode = "COMM"; go(SUMMARY)
	elseif k == 15 then mode = "SKE";  go(SKEP.last)
	elseif k == 18 then go(index_page())
	elseif k == 16 or k == 17 then
		local dir = (k == 16) and -1 or 1
		local tl
		for i, p in ipairs(TOLD_LOOP) do if p == page then tl = TOLD_LOOP[(i - 1 + dir) % 3 + 1] end end
		if tl then page = tl
		elseif NAV.steps(page) then page = NAV.step(page, dir)
		elseif page == COMM1 then go(NAV.COMM2, COMM1)
		elseif page == PROG_PG then page = PROG2_PG elseif page == PROG2_PG then page = PROG_PG
		elseif page == MSN1 then page = MSN2 elseif page == MSN2 then page = MSN1
		elseif page == LEGS then FPL.page_step(dir)
		elseif page == SEC_PG then FPL.sec_step(dir)
		elseif page == WPT_DATA then FPL.sel_step(dir)
		elseif page == AD_PG or page == AD_PG2 or page == AD_PG3 then                         -- 1/3 - 2/3 - 3/3
			page = AD_PG + (page - AD_PG + dir) % 3
		elseif page == IRS then page = IRS2 elseif page == IRS2 then page = IRS
		elseif page == RADIO or page == PRESETS then COMM.step(page, dir)
		elseif SKEP.is_ske(page) then page = SKEP.step(page, dir) end
	elseif NAV.is_page(page) then
		local r = NAV.lsk(page, k, scratch_text() == "DELETE" and "DELETE" or scratch)
		if r == "ok" then scratch, scratch_msg = "", nil
		elseif r == "bad" then scratch_msg = "INVALID ENTRY"
		elseif r == "back" then page = back
		elseif type(r) == "number" then go(r, page) end
	elseif page == PROG2_PG then
		if k == 12 then page = back end
	elseif SKEP.is_ske(page) then
		local r = SKEP.lsk(page, k, scratch_text() == "DELETE" and "DELETE" or scratch)
		if r == "ok" then scratch, scratch_msg = "", nil
		elseif r == "bad" then scratch_msg = "INVALID ENTRY"
		elseif type(r) == "number" then go(r, page) end
	elseif page == RADIO or page == PRESETS then
		local r = COMM.lsk(page, k, scratch_text() == "DELETE" and "DELETE" or scratch)
		if r == "ok" then scratch, scratch_msg = "", nil
		elseif r == "bad" then scratch_msg = "INVALID ENTRY"
		elseif r == "radio" then scratch, scratch_msg = "", nil; go(RADIO, back)
		elseif r == "presets" then go(PRESETS, page)
		elseif r == "index" then go(COMM1, page)
		elseif r == "back" then page = back end
	elseif page >= WT_CG and page <= WT_CG + 4 then
		local r = WB.lsk(page, k, scratch_text() == "DELETE" and "DELETE" or scratch)
		if r == "ok" then scratch, scratch_msg = "", nil
		elseif r == "bad" then scratch_msg = "INVALID ENTRY"
		elseif r == "back" then page = back
		elseif type(r) == "number" then go(r, page) end
	elseif page == TOLD_INIT1 or page == TOLD_INIT2 or page == TOLD_CFG or page == TOLD_PERF then
		local r = TOLD.lsk(page, k, scratch_text() == "DELETE" and "DELETE" or scratch)
		if r == "ok" then scratch, scratch_msg = "", nil
		elseif r == "bad" then scratch_msg = "INVALID ENTRY"
		elseif type(r) == "number" then go(r, page)
		elseif page == TOLD_CFG or page == TOLD_PERF then
			if k == 12 then page = back end
		elseif k == 6 then go((page == TOLD_INIT2) and TOLD_INIT1 or TO_DATA, page)
		elseif k == 12 then go(LDG_DATA, page) end
	elseif page == TOLD_INDEX then
		if k == 1 then go(TOLD_INIT1, TOLD_INDEX) elseif k == 2 then go(TOLD_INIT2, TOLD_INDEX)
		elseif k == 3 then go(LDG_DATA, TOLD_INDEX) elseif k == 4 then go(TO_DATA, TOLD_INDEX)
		elseif k >= 7 then                              -- 1R-6R: ICAO/RWY slots (mcd_told.lua)
			local r = TOLD.slot_lsk(k - 6, scratch_text() == "DELETE" and "DELETE" or scratch)
			if r == "ok" then scratch, scratch_msg = "", nil
			elseif r == "bad" then scratch_msg = "INVALID ENTRY" end
		end
	elseif page == TO_DATA then
		if k == 6 then go(TOLD_INIT1, TO_DATA) elseif k == 12 then go(LDG_DATA, TO_DATA) end
	elseif page == LDG_DATA then
		TOLD.lsk(page, k, "")                            -- 1L / 1R: 3/4 or FULL flaps
		if k == 6 then go(TOLD_INIT1, LDG_DATA) elseif k == 12 then go(TO_DATA, LDG_DATA) end
	elseif page == LEGS or page == WPT_DATA or page == AD_PG or page == AD_PG2 or page == AD_PG3 or page == FIX_PG or page == HOLD_PG or page == DEPARR_PG
	       or page == VNAV_PG or page == PROG_PG or page == FUEL_PG or page == APP_PG or page == SEC_PG
	       or page == PRF_PG then
		local sp = scratch_text() == "DELETE" and "DELETE" or scratch
		local r
		if page == LEGS then r = FPL.legs_lsk(k, sp)
		elseif page == WPT_DATA then r = FPL.wpt_lsk(k)
		elseif page == AD_PG then r = FPL.ad_lsk(k, sp)
		elseif page == AD_PG2 then r = FPL.ad2_lsk(k, sp)
		elseif page == AD_PG3 then r = FPL.ad3_lsk(k, sp)
		elseif page == FIX_PG then r = FPL.fix_lsk(k, sp)
		elseif page == HOLD_PG then r = FPL.hold_lsk(k, sp)
		elseif page == DEPARR_PG then r = FPL.da_lsk(k, sp)
		elseif page == VNAV_PG then r = FPL.vnav_lsk(k, sp)
		elseif page == FUEL_PG then r = FPL.fuel_lsk(k, sp)
		elseif page == APP_PG then r = FPL.app_lsk(k, sp)
		elseif page == SEC_PG then r = FPL.sec_lsk(k, sp)
		elseif page == PRF_PG then r = FPL.prf_lsk(k, sp) end
		if r == "ok" then scratch, scratch_msg = "", nil
		elseif r == "bad" then scratch_msg = "INVALID ENTRY"
		elseif r == "wpt" then go(WPT_DATA, LEGS)
		elseif r == "ad" then go(AD_PG, LEGS)
		elseif type(r) == "number" then scratch, scratch_msg = "", nil; go(r, page)
		elseif page == WPT_DATA and k == 6 then go(LEGS, WPT_DATA)
		elseif page == PROG_PG and k == 6 then go(VNAV_PG, PROG_PG)
		elseif k == 12 then page = back end
	elseif page == INDEX then                          -- INDEX menu
		if k == 6 then go(DTC_PAGE, INDEX)
		elseif k == 7 then go(LEGS, INDEX)              -- FLT PLN>
		elseif k == 11 then go(TOLD_INDEX, INDEX)       -- TOLD>
		elseif k == 12 then go(OPT_PG, INDEX)           -- FPL OPTS>
		elseif k == 1 then mode = "COMM"; go(COMM1)
		elseif k == 2 then mode = "MSN"; go(MSN1)
		elseif k == 3 then mode = "SKE"; go(SKEP.last)
		elseif k ~= 6 and k ~= 12 then go(40 + k, INDEX) end
	elseif page == OPT_PG then                         -- FLT PLN OPTIONS
		local sp = scratch_text() == "DELETE" and "DELETE" or scratch
		local r = FPL.opt_lsk(k, sp)
		if r == "ok" then scratch, scratch_msg = "", nil
		elseif r == "bad" then scratch_msg = "INVALID ENTRY"
		elseif k == 6 then go(LEGS, OPT_PG)
		elseif k == 12 then page = back end
	elseif page == MSN2 then
		local to = ({[1] = DTC_PAGE, [2] = NAV.EMIT1, [3] = NAV.TACADF, [4] = NAV.MAGVAR,
		             [7] = NAV.CEMIT, [8] = NAV.IFF, [9] = TOLD_PERF})[k]
		if to then go(to, MSN2) end
	elseif page == DTC_PAGE and k == 6 then
		dtc_load()
	elseif page == MSN1 then                           -- MSN INDEX 1 items
		if k == 1 then go(MSN_INIT, MSN1)
		elseif k == 2 then go(IRS, MSN1)
		elseif k == 3 then go(LEGS, MSN1)                -- <ROUTE DATA
		elseif k == 4 then go(WT_CG, MSN1)               -- <WT-CG
		elseif k == 7 then go(TOLD_INDEX, MSN1)          -- TOLD MENU>
		elseif k <= 12 then go(20 + k, MSN1) end
	elseif page == TCAS_PG then                        -- TCAS MODES
		if k == 1 then tcas_sel = (tcas_sel == 1) and 2 or 1
		elseif k == 2 then tcas_alt_act = 1 - tcas_alt_act
		elseif k == 3 then tcas_zone = (tcas_zone + 1) % 3
		elseif k == 5 then tcas_test = tcas_test + 1        -- TEST (Systems/tcas.lua)
		elseif k == 6 then go(COMM1, TCAS_PG)
		elseif k == 12 then page = back end
	elseif page == COMM1 then
		if k == 4 then go(TCAS_PG, COMM1)
		elseif k <= 3 then COMM.radio = 2 * k - 1; go(RADIO, COMM1)   -- COM 1 / UHF / HF 1
		elseif k == 6 then COMM.quick()
		elseif k >= 7 then COMM.radio, COMM.pre_pg = k - 6, 1; go(PRESETS, COMM1) end
	elseif page == SUMMARY then                        -- the LSK beside a radio
		local row = (k - 1) % 6 + 1
		if row <= 3 then COMM.radio = 2 * row - ((k <= 6) and 1 or 0); go(RADIO, SUMMARY) end
	elseif page == IRS and k == 6 then
		ovht = not ovht
	elseif page == IRS and k ~= 12 then                -- IRS: confirm position / select mode
		local irs = GetDevice and GetDevice(devices.IRS)
		local b = (k <= 5) and (10 + k) or (20 + k - 6)
		if irs then pcall(function() irs:SetCommand(device_commands["Button_" .. b], 1) end) end
	elseif k == 12 and page ~= MSN2 and page ~= SKE and page ~= COMM1 then   -- 6R RETURN>
		page = back
	end
end

-- MCK keyboard
local function mck(name)
	if FKEY_PAGE[name] then go(FKEY_PAGE[name]); return end
	if name == "EXEC" then FPL.exec(); return end
	if name == "HFCC" then mode = "COMM"; COMM.radio = 5; go(RADIO); return end
	if name == "EMCON" then NAV.emcon_all(1); go(NAV.EMIT1); return end
	if name == "SCZERO" then scratch_msg = "ZEROIZED"; return end
	if name == "SKEXMIT" then return end
	if name == "CLR" then
		if scratch_msg then scratch_msg = nil else scratch = scratch:sub(1, -2) end
		return
	end
	scratch_msg = nil
	if name == "DEL" then
		if scratch == "" then scratch_msg = "DELETE" else scratch = scratch:sub(1, -2) end
		return
	end
	if name == "PLUS_MINUS" then
		if scratch:sub(1, 1) == "-" then scratch = "+" .. scratch:sub(2)
		elseif scratch:sub(1, 1) == "+" then scratch = "-" .. scratch:sub(2)
		else scratch = "-" .. scratch end
		scratch = scratch:sub(1, MCD_SCRATCH_LEN)
		return
	end
	local ch = ({DOT = ".", SLASH = "/", SP = " ", MINUS = "-", PLUS = "+"})[name] or name
	if #ch == 1 and #scratch < MCD_SCRATCH_LEN then scratch = scratch .. ch end
end

local clr_hold = {}                                     -- keyboard side -> {t held (s), head}
function SetCommand(command, value)
	crew.touch()
	if BRT[command] then
		knob[BRT[command]] = math.max(0, math.min(1, value))
		return
	end
	local mk = MCK[command]
	if mk and mk[2] == "CLR" then
		if value <= 0 then clr_hold[mk[1]] = nil; return end
		clr_hold[mk[1]] = {t = 0, h = kbd[mk[1]]}
	end
	if value <= 0 then return end                   -- act on the press
	if command == CMD_FD then FPL.fd_toggle(); return end
	if FWDAFT[command] then                         -- keyboard: bottom (AFT) <-> top (FWD) MCD
		local side = FWDAFT[command]
		local h0 = (side == 1) and 1 or 3
		kbd[side] = (kbd[side] == h0) and h0 + 1 or h0
		return
	end
	local c, m = CMD[command], MCK[command]
	local h = c and c[1] or (m and kbd[m[1]])
	if not h or not head_on(h) then return end
	with_head(h, function()
		if c then
			key(c[2])
			-- DELETE is for the entry LSKs; a page change drops it
			if scratch_msg == "DELETE" and page ~= TOLD_INIT1 and page ~= TOLD_INDEX and page ~= OPT_PG and not TX_PAGES[page] then scratch_msg = nil end
		else
			mck(m[2])
		end
	end)
	out("MCD_" .. h .. "_PAGE", H[h].page)
end

-- live data
local function try(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, a, b, c = pcall(fn, ...)
	if ok then return a, b, c end
	return nil
end
local date_dmy = nil                                   -- mission start date
do
	local d = LockOn_Options and LockOn_Options.date
	if type(d) == "table" and d.year and d.month and d.day then
		date_dmy = {d.day, d.month, d.year}
	end
end
local function split(v)                                -- |deg| -> d, m, s (0.1), md (0.1)
	v = math.abs(v)
	local d = math.floor(v)
	local m_total = (v - d) * 60
	local md = math.floor(m_total * 10 + 0.5) / 10
	local dmd = d
	if md >= 60 then md = md - 60; dmd = d + 1 end
	local tsec = math.floor((v - d) * 36000 + 0.5)      -- tenths of a second
	local m, s = math.floor(tsec / 600), (tsec % 600) / 10
	local dd = d
	if m >= 60 then m = 0; dd = d + 1 end
	return dd, m, s, md, dmd
end
local function update_live()
	local t = try(get_absolute_model_time) or try(get_model_time)
	if t then
		local days = math.floor(t / 86400)
		local s = t % 86400
		local h, mi, se = math.floor(s / 3600), math.floor(s % 3600 / 60), math.floor(s % 60)
		out("MCD_GMT", h * 10000 + mi * 100 + se)
		if date_dmy then
			local tm = try(os.time, {year = date_dmy[3], month = date_dmy[2], day = date_dmy[1] + days, hour = 12})
			local dt = tm and try(os.date, "*t", tm)
			if dt then
				out("MCD_DATE", dt.day * 10000 + dt.month * 100 + dt.year % 100)
				out("MCD_DATE_OK", 1)
			end
		end
	end
	-- present position
	local sd = try(get_base_data)
	local x, y, z
	if sd and sd.getSelfCoordinates then x, y, z = try(sd.getSelfCoordinates, sd) end
	local geo = x and try(lo_to_geo_coords, x, z)
	local lat = type(geo) == "table" and (geo.lat or geo[1])
	local lon = type(geo) == "table" and (geo.lon or geo[2])
	if lat and lon then
		local d, m, s, md, dmd = split(lat)
		out("MCD_LAT_N", lat >= 0 and 1 or 0); out("MCD_LAT_D", d); out("MCD_LAT_M", m)
		out("MCD_LAT_S", s); out("MCD_LAT_MD", md); out("MCD_LAT_DMD", dmd)
		d, m, s, md, dmd = split(lon)
		out("MCD_LON_E", lon >= 0 and 1 or 0); out("MCD_LON_D", d); out("MCD_LON_M", m)
		out("MCD_LON_S", s); out("MCD_LON_MD", md); out("MCD_LON_DMD", dmd)
		out("MCD_POS_OK", 1)
	end
end

local FPL_KEYS  = {"rt", "active", "from", "mod", "legs_pg", "sel", "fd_on", "crz_alt", "des_angle", "hold", "hold_in",
                   "fix", "da", "opt", "reserve", "mins", "sec", "sec_pg", "ils_sel", "past_end"}
local TOLD_KEYS = {"act", "antiskid", "gwt", "hdg_man", "len_man", "oat", "pa", "rating", "rcr", "rev", "rwy_hdg",
                   "rwy_len", "sel", "slope", "slope_man", "slots", "wind_dir", "wind_kt",
                   "eng_inop", "spoilers", "brakes_cap", "wing_ai", "ldg_full", "drag_index", "ff_factor", "togw_pen",
                   "eocs", "man"}
local WB_KEYS   = {"oper", "pay", "ldg_fuel", "show_ldg"}
local COMM_KEYS = {"pre_pg", "radio"}
crew.channel(6,
	function()
		return {H = H, kbd = kbd, knob = knob, tcas = {tcas_sel, tcas_alt_act, tcas_zone}, ovht = ovht,
		        fpl = crew.pick(FPL, FPL_KEYS), told = crew.pick(TOLD, TOLD_KEYS), wb = crew.pick(WB, WB_KEYS),
		        comm = crew.pick(COMM, COMM_KEYS), ske = SKEP.last, nav = NAV.state()}
	end,
	function(t)
		if type(t.H) == "table" then
			for h = 1, 4 do
				local s = t.H[h]
				if type(s) == "table" and type(s.page) == "number" then
					H[h].page, H[h].mode, H[h].back = s.page, s.mode or H[h].mode, s.back or s.page
					H[h].scratch, H[h].msg = (type(s.scratch) == "string") and s.scratch or "", (type(s.msg) == "string") and s.msg or nil
					out("MCD_" .. h .. "_PAGE", H[h].page)
				end
			end
		end
		if type(t.kbd) == "table" then
			if t.kbd[1] == 1 or t.kbd[1] == 2 then kbd[1] = t.kbd[1] end
			if t.kbd[2] == 3 or t.kbd[2] == 4 then kbd[2] = t.kbd[2] end
		end
		if type(t.knob) == "table" then
			for h = 1, 4 do
				local v = t.knob[h]
				if type(v) == "number" and math.abs(v - knob[h]) > 0.001 then
					knob[h] = math.max(0, math.min(1, v))
					crew.move(dev, device_commands["Button_" .. (91 + h)], knob[h])
				end
			end
		end
		if type(t.tcas) == "table" then
			tcas_sel, tcas_alt_act, tcas_zone = t.tcas[1] or tcas_sel, t.tcas[2] or tcas_alt_act, t.tcas[3] or tcas_zone
		end
		if type(t.ovht) == "boolean" then ovht = t.ovht end
		crew.take(FPL, t.fpl, FPL_KEYS)
		crew.take(TOLD, t.told, TOLD_KEYS)
		crew.take(WB, t.wb, WB_KEYS)
		crew.take(COMM, t.comm, COMM_KEYS)
		if type(t.ske) == "number" then SKEP.last = t.ske end
		NAV.restore(t.nav)
	end)

function post_initialize()
	page, mode, back = INDEX, "MSN", INDEX
	for h = 1, 4 do
		H[h] = {page = INDEX, mode = "MSN", back = INDEX, scratch = "", msg = nil}
		out("MCD_" .. h .. "_PAGE", INDEX)
		out("MCD_" .. h .. "_POWER", 0)
	end
end

function update()
	crew.update()
	for side, c in pairs(clr_hold) do               -- CLR held 1 s: the whole scratchpad
		c.t = c.t + DT
		if c.t >= 1.0 and not c.done then
			c.done = true
			if head_on(c.h) then with_head(c.h, function() scratch, scratch_msg = "", nil end) end
		end
	end
	if not knob_synced then
		knob_synced = true
		for h = 1, 4 do dev:performClickableAction(device_commands["Button_" .. (91 + h)], knob[h], false) end
	end
	dtc_update()
	for h = 1, 4 do
		local m = "MCD_" .. h .. "_"
		out(m .. "POWER", head_on(h) and 1 or 0)
		out(m .. "DIM", dim_steps(BRT_MIN + (1 - BRT_MIN) * knob[h]))   -- knob above OFF: MIN .. MAX
		out(m .. "KBD", (kbd[1] == h or kbd[2] == h) and 1 or 0)
		out(m .. "OVHT", ovht and 1 or 0)
		out(m .. "DTC_STAT", dtc_stat)
	end
	out("MCK_L_TARGET", kbd[1]); out("MCK_R_TARGET", kbd[2])
	out("TCAS_SEL", tcas_sel); out("TCAS_ALT_ACT", tcas_alt_act); out("TCAS_ZONE", tcas_zone)
	out("TCAS_TEST", tcas_test)
	TOLD.parse_sel = TOLD.parse_sel or FPL.told_parse
	TOLD.db = FPL.told_runway(TOLD.sel)              -- TOLD's runway (Systems/mcd_fpl.lua)
	TOLD.publish(out)
	WB.publish(out)
	COMM.publish(out)
	SKEP.publish(out)
	NAV.update(DT)
	NAV.publish(out)
	if SKEP.is_ske(H[cur].page) then SKEP.last = H[cur].page end
	do
		local m = tonumber(get_param_handle("SKE_MSG"):get()) or 0
		if m ~= ske_msg_prev and m > 0 then
			for _i, h in ipairs(AFT_MCDS) do
				if not H[h].msg then H[h].msg = (m == 1) and "CHANGE MASTER" or "NO SKE" end
			end
		end
		ske_msg_prev = m
	end
	if not TOLD.gwt then out("TOLD_IN_GWT_MAN", 1); out("TOLD_IN_GWT", WB.to_gwt / 1000) end
	out("TOLD_GWT_SRC", TOLD.gwt and 2 or 1)
	do
		local gw = TOLD.gwt and TOLD.gwt * 1000 or WB.to_gwt
		out("TOLD_LIMIT", (gw > WB.MAX_TOW) and 1 or ((WB.stat ~= 0) and 2 or 0))
		if WB.stat ~= wb_stat_prev and WB.stat ~= 0 and wb_stat_prev ~= nil then
			for _i, h in ipairs(AFT_MCDS) do
				if not H[h].msg then H[h].msg = WB.STAT_TEXT[WB.stat] or "CHECK WT-CG" end
			end
		end
		wb_stat_prev = WB.stat
	end
	do  -- derived TOLD values for the pages
		local function g(n) return tonumber(get_param_handle(n):get()) or 0 end
		out("TOLD_XW_ABS", math.abs(g("TOLD_XW")))
		local rl = g("TOLD_IN_RWY_LEN")
		out("TOLD_TO_EXCESS", rl - g("TOLD_TO_50"))
		out("TOLD_REFUSAL_OK", (rl > 0 and g("TOLD_TO_REFUSAL") > 0) and 1 or 0)
	end
	FPL.update(out)
	if FPL.msg then                                     -- FMS messages (UNABLE NEXT ALT): AFT MCDs
		for _i, h in ipairs(AFT_MCDS) do if not H[h].msg then H[h].msg = FPL.msg end end
		FPL.msg = nil
	end
	-- text cells, each MCD: scratchpad and the page's name rows
	for h = 1, 4 do
		local m = "MCD_" .. h .. "_"
		local sp = mcd_encode_chr(H[h].msg or H[h].scratch, MCD_SCRATCH_LEN)
		for i = 1, MCD_SCRATCH_LEN do out(m .. "SP_" .. i, sp[i]) end
		out(m .. "TXON", TX_PAGES[H[h].page] and 1 or 0)
		local tr = (H[h].page == TOLD_INIT1 and TOLD.db) and TOLD.db.label or ""
		tr = string.rep(" ", MCD_TXR_LEN - #tr) .. tr
		local tc = mcd_encode_chr(tr, MCD_TXR_LEN)
		for i = 1, MCD_TXR_LEN do out(m .. "TXR_" .. i, tc[i]) end
		local rows = FPL.rows(H[h].page)
		for r = 1, MCD_TEXT_ROWS do
			local t = mcd_encode_chr(rows[r] or "", MCD_TEXT_LEN)
			for i = 1, MCD_TEXT_LEN do out(m .. "TX_" .. r .. "_" .. i, t[i]) end
		end
	end
	out("MCD_FLAP_INDEX", tonumber(get_param_handle("FLAP_INDEX_SET"):get()) or 0)
	update_live()
end

need_to_be_closed = false
