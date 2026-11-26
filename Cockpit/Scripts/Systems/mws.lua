-- AN/AAR-47 Missile Warning System (MWS): the Control Indicator on the pedestal
dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.script_path .. "command_defs.lua")

local dev = GetSelf()
local DT  = 0.1
make_default_activity(DT)

local RANGE_M   = 9000       -- detection range (m)
local MIN_CLOSE = 60         -- m/s closing speed (ED's device)
local HOLD_S    = 1.5
local LAMP_S    = 2.0        -- power-on lamp test
local STEP_S    = 3.5        -- each power-on BIT line
local RQST_S    = 2.0        -- TEST held: one request every 2 s

-- STATUS messages (the page has the texts)
local M = {CI = 1, CFG = 2, OFP = 3, C17 = 4, UDF = 5, BIT = 6, PASS = 7, RDY = 8, IBIT = 9, OLFT = 10,
           OLST = 11, SAVE = 12, CANC = 13, OLFT_RUN = 14, OLST_RUN = 15, SAVED = 16, MW = 17, LAMP = 18}
local BIT_SEQ  = {M.CI, M.CFG, M.OFP, M.C17, M.UDF, M.BIT, M.PASS}
local RQST_SEQ = {M.IBIT, M.OLFT, M.OLST, M.SAVE, M.CANC, M.RDY}

local P = get_param_handle
local p_bus    = P("BUS_DC_2")
local p_power, p_msg, p_aoa, p_rose = P("MWS_POWER"), P("MWS_MSG"), P("MWS_AOA"), P("MWS_ROSE")
local p_knob, p_ready, p_threat     = P("MWS_KNOB_POS"), P("MWS_READY"), P("MWS_THREAT")
local p_q = {P("MWS_Q1"), P("MWS_Q2"), P("MWS_Q3"), P("MWS_Q4")}

-- ED's device through the EFM (see "Where the missiles come from")
local p_link, p_beat, p_state = P("C17_MLWS_LINK"), P("C17_MLWS_BEAT"), P("C17_MLWS_STATE")
local p_note, p_seq, p_n      = P("C17_MLWS_NOTE"), P("C17_MLWS_SEQ"), P("C17_MLWS_N")
local p_c = {}
for i = 1, 8 do
	p_c[i] = {id = P("C17_MLWS_" .. i .. "_ID"), az = P("C17_MLWS_" .. i .. "_AZ"),
	          el = P("C17_MLWS_" .. i .. "_EL"), dist = P("C17_MLWS_" .. i .. "_DIST")}
end
local beat, ed_seq, ed_prev, ed_said = 0, -1, {}, false
local p_launch = P("MWS_LAUNCH")
local launches, shown = 0, {}
local LOG = false
local function say(msg)
	if LOG and log and log.write and log.INFO then pcall(log.write, "C17", log.INFO, "C17 MWS: " .. msg) end
end
local log_threat = false

local CMD = device_commands.Button_1
local CMD_TEST = device_commands.Button_2
local knob_snap = true
local snapping  = false
local test_armed = true
dev:listen_command(CMD)
dev:listen_command(CMD_TEST)

local sw       = 0            -- 0 OFF, 1 ON, 2 TEST (held)
local mode     = "off"
local timer    = 0            -- s in the current mode / step
local step     = 1
local msg_show, msg_for = M.RDY, 0
local q_until  = {0, 0, 0, 0} -- quadrant lit until (clock)
local aoa, clock = 0, 0
local hot_skip = false

local function go(m) mode, timer, step = m, 0, 1 end

function SetCommand(command, value)
	if snapping then return end
	if command == CMD then                      -- right click: back to OFF
		if value < 0.25 and sw ~= 2 then sw = 0 end
		knob_snap = true
		return
	end
	if command ~= CMD_TEST then return end
	if value > 0.5 then                         -- left press: forward
		if sw == 0 then
			sw = 1                              -- OFF -> ON (this press is not a TEST)
			test_armed = false
			knob_snap = true
		elseif sw == 1 and test_armed then
			sw = 2
			knob_snap = true
			if mode ~= "off" then go("rqst") end
		end
	else
		knob_snap = true
		test_armed = true
		if sw == 2 then
			sw = 1
			if mode == "rqst" then
				local r = RQST_SEQ[step]
				if r == M.IBIT then go("ibit")
				elseif r == M.OLFT then msg_show, msg_for = M.OLFT_RUN, 8; go("msg")
				elseif r == M.OLST then msg_show, msg_for = M.OLST_RUN, 8; go("msg")
				elseif r == M.SAVE then msg_show, msg_for = M.SAVED, 3; go("msg")
				else go("rdy") end
			end
		end
	end
end

local function quadrant(rel)
	local fwd, left = (rel <= 90 or rel >= 270), rel > 180
	return fwd and (left and 1 or 2) or (left and 3 or 4)
end

local threats = {}

local function read_ed()
	local seq = p_seq:get()
	if seq == ed_seq then return end
	ed_seq = seq
	threats = {}
	local now = {}
	local n = math.min(8, math.floor(p_n:get() + 0.5))
	for i = 1, n do
		local id, dist, az = p_c[i].id:get(), p_c[i].dist:get(), p_c[i].az:get() % 360
		now[id] = {dist = dist, t = clock}
		local was = ed_prev[id]
		if was and clock > was.t and dist > 1 and dist < RANGE_M then
			local closing = (was.dist - dist) / (clock - was.t)
			if closing > MIN_CLOSE then
				threats[#threats + 1] = {q = quadrant(az), aoa = az, dist = dist}
				if not shown[id] then shown[id] = true; launches = launches + 1; p_launch:set(launches) end
			end
		end
	end
	for id in pairs(shown) do if not now[id] then shown[id] = nil end end   -- gone: forget it
	ed_prev = now
	table.sort(threats, function(a, b) return a.dist < b.dist end)
end

function post_initialize()
	local d = GetDevice and devices.MLWS_ED and GetDevice(devices.MLWS_ED)
	p_link:set((d and d.link) and tostring(d.link) or "")
	p_state:set(0)
	p_n:set(0)
	local birth = LockOn_Options.init_conditions and LockOn_Options.init_conditions.birth_place
	if birth == "GROUND_HOT" or birth == "AIR_HOT" then sw = 1; hot_skip = true end
	knob_snap = true
end

function update()
	clock = clock + DT
	beat = beat + 1
	p_beat:set(beat)                             -- tells the EFM this cockpit is running
	local ed_state = p_state:get()
	if ed_state ~= 0 and ed_state ~= ed_said then   -- what the EFM found, and any change after
		ed_said = ed_state
		say("EFM state " .. tostring(ed_state) .. " - " .. tostring(p_note:get()))
	end
	local powered = sw >= 1 and p_bus:get() > 0.5
	if not powered then
		if mode ~= "off" then go("off") end
		q_until = {0, 0, 0, 0}
	elseif mode == "off" then
		if hot_skip then go("rdy") else go("lamp") end
	end
	if sw == 0 or powered then hot_skip = false end
	timer = timer + DT

	local msg, all = M.RDY, false
	if mode == "lamp" then
		all, msg = true, M.LAMP
		if timer >= LAMP_S then go("bit") end
	elseif mode == "bit" then
		msg = BIT_SEQ[step]
		if timer >= STEP_S then
			timer, step = 0, step + 1
			if step > #BIT_SEQ then go("rdy") end
		end
	elseif mode == "rqst" then
		msg = RQST_SEQ[step]
		if timer >= RQST_S then timer = 0; step = step % #RQST_SEQ + 1 end
	elseif mode == "ibit" then
		msg = (timer < 10) and M.BIT or M.PASS
		if timer >= 13 then go("rdy") end
	elseif mode == "msg" then
		msg = msg_show
		if timer >= msg_for then go("rdy") end
	end

	local threat = false
	if mode == "rdy" then
		if ed_state == 1 then read_ed() else threats = {} end   -- the missiles, through the EFM
		for _, t in ipairs(threats) do q_until[t.q] = clock + HOLD_S end
		if threats[1] then aoa = threats[1].aoa end
		for q = 1, 4 do if q_until[q] > clock then threat = true end end
		if threat then msg = M.MW end
	else
		threats = {}
	end

	p_power:set(powered and 1 or 0)
	p_msg:set(powered and msg or 0)
	p_aoa:set(math.floor(aoa + 0.5) % 360)
	for q = 1, 4 do
		local v = 0
		if powered then
			if all or (mode == "rdy" and q_until[q] > clock) then v = 2
			elseif mode == "rdy" then v = 1 end
		end
		p_q[q]:set(v)
	end
	p_rose:set(powered and (all and 2 or (mode == "rdy" and 1 or 0)) or 0)
	p_knob:set(sw * 0.5)
	if knob_snap then
		knob_snap = false
		snapping = true
		dev:performClickableAction(CMD, sw * 0.5, false)
		snapping = false
	end
	p_ready:set((powered and mode == "rdy") and 1 or 0)
	if threat ~= log_threat then
		log_threat = threat
		if threat then
			say(string.format("THREAT angle %.0f, quadrants %d%d%d%d (2 = lit)", aoa, p_q[1]:get(), p_q[2]:get(), p_q[3]:get(), p_q[4]:get()))
		else
			say("threat cleared")
		end
	end
	p_threat:set(threat and 1 or 0)
end

need_to_be_closed = false
