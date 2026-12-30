-- aegis_fm.lua - radio / spotify / youtube music with 3d cabin sound
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Rasthoth
-- udp bridge: 127.0.0.1:19860 (or the next free port) <-> aegis_fm.data/aegis_fm_bridge.exe, it answers with state.json
-- stations: aegis_fm.data/stations.json, add your own there
-- keys: Ctrl+R panel, Ctrl+E play/pause, Ctrl+C source, Ctrl+A/D prev/next, Ctrl+Z/X volume
-- permissions: ui, camera, network_local, storage, process, vehicle_write

local math_abs   = math.abs
local math_cos   = math.cos
local math_floor = math.floor
local math_huge  = math.huge
local math_max   = math.max
local math_min   = math.min
local math_pi    = math.pi
local math_sin   = math.sin
local math_sqrt  = math.sqrt
local str_fmt    = string.format
local str_gsub   = string.gsub
local str_match  = string.match
local str_sub    = string.sub

local DEG2RAD = math_pi / 180.0

-- lang:begin (made by tools/build_lang.py, edit lang/strings.txt instead)
local I18N = { cur = "en", list = { "en", "tr", "de", "pl", "cs", "hu", "fr", "ru" }, name = { en = "English", tr = "Türkçe", de = "Deutsch", pl = "Polski", cs = "Čeština", hu = "Magyar", fr = "Français", ru = "Русский" },
  dec = { en = ".", tr = ",", de = ",", pl = ",", cs = ",", hu = ",", fr = ",", ru = "," },
  game = { ENG = "en", TUR = "tr", DEU = "de", GER = "de", POL = "pl", CZE = "cs", CES = "cs", HUN = "hu", FRA = "fr", FRE = "fr", RUS = "ru" },
  t = {
    tr = { ["Ignition off"] = "Kontak kapalı", ["Paused"] = "Duraklatıldı", ["Connecting"] = "Bağlanıyor", ["Cannot play"] = "Çalamıyor", ["Waiting"] = "Bekliyor", ["Playing"] = "Çalıyor", ["Leaks outside"] = "Dışarı sızıyor", ["Silent outside"] = "Dışarıda sessiz", ["Switch the bus power on"] = "Aracın elektriğini açın", ["Starting the sound bridge"] = "Ses köprüsü başlatılıyor", ["In the cabin, full clear sound"] = "Kabin içinde, ses tam net", ["Door or window open, %s"] = "Kapı ya da cam açık, %s", ["Muffled from outside, %s, %.0f Hz"] = "Dışarıdan boğuk, %s, %.0f Hz", ["Muffled from outside, %s"] = "Dışarıdan boğuk, %s", ["Not audible from outside, %s"] = "Dışarıdan duyulmuyor, %s", ["Station %d / %d"] = "İstasyon %d / %d", ["ffmpeg.exe not found"] = "ffmpeg.exe bulunamadı", ["Live"] = "Canlı yayın", ["Play with %s"] = "Çalmak için %s", ["Unknown artist"] = "Sanatçı bilinmiyor", ["Waiting for the app"] = "Uygulama bekleniyor", ["%s must be open"] = "%s açık olmalı", ["Ready"] = "Hazır", ["Music"] = "Müzik", ["Previous"] = "Önceki", ["Pause"] = "Duraklat", ["Play"] = "Çal", ["Next"] = "Sonraki", ["Radio"] = "Radyo", ["Stations from"] = "Radyo ülkesi", ["Volume"] = "Ses", ["Panel %s · Play %s"] = "Panel %s · Çal %s", ["Radio panel on / off"] = "Radyo panelini aç / kapat", ["Play / pause"] = "Oynat / duraklat", ["Source: Radio → Spotify → YT Music"] = "Kaynak: Radyo → Spotify → YT Music", ["Previous station or song"] = "Önceki istasyon veya şarkı", ["Next station or song"] = "Sonraki istasyon veya şarkı", ["Volume down"] = "Sesi kıs", ["Volume up"] = "Sesi aç" },
    de = { ["Ignition off"] = "Zündung aus", ["Paused"] = "Pausiert", ["Connecting"] = "Verbindet", ["Cannot play"] = "Kein Ton möglich", ["Waiting"] = "Wartet", ["Playing"] = "Spielt", ["Leaks outside"] = "Dringt nach außen", ["Silent outside"] = "Außen still", ["Switch the bus power on"] = "Bordnetz einschalten", ["Starting the sound bridge"] = "Audiobrücke startet", ["In the cabin, full clear sound"] = "Im Innenraum, voller Klang", ["Door or window open, %s"] = "Tür oder Fenster offen, %s", ["Muffled from outside, %s, %.0f Hz"] = "Von außen gedämpft, %s, %.0f Hz", ["Muffled from outside, %s"] = "Von außen gedämpft, %s", ["Not audible from outside, %s"] = "Außen nicht hörbar, %s", ["Station %d / %d"] = "Sender %d / %d", ["ffmpeg.exe not found"] = "ffmpeg.exe nicht gefunden", ["Play with %s"] = "%s zum Abspielen", ["Unknown artist"] = "Unbekannter Interpret", ["Waiting for the app"] = "Warte auf die App", ["%s must be open"] = "%s muss geöffnet sein", ["Ready"] = "Bereit", ["Music"] = "Musik", ["Previous"] = "Zurück", ["Play"] = "Wiedergabe", ["Next"] = "Weiter", ["Stations from"] = "Sender aus", ["Volume"] = "Lautstärke", ["Radio panel on / off"] = "Radio-Panel ein / aus", ["Play / pause"] = "Wiedergabe / Pause", ["Source: Radio → Spotify → YT Music"] = "Quelle: Radio → Spotify → YT Music", ["Previous station or song"] = "Voriger Sender oder Titel", ["Next station or song"] = "Nächster Sender oder Titel", ["Volume down"] = "Leiser", ["Volume up"] = "Lauter" },
    pl = { ["Ignition off"] = "Zapłon wyłączony", ["Paused"] = "Wstrzymano", ["Connecting"] = "Łączenie", ["Cannot play"] = "Nie można odtworzyć", ["Waiting"] = "Czeka", ["Playing"] = "Odtwarzanie", ["Leaks outside"] = "Słychać na zewnątrz", ["Silent outside"] = "Cisza na zewnątrz", ["Switch the bus power on"] = "Włącz zasilanie pojazdu", ["Starting the sound bridge"] = "Uruchamianie mostka audio", ["In the cabin, full clear sound"] = "W kabinie, pełny dźwięk", ["Door or window open, %s"] = "Otwarte drzwi lub okno, %s", ["Muffled from outside, %s, %.0f Hz"] = "Z zewnątrz stłumione, %s, %.0f Hz", ["Muffled from outside, %s"] = "Z zewnątrz stłumione, %s", ["Not audible from outside, %s"] = "Z zewnątrz niesłyszalne, %s", ["Station %d / %d"] = "Stacja %d / %d", ["ffmpeg.exe not found"] = "Nie znaleziono ffmpeg.exe", ["Live"] = "Na żywo", ["Play with %s"] = "%s, aby odtworzyć", ["Unknown artist"] = "Nieznany wykonawca", ["Waiting for the app"] = "Oczekiwanie na aplikację", ["%s must be open"] = "Otwórz aplikację %s", ["Ready"] = "Gotowe", ["Music"] = "Muzyka", ["Previous"] = "Wstecz", ["Pause"] = "Pauza", ["Play"] = "Odtwórz", ["Next"] = "Dalej", ["Stations from"] = "Stacje z kraju", ["Volume"] = "Głośność", ["Panel %s · Play %s"] = "Panel %s · Graj %s", ["Radio panel on / off"] = "Panel radia wł. / wył.", ["Play / pause"] = "Odtwórz / pauza", ["Source: Radio → Spotify → YT Music"] = "Źródło: Radio → Spotify → YT Music", ["Previous station or song"] = "Poprzednia stacja lub utwór", ["Next station or song"] = "Następna stacja lub utwór", ["Volume down"] = "Ciszej", ["Volume up"] = "Głośniej" },
    cs = { ["Ignition off"] = "Zapalování vypnuto", ["Paused"] = "Pozastaveno", ["Connecting"] = "Připojuje se", ["Cannot play"] = "Nelze přehrát", ["Waiting"] = "Čeká", ["Playing"] = "Hraje", ["Leaks outside"] = "Slyšet venku", ["Silent outside"] = "Venku ticho", ["Switch the bus power on"] = "Zapněte elektriku vozu", ["Starting the sound bridge"] = "Spouští se zvukový most", ["In the cabin, full clear sound"] = "V kabině, plný zvuk", ["Door or window open, %s"] = "Otevřené dveře nebo okno, %s", ["Muffled from outside, %s, %.0f Hz"] = "Zvenčí tlumené, %s, %.0f Hz", ["Muffled from outside, %s"] = "Zvenčí tlumené, %s", ["Not audible from outside, %s"] = "Zvenčí neslyšitelné, %s", ["Station %d / %d"] = "Stanice %d / %d", ["ffmpeg.exe not found"] = "ffmpeg.exe nenalezen", ["Live"] = "Živě", ["Play with %s"] = "Přehrát: %s", ["Unknown artist"] = "Neznámý interpret", ["Waiting for the app"] = "Čeká se na aplikaci", ["%s must be open"] = "%s musí být spuštěno", ["Ready"] = "Připraveno", ["Music"] = "Hudba", ["Previous"] = "Předchozí", ["Pause"] = "Pauza", ["Play"] = "Přehrát", ["Next"] = "Další", ["Radio"] = "Rádio", ["Stations from"] = "Stanice ze země", ["Volume"] = "Hlasitost", ["Panel %s · Play %s"] = "Panel %s · Hrát %s", ["Radio panel on / off"] = "Panel rádia zap. / vyp.", ["Play / pause"] = "Přehrát / pauza", ["Source: Radio → Spotify → YT Music"] = "Zdroj: Rádio → Spotify → YT Music", ["Previous station or song"] = "Předchozí stanice nebo skladba", ["Next station or song"] = "Další stanice nebo skladba", ["Volume down"] = "Snížit hlasitost", ["Volume up"] = "Zvýšit hlasitost" },
    hu = { ["Ignition off"] = "Gyújtás ki", ["Paused"] = "Szünetel", ["Connecting"] = "Csatlakozás", ["Cannot play"] = "Nem játszható le", ["Waiting"] = "Vár", ["Playing"] = "Szól", ["Leaks outside"] = "Kiszűrődik", ["Silent outside"] = "Kint csend", ["Switch the bus power on"] = "Kapcsolja be a busz áramát", ["Starting the sound bridge"] = "A hanghíd indul", ["In the cabin, full clear sound"] = "Az utastérben, teljes hang", ["Door or window open, %s"] = "Nyitott ajtó vagy ablak, %s", ["Muffled from outside, %s, %.0f Hz"] = "Kintről tompa, %s, %.0f Hz", ["Muffled from outside, %s"] = "Kintről tompa, %s", ["Not audible from outside, %s"] = "Kintről nem hallható, %s", ["Station %d / %d"] = "Állomás %d / %d", ["ffmpeg.exe not found"] = "Az ffmpeg.exe nem található", ["Live"] = "Élő adás", ["Play with %s"] = "Lejátszás: %s", ["Unknown artist"] = "Ismeretlen előadó", ["Waiting for the app"] = "Várakozás az appra", ["%s must be open"] = "Legyen nyitva: %s", ["Ready"] = "Kész", ["Music"] = "Zene", ["Previous"] = "Előző", ["Pause"] = "Szünet", ["Play"] = "Lejátszás", ["Next"] = "Következő", ["Radio"] = "Rádió", ["Stations from"] = "Adók innen", ["Volume"] = "Hangerő", ["Panel %s · Play %s"] = "Panel %s · Zene %s", ["Radio panel on / off"] = "Rádiópanel be / ki", ["Play / pause"] = "Lejátszás / szünet", ["Source: Radio → Spotify → YT Music"] = "Forrás: Rádió → Spotify → YT Music", ["Previous station or song"] = "Előző állomás vagy szám", ["Next station or song"] = "Következő állomás vagy szám", ["Volume down"] = "Halkabban", ["Volume up"] = "Hangosabban" },
    fr = { ["Ignition off"] = "Contact coupé", ["Paused"] = "En pause", ["Connecting"] = "Connexion", ["Cannot play"] = "Lecture impossible", ["Waiting"] = "En attente", ["Playing"] = "Lecture", ["Leaks outside"] = "S'entend dehors", ["Silent outside"] = "Silence dehors", ["Switch the bus power on"] = "Mettez le bus sous tension", ["Starting the sound bridge"] = "Démarrage du pont audio", ["In the cabin, full clear sound"] = "Dans le bus, son complet", ["Door or window open, %s"] = "Porte ou vitre ouverte, %s", ["Muffled from outside, %s, %.0f Hz"] = "Étouffé de l'extérieur, %s, %.0f Hz", ["Muffled from outside, %s"] = "Étouffé de l'extérieur, %s", ["Not audible from outside, %s"] = "Inaudible de l'extérieur, %s", ["ffmpeg.exe not found"] = "ffmpeg.exe introuvable", ["Live"] = "En direct", ["Play with %s"] = "%s pour lire", ["Unknown artist"] = "Artiste inconnu", ["Waiting for the app"] = "En attente de l'application", ["%s must be open"] = "%s doit être ouvert", ["Ready"] = "Prêt", ["Music"] = "Musique", ["Previous"] = "Précédent", ["Play"] = "Lecture", ["Next"] = "Suivant", ["Stations from"] = "Stations de", ["Panel %s · Play %s"] = "Panneau %s · Lire %s", ["Radio panel on / off"] = "Panneau radio marche / arrêt", ["Play / pause"] = "Lecture / pause", ["Source: Radio → Spotify → YT Music"] = "Source : Radio → Spotify → YT Music", ["Previous station or song"] = "Station ou titre précédent", ["Next station or song"] = "Station ou titre suivant", ["Volume down"] = "Baisser le volume", ["Volume up"] = "Monter le volume" },
    ru = { ["Ignition off"] = "Зажигание выкл.", ["Paused"] = "Пауза", ["Connecting"] = "Подключение", ["Cannot play"] = "Не воспроизводится", ["Waiting"] = "Ожидание", ["Playing"] = "Играет", ["Leaks outside"] = "Слышно снаружи", ["Silent outside"] = "Снаружи тихо", ["Switch the bus power on"] = "Включите питание автобуса", ["Starting the sound bridge"] = "Запуск звукового моста", ["In the cabin, full clear sound"] = "В салоне, полный звук", ["Door or window open, %s"] = "Открыта дверь или окно, %s", ["Muffled from outside, %s, %.0f Hz"] = "Снаружи приглушённо, %s, %.0f Hz", ["Muffled from outside, %s"] = "Снаружи приглушённо, %s", ["Not audible from outside, %s"] = "Снаружи не слышно, %s", ["Station %d / %d"] = "Станция %d / %d", ["ffmpeg.exe not found"] = "ffmpeg.exe не найден", ["Live"] = "Прямой эфир", ["Play with %s"] = "%s для запуска", ["Unknown artist"] = "Неизвестный исполнитель", ["Waiting for the app"] = "Ожидание приложения", ["%s must be open"] = "Откройте %s", ["Ready"] = "Готово", ["Music"] = "Музыка", ["Previous"] = "Назад", ["Pause"] = "Пауза", ["Play"] = "Играть", ["Next"] = "Далее", ["Radio"] = "Радио", ["Stations from"] = "Станции страны", ["Volume"] = "Громкость", ["Panel %s · Play %s"] = "Панель %s · Пуск %s", ["Radio panel on / off"] = "Панель радио вкл. / выкл.", ["Play / pause"] = "Пуск / пауза", ["Source: Radio → Spotify → YT Music"] = "Источник: Радио → Spotify → YT Music", ["Previous station or song"] = "Предыдущая станция или песня", ["Next station or song"] = "Следующая станция или песня", ["Volume down"] = "Тише", ["Volume up"] = "Громче" },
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

-- ---- config ----
local CFG = {
  PANEL_ID          = "aegis_fm",    -- not "aegis_radio", aegis_dispatch uses that one
  UDP_PORT          = 19860,         -- 19850 belongs to aegis_dispatch
  STATE_FILE        = "state.json",
  BRIDGE_REL_1      = "aegis_fm.data/aegis_fm_bridge.exe",
  BRIDGE_REL_2      = "aegis_fm_bridge.exe",

  ANCHOR            = "bottom_right",
  POS_X             = 14,
  POS_Y             = 84,
  WIDTH             = 296,

  -- left hand keys, checked against the game, plugins and windows
  -- Ctrl+Q/S/W/F are taken, never use them
  KEY_PANEL         = "Ctrl+KeyR",   -- panel on/off
  KEY_PLAY_PAUSE    = "Ctrl+KeyE",   -- play / pause (Ctrl+S is quicksave)
  KEY_SOURCE        = "Ctrl+KeyC",   -- source: radio -> spotify -> yt music
  KEY_PREV          = "Ctrl+KeyA",   -- previous station / song
  KEY_NEXT          = "Ctrl+KeyD",   -- next station / song
  KEY_VOL_DOWN      = "Ctrl+KeyZ",   -- volume -5% (Ctrl+Q quits the game)
  KEY_VOL_UP        = "Ctrl+KeyX",   -- volume +5%

  DT_TELEMETRY      = 0.05,          -- 20 Hz camera/distance/door/window stream
  DT_STATE_POLL     = 0.25,          -- 4 Hz read state.json
  DT_UI_REFRESH     = 0.20,          -- 5 Hz panel refresh, only while open
  DT_BRIDGE_RETRY   = 4.00,          -- wait before starting the bridge again

  VOL_STEP          = 0.05,          -- volume step
  DEF_VOL           = 0.55,          -- start volume

  DT_ANIM           = 0.10,          -- 10 Hz light pulse, only while open

  -- colors, same as aegis_ac
  COL_BG            = "#08090A8C",
  COL_DIV           = "#FFFFFF24",
  COL_TEXT          = "#FFFFFF",
  COL_LABEL         = "#D5D8DC",
  COL_ICE           = "#8FE3FF",
  COL_WARM          = "#FFC46B",
  COL_OK            = "#7DF0B0",
  COL_ALERT         = "#FF8A7A",
  COL_IDLE          = "#FFFFFF16",
}

-- only used if stations.json cannot be read
local DEFAULT_STATIONS = { "Radio" }

-- windows, roof hatch, power, and the bus own radio
local READ_VARS = {
  "elec_busbar_main",
  "elec_busbar_master",
  "cp_fahrerfenster_pos",
  "ele_fenster",
  "cp_klappfenster_OL1", "cp_klappfenster_OL2", "cp_klappfenster_OL3", "cp_klappfenster_OL4",
  "cp_klappfenster_OR1", "cp_klappfenster_OR2", "cp_klappfenster_OR3", "cp_klappfenster_OR4",
  "cp_klappfenster_UL1", "cp_klappfenster_UL2", "cp_klappfenster_UL3", "cp_klappfenster_UL4",
  "cp_klappfenster_UR1", "cp_klappfenster_UR2", "cp_klappfenster_UR3", "cp_klappfenster_UR4",
  "cp_klappfenster_1", "cp_klappfenster_2", "cp_klappfenster_3", "cp_klappfenster_4",
  "cp_dachluke_1", "cp_dachluke_2", "cp_dachluke_3",
  "cp_dachluke_1_pos", "cp_dachluke_2_pos",
  "cabinair_Vrate_doorwindow",
  "SndExt_Radio",
  "SndVol_Radio",
}

local PAX_WIN_VARS = {
  "cp_klappfenster_OL1", "cp_klappfenster_OL2", "cp_klappfenster_OL3", "cp_klappfenster_OL4",
  "cp_klappfenster_OR1", "cp_klappfenster_OR2", "cp_klappfenster_OR3", "cp_klappfenster_OR4",
  "cp_klappfenster_UL1", "cp_klappfenster_UL2", "cp_klappfenster_UL3", "cp_klappfenster_UL4",
  "cp_klappfenster_UR1", "cp_klappfenster_UR2", "cp_klappfenster_UR3", "cp_klappfenster_UR4",
  "cp_klappfenster_1", "cp_klappfenster_2", "cp_klappfenster_3", "cp_klappfenster_4",
}

local HATCH_VARS = {
  "cp_dachluke_1", "cp_dachluke_2", "cp_dachluke_3",
  "cp_dachluke_1_pos", "cp_dachluke_2_pos",
}

local MUTE_NATIVE_RADIO = { SndVol_Radio = 0.0 }

-- ---- live state ----
local ST = {
  has_ui          = true,
  has_net         = true,
  has_files       = true,
  has_camera      = true,
  has_process     = true,
  has_write       = true,
  has_json_decode = false,
  err_count       = 0,
  ui_err_logged   = false,

  data_dir        = nil,
  proc_handle     = nil,
  proc_tried_alt  = false,
  bridge_retry_t  = 0.0,
  bridge_alive    = false,
  last_state_ts   = 0,
  state_stale_s   = 0.0,

  panel_open      = false,
  panel_built     = false,
  owns_focus      = false,
  focus_guard_t   = 0.0,
  last_ui_sig     = nil,

  -- what the user picked
  source          = "radio",      -- radio | spotify | ytmusic
  user_playing    = false,
  user_vol        = CFG.DEF_VOL,
  station_idx     = 1,
  station_count   = #DEFAULT_STATIONS,
  stations        = DEFAULT_STATIONS,

  -- waiting command, the number makes sure it runs once
  cmd_seq         = 0,
  pending_cmd     = nil,
  pending_cmd_ttl = 0,

  -- bus and sound telemetry
  elec_ok         = false,
  in_cab          = true,
  view_name       = "driver",
  dist_m          = 0.0,
  pan             = 0.0,
  openness        = 0.0,
  door_open_max   = 0.0,
  drv_win_open    = 0.0,

  -- what the bridge told us (state.json)
  b_playing       = false,
  b_station_name  = "",
  b_title         = "",
  b_artist        = "",
  b_acoustic      = "PAUSED",
  b_cutoff_hz     = 20000.0,
  b_dsp_gain      = 0.0,
  b_smtc_found    = false,
  b_ffmpeg_ok     = true,

  -- timers
  poll_acc        = 0.0,
  ui_acc          = 0.0,
}

-- stations with their country, last = last station played per country
local RD = { id = {}, country = {}, countries = {}, last = {} }

-- ---- helpers ----
local function finite(v)
  if type(v) ~= "number" or v ~= v or v == math_huge or v == -math_huge then
    return nil
  end
  return v
end

-- keep v between lo and hi
local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

-- log an error, max 12
local function log_err(msg)
  if ST.err_count >= 12 then return end
  ST.err_count = ST.err_count + 1
  if omsi and type(omsi.warn) == "function" then
    pcall(omsi.warn, "[aegis_fm] " .. tostring(msg))
  end
end

-- cut text to max chars without breaking utf8
local function utf8_truncate(str, max_chars)
  if type(str) ~= "string" then return "" end
  local s = str_gsub(str_gsub(str_gsub(str, "^%s+", ""), "%s+$", ""), "%s+", " ")
  local chars, cut_byte, i, len = 0, nil, 1, #s
  while i <= len do
    local b = string.byte(s, i)
    local step = (b >= 240 and 4) or (b >= 224 and 3) or (b >= 192 and 2) or 1
    chars = chars + 1
    if chars == max_chars - 1 then
      cut_byte = i + step - 1
    elseif chars > max_chars then
      if cut_byte then return str_sub(s, 1, cut_byte) .. ".." end
      return str_sub(s, 1, i - 1) .. ".."
    end
    i = i + step
  end
  return s
end

-- check permissions
local function check_permissions()
  if not omsi then return end
  if type(omsi.json) == "table" and type(omsi.json.decode) == "function" then
    ST.has_json_decode = true
  end
  if type(omsi.files) == "table" and type(omsi.files.dir) == "function" then
    local ok_d, d = pcall(omsi.files.dir)
    if ok_d and type(d) == "string" and d ~= "" then
      ST.data_dir = d
    end
  end
  if type(omsi.plugin) == "table" and type(omsi.plugin.permissions) == "function" then
    local ok, list = pcall(omsi.plugin.permissions)
    if ok and type(list) == "table" then
      local g = {}
      for i = 1, #list do g[list[i]] = true end
      ST.has_ui      = (g.ui == true)
      ST.has_net     = (g.network_local == true)
      ST.has_files   = (g.storage == true)
      ST.has_camera  = (g.camera == true)
      ST.has_process = (g.process == true)
      ST.has_write   = (g.vehicle_write == true)
    end
  end
end

-- are we in a bus
local function has_vehicle()
  if not omsi or type(omsi.has_vehicle) ~= "function" then return false end
  local ok, v = pcall(omsi.has_vehicle)
  return ok and v == true
end

-- is the user typing
local function is_typing()
  if omsi and type(omsi.ui) == "table" and type(omsi.ui.typing) == "function" then
    local ok, t = pcall(omsi.ui.typing)
    if ok and t == true then return true end
  end
  return false
end

-- ---- bridge process: start, single instance, clean exit ----
local function send_udp_json(payload)
  if (not ST.has_net) or (not omsi) or type(omsi.send) ~= "function" then
    return false
  end
  local ok, sent = pcall(omsi.send, CFG.UDP_PORT + (ST.port_add or 0), payload)
  return ok and sent == true
end

-- start the bridge if it is not running
local function ensure_bridge_started()
  if (not ST.has_process) or (not omsi) or type(omsi.process) ~= "table" or type(omsi.process.start) ~= "function" then
    return
  end
  if ST.bridge_alive then return end

  -- already running or waiting for approval
  if ST.proc_handle ~= nil and type(omsi.process.status) == "function" then
    local ok_s, st = pcall(omsi.process.status, ST.proc_handle)
    if ok_s and type(st) == "table" then
      if st.running or st.starting or st.awaiting_permission then
        return
      end
      if st.failed and (not ST.proc_tried_alt) then
        -- try the other relative path once
        if type(omsi.process.forget) == "function" then pcall(omsi.process.forget, ST.proc_handle) end
        ST.proc_handle = nil
        ST.proc_tried_alt = true
      elseif st.exited or st.failed then
        if type(omsi.process.forget) == "function" then pcall(omsi.process.forget, ST.proc_handle) end
        ST.proc_handle = nil
        -- it never answered: the port is taken by another program, try the next one
        if not ST.port_ok then ST.port_add = ((ST.port_add or 0) + 1) % 10 end
      end
    end
  end

  if ST.proc_handle ~= nil then return end

  local rel_exe = ST.proc_tried_alt and CFG.BRIDGE_REL_2 or CFG.BRIDGE_REL_1
  local args = {}
  if ST.data_dir and ST.data_dir ~= "" then
    args[1] = ST.data_dir
    args[2] = tostring(CFG.UDP_PORT + (ST.port_add or 0))
  end

  local ok_p, handle, reason = pcall(omsi.process.start, rel_exe, args)
  if ok_p and handle ~= nil then
    ST.proc_handle = handle
  elseif (not ST.proc_tried_alt) then
    ST.proc_tried_alt = true
    local ok2, h2 = pcall(omsi.process.start, CFG.BRIDGE_REL_2, args)
    if ok2 and h2 ~= nil then
      ST.proc_handle = h2
    else
      log_err("bridge did not start: " .. tostring(reason))
    end
  end
end

-- stop the bridge
local function shutdown_bridge()
  ST.cmd_seq = ST.cmd_seq + 1
  local msg = str_fmt('{"cmd":"shutdown","cmd_seq":%d,"elec":0,"play":0}', ST.cmd_seq)
  -- ask it to quit by udp so it can restore the volume of other apps
  -- (no process.kill here, the bridge also quits by itself after 4 s of silence)
  send_udp_json(msg)
  send_udp_json(msg)
  ST.bridge_alive = false
end

-- ---- telemetry: power, camera, distance, stereo pan, doors and windows ----
local function read_bus_vars(names)
  local out = {}
  if not omsi then return out end
  if type(omsi.bus) == "table" and type(omsi.bus.get_vars) == "function" then
    local ok, tbl = pcall(omsi.bus.get_vars, names)
    if ok and type(tbl) == "table" then
      for k, v in pairs(tbl) do
        local fv = finite(v)
        if fv ~= nil then out[k] = fv end
      end
      return out
    end
  end
  return out
end

-- game volume setting
local function read_game_volume()
  if omsi and type(omsi.audio) == "table" and type(omsi.audio.volume) == "function" then
    local ok, v = pcall(omsi.audio.volume)
    if ok and finite(v) ~= nil then return clamp(v, 0.0, 1.0) end
  end
  return 1.0
end

-- collect everything
local function collect_telemetry()
  if not has_vehicle() then
    ST.elec_ok       = false
    ST.in_cab        = true
    ST.view_name     = "foot"
    ST.dist_m        = 0.0
    ST.pan           = 0.0
    ST.openness      = 0.0
    ST.door_open_max = 0.0
    ST.drv_win_open  = 0.0
    return
  end

  local v = read_bus_vars(READ_VARS)

  -- 1. power
  local busbar = v.elec_busbar_main
  if busbar == nil then busbar = v.elec_busbar_master end
  local elec_ok = false
  if busbar ~= nil then
    elec_ok = (busbar > 0.5)
  elseif omsi and type(omsi.bus) == "table" and type(omsi.bus.state) == "function" then
    local ok_st, bs = pcall(omsi.bus.state)
    if ok_st and type(bs) == "table" and bs.electrics == true then
      elec_ok = true
    end
  end
  ST.elec_ok = elec_ok

  -- 2. mute the bus own radio while ours plays
  if ST.has_write and elec_ok and ST.user_playing and (v.SndExt_Radio or 0) > 0.5 and (v.SndVol_Radio or 0) > 0.001 then
    if omsi and type(omsi.bus) == "table" and type(omsi.bus.set_vars) == "function" then
      pcall(omsi.bus.set_vars, MUTE_NATIVE_RADIO)
    elseif omsi and type(omsi.set_var) == "function" then
      pcall(omsi.set_var, "SndVol_Radio", 0.0)
    end
  end

  -- 3. camera distance and stereo pan
  local in_cab = true
  local view_s = "driver"
  local dist_m = 0.0
  local pan    = 0.0

  if ST.has_camera and omsi and type(omsi.camera) == "table" and type(omsi.camera.get) == "function" then
    local ok_c, cam = pcall(omsi.camera.get)
    if ok_c and type(cam) == "table" then
      in_cab = (cam.in_cab == true)
      if type(cam.view) == "string" then view_s = cam.view end
      if (not in_cab) and type(omsi.body_frame) == "function" then
        local ok_b, bx, by, bz = pcall(omsi.body_frame, 0)
        if ok_b and finite(bx) and finite(by) and finite(bz) and finite(cam.x) and finite(cam.y) and finite(cam.z) then
          -- bus center, about 1.5 m above the body origin
          local dx = bx - cam.x
          local dy = by - cam.y
          local dz = (bz + 1.5) - cam.z
          dist_m = math_sqrt(dx * dx + dy * dy + dz * dz)

          -- left/right pan: yaw is degrees clockwise from north, right vector = (cos, -sin)
          local horiz = math_sqrt(dx * dx + dy * dy)
          if horiz > 0.4 and finite(cam.yaw) then
            local yr = cam.yaw * DEG2RAD
            local right_x = math_cos(yr)
            local right_y = -math_sin(yr)
            pan = clamp(((dx * right_x) + (dy * right_y)) / horiz, -1.0, 1.0)
          end
        end
      end
    end
  elseif ST.has_camera and omsi and type(omsi.camera) == "table" and type(omsi.camera.in_cab) == "function" then
    local ok_ic, ic = pcall(omsi.camera.in_cab)
    if ok_ic and type(ic) == "boolean" then in_cab = ic end
  end

  ST.in_cab    = in_cab
  ST.view_name = view_s
  ST.dist_m    = dist_m
  ST.pan       = pan

  -- 4. how open are doors, windows and hatch, 0..1
  local door_max = 0.0
  local door_sum = 0.0
  if omsi and type(omsi.bus) == "table" and type(omsi.bus.doors) == "function" then
    local ok_d, dlist = pcall(omsi.bus.doors)
    if ok_d and type(dlist) == "table" then
      for i = 1, #dlist do
        local dv = finite(dlist[i])
        if dv and dv > 0.0 then
          local c = clamp(dv, 0.0, 1.0)
          if c > door_max then door_max = c end
          door_sum = door_sum + c
        end
      end
    end
  end
  if door_max == 0.0 and omsi and type(omsi.bus) == "table" and type(omsi.bus.doors_open) == "function" then
    local ok_do, any_open = pcall(omsi.bus.doors_open)
    if ok_do and any_open == true then door_max = 0.85 end
  end

  local drv_win = math_max(clamp(v.cp_fahrerfenster_pos or 0.0, 0.0, 1.0), clamp(v.ele_fenster or 0.0, 0.0, 1.0))

  local pax_win_sum = 0.0
  for i = 1, #PAX_WIN_VARS do
    local wv = v[PAX_WIN_VARS[i]]
    if wv and wv > 0.02 then
      pax_win_sum = pax_win_sum + clamp(wv, 0.0, 1.0)
    end
  end
  local pax_win = clamp(pax_win_sum * 0.35, 0.0, 1.0)

  local hatch_max = 0.0
  for i = 1, #HATCH_VARS do
    local hv = v[HATCH_VARS[i]]
    if hv and hv > 0.02 then
      local c = clamp(math_abs(hv), 0.0, 1.0)
      if c > hatch_max then hatch_max = c end
    end
  end

  local door_eff = clamp(door_max * 0.88 + math_min(door_sum, 3.0) * 0.06, 0.0, 1.0)
  local openness = clamp(door_eff + drv_win * 0.72 + pax_win * 0.35 + hatch_max * 0.25, 0.0, 1.0)

  -- fallback for mods without door/window vars
  if openness < 0.01 and (v.cabinair_Vrate_doorwindow or 0) > 0.08 then
    openness = clamp(v.cabinair_Vrate_doorwindow * 0.65, 0.0, 0.85)
  end

  ST.door_open_max = door_max
  ST.drv_win_open  = drv_win
  ST.openness      = openness
end

-- send it to the bridge
local function push_udp_telemetry()
  local gvol = read_game_volume()
  local cmd_part = ""
  if ST.pending_cmd ~= nil and ST.pending_cmd_ttl > 0 then
    cmd_part = str_fmt(',"cmd":"%s","cmd_seq":%d', ST.pending_cmd, ST.cmd_seq)
    ST.pending_cmd_ttl = ST.pending_cmd_ttl - 1
    if ST.pending_cmd_ttl <= 0 then ST.pending_cmd = nil end
  end

  local payload = str_fmt(
    '{"elec":%d,"in_cab":%d,"view":"%s","dist":%.2f,"pan":%.3f,"open":%.3f,"vol":%.3f,"game_vol":%.3f,"src":"%s","play":%d,"st":%d%s}',
    ST.elec_ok and 1 or 0,
    ST.in_cab and 1 or 0,
    ST.view_name,
    ST.dist_m,
    ST.pan,
    ST.openness,
    ST.user_vol,
    gvol,
    ST.source,
    ST.user_playing and 1 or 0,
    ST.station_idx,
    cmd_part
  )
  send_udp_json(payload)
end

-- ---- read state.json: song, station, sound info ----
-- the writer changes this file in memory while we read. the counters at both ends are equal only if the text is whole
local function whole(s)
  local n = type(s) == "string" and str_match(s, '^{"sq":"(%d+)"')
  return not n or str_match(s:sub(-20), '"sq2":"(%d+)"}%s*$') == n
end

local function poll_bridge_state()
  if (not ST.has_files) or (not omsi) or type(omsi.files) ~= "table" or type(omsi.files.read) ~= "function" then
    return
  end
  local ok_r, raw = pcall(omsi.files.read, CFG.STATE_FILE)
  if (not ok_r) or type(raw) ~= "string" or raw == "" or not whole(raw) then
    ST.state_stale_s = ST.state_stale_s + CFG.DT_STATE_POLL
    if ST.state_stale_s > 2.5 then ST.bridge_alive = false end
    return
  end

  local d = nil
  if ST.has_json_decode then
    local ok_j, parsed = pcall(omsi.json.decode, raw)
    if ok_j and type(parsed) == "table" then d = parsed end
  end

  if type(d) == "table" then
    local ts = finite(d.ts) or 0
    if ts ~= ST.last_state_ts and d.alive == true then
      ST.last_state_ts = ts
      ST.state_stale_s = 0.0
      ST.bridge_alive  = true
      ST.port_ok       = true
    else
      ST.state_stale_s = ST.state_stale_s + CFG.DT_STATE_POLL
      if ST.state_stale_s > 2.5 or d.alive == false then
        ST.bridge_alive = false
      end
    end

    if type(d.playing) == "boolean" then ST.b_playing = d.playing end
    if type(d.station_name) == "string" then ST.b_station_name = d.station_name end
    if type(d.title) == "string" then ST.b_title = d.title end
    if type(d.artist) == "string" then ST.b_artist = d.artist end
    if type(d.acoustic_state) == "string" then ST.b_acoustic = d.acoustic_state end
    if finite(d.dsp_cutoff_hz) then ST.b_cutoff_hz = d.dsp_cutoff_hz end
    if finite(d.dsp_gain) then ST.b_dsp_gain = d.dsp_gain end
    if type(d.smtc_found) == "boolean" then ST.b_smtc_found = d.smtc_found end
    if type(d.ffmpeg_ok) == "boolean" then ST.b_ffmpeg_ok = d.ffmpeg_ok end
    if #RD.id == 0 and type(d.stations) == "table" and #d.stations > 0 then
      ST.stations      = d.stations
      ST.station_count = #d.stations
      if ST.station_idx > ST.station_count then ST.station_idx = 1 end
    end
  else
    -- small fallback parser if there is no json.decode
    local alive_s = str_match(raw, '"alive"%s*:%s*(%a+)')
    local ts_s    = tonumber(str_match(raw, '"ts"%s*:%s*(%d+)') or "0") or 0
    if alive_s == "true" and ts_s ~= ST.last_state_ts then
      ST.last_state_ts = ts_s
      ST.state_stale_s = 0.0
      ST.bridge_alive  = true
    else
      ST.state_stale_s = ST.state_stale_s + CFG.DT_STATE_POLL
      if ST.state_stale_s > 2.5 or alive_s == "false" then ST.bridge_alive = false end
    end
    ST.b_station_name = str_match(raw, '"station_name"%s*:%s*"([^"]*)"') or ST.b_station_name
    ST.b_title        = str_match(raw, '"title"%s*:%s*"([^"]*)"') or ST.b_title
    ST.b_artist       = str_match(raw, '"artist"%s*:%s*"([^"]*)"') or ST.b_artist
    ST.b_acoustic     = str_match(raw, '"acoustic_state"%s*:%s*"([^"]*)"') or ST.b_acoustic
  end
end

-- ---- actions, shared by keys and panel ----
local function queue_cmd(cmd)
  ST.cmd_seq         = ST.cmd_seq + 1
  ST.pending_cmd     = cmd
  ST.pending_cmd_ttl = 3 -- sent in 3 packets in case one is lost, the bridge runs it once
  ensure_bridge_started()
  push_udp_telemetry()
end

-- play / pause
local function act_toggle_play()
  ST.user_playing = not ST.user_playing
  if ST.source == "spotify" or ST.source == "ytmusic" then
    queue_cmd(ST.user_playing and "play" or "pause")
  else
    ensure_bridge_started()
    push_udp_telemetry()
  end
end

-- set the source
local function act_set_source(new_src)
  if ST.source == new_src then return end
  ST.source = new_src
  ST.b_title = ""
  ST.b_artist = ""
  ensure_bridge_started()
  push_udp_telemetry()
end

-- next source
local function act_cycle_source()
  if ST.source == "radio" then
    act_set_source("spotify")
  elseif ST.source == "spotify" then
    act_set_source("ytmusic")
  else
    act_set_source("radio")
  end
end

-- ---- station list: stations.json, each station has a country ----
local function load_stations()
  if (not ST.has_files) or type(omsi.files) ~= "table" or type(omsi.files.read) ~= "function" or not ST.has_json_decode then return end
  local ok, raw = pcall(omsi.files.read, "stations.json")
  local ok2, d = pcall(omsi.json.decode, ok and type(raw) == "string" and raw or "{}")
  if not ok2 or type(d) ~= "table" or type(d.stations) ~= "table" or #d.stations == 0 then return end
  local names, seen = {}, {}
  RD.id, RD.country, RD.countries = {}, {}, {}
  for i = 1, #d.stations do
    local s = d.stations[i]
    local c = type(s.country) == "string" and s.country or "TR"
    names[i], RD.id[i], RD.country[i] = tostring(s.name or s.id or "?"), tostring(s.id or i), c
    if not seen[c] then
      seen[c] = true
      RD.countries[#RD.countries + 1] = c
    end
  end
  ST.stations, ST.station_count = names, #names
end

-- first station of a country, or the last one played there
local function first_of(country)
  if RD.last[country] then return RD.last[country] end
  for i = 1, #RD.country do
    if RD.country[i] == country then return i end
  end
  return nil
end

-- the station and country are kept for the next start, they dont depend on the language
local function save_station()
  local id = RD.id[ST.station_idx]
  if id == nil then return end
  RD.last[RD.country[ST.station_idx]] = ST.station_idx
  if type(omsi.files) == "table" and type(omsi.files.write) == "function" then
    pcall(omsi.files.write, "last_station.txt", id)
  end
end

-- station of the last session. first start ever: the country of the game language
local function restore_station()
  local ok, id = pcall(function() return omsi.files.read("last_station.txt") end)
  if ok and type(id) == "string" then
    for i = 1, #RD.id do
      if RD.id[i] == str_match(id, "%S+") then
        ST.station_idx = i
        return
      end
    end
  end
  local home = { tr = "TR", en = "GB", de = "DE", pl = "PL", cs = "CZ", hu = "HU", fr = "FR", ru = "RU" }
  ST.station_idx = first_of(home[I18N.cur] or "") or 1
end

-- next / previous station of the same country
local function step_station(dir)
  local n = math_max(1, ST.station_count)
  local c = RD.country[ST.station_idx]
  for _ = 1, n do
    ST.station_idx = (ST.station_idx - 1 + dir) % n + 1
    if c == nil or RD.country[ST.station_idx] == c then break end
  end
  save_station()
end

-- country button on the panel
local function act_country(c)
  local i = first_of(c)
  if i == nil then return end
  ST.station_idx = i
  ST.b_title = ""
  save_station()
  ensure_bridge_started()
  push_udp_telemetry()
end

-- place inside the country and how many it has
local function station_pos()
  local c = RD.country[ST.station_idx]
  if c == nil then return ST.station_idx, math_max(1, ST.station_count) end
  local pos, n = 0, 0
  for i = 1, #RD.country do
    if RD.country[i] == c then
      n = n + 1
      if i <= ST.station_idx then pos = n end
    end
  end
  return pos, n
end

-- previous station or song
local function act_prev()
  if ST.source == "radio" then
    step_station(-1)
    ST.b_title = ""
    ensure_bridge_started()
    push_udp_telemetry()
  else
    queue_cmd("prev")
  end
end

-- next station or song
local function act_next()
  if ST.source == "radio" then
    step_station(1)
    ST.b_title = ""
    ensure_bridge_started()
    push_udp_telemetry()
  else
    queue_cmd("next")
  end
end

-- volume up/down in 5% steps
local function act_volume_delta(delta)
  local pct = math_floor(((ST.user_vol + delta) * 100.0) / 5.0 + 0.5) * 5
  ST.user_vol = clamp(pct / 100.0, 0.0, 1.0)
  push_udp_telemetry()
end

-- ---- panel ui, same style as aegis_ac ----
local function release_focus()
  if ST.owns_focus then
    ST.owns_focus = false
    if ST.has_ui and omsi and type(omsi.ui) == "table" and type(omsi.ui.focus) == "function" then
      pcall(omsi.ui.focus, false)
    end
  end
end

-- close the panel
local function close_panel(also_unfocus)
  ST.panel_open  = false
  ST.panel_built = false
  ST.last_ui_sig = nil
  if ST.has_ui and omsi and type(omsi.ui) == "table" and type(omsi.ui.remove) == "function" then
    pcall(omsi.ui.remove, CFG.PANEL_ID)
  end
  if also_unfocus ~= false then
    release_focus()
  else
    ST.owns_focus = false
  end
end

local UI = { t = 0.0, acc = 0.0, sent = {} }

-- text, color, pulse
local function status_info()
  if not ST.elec_ok then return T("Ignition off"), CFG.COL_ALERT, false end
  if not ST.user_playing then return T("Paused"), CFG.COL_LABEL, false end
  if not ST.bridge_alive then return T("Connecting"), CFG.COL_WARM, true end
  if ST.source == "radio" then
    if not ST.b_ffmpeg_ok then return T("Cannot play"), CFG.COL_ALERT, false end
  elseif not ST.b_smtc_found then
    return T("Waiting"), CFG.COL_WARM, true
  end
  if ST.in_cab then return T("Playing"), CFG.COL_OK, true end
  if ST.b_acoustic == "OUT_LEAK" then return T("Leaks outside"), CFG.COL_ICE, true end
  return T("Silent outside"), CFG.COL_LABEL, false
end

-- distance text
local function meters()
  return I18N.num(str_fmt("%.1f m", ST.dist_m))
end

-- short text about how it sounds right now
local function acoustic_hint_text()
  if not ST.elec_ok then return T("Switch the bus power on") end
  if not ST.bridge_alive then return T("Starting the sound bridge") end
  if ST.in_cab then return T("In the cabin, full clear sound") end
  if ST.door_open_max > 0.08 or ST.drv_win_open > 0.08 then
    return T("Door or window open, %s", meters())
  end
  if ST.b_acoustic == "OUT_LEAK" then
    if ST.source == "radio" then
      return T("Muffled from outside, %s, %.0f Hz", meters(), ST.b_cutoff_hz)
    end
    return T("Muffled from outside, %s", meters())
  end
  return T("Not audible from outside, %s", meters())
end

-- label, big name, sub line (names are shown as they come)
local function track_info()
  local label, name, sub
  if ST.source == "radio" then
    label = T("Station %d / %d", station_pos())
    if RD.country[ST.station_idx] then label = RD.country[ST.station_idx] .. " · " .. label end
    name  = ST.stations[ST.station_idx] or ST.b_station_name
    if not ST.b_ffmpeg_ok then
      sub = T("ffmpeg.exe not found")
    elseif ST.b_title ~= "" then
      sub = ST.b_title
    else
      sub = ST.user_playing and T("Live") or T("Play with %s", HK.of("fm_play"))
    end
  else
    local app = (ST.source == "spotify") and "Spotify" or "YouTube Music"
    label = app
    if ST.b_smtc_found and ST.b_title ~= "" then
      name = ST.b_title
      sub  = (ST.b_artist ~= "") and ST.b_artist or T("Unknown artist")
    elseif not ST.b_smtc_found then
      name = T("Waiting for the app")
      sub  = T("%s must be open", app)
    else
      name = T("Ready")
      sub  = T("Play with %s", HK.of("fm_play"))
    end
  end
  return label, utf8_truncate(name, 24), utf8_truncate(sub, 38)
end

-- volume text
local function fmt_volume()
  local v = math_floor(ST.user_vol * 100.0 + 0.5)
  return I18N.cur == "tr" and str_fmt("%%%d", v) or str_fmt("%d%%", v)
end

-- add alpha to a color
local function alpha(rgb, a)
  return str_fmt("%s%02X", rgb, clamp(math_floor(a * 255 + 0.5), 0, 255))
end

-- breathing light 0..1, dim when off
local function breathe(active, col)
  if col == CFG.COL_LABEL then return -1.3 end
  if not active then return 0.55 end
  return 0.5 + 0.5 * math_sin(UI.t * 3.9)
end

-- icon color with optional pulse
local function icon_color(col, pulse)
  return alpha(col, pulse and (0.55 + 0.45 * breathe(true)) or 1.0)
end

-- update one element in place, skip if same. false if it failed
local function put(id, sig, tbl)
  if UI.sent[id] == sig then return true end
  local ok, r = pcall(omsi.ui.update, CFG.PANEL_ID, id, tbl)
  if ok and r ~= false then
    UI.sent[id] = sig
    return true
  end
  return false
end

-- update one text
local function put_text(id, text, color)
  return put(id, text .. "|" .. color, { text = text, color = color })
end

-- light bar = soft glow + bright core + soft glow
local LED_PARTS = { "led_fm_a", "led_fm_c", "led_fm_b" }

-- color of one bar part
local function led_color(part, rgb, glow)
  if part == 2 then return alpha(rgb, 0.72 + 0.28 * glow) end
  return alpha(rgb, 0.10 + 0.32 * glow)
end

-- move the lights
local function animate_panel()
  if not ST.panel_open or not ST.panel_built or type(omsi.ui.update) ~= "function" then return end
  UI.acc = UI.acc + CFG.DT_TELEMETRY
  if UI.acc < CFG.DT_ANIM - 0.001 then return end
  UI.t   = UI.t + UI.acc
  UI.acc = 0.0
  local _, col, pulse = status_info()
  local glow = breathe(pulse, col)
  for i = 1, #LED_PARTS do
    local c = led_color(i, col, glow)
    put(LED_PARTS[i], c, { color = c })
  end
  local ic = icon_color(col, pulse)
  put("ico_fm", ic, { color = ic })
end

-- update texts in place so slider dragging is not interrupted
local function refresh_texts()
  local st_txt, st_col = status_info()
  local label, name, sub = track_info()
  local ok = put_text("txt_stat", st_txt, st_col)
  ok = put_text("txt_label", label, CFG.COL_LABEL) and ok
  ok = put_text("txt_name", name, CFG.COL_TEXT) and ok
  ok = put_text("txt_sub", sub, CFG.COL_LABEL) and ok
  ok = put_text("txt_vol", fmt_volume(), CFG.COL_TEXT) and ok
  return put_text("txt_hint", acoustic_hint_text(), CFG.COL_LABEL) and ok
end

-- build or refresh the panel
local function render_panel(force)
  if (not ST.panel_open) or (not ST.has_ui) then return end
  if not omsi or type(omsi.ui) ~= "table" or type(omsi.ui.set) ~= "function" then return end

  -- rebuild only when source or play state changes
  local layout = str_fmt("%s|%s", ST.source, tostring(ST.user_playing))
  if (not force) and ST.panel_built and layout == ST.last_ui_sig and type(omsi.ui.update) == "function" then
    if refresh_texts() then return end
  end
  ST.last_ui_sig = layout

  local st_txt, st_col, st_pulse = status_info()
  local label, name, sub = track_info()
  local glow = breathe(st_pulse, st_col)
  -- button helper
  local function btn(id, text, rgb, active, grow)
    return { type = "button", id = id, text = text, grow = grow,
             color = active and alpha(rgb, (rgb == CFG.COL_TEXT) and 0.30 or 0.42) or CFG.COL_IDLE }
  end

  local ch = {}
  -- add a row
  local function add(n) ch[#ch + 1] = n end

  -- 1. header: icon, name, state
  add({ type = "row", align = "between", gap = 6, children = {
    { type = "row", align = "center", gap = 5, children = {
      { type = "icon", id = "ico_fm", name = "radio", size = 15, color = icon_color(st_col, st_pulse) },
      { type = "text", text = T("Music"), size = 13, weight = "bold", color = CFG.COL_TEXT },
    } },
    { type = "text", id = "txt_stat", text = st_txt, size = 12, weight = "bold", color = st_col },
    { type = "button", id = "btn_close", text = "×", color = CFG.COL_IDLE },
  } })
  add({ type = "space", size = 2 })
  for i = 1, #LED_PARTS do
    add({ type = "bar", id = LED_PARTS[i], value = 1.0, height = (i == 2) and 3 or 2,
          color = led_color(i, st_col, glow), background = (i == 2) and "#FFFFFF1C" or "#00000000" })
  end
  add({ type = "space", size = 5 })

  -- 2. station / song
  add({ type = "text", id = "txt_label", text = label, size = 11, weight = "medium", color = CFG.COL_LABEL })
  add({ type = "text", id = "txt_name", text = name, size = 17, weight = "bold", color = CFG.COL_TEXT })
  add({ type = "text", id = "txt_sub", text = sub, size = 11, weight = "medium", color = CFG.COL_LABEL })
  add({ type = "space", size = 6 })

  -- 3. media buttons and source
  add({ type = "row", align = "between", gap = 5, children = {
    btn("btn_prev", T("Previous"), CFG.COL_ICE, false),
    btn("btn_play", ST.user_playing and T("Pause") or T("Play"), CFG.COL_OK, ST.user_playing, true),
    btn("btn_next", T("Next"), CFG.COL_ICE, false),
  } })
  add({ type = "space", size = 5 })
  add({ type = "row", align = "between", gap = 5, children = {
    btn("btn_src_radio", T("Radio"), CFG.COL_TEXT, ST.source == "radio", true),
    btn("btn_src_spotify", "Spotify", CFG.COL_TEXT, ST.source == "spotify", true),
    btn("btn_src_ytm", "YT Music", CFG.COL_TEXT, ST.source == "ytmusic", true),
  } })
  add({ type = "space", size = 7 })

  -- country of the stations. at most 5 in a row, more does not fit the text into the buttons
  if ST.source == "radio" and #RD.countries > 1 then
    local now_c = RD.country[ST.station_idx]
    add({ type = "text", text = T("Stations from"), size = 11, weight = "medium", color = CFG.COL_LABEL })
    add({ type = "space", size = 3 })
    local per_row = math.ceil(#RD.countries / math.ceil(#RD.countries / 5))
    for r = 1, #RD.countries, per_row do
      local row = {}
      for i = r, math_min(r + per_row - 1, #RD.countries) do
        local c = RD.countries[i]
        row[#row + 1] = btn("btn_c_" .. c, c, CFG.COL_ICE, c == now_c, true)
      end
      add({ type = "row", align = "between", gap = 4, children = row })
      add({ type = "space", size = 4 })
    end
    add({ type = "space", size = 3 })
  end

  -- 4. volume
  add({ type = "row", align = "between", gap = 5, children = {
    { type = "text", text = T("Volume"), size = 11, weight = "medium", color = CFG.COL_LABEL },
    { type = "text", id = "txt_vol", text = fmt_volume(), size = 13, weight = "bold", color = CFG.COL_TEXT },
    { type = "row", align = "center", gap = 5, children = {
      btn("btn_v_dn", "−", CFG.COL_ICE, false),
      btn("btn_v_up", "+", CFG.COL_ICE, false),
    } },
  } })
  add({ type = "slider", id = "sld_vol", min = 0, max = 100, step = 5,
        value = math_floor(ST.user_vol * 100.0 + 0.5), color = CFG.COL_ICE })
  add({ type = "space", size = 4 })
  add({ type = "text", id = "txt_hint", text = acoustic_hint_text(), size = 11, weight = "medium", color = CFG.COL_LABEL })
  add({ type = "space", size = 6 })
  add({ type = "divider", color = CFG.COL_DIV })
  add({ type = "space", size = 5 })

  -- 5. key hints
  add({ type = "text", text = T("Panel %s · Play %s", HK.of("fm_panel"), HK.of("fm_play")), size = 10, weight = "medium", color = CFG.COL_LABEL })

  local spec = {
    anchor     = CFG.ANCHOR,
    x          = CFG.POS_X,
    y          = CFG.POS_Y,
    width      = CFG.WIDTH,
    background = CFG.COL_BG,
    padding    = 11,
    radius     = 12,
    gap        = 0,
    draggable  = true,
    children   = ch,
  }

  UI.sent = {}
  local ok, res, err = pcall(omsi.ui.set, CFG.PANEL_ID, spec)
  if not ok then
    log_err("ui.set failed: " .. tostring(res))
  elseif res == false and not ST.ui_err_logged then
    ST.ui_err_logged = true
    log_err("ui.set refused the panel: " .. tostring(err))
  elseif res ~= false then
    ST.panel_built = true
  end
end

-- open the panel
local function open_panel()
  if not ST.has_ui then return end
  ensure_bridge_started()
  collect_telemetry()
  poll_bridge_state()

  ST.panel_open    = true
  ST.focus_guard_t = 0.20
  render_panel(true)

  if omsi and type(omsi.ui) == "table" and type(omsi.ui.focus) == "function" then
    local ok, focused = pcall(omsi.ui.focus, true)
    if ok and focused ~= false then
      ST.owns_focus = true
    end
  end
end

-- toggle the panel
local function toggle_panel()
  if is_typing() then return end
  if ST.panel_open then
    close_panel(true)
  else
    open_panel()
  end
end

-- ---- ui events ----
local function handle_click(a, b)
  local panel_id, elem_id = a, b
  if type(a) == "table" then
    panel_id = a.panel or a.panel_id or CFG.PANEL_ID
    elem_id  = a.id or a.element or a.elem_id
  elseif a ~= CFG.PANEL_ID and b == CFG.PANEL_ID then
    panel_id, elem_id = b, a
  elseif b == nil and a ~= CFG.PANEL_ID then
    panel_id, elem_id = CFG.PANEL_ID, a
  end
  if panel_id ~= CFG.PANEL_ID or type(elem_id) ~= "string" then return end

  if elem_id == "btn_close" then
    close_panel(true)
    return
  elseif elem_id == "btn_src_radio" then
    act_set_source("radio")
  elseif elem_id == "btn_src_spotify" then
    act_set_source("spotify")
  elseif elem_id == "btn_src_ytm" then
    act_set_source("ytmusic")
  elseif str_sub(elem_id, 1, 6) == "btn_c_" then
    act_country(str_sub(elem_id, 7))
  elseif elem_id == "btn_play" then
    act_toggle_play()
  elseif elem_id == "btn_prev" then
    act_prev()
  elseif elem_id == "btn_next" then
    act_next()
  elseif elem_id == "btn_v_dn" then
    act_volume_delta(-CFG.VOL_STEP)
  elseif elem_id == "btn_v_up" then
    act_volume_delta(CFG.VOL_STEP)
  else
    return
  end
  render_panel(true)
end

-- slider moved
local function handle_change(a, b, c)
  local panel_id, elem_id, val = a, b, c
  if type(a) == "table" then
    panel_id = a.panel or a.panel_id or CFG.PANEL_ID
    elem_id  = a.id or a.element or a.elem_id
    val      = a.value
  elseif a ~= CFG.PANEL_ID and b == CFG.PANEL_ID then
    panel_id, elem_id, val = b, a, c
  elseif c == nil and a ~= CFG.PANEL_ID then
    panel_id, elem_id, val = CFG.PANEL_ID, a, b
  end
  if panel_id ~= CFG.PANEL_ID or elem_id ~= "sld_vol" then return end

  if val == nil and omsi and type(omsi.ui) == "table" and type(omsi.ui.value) == "function" then
    local ok_v, rv = pcall(omsi.ui.value, CFG.PANEL_ID, elem_id)
    if ok_v then val = rv end
  end
  local num = finite(tonumber(val))
  if num == nil then return end

  local pct = math_floor(num / 5.0 + 0.5) * 5
  ST.user_vol = clamp(pct / 100.0, 0.0, 1.0)
  push_udp_telemetry()
  render_panel(false)
end

-- lost focus, close the panel
local function handle_focus(focused)
  if focused == false and ST.panel_open and ST.focus_guard_t <= 0.0 then
    close_panel(false)
  end
end

-- new bus
local function on_vehicle_change()
  close_panel(true)
  collect_telemetry()
  push_udp_telemetry()
end

-- ---- main loop: 20 Hz udp, 4 Hz state.json, 5 Hz panel ----
local function tick_main()
  if ST.focus_guard_t > 0.0 then
    ST.focus_guard_t = math_max(0.0, ST.focus_guard_t - CFG.DT_TELEMETRY)
  end

  collect_telemetry()
  push_udp_telemetry()

  ST.poll_acc = ST.poll_acc + CFG.DT_TELEMETRY
  if ST.poll_acc >= CFG.DT_STATE_POLL then
    ST.poll_acc = 0.0
    poll_bridge_state()
  end

  if (not ST.bridge_alive) and (ST.user_playing or ST.panel_open) then
    ST.bridge_retry_t = ST.bridge_retry_t + CFG.DT_TELEMETRY
    if ST.bridge_retry_t >= CFG.DT_BRIDGE_RETRY then
      ST.bridge_retry_t = 0.0
      ensure_bridge_started()
    end
  else
    ST.bridge_retry_t = 0.0
  end

  if ST.panel_open then
    ST.ui_acc = ST.ui_acc + CFG.DT_TELEMETRY
    if ST.ui_acc >= CFG.DT_UI_REFRESH then
      ST.ui_acc = 0.0
      render_panel(false)
    end
    animate_panel()
  end
end

-- register one hotkey
local function reg_hk(id, key, text, fn)
  HK.add(id, 4, key, text, function()
    if is_typing() then return end
    fn()
    if ST.panel_open then render_panel(true) end
  end)
end

-- register everything
local function init()
  check_permissions()
  load_stations()
  restore_station()
  ensure_bridge_started()

  -- hotkeys
  reg_hk("fm_panel",  CFG.KEY_PANEL,      --[[T]] "Radio panel on / off", toggle_panel)
  reg_hk("fm_play",   CFG.KEY_PLAY_PAUSE, --[[T]] "Play / pause", act_toggle_play)
  reg_hk("fm_source", CFG.KEY_SOURCE,     --[[T]] "Source: Radio → Spotify → YT Music", act_cycle_source)
  reg_hk("fm_prev",   CFG.KEY_PREV,       --[[T]] "Previous station or song", act_prev)
  reg_hk("fm_next",   CFG.KEY_NEXT,       --[[T]] "Next station or song", act_next)
  reg_hk("fm_down",   CFG.KEY_VOL_DOWN,   --[[T]] "Volume down", function() act_volume_delta(-CFG.VOL_STEP) end)
  reg_hk("fm_up",     CFG.KEY_VOL_UP,     --[[T]] "Volume up", function() act_volume_delta(CFG.VOL_STEP) end)
  HK.changed = function() render_panel(true) end
  HK.listen()

  if omsi and type(omsi.on) == "function" then
    pcall(omsi.on, "ui_click", handle_click)
    pcall(omsi.on, "ui_change", handle_change)
    pcall(omsi.on, "ui_focus", handle_focus)
    pcall(omsi.on, "view", function()
      collect_telemetry()
      push_udp_telemetry()
      if ST.panel_open then render_panel(false) end
    end)
    pcall(omsi.on, "vehicle", on_vehicle_change)
    pcall(omsi.on, "message", function(_from, topic, data)
      if topic ~= "aegis_lang" then return end
      if I18N.hear(topic, data) then render_panel(true) end
      if type(omsi.plugin) == "table" and type(omsi.plugin.send) == "function" then
        pcall(omsi.plugin.send, "aegis_settings", "aegis_state", { name = "radio", ok = ST.bridge_alive })
      end
    end)
    pcall(omsi.on, "stop", function()
      close_panel(true)
      shutdown_bridge()
    end)
  end

  if omsi and type(omsi.every) == "function" then
    pcall(omsi.every, CFG.DT_TELEMETRY, tick_main)
  end

  if omsi and type(omsi.log) == "function" then
    pcall(omsi.log, "[aegis_fm] radio, Spotify and YT Music loaded")
  end
end

init()
