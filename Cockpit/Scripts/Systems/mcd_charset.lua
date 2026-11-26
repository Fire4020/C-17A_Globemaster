-- MCD text cells: the pages can only be sent numbers, so typed text (scratchpad) and
MCD_CHARSET = {}
for c in ("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789./-+*"):gmatch(".") do MCD_CHARSET[#MCD_CHARSET + 1] = c end
MCD_CHARCODE = {}
for i, c in ipairs(MCD_CHARSET) do MCD_CHARCODE[c] = i end

MCD_SCRATCH_LEN = 16         -- scratchpad cells (bottom line)
MCD_TEXT_ROWS   = 5
MCD_TEXT_LEN    = 6
MCD_TXR_LEN     = 8
MCD_NAME_CHARS  = 39

-- string -> codes (unknown characters blank)
function mcd_encode(s, n)
	local t = {}
	s = tostring(s or ""):upper()
	for i = 1, n do
		local c = s:sub(i, i)
		t[i] = (c ~= "" and MCD_CHARCODE[c]) or 0
	end
	return t
end

function mcd_chr(c)
	if not c or c == "" or not MCD_CHARCODE[c] then return 0 end
	return 1 + string.byte(c) * 2 ^ -52
end
function mcd_encode_chr(s, n)
	local t = {}
	s = tostring(s or ""):upper()
	for i = 1, n do t[i] = mcd_chr(s:sub(i, i)) end
	return t
end
