dofile(LockOn_Options.script_path .. "command_defs.lua")
dofile(LockOn_Options.script_path .. "Paper/paper_menu.lua")
dofile(LockOn_Options.script_path .. "Paper/paper_state.lua")
dofile(LockOn_Options.script_path .. "devices.lua")
dofile(LockOn_Options.script_path .. "Paper/paper_switches.lua")

local dev = GetSelf()
local DT  = 0.05
make_default_activity(DT)

local CMD = {TOGGLE = global_commands.PAPER_TOGGLE, NEXT = global_commands.PAPER_NEXT,
             PREV = global_commands.PAPER_PREV, SELECT = global_commands.PAPER_SELECT,
             BACK = global_commands.PAPER_BACK, HEAD = global_commands.PAPER_HEAD,
             RELEASE = global_commands.PAPER_RELEASE, RELOAD = global_commands.PAPER_RELOAD}
for _k, c in pairs(CMD) do dev:listen_command(c) end
local ITEM_CMD = {}                                   -- number keys: PRESS 1-8 on the wheel
for i = 1, 8 do ITEM_CMD[global_commands["PAPER_ITEM_" .. i]] = i; dev:listen_command(global_commands["PAPER_ITEM_" .. i]) end

local P = {}
local opened_now = false
local function out(name, v) P[name] = P[name] or get_param_handle(name); P[name]:set(v) end
local function pnum(name) P[name] = P[name] or get_param_handle(name); return tonumber(P[name]:get()) or 0 end

local open, page, sel, stack = false, 1, 0, {}   -- sel 0: nothing (the hub)
local seq, waiting, wait_t = 0, false, 0
local msg, msg_t = 0, 0
local MSG_TIME, ACK_TIMEOUT = 4, 1.5

local function show(id) msg, msg_t = id, MSG_TIME end
local NOTES = false
local function note(msg)                   -- dcs.log ("PAPER ...")
	if not NOTES then return end
	if log and log.write and log.INFO then pcall(log.write, "PAPER", log.INFO, msg) else print("PAPER " .. msg) end
end

-- head selection
local HEAD_DEAD  = 6
local DWELL      = 0.8
local HEAD_STALE = 0.5
local head_enabled = true
local hold_mode    = false
local head = {seq = -1, age = 99, yaw0 = nil, pitch0 = nil}
local function options_load()
	if not get_plugin_option_value then return end
	local ok, m = pcall(get_plugin_option_value, "C17A", "PaperWheelMode", "local")
	if ok and m ~= nil then hold_mode = (tonumber(m) == 1) end
	local ok2, h = pcall(get_plugin_option_value, "C17A", "PaperHeadSelect", "local")
	if ok2 and h ~= nil then head_enabled = (tonumber(h) ~= 0) end
end
local head_in = {y = nil, p = nil, new = false}
local function head_read()
	if not head_in.new then return nil end
	head_in.new = false
	return head_in.y, head_in.p
end
local cam_seq, cam_age = -1, 99
local BANK_SIGN = 1
local function head_from_efm()
	cam_age = cam_age + DT
	local seq = pnum("C17_CAM_SEQ")
	if seq <= 0 or seq == cam_seq then return end
	cam_seq, cam_age = seq, 0
	local B = get_base_data and get_base_data()
	if not B then return end
	local function g(f) local ok, v = pcall(function() return B[f](B) end); return (ok and tonumber(v)) or 0 end
	local h, p, b = 2 * math.pi - g("getHeading"), g("getPitch"), BANK_SIGN * g("getRoll")
	local ch, sh, cp, sp, cb, sb = math.cos(h), math.sin(h), math.cos(p), math.sin(p), math.cos(b), math.sin(b)
	local f  = {cp * ch, sp, cp * sh}                -- forward (x north, y up, z east)
	local r0 = {-sh, 0, ch}                          -- right, wings level
	local u0 = {-sp * ch, cp, -sp * sh}              -- up, wings level
	local r = {r0[1] * cb - u0[1] * sb, r0[2] * cb - u0[2] * sb, r0[3] * cb - u0[3] * sb}
	local u = {u0[1] * cb + r0[1] * sb, u0[2] * cb + r0[2] * sb, u0[3] * cb + r0[3] * sb}
	local vx, vy, vz = pnum("C17_CAM_X"), pnum("C17_CAM_Y"), pnum("C17_CAM_Z")
	local fx = vx * f[1] + vy * f[2] + vz * f[3]
	local fy = vx * u[1] + vy * u[2] + vz * u[3]
	local fz = vx * r[1] + vy * r[2] + vz * r[3]
	local atan2 = math.atan2 or math.atan
	head_in.y = math.deg(atan2(fz, fx))
	head_in.p = math.deg(atan2(fy, math.sqrt(fx * fx + fz * fz)))
	head_in.new = true
end
local function items() return PAPER_MENU[page].items end

-- what each slot shows
local function active(p, s)
	local pg = PAPER_MENU[p]
	local slot = pg and pg.items[s]
	if not slot then return nil end
	local n = pnum("PAPER_SLOT_" .. p .. "_" .. s)
	if n < -0.5 then return nil end
	local list = slot.alts or {slot}
	return list[math.max(1, math.floor(n + 0.5))]
