-- aegis_dispatch.lua - bridge from the game to the dispatch server, plus the radio card
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Rasthoth
-- never writes to the bus. the only thing it changes in the world: a vehicle you remove on the web map
-- permissions: network_local, storage, ui, audio, traffic_write
-- udp: 127.0.0.1:19850 server.py, 127.0.0.1:19870 cockpit (own quota)
-- if a port is taken the server / cockpit picks the next free one and tells us (server.json, "cockpit" message)
-- key: End mutes/unmutes the radio card and sound

local math_abs   = math.abs
local math_atan2 = math.atan2 or math.atan
local math_floor = math.floor
local math_huge  = math.huge
local math_max   = math.max
local math_min   = math.min
local math_pi    = math.pi
local str_fmt    = string.format
local tbl_concat = table.concat

local RAD2DEG      = 180.0 / math_pi
local G_ACCEL      = 9.80665
local RPM_R_TO_KMH = (2.0 * math_pi / 60.0) * 3.6

-- lang:begin (made by tools/build_lang.py, edit lang/strings.txt instead)
local I18N = { cur = "en", list = { "en", "tr", "de", "pl", "cs", "hu", "fr", "ru" }, name = { en = "English", tr = "Türkçe", de = "Deutsch", pl = "Polski", cs = "Čeština", hu = "Magyar", fr = "Français", ru = "Русский" },
  dec = { en = ".", tr = ",", de = ",", pl = ",", cs = ",", hu = ",", fr = ",", ru = "," },
  game = { ENG = "en", TUR = "tr", DEU = "de", GER = "de", POL = "pl", CZE = "cs", CES = "cs", HUN = "hu", FRA = "fr", FRE = "fr", RUS = "ru" },
  t = {
    tr = { ["All warning sounds are off"] = "Bütün uyarı sesleri kapalı", ["On"] = "Açık", ["Off"] = "Kapalı", ["Hard braking %.1f m/s² (%.0f km/h)"] = "Sert fren %.1f m/s² (%.0f km/h)", ["High side force %.2fG (%.0f km/h)"] = "Yüksek yanal G %.2fG (%.0f km/h)", ["Crash recorded (%.1f kJ)"] = "Çarpışma kaydedildi (%.1f kJ)", ["TECHNICAL"] = "TEKNİK", ["TRANSFER"] = "AKTARMA", ["TRAFFIC"] = "TRAFİK", ["PACE"] = "TEMPO", ["TIMETABLE"] = "TARİFE", ["BRIEFING"] = "BRİFİNG", ["RADIO · %s"] = "TELSİZ · %s", ["DISPATCH"] = "LEITSTELLE", ["Crash: %.1f kJ (%.1f km/h)"] = "Çarpışma: %.1f kJ (%.1f km/h)", ["Red light violation detected"] = "Kırmızı ışık ihlali tespit edildi", ["Stop arrival: %s%s"] = "Durak varış: %s%s", [" · %.1fs stop time"] = " · %.1fs dwell", ["Stop departure: %s%s%s"] = "Durak kalkış: %s%s%s", ["Muted"] = "Sessize alındı", ["Dispatch radio"] = "Telsiz", ["Mute / unmute dispatch radio"] = "Telsizi sessize al / aç", ["Voice of the dispatcher"] = "Telsiz konuşması", ["Chime for messages without a voice"] = "Konuşmasız telsiz mesajının zili" },
    de = { ["All warning sounds are off"] = "Alle Warntöne sind aus", ["On"] = "An", ["Off"] = "Aus", ["Hard braking %.1f m/s² (%.0f km/h)"] = "Starke Bremsung %.1f m/s² (%.0f km/h)", ["High side force %.2fG (%.0f km/h)"] = "Hohe Querkraft %.2fG (%.0f km/h)", ["Crash recorded (%.1f kJ)"] = "Unfall erfasst (%.1f kJ)", ["TECHNICAL"] = "TECHNIK", ["TRANSFER"] = "ANSCHLUSS", ["TRAFFIC"] = "VERKEHR", ["PACE"] = "TEMPO", ["TIMETABLE"] = "FAHRPLAN", ["BRIEFING"] = "INFO", ["RADIO · %s"] = "FUNK · %s", ["DISPATCH"] = "LEITSTELLE", ["Crash: %.1f kJ (%.1f km/h)"] = "Unfall: %.1f kJ (%.1f km/h)", ["Red light violation detected"] = "Rotlichtverstoß erkannt", ["Stop arrival: %s%s"] = "Ankunft Halt: %s%s", [" · %.1fs stop time"] = " · %.1fs Haltezeit", ["Stop departure: %s%s%s"] = "Abfahrt Halt: %s%s%s", ["Muted"] = "Stumm", ["Dispatch radio"] = "Funk", ["Mute / unmute dispatch radio"] = "Funk stumm / laut", ["Voice of the dispatcher"] = "Stimme der Leitstelle", ["Chime for messages without a voice"] = "Gong bei Meldungen ohne Stimme" },
    pl = { ["All warning sounds are off"] = "Wszystkie dźwięki ostrzeżeń są wyłączone", ["On"] = "Wł.", ["Off"] = "Wył.", ["Hard braking %.1f m/s² (%.0f km/h)"] = "Ostre hamowanie %.1f m/s² (%.0f km/h)", ["High side force %.2fG (%.0f km/h)"] = "Duże przeciążenie boczne %.2fG (%.0f km/h)", ["Crash recorded (%.1f kJ)"] = "Zarejestrowano kolizję (%.1f kJ)", ["TECHNICAL"] = "TECHNIKA", ["TRANSFER"] = "PRZESIADKA", ["TRAFFIC"] = "RUCH", ["PACE"] = "TEMPO", ["TIMETABLE"] = "ROZKŁAD", ["BRIEFING"] = "INFORMACJA", ["DISPATCH"] = "DYSPOZYTOR", ["Crash: %.1f kJ (%.1f km/h)"] = "Kolizja: %.1f kJ (%.1f km/h)", ["Red light violation detected"] = "Wykryto przejazd na czerwonym", ["Stop arrival: %s%s"] = "Przyjazd na przystanek: %s%s", [" · %.1fs stop time"] = " · postój %.1fs", ["Stop departure: %s%s%s"] = "Odjazd z przystanku: %s%s%s", ["Muted"] = "Wyciszono", ["Dispatch radio"] = "Radiotelefon", ["Mute / unmute dispatch radio"] = "Wycisz / włącz radiotelefon", ["Voice of the dispatcher"] = "Głos dyspozytora", ["Chime for messages without a voice"] = "Gong komunikatów bez głosu" },
    cs = { ["All warning sounds are off"] = "Všechny varovné zvuky jsou vypnuté", ["On"] = "Zapnuto", ["Off"] = "Vypnuto", ["Hard braking %.1f m/s² (%.0f km/h)"] = "Prudké brzdění %.1f m/s² (%.0f km/h)", ["High side force %.2fG (%.0f km/h)"] = "Velké boční přetížení %.2fG (%.0f km/h)", ["Crash recorded (%.1f kJ)"] = "Zaznamenána srážka (%.1f kJ)", ["TECHNICAL"] = "TECHNIKA", ["TRANSFER"] = "PŘESTUP", ["TRAFFIC"] = "DOPRAVA", ["PACE"] = "TEMPO", ["TIMETABLE"] = "JÍZDNÍ ŘÁD", ["BRIEFING"] = "INFORMACE", ["RADIO · %s"] = "VYSÍLAČKA · %s", ["DISPATCH"] = "DISPEČINK", ["Crash: %.1f kJ (%.1f km/h)"] = "Srážka: %.1f kJ (%.1f km/h)", ["Red light violation detected"] = "Zjištěna jízda na červenou", ["Stop arrival: %s%s"] = "Příjezd na zastávku: %s%s", [" · %.1fs stop time"] = " · stání %.1fs", ["Stop departure: %s%s%s"] = "Odjezd ze zastávky: %s%s%s", ["Muted"] = "Ztlumeno", ["Dispatch radio"] = "Vysílačka", ["Mute / unmute dispatch radio"] = "Ztlumit / zapnout vysílačku", ["Voice of the dispatcher"] = "Hlas dispečera", ["Chime for messages without a voice"] = "Gong u zpráv bez hlasu" },
    hu = { ["All warning sounds are off"] = "Minden figyelmeztető hang ki van kapcsolva", ["On"] = "Be", ["Off"] = "Ki", ["Hard braking %.1f m/s² (%.0f km/h)"] = "Erős fékezés %.1f m/s² (%.0f km/h)", ["High side force %.2fG (%.0f km/h)"] = "Nagy oldalerő %.2fG (%.0f km/h)", ["Crash recorded (%.1f kJ)"] = "Ütközés rögzítve (%.1f kJ)", ["TECHNICAL"] = "MŰSZAKI", ["TRANSFER"] = "ÁTSZÁLLÁS", ["TRAFFIC"] = "FORGALOM", ["PACE"] = "TEMPÓ", ["TIMETABLE"] = "MENETREND", ["BRIEFING"] = "TÁJÉKOZTATÓ", ["RADIO · %s"] = "RÁDIÓ · %s", ["DISPATCH"] = "DISZPÉCSER", ["Crash: %.1f kJ (%.1f km/h)"] = "Ütközés: %.1f kJ (%.1f km/h)", ["Red light violation detected"] = "Áthajtás a piroson", ["Stop arrival: %s%s"] = "Érkezés: %s%s", [" · %.1fs stop time"] = " · %.1fs állás", ["Stop departure: %s%s%s"] = "Indulás: %s%s%s", ["Muted"] = "Némítva", ["Dispatch radio"] = "Diszpécserrádió", ["Mute / unmute dispatch radio"] = "Rádió némítása / visszakapcsolása", ["Voice of the dispatcher"] = "A diszpécser hangja", ["Chime for messages without a voice"] = "Gong a hang nélküli üzenetnél" },
    fr = { ["All warning sounds are off"] = "Tous les sons d'alerte sont coupés", ["On"] = "Allumé", ["Off"] = "Éteint", ["Hard braking %.1f m/s² (%.0f km/h)"] = "Freinage fort %.1f m/s² (%.0f km/h)", ["High side force %.2fG (%.0f km/h)"] = "Force latérale élevée %.2fG (%.0f km/h)", ["Crash recorded (%.1f kJ)"] = "Collision enregistrée (%.1f kJ)", ["TECHNICAL"] = "TECHNIQUE", ["TRANSFER"] = "CORRESPONDANCE", ["TRAFFIC"] = "TRAFIC", ["PACE"] = "RYTHME", ["TIMETABLE"] = "HORAIRE", ["BRIEFING"] = "INFO", ["DISPATCH"] = "RÉGULATION", ["Crash: %.1f kJ (%.1f km/h)"] = "Collision : %.1f kJ (%.1f km/h)", ["Red light violation detected"] = "Feu rouge grillé détecté", ["Stop arrival: %s%s"] = "Arrivée à l'arrêt : %s%s", [" · %.1fs stop time"] = " · %.1fs d'arrêt", ["Stop departure: %s%s%s"] = "Départ de l'arrêt : %s%s%s", ["Muted"] = "Muet", ["Dispatch radio"] = "Radio de service", ["Mute / unmute dispatch radio"] = "Couper / rétablir la radio", ["Voice of the dispatcher"] = "Voix du régulateur", ["Chime for messages without a voice"] = "Carillon des messages sans voix" },
    ru = { ["All warning sounds are off"] = "Все звуки предупреждений выключены", ["On"] = "Вкл.", ["Off"] = "Выкл.", ["Hard braking %.1f m/s² (%.0f km/h)"] = "Резкое торможение %.1f m/s² (%.0f km/h)", ["High side force %.2fG (%.0f km/h)"] = "Боковая перегрузка %.2fG (%.0f km/h)", ["Crash recorded (%.1f kJ)"] = "Столкновение (%.1f kJ)", ["TECHNICAL"] = "ТЕХНИКА", ["TRANSFER"] = "ПЕРЕСАДКА", ["TRAFFIC"] = "ДВИЖЕНИЕ", ["PACE"] = "ТЕМП", ["TIMETABLE"] = "ГРАФИК", ["BRIEFING"] = "ИНФО", ["RADIO · %s"] = "РАЦИЯ · %s", ["DISPATCH"] = "ДИСПЕТЧЕР", ["%ds"] = "%dс", ["Crash: %.1f kJ (%.1f km/h)"] = "Столкновение: %.1f kJ (%.1f km/h)", ["Red light violation detected"] = "Проезд на красный свет", ["Stop arrival: %s%s"] = "Прибытие: %s%s", [" · %.1fs stop time"] = " · стоянка %.1fс", ["Stop departure: %s%s%s"] = "Отправление: %s%s%s", ["Muted"] = "Без звука", ["Dispatch radio"] = "Рация", ["Mute / unmute dispatch radio"] = "Рация без звука / со звуком", ["Voice of the dispatcher"] = "Голос диспетчера", ["Chime for messages without a voice"] = "Сигнал для сообщений без голоса" },
  } }
