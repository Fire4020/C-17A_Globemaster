-- C-17A CNC's (Communication/Navigation Control panels), the AMLCD version of
dofile(LockOn_Options.script_path .. "command_defs.lua")
dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.script_path .. "Systems/mcd_charset.lua")      -- mcd_chr: one-element "%c" text cells

local dev = GetSelf()
local DT  = 0.05
make_default_activity(DT)
local crew = dofile(LockOn_Options.script_path .. "Systems/crew_share.lua")

local CMD = {}                                         -- command -> {n (41 .. 72), panel}
for i = 41, 72 do
	for pn, base in ipairs({0, 120}) do
		local c = device_commands["Button_" .. (i + base)]
		CMD[c] = {i, pn}; dev:listen_command(c)
	end
end
local MCD_NAV = {}                                     -- MCD NAV / IFF pages: Button_201 .. 206
for i = 201, 206 do
	local c = device_commands["Button_" .. i]
	MCD_NAV[c] = i; dev:listen_command(c)
end
local MCD_CMD = {}                                     -- MCD radio pages: Button_101 .. 158
for i = 101, 158 do
	if i % 10 >= 1 and i % 10 <= 8 then
		local c = device_commands["Button_" .. i]
		MCD_CMD[c] = i; dev:listen_command(c)
	end
end
local RADIO_ORDER = {"COM1", "COM2", "UHF", "VHF", "HF1", "HF2"}
local comm_sync_mhz = nil
local presets_dirty = true

-- helpers
local P = {}
local function out(name, v)
	P[name] = P[name] or get_param_handle(name)
	P[name]:set(v)
end
local function pnum(name)
	P[name] = P[name] or get_param_handle(name)
	return tonumber(P[name]:get()) or 0
end
local function wrap(v, lo, hi)
	local span = hi - lo + 1
	return lo + ((v - lo) % span + span) % span
end

-- systems
local function com(title, act, stby, lo, hi, outer, inner, guard)
	return {kind = "com", title = title, act = act, stby = stby, lo = lo, hi = hi,
	        outer = outer, inner = inner, guard = guard, presets = {},
	        stby_ch = nil, act_ch = nil, sql = true, grd = false, pwr = true}
end
local R = {
	COM1 = com("COM1", 118250, 126400, 30000, 399975, 1000, 25, nil),
	COM2 = com("COM2", 121500, 124300, 30000, 399975, 1000, 25, nil),
	UHF  = com("UHF",  243000, 251000, 225000, 399975, 1000, 25, 243000),
	VHF  = com("VHF",   40000,  30000,  30000,  87975, 1000, 25, 40500),
	HF1  = com("HF1",   11175,   8992,   2000,  29999, 1000,  1, nil),
	HF2  = com("HF2",    6739,   4724,   2000,  29999, 1000,  1, nil),
	NAV1 = {kind = "nav", act = 110300, stby = 113900, mls = false, act_mls = false,
	        mls_ch = 500, act_mls_ch = 500, crs = 0},
	NAV2 = {kind = "nav", act = 109500, stby = 112000, mls = false, act_mls = false,
	        mls_ch = 500, act_mls_ch = 500, crs = 0},
	TAC  = {kind = "tac", act = 71, stby = 29, y = false, act_y = false, mode = 2, crs = 0, off = false},  -- mode 1 REC 2 T/R 3 A/REC 4 AT/R
	ADF  = {kind = "adf", act = 375, stby = 1000, ant = false, off = false},
	IFF  = {kind = "iff", act = 4543, stby = 3703, m1_act = 43, m1_stby = 21,   -- M1: 2 digits (0-7, 0-3)
	        standby = true, emerg = false, view = "M3A"},
}
R.HF1.sql_level, R.HF2.sql_level = 0, 0                -- HF squelch: 0 off, 1 LO, 2 MED, 3 HI
R.HF1.sql, R.HF2.sql = false, false
R.UHF.df = false
R.COM1.e833, R.COM2.e833 = false, false
R.HF1.mute, R.HF2.mute = false, false

local sel        = "COM1"                             -- the panel being worked on's selection
local PFX        = "CNC_"                             -- ... and its display parameter prefix
local ident_time = 0                                   -- seconds of IFF IDENT left (20 s)
local MODE_NUM = {COM1 = 1, COM2 = 2, UHF = 3, VHF = 4, HF1 = 5, NAV1 = 6, TAC = 7, ADF = 8,
                  HF2 = 10, NAV2 = 11}

