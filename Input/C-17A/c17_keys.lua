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
add({kb = key('Down'),  down = 195, up = 196, name = _('Pitch up (stick back)'),      category = _('Flight Control')})
add({kb = key('Up'),    down = 193, up = 194, name = _('Pitch down (stick forward)'), category = _('Flight Control')})
add({kb = key('Left'),  down = 197, up = 198, name = _('Roll left'),                  category = _('Flight Control')})
add({kb = key('Right'), down = 199, up = 200, name = _('Roll right'),                 category = _('Flight Control')})
add({kb = key('Z'),     down = 201, up = 202, name = _('Rudder left'),                category = _('Flight Control')})
add({kb = key('X'),     down = 203, up = 204, name = _('Rudder right'),               category = _('Flight Control')})
add({kb = key('.', {'RCtrl'}), down = 95, up = 215, name = _('Trim: nose up'),         category = _('Flight Control')})
add({kb = key(';', {'RCtrl'}), down = 96, up = 215, name = _('Trim: nose down'),       category = _('Flight Control')})
add({kb = key(',', {'RCtrl'}), down = 93, up = 215, name = _('Trim: left wing down'),  category = _('Flight Control')})
add({kb = key('/', {'RCtrl'}), down = 94, up = 215, name = _('Trim: right wing down'), category = _('Flight Control')})
add({kb = key('Z', {'RCtrl'}), down = 98, up = 215, name = _('Trim: rudder left'),     category = _('Flight Control')})
add({kb = key('X', {'RCtrl'}), down = 99, up = 215, name = _('Trim: rudder right'),    category = _('Flight Control')})
add({kb = key('T', {'LCtrl'}), down = 97,           name = _('Trim: reset'),           category = _('Flight Control')})
dev(devices.MCD_1, 96, 'Flight director ON/OFF', 'Flight Control')

-- engines
add({kb = key('Num+'), down = 1032, up = 1034, name = _('Throttle increase'), category = _('Engines')})
add({kb = key('Num-'), down = 1033, up = 1034, name = _('Throttle decrease'), category = _('Engines')})
add({kb = key('Home', {'RCtrl'}), down = 309, name = _('Start all engines (needs APU)'), category = _('Engines')})
add({kb = key('End',  {'RCtrl'}), down = 310, name = _('Stop all engines'),              category = _('Engines')})
add({down = 311, name = _('Start engines 1+2'), category = _('Engines')})
add({down = 312, name = _('Start engines 3+4'), category = _('Engines')})
add({down = 313, name = _('Stop engines 1+2'),  category = _('Engines')})
add({down = 314, name = _('Stop engines 3+4'),  category = _('Engines')})
dev(devices.ENGINE_CONTROLS, 118, 'Thrust reversers deploy / stow (toggle)', 'Engines', key('R', {'LShift'}))
dev(devices.ENGINE_CONTROLS, 119, 'Thrust reversers deploy', 'Engines')
dev(devices.ENGINE_CONTROLS, 120, 'Thrust reversers stow', 'Engines')
dev(devices.ENGINE_CONTROLS, 121, 'STBY ENG EPR RTG knob + (MAN)', 'Engines', nil, 1)
dev(devices.ENGINE_CONTROLS, 121, 'STBY ENG EPR RTG knob - (MAN)', 'Engines', nil, -1)