-- text in the current language, extra values go into it like string.format
local function T(key, ...)
  local s = I18N.t[I18N.cur]
  s = s and s[key] or key
  if select("#", ...) > 0 then return string.format(s, ...) end
  return s
end
-- decimal sign of the language
function I18N.num(s)
  local d = I18N.dec[I18N.cur]
  if d == "." then return s end
  return (string.gsub(s, "%.", d))
end
-- change the language, true if it is a new one
function I18N.set(code)
  if type(code) ~= "string" or code == I18N.cur or I18N.name[code] == nil then return false end
  I18N.cur = code
  return true
end
-- language of the game, english if we dont have it
function I18N.of_game()
  if not omsi or type(omsi.game) ~= "table" or type(omsi.game.settings) ~= "function" then return "en" end
  local ok, s = pcall(omsi.game.settings)
  if not ok or type(s) ~= "table" then return "en" end
  for _, v in ipairs({ s.ui_language or "", s.language or "" }) do
    local c = I18N.game[string.upper(string.sub(tostring(v), 1, 3))] or string.lower(string.sub(tostring(v), 1, 2))
    if I18N.name[c] ~= nil and v ~= "" then return c end
  end
  return "en"
end
-- message from aegis_settings, true if the language changed
function I18N.hear(topic, data)
  return topic == "aegis_lang" and type(data) == "table" and I18N.set(data.lang)
end
I18N.set(I18N.of_game())
-- lang:end
-- keys:begin (made by tools/build_lang.py, edit tools/keys.lua instead)
-- every shortcut goes through HK.add, so the player can change it in the settings menu (aegis_settings.lua)
local HK = { list = {}, hold = -1, changed = nil }
-- "Ctrl+KeyR" -> "Ctrl+R", the way people read it
HK.sign = { Minus = "-", Equal = "=", BracketLeft = "[", BracketRight = "]", Semicolon = ";", Quote = "'", Comma = ",",
  Period = ".", Slash = "/", Backslash = "\\", Backquote = "`", IntlBackslash = "<", Enter = "Enter", ArrowUp = "↑",
  ArrowDown = "↓", ArrowLeft = "←", ArrowRight = "→", NumpadAdd = "Num +", NumpadSubtract = "Num -", NumpadMultiply = "Num *",
  NumpadDivide = "Num /", NumpadDecimal = "Num .", NumpadEnter = "Num Enter", PageUp = "Page Up", PageDown = "Page Down" }
function HK.label(key)
  if type(key) ~= "string" or key == "" then return "–" end
  local mods, name = string.match(key, "^(.*%+)([^%+]+)$")
  name = name or key
  name = HK.sign[name] or string.gsub(string.gsub(string.gsub(name, "^Key(%u)$", "%1"), "^Digit(%d)$", "%1"), "^Numpad(%d)$", "Num %1")
  return (mods or "") .. name
end
-- label of one action of this plugin
function HK.of(id)
  for _, a in ipairs(HK.list) do
    if a.id == id then return HK.label(a.key) end
  end
  return "–"
end
function HK.now()
  local ok, t = pcall(function() return omsi.util.now() end)
  return ok and tonumber(t) or 0
end
-- tell the game about the key of an action, the old one stops working
function HK.hook(a)
  a.gen = (a.gen or 0) + 1
  local gen = a.gen
  if a.hid ~= nil and type(omsi.cancel) == "function" then pcall(omsi.cancel, a.hid) end
  a.hid = nil
  if a.key == "" or not omsi or type(omsi.input) ~= "table" or type(omsi.input.hotkey) ~= "function" then return end
  local ok, hid = pcall(omsi.input.hotkey, a.key, function()
    -- old key, or the settings menu is waiting for a new key right now
    if a.gen ~= gen or HK.now() < HK.hold then return end
    a.fn()
  end)
  if ok then
    a.hid = hid
  elseif type(omsi.warn) == "function" then
    pcall(omsi.warn, "[aegis] hotkey failed (" .. a.key .. "): " .. tostring(hid))
  end