-- power, boot, lamp test
local BOOT_AMBER, BOOT_BLANK = 1.5, 6.0
local p_ac        = get_param_handle("LEFT_AC_BUS")
local p_xfer      = get_param_handle("XFER_BUS_POWER")
local p_nvg_mode  = get_param_handle("LIGHT_NVG_MODE")
local NVG_BRT     = 0.3
local DIM_LAYERS  = 30
local p_av_dc3    = get_param_handle("BUS_AV_DC_3")
local p_wacs_test = get_param_handle("WACS_TEST")
local RADIO_BUS = {COM1 = "BUS_BATT", COM2 = "BUS_AV_DC_3", UHF = "BUS_AV_DC_2", VHF = "BUS_DC_XFER",
                   HF1 = "BUS_AV_AC_2", HF2 = "BUS_AV_AC_3"}
local radio_bus_h, radio_bus_sig = {}, nil
local function radio_bus(key)
	local name = RADIO_BUS[key]
	if not name then return true end
	radio_bus_h[key] = radio_bus_h[key] or get_param_handle(name)
	return (tonumber(radio_bus_h[key]:get()) or 0) > 0.5
end
local TEST_SQUARES, TEST_FILL_TIME = 11 * 9, 2.0
local function panel(pfx, bus)
	return {pfx = pfx, bus = bus, sel = "COM1", switched_on = true, up_held = false, brt = 1.0,
	        down_held = nil, powered = nil, boot_time = 0, boot_state = 0, test_fill = 0}
end
local PANELS = {
	panel("CNC_",  function() return p_ac:get() > 0.5 or p_xfer:get() > 0.5 end),   -- pilot
	panel("CNCR_", function() return p_av_dc3:get() > 0.5 end),                      -- copilot
}

-- knob helpers
local function step_freq(r, delta_khz, lo, hi, inner)
	local mhz_part, khz_part = math.floor(r.stby / 1000), r.stby % 1000
	if math.abs(delta_khz) >= 1000 then
		mhz_part = wrap(mhz_part + delta_khz / 1000, math.floor(lo / 1000), math.floor(hi / 1000))
	else
		local top = (hi % 1000 == 0) and 999 or (hi % 1000)
		top = top - top % inner
		khz_part = wrap(khz_part + delta_khz, 0, top + inner - 1)
		khz_part = khz_part - khz_part % inner
	end
	local v = mhz_part * 1000 + khz_part
	r.stby = math.max(lo, math.min(hi, v))
end
local function n_presets(r)
	local n = 0
	for i = 1, 40 do if r.presets[i] then n = i end end
	return n
end
local function preset_of(r, khz)                        -- channel holding this frequency
	for i = 1, 40 do if r.presets[i] == khz then return i end end
	return nil
end
local function step_m3a(v, outer, dir)
	local s = string.format("%04d", v)
	local d = {}; for i = 1, 4 do d[i] = tonumber(s:sub(i, i)) end
	local hi, lo = d[1] * 8 + d[2], d[3] * 8 + d[4]
	if outer then hi = (hi + dir) % 64 else lo = (lo + dir) % 64 end
	return math.floor(hi / 8) * 1000 + (hi % 8) * 100 + math.floor(lo / 8) * 10 + lo % 8
end
local function step_m1(v, dir)
	local i = math.floor(v / 10) * 4 + v % 10
	i = (i + dir) % 32
	return math.floor(i / 4) * 10 + i % 4
end
local function in_833_range(khz) return khz >= 118000 and khz <= 136500 end

local function freq_knob(outer, dir)
	local r = R[sel]
	if r.kind == "com" then
		if r.stby_ch then
			local n = n_presets(r)
			if n > 0 then r.stby_ch = wrap(r.stby_ch + dir, 1, n) end
		else
			local inner = r.inner
			if r.e833 and in_833_range(r.stby) then inner = 5 end   -- 8.33 kHz channel names (5 kHz grid)
			step_freq(r, dir * (outer and r.outer or inner), r.lo, r.hi, inner)
		end
	elseif r.kind == "nav" then
		if r.mls then
			r.mls_ch = wrap(r.mls_ch + dir * (outer and 10 or 1), 500, 699)
		else
			step_freq(r, dir * (outer and 1000 or 50), 108000, 117950, 50)
		end
	elseif r.kind == "tac" then
		if outer then r.stby = wrap(r.stby + dir, 1, 126) else r.y = not r.y end   -- inner: X / Y
	elseif r.kind == "adf" then
		r.stby = wrap(r.stby + dir * (outer and 100 or 1), 190, 1750)
	elseif r.kind == "iff" then
		if r.view == "M3A" then r.stby = step_m3a(r.stby, outer, dir)
		else r.m1_stby = step_m1(r.m1_stby, dir) end
	end
end

local function crs_knob(outer, dir)
	local r = R[sel]
	if r.kind == "nav" or (r.kind == "tac" and r.mode <= 2) then   -- not in TACAN air-to-air
		r.crs = (r.crs + dir * (outer and 10 or 1)) % 360
	end
end

