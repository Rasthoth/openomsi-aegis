-- aegis_ac.lua - climate + thermostat panel, standalone OpenOMSI plugin
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Rasthoth
-- key: U opens/closes the panel (ignored while typing)
-- permissions: ui, vehicle_write. nothing is ever saved to disk
-- webasto: button on the panel, warms the coolant until the heating works then turns itself off

local math_abs   = math.abs
local math_floor = math.floor
local math_huge  = math.huge
local math_max   = math.max
local math_min   = math.min
local str_fmt    = string.format
local str_lower  = string.lower
local str_find   = string.find

-- lang:begin (made by tools/build_lang.py, edit lang/strings.txt instead)
local I18N = { cur = "en", list = { "en", "tr", "de", "pl", "cs", "hu", "fr", "ru" }, name = { en = "English", tr = "Türkçe", de = "Deutsch", pl = "Polski", cs = "Čeština", hu = "Magyar", fr = "Français", ru = "Русский" },
  dec = { en = ".", tr = ",", de = ",", pl = ",", cs = ",", hu = ",", fr = ",", ru = "," },
  game = { ENG = "en", TUR = "tr", DEU = "de", GER = "de", POL = "pl", CZE = "cs", CES = "cs", HUN = "hu", FRA = "fr", FRE = "fr", RUS = "ru" },
  t = {
    tr = { ["Heating"] = "Isıtıyor", ["Cooling"] = "Soğutuyor", ["Balanced"] = "Dengede", ["Ignition off"] = "Kontak kapalı", ["Engine cold"] = "Motor soğuk", ["Engine off"] = "Motor kapalı", ["Off"] = "Kapalı", ["Front blower on, clears in about 3 min"] = "Ön fan açık, 3 dakikada açılır", ["Blower on, but the engine is still cold"] = "Fan açık ama motor daha soğuk", ["The game clears the glass, engine must run"] = "Camı oyun açıyor, motor çalışmalı", ["Switch the bus power on"] = "Aracın elektriğini açın", ["Not needed"] = "Gerekmez", ["Electric bus, climate does not need the engine"] = "Elektrikli araç, klima motora bağlı değil", ["Waiting"] = "Bekliyor", ["Starting"] = "Başlıyor", ["Looking for the bus heater"] = "Aracın ısıtıcısı aranıyor", ["Measuring"] = "Ölçüyor", ["Measuring the heater speed"] = "Isıtıcının hızı ölçülüyor", ["Bus heats fast on its own, no help"] = "Araç kendi hızlı ısınıyor, destek yok", ["Heater is average, small help"] = "Isıtıcı orta hızda, küçük destek", ["Heater is slow, helping"] = "Isıtıcı yavaş, destek veriliyor", ["Heater did not work, helping"] = "Isıtıcı çalışmadı, destek veriliyor", ["No heater in this bus, helping"] = "Araçta ısıtıcı yok, destek veriliyor", ["Not available"] = "Kullanılamaz", ["Coolant temperature is not readable"] = "Motor suyu sıcaklığı okunamıyor", ["Ready"] = "Hazır", ["The climate can heat at full power"] = "Klima tam güçle ısıtabilir", ["Heater was switched off in the bus"] = "Isıtıcı araçtan kapatıldı", ["No effect"] = "Etkisiz", ["This bus cannot be heated from outside"] = "Bu araç dışarıdan ısıtılamıyor", ["Stopped"] = "Durdu", ["Not warm after 15 minutes, switched off"] = "15 dakikada ısınmadı, kapatıldı", ["Coolant is warm, switched itself off"] = "Su ısındı, kendini kapattı", ["Preheats the coolant for the climate"] = "Klima için suyu önden ısıtır", ["%s °C/s"] = "%s °C/sn", ["Outside"] = "Dış", ["Climate"] = "Klima", ["Cabin"] = "Kabin", ["Target"] = "Hedef", ["Switch climate off"] = "Klimayı kapat", ["Switch climate on"] = "Klimayı aç", ["Auto"] = "Oto", ["Heat"] = "Isıt", ["Cool"] = "Soğut", ["Power"] = "Güç", ["Anti-fog on"] = "Buğu önleme açık", ["Anti-fog off"] = "Buğu önleme kapalı", ["Coolant"] = "Motor suyu", ["Ready %.0f°C"] = "Hazır %.0f°C", ["Switch Webasto off"] = "Webasto'yu kapat", ["Switch Webasto on"] = "Webasto'yu aç", ["Climate and Webasto panel on / off"] = "Klima ve Webasto panelini aç / kapat" },
    de = { ["Heating"] = "Heizt", ["Cooling"] = "Kühlt", ["Balanced"] = "Ausgeglichen", ["Ignition off"] = "Zündung aus", ["Engine cold"] = "Motor kalt", ["Engine off"] = "Motor aus", ["Off"] = "Aus", ["Front blower on, clears in about 3 min"] = "Frontgebläse an, klar in etwa 3 Min.", ["Blower on, but the engine is still cold"] = "Gebläse an, Motor aber noch kalt", ["The game clears the glass, engine must run"] = "Das Spiel macht das, Motor muss laufen", ["Switch the bus power on"] = "Bordnetz einschalten", ["Not needed"] = "Nicht nötig", ["Electric bus, climate does not need the engine"] = "Elektrobus, Klima braucht keinen Motor", ["Waiting"] = "Wartet", ["Starting"] = "Startet", ["Looking for the bus heater"] = "Heizgerät wird gesucht", ["Measuring"] = "Misst", ["Measuring the heater speed"] = "Heizleistung wird gemessen", ["Bus heats fast on its own, no help"] = "Bus heizt selbst schnell, keine Hilfe", ["Heater is average, small help"] = "Heizung mittel, kleine Hilfe", ["Heater is slow, helping"] = "Heizung langsam, Hilfe aktiv", ["Heater did not work, helping"] = "Heizung ohne Wirkung, Hilfe aktiv", ["No heater in this bus, helping"] = "Kein Heizgerät im Bus, Hilfe aktiv", ["Not available"] = "Nicht verfügbar", ["Coolant temperature is not readable"] = "Kühlwassertemperatur nicht lesbar", ["Ready"] = "Bereit", ["The climate can heat at full power"] = "Klima kann voll heizen", ["Heater was switched off in the bus"] = "Heizung im Bus ausgeschaltet", ["No effect"] = "Ohne Wirkung", ["This bus cannot be heated from outside"] = "Bus lässt sich nicht extern heizen", ["Stopped"] = "Gestoppt", ["Not warm after 15 minutes, switched off"] = "Nach 15 Min. nicht warm, ausgeschaltet", ["Coolant is warm, switched itself off"] = "Wasser warm, selbst abgeschaltet", ["Preheats the coolant for the climate"] = "Heizt das Kühlwasser für die Klima vor", ["Outside"] = "Außen", ["Climate"] = "Klima", ["Cabin"] = "Innen", ["Target"] = "Ziel", ["Switch climate off"] = "Klima ausschalten", ["Switch climate on"] = "Klima einschalten", ["Heat"] = "Heizen", ["Cool"] = "Kühlen", ["Power"] = "Leistung", ["Anti-fog on"] = "Beschlagschutz an", ["Anti-fog off"] = "Beschlagschutz aus", ["Coolant"] = "Kühlwasser", ["Ready %.0f°C"] = "Bereit %.0f°C", ["Switch Webasto off"] = "Webasto ausschalten", ["Switch Webasto on"] = "Webasto einschalten", ["Climate and Webasto panel on / off"] = "Klima- und Webasto-Panel ein / aus" },
    pl = { ["Heating"] = "Grzeje", ["Cooling"] = "Chłodzi", ["Balanced"] = "Ustabilizowana", ["Ignition off"] = "Zapłon wyłączony", ["Engine cold"] = "Zimny silnik", ["Engine off"] = "Silnik wyłączony", ["Off"] = "Wył.", ["Front blower on, clears in about 3 min"] = "Nawiew z przodu wł., czysto za ok. 3 min", ["Blower on, but the engine is still cold"] = "Nawiew wł., ale silnik jeszcze zimny", ["The game clears the glass, engine must run"] = "Robi to gra, silnik musi pracować", ["Switch the bus power on"] = "Włącz zasilanie pojazdu", ["Not needed"] = "Niepotrzebne", ["Electric bus, climate does not need the engine"] = "Autobus elektryczny, klima działa bez silnika", ["Waiting"] = "Czeka", ["Starting"] = "Uruchamianie", ["Looking for the bus heater"] = "Szukanie ogrzewania pojazdu", ["Measuring"] = "Pomiar", ["Measuring the heater speed"] = "Pomiar szybkości grzania", ["Bus heats fast on its own, no help"] = "Pojazd szybko grzeje sam, bez wsparcia", ["Heater is average, small help"] = "Ogrzewanie średnie, małe wsparcie", ["Heater is slow, helping"] = "Ogrzewanie wolne, wsparcie włączone", ["Heater did not work, helping"] = "Ogrzewanie nie działa, wsparcie włączone", ["No heater in this bus, helping"] = "Brak ogrzewania, wsparcie włączone", ["Not available"] = "Niedostępne", ["Coolant temperature is not readable"] = "Brak odczytu temperatury płynu", ["Ready"] = "Gotowe", ["The climate can heat at full power"] = "Klima może grzać pełną mocą", ["Heater was switched off in the bus"] = "Ogrzewanie wyłączono w pojeździe", ["No effect"] = "Bez efektu", ["This bus cannot be heated from outside"] = "Tego pojazdu nie da się dogrzać", ["Stopped"] = "Zatrzymano", ["Not warm after 15 minutes, switched off"] = "Nie nagrzano w 15 min, wyłączono", ["Coolant is warm, switched itself off"] = "Płyn ciepły, wyłączono samoczynnie", ["Preheats the coolant for the climate"] = "Podgrzewa płyn dla klimatyzacji", ["Outside"] = "Zewn.", ["Climate"] = "Klimatyzacja", ["Cabin"] = "Wnętrze", ["Target"] = "Cel", ["Switch climate off"] = "Wyłącz klimę", ["Switch climate on"] = "Włącz klimę", ["Heat"] = "Grzej", ["Cool"] = "Chłód", ["Power"] = "Moc", ["Anti-fog on"] = "Odparowanie wł.", ["Anti-fog off"] = "Odparowanie wył.", ["Coolant"] = "Płyn chłodz.", ["Ready %.0f°C"] = "Gotowe %.0f°C", ["Switch Webasto off"] = "Wyłącz Webasto", ["Switch Webasto on"] = "Włącz Webasto", ["Climate and Webasto panel on / off"] = "Panel klimy i Webasto wł. / wył." },
    cs = { ["Heating"] = "Topí", ["Cooling"] = "Chladí", ["Balanced"] = "Vyrovnáno", ["Ignition off"] = "Zapalování vypnuto", ["Engine cold"] = "Studený motor", ["Engine off"] = "Motor vypnutý", ["Off"] = "Vypnuto", ["Front blower on, clears in about 3 min"] = "Přední ventilátor zap., čisto za asi 3 min", ["Blower on, but the engine is still cold"] = "Ventilátor zap., ale motor je studený", ["The game clears the glass, engine must run"] = "Dělá to hra, motor musí běžet", ["Switch the bus power on"] = "Zapněte elektriku vozu", ["Not needed"] = "Není třeba", ["Electric bus, climate does not need the engine"] = "Elektrobus, klima nepotřebuje motor", ["Waiting"] = "Čeká", ["Starting"] = "Spouští se", ["Looking for the bus heater"] = "Hledá se topení vozu", ["Measuring"] = "Měří", ["Measuring the heater speed"] = "Měří se rychlost topení", ["Bus heats fast on its own, no help"] = "Vůz topí rychle sám, bez pomoci", ["Heater is average, small help"] = "Topení střední, malá pomoc", ["Heater is slow, helping"] = "Topení pomalé, pomáhám", ["Heater did not work, helping"] = "Topení nefunguje, pomáhám", ["No heater in this bus, helping"] = "Vůz nemá topení, pomáhám", ["Not available"] = "Nedostupné", ["Coolant temperature is not readable"] = "Teplotu chladiva nelze přečíst", ["Ready"] = "Připraveno", ["The climate can heat at full power"] = "Klima může topit naplno", ["Heater was switched off in the bus"] = "Topení vypnuto ve voze", ["No effect"] = "Bez účinku", ["This bus cannot be heated from outside"] = "Tento vůz nelze ohřát zvenčí", ["Stopped"] = "Zastaveno", ["Not warm after 15 minutes, switched off"] = "Neohřáto do 15 minut, vypnuto", ["Coolant is warm, switched itself off"] = "Voda ohřátá, samo se vypnulo", ["Preheats the coolant for the climate"] = "Předehřívá vodu pro klimu", ["Outside"] = "Venku", ["Climate"] = "Klimatizace", ["Cabin"] = "Uvnitř", ["Target"] = "Cíl", ["Switch climate off"] = "Vypnout klimu", ["Switch climate on"] = "Zapnout klimu", ["Heat"] = "Topit", ["Cool"] = "Chladit", ["Power"] = "Výkon", ["Anti-fog on"] = "Odmlžení zapnuto", ["Anti-fog off"] = "Odmlžení vypnuto", ["Coolant"] = "Chladivo", ["Ready %.0f°C"] = "Hotovo %.0f°C", ["Switch Webasto off"] = "Vypnout Webasto", ["Switch Webasto on"] = "Zapnout Webasto", ["Climate and Webasto panel on / off"] = "Panel klimy a Webasto zap. / vyp." },
    hu = { ["Heating"] = "Fűt", ["Cooling"] = "Hűt", ["Balanced"] = "Egyensúlyban", ["Ignition off"] = "Gyújtás ki", ["Engine cold"] = "Hideg a motor", ["Engine off"] = "A motor áll", ["Off"] = "Ki", ["Front blower on, clears in about 3 min"] = "Első ventilátor be, kb. 3 perc alatt tiszta", ["Blower on, but the engine is still cold"] = "Ventilátor be, de a motor még hideg", ["The game clears the glass, engine must run"] = "A játék intézi, a motornak járnia kell", ["Switch the bus power on"] = "Kapcsolja be a busz áramát", ["Not needed"] = "Nem kell", ["Electric bus, climate does not need the engine"] = "Elektromos busz, a klímához nem kell motor", ["Waiting"] = "Vár", ["Starting"] = "Indul", ["Looking for the bus heater"] = "A busz fűtésének keresése", ["Measuring"] = "Mérés", ["Measuring the heater speed"] = "A fűtés sebességének mérése", ["Bus heats fast on its own, no help"] = "A busz magától gyorsan melegszik", ["Heater is average, small help"] = "Közepes fűtés, kis rásegítés", ["Heater is slow, helping"] = "Lassú fűtés, rásegítés aktív", ["Heater did not work, helping"] = "A fűtés nem működött, rásegítés aktív", ["No heater in this bus, helping"] = "Nincs fűtés a buszban, rásegítés aktív", ["Not available"] = "Nem elérhető", ["Coolant temperature is not readable"] = "A hűtővíz hőfoka nem olvasható", ["Ready"] = "Kész", ["The climate can heat at full power"] = "A klíma teljes erővel fűthet", ["Heater was switched off in the bus"] = "A fűtést a buszban kikapcsolták", ["No effect"] = "Hatástalan", ["This bus cannot be heated from outside"] = "Ez a busz kívülről nem fűthető", ["Stopped"] = "Leállt", ["Not warm after 15 minutes, switched off"] = "15 perc alatt nem melegedett, kikapcsolt", ["Coolant is warm, switched itself off"] = "A víz meleg, magától kikapcsolt", ["Preheats the coolant for the climate"] = "Előmelegíti a vizet a klímához", ["Outside"] = "Kint", ["Climate"] = "Klíma", ["Cabin"] = "Utastér", ["Target"] = "Cél", ["Switch climate off"] = "Klíma ki", ["Switch climate on"] = "Klíma be", ["Heat"] = "Fűtés", ["Cool"] = "Hűtés", ["Power"] = "Erő", ["Anti-fog on"] = "Páramentesítés be", ["Anti-fog off"] = "Páramentesítés ki", ["Coolant"] = "Hűtővíz", ["Ready %.0f°C"] = "Kész %.0f°C", ["Switch Webasto off"] = "Webasto ki", ["Switch Webasto on"] = "Webasto be", ["Climate and Webasto panel on / off"] = "Klíma és Webasto panel be / ki" },
    fr = { ["Heating"] = "Chauffe", ["Cooling"] = "Refroidit", ["Balanced"] = "Stable", ["Ignition off"] = "Contact coupé", ["Engine cold"] = "Moteur froid", ["Engine off"] = "Moteur arrêté", ["Off"] = "Éteint", ["Front blower on, clears in about 3 min"] = "Soufflerie avant active, env. 3 min", ["Blower on, but the engine is still cold"] = "Soufflerie active, moteur encore froid", ["The game clears the glass, engine must run"] = "Géré par le jeu, moteur allumé", ["Switch the bus power on"] = "Mettez le bus sous tension", ["Not needed"] = "Inutile", ["Electric bus, climate does not need the engine"] = "Bus électrique, clim sans moteur", ["Waiting"] = "En attente", ["Starting"] = "Démarrage", ["Looking for the bus heater"] = "Recherche du chauffage du bus", ["Measuring"] = "Mesure", ["Measuring the heater speed"] = "Mesure de la vitesse de chauffe", ["Bus heats fast on its own, no help"] = "Le bus chauffe vite, aucune aide", ["Heater is average, small help"] = "Chauffage moyen, petite aide", ["Heater is slow, helping"] = "Chauffage lent, aide active", ["Heater did not work, helping"] = "Chauffage sans effet, aide active", ["No heater in this bus, helping"] = "Pas de chauffage, aide active", ["Not available"] = "Indisponible", ["Coolant temperature is not readable"] = "Température d'eau illisible", ["Ready"] = "Prêt", ["The climate can heat at full power"] = "Chauffage possible à pleine puissance", ["Heater was switched off in the bus"] = "Chauffage coupé depuis le bus", ["No effect"] = "Sans effet", ["This bus cannot be heated from outside"] = "Ce bus ne peut pas être préchauffé", ["Stopped"] = "Arrêté", ["Not warm after 15 minutes, switched off"] = "Pas chaud après 15 min, arrêté", ["Coolant is warm, switched itself off"] = "Eau chaude, arrêt automatique", ["Preheats the coolant for the climate"] = "Préchauffe l'eau pour la clim", ["Outside"] = "Extérieur", ["Climate"] = "Climatisation", ["Cabin"] = "Habitacle", ["Target"] = "Consigne", ["Switch climate off"] = "Couper la clim", ["Switch climate on"] = "Allumer la clim", ["Heat"] = "Chaud", ["Cool"] = "Froid", ["Power"] = "Puissance", ["Anti-fog on"] = "Antibuée activé", ["Anti-fog off"] = "Antibuée coupé", ["Coolant"] = "Eau moteur", ["Ready %.0f°C"] = "Prêt %.0f°C", ["Switch Webasto off"] = "Couper le Webasto", ["Switch Webasto on"] = "Allumer le Webasto", ["Climate and Webasto panel on / off"] = "Panneau clim et Webasto marche / arrêt" },
    ru = { ["Heating"] = "Нагрев", ["Cooling"] = "Охлаждение", ["Balanced"] = "Стабильно", ["Ignition off"] = "Зажигание выкл.", ["Engine cold"] = "Двигатель холодный", ["Engine off"] = "Двигатель выкл.", ["Off"] = "Выкл.", ["Front blower on, clears in about 3 min"] = "Обдув стекла вкл., чисто через 3 мин", ["Blower on, but the engine is still cold"] = "Обдув вкл., но двигатель ещё холодный", ["The game clears the glass, engine must run"] = "Это делает игра, двигатель должен работать", ["Switch the bus power on"] = "Включите питание автобуса", ["Not needed"] = "Не требуется", ["Electric bus, climate does not need the engine"] = "Электробус, климат не зависит от двигателя", ["Waiting"] = "Ожидание", ["Starting"] = "Запуск", ["Looking for the bus heater"] = "Поиск отопителя автобуса", ["Measuring"] = "Измерение", ["Measuring the heater speed"] = "Измеряется скорость нагрева", ["Bus heats fast on its own, no help"] = "Автобус греется быстро, без помощи", ["Heater is average, small help"] = "Отопитель средний, небольшая помощь", ["Heater is slow, helping"] = "Отопитель медленный, помощь включена", ["Heater did not work, helping"] = "Отопитель не сработал, помощь включена", ["No heater in this bus, helping"] = "Отопителя нет, помощь включена", ["Not available"] = "Недоступно", ["Coolant temperature is not readable"] = "Температура ОЖ недоступна", ["Ready"] = "Готово", ["The climate can heat at full power"] = "Климат может греть на полную", ["Heater was switched off in the bus"] = "Отопитель выключен в автобусе", ["No effect"] = "Без эффекта", ["This bus cannot be heated from outside"] = "Этот автобус нельзя прогреть извне", ["Stopped"] = "Остановлено", ["Not warm after 15 minutes, switched off"] = "Не прогрелся за 15 минут, выключено", ["Coolant is warm, switched itself off"] = "Прогрето, отключилось само", ["Preheats the coolant for the climate"] = "Прогревает ОЖ для климата", ["%s °C/s"] = "%s °C/с", ["Outside"] = "Снаружи", ["Climate"] = "Климат", ["Cabin"] = "Салон", ["Target"] = "Цель", ["Switch climate off"] = "Выкл. климат", ["Switch climate on"] = "Включить климат", ["Auto"] = "Авто", ["Heat"] = "Нагрев", ["Cool"] = "Холод", ["Power"] = "Мощность", ["Anti-fog on"] = "Антизапотевание вкл.", ["Anti-fog off"] = "Антизапотевание выкл.", ["Coolant"] = "Темп. ОЖ", ["Ready %.0f°C"] = "Готово %.0f°C", ["Switch Webasto off"] = "Выключить Webasto", ["Switch Webasto on"] = "Включить Webasto", ["Climate and Webasto panel on / off"] = "Панель климата и Webasto вкл. / выкл." },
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
  PANEL_ID       = "aegis_ac",
  TOGGLE_KEY     = "KeyU",
  ANCHOR         = "left",
  POS_X          = 14,
  POS_Y          = 0,
  WIDTH          = 264,

  DT_PHYSICS     = 0.10,   -- 10 Hz physics loop
  DT_UI_MIN      = 0.25,   -- 4 Hz panel refresh, only while open

  -- defaults, every new bus starts from these
  DEF_TARGET     = 17.0,
  DEF_POWER      = 1.00,
  DEF_MODE       = "AUTO", -- AUTO | HEAT | COOL

  MIN_TARGET     = 14.0,
  MAX_TARGET     = 26.0,
  STEP_TARGET    = 0.5,

  MIN_POWER      = 0.50,
  MAX_POWER      = 3.00,
  STEP_POWER     = 0.25,

  -- delta physics tuning
  DEADBAND_C     = 0.20,   -- dead zone around the target, stops hunting
  PROP_SPAN_C    = 1.25,   -- only ease off in the last 1.25 C
  MIN_PROP       = 0.12,   -- minimum push near the target
  BASE_HEAT_RATE = 0.14,   -- base heating C/s at 1.00x
  BASE_COOL_RATE = 0.14,   -- base cooling C/s at 1.00x
  POWER_GAMMA    = 1.25,   -- power curve: 0.5x ~0.06 C/s, 1x 0.14, 3x ~0.55
  ENG_COLD_C     = 25.0,   -- below this coolant gives no heat
  ENG_WARM_C     = 62.0,   -- full heat from here
  ENG_MIN_RPM    = 300.0,  -- compressor needs at least this rpm
  MAX_BUS_DT     = 5.0,    -- bigger jumps = teleport or bus change

  -- colors: transparent bg, white values, silver labels
  COL_BG         = "#08090A8C",
  COL_DIV        = "#FFFFFF24",
  COL_TEXT       = "#FFFFFF",
  COL_LABEL      = "#D5D8DC",
  COL_ICE        = "#8FE3FF",
  COL_WARM       = "#FFC46B",
  COL_OK         = "#7DF0B0",
  COL_ALERT      = "#FF8A7A",
  COL_IDLE       = "#FFFFFF16",
}

local EV_PATH_PATTERNS = {
  "bluebus",
  "lf12e",
  "_electric",
  "electric_",
  "e%-millennium",
  "e_solaris",
  "ebus",
  "elektro",
}

local READ_VARS = {
  "Cabinair_Temp",
  "elec_busbar_main",
  "elec_busbar_master",
  "engine_on",
  "engine_n",
  "engine_temperature",
  "engine_temperatur",
  "Velocity",
  "BatteryTrue",
  "hybrid_true",
  "antrieb_hybrid_mode",
  "engine_n_HYBRID",
  "e_motor_on",
  "fanheater_t_target",
  "cabinair_Vrate_fanheater",
}

-- ---- live state (never saved) ----
local ST = {
  has_ui            = true,
  has_write         = true,
  err_count         = 0,
  ui_err_logged     = false,

  in_bus            = false,
  bus_file          = nil,
  is_ev             = false,
  is_hybrid         = false,

  panel_open        = false,
  panel_built       = false,
  owns_focus        = false,
  focus_guard_t     = 0.0,
  slider_hold_t     = 0.0,

  ac_enabled        = false,
  anti_fog          = false,
  fan               = nil,      -- anti fog: what the front blower gets each frame, nil = no such blower here
  fan_note          = nil,      -- POWER | COLD | ON | GAME
  target_temp       = CFG.DEF_TARGET,
  power_mult        = CFG.DEF_POWER,
  mode              = CFG.DEF_MODE,

  last_written_temp = nil,
  last_phys_time    = nil,
  ui_acc            = 0.0,
  last_ui_sig       = nil,

  -- last readings, for the panel
  cur_cabin         = nil,
  cur_outside       = nil,
  cur_engine        = nil,
  elec_ok           = false,
  status_code       = "OFF", -- OFF | NO_POWER | COLD_ENG | NO_ENG | HEAT | COOL | BAL
  last_ac_rate      = 0.0,
}

-- reused write tables so the loop makes no garbage
local WRITE_TEMP_ONLY = { Cabinair_Temp = 17.0 }
local WRITE_TEMP_FOG  = { Cabinair_Temp = 17.0, Cabinair_absHum = 0.0, Cabinair_relHum = 0.0 }
local WRITE_FOG_ONLY  = { Cabinair_absHum = 0.0, Cabinair_relHum = 0.0 }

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

-- round to the slider step
local function snap_step(v, step, lo, hi)
  local snapped = math_floor((v / step) + 0.5) * step
  return clamp(snapped, lo, hi)
end

-- log an error once in a while
local function log_err(msg)
  if ST.err_count >= 10 then return end
  ST.err_count = ST.err_count + 1
  if omsi and type(omsi.warn) == "function" then
    pcall(omsi.warn, "[aegis_ac] " .. tostring(msg))
  end
end

-- check that we got the permissions we need
local function check_permissions()
  if not omsi or type(omsi.plugin) ~= "table" or type(omsi.plugin.permissions) ~= "function" then
    return
  end
  local ok, list = pcall(omsi.plugin.permissions)
  if not ok or type(list) ~= "table" then return end
  local granted = {}
  for i = 1, #list do
    granted[list[i]] = true
  end
  ST.has_ui    = (granted.ui == true)
  ST.has_write = (granted.vehicle_write == true)
end

-- are we sitting in a bus
local function has_vehicle()
  if not omsi or type(omsi.has_vehicle) ~= "function" then return false end
  local ok, v = pcall(omsi.has_vehicle)
  return ok and v == true
end

-- game clock in seconds
local function game_time_now()
  if omsi and type(omsi.time) == "function" then
    local ok, t = pcall(omsi.time)
    if ok and finite(t) ~= nil then return t end
  end
  return nil
end

-- read a list of bus variables safely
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
  if type(omsi.var) == "function" then
    for i = 1, #names do
      local n = names[i]
      local ok, v = pcall(omsi.var, n)
      if ok then
        local fv = finite(v)
        if fv ~= nil then out[n] = fv end
      end
    end
  end
  return out
end

-- write bus variables safely
local function write_bus_vars(tbl)
  if not ST.has_write or not omsi then return false end
  if type(omsi.bus) == "table" and type(omsi.bus.set_vars) == "function" then
    local ok, cnt = pcall(omsi.bus.set_vars, tbl)
    if ok and type(cnt) == "number" then
      return cnt > 0
    end
  end
  if type(omsi.set_var) == "function" then
    local ok_any = false
    for k, v in pairs(tbl) do
      local ok, r = pcall(omsi.set_var, k, v)
      if ok and r then ok_any = true end
    end
    return ok_any
  end
  return false
end

-- outside temp from the weather
local function read_outside_temp()
  if omsi and type(omsi.sys) == "function" then
    local ok, v = pcall(omsi.sys, "Weather_Temperature")
    if ok and finite(v) ~= nil then return v end
  end
  if omsi and type(omsi.weather) == "table" and type(omsi.weather.temperature) == "function" then
    local ok, v = pcall(omsi.weather.temperature)
    if ok and finite(v) ~= nil then return v end
  end
  return nil
end

-- ---- vehicle type (ev / hybrid / diesel) and reset on new bus ----
local function detect_vehicle_powertrain(live_vars)
  local fpath = nil
  if omsi and type(omsi.bus) == "table" and type(omsi.bus.file) == "function" then
    local ok, v = pcall(omsi.bus.file)
    if ok and type(v) == "string" then fpath = v end
  end
  ST.bus_file = fpath
  local low = fpath and str_lower(fpath) or ""

  local is_ev = false
  for i = 1, #EV_PATH_PATTERNS do
    if str_find(low, EV_PATH_PATTERNS[i]) then
      is_ev = true
      break
    end
  end

  local is_hyb = (not is_ev) and (str_find(low, "hybrid") ~= nil or str_find(low, "_hyb") ~= nil or str_find(low, "hyb_") ~= nil)

  -- double check with live vars. having battery gauge vars does not mean EV
  -- (diesel Sprinter and Solaris have them too), only BatteryTrue = 1 counts
  if type(live_vars) == "table" and not is_ev then
    if (live_vars.hybrid_true or 0) > 0.5
       or live_vars.antrieb_hybrid_mode ~= nil
       or live_vars.engine_n_HYBRID ~= nil then
      is_hyb = true
    end
    if (live_vars.BatteryTrue or 0) > 0.5 and not is_hyb then
      is_ev = true
    end
  end

  ST.is_ev     = is_ev
  ST.is_hybrid = is_hyb and (not is_ev)
end

-- ---- smart webasto (coolant preheater) ----
-- 1) turns on the bus own heater and checks from the bus that it really burns
-- 2) measures the real warm up rate: fast = leave it, medium = small boost, slow/none = we fill the gap
-- 3) at WB.READY_C both the boost and the heater stop
-- this is the ONLY place that writes engine_temperature, and it does nothing while off
local WB = {
  READY_C     = CFG.ENG_WARM_C, -- coolant temp where the heating has full power
  TARGET_RATE = 0.20,           -- total C/s we aim for, 20 -> 62 C in ~3.5 min
  FAST_RATE   = 0.18,           -- bus heats faster than this: hands off
  FAST_KEEP   = 0.14,           -- stays "fast" until it drops under this
  MED_RATE    = 0.06,
  MED_CAP     = 0.08,           -- max boost for medium heaters
  RAMP        = 0.05,           -- boost ramp per second, no sudden jumps
  PROBE_SEC   = 1.5,            -- time given to a switch to start the heater
  BURNER_SEC  = 14.0,           -- 10 s pre-run plus margin
  AUTO_SEC    = 3.0,            -- switched off sooner than this = the bus did it, not the driver
  WIN_SEC     = 6.0,            -- rate measuring window
  MAX_SEC     = 900.0,          -- safety limit, 15 min
  MAX_JUMP    = 2.0,            -- bigger steps are not measured

  SWITCHES = {
    "standheizung_switch_signal", "cp_hcp_aux_heater_target", "cp_konvekta_aux_heater_target",
    "taster_standheizung_target", "cp_zusatzheizung_targeton", "cp_taster_standheizung_target",
    "cp_taster_standheizung",
  },
  READ = {
    "engine_temperature", "engine_temperatur", "elec_busbar_main", "elec_busbar_master",
    "standheizung_running", "zusatzheizung_running", "standheizung_stufe2",
    "standheizung_switch_signal", "cp_hcp_aux_heater_target", "cp_konvekta_aux_heater_target",
    "taster_standheizung_target", "cp_zusatzheizung_targeton", "cp_taster_standheizung_target",
    "cp_taster_standheizung",
  },

  on = false,
  phase = "OFF",  -- OFF | PROBE | MEASURE | RUN | NO_POWER | READY | DRIVER | FAIL | TIMEOUT | NO_SENSOR
}

