-- aegis_navi.lua - see-through navigation in the place of the cockpit: route, stops, turns, lights, speed, delay, warnings
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Rasthoth
-- this file only keeps the settings and tells them to aegis_cockpit.exe, the exe draws. aegis_cockpit.lua starts the exe, so it is needed too
-- while it is on the dome / crescent goes away, off brings it back. F10 hides and shows whichever of the two is on
-- keys: F11 on/off, Shift+F11 next position, Ctrl+F11 next design. the colours are in the settings menu
-- udp: {"v":1,"src":"nav","seq":n,"on","style","pos","size","day","night","sun"} once a second and on every change
-- never writes anything to the bus

-- lang:begin (made by tools/build_lang.py, edit lang/strings.txt instead)
local I18N = { cur = "en", list = { "en", "tr", "de", "pl", "cs", "hu", "fr", "ru" }, name = { en = "English", tr = "Türkçe", de = "Deutsch", pl = "Polski", cs = "Čeština", hu = "Magyar", fr = "Français", ru = "Русский" },
  dec = { en = ".", tr = ",", de = ",", pl = ",", cs = ",", hu = ",", fr = ",", ru = "," },
  game = { ENG = "en", TUR = "tr", DEU = "de", GER = "de", POL = "pl", CZE = "cs", CES = "cs", HUN = "hu", FRA = "fr", FRE = "fr", RUS = "ru" },
  t = {
    tr = { ["Navigation"] = "Navigasyon", ["Takes the place of the cockpit while it is on."] = "Açıkken kokpitin yerine geçer.", ["Warnings of the assistants always show."] = "Asistanların uyarıları her zaman görünür.", ["At sunrise and sunset the colours flow into each other."] = "Gün doğumunda ve batımında renkler birbirine karışır.", ["Off"] = "Kapalı", ["On"] = "Açık", ["What it shows"] = "Gösterilenler", ["Everything"] = "Hepsi", ["Simple"] = "Sade", ["Design"] = "Tasarım", ["Position"] = "Konum", ["Size"] = "Boyut", ["Colour by day: %s"] = "Gündüz rengi: %s", ["Colour at night: %s"] = "Gece rengi: %s", ["The cockpit program is not running yet"] = "Kokpit programı henüz çalışmıyor", ["Runway"] = "Pist", ["Thin line"] = "Çizgi", ["Top left"] = "Sol üst", ["Top middle"] = "Üst orta", ["Top right"] = "Sağ üst", ["Bottom left"] = "Sol alt", ["Bottom middle"] = "Alt orta", ["Bottom right"] = "Sağ alt", ["Small"] = "Küçük", ["Medium"] = "Orta", ["Large"] = "Büyük", ["Coral"] = "Mercan", ["Rose"] = "Gül", ["Pink"] = "Pembe", ["Purple"] = "Mor", ["Indigo"] = "Çivit", ["Blue"] = "Mavi", ["Turquoise"] = "Turkuaz", ["Mint"] = "Nane", ["Green"] = "Yeşil", ["Gold"] = "Altın", ["Silver"] = "Gümüş", ["Speed"] = "Hız", ["Speed limit"] = "Hız sınırı", ["Delay"] = "Rötar", ["Turns"] = "Dönüşler", ["Next stop"] = "Sıradaki durak", ["Traffic lights"] = "Trafik ışıkları", ["Other vehicles"] = "Diğer araçlar", ["Navigation on / off"] = "Navigasyonu aç / kapat", ["Navigation: next position"] = "Navigasyon: sıradaki konum", ["Navigation: next design"] = "Navigasyon: sıradaki tasarım" },
    de = { ["Takes the place of the cockpit while it is on."] = "Ersetzt das Cockpit, solange sie an ist.", ["Warnings of the assistants always show."] = "Warnungen der Assistenten sind immer zu sehen.", ["At sunrise and sunset the colours flow into each other."] = "Bei Sonnenauf- und -untergang gehen die Farben ineinander über.", ["Off"] = "Aus", ["On"] = "An", ["What it shows"] = "Was sie zeigt", ["Everything"] = "Alles", ["Simple"] = "Schlicht", ["Size"] = "Größe", ["Colour by day: %s"] = "Farbe am Tag: %s", ["Colour at night: %s"] = "Farbe in der Nacht: %s", ["The cockpit program is not running yet"] = "Das Cockpit-Programm läuft noch nicht", ["Runway"] = "Piste", ["Thin line"] = "Linie", ["Top left"] = "Oben links", ["Top middle"] = "Oben Mitte", ["Top right"] = "Oben rechts", ["Bottom left"] = "Unten links", ["Bottom middle"] = "Unten Mitte", ["Bottom right"] = "Unten rechts", ["Small"] = "Klein", ["Medium"] = "Mittel", ["Large"] = "Groß", ["Amber"] = "Bernstein", ["Coral"] = "Koralle", ["Rose"] = "Rosé", ["Purple"] = "Lila", ["Blue"] = "Blau", ["Turquoise"] = "Türkis", ["Mint"] = "Minze", ["Green"] = "Grün", ["Silver"] = "Silber", ["Speed"] = "Tempo", ["Speed limit"] = "Tempolimit", ["Delay"] = "Verspätung", ["Turns"] = "Abbiegen", ["Next stop"] = "Nächster Halt", ["Traffic lights"] = "Ampeln", ["Other vehicles"] = "Andere Fahrzeuge", ["Navigation on / off"] = "Navigation ein / aus", ["Navigation: next position"] = "Navigation: nächste Position", ["Navigation: next design"] = "Navigation: nächstes Design" },
    pl = { ["Navigation"] = "Nawigacja", ["Takes the place of the cockpit while it is on."] = "Zastępuje kokpit, gdy jest włączona.", ["Warnings of the assistants always show."] = "Ostrzeżenia asystentów są zawsze widoczne.", ["At sunrise and sunset the colours flow into each other."] = "O wschodzie i zachodzie słońca kolory przechodzą jeden w drugi.", ["Off"] = "Wył.", ["On"] = "Wł.", ["What it shows"] = "Co pokazuje", ["Everything"] = "Wszystko", ["Simple"] = "Prosto", ["Design"] = "Wygląd", ["Position"] = "Pozycja", ["Size"] = "Rozmiar", ["Colour by day: %s"] = "Kolor w dzień: %s", ["Colour at night: %s"] = "Kolor w nocy: %s", ["The cockpit program is not running yet"] = "Program kokpitu jeszcze nie działa", ["Runway"] = "Pas startowy", ["Thin line"] = "Cienka linia", ["Top left"] = "Lewy górny", ["Top middle"] = "Góra", ["Top right"] = "Prawy górny", ["Bottom left"] = "Lewy dolny", ["Bottom middle"] = "Dół", ["Bottom right"] = "Prawy dolny", ["Small"] = "Mały", ["Medium"] = "Średnia", ["Large"] = "Duży", ["Amber"] = "Bursztyn", ["Coral"] = "Koral", ["Rose"] = "Róża", ["Pink"] = "Różowy", ["Purple"] = "Fioletowy", ["Indigo"] = "Indygo", ["Blue"] = "Niebieski", ["Turquoise"] = "Turkusowy", ["Mint"] = "Miętowy", ["Green"] = "Zielony", ["Gold"] = "Złoty", ["Silver"] = "Srebrny", ["Speed"] = "Prędkość", ["Speed limit"] = "Ograniczenie", ["Delay"] = "Opóźnienie", ["Turns"] = "Skręty", ["Next stop"] = "Nast. przystanek", ["Traffic lights"] = "Światła", ["Other vehicles"] = "Inne pojazdy", ["Navigation on / off"] = "Nawigacja wł. / wył.", ["Navigation: next position"] = "Nawigacja: następna pozycja", ["Navigation: next design"] = "Nawigacja: następny wygląd" },
    cs = { ["Navigation"] = "Navigace", ["Takes the place of the cockpit while it is on."] = "Když je zapnutá, nahrazuje kokpit.", ["Warnings of the assistants always show."] = "Varování asistentů jsou vidět vždy.", ["At sunrise and sunset the colours flow into each other."] = "Při východu a západu slunce barvy přecházejí jedna v druhou.", ["Off"] = "Vypnuto", ["On"] = "Zapnuto", ["What it shows"] = "Co ukazuje", ["Everything"] = "Vše", ["Simple"] = "Jednoduše", ["Design"] = "Vzhled", ["Position"] = "Pozice", ["Size"] = "Rozměr", ["Colour by day: %s"] = "Barva ve dne: %s", ["Colour at night: %s"] = "Barva v noci: %s", ["The cockpit program is not running yet"] = "Program kokpitu ještě neběží", ["Runway"] = "Dráha", ["Thin line"] = "Linka", ["Top left"] = "Vlevo nahoře", ["Top middle"] = "Nahoře", ["Top right"] = "Vpravo nahoře", ["Bottom left"] = "Vlevo dole", ["Bottom middle"] = "Dole", ["Bottom right"] = "Vpravo dole", ["Small"] = "Malá", ["Medium"] = "Střední", ["Large"] = "Velká", ["Amber"] = "Jantar", ["Coral"] = "Korál", ["Rose"] = "Růže", ["Pink"] = "Růžová", ["Purple"] = "Fialová", ["Blue"] = "Modrá", ["Turquoise"] = "Tyrkysová", ["Mint"] = "Mátová", ["Green"] = "Zelená", ["Gold"] = "Zlatá", ["Silver"] = "Stříbrná", ["Speed"] = "Rychlost", ["Speed limit"] = "Rychlostní limit", ["Delay"] = "Zpoždění", ["Turns"] = "Odbočky", ["Next stop"] = "Další zastávka", ["Traffic lights"] = "Semafory", ["Other vehicles"] = "Ostatní vozidla", ["Navigation on / off"] = "Navigace zap. / vyp.", ["Navigation: next position"] = "Navigace: další pozice", ["Navigation: next design"] = "Navigace: další vzhled" },
    hu = { ["Navigation"] = "Navigáció", ["Takes the place of the cockpit while it is on."] = "Amíg be van kapcsolva, a műszerfal helyén van.", ["Warnings of the assistants always show."] = "A vezetéstámogatók jelzései mindig látszanak.", ["At sunrise and sunset the colours flow into each other."] = "Napkeltekor és napnyugtakor a színek egymásba olvadnak.", ["Off"] = "Ki", ["On"] = "Be", ["What it shows"] = "Mit mutasson", ["Everything"] = "Minden", ["Simple"] = "Egyszerű", ["Design"] = "Kinézet", ["Position"] = "Hely", ["Size"] = "Méret", ["Colour by day: %s"] = "Nappali szín: %s", ["Colour at night: %s"] = "Éjszakai szín: %s", ["The cockpit program is not running yet"] = "A műszerfal programja még nem fut", ["Runway"] = "Kifutó", ["Thin line"] = "Vonal", ["Top left"] = "Bal felső", ["Top middle"] = "Felül középen", ["Top right"] = "Jobb felső", ["Bottom left"] = "Bal alsó", ["Bottom middle"] = "Alul középen", ["Bottom right"] = "Jobb alsó", ["Small"] = "Kicsi", ["Medium"] = "Közepes", ["Large"] = "Nagy", ["Amber"] = "Borostyán", ["Coral"] = "Korall", ["Rose"] = "Rózsa", ["Purple"] = "Lila", ["Indigo"] = "Indigó", ["Blue"] = "Kék", ["Turquoise"] = "Türkiz", ["Mint"] = "Menta", ["Green"] = "Zöld", ["Gold"] = "Arany", ["Silver"] = "Ezüst", ["Speed"] = "Sebesség", ["Speed limit"] = "Sebességhatár", ["Delay"] = "Késés", ["Turns"] = "Kanyarodás", ["Next stop"] = "Köv. megálló", ["Traffic lights"] = "Lámpák", ["Other vehicles"] = "Más járművek", ["Navigation on / off"] = "Navigáció be / ki", ["Navigation: next position"] = "Navigáció: következő hely", ["Navigation: next design"] = "Navigáció: következő kinézet" },
    fr = { ["Takes the place of the cockpit while it is on."] = "Remplace le cockpit tant qu'elle est allumée.", ["Warnings of the assistants always show."] = "Les alertes des assistants restent toujours visibles.", ["At sunrise and sunset the colours flow into each other."] = "Au lever et au coucher du soleil, les couleurs se fondent l'une dans l'autre.", ["Off"] = "Éteint", ["On"] = "Allumé", ["What it shows"] = "Éléments affichés", ["Everything"] = "Tout", ["Size"] = "Taille", ["Colour by day: %s"] = "Couleur de jour : %s", ["Colour at night: %s"] = "Couleur de nuit : %s", ["The cockpit program is not running yet"] = "Le programme du cockpit ne tourne pas encore", ["Runway"] = "Piste", ["Thin line"] = "Ligne fine", ["Top left"] = "En haut à gauche", ["Top middle"] = "En haut au centre", ["Top right"] = "En haut à droite", ["Bottom left"] = "En bas à gauche", ["Bottom middle"] = "En bas au centre", ["Bottom right"] = "En bas à droite", ["Small"] = "Petite", ["Medium"] = "Moyenne", ["Large"] = "Grande", ["Amber"] = "Ambre", ["Coral"] = "Corail", ["Rose"] = "Rosé", ["Pink"] = "Fuchsia", ["Purple"] = "Violet", ["Blue"] = "Bleu", ["Mint"] = "Menthe", ["Green"] = "Vert", ["Gold"] = "Or", ["Silver"] = "Argent", ["Speed"] = "Vitesse", ["Speed limit"] = "Limitation", ["Delay"] = "Retard", ["Turns"] = "Virages", ["Next stop"] = "Prochain arrêt", ["Traffic lights"] = "Feux", ["Other vehicles"] = "Autres véhicules", ["Navigation on / off"] = "Navigation marche / arrêt", ["Navigation: next position"] = "Navigation : position suivante", ["Navigation: next design"] = "Navigation : design suivant" },
    ru = { ["Navigation"] = "Навигация", ["Takes the place of the cockpit while it is on."] = "Пока включена, заменяет кокпит.", ["Warnings of the assistants always show."] = "Предупреждения ассистентов видны всегда.", ["At sunrise and sunset the colours flow into each other."] = "На рассвете и закате цвета переходят друг в друга.", ["Off"] = "Выкл.", ["On"] = "Вкл.", ["What it shows"] = "Что показывать", ["Everything"] = "Всё", ["Simple"] = "Просто", ["Design"] = "Дизайн", ["Position"] = "Место", ["Size"] = "Размер", ["Colour by day: %s"] = "Цвет днём: %s", ["Colour at night: %s"] = "Цвет ночью: %s", ["The cockpit program is not running yet"] = "Программа кокпита ещё не запущена", ["Runway"] = "Полоса", ["Thin line"] = "Линия", ["Top left"] = "Сверху слева", ["Top middle"] = "Сверху", ["Top right"] = "Сверху справа", ["Bottom left"] = "Снизу слева", ["Bottom middle"] = "Снизу", ["Bottom right"] = "Снизу справа", ["Small"] = "Маленький", ["Medium"] = "Средняя", ["Large"] = "Большой", ["Amber"] = "Янтарный", ["Coral"] = "Коралловый", ["Rose"] = "Розовый", ["Pink"] = "Малиновый", ["Purple"] = "Фиолетовый", ["Indigo"] = "Индиго", ["Blue"] = "Синий", ["Turquoise"] = "Бирюзовый", ["Mint"] = "Мятный", ["Green"] = "Зелёный", ["Gold"] = "Золотой", ["Silver"] = "Серебряный", ["Speed"] = "Скорость", ["Speed limit"] = "Ограничение", ["Delay"] = "Опоздание", ["Turns"] = "Повороты", ["Next stop"] = "След. остановка", ["Traffic lights"] = "Светофоры", ["Other vehicles"] = "Другой транспорт", ["Navigation on / off"] = "Навигация вкл. / выкл.", ["Navigation: next position"] = "Навигация: следующее место", ["Navigation: next design"] = "Навигация: следующий дизайн" },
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
  FILE   = "settings.txt",
  PORT   = 19870,
  DT     = 1.0,
  KEY    = "F11", KEY_POS = "Shift+F11", KEY_STYLE = "Ctrl+F11",
  -- same order as in the exe
  STYLES = { --[[T]] "Runway", --[[T]] "Thin line" },
  PLACES = { --[[T]] "Top left", --[[T]] "Top middle", --[[T]] "Top right", --[[T]] "Bottom left", --[[T]] "Bottom middle", --[[T]] "Bottom right" },
  SIZES  = { --[[T]] "Small", --[[T]] "Medium", --[[T]] "Large" },
  SIZE   = { 0.78, 1.0, 1.2 },
  COLORS = { --[[T]] "Amber", --[[T]] "Coral", --[[T]] "Rose", --[[T]] "Pink", --[[T]] "Purple", --[[T]] "Indigo",
             --[[T]] "Blue", --[[T]] "Turquoise", --[[T]] "Mint", --[[T]] "Green", --[[T]] "Gold", --[[T]] "Silver" },
  -- parts that can be switched off, same order as in the exe. LEAN: what "Simple" leaves out
  PARTS  = { --[[T]] "Speed", --[[T]] "Speed limit", --[[T]] "Delay", --[[T]] "Turns", --[[T]] "Next stop", --[[T]] "Traffic lights", --[[T]] "Other vehicles" },
  LEAN   = 1 + 2 + 4 + 32 + 64,
  HEX    = { "#F38B34", "#F2876F", "#EE7E99", "#E37EC3", "#AF81E9", "#8285EB", "#4C95F8", "#4CC5DB", "#5FD6BB", "#70D482", "#EDC242", "#BEC5CC" },
}
-- what the player picked, numbers start at 1. "on" is 1 or 2 like a row of the menu
local S = { on = 1, style = 2, pos = 5, size = 2, day = 1, night = 7, hide = 0 }      -- hide: the parts that are off, one bit each
local MOST = { on = 2, style = #CFG.STYLES, pos = #CFG.PLACES, size = #CFG.SIZES, day = #CFG.COLORS, night = #CFG.COLORS }
local ALL = (1 << #CFG.PARTS) - 1
local ST = { seq = 0, port = nil, ready = false, heard = -99, stopped = false }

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

local function now()
  return call("util.now") or 0
end

-- tell the exe and the cockpit plugin
local function tell()
  local on = S.on == 2 and not ST.stopped
  ST.seq = ST.seq + 1
  local sun = tonumber(call("world.sun_altitude"))       -- degrees over the horizon, without it the exe takes the clock
  call("send", ST.port or CFG.PORT, string.format('{"v":1,"src":"nav","seq":%d,"on":%d,"style":%d,"pos":%d,"size":%.2f,"day":%d,"night":%d,"hide":%d%s}',
    ST.seq, on and 1 or 0, S.style - 1, S.pos - 1, CFG.SIZE[S.size], S.day - 1, S.night - 1, S.hide,
    sun and sun == sun and string.format(',"sun":%.2f', sun) or ""))
  call("plugin.send", "aegis_cockpit", "aegis_navi", { on = on })
end

local function load()
  local text = call("files.read", CFG.FILE)
  for k, v in string.gmatch(type(text) == "string" and text or "", "(%a+)=(%d+)") do
    v = tonumber(v)
    if MOST[k] and v >= 1 and v <= MOST[k] then S[k] = v elseif k == "hide" then S.hide = v & ALL end
  end
end

local function save()
  call("files.write", CFG.FILE, string.format("on=%d style=%d pos=%d size=%d day=%d night=%d hide=%d\n", S.on, S.style, S.pos, S.size, S.day, S.night, S.hide))
end

-- the page in the settings menu
local function page(to)
  local function names(list)
    local out = {}
    for i, t in ipairs(list) do out[i] = T(t) end
    return out
  end
  local shown = {}
  for i = 1, #CFG.PARTS do shown[i] = S.hide & (1 << (i - 1)) == 0 end
  call("plugin.send", to, "aegis_page", { title = T("Navigation"),
    notes = { T("Takes the place of the cockpit while it is on."), T("Warnings of the assistants always show."), T("At sunrise and sunset the colours flow into each other.") },
    rows = {
      { id = "on", text = T("Navigation"), names = { T("Off"), T("On") }, v = S.on, per = 2 },
      { id = "show", text = T("What it shows"), names = { T("Everything"), T("Simple") }, v = S.hide == 0 and 1 or S.hide == CFG.LEAN and 2 or 0, per = 2 },
      { id = "part", names = names(CFG.PARTS), on = shown, per = 3 },
      { id = "style", text = T("Design"), names = names(CFG.STYLES), v = S.style, per = 2 },
      { id = "pos", text = T("Position"), names = names(CFG.PLACES), v = S.pos, per = 3 },
      { id = "size", text = T("Size"), names = names(CFG.SIZES), v = S.size, per = 3 },
      { id = "day", text = T("Colour by day: %s", T(CFG.COLORS[S.day])), colors = CFG.HEX, v = S.day, per = 6 },
      { id = "night", text = T("Colour at night: %s", T(CFG.COLORS[S.night])), colors = CFG.HEX, v = S.night, per = 6 },
    } })
end

local function toast(text)
  call("ui.toast", text, { title = T("Navigation"), seconds = 1.5 })
end

-- one setting changed
local function set(k, v)
  S[k] = v
  save()
  tell()
end

local function next_of(k)
  set(k, S[k] % MOST[k] + 1)
end

local function init()
  load()
  call("on", "message", function(from, topic, data)
    if topic == "cockpit" and from == "aegis_cockpit" and type(data) == "table" then
      ST.port, ST.ready, ST.heard = tonumber(data.port) or ST.port, data.ready == true, now()
    elseif topic == "aegis_lang" then
      I18N.hear(topic, data)
      page(from)
    elseif topic == "aegis_page_set" and type(data) == "table" and MOST[data.id] then
      local v = math.floor(tonumber(data.v) or 0)
      if v >= 1 and v <= MOST[data.id] then set(data.id, v) end
      page(from)
    elseif topic == "aegis_page_set" and type(data) == "table" and (data.id == "show" or data.id == "part") then
      local v = math.floor(tonumber(data.v) or 0)
      if data.id == "show" then set("hide", v == 2 and CFG.LEAN or 0)
      elseif v >= 1 and v <= #CFG.PARTS then set("hide", S.hide ~ (1 << (v - 1))) end
      page(from)
    end
  end)
  call("on", "resume", tell)
  call("on", "stop", function()
    ST.stopped = true
    tell()
  end)

  HK.add("navi_show", 1, CFG.KEY, --[[T]] "Navigation on / off", function()
    if call("ui.typing") == true then return end
    next_of("on")
    if S.on == 2 and not (ST.ready and now() - ST.heard < 6) then
      toast(T("The cockpit program is not running yet"))
    else
      toast(S.on == 2 and T("On") or T("Off"))
    end
  end)
  HK.add("navi_place", 1, CFG.KEY_POS, --[[T]] "Navigation: next position", function()
    if S.on ~= 2 or call("ui.typing") == true then return end
    next_of("pos")
    toast(T(CFG.PLACES[S.pos]))
  end)
  HK.add("navi_style", 1, CFG.KEY_STYLE, --[[T]] "Navigation: next design", function()
    if S.on ~= 2 or call("ui.typing") == true then return end
    next_of("style")
    toast(T(CFG.STYLES[S.style]))
  end)
  HK.listen()

  tell()
  call("every", CFG.DT, tell)
  call("log", "[aegis_navi] navigation loaded")
end

init()