-- XFER
local function xfer()
	local r = R[sel]
	if r.kind == "com" then
		if r.stby_ch and not r.presets[r.stby_ch] then return end    -- no frequency: inhibited
		local sf = r.stby_ch and r.presets[r.stby_ch] or r.stby
		r.stby, r.act = r.act, sf
		r.stby_ch, r.act_ch = r.act_ch, r.stby_ch
		if r.stby_ch and r.presets[r.stby_ch] then r.stby = r.presets[r.stby_ch] end
	elseif r.kind == "nav" then
		r.stby, r.act = r.act, r.stby
		r.mls_ch, r.act_mls_ch = r.act_mls_ch, r.mls_ch
		r.mls, r.act_mls = r.act_mls, r.mls
	elseif r.kind == "tac" then
		r.stby, r.act = r.act, r.stby
		r.y, r.act_y = r.act_y, r.y
	elseif r.kind == "adf" then
		r.stby, r.act = r.act, r.stby
	elseif r.kind == "iff" then
		if r.view == "M3A" then
			r.stby, r.act = r.act, r.stby
			if r.act == 7700 then r.emerg = true end
		else
			r.m1_stby, r.m1_act = r.m1_act, r.m1_stby
		end
	end
end

-- Mode Select Keys
local L = {MODE = 1, ECCM = 2, E833 = 3, SQL = 4, GRD = 5, DF = 6, MUTE = 7, SQL_LO = 8,
           SQL_MED = 9, SQL_HI = 10, VL = 11, MLS = 12, REC = 13, TR = 14, AREC = 15,
           ATR = 16, ADF = 17, ANT = 18, SN = 19, M3A = 20, M1 = 21, EMR = 22}

local function msk_layout()
	local r, k = R[sel], {}
	if r.kind == "com" then
		k[1] = {L.MODE, false}
		if sel == "COM1" or sel == "COM2" then
			k[2] = {L.ECCM, false}
			if in_833_range(r.stby) and not r.stby_ch then k[3] = {L.E833, r.e833} end
			k[4] = {L.SQL, r.sql}
		elseif sel == "UHF" then
			k[2] = {L.DF, r.df}; k[4] = {L.SQL, r.sql}
		elseif sel == "VHF" then
			k[4] = {L.SQL, r.sql}
		else                                                  -- HF
			k[2] = {L.MUTE, r.mute}
			local lv = r.sql_level
			k[4] = {lv == 0 and L.SQL or ({L.SQL_LO, L.SQL_MED, L.SQL_HI})[lv], lv > 0}
		end
		k[6] = {L.GRD, r.grd}
	elseif r.kind == "nav" then
		if r.mls then k[1] = {L.VL, false} else k[2] = {L.MLS, false} end
	elseif r.kind == "tac" then
		for i, lbl in ipairs({L.REC, L.TR, L.AREC, L.ATR}) do k[i + 1] = {lbl, r.mode == i} end
	elseif r.kind == "adf" then
		k[1] = {L.ADF, not r.ant}; k[2] = {L.ANT, r.ant}
	elseif r.kind == "iff" then
		k[1] = {L.SN, false}
		k[2] = {L.M3A, r.view == "M3A"}; k[3] = {L.M1, r.view == "M1"}
		k[6] = {L.EMR, r.emerg}
	end
	return k
end

local function msk(n)
	local r = R[sel]
	local lay = msk_layout()
	if not lay[n] then return end
	local lbl = lay[n][1]
	if lbl == L.MODE then                                  -- manual <-> channel tuning
		if r.stby_ch then
			r.stby_ch = nil
		else
			r.stby_ch = preset_of(r, r.stby) or (n_presets(r) > 0 and 1 or 0)
			if r.stby_ch == 0 then r.stby_ch = 1 end       -- CH-- (no presets): XFER inhibited
		end
	elseif lbl == L.E833 then r.e833 = not r.e833
	elseif lbl == L.SQL or lbl == L.SQL_LO or lbl == L.SQL_MED or lbl == L.SQL_HI then
		if r.sql_level then
			r.sql_level = (r.sql_level + 1) % 4; r.sql = r.sql_level > 0
		else
			r.sql = not r.sql
		end
	elseif lbl == L.GRD  then r.grd = not r.grd
	elseif lbl == L.DF   then r.df = not r.df
	elseif lbl == L.MUTE then r.mute = not r.mute
	elseif lbl == L.VL   then r.mls = false
	elseif lbl == L.MLS  then r.mls = true
	elseif lbl >= L.REC and lbl <= L.ATR then r.mode = lbl - L.REC + 1; r.off = false
	elseif lbl == L.ADF  then r.ant = false; r.off = false
	elseif lbl == L.ANT  then r.ant = true; r.off = false
	elseif lbl == L.SN   then                              -- STB <-> NML (or EMR)
		r.standby = not r.standby
	elseif lbl == L.M3A  then r.view = "M3A"
	elseif lbl == L.M1   then r.view = "M1"
	elseif lbl == L.EMR  then r.emerg = not r.emerg
	end
end

