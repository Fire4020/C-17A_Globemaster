-- WACS (Warning And Caution System): two Warning and Caution Computers (WCC) driving the
dofile(LockOn_Options.script_path .. "WACS/wacs_messages.lua")
dofile(LockOn_Options.script_path .. "annunciators.lua")
dofile(LockOn_Options.script_path .. "command_defs.lua")
dofile(LockOn_Options.script_path .. "devices.lua")

local dev = GetSelf()
local DT  = 0.05
make_default_activity(DT)

local params = {}
local function P(name)
	params[name] = params[name] or get_param_handle(name)
	return params[name]
end

local function test(v, op, ref)
	if op == "==" then return math.abs(v - ref) < 0.01
	elseif op == "~=" then return math.abs(v - ref) >= 0.01
	elseif op == "<"  then return v < ref
	elseif op == ">"  then return v > ref end
	return false
end

local SCREEN = {L = 1, R = 3, ADV = 2, WARN = 2, CUE = 4}

local p_power, p_test, p_fail = P("WACS_POWER"), P("WACS_TEST"), P("WACS_FAIL")
local p_silenced = P("WACS_AURAL_SILENCED")
local p_sil_n = P("AURAL_SIL_N")
local p_mc, p_mw = P("MASTER_CAUTION"), P("MASTER_WARNING")
local p_pos = {}
local LIVE = {}
for n, m in ipairs(WACS_MESSAGES) do
	if not wacs_pending(m) then LIVE[#LIVE + 1] = n; p_pos[n] = P("WACS_POS_" .. n) end
end
local p_ack = {[1] = {}, [3] = {}}
for _, w in ipairs({1, 3}) do
	for r = 0, WACS_CAUTION_ROWS - 1 do p_ack[w][r] = P("WACS_ACK_" .. w .. "_" .. r) end
end
-- annunciator lights: name -> {source, LT_ copy, panel}
local LAMPS = {}
for name, panel in pairs(ANNUNCIATORS) do LAMPS[#LAMPS + 1] = {P(name), P("LT_" .. name), panel} end
local p_sweep = P("WACS_SWEEP")
local SWEEP_STEP_S = 0.1                      -- s per bar position (36 positions: 3.6 s)
local CUE_LIT_S    = 1.0                      -- then the cue display, lit for this long
local SWEEP_END    = 3 * WACS_SWEEP_STEPS
local p_wtri = {}
for r = WACS_WARN_FIRST, WACS_WARN_FIRST + WACS_WARN_ROWS - 1 do p_wtri[r] = P("WACS_WTRI_" .. r) end

-- state
local st = {}                     -- [n] = {active, mask, raw_since, unacked}
local order = {L = {}, R = {}}
local adv, warn, cues = {}, {}, {}
local cue_acked = {}
local mc_lit, mw_lit = false, false
local silenced = false
local test_held = false
local test_t = 0                  -- s the test button has been held
local sweep_t = nil
local was_running = false

local function reset_all()
	for n = 1, #WACS_MESSAGES do st[n] = {active = false, mask = 0, raw_since = nil, unacked = false} end
	order = {L = {}, R = {}}; adv, warn, cues, cue_acked = {}, {}, {}, {}
	mc_lit, mw_lit = false, false
end
reset_all()

local function raw_mask(m)
	if m.any then
		for _, c in ipairs(m.any) do
			if test(P(c[1]):get(), c[2], c[3]) then return 1 end
		end
		return 0
	end
	local function all_hold(item)
		for _, c in ipairs(m.all) do
			local name = item and string.format(c[1], item) or c[1]
			if not test(P(name):get(), c[2], c[3]) then return false end
		end
		return true
	end
	if not m.items then return all_hold(nil) and 1 or 0 end
	local mask = 0
	for k, it in ipairs(m.items) do
		if all_hold(it) then mask = mask + 2 ^ (k - 1) end
	end
	return mask
end

local function cue_count(m)
	local k = 0
	for _, c in ipairs(m.any) do
		if test(P(c[1]):get(), c[2], c[3]) then k = k + 1 end
	end
	return k
end

local function remove(list, n)
	for i = #list, 1, -1 do if list[i] == n then table.remove(list, i) end end
end
local function trim(list) while #list > 0 and list[#list] == false do table.remove(list) end end

local function activate(n)
	local m = WACS_MESSAGES[n]
	local s = st[n]
	s.active = true
	if m.zone == "L" or m.zone == "R" then
		local o = order[m.zone]
		local placed = false
		for i = 1, #o do if o[i] == false then o[i] = n; placed = true; break end end
		if not placed then o[#o + 1] = n end
		s.unacked = true
		mc_lit = true
	elseif m.zone == "WARN" then
		warn[#warn + 1] = n; mw_lit = true
	elseif m.zone == "ADV" then
		adv[#adv + 1] = n
	elseif m.zone == "CUE" then
		cues[#cues + 1] = n; cue_acked[n] = nil; mc_lit = true
	end
end

local function deactivate(n)
	local m = WACS_MESSAGES[n]
	local s = st[n]
	s.active, s.unacked, s.mask = false, false, 0
	if m.zone == "L" or m.zone == "R" then
		local o = order[m.zone]
		for i = 1, #o do if o[i] == n then o[i] = false end end
		trim(o)
	elseif m.zone == "WARN" then remove(warn, n)
	elseif m.zone == "ADV" then remove(adv, n)
	elseif m.zone == "CUE" then remove(cues, n); cue_acked[n] = nil end
end

local function reorder()
	for _, z in ipairs({"L", "R"}) do
		local o = {}
		for _, n in ipairs(order[z]) do if n then o[#o + 1] = n end end
		table.sort(o)
		order[z] = o
	end
end

local FDR = {dir = nil, field = nil, next_t = 0, fields = nil, fire = {false, false, false, false}}
do
	local ok, w = pcall(function() return lfs and lfs.writedir() end)
	if ok and w then
		local parent = w:gsub("[/\\]+$", ""):match("^(.*[/\\])[^/\\]+$")
		if parent then FDR.dir = parent .. "DCS_C17/" end
	end
	if not FDR.dir and os and os.getenv and os.getenv("USERPROFILE") then
		FDR.dir = os.getenv("USERPROFILE") .. "/Saved Games/DCS_C17/"
	end
end
local function fdr_line(s, mode)
	if not FDR.dir or not io then return end
	local ok, f = pcall(io.open, FDR.dir .. "fdr_in.txt", mode or "a")
	if ok and f then f:write(s); f:close() end
end
local function fdr_message(n, mask, on)
	local m = WACS_MESSAGES[n]
	if not m or not m.text then return end
	local text = m.text
	if on and m.items and mask and mask > 0 then
		local which, k = {}, mask
		for i = 1, #m.items do
			if k % 2 == 1 then which[#which + 1] = tostring(m.items[i]) end
			k = math.floor(k / 2)
		end
		if #which > 0 then text = text .. " " .. table.concat(which, ", ") end
	end
	fdr_line(string.format("W\t%s\t%s\t%d\n", tostring(m.zone), text:gsub("[\t\r\n]", " "), on and 1 or 0))
end
local function fdr_fire()
	for n = 1, 4 do
		local on = P("FIRE_PULL_LT_" .. n):get() > 0.5
		if on ~= FDR.fire[n] then
			FDR.fire[n] = on
			fdr_line(string.format("W\tWARN\tFIRE, NUMBER %d ENGINE\t%d\n", n, on and 1 or 0))
		end
	end
end
local function fdr_field(clock_now)
	if clock_now < FDR.next_t then return end
	FDR.next_t = clock_now + 5
	if FDR.fields == nil then
		FDR.fields = {}
		local okT, T = pcall(require, "terrain")
		local okA, ads = false, nil
		if okT and type(T) == "table" and T.GetTerrainConfig then okA, ads = pcall(T.GetTerrainConfig, "Airdromes") end
		if okA and type(ads) == "table" then
			for id, ad in pairs(ads) do
				if type(ad) == "table" and ad.reference_point and not ad.abandoned then
					local rp = ad.reference_point
					local nm = (type(ad.names) == "table" and (ad.names.en or ad.names[1])) or ad.display_name or ad.name or tostring(id)
					if type(nm) == "table" then nm = nm[1] end
					FDR.fields[#FDR.fields + 1] = {x = rp.x or rp[1], z = rp.y or rp.z or rp[2], name = tostring(nm)}
				end
			end
		end
	end
	local okc, x, _y, z = pcall(function() return get_base_data().getSelfCoordinates() end)
	if not okc or not x or not z then return end
	local best, bd = "", 8000 * 8000
	for _, a in ipairs(FDR.fields) do
		if a.x and a.z then
			local d = (a.x - x) ^ 2 + (a.z - z) ^ 2
			if d < bd then best, bd = a.name, d end
		end
	end
	if best ~= FDR.field then
		FDR.field = best
		fdr_line("F\t" .. best:gsub("[\t\r\n]", " ") .. "\n")
	end
end

local clock = 0
local function refresh()
	clock = clock + DT
	fdr_field(clock)
	fdr_fire()
	local batt = P("BUS_BATT"):get() > 0.5
	local wcc  = batt or P("BUS_AV_DC_3"):get() > 0.5
	local wap  = P("BUS_DC_XFER"):get() > 0.5
	local lit  = wcc and wap

	local fail = batt and not lit
	if not fail then silenced = false end
	p_fail:set(fail and 1 or 0)
	p_silenced:set(silenced and 1 or 0)
	p_power:set(lit and 1 or 0)

	if test_held then test_t = test_t + DT end
	local testing = test_held and lit
	local timed_out = test_t >= LAMP_TEST_TIMEOUT
	for _, l in ipairs(LAMPS) do
		local on = testing and not (timed_out and LAMP_TEST_TIMED[l[3]])
		l[2]:set(on and 1 or l[1]:get())
	end
	if sweep_t and lit then
		sweep_t = sweep_t + DT
		local step = math.floor(sweep_t / SWEEP_STEP_S) + 1
		if step <= SWEEP_END then p_sweep:set(step)
		elseif sweep_t < SWEEP_END * SWEEP_STEP_S + CUE_LIT_S then p_sweep:set(SWEEP_END + 1)
		else sweep_t = nil; p_sweep:set(0) end
	else
		sweep_t = nil; p_sweep:set(0)
	end

	if not wcc then
		if was_running then reset_all() end
		was_running = false
		for _, n in ipairs(LIVE) do p_pos[n]:set(-1) end
		p_mc:set(0); p_mw:set(0)
		return
	end
	was_running = true

	-- conditions (with their time delays)
	for _, n in ipairs(LIVE) do
		local m = WACS_MESSAGES[n]
		local s = st[n]
		local mask = raw_mask(m)
		if mask > 0 then
			s.raw_since = s.raw_since or clock
			if not s.active and clock - s.raw_since >= (m.delay or 1.0) then activate(n); fdr_message(n, mask, true) end
			if s.active then
				if m.zone == "CUE" then
					local k = cue_count(m)
					if k > (s.count or 0) and s.count then cue_acked[n] = nil; mc_lit = true end
					s.count = k
				elseif (m.zone == "L" or m.zone == "R") and mask ~= s.mask and s.mask > 0 then
					local old, new = s.mask, mask
					for k = 0, 7 do
						if new % 2 == 1 and old % 2 == 0 then s.unacked = true; mc_lit = true end
						old, new = math.floor(old / 2), math.floor(new / 2)
					end
				end
				s.mask = mask
			end
		else
			s.raw_since = nil
			s.count = nil
			if s.active then deactivate(n); fdr_message(n, 0, false) end
		end
	end

	-- layout
	for _, n in ipairs(LIVE) do p_pos[n]:set(-1) end
	local function show(n, row) p_pos[n]:set(math.max(1, math.floor(st[n].mask + 0.5)) * 100 + row) end
	for _, z in ipairs({"L", "R"}) do
		local o, w = order[z], SCREEN[z]
		local first = math.max(1, #o - WACS_CAUTION_ROWS + 1)     -- auto-scroll: newest stay on screen
		for r = 0, WACS_CAUTION_ROWS - 1 do
			local n = o[first + r]
			if n then show(n, r) end
			p_ack[w][r]:set((n and st[n].unacked) and 1 or 0)
		end
	end
	for i = 1, math.min(#adv, WACS_ADV_ROWS) do show(adv[i], i - 1) end
	for r = WACS_WARN_FIRST, WACS_WARN_FIRST + WACS_WARN_ROWS - 1 do
		local n = warn[r - WACS_WARN_FIRST + 1]
		if n then show(n, r) end
		p_wtri[r]:set(n and 1 or 0)
	end
	for _, n in ipairs(cues) do
		if not cue_acked[n] then show(n, WACS_CUE_ROW); break end
	end

	for _, n in ipairs(LIVE) do
		local m = WACS_MESSAGES[n]
		if m.warning_any then
			local s = st[n]
			s.warn_was = s.warn_was or {}
			for i, c in ipairs(m.warning_any) do
				local on = test(P(c[1]):get(), c[2], c[3])
				if on and not s.warn_was[i] then mw_lit = true end
				s.warn_was[i] = on
			end
		end
	end

	p_mc:set((mc_lit or test_held) and 1 or 0)
	p_mw:set((mw_lit or test_held) and 1 or 0)
end

local CMD_TEST    = device_commands.Button_92
local CMD_CUE     = device_commands.Button_97
local CMD_SILENCE = device_commands.Button_98
local CMD_MC = {[device_commands.Button_93] = true, [device_commands.Button_95] = true}
local CMD_MW = {[device_commands.Button_94] = true, [device_commands.Button_96] = true}
dev:listen_command(CMD_TEST)
dev:listen_command(CMD_CUE)
dev:listen_command(CMD_SILENCE)
for c in pairs(CMD_MC) do dev:listen_command(c) end
for c in pairs(CMD_MW) do dev:listen_command(c) end

function SetCommand(command, value)
	if command == CMD_TEST then
		local held = value > 0
		if test_held and not held then reorder(); sweep_t = 0 end   -- released: compress + re-sort, LED sweep
		if held then sweep_t = nil; test_t = 0 end
		test_held = held
		p_test:set(held and 1 or 0)
	elseif CMD_MC[command] and value > 0 then
		mc_lit = false                                   -- acknowledge every caution showing
		for n = 1, #WACS_MESSAGES do st[n].unacked = false end
	elseif CMD_MW[command] and value > 0 then
		mw_lit = false
	elseif command == CMD_CUE and value > 0 then         -- acknowledge the cue on display
		for _, n in ipairs(cues) do
			if not cue_acked[n] then cue_acked[n] = true; break end
		end
		local pending = false
		for _, n in ipairs(cues) do if not cue_acked[n] then pending = true end end
		for n = 1, #WACS_MESSAGES do if st[n].unacked then pending = true end end
		if not pending then mc_lit = false end
	elseif command == CMD_SILENCE and value > 0 then     -- AURAL SILENCE: stops the WACS FAIL aural
		if p_fail:get() > 0.5 then silenced = true end
		p_sil_n:set((tonumber(p_sil_n:get()) or 0) + 1)
		local ske = GetDevice and devices and devices.SKE and GetDevice(devices.SKE)
		if ske then pcall(function() ske:SetCommand(device_commands.Button_30, 1) end) end
	end
end

function post_initialize() p_test:set(0); fdr_line("", "w"); refresh() end
function update() refresh() end

need_to_be_closed = false