-- gear, flaps, spoilers, AAR door
add({kb = key('G'), down = 68, name = _('Landing gear up/down'), category = _('Systems')})
add({down = 430, name = _('Landing gear up'),   category = _('Systems')})
add({down = 431, name = _('Landing gear down'), category = _('Systems')})
add({kb = key('F'),            down = gc.WALK_USE, name = _('Flaps cycle (UP / 1/2 / 3/4 / FULL); loadmaster / extra crew seat: get up and walk'), category = _('Systems')})
add({down = 72,  name = _('Flaps cycle (UP / 1/2 / 3/4 / FULL), flaps only'), category = _('Systems')})
add({kb = key('F', {'LShift'}), down = 145, name = _('Flaps up one step'),   category = _('Systems')})
add({kb = key('F', {'LCtrl'}),  down = 146, name = _('Flaps down one step'), category = _('Systems')})
dev(devices.FLAP_CONTROL, 1, 'Flap index decrease (lever up, hold = faster)', 'Systems', key('F', {'LAlt', 'LShift'}), -1, true)
dev(devices.FLAP_CONTROL, 1, 'Flap index increase (lever down, hold = faster)', 'Systems', key('F', {'LAlt', 'LCtrl'}), 1, true)
add({kb = key('B'), down = 73,  name = _('Spoilers toggle'),  category = _('Systems')})
add({down = 147, name = _('Spoilers extend'),  category = _('Systems')})
add({down = 148, name = _('Spoilers retract'), category = _('Systems')})
add({kb = key('R'), down = 79, name = _('Air refuel door open / close'), category = _('Systems')})

-- brakes (EFM)
add({kb = key('W'), down = 74, up = 75, name = _('Wheel brakes (both)'), category = _('Ground Control')})
add({down = 962, up = 963, name = _('Wheel brake left (toe brake)'),  category = _('Ground Control')})
add({down = 964, up = 965, name = _('Wheel brake right (toe brake)'), category = _('Ground Control')})
dev(devices.FLAP_CONTROL, 2, 'Parking brake SET/RELEASE (toggle)', 'Ground Control', nil, 2)
dev(devices.FLAP_CONTROL, 2, 'Parking brake SET', 'Ground Control', nil, 1)
dev(devices.FLAP_CONTROL, 2, 'Parking brake RELEASE', 'Ground Control', nil, 0)

-- cargo ramp (DCS canopy command 71)
add({kb = key('B', {'LCtrl'}), down = 71, name = _('Cargo ramp open / close'), category = _('Cargo')})

-- ground crew
add({down = gc.CHOCKS_PLACE,      name = _('Wheel chocks place'),       category = _('Ground Crew')})
add({down = gc.CHOCKS_REMOVE,     name = _('Wheel chocks remove'),      category = _('Ground Crew')})
add({down = gc.COVERS_PLACE,      name = _('Engine covers place'),      category = _('Ground Crew')})
add({down = gc.COVERS_REMOVE,     name = _('Engine covers remove'),     category = _('Ground Crew')})
add({down = gc.EXTPWR_CONNECT,    name = _('External power connect'),    category = _('Ground Crew')})
add({down = gc.EXTPWR_DISCONNECT, name = _('External power disconnect'), category = _('Ground Crew')})
add({down = gc.GNDAIR_CONNECT,    name = _('Ground air supply connect'),    category = _('Ground Crew')})
add({down = gc.GNDAIR_DISCONNECT, name = _('Ground air supply disconnect'), category = _('Ground Crew')})
add({down = gc.GNDAIR_APPLY,      name = _('Ground air supply apply'),      category = _('Ground Crew')})

-- autopilot
dev(devices.AFCSCP, 36, 'Autopilot (AP switch) ON/OFF', 'Autopilot')
dev(devices.AFCSCP, 33, 'Autopilot disconnect (stick button; again: silence)', 'Autopilot')
dev(devices.AFCSCP, 35, 'Autothrottle (ATS switch) ON/OFF', 'Autopilot')
dev(devices.AFCSCP, 34, 'Autothrottle disconnect (throttle button; again: silence)', 'Autopilot')
dev(devices.AFCSCP, 38, 'TOGA (throttle button): go-around; on the ground arms takeoff guidance', 'Autopilot')
dev(devices.AFCSCP, 39, 'APPR PATH SEL knob press: approach path line on / off', 'Autopilot')

-- HUD BRT thumbwheel (not in the model: keys only)
dev(devices.HUD, 3, 'HUD brightness UP', 'HUD', nil, 1, true)
dev(devices.HUD, 4, 'HUD brightness DOWN', 'HUD', nil, 1, true)

