-- MCD radio pages (loaded by Systems/mcd_device.lua)
local M = {}

M.radio, M.pre_pg = 1, 1
local BAND = {{30000, 399975}, {30000, 399975}, {225000, 399975}, {30000, 87975}, {2000, 29999}, {2000, 29999}}

local function pnum(name) return tonumber(get_param_handle(name):get()) or 0 end
local function cmd(i, f, value)
	local cnc = GetDevice and GetDevice(devices.CNC_LEFT)
	if not cnc then return false end
	return pcall(function() cnc:SetCommand(device_commands["Button_" .. (100 + 10 * (i - 1) + f)], value) end)
end

local function parse(s, i)
	local ch = s:match("^CH?(%d+)$")
	if ch then
		ch = tonumber(ch)
		if ch >= 1 and ch <= 40 and pnum("CNC_R" .. i .. "_P" .. ch) > 0 then return -ch end
		return nil
	end
	if not s:match("^%d+%.?%d*$") then return nil end
	local khz = math.floor(tonumber(s) * 1000 + 0.5)
	if khz < BAND[i][1] or khz > BAND[i][2] then return nil end
	return khz
end

function M.any_on()
	for i = 1, 6 do if pnum("CNC_R" .. i .. "_PWR") > 0.5 then return true end end
	return false
end
function M.quick()                                   -- COMM INDEX *QUICK ON / OFF: all radios
	local v = M.any_on() and 3 or 2
	for i = 1, 6 do cmd(i, 4, v) end
end

-- UP / DOWN
function M.step(page, dir)
	if page == 90 then
		M.radio = (M.radio % 2 == 1) and M.radio + 1 or M.radio - 1      -- the other of the pair
	elseif page == 91 then
		M.pre_pg = (M.pre_pg - 1 + dir) % 4 + 1
	end
end

-- LSK k (1-6 left, 7-12 right) on page with scratchpad s.
function M.lsk(page, k, s)
	local i = M.radio
	if page == 90 then
		if k == 1 or k == 2 then
			if s == "" then return nil end
			local v = parse(s, i)
			if not v then return "bad" end
			cmd(i, (k == 1) and 2 or 1, v)
			return "ok"
		elseif k == 3 then cmd(i, 3, 1)
		elseif k == 7 then cmd(i, 4, 1)
		elseif k == 8 then if i <= 4 then cmd(i, 5, 1) end
		elseif k == 9 then cmd(i, 6, 1)
		elseif k == 6 then return "index"
		elseif k == 12 then M.pre_pg = 1; return "presets" end
		return nil
	elseif page == 91 then
		if k == 6 then return "radio" elseif k == 12 then return "back" end
		local slot = (k <= 5) and k or ((k >= 7 and k <= 11) and k - 1 or nil)
		if not slot then return nil end
		local ch = (M.pre_pg - 1) * 10 + slot
		if s == "" then
			if pnum("CNC_R" .. i .. "_P" .. ch) <= 0 then return nil end
			cmd(i, 1, -ch)
			return "radio"
		end
		cmd(i, 7, ch)
		if s == "DELETE" then cmd(i, 8, 0); return "ok" end
		local v = parse(s, i)
		if not v or v < 0 then return "bad" end
		cmd(i, 8, v)
		return "ok"
	end
	return nil
end

function M.publish(out)
	local p = "CNC_R" .. M.radio .. "_"
	out("MCD_RAD_SEL", M.radio)
	for _i, n in ipairs({"ACT", "STBY", "ACT_CH", "STBY_CH", "PWR", "GRD", "SQL", "ON"}) do
		out("MCD_RAD_" .. n, pnum(p .. n))
	end
	out("MCD_RAD_HF", M.radio >= 5 and 1 or 0)
	out("MCD_PRE_PG", M.pre_pg)
	for slot = 1, 10 do
		local ch = (M.pre_pg - 1) * 10 + slot
		local f = pnum(p .. "P" .. ch)
		out("MCD_PRE_" .. slot .. "_CH", ch)
		out("MCD_PRE_" .. slot .. "_F", f)
		out("MCD_PRE_" .. slot .. "_SET", f > 0 and 1 or 0)
	end
	for h = 1, 4 do out("MCD_" .. h .. "_QUICK", M.any_on() and 1 or 0) end   -- every MCD head
end

return M
