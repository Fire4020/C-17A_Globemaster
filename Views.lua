-- Cockpit camera setup

-- pilot seat origin from Blender (X 17.7953, Y 0.538139, Z 1.84829)
local COCKPIT_POINT = {17.7953, 1.84829, -0.538139}

local SEATS = {
	[1] = {pos = { 0.13,   -0.0083, 0.0    }, az = 0,     side = false}, -- pilot
	[2] = {pos = { 0.13,   -0.0083, 1.0696 }, az = 0,     side = false}, -- copilot    (View2)
	[3] = {pos = {-0.8799,  0.0,    1.5417 }, az = 28.16, side = true }, -- navigator  (View3)
	[4] = {pos = {-2.5558, -2.0886, 2.0509 }, az = 120.0, side = true }, -- loadmaster (View4)
	[5] = {pos = {-0.4274,  0.0,    0.5320 }, az = 0,     side = false},
	[6] = {pos = {-0.8734,  0.0,   -0.4458 }, az = -28.16, side = true }, -- extra crew seat (View6)
	[7] = {pos = {-2.5558, -2.0886, 2.0509 }, az = 120.0, side = true, walk = true},
}

local Y_DOWN, Y_UP = 0.10, 0.05
local WALK_BOX = {x = {-80.0, 12.0}, y = {-36.0, 6.0}, z = {-25.0, 25.0}, roll = 90.0}
local function dof(s)
	local p = s.pos
	if s.walk then return WALK_BOX end
	if s.side then
		return {x = {p[1] - 0.25, p[1] + 0.25}, y = {p[2] - Y_DOWN, p[2] + Y_UP},
		        z = {p[3] - 0.25, p[3] + 0.25}, roll = 90.0}
	end
	return {x = {p[1] - 0.26, p[1] + 0.17}, y = {p[2] - Y_DOWN, p[2] + Y_UP},
	        z = {p[3] - 0.18, p[3] + 0.18}, roll = 90.0}
end

local YAW_MAX = 170

local function seat(s)
	return {
		CameraViewAngleLimits    = {20.0, 140.0},
		CockpitLocalPoint        = COCKPIT_POINT,
		CockpitLocalPointAzimuth = s.az,
		CameraAngleRestriction   = {false, 90.0, 0.5},
		-- navigator / loadmaster: 90 deg left and right of the seat facing
		CameraAngleLimits        = s.walk and {360, -90.0, 90.0} or {s.side and math.min(YAW_MAX, math.abs(s.az) + 90) or YAW_MAX, -90.0, 90.0},
		EyePoint                 = {0.0, 0.0, 0.0},
		ShoulderSize             = s.walk and 0.0 or 0.25,
		Allow360rotation         = s.walk and true or false,
		limits_6DOF              = dof(s),
	}
end

ViewSettings = {
	Cockpit = {},
	Chase = {
		LocalPoint    = {-5.0, 1.0, 3.0},
		AnglesDefault = {0.0, 0.0},
	},
	Arcade = {
		LocalPoint    = {-21.5, 5.618, 0.0},
		AnglesDefault = {0.0, -8.0},
	},
}
for i, s in ipairs(SEATS) do ViewSettings.Cockpit[i] = seat(s) end

local function head_pos(s, tab)
	tab = tab or {}
	tab.viewAngle = tab.viewAngle or 90
	tab.hAngle    = tab.hAngle    or 0
	tab.vAngle    = tab.vAngle    or (s.side and -5 or -9)
	tab.x_trans   = tab.x_trans   or s.pos[1]
	tab.y_trans   = tab.y_trans   or s.pos[2]
	tab.z_trans   = tab.z_trans   or s.pos[3]
	tab.rollAngle = tab.rollAngle or 0
	return tab
end

SnapViews = {}
for i, s in ipairs(SEATS) do
	SnapViews[i] = {}
	for v = 1, 14 do SnapViews[i][v] = head_pos(s, {}) end
end
