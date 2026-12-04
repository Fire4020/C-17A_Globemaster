local M = {}

local PERIOD = 0.25        -- s between looks at the state (owner)
local HOLD   = 1.0
local MAX    = 60000

local p_follow = get_param_handle("C17_CREW_FOLLOW")   -- 1: another seat's PC owns the aircraft
local p_peers  = get_param_handle("C17_CREW_PEERS")    -- other seats connected (-1: not known)

local function now()
	if get_absolute_model_time then
		local ok, t = pcall(get_absolute_model_time)
		if ok and type(t) == "number" then return t end
	end
	return os.clock()
end

-- state <-> text
local function write(v, out, depth)
	local tv = type(v)
	if tv == "number" then
		if v ~= v or v == math.huge or v == -math.huge then v = 0 end
		if v == math.floor(v) and math.abs(v) < 2e9 then out[#out + 1] = string.format("n%d;", v)
		else out[#out + 1] = string.format("n%.12g;", v) end
	elseif tv == "string" then
		v = v:gsub("%z", "")
		out[#out + 1] = "s" .. #v .. ":" .. v
	elseif tv == "boolean" then
		out[#out + 1] = v and "t" or "f"
	elseif tv == "table" and depth < 12 then
		out[#out + 1] = "{"
		-- in a fixed order, so the same state always makes the same text
		local keys = {}
		for k, x in pairs(v) do
			local tk, tx = type(k), type(x)
			if (tk == "number" or tk == "string") and (tx == "number" or tx == "string" or tx == "boolean" or tx == "table") then
				keys[#keys + 1] = k
			end
		end
		table.sort(keys, function(a, b)
			local ta, tb = type(a), type(b)
			if ta ~= tb then return ta == "number" end
			return a < b
		end)
		for _i, k in ipairs(keys) do
			write(k, out, depth + 1)
			write(v[k], out, depth + 1)
		end
		out[#out + 1] = "}"
	else
		out[#out + 1] = "f"
	end
end

local function read(s, i, depth)
	local c = s:sub(i, i)
	if c == "n" then
		local j = s:find(";", i + 1, true)
		if not j then return nil end
		local v = tonumber(s:sub(i + 1, j - 1))
		if not v then return nil end
		return v, j + 1
	elseif c == "s" then
		local j = s:find(":", i + 1, true)
		if not j then return nil end
		local n = tonumber(s:sub(i + 1, j - 1))
		if not n or n < 0 or n ~= math.floor(n) or j + n > #s then return nil end
		return s:sub(j + 1, j + n), j + n + 1
	elseif c == "t" then return true, i + 1
	elseif c == "f" then return false, i + 1
	elseif c == "{" and depth < 12 then
		local t = {}
		i = i + 1
		while true do
			if i > #s then return nil end
			if s:sub(i, i) == "}" then return t, i + 1 end
			local k, v
			k, i = read(s, i, depth + 1)
			if k == nil or (type(k) ~= "number" and type(k) ~= "string") then return nil end
			v, i = read(s, i, depth + 1)
			if v == nil then return nil end
			t[k] = v
		end
	end
	return nil
end

function M.to_text(v)
	local out = {}
	write(v, out, 0)
	return table.concat(out)
end
function M.from_text(s)
	if type(s) ~= "string" or s == "" then return nil end
	local v, i = read(s, 1, 0)
	if v == nil or i ~= #s + 1 then return nil end
	return v
end

-- helpers for the take-over functions
function M.assign(dst, src, keep)
	if type(dst) ~= "table" or type(src) ~= "table" then return end
	for k, v in pairs(dst) do
		local tv = type(v)
		if src[k] == nil and tv ~= "function" and tv ~= "userdata" and not (keep and keep[k]) then dst[k] = nil end
	end
	for k, v in pairs(src) do
		if not (keep and keep[k]) then
			if type(v) == "table" then
				if type(dst[k]) ~= "table" then dst[k] = {} end
				M.assign(dst[k], v)
			else
				dst[k] = v
			end
		end
	end
end
-- only the keys src has are taken (dst keeps the rest)
function M.merge(dst, src)
	if type(dst) ~= "table" or type(src) ~= "table" then return end
	for k, v in pairs(src) do
		if type(v) == "table" then
			if type(dst[k]) ~= "table" then dst[k] = {} end
			M.merge(dst[k], v)
		else
			dst[k] = v
		end
	end
end
function M.take(dst, src, keys)
	if type(dst) ~= "table" or type(src) ~= "table" then return end
	for _i, k in ipairs(keys) do
		local v = src[k]
		if type(v) == "table" then
			if type(dst[k]) ~= "table" then dst[k] = {} end
			M.assign(dst[k], v)
		else
			dst[k] = v
		end
	end
end
function M.pick(src, keys)
	local t = {}
	for _i, k in ipairs(keys) do t[k] = src[k] end
	return t
end
-- a copy without some keys (for the state function)
function M.without(t, skip)
	local c = {}
	for k, v in pairs(t) do if not skip[k] then c[k] = v end end
	return c
end
function M.move(device, command, value)
	if not device or not command or type(value) ~= "number" then return end
	pcall(function() device:performClickableAction(command, value, true) end)
end

local UP_PERIOD = 0.12
local up_tx, up_rx = get_param_handle("CREW_UP_TX"), get_param_handle("CREW_UP_RX")
local up_handlers, up_pending, up_next, up_n = {}, {}, 0, 0
local hold_until_up = nil
local up_got = up_rx:get()
local up_id = math.floor((os.clock() * 1000) % 100000)
function M.on_up(name, fn) up_handlers[name] = fn end
function M.up(name, value)
	up_pending[name] = {v = value}
	hold_until_up = now() + 1.5
end
local function up_update(t, peers)
	local text = up_rx:get()
	if type(text) == "string" and text ~= "" and text ~= up_got then
		up_got = text
		local ok, m = pcall(M.from_text, text)
		if ok and type(m) == "table" and type(m.n) == "string" and up_handlers[m.n] then
			hold_until_up = t + 1.5
			pcall(up_handlers[m.n], m.v)
		end
	end
	if t < up_next then return end
	local name = next(up_pending)
	if not name then return end
	local item = up_pending[name]; up_pending[name] = nil
	if peers == 0 then return end
	up_next = t + UP_PERIOD
	up_n = up_n + 1
	up_tx:set(M.to_text({n = name, v = item.v, q = up_id * 100000 + up_n}))
end

-- the channels
local channels = {}
local hold_until = -1

function M.follow() return (tonumber(p_follow:get()) or 0) > 0.5 end
function M.touch() hold_until = now() + HOLD end
function M.held() return now() < hold_until end

function M.channel(n, get, set)
	channels[#channels + 1] = {
		n = n, get = get, set = set,
		tx = get_param_handle("CREW_TX_" .. n), rx = get_param_handle("CREW_RX_" .. n),
		sent = nil, got = nil, state = nil, next_t = 0, was_follow = false,
	}
end

function M.update()
	local follow = M.follow()
	local t = now()
	up_update(t, tonumber(p_peers:get()) or 0)
	if hold_until_up and hold_until_up > hold_until then hold_until = hold_until_up end
	hold_until_up = nil
	for _i, c in ipairs(channels) do
		if follow then
			local text = c.rx:get()
			if type(text) == "string" and text ~= "" and text ~= c.got then
				c.got = text
				local ok, v = pcall(M.from_text, text)
				if ok and type(v) == "table" then c.state = v end
			end
			if c.state and t >= hold_until then
				local fresh = (c.state ~= c.applied) or (c.applied_hold ~= hold_until)
				c.applied, c.applied_hold = c.state, hold_until
				local ok, err = pcall(c.set, c.state, fresh)
				if not ok and not c.complained then
					c.complained = true
					if log and log.write then pcall(log.write, "C17", log.ERROR or 1, "crew_share channel " .. c.n .. ": " .. tostring(err)) end
				end
			end
			c.sent = nil
		else
			c.state, c.got, c.applied = nil, nil, nil
			local peers = tonumber(p_peers:get()) or 0
			if peers ~= 0 and t >= c.next_t then
				c.next_t = t + PERIOD
				local ok, text = pcall(function() return M.to_text(c.get()) end)
				if ok and type(text) == "string" and #text <= MAX and text ~= c.sent then
					c.sent = text
					c.tx:set(text)
				end
			elseif peers == 0 then
				c.sent = nil
			end
		end
	end
end

return M
