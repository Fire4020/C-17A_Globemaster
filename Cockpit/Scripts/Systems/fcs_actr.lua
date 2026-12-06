-- FCS Actuator panel (overhead): TO 1C-17A-1 para 1-823, Fig 1-170
dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.script_path .. "command_defs.lua")

local dev = GetSelf()
local DT  = 0.1
make_default_activity(DT)

local EFCS_AT = 0

local P = get_param_handle
local KNOBS = {
	{name = "PITCH_TRIM", cmd = device_commands.Button_1, three = false},
	{name = "PITCH",      cmd = device_commands.Button_2, three = true},
	{name = "FLAPS",      cmd = device_commands.Button_3, three = false},
	{name = "ROLL",       cmd = device_commands.Button_4, three = true},
	{name = "YAW",        cmd = device_commands.Button_5, three = false},
}
local CMD_RESET = device_commands.Button_6
local CMD_PREFLT = {device_commands.Button_7, device_commands.Button_8}     -- SCEFC, FCC
local by_cmd = {}
for _, k in ipairs(KNOBS) do
	k.mode = 0                         -- 0 EFCS, 1 MECH (PART) / OFF, 2 MECH FULL
	k.p_fail = P("FCS_" .. k.name .. "_FAIL")
	by_cmd[k.cmd] = k
	dev:listen_command(k.cmd)
end
dev:listen_command(CMD_RESET)
for _, c in ipairs(CMD_PREFLT) do dev:listen_command(c) end

local p_trim, p_pitch, p_roll = P("FCS_PITCH_TRIM_MECH"), P("FCS_PITCH_MODE"), P("FCS_ROLL_MODE")
local p_yaw, p_flaps, p_resets = P("FCS_YAW_MECH"), P("FCS_FLAPS_OFF"), P("FCS_EFCS_RESETS")
local p_active = P("FCS_ACTR_ACTIVE")
local p_preflt = {P("FCS_SCEFC_TEST"), P("FCS_SCEFC_FAIL"), P("FCS_FCC_TEST"), P("FCS_FCC_FAIL")}
local resets, synced = 0, false
local p_wow, p_dc = P("WOW"), P("BUS_DC_EMER")
local p_stick = {P("STICK_PITCH"), P("STICK_ROLL")}
local p_hyd, p_n2 = {}, {}
for n = 1, 4 do p_hyd[n], p_n2[n] = P("HYD_PRESS_" .. n), P("ENG_N2_" .. n) end
-- (press counters from Systems/afcscp.lua: on the ground the AP / ATS switch springs straight back)
local p_ap_disc, p_eng = P("AP_DISC_PRESS"), P("AFCS_ENG_PRESS")
local p_move = P("FCS_PFBIT_MOVE")
local p_surf = {elev = P("FCS_PFBIT_ELEV"), ail = P("FCS_PFBIT_AIL"), rud = P("FCS_PFBIT_RUD"), spl = P("FCS_PFBIT_SPL")}
local p_done = {P("FCS_PFBIT_SCEFC"), P("FCS_PFBIT_FCC")}
local PFBIT_S       = {elec = 90, hyd = 120}
local PFBIT_FLASH_S = 20                       -- the panel lights flash for the last 20 s (para 2-402)
local PFBIT_POBIT_S = 60
local PFBIT_HOLD_S  = 3                        -- the second switch: within 3 s
local HYD_MIN_PSI, STICK_MOVED = 3000, 0.15
-- 1 SCEFC, 2 FCC. kind nil = not running; fail nil / "abort" (TEST + FAIL) / "nopass" (FAIL)
local pfbit = {{done = 0, wait = 0}, {done = 0, wait = 0}}
local last_disc, last_eng, blink = 0, 0, 0
-- Multicrew (Systems/crew_share.lua, channel 9)
local crew = dofile(LockOn_Options.script_path .. "Systems/crew_share.lua")
crew.channel(9,
	function()
		local out = {}
		for i, b in ipairs(pfbit) do
			out[i] = {kind = b.kind or "", t = b.t or 0, bad = b.bad and true or false, fail = b.fail or "", done = b.done, wait = b.wait}
		end
		return out
	end,
	function(t)
		for i, b in ipairs(pfbit) do
			local s = t[i]
			if type(s) == "table" then
				b.kind = (s.kind ~= "" and s.kind) or nil
				b.fail = (s.fail ~= "" and s.fail) or nil
				b.t, b.bad = tonumber(s.t) or 0, s.bad and true or false
				b.done, b.wait = tonumber(s.done) or 0, tonumber(s.wait) or 0
				b.hold = nil
			end
		end
	end)
local function pfbit_ok()
	if p_wow:get() < 0.5 or p_dc:get() < 0.5 then return false end
	for _, k in ipairs(KNOBS) do if k.mode ~= 0 then return false end end
	return true
end
local function pfbit_start(b, kind)
	if b.kind or b.fail or b.wait > 0 or not pfbit_ok() then return end
	b.kind, b.t, b.bad, b.hold = kind, 0, false, nil
end
local function stick_moved()
	return math.abs(p_stick[1]:get()) > STICK_MOVED or math.abs(p_stick[2]:get()) > STICK_MOVED
