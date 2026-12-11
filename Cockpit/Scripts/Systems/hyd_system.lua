-- Hydraulic systems 1-4 and the Hydraulic System Panel (device HYD_SYSTEM)
dofile(LockOn_Options.script_path .. "command_defs.lua")

local dev = GetSelf()
local DT = 0.1
make_default_activity(DT)

local P = get_param_handle
local PRESS_PUMP   = 4000   -- engine driven pump at idle and above
local PRESS_N2     = 45   -- % N2 for full engine pump pressure
local PRESS_AUX    = 3850
local PRESS_RAT    = 3700
local LOW_ENG      = 3400
local SEC_OFF      = 3850   -- the HSC turns SEC off again above this
local LOW_AUX      = 2200
local MIN_ON_S     = 20   -- a pump the HSC turned on runs at least this long
local RAT_SPOOL_S  = 5
local RAT_FULL_KT, RAT_STALL_KT = 130, 100
local PREFLT_S     = 30
local WORK_PSI     = 1500
local TEMP_RUN_C   = 45
local QTY_FULL     = 9.0
local QTY_PRESS    = 0.6
local AUX_MIN_QTY  = 0.4
local AUX_BUS      = {2, 1, 4, 3}   -- AUX pump n: AC generator bus (Fig 1-144)
local QTY_LOW_WARM = {3.3, 6.4, 3.9, 3.3}   -- HYD QTY X LOW, reservoir >= 27 degC (Fig 1-145)
local QTY_LOW_COLD = {1.2, 3.1, 1.2, 1.2}   -- < 27 degC

-- commands
local C = device_commands
local CMD_PRI, CMD_SEC, CMD_AUX = {}, {}, {}
for n = 1, 4 do
	CMD_PRI[C["Button_" .. n]] = n
	CMD_SEC[C["Button_" .. (4 + n)]] = n
	CMD_AUX[C["Button_" .. (8 + n)]] = n
end
local CMD_XFER, CMD_PREFLT, CMD_RAT, CMD_RAT_GUARD = C.Button_13, C.Button_14, C.Button_15, C.Button_16
for i = 1, 16 do dev:listen_command(C["Button_" .. i]) end

-- state
local h = {
	pri = {false, false, false, false}, sec = {false, false, false, false}, aux = {false, false, false, false},
	xfer = false, rat_guard = false, rat_sw = false, rat_out = false, rat_t = 0,
	sec_on = {false, false, false, false}, sec_t = {0, 0, 0, 0},
	aux_on = {false, false, false, false}, aux_t = {0, 0, 0, 0}, aux_low_t = {0, 0, 0, 0},
	xfer_on = false, xfer_t = 0, xfer_need_t = 0,
	test = 0, test_t = 0,   -- PREFLT: 0 idle, 1 running, 2 done (pass)
}
local press, temp, qty = {0, 0, 0, 0}, {15, 15, 15, 15}, {QTY_FULL, QTY_FULL, QTY_FULL, QTY_FULL}

-- parameters
local p_n2, p_press, p_temp, p_qty, p_qlow = {}, {}, {}, {}, {}
local d_press, d_temp, d_qty = {}, {}, {}
local l_pri_flow, l_pri_low, l_sec_auto, l_sec_low, l_aux_auto, l_aux_low = {}, {}, {}, {}, {}, {}
for n = 1, 4 do
	p_n2[n], p_press[n], p_temp[n], p_qty[n] = P("ENG_N2_" .. n), P("HYD_PRESS_" .. n), P("HYD_TEMP_" .. n), P("HYD_QTY_" .. n)
	p_qlow[n] = P("HYD_QTY_LOW_" .. n)
	d_press[n], d_temp[n], d_qty[n] = P("HYD_RO_PRESS_" .. n), P("HYD_RO_TEMP_" .. n), P("HYD_RO_QTY10_" .. n)
	l_pri_flow[n], l_pri_low[n] = P("HYD_PRI_FLOW_" .. n), P("HYD_PRI_LOW_" .. n)
	l_sec_auto[n], l_sec_low[n] = P("HYD_SEC_AUTO_" .. n), P("HYD_SEC_LOW_" .. n)
	l_aux_auto[n], l_aux_low[n] = P("HYD_AUX_AUTO_" .. n), P("HYD_AUX_LOW_" .. n)
