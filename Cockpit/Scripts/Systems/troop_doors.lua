-- Troop doors (device TROOP_DOORS): lock, operating handle, lift
dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.script_path .. "command_defs.lua")
local crew = dofile(LockOn_Options.script_path .. "Systems/crew_share.lua")

local dev = GetSelf()
local DT = 0.05
make_default_activity(DT)

local LOCK_S, HANDLE_S, FORCE_S, LIFT_S = 0.5, 0.5, 1.3, 2.5
local HITCH_S, HITCH_BACK_S = 0.45, 0.2
local JERK, JERK_S = 0.08, 0.07
local INBOARD = 0.25
local CRACK = 0.45
local PRESSURE_HOLDS = false
local PRESSURE_HOLD = 0.3

local DOORS = {
	{side = "L", lock = device_commands.Button_1, handle = device_commands.Button_2, grab = device_commands.Button_3, lift_arg = 1610},
	{side = "R", lock = device_commands.Button_4, handle = device_commands.Button_5, grab = device_commands.Button_6, lift_arg = 1613},
}
for _i, d in ipairs(DOORS) do
	dev:listen_command(d.lock); dev:listen_command(d.handle); dev:listen_command(d.grab)
	d.unlocked, d.lifted = false, false
	d.lift_a, d.rest_t, d.sent_t = 0, 0, 99
	d.hold, d.hitch_t = 0, 0
	d.lock_a, d.handle_a, d.pos = 0, 0, 0
	d.p_lock = get_param_handle("TROOP_DOOR_" .. d.side .. "_LOCK")
	d.p_handle = get_param_handle("TROOP_DOOR_" .. d.side .. "_HANDLE")
	d.p_pos = get_param_handle("TROOP_DOOR_" .. d.side .. "_POS")
	d.p_open = get_param_handle("TROOP_DOOR_" .. d.side .. "_OPEN")
	d.p_unlocked = get_param_handle("TROOP_DOOR_" .. d.side .. "_UNLOCKED")
end
local p_dp = get_param_handle("PRESS_DP")

local function toward(v, target, step)
	if v < target then return math.min(target, v + step) end
	return math.max(target, v - step)
end

local SHARE = {"unlocked", "lifted", "hold", "hitch_t", "lock_a", "handle_a", "lift_a", "pos"}
crew.channel(11,
	function() return {crew.pick(DOORS[1], SHARE), crew.pick(DOORS[2], SHARE)} end,
	function(t)
		for i = 1, 2 do
			if type(t[i]) == "table" then
				local d = DOORS[i]
				local mine = d.lift_a
				crew.take(d, t[i], SHARE)
				if (d.lifted and mine > d.lift_a) or (not d.lifted and mine < d.lift_a) then d.lift_a = mine end
			end
		end
	end)

local function lift_arg(d)
	if not get_cockpit_draw_argument_value then return nil end
	local ok, v = pcall(get_cockpit_draw_argument_value, d.lift_arg)
	return ok and tonumber(v) or nil
end
local sending = false

function SetCommand(command, value)
	crew.touch()
	value = tonumber(value) or 0
	for _i, d in ipairs(DOORS) do
		if command == d.grab then
			if sending then
			elseif value > 0.5 then
				if d.handle_a >= 0.999 then d.lifted = true end
			else d.lifted = false end
		elseif command == d.handle then
			d.hold = (value > 0 and 1) or (value < 0 and -1) or 0
			if d.hold == 0 then d.hitch_t = 0 end
		elseif value == 0 then
		elseif command == d.lock then
			if not d.unlocked then d.unlocked = true
			elseif d.handle_a <= 0.001 and d.pos <= 0.001 then d.unlocked = false end
		end
	end
end

local function turn_handle(d)
	if d.hold == 0 or d.pos > INBOARD + 0.001 then return end
	local a = d.handle_a
	if d.hold > 0 then
		if a < CRACK then
			if d.unlocked and d.lock_a >= 0.999 then a = math.min(CRACK, a + DT / HANDLE_S * CRACK) end
		elseif a == CRACK then
			d.hitch_t = d.hitch_t + DT
			if d.hitch_t >= HITCH_S and (not PRESSURE_HOLDS or (tonumber(p_dp:get()) or 0) <= PRESSURE_HOLD) then a = a + 0.0001 end
		elseif a < CRACK + JERK then a = math.min(CRACK + JERK, a + DT / JERK_S * JERK)
		else a = math.min(1, a + DT / FORCE_S * (1 - CRACK - JERK)) end
	else
		if a > CRACK then a = math.max(CRACK, a - DT / FORCE_S * (1 - CRACK)); d.hitch_t = 0
		elseif a == CRACK and d.hitch_t < HITCH_BACK_S then d.hitch_t = d.hitch_t + DT
		else a = math.max(0, a - DT / HANDLE_S * CRACK) end
	end
	if a ~= CRACK then d.hitch_t = (d.hold < 0 and a < CRACK) and d.hitch_t or 0 end
	d.handle_a = a
end

local function lift(d)
	local target = d.lifted and 1 or 0
	local a = lift_arg(d)
	if not a then d.lift_a = toward(d.lift_a, target, DT / LIFT_S); return end
	local was = d.arg_was
	local moving = was ~= nil and math.abs(a - was) > 1e-5
	d.arg_was = a
	d.sent_t = d.sent_t + DT
	if moving then
		if d.rest_t > 0 then d.with_door = d.handle_a >= 0.999 and math.abs(d.lift_a - was) < 0.05 end
		d.rest_t = 0
		if d.with_door then d.lift_a = math.max(0, math.min(1, a)) end
		return
	end
	d.rest_t = d.rest_t + DT
	if math.abs(a - target) < 0.001 then d.lift_a = toward(d.lift_a, target, DT / LIFT_S)
	elseif d.rest_t >= 0.25 and d.sent_t >= LIFT_S + 1.0 then
		d.sent_t = 0
		sending = true
		pcall(function() dev:performClickableAction(d.grab, target, false) end)
		sending = false
	end
end

function update()
	crew.update()
	for _i, d in ipairs(DOORS) do
		d.lock_a = toward(d.lock_a, d.unlocked and 1 or 0, DT / LOCK_S)
		turn_handle(d)
		lift(d)
		if d.handle_a < 0.999 then d.pos = INBOARD * math.max(0, (d.handle_a - CRACK) / (1 - CRACK))
		else d.pos = INBOARD + (1 - INBOARD) * d.lift_a end
		d.p_lock:set(d.lock_a); d.p_handle:set(d.handle_a); d.p_pos:set(d.pos)
		d.p_open:set(d.pos >= 0.98 and 1 or 0)
		d.p_unlocked:set((d.lock_a > 0.01 or d.pos > 0.001) and 1 or 0)
	end
end

function post_initialize()
	update()
end

need_to_be_closed = false
