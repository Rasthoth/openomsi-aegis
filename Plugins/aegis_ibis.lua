-- aegis_ibis.lua - driver login / PIN card and HOF route finder
-- SPDX-License-Identifier: GPL-3.0-or-later
-- finds which line/route code to type into the IBIS for the current trip
-- key: I opens/closes it (ignored while typing), never takes focus
-- the PIN card shows at once, HOF search runs in small steps so the game never stutters

local math_abs   = math.abs
local math_floor = math.floor
local math_huge  = math.huge
local math_max   = math.max
local math_min   = math.min
local str_fmt    = string.format
local str_find   = string.find
local str_gsub   = string.gsub
local str_lower  = string.lower
local str_match  = string.match
local str_gmatch = string.gmatch
local str_sub    = string.sub
local str_upper  = string.upper
local tbl_concat = table.concat
local tbl_sort   = table.sort

-- lang:begin (made by tools/build_lang.py, edit lang/strings.txt instead)
local I18N = { cur = "en", list = { "en", "tr", "de", "pl", "cs", "hu", "fr", "ru" }, name = { en = "English", tr = "Türkçe", de = "Deutsch", pl = "Polski", cs = "Čeština", hu = "Magyar", fr = "Français", ru = "Русский" },
  dec = { en = ".", tr = ",", de = ",", pl = ",", cs = ",", hu = ",", fr = ",", ru = "," },
  game = { ENG = "en", TUR = "tr", DEU = "de", GER = "de", POL = "pl", CZE = "cs", CES = "cs", HUN = "hu", FRA = "fr", FRE = "fr", RUS = "ru" },
  t = {
    tr = { ["Bus"] = "Otobüs", ["%s (entered: %.0f)"] = "%s (girilen: %.0f)", ["Driver no."] = "Şoför no", ["Drucker login screen (confirm with Enter)"] = "Drucker giriş ekranı (Enter ile onayla)", ["Almex in this order: Pers.-Nr → PIN → Dienst"] = "Almex sırasıyla Pers.-Nr → PIN → Dienst", ["Driver ID: 9999   (no PIN)"] = "Driver ID: 9999   (PIN istemez)", ["Just type 9999 and confirm"] = "Sadece 9999 girip onaylayın", ["IVU login screen: ID, then PIN"] = "IVU giriş ekranı: ID ardından PIN", ["PIN: 1234   (no driver number)"] = "PIN: 1234   (Şoför No yok)", ["Enter a 4 digit PIN"] = "4 haneli PIN girin", ["Free PIN: any 4 digits"] = "Serbest PIN: Herhangi 4 rakam", ["For example 1234 or 0000"] = "Örn. 1234 veya 0000 kabul edilir", ["Only in the Almex variant (Farego has no login)"] = "Almex varyantında aktif (Farego'da giriş yok)", ["No login needed"] = "Giriş gerekmiyor", ["3000P variant"] = "3000P varyantı", ["Free login (any number / OK)"] = "Serbest giriş (herhangi sayı / OK)", ["No fixed PIN, just press OK"] = "Sabit PIN yok; doğrudan OK ile açılır", ["Click the driver card (about 4 s, no PIN)"] = "Sürücü kartına tıkla (~4 sn, PIN yok)", ["Opens by itself after the card is read"] = "Kart okunduktan sonra otomatik açılır", ["%s (auto detected)"] = "%s (Oto-Tespit)", ["Click the driver card (no PIN)"] = "Sürücü kartına tıkla (PIN yok)", ["Driver no. + PIN needed (Drucker)"] = "Şoför No + PIN gerekli (Drucker)", ["Almex Pers.-Nr + PIN needed"] = "Almex Pers.-Nr + PIN gerekli", ["Atron/IVU driver ID + PIN needed"] = "Atron/IVU Driver ID + PIN gerekli", ["Ticket device"] = "Bilet Cihazı", ["Driver no. + PIN login needed"] = "Şoför No + PIN girişi gerekiyor", ["4 digit IBIS PIN needed"] = "4 haneli IBIS PIN gerekli", ["Standard IBIS"] = "Standart IBIS", ["Logged in"] = "Giriş yapıldı", ["SEARCHING..."] = "ARANIYOR...", ["NO TRIP"] = "SEFER YOK", ["EXACT MATCH"] = "TAM EŞLEŞME", ["CLOSE MATCH"] = "YAKIN EŞLEŞME", ["DESTINATION ONLY"] = "SADECE ZİEL", ["NOT IN HOF"] = "HOF EŞLEŞMEDİ", ["[I] Close (pinned)"] = "[I] Kapat (Sabit)", ["[I] Pin · hides when moving"] = "[I] Sabitle · Hareketle gizlenir", ["Waiting for HOF"] = "HOF Bekleniyor", ["NEW TRIP"] = "YENİ SEFER", ["MANUAL"] = "MANUEL", ["READY"] = "HAZIR", ["Device (%s): %s"] = "Cihaz (%s): %s", ["No active trip"] = "Aktif sefer yok", ["Waiting for a trip"] = "Sefer bekleniyor", ["Line %s"] = "Hat %s", ["Trip"] = "Sefer", ["%s · searching the route..."] = "%s · Rota aranıyor...", ["LINE: %s"] = "HAT: %s", ["ROUTE: %s"] = "ROTA: %s", ["DEST: %s"] = "ZİEL: %s", ["Other: %s"] = "Alt: %s", ["IBIS trip briefing on / off"] = "IBIS sefer brifingini aç / kapat" },
    de = { ["%s (entered: %.0f)"] = "%s (Eingabe: %.0f)", ["Driver no."] = "Fahrer-Nr.", ["Drucker login screen (confirm with Enter)"] = "Drucker-Anmeldung (mit Enter bestätigen)", ["Almex in this order: Pers.-Nr → PIN → Dienst"] = "Almex der Reihe nach: Pers.-Nr → PIN → Dienst", ["Driver ID: 9999   (no PIN)"] = "Driver ID: 9999   (ohne PIN)", ["Just type 9999 and confirm"] = "Nur 9999 eingeben und bestätigen", ["IVU login screen: ID, then PIN"] = "IVU-Anmeldung: ID, dann PIN", ["PIN: 1234   (no driver number)"] = "PIN: 1234   (ohne Fahrernummer)", ["Enter a 4 digit PIN"] = "4-stellige PIN eingeben", ["Free PIN: any 4 digits"] = "Freie PIN: beliebige 4 Ziffern", ["For example 1234 or 0000"] = "Zum Beispiel 1234 oder 0000", ["Only in the Almex variant (Farego has no login)"] = "Nur Almex-Variante (Farego ohne Anmeldung)", ["No login needed"] = "Keine Anmeldung nötig", ["3000P variant"] = "Variante 3000P", ["Free login (any number / OK)"] = "Freie Anmeldung (beliebige Zahl / OK)", ["No fixed PIN, just press OK"] = "Keine feste PIN, einfach OK drücken", ["Click the driver card (about 4 s, no PIN)"] = "Fahrerkarte anklicken (ca. 4 s, ohne PIN)", ["Opens by itself after the card is read"] = "Öffnet nach dem Lesen von selbst", ["%s (auto detected)"] = "%s (automatisch erkannt)", ["Click the driver card (no PIN)"] = "Fahrerkarte anklicken (ohne PIN)", ["Driver no. + PIN needed (Drucker)"] = "Fahrer-Nr. + PIN nötig (Drucker)", ["Almex Pers.-Nr + PIN needed"] = "Almex Pers.-Nr + PIN nötig", ["Atron/IVU driver ID + PIN needed"] = "Atron/IVU Fahrer-ID + PIN nötig", ["Ticket device"] = "Ticketgerät", ["Driver no. + PIN login needed"] = "Anmeldung mit Fahrer-Nr. + PIN nötig", ["4 digit IBIS PIN needed"] = "4-stellige IBIS-PIN nötig", ["Standard IBIS"] = "Standard-IBIS", ["Logged in"] = "Angemeldet", ["SEARCHING..."] = "SUCHE...", ["NO TRIP"] = "KEINE FAHRT", ["EXACT MATCH"] = "GENAUER TREFFER", ["CLOSE MATCH"] = "ÄHNLICH", ["DESTINATION ONLY"] = "NUR ZIEL", ["NOT IN HOF"] = "NICHT IM HOF", ["[I] Close (pinned)"] = "[I] Schließen (fest)", ["[I] Pin · hides when moving"] = "[I] Anheften · verschwindet beim Fahren", ["Waiting for HOF"] = "Warte auf HOF", ["NEW TRIP"] = "NEUE FAHRT", ["MANUAL"] = "MANUELL", ["READY"] = "BEREIT", ["Device (%s): %s"] = "Gerät (%s): %s", ["No active trip"] = "Keine aktive Fahrt", ["Waiting for a trip"] = "Warte auf Fahrt", ["Line %s"] = "Linie %s", ["Trip"] = "Fahrt", ["%s · searching the route..."] = "%s · Route wird gesucht...", ["LINE: %s"] = "LINIE: %s", ["DEST: %s"] = "ZIEL: %s", ["Other: %s"] = "Alternativ: %s", ["IBIS trip briefing on / off"] = "IBIS-Fahrtinfo ein / aus" },
    pl = { ["Bus"] = "Autobus", ["%s (entered: %.0f)"] = "%s (wpisano: %.0f)", ["Driver no."] = "Nr kierowcy", ["Drucker login screen (confirm with Enter)"] = "Ekran logowania Drucker (potwierdź Enter)", ["Almex in this order: Pers.-Nr → PIN → Dienst"] = "Almex kolejno: Pers.-Nr → PIN → Dienst", ["Driver ID: 9999   (no PIN)"] = "Driver ID: 9999   (bez PIN)", ["Just type 9999 and confirm"] = "Wpisz 9999 i potwierdź", ["IVU login screen: ID, then PIN"] = "Ekran IVU: ID, potem PIN", ["PIN: 1234   (no driver number)"] = "PIN: 1234   (bez nr kierowcy)", ["Enter a 4 digit PIN"] = "Wpisz 4-cyfrowy PIN", ["Free PIN: any 4 digits"] = "Dowolny PIN: 4 cyfry", ["For example 1234 or 0000"] = "Na przykład 1234 lub 0000", ["Only in the Almex variant (Farego has no login)"] = "Tylko wariant Almex (Farego bez logowania)", ["No login needed"] = "Logowanie niepotrzebne", ["3000P variant"] = "Wariant 3000P", ["Free login (any number / OK)"] = "Dowolne logowanie (liczba / OK)", ["No fixed PIN, just press OK"] = "Brak stałego PIN, naciśnij OK", ["Click the driver card (about 4 s, no PIN)"] = "Kliknij kartę kierowcy (ok. 4 s, bez PIN)", ["Opens by itself after the card is read"] = "Otwiera się po odczycie karty", ["%s (auto detected)"] = "%s (wykryto)", ["Click the driver card (no PIN)"] = "Kliknij kartę kierowcy (bez PIN)", ["Driver no. + PIN needed (Drucker)"] = "Wymagany nr kierowcy + PIN (Drucker)", ["Almex Pers.-Nr + PIN needed"] = "Wymagany Almex Pers.-Nr + PIN", ["Atron/IVU driver ID + PIN needed"] = "Wymagane Atron/IVU ID + PIN", ["Ticket device"] = "Kasa biletowa", ["Driver no. + PIN login needed"] = "Zaloguj się: nr kierowcy + PIN", ["4 digit IBIS PIN needed"] = "Wymagany 4-cyfrowy PIN IBIS", ["Standard IBIS"] = "Standardowy IBIS", ["Logged in"] = "Zalogowano", ["SEARCHING..."] = "SZUKANIE...", ["NO TRIP"] = "BRAK KURSU", ["EXACT MATCH"] = "DOKŁADNE", ["CLOSE MATCH"] = "PODOBNE", ["DESTINATION ONLY"] = "TYLKO CEL", ["NOT IN HOF"] = "BRAK W HOF", ["[I] Close (pinned)"] = "[I] Zamknij (przypięte)", ["[I] Pin · hides when moving"] = "[I] Przypnij · znika podczas jazdy", ["Waiting for HOF"] = "Oczekiwanie na HOF", ["NEW TRIP"] = "NOWY KURS", ["MANUAL"] = "RĘCZNIE", ["READY"] = "GOTÓW", ["Device (%s): %s"] = "Urządzenie (%s): %s", ["No active trip"] = "Brak aktywnego kursu", ["Waiting for a trip"] = "Oczekiwanie na kurs", ["Line %s"] = "Linia %s", ["Trip"] = "Kurs", ["%s · searching the route..."] = "%s · szukanie trasy...", ["LINE: %s"] = "LINIA: %s", ["ROUTE: %s"] = "TRASA: %s", ["DEST: %s"] = "CEL: %s", ["Other: %s"] = "Inna: %s", ["IBIS trip briefing on / off"] = "Informacja IBIS wł. / wył." },
    cs = { ["Bus"] = "Autobus", ["%s (entered: %.0f)"] = "%s (zadáno: %.0f)", ["Driver no."] = "Č. řidiče", ["Drucker login screen (confirm with Enter)"] = "Přihlášení Drucker (potvrďte Enter)", ["Almex in this order: Pers.-Nr → PIN → Dienst"] = "Almex postupně: Pers.-Nr → PIN → Dienst", ["Driver ID: 9999   (no PIN)"] = "Driver ID: 9999   (bez PIN)", ["Just type 9999 and confirm"] = "Zadejte 9999 a potvrďte", ["IVU login screen: ID, then PIN"] = "Přihlášení IVU: ID, pak PIN", ["PIN: 1234   (no driver number)"] = "PIN: 1234   (bez čísla řidiče)", ["Enter a 4 digit PIN"] = "Zadejte čtyřmístný PIN", ["Free PIN: any 4 digits"] = "Volný PIN: libovolné 4 číslice", ["For example 1234 or 0000"] = "Například 1234 nebo 0000", ["Only in the Almex variant (Farego has no login)"] = "Jen varianta Almex (Farego bez přihlášení)", ["No login needed"] = "Přihlášení není třeba", ["3000P variant"] = "Varianta 3000P", ["Free login (any number / OK)"] = "Volné přihlášení (číslo / OK)", ["No fixed PIN, just press OK"] = "Žádný pevný PIN, stačí OK", ["Click the driver card (about 4 s, no PIN)"] = "Klikněte na kartu řidiče (asi 4 s, bez PIN)", ["Opens by itself after the card is read"] = "Po načtení karty se otevře samo", ["%s (auto detected)"] = "%s (rozpoznáno)", ["Click the driver card (no PIN)"] = "Klikněte na kartu řidiče (bez PIN)", ["Driver no. + PIN needed (Drucker)"] = "Nutné č. řidiče + PIN (Drucker)", ["Almex Pers.-Nr + PIN needed"] = "Nutné Almex Pers.-Nr + PIN", ["Atron/IVU driver ID + PIN needed"] = "Nutné Atron/IVU ID + PIN", ["Ticket device"] = "Odbavovací zařízení", ["Driver no. + PIN login needed"] = "Přihlaste se: č. řidiče + PIN", ["4 digit IBIS PIN needed"] = "Nutný čtyřmístný PIN IBIS", ["Standard IBIS"] = "Standardní IBIS", ["Logged in"] = "Přihlášeno", ["SEARCHING..."] = "HLEDÁM...", ["NO TRIP"] = "BEZ JÍZDY", ["EXACT MATCH"] = "PŘESNÁ SHODA", ["CLOSE MATCH"] = "BLÍZKÁ SHODA", ["DESTINATION ONLY"] = "JEN CÍL", ["NOT IN HOF"] = "NENÍ V HOF", ["[I] Close (pinned)"] = "[I] Zavřít (připnuto)", ["[I] Pin · hides when moving"] = "[I] Připnout · za jízdy zmizí", ["Waiting for HOF"] = "Čeká se na HOF", ["NEW TRIP"] = "NOVÁ JÍZDA", ["MANUAL"] = "RUČNĚ", ["READY"] = "PŘIPR.", ["Device (%s): %s"] = "Zařízení (%s): %s", ["No active trip"] = "Žádná aktivní jízda", ["Waiting for a trip"] = "Čeká se na jízdu", ["Line %s"] = "Linka %s", ["Trip"] = "Jízda", ["%s · searching the route..."] = "%s · hledá se trasa...", ["LINE: %s"] = "LINKA: %s", ["ROUTE: %s"] = "TRASA: %s", ["DEST: %s"] = "CÍL: %s", ["Other: %s"] = "Jiná: %s", ["IBIS trip briefing on / off"] = "Informace IBIS zap. / vyp." },
    hu = { ["Bus"] = "Busz", ["%s (entered: %.0f)"] = "%s (beírva: %.0f)", ["Driver no."] = "Vezetőszám", ["Drucker login screen (confirm with Enter)"] = "Drucker bejelentkezés (Enterrel nyugtázd)", ["Almex in this order: Pers.-Nr → PIN → Dienst"] = "Almex sorrendben: Pers.-Nr → PIN → Dienst", ["Driver ID: 9999   (no PIN)"] = "Driver ID: 9999   (PIN nélkül)", ["Just type 9999 and confirm"] = "Írd be: 9999, majd nyugtázd", ["IVU login screen: ID, then PIN"] = "IVU bejelentkezés: ID, majd PIN", ["PIN: 1234   (no driver number)"] = "PIN: 1234   (nincs vezetőszám)", ["Enter a 4 digit PIN"] = "Adj meg 4 jegyű PIN-t", ["Free PIN: any 4 digits"] = "Szabad PIN: bármely 4 számjegy", ["For example 1234 or 0000"] = "Például 1234 vagy 0000", ["Only in the Almex variant (Farego has no login)"] = "Csak Almex változat (Faregónál nincs belépés)", ["No login needed"] = "Nem kell bejelentkezni", ["3000P variant"] = "3000P változat", ["Free login (any number / OK)"] = "Szabad belépés (szám / OK)", ["No fixed PIN, just press OK"] = "Nincs fix PIN, nyomj OK-t", ["Click the driver card (about 4 s, no PIN)"] = "Kattints a vezetőkártyára (kb. 4 mp, PIN nélkül)", ["Opens by itself after the card is read"] = "A kártya olvasása után magától nyílik", ["%s (auto detected)"] = "%s (felismerve)", ["Click the driver card (no PIN)"] = "Kattints a vezetőkártyára (PIN nélkül)", ["Driver no. + PIN needed (Drucker)"] = "Vezetőszám + PIN kell (Drucker)", ["Almex Pers.-Nr + PIN needed"] = "Almex Pers.-Nr + PIN kell", ["Atron/IVU driver ID + PIN needed"] = "Atron/IVU azonosító + PIN kell", ["Ticket device"] = "Jegykiadó", ["Driver no. + PIN login needed"] = "Belépés: vezetőszám + PIN", ["4 digit IBIS PIN needed"] = "4 jegyű IBIS PIN kell", ["Standard IBIS"] = "Normál IBIS", ["Logged in"] = "Bejelentkezve", ["SEARCHING..."] = "KERESÉS...", ["NO TRIP"] = "NINCS JÁRAT", ["EXACT MATCH"] = "PONTOS TALÁLAT", ["CLOSE MATCH"] = "KÖZELI TALÁLAT", ["DESTINATION ONLY"] = "CSAK CÉL", ["NOT IN HOF"] = "NINCS A HOF-BAN", ["[I] Close (pinned)"] = "[I] Bezár (rögzítve)", ["[I] Pin · hides when moving"] = "[I] Rögzít · menet közben eltűnik", ["Waiting for HOF"] = "Várakozás a HOF-ra", ["NEW TRIP"] = "ÚJ JÁRAT", ["MANUAL"] = "KÉZI", ["READY"] = "KÉSZ", ["Device (%s): %s"] = "Eszköz (%s): %s", ["No active trip"] = "Nincs aktív járat", ["Waiting for a trip"] = "Várakozás járatra", ["Line %s"] = "%s vonal", ["Trip"] = "Járat", ["%s · searching the route..."] = "%s · útvonal keresése...", ["LINE: %s"] = "VONAL: %s", ["ROUTE: %s"] = "ÚTVONAL: %s", ["DEST: %s"] = "CÉL: %s", ["Other: %s"] = "Másik: %s", ["IBIS trip briefing on / off"] = "IBIS járatinfó be / ki" },
    fr = { ["%s (entered: %.0f)"] = "%s (saisi : %.0f)", ["Driver no."] = "N° conducteur", ["Drucker login screen (confirm with Enter)"] = "Écran Drucker (valider avec Entrée)", ["Almex in this order: Pers.-Nr → PIN → Dienst"] = "Almex dans l'ordre : Pers.-Nr → PIN → Dienst", ["Driver ID: 9999   (no PIN)"] = "Driver ID: 9999   (sans PIN)", ["Just type 9999 and confirm"] = "Saisir 9999 et valider", ["IVU login screen: ID, then PIN"] = "Écran IVU : ID puis PIN", ["PIN: 1234   (no driver number)"] = "PIN: 1234   (sans n° conducteur)", ["Enter a 4 digit PIN"] = "Saisir un PIN à 4 chiffres", ["Free PIN: any 4 digits"] = "PIN libre : 4 chiffres au choix", ["For example 1234 or 0000"] = "Par exemple 1234 ou 0000", ["Only in the Almex variant (Farego has no login)"] = "Variante Almex seulement (Farego sans login)", ["No login needed"] = "Pas de connexion requise", ["3000P variant"] = "Variante 3000P", ["Free login (any number / OK)"] = "Connexion libre (nombre / OK)", ["No fixed PIN, just press OK"] = "Pas de PIN fixe, appuyer sur OK", ["Click the driver card (about 4 s, no PIN)"] = "Cliquer sur la carte (env. 4 s, sans PIN)", ["Opens by itself after the card is read"] = "S'ouvre après lecture de la carte", ["%s (auto detected)"] = "%s (détecté)", ["Click the driver card (no PIN)"] = "Cliquer sur la carte (sans PIN)", ["Driver no. + PIN needed (Drucker)"] = "N° conducteur + PIN requis (Drucker)", ["Almex Pers.-Nr + PIN needed"] = "Almex Pers.-Nr + PIN requis", ["Atron/IVU driver ID + PIN needed"] = "Atron/IVU ID + PIN requis", ["Ticket device"] = "Billettique", ["Driver no. + PIN login needed"] = "Connexion : n° conducteur + PIN", ["4 digit IBIS PIN needed"] = "PIN IBIS à 4 chiffres requis", ["Standard IBIS"] = "IBIS standard", ["Logged in"] = "Connecté", ["SEARCHING..."] = "RECHERCHE...", ["NO TRIP"] = "PAS DE COURSE", ["EXACT MATCH"] = "EXACT", ["CLOSE MATCH"] = "PROCHE", ["DESTINATION ONLY"] = "DESTINATION SEULE", ["NOT IN HOF"] = "ABSENT DU HOF", ["[I] Close (pinned)"] = "[I] Fermer (épinglé)", ["[I] Pin · hides when moving"] = "[I] Épingler · masqué en roulant", ["Waiting for HOF"] = "En attente du HOF", ["NEW TRIP"] = "NOUVELLE COURSE", ["MANUAL"] = "MANUEL", ["READY"] = "PRÊT", ["Device (%s): %s"] = "Appareil (%s) : %s", ["No active trip"] = "Aucune course active", ["Waiting for a trip"] = "En attente d'une course", ["Line %s"] = "Ligne %s", ["Trip"] = "Course", ["%s · searching the route..."] = "%s · recherche du parcours...", ["LINE: %s"] = "LIGNE : %s", ["ROUTE: %s"] = "PARCOURS : %s", ["DEST: %s"] = "DEST. : %s", ["Other: %s"] = "Autre : %s", ["IBIS trip briefing on / off"] = "Infos course IBIS marche / arrêt" },
    ru = { ["Bus"] = "Автобус", ["%s (entered: %.0f)"] = "%s (введено: %.0f)", ["Driver no."] = "№ водителя", ["Drucker login screen (confirm with Enter)"] = "Вход Drucker (подтвердить Enter)", ["Almex in this order: Pers.-Nr → PIN → Dienst"] = "Almex по порядку: Pers.-Nr → PIN → Dienst", ["Driver ID: 9999   (no PIN)"] = "Driver ID: 9999   (без PIN)", ["Just type 9999 and confirm"] = "Введите 9999 и подтвердите", ["IVU login screen: ID, then PIN"] = "Вход IVU: ID, затем PIN", ["PIN: 1234   (no driver number)"] = "PIN: 1234   (без № водителя)", ["Enter a 4 digit PIN"] = "Введите PIN из 4 цифр", ["Free PIN: any 4 digits"] = "Свободный PIN: любые 4 цифры", ["For example 1234 or 0000"] = "Например 1234 или 0000", ["Only in the Almex variant (Farego has no login)"] = "Только вариант Almex (в Farego входа нет)", ["No login needed"] = "Вход не требуется", ["3000P variant"] = "Вариант 3000P", ["Free login (any number / OK)"] = "Свободный вход (число / OK)", ["No fixed PIN, just press OK"] = "Постоянного PIN нет, нажмите OK", ["Click the driver card (about 4 s, no PIN)"] = "Нажмите на карту водителя (ок. 4 с, без PIN)", ["Opens by itself after the card is read"] = "Откроется сам после чтения карты", ["%s (auto detected)"] = "%s (определено)", ["Click the driver card (no PIN)"] = "Нажмите на карту водителя (без PIN)", ["Driver no. + PIN needed (Drucker)"] = "Нужен № водителя + PIN (Drucker)", ["Almex Pers.-Nr + PIN needed"] = "Нужен Almex Pers.-Nr + PIN", ["Atron/IVU driver ID + PIN needed"] = "Нужен Atron/IVU ID + PIN", ["Ticket device"] = "Билетный аппарат", ["Driver no. + PIN login needed"] = "Вход: № водителя + PIN", ["4 digit IBIS PIN needed"] = "Нужен PIN IBIS из 4 цифр", ["Standard IBIS"] = "Обычный IBIS", ["Logged in"] = "Вход выполнен", ["SEARCHING..."] = "ПОИСК...", ["NO TRIP"] = "НЕТ РЕЙСА", ["EXACT MATCH"] = "ТОЧНО", ["CLOSE MATCH"] = "ПОХОЖЕ", ["DESTINATION ONLY"] = "ТОЛЬКО ЦЕЛЬ", ["NOT IN HOF"] = "НЕТ В HOF", ["[I] Close (pinned)"] = "[I] Закрыть (закреплено)", ["[I] Pin · hides when moving"] = "[I] Закрепить · скрывается в пути", ["Waiting for HOF"] = "Ожидание HOF", ["NEW TRIP"] = "НОВЫЙ РЕЙС", ["MANUAL"] = "ВРУЧНУЮ", ["READY"] = "ГОТОВ", ["Device (%s): %s"] = "Прибор (%s): %s", ["No active trip"] = "Нет активного рейса", ["Waiting for a trip"] = "Ожидание рейса", ["Line %s"] = "Линия %s", ["Trip"] = "Рейс", ["%s · searching the route..."] = "%s · поиск маршрута...", ["LINE: %s"] = "ЛИНИЯ: %s", ["ROUTE: %s"] = "МАРШРУТ: %s", ["DEST: %s"] = "ЦЕЛЬ: %s", ["Other: %s"] = "Другой: %s", ["IBIS trip briefing on / off"] = "Инфо IBIS вкл. / выкл." },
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

-- ---- config ----
local CFG = {
  PANEL_ID           = "aegis_ibis",
  TOGGLE_KEY         = "KeyI",
  ANCHOR             = "top_left",
  POS_X              = 14,
  POS_Y              = 54,     -- right under the bbs bar, top left
  WIDTH              = 340,

  DT_TICK            = 0.05,   -- 20 Hz light timer, also moves the HOF job
  DT_SPEED           = 0.20,   -- 5 Hz auto hide by speed
  DT_DUTY            = 1.00,   -- 1 Hz check for a new trip
  AUTO_HIDE_KMH      = 5.0,    -- moving above this
  AUTO_HIDE_SEC      = 2.5,    -- hide after this long above the limit

  -- work per tick, keeps every step under 2 ms
  CHUNK_TERMINI      = 120,
  CHUNK_STOPS_MAP    = 150,
  CHUNK_LISTS        = 150,
  CHUNK_TRIPS_INDEX  = 80,
  CHUNK_PREFILTER    = 50,
  CHUNK_DEEP_SCORE   = 6,
  MAX_DEEP_CANDS     = 24,
  MAX_NORM_CACHE     = 4096,

  SCORE_EXACT        = 105.0,  -- exact match score
  SCORE_NEAR         = 58.0,   -- near match score
  ALT_MARGIN         = 8.0,    -- show the 2nd candidate if it is at most this much worse

  -- colors
  COL_BG             = "#181B1ED8",
  COL_DIV            = "#FFFFFF1A",
  COL_TEXT           = "#F8FAFC",
  COL_SUB            = "#94A3B8",
  COL_MUTED          = "#E2E8F0",
  COL_GREEN          = "#22C55E",
  COL_GREEN_HI       = "#4ADE80",
  COL_CYAN           = "#2B8EA6",
  COL_BLUE           = "#0284C7",
  COL_AMBER          = "#F59E0B",
  COL_WARN           = "#D6851E",
  COL_RED            = "#DC2626",
  COL_IDLE           = "#2D333B",
  COL_SLATE          = "#64748B",
}

-- ---- live state and the step by step job ----
local ST = {
  has_ui         = true,
  err_count      = 0,
  ui_err_logged  = false,

  in_bus         = false,
  bus_file       = nil,
  bus_label      = nil,

  -- visibility: hidden | auto_spawn | auto_trip | manual
  hl             = 0.0,     -- life left of the last aegis_cockpit message, the card comes back when it runs out
  hide           = false,   -- cockpit is on screen: dont draw the card, data goes on
  drawn          = false,
  vis_mode       = "hidden",
  moving_sec     = 0.0,
  speed_acc      = 0.0,
  duty_acc       = 0.0,
  last_ui_sig    = nil,

  -- caches, the same HOF is never indexed twice
  login_info     = nil,
  hof_path       = nil,
  hof_cache      = nil,
  hof_dirty      = true,

  -- current trip and match
  duty_sig       = nil,
  duty_active    = false,
  duty_meta      = nil,
  match_res      = nil,
  searching      = false,

  -- running job, nil = idle
  job            = nil,
}

-- normalized names cache, a stop name is processed once
local NORM_CACHE = {}
local NORM_CACHE_N = 0

-- empty the cache
local function clear_norm_cache()
  NORM_CACHE = {}
  NORM_CACHE_N = 0
end

-- ---- helpers and name normalizing ----
local function finite(v)
  if type(v) ~= "number" or v ~= v or v == math_huge or v == -math_huge then
    return nil
  end
  return v
end

-- log an error, max 10
local function log_err(msg)
  if ST.err_count >= 10 then return end
  ST.err_count = ST.err_count + 1
  if omsi and type(omsi.warn) == "function" then
    pcall(omsi.warn, "[aegis_ibis] " .. tostring(msg))
  end
end

-- check permissions
local function check_permissions()
  if not omsi or type(omsi.plugin) ~= "table" or type(omsi.plugin.permissions) ~= "function" then
    return
  end
  local ok, list = pcall(omsi.plugin.permissions)
  if not ok or type(list) ~= "table" then return end
  local granted = {}
  for i = 1, #list do granted[list[i]] = true end
  ST.has_ui = (granted.ui == true)
end

-- are we in a bus
local function has_vehicle()
  if not omsi or type(omsi.has_vehicle) ~= "function" then return false end
  local ok, v = pcall(omsi.has_vehicle)
  return ok and v == true
end

-- strip spaces
local function trim(s)
  if type(s) ~= "string" then return "" end
  return (str_gsub(str_gsub(s, "^%s+", ""), "%s+$", ""))
end

-- cut text to max chars without breaking utf8
local function utf8_truncate(str, max_chars)
  if type(str) ~= "string" then return "" end
  local s = str_gsub(trim(str), "%s+", " ")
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

-- 1) utf-8 letters with accents -> plain letters
local NORM_UTF8 = {
  { "Ä", "ae" }, { "ä", "ae" }, { "Ö", "oe" }, { "ö", "oe" },
  { "Ü", "ue" }, { "ü", "ue" }, { "ß", "ss" },
  { "Ş", "s" },  { "ş", "s" },  { "Ğ", "g" },  { "ğ", "g" },
  { "Ç", "c" },  { "ç", "c" },  { "İ", "i" },  { "ı", "i" },
  { "É", "e" },  { "é", "e" },  { "È", "e" },  { "è", "e" }, { "Ê", "e" }, { "ê", "e" },
  { "Á", "a" },  { "á", "a" },  { "À", "a" },  { "à", "a" }, { "Â", "a" }, { "â", "a" },
  { "Ó", "o" },  { "ó", "o" },  { "Ò", "o" },  { "ò", "o" },
  { "Ú", "u" },  { "ú", "u" },  { "Ù", "u" },  { "ù", "u" },
  { "Ł", "l" },  { "ł", "l" },  { "Ń", "n" },  { "ń", "n" },
  { "Ś", "s" },  { "ś", "s" },  { "Ć", "c" },  { "ć", "c" },
  { "Ź", "z" },  { "ź", "z" },  { "Ż", "z" },  { "ż", "z" },
  { "Ę", "e" },  { "ę", "e" },  { "Ą", "a" },  { "ą", "a" },
  { "Č", "c" },  { "č", "c" },  { "Ř", "r" },  { "ř", "r" },
  { "Š", "s" },  { "š", "s" },  { "Ž", "z" },  { "ž", "z" },
  { "Ě", "e" },  { "ě", "e" },  { "Ů", "u" },  { "ů", "u" },
  { "Ő", "oe" }, { "ő", "oe" }, { "Ű", "ue" }, { "ű", "ue" },
}

-- 2) leftover cp1252 single bytes
local NORM_CP1252 = {
  { "\196", "ae" }, { "\228", "ae" },
  { "\214", "oe" }, { "\246", "oe" },
  { "\220", "ue" }, { "\252", "ue" },
  { "\223", "ss" },
}

