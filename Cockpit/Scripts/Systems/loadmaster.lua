-- Forward loadmaster station (device LOADMASTER)
dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.script_path .. "command_defs.lua")
local crew = dofile(LockOn_Options.script_path .. "Systems/crew_share.lua")

local dev = GetSelf()
local DT = 0.05
make_default_activity(DT)

local FIRST_ARG, LAST_ARG = 600, 686
local CMD_BRTDIM, CMD_ANNTEST = device_commands.Button_90, device_commands.Button_91
for a = FIRST_ARG, LAST_ARG do dev:listen_command(device_commands["Button_" .. (a - 599)]) end
local CMD_RIG, CMD_SECURE = device_commands.Button_95, device_commands.Button_96
dev:listen_command(CMD_RIG)
dev:listen_command(CMD_SECURE)
dev:listen_command(CMD_BRTDIM)
dev:listen_command(CMD_ANNTEST)

local P = {}
local function p(name) P[name] = P[name] or get_param_handle(name); return P[name] end
local function get(name) return tonumber(p(name):get()) or 0 end
local function out(name, v) p(name):set(v) end
local function on(name) return get(name) > 0.5 end
local function b(x) return x and 1 or 0 end
local bay_drawn = {}
local function bay_light(arg, v)
	if bay_drawn[arg] ~= v and set_aircraft_draw_argument_value then
		set_aircraft_draw_argument_value(arg, v); bay_drawn[arg] = v
	end
end

-- controls
local A = {
	STAIR = 600, BIT_ON = 601, BIT_FWD = 602, BIT_BACK = 603, BIT_VRFY = 604,
	OBIGG_APU = 605, OBIGG_XFEED = 606, OBIGG_FANS = 607, OBIGG_GND = 609,
	ALT_HORN = 610, REDISTR_FAN = 611,
	BLOW_ARM_GUARD = 612, BLOW_ARM = 613, BLOW_RAMP_GUARD = 614, BLOW_RAMP = 615,
	SMOKE = 616, FLR_HTR = 617, EXH_FAN_1 = 618, EXH_FAN_2 = 619,
	FWD_AISLE = 620, LIGHT_SEL = 621, JUMP_AFT = 622, EMERG_GUARD = 623, EMERG = 624,
	FLUOR = 625, INCAND = 626, PANEL = 627, DIGIT = 628, LCD = 629, FLOOD_PANEL = 630, FLOOD_TABLE = 631,
	ADS_LOCK_GUARD = 632, ADS_LOCK = 633, ADS_REL_GUARD = 634, ADS_REL = 635,
	LR_LOCK_GUARD = 636, LR_LOCK = 637, LR_REL_GUARD = 638, LR_REL = 639,
	RR_LOCK_GUARD = 640, RR_LOCK = 641, RR_REL_GUARD = 642, RR_REL = 643,
	DRG_L_GUARD = 644, DRG_L = 645, DRG_R_GUARD = 646, DRG_R = 647, TOW_GUARD = 648, TOW = 649,
	CDS_GUARD = 650, CDS = 651, DRG_JETT_GUARD = 652, DRG_JETT = 653, EDRG_GUARD = 654, EDRG = 655,
	AUX2 = 656, XFER = 657, AUX3 = 658, ELEC = 659,
	DR_OPEN = 660, DR_CLOSE = 661, DOOR_OPEN = 662, DOOR_CLOSE = 663, RAMP_OPEN = 664, RAMP_CLOSE = 665,
	ARM_L = 666, ARM_TOW = 667, ARM_R = 668,
	ADS_L_LOCK = 669, ADS_L_REL = 670, ADS_R_LOCK = 671, ADS_R_REL = 672,
	LOG_L_RAMP_LOCK = 673, LOG_L_RAMP_REL = 674, LOG_L_FLOOR_LOCK = 675, LOG_L_FLOOR_REL = 676,
	LOG_R_RAMP_LOCK = 677, LOG_R_RAMP_REL = 678, LOG_R_FLOOR_LOCK = 679, LOG_R_FLOOR_REL = 680,
	ARM_CDS = 681, SIDEWALL = 682, DROP_GP = 683, L_LOCK_SEL = 684, R_LOCK_SEL = 685, CDS_SEL = 686,
}
local GUARDED = {
	[613] = {guard = 612, hold = true},  [615] = {guard = 614},   -- RAMP BLOWDN ARM / RAMP
	[624] = {guard = 623},   -- COMP LIGHTS EMERG (ON / NORM)
	[633] = {guard = 632, hold = true},  [635] = {guard = 634, hold = true},   -- GANG LOCK BACKUP ADS LOCK / REL
	[637] = {guard = 636, hold = true},  [639] = {guard = 638, hold = true},   -- L RAILS LOCK / REL
	[641] = {guard = 640, hold = true},  [643] = {guard = 642, hold = true},   -- R RAILS LOCK / REL
	[645] = {guard = 644},               [647] = {guard = 646},   -- DROGUE CHUTE LEFT / RIGHT DEPLOY
	[649] = {guard = 648},               [651] = {guard = 650, hold = true},   -- TOW PLATE REL / CDS REL
	[653] = {guard = 652},               [655] = {guard = 654, hold = true},   -- DROGUE JETTISON / EMERG DROGUE
}
local GUARD_OF = {}
for a, g in pairs(GUARDED) do GUARD_OF[g.guard] = a end
local CMD_ARG = {}
for a = FIRST_ARG, LAST_ARG do CMD_ARG[device_commands["Button_" .. (a - 599)]] = a end

