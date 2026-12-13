dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.script_path .. "command_defs.lua")

local dev = GetSelf()
local DT  = 0.05
make_default_activity(DT)

local DISPENSERS = 12
local FLARE_ONCE, CHAFF_ONCE = 357, 358

local PROGRAMS = {
	[1] = {salvos = 1, interval = 0},
	[2] = {salvos = 2, interval = 0.5},
	[3] = {salvos = 4, interval = 0.3},
	[4] = {salvos = 6, interval = 0.25},
}
local AUTO_PROGRAM   = {salvos = 6, interval = 0.5}   -- automatic: flares only
local BYPASS_PROGRAM = {salvos = 6, interval = 0.5}   -- BYP: flares, whatever the switches
local JETT_PER_TICK  = DISPENSERS                     -- jettison: every dispenser each tick
local BIT_S          = 6.0                            -- BIT (lamp test, then GO)
local LO_FRACTION    = 0.2                            -- Lo at or below this share of the load

local OFF, STBY, MAN, SEMI, AUTO, BYP = 0, 1, 2, 3, 4, 5
local O1, O2, CH, FL = 1, 2, 3, 4

local P = get_param_handle
local p_flares, p_chaff, p_auto, p_busy = P("CMDS_FLARES"), P("CMDS_CHAFF"), P("CMDS_AUTO"), P("CMDS_DISPENSING")
local p_mode, p_disp, p_go, p_nogo, p_rdy = P("CMDS_MODE"), P("CMDS_DISP"), P("CMDS_GO"), P("CMDS_NOGO"), P("CMDS_RDY")
local p_q, p_lo = {}, {}
for i = 1, 4 do p_q[i], p_lo[i] = P("CMDS_Q" .. i), P("CMDS_LO" .. i) end
local p_launch, p_wow, p_bus, p_mws_power = P("MWS_LAUNCH"), P("WOW"), P("BUS_DC_2"), P("MWS_POWER")

local C = device_commands
local CMD = {DISPENSE = C.Button_1, CHAFF = C.Button_2, MWS_TOGGLE = C.Button_3,
             MODE = C.Button_10, PRGM = C.Button_11, O1 = C.Button_12, O2 = C.Button_13,
             CH = C.Button_14, FL = C.Button_15, MWS = C.Button_16, RWR = C.Button_17,
             JMR = C.Button_18, JETT = C.Button_19}
for _, c in ipairs({FLARE_ONCE, CHAFF_ONCE}) do dev:listen_command(c) end
for _, c in pairs(CMD) do dev:listen_command(c) end

local sw = {mode = OFF, prgm = 1, [O1] = false, [O2] = false, [CH] = false, [FL] = false,
            mws = false, jett = false}
local lo_zero = {false, false, false, false}
local load = {0, 0, 0, 0}
local bit_t = 0                                -- BIT time left
local was_on = false                           -- programmer powered last tick
local next_disp = {flare = 0, chaff = 0}
local launches = nil                           -- MWS_LAUNCH last seen
local run = nil

local function dc() return p_bus:get() > 0.5 end
local function on() return dc() and sw.mode ~= OFF end            -- programmer / CDU powered
local function airborne() return p_wow:get() < 0.5 end

local function count(kind)
	local ok, v
	if kind == "flare" then ok, v = pcall(function() return dev:get_flare_count() end)
	else ok, v = pcall(function() return dev:get_chaff_count() end) end
	return (ok and tonumber(v)) or 0
end

local function drop(kind)
	local d = next_disp[kind]
	next_disp[kind] = (d + 1) % DISPENSERS
	if kind == "flare" then
		if dev.drop_flare then pcall(dev.drop_flare, dev, 1, d) end
	else
		if dev.drop_chaff then pcall(dev.drop_chaff, dev, 1, d) end
	end
end

local function low(i, q)
	local th = lo_zero[i] and 0 or math.floor(load[i] * LO_FRACTION)
	return q >= 0 and load[i] > 0 and q <= th
end

local function start(prog, flares, chaff)
	if run or not (flares or chaff) then return end
	run = {left = prog.salvos, due = 0, interval = prog.interval, flares = flares, chaff = chaff}
end

-- the manual dispense button / flare key
local function manual_dispense()
	if not dc() then return end
	if sw.mode == BYP then start(BYPASS_PROGRAM, true, false); return end
	if sw.mode < MAN or bit_t > 0 then return end
	local n = sw.prgm
	if n < 1 then return end                                 -- PRGM at BIT
	if n >= 2 and not airborne() then return end             -- MDF inhibit
	start(PROGRAMS[n], sw[FL], sw[CH])
end

local function set_switch(i, v)
	local now = v > 0.5
	if now and not sw[i] and load[i] > 0 and low(i, (i == FL) and count("flare") or ((i == CH) and count("chaff") or -1)) then
		lo_zero[i] = true                                    -- cycled while Lo: threshold to 0
	end
	sw[i] = now
