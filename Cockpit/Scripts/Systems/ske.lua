dofile(LockOn_Options.script_path .. "command_defs.lua")

local dev = GetSelf()
local DT  = 0.1
make_default_activity(DT)

local CMD = {}
for n = 1, 30 do
	local c = device_commands["Button_" .. n]
	CMD[c] = n
	dev:listen_command(c)
end

local P = {}
local function out(name, v)
	P[name] = P[name] or get_param_handle(name)
	P[name]:set(v)
end
local function pget(name)
	P[name] = P[name] or get_param_handle(name)
	return tonumber(P[name]:get()) or 0
end

local FT      = 3.28084
local SLOTS   = {3, 4, 5, 6, 7, 8, 9, 11, 12, 13, 14, 15, 16, 17, 18, 19}
local MAX_RNG = 58000            -- ft
local FCI_T   = 11.0             -- s
local WARMUP  = 60.0             -- s
local RING_U, RING_FT = 0.17, 4000
                                     -- ft per ring until the MFC's ring interval selector is read
local SKE_SIDES = {{pfx = "SKE_T"}, {pfx = "SKER_T"}}   -- pilot / copilot PPI SKE symbols

local S = {power = 0, freq = 1, own = nil, ld = nil, ld_auto = true, mastr = nil, mastr_auto = true,
           elem = false, altdiff = 0, vert = 0, proxw = 1000, proxt = true, slots_all = true,
           en = {}, form = 0, ltrk = 0, xtrk = 0}
for s = 1, 19 do S.en[s] = true end
local warm, prep, prep_t, e_t = 0, 0, 0, 0
local spc_t = {0, 0, 0, 0}
local silence = false
local master_missing, clock = 0, 0

-- the flight model's file
local DIR
do
	local ok, w = pcall(function() return lfs and lfs.writedir() end)
	if ok and w then
		local parent = w:gsub("[/\\]+$", ""):match("^(.*[/\\])[^/\\]+$")
		if parent then DIR = parent .. "DCS_C17/" end
	end
	if not DIR and os and os.getenv and os.getenv("USERPROFILE") then
		DIR = os.getenv("USERPROFILE") .. "/Saved Games/DCS_C17/"
	end
