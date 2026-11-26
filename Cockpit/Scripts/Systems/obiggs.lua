-- OBIGGS - On Board Inert Gas Generating System, and the Fuel Inert panel (device OBIGGS)
dofile(LockOn_Options.script_path .. "command_defs.lua")

local dev = GetSelf()
local DT = 0.2
make_default_activity(DT)
local P = get_param_handle
local C = device_commands

local BOTTLE_MAX      = 3000
local CHARGE_PSI_S    = BOTTLE_MAX / (3 * 3600)
local DESC_PSI_PER_FT = 0.06
local BURN_PSI_PER_KG = 0.01                       -- ESTIMATE
local INERT_MIN_PSI   = 100
local REINERT_FT      = 20000
local STEEP_FPM       = 9000
local TANK_PRESS_S    = 5
local ENG_N2_MIN      = 55
local HYD_MIN_PSI     = 3000

local CMD_L, CMD_R, CMD_VENTS = C.Button_1, C.Button_2, C.Button_3
for i = 1, 3 do dev:listen_command(C["Button_" .. i]) end

local o = {
	off = {false, false}, vents_sw = false, vents_ctrl = false,
	bottle = {BOTTLE_MAX, BOTTLE_MAX},
	inert = true, not_inert_msg = false, desc_ft = 0,
	neg_t = 0, last_alt = nil, last_fuel = nil,
}