-- MFC knobs
for i, p in ipairs({{devices.MFCP_1, 'MFC'}, {devices.MFCP_2, 'MFC 2'}}) do
	dev(p[1], 23, p[2] .. ' MAP/RDR range increase', 'MFC')
	dev(p[1], 24, p[2] .. ' MAP/RDR range decrease', 'MFC')
	dev(p[1], 25, p[2] .. ' SKE/TCAS ring interval increase', 'MFC')
	dev(p[1], 26, p[2] .. ' SKE/TCAS ring interval decrease', 'MFC')
end

-- radar
for i, r in ipairs({
	{1, 'Radar MODE knob clockwise (OFF-TEST-WX-MAP1-MAP2-SKIN L/C/R)'}, {2, 'Radar MODE knob counterclockwise'},
	{3, 'Radar mode WX-MAP1-MAP2 (next)'}, {4, 'Radar mode WX-MAP1-MAP2 (previous)'},
	{5, 'Radar beam PENCIL / FAN'}, {6, 'Radar antenna tilt up'}, {7, 'Radar antenna tilt down'},
	{8, 'Radar gain increase (to AUTO)'}, {9, 'Radar gain decrease'},
	{10, 'Radar STC increase'}, {11, 'Radar STC decrease'}, {12, 'Radar SYS 1 / INOP'},
	{13, 'WX RADAR ACTIVE / STANDBY (emitter control)'},
}) do dev(devices.WXR, r[1], r[2], 'Radar') end

-- IRUs
for n = 1, 4 do dev(devices.IRS, n, 'IRU ' .. n .. ' switch ON/OFF', 'Navigation', nil, -1) end

-- warning system
dev(devices.WACS, 93, 'MASTER CAUTION reset', 'Warning system', nil, 1, true)
dev(devices.WACS, 94, 'MASTER WARNING reset', 'Warning system', nil, 1, true)
dev(devices.WACS, 97, 'WAP CUE RESET', 'Warning system', nil, 1, true)
dev(devices.WACS, 98, 'AURAL SILENCE', 'Warning system', nil, 1, true)
dev(devices.WACS, 92, 'ANN/DIGIT TEST (WACS test, hold)', 'Warning system', nil, 1, true)

-- electrical
for i, s in ipairs({
	{28, -1, 'EMERG PWR switch - OFF'}, {28, 0, 'EMERG PWR switch - AUTO'}, {28, 1, 'EMERG PWR switch - ON'},
	{29, -1, 'DC X TIE switch - OFF'},  {29, 0, 'DC X TIE switch - AUTO'},  {29, 1, 'DC X TIE switch - TIE'},
	{11, 0, 'XFER BUSES switch - OFF'}, {11, 1, 'XFER BUSES switch - NORM'},
}) do dev(devices.ELEC_SYSTEM, s[1], s[3], 'Electrical', nil, s[2]) end

-- pilot CNC
for i, c in ipairs({
	{41, 'CNC LSK COM (COM1 / COM2)'}, {42, 'CNC LSK UHF'}, {43, 'CNC LSK VHF'}, {44, 'CNC LSK HF (HF1 / HF2)'},
	{46, 'CNC LSK NAV (NAV1 / NAV2)'}, {47, 'CNC LSK TAC'}, {48, 'CNC LSK ADF'}, {49, 'CNC LSK IFF'},
	{51, 'CNC XFER'}, {52, 'CNC IDENT'},
	{55, 'CNC Mode Select Key 1'}, {56, 'CNC Mode Select Key 2'}, {57, 'CNC Mode Select Key 3'},
	{58, 'CNC Mode Select Key 4'}, {59, 'CNC Mode Select Key 5'}, {60, 'CNC Mode Select Key 6'},
	{71, 'CNC OFF/BRT up (on)'}, {72, 'CNC OFF/BRT down (hold 1.5 s = off)'},
}) do dev(devices.CNC_LEFT, c[1], c[2], 'CNC', nil, 1, true) end
dev(devices.CNC_LEFT, 61, 'DTC LOAD (load data cartridge)', 'CNC', key('L', {'RAlt'}), 1, true)
for i, c in ipairs({
	{53, 1, 'CNC FREQ outer +'}, {53, -1, 'CNC FREQ outer -'}, {54, 1, 'CNC FREQ inner +'}, {54, -1, 'CNC FREQ inner -'},
	{62, 1, 'CNC CRS outer + (10 deg)'}, {62, -1, 'CNC CRS outer - (10 deg)'},
	{63, 1, 'CNC CRS inner + (1 deg)'}, {63, -1, 'CNC CRS inner - (1 deg)'},
}) do dev(devices.CNC_LEFT, c[1], c[3], 'CNC', nil, c[2]) end

