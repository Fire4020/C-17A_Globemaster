-- Paperweight's brain - loaded by Paper.dll (src/Brain.cpp) from <mod>/Paper/brain/
require("core")
require("phrases")
require("wheel")
for _i, p in ipairs(wheel_finish()) do log("wheel: " .. p) end

require("tasks.power_up")
require("tasks.lights")
require("tasks.checklists")
require("tasks.reports")
require("tasks.loadmaster_cycleRamp")
require("tasks.loadmaster_rigDrop")
require("tasks.groundcrew_wheelchocks")
