-- aegis_cockpit.lua - controls the native cockpit overlay (process, vehicle profile, api probe)
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Rasthoth
-- process: aegis_cockpit.data/aegis_cockpit.exe, source is in openOMSI/aegis_cockpit
-- udp: 127.0.0.1:19870 or the next free port {"v":1,"src":"ctl","seq":n,"t":"hb|pause|resume|shutdown|world|trip"}
-- probe: aegis_cockpit.data/phase1_probe.log, written on change, max 1 Hz per topic
-- map: we send the active map, date, tile size and trip, the exe reads the files itself
-- profile: from profiles.json at once, the exe then rereads the bus files and updates it
-- navigation: aegis_navi.lua tells us when it is on, the exe then draws it instead of the cockpit
-- keys: F10 cockpit on/off, Ctrl+F10 glass, Shift+F10 normal/night/compact, Ctrl+Shift+F10 record udp
-- when the exe is ready the other plugins get a "cockpit" message every second and hide their old ui
-- if the exe dies or freezes they come back by themselves within 3 s
-- never writes anything to the bus

local str_fmt    = string.format
local str_lower  = string.lower
local str_find   = string.find
local math_floor = math.floor
local math_abs   = math.abs
local concat     = table.concat

-- lang:begin (made by tools/build_lang.py, edit lang/strings.txt instead)
local I18N = { cur = "en", list = { "en", "tr", "de", "pl", "cs", "hu", "fr", "ru" }, name = { en = "English", tr = "Türkçe", de = "Deutsch", pl = "Polski", cs = "Čeština", hu = "Magyar", fr = "Français", ru = "Русский" },
  dec = { en = ".", tr = ",", de = ",", pl = ",", cs = ",", hu = ",", fr = ",", ru = "," },
  game = { ENG = "en", TUR = "tr", DEU = "de", GER = "de", POL = "pl", CZE = "cs", CES = "cs", HUN = "hu", FRA = "fr", FRE = "fr", RUS = "ru" },
  t = {
    tr = { ["New version on GitHub: %s"] = "GitHub'da yeni sürüm var: %s", ["Cockpit"] = "Kokpit", ["Glass: clear"] = "Cam: Şeffaf", ["Glass: smoked"] = "Cam: Füme", ["Look: standard"] = "Görünüm: Standart", ["Look: night"] = "Görünüm: Gece", ["Look: compact"] = "Görünüm: Kompakt", ["Style: %s"] = "Stil: %s", ["Warning without cockpit: %s"] = "Kokpit kapalıyken uyarı: %s", ["Warning without cockpit"] = "Kokpit kapalıyken uyarı", ["Data recording started"] = "Veri kaydı başladı", ["Data recording finished"] = "Veri kaydı tamamlandı", ["Dome"] = "Kubbe", ["Crescent"] = "Yarım Ay", ["Arc"] = "Yay", ["Pill"] = "Hap", ["Off"] = "Kapalı", ["Cockpit on / off"] = "Kokpiti aç / kapat", ["Glass: smoked → clear"] = "Cam: Füme → Şeffaf", ["Look: standard → night → compact"] = "Görünüm: Standart → Gece → Kompakt", ["Style: Dome → Crescent"] = "Stil: Kubbe → Yarım Ay", ["Warning without cockpit: arc → pill → off"] = "Kokpit kapalıyken uyarı: Yay → Hap → Kapalı", ["Start / stop data recording"] = "Veri kaydını başlat / bitir" },
    de = { ["New version on GitHub: %s"] = "Neue Version auf GitHub: %s", ["Glass: clear"] = "Glas: klar", ["Glass: smoked"] = "Glas: getönt", ["Look: standard"] = "Ansicht: Standard", ["Look: night"] = "Ansicht: Nacht", ["Look: compact"] = "Ansicht: Kompakt", ["Style: %s"] = "Stil: %s", ["Warning without cockpit: %s"] = "Warnung ohne Cockpit: %s", ["Warning without cockpit"] = "Warnung ohne Cockpit", ["Data recording started"] = "Datenaufzeichnung gestartet", ["Data recording finished"] = "Datenaufzeichnung beendet", ["Dome"] = "Kuppel", ["Crescent"] = "Halbmond", ["Arc"] = "Bogen", ["Pill"] = "Leiste", ["Off"] = "Aus", ["Cockpit on / off"] = "Cockpit ein / aus", ["Glass: smoked → clear"] = "Glas: getönt → klar", ["Look: standard → night → compact"] = "Ansicht: Standard → Nacht → Kompakt", ["Style: Dome → Crescent"] = "Stil: Kuppel → Halbmond", ["Warning without cockpit: arc → pill → off"] = "Warnung ohne Cockpit: Bogen → Leiste → aus", ["Start / stop data recording"] = "Datenaufzeichnung Start / Stopp" },
    pl = { ["New version on GitHub: %s"] = "Nowa wersja na GitHubie: %s", ["Cockpit"] = "Kokpit", ["Glass: clear"] = "Szkło: przezroczyste", ["Glass: smoked"] = "Szkło: przyciemnione", ["Look: standard"] = "Widok: standardowy", ["Look: night"] = "Widok: nocny", ["Look: compact"] = "Widok: kompaktowy", ["Style: %s"] = "Styl: %s", ["Warning without cockpit: %s"] = "Ostrzeżenie bez kokpitu: %s", ["Warning without cockpit"] = "Ostrzeżenie bez kokpitu", ["Data recording started"] = "Zapis danych rozpoczęty", ["Data recording finished"] = "Zapis danych zakończony", ["Dome"] = "Kopuła", ["Crescent"] = "Półksiężyc", ["Arc"] = "Łuk", ["Pill"] = "Pasek", ["Off"] = "Wył.", ["Cockpit on / off"] = "Kokpit wł. / wył.", ["Glass: smoked → clear"] = "Szkło: przyciemnione → przezroczyste", ["Look: standard → night → compact"] = "Widok: standardowy → nocny → kompaktowy", ["Style: Dome → Crescent"] = "Styl: Kopuła → Półksiężyc", ["Warning without cockpit: arc → pill → off"] = "Ostrzeżenie bez kokpitu: łuk → pasek → wył.", ["Start / stop data recording"] = "Zapis danych start / stop" },
    cs = { ["New version on GitHub: %s"] = "Nová verze na GitHubu: %s", ["Cockpit"] = "Kokpit", ["Glass: clear"] = "Sklo: čiré", ["Glass: smoked"] = "Sklo: kouřové", ["Look: standard"] = "Vzhled: standardní", ["Look: night"] = "Vzhled: noční", ["Look: compact"] = "Vzhled: kompaktní", ["Style: %s"] = "Styl: %s", ["Warning without cockpit: %s"] = "Varování bez kokpitu: %s", ["Warning without cockpit"] = "Varování bez kokpitu", ["Data recording started"] = "Záznam dat spuštěn", ["Data recording finished"] = "Záznam dat ukončen", ["Dome"] = "Kopule", ["Crescent"] = "Půlměsíc", ["Arc"] = "Oblouk", ["Pill"] = "Lišta", ["Off"] = "Vypnuto", ["Cockpit on / off"] = "Kokpit zap. / vyp.", ["Glass: smoked → clear"] = "Sklo: kouřové → čiré", ["Look: standard → night → compact"] = "Vzhled: standardní → noční → kompaktní", ["Style: Dome → Crescent"] = "Styl: Kopule → Půlměsíc", ["Warning without cockpit: arc → pill → off"] = "Varování bez kokpitu: oblouk → lišta → vyp.", ["Start / stop data recording"] = "Záznam dat start / stop" },
    hu = { ["New version on GitHub: %s"] = "Új verzió a GitHubon: %s", ["Cockpit"] = "Műszerfal", ["Glass: clear"] = "Üveg: átlátszó", ["Glass: smoked"] = "Üveg: füstös", ["Look: standard"] = "Nézet: normál", ["Look: night"] = "Nézet: éjszakai", ["Look: compact"] = "Nézet: kompakt", ["Style: %s"] = "Stílus: %s", ["Warning without cockpit: %s"] = "Jelzés kokpit nélkül: %s", ["Warning without cockpit"] = "Jelzés kokpit nélkül", ["Data recording started"] = "Adatrögzítés elindult", ["Data recording finished"] = "Adatrögzítés kész", ["Dome"] = "Kupola", ["Crescent"] = "Félhold", ["Arc"] = "Ív", ["Pill"] = "Sáv", ["Off"] = "Ki", ["Cockpit on / off"] = "Műszerfal be / ki", ["Glass: smoked → clear"] = "Üveg: füstös → átlátszó", ["Look: standard → night → compact"] = "Nézet: normál → éjszakai → kompakt", ["Style: Dome → Crescent"] = "Stílus: Kupola → Félhold", ["Warning without cockpit: arc → pill → off"] = "Jelzés kokpit nélkül: ív → sáv → ki", ["Start / stop data recording"] = "Adatrögzítés indítás / leállítás" },
    fr = { ["New version on GitHub: %s"] = "Nouvelle version sur GitHub : %s", ["Glass: clear"] = "Verre : clair", ["Glass: smoked"] = "Verre : fumé", ["Look: standard"] = "Affichage : standard", ["Look: night"] = "Affichage : nuit", ["Look: compact"] = "Affichage : compact", ["Style: %s"] = "Style : %s", ["Warning without cockpit: %s"] = "Alerte sans cockpit : %s", ["Warning without cockpit"] = "Alerte sans cockpit", ["Data recording started"] = "Enregistrement démarré", ["Data recording finished"] = "Enregistrement terminé", ["Dome"] = "Dôme", ["Crescent"] = "Croissant", ["Pill"] = "Bandeau", ["Off"] = "Éteint", ["Cockpit on / off"] = "Cockpit marche / arrêt", ["Glass: smoked → clear"] = "Verre : fumé → clair", ["Look: standard → night → compact"] = "Affichage : standard → nuit → compact", ["Style: Dome → Crescent"] = "Style : Dôme → Croissant", ["Warning without cockpit: arc → pill → off"] = "Alerte sans cockpit : arc → bandeau → coupé", ["Start / stop data recording"] = "Enregistrement marche / arrêt" },
    ru = { ["New version on GitHub: %s"] = "Новая версия на GitHub: %s", ["Cockpit"] = "Кокпит", ["Glass: clear"] = "Стекло: прозрачное", ["Glass: smoked"] = "Стекло: тёмное", ["Look: standard"] = "Вид: стандартный", ["Look: night"] = "Вид: ночной", ["Look: compact"] = "Вид: компактный", ["Style: %s"] = "Стиль: %s", ["Warning without cockpit: %s"] = "Сигнал без кокпита: %s", ["Warning without cockpit"] = "Сигнал без кокпита", ["Data recording started"] = "Запись данных начата", ["Data recording finished"] = "Запись данных завершена", ["Dome"] = "Купол", ["Crescent"] = "Полумесяц", ["Arc"] = "Дуга", ["Pill"] = "Плашка", ["Off"] = "Выкл.", ["Cockpit on / off"] = "Кокпит вкл. / выкл.", ["Glass: smoked → clear"] = "Стекло: тёмное → прозрачное", ["Look: standard → night → compact"] = "Вид: стандартный → ночной → компактный", ["Style: Dome → Crescent"] = "Стиль: Купол → Полумесяц", ["Warning without cockpit: arc → pill → off"] = "Сигнал без кокпита: дуга → плашка → выкл.", ["Start / stop data recording"] = "Запись данных старт / стоп" },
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

local CFG = {
  EXE          = "aegis_cockpit.data/aegis_cockpit.exe",
  PORT         = 19870,
  PROBE        = "phase1_probe.log",
  PROBE_OLD    = "phase1_probe.old.log",
  PROFILES     = "profiles.json",
  PROFILE_TO   = { "motor_hud", "aegis_adas", "aegis_adas1", "aegis_adas2", "aegis_ibis" },
  PROFILE_S    = 5.0,       -- repeat interval, so a reloaded plugin gets it too
  HIDE_TO      = { "motor_hud", "aegis_adas", "aegis_ibis", "aegis_dispatch", "aegis_adas2" },
  WORLD_S      = 5.0,       -- sent on change and also every this many seconds
  MAX_STOPS    = 150,       -- stops that fit in one 8 KB packet
  STATE        = "state.json",
  UPDATE       = "update.json",      -- newer version on github, written by the exe once per start
  PAGE         = "github.com/Rasthoth/openomsi-aegis",
  OTHER_KEYS   = "other_keys.json",  -- shortcuts of other plugins, written by the exe at its start
  STATE_DEAD   = 3,         -- state.json stuck for this many reads = process frozen
  KEY_TOGGLE   = "F10",
  KEY_GLASS    = "Ctrl+F10",
  KEY_LOOK     = "Shift+F10",
  KEY_STYLE    = "Ctrl+Alt+F10",
  STYLES       = { --[[T]] "Dome", --[[T]] "Crescent" },   -- same order as kStyles in the exe
  UI_FILE      = "gorunum.txt",   -- "<glass> <look> <style> <alert>", kept between sessions
  ALERTS       = { --[[T]] "Arc", --[[T]] "Pill", --[[T]] "Off" },   -- warning of the assistants while the cockpit is off
  KEY_ALERT    = "Ctrl+Alt+F8",
  ALERT_Y      = 0.09,            -- its upper edge, part of the screen height
  KEY_REC      = "Ctrl+Shift+F10",
  DT_HB        = 0.2,       -- 5 Hz
  RETRY_S      = 4.0,
  MAX_STARTS   = 5,         -- max failed starts in a row
  ROTATE_BYTES = 256 * 1024,
  MAX_LINES    = 4000,      -- max log lines per session
}

local ST = {
  running = false, ready = false, state_ts = nil, state_old = 0, silent = nil,
  seq = 0, handle = nil, starts = 0, next_try = 0, last_proc = "",
  show = true, glass = false, look = 0, style = 0, alert = 1, rec = false, stopped = false, data_dir = "",
  frames = 0, fps_t = nil, gfps = 0,
  tick = 0, lines = 0, buf = {}, last = {}, errs = 0,
  ab_n = 0, ab_sum = 0,
  veh_file = nil, veh_t = 0, var_names = nil, var_tries = 0, body_moving = false,
  duty_key = nil, nav_t = 0,
  profiles = nil, profile = nil, profile_t = 0, gen = 0, scan_gen = nil,
  world_key = nil, world_t = 0, trip_key = nil, trip_json = nil, trip_t = 0,
}

-- ---- helpers ----
-- safe call of omsi.a.b.c, nil if missing or it fails
local function call(path, ...)
  local f = omsi
  for part in string.gmatch(path, "[^%.]+") do
    if type(f) ~= "table" then return nil end
    f = f[part]
  end
  if type(f) ~= "function" then return nil end
  local r = table.pack(pcall(f, ...))
  if not r[1] then return nil end
  return table.unpack(r, 2, r.n)
end

-- clock in seconds
local function now()
  return call("util.now") or 0
end

-- time text for the log
local function stamp()
  local d = call("util.date")
  if type(d) == "table" and d.hour then
    return str_fmt("%02d:%02d:%02dZ", math_floor(d.hour), math_floor(d.minute or 0), math_floor(d.second or 0))
  end
  return "--:--:--Z"
end

-- number to text or nil
local function n2(v, f)
  if type(v) ~= "number" or v ~= v then return tostring(v) end
  return str_fmt(f or "%.2f", v)
end

-- any value to short text
local function show(v)
  if type(v) == "table" then
    local s = call("json.encode", v)
    return type(s) == "string" and s or "{?}"
  end
  if type(v) == "string" then return '"' .. v .. '"' end
  if type(v) == "number" and v ~= math_floor(v) then return n2(v) end
  return tostring(v)
end

-- json string escape
local function esc(s)
  s = string.gsub(tostring(s), "%c", " ")
  return (string.gsub(string.gsub(s, "\\", "\\\\"), '"', '\\"'))
end

-- add a log line
local function put(tag, text)
  if ST.lines >= CFG.MAX_LINES then return end
  ST.lines = ST.lines + 1
  ST.buf[#ST.buf + 1] = str_fmt("%s [%-6s] %s", stamp(), tag, text)
  if ST.lines == CFG.MAX_LINES then
    ST.buf[#ST.buf + 1] = "--- line limit reached, no more log this session ---"
  end
end

-- write the log lines to disk
local function flush()
  if #ST.buf == 0 then return end
  local text = concat(ST.buf, "\n") .. "\n"
  ST.buf = {}
  call("files.append", CFG.PROBE, text)
end

-- log only when key changed
local function put_changed(tag, key, text)
  if ST.last[tag] == key then return end
  ST.last[tag] = key
  put(tag, text or key)
end

-- ---- process and heartbeat ----
-- send one udp message
local function send(t, extra)
  ST.seq = ST.seq + 1
  call("send", ST.port or CFG.PORT, str_fmt('{"v":1,"src":"ctl","seq":%d,"t":"%s"%s}', ST.seq, t, extra or ""))
end

-- start the exe and restart it if it died
local function proc_poll()
  if ST.stopped then return end
  ST.running = false
  if ST.handle ~= nil then
    local s = call("process.status", ST.handle)
    if type(s) ~= "table" then
      ST.handle = nil
    else
      local k = s.awaiting_permission and "waiting for permission"
        or s.failed and ("failed: " .. tostring(s.error))
        or s.exited and ("exited, code " .. tostring(s.code))
        or s.starting and "starting" or "running"
      if k ~= ST.last_proc then
        ST.last_proc = k
        put("PROC", k .. (s.pid and (" pid=" .. tostring(s.pid)) or ""))
      end
      if s.exited or s.failed then
        call("process.forget", ST.handle)
        ST.handle = nil
        ST.next_try = now() + CFG.RETRY_S
      elseif not (s.starting or s.awaiting_permission) then
        ST.running = true
        ST.up_ticks = (ST.up_ticks or 0) + 1
        if ST.up_ticks >= 30 then ST.starts = 0 end   -- alive for 30 s, reset the counter
      end
      return
    end
  end
  if ST.starts >= CFG.MAX_STARTS or now() < ST.next_try then return end
  ST.starts = ST.starts + 1
  ST.up_ticks = 0
  ST.next_try = now() + CFG.RETRY_S
  local h, why = call("process.start", CFG.EXE, { ST.data_dir, tostring(CFG.PORT) })
  if h ~= nil then
    ST.handle = h
  else
    put("PROC", "did not start: " .. tostring(why))
  end
  if ST.starts == CFG.MAX_STARTS and h == nil then put("PROC", "too many tries, giving up") end
end

-- tell the exe we are alive
local function heartbeat()
  if ST.stopped then return end
  send("hb", str_fmt(',"show":%d,"glass":%d,"look":%d,"style":%d,"alert":%d,"alert_y":%.3f,"rec":%d,"gfps":%.1f,"lang":"%s","veh":"%s"', ST.show and 1 or 0,
    ST.glass and 1 or 0, ST.look, ST.style, ST.alert % 3, CFG.ALERT_Y, ST.rec and 1 or 0, ST.gfps, I18N.cur, esc(ST.veh_name or "")))
end

-- active map, game date, tile size, current bus file
local function send_world()
  if not ST.running then ST.world_key, ST.trip_json = nil, nil return end
  local m, d = call("map.info"), call("world.date")
  local path = type(m) == "table" and (m.path or m.name) or call("info_value", "map")
  local date = type(d) == "table" and tonumber(d.year)
    and math_floor(d.year * 10000 + (tonumber(d.month) or 0) * 100 + (tonumber(d.day) or 0)) or 0
  local body = str_fmt(',"map":"%s","date":%d,"tile":%.9f,"bus":"%s"', esc(path or ""), date,
    type(m) == "table" and tonumber(m.tile_size) or 0, esc(ST.veh_file or ""))
  local t = now()
  if body ~= ST.world_key then
    put("MAP", body)
  elseif t - ST.world_t < CFG.WORLD_S then
    return
  end
  ST.world_key, ST.world_t = body, t
  send("world", body)
end

-- the trip we drive. a program can start one trip out of a tour, then trip 1 of 1 is not the first one in the tour,
-- so the name counts and the number only decides between trips with the same name
local function active_trip(d, trips)
  local name, best = tostring(d.trip_name or ""), nil
  for i = 1, type(trips) == "table" and #trips or 0 do
    local p = trips[i]
    if name == "" or tostring(p.name or "") == name then
      if p.number == d.trip then return p end
      best = best or name ~= "" and p or nil
    end
  end
  return best
end

-- active trip: name, track file, stops
local function send_trip()
  if not ST.running then return end
  local d = call("duty.get")
  local key = type(d) == "table" and concat({ tostring(d.tour), tostring(d.trip), tostring(d.trip_name) }, "|") or "-"
  local t = now()
  if key ~= ST.trip_key or not ST.trip_json then
    ST.trip_key = key
    local name, track, rev, stops = "", "", 0, {}
    if type(d) == "table" then
      name = tostring(d.trip_name or "")
      local tour = call("duty.tour")
      local p = active_trip(d, type(tour) == "table" and tour.trips)
      if p then
        track, rev = tostring(p.track or ""), p.reverse == true and 1 or 0
        if name == "" then name = tostring(p.name or "") end
        for k = 1, math.min(type(p.stops) == "table" and #p.stops or 0, CFG.MAX_STOPS) do
          local s = p.stops[k]
          stops[#stops + 1] = str_fmt("[%d,%.1f,%.1f]", math_floor(tonumber(s.id) or 0), tonumber(s.x) or 0, tonumber(s.y) or 0)
        end
      end
    end
    ST.trip_json = str_fmt(',"name":"%s","track":"%s","rev":%d,"stops":[%s]', esc(name), esc(track), rev, concat(stops, ","))
  elseif t - ST.trip_t < CFG.WORLD_S then
    return
  end
  ST.trip_t = t
  send("trip", ST.trip_json)
end

-- the writer changes this file in memory while we read. the counters at both ends are equal only if the text is whole
local function whole(s)
  local n = type(s) == "string" and s:match('^{"sq":"(%d+)"')
  return s and (not n or s:sub(-20):match('"sq2":"(%d+)"}%s*$') == n) and s or nil
end

-- is the exe up, drawing and hearing us (state.json is written every 0.5 s)
local function check_ready()
  local ready, silent = false, nil
  local text = ST.running and whole(call("files.read", CFG.STATE)) or nil
  local s = type(text) == "string" and call("json.decode", text) or nil
  if type(s) == "table" then
    if s.ts ~= ST.state_ts then
      -- first value can be from an old process, wait until it moves
      ST.state_old = ST.state_ts == nil and CFG.STATE_DEAD or 0
      ST.state_ts = s.ts
    else
      ST.state_old = ST.state_old + 1
    end
    ready = s.alive == true and s.ready == true and ST.state_old < CFG.STATE_DEAD
    -- the exe takes the next free port if ours is taken
    if s.alive == true and ST.state_old == 0 and tonumber(s.port) then ST.port = math_floor(tonumber(s.port)) end
    silent = tonumber(s.radio_silent)
    if silent ~= nil and silent < 0 then silent = nil end
  elseif ST.running and ST.ready then           -- file was being written, wait once
    ST.state_old = ST.state_old + 1
    ready = ST.state_old < CFG.STATE_DEAD
  end
  if not ST.running then ST.state_ts = nil end
  if ready ~= ST.ready then
    ST.ready = ready
    put("UI", ready and "cockpit is ready, old panels hide" or "no cockpit, old panels come back")
  end
  ST.silent = silent
  ST.route = ready and type(s) == "table" and tonumber(s.route) or ready and ST.route or nil
  if ST.running and type(s) == "table" then ST.scan = s.profile end
end

-- one message per start if github has a newer version. nothing is downloaded, the player decides
local function check_update()
  if ST.update_done or not ST.ready then return end
  ST.update_tries = (ST.update_tries or 0) + 1
  if ST.update_tries > 60 then ST.update_done = true return end
  local text = call("files.read", CFG.UPDATE)
  local u = type(text) == "string" and call("json.decode", text) or nil
  if type(u) ~= "table" then return end          -- no answer yet
  ST.update_done = true
  put("UPDATE", str_fmt("have=%s new=%s http=%s", tostring(u.have), tostring(u.new), tostring(u.http)))
  if type(u.new) ~= "string" or u.new == "" then return end
  local what = type(u.text) == "string" and u.text ~= "" and u.text .. " · " or ""
  call("ui.toast", what .. CFG.PAGE, { title = T("New version on GitHub: %s", "AEGIS " .. u.new), seconds = 20 })
end

-- F10 does the same in both cases: cockpit if there is one, else the old ui
local function tell_plugins(stop)
  local hide = not stop and (ST.ready or not ST.show)
  local bare = not stop and not ST.ready and not ST.show and ST.alert < 3    -- the exe cannot draw the warning, the game panel does it
  for i = 1, #CFG.HIDE_TO do
    local to = CFG.HIDE_TO[i]
    call("plugin.send", to, "cockpit", { hide = hide, bare = bare, silent = ST.silent, port = ST.port, route = ST.route })
  end
  call("plugin.send", "aegis_navi", "cockpit", { port = ST.port, ready = ST.ready })
  call("plugin.send", "aegis_road", "cockpit", { port = ST.port })
end

-- ---- shared vehicle profile ----
local function load_profiles()
  ST.gen = now()
  local text = call("files.read", CFG.PROFILES)
  local data = type(text) == "string" and call("json.decode", text) or nil
  ST.profiles = type(data) == "table" and type(data.buses) == "table" and data.buses or nil
  if not ST.profiles then put("PROFIL", "cannot read profiles.json, plugins use their defaults") end
end

-- bus file path to profile key
local function profile_key(file)
  return str_lower((string.gsub(file, "\\", "/")))
end

-- make a profile active
local function use_profile(key, src, gen, from)
  local p = { file = string.gsub(key, "/", "\\"), gen = gen }
  for k, v in pairs(src) do if k ~= "file" and k ~= "gen" then p[k] = v end end
  ST.profile, ST.profile_t = p, 0
  local head = p.parts and p.parts[1]
  put("PROFIL", str_fmt("%s: doors=%s (game door_count=%s) leaf=%s exit->door=%s tank=%s front=%s rear=%s", from,
    p.pairs and #p.pairs or p.door_flags and #p.door_flags or "?", tostring(call("bus.door_count")), tostring(p.door_var or p.door_flags and "PAX flags"),
    p.exits and concat(p.exits, ",") or "?", tostring(p.tank_l), tostring(head and head.front), tostring(head and head.rear)))
end

-- deep compare
local function same(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then return a == b end
  for k, v in pairs(a) do if k ~= "gen" and k ~= "file" and not same(v, b[k]) then return false end end
  for k in pairs(b) do if k ~= "gen" and k ~= "file" and a[k] == nil then return false end end
  return true
end

-- exe has read the bus files, send the new profile if it differs
local function scanned_profile()
  local s = ST.scan
  if type(s) ~= "table" or not ST.veh_file or type(s.file) ~= "string" then return end
  if s.file ~= profile_key(tostring(ST.veh_file)) or s.gen == ST.scan_gen then return end
  ST.scan_gen = s.gen
  if ST.profiles then ST.profiles[s.file] = s end
  if ST.profile and same(ST.profile, s) then return end
  use_profile(s.file, s, now(), "from the bus files")
end

-- pick the profile for this bus
local function select_profile(file)
  local key = profile_key(file)
  local src = ST.profiles and ST.profiles[key]
  ST.profile, ST.profile_t = nil, 0
  ST.scan_gen = nil
  if type(src) ~= "table" then
    put("PROFIL", "new bus, the cockpit reads its files: " .. key)
    return
  end
  use_profile(key, src, ST.gen, "cache")
end

-- send the profile to motor_hud and aegis_adas
local function send_profile()
  local t = now()
  if not ST.profile or t - ST.profile_t < CFG.PROFILE_S then return end
  ST.profile_t = t
  for i = 1, #CFG.PROFILE_TO do call("plugin.send", CFG.PROFILE_TO[i], "veh_profile", ST.profile) end
end

-- ---- probe, 1 Hz, logs what the api really gives ----
local VAR_PATTERNS = {
  "gangwahl", "gangvorwahl", "aktugang", "aktgang",          -- gear selector
  "is_electric", "e_motor", "battery_level", "elfa2_battery", "soc",
  "elec_busbar_main$", "engine_tank_content", "engine_tank_capacity",
}

-- find interesting variable names on this bus
local function scan_vars()
  if ST.var_names or ST.var_tries >= 15 then return end
  ST.var_tries = ST.var_tries + 1
  local all = call("vars")
  if type(all) ~= "table" or #all == 0 then return end
  local gear, door = {}, {}
  for i = 1, #all do
    local name = all[i]
    local low = str_lower(tostring(name))
    if string.match(low, "^door_?%d$") then
      door[#door + 1] = name
    elseif #gear < 16 then
      for p = 1, #VAR_PATTERNS do
        if str_find(low, VAR_PATTERNS[p]) then gear[#gear + 1] = name break end
      end
    end
  end
  table.sort(door)
  ST.var_names = gear
  ST.door_names = door
  put("BUS", str_fmt("vars=%d | doors: %s | gear/EV: %s", #all, concat(door, ","), concat(gear, ",")))
end

-- read them
local function read_vars(names)
  if not names or #names == 0 then return "-" end
  local out = {}
  for i = 1, #names do out[i] = names[i] .. "=" .. n2(call("var", names[i])) end
  return concat(out, " ")
end

-- body frame and position
local function probe_body(why)
  local parts = tonumber(call("bus.trailers")) or 0
  local px, py, pz, ph = call("position")
  for s = 0, math.min(parts, 3) do
    local x, y, z, rx, ry, rz, fx, fy, fz = call("body_frame", s)
    if type(x) == "number" and type(fx) == "number" then
      -- offset in body axes, 0,0 = same origin
      local d = ""
      if s == 0 and type(px) == "number" then
        local dx, dy = px - x, py - y
        d = str_fmt(" | position offset right=%.3f fwd=%.3f up=%.3f heading=%.1f",
          dx * rx + dy * ry, dx * fx + dy * fy, (pz or z) - z, ph or 0)
      elseif s > 0 then
        local x0, y0, _, r0x, r0y, _, f0x, f0y = call("body_frame", 0)
        if type(f0x) == "number" then
          local dx, dy = x - x0, y - y0
          d = str_fmt(" | from the front part right=%.2f fwd=%.2f", dx * r0x + dy * r0y, dx * f0x + dy * f0y)
        end
      end
      put("BODY", str_fmt("%s part=%d origin=%.2f,%.2f,%.2f right=%.3f,%.3f fwd=%.3f,%.3f%s", why, s, x, y, z, rx, ry, fx, fy, d))
    else
      put("BODY", str_fmt("%s part=%d missing", why, s))
    end
  end
end

-- vehicle basics
local function probe_vehicle()
  local file = call("bus.file")
  if not file then
    put_changed("BUS", "none", "no bus (on foot)")
    ST.veh_file, ST.veh_name, ST.profile = nil, "", nil
    return false
  end
  if file ~= ST.veh_file then
    ST.veh_file, ST.veh_t = file, now()
    ST.veh_name = tostring(call("vehicle_name") or file)
    ST.var_names, ST.door_names, ST.var_tries = nil, nil, 0
    ST.body_done, ST.body_moving = false, false
    ST.last = {}
    put("BUS", str_fmt("%s | %s | no=%s | trailers=%s", ST.veh_name, tostring(file),
      tostring(call("bus.number")), tostring(call("bus.trailers"))))
    select_profile(tostring(file))
  end
  scanned_profile()
  send_profile()
  scan_vars()
  return true
end

-- doors
local function probe_doors()
  local list = call("bus.doors")
  local k = {}
  if type(list) == "table" then
    for i = 1, #list do
      local v = tonumber(list[i]) or -1
      k[i] = v <= 0.02 and "0" or v >= 0.98 and "1" or "~"    -- closed / open / moving
    end
  end
  local cnt = tostring(call("bus.door_count"))
  local open = tostring(call("bus.doors_open"))
  local key = cnt .. "|" .. open .. "|" .. concat(k)
  put_changed("DOOR", key, str_fmt("door_count=%s doors_open=%s doors()=[%s]%s | %s",
    cnt, open, concat(k, " "), type(list) == "table" and "" or " (nil)", read_vars(ST.door_names)))
end

-- speed, engine etc
local function probe_state()
  local s = call("bus.state")
  if type(s) ~= "table" then return 0 end
  local spd = tonumber(s.speed) or 0
  local run, rpm, elec = call("bus.engine")
  put_changed("ENGINE", tostring(s.engine) .. "|" .. tostring(s.electrics) .. "|" .. tostring(run) .. "|" .. tostring(elec),
    str_fmt("state.engine=%s state.electrics=%s | engine()=%s,%s,%s | fuel=%s | %s", tostring(s.engine),
      tostring(s.electrics), tostring(run), n2(rpm, "%.0f"), tostring(elec), n2(s.fuel), read_vars(ST.var_names)))
  if math_abs(spd) < 0.5 then
    local g = call("bus.gear")
    local sel = {}
    for i = 1, #(ST.var_names or {}) do
      local name = ST.var_names[i]
      if str_find(str_lower(name), "gang") then sel[#sel + 1] = name .. "=" .. n2(call("var", name)) end
    end
    local txt = concat(sel, " ")
    local key = tostring(g) .. "|" .. tostring(s.gear) .. "|" .. txt
    put_changed("GEAR", key, str_fmt("standing gear()=%s state.gear=%s hand=%s | %s",
      tostring(g), tostring(s.gear), tostring(s.handbrake), txt))
  end
  return spd
end

-- duty and trip
local function probe_duty()
  local d = call("duty.get")
  if type(d) ~= "table" then
    put_changed("TRIP", "none", "duty.get() = nil (no active trip)")
    ST.duty_key = nil
    return
  end
  local key = concat({ tostring(d.line), tostring(d.tour), tostring(d.trip), tostring(d.trip_name) }, "|")
  if key == ST.duty_key then return end
  ST.duty_key = key
  ST.last.TRIP = key
  put("TRIP", str_fmt("line=%s tour=%s trip=%s/%s trip_name=%s terminus=%s", show(d.line), show(d.tour),
    show(d.trip), show(d.trips), show(d.trip_name), show(d.terminus)))
  local t, why = call("duty.tour")
  if type(t) ~= "table" then
    put("TRIP", "duty.tour() = nil: " .. tostring(why))
    return
  end
  local trips = type(t.trips) == "table" and t.trips or {}
  put("TRIP", str_fmt("tour(): line=%s number=%s today=%s time_offset=%s trips=%d", show(t.line), show(t.number),
    show(t.today), show(t.time_offset), #trips))
  local act = active_trip(d, trips)
  for i = 1, math.min(#trips, 24) do
    local p = trips[i]
    put("TRIP", str_fmt("  #%s src=%s name=%s line=%s track=%s reverse=%s profile_index=%s stops=%d%s",
      show(p.number), show(p.source_number), show(p.name), show(p.line), show(p.track), show(p.reverse),
      show(p.profile_index), type(p.stops) == "table" and #p.stops or 0,
      p == act and "  <== active" or ""))
  end
  if #trips > 24 then put("TRIP", str_fmt("  ... %d more trips", #trips - 24)) end
end

-- navigator
local function probe_nav(spd)
  local w, room = call("ui.dock")                -- nil: navigator off or hidden with Shift+N
  local nav  = call("info_value", "next_stop_distance_nav")
  local line = call("info_value", "next_stop_distance")
  local board = w ~= nil
  local key = tostring(board) .. "|" .. type(nav) .. "|" .. type(line)
  local t = now()
  -- on change, and every 10 s while moving
  if key ~= ST.last.NAV or (math_abs(spd) > 3 and t - ST.nav_t >= 10) then
    ST.last.NAV = key
    ST.nav_t = t
    put("NAV", str_fmt("navigator=%s next_stop_distance_nav=%s next_stop_distance=%s speed=%.1f",
      board and str_fmt("ON(%s,%s)", n2(w, "%.0f"), n2(room, "%.0f")) or "OFF",
      n2(nav, "%.1f"), n2(line, "%.1f"), spd))
  end
end

-- log the average fps with the cockpit shown or hidden
local function flush_ab(why)
  if ST.ab_n >= 5 then
    put("FPS", str_fmt("cockpit %s: game avg %.1f FPS (%d s) - %s", ST.show and "SHOWN" or "HIDDEN",
      ST.ab_sum / ST.ab_n, ST.ab_n, why))
  end
  ST.ab_n, ST.ab_sum = 0, 0
end

-- all probes
local function probe()
  if ST.gfps > 0 then
    ST.ab_n, ST.ab_sum = ST.ab_n + 1, ST.ab_sum + ST.gfps
    if ST.ab_n >= 60 then flush_ab("periodic") end
  end
  if probe_vehicle() then
    local spd = probe_state()
    probe_doors()
    if not ST.body_done and now() - ST.veh_t > 3 then
      ST.body_done = true
      probe_body("standing")
    elseif not ST.body_moving and spd > 20 then
      ST.body_moving = true
      probe_body("moving")
    end
    probe_nav(spd)
  end
  probe_duty()
end

-- ---- loop and events ----
-- the game kills a plugin after 10 errors, so every handler is guarded
local function guard(name, fn)
  return function(...)
    local ok, err = pcall(fn, ...)
    if not ok and ST.errs < 10 then
      ST.errs = ST.errs + 1
      put("ERROR", name .. ": " .. tostring(err))
    end
  end
end

local on_tick = guard("tick", function()
  local t = now()
  if ST.fps_t and t - ST.fps_t >= 0.9 then
    ST.gfps = ST.frames / (t - ST.fps_t)
    ST.frames, ST.fps_t = 0, t
  elseif not ST.fps_t then
    ST.frames, ST.fps_t = 0, t
  end
  heartbeat()
  ST.tick = ST.tick + 1
  if ST.tick % 5 == 0 and not ST.stopped then
    proc_poll()
    check_ready()
    check_update()
    tell_plugins()
  end
end)

local on_probe = guard("probe", probe)
local on_world = guard("world", send_world)
local on_trip = guard("trip", send_trip)

-- register everything
local function init()
  ST.data_dir = call("files.dir") or ""
  local list = call("files.list")
  if type(list) == "table" then
    for i = 1, #list do
      if list[i].name == CFG.PROBE and (tonumber(list[i].size) or 0) > CFG.ROTATE_BYTES then
        local old = call("files.read", CFG.PROBE)
        if type(old) == "string" and call("files.write", CFG.PROBE_OLD, old) then call("files.delete", CFG.PROBE) end
      end
    end
  end
  load_profiles()
  local perms = call("plugin.permissions")
  put("START", str_fmt("game=%s | map=%s | permissions=%s", tostring(call("info_value", "version")),
    tostring(call("info_value", "map")), type(perms) == "table" and concat(perms, ",") or "?"))

  call("on", "frame", function() ST.frames = ST.frames + 1 end)
  call("on", "message", guard("message", function(_from, topic, data)
    -- the exe looks for the keys of other plugins, the settings menu wants them
    if topic == "aegis_hotkeys" then
      if ST.other_keys == nil and ST.ready then
        local o = call("json.decode", call("files.read", CFG.OTHER_KEYS) or "")
        if type(o) == "table" and type(o.list) == "table" then ST.other_keys = o.list end
      end
      if ST.other_keys then call("plugin.send", "aegis_settings", "aegis_other_keys", { list = ST.other_keys }) end
    end
    if topic ~= "aegis_lang" then return end
    if I18N.hear(topic, data) then heartbeat() end
    call("plugin.send", "aegis_settings", "aegis_state", { name = "cockpit", ok = ST.ready })
  end))
  call("on", "pause", guard("pause", function()
    send("pause")
    put("GAME", "paused")
    flush()
  end))
  call("on", "resume", guard("resume", function()
    ST.fps_t = nil                       -- dont let the pause break the fps value
    send("resume")
    put("GAME", "resumed")
  end))
  call("on", "stop", guard("stop", function()
    flush_ab("exit")
    send("shutdown")
    ST.stopped = true
    tell_plugins(true)
    put("GAME", "plugin stopped")
    flush()
  end))
  HK.add("cockpit_show", 1, CFG.KEY_TOGGLE, --[[T]] "Cockpit on / off", guard("toggle", function()
    if call("ui.typing") == true then return end
    flush_ab("F10")
    ST.show = not ST.show
    put("FPS", "cockpit now " .. (ST.show and "SHOWN" or "HIDDEN"))
    heartbeat()
    tell_plugins()
  end))

  local ui = call("files.read", CFG.UI_FILE)
  local g, k, m, w = string.match(type(ui) == "string" and ui or "", "^(%d) (%d) ?(%d?) ?(%d?)")
  ST.glass, ST.look = g == "1", math.min(tonumber(k) or 0, 2)
  ST.style = math.min(tonumber(m) or 0, #CFG.STYLES - 1)
  ST.alert = math.max(1, math.min(tonumber(w) or 1, 3))
  -- look/glass/style changed, save and show it
  local function look_changed(text)
    call("files.write", CFG.UI_FILE, str_fmt("%d %d %d %d", ST.glass and 1 or 0, ST.look, ST.style, ST.alert))
    if text then call("ui.toast", text, { title = T("Cockpit"), seconds = 1.5 }) end
    heartbeat()
  end
  HK.add("cockpit_glass", 1, CFG.KEY_GLASS, --[[T]] "Glass: smoked → clear", guard("glass", function()
    if call("ui.typing") == true then return end
    ST.glass = not ST.glass
    look_changed(ST.glass and T("Glass: clear") or T("Glass: smoked"))
  end))
  HK.add("cockpit_look", 1, CFG.KEY_LOOK, --[[T]] "Look: standard → night → compact", guard("look", function()
    if call("ui.typing") == true then return end
    ST.look = (ST.look + 1) % 3
    look_changed(ST.look == 0 and T("Look: standard") or ST.look == 1 and T("Look: night") or T("Look: compact"))
  end))
  HK.add("cockpit_style", 1, CFG.KEY_STYLE, --[[T]] "Style: Dome → Crescent", guard("style", function()
    if call("ui.typing") == true then return end
    ST.style = (ST.style + 1) % #CFG.STYLES
    look_changed(T("Style: %s", T(CFG.STYLES[ST.style + 1])))
  end))
  HK.add("cockpit_alert", 2, CFG.KEY_ALERT, --[[T]] "Warning without cockpit: arc → pill → off", guard("alert", function()
    if call("ui.typing") == true then return end
    ST.alert = ST.alert % 3 + 1
    look_changed(T("Warning without cockpit: %s", T(CFG.ALERTS[ST.alert])))
    tell_plugins()
  end))
  -- the row in the settings menu
  local function switches(to)
    local n = {}
    for i, a in ipairs(CFG.ALERTS) do n[i] = T(a) end
    call("plugin.send", to, "aegis_switches", { list = { { id = "alert", text = T("Warning without cockpit"), names = n, v = ST.alert } } })
  end
  call("on", "message", guard("switch", function(from, topic, data)
    if type(data) ~= "table" then return end
    if topic == "aegis_navi" and from == "aegis_navi" then
      local on = data.on == true
      if on and ST.navi == false and not ST.show then
        ST.show = true                    -- switched on while F10 hides everything
        heartbeat()
      end
      local new = on ~= ST.navi
      ST.navi, ST.navi_t = on, now()
      if new then tell_plugins() end
      return
    end
    if topic == "aegis_switch" and data.id == "alert" and CFG.ALERTS[data.v] then
      ST.alert = data.v
      look_changed()
      tell_plugins()
    elseif topic ~= "aegis_hotkeys" then return end
    switches(from)
  end))
  HK.add("cockpit_record", 1, CFG.KEY_REC, --[[T]] "Start / stop data recording", guard("rec", function()
    if call("ui.typing") == true then return end
    ST.rec = not ST.rec
    put("REC", ST.rec and "started" or "stopped")
    call("ui.toast", ST.rec and T("Data recording started") or T("Data recording finished"), { title = T("Cockpit"), seconds = 2 })
    heartbeat()
  end))

  HK.listen()

  proc_poll()
  call("every", CFG.DT_HB, on_tick)
  call("every", 1.0, function()
    on_probe()
    on_world()
    on_trip()
  end)
  call("every", 10.0, flush)            -- not every second, a slow disk stops the game
  call("log", "[aegis_cockpit] cockpit loaded")
  flush()
end

init()
