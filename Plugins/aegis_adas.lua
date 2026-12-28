-- aegis_adas.lua - driver assist: collision warning + auto brake, blind spot, lane keeping, green light advice, ar guide lines, wheel slip and comfort
-- SPDX-License-Identifier: GPL-3.0-or-later
-- keys: F8 on/off, Alt+F8 full/warn only/off, Shift+F8 all/people/vehicles, Ctrl+F8 distance far/normal/near/last moment
-- permissions: ui, vehicle_write, audio, storage

local math_abs   = math.abs
local math_atan  = math.atan
local math_atan2 = math.atan2 or math.atan
local math_cos   = math.cos
local math_floor = math.floor
local math_huge  = math.huge
local math_max   = math.max
local math_min   = math.min
local math_pi    = math.pi
local math_sin   = math.sin
local math_sqrt  = math.sqrt
local math_tan   = math.tan
local str_fmt    = string.format

local DEG2RAD    = math_pi / 180.0
local RAD2DEG    = 180.0 / math_pi
local KMH_TO_MS  = 1.0 / 3.6
local MS_TO_KMH  = 3.6
local TWO_PI     = math_pi * 2.0
local G_ACCEL    = 9.80665
-- rpm * radius(m) -> km/h
local RPM_R_TO_KMH = (TWO_PI / 60.0) * 3.6