-- is the electric busbar on
local function elec_from(v)
  local busbar = v.elec_busbar_main
  if busbar == nil then busbar = v.elec_busbar_master end
  if busbar ~= nil then return busbar > 0.5 end
  if omsi and type(omsi.bus) == "table" and type(omsi.bus.state) == "function" then
    local ok_st, bs = pcall(omsi.bus.state)
    return ok_st and type(bs) == "table" and bs.electrics == true
  end
  return false
end

-- clear the measuring state
function WB.restart()
  WB.probe_i, WB.probe_t, WB.probe_prev = 0, 0.0, nil
  WB.sw, WB.native, WB.cls = nil, false, nil
  WB.assist, WB.last = 0.0, nil
  WB.phase_t, WB.bad = 0.0, 0
  WB.win_t, WB.win_nat, WB.win_push, WB.win_t0 = 0.0, 0.0, 0.0, nil
  WB.phase = "PROBE"
end

-- full reset, new bus
function WB.reset()
  WB.restart()
  WB.on, WB.owned, WB.run_t, WB.phase, WB.tried = false, nil, 0.0, "OFF", false
end

-- flip one heater switch
function WB.set_switch(name, value)
  return write_bus_vars({ [name] = value })
end

-- webasto button pressed
function WB.start()
  if ST.is_ev or not ST.has_write then return end
  WB.reset()
  WB.on, WB.phase = true, "PROBE"
