local LOADS = {
	{name = "PER", deck = 0, spd = 130, ftt = 3.0, vd = 300, tfc = 8.0,  rof = 19, green = 12, fs = 1152, exit = 1, walk = 1.5},
	{name = "HE",  deck = 2, spd = 150, ftt = 4.5, vd = 500, tfc = 10.0, rof = 28, green = 5,  fs = 1000, exit = 2, acc = 7.0},
	{name = "CDS", deck = 5, spd = 145, ftt = 3.5, vd = 400, tfc = 9.0,  rof = 26, green = 6,  fs = 1050, exit = 2, acc = 0.7},
}
local EXIT_FS = {1152, 1384}
local REF_FS = 965
local A = {}
A.LOADS = LOADS
A.ROUTE_DEF = {ipd = 6.0, run = 2.0, esc = 0, escd = 4.0, rt = 0, pass = 2, rtw = 2.0}
function A.rv(ad, key)
	if ad and ad[key] ~= nil then return ad[key] end
	return A.ROUTE_DEF[key]
end
-- is waypoint w an IP
function A.is_ip(w)
	if not w then return false end
	if w.typ == "IP" then return true end
	return tostring(w.name or ""):upper():sub(1, 2) == "IP"
end
function A.symbol(w)
	local s = A.settings(w)
	if s and (s.mode or 0) > 0 then return 2 end
	if A.is_ip(w) then return 1 end
	return 0
end
A.HARP_LEAD = 60   -- s of green light before a HARP
A.SLOW_DECEL = 0.9
local ALERTS = {1800, 1200, 600, 360, 60, 30, 10, 4, 3, 2, 1}   -- s to go: a tone each (Fig 1-207)
local TONE_LEAD = 0.95
local DONE_S = 8   -- symbols stay after red light

local D2R = math.pi / 180
local st = {state = 0, tone = 0, green_n = 0, red_n = 0, t_phase = 0, tgo_prev = nil, key = nil}

local function sensor(fn)
	local S = get_base_data and get_base_data()
	if not S or not S[fn] then return nil end
	local ok, a, b, c = pcall(S[fn])
	if not ok or a == nil then ok, a, b, c = pcall(S[fn], S) end
	if ok then return a, b, c end
	return nil
end

function A.settings(w)
	if not w then return nil end
	return w.ad
end
function A.load_of(ad)
	if not ad then return 1 end
	if ad.load_set or (ad.load or 1) ~= 1 then return ad.load or 1 end
	local function p(n) return tonumber(get_param_handle(n):get()) or 0 end
	if p("AD_CARGO_N") > 0.5 then
		local rails = math.floor(p("CARGO_RAILS") + 0.5)
		if rails == 2 then ad.load_auto = 2 elseif rails == 1 then ad.load_auto = 3 end
	elseif p("AD_TROOP_N") > 0.5 then ad.load_auto = nil end
	return ad.load_auto or 1
end
function A.value(ad, key)
	if ad and ad[key] ~= nil then return ad[key] end
	return A.LOADS[(ad and A.load_of(ad)) or 1][key]
end

-- live wind and TAS
local function live_wind()
	local vx, _vy, vz = sensor("getSelfVelocity")
	if type(vx) == "table" then vx, vz = vx.x or vx[1], vx.z or vx[3] end
	vx, vz = vx or 0, vz or 0
	local tas = sensor("getTrueAirSpeed") or 0
	local th = 2 * math.pi - (sensor("getHeading") or 0)   -- true heading (getHeading counts ccw)
	return vx - tas * math.cos(th), vz - tas * math.sin(th), tas, vx, vz
end
A.live_wind = live_wind

local G = 9.80665
local NO_CHUTE = {{0, 0, 0}, {1, 7, 69}, {2, 23, 138}, {3, 46, 200}, {4, 81, 269}, {5, 124, 337}, {6, 176, 405},
	{7, 286, 467}, {8, 438, 511}, {9, 701, 537}, {10, 1057, 574}, {11, 1426, 609}, {12, 1846, 634}, {13, 2179, 647},
	{14, 2474, 658}, {15, 2782, 669}, {16, 3180, 678}, {17, 3558, 680}, {18, 3908, 678}, {19, 4301, 676}, {19.5, 4546, 675}}
