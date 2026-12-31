-- Fire / smoke detection panel (checklist switches - no fire simulation yet)
dofile(LockOn_Options.script_path .. "command_defs.lua")
local crew = dofile(LockOn_Options.script_path .. "Systems/crew_share.lua")

local dev = GetSelf()
local DT  = 0.1
make_default_activity(DT)

local DET_COUNT     = 10
local CMD_DET_FIRST = 80
local CMD_SMOKE_ARM = device_commands.Button_90
local CMD_SMOKE_TST = device_commands.Button_91

-- state
local det_on    = {}
local smoke_arm = false
local smoke_tst = false

-- parameters
local p_det = {}
for i = 1, DET_COUNT do p_det[i] = get_param_handle("SW_FIRE_DET_" .. i) end
local p_smoke_arm   = get_param_handle("SW_SMOKE_DET_ARM")
local p_smoke_tst   = get_param_handle("SW_SMOKE_DET_TEST")
local p_smoke_light = get_param_handle("SMOKE_DET_TEST_LIGHT")
local p_det_off = {}
for i = 1, DET_COUNT do p_det_off[i] = get_param_handle("FIRE_DET_OFF_" .. i) end
local p_dc          = get_param_handle("DC_POWER")      -- from the DLL (or BATTERY_ON without it)
local p_battery     = get_param_handle("BATTERY_ON")

local p_fire, p_pull_lt, p_eng_lt, p_handle, p_agent, p_shutoff = {}, {}, {}, {}, {}, {}
for n = 1, 4 do
	p_fire[n]    = get_param_handle("ENG_FIRE_" .. n)
	p_pull_lt[n] = get_param_handle("FIRE_PULL_LT_" .. n)
	p_eng_lt[n]  = get_param_handle("FIRE_ENG_LT_" .. n)
	p_handle[n]  = get_param_handle("FIRE_HANDLE_" .. n)
	p_agent[n]   = get_param_handle("FIRE_AGENT_" .. n)
	p_shutoff[n] = get_param_handle("SW_ENG_SHUTOFF_" .. n)
end
local p_shutoff_act = get_param_handle("SW_ENG_SHUTOFF_ACTIVE")
local p_agent_low   = get_param_handle("FIRE_AGENT_LOW")
local p_agent_low_lt = {}
for i = 1, 4 do p_agent_low_lt[i] = get_param_handle("FIRE_AGENT_LOW_LT_" .. i) end
local handle    = {false, false, false, false}
local agent_t   = {0, 0, 0, 0}
local bottles   = {{true, true}, {true, true}}
local rot       = {0, 0, 0, 0}
local p_rot     = {}
for n = 1, 4 do p_rot[n] = get_param_handle("FIRE_HANDLE_ROT_" .. n) end
local CMD_POS_FIRST, CMD_LEFT_FIRST, CMD_RIGHT_FIRST = 104, 96, 100
local cmd_to_handle, cmd_to_agent = {}, {}
for n = 1, 4 do
	local h = device_commands["Button_" .. (CMD_POS_FIRST + n - 1)]
	local l, r = device_commands["Button_" .. (CMD_LEFT_FIRST + n - 1)], device_commands["Button_" .. (CMD_RIGHT_FIRST + n - 1)]
	cmd_to_handle[h], cmd_to_agent[l], cmd_to_agent[r] = n, {n, -1}, {n, 1}
	dev:listen_command(h); dev:listen_command(l); dev:listen_command(r)
end
local function handle_to(n, v)
	v = (v < -0.5) and -1 or ((v > 0.5) and 1 or 0)
	if v == rot[n] then return end
	rot[n] = v
	handle[n] = v ~= 0
	if v ~= 0 then
		local wing, ab = (n <= 2) and 1 or 2, (v < 0) and 1 or 2
		if bottles[wing][ab] and (p_dc:get() > 0.5 or p_battery:get() > 0.5) then
			bottles[wing][ab] = false
			agent_t[n] = 10
		end
	end
end

local cmd_to_det = {}                       -- command id -> detector number
for i = 1, DET_COUNT do
	local cmd = device_commands["Button_" .. (CMD_DET_FIRST + i - 1)]
	cmd_to_det[cmd] = i
	dev:listen_command(cmd)