end
-- a surface's test sweep: out to +1, back through 0 to -1, back to 0, between t0 and t1
local function sweep(t, t0, t1)
	if t <= t0 or t >= t1 then return 0 end
	return math.sin(2 * math.pi * (t - t0) / (t1 - t0))
end

-- argument value <-> mode
local function mode_of(k, v)
	local from_efcs = math.abs(v - EFCS_AT)              -- 0 at EFCS .. 1 at the far end
	if k.three then return math.floor(from_efcs * 2 + 0.5) end
	return from_efcs > 0.5 and 1 or 0
end
local function arg_of(k)
	local from_efcs = k.three and k.mode / 2 or k.mode
	return EFCS_AT == 1 and 1 - from_efcs or from_efcs
end

function SetCommand(command, value)
	crew.touch()
	local k = by_cmd[command]
	if k then k.mode = mode_of(k, value)
	elseif command == CMD_RESET and value > 0.5 then resets = resets + 1
	else
		for i, c in ipairs(CMD_PREFLT) do
			if command == c then
				local b = pfbit[i]
				if value > 0.5 then
					if b.fail then b.fail, b.kind = nil, nil
					elseif not b.kind then b.hold = 0 end           -- waiting for the second switch
					b.down = true
				else b.down = false end                             -- (the 3 s run on from the press)
			end
		end
	end
end

function post_initialize()
	p_active:set(1)
end

function update()
	if not synced then
		synced = true
		for _, k in ipairs(KNOBS) do dev:performClickableAction(k.cmd, arg_of(k), false) end
	end
	local m = {}
	for _, k in ipairs(KNOBS) do m[k.name] = k.mode; k.p_fail:set(0) end
	local roll = m.ROLL
	if m.YAW == 1 and roll == 0 then roll = 1 end        -- yaw MECH: roll reverts to MECH PART
	p_trim:set(m.PITCH_TRIM)
	p_pitch:set(m.PITCH)
	p_roll:set(roll)
	p_yaw:set(m.YAW)
	p_flaps:set(m.FLAPS)
	p_resets:set(resets)
	crew.update()
	local following = crew.follow()
	local powered = p_dc:get() > 0.5
	-- the second switch, with a PREFLT switchlight held (FCC: the real ones; SCEFC: the hold itself)
	local disc, eng = p_ap_disc:get(), p_eng:get()
	local fcc, scefc = pfbit[2], pfbit[1]
	if fcc.hold then
		if disc ~= last_disc then pfbit_start(fcc, "elec")
		elseif eng ~= last_eng then pfbit_start(fcc, "hyd") end
	end
	last_disc, last_eng = disc, eng
	for _, b in ipairs(pfbit) do
		if b.hold then
			b.hold = b.hold + DT
			if b.hold >= PFBIT_HOLD_S then
				if b == scefc and b.down then pfbit_start(b, (b.done >= 1) and "hyd" or "elec") end
				b.hold = nil
			end
		end
	end
	-- the tests
	local both_hyd = scefc.kind == "hyd" and fcc.kind == "hyd" and not scefc.fail and not fcc.fail
	local engines = true
	for n = 1, 4 do if p_n2[n]:get() < 50 then engines = false end end
	local flash, surf = false, {elev = 0, ail = 0, rud = 0, spl = 0}
	local moving = false
	for i, b in ipairs(pfbit) do
		if b.wait > 0 then b.wait = b.wait - DT end
		if b.kind and not b.fail and not following then
			local len = PFBIT_S[b.kind]
			if not pfbit_ok() then b.fail = "abort"
			else
				b.t = b.t + DT
				local flashing = b.t >= len - PFBIT_FLASH_S
				if b.kind == "hyd" then
					for n = 1, 4 do if p_hyd[n]:get() < HYD_MIN_PSI then b.bad = true end end
					if both_hyd and not engines then b.bad = true end
					if i == 1 and stick_moved() then b.bad = true end
					moving = true
					if i == 2 then                                  -- FCC: elevators, ailerons, rudder
						surf.elev = sweep(b.t, 5, 35); surf.ail = sweep(b.t, 35, 65); surf.rud = sweep(b.t, 65, 95)
					else                                            -- SCEFC: spoilers out and back, twice
						surf.spl = math.max(0, sweep(b.t, 5, 65), -sweep(b.t, 35, 95))
					end
				elseif flashing and stick_moved() then b.bad = true end
				if flashing then flash = true end
				if b.t >= len then
					b.wait = PFBIT_POBIT_S
					if b.bad then b.fail = "nopass"
					else b.done = math.max(b.done, (b.kind == "hyd") and 2 or 1); b.kind = nil end
				end
			end
		end
		local test = (b.kind and b.fail ~= "nopass") and 1 or 0
		p_preflt[2 * i - 1]:set(powered and test or 0)
		p_preflt[2 * i]:set((powered and b.fail) and 1 or 0)
		p_done[i]:set(b.done)
	end
	p_move:set(moving and 1 or 0)
	for name, p in pairs(p_surf) do p:set(surf[name]) end
	blink = (blink + DT) % 1
	if flash and powered and blink < 0.5 then
		for _, k in ipairs(KNOBS) do k.p_fail:set(1) end       -- the panel's axis lights flash
	end
end

need_to_be_closed = false
