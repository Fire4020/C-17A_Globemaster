-- Air-to-air TACAN receiver (the CNC's TACAN in A/REC / AT/R): range and bearing to a tanker
local DT = 0.1
make_default_activity(DT)

local NM, FT = 1852, 3.28084
local R2D = 180 / math.pi
local MAX_NM = 200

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
local data = {seq = -1, own = nil, bcn = {}, age = 99}
local function split(line)
	local f = {}
	for v in (line .. "\t"):gmatch("([^\t]*)\t") do f[#f + 1] = v end
	return f
end
local function read_file()
	if not (DIR and io and io.open) then return end
	local fh = io.open(DIR .. "tacan.txt", "rb")
	if not fh then return end
	local text = fh:read("*a"); fh:close()
	if not text or text == "" then return end
	local own, bcn, seq = nil, {}, nil
	for line in text:gmatch("[^\n]+") do
		local f = split(line:gsub("\r", ""))
		if f[1] == "T" then seq = tonumber(f[2])
		elseif f[1] == "S" then
			own = {x = tonumber(f[2]), y = tonumber(f[3]), z = tonumber(f[4]),
			       vx = tonumber(f[5]) or 0, vy = tonumber(f[6]) or 0, vz = tonumber(f[7]) or 0}
		elseif f[1] == "B" then
			local b = {ch = tonumber(f[2]), y = (f[3] == "Y"), brg = (f[4] == "1"), cs = f[5],
			           x = tonumber(f[6]), alt = tonumber(f[7]), z = tonumber(f[8]),
			           vx = tonumber(f[9]) or 0, vy = tonumber(f[10]) or 0, vz = tonumber(f[11]) or 0}
			if b.ch and b.x and b.alt and b.z then bcn[#bcn + 1] = b end
		end
	end
	if not seq or seq == data.seq then return end
	data.seq, data.age = seq, 0
	data.own = (own and own.x) and own or nil
	data.bcn = bcn
end

-- the mission's beacons
local function clean(v) return (tostring(v or ""):gsub("[\t\r\n]", " ")) end
local function mission_beacons()
	if type(load_mission_file) ~= "function" then return nil, "no load_mission_file here" end
	local ok, chunk = pcall(load_mission_file, "mission")
	if not ok or type(chunk) ~= "function" then return nil, "the mission file did not load: " .. tostring(chunk) end
	local env = {}
	setfenv(chunk, env)
	local ok2, err = pcall(chunk)
	if not ok2 then return nil, "the mission file did not run: " .. tostring(err) end
	local m = env.mission
	if type(m) ~= "table" or type(m.coalition) ~= "table" then return nil, "no mission table in it" end
	local list = {}
	for _side, coal in pairs(m.coalition) do
		for _i, country in ipairs((type(coal) == "table" and coal.country) or {}) do
			for _k, cat in ipairs({"plane", "helicopter"}) do
				local groups = type(country[cat]) == "table" and country[cat].group or {}
				for _g, grp in ipairs(groups) do
					local names, first = {}, nil
					for _u, u in ipairs(grp.units or {}) do
						if u.unitId then names[tonumber(u.unitId)] = u.name end
						first = first or u.name
					end
					local function walk(t, depth)
						if type(t) ~= "table" or depth > 14 then return end
						if t.id == "ActivateBeacon" and type(t.params) == "table" then
							local p = t.params
							local ch = tonumber(p.channel)
							if ch and (p.type == nil or tonumber(p.type) == 4) then
								local unit = names[tonumber(p.unitId or -1)] or first
								if unit then
									list[#list + 1] = string.format("%s\t%d\t%s\t%d\t%s", clean(unit), ch,
										(tostring(p.modeChannel or "X"):upper() == "Y") and "Y" or "X",
										(p.bearing == false) and 0 or 1, clean(p.callsign ~= "" and p.callsign or "~"))
								end
							end
						end
						for _key, v in pairs(t) do walk(v, depth + 1) end
					end
					walk(grp.route, 0); walk(grp.tasks, 0)
				end
			end
		end
	end
	return list
end
local beacons_done = false
local function publish_beacons()
	beacons_done = true
	local ok, list, why = pcall(mission_beacons)
	if not ok then list, why = nil, tostring(list) end
	get_param_handle("C17_TACAN_BEACONS"):set(list and table.concat(list, "\n") or "")
	out("C17_TACAN_N", list and #list or -1)
end

-- outputs
local function clear(aa_on)
	out("TAC_AA_ON", aa_on and 1 or 0)
	out("TAC_AA_LOCK", 0)
	out("TAC_AA_DME_OK", 0); out("TAC_AA_BRG_OK", 0)
	for n, s in ipairs({"", "R"}) do
		out("NDZ" .. s .. "_ON", 0)
		out("NDZ" .. s .. "_LBL", (aa_on and pnum("CNC_TAC_MODE") >= 3.5 and pnum("MFCP_" .. n .. "_RZTAC") > 0.5) and 1 or 0)
	end
end

local function magvar()                       -- magnetic - true (deg)
	local t, m = sensor("getHeading"), sensor("getMagneticHeading")
	if not t or not m then return 0 end
	t = 2 * math.pi - t
	return (((m - t) * R2D + 540) % 360) - 180
end

local function nd_place(n, rel, rng_nm)
	local rng_sel = pnum("MFCP_" .. n .. "_MAPRNG"); if rng_sel <= 0 then rng_sel = 40 end
	local k = 0.95 / rng_sel
	local nx, ny = math.sin(rel) * rng_nm * k, math.cos(rel) * rng_nm * k
	local ry = (pnum("MFCP_" .. n .. "_NDREF") - 1) * 0.45 * 0.86
	local function inside(x, y) return math.abs(x) < 0.90 and ry + y > -0.78 and ry + y < 0.76 end
	local f = 1
	while not inside(nx * f, ny * f) and f > 0.02 do f = f * 0.95 end   -- beyond: on the edge, at its bearing
	return nx * f, ny * f
end

local file_t, life_t = 0, 0
function post_initialize() clear(false) end

function update()
	life_t = life_t + DT
	data.age = data.age + DT
	if not beacons_done and life_t >= 2 then publish_beacons() end
	local mode = pnum("CNC_TAC_MODE")
	local powered = pnum("BUS_AV_AC_2") > 0.5
	local aa = powered and mode >= 2.5
	if not aa or life_t < 5 then clear(aa); return end
	out("TAC_AA_ON", 1)
	file_t = file_t + DT
	if file_t >= 0.5 then file_t = 0; read_file() end
	if not data.own or data.age > 4 then clear(true); return end

	local ch, want_y = math.floor(pnum("CNC_TAC_CHAN") + 0.5), pnum("CNC_TAC_Y") > 0.5
	local a, o = data.age, data.own
	local ox, oy, oz = o.x + o.vx * a, o.y + o.vy * a, o.z + o.vz * a
	local best, best_rng, best_dx, best_dz
	for _i, b in ipairs(data.bcn) do
		if b.y == want_y and (b.ch == ch or math.abs(b.ch - ch) == 63) then
			local dx, dy, dz = b.x + b.vx * a - ox, b.alt + b.vy * a - oy, b.z + b.vz * a - oz
			local rng = math.sqrt(dx * dx + dy * dy + dz * dz)
			local horizon = 1.23 * (math.sqrt(math.max(0, oy * FT)) + math.sqrt(math.max(0, (b.alt + b.vy * a) * FT)))
			if rng / NM <= math.min(MAX_NM, horizon) and rng > 1 and (not best or rng < best_rng) then
				best, best_rng, best_dx, best_dz = b, rng, dx, dz
			end
		end
	end
	if not best then clear(true); return end

	out("TAC_AA_LOCK", 1)
	local dme_ok = mode >= 3.5                                  -- AT/R
	local brg_ok = best.brg
	local brg_true = math.atan2(best_dz, best_dx)              -- x north, z east
	local brg_mag = ((brg_true * R2D + magvar()) % 360 + 360) % 360
	if brg_mag < 0.5 then brg_mag = 360 end
	out("TAC_AA_DME_OK", dme_ok and 1 or 0); out("TAC_AA_DME", best_rng / NM)
	out("TAC_AA_BRG_OK", brg_ok and 1 or 0); out("TAC_AA_BRG", brg_mag)

	local hdg = sensor("getHeading")
	hdg = hdg and (2 * math.pi - hdg) % (2 * math.pi) or 0
	local rel = brg_true - hdg
	for n, s in ipairs({"", "R"}) do
		out("NDZ" .. s .. "_LBL", (dme_ok and pnum("MFCP_" .. n .. "_RZTAC") > 0.5) and 1 or 0)
		local show = dme_ok and brg_ok and pnum("MFCP_" .. n .. "_RZTAC") > 0.5
		if show then
			local nx, ny = nd_place(n, rel, best_rng / NM)
			out("NDZ" .. s .. "_X", nx); out("NDZ" .. s .. "_Y", ny)
		end
		out("NDZ" .. s .. "_ON", show and 1 or 0)
	end
end

need_to_be_closed = false