end

-- keep_switch: driver turned the heater off himself, dont touch the switch
function WB.stop(phase, keep_switch)
  if WB.on and not keep_switch then
    if WB.phase == "PROBE" and WB.probe_i > 0 and WB.probe_prev ~= nil then
      WB.set_switch(WB.SWITCHES[WB.probe_i], WB.probe_prev)
    end
    if WB.owned ~= nil then WB.set_switch(WB.owned, 0) end -- only turn off what we turned on
  end
  WB.on, WB.owned, WB.assist, WB.last = false, nil, 0.0, nil
  WB.phase = phase or "OFF"
end

-- start a new measuring window
local function wb_new_window(te)
  WB.win_t, WB.win_nat, WB.win_push, WB.win_t0 = 0.0, 0.0, 0.0, te
end

-- fast / medium / slow from the measured rate
local function wb_classify(rate)
  if rate >= WB.FAST_RATE or (WB.cls == "fast" and rate >= WB.FAST_KEEP) then return "fast" end
  if not WB.native then return "none" end
  if rate >= WB.MED_RATE then return "medium" end
  return "slow"
end

-- try the known heater switches one by one until one burns
local function wb_probe(v, dt)
  local running = (v.standheizung_running or 0) > 0.5 or (v.zusatzheizung_running or 0) > 0.5
  if running then
    if WB.probe_i > 0 then
      WB.sw = WB.SWITCHES[WB.probe_i]
      if (WB.probe_prev or 0) < 0.5 then WB.owned = WB.sw end
    else
      -- heater already running without us, just find its switch and watch it
      for i = 1, #WB.SWITCHES do
        if (v[WB.SWITCHES[i]] or 0) > 0.5 then WB.sw = WB.SWITCHES[i]; break end
      end
    end
    WB.native, WB.phase, WB.phase_t = true, "MEASURE", 0.0
    return
  end
  if WB.probe_i > 0 then
    WB.probe_t = WB.probe_t + dt
    if WB.probe_t < WB.PROBE_SEC then return end
    WB.set_switch(WB.SWITCHES[WB.probe_i], WB.probe_prev) -- did not work, put it back
  end
  for i = WB.probe_i + 1, #WB.SWITCHES do
    local cur = v[WB.SWITCHES[i]]
    if cur ~= nil then
      WB.probe_i, WB.probe_t, WB.probe_prev = i, 0.0, cur
      WB.tried = true
      WB.set_switch(WB.SWITCHES[i], 1)
      return
    end
  end
  WB.probe_i, WB.probe_prev, WB.owned = 0, nil, nil
  WB.native, WB.cls, WB.phase, WB.phase_t = false, "none", "RUN", 0.0