-- display
local function freq_fmt(khz)
	if khz % 100 == 0 then return 1 elseif khz % 10 == 0 then return 2 else return 3 end
end
local function line(slot, v, fmt)
	out(PFX .. slot, v or 0)
	out(PFX .. slot .. "_FMT", fmt or 0)
end
local function com_side(r, side)                        -- side "STBY" / "ACT"
	local f  = (side == "STBY") and r.stby or r.act
	local ch = (side == "STBY") and r.stby_ch or r.act_ch
	if ch then
		local pf = r.presets[ch]
		if pf then line(side .. "_LO", ch, 8); line(side .. "_UP", pf / 1000, freq_fmt(pf))
		else line(side .. "_LO", 0, 9); line(side .. "_UP", 0, 0) end
	else
		line(side .. "_LO", f / 1000, freq_fmt(f))
		local m = preset_of(r, f)
		if m then line(side .. "_UP", m, 8) else line(side .. "_UP", 0, 0) end
	end
end

local ID_SLOT = {NAV1 = 1, NAV2 = 2, TAC = 3}
local p_tuned = get_param_handle("NAV_TUNED")
local function station_ident(slot)
	local v = p_tuned:get()
	if slot and type(v) == "string" then
		for s, id in v:gmatch(";(%d) %-?%d+ %-?%d+ [%d%.]+ ([^;%s]+)") do
			if tonumber(s) == slot and id ~= "~" then return id end
		end
	end
	return "----"
end

local function refresh_display()
	local r = R[sel]
	local mode = MODE_NUM[sel] or 1
	if r.kind == "iff" then mode = (r.view == "M3A") and 9 or 12 end
	out(PFX .. "MODE", mode)

	local stat, crs_show, crs_val = 0, false, nil
	if r.kind == "com" then
		com_side(r, "STBY"); com_side(r, "ACT")
		if r.grd then stat = 1 elseif r.df then stat = 5 end
	elseif r.kind == "nav" then
		if r.mls then line("STBY_LO", r.mls_ch, 4) else line("STBY_LO", r.stby / 1000, 2) end
		if r.act_mls then line("ACT_LO", r.act_mls_ch, 4) else line("ACT_LO", r.act / 1000, 2) end
		line("STBY_UP", 0, 0); line("ACT_UP", 0, 0)
		crs_show = true
	elseif r.kind == "tac" then
		line("STBY_LO", r.stby, r.y and 7 or 6); line("ACT_LO", r.act, r.act_y and 7 or 6)
		line("STBY_UP", 0, 0); line("ACT_UP", 0, 0)
		stat = 6 + r.mode                                    -- 7 REC .. 10 AT/R
		crs_show = r.mode <= 2
	elseif r.kind == "adf" then
		line("STBY_LO", r.stby, 4); line("ACT_LO", r.act, 4)
		line("STBY_UP", 0, 0); line("ACT_UP", 0, 0)
		stat = r.ant and 6 or 5
	elseif r.kind == "iff" then
		if r.view == "M3A" then line("STBY_LO", r.stby, 5); line("ACT_LO", r.act, 5)
		else line("STBY_LO", r.m1_stby, 10); line("ACT_LO", r.m1_act, 10) end
		line("STBY_UP", 0, 0); line("ACT_UP", 0, 0)
		stat = r.emerg and 4 or (r.standby and 2 or 3)
	end
	out(PFX .. "STAT", stat)
	local slot = ID_SLOT[sel]
	local show_id = slot ~= nil and not (r.kind == "tac" and r.mode > 2)
	out(PFX .. "ID_ON", show_id and 1 or 0)
	local idc = mcd_encode_chr(show_id and station_ident(slot) or "", 4)
	for i = 1, 4 do out(PFX .. "ID_" .. i, idc[i]) end
	out(PFX .. "CRS", crs_val or r.crs or 0)
	out(PFX .. "CRS_SHOW", crs_show and 1 or 0)

	local lay = msk_layout()
	for i = 1, 6 do
		out(PFX .. "MSK_LBL_" .. i, lay[i] and lay[i][1] or 0)
		out(PFX .. "MSK_BOX_" .. i, (lay[i] and lay[i][2]) and 1 or 0)
	end

	-- special annunciation area (any system shown)
	local I = R.IFF
	out(PFX .. "ANN_IDENT", ident_time > 0 and 1 or 0)
	out(PFX .. "ANN_CODE",  I.emerg and 7700 or I.act)
	out(PFX .. "ANN_EMERG", (I.emerg and ident_time <= 0) and 1 or 0)
end

local p_emc = {}
local function emcon(n)
	p_emc[n] = p_emc[n] or get_param_handle(n)
	return (tonumber(p_emc[n]:get()) or 0) > 0.5
end
local function tac_eff()
	local t = R.TAC
	if t.off then return 0 end
	if emcon("EMCON_TAC") and (t.mode == 2 or t.mode == 4) then return t.mode - 1 end
	return t.mode
