dofile(LockOn_Options.script_path .. "command_defs.lua")

local dev = GetSelf()
local DT  = 0.05
make_default_activity(DT)
local crew = dofile(LockOn_Options.script_path .. "Systems/crew_share.lua")

local CMD = {}
for n = 1, 16 do
	local c = device_commands["Button_" .. n]
	CMD[c] = n
	dev:listen_command(c)
end

local okT, Terrain = pcall(require, "terrain")
if not okT then Terrain = nil end

-- beams
local NB   = 80   -- range bins per beam
local GEO_PPI  = {cy = -0.86, upr = 1.74, rmax = 1.20}
local GEO_TAWS = {cy = -0.78,  upr = 1.55, rmax = 1.30}
local function geo_nd(ref) return {cy = ref * 0.44, upr = 1.16, rmax = 1.50} end
local A_MFD = 0.86
local EFM_CAST    = true
local RADAR_AZ_BW = 0.6
local SAMPLE_S    = 0.0015
local MAX_ROWS    = 16
local EVICT_M     = 450000   -- = EFM RadarTexture.cpp eviction distance
local MAX_TILES   = 2000
local START_HOLD  = 10   -- s after load before any of it starts
local life_t      = 0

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
local atan2 = math.atan2 or math.atan
local NM, FT = 1852, 3.28084

local S = {func = 0, mode = 1, beam = 0, tilt = 0, gain = 11, stc = 0, sys = 1, emcon = false, knob = 0}
local warm = 0
local WARM_T = 180

local KNOB = {
	[0] = {func = 0},   -- OFF
	[1] = {func = 2},   -- TEST
	[2] = {func = 3, mode = 1},   -- WX
	[3] = {func = 3, mode = 2},   -- MAP 1
	[4] = {func = 3, mode = 3},   -- MAP 2
	[5] = {func = 3, mode = 3, sc = -30, sw = 30},   -- SKIN L
	[6] = {func = 3, mode = 3, sc = 0,   sw = 30},   -- SKIN C
	[7] = {func = 3, mode = 3, sc = 30,  sw = 30},   -- SKIN R
}
local sect_c, sect_w = 0, 60   -- antenna sweep: centre, half width
-- the model's RDR MODE knob: arg of each detent
local KNOB_ARG = {[0] = 0.0, 0.13, 0.25, 0.39, 0.50, 0.62, 0.75, 1.0}
local knob_arg = 0
local function set_knob(k)
	k = math.max(0, math.min(7, k))
	local p = KNOB[k]
	S.knob, S.func = k, p.func
	if p.mode then S.mode = p.mode end
	sect_c, sect_w = p.sc or 0, p.sw or 60
end
local snap_knob = false
local function move_mode_knob() snap_knob = true end
local function move_tilt_knob() pcall(function() dev:performClickableAction(device_commands.Button_15, S.tilt / 15, false) end) end

function SetCommand(command, value)
	local n = CMD[command]
	if not n then return end
	crew.touch()
	-- the knobs: the value is where the knob is now
	if n == 14 then   -- RDR MODE knob: value = its position (arg)
		local v, best, bd = value or 0, 0, 9
		for k = 0, 7 do
			local d = math.abs(KNOB_ARG[k] - v)
			if d < bd then best, bd = k, d end
		end
		set_knob(best)
		if bd > 0.002 then snap_knob = true end   -- onto the detent exactly
		return
	end
	if n == 16 then return end
	if n == 15 then S.tilt = math.max(-14, math.min(14, (value or 0) * 15)); return end
	if (value or 0) <= 0 then return end
	if n == 1 then set_knob(S.knob + 1); move_mode_knob()
	elseif n == 2 then set_knob(S.knob - 1); move_mode_knob()
	elseif n == 3 or n == 4 then   -- WX / MAP 1 / MAP 2 (OPR positions)
		if S.knob >= 2 then
			local m = (S.knob >= 5) and 3 or S.mode
			m = (n == 3) and (m % 3 + 1) or ((m + 1) % 3 + 1)
			set_knob(m + 1); move_mode_knob()
		end
	elseif n == 5 then S.beam = 1 - S.beam
	elseif n == 6 then S.tilt = math.min(14, S.tilt + 0.5); move_tilt_knob()
	elseif n == 7 then S.tilt = math.max(-14, S.tilt - 0.5); move_tilt_knob()
	elseif n == 8 then S.gain = math.min(11, S.gain + 1)
	elseif n == 9 then S.gain = math.max(0, S.gain - 1)
	elseif n == 10 then S.stc = math.min(10, S.stc + 1)
	elseif n == 11 then S.stc = math.max(0, S.stc - 1)
	elseif n == 12 then S.sys = (S.sys == 1) and 0 or 1
	elseif n == 13 then S.emcon = not S.emcon
	end