local WIND_PART = {[0] = 0, [1] = 0.025}
local CARGO_TYPICAL = {[2] = {kg = 3800, kind = 1, can = 4, delay = 1.0, body = 1},   -- HE
                       [3] = {kg = 400,  kind = 1, can = 1, delay = 1.0, body = 0}}   -- CDS
local function density(alt_m) return math.max(0.2, 1 - 2.25577e-5 * alt_m) ^ 4.2559 end
local function free_fall(body, v0, t, ground, kg)
	if t <= 0 then return 0, 0, v0, 0, 0 end
	if body ~= 1 then
		if 0.5 * G * t * t > ground then t = math.sqrt(2 * ground / G) end
		return v0 * t, 0.5 * G * t * t, v0, G * t, t
	end
	local k = 10 / math.max(100, kg or 3800) ^ 1.2
	local x, y, vx, vy, at, dt = 0, 0, v0, 0, 0, 0.02
	while at < t do
		local h = math.min(dt, t - at)
		local v = math.sqrt(vx * vx + vy * vy)
		local ax, ay = -k * v * vx, G - k * v * vy
		x = x + vx * h + 0.5 * ax * h * h; y = y + vy * h + 0.5 * ay * h * h
		vx = vx + ax * h; vy = vy + ay * h; at = at + h
		if y >= ground then return x, ground, vx, vy, at end
	end
	return x, y, vx, vy, t
end
-- the load the release point is for
function A.cargo(ad)
	local function p(n) return tonumber(get_param_handle(n):get()) or 0 end
	if p("AD_CARGO_N") > 0.5 and p("AD_CARGO_KG") > 1 then
		return {kg = p("AD_CARGO_KG"), kind = math.floor(p("AD_CARGO_KIND") + 0.5), can = math.floor(p("AD_CARGO_CAN") + 0.5),
		        delay = p("AD_CARGO_DELAY"), body = math.floor(p("AD_CARGO_BODY") + 0.5), n = math.floor(p("AD_CARGO_N") + 0.5),
		        roll_t = p("AD_ROLL_T"), roll_back = p("AD_ROLL_BACK")}
	end
	return CARGO_TYPICAL[A.load_of(ad)] or CARGO_TYPICAL[3]
end
function A.cargo_fall(c, h_m, gs, elev_m)
	h_m = math.max(0, h_m)
	if c.kind == 3 or (c.can or 0) < 1 then   -- no chute: the recorded fall
		local v0, T = math.max(0, gs - 14), NO_CHUTE
		for i = 2, #T do
			if h_m <= T[i][2] then
				local f = (h_m - T[i - 1][2]) / (T[i][2] - T[i - 1][2])
				if i <= 7 then
					f = (math.sqrt(h_m) - math.sqrt(T[i - 1][2])) / (math.sqrt(T[i][2]) - math.sqrt(T[i - 1][2]))
				end
				return (T[i - 1][3] + f * (T[i][3] - T[i - 1][3])) * v0 / 67.8, T[i - 1][1] + f * (T[i][1] - T[i - 1][1]), 0, 0
			end
		end
		local n = #T
		local vs = (T[n][2] - T[n - 2][2]) / (T[n][1] - T[n - 2][1])
		return T[n][3] * v0 / 67.8, T[n][1] + (h_m - T[n][2]) / vs, 0, 0
	end
	local body = (c.body == 1) and 1 or 0
	local delay = math.max(0, c.delay or 1)
	local v0 = math.max(0, gs - ((body == 1) and 18 or 14))
	local x, y, vx, vy, ran = free_fall(body, v0, delay, h_m, c.kg)
	local h_open = y + 3 + ((body == 1) and 0.72 or 0.62) * vy
	if ran < delay or h_m <= h_open then return x, math.min(ran + 0.5, delay + 0.5), 0, 0 end   -- on the ground before it is open
	local fwd = x + ((body == 1) and 0.74 or 0.66) * vx
	local rate = 8 * math.sqrt(math.max(1, c.kg) / (1135 * math.max(1, math.min(5, c.can)))) / math.sqrt(density(elev_m + (h_m - h_open) / 2))
	local under = (h_m - h_open) / rate
	return fwd, delay + 1 + under, under + 0.5, WIND_PART[body]
