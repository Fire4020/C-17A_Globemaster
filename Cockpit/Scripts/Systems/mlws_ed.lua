device_timer_dt   = 0.2
need_to_be_closed = true

eyes = {}
eyes[1] = {
	position      = {x = 21.0, y = -1.6, z = 1.2},
	orientation   = {azimuth = math.rad(45), elevation = math.rad(-10)},
	field_of_view = math.rad(120),
}
eyes[2] = {
	position      = {x = 21.0, y = -1.6, z = -1.2},
	orientation   = {azimuth = math.rad(-45), elevation = math.rad(-10)},
	field_of_view = math.rad(120),
}
eyes[3] = {
	position      = {x = -23.0, y = 2.0, z = 0.6},
	orientation   = {azimuth = math.rad(135), elevation = math.rad(-10)},
	field_of_view = math.rad(120),
}
eyes[4] = {
	position      = {x = -23.0, y = 2.0, z = -0.6},
	orientation   = {azimuth = math.rad(-135), elevation = math.rad(-10)},
	field_of_view = math.rad(120),
}

message_legth = 3.0
notify_delta  = 4.0
message_table = {}
for i = 0, 7 do message_table[i] = 0 end