end
local l_xfer_auto, l_xfer_bkup = P("HYD_XFER_AUTO"), P("HYD_XFER_BKUP")
local p_lm_aux, p_lm_xfer = {[2] = P("LM_AUX_2_ON"), [3] = P("LM_AUX_3_ON")}, P("LM_XFER_ON")
local p_aux_on, p_xfer_on = {}, P("HYD_XFER_ON")
for n = 1, 4 do p_aux_on[n] = P("HYD_AUX_ON_" .. n) end
local l_rat_ext, l_test, l_fail = P("HYD_RAT_EXT"), P("HYD_PREFLT_TEST"), P("HYD_PREFLT_FAIL")
local p_rat_door, p_rat_only, p_valid = P("HYD_RAT_DOOR"), P("HYD_RAT_ONLY"), P("HYD_LUA_VALID")
local p_gbus = {P("BUS_GEN_1"), P("BUS_GEN_2"), P("BUS_GEN_3"), P("BUS_GEN_4")}
local p_bus_batt, p_bus_dc3 = P("BUS_BATT"), P("BUS_DC_3")
local p_batt, p_dc, p_alt, p_wow, p_ias = P("BATTERY_ON"), P("DC_POWER"), P("ALTITUDE_FT"), P("WOW"), P("IAS_KT")
local p_ro_pwr = P("HYD_RO_POWER")
local INVALID, HSC_BOOT_S, hsc_t = -9999, 10, 0

local function oat_c()
	local alt = math.max(0, p_alt:get())
	return math.max(-56.5, 15 - 1.98 * alt / 1000)
end
local function lag(x, target, tau) return x + (target - x) * math.min(1, DT / tau) end

-- the clickables this script moves itself
local snapping = false
local function snap(cmd, v) snapping = true; dev:performClickableAction(cmd, v, false); snapping = false end
local function sync_switches()
	for n = 1, 4 do
		snap(C["Button_" .. n], h.pri[n] and 1 or 0)
		snap(C["Button_" .. (4 + n)], h.sec[n] and 1 or 0)
		if n == 1 or n == 4 then snap(C["Button_" .. (8 + n)], h.aux[n] and 1 or 0) end
	end
	snap(CMD_XFER, h.xfer and 1 or 0)
	snap(CMD_RAT_GUARD, 0); snap(CMD_RAT, 0)
end

local function all_pumps_off()
	if h.xfer then return false end
	for n = 1, 4 do if h.pri[n] or h.sec[n] or h.aux[n] then return false end end
	return true
end

function SetCommand(command, value)
	if snapping then return end
	local n = CMD_PRI[command]
	if n then h.pri[n] = value > 0.5; return end
	n = CMD_SEC[command]
	if n then h.sec[n] = value > 0.5; return end
	n = CMD_AUX[command]
	if n then
		if n == 1 or n == 4 then h.aux[n] = value > 0.5   -- alternate action
		elseif value > 0.5 then h.aux[n] = not h.aux[n] end   -- 2 / 3 momentary: each press toggles
		return
	end
	if command == CMD_XFER then h.xfer = value > 0.5
	elseif command == CMD_RAT_GUARD then h.rat_guard = value > 0.5
	elseif command == CMD_RAT then
		if not h.rat_guard then snap(CMD_RAT, h.rat_sw and 1 or 0); return end   -- guard closed
		h.rat_sw = value > 0.5
		if h.rat_sw and (p_bus_batt:get() > 0.5) and not h.rat_out then h.rat_out = true; h.rat_t = 0 end
	elseif command == CMD_PREFLT and value > 0.5 then
		if h.test ~= 0 then h.test = 0   -- press again: lights out
		elseif p_wow:get() > 0.5 and all_pumps_off() then h.test = 1; h.test_t = 0 end
	end
end

