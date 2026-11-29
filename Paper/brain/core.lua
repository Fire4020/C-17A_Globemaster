-- The engine Paperweight's jobs are written in

local Brain = {rules = {}, tasks = {}, hands = nil, time = 0}
_G.Brain = Brain
require("wheel_lib")

-- settings
Brain.GAP    = {1.5, 3.0}   -- pause after a switch (s)
Brain.REACH  = {0.3, 0.7}   -- from taking the hands to the click
Brain.VERIFY = 2.0

-- the cockpit
function get(item) return pw.get(item) end
function on(item) return (pw.get(item) or 0) > 0.5 end
function on_ground() return on("WOW") end
function engines_running()
	local n = 0
	for i = 1, 4 do if (pw.get("N2_" .. i) or 0) > 55 then n = n + 1 end end
	return n
end
function phase() return pw.phase() end
function crewed() return on("CREW") end
function now() return Brain.time end
function log(...)
	local t = {}
	for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end
	pw.log(table.concat(t, " "))
end

local function rnd(a, b) if not b then return a end return a + (b - a) * pw.random() end

-- tasks
local current                                  -- the task running right now (in a resume)

function wait(a, b)
	local untl = Brain.time + rnd(a, b)
	while Brain.time < untl do coroutine.yield() end
end

function wait_until(fn, timeout)
	local limit = timeout and Brain.time + timeout
	while not fn() do
		if limit and Brain.time >= limit then return false end
		coroutine.yield()
	end
	return true
end

local function take_hands()
	local t = current
	t.wants_hands = true
	while Brain.hands ~= t do
		if Brain.hands == nil then
			local best
			for _i, o in ipairs(Brain.tasks) do
				if o.wants_hands and (not best or o.priority > best.priority) then best = o end
			end
			if best == t then Brain.hands = t end
		end
		if Brain.hands ~= t then coroutine.yield() end
	end
	t.wants_hands = false
end
local function free_hands()
	if Brain.hands == current then Brain.hands = nil end
end

function set(sw, value, item)
	item = item or sw
	local v = get(item)
	if v and math.abs(v - value) < 0.25 then return true end          -- already there
	take_hands()
	wait(Brain.REACH[1], Brain.REACH[2])
	local seq = pw.click(sw, value)
	log(current.name .. ": " .. sw .. " -> " .. value)
	local clicked = wait_until(function() return pw.ack(seq) ~= 0 end, 2.0) and pw.ack(seq) == 1
	local took = clicked and wait_until(function()
		local x = get(item)
		return x ~= nil and math.abs(x - value) < 0.25
	end, Brain.VERIFY)
	free_hands()
	if not took then
		log(current.name .. ": " .. sw .. " didn't take (" .. (clicked and ("still " .. tostring(get(item))) or "not clicked") .. ")")
		return false
	end
	wait(Brain.GAP[1], Brain.GAP[2])
	return true
end

function press(sw, value)
	value = value or 1
	take_hands()
	wait(Brain.REACH[1], Brain.REACH[2])
	local seq = pw.click(sw, value)
	log(current.name .. ": press " .. sw .. (value ~= 1 and (" " .. value) or ""))
	local ok = wait_until(function() return pw.ack(seq) ~= 0 end, 2.0) and pw.ack(seq) == 1
	free_hands()
	if not ok then log(current.name .. ": " .. sw .. " not clicked"); return false end
	wait(Brain.GAP[1], Brain.GAP[2])
	return true
end

local reported = {}
local function trouble(where, err)
	if reported[where] then return end
	reported[where] = true
	log(where .. " failed: " .. tostring(err))
	local id = PHRASES and PHRASES.script_error
	if id then pw.say(id) end
end

function say(name)
	local id = PHRASES and PHRASES[name]
	if not id then log("no phrase '" .. tostring(name) .. "'"); return end
	pw.say(id)
	Brain.last_said = id
end

-- named tasks
TASKS = {}
function task(name, fn)
	assert(type(name) == "string" and type(fn) == "function", "task(name, function)")
	if TASKS[name] then log("task '" .. name .. "' defined twice - the last one wins") end
	TASKS[name] = fn
end
local function job_fn(x)
	if type(x) == "function" then return x end
	if type(x) == "string" then
		if not TASKS[x] then log("no task '" .. x .. "'") end
		return TASKS[x]
	end
end
local function running(name)
	for _i, t in ipairs(Brain.tasks) do if t.job == name then return t end end
end
function do_task(name)
	local fn = job_fn(name)
	if not fn then return nil end
	return fn()
end