-- countermeasures
dev(devices.CMDS, 1, 'Countermeasures: flare', 'Countermeasures', key('Delete'))
dev(devices.CMDS, 2, 'Countermeasures: chaff', 'Countermeasures', key('Insert'))
dev(devices.CMDS, 3, 'CMDS MWS switch ON/OFF (automatic flares on missile warning)', 'Countermeasures')
dev(devices.IRCM, 1, 'IRCM mode: OFF / STBY / OPERATE (step)', 'Countermeasures')

-- Paper, the AI copilot
add({kb = key('A', {'RShift'}), down = gc.PAPER_TOGGLE, up = gc.PAPER_RELEASE, name = _('Paperweight wheel (open / choose)'), category = _('Paper')})
add({kb = key('Right', {'RShift'}), down = gc.PAPER_NEXT,   name = _('Paperweight wheel next item'),     category = _('Paper')})
add({kb = key('Left', {'RShift'}),  down = gc.PAPER_PREV,   name = _('Paperweight wheel previous item'), category = _('Paper')})
add({kb = key('Up', {'RShift'}),    down = gc.PAPER_SELECT, name = _('Paperweight wheel select'),        category = _('Paper')})
add({kb = key('Down', {'RShift'}),  down = gc.PAPER_BACK,   name = _('Paperweight wheel back'),          category = _('Paper')})
for i = 1, 8 do add({down = gc['PAPER_ITEM_' .. i], name = _('Paperweight wheel choose ' .. i), category = _('Paper')}) end
add({down = gc.PAPER_HEAD,   name = _('Paperweight wheel head selection on/off'), category = _('Paper')})
add({down = gc.PAPER_RELOAD, name = _('Paperweight reload brain (scripts)'),      category = _('Paper')})

-- the walking loadmaster
add({kb = key('W', {'RShift'}), down = gc.WALK_TOGGLE, name = _('Loadmaster: get up and walk (loadmaster or extra crew seat)'), category = _('Loadmaster')})

-- night vision goggles
if E.nvg then
	add({kb = key('H', {'RShift'}), down = E.nvg, once = true, name = _('Night vision goggles on / off'), category = _('Night Vision')})
end
if E.nvg_up and E.nvg_down then
	add({kb = key('H', {'RShift', 'RCtrl'}), pressed = E.nvg_up,   once = true, name = _('Night vision goggles gain up'),   category = _('Night Vision')})
	add({kb = key('H', {'RShift', 'RAlt'}),  pressed = E.nvg_down, once = true, name = _('Night vision goggles gain down'), category = _('Night Vision')})
end

-- crew seats
for n, nm in ipairs({'Pilot', 'Copilot', 'Navigator', 'Loadmaster', 'AFCS Panel View', 'Extra Crew'}) do
	if n == 4 and gc.WALK_LM_SEAT then
		add({kb = key(tostring(n)), down = gc.WALK_LM_SEAT, name = _('Occupy ' .. nm .. ' Seat'), category = _('Crew Control')})
	else
		add({kb = key(tostring(n)), down = E.seat, value_down = n, name = _('Occupy ' .. nm .. ' Seat'), category = _('Crew Control')})
	end
end

return K
end