-- the state
local S = {
	sw = {},   -- [arg] = position
	lfcp = false, aux2 = false, aux3 = false, xfer = false,
	arm = {L = false, TOW = false, R = false, CDS = false},
	adsL = {}, adsR = {}, logL = {}, logR = {},
	mv = {},
	mvhold = {},   -- [key] = arg that must stay held for them to move
	drogue = false,   -- a drogue chute deployed and towed
	bkrel_n = 0,   -- backup releases (LM_BACKUP_REL_N)
	ads_seq = 0,   -- the pilots' ADS sequence last seen
	gates = {true, true, true, true, true},   -- CDS release gates 1 (forward) .. 5 (aft): whole
	sidewall = false, obigg = {false, false, false, false},
	bit_on = false, bit_page = 1, bit_t = 0, bit_vrfy = false,
	dim = false, test = false,
	rigged = false,   -- set up for the drop from the wheel (RIG)
	rig_type = 0,   -- ... for this drop type (1 / 2 / 3)
	spent = {L = false, R = false},
	rig_n = 0, rig_err = 0,
}
for a = FIRST_ARG, LAST_ARG do S.sw[a] = 0 end
for i = 1, 12 do S.adsL[i], S.adsR[i] = true, true end
for i = 1, 9 do S.logL[i], S.logR[i] = true, true end
local held = {}   -- buttons held now (this PC's mouse)

local SHARE = {"sw", "lfcp", "aux2", "aux3", "xfer", "arm", "adsL", "adsR", "logL", "logR", "mv", "mvhold", "drogue", "bkrel_n", "ads_seq", "gates", "sidewall",
               "obigg", "bit_on", "bit_page", "bit_t", "bit_vrfy", "dim", "rigged", "rig_type", "spent", "rig_n", "rig_err"}
crew.channel(10,
	function() return crew.pick(S, SHARE) end,
	function(t) crew.take(S, t, SHARE) end)

-- power
local function dc() return on("BUS_DC_1") end   -- forward loadmaster DC bus 1
local function lights_ac() return on("BUS_AC_1") or on("BUS_AC_4") end
local function lamp() return on("BUS_BATT") or on("BUS_DC_1") or on("BUS_DC_4") end
local function panel_on() return S.lfcp and dc() end
local function ground() return on("WOW") end

-- the ramp
local CMD_CANOPY = 71
local req_n = 0
local function ramp_req(r)
	req_n = req_n + 1
	out("LM_RAMP_REQ", r)
	out("LM_RAMP_REQ_N", req_n)
end
local function ramp_press(open, kind)
	if kind == "DOOR_RAMP" then ramp_req(open and 3 or 4)
	elseif kind == "DOOR" then ramp_req(open and 5 or 6)
	else ramp_req(open and 7 or 8) end
end
-- button released
local function ramp_release(kind)
	local upper, lower, st = get("RAMP_UPPER"), get("RAMP_LOWER"), get("RAMP_STATE")
	if kind == "RAMP" then ramp_req(1)
	elseif kind == "DOOR" then
		if upper > 0.001 and upper < 0.999 then ramp_req(2) end
	elseif not (st < 0.01 or st > 0.99 or math.abs(st - 0.75) < 0.01) then
		ramp_req(10)
	end
end
-- the blowdown: the ramp opens, not held
local function ramp_to(open) ramp_req(open and 3 or 4) end
local sync_t, sync_wait = 0, 0
local function ramp_sync()
	sync_wait = math.max(0, sync_wait - DT)
	if on("RAMP_DOOR0") ~= on("RAMP_WANT") then sync_t = sync_t + DT else sync_t = 0 end
	if sync_t > 0.3 and sync_wait <= 0 and not crew.follow() then
		pcall(dispatch_action, nil, CMD_CANOPY, 1)
		sync_t, sync_wait = 0, 1.5
	end
end
local RAMP_BTN = {}   -- [arg] = {open, kind}
RAMP_BTN[A.DR_OPEN], RAMP_BTN[A.DR_CLOSE] = {true, "DOOR_RAMP"}, {false, "DOOR_RAMP"}
RAMP_BTN[A.DOOR_OPEN], RAMP_BTN[A.DOOR_CLOSE] = {true, "DOOR"}, {false, "DOOR"}
RAMP_BTN[A.RAMP_OPEN], RAMP_BTN[A.RAMP_CLOSE] = {true, "RAMP"}, {false, "RAMP"}

-- locks
local MOVE_S = 2.5   -- gang actuator run time (Fig 1-303)
local BACKUP_S = 3.0
-- left locks forward LM AC bus 1, right AC bus 4
local function lock_power(name) return on(name:sub(-1) == "L" and "BUS_AC_1" or "BUS_AC_4") end
local function set_locks(name, from, to, locked, hold_arg)
	if not lock_power(name) then return end
	local t = S[name]
	for i = from, to do
		local k = name .. i
		if t[i] ~= locked or S.mv[k] then
			t[i] = locked
			S.mv[k] = hold_arg and BACKUP_S or MOVE_S
			S.mvhold[k] = hold_arg
		end
	end
end
local function sel(arg)
	local step = math.floor(S.sw[arg] * 12 + 0.5)
	return step == 0 and 0 or (13 - step)
end
local function ads_gang(name, arg, locked)
	local k = sel(arg)
	if k >= 1 then set_locks(name, k, 12, locked) end
end
local function drop_gp()
	local step = math.floor(S.sw[A.DROP_GP] * 10 + 0.5)
	return step == 0 and 0 or (11 - step)
end
local function cds_gate()
	local step = math.floor(S.sw[A.CDS_SEL] * 5 + 0.5)
	return step == 0 and 0 or (6 - step)
end
local function cut_gates()
	local g = cds_gate()
	if g < 1 then return false end
	for i = g, 5 do S.gates[i] = false end
	return true
end
local function armed(i)
	local k = drop_gp()
	return S.sidewall and on("BUS_DC_4") and k >= 1 and i >= k and i <= 10 and S.adsR[i] and S.mv["adsR" .. i] == nil
end

-- airdrop mechanisms
local function backup_release()   -- ads_panel.lua: the load goes (LM_BACKUP_REL_N)
	S.bkrel_n = S.bkrel_n + 1
	S.rigged = false
end
local function fire_pdm(side)
	if not dc() or S.spent[side] then return end
	S.arm[side] = false
	S.spent[side] = true
	S.drogue = true
end
local function fire_trm()
	if not dc() then return false end
	S.arm.TOW = false
	local extracted = S.drogue
	S.drogue = false
	return extracted
end

local lm_me, lm_others, lm_peers = false, {}, -1
local lm_id = math.floor((os.clock() * 1000003 + (os.time and os.time() or 0)) % 1000000000)
crew.on_up("lm_here", function(v)
	if type(v) == "table" and v.id and v.id ~= lm_id then lm_others[v.id] = (v.on == 1) or nil end
end)
local function lm_crew_update()
	local me, peers = get("C17_LM_HERE") > 0.5, get("C17_CREW_PEERS")
	if peers <= 0 then lm_others = {} end
	if me ~= lm_me or (peers > 0 and peers ~= lm_peers) then
		lm_me = me
		if peers > 0 then crew.up("lm_here", {id = lm_id, on = me and 1 or 0}) end
	end
	lm_peers = peers
end
local function lm_crewed()
	if lm_me then return true end
	for _k in pairs(lm_others) do return true end
	return false
end

local function inferred_type()
	local rails = math.floor(get("CARGO_RAILS") + 0.5)
	if get("AD_CARGO_N") < 0.5 and get("AD_TROOP_N") > 0.5 then return 1 end
	if rails == 2 then return 2 elseif rails == 1 then return 3 end
	return 1
end
local function mc_type()   -- the flight plan's drop, or nil
	if get("AD_HAS_DROP") < 0.5 then return nil end
	local t = math.floor(get("AD_TYPE") + 0.5)
	return (t >= 1 and t <= 3) and t or nil
end
local function drop_type()
	local t = mc_type()
	if t then return t end
	if S.rigged and S.rig_type >= 1 and S.rig_type <= 3 then return S.rig_type end
	return inferred_type()
end

local function knob_to(arg, value)
	pcall(function() dev:performClickableAction(device_commands["Button_" .. (arg - 599)], value, false) end)
	S.sw[arg] = value
end
local function rig_fail(err) S.rig_err = err end
local function rig(secure)
	S.rig_n = S.rig_n + 1
	if lm_crewed() then return rig_fail(3) end
	if not dc() then return rig_fail(1) end
	local t = mc_type() or inferred_type()
	local rails = math.floor(get("CARGO_RAILS") + 0.5)
	if not secure and t ~= 1 then
		if rails == 0 then return rig_fail(4) end
		if (t == 2 and rails ~= 2) or (t == 3 and rails ~= 1) then return rig_fail(5) end
		if t == 2 and S.spent.L and S.spent.R then return rig_fail(2) end
	end
	S.lfcp = true
	S.arm.L, S.arm.R, S.arm.TOW, S.arm.CDS = false, false, false, false
	knob_to(A.L_LOCK_SEL, 0); knob_to(A.R_LOCK_SEL, 0)
	if secure or t == 1 then
		knob_to(A.DROP_GP, 0); knob_to(A.CDS_SEL, 0)
		for _, name in ipairs({"adsL", "adsR"}) do set_locks(name, 1, 12, true) end
		for _, name in ipairs({"logL", "logR"}) do set_locks(name, 1, 9, true) end
	elseif t == 2 then   -- heavy equipment: this CARP group's pairs and aft
		local k = math.max(1, math.min(10, math.floor(get("AD_CARGO_PAIR") + 0.5)))
		knob_to(A.CDS_SEL, 0)
		knob_to(A.DROP_GP, (11 - k) / 10)
		knob_to(A.L_LOCK_SEL, (13 - k) / 12)
		knob_to(A.R_LOCK_SEL, 2 / 12)   -- 22-21: the ramp's pairs, which can't be armed
		S.sidewall = on("BUS_DC_4")
		set_locks("adsL", 1, k - 1, true); set_locks("adsL", k, 12, false)
		set_locks("adsR", 1, 10, true); set_locks("adsR", 11, 12, false)
		for _, name in ipairs({"logL", "logR"}) do set_locks(name, 1, 9, true) end
		if not S.spent.L then S.arm.L = true else S.arm.R = true end
		S.arm.TOW = true
	else
		local g = math.max(1, math.min(5, math.floor(get("AD_CARGO_GATE") + 0.5)))
		knob_to(A.DROP_GP, 0)
		knob_to(A.CDS_SEL, (6 - g) / 5)
		for _, name in ipairs({"adsL", "adsR"}) do set_locks(name, 1, 12, true) end
		for _, name in ipairs({"logL", "logR"}) do set_locks(name, 1, 9, false) end
		S.arm.CDS = true
	end
	S.rigged = not secure
	S.rig_type = secure and 0 or t
	S.rig_err = 0
end

-- commands
local BIT_PAGES = 2
local BIT_OFF_S = 180

function SetCommand(command, value)
	crew.touch()
	value = tonumber(value) or 0
	if command == CMD_BRTDIM then
		if value > 0.5 then S.dim = not S.dim end
		return
	elseif command == CMD_ANNTEST then
		S.test = value > 0.5
		return
	elseif command == CMD_RIG or command == CMD_SECURE then
		if value > 0.5 then rig(command == CMD_SECURE) end
		return
	end
	local a = CMD_ARG[command]
	if not a then return end
	local gsw = GUARDED[a]
	if gsw then
		local cur, new = S.sw[a], S.sw[a]
		if S.sw[gsw.guard] < 0.5 then new = 0
		elseif gsw.hold then new = (value > 0.5) and 1 or 0
		elseif value > 0.5 then new = 1 - cur
		elseif value < -0.5 then new = 0 end
		if new == cur then return end
		value = new
	elseif GUARD_OF[a] and value < 0.5 then   -- a guard closed: its switch back to OFF
		local sa = GUARD_OF[a]
		S.sw[sa] = 0; held[sa] = nil
	end
	if a == A.SMOKE then
		local pos = S.sw[a]
		if value > 0.5 then pos = (pos < -0.5) and 0 or 1
		elseif value < -0.5 then pos = (pos > 0.5) and 0 or -1
		elseif pos > 0.5 then pos = 0 end
		S.sw[a] = pos
		return
	end
	S.sw[a] = value
	if value < 0.5 then
		local rb = RAMP_BTN[a]
		if rb and held[a] and rb.on then ramp_release(rb[2]) end
		if rb then rb.on = nil end
		held[a] = nil
		return
	end
	if held[a] then return end
	held[a] = true
	local pnl = panel_on()
	if a == A.ELEC then
		if dc() then S.lfcp = not S.lfcp end
	elseif a == A.AUX2 and pnl then S.aux2 = not S.aux2
	elseif a == A.AUX3 and pnl then S.aux3 = not S.aux3
	elseif a == A.XFER and pnl then S.xfer = not S.xfer
	elseif RAMP_BTN[a] and pnl then RAMP_BTN[a].on = true; ramp_press(RAMP_BTN[a][1], RAMP_BTN[a][2])
	elseif a == A.ARM_L and pnl then S.arm.L = not S.arm.L and not S.spent.L
	elseif a == A.ARM_TOW and pnl then S.arm.TOW = not S.arm.TOW
	elseif a == A.ARM_R and pnl then S.arm.R = not S.arm.R and not S.spent.R
	elseif a == A.ARM_CDS and pnl then S.arm.CDS = not S.arm.CDS
	elseif a == A.ADS_L_LOCK and pnl then ads_gang("adsL", A.L_LOCK_SEL, true)
	elseif a == A.ADS_L_REL and pnl then ads_gang("adsL", A.L_LOCK_SEL, false)
	elseif a == A.ADS_R_LOCK and pnl then ads_gang("adsR", A.R_LOCK_SEL, true)
	elseif a == A.ADS_R_REL and pnl then ads_gang("adsR", A.R_LOCK_SEL, false)
	elseif a == A.LOG_L_RAMP_LOCK and pnl then set_locks("logL", 8, 9, true)
	elseif a == A.LOG_L_RAMP_REL and pnl then set_locks("logL", 8, 9, false)
	elseif a == A.LOG_L_FLOOR_LOCK and pnl then set_locks("logL", 1, 7, true)
	elseif a == A.LOG_L_FLOOR_REL and pnl then set_locks("logL", 1, 7, false)
	elseif a == A.LOG_R_RAMP_LOCK and pnl then set_locks("logR", 8, 9, true)
	elseif a == A.LOG_R_RAMP_REL and pnl then set_locks("logR", 8, 9, false)
	elseif a == A.LOG_R_FLOOR_LOCK and pnl then set_locks("logR", 1, 7, true)
	elseif a == A.LOG_R_FLOOR_REL and pnl then set_locks("logR", 1, 7, false)
	elseif a == A.SIDEWALL and on("BUS_DC_4") then S.sidewall = not S.sidewall
	elseif a == A.ADS_LOCK and S.sw[A.ADS_LOCK_GUARD] > 0.5 and dc() then set_locks("adsL", 1, 12, true, a); set_locks("adsR", 1, 12, true, a)
	elseif a == A.ADS_REL and S.sw[A.ADS_REL_GUARD] > 0.5 and dc() then set_locks("adsL", 1, 12, false, a); set_locks("adsR", 1, 12, false, a)
	elseif a == A.LR_LOCK and S.sw[A.LR_LOCK_GUARD] > 0.5 and dc() then set_locks("logL", 1, 9, true)
	elseif a == A.LR_REL and S.sw[A.LR_REL_GUARD] > 0.5 and dc() then set_locks("logL", 1, 9, false)
	elseif a == A.RR_LOCK and S.sw[A.RR_LOCK_GUARD] > 0.5 and dc() then set_locks("logR", 1, 9, true)
	elseif a == A.RR_REL and S.sw[A.RR_REL_GUARD] > 0.5 and dc() then set_locks("logR", 1, 9, false)
	elseif a == A.DRG_L and S.sw[A.DRG_L_GUARD] > 0.5 then fire_pdm("L")
	elseif a == A.DRG_R and S.sw[A.DRG_R_GUARD] > 0.5 then fire_pdm("R")
	elseif a == A.TOW and S.sw[A.TOW_GUARD] > 0.5 then
		if fire_trm() then backup_release() end
	elseif a == A.CDS and S.sw[A.CDS_GUARD] > 0.5 and on("BUS_DC_4") and cds_gate() >= 1 then
		cut_gates(); backup_release(); S.arm.CDS = false
	elseif a == A.DRG_JETT and S.sw[A.DRG_JETT_GUARD] > 0.5 and dc() then S.drogue = false
	elseif a == A.EDRG and S.sw[A.EDRG_GUARD] > 0.5 and lamp() then S.drogue = false
	elseif a == A.BLOW_RAMP and S.sw[A.BLOW_RAMP_GUARD] > 0.5 and S.sw[A.BLOW_ARM_GUARD] > 0.5
	       and S.sw[A.BLOW_ARM] > 0.5 and lamp() then ramp_to(true)
	-- maintenance monitor
	elseif a == A.BIT_ON and dc() then S.bit_on, S.bit_page, S.bit_t, S.bit_vrfy = not S.bit_on, 1, 0, false
	elseif a == A.BIT_FWD and S.bit_on then S.bit_page, S.bit_t, S.bit_vrfy = S.bit_page % BIT_PAGES + 1, 0, false
	elseif a == A.BIT_BACK and S.bit_on then S.bit_page, S.bit_t, S.bit_vrfy = (S.bit_page - 2) % BIT_PAGES + 1, 0, false
	elseif a == A.BIT_VRFY and S.bit_on then S.bit_t, S.bit_vrfy = 0, true
	-- OBIGG SYSTEM switchlights: ground only
	elseif a == A.OBIGG_APU and ground() and dc() then S.obigg[1] = not S.obigg[1]
	elseif a == A.OBIGG_XFEED and ground() and dc() then S.obigg[2] = not S.obigg[2]
	elseif a == A.OBIGG_FANS and ground() and dc() then S.obigg[3] = not S.obigg[3]
	elseif a == A.OBIGG_GND and ground() and dc() then S.obigg[4] = not S.obigg[4]
	end
end

-- lights
local DIM = 0.3
local LIGHTS = {}   -- [arg] = value before test / dim
local function L(arg, v) LIGHTS[arg] = v and 1 or 0 end

local press_avail = {false, false, false, false}
local BLINK_T = 0
local function hyd_press_avail(n)
	local psi = get("HYD_PRESS_" .. n)
	if psi >= 2700 then press_avail[n] = true elseif psi < 2200 then press_avail[n] = false end
	return press_avail[n]
end

function update()
	crew.update()
	ramp_sync()
	local dcp, pnl, lmp = dc(), panel_on(), lamp()
	if not dcp then S.lfcp, S.bit_on = false, false end
	if not pnl then S.aux2, S.aux3, S.xfer = false, false, false end
	if not ground() then for i = 1, 4 do S.obigg[i] = false end end
	for k, t in pairs(S.mv) do
		local h = S.mvhold[k]
		local powered = lock_power(k:sub(1, 4))
		if powered and (not h or S.sw[h] > 0.5) then
			t = t - DT
			if t <= 0 then S.mv[k], S.mvhold[k] = nil, nil else S.mv[k] = t end
		end
	end
	-- the pilots' ADS sequence
	local seq, ad_type = math.floor(get("ADS_SEQ") + 0.5), drop_type()
	if seq ~= S.ads_seq and not crew.follow() then
		if seq == 2 and S.ads_seq == 1 and ad_type == 2 then   -- READY/DROGUE: the armed PDM(s) fire
			if S.arm.L then fire_pdm("L") end
			if S.arm.R then fire_pdm("R") end
		elseif seq == 3 and ad_type == 2 then fire_trm(); S.rigged = false   -- JUMP/RELEASE: the TRM (this pass spent)
		elseif seq == 3 and ad_type ~= 1 and ad_type ~= 2 then   -- CDS: the selected gates release
			if S.arm.CDS then cut_gates() end
			S.arm.CDS = false
			S.rigged = false
		end
	end
	S.ads_seq = seq
	out("LM_BACKUP_REL_N", S.bkrel_n)
	out("LM_DROGUE", b(S.drogue))
	out("LM_TRM_ARMED", b(S.arm.TOW))
	out("LM_RIGGED", b(S.rigged))
	out("LM_RIG_N", S.rig_n); out("LM_RIG_ERR", S.rig_err)
	out("LM_DROGUES", (S.spent.L and 0 or 1) + (S.spent.R and 0 or 1))
	lm_crew_update()
	out("C17_LM_CREWED", b(lm_crewed()))
	out("LM_DROP_TYPE", drop_type())
	out("LM_DROP_TYPE_MC", mc_type() and 1 or 0)
	if ground() and get("RAMP_STATE") < 0.01 then S.spent.L, S.spent.R = false, false end
	if ground() and cds_gate() == 0 and not S.arm.CDS then for i = 1, 5 do S.gates[i] = true end end
	do
		local function mask(name, n)
			local m = 0
			for i = 1, n do if S[name][i] or S.mv[name .. i] then m = m + 2 ^ (i - 1) end end
			return m
		end
		local arm, gates = 0, 0
		for i = 1, 10 do if armed(i) then arm = arm + 2 ^ (i - 1) end end
		local cds_rigged = cds_gate() >= 1 or S.arm.CDS
		for i = 1, 5 do if S.gates[i] and cds_rigged then gates = gates + 2 ^ (i - 1) end end
		out("LM_HOLD_ADS_L", mask("adsL", 12)); out("LM_HOLD_ADS_R", mask("adsR", 12)); out("LM_HOLD_ARM_R", arm)
		out("LM_HOLD_LOG_L", mask("logL", 9)); out("LM_HOLD_LOG_R", mask("logR", 9))
		out("LM_HOLD_GATES", gates)
		out("LM_HOLD_VALID", 1)
	end

	-- this panel's part of the airdrop logic
	do
		local door_up = get("RAMP_UPPER") >= 0.99
		local pdm = S.arm.L or S.arm.R
		local cds_armed = S.arm.CDS and cds_gate() >= 1
		local k = drop_gp()
		local locks_free = k >= 1
		for i = k, 12 do   -- left released; right armed or released (item 9)
			if k >= 1 and (S.adsL[i] or S.mv["adsL" .. i] or S.mv["adsR" .. i] or (S.adsR[i] and not armed(i))) then locks_free = false end
		end
		out("LM_ADS_LOGIC_1", b(not pdm and not S.arm.TOW and cds_gate() == 0 and not S.arm.CDS))
		local he = cds_gate() == 0 and not S.arm.CDS and pnl and door_up and locks_free and S.arm.TOW
		out("LM_ADS_LOGIC_2", b(he and pdm))
		out("LM_ADS_WHY_2", ((cds_gate() ~= 0 or S.arm.CDS) and 1) or (not pnl and 2) or (not door_up and 3) or (k < 1 and 4)
			or (not locks_free and 5) or (not S.arm.TOW and 6) or (not pdm and 7) or 0)
		out("LM_ADS_WHY_3", ((pdm or S.arm.TOW) and 11) or (k ~= 0 and 12) or (not pnl and 13) or (not door_up and 14)
			or (cds_gate() < 1 and 15) or (not S.arm.CDS and 16) or 0)
		out("LM_ADS_LOGIC_2A", b(he))
		out("LM_ADS_LOGIC_3", b(not pdm and not S.arm.TOW and k == 0 and pnl and door_up and cds_armed))
	end
	if S.bit_on then
		S.bit_t = S.bit_t + DT
		if S.bit_t >= BIT_OFF_S then S.bit_on = false end
	end

	-- requests to the other systems
	out("LM_AUX_2_ON", b(S.aux2))
	out("LM_AUX_3_ON", b(S.aux3))
	out("LM_XFER_ON", b(S.xfer))
	out("LM_LFCP_ON", b(pnl))

	-- lighting
	local ac = lights_ac()
	out("LM_L_1300", ac and S.sw[A.PANEL] or 0)
	out("LM_L_1301", (ac and pnl) and S.sw[A.LCD] or 0)
	out("LM_L_1302", ac and S.sw[A.DIGIT] or 0)
	out("LM_L_1303", ac and S.sw[A.FLOOD_PANEL] or 0)
	out("LM_L_1304", ac and S.sw[A.FLOOD_TABLE] or 0)
	do
		local white = S.sw[A.LIGHT_SEL] > 0.5
		local function step(v) return ac and math.floor(math.max(0, math.min(1, v)) * 20 + 0.5) / 20 or 0 end
		bay_light(1222, white and step(S.sw[A.FLUOR]) or 0)
		bay_light(1220, white and step(S.sw[A.INCAND]) or 0)
		bay_light(1221, (not white) and step(S.sw[A.INCAND]) or 0)
	end

	-- LM FWD CONTR buttons
	L(1310, pnl and S.aux2); L(1311, pnl and S.xfer); L(1312, pnl and S.aux3); L(1313, pnl)
	L(1341, pnl and held[A.DR_OPEN]); L(1342, pnl and held[A.DR_CLOSE])
	L(1343, pnl and held[A.DOOR_OPEN]); L(1344, pnl and held[A.DOOR_CLOSE])
	L(1345, pnl and held[A.RAMP_OPEN]); L(1346, pnl and held[A.RAMP_CLOSE])
	L(1347, pnl and S.arm.L); L(1348, pnl and S.arm.TOW); L(1349, pnl and S.arm.R); L(1350, pnl and S.arm.CDS)
	local function lr(arg, t, from, to)
		local l, r = true, true
		for i = from, to do if t[i] then r = false else l = false end end
		L(arg, pnl and l); L(arg + 1, pnl and r)
	end
	local kl, kr = math.max(sel(A.L_LOCK_SEL), 1), math.max(sel(A.R_LOCK_SEL), 1)
	lr(1351, S.adsL, kl, 12); lr(1353, S.adsR, kr, 12)
	lr(1355, S.logL, 8, 9); lr(1357, S.logL, 1, 7); lr(1359, S.logR, 8, 9); lr(1361, S.logR, 1, 7)
	L(1363, on("BUS_DC_4") and S.sidewall)
	-- jump lights
	L(1364, on("ADS_BAY_RED")); L(1365, on("ADS_ARM_LT")); L(1366, on("ADS_BAY_AMBER")); L(1367, on("ADS_BAY_GREEN"))
	L(1400, lmp and not on("BUS_AC_1")); L(1401, lmp and not on("BUS_AC_4"))
	L(1402, lmp and not on("BUS_DC_1")); L(1403, lmp and not on("BUS_DC_4"))
	for arg = 1412, 1429 do L(arg, false) end
	L(1412, lmp and get("RAMP_UPPER") > 0.01)   -- CARGO
	L(1415, lmp and get("RAMP_LOWER") > 0.01)   -- RAMP
	local smoke_test = (S.sw[A.SMOKE] > 0.5 and lmp) or on("SMOKE_DET_TEST_LIGHT")
	for n = 1, 14 do L(1429 + n, smoke_test) end
	-- aeromedical 60 Hz FAIL / RESET: no failures
	L(1450, false); L(1451, false)
	-- OBIGG SYSTEM: SEL white, OPEN / ON green
	for i = 1, 4 do
		L(1450 + 2 * i, dcp and S.obigg[i])
		L(1451 + 2 * i, dcp and S.obigg[i] and ground())
	end

	-- ANN/DIGIT TEST: every light; ANN BRT/DIM
	local test = S.test and lmp
	local k = S.dim and DIM or 1
	for arg, v in pairs(LIGHTS) do out("LM_L_" .. arg, (test and 1 or v) * k) end

	-- the windows
	out("LM_W_POWER", b(pnl or test))
	out("LM_W_DIM_STEP", (S.dim and not test) and 1 or 0)   -- ANN BRT / DIM (one 40 % layer)
	local lcd = S.sw[A.LCD]   -- LCD knob: 0 off .. 4 dimmest .. 0 full
	out("LM_BIT_DIM_STEP", test and 0 or ((lcd < 0.02 or not ac) and 5 or math.floor((1 - lcd) * 4 + 0.5)))
	-- LM FWD CONTR annunciators
	local function W(name, v) out("LM_W_" .. name, b(test or (pnl and v))) end
	for _, n in ipairs({2, 3}) do
		W("HYD_AUX_" .. n, on("HYD_AUX_ON_" .. n))
		W("HYD_PRESS_" .. n, hyd_press_avail(n))
		W("HYD_HOT_" .. n, false)
		W("HYD_QTY_LOW_" .. n, on("HYD_QTY_LOW_" .. n))
	end
	W("HYD_XFER", on("HYD_XFER_ON"))
	W("DOOR_SYS_ARMED", true)   -- armed with power (para 1-1651)
	local up, lo, st = get("RAMP_UPPER"), get("RAMP_LOWER"), get("RAMP_STATE")
	W("DOOR_NOT_LKD", up > 0.01 and up < 0.99)
	W("DOOR_UP_LKD", up >= 0.99)
	W("RAMP_NOT_LOCKED", lo > 0.01)
	W("RAMP_AIRDROP_POS", st > 0.74 and st < 0.76)
	W("ELEC_AVAIL", true)
	out("LM_W_ELEC_AVAIL", b(test or dcp))
	W("ELEC_ON", true)
	W("ELEC_AFT_PNL_ON", false)
	W("TROOP_NOT_LOCKED", false); W("TROOP_DFTR_NOT_STOWED", false); W("TROOP_JUMP_POS", false)
	W("ARM_L_CHUTE", S.arm.L); W("ARM_R_CHUTE", S.arm.R); W("ARM_TOW_REL", S.arm.TOW)
	W("ARM_CDS", S.arm.CDS and cds_gate() >= 1)
	BLINK_T = (BLINK_T + DT) % 0.25
	local blink_on = BLINK_T < 0.125   -- 4 / s
	local function shown(name, i) return S[name][i] and (S.mv[name .. i] == nil or blink_on) or
	                                     (not S[name][i] and S.mv[name .. i] ~= nil and blink_on) end
	for i = 1, 12 do
		W("ADS_L_" .. i, shown("adsL", i))
		W("ADS_R_" .. i, shown("adsR", i))
		W("ADS_A_" .. i, armed(i))
	end
	for i = 1, 9 do
		W("LOG_L_" .. i, shown("logL", i))
		W("LOG_R_" .. i, shown("logR", i))
	end
	for i = 7, 9 do
		for _, side in ipairs({"L", "R"}) do
			local name = "log" .. side
			local v = S[name][i] and 3 or 1
			if S.mv[name .. i] and not blink_on then v = 0 end
			if not pnl then v = 0 end
			if test then v = 2 end
			out("LM_W_LIP_" .. side .. "_" .. i, v)
		end
	end
	-- maintenance monitor
	local bit = (S.bit_on and dcp) or test
	out("LM_BIT_POWER", b(bit))
	out("LM_BIT_PAGE", test and 0 or S.bit_page)   -- 0 = all segments (test)
	out("LM_BIT_VRFY", b(S.bit_vrfy))
	-- OBIGGS pressures, a digit a cell
	for _, side in ipairs({"L", "R"}) do
		local v = math.max(0, math.min(9999, math.floor(get("OBIGGS_" .. side .. "_PSI") / 10 + 0.5) * 10))
		out("LM_BIT_OBIGGS_" .. side, v)
		for d = 1, 4 do
			local place = 10 ^ (d - 1)
			out("LM_BIT_OBIGGS_" .. side .. "_D" .. d, (v >= place or d == 1) and (math.floor(v / place) % 10) or -1)
		end
	end

	-- control positions
	for a = FIRST_ARG, LAST_ARG do out("LM_SW_" .. a, S.sw[a]) end
	for a in pairs(GUARDED) do out("LM_GSW_" .. a, 1 - S.sw[a]) end
end

function post_initialize()
	local birth = LockOn_Options.init_conditions and LockOn_Options.init_conditions.birth_place
	if birth == "GROUND_HOT" or birth == "AIR_HOT" then
		S.lfcp = true
		-- the light knobs part way up
		for a, v in pairs({[A.PANEL] = 0.6, [A.DIGIT] = 0.8, [A.LCD] = 0.8}) do
			pcall(function() dev:performClickableAction(device_commands["Button_" .. (a - 599)], v, false) end)
			S.sw[a] = v
		end
	end
	update()
end

need_to_be_closed = false