end

-- one webasto step
local function wb_step(dt)
  if not WB.on or dt <= 0.0 then return end
  local v = read_bus_vars(WB.READ)
  local key = (v.engine_temperature ~= nil) and "engine_temperature" or "engine_temperatur"
  local te = v[key]
  if te == nil then return WB.stop("NO_SENSOR") end
  ST.cur_engine = te
  if te >= WB.READY_C then return WB.stop("READY") end

  if not elec_from(v) then
    if WB.phase ~= "NO_POWER" then
      if WB.phase == "PROBE" and WB.probe_i > 0 and WB.probe_prev ~= nil then
        WB.set_switch(WB.SWITCHES[WB.probe_i], WB.probe_prev)
      end
      WB.restart()
      WB.phase = "NO_POWER"
    end
    return
  elseif WB.phase == "NO_POWER" then
    WB.phase = "PROBE"
  end

  WB.run_t = WB.run_t + dt
  if WB.run_t > WB.MAX_SEC then return WB.stop("TIMEOUT") end

  if WB.phase == "PROBE" then
    wb_probe(v, dt)
    WB.last = te
    wb_new_window(te)
    return
  end

  -- switch went off while running: driver (or the bus) did it, so we stop too
  if WB.sw ~= nil and (v[WB.sw] or 0) < 0.5 then
    if WB.phase_t > WB.AUTO_SEC then return WB.stop("DRIVER", true) end
    WB.sw, WB.owned = nil, nil -- off right away = the bus automatic, go on as if there is no heater
  end
  WB.native = (v.standheizung_running or 0) > 0.5 or (v.zusatzheizung_running or 0) > 0.5
  WB.phase_t = WB.phase_t + dt

  -- what the bus changed on its own (heater + engine - losses)
  local delta = te - (WB.last or te)
  if math_abs(delta) > WB.MAX_JUMP then
    delta = 0.0
    wb_new_window(te)
  end

  if WB.phase == "MEASURE" and v.standheizung_stufe2 ~= nil and v.standheizung_stufe2 < 0.5
     and WB.phase_t < WB.BURNER_SEC then
    WB.last = te
    wb_new_window(te)
    return
  end

  WB.win_t   = WB.win_t + dt
  WB.win_nat = WB.win_nat + delta
  if WB.win_t >= WB.WIN_SEC then
    WB.rate  = WB.win_nat / WB.win_t
    WB.cls   = wb_classify(WB.rate)
    WB.phase = "RUN"
    -- our heat does not stay in the bus, stop writing for nothing
    if WB.win_push > 0.5 and (te - (WB.win_t0 or te)) < 0.1 * WB.win_push then
      WB.bad = WB.bad + 1
      if WB.bad >= 2 then return WB.stop("FAIL") end
    else
      WB.bad = 0
    end
    wb_new_window(te)
  end

  local want = 0.0
  if WB.phase == "RUN" and WB.cls ~= "fast" and ST.has_write then
    local cap = (WB.cls == "medium") and WB.MED_CAP or WB.TARGET_RATE
    want = clamp(WB.TARGET_RATE - math_max(0.0, WB.rate or 0.0), 0.0, cap)
  end
  if want > WB.assist then
    WB.assist = math_min(want, WB.assist + WB.RAMP * dt)
  else
    WB.assist = want
  end

  if WB.assist > 0.0 then
    local add = math_min(WB.assist * dt, WB.READY_C - te)
    write_bus_vars({ [key] = te + add })
    WB.win_push = WB.win_push + add
    WB.last = te + add
    ST.cur_engine = WB.last
  else
    WB.last = te
  end
