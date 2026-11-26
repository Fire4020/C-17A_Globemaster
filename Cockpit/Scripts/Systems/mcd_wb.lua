-- MCD weight and balance (loaded by Systems/mcd_device.lua)
local M = {}

local LEMAC, MAC = 869.0, 309.5
local MAX_TOW, MAX_RAMP, MAX_LDG, MAX_ZFW, MAX_PAYLOAD = 585000, 586000, 585000, 447400, 170900
local ARM_OUTBD, ARM_INBD, ARM_ER = 1030, 935, 985             -- tank arms (estimates)
local BASIC_DEFAULT = {281300, 965}                             -- arm: estimate (~31% MAC)

M.oper = {{281300, 965}, {600, 260}, {300, 350}, {300, 600}, false, false, false}
M.oper_default = {BASIC_DEFAULT, {600, 260}, {300, 350}, {300, 600}}
M.pay = {false, false, false, false, false, false, false, false, false, false}
M.ldg_fuel = nil
M.show_ldg = false

local function pnum(name) return tonumber(get_param_handle(name):get()) or 0 end
local function mac(arm) return (arm - LEMAC) * 100 / MAC end
local function lerp(x, x1, y1, x2, y2) return y1 + (y2 - y1) * (x - x1) / (x2 - x1) end
local function curve(pts, x)                                    -- piecewise linear, clamped
	if x <= pts[1][1] then return pts[1][2] end
	for j = 2, #pts do
		if x <= pts[j][1] then return lerp(x, pts[j - 1][1], pts[j - 1][2], pts[j][1], pts[j][2]) end
	end
	return pts[#pts][2]
end
local FWD    = {{287000, 26.2}, {474000, 26.2}, {585000, 29.0}}
local AFT    = {{292000, 42.4}, {430000, 42.4}, {470000, 41.5}, {520000, 40.5}, {549000, 40.0}, {585000, 39.0}}
local ZF_FWD = {{357000, 26.2}, {390000, 26.2}, {447400, 28.4}}
local ZF_AFT = {{357000, 41.4}, {367000, 41.4}, {447400, 38.8}}

local function parse(s)
	local w, a = s:match("^(%d+)/(%d+%.?%d*)$")
	if not w then w = s:match("^(%d+)$") end
	if not w then a = s:match("^/(%d+%.?%d*)$") end
	if not w and not a then return false end
	return tonumber(w), tonumber(a)
end
local function enter(list, idx, s, wmax, default)
	if s == "DELETE" then list[idx] = default and {default[1], default[2]} or false; return "ok" end
	local w, a = parse(s)
	if w == false then return "bad" end
	local cur = list[idx]
	w = w or (cur and cur[1]); a = a or (cur and cur[2])
	if not w or not a then return "bad" end                       -- a new item needs both
	if w < 0 or w > wmax or a < 100 or a > 1800 then return "bad" end
	list[idx] = {w, a}
	return "ok"
end

function M.lsk(page, k, s)
	if page == 100 then
		if k <= 4 then return 100 + k end
		if k == 5 then M.show_ldg = not M.show_ldg; return "ok" end
		return nil
	end
	if k == 6 then return 100 end
	if page == 101 then
		if k == 12 then return 102 end
		local idx = (k <= 4) and k or ((k >= 7 and k <= 9) and k - 2 or nil)
		if not idx or s == "" then return nil end
		return enter(M.oper, idx, s, idx == 1 and 400000 or 50000, M.oper_default[idx])
	elseif page == 102 then
		if k == 12 then return 104 end
		if k == 7 and s ~= "" then
			if s == "DELETE" then M.ldg_fuel = nil; return "ok" end
			local v = s:match("^%d+$") and tonumber(s)
			if not v or v > 245226 then return "bad" end
			M.ldg_fuel = v
			return "ok"
		end
	elseif page == 103 then
		if k == 12 then return "back" end
		local idx = (k <= 5) and k or ((k >= 7 and k <= 11) and k - 1 or nil)
		if not idx or s == "" then return nil end
		return enter(M.pay, idx, s, MAX_PAYLOAD)
	elseif page == 104 then
		if k == 12 then return "back" end
	end
	return nil
end

local function sum(list, n)
	local w, m = 0, 0
	for j = 1, n do local it = list[j]; if it then w = w + it[1]; m = m + it[1] * it[2] end end
	return w, (w > 0) and m / w or 0
end

M.to_gwt, M.payload, M.stat = 0, 0, 0
M.MAX_TOW, M.MAX_LDG = MAX_TOW, MAX_LDG
M.STAT_TEXT = {"GWT OVER MAX", "ZFW OVER MAX", "PAYLOAD OVER MAX", "CG FWD OF LIMIT", "CG AFT OF LIMIT", "ZERO FUEL CG OUT"}
function M.publish(out)
	local ow, oa = sum(M.oper, 7)
	local pw, pa = sum(M.pay, 10)
	local f_out = pnum("FUEL_TANK_1_LB") + pnum("FUEL_TANK_4_LB")
	local f_in  = pnum("FUEL_TANK_2_LB") + pnum("FUEL_TANK_3_LB")
	local f_er  = pnum("FUEL_ER_2_LB") + pnum("FUEL_ER_3_LB")
	local fw = f_out + f_in + f_er
	local fa = (fw > 0) and (f_out * ARM_OUTBD + f_in * ARM_INBD + f_er * ARM_ER) / fw or ARM_INBD
	local zfw = ow + pw
	local zfa = (zfw > 0) and (ow * oa + pw * pa) / zfw or 0
	local function gross(fuel) local g = zfw + fuel; return g, (g > 0) and (zfw * zfa + fuel * fa) / g or 0 end
	local tg, ta = gross(fw)
	local lg, la = gross(M.ldg_fuel or 0)
	local show_ok = not M.show_ldg or M.ldg_fuel ~= nil
	local gw, ga = tg, ta
	if M.show_ldg then gw, ga = lg, la end
	M.to_gwt, M.payload = tg, pw

	-- items
	for j = 1, 7 do
		local it = M.oper[j]
		out("WB_O" .. j .. "_SET", it and 1 or 0); out("WB_O" .. j .. "_W", it and it[1] or 0); out("WB_O" .. j .. "_A", it and it[2] or 0)
	end
	for j = 1, 10 do
		local it = M.pay[j]
		out("WB_P" .. j .. "_SET", it and 1 or 0); out("WB_P" .. j .. "_W", it and it[1] or 0); out("WB_P" .. j .. "_A", it and it[2] or 0)
	end
	out("WB_OPER_W", ow); out("WB_OPER_A", oa)
	out("WB_PAY_W", pw); out("WB_PAY_A", pa); out("WB_PAY_SET", pw > 0 and 1 or 0)
	out("WB_F_OUT", f_out); out("WB_F_IN", f_in); out("WB_F_ER", f_er)
	out("WB_FUEL_W", fw); out("WB_FUEL_A", fa)
	out("WB_LFUEL_SET", M.ldg_fuel and 1 or 0); out("WB_LFUEL_W", M.ldg_fuel or 0); out("WB_LFUEL_A", fa)
	out("WB_ZFW", zfw); out("WB_ZFW_A", zfa); out("WB_ZF_MAC", mac(zfa))
	out("WB_LDG", M.show_ldg and 1 or 0); out("WB_GWT_OK", show_ok and 1 or 0)
	out("WB_GWT", gw); out("WB_GWT_A", ga); out("WB_MAC", mac(ga))
	out("WB_TOW", tg); out("WB_LGW", lg)
	-- limits
	local fwd, aft = curve(FWD, gw), curve(AFT, gw)
	local zf_f, zf_a = curve(ZF_FWD, zfw), curve(ZF_AFT, zfw)
	out("WB_FWD", fwd); out("WB_AFT", aft); out("WB_ZF_FWD", zf_f); out("WB_ZF_AFT", zf_a)
	local acl = math.max(0, math.min(MAX_PAYLOAD, MAX_ZFW - ow, MAX_TOW - ow - fw))
	out("WB_ACL", acl)
	out("WB_MAX_TOW", MAX_TOW); out("WB_MAX_RAMP", MAX_RAMP); out("WB_MAX_LDG", MAX_LDG)
	out("WB_MAX_ZFW", MAX_ZFW); out("WB_MAX_PAY", MAX_PAYLOAD)
	local m, zm = mac(ga), mac(zfa)
	local st = 0
	if tg > MAX_TOW or (M.ldg_fuel and lg > MAX_LDG) then st = 1
	elseif zfw > MAX_ZFW then st = 2
	elseif pw > MAX_PAYLOAD then st = 3
	elseif show_ok and m < fwd then st = 4
	elseif show_ok and m > aft then st = 5
	elseif zfw >= 357000 and (zm < zf_f or zm > zf_a) then st = 6 end
	out("WB_STAT", st)
	M.stat = st
end

return M
