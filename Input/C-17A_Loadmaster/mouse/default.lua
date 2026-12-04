-- C-17A loadmaster, walking (Systems/walk.lua): the mouse
local cscripts = folder .. "../../../Cockpit/Scripts/"
dofile(cscripts .. "devices.lua")
dofile(cscripts .. "command_defs.lua")
return {
keyCommands = {
{down = iCommandCockpitClickModeOnOff, name = _('Force cursor to show on/off'), category = _('General')},
},
axisCommands = {
{combos = {{key = 'MOUSE_X'}}, action = device_commands.Button_391, cockpit_device_id = devices.WALK, name = _('Look left / right (walking)')},
{combos = {{key = 'MOUSE_Y'}}, action = device_commands.Button_392, cockpit_device_id = devices.WALK, name = _('Look up / down (walking)')},
{combos = {{key = 'MOUSE_Z'}}, action = iCommandPlaneZoomView, name = _('Camera Zoom View')},
},
}