end
dev:listen_command(CMD_SMOKE_ARM)
dev:listen_command(CMD_SMOKE_TST)

local function push()
	for i = 1, DET_COUNT do p_det[i]:set(det_on[i] and 1 or 0) end
	p_smoke_arm:set(smoke_arm and 1 or 0)
	p_smoke_tst:set(smoke_tst and 1 or 0)
end

-- DCS callbacks
function post_initialize()
	local birth = LockOn_Options.init_conditions.birth_place
	local hot   = (birth == "GROUND_HOT" or birth == "AIR_HOT")
	for i = 1, DET_COUNT do
		det_on[i] = hot
	end
	smoke_arm = hot
	smoke_tst = false
	for n = 1, 4 do handle[n] = false; agent_t[n] = 0; rot[n] = 0 end
	bottles = {{true, true}, {true, true}}
	push()
end

function SetCommand(command, value)
	crew.touch()
	local i = cmd_to_det[command]
	local h, a = cmd_to_handle[command], cmd_to_agent[command]
	if h then
		handle_to(h, value)
	elseif a then
		if value > 0.5 then
			local n = a[1]
			local to = (rot[n] == a[2]) and 0 or a[2]
			handle_to(n, to)
			pcall(function() dev:performClickableAction(device_commands["Button_" .. (CMD_POS_FIRST + n - 1)], to, false) end)
		end
	elseif i then
		if value > 0.5 then det_on[i] = not det_on[i] end   -- toggle on press, ignore the release
	elseif command == CMD_SMOKE_ARM then
		smoke_arm = value > 0.5
	elseif command == CMD_SMOKE_TST then
		smoke_tst = value > 0.5                 -- held while the mouse button is down
	end
	push()
end

function update()
	crew.update()
	local dc = p_dc:get() > 0.5 or p_battery:get() > 0.5
	p_smoke_light:set((smoke_tst and dc) and 1 or 0)
	for i = 1, DET_COUNT do
		p_det_off[i]:set((dc and not det_on[i]) and 1 or 0)
	end
	for n = 1, 4 do
		local seen = dc and p_fire[n]:get() > 0.5 and (det_on[n] or det_on[9 - n])
		local shutoff_off = p_shutoff_act:get() > 0.5 and p_shutoff[n]:get() < 0.5
		p_pull_lt[n]:set(seen and 1 or 0)
		p_eng_lt[n]:set((dc and (seen or handle[n]) and not shutoff_off) and 1 or 0)
		p_handle[n]:set(handle[n] and 1 or 0)
		p_rot[n]:set(rot[n])
		agent_t[n] = math.max(0, agent_t[n] - DT)
		p_agent[n]:set(agent_t[n] > 0 and 1 or 0)
	end
	p_agent_low:set((dc and not (bottles[1][1] and bottles[1][2] and bottles[2][1] and bottles[2][2])) and 1 or 0)
	for w = 1, 2 do
		for ab = 1, 2 do p_agent_low_lt[(w - 1) * 2 + ab]:set((dc and not bottles[w][ab]) and 1 or 0) end
	end
end

-- multicrew
crew.channel(12,
	function()
		return {det = det_on, arm = smoke_arm, rot = rot,
		        bot = {bottles[1][1], bottles[1][2], bottles[2][1], bottles[2][2]}}
	end,
	function(t)
		local changed = false
		if type(t.det) == "table" then
			for i = 1, DET_COUNT do
				local v = t.det[i] and true or false
				if v ~= (det_on[i] and true or false) then det_on[i] = v; changed = true end
			end
		end
		if type(t.arm) == "boolean" and t.arm ~= smoke_arm then smoke_arm = t.arm; changed = true end
		if type(t.bot) == "table" then
			for k = 1, 4 do
				if type(t.bot[k]) == "boolean" then bottles[math.floor((k + 1) / 2)][(k - 1) % 2 + 1] = t.bot[k] end
			end
		end
		if type(t.rot) == "table" then
			for n = 1, 4 do
				local v = tonumber(t.rot[n])
				if v and (v == -1 or v == 0 or v == 1) and v ~= rot[n] then
					rot[n] = v; handle[n] = v ~= 0
					crew.move(dev, device_commands["Button_" .. (CMD_POS_FIRST + n - 1)], v)
				end
			end
		end
		if changed then push() end
	end)

need_to_be_closed = false