end

-- ground return
local WATER = {sea = true, lake = true, river = true, SEA = true, LAKE = true, RIVER = true,
               shallow_sea = true, SHALLOW_SEA = true, water = true, WATER = true}
local SMOOTH = {runway = true, road = true, RUNWAY = true, ROAD = true}
local function height(x, z)
	local ok, h = pcall(Terrain.GetHeight, x, z)
	return ok and h or 0
end
local function surface(x, z)
	local ok, s = pcall(Terrain.GetSurfaceType, x, z)
	return ok and s or "land"
end

local own = {}
local function gain_factor()
	if S.gain >= 11 then return 1.0 end   -- AUTO: optimum
	return 0.05 * (0.8 / 0.05) ^ (S.gain / 10)   -- MIN .. MAX (MAX below AUTO)
end
local function beam_gain(el)
	local bw = 3.6
	if S.beam == 1 and S.mode >= 2 then   -- fan: tilt down to 20 deg below
		local g
		if el <= S.tilt and el >= S.tilt - 20 then g = 1
		elseif el > S.tilt then g = math.exp(-2.77 * ((el - S.tilt) / bw) ^ 2)
		else g = math.exp(-2.77 * ((el - (S.tilt - 20)) / bw) ^ 2) end
		return g * 0.6   -- energy spread over the fan
	end
	return math.exp(-2.77 * ((el - S.tilt) / bw) ^ 2)
end

