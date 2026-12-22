-- The walking loadmaster's commands (Cockpit/Scripts/Systems/walk.lua): one list for the
return function(E)
local _, gc = E._, E.gc
local function key(k, mods) return {{key = k, reformers = mods}} end
return {
	{kb = key('W'), down = gc.WALK_FWD,   up = gc.WALK_FWD_STOP,   name = _('Walk Forward'),  category = _('Movement')},
	{kb = key('S'), down = gc.WALK_BACK,  up = gc.WALK_BACK_STOP,  name = _('Walk Backward'), category = _('Movement')},
	{kb = key('A'), down = gc.WALK_LEFT,  up = gc.WALK_LEFT_STOP,  name = _('Walk Left'),     category = _('Movement')},
	{kb = key('D'), down = gc.WALK_RIGHT, up = gc.WALK_RIGHT_STOP, name = _('Walk Right'),    category = _('Movement')},
	{kb = key('Space'), down = gc.WALK_JUMP, name = _('Jump'), category = _('Movement')},
	{kb = key('C'), down = gc.WALK_CROUCH, name = _('Crouch'), category = _('Movement')},
	{kb = key('F'), down = gc.WALK_USE, name = _('Sit Down'), category = _('Movement')},
	{kb = key('W', {'RShift'}), down = gc.WALK_TOGGLE, name = _('Return to Loadmaster Seat'), category = _('Movement')},
	{kb = key('1'), down = gc.WALK_SEAT_1, name = _('Occupy Pilot Seat'),      category = _('Crew Control')},
	{kb = key('2'), down = gc.WALK_SEAT_2, name = _('Occupy Copilot Seat'),    category = _('Crew Control')},
	{kb = key('3'), down = gc.WALK_SEAT_3, name = _('Occupy Navigator Seat'),  category = _('Crew Control')},
	{kb = key('4'), down = gc.WALK_SEAT_4, name = _('Occupy Loadmaster Seat (Not Available)'), category = _('Crew Control')},
	{kb = key('6'), down = gc.WALK_SEAT_6, name = _('Occupy Extra Crew Seat'), category = _('Crew Control')},
	{kb = key('5'), down = gc.WALK_SEAT_5, name = _('AFCS Panel View'),        category = _('View Cockpit')},
}
end
