-- MCD SKE pages (loaded by Systems/mcd_device.lua)
local M = {}
M.LOOP = {4, 18, 19}
M.last = 4

local function cmd(n, v)
	local ske = GetDevice and GetDevice(devices.SKE)
	if not ske then return end
	pcall(function() ske:SetCommand(device_commands["Button_" .. n], v or 1) end)
end
local function int(s)
	if not s:match("^[+-]?%d+$") then return nil end
	return tonumber(s)
end
local function slot(s)
	local v = int(s)
	if v and v >= 1 and v <= 19 and v ~= 10 then return v end
	return nil
end

function M.is_ske(page) return page == 4 or page == 18 or page == 19 end
function M.step(page, dir)
	for i, p in ipairs(M.LOOP) do
		if p == page then return M.LOOP[(i - 1 + dir) % 3 + 1] end
	end
	return page
end

function M.lsk(page, k, s)
	local del = (s == "DELETE")
	local function entry(n, v)
		if v == nil then return "bad" end
		cmd(n, v); return "ok"
	end
	if page == 4 then
		if k == 1 then cmd(11) return nil
		elseif k == 5 then cmd(16) return nil
		elseif k == 7 then cmd(12) return nil
		elseif k == 9 then cmd(18) return nil
		elseif k == 11 then cmd(20) return nil
		elseif k == 6 then return 19
		elseif k == 12 then return 18 end
		if s == "" then return nil end
		if k == 2 then return entry(13, slot(s))
		elseif k == 3 then if del then cmd(14, 0) return "ok" end return entry(14, slot(s))
		elseif k == 4 then return entry(15, slot(s))
		elseif k == 8 then
			local v = int(s); if v and math.abs(v) <= 9999 then return entry(17, v) end return "bad"
		elseif k == 10 then
			local v = int(s); if v and v >= 200 and v <= 9900 then return entry(19, v) end return "bad"
		end
	elseif page == 18 then
		if k == 1 then cmd(21) return nil
		elseif k == 7 then cmd(23) return nil
		elseif k == 6 then return 4
		elseif k == 12 then return 19 end
		if k == 2 and s ~= "" then return entry(22, slot(s)) end
	elseif page == 19 then
		if k == 4 then cmd(26) return nil
		elseif k == 5 then cmd(27) return nil
		elseif k == 10 then cmd(28) return nil
		elseif k == 11 then cmd(29) return nil
		elseif k == 6 then return 4
		elseif k == 12 then return 18 end
		if s == "" then return nil end
		if k == 1 then
			if del then cmd(24, 0) return "ok" end
			local v = int(s); if v and v >= 0 and v <= 58000 then return entry(24, v) end return "bad"
		elseif k == 2 then
			if del then cmd(25, 0) return "ok" end
			local side, n = s:match("^([LR])(%d+)$")
			local v = n and tonumber(n) * ((side == "L") and -1 or 1) or int(s)
			if v and math.abs(v) <= 20000 then return entry(25, v) end return "bad"
		end
	end
	return nil
end

-- what the pages need beyond the SKE's own SKE_* values
function M.publish(out)
	local function g(n) return tonumber(get_param_handle(n):get()) or 0 end
	out("SKE_XTRK_ABS", math.abs(g("SKE_XTRK")))
	out("SKE_ACT_XTRK_ABS", math.abs(g("SKE_ACT_XTRK")))
end

return M
