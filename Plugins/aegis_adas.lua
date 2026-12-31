-- aegis_adas.lua - driver assist: takes the decisions of the two brains and does the sound, the brake and the hud
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Rasthoth
-- aegis_adas1 = one brain (only what is seen now), aegis_adas2 = two brains (also knows the lanes of the map)
-- it also watches the blind spots, the lane, the next traffic light, wheel spin and hard moves, and draws the guide lines
-- mixed mode: both brains and a referee (only braking distance) vote, two of three win
-- permissions: ui, vehicle_write, audio, storage
-- lang:begin (made by tools/build_lang.py, edit lang/strings.txt instead)
local I18N = { cur = "en", list = { "en", "tr", "de", "pl", "cs", "hu", "fr", "ru" }, name = { en = "English", tr = "Türkçe", de = "Deutsch", pl = "Polski", cs = "Čeština", hu = "Magyar", fr = "Français", ru = "Русский" },
  dec = { en = ".", tr = ",", de = ",", pl = ",", cs = ",", hu = ",", fr = ",", ru = "," },
  game = { ENG = "en", TUR = "tr", DEU = "de", GER = "de", POL = "pl", CZE = "cs", CES = "cs", HUN = "hu", FRA = "fr", FRE = "fr", RUS = "ru" },
  t = {
    tr = { ["All warning sounds are off"] = "Bütün uyarı sesleri kapalı", ["On"] = "Açık", ["Off"] = "Kapalı", ["Emergency brake"] = "Acil fren", ["Brake now"] = "Fren yap", ["s"] = "sn", ["Both sides blocked"] = "İki yan dolu", ["Left blind spot"] = "Sol kör nokta", ["Right blind spot"] = "Sağ kör nokta", ["Lane departure left"] = "Sol şerit ihlali", ["Lane departure right"] = "Sağ şerit ihlali", ["ASR · wheel spin"] = "ASR · patinaj", ["On · %s"] = "Açık · %s", ["Driver assistants"] = "Sürüş asistanları", ["On · warns and brakes"] = "Açık · uyarır ve fren yapar", ["Warning only · does not brake"] = "Yalnızca uyarı · fren yapmaz", ["Off · lane and blind spot warnings stay on"] = "Kapalı · şerit ve kör nokta uyarıları sürer", ["Single brain · only what it sees now"] = "Tek beyin · yalnızca o an gördüğü", ["Dual brain · also knows the lanes"] = "Çift beyin · şeritleri de bilir", ["Mixed · two of three votes decide"] = "Karma · üç oydan ikisi karar verir", ["Who decides"] = "Kararı veren", ["Warning distance"] = "Uyarı mesafesi", ["Single brain"] = "Tek beyin", ["Dual brain"] = "Çift beyin", ["Mixed"] = "Karma", ["Far"] = "Uzak", ["Medium"] = "Orta", ["Near"] = "Yakın", ["Emergency brake on"] = "Acil fren açık", ["Warning only"] = "Yalnızca uyarı", ["Emergency brake off"] = "Acil fren kapalı", ["Vehicle ahead"] = "Öndeki araç", ["Pedestrian"] = "Yaya", ["Obstacle"] = "Engel", ["Parked car"] = "Park etmiş araç", ["All assistants"] = "Bütün asistanlar", ["Brake for the sides of the bus"] = "Otobüsün yanları için fren", ["Sound of the collision warning"] = "Çarpışma uyarısının sesi", ["Silent"] = "Sessiz", ["Sound of the emergency brake"] = "Acil frenin sesi", ["Blind spot warning"] = "Kör nokta uyarısı", ["Lane warning"] = "Şerit uyarısı", ["Guide lines"] = "Dönüş çizgileri", ["Traffic light advice"] = "Trafik ışığı bilgisi", ["All assistants on / off"] = "Bütün asistanları aç / kapat", ["Emergency brake: on → warning only → off"] = "Acil fren: Açık → Yalnızca uyarı → Kapalı", ["Who decides: single brain → dual brain → mixed"] = "Kararı veren: Tek beyin → Çift beyin → Karma", ["Warning distance: far → medium → near"] = "Uyarı mesafesi: Uzak → Orta → Yakın", ["Blind spot warning: on → silent → off"] = "Kör nokta uyarısı: Açık → Sessiz → Kapalı", ["Lane warning: on → silent → off"] = "Şerit uyarısı: Açık → Sessiz → Kapalı", ["Guide lines on / off"] = "Dönüş çizgilerini aç / kapat", ["Traffic light advice on / off"] = "Trafik ışığı bilgisini aç / kapat" },
    de = { ["All warning sounds are off"] = "Alle Warntöne sind aus", ["On"] = "An", ["Off"] = "Aus", ["Emergency brake"] = "Notbremse", ["Brake now"] = "Bremsen", ["Both sides blocked"] = "Beide Seiten belegt", ["Left blind spot"] = "Toter Winkel links", ["Right blind spot"] = "Toter Winkel rechts", ["Lane departure left"] = "Spur links verlassen", ["Lane departure right"] = "Spur rechts verlassen", ["ASR · wheel spin"] = "ASR · Räder drehen durch", ["On · %s"] = "An · %s", ["Driver assistants"] = "Fahrassistenten", ["On · warns and brakes"] = "An · warnt und bremst", ["Warning only · does not brake"] = "Nur Warnung · bremst nicht", ["Off · lane and blind spot warnings stay on"] = "Aus · Spur- und Totwinkelwarnung bleiben an", ["Single brain · only what it sees now"] = "Ein Gehirn · nur was es gerade sieht", ["Dual brain · also knows the lanes"] = "Zwei Gehirne · kennt auch die Spuren", ["Mixed · two of three votes decide"] = "Gemischt · zwei von drei Stimmen entscheiden", ["Who decides"] = "Wer entscheidet", ["Warning distance"] = "Warnabstand", ["Single brain"] = "Ein Gehirn", ["Dual brain"] = "Zwei Gehirne", ["Mixed"] = "Gemischt", ["Far"] = "Weit", ["Medium"] = "Mittel", ["Near"] = "Nah", ["Emergency brake on"] = "Notbremse an", ["Warning only"] = "Nur Warnung", ["Emergency brake off"] = "Notbremse aus", ["Vehicle ahead"] = "Fahrzeug voraus", ["Pedestrian"] = "Fußgänger", ["Obstacle"] = "Hindernis", ["Parked car"] = "Geparktes Auto", ["All assistants"] = "Alle Assistenten", ["Brake for the sides of the bus"] = "Bremse für die Seiten des Busses", ["Sound of the collision warning"] = "Ton der Kollisionswarnung", ["Silent"] = "Stumm", ["Sound of the emergency brake"] = "Ton der Notbremse", ["Blind spot warning"] = "Totwinkelwarnung", ["Lane warning"] = "Spurwarnung", ["Guide lines"] = "Hilfslinien", ["Traffic light advice"] = "Ampelhinweis", ["All assistants on / off"] = "Alle Assistenten ein / aus", ["Emergency brake: on → warning only → off"] = "Notbremse: an → nur Warnung → aus", ["Who decides: single brain → dual brain → mixed"] = "Wer entscheidet: ein Gehirn → zwei Gehirne → gemischt", ["Warning distance: far → medium → near"] = "Warnabstand: weit → mittel → nah", ["Blind spot warning: on → silent → off"] = "Totwinkelwarnung: an → stumm → aus", ["Lane warning: on → silent → off"] = "Spurwarnung: an → stumm → aus", ["Guide lines on / off"] = "Hilfslinien ein / aus", ["Traffic light advice on / off"] = "Ampelhinweis ein / aus" },
    pl = { ["All warning sounds are off"] = "Wszystkie dźwięki ostrzeżeń są wyłączone", ["On"] = "Wł.", ["Off"] = "Wył.", ["Emergency brake"] = "Hamulec awaryjny", ["Brake now"] = "Hamuj", ["Both sides blocked"] = "Obie strony zajęte", ["Left blind spot"] = "Martwe pole z lewej", ["Right blind spot"] = "Martwe pole z prawej", ["Lane departure left"] = "Zjazd z pasa w lewo", ["Lane departure right"] = "Zjazd z pasa w prawo", ["ASR · wheel spin"] = "ASR · poślizg kół", ["On · %s"] = "Wł. · %s", ["Driver assistants"] = "Asystenci jazdy", ["On · warns and brakes"] = "Wł. · ostrzega i hamuje", ["Warning only · does not brake"] = "Tylko ostrzega · nie hamuje", ["Off · lane and blind spot warnings stay on"] = "Wył. · pas ruchu i martwe pole działają dalej", ["Single brain · only what it sees now"] = "Jeden mózg · tylko to, co teraz widzi", ["Dual brain · also knows the lanes"] = "Dwa mózgi · zna też pasy ruchu", ["Mixed · two of three votes decide"] = "Mieszany · decydują dwa głosy z trzech", ["Who decides"] = "Kto decyduje", ["Warning distance"] = "Odległość ostrzegania", ["Single brain"] = "Jeden mózg", ["Dual brain"] = "Dwa mózgi", ["Mixed"] = "Mieszany", ["Far"] = "Daleko", ["Medium"] = "Średnia", ["Near"] = "Blisko", ["Emergency brake on"] = "Hamulec awaryjny wł.", ["Warning only"] = "Tylko ostrzeżenie", ["Emergency brake off"] = "Hamulec awaryjny wył.", ["Vehicle ahead"] = "Pojazd z przodu", ["Pedestrian"] = "Pieszy", ["Obstacle"] = "Przeszkoda", ["Parked car"] = "Zaparkowane auto", ["All assistants"] = "Wszyscy asystenci", ["Brake for the sides of the bus"] = "Hamowanie z boku autobusu", ["Sound of the collision warning"] = "Dźwięk ostrzeżenia o kolizji", ["Silent"] = "Bez dźwięku", ["Sound of the emergency brake"] = "Dźwięk hamulca awaryjnego", ["Blind spot warning"] = "Martwe pole", ["Lane warning"] = "Pas ruchu", ["Guide lines"] = "Linie pomocnicze", ["Traffic light advice"] = "Podpowiedź świateł", ["All assistants on / off"] = "Wszyscy asystenci wł. / wył.", ["Emergency brake: on → warning only → off"] = "Hamulec awaryjny: wł. → ostrzeżenie → wył.", ["Who decides: single brain → dual brain → mixed"] = "Kto decyduje: jeden mózg → dwa mózgi → mieszany", ["Warning distance: far → medium → near"] = "Odległość ostrzegania: daleko → średnio → blisko", ["Blind spot warning: on → silent → off"] = "Martwe pole: wł. → bez dźwięku → wył.", ["Lane warning: on → silent → off"] = "Pas ruchu: wł. → bez dźwięku → wył.", ["Guide lines on / off"] = "Linie pomocnicze wł. / wył.", ["Traffic light advice on / off"] = "Podpowiedź świateł wł. / wył." },
    cs = { ["All warning sounds are off"] = "Všechny varovné zvuky jsou vypnuté", ["On"] = "Zapnuto", ["Off"] = "Vypnuto", ["Emergency brake"] = "Nouzová brzda", ["Brake now"] = "Brzděte", ["Both sides blocked"] = "Obě strany obsazené", ["Left blind spot"] = "Mrtvý úhel vlevo", ["Right blind spot"] = "Mrtvý úhel vpravo", ["Lane departure left"] = "Vyjetí z pruhu vlevo", ["Lane departure right"] = "Vyjetí z pruhu vpravo", ["ASR · wheel spin"] = "ASR · prokluz kol", ["On · %s"] = "Zapnuto · %s", ["Driver assistants"] = "Asistenti řízení", ["On · warns and brakes"] = "Zapnuto · varuje a brzdí", ["Warning only · does not brake"] = "Jen varuje · nebrzdí", ["Off · lane and blind spot warnings stay on"] = "Vypnuto · pruhy a mrtvý úhel dál varují", ["Single brain · only what it sees now"] = "Jeden mozek · jen co právě vidí", ["Dual brain · also knows the lanes"] = "Dva mozky · zná i jízdní pruhy", ["Mixed · two of three votes decide"] = "Smíšený · rozhodují dva hlasy ze tří", ["Who decides"] = "Kdo rozhoduje", ["Warning distance"] = "Vzdálenost varování", ["Single brain"] = "Jeden mozek", ["Dual brain"] = "Dva mozky", ["Mixed"] = "Smíšený", ["Far"] = "Daleko", ["Medium"] = "Střední", ["Near"] = "Blízko", ["Emergency brake on"] = "Nouzová brzda zap.", ["Warning only"] = "Jen varování", ["Emergency brake off"] = "Nouzová brzda vyp.", ["Vehicle ahead"] = "Vozidlo vpředu", ["Pedestrian"] = "Chodec", ["Obstacle"] = "Překážka", ["Parked car"] = "Zaparkované auto", ["All assistants"] = "Všichni asistenti", ["Brake for the sides of the bus"] = "Brzda pro boky autobusu", ["Sound of the collision warning"] = "Zvuk varování před kolizí", ["Silent"] = "Bez zvuku", ["Sound of the emergency brake"] = "Zvuk nouzové brzdy", ["Blind spot warning"] = "Mrtvý úhel", ["Lane warning"] = "Jízdní pruh", ["Guide lines"] = "Pomocné čáry", ["Traffic light advice"] = "Rada k semaforu", ["All assistants on / off"] = "Všichni asistenti zap. / vyp.", ["Emergency brake: on → warning only → off"] = "Nouzová brzda: zap. → jen varování → vyp.", ["Who decides: single brain → dual brain → mixed"] = "Kdo rozhoduje: jeden mozek → dva mozky → smíšený", ["Warning distance: far → medium → near"] = "Vzdálenost varování: daleko → středně → blízko", ["Blind spot warning: on → silent → off"] = "Mrtvý úhel: zap. → bez zvuku → vyp.", ["Lane warning: on → silent → off"] = "Jízdní pruh: zap. → bez zvuku → vyp.", ["Guide lines on / off"] = "Pomocné čáry zap. / vyp.", ["Traffic light advice on / off"] = "Rada k semaforu zap. / vyp." },
    hu = { ["All warning sounds are off"] = "Minden figyelmeztető hang ki van kapcsolva", ["On"] = "Be", ["Off"] = "Ki", ["Emergency brake"] = "Vészfék", ["Brake now"] = "Fékezz", ["s"] = "mp", ["Both sides blocked"] = "Mindkét oldal foglalt", ["Left blind spot"] = "Bal holttér", ["Right blind spot"] = "Jobb holttér", ["Lane departure left"] = "Sávelhagyás balra", ["Lane departure right"] = "Sávelhagyás jobbra", ["ASR · wheel spin"] = "ASR · kipörgés", ["On · %s"] = "Be · %s", ["Driver assistants"] = "Vezetéstámogatók", ["On · warns and brakes"] = "Be · figyelmeztet és fékez", ["Warning only · does not brake"] = "Csak figyelmeztet · nem fékez", ["Off · lane and blind spot warnings stay on"] = "Ki · a sáv- és holttérjelzés marad", ["Single brain · only what it sees now"] = "Egy agy · csak amit most lát", ["Dual brain · also knows the lanes"] = "Két agy · a sávokat is ismeri", ["Mixed · two of three votes decide"] = "Vegyes · háromból két szavazat dönt", ["Who decides"] = "Ki dönt", ["Warning distance"] = "Jelzési távolság", ["Single brain"] = "Egy agy", ["Dual brain"] = "Két agy", ["Mixed"] = "Vegyes", ["Far"] = "Távoli", ["Medium"] = "Közepes", ["Near"] = "Közeli", ["Emergency brake on"] = "Vészfék be", ["Warning only"] = "Csak figyelmeztet", ["Emergency brake off"] = "Vészfék ki", ["Vehicle ahead"] = "Jármű elöl", ["Pedestrian"] = "Gyalogos", ["Obstacle"] = "Akadály", ["Parked car"] = "Parkoló autó", ["All assistants"] = "Minden segéd", ["Brake for the sides of the bus"] = "Fékezés a busz oldalánál", ["Sound of the collision warning"] = "Az ütközésjelzés hangja", ["Silent"] = "Néma", ["Sound of the emergency brake"] = "A vészfék hangja", ["Blind spot warning"] = "Holttérjelzés", ["Lane warning"] = "Sávjelzés", ["Guide lines"] = "Segédvonalak", ["Traffic light advice"] = "Lámpatanács", ["All assistants on / off"] = "Minden segéd be / ki", ["Emergency brake: on → warning only → off"] = "Vészfék: be → csak jelzés → ki", ["Who decides: single brain → dual brain → mixed"] = "Ki dönt: egy agy → két agy → vegyes", ["Warning distance: far → medium → near"] = "Jelzési távolság: távoli → közepes → közeli", ["Blind spot warning: on → silent → off"] = "Holttérjelzés: be → néma → ki", ["Lane warning: on → silent → off"] = "Sávjelzés: be → néma → ki", ["Guide lines on / off"] = "Segédvonalak be / ki", ["Traffic light advice on / off"] = "Lámpatanács be / ki" },
    fr = { ["All warning sounds are off"] = "Tous les sons d'alerte sont coupés", ["On"] = "Allumé", ["Off"] = "Éteint", ["Emergency brake"] = "Freinage d'urgence", ["Brake now"] = "Freinez", ["Both sides blocked"] = "Deux côtés occupés", ["Left blind spot"] = "Angle mort à gauche", ["Right blind spot"] = "Angle mort à droite", ["Lane departure left"] = "Sortie de voie à gauche", ["Lane departure right"] = "Sortie de voie à droite", ["ASR · wheel spin"] = "ASR · patinage", ["On · %s"] = "Allumé · %s", ["Driver assistants"] = "Aides à la conduite", ["On · warns and brakes"] = "Actif · alerte et freine", ["Warning only · does not brake"] = "Alerte seule · ne freine pas", ["Off · lane and blind spot warnings stay on"] = "Coupé · voie et angle mort restent actifs", ["Single brain · only what it sees now"] = "Un cerveau · seulement ce qu'il voit", ["Dual brain · also knows the lanes"] = "Deux cerveaux · connaît aussi les voies", ["Mixed · two of three votes decide"] = "Mixte · deux votes sur trois décident", ["Who decides"] = "Qui décide", ["Warning distance"] = "Distance d'alerte", ["Single brain"] = "Un cerveau", ["Dual brain"] = "Deux cerveaux", ["Mixed"] = "Mixte", ["Far"] = "Loin", ["Medium"] = "Moyenne", ["Near"] = "Proche", ["Emergency brake on"] = "Freinage d'urgence actif", ["Warning only"] = "Alerte seule", ["Emergency brake off"] = "Freinage d'urgence coupé", ["Vehicle ahead"] = "Véhicule devant", ["Pedestrian"] = "Piéton", ["Parked car"] = "Voiture garée", ["All assistants"] = "Toutes les aides", ["Brake for the sides of the bus"] = "Freinage pour les côtés du bus", ["Sound of the collision warning"] = "Son de l'alerte de collision", ["Silent"] = "Muet", ["Sound of the emergency brake"] = "Son du freinage d'urgence", ["Blind spot warning"] = "Alerte angle mort", ["Lane warning"] = "Alerte de voie", ["Guide lines"] = "Lignes de guidage", ["Traffic light advice"] = "Conseil feux", ["All assistants on / off"] = "Toutes les aides marche / arrêt", ["Emergency brake: on → warning only → off"] = "Freinage : actif → alerte seule → coupé", ["Who decides: single brain → dual brain → mixed"] = "Qui décide : un cerveau → deux cerveaux → mixte", ["Warning distance: far → medium → near"] = "Distance d'alerte : loin → moyenne → proche", ["Blind spot warning: on → silent → off"] = "Angle mort : actif → muet → coupé", ["Lane warning: on → silent → off"] = "Voie : actif → muet → coupé", ["Guide lines on / off"] = "Lignes de guidage marche / arrêt", ["Traffic light advice on / off"] = "Conseil feux marche / arrêt" },
    ru = { ["All warning sounds are off"] = "Все звуки предупреждений выключены", ["On"] = "Вкл.", ["Off"] = "Выкл.", ["Emergency brake"] = "Экстренный тормоз", ["Brake now"] = "Тормозите", ["s"] = "с", ["Both sides blocked"] = "Заняты обе стороны", ["Left blind spot"] = "Слепая зона слева", ["Right blind spot"] = "Слепая зона справа", ["Lane departure left"] = "Съезд с полосы влево", ["Lane departure right"] = "Съезд с полосы вправо", ["ASR · wheel spin"] = "ASR · пробуксовка", ["On · %s"] = "Вкл. · %s", ["Driver assistants"] = "Помощники водителя", ["On · warns and brakes"] = "Вкл. · сигнал и торможение", ["Warning only · does not brake"] = "Только сигнал · без торможения", ["Off · lane and blind spot warnings stay on"] = "Выкл. · полоса и слепые зоны работают", ["Single brain · only what it sees now"] = "Один мозг · только то, что видит сейчас", ["Dual brain · also knows the lanes"] = "Два мозга · знает и полосы", ["Mixed · two of three votes decide"] = "Смешанный · решают два голоса из трёх", ["Who decides"] = "Кто решает", ["Warning distance"] = "Дистанция сигнала", ["Single brain"] = "Один мозг", ["Dual brain"] = "Два мозга", ["Mixed"] = "Смешанный", ["Far"] = "Далеко", ["Medium"] = "Средняя", ["Near"] = "Близко", ["Emergency brake on"] = "Экстр. тормоз вкл.", ["Warning only"] = "Только сигнал", ["Emergency brake off"] = "Экстр. тормоз выкл.", ["Vehicle ahead"] = "Машина впереди", ["Pedestrian"] = "Пешеход", ["Obstacle"] = "Препятствие", ["Parked car"] = "Припаркованная машина", ["All assistants"] = "Все помощники", ["Brake for the sides of the bus"] = "Тормоз для боков автобуса", ["Sound of the collision warning"] = "Звук угрозы столкновения", ["Silent"] = "Без звука", ["Sound of the emergency brake"] = "Звук экстренного тормоза", ["Blind spot warning"] = "Слепая зона", ["Lane warning"] = "Полоса движения", ["Guide lines"] = "Линии поворота", ["Traffic light advice"] = "Подсказка светофора", ["All assistants on / off"] = "Все помощники вкл. / выкл.", ["Emergency brake: on → warning only → off"] = "Экстр. тормоз: вкл. → только сигнал → выкл.", ["Who decides: single brain → dual brain → mixed"] = "Кто решает: один мозг → два мозга → смешанный", ["Warning distance: far → medium → near"] = "Дистанция сигнала: далеко → средняя → близко", ["Blind spot warning: on → silent → off"] = "Слепая зона: вкл. → без звука → выкл.", ["Lane warning: on → silent → off"] = "Полоса: вкл. → без звука → выкл.", ["Guide lines on / off"] = "Линии поворота вкл. / выкл.", ["Traffic light advice on / off"] = "Подсказка светофора вкл. / выкл." },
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

local abs, floor, max, min = math.abs, math.floor, math.max, math.min
local fmt = string.format

local CFG = {
  KEY_ALL    = "F8",
  KEY_MODE   = "Alt+F8",
  KEY_BRAIN  = "Shift+F8",
  KEY_DIST   = "Ctrl+F8",
  SHIFT      = { 0.4, 0, -0.35 },   -- s, light and sound earlier or later: far, medium, near. the brake keeps its moment
  WAV_WARN   = "aegis_fcw.wav",
  WAV_BRAKE  = "aegis_aeb.wav",
  VOL_WARN   = 0.54,
  VOL_BRAKE  = 0.78,
  STALE      = 0.4,        -- s, a brain that says nothing for so long is not asked
  PEDAL_MIN  = 0.5,
  DECEL_FULL = 6.5,        -- m/s2 of a full pedal we press more if the bus does less, see A.full
  PEDAL_SOFT = 0.45,       -- the brake goes back to this when the danger gets smaller
  CRAWL      = 2.2,        -- m/s, after we stopped for a thing the driver may go on this slowly
  CLEAR      = 0.3,        -- s, let go when the way is free for so long
  STAND      = 1.5,        -- s, hold the bus after it stopped
  LONGEST    = 9,          -- s, never brake longer than this
  DRIVER     = 4,          -- s without our brake after the driver pressed the throttle again
  PANEL      = "aegis_adas",
}

local function call(name, ...)
  local f = omsi
  for k in name:gmatch("[^.]+") do f = type(f) == "table" and f[k] or nil end
  if type(f) ~= "function" then return nil end
  local r = table.pack(pcall(f, ...))
  if r[1] then return table.unpack(r, 2, r.n) end
end
-- the game does not know the lever of every bus, some C2 mods have their own
local function indicator()
  local i = call("bus.indicator") or "off"
  if i ~= "off" then return i end
  if (tonumber(call("var", "C2_CP_Blinker_warn")) or 0) >= 0.5 then return "hazard" end
  local p = tonumber(call("var", "C2_CP_Blinkerhebel_pos")) or 0
  return p <= -0.5 and "left" or p >= 0.5 and "right" or "off"
end
local function log(s) call("log", "[aegis_adas] " .. s) end
local function now() return call("util.now") or os.clock() end

-- mode 1 brake, 2 warning only, 3 off / brain 1 single, 2 dual, 3 mixed / dist 1 far, 2 medium, 3 near
-- flank: brake for something that only our side would touch, 1 on, 2 only the warning
-- lane, blind: 1 on, 2 only the picture, 3 off / lines, light: 1 on, 2 off / ahead, siren: sound of the warning and of the brake, 1 on, 2 silent
local A = { on = true, mode = 1, brain = 3, dist = 2, flank = 1, lane = 1, blind = 1, lines = 1, light = 1, ahead = 1, siren = 1, port = 19870, seq = 0, said = {}, lvl = 0, v = 0, block = -9, snd = -9, bus = false }
local B = nil                                          -- the running brake
local M, clear_side = {}, nil                          -- what the side helpers found, and how to forget it

local function note(s)
  log(s)
  local d = call("util.date")
  call("files.append", "events.txt", (type(d) == "string" and d or fmt("%.0f", now())) .. "  " .. s .. "\n")
end
local SAVED = { mode = 3, brain = 3, dist = 3, flank = 2, lane = 3, blind = 3, lines = 2, light = 2, ahead = 2, siren = 2 }    -- name in the file, highest value
local function save()
  call("files.write", "settings.txt", fmt("mode=%d brain=%d dist=%d flank=%d lane=%d blind=%d lines=%d light=%d ahead=%d siren=%d\n", A.mode, A.brain, A.dist, A.flank, A.lane, A.blind, A.lines, A.light, A.ahead, A.siren))
end
local function load_settings()
  local s = call("files.read", "settings.txt")
  if type(s) ~= "string" then return end
  for k, v in s:gmatch("(%a+)=(%d)") do
    v = tonumber(v)
    if SAVED[k] and v >= 1 and v <= SAVED[k] then A[k] = v end
  end
end
-- the brains need the distance, and they must know that it is us who brakes
local function tell(t)
  A.told = t
  call("plugin.send", "aegis_dispatch", "adas_brake", { on = B ~= nil })
  for i = 1, 2 do call("plugin.send", "aegis_adas" .. i, "adas_set", { shift = CFG.SHIFT[A.dist], flank = A.flank == 2, helped = B ~= nil }) end
end

-- ---- brake ----
-- 1 pedal (as hard as needed), 2 brake key, 3 cruise control down to 5 km/h. the next one is used when the bus does not get slower
local WAYS = { "pedal", "brake key", "cruise" }
local function press(t)
  if B.way == 1 then
    if call("bus.hold_controls", { brake = B.p }, 0.3) then return true end
  elseif B.way == 2 then
    if B.key or call("bus.action", "brake", true) == true then B.key = true; return true end
  elseif t - (B.cr or -9) > 0.5 then
    B.cr = t
    return call("bus.set_cruise", 5) == true
  else return true end
  return false
end
local function push(t)
  while not press(t) do
    if B.way >= 3 then return false end
    B.way, B.w0, B.wt = B.way + 1, A.v, t
  end
  return true
end
local function let_go(why, t)
  if not B then return end
  local b = B
  B = nil
  call("bus.release_controls")
  if b.key then call("bus.action", "brake", false) end
  if b.cr then call("bus.set_cruise", nil) end
  if b.cut then call("bus.set_vars", { engine_EBS_throttle_restr = 1.0 }) end
  A.last, A.lastt = b.id, t + 8
  A.block = t + (why == "driver" and CFG.DRIVER or why == "stopped" and 1 or 0)
  note(fmt("brake end (%s): %.0f -> %.0f km/h in %.1f s, %s, pedal %.0f %%", why, b.v0 * 3.6, abs(A.v) * 3.6, t - b.t0, WAYS[b.way], b.p * 100))
  tell(t)
end
local function brake(t, l, w)
  local sp = abs(A.v)
  if not B then
    if l < 3 or A.mode ~= 1 or t < A.block or sp < 0.8 or A.crawl then return end
    B = { id = w.id, t0 = t, v0 = sp, wt = t, w0 = sp, way = A.way or 1, p = 0, seen = t, lt = t, lv = sp, a = 0 }
    B.p = max(CFG.PEDAL_MIN, min(1, (w.need or 5) * 1.1 / (A.full or CFG.DECEL_FULL)))
    if call("bus.cruise") then call("bus.set_cruise", nil) end
    if not push(t) then B = nil; A.block = t + 5; note("cannot brake this bus"); return end
    B.cut = (tonumber(call("bus.set_vars", { engine_EBS_throttle_restr = 0.0 })) or 0) > 0
    note(fmt("brake: %s %s, %.1f m, %.0f km/h, %s %.0f %%", w.kind or "?", tostring(w.id), w.d or 0, sp * 3.6, WAYS[B.way], B.p * 100))
    for i = 1, 2 do call("plugin.send", "aegis_adas" .. i, "adas_box", {}) end
    tell(t)
    return
  end
  -- when do we stop
  if t - B.t0 > CFG.LONGEST then return let_go("too long", t) end
  if l >= 1 then B.seen = t end
  if sp < 0.3 then
    B.stand = B.stand or t
    if t - B.stand > CFG.STAND then return let_go("stopped", t) end
  else
    B.stand = nil
    if t - B.seen > CFG.CLEAR then return let_go("free", t) end
  end
  local thr = call("bus.controls") or 0
  if thr < 0.2 then B.low = true end                    -- pressed again after we began, or kept down while we crawl
  B.gas = thr > 0.6 and (B.low or thr > 0.9 and sp < 2.8) and (B.gas or t) or nil
  if B.gas and t - B.gas > (B.low and 0.3 or 2) then return let_go("driver", t) end
  -- as hard as needed, the bus tells how much a pedal is worth
  if t - B.lt >= 0.2 then B.a, B.lt, B.lv = (B.lv - sp) / (t - B.lt), t, sp end
  local need = l >= 3 and w.need or 0
  if t - B.t0 > 0.45 and t == B.lt and B.a > 1 and B.p > 0.2 and sp > 1.5 then    -- a bus with weak brakes gets more pedal from the start. a strong one never less, no crash comes before a soft ride
    A.full = max(4, min(CFG.DECEL_FULL, (A.full or CFG.DECEL_FULL) * 0.6 + B.a / B.p * 0.4))
  end
  local p = min(1, need * 1.1 / (A.full or CFG.DECEL_FULL))
  B.p = p >= B.p and p or max(p, min(B.p, CFG.PEDAL_SOFT), B.p - 0.03)
  if need > 0 and t - B.t0 > 0.5 and B.a < need * 0.9 then B.p = min(1, B.p + 0.03) end
  if A.key and call("input.key_down", A.key) == true then B.p = 1 end      -- the driver brakes too, never take that away
  if B.way < 3 and t - B.wt > 0.6 and sp > 2 and (B.w0 - sp) / (t - B.wt) < 0.6 then
    note(fmt("%s does nothing, trying %s", WAYS[B.way], WAYS[B.way + 1]))
    B.way, B.wt, B.w0 = B.way + 1, t, sp
    if thr < 0.2 then A.way = B.way end                 -- remember it for this bus
  end
  if not push(t) then return let_go("refused", t) end
  if B.cut then call("bus.set_vars", { engine_EBS_throttle_restr = 0.0 }) end
end

-- ---- decision ----
-- the first one and the referee have the same eyes. when the second one knows from the lanes that this vehicle misses us, only a light is left
local function misses(a, b)
  if a.kind ~= "vehicle" or type(b.free) ~= "table" then return false end
  for i = 1, #b.free do if b.free[i] == a.id then return true end end
  return false
end

local function vote(t)
  local a, b = A.said[1], A.said[2]
  if a and t - a.at > CFG.STALE then a = nil end
  if b and t - b.at > CFG.STALE then b = nil end
  A.alive = (a and 1 or 0) + (b and 2 or 0)
  if not a or not b or A.brain < 3 then                  -- one of them is missing: the other one goes on alone
    local w = A.brain == 1 and (a or b) or A.brain == 2 and (b or a) or a or b
    if a and b and w == a and a.lvl > 1 and misses(a, b) then return max(1, b.lvl), b.lvl > 1 and b or a end
    return w and w.lvl or 0, w or {}
  end
  local x, y, r = a.lvl, b.lvl, a.ref or 0
  if misses(a, b) then r = min(r, 1) end
  local l = max(min(x, y), min(max(x, y), r))            -- the middle one of three = at least two say so
  return l, y >= x and b or a
end

local function key_name(k)
  if type(k) ~= "string" then return nil end
  if k:match("^%a$") then return "Key" .. k:upper() elseif k:match("^%d$") then return "Digit" .. k end
  if k:match("^Num%d$") then return "Numpad" .. k:sub(4) end
  return ({ Down = "ArrowDown", Up = "ArrowUp", Left = "ArrowLeft", Right = "ArrowRight" })[k] or k
end

local function quiet()
  for _, k in ipairs({ "s1", "s2" }) do if A[k] then call("audio.stop", A[k]); A[k] = nil end end
end

local function step()
  local t = now()
  if not A.on or call("has_vehicle") ~= true then
    if B then let_go("off", t) end
    if A.lvl > 0 then quiet() end
    if A.bus then clear_side() end
    A.lvl, A.w, A.bus = 0, nil, false
    return
  end
  if not A.bus then
    A.bus, A.way, A.key, A.full = true, nil, nil, nil
    for _, q in ipairs(call("input.bindings", true) or {}) do if q.action == "brake" then A.key = key_name(q.key); break end end
  end
  A.v = (call("bus.velocity") or 0) / 3.6
  local l, w = vote(t)
  if A.mode == 3 then l = 0 end
  -- we stopped for this thing and the driver goes on step by step: he knows it, no second brake
  A.crawl = not B and w.id ~= nil and w.id == A.last and t < (A.lastt or 0) and abs(A.v) < CFG.CRAWL
  if A.crawl then A.lastt, l = t + 8, min(l, 2) end
  brake(t, l, w)
  if B and l < 3 then l = 3 end
  if B then A.keep = l >= 1 and w.kind and w or A.keep or w; w = A.keep else A.keep = nil end
  if l == 3 and not (B and B.stand) then
    if t - A.snd > 0.6 then quiet(); A.snd, A.s2 = t, A.siren == 1 and HK.snd.on() and call("audio.play", CFG.WAV_BRAKE, { volume = CFG.VOL_BRAKE }) or nil end
  elseif l == 2 and A.lvl < 2 and t - A.snd > 1.25 then
    A.snd, A.s1 = t, A.ahead == 1 and HK.snd.on() and call("audio.play", CFG.WAV_WARN, { volume = CFG.VOL_WARN }) or nil
  elseif l < 2 or B then quiet() end
  if l >= 2 and A.lvl < 2 then
    local p, q = A.said[1] or {}, A.said[2] or {}
    note(fmt("level %d: %s %s, %.1f m, %.1f s, %.0f km/h, mode %d%d%d, votes %d %d %d", l, w.kind or "?", tostring(w.id), w.d or 0, w.t or 0, A.v * 3.6, A.mode, A.brain, A.dist, p.lvl or 0, q.lvl or 0, p.ref or 0))
  end
  A.lvl, A.w = l, w
  if t - (A.told or -9) > (B and 0.25 or 1) then tell(t) end
end

-- ---- the sides, the lane, the light, wheel spin and the guide lines ----
-- they run on their own timers: an error in here never touches the brake
local sqrt, sin, cos, tan, atan, pi = math.sqrt, math.sin, math.cos, math.tan, math.atan, math.pi
local rad, deg = math.rad, math.deg
local function clamp(v, a, b) return v < a and a or v > b and b or v end
local function num(v) return type(v) == "number" and v == v and abs(v) < math.huge and v or nil end

local SIDE = {
  HW = 1.275,                       -- half width of the bus, m
  MAX_KMH = 40, DEPTH = 2.05,       -- blind spot: only below this speed, how far beside the bus we look
  CLOSE = 0.45, WHEEL = 10,         -- m and degrees: closer than this, or turning towards it = danger
  DRIFT = 0.3, TOUCH = 1.0,         -- m/s: it comes closer to our side, s until it touches
  LANE_KMH = 30, LANE_OFF = 0.60, LANE_MAX = 1.25, LANE_FAR = 2.60, LANE_WHEEL = 15, LANE_QUIET = 2.5, LANE_PAUSE = 6,    -- pause: s between two lane sounds
  LIGHT_M = 80, LIGHT_KMH = 10, LIGHT_HOLD = 0.85,
  SPIN_KMH = 4.5, SPIN_PART = 0.22, SIDE_G = 0.32, LONG_G = 0.36, JERK = 4.8,
  LINES_KMH = 22, LINES_N = 9, LINES_UP = 0.08,
}
clear_side = function()
  M.bl, M.br, M.tl, M.tr, M.ldw, M.quiet, M.asr, M.hard, M.hardg, M.hardt = 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
  M.code, M.dist, M.sec, M.vrec, M.wait, M.waitt, M.aspect, M.bend, M.ax, M.ay = 0, 0, -1, 0, 0, 0, nil, 0, nil, nil
  M.next, M.gaps = {}, {}
end
clear_side()

-- sizes: from the cockpit, else usual ones. y is forward from the origin of the part
local G = {}
local function measure()
  local n = floor(tonumber(call("bus.trailers")) or 0)
  local len, wb = n >= 1 and 11.5 or 12, n >= 1 and 5.65 or 5.85
  G.n, G.front, G.rear, G.wb, G.axle, G.parts = n, len / 2, -len / 2, wb, len / 2 - 2.65 - wb, nil
  local p, f = A.profile, call("bus.file")
  if p and type(f) == "string" and f:gsub("/", "\\"):lower() == p.file then
    G.parts = p.parts
    if p.parts and p.parts[1] then G.front, G.rear = p.parts[1].front, p.parts[1].rear end
    if p.axle_f and p.axle_r then G.wb, G.axle = p.axle_f - p.axle_r, p.axle_r end
  end
end
local function part_of(i)
  local t = G.parts and G.parts[i + 1]
  if t then return t.front, t.rear end
  return 3.25, -3.25
end
local function backwards(v, limit)
  if call("bus.gear") == -1 or v < limit then return true end
  local sel = num(call("var", "antrieb_getr_gangwahl"))
  if not sel then return false end
  if sel >= 0.5 then M.sel = true; return false end
  return M.sel == true and v < 5
end

-- gap between our side and a box, only the piece of it between y lo and hi. -1 left, 1 right, nil = not beside us
local function gap_to(cx, cy, ax, ay, hw, hl, lo, hi)
  local a, b = 1e9, -1e9
  local px, py = cx + ax * hl - ay * hw, cy + ay * hl + ax * hw
  for i = 1, 4 do
    local l, w = (i == 1 or i == 4) and hl or -hl, i <= 2 and 1 or -1
    local qx, qy = cx + ax * l + ay * hw * w, cy + ay * l - ax * hw * w
    local x1, y1, x2, y2 = px, py, qx, qy
    if y1 > y2 then x1, y1, x2, y2 = x2, y2, x1, y1 end
    if y2 >= lo and y1 <= hi then
      local d = y2 - y1
      if d > 1e-6 then
        local k = (x2 - x1) / d
        if y2 > hi then x2 = x1 + (hi - y1) * k end
        if y1 < lo then x1 = x1 + (lo - y1) * k end
      end
      a, b = min(a, x1, x2), max(b, x1, x2)
    end
    px, py = qx, qy
  end
  if a > b then return nil end
  local mid = (a + b) / 2
  if abs(mid) < SIDE.HW - 0.15 then return nil end       -- that is in front of us or behind us
  if mid < 0 then return -b - SIDE.HW, -1 end
  return a - SIDE.HW, 1
end

local STOP = { waiting = true, to_bus = true, boarding = true, leaving = true, riding = true, seated = true }
local function blind(v, x, y, z, rx, ry, fx, fy, steer, ind)
  local sp = abs(v)
  local lv, tail = { [-1] = 0, [1] = 0 }, { [-1] = 0, [1] = 0 }
  local turn = { [-1] = ind == "left" or steer < -SIDE.WHEEL, [1] = ind == "right" or steer > SIDE.WHEEL }    -- hazard lights are no turn
  local function hit(gap, s, rear)
    local l = (turn[s] or sp > 2 and gap < SIDE.CLOSE) and 2 or 1
    lv[s] = max(lv[s], l)
    if rear then tail[s] = max(tail[s], l) end
  end
  local tx, ty, _, tax, tay, _, tfx, tfy
  if G.n >= 1 then tx, ty, _, tax, tay, _, tfx, tfy = call("body_frame", G.n) end
  if not (num(tx) and num(tfx)) then tx = nil end
  local tf, tr = part_of(G.n)
  local f0, f1, t0, t1 = G.rear - 1.2, G.front + 1, tr - 1.6, tf + 0.6
  local function both() return lv[-1] == 2 and lv[1] == 2 end
  -- is the gap to this one getting smaller so fast that it touches soon
  local t = now()
  local function drift(id, gap, s)
    local k = id * 2 + (s > 0 and 1 or 0)
    local o = M.gaps[k]
    if not o or t - o.t > 0.4 then M.gaps[k] = { g = gap, t = t, r = 0, n = 0 }; return end
    if t - o.t >= 0.12 then
      o.r, o.n = o.r + ((o.g - gap) / (t - o.t) - o.r) * 0.5, o.n + 1
      o.g, o.t = gap, t
    end
    if sp > 2 and o.n >= 2 and o.r > SIDE.DRIFT and gap < o.r * SIDE.TOUCH then turn[s], M.drift = true, t end
  end
  if t - (M.swept or 0) > 5 then M.swept = t; for k, o in pairs(M.gaps) do if t - o.t > 2 then M.gaps[k] = nil end end end
  for _, q in ipairs(call("traffic.list", 25) or {}) do
    if q.x and q.y and abs((q.z or z) - z) <= 4 then
      local dx, dy = q.x - x, q.y - y
      local d = dx * dx + dy * dy
      if d <= 625 and d > 0.25 then
        local b = type(q.bounding_box) == "table" and q.bounding_box or {}
        local hw, hl, h = b.width and b.width / 2 or 1, b.length and b.length / 2 or 2.2, rad(b.heading or q.heading or 0)
        local s, c, cx, cy = sin(h), cos(h), b.cx or 0, b.cy or 0
        dx, dy = dx + cx * c + cy * s, dy - cx * s + cy * c
        local g, w = gap_to(dx * rx + dy * ry, dx * fx + dy * fy, s * rx + c * ry, s * fx + c * fy, hw, hl, f0, f1)
        if g and g <= SIDE.DEPTH then if q.id then drift(q.id, g, w) end; hit(g, w) end
        if tx and not both() then
          local ex, ey = dx + x - tx, dy + y - ty
          g, w = gap_to(ex * tax + ey * tay, ex * tfx + ey * tfy, s * tax + c * tay, s * tfx + c * tfy, hw, hl, t0, t1)
          if g and g <= SIDE.DEPTH + 0.25 then hit(g, w, true) end
        end
      end
    end
  end
  for _, q in ipairs(not both() and call("people.list", 15) or {}) do
    -- people waiting at a stop or getting on and off are no danger
    if q.aboard == false and q.x and q.y and not q.ai_bus and not STOP[q.state or ""] and abs((q.z or z) - z) <= 3.5 then
      local dx, dy = q.x - x, q.y - y
      local d = dx * dx + dy * dy
      if d <= 225 and d > 0.16 then
        local lon, lat = dx * fx + dy * fy, dx * rx + dy * ry
        local o = abs(lat)
        if lon >= f0 and lon <= f1 and o >= SIDE.HW - 0.15 and o <= SIDE.HW + SIDE.DEPTH then hit(o - SIDE.HW, lat < 0 and -1 or 1) end
        if tx and not both() then
          dx, dy = q.x - tx, q.y - ty
          lon, lat = dx * tfx + dy * tfy, dx * tax + dy * tay
          o = abs(lat)
          if lon >= t0 and lon <= t1 and o >= SIDE.HW - 0.15 and o <= SIDE.HW + SIDE.DEPTH + 0.25 then hit(o - SIDE.HW, lat < 0 and -1 or 1, true) end
        end
      end
    end
  end
  local loud = sp >= 1.5 or ind == "left" or ind == "right"    -- we stand and dont want to go: only show it
  local top = loud and 2 or 1
  M.bl, M.br, M.tl, M.tr = min(lv[-1], top), min(lv[1], top), min(tail[-1], top), min(tail[1], top)
  return loud
end

-- 2 in the lane, 3 over the left line, 4 over the right one, 1 no idea right now
local function lane(x, y, rx, ry, steer)
  if M.quiet > 0 then return 2 end
  if abs(steer) > SIDE.LANE_WHEEL then return 1 end
  local c = call("map.lane", x, y)
  local d = type(c) == "table" and num(c.distance)
  if not d or d > SIDE.LANE_MAX then return 1 end
  if d <= SIDE.LANE_OFF then return 2 end
  local r, l = call("map.lane", x + rx * 0.5, y + ry * 0.5), call("map.lane", x - rx * 0.5, y - ry * 0.5)
  local dr = type(r) == "table" and r.index == c.index and num(r.distance)
  local dl = type(l) == "table" and l.index == c.index and num(l.distance)
  if dr and dl then return dr > dl + 0.04 and 4 or dl > dr + 0.04 and 3 or 2 end
  return M.ldw >= 3 and M.ldw or 1                       -- one side is already the next lane: keep what we had
end

local function cry(k, wav, vol, pause)
  local t = now()
  if t < (M.next[k] or -9) then return end
  M.next[k] = t + pause
  call("audio.play", wav, { volume = vol })
end
local function sides()
  if not A.on or not A.bus then return end
  if not G.n then measure() end
  if A.grace and A.grace > 0 then A.grace = A.grace - 0.066 end
  local v = num(call("bus.velocity")) or 0
  local x, y, z, rx, ry, _, fx, fy = call("body_frame", 0)
  if not (num(x) and num(fx)) then return end
  local steer, ind = num(call("bus.steering_angle")) or 0, indicator()
  M.quiet = (ind == "left" or ind == "right" or ind == "hazard") and SIDE.LANE_QUIET or max(0, M.quiet - 0.066)
  M.drift = nil
  local loud = A.blind < 3 and blind(v, x, y, z, rx, ry, fx, fy, steer, ind)
  if A.blind < 3 and (abs(v) < SIDE.MAX_KMH or M.drift) then
    if loud and A.lvl < 3 and A.blind == 1 and HK.snd.on() then
      if M.bl == 2 then cry("bl", "aegis_bs_left.wav", 0.56, 1.1) end
      if M.br == 2 then cry("br", "aegis_bs_right.wav", 0.56, 1.1) end
    end
  else M.bl, M.br, M.tl, M.tr = 0, 0, 0, 0 end
  local was = M.ldw
  M.ldw = A.lane < 3 and v >= SIDE.LANE_KMH and not backwards(v, -0.5) and lane(x, y, rx, ry, steer) or 0
  if M.ldw >= 3 and M.ldw ~= was then note(fmt("lane: over the %s line, %.0f km/h, steering %.0f", M.ldw == 3 and "left" or "right", v, steer)) end
  if A.lvl == 0 and A.lane == 1 and HK.snd.on() then
    if M.ldw == 3 then cry("lane", "aegis_ldw_left.wav", 0.52, SIDE.LANE_PAUSE) elseif M.ldw == 4 then cry("lane", "aegis_ldw_right.wav", 0.52, SIDE.LANE_PAUSE) end
  end
end

-- the game gives the nearest light of every street we could turn into, also side roads. so look for the first light on our
-- own way (aegis_adas2 sends it, it comes from the cockpit) and take the answer only if it stands at the same place
local WAY = { n = 0, seen = {} }
function WAY.lane(x, y)                                  -- lane number if the lane at this place has a light, else false
  local k = floor(x) * 1048576 + floor(y)
  local c = WAY.seen[k]
  if c == nil then
    if WAY.n > 600 then WAY.n, WAY.seen = 0, {} end
    local l = call("map.lane", x, y)
    c = type(l) == "table" and l.traffic_light == true and (num(l.distance) or 9) < 1.5 and l.index or false
    WAY.n, WAY.seen[k] = WAY.n + 1, c
  end
  return c
end
-- also gives the place of the light if the cockpit told it. true: ours, false: not ours or not clear yet, nil: we have no way to compare with
function WAY.ours(dist)
  local p, x, y = WAY.p, call("bus.position")
  WAY.next = nil
  if not p or not num(x) or #p < 4 then return nil end
  -- where are we on it
  local best, i0, u0 = 16, nil, 0
  for i = 1, #p - 3, 2 do
    local dx, dy = p[i + 2] - p[i], p[i + 3] - p[i + 1]
    local n = dx * dx + dy * dy
    local u = n > 1e-6 and max(0, min(1, ((x - p[i]) * dx + (y - p[i + 1]) * dy) / n)) or 0
    local d = (p[i] + u * dx - x) ^ 2 + (p[i + 1] + u * dy - y) ^ 2
    if d < best then best, i0, u0 = d, i, u end
  end
  if not i0 then return nil end
  -- the cockpit knows the lights on our way. 1 real, 2 helper without a lamp, always green, 3 gate, 4 wired to the wrong light
  if WAY.l then
    local s, near, real, lx, ly = 0, 7, nil, nil, nil
    dist = dist or 1e9
    for i = i0, #p - 3, 2 do
      local dx, dy = p[i + 2] - p[i], p[i + 3] - p[i + 1]
      local n = dx * dx + dy * dy
      local len = sqrt(n)
      for k = 1, #WAY.l - 2, 3 do
        local u = n > 1e-6 and ((WAY.l[k] - p[i]) * dx + (WAY.l[k + 1] - p[i + 1]) * dy) / n or -1
        if u >= 0 and u <= 1 and (WAY.l[k] - p[i] - u * dx) ^ 2 + (WAY.l[k + 1] - p[i + 1] - u * dy) ^ 2 < 4 then
          local d = s + (u - (i == i0 and u0 or 0)) * len
          local e = abs(d - dist)
          if d > -1 and e < near then near, real, lx, ly = e, WAY.l[k + 2] == 1, WAY.l[k], WAY.l[k + 1] end
          if d > 2 and WAY.l[k + 2] ~= 2 and (not WAY.next or d < WAY.next) then WAY.next, WAY.kind = d, WAY.l[k + 2] end
        end
      end
      s = s + len * (i == i0 and 1 - u0 or 1)
    end
    if real ~= nil then return real, lx, ly end
    return abs(s - dist) < 7
  end
  if not dist then return nil end
  -- the lane we are on is past its stop line, a light needs two places in a row (a crossing lane has only one)
  local own, last, s = WAY.lane(x, y), nil, 0
  for i = i0, #p - 3, 2 do
    local dx, dy = p[i + 2] - p[i], p[i + 3] - p[i + 1]
    s = s + sqrt(dx * dx + dy * dy) * (i == i0 and 1 - u0 or 1)
    local l = WAY.lane(p[i + 2], p[i + 3])
    if l and l ~= own and l == last then return abs(s - 3 - dist) < 7 end
    if l ~= own then own = own and l and own or nil end
    last = l
  end
  return abs(s - dist) < 7                               -- our way ends where the streets split: the light there is for all of them
end

-- 1 the green is long enough, 2 it is not: roll, 3 red: roll, 4 red: wait, 5 a light comes but the game does not tell its colour yet, 6 a gate
local function light(v, brk)
  local q = not backwards(v, -0.5) and call("traffic.light_ahead", SIDE.LIGHT_M) or nil
  if type(q) ~= "table" or not num(q.distance) then q = nil end
  local ours, lx, ly
  ours, lx, ly = WAY.ours(q and q.distance)
  if ours == false then q = nil end
  if WAY.p then
    local o = q and { aspect = q.aspect, change_in = q.change_in, distance = q.distance, x = lx, y = ly } or { none = true }
    call("plugin.send", "aegis_dispatch", "own_light", o)
    call("plugin.send", "aegis_alltag", "own_light", o)
  end
  local a, d = type(q) == "table" and q.aspect or nil, type(q) == "table" and num(q.distance)
  if not a or a == "dark" or not d then
    M.code, M.wait, M.waitt, M.aspect = 0, 0, 0, nil
    if WAY.next and a ~= "dark" and not backwards(v, -0.5) then
      M.code = WAY.kind == 3 and 6 or 5
      M.dist, M.sec, M.vrec = floor(WAY.next + 0.5), -1, 0
      if M.code == 6 and WAY.next > 45 then M.code = 0 end
    end
    return
  end
  local c, m = num(q.change_in), max(v, 0) / 3.6
  local eta, fast = m > 0.5 and d / m or 999, v >= SIDE.LIGHT_KMH
  local code, rec = 0, 0
  if a == "green" then code = c and c > 0 and fast and eta > c - 0.5 and 2 or 1
  elseif a == "yellow" or a == "green_yellow" then code = d > 10 and fast and brk < 0.05 and 2 or 4
  elseif a == "red" or a == "red_yellow" then
    local k = c and c > 0.6 and d > 6 and d / c * 3.6 or 0
    if k >= 10 and k <= 55 then rec = floor(k + 0.5) end
    code = a == "red" and fast and brk < 0.05 and (not c or eta < c - 0.6) and 3 or 4
  end
  -- same light, other advice: wait a moment before we show it
  if a == M.aspect and M.code ~= 0 and code ~= M.code then
    if M.wait ~= code then M.wait, M.waitt = code, 0 end
    M.waitt = M.waitt + 0.2
    if M.waitt < SIDE.LIGHT_HOLD then code = M.code else M.wait, M.waitt = 0, 0 end
  else M.wait, M.waitt = 0, 0 end
  M.aspect, M.code, M.dist, M.sec, M.vrec = a, code, floor(d + 0.5), c and c >= 0 and floor(c + 0.5) or -1, rec
end

-- wheel spin, and moves the passengers dont like: 1 brake, 2 bend, 3 jolt
local function moves(v, thr)
  M.asr = max(0, M.asr - 0.2)
  if M.hardt > 0 then M.hardt = M.hardt - 0.2; if M.hardt <= 0 then M.hardt, M.hard, M.hardg = 0, 0, 0 end end
  if thr > 0.10 and (v >= 3 or thr > 0.25) then
    for _, w in ipairs(call("bus.wheels") or {}) do
      local n, r = num(w.rpm), num(w.radius)
      if w.driven == true and n and r and r > 0.15 and r < 1.2 then
        local k = abs(n) * r * 2 * pi * 0.06
        if k < 220 and k - v > SIDE.SPIN_KMH and (k - v) / max(v, 5) > SIDE.SPIN_PART then M.asr = 1.2; break end
      end
    end
  end
  local ax, ay = call("bus.acceleration")
  ax, ay = num(ax), num(ay)
  if ax and ay and (A.grace or 0) <= 0 and v > 2.5 then
    local side, long = abs(ax) / 9.80665, abs(ay) / 9.80665
    if long >= SIDE.LONG_G and long >= side then M.hard, M.hardg, M.hardt = 1, long, 1.8
    elseif side >= SIDE.SIDE_G then M.hard, M.hardg, M.hardt = 2, side, 1.8
    elseif M.ax and M.ay and ((ax - M.ax) / 0.2) ^ 2 + ((ay - M.ay) / 0.2) ^ 2 >= SIDE.JERK ^ 2 and (M.hard == 0 or M.hardt < 0.6) then
      M.hard, M.hardg, M.hardt = 3, max(side, long), 1.4
    end
  end
  M.ax, M.ay = ax, ay
end
local function slow()
  if not A.on or not A.bus then return end
  local v = num(call("bus.velocity")) or 0
  local thr, brk = call("bus.controls")
  light(v, num(brk) or 0)
  moves(abs(v), num(thr) or 0)
end

-- guide lines on the road while we turn slowly or drive back: 1-2 corners, 3-6 rear parts, 7-8 bars across the ends
local LINE = { ids = { "aegis_ar_fl", "aegis_ar_fr", "aegis_ar_rl", "aegis_ar_rr", "aegis_ar_t2l", "aegis_ar_t2r", "aegis_ar_fbar", "aegis_ar_rbar" }, p = {}, o = {}, used = {} }
for i = 1, 8 do LINE.p[i], LINE.o[i] = {}, { radius = i <= 6 and 0.028 or 0.0238, color = { 0, 0, 0, 0 }, frame = "world" } end
local RED = { 0.96, 0.22, 0.22 }
local function paint(i, c, a) local k = LINE.o[i].color; k[1], k[2], k[3], k[4] = c[1], c[2], c[3], a end
local function dot(i, k, x, y, z)
  local g, p = num(call("map.ground", x, y)), LINE.p[i]
  if not g or abs(g - z) >= 4.5 then g = z end
  p[k * 3 + 1], p[k * 3 + 2], p[k * 3 + 3] = x, y, g + SIDE.LINES_UP
end
local function draw(i) call("cable.set", LINE.ids[i], LINE.p[i], LINE.o[i]); LINE.used[i], LINE.any = true, true end
local function wipe(i) if LINE.used[i] then LINE.used[i] = nil; call("cable.remove", LINE.ids[i]) end end
local function wipe_all() M.lines = false; if LINE.any then LINE.any, LINE.used = false, {}; call("cable.clear") end end
local function bar(i, a, b, z)
  local p, q, e = LINE.p[a], LINE.p[b], (SIDE.LINES_N - 1) * 3
  for k = 0, 4 do dot(i, k, p[e + 1] + (q[e + 1] - p[e + 1]) * k / 4, p[e + 2] + (q[e + 2] - p[e + 2]) * k / 4, z) end
end
local function bend_color(d)                             -- green, yellow, red
  if d <= 18 then return { 0.16, 0.86, 0.50 }, 0.88 end
  if d <= 34 then local t = (d - 18) / 16; return { 0.16 + 0.82 * t, 0.86 - 0.06 * t, 0.50 - 0.36 * t }, 0.90 end
  local t = clamp((d - 34) / 16, 0, 1)
  return { 0.98, 0.80 - 0.58 * t, 0.14 + 0.06 * t }, 0.94
end
local function lines()
  if not A.on or not A.bus or not G.n or A.lines == 2 then return wipe_all() end
  local v = num(call("bus.velocity")) or 0
  local back = backwards(v, -0.3)
  if not back and abs(v) >= SIDE.LINES_KMH then M.bend = 0; return wipe_all() end
  local x, y, z, rx, ry, _, fx, fy = call("body_frame", 0)
  if not (num(x) and num(fx)) then return wipe_all() end
  local steer = num(call("bus.steering_angle")) or 0
  local k = tan(clamp(rad(steer), -1.15, 1.15)) / G.wb
  local R = abs(k) >= 0.0008 and 1 / k or nil
  local last = SIDE.LINES_N - 1
  local function arc(i, lat, lon, len, dir)              -- the way one corner takes
    local r, a, da
    if R then
      r = sqrt((lat - R) ^ 2 + (lon - G.axle) ^ 2)
      a, da = atan(lon - G.axle, lat - R), len / last / max(2.5, abs(R)) * (R > 0 and -1 or 1) * dir
    end
    for n = 0, last do
      local u, w = lat, lon + dir * n * len / last
      if r and r >= 0.15 then u, w = R + r * cos(a + n * da), G.axle + r * sin(a + n * da) end
      dot(i, n, x + u * rx + w * fx, y + u * ry + w * fy, z)
    end
  end
  local HW, from, len, dir = SIDE.HW, back and G.rear or G.front, back and 8.5 or 10.5, back and -1 or 1
  for i = 1, 2 do
    arc(i, i == 1 and -HW or HW, from, len, dir)
    local s = i == 1 and M.bl or M.br
    if A.lvl >= 2 then paint(i, { 0.96, 0.20, 0.22 }, 0.94) elseif s == 2 then paint(i, RED, 0.94)
    elseif s == 1 then paint(i, { 0.98, 0.76, 0.14 }, 0.90) elseif back then paint(i, { 0.98, 0.72, 0.16 }, 0.88)
    else paint(i, { 0.18, 0.85, 0.62 }, 0.84) end
    draw(i)
  end
  bar(7, 1, 2, z)
  paint(7, LINE.o[1].color, 0.72)
  draw(7)
  local most = 0
  if G.n >= 1 then
    local px, py, l, r, lz = fx, fy, nil, nil, z
    for s = 1, min(G.n, 2) do
      local sx, sy, sz, ax, ay, _, gx, gy = call("body_frame", s)
      if num(sx) and num(gx) then
        local d = abs(deg(atan(px * gy - py * gx, clamp(px * gx + py * gy, -1, 1))))
        most, px, py = max(most, d), gx, gy
        local w = HW + clamp(d * 0.009, 0, 0.35)         -- more bend needs more room
        local a, b = part_of(s)
        b = b - (back and 3.8 or 1.4)
        l, r, lz = s * 2 + 1, s * 2 + 2, sz
        local c, al = bend_color(d)
        for i = l, r do
          local side = i == l and -w or w
          for n = 0, last do
            local q = a + (b - a) * n / last
            dot(i, n, sx + side * ax + q * gx, sy + side * ay + q * gy, sz)
          end
          if (i == l and M.bl or M.br) == 2 then paint(i, RED, 0.95) else paint(i, c, al) end
          draw(i)
        end
      end
    end
    if G.n < 2 then wipe(5); wipe(6) end
    if l then bar(8, l, r, lz); paint(8, (bend_color(most)), 0.78); draw(8) else wipe(8) end
  else                                                   -- no rear part: how far the other end swings out
    for i = 3, 4 do
      arc(i, i == 3 and -HW or HW, back and G.front or G.rear, back and 4 or 5.5, 1)
      if (i == 3 and M.bl or M.br) == 2 then paint(i, RED, 0.92) else paint(i, abs(steer) > 22 and { 0.96, 0.74, 0.16 } or { 0.35, 0.76, 0.94 }, 0.68) end
      draw(i)
    end
    wipe(5); wipe(6); wipe(8)
  end
  M.lines, M.bend = true, most
end

-- ---- hud ----
local KIND = { vehicle = 1, person = 2, solid = 3, parked = 4 }
local function out()                                     -- to the cockpit
  A.seq = A.seq + 1
  local s
  if not A.on then s = '"on":false'
  elseif not A.bus then return
  else
    s = fmt('"on":true,"lvl":%d,"act":%d,"mode":%d,"brain":%d,"dist":%d,"target":1', A.lvl, B and (B.stand and 3 or 2) or 0, A.mode, A.brain, A.dist)
    s = s .. fmt(',"bl":%d,"br":%d,"tl":%d,"tr":%d,"ldw":%d,"asr":%s,"comf":%d,"ar":%s', M.bl, M.br, M.tl, M.tr, M.ldw, tostring(M.asr > 0), M.hard, tostring(M.lines == true))
    if M.hard > 0 then s = s .. fmt(',"g":%.2f', M.hardg) end
    if M.lines and G.n and G.n >= 1 then s = s .. fmt(',"art":%d', floor(M.bend + 0.5)) end
    if A.lvl > 0 and A.w then s = s .. fmt(',"kind":%d,"ttc":%.1f,"dir":%d', KIND[A.w.kind] or 0, max(0, min(9.9, A.w.t or 0)), floor(clamp(num(A.w.dir) or 0, -90, 90) + 0.5)) end
  end
  call("send", A.port, fmt('{"v":1,"src":"adas","seq":%d,"t":"state",%s}', A.seq, s))
end

local function out_light()
  if not A.on or not A.bus then return end
  A.seq = A.seq + 1
  call("send", A.port, fmt('{"v":1,"src":"adas","seq":%d,"t":"glosa","code":%d,"dist":%d,"sec":%d,"vrec":%d}', A.seq, A.light == 2 and 0 or M.code, M.dist, M.sec, M.vrec))
end

local BRAINS = { --[[T]] "Single brain", --[[T]] "Dual brain", --[[T]] "Mixed" }
local DISTS = { --[[T]] "Far", --[[T]] "Medium", --[[T]] "Near" }
local MODES = { --[[T]] "Emergency brake on", --[[T]] "Warning only", --[[T]] "Emergency brake off" }
local THINGS = { vehicle = --[[T]] "Vehicle ahead", person = --[[T]] "Pedestrian", solid = --[[T]] "Obstacle", parked = --[[T]] "Parked car" }
local function panel()                                   -- small one of the game, only while the cockpit is not there
  local bare = now() < (A.bare or -9)                    -- the player switched the cockpit off: warnings only
  local function gone() if A.sig then A.sig = nil; call("ui.remove", CFG.PANEL) end end
  if not (A.on and A.bus and (bare or now() > (A.hide or -9))) then return gone() end
  local a, b, c = T(MODES[A.mode]), T(BRAINS[A.brain]) .. " · " .. T(DISTS[A.dist]), "#F8FAFC"
  if A.lvl > 0 and A.w then
    a = B and T("Emergency brake") or A.lvl >= 2 and T("Brake now") or ""
    b, c = T(THINGS[A.w.kind] or THINGS.vehicle) .. " · " .. I18N.num(fmt("%.1f", A.w.t or 0)) .. " " .. T("s"), A.lvl >= 2 and "#F87171" or "#FBBF24"
  elseif M.bl == 2 or M.br == 2 then a, c = M.bl == M.br and T("Both sides blocked") or M.bl == 2 and T("Left blind spot") or T("Right blind spot"), "#F87171"
    if bare then b = "" end
  elseif M.ldw >= 3 then a, c = M.ldw == 3 and T("Lane departure left") or T("Lane departure right"), "#FBBF24"
    if bare then b = "" end
  elseif bare then return gone()
  elseif M.asr > 0 then a, c = T("ASR · wheel spin"), "#FBBF24"
  end
  local _, high = call("ui.screen")
  local y = bare and num(high) and floor(high * 0.11) or 54    -- over the road, not at the edge
  if a .. b .. y == A.sig then return end
  A.sig = a .. b .. y
  local row = {}
  if a ~= "" then row[1] = { type = "text", text = a, size = 11, weight = "bold", color = c, wrap = false } end
  if b ~= "" then row[#row + 1] = { type = "text", text = b, size = 11, color = c, wrap = false } end
  call("ui.set", CFG.PANEL, { anchor = "top", x = 0, y = y, width = 330, background = "#181B1EC8", padding = 7, radius = 10,
    children = { { type = "row", align = "center", gap = 10, children = row } } })
end

local function toast(text, title) call("ui.toast", text, { title = title, seconds = 2.5 }) end

-- ---- everything the player can switch ----
-- the settings menu shows these rows, value = place in names
local SWITCH = {
  { id = "on", text = --[[T]] "All assistants", names = { --[[T]] "On", --[[T]] "Off" } },
  { id = "mode", text = --[[T]] "Emergency brake", names = { --[[T]] "On", --[[T]] "Warning only", --[[T]] "Off" } },
  { id = "flank", text = --[[T]] "Brake for the sides of the bus", names = { --[[T]] "On", --[[T]] "Warning only" } },
  { id = "brain", text = --[[T]] "Who decides", names = BRAINS },
  { id = "dist", text = --[[T]] "Warning distance", names = DISTS },
  { id = "ahead", text = --[[T]] "Sound of the collision warning", names = { --[[T]] "On", --[[T]] "Silent" } },
  { id = "siren", text = --[[T]] "Sound of the emergency brake", names = { --[[T]] "On", --[[T]] "Silent" } },
  { id = "blind", text = --[[T]] "Blind spot warning", names = { --[[T]] "On", --[[T]] "Silent", --[[T]] "Off" } },
  { id = "lane", text = --[[T]] "Lane warning", names = { --[[T]] "On", --[[T]] "Silent", --[[T]] "Off" } },
  { id = "lines", text = --[[T]] "Guide lines", names = { --[[T]] "On", --[[T]] "Off" } },
  { id = "light", text = --[[T]] "Traffic light advice", names = { --[[T]] "On", --[[T]] "Off" } },
}
local function switches()
  local out = {}
  for i, s in ipairs(SWITCH) do
    local n = {}
    for k, w in ipairs(s.names) do n[k] = T(w) end
    out[i] = { id = s.id, text = T(s.text), names = n, v = s.id == "on" and (A.on and 1 or 2) or A[s.id] }
  end
  return out
end
local function switch(id, v)
  if id == "on" and (v == 1 or v == 2) then              -- not saved: they are on again after the next start
    A.on = v == 1
    if not A.on then clear_side(); wipe_all() end
    step()
  elseif SAVED[id] and v and v >= 1 and v <= SAVED[id] and v % 1 == 0 then
    A[id] = v
    if (id == "ahead" or id == "siren") and v == 2 then quiet() end
    if id == "mode" and v ~= 1 then let_go("mode", now()) elseif id == "dist" or id == "flank" then tell(now()) elseif id == "brain" then note("brain " .. v) end
    save()
  else return false end
  return true
end

-- ---- start ----
load_settings()
call("on", "message", function(from, topic, data)
  if I18N.hear(topic, data) then A.sig = nil; return end
  if type(data) ~= "table" then return end
  if topic == "adas_way" and from == "aegis_adas2" then WAY.p = type(data) == "table" and type(data.p) == "table" and data.p or nil; WAY.l = WAY.p and type(data.l) == "table" and data.l or nil; return end
  if topic == "adas_brain" and (from == "aegis_adas1" or from == "aegis_adas2") then
    A.said[from == "aegis_adas1" and 1 or 2] = { at = now(), lvl = tonumber(data.lvl) or 0, ref = tonumber(data.ref), free = data.free, kind = data.kind, id = data.id, d = tonumber(data.d), t = tonumber(data.t), need = tonumber(data.need), dir = tonumber(data.dir) }
  elseif topic == "veh_profile" and type(data.file) == "string" then
    local p = A.profile
    if not p or p.file ~= data.file or p.gen ~= data.gen then A.profile, G.n = data, nil end
  elseif topic == "cockpit" then
    A.hide, A.bare, A.port = data.hide == true and now() + 3 or -9, data.bare == true and now() + 3 or -9, tonumber(data.port) or A.port
  elseif topic == "aegis_hotkeys" then
    call("plugin.send", from, "aegis_switches", { list = switches() })
  elseif topic == "aegis_switch" and type(data.id) == "string" then
    if switch(data.id, tonumber(data.v)) then call("plugin.send", from, "aegis_switches", { list = switches() }) end
  end
end)
call("on", "vehicle", function() let_go("new bus", now()); A.bus, A.said, A.grace, G.n = false, {}, 2.5, nil; clear_side(); M.sel = nil; wipe_all() end)
call("on", "stop", function() let_go("end", now()); quiet(); wipe_all() end)

HK.add("adas_all", 2, CFG.KEY_ALL, --[[T]] "All assistants on / off", function()
  switch("on", A.on and 2 or 1)
  toast(A.on and T("On · %s", T(MODES[A.mode])) or T("Off"), T("Driver assistants"))
end)
HK.add("aeb_mode", 2, CFG.KEY_MODE, --[[T]] "Emergency brake: on → warning only → off", function()
  switch("mode", A.mode % 3 + 1)
  toast(({ T("On · warns and brakes"), T("Warning only · does not brake"), T("Off · lane and blind spot warnings stay on") })[A.mode], T("Emergency brake"))
end)
HK.add("adas_brain", 2, CFG.KEY_BRAIN, --[[T]] "Who decides: single brain → dual brain → mixed", function()
  switch("brain", A.brain % 3 + 1)
  toast(({ T("Single brain · only what it sees now"), T("Dual brain · also knows the lanes"), T("Mixed · two of three votes decide") })[A.brain], T("Who decides"))
end)
HK.add("aeb_distance", 2, CFG.KEY_DIST, --[[T]] "Warning distance: far → medium → near", function()
  switch("dist", A.dist % 3 + 1)
  toast(T(DISTS[A.dist]), T("Warning distance"))
end)
-- no keys for these from us, the player can give them one in the settings menu
local function turn(id, s)
  return function()
    switch(id, A[id] % #s.names + 1)
    toast(T(s.names[A[id]]), T(s.text))
  end
end
HK.add("adas_blind", 2, "", --[[T]] "Blind spot warning: on → silent → off", turn("blind", SWITCH[8]))
HK.add("adas_lane", 2, "", --[[T]] "Lane warning: on → silent → off", turn("lane", SWITCH[9]))
HK.add("adas_lines", 2, "", --[[T]] "Guide lines on / off", turn("lines", SWITCH[10]))
HK.add("adas_light", 2, "", --[[T]] "Traffic light advice on / off", turn("light", SWITCH[11]))
HK.add("adas_ahead", 2, "", --[[T]] "Sound of the collision warning", turn("ahead", SWITCH[6]))
HK.add("adas_siren", 2, "", --[[T]] "Sound of the emergency brake", turn("siren", SWITCH[7]))
HK.add("adas_flank", 2, "", --[[T]] "Brake for the sides of the bus", turn("flank", SWITCH[3]))
-- the sounds of the assistants are rows of the assist page, only "all sounds off" comes from the sounds page
HK.snd.listen()
HK.listen()

-- every timer counts its own errors, so a broken small helper cannot switch off the brake
local function safe(name, f, brakes)
  local bad = 0
  return function()
    if bad > 20 then return end
    local ok, err = pcall(f)
    if not ok then
      bad = bad + 1
      if bad == 1 or bad == 21 then log("error in " .. name .. ": " .. tostring(err)) end
      if brakes and B then pcall(let_go, "error", now()) end
    end
  end
end
call("every", 0.05, safe("brake", step, true))
call("every", 0.066, safe("sides", sides))
call("every", 0.066, safe("hud", out))
call("every", 0.1, safe("lines", lines))
call("every", 0.2, safe("light", slow))
call("every", 0.2, safe("light hud", out_light))
call("every", 0.2, safe("panel", panel))
log(fmt("ready, mode %d, brain %d, distance %d", A.mode, A.brain, A.dist))