end

-- give the mouse back to the game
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
  ST.panel_open        = false
  ST.panel_built       = false
  ST.last_ui_sig       = nil
  ST.slider_hold_t     = 0.0
  if ST.has_ui and omsi and type(omsi.ui) == "table" and type(omsi.ui.remove) == "function" then
    pcall(omsi.ui.remove, CFG.PANEL_ID)
  end
  if also_unfocus ~= false then
    release_focus()
  else
    ST.owns_focus = false
  end
end

-- new bus: everything back to default
local function reset_for_new_vehicle()
  if ST.ac_enabled and omsi and type(omsi.log) == "function" then pcall(omsi.log, "[aegis_ac] new bus, everything back to default") end
  close_panel(true)
  WB.reset()
  ST.ac_enabled        = false
  ST.anti_fog          = false
  ST.fan, ST.fan_note  = nil, nil
  ST.target_temp       = CFG.DEF_TARGET
  ST.power_mult        = CFG.DEF_POWER
  ST.mode              = CFG.DEF_MODE
  ST.last_written_temp = nil
  ST.last_phys_time    = nil
  ST.cur_cabin         = nil
  ST.cur_outside       = nil
  ST.cur_engine        = nil
  ST.elec_ok           = false
  ST.status_code       = "OFF"
  ST.last_ac_rate      = 0.0
  ST.is_ev             = false
  ST.is_hybrid         = false
  ST.bus_file          = nil

  if has_vehicle() then
    ST.in_bus = true
    local v = read_bus_vars(READ_VARS)
    detect_vehicle_powertrain(v)
    ST.cur_cabin   = v.Cabinair_Temp
    ST.cur_outside = read_outside_temp()
    ST.cur_engine  = v.engine_temperature or v.engine_temperatur
  else
    ST.in_bus = false
  end
end

-- anti fog: the game (0.3.64) ignores the humidity vars, but it reads the blower at the windscreen.
-- hot air there dries the glass. buses without these vars: the game blows on its own while the engine runs
local function step_fan(v, elec_ok)
  ST.fan = nil
  if not ST.anti_fog then ST.fan_note = nil; return end
  if v.cabinair_Vrate_fanheater == nil then ST.fan_note = "GAME"; return end
  if not elec_ok then ST.fan_note = "POWER"; return end
  local cabin = v.Cabinair_Temp or 15.0
  local water = ST.is_ev and 75.0 or v.engine_temperature or v.engine_temperatur or 0.0
  ST.fan_note = water >= 45.0 and "ON" or "COLD"
  ST.fan = { cabinair_Vrate_fanheater = 0.1 }
  if v.fanheater_t_target ~= nil then ST.fan.fanheater_t_target = cabin + math_max(0.0, water - cabin) * 0.5 end
end

-- ---- climate physics, 10 Hz ----
local function step_hvac_physics(dt)
  if not has_vehicle() then
    if ST.in_bus then
      reset_for_new_vehicle()
    end
    return
  end

  if not ST.in_bus then
    reset_for_new_vehicle()
  end

  -- all off and panel closed: do nothing at all
  if (not ST.ac_enabled) and (not ST.anti_fog) and (not ST.panel_open) then
    ST.last_written_temp = nil
    ST.status_code       = "OFF"
    ST.last_ac_rate      = 0.0
    ST.fan               = nil
    return
  end

  local v = read_bus_vars(READ_VARS)
  -- ev vars can be 0 on the first frame, upgrade later if needed
  if (not ST.is_ev) and (not ST.is_hybrid) and (v.BatteryTrue or 0) > 0.5 then
    detect_vehicle_powertrain(v)
  end

  local cur_temp = v.Cabinair_Temp
  local out_temp = read_outside_temp()
  local eng_temp = v.engine_temperature or v.engine_temperatur

  ST.cur_cabin   = cur_temp
  ST.bus_cabin   = cur_temp -- what the bus really has, for the log
  ST.cur_outside = out_temp
  ST.cur_engine  = eng_temp

  -- is there power
  local elec_ok = elec_from(v)
  ST.elec_ok = elec_ok
  step_fan(v, elec_ok)

  -- thermostat off: never write Cabinair_Temp
  if not ST.ac_enabled then
    ST.last_written_temp = nil
    ST.status_code       = "OFF"
    ST.last_ac_rate      = 0.0
    if ST.anti_fog then
      write_bus_vars(WRITE_FOG_ONLY)
    end
    return
  end

  -- no power, no heating or cooling
  if not elec_ok then
    ST.last_written_temp = nil
    ST.status_code       = "NO_POWER"
    ST.last_ac_rate      = 0.0
    if ST.anti_fog then
      write_bus_vars(WRITE_FOG_ONLY)
    end
    return
  end

  if cur_temp == nil then
    if ST.anti_fog then write_bus_vars(WRITE_FOG_ONLY) end
    return
  end

  -- what the bus itself changed (doors, windows, own heater)
  local bus_dT = 0.0
  if ST.last_written_temp ~= nil then
    bus_dT = cur_temp - ST.last_written_temp
    if math_abs(bus_dT) > CFG.MAX_BUS_DT then
      -- bus was reset or teleported
      bus_dT = 0.0
      ST.last_written_temp = cur_temp
    end
  end

  local target = ST.target_temp
  local err    = target - cur_temp
  local mode   = ST.mode

  local allow_heat = (mode == "AUTO" or mode == "HEAT")
  local allow_cool = (mode == "AUTO" or mode == "COOL")

  local want_heat = allow_heat and (err > CFG.DEADBAND_C)
  local want_cool = allow_cool and (err < -CFG.DEADBAND_C)

  -- heat available: ev always 1, diesel/hybrid by coolant 25 -> 62 C
  local heat_avail = 1.0
  if not ST.is_ev then
    local et = eng_temp or out_temp or 20.0
    if et <= CFG.ENG_COLD_C then
      heat_avail = 0.04
    elseif et >= CFG.ENG_WARM_C then
      heat_avail = 1.0
    else
      heat_avail = 0.04 + 0.96 * ((et - CFG.ENG_COLD_C) / (CFG.ENG_WARM_C - CFG.ENG_COLD_C))
    end
  end

  -- cooling available: ev always 1, others need the engine running
  local cool_avail = 1.0
  if not ST.is_ev then
    local eng_running = ((v.engine_on or 0) > 0.5) or ((v.engine_n or 0) > CFG.ENG_MIN_RPM)
      or (v.e_motor_on or 0) > 0.5   -- hybrid: the diesel stops at the bus stop, the electric motor keeps the compressor going
    cool_avail = eng_running and 1.0 or 0.0
  end

  -- power curve
  local pwr_eff = ST.power_mult ^ CFG.POWER_GAMMA

  -- proportional part, full power until close to the target
  local desired_rate = 0.0
  local ac_dT = 0.0
  if want_heat then
    local prop = (err >= CFG.PROP_SPAN_C) and 1.0 or clamp(err / CFG.PROP_SPAN_C, CFG.MIN_PROP, 1.0)
    desired_rate = CFG.BASE_HEAT_RATE * prop * pwr_eff * heat_avail
    ac_dT = math_min(desired_rate * dt, err)
    ST.last_ac_rate = desired_rate
    if (not ST.is_ev) and ((eng_temp or 0) < 30.0) then
      ST.status_code = "COLD_ENG"
    else
      ST.status_code = "HEAT"
    end
  elseif want_cool then
    local prop = ((-err) >= CFG.PROP_SPAN_C) and 1.0 or clamp((-err) / CFG.PROP_SPAN_C, CFG.MIN_PROP, 1.0)
    desired_rate = -(CFG.BASE_COOL_RATE * prop * pwr_eff * cool_avail)
    ac_dT = -math_min((-desired_rate) * dt, -err)
    ST.last_ac_rate = desired_rate
    if cool_avail <= 0.0 then
      ST.status_code = "NO_ENG"
    else
      ST.status_code = "COOL"
    end
  else
    ST.last_ac_rate = 0.0
    ST.status_code  = "BAL"
  end

  -- keep the natural door/window effect, only balance the bus own heater:
  -- never remove cold or summer heat coming in from outside
  -- when outside is colder, a positive bus_dT is the bus heater: cap it at the target
  -- and at the selected power so 0.5x stays gentle
  local new_temp = cur_temp + ac_dT
  local is_bus_heater_push = (bus_dT > 0.0) and (out_temp ~= nil) and (out_temp < cur_temp)
  if allow_heat and is_bus_heater_push then
    if cur_temp >= target then
      local clipped = cur_temp - bus_dT
      if clipped < target then clipped = target end
      new_temp = clipped + ac_dT
    elseif want_heat then
      local base_without_heater = cur_temp - bus_dT
      local max_step = math_min(desired_rate * dt, math_max(0.0, target - base_without_heater))
      if (bus_dT + ac_dT) > max_step then
        new_temp = base_without_heater + max_step
      end
    end
  end

  -- only writes Cabinair_Temp (and humidity if anti fog is on)
  if ST.anti_fog then
    WRITE_TEMP_FOG.Cabinair_Temp = new_temp
    write_bus_vars(WRITE_TEMP_FOG)
  else
    WRITE_TEMP_ONLY.Cabinair_Temp = new_temp
    write_bus_vars(WRITE_TEMP_ONLY)
  end
  ST.last_written_temp = new_temp
  ST.cur_cabin         = new_temp