function post_initialize()
	local birth = LockOn_Options.init_conditions and LockOn_Options.init_conditions.birth_place
	local hot = (birth == "GROUND_HOT" or birth == "AIR_HOT")
	local oat = oat_c()
	for n = 1, 4 do
		h.pri[n], h.sec[n], h.aux[n] = hot, hot, hot
		h.sec_on[n], h.aux_on[n] = false, false
		press[n] = hot and PRESS_PUMP or 0
		temp[n]  = hot and TEMP_RUN_C or oat
		qty[n]   = hot and (QTY_FULL - QTY_PRESS) or QTY_FULL
	end
	h.xfer, h.rat_guard, h.rat_sw, h.rat_out, h.test = hot, false, false, false, 0
	hsc_t = hot and HSC_BOOT_S or 0
	sync_switches()
end

local function pumps()
	local ground = p_wow:get() > 0.5
	local eng, pri, sec, aux, xfer, rat = {}, {}, {}, {}, {0, 0, 0, 0}, 0
	for n = 1, 4 do
		local n2 = math.max(0, p_n2[n]:get())
		eng[n] = (n2 > 5) and PRESS_PUMP * math.min(1, n2 / PRESS_N2) or 0
		pri[n] = h.pri[n] and eng[n] or 0
		-- SEC: on when PRI is low, off when PRI is back up
		if not h.sec[n] then h.sec_on[n] = false
		elseif not h.sec_on[n] and pri[n] < LOW_ENG then h.sec_on[n] = true; h.sec_t[n] = 0
		elseif h.sec_on[n] and h.sec_t[n] >= MIN_ON_S and pri[n] > SEC_OFF then h.sec_on[n] = false end
		if h.sec_on[n] then h.sec_t[n] = h.sec_t[n] + DT end
		sec[n] = h.sec_on[n] and eng[n] or 0
	end
	local e2, e3 = math.max(pri[2], sec[2]), math.max(pri[3], sec[3])
	local need = h.xfer and (e2 < LOW_ENG or e3 < LOW_ENG)
	h.xfer_need_t = need and (h.xfer_need_t + DT) or 0
	if p_lm_xfer:get() > 0.5 then h.xfer_on = true; h.xfer_t = 0
	elseif not h.xfer then h.xfer_on = false
	elseif not h.xfer_on and h.xfer_need_t >= 1 then h.xfer_on = true; h.xfer_t = 0
	elseif h.xfer_on and h.xfer_t >= MIN_ON_S and not need then h.xfer_on = false end
	if h.xfer_on then
		h.xfer_t = h.xfer_t + DT
		if e3 >= LOW_ENG then xfer[2] = math.min(e3, 3600) end   -- driven by the other system
		if e2 >= LOW_ENG then xfer[3] = math.min(e2, 3600) end
	end
	for n = 1, 4 do
		local before = math.max(pri[n], sec[n], xfer[n])
		local lm = p_lm_aux[n] and p_lm_aux[n]:get() > 0.5   -- the loadmaster's 2 / 3 AUX PUMP button
		if qty[n] < AUX_MIN_QTY then h.aux_on[n] = false
		elseif lm then h.aux_on[n] = true; h.aux_t[n] = 0
		elseif not h.aux[n] then h.aux_on[n] = false
		elseif not h.aux_on[n] and before < LOW_ENG then h.aux_on[n] = true; h.aux_t[n] = 0
		elseif h.aux_on[n] and h.aux_t[n] >= MIN_ON_S and before >= LOW_ENG then h.aux_on[n] = false end
		if h.aux_on[n] then h.aux_t[n] = h.aux_t[n] + DT end
		aux[n] = (h.aux_on[n] and p_gbus[AUX_BUS[n]]:get() > 0.5) and PRESS_AUX or 0
	end
	-- RAT
	if h.rat_out then
		h.rat_t = h.rat_t + DT
		local ias = p_ias:get()
		if not ground and h.rat_t >= RAT_SPOOL_S and ias > RAT_STALL_KT then
			rat = PRESS_RAT * math.min(1, (ias - RAT_STALL_KT) / (RAT_FULL_KT - RAT_STALL_KT))
		end
	end
	return eng, pri, sec, aux, xfer, rat
