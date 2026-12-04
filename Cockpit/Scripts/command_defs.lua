-- Commands that clickables send to devices (device_commands.Button_N)
local count = 3000
local function counter()
	count = count + 1
	return count
end

device_commands = {}
for i = 1, 400 do
	device_commands["Button_" .. i] = counter()
end

global_commands = {
	CHOCKS_PLACE  = 10301,
	CHOCKS_REMOVE = 10302,   -- Ground Crew > Wheel chocks > Remove
	COVERS_PLACE  = 10303,
	COVERS_REMOVE = 10304,   -- Ground Crew > Engine covers > Remove
	EXTPWR_CONNECT    = 10305,
	EXTPWR_DISCONNECT = 10306,
	GNDAIR_CONNECT    = 10307,
	GNDAIR_DISCONNECT = 10308,
	GNDAIR_APPLY      = 10309,   -- Ground Crew > Ground Air Supply > Apply
	PAPER_TOGGLE  = 10311,
	PAPER_NEXT    = 10312,
	PAPER_PREV    = 10313,
	PAPER_SELECT  = 10314,
	PAPER_BACK    = 10315,
	PAPER_HEAD    = 10316,   -- head (look) selection on / off
	PAPER_RELEASE = 10317,   -- the open key released: choose and close
	PAPER_RELOAD  = 10318,
	PAPER_HEAD_YAW   = 10331,
	PAPER_HEAD_PITCH = 10332,
}
for i = 1, 8 do global_commands["PAPER_ITEM_" .. i] = 10320 + i end
for i, k in ipairs({"WALK_TOGGLE", "WALK_FWD", "WALK_FWD_STOP", "WALK_BACK", "WALK_BACK_STOP", "WALK_LEFT", "WALK_LEFT_STOP",
                    "WALK_RIGHT", "WALK_RIGHT_STOP", "WALK_JUMP", "WALK_CROUCH", "WALK_CROUCH_STOP",
                    "WALK_SEAT_1", "WALK_SEAT_2", "WALK_SEAT_3", "WALK_SEAT_4", "WALK_SEAT_5", "WALK_NOP",
                    "WALK_USE", "WALK_SEAT_6", "WALK_LM_SEAT"}) do
	global_commands[k] = 10340 + i
end
