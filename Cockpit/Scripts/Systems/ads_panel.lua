-- Pilots' ADS panel (aerial delivery): TO 1C-17A-1 Fig 1-302, logic para 1-1737
dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.script_path .. "command_defs.lua")
local crew = dofile(LockOn_Options.script_path .. "Systems/crew_share.lua")

local dev = GetSelf()
local DT = 0.05
make_default_activity(DT)

local C = {RED = device_commands.Button_1, READY_GUARD = device_commands.Button_2, READY = device_commands.Button_3,
           REL_GUARD = device_commands.Button_4, REL = device_commands.Button_5, MODE = device_commands.Button_6,
           RAMP = device_commands.Button_7}
for _k, c in pairs(C) do dev:listen_command(c) end

local P = {}
local function p(name) P[name] = P[name] or get_param_handle(name); return P[name] end
local function get(name) return tonumber(p(name):get()) or 0 end
local function out(name, v) p(name):set(v) end

local S = {seq = 0, man = false, guard_ready = false, guard_rel = false, released = false, release_n = 0,
           green_was = false, ramp_sw = 0, ramp_t = 0}
local RAMP_HOLD_S = 40.0
local NO_GROUND_INHIBIT = false
local CMD_CANOPY = 71

local function powered() return get("DC_POWER") > 0.5 end
local function airborne() return get("WOW") < 0.5 end
local function drop_type()
	local t = math.floor(get("LM_DROP_TYPE") + 0.5)
	if t >= 1 and t <= 3 then return t end
	t = math.floor(get("AD_TYPE") + 0.5)
	return (t >= 1 and t <= 3) and t or 3
end
local function ramp_in_position() local r = get("RAMP_STATE"); return r > 0.74 and r < 0.76 end
local function jump_position(side) return get("TROOP_DOOR_" .. side .. "_OPEN") > 0.5 end
local function armed()
	if S.seq < 1 or S.released or not powered() or not airborne() then return false end
	if drop_type() == 1 then
		if not (ramp_in_position() or jump_position("L") or jump_position("R")) then return false end
	elseif not ramp_in_position() then return false end
	if drop_type() >= 2 and get("AD_CARGO_N") < 0.5 then return false end
	local t = drop_type()
	local logic = (t == 2 and S.seq >= 2) and "LM_ADS_LOGIC_2A" or ("LM_ADS_LOGIC_" .. t)
	if get(logic) < 0.5 then return false end
	return true
end
local function why_not()
	local t = drop_type()
	local name = ({"personnel", "heavy equipment", "CDS"})[t] or "?"
	local w
	if S.seq < 1 then w = "RED LT first"
	elseif S.released then w = "this pass has been released: RED LT again"
	elseif not powered() then w = "no DC power"
	elseif not airborne() then w = "on the ground"
	elseif t == 1 and not (ramp_in_position() or jump_position("L") or jump_position("R")) then w = "the ramp is not in the airdrop position and no troop door is open"
	elseif t ~= 1 and not ramp_in_position() then w = "the ramp is not in the airdrop position"
	elseif t >= 2 and get("AD_CARGO_N") < 0.5 then w = "nothing on board is set to drop"
	elseif t == 1 then w = "the loadmaster station is not set for personnel (CHUTE / TOW REL / CDS armed, or a gate selected)"
	else
		local code = math.floor(get(t == 2 and "LM_ADS_WHY_2" or "LM_ADS_WHY_3") + 0.5)
		w = ({[1] = "a CDS gate is selected or CDS is armed", [2] = "the loadmaster's panel is off (ELEC)", [3] = "the cargo door is not up and locked",
			[4] = "DROP GP is at SAFE", [5] = "a lock of the drop group is in the way: left locks released, right locks released or armed (R ARM)",
			[6] = "TOW REL is not armed", [7] = "no CHUTE is armed",
			[11] = "a CHUTE or TOW REL is armed", [12] = "DROP GP is not at SAFE", [13] = "the loadmaster's panel is off (ELEC)",
			[14] = "the cargo door is not up and locked", [15] = "no CDS gate is selected", [16] = "CDS is not armed"})[code]
			or "the loadmaster station is not set for it"
	end
	pcall(print_message_to_user, "ADS (" .. name .. " drop): " .. w, 5)
end
local function go_green()
	S.seq, S.released = 3, true
	S.release_n = S.release_n + 1
	out("ADS_RELEASE_N", S.release_n)
end

local function ramp_to(open)
	if crew.follow() then return end
	local heading_open = get("RAMP_TARGET") > 0.5
	if heading_open == open then return end
	if not pcall(dispatch_action, nil, CMD_CANOPY, 1) then
		local r = GetDevice(devices.CARGO_RAMP)
		if r then pcall(function() r:performClickableAction(open and device_commands.Button_2 or device_commands.Button_3, 1) end) end
	end
end