-- inputs
local p_n2   = {P("ENG_N2_2"), P("ENG_N2_3")}
local p_hyd  = {P("HYD_PRESS_2"), P("HYD_PRESS_3")}
local p_ac   = {P("BUS_AC_2"), P("BUS_AC_3")}
local p_pack = {P("AIR_PACK_SCHED_L"), P("AIR_PACK_SCHED_R")}
local p_dc2, p_dc3, p_batt_bus = P("BUS_DC_2"), P("BUS_DC_3"), P("BUS_BATT")
local p_wow, p_alt, p_fuel = P("WOW"), P("ALTITUDE_FT"), P("FUEL_KG")
local p_caps = {}
for n = 1, 4 do p_caps[#p_caps + 1] = P("FUEL_TANK_" .. n .. "_CAP_KG") end
p_caps[#p_caps + 1] = P("FUEL_ER_2_CAP_KG"); p_caps[#p_caps + 1] = P("FUEL_ER_3_CAP_KG")
local p_apu_bleed = P("APU_BLEED_PSI")
-- outputs
local l_off  = {P("OBIGGS_L_OFF"), P("OBIGGS_R_OFF")}
local l_fail = {P("OBIGGS_L_FAIL"), P("OBIGGS_R_FAIL")}
local p_gen  = {P("OBIGGS_L_GEN"), P("OBIGGS_R_GEN")}
local p_bot  = {P("OBIGGS_L_PSI"), P("OBIGGS_R_PSI")}
local l_open, l_disag, l_tank = P("OBIGGS_VENTS_OPEN"), P("OBIGGS_VENTS_DISAG"), P("OBIGGS_TANK_PRESS")
local p_not_inert, p_inert_to = P("OBIGGS_TANK_NOT_INERT"), P("OBIGGS_INERT_TO_FT")

local snapping = false
local function snap(cmd, v) snapping = true; dev:performClickableAction(cmd, v, false); snapping = false end

function SetCommand(command, value)
	if snapping then return end
	if command == CMD_L then o.off[1] = value > 0.5
	elseif command == CMD_R then o.off[2] = value > 0.5
	elseif command == CMD_VENTS then o.vents_sw = value > 0.5 end
end

function post_initialize()
	o.off = {false, false}; o.vents_sw, o.vents_ctrl = false, false
	o.bottle = {BOTTLE_MAX, BOTTLE_MAX}
	o.inert, o.not_inert_msg, o.desc_ft, o.neg_t = true, false, 0, 0
	o.last_alt, o.last_fuel = nil, nil
	snap(CMD_L, 0); snap(CMD_R, 0); snap(CMD_VENTS, 0)
end

function update()
	local ground = p_wow:get() > 0.5
	local ctrl = p_dc2:get() > 0.5 or p_dc3:get() > 0.5
	local lamp = ctrl or p_batt_bus:get() > 0.5
	local alt, fuel = p_alt:get(), p_fuel:get()
	local d_alt = o.last_alt and (alt - o.last_alt) or 0
	local burned = o.last_fuel and math.max(0, o.last_fuel - fuel) or 0
	o.last_alt, o.last_fuel = alt, fuel
	local vs_fpm = d_alt / DT * 60
	local cap = 0
	for _, c in ipairs(p_caps) do cap = cap + c:get() end
	local ullage = (cap > 1) and math.max(0, math.min(1, 1 - fuel / cap)) or 0.5

	-- generation
	for s = 1, 2 do
		local air = p_n2[s]:get() >= ENG_N2_MIN or (ground and p_apu_bleed:get() > 5)
		local gen = ctrl and not o.off[s] and air and p_hyd[s]:get() >= HYD_MIN_PSI
		            and p_ac[s]:get() > 0.5 and (p_pack[1]:get() > 0 or p_pack[2]:get() > 0)
		if gen then o.bottle[s] = math.min(BOTTLE_MAX, o.bottle[s] + CHARGE_PSI_S * DT) end
		p_gen[s]:set(gen and 1 or 0)
	end
	local vents_open = o.vents_sw or o.vents_ctrl
	local distributing = not vents_open
	if distributing then
		local use = BURN_PSI_PER_KG * burned + ((d_alt < 0) and DESC_PSI_PER_FT * (-d_alt) * ullage or 0)
		local avail = (o.bottle[1] > 0 and 1 or 0) + (o.bottle[2] > 0 and 1 or 0)
		for s = 1, 2 do
			if avail > 0 and o.bottle[s] > 0 then o.bottle[s] = math.max(0, o.bottle[s] - use / avail) end
		end
	end
	local nea = distributing and (o.bottle[1] >= INERT_MIN_PSI or o.bottle[2] >= INERT_MIN_PSI)
	local both_ok = o.bottle[1] >= INERT_MIN_PSI and o.bottle[2] >= INERT_MIN_PSI

	local negative = (not ground) and vs_fpm < -STEEP_FPM and not nea and not vents_open
	o.neg_t = negative and (o.neg_t + DT) or 0
	if negative and ctrl then o.vents_ctrl = true end                  -- the controller opens the vents
	if o.vents_sw then o.vents_ctrl = false end
	if ground and not negative then o.vents_ctrl = false end
	local tank_press = o.neg_t >= TANK_PRESS_S

	-- inert status
	if d_alt < 0 and nea and not o.inert then
		o.desc_ft = o.desc_ft + (-d_alt)
		if o.desc_ft >= REINERT_FT then o.inert = true; o.desc_ft = 0 end
	end
	local lose = (not both_ok and d_alt < -1) or vents_open or (o.neg_t > 60)
	if lose and not ground then
		if o.inert then o.inert = false; o.desc_ft = 0 end
		if ctrl then o.not_inert_msg = true end
	end
	if ground and both_ok and not vents_open then o.inert = true; o.not_inert_msg = false end   -- re-inerted on the ground

	-- lights / outputs
	for s = 1, 2 do
		l_off[s]:set((lamp and o.off[s]) and 1 or 0)
		l_fail[s]:set(0)
		p_bot[s]:set(math.floor(o.bottle[s] + 0.5))
	end
	l_open:set((lamp and o.vents_sw) and 1 or 0)
	l_disag:set((lamp and o.vents_ctrl and not o.vents_sw) and 1 or 0)
	l_tank:set((lamp and tank_press) and 1 or 0)
	p_not_inert:set(o.not_inert_msg and 1 or 0)
	local least = math.min(o.bottle[1], o.bottle[2])
	p_inert_to:set(math.max(0, math.floor((alt - math.max(0, least - INERT_MIN_PSI) / (DESC_PSI_PER_FT * math.max(0.2, ullage))) / 100) * 100))
end

need_to_be_closed = false
