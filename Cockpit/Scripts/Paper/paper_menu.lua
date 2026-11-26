local BRAIN = LockOn_Options.script_path .. "../../Paper/brain/"
do
	local ok, err = pcall(function()
		dofile(BRAIN .. "wheel_lib.lua")
		dofile(BRAIN .. "phrases.lua")
		dofile(BRAIN .. "wheel.lua")
	end)
	if not ok then
		PAPER_MENU, PAPER_REPLY = PAPER_MENU or {}, PAPER_REPLY or {}
	end
	if wheel_finish then
		wheel_finish()
	end
	if not PAPER_MENU[1] then PAPER_MENU[1] = {title = "PAPERWEIGHT", items = {}} end
	PAPER_REPLY[10] = PAPER_REPLY[10] or {"SYSTEM", "PAPERWEIGHT NOT RESPONDING (Paper.dll)"}
	PAPER_REPLY[24] = PAPER_REPLY[24] or {"SYSTEM", "PAPERWEIGHT BRAIN FAILED TO LOAD - SEE PAPER.LOG"}
end

PAPER_COLORS = {
	crew   = {90, 215, 120},  procedure = {240, 205, 70},  systems = {245, 150, 55},
	comms  = {80, 205, 235},  nav       = {95, 155, 255},  cargo   = {185, 140, 255},
	back   = {150, 160, 170},
}

PAPER_BAR = {TXT = 0.0040, Y = 0.80, H = 0.072, PAD = 0.035, GAP = 0.022, BOX_STEP = 0.20}
PAPER_BAR.CHAR_W = 0.0210 * PAPER_BAR.TXT / 0.004      -- a character's width on screen
PAPER_BAR.W_SPK  = PAPER_BAR.CHAR_W * 0.98
PAPER_BAR.W_TXT  = PAPER_BAR.CHAR_W * 1.04             -- per character: the text
PAPER_BAR.SPK_CHARS = 0
for _id, m in pairs(PAPER_REPLY) do PAPER_BAR.SPK_CHARS = math.max(PAPER_BAR.SPK_CHARS, #m[1]) end
function PAPER_BAR_BOX(id)
	local m = PAPER_REPLY[id]
	if not m then return 0 end
	local B = PAPER_BAR
	local total = B.PAD + B.SPK_CHARS * B.W_SPK + 2 * B.GAP + #m[2] * B.W_TXT + B.PAD
	local n = math.max(1, math.ceil(total / B.BOX_STEP))
	local x1 = -n * B.BOX_STEP / 2
	return n, x1, x1 + B.PAD + B.SPK_CHARS * B.W_SPK + B.GAP
end

PAPER_SUBTITLES = false

PAPER_SLOTS = 8
PAPER_R_HUB = 0.19                       -- the centre disc (name, page)
PAPER_R_IN, PAPER_R_OUT = 0.29, 0.64
