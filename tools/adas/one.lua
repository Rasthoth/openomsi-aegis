-- aegis_adas1.lua - new driver assist, version with ONE brain: only what is seen right now (bus path, solid things, traffic, people)
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Rasthoth
-- made by tools/build_adas.py from tools/adas/, edit it there
-- it only decides and tells aegis_adas, which does the sound, the brake and the hud. alone it does nothing
-- key: Ctrl+Shift+F8 "that was wrong / missing", keeps the last 15 s in the data folder
-- permissions: storage
local BRAIN = { name = "aegis_adas1", other = "aegis_adas2", n = 1, ref = true }