-- lang:begin (made by tools/build_lang.py, edit lang/strings.txt instead)
local I18N = { cur = "en", list = { "en", "tr", "de", "pl", "cs", "hu", "fr", "ru" }, name = { en = "English", tr = "Türkçe", de = "Deutsch", pl = "Polski", cs = "Čeština", hu = "Magyar", fr = "Français", ru = "Русский" },
  dec = { en = ".", tr = ",", de = ",", pl = ",", cs = ",", hu = ",", fr = ",", ru = "," },
  game = { ENG = "en", TUR = "tr", DEU = "de", GER = "de", POL = "pl", CZE = "cs", CES = "cs", HUN = "hu", FRA = "fr", FRE = "fr", RUS = "ru" },
  t = {
    tr = { ["LEFT"] = "SOL", ["LANE"] = "ŞERİT", ["RIGHT"] = "SAĞ", ["FULL"] = "TAM", ["WARN"] = "UYARI", ["ALL"] = "HEPSİ", ["PED"] = "YAYA", ["VEH"] = "ARAÇ", ["FAR"] = "UZAK", ["AEB STOP"] = "AEB DUR", ["AEB BRAKE"] = "AEB FREN", ["PEDESTRIAN!"] = "YAYA!", ["DANGER!"] = "ACİL!", ["COAST"] = "SÜZÜL", ["BRAKE"] = "FREN", ["TURN"] = "VİRAJ", ["JOLT"] = "SARS", ["Off"] = "Kapalı", ["Driver assistants"] = "Sürüş asistanları", ["Emergency brake on"] = "Acil fren açık", ["Warning only"] = "Yalnızca uyarı", ["Emergency brake off"] = "Acil fren kapalı", ["On · %s"] = "Açık · %s", ["On · warns and brakes"] = "Açık · uyarır ve fren yapar", ["Warning only · does not brake"] = "Yalnızca uyarı · fren yapmaz", ["Off · lane and blind spot warnings stay on"] = "Kapalı · şerit ve kör nokta uyarıları sürer", ["Emergency brake"] = "Acil fren", ["Vehicles and pedestrians"] = "Araçlar ve yayalar", ["Pedestrians only"] = "Yalnızca yayalar", ["Vehicles only"] = "Yalnızca araçlar", ["Emergency brake target"] = "Acil fren hedefi", ["%s · vehicle %d m, pedestrian %d m"] = "%s · araç %d m, yaya %d m", ["Warning distance"] = "Uyarı mesafesi", ["Far"] = "Uzak", ["Near"] = "Yakın", ["NEAR"] = "YAKIN", ["Last moment"] = "Son an", ["LAST"] = "SON", ["All assistants on / off"] = "Bütün asistanları aç / kapat", ["Emergency brake: on → warning only → off"] = "Acil fren: Açık → Yalnızca uyarı → Kapalı", ["Emergency brake target: all → pedestrians → vehicles"] = "Acil fren hedefi: Hepsi → Yaya → Araç", ["Warning distance: far → normal → near → last moment"] = "Uyarı mesafesi: Uzak → Normal → Yakın → Son an" },
    de = { ["LEFT"] = "LINKS", ["LANE"] = "SPUR", ["RIGHT"] = "RECHTS", ["FULL"] = "VOLL", ["WARN"] = "WARNEN", ["OFF"] = "AUS", ["ALL"] = "ALLE", ["PED"] = "FUSSG.", ["VEH"] = "FAHRZ.", ["FAR"] = "WEIT", ["AEB STOP"] = "AEB HALT", ["AEB BRAKE"] = "AEB BREMST", ["PEDESTRIAN!"] = "FUSSGÄNGER!", ["DANGER!"] = "GEFAHR!", ["COAST"] = "ROLLEN", ["BRAKE"] = "BREMSE", ["TURN"] = "KURVE", ["JOLT"] = "RUCK", ["Off"] = "Aus", ["Driver assistants"] = "Fahrassistenten", ["Emergency brake on"] = "Notbremse an", ["Warning only"] = "Nur Warnung", ["Emergency brake off"] = "Notbremse aus", ["On · %s"] = "An · %s", ["On · warns and brakes"] = "An · warnt und bremst", ["Warning only · does not brake"] = "Nur Warnung · bremst nicht", ["Off · lane and blind spot warnings stay on"] = "Aus · Spur- und Totwinkelwarnung bleiben an", ["Emergency brake"] = "Notbremse", ["Vehicles and pedestrians"] = "Fahrzeuge und Fußgänger", ["Pedestrians only"] = "Nur Fußgänger", ["Vehicles only"] = "Nur Fahrzeuge", ["Emergency brake target"] = "Ziel der Notbremse", ["%s · vehicle %d m, pedestrian %d m"] = "%s · Fahrzeug %d m, Fußgänger %d m", ["Warning distance"] = "Warnabstand", ["Far"] = "Weit", ["Near"] = "Nah", ["NEAR"] = "NAH", ["Last moment"] = "Letzter Moment", ["LAST"] = "SPÄT", ["All assistants on / off"] = "Alle Assistenten ein / aus", ["Emergency brake: on → warning only → off"] = "Notbremse: an → nur Warnung → aus", ["Emergency brake target: all → pedestrians → vehicles"] = "Ziel: alle → Fußgänger → Fahrzeuge", ["Warning distance: far → normal → near → last moment"] = "Warnabstand: weit → normal → nah → letzter Moment" },
    pl = { ["LEFT"] = "LEWO", ["LANE"] = "PAS", ["RIGHT"] = "PRAWO", ["FULL"] = "PEŁNE", ["WARN"] = "ALARM", ["OFF"] = "WYŁ", ["ALL"] = "WSZYST.", ["PED"] = "PIESI", ["VEH"] = "POJAZDY", ["FAR"] = "DALEKO", ["AEB BRAKE"] = "AEB HAMUJE", ["PEDESTRIAN!"] = "PIESZY!", ["DANGER!"] = "UWAGA!", ["COAST"] = "TOCZ SIĘ", ["BRAKE"] = "HAMUL.", ["TURN"] = "ZAKRĘT", ["JOLT"] = "SZARPN.", ["Off"] = "Wył.", ["Driver assistants"] = "Asystenci jazdy", ["Emergency brake on"] = "Hamulec awaryjny wł.", ["Warning only"] = "Tylko ostrzeżenie", ["Emergency brake off"] = "Hamulec awaryjny wył.", ["On · %s"] = "Wł. · %s", ["On · warns and brakes"] = "Wł. · ostrzega i hamuje", ["Warning only · does not brake"] = "Tylko ostrzega · nie hamuje", ["Off · lane and blind spot warnings stay on"] = "Wył. · pas ruchu i martwe pole działają dalej", ["Emergency brake"] = "Hamulec awaryjny", ["Vehicles and pedestrians"] = "Pojazdy i piesi", ["Pedestrians only"] = "Tylko piesi", ["Vehicles only"] = "Tylko pojazdy", ["Emergency brake target"] = "Cel hamulca awaryjnego", ["%s · vehicle %d m, pedestrian %d m"] = "%s · pojazd %d m, pieszy %d m", ["Warning distance"] = "Odległość ostrzegania", ["Far"] = "Daleko", ["Normal"] = "Średnio", ["Near"] = "Blisko", ["NEAR"] = "BLISKO", ["Last moment"] = "W ostatniej chwili", ["LAST"] = "PÓŹNO", ["All assistants on / off"] = "Wszyscy asystenci wł. / wył.", ["Emergency brake: on → warning only → off"] = "Hamulec awaryjny: wł. → ostrzeżenie → wył.", ["Emergency brake target: all → pedestrians → vehicles"] = "Cel hamulca: wszyscy → piesi → pojazdy", ["Warning distance: far → normal → near → last moment"] = "Odległość: daleko → normalnie → blisko → ostatnia chwila" },
    cs = { ["LEFT"] = "VLEVO", ["LANE"] = "PRUH", ["RIGHT"] = "VPRAVO", ["FULL"] = "PLNĚ", ["WARN"] = "VAROVAT", ["OFF"] = "VYP", ["ALL"] = "VŠE", ["PED"] = "CHODCI", ["VEH"] = "VOZIDLA", ["FAR"] = "DALEKO", ["AEB BRAKE"] = "AEB BRZDÍ", ["PEDESTRIAN!"] = "CHODEC!", ["DANGER!"] = "POZOR!", ["COAST"] = "DOJÍŽDĚT", ["BRAKE"] = "BRZDA", ["TURN"] = "ZATÁČKA", ["JOLT"] = "TRHNUTÍ", ["Off"] = "Vypnuto", ["Driver assistants"] = "Asistenti řízení", ["Emergency brake on"] = "Nouzová brzda zap.", ["Warning only"] = "Jen varování", ["Emergency brake off"] = "Nouzová brzda vyp.", ["On · %s"] = "Zapnuto · %s", ["On · warns and brakes"] = "Zapnuto · varuje a brzdí", ["Warning only · does not brake"] = "Jen varuje · nebrzdí", ["Off · lane and blind spot warnings stay on"] = "Vypnuto · pruhy a mrtvý úhel dál varují", ["Emergency brake"] = "Nouzová brzda", ["Vehicles and pedestrians"] = "Vozidla a chodci", ["Pedestrians only"] = "Jen chodci", ["Vehicles only"] = "Jen vozidla", ["Emergency brake target"] = "Cíl nouzové brzdy", ["%s · vehicle %d m, pedestrian %d m"] = "%s · vozidlo %d m, chodec %d m", ["Warning distance"] = "Vzdálenost varování", ["Far"] = "Daleko", ["Normal"] = "Normálně", ["Near"] = "Blízko", ["NEAR"] = "BLÍZKO", ["Last moment"] = "Poslední chvíle", ["LAST"] = "POZDĚ", ["All assistants on / off"] = "Všichni asistenti zap. / vyp.", ["Emergency brake: on → warning only → off"] = "Nouzová brzda: zap. → jen varování → vyp.", ["Emergency brake target: all → pedestrians → vehicles"] = "Cíl brzdy: vše → chodci → vozidla", ["Warning distance: far → normal → near → last moment"] = "Vzdálenost: daleko → normálně → blízko → poslední chvíle" },
    hu = { ["LEFT"] = "BAL", ["LANE"] = "SÁV", ["RIGHT"] = "JOBB", ["FULL"] = "TELJES", ["WARN"] = "JELZÉS", ["OFF"] = "KI", ["ALL"] = "MIND", ["PED"] = "GYALOG", ["VEH"] = "JÁRMŰ", ["FAR"] = "TÁVOLI", ["AEB STOP"] = "AEB ÁLLJ", ["AEB BRAKE"] = "AEB FÉKEZ", ["PEDESTRIAN!"] = "GYALOGOS!", ["DANGER!"] = "VESZÉLY!", ["COAST"] = "GURULJ", ["BRAKE"] = "FÉK", ["TURN"] = "KANYAR", ["JOLT"] = "RÁNTÁS", ["Off"] = "Ki", ["Driver assistants"] = "Vezetéstámogatók", ["Emergency brake on"] = "Vészfék be", ["Warning only"] = "Csak figyelmeztet", ["Emergency brake off"] = "Vészfék ki", ["On · %s"] = "Be · %s", ["On · warns and brakes"] = "Be · figyelmeztet és fékez", ["Warning only · does not brake"] = "Csak figyelmeztet · nem fékez", ["Off · lane and blind spot warnings stay on"] = "Ki · a sáv- és holttérjelzés marad", ["Emergency brake"] = "Vészfék", ["Vehicles and pedestrians"] = "Járművek és gyalogosok", ["Pedestrians only"] = "Csak gyalogosok", ["Vehicles only"] = "Csak járművek", ["Emergency brake target"] = "Vészfék célja", ["%s · vehicle %d m, pedestrian %d m"] = "%s · jármű %d m, gyalogos %d m", ["Warning distance"] = "Jelzési távolság", ["Far"] = "Távoli", ["Normal"] = "Normál", ["Near"] = "Közeli", ["NEAR"] = "KÖZELI", ["Last moment"] = "Utolsó pillanat", ["LAST"] = "KÉSŐI", ["All assistants on / off"] = "Minden segéd be / ki", ["Emergency brake: on → warning only → off"] = "Vészfék: be → csak jelzés → ki", ["Emergency brake target: all → pedestrians → vehicles"] = "Vészfék célja: mind → gyalogos → jármű", ["Warning distance: far → normal → near → last moment"] = "Távolság: távoli → normál → közeli → utolsó pillanat" },
    fr = { ["LEFT"] = "GAUCHE", ["LANE"] = "VOIE", ["RIGHT"] = "DROITE", ["FULL"] = "COMPLET", ["WARN"] = "ALERTE", ["ALL"] = "TOUS", ["PED"] = "PIÉTON", ["VEH"] = "VÉHIC.", ["FAR"] = "LOIN", ["AEB BRAKE"] = "AEB FREIN", ["PEDESTRIAN!"] = "PIÉTON !", ["DANGER!"] = "DANGER !", ["COAST"] = "ROUE LIBRE", ["BRAKE"] = "FREIN", ["TURN"] = "VIRAGE", ["JOLT"] = "À-COUP", ["Off"] = "Éteint", ["Driver assistants"] = "Aides à la conduite", ["Emergency brake on"] = "Freinage d'urgence actif", ["Warning only"] = "Alerte seule", ["Emergency brake off"] = "Freinage d'urgence coupé", ["On · %s"] = "Allumé · %s", ["On · warns and brakes"] = "Actif · alerte et freine", ["Warning only · does not brake"] = "Alerte seule · ne freine pas", ["Off · lane and blind spot warnings stay on"] = "Coupé · voie et angle mort restent actifs", ["Emergency brake"] = "Freinage d'urgence", ["Vehicles and pedestrians"] = "Véhicules et piétons", ["Pedestrians only"] = "Piétons seulement", ["Vehicles only"] = "Véhicules seulement", ["Emergency brake target"] = "Cible du freinage", ["%s · vehicle %d m, pedestrian %d m"] = "%s · véhicule %d m, piéton %d m", ["Warning distance"] = "Distance d'alerte", ["Far"] = "Loin", ["Near"] = "Proche", ["NEAR"] = "PROCHE", ["Last moment"] = "Dernier moment", ["LAST"] = "TARD", ["All assistants on / off"] = "Toutes les aides marche / arrêt", ["Emergency brake: on → warning only → off"] = "Freinage : actif → alerte seule → coupé", ["Emergency brake target: all → pedestrians → vehicles"] = "Cible : tous → piétons → véhicules", ["Warning distance: far → normal → near → last moment"] = "Distance : loin → normal → proche → dernier moment" },
    ru = { ["LEFT"] = "ЛЕВО", ["LANE"] = "ПОЛОСА", ["RIGHT"] = "ПРАВО", ["FULL"] = "ПОЛН", ["WARN"] = "СИГНАЛ", ["OFF"] = "ВЫКЛ", ["ALL"] = "ВСЕ", ["PED"] = "ПЕШЕХ", ["VEH"] = "АВТО", ["FAR"] = "ДАЛЕКО", ["AEB STOP"] = "AEB СТОП", ["AEB BRAKE"] = "AEB ТОРМОЗ", ["PEDESTRIAN!"] = "ПЕШЕХОД!", ["DANGER!"] = "ОПАСНО!", ["COAST"] = "НАКАТ", ["BRAKE"] = "ТОРМОЗ", ["TURN"] = "ПОВОРОТ", ["JOLT"] = "РЫВОК", ["Off"] = "Выкл.", ["Driver assistants"] = "Помощники водителя", ["Emergency brake on"] = "Экстр. тормоз вкл.", ["Warning only"] = "Только сигнал", ["Emergency brake off"] = "Экстр. тормоз выкл.", ["On · %s"] = "Вкл. · %s", ["On · warns and brakes"] = "Вкл. · сигнал и торможение", ["Warning only · does not brake"] = "Только сигнал · без торможения", ["Off · lane and blind spot warnings stay on"] = "Выкл. · полоса и слепые зоны работают", ["Emergency brake"] = "Экстренный тормоз", ["Vehicles and pedestrians"] = "Машины и пешеходы", ["Pedestrians only"] = "Только пешеходы", ["Vehicles only"] = "Только машины", ["Emergency brake target"] = "Цель экстр. тормоза", ["%s · vehicle %d m, pedestrian %d m"] = "%s · машина %d m, пешеход %d m", ["Warning distance"] = "Дистанция сигнала", ["Far"] = "Далеко", ["Normal"] = "Обычно", ["NORM"] = "НОРМ", ["Near"] = "Близко", ["NEAR"] = "БЛИЗКО", ["Last moment"] = "В последний момент", ["LAST"] = "ПОЗДНО", ["All assistants on / off"] = "Все помощники вкл. / выкл.", ["Emergency brake: on → warning only → off"] = "Экстр. тормоз: вкл. → только сигнал → выкл.", ["Emergency brake target: all → pedestrians → vehicles"] = "Цель тормоза: все → пешеходы → машины", ["Warning distance: far → normal → near → last moment"] = "Дистанция: далеко → обычно → близко → последний момент" },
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
-- new action: id for the settings file, group (1 cockpit, 2 assistants, 3 climate, 4 music), default key, text, function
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

-- ---- part 0: config and permissions ----
local REQUIRED_PERMISSIONS = { "ui", "vehicle_write", "audio", "storage" }

local CFG = {
  -- true = write [AEGIS-TEST] lines to game.log on every state change
  TEST_TRACE        = false,

  -- module switches
  ENABLE_FCW        = true,  -- 1. forward collision warning
  ENABLE_AEB        = true,  -- 1. emergency brake (Alt+F8 changes it live)
  ENABLE_SIDEGUARD  = true,  -- 2. blind spot radar: ai, people, bus tail swing
  ENABLE_LDW        = true,  -- 3. lane departure warning
  ENABLE_GLOSA      = true,  -- 4. green light advice
  ENABLE_AR_GUIDE   = true,  -- 5. 3d guide lines for turning and tail swing
  ENABLE_ASR_G      = true,  -- 6. wheel slip and comfort

  -- panel and keys
  PANEL_ID          = "aegis_adas",
  PREFS_FILE        = "aegis_adas_prefs.json",
  HUD_TOP_Y         = 54,         -- right under the bbs bar
  HUD_WIDTH         = 690,
  KEY_TOGGLE        = "F8",       -- everything on/off
  KEY_AEB_MODE      = "Alt+F8",   -- mode: full -> warn only -> off
  KEY_AEB_TARGET    = "Shift+F8", -- target: all -> people only -> vehicles only
  KEY_AEB_DIST      = "Ctrl+F8",  -- distance: far -> normal -> near -> last moment

  -- 4 distance profiles, similar idea to Mercedes ABA / MAN EBA
  -- stage 3 always has a wide exit margin and a min hold time so the brake does not pump
  DIST_PROFILES = {
    {
      name = --[[T]] "Far", short = --[[T]] "FAR", scale = 1.00,
      ttc_fcw = 2.40, ttc_soft = 1.60, ttc_soft_exit = 2.05,
      ttc_crit = 1.05, ttc_crit_exit = 1.65,
      dstop_scale = 1.00, s3_dstop_mult = 1.40, s3_min_hold = 0.45,
      veh_range = 80.0, ped_range = 30.0, low_s3_dist = 3.0,
    },
    {
      name = --[[T]] "Normal", short = --[[T]] "NORM", scale = 0.80,
      ttc_fcw = 1.92, ttc_soft = 1.28, ttc_soft_exit = 1.68,
      ttc_crit = 0.86, ttc_crit_exit = 1.45,
      dstop_scale = 0.82, s3_dstop_mult = 1.38, s3_min_hold = 0.45,
      veh_range = 64.0, ped_range = 24.0, low_s3_dist = 2.6,
    },
    {
      name = --[[T]] "Near", short = --[[T]] "NEAR", scale = 0.62,
      ttc_fcw = 1.50, ttc_soft = 1.00, ttc_soft_exit = 1.38,
      ttc_crit = 0.70, ttc_crit_exit = 1.28,
      dstop_scale = 0.66, s3_dstop_mult = 1.36, s3_min_hold = 0.45,
      veh_range = 50.0, ped_range = 19.0, low_s3_dist = 2.2,
    },
    {
      name = --[[T]] "Last moment", short = --[[T]] "LAST", scale = 0.48,
      ttc_fcw = 1.15, ttc_soft = 0.78, ttc_soft_exit = 1.15,
      ttc_crit = 0.55, ttc_crit_exit = 1.15,
      dstop_scale = 0.52, s3_dstop_mult = 1.35, s3_min_hold = 0.45,
      veh_range = 38.0, ped_range = 15.0, low_s3_dist = 1.9,
    },
  },

  -- timer intervals, s
  DT_FAST           = 0.066,    -- 15 Hz brake, blind spot, lane
  DT_S3_REFRESH     = 0.02,     -- 50 Hz, only refreshes the brake while stage 3 is active
  DT_AR             = 0.10,     -- 10 Hz guide lines
  DT_SLOW           = 0.20,     -- 5 Hz green light, slip, comfort and ui

  -- default bus size in m, used if there is no vehicle profile
  BUS_WIDTH         = 2.55,     -- width
  SOLO_LENGTH       = 12.0,     -- length without trailer
  ARTIC_FRONT_LEN   = 11.5,     -- front part of an articulated bus
  ARTIC_TRAIL_LEN   = 6.5,      -- each rear part
  WHEELBASE_SOLO    = 5.85,     -- wheelbase, solo
  WHEELBASE_ARTIC   = 5.65,     -- wheelbase, articulated front part
  FRONT_OVERHANG    = 2.65,     -- front axle to front bumper

  -- 1. collision warning and brake limits (stop distance + time to collision)
  CORRIDOR_WIDTH    = 2.65,     -- width of the driving corridor, m
  AEB_VEH_RANGE     = 80.0,     -- vehicle range, m
  AEB_PED_RANGE     = 30.0,     -- people range, m
  TTC_FCW           = 2.40,     -- warning: picture + sound
  TTC_AEB_SOFT      = 1.60,     -- stage 2: slow down with set_cruise(5)
  TTC_AEB_SOFT_EXIT = 2.05,     -- stage 2 ends above this, stops flip-flopping
  TTC_AEB_CRIT      = 1.05,     -- stage 3: emergency brake + alarm
  TTC_AEB_CRIT_EXIT = 1.65,     -- stage 3 ends above this
  AEB_S3_MIN_HOLD_S = 0.45,     -- stage 3 holds at least this long, s
  AEB_S3_DSTOP_MULT = 1.40,     -- stage 3 distance exit factor
  AEB_S3_CLOSE_VC   = 0.35,     -- closing speed to keep stage 3 when closer than 3.5 m, m/s
  AEB_DECEL_SOFT    = 3.2,      -- assumed braking in stage 2, m/s2
  AEB_LATENCY_SOFT  = 0.30,     -- reaction time stage 2, s
  AEB_MARGIN_SOFT   = 1.8,      -- extra room stage 2, m
  AEB_DECEL_CRIT    = 4.3,      -- assumed braking in stage 3, m/s2
  AEB_LATENCY_CRIT  = 0.25,     -- air brake fill time, s
  AEB_MARGIN_CRIT   = 1.5,      -- extra room stage 3, m
  AEB_ALARM_MIN_KMH = 5.0,      -- no new false alarms while parking
  AEB_MIN_SPEED     = 15.0,     -- stage 2 works from this speed
  AEB_LOW_S3_MIN_KMH = 8.0,     -- direct stage 3 from this speed, fully off below
  AEB_LOW_S3_DIST_M = 3.0,      -- direct stage 3 only when this close, m
  AEB_RELEASE_KMH   = 6.0,      -- cruise is released below this
  AEB_FULL_STOP_KMH = 0.8,      -- this slow counts as stopped
  AEB_STANDSTILL_S  = 1.5,      -- hold the brake after the stop so the bus does not creep, s
  AEB_CLOSE_HOLD_M  = 3.5,      -- something this close: brake to a full stop, m
  AEB_CLEAR_HOLD_S  = 0.45,     -- target lost right at the bumper: keep braking this long
  AEB_S2_CLEAR_HOLD_S = 0.25,   -- target lost for 1-2 frames in stage 2: hold this long
  AEB_MAX_S3_SEC    = 10.0,     -- stage 3 safety timeout, s
  AEB_CUT_THROTTLE  = true,     -- cut the throttle in stage 3 even if W is held
  AEB_DRIVER_BRAKE  = 0.65,     -- driver brakes harder than this: cancel stage 2
  AEB_MIN_GAP_M     = 0.05,     -- ignore things already behind the bumper
  AEB_EVADE_STEER   = 0.65,     -- hard steering at speed cancels the brake
  AEB_EVADE_DEG     = 26.0,     -- wheel angle that cancels it at speed, deg
  AEB_EVADE_HIGH_KMH = 28.0,    -- below this speed it is a normal turn, not an evasion
  AEB_EVADE_LOW_DEG = 38.0,     -- angle needed in slow turns
  AEB_EVADE_DELTA_DEG = 14.0,   -- sudden extra steering while braking, deg
  AEB_EVADE_RATE_DPS = 55.0,    -- sudden steering speed, deg/s
  AEB_CRUISE_KMH    = 5.0,      -- lowest cruise speed the game accepts
  PED_WAITING_LAT_M = 1.28,     -- waiting people only count when inside the bus width
  PED_STATIC_LAT_PAD = 0.55,    -- extra side room for walking/standing people
  PED_CROSS_PRE_LAT = 2.80,     -- how far to the side we look for crossing people
  PED_LOW_SPD_KMH   = 12.0,     -- below this speed people need 2 frames to confirm
  PED_EMA_TAU       = 0.25,     -- smoothing time of the walking speed
  AI_TRAIL_HALF_W   = 1.275,    -- half width of an ai bus rear part
  AI_TRAIL_HALF_L   = 3.25,     -- half length of an ai bus rear part
  ELEV_TOL_VEH      = 4.0,      -- height difference to ignore vehicles on bridges
  ELEV_TOL_PED      = 3.5,      -- same for people

  -- 2. blind spot limits
  BS_MAX_SPEED      = 40.0,     -- only below this speed
  BS_AUDIO_MIN_SPD  = 1.5,      -- no sound while standing without indicator
  BS_VEH_RANGE      = 25.0,
  BS_PED_RANGE      = 15.0,
  BS_LAT_DEPTH      = 2.05,     -- how far next to the bus we look, m
  BS_CRIT_GAP       = 0.45,     -- critical side gap without indicator, m
  BS_PRIORITY_DEG   = 10.0,     -- steering above this or indicator = high priority

  -- 3. lane limits
  LDW_MIN_SPEED     = 45.0,     -- active from this speed
  LDW_PROBE_OFFSET  = 0.50,     -- side probes, m from the center
  LDW_THRESHOLD_M   = 0.60,     -- off center limit, m
  LDW_MAX_VALID_M   = 1.25,     -- farther than this = changing lane, no guess
  LDW_IND_GRACE_SEC = 2.5,      -- quiet while the indicator is on and this long after
  LDW_MAX_STEER_DEG = 15.0,     -- more steering than this = turning, standby
  LDW_MAX_LANE_DIST = 2.60,     -- too far from any lane = standby

  -- 4. green light limits
  GLOSA_RANGE       = 80.0,
  GLOSA_COAST_KMH   = 10.0,     -- lowest speed for the coast advice
  GLOSA_DEBOUNCE_S  = 0.85,     -- keep a new state this long before showing it

  -- 5. guide lines
  AR_MAX_SPEED      = 22.0,     -- only below this speed or in reverse
  AR_GROUND_OFFSET  = 0.08,     -- height above the road, m
  AR_ARC_LEN_FWD    = 10.5,     -- line length forward, m
  AR_ARC_LEN_REV    = 8.5,      -- line length in reverse, m
  AR_SAMPLES        = 9,        -- points per line
  AR_CABLE_RADIUS   = 0.028,    -- line thickness

  -- 6. slip and comfort limits
  ASR_MIN_SPEED     = 3.0,      -- slip check from this speed
  ASR_SLIP_KMH      = 4.5,      -- wheel minus bus speed, km/h
  ASR_SLIP_RATIO    = 0.22,     -- or this slip ratio
  COMFORT_LAT_G     = 0.32,     -- side g
  COMFORT_LON_G     = 0.36,     -- forward/back g
  COMFORT_JERK      = 4.8,      -- jerk, m/s3

  -- sound files, volumes, wait times
  WAV_FCW           = "aegis_fcw.wav",
  WAV_AEB           = "aegis_aeb.wav",
  WAV_BS_LEFT       = "aegis_bs_left.wav",
  WAV_BS_RIGHT      = "aegis_bs_right.wav",
  WAV_LDW_LEFT      = "aegis_ldw_left.wav",
  WAV_LDW_RIGHT     = "aegis_ldw_right.wav",
  VOL_FCW           = 0.54,
  VOL_AEB           = 0.78,
  VOL_BS            = 0.56,
  VOL_LDW           = 0.52,
  CD_FCW            = 1.25,
  CD_AEB            = 0.50,
  CD_BS             = 1.10,
  CD_LDW            = 0.90,

  -- led colors and blink times
  LED = {
    IDLE_CORE    = "#2D333B",
    IDLE_RAIL_BG = "#1E222866",
    AEB_S3_HI    = "#E03636",
    AEB_S3_LO    = "#701919",
    AEB_S3_HALO  = "#D632323D", -- soft red glow
    AEB_S3_HALO2 = "#70191922", -- dim part of the pulse
    AEB_S2_CORE  = "#C93030",
    AEB_S2_HALO  = "#C930303A", -- soft red glow
    FCW_CORE     = "#D47A1E",
    FCW_HALO     = "#D47A1E3A", -- soft amber glow
    ASR_CORE     = "#C9A227",
    ASR_HALO     = "#C9A22738", -- soft yellow glow
    GLOSA_CORE   = "#2B8EA6",
    GLOSA_HALO   = "#2B8EA638", -- soft cyan glow
    SIDE_RED_HI  = "#DE3434",
    SIDE_RED_LO  = "#6B1919",
    SIDE_RED_HL  = "#D6323238", -- side red glow
    SIDE_RED_HL2 = "#6B19191E",
    SIDE_AMB_HI  = "#D6851E",
    SIDE_AMB_LO  = "#6E4410",
    SIDE_AMB_HL  = "#D6851E38", -- side amber glow
    SIDE_AMB_HL2 = "#6E44101E",
    PULSE_S3_S   = 0.132,       -- fast pulse, stage 3
    PULSE_STD_S  = 0.165,       -- normal blink
  },
}

-- precalculated values for the fast loops
local HALF_BUS_W         = CFG.BUS_WIDTH * 0.5
local HALF_CORRIDOR_W    = CFG.CORRIDOR_WIDTH * 0.5
local AEB_VEH_RANGE_SQ   = CFG.AEB_VEH_RANGE * CFG.AEB_VEH_RANGE
local AEB_BUS_RANGE_SQ   = (CFG.AEB_VEH_RANGE + 16.0) * (CFG.AEB_VEH_RANGE + 16.0)
local AEB_PED_RANGE_SQ   = CFG.AEB_PED_RANGE * CFG.AEB_PED_RANGE
local PED_STATIC_LAT_MAX = HALF_BUS_W + CFG.PED_STATIC_LAT_PAD
local BS_VEH_RANGE_SQ    = CFG.BS_VEH_RANGE * CFG.BS_VEH_RANGE
local BS_PED_RANGE_SQ    = CFG.BS_PED_RANGE * CFG.BS_PED_RANGE
local COMFORT_JERK_SQ    = CFG.COMFORT_JERK * CFG.COMFORT_JERK
local MAX_LOG_ERRORS     = 12

-- ---- state and caches (all preallocated, fast loops make no tables) ----
local perm = {
  ui            = true,
  vehicle_write = true,
  audio         = true,
  storage       = true,
}

local aegis_enabled   = true
local aeb_mode_active = CFG.ENABLE_AEB
local was_in_bus      = false
local ui_visible      = false
local last_ui_sig     = nil
local logged_errors   = 0
local logged_ui_err   = false

-- vehicle geometry
local veh_trailers    = 0
local veh_front_len   = CFG.SOLO_LENGTH
local veh_front_y     = CFG.SOLO_LENGTH * 0.5
local veh_rear_y      = -CFG.SOLO_LENGTH * 0.5
local veh_wheelbase   = CFG.WHEELBASE_SOLO
local veh_rear_axle_y = veh_front_y - CFG.FRONT_OVERHANG - CFG.WHEELBASE_SOLO

-- brake state
local aeb_engaged           = false -- true only if WE set the cruise to 5
local aeb_action_held       = false -- true only while the emergency brake is active
local aeb_standstill_hold   = false -- holding the brake after a full stop
local aeb_hold_timer        = 0.0   -- hold time left
local aeb_hold_thr_was_down = false -- W was already down when the hold started
local aeb_clear_hold_t      = 0.0   -- hold time when the target vanished at the bumper
local aeb_last_close_dist   = 99.0  -- closest distance seen while braking
local aeb_s3_elapsed        = 0.0   -- how long stage 3 is active
local aeb_s3_mode           = nil   -- "action_brake" or "pneumatic_retarder"
local action_brake_supported = nil  -- does this bus support bus.action("brake")
local s3_refresh_timer_id   = nil   -- 50 Hz timer, exists only in stage 3
local s3_p_va               = 780000.0
local s3_p_ha               = 780000.0
local driver_brake_key      = nil   -- brake key from keyboard.cfg
local ldw_ind_grace         = 0.0   -- lane warning quiet time left
local glosa_pend_code       = 0     -- green light state waiting to be shown
local glosa_pend_t          = 0.0   -- how long it is waiting
local glosa_last_asp        = nil   -- last light color
local spawn_grace           = 2.0

-- brake / retarder / throttle vars found on this bus
local veh_tank1_var         = "bremse_p_Tank01"
local veh_tank2_var         = "bremse_p_Tank02"
local veh_s3_va_vars        = {}
local veh_s3_ha_vars        = {}
local veh_s3_luft_var       = nil
local veh_s3_ret_vars       = {}
local veh_s3_ret_vals       = {}
local veh_s3_thr_vars       = {}
local veh_s3_thr_restr_var  = nil
local s3_apply_tbl          = {}
local s3_thr_only_tbl       = {}
local s3_release_tbl        = {}
local s3_has_pneumatic      = false
local s3_has_thr_cut        = false

-- test counters and extra brake state (in one table because of the 200 locals limit)
local tr = {
  aeb_decel_acc = 0.0,
  aeb_prev_v    = nil,
  perf_acc      = 0.0,
  fast_cnt      = 0,
  fast_ms_sum   = 0.0,
  fast_ms_max   = 0.0,
  ar_cnt        = 0,
  ar_ms_sum     = 0.0,
  ar_ms_max     = 0.0,
  slow_cnt      = 0,
  slow_ms_sum   = 0.0,
  slow_ms_max   = 0.0,
  ui_set_cnt    = 0,
  cab_set_cnt   = 0,
  err_cnt       = 0,
  ped_dbg_cd    = 0.0,
}

local aeb_ext = {
  s2_clear_hold_t  = 0.0,  -- stage 2 lost target hold
  engage_steer_deg = 0.0,  -- steering angle when the brake started
  prev_steer_deg   = 0.0,  -- steering angle one frame ago
  ped_confirm      = 0,    -- frames a person was confirmed
  -- 3 user settings, saved in aegis_adas_prefs.json. a new player starts with the calmest ones
  mode             = 2,    -- 1 full, 2 warn only, 3 off
  target           = 3,    -- 1 all, 2 people, 3 vehicles
  dist             = 4,    -- 1 far, 2 normal, 3 near, 4 last moment
  -- limits of the active distance profile
  p_ttc_fcw        = CFG.TTC_FCW,
  p_ttc_soft       = CFG.TTC_AEB_SOFT,
  p_ttc_soft_exit  = CFG.TTC_AEB_SOFT_EXIT,
  p_ttc_crit       = CFG.TTC_AEB_CRIT,
  p_ttc_crit_exit  = CFG.TTC_AEB_CRIT_EXIT,
  p_dstop_scale    = 1.00,
  p_s3_dstop_mult  = CFG.AEB_S3_DSTOP_MULT,
  p_s3_min_hold    = CFG.AEB_S3_MIN_HOLD_S,
  p_veh_range      = CFG.AEB_VEH_RANGE,
  p_veh_range_sq   = AEB_VEH_RANGE_SQ,
  p_bus_range_sq   = AEB_BUS_RANGE_SQ,
  p_ped_range      = CFG.AEB_PED_RANGE,
  p_ped_range_sq   = AEB_PED_RANGE_SQ,
  p_low_s3_dist    = CFG.AEB_LOW_S3_DIST_M,
  -- led blink state
  led_blink_acc    = 0.0,
  led_blink_on     = false,
  led_fast_sig     = -1,
  render_hud       = nil,
  sel_seen         = false, -- gear selector was seen non zero on this bus
  spec             = nil,  -- panel on screen, for the cockpit check
  out_seq          = 0,
  out_sec          = 0.0,
  out_n            = 0,
  out_hud          = 0,
  hl               = 0.0,   -- life left of the last aegis_cockpit message, the old panel comes back when it runs out
  hide             = false, -- cockpit is on screen: no top panel, guide lines, brake and sounds go on
  tail_l           = 0,     -- danger next to the rear part, 0/1/2
  tail_r           = 0,
  profile          = nil,  -- vehicle profile from aegis_cockpit (real sizes)
}

-- module results, the 5 Hz ui reads them
local st_aeb_level    = 0     -- 0 clear, 1 warning, 2 stage 2, 3 stage 3
local st_aeb_ttc      = 99.0
local st_aeb_kind     = 0     -- 0 none, 1 vehicle, 2 person

local st_bs_left      = 0     -- 0 clear, 1 info, 2 danger
local st_bs_right     = 0

local st_ldw_state    = 0     -- 0 asleep, 1 standby, 2 in lane, 3 over left, 4 over right

local st_glosa_code   = 0     -- 0 none, 1 green is reachable, 2 coast, 3 red coast, 4 red wait
local st_glosa_dist   = 0
local st_glosa_sec    = 0
local st_glosa_vrec   = 0

local st_ar_active    = false
local st_artic_deg    = 0.0

local st_asr_hold     = 0.0
local st_comfort_hold = 0.0
local st_comfort_type = 0     -- 0 none, 1 hard brake, 2 hard turn, 3 jerk
local st_comfort_g    = 0.0

-- last acceleration for the jerk
local prev_ax, prev_ay = nil, nil

-- walking speed of people, flat tables instead of one table per person
local ped_px          = {}
local ped_py          = {}
local ped_pt          = {}
local ped_vx          = {}
local ped_vy          = {}
local ped_seen_gen    = {}
local ped_gen         = 0
local ped_prune_tick  = 0

-- sound wait times and running sound ids
local cd_fcw          = 0.0
local cd_aeb          = 0.0
local cd_bs_l         = 0.0
local cd_bs_r         = 0.0
local cd_ldw_l        = 0.0
local cd_ldw_r        = 0.0
local snd_fcw_id      = nil
local snd_aeb_id      = nil
local snd_bs_l_id     = nil
local snd_bs_r_id     = nil
local snd_ldw_l_id    = nil
local snd_ldw_r_id    = nil

-- guide line buffers, max 8 lines
local AR_IDS = {
  "aegis_ar_fl",   -- 1 front left
  "aegis_ar_fr",   -- 2 front right
  "aegis_ar_rl",   -- 3 rear left
  "aegis_ar_rr",   -- 4 rear right
  "aegis_ar_t2l",  -- 5 second rear part left
  "aegis_ar_t2r",  -- 6 second rear part right
  "aegis_ar_fbar", -- 7 front end bar
  "aegis_ar_rbar", -- 8 rear end bar
}
local ar_pts  = {}
local ar_opts = {}
local ar_used = {}
for i = 1, 8 do
  local buf = {}
  local count = (i <= 6) and (CFG.AR_SAMPLES * 3) or (5 * 3)
  for k = 1, count do
    buf[k] = 0.0
  end
  ar_pts[i]  = buf
  ar_opts[i] = {
    radius = (i <= 6) and CFG.AR_CABLE_RADIUS or (CFG.AR_CABLE_RADIUS * 0.85),
    color  = { 0.18, 0.85, 0.58, 0.85 },
    frame  = "world",
  }
  ar_used[i] = false
end
local ar_cables_drawn = false

-- blink phase
local flash_phase = false

-- ---- helpers ----
local function log_msg(msg)
  if omsi and type(omsi.log) == "function" then
    pcall(omsi.log, "[aegis_adas] " .. tostring(msg))
  end
end

-- test line to game.log
local function trace_log(msg)
  if not CFG.TEST_TRACE then
    return
  end
  if omsi and type(omsi.log) == "function" then
    pcall(omsi.log, "[AEGIS-TEST] " .. msg)
  end
end

-- clock in ms
local function now_ms()
  if omsi and type(omsi.util) == "table" and type(omsi.util.ms) == "function" then
    local ok, v = pcall(omsi.util.ms)
    if ok and type(v) == "number" then
      return v
    end
  end
  return nil
end

-- log an error only once
local function log_err_once(msg)
  tr.err_cnt = tr.err_cnt + 1
  if CFG.TEST_TRACE then
    trace_log("ERR " .. tostring(msg))
  end
  if logged_errors >= MAX_LOG_ERRORS then
    return
  end
  logged_errors = logged_errors + 1
  if omsi and type(omsi.warn) == "function" then
    pcall(omsi.warn, "[aegis_adas] " .. tostring(msg))
  else
    log_msg("WARN: " .. tostring(msg))
  end
end

-- number or nil, no nan/inf
local function finite(v)
  if type(v) ~= "number" or v ~= v or v == math_huge or v == -math_huge then
    return nil
  end
  return v
end

-- wrap an angle to -pi..pi
local function wrap_pi(a)
  while a > math_pi do a = a - TWO_PI end
  while a <= -math_pi do a = a + TWO_PI end
  return a
end

-- keep v between lo and hi
local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

-- check permissions
local function check_permissions()
  if not omsi or type(omsi.plugin) ~= "table" or type(omsi.plugin.permissions) ~= "function" then
    return
  end
  local ok, list = pcall(omsi.plugin.permissions)
  if not ok or type(list) ~= "table" then
    return
  end
  local granted = {}
  for i = 1, #list do
    granted[list[i]] = true
  end
  for i = 1, #REQUIRED_PERMISSIONS do
    local p = REQUIRED_PERMISSIONS[i]
    perm[p] = (granted[p] == true)
    if not perm[p] then
      log_err_once("missing permission: '" .. p .. "' (that part is off)")
    end
  end
  if not perm.storage and type(omsi.files) == "table" and type(omsi.files.read) == "function" then
    perm.storage = true
  end
end

-- reverse: many automatics report gear() = 1 in reverse, the selector knows better (0 = R)
-- some buses never write the selector (always 0), so trust it only after it was non zero once
-- driving fast forward never turns the protection off
function aeb_ext.is_reverse(gear, speed_kmh, limit)
  if gear == -1 or speed_kmh < limit then return true end
  local ok, sel = pcall(omsi.var, "antrieb_getr_gangwahl")
  sel = ok and finite(sel) or nil
  if sel == nil then return false end
  if sel >= 0.5 then
    aeb_ext.sel_seen = true
    return false
  end
  return aeb_ext.sel_seen and speed_kmh < 5.0
end

-- apply the chosen settings
function aeb_ext.apply_profile()
  if aeb_ext.mode < 1 or aeb_ext.mode > 3 then aeb_ext.mode = 2 end
  if aeb_ext.target < 1 or aeb_ext.target > 3 then aeb_ext.target = 3 end
  if aeb_ext.dist < 1 or aeb_ext.dist > #CFG.DIST_PROFILES then aeb_ext.dist = 4 end

  aeb_mode_active = (aeb_ext.mode == 1) and CFG.ENABLE_AEB
  local pr = CFG.DIST_PROFILES[aeb_ext.dist]
  aeb_ext.p_ttc_fcw       = pr.ttc_fcw
  aeb_ext.p_ttc_soft      = pr.ttc_soft
  aeb_ext.p_ttc_soft_exit = pr.ttc_soft_exit
  aeb_ext.p_ttc_crit      = pr.ttc_crit
  aeb_ext.p_ttc_crit_exit = pr.ttc_crit_exit
  aeb_ext.p_dstop_scale   = pr.dstop_scale
  aeb_ext.p_s3_dstop_mult = pr.s3_dstop_mult
  aeb_ext.p_s3_min_hold   = pr.s3_min_hold
  aeb_ext.p_veh_range     = pr.veh_range
  aeb_ext.p_veh_range_sq  = pr.veh_range * pr.veh_range
  aeb_ext.p_bus_range_sq  = (pr.veh_range + 16.0) * (pr.veh_range + 16.0)
  aeb_ext.p_ped_range     = pr.ped_range
  aeb_ext.p_ped_range_sq  = pr.ped_range * pr.ped_range
  aeb_ext.p_low_s3_dist   = pr.low_s3_dist
end

-- save the settings
function aeb_ext.save_prefs()
  if not perm.storage or not omsi or type(omsi.files) ~= "table" or type(omsi.files.write) ~= "function" then
    return false
  end
  local payload = str_fmt('{"mode":%d,"target":%d,"dist":%d}', aeb_ext.mode, aeb_ext.target, aeb_ext.dist)
  local ok = pcall(omsi.files.write, CFG.PREFS_FILE, payload)
  return ok
end

-- load the settings
function aeb_ext.load_prefs()
  aeb_ext.apply_profile()
  if not perm.storage or not omsi or type(omsi.files) ~= "table" or type(omsi.files.read) ~= "function" then
    return
  end
  local ok_r, raw = pcall(omsi.files.read, CFG.PREFS_FILE)
  if not ok_r or type(raw) ~= "string" or #raw < 4 then
    return
  end
  local m, tg, ds = nil, nil, nil
  if type(omsi.json) == "table" and type(omsi.json.decode) == "function" then
    local ok_d, tbl = pcall(omsi.json.decode, raw)
    if ok_d and type(tbl) == "table" then
      m  = finite(tbl.mode)
      tg = finite(tbl.target)
      ds = finite(tbl.dist)
    end
  end
  if m == nil then m = tonumber(string.match(raw, '"mode"%s*:%s*(%d+)')) end
  if tg == nil then tg = tonumber(string.match(raw, '"target"%s*:%s*(%d+)')) end
  if ds == nil then ds = tonumber(string.match(raw, '"dist"%s*:%s*(%d+)')) end
  if m ~= nil and m >= 1 and m <= 3 then aeb_ext.mode = math_floor(m) end
  if tg ~= nil and tg >= 1 and tg <= 3 then aeb_ext.target = math_floor(tg) end
  if ds ~= nil and ds >= 1 and ds <= #CFG.DIST_PROFILES then aeb_ext.dist = math_floor(ds) end
  aeb_ext.apply_profile()
end

-- find the brake key in keyboard.cfg
local function detect_driver_brake_key()
  driver_brake_key = nil
  if not omsi or type(omsi.input) ~= "table" or type(omsi.input.bindings) ~= "function" then
    return
  end
  local ok, list = pcall(omsi.input.bindings, true)
  if not ok or type(list) ~= "table" then
    return
  end
  for i = 1, #list do
    local entry = list[i]
    if type(entry) == "table" and entry.action == "brake" and type(entry.key) == "string" then
      local k = entry.key
      if #k == 1 then
        local b = string.byte(k, 1)
        if b >= 65 and b <= 90 then
          driver_brake_key = "Key" .. k
        elseif b >= 97 and b <= 122 then
          driver_brake_key = "Key" .. string.upper(k)
        elseif b >= 48 and b <= 57 then
          driver_brake_key = "Digit" .. k
        end
      elseif k == "Space" or k == "ArrowDown" or k == "ArrowUp" then
        driver_brake_key = k
      elseif k == "Down" then
        driver_brake_key = "ArrowDown"
      elseif k == "Num2" then
        driver_brake_key = "Numpad2"
      end
      break
    end
  end
end

-- is the driver pressing it
local function is_driver_brake_key_down()
  if driver_brake_key == nil or not omsi or type(omsi.input) ~= "table" or type(omsi.input.key_down) ~= "function" then
    return false
  end
  local ok, down = pcall(omsi.input.key_down, driver_brake_key)
  return ok and down == true
end

local S3_VA_SET = {
  bremse_p_brzyl_va_l         = true,
  bremse_p_brzyl_va_r         = true,
  bremse_p_brzyl_va           = true,
  bremse_p_brzyl_a1_l         = true,
  bremse_p_brzyl_a1_r         = true,
  bremse_zieldruck_va_l       = true,
  bremse_zieldruck_va_r       = true,
  bremse_zieldruck_va         = true,
  bremse_zieldruck_a1_l       = true,
  bremse_zieldruck_a1_r       = true,
  bremse_zieldruck_pedal_axle0 = true,
}

local S3_HA_SET = {
  bremse_p_brzyl_ha_l         = true,
  bremse_p_brzyl_ha_r         = true,
  bremse_p_brzyl_ha           = true,
  bremse_p_brzyl_ma_l         = true,
  bremse_p_brzyl_ma_r         = true,
  bremse_p_brzyl_ma           = true,
  bremse_p_brzyl_na_l         = true,
  bremse_p_brzyl_na_r         = true,
  bremse_p_brzyl_na           = true,
  bremse_p_brzyl_a2_l         = true,
  bremse_p_brzyl_a2_r         = true,
  bremse_p_brzyl_a3_l         = true,
  bremse_p_brzyl_a3_r         = true,
  bremse_p_brzyl_a4_l         = true,
  bremse_p_brzyl_a4_r         = true,
  bremse_zieldruck_ha_l       = true,
  bremse_zieldruck_ha_r       = true,
  bremse_zieldruck_ha         = true,
  bremse_zieldruck_ma_l       = true,
  bremse_zieldruck_ma_r       = true,
  bremse_zieldruck_ma         = true,
  bremse_zieldruck_na_l       = true,
  bremse_zieldruck_na_r       = true,
  bremse_zieldruck_na         = true,
  bremse_zieldruck_a2_l       = true,
  bremse_zieldruck_a2_r       = true,
  bremse_zieldruck_a2         = true,
  bremse_zieldruck_a3_l       = true,
  bremse_zieldruck_a3_r       = true,
  bremse_zieldruck_a4_l       = true,
  bremse_zieldruck_a4_r       = true,
  bremse_zieldruck_bba        = true,
  bremse_zieldruck_pedal      = true,
}

local S3_RET_MAP = {
  antrieb_retarder      = 1.0,
  antrieb_retarderstufe = 3.0,
  retarder_level        = 3.0,
}

local S3_THR_SET = {
  engine_throttle_injection = true,
  engine_internal_throttle  = true,
}

-- empty a table, keep it
local function clear_table(t)
  for k in pairs(t) do
    t[k] = nil
  end
end

-- fill the table with the brake pressures to write
local function sync_s3_apply_table(standstill)
  local p_va = standstill and math_min(s3_p_va, 650000.0) or s3_p_va
  local p_ha = standstill and math_min(s3_p_ha, 650000.0) or s3_p_ha
  for i = 1, #veh_s3_va_vars do
    s3_apply_tbl[veh_s3_va_vars[i]] = p_va
  end
  for i = 1, #veh_s3_ha_vars do
    s3_apply_tbl[veh_s3_ha_vars[i]] = p_ha
  end
  if veh_s3_luft_var ~= nil then
    s3_apply_tbl[veh_s3_luft_var] = standstill and 0.70 or 1.0
  end
  for i = 1, #veh_s3_ret_vars do
    s3_apply_tbl[veh_s3_ret_vars[i]] = standstill and 0.0 or veh_s3_ret_vals[i]
  end
  if CFG.AEB_CUT_THROTTLE then
    for i = 1, #veh_s3_thr_vars do
      s3_apply_tbl[veh_s3_thr_vars[i]] = 0.0
    end
    if veh_s3_thr_restr_var ~= nil then
      s3_apply_tbl[veh_s3_thr_restr_var] = 0.0
    end
  end
end

-- find the brake vars of this bus
local function discover_vehicle_s3_vars()
  clear_table(veh_s3_va_vars)
  clear_table(veh_s3_ha_vars)
  clear_table(veh_s3_ret_vars)
  clear_table(veh_s3_ret_vals)
  clear_table(veh_s3_thr_vars)
  clear_table(s3_apply_tbl)
  clear_table(s3_thr_only_tbl)
  clear_table(s3_release_tbl)
  veh_tank1_var          = "bremse_p_Tank01"
  veh_tank2_var          = "bremse_p_Tank02"
  veh_s3_luft_var        = nil
  veh_s3_thr_restr_var   = nil
  s3_has_pneumatic       = false
  s3_has_thr_cut         = false
  action_brake_supported = nil

  local found_any = false
  if omsi and type(omsi.vars) == "function" then
    local ok, vlist = pcall(omsi.vars)
    if ok and type(vlist) == "table" and #vlist > 0 then
      found_any = true
      for i = 1, #vlist do
        local name = vlist[i]
        if type(name) == "string" then
          local low = string.lower(name)
          if low == "bremse_p_tank01" then
            veh_tank1_var = name
          elseif low == "bremse_p_tank02" then
            veh_tank2_var = name
          elseif S3_VA_SET[low] then
            veh_s3_va_vars[#veh_s3_va_vars + 1] = name
          elseif S3_HA_SET[low] then
            veh_s3_ha_vars[#veh_s3_ha_vars + 1] = name
          elseif low == "bremse_luft" then
            veh_s3_luft_var = name
          elseif S3_RET_MAP[low] ~= nil then
            local idx = #veh_s3_ret_vars + 1
            veh_s3_ret_vars[idx] = name
            veh_s3_ret_vals[idx] = S3_RET_MAP[low]
          elseif S3_THR_SET[low] then
            veh_s3_thr_vars[#veh_s3_thr_vars + 1] = name
          elseif low == "engine_ebs_throttle_restr" then
            veh_s3_thr_restr_var = name
          end
        end
      end
    end
  end

  if not found_any then
    -- default names while omsi.vars is still empty
    veh_s3_va_vars[1] = "bremse_p_brzyl_VA_L"
    veh_s3_va_vars[2] = "bremse_p_brzyl_VA_R"
    veh_s3_va_vars[3] = "bremse_p_brzyl_A1_L"
    veh_s3_va_vars[4] = "bremse_p_brzyl_A1_R"
    veh_s3_ha_vars[1] = "bremse_p_brzyl_HA_L"
    veh_s3_ha_vars[2] = "bremse_p_brzyl_HA_R"
    veh_s3_ha_vars[3] = "bremse_p_brzyl_MA_L"
    veh_s3_ha_vars[4] = "bremse_p_brzyl_MA_R"
    veh_s3_ha_vars[5] = "bremse_p_brzyl_A2_L"
    veh_s3_ha_vars[6] = "bremse_p_brzyl_A2_R"
    veh_s3_ha_vars[7] = "bremse_p_brzyl_A3_L"
    veh_s3_ha_vars[8] = "bremse_p_brzyl_A3_R"
    veh_s3_luft_var   = "bremse_luft"
    veh_s3_ret_vars[1], veh_s3_ret_vals[1] = "antrieb_retarder", 1.0
    veh_s3_ret_vars[2], veh_s3_ret_vals[2] = "antrieb_retarderstufe", 3.0
    veh_s3_ret_vars[3], veh_s3_ret_vals[3] = "retarder_level", 3.0
    veh_s3_thr_vars[1]   = "engine_throttle_injection"
    veh_s3_thr_vars[2]   = "engine_internal_throttle"
    veh_s3_thr_restr_var = "engine_EBS_throttle_restr"
  end

  -- values that release everything again: 100000 Pa, retarder 0, throttle limit 1.0
  for i = 1, #veh_s3_va_vars do
    s3_release_tbl[veh_s3_va_vars[i]] = 100000.0
  end
  for i = 1, #veh_s3_ha_vars do
    s3_release_tbl[veh_s3_ha_vars[i]] = 100000.0
  end
  if veh_s3_luft_var ~= nil then
    s3_release_tbl[veh_s3_luft_var] = 0.0
  end
  for i = 1, #veh_s3_ret_vars do
    s3_release_tbl[veh_s3_ret_vars[i]] = 0.0
  end
  for i = 1, #veh_s3_thr_vars do
    s3_thr_only_tbl[veh_s3_thr_vars[i]] = 0.0
  end
  if veh_s3_thr_restr_var ~= nil then
    s3_thr_only_tbl[veh_s3_thr_restr_var] = 0.0
    s3_release_tbl[veh_s3_thr_restr_var]  = 1.0
  end

  s3_has_pneumatic = (#veh_s3_va_vars > 0) or (#veh_s3_ha_vars > 0) or (#veh_s3_ret_vars > 0)
  s3_has_thr_cut   = (#veh_s3_thr_vars > 0) or (veh_s3_thr_restr_var ~= nil)
  sync_s3_apply_table(false)

  if CFG.TEST_TRACE and found_any then
    trace_log(str_fmt(
      "VEH_CAPS trailers=%d va=%d ha=%d luft=%d ret=%d thr=%d brk_key=%s",
      veh_trailers, #veh_s3_va_vars, #veh_s3_ha_vars,
      (veh_s3_luft_var ~= nil) and 1 or 0,
      #veh_s3_ret_vars,
      #veh_s3_thr_vars + ((veh_s3_thr_restr_var ~= nil) and 1 or 0),
      tostring(driver_brake_key or "none")
    ))
  end
end

-- front and rear end of articulated part s, from its own origin
function aeb_ext.tail_extent(s)
  local p = aeb_ext.profile
  local t = p ~= nil and p.parts ~= nil and p.parts[s + 1] or nil
  if t ~= nil then return t.front, t.rear end
  local h = CFG.ARTIC_TRAIL_LEN * 0.5
  return h, -h
end

-- part of a vehicle box that is next to our body between lon_min and lon_max
-- cx, cy: center, ax, ay: forward axis (body axes, x right, y forward)
-- returns the gap to our side in m and the side (-1 left, 1 right), nil if not next to us
function aeb_ext.side_gap(cx, cy, ax, ay, hw, hl, lon_min, lon_max)
  local lo, hi = 1e9, -1e9
  local px = cx + ax * hl - ay * hw      -- front left corner, then go around clockwise
  local py = cy + ay * hl + ax * hw
  for i = 1, 4 do
    local sl = (i <= 2) and ((i == 1) and hl or -hl) or ((i == 3) and -hl or hl)
    local sw = (i == 1 or i == 2) and 1.0 or -1.0
    local qx = cx + ax * sl + ay * hw * sw
    local qy = cy + ay * sl - ax * hw * sw
    -- clip the edge to the range
    local x1, y1, x2, y2 = px, py, qx, qy
    if y1 > y2 then x1, y1, x2, y2 = x2, y2, x1, y1 end
    if y2 >= lon_min and y1 <= lon_max then
      local d = y2 - y1
      if d > 1e-6 then
        local k = (x2 - x1) / d
        if y2 > lon_max then x2 = x1 + (lon_max - y1) * k end
        if y1 < lon_min then x1 = x1 + (lon_min - y1) * k end
      end
      lo = math_min(lo, x1, x2)
      hi = math_max(hi, x1, x2)
    end
    px, py = qx, qy
  end
  if lo > hi then return nil end
  local mid = (lo + hi) * 0.5
  -- it is in front or behind us, not at the side
  if math_abs(mid) < HALF_BUS_W - 0.15 then return nil end
  if mid < 0.0 then return -hi - HALF_BUS_W, -1 end
  return lo - HALF_BUS_W, 1
end

-- people waiting at a stop or getting on/off are no blind spot danger
function aeb_ext.is_stop_ped(p)
  local s = p.state
  return p.ai_bus ~= nil or s == "waiting" or s == "to_bus" or s == "boarding" or s == "leaving"
    or s == "riding" or s == "seated"
end

-- sizes and wheelbase of the current bus
local function update_vehicle_profile()
  local tr = 0
  if omsi and type(omsi.bus) == "table" and type(omsi.bus.trailers) == "function" then
    local ok, v = pcall(omsi.bus.trailers)
    if ok and type(v) == "number" and v >= 0 then
      tr = math_floor(v)
    end
  end
  veh_trailers = tr
  if tr >= 1 then
    veh_front_len = CFG.ARTIC_FRONT_LEN
    veh_wheelbase = CFG.WHEELBASE_ARTIC
  else
    veh_front_len = CFG.SOLO_LENGTH
    veh_wheelbase = CFG.WHEELBASE_SOLO
  end
  veh_front_y     = veh_front_len * 0.5
  veh_rear_y      = -veh_front_y
  veh_rear_axle_y = veh_front_y - CFG.FRONT_OVERHANG - veh_wheelbase

  -- real sizes from the .bus bounding box and axles (same origin as body_frame)
  local p = aeb_ext.profile
  if p ~= nil then
    local ok, file = pcall(omsi.bus.file)
    if ok and type(file) == "string" and string.lower((string.gsub(file, "/", "\\"))) == p.file then
      local head = p.parts and p.parts[1]
      if head ~= nil then
        veh_front_y   = head.front
        veh_rear_y    = head.rear
        veh_front_len = head.front - head.rear
      end
      if p.axle_f ~= nil and p.axle_r ~= nil then
        veh_wheelbase   = p.axle_f - p.axle_r
        veh_rear_axle_y = p.axle_r
      end
    else
      aeb_ext.profile = nil
    end
  end
  discover_vehicle_s3_vars()
end

-- ---- sounds ----
-- stereo wavs are played flat, so left/right stays correct
local play_opts_reusable = { volume = 0.55 }

-- stop one sound
local function stop_sound_id(id)
  if id ~= nil and perm.audio and omsi and type(omsi.audio) == "table" and type(omsi.audio.stop) == "function" then
    pcall(omsi.audio.stop, id)
  end
  return nil
end

-- play a wav
local function play_wav(wav_name, vol)
  if not perm.audio or not omsi or type(omsi.audio) ~= "table" or type(omsi.audio.play) ~= "function" then
    return nil
  end
  play_opts_reusable.volume = vol
  local ok, id, reason = pcall(omsi.audio.play, wav_name, play_opts_reusable)
  if ok and id ~= nil then
    return id
  end
  if not ok then
    log_err_once("audio.play failed (" .. wav_name .. "): " .. tostring(id))
  elseif reason ~= nil then
    log_err_once("cannot open wav (" .. wav_name .. "): " .. tostring(reason))
  end
  return nil
end

-- stop all
local function stop_all_sounds()
  snd_fcw_id   = nil
  snd_aeb_id   = nil
  snd_bs_l_id  = nil
  snd_bs_r_id  = nil
  snd_ldw_l_id = nil
  snd_ldw_r_id = nil
  if perm.audio and omsi and type(omsi.audio) == "table" and type(omsi.audio.stop_all) == "function" then
    pcall(omsi.audio.stop_all)
  end
end

-- ---- cruise and emergency brake control ----
-- never use toggle_handbrake()
-- set_cruise(nil) only if we turned it on (aeb_engaged)
-- stage 3 tries bus.action("brake") first, if the bus does not support it
-- we write brake pressures + retarder + throttle cut at 50 Hz and release to 100000 Pa
local function write_bus_vars(tbl)
  if not perm.vehicle_write or not omsi then
    return 0
  end
  if type(omsi.bus) == "table" and type(omsi.bus.set_vars) == "function" then
    local ok, cnt = pcall(omsi.bus.set_vars, tbl)
    if ok and type(cnt) == "number" then
      return cnt
    end
  end
  if type(omsi.set_var) == "function" then
    local cnt = 0
    for k, v in pairs(tbl) do
      local ok, r = pcall(omsi.set_var, k, v)
      if ok and r then cnt = cnt + 1 end
    end
    return cnt
  end
  return 0
end

-- read the current tank pressures
local function refresh_tank_pressures()
  if not omsi or type(omsi.var) ~= "function" then
    return
  end
  local ok_t1, t1 = pcall(omsi.var, veh_tank1_var)
  local ok_t2, t2 = pcall(omsi.var, veh_tank2_var)
  s3_p_ha = (ok_t1 and finite(t1) and t1 > 200000) and math_min(t1 * 0.95, 840000.0) or 780000.0
  s3_p_va = (ok_t2 and finite(t2) and t2 > 200000) and math_min(t2 * 0.95, 840000.0) or 780000.0
  sync_s3_apply_table(aeb_standstill_hold)
end

-- stop the 50 Hz timer
local function stop_s3_refresh_timer()
  if s3_refresh_timer_id ~= nil then
    local id = s3_refresh_timer_id
    s3_refresh_timer_id = nil
    if omsi and type(omsi.cancel) == "function" then
      pcall(omsi.cancel, id)
    end
  end
end

-- 50 Hz: write the brake again
local function tick_s3_refresh()
  if (not aeb_action_held) or (not aegis_enabled) then
    stop_s3_refresh_timer()
    return
  end
  if aeb_s3_mode == "pneumatic_retarder" then
    write_bus_vars(s3_apply_tbl)
  elseif aeb_s3_mode == "action_brake" and CFG.AEB_CUT_THROTTLE and s3_has_thr_cut then
    write_bus_vars(s3_thr_only_tbl)
  end
end

-- start the 50 Hz timer
local function start_s3_refresh_timer()
  if s3_refresh_timer_id ~= nil then
    return
  end
  if omsi and type(omsi.every) == "function" then
    local ok, id = pcall(omsi.every, CFG.DT_S3_REFRESH, tick_s3_refresh)
    if ok and id ~= nil then
      s3_refresh_timer_id = id
    end
  end
end

-- write brake pressure and retarder
local function apply_pneumatic_retarder_boost()
  if not perm.vehicle_write or not s3_has_pneumatic then
    return false
  end
  refresh_tank_pressures()
  return write_bus_vars(s3_apply_tbl) > 0
end

-- let everything go
local function release_pneumatic_retarder_boost()
  if not perm.vehicle_write then
    return
  end
  -- back to normal air pressure (= no brake), retarder 0, throttle limit 1.0
  write_bus_vars(s3_release_tbl)
end

-- end stage 3
local function aeb_release_stage3(reason, speed_kmh, brake_pedal, steer_deg)
  stop_s3_refresh_timer()
  if not aeb_action_held then
    aeb_standstill_hold   = false
    aeb_hold_timer        = 0.0
    aeb_hold_thr_was_down = false
    aeb_clear_hold_t      = 0.0
    aeb_s3_elapsed        = 0.0
    return
  end
  local mode = aeb_s3_mode
  aeb_action_held       = false
  aeb_standstill_hold   = false
  aeb_hold_timer        = 0.0
  aeb_hold_thr_was_down = false
  aeb_clear_hold_t      = 0.0
  aeb_s3_elapsed        = 0.0
  aeb_s3_mode           = nil
  if mode == "action_brake" then
    if perm.vehicle_write and omsi and type(omsi.bus) == "table" and type(omsi.bus.action) == "function" then
      pcall(omsi.bus.action, "brake", false)
    end
    if veh_s3_thr_restr_var ~= nil and perm.vehicle_write and omsi and type(omsi.set_var) == "function" then
      pcall(omsi.set_var, veh_s3_thr_restr_var, 1.0)
    end
  elseif mode == "pneumatic_retarder" then
    release_pneumatic_retarder_boost()
  end
  if not aeb_engaged then
    -- no cruise was active, so clear all brake counters too
    aeb_last_close_dist     = 99.0
    aeb_ext.s2_clear_hold_t = 0.0
    tr.aeb_decel_acc        = 0.0
    tr.aeb_prev_v           = nil
  end
  if CFG.TEST_TRACE then
    trace_log(str_fmt(
      "AEB_S3_OFF mode=%s reason=%s v=%.1fkm/h brk=%.2f steer=%.1fdeg",
      tostring(mode or "none"), tostring(reason or "clear"),
      speed_kmh or 0.0, brake_pedal or 0.0, steer_deg or 0.0
    ))
  end
end

-- start stage 3
local function aeb_engage_stage3(speed_kmh, ttc, dist, d_stop_crit, kind_id)
  if not perm.vehicle_write or not omsi then
    return false
  end
  if aeb_action_held then
    if aeb_s3_mode == "pneumatic_retarder" then
      refresh_tank_pressures()
    end
    start_s3_refresh_timer()
    return true
  end

  -- 1. bus.action("brake"), remember if the bus refuses it
  local used_action = false
  if action_brake_supported ~= false and type(omsi.bus) == "table" and type(omsi.bus.action) == "function" then
    local ok, res = pcall(omsi.bus.action, "brake", true)
    if ok and res == true then
      action_brake_supported = true
      used_action            = true
      aeb_action_held        = true
      aeb_s3_mode            = "action_brake"
      if CFG.AEB_CUT_THROTTLE and s3_has_thr_cut then
        write_bus_vars(s3_thr_only_tbl)
        start_s3_refresh_timer()
      end
    else
      action_brake_supported = false
    end
  end

  -- 2. fallback: write all axles + retarder, 50 Hz
  if not used_action then
    if apply_pneumatic_retarder_boost() then
      aeb_action_held = true
      aeb_s3_mode     = "pneumatic_retarder"
      start_s3_refresh_timer()
    end
  end

  if aeb_action_held then
    aeb_s3_elapsed = 0.0
    if not aeb_engaged then
      tr.aeb_decel_acc = 0.0
      tr.aeb_prev_v    = speed_kmh
    end
    if CFG.TEST_TRACE then
      local k_str = (kind_id == 1 and "veh") or (kind_id == 2 and "ped") or (kind_id == 3 and "bus_t") or "none"
      trace_log(str_fmt(
        "AEB_S3_ON mode=%s direct=%d thr_cut=%d v=%.1fkm/h ttc=%.2fs dist=%.1fm dstop=%.1fm tgt=%s",
        tostring(aeb_s3_mode), (not aeb_engaged) and 1 or 0,
        (CFG.AEB_CUT_THROTTLE and s3_has_thr_cut) and 1 or 0,
        speed_kmh or 0.0, ttc or 0.0, dist or 0.0, d_stop_crit or 0.0, k_str
      ))
    end
  end
  return aeb_action_held
end

-- end stage 2
local function aeb_release_cruise_only(reason, speed_kmh, brake_pedal, steer_deg)
  if not aeb_engaged then
    return
  end
  aeb_engaged = false
  if perm.vehicle_write and omsi and type(omsi.bus) == "table" and type(omsi.bus.set_cruise) == "function" then
    pcall(omsi.bus.set_cruise, nil)
  end
  if not aeb_action_held then
    tr.aeb_decel_acc = 0.0
    tr.aeb_prev_v    = nil
  end
  if CFG.TEST_TRACE then
    if aeb_action_held then
      trace_log(str_fmt(
        "AEB_CRUISE_OFF reason=%s v=%.1fkm/h s3_keep=1 dist=%.1fm",
        tostring(reason or "speed<=6"), speed_kmh or 0.0, aeb_last_close_dist
      ))
    else
      trace_log(str_fmt(
        "AEB_RELEASE reason=%s v=%.1fkm/h brk=%.2f steer=%.1fdeg",
        tostring(reason or "clear"),
        speed_kmh or 0.0,
        brake_pedal or 0.0,
        steer_deg or 0.0
      ))
    end
  end
end

-- release everything
local function aeb_release_cruise(reason, speed_kmh, brake_pedal, steer_deg)
  -- stage 3 and cruise together
  if aeb_action_held then
    aeb_release_stage3(reason, speed_kmh, brake_pedal, steer_deg)
  end
  aeb_last_close_dist     = 99.0
  aeb_clear_hold_t        = 0.0
  aeb_ext.s2_clear_hold_t = 0.0
  aeb_release_cruise_only(reason, speed_kmh, brake_pedal, steer_deg)
  tr.aeb_decel_acc = 0.0
  tr.aeb_prev_v    = nil
end

-- start stage 2
local function aeb_engage_cruise(speed_kmh, ttc, dist, kind_id, cur_steer_deg)
  if not perm.vehicle_write or not omsi or type(omsi.bus) ~= "table" or type(omsi.bus.set_cruise) ~= "function" then
    return false
  end
  local was_engaged = aeb_engaged
  local ok, res = pcall(omsi.bus.set_cruise, CFG.AEB_CRUISE_KMH)
  if ok and res == true then
    aeb_engaged = true
    if not was_engaged then
      tr.aeb_decel_acc = 0.0
      tr.aeb_prev_v    = speed_kmh
      aeb_ext.engage_steer_deg = cur_steer_deg or 0.0
      if CFG.TEST_TRACE then
        local k_str = (kind_id == 1 and "veh") or (kind_id == 2 and "ped") or (kind_id == 3 and "bus_t") or "none"
        trace_log(str_fmt(
          "AEB_ENGAGE set_cruise(%.0f) v=%.1fkm/h ttc=%.2fs dist=%.1fm tgt=%s",
          CFG.AEB_CRUISE_KMH, speed_kmh or 0.0, ttc or 99.0, dist or 0.0, k_str
        ))
      end
    end
    return true
  end
  return false
end

-- ---- remove the guide lines ----
local function clear_ar_cables()
  if not ar_cables_drawn then
    return
  end
  ar_cables_drawn = false
  for i = 1, 8 do
    ar_used[i] = false
  end
  if perm.ui and omsi and type(omsi.cable) == "table" and type(omsi.cable.clear) == "function" then
    pcall(omsi.cable.clear)
  end
end

-- ---- full cleanup (bus change, stop, F8 off, leaving the bus) ----
local function clear_ped_cache()
  for k in pairs(ped_px) do
    ped_px[k]       = nil
    ped_py[k]       = nil
    ped_pt[k]       = nil
    ped_vx[k]       = nil
    ped_vy[k]       = nil
    ped_seen_gen[k] = nil
  end
  ped_gen        = 0
  ped_prune_tick = 0
end

-- reset all module results
local function reset_module_states()
  st_aeb_level    = 0
  st_aeb_ttc      = 99.0
  st_aeb_kind     = 0
  st_bs_left      = 0
  st_bs_right     = 0
  st_ldw_state    = 0
  st_glosa_code   = 0
  st_glosa_dist   = 0
  st_glosa_sec    = 0
  st_glosa_vrec   = 0
  st_ar_active    = false
  st_artic_deg    = 0.0
  st_asr_hold     = 0.0
  st_comfort_hold = 0.0
  st_comfort_type = 0
  st_comfort_g    = 0.0
  prev_ax         = nil
  prev_ay         = nil
  ldw_ind_grace   = 0.0
  glosa_pend_code = 0
  glosa_pend_t    = 0.0
  glosa_last_asp  = nil
  cd_fcw          = 0.0
  cd_aeb          = 0.0
  cd_bs_l         = 0.0
  cd_bs_r         = 0.0
  cd_ldw_l        = 0.0
  cd_ldw_r        = 0.0
  aeb_ext.s2_clear_hold_t  = 0.0
  aeb_ext.engage_steer_deg = 0.0
  aeb_ext.prev_steer_deg   = 0.0
  aeb_ext.ped_confirm      = 0
  aeb_ext.led_blink_acc    = 0.0
  aeb_ext.led_blink_on     = false
  aeb_ext.led_fast_sig     = -1
  tr.ped_dbg_cd            = 0.0
end

-- clean up everything
local function cleanup_all(reason)
  was_in_bus = false
  aeb_release_cruise(reason or "cleanup", 0.0, 0.0, 0.0)
  stop_all_sounds()
  clear_ar_cables()
  reset_module_states()
  clear_ped_cache()
  aeb_ext.spec = nil
  if ui_visible then
    ui_visible = false
    last_ui_sig = nil
    if perm.ui and omsi and type(omsi.ui) == "table" and type(omsi.ui.remove) == "function" then
      pcall(omsi.ui.remove, CFG.PANEL_ID)
    end
  end
end

-- ---- where is a point inside our curved driving corridor ----
-- returns distance along the curve, side offset and the direction of the corridor there
local function project_curved_corridor(
  lat, lon,
  rx, ry, fx, fy,
  kappa, radius_r, r_front, ang0
)
  if math_abs(kappa) < 0.0008 then
    local s_arc = lon - veh_front_y
    return s_arc, math_abs(lat), fx, fy
  end

  local vx = lat - radius_r
  local vy = lon - veh_rear_axle_y
  local r_pt = math_sqrt(vx * vx + vy * vy)
  if r_pt < 0.05 then
    return -1.0, 999.0, fx, fy
  end

  local ang1 = math_atan2(vy, vx)
  local d_ang
  local inv_r = 1.0 / r_pt
  local tl, tf
  if radius_r > 0.0 then
    -- turning right
    d_ang = wrap_pi(ang0 - ang1)
    tl = vy * inv_r
    tf = -vx * inv_r
  else
    -- turning left
    d_ang = wrap_pi(ang1 - ang0)
    tl = -vy * inv_r
    tf = vx * inv_r
  end

  local s_arc = d_ang * r_front
  local lat_err = math_abs(r_pt - r_front)
  local twx = tl * rx + tf * fx
  local twy = tl * ry + tf * fy
  return s_arc, lat_err, twx, twy
end

-- one vehicle box against the corridor, returns ttc, gap and closing speed if dangerous
local function eval_veh_box_corridor(
  ox, oy, oz,
  bfx, bfy, brx, bry,
  hw, hl, tvx, tvy,
  bx, by, bz, rx, ry, fx, fy,
  v_bus_ms, kappa, radius_r, r_front, ang0
)
  if math_abs(oz - bz) > CFG.ELEV_TOL_VEH then
    return nil
  end
  local dx = ox - bx
  local dy = oy - by
  local lon = dx * fx + dy * fy
  if lon <= veh_rear_axle_y then
    return nil
  end
  local lat = dx * rx + dy * ry
  local s_arc, lat_err, twx, twy = project_curved_corridor(
    lat, lon, rx, ry, fx, fy, kappa, radius_r, r_front, ang0
  )
  if s_arc <= -hl or s_arc > aeb_ext.p_veh_range then
    return nil
  end
  local nwx = twy
  local nwy = -twx
  local ext_along = math_abs(bfx * twx + bfy * twy) * hl + math_abs(brx * twx + bry * twy) * hw
  local ext_lat   = math_abs(bfx * nwx + bfy * nwy) * hl + math_abs(brx * nwx + bry * nwy) * hw
  if lat_err > (HALF_CORRIDOR_W + ext_lat) then
    return nil
  end
  local gap = s_arc - ext_along
  if gap <= CFG.AEB_MIN_GAP_M then
    return nil
  end
  local dir_dot = bfx * twx + bfy * twy
  if dir_dot < -0.5 and (gap > 28.0 or lat_err > (HALF_BUS_W + 0.55)) then
    return nil
  end
  local v_tgt_along = tvx * twx + tvy * twy
  local v_close = v_bus_ms - v_tgt_along
  local min_vc = (aeb_action_held and gap < CFG.AEB_CLOSE_HOLD_M) and 0.05 or 0.45
  if v_close <= min_vc then
    return nil
  end
  local denom_v = (v_close > 0.25) and v_close or 0.25
  local ttc = (gap <= 0.15) and 0.05 or (gap / denom_v)
  return ttc, gap, v_close
end

-- ---- hook for fixed obstacles (poles etc), not used yet ----
-- dont use omsi.map.objects_near() here. returns the danger for left and right, 0..2
local function check_static_obstacles_hook(_bx, _by, _bz, _rx, _ry, _fx, _fy, _trailers)
  return 0, 0
end

-- ---- 15 Hz loop: brake, blind spot, lane ----
local function tick_fast()
  if not aegis_enabled then
    return
  end
  if not omsi or type(omsi.has_vehicle) ~= "function" then
    return
  end
  local ok_v, in_bus = pcall(omsi.has_vehicle)
  if not ok_v or in_bus ~= true then
    cleanup_all()
    return
  end
  if not was_in_bus then
    was_in_bus = true
    update_vehicle_profile()
  end

  local dt = CFG.DT_FAST
  if spawn_grace > 0.0 then
    spawn_grace = spawn_grace - dt
    if spawn_grace < 0.0 then spawn_grace = 0.0 end
  end

  -- count down the sound wait times
  if cd_fcw   > 0.0 then cd_fcw   = cd_fcw   - dt end
  if cd_aeb   > 0.0 then cd_aeb   = cd_aeb   - dt end
  if cd_bs_l  > 0.0 then cd_bs_l  = cd_bs_l  - dt end
  if cd_bs_r  > 0.0 then cd_bs_r  = cd_bs_r  - dt end
  if cd_ldw_l > 0.0 then cd_ldw_l = cd_ldw_l - dt end
  if cd_ldw_r > 0.0 then cd_ldw_r = cd_ldw_r - dt end
  if tr.ped_dbg_cd > 0.0 then tr.ped_dbg_cd = tr.ped_dbg_cd - dt end

  -- read the telemetry once for all modules
  local ok_vel, speed_kmh = pcall(omsi.bus.velocity)
  speed_kmh = (ok_vel and finite(speed_kmh)) or 0.0
  local abs_speed = math_abs(speed_kmh)

  local ok_bf, bx, by, bz, rx, ry, _rz, fx, fy = pcall(omsi.body_frame, 0)
  if not ok_bf or finite(bx) == nil or finite(fx) == nil then
    aeb_release_cruise()
    return
  end

  local ok_st, steer_deg, steer_max = pcall(omsi.bus.steering_angle)
  steer_deg = (ok_st and finite(steer_deg)) or 0.0
  steer_max = (ok_st and finite(steer_max) and steer_max > 1.0) and steer_max or 42.0
  local abs_steer_deg = math_abs(steer_deg)
  local steer_rate_dps = math_abs(steer_deg - aeb_ext.prev_steer_deg) / dt
  aeb_ext.prev_steer_deg = steer_deg

  local ok_ct, thr_pedal, brake_pedal, _clu, steer_input = pcall(omsi.bus.controls)
  thr_pedal   = (ok_ct and finite(thr_pedal)) or 0.0
  brake_pedal = (ok_ct and finite(brake_pedal)) or 0.0
  steer_input = (ok_ct and finite(steer_input)) or 0.0

  local ok_ind, indicator = pcall(omsi.bus.indicator)
  indicator = (ok_ind and type(indicator) == "string") and indicator or "off"

  -- quiet time after the indicator
  if indicator == "left" or indicator == "right" or indicator == "hazard" then
    ldw_ind_grace = CFG.LDW_IND_GRACE_SEC
  elseif ldw_ind_grace > 0.0 then
    ldw_ind_grace = ldw_ind_grace - dt
    if ldw_ind_grace < 0.0 then ldw_ind_grace = 0.0 end
  end

  local ok_g, gear = pcall(omsi.bus.gear)
  local is_reverse = aeb_ext.is_reverse(ok_g and gear, speed_kmh, -0.5)

  -- which modules are awake now. mode 3 only turns the brake/warning off, the rest goes on
  local aeb_enabled_axis = (aeb_ext.mode ~= 3)
  local aeb_want_veh     = aeb_enabled_axis and (aeb_ext.target == 1 or aeb_ext.target == 3)
  local aeb_want_ped     = aeb_enabled_axis and (aeb_ext.target == 1 or aeb_ext.target == 2)
  local run_fcw_aeb = aeb_enabled_axis and (CFG.ENABLE_FCW or CFG.ENABLE_AEB) and (not is_reverse)
    and ((speed_kmh >= CFG.AEB_ALARM_MIN_KMH) or aeb_engaged or aeb_action_held)
  local run_bs      = CFG.ENABLE_SIDEGUARD and (abs_speed < CFG.BS_MAX_SPEED)
  local run_ldw     = CFG.ENABLE_LDW and (not is_reverse) and (speed_kmh >= CFG.LDW_MIN_SPEED)

  -- vehicle and people lists, fetched max once
  local veh_list = nil
  local ped_list = nil
  if run_fcw_aeb or run_bs then
    local q_veh_r = 0.0
    if run_fcw_aeb and aeb_want_veh then q_veh_r = aeb_ext.p_veh_range end
    if run_bs and CFG.BS_VEH_RANGE > q_veh_r then q_veh_r = CFG.BS_VEH_RANGE end
    if q_veh_r > 0.0 then
      local ok_t, tl = pcall(omsi.traffic.list, q_veh_r)
      if ok_t and type(tl) == "table" then veh_list = tl end
    end

    local q_ped_r = 0.0
    if run_fcw_aeb and aeb_want_ped then q_ped_r = aeb_ext.p_ped_range end
    if run_bs and CFG.BS_PED_RANGE > q_ped_r then q_ped_r = CFG.BS_PED_RANGE end
    if q_ped_r > 0.0 then
      local ok_p, pl = pcall(omsi.people.list, q_ped_r)
      if ok_p and type(pl) == "table" then ped_list = pl end
    end
  end

  -- -- module 1: collision warning and brake --
  local min_ttc     = 99.0
  local min_kind    = 0 -- 0 none, 1 vehicle, 2 person, 3 ai bus rear part
  local min_dist    = 99.0
  local min_v_close = 0.0

  -- debug values, only with TEST_TRACE
  local want_ped_dbg = CFG.TEST_TRACE and (tr.ped_dbg_cd <= 0.0)
  local dbg_d, dbg_state, dbg_aboard = 99.0, nil, nil
  local dbg_lon, dbg_lat, dbg_dz, dbg_vp, dbg_why = 0.0, 0.0, 0.0, 0.0, nil

  if run_fcw_aeb then
    local v_bus_ms = speed_kmh * KMH_TO_MS
    local delta_rad = clamp(steer_deg * DEG2RAD, -1.15, 1.15)
    local kappa = math_tan(delta_rad) / veh_wheelbase
    local radius_r = 0.0
    local r_front = 0.0
    local ang0 = 0.0
    if math_abs(kappa) >= 0.0008 then
      radius_r = 1.0 / kappa
      local df_y = veh_front_y - veh_rear_axle_y
      r_front = math_sqrt(radius_r * radius_r + df_y * df_y)
      ang0 = math_atan2(df_y, -radius_r)
    end

    -- 1a. vehicles and the rear parts of ai buses
    local has_other_bf = (type(omsi.other_body_frame) == "function")
    if aeb_want_veh and veh_list ~= nil then
      local n_veh = #veh_list
      for i = 1, n_veh do
        local v = veh_list[i]
        local vx0 = v.x
        local vy0 = v.y
        if vx0 ~= nil and vy0 ~= nil then
          local vz0 = v.z or bz
          local is_ai_bus = (v.kind == "bus" or v.kind == "timetable_bus")
          local max_d2 = is_ai_bus and aeb_ext.p_bus_range_sq or aeb_ext.p_veh_range_sq
          local bdx = vx0 - bx
          local bdy = vy0 - by
          local d2 = bdx * bdx + bdy * bdy
          -- cheap distance check first
          if d2 <= max_d2 and d2 > 0.25 then
            local bb = v.bounding_box
            local h_deg = (bb and bb.heading) or v.heading or 0.0
            local h_rad = h_deg * DEG2RAD
            local bfx = math_sin(h_rad)
            local bfy = math_cos(h_rad)
            local brx = bfy
            local bry = -bfx

            local ox = vx0
            local oy = vy0
            local hw = 1.10
            local hl = 2.30
            if bb ~= nil then
              local cx = bb.cx or 0.0
              local cy = bb.cy or 0.0
              ox = vx0 + cx * brx + cy * bfx
              oy = vy0 + cx * bry + cy * bfy
              hw = (bb.width or 2.2) * 0.5
              hl = (bb.length or 4.6) * 0.5
            end

            local vh_rad = (v.heading or h_deg) * DEG2RAD
            local tv_ms = (v.speed or 0.0) * KMH_TO_MS
            local tvx = math_sin(vh_rad) * tv_ms
            local tvy = math_cos(vh_rad) * tv_ms

            local ttc0, gap0, vc0 = eval_veh_box_corridor(
              ox, oy, vz0, bfx, bfy, brx, bry, hw, hl, tvx, tvy,
              bx, by, bz, rx, ry, fx, fy, v_bus_ms, kappa, radius_r, r_front, ang0
            )
            if ttc0 ~= nil and ttc0 < min_ttc then
              min_ttc     = ttc0
              min_kind    = 1
              min_dist    = gap0
              min_v_close = vc0
            end

            -- rear parts of an articulated ai bus
            if is_ai_bus and has_other_bf and v.id ~= nil then
              local ok_t1, tx1, ty1, tz1, trx1, try1, _trz1, tfx1, tfy1 = pcall(omsi.other_body_frame, v.id, 1)
              if ok_t1 and finite(tx1) ~= nil and finite(tfx1) ~= nil then
                local ttc1, gap1, vc1 = eval_veh_box_corridor(
                  tx1, ty1, tz1 or vz0, tfx1, tfy1, trx1, try1,
                  CFG.AI_TRAIL_HALF_W, CFG.AI_TRAIL_HALF_L, tfx1 * tv_ms, tfy1 * tv_ms,
                  bx, by, bz, rx, ry, fx, fy, v_bus_ms, kappa, radius_r, r_front, ang0
                )
                if ttc1 ~= nil and ttc1 < min_ttc then
                  min_ttc     = ttc1
                  min_kind    = 3
                  min_dist    = gap1
                  min_v_close = vc1
                end

                local ok_t2, tx2, ty2, tz2, trx2, try2, _trz2, tfx2, tfy2 = pcall(omsi.other_body_frame, v.id, 2)
                if ok_t2 and finite(tx2) ~= nil and finite(tfx2) ~= nil then
                  local ttc2, gap2, vc2 = eval_veh_box_corridor(
                    tx2, ty2, tz2 or vz0, tfx2, tfy2, trx2, try2,
                    CFG.AI_TRAIL_HALF_W, CFG.AI_TRAIL_HALF_L, tfx2 * tv_ms, tfy2 * tv_ms,
                    bx, by, bz, rx, ry, fx, fy, v_bus_ms, kappa, radius_r, r_front, ang0
                  )
                  if ttc2 ~= nil and ttc2 < min_ttc then
                    min_ttc     = ttc2
                    min_kind    = 3
                    min_dist    = gap2
                    min_v_close = vc2
                  end
                end
              end
            end
          end
        end
      end
    end

    -- 1b. people
    if aeb_want_ped and ped_list ~= nil then
      local ok_tm, tm_val = pcall(omsi.time)
      local now_t = (ok_tm and finite(tm_val)) or 0.0
      ped_gen = ped_gen + 1
      local n_ped = #ped_list
      for i = 1, n_ped do
        local p = ped_list[i]
        if p.aboard ~= true and p.id ~= nil and p.x ~= nil and p.y ~= nil then
          local pid = p.id
          local px = p.x
          local py = p.y
          local pz = p.z or bz
          local dz = pz - bz
          local dx = px - bx
          local dy = py - by
          local lon = dx * fx + dy * fy
          local lat = dx * rx + dy * ry
          local s_fwd = lon - veh_front_y
          local in_dbg_box = want_ped_dbg and (s_fwd > -1.0) and (s_fwd <= 18.0) and (math_abs(lat) <= 4.5)

          local pvx = ped_vx[pid] or 0.0
          local pvy = ped_vy[pid] or 0.0
          local why = nil

          if p.ai_bus ~= nil or p.state == "riding" or p.state == "seated" then
            why = "ai_bus"
          else
            -- smoothed walking speed
            local old_t = ped_pt[pid]
            if old_t ~= nil then
              local pdt = now_t - old_t
              local dpx = px - ped_px[pid]
              local dpy = py - ped_py[pid]
              local moved_sq = dpx * dpx + dpy * dpy
              if pdt >= 0.10 or (pdt >= 0.02 and moved_sq > 0.0004) then
                if pdt <= 1.2 then
                  local rvx = dpx / pdt
                  local rvy = dpy / pdt
                  if (rvx * rvx + rvy * rvy) <= 100.0 then
                    local alpha = clamp(pdt / CFG.PED_EMA_TAU, 0.22, 0.72)
                    pvx = pvx + alpha * (rvx - pvx)
                    pvy = pvy + alpha * (rvy - pvy)
                  end
                else
                  pvx, pvy = 0.0, 0.0
                end
                ped_px[pid] = px
                ped_py[pid] = py
                ped_pt[pid] = now_t
                ped_vx[pid] = pvx
                ped_vy[pid] = pvy
              elseif pdt > 0.35 then
                pvx = pvx * 0.5
                pvy = pvy * 0.5
                ped_vx[pid] = pvx
                ped_vy[pid] = pvy
              end
            else
              ped_px[pid] = px
              ped_py[pid] = py
              ped_pt[pid] = now_t
              ped_vx[pid] = 0.0
              ped_vy[pid] = 0.0
            end
            ped_seen_gen[pid] = ped_gen

            if math_abs(dz) > CFG.ELEV_TOL_PED then
              why = "elev"
            else
              local d2 = dx * dx + dy * dy
              if d2 <= aeb_ext.p_ped_range_sq and d2 > 0.16 and lon > 0.0 then
                local s_arc, lat_err, twx, twy = project_curved_corridor(
                  lat, lon, rx, ry, fx, fy, kappa, radius_r, r_front, ang0
                )
                if s_arc <= 0.0 or s_arc > aeb_ext.p_ped_range then
                  why = "behind"
                else
                  local gap = s_arc - 0.35
                  if gap <= CFG.AEB_MIN_GAP_M then
                    why = "behind"
                  else
                    local v_ped_along = pvx * twx + pvy * twy
                    local v_close = v_bus_ms - v_ped_along
                    local min_vc = (aeb_action_held and gap < CFG.AEB_CLOSE_HOLD_M) and 0.05 or 0.45
                    if v_close <= min_vc then
                      why = "v_close"
                    else
                      local denom_v = (v_close > 0.25) and v_close or 0.25
                      local ttc_est = (gap <= 0.10) and 0.05 or (gap / denom_v)
                      local d_ped_fcw = 0.0
                      if v_close >= 4.0 then
                        d_ped_fcw = ((v_close * v_close) / (2.0 * CFG.AEB_DECEL_SOFT)
                          + (CFG.AEB_LATENCY_SOFT + 0.55) * v_close + CFG.AEB_MARGIN_SOFT) * aeb_ext.p_dstop_scale
                      end
                      if ttc_est > aeb_ext.p_ttc_fcw and (d_ped_fcw <= 0.0 or gap > d_ped_fcw)
                          and not (aeb_action_held and gap < CFG.AEB_CLOSE_HOLD_M) then
                        why = "ttc"
                      else
                        local in_corr = false
                        if p.state == "waiting" then
                          -- waiting people only count inside the bus width
                          in_corr = (lat_err <= CFG.PED_WAITING_LAT_M)
                          if not in_corr then why = "wait_out" end
                        else
                          -- walking/standing: corridor + crossing prediction
                          in_corr = (lat_err <= PED_STATIC_LAT_MAX)
                          if (not in_corr) and lat_err <= CFG.PED_CROSS_PRE_LAT and (pvx * pvx + pvy * pvy) > 0.04 then
                            local t_pred = clamp(ttc_est, 0.10, 2.40)
                            -- where at the full time to collision
                            local fdx = (px + pvx * t_pred) - bx
                            local fdy = (py + pvy * t_pred) - by
                            local flon = fdx * fx + fdy * fy
                            local flat = fdx * rx + fdy * ry
                            local fs_arc, flat_err = project_curved_corridor(
                              flat, flon, rx, ry, fx, fy, kappa, radius_r, r_front, ang0
                            )
                            if fs_arc > 0.0 and flat_err <= PED_STATIC_LAT_MAX then
                              in_corr = true
                            else
                              -- and at half of it, catches people who cross earlier
                              local th = t_pred * 0.5
                              local hdx = (px + pvx * th) - bx
                              local hdy = (py + pvy * th) - by
                              local hlon = hdx * fx + hdy * fy
                              local hlat = hdx * rx + hdy * ry
                              local hs_arc, hlat_err = project_curved_corridor(
                                hlat, hlon, rx, ry, fx, fy, kappa, radius_r, r_front, ang0
                              )
                              if hs_arc > 0.0 and hlat_err <= PED_STATIC_LAT_MAX then
                                in_corr = true
                              end
                            end
                          end
                          if not in_corr then why = "lat_out" end
                        end

                        if in_corr then
                          why = "pass"
                          if ttc_est < min_ttc then
                            min_ttc     = ttc_est
                            min_kind    = 2
                            min_dist    = gap
                            min_v_close = v_close
                          end
                        end
                      end
                    end
                  end
                end
              else
                why = "range"
              end
            end
          end

          if in_dbg_box and s_fwd < dbg_d then
            dbg_d      = s_fwd
            dbg_state  = p.state
            dbg_aboard = p.aboard
            dbg_lon    = s_fwd
            dbg_lat    = lat
            dbg_dz     = dz
            dbg_vp     = math_sqrt(pvx * pvx + pvy * pvy)
            dbg_why    = why
          end
        end
      end

      -- clean the people cache every ~5 s
      ped_prune_tick = ped_prune_tick + 1
      if ped_prune_tick >= 75 then
        ped_prune_tick = 0
        for pid, g in pairs(ped_seen_gen) do
          if ped_gen - g > 30 then
            ped_px[pid]       = nil
            ped_py[pid]       = nil
            ped_pt[pid]       = nil
            ped_vx[pid]       = nil
            ped_vy[pid]       = nil
            ped_seen_gen[pid] = nil
          end
        end
      end
    end
  end

  -- decide the stage from distance and time to collision
  local steer_ratio = abs_steer_deg / steer_max
  local phys_brake_key = is_driver_brake_key_down()
  -- while stage 3 is active the brake pedal does not cancel it
  -- (taking over during the standstill hold is handled below)
  local brake_override = false
  if not aeb_action_held then
    brake_override = (brake_pedal >= CFG.AEB_DRIVER_BRAKE) or (phys_brake_key and brake_pedal >= 0.48)
  end
  -- a normal slow turn must not cancel, a sudden swerve while braking always does
  local active_evade_swerve = (aeb_engaged or aeb_action_held) and (
    (math_abs(steer_deg - aeb_ext.engage_steer_deg) >= CFG.AEB_EVADE_DELTA_DEG)
    or (steer_rate_dps >= CFG.AEB_EVADE_RATE_DPS and abs_steer_deg >= 14.0)
  )
  local steer_override
  if speed_kmh >= CFG.AEB_EVADE_HIGH_KMH then
    steer_override = (abs_steer_deg >= CFG.AEB_EVADE_DEG)
      or (steer_ratio >= CFG.AEB_EVADE_STEER)
      or (math_abs(steer_input) >= CFG.AEB_EVADE_STEER)
      or active_evade_swerve
  else
    steer_override = (abs_steer_deg >= CFG.AEB_EVADE_LOW_DEG)
      or active_evade_swerve
  end
  local driver_override = brake_override or steer_override

  -- stop distances for this profile
  local d_stop_crit = 0.0
  local d_stop_soft = 0.0
  local d_stop_fcw  = 0.0
  if min_kind > 0 and min_v_close >= 4.0 then
    local v2 = min_v_close * min_v_close
    local ds = aeb_ext.p_dstop_scale
    d_stop_crit = (v2 / (2.0 * CFG.AEB_DECEL_CRIT) + CFG.AEB_LATENCY_CRIT * min_v_close + CFG.AEB_MARGIN_CRIT) * ds
    d_stop_soft = (v2 / (2.0 * CFG.AEB_DECEL_SOFT) + CFG.AEB_LATENCY_SOFT * min_v_close + CFG.AEB_MARGIN_SOFT) * ds
    d_stop_fcw  = d_stop_soft + (0.55 * min_v_close * ds)
  end

  -- raw danger level
  local new_aeb_level = 0
  if aeb_standstill_hold and aeb_mode_active then
    new_aeb_level = 3
  elseif run_fcw_aeb and min_kind > 0 then
    local is_crit = (min_ttc <= aeb_ext.p_ttc_crit)
      or (d_stop_crit > 0.0 and min_dist <= d_stop_crit)
    -- keep stage 3 for the min hold time and until clearly safe
    local is_crit_keep = aeb_action_held and (
      (aeb_s3_elapsed < aeb_ext.p_s3_min_hold)
      or (min_ttc <= aeb_ext.p_ttc_crit_exit)
      or (d_stop_crit > 0.0 and min_dist <= d_stop_crit * aeb_ext.p_s3_dstop_mult)
      or (min_dist < CFG.AEB_CLOSE_HOLD_M and (
        min_v_close > CFG.AEB_S3_CLOSE_VC
        or thr_pedal > 0.15
        or speed_kmh <= CFG.AEB_RELEASE_KMH
      ))
    )
    local is_soft = (min_ttc <= aeb_ext.p_ttc_soft)
      or (d_stop_soft > 0.0 and min_dist <= d_stop_soft)
    local is_soft_keep = aeb_engaged and (
      (min_ttc <= aeb_ext.p_ttc_soft_exit)
      or (d_stop_soft > 0.0 and min_dist <= d_stop_soft * 1.18)
    )
    local is_fcw = (min_ttc <= aeb_ext.p_ttc_fcw)
      or (d_stop_fcw > 0.0 and min_dist <= d_stop_fcw)

    if is_crit or is_crit_keep then
      new_aeb_level = 3
    elseif is_soft or is_soft_keep then
      new_aeb_level = 2
    elseif is_fcw then
      new_aeb_level = 1
    end

    -- no new alarms while parking
    if (not aeb_engaged) and (not aeb_action_held) and speed_kmh < CFG.AEB_ALARM_MIN_KMH then
      new_aeb_level = 0
    end

    -- people at low speed: 2 frames to confirm, at walking speed only the warning
    if min_kind == 2 and new_aeb_level >= 1 then
      aeb_ext.ped_confirm = aeb_ext.ped_confirm + 1
      if (not aeb_engaged) and (not aeb_action_held) and speed_kmh < CFG.PED_LOW_SPD_KMH then
        if aeb_ext.ped_confirm < 2 then
          new_aeb_level = 0
        elseif speed_kmh < CFG.AEB_LOW_S3_MIN_KMH and new_aeb_level > 1 then
          new_aeb_level = 1
        end
      end
    else
      aeb_ext.ped_confirm = 0
    end
  else
    aeb_ext.ped_confirm = 0
  end

  -- debug line if a person is ahead but we did not brake
  if want_ped_dbg and dbg_d < 99.0 and (new_aeb_level == 0 or min_kind ~= 2) then
    local reason_str = dbg_why or "none"
    if reason_str == "pass" then
      if min_kind ~= 2 and min_kind ~= 0 then
        reason_str = "beaten_veh"
      elseif speed_kmh < CFG.PED_LOW_SPD_KMH then
        reason_str = "low_spd_confirm"
      end
    end
    trace_log(str_fmt(
      "PED_DBG state=%s aboard=%s lon=%.1fm lat=%.2fm dz=%.2fm vp=%.1f why=%s",
      tostring(dbg_state), tostring(dbg_aboard), dbg_lon, dbg_lat, dbg_dz, dbg_vp, reason_str
    ))
    tr.ped_dbg_cd = 1.0
  end

  -- remember the closest distance for the hold times
  if new_aeb_level >= 2 and min_kind > 0 and min_dist < 90.0 then
    aeb_last_close_dist     = min_dist
    aeb_clear_hold_t        = 0.0
    aeb_ext.s2_clear_hold_t = 0.0
  end

  -- first the release / standstill logic
  local skip_engage = false
  if aeb_engaged or aeb_action_held then
    if aeb_action_held then
      aeb_s3_elapsed = aeb_s3_elapsed + dt
    end

    -- 1) driver or system cancel, lets go at once
    local hard_rel = nil
    if steer_override then
      hard_rel = "steer_evade"
    elseif is_reverse then
      hard_rel = "reverse"
    elseif (not aeb_mode_active) or (not CFG.ENABLE_AEB) then
      hard_rel = "mode_off"
    elseif brake_override then
      hard_rel = "driver_brake"
    elseif aeb_action_held and aeb_s3_elapsed >= CFG.AEB_MAX_S3_SEC then
      hard_rel = "s3_timeout"
    end

    if hard_rel ~= nil then
      aeb_release_cruise(hard_rel, speed_kmh, brake_pedal, steer_deg)
      skip_engage = true
    elseif aeb_standstill_hold then
      -- 2) standstill hold
      aeb_hold_timer = aeb_hold_timer - dt
      if thr_pedal < 0.08 then
        aeb_hold_thr_was_down = false
      end
      local hold_drv_thr = (not aeb_hold_thr_was_down) and (thr_pedal > 0.15)
      local hold_drv_brk = (aeb_s3_mode ~= "action_brake") and ((brake_pedal >= 0.20) or phys_brake_key)
        or (aeb_s3_mode == "action_brake" and phys_brake_key)
      if aeb_hold_timer <= 0.0 then
        aeb_release_cruise("hold_timeout", speed_kmh, brake_pedal, steer_deg)
        new_aeb_level = 0
        skip_engage = true
      elseif hold_drv_brk then
        aeb_release_cruise("hold_driver_brake", speed_kmh, brake_pedal, steer_deg)
        new_aeb_level = 0
        skip_engage = true
      elseif hold_drv_thr then
        aeb_release_cruise("hold_driver_throttle", speed_kmh, brake_pedal, steer_deg)
        new_aeb_level = 0
        skip_engage = true
      else
        new_aeb_level = 3
      end
    else
      -- 3) braking: cruise must be released below 6 km/h
      if aeb_engaged and speed_kmh <= CFG.AEB_RELEASE_KMH then
        aeb_release_cruise_only("speed<=6", speed_kmh, brake_pedal, steer_deg)
        -- also end stage 3 if nothing is close, else hold to a full stop
        if aeb_action_held and (aeb_last_close_dist >= CFG.AEB_CLOSE_HOLD_M) and (new_aeb_level < 2) then
          aeb_release_cruise("speed<=6", speed_kmh, brake_pedal, steer_deg)
        end
      end

      -- 4) stopped: switch to the standstill hold
      if aeb_action_held and speed_kmh <= CFG.AEB_FULL_STOP_KMH then
        aeb_release_cruise_only("full_stop", speed_kmh, brake_pedal, steer_deg)
        aeb_standstill_hold   = true
        aeb_hold_timer        = CFG.AEB_STANDSTILL_S
        aeb_hold_thr_was_down = (thr_pedal > 0.12)
        aeb_clear_hold_t      = 0.0
        new_aeb_level         = 3
        if aeb_s3_mode == "pneumatic_retarder" then
          sync_s3_apply_table(true)
        end
        if CFG.TEST_TRACE then
          trace_log(str_fmt(
            "AEB_HOLD_ON v=%.1fkm/h dist=%.1fm thr_down=%d hold=%.1fs",
            speed_kmh, aeb_last_close_dist, aeb_hold_thr_was_down and 1 or 0, CFG.AEB_STANDSTILL_S
          ))
        end
      elseif aeb_engaged or aeb_action_held then
        -- 5) target lost: short holds
        if new_aeb_level < 2 then
          if aeb_action_held and aeb_last_close_dist < CFG.AEB_CLOSE_HOLD_M then
            if aeb_clear_hold_t <= 0.0 then
              aeb_clear_hold_t = CFG.AEB_CLEAR_HOLD_S
            else
              aeb_clear_hold_t = aeb_clear_hold_t - dt
            end
            if aeb_clear_hold_t > 0.0 then
              -- dont let go just before contact
              new_aeb_level = 3
            else
              aeb_release_cruise("clear_hold_end", speed_kmh, brake_pedal, steer_deg)
            end
          elseif aeb_engaged and (not aeb_action_held)
              and speed_kmh > CFG.AEB_RELEASE_KMH
              and (min_kind == 0 or aeb_last_close_dist < CFG.AEB_CLOSE_HOLD_M) then
            if aeb_ext.s2_clear_hold_t <= 0.0 then
              aeb_ext.s2_clear_hold_t = CFG.AEB_S2_CLEAR_HOLD_S
            else
              aeb_ext.s2_clear_hold_t = aeb_ext.s2_clear_hold_t - dt
            end
            if aeb_ext.s2_clear_hold_t > 0.0 then
              -- no jumping 2 -> 0 -> 2
              new_aeb_level = 2
            else
              aeb_release_cruise("clear", speed_kmh, brake_pedal, steer_deg)
            end
          else
            aeb_release_cruise("clear", speed_kmh, brake_pedal, steer_deg)
          end
        elseif aeb_action_held and new_aeb_level < 3 then
          -- leave stage 3 only when it is clearly over
          if speed_kmh > CFG.AEB_RELEASE_KMH then
            aeb_release_stage3("hysteresis", speed_kmh, brake_pedal, steer_deg)
          else
            new_aeb_level = 3
          end
        end
      end
    end
  end

  if CFG.TEST_TRACE and new_aeb_level ~= st_aeb_level then
    local k_str = (min_kind == 1 and "veh") or (min_kind == 2 and "ped") or (min_kind == 3 and "bus_t") or "none"
    trace_log(str_fmt(
      "AEB_LVL %d->%d v=%.1fkm/h ttc=%.2fs dist=%.1fm dstop=%.1fm tgt=%s",
      st_aeb_level, new_aeb_level, speed_kmh,
      (new_aeb_level > 0 and min_kind > 0) and min_ttc or 0.0,
      (new_aeb_level > 0 and min_kind > 0) and min_dist or 0.0,
      d_stop_crit,
      k_str
    ))
  end

  -- start stage 2 or 3
  if (not skip_engage) and (not aeb_standstill_hold) and new_aeb_level >= 2 and aeb_mode_active and CFG.ENABLE_AEB and (not driver_override) and (not is_reverse) then
    if aeb_engaged or aeb_action_held then
      -- only touch the cruise if we started it
      if aeb_engaged and speed_kmh > CFG.AEB_RELEASE_KMH then
        local ok_cr, cur_cr = pcall(omsi.bus.cruise)
        if not ok_cr or cur_cr == nil or cur_cr > (CFG.AEB_CRUISE_KMH + 0.5) then
          aeb_engage_cruise(speed_kmh, min_ttc, min_dist, min_kind, steer_deg)
        end
      end
      if new_aeb_level == 3 then
        aeb_engage_stage3(speed_kmh, min_ttc, min_dist, d_stop_crit, min_kind)
      end
    elseif speed_kmh >= CFG.AEB_MIN_SPEED then
      -- from 15 km/h: stage 2, plus stage 3 if needed
      aeb_ext.engage_steer_deg = steer_deg
      aeb_engage_cruise(speed_kmh, min_ttc, min_dist, min_kind, steer_deg)
      if new_aeb_level == 3 then
        aeb_engage_stage3(speed_kmh, min_ttc, min_dist, d_stop_crit, min_kind)
      end
    elseif new_aeb_level == 3
        and speed_kmh >= CFG.AEB_LOW_S3_MIN_KMH
        and min_kind > 0
        and min_ttc <= aeb_ext.p_ttc_crit
        and min_dist <= aeb_ext.p_low_s3_dist then
      -- 8..15 km/h: straight to stage 3, no cruise
      aeb_ext.engage_steer_deg = steer_deg
      aeb_last_close_dist      = min_dist
      aeb_engage_stage3(speed_kmh, min_ttc, min_dist, d_stop_crit, min_kind)
    end
  end

  -- debug: deceleration every 0.5 s
  if CFG.TEST_TRACE and (aeb_engaged or aeb_action_held) then
    tr.aeb_decel_acc = tr.aeb_decel_acc + dt
    if tr.aeb_decel_acc >= 0.50 then
      local dv_ms2 = 0.0
      if tr.aeb_prev_v ~= nil then
        dv_ms2 = ((speed_kmh - tr.aeb_prev_v) * KMH_TO_MS) / tr.aeb_decel_acc
      end
      local ok_ac, _ax0, ay0 = pcall(omsi.bus.acceleration)
      local lon_ms2 = (ok_ac and finite(ay0)) or 0.0
      trace_log(str_fmt(
        "AEB_DECEL s3=%d hold=%d v=%.1fkm/h thr=%.2f brk=%.2f dv=%.2fm/s2 along=%.2fm/s2 ttc=%.2fs dist=%.1fm",
        aeb_action_held and 1 or 0, aeb_standstill_hold and 1 or 0,
        speed_kmh, thr_pedal, brake_pedal, dv_ms2, lon_ms2, min_ttc, min_dist
      ))
      tr.aeb_prev_v    = speed_kmh
      tr.aeb_decel_acc = 0.0
    end
  end

  -- sounds, the alarm stops once the bus stands
  if new_aeb_level == 3 and (not aeb_standstill_hold) then
    if snd_fcw_id ~= nil then snd_fcw_id = stop_sound_id(snd_fcw_id) end
    if cd_aeb <= 0.0 then
      snd_aeb_id = play_wav(CFG.WAV_AEB, CFG.VOL_AEB)
      cd_aeb = CFG.CD_AEB
    end
  elseif new_aeb_level == 2 or new_aeb_level == 1 then
    if snd_aeb_id ~= nil then snd_aeb_id = stop_sound_id(snd_aeb_id) end
    if CFG.ENABLE_FCW and cd_fcw <= 0.0 then
      snd_fcw_id = play_wav(CFG.WAV_FCW, CFG.VOL_FCW)
      cd_fcw = CFG.CD_FCW
    end
  else
    if snd_aeb_id ~= nil then snd_aeb_id = stop_sound_id(snd_aeb_id) end
    if snd_fcw_id ~= nil then snd_fcw_id = stop_sound_id(snd_fcw_id) end
  end

  st_aeb_level = new_aeb_level
  st_aeb_ttc   = min_ttc
  st_aeb_kind  = min_kind

  -- -- module 2: blind spot + tail swing --
  local bs_l = 0
  local bs_r = 0
  aeb_ext.tail_l, aeb_ext.tail_r = 0, 0

  if run_bs then
    local turn_left_hi  = (indicator == "left")  or (indicator == "hazard") or (steer_deg < -CFG.BS_PRIORITY_DEG)
    local turn_right_hi = (indicator == "right") or (indicator == "hazard") or (steer_deg >  CFG.BS_PRIORITY_DEG)
    local moving        = (abs_speed > 2.0)

    -- read the last body part of an articulated bus
    local has_tail = false
    local tx, ty, tz, trx, try_, tfx, tfy
    local tail_front, tail_rear = aeb_ext.tail_extent(veh_trailers)
    if veh_trailers >= 1 then
      local ok_tbf, a, b, c, d, e, _f, g, h = pcall(omsi.body_frame, veh_trailers)
      if ok_tbf and finite(a) ~= nil and finite(g) ~= nil then
        has_tail = true
        tx, ty, tz, trx, try_, tfx, tfy = a, b, c, d, e, g, h
      end
    end

    local lat_inner = HALF_BUS_W - 0.15
    local lat_outer = HALF_BUS_W + CFG.BS_LAT_DEPTH
    local front_lon_min = veh_rear_y - 1.2
    local front_lon_max = veh_front_y + 1.0
    local tail_lon_min  = tail_rear - 1.6
    local tail_lon_max  = tail_front + 0.6

    -- 2a. vehicles
    if veh_list ~= nil then
      local n_veh = #veh_list
      for i = 1, n_veh do
        local v = veh_list[i]
        local vx0 = v.x
        local vy0 = v.y
        if vx0 ~= nil and vy0 ~= nil then
          local vz0 = v.z or bz
          if math_abs(vz0 - bz) <= CFG.ELEV_TOL_VEH then
            local dx = vx0 - bx
            local dy = vy0 - by
            local d2 = dx * dx + dy * dy
            if d2 <= BS_VEH_RANGE_SQ and d2 > 0.25 then
              -- same box as the brake uses
              local bb = v.bounding_box
              local half_vw = (bb and bb.width) and (bb.width * 0.5) or 1.0
              local half_vl = (bb and bb.length) and (bb.length * 0.5) or 2.2
              local h_rad = ((bb and bb.heading) or v.heading or 0.0) * DEG2RAD
              local bfx = math_sin(h_rad)
              local bfy = math_cos(h_rad)
              local bcx = bb and bb.cx or 0.0
              local bcy = bb and bb.cy or 0.0
              dx = dx + bcx * bfy + bcy * bfx
              dy = dy - bcx * bfx + bcy * bfy

              -- next to the front part
              local gap, side = aeb_ext.side_gap(
                dx * rx + dy * ry, dx * fx + dy * fy, bfx * rx + bfy * ry, bfx * fx + bfy * fy,
                half_vw, half_vl, front_lon_min, front_lon_max
              )
              if gap ~= nil and gap <= CFG.BS_LAT_DEPTH then
                if side < 0 then
                  local lvl = (turn_left_hi or (moving and gap < CFG.BS_CRIT_GAP)) and 2 or 1
                  if lvl > bs_l then bs_l = lvl end
                else
                  local lvl = (turn_right_hi or (moving and gap < CFG.BS_CRIT_GAP)) and 2 or 1
                  if lvl > bs_r then bs_r = lvl end
                end
              end

              -- next to the rear part
              if has_tail and (bs_l < 2 or bs_r < 2) then
                local tdx = dx + bx - tx
                local tdy = dy + by - ty
                local tgap, tside = aeb_ext.side_gap(
                  tdx * trx + tdy * try_, tdx * tfx + tdy * tfy, bfx * trx + bfy * try_, bfx * tfx + bfy * tfy,
                  half_vw, half_vl, tail_lon_min, tail_lon_max
                )
                if tgap ~= nil and tgap <= CFG.BS_LAT_DEPTH + 0.25 then
                  if tside < 0 then
                    local lvl = (turn_left_hi or (moving and tgap < CFG.BS_CRIT_GAP)) and 2 or 1
                    if lvl > aeb_ext.tail_l then aeb_ext.tail_l = lvl end
                    if lvl > bs_l then bs_l = lvl end
                  else
                    local lvl = (turn_right_hi or (moving and tgap < CFG.BS_CRIT_GAP)) and 2 or 1
                    if lvl > aeb_ext.tail_r then aeb_ext.tail_r = lvl end
                    if lvl > bs_r then bs_r = lvl end
                  end
                end
              end
            end
          end
        end
      end
    end

    -- 2b. people
    if ped_list ~= nil and (bs_l < 2 or bs_r < 2) then
      local n_ped = #ped_list
      for i = 1, n_ped do
        local p = ped_list[i]
        if p.aboard == false and p.x ~= nil and p.y ~= nil and not aeb_ext.is_stop_ped(p) then
          local pz = p.z or bz
          if math_abs(pz - bz) <= CFG.ELEV_TOL_PED then
            local dx = p.x - bx
            local dy = p.y - by
            local d2 = dx * dx + dy * dy
            if d2 <= BS_PED_RANGE_SQ and d2 > 0.16 then
              local lon0 = dx * fx + dy * fy
              local lat0 = dx * rx + dy * ry
              if lon0 >= front_lon_min and lon0 <= front_lon_max then
                local alat = math_abs(lat0)
                if alat >= lat_inner and alat <= lat_outer then
                  local gap = alat - HALF_BUS_W
                  if lat0 < 0.0 then
                    local lvl = (turn_left_hi or (moving and gap < CFG.BS_CRIT_GAP)) and 2 or 1
                    if lvl > bs_l then bs_l = lvl end
                  else
                    local lvl = (turn_right_hi or (moving and gap < CFG.BS_CRIT_GAP)) and 2 or 1
                    if lvl > bs_r then bs_r = lvl end
                  end
                end
              end

              if has_tail and (bs_l < 2 or bs_r < 2) then
                local tdx = p.x - tx
                local tdy = p.y - ty
                local tlon = tdx * tfx + tdy * tfy
                local tlat = tdx * trx + tdy * try_
                if tlon >= tail_lon_min and tlon <= tail_lon_max then
                  local alat = math_abs(tlat)
                  if alat >= lat_inner and alat <= (lat_outer + 0.25) then
                    local gap = alat - HALF_BUS_W
                    if tlat < 0.0 then
                      local lvl = (turn_left_hi or (moving and gap < CFG.BS_CRIT_GAP)) and 2 or 1
                      if lvl > aeb_ext.tail_l then aeb_ext.tail_l = lvl end
                      if lvl > bs_l then bs_l = lvl end
                    else
                      local lvl = (turn_right_hi or (moving and gap < CFG.BS_CRIT_GAP)) and 2 or 1
                      if lvl > aeb_ext.tail_r then aeb_ext.tail_r = lvl end
                      if lvl > bs_r then bs_r = lvl end
                    end
                  end
                end
              end
            end
          end
        end
      end
    end

    -- 2c. hook for fixed obstacles
    local hook_l, hook_r = check_static_obstacles_hook(bx, by, bz, rx, ry, fx, fy, veh_trailers)
    if hook_l > bs_l then bs_l = hook_l end
    if hook_r > bs_r then bs_r = hook_r end

    -- no sound when standing without indicator
    local bs_audio_allowed = (abs_speed >= CFG.BS_AUDIO_MIN_SPD) or (indicator ~= "off")
    if not bs_audio_allowed then
      if bs_l == 2 then bs_l = 1 end
      if bs_r == 2 then bs_r = 1 end
      aeb_ext.tail_l = math.min(aeb_ext.tail_l, 1)
      aeb_ext.tail_r = math.min(aeb_ext.tail_r, 1)
    end

    -- left/right sounds, not while the alarm runs
    if new_aeb_level < 3 and bs_audio_allowed then
      if bs_l == 2 and cd_bs_l <= 0.0 then
        snd_bs_l_id = play_wav(CFG.WAV_BS_LEFT, CFG.VOL_BS)
        cd_bs_l = CFG.CD_BS
      end
      if bs_r == 2 and cd_bs_r <= 0.0 then
        snd_bs_r_id = play_wav(CFG.WAV_BS_RIGHT, CFG.VOL_BS)
        cd_bs_r = CFG.CD_BS
      end
    end
  end

  if CFG.TEST_TRACE then
    if bs_l > st_bs_left and bs_l >= 1 then
      trace_log(str_fmt("BS side=LEFT lvl=%d v=%.1fkm/h ind=%s steer=%.1fdeg", bs_l, abs_speed, indicator, steer_deg))
    end
    if bs_r > st_bs_right and bs_r >= 1 then
      trace_log(str_fmt("BS side=RIGHT lvl=%d v=%.1fkm/h ind=%s steer=%.1fdeg", bs_r, abs_speed, indicator, steer_deg))
    end
  end

  st_bs_left  = bs_l
  st_bs_right = bs_r

  -- -- module 3: lane, 3 probes --
  local ldw_state = 0
  if run_ldw then
    if ldw_ind_grace > 0.0 then
      -- quiet because of the indicator
      ldw_state = 2
    elseif abs_steer_deg > CFG.LDW_MAX_STEER_DEG then
      ldw_state = 1 -- turning
    else
      local ok_lc, lc = pcall(omsi.map.lane, bx, by)
      if not ok_lc or type(lc) ~= "table" or finite(lc.distance) == nil or lc.distance > CFG.LDW_MAX_LANE_DIST then
        ldw_state = 1 -- no lane here
      elseif lc.distance > CFG.LDW_MAX_VALID_M then
        -- right on the line, cant tell the direction
        ldw_state = 1
      elseif lc.distance <= CFG.LDW_THRESHOLD_M then
        ldw_state = 2 -- inside the lane
      else
        -- probe left and right of the center
        local off = CFG.LDW_PROBE_OFFSET
        local ok_lr, lr = pcall(omsi.map.lane, bx + rx * off, by + ry * off)
        local ok_ll, ll = pcall(omsi.map.lane, bx - rx * off, by - ry * off)

        local dr = (ok_lr and type(lr) == "table" and finite(lr.distance)) or nil
        local dl = (ok_ll and type(ll) == "table" and finite(ll.distance)) or nil

        local r_same = (dr ~= nil and lr.index == lc.index)
        local l_same = (dl ~= nil and ll.index == lc.index)

        if r_same and l_same then
          -- both probes are in our lane, direction is clear
          if dr > dl + 0.04 then
            ldw_state = 4 -- over to the right
          elseif dl > dr + 0.04 then
            ldw_state = 3 -- over to the left
          else
            ldw_state = 2
          end
        else
          -- one probe jumped to the next lane: keep the old warning, never make up a new one
          if st_ldw_state == 3 or st_ldw_state == 4 then
            ldw_state = st_ldw_state
          else
            ldw_state = 1
          end
        end

        if ldw_state == 3 then
          if new_aeb_level == 0 and cd_ldw_l <= 0.0 then
            snd_ldw_l_id = play_wav(CFG.WAV_LDW_LEFT, CFG.VOL_LDW)
            cd_ldw_l = CFG.CD_LDW
          end
        elseif ldw_state == 4 then
          if new_aeb_level == 0 and cd_ldw_r <= 0.0 then
            snd_ldw_r_id = play_wav(CFG.WAV_LDW_RIGHT, CFG.VOL_LDW)
            cd_ldw_r = CFG.CD_LDW
          end
        end

        if CFG.TEST_TRACE and (ldw_state == 3 or ldw_state == 4) and ldw_state ~= st_ldw_state then
          local d_dir = (ldw_state == 3) and "LEFT" or "RIGHT"
          local dr_v = dr or -1.0
          local dl_v = dl or -1.0
          local diff_v = (dr ~= nil and dl ~= nil) and (dr - dl) or 0.0
          trace_log(str_fmt(
            "LDW dir=%s v=%.1fkm/h c=%.2fm r=%.2fm l=%.2fm diff=%+.2fm ind=%s",
            d_dir, speed_kmh, lc.distance, dr_v, dl_v, diff_v, indicator
          ))
        end
      end
    end
  end

  st_ldw_state = ldw_state

  -- led blink phase, only moves while something is active
  do
    local led_fast = aeb_standstill_hold or (st_aeb_level == 3)
    local led_std  = (st_bs_left == 2) or (st_bs_right == 2) or (st_ldw_state == 3) or (st_ldw_state == 4)
    local need_redraw = false

    local cur_fast_sig = st_aeb_level * 1000
      + (aeb_standstill_hold and 100 or 0)
      + st_bs_left * 20
      + st_bs_right * 5
      + st_ldw_state
    if cur_fast_sig ~= aeb_ext.led_fast_sig then
      aeb_ext.led_fast_sig = cur_fast_sig
      if led_fast or led_std or st_aeb_level >= 1 then
        need_redraw = true
      end
    end

    if led_fast or led_std then
      local hp = led_fast and CFG.LED.PULSE_S3_S or CFG.LED.PULSE_STD_S
      aeb_ext.led_blink_acc = aeb_ext.led_blink_acc + CFG.DT_FAST
      if aeb_ext.led_blink_acc >= hp then
        aeb_ext.led_blink_acc = aeb_ext.led_blink_acc - hp
        if aeb_ext.led_blink_acc >= hp then
          aeb_ext.led_blink_acc = 0.0
        end
        aeb_ext.led_blink_on = not aeb_ext.led_blink_on
        need_redraw = true
      end
    elseif aeb_ext.led_blink_on or aeb_ext.led_blink_acc > 0.0 then
      aeb_ext.led_blink_acc = 0.0
      aeb_ext.led_blink_on  = false
      need_redraw = true
    end

    if need_redraw and aeb_ext.render_hud ~= nil then
      aeb_ext.render_hud()
    end
  end
end

-- ---- 10 Hz loop: module 5, guide lines ----
-- only below 22 km/h or in reverse, above that they are cleared once
local function ground_z_at(wx, wy, fallback_z)
  if omsi and type(omsi.map) == "table" and type(omsi.map.ground) == "function" then
    local ok, gz = pcall(omsi.map.ground, wx, wy)
    if ok and finite(gz) ~= nil and math_abs(gz - fallback_z) < 4.5 then
      return gz + CFG.AR_GROUND_OFFSET
    end
  end
  return fallback_z + CFG.AR_GROUND_OFFSET
end

-- set rgba of a line
local function set_color4(col, r, g, b, a)
  col[1] = r
  col[2] = g
  col[3] = b
  col[4] = a
end

-- color by bend angle, green -> yellow -> red
local function set_artic_color(col, abs_deg)
  if abs_deg <= 18.0 then
    set_color4(col, 0.16, 0.86, 0.50, 0.88)
  elseif abs_deg <= 34.0 then
    local t = (abs_deg - 18.0) / 16.0
    set_color4(col, 0.16 + 0.82 * t, 0.86 - 0.06 * t, 0.50 - 0.36 * t, 0.90)
  else
    local t = clamp((abs_deg - 34.0) / 16.0, 0.0, 1.0)
    set_color4(col, 0.98, 0.80 - 0.58 * t, 0.14 + 0.06 * t, 0.94)
  end
end

-- points of a turning arc into the buffer
local function fill_ackermann_arc(
  slot,
  bx, by, bz, rx, ry, fx, fy,
  start_lat, start_lon,
  kappa, radius_r,
  arc_len, dir_sign
)
  local pts = ar_pts[slot]
  local n = CFG.AR_SAMPLES
  local step_s = arc_len / (n - 1)
  local straight = (math_abs(kappa) < 0.0008)

  local vx0, vy0, r_pt, ang_start, dtheta_step
  if not straight then
    vx0 = start_lat - radius_r
    vy0 = start_lon - veh_rear_axle_y
    r_pt = math_sqrt(vx0 * vx0 + vy0 * vy0)
    if r_pt < 0.15 then
      straight = true
    else
      ang_start = math_atan2(vy0, vx0)
      local ref_r = math_abs(radius_r)
      if ref_r < 2.5 then ref_r = 2.5 end
      local ang_sign = (radius_r > 0.0) and -1.0 or 1.0
      dtheta_step = (step_s / ref_r) * ang_sign * dir_sign
    end
  end

  local idx = 1
  for i = 0, n - 1 do
    local llat, llon
    if straight then
      llat = start_lat
      llon = start_lon + dir_sign * (i * step_s)
    else
      local a = ang_start + i * dtheta_step
      llat = radius_r + r_pt * math_cos(a)
      llon = veh_rear_axle_y + r_pt * math_sin(a)
    end
    local wx = bx + llat * rx + llon * fx
    local wy = by + llat * ry + llon * fy
    pts[idx]     = wx
    pts[idx + 1] = wy
    pts[idx + 2] = ground_z_at(wx, wy, bz)
    idx = idx + 3
  end
end

-- side line of a rear part
local function fill_section_flank(slot, sx, sy, sz, srx, sry, sfx, sfy, lat_x, lon_start, lon_end)
  local pts = ar_pts[slot]
  local n = CFG.AR_SAMPLES
  local step = (lon_end - lon_start) / (n - 1)
  local idx = 1
  for i = 0, n - 1 do
    local llon = lon_start + i * step
    local wx = sx + lat_x * srx + llon * sfx
    local wy = sy + lat_x * sry + llon * sfy
    pts[idx]     = wx
    pts[idx + 1] = wy
    pts[idx + 2] = ground_z_at(wx, wy, sz)
    idx = idx + 3
  end
end

-- bar between two line ends
local function fill_crossbar(slot, x1, y1, x2, y2, ref_z)
  local pts = ar_pts[slot]
  local idx = 1
  for i = 0, 4 do
    local t = i * 0.25
    local wx = x1 + (x2 - x1) * t
    local wy = y1 + (y2 - y1) * t
    pts[idx]     = wx
    pts[idx + 1] = wy
    pts[idx + 2] = ground_z_at(wx, wy, ref_z)
    idx = idx + 3
  end
end

-- send one line to the game
local function commit_ar_cable(slot)
  if not perm.ui or not omsi or type(omsi.cable) ~= "table" or type(omsi.cable.set) ~= "function" then
    return
  end
  pcall(omsi.cable.set, AR_IDS[slot], ar_pts[slot], ar_opts[slot])
  ar_used[slot] = true
  ar_cables_drawn = true
  if CFG.TEST_TRACE then
    tr.cab_set_cnt = tr.cab_set_cnt + 1
  end
end

-- remove one line
local function remove_unused_ar_cable(slot)
  if ar_used[slot] then
    ar_used[slot] = false
    if perm.ui and omsi and type(omsi.cable) == "table" and type(omsi.cable.remove) == "function" then
      pcall(omsi.cable.remove, AR_IDS[slot])
    end
  end
end

-- main guide line tick
local function tick_ar()
  if not aegis_enabled or not CFG.ENABLE_AR_GUIDE or not perm.ui then
    st_ar_active = false
    clear_ar_cables()
    return
  end

  local ok_v, in_bus = pcall(omsi.has_vehicle)
  if not ok_v or in_bus ~= true then
    st_ar_active = false
    clear_ar_cables()
    return
  end

  local ok_vel, speed_kmh = pcall(omsi.bus.velocity)
  speed_kmh = (ok_vel and finite(speed_kmh)) or 0.0
  local abs_speed = math_abs(speed_kmh)

  local ok_g, gear = pcall(omsi.bus.gear)
  local is_reverse = aeb_ext.is_reverse(ok_g and gear, speed_kmh, -0.3)

  -- fast forward: clear once and sleep
  if (not is_reverse) and (abs_speed >= CFG.AR_MAX_SPEED) then
    st_ar_active = false
    st_artic_deg = 0.0
    clear_ar_cables()
    return
  end

  local ok_bf, bx, by, bz, rx, ry, _rz, fx, fy = pcall(omsi.body_frame, 0)
  if not ok_bf or finite(bx) == nil or finite(fx) == nil then
    st_ar_active = false
    clear_ar_cables()
    return
  end

  local ok_st, steer_deg = pcall(omsi.bus.steering_angle)
  steer_deg = (ok_st and finite(steer_deg)) or 0.0
  local delta_rad = clamp(steer_deg * DEG2RAD, -1.15, 1.15)
  local kappa = math_tan(delta_rad) / veh_wheelbase
  local radius_r = (math_abs(kappa) >= 0.0008) and (1.0 / kappa) or 0.0

  local dir_sign = is_reverse and -1.0 or 1.0
  local arc_len  = is_reverse and CFG.AR_ARC_LEN_REV or CFG.AR_ARC_LEN_FWD
  local start_lon_front = is_reverse and veh_rear_y or veh_front_y

  -- 1 and 2: corner arcs, front or rear in reverse
  fill_ackermann_arc(1, bx, by, bz, rx, ry, fx, fy, -HALF_BUS_W, start_lon_front, kappa, radius_r, arc_len, dir_sign)
  fill_ackermann_arc(2, bx, by, bz, rx, ry, fx, fy,  HALF_BUS_W, start_lon_front, kappa, radius_r, arc_len, dir_sign)

  -- color by danger
  if st_aeb_level >= 2 then
    set_color4(ar_opts[1].color, 0.96, 0.20, 0.22, 0.94)
    set_color4(ar_opts[2].color, 0.96, 0.20, 0.22, 0.94)
  else
    if st_bs_left == 2 then
      set_color4(ar_opts[1].color, 0.96, 0.22, 0.22, 0.94)
    elseif st_bs_left == 1 then
      set_color4(ar_opts[1].color, 0.98, 0.76, 0.14, 0.90)
    elseif is_reverse then
      set_color4(ar_opts[1].color, 0.98, 0.72, 0.16, 0.88)
    else
      set_color4(ar_opts[1].color, 0.18, 0.85, 0.62, 0.84)
    end

    if st_bs_right == 2 then
      set_color4(ar_opts[2].color, 0.96, 0.22, 0.22, 0.94)
    elseif st_bs_right == 1 then
      set_color4(ar_opts[2].color, 0.98, 0.76, 0.14, 0.90)
    elseif is_reverse then
      set_color4(ar_opts[2].color, 0.98, 0.72, 0.16, 0.88)
    else
      set_color4(ar_opts[2].color, 0.18, 0.85, 0.62, 0.84)
    end
  end
  commit_ar_cable(1)
  commit_ar_cable(2)

  -- 7: end bar
  local end_i = (CFG.AR_SAMPLES - 1) * 3 + 1
  fill_crossbar(7, ar_pts[1][end_i], ar_pts[1][end_i + 1], ar_pts[2][end_i], ar_pts[2][end_i + 1], bz)
  set_color4(ar_opts[7].color, ar_opts[1].color[1], ar_opts[1].color[2], ar_opts[1].color[3], 0.72)
  commit_ar_cable(7)

  -- 3-6 and 8: tail swing lines
  local max_artic = 0.0
  if veh_trailers >= 1 then
    local prev_fx, prev_fy = fx, fy
    local last_slot_l, last_slot_r, last_sz = nil, nil, bz
    local draw_sections = math_min(veh_trailers, 2)

    for s = 1, draw_sections do
      local ok_sb, sx, sy, sz, srx, sry, _srz, sfx, sfy = pcall(omsi.body_frame, s)
      if ok_sb and finite(sx) ~= nil and finite(sfx) ~= nil then
        -- real bend angle from the forward vectors
        local dot = clamp(prev_fx * sfx + prev_fy * sfy, -1.0, 1.0)
        local cross = prev_fx * sfy - prev_fy * sfx
        local adeg = math_abs(math_atan2(cross, dot) * RAD2DEG)
        if adeg > max_artic then max_artic = adeg end
        prev_fx, prev_fy = sfx, sfy

        -- more bend = more side room drawn
        local swing_pad = HALF_BUS_W + clamp(adeg * 0.009, 0.0, 0.35)
        local sl = (s == 1) and 3 or 5
        local sr = (s == 1) and 4 or 6
        local t_front, t_rear = aeb_ext.tail_extent(s)
        local ext_back = t_rear - (is_reverse and 3.8 or 1.4)

        fill_section_flank(sl, sx, sy, sz, srx, sry, sfx, sfy, -swing_pad, t_front, ext_back)
        fill_section_flank(sr, sx, sy, sz, srx, sry, sfx, sfy,  swing_pad, t_front, ext_back)
        set_artic_color(ar_opts[sl].color, adeg)
        set_artic_color(ar_opts[sr].color, adeg)
        if st_bs_left  == 2 then set_color4(ar_opts[sl].color, 0.96, 0.22, 0.22, 0.95) end
        if st_bs_right == 2 then set_color4(ar_opts[sr].color, 0.96, 0.22, 0.22, 0.95) end

        commit_ar_cable(sl)
        commit_ar_cable(sr)
        last_slot_l = sl
        last_slot_r = sr
        last_sz = sz
      end
    end

    if draw_sections < 2 then
      remove_unused_ar_cable(5)
      remove_unused_ar_cable(6)
    end

    -- 8: rear end bar
    if last_slot_l ~= nil and last_slot_r ~= nil then
      fill_crossbar(8, ar_pts[last_slot_l][end_i], ar_pts[last_slot_l][end_i + 1], ar_pts[last_slot_r][end_i], ar_pts[last_slot_r][end_i + 1], last_sz)
      set_artic_color(ar_opts[8].color, max_artic)
      ar_opts[8].color[4] = 0.78
      commit_ar_cable(8)
    else
      remove_unused_ar_cable(8)
    end
  else
    -- solo bus: rear overhang arc
    local tail_arc = is_reverse and 4.0 or 5.5
    local tail_dir = is_reverse and 1.0 or -1.0
    if not is_reverse then
      -- forward turn: where the rear corner sweeps out
      fill_ackermann_arc(3, bx, by, bz, rx, ry, fx, fy, -HALF_BUS_W, veh_rear_y, kappa, radius_r, tail_arc, 1.0)
      fill_ackermann_arc(4, bx, by, bz, rx, ry, fx, fy,  HALF_BUS_W, veh_rear_y, kappa, radius_r, tail_arc, 1.0)
    else
      -- reverse: where the front corner sweeps out
      fill_ackermann_arc(3, bx, by, bz, rx, ry, fx, fy, -HALF_BUS_W, veh_front_y, kappa, radius_r, tail_arc, tail_dir)
      fill_ackermann_arc(4, bx, by, bz, rx, ry, fx, fy,  HALF_BUS_W, veh_front_y, kappa, radius_r, tail_arc, tail_dir)
    end
    local swing_col_r = (math_abs(steer_deg) > 22.0) and 0.96 or 0.35
    local swing_col_g = (math_abs(steer_deg) > 22.0) and 0.74 or 0.76
    local swing_col_b = (math_abs(steer_deg) > 22.0) and 0.16 or 0.94
    set_color4(ar_opts[3].color, swing_col_r, swing_col_g, swing_col_b, 0.68)
    set_color4(ar_opts[4].color, swing_col_r, swing_col_g, swing_col_b, 0.68)
    if st_bs_left  == 2 then set_color4(ar_opts[3].color, 0.96, 0.22, 0.22, 0.92) end
    if st_bs_right == 2 then set_color4(ar_opts[4].color, 0.96, 0.22, 0.22, 0.92) end
    commit_ar_cable(3)
    commit_ar_cable(4)

    remove_unused_ar_cable(5)
    remove_unused_ar_cable(6)
    remove_unused_ar_cable(8)
  end

  st_ar_active = true
  st_artic_deg = max_artic
end

-- ---- 5 Hz loop: green light, slip/comfort and the small hud ----
local function update_glosa(speed_kmh, brake_pedal, is_reverse)
  if not CFG.ENABLE_GLOSA or is_reverse then
    st_glosa_code   = 0
    glosa_pend_code = 0
    glosa_pend_t    = 0.0
    glosa_last_asp  = nil
    return
  end
  local ok_tl, tl = pcall(omsi.traffic.light_ahead, CFG.GLOSA_RANGE)
  if not ok_tl or type(tl) ~= "table" then
    st_glosa_code   = 0
    glosa_pend_code = 0
    glosa_pend_t    = 0.0
    glosa_last_asp  = nil
    return
  end

  local aspect = tl.aspect
  local dist = finite(tl.distance)
  local chg = finite(tl.change_in)
  if aspect == nil or aspect == "dark" or dist == nil then
    st_glosa_code   = 0
    glosa_pend_code = 0
    glosa_pend_t    = 0.0
    glosa_last_asp  = nil
    return
  end

  local v_ms = math_max(speed_kmh, 0.0) * KMH_TO_MS
  local eta = (v_ms > 0.5) and (dist / v_ms) or 999.0
  local dist_i = math_floor(dist + 0.5)
  local chg_i = (chg ~= nil and chg >= 0.0) and math_floor(chg + 0.5) or -1
  local vrec = 0
  local raw_code = 0

  if aspect == "green" then
    if chg ~= nil and chg > 0.0 and speed_kmh >= CFG.GLOSA_COAST_KMH and eta > (chg - 0.5) then
      -- cant make the green, coast early
      raw_code = 2
    else
      raw_code = 1 -- green is reachable
    end
  elseif aspect == "yellow" or aspect == "green_yellow" then
    if dist > 10.0 and speed_kmh >= CFG.GLOSA_COAST_KMH and brake_pedal < 0.05 then
      raw_code = 2 -- turning yellow, off the gas
    else
      raw_code = 4
    end
  elseif aspect == "red" or aspect == "red_yellow" then
    if chg ~= nil and chg > 0.6 and dist > 6.0 then
      local vr = (dist / chg) * MS_TO_KMH
      if vr >= 10.0 and vr <= 55.0 then
        vrec = math_floor(vr + 0.5)
      end
    end
    if aspect == "red" and speed_kmh >= CFG.GLOSA_COAST_KMH and brake_pedal < 0.05 and (chg == nil or eta < (chg - 0.6)) then
      -- coming to a red, coast early
      raw_code = 3
    else
      raw_code = 4 -- waiting at red
    end
  end

  -- keep a new advice 0.85 s before showing it
  local code = raw_code
  local is_same_aspect_toggle = (aspect == glosa_last_asp)
    and (st_glosa_code ~= 0)
    and (raw_code ~= st_glosa_code)
  if is_same_aspect_toggle then
    if glosa_pend_code == raw_code then
      glosa_pend_t = glosa_pend_t + CFG.DT_SLOW
    else
      glosa_pend_code = raw_code
      glosa_pend_t    = CFG.DT_SLOW
    end
    if glosa_pend_t < CFG.GLOSA_DEBOUNCE_S then
      code = st_glosa_code
    else
      glosa_pend_code = 0
      glosa_pend_t    = 0.0
    end
  else
    glosa_pend_code = 0
    glosa_pend_t    = 0.0
  end
  glosa_last_asp = aspect

  if CFG.TEST_TRACE and code ~= st_glosa_code and code >= 1 then
    local g_lbl = (code == 1 and "GREEN_OK") or (code == 2 and "COAST_END") or (code == 3 and "RED_COAST") or "RED_WAIT"
    trace_log(str_fmt(
      "GLOSA %s aspect=%s dist=%dm chg=%ds v=%.1fkm/h rec=%dkm/h",
      g_lbl, tostring(aspect), dist_i, chg_i, speed_kmh, vrec
    ))
  end

  st_glosa_code = code
  st_glosa_dist = dist_i
  st_glosa_sec  = chg_i
  st_glosa_vrec = vrec
end

-- wheel slip and comfort
local function update_asr_and_comfort(abs_speed, throttle_pedal, dt)
  if not CFG.ENABLE_ASR_G then
    st_asr_hold = 0.0
    st_comfort_hold = 0.0
    st_comfort_type = 0
    return
  end

  if st_asr_hold > 0.0 then
    st_asr_hold = st_asr_hold - dt
    if st_asr_hold < 0.0 then st_asr_hold = 0.0 end
  end
  if st_comfort_hold > 0.0 then
    st_comfort_hold = st_comfort_hold - dt
    if st_comfort_hold <= 0.0 then
      st_comfort_hold = 0.0
      st_comfort_type = 0
      st_comfort_g = 0.0
    end
  end

  -- 6a. wheel slip
  if throttle_pedal > 0.10 and (abs_speed >= CFG.ASR_MIN_SPEED or throttle_pedal > 0.25) then
    local ok_w, wheels = pcall(omsi.bus.wheels)
    if ok_w and type(wheels) == "table" then
      local denom = math_max(abs_speed, 5.0)
      local n_w = #wheels
      for i = 1, n_w do
        local w = wheels[i]
        if w.driven == true then
          local rpm = finite(w.rpm)
          local rad = finite(w.radius)
          if rpm ~= nil and rad ~= nil and rad > 0.15 and rad < 1.2 then
            local v_wheel = math_abs(rpm) * rad * RPM_R_TO_KMH
            if v_wheel < 220.0 then
              local slip = v_wheel - abs_speed
              if slip > CFG.ASR_SLIP_KMH and (slip / denom) > CFG.ASR_SLIP_RATIO then
                if CFG.TEST_TRACE and st_asr_hold <= 0.0 then
                  trace_log(str_fmt(
                    "ASR v=%.1fkm/h v_whl=%.1fkm/h slip=+%.1fkm/h ratio=%.2f thr=%.2f",
                    abs_speed, v_wheel, slip, slip / denom, throttle_pedal
                  ))
                end
                st_asr_hold = 1.2
                break
              end
            end
          end
        end
      end
    end
  end

  -- 6b. g-force and jerk
  local ok_a, ax, ay = pcall(omsi.bus.acceleration)
  ax = (ok_a and finite(ax)) or nil
  ay = (ok_a and finite(ay)) or nil

  if ax ~= nil and ay ~= nil and spawn_grace <= 0.0 and abs_speed > 2.5 then
    local lat_g = math_abs(ax) / G_ACCEL
    local lon_g = math_abs(ay) / G_ACCEL
    local jerk_hit = false
    if prev_ax ~= nil and prev_ay ~= nil then
      local jx = (ax - prev_ax) / dt
      local jy = (ay - prev_ay) / dt
      if (jx * jx + jy * jy) >= COMFORT_JERK_SQ then
        jerk_hit = true
      end
    end

    if lon_g >= CFG.COMFORT_LON_G and lon_g >= lat_g then
      st_comfort_type = 1
      st_comfort_g    = lon_g
      st_comfort_hold = 1.8
    elseif lat_g >= CFG.COMFORT_LAT_G then
      st_comfort_type = 2
      st_comfort_g    = lat_g
      st_comfort_hold = 1.8
    elseif jerk_hit then
      local peak_g = math_max(lat_g, lon_g)
      if st_comfort_type == 0 or st_comfort_hold < 0.6 then
        st_comfort_type = 3
        st_comfort_g    = peak_g
        st_comfort_hold = 1.4
      end
    end
  end
  prev_ax = ax
  prev_ay = ay
end

-- draw the hud, only when something changed
local function render_hud_dirty_checked()
  if aeb_ext.hide and aeb_ext.hl > 0.0 then
    if ui_visible then
      ui_visible = false
      pcall(omsi.ui.remove, CFG.PANEL_ID)
    end
    last_ui_sig = nil
    aeb_ext.spec = nil
    return
  end
  if not perm.ui or not omsi or type(omsi.ui) ~= "table" or type(omsi.ui.set) ~= "function" then
    return
  end

  -- bottom led, highest first: stage 3 / hold > stage 2 > warning > slip > green light > idle
  local asr_on = (st_asr_hold > 0.0) and 1 or 0
  local bot_prio = 0
  if aeb_standstill_hold or st_aeb_level == 3 then
    bot_prio = 5
  elseif st_aeb_level == 2 then
    bot_prio = 4
  elseif st_aeb_level == 1 then
    bot_prio = 3
  elseif asr_on == 1 then
    bot_prio = 2
  elseif st_glosa_code == 2 or st_glosa_code == 3 then
    bot_prio = 1
  end

  -- side leds, each side on its own: blind spot danger > lane > idle
  local side_l = (st_bs_left == 2 and 2) or (st_ldw_state == 3 and 1) or 0
  local side_r = (st_bs_right == 2 and 2) or (st_ldw_state == 4 and 1) or 0

  -- blinking only changes the signature while a warning is active
  local any_flash = (st_aeb_level == 1) or (st_aeb_level == 2)
    or (st_glosa_code == 2) or (st_glosa_code == 3)
  local fl = any_flash and (flash_phase and 1 or 0) or 0

  local led_pulsing = (bot_prio == 5) or (side_l > 0) or (side_r > 0)
  local led_fl = (led_pulsing and aeb_ext.led_blink_on) and 1 or 0

  local ttc_10 = (st_aeb_level >= 1) and math_floor(clamp(st_aeb_ttc, 0.0, 9.9) * 10.0 + 0.5) or 0
  local comf_g10 = (st_comfort_type > 0) and math_floor(st_comfort_g * 100.0 + 0.5) or 0
  local artic_i = (st_ar_active and veh_trailers >= 1) and math_floor(st_artic_deg + 0.5) or 0
  local ar_i = st_ar_active and 1 or 0
  local aeb_m = aeb_ext.mode * 100 + aeb_ext.target * 10 + aeb_ext.dist
  local aeb_e = (aeb_standstill_hold and 3) or (aeb_action_held and 2) or (aeb_engaged and 1) or 0

  -- no change = no ui.set at all
  local sig = str_fmt(
    "%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d",
    fl, led_fl, bot_prio, side_l, side_r,
    aeb_m, aeb_e, st_aeb_level, ttc_10, st_aeb_kind,
    st_bs_left, st_bs_right, st_ldw_state,
    st_glosa_code, st_glosa_dist, st_glosa_sec, st_glosa_vrec,
    ar_i, artic_i, asr_on * 100000 + st_comfort_type * 1000 + comf_g10
  )
  if ui_visible and sig == last_ui_sig then
    return
  end
  last_ui_sig = sig

  local flash_hi = (fl == 1)
  local led_hi   = (led_fl == 1)
  local pal      = CFG.LED

  -- bottom led color and glow
  local bot_col  = pal.IDLE_CORE
  local bot_halo = nil
  if bot_prio == 5 then
    bot_col  = led_hi and pal.AEB_S3_HI or pal.AEB_S3_LO
    bot_halo = led_hi and pal.AEB_S3_HALO or pal.AEB_S3_HALO2
  elseif bot_prio == 4 then
    bot_col  = pal.AEB_S2_CORE
    bot_halo = pal.AEB_S2_HALO
  elseif bot_prio == 3 then
    bot_col  = pal.FCW_CORE
    bot_halo = pal.FCW_HALO
  elseif bot_prio == 2 then
    bot_col  = pal.ASR_CORE
    bot_halo = pal.ASR_HALO
  elseif bot_prio == 1 then
    bot_col  = pal.GLOSA_CORE
    bot_halo = pal.GLOSA_HALO
  end

  -- left led
  local side_l_col  = pal.IDLE_CORE
  local side_l_halo = nil
  local bsl_col     = "#64748B"
  local bsl_txt     = T("LEFT")
  if side_l == 2 then
    side_l_col  = led_hi and pal.SIDE_RED_HI or pal.SIDE_RED_LO
    side_l_halo = led_hi and pal.SIDE_RED_HL or pal.SIDE_RED_HL2
    bsl_col     = led_hi and "#F26363" or "#C93B3B"
    bsl_txt     = T("LEFT") .. "!"
  elseif side_l == 1 then
    side_l_col  = led_hi and pal.SIDE_AMB_HI or pal.SIDE_AMB_LO
    side_l_halo = led_hi and pal.SIDE_AMB_HL or pal.SIDE_AMB_HL2
    bsl_col     = led_hi and "#E8A23A" or "#B86F18"
    bsl_txt     = T("LANE")
  elseif st_bs_left == 1 then
    bsl_col     = "#C98D26"
  end

  -- right led
  local side_r_col  = pal.IDLE_CORE
  local side_r_halo = nil
  local bsr_col     = "#64748B"
  local bsr_txt     = T("RIGHT")
  if side_r == 2 then
    side_r_col  = led_hi and pal.SIDE_RED_HI or pal.SIDE_RED_LO
    side_r_halo = led_hi and pal.SIDE_RED_HL or pal.SIDE_RED_HL2
    bsr_col     = led_hi and "#F26363" or "#C93B3B"
    bsr_txt     = T("RIGHT") .. "!"
  elseif side_r == 1 then
    side_r_col  = led_hi and pal.SIDE_AMB_HI or pal.SIDE_AMB_LO
    side_r_halo = led_hi and pal.SIDE_AMB_HL or pal.SIDE_AMB_HL2
    bsr_col     = led_hi and "#E8A23A" or "#B86F18"
    bsr_txt     = T("LANE")
  elseif st_bs_right == 1 then
    bsr_col     = "#C98D26"
  end

  -- brake state and settings label
  local core_icon = (aeb_ext.mode == 3) and "block" or "check_circle"
  local core_col  = (aeb_ext.mode == 1) and "#34D399" or ((aeb_ext.mode == 2) and "#38BDF8" or "#94A3B8")
  local core_bg   = nil
  local core_txt  = (aeb_ext.mode == 1) and T("FULL") or ((aeb_ext.mode == 2) and T("WARN") or T("OFF"))
  local tgt_short = (aeb_ext.target == 1) and T("ALL") or ((aeb_ext.target == 2) and T("PED") or T("VEH"))
  local dst_short = (CFG.DIST_PROFILES[aeb_ext.dist] and T(CFG.DIST_PROFILES[aeb_ext.dist].short)) or T("FAR")
  local prof_txt  = (aeb_ext.mode == 3) and "" or (tgt_short .. "·" .. dst_short)
  local prof_col  = (aeb_ext.target ~= 1) and "#FBBF24" or ((aeb_ext.dist == 4) and "#FB923C" or "#94A3B8")
  if aeb_standstill_hold then
    core_icon = "error"
    core_col  = "#FFFFFF"
    core_bg   = led_hi and pal.AEB_S3_HI or pal.AEB_S3_LO
    core_txt  = T("AEB STOP")
  elseif st_aeb_level == 3 then
    core_icon = "error"
    core_col  = "#FFFFFF"
    core_bg   = led_hi and pal.AEB_S3_HI or pal.AEB_S3_LO
    core_txt  = str_fmt("%s %.1fs", (aeb_engaged or aeb_action_held) and T("AEB BRAKE") or (st_aeb_kind == 2 and T("PEDESTRIAN!") or T("DANGER!")), ttc_10 * 0.1)
  elseif st_aeb_level == 2 then
    core_icon = "warning"
    core_col  = "#FFFFFF"
    core_bg   = flash_hi and "#C93030" or "#7A1F1F"
    core_txt  = str_fmt("%s %.1fs", aeb_engaged and "AEB" or "FCW", ttc_10 * 0.1)
  elseif st_aeb_level == 1 then
    core_icon = "warning"
    core_col  = "#FFFFFF"
    core_bg   = flash_hi and "#C86F1A" or "#7A4210"
    core_txt  = str_fmt("%s %.1fs", st_aeb_kind == 2 and T("PED") or "FCW", ttc_10 * 0.1)
  end

  -- lane text
  local ldw_txt = "LDW"
  local ldw_col = "#FFFFFF38"
  local ldw_wt  = "regular"
  if st_ldw_state == 1 then
    ldw_txt = "LDW STBY"
    ldw_col = "#94A3B8"
  elseif st_ldw_state == 2 then
    ldw_txt = "LDW"
    ldw_col = "#36A852"
    ldw_wt  = "medium"
  elseif st_ldw_state == 3 then
    ldw_txt = "◀ " .. T("LANE")
    ldw_col = led_hi and pal.SIDE_AMB_HI or pal.SIDE_AMB_LO
    ldw_wt  = "bold"
  elseif st_ldw_state == 4 then
    ldw_txt = T("LANE") .. " ▶"
    ldw_col = led_hi and pal.SIDE_AMB_HI or pal.SIDE_AMB_LO
    ldw_wt  = "bold"
  end

  -- green light text
  local gl_txt = "--"
  local gl_col = "#FFFFFF38"
  local gl_wt  = "regular"
  if st_glosa_code == 1 then
    gl_txt = (st_glosa_sec >= 0) and str_fmt("%dm · %ds", st_glosa_dist, st_glosa_sec) or str_fmt("%dm", st_glosa_dist)
    gl_col = "#4ADE80"
    gl_wt  = "medium"
  elseif st_glosa_code == 2 then
    gl_txt = (st_glosa_sec >= 0) and str_fmt("%s %dm·%ds", T("COAST"), st_glosa_dist, st_glosa_sec) or str_fmt("%s %dm", T("COAST"), st_glosa_dist)
    gl_col = flash_hi and "#FBBF24" or "#F59E0B"
    gl_wt  = "bold"
  elseif st_glosa_code == 3 then
    if st_glosa_vrec > 0 then
      gl_txt = str_fmt("%s ~%d", T("COAST"), st_glosa_vrec)
    else
      gl_txt = str_fmt("%s %dm", T("COAST"), st_glosa_dist)
    end
    gl_col = flash_hi and "#FB923C" or "#EF4444"
    gl_wt  = "bold"
  elseif st_glosa_code == 4 then
    gl_txt = (st_glosa_sec >= 0) and str_fmt("%dm · %ds", st_glosa_dist, st_glosa_sec) or str_fmt("%dm", st_glosa_dist)
    gl_col = "#F87171"
    gl_wt  = "medium"
  end

  -- build the row
  local items = {}

  -- 1. left led, blind spot, lane
  local left_rail_ch = {
    { type = "divider", color = side_l_col },
    { type = "divider", color = side_l_col },
    { type = "divider", color = side_l_col },
  }
  if side_l_halo ~= nil then
    left_rail_ch[#left_rail_ch + 1] = { type = "divider", color = side_l_halo }
    left_rail_ch[#left_rail_ch + 1] = { type = "divider", color = side_l_halo }
    left_rail_ch[#left_rail_ch + 1] = { type = "divider", color = side_l_halo }
  end
  local left_lbl_elem = (side_l_halo ~= nil) and {
    type       = "badge",
    text       = "◀ " .. bsl_txt,
    color      = side_l_halo,
    text_color = bsl_col,
    weight     = "bold",
  } or {
    type = "row",
    align = "center",
    gap = 2,
    children = {
      { type = "icon", name = "chevron_left", size = 14, color = bsl_col },
      { type = "text", text = bsl_txt, size = 10, weight = "medium", color = bsl_col },
    },
  }
  items[#items + 1] = {
    type = "row",
    align = "center",
    gap = 5,
    children = {
      { type = "row", align = "center", gap = 0, children = left_rail_ch },
      left_lbl_elem,
    },
  }
  items[#items + 1] = { type = "divider", color = "#FFFFFF1F" }

  -- 2. aegis, brake state, settings
  if core_bg ~= nil then
    items[#items + 1] = {
      type = "row",
      align = "center",
      gap = 5,
      children = {
        { type = "icon", name = core_icon, size = 14, color = "#FCA5A5" },
        { type = "badge", text = core_txt, color = core_bg, text_color = "#FFFFFF", weight = "bold" },
      },
    }
  else
    local aegis_ch = {
      { type = "icon", name = core_icon, size = 14, color = core_col },
      { type = "text", text = "AEGIS", size = 11, weight = "bold", color = "#E2E8F0" },
      { type = "text", text = core_txt, size = 10, weight = "bold", color = core_col },
    }
    if prof_txt ~= "" then
      aegis_ch[#aegis_ch + 1] = { type = "text", text = prof_txt, size = 9, weight = "medium", color = prof_col }
    end
    items[#items + 1] = {
      type = "row",
      align = "center",
      gap = 4,
      children = aegis_ch,
    }
  end

  -- 3. lane
  if CFG.ENABLE_LDW then
    items[#items + 1] = { type = "divider", color = "#FFFFFF1F" }
    items[#items + 1] = {
      type = "row",
      align = "center",
      gap = 3,
      children = {
        { type = "icon", name = "alt_route", size = 13, color = ldw_col },
        { type = "text", text = ldw_txt, size = 10, weight = ldw_wt, color = ldw_col },
      },
    }
  end

  -- 4. green light
  if CFG.ENABLE_GLOSA then
    items[#items + 1] = { type = "divider", color = "#FFFFFF1F" }
    items[#items + 1] = {
      type = "row",
      align = "center",
      gap = 3,
      children = {
        { type = "icon", name = "traffic", size = 13, color = gl_col },
        { type = "text", text = gl_txt, size = 10, weight = gl_wt, color = gl_col },
      },
    }
  end

  -- 5. bend angle
  if st_ar_active then
    local ar_col = "#38BDF8"
    local ar_txt = "AR"
    if veh_trailers >= 1 then
      ar_txt = str_fmt("AR %d°", artic_i)
      if artic_i >= 35 then
        ar_col = "#EF4444"
      elseif artic_i >= 20 then
        ar_col = "#FBBF24"
      else
        ar_col = "#34D399"
      end
    end
    items[#items + 1] = { type = "divider", color = "#FFFFFF1F" }
    items[#items + 1] = {
      type = "row",
      align = "center",
      gap = 3,
      children = {
        { type = "icon", name = "navigation", size = 12, color = ar_col },
        { type = "text", text = ar_txt, size = 10, weight = "bold", color = ar_col },
      },
    }
  end

  -- 6. slip
  if asr_on == 1 then
    items[#items + 1] = { type = "divider", color = "#FFFFFF1F" }
    items[#items + 1] = {
      type = "badge",
      text = "ASR",
      color = "#D97706",
      text_color = "#FFFFFF",
      weight = "bold",
    }
  end

  -- 7. comfort
  if st_comfort_type > 0 then
    local c_lbl = (st_comfort_type == 1) and T("BRAKE") or ((st_comfort_type == 2) and T("TURN") or T("JOLT"))
    items[#items + 1] = { type = "divider", color = "#FFFFFF1F" }
    items[#items + 1] = {
      type = "row",
      align = "center",
      gap = 3,
      children = {
        { type = "icon", name = "vibration", size = 13, color = "#FB923C" },
        { type = "text", text = str_fmt("%s %.2fG", c_lbl, comf_g10 * 0.01), size = 10, weight = "bold", color = "#FB923C" },
      },
    }
  end

  -- 8. right side, mirrored
  items[#items + 1] = { type = "divider", color = "#FFFFFF1F" }
  local right_rail_ch = {}
  if side_r_halo ~= nil then
    right_rail_ch[#right_rail_ch + 1] = { type = "divider", color = side_r_halo }
    right_rail_ch[#right_rail_ch + 1] = { type = "divider", color = side_r_halo }
    right_rail_ch[#right_rail_ch + 1] = { type = "divider", color = side_r_halo }
  end
  right_rail_ch[#right_rail_ch + 1] = { type = "divider", color = side_r_col }
  right_rail_ch[#right_rail_ch + 1] = { type = "divider", color = side_r_col }
  right_rail_ch[#right_rail_ch + 1] = { type = "divider", color = side_r_col }
  local right_lbl_elem = (side_r_halo ~= nil) and {
    type       = "badge",
    text       = bsr_txt .. " ▶",
    color      = side_r_halo,
    text_color = bsr_col,
    weight     = "bold",
  } or {
    type = "row",
    align = "center",
    gap = 2,
    children = {
      { type = "text", text = bsr_txt, size = 10, weight = "medium", color = bsr_col },
      { type = "icon", name = "chevron_right", size = 14, color = bsr_col },
    },
  }
  items[#items + 1] = {
    type = "row",
    align = "center",
    gap = 5,
    children = {
      right_lbl_elem,
      { type = "row", align = "center", gap = 0, children = right_rail_ch },
    },
  }

  -- panel body and bottom led
  local panel_children = {
    {
      type     = "row",
      align    = "between",
      gap      = 6,
      children = items,
    },
    { type = "space", size = 5 },
  }
  if bot_halo ~= nil then
    -- warning: glow + led + glow
    panel_children[#panel_children + 1] = {
      type = "bar", value = 1.0, height = 2, color = bot_halo, background = "#00000000",
    }
    panel_children[#panel_children + 1] = {
      type = "bar", value = 1.0, height = 3, color = bot_col, background = "#00000000",
    }
    panel_children[#panel_children + 1] = {
      type = "bar", value = 1.0, height = 2, color = bot_halo, background = "#00000000",
    }
  else
    -- idle: thin dark line
    panel_children[#panel_children + 1] = {
      type = "bar", value = 1.0, height = 2, color = bot_col, background = pal.IDLE_RAIL_BG,
    }
  end

  -- "top" is the valid anchor name in the game
  local panel = {
    anchor     = "top",
    x          = 0,
    y          = CFG.HUD_TOP_Y,
    width      = CFG.HUD_WIDTH,
    background = "#181B1EC8",
    padding    = 7,
    radius     = 10,
    gap        = 0,
    children   = panel_children,
  }

  local ok, res, err = pcall(omsi.ui.set, CFG.PANEL_ID, panel)
  if CFG.TEST_TRACE then
    tr.ui_set_cnt = tr.ui_set_cnt + 1
  end
  if not ok then
    log_err_once("ui.set failed: " .. tostring(res))
    return
  end
  if res == false then
    if not logged_ui_err then
      logged_ui_err = true
      log_err_once("ui.set refused the panel: " .. tostring(err))
    end
    return
  end
  ui_visible = true
  aeb_ext.spec = panel
end

aeb_ext.render_hud = render_hud_dirty_checked

-- ---- data for the cockpit (udp 127.0.0.1:19870, src = "adas") ----
-- state 15 Hz, glosa 5 Hz, hud 1 Hz (texts on screen, the exe compares them)
function aeb_ext.out_send(kind, data)
  if type(omsi.send) ~= "function" or type(omsi.json) ~= "table" then return end
  local now = omsi.util.now()
  if now - aeb_ext.out_sec >= 1.0 or now < aeb_ext.out_sec then
    aeb_ext.out_sec, aeb_ext.out_n = now, 0
  end
  if aeb_ext.out_n >= 60 then return end   -- game limit is 100 packets/s per plugin
  aeb_ext.out_n = aeb_ext.out_n + 1
  aeb_ext.out_seq = aeb_ext.out_seq + 1
  data.v, data.src, data.seq, data.t = 1, "adas", aeb_ext.out_seq, kind
  local s = omsi.json.encode(data)
  if type(s) == "string" and #s <= 7900 then omsi.send(aeb_ext.port or 19870, s) end
end

-- send the state
function aeb_ext.out_state()
  if not was_in_bus then
    if aegis_enabled then return end        -- not in a bus, nothing to send
    aeb_ext.out_send("state", { on = false })
    return
  end
  aeb_ext.out_send("state", {
    on   = true,
    lvl  = st_aeb_level,
    ttc  = (st_aeb_level >= 1) and math_floor(clamp(st_aeb_ttc, 0.0, 9.9) * 10.0 + 0.5) / 10 or nil,
    kind = st_aeb_kind,
    act  = (aeb_standstill_hold and 3) or (aeb_action_held and 2) or (aeb_engaged and 1) or 0,
    mode = aeb_ext.mode, target = aeb_ext.target, dist = aeb_ext.dist,
    bl   = st_bs_left, br = st_bs_right, ldw = st_ldw_state,
    tl   = aeb_ext.tail_l > 0 and aeb_ext.tail_l or nil, tr = aeb_ext.tail_r > 0 and aeb_ext.tail_r or nil,
    asr  = st_asr_hold > 0.0,
    comf = st_comfort_type,
    g    = (st_comfort_type > 0) and math_floor(st_comfort_g * 100.0 + 0.5) / 100 or nil,
    ar   = st_ar_active,
    art  = (st_ar_active and veh_trailers >= 1) and math_floor(st_artic_deg + 0.5) or nil,
  })
end

-- collect the texts of the drawn panel
function aeb_ext.out_texts(node, x, c)
  if type(node.text) == "string" then
    x[#x + 1] = node.text
    c[#c + 1] = tostring(node.color or "")
  end
  local ch = node.children
  if ch ~= nil then
    for i = 1, #ch do aeb_ext.out_texts(ch[i], x, c) end
  end
  return x, c
end

-- 5 Hz, right after drawing, so panel and packets match
function aeb_ext.out_slow()
  if not was_in_bus then return end
  aeb_ext.out_send("glosa", { code = st_glosa_code, dist = st_glosa_dist, sec = st_glosa_sec, vrec = st_glosa_vrec })
  aeb_ext.out_hud = aeb_ext.out_hud + 1
  if aeb_ext.out_hud % 5 == 0 and aeb_ext.spec ~= nil then
    aeb_ext.out_state()
    local x, c = aeb_ext.out_texts(aeb_ext.spec, {}, {})
    aeb_ext.out_send("hud", { x = x, c = c })
  end
end

-- 5 Hz tick
local function tick_slow()
  if not aegis_enabled then
    return
  end
  local ok_v, in_bus = pcall(omsi.has_vehicle)
  if not ok_v or in_bus ~= true then
    cleanup_all()
    return
  end
  if not was_in_bus then
    was_in_bus = true
    update_vehicle_profile()
  end

  flash_phase = not flash_phase
  if aeb_ext.hl > 0.0 then aeb_ext.hl = aeb_ext.hl - CFG.DT_SLOW end

  local ok_vel, speed_kmh = pcall(omsi.bus.velocity)
  speed_kmh = (ok_vel and finite(speed_kmh)) or 0.0
  local abs_speed = math_abs(speed_kmh)

  local ok_ct, thr_pedal, brk_pedal = pcall(omsi.bus.controls)
  thr_pedal = (ok_ct and finite(thr_pedal)) or 0.0
  brk_pedal = (ok_ct and finite(brk_pedal)) or 0.0

  local ok_g, gear = pcall(omsi.bus.gear)
  local is_reverse = aeb_ext.is_reverse(ok_g and gear, speed_kmh, -0.5)

  update_glosa(speed_kmh, brk_pedal, is_reverse)
  update_asr_and_comfort(abs_speed, thr_pedal, CFG.DT_SLOW)
  render_hud_dirty_checked()

  -- debug: loop times every 15 s
  if CFG.TEST_TRACE then
    tr.perf_acc = tr.perf_acc + CFG.DT_SLOW
    if tr.perf_acc >= 15.0 then
      local ok_f, fps_v = pcall(omsi.game.fps)
      local fps_i = (ok_f and finite(fps_v)) and math_floor(fps_v + 0.5) or 0
      local f_avg = (tr.fast_cnt > 0) and (tr.fast_ms_sum / tr.fast_cnt) or 0.0
      local a_avg = (tr.ar_cnt   > 0) and (tr.ar_ms_sum   / tr.ar_cnt)   or 0.0
      local s_avg = (tr.slow_cnt > 0) and (tr.slow_ms_sum / tr.slow_cnt) or 0.0
      trace_log(str_fmt(
        "PERF 15s fps=%d fast=%d(%.2f/%.2fms) ar=%d(%.2f/%.2fms) slow=%d(%.2f/%.2fms) ui=%d cab=%d errs=%d",
        fps_i,
        tr.fast_cnt, f_avg, tr.fast_ms_max,
        tr.ar_cnt,   a_avg, tr.ar_ms_max,
        tr.slow_cnt, s_avg, tr.slow_ms_max,
        tr.ui_set_cnt, tr.cab_set_cnt, tr.err_cnt
      ))
      tr.perf_acc    = 0.0
      tr.fast_cnt    = 0
      tr.fast_ms_sum = 0.0
      tr.fast_ms_max = 0.0
      tr.ar_cnt      = 0
      tr.ar_ms_sum   = 0.0
      tr.ar_ms_max   = 0.0
      tr.slow_cnt    = 0
      tr.slow_ms_sum = 0.0
      tr.slow_ms_max = 0.0
      tr.ui_set_cnt  = 0
      tr.cab_set_cnt = 0
    end
  end
end

-- ---- start, events, keys ----
check_permissions()
aeb_ext.load_prefs()
detect_driver_brake_key()
update_vehicle_profile()

if omsi and type(omsi.on) == "function" then
  pcall(omsi.on, "vehicle", function()
    cleanup_all()
    aeb_ext.sel_seen = false
    spawn_grace = 2.5
    update_vehicle_profile()
  end)

  -- the profile is repeated all the time, apply it only when it changed
  pcall(omsi.on, "message", function(_from, topic, data)
    if I18N.hear(topic, data) then
      last_ui_sig = nil
      return
    end
    if topic == "cockpit" and type(data) == "table" then
      aeb_ext.hl, aeb_ext.hide = 3.0, data.hide == true
      aeb_ext.port = tonumber(data.port) or aeb_ext.port
      return
    end
    if topic ~= "veh_profile" or type(data) ~= "table" or type(data.file) ~= "string" then return end
    local old = aeb_ext.profile
    if old == nil or old.file ~= data.file or old.gen ~= data.gen then
      aeb_ext.profile = data
      update_vehicle_profile()
    end
  end)

  pcall(omsi.on, "stop", function()
    cleanup_all()
  end)
end

do
  -- everything on/off
  HK.add("adas_all", 2, CFG.KEY_TOGGLE, --[[T]] "All assistants on / off", function()
    aegis_enabled = not aegis_enabled
    if not aegis_enabled then
      cleanup_all()
      if perm.ui and type(omsi.ui) == "table" and type(omsi.ui.toast) == "function" then
        pcall(omsi.ui.toast, T("Off"), { title = T("Driver assistants"), seconds = 2 })
      end
    else
      spawn_grace = 1.0
      update_vehicle_profile()
      last_ui_sig = nil
      pcall(tick_slow)
      if perm.ui and type(omsi.ui) == "table" and type(omsi.ui.toast) == "function" then
        local ml = (aeb_ext.mode == 1 and T("Emergency brake on")) or (aeb_ext.mode == 2 and T("Warning only")) or T("Emergency brake off")
        pcall(omsi.ui.toast, T("On · %s", ml), { title = T("Driver assistants"), seconds = 2 })
      end
    end
  end)

  -- emergency brake mode
  HK.add("aeb_mode", 2, CFG.KEY_AEB_MODE, --[[T]] "Emergency brake: on → warning only → off", function()
    aeb_ext.mode = (aeb_ext.mode % 3) + 1
    aeb_ext.apply_profile()
    if aeb_ext.mode ~= 1 then
      aeb_release_cruise("mode_off", 0.0, 0.0, 0.0)
    end
    if aeb_ext.mode == 3 then
      st_aeb_level = 0
      st_aeb_ttc   = 99.0
      st_aeb_kind  = 0
      if snd_aeb_id ~= nil then snd_aeb_id = stop_sound_id(snd_aeb_id) end
      if snd_fcw_id ~= nil then snd_fcw_id = stop_sound_id(snd_fcw_id) end
    end
    aeb_ext.save_prefs()
    last_ui_sig = nil
    if aegis_enabled then
      pcall(render_hud_dirty_checked)
    end
    if perm.ui and type(omsi.ui) == "table" and type(omsi.ui.toast) == "function" then
      local msg = (aeb_ext.mode == 1 and T("On · warns and brakes"))
        or (aeb_ext.mode == 2 and T("Warning only · does not brake"))
        or T("Off · lane and blind spot warnings stay on")
      pcall(omsi.ui.toast, msg, { title = T("Emergency brake"), seconds = 2.5 })
    end
  end)

  -- emergency brake target
  HK.add("aeb_target", 2, CFG.KEY_AEB_TARGET, --[[T]] "Emergency brake target: all → pedestrians → vehicles", function()
    aeb_ext.target = (aeb_ext.target % 3) + 1
    aeb_ext.ped_confirm = 0
    aeb_ext.apply_profile()
    -- we are braking for something the new filter excludes: let go
    if (aeb_ext.target == 2 and (st_aeb_kind == 1 or st_aeb_kind == 3))
        or (aeb_ext.target == 3 and st_aeb_kind == 2) then
      aeb_release_cruise("filter_excl", 0.0, 0.0, 0.0)
      st_aeb_level = 0
      st_aeb_ttc   = 99.0
      st_aeb_kind  = 0
      if snd_aeb_id ~= nil then snd_aeb_id = stop_sound_id(snd_aeb_id) end
      if snd_fcw_id ~= nil then snd_fcw_id = stop_sound_id(snd_fcw_id) end
    end
    aeb_ext.save_prefs()
    last_ui_sig = nil
    if aegis_enabled then
      pcall(render_hud_dirty_checked)
    end
    if perm.ui and type(omsi.ui) == "table" and type(omsi.ui.toast) == "function" then
      local msg = (aeb_ext.target == 1 and T("Vehicles and pedestrians"))
        or (aeb_ext.target == 2 and T("Pedestrians only"))
        or T("Vehicles only")
      pcall(omsi.ui.toast, msg, { title = T("Emergency brake target"), seconds = 2.5 })
    end
  end)

  -- warning distance
  HK.add("aeb_distance", 2, CFG.KEY_AEB_DIST, --[[T]] "Warning distance: far → normal → near → last moment", function()
    aeb_ext.dist = (aeb_ext.dist % #CFG.DIST_PROFILES) + 1
    aeb_ext.apply_profile()
    aeb_ext.save_prefs()
    last_ui_sig = nil
    if aegis_enabled then
      pcall(render_hud_dirty_checked)
    end
    if perm.ui and type(omsi.ui) == "table" and type(omsi.ui.toast) == "function" then
      local pr = CFG.DIST_PROFILES[aeb_ext.dist]
      local msg = T("%s · vehicle %d m, pedestrian %d m", T(pr.name),
        math_floor(pr.veh_range), math_floor(pr.ped_range))
      pcall(omsi.ui.toast, msg, { title = T("Warning distance"), seconds = 2.5 })
    end
  end)
  HK.listen()
end

-- timers 15 / 10 / 5 Hz
if omsi and type(omsi.every) == "function" then
  omsi.every(CFG.DT_FAST, function()
    local t0 = CFG.TEST_TRACE and now_ms() or nil
    local ok, err = pcall(tick_fast)
    if not ok then log_err_once("15 Hz error: " .. tostring(err)) end
    ok, err = pcall(aeb_ext.out_state)
    if not ok then log_err_once("cockpit output error: " .. tostring(err)) end
    if t0 ~= nil then
      local t1 = now_ms()
      if t1 ~= nil then
        local el = t1 - t0
        tr.fast_cnt    = tr.fast_cnt + 1
        tr.fast_ms_sum = tr.fast_ms_sum + el
        if el > tr.fast_ms_max then tr.fast_ms_max = el end
      end
    end
  end)

  omsi.every(CFG.DT_AR, function()
    local t0 = CFG.TEST_TRACE and now_ms() or nil
    local ok, err = pcall(tick_ar)
    if not ok then log_err_once("10 Hz AR error: " .. tostring(err)) end
    if t0 ~= nil then
      local t1 = now_ms()
      if t1 ~= nil then
        local el = t1 - t0
        tr.ar_cnt    = tr.ar_cnt + 1
        tr.ar_ms_sum = tr.ar_ms_sum + el
        if el > tr.ar_ms_max then tr.ar_ms_max = el end
      end
    end
  end)

  omsi.every(CFG.DT_SLOW, function()
    local t0 = CFG.TEST_TRACE and now_ms() or nil
    local ok, err = pcall(tick_slow)
    if not ok then log_err_once("5 Hz error: " .. tostring(err)) end
    ok, err = pcall(aeb_ext.out_slow)
    if not ok then log_err_once("cockpit output error: " .. tostring(err)) end
    if t0 ~= nil then
      local t1 = now_ms()
      if t1 ~= nil then
        local el = t1 - t0
        tr.slow_cnt    = tr.slow_cnt + 1
        tr.slow_ms_sum = tr.slow_ms_sum + el
        if el > tr.slow_ms_max then tr.slow_ms_max = el end
      end
    end
  end)

  log_msg(str_fmt(
    "AEGIS ADAS v1.1 loaded (F8 on/off, Alt/Shift/Ctrl+F8 mode/target/distance | profile=%d/%d/%d | permissions ui=%s, vw=%s, audio=%s, storage=%s)",
    aeb_ext.mode, aeb_ext.target, aeb_ext.dist,
    tostring(perm.ui), tostring(perm.vehicle_write), tostring(perm.audio), tostring(perm.storage)
  ))
end
