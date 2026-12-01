-- Traffic Collision Avoidance System (TCAS), TO 1C-17A-1 paras 1-1184
local dev = GetSelf()
local DT = 0.1
make_default_activity(DT)

local MAXT    = 8
local RING_U  = 0.17
local NM, FT  = 1852, 3.28084
local atan2   = math.atan2 or math.atan

local P = {}
local function out(name, v)
	P[name] = P[name] or get_param_handle(name)
	P[name]:set(v)
end
local function pnum(name)
	P[name] = P[name] or get_param_handle(name)
	return tonumber(P[name]:get()) or 0
end
local function sensor(fn)
	local B = get_base_data and get_base_data()
	if not B or not B[fn] then return nil end
	local ok, a, b, c = pcall(B[fn])
	if not ok or a == nil then ok, a, b, c = pcall(B[fn], B) end
	if ok then return a, b, c end
	return nil
end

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
local data = {seq = -1, own = nil, tgts = {}, noexp = false, age = 99}
local function split(line)
	local f = {}
	for v in (line .. "\t"):gmatch("([^\t]*)\t") do f[#f + 1] = v end
	return f
end
local function read_file()
	if not (DIR and io and io.open) then return end
	local fh = io.open(DIR .. "tcas.txt", "rb")
	if not fh then return end
	local text = fh:read("*a"); fh:close()
	if not text or text == "" then return end
	local own, tgts, seq, noexp = nil, {}, nil, false
	for line in text:gmatch("[^\n]+") do
		local f = split(line:gsub("\r", ""))
		if f[1] == "T" then seq = tonumber(f[2])
		elseif f[1] == "X" then noexp = true
		elseif f[1] == "S" then
			own = {x = tonumber(f[2]), y = tonumber(f[3]), z = tonumber(f[4]), hdg = tonumber(f[5]),
			       vx = tonumber(f[6]) or 0, vy = tonumber(f[7]) or 0, vz = tonumber(f[8]) or 0}
		elseif f[1] == "A" then
			local t = {id = tonumber(f[2]), x = tonumber(f[3]), y = tonumber(f[4]), z = tonumber(f[5]),
			           vx = tonumber(f[6]) or 0, vy = tonumber(f[7]) or 0, vz = tonumber(f[8]) or 0,
			           agl = tonumber(f[9]) or -1}
			if t.id and t.x and t.y and t.z then tgts[#tgts + 1] = t end
		end
	end
	if not seq or seq == data.seq then return end
	data.seq, data.age, data.noexp = seq, 0, noexp or not own
	if own and own.x then data.own, data.tgts = own, tgts end
end

-- TA thresholds (TCAS II)
local SL = {
	{agl = 1000,  tau = 20, dmod = 0.30, zthr = 850},
	{agl = 2350,  tau = 25, dmod = 0.33, zthr = 850,  ra = {15, 0.20, 600}},
	{msl = 5000,  tau = 30, dmod = 0.48, zthr = 850,  ra = {20, 0.35, 600}},
	{msl = 10000, tau = 40, dmod = 0.75, zthr = 850,  ra = {25, 0.55, 600}},
	{msl = 20000, tau = 45, dmod = 1.00, zthr = 850,  ra = {30, 0.80, 600}},
	{msl = 42000, tau = 48, dmod = 1.30, zthr = 850,  ra = {35, 1.10, 700}},
	{msl = 1e9,   tau = 48, dmod = 1.30, zthr = 1200, ra = {35, 1.10, 800}},
}
local function thresholds(agl, msl)
	for _i, s in ipairs(SL) do
		if s.agl and agl < s.agl then return s end
		if s.msl and agl >= 2350 and msl < s.msl then return s end
	end
	return SL[#SL]
end

-- state
local ta_until = {}                  -- id -> time the TA is kept until
local ta_called = {}                 -- id -> true once called out
local aural, last_aural_t = 0, -99
local ra_until, ra_sense = {}, {}
local ra_now, ra_call, ra_call_id = 0, 0, 0
local ra_txt = 0
local ra_kind, ra_t0 = {}, {}
local ra_key = 0
local function alim(msl)             -- ft (TCAS II ALIM by altitude)
	if msl < 5000 then return 300 elseif msl < 10000 then return 350 elseif msl < 20000 then return 400 end
	return 600
end
local low_ta = false
local ZONE = {[0] = {-2700, 2700}, [1] = {-2700, 8700}, [2] = {-8700, 2700}}
local clock = 0
local file_t = 0
local life_t = 0
local START_HOLD = 10

local TEST_S = 8
local TEST_LIST = {
	{cls = 4, rng = 2.0 * NM, brg = math.rad(90),  dh = 200,   vs = -600, fl = 0},
	{cls = 3, rng = 2.0 * NM, brg = math.rad(270), dh = -200,  vs = 600,  fl = 0},
	{cls = 2, rng = 3.6 * NM, brg = math.rad(30),  dh = -1000, vs = 0,    fl = 0},
	{cls = 1, rng = 3.6 * NM, brg = math.rad(330), dh = 1000,  vs = -600, fl = 0},
}
local test_seen, test_t = nil, 0
local write_targets
local function clear_targets()
	for i = 1, MAXT do
		out("TCAS_T" .. i .. "_CLS", 0)
		for _k, s in ipairs({"", "R"}) do
			out("TCAS" .. s .. "_T" .. i .. "_X", 0); out("TCAS" .. s .. "_T" .. i .. "_Y", 0); out("TCAS" .. s .. "_T" .. i .. "_ON", 0)
			out("NDT" .. s .. "_T" .. i .. "_ON", 0)
		end
	end
	out("TCAS_TA", 0)
end

local function intervals()
	for n, s in ipairs({"", "R"}) do
		local iv = pnum("MFCP_" .. n .. "_INTVL")
		if iv < 500 then iv = 4000 end
		out("TCAS" .. s .. "_INTVL", iv)
		for k = 1, 4 do out("TCAS" .. s .. "_RL" .. k, k * iv / 1000) end
		out("TCAS" .. s .. "_REF", pnum("MFCP_" .. n .. "_SKEREF") - 1)
		local bcn = pnum("MFCP_" .. n .. "_BCN")
		out("NDT" .. s .. "_MODE", (bcn == 1 or bcn == 3) and pnum("TCAS_MODE") or 0)
	end
end

function post_initialize()
	out("TCAS_MODE", 0); out("TCAS_AURAL", 0); out("TCAS_VV", 0); out("TCAS_VV_OK", 0)
	clear_targets()
	intervals()
end

function update()
	clock = clock + DT
	life_t = life_t + DT
	data.age = data.age + DT
	intervals()
	local vs_fpm = (sensor("getVerticalVelocity") or 0) * 196.8504
	out("TCAS_VV", vs_fpm); out("TCAS_VV_OK", 1)
	local v = math.min(4000, math.abs(vs_fpm))
	local y = (v <= 1000) and v / 1000 * 0.16 or ((v <= 2000) and 0.16 + (v - 1000) / 1000 * 0.10 or 0.26 + (v - 2000) / 2000 * 0.10)
	out("TCAS_VV_Y", (vs_fpm < 0) and -y or y)

	local powered = pnum("BUS_AV_AC_2") > 0.5
	if not powered or life_t < START_HOLD then out("TCAS_MODE", 0); clear_targets(); test_t = 0; return end
	do
		local req = pnum("TCAS_TEST")
		if test_seen and req ~= test_seen then test_t = TEST_S end
		test_seen = req
	end
	if test_t > 0 then
		test_t = test_t - DT
		ra_now = 0; ra_txt = 0; ra_key = 0; out("TCAS_RA_ZONE", 0)
		out("TCAS_MODE", 5); out("TCAS_RA", 0); out("TCAS_RA_ON", 0); out("TCAS_RA_TXT", 0)
		for _i, t in ipairs(TEST_LIST) do t.fl = math.floor((pnum("TCAS_FL") * 100 + t.dh) / 100 + 0.5) end
		write_targets(TEST_LIST)
		out("TCAS_TA", 0)
		if test_t <= 0 then clear_targets() end
		return
	end
	if pnum("WOW") > 0.5 or pnum("CNC_IFF_STB") > 0.5 or pnum("IFF_C_OUT") > 0.5 or pnum("IFF_S_OUT") > 0.5
	   or pnum("EMCON_TCAS") > 0.5 then
		out("TCAS_MODE", 1); clear_targets(); ta_until = {}; ta_called = {}; ra_until = {}; ra_sense = {}
		ra_now = 0; ra_txt = 0; ra_key = 0; ra_kind = {}; ra_t0 = {}
		out("TCAS_RA", 0); out("TCAS_RA_ON", 0); out("TCAS_RA_TXT", 0); out("TCAS_RA_ZONE", 0); return
	end
	file_t = file_t + DT
	if file_t >= 0.5 then file_t = 0; read_file() end
	if data.noexp or not data.own or data.age > 4 then
		out("TCAS_MODE", (life_t < START_HOLD + 4 and not data.noexp) and 1 or 3); clear_targets(); return
	end
	local agl_now = pnum("RADAR_ALT_FT")
	if agl_now < 900 then low_ta = true elseif agl_now > 1100 then low_ta = false end
	local sel = pnum("TCAS_SEL"); if sel < 0.5 then sel = 1 end
	local ra_mode = (sel < 1.5) and not low_ta
	out("TCAS_MODE", ra_mode and 4 or 2)
	local zone = ZONE[math.floor(pnum("TCAS_ZONE") + 0.5)] or ZONE[0]
	local alt_act = pnum("TCAS_ALT_ACT") > 0.5
	out("TCAS_ALT_ACT", alt_act and 1 or 0)

	local a = data.age
	local o = data.own
	local ox, oy, oz = o.x + o.vx * a, o.y + o.vy * a, o.z + o.vz * a
	local hdg = sensor("getHeading")
	hdg = hdg and (2 * math.pi - hdg) % (2 * math.pi) or (o.hdg or 0)
	local agl = pnum("RADAR_ALT_FT")
	local msl = oy * FT
	local th = thresholds(agl, msl)
	local dmod = th.dmod * NM
	out("TCAS_FL", math.floor(msl / 100 + 0.5))
	local best_ra, best_rng, best_kind = 0, math.huge, nil

	local ground_msl = oy - agl / FT
	local list = {}
	for _i, t in ipairs(data.tgts) do
		local t_agl = ((t.agl and t.agl >= 0) and t.agl or (t.y - ground_msl)) * FT
		local on_ground = t_agl < 50 or (agl < 1700 and t_agl < 380)
		if on_ground then ta_until[t.id] = nil; ta_called[t.id] = nil end
		local dx, dy, dz = t.x + t.vx * a - ox, t.y + t.vy * a - oy, t.z + t.vz * a - oz
		local rh = math.sqrt(dx * dx + dz * dz)
		local rng = math.sqrt(rh * rh + dy * dy)
		if not on_ground and rng > 1 and rng < 40 * NM then
			local rvx, rvy, rvz = t.vx - o.vx, t.vy - o.vy, t.vz - o.vz
			local rdot = (dx * rvx + dy * rvy + dz * rvz) / rng      -- m/s, < 0 closing
			local dh = dy * FT                                     -- ft, + above us
			local dhdot = rvy * FT                                  -- ft/s
			local range_ok = rng <= dmod or (rdot < 0 and (dmod * dmod - rng * rng) / (rng * rdot) <= th.tau)
			local alt_ok = math.abs(dh) <= th.zthr or (dh * dhdot < 0 and -dh / dhdot <= th.tau)
			local now_ta = range_ok and alt_ok and rng <= 6 * NM
			if now_ta then ta_until[t.id] = clock + 4 end
			local is_ta = (ta_until[t.id] or 0) > clock
			-- RA (TA/RA mode): the same tests with the RA thresholds
			if ra_mode and th.ra then
				local rt, rdm, rz = th.ra[1], th.ra[2] * NM, th.ra[3]
				local r_ok = rng <= rdm or (rdot < 0 and (rdm * rdm - rng * rng) / (rng * rdot) <= rt)
				local a_ok = math.abs(dh) <= rz or (dh * dhdot < 0 and -dh / dhdot <= rt)
				if r_ok and a_ok and rng <= 6 * NM then
					local tc = (rdot < 0) and math.min(rt, -rng / rdot) or 0
					local miss = dh + dhdot * tc
					if not ra_sense[t.id] then
						ra_sense[t.id] = (miss > 0) and -1 or 1          -- above us -> descend, else climb
						ra_kind[t.id] = (math.abs(miss) >= alim(msl)) and "P" or "C"
						ra_t0[t.id] = clock
					end
					local sense, k = ra_sense[t.id], ra_kind[t.id]
					local ok_side = (miss * sense < 0)                       -- it ends up on the side wanted
					if k == "P" and (not ok_side or math.abs(miss) < alim(msl)) then ra_kind[t.id] = "C"
					elseif k == "C" and clock - (ra_t0[t.id] or clock) >= 6 and ok_side
					       and math.abs(miss) >= alim(msl) + 200 then ra_kind[t.id] = "A" end
					ra_until[t.id] = clock + 4
				end
			else
				ra_until[t.id] = nil
			end
			local is_ra = (ra_until[t.id] or 0) > clock
			if not is_ra then ra_sense[t.id] = nil; ra_kind[t.id] = nil; ra_t0[t.id] = nil
			elseif rng < best_rng then best_rng, best_ra, best_kind = rng, ra_sense[t.id], ra_kind[t.id] end
			local cls
			if is_ra then cls = 4
			elseif is_ta then cls = 3
			elseif rng <= 6 * NM and math.abs(dh) <= 1200 then cls = 2
			else cls = 1 end
			local in_cone = rh < math.abs(dy) * math.tan(math.rad(10))
			if not in_cone and (cls >= 3 or (dh >= zone[1] and dh <= zone[2])) then
				local brg = atan2(dz, dx) - hdg
				list[#list + 1] = {id = t.id, cls = cls, rng = rng, brg = brg, dh = dh, vs = t.vy * FT * 60,
				                   fl = math.floor((t.y + t.vy * a) * FT / 100 + 0.5)}
			end
			if is_ta and not ta_called[t.id] then
				ta_called[t.id] = true
				local inhibit = (vs_fpm < 0 and agl < 400) or (vs_fpm >= 0 and agl < 600)
				if not inhibit and clock - last_aural_t > 5 then aural = aural + 1; last_aural_t = clock end
			elseif not is_ta then
				ta_called[t.id] = nil
			end
		end
	end
	out("TCAS_AURAL", aural)
	local kind = (best_ra ~= 0) and (best_kind or "C") or nil
	local key = best_ra * (({P = 1, C = 2, A = 3})[kind] or 0)
	if key ~= ra_key then
		if best_ra == 0 then ra_call_id = 3
		elseif kind == "C" then ra_call_id = (best_ra > 0) and 1 or 2
		else ra_call_id = (kind == "P") and 4 or 5 end
		ra_call = ra_call + 1
		if kind == "C" then ra_txt = (pnum("TCAS_VV") * best_ra >= 1500) and 2 or 0
		elseif kind == "P" then ra_txt = 1 elseif kind == "A" then ra_txt = 3 else ra_txt = 0 end
		ra_key = key
	end
	ra_now = (kind == "C") and best_ra or 0                  -- TCAS_RA: corrective CLIMB / DESCEND only
	out("TCAS_RA_TXT", ra_txt)
	out("TCAS_RA", ra_now); out("TCAS_RA_VS", ra_now * 1500); out("TCAS_RA_ON", (best_ra ~= 0) and 1 or 0)
	local zone_v = 0
	if kind == "C" then zone_v = best_ra
	elseif kind == "P" then zone_v = (best_ra > 0) and 3 or 4
	elseif kind == "A" then zone_v = (best_ra > 0) and 5 or 6 end
	out("TCAS_RA_ZONE", zone_v)
	local req = (kind == "C") and 1500 or 0
	local dog = (req > 3000) and best_ra or 0
	out("TCAS_DOG", dog); out("TCAS_DOG_MET", (dog ~= 0 and pnum("TCAS_VV") * best_ra >= req) and 1 or 0)
	out("TCAS_RA_CALL", ra_call); out("TCAS_RA_CALL_ID", ra_call_id)
	table.sort(list, function(p, q)
		if p.cls ~= q.cls then return p.cls > q.cls end
		return p.rng < q.rng
	end)

	write_targets(list)
end

-- the targets in list (sorted) to the formats' slots
write_targets = function(list)
	local any_ta = false
	for i = 1, MAXT do
		local t = list[i]
		local pf = "TCAS_T" .. i .. "_"
		if t then
			if t.cls >= 3 then any_ta = true end
			local rel = math.floor(t.dh / 100 + 0.5)
			out(pf .. "CLS", t.cls)
			out(pf .. "FL", t.fl or 0)
			out(pf .. "ALT", rel)
			out(pf .. "AAB", math.abs(rel))
			out(pf .. "AZ", (rel == 0) and 1 or 0)
			out(pf .. "ABV", (rel >= 0) and 1 or 0)
			out(pf .. "TRD", (t.vs >= 500) and 1 or ((t.vs <= -500) and -1 or 0))
			out(pf .. "AY", (rel >= 0) and 0.045 or -0.045)
			out(pf .. "TRO", (math.abs(t.vs) >= 500) and 1 or 0)
			out(pf .. "TRR", (t.vs <= -500) and math.pi or 0)
			out(pf .. "BRG", t.brg)
			for n, s in ipairs({"", "R"}) do
				local iv = pnum("TCAS" .. s .. "_INTVL")
				local r = t.rng * FT / iv * RING_U
				local on, outr = 1, 0
				if r > 4 * RING_U then                                -- TA / RA: a half symbol on the outer ring
					if t.cls >= 3 then r, outr = 4 * RING_U, 1 else on = 0 end
				end
				out("TCAS" .. s .. "_T" .. i .. "_OUT", outr)
				out("TCAS" .. s .. "_T" .. i .. "_X", math.sin(t.brg) * r)
				out("TCAS" .. s .. "_T" .. i .. "_Y", math.cos(t.brg) * r)
				out("TCAS" .. s .. "_T" .. i .. "_ON", on)
				local rng_sel = pnum("MFCP_" .. n .. "_MAPRNG"); if rng_sel <= 0 then rng_sel = 40 end
				local bcn = pnum("MFCP_" .. n .. "_BCN")
				local k = 1.16 / rng_sel
				local nx, ny = math.sin(t.brg) * t.rng / NM * k, math.cos(t.brg) * t.rng / NM * k
				local ry = (pnum("MFCP_" .. n .. "_NDREF") - 1) * 0.44
				local non = t.cls <= 2 and (bcn == 1 or bcn == 3) and math.abs(nx) < 0.95 and ry + ny > -0.86 and ry + ny < 0.84
				out("NDT" .. s .. "_T" .. i .. "_X", nx); out("NDT" .. s .. "_T" .. i .. "_Y", ny)
				out("NDT" .. s .. "_T" .. i .. "_ON", non and 1 or 0)
			end
		else
			out(pf .. "CLS", 0)
		end
	end
	out("TCAS_TA", any_ta and 1 or 0)
end

need_to_be_closed = false