end

-- ---- panel ui ----
local UI = { t = 0.0, sent = {} }

local function de(s) -- decimal sign of the language
  return I18N.num(s)
end

-- text, color, pulse
local function status_info()
  local sc = ST.status_code
  if sc == "HEAT" then return T("Heating"), CFG.COL_WARM, true
  elseif sc == "COOL" then return T("Cooling"), CFG.COL_ICE, true
  elseif sc == "BAL" then return T("Balanced"), CFG.COL_OK, false
  elseif sc == "NO_POWER" then return T("Ignition off"), CFG.COL_ALERT, false
  elseif sc == "COLD_ENG" then return T("Engine cold"), CFG.COL_WARM, true
  elseif sc == "NO_ENG" then return T("Engine off"), CFG.COL_ALERT, false
  end
  return T("Off"), CFG.COL_LABEL, false
end

-- what anti fog does in this bus
local function fog_hint()
  local n = ST.fan_note
  if n == "ON" then return T("Front blower on, clears in about 3 min")
  elseif n == "COLD" then return T("Blower on, but the engine is still cold")
  elseif n == "GAME" then return T("The game clears the glass, engine must run")
  elseif n == "POWER" then return T("Switch the bus power on")
  end
  return " "
end

-- state text, color, pulse, hint
local function wb_info()
  if ST.is_ev then
    return T("Not needed"), CFG.COL_LABEL, false, T("Electric bus, climate does not need the engine")
  end
  local p = WB.phase
  if WB.on then
    if p == "NO_POWER" then
      return T("Waiting"), CFG.COL_ALERT, false, T("Switch the bus power on")
    elseif p == "PROBE" then
      return T("Starting"), CFG.COL_WARM, true, T("Looking for the bus heater")
    elseif p == "MEASURE" then
      return T("Measuring"), CFG.COL_WARM, true, T("Measuring the heater speed")
    end
    if WB.cls == "fast" then
      return T("Heating"), CFG.COL_WARM, true, T("Bus heats fast on its own, no help")
    elseif WB.cls == "medium" then
      return T("Heating"), CFG.COL_WARM, true, T("Heater is average, small help")
    elseif WB.cls == "slow" then
      return T("Heating"), CFG.COL_WARM, true, T("Heater is slow, helping")
    end
    return T("Heating"), CFG.COL_WARM, true, WB.tried and T("Heater did not work, helping") or T("No heater in this bus, helping")
  end
  if ST.cur_engine == nil then
    return T("Not available"), CFG.COL_LABEL, false, T("Coolant temperature is not readable")
  elseif ST.cur_engine >= WB.READY_C then
    return T("Ready"), CFG.COL_OK, false, T("The climate can heat at full power")
  elseif p == "DRIVER" then
    return T("Off"), CFG.COL_LABEL, false, T("Heater was switched off in the bus")
  elseif p == "FAIL" then
    return T("No effect"), CFG.COL_ALERT, false, T("This bus cannot be heated from outside")
  elseif p == "TIMEOUT" then
    return T("Stopped"), CFG.COL_ALERT, false, T("Not warm after 15 minutes, switched off")
  elseif p == "READY" then
    return T("Off"), CFG.COL_LABEL, false, T("Coolant is warm, switched itself off")
  end
  return T("Off"), CFG.COL_LABEL, false, T("Preheats the coolant for the climate")
end

-- temp to text
local function fmt_temp(val, decimals)
  if val == nil then return "—" end
  return de(str_fmt((decimals == 0) and "%.0f°C" or "%.1f°C", val))
end

-- live C/s text and color
local function format_live_rate()
  local r = ST.last_ac_rate or 0.0
  if (not ST.ac_enabled) or math_abs(r) < 0.005 then
    return T("%s °C/s", de("0.00")), CFG.COL_LABEL
  elseif r > 0.0 then
    return T("%s °C/s", de(str_fmt("+%.2f", r))), CFG.COL_WARM
  end
  return T("%s °C/s", de(str_fmt("%.2f", r))), CFG.COL_ICE
end

local function fmt_power() return de(str_fmt("%.2fx", ST.power_mult)) end
-- a number only while the climate is on, else it looks like it is working
local function fmt_target()
  if not ST.ac_enabled then return T("Off") end
  return de(str_fmt("%.1f°C", ST.target_temp))
end

-- picking a temperature or mode also switches the climate on
local function climate_on()
  if ST.ac_enabled then return end
  ST.ac_enabled        = true
  ST.last_written_temp = ST.cur_cabin
end

-- add alpha to a color
local function alpha(rgb, a)
  return str_fmt("%s%02X", rgb, clamp(math_floor(a * 255 + 0.5), 0, 255))
end

-- breathing light 0..1, dim when off
local function breathe(active, col)
  if col == CFG.COL_LABEL then return -1.3 end
  if not active then return 0.55 end
  return 0.5 + 0.5 * math.sin(UI.t * 3.9)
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
local function led_bar(id, value, rgb, glow)
  return {
    { type = "bar", id = id .. "_a", value = value, height = 2, color = alpha(rgb, 0.10 + 0.32 * glow), background = "#00000000" },
    { type = "bar", id = id .. "_c", value = value, height = 3, color = alpha(rgb, 0.72 + 0.28 * glow), background = "#FFFFFF1C" },
    { type = "bar", id = id .. "_b", value = value, height = 2, color = alpha(rgb, 0.10 + 0.32 * glow), background = "#00000000" },
  }
end

-- update one light bar
local function put_led(id, value, rgb, glow)
  local halo, core = alpha(rgb, 0.10 + 0.32 * glow), alpha(rgb, 0.72 + 0.28 * glow)
  local vs = str_fmt("%.3f", value)
  local ok = put(id .. "_a", halo .. vs, { value = value, color = halo })
  ok = put(id .. "_c", core .. vs, { value = value, color = core }) and ok
  return put(id .. "_b", halo .. vs, { value = value, color = halo }) and ok
end

-- webasto progress 0..1
local function wb_ratio()
  return clamp((ST.cur_engine or 0.0) / WB.READY_C, 0.0, 1.0)
end

-- move the lights
local function animate_panel()
  if not ST.panel_open or not ST.panel_built or type(omsi.ui.update) ~= "function" then return end
  UI.t = UI.t + CFG.DT_PHYSICS
  local _, scol, spulse = status_info()
  put_led("led_ac", 1.0, scol, breathe(spulse, scol))
  put("ico_ac", alpha(scol, spulse and (0.55 + 0.45 * breathe(true)) or 1.0),
    { color = alpha(scol, spulse and (0.55 + 0.45 * breathe(true)) or 1.0) })
  if not ST.is_ev then
    local _, wcol, wpulse = wb_info()
    put_led("led_wb", wb_ratio(), wcol, breathe(wpulse, wcol))
    local wic = alpha(wcol, wpulse and (0.55 + 0.45 * breathe(true)) or 1.0)
    put("ico_wb", wic, { color = wic })
  end
end

-- cabin color by temp
local function cabin_color()
  local c = ST.cur_cabin
  if c == nil then return CFG.COL_LABEL end
  return CFG.COL_TEXT
end

-- update texts in place so slider dragging is not interrupted
local function refresh_texts()
  local st_txt, st_col = status_info()
  local rate_s, rate_col = format_live_rate()
  local ok = put_text("txt_cab", fmt_temp(ST.cur_cabin, 1), cabin_color())
  ok = put_text("txt_out", T("Outside") .. " " .. fmt_temp(ST.cur_outside, 1), CFG.COL_LABEL) and ok
  ok = put_text("txt_stat", st_txt, st_col) and ok
  ok = put_text("txt_rate", rate_s, rate_col) and ok
  ok = put_text("txt_target", fmt_target(), CFG.COL_TEXT) and ok
  ok = put_text("txt_power", fmt_power(), CFG.COL_TEXT) and ok
  local w_txt, w_col, _, w_hint = wb_info()
  ok = put_text("txt_wb", w_txt, w_col) and ok
  ok = put_text("txt_wbh", w_hint, CFG.COL_LABEL) and ok
  if ST.anti_fog then ok = put_text("txt_fog", fog_hint(), CFG.COL_LABEL) and ok end
  if not ST.is_ev then
    ok = put_text("txt_eng", fmt_temp(ST.cur_engine, 0), CFG.COL_TEXT) and ok
  end
  return ok