end
local emc_sig = nil
local function refresh()
	emc_sig = (emcon("EMCON_TAC") and 1 or 0) + (emcon("EMCON_IFF") and 2 or 0)
	local s0, p0 = sel, PFX
	for _i, pan in ipairs(PANELS) do sel, PFX = pan.sel, pan.pfx; refresh_display() end
	sel, PFX = s0, p0
	local I = R.IFF
	out("CNC_IFF_STB",   (I.standby or emcon("EMCON_IFF")) and 1 or 0)
	out("CNC_IFF_IDENT", ident_time > 0 and 1 or 0)

	local function on(r2, key)
		if not r2.pwr or not radio_bus(key) then return 0 end
		local f = r2.act_ch and r2.presets[r2.act_ch] or r2.act
		if r2.grd then f = r2.guard or ((f >= 108000 and f < 156000) and 121500 or 243000) end
		return f / 1000
	end
	-- the MCD radio pages
	for i, key in ipairs(RADIO_ORDER) do
		local r2, p = R[key], "CNC_R" .. i .. "_"
		local function side_f(f, ch) return ((ch and r2.presets[ch]) or f or 0) / 1000 end
		out(p .. "ACT", side_f(r2.act, r2.act_ch));   out(p .. "ACT_CH", r2.act_ch or 0)
		out(p .. "STBY", side_f(r2.stby, r2.stby_ch)); out(p .. "STBY_CH", r2.stby_ch or 0)
		out(p .. "PWR", r2.pwr and 1 or 0)
		out(p .. "GRD", (key == "HF1" or key == "HF2") and -1 or (r2.grd and 1 or 0))
		out(p .. "SQL", r2.sql_level or (r2.sql and 1 or 0))
		out(p .. "ON", on(r2, key))
		if presets_dirty then
			for ch = 1, 40 do out(p .. "P" .. ch, (r2.presets[ch] or 0) / 1000) end
		end
	end
	presets_dirty = false
	out("CNC_COM1_MHZ", on(R.COM1, "COM1")); out("CNC_COM2_MHZ", on(R.COM2, "COM2"))
	local f1 = on(R.COM1, "COM1")
	if f1 ~= comm_sync_mhz then
		comm_sync_mhz = f1
		local d = GetDevice and GetDevice(devices.COMM_RADIO)
		if d and f1 >= 225 and f1 < 400 then
			pcall(function() d:set_modulation(0) end)
			pcall(function() d:set_frequency(f1 * 1e6) end)
			pcall(function() d:SetCommand(3007, 0.0) end)
		end
	end
	out("CNC_UHF_MHZ",  on(R.UHF));  out("CNC_VHF_MHZ",  on(R.VHF))
	out("CNC_HF_MHZ",   on(R.HF1));  out("CNC_HF2_MHZ",  on(R.HF2))
	out("CNC_VL_MHZ",   R.NAV1.act / 1000); out("CNC_VL2_MHZ", R.NAV2.act / 1000)
	out("CNC_VL_CRS",   R.NAV1.crs); out("CNC_VL2_CRS", R.NAV2.crs)
	out("CNC_TAC_CHAN", R.TAC.act);  out("CNC_TAC_Y", R.TAC.act_y and 1 or 0); out("CNC_TAC_CRS", R.TAC.crs)
	out("CNC_TAC_MODE", tac_eff())
	out("CNC_TAC_SEL", R.TAC.off and 0 or R.TAC.mode)
	out("CNC_ADF_MODE", R.ADF.off and 0 or (R.ADF.ant and 1 or 2))
	out("CNC_ADF_KHZ",  R.ADF.act)
	out("CNC_IFF_CODE", I.emerg and 7700 or I.act)
end

-- data transfer cartridge
local dtc_ok, DTC = pcall(dofile, LockOn_Options.script_path .. "Systems/dtc_loader.lua")
if not dtc_ok or type(DTC) ~= "table" then
	DTC = {load = function() return {} end, log = print, publish_route = function() end,
	       parse_tacan = function() return nil end, parse_iff = function() return nil end}
end
local function khz(mhz_value, r)
	local v = tonumber(mhz_value)
	if not v then return nil end
	v = math.floor(v * 1000 + 0.5)
	if r and (v < r.lo or v > r.hi) then return nil end
	return v
