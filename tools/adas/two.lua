-- aegis_adas2.lua - new driver assist, version with TWO brains: the same fast eyes as aegis_adas1 plus the foresight of the cockpit
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Rasthoth
-- made by tools/build_adas.py from tools/adas/, edit it there
-- it only decides and tells aegis_adas, which does the sound, the brake and the hud. alone it does nothing
-- the foresight knows the lanes of the map. without it this version does the same as the one with one brain
-- permissions: storage, network_local (this computer only)
local BRAIN = { name = "aegis_adas2", n = 2 }
