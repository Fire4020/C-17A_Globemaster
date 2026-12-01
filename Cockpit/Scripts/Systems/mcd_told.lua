-- MCD TOLD entries (loaded by Systems/mcd_device.lua)
local M = {}

M.rwy_len, M.rwy_hdg, M.slope, M.rcr = 0, 0, 0, 23
M.len_man, M.hdg_man, M.slope_man = false, false, false
M.db = nil
M.sel = nil                      -- the selected slot's {icao, rwy}
M.slots, M.act = {}, nil
M.parse_sel = nil
M.wind_dir, M.wind_kt = 0, 0
M.pa, M.oat, M.gwt = nil, nil, nil
M.rating, M.antiskid, M.rev = 1, true, 4
M.eng_inop, M.spoilers, M.brakes_cap, M.wing_ai, M.ldg_full = 0, true, 0, false, false
M.drag_index, M.ff_factor, M.togw_pen = 0, 0, 0
M.eocs, M.man = false, false
function M.nonstd() return M.eng_inop > 0 or not M.spoilers or not M.antiskid or M.brakes_cap > 0 or M.eocs end

local RATING_EPR = {1.62, 1.55, 1.47, 1.35}    -- MAX INT MCT DRT
local function frac_of_epr(epr) return math.min(1, math.max(0, (epr - 1.02) / 0.60)) ^ (1 / 1.4) end

local function num(s)
	if not s or s == "" then return nil end
	if not s:match("^[+-]?%d*%.?%d+$") then return nil end
	return tonumber(s)
end
local function in_range(v, lo, hi) return v and v >= lo and v <= hi end

-- LSK k (1-6 left, 7-12 right) on page id with scratchpad text s.
function M.lsk(page, k, s)
	local del = (s == "DELETE")
	if page == 71 then
		if (k == 7 or k == 8 or k == 9) then
			if s == "" then return nil end
			if del then M.man = false; return "ok" end
			local v = num(s)
			if not in_range(v, 60, 250) then return "bad" end
			M.man = M.man or {}
			M.man[k - 6] = v
			return "ok"
		end
		if s == "" then return nil end
		local v = num(s)
		if k == 1 then
			if del then M.wind_dir, M.wind_kt = 0, 0
			else
				local d, w = s:match("^(%d+)/(%d+)$")
				d, w = tonumber(d), tonumber(w)
				if in_range(d, 0, 360) and in_range(w, 0, 99) then M.wind_dir, M.wind_kt = d % 360, w else return "bad" end
			end
		elseif k == 2 then if del then M.oat = nil elseif in_range(v, -60, 60) then M.oat = v else return "bad" end
		elseif k == 3 then if del then M.pa = nil elseif in_range(v, -2000, 15000) then M.pa = v else return "bad" end
		elseif k == 4 then if del then M.gwt = nil elseif in_range(v, 250, 600) then M.gwt = v else return "bad" end
		elseif k == 5 then if del then M.rcr = 23 elseif in_range(v, 2, 23) then M.rcr = v else return "bad" end
		elseif k == 11 then
			local i = M.act
			if not i then for j = 1, 6 do if not M.slots[j] then i = j; break end end end
			return M.slot_lsk(i or 1, s, true)
		else return nil end
		return "ok"
	elseif page == 72 then
		-- runway backup entries on the right (1R LENGTH, 3R HDG, 4R SLOPE)
		if k == 7 or k == 9 or k == 10 then
			if s == "" then return nil end
			local v = num(s)
			if k == 7 then if del then M.rwy_len, M.len_man = 0, false elseif in_range(v, 1000, 20000) then M.rwy_len, M.len_man = v, true else return "bad" end
			elseif k == 9 then if del then M.rwy_hdg, M.hdg_man = 0, false elseif in_range(v, 0, 360) then M.rwy_hdg, M.hdg_man = v % 360, true else return "bad" end
			else if del then M.slope, M.slope_man = 0, false elseif in_range(v, -5, 5) then M.slope, M.slope_man = v, true else return "bad" end end
			return "ok"
		end
		if k == 1 then M.rating = M.rating % 4 + 1
		elseif k == 2 then M.antiskid = not M.antiskid
		elseif k == 3 then M.rev = (M.rev == 4) and 2 or ((M.rev == 2) and 0 or 4)
		elseif k == 8 then M.wing_ai = not M.wing_ai
		elseif k == 5 then return 75
		elseif k == 11 then return 77
		else return nil end
		return "ok"
	elseif page == 75 then
		local v = num(s)
		if k == 1 then
			if s == "" then M.eng_inop = (M.eng_inop + 1) % 4; return nil end
			if del then M.eng_inop = 0 elseif v and v % 1 == 0 and in_range(v, 0, 3) then M.eng_inop = v else return "bad" end
		elseif k == 2 then M.spoilers = not M.spoilers; return nil
		elseif k == 3 then M.antiskid = not M.antiskid; return nil
		elseif k == 4 then
			if s == "" then return nil end
			if del then M.brakes_cap = 0 elseif v and v % 1 == 0 and in_range(v, 0, 12) then M.brakes_cap = v else return "bad" end
		elseif k == 7 then M.ldg_full = not M.ldg_full; return nil
		elseif k == 8 then M.eocs = not M.eocs; return nil
		elseif k == 6 then return 72
		else return nil end
		return "ok"
	elseif page == 77 then
		if s == "" then if k == 6 then return 72 end return nil end
		local v = num(s)
		if k == 1 then if del then M.drag_index = 0 elseif in_range(v, 0, 300) then M.drag_index = v else return "bad" end
		elseif k == 2 then if del then M.ff_factor = 0 elseif in_range(v, -10, 20) then M.ff_factor = v else return "bad" end
		elseif k == 3 then if del then M.togw_pen = 0 elseif in_range(v, 0, 50000) then M.togw_pen = v else return "bad" end
		else return nil end
		return "ok"
	elseif page == 74 then
		if k == 1 then M.ldg_full = false elseif k == 7 then M.ldg_full = true end
		return nil
	end
	return nil