end

A.TROOP_EXIT_S = {0.87, 0.87, 1.93}
A.TROOP_GAP_S = {0.75, 0.75, 0.5}
function A.troops()
	local function p(n) return tonumber(get_param_handle(n):get()) or 0 end
	local n, ty = math.floor(p("AD_TROOP_N") + 0.5), math.floor(p("AD_TROOP_TYPE") + 0.5)
	if n < 1 or ty < 1 or ty > 3 then return nil end
	return {n = n, type = ty, open = p("AD_TROOP_OPEN")}
end
local troop_memo = {}
function A.troop_fall(ty, open_m, h_m, tas, elev_m)
	h_m = math.max(0, h_m)
	local key = string.format("%d %.0f %.0f %.1f %.0f", ty, open_m / 10, h_m / 5, tas * 2, elev_m / 50)
	local m = troop_memo[key]
	if m then return m[1], m[2], m[3], m[4] end
	local S, VF = 0.02, 55
	local sink = (ty == 2) and 4.5 or ((ty == 3) and 5.8 or 5.0)
	local fill = (ty == 3) and 4.5 or 3.0
	local k_fall, k_can = G / (VF * VF), G / (sink * sink)
	local function sig(alt) return (1 - 2.25577e-5 * math.max(0, math.min(11000, alt))) ^ 4.2559 end
	local function steady(k) return (G * k * S + math.sqrt(G * k * S * G * k * S + 4 * k * G)) / (2 * k) end
	local x, y, t = 0, 0, 0
	local vx, vy = (ty == 3) and tas or math.max(0, tas - 3), (ty == 3) and -1.0 or -0.6
	local t_open, xh, th = -1, nil, nil
	while y < h_m and t < 7200 do
		if t_open < 0 then
			local now
			if ty == 2 then now = t >= 10
			elseif ty == 3 then now = math.sqrt((tas * t - x) ^ 2 + y * y) >= 16.49 or t >= 3
			else now = (h_m - y <= open_m) and t >= 4 end
			if now then t_open = t end
		end
		local open = (t_open < 0) and 0 or math.min(1, (t - t_open) / fill)
		if open >= 1 and not xh then xh, th = x, t end
		if open >= 1 and t - t_open > fill + 10 then
			local left = h_m - y
			while left > 0 do
				local dh = math.min(50, left)
				t = t + dh / steady(k_can * sig(elev_m + left - dh / 2)); left = left - dh
			end
			y = h_m
			break
		end
		local kk = k_fall * (k_can / k_fall) ^ open * sig(elev_m + h_m - y)
		local f = 1 / (1 + kk * math.sqrt(vx * vx + vy * vy) * S)
		vx = vx * f; vy = vy * f + G * S
		x = x + vx * S; y = y + vy * S; t = t + S
	end
	local n = 0; for _ in pairs(troop_memo) do n = n + 1 end
	if n > 40 then troop_memo = {} end
	troop_memo[key] = {x, t, xh or x, th or t}
	return x, t, xh or x, th or t
end

function A.exit_time(ad)
	local L = A.LOADS[A.load_of(ad)]
	local ex = (A.load_of(ad) == 1) and (ad.exit or L.exit) or 2
	local efs = EXIT_FS[ex]
	if ad.tex then return ad.tex, efs end
	local d = math.max(0, efs - A.value(ad, "fs")) * 0.0254
	if L.walk then return d / L.walk, efs end
	return math.sqrt(2 * d / L.acc), efs
end

