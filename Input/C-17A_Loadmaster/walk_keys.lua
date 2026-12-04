-- The walking loadmaster's commands (Cockpit/Scripts/Systems/walk.lua): one list for the
return function(E)
local _, gc = E._, E.gc
local function key(k, mods) return {{key = k, reformers = mods}} end
return {
	{kb = key('W'), down = gc.WALK_FWD,   up = gc.WALK_FWD_STOP,   name = _('Walk forward'),  category = _('Loadmaster')},
	{kb = key('S'), down = gc.WALK_BACK,  up = gc.WALK_BACK_STOP,  name = _('Walk backward'), category = _('Loadmaster')},
	{kb = key('A'), down = gc.WALK_LEFT,  up = gc.WALK_LEFT_STOP,  name = _('Walk left'),     category = _('Loadmaster')},
	{kb = key('D'), down = gc.WALK_RIGHT, up = gc.WALK_RIGHT_STOP, name = _('Walk right'),    category = _('Loadmaster')},
	{kb = key('Space'), down = gc.WALK_JUMP, name = _('Jump'), category = _('Loadmaster')},
	{kb = key('C'), down = gc.WALK_CROUCH, name = _('Crouch (toggle)'), category = _('Loadmaster')},
	{kb = key('F'), down = gc.WALK_USE, name = _('Sit down (standing by the loadmaster or extra crew seat)'), category = _('Loadmaster')},
	{kb = key('W', {'RShift'}), down = gc.WALK_TOGGLE, name = _('Sit down (back to the loadmaster seat)'), category = _('Loadmaster')},
	{kb = key('1'), down = gc.WALK_SEAT_1, name = _('Occupy Pilot Seat (loadmaster stays standing)'),      category = _('Loadmaster')},
	{kb = key('2'), down = gc.WALK_SEAT_2, name = _('Occupy Copilot Seat (loadmaster stays standing)'),    category = _('Loadmaster')},
	{kb = key('3'), down = gc.WALK_SEAT_3, name = _('Occupy Navigator Seat (loadmaster stays standing)'),  category = _('Loadmaster')},
	{kb = key('4'), down = gc.WALK_SEAT_4, name = _('(Loadmaster is up: seat key 4 does nothing)'),                         category = _('Loadmaster')},
	{kb = key('6'), down = gc.WALK_SEAT_6, name = _('Occupy Extra Crew Seat (loadmaster stays standing)'), category = _('Loadmaster')},
	{kb = key('5'), down = gc.WALK_SEAT_5, name = _('AFCS Panel View (loadmaster stays standing)'),        category = _('Loadmaster')},
}
end
