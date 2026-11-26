-- Intercom (devices.INTERCOM, ED class avIntercom)
dofile(LockOn_Options.script_path .. "devices.lua")

local dev = GetSelf()

function post_initialize()
	dev:set_communicator(devices.COMM_RADIO)
	dev:make_setup_for_communicator()
	get_param_handle("C17_INTERCOM_LINK"):set(tostring(dev.link))
end

function SetCommand(command, value)
end

need_to_be_closed = false