function A.solve(ad, px, pz, dirx, dirz, mv, alt_msl)
	local cargo = A.load_of(ad) ~= 1 and not (ad.ftt or ad.vd or ad.tfc or ad.rof)
	if ad.mode == 2 and not cargo then return px, pz, 0, 0, 0 end   -- personnel HARP: the waypoint itself
	local wx, wz, tas = live_wind()
	if ad.wdir and ad.wspd then   -- DZ WIND entered (from, magnetic)
		local to = (ad.wdir - (mv or 0) + 180) * D2R
		local s = ad.wspd / 1.943844
		wx, wz = s * math.cos(to), s * math.sin(to)
	end
	local a_ft = ad.alt or (sensor("getRadarAltitude") or 0) * 3.28084
	if ad.spd then
		local at = (alt_msl and alt_msl > 0) and alt_msl or (sensor("getBarometricAltitude") or 0) * 3.28084
		tas = ad.spd / 1.943844 * (1 + 0.02 * math.max(0, at) / 1000)
	end
	if cargo then
		local c = A.cargo(ad)
		local gs = math.max(0, tas + wx * dirx + wz * dirz)
		local elev_m = (alt_msl and alt_msl > 0) and math.max(0, alt_msl - a_ft) * 0.3048 or 0
		local roll_t, roll_back, h_m = c.roll_t or 0, c.roll_back or 0, a_ft * 0.3048
		local cf = c
		if roll_t > 0.05 then
			h_m = math.max(0, h_m - 8)
			if math.abs((c.delay or 1) - 1) < 0.01 then
				cf = {}; for k, v in pairs(c) do cf[k] = v end
				cf.delay = 0
			end
		else roll_t, roll_back = 0, 0 end
		local fwd, tof, t_wind, part = A.cargo_fall(cf, h_m, gs, elev_m)
		tof = tof + roll_t
		local ft = fwd - (EXIT_FS[2] - REF_FS) * 0.0254 - roll_back + gs * roll_t
		local drx, drz = wx * t_wind * part, wz * t_wind * part
		local cx, cz = px - dirx * ft - drx, pz - dirz * ft - drz
		return cx, cz, ft + (drx * dirx + drz * dirz), drx * dirz - drz * dirx, tof, ft, math.sqrt(drx * drx + drz * drz), 0
	end
	local tr = A.load_of(ad) == 1 and not (ad.ftt or ad.vd or ad.tfc or ad.rof) and A.troops()
	if tr then
		local elev_m = (alt_msl and alt_msl > 0) and math.max(0, alt_msl - a_ft) * 0.3048 or 0
		local fwd, tof, fwd_hold, t_hold = A.troop_fall(tr.type, tr.open, a_ft * 0.3048, tas, elev_m)
		local tex = ad.tex or A.TROOP_EXIT_S[tr.type]
		local gs = math.max(0, tas + wx * dirx + wz * dirz)
		local t_wind, mid = tof, 0
		if tr.type ~= 3 then fwd, t_wind, mid = fwd_hold, t_hold, 0.5 * (tr.n - 1) * A.TROOP_GAP_S[tr.type] * gs end
		local efs = EXIT_FS[(tr.type == 3) and 1 or 2]
		local ft = fwd + tas * tex + mid - (efs - REF_FS) * 0.0254
		local drx, drz = wx * t_wind, wz * t_wind
		local cx, cz = px - dirx * ft - drx, pz - dirz * ft - drz
		return cx, cz, ft + (drx * dirx + drz * dirz), drx * dirz - drz * dirx, tof, ft, math.sqrt(drx * drx + drz * drz), tex
	end
	local ftt, tfc, vd, rof = A.value(ad, "ftt"), A.value(ad, "tfc"), A.value(ad, "vd"), A.value(ad, "rof")
	local ttf = tfc + math.max(0, a_ft - vd) / math.max(rof, 1)
	local tex, efs = A.exit_time(ad)
	local ft = tas * (ftt + tex) - (efs - REF_FS) * 0.0254   -- forward travel + getting to the exit
	local drx, drz = wx * ttf, wz * ttf
	local cx, cz = px - dirx * ft - drx, pz - dirz * ft - drz
	local along = ft + (drx * dirx + drz * dirz)
	local lat = drx * dirz - drz * dirx   -- -(drift . right), right = (-dz, dx)
	return cx, cz, along, lat, ttf, ft, math.sqrt(drx * drx + drz * drz), tex
end