end

function SetCommand(command, value)
	if command == FLARE_ONCE or (command == CMD.DISPENSE and value > 0.5) then manual_dispense()
	elseif command == CHAFF_ONCE or (command == CMD.CHAFF and value > 0.5) then
		if dc() and sw.mode >= MAN and sw.mode <= AUTO and sw[CH] and bit_t <= 0 then drop("chaff") end
	elseif command == CMD.MWS_TOGGLE and value > 0.5 then
		dev:performClickableAction(CMD.MWS, sw.mws and 0 or 1, false)
	elseif command == CMD.MODE then
		sw.mode = math.floor(value * 5 + 0.5)
	elseif command == CMD.PRGM then
		local n = math.floor(value * 4 + 0.5)
		if n == 0 and sw.prgm ~= 0 and on() and sw.mode ~= BYP then bit_t = BIT_S end
		sw.prgm = n
	elseif command == CMD.O1 then set_switch(O1, value)
	elseif command == CMD.O2 then set_switch(O2, value)
	elseif command == CMD.CH then set_switch(CH, value)
	elseif command == CMD.FL then set_switch(FL, value)
	elseif command == CMD.MWS then sw.mws = value > 0.5
	elseif command == CMD.JETT then sw.jett = value > 0.5
	end                                                      -- RWR / JMR: non-functional
end

function post_initialize()
	local birth = LockOn_Options.init_conditions and LockOn_Options.init_conditions.birth_place
	local hot = (birth == "AIR_HOT" or birth == "GROUND_HOT")
	dev:performClickableAction(CMD.MODE, hot and AUTO / 5 or 0, false)
	dev:performClickableAction(CMD.PRGM, 0.25, false)
	dev:performClickableAction(CMD.FL, hot and 1 or 0, false)
	dev:performClickableAction(CMD.CH, hot and 1 or 0, false)
	dev:performClickableAction(CMD.O1, 0, false)
	dev:performClickableAction(CMD.O2, 0, false)
	dev:performClickableAction(CMD.MWS, hot and 1 or 0, false)
	dev:performClickableAction(CMD.RWR, 0, false)
	dev:performClickableAction(CMD.JMR, 0, false)
	dev:performClickableAction(CMD.JETT, 0, false)
	was_on = hot and dc()                                    -- hot start: no power-on BIT
	launches = nil
end

function update()
	local flares, chaff = count("flare"), count("chaff")
	load[FL] = math.max(load[FL], flares); load[CH] = math.max(load[CH], chaff)
	if flares > (p_flares:get() or 0) + 0.5 then lo_zero[FL] = false end   -- rearmed: Lo again
	if chaff > (p_chaff:get() or 0) + 0.5 then lo_zero[CH] = false end

	-- power-on BIT
	local powered = on()
	if powered and not was_on and sw.mode ~= BYP then bit_t = BIT_S end
	if not powered or sw.mode == BYP then bit_t = 0 end
	was_on = powered
	if bit_t > 0 then bit_t = bit_t - DT end

	-- jettison: every flare, any mode, DC 2
	if sw.jett and dc() and flares > 0 then
		for _ = 1, math.min(JETT_PER_TICK, flares) do drop("flare") end
	end

	local auto_ok = powered and (sw.mode == SEMI or sw.mode == AUTO) and sw.mws and sw[FL]
		and p_mws_power:get() > 0.5 and bit_t <= 0 and not low(FL, flares)
	local n = p_launch:get()
	if launches ~= nil and n ~= launches and auto_ok and airborne() then start(AUTO_PROGRAM, true, false) end
	launches = n

	-- the running program
	if run then
		if not dc() then run = nil
		else
			run.due = run.due - DT
			if run.due <= 0 then
				if run.flares then drop("flare") end
				if run.chaff then drop("chaff") end
				run.left, run.due = run.left - 1, run.interval
				if run.left <= 0 then run = nil end
			end
		end
	end

	-- display
	local test = powered and bit_t > 0
	local show = powered and sw.mode ~= BYP
	p_disp:set(show and (test and 2 or 1) or 0)
	p_go:set(show and 1 or 0)                          -- operational (lit in the BIT too)
	p_nogo:set(test and 1 or 0)
	p_rdy:set(test and 1 or 0)
	local q = {[O1] = 0, [O2] = 0, [CH] = chaff, [FL] = flares}
	for i = 1, 4 do
		p_q[i]:set(q[i])
		p_lo[i]:set(low(i, q[i]) and 1 or 0)
	end

	p_flares:set(flares); p_chaff:set(chaff)
	p_auto:set(auto_ok and 1 or 0)
	p_busy:set(run and 1 or 0)
	p_mode:set(sw.mode)
end

need_to_be_closed = false
