-- motor_hud.lua - classic bottom bar: trip, stops, warnings, engine, doors, clocks
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Rasthoth
-- sits right of the navigator up to the right screen edge
-- key: F10 show/hide. also the main data source of aegis_cockpit

-- lang:begin (made by tools/build_lang.py, edit lang/strings.txt instead)
local I18N = { cur = "en", list = { "en", "tr", "de", "pl", "cs", "hu", "fr", "ru" }, name = { en = "English", tr = "Türkçe", de = "Deutsch", pl = "Polski", cs = "Čeština", hu = "Magyar", fr = "Français", ru = "Русский" },
  dec = { en = ".", tr = ",", de = ",", pl = ",", cs = ",", hu = ",", fr = ",", ru = "," },
  game = { ENG = "en", TUR = "tr", DEU = "de", GER = "de", POL = "pl", CZE = "cs", CES = "cs", HUN = "hu", FRA = "fr", FRE = "fr", RUS = "ru" },
  t = {
    tr = { ["All warning sounds are off"] = "Bütün uyarı sesleri kapalı", ["On"] = "Açık", ["Off"] = "Kapalı", ["AC"] = "Klima", ["HVAC auto"] = "HVAC Oto", ["Heat fan"] = "Isı", ["Heater on"] = "Isıtma", ["Trip finished"] = "Sefer Tamamlandı", ["Trip active"] = "Sefer Aktif", ["Free drive"] = "Serbest Sürüş", ["WRONG WAY"] = "YANLIŞ YÖN", ["%d/%d · %d left"] = "%d/%d · Kalan %d", ["READY"] = "HAZIR", ["%d hp"] = "%d HP", ["INT"] = "İÇ", ["Cockpit on / off"] = "Kokpiti aç / kapat", ["Over the speed limit"] = "Hız sınırı aşımı", ["Wrong direction"] = "Yanlış yön", ["Driving with an open door"] = "Kapı açıkken hareket", ["Stop request close to the stop"] = "Durağa yaklaşınca inecek yolcu", ["Low brake pressure"] = "Fren basıncı düşük", ["Engine too hot"] = "Motor çok sıcak", ["Turbo under heavy load"] = "Turbo zorlanıyor", ["Low fuel"] = "Yakıt az", ["Too cold in the cabin"] = "Klima: içerisi soğuk", ["Too warm in the cabin"] = "Klima: içerisi sıcak" },
    de = { ["All warning sounds are off"] = "Alle Warntöne sind aus", ["On"] = "An", ["Off"] = "Aus", ["Fan %d%%"] = "Lüfter %d%%", ["Fan %d"] = "Lüfter %d", ["AC"] = "Klima", ["HVAC auto"] = "HVAC Auto", ["Heat fan"] = "Heizung", ["Heater on"] = "Heizung", ["Trip finished"] = "Fahrt beendet", ["Trip active"] = "Fahrt aktiv", ["Free drive"] = "Freie Fahrt", ["WRONG WAY"] = "FALSCHE RICHTUNG", ["%d/%d · %d left"] = "%d/%d · noch %d", ["READY"] = "BEREIT", ["%d hp"] = "%d PS", ["INT"] = "IN", ["Cockpit on / off"] = "Cockpit ein / aus", ["Over the speed limit"] = "Tempolimit überschritten", ["Wrong direction"] = "Falsche Richtung", ["Driving with an open door"] = "Fahrt mit offener Tür", ["Stop request close to the stop"] = "Haltewunsch kurz vor der Haltestelle", ["Low brake pressure"] = "Bremsdruck niedrig", ["Engine too hot"] = "Motor zu heiß", ["Turbo under heavy load"] = "Turbo stark belastet", ["Low fuel"] = "Wenig Kraftstoff", ["Too cold in the cabin"] = "Innenraum zu kalt", ["Too warm in the cabin"] = "Innenraum zu warm" },
    pl = { ["All warning sounds are off"] = "Wszystkie dźwięki ostrzeżeń są wyłączone", ["On"] = "Wł.", ["Off"] = "Wył.", ["Fan %d%%"] = "Nawiew %d%%", ["Fan %d"] = "Nawiew %d", ["AC"] = "Klima", ["Heat fan"] = "Ogrzew.", ["Heater on"] = "Ogrzewanie", ["Trip finished"] = "Kurs zakończony", ["Trip active"] = "Kurs aktywny", ["Free drive"] = "Jazda swobodna", ["WRONG WAY"] = "ZŁY KIERUNEK", ["%d/%d · %d left"] = "%d/%d · zostało %d", ["READY"] = "GOTÓW", ["%d hp"] = "%d KM", ["INT"] = "WN", ["Cockpit on / off"] = "Kokpit wł. / wył.", ["Over the speed limit"] = "Przekroczenie prędkości", ["Wrong direction"] = "Zły kierunek", ["Driving with an open door"] = "Jazda z otwartymi drzwiami", ["Stop request close to the stop"] = "Żądanie postoju tuż przed przystankiem", ["Low brake pressure"] = "Niskie ciśnienie hamulców", ["Engine too hot"] = "Silnik za gorący", ["Turbo under heavy load"] = "Turbo mocno obciążone", ["Low fuel"] = "Mało paliwa", ["Too cold in the cabin"] = "Za zimno w środku", ["Too warm in the cabin"] = "Za ciepło w środku" },
    cs = { ["All warning sounds are off"] = "Všechny varovné zvuky jsou vypnuté", ["On"] = "Zapnuto", ["Off"] = "Vypnuto", ["Fan %d%%"] = "Ventil. %d%%", ["Fan %d"] = "Ventil. %d", ["AC"] = "Klima", ["Heat fan"] = "Topení", ["Heater on"] = "Topení", ["Trip finished"] = "Jízda dokončena", ["Trip active"] = "Jízda aktivní", ["Free drive"] = "Volná jízda", ["WRONG WAY"] = "ŠPATNÝ SMĚR", ["%d/%d · %d left"] = "%d/%d · zbývá %d", ["READY"] = "PŘIPR.", ["%d hp"] = "%d k", ["Cockpit on / off"] = "Kokpit zap. / vyp.", ["Over the speed limit"] = "Překročená rychlost", ["Wrong direction"] = "Špatný směr", ["Driving with an open door"] = "Jízda s otevřenými dveřmi", ["Stop request close to the stop"] = "Žádost o zastavení těsně před zastávkou", ["Low brake pressure"] = "Nízký tlak brzd", ["Engine too hot"] = "Přehřátý motor", ["Turbo under heavy load"] = "Turbo přetížené", ["Low fuel"] = "Málo paliva", ["Too cold in the cabin"] = "Uvnitř je zima", ["Too warm in the cabin"] = "Uvnitř je horko" },
    hu = { ["All warning sounds are off"] = "Minden figyelmeztető hang ki van kapcsolva", ["On"] = "Be", ["Off"] = "Ki", ["Fan %d%%"] = "Vent. %d%%", ["Fan %d"] = "Vent. %d", ["AC"] = "Klíma", ["Heat fan"] = "Fűtés", ["Heater on"] = "Fűtés", ["Trip finished"] = "Járat befejezve", ["Trip active"] = "Járat aktív", ["Free drive"] = "Szabad vezetés", ["WRONG WAY"] = "ROSSZ IRÁNY", ["%d/%d · %d left"] = "%d/%d · még %d", ["READY"] = "KÉSZ", ["%d hp"] = "%d LE", ["INT"] = "BEL", ["Cockpit on / off"] = "Műszerfal be / ki", ["Over the speed limit"] = "Sebességtúllépés", ["Wrong direction"] = "Rossz irány", ["Driving with an open door"] = "Menet nyitott ajtóval", ["Stop request close to the stop"] = "Leszállásjelzés a megálló előtt", ["Low brake pressure"] = "Alacsony féknyomás", ["Engine too hot"] = "Túl meleg motor", ["Turbo under heavy load"] = "Túlterhelt turbó", ["Low fuel"] = "Kevés üzemanyag", ["Too cold in the cabin"] = "Túl hideg az utastér", ["Too warm in the cabin"] = "Túl meleg az utastér" },
    fr = { ["All warning sounds are off"] = "Tous les sons d'alerte sont coupés", ["On"] = "Allumé", ["Off"] = "Éteint", ["Fan %d%%"] = "Vent. %d%%", ["Fan %d"] = "Vent. %d", ["AC"] = "Clim", ["Heat fan"] = "Chauff.", ["Heater on"] = "Chauffage", ["Trip finished"] = "Course terminée", ["Trip active"] = "Course active", ["Free drive"] = "Conduite libre", ["WRONG WAY"] = "MAUVAIS SENS", ["%d/%d · %d left"] = "%d/%d · reste %d", ["READY"] = "PRÊT", ["%d hp"] = "%d ch", ["Cockpit on / off"] = "Cockpit marche / arrêt", ["Over the speed limit"] = "Limite de vitesse dépassée", ["Wrong direction"] = "Mauvaise direction", ["Driving with an open door"] = "Conduite porte ouverte", ["Stop request close to the stop"] = "Arrêt demandé, arrêt proche", ["Low brake pressure"] = "Pression de frein basse", ["Engine too hot"] = "Moteur trop chaud", ["Turbo under heavy load"] = "Turbo très sollicité", ["Low fuel"] = "Carburant bas", ["Too cold in the cabin"] = "Trop froid à l'intérieur", ["Too warm in the cabin"] = "Trop chaud à l'intérieur" },
    ru = { ["All warning sounds are off"] = "Все звуки предупреждений выключены", ["On"] = "Вкл.", ["Off"] = "Выкл.", ["Fan %d%%"] = "Вент. %d%%", ["Fan %d"] = "Вент. %d", ["AC"] = "Климат", ["HVAC auto"] = "HVAC авто", ["Heat fan"] = "Печка", ["Heater on"] = "Отопление", ["Trip finished"] = "Рейс завершён", ["Trip active"] = "Рейс активен", ["Free drive"] = "Свободная езда", ["WRONG WAY"] = "НЕ ТУДА", ["%d/%d · %d left"] = "%d/%d · осталось %d", ["READY"] = "ГОТОВ", ["%d hp"] = "%d л.с.", ["INT"] = "СЛ", ["Cockpit on / off"] = "Кокпит вкл. / выкл.", ["Over the speed limit"] = "Превышение скорости", ["Wrong direction"] = "Неверное направление", ["Driving with an open door"] = "Движение с открытой дверью", ["Stop request close to the stop"] = "Требование остановки перед остановкой", ["Low brake pressure"] = "Низкое давление тормозов", ["Engine too hot"] = "Перегрев двигателя", ["Turbo under heavy load"] = "Турбина перегружена", ["Low fuel"] = "Мало топлива", ["Too cold in the cabin"] = "В салоне холодно", ["Too warm in the cabin"] = "В салоне жарко" },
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

local MAIN_PANEL_ID = "motor_hud"
local LEGACY_STATS_ID = "motor_hud_stats"
local TOGGLE_KEY = "F10"

-- navigator edge measured at 1920x1080, scale 1.25
local NAV_RIGHT_EDGE = 300
local NAV_BOTTOM_Y = 16
local BAR_GAP = 5

local FAST_INTERVAL = 0.04   -- 25 fps: rpm, torque, pedals, signals
local SPEED_INTERVAL = 0.20  -- 5 Hz: speed limit and warning timers
local SLOW_INTERVAL = 0.50   -- 2 Hz: stops, delay, tickets, temps, fuel, air
local MAX_RPM_BAR = 2500
local MAX_LOG_ERRORS = 10

-- early / late limits
local EARLY_LIMIT_SEC = -120
local LATE_LIMIT_SEC = 180

-- warning limits and wait times in s
local OVERSPEED_VISUAL_TOL = 3.0 -- red radar badge from +3 km/h
local CD_RADAR_T1 = 3.0          -- +5..+9: soft ding-dong
local CD_RADAR_T2 = 2.5          -- +10..+14: clearer bong
local CD_RADAR_T3 = 2.0          -- +15 and more: triple alarm
local CD_DOOR_MOVE = 0.84        -- moving with open door
local CD_WRONG_WAY = 5.5         -- wrong way
local WRONG_WAY_LINE_METERS = 200.0 -- same for the straight line distance, it also grows in long bends
local WRONG_WAY_METERS = 38.0    -- distance to the stop grows by this much = wrong way
local APPROACH_METERS = 120.0    -- approach hint, m
local CD_CABIN_URGENT = 4.5      -- below 10 or above 20 C
local CD_CABIN_MILD = 18.0       -- 10-15 and 18-20 C
local CD_ENGINE_HOT = 5.0        -- above 98 C
local CD_TURBO_WARN = 5.5        -- turbo too hot / too much pressure
local CD_AIR_LOW = 6.0           -- below 6.5 bar
local CD_FUEL_LOW = 30.0         -- below 15%
local AUDIO_STAGGER = 0.45       -- small gap so soft sounds dont overlap

-- sound files in the Plugins folder
local WAV_RADAR_T1 = "mh_radar_t1.wav"
local WAV_RADAR_T2 = "mh_radar_t2.wav"
local WAV_RADAR_T3 = "mh_radar_t3.wav"
local WAV_WRONG_WAY = "mh_wrong_way.wav"
local WAV_STOP_APPROACH = "mh_stop_approach.wav"
local WAV_DOOR_MOVE = "mh_door_move.wav"
local WAV_CABIN_COLD_URGENT = "mh_cabin_cold_urgent.wav"
local WAV_CABIN_COLD_MILD = "mh_cabin_cold_mild.wav"
local WAV_CABIN_WARM_MILD = "mh_cabin_warm_mild.wav"
local WAV_CABIN_HOT_URGENT = "mh_cabin_hot_urgent.wav"
local WAV_ENGINE_HOT = "mh_engine_hot.wav"
local WAV_TURBO_WARN = "mh_turbo_warn.wav"
local WAV_AIR_LOW = "mh_air_low.wav"
local WAV_FUEL_LOW = "mh_fuel_low.wav"

-- turbo vars, best first
local TURBO_VARS = {
  { name = "engine_turbo_boost", mode = "boost" },
  { name = "turbo_boost",        mode = "boost" },
  { name = "engine_boost",       mode = "boost" },
  { name = "turbo_bar",          mode = "bar"   },
  { name = "engine_turbo_bar",   mode = "bar"   },
  { name = "engine_Ladedruck",   mode = "bar"   },
  { name = "turbo_psi",          mode = "psi"   },
  { name = "engine_turbo_psi",   mode = "psi"   },
  { name = "engine_turbo_RPM",   mode = "spool" },
  { name = "turbo_rpm",          mode = "spool" },
}

-- turbo / exhaust temp vars
local TURBO_TEMP_VARS = {
  "turbo_temp",
  "engine_turbo_temp",
  "turbo_temperature",
  "exhaust_temp",
  "abgas_temp",
  "engine_exhaust_temp",
}

-- ac vars
local AC_VARS = {
  "cp_taster_klima",
  "cp_klima_func",
  "cp_klima_sw",
  "c2klima_fahrgast",
  "Klima_Fahrgastraum",
  "Klimageraet_Innenraum_on",
  "Klimaanlage",
  "Klima",
  "cp_taster_fahrerklima",
  "HVAC_AC_cooling",       -- the roof unit really cools, the automatic does this without a switch
}

-- auto hvac vars
local AUTO_HVAC_VARS = {
  "cp_taster_hvac_automat",
  "Auto_klima",
  "cp_taster_autoklima",
  "c2klima_geblaese_auto",
  "cabinair_active",
}

-- fan vars
local FAN_VARS = {
  "cockpit_heizregler_geblaese",
  "cp_heizluefter_sw",
  "cp_klimator_sw",
  "c2klima_geblaese_sw",
  "Klimageraet_luefterstaerke",
  "luefterstaerke",
}

-- extra heater vars
local AUX_HEAT_VARS = {
  "standheizung_running",
  "zusatzheizung_running",
  "cp_taster_standheizung",
  "HVAC_AC_heizung",       -- the roof unit really heats
}

-- light vars of many bus mods
local LIGHT_VARS = {
  park = {
    "lights_stand",
    "lights_standlicht",
    "ft_lights_stand",
    "LC_light_stand_L",
    "LC_light_stand_R",
    "C2_Standlicht",
  },
  low = {
    "lights_abbl",
    "lights_abblend",
    "lights_abblendlicht",
    "lights_abbl_led",
    "abblendlicht_an",
    "lights_bi_abbl",
    "lights_xenon_abbl",
    "lights_bixenon_abbl",
    "LC_light_abbl_L",
    "LC_light_abbl_R",
    "C2_Abblendlicht",
  },
  high = {
    "lights_fern",
    "lights_fernlicht",
    "lights_fern_led",
    "fernlicht",
    "LC_light_fern_L",
    "LC_light_fern_R",
    "C2_Fernlicht",
  },
  fog = {
    "lights_nebelschluss",
    "lights_nebel",
    "lights_nebelschw",
    "lights_nebelscheinwerfer",
    "lights_nebelscheinw",
    "lights_nebel_vorn",
    "lights_nebel_hinten",
    "lights_nebel_hinten_LED",
    "lights_nebel_hinten_halogen",
    "light_nebelfront_l",
    "light_nebelfront_r",
    "lights_fog",
    "C2_Nebelscheinwerfer",
  },
  cabin = {
    "lights_beleuchtung_unterdeck",
    "lights_beleuchtung_oberdeck",
    "lights_beleuchtung_fahrgast",
    "lights_beleuchtung_untenrechts",
    "lights_beleuchtung_untenlinks",
    "lights_beleuchtung_1",
    "lights_beleuchtung_2",
    "lights_beleuchtung_3",
    "lights_beleuchtung",
    "lights_beleuchtung_1R",
    "lights_beleuchtung_1L",
    "lights_beleuchtung_vorn",
    "lights_beleuchtung_hinten",
    "light_fahrgastraum_vorn",
    "light_fahrgastraum_hinten",
    "licht_innenraum_1",
    "Licht_Innenraum_2",
    "licht_innenraum_vorn",
    "lights_innen",
    "lights_fahrgast",
    "lights_saloon",
  },
}

-- real letter widths of the Inter font, so numbers dont jitter
local INTER_ADV = {
  ["0"] = 0.6309, ["1"] = 0.4067, ["2"] = 0.6099, ["3"] = 0.6177, ["4"] = 0.6460,
  ["5"] = 0.5933, ["6"] = 0.6201, ["7"] = 0.5659, ["8"] = 0.6187, ["9"] = 0.6201,
  ["+"] = 0.6616, ["-"] = 0.4600, ["."] = 0.2881, [":"] = 0.2881, ["/"] = 0.3604,
  ["%"] = 0.9819, [" "] = 0.2812,
  ["a"] = 0.5615, ["b"] = 0.6123, ["c"] = 0.5713, ["d"] = 0.6123, ["e"] = 0.5830,
  ["f"] = 0.3701, ["g"] = 0.6133, ["h"] = 0.5913, ["i"] = 0.2422, ["j"] = 0.2422,
  ["k"] = 0.5488, ["l"] = 0.2422, ["m"] = 0.8760, ["n"] = 0.5908, ["o"] = 0.5996,
  ["p"] = 0.6123, ["q"] = 0.6123, ["r"] = 0.3765, ["s"] = 0.5278, ["t"] = 0.3271,
  ["u"] = 0.5913, ["v"] = 0.5620, ["w"] = 0.8184, ["x"] = 0.5459, ["y"] = 0.5620,
  ["z"] = 0.5522,
  ["A"] = 0.6899, ["B"] = 0.6543, ["C"] = 0.7305, ["D"] = 0.7217, ["E"] = 0.6011,
  ["F"] = 0.5903, ["G"] = 0.7461, ["H"] = 0.7432, ["I"] = 0.2686, ["J"] = 0.5708,
  ["K"] = 0.6719, ["L"] = 0.5654, ["M"] = 0.9033, ["N"] = 0.7534, ["O"] = 0.7646,
  ["P"] = 0.6387, ["Q"] = 0.7646, ["R"] = 0.6436, ["S"] = 0.6416, ["T"] = 0.6455,
  ["U"] = 0.7441, ["V"] = 0.6899, ["W"] = 0.9854, ["X"] = 0.6821, ["Y"] = 0.6787,
  ["Z"] = 0.6289,
  ["°"] = 0.4556, ["·"] = 0.2881, ["−"] = 0.6616,
  ["İ"] = 0.2686, ["Ç"] = 0.7305, ["Ş"] = 0.6416, ["Ğ"] = 0.7461, ["Ü"] = 0.7441, ["Ö"] = 0.7646,
  ["ı"] = 0.2422, ["ö"] = 0.5996, ["ü"] = 0.5913, ["ç"] = 0.5713, ["ş"] = 0.5278, ["ğ"] = 0.6133,
}

-- fixed slot widths in px
local SLOT = {
  gear = 24,
  rpm = 40,
  torque = 62,
  hp = 50,
  turbo = 50,
  air = 46,
  eng_temp = 38,
  cabin = 48,
  hvac = 60,
  pedal = 45,
  stops = 98,
  tickets = 24,
  early_late = 36,
  km = 58,
  incidents = 18,
  limit_badge = 34,
  radar_badge = 96,
  delay = 44,
  pax_cap = 50,
  pax_solo = 26,
  fuel = 35,
  game_clk = 60,
  sys_clk = 56,
}

-- stop request and stroller vars per door
local DOOR_REQ_PROBE_VARS = {
  -- Solaris Urbino (Exit0/1 = door 1, 2/3 = door 2 ...)
  "PAX_Exit0_state", "PAX_Exit2_state", "PAX_Exit4_state", "PAX_Exit6_state",
  -- double articulated HH bus, Conecto NextGen
  "door_2_wunsch", "door_3_wunsch", "door_67_wunsch",
  "door_kinderwagen", "door_kinderwagen2", "door_kinderwagen3",
  "door_kinderwagenwunsch2", "door_kinderwagenwunsch3",
  -- NEOMAN overhaul
  "PAXReq_01_was_active", "PAXReq_1_was_active", "PAXReq_23_was_active", "PAXReq_45_was_active", "PAXReq_67_was_active",
  -- Cobra, Volvo 7700A, Scania, NLC, VanHool, MAN, Neoplan
  "haltewunsch", "haltewunsch_1", "haltewunsch_2", "haltewunsch_3", "haltewunsch_4",
  "haltewunschlampe", "haltewunschlampe_1", "haltewunschlampe_2", "haltewunschlampe_3", "haltewunschlampe_4", "haltewunschlampe2",
  -- PAX_Exit requests (C2, O530, Crossway, London ...)
  "PAX_Exit0_Req", "PAX_Exit1_Req", "PAX_Exit2_Req", "PAX_Exit3_Req",
  "PAX_Exit4_Req", "PAX_Exit5_Req", "PAX_Exit6_Req", "PAX_Exit7_Req",
  -- stroller / wheelchair requests
  "door_kinderwagenwunsch", "door_kinderwagenwunsch1",
  "kinderwagenwunsch", "zf_kinderwagenwunsch", "kinderwagenwunsch45", "zf_kinderwagenwunsch45",
  "rollstuhlwunsch", "zf_rollstuhlwunsch", "behindiwunsch", "zf_behindiwunsch", "behindiwunsch_2",
  "door_rollstuhlwunsch", "Haltewunsch_Rollstuhl", "door_wheelchair", "vdv_kinderwagen",
  "haltewunsch_PMR", "haltewunschlampe_PMR", "cp_wheelchair_request", "Schalter_Rollstuhl",
}

-- vars read at 25 fps
local FAST_VAR_NAMES = {
  "engine_n",
  "engine_M",
  "Throttle",
  "Brake",
  "Velocity",
  "lights_blinker_l",
  "lights_blinker_r",
  "lights_warnblinkgeber",
  "lights_sw_warnblinker",
  "cp_taster_warnblinker",
  "lights_warnblinker",
  "C2_CP_Blinker_links",      -- some C2 mods have their own names for all of this
  "C2_CP_Blinker_rechts",
  "C2_CP_Blinker_warn",
  "C2_Bremse_Haltestellenbremse",
  "antrieb_getr_aktugang",
  "antrieb_getr_gangwahl",
  "antrieb_getr_gang",
  "ZFgearSelector_requestedGear",
  "bremse_feststell",
  "bremse_halte",
  "bremse_halte_sw",
  "cockpit_light_bremse_halte",
  "haltewunsch",
  "haltewunschlampe",
  "haltewunschlampe_all",
  "vdv_haltewunsch",
  "door_0", "door_1", "door_2", "door_3",
  "door_4", "door_5", "door_6", "door_7",
  "door_8", "door_9",
  -- New Lions City leaves have no underscore: door0..door7
  "door0", "door1", "door2", "door3",
  "door4", "door5", "door6", "door7",
}

-- door var prefix -> leaf names
local DOOR_LEAVES = {
  ["door_"] = { "door_0", "door_1", "door_2", "door_3", "door_4", "door_5", "door_6", "door_7", "door_8", "door_9" },
  ["door"]  = { "door0", "door1", "door2", "door3", "door4", "door5", "door6", "door7" },
}

-- vars read at 2 Hz
local SLOW_VAR_NAMES = {
  "Cabinair_Temp",
  "engine_temperature",
  "engine_temperatur",
  "bremse_p_Tank01",
  "bremse_p_Tank02",
  "bremse_p_tank",
  "tank_percent",
  "engine_tank_content",
  "humans_count",
  "Klimageraet_off",
  "cp_klima_RPM",
}
for i = 1, #TURBO_VARS do SLOW_VAR_NAMES[#SLOW_VAR_NAMES + 1] = TURBO_VARS[i].name end
for i = 1, #TURBO_TEMP_VARS do SLOW_VAR_NAMES[#SLOW_VAR_NAMES + 1] = TURBO_TEMP_VARS[i] end
for i = 1, #AC_VARS do SLOW_VAR_NAMES[#SLOW_VAR_NAMES + 1] = AC_VARS[i] end
for i = 1, #AUTO_HVAC_VARS do SLOW_VAR_NAMES[#SLOW_VAR_NAMES + 1] = AUTO_HVAC_VARS[i] end
for i = 1, #FAN_VARS do SLOW_VAR_NAMES[#SLOW_VAR_NAMES + 1] = FAN_VARS[i] end
for i = 1, #AUX_HEAT_VARS do SLOW_VAR_NAMES[#SLOW_VAR_NAMES + 1] = AUX_HEAT_VARS[i] end
for _, vlist in pairs(LIGHT_VARS) do
  for i = 1, #vlist do
    SLOW_VAR_NAMES[#SLOW_VAR_NAMES + 1] = vlist[i]
  end
end

local hud_enabled = true
local main_visible = false
local last_ui_sig = nil
local logged_errors = 0
local logged_ui_error = false

local speed_acc = SPEED_INTERVAL
local slow_acc = SLOW_INTERVAL
local slow_dirty = true
local flash_clock = 0.0

-- warning timers and states
local alerts = {
  spawn_grace = 3.0,
  audio_stagger = 0.0,
  cd_radar = 0.0,
  radar_tier = 0,
  radar_sound_id = nil,
  cd_door_move = 0.0,
  door_move_active = false,
  door_sound_id = nil,
  cd_wrong_way = 0.0,
  wrong_way_sound_id = nil,
  cd_cabin_urgent = 0.0,
  cd_cabin_mild = 0.0,
  cd_engine = 0.0,
  cd_turbo = 0.0,
  cd_air = 0.0,
  cd_fuel = 0.0,
  turbo_high_sec = 0.0,
  speed_limit = nil,
  early_stops = 0,
  late_stops = 0,
  last_early_key = nil,
  last_late_key = nil,
}

-- distance to next stop tracking (wrong way, approach)
local nav = {
  stop_key = nil,
  dist = nil,
  min_dist = nil,
  peak_dist = nil,
  wrong_way = false,
  approaching = false,
  approach_chime_key = nil,
  src = nil,        -- "nav" or "line", the two sources are never mixed
  nil_sec = 0.0,    -- how long the nav distance is missing
  same_sec = 0.0,   -- how long the distance did not change
}

-- 0.5 s cache
local cache = {
  bar_x = NAV_RIGHT_EDGE + BAR_GAP,
  bar_width = 1231,
  duty_active = false,
  trip_done = false,
  line = nil,
  at_stop = false,
  stops_chain = nil,
  stops_passed = 0,
  stops_total = 0,
  stops_remaining = 0,
  curr_stop_key = nil,
  free_dest = nil,
  delay_text = nil,
  delay_color = "#4ADE80",
  pax_num = nil,
  pax_cap = nil,
  pax_cap_bus = nil,
  bus_file_norm = nil,
  fuel_is_ev = false,
  ev_ready = nil,
  profile = nil,        -- vehicle profile from aegis_cockpit
  selector_seen = false,
  fuel_pct = nil,
  fuel_text = nil,
  air_bar = nil,
  air_text = nil,
  eng_temp = nil,
  eng_temp_text = nil,
  cabin_temp = nil,
  cabin_text = "--.-°C",
  hvac_text = nil,
  hvac_color = "#94A3B8",
  hvac_icon = nil,
  turbo_entry = nil,
  turbo_temp = nil,
  door_cap = 3,
  door_hint = nil,
  door_count = nil,
  tickets_count = 0,
  distance_km = 0.0,
  crashes = 0,
  pedestrians = 0,
  game_clock = nil,
  sys_clock = nil,
  sys_tz_offset = nil,
  lt_park = false,
  lt_low = false,
  lt_high = false,
  lt_fog = false,
  lt_cabin = false,
  door_req_profile = nil,
  door_req_vars = nil,
  door_req = { 0, 0, 0, 0, 0 },
  door_req_latch = { 0, 0, 0, 0, 0 },
  last_stop_req = false,
  stop_hold = nil,      -- STOP lamp while people get off, see hold_stop
  slow_sig = "",
}

-- ---- data for the cockpit (udp 127.0.0.1:19870, src = "mh") ----
-- fast 25 Hz, slow 2 Hz, alert on change + 1 Hz, hud 1 Hz (texts on screen, the exe compares them)
local out = { seq = 0, sec = 0.0, n = 0, fast = nil, alert = nil, alert_sig = nil, alert_t = 0.0,
  slow_due = false, slow_n = 0, off_acc = 0.0, spec = nil,
  hl = 0.0, hide = false, off = false }   -- hl: life left of the last cockpit message, hide: cockpit on screen, off: F10 without the cockpit plugin

-- with the cockpit running the bar is not drawn, warnings, sounds and packets go on
-- no message for 3 s = the bar comes back by itself
-- counted in our own ticks, so a paused game does not bring it back
function out.headless()
  if out.hl > 0.0 then out.hl = out.hl - FAST_INTERVAL end
  if out.hl > 0.0 then
    if not out.hide then return false end
  elseif not out.off then
    return false
  end
  if main_visible then
    main_visible = false
    pcall(omsi.ui.remove, MAIN_PANEL_ID)
  end
  last_ui_sig = nil
  out.spec = nil
  return true
end

-- round with factor k
function out.round(v, k)
  return v ~= nil and math.floor(v * k + 0.5) / k or nil
end

-- send one packet
function out.send(kind, data)
  if not omsi or type(omsi.send) ~= "function" or type(omsi.json) ~= "table" then return end
  local now = omsi.util.now()
  if now - out.sec >= 1.0 or now < out.sec then
    out.sec, out.n = now, 0
  end
  if out.n >= 60 then return end          -- game limit is 100 packets/s per plugin
  out.n = out.n + 1
  out.seq = out.seq + 1
  data.v, data.src, data.seq, data.t = 1, "mh", out.seq, kind
  local s = omsi.json.encode(data)
  if type(s) == "string" and #s <= 7900 then omsi.send(out.port or 19870, s) end
end

-- power and engine state for the start sequence, only goes into the packet
function out.power(state, rpm)
  local f, e, on, r = out.fast, nil, nil, nil
  if state ~= nil then
    if type(state.electrics) == "boolean" then e = state.electrics end
    if type(state.engine) == "boolean" then on = state.engine end
  end
  -- cranking (150-300 rpm) is not running
  r = rpm >= 350
  if on == nil then on = r else on = on and (r or cache.fuel_is_ev == true) end
  f.elec = e
  f.eng_on = on
  f.ev_ready = cache.ev_ready == true
end

-- collect texts and colors of the panel in screen order
function out.texts(node, x, c)
  if type(node.text) == "string" then
    x[#x + 1] = node.text
    c[#c + 1] = tostring(node.color or "")
  end
  local ch = node.children
  if ch ~= nil then
    for i = 1, #ch do out.texts(ch[i], x, c) end
  end
  return x, c
end

-- outside temp from the game weather. unreadable = left out and the cockpit hides it
function out.outside()
  -- accept only sane temps
  local function good(ok, v)
    if ok and type(v) == "number" and v > -70 and v < 70 then return v end
    return nil
  end
  local v = nil
  if type(omsi.sys) == "function" then v = good(pcall(omsi.sys, "Weather_Temperature")) end
  if v == nil and type(omsi.weather) == "table" and type(omsi.weather.temperature) == "function" then
    v = good(pcall(omsi.weather.temperature))
  end
  return v
end

-- send the slow data
function out.slow()
  local chain = {}
  for i = 1, #(cache.stops_chain or {}) do
    local s = cache.stops_chain[i]
    chain[i] = { n = s.full or s.name, r = s.role }
  end
  return {
    veh = true, hud = true, file = cache.bus_file_norm, ndoor = cache.door_count,
    duty = cache.duty_active, done = cache.trip_done, line = cache.line, at_stop = cache.at_stop,
    chain = chain, passed = cache.stops_passed, total = cache.stops_total, left = cache.stops_remaining,
    dest = cache.free_dest, delay = cache.delay_sec,
    pax = cache.pax_num, cap = cache.pax_cap,
    fuel = cache.fuel_pct, ev = cache.fuel_is_ev, ready = cache.ev_ready, max_rpm = cache.max_rpm,
    air = cache.air_bar, eng = cache.eng_temp, cabin = cache.cabin_temp, hvac = cache.hvac_text, hv = cache.hvac_code or "",
    out_t = out.outside(),
    tickets = cache.tickets_count, early = alerts.early_stops, late = alerts.late_stops, km = cache.distance_km,
    clock = cache.game_clock, sys = cache.sys_clock, lim = alerts.speed_limit,
    park = cache.lt_park, low = cache.lt_low, high = cache.lt_high, fog = cache.lt_fog, salon = cache.lt_cabin,
  }
end

-- right after update_hud so panel and packets match
function out.flush()
  local f = out.fast
  if f == nil then
    out.off_acc = out.off_acc + FAST_INTERVAL
    if out.off_acc >= 0.5 then
      out.off_acc = 0.0
      local ok, v = pcall(omsi.has_vehicle)
      out.send("slow", { veh = ok and v == true, hud = hud_enabled })
    end
    return
  end
  local due = out.slow_due
  if due then
    out.slow_due = false
    out.send("slow", out.slow())
  end
  local a, now = out.alert, omsi.util.now()
  local sig = table.concat(a, ",")
  if sig ~= out.alert_sig or math.abs(now - out.alert_t) >= 1.0 then
    out.alert_sig, out.alert_t = sig, now
    out.send("alert", { radar = a[1], door = a[2], ww = a[3], appr = a[4], eng = a[5], air = a[6],
      turbo = a[7], cabin = a[8], fuel = a[9], stop = a[10] })
  end
  out.send("fast", f)
  if due and out.spec ~= nil then
    out.slow_n = out.slow_n + 1
    if out.slow_n % 2 == 1 then
      local x, c = out.texts(out.spec, {}, {})
      out.send("hud", { x = x, c = c })
    end
  end
end

-- log an error, limited
local function log_once_limited(msg)
  if logged_errors >= MAX_LOG_ERRORS then
    return
  end
  logged_errors = logged_errors + 1
  if omsi and type(omsi.log) == "function" then
    pcall(omsi.log, "[motor_hud] " .. tostring(msg))
  end
end

-- number or nil, no nan/inf
local function finite(v)
  if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
    return nil
  end
  return v
end

-- keep v between lo and hi
local function clamp(v, lo, hi)
  if v < lo then
    return lo
  elseif v > hi then
    return hi
  end
  return v
end

-- round to integer
local function round(v)
  if v >= 0 then
    return math.floor(v + 0.5)
  end
  return math.ceil(v - 0.5)
end

-- text width in px, for the fixed slots
local function measure_inter_px(str, size, weight)
  if type(str) ~= "string" or str == "" then
    return 0.0
  end
  local wt_mul = (weight == "bold") and 1.05 or ((weight == "medium") and 1.02 or 1.00)
  local total = 0.0
  local i = 1
  local len = #str
  while i <= len do
    local b = string.byte(str, i)
    local step = 1
    if b >= 240 then
      step = 4
    elseif b >= 224 then
      step = 3
    elseif b >= 192 then
      step = 2
    end
    local ch = string.sub(str, i, i + step - 1)
    total = total + (INTER_ADV[ch] or 0.58)
    i = i + step
  end
  return total * (size or 12) * wt_mul
end

-- add empty space
local function add_space(parent, px)
  local r = math.floor((px or 0) * 10.0 + 0.5) * 0.1
  if r >= 0.5 then
    parent[#parent + 1] = { type = "space", size = r }
  end
end

-- text right aligned in a fixed slot
local function add_fixed_slot(parent, gap_before, slot_w, text, size, weight, color, align_left)
  local s = tostring(text or "")
  local tw = measure_inter_px(s, size, weight)
  local pad = math.max(0.0, slot_w - tw)
  if align_left then
    add_space(parent, gap_before)
    parent[#parent + 1] = {
      type = "text",
      text = s,
      size = size,
      weight = weight,
      color = color,
      wrap = false,
    }
    add_space(parent, pad)
  else
    add_space(parent, (gap_before or 0) + pad)
    parent[#parent + 1] = {
      type = "text",
      text = s,
      size = size,
      weight = weight,
      color = color,
      wrap = false,
    }
  end
end

-- badge in a fixed slot
local function add_fixed_badge(parent, gap_before, slot_w, text, bg_col, txt_col, weight)
  local s = tostring(text or "")
  -- badge width = text + about 12 px padding
  local bw = measure_inter_px(s, 11, weight or "bold") + 12.0
  local pad = math.max(0.0, slot_w - bw)
  add_space(parent, (gap_before or 0) + pad)
  parent[#parent + 1] = {
    type = "badge",
    text = s,
    color = bg_col,
    text_color = txt_col,
    weight = weight or "bold",
  }
end

-- cut text without breaking utf8
local function utf8_truncate(str, max_chars)
  if type(str) ~= "string" then
    return ""
  end
  local s = (str:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " "))
  local chars = 0
  local cut_byte = nil
  local i = 1
  local len = #s
  while i <= len do
    local b = string.byte(s, i)
    local step = 1
    if b >= 240 then
      step = 4
    elseif b >= 224 then
      step = 3
    elseif b >= 192 then
      step = 2
    end
    chars = chars + 1
    if chars == max_chars - 1 then
      cut_byte = i + step - 1
    elseif chars > max_chars then
      if cut_byte ~= nil then
        return string.sub(s, 1, cut_byte) .. ".."
      end
      return string.sub(s, 1, i - 1) .. ".."
    end
    i = i + step
  end
  return s
end

-- pcall wrapper
local function safe_call(fn, ...)
  if type(fn) ~= "function" then
    return nil
  end
  local ok, a, b, c = pcall(fn, ...)
  if not ok then
    return nil
  end
  return a, b, c
end

-- read one bus var
local function safe_var(name)
  if not omsi or type(omsi.var) ~= "function" then
    return nil
  end
  local ok, val = pcall(omsi.var, name)
  if not ok then
    return nil
  end
  return finite(val)
end

-- read many vars at once
local function read_vars_batch(names)
  local out = {}
  if omsi and type(omsi.bus) == "table" and type(omsi.bus.get_vars) == "function" then
    local ok, tbl = pcall(omsi.bus.get_vars, names)
    if ok and type(tbl) == "table" then
      for k, v in pairs(tbl) do
        local fv = finite(v)
        if fv ~= nil then
          out[k] = fv
        end
      end
      return out
    end
  end
  for i = 1, #names do
    local n = names[i]
    local fv = safe_var(n)
    if fv ~= nil then
      out[n] = fv
    end
  end
  return out
end

-- are we in a bus
local function has_vehicle()
  if not omsi or type(omsi.has_vehicle) ~= "function" then
    return false
  end
  local ok, res = pcall(omsi.has_vehicle)
  return ok and res == true
end

-- stop the radar sound
local function stop_radar_alarm()
  if alerts.radar_sound_id ~= nil then
    local sid = alerts.radar_sound_id
    alerts.radar_sound_id = nil
    if omsi and type(omsi.audio) == "table" and type(omsi.audio.stop) == "function" then
      pcall(omsi.audio.stop, sid)
    end
  end
  alerts.radar_tier = 0
  alerts.cd_radar = 0.0
end

-- stop the door sound
local function stop_door_alarm()
  if alerts.door_sound_id ~= nil then
    local sid = alerts.door_sound_id
    alerts.door_sound_id = nil
    if omsi and type(omsi.audio) == "table" and type(omsi.audio.stop) == "function" then
      pcall(omsi.audio.stop, sid)
    end
  end
  alerts.door_move_active = false
  alerts.cd_door_move = 0.0
end

-- stop the wrong way sound
local function stop_wrong_way_alarm()
  if alerts.wrong_way_sound_id ~= nil then
    local sid = alerts.wrong_way_sound_id
    alerts.wrong_way_sound_id = nil
    if omsi and type(omsi.audio) == "table" and type(omsi.audio.stop) == "function" then
      pcall(omsi.audio.stop, sid)
    end
  end
  alerts.cd_wrong_way = 0.0
end

-- start tracking a new stop
local function reset_nav_tracking(new_key, new_dist)
  stop_wrong_way_alarm()
  nav.stop_key = new_key
  nav.dist = new_dist
  nav.min_dist = new_dist
  nav.peak_dist = new_dist
  nav.wrong_way = false
  nav.approaching = false
  nav.same_sec = 0.0
end

-- profile of the current bus, nil if missing or from another bus
local function vehicle_profile()
  local p = cache.profile
  if p ~= nil and cache.bus_file_norm ~= nil and p.file == cache.bus_file_norm then
    return p
  end
  return nil
end

-- hide the bar and stop all sounds
local function hide_panel()
  stop_radar_alarm()
  stop_door_alarm()
  stop_wrong_way_alarm()
  last_ui_sig = nil
  out.spec = nil
  if omsi and type(omsi.ui) == "table" and type(omsi.ui.remove) == "function" then
    if main_visible then
      main_visible = false
      pcall(omsi.ui.remove, MAIN_PANEL_ID)
    end
  else
    main_visible = false
  end
end

-- radar sound, 3 levels
local function play_radar_siren(tier)
  if not HK.snd.on("speed") then return false end
  local wav = WAV_RADAR_T1
  local vol = 0.34
  if tier == 2 then
    wav = WAV_RADAR_T2
    vol = 0.44
  elseif tier >= 3 then
    wav = WAV_RADAR_T3
    vol = 0.56
  end
  if omsi and type(omsi.audio) == "table" and type(omsi.audio.play) == "function" then
    local ok, id, reason = pcall(omsi.audio.play, wav, { volume = vol })
    if ok and id ~= nil then
      alerts.radar_sound_id = id
      return true
    end
    if not ok then
      log_once_limited("radar sound error: " .. tostring(id))
    elseif reason ~= nil then
      log_once_limited("radar sound missing (" .. wav .. "): " .. tostring(reason))
    end
  end
  return false
end

-- wrong way sound
local function play_wrong_way_alarm()
  if not HK.snd.on("wrong") then return false end
  if omsi and type(omsi.audio) == "table" and type(omsi.audio.play) == "function" then
    local ok, id, reason = pcall(omsi.audio.play, WAV_WRONG_WAY, { volume = 0.46 })
    if ok and id ~= nil then
      alerts.wrong_way_sound_id = id
      return true
    end
    if not ok then
      log_once_limited("wrong way sound error: " .. tostring(id))
    elseif reason ~= nil then
      log_once_limited("wrong way sound missing: " .. tostring(reason))
    end
  end
  return false
end

-- open door sound
local function play_door_move_alarm()
  if not HK.snd.on("door") then return false end
  if omsi and type(omsi.audio) == "table" and type(omsi.audio.play) == "function" then
    local ok, id, reason = pcall(omsi.audio.play, WAV_DOOR_MOVE, { volume = 0.86 })
    if ok and id ~= nil then
      alerts.door_sound_id = id
      return true
    end
    if not ok then
      log_once_limited("door alarm error: " .. tostring(id))
    elseif reason ~= nil then
      log_once_limited("door alarm sound missing: " .. tostring(reason))
    end
  end
  return false
end

-- soft chime, never two at once
local function play_alert_sound(wav_name, vol, id)
  if alerts.audio_stagger > 0 or not HK.snd.on(id) then
    return false
  end
  alerts.audio_stagger = AUDIO_STAGGER
  if omsi and type(omsi.audio) == "table" and type(omsi.audio.play) == "function" then
    local ok, id, reason = pcall(omsi.audio.play, wav_name, { volume = vol or 0.30 })
    if ok and id ~= nil then
      return true
    end
    if not ok then
      log_once_limited("sound error (" .. tostring(wav_name) .. "): " .. tostring(id))
    elseif reason ~= nil then
      log_once_limited("sound missing (" .. tostring(wav_name) .. "): " .. tostring(reason))
    end
  end
  return false
end

-- color by rpm
local function rpm_color(rpm)
  if rpm < 50 then
    return "#64748B", "#94A3B8"
  elseif rpm > 2200 then
    return "#EF4444", "#FCA5A5"
  elseif rpm > 1800 then
    return "#F59E0B", "#FDE68A"
  else
    return "#22C55E", "#F8FAFC"
  end
end

-- delay text: early yellow, on time green, late red
local function format_delay(sec)
  sec = finite(sec)
  if sec == nil then
    return nil, "#94A3B8"
  end
  local abs_s = round(math.abs(sec))
  local m = math.floor(abs_s / 60)
  local s = abs_s % 60
  local sign = ""
  if abs_s > 0 then
    sign = sec < 0 and "−" or "+"
  end
  local txt = string.format("%s%d:%02d", sign, m, s)
  if sec < -45 then
    return txt, "#FBBF24"
  elseif sec > 120 then
    return txt, "#F87171"
  else
    return txt, "#4ADE80"
  end
end

-- heating / ac / fan state
local function compute_hvac(sv)
  local has_any = false
  local ac_on = false
  local auto_on = false
  local aux_heat_on = false
  local fan_label, fan_n = nil, nil
  local fan_active = false

  local unit_off = sv["Klimageraet_off"]
  if unit_off ~= nil then
    has_any = true
  end
  local force_off = (unit_off ~= nil and unit_off >= 0.5)

  for i = 1, #AC_VARS do
    local v = sv[AC_VARS[i]]
    if v ~= nil then
      has_any = true
      if v >= 0.5 then
        ac_on = true
      end
    end
  end

  local ac_rpm = sv["cp_klima_RPM"]
  if ac_rpm ~= nil then
    has_any = true
    if ac_rpm >= 0.2 then
      ac_on = true
    end
  end

  for i = 1, #AUTO_HVAC_VARS do
    local v = sv[AUTO_HVAC_VARS[i]]
    if v ~= nil then
      has_any = true
      if v >= 0.5 then
        auto_on = true
      end
    end
  end

  for i = 1, #AUX_HEAT_VARS do
    local v = sv[AUX_HEAT_VARS[i]]
    if v ~= nil then
      has_any = true
      if v >= 0.5 then
        aux_heat_on = true
      end
    end
  end

  for i = 1, #FAN_VARS do
    local v = sv[FAN_VARS[i]]
    if v ~= nil then
      has_any = true
      local av = math.abs(v)
      if av >= 0.05 then
        fan_active = true
        if av > 5.0 then
          fan_n = clamp(round(av), 0, 100)
          fan_label, fan_n = T(T("Fan %d%%"), fan_n), "F" .. fan_n .. "%"
        elseif av < 0.95 then
          fan_n = clamp(round(av * 3.0), 1, 3)
          fan_label, fan_n = T(T("Fan %d"), fan_n), "F" .. fan_n
        else
          fan_n = round(av)
          fan_label, fan_n = T(T("Fan %d"), fan_n), "F" .. fan_n
        end
        break
      end
    end
  end

  if not has_any then
    return nil, nil, nil
  end
  if force_off then
    return T("Off"), "#FFFFFF48", "air"
  end
  if ac_on then
    if fan_active and fan_label ~= nil then
      return T("AC") .. " · " .. fan_n, "#38BDF8", "ac_unit", "cool"
    end
    return T("AC"), "#38BDF8", "ac_unit", "cool"
  end
  -- a heater that runs says more than "auto", many buses switch the automatic on by themselves
  if auto_on and not aux_heat_on then
    if fan_active and fan_label ~= nil then
      return "HVAC · " .. fan_n, "#34D399", "ac_unit"
    end
    return T("HVAC auto"), "#34D399", "ac_unit"
  end
  if fan_active and fan_label ~= nil then
    if aux_heat_on then
      return T("Heat fan") .. " · " .. fan_n, "#FB923C", "air", "heat"
    end
    return fan_label, "#FBBF24", "air"
  end
  if aux_heat_on then
    return T("Heater on"), "#FB923C", "air", "heat"
  end
  return T("Off"), "#FFFFFF48", "air"
end

-- door count hint from the .bus file name (2D, 3-tuer ...)
local function parse_bus_door_hint(path)
  if type(path) ~= "string" or path == "" then
    return nil
  end
  local low = string.lower(path)
  local base = string.match(low, "([^/\\]+)$") or low
  local d = string.match(base, "[^%d]([2-5])door")
    or string.match(base, "^([2-5])door")
    or string.match(base, "[^%d]([2-5])[_%-]?tuer")
    or string.match(base, "[^%d]([2-5])[_%-]?drzwi")
    or string.match(base, "[^%da-z]([2-5])d[^a-z]")
    or string.match(base, "[^%da-z]([2-5])d%.bus")
    or string.match(base, "([2-5])d_")
    or string.match(base, "_([2-5])t[^a-z]")
  if d ~= nil then
    return tonumber(d)
  end
  return nil
end

-- trip, next 5 stops, passed/left count
local function build_trip_cache()
  cache.duty_active = false
  cache.trip_done = false
  cache.line = nil
  cache.at_stop = false
  cache.stops_chain = nil
  cache.stops_passed = 0
  cache.stops_total = 0
  cache.stops_remaining = 0
  cache.curr_stop_key = nil
  cache.free_dest = nil
  cache.delay_text = nil
  cache.delay_sec = nil
  cache.delay_color = "#4ADE80"

  local duty_mod = omsi and omsi.duty
  local active = (type(duty_mod) == "table" and safe_call(duty_mod.active) == true)

  if active then
    local d = safe_call(duty_mod.get)
    if type(d) == "table" then
      cache.duty_active = true
      cache.trip_done = (d.trip_done == true)
      cache.at_stop = (d.at_stop == true)
      if d.line ~= nil and tostring(d.line) ~= "" then
        -- d.line is only the timetable name on some maps, the trip itself knows the line
        local key = tostring(d.line) .. "|" .. tostring(d.tour) .. "|" .. tostring(d.trip_name)
        if key ~= cache.line_key then
          cache.line_key, cache.line_own = key, nil
          local tour = safe_call(duty_mod.tour)
          for _, tr in ipairs(type(tour) == "table" and type(tour.trips) == "table" and tour.trips or {}) do
            local own = type(tr.line) == "string" and tr.line or ""
            if own ~= "" and tr.name == d.trip_name then cache.line_own = own break end
            -- "Monday - Thursday": the other trips have real lines, so this one is an empty run
            if own ~= "" and own ~= d.line and not tostring(d.line):find("%d") then cache.line_own = "" end
          end
        end
        cache.line = cache.line_own ~= "" and utf8_truncate(cache.line_own or tostring(d.line), 7) or nil
      end

      local delay_val = finite(d.delay)
      if delay_val == nil then
        delay_val = finite(safe_call(duty_mod.delay))
      end
      cache.delay_text, cache.delay_color = format_delay(delay_val)
      cache.delay_sec = delay_val

      local raw_stops = safe_call(duty_mod.stops)
      local calling = {}
      if type(raw_stops) == "table" then
        for i = 1, #raw_stops do
          local st = raw_stops[i]
          if type(st) == "table" and st.stops ~= false and not st.closed and st.name ~= nil and st.name ~= "" then
            calling[#calling + 1] = st
          end
        end
      end

      if #calling > 0 then
        cache.stops_total = #calling
        if cache.trip_done then
          cache.stops_passed = #calling
          cache.stops_remaining = 0
          return
        end

        local next_num = (type(d.next_stop) == "table") and d.next_stop.number or nil
        local next_name = (type(d.next_stop) == "table") and d.next_stop.name or nil
        local curr_idx = nil

        if next_num ~= nil then
          for i = 1, #calling do
            if calling[i].number == next_num then
              curr_idx = i
              break
            end
          end
        end
        if curr_idx == nil then
          for i = 1, #calling do
            if not calling[i].passed then
              curr_idx = i
              break
            end
          end
        end
        if curr_idx == nil and next_name ~= nil then
          for i = 1, #calling do
            if calling[i].name == next_name then
              curr_idx = i
              break
            end
          end
        end
        if curr_idx == nil then
          curr_idx = #calling
        end

        cache.stops_passed = math.max(0, curr_idx - 1)
        cache.stops_remaining = math.max(0, #calling - cache.stops_passed)
        cache.curr_stop_key = tostring(cache.line or "") .. ":" .. tostring(calling[curr_idx].number or curr_idx) .. ":" .. tostring(calling[curr_idx].name or "")

        local chain = {}
        if curr_idx > 1 then
          chain[#chain + 1] = { name = utf8_truncate(calling[curr_idx - 1].name, 13), full = tostring(calling[curr_idx - 1].name), role = "prev" }
        elseif type(d.previous_stop) == "table" and d.previous_stop.name and d.previous_stop.name ~= "" then
          chain[#chain + 1] = { name = utf8_truncate(d.previous_stop.name, 13), full = tostring(d.previous_stop.name), role = "prev" }
        end

        chain[#chain + 1] = { name = utf8_truncate(calling[curr_idx].name, 17), full = tostring(calling[curr_idx].name), role = "curr" }

        local max_ahead = (curr_idx == 1 and #chain == 1) and 4 or 3
        local added = 0
        for j = curr_idx + 1, #calling do
          if added >= max_ahead then
            break
          end
          added = added + 1
          chain[#chain + 1] = {
            name = utf8_truncate(calling[j].name, 13), full = tostring(calling[j].name),
            role = "next" .. tostring(added),
          }
        end
        cache.stops_chain = chain
      elseif not cache.trip_done then
        local chain = {}
        if type(d.previous_stop) == "table" and d.previous_stop.name and d.previous_stop.name ~= "" then
          chain[#chain + 1] = { name = utf8_truncate(d.previous_stop.name, 14), full = tostring(d.previous_stop.name), role = "prev" }
        end
        if type(d.next_stop) == "table" and d.next_stop.name and d.next_stop.name ~= "" then
          chain[#chain + 1] = { name = utf8_truncate(d.next_stop.name, 18), full = tostring(d.next_stop.name), role = "curr" }
          cache.curr_stop_key = tostring(cache.line or "") .. ":" .. tostring(d.next_stop.number or "") .. ":" .. tostring(d.next_stop.name)
        end
        if d.terminus and d.terminus ~= "" and (#chain == 0 or chain[#chain].name ~= utf8_truncate(d.terminus, 18)) then
          chain[#chain + 1] = { name = utf8_truncate(d.terminus, 14), full = tostring(d.terminus), role = "next1" }
        end
        if #chain > 0 then
          cache.stops_chain = chain
        end
      end
      return
    end
  end

  local dest_name = nil
  if omsi and type(omsi.bus) == "table" and type(omsi.bus.destination) == "function" then
    local dn = safe_call(omsi.bus.destination)
    if type(dn) == "string" and dn ~= "" then
      dest_name = dn
    end
  end
  if dest_name == nil and omsi and type(omsi.info) == "function" then
    local info = safe_call(omsi.info)
    if type(info) == "table" then
      local cand = info.terminus or info.destination
      if type(cand) == "string" and cand ~= "" then
        dest_name = cand
      end
    end
  end
  if dest_name ~= nil then
    cache.free_dest = utf8_truncate(dest_name, 22)
  end
end

-- 5 Hz: speed limit, wrong way, approach, timers
local function tick_alerts_and_nav(dt, signed_speed, is_reverse)
  if alerts.spawn_grace > 0 then alerts.spawn_grace = math.max(0, alerts.spawn_grace - dt) end
  if alerts.audio_stagger > 0 then alerts.audio_stagger = math.max(0, alerts.audio_stagger - dt) end
  if alerts.cd_wrong_way > 0 then alerts.cd_wrong_way = math.max(0, alerts.cd_wrong_way - dt) end
  if alerts.cd_cabin_urgent > 0 then alerts.cd_cabin_urgent = math.max(0, alerts.cd_cabin_urgent - dt) end
  if alerts.cd_cabin_mild > 0 then alerts.cd_cabin_mild = math.max(0, alerts.cd_cabin_mild - dt) end
  if alerts.cd_engine > 0 then alerts.cd_engine = math.max(0, alerts.cd_engine - dt) end
  if alerts.cd_turbo > 0 then alerts.cd_turbo = math.max(0, alerts.cd_turbo - dt) end
  if alerts.cd_air > 0 then alerts.cd_air = math.max(0, alerts.cd_air - dt) end
  if alerts.cd_fuel > 0 then alerts.cd_fuel = math.max(0, alerts.cd_fuel - dt) end

  if omsi and type(omsi.map) == "table" and type(omsi.map.speed_limit) == "function" then
    local lim = finite(safe_call(omsi.map.speed_limit))
    if lim ~= nil and lim > 0 then
      alerts.speed_limit = lim
    else
      alerts.speed_limit = nil
    end
  end

  -- wrong way and approach only on an active trip
  if not cache.duty_active or cache.trip_done or cache.curr_stop_key == nil then
    reset_nav_tracking(nil, nil)
    return
  end

  -- the nav distance has small gaps, freeze for up to 3 s
  -- then switch to the line distance and start tracking again
  local dist, src = nil, "nav"
  if omsi and type(omsi.info_value) == "function" then
    dist = finite(safe_call(omsi.info_value, "next_stop_distance_nav"))
    if dist ~= nil then
      nav.nil_sec = 0.0
    else
      nav.nil_sec = nav.nil_sec + dt
      if nav.nil_sec < 3.0 and nav.src == "nav" and nav.stop_key == cache.curr_stop_key and nav.dist ~= nil then
        return
      end
      dist = finite(safe_call(omsi.info_value, "next_stop_distance"))
      src = "line"
    end
  end
  if dist == nil or dist < 0 then
    reset_nav_tracking(cache.curr_stop_key, nil)
    return
  end

  -- new stop, new source or an impossible jump: start tracking again
  nav.same_sec = nav.same_sec + dt
  local max_step = 12.0 + 2.0 * math.abs(signed_speed) / 3.6 * nav.same_sec
  if nav.stop_key ~= cache.curr_stop_key or nav.src ~= src or nav.dist == nil
      or math.abs(dist - nav.dist) > max_step then
    reset_nav_tracking(cache.curr_stop_key, dist)
  elseif dist ~= nav.dist then
    nav.same_sec = 0.0
  end
  nav.src = src

  nav.dist = dist

  -- close to the stop but not at it
  nav.approaching = (not cache.at_stop and dist <= APPROACH_METERS and dist > 12.0)

  if cache.at_stop then
    nav.wrong_way = false
    stop_wrong_way_alarm()
    nav.min_dist = dist
    nav.peak_dist = dist
    return
  end

  -- the cockpit sees us on the route: the road only bends away from the stop
  local route = out.hl > 0 and out.route or nil
  if route == 1 then
    nav.wrong_way = false
    stop_wrong_way_alarm()
    nav.min_dist = dist
    nav.peak_dist = dist
    return
  end
  local limit = (src == "line" and route ~= 2) and WRONG_WAY_LINE_METERS or WRONG_WAY_METERS

  -- only while driving forward
  if not is_reverse and signed_speed > 2.5 then
    if nav.min_dist == nil or dist < nav.min_dist then
      nav.min_dist = dist
    end

    if nav.wrong_way then
      if nav.peak_dist == nil or dist > nav.peak_dist then
        nav.peak_dist = dist
      elseif dist <= (nav.peak_dist - 5.0) then
        -- getting closer again, warning off
        nav.wrong_way = false
        stop_wrong_way_alarm()
        nav.min_dist = dist
        nav.peak_dist = dist
      end
    else
      if nav.min_dist ~= nil and (dist - nav.min_dist) >= limit then
        nav.wrong_way = true
        nav.peak_dist = dist
      end
    end
  end
end

-- stop requests per door, only real vars, never guess a door
local function is_req_on(tbl, ...)
  for i = 1, select("#", ...) do
    local k = select(i, ...)
    local v = tbl[k]
    if v ~= nil and v >= 0.5 then
      return true
    end
  end
  return false
end

-- most buses switch the stop lamp off when a door opens. we keep it on until everybody who wanted to get off is out
local function hold_stop(req, open, spd)
  local h, now = cache.stop_hold, omsi.util.now()
  if req then
    cache.stop_hold = { seen = now }
    return true
  end
  if h == nil then return false end
  if math.abs(spd) > 5.0 or (h.open and not open) or (not h.open and now - h.seen > 1.5) then   -- drives on, doors shut, or taken back by the driver
    cache.stop_hold = nil
    return false
  end
  if not open then return true end                    -- lamp went off just before the door moves
  if not h.open then h.open, h.last, h.look = true, now + 1.0, 0 end      -- they need a moment to start walking
  if now - h.look >= 0.4 then
    h.look = now
    local list = type(omsi.people) == "table" and type(omsi.people.list) == "function" and safe_call(omsi.people.list, 25) or nil
    for _, q in ipairs(type(list) == "table" and list or {}) do
      if q.aboard == true and q.state == "leaving" then h.last = now break end
    end
  end
  if now - h.last > 1.0 then cache.stop_hold = nil return false end
  return true
end

-- find out which request vars this bus uses
local function detect_door_req_profile()
  local pv = read_vars_batch(DOOR_REQ_PROBE_VARS)
  local active_vars = {}
  for i = 1, #DOOR_REQ_PROBE_VARS do
    local vn = DOOR_REQ_PROBE_VARS[i]
    if pv[vn] ~= nil then
      active_vars[#active_vars + 1] = vn
    end
  end
  cache.door_req_vars = active_vars

  local bnorm = cache.bus_file_norm or ""
  -- Conecto also has PAX_Exit0_state, so test the door buttons first
  if pv["door_2_wunsch"] ~= nil or pv["door_3_wunsch"] ~= nil then
    cache.door_req_profile = "hh_conecto_wunsch"
  elseif pv["PAX_Exit0_state"] ~= nil or pv["PAX_Exit2_state"] ~= nil then
    cache.door_req_profile = "solaris_all_door"
  elseif pv["haltewunsch_1"] ~= nil and (pv["haltewunsch_3"] ~= nil or pv["haltewunschlampe_1"] ~= nil) then
    cache.door_req_profile = "cobra_hw_1_to_4"
  elseif pv["haltewunsch_1"] ~= nil and pv["haltewunsch_2"] ~= nil then
    cache.door_req_profile = "volvo_scania_hw_1_2"
  elseif pv["haltewunsch_2"] ~= nil or pv["haltewunsch_3"] ~= nil or pv["haltewunsch_4"] ~= nil then
    cache.door_req_profile = "vdv_multi_hw"
  elseif pv["PAXReq_23_was_active"] ~= nil or pv["PAXReq_45_was_active"] ~= nil then
    cache.door_req_profile = "neoman_paxreq"
  elseif (string.find(bnorm, "nrm", 1, true) ~= nil or string.find(bnorm, "routemaster", 1, true) ~= nil)
      and pv["PAX_Exit0_Req"] ~= nil and pv["PAX_Exit1_Req"] ~= nil then
    cache.door_req_profile = "london_nrm"
  elseif pv["PAX_Exit2_Req"] ~= nil or (pv["PAX_Exit0_Req"] ~= nil and (cache.door_cap or 3) >= 2 and pv["PAX_Exit1_Req"] ~= nil) then
    cache.door_req_profile = "vdv_pax_exit"
  else
    cache.door_req_profile = "global_only"
  end
  return pv
end

-- exit -> door if there is no profile
local EXIT_DOOR_DEFAULT = {
  solaris_all_door    = { 1, 1, 2, 2, 3, 3, 4, 4 },
  hh_conecto_wunsch   = { 2, 3, 4 },
  cobra_hw_1_to_4     = { 2, 2, 3, 3 },
  volvo_scania_hw_1_2 = { 2, 2, 3, 3 },
  vdv_multi_hw        = { 2, 2, 3, 3, 4, 4, 5, 5 },
  neoman_paxreq       = { 2, 2, 3, 3, 4, 4 },
  london_nrm          = { 2, 3 },
  vdv_pax_exit        = { 2, 2, 3, 3, 4, 4, 5, 5 },
}

-- map a request to the real door of that exit (from the bus script, 0 = unused)
local function apply_exit_requests(pv, prof, req)
  local vp = vehicle_profile()
  local map = (vp and vp.exits) or EXIT_DOOR_DEFAULT[prof]
  if map == nil then return end
  for i = 1, #map do
    local door = map[i]
    if door >= 1 and door <= 5 and req[door] == 0 then
      local n = tostring(i - 1)
      if is_req_on(pv, "PAX_Exit" .. n .. "_Req")
          or (prof == "solaris_all_door" and is_req_on(pv, "PAX_Exit" .. n .. "_state")) then
        req[door] = 1
      end
    end
  end
end

-- refresh the door requests
local function refresh_door_requests(doors_pos, global_stop_req)
  local pv = nil
  if cache.door_req_profile == nil or cache.door_req_vars == nil then
    pv = detect_door_req_profile()
  elseif #cache.door_req_vars > 0 then
    pv = read_vars_batch(cache.door_req_vars)
  else
    pv = {}
  end

  local prof = cache.door_req_profile or "global_only"
  local req = { 0, 0, 0, 0, 0 }
  local dcap = cache.door_cap or 3

  apply_exit_requests(pv, prof, req)

  if prof == "solaris_all_door" then
    if dcap >= 2 and is_req_on(pv, "door_kinderwagenwunsch") then req[2] = 2 end

  elseif prof == "hh_conecto_wunsch" then
    if is_req_on(pv, "door_2_wunsch", "haltewunsch") then req[2] = 1 end
    if is_req_on(pv, "door_3_wunsch") or (pv["door_67_wunsch"] == nil and is_req_on(pv, "haltewunsch_2")) then req[3] = 1 end
    if is_req_on(pv, "door_67_wunsch") then req[4] = 1 end
    if is_req_on(pv, "door_kinderwagenwunsch", "door_kinderwagen") then req[2] = 2 end
    if is_req_on(pv, "door_kinderwagenwunsch2", "door_kinderwagen2") then req[3] = 2 end
    if is_req_on(pv, "door_kinderwagenwunsch3", "door_kinderwagen3") then req[4] = 2 end

  elseif prof == "cobra_hw_1_to_4" then
    if is_req_on(pv, "haltewunsch_1", "haltewunschlampe_1") then req[1] = 1 end
    if is_req_on(pv, "haltewunsch_2", "haltewunschlampe_2") then req[2] = 1 end
    if is_req_on(pv, "haltewunsch_3", "haltewunschlampe_3") then req[3] = 1 end
    if is_req_on(pv, "haltewunsch_4", "haltewunschlampe_4") then req[4] = 1 end

  elseif prof == "volvo_scania_hw_1_2" then
    if is_req_on(pv, "haltewunsch_1") then req[2] = 1 end
    if is_req_on(pv, "haltewunsch_2", "haltewunschlampe2") then req[3] = 1 end
    if is_req_on(pv, "door_kinderwagenwunsch", "door_kinderwagenwunsch1") then req[2] = 2 end

  elseif prof == "vdv_multi_hw" then
    if is_req_on(pv, "haltewunsch", "haltewunschlampe") then req[2] = 1 end
    if is_req_on(pv, "haltewunsch_2", "haltewunschlampe_2") then req[3] = 1 end
    if is_req_on(pv, "haltewunsch_3", "haltewunschlampe_3") then req[4] = 1 end
    if is_req_on(pv, "haltewunsch_4", "haltewunschlampe_4") then req[5] = 1 end
    if is_req_on(pv, "kinderwagenwunsch", "zf_kinderwagenwunsch", "rollstuhlwunsch", "zf_rollstuhlwunsch",
        "behindiwunsch", "zf_behindiwunsch", "door_kinderwagenwunsch", "haltewunsch_PMR", "haltewunschlampe_PMR") then
      req[2] = 2
    end
    if is_req_on(pv, "kinderwagenwunsch45", "zf_kinderwagenwunsch45", "behindiwunsch_2") then
      req[3] = 2
    end

  elseif prof == "neoman_paxreq" then
    if is_req_on(pv, "PAXReq_01_was_active", "PAXReq_1_was_active") then req[1] = 1 end
    if is_req_on(pv, "PAXReq_23_was_active") then req[2] = 1 end
    if is_req_on(pv, "PAXReq_45_was_active") then req[3] = 1 end
    if is_req_on(pv, "PAXReq_67_was_active") then req[4] = 1 end
    if dcap >= 2 and is_req_on(pv, "door_kinderwagenwunsch") then req[2] = 2 end

  elseif prof == "london_nrm" then
    if is_req_on(pv, "cp_wheelchair_request") then req[2] = 2 end

  elseif prof == "vdv_pax_exit" then
    if dcap >= 2 and is_req_on(pv, "door_kinderwagenwunsch", "door_rollstuhlwunsch",
        "Haltewunsch_Rollstuhl", "door_wheelchair", "vdv_kinderwagen", "cp_wheelchair_request") then
      req[2] = 2
    end

  else
    -- only a global stop signal: never invent a door number
    -- except the stroller switch that clearly belongs to door 2
    if dcap >= 2 and is_req_on(pv, "door_kinderwagenwunsch", "Schalter_Rollstuhl", "cp_wheelchair_request") then
      req[2] = 2
    end
  end

  -- hold the request until the door opens, avoids flicker
  local use_latch = (prof == "vdv_pax_exit" or prof == "london_nrm")
  local keep_latch = (global_stop_req ~= false) and (global_stop_req == true or is_req_on(pv, "haltewunsch", "haltewunschlampe"))

  for i = 1, 5 do
    local is_open = (doors_pos ~= nil and doors_pos[i] ~= nil and doors_pos[i] > 0.05)
    if is_open or i > dcap then
      req[i] = 0
      cache.door_req_latch[i] = 0
    elseif use_latch then
      if req[i] > 0 then
        if req[i] > cache.door_req_latch[i] then
          cache.door_req_latch[i] = req[i]
        end
      elseif keep_latch and cache.door_req_latch[i] > 0 then
        req[i] = cache.door_req_latch[i]
      else
        cache.door_req_latch[i] = 0
      end
    else
      cache.door_req_latch[i] = 0
    end
    cache.door_req[i] = req[i]
  end
end

-- refresh the 2 Hz cache
local function refresh_slow_cache(state)
  -- bar starts 5 px right of the navigator and goes to the edge
  local bar_x = NAV_RIGHT_EDGE + BAR_GAP
  local target_w = 1231
  if omsi and type(omsi.ui) == "table" and type(omsi.ui.screen) == "function" then
    local sw = finite(safe_call(omsi.ui.screen))
    if sw ~= nil and sw > (bar_x + 400) then
      target_w = math.floor(sw - bar_x)
    end
  end
  cache.bar_x = bar_x
  cache.bar_width = target_w

  -- 1. trip and stops
  build_trip_cache()

  -- 2. slow vars
  local sv = read_vars_batch(SLOW_VAR_NAMES)

  -- 3. passengers
  local pax = nil
  if omsi and type(omsi.bus) == "table" and type(omsi.bus.passengers) == "function" then
    local total = finite(safe_call(omsi.bus.passengers))
    if total ~= nil then
      pax = math.max(0, round(total))
    end
  end
  if pax == nil then
    local hc = sv["humans_count"] or (state and finite(state.passengers))
    if hc ~= nil then
      pax = math.max(0, round(hc))
    end
  end
  cache.pax_num = pax

  -- 4. fuel / battery %. tank content is always liters, size from the profile (else 250)
  local vp = vehicle_profile()
  local batt = vp and vp.batt or nil
  cache.max_rpm = vp and finite(vp.max_rpm) or nil
  local is_ev = (batt ~= nil and batt.ev == true)
  local fuel_pct = nil
  cache.ev_ready = nil
  if is_ev then
    local bv = safe_var(batt.var)
    if bv ~= nil then fuel_pct = bv / batt.max * 100.0 end
    if batt.ready ~= nil then
      cache.ev_ready = ((safe_var(batt.ready) or 0) >= 0.5)
    end
  else
    local tc = sv["engine_tank_content"]
    if tc == nil and state ~= nil then
      tc = finite(state.fuel)
    end
    if tc ~= nil then
      fuel_pct = tc / ((vp and vp.tank_l) or 250.0) * 100.0
    elseif sv["tank_percent"] ~= nil then
      fuel_pct = sv["tank_percent"] * 100.0   -- scripts give 0..1
    end
  end
  cache.fuel_is_ev = is_ev
  if fuel_pct ~= nil then
    local p = clamp(round(fuel_pct), 0, 100)
    cache.fuel_pct = p
    cache.fuel_text = string.format("%d%%", p)
  else
    cache.fuel_pct = nil
    cache.fuel_text = nil
  end

  -- 5. air pressure
  local p1 = sv["bremse_p_Tank01"]
  local p2 = sv["bremse_p_Tank02"]
  local p_raw = nil
  if p1 ~= nil and p2 ~= nil then
    local min_p = math.min(p1, p2)
    p_raw = (min_p > 1000 and min_p < 750000) and min_p or ((p1 + p2) * 0.5)
  else
    p_raw = p1 or p2 or sv["bremse_p_tank"]
  end
  if p_raw ~= nil then
    local bar = p_raw > 1000.0 and math.max(0, (p_raw - 100000.0) / 100000.0) or math.max(0, p_raw)
    cache.air_bar = bar
    cache.air_text = string.format("%.1f bar", bar)
  else
    cache.air_bar = nil
    cache.air_text = nil
  end

  -- 6. engine temp
  local et = sv["engine_temperature"] or sv["engine_temperatur"]
  if et ~= nil then
    cache.eng_temp = et
    cache.eng_temp_text = string.format("%d°C", round(et))
  else
    cache.eng_temp = nil
    cache.eng_temp_text = nil
  end

  -- 7. cabin temp, ac, fan
  local ct = sv["Cabinair_Temp"]
  cache.cabin_temp = ct
  if ct ~= nil then
    cache.cabin_text = string.format("%.1f°C", ct)
  else
    cache.cabin_text = "--.-°C"
  end
  cache.hvac_text, cache.hvac_color, cache.hvac_icon, cache.hvac_code = compute_hvac(sv)

  -- 8. which turbo var exists
  cache.turbo_entry = nil
  for i = 1, #TURBO_VARS do
    if sv[TURBO_VARS[i].name] ~= nil then
      cache.turbo_entry = TURBO_VARS[i]
      break
    end
  end
  cache.turbo_temp = nil
  for i = 1, #TURBO_TEMP_VARS do
    if sv[TURBO_TEMP_VARS[i]] ~= nil then
      cache.turbo_temp = sv[TURBO_TEMP_VARS[i]]
      break
    end
  end

  -- 9. real number of doors
  local trailers = 0
  if omsi and type(omsi.bus) == "table" and type(omsi.bus.trailers) == "function" then
    local tr = finite(safe_call(omsi.bus.trailers))
    if tr ~= nil and tr >= 0 then
      trailers = round(tr)
    end
  end
  local bus_file = nil
  if omsi and type(omsi.bus) == "table" and type(omsi.bus.file) == "function" then
    bus_file = safe_call(omsi.bus.file)
  end
  if type(bus_file) == "string" and #bus_file > 0 then
    local norm = string.lower((string.gsub(bus_file, "/", "\\")))
    if cache.bus_file_norm ~= norm then
      cache.bus_file_norm = norm
      if cache.pax_cap_bus ~= nil and cache.pax_cap_bus ~= norm then
        cache.pax_cap = nil
        cache.pax_cap_bus = nil
      end
    end
  end
  local dc = nil
  if omsi and type(omsi.bus) == "table" and type(omsi.bus.door_count) == "function" then
    local v = finite(safe_call(omsi.bus.door_count))
    if v ~= nil and v >= 1 then
      dc = clamp(round(v), 1, 5)
    end
  end
  -- best first: model animations (profile), door_count, file name guess
  local vp_doors = vehicle_profile()
  if vp_doors ~= nil and vp_doors.pairs ~= nil and #vp_doors.pairs >= 1 then
    dc = math.min(#vp_doors.pairs, 5)
  elseif vp_doors ~= nil and type(vp_doors.door_flags) == "table" and #vp_doors.door_flags >= 1 then
    dc = math.min(#vp_doors.door_flags, 5)
  end
  cache.door_count = dc

  local hint = parse_bus_door_hint(bus_file)
  cache.door_hint = hint
  if dc ~= nil then
    cache.door_cap = dc
  elseif hint ~= nil then
    cache.door_cap = hint
  elseif trailers >= 2 then
    cache.door_cap = 5
  elseif trailers == 1 then
    cache.door_cap = 4
  else
    cache.door_cap = 3
  end

  -- 10. session stats: tickets, distance, crashes
  local gstats = nil
  if omsi and type(omsi.game) == "table" and type(omsi.game.stats) == "function" then
    local gs = safe_call(omsi.game.stats)
    if type(gs) == "table" then
      gstats = gs
    end
  end

  local t_cnt = nil
  if omsi and type(omsi.bus) == "table" and type(omsi.bus.sales) == "function" then
    local a = safe_call(omsi.bus.sales)
    t_cnt = finite(a)
  end
  if t_cnt == nil and gstats ~= nil then
    t_cnt = finite(gstats.tickets)
  end
  cache.tickets_count = math.max(0, round(t_cnt or 0))

  if gstats ~= nil then
    cache.crashes = math.max(0, round(finite(gstats.crashes) or finite(gstats.heavy_crashes) or 0))
    cache.pedestrians = math.max(0, round(finite(gstats.pedestrians) or 0))
  end

  local api_km = nil
  if gstats ~= nil then
    api_km = finite(gstats.km)
  end
  if api_km == nil and omsi and type(omsi.bus) == "table" and type(omsi.bus.km_today) == "function" then
    api_km = finite(safe_call(omsi.bus.km_today))
  end
  if api_km == nil and state ~= nil then
    api_km = finite(state.km_today)
  end
  cache.distance_km = math.max(0.0, api_km or 0.0)

  -- 11. game clock and pc clock
  local gclk = nil
  if omsi and type(omsi.clock) == "function" then
    local c = safe_call(omsi.clock)
    if type(c) == "string" and #c >= 5 then
      gclk = c
    end
  end
  if gclk == nil and omsi and type(omsi.world) == "table" and type(omsi.world.time) == "function" then
    local wt = finite(safe_call(omsi.world.time))
    if wt ~= nil then
      local s = math.floor(wt) % 86400
      if s < 0 then s = s + 86400 end
      local hh = math.floor(s / 3600)
      local mm = math.floor((s % 3600) / 60)
      local ss = s % 60
      gclk = string.format("%02d:%02d:%02d", hh, mm, ss)
    end
  end
  cache.game_clock = gclk

  local sclk = nil
  if type(os) == "table" and type(os.date) == "function" then
    local ok_d, d = pcall(os.date, "%H:%M")
    if ok_d and type(d) == "string" and #d >= 4 then
      sclk = d
    end
  end
  if sclk == nil and cache.sys_tz_offset ~= nil
      and omsi and type(omsi.util) == "table"
      and type(omsi.util.now) == "function"
      and type(omsi.util.date) == "function" then
    local now_utc = finite(safe_call(omsi.util.now))
    if now_utc ~= nil then
      local dt_tbl = safe_call(omsi.util.date, now_utc + cache.sys_tz_offset)
      if type(dt_tbl) == "table" and dt_tbl.hour ~= nil and dt_tbl.minute ~= nil then
        sclk = string.format("%02d:%02d", math.floor(dt_tbl.hour), math.floor(dt_tbl.minute))
      end
    end
  end
  cache.sys_clock = sclk

  -- 12. lights: game api, then the mod vars
  local function any_light_var(list)
    local found = false
    for i = 1, #list do
      local v = sv[list[i]]
      if v ~= nil then
        found = true
        if v >= 0.5 then
          return true, true
        end
      end
    end
    return found, false
  end

  local hl_api = nil
  if omsi and type(omsi.bus) == "table" and type(omsi.bus.headlights) == "function" then
    hl_api = finite(safe_call(omsi.bus.headlights))
  end
  if hl_api == nil and state ~= nil then
    hl_api = finite(state.headlights)
  end

  local int_api = nil
  if omsi and type(omsi.bus) == "table" and type(omsi.bus.interior_light) == "function" then
    int_api = finite(safe_call(omsi.bus.interior_light))
  end

  local park_f, park_on = any_light_var(LIGHT_VARS.park)
  local low_f,  low_on  = any_light_var(LIGHT_VARS.low)
  local high_f, high_on = any_light_var(LIGHT_VARS.high)
  local _fog_f, fog_on  = any_light_var(LIGHT_VARS.fog)
  local _cab_f, cab_on  = any_light_var(LIGHT_VARS.cabin)

  cache.lt_park  = (park_f and park_on) or ((not park_f) and hl_api ~= nil and hl_api >= 1)
  cache.lt_low   = (low_f and low_on) or ((not low_f) and hl_api ~= nil and hl_api >= 2)
  cache.lt_high  = (high_f and high_on) or (hl_api ~= nil and hl_api >= 3)
  cache.lt_fog   = fog_on
  cache.lt_cabin = cab_on or (int_api ~= nil and int_api >= 0.1)

  -- 13. door requests
  refresh_door_requests(nil, nil)

  local dreq_sig = (cache.door_req[1] or 0)
    + (cache.door_req[2] or 0) * 3
    + (cache.door_req[3] or 0) * 9
    + (cache.door_req[4] or 0) * 27
    + (cache.door_req[5] or 0) * 81

  -- signature to see if something changed
  cache.slow_sig = string.format(
    "%d|%s|%s|%d|%d|%s|%s|%s|%s|%s|%s|%s|%s|%s|%d|%d|%d|%d|%d|%d|%d|%s|%s|%d%d%d%d%d|%d",
    cache.bar_width,
    tostring(cache.duty_active and (cache.line or "D") or (cache.free_dest or "F")),
    tostring(cache.curr_stop_key or ""),
    cache.stops_passed or 0,
    cache.stops_total or 0,
    tostring(cache.delay_text or ""),
    tostring(cache.pax_num or -1),
    tostring(cache.pax_cap or -1),
    tostring(cache.fuel_text or "") .. (cache.ev_ready and "R" or ""),
    tostring(cache.air_text or ""),
    tostring(cache.eng_temp_text or ""),
    tostring(cache.cabin_text or ""),
    tostring(cache.hvac_text or ""),
    tostring(cache.at_stop),
    cache.tickets_count or 0,
    cache.crashes or 0,
    cache.pedestrians or 0,
    alerts.early_stops or 0,
    alerts.late_stops or 0,
    round((cache.distance_km or 0.0) * 100),
    round(alerts.speed_limit or -1),
    tostring(cache.game_clock or ""),
    tostring(cache.sys_clock or ""),
    cache.lt_park and 1 or 0,
    cache.lt_low and 1 or 0,
    cache.lt_high and 1 or 0,
    cache.lt_fog and 1 or 0,
    cache.lt_cabin and 1 or 0,
    dreq_sig
  )
end

-- indicators and hazard
local function read_blinkers(fv, state)
  local bl = fv["lights_blinker_l"] or fv["C2_CP_Blinker_links"]
  local br = fv["lights_blinker_r"] or fv["C2_CP_Blinker_rechts"]
  local warn_flash = fv["lights_warnblinkgeber"]
  local warn_sw = fv["lights_sw_warnblinker"] or fv["cp_taster_warnblinker"] or fv["C2_CP_Blinker_warn"]

  local left_on = false
  local right_on = false
  local hazard_mode = (warn_sw ~= nil and warn_sw >= 0.5)

  if bl ~= nil or br ~= nil then
    left_on = (bl ~= nil and bl >= 0.5)
    right_on = (br ~= nil and br >= 0.5)
    if warn_flash ~= nil and warn_flash >= 0.5 then
      left_on = true
      right_on = true
      hazard_mode = true
    end
  else
    local wb = fv["lights_warnblinker"]
    if (warn_flash ~= nil and warn_flash >= 0.5) or (wb ~= nil and wb >= 0.5) then
      left_on = true
      right_on = true
      hazard_mode = true
    elseif state ~= nil and state.indicator ~= nil then
      local ind = state.indicator
      if ind == "left" or ind == -1 then
        left_on = true
      elseif ind == "right" or ind == 1 then
        right_on = true
      elseif ind == "hazard" or ind == 2 then
        left_on = true
        right_on = true
        hazard_mode = true
      end
    end
  end

  if state ~= nil and (state.indicator == "hazard" or state.indicator == 2) then
    hazard_mode = true
  end

  return left_on, right_on, hazard_mode
end

-- current gear
local function read_gear(fv, state)
  local g = nil
  if omsi and type(omsi.bus) == "table" and type(omsi.bus.gear) == "function" then
    g = finite(safe_call(omsi.bus.gear))
  end
  if g == nil and state ~= nil then
    g = finite(state.gear)
  end

  local gw = fv["antrieb_getr_gangwahl"]
  local ag = fv["antrieb_getr_aktugang"]
  if gw ~= nil and gw >= 0.5 then
    cache.selector_seen = true
  end

  -- the selector comes before gear(): many automatics (C2, NLC) say 1 in reverse
  -- selector: 0 = R, 1 = N, above = D. some buses never write it, so trust R only after it was non zero
  -- gang / requestedGear = -1 is reverse on Sprinter, NovaBus, Setra, SG 220, London
  local sel = gw ~= nil and round(gw) or nil
  if (sel == 0 and cache.selector_seen) or (ag ~= nil and ag < -0.5)
      or (fv["antrieb_getr_gang"] or 0) < -0.5 or (fv["ZFgearSelector_requestedGear"] or 0) < -0.5 then
    return "R", "#FBBF24"
  end

  if g ~= nil then
    local gi = round(g)
    if gi < 0 then
      return "R", "#FBBF24"
    elseif gi == 0 then
      -- standing in D gear() is 0 too, the selector knows
      if sel ~= nil and sel > 1 then
        return "D", "#38BDF8"
      end
      return "N", "#CBD5E1"
    else
      return "D" .. tostring(gi), "#38BDF8"
    end
  end

  if gw ~= nil then
    local gwi = round(gw)
    if gwi == 0 then
      return "R", "#FBBF24"
    elseif gwi == 1 then
      return "N", "#CBD5E1"
    elseif ag ~= nil and round(ag) >= 1 then
      return "D" .. tostring(round(ag)), "#38BDF8"
    else
      return "D", "#38BDF8"
    end
  end

  if ag ~= nil then
    local agi = round(ag)
    if agi < 0 then
      return "R", "#FBBF24"
    elseif agi == 0 then
      return "N", "#CBD5E1"
    else
      return "D" .. tostring(agi), "#38BDF8"
    end
  end

  return "N", "#94A3B8"
end

-- doors from leaf pairs: door_0/1 = door 1, door_2/3 = door 2 ...
local function read_doors(fv)
  -- leaves have other names in this bus: open / shut from the flags for the passengers
  local fp = vehicle_profile()
  if fp ~= nil and fp.pairs == nil and type(fp.door_flags) == "table" then
    local names, doors = {}, {}
    for _, d in ipairs(fp.door_flags) do for _, v in ipairs(d) do names[#names + 1] = v end end
    local pv = read_vars_batch(names)
    for i = 1, math.min(#fp.door_flags, 5) do
      doors[i] = 0
      for _, v in ipairs(fp.door_flags[i]) do if (pv[v] or 0) > 0.5 then doors[i] = 1 end end
    end
    if next(pv) ~= nil then return doors end
  end

  -- count known: read the leaves directly
  local n = cache.door_count
  if n ~= nil then
    local vp = vehicle_profile()
    local prefix = vp and vp.door_var
    if prefix == nil then
      prefix = (fv["door_2"] == nil and fv["door2"] ~= nil) and "door" or "door_"
    end
    local names = DOOR_LEAVES[prefix] or DOOR_LEAVES["door_"]
    local order = vp and vp.pairs
    local doors = {}
    for i = 1, n do
      local k = 2 * ((order and order[i]) or (i - 1))
      local a = names[k + 1] and fv[names[k + 1]]
      local b = names[k + 2] and fv[names[k + 2]]
      if a == nil and b == nil then
        doors = nil
        break
      end
      doors[i] = math.max(a or 0, b or 0)
    end
    if doors ~= nil then
      return doors
    end
  end

  local pair_defs = {
    { "door_0", "door_1" },
    { "door_2", "door_3" },
    { "door_4", "door_5" },
    { "door_6", "door_7" },
    { "door_8", "door_9" },
  }

  local has_pair_2 = (fv["door_2"] ~= nil or fv["door_3"] ~= nil)
  if has_pair_2 then
    local raw_pairs = {}
    local max_active_idx = 0
    for i = 1, #pair_defs do
      local a = fv[pair_defs[i][1]]
      local b = fv[pair_defs[i][2]]
      if a ~= nil or b ~= nil then
        local val = math.max(a or 0, b or 0)
        raw_pairs[i] = val
        if val > 0.05 then
          max_active_idx = i
        end
      end
    end

    local raw_count = #raw_pairs
    if raw_count > 0 then
      -- shared var lists have too many doors, limit them
      local cap = cache.door_cap or 3
      if max_active_idx > cap then
        cap = max_active_idx
        cache.door_cap = cap
      end
      local show_count = math.min(raw_count, cap)
      local doors = {}
      for i = 1, show_count do
        doors[i] = raw_pairs[i] or 0
      end
      return doors
    end
  end

  -- other buses: omsi.bus.doors(), in pairs
  local leaves = nil
  if omsi and type(omsi.bus) == "table" and type(omsi.bus.doors) == "function" then
    local res = safe_call(omsi.bus.doors)
    if type(res) == "table" and #res > 0 then
      leaves = res
    end
  end

  if leaves ~= nil then
    local n = #leaves
    -- always 2 leaves per door
    local pair_count = math.max(1, math.ceil(n / 2))
    local cap = cache.door_cap or 3
    if cache.door_hint ~= nil then
      cap = cache.door_hint
    end
    local count = math.min(pair_count, cap)
    local doors = {}
    for i = 1, count do
      local a = finite(leaves[2 * i - 1]) or 0
      local b = finite(leaves[2 * i]) or 0
      doors[i] = math.max(a, b)
    end
    return doors
  end

  -- buses with single leaf doors
  if fv["door_0"] ~= nil or fv["door_1"] ~= nil then
    if cache.door_count == 2 and cache.door_hint ~= 1 and fv["door_0"] ~= nil and fv["door_1"] ~= nil then
      return { fv["door_0"], fv["door_1"] }
    end
    return { math.max(fv["door_0"] or 0, fv["door_1"] or 0) }
  end

  return {}
end

-- turbo value and warning
local function read_turbo_fast()
  local entry = cache.turbo_entry
  if entry == nil then
    return nil, false, false
  end
  local raw = safe_var(entry.name)
  if raw == nil then
    return nil, false, false
  end

  local over_warn = false
  if cache.turbo_temp ~= nil and cache.turbo_temp > 720.0 then
    over_warn = true
  end

  if entry.mode == "psi" then
    local bar = math.max(0, raw) * 0.0689476
    if raw >= 26.0 or bar >= 1.85 then
      over_warn = true
    end
    return string.format("%.2f bar", bar), bar >= 0.08, over_warn
  elseif entry.mode == "bar" then
    local bar = math.max(0, raw)
    if bar >= 2.15 then
      over_warn = true
    end
    return string.format("%.2f bar", bar), bar >= 0.08, over_warn
  elseif entry.mode == "boost" then
    if raw > 5.0 then
      local bar = raw * 0.0689476
      if raw >= 26.0 or bar >= 1.85 then
        over_warn = true
      end
      return string.format("%.2f bar", bar), bar >= 0.08, over_warn
    end
    local val = math.max(0, raw)
    if val >= 2.15 then
      over_warn = true
    end
    return string.format("%.2f bar", val), val >= 0.08, over_warn
  else
    if raw > 150.0 then
      if raw >= 125000.0 then
        over_warn = true
      end
      return string.format("%.1fk", raw / 1000.0), raw >= 20000.0, over_warn
    end
    local pct = clamp(round(raw), 0, 100)
    if pct >= 97 then
      alerts.turbo_high_sec = alerts.turbo_high_sec + FAST_INTERVAL
      if alerts.turbo_high_sec >= 2.5 then
        over_warn = true
      end
    else
      alerts.turbo_high_sec = 0.0
    end
    return string.format("%d%%", pct), pct >= 25, over_warn
  end
end

-- top strip: stops | stats | limit, delay, passengers, fuel, clocks
local function build_top_strip(abs_speed, overspeed, flash_fast, flash_mild, fuel_low, stop_req)
  -- left: line and stops
  local left_children = {}
  if cache.duty_active then
    left_children[#left_children + 1] = {
      type = "icon",
      name = "directions_bus",
      size = 14,
      color = "#38BDF8",
    }
    if cache.line ~= nil then
      left_children[#left_children + 1] = {
        type = "text",
        text = cache.line,
        size = 12,
        weight = "bold",
        color = "#38BDF8",
      }
    end

    if cache.trip_done then
      left_children[#left_children + 1] = {
        type = "text",
        text = T("Trip finished"),
        size = 12,
        weight = "bold",
        color = "#4ADE80",
      }
    elseif cache.stops_chain ~= nil and #cache.stops_chain > 0 then
      for i = 1, #cache.stops_chain do
        if i > 1 then
          left_children[#left_children + 1] = {
            type = "text",
            text = "→",
            size = 10,
            color = "#FFFFFF38",
          }
        end
        local item = cache.stops_chain[i]
        if item.role == "curr" then
          local stop_text = item.name
          if nav.approaching and nav.dist ~= nil then
            stop_text = string.format("%s · %dm", item.name, round(nav.dist))
          end
          if stop_req then
            -- stop requested: next stop blinks red
            left_children[#left_children + 1] = {
              type = "badge",
              text = stop_text,
              color = flash_fast and "#DC2626" or "#7F1D1D",
              text_color = "#FFFFFF",
              weight = "bold",
            }
          elseif nav.approaching then
            -- close to the stop
            left_children[#left_children + 1] = {
              type = "badge",
              text = stop_text,
              color = "#0C4A6E",
              text_color = "#E0F2FE",
              weight = "bold",
            }
          else
            left_children[#left_children + 1] = {
              type = "text",
              text = item.name,
              size = 12,
              weight = "bold",
              color = cache.at_stop and "#4ADE80" or "#FFFFFF",
            }
          end
        elseif item.role == "prev" then
          left_children[#left_children + 1] = {
            type = "text",
            text = item.name,
            size = 11,
            color = "#FFFFFF55",
          }
        elseif item.role == "next1" then
          left_children[#left_children + 1] = {
            type = "text",
            text = item.name,
            size = 11,
            weight = "medium",
            color = "#CBD5E1",
          }
        elseif item.role == "next2" then
          left_children[#left_children + 1] = {
            type = "text",
            text = item.name,
            size = 11,
            color = "#94A3B8",
          }
        else
          left_children[#left_children + 1] = {
            type = "text",
            text = item.name,
            size = 11,
            color = "#FFFFFF60",
          }
        end
      end
    else
      left_children[#left_children + 1] = {
        type = "text",
        text = T("Trip active"),
        size = 11,
        weight = "medium",
        color = "#E2E8F0",
      }
    end
  else
    left_children[#left_children + 1] = {
      type = "icon",
      name = "directions_bus",
      size = 14,
      color = "#94A3B8",
    }
    left_children[#left_children + 1] = {
      type = "text",
      text = T("Free drive"),
      size = 11,
      weight = "medium",
      color = "#CBD5E1",
    }
    if cache.free_dest ~= nil then
      left_children[#left_children + 1] = {
        type = "text",
        text = "→",
        size = 11,
        color = "#FFFFFF38",
      }
      left_children[#left_children + 1] = {
        type = "text",
        text = cache.free_dest,
        size = 11,
        weight = "medium",
        color = "#F8FAFC",
      }
    end
  end

  -- middle: stats, fixed width
  local timing_col = (alerts.late_stops > 0 and "#F87171")
    or (alerts.early_stops > 0 and "#FBBF24")
    or "#CBD5E1"
  local total_incidents = cache.crashes + cache.pedestrians
  local safety_col = total_incidents == 0 and "#4ADE80" or "#F87171"
  local safety_icon = total_incidents == 0 and "check_circle" or "warning"

  local stats_children = {}
  -- gap between stats
  local function add_stat_gap()
    if #stats_children > 0 then
      add_space(stats_children, 8)
    end
  end

  -- wrong way
  if nav.wrong_way then
    stats_children[#stats_children + 1] = {
      type = "icon",
      name = "u_turn_left",
      size = 14,
      color = flash_fast and "#FF3B30" or "#FCA5A5",
    }
    add_space(stats_children, 3)
    stats_children[#stats_children + 1] = {
      type = "badge",
      text = T("WRONG WAY"),
      color = flash_fast and "#DC2626" or "#7F1D1D",
      text_color = "#FFFFFF",
      weight = "bold",
    }
  end

  -- stop counter, only on a trip
  if cache.duty_active and cache.stops_total > 0 then
    add_stat_gap()
    local stop_label = cache.trip_done
      and string.format("%d/%d", cache.stops_total, cache.stops_total)
      or T("%d/%d · %d left", cache.stops_passed, cache.stops_total, cache.stops_remaining)
    stats_children[#stats_children + 1] = { type = "icon", name = "departure_board", size = 14, color = "#A78BFA" }
    add_fixed_slot(stats_children, 3, SLOT.stops, stop_label, 11, "bold", "#F1F5F9")
  end

  -- tickets
  add_stat_gap()
  stats_children[#stats_children + 1] = { type = "icon", name = "confirmation_number", size = 13, color = "#38BDF8" }
  add_fixed_slot(stats_children, 2, SLOT.tickets, tostring(cache.tickets_count), 11, "medium", "#F1F5F9")

  -- early / late
  add_stat_gap()
  stats_children[#stats_children + 1] = { type = "icon", name = "timer", size = 13, color = timing_col }
  add_fixed_slot(stats_children, 2, SLOT.early_late, string.format("%d/%d", alerts.early_stops, alerts.late_stops), 11, "bold", timing_col)

  -- distance
  add_stat_gap()
  stats_children[#stats_children + 1] = { type = "icon", name = "route", size = 13, color = "#60A5FA" }
  add_fixed_slot(stats_children, 2, SLOT.km, string.format("%.2fkm", cache.distance_km), 11, "medium", "#E2E8F0")

  -- crashes
  add_stat_gap()
  stats_children[#stats_children + 1] = { type = "icon", name = safety_icon, size = 13, color = safety_col }
  add_fixed_slot(stats_children, 2, SLOT.incidents, tostring(total_incidents), 11, "bold", safety_col)

  -- right: limit, delay, passengers, fuel, clocks
  local right_children = {}
  -- separator
  local function add_sep()
    if #right_children > 0 then
      add_space(right_children, 6)
      right_children[#right_children + 1] = {
        type = "divider",
        color = "#FFFFFF1F",
      }
      add_space(right_children, 6)
    end
  end

  local lim = alerts.speed_limit
  if lim ~= nil and lim > 0 then
    local lim_int = round(lim)
    local spd_int = round(abs_speed or 0)
    if overspeed then
      -- too fast: blinking radar badge
      right_children[#right_children + 1] = {
        type = "icon",
        name = "speed_limit_sign",
        size = 16,
        color = flash_fast and "#FF3B30" or "#FCA5A5",
      }
      add_fixed_badge(
        right_children,
        3,
        SLOT.radar_badge,
        string.format("RADAR %d/%d", spd_int, lim_int),
        flash_fast and "#DC2626" or "#7F1D1D",
        "#FFFFFF",
        "bold"
      )
    else
      -- normal limit sign
      right_children[#right_children + 1] = { type = "icon", name = "speed_limit_sign", size = 16, color = "#EF4444" }
      add_fixed_badge(right_children, 3, SLOT.limit_badge, tostring(lim_int), "#E5E7EB", "#111827", "bold")
    end
  end

  if cache.delay_text ~= nil then
    add_sep()
    right_children[#right_children + 1] = { type = "icon", name = "schedule", size = 13, color = cache.delay_color }
    add_fixed_slot(right_children, 2, SLOT.delay, cache.delay_text, 11, "bold", cache.delay_color)
  end

  if cache.pax_num ~= nil then
    add_sep()
    local pax_text = tostring(cache.pax_num)
    local pax_col = "#F1F5F9"
    local pax_icon_col = "#94A3B8"
    local pax_slot = SLOT.pax_solo
    if cache.pax_cap ~= nil and cache.pax_cap > 0 then
      pax_text = string.format("%d/%d", cache.pax_num, cache.pax_cap)
      pax_slot = SLOT.pax_cap
      local occ = cache.pax_num / cache.pax_cap
      if occ >= 0.95 then
        pax_col = "#F87171"
        pax_icon_col = "#EF4444"
      elseif occ >= 0.80 then
        pax_col = "#FBBF24"
        pax_icon_col = "#F59E0B"
      end
    end
    right_children[#right_children + 1] = { type = "icon", name = "groups", size = 13, color = pax_icon_col }
    add_fixed_slot(right_children, 2, pax_slot, pax_text, 11, "bold", pax_col)
  end

  if cache.fuel_text ~= nil then
    add_sep()
    local fuel_col = "#E2E8F0"
    if fuel_low then
      fuel_col = flash_mild and "#FACC15" or "#854D0E"
    elseif cache.fuel_pct ~= nil and cache.fuel_pct <= 25 then
      fuel_col = "#FBBF24"
    end
    right_children[#right_children + 1] = {
      type = "icon",
      name = cache.fuel_is_ev and "bolt" or "local_gas_station",
      size = 13,
      color = fuel_col,
    }
    add_fixed_slot(right_children, 2, SLOT.fuel, cache.fuel_text, 11, "bold", fuel_col)
  end

  -- clocks
  if cache.game_clock ~= nil or cache.sys_clock ~= nil then
    add_sep()
    if cache.game_clock ~= nil then
      add_fixed_slot(right_children, 0, SLOT.game_clk, cache.game_clock, 12, "bold", "#F8FAFC")
    end
    if cache.sys_clock ~= nil then
      add_fixed_slot(right_children, cache.game_clock ~= nil and 4 or 0, SLOT.sys_clk, "SYS " .. cache.sys_clock, 10, "medium", "#94A3B8")
    end
  end

  local mid_and_right = {
    {
      type = "row",
      align = "center",
      gap = 0,
      children = stats_children,
    },
  }
  if #right_children > 0 then
    mid_and_right[#mid_and_right + 1] = { type = "divider", color = "#FFFFFF24" }
    mid_and_right[#mid_and_right + 1] = {
      type = "row",
      align = "center",
      gap = 0,
      children = right_children,
    }
  end

  return {
    type = "row",
    align = "between",
    gap = 8,
    children = {
      {
        type = "row",
        align = "start",
        grow = true,
        gap = 5,
        children = left_children,
      },
      {
        type = "row",
        align = "end",
        gap = 8,
        children = mid_and_right,
      },
    },
  }
end

-- main update, 25 fps
local function update_hud()
  out.fast = nil
  if not hud_enabled or not has_vehicle() then
    hide_panel()
    slow_dirty = true
    return
  end

  if not omsi or type(omsi.ui) ~= "table" or type(omsi.ui.set) ~= "function" then
    return
  end

  local state = nil
  if type(omsi.bus) == "table" and type(omsi.bus.state) == "function" then
    local st = safe_call(omsi.bus.state)
    if type(st) == "table" then
      state = st
    end
  end

  -- all fast vars in one call
  local fv = read_vars_batch(FAST_VAR_NAMES)

  -- speed and direction
  local spd = (state ~= nil and finite(state.speed)) or fv["Velocity"] or 0.0
  local abs_speed = math.abs(spd)
  local gear_txt, gear_col = read_gear(fv, state)
  local is_reverse = (gear_txt == "R" or spd < -0.5)

  -- 5 Hz part
  speed_acc = speed_acc + FAST_INTERVAL
  if speed_acc >= SPEED_INTERVAL then
    local dt = speed_acc
    speed_acc = 0
    pcall(tick_alerts_and_nav, dt, spd, is_reverse)
  end

  -- 2 Hz part
  slow_acc = slow_acc + FAST_INTERVAL
  if slow_dirty or slow_acc >= SLOW_INTERVAL then
    slow_acc = 0
    slow_dirty = false
    out.slow_due = true
    pcall(refresh_slow_cache, state)
  end

  local rpm = fv["engine_n"]
  if rpm == nil and state ~= nil then
    rpm = finite(state.rpm)
  end
  rpm = math.max(0, rpm or 0)
  local rpm_int = round(rpm)
  local rpm_bar_col, rpm_txt_col = rpm_color(rpm)
  local rpm_ratio = clamp(rpm / MAX_RPM_BAR, 0.0, 1.0)

  -- bus is off: no sounds, only the picture blinks
  local bus_awake = true
  if state ~= nil and state.electrics == false and rpm < 50 then
    bus_awake = false
  end
  local can_sound = (alerts.spawn_grace <= 0 and bus_awake)

  -- speeding level
  local lim = alerts.speed_limit
  local over = (lim ~= nil and lim > 0) and (abs_speed - lim) or 0.0
  local overspeed = (lim ~= nil and lim > 0 and over > OVERSPEED_VISUAL_TOL)

  local radar_tier = 0
  if lim ~= nil and lim > 0 then
    if over >= 15.0 then
      radar_tier = 3
    elseif over >= 10.0 then
      radar_tier = 2
    elseif over >= 5.0 then
      radar_tier = 1
    end
  end

  -- doors
  local doors = read_doors(fv)
  local any_door_open = false
  for i = 1, #doors do
    if doors[i] > 0.05 then
      any_door_open = true
      -- door opened: its request is done
      cache.door_req[i] = 0
      cache.door_req_latch[i] = 0
    end
  end
  if not any_door_open and state ~= nil and state.doors_open == true then
    any_door_open = true
  end

  -- stop request
  local stop_req = false
  if type(omsi.bus) == "table" and type(omsi.bus.stop_requested) == "function" then
    stop_req = (safe_call(omsi.bus.stop_requested) == true)
  end
  if not stop_req and state ~= nil and state.stop_request == true then
    stop_req = true
  end
  if not stop_req then
    local hw = fv["haltewunsch"] or fv["haltewunschlampe"] or fv["haltewunschlampe_all"] or fv["vdv_haltewunsch"]
    if hw ~= nil and hw >= 0.5 then
      stop_req = true
    end
    -- other names in this bus, found in its scripts
    local vp = vehicle_profile()
    if not stop_req and vp ~= nil and type(vp.stop) == "table" then
      for _, v in pairs(read_vars_batch(vp.stop)) do if v >= 0.5 then stop_req = true end end
    end
  end
  if stop_req ~= cache.last_stop_req then
    cache.last_stop_req = stop_req
    pcall(refresh_door_requests, doors, stop_req)
  end
  if not stop_req then
    for i = 1, #doors do
      if doors[i] <= 0.05 and (cache.door_req[i] or 0) > 0 then
        stop_req = true
        break
      end
    end
  end

  stop_req = hold_stop(stop_req, any_door_open, spd)

  -- turbo
  local turbo_text, turbo_active, turbo_warn = read_turbo_fast()

  -- other warnings
  local ct = cache.cabin_temp
  local cabin_cold_urgent = (ct ~= nil and ct < 10.0)
  local cabin_cold_mild = (ct ~= nil and ct >= 10.0 and ct <= 15.0)
  local cabin_warm_mild = (ct ~= nil and ct >= 18.0 and ct <= 20.0)
  local cabin_hot_urgent = (ct ~= nil and ct > 20.0)

  local engine_hot = (cache.eng_temp ~= nil and cache.eng_temp > 98.0)
  local air_low = (cache.air_bar ~= nil and cache.air_bar < 6.5)
  local fuel_low = (cache.fuel_pct ~= nil and cache.fuel_pct < 15)

  -- blink phase, only moves during a warning
  local any_fast_warn = overspeed or nav.wrong_way or alerts.door_move_active
    or stop_req or any_door_open or engine_hot or air_low or turbo_warn
    or cabin_cold_urgent or cabin_hot_urgent
  local any_mild_warn = fuel_low or cabin_cold_mild or cabin_warm_mild
  if any_fast_warn or any_mild_warn then
    flash_clock = flash_clock + FAST_INTERVAL
  else
    flash_clock = 0.0
  end
  local flash_fast = any_fast_warn and (math.floor(flash_clock / 0.15) % 2 == 0) or false
  local flash_mild = any_mild_warn and (math.floor(flash_clock / 0.55) % 2 == 0) or false

  -- 1) radar sound by level, stops at once below the limit
  if alerts.cd_radar > 0 then
    alerts.cd_radar = math.max(0, alerts.cd_radar - FAST_INTERVAL)
  end
  if radar_tier > 0 and can_sound then
    -- higher level: switch the sound now
    if radar_tier > alerts.radar_tier then
      stop_radar_alarm()
    end
    alerts.radar_tier = radar_tier
    if alerts.cd_radar <= 0 then
      if play_radar_siren(radar_tier) then
        if radar_tier >= 3 then
          alerts.cd_radar = CD_RADAR_T3
        elseif radar_tier == 2 then
          alerts.cd_radar = CD_RADAR_T2
        else
          alerts.cd_radar = CD_RADAR_T1
        end
      end
    end
  else
    -- slow again: silence
    stop_radar_alarm()
  end

  -- 2) moving with open door, stops when stopped or closed
  if alerts.cd_door_move > 0 then
    alerts.cd_door_move = math.max(0, alerts.cd_door_move - FAST_INTERVAL)
  end
  if not any_door_open or abs_speed <= 1.0 then
    stop_door_alarm()
  elseif abs_speed > 2.0 then
    alerts.door_move_active = true
  end

  if alerts.door_move_active and can_sound then
    if alerts.cd_door_move <= 0 then
      if play_door_move_alarm() then
        alerts.cd_door_move = CD_DOOR_MOVE
      end
    end
  elseif not alerts.door_move_active then
    stop_door_alarm()
  end

  -- 2b) wrong way
  if nav.wrong_way and can_sound then
    if alerts.cd_wrong_way <= 0 then
      if play_wrong_way_alarm() then
        alerts.cd_wrong_way = CD_WRONG_WAY
      end
    end
  elseif not nav.wrong_way then
    stop_wrong_way_alarm()
  end

  -- 2c) approach ding, once per stop and only if stop was pressed
  if nav.approaching and stop_req and can_sound and nav.stop_key ~= nil and nav.approach_chime_key ~= nav.stop_key then
    if play_alert_sound(WAV_STOP_APPROACH, 0.34, "stop") then
      nav.approach_chime_key = nav.stop_key
    end
  end

  -- 3) soft warnings with their own wait times
  if can_sound then
    if engine_hot and alerts.cd_engine <= 0 then
      if play_alert_sound(WAV_ENGINE_HOT, 0.38, "engine") then
        alerts.cd_engine = CD_ENGINE_HOT
      end
    end

    if air_low and alerts.cd_air <= 0 then
      if play_alert_sound(WAV_AIR_LOW, 0.38, "air") then
        alerts.cd_air = CD_AIR_LOW
      end
    end

    if turbo_warn and alerts.cd_turbo <= 0 then
      if play_alert_sound(WAV_TURBO_WARN, 0.34, "turbo") then
        alerts.cd_turbo = CD_TURBO_WARN
      end
    end

    if cabin_cold_urgent and alerts.cd_cabin_urgent <= 0 then
      if play_alert_sound(WAV_CABIN_COLD_URGENT, 0.32, "cold") then
        alerts.cd_cabin_urgent = CD_CABIN_URGENT
      end
    elseif cabin_hot_urgent and alerts.cd_cabin_urgent <= 0 then
      if play_alert_sound(WAV_CABIN_HOT_URGENT, 0.32, "hot") then
        alerts.cd_cabin_urgent = CD_CABIN_URGENT
      end
    elseif cabin_cold_mild and alerts.cd_cabin_mild <= 0 then
      if play_alert_sound(WAV_CABIN_COLD_MILD, 0.24, "cold") then
        alerts.cd_cabin_mild = CD_CABIN_MILD
      end
    elseif cabin_warm_mild and alerts.cd_cabin_mild <= 0 then
      if play_alert_sound(WAV_CABIN_WARM_MILD, 0.24, "hot") then
        alerts.cd_cabin_mild = CD_CABIN_MILD
      end
    end

    if fuel_low and alerts.cd_fuel <= 0 then
      if play_alert_sound(WAV_FUEL_LOW, 0.22, "fuel") then
        alerts.cd_fuel = CD_FUEL_LOW
      end
    end
  end

  -- 1. indicators
  local left_on, right_on, hazard_mode = read_blinkers(fv, state)

  -- 2. hand brake, stop brake
  local handbrake_on = false
  if type(omsi.bus) == "table" and type(omsi.bus.handbrake) == "function" then
    handbrake_on = (safe_call(omsi.bus.handbrake) == true)
  elseif state ~= nil and state.handbrake == true then
    handbrake_on = true
  end
  if not handbrake_on and fv["bremse_feststell"] ~= nil and fv["bremse_feststell"] >= 0.5 then
    handbrake_on = true
  end

  local stopbrake_on = false
  if type(omsi.bus) == "table" and type(omsi.bus.stop_brake) == "function" then
    stopbrake_on = (safe_call(omsi.bus.stop_brake) == true)
  end
  if not stopbrake_on then
    local sb = fv["bremse_halte"] or fv["bremse_halte_sw"] or fv["cockpit_light_bremse_halte"]
    if (sb ~= nil and sb >= 0.5) or (fv["C2_Bremse_Haltestellenbremse"] or 0) >= 0.5 then
      stopbrake_on = true
    end
  end

  -- 3. torque and power
  local torque = fv["engine_M"]
  local torque_text = "-- Nm"
  local torque_color = "#94A3B8"
  if torque ~= nil then
    local ti = round(torque)
    if ti == 0 then
      torque_text = "0 Nm"
      torque_color = "#94A3B8"
    elseif ti < 0 then
      torque_text = string.format("%d Nm", ti)
      torque_color = "#60A5FA"
    else
      torque_text = string.format("%d Nm", ti)
      torque_color = ti >= 900 and "#38BDF8" or "#F1F5F9"
    end
  end

  local hp_val = 0
  if torque ~= nil and rpm > 0 then
    local calc_hp = (torque * rpm) / 7127.0
    if calc_hp > 0 then
      hp_val = round(calc_hp)
    end
  end
  local hp_color = "#94A3B8"
  if hp_val >= 250 then
    hp_color = "#4ADE80"
  elseif hp_val >= 120 then
    hp_color = "#38BDF8"
  elseif hp_val > 0 then
    hp_color = "#F1F5F9"
  end

  -- 4. pedals
  local throttle = fv["Throttle"]
  if throttle == nil and state ~= nil then
    throttle = finite(state.throttle)
  end
  local throttle_pct = clamp(round((throttle or 0) * 100.0), 0, 100)

  local brake = fv["Brake"]
  if brake == nil and state ~= nil then
    brake = finite(state.brake)
  end
  local brake_pct = clamp(round((brake or 0) * 100.0), 0, 100)

  -- keep the exact values of this frame for the cockpit
  do
    local dp, dq = {}, {}
    for i = 1, #doors do
      dp[i] = out.round(doors[i], 100)
      dq[i] = (doors[i] <= 0.05) and (cache.door_req[i] or 0) or 0
    end
    out.fast = {
      spd = out.round(spd, 100), gear = gear_txt, rev = is_reverse,
      rpm = rpm_int, nm = torque ~= nil and round(torque) or nil, hp = hp_val,
      thr = throttle_pct, brk = brake_pct, bl = left_on, br = right_on, hz = hazard_mode,
      hb = handbrake_on, sb = stopbrake_on, stop = stop_req, open = any_door_open,
      doors = dp, dreq = dq, turbo = turbo_text, boost = turbo_active,
      over = overspeed, dist = out.round(nav.dist, 10),
    }
    out.power(state, rpm_int)
    out.alert = {
      radar_tier, alerts.door_move_active and 1 or 0, nav.wrong_way and 1 or 0, nav.approaching and 1 or 0,
      engine_hot and 1 or 0, air_low and 1 or 0, turbo_warn and 1 or 0,
      (cabin_cold_urgent and -2) or (cabin_cold_mild and -1) or (cabin_warm_mild and 1) or (cabin_hot_urgent and 2) or 0,
      fuel_low and 1 or 0, stop_req and 1 or 0,
    }
  end

  if out.headless() then return end

  -- nothing visible changed = no ui.set
  local door_code = #doors * 100000
  local door_req_code = 0
  for i = 1, #doors do
    local p = doors[i]
    local st_d = (p > 0.05) and ((p < 0.90) and 1 or 2) or 0
    door_code = door_code + st_d * (3 ^ (i - 1))
    local dr = (p <= 0.05) and (cache.door_req[i] or 0) or 0
    door_req_code = door_req_code + dr * (3 ^ (i - 1))
  end
  local ui_sig = string.format(
    "%d|%s|%d|%s|%d|%d|%d%d%d%d%d%d|%d|%d|%s|%d%d%d%d%d|%d|%d|%s",
    rpm_int,
    torque_text,
    hp_val,
    gear_txt,
    throttle_pct,
    brake_pct,
    left_on and 1 or 0,
    right_on and 1 or 0,
    hazard_mode and 1 or 0,
    stop_req and 1 or 0,
    handbrake_on and 1 or 0,
    stopbrake_on and 1 or 0,
    door_code,
    door_req_code,
    tostring(turbo_text or ""),
    overspeed and 1 or 0,
    alerts.door_move_active and 1 or 0,
    nav.wrong_way and 1 or 0,
    nav.approaching and 1 or 0,
    (turbo_warn and 2 or (turbo_active and 1 or 0)),
    (flash_fast and 2 or 0) + (flash_mild and 1 or 0),
    overspeed and round(abs_speed) or 0,
    cache.slow_sig
  )
  if main_visible and ui_sig == last_ui_sig then
    return
  end
  last_ui_sig = ui_sig

  -- engine block, fixed slots
  local motor_children = {}
  add_fixed_slot(motor_children, 0, SLOT.rpm,
    (cache.ev_ready and rpm_int < 1) and T("READY") or string.format("%d", rpm_int),
    (cache.ev_ready and rpm_int < 1) and 10 or 14, "bold", rpm_txt_col)
  add_space(motor_children, 4)
  motor_children[#motor_children + 1] = { type = "text", text = "RPM", size = 10, color = "#FFFFFF66", wrap = false }
  add_fixed_slot(motor_children, 8, SLOT.torque, torque_text, 12, "medium", torque_color)
  add_fixed_slot(motor_children, 8, SLOT.hp, T("%d hp", hp_val), 12, "medium", hp_color)

  if turbo_text ~= nil then
    local t_col = turbo_active and "#67E8F9" or "#94A3B8"
    local t_icon_col = turbo_active and "#67E8F9" or "#FFFFFF45"
    if turbo_warn then
      t_col = flash_fast and "#EF4444" or "#FB923C"
      t_icon_col = t_col
    end
    add_space(motor_children, 8)
    motor_children[#motor_children + 1] = { type = "icon", name = "air", size = 13, color = t_icon_col }
    add_fixed_slot(motor_children, 3, SLOT.turbo, turbo_text, 11, "medium", t_col)
  end

  if cache.air_text ~= nil then
    local air_col = "#CBD5E1"
    if air_low then
      air_col = flash_fast and "#EF4444" or "#7F1D1D"
    elseif cache.air_bar ~= nil and cache.air_bar < 7.2 then
      air_col = "#FBBF24"
    end
    add_fixed_slot(motor_children, 8, SLOT.air, cache.air_text, 11, "medium", air_col)
  end

  if cache.eng_temp_text ~= nil then
    local et_col = "#CBD5E1"
    if engine_hot then
      et_col = flash_fast and "#EF4444" or "#FCA5A5"
    elseif cache.eng_temp ~= nil and cache.eng_temp < 55.0 then
      et_col = "#60A5FA"
    elseif cache.eng_temp ~= nil and cache.eng_temp > 94.0 then
      et_col = "#FBBF24"
    end
    add_fixed_slot(motor_children, 8, SLOT.eng_temp, cache.eng_temp_text, 11, "medium", et_col)
  end

  local blink_col = hazard_mode and "#FB923C" or "#FACC15"
  local left_col = left_on and blink_col or "#FFFFFF30"
  local right_col = right_on and blink_col or "#FFFFFF30"

  -- stop badge, always the same width
  local stop_elem = {
    type = "badge",
    text = "STOP",
    color = stop_req and (flash_fast and "#DC2626" or "#7F1D1D") or "#FFFFFF12",
    text_color = stop_req and "#FFFFFF" or "#FFFFFF38",
    weight = "bold",
  }

  -- gear + P + H
  local gear_children = {}
  add_fixed_slot(gear_children, 0, SLOT.gear, gear_txt, 13, "bold", gear_col)
  add_space(gear_children, 8)
  gear_children[#gear_children + 1] = {
    type = "text",
    text = "P",
    size = 12,
    weight = "bold",
    color = handbrake_on and "#FF4D4F" or "#FFFFFF30",
    wrap = false,
  }
  add_space(gear_children, 8)
  gear_children[#gear_children + 1] = {
    type = "text",
    text = "H",
    size = 12,
    weight = "bold",
    color = stopbrake_on and "#FB923C" or "#FFFFFF30",
    wrap = false,
  }

  local bottom_items = {
    -- left: indicators, stop
    {
      type = "row",
      align = "center",
      gap = 6,
      children = {
        { type = "text", text = "◀", size = 15, weight = "bold", color = left_col, wrap = false },
        { type = "text", text = "▶", size = 15, weight = "bold", color = right_col, wrap = false },
        {
          type = "icon",
          name = "stop_request",
          size = 14,
          color = stop_req and (flash_fast and "#FF3B30" or "#FCA5A5") or "#FFFFFF2E",
        },
        stop_elem,
      },
    },
    { type = "divider", color = "#FFFFFF1F" },
    -- gear + P + H
    {
      type = "row",
      align = "center",
      gap = 0,
      children = gear_children,
    },
    { type = "divider", color = "#FFFFFF1F" },
    -- engine
    {
      type = "row",
      align = "center",
      gap = 0,
      children = motor_children,
    },
  }

  -- doors: open > stroller > request > closed
  if #doors > 0 then
    local door_children = {}
    local any_door_req = false
    local any_wheelchair_req = false
    for i = 1, #doors do
      if doors[i] <= 0.05 then
        local dr = cache.door_req[i] or 0
        if dr == 2 then
          any_wheelchair_req = true
        elseif dr == 1 then
          any_door_req = true
        end
      end
    end
    local icon_col = "#FFFFFF45"
    if any_door_open then
      if alerts.door_move_active then
        icon_col = flash_fast and "#FF3B30" or "#FCA5A5"
      else
        icon_col = flash_fast and "#4ADE80" or "#166534"
      end
    elseif any_wheelchair_req then
      icon_col = "#38BDF8"
    elseif any_door_req then
      icon_col = "#F59E0B"
    end
    door_children[#door_children + 1] = {
      type = "icon",
      name = "door_front",
      size = 14,
      color = icon_col,
    }
    for i = 1, #doors do
      local pos = doors[i]
      local b_bg = "#FFFFFF10"
      local b_fg = "#FFFFFF45"
      if pos > 0.05 then
        b_fg = "#FFFFFF"
        if alerts.door_move_active then
          b_bg = flash_fast and "#DC2626" or "#7F1D1D"
        elseif pos < 0.90 then
          b_bg = flash_fast and "#EA580C" or "#7C2D12"
        else
          b_bg = flash_fast and "#16A34A" or "#14532D"
        end
      else
        local dr = cache.door_req[i] or 0
        if dr == 2 then
          -- stroller / wheelchair
          b_bg = "#0284C7"
          b_fg = "#FFFFFF"
        elseif dr == 1 then
          -- stop request at this door
          b_bg = "#F59E0B"
          b_fg = "#111827"
        end
      end
      door_children[#door_children + 1] = {
        type = "badge",
        text = tostring(i),
        color = b_bg,
        text_color = b_fg,
        weight = "bold",
      }
    end
    bottom_items[#bottom_items + 1] = { type = "divider", color = "#FFFFFF1F" }
    bottom_items[#bottom_items + 1] = {
      type = "row",
      align = "center",
      gap = 4,
      children = door_children,
    }
  end

  -- lights: park, low, high, fog, cabin
  local any_bus_light = cache.lt_park or cache.lt_low or cache.lt_high or cache.lt_fog or cache.lt_cabin
  local light_icon_col = "#FFFFFF38"
  if cache.lt_high then
    light_icon_col = "#38BDF8"
  elseif cache.lt_low then
    light_icon_col = "#4ADE80"
  elseif cache.lt_park then
    light_icon_col = "#22C55E"
  elseif cache.lt_fog then
    light_icon_col = "#FBBF24"
  elseif cache.lt_cabin then
    light_icon_col = "#FDE047"
  end
  bottom_items[#bottom_items + 1] = { type = "divider", color = "#FFFFFF1F" }
  bottom_items[#bottom_items + 1] = {
    type = "row",
    align = "center",
    gap = 6,
    children = {
      { type = "icon", name = "light_mode", size = 13, color = any_bus_light and light_icon_col or "#FFFFFF38" },
      { type = "text", text = "P",  size = 11, weight = "bold", color = cache.lt_park  and "#22C55E" or "#FFFFFF38", wrap = false },
      { type = "text", text = "L",  size = 11, weight = "bold", color = cache.lt_low   and "#4ADE80" or "#FFFFFF38", wrap = false },
      { type = "text", text = "F",  size = 11, weight = "bold", color = cache.lt_high  and "#38BDF8" or "#FFFFFF38", wrap = false },
      { type = "text", text = "S",  size = 11, weight = "bold", color = cache.lt_fog   and "#FBBF24" or "#FFFFFF38", wrap = false },
      { type = "text", text = T("INT"), size = 11, weight = "bold", color = cache.lt_cabin and "#FDE047" or "#FFFFFF38", wrap = false },
    },
  }

  -- cabin temp + ac/fan
  local cab_col = "#F1F5F9"
  if ct == nil then
    cab_col = "#94A3B8"
  elseif cabin_cold_urgent then
    cab_col = flash_fast and "#38BDF8" or "#EF4444"
  elseif cabin_cold_mild then
    cab_col = flash_mild and "#7DD3FC" or "#0369A1"
  elseif cabin_warm_mild then
    cab_col = flash_mild and "#FACC15" or "#EA580C"
  elseif cabin_hot_urgent then
    cab_col = flash_fast and "#EF4444" or "#7F1D1D"
  end

  local climate_children = {
    { type = "icon", name = "thermostat", size = 13, color = cab_col },
  }
  add_fixed_slot(climate_children, 2, SLOT.cabin, cache.cabin_text, 11, "medium", cab_col)
  if cache.hvac_text ~= nil then
    add_space(climate_children, 6)
    if cache.hvac_icon ~= nil then
      climate_children[#climate_children + 1] = {
        type = "icon",
        name = cache.hvac_icon,
        size = 13,
        color = cache.hvac_color,
      }
    end
    add_fixed_slot(climate_children, 3, SLOT.hvac, cache.hvac_text, 11, "medium", cache.hvac_color, true)
  end
  bottom_items[#bottom_items + 1] = { type = "divider", color = "#FFFFFF1F" }
  bottom_items[#bottom_items + 1] = {
    type = "row",
    align = "center",
    gap = 0,
    children = climate_children,
  }

  -- far right: pedals
  local pedal_children = {}
  add_fixed_slot(
    pedal_children,
    0,
    SLOT.pedal,
    string.format("G %d%%", throttle_pct),
    11,
    "bold",
    throttle_pct > 0 and "#4ADE80" or "#FFFFFF48"
  )
  add_fixed_slot(
    pedal_children,
    6,
    SLOT.pedal,
    string.format("F %d%%", brake_pct),
    11,
    "bold",
    brake_pct > 0 and "#F87171" or "#FFFFFF48"
  )
  bottom_items[#bottom_items + 1] = { type = "divider", color = "#FFFFFF1F" }
  bottom_items[#bottom_items + 1] = {
    type = "row",
    align = "center",
    gap = 0,
    children = pedal_children,
  }

  local panel_spec = {
    anchor = "bottom_left",
    x = cache.bar_x,
    y = NAV_BOTTOM_Y,
    width = cache.bar_width,
    background = "#181B1EA6",
    padding = 9,
    radius = 12,
    gap = 5,
    children = {
      build_top_strip(abs_speed, overspeed, flash_fast, flash_mild, fuel_low, stop_req),
      { type = "divider", color = "#FFFFFF1A" },
      {
        type = "row",
        align = "between",
        gap = 8,
        children = bottom_items,
      },
      {
        type = "bar",
        value = rpm_ratio,
        height = 2,
        color = (overspeed or nav.wrong_way or alerts.door_move_active or engine_hot or air_low) and (flash_fast and "#EF4444" or "#991B1B") or rpm_bar_col,
        background = "#FFFFFF18",
      },
    },
  }

  -- critical: blinking line on the left
  if overspeed or nav.wrong_way or alerts.door_move_active or engine_hot or air_low then
    panel_spec.accent = flash_fast and "#EF4444" or "#7F1D1D"
  elseif turbo_warn then
    panel_spec.accent = flash_fast and "#FB923C" or "#9A3412"
  end

  local ok, res, err = pcall(omsi.ui.set, MAIN_PANEL_ID, panel_spec)

  if not ok then
    log_once_limited("main ui.set failed: " .. tostring(res))
    return
  end
  if res == false then
    if not logged_ui_error then
      logged_ui_error = true
      log_once_limited("main ui.set refused the panel: " .. tostring(err))
    end
    return
  end
  main_visible = true
  out.spec = panel_spec
end

-- remove the old side panel
if omsi and type(omsi.ui) == "table" and type(omsi.ui.remove) == "function" then
  pcall(omsi.ui.remove, LEGACY_STATS_ID)
end

-- events
if omsi and type(omsi.on) == "function" then
  pcall(omsi.on, "vehicle", function()
    stop_radar_alarm()
    stop_door_alarm()
    reset_nav_tracking(nil, nil)
    nav.approach_chime_key = nil
    alerts.spawn_grace = 3.0
    alerts.turbo_high_sec = 0.0
    cache.pax_cap = nil
    cache.pax_cap_bus = nil
    cache.bus_file_norm = nil
    cache.door_count = nil
    cache.selector_seen = false
    cache.ev_ready = nil
    cache.lt_park = false
    cache.lt_low = false
    cache.lt_high = false
    cache.lt_fog = false
    cache.lt_cabin = false
    cache.door_req_profile = nil
    cache.door_req_vars = nil
    cache.door_req = { 0, 0, 0, 0, 0 }
    cache.door_req_latch = { 0, 0, 0, 0, 0 }
    cache.last_stop_req = false
    cache.stop_hold = nil
    cache.slow_sig = ""
    last_ui_sig = nil
    slow_dirty = true
  end)

  pcall(omsi.on, "duty", function()
    reset_nav_tracking(nil, nil)
    nav.approach_chime_key = nil
    slow_dirty = true
  end)

  pcall(omsi.on, "stop_depart", function(name, id, number, delay)
    slow_dirty = true
    local d = finite(delay)
    local key = tostring(id) .. "/" .. tostring(number)
    if d ~= nil and round(d) < EARLY_LIMIT_SEC and key ~= alerts.last_early_key then
      alerts.last_early_key = key
      alerts.early_stops = alerts.early_stops + 1
    end
  end)

  pcall(omsi.on, "stop_arrive", function(name, id, number, delay)
    slow_dirty = true
    local d = finite(delay)
    local key = tostring(id) .. "/" .. tostring(number)
    if d ~= nil and round(d) > LATE_LIMIT_SEC and key ~= alerts.last_late_key then
      alerts.last_late_key = key
      alerts.late_stops = alerts.late_stops + 1
    end
  end)

  pcall(omsi.on, "crash", function()
    slow_dirty = true
  end)

  -- from aegis_cockpit: vehicle profile. from aegis_dispatch: time zone, bus capacity
  pcall(omsi.on, "message", function(_from, topic, data)
    if I18N.hear(topic, data) then
      slow_dirty = true
      last_ui_sig = nil
    elseif topic == "cockpit" and type(data) == "table" then
      out.hl, out.hide = 3.0, data.hide == true
      out.port = tonumber(data.port) or out.port
      out.route = tonumber(data.route)          -- 1 on the route, 2 left it, nil unknown
    elseif topic == "sys_tz" and finite(data) ~= nil then
      if cache.sys_tz_offset ~= data then
        cache.sys_tz_offset = data
        slow_dirty = true
      end
    elseif topic == "veh_profile" and type(data) == "table" and type(data.file) == "string" then
      -- repeated all the time, ignore if it is the same
      local old = cache.profile
      if old == nil or old.file ~= data.file or old.gen ~= data.gen then
        cache.profile = data
        cache.door_req_profile = nil
        cache.door_req_vars = nil
        slow_dirty = true
      end
      -- places on the bus out of its files. aegis_dispatch sends the same, but only while its server runs
      if finite(data.cap) and data.cap > 0 and cache.pax_cap_bus ~= data.file then
        cache.pax_cap, cache.pax_cap_bus = round(data.cap), data.file
        slow_dirty = true
        last_ui_sig = nil
      end
    elseif topic == "bus_cap" and type(data) == "table" then
      local tot = finite(data.total)
      if tot ~= nil and tot > 0 then
        local bnorm = (type(data.bus_file) == "string" and #data.bus_file > 0)
          and string.lower((string.gsub(data.bus_file, "/", "\\")))
          or nil
        if bnorm == nil or cache.bus_file_norm == nil or bnorm == cache.bus_file_norm then
          local new_cap = round(tot)
          local new_bus = bnorm or cache.bus_file_norm
          if cache.pax_cap ~= new_cap or cache.pax_cap_bus ~= new_bus then
            cache.pax_cap = new_cap
            cache.pax_cap_bus = new_bus
            slow_dirty = true
            last_ui_sig = nil
          end
        end
      end
    end
  end)
end

-- F10 belongs to aegis_cockpit, this only works when that plugin is missing. hides the drawing only
HK.add("cockpit_show", 1, TOGGLE_KEY, --[[T]] "Cockpit on / off", function()
  if out.hl <= 0.0 then out.off = not out.off end
end)
-- the warning sounds, every one has its own switch
HK.snd.add("speed", 1, --[[T]] "Over the speed limit", { wav = WAV_RADAR_T2, vol = 0.44, stop = stop_radar_alarm })
HK.snd.add("wrong", 1, --[[T]] "Wrong direction", { wav = WAV_WRONG_WAY, vol = 0.46, stop = stop_wrong_way_alarm })
HK.snd.add("door", 1, --[[T]] "Driving with an open door", { wav = WAV_DOOR_MOVE, vol = 0.86, stop = stop_door_alarm })
HK.snd.add("stop", 1, --[[T]] "Stop request close to the stop", { wav = WAV_STOP_APPROACH, vol = 0.34 })
HK.snd.add("air", 2, --[[T]] "Low brake pressure", { wav = WAV_AIR_LOW, vol = 0.38 })
HK.snd.add("engine", 2, --[[T]] "Engine too hot", { wav = WAV_ENGINE_HOT, vol = 0.38 })
HK.snd.add("turbo", 2, --[[T]] "Turbo under heavy load", { wav = WAV_TURBO_WARN, vol = 0.34 })
HK.snd.add("fuel", 2, --[[T]] "Low fuel", { wav = WAV_FUEL_LOW, vol = 0.22 })
HK.snd.add("cold", 3, --[[T]] "Too cold in the cabin", { wav = WAV_CABIN_COLD_URGENT, vol = 0.32 })
HK.snd.add("hot", 3, --[[T]] "Too warm in the cabin", { wav = WAV_CABIN_HOT_URGENT, vol = 0.32 })
HK.snd.listen()
HK.listen()

-- 25 fps loop
if omsi and type(omsi.every) == "function" then
  omsi.every(FAST_INTERVAL, function()
    local ok, err = pcall(update_hud)
    if not ok then
      log_once_limited("update error: " .. tostring(err))
    end
    ok, err = pcall(out.flush)
    if not ok then
      log_once_limited("cockpit output error: " .. tostring(err))
    end
  end)
  if type(omsi.log) == "function" then
    pcall(omsi.log, "[motor_hud] bottom bar loaded (key: " .. TOGGLE_KEY .. ")")
  end
end
