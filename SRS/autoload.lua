-- C-17A Globemaster III: SimpleRadio Standalone (SRS) plugin

local COMM_RADIO_ID = 15
local DEFS = {
	{name = "COM 1", i = 1, min = 30,  max = 399.975},
	{name = "COM 2", i = 2, min = 30,  max = 399.975},
	{name = "UHF",   i = 3, min = 225, max = 399.975},
	{name = "VHF",   i = 4, min = 30,  max = 87.975},
	{name = "HF 1",  i = 5, min = 2,   max = 29.999},
	{name = "HF 2",  i = 6, min = 2,   max = 29.999},
}

local cache, cache_t, warned = "", -99, false
local function params()
	local t = (LoGetModelTime and LoGetModelTime()) or 0
	if math.abs(t - cache_t) < 0.5 then return cache end
	cache_t = t
	local ok, s = pcall(function() return list_cockpit_params() end)
	cache = (ok and type(s) == "string") and ("\n" .. s) or ""
	return cache
end
local function pnum(s, name)
	local v = s:match("\n%s*" .. name .. "%s*:%s*\"?([%-%d%.eE]+)")
	return tonumber(v)
end

local function exportRadioC17(_data, SR)
	_data.capabilities = {dcsPtt = false, dcsIFF = true, dcsRadioSwitch = false, intercomHotMic = false,
	                      desc = "Frequencies and IFF from the CNC / MCD RADIO pages; select and transmit with the SRS overlay"}
	_data.ambient = {vol = 0.2, abType = 'jet'}
	local s = params()
	local stb, code, ident = pnum(s, "CNC_IFF_STB"), pnum(s, "CNC_ANN_CODE"), pnum(s, "CNC_IFF_IDENT")
	if stb then
		local on = stb < 0.5
		_data.iff = {status = on and (((ident or 0) > 0.5) and 2 or 1) or 0, mode1 = -1, mode2 = -1,
		             mode3 = on and math.floor(code or 0) or -1, mode4 = false, control = 0, expansion = false, mic = -1}
	else                                                       -- not readable: set it in the SRS overlay
		_data.iff = {status = 0, mode1 = 0, mode2 = -1, mode3 = 0, mode4 = false, control = 1, expansion = false, mic = -1}
	end

	_data.radios[1].name = "Intercom"
	_data.radios[1].freq = 100.0
	_data.radios[1].modulation = 2
	_data.radios[1].volume = 1.0
	_data.radios[1].volMode = 1

	local found = false
	for k, d in ipairs(DEFS) do
		local n = k + 1
		if not _data.radios[n] then _data.radios[n] = {} end
		local r = _data.radios[n]
		local mhz = pnum(s, "CNC_R" .. d.i .. "_ON")
		if mhz then found = true end
		if not mhz and d.i == 1 then                          -- COM 1 from DCS's own radio
			local dev = GetDevice and GetDevice(COMM_RADIO_ID)
			if dev then pcall(function() mhz = dev:get_frequency() / 1e6 end) end
		end
		mhz = mhz or 0
		r.name = d.name
		r.freq = (mhz > 0) and math.floor(mhz * 1e6 / 5000 + 0.5) * 5000 or 1
		r.modulation = (mhz >= 30 and mhz < 88) and 1 or 0
		r.volume = 1.0
		r.secFreq = 0
		r.freqMin = d.min * 1e6
		r.freqMax = d.max * 1e6
		r.encKey, r.enc, r.encMode = 0, false, 0
		r.freqMode = 0                                       -- the cockpit sets the frequency
		r.guardFreqMode = 0
		r.volMode = 1                                        -- volume from the SRS overlay
		r.expansion = false
		r.rtMode = r.rtMode or 2
	end
	if not found and not warned then
		warned = true
		if SR and SR.log then SR.log("C-17A plugin: CNC_R*_ON not found in list_cockpit_params() - COM 1 only (DCS radio)\n") end
	end
	return _data
end

local result = {}
function result.register(SR)
	SR.exporters["C-17A_GM"] = exportRadioC17
end
return result
