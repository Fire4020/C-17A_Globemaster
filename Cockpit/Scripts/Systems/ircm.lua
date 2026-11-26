-- AN/AAQ-24(V)12 Infrared Countermeasures (IRCM) system: the directional laser jammer
dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.script_path .. "command_defs.lua")

local dev = GetSelf()
local DT  = 0.1
make_default_activity(DT)

local ARG_JAM   = 497
                           -- and in the server script
local RANGE_M   = 9000
local MIN_CLOSE = 60
local HOLD_S    = 1.5
local PBIT_S    = 20       -- power-on BIT / warm-up
local AIR_S     = 2

local P = get_param_handle
local p_mode, p_ready, p_jam, p_msl, p_fault = P("IRCM_MODE"), P("IRCM_READY"), P("IRCM_JAM"), P("IRCM_MSL"), P("IRCM_FAULT")
local p_bus, p_wow, p_flares = P("BUS_DC_2"), P("WOW"), P("CMDS_DISPENSING")
local p_seq, p_n, p_state = P("C17_MLWS_SEQ"), P("C17_MLWS_N"), P("C17_MLWS_STATE")
local p_c = {}
for i = 1, 8 do p_c[i] = {id = P("C17_MLWS_" .. i .. "_ID"), dist = P("C17_MLWS_" .. i .. "_DIST")} end

local CMD_MODE = device_commands.Button_1
dev:listen_command(CMD_MODE)

local mode     = 0
local warm     = 0         -- s of warm-up done
local airborne = 0         -- s with weight off wheels
local clock    = 0
local seq, prev = nil, {}  -- EFM list last read; [id] = {dist, t}
local seen_at  = -100      -- when a closing missile was last seen
local drawn    = nil

-- a missile closing on the aircraft in the EFM's list?
local function closing_missile()
	local s = p_seq:get()
	if s == seq then return end
	seq = s
	local now = {}
	local n = math.min(8, math.floor(p_n:get() + 0.5))
	for i = 1, n do
		local id, dist = p_c[i].id:get(), p_c[i].dist:get()
		now[id] = {dist = dist, t = clock}
		local was = prev[id]
		if was and clock > was.t and dist > 1 and dist < RANGE_M and (was.dist - dist) / (clock - was.t) > MIN_CLOSE then
			seen_at = clock
		end
	end
	prev = now
end

function SetCommand(command, value)
	if command == CMD_MODE and value > 0.5 then
		mode = (mode + 1) % 3
		if mode == 0 then warm = 0 end
	end
end

function post_initialize()
	local birth = LockOn_Options.init_conditions and LockOn_Options.init_conditions.birth_place
	if birth == "GROUND_HOT" or birth == "AIR_HOT" then mode = 2; warm = PBIT_S end
	if birth == "AIR_HOT" then airborne = AIR_S end
end

function update()
	clock = clock + DT
	local powered = mode >= 1 and p_bus:get() > 0.5
	if powered then warm = math.min(PBIT_S, warm + DT) else warm = 0 end
	if p_wow:get() < 0.5 then airborne = math.min(AIR_S + 1, airborne + DT) else airborne = 0 end
	local ready = powered and mode == 2 and warm >= PBIT_S

	if p_state:get() == 1 then closing_missile() end
	local jam = ready and airborne > AIR_S and (clock - seen_at) < HOLD_S

	local msl = jam
	if jam and p_flares:get() > 0.5 then msl = (clock % 0.5) < 0.25 end

	p_mode:set(mode)
	p_ready:set(ready and 1 or 0)
	p_jam:set(jam and 1 or 0)
	p_msl:set(msl and 1 or 0)
	p_fault:set(0)
	local v = jam and 1 or 0
	if v ~= drawn and set_aircraft_draw_argument_value then
		set_aircraft_draw_argument_value(ARG_JAM, v)
		drawn = v
	end
end

need_to_be_closed = false