local SHARE = {"seq", "man", "guard_ready", "guard_rel", "released", "release_n", "ramp_sw", "ramp_t", "green_was"}
crew.channel(8,
	function() return crew.pick(S, SHARE) end,
	function(t) crew.take(S, t, SHARE) end)

function SetCommand(command, value)
	crew.touch()
	value = tonumber(value) or 0
	if command == C.MODE then S.man = value > 0.5
	elseif command == C.READY_GUARD then S.guard_ready = value > 0.5
	elseif command == C.REL_GUARD then S.guard_rel = value > 0.5
	elseif command == C.RED and value > 0.5 and powered() then
		if S.seq == 0 then S.seq = 1 elseif S.seq == 1 then S.seq = 0 else S.seq = 1 end
		S.released = false
	elseif command == C.READY and value > 0.5 and S.guard_ready then
		if S.seq == 1 and armed() then S.seq = 2 elseif S.seq <= 1 and not crew.follow() then why_not() end
	elseif command == C.REL and value > 0.5 and S.guard_rel then
		local at = S.seq == 2 or (S.seq == 1 and drop_type() == 1)
		if at and S.man and armed() then go_green() elseif at and S.man and not crew.follow() then why_not() end
	elseif command == C.RAMP then
		S.ramp_hand = (value > 0 and 1) or (value < 0 and -1) or 0
		if value ~= 0 and S.ramp_sw == 0 and powered() and (airborne() or NO_GROUND_INHIBIT) then
			S.ramp_sw, S.ramp_t = (value > 0) and 1 or -1, 0
			ramp_to(S.ramp_sw > 0)
		end
	end
end

local bkrel_seen = nil   -- LM_BACKUP_REL_N already acted on
function update()
	crew.update()
	local bk = get("LM_BACKUP_REL_N")
	if bkrel_seen == nil then bkrel_seen = bk end
	if bk ~= bkrel_seen then
		bkrel_seen = bk
		if powered() and airborne() and not crew.follow() then
			S.released = true
			S.release_n = S.release_n + 1
			out("ADS_RELEASE_N", S.release_n)
		end
	end
	if not powered() then S.seq, S.released = 0, false end
	if S.ramp_sw ~= 0 then
		S.ramp_t = S.ramp_t + DT
		local r = get("RAMP_STATE")
		local done = (S.ramp_sw > 0 and (r > 0.74 and r ~= 0.5)) or (S.ramp_sw < 0 and r <= 0)
		if done or S.ramp_t >= RAMP_HOLD_S or not powered() then S.ramp_sw = 0 end
	end
	-- the sequence
	local arm = armed()
	local t_now = drop_type()
	if S.seq == 2 and not arm then S.seq = 1 end
	local green = get("AD_GREEN") > 0.5
	if green and not S.green_was and not S.man and (S.seq == 2 or (S.seq == 1 and t_now == 1)) and arm then go_green() end
	S.green_was = green
	local red = get("AD_RED") > 0.5
	if red and not S.red_was and not S.man and S.seq == 3 and not crew.follow() then S.seq = 1 end
	S.red_was = red
	local run_in = math.floor(get("AD_STATE") + 0.5) == 2
	if run_in and not S.run_in_was and S.seq == 1 and not crew.follow() then S.released = false end
	S.run_in_was = run_in
	local on = powered()
	local t = drop_type()
	out("ADS_DROP_TYPE", t)
	out("ADS_MODE_MAN", S.man and 1 or 0)
	out("ADS_SEQ", S.seq)
	out("ADS_RAMP_SW", (S.ramp_sw ~= 0) and S.ramp_sw or (S.ramp_hand or 0))
	out("ADS_RED_LT", (on and S.seq == 1) and 1 or 0)
	out("ADS_ARM_LT", (on and arm and S.seq <= 2) and 1 or 0)
	out("ADS_READY_LT", (on and S.seq == 2 and t ~= 2) and 1 or 0)
	out("ADS_DRG_LT", (on and S.seq == 2 and t == 2) and 1 or 0)
	out("ADS_JUMP_LT", (on and S.seq == 3 and t == 1) and 1 or 0)
	out("ADS_REL_LT", (on and S.seq == 3 and t ~= 1) and 1 or 0)
	out("ADS_AIRDROP_POS_LT", (on and ramp_in_position()) and 1 or 0)
	out("ADS_JUMP_POS_L_LT", (on and jump_position("L")) and 1 or 0)
	out("ADS_JUMP_POS_R_LT", (on and jump_position("R")) and 1 or 0)
	out("ADS_BAY_RED", (on and S.seq == 1) and 1 or 0)
	out("ADS_BAY_AMBER", (on and S.seq == 2) and 1 or 0)
	out("ADS_BAY_GREEN", (on and S.seq == 3) and 1 or 0)
end

function post_initialize()
	S.release_n = 0
	out("ADS_RELEASE_N", 0)
	update()
end

need_to_be_closed = false
