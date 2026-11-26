-- C-17A_GM DTC page helper ("SEND TO C-17" button): writes the cartridge being edited to

local M = {}
local lfs = lfs or (require and require("lfs"))

local function enc_str(s)
	return '"' .. tostring(s):gsub('[%c"\\]', function(c)
		local map = {['"'] = '\\"', ['\\'] = '\\\\', ['\n'] = '\\n', ['\r'] = '\\r', ['\t'] = '\\t'}
		return map[c] or string.format("\\u%04x", c:byte())
	end) .. '"'
end

local function is_array(t)
	local n = 0
	for k in pairs(t) do
		if type(k) ~= "number" or k < 1 or k % 1 ~= 0 then return false end
		n = n + 1
	end
	return n == #t
end

local function encode(v, ind)
	local t = type(v)
	if t == "table" then
		local pad, out = ind .. "  ", {}
		if is_array(v) then
			for i = 1, #v do out[i] = pad .. encode(v[i], pad) end
			if #out == 0 then return "[]" end
			return "[\n" .. table.concat(out, ",\n") .. "\n" .. ind .. "]"
		end
		local keys = {}
		for k in pairs(v) do keys[#keys + 1] = tostring(k) end
		table.sort(keys)
		for _, k in ipairs(keys) do
			local x = v[k]
			if x == nil then x = v[tonumber(k)] end
			if type(x) ~= "function" and type(x) ~= "userdata" then
				out[#out + 1] = pad .. enc_str(k) .. ": " .. encode(x, pad)
			end
		end
		if #out == 0 then return "{}" end
		return "{\n" .. table.concat(out, ",\n") .. "\n" .. ind .. "}"
	elseif t == "number" then
		if v ~= v or v == math.huge or v == -math.huge then return "0" end
		if v % 1 == 0 and math.abs(v) < 1e15 then return string.format("%d", v) end
		return string.format("%.10g", v)
	elseif t == "boolean" then
		return v and "true" or "false"
	elseif t == "string" then
		return enc_str(v)
	end
	return "null"
end
M.encode = function(v) return encode(v, "") end

M.FILE = "current_export.dtc"

function M.c17_dir()
	if not (lfs and lfs.writedir) then return nil end
	local w = lfs.writedir()
	local dir = (w:gsub("[/\\]+$", ""):match("^(.*[/\\])[^/\\]+$") or w) .. "DCS_C17\\"
	if lfs.attributes(dir, "mode") ~= "directory" then lfs.mkdir(dir) end
	return dir
end

-- save(cart, type_name) -> ok, file_name_or_error
function M.save(cart, type_name)
	if type(cart) ~= "table" then return false, "no cartridge data" end
	local dir = M.c17_dir()
	if not dir then return false, "lfs not available" end
	local name = (type(cart.name) == "string" and cart.name ~= "") and cart.name or (type_name .. " SEND")
	local file = M.FILE
	local text = M.encode({name = name, type = type_name, data = cart})
	local tmp = dir .. file .. ".tmp"
	local f, err = io.open(tmp, "wb")
	if not f then return false, tostring(err) end
	f:write(text)
	f:close()
	os.remove(dir .. file)
	local ok, rerr = os.rename(tmp, dir .. file)
	if not ok then os.remove(tmp); return false, tostring(rerr) end
	return true, file
end

function M.send(cart, type_name)
	local ok, saved, info = pcall(M.save, cart, type_name)
	local when = os.date(" at %H:%M:%S")
	if not ok then return "Failed: " .. tostring(saved) end
	if saved then return "In the C-17 slot" .. when .. " - DTC LOAD loads it" end
	return "Failed: " .. tostring(info)
end

return M