end
local NAV_R = {lo = 108000, hi = 117950}
local function apply_cartridge(cart)
	for _, pair in ipairs({{"COM1", "COM1"}, {"COM2", "COM2"}, {"UHF", "UHF"}, {"VHF", "VHF"},
	                       {"HF", "HF1"}, {"HF2", "HF2"}}) do
		local c, r = cart[pair[1]], R[pair[2]]
		if type(c) == "table" then
			r.act  = khz(c.act,  r) or r.act
			r.stby = khz(c.stby, r) or r.stby
			if type(c.presets) == "table" then
				r.presets = {}
				for i, f in ipairs(c.presets) do r.presets[i] = khz(f, r) end
				presets_dirty = true
			end
		end
	end
	for _, pair in ipairs({{"NAV", "NAV1"}, {"NAV2", "NAV2"}}) do
		local c, r = cart[pair[1]], R[pair[2]]
		if type(c) == "table" then
			r.act  = khz(c.act,  NAV_R) or r.act
			r.stby = khz(c.stby, NAV_R) or r.stby
			if tonumber(c.crs) then r.crs = math.floor(tonumber(c.crs)) % 360 end
		end
	end
	if type(cart.TACAN) == "table" then
		local ch, y = DTC.parse_tacan(cart.TACAN.act)
		if ch then R.TAC.act, R.TAC.act_y = ch, y end
		local sch, sy = DTC.parse_tacan(cart.TACAN.stby)
		if sch then R.TAC.stby, R.TAC.y = sch, sy or false end
	end
	if type(cart.ADF) == "table" then
		local a, s = tonumber(cart.ADF.act), tonumber(cart.ADF.stby)
		if a and a >= 190 and a <= 1750 then R.ADF.act = math.floor(a) end
		if s and s >= 190 and s <= 1750 then R.ADF.stby = math.floor(s) end
	end
	if type(cart.IFF) == "table" then
		R.IFF.act  = DTC.parse_iff(cart.IFF.mode3a) or R.IFF.act
		R.IFF.stby = DTC.parse_iff(cart.IFF.stby) or R.IFF.stby
		if cart.IFF.standby ~= nil then R.IFF.standby = cart.IFF.standby and true or false end
	end
	if cart.waypoints then DTC.publish_route(cart)
	elseif cart.tact and DTC.publish_tact then DTC.publish_tact(cart) end
	if DTC.publish_da then DTC.publish_da(cart) end
	out("DTC_LOADED", 1)
end

-- commands
local LSK = {[41] = "COM", [42] = "UHF", [43] = "VHF", [44] = "HF",
             [46] = "NAV", [47] = "TAC", [48] = "ADF", [49] = "IFF"}
local PAIR = {COM = {"COM1", "COM2"}, HF = {"HF1", "HF2"}, NAV = {"NAV1", "NAV2"}}

local function lsk(n)
	local g = LSK[n]
	if not g then return end
	local pair = PAIR[g]
	if pair then                                     -- same LSK again toggles No. 1 <-> No. 2
		if sel == pair[1] then sel = pair[2] else sel = pair[1] end
	else
		sel = g
		if g == "IFF" then R.IFF.view = "M3A" end    -- Mode 3A is the default IFF page
	end
end

-- the MCD radio pages (Systems/mcd_comm.lua)
local edit_ch = {}
local function mcd_radio(n, value)
	local key = RADIO_ORDER[math.floor((n - 100) / 10) + 1]
	local r, f = R[key], n % 10
	if not r then return end
	local function tune(side)                        -- value > 0 kHz, < 0 preset channel
		local v = math.floor(value + 0.5)
		if v < 0 then
			local ch = -v
			if ch < 1 or ch > 40 or not r.presets[ch] then return end
			if side == "stby" then r.stby_ch, r.stby = ch, r.presets[ch] else r.act_ch, r.act = ch, r.presets[ch] end
		elseif v >= r.lo and v <= r.hi then
			if side == "stby" then r.stby_ch, r.stby = nil, v else r.act_ch, r.act = nil, v end
		end
	end
	if f == 1 then tune("stby")
	elseif f == 2 then tune("act")
	elseif f == 3 then local s = sel; sel = key; xfer(); sel = s
	elseif f == 4 then
		if value > 2.5 then r.pwr = false elseif value > 1.5 then r.pwr = true else r.pwr = not r.pwr end
	elseif f == 5 then if r.guard or key == "COM1" or key == "COM2" then r.grd = not r.grd end
	elseif f == 6 then
		if r.sql_level then r.sql_level = (r.sql_level + 1) % 4; r.sql = r.sql_level > 0
		else r.sql = not r.sql end
	elseif f == 7 then edit_ch[key] = math.floor(value + 0.5)
	elseif f == 8 then
		local ch, v = edit_ch[key], math.floor(value + 0.5)
		if not ch or ch < 1 or ch > 40 then return end
		if v == 0 then r.presets[ch] = nil
		elseif v >= r.lo and v <= r.hi then r.presets[ch] = v end
		presets_dirty = true
	end
end