local EMPTY_NORM = { n = "", f = "", c = "", toks = {} }

-- normalized form of a name, cached
local function get_norm(s)
  if type(s) ~= "string" or s == "" then return EMPTY_NORM end
  local cached = NORM_CACHE[s]
  if cached ~= nil then return cached end

  local out = s
  -- plain ascii names skip the whole table
  if str_find(out, "[\128-\255]") then
    for i = 1, #NORM_UTF8 do
      local p = NORM_UTF8[i]
      if str_find(out, p[1], 1, true) then
        out = str_gsub(out, p[1], p[2])
      end
    end
    if str_find(out, "[\128-\255]") then
      for i = 1, #NORM_CP1252 do
        local p = NORM_CP1252[i]
        if str_find(out, p[1], 1, true) then
          out = str_gsub(out, p[1] .. "([^\128-\191])", p[2] .. "%1")
          out = str_gsub(out, p[1] .. "$", p[2])
        end
      end
    end
  end

  out = str_lower(out)
  if str_find(out, "s+u", 1, true) then out = str_gsub(out, "s%+u", "s u") end
  if str_find(out, "str.", 1, true) then out = str_gsub(out, "str%.", "strasse") end
  if str_find(out, "pl.", 1, true) then out = str_gsub(out, "pl%.", "platz") end
  out = str_gsub(out, "[^a-z0-9]+", " ")
  if str_find(out, "hbf", 1, true) then out = str_gsub(out, "%f[%a]hbf%f[%A]", "hauptbahnhof") end
  if str_find(out, "bf", 1, true) then out = str_gsub(out, "%f[%a]bf%f[%A]", "bahnhof") end
  if str_find(out, "str", 1, true) then out = str_gsub(out, "%f[%a]str%f[%A]", "strasse") end
  out = trim(str_gsub(out, "%s+", " "))

  local fold = out
  if str_find(fold, "ae", 1, true) then fold = str_gsub(fold, "ae", "a") end
  if str_find(fold, "oe", 1, true) then fold = str_gsub(fold, "oe", "o") end
  if str_find(fold, "ue", 1, true) then fold = str_gsub(fold, "ue", "u") end

  local compact = str_gsub(fold, " ", "")

  local toks = {}
  if fold ~= "" then
    for w in str_gmatch(fold, "[a-z0-9]+") do
      if #w >= 2 or str_match(w, "^%d+$") then
        toks[#toks + 1] = w
      end
    end
  end

  local rec = { n = out, f = fold, c = compact, toks = toks }
  if NORM_CACHE_N >= CFG.MAX_NORM_CACHE then
    clear_norm_cache()
  end
  NORM_CACHE[s] = rec
  NORM_CACHE_N = NORM_CACHE_N + 1
  return rec
end

-- name similarity 0..1 from cached records
local function name_sim_rec(ea, eb)
  if ea.n == "" or eb.n == "" then return 0.0 end
  if ea.n == eb.n then return 1.0 end
  if ea.f == eb.f then return 0.98 end
  local ac, bc = ea.c, eb.c
  if ac == bc then return 0.96 end

  local la, lb = #ac, #bc
  if la >= 4 and lb >= 4 then
    if str_find(ac, bc, 1, true) or str_find(bc, ac, 1, true) then
      local ratio = math_min(la, lb) / math_max(la, lb)
      return 0.72 + 0.22 * ratio
    end
  end

  local ta, tb = ea.toks, eb.toks
  local nta, ntb = #ta, #tb
  if nta == 0 or ntb == 0 then return 0.0 end

  local hit = 0.0
  for i = 1, nta do
    local wa = ta[i]
    local found_exact = false
    for j = 1, ntb do
      if wa == tb[j] then
        hit = hit + 1.0
        found_exact = true
        break
      end
    end
    if (not found_exact) and #wa >= 4 then
      for j = 1, ntb do
        local wb = tb[j]
        if #wb >= 4 and (str_find(wb, wa, 1, true) or str_find(wa, wb, 1, true)) then
          hit = hit + 0.75
          break
        end
      end
    end
  end
  if hit <= 0.0 then return 0.0 end
  return math_min(0.92, (2.0 * hit) / (nta + ntb))
end

-- same but from raw strings
local function name_similarity(a_raw, b_raw)
  if type(a_raw) ~= "string" or type(b_raw) ~= "string" or a_raw == "" or b_raw == "" then
    return 0.0
  end
  if a_raw == b_raw then return 1.0 end
  return name_sim_rec(get_norm(a_raw), get_norm(b_raw))
end

-- ---- part A: which login does this bus want ----
local function read_bus_vars_safe(names)
  local out = {}
  if not omsi then return out end
  if type(omsi.bus) == "table" and type(omsi.bus.get_vars) == "function" then
    local ok, tbl = pcall(omsi.bus.get_vars, names)
    if ok and type(tbl) == "table" then
      for k, v in pairs(tbl) do
        local fv = finite(v)
        if fv ~= nil then out[str_lower(k)] = fv end
      end
      return out
    end
  end
  return out
end

-- does the bus have one of these triggers
local function has_any_trigger(wanted_set)
  if not omsi or type(omsi.bus) ~= "table" or type(omsi.bus.triggers) ~= "function" then
    return false
  end
  local ok, tl = pcall(omsi.bus.triggers)
  if not ok or type(tl) ~= "table" then return false end
  for i = 1, #tl do
    local t = tl[i]
    if type(t) == "string" and wanted_set[str_lower(t)] then
      return true
    end
  end
  return false
end

-- folder and nice name from the bus path
local function extract_bus_folder_and_name(fpath)
  if type(fpath) ~= "string" or fpath == "" then
    return "", T("Bus")
  end
  local norm = str_gsub(fpath, "/", "\\")
  local low  = str_lower(norm)
  local folder = str_match(low, "vehicles\\([^\\]+)\\")
  if not folder then
    folder = str_match(low, "^([^\\]+)\\") or ""
  end
  local fname = str_match(norm, "([^\\]+)%.bus$") or str_match(norm, "([^\\]+)$") or norm
  return folder, fname
end

local SOBOL_AFR_TRIGS = { afr_ok = true, afr_escape = true, afr_kb_sel_1 = true }
local EVEND_TRIGS     = { evend_karte = true }

-- the number in the vehicle var is what was typed so far, not the right PIN, so label it like that
local function entered(text, v)
  return (v ~= nil and v > 0) and T("%s (entered: %.0f)", text, v) or text
end

-- find the login type of this bus
local function detect_ibis_login(fpath)
  local folder = extract_bus_folder_and_name(fpath)
  local low_path = str_lower(str_gsub(fpath or "", "/", "\\"))

  -- 1. known buses with a fixed rule
  if folder == "bhd_man_lionscity" or folder == "man_newlionscity" then
    return {
      needs_login = true, kind = "fixed", device = "Krauth / IVU",
      primary = T("Driver no.") .. ": 21052   |   PIN: 15067",
      note = T("Drucker login screen (confirm with Enter)"),
    }
  elseif folder == "hh_doppelgelenkbus" then
    return {
      needs_login = true, kind = "fixed", device = "Almex",
      primary = "Pers: 254341  |  PIN: 1506  |  Dienst: 61101",
      note = T("Almex in this order: Pers.-Nr → PIN → Dienst"),
    }
  elseif folder == "iveco crossway le 2" then
    return {
      needs_login = true, kind = "fixed", device = "Almex Optima",
      primary = T("Driver no.") .. ": 6924   |   PIN: 5173",
      note = "Anmeldung → Fahrernummer → PIN",
    }
  elseif folder == "mb_c2_en_bvg" then
    return {
      needs_login = true, kind = "fixed", device = "Atron AFR4",
      primary = T("Driver ID: 9999   (no PIN)"),
      note = T("Just type 9999 and confirm"),
    }
  elseif folder == "scania citywide gn14" then
    return {
      needs_login = true, kind = "fixed", device = "Almex / Atron",
      primary = "Driver ID: 9691   |   PIN: 1805",
      note = "ID → Enter → PIN → Enter",
    }
  elseif folder == "volvo_7700a_fl" then
    return {
      needs_login = true, kind = "fixed", device = "IVU Ticketbox",
      primary = "Driver ID: 2512   |   PIN: 2208",
      note = T("IVU login screen: ID, then PIN"),
    }
  elseif folder == "solaris urbino pl" then
    return {
      needs_login = true, kind = "fixed", device = "R&G SRG-3000P",
      primary = T("PIN: 1234   (no driver number)"),
      note = T("Enter a 4 digit PIN"),
    }
  elseif folder == "guleryuz_cobra_272gd_lf" then
    return {
      needs_login = true, kind = "free", device = "R&G Cobra",
      primary = T("Free PIN: any 4 digits"),
      note = T("For example 1234 or 0000"),
    }
  end

  -- 2. known buses with several variants, only a few vars are read
  if folder == "mb conecto nextgen volanbusz" then
    local pv = read_bus_vars_safe({ "almex_personalnummer", "almex_pin" })
    if pv["almex_personalnummer"] ~= nil or pv["almex_pin"] ~= nil then
      return {
        needs_login = true, kind = "fixed", device = "Almex (Volanbusz)",
        primary = "Pers: 254341  |  PIN: 1506  |  Dienst: 61101",
        note = T("Only in the Almex variant (Farego has no login)"),
      }
    end
    return { needs_login = false, kind = "none", device = "Farego", primary = T("No login needed"), note = nil }
  elseif folder == "n_man_nl_enhanced" then
    local pv = read_bus_vars_safe({ "IBIS_PIN" })
    if pv["ibis_pin"] ~= nil or str_find(low_path, "3000p", 1, true) then
      return {
        needs_login = true, kind = "fixed", device = "R&G SRG-3000P",
        primary = T("PIN: 1234   (no driver number)"),
        note = T("3000P variant"),
      }
    end
    return { needs_login = false, kind = "none", device = "Farego", primary = T("No login needed"), note = nil }
  elseif folder == "n_solaris_iii_gen_pack_sobol" then
    if has_any_trigger(SOBOL_AFR_TRIGS) then
      return {
        needs_login = true, kind = "free", device = "Atron AFR4",
        primary = T("Free login (any number / OK)"),
        note = T("No fixed PIN, just press OK"),
      }
    end
    return { needs_login = false, kind = "none", device = "Sobol IBIS", primary = T("No login needed"), note = nil }
  elseif folder == "neoman_overhaul_v3" then
    local pv = read_bus_vars_safe({ "EVEND_karte", "EVEND_anmelded" })
    if pv["evend_karte"] ~= nil or pv["evend_anmelded"] ~= nil or has_any_trigger(EVEND_TRIGS) then
      return {
        needs_login = true, kind = "card", device = "Init EVENDpc2",
        primary = T("Click the driver card (about 4 s, no PIN)"),
        note = T("Opens by itself after the card is read"),
      }
    end
    return { needs_login = false, kind = "none", device = "Sobol IBIS", primary = T("No login needed"), note = nil }
  end

  -- 3. unknown / new mods: quick probe of common var names
  local probe = read_bus_vars_safe({
    "Drucker_Fahrernummer", "Drucker_Fahrerpin",
    "almex_personalnummer", "almex_persnr", "almex_pin",
    "driver_id", "driver_pin", "atron_ideingabe", "atron_pineingabe",
    "Fahrernummer", "PIN", "IBIS_PIN", "EVEND_karte", "EVEND_anmelded",
    "Anmeldung_erfolgreich",
  })

  if probe["evend_karte"] ~= nil or probe["evend_anmelded"] ~= nil then
    return { needs_login = true, kind = "card", device = T("%s (auto detected)", "EVENDpc2"), primary = T("Click the driver card (no PIN)"), note = nil }
  elseif probe["drucker_fahrernummer"] ~= nil or probe["drucker_fahrerpin"] ~= nil then
    local id_v, pin_v = probe["drucker_fahrernummer"], probe["drucker_fahrerpin"]
    local txt = entered(T("Driver no. + PIN needed (Drucker)"), id_v or pin_v)
    return { needs_login = true, kind = "detected", device = T("%s (auto detected)", "Drucker"), primary = txt, note = nil }
  elseif probe["almex_personalnummer"] ~= nil or probe["almex_persnr"] ~= nil or probe["almex_pin"] ~= nil then
    local p_v, pin_v = probe["almex_personalnummer"] or probe["almex_persnr"], probe["almex_pin"]
    local txt = entered(T("Almex Pers.-Nr + PIN needed"), p_v or pin_v)
    return { needs_login = true, kind = "detected", device = T("%s (auto detected)", "Almex"), primary = txt, note = nil }
  elseif probe["driver_id"] ~= nil or probe["driver_pin"] ~= nil or probe["atron_ideingabe"] ~= nil then
    local id_v, pin_v = probe["driver_id"], probe["driver_pin"]
    local txt = entered(T("Atron/IVU driver ID + PIN needed"), id_v or pin_v)
    return { needs_login = true, kind = "detected", device = T("%s (auto detected)", "Atron/IVU"), primary = txt, note = nil }
  elseif probe["anmeldung_erfolgreich"] ~= nil or (probe["fahrernummer"] ~= nil and probe["pin"] ~= nil) then
    return { needs_login = true, kind = "detected", device = T("%s (auto detected)", T("Ticket device")), primary = T("Driver no. + PIN login needed"), note = nil }
  elseif probe["ibis_pin"] ~= nil then
    local pv = probe["ibis_pin"]
    local txt = entered(T("4 digit IBIS PIN needed"), pv)
    return { needs_login = true, kind = "detected", device = T("%s (auto detected)", "R&G IBIS"), primary = txt, note = nil }
  end

  return { needs_login = false, kind = "none", device = T("Standard IBIS"), primary = T("No login needed"), note = nil }
end

-- 1 Hz: drop the "PIN needed" text after login, bring it back after logout
local function refresh_login()
  local base = ST.login_base
  if base == nil or not base.needs_login then return end
  if base.kind == "detected" then
    base = detect_ibis_login(ST.bus_file)
    ST.login_base = base
  end
  local pv = read_bus_vars_safe({ "Anmeldung_erfolgreich", "EVEND_anmelded" })
  local done = (pv["anmeldung_erfolgreich"] or 0) >= 0.5 or (pv["evend_anmelded"] or 0) >= 0.5
  ST.login_info = done
    and { needs_login = false, kind = "none", device = base.device, primary = T("Logged in"), note = nil }
    or base
end

-- ---- part B: HOF index and 2 step route matching ----
local function extract_str_list(entry)
  if type(entry) ~= "table" then return {} end
  if type(entry.stops) == "table" then return entry.stops end
  if type(entry.busstops) == "table" then return entry.busstops end
  if type(entry.bus_stops) == "table" then return entry.bus_stops end
  if type(entry.strings) == "table" then return entry.strings end
  if type(entry.identifiers) == "table" then return entry.identifiers end
  if type(entry[1]) == "string" then return entry end
  return {}
end

-- stops of a route from the game, if the HOF gave none
local function query_route_stops_fallback(route_idx0)
  local stops = {}
  if not omsi or type(omsi.game) ~= "table" or type(omsi.game.query) ~= "function" then
    return stops
  end
  local ok_c, cnt = pcall(omsi.game.query, "GetBusstopCount", { route_idx0 })
  if not ok_c or type(cnt) ~= "number" or cnt <= 0 or cnt > 250 then
    return stops
  end
  for k = 0, math_floor(cnt) - 1 do
    local ok_s, ident = pcall(omsi.game.query, "GetRouteBusstopIdent", { route_idx0, k })
    if ok_s and type(ident) == "string" and ident ~= "" then
      stops[#stops + 1] = ident
    end
  end
  return stops
end

-- split "A - B" into start and end
local function split_desc_endpoints(desc)
  if type(desc) ~= "string" or desc == "" then return nil, nil end
  local a, b = str_match(desc, "^(.-)%s*>>%s*(.+)$")
  if not a then a, b = str_match(desc, "^(.-)%s*%->%s*(.+)$") end
  if not a then a, b = str_match(desc, "^(.-)%s+%-%s+(.+)$") end
  if not a then a, b = str_match(desc, "^(.-)%s*/%s*(.+)$") end
  if a and b then return trim(a), trim(b) end
  return nil, trim(desc)
end

-- score: line number
local function score_line_match(duty_line_info, trip)
  local dl_low = duty_line_info.low
  if dl_low == "" then return 0.0 end

  local dl_num_clean = duty_line_info.num_clean
  local dl_let       = duty_line_info.letters
  local lf_low       = trip.lf_low
  local ln_clean     = trip.ln_clean

  local desc_has_exact = false
  if trip.desc_low ~= "" and duty_line_info.pat ~= nil then
    desc_has_exact = (str_find(trip.desc_low, duty_line_info.pat) ~= nil)
  end

  if lf_low ~= "" then
    if lf_low == dl_low then return 48.0 end
    if dl_num_clean and trip.lf_num_clean and dl_num_clean == trip.lf_num_clean then
      if dl_let == trip.lf_let or desc_has_exact then return 46.0 end
      return 24.0
    end
  end

  if dl_num_clean and ln_clean then
    if dl_num_clean == ln_clean then
      if dl_low == dl_num_clean then return 45.0 end
      return desc_has_exact and 46.0 or 38.0
    end
    if desc_has_exact then return 42.0 end
    if dl_low ~= dl_num_clean and #dl_num_clean >= 1 and #ln_clean == #dl_num_clean + 1
       and str_sub(ln_clean, -#dl_num_clean) == dl_num_clean then
      return 18.0
    end
    return -35.0
  end

  return 0.0
end

-- score: start and end
local function score_endpoints(tr, orig_rec, term_rec, last_rec)
  -- end stop, max +35
  local term_sim = 0.0
  if tr.term_rec then
    local r = tr.term_rec
    if term_rec.n ~= "" then
      term_sim = math_max(term_sim, name_sim_rec(term_rec, get_norm(r.identifier)))
      if term_sim < 0.96 then term_sim = math_max(term_sim, name_sim_rec(term_rec, get_norm(r.display))) end
      if term_sim < 0.96 and r.terminus_stop then term_sim = math_max(term_sim, name_sim_rec(term_rec, get_norm(r.terminus_stop))) end
    end
    if term_sim < 0.96 and last_rec.n ~= "" then
      term_sim = math_max(term_sim, name_sim_rec(last_rec, get_norm(r.identifier)) * 0.95)
      if term_sim < 0.94 then term_sim = math_max(term_sim, name_sim_rec(last_rec, get_norm(r.display)) * 0.95) end
    end
  end
  if term_sim < 0.98 and #tr.stops > 0 then
    local h_last_rec = get_norm(tr.stops[#tr.stops])
    if term_rec.n ~= "" then term_sim = math_max(term_sim, name_sim_rec(term_rec, h_last_rec)) end
    if last_rec.n ~= "" then term_sim = math_max(term_sim, name_sim_rec(last_rec, h_last_rec)) end
  end
  if term_sim < 0.90 and tr.desc_dest and tr.desc_dest ~= "" then
    local dd_rec = get_norm(tr.desc_dest)
    if term_rec.n ~= "" then term_sim = math_max(term_sim, name_sim_rec(term_rec, dd_rec) * 0.92) end
    if last_rec.n ~= "" then term_sim = math_max(term_sim, name_sim_rec(last_rec, dd_rec) * 0.90) end
  end

  -- start stop, max +20
  local orig_sim = 0.0
  if orig_rec.n ~= "" then
    if #tr.stops > 0 then
      orig_sim = math_max(orig_sim, name_sim_rec(orig_rec, get_norm(tr.stops[1])))
    end
    if orig_sim < 0.92 and tr.desc_orig and tr.desc_orig ~= "" then
      orig_sim = math_max(orig_sim, name_sim_rec(orig_rec, get_norm(tr.desc_orig)) * 0.90)
    end
  end

  return (35.0 * term_sim) + (20.0 * orig_sim)
end

-- score: how many stops match in order
local function score_stop_sequence_fast(duty_stop_recs, hof_stops, stop_disp_map)
  local nd = #duty_stop_recs
  local nh = #hof_stops
  if nd == 0 or nh == 0 then return 0.0 end

  -- get the candidate stops from the cache once
  local h_recs = {}
  for j = 1, nh do
    h_recs[j] = get_norm(hof_stops[j])
  end

  local matched_weight = 0.0
  local matched_cnt    = 0
  local h_pos          = 1

  for i = 1, nd do
    local d_rec = duty_stop_recs[i]
    local best_sim = 0.0
    local best_j   = nil
    -- search forward, stop on an exact match
    for j = h_pos, nh do
      local sim = name_sim_rec(d_rec, h_recs[j])
      if sim < 0.90 and stop_disp_map then
        local disp = stop_disp_map[hof_stops[j]]
        if disp then
          local s2 = name_sim_rec(d_rec, get_norm(disp))
          if s2 > sim then sim = s2 end
        end
      end
      if sim >= 0.72 and sim > best_sim then
        best_sim = sim
        best_j   = j
        if sim >= 0.96 then break end
      end
    end
    if best_j ~= nil then
      matched_weight = matched_weight + best_sim
      matched_cnt    = matched_cnt + 1
      h_pos          = best_j + 1
      if h_pos > nh then break end
    end
  end

  if matched_cnt == 0 then return 0.0 end
  local coverage  = matched_weight / nd
  local precision = matched_weight / nh
  local len_diff  = math_abs(nd - nh)
  local len_bonus = (len_diff == 0) and 10.0 or ((len_diff <= 1) and 6.0 or ((len_diff <= 2) and 3.0 or 0.0))
  return (36.0 * coverage) + (14.0 * precision) + len_bonus
end

-- only the terminus matches: find its code
local function find_best_terminus_only(hof_cache, duty_terminus, last_stop)
  if omsi and type(omsi.hof) == "table" and type(omsi.hof.terminus) == "function" and duty_terminus and duty_terminus ~= "" then
    local ok, tm = pcall(omsi.hof.terminus, duty_terminus)
    if ok and type(tm) == "table" and tm.code ~= nil then
      local strs = type(tm.strings) == "table" and tm.strings or {}
      return tostring(tm.code), trim(strs[1] or tm.identifier or duty_terminus)
    end
  end
  if not hof_cache or #hof_cache.termini == 0 then return nil, nil end
  local term_rec = get_norm(duty_terminus or "")
  local last_rec = get_norm(last_stop or "")
  local best_rec, best_sim = nil, 0.0
  local lim = math_min(#hof_cache.termini, 250)
  for i = 1, lim do
    local t = hof_cache.termini[i]
    if not t.all_exit then
      local s = 0.0
      if term_rec.n ~= "" then
        s = math_max(s, name_sim_rec(term_rec, get_norm(t.identifier)))
        if s < 0.96 then s = math_max(s, name_sim_rec(term_rec, get_norm(t.display))) end
      end
      if s < 0.92 and last_rec.n ~= "" then
        s = math_max(s, name_sim_rec(last_rec, get_norm(t.identifier)) * 0.92)
      end
      if s > best_sim then
        best_sim = s
        best_rec = t
        if s >= 0.98 then break end
      end
    end
  end
  if best_rec and best_sim >= 0.45 then
    return best_rec.code_str, best_rec.display
  end
  return nil, nil
end

-- line label for the card
local function format_linie_label(trip, duty_line)
  local base = trip.linie_num ~= "" and trip.linie_num or trim(tostring(duty_line or ""))
  local lf   = trip.line_field or ""
  local dl   = trim(tostring(duty_line or ""))
  if lf ~= "" and str_lower(lf) ~= str_lower(base) then
    return str_fmt("%s (%s)", base, lf)
  elseif dl ~= "" and str_lower(dl) ~= str_lower(base) and str_match(dl, "%a") then
    return str_fmt("%s (%s)", base, dl)
  end
  return base
end

-- ---- read the active trip ----
local function read_active_duty()
  if not omsi or type(omsi.duty) ~= "table" or type(omsi.duty.active) ~= "function" then
    return false, nil, nil, {}
  end
  local ok_a, active = pcall(omsi.duty.active)
  if not ok_a or active ~= true then
    return false, nil, nil, {}
  end
  local ok_g, d = pcall(omsi.duty.get)
  if not ok_g or type(d) ~= "table" then
    return false, nil, nil, {}
  end

  local raw_stops = {}
  if type(omsi.duty.stops) == "function" then
    local ok_s, sl = pcall(omsi.duty.stops)
    if ok_s and type(sl) == "table" then raw_stops = sl end
  end

  local calling = {}
  for i = 1, #raw_stops do
    local s = raw_stops[i]
    if type(s) == "table" and type(s.name) == "string" and s.name ~= "" then
      if s.stops ~= false then calling[#calling + 1] = s.name end
    end
  end
  if #calling == 0 then
    for i = 1, #raw_stops do
      local s = raw_stops[i]
      if type(s) == "table" and type(s.name) == "string" and s.name ~= "" then
        calling[#calling + 1] = s.name
      end
    end
  end

  local line      = trim(tostring(d.line or ""))
  local tour      = (d.tour ~= nil and tostring(d.tour) ~= "") and tostring(d.tour) or nil
  local trip_num  = (d.trip ~= nil) and tostring(d.trip) or ""
  local trip_name = trim(tostring(d.trip_name or ""))
  local terminus  = trim(tostring(d.terminus or ""))
  local origin    = (#calling > 0) and calling[1] or ""
  if terminus == "" and #calling > 0 then terminus = calling[#calling] end

  local sig = tbl_concat({ line, tour or "", trip_num, trip_name, terminus }, "|")
  local meta = {
    line       = line,
    tour       = tour,
    trip       = trip_num,
    trip_name  = trip_name,
    origin     = origin,
    terminus   = terminus,
    stop_count = #calling,
  }
  return true, sig, meta, calling
end

-- ---- card drawing (info only, never takes focus) ----
local function hide_panel()
  ST.vis_mode    = "hidden"
  ST.moving_sec  = 0.0
  ST.last_ui_sig = nil
  ST.spec        = nil
  if ST.has_ui and omsi and type(omsi.ui) == "table" and type(omsi.ui.remove) == "function" then
    pcall(omsi.ui.remove, CFG.PANEL_ID)
  end
end

-- badge text and colors
local function match_badge_info(m)
  if ST.searching then
    return T("SEARCHING..."), CFG.COL_CYAN, "#F8FAFC", CFG.COL_CYAN
  end
  if not m then
    return T("NO TRIP"), CFG.COL_IDLE, "#CBD5E1", CFG.COL_SLATE
  end
  if m.quality == "EXACT" then
    return T("EXACT MATCH"), CFG.COL_GREEN, "#052E16", CFG.COL_GREEN
  elseif m.quality == "NEAR" then
    return T("CLOSE MATCH"), CFG.COL_AMBER, "#111827", CFG.COL_AMBER
  elseif m.quality == "ZIEL_ONLY" then
    return T("DESTINATION ONLY"), CFG.COL_BLUE, "#F8FAFC", CFG.COL_CYAN
  else
    return T("NOT IN HOF"), CFG.COL_IDLE, "#CBD5E1", CFG.COL_SLATE
  end
end

-- draw the card
local function render_panel(force)
  if ST.vis_mode == "hidden" or (not ST.has_ui) then return end
  if ST.hide and ST.hl > 0.0 then
    if ST.drawn then
      ST.drawn = false
      pcall(omsi.ui.remove, CFG.PANEL_ID)
    end
    ST.last_ui_sig = nil
    ST.spec = nil
    return
  end
  if not omsi or type(omsi.ui) ~= "table" or type(omsi.ui.set) ~= "function" then return end

  local login = ST.login_info or { needs_login = false, kind = "none", device = "IBIS", primary = T("No login needed") }
  local m     = ST.duty_active and ST.match_res or nil
  local q_txt, q_bg, q_fg, accent_col = match_badge_info(m)

  if (not m) and (not ST.searching) and login.needs_login then
    accent_col = (login.kind == "fixed") and CFG.COL_AMBER or CFG.COL_CYAN
  end

  local is_trip_priority = (ST.vis_mode == "auto_trip")
  local mode_hint = (ST.vis_mode == "manual") and T("[I] Close (pinned)") or T("[I] Pin · hides when moving")
  local hof_tag = (ST.hof_cache and ST.hof_cache.name ~= "") and utf8_truncate(ST.hof_cache.name, 22) or T("Waiting for HOF")

  local sig = tbl_concat({
    ST.vis_mode,
    ST.bus_label or "",
    login.device or "",
    login.primary or "",
    ST.searching and "1" or "0",
    q_txt,
    m and (m.linie .. "|" .. m.route .. "|" .. m.ziel .. "|" .. (m.umlauf or "") .. "|" .. (m.origin or "") .. "|" .. (m.dest or "") .. "|" .. (m.alt or "")) or "NO_DUTY",
    hof_tag,
  }, "#")
  if (not force) and (sig == ST.last_ui_sig) then
    return
  end
  ST.last_ui_sig = sig

  local children = {}
  local top_badge_txt = is_trip_priority and T("NEW TRIP") or (ST.vis_mode == "manual" and T("MANUAL") or T("READY"))
  local top_badge_col = is_trip_priority and CFG.COL_CYAN or (ST.vis_mode == "manual" and CFG.COL_BLUE or CFG.COL_IDLE)

  children[#children + 1] = {
    type = "row", align = "between", gap = 6,
    children = {
      { type = "text", text = "AEGIS IBIS", size = 12, weight = "bold", color = CFG.COL_TEXT },
      { type = "badge", text = top_badge_txt, color = top_badge_col, text_color = CFG.COL_TEXT, weight = "bold" },
    },
  }

  -- login part
  local function append_login_block(compact)
    local l_col = login.needs_login and (login.kind == "fixed" and CFG.COL_AMBER or CFG.COL_CYAN) or CFG.COL_GREEN_HI
    if compact then
      children[#children + 1] = {
        type = "text",
        text = T("Device (%s): %s", login.device or "IBIS", login.primary),
        size = 10, weight = "medium", color = login.needs_login and CFG.COL_MUTED or CFG.COL_SUB,
      }
      return
    end
    children[#children + 1] = {
      type = "row", align = "between", gap = 6,
      children = {
        { type = "text", text = utf8_truncate(ST.bus_label or T("Bus"), 24), size = 10, weight = "medium", color = CFG.COL_SUB },
        { type = "text", text = login.device or "IBIS", size = 10, weight = "bold", color = CFG.COL_MUTED },
      },
    }
    children[#children + 1] = {
      type = "text", text = login.primary, size = 12, weight = "bold", color = l_col,
    }
    if login.note and login.note ~= "" then
      children[#children + 1] = {
        type = "text", text = login.note, size = 10, weight = "regular", color = CFG.COL_SUB,
      }
    end
  end

  -- route part
  local function append_route_block()
    if not ST.duty_active then
      children[#children + 1] = {
        type = "row", align = "between", gap = 6,
        children = {
          { type = "text", text = T("No active trip"), size = 11, weight = "medium", color = CFG.COL_SUB },
          { type = "text", text = T("Waiting for a trip"), size = 10, weight = "regular", color = CFG.COL_SLATE },
        },
      }
      return
    end

    if ST.searching and (not m) then
      local line_s = (ST.duty_meta and ST.duty_meta.line ~= "") and T("Line %s", ST.duty_meta.line) or T("Trip")
      children[#children + 1] = {
        type = "row", align = "between", gap = 6,
        children = {
          { type = "text", text = T("%s · searching the route...", line_s), size = 11, weight = "medium", color = CFG.COL_MUTED },
          { type = "badge", text = q_txt, color = q_bg, text_color = q_fg, weight = "bold" },
        },
      }
      return
    end

    local uml_s = (m and m.umlauf) and ("Umlauf " .. m.umlauf) or hof_tag
    children[#children + 1] = {
      type = "row", align = "between", gap = 6,
      children = {
        { type = "text", text = uml_s, size = 10, weight = "medium", color = CFG.COL_SUB },
        { type = "badge", text = q_txt, color = q_bg, text_color = q_fg, weight = "bold" },
      },
    }

    local hat_s  = m and m.linie or "-"
    local rota_s = m and m.route or "--"
    local ziel_s = m and m.ziel or "--"
    children[#children + 1] = {
      type = "row", align = "between", gap = 6,
      children = {
        { type = "text", text = T("LINE: %s", hat_s),  size = 12, weight = "bold", color = CFG.COL_TEXT },
        { type = "text", text = T("ROUTE: %s", rota_s), size = 12, weight = "bold", color = CFG.COL_GREEN_HI },
        { type = "text", text = T("DEST: %s", ziel_s), size = 12, weight = "bold", color = CFG.COL_AMBER },
      },
    }

    local o_txt = utf8_truncate((m and m.origin) or "", 18)
    local d_txt = utf8_truncate((m and m.dest) or "", 20)
    local route_line = (o_txt ~= "" and d_txt ~= "") and (o_txt .. " → " .. d_txt) or (d_txt ~= "" and d_txt or o_txt)
    if route_line ~= "" then
      children[#children + 1] = {
        type = "text", text = route_line, size = 11, weight = "medium", color = CFG.COL_MUTED,
      }
    end

    if m and m.alt then
      children[#children + 1] = {
        type = "text", text = T("Other: %s", m.alt), size = 10, weight = "regular", color = CFG.COL_SUB,
      }
    end
  end

  children[#children + 1] = { type = "divider", color = CFG.COL_DIV }
  if is_trip_priority then
    append_route_block()
    if login.needs_login then
      children[#children + 1] = { type = "divider", color = CFG.COL_DIV }
      append_login_block(true)
    end
  else
    append_login_block(false)
    children[#children + 1] = { type = "divider", color = CFG.COL_DIV }
    append_route_block()
  end

  children[#children + 1] = { type = "divider", color = CFG.COL_DIV }
  children[#children + 1] = {
    type = "row", align = "between", gap = 6,
    children = {
      { type = "text", text = mode_hint, size = 10, weight = "regular", color = CFG.COL_SLATE },
      { type = "text", text = hof_tag, size = 10, weight = "regular", color = CFG.COL_SLATE },
    },
  }

  local spec = {
    anchor     = CFG.ANCHOR,
    x          = CFG.POS_X,
    y          = CFG.POS_Y,
    width      = CFG.WIDTH,
    background = CFG.COL_BG,
    accent     = accent_col,
    padding    = 10,
    radius     = 10,
    gap        = 6,
    draggable  = true,
    children   = children,
  }

  ST.spec = spec
  local ok, res, err = pcall(omsi.ui.set, CFG.PANEL_ID, spec)
  if not ok then
    log_err("ui.set failed: " .. tostring(res))
  elseif res == false and not ST.ui_err_logged then
    ST.ui_err_logged = true
    log_err("ui.set refused the panel: " .. tostring(err))
  end
  ST.drawn = ok and res ~= false
end

-- ---- HOF index and matching, one small step per tick ----
local function build_line_info(line_raw)
  local dl = trim(tostring(line_raw or ""))
  local low = str_lower(dl)
  local num = str_match(low, "%d+")
  local nc  = num and tostring(tonumber(num) or num) or nil
  local let = str_gsub(low, "%d+", "")
  local esc = (low ~= "") and str_gsub(low, "([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1") or nil
  local pat = esc and ("%f[a-z0-9]" .. esc .. "%f[^a-z0-9]") or nil
  return { raw = dl, low = low, num_clean = nc, letters = let, pat = pat }
end

-- some maps name the timetable and not the line ("Rostorf TA31 Mo-Do"), then the trip name may start with it ("141_UNI-VRM")
local function pick_line_info(meta, trips)
  local duty = build_line_info(meta.line)
  local trip = build_line_info(str_match(meta.trip_name or "", "^%w+"))
  local trip_known = false
  for i = 1, #trips do
    local tr = trips[i]
    if duty.low ~= "" and (duty.low == tr.lf_low or duty.low == tr.ln_clean) then return duty end
    if trip.low ~= "" and (trip.low == tr.lf_low or trip.low == tr.ln_clean) then trip_known = true end
  end
  if trip_known then return trip end
  -- more than one word and no number like 104N or V72: the 31 of "TA31" is no line
  if str_find(duty.low, "%s") and not str_find(duty.low, "%f[%w]%a?%d") then
    if str_match(trip.low, "^%a*%d+%a*$") then return trip end
    local none = build_line_info("")
    none.raw = duty.raw
    return none
  end
  return duty
end

-- start a new job
local function start_match_job(meta, stops)
  ST.searching = true
  local need_hof = ST.hof_dirty or (not (ST.hof_cache and ST.hof_cache.ready))
  local job = {
    stage       = need_hof and "load_hof" or "prefilter_init",
    cursor      = 1,
    meta        = meta,
    stops       = stops or {},
    raw_hof     = nil,
    line_info   = build_line_info(meta and meta.line or ""),
    orig_rec    = nil,
    term_rec    = nil,
    last_rec    = nil,
    duty_srecs  = nil,
    cands       = {},
    fallback    = {},
    best1       = nil,
    score1      = -999.0,
    best2       = nil,
    score2      = -999.0,
  }
  ST.job = job
end

-- pick the winner and store it
local function finalize_match_job(job)
  local hof = ST.hof_cache
  local meta = job.meta
  local line_str = job.line_info.raw
  local origin   = meta and meta.origin or ""
  local terminus = meta and meta.terminus or ""
  local last_stp = (#job.stops > 0) and job.stops[#job.stops] or terminus

  local res = nil
  if job.best1 and job.score1 >= CFG.SCORE_NEAR then
    local qual = (job.score1 >= CFG.SCORE_EXACT) and "EXACT" or "NEAR"
    local alt_txt = nil
    if job.best2 and (job.score2 >= CFG.SCORE_NEAR) and (job.score2 >= job.score1 - CFG.ALT_MARGIN) then
      alt_txt = str_fmt(--[[keep]] "%s / %s / Ziel %s",
        format_linie_label(job.best2, line_str), job.best2.route_str,
        job.best2.ziel_code ~= "" and job.best2.ziel_code or "-"
      )
    end
    res = {
      quality = qual,
      linie   = format_linie_label(job.best1, line_str),
      route   = job.best1.route_str,
      ziel    = (job.best1.ziel_code ~= "" and job.best1.ziel_code or "-"),
      umlauf  = meta and meta.tour or nil,
      origin  = origin ~= "" and origin or ((#job.best1.stops > 0) and job.best1.stops[1] or ""),
      dest    = terminus ~= "" and terminus or ((job.best1.term_rec and job.best1.term_rec.display) or last_stp),
      score   = job.score1,
      alt     = alt_txt,
    }
  else
    local z_code, z_disp = find_best_terminus_only(hof, terminus, last_stp)
    if z_code then
      res = {
        quality = "ZIEL_ONLY",
        linie   = (line_str ~= "" and line_str or "-"),
        route   = "--",
        ziel    = z_code,
        umlauf  = meta and meta.tour or nil,
        origin  = origin,
        dest    = (terminus ~= "" and terminus or z_disp or ""),
        score   = 0.0,
        alt     = nil,
      }
    else
      res = {
        quality = "NONE",
        linie   = (line_str ~= "" and line_str or "-"),
        route   = "--",
        ziel    = "--",
        umlauf  = meta and meta.tour or nil,
        origin  = origin,
        dest    = terminus,
        score   = 0.0,
        alt     = nil,
      }
    end
  end

  ST.match_res = res
  ST.searching = false
  ST.job       = nil
  if ST.vis_mode ~= "hidden" then
    render_panel(true)
  end
end

-- do the next step
local function step_match_job()
  local job = ST.job
  if not job then return end
  if (job.wait or 0) > 0 then
    job.wait = job.wait - 1
    return
  end

  -- 1. get the HOF once, reuse it if the path is the same
  if job.stage == "load_hof" then
    if not omsi or type(omsi.hof) ~= "table" or type(omsi.hof.get) ~= "function" then
      finalize_match_job(job)
      return
    end
    local ok, h = pcall(omsi.hof.get)
    if (not ok) or type(h) ~= "table" then
      -- HOF may not be ready while the bus loads: retry every 1 s, max 1 min
      job.tries = (job.tries or 0) + 1
      if job.tries < 60 then
        job.wait = math_floor(1.0 / CFG.DT_TICK)
        return
      end
      ST.searching = false
      ST.job = nil
      if ST.vis_mode ~= "hidden" then render_panel(true) end
      return
    end
    local hpath = tostring(h.path or h.name or "")
    ST.hof_dirty = false
    if ST.hof_cache and ST.hof_cache.ready and ST.hof_path == hpath then
      job.stage = (job.meta ~= nil) and "prefilter_init" or "done_index_only"
      return
    end
    clear_norm_cache()
    ST.hof_path = hpath
    ST.hof_cache = {
      path          = hpath,
      name          = tostring(h.name or ""),
      ready         = false,
      termini       = {},
      term_by_code  = {},
      term_by_idx   = {},
      stop_disp_map = {},
      lists_by_pos  = {},
      lists_by_idx  = {},
      trips         = {},
    }
    job.raw_hof = h
    job.stage   = "index_termini"
    job.cursor  = 1
    return
  end

  -- 2. index the termini
  if job.stage == "index_termini" then
    local raw_t = (job.raw_hof and type(job.raw_hof.termini) == "table") and job.raw_hof.termini or {}
    local hc = ST.hof_cache
    local stop_i = math_min(#raw_t, job.cursor + CFG.CHUNK_TERMINI - 1)
    for i = job.cursor, stop_i do
      local t = raw_t[i]
      if type(t) == "table" then
        local code_num = tonumber(t.code)
        local code_str = (t.code ~= nil) and tostring(t.code) or ""
        local ident    = tostring(t.identifier or "")
        local strs     = type(t.strings) == "table" and t.strings or {}
        local disp     = trim(strs[1] or strs[2] or ident)
        if disp == "" then disp = ident end
        local rec = {
          index         = t.index or (i - 1),
          code_num      = code_num,
          code_str      = code_str,
          identifier    = ident,
          terminus_stop = t.terminus_stop,
          all_exit      = (t.all_exit == true),
          display       = disp,
        }
        hc.termini[#hc.termini + 1] = rec
        if code_num ~= nil then hc.term_by_code[code_num] = rec end
        if code_str ~= "" then hc.term_by_code[code_str] = rec end
        hc.term_by_idx[rec.index] = rec
      end
    end
    if stop_i >= #raw_t then
      job.stage  = "index_stops_map"
      job.cursor = 1
    else
      job.cursor = stop_i + 1
    end
    return
  end

  -- 3. stop display names
  if job.stage == "index_stops_map" then
    local raw_b = (job.raw_hof and type(job.raw_hof.bus_stops) == "table") and job.raw_hof.bus_stops or {}
    local hc = ST.hof_cache
    local stop_i = math_min(#raw_b, job.cursor + CFG.CHUNK_STOPS_MAP - 1)
    for i = job.cursor, stop_i do
      local bs = raw_b[i]
      if type(bs) == "table" and type(bs.identifier) == "string" and bs.identifier ~= "" then
        local strs = type(bs.strings) == "table" and bs.strings or {}
        local disp = trim(strs[1] or strs[2] or "")
        if disp ~= "" and disp ~= bs.identifier then
          hc.stop_disp_map[bs.identifier] = disp
        end
      end
    end
    if stop_i >= #raw_b then
      job.stage  = "index_lists"
      job.cursor = 1
    else
      job.cursor = stop_i + 1
    end
    return
  end

  -- 4. stop lists
  if job.stage == "index_lists" then
    local raw_l = (job.raw_hof and type(job.raw_hof.info_busstop_lists) == "table") and job.raw_hof.info_busstop_lists or {}
    local hc = ST.hof_cache
    local stop_i = math_min(#raw_l, job.cursor + CFG.CHUNK_LISTS - 1)
    for i = job.cursor, stop_i do
      local item = raw_l[i]
      local arr  = extract_str_list(item)
      hc.lists_by_pos[i] = arr
      if type(item) == "table" and type(item.index) == "number" then
        hc.lists_by_idx[item.index] = arr
      end
    end
    if stop_i >= #raw_l then
      job.stage  = "index_trips"
      job.cursor = 1
    else
      job.cursor = stop_i + 1
    end
    return
  end

  -- 5. trips, no name work yet
  if job.stage == "index_trips" then
    local raw_tr = (job.raw_hof and type(job.raw_hof.info_trips) == "table") and job.raw_hof.info_trips or {}
    local hc = ST.hof_cache
    local stop_i = math_min(#raw_tr, job.cursor + CFG.CHUNK_TRIPS_INDEX - 1)
    for i = job.cursor, stop_i do
      local tr = raw_tr[i]
      if type(tr) == "table" then
        local idx0 = (type(tr.index) == "number") and tr.index or (i - 1)
        local raw_code = tr.code or tr.trip_code or tr.id or tr.route_code or tr[1]
        local raw_desc = tr.name or tr.description or tr.desc or tr.route_name or tr[2] or ""
        local raw_term = tr.terminus_code or tr.terminusCode or tr.terminus or tr.terminus_index or tr.destinationIndex or tr.destination or tr[3]
        local raw_line = tr.line or tr.line_code or tr.line_name or tr[4] or ""

        if raw_code == nil and type(tr.identifier) == "string" and tr.identifier ~= "" then
          if str_match(trim(tr.identifier), "^%d+$") then
            raw_code = tr.identifier
          elseif raw_desc == "" then
            raw_desc = tr.identifier
          end
        end
        if type(tr.strings) == "table" and #tr.strings > 0 then
          if raw_code == nil then
            raw_code = tr.strings[1]
            if raw_desc == "" then raw_desc = tr.strings[2] or "" end
            if raw_term == nil then raw_term = tr.strings[3] end
            if raw_line == "" then raw_line = tr.strings[4] or "" end
          elseif raw_desc == "" and raw_term == nil then
            local off = (tostring(tr.strings[1] or "") == tostring(raw_code)) and 1 or 0
            raw_desc = tr.strings[1 + off] or raw_desc
            raw_term = tr.strings[2 + off] or raw_term
            if raw_line == "" then raw_line = tr.strings[3 + off] or "" end
          end
        end

        local stops = extract_str_list(tr)
        if #stops == 0 then
          stops = hc.lists_by_idx[idx0] or hc.lists_by_pos[i] or {}
        end

        local code_str = trim(tostring(raw_code or ""))
        local code_num = tonumber(code_str)
        local linie_num_str, route_str = "", ""
        if code_num ~= nil and code_num >= 100 then
          linie_num_str = tostring(math_floor(code_num / 100))
          route_str     = str_fmt("%02d", math_floor(code_num % 100))
        elseif #code_str >= 3 then
          linie_num_str = str_sub(code_str, 1, #code_str - 2)
          route_str     = str_sub(code_str, #code_str - 1)
        else
          linie_num_str = code_str
          route_str     = "01"
        end

        local line_field = trim(tostring(raw_line or ""))
        local lf_up = str_upper(line_field)
        if lf_up == "XXX" or lf_up == "0" or lf_up == "00" or lf_up == "000" then
          line_field = ""
        end
        local lf_low = str_lower(line_field)
        local lf_num = (lf_low ~= "") and str_match(lf_low, "%d+") or nil
        local lf_num_clean = lf_num and tostring(tonumber(lf_num) or lf_num) or nil
        local lf_let = (lf_low ~= "") and str_gsub(lf_low, "%d+", "") or ""
        local ln_clean = (linie_num_str ~= "") and tostring(tonumber(linie_num_str) or linie_num_str) or nil

        local term_rec = nil
        if raw_term ~= nil then
          local tnum = tonumber(raw_term)
          term_rec = (tnum and hc.term_by_code[tnum]) or hc.term_by_code[tostring(raw_term)]
          if not term_rec and tnum then term_rec = hc.term_by_idx[tnum] end
        end
        local ziel_code = (term_rec and term_rec.code_str ~= "" and term_rec.code_str)
          or (raw_term ~= nil and tostring(raw_term) or "")

        local desc_s = trim(tostring(raw_desc or ""))
        local d_orig, d_dest = split_desc_endpoints(desc_s)

        hc.trips[#hc.trips + 1] = {
          index        = idx0,
          code_str     = code_str,
          linie_num    = linie_num_str,
          ln_clean     = ln_clean,
          route_str    = route_str,
          line_field   = line_field,
          lf_low       = lf_low,
          lf_num_clean = lf_num_clean,
          lf_let       = lf_let,
          desc         = desc_s,
          desc_low     = str_lower(desc_s),
          desc_orig    = d_orig,
          desc_dest    = d_dest,
          ziel_code    = ziel_code,
          term_rec     = term_rec,
          stops        = stops,
        }
      end
    end
    if stop_i >= #raw_tr then
      hc.ready    = true
      job.raw_hof = nil -- let the gc free the raw data
      job.stage   = (job.meta ~= nil) and "prefilter_init" or "done_index_only"
      job.cursor  = 1
    else
      job.cursor  = stop_i + 1
    end
    return
  end

  if job.stage == "done_index_only" then
    ST.searching = false
    ST.job = nil
    if ST.vis_mode ~= "hidden" then render_panel(true) end
    return
  end

  -- 6. prepare the fast filter
  if job.stage == "prefilter_init" then
    if not ST.hof_cache or #ST.hof_cache.trips == 0 then
      finalize_match_job(job)
      return
    end
    local origin   = job.meta.origin or ""
    local terminus = job.meta.terminus or ""
    local last_stp = (#job.stops > 0) and job.stops[#job.stops] or terminus
    job.orig_rec = get_norm(origin)
    job.term_rec = get_norm(terminus)
    job.last_rec = get_norm(last_stp)
    job.line_info = pick_line_info(job.meta, ST.hof_cache.trips)
    job.stage    = "prefilter"
    job.cursor   = 1
    return
  end

  -- 7. fast filter, no stop by stop work here
  if job.stage == "prefilter" then
    local trips = ST.hof_cache.trips
    local stop_i = math_min(#trips, job.cursor + CFG.CHUNK_PREFILTER - 1)
    for i = job.cursor, stop_i do
      local tr = trips[i]
      local lsc = score_line_match(job.line_info, tr)
      if lsc >= 0.0 then
        local esc = score_endpoints(tr, job.orig_rec, job.term_rec, job.last_rec)
        job.cands[#job.cands + 1] = { tr = tr, base = lsc + esc }
      elseif #job.cands < 4 then
        -- line differs but the terminus fits well: keep a few as backup
        local esc = score_endpoints(tr, job.orig_rec, job.term_rec, job.last_rec)
        if esc >= 28.0 then
          job.fallback[#job.fallback + 1] = { tr = tr, base = lsc + esc }
        end
      end
    end
    if stop_i >= #trips then
      if #job.cands == 0 then job.cands = job.fallback end
      if #job.cands > CFG.MAX_DEEP_CANDS then
        tbl_sort(job.cands, function(a, b) return a.base > b.base end)
        for k = CFG.MAX_DEEP_CANDS + 1, #job.cands do job.cands[k] = nil end
      end
      -- normalize the trip stops once
      local ds = {}
      for k = 1, #job.stops do ds[k] = get_norm(job.stops[k]) end
      job.duty_srecs = ds
      job.stage  = "deep_score"
      job.cursor = 1
    else
      job.cursor = stop_i + 1
    end
    return
  end

  -- 8. score the best few stop by stop
  if job.stage == "deep_score" then
    local cands = job.cands
    local sdm   = ST.hof_cache.stop_disp_map
    local stop_i = math_min(#cands, job.cursor + CFG.CHUNK_DEEP_SCORE - 1)
    for i = job.cursor, stop_i do
      local c = cands[i]
      local tr = c.tr
      if #tr.stops == 0 then
        tr.stops = query_route_stops_fallback(tr.index)
      end
      local seq_sc = score_stop_sequence_fast(job.duty_srecs, tr.stops, sdm)
      local sc = c.base + seq_sc
      if sc > job.score1 then
        if job.best1 and (job.best1.linie_num ~= tr.linie_num or job.best1.route_str ~= tr.route_str) then
          job.best2, job.score2 = job.best1, job.score1
        end
        job.best1, job.score1 = tr, sc
      elseif sc > job.score2 and (not job.best1 or job.best1.linie_num ~= tr.linie_num or job.best1.route_str ~= tr.route_str) then
        job.best2, job.score2 = tr, sc
      end
    end
    if stop_i >= #cands then
      finalize_match_job(job)
    else
      job.cursor = stop_i + 1
    end
  end
end

-- ---- life cycle: spawn card, new trip, auto hide, key I ----
local function check_duty_change(trigger_auto_popup)
  if not has_vehicle() then return end

  local active, sig, meta, stops = read_active_duty()
  local changed = (active ~= ST.duty_active) or (sig ~= ST.duty_sig)

  ST.duty_active = active
  ST.duty_sig    = sig
  ST.duty_meta   = meta

  if not active then
    ST.match_res = nil
    ST.searching = false
    if ST.job and ST.job.meta ~= nil then ST.job = nil end
    if changed and ST.vis_mode ~= "hidden" then render_panel(true) end
    return
  end

  if changed then
    ST.match_res = nil
    start_match_job(meta, stops)
    if trigger_auto_popup and ST.vis_mode ~= "manual" then
      ST.vis_mode   = "auto_trip"
      ST.moving_sec = 0.0
    end
    if ST.vis_mode ~= "hidden" then
      render_panel(true)
    end
  end
end

-- got into a bus
local function on_vehicle_spawn()
  ST.job = nil
  ST.searching = false

  if not has_vehicle() then
    ST.in_bus      = false
    ST.bus_file    = nil
    ST.bus_label   = nil
    ST.login_base  = nil
    ST.login_info  = nil
    ST.duty_sig    = nil
    ST.duty_active = false
    ST.duty_meta   = nil
    ST.match_res   = nil
    hide_panel()
    return
  end

  ST.in_bus = true
  ST.hof_dirty = true
  local fpath = nil
  if omsi and type(omsi.bus) == "table" and type(omsi.bus.file) == "function" then
    local ok, v = pcall(omsi.bus.file)
    if ok and type(v) == "string" then fpath = v end
  end
  ST.bus_file = fpath
  local _, fname = extract_bus_folder_and_name(fpath)
  ST.bus_label = fname

  -- 1. show the login card now, no HOF work in this frame
  ST.login_base = detect_ibis_login(fpath)
  ST.login_info = ST.login_base
  refresh_login()
  local active, sig, meta, stops = read_active_duty()
  ST.duty_active = active
  ST.duty_sig    = sig
  ST.duty_meta   = meta
  ST.match_res   = nil

  ST.vis_mode    = "auto_spawn"
  ST.moving_sec  = 0.0

  -- 2. queue the HOF job for the next ticks
  if active and meta then
    start_match_job(meta, stops)
  else
    -- no trip: still index the HOF in the background
    ST.job = { stage = "load_hof", cursor = 1, meta = nil, stops = {} }
  end

  render_panel(true)
end

-- key I
local function toggle_manual()
  if omsi and type(omsi.ui) == "table" and type(omsi.ui.typing) == "function" then
    local ok_t, is_typing = pcall(omsi.ui.typing)
    if ok_t and is_typing == true then return end
  end
  if not has_vehicle() then
    hide_panel()
    return
  end

  -- with the cockpit on, the auto card is not visible, so the first press opens the briefing
  local unseen = ST.vis_mode == "auto_spawn" and ST.hide and ST.hl > 0.0
  if ST.vis_mode ~= "hidden" and not unseen then
    hide_panel()
  else
    if not ST.in_bus then
      on_vehicle_spawn()
    else
      check_duty_change(false)
    end
    ST.vis_mode   = "manual"
    ST.moving_sec = 0.0
    render_panel(true)
  end
end

-- main tick
local function tick_main()
  if ST.hl > 0.0 then
    ST.hl = ST.hl - CFG.DT_TICK
    if ST.hl <= 0.0 and ST.hide then render_panel(true) end   -- cockpit went silent, bring the card back
  end
  if not has_vehicle() then
    if ST.in_bus or ST.vis_mode ~= "hidden" then
      on_vehicle_spawn()
    end
    return
  end

  if not ST.in_bus then
    on_vehicle_spawn()
    return
  end

  -- 1. one step of the running job
  if ST.job ~= nil then
    step_match_job()
  end

  -- 2. auto hide by speed
  ST.speed_acc = ST.speed_acc + CFG.DT_TICK
  if ST.speed_acc >= CFG.DT_SPEED then
    local dt_s = ST.speed_acc
    ST.speed_acc = 0.0
    if ST.vis_mode == "auto_spawn" or ST.vis_mode == "auto_trip" then
      local spd = 0.0
      if omsi and type(omsi.bus) == "table" and type(omsi.bus.velocity) == "function" then
        local ok, v = pcall(omsi.bus.velocity)
        if ok and finite(v) ~= nil then spd = math_abs(v) end
      elseif omsi and type(omsi.var) == "function" then
        local ok, v = pcall(omsi.var, "Velocity")
        if ok and finite(v) ~= nil then spd = math_abs(v) end
      end
      if spd > CFG.AUTO_HIDE_KMH then
        ST.moving_sec = ST.moving_sec + dt_s
        if ST.moving_sec >= CFG.AUTO_HIDE_SEC then
          hide_panel()
        end
      else
        ST.moving_sec = 0.0
      end
    end
  end

  -- 3. look for a new trip
  ST.duty_acc = ST.duty_acc + CFG.DT_TICK
  if ST.duty_acc >= CFG.DT_DUTY then
    ST.duty_acc = 0.0
    check_duty_change(true)
    refresh_login()             -- also when the card is closed, the cockpit shows the login state
    if ST.vis_mode ~= "hidden" then
      render_panel(false)
    end
  end
end

-- ---- data for the cockpit (udp 127.0.0.1:19870, src = "ibis") ----
-- brief on change and 1 Hz, hud 1 Hz (texts on screen, the exe compares them)
local out = { seq = 0, acc = 1.0, key = {} }

-- send one packet
function out.send(kind, data)
  if type(omsi.send) ~= "function" or type(omsi.json) ~= "table" then return end
  out.seq = out.seq + 1
  data.v, data.src, data.seq, data.t = 1, "ibis", out.seq, kind
  local s = omsi.json.encode(data)
  if type(s) == "string" and #s <= 7900 then omsi.send(ST.port or 19870, s) end
end

-- collect the texts of the drawn card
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

-- send what changed
function out.tick()
  out.acc = out.acc + CFG.DT_TICK
  local m = ST.duty_active and ST.match_res or nil
  local k, l = out.key, ST.login_info
  local prim = l and l.primary
  local changed = k.m ~= m or k.s ~= ST.searching or k.p ~= prim or k.v ~= ST.vis_mode or k.d ~= ST.duty_sig
    or k.h ~= ST.hof_cache or k.b ~= ST.bus_file
  if not changed and out.acc < 1.0 then return end
  -- max 10 packets/s on change, hud goes in the same round
  if changed and out.acc < 0.1 then return end
  out.acc = 0.0
  k.m, k.s, k.p, k.v, k.d, k.h, k.b = m, ST.searching, prim, ST.vis_mode, ST.duty_sig, ST.hof_cache, ST.bus_file
  if not ST.in_bus then
    out.send("brief", { veh = false })
    return
  end
  l = l or {}
  local d = ST.duty_active and ST.duty_meta or {}
  out.send("brief", {
    veh = true, vis = ST.vis_mode, bus = ST.bus_label,
    device = l.device, login = l.needs_login == true, kind = l.kind, primary = l.primary, note = l.note,
    duty = ST.duty_active, search = ST.searching, line = d.line, tour = d.tour, trip = d.trip_name,
    hof = ST.hof_cache and ST.hof_cache.name or nil,
    q = m and m.quality or nil, hat = m and m.linie or nil, rota = m and m.route or nil, ziel = m and m.ziel or nil,
    umlauf = m and m.umlauf or nil, from = m and m.origin or nil, to = m and m.dest or nil, alt = m and m.alt or nil,
  })
  if ST.spec ~= nil and ST.vis_mode ~= "hidden" then
    render_panel(false)
    local x, c = out.texts(ST.spec, {}, {})
    out.send("hud", { x = x, c = c })
  end
end

-- register everything
local function init()
  check_permissions()

  HK.add("ibis_card", 1, CFG.TOGGLE_KEY, --[[T]] "IBIS trip briefing on / off", toggle_manual)
  HK.listen()

  if omsi and type(omsi.on) == "function" then
    pcall(omsi.on, "vehicle", on_vehicle_spawn)
    pcall(omsi.on, "message", function(_from, topic, data)
      if I18N.hear(topic, data) then
        -- login texts are made once per bus, make them again
        if ST.in_bus then
          ST.login_base = detect_ibis_login(ST.bus_file)
          ST.login_info = ST.login_base
          refresh_login()
        end
        render_panel(true)
        return
      end
      if topic ~= "cockpit" or type(data) ~= "table" then return end
      ST.hl, ST.hide = 3.0, data.hide == true
      ST.port = tonumber(data.port) or ST.port
      if ST.hide == ST.drawn then render_panel(true) end
    end)
    pcall(omsi.on, "duty", function() check_duty_change(true) end)
    pcall(omsi.on, "trip_start", function() check_duty_change(true) end)
    pcall(omsi.on, "stop", hide_panel)
  end

  if omsi and type(omsi.every) == "function" then
    pcall(omsi.every, CFG.DT_TICK, function()
      tick_main()
      local ok, err = pcall(out.tick)
      if not ok then log_err("cockpit output error: " .. tostring(err)) end
    end)
  end

  -- plugin loaded with a bus already there: show the card now
  if has_vehicle() then
    on_vehicle_spawn()
  end

  if omsi and type(omsi.log) == "function" then
    pcall(omsi.log, "[aegis_ibis] IBIS login and HOF route finder loaded (key: " .. CFG.TOGGLE_KEY .. ")")
  end
end

init()