local function start(rule)
	local fn = job_fn(rule.run)
	if not fn then return nil end
	local job = type(rule.run) == "string" and rule.run or nil
	if job and running(job) then log(rule.name .. ": '" .. job .. "' is already running"); return nil end
	local t = {name = rule.name, job = job, priority = rule.priority or 5, co = coroutine.create(fn), rule = rule, his = not rule.crew}
	Brain.tasks[#Brain.tasks + 1] = t
	log("start: " .. rule.name)
	return t
end

-- rules
function rule(r)
	assert(r.name and r.when and r.run, "rule needs name, when, run (a function or a task's name)")
	r.armed = true
	Brain.rules[#Brain.rules + 1] = r
	return r
end

-- the wheel
Brain.slots, Brain.show_t = {}, 0
Brain.SHOW_DT = 0.2
if not pw.slot then
	log("this Paper.dll can't change the wheel's slots - rebuild it")
	pw.slot = function() end
end
local function his_page(pg) return not pg or not pg.header or pg.header == "PAPERWEIGHT" end
local function his_item(it, pg)
	if not his_page(pg) or it.back then return false end
	if it.page then return his_page(PAPER_MENU[it.page]) end
	return true
end
local show_warned = {}
local function visible(it, pg)
	if crewed() and his_item(it, pg) then return false end
	local c = it.show
	if type(c) == "string" then return on(c) end
	if type(c) == "function" then
		local ok, r = pcall(c)
		if ok then return r and true or false end
		if not show_warned[it] then show_warned[it] = true; log("show for " .. it[1] .. " failed: " .. tostring(r)) end
	end
	return true
end
local function show_update()
	for p, pg in ipairs(PAPER_MENU) do
		for s, slot in ipairs(pg.items) do
			local n = -1
			for k, it in ipairs(slot_items(slot)) do
				if visible(it, pg) then n = k; break end
			end
			local key = p .. "_" .. s
			if Brain.slots[key] ~= n then Brain.slots[key] = n; pw.slot(p, s, n) end
		end
	end
end

local function item_by_act(act)                -- -> the item, its page
	for _p, pg in ipairs(PAPER_MENU) do
		for _s, slot in ipairs(pg.items) do
			for _k, it in ipairs(slot_items(slot)) do if it.act == act then return it, pg end end
		end
	end
end
local SILENT = 9
local function default_reply(pg)
	if pg and pg.header and pg.header ~= "PAPERWEIGHT" then return SILENT end
	return PHRASES.copy
end
function brain_wheel(act)
	local it, pg = item_by_act(act)
	if it and crewed() and his_item(it, pg) then
		log("wheel: " .. it[1] .. " - not with a player in the crew")
		return SILENT
	end
	local fn = it and job_fn(it.select)
	if not fn then
		log("wheel: " .. (it and it[1] or ("act " .. act)) .. " - nothing to do")
		return PHRASES.not_trained
	end
	local job = type(it.select) == "string" and it.select or nil
	if job and running(job) then
		log("wheel: " .. it[1] .. " - '" .. job .. "' is already running")
		return (default_reply(pg) == SILENT) and SILENT or (PHRASES.already_on_it or PHRASES.copy)
	end
	local t = {name = "wheel: " .. it[1], job = job, priority = 6, co = coroutine.create(fn), his = his_page(pg)}
	Brain.last_said = nil
	current = t
	local ok, r = coroutine.resume(t.co)
	current = nil
	if not ok then
		trouble(t.name, r)
		if Brain.hands == t then Brain.hands = nil end
		return PHRASES.script_error or PHRASES.not_trained
	end
	if coroutine.status(t.co) ~= "dead" then
		Brain.tasks[#Brain.tasks + 1] = t              -- carries on (waits, switches)
		log("start: " .. t.name)
		r = nil
	end
	local id = (type(r) == "string" and PHRASES[r]) or Brain.last_said or default_reply(pg)
	if type(r) == "string" and not PHRASES[r] then log(t.name .. ": no phrase '" .. r .. "'") end
	log(t.name .. " -> reply " .. tostring(id))
	return id or PHRASES.not_trained
end

-- the tick (Paper.dll)
local sig_checked = false
local function sig_check()
	sig_checked = true
	local theirs = get("WHEEL_SIG")
	if theirs and theirs > 0 and theirs ~= PAPER_WHEEL_SIG then
		log("the cockpit's wheel is older than wheel.lua - restart the mission to see the changes")
		if PHRASES.wheel_changed then pw.say(PHRASES.wheel_changed) end
	end
end

function brain_tick(dt)
	Brain.time = Brain.time + dt
	Brain.show_t = Brain.show_t + dt
	if Brain.show_t >= Brain.SHOW_DT then Brain.show_t = 0; show_update() end
	if not sig_checked and Brain.time > 1.0 then sig_check() end
	local crew = crewed()
	if crew then
		for k = #Brain.tasks, 1, -1 do
			local t = Brain.tasks[k]
			if t.his then
				if Brain.hands == t then Brain.hands = nil end
				if t.rule then t.rule.task = nil end
				log("dropped (a player is in the crew): " .. t.name)
				table.remove(Brain.tasks, k)
			end
		end
	end
	for _i, r in ipairs(Brain.rules) do
		if crew and not r.crew then
		elseif r.armed and not r.task then
			local ok, yes = pcall(r.when)
			if not ok then trouble("rule '" .. r.name .. "' when", yes)
			elseif yes then r.armed = false; r.task = start(r) end
		elseif not r.armed and not r.task and r.rearm then
			local ok, yes = pcall(r.rearm)
			if not ok then trouble("rule '" .. r.name .. "' rearm", yes)
			elseif yes then r.armed = true; log("rearmed: " .. r.name) end
		end
	end
	local i = 1
	while i <= #Brain.tasks do
		local t = Brain.tasks[i]
		current = t
		local ok, err = coroutine.resume(t.co)
		current = nil
		if not ok then reported["task '" .. t.name .. "'"] = nil; trouble("task '" .. t.name .. "'", err) end
		if coroutine.status(t.co) == "dead" then
			if Brain.hands == t then Brain.hands = nil end
			if t.rule then t.rule.task = nil end
			log("done: " .. t.name)
			table.remove(Brain.tasks, i)
		else
			i = i + 1
		end
	end
end