end
local function shown(p, s) return active(p, s) ~= nil end
local function show_check()
	if sel > 0 and not shown(page, sel) then sel = 0 end          -- what you had selected went away
end
-- the next shown slot from sel, going dir (+1 / -1); 0 if none
local function step(dir)
	local n = #items()
	local s = sel
	for _i = 1, n do
		s = (s + dir - 1) % n + 1
		if shown(page, s) then return s end
	end
	return 0
end
local function publish()
	out("PAPER_OPEN", open and 1 or 0)
	out("PAPER_PAGE", page)
	out("PAPER_SEL", sel - 1)
	local m = PAPER_SUBTITLES and msg or 0
	out("PAPER_MSG", m)
	out("PAPER_MSG_BOX", (m > 0 and PAPER_BAR_BOX) and (PAPER_BAR_BOX(m)) or 0)   -- the bar's box for this line
	out("PAPER_DEV", devices.PAPER)        -- this device's number
	out("PAPER_SET_HOLD", hold_mode and 1 or 0)
	out("PAPER_HEAD_WANT", (open and head_enabled) and 1 or 0)
	out("PAPER_SET_HEAD", head_enabled and 1 or 0)
end
local function go_back()
	if #stack > 0 then page = table.remove(stack); sel = 0 else open = false end
end

-- what Paperweight sees
local STATE_DT, state_t = 0.2, 0
local R2D, M2FT, MS2KT = 180 / math.pi, 3.280840, 1.943844
local S = get_base_data and get_base_data()
local function base(k)
	if not S then return 0 end
	local function g(f) local ok, v = pcall(function() return S[f](S) end); return (ok and tonumber(v)) or 0 end
	if k == "ias" then return g("getIndicatedAirSpeed") * MS2KT
	elseif k == "alt" then return g("getBarometricAltitude") * M2FT
	elseif k == "agl" then return pnum("RADAR_ALT_FT")
	elseif k == "vs" then return g("getVerticalVelocity") * 196.8504
	elseif k == "gs" then
		local ok, vx, vy, vz = pcall(function() return S.getSelfVelocity(S) end)
		if ok and type(vx) == "table" then vx, vz = vx.x, vx.z end
		return ok and math.sqrt((tonumber(vx) or 0) ^ 2 + (tonumber(vz) or 0) ^ 2) * MS2KT or 0
	elseif k == "pitch" then return g("getPitch") * R2D
	elseif k == "bank" then return g("getRoll") * R2D
	elseif k == "hdg" then return (g("getMagneticHeading") * R2D) % 360 end
	return 0
end
local function state_publish()
	out("PW_WHEEL_SIG", PAPER_WHEEL_SIG or 0)
	for _i, it in ipairs(PAPER_STATE) do
		if it.param then out("PW_" .. it[1], pnum(it.param))
		elseif it.base then out("PW_" .. it[1], base(it.base))
		else out("PW_" .. it[1], 0) end
	end