-- ctx: rt , active , xz , dt , ad , mv
function A.update(out, ctx)
	local rt, act = ctx.rt or {}, ctx.active or 1
	local pi_i, ad
	for i = math.max(1, act - 1), #rt do
		local s = A.settings(rt[i])
		if s and (s.mode or 0) > 0 then pi_i, ad = i, s; break end
	end
	if ad and ad.rep then
		for _i, w in ipairs(rt) do
			if w.ad and w.ad.id == ad.id and not w.ad.rep then ad = w.ad; break end
		end
	end
	if not pi_i then
		st.state = 0; st.key = nil
		out("AD_HAS_DROP", 0)
		out("AD_ON", 0); out("AD_STATE", 0); out("AD_GREEN", 0); out("AD_RED", 0); out("AD_MAP_ON", 0)
		out("AD_PI_ON", 0)
		out("AD_SLOW_ON", 0)
		return
	end
	local PI = rt[pi_i]
	local ip_i = pi_i - 1
	for i = pi_i - 1, 1, -1 do
		if A.is_ip(rt[i]) then ip_i = i; break end
		local s = A.settings(rt[i])
		if s and (s.mode or 0) > 0 then break end   -- not past the drop before it
	end
	local IP = rt[ip_i]
	local key = tostring(pi_i) .. tostring(PI.lat) .. tostring(PI.lon) .. tostring(IP and IP.lat)
	if key ~= st.key then st.key = key; st.state = 1; st.tgo_prev = nil; st.t_phase = 0 end

	local px, pz = ctx.xz(PI.lat, PI.lon)
	local ix, iz
	if IP then ix, iz = ctx.xz(IP.lat, IP.lon) else ix, iz = px - 1000, pz end
	local dx, dz
	if ad.crs then   -- DZ CRS entered (magnetic)
		local t = (ad.crs - (ctx.mv or 0)) * D2R
		dx, dz = math.cos(t), math.sin(t)
	else
		dx, dz = px - ix, pz - iz
		local dl = math.sqrt(dx * dx + dz * dz)
		if dl < 1 then dx, dz, dl = 1, 0, 1 end
		dx, dz = dx / dl, dz / dl
	end
	local cx, cz, along, lat, ttf = A.solve(ad, px, pz, dx, dz, ctx.mv, PI.alt)
	local per_harp = ad.mode == 2 and (A.load_of(ad) == 1 or ad.ftt or ad.vd or ad.tfc or ad.rof)
	out("AD_MAP_ON", per_harp and 0 or 1); out("AD_MAP_X", cx); out("AD_MAP_Z", cz)
	out("AD_PI_ON", 1); out("AD_PI_X", px); out("AD_PI_Z", pz)
	out("AD_DIR_X", dx); out("AD_DIR_Z", dz); out("AD_RUN", A.rv(ad, "run"))
	do
		local L = A.LOADS[A.load_of(ad)]
		local v_drop = ad.spd or L.spd
		local v_from = (ip_i >= 1 and rt[ip_i - 1] and (rt[ip_i - 1].spd or 0) > 0) and rt[ip_i - 1].spd or 250
		v_from = math.max(v_from, v_drop)
		local tas_k = 1 + 0.02 * math.max(0, (PI.alt or 0)) / 1000   -- KCAS -> TAS, roughly
		local decel_s = (v_from - v_drop) / A.SLOW_DECEL
		local d = (v_drop * ((L.walk and 60) or 10) + (v_from + v_drop) / 2 * decel_s) * tas_k / 3600 * 1852
		-- walk back: CARP -> IP -> the waypoints before it
		local pts = {{cx, cz}, {ix, iz}}
		for i = ip_i - 1, math.max(1, ip_i - 6), -1 do
			local qx, qz = ctx.xz(rt[i].lat, rt[i].lon); pts[#pts + 1] = {qx, qz}
		end
		local sx, sz, ux, uz = nil, nil, dx, dz
		for i = 1, #pts - 1 do
			local a, b = pts[i], pts[i + 1]
			local lx, lz = b[1] - a[1], b[2] - a[2]
			local len = math.sqrt(lx * lx + lz * lz)
			if len > 1 then
				ux, uz = -lx / len, -lz / len   -- forward along the route
				if d <= len then sx, sz = a[1] + lx * d / len, a[2] + lz * d / len; break end
				d = d - len
			end
		end
		out("AD_SLOW_ON", sx and 1 or 0)
		if sx then out("AD_SLOW_X", sx); out("AD_SLOW_Z", sz); out("AD_SLOW_DX", ux); out("AD_SLOW_DZ", uz) end
	end
	out("AD_TYPE", A.load_of(ad)); out("AD_HAS_DROP", 1)
	if not ctx.ad then
		st.state = 0; st.key = nil
		out("AD_ON", 0); out("AD_STATE", 0); out("AD_GREEN", 0); out("AD_RED", 0)
		return
	end

	-- where the aircraft is
	local ox, _oy, oz = sensor("getSelfCoordinates")
	ox, oz = ox or 0, oz or 0
	local _wx, _wz, _tas, vx, vz = live_wind()
	local gs = math.max(math.sqrt(vx * vx + vz * vz), 20)
	local s_ip = (ox - ix) * dx + (oz - iz) * dz   -- m past the IP
	local s_c = (ox - cx) * dx + (oz - cz) * dz   -- m past the release point
	local lead = per_harp and A.HARP_LEAD or 0   -- green light this long before it (personnel HARP)
	local tgo = -s_c / gs - lead
	local green_s = A.value(ad, "green")
	if ad.green == nil and A.load_of(ad) == 1 then
		local tr = A.troops()
		if tr then green_s = math.max(green_s, (A.TROOP_EXIT_S[tr.type] or 1) + tr.n * (A.TROOP_GAP_S[tr.type] or 0.75) + 3) end
	end

	local along_trk = (vx * dx + vz * dz) / gs   -- cos of track vs drop track
	if st.state == 1 and act >= pi_i and s_ip > -1000 and along_trk > 0.5 then st.state = 2 end
	if st.state == 2 then
		if st.tgo_prev then
			for i, m in ipairs(ALERTS) do
				local at = m + ((i <= 8) and TONE_LEAD or 0)
				if st.tgo_prev > at and tgo <= at then st.tone = st.tone + 1; st.call = i end
			end
		end
		if tgo <= 0 and ((st.tgo_prev and st.tgo_prev > 0) or s_c < 0) then
			st.state = 3; st.t_phase = 0; st.green_n = st.green_n + 1; st.tone = st.tone + 1; st.call = 12
		end
	elseif st.state == 3 then
		st.t_phase = st.t_phase + (ctx.dt or 0.1)
		tgo = lead + green_s - st.t_phase   -- to the red light
		if tgo <= 0 then st.state = 4; st.t_phase = 0; st.red_n = st.red_n + 1; st.tone = st.tone + 1; st.call = 13 end
	elseif st.state == 4 then
		st.t_phase = st.t_phase + (ctx.dt or 0.1)
		tgo = 0
	end
	st.tgo_prev = tgo
	local shown = st.state >= 1 and not (st.state == 4 and st.t_phase > DONE_S)
	local L = A.LOADS[A.load_of(ad)]

	out("AD_ON", shown and 1 or 0); out("AD_STATE", shown and st.state or 0)
	out("AD_TYPE", A.load_of(ad)); out("AD_MODE", ad.mode); out("AD_DECK", ad.deck or L.deck)
	out("AD_HAS_DROP", 1)
	out("AD_IP_X", ix); out("AD_IP_Z", iz)
	out("AD_PI_X", px); out("AD_PI_Z", pz)
	out("AD_CARP_X", cx); out("AD_CARP_Z", cz)
	out("AD_DIR_X", dx); out("AD_DIR_Z", dz)
	out("AD_TGO", math.max(0, tgo))
	out("AD_ALONG_YD", math.abs(along) / 0.9144); out("AD_ALONG_L", (along < 0) and 1 or 0)
	out("AD_LAT_YD", math.abs(lat) / 0.9144);     out("AD_LAT_R", (lat > 0) and 1 or 0)
	out("AD_TTF", ttf)
	out("AD_CALL_N", st.tone); out("AD_CALL", st.call or 0)
	out("AD_GREEN", (st.state == 3) and 1 or 0); out("AD_RED", (st.state == 4 and st.t_phase < DONE_S) and 1 or 0)
end

return A