local function panel_command(pan, n, value)
	-- power / brightness rocker works whenever there is bus power
	if n == 71 then
		if value > 0 and not pan.switched_on then pan.switched_on = true end
		pan.up_held = value > 0
		return
	elseif n == 72 then
		pan.down_held = (value > 0) and 0 or nil
		return
	end
	if not (pan.powered and pan.boot_state == 0) then return end

	if n == 61 then                                  -- DTC LOAD
		if value > 0 then
			local ok, err = pcall(function()
				local cart
				if DTC.load_key then cart = DTC.load_key() else cart = DTC.load({manual = true}) end
				if cart then apply_cartridge(cart) end
			end)
			if not ok then DTC.log("DTC LOAD failed: " .. tostring(err)) end
		end
		return
	end

	if n == 53 or n == 54 then
		if value ~= 0 then freq_knob(n == 53, value > 0 and 1 or -1) end
	elseif n == 62 or n == 63 then
		if value ~= 0 then crs_knob(n == 62, value > 0 and 1 or -1) end
	elseif value > 0 then
		if LSK[n] then lsk(n)
		elseif n == 51 then xfer()
		elseif n == 52 then
			if not R.IFF.standby or R.IFF.emerg then ident_time = 20 end   -- IFF must be operating
		elseif n >= 55 and n <= 60 then msk(n - 54)
		elseif n >= 64 and n <= 70 then              -- SKE flight command keys -> the SKE
			local ske = GetDevice and devices and devices.SKE and GetDevice(devices.SKE)
			if ske then pcall(function() ske:SetCommand(device_commands["Button_" .. (n - 63)], 1) end) end
		end
	end
end

local function mcd_nav(n, value)
	local v = math.floor((value or 0) + 0.5)
	if n == 201 then
		if v == 0 then R.TAC.off = true elseif v >= 1 and v <= 4 then R.TAC.mode, R.TAC.off = v, false end
	elseif n == 202 then
		if v == 0 then R.ADF.off = true elseif v == 1 or v == 2 then R.ADF.ant, R.ADF.off = (v == 1), false end
	elseif n == 203 then R.IFF.standby = (v ~= 0)
	elseif n == 204 then
		local s = string.format("%04d", v)
		if v >= 0 and v <= 7777 and not s:find("[89]") then R.IFF.act = v end
	elseif n == 205 then R.IFF.emerg = not R.IFF.emerg
	elseif n == 206 then
		local ch = v % 1000
		if ch >= 1 and ch <= 126 then R.TAC.act, R.TAC.act_y = ch, v >= 1000 end
	end
end

function SetCommand(command, value)
	crew.touch()
	if MCD_CMD[command] then mcd_radio(MCD_CMD[command], value); refresh(); return end
	if MCD_NAV[command] then mcd_nav(MCD_NAV[command], value); refresh(); return end
	local c = CMD[command]
	if not c then return end
	local pan = PANELS[c[2]]
	sel = pan.sel                                    -- work on this panel's selection
	panel_command(pan, c[1], value)
	pan.sel = sel
	refresh()
end

local function set_boot(pan, state)
	pan.boot_state = state
	out(pan.pfx .. "BOOT", state)
end

function post_initialize()
	local ok, err = pcall(function() apply_cartridge(DTC.load()) end)
	if not ok then DTC.log("cartridge not applied: " .. tostring(err)) end
	if DTC.publish_live_dir then pcall(DTC.publish_live_dir) end
	for _i, pan in ipairs(PANELS) do set_boot(pan, 0); out(pan.pfx .. "POWER", 0) end
	out("DTC_LUA_READY", 1)
	refresh()
end

local p_dtc_gen = get_param_handle("DTC_GEN")
local dtc_gen_seen = 0
local function dtc_readback()
	for _, pair in ipairs({{"COM1", "COM1"}, {"COM2", "COM2"}, {"UHF", "UHF"}, {"VHF", "VHF"}, {"HF", "HF1"}}) do
		out("DTC_CNC_" .. pair[1], (R[pair[2]].act or 0) / 1000)
	end
	out("DTC_CNC_TACAN_CH", R.TAC.act or 0)
	out("DTC_CNC_TACAN_Y", R.TAC.act_y and 1 or 0)
	out("DTC_CNC_IFF", R.IFF.act or 0)
	out("DTC_CNC_SEEN", 1)
end
local function check_efm_dtc()
	local gen = tonumber(p_dtc_gen:get()) or 0
	if gen == dtc_gen_seen or gen <= 0 then return end
	dtc_gen_seen = gen
	if not DTC.from_efm then return end
	local ok, err = pcall(function() apply_cartridge(DTC.from_efm()) end)
	if ok then out("DTC_LUA_ERR", "") else
		DTC.log("EFM cartridge not applied: " .. tostring(err))
		out("DTC_LUA_ERR", tostring(err))
	end
	out("DTC_LUA_ACK", gen)
	dtc_readback()
	refresh()