end
local function state_list()
	local names = {}
	for _i, it in ipairs(PAPER_STATE) do names[#names + 1] = it[1] end
	names[#names + 1] = "WHEEL_SIG"
	local list = table.concat(names, ",")
	if #list > 1000 then NOTES = true; note("PW_LIST is " .. #list .. " characters - Paper.dll reads 1,023 at most") end
	out("PW_LIST", list)
	note("watching " .. #names .. " items")
	for _i, it in ipairs(PAPER_STATE) do
		if it.arg then note("state item " .. it[1] .. " uses a draw argument - not read (give it a parameter)") end
	end
end

local say_seq = 0
function post_initialize()
	say_seq = pnum("PAPER_SAY_SEQ")
	state_list()
	state_publish()
	options_load()
	note("options: wheel " .. (hold_mode and "hold" or "tap") .. ", head selection " .. (head_enabled and "on" or "off"))
	out("PAPER_ACT", 0); out("PAPER_ACT_SEQ", 0)
	show_check()
	publish()
end

local function commit()
	local it = (sel > 0) and active(page, sel) or nil
	if not it or it.close then open = false
	elseif it.page then stack[#stack + 1] = page; page, sel = it.page, 0
	elseif it.back then go_back()
	elseif it.act then
		seq = seq + 1
		out("PAPER_ACT", it.act); out("PAPER_ACT_SEQ", seq)
		note("action " .. it.act .. " sent (seq " .. seq .. ")")
		waiting, wait_t = true, 0
		open = false
	end
end

function SetCommand(command, value)
	if command == global_commands.PAPER_HEAD_YAW or command == global_commands.PAPER_HEAD_PITCH then return end
	if command == CMD.HEAD then
		head_enabled = not head_enabled
		note("head selection " .. (head_enabled and "on" or "off"))
		publish()
		return
	elseif command == CMD.RELOAD then                -- Paper.dll reloads the brain scripts
		out("PAPER_RELOAD", pnum("PAPER_RELOAD") + 1)
		note("reload brain")
		return
	elseif command == CMD.TOGGLE then                -- key down
		if not open then open, page, sel, stack = true, 1, 0, {}; opened_now = true
		elseif not hold_mode then commit() end        -- tap: the second press chooses
	elseif command == CMD.RELEASE then               -- key up
		if hold_mode and open then commit() end
		opened_now = false
	elseif not open then
		return
	elseif ITEM_CMD[command] then                    -- a number key: that slot, chosen
		if shown(page, ITEM_CMD[command]) then sel = ITEM_CMD[command]; commit() end
	elseif command == CMD.NEXT then
		sel = step(1)
	elseif command == CMD.PREV then
		if sel == 0 then sel = #items() + 1 end
		sel = step(-1)
	elseif command == CMD.BACK then
		go_back()
	elseif command == CMD.SELECT then
		commit()
	end
	publish()
end

-- Paperweight's hands
local do_seq = 0
local function hands()
	local h = get_param_handle("PAPER_DO")
	local s = h and h:get()
	if type(s) ~= "string" or s == "" then return end
	local sq, name, v = s:match("^(%d+)|([%w_]+)|([%-%d%.]+)$")
	sq, v = tonumber(sq), tonumber(v)
	if not sq or sq == do_seq then return end
	do_seq = sq
	local sw = PAPER_SWITCHES[name]
	local ok, how = false, "click"
	if sw and v then
		if sw.action and dispatch_action then             -- a DCS command, as a key press
			how = "command " .. sw.action
			ok = pcall(dispatch_action, nil, sw.action, v)
		end
		if not ok and sw.dev and sw.cmd then
			how = "click"
			local cv = v * (sw.scale or 1)
			ok = pcall(function() GetDevice(sw.dev):performClickableAction(sw.cmd, cv) end)
		end
	end
	note(string.format("hands: %s -> %s (%s)%s", tostring(name), tostring(v), how, ok and "" or " FAILED"))
	out("PAPER_DO_ACK", ok and sq or -sq)
end
local function listen()
	local sq = pnum("PAPER_SAY_SEQ")
	if sq ~= say_seq then say_seq = sq; show(pnum("PAPER_SAY")) end
end

local was_open, was_page = false, 0
local dwell, dwell_sel = 0, 0
local look_x, look_y, look_on = 0, 0, 0
function update()
	state_t = state_t + DT
	if state_t >= STATE_DT then state_t = 0; state_publish() end
	hands()
	listen()
	show_check()
	if open ~= was_open or page ~= was_page then
		was_open, was_page = open, page
		head.yaw0 = nil
		look_on = 0
		head_read()
	end
	if open and head_enabled then
		head.age = head.age + DT
		head_from_efm()
		local y, p = head_read()
		if y then
			head.age = 0
			if not head.yaw0 then head.yaw0, head.pitch0 = y, p     -- where you looked when it opened
			else
				local dx = ((y - head.yaw0 + 180) % 360) - 180
				local dy = p - head.pitch0
				local r = math.sqrt(dx * dx + dy * dy) * PAPER_R_IN / HEAD_DEAD
				local k = (r > PAPER_R_OUT) and PAPER_R_OUT / r or 1
				local d = math.max(1e-6, math.sqrt(dx * dx + dy * dy))
				look_x, look_y = dx / d * r * k, dy / d * r * k
				look_on = (r > PAPER_R_IN) and 2 or 1
				if dx * dx + dy * dy > HEAD_DEAD * HEAD_DEAD then
					local atan2 = math.atan2 or math.atan
					local a = math.deg(atan2(dx, dy)) % 360      -- 0 up, clockwise (as the wheel)
					local slot = math.floor((a + 180 / PAPER_SLOTS) / (360 / PAPER_SLOTS)) % PAPER_SLOTS + 1
					sel = shown(page, slot) and slot or 0
				else
					sel = 0                                  -- in the hub: nothing
				end
			end
		elseif head.age > HEAD_STALE then
			head.yaw0, look_on = nil, 0
		end
		local it = (sel > 0) and active(page, sel) or nil
		if hold_mode and it and (it.page or it.back) and sel == dwell_sel then
			dwell = dwell + DT
			if dwell >= DWELL then dwell = 0; commit() end
		else
			dwell, dwell_sel = 0, sel
		end
	end
	if not open then look_on = 0 end
	out("PAPER_LOOK_X", look_x); out("PAPER_LOOK_Y", look_y); out("PAPER_LOOK_ON", look_on)
	local atan2 = math.atan2 or math.atan
	out("PAPER_LOOK_A", atan2(look_x, look_y))
	out("PAPER_LOOK_R", math.sqrt(look_x * look_x + look_y * look_y))
	if waiting then
		wait_t = wait_t + DT
		if pnum("PAPER_ACK") == seq then
			waiting = false
			local id = pnum("PAPER_REPLY")
			if PAPER_REPLY[id] then show(id) end
		elseif wait_t > ACK_TIMEOUT then
			waiting = false
			note("no reply from Paper.dll (is it rebuilt?)")
			show(10)
		end
	end
	if msg_t > 0 then
		msg_t = msg_t - DT
		if msg_t <= 0 then msg = 0 end
	end
	publish()
end

need_to_be_closed = false
