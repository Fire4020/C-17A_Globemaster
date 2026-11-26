dofile(LockOn_Options.script_path .. "devices.lua")

local dev = GetSelf()
make_default_activity(0.5)

local FREQ_MODE_DIAL, FUNCTION_DIAL = 3007, 3008

local p_xfer  = get_param_handle("XFER_BUS_POWER")
local p_ac    = get_param_handle("LEFT_AC_BUS")
local p_com1  = get_param_handle("CNC_COM1_MHZ")
local p_beat  = get_param_handle("C17_RADIO_BEAT")
local p_wired = get_param_handle("C17_RADIO_WIRED")
local p_note  = get_param_handle("C17_RADIO_NOTE")
local p_on    = get_param_handle("C17_RADIO_ON")

local supply, dial_main, wired_seen, on_seen, freq_seen = nil, nil, 0, nil, nil
local beat = 0

local OTHERS = {
	{n = 2, name = "COM 2", dev = "RADIO_COM2", min = 30E6,  max = 399.975E6, step = 25E3},
	{n = 3, name = "UHF",   dev = "RADIO_UHF",  min = 225E6, max = 399.975E6, step = 25E3},
	{n = 4, name = "VHF",   dev = "RADIO_VHF",  min = 30E6,  max = 87.975E6,  step = 25E3},
	{n = 5, name = "HF 1",  dev = "RADIO_HF1",  min = 2E6,   max = 29.999E6,  step = 1E3},
	{n = 6, name = "HF 2",  dev = "RADIO_HF2",  min = 2E6,   max = 29.999E6,  step = 1E3},
}
for _i, x in ipairs(OTHERS) do
	x.p_mhz   = get_param_handle("CNC_R" .. x.n .. "_ON")
	x.p_link  = get_param_handle("C17_RADIO" .. x.n .. "_LINK")
	x.p_wired = get_param_handle("C17_RADIO" .. x.n .. "_WIRED")
	x.p_note  = get_param_handle("C17_RADIO" .. x.n .. "_NOTE")
	x.p_on    = get_param_handle("C17_RADIO" .. x.n .. "_ON")
	x.wired_seen = 0
end
local RADIO_NAME = {"COM 1", "COM 2", "UHF", "VHF", "HF 1", "HF 2"}
local MODE_TO_RADIO = {[1] = 1, [2] = 2, [3] = 3, [4] = 4, [5] = 5, [10] = 6}   -- CNC_MODE (cnc_device.lua MODE_NUM)
local p_mode    = get_param_handle("CNC_MODE")
local p_sel     = get_param_handle("C17_RADIO_SEL")
local p_sel_ack = get_param_handle("C17_RADIO_SEL_ACK")
local p_sel_note = get_param_handle("C17_RADIO_SEL_NOTE")
local sel, sel_ack_seen = 1, 0

local LOG = false
local function note(msg)
	if not LOG then return end
	msg = "C17 radio: " .. msg
	if log and log.write and log.INFO then pcall(log.write, "C17", log.INFO, msg) else print(msg) end
end
local function num(p) return tonumber(p:get()) or 0 end
local function call(m, v)
	local f = dev[m]
	if f then pcall(f, dev, v) end
end
local function radio() return GetDevice and GetDevice(devices.COMM_RADIO) end

local function set_supply(on)
	if on == supply then return end
	supply = on
	call("DC_Battery_on", on)
	call("AC_Generator_1_on", on)
	call("AC_Generator_2_on", on)
end
local SUPPLY_BUSES = {"BUS_BATT", "BUS_DC_XFER", "BUS_AV_DC_2", "BUS_AV_DC_3", "BUS_AV_AC_2", "BUS_AV_AC_3"}
local p_bus = {}
for i, n in ipairs(SUPPLY_BUSES) do p_bus[i] = get_param_handle(n) end
local function powered()
	for _i, h in ipairs(p_bus) do if num(h) > 0.5 then return true end end
	return false
end

local function tune(r, mhz)
	if not (mhz >= 225 and mhz < 400) then return end
	pcall(function()
		r:set_modulation(0)                                  -- AM
		r:set_frequency(mhz * 1e6)
		r:SetCommand(FREQ_MODE_DIAL, 0.0)                     -- manual, and tune now
	end)