end

-- build or refresh the panel
local function render_panel(force)
  if (not ST.panel_open) or (not ST.has_ui) then return end
  if not omsi or type(omsi.ui) ~= "table" or type(omsi.ui.set) ~= "function" then return end

  -- rebuild only when a button look changes, the rest updates in place
  local layout = str_fmt("%s|%s|%s|%s|%s|%s", tostring(ST.ac_enabled), tostring(ST.anti_fog), ST.mode,
    tostring(WB.on), tostring(ST.is_ev), tostring(ST.is_hybrid))
  if (not force) and ST.panel_built and type(omsi.ui.update) == "function"
     and (layout == ST.last_ui_sig or ST.slider_hold_t > 0.0) then
    if refresh_texts() then return end
  end
  ST.last_ui_sig = layout

  local st_txt, st_col, st_pulse = status_info()
  local rate_s, rate_col = format_live_rate()
  local w_txt, w_col, w_pulse, w_hint = wb_info()
  local mode_col = (ST.mode == "COOL") and CFG.COL_ICE or CFG.COL_WARM
  -- button helper
  local function btn(id, text, rgb, active, grow)
    return { type = "button", id = id, text = text, grow = grow,
             color = active and alpha(rgb, (rgb == CFG.COL_TEXT) and 0.30 or 0.42) or CFG.COL_IDLE }
  end

  local ch = {}
  local function add(n) ch[#ch + 1] = n end
  -- light bar helper
  local function add_led(id, value, rgb, glow)
    add({ type = "space", size = 2 })
    local l = led_bar(id, value, rgb, glow)
    for i = 1, #l do add(l[i]) end
    add({ type = "space", size = 5 })
  end

  -- 1. header: icon, name, state
  add({ type = "row", align = "between", gap = 6, children = {
    { type = "row", align = "center", gap = 5, children = {
      { type = "icon", id = "ico_ac", name = "ac_unit", size = 15, color = st_col },
      { type = "text", text = T("Climate"), size = 13, weight = "bold", color = CFG.COL_TEXT },
    } },
    { type = "text", id = "txt_stat", text = st_txt, size = 12, weight = "bold", color = st_col },
    { type = "button", id = "btn_close", text = "×", color = CFG.COL_IDLE },
  } })
  add_led("led_ac", 1.0, st_col, breathe(st_pulse, st_col))

  -- 2. cabin and target
  add({ type = "row", align = "between", gap = 6, children = {
    { type = "text", text = T("Cabin"), size = 11, weight = "medium", color = CFG.COL_LABEL },
    { type = "text", id = "txt_out", text = T("Outside") .. " " .. fmt_temp(ST.cur_outside, 1), size = 11, weight = "medium", color = CFG.COL_LABEL },
    { type = "text", text = T("Target"), size = 11, weight = "medium", color = CFG.COL_LABEL },
  } })
  add({ type = "row", align = "between", gap = 6, children = {
    { type = "text", id = "txt_cab", text = fmt_temp(ST.cur_cabin, 1), size = 24, weight = "bold", color = cabin_color() },
    { type = "text", id = "txt_target", text = fmt_target(), size = 24, weight = "bold", color = CFG.COL_TEXT },
  } })
  add({ type = "slider", id = "sld_target", min = CFG.MIN_TARGET, max = CFG.MAX_TARGET, step = CFG.STEP_TARGET,
        value = ST.target_temp, color = mode_col })
  add({ type = "space", size = 5 })
  add({ type = "row", align = "between", gap = 5, children = {
    btn("btn_power", ST.ac_enabled and T("Switch climate off") or T("Switch climate on"), CFG.COL_OK, ST.ac_enabled, true),
    btn("btn_t_dn", "−", CFG.COL_ICE, false),
    btn("btn_t_up", "+", CFG.COL_ICE, false),
  } })
  add({ type = "space", size = 5 })
  add({ type = "row", align = "between", gap = 5, children = {
    btn("btn_mode_auto", T("Auto"), CFG.COL_TEXT, ST.mode == "AUTO", true),
    btn("btn_mode_heat", T("Heat"), CFG.COL_WARM, ST.mode == "HEAT", true),
    btn("btn_mode_cool", T("Cool"), CFG.COL_ICE, ST.mode == "COOL", true),
  } })
  add({ type = "space", size = 7 })

  -- 3. power
  add({ type = "row", align = "between", gap = 5, children = {
    { type = "text", text = T("Power"), size = 11, weight = "medium", color = CFG.COL_LABEL },
    { type = "text", id = "txt_power", text = fmt_power(), size = 13, weight = "bold", color = CFG.COL_TEXT },
    { type = "text", id = "txt_rate", text = rate_s, size = 11, weight = "medium", color = rate_col },
    btn("btn_p_dn", "−", CFG.COL_ICE, false),
    btn("btn_p_up", "+", CFG.COL_ICE, false),
  } })
  add({ type = "slider", id = "sld_power", min = CFG.MIN_POWER, max = CFG.MAX_POWER, step = CFG.STEP_POWER,
        value = ST.power_mult, color = CFG.COL_ICE })
  add({ type = "space", size = 6 })
  add({ type = "row", align = "between", gap = 5, children = {
    btn("btn_fog", ST.anti_fog and T("Anti-fog on") or T("Anti-fog off"), CFG.COL_ICE, ST.anti_fog, true),
  } })
  if ST.anti_fog then add({ type = "text", id = "txt_fog", text = fog_hint(), size = 10, weight = "medium", color = CFG.COL_LABEL }) end
  add({ type = "space", size = 8 })
  add({ type = "divider", color = CFG.COL_DIV })
  add({ type = "space", size = 7 })

  -- 4. webasto
  add({ type = "row", align = "between", gap = 6, children = {
    { type = "row", align = "center", gap = 5, children = {
      { type = "icon", id = "ico_wb", name = "thermostat", size = 15, color = w_col },
      { type = "text", text = "Webasto", size = 13, weight = "bold", color = CFG.COL_TEXT },
    } },
    { type = "text", id = "txt_wb", text = w_txt, size = 12, weight = "bold", color = w_col },
  } })
  if not ST.is_ev then
    add_led("led_wb", wb_ratio(), w_col, breathe(w_pulse, w_col))
    add({ type = "row", align = "between", gap = 6, children = {
      { type = "text", text = T("Coolant"), size = 11, weight = "medium", color = CFG.COL_LABEL },
      { type = "text", id = "txt_eng", text = fmt_temp(ST.cur_engine, 0), size = 13, weight = "bold", color = CFG.COL_TEXT },
      { type = "text", text = T("Ready %.0f°C", WB.READY_C), size = 11, weight = "medium", color = CFG.COL_LABEL },
    } })
  end
  add({ type = "space", size = 3 })
  add({ type = "text", id = "txt_wbh", text = w_hint, size = 11, weight = "medium", color = CFG.COL_LABEL })
  if not ST.is_ev then
    add({ type = "space", size = 5 })
    add({ type = "row", align = "between", gap = 5, children = {
      btn("btn_wb", WB.on and T("Switch Webasto off") or T("Switch Webasto on"), CFG.COL_WARM, WB.on, true),
    } })
  end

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
  if not ST.has_ui or not has_vehicle() then return end
  if not ST.in_bus then
    reset_for_new_vehicle()
  end
  -- fresh readings on open
  local v = read_bus_vars(READ_VARS)
  detect_vehicle_powertrain(v)
  ST.cur_cabin   = v.Cabinair_Temp
  ST.cur_outside = read_outside_temp()
  ST.cur_engine  = v.engine_temperature or v.engine_temperatur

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

local function toggle_panel()
  -- ignore while typing
  if omsi and type(omsi.ui) == "table" and type(omsi.ui.typing) == "function" then
    local ok_t, is_typing = pcall(omsi.ui.typing)
    if ok_t and is_typing == true then return end
  end
  if ST.panel_open then
    close_panel(true)
  else
    open_panel()
  end
end

-- ---- clicks / sliders / focus ----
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
  elseif elem_id == "btn_power" then
    ST.ac_enabled = not ST.ac_enabled
    if ST.ac_enabled then
      ST.last_written_temp = ST.cur_cabin
    else
      ST.last_written_temp = nil
      ST.status_code       = "OFF"
      ST.last_ac_rate      = 0.0
    end
  elseif elem_id == "btn_mode_auto" then
    ST.mode = "AUTO"
    climate_on()
  elseif elem_id == "btn_mode_heat" then
    ST.mode = "HEAT"
    climate_on()
  elseif elem_id == "btn_mode_cool" then
    ST.mode = "COOL"
    climate_on()
  elseif elem_id == "btn_t_dn" then
    climate_on()
    ST.target_temp   = snap_step(ST.target_temp - CFG.STEP_TARGET, CFG.STEP_TARGET, CFG.MIN_TARGET, CFG.MAX_TARGET)
    ST.slider_hold_t = 0.35
    if ST.panel_built and omsi and type(omsi.ui) == "table" and type(omsi.ui.update) == "function" then
      local ok1, r1 = pcall(omsi.ui.update, CFG.PANEL_ID, "txt_target", { text = fmt_target() })
      local ok2, r2 = pcall(omsi.ui.update, CFG.PANEL_ID, "sld_target", { value = ST.target_temp })
      if ok1 and r1 ~= false and ok2 and r2 ~= false then return end
    end
  elseif elem_id == "btn_t_up" then
    climate_on()
    ST.target_temp   = snap_step(ST.target_temp + CFG.STEP_TARGET, CFG.STEP_TARGET, CFG.MIN_TARGET, CFG.MAX_TARGET)
    ST.slider_hold_t = 0.35
    if ST.panel_built and omsi and type(omsi.ui) == "table" and type(omsi.ui.update) == "function" then
      local ok1, r1 = pcall(omsi.ui.update, CFG.PANEL_ID, "txt_target", { text = fmt_target() })
      local ok2, r2 = pcall(omsi.ui.update, CFG.PANEL_ID, "sld_target", { value = ST.target_temp })
      if ok1 and r1 ~= false and ok2 and r2 ~= false then return end
    end
  elseif elem_id == "btn_p_dn" then
    ST.power_mult    = snap_step(ST.power_mult - CFG.STEP_POWER, CFG.STEP_POWER, CFG.MIN_POWER, CFG.MAX_POWER)
    ST.slider_hold_t = 0.35
    if ST.panel_built and omsi and type(omsi.ui) == "table" and type(omsi.ui.update) == "function" then
      local ok1, r1 = pcall(omsi.ui.update, CFG.PANEL_ID, "txt_power", { text = fmt_power() })
      local ok2, r2 = pcall(omsi.ui.update, CFG.PANEL_ID, "sld_power", { value = ST.power_mult })
      if ok1 and r1 ~= false and ok2 and r2 ~= false then return end
    end
  elseif elem_id == "btn_p_up" then
    ST.power_mult    = snap_step(ST.power_mult + CFG.STEP_POWER, CFG.STEP_POWER, CFG.MIN_POWER, CFG.MAX_POWER)
    ST.slider_hold_t = 0.35
    if ST.panel_built and omsi and type(omsi.ui) == "table" and type(omsi.ui.update) == "function" then
      local ok1, r1 = pcall(omsi.ui.update, CFG.PANEL_ID, "txt_power", { text = fmt_power() })
      local ok2, r2 = pcall(omsi.ui.update, CFG.PANEL_ID, "sld_power", { value = ST.power_mult })
      if ok1 and r1 ~= false and ok2 and r2 ~= false then return end
    end
  elseif elem_id == "btn_wb" then
    if WB.on then WB.stop("OFF") else WB.start() end
  elseif elem_id == "btn_fog" then
    ST.anti_fog = not ST.anti_fog
    if ST.anti_fog and has_vehicle() then
      write_bus_vars(WRITE_FOG_ONLY)
    end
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
  if panel_id ~= CFG.PANEL_ID or type(elem_id) ~= "string" then return end

  if val == nil and omsi and type(omsi.ui) == "table" and type(omsi.ui.value) == "function" then
    local ok_v, rv = pcall(omsi.ui.value, CFG.PANEL_ID, elem_id)
    if ok_v then val = rv end
  end
  local num = finite(tonumber(val))
  if num == nil then return end

  if elem_id == "sld_target" then
    climate_on()
    ST.target_temp   = snap_step(num, CFG.STEP_TARGET, CFG.MIN_TARGET, CFG.MAX_TARGET)
    ST.slider_hold_t = 0.35
    if ST.panel_built and omsi and type(omsi.ui) == "table" and type(omsi.ui.update) == "function" then
      local ok_u, r_u = pcall(omsi.ui.update, CFG.PANEL_ID, "txt_target", { text = fmt_target() })
      if ok_u and r_u ~= false then return end
    end
  elseif elem_id == "sld_power" then
    ST.power_mult    = snap_step(num, CFG.STEP_POWER, CFG.MIN_POWER, CFG.MAX_POWER)
    ST.slider_hold_t = 0.35
    if ST.panel_built and omsi and type(omsi.ui) == "table" and type(omsi.ui.update) == "function" then
      local ok_u, r_u = pcall(omsi.ui.update, CFG.PANEL_ID, "txt_power", { text = fmt_power() })
      if ok_u and r_u ~= false then return end
    end
  else
    return
  end

  render_panel(true)
end

-- safety: catch slider changes the event missed (waits 0.35 s after a click)
local function sync_sliders_from_ui()
  if (not ST.panel_open) or (not ST.panel_built) or ST.slider_hold_t > 0.0
     or (not omsi) or type(omsi.ui) ~= "table" or type(omsi.ui.value) ~= "function" then
    return
  end
  local changed_t, changed_p = false, false
  local ok_t, vt = pcall(omsi.ui.value, CFG.PANEL_ID, "sld_target")
  local nt = ok_t and finite(tonumber(vt)) or nil
  if nt ~= nil then
    local st = snap_step(nt, CFG.STEP_TARGET, CFG.MIN_TARGET, CFG.MAX_TARGET)
    if math_abs(st - ST.target_temp) >= 0.01 then
      ST.target_temp = st
      changed_t = true
    end
  end
  local ok_p, vp = pcall(omsi.ui.value, CFG.PANEL_ID, "sld_power")
  local np = ok_p and finite(tonumber(vp)) or nil
  if np ~= nil then
    local sp = snap_step(np, CFG.STEP_POWER, CFG.MIN_POWER, CFG.MAX_POWER)
    if math_abs(sp - ST.power_mult) >= 0.01 then
      ST.power_mult = sp
      changed_p = true
    end
  end
  if changed_t and type(omsi.ui.update) == "function" then
    pcall(omsi.ui.update, CFG.PANEL_ID, "txt_target", { text = fmt_target() })
  end
  if changed_p and type(omsi.ui.update) == "function" then
    pcall(omsi.ui.update, CFG.PANEL_ID, "txt_power", { text = fmt_power() })
  end
end

-- focus changed
local function handle_focus(focused)
  if focused == false and ST.panel_open and ST.focus_guard_t <= 0.0 then
    -- Esc or the game menu took focus, close the panel too
    close_panel(false)
  end
end

-- ---- main loop + start ----
-- game.log: climate on/off, and once when it is on but the cabin stays too warm for a minute
local LOG = { on = false, warm = 0.0 }
function LOG.line(what)
  if not omsi or type(omsi.log) ~= "function" then return end
  pcall(omsi.log, str_fmt("[aegis_ac] %s | mode %s, target %.1f, cabin %.1f, outside %.1f, state %s", what, ST.mode,
    ST.target_temp, ST.bus_cabin or -99, ST.cur_outside or -99, tostring(ST.status_code)))
end
function LOG.step(dt)
  if ST.ac_enabled ~= LOG.on then
    LOG.on, LOG.warm = ST.ac_enabled, 0.0
    LOG.line(LOG.on and "climate on" or "climate off")
  end
  if LOG.on and ST.mode ~= "HEAT" and (ST.bus_cabin or -99) > ST.target_temp + 1.5 then
    if LOG.warm < 60.0 and LOG.warm + dt >= 60.0 then LOG.line("still too warm after a minute") end
    LOG.warm = LOG.warm + dt
  else
    LOG.warm = 0.0
  end
end

local function tick_main()
  local now = game_time_now()
  local dt = CFG.DT_PHYSICS
  local wb_dt = CFG.DT_PHYSICS
  if now ~= nil and ST.last_phys_time ~= nil then
    local diff = now - ST.last_phys_time
    wb_dt = clamp(diff, 0.0, 0.5) -- 0 while paused, water does not warm up
    if diff > 0.001 and diff < 1.0 then
      dt = clamp(diff, 0.02, 0.25)
    end
  end
  ST.last_phys_time = now

  if ST.focus_guard_t > 0.0 then
    ST.focus_guard_t = math_max(0.0, ST.focus_guard_t - CFG.DT_PHYSICS)
  end
  if ST.slider_hold_t > 0.0 then
    ST.slider_hold_t = math_max(0.0, ST.slider_hold_t - CFG.DT_PHYSICS)
  end

  step_hvac_physics(dt)
  LOG.step(wb_dt)
  if ST.in_bus then wb_step(wb_dt) end

  if ST.panel_open then
    sync_sliders_from_ui()
    ST.ui_acc = ST.ui_acc + CFG.DT_PHYSICS
    if ST.ui_acc >= CFG.DT_UI_MIN or ST.slider_hold_t > 0.0 then
      ST.ui_acc = 0.0
      render_panel(false)
    end
    animate_panel()
  end
end

-- register everything
local function init()
  check_permissions()
  reset_for_new_vehicle()

  HK.add("ac_panel", 3, CFG.TOGGLE_KEY, --[[T]] "Climate and Webasto panel on / off", toggle_panel)
  HK.listen()

  if omsi and type(omsi.on) == "function" then
    pcall(omsi.on, "ui_click", handle_click)
    pcall(omsi.on, "ui_change", handle_change)
    pcall(omsi.on, "ui_focus", handle_focus)
    pcall(omsi.on, "vehicle", reset_for_new_vehicle)
    -- the scripts of the bus set the blower each frame, this comes right after them and before the game looks at it
    pcall(omsi.on, "frame", function()
      if ST.fan ~= nil and ST.has_write then write_bus_vars(ST.fan) end
    end)
    pcall(omsi.on, "message", function(_from, topic, data)
      if I18N.hear(topic, data) then render_panel(true) end
    end)
    pcall(omsi.on, "stop", function()
      WB.stop("OFF")
      close_panel(true)
    end)
  end

  if omsi and type(omsi.every) == "function" then
    pcall(omsi.every, CFG.DT_PHYSICS, tick_main)
  end

  if omsi and type(omsi.log) == "function" then
    pcall(omsi.log, "[aegis_ac] climate panel loaded (key: " .. CFG.TOGGLE_KEY .. ", starts off)")
  end
end

init()