end
-- new action: id for the settings file, group (1 cockpit, 2 assistants, 3 climate, 4 music, 5 warning sounds), default key, text, function
function HK.add(id, group, key, text, fn)
  local a = { id = id, group = group, key = key, def = key, text = text, fn = fn }
  HK.list[#HK.list + 1] = a
  HK.hook(a)
end
-- use the keys the player picked, all others go back to the default
function HK.apply(set)
  local new = false
  for _, a in ipairs(HK.list) do
    local k = set[a.id]
    if type(k) ~= "string" then k = a.def end
    if k ~= a.key then
      a.key, new = k, true
      HK.hook(a)
    end
  end
  if new and HK.changed then pcall(HK.changed) end
end
function HK.rows()
  local out = {}
  for i, a in ipairs(HK.list) do
    out[i] = { id = a.id, group = a.group, key = a.key, def = a.def, text = T(a.text) }
  end
  return out
end
-- the settings menu sends the keys every 2 s, the shortcut card only asks. both get our list back
function HK.listen()
  if not omsi or type(omsi.on) ~= "function" then return end
  pcall(omsi.on, "message", function(from, topic, data)
    if topic ~= "aegis_hotkeys" and topic ~= "aegis_hotkeys_ask" then return end
    if topic == "aegis_hotkeys" and type(data) == "table" then
      HK.hold = data.pause == true and HK.now() + 3.0 or -1
      if type(data.set) == "table" then HK.apply(data.set) end
    end
    if type(omsi.plugin) == "table" and type(omsi.plugin.send) == "function" then
      pcall(omsi.plugin.send, from, "aegis_actions", { list = HK.rows() })
    end
  end)
end
-- keys:end
-- sounds:begin (made by tools/build_lang.py, edit tools/sounds.lua instead)
-- every warning sound goes through HK.snd, so the player can switch each of them on the sounds page of the settings menu
HK.snd = { list = {}, by = {}, off = {}, mute = false, file = "sounds.txt" }
-- may this sound be heard
function HK.snd.on(id)
  local s = HK.snd.by[id]
  if HK.snd.mute or s == nil then return not HK.snd.mute end
  return not HK.snd.off[id]
end
-- new sound. part of the page (1 driving, 2 bus, 3 climate, 4 dispatch radio), text and
-- o = { wav, vol: to listen to it, stop: ends it now }
function HK.snd.add(id, part, text, o)
  o.id, o.part, o.text = id, part, text
  HK.snd.list[#HK.snd.list + 1], HK.snd.by[id] = o, o
  HK.add("snd_" .. id, 5, "", text, function()
    HK.snd.set(id, not HK.snd.state(o))
    if type(omsi.ui) == "table" and type(omsi.ui.toast) == "function" then
      pcall(omsi.ui.toast, HK.snd.mute and T("All warning sounds are off") or HK.snd.state(o) and T("On") or T("Off"), { title = T(text), seconds = 2 })
    end
  end)
end
-- its own switch, no matter if everything is muted
function HK.snd.state(s)
  return not HK.snd.off[s.id]
end
function HK.snd.set(id, on)
  local s = HK.snd.by[id]
  if s == nil then return end
  HK.snd.off[id] = not on or nil
  local out = {}
  for k in pairs(HK.snd.off) do out[#out + 1] = k end
  table.sort(out)
  if type(omsi.files) == "table" and type(omsi.files.write) == "function" then
    pcall(omsi.files.write, HK.snd.file, "off " .. table.concat(out, " ") .. "\n")
  end
  if not on and s.stop then pcall(s.stop) end
end
function HK.snd.listen()
  if not omsi or type(omsi.on) ~= "function" then return end
  if type(omsi.files) == "table" and type(omsi.files.read) == "function" then
    local ok, text = pcall(omsi.files.read, HK.snd.file)
    for id in string.gmatch(ok and type(text) == "string" and string.match(text, "^off([^\r\n]*)") or "", "[%w_]+") do HK.snd.off[id] = true end
  end
  pcall(omsi.on, "message", function(from, topic, data)
    if type(data) ~= "table" then return end
    if topic == "aegis_hotkeys" then
      local mute = data.mute == true
      if mute and not HK.snd.mute then
        for _, s in ipairs(HK.snd.list) do
          if s.stop then pcall(s.stop) end
        end
      end
      HK.snd.mute = mute
    elseif topic == "aegis_sound" and HK.snd.by[data.id] then
      local s = HK.snd.by[data.id]
      if data.play == true then
        if s.wav and type(omsi.audio) == "table" and type(omsi.audio.play) == "function" then pcall(omsi.audio.play, s.wav, { volume = s.vol }) end
        return
      end
      HK.snd.set(data.id, data.on == true)
    else return end
    local out = {}
    for i, s in ipairs(HK.snd.list) do out[i] = { id = s.id, part = s.part, text = T(s.text), on = HK.snd.state(s), wav = s.wav ~= nil } end
    if type(omsi.plugin) == "table" and type(omsi.plugin.send) == "function" then pcall(omsi.plugin.send, from, "aegis_sounds", { list = out }) end
  end)
end
-- sounds:end

-- ---- config ----
local CFG = {
  UDP_PORT          = 19850, -- local only, stays out of the blocked 27015-27024 range
  MAX_DGRAM_BYTES   = 7100,  -- safe size, the game limit is 8 KB
  MAX_LIST_PKTS     = 22,    -- per second quota for traffic/fleet/stop lists
  COCKPIT_PORT      = 19870, -- aegis_cockpit.exe
  MAX_COCKPIT_PKTS  = 40,    -- own quota for the cockpit: 22 + 16 + 40 < 100
  MAX_PRIO_PKTS     = 16,    -- own quota for position, meta and events (game limit is 100/s)

  DT_EGO            = 0.10,  -- 10 Hz own bus telemetry
  DT_TRAFFIC        = 0.20,  -- 5 Hz ai vehicles around us
  DT_LIGHT          = 0.50,  -- 2 Hz traffic light lookup, cached to save cpu
  DT_FLEET          = 1.00,  -- 1 Hz all scheduled ai buses in the city
  DT_META           = 5.00,  -- every 5 s map / bus / trip info
  DT_STOPS          = 5.00,  -- every 5 s stop positions and waiting passengers
  DT_HEALTH_CACHE   = 0.50,  -- 2 Hz air pressure and engine temp
  DT_RADIO_POLL     = 1.00,  -- 1 Hz read alerts.json
  DT_RADIO_UI       = 0.20,  -- 5 Hz countdown bar, only while a card is shown

  -- radio card and sound, right side
  RADIO_PANEL_ID    = "aegis_radio",
  RADIO_FILE        = "alerts.json",
  SERVER_FILE       = "server.json", -- server.py: ports and web address, written every 2 s
  RADIO_WAV         = "aegis_radio_chime.wav",
  RADIO_VOL         = 0.36,
  RADIO_MAX_CARDS   = 2,
  RADIO_DEFAULT_TTL = 6.5,
  RADIO_CHIME_CD    = 1.5,
  RADIO_WIDTH       = 332,
  RADIO_ANCHOR_X    = 14,
  RADIO_ANCHOR_Y    = 18,
  KEY_RADIO_MUTE    = "End", -- free key, no clash with F8-F12

  TRAFFIC_RADIUS    = 280.0, -- ai scan radius in m
  LIGHT_REACH       = 80.0,  -- traffic light look ahead in m
  FLEET_CHUNK_SIZE  = 18,    -- buses per packet

  -- event limits
  HARD_BRAKE_MS2    = -4.5,  -- hard brake
  HIGH_LAT_G        = 0.35,  -- high side g
  EVENT_DEBOUNCE_S  = 2.5,   -- wait before the same event again, s

  -- wheel slip limits
  ASR_MIN_SPEED     = 3.0,
  ASR_SLIP_KMH      = 4.5,
  ASR_SLIP_RATIO    = 0.22,
}

-- ---- state (one table, keeps us far from the 200 locals limit) ----
local ST = {
  has_net          = true,
  has_ui           = true,
  has_audio        = true,
  has_files        = true,
  has_native_json  = false,
  has_json_decode  = false,
  err_count        = 0,
  was_in_bus       = false,
  trailers         = 0,
  data_dir         = nil,

  -- cached slow lookups
  light_cache      = nil,   -- {aspect, chg, dist}
  air_bar          = nil,   -- brake air pressure, bar
  eng_temp         = nil,   -- engine temp, C
  tr_known         = {},    -- vehicles that stand for long, the game stops telling us about them
  removed          = {},    -- wishes of the web page we did already
  tr_gone          = {},    -- vehicles that were taken off the road
  traffic_by_id    = {},    -- id -> {h, v}, used to enrich the fleet list

  -- radio card state
  radio_muted      = false,
  hl               = 0.0,   -- life left of the last aegis_cockpit message, cards come back when it runs out
  hide             = false, -- cockpit is on screen: dont draw the card, sound and data go on
  silent_id        = nil,   -- last card without speech (chime was played instead)
  tts_active       = false,
  radio_visible    = false,
  radio_init_done  = false,
  last_alert_id    = 0,
  last_alert_ts    = 0.0,   -- ids restart at 1 when the server restarts, so a card is known by ts + id
  speech_end       = 0.0,   -- estimated end of the radio speech, real clock
  last_chime_t     = -100.0,
  last_tz_sent     = nil,
  active_cards     = {},    -- max 2 cards: {id, level, category, title, message, ttl, rem}

  -- event detection
  last_brake_ev_t  = -100.0,
  last_latg_ev_t   = -100.0,
  last_crashes     = nil,
  stop_arr_t       = nil,
  stop_arr_id      = nil,
  stop_arr_name    = nil,
  stop_arr_delay   = nil,

  -- packet limiter, 1 s window
  rate_sec_start   = 0.0,
  rate_count       = 0,     -- list packets
  rate_prio        = 0,     -- priority packets
  cp_sec           = 0.0,   -- cockpit counter, separate from 19850
  cp_count         = 0,
  cp_seq           = 0,
  cp_radio_key     = nil,
  cp_radio_t       = 0.0,
  spec             = nil,   -- radio panel currently on screen, for the cockpit check

  -- sequence numbers of the chunked lists
  seq_traffic      = 0,
  seq_fleet        = 0,
  seq_stops        = 0,
}

-- ---- helpers + small json writer (native omsi.json.encode first) ----
local function finite(x)
  if type(x) ~= "number" or x ~= x or x == math_huge or x == -math_huge then
    return nil
  end
  return x
end

-- round to 1 decimal
local function r1(x)
  local v = finite(x)
  if v == nil then return nil end
  return math_floor(v * 10.0 + 0.5) * 0.1
end

-- round to 2 decimals
local function r2(x)
  local v = finite(x)
  if v == nil then return nil end
  return math_floor(v * 100.0 + 0.5) * 0.01
end

-- round to integer
local function r0(x)
  local v = finite(x)
  if v == nil then return nil end
  return math_floor(v + 0.5)
end

-- log an error, max 10
local function log_err(msg)
  if ST.err_count < 10 then
    ST.err_count = ST.err_count + 1
    if omsi and type(omsi.warn) == "function" then
      pcall(omsi.warn, "[aegis_dispatch] " .. tostring(msg))
    end
  end
end

-- safe omsi.info_value
local function safe_info(key)
  if omsi and type(omsi.info_value) == "function" then
    local ok, v = pcall(omsi.info_value, key)
    if ok then return v end
  end
  return nil
end

-- line of the active trip, info "line" is only the timetable name on some maps ("Rostorf TA31 Mo-Do")
local function trip_line()
  local line, name = safe_info("line"), safe_info("trip_name")
  if name == nil or name == "" then return line end
  local key = tostring(line) .. "|" .. tostring(safe_info("tour")) .. "|" .. tostring(name)
  if key ~= ST.line_key then
    ST.line_key, ST.line_own = key, nil
    local ok, tour = false, nil
    if type(omsi.duty) == "table" and type(omsi.duty.tour) == "function" then ok, tour = pcall(omsi.duty.tour) end
    for _, tr in ipairs(ok and type(tour) == "table" and type(tour.trips) == "table" and tour.trips or {}) do
      local own = type(tr.line) == "string" and tr.line or ""
      if own ~= "" and tr.name == name then ST.line_own = own break end
      -- "Monday - Thursday": the other trips have real lines, so this one is an empty run
      if own ~= "" and own ~= line and not tostring(line):find("%d") then ST.line_own = "" end
    end
  end
  return ST.line_own or line
end

-- game clock
local function game_time_now()
  if omsi and type(omsi.time) == "function" then
    local ok, t = pcall(omsi.time)
    if ok and finite(t) ~= nil then return t end
  end
  return 0.0
end

-- real clock
local function wall_time_now()
  if omsi and type(omsi.util) == "table" and type(omsi.util.now) == "function" then
    local ok, t = pcall(omsi.util.now)
    if ok and finite(t) ~= nil then return t end
  end
  return game_time_now()
end

-- plain lua json writer, only if the native one is missing
local function json_escape(s)
  return '"' .. s:gsub('[%z\1-\31\\"]', function(c)
    if c == '"' then return '\\"'
    elseif c == '\\' then return '\\\\'
    elseif c == '\n' then return '\\n'
    elseif c == '\r' then return '\\r'
    elseif c == '\t' then return '\\t'
    else return str_fmt('\\u%04x', c:byte())
    end
  end) .. '"'
end

-- any value to json
local function encode_val_fallback(v)
  local tv = type(v)
  if tv == "nil" then
    return "null"
  elseif tv == "boolean" then
    return v and "true" or "false"
  elseif tv == "number" then
    if v ~= v or v == math_huge or v == -math_huge then return "null" end
    if v == math_floor(v) and v >= -2147483648 and v <= 2147483647 then
      return str_fmt("%d", v)
    end
    return str_fmt("%.3f", v):gsub("0+$", ""):gsub("%.$", "")
  elseif tv == "string" then
    return json_escape(v)
  elseif tv == "table" then
    local n = #v
    local is_arr = true
    local count = 0
    for k in pairs(v) do
      count = count + 1
      if type(k) ~= "number" or k < 1 or k > n or k ~= math_floor(k) then
        is_arr = false
        break
      end
    end
    if is_arr and count == n then
      local out = {}
      for i = 1, n do
        out[i] = encode_val_fallback(v[i])
      end
      return "[" .. tbl_concat(out, ",") .. "]"
    else
      local out = {}
      local idx = 0
      for k, val in pairs(v) do
        if val ~= nil then
          idx = idx + 1
          out[idx] = json_escape(tostring(k)) .. ":" .. encode_val_fallback(val)
        end
      end
      return "{" .. tbl_concat(out, ",") .. "}"
    end
  end
  return "null"
end

-- table to json
local function json_encode(tbl)
  if ST.has_native_json then
    local ok, s = pcall(omsi.json.encode, tbl)
    if ok and type(s) == "string" then
      return s
    end
  end
  return encode_val_fallback(tbl)
end

-- ---- udp sending, limited by rate and size ----
local function can_send(priority)
  if not ST.has_net or not omsi or type(omsi.send) ~= "function" then
    return false
  end
  local now = wall_time_now()
  if (now - ST.rate_sec_start) >= 1.0 or now < ST.rate_sec_start then
    ST.rate_sec_start = now
    ST.rate_count = 0
    ST.rate_prio = 0
  end
  -- separate quotas, busy traffic cant eat the position packets
  if priority then
    if ST.rate_prio >= CFG.MAX_PRIO_PKTS then return false end
  elseif ST.rate_count >= CFG.MAX_LIST_PKTS then
    return false
  end
  return true
end

-- send a ready string
local function send_raw(payload, priority)
  if type(payload) ~= "string" then return false end
  if #payload > CFG.MAX_DGRAM_BYTES then
    return false
  end
  if not can_send(priority) then
    return false
  end
  local ok, sent = pcall(omsi.send, CFG.UDP_PORT, payload)
  if ok and sent == true then
    if priority then
      ST.rate_prio = ST.rate_prio + 1
    else
      ST.rate_count = ST.rate_count + 1
    end
    return true
  end
  return false
end

-- send a table
local function send_obj(tbl, priority)
  local s = json_encode(tbl)
  return send_raw(s, priority)
end

-- send to the cockpit, own quota and sequence. body = json fields after the envelope, starts with ","
local function cp_send(kind, body)
  if not ST.has_net or type(omsi.send) ~= "function" then return end
  local now = wall_time_now()
  if (now - ST.cp_sec) >= 1.0 or now < ST.cp_sec then
    ST.cp_sec, ST.cp_count = now, 0
  end
  if ST.cp_count >= CFG.MAX_COCKPIT_PKTS then return end
  ST.cp_count = ST.cp_count + 1
  ST.cp_seq = ST.cp_seq + 1
  local s = str_fmt('{"v":1,"src":"disp","seq":%d,"t":"%s"%s}', ST.cp_seq, kind, body)
  if #s <= 7900 then pcall(omsi.send, CFG.COCKPIT_PORT, s) end
end

-- same but from a table
local function cp_obj(kind, tbl)
  local s = json_encode(tbl)
  cp_send(kind, "," .. string.sub(s, 2, -2))
end

-- split a list into packets with seq / idx / total
local function send_chunked_list(pkt_type, seq, items, max_per_chunk)
  local total_n = #items
  if total_n == 0 then
    if pkt_type == "traffic" then cp_send("traffic", str_fmt(',"n":%d,"idx":1,"total":1,"items":[]', seq)) end
    send_obj({ t = pkt_type, seq = seq, idx = 1, total = 1, items = {} }, false)
    return
  end

  -- encode items one by one and cut by byte budget
  local chunks = {}
  local cur = {}
  local cur_bytes = 96 -- room for the envelope
  local lim_cnt = max_per_chunk or 64

  for i = 1, total_n do
    local enc = json_encode(items[i])
    local add_b = #enc + 1
    if #cur > 0 and ((cur_bytes + add_b) > CFG.MAX_DGRAM_BYTES or #cur >= lim_cnt) then
      chunks[#chunks + 1] = cur
      cur = {}
      cur_bytes = 96
    end
    cur[#cur + 1] = enc
    cur_bytes = cur_bytes + add_b
  end
  if #cur > 0 then
    chunks[#chunks + 1] = cur
  end

  local total_chunks = #chunks
  if pkt_type == "traffic" then
    for c = 1, total_chunks do
      cp_send("traffic", str_fmt(',"n":%d,"idx":%d,"total":%d,"items":[%s]', seq, c, total_chunks, tbl_concat(chunks[c], ",")))
    end
  end
  for c = 1, total_chunks do
    local hdr = str_fmt('{"t":"%s","seq":%d,"idx":%d,"total":%d,"items":[', pkt_type, seq, c, total_chunks)
    local payload = hdr .. tbl_concat(chunks[c], ",") .. "]}"
    if not send_raw(payload, false) then
      -- over the limit: drop the rest, the server throws away incomplete lists
      break
    end
  end
end

-- ---- small calculations: bend angle, wheel slip, map calibration ----
local function read_artic_angles()
  local tr = ST.trailers or 0
  if tr < 1 or not omsi or type(omsi.body_frame) ~= "function" then
    return nil, 0.0
  end
  local ok0, _, _, _, _, _, _, fx0, fy0 = pcall(omsi.body_frame, 0)
  if not ok0 or finite(fx0) == nil or finite(fy0) == nil then
    return nil, 0.0
  end
  local angles = {}
  local max_abs = 0.0
  local pfx, pfy = fx0, fy0
  for s = 1, tr do
    local oks, _, _, _, _, _, _, fxs, fys = pcall(omsi.body_frame, s)
    if oks and finite(fxs) ~= nil and finite(fys) ~= nil then
      local dot = pfx * fxs + pfy * fys
      local cross = pfx * fys - pfy * fxs
      local deg = math_atan2(cross, dot) * RAD2DEG
      angles[#angles + 1] = r1(deg) or 0.0
      if math_abs(deg) > max_abs then
        max_abs = math_abs(deg)
      end
      pfx, pfy = fxs, fys
    end
  end
  if #angles == 0 then return nil, 0.0 end
  return angles, r1(max_abs) or 0.0
end

-- which wheels are slipping or locked
local function read_asr_summary(abs_speed, thr)
  if not omsi or type(omsi.bus) ~= "table" or type(omsi.bus.wheels) ~= "function" then
    return false, 0.0
  end
  if thr <= 0.08 or abs_speed < CFG.ASR_MIN_SPEED then
    return false, 0.0
  end
  local ok_w, wheels = pcall(omsi.bus.wheels)
  if not ok_w or type(wheels) ~= "table" then
    return false, 0.0
  end
  local denom = math_max(abs_speed, 5.0)
  local max_slip = 0.0
  local active = false
  for i = 1, #wheels do
    local w = wheels[i]
    if w and w.driven == true then
      local rpm = finite(w.rpm)
      local rad = finite(w.radius)
      if rpm ~= nil and rad ~= nil and rad > 0.15 and rad < 1.2 then
        local vw = math_abs(rpm) * rad * RPM_R_TO_KMH
        if vw < 220.0 then
          local slip = vw - abs_speed
          if slip > max_slip then max_slip = slip end
          if slip > CFG.ASR_SLIP_KMH and (slip / denom) > CFG.ASR_SLIP_RATIO then
            active = true
          end
        end
      end
    end
  end
  return active, r1(max_slip) or 0.0
end

-- reference points so the server can convert coordinates
local function build_coord_calibration(tile_size)
  if not omsi or type(omsi.map) ~= "table" or type(omsi.map.to_world) ~= "function" then
    return nil
  end
  local tx, ty = 0, 0
  if type(omsi.map.tile) == "function" then
    local okt, cx, cy = pcall(omsi.map.tile)
    if okt and finite(cx) ~= nil and finite(cy) ~= nil then
      tx, ty = cx, cy
    end
  end
  local ok0, wx0, wy0 = pcall(omsi.map.to_world, tx, ty, 0.0, 0.0)
  local okx, wxx, _   = pcall(omsi.map.to_world, tx + 1, ty, 0.0, 0.0)
  local oky, _, wyy   = pcall(omsi.map.to_world, tx, ty + 1, 0.0, 0.0)
  if ok0 and okx and oky and finite(wx0) ~= nil and finite(wy0) ~= nil and finite(wxx) ~= nil and finite(wyy) ~= nil then
    return {
      tx = tx,
      ty = ty,
      wx = r2(wx0),
      wy = r2(wy0),
      sx = r2(wxx - wx0),
      sy = r2(wyy - wy0),
      ts = r2(tile_size or (wxx - wx0)),
    }
  end
  return nil
end

-- ---- send one event ----
local function emit_event(kind, val, msg, extra)
  local x, y = nil, nil
  local spd = nil
  if omsi and type(omsi.has_vehicle) == "function" then
    local okv, in_bus = pcall(omsi.has_vehicle)
    if okv and in_bus == true then
      local okp, px, py = pcall(omsi.position)
      if okp then x, y = r1(px), r1(py) end
      if type(omsi.bus) == "table" and type(omsi.bus.velocity) == "function" then
        local oks, v = pcall(omsi.bus.velocity)
        if oks then spd = r1(v) end
      end
    end
  end
  local wt = nil
  if omsi and type(omsi.world) == "table" and type(omsi.world.time) == "function" then
    local okw, wv = pcall(omsi.world.time)
    if okw then wt = r1(wv) end
  end
  local ev = {
    t    = "event",
    kind = kind,
    ts   = r2(wall_time_now()),
    wt   = wt,
    x    = x,
    y    = y,
    spd  = spd,
    val  = val,
    msg  = msg,
  }
  if type(extra) == "table" then
    for k, v in pairs(extra) do
      ev[k] = v
    end
  end
  send_obj(ev, true)
end

-- ---- 1. meta: on start, on bus change and every 5 s ----
-- ids of the stops of our trip in order, the web map shows them in another colour
local function trip_stops()
  local d = type(omsi.duty) == "table" and omsi.duty or {}
  if type(d.get) ~= "function" or type(d.tour) ~= "function" then return nil end
  local ok, cur = pcall(d.get)
  if not ok or type(cur) ~= "table" then return nil end
  local name = tostring(cur.trip_name or "")
  local key = tostring(cur.tour) .. "|" .. tostring(cur.trip) .. "|" .. name
  if ST.stops_key == key then return ST.stops_ids end
  local ok2, tour = pcall(d.tour)
  local best = nil
  for _, tr in ipairs(ok2 and type(tour) == "table" and type(tour.trips) == "table" and tour.trips or {}) do
    if name == "" or tostring(tr.name or "") == name then
      if tr.number == cur.trip then best = tr break end
      if name ~= "" then best = best or tr end
    end
  end
  local ids = {}
  for _, s in ipairs(best and type(best.stops) == "table" and best.stops or {}) do
    local id = finite(tonumber(s.id))
    if id then ids[#ids + 1] = math_floor(id) end
  end
  if #ids == 0 then return nil end
  ST.stops_key, ST.stops_ids = key, ids
  return ids
end

local function send_meta()
  local minfo = nil
  if omsi and type(omsi.map) == "table" and type(omsi.map.info) == "function" then
    local ok, res = pcall(omsi.map.info)
    if ok and type(res) == "table" then minfo = res end
  end
  local mname = (minfo and minfo.name) or nil
  if mname == nil and omsi and type(omsi.map) == "table" and type(omsi.map.name) == "function" then
    local ok, res = pcall(omsi.map.name)
    if ok then mname = res end
  end
  local mpath = (minfo and minfo.path) or safe_info("map_path")
  local tsize = (minfo and finite(minfo.tile_size)) or 300.0

  local in_bus = false
  if omsi and type(omsi.has_vehicle) == "function" then
    local ok, v = pcall(omsi.has_vehicle)
    in_bus = (ok and v == true)
  end

  local bus_file, bus_num, trailers = nil, nil, 0
  local mfg, mdl = nil, nil
  if in_bus and type(omsi.bus) == "table" then
    if type(omsi.bus.file) == "function" then
      local ok, v = pcall(omsi.bus.file)
      if ok then bus_file = v end
    end
    if type(omsi.bus.number) == "function" then
      local ok, v = pcall(omsi.bus.number)
      if ok then bus_num = v end
    end
    if type(omsi.bus.trailers) == "function" then
      local ok, v = pcall(omsi.bus.trailers)
      if ok and finite(v) ~= nil then trailers = math_floor(v) end
    end
    mfg = safe_info("vehicle_manufacturer")
    mdl = safe_info("vehicle_model")
  end
  ST.trailers = trailers

  local bus_name = nil
  if mfg and mdl then
    bus_name = tostring(mfg) .. " " .. tostring(mdl)
  elseif mdl or mfg then
    bus_name = tostring(mdl or mfg)
  elseif bus_file then
    bus_name = tostring(bus_file):match("([^\\/]+)%.bus$") or tostring(bus_file)
  end

  local gver = nil
  if omsi and type(omsi.game) == "table" and type(omsi.game.version) == "function" then
    local ok, v = pcall(omsi.game.version)
    if ok then gver = v end
  end

  local pkt = {
    t            = "meta",
    lang         = I18N.cur,
    ts           = r2(wall_time_now()),
    data_dir     = ST.data_dir,
    map_name     = mname,
    map_friendly = (minfo and minfo.friendly_name) or mname,
    map_path     = mpath,
    lht          = (minfo and minfo.left_hand_traffic == true) or false,
    tile_size    = r2(tsize),
    cal          = build_coord_calibration(tsize),
    in_bus       = in_bus,
    bus_file     = bus_file,
    bus_name     = bus_name,
    bus_num      = bus_num,
    trailers     = trailers,
    line         = trip_line(),
    tour         = safe_info("tour"),
    trip_name    = safe_info("trip_name"),
    trip_stops   = trip_stops(),
    terminus     = safe_info("terminus") or safe_info("destination"),
    game_ver     = gver,
  }
  send_obj(pkt, true)
end

-- ---- 2. traffic light and bus health cache, 2 Hz ----
local HEALTH_VAR_NAMES = {
  "bremse_p_Tank01",
  "bremse_p_Tank02",
  "bremse_p_tank",
  "engine_temperature",
  "engine_temperatur",
}

-- read air pressure and engine temp
local function tick_health_vars()
  if not omsi or type(omsi.has_vehicle) ~= "function" then return end
  local okv, in_bus = pcall(omsi.has_vehicle)
  if not okv or in_bus ~= true then
    ST.air_bar  = nil
    ST.eng_temp = nil
    return
  end
  local sv = nil
  if type(omsi.bus) == "table" and type(omsi.bus.get_vars) == "function" then
    local ok, res = pcall(omsi.bus.get_vars, HEALTH_VAR_NAMES)
    if ok and type(res) == "table" then sv = res end
  end
  if sv == nil then return end

  local p1 = finite(sv["bremse_p_Tank01"])
  local p2 = finite(sv["bremse_p_Tank02"])
  local p_raw = nil
  if p1 ~= nil and p2 ~= nil then
    local mp = math_min(p1, p2)
    p_raw = (mp > 1000 and mp < 750000) and mp or ((p1 + p2) * 0.5)
  else
    p_raw = p1 or p2 or finite(sv["bremse_p_tank"])
  end
  if p_raw ~= nil then
    local bar = (p_raw > 1000.0) and math_max(0.0, (p_raw - 100000.0) / 100000.0) or math_max(0.0, p_raw)
    ST.air_bar = r1(bar)
  else
    ST.air_bar = nil
  end

  local et = finite(sv["engine_temperature"]) or finite(sv["engine_temperatur"])
  ST.eng_temp = (et ~= nil) and r1(et) or nil
end

-- look up the next traffic light
local function tick_light()
  if not omsi or type(omsi.has_vehicle) ~= "function" then return end
  local okv, in_bus = pcall(omsi.has_vehicle)
  if not okv or in_bus ~= true then
    ST.light_cache = nil
    return
  end
  -- aegis_adas knows which light stands on our own way, the game gives the nearest one of all streets
  if ST.own_t and wall_time_now() - ST.own_t < 1.5 then
    local o = ST.own_light
    ST.light_cache = o and { aspect = o.aspect, chg = r1(o.change_in), dist = r1(o.distance), x = r1(finite(o.x)), y = r1(finite(o.y)) } or nil
    return
  end
  if type(omsi.traffic) == "table" and type(omsi.traffic.light_ahead) == "function" then
    local ok, tl = pcall(omsi.traffic.light_ahead, CFG.LIGHT_REACH)
    if ok and type(tl) == "table" and tl.aspect ~= nil then
      ST.light_cache = {
        aspect = tl.aspect,
        chg    = r1(tl.change_in),
        dist   = r1(tl.distance),
      }
      return
    end
  end
  ST.light_cache = nil
end

-- people at our next stop right now, nil if the game does not tell
local function waiting_at(id)
  local people = omsi and omsi.people
  if id == nil or type(people) ~= "table" or type(people.waiting) ~= "function" then return nil end
  local ok, n = pcall(people.waiting, id)
  return ok and finite(n) and r0(n) or nil
end

-- ---- 3. own bus telemetry 10 Hz + hard brake / crash events ----
local function tick_ego()
  if not omsi or type(omsi.has_vehicle) ~= "function" then return end
  local okv, in_bus = pcall(omsi.has_vehicle)
  if not okv or in_bus ~= true then
    if ST.was_in_bus then
      ST.was_in_bus = false
      send_meta()
    end
    return
  end
  if not ST.was_in_bus then
    ST.was_in_bus = true
    send_meta()
  end

  local okp, x, y, z = pcall(omsi.position)
  if not okp or finite(x) == nil or finite(y) == nil then return end

  local hdg, pitch, bank = 0.0, 0.0, 0.0
  if type(omsi.bus.orientation) == "function" then
    local oko, h, p, b = pcall(omsi.bus.orientation)
    if oko then
      hdg   = finite(h) or 0.0
      pitch = finite(p) or 0.0
      bank  = finite(b) or 0.0
    end
  end

  local spd = 0.0
  if type(omsi.bus.velocity) == "function" then
    local oks, v = pcall(omsi.bus.velocity)
    if oks and finite(v) ~= nil then spd = v end
  end

  local ax, ay, az = 0.0, 0.0, 0.0
  if type(omsi.bus.acceleration) == "function" then
    local oka, a1, a2, a3 = pcall(omsi.bus.acceleration)
    if oka then
      ax = finite(a1) or 0.0
      ay = finite(a2) or 0.0
      az = finite(a3) or 0.0
    end
  end

  local steer, steer_max = 0.0, 42.0
  if type(omsi.bus.steering_angle) == "function" then
    local okst, sa, sm = pcall(omsi.bus.steering_angle)
    if okst then
      steer     = finite(sa) or 0.0
      steer_max = finite(sm) or 42.0
    end
  end

  local thr, brk = 0.0, 0.0
  if type(omsi.bus.controls) == "function" then
    local okc, c1, c2 = pcall(omsi.bus.controls)
    if okc then
      thr = finite(c1) or 0.0
      brk = finite(c2) or 0.0
    end
  end

  local ind = "off"
  if type(omsi.bus.indicator) == "function" then
    local oki, v = pcall(omsi.bus.indicator)
    if oki and type(v) == "string" then ind = v end
  end
  if ind == "off" and type(omsi.var) == "function" then      -- some C2 mods have their own lever
    local function var(n) local o, v = pcall(omsi.var, n); return o and tonumber(v) or 0 end
    local p = var("C2_CP_Blinkerhebel_pos")
    ind = var("C2_CP_Blinker_warn") >= 0.5 and "hazard" or p <= -0.5 and "left" or p >= 0.5 and "right" or ind
  end

  local doors_open = false
  if type(omsi.bus.doors_open) == "function" then
    local okd, v = pcall(omsi.bus.doors_open)
    if okd and v == true then doors_open = true end
  end

  local mass = nil
  if type(omsi.bus.mass) == "function" then
    local okm, v = pcall(omsi.bus.mass)
    if okm then mass = r0(v) end
  end

  local pax = nil
  if type(omsi.bus.passengers) == "function" then
    local okpx, tot = pcall(omsi.bus.passengers)
    if okpx then pax = r0(tot) end
  end

  local crashes, impact_kj, repair_min = 0, 0.0, nil
  if type(omsi.bus.damage) == "function" then
    local okdm, dm = pcall(omsi.bus.damage)
    if okdm and type(dm) == "table" then
      crashes    = r0(dm.crashes) or 0
      impact_kj  = r1(dm.last_impact_kj) or 0.0
      repair_min = r1(dm.repair_minutes)
    end
  end

  local artic_list, artic_max = read_artic_angles()
  local asr_on, slip_kmh = read_asr_summary(math_abs(spd), thr)

  local delay = nil
  if type(omsi.duty) == "table" and type(omsi.duty.active) == "function" then
    local okda, act = pcall(omsi.duty.active)
    if okda and act == true and type(omsi.duty.delay) == "function" then
      local okdl, dv = pcall(omsi.duty.delay)
      if okdl then delay = r0(dv) end
    end
  end
  if delay == nil then
    delay = r0(safe_info("delay"))
  end

  local spd_lim = nil
  if type(omsi.map) == "table" and type(omsi.map.speed_limit) == "function" then
    local oksl, sl = pcall(omsi.map.speed_limit)
    if oksl then spd_lim = r0(sl) end
  end

  local clk = nil
  if type(omsi.clock) == "function" then
    local okcl, cv = pcall(omsi.clock)
    if okcl and type(cv) == "string" then clk = cv end
  end

  local wt = nil
  if type(omsi.world) == "table" and type(omsi.world.time) == "function" then
    local okwt, wv = pcall(omsi.world.time)
    if okwt then wt = r1(wv) end
  end

  local pkt = {
    t         = "ego",
    ts        = r2(wall_time_now()),
    x         = r2(x),
    y         = r2(y),
    z         = r1(z),
    hdg       = r1(hdg),
    spd       = r1(spd),
    ax        = r2(ax),
    ay        = r2(ay),
    az        = r2(az),
    steer     = r1(steer),
    steer_max = r1(steer_max),
    thr       = r2(thr),
    brk       = r2(brk),
    ind       = ind,
    doors     = doors_open,
    artic     = artic_list,
    artic_max = artic_max,
    mass      = mass,
    pax       = pax,
    asr       = asr_on,
    slip      = slip_kmh,
    air_bar   = ST.air_bar,
    eng_temp  = ST.eng_temp,
    crashes   = crashes,
    impact_kj = impact_kj,
    repair    = repair_min,
    tl        = ST.light_cache,
    spd_lim   = spd_lim,
    line      = trip_line(),
    tour      = safe_info("tour"),
    terminus  = safe_info("terminus") or safe_info("destination"),
    next_stop = safe_info("next_stop"),
    next_id   = safe_info("next_stop_id"),
    next_wait = waiting_at(safe_info("next_stop_id")),
    next_dist = r1(safe_info("next_stop_distance_nav") or safe_info("next_stop_distance")),
    at_stop   = (safe_info("at_stop") == true),
    delay       = delay,
    clock       = clk,
    wt          = wt,
    radio_muted = ST.radio_muted or not HK.snd.on("voice"),    -- the server then does not speak, the cards still come
  }
  send_obj(pkt, true)
  -- cockpit only gets what comes from here (speed, doors, delay come from motor_hud, light from aegis_adas)
  cp_obj("ego", { x = pkt.x, y = pkt.y, z = pkt.z, hdg = pkt.hdg, steer = pkt.steer, artic = artic_list,
    crashes = crashes, kj = impact_kj })

  -- hard brake, side g, crash counter
  local now_g = game_time_now()
  if spd > 4.0 and ay <= CFG.HARD_BRAKE_MS2 and (now_g - ST.last_brake_ev_t) >= CFG.EVENT_DEBOUNCE_S then
    ST.last_brake_ev_t = now_g
    -- not the driver: the emergency brake is working or was a moment ago
    if not (ST.adas_t and now_g >= ST.adas_t and now_g - ST.adas_t < (ST.adas_on and 15 or 1.5)) then emit_event("hard_brake", r2(ay), T("Hard braking %.1f m/s² (%.0f km/h)", ay, spd)) end
  end
  local lat_g = math_abs(ax) / G_ACCEL
  if spd > 6.0 and lat_g >= CFG.HIGH_LAT_G and (now_g - ST.last_latg_ev_t) >= CFG.EVENT_DEBOUNCE_S then
    ST.last_latg_ev_t = now_g
    emit_event("high_lat_g", r2(lat_g), T("High side force %.2fG (%.0f km/h)", lat_g, spd))
  end
  if ST.last_crashes ~= nil and crashes > ST.last_crashes then
    emit_event("crash_stat", impact_kj, T("Crash recorded (%.1f kJ)", impact_kj))
  end
  ST.last_crashes = crashes
end

-- a vehicle that stood for 200 s is not in the list of the game any more, but it still blocks the road.
-- those stay on the map until somebody else stands there or we are far away
local function add_hidden(items, cache)
  local known, now = ST.tr_known, wall_time_now()
  local okp, px, py = pcall(omsi.position)
  for i = 1, #items do
    local it = items[i]
    known[it.id] = (it.v < 1.0 and (it.st or 0) >= 150) and { it = it, t = now } or nil
    it.st = nil
  end
  local n = #items
  for id, k in pairs(known) do
    local it = k.it
    if not cache[id] then
      local gone = now - k.t > 900 or now < k.t or not okp or not px or math.abs(it.x - px) + math.abs(it.y - py) > 160
      for i = 1, gone and 0 or n do
        local o = items[i]
        if math.abs(o.x - it.x) + math.abs(o.y - it.y) < 3.5 then gone = true break end
      end
      if gone then known[id] = nil
      else
        it.g, it.wf, it.b, it.i = 1, nil, nil, nil
        items[#items + 1] = it
      end
    end
  end
end

-- the web page wants a vehicle off the road. every wish comes once and only counts for 15 s
local function tick_remove(list)
  if type(list) ~= "table" then return end
  local now = wall_time_now()
  for i = 1, #list do
    local r = list[i]
    if type(r) == "table" and type(r.k) == "string" and not ST.removed[r.k] then
      ST.removed[r.k] = true
      if finite(r.id) ~= nil and math.abs(now - (finite(r.ts) or 0)) < 15 and type(omsi.traffic) == "table" and type(omsi.traffic.remove) == "function" then
        local ok, res = pcall(omsi.traffic.remove, math.floor(r.id))
        local id = math.floor(r.id)
        ST.tr_known[id] = nil
        if ok and res == true then
          ST.tr_gone[id] = true
          if type(omsi.plugin) == "table" and type(omsi.plugin.send) == "function" then pcall(omsi.plugin.send, "aegis_alltag", "aegis_removed", { id = id }) end
        end
        send_obj({ t = "removed", id = r.id, ok = ok and res == true }, true)
      end
    end
  end
end

-- ---- 4. traffic around us, 5 Hz ----
local function tick_traffic()
  if not omsi or type(omsi.traffic) ~= "table" or type(omsi.traffic.list) ~= "function" then
    return
  end
  local okv, in_bus = pcall(omsi.has_vehicle)
  if not okv or in_bus ~= true then return end

  local ok, list = pcall(omsi.traffic.list, CFG.TRAFFIC_RADIUS)
  if not ok or type(list) ~= "table" then return end

  ST.seq_traffic = ST.seq_traffic + 1
  local items = {}
  local cache = {}

  for i = 1, #list do
    local v = list[i]
    if v and v.id ~= nil and not ST.tr_gone[v.id] and finite(v.x) ~= nil and finite(v.y) ~= nil then
      local bb = v.bounding_box
      local w = (bb and r2(bb.width)) or nil
      local l = (bb and r2(bb.length)) or nil
      local h = r1(v.heading) or 0.0
      local sp = r1(v.speed) or 0.0
      local ind = v.blinker
      if ind == "off" or ind == "" or ind == 0 then ind = nil end
      items[#items + 1] = {
        id = v.id,
        x  = r1(v.x),
        y  = r1(v.y),
        h  = h,
        v  = sp,
        k  = v.kind,
        b  = (v.braking == true) and 1 or nil,
        i  = ind,
        w  = w,
        l  = l,
        wf = v.waiting_for,
        ln = v.line,
        st = finite(v.standing),       -- only for us, add_hidden takes it out again
      }
      cache[v.id] = { h = h, v = sp }
    end
  end
  ST.traffic_by_id = cache
  add_hidden(items, cache)

  send_chunked_list("traffic", ST.seq_traffic, items, 45)
end

-- ---- 5. fleet, 1 Hz ----
local function tick_fleet()
  if not omsi or type(omsi.timetable) ~= "table" or type(omsi.timetable.buses) ~= "function" then
    return
  end
  local ok, list = pcall(omsi.timetable.buses)
  if not ok or type(list) ~= "table" then return end

  ST.seq_fleet = ST.seq_fleet + 1
  local items = {}
  local tcache = ST.traffic_by_id

  for i = 1, #list do
    local b = list[i]
    if b and b.id ~= nil and finite(b.x) ~= nil and finite(b.y) ~= nil then
      local tc = tcache[b.id]
      items[#items + 1] = {
        id   = b.id,
        ln   = b.line,
        tr   = b.tour,
        tp   = b.trip,
        term = b.terminus,
        del  = r0(b.delay),
        x    = r1(b.x),
        y    = r1(b.y),
        h    = tc and tc.h or nil,
        v    = tc and tc.v or nil,
        num  = b.number,
        stp  = b.next_stop_id,
        at   = (b.at_stop == true) and 1 or nil,
        done = (b.trip_done == true) and 1 or nil,
      }
    end
  end

  send_chunked_list("fleet", ST.seq_fleet, items, CFG.FLEET_CHUNK_SIZE)
end

-- ---- 6. stops, every 5 s ----
local function tick_stops()
  if not omsi or type(omsi.people) ~= "table" or type(omsi.people.stops) ~= "function" then
    return
  end
  local ok, list = pcall(omsi.people.stops)
  if not ok or type(list) ~= "table" then return end

  ST.seq_stops = ST.seq_stops + 1
  local items = {}
  local seen = {}

  for i = 1, #list do
    local s = list[i]
    if s and s.id ~= nil and finite(s.x) ~= nil and finite(s.y) ~= nil then
      seen[s.id] = true
      items[#items + 1] = {
        id = s.id,
        n  = s.name,
        x  = r1(s.x),
        y  = r1(s.y),
        w  = r0(s.waiting) or 0,
      }
    end
  end

  -- also add loaded stops with nobody waiting
  if type(omsi.map) == "table" and type(omsi.map.stops) == "function" then
    local okm, mstops = pcall(omsi.map.stops)
    if okm and type(mstops) == "table" then
      for i = 1, #mstops do
        local s = mstops[i]
        if s and s.id ~= nil and not seen[s.id] and finite(s.x) ~= nil and finite(s.y) ~= nil then
          seen[s.id] = true
          items[#items + 1] = {
            id = s.id,
            n  = s.name,
            x  = r1(s.x),
            y  = r1(s.y),
            w  = 0,
          }
        end
      end
    end
  end

  send_chunked_list("stops", ST.seq_stops, items, 45)
end

-- ---- 7. dispatch radio card and sound ----
local function radio_category_style(cat, level)
  if level == "CRIT" or cat == "health" then
    return "#DC2626", "#3A171B", "#FCA5A5", T("TECHNICAL")
  elseif cat == "transfer" then
    return "#14B8A6", "#113030", "#5EEAD4", T("TRANSFER")
  elseif cat == "traffic" or cat == "bunching" then
    return "#EA580C", "#361F12", "#FDBA74", (cat == "traffic" and T("TRAFFIC") or T("PACE"))
  elseif cat == "schedule" then
    return "#D49A38", "#302412", "#FDE68A", T("TIMETABLE")
  else
    return "#D49A38", "#2B2214", "#FCD34D", T("BRIEFING")
  end
end

-- remove the card
local function hide_radio_panel()
  if ST.radio_visible and ST.has_ui and omsi and type(omsi.ui) == "table" and type(omsi.ui.remove) == "function" then
    pcall(omsi.ui.remove, CFG.RADIO_PANEL_ID)
  end
  ST.radio_visible = false
  ST.spec = nil
end

-- play the radio chime
local function play_radio_chime(no_speech)
  -- the server speaks the message itself, only chime when tts is off or failed
  if ST.radio_muted or (ST.tts_active and not no_speech) or not ST.has_audio or not HK.snd.on("chime") then return end
  if not omsi or type(omsi.audio) ~= "table" or type(omsi.audio.play) ~= "function" then return end
  local now = wall_time_now()
  if (now - ST.last_chime_t) < CFG.RADIO_CHIME_CD then return end
  ST.last_chime_t = now
  pcall(omsi.audio.play, CFG.RADIO_WAV, { volume = CFG.RADIO_VOL })
end

-- draw the cards
local function render_radio_cards()
  if ST.hide and ST.hl > 0.0 then
    hide_radio_panel()
    return
  end
  if not ST.has_ui or ST.radio_muted or #ST.active_cards == 0 then
    hide_radio_panel()
    return
  end
  if not omsi or type(omsi.ui) ~= "table" or type(omsi.ui.set) ~= "function" then
    return
  end

  local children = {}
  local top_accent = "#D49A38"

  for i = 1, #ST.active_cards do
    local c = ST.active_cards[i]
    local accent, badge_bg, badge_fg, cat_lbl = radio_category_style(c.category, c.level)
    if i == 1 then top_accent = accent end
    if i > 1 then
      children[#children + 1] = { type = "divider", color = "#FFFFFF1F" }
    end

    local ratio = (c.ttl > 0.1) and math_max(0.0, math_min(1.0, c.rem / c.ttl)) or 0.0
    local rem_s = math_max(1, math_floor(c.rem + 0.5))

    -- header: category, title, seconds left
    children[#children + 1] = {
      type = "row",
      align = "between",
      gap = 6,
      children = {
        {
          type = "row",
          align = "center",
          gap = 6,
          children = {
            {
              type = "badge",
              text = T("RADIO · %s", cat_lbl),
              color = badge_bg,
              text_color = badge_fg,
              weight = "bold",
            },
            {
              type = "text",
              text = tostring(c.title or T("DISPATCH")),
              size = 11,
              weight = "bold",
              color = "#F8FAFC",
            },
          },
        },
        {
          type = "text",
          text = T(T("%ds"), rem_s),
          size = 10,
          color = "#94A3B8",
        },
      },
    }

    -- message text
    children[#children + 1] = {
      type = "text",
      text = tostring(c.message or ""),
      size = 11,
      color = "#E2E8F0",
    }

    -- thin countdown bar at the bottom
    children[#children + 1] = {
      type = "bar",
      value = ratio,
      height = 2,
      color = accent,
      background = "#FFFFFF18",
    }
  end

  local spec = {
    anchor = "right",
    x = CFG.RADIO_ANCHOR_X,
    y = CFG.RADIO_ANCHOR_Y,
    width = CFG.RADIO_WIDTH,
    background = "#181B1ED8",
    accent = top_accent,
    padding = 10,
    radius = 10,
    gap = 5,
    children = children,
  }
  local ok, res = pcall(omsi.ui.set, CFG.RADIO_PANEL_ID, spec)
  if ok and res ~= false then
    ST.radio_visible = true
    ST.spec = spec
  end
end

-- radio packet for the cockpit: at once on change, 1 Hz while a card is up (covers lost packets)
local function cp_radio()
  local key = (ST.radio_muted and "M" or "") .. (ST.tts_active and "T" or "")
  local cards = {}
  for i = 1, #ST.active_cards do
    local c = ST.active_cards[i]
    key = key .. "|" .. tostring(c.id) .. "@" .. tostring(c.t_end)
    cards[i] = { id = c.id, level = c.level, cat = c.category, title = c.title, msg = c.message, ttl = r1(c.ttl), rem = r2(c.rem), ts = c.ts }
  end
  local now = wall_time_now()
  if key == ST.cp_radio_key and (#cards == 0 or math_abs(now - ST.cp_radio_t) < 1.0) then return end
  ST.cp_radio_key, ST.cp_radio_t = key, now
  cp_obj("radio", { muted = ST.radio_muted, tts = ST.tts_active, n = #cards, cards = cards })
  if ST.spec ~= nil and #cards > 0 then
    local x = {}
    -- collect the texts of the drawn panel
    local function walk(node)
      if type(node.text) == "string" then x[#x + 1] = node.text end
      for i = 1, #(node.children or {}) do walk(node.children[i]) end
    end
    walk(ST.spec)
    cp_obj("hud", { x = x })
  end
end

-- add a new card
local function push_radio_card(a)
  if ST.radio_muted then return end
  local ttl = finite(a.ttl) or CFG.RADIO_DEFAULT_TTL
  if ttl < 3.0 then ttl = 3.0 elseif ttl > 12.0 then ttl = 12.0 end
  local now = wall_time_now()
  if ST.tts_active then
    -- dont close before the speech ends: ~13 letters/s plus tts delay, after the previous speech
    local chars = utf8 and utf8.len(a.message or "") or #(a.message or "")
    ST.speech_end = math_max(ST.speech_end, now) + 2.5 + chars / 13.0
    ttl = math_min(math_max(ttl, ST.speech_end - now), 25.0)
  end
  local card = {
    id       = a.id,
    level    = a.level or "INFO",
    category = a.category or "stop_brief",
    title    = a.title or T("DISPATCH"),
    message  = a.message or "",
    ttl      = ttl,
    ts       = finite(a.ts),
    rem      = ttl,
    t_end    = now + ttl,   -- real clock, speech goes on while the game is paused
  }
  -- newest first, keep 2
  table.insert(ST.active_cards, 1, card)
  while #ST.active_cards > CFG.RADIO_MAX_CARDS do
    table.remove(ST.active_cards)
  end
  play_radio_chime()
  render_radio_cards()
end

-- have we shown this alert already
local function is_new_alert(a)
  if finite(a.id) == nil then return false end
  local ts = finite(a.ts) or 0.0
  return ts > ST.last_alert_ts or (ts == ST.last_alert_ts and a.id > ST.last_alert_id)
end

-- the writer changes this file in memory while we read. the counters at both ends are equal only if the text is whole
local function whole(s)
  local n = type(s) == "string" and s:match('^{"sq":"(%d+)"')
  return not n or s:sub(-20):match('"sq2":"(%d+)"}%s*$') == n
end

-- read alerts.json
local function tick_radio_poll()
  if not ST.has_files or not ST.has_json_decode then return end
  if not omsi or type(omsi.files) ~= "table" or type(omsi.files.read) ~= "function" then return end

  local ok_r, raw = pcall(omsi.files.read, CFG.RADIO_FILE)
  if not ok_r or type(raw) ~= "string" or #raw < 2 or not whole(raw) then return end
  -- the same text again: only every 5 s, for a motor_hud that was loaded later
  ST.radio_same = raw == ST.radio_raw and (ST.radio_same or 0) + 1 or 0
  ST.radio_raw = raw
  if ST.radio_same % 5 ~= 0 then return end

  local ok_d, data = pcall(omsi.json.decode, raw)
  if not ok_d or type(data) ~= "table" then return end

  -- is the server speaking, avoids double sound
  ST.tts_active = (data.tts_active == true)

  -- pass the time zone offset to motor_hud, once per change
  local tz = finite(data.tz_offset_s)
  if tz ~= nil and tz ~= ST.last_tz_sent and type(omsi.plugin) == "table" and type(omsi.plugin.send) == "function" then
    ST.last_tz_sent = tz
    pcall(omsi.plugin.send, "motor_hud", "sys_tz", tz)
  end

  -- pass the bus capacity to motor_hud
  local bcap = data.bus_cap
  if type(bcap) == "table" and finite(bcap.total) ~= nil and bcap.total > 0 then
    if type(omsi.plugin) == "table" and type(omsi.plugin.send) == "function" then
      pcall(omsi.plugin.send, "motor_hud", "bus_cap", {
        total    = bcap.total,
        seated   = bcap.seated,
        standing = bcap.standing,
        bus_file = bcap.bus_file,
      })
    end
  end

  tick_remove(data.remove)

  local list = data.alerts
  if type(list) ~= "table" then return end

  local now = wall_time_now()
  if not ST.radio_init_done then
    ST.radio_init_done = true
    -- on start skip leftovers older than 15 s
    for i = 1, #list do
      local a = list[i]
      if type(a) == "table" and is_new_alert(a) and (now - (finite(a.ts) or 0.0)) > 15.0 then
        ST.last_alert_ts = finite(a.ts) or 0.0
        ST.last_alert_id = a.id
      end
    end
  end

  for i = 1, #list do
    local a = list[i]
    if type(a) == "table" and is_new_alert(a) then
      local ats = finite(a.ts)
      ST.last_alert_id = a.id
      ST.last_alert_ts = ats or 0.0
      if ats == nil or (now - ats) <= 20.0 then
        push_radio_card(a)
      end
    end
  end
end

-- which port the server listens on and if it is running
local function tick_server()
  if not ST.has_files or not ST.has_json_decode then return end
  local ok, raw = pcall(omsi.files.read, CFG.SERVER_FILE)
  if ok and not whole(raw) then return end
  local ok2, d = pcall(omsi.json.decode, ok and type(raw) == "string" and raw or "{}")
  if not ok2 or type(d) ~= "table" then return end
  -- the time in the file moves while the server is alive
  if d.ts ~= nil and d.ts ~= ST.srv_ts then
    local first = ST.srv_ts == nil
    ST.srv_ts, ST.srv_old = d.ts, first and 5 or 0
  else
    ST.srv_old = (ST.srv_old or 5) + 1
  end
  local alive = d.alive == true and ST.srv_old < 5
  local port = finite(tonumber(d.udp))
  if alive and port ~= nil and port ~= CFG.UDP_PORT then
    CFG.UDP_PORT = port
    pcall(send_meta)
  end
  ST.srv_ok, ST.srv_url = alive, alive and type(d.url) == "string" and d.url or nil
end

-- update countdown and remove old cards
local function tick_radio_ui()
  if #ST.active_cards == 0 then
    if ST.radio_visible then
      hide_radio_panel()
    end
    return
  end
  local now = wall_time_now()
  local kept = {}
  for i = 1, #ST.active_cards do
    local c = ST.active_cards[i]
    c.rem = c.t_end - now
    if c.rem > 0.0 then
      kept[#kept + 1] = c
    end
  end
  ST.active_cards = kept
  render_radio_cards()
end

-- ---- start, permissions, events ----
local function safe_wrap(tag, fn)
  return function(...)
    local ok, err = pcall(fn, ...)
    if not ok then
      log_err(tag .. ": " .. tostring(err))
    end
  end
end

-- register everything
local function init_plugin()
  if not omsi then return end

  -- check permissions
  if type(omsi.plugin) == "table" and type(omsi.plugin.permissions) == "function" then
    local okp, perms = pcall(omsi.plugin.permissions)
    if okp and type(perms) == "table" then
      local pset = {}
      for _, p in pairs(perms) do pset[p] = true end
      ST.has_net   = (pset["network_local"] == true)
      ST.has_ui    = (pset["ui"] == true)
      ST.has_audio = (pset["audio"] == true)
      ST.has_files = (pset["storage"] == true) or (type(omsi.files) == "table" and type(omsi.files.read) == "function")
    end
  end
  if type(omsi.send) ~= "function" then
    ST.has_net = false
  end

  if type(omsi.files) == "table" and type(omsi.files.dir) == "function" then
    local okd, d = pcall(omsi.files.dir)
    if okd and type(d) == "string" and #d > 0 then
      ST.data_dir = d
    end
  end

  ST.has_native_json = (type(omsi.json) == "table" and type(omsi.json.encode) == "function")
  ST.has_json_decode = (type(omsi.json) == "table" and type(omsi.json.decode) == "function")

  if not ST.has_net then
    log_err("no network_local permission or omsi.send, telemetry is off")
    return
  end

  -- events
  if type(omsi.on) == "function" then
    pcall(omsi.on, "vehicle", safe_wrap("on_vehicle", function()
      ST.last_crashes = nil
      ST.stop_arr_t = nil
      ST.light_cache = nil
      ST.air_bar = nil
      ST.eng_temp = nil
      ST.radio_raw = nil
      send_meta()
    end))

    -- from aegis_cockpit: hide the old card or not, chime for cards without speech
    pcall(omsi.on, "message", safe_wrap("on_message", function(_from, topic, data)
      if topic == "aegis_lang" then
        if I18N.hear(topic, data) then
          pcall(send_meta)
          render_radio_cards()
        end
        if type(omsi.plugin) == "table" and type(omsi.plugin.send) == "function" then
          pcall(omsi.plugin.send, "aegis_settings", "aegis_state", { name = "web", ok = ST.srv_ok == true, url = ST.srv_url })
        end
        return
      end
      if topic == "aegis_removed" and type(data) == "table" and finite(data.id) then
        ST.tr_gone[data.id], ST.tr_known[data.id] = true, nil
        return
      end
      if topic == "adas_brake" and type(data) == "table" then
        if data.on == true or ST.adas_on then ST.adas_t = game_time_now() end
        ST.adas_on = data.on == true
        return
      end
      if topic == "own_light" and type(data) == "table" then
        ST.own_t, ST.own_light = wall_time_now(), type(data.aspect) == "string" and data or nil
        if ST.own_light and string.sub(data.aspect, 1, 3) == "red" and (finite(data.distance) or 99) < 18 then ST.own_red = ST.own_t end
        return
      end
      if topic ~= "cockpit" or type(data) ~= "table" then return end
      ST.hl, ST.hide = 3.0, data.hide == true
      CFG.COCKPIT_PORT = finite(tonumber(data.port)) or CFG.COCKPIT_PORT
      local id = finite(data.silent)
      if id ~= nil and id ~= ST.silent_id then
        ST.silent_id = id
        play_radio_chime(true)
      end
    end))

    pcall(omsi.on, "stop", safe_wrap("on_stop", function()
      ST.active_cards = {}
      hide_radio_panel()
    end))

    pcall(omsi.on, "crash", safe_wrap("on_crash", function(energy_kj, kmh)
      local kj = r1(energy_kj) or 0.0
      local sp = r1(kmh) or 0.0
      emit_event("crash", kj, T("Crash: %.1f kJ (%.1f km/h)", kj, sp))
    end))

    pcall(omsi.on, "red_light", safe_wrap("on_red_light", function()
      -- the game means any light near us, count it only if our own one was red just now
      local t = wall_time_now()
      if ST.own_t and t - ST.own_t < 3 and not (ST.own_red and t - ST.own_red < 3) then return end
      emit_event("red_light", 1, T("Red light violation detected"))
    end))

    pcall(omsi.on, "stop_arrive", safe_wrap("on_stop_arrive", function(name, id, number, delay)
      ST.stop_arr_t     = game_time_now()
      ST.stop_arr_id    = id
      ST.stop_arr_name  = name
      ST.stop_arr_delay = r0(delay)
      local d_str = (ST.stop_arr_delay ~= nil) and str_fmt(" (%+ds)", ST.stop_arr_delay) or ""
      emit_event("stop_arrive", ST.stop_arr_delay, T("Stop arrival: %s%s", tostring(name or id or "?"), d_str), {
        stop    = name,
        stop_id = id,
        stop_no = number,
        del     = ST.stop_arr_delay,
      })
    end))

    pcall(omsi.on, "stop_depart", safe_wrap("on_stop_depart", function(name, id, number, delay)
      local now_g = game_time_now()
      local dwell = nil
      if ST.stop_arr_t ~= nil and (ST.stop_arr_id == id or ST.stop_arr_name == name) then
        dwell = r1(math_max(0.0, now_g - ST.stop_arr_t))
      end
      ST.stop_arr_t = nil
      local dep_del = r0(delay)
      local dw_str = (dwell ~= nil) and T(" · %.1fs stop time", dwell) or ""
      local d_str  = (dep_del ~= nil) and str_fmt(" (%+ds)", dep_del) or ""
      emit_event("stop_depart", dwell, T("Stop departure: %s%s%s", tostring(name or id or "?"), dw_str, d_str), {
        stop    = name,
        stop_id = id,
        stop_no = number,
        dwell   = dwell,
        del     = dep_del,
        arr_del = ST.stop_arr_delay,
      })
    end))
  end

  -- mute key
  do
    HK.add("radio_mute", 1, CFG.KEY_RADIO_MUTE, --[[T]] "Mute / unmute dispatch radio", safe_wrap("radio_mute", function()
      ST.radio_muted = not ST.radio_muted
      if ST.radio_muted then
        ST.active_cards = {}
        hide_radio_panel()
      end
      pcall(tick_ego)
      if ST.has_ui and type(omsi.ui) == "table" and type(omsi.ui.toast) == "function" then
        pcall(
          omsi.ui.toast,
          ST.radio_muted and T("Muted") or T("On"),
          { title = T("Dispatch radio"), seconds = 2 }
        )
      end
    end))
    HK.snd.add("voice", 4, --[[T]] "Voice of the dispatcher", { stop = function() pcall(tick_ego) end })
    HK.snd.add("chime", 4, --[[T]] "Chime for messages without a voice", { wav = CFG.RADIO_WAV, vol = CFG.RADIO_VOL })
    HK.snd.listen()
    HK.listen()
  end

  -- timers, about 16-20 packets/s in total
  if type(omsi.every) == "function" then
    omsi.every(CFG.DT_EGO,          safe_wrap("ego",        tick_ego))
    omsi.every(CFG.DT_TRAFFIC,      safe_wrap("traffic",    tick_traffic))
    omsi.every(CFG.DT_LIGHT,        safe_wrap("light",      tick_light))
    omsi.every(CFG.DT_HEALTH_CACHE, safe_wrap("health_var", tick_health_vars))
    omsi.every(CFG.DT_FLEET,        safe_wrap("fleet",      tick_fleet))
    omsi.every(CFG.DT_META,         safe_wrap("meta",       send_meta))
    omsi.every(CFG.DT_STOPS,        safe_wrap("stops",      tick_stops))
    -- one of the two files per turn, never both in one frame
    omsi.every(CFG.DT_RADIO_POLL * 0.5, safe_wrap("files",  function()
      ST.files_turn = not ST.files_turn
      if ST.files_turn then tick_radio_poll() else tick_server() end
    end))
    omsi.every(CFG.DT_RADIO_UI,     safe_wrap("radio_ui",   function()
      if ST.hl > 0.0 then ST.hl = ST.hl - CFG.DT_RADIO_UI end
      tick_radio_ui()
      cp_radio()
    end))
  end

  -- send the first meta right away
  pcall(send_meta)

  if type(omsi.log) == "function" then
    pcall(omsi.log, str_fmt(
      "[aegis_dispatch] dispatch and radio loaded (UDP 127.0.0.1:%d | ui=%s audio=%s files=%s | mute: %s)",
      CFG.UDP_PORT, tostring(ST.has_ui), tostring(ST.has_audio), tostring(ST.has_files), CFG.KEY_RADIO_MUTE
    ))
  end
end

init_plugin()