local function radar_beam(az, bin_nm, stab)
	if S.mode == 1 or not stab then return string.rep("0", NB) end   -- WX: no weather in DCS
	local brg = own.hdg + math.rad(az)
	local cn, ce = math.cos(brg), math.sin(brg)
	local blank = (S.mode == 3) and 0.25 or 0.75
	local far = (S.mode == 3) and 80 or 250
	local t = own.ground   -- terrain height guess (last bin's)
	local max_el = -1e9   -- highest ground seen so far (shadowing)
	local prev_t, prev_rg
	local gf = gain_factor()
	local out_c = {}
	for b = 1, NB do
		local rs = (b - 0.5) * bin_nm
		local lvl = 0
		local rs_m = rs * NM
		local dh = own.alt - t
		if rs >= blank and rs <= far and rs_m > math.abs(dh) then
			local rg = math.sqrt(rs_m * rs_m - dh * dh)
			t = height(own.x + cn * rg, own.z + ce * rg)
			local el = math.deg(atan2(t - own.alt, rg))
			local lit = el >= max_el
			if el > max_el then max_el = el end
			local g = beam_gain(el)
			if lit and g >= 0.02 then
				local st = surface(own.x + cn * rg, own.z + ce * rg)
				local refl
				if WATER[st] then refl = 0.03
				elseif SMOOTH[st] then refl = 0.05
				else
					local slope = 0
					if prev_rg and rg > prev_rg then slope = (t - prev_t) / (rg - prev_rg) end
					local psi = -math.rad(el) + math.atan(slope)   -- grazing angle
					refl = 0.12 + 2.5 * math.max(0, math.sin(psi))
				end
				local rng = (rs > 80) and (80 / rs) ^ 2 or 1
				if S.mode >= 2 and rs < 80 and S.stc > 0 then rng = rng * (rs / 80) ^ (0.25 * S.stc) end
				local s = refl * g * rng * gf
				if s > 0 then
					lvl = math.floor(math.log(s / 0.03) / math.log(1.4)) + 1
					lvl = math.max(0, math.min(7, lvl))
				end
			end
			prev_t, prev_rg = t, rg
		end
		out_c[b] = lvl
	end
	return table.concat(out_c)
end

local TH_BUDGET = 60
local th = {cell = 0, map = {}, n = 0, budget = 0}
local function taws_height(x, z, cell_m)
	if cell_m ~= th.cell or th.n > 60000 then th.cell, th.map, th.n = cell_m, {}, 0 end
	local i, j = math.floor(x / cell_m), math.floor(z / cell_m)
	local key = (i + 50000) * 100000 + (j + 50000)
	local h = th.map[key]
	if h then return h end
	if th.budget <= 0 then return nil end
	th.budget = th.budget - 1
	h = height((i + 0.5) * cell_m, (j + 0.5) * cell_m)
	th.map[key] = h; th.n = th.n + 1
	return h
end

local TW = {mode = 1, t = 9, apt_nm = 999}
local BANDS = {
	{{2000, "d"}, {1000, "c"}, {-500, "b"}, {-1000, "a"}, {-2000, "e"}},
	{{2000, "d"}, {1000, "c"}, {0, "b"}, {-150, "a"}, {-300, "e"}},
	{{2000, "d"}, {1000, "c"}, {-250, "b"}, {-1000, "a"}, {-2000, "e"}},
}
local function taws_mode_update(dt)
	TW.t = TW.t + dt
	if TW.t >= 1 then   -- nearest airport, once a second
		TW.t = 0
		local s = get_param_handle("NAV_NEAR"):get()
		local best = 999
		if type(s) == "string" then
			for x, z in s:gmatch(";A ([%-%d%.]+) ([%-%d%.]+)") do
				local dx, dz = tonumber(x) - own.x, tonumber(z) - own.z
				best = math.min(best, math.sqrt(dx * dx + dz * dz) / NM)
			end
		end
		TW.apt_nm = best
	end
	local ra = pnum("RADAR_ALT_FT")
	local low = pnum("WOW") > 0.5 or ra < 1500
	local cfg = pnum("FLAPS_POS") >= 0.5 or pnum("GEAR_POS") >= 0.95
	if TW.apt_nm < 15 and low and (cfg or TW.mode == 3) then TW.mode = 3
	elseif pnum("GPWS_TAC") > 0.5 and not low then TW.mode = 2
	elseif pnum("GPWS_TAC") < 0.5 or (TW.mode ~= 2) then TW.mode = 1 end
end

-- one TAWS beam , the colours of the TAWS mode
local function taws_beam(az, bin_nm)
	local bands = BANDS[TW.mode] or BANDS[1]
	local brg = own.hdg + math.rad(az)
	local cn, ce = math.cos(brg), math.sin(brg)
	local cell_m = math.max(0.2, math.min(4, bin_nm)) * NM
	local out_c = {}
	for b = 1, NB do
		local rg = (b - 0.5) * bin_nm
		local c = "0"
		local h = (rg <= 160) and taws_height(own.x + cn * rg * NM, own.z + ce * rg * NM, cell_m)
		if h then
			local rel = (h - own.alt) * FT
			for _i, bd in ipairs(bands) do
				if rel >= bd[1] then c = bd[2]; break end
			end
		end
		out_c[b] = c
	end
	return table.concat(out_c)
end

local function test_beam(bin_nm, R)
	local out_c = {}
	for b = 1, NB do
		local f = (b - 0.5) * bin_nm / R
		local c = "0"
		if f <= 1 then
			if S.mode == 1 then c = ({"a", "b", "d"})[math.floor(f * 6) % 3 + 1]
			else c = tostring(math.min(7, math.floor(f * 7) + 1)) end
		end
		out_c[b] = c
	end
	return table.concat(out_c)
end

-- terrain for the EFM's cache
local SURF_CODE = function(st) if WATER[st] then return "1" elseif SMOOTH[st] then return "2" end return "0" end
local smp = {done = {}, job = nil, seq = 0, sent = nil, sent_t = 0, msg = nil, clk = 0, evict_t = 0}
local own_seq = 0
local clock = os and os.clock
local function cell_m(L) return 25 * 2 ^ L end

local COARSE_FIRST = false
local COARSE = 2
local function next_tile(sides, coarse)
	local best, bd
	for _i, sd in ipairs(sides) do
		local L = sd.level
		if coarse then L = (sd.kind == 4 and sd.level + COARSE <= 9) and sd.level + COARSE or nil end
		if L then
		local ts = 64 * cell_m(L)
		local taws = (sd.kind == 5)
		local D = sd.geo.rmax * sd.R * NM
		if taws then D = math.min(D, 160 * NM) end   -- TAWS: nothing beyond 160 NM
		local half = taws and (sd.nd_centre and 90 or 180) or 62
		local hd = ts * 0.7072
		for tx = math.floor((own.x - D) / ts), math.floor((own.x + D) / ts) do
			for tz = math.floor((own.z - D) / ts), math.floor((own.z + D) / ts) do
				local key = L .. ":" .. tx .. ":" .. tz
				if not smp.done[key] then
					local cx, cz = (tx + 0.5) * ts, (tz + 0.5) * ts
					local dx, dz = cx - own.x, cz - own.z
					local d = math.sqrt(dx * dx + dz * dz)
					if d - hd <= D then
						local az = ((math.deg(atan2(dz, dx) - own.hdg) + 540) % 360) - 180
						local margin = (d > hd) and math.deg(math.asin(hd / d)) or 180
						if math.abs(az) <= half + margin then
							local score = math.max(0, d - hd)
							if not bd or score < bd then
								best, bd = {L = L, tx = tx, tz = tz, row = 0, key = key, cx = cx, cz = cz}, score
							end
						end
					end
				end
			end
		end
		end
	end
	return best
end

local function row_order(j)
	local ts = 64 * cell_m(j.L)
	local r0 = math.floor((own.x - j.tx * ts) / cell_m(j.L))
	r0 = math.max(0, math.min(63, r0))
	local list = {r0}
	for d = 1, 63 do
		if r0 + d <= 63 then list[#list + 1] = r0 + d end
		if r0 - d >= 0 then list[#list + 1] = r0 - d end
	end
	return list
end

local function sampler(sides)
	smp.clk = smp.clk + DT
	-- forget far tiles
	if smp.clk - smp.evict_t > 10 then
		smp.evict_t = smp.clk
		local list = {}
		for k, c in pairs(smp.done) do
			local dx, dz = c[1] - own.x, c[2] - own.z
			local d2 = dx * dx + dz * dz
			if d2 > EVICT_M * EVICT_M then smp.done[k] = nil else list[#list + 1] = {k, d2} end
		end
		if #list > MAX_TILES then
			table.sort(list, function(a, b) return a[2] < b[2] end)
			for i = MAX_TILES + 1, #list do smp.done[list[i][1]] = nil end
		end
	end
	-- the last string not taken yet: wait
	if smp.sent and pnum("RDR_CELLS_ACK") ~= smp.sent then
		if smp.clk - smp.sent_t > 3 then
			smp.seq = smp.seq + 1; smp.sent = smp.seq; smp.sent_t = smp.clk
			out("RDR_CELLS", smp.seq .. smp.msg)
		end
		return
	end
	if not smp.job then
		smp.job = (COARSE_FIRST and next_tile(sides, true)) or next_tile(sides, false)
		if smp.job then smp.job.order = row_order(smp.job) end
	end
	local j = smp.job
	if not j then return end
	local cell = cell_m(j.L)
	local parts = {string.format(" %d %d %d", j.L, j.tx, j.tz)}
	local t0 = clock and clock()
	local rows, calls = 0, 0
	local over = false
	while j.row < 64 and rows < MAX_ROWS and not over do
		local r = j.order[j.row + 1]
		local x = (j.tx * 64 + r + 0.5) * cell
		j.hs, j.ss, j.col = j.hs or {}, j.ss or {}, j.col or 0
		while j.col < 64 do
			local z = (j.tz * 64 + j.col + 0.5) * cell
			local c0 = clock and clock()
			j.hs[j.col + 1] = math.floor(height(x, z) + 0.5)
			local c1 = clock and clock()
			j.ss[j.col + 1] = SURF_CODE(surface(x, z))
			local c2 = c0 and clock()
			if c0 then smp.t_h = (smp.t_h or 0) + (c1 - c0); smp.t_s = (smp.t_s or 0) + (c2 - c1) end
			j.col, calls = j.col + 1, calls + 1
			if j.col < 64 then
				if not t0 then if j.col % 8 == 0 and calls >= 128 then over = true; break end
				elseif c2 - t0 > SAMPLE_S then over = true; break end
			end
		end
		if j.col >= 64 then
			parts[#parts + 1] = ";" .. r .. ":" .. table.concat(j.hs, ",") .. ":" .. table.concat(j.ss)
			j.row, rows = j.row + 1, rows + 1
			j.hs, j.ss, j.col = nil, nil, nil
			if not t0 then if calls >= 128 then over = true end
			elseif clock() - t0 > SAMPLE_S then over = true end
		end
	end
	smp.n = (smp.n or 0) + calls
	if t0 then smp.spent = (smp.spent or 0) + (clock() - t0) end
	if smp.clk - (smp.stat_t or 0) >= 10 then
		local dt = smp.clk - (smp.stat_t or 0)
		local tiles = 0
		for _k in pairs(smp.done) do tiles = tiles + 1 end
		local us = (smp.n > 0 and smp.spent) and smp.spent / smp.n * 1e6 or 0
		out("RDR_SMP_RATE", smp.n / dt); out("RDR_SMP_US", us); out("RDR_SMP_TILES", tiles)
		pcall(function()
			local n = math.max(1, smp.n)
			log.write("C17_RADAR", log.INFO, string.format("terrain sampling: %.0f cells/s, %.1f us a cell (height %.1f, surface type %.1f), %d tiles held",
			    smp.n / dt, us, (smp.t_h or 0) / n * 1e6, (smp.t_s or 0) / n * 1e6, tiles))
		end)
		smp.n, smp.spent, smp.stat_t = 0, 0, smp.clk
		smp.t_h, smp.t_s = 0, 0
	end
	if rows == 0 then return end   -- no whole row yet: nothing to send
	if j.row >= 64 then smp.done[j.key] = {j.cx, j.cz}; smp.job = nil end
	smp.msg = table.concat(parts)
	smp.seq = smp.seq + 1; smp.sent = smp.seq; smp.sent_t = smp.clk
	out("RDR_CELLS", smp.seq .. smp.msg)
end

local ant, ant_dir = -60, 1
local knobs_synced = false
local RADAR_W, TAWS_W = 1.25, 2.5   -- degrees per beam
local TAWS_RATE = 120   -- deg/s round the TAWS picture (3 s a turn)
local SIDE = {
	{sfx = "",  mfcp = "MFCP_1_", mfds = {1, 2}, seq = 0, clear_id = 0, mode_prev = "", taws_az = -180},
	{sfx = "R", mfcp = "MFCP_2_", mfds = {3, 4}, seq = 0, clear_id = 0, mode_prev = "", taws_az = -180},
}

crew.channel(2,
	function() return {S = S, warm = math.floor(warm)} end,
	function(t)
		if type(t.S) ~= "table" then return end
		local knob0, tilt0 = S.knob, S.tilt
		crew.merge(S, t.S)
		if type(t.warm) == "number" and math.abs(t.warm - warm) > 2 then warm = t.warm end
		if S.knob ~= knob0 then crew.move(dev, device_commands.Button_14, KNOB_ARG[S.knob]) end
		if S.tilt ~= tilt0 then crew.move(dev, device_commands.Button_15, S.tilt / 15) end
	end)

function update()
	th.budget = TH_BUDGET
	crew.update()
	local powered = pnum("BUS_AV_AC_2") > 0.5
	if powered and S.func >= 1 then warm = math.min(WARM_T, warm + DT) else warm = math.max(0, warm - DT) end
	local warmed = warm >= WARM_T
	local available = powered and warmed and S.sys == 1 and (S.func == 3 or S.func == 2)
	local on_ground = pnum("WOW") > 0.5

	-- own state
	local x, y, z = sensor("getSelfCoordinates")
	local hdg = sensor("getHeading")
	if hdg then hdg = (2 * math.pi - hdg) % (2 * math.pi) end
	local pitch, roll = sensor("getPitch"), sensor("getRoll")
	local stab = pnum("HUD_ATT_OK") > 0.5 and math.abs(math.deg(roll or 0)) <= 43 and math.abs(math.deg(pitch or 0)) <= 25
	own.x, own.alt, own.z, own.hdg = x or 0, y or 0, z or 0, hdg or 0
	taws_mode_update(DT)
	out("TAWS_MODE", TW.mode)
	out("TAWS_APT_NM", TW.apt_nm)
	local emcon = S.emcon or pnum("EMCON_WX") > 0.5
	own.ground = (Terrain and x) and height(own.x, own.z) or 0
	local have_world = Terrain ~= nil and x ~= nil

	-- each side: what it shows
	local any_sweep, any_radiating = false, false
	for _k, sd in ipairs(SIDE) do
		local rdr, bcn = pnum(sd.mfcp .. "RDR"), pnum(sd.mfcp .. "BCN")
		local beacon = (bcn == 2 or bcn == 3)
		local function shows(pg)
			for _i, n in ipairs(sd.mfds) do
				if pnum("MFD_" .. n .. "_POWER") > 0.5 and pnum("MFD_" .. n .. "_PAGE") == pg then return true end
			end
			return false
		end
		local fmt = 0
		if rdr >= 1 and shows(7) then fmt = 7 elseif rdr >= 1 and shows(6) then fmt = 6 end
		local radiating = available and S.func == 3 and not emcon and not on_ground and rdr == 1 and fmt > 0
		local ann = 0
		if rdr == 2 then ann = 8 + TW.mode
		elseif rdr == 1 or beacon then
			if not available then ann = 8
			elseif rdr == 1 then ann = S.mode + (beacon and 3 or 0)
			else ann = 7 end
		end
		local R = pnum(sd.mfcp .. "MAPRNG"); if R <= 0 then R = 40 end
		local geo
		if fmt == 7 then geo = (rdr == 2) and GEO_TAWS or GEO_PPI
		else geo = geo_nd(pnum(sd.mfcp .. "NDREF") - 1) end
		local kind = 0
		if fmt > 0 and rdr == 2 and have_world then kind = (EFM_CAST and life_t > START_HOLD) and 5 or 2
		elseif fmt > 0 and rdr == 1 and available and S.func == 2 then kind = 3
		elseif radiating and have_world then kind = EFM_CAST and 4 or 1 end
		sd.rdr, sd.fmt, sd.R, sd.geo, sd.kind, sd.ann = rdr, fmt, R, geo, kind, ann
		sd.bin_nm = geo.rmax * R / NB
		local pix_m = (1.96 / 512) * R * NM / geo.upr
		sd.level = math.max(0, math.min(9, math.floor(math.log(pix_m / 25) / math.log(2) + 0.5)))
		if kind == 5 then sd.level = math.max(3, math.min(9, sd.level + 2)) end
		sd.nd_centre = (fmt == 6 and math.abs(geo.cy) < 0.01)
		local mode_now = table.concat({fmt, rdr, kind, S.mode, R, geo.cy}, ",")
		if mode_now ~= sd.mode_prev then sd.mode_prev = mode_now; sd.clear_id = sd.clear_id + 1 end
		any_sweep = any_sweep or kind == 1 or kind == 3 or kind == 4
		any_radiating = any_radiating or radiating
	end

	life_t = life_t + DT
	if EFM_CAST and life_t > START_HOLD then
		own_seq = own_seq + 1
		out("RDR_OWN", string.format("%d %.1f %.1f %.1f %.5f %.2f %d %.4f %d %.2f %d %d %.2f", own_seq, own.x, own.z,
		    own.alt, own.hdg, S.tilt, S.beam, gain_factor(), S.stc, (S.mode == 3) and 0.25 or 0.75, stab and 1 or 0,
		    S.mode, RADAR_AZ_BW) .. " " .. TW.mode)
		local want = {}
		for _k, sd in ipairs(SIDE) do if (sd.kind == 4 and S.mode ~= 1) or sd.kind == 5 then want[#want + 1] = sd end end
		if #want > 0 and have_world and pnum("RDR_NATIVE") < 0.5 then sampler(want) end
	end

	-- the antenna and the span it swept this step
	local a0 = ant
	if any_sweep then
		local alo, ahi = sect_c - sect_w, sect_c + sect_w   -- +-60, or the SKIN sector
		if ant < alo - 1 or ant > ahi + 1 then   -- a new sector: slew over to it
			ant_dir = (ant < alo) and 1 or -1
			ant = ant + ant_dir * 90 * DT
			a0 = ant
		else
			ant = ant + ant_dir * 45 * DT
			if ant > ahi then ant, ant_dir = ahi, -1 elseif ant < alo then ant, ant_dir = alo, 1 end
		end
	end
	local lo, hi = math.min(a0, ant), math.max(a0, ant)

	for _k, sd in ipairs(SIDE) do
		local beams = {}
		if (sd.kind == 1 or sd.kind == 3) and hi > lo then
			-- a beam every RADAR_W degrees the antenna passed
			local first = math.ceil(lo / RADAR_W) * RADAR_W
			for az = first, hi + 1e-6, RADAR_W do
				if #beams >= 8 then break end
				local codes = (sd.kind == 1) and radar_beam(az, sd.bin_nm, stab) or test_beam(sd.bin_nm, sd.R)
				beams[#beams + 1] = string.format(";%.2f:%s", az, codes)
			end
		elseif sd.kind == 2 then
			-- TAWS: round the full circle
			local a1 = sd.taws_az + TAWS_RATE * DT
			local first = math.ceil(sd.taws_az / TAWS_W) * TAWS_W
			for az = first, a1 - 1e-6, TAWS_W do
				if #beams >= 8 then break end
				local a = ((az + 180) % 360) - 180
				if not (sd.nd_centre and math.abs(a) > 90) then   -- centred ND MAP: nothing aft
					beams[#beams + 1] = string.format(";%.2f:%s", a, taws_beam(a, sd.bin_nm))
				end
			end
			sd.taws_az = a1; if sd.taws_az >= 180 then sd.taws_az = sd.taws_az - 360 end
		end
		sd.seq = sd.seq + 1
		local g = sd.geo
		local extra = (sd.kind == 4 or sd.kind == 5) and string.format(" %.1f %d", sd.R, sd.level) or ""
		out("RDR" .. sd.sfx .. "_RADIALS", string.format("%d %d %d %.2f %.2f %d %.3f %.3f %.2f", sd.seq, sd.clear_id,
		    sd.kind, ant, (sd.kind == 2) and TAWS_W or ((sd.kind == 5) and 0.25 or RADAR_W), sd.fmt, g.cy, g.upr, g.rmax) .. extra .. table.concat(beams))
		out("RDR" .. sd.sfx .. "_ANN", sd.ann)
		out("RDR" .. sd.sfx .. "_FMT", sd.fmt)
		out("RDR" .. sd.sfx .. "_SHOW_STAT", (sd.rdr == 1 and sd.fmt > 0) and 1 or 0)
	end

	out("RDR_ANT", ant)
	out("RDR_TILT", S.tilt); out("RDR_GAIN", S.gain); out("RDR_STC", S.stc); out("RDR_BEAM", S.beam)
	out("RDR_FUNC", S.func); out("RDR_MODE", S.mode); out("RDR_WARM", warmed and 1 or 0)
	out("RDR_KNOB", S.knob)   -- RDR MODE knob position
	knob_arg = KNOB_ARG[S.knob]
	out("RDR_KNOB_ARG", knob_arg)
	if not knobs_synced then knobs_synced = true; move_mode_knob(); move_tilt_knob() end
	if snap_knob then
		snap_knob = false
		pcall(function() dev:performClickableAction(device_commands.Button_14, KNOB_ARG[S.knob], false) end)
	end
	out("RDR_EMCON", (emcon or (on_ground and S.func == 3)) and 1 or 0); out("RDR_XMIT", any_radiating and 1 or 0)
end

function post_initialize()
	local birth = LockOn_Options.init_conditions and LockOn_Options.init_conditions.birth_place
	if birth == "GROUND_HOT" or birth == "AIR_HOT" then
		set_knob(3); S.tilt, warm = -3, WARM_T   -- MAP 1, 3 deg down
	end
	out("RDR_KNOB", S.knob)
	knob_arg = KNOB_ARG[S.knob]; out("RDR_KNOB_ARG", knob_arg)
	if not Terrain and log and log.write then
	end
end

need_to_be_closed = false