end

function M.slot_lsk(i, s, force)
	if s == "" then
		if not M.slots[i] then return nil end
		if M.act == i and not force then M.act = nil else M.act = i end
	elseif s == "DELETE" then
		M.slots[i] = nil
		if M.act == i then M.act = nil end
	else
		local cur = M.slots[i] or (M.act and M.slots[M.act])
		local sel = M.parse_sel and M.parse_sel(s, M.wind_dir, cur)
		if not sel then return "bad" end
		M.slots[i], M.act = sel, i
	end
	M.sel = M.act and M.slots[M.act] or nil
	return "ok"
end

local function slot_codes(sel)
	local c = {0, 0, 0, 0, 0, 0, 0}
	if not sel then return c end
	local icao = (sel.icao .. "    "):sub(1, 4)
	for k = 1, 4 do c[k] = mcd_chr(icao:sub(k, k)) end
	local num, side = tostring(sel.rwy):match("^(%d+)([LCR]?)$")
	num = string.format("%02d", tonumber(num) or 0)
	c[5], c[6] = mcd_chr(num:sub(1, 1)), mcd_chr(num:sub(2, 2))
	c[7] = (side ~= nil and side ~= "") and mcd_chr(side) or 0
	return c
end

function M.publish(out)
	for i = 1, 6 do
		local sl = M.slots[i]
		out("TOLD_S" .. i .. "_ON", sl and 1 or 0)
		local c = slot_codes(sl)
		for k = 1, 7 do out("TOLD_S" .. i .. "_C" .. k, c[k]) end
	end
	out("TOLD_SLOT_ACT", M.act or 0)
	local ca = slot_codes(M.act and M.slots[M.act])
	for k = 1, 7 do out("TOLD_SA_C" .. k, ca[k]) end
	local db = M.db
	local len, hdg, slope
	if db then len, hdg, slope = db.len, db.hdg, db.slope                    -- the runway
	else len, hdg, slope = M.rwy_len, M.rwy_hdg, M.slope end                -- typed backup
	out("TOLD_IN_RWY_LEN", len); out("TOLD_IN_RWY_HDG", hdg); out("TOLD_IN_SLOPE", slope)
	out("TOLD_IN_RCR", M.rcr); out("TOLD_IN_WIND_DIR", M.wind_dir); out("TOLD_IN_WIND_KT", M.wind_kt)
	local pa = M.pa
	if not pa and db and db.air then pa = db.elev end
	out("TOLD_IN_PA_MAN", pa and 1 or 0);   out("TOLD_IN_PA", pa or 0)
	local man = M.len_man or M.hdg_man or M.slope_man
	out("TOLD_RWY_SRC", db and ((db.phase == 3) and 3 or 1) or (man and 2 or 0))
	out("TOLD_DB_PHASE", db and db.phase or 0)
	out("TOLD_IN_OAT_MAN", M.oat and 1 or 0); out("TOLD_IN_OAT", M.oat or 0)
	out("TOLD_IN_GWT_MAN", M.gwt and 1 or 0); out("TOLD_IN_GWT", M.gwt or 0)
	out("TOLD_IN_RATING", M.rating); out("TOLD_IN_RATING_FRAC", frac_of_epr(RATING_EPR[M.rating]))
	out("TOLD_IN_ANTISKID_OFF", M.antiskid and 0 or 1); out("TOLD_IN_REV", M.rev)
	out("TOLD_RWY_SET", len > 0 and 1 or 0)
	out("TOLD_IN_ENG_INOP", M.eng_inop); out("TOLD_IN_SPOILERS_INOP", M.spoilers and 0 or 1)
	out("TOLD_IN_BRAKES_CAPPED", M.brakes_cap); out("TOLD_IN_WING_AI", M.wing_ai and 1 or 0)
	out("TOLD_IN_DRAG_INDEX", M.drag_index); out("TOLD_IN_TOGW_PEN", M.togw_pen / 1000); out("TOLD_PEN_LB", M.togw_pen)
	out("TOLD_FF_FACTOR", M.ff_factor); out("TOLD_LDG_FULL", M.ldg_full and 1 or 0)
	out("TOLD_NONSTD", M.nonstd() and 1 or 0); out("TOLD_EOCS", M.eocs and 1 or 0)
	-- T/O DATA 1 speeds: computed, or MANUALS (typed)
	local g = function(n) return tonumber(get_param_handle(n):get()) or 0 end
	local vr, vs, vlof = g("TOLD_TO_VR"), g("TOLD_TO_VS"), g("TOLD_TO_VLOF")
	local ref_ok = g("TOLD_REFUSAL_OK") > 0.5
	local vgo = math.min(g("TOLD_TO_REFUSAL"), vr)
	local vmco = math.max(vlof, 1.2 * vs)
	local m = M.man
	local manual = m and true or false
	if manual then
		vgo, vr, vmco = m[1] or vgo, m[2] or vr, m[3] or vmco
		ref_ok = ref_ok or m[1] ~= nil
	end
	if vr > 40 and vgo > vr then vgo = vr end                      -- VGO never above VROT
	out("TOLD_MANUALS", manual and 1 or 0)
	out("TOLD_VGO", vgo); out("TOLD_VGO_OK", (ref_ok and vgo > 40) and 1 or 0)
	out("TOLD_VROT", vr); out("TOLD_VMCO", vmco)
end

return M