end

function update()
	local oat = oat_c()
	local ground = p_wow:get() > 0.5
	local lamp = p_bus_batt:get() > 0.5 or p_bus_dc3:get() > 0.5
	local hsc = lamp
	hsc_t = hsc and math.min(HSC_BOOT_S, hsc_t + DT) or 0
	local data = hsc_t >= HSC_BOOT_S

	local eng, pri, sec, aux, xfer, rat = pumps()
	local working = 0
	for n = 1, 4 do
		local target = math.max(pri[n], sec[n], aux[n], xfer[n], (n == 4) and rat or 0)
		press[n] = lag(press[n], target, target > press[n] and 0.5 or 3.0)
		if press[n] >= WORK_PSI then working = working + 1 end
		local frac = press[n] / PRESS_PUMP
		temp[n] = lag(temp[n], (frac > 0.5) and TEMP_RUN_C or oat, (frac > 0.5) and 600 or 1800)
		qty[n]  = lag(qty[n], QTY_FULL - QTY_PRESS * frac, 2.0)
		p_press[n]:set(math.floor(press[n] / 10 + 0.5) * 10)
		p_temp[n]:set(math.floor(temp[n] + 0.5))
		p_qty[n]:set(math.floor(qty[n] * 10 + 0.5) / 10)
		local qlow = (temp[n] >= 27) and QTY_LOW_WARM[n] or QTY_LOW_COLD[n]
		p_qlow[n]:set((qty[n] < qlow) and 1 or 0)
		local shown = (press[n] < 100) and 0 or math.floor(press[n] / 50 + 0.5) * 50
		d_press[n]:set(data and shown or INVALID)
		d_temp[n]:set(data and math.floor(temp[n] + 0.5) or INVALID)
		d_qty[n]:set(data and math.floor(qty[n] * 10 + 0.5) or INVALID)
		-- switchlights
		l_pri_flow[n]:set((lamp and h.pri[n]) and 1 or 0)
		l_pri_low[n]:set((lamp and h.pri[n] and eng[n] < LOW_ENG) and 1 or 0)
		l_sec_auto[n]:set((lamp and h.sec[n]) and 1 or 0)
		l_sec_low[n]:set((lamp and h.sec[n] and h.sec_on[n] and eng[n] < LOW_ENG) and 1 or 0)
		local aux_low = h.aux[n] and h.aux_on[n] and aux[n] < LOW_AUX
		h.aux_low_t[n] = aux_low and (h.aux_low_t[n] + DT) or 0
		l_aux_auto[n]:set((lamp and h.aux[n]) and 1 or 0)
		l_aux_low[n]:set((lamp and h.aux_low_t[n] >= (ground and 30 or 2)) and 1 or 0)
	end
	l_xfer_auto:set((lamp and h.xfer) and 1 or 0)
	l_xfer_bkup:set((lamp and p_lm_xfer:get() > 0.5) and 1 or 0)
	for n = 1, 4 do p_aux_on[n]:set((h.aux_on[n] and aux[n] > 0) and 1 or 0) end
	p_xfer_on:set(h.xfer_on and 1 or 0)
	l_rat_ext:set((lamp and h.rat_sw) and 1 or 0)
	p_rat_door:set(h.rat_out and 1 or 0)
	p_rat_only:set((rat > 0 and working == 1 and press[4] >= WORK_PSI) and 1 or 0)
	p_valid:set(1)
	-- PREFLT test
	if h.test == 1 then
		h.test_t = h.test_t + DT
		if not ground or not all_pumps_off() or not lamp then h.test = 0
		elseif h.test_t >= PREFLT_S then h.test = 2 end
	end
	l_test:set((lamp and h.test == 1) and 1 or 0)
	l_fail:set(0)
	p_ro_pwr:set((p_batt:get() > 0.5 or p_dc:get() > 0.5) and 1 or 0)
end

need_to_be_closed = false
