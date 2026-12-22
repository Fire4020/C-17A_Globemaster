return function(E)
local _, devices, dc, gc = E._, E.devices, E.dc, E.gc
local K = {}
local function add(t) K[#K + 1] = t end
local function dev(device, n, name, cat, kb, value_down, hold)
	local t = {down = dc["Button_" .. n], value_down = value_down or 1, cockpit_device_id = device,
	           name = _(name), category = _(cat), kb = kb}
	if hold then t.up = t.down; t.value_up = 0 end
	add(t)
end
local function key(k, mods) return {{key = k, reformers = mods}} end

-- flight controls (EFM)

add({kb = key('Down'),  down = 195, up = 196, name = _('Pitch Up'),      category = _('Flight Control')})
add({kb = key('Up'),    down = 193, up = 194, name = _('Pitch Down'), category = _('Flight Control')})
add({kb = key('Left'),  down = 197, up = 198, name = _('Roll Left'),                  category = _('Flight Control')})
add({kb = key('Right'), down = 199, up = 200, name = _('Roll Right'),                 category = _('Flight Control')})
add({kb = key('Z'),     down = 201, up = 202, name = _('Rudder Left'),                category = _('Flight Control')})
add({kb = key('X'),     down = 203, up = 204, name = _('Rudder Right'),               category = _('Flight Control')})
add({kb = key('.', {'RCtrl'}), down = 95, up = 215, name = _('Trim Nose Up'),         category = _('Flight Control')})
add({kb = key(';', {'RCtrl'}), down = 96, up = 215, name = _('Trim Nose Down'),       category = _('Flight Control')})
add({kb = key(',', {'RCtrl'}), down = 93, up = 215, name = _('Trim Left Wing Down'),  category = _('Flight Control')})
add({kb = key('/', {'RCtrl'}), down = 94, up = 215, name = _('Trim Right Wing Down'), category = _('Flight Control')})
add({kb = key('Z', {'RCtrl'}), down = 98, up = 215, name = _('Trim Rudder Left'),     category = _('Flight Control')})
add({kb = key('X', {'RCtrl'}), down = 99, up = 215, name = _('Trim Rudder Right'),    category = _('Flight Control')})
add({kb = key('T', {'LCtrl'}), down = 97,           name = _('Trim Reset'),           category = _('Flight Control')})
dev(devices.MCD_1, 96, 'Flight Director On/Off', 'Autopilot')

add({kb = key('Num+'), down = 1032, up = 1034, name = _('Throttle Increase'), category = _('Engines')})
add({kb = key('Num-'), down = 1033, up = 1034, name = _('Throttle Decrease'), category = _('Engines')})
add({kb = key('Home', {'RCtrl'}), down = 309, name = _('Engines Start'), category = _('Engines')})
add({kb = key('End',  {'RCtrl'}), down = 310, name = _('Engines Stop'),              category = _('Engines')})
add({down = 311, name = _('Engines 1/2 Start'), category = _('Engines')})
add({down = 312, name = _('Engines 3/4 Start'), category = _('Engines')})
add({down = 313, name = _('Engines 1/2 Stop'),  category = _('Engines')})
add({down = 314, name = _('Engines 3/4 Stop'),  category = _('Engines')})
dev(devices.ENGINE_CONTROLS, 118, 'Thrust Reversers Deploy/Stow', 'Engines', key('R', {'LShift'}))
dev(devices.ENGINE_CONTROLS, 119, 'Thrust Reversers Deploy', 'Engines')
dev(devices.ENGINE_CONTROLS, 120, 'Thrust Reversers Stow', 'Engines')
dev(devices.ENGINE_CONTROLS, 121, 'STBY ENG EPR RTG Knob - Increase', 'Engines', nil, 1)
dev(devices.ENGINE_CONTROLS, 121, 'STBY ENG EPR RTG Knob - Decrease', 'Engines', nil, -1)

add({kb = key('G'), down = 68, name = _('Landing Gear Up/Down'), category = _('Systems')})
add({down = 430, name = _('Landing Gear Up'),   category = _('Systems')})
add({down = 431, name = _('Landing Gear Down'), category = _('Systems')})
add({kb = key('F'),            down = gc.WALK_USE, name = _('Flaps Cycle / Loadmaster Stand Up'), category = _('Systems')})
add({down = 72,  name = _('Flaps Cycle'), category = _('Systems')})
add({kb = key('F', {'LShift'}), down = 145, name = _('Flaps Up'),   category = _('Systems')})
add({kb = key('F', {'LCtrl'}),  down = 146, name = _('Flaps Down'), category = _('Systems')})
dev(devices.FLAP_CONTROL, 1, 'FLAP INDEX Switch - Up', 'Systems', key('F', {'LAlt', 'LShift'}), -1, true)
dev(devices.FLAP_CONTROL, 1, 'FLAP INDEX Switch - Down', 'Systems', key('F', {'LAlt', 'LCtrl'}), 1, true)
add({kb = key('B'), down = 73,  name = _('Spoilers Extend/Retract'),  category = _('Systems')})
add({down = 147, name = _('Spoilers Extend'),  category = _('Systems')})
add({down = 148, name = _('Spoilers Retract'), category = _('Systems')})
add({kb = key('R'), down = 79, name = _('Air Refueling Door Open/Close'), category = _('Systems')})

add({kb = key('W'), down = 74, up = 75, name = _('Wheel Brakes'), category = _('Brakes')})
add({down = 962, up = 963, name = _('Wheel Brake Left'),  category = _('Brakes')})
add({down = 964, up = 965, name = _('Wheel Brake Right'), category = _('Brakes')})
dev(devices.FLAP_CONTROL, 2, 'Parking Brake Set/Release', 'Brakes', nil, 2)
dev(devices.FLAP_CONTROL, 2, 'Parking Brake Set', 'Brakes', nil, 1)
dev(devices.FLAP_CONTROL, 2, 'Parking Brake Release', 'Brakes', nil, 0)

add({kb = key('B', {'LCtrl'}), down = 71, name = _('Cargo Ramp Open/Close'), category = _('Doors')})

add({down = gc.CHOCKS_PLACE,      name = _('Wheel Chocks - Place'),       category = _('Ground Crew')})
add({down = gc.CHOCKS_REMOVE,     name = _('Wheel Chocks - Remove'),      category = _('Ground Crew')})
add({down = gc.COVERS_PLACE,      name = _('Engine Covers - Place'),      category = _('Ground Crew')})
add({down = gc.COVERS_REMOVE,     name = _('Engine Covers - Remove'),     category = _('Ground Crew')})
add({down = gc.EXTPWR_CONNECT,    name = _('External Power - Connect'),    category = _('Ground Crew')})
add({down = gc.EXTPWR_DISCONNECT, name = _('External Power - Disconnect'), category = _('Ground Crew')})
add({down = gc.GNDAIR_CONNECT,    name = _('Ground Air - Connect'),    category = _('Ground Crew')})
add({down = gc.GNDAIR_DISCONNECT, name = _('Ground Air - Disconnect'), category = _('Ground Crew')})
add({down = gc.GNDAIR_APPLY,      name = _('Ground Air - Apply'),      category = _('Ground Crew')})

dev(devices.AFCSCP, 36, 'Autopilot On/Off', 'Autopilot')
dev(devices.AFCSCP, 33, 'Autopilot Disconnect', 'Autopilot')
dev(devices.AFCSCP, 35, 'Autothrottle On/Off', 'Autopilot')
dev(devices.AFCSCP, 34, 'Autothrottle Disconnect', 'Autopilot')
dev(devices.AFCSCP, 38, 'TOGA', 'Autopilot')
dev(devices.AFCSCP, 39, 'APPR PATH SEL Knob - Press', 'Autopilot')

dev(devices.HUD, 3, 'HUD Brightness Increase', 'HUD', nil, 1, true)
dev(devices.HUD, 4, 'HUD Brightness Decrease', 'HUD', nil, 1, true)

for i, p in ipairs({{devices.MFCP_1, 'MFC 1'}, {devices.MFCP_2, 'MFC 2'}}) do
	dev(p[1], 23, p[2] .. ' Range Increase', 'MFC')
	dev(p[1], 24, p[2] .. ' Range Decrease', 'MFC')
	dev(p[1], 25, p[2] .. ' Range Rings Increase', 'MFC')
	dev(p[1], 26, p[2] .. ' Range Rings Decrease', 'MFC')
end

-- radar
for i, r in ipairs({
	{1, 'Radar MODE Knob - CW'}, {2, 'Radar MODE Knob - CCW'},
	{3, 'Radar Mode Next'}, {4, 'Radar Mode Previous'},
	{5, 'Radar Beam PENCIL/FAN'}, {6, 'Radar Tilt Up'}, {7, 'Radar Tilt Down'},
	{8, 'Radar Gain Increase'}, {9, 'Radar Gain Decrease'},
	{10, 'Radar STC Increase'}, {11, 'Radar STC Decrease'}, {12, 'Radar SYS 1/INOP'},
	{13, 'Radar ACTIVE/STANDBY'},
}) do dev(devices.WXR, r[1], r[2], 'Radar') end

-- IRUs

for n = 1, 4 do dev(devices.IRS, n, 'IRU ' .. n .. ' Switch - ON/OFF', 'Navigation', nil, -1) end

dev(devices.WACS, 93, 'Master Caution Reset', 'Warning System', nil, 1, true)
dev(devices.WACS, 94, 'Master Warning Reset', 'Warning System', nil, 1, true)
dev(devices.WACS, 97, 'CUE RESET', 'Warning System', nil, 1, true)
dev(devices.WACS, 98, 'AURAL SILENCE', 'Warning System', nil, 1, true)
dev(devices.WACS, 92, 'ANN/DIGIT TEST', 'Warning System', nil, 1, true)

for n = 1, 4 do dev(devices.FIRE_DETECTION, 95 + n, 'FIRE ' .. n .. ' PULL Handle - Rotate Left (Agent A)', 'Fire Protection') end
for n = 1, 4 do dev(devices.FIRE_DETECTION, 99 + n, 'FIRE ' .. n .. ' PULL Handle - Rotate Right (Agent B)', 'Fire Protection') end

-- electrical
for i, s in ipairs({
	{28, -1, 'EMERG PWR Switch - OFF'}, {28, 0, 'EMERG PWR Switch - AUTO'}, {28, 1, 'EMERG PWR Switch - ON'},
	{29, -1, 'DC X TIE Switch - OFF'},  {29, 0, 'DC X TIE Switch - AUTO'},  {29, 1, 'DC X TIE Switch - TIE'},
	{11, 0, 'XFER BUSES Switch - OFF'}, {11, 1, 'XFER BUSES Switch - NORM'},
}) do dev(devices.ELEC_SYSTEM, s[1], s[3], 'Electrical', nil, s[2]) end

-- pilot CNC
for i, c in ipairs({
	{41, 'CNC LSK COM'}, {42, 'CNC LSK UHF'}, {43, 'CNC LSK VHF'}, {44, 'CNC LSK HF'},
	{46, 'CNC LSK NAV'}, {47, 'CNC LSK TAC'}, {48, 'CNC LSK ADF'}, {49, 'CNC LSK IFF'},
	{51, 'CNC XFER'}, {52, 'CNC IDENT'},
	{55, 'CNC Mode Select Key 1'}, {56, 'CNC Mode Select Key 2'}, {57, 'CNC Mode Select Key 3'},
	{58, 'CNC Mode Select Key 4'}, {59, 'CNC Mode Select Key 5'}, {60, 'CNC Mode Select Key 6'},
	{71, 'CNC OFF/BRT Knob - Increase'}, {72, 'CNC OFF/BRT Knob - Decrease'},
}) do dev(devices.CNC_LEFT, c[1], c[2], 'CNC', nil, 1, true) end
dev(devices.CNC_LEFT, 61, 'DTC Load', 'CNC', key('L', {'RAlt'}), 1, true)
for i, c in ipairs({
	{53, 1, 'CNC FREQ Outer Knob - Increase'}, {53, -1, 'CNC FREQ Outer Knob - Decrease'}, {54, 1, 'CNC FREQ Inner Knob - Increase'}, {54, -1, 'CNC FREQ Inner Knob - Decrease'},
	{62, 1, 'CNC CRS Outer Knob - Increase'}, {62, -1, 'CNC CRS Outer Knob - Decrease'},
	{63, 1, 'CNC CRS Inner Knob - Increase'}, {63, -1, 'CNC CRS Inner Knob - Decrease'},
}) do dev(devices.CNC_LEFT, c[1], c[3], 'CNC', nil, c[2]) end

-- countermeasures

dev(devices.CMDS, 1, 'Flare Dispense', 'Countermeasures', key('Delete'))
dev(devices.CMDS, 2, 'Chaff Dispense', 'Countermeasures', key('Insert'))
dev(devices.CMDS, 3, 'CMDS MWS Switch - ON/OFF', 'Countermeasures')
dev(devices.IRCM, 1, 'IRCM Mode Step', 'Countermeasures')

add({kb = key('A', {'RShift'}), down = gc.PAPER_TOGGLE, up = gc.PAPER_RELEASE, name = _('Paperweight Wheel'), category = _('Paperweight')})
add({kb = key('Right', {'RShift'}), down = gc.PAPER_NEXT,   name = _('Paperweight Wheel Next'),     category = _('Paperweight')})
add({kb = key('Left', {'RShift'}),  down = gc.PAPER_PREV,   name = _('Paperweight Wheel Previous'), category = _('Paperweight')})
add({kb = key('Up', {'RShift'}),    down = gc.PAPER_SELECT, name = _('Paperweight Wheel Select'),        category = _('Paperweight')})
add({kb = key('Down', {'RShift'}),  down = gc.PAPER_BACK,   name = _('Paperweight Wheel Back'),          category = _('Paperweight')})
for i = 1, 8 do add({down = gc['PAPER_ITEM_' .. i], name = _('Paperweight Wheel Item ' .. i), category = _('Paperweight')}) end
add({down = gc.PAPER_HEAD,   name = _('Paperweight Wheel Head Selection On/Off'), category = _('Paperweight')})
add({down = gc.PAPER_RELOAD, name = _('Paperweight Reload Scripts'),      category = _('Paperweight')})

add({kb = key('W', {'RShift'}), down = gc.WALK_TOGGLE, name = _('Loadmaster Stand Up'), category = _('Loadmaster')})

-- night vision goggles
if E.nvg then
	add({kb = key('H', {'RShift'}), down = E.nvg, once = true, name = _('Night Vision Goggles'), category = _('General')})
end
if E.nvg_up and E.nvg_down then
	add({kb = key('H', {'RShift', 'RCtrl'}), pressed = E.nvg_up,   once = true, name = _('Night Vision Goggles Gain Up'),   category = _('General')})
	add({kb = key('H', {'RShift', 'RAlt'}),  pressed = E.nvg_down, once = true, name = _('Night Vision Goggles Gain Down'), category = _('General')})
end

-- crew seats
for n, nm in ipairs({'Pilot', 'Copilot', 'Navigator', 'Loadmaster', 'AFCS Panel View', 'Extra Crew'}) do
	if n == 4 and gc.WALK_LM_SEAT then
		add({kb = key(tostring(n)), down = gc.WALK_LM_SEAT, name = _('Occupy ' .. nm .. ' Seat'), category = _('Crew Control')})
	else
		add({kb = key(tostring(n)), down = E.seat, value_down = n, name = _(n == 5 and nm or 'Occupy ' .. nm .. ' Seat'), category = _(n == 5 and 'View Cockpit' or 'Crew Control')})
	end
end

return K
end