end
local data = {seq = -1, t = 0, own = nil, units = {}, nodata = true, age = 99}
local gs_prev = nil
local function split(line)
	local f = {}
	for v in (line .. "\t"):gmatch("([^\t]*)\t") do f[#f + 1] = v end
	return f
end
local function read_file()
	if not (DIR and io and io.open) then return end
	local fh = io.open(DIR .. "ske.txt", "rb")
	if not fh then return end
	local text = fh:read("*a"); fh:close()
	if not text or text == "" then return end
	local own, units, seq, t, noexp = nil, {}, nil, nil, false
	for line in text:gmatch("[^\n]+") do
		local f = split(line:gsub("\r", ""))
		if f[1] == "T" then seq, t = tonumber(f[2]), tonumber(f[3])
		elseif f[1] == "X" then noexp = true
		elseif f[1] == "S" then
			own = {id = tonumber(f[2]), x = tonumber(f[3]), y = tonumber(f[4]), z = tonumber(f[5]),
			       hdg = tonumber(f[6]), group = f[7] or "", unit = f[8] or ""}
		elseif f[1] == "U" then
			units[#units + 1] = {id = tonumber(f[2]), type = f[3], x = tonumber(f[4]), y = tonumber(f[5]),
			                     z = tonumber(f[6]), hdg = tonumber(f[7]), group = f[8] or "", unit = f[9] or ""}
		end
	end
	if not seq or seq == data.seq then return end
	data.age = 0
	if noexp or not own then data.seq, data.nodata = seq, true; return end
	-- own ground speed from the last sample
	if gs_prev and t and t > gs_prev.t + 0.2 then
		local d = math.sqrt((own.x - gs_prev.x) ^ 2 + (own.z - gs_prev.z) ^ 2)
		data.gs = d / (t - gs_prev.t) * 1.943844
	end
	if t then gs_prev = {x = own.x, z = own.z, t = t} end
	data.seq, data.t, data.own, data.units, data.nodata = seq, t or 0, own, units, false
end

-- slots
local slot_of = {}
local own_set = nil
local function assign_slots()
	local own = data.own
	if not own then return end
	local all = {{id = own.id, group = own.group, unit = own.unit, own = true}}
	for _i, u in ipairs(data.units) do all[#all + 1] = u end
	table.sort(all, function(a, b)
		if a.group ~= b.group then return a.group < b.group end
		if a.unit ~= b.unit then return a.unit < b.unit end
		return a.id < b.id
	end)
	local first = (S.own_slot == nil)
	if first or own_set ~= S.own then
		own_set = S.own
		local own_auto
		for i, u in ipairs(all) do if u.own then own_auto = SLOTS[i] end end
		S.own_slot = S.own or own_auto
		slot_of = {}
		local k = 1
		for _i, u in ipairs(all) do
			if u.own then slot_of[u.id] = S.own_slot
			else
				while SLOTS[k] == S.own_slot do k = k + 1 end
				slot_of[u.id] = SLOTS[k]; k = k + 1
			end
		end
	else                                                  -- newcomers: the free slots in order
		local used = {[S.own_slot] = true}
		for _id, sl in pairs(slot_of) do used[sl] = true end
		for _i, u in ipairs(all) do
			if not u.own and not slot_of[u.id] then
				for _j, sl in ipairs(SLOTS) do
					if not used[sl] then slot_of[u.id] = sl; used[sl] = true; break end
				end
			end
		end
	end
	if first then
		if S.ld_auto then
			S.ld = nil
			for _i, u in ipairs(all) do
				if u.group == own.group then
					if not u.own then S.ld = slot_of[u.id] end
					break
				end
			end
		end
		if S.mastr_auto then S.mastr = slot_of[all[1].id] end
	end
end

-- commands
local function role()
	if not S.ld then return 1 end
	return S.elem and 2 or 3
end
local function xmit_sel() return S.power == 2 and pget("EMCON_SKE") < 0.5 end
local function can_xmit() return xmit_sel() and warm >= WARMUP and role() <= 2 end
local function valid_slot(v) return v and v >= 1 and v <= 19 and v ~= 10 end

-- link to other players' C-17s
local LINK = {peers = {}, rx_seq = nil, t = 0, tx_seq = 0, tx_last = nil, tx_t = 99, tone = 0, own_key = {0, 0, 0}, rec_key = {0, 0, 0}}
local function bit(v, k) return math.floor(v / 2 ^ (k - 1)) % 2 == 1 end
local function link_read()
	if not (DIR and io and io.open) then return end
	local fh = io.open(DIR .. "ske_rx.txt", "rb")
	if not fh then LINK.peers, LINK.rx_seq = {}, nil; return end
	local text = fh:read("*a") or ""; fh:close()
	local seq = text:match("^(%d+)")
	if not seq or seq == LINK.rx_seq then return end
	LINK.rx_seq = seq
	local peers = {}
	for line in text:gmatch("[^\n]+") do
		local unit, nums = (line:gsub("\r", "")):match("^([^\t]+)\t([%d,]+)$")
		if unit then
			local f = {}
			for v in nums:gmatch("%d+") do f[#f + 1] = tonumber(v) end
			if #f >= 7 then
				peers[unit] = {freq = f[1], slot = f[2], xmit = f[3], prep = f[4], e = f[5], spc = f[6], role = f[7]}
			end
		end
	end
	LINK.peers = peers
end
local function link_write(xmit)
	if not (DIR and io and io.open) or not data.own or (data.own.unit or "") == "" then return end
	local spc = 0
	for k = 1, 4 do if spc_t[k] > 0 then spc = spc + 2 ^ (k - 1) end end
	local p = string.format("%d,%d,%d,%d,%d,%d,%d", S.freq, S.own_slot or 0, xmit and 1 or 0,
		(xmit and (prep_t > 0 or e_t > 0)) and prep or 0, (xmit and e_t > 0) and 1 or 0, xmit and spc or 0, role())
	LINK.tx_t = LINK.tx_t + DT
	if (p ~= LINK.tx_last and LINK.tx_t >= 0.3) or LINK.tx_t >= 5 then
		LINK.tx_last, LINK.tx_t, LINK.tx_seq = p, 0, LINK.tx_seq + 1
		local fh = io.open(DIR .. "ske_tx.txt", "wb")
		if fh then fh:write(LINK.tx_seq .. "\t" .. (tostring(data.own.unit):gsub("[\t\r\n]", " ")) .. "\t" .. p .. "\n"); fh:close() end
	end
end
local function link_slots()
	for _i, u in ipairs(data.units) do
		local p = LINK.peers[u.unit]
		if p and p.slot ~= slot_of[u.id] and valid_slot(p.slot) and p.slot ~= S.own_slot then
			for id2, sl in pairs(slot_of) do
				if sl == p.slot and id2 ~= u.id then slot_of[id2] = slot_of[u.id] end
			end
			slot_of[u.id] = p.slot
		end
	end
end
local function link_tone(old, prep_, e_, spc_)
	local new = (prep_ > 0 and prep_ ~= old[1]) or (e_ > old[2])
	for k = 1, 4 do if bit(spc_, k) and not bit(old[3], k) then new = true end end
	old[1], old[2], old[3] = prep_, e_, spc_
	if new then LINK.tone = LINK.tone + 1 end
end

function SetCommand(command, value)
	local n = CMD[command]
	if not n then return end
	local v = math.floor((value or 0) + 0.5)
	if n <= 7 then
		if value <= 0 or not can_xmit() then return end
		if n == 4 then                                   -- E: only while a prep is transmitted
			if (prep > 0 and prep_t > 0) or spc_t[2] > 0 then e_t = FCI_T; prep_t = 0 end
		else
			prep, prep_t, e_t = n, FCI_T, 0
		end
	elseif n == 11 then
		local was = S.power
		S.power = (S.power + 1) % 3
		if was == 0 and S.power > 0 then warm = 0 end
	elseif n == 12 then S.freq = S.freq % 4 + 1
	elseif n == 13 then if valid_slot(v) then S.own = v end
	elseif n == 14 then
		if v == 0 then S.ld, S.ld_auto = nil, false elseif valid_slot(v) then S.ld, S.ld_auto = v, false end
	elseif n == 15 then if valid_slot(v) then S.mastr, S.mastr_auto = v, false end
	elseif n == 16 then S.elem = not S.elem
	elseif n == 17 then S.altdiff = v
	elseif n == 18 then S.vert = 1 - S.vert
	elseif n == 19 then S.proxw = v
	elseif n == 20 then S.proxt = not S.proxt
	elseif n == 21 then S.slots_all = not S.slots_all
	elseif n == 22 then if valid_slot(v) then S.en[v] = not S.en[v] end
	elseif n == 23 then S.form = 1 - S.form
	elseif n == 24 then S.ltrk = math.max(0, v)
	elseif n == 25 then S.xtrk = v
	elseif n >= 26 and n <= 29 then
		if can_xmit() then spc_t[n - 25] = (spc_t[n - 25] > 0) and 0 or FCI_T end
	elseif n == 30 then silence = true
	end
end

-- geometry
local function rel(a, b, hdg)
	local dn, de, du = (b.x - a.x) * FT, (b.z - a.z) * FT, (b.y - a.y) * FT
	local c, s = math.cos(hdg), math.sin(hdg)
	return dn * c + de * s, -dn * s + de * c, du
end
local function clampd(v) return math.max(-2.4, math.min(2.4, v)) end

local prev_rng = {}
function update()
	local powered = pget("BUS_AV_DC_2") > 0.5
	local on = powered and S.power > 0
	if not powered then warm = 0 end
	if on then warm = math.min(WARMUP, warm + DT) end
	local testing = on and warm < WARMUP
	data.age = data.age + DT
	read_file()
	local live = on and not testing and xmit_sel() and not data.nodata and data.age < 5 and data.own ~= nil
	LINK.t = LINK.t + DT
	if LINK.t >= 0.5 then LINK.t = 0; link_read() end
	if live then assign_slots(); link_slots() end

	-- FCI timers
	prep_t, e_t = math.max(0, prep_t - DT), math.max(0, e_t - DT)
	for k = 1, 4 do spc_t[k] = math.max(0, spc_t[k] - DT) end
	if not on then prep_t, e_t = 0, 0; for k = 1, 4 do spc_t[k] = 0 end end

	-- targets
	local own = data.own
	local ref = pget("MFCP_1_SKEREF") - 1
	local rx = {}
	local nrx, tgt_i = 0, 0
	local lead, lead_u, strobes, prox_any = nil, nil, {}, false
	local A = 0.86
	local ref_y = ref * 0.45 * A
	for n, sd in ipairs(SKE_SIDES) do
		sd.iv = pget("MFCP_" .. n .. "_INTVL"); if sd.iv < 500 then sd.iv = RING_FT end
		sd.ref_y = (pget("MFCP_" .. n .. "_SKEREF") - 1) * 0.45 * A
	end
	if live then
		local tlist = {}
		for _i, u in ipairs(data.units) do
			local f, r, up = rel(own, u, own.hdg)
			local slant = math.sqrt(f * f + r * r + up * up)
			-- a player's C-17: only while it transmits on our frequency
			local p = LINK.peers[u.unit]
			if slant <= MAX_RNG and (not p or (p.xmit == 1 and p.freq == S.freq)) then
				local s = slot_of[u.id]
				if s then
					rx[s] = true; nrx = nrx + 1
					tlist[#tlist + 1] = {u = u, s = s, f = f, r = r, up = up, rng = slant}
				end
			end
		end
		table.sort(tlist, function(a, b) return a.s < b.s end)
		for _i, t in ipairs(tlist) do
			local enabled = S.slots_all or S.en[t.s]
			local is_lead = (t.s == S.ld)
			if is_lead then lead, lead_u = t, t.u end
			-- PPI symbol: at slant range along the relative bearing
			local b = math.atan2(t.r, t.f)
			if (enabled or is_lead) and tgt_i < 17 then
				tgt_i = tgt_i + 1
				for _k, sd in ipairs(SKE_SIDES) do
					local k = RING_U / sd.iv
					local x, y = math.sin(b) * t.rng * k, math.cos(b) * t.rng * k
					local onscreen = math.abs(x) < 0.98 and (sd.ref_y + y) > -0.92 and (sd.ref_y + y) < 0.92
					local p = sd.pfx .. tgt_i .. "_"
					out(p .. "X", x); out(p .. "Y", y)
					out(p .. "SYM", onscreen and (is_lead and 2 or 1) or 0)
					out(p .. "MST", (t.s == S.mastr) and 1 or 0)
				end
			end
			-- proximity (para 1-1518)
			local closing = prev_rng[t.u.id] and (prev_rng[t.u.id] - t.rng) / 1.5 or 0
			prev_rng[t.u.id] = t.rng
			local intrude = t.rng < S.proxw
			if intrude and not enabled then
				intrude = t.rng < 1000 or (closing > 0 and t.rng / closing < 20)
			end
			if intrude then
				prox_any = true
				if enabled and #strobes < 5 then strobes[#strobes + 1] = -b end
			end
		end
	end
	for i = tgt_i + 1, 17 do out("SKE_T" .. i .. "_SYM", 0); out("SKER_T" .. i .. "_SYM", 0) end
	clock = clock + DT
	local blink = math.floor(clock * 4) % 2                -- strobing
	for k = 1, 5 do
		out("SKE_ST" .. k .. "_ROT", strobes[k] or 0)
		out("SKE_ST" .. k .. "_ON", (strobes[k] and blink == 1) and 1 or 0)
	end
	out("SKE_REF_POS", ref)
	local wow = pget("WOW") > 0.5
	local aural = prox_any and (not wow or S.proxt)
	if not aural then silence = false end
	out("SKE_PROX_AURAL", (aural and not silence) and 1 or 0)

	local rp, re, rs = 0, 0, 0
	if live and lead_u then
		local p = LINK.peers[lead_u.unit]
		if p then rp, re, rs = p.prep, p.e, p.spc end
	end
	link_tone(LINK.rec_key, rp, re, rs)
	do
		local spc = 0
		for k = 1, 4 do if spc_t[k] > 0 then spc = spc + 2 ^ (k - 1) end end
		link_tone(LINK.own_key, (prep_t > 0) and prep or 0, (e_t > 0) and 1 or 0, spc)
	end
	out("SKE_REC_PREP", rp); out("SKE_REC_E", re); out("SKE_FCI_TONE", LINK.tone)

	-- lead guidance
	local r_ = role()
	local lead_ok = live and lead ~= nil and r_ >= 2
	out("SKE_LEAD_OK", lead_ok and 1 or 0)
	local guide = false
	if lead_ok then
		local lf, lr, lu = rel(lead_u, own, lead_u.hdg)      -- us relative to lead, in lead's frame
		local act_ltrk, act_xtrk, act_alt = -lf, lr, lu
		out("SKE_ACT_LTRK", act_ltrk); out("SKE_ACT_XTRK", act_xtrk); out("SKE_ACT_ALT", act_alt)
		out("SKE_LEAD_RNG", lead.rng); out("SKE_LEAD_BRG", (math.deg(math.atan2(lead.r, lead.f)) + 360) % 360)
		local in_range = lead.rng < 4 * 6076
		local have_ltrk = S.ltrk > 0
		out("SKE_DEV_L", clampd((act_ltrk - S.ltrk) / 500)); out("SKE_DEV_L_OK", (have_ltrk and in_range) and 1 or 0)
		local xres = (S.ltrk > 12000) and 2 or 1
		out("SKE_XRES", xres)
		out("SKE_DEV_X", clampd((S.xtrk - act_xtrk) / (500 * xres))); out("SKE_DEV_X_OK", (have_ltrk and in_range) and 1 or 0)
		out("SKE_DEV_V", clampd((S.altdiff - act_alt) / ((S.vert == 1) and 2500 or 100)))
		out("SKE_DEV_V_OK", (in_range and e_t <= 0) and 1 or 0)
		guide = have_ltrk
	else
		out("SKE_DEV_L_OK", 0); out("SKE_DEV_X_OK", 0); out("SKE_DEV_V_OK", 0)
	end
	out("SKE_GUIDE", (guide and on) and 1 or 0)

	-- master status
	local own_master = (S.mastr ~= nil and S.mastr == S.own_slot)
	if live and not own_master and S.mastr and not rx[S.mastr] then master_missing = master_missing + DT
	else master_missing = 0 end
	local mst = 0
	if live and own_master then mst = 1 elseif master_missing > 180 then mst = 2 end
	out("SKE_MST", mst)
	local msg = 0
	if on and not testing and xmit_sel() and (data.nodata or data.age >= 5) then msg = 2
	elseif master_missing > 120 then msg = 1 end
	out("SKE_MSG", msg)

	-- PPI warning (one at a time)
	local warn = 0
	if not on or (xmit_sel() and not testing and (data.nodata or data.age >= 5)) then warn = 1
	elseif testing then warn = 2
	elseif spc_t[1] > 0 or bit(rs, 1) then warn = 3
	elseif spc_t[3] > 0 or spc_t[4] > 0 or bit(rs, 3) or bit(rs, 4) then warn = 4
	elseif spc_t[2] > 0 or bit(rs, 2) then warn = 5 end
	out("SKE_WARN", warn)

	-- state for the MCD / CNC
	out("SKE_POWER", S.power); out("SKE_ON", on and 1 or 0); out("SKE_TEST", testing and 1 or 0)
	out("SKE_DATA", live and 1 or 0)
	out("SKE_FREQ", S.freq); out("SKE_OWN", S.own_slot or S.own or 0); out("SKE_LD", S.ld or 0)
	out("SKE_MASTR", S.mastr or 0); out("SKE_ELEM", S.elem and 1 or 0); out("SKE_ROLE", r_)
	out("SKE_ALTDIFF", S.altdiff); out("SKE_VERT", S.vert); out("SKE_PROXW", S.proxw)
	out("SKE_PROXT", S.proxt and 1 or 0); out("SKE_SLOTS_ALL", S.slots_all and 1 or 0)
	for s = 1, 19 do
		out("SKE_EN_" .. s, (S.slots_all or S.en[s]) and 1 or 0)
		out("SKE_RX_" .. s, rx[s] and 1 or 0)
	end
	out("SKE_NRX", nrx); out("SKE_FORM", S.form)
	out("SKE_LTRK", S.ltrk); out("SKE_XTRK", S.xtrk)
	for k = 1, 4 do out("SKE_SPC_" .. k, spc_t[k] > 0 and 1 or 0) end
	out("SKE_XMIT_PREP", (prep_t > 0 or e_t > 0) and prep or 0)
	out("SKE_XMIT_E", e_t > 0 and 1 or 0)
	out("SKE_XMIT", (prep_t > 0 or e_t > 0) and 1 or 0)
	out("SKE_GS", data.gs or 0)
	link_write(on and not testing and xmit_sel())
end

function post_initialize()
	local birth = LockOn_Options.init_conditions and LockOn_Options.init_conditions.birth_place
	if birth == "GROUND_HOT" or birth == "AIR_HOT" then S.power, warm = 1, WARMUP end
	update()
end

need_to_be_closed = false
