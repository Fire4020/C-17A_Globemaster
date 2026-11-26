-- MFD brightness (drawn last, over every page): the knob (NIGHT / DAY) and the BRT rocker
dofile(LockOn_Options.common_script_path .. "elements_defs.lua")
MFD_PREFIX  = "mfd_dim"
MFD_PAGE_ID = nil
dofile(LockOn_Options.script_path .. "MFD/indicator/mfd_common.lua")
mfd_dim_layers("MFD_" .. MFD_NUM .. "_DIM", -1.1, 1.1, -1.0, 1.0)