end

local function set_dial(main, mhz)
	if main == dial_main then return end
	local r = radio()
	if not r then return end
	local ok = pcall(function()
		if main then
			r:SetCommand(FREQ_MODE_DIAL, 0.0)
			r:SetCommand(FUNCTION_DIAL, 0.1)
			tune(r, mhz)
		else
			r:SetCommand(FUNCTION_DIAL, 0.0)                  -- OFF
		end
	end)
	if ok then dial_main = main end
end

local function run_other(x, bus)
	local id = devices[x.dev]
	local d = id and GetDevice and GetDevice(id)
	if not d then return end
	if not x.ready then
		x.ready = true
		pcall(function() d:push_frequency_range(x.min, x.max, x.step) end)
		x.p_link:set(tostring(d.link))
	end
	local wired = num(x.p_wired)
	if wired ~= x.wired_seen then
		x.wired_seen = wired
		if wired > 0 then note(x.name .. " (DCS radio) " .. tostring(x.p_note:get()))
		else note(x.name .. " (DCS radio) has no power (" .. wired .. "): " .. tostring(x.p_note:get())) end
		x.on, x.mhz = nil, nil
	end
	local mhz = num(x.p_mhz)
	local want = bus and mhz > 0 and wired > 0
	if want ~= x.on then
		if pcall(function() d:set_on_off(want) end) then x.on = want end
		x.mhz = nil
	end
	if want and mhz ~= x.mhz and mhz * 1e6 >= x.min and mhz * 1e6 <= x.max then
		local ok = pcall(function()
			d:set_modulation((mhz >= 30 and mhz < 88) and 1 or 0)
			d:set_frequency(mhz * 1e6)
		end)
		if ok then x.mhz = mhz; note(string.format("%s (DCS radio) tuned to %.3f MHz", x.name, mhz)) end
	end
	local on = false
	pcall(function() local v = d:is_on(); on = (v == true or v == 1) end)
	x.p_on:set(on and 1 or 0)
	if on ~= x.on_seen then
		x.on_seen = on
		note(x.name .. " (DCS radio) is " .. (on and "ON" or "off"))
	end
end

function post_initialize()
	set_supply(powered())
	-- a new cockpit: the EFM has nothing done yet
	for _i, x in ipairs(OTHERS) do x.p_wired:set(0); x.p_link:set("") end
	p_sel:set(sel); p_sel_ack:set(0)
end

function update()
	beat = beat + 1
	p_beat:set(beat)
	set_supply(powered())

	local wired = num(p_wired)
	if wired ~= wired_seen then
		wired_seen = wired
		if wired > 0 then note(tostring(p_note:get()))
		elseif wired < 0 then note("not connected (" .. wired .. "): " .. tostring(p_note:get()) .. " - ATC and the AI will not answer") end
	end
	if wired > 0 then
		local mhz = num(p_com1)
		set_dial(mhz > 0, mhz)
	end

	local on = false
	local r = radio()
	if r then
		local ok, v = pcall(function() return r:is_on() end)
		on = ok and (v == true or v == 1)
	end
	p_on:set(on and 1 or 0)
	if on ~= on_seen then
		on_seen = on
		note("COM 1 (DCS radio) is " .. (on and "ON" or "off"))
		if on and r then tune(r, num(p_com1)) end           -- it has power now: tune it to COM 1
	end
	local freq = nil
	if r then pcall(function() freq = r:get_frequency() end) end
	if freq and freq ~= freq_seen then
		freq_seen = freq
		note(string.format("DCS radio tuned to %.3f MHz", freq / 1e6))
	end

	local bus = powered()
	for _i, x in ipairs(OTHERS) do run_other(x, bus) end

	-- the radio menu's radio: the comm radio shown on the pilot's CNC
	sel = MODE_TO_RADIO[math.floor(num(p_mode) + 0.5)] or sel
	p_sel:set(sel)
	local ack = num(p_sel_ack)
	if ack ~= sel_ack_seen then
		sel_ack_seen = ack
		if ack > 0 then note("radio menu on " .. (RADIO_NAME[ack] or "?") .. ": " .. tostring(p_sel_note:get())) end
	end
end

function SetCommand(command, value) end

need_to_be_closed = false