end
local readback_timer, mission_timer = 0, 0
local function check_mission_dtc()
	if DTC.efm_active and DTC.efm_active() then return end
	mission_timer = mission_timer + DT
	if mission_timer < 1.0 or not DTC.mission_dtc_changed then return end
	mission_timer = 0
	local ok, v = pcall(DTC.mission_dtc_changed)
	if ok and v and DTC.insert_slot then pcall(DTC.insert_slot, v, "DCS in-mission DTC data") end
end

-- one panel's rocker, power-up sequence and lamp test
local function update_panel(pan)
	local P_ = pan.pfx
	if pan.up_held then pan.brt = math.min(1, pan.brt + 0.5 * DT) end
	if pan.down_held then
		if pan.brt > 0.17 then
			pan.brt = math.max(0.17, pan.brt - 0.5 * DT); pan.down_held = 0
		else
			pan.down_held = pan.down_held + DT
			if pan.down_held >= 1.5 then pan.switched_on = false; pan.down_held = nil; pan.brt = 1 end
		end
	end
	local mode, eff = p_nvg_mode:get(), pan.brt
	if mode > 0.5 then eff = 1 elseif mode < -0.5 then eff = pan.brt * NVG_BRT end
	out(P_ .. "DIM", math.max(0, math.min(DIM_LAYERS, math.floor(math.log(eff) / math.log(1 - 21 / 255) + 0.5))))
	out(P_ .. "NVG", (mode < -0.5) and 1 or 0)
	local on = pan.bus() and pan.switched_on
	out(P_ .. "POWER", on and 1 or 0)
	if pan.powered == nil then
		pan.powered = on; set_boot(pan, 0)            -- hot start: come up running
	elseif on and not pan.powered then
		pan.powered, pan.boot_time = true, 0; set_boot(pan, 1)
	elseif not on and pan.powered then
		pan.powered = false; set_boot(pan, 0)
	end
	if pan.powered and pan.boot_state ~= 0 then
		pan.boot_time = pan.boot_time + DT
		if pan.boot_time >= BOOT_AMBER + BOOT_BLANK then set_boot(pan, 0)
		elseif pan.boot_time >= BOOT_AMBER and pan.boot_state ~= 2 then set_boot(pan, 2) end
	end

	local step = DT * TEST_SQUARES / TEST_FILL_TIME
	if not pan.powered then pan.test_fill = 0
	elseif p_wacs_test:get() > 0.5 then pan.test_fill = math.min(TEST_SQUARES, pan.test_fill + step)
	else pan.test_fill = math.max(0, pan.test_fill - step) end
	out(P_ .. "TEST", pan.test_fill > 0 and 1 or 0)
	out(P_ .. "TEST_FILL", math.floor(pan.test_fill))
	out(P_ .. "TEST_ROWS", math.floor(math.floor(pan.test_fill) / 11))
	out(P_ .. "TEST_COLS", math.floor(pan.test_fill) % 11)
end

crew.channel(4,
	function()
		local pans = {}
		for i, pan in ipairs(PANELS) do pans[i] = {sel = pan.sel, on = pan.switched_on, brt = pan.brt} end
		return {R = R, pan = pans, ident = ident_time > 0}
	end,
	function(t, fresh)
		if not fresh or type(t.R) ~= "table" then return end
		for key, r in pairs(R) do
			if type(t.R[key]) == "table" and t.R[key].kind == r.kind then crew.assign(r, t.R[key]) end
		end
		if type(t.pan) == "table" then
			for i, pan in ipairs(PANELS) do
				local p = t.pan[i]
				if type(p) == "table" then
					if type(p.sel) == "string" and R[p.sel] then pan.sel = p.sel end
					pan.switched_on = p.on and true or false
					if type(p.brt) == "number" then pan.brt = p.brt end
				end
			end
		end
		if t.ident and ident_time <= 0 then ident_time = 20 elseif not t.ident then ident_time = 0 end
		presets_dirty = true
		refresh()
	end)

local tuned_seen = nil
function update()
	crew.update()
	check_efm_dtc()
	check_mission_dtc()
	readback_timer = readback_timer + DT
	if readback_timer >= 1.0 then readback_timer = 0; dtc_readback() end

	for _i, pan in ipairs(PANELS) do update_panel(pan) end

	local bsig = 0
	for i, key in ipairs(RADIO_ORDER) do if radio_bus(key) then bsig = bsig + 2 ^ i end end
	if bsig ~= radio_bus_sig then radio_bus_sig = bsig; refresh() end
	-- the MCD's emitter control changing the TACAN / IFF
	if (emcon("EMCON_TAC") and 1 or 0) + (emcon("EMCON_IFF") and 2 or 0) ~= emc_sig then refresh() end

	if ident_time > 0 then
		ident_time = math.max(0, ident_time - DT)
		refresh()
	end
	local tv = p_tuned:get()
	tv = (type(tv) == "string") and tv:gsub("^%d+;", "") or ""
	if tv ~= tuned_seen then tuned_seen = tv; refresh() end
end

need_to_be_closed = false
