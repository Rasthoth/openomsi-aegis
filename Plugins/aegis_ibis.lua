-- aegis_ibis.lua - driver login / PIN card and HOF route finder
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Rasthoth
-- finds which line/route code to type into the IBIS for the current trip
-- key: I opens/closes it (ignored while typing), never takes focus
-- the PIN card shows at once, HOF search runs in small steps so the game never stutters

local math_abs   = math.abs
local math_floor = math.floor
local math_huge  = math.huge
local math_max   = math.max
local math_min   = math.min
local str_fmt    = string.format
local str_byte   = string.byte
local str_find   = string.find
local str_gsub   = string.gsub
local str_lower  = string.lower
local str_match  = string.match
local str_gmatch = string.gmatch
local str_sub    = string.sub
local str_upper  = string.upper
local tbl_concat = table.concat
local tbl_insert = table.insert
local tbl_sort   = table.sort

-- lang:begin (made by tools/build_lang.py, edit lang/strings.txt instead)
local I18N = { cur = "en", list = { "en", "tr", "de", "pl", "cs", "hu", "fr", "ru" }, name = { en = "English", tr = "Türkçe", de = "Deutsch", pl = "Polski", cs = "Čeština", hu = "Magyar", fr = "Français", ru = "Русский" },
  dec = { en = ".", tr = ",", de = ",", pl = ",", cs = ",", hu = ",", fr = ",", ru = "," },
  game = { ENG = "en", TUR = "tr", DEU = "de", GER = "de", POL = "pl", CZE = "cs", CES = "cs", HUN = "hu", FRA = "fr", FRE = "fr", RUS = "ru" },
  t = {
    tr = { ["Bus"] = "Otobüs", ["%s (entered: %.0f)"] = "%s (girilen: %.0f)", ["Driver no."] = "Şoför no", ["Drucker login screen (confirm with Enter)"] = "Drucker giriş ekranı (Enter ile onayla)", ["Almex in this order: Pers.-Nr → PIN → Dienst"] = "Almex sırasıyla Pers.-Nr → PIN → Dienst", ["Driver ID: 9999   (no PIN)"] = "Driver ID: 9999   (PIN istemez)", ["Just type 9999 and confirm"] = "Sadece 9999 girip onaylayın", ["IVU login screen: ID, then PIN"] = "IVU giriş ekranı: ID ardından PIN", ["PIN: 1234   (no driver number)"] = "PIN: 1234   (Şoför No yok)", ["Enter a 4 digit PIN"] = "4 haneli PIN girin", ["Free PIN: any 4 digits"] = "Serbest PIN: Herhangi 4 rakam", ["For example 1234 or 0000"] = "Örn. 1234 veya 0000 kabul edilir", ["Only in the Almex variant (Farego has no login)"] = "Almex varyantında aktif (Farego'da giriş yok)", ["No login needed"] = "Giriş gerekmiyor", ["3000P variant"] = "3000P varyantı", ["Free login (any number / OK)"] = "Serbest giriş (herhangi sayı / OK)", ["No fixed PIN, just press OK"] = "Sabit PIN yok; doğrudan OK ile açılır", ["Click the driver card (about 4 s, no PIN)"] = "Sürücü kartına tıkla (~4 sn, PIN yok)", ["Opens by itself after the card is read"] = "Kart okunduktan sonra otomatik açılır", ["Service no."] = "Servis no", ["%s (auto detected)"] = "%s (Oto-Tespit)", ["Click the driver card (no PIN)"] = "Sürücü kartına tıkla (PIN yok)", ["Driver no. + PIN needed (Drucker)"] = "Şoför No + PIN gerekli (Drucker)", ["Almex Pers.-Nr + PIN needed"] = "Almex Pers.-Nr + PIN gerekli", ["Atron/IVU driver ID + PIN needed"] = "Atron/IVU Driver ID + PIN gerekli", ["Ticket device"] = "Bilet Cihazı", ["Driver no. + PIN login needed"] = "Şoför No + PIN girişi gerekiyor", ["4 digit IBIS PIN needed"] = "4 haneli IBIS PIN gerekli", ["Standard IBIS"] = "Standart IBIS", ["Device is off, press its power button"] = "Cihaz kapalı, açma düğmesine bas", ["Logged in"] = "Giriş yapıldı", ["SEARCHING..."] = "ARANIYOR...", ["NO TRIP"] = "SEFER YOK", ["EXACT MATCH"] = "TAM EŞLEŞME", ["CLOSE MATCH"] = "YAKIN EŞLEŞME", ["DESTINATION ONLY"] = "SADECE ZİEL", ["NOT IN HOF"] = "HOF EŞLEŞMEDİ", ["[I] Close (pinned)"] = "[I] Kapat (Sabit)", ["[I] Pin · hides when moving"] = "[I] Sabitle · Hareketle gizlenir", ["Waiting for HOF"] = "HOF Bekleniyor", ["NEW TRIP"] = "YENİ SEFER", ["MANUAL"] = "MANUEL", ["READY"] = "HAZIR", ["Device (%s): %s"] = "Cihaz (%s): %s", ["No active trip"] = "Aktif sefer yok", ["Waiting for a trip"] = "Sefer bekleniyor", ["Line %s"] = "Hat %s", ["Trip"] = "Sefer", ["%s · searching the route..."] = "%s · Rota aranıyor...", ["LINE: %s"] = "HAT: %s", ["ROUTE: %s"] = "ROTA: %s", ["DEST: %s"] = "ZİEL: %s", ["Other: %s"] = "Alt: %s", ["Then set destination %s"] = "Sonra hedefi %s yap", ["Closest route, some stops differ"] = "En yakın rota, bazı duraklar farklı", ["Depot file does not fit this map"] = "HOF dosyası bu haritaya uymuyor", ["Nothing to enter for this trip"] = "Bu sefer için girilecek kod yok", ["Empty run, enter only the destination"] = "Boş sefer, sadece hedefi gir", ["No route fits, enter only the destination"] = "Uyan rota yok, sadece hedefi gir", ["Line %s is not in the HOF, enter only the destination"] = "Hat %s HOF'ta yok, sadece hedefi gir", ["IBIS trip briefing on / off"] = "IBIS sefer brifingini aç / kapat" },
    de = { ["%s (entered: %.0f)"] = "%s (Eingabe: %.0f)", ["Driver no."] = "Fahrer-Nr.", ["Drucker login screen (confirm with Enter)"] = "Drucker-Anmeldung (mit Enter bestätigen)", ["Almex in this order: Pers.-Nr → PIN → Dienst"] = "Almex der Reihe nach: Pers.-Nr → PIN → Dienst", ["Driver ID: 9999   (no PIN)"] = "Driver ID: 9999   (ohne PIN)", ["Just type 9999 and confirm"] = "Nur 9999 eingeben und bestätigen", ["IVU login screen: ID, then PIN"] = "IVU-Anmeldung: ID, dann PIN", ["PIN: 1234   (no driver number)"] = "PIN: 1234   (ohne Fahrernummer)", ["Enter a 4 digit PIN"] = "4-stellige PIN eingeben", ["Free PIN: any 4 digits"] = "Freie PIN: beliebige 4 Ziffern", ["For example 1234 or 0000"] = "Zum Beispiel 1234 oder 0000", ["Only in the Almex variant (Farego has no login)"] = "Nur Almex-Variante (Farego ohne Anmeldung)", ["No login needed"] = "Keine Anmeldung nötig", ["3000P variant"] = "Variante 3000P", ["Free login (any number / OK)"] = "Freie Anmeldung (beliebige Zahl / OK)", ["No fixed PIN, just press OK"] = "Keine feste PIN, einfach OK drücken", ["Click the driver card (about 4 s, no PIN)"] = "Fahrerkarte anklicken (ca. 4 s, ohne PIN)", ["Opens by itself after the card is read"] = "Öffnet nach dem Lesen von selbst", ["Service no."] = "Dienst-Nr.", ["%s (auto detected)"] = "%s (automatisch erkannt)", ["Click the driver card (no PIN)"] = "Fahrerkarte anklicken (ohne PIN)", ["Driver no. + PIN needed (Drucker)"] = "Fahrer-Nr. + PIN nötig (Drucker)", ["Almex Pers.-Nr + PIN needed"] = "Almex Pers.-Nr + PIN nötig", ["Atron/IVU driver ID + PIN needed"] = "Atron/IVU Fahrer-ID + PIN nötig", ["Ticket device"] = "Ticketgerät", ["Driver no. + PIN login needed"] = "Anmeldung mit Fahrer-Nr. + PIN nötig", ["4 digit IBIS PIN needed"] = "4-stellige IBIS-PIN nötig", ["Standard IBIS"] = "Standard-IBIS", ["Device is off, press its power button"] = "Gerät ist aus, Einschalttaste drücken", ["Logged in"] = "Angemeldet", ["SEARCHING..."] = "SUCHE...", ["NO TRIP"] = "KEINE FAHRT", ["EXACT MATCH"] = "GENAUER TREFFER", ["CLOSE MATCH"] = "ÄHNLICH", ["DESTINATION ONLY"] = "NUR ZIEL", ["NOT IN HOF"] = "NICHT IM HOF", ["[I] Close (pinned)"] = "[I] Schließen (fest)", ["[I] Pin · hides when moving"] = "[I] Anheften · verschwindet beim Fahren", ["Waiting for HOF"] = "Warte auf HOF", ["NEW TRIP"] = "NEUE FAHRT", ["MANUAL"] = "MANUELL", ["READY"] = "BEREIT", ["Device (%s): %s"] = "Gerät (%s): %s", ["No active trip"] = "Keine aktive Fahrt", ["Waiting for a trip"] = "Warte auf Fahrt", ["Line %s"] = "Linie %s", ["Trip"] = "Fahrt", ["%s · searching the route..."] = "%s · Route wird gesucht...", ["LINE: %s"] = "LINIE: %s", ["DEST: %s"] = "ZIEL: %s", ["Other: %s"] = "Alternativ: %s", ["Then set destination %s"] = "Danach Ziel %s eingeben", ["Closest route, some stops differ"] = "Nächste Route, einige Halte anders", ["Depot file does not fit this map"] = "HOF passt nicht zu dieser Karte", ["Nothing to enter for this trip"] = "Für diese Fahrt nichts eingeben", ["Empty run, enter only the destination"] = "Leerfahrt, nur Ziel eingeben", ["No route fits, enter only the destination"] = "Keine Route passt, nur Ziel eingeben", ["Line %s is not in the HOF, enter only the destination"] = "Linie %s fehlt im HOF, nur Ziel eingeben", ["IBIS trip briefing on / off"] = "IBIS-Fahrtinfo ein / aus" },
    pl = { ["Bus"] = "Autobus", ["%s (entered: %.0f)"] = "%s (wpisano: %.0f)", ["Driver no."] = "Nr kierowcy", ["Drucker login screen (confirm with Enter)"] = "Ekran logowania Drucker (potwierdź Enter)", ["Almex in this order: Pers.-Nr → PIN → Dienst"] = "Almex kolejno: Pers.-Nr → PIN → Dienst", ["Driver ID: 9999   (no PIN)"] = "Driver ID: 9999   (bez PIN)", ["Just type 9999 and confirm"] = "Wpisz 9999 i potwierdź", ["IVU login screen: ID, then PIN"] = "Ekran IVU: ID, potem PIN", ["PIN: 1234   (no driver number)"] = "PIN: 1234   (bez nr kierowcy)", ["Enter a 4 digit PIN"] = "Wpisz 4-cyfrowy PIN", ["Free PIN: any 4 digits"] = "Dowolny PIN: 4 cyfry", ["For example 1234 or 0000"] = "Na przykład 1234 lub 0000", ["Only in the Almex variant (Farego has no login)"] = "Tylko wariant Almex (Farego bez logowania)", ["No login needed"] = "Logowanie niepotrzebne", ["3000P variant"] = "Wariant 3000P", ["Free login (any number / OK)"] = "Dowolne logowanie (liczba / OK)", ["No fixed PIN, just press OK"] = "Brak stałego PIN, naciśnij OK", ["Click the driver card (about 4 s, no PIN)"] = "Kliknij kartę kierowcy (ok. 4 s, bez PIN)", ["Opens by itself after the card is read"] = "Otwiera się po odczycie karty", ["Service no."] = "Nr służby", ["%s (auto detected)"] = "%s (wykryto)", ["Click the driver card (no PIN)"] = "Kliknij kartę kierowcy (bez PIN)", ["Driver no. + PIN needed (Drucker)"] = "Wymagany nr kierowcy + PIN (Drucker)", ["Almex Pers.-Nr + PIN needed"] = "Wymagany Almex Pers.-Nr + PIN", ["Atron/IVU driver ID + PIN needed"] = "Wymagane Atron/IVU ID + PIN", ["Ticket device"] = "Kasa biletowa", ["Driver no. + PIN login needed"] = "Zaloguj się: nr kierowcy + PIN", ["4 digit IBIS PIN needed"] = "Wymagany 4-cyfrowy PIN IBIS", ["Standard IBIS"] = "Standardowy IBIS", ["Device is off, press its power button"] = "Urządzenie wyłączone, naciśnij włącznik", ["Logged in"] = "Zalogowano", ["SEARCHING..."] = "SZUKANIE...", ["NO TRIP"] = "BRAK KURSU", ["EXACT MATCH"] = "DOKŁADNE", ["CLOSE MATCH"] = "PODOBNE", ["DESTINATION ONLY"] = "TYLKO CEL", ["NOT IN HOF"] = "BRAK W HOF", ["[I] Close (pinned)"] = "[I] Zamknij (przypięte)", ["[I] Pin · hides when moving"] = "[I] Przypnij · znika podczas jazdy", ["Waiting for HOF"] = "Oczekiwanie na HOF", ["NEW TRIP"] = "NOWY KURS", ["MANUAL"] = "RĘCZNIE", ["READY"] = "GOTÓW", ["Device (%s): %s"] = "Urządzenie (%s): %s", ["No active trip"] = "Brak aktywnego kursu", ["Waiting for a trip"] = "Oczekiwanie na kurs", ["Line %s"] = "Linia %s", ["Trip"] = "Kurs", ["%s · searching the route..."] = "%s · szukanie trasy...", ["LINE: %s"] = "LINIA: %s", ["ROUTE: %s"] = "TRASA: %s", ["DEST: %s"] = "CEL: %s", ["Other: %s"] = "Inna: %s", ["Then set destination %s"] = "Potem ustaw cel %s", ["Closest route, some stops differ"] = "Najbliższa trasa, część przystanków inna", ["Depot file does not fit this map"] = "HOF nie pasuje do tej mapy", ["Nothing to enter for this trip"] = "Brak kodu dla tego kursu", ["Empty run, enter only the destination"] = "Przejazd pusty, wpisz tylko cel", ["No route fits, enter only the destination"] = "Żadna trasa nie pasuje, wpisz tylko cel", ["Line %s is not in the HOF, enter only the destination"] = "Brak linii %s w HOF, wpisz tylko cel", ["IBIS trip briefing on / off"] = "Informacja IBIS wł. / wył." },
    cs = { ["Bus"] = "Autobus", ["%s (entered: %.0f)"] = "%s (zadáno: %.0f)", ["Driver no."] = "Č. řidiče", ["Drucker login screen (confirm with Enter)"] = "Přihlášení Drucker (potvrďte Enter)", ["Almex in this order: Pers.-Nr → PIN → Dienst"] = "Almex postupně: Pers.-Nr → PIN → Dienst", ["Driver ID: 9999   (no PIN)"] = "Driver ID: 9999   (bez PIN)", ["Just type 9999 and confirm"] = "Zadejte 9999 a potvrďte", ["IVU login screen: ID, then PIN"] = "Přihlášení IVU: ID, pak PIN", ["PIN: 1234   (no driver number)"] = "PIN: 1234   (bez čísla řidiče)", ["Enter a 4 digit PIN"] = "Zadejte čtyřmístný PIN", ["Free PIN: any 4 digits"] = "Volný PIN: libovolné 4 číslice", ["For example 1234 or 0000"] = "Například 1234 nebo 0000", ["Only in the Almex variant (Farego has no login)"] = "Jen varianta Almex (Farego bez přihlášení)", ["No login needed"] = "Přihlášení není třeba", ["3000P variant"] = "Varianta 3000P", ["Free login (any number / OK)"] = "Volné přihlášení (číslo / OK)", ["No fixed PIN, just press OK"] = "Žádný pevný PIN, stačí OK", ["Click the driver card (about 4 s, no PIN)"] = "Klikněte na kartu řidiče (asi 4 s, bez PIN)", ["Opens by itself after the card is read"] = "Po načtení karty se otevře samo", ["Service no."] = "Č. služby", ["%s (auto detected)"] = "%s (rozpoznáno)", ["Click the driver card (no PIN)"] = "Klikněte na kartu řidiče (bez PIN)", ["Driver no. + PIN needed (Drucker)"] = "Nutné č. řidiče + PIN (Drucker)", ["Almex Pers.-Nr + PIN needed"] = "Nutné Almex Pers.-Nr + PIN", ["Atron/IVU driver ID + PIN needed"] = "Nutné Atron/IVU ID + PIN", ["Ticket device"] = "Odbavovací zařízení", ["Driver no. + PIN login needed"] = "Přihlaste se: č. řidiče + PIN", ["4 digit IBIS PIN needed"] = "Nutný čtyřmístný PIN IBIS", ["Standard IBIS"] = "Standardní IBIS", ["Device is off, press its power button"] = "Přístroj je vypnutý, stiskni jeho vypínač", ["Logged in"] = "Přihlášeno", ["SEARCHING..."] = "HLEDÁM...", ["NO TRIP"] = "BEZ JÍZDY", ["EXACT MATCH"] = "PŘESNÁ SHODA", ["CLOSE MATCH"] = "BLÍZKÁ SHODA", ["DESTINATION ONLY"] = "JEN CÍL", ["NOT IN HOF"] = "NENÍ V HOF", ["[I] Close (pinned)"] = "[I] Zavřít (připnuto)", ["[I] Pin · hides when moving"] = "[I] Připnout · za jízdy zmizí", ["Waiting for HOF"] = "Čeká se na HOF", ["NEW TRIP"] = "NOVÁ JÍZDA", ["MANUAL"] = "RUČNĚ", ["READY"] = "PŘIPR.", ["Device (%s): %s"] = "Zařízení (%s): %s", ["No active trip"] = "Žádná aktivní jízda", ["Waiting for a trip"] = "Čeká se na jízdu", ["Line %s"] = "Linka %s", ["Trip"] = "Jízda", ["%s · searching the route..."] = "%s · hledá se trasa...", ["LINE: %s"] = "LINKA: %s", ["ROUTE: %s"] = "TRASA: %s", ["DEST: %s"] = "CÍL: %s", ["Other: %s"] = "Jiná: %s", ["Then set destination %s"] = "Pak zadej cíl %s", ["Closest route, some stops differ"] = "Nejbližší trasa, některé zastávky jiné", ["Depot file does not fit this map"] = "HOF nepatří k této mapě", ["Nothing to enter for this trip"] = "Pro tuto jízdu není kód", ["Empty run, enter only the destination"] = "Prázdná jízda, zadej jen cíl", ["No route fits, enter only the destination"] = "Žádná trasa nesedí, zadej jen cíl", ["Line %s is not in the HOF, enter only the destination"] = "Linka %s není v HOF, zadej jen cíl", ["IBIS trip briefing on / off"] = "Informace IBIS zap. / vyp." },
    hu = { ["Bus"] = "Busz", ["%s (entered: %.0f)"] = "%s (beírva: %.0f)", ["Driver no."] = "Vezetőszám", ["Drucker login screen (confirm with Enter)"] = "Drucker bejelentkezés (Enterrel nyugtázd)", ["Almex in this order: Pers.-Nr → PIN → Dienst"] = "Almex sorrendben: Pers.-Nr → PIN → Dienst", ["Driver ID: 9999   (no PIN)"] = "Driver ID: 9999   (PIN nélkül)", ["Just type 9999 and confirm"] = "Írd be: 9999, majd nyugtázd", ["IVU login screen: ID, then PIN"] = "IVU bejelentkezés: ID, majd PIN", ["PIN: 1234   (no driver number)"] = "PIN: 1234   (nincs vezetőszám)", ["Enter a 4 digit PIN"] = "Adj meg 4 jegyű PIN-t", ["Free PIN: any 4 digits"] = "Szabad PIN: bármely 4 számjegy", ["For example 1234 or 0000"] = "Például 1234 vagy 0000", ["Only in the Almex variant (Farego has no login)"] = "Csak Almex változat (Faregónál nincs belépés)", ["No login needed"] = "Nem kell bejelentkezni", ["3000P variant"] = "3000P változat", ["Free login (any number / OK)"] = "Szabad belépés (szám / OK)", ["No fixed PIN, just press OK"] = "Nincs fix PIN, nyomj OK-t", ["Click the driver card (about 4 s, no PIN)"] = "Kattints a vezetőkártyára (kb. 4 mp, PIN nélkül)", ["Opens by itself after the card is read"] = "A kártya olvasása után magától nyílik", ["Service no."] = "Szolgálat", ["%s (auto detected)"] = "%s (felismerve)", ["Click the driver card (no PIN)"] = "Kattints a vezetőkártyára (PIN nélkül)", ["Driver no. + PIN needed (Drucker)"] = "Vezetőszám + PIN kell (Drucker)", ["Almex Pers.-Nr + PIN needed"] = "Almex Pers.-Nr + PIN kell", ["Atron/IVU driver ID + PIN needed"] = "Atron/IVU azonosító + PIN kell", ["Ticket device"] = "Jegykiadó", ["Driver no. + PIN login needed"] = "Belépés: vezetőszám + PIN", ["4 digit IBIS PIN needed"] = "4 jegyű IBIS PIN kell", ["Standard IBIS"] = "Normál IBIS", ["Device is off, press its power button"] = "A készülék ki van kapcsolva, nyomd meg a gombját", ["Logged in"] = "Bejelentkezve", ["SEARCHING..."] = "KERESÉS...", ["NO TRIP"] = "NINCS JÁRAT", ["EXACT MATCH"] = "PONTOS TALÁLAT", ["CLOSE MATCH"] = "KÖZELI TALÁLAT", ["DESTINATION ONLY"] = "CSAK CÉL", ["NOT IN HOF"] = "NINCS A HOF-BAN", ["[I] Close (pinned)"] = "[I] Bezár (rögzítve)", ["[I] Pin · hides when moving"] = "[I] Rögzít · menet közben eltűnik", ["Waiting for HOF"] = "Várakozás a HOF-ra", ["NEW TRIP"] = "ÚJ JÁRAT", ["MANUAL"] = "KÉZI", ["READY"] = "KÉSZ", ["Device (%s): %s"] = "Eszköz (%s): %s", ["No active trip"] = "Nincs aktív járat", ["Waiting for a trip"] = "Várakozás járatra", ["Line %s"] = "%s vonal", ["Trip"] = "Járat", ["%s · searching the route..."] = "%s · útvonal keresése...", ["LINE: %s"] = "VONAL: %s", ["ROUTE: %s"] = "ÚTVONAL: %s", ["DEST: %s"] = "CÉL: %s", ["Other: %s"] = "Másik: %s", ["Then set destination %s"] = "Utána állítsd be: cél %s", ["Closest route, some stops differ"] = "Legközelebbi útvonal, pár megálló más", ["Depot file does not fit this map"] = "A HOF nem ehhez a térképhez való", ["Nothing to enter for this trip"] = "Ehhez a járathoz nincs kód", ["Empty run, enter only the destination"] = "Üres menet, csak a célt írd be", ["No route fits, enter only the destination"] = "Nincs jó útvonal, csak a célt írd be", ["Line %s is not in the HOF, enter only the destination"] = "A(z) %s vonal nincs a HOF-ban, csak a célt írd be", ["IBIS trip briefing on / off"] = "IBIS járatinfó be / ki" },
    fr = { ["%s (entered: %.0f)"] = "%s (saisi : %.0f)", ["Driver no."] = "N° conducteur", ["Drucker login screen (confirm with Enter)"] = "Écran Drucker (valider avec Entrée)", ["Almex in this order: Pers.-Nr → PIN → Dienst"] = "Almex dans l'ordre : Pers.-Nr → PIN → Dienst", ["Driver ID: 9999   (no PIN)"] = "Driver ID: 9999   (sans PIN)", ["Just type 9999 and confirm"] = "Saisir 9999 et valider", ["IVU login screen: ID, then PIN"] = "Écran IVU : ID puis PIN", ["PIN: 1234   (no driver number)"] = "PIN: 1234   (sans n° conducteur)", ["Enter a 4 digit PIN"] = "Saisir un PIN à 4 chiffres", ["Free PIN: any 4 digits"] = "PIN libre : 4 chiffres au choix", ["For example 1234 or 0000"] = "Par exemple 1234 ou 0000", ["Only in the Almex variant (Farego has no login)"] = "Variante Almex seulement (Farego sans login)", ["No login needed"] = "Pas de connexion requise", ["3000P variant"] = "Variante 3000P", ["Free login (any number / OK)"] = "Connexion libre (nombre / OK)", ["No fixed PIN, just press OK"] = "Pas de PIN fixe, appuyer sur OK", ["Click the driver card (about 4 s, no PIN)"] = "Cliquer sur la carte (env. 4 s, sans PIN)", ["Opens by itself after the card is read"] = "S'ouvre après lecture de la carte", ["Service no."] = "N° de service", ["%s (auto detected)"] = "%s (détecté)", ["Click the driver card (no PIN)"] = "Cliquer sur la carte (sans PIN)", ["Driver no. + PIN needed (Drucker)"] = "N° conducteur + PIN requis (Drucker)", ["Almex Pers.-Nr + PIN needed"] = "Almex Pers.-Nr + PIN requis", ["Atron/IVU driver ID + PIN needed"] = "Atron/IVU ID + PIN requis", ["Ticket device"] = "Billettique", ["Driver no. + PIN login needed"] = "Connexion : n° conducteur + PIN", ["4 digit IBIS PIN needed"] = "PIN IBIS à 4 chiffres requis", ["Standard IBIS"] = "IBIS standard", ["Device is off, press its power button"] = "Appareil éteint, appuyer sur son bouton", ["Logged in"] = "Connecté", ["SEARCHING..."] = "RECHERCHE...", ["NO TRIP"] = "PAS DE COURSE", ["EXACT MATCH"] = "EXACT", ["CLOSE MATCH"] = "PROCHE", ["DESTINATION ONLY"] = "DESTINATION SEULE", ["NOT IN HOF"] = "ABSENT DU HOF", ["[I] Close (pinned)"] = "[I] Fermer (épinglé)", ["[I] Pin · hides when moving"] = "[I] Épingler · masqué en roulant", ["Waiting for HOF"] = "En attente du HOF", ["NEW TRIP"] = "NOUVELLE COURSE", ["MANUAL"] = "MANUEL", ["READY"] = "PRÊT", ["Device (%s): %s"] = "Appareil (%s) : %s", ["No active trip"] = "Aucune course active", ["Waiting for a trip"] = "En attente d'une course", ["Line %s"] = "Ligne %s", ["Trip"] = "Course", ["%s · searching the route..."] = "%s · recherche du parcours...", ["LINE: %s"] = "LIGNE : %s", ["ROUTE: %s"] = "PARCOURS : %s", ["DEST: %s"] = "DEST. : %s", ["Other: %s"] = "Autre : %s", ["Then set destination %s"] = "Puis entrer la destination %s", ["Closest route, some stops differ"] = "Parcours le plus proche, arrêts différents", ["Depot file does not fit this map"] = "Le HOF ne correspond pas à la carte", ["Nothing to enter for this trip"] = "Aucun code pour cette course", ["Empty run, enter only the destination"] = "Course à vide, entrer la destination", ["No route fits, enter only the destination"] = "Aucun parcours, entrer la destination", ["Line %s is not in the HOF, enter only the destination"] = "Ligne %s absente du HOF, entrer la destination", ["IBIS trip briefing on / off"] = "Infos course IBIS marche / arrêt" },
    ru = { ["Bus"] = "Автобус", ["%s (entered: %.0f)"] = "%s (введено: %.0f)", ["Driver no."] = "№ водителя", ["Drucker login screen (confirm with Enter)"] = "Вход Drucker (подтвердить Enter)", ["Almex in this order: Pers.-Nr → PIN → Dienst"] = "Almex по порядку: Pers.-Nr → PIN → Dienst", ["Driver ID: 9999   (no PIN)"] = "Driver ID: 9999   (без PIN)", ["Just type 9999 and confirm"] = "Введите 9999 и подтвердите", ["IVU login screen: ID, then PIN"] = "Вход IVU: ID, затем PIN", ["PIN: 1234   (no driver number)"] = "PIN: 1234   (без № водителя)", ["Enter a 4 digit PIN"] = "Введите PIN из 4 цифр", ["Free PIN: any 4 digits"] = "Свободный PIN: любые 4 цифры", ["For example 1234 or 0000"] = "Например 1234 или 0000", ["Only in the Almex variant (Farego has no login)"] = "Только вариант Almex (в Farego входа нет)", ["No login needed"] = "Вход не требуется", ["3000P variant"] = "Вариант 3000P", ["Free login (any number / OK)"] = "Свободный вход (число / OK)", ["No fixed PIN, just press OK"] = "Постоянного PIN нет, нажмите OK", ["Click the driver card (about 4 s, no PIN)"] = "Нажмите на карту водителя (ок. 4 с, без PIN)", ["Opens by itself after the card is read"] = "Откроется сам после чтения карты", ["Service no."] = "№ наряда", ["%s (auto detected)"] = "%s (определено)", ["Click the driver card (no PIN)"] = "Нажмите на карту водителя (без PIN)", ["Driver no. + PIN needed (Drucker)"] = "Нужен № водителя + PIN (Drucker)", ["Almex Pers.-Nr + PIN needed"] = "Нужен Almex Pers.-Nr + PIN", ["Atron/IVU driver ID + PIN needed"] = "Нужен Atron/IVU ID + PIN", ["Ticket device"] = "Билетный аппарат", ["Driver no. + PIN login needed"] = "Вход: № водителя + PIN", ["4 digit IBIS PIN needed"] = "Нужен PIN IBIS из 4 цифр", ["Standard IBIS"] = "Обычный IBIS", ["Device is off, press its power button"] = "Прибор выключен, нажмите его кнопку питания", ["Logged in"] = "Вход выполнен", ["SEARCHING..."] = "ПОИСК...", ["NO TRIP"] = "НЕТ РЕЙСА", ["EXACT MATCH"] = "ТОЧНО", ["CLOSE MATCH"] = "ПОХОЖЕ", ["DESTINATION ONLY"] = "ТОЛЬКО ЦЕЛЬ", ["NOT IN HOF"] = "НЕТ В HOF", ["[I] Close (pinned)"] = "[I] Закрыть (закреплено)", ["[I] Pin · hides when moving"] = "[I] Закрепить · скрывается в пути", ["Waiting for HOF"] = "Ожидание HOF", ["NEW TRIP"] = "НОВЫЙ РЕЙС", ["MANUAL"] = "ВРУЧНУЮ", ["READY"] = "ГОТОВ", ["Device (%s): %s"] = "Прибор (%s): %s", ["No active trip"] = "Нет активного рейса", ["Waiting for a trip"] = "Ожидание рейса", ["Line %s"] = "Линия %s", ["Trip"] = "Рейс", ["%s · searching the route..."] = "%s · поиск маршрута...", ["LINE: %s"] = "ЛИНИЯ: %s", ["ROUTE: %s"] = "МАРШРУТ: %s", ["DEST: %s"] = "ЦЕЛЬ: %s", ["Other: %s"] = "Другой: %s", ["Then set destination %s"] = "Затем введите цель %s", ["Closest route, some stops differ"] = "Ближайший маршрут, часть остановок другая", ["Depot file does not fit this map"] = "HOF не подходит к этой карте", ["Nothing to enter for this trip"] = "Для рейса нет кода", ["Empty run, enter only the destination"] = "Порожний рейс, введите только цель", ["No route fits, enter only the destination"] = "Нет маршрута, введите только цель", ["Line %s is not in the HOF, enter only the destination"] = "Линии %s нет в HOF, введите только цель", ["IBIS trip briefing on / off"] = "Инфо IBIS вкл. / выкл." },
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

  -- work per tick, keeps every step short
  CHUNK_TERMINI      = 120,
  CHUNK_STOPS_MAP    = 100,
  CHUNK_ROWS         = 50,
  CHUNK_RATE         = 100,
  CHUNK_CHECK        = 3,
  -- the table on disk
  CHUNK_PRINT        = 4000,   -- texts of the HOF looked at per tick
  CHUNK_READ         = 250,    -- lines read per tick
  CHUNK_SAVE         = 25,     -- lines written per step
  SAVE_WAIT          = 4,      -- ticks between two steps, nobody waits for it
  TABLES_MAX         = 8 * 1024 * 1024,   -- all tables together, the oldest go first
  MAX_DEEP_CANDS     = 24,
  MAX_NORM_CACHE     = 8192,
  ALT_MARGIN         = 5.0,    -- show the 2nd route if it is at most this much worse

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

  -- 3. the cockpit found the numbers in the files of the bus
  local q = ST.login_prof
  if q and q.file ~= str_lower(str_gsub(fpath or "", "\\", "/")) then q = nil end
  if q and q.var then
    local txt = T("Driver no.") .. ": " .. q.code
    local tour = q.service and ST.duty_meta and str_gsub(ST.duty_meta.tour or "", "%D", "") or ""
    tour = str_gsub(tour, "^0+", "")
    local tour_txt = #tour >= 2 and #tour <= 8 and T("Service no.") .. ": " .. tour or nil
    if tour_txt then txt = txt .. "   |   " .. tour_txt end
    return { needs_login = true, kind = "detected", device = T("%s (auto detected)", str_match(q.var, "^(%a+)_") or "IBIS"), primary = txt, var = q.var, code = tonumber(q.code), service = q.service, tour_txt = tour_txt }
  end
  if q and #q.list > 0 then
    local txt, vars = {}, {}
    for i, l in ipairs(q.list) do
      if #q.list == 1 then
        txt[1] = l.id and T("Driver no.") .. ": " .. l.id
        txt[#txt + 1] = l.pin and "PIN: " .. l.pin
      else                                               -- two devices, we cannot see which one is built in
        txt[i] = l.dev .. ": " .. (l.id or "") .. (l.id and l.pin and " / " or "") .. (l.pin and "PIN " .. l.pin or "")
      end
      if l.var then vars[#vars + 1] = { l.var, tonumber(l.want) } end
    end
    return { needs_login = true, kind = "detected", device = T("%s (auto detected)", #q.list == 1 and q.list[1].dev or "IBIS"), primary = tbl_concat(txt, "   |   "), vars = vars }
  end

  -- 4. unknown / new mods: quick probe of common var names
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
  if base == nil then return end
  -- some devices have their own power button and stay dark until it is pressed
  if read_bus_vars_safe({ "ibis_power" })["ibis_power"] == 0 then
    ST.login_info = { needs_login = true, kind = "off", device = base.device, primary = T("Device is off, press its power button"), note = nil }
    return
  end
  if not base.needs_login then ST.login_info = base return end
  if base.kind == "detected" then
    base = detect_ibis_login(ST.bus_file)
    ST.login_base = base
  end
  local pv = read_bus_vars_safe({ "Anmeldung_erfolgreich", "EVEND_anmelded" })
  local done = (pv["anmeldung_erfolgreich"] or 0) >= 0.5 or (pv["evend_anmelded"] or 0) >= 0.5
  for _, w in ipairs(base.vars or {}) do
    if read_bus_vars_safe({ w[1] })[str_lower(w[1])] == w[2] then done = true end
  end
  if base.var then
    local v = read_bus_vars_safe({ base.var, base.service })
    done = v[str_lower(base.var)] == base.code
    -- the device asks for the tour after the driver, keep that number until something is typed in
    if done and base.tour_txt and v[str_lower(base.service)] == 0 then
      ST.login_info = { needs_login = true, kind = "detected", device = base.device, primary = base.tour_txt, note = nil }
      return
    end
  end
  ST.login_info = done
    and { needs_login = false, kind = "none", device = base.device, primary = T("Logged in"), note = nil }
    or base
end

-- ---- part B: three small engines. 1 makes a clean table from the HOF, 2 finds the route in it, 3 checks it stop by stop ----
local MX = {}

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

-- one destination of the table
function MX.terminus(hc, rec)
  hc.termini[#hc.termini + 1] = rec
  local num = tonumber(rec.code_str)
  if num and not hc.term_by_code[num] then hc.term_by_code[num] = rec end
  if rec.identifier ~= "" and not hc.term_by_ident[rec.identifier] then hc.term_by_ident[rec.identifier] = rec end
  get_norm(rec.identifier) get_norm(rec.display)
end

-- words for a platform, "Stg. C1" and "Bussteig 5" are no part of the name
MX.PLATFORM = { stg = true, st = true, bstg = true, steig = true, bussteig = true, gleis = true, platform = true, stand = true,
  bay = true, peron = true, quai = true, stop = true, terminus = true, pos = true }

-- "Hauptbahnhof Stg. C1" and "Hauptbahnhof_12" -> "hauptbahnhof"
function MX.key(name)
  local toks = {}
  for w in str_gmatch(get_norm(name).f, "%S+") do toks[#toks + 1] = w end
  local n = #toks
  while n > 1 and (#toks[n] == 1 or str_find(toks[n], "%d") or MX.PLATFORM[toks[n]]) do n = n - 1 end
  return tbl_concat(toks, " ", 1, n)
end

-- trip names: "369_NSB4_ATB" -> "369 nsb atb"
function MX.name_key(name)
  return trim((str_gsub(get_norm(name).f, "(%a)%d+%f[^%w]", "%1")))
end

-- one id per place, all names the HOF knows for it end up here
function MX.place(hc, name)
  local id = hc.place_of[name]
  if id == nil then
    id = MX.key(name)
    id = hc.alias[id] or id
    hc.place_of[name] = id
    if not hc.ready then hc.order[#hc.order + 1] = name end       -- later ones are from the map, not from the HOF
  end
  return id
end

-- does this stop list belong to this route? ends at its terminus, starts at the first name of its description
function MX.belongs(hc, tr, list)
  if type(list) ~= "table" or #list == 0 then return 0 end
  local n, t = 0, hc.term_by_code[tonumber(tr.route) or -1]
  local first, last = list[1], list[#list]
  if t then
    local id = MX.place(hc, last)
    if last == t.stop or id == MX.place(hc, t.identifier) or id == MX.place(hc, t.display) or name_sim_rec(get_norm(last), get_norm(t.identifier)) >= 0.72 then n = n + 2 end
  end
  local from = split_desc_endpoints(tostring(tr.name or ""))
  if from and name_sim_rec(get_norm(from), get_norm(first)) >= 0.72 then n = n + 1 end
  return n
end

-- some HOFs forgot a stop list, then all lists after it sit one route too far. best[s]: score so far with s lists missing
function MX.align(hc, job, i, tr, lists)
  local w = job.walk
  local new, from = {}, {}
  for s = 0, w.miss do
    local take = w.best[s] and w.best[s] + MX.belongs(hc, tr, lists[i - s]) or nil
    local skip = s > 0 and w.best[s - 1] or nil
    if skip and (not take or skip > take) then new[s], from[s] = skip, true else new[s] = take end
  end
  w.best, w.from[i] = new, from
end

-- line in a form that can be compared: NE03 = ne3, 007 = 7
function MX.line_key(s)
  return (str_gsub(str_gsub(str_lower(tostring(s or "")), "[%s%._%-]", ""), "%f[%d]0+(%d)", "%1"))
end

-- one line of the table
function MX.row(hc, i, tr, stops, key)
  local code = trim(tostring(tr.code or ""))
  if not str_match(code, "^%d+$") then return nil end       -- the example block some HOFs start with
  local num  = tonumber(code)
  local name = trim(tostring(tr.name or ""))
  local line = trim(tostring(tr.line or ""))
  if str_find(str_upper(line), "^[X0]+$") then line = "" end
  local tnum = tonumber(tr.route)                           -- "route" is the code of the terminus, the game took the name from the old manual
  local term = tnum and hc.term_by_code[tnum] or nil
  local r = {
    index = i, num = num,
    linie_num = str_fmt("%d", num // 100), route_str = str_fmt("%02d", num % 100),     -- the device adds them: line * 100 + route
    line_field = line, line_key = MX.line_key(line), num_key = str_fmt("%d", num // 100),
    desc = name, desc_low = str_lower(name), name_key = key or MX.name_key(name),
    term = term, term_raw = trim(tostring(tr.route or "")), ziel_code = term and term.code_str or trim(tostring(tr.route or "")),
    stops = stops, ids = {}, uniq = 0,
  }
  r.from, r.to = split_desc_endpoints(name)
  local seen = {}
  for k = 1, #stops do
    local id = MX.place(hc, stops[k])
    r.ids[k] = id
    if id ~= "" and not seen[id] then
      seen[id], r.uniq = true, r.uniq + 1
      local at = hc.rows_at[id]
      if not at then at = {} hc.rows_at[id] = at end
      at[#at + 1] = #hc.rows + 1
    end
  end
  return r
end

-- 3 same line, 2 other spelling (SB30 = 30), 1 maybe (NE01 = 401), 0 not known, -1 other line
function MX.line_fit(info, r)
  if info.low == "" then return 0 end
  local k = MX.line_key(info.low)
  if k == r.line_key or k == r.num_key then return 3 end
  local d, rd = info.num_clean, str_match(r.line_key, "%d+") or r.num_key
  if d then
    if info.letters ~= "" and info.pat and str_find(r.desc_low, info.pat) then return 3 end
    if d == rd or d == r.num_key then return 2 end
    local all = str_match(info.low, "^%a+(%d%d+)$")        -- letters in front became one more digit
    if all and #rd == #all + 1 and str_sub(rd, -#all) == all then return 1 end
  end
  if r.line_key == "" and r.num_key == "0" then return 0 end
  return -1
end

-- terminus of the trip in the table: exact name first, like the game does it, then the closest one
function MX.ziel(hc, terminus, last_stop)
  if terminus ~= "" then
    local t = hc.term_by_ident[terminus]
    if t then return t, true end
  end
  local a, b = get_norm(terminus), get_norm(last_stop)
  local best, sim = nil, 0.0
  for i = 1, #hc.termini do
    local t = hc.termini[i]
    if not t.all_exit then
      local s = math_max(name_sim_rec(a, get_norm(t.identifier)), name_sim_rec(a, get_norm(t.display)), name_sim_rec(b, get_norm(t.identifier)) * 0.92)
      if s > sim then best, sim = t, s end
    end
  end
  -- a rare word of the terminus decides: "Perso BTHK - Hbf", last stop "Betriebshof Kranenburg" -> "Perso. Kranenburg".
  -- every word of the entry has to be in the terminus or the last stop
  if sim < 0.9 then
    if not hc.words then
      hc.words = {}
      for i = 1, #hc.termini do
        local seen = {}
        for _, w in ipairs(get_norm(hc.termini[i].identifier).toks) do
          if not seen[w] then seen[w], hc.words[w] = true, (hc.words[w] or 0) + 1 end
        end
      end
    end
    local in_a, in_b, pick, top = {}, {}, nil, 0.0
    for _, w in ipairs(a.toks) do in_a[w] = true end
    for _, w in ipairs(b.toks) do in_b[w] = true end
    for i = 1, #hc.termini do
      local t = hc.termini[i]
      local toks, rare, last, all, v = get_norm(t.identifier).toks, false, false, not t.all_exit, 0.0
      for _, w in ipairs(toks) do
        if not (in_a[w] or in_b[w]) then all = false break end
        if in_a[w] and not in_b[w] and #w >= 4 and hc.words[w] <= 4 then rare = true end
        if in_b[w] and not in_a[w] and #w >= 4 then last = true end
        v = v + 1.0 / hc.words[w]
      end
      if all and rare and last and v > top then pick, top = t, v end
    end
    if pick then return pick, false end
  end
  if sim >= 0.6 then return best, false end
  return nil, false
end

-- does the terminus of a row fit, 0..1
function MX.ziel_fit(job, r)
  if not r.term then return 0.0 end
  local v = job.zfit[r.term]
  if v == nil then
    v = 0.0
    if job.ziel and job.ziel.code_str == r.term.code_str then
      v = 1.0
    else
      for _, rec in ipairs({ job.term_rec, job.last_rec, job.ziel and get_norm(job.ziel.display) or nil }) do
        v = math_max(v, 0.97 * math_max(name_sim_rec(rec, get_norm(r.term.display)), name_sim_rec(rec, get_norm(r.term.identifier))))
      end
    end
    job.zfit[r.term] = v
  end
  return v
end

-- line label for the card: what to type, then the name in brackets. "0 (91.06B)": this HOF has no line in its codes
local function format_linie_label(row, duty_line)
  local base = row.linie_num
  local dl   = trim(tostring(duty_line or ""))
  if row.line_field ~= "" and MX.line_key(row.line_field) ~= base then
    return str_fmt("%s (%s)", base, row.line_field)
  elseif dl ~= "" and MX.line_key(dl) ~= base and (str_match(dl, "%a") or base == "0") and #dl <= 8 then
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
  -- the trips of one tour can have other lines, 91.06B in the tour of EXPRESS 91.06
  local name = trim(tostring(d.trip_name or ""))
  local key = tbl_concat({ line, tostring(d.tour), tostring(d.trip), name }, "|")
  if ST.own_key ~= key then
    ST.own_key, ST.own_line, ST.no_line, ST.near_line, ST.near_after = key, "", false, "", false
    local ok_t, all = pcall(omsi.duty.tour)
    local first = true
    for _, p in ipairs(ok_t and type(all) == "table" and type(all.trips) == "table" and all.trips or {}) do
      if trim(tostring(p.name or "")) == name and (first or p.number == d.trip) then first, ST.own_line = false, trim(tostring(p.line or "")) end
      -- "Monday - Thursday": the other trips have real lines, so this one is an empty run
      local own = trim(tostring(p.line or ""))
      if own ~= "" and own ~= line and not str_find(line, "%d") then ST.no_line = true end
      -- line an empty run belongs to: the trip after it, else the one before it
      local after = (tonumber(p.number) or 0) > (tonumber(d.trip) or 0)
      if own ~= "" and (not after or not ST.near_after) then ST.near_line, ST.near_after = own, after end
    end
  end
  if ST.own_line ~= "" then line = ST.own_line elseif ST.no_line then line = "" end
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
    near_line  = ST.near_line,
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
    m and (m.linie .. "|" .. m.route .. "|" .. m.ziel .. "|" .. (m.umlauf or "") .. "|" .. (m.origin or "") .. "|" .. (m.dest or "") .. "|" .. (m.alt or "") .. "|" .. (m.note and m.note() or "")) or "NO_DUTY",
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

    if m and m.note then
      children[#children + 1] = {
        type = "text", text = m.note(), size = 11, weight = "medium", color = CFG.COL_AMBER,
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
    if duty.low ~= "" and (duty.low == tr.line_key or duty.low == tr.num_key) then return duty end
    if trip.low ~= "" and (trip.low == tr.line_key or trip.low == tr.num_key) then trip_known = true end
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

-- ---- the table on disk: made once per HOF, read again later ----
-- the file is named after the content of the HOF, so every bus with the same HOF shares it and a new HOF gets a new table
MX.TABLE = "aegis_hof 1"          -- other number: old tables are thrown away
MX.DIR   = "hof/"
MX.BUILD = { print = true, read = true, termini = true, stops = true, align = true, rows = true }     -- steps that make the table

-- some HOFs have tabs inside a name, they would break the lines of the table
MX.PACK   = { ["\t"] = "\1", ["\r"] = "\2", ["\n"] = "\3" }
MX.UNPACK = { ["\1"] = "\t", ["\2"] = "\r", ["\3"] = "\n" }
function MX.pack(s) return (str_gsub(s or "", "[\t\r\n]", MX.PACK)) end
function MX.unpack(s) return str_find(s, "[\1-\3]") and (str_gsub(s, "[\1-\3]", MX.UNPACK)) or s end

function MX.files(fn, ...)
  if type(omsi.files) ~= "table" or type(omsi.files[fn]) ~= "function" then return nil end
  local ok, a = pcall(omsi.files[fn], ...)
  return ok and a or nil
end

-- number for the content of the HOF, a part of it per call
function MX.print(job)
  local raw, h, left = job.raw_hof, job.sum or 5381, CFG.CHUNK_PRINT
  local function add(s)
    s = tostring(s or "")
    local n = #s
    h = (h * 33 + n * 7 + 1) & 0xFFFFFFFF
    if n > 0 then
      local a, b, c, d = str_byte(s, 1), str_byte(s, n), str_byte(s, n // 2 + 1), str_byte(s, n // 4 + 1)
      h = (h * 33 + a + b * 257 + c * 65537 + d * 1048583) & 0xFFFFFFFF
    end
  end
  local lists = { raw.termini, raw.bus_stops, raw.info_trips, raw.info_busstop_lists }
  if job.part == nil then
    job.part = 1
    add(raw.name) add(raw.service_trip)
  end
  while job.part <= 4 and left > 0 do
    local list = type(lists[job.part]) == "table" and lists[job.part] or {}
    local e = list[job.cursor]
    if e == nil then
      add(#list)
      job.part, job.cursor = job.part + 1, 1
    else
      if type(e) ~= "table" then add(e)
      elseif job.part == 4 then
        for i = 1, #e do add(e[i]) end
        left = left - #e
      elseif job.part == 3 then
        add(e.code) add(e.name) add(e.route) add(e.line)
      else
        add(e.code) add(e.identifier) add(e.terminus_stop) add(e.all_exit)
        for i = 1, math_min(4, type(e.strings) == "table" and #e.strings or 0) do add(e.strings[i]) end
      end
      job.cursor, left = job.cursor + 1, left - 4
    end
  end
  job.sum = h
  if job.part <= 4 then return end
  -- all of it seen: is there a table?
  local slug = str_sub(str_gsub(get_norm(ST.hof_cache.name).f, "[^%w]+", "_"), 1, 32)
  ST.hof_cache.file = str_fmt("%s%s_%08x.txt", MX.DIR, slug ~= "" and slug or "hof", h)
  job.cursor, job.sum, job.part = 1, nil, nil
  local text = not job.no_read and MX.files("read", ST.hof_cache.file)
  if type(text) == "string" and str_sub(text, 1, #MX.TABLE + 1) == MX.TABLE .. "\n" and str_sub(text, -5) == "\nend\n" then
    job.text, job.pos, job.places, job.names, job.stage = text, #MX.TABLE + 2, {}, {}, "read"
  else
    job.stage = "termini"
  end
end

-- take a saved table in, some lines per call. false: something is wrong with it
function MX.read(job)
  local hc, text = ST.hof_cache, job.text
  for _ = 1, CFG.CHUNK_READ do
    local stop = str_find(text, "\n", job.pos, true)
    if not stop then return false end
    local line = str_sub(text, job.pos, stop - 1)
    job.pos = stop + 1
    local kind = str_sub(line, 1, 1)
    if line == "end" then
      hc.ready, hc.saved = true, true
      job.text, job.places, job.names, job.raw_hof = nil, nil, nil, nil
      job.stage, job.cursor = job.meta ~= nil and "find" or "done", 1
      MX.keep(hc.file, #text)
      return true
    elseif kind == "R" then
      local num, field, term, desc, key, list = str_match(line, "^R(%d+)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)$")
      if not num then return false end
      local stops = {}
      for n in str_gmatch(list, "%d+") do
        local s = job.names[tonumber(n)]
        if not s then return false end
        stops[#stops + 1] = s
      end
      hc.rows[#hc.rows + 1] = MX.row(hc, #hc.rows + 1, { code = num, line = MX.unpack(field), route = MX.unpack(term), name = MX.unpack(desc) }, stops, MX.unpack(key))
    elseif kind == "S" then
      local known, place, name = str_match(line, "^S([01])(%d+)\t(.*)$")
      local id = place and job.places[tonumber(place)]
      if not id then return false end
      name = MX.unpack(name)
      job.names[#job.names + 1] = name
      hc.place_of[name] = id
      if known == "1" then hc.known[name] = true end
    elseif kind == "P" then
      job.places[#job.places + 1] = MX.unpack(str_sub(line, 2))
    elseif kind == "A" then
      local place, key = str_match(line, "^A(%d+)\t(.*)$")
      local id = place and job.places[tonumber(place)]
      if not id then return false end
      hc.alias[MX.unpack(key)] = id
    elseif kind == "T" then
      local exit, code, ident, disp, last = str_match(line, "^T([01])(%-?%d*)\t([^\t]*)\t([^\t]*)\t([^\t]*)$")
      if not exit then return false end
      MX.terminus(hc, { code_str = code, identifier = MX.unpack(ident), display = MX.unpack(disp), stop = last ~= "" and MX.unpack(last) or nil, all_exit = exit == "1" })
    else
      return false
    end
  end
  return true
end

-- write the table, a few lines per call and only while there is nothing else to do
function MX.save(job)
  local hc, out, left = job.hc, job.out, CFG.CHUNK_SAVE
  local function put(...)
    out[#out + 1] = tbl_concat({ ... })
    left = left - 1
  end
  local function place(id)
    local n = job.place_no[id]
    if not n then
      n = job.places + 1
      job.places, job.place_no[id] = n, n
      put("P", MX.pack(id))
    end
    return n
  end
  while left > 0 do
    local i = job.i
    job.i = i + 1
    if job.part == 1 then
      local t = hc.termini[i]
      if t then put("T", t.all_exit and "1" or "0", t.code_str, "\t", MX.pack(t.identifier), "\t", MX.pack(t.display), "\t", MX.pack(t.stop)) else job.part, job.i = 2, 1 end
    elseif job.part == 2 then
      local s = hc.order[i]
      if s then
        local p = place(hc.place_of[s])
        job.name_no[s] = i
        put("S", hc.known[s] and "1" or "0", str_fmt("%d", p), "\t", MX.pack(s))
      else job.part, job.i = 3, 1 end
    elseif job.part == 3 then
      local a = hc.aliases[i]
      if a then
        local p = place(hc.alias[a])
        put("A", str_fmt("%d", p), "\t", MX.pack(a))
      else job.part, job.i = 4, 1 end
    else
      local r = hc.rows[i]
      if r then
        local no = {}
        for k = 1, #r.stops do no[k] = str_fmt("%d", job.name_no[r.stops[k]] or 0) end
        put("R", str_fmt("%d", r.num), "\t", MX.pack(r.line_field), "\t", MX.pack(r.term_raw), "\t", MX.pack(r.desc), "\t", MX.pack(r.name_key), "\t", tbl_concat(no, " "))
        left = left - #no // 8
      else
        ST.save = nil
        out[#out + 1] = "end\n"
        local text = tbl_concat(out, "\n")
        if MX.files("write", hc.file, text) == true then
          hc.saved = true
          MX.keep(hc.file, #text)
        end
        return
      end
    end
  end
end

-- list of the tables, the last used one on top. the oldest go when all of them together get too big
function MX.keep(file, size)
  local rest, sum, gone, first = {}, size, {}, nil
  for f, n in str_gmatch(MX.files("read", MX.DIR .. "list.txt") or "", "([%w_]+%.txt) (%d+)") do
    first = first or f
    if MX.DIR .. f ~= file then
      sum = sum + tonumber(n)
      if sum <= CFG.TABLES_MAX then rest[#rest + 1] = f .. " " .. n else gone[#gone + 1] = f end
    end
  end
  if first and MX.DIR .. first == file and #gone == 0 then return end
  for _, f in ipairs(gone) do MX.files("delete", MX.DIR .. f) end
  tbl_insert(rest, 1, str_fmt("%s %d", str_sub(file, #MX.DIR + 1), size))
  MX.files("write", MX.DIR .. "list.txt", tbl_concat(rest, "\n") .. "\n")
end

-- start a new job
local function start_match_job(meta, stops)
  ST.searching = true
  local old = ST.job
  if old and MX.BUILD[old.stage] and not ST.hof_dirty then
    old.meta, old.stops = meta, stops or {}        -- the table is on its way: go on with it
    return
  end
  local need_hof = ST.hof_dirty or (not (ST.hof_cache and ST.hof_cache.ready))
  ST.job = { stage = need_hof and "load_hof" or "find", cursor = 1, meta = meta, stops = stops or {}, cands = {}, zfit = {} }
end

-- engine 1: HOF -> clean table, a part of it per call
function MX.build(job)
  local hc, raw = ST.hof_cache, job.raw_hof
  if job.stage == "termini" then
    local list = type(raw.termini) == "table" and raw.termini or {}
    local last = math_min(#list, job.cursor + CFG.CHUNK_TERMINI - 1)
    for i = job.cursor, last do
      local t = list[i]
      if type(t) == "table" then
        local ident = tostring(t.identifier or "")
        local strs  = type(t.strings) == "table" and t.strings or {}
        local disp  = trim(strs[1] or "")
        if disp == "" then disp = trim(strs[2] or "") end
        if disp == "" then disp = ident end
        MX.terminus(hc, { code_str = t.code ~= nil and str_fmt("%d", math_floor(tonumber(t.code) or 0)) or "", identifier = ident, display = disp, stop = t.terminus_stop, all_exit = t.all_exit == true })
      end
    end
    job.cursor = last + 1
    if last >= #list then job.stage, job.cursor = "stops", 1 end
  elseif job.stage == "stops" then
    -- the map and the routes can use other names for a stop, the text on the display is the same
    local list = type(raw.bus_stops) == "table" and raw.bus_stops or {}
    local last = math_min(#list, job.cursor + CFG.CHUNK_STOPS_MAP - 1)
    for i = job.cursor, last do
      local b = list[i]
      if type(b) == "table" and type(b.identifier) == "string" and b.identifier ~= "" then
        hc.known[b.identifier] = true
        local own, id = MX.key(b.identifier), nil
        for _, s in ipairs(type(b.strings) == "table" and b.strings or {}) do
          if #str_gsub(s, "[^%a\128-\255]", "") >= 4 then id = MX.key(s) break end
        end
        if id == nil or id == "" then id = own end
        id = hc.alias[id] or id
        if not hc.alias[own] then
          hc.alias[own] = id
          if own ~= id then hc.aliases[#hc.aliases + 1] = own end
        end
        if not hc.place_of[b.identifier] then hc.order[#hc.order + 1] = b.identifier end
        hc.place_of[b.identifier] = id
      end
    end
    job.cursor = last + 1
    if last >= #list then
      local n = #(type(raw.info_trips) == "table" and raw.info_trips or {}) - #(type(raw.info_busstop_lists) == "table" and raw.info_busstop_lists or {})
      job.stage, job.cursor = "rows", 1
      if n > 0 and n <= 6 then job.stage, job.walk = "align", { miss = n, best = { [0] = 0 }, from = {} } end
    end
  elseif job.stage == "align" then
    local list, lists = raw.info_trips, raw.info_busstop_lists
    local last = math_min(#list, job.cursor + CFG.CHUNK_ROWS - 1)
    for i = job.cursor, last do MX.align(hc, job, i, list[i], lists) end
    job.cursor = last + 1
    if last >= #list then
      -- walk back and note which list belongs to which route
      local s, to = job.walk.miss, {}
      for i = #list, 1, -1 do
        if job.walk.from[i][s] then s = s - 1 else to[i] = i - s end
      end
      job.list_of, job.walk = to, nil
      job.stage, job.cursor = "rows", 1
    end
  else
    local list  = type(raw.info_trips) == "table" and raw.info_trips or {}
    local lists = type(raw.info_busstop_lists) == "table" and raw.info_busstop_lists or {}
    local last  = math_min(#list, job.cursor + CFG.CHUNK_ROWS - 1)
    for i = job.cursor, last do
      if type(list[i]) == "table" then
        local own = lists[job.list_of and (job.list_of[i] or 0) or i]
        hc.rows[#hc.rows + 1] = MX.row(hc, i, list[i], type(own) == "table" and own or {})
      end
    end
    job.cursor = last + 1
    if last >= #list then
      hc.ready    = true
      job.raw_hof = nil     -- let the gc free the raw data
      if hc.file then ST.save = { hc = hc, part = 1, i = 1, out = { MX.TABLE }, places = 0, place_no = {}, name_no = {}, wait = 0 } end
      job.stage, job.cursor = job.meta ~= nil and "find" or "done", 1
    end
  end
end

-- engine 2: the rows that could be this trip, a part of the table per call
function MX.find(job)
  local hc, meta, stops = ST.hof_cache, job.meta, job.stops
  if job.stage == "find" then
    local last = #stops > 0 and stops[#stops] or ""
    job.line_info = pick_line_info(meta, hc.rows)
    job.empty     = job.line_info.low == ""
    job.near      = build_line_info(job.empty and meta.near_line or "")
    job.orig_rec, job.term_rec, job.last_rec = get_norm(meta.origin or ""), get_norm(meta.terminus or ""), get_norm(last)
    job.ziel      = MX.ziel(hc, meta.terminus or "", last)
    job.name_key  = MX.name_key(meta.trip_name or "")
    -- "Betriebsfahrt" says nothing about the way
    job.generic   = job.empty or (job.ziel ~= nil and (job.ziel.all_exit or get_norm(job.ziel.display).f == hc.service))
    job.ids, job.known, job.hits, job.uniq = {}, 0, {}, 0
    local seen = {}
    for k = 1, #stops do
      local id = MX.place(hc, stops[k])
      job.ids[k] = id
      if hc.known[stops[k]] then job.known = job.known + 1 end
      if id ~= "" and not seen[id] then
        seen[id], job.uniq = true, job.uniq + 1
        for _, r in ipairs(hc.rows_at[id] or {}) do job.hits[r] = (job.hits[r] or 0) + 1 end
      end
    end
    job.stage, job.cursor = "rate", 1
    return
  end
  local last = math_min(#hc.rows, job.cursor + CFG.CHUNK_RATE - 1)
  for i = job.cursor, last do
    local r = hc.rows[i]
    local c = { row = r, line = MX.line_fit(job.line_info, r) }
    c.share = (job.uniq > 1 and r.uniq > 1) and 2 * (job.hits[i] or 0) / (job.uniq + r.uniq) or 0.0
    c.name  = job.name_key ~= "" and r.name_key == job.name_key
    c.run   = 0
    if job.generic and r.uniq < 2 then
      -- "1299 Betriebsfahrt": the empty run of line 12
      local what = get_norm(r.desc).f
      if (what == hc.service or (job.ziel and what == get_norm(job.ziel.display).f)) and MX.ziel_fit(job, r) >= 0.95 then
        c.run = math_max(c.line, MX.line_fit(job.near, r))
      end
    end
    if c.line >= 2 then job.line_known = true end
    if c.share >= 0.35 or c.name or c.line >= 1 or c.run >= 2 then
      c.ziel = MX.ziel_fit(job, r)
      c.base = 40 * c.share + 16 * c.ziel + 7 * c.line + (c.name and 25 or 0) + (c.run >= 2 and 20 + c.run or 0)
      job.cands[#job.cands + 1] = c
    end
  end
  job.cursor = last + 1
  if last < #hc.rows then return end
  tbl_sort(job.cands, function(a, b)
    if a.base ~= b.base then return a.base > b.base end
    return a.row.index < b.row.index
  end)
  for k = CFG.MAX_DEEP_CANDS + 1, #job.cands do job.cands[k] = nil end
  job.stage, job.cursor = "check", 1
end

-- same place?
function MX.same(ida, namea, idb, nameb)
  if ida == idb and ida ~= "" then return true end
  return name_sim_rec(get_norm(namea), get_norm(nameb)) >= 0.72
end

-- engine 3: first stop, last stop and all stops between them, in the right order
function MX.check(job, c)
  local r, ids, stops = c.row, job.ids, job.stops
  local nd, nh = #stops, #r.stops
  c.first = r.from ~= nil and name_sim_rec(job.orig_rec, get_norm(r.from)) >= 0.72
  c.last  = c.ziel >= 0.9
  c.blind = nd < 2 or nh < 2
  if c.blind and c.ziel < 0.9 and r.to then
    c.ziel = math_max(c.ziel, 0.85 * math_max(name_sim_rec(job.term_rec, get_norm(r.to)), name_sim_rec(job.last_rec, get_norm(r.to))))
  end
  c.order = 0.0
  if not c.blind then
    c.first = MX.same(ids[1], stops[1], r.ids[1], r.stops[1])
    c.end_ok = MX.same(ids[nd], stops[nd], r.ids[nh], r.stops[nh])
    if job.generic and c.line < 3 then c.last = c.end_ok else c.last = c.last or c.end_ok end
    local pos, hit = 1, 0
    for i = 1, nd do
      local at = nil
      for j = pos, nh do
        if ids[i] == r.ids[j] and ids[i] ~= "" then at = j break end
      end
      -- a wrong jump forward would lose the rest, so only a near one counts for a stop that is only similar
      if at == nil or at > pos + 3 then
        for j = pos, math_min(nh, pos + 2) do
          if name_sim_rec(get_norm(stops[i]), get_norm(r.stops[j])) >= 0.72 then at = j break end
        end
      end
      if at then hit, pos = hit + 1, at + 1 end
      if pos > nh then break end
    end
    c.order = 2 * hit / (nd + nh)
  end
  c.score = 40 * c.order + (c.first and 12 or 0) + (c.end_ok and 6 or 0) + 16 * c.ziel + 7 * c.line
    + (c.name and 25 or 0) + (c.run >= 2 and 20 + c.run or 0)
  -- line in the code and in its own field do not fit together ("936913" for 369): the plain one is better to type
  if r.line_key ~= "" and r.line_key ~= r.num_key then c.score = c.score - 1.5 end

  local ends = c.first and c.last
  local generic = job.generic and c.line < 3
  if c.run >= 2 then c.ok = "NEAR"
  elseif c.blind then
    if c.name or (c.line == 3 and c.ziel >= 1.0) then c.ok = "EXACT"
    elseif not generic and ((c.line >= 2 and c.last) or (c.line == 3 and c.ziel >= 0.7)) then c.ok = "NEAR" end
  elseif c.order >= 0.8 and ends and c.line >= 0 then c.ok = "EXACT"
  elseif c.name and c.line >= 0 and c.order >= 0.3 then c.ok = "NEAR"
  elseif generic then
    if c.order >= 0.6 and ends and c.line >= 0 then c.ok = "NEAR" end
  elseif c.order >= 0.5 and (c.last or c.order >= 0.75) and c.line >= 0 then c.ok = "NEAR"
  elseif c.order >= 0.7 and ends and c.ziel >= 0.7 then c.ok = "NEAR"      -- other line, but the same way from start to end
  elseif c.line >= 1 and c.last and (c.first or c.order >= 0.2) then c.ok = "NEAR"
  elseif c.line == 3 and c.order >= 0.4 then c.ok = "NEAR" end             -- only a part of the way fits
end

-- pick the winner, or say what to do without one
local function finalize_match_job(job)
  local hc, meta = ST.hof_cache, job.meta
  local line = job.line_info and not job.empty and job.line_info.raw or ""
  local best, second = nil, nil
  for _, c in ipairs(job.cands) do
    -- a route of the own line always wins against one of another line
    if c.ok and c.line >= 1 then c.score = c.score + 100 end
    if c.ok and (not best or c.score > best.score) then best = c end
  end
  for _, c in ipairs(job.cands) do
    if c.ok and c ~= best and best.score - c.score <= CFG.ALT_MARGIN and (not second or c.score > second.score)
      and c.row.num ~= best.row.num then second = c end
  end

  -- note: what to do, in the language of the moment
  local ziel = job.ziel
  local res = {
    quality = ziel and "ZIEL_ONLY" or "NONE",
    linie   = line ~= "" and line or "-", route = "--", ziel = ziel and ziel.code_str or "--",
    umlauf  = meta.tour, origin = meta.origin or "", dest = meta.terminus ~= "" and meta.terminus or (ziel and ziel.display) or "",
    score   = 0.0,
  }
  if best then
    local r = best.row
    res.quality, res.score = best.ok, best.score
    res.linie, res.route = format_linie_label(r, line), r.route_str
    if r.ziel_code ~= "" and (best.last or not ziel) then res.ziel = r.ziel_code end
    if second then
      res.alt = str_fmt(--[[keep]] "%s / %s / Ziel %s", format_linie_label(second.row, line), second.row.route_str, second.row.ziel_code ~= "" and second.row.ziel_code or "-")
    end
    if not best.last and ziel and ziel.code_str ~= r.ziel_code then
      res.note = function() return T("Then set destination %s", ziel.code_str) end
    elseif best.ok == "NEAR" and best.run < 2 then
      res.note = function() return T("Closest route, some stops differ") end
    end
  elseif hc and hc.ready then
    if not ziel and #job.stops > 2 and job.known == 0 then
      res.note = function() return T("Depot file does not fit this map") end
    elseif not ziel then
      res.note = function() return T("Nothing to enter for this trip") end
    elseif job.empty then
      res.note = function() return T("Empty run, enter only the destination") end
    elseif job.line_known then
      res.note = function() return T("No route fits, enter only the destination") end
    else
      res.note = function() return T("Line %s is not in the HOF, enter only the destination", line) end
    end
  end

  ST.match_res = res
  ST.searching = false
  ST.job       = nil
  if ST.vis_mode ~= "hidden" then render_panel(true) end
end

-- do the next step
local function step_match_job()
  local job = ST.job
  if not job then return end
  if (job.wait or 0) > 0 then
    job.wait = job.wait - 1
    return
  end

  if job.stage == "load_hof" then
    local ok, h = pcall(function() return omsi.hof.get() end)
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
      job.stage = job.meta ~= nil and "find" or "done"
      return
    end
    clear_norm_cache()
    ST.hof_path = hpath
    ST.hof_cache = {
      path = hpath, name = tostring(h.name or ""), ready = false, service = get_norm(tostring(h.service_trip or "")).f,
      termini = {}, term_by_code = {}, term_by_ident = {},     -- destinations
      known = {}, alias = {}, place_of = {},                   -- stops
      order = {}, aliases = {},                                -- the same in a fixed order, to save them
      rows = {}, rows_at = {},                                 -- routes, and which rows call at a place
    }
    job.raw_hof, job.stage, job.cursor = h, type(omsi.files) == "table" and "print" or "termini", 1
  elseif job.stage == "print" then
    MX.print(job)
  elseif job.stage == "read" then
    if not MX.read(job) then
      -- broken table: make a new one
      MX.files("delete", ST.hof_cache.file)
      ST.hof_dirty, ST.hof_cache = true, nil
      job.stage, job.no_read = "load_hof", true
    end
  elseif job.stage == "find" or job.stage == "rate" then
    MX.find(job)
  elseif job.stage == "check" then
    local last = math_min(#job.cands, job.cursor + CFG.CHUNK_CHECK - 1)
    for i = job.cursor, last do MX.check(job, job.cands[i]) end
    job.cursor = last + 1
    if last >= #job.cands then finalize_match_job(job) end
  elseif job.stage == "done" then
    ST.searching = false
    ST.job = nil
    if ST.vis_mode ~= "hidden" then render_panel(true) end
  else
    MX.build(job)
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
    if ST.job and MX.BUILD[ST.job.stage] then ST.job.meta = nil elseif ST.job and ST.job.meta ~= nil then ST.job = nil end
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
    ST.job = { stage = "load_hof", cursor = 1, meta = nil, stops = {}, cands = {}, zfit = {} }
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
  elseif ST.save then
    ST.save.wait = ST.save.wait + 1
    if ST.save.wait >= CFG.SAVE_WAIT then
      ST.save.wait = 0
      MX.save(ST.save)
    end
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
    hint = m and m.note and m.note() or nil,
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
      if topic == "veh_profile" and type(data) == "table" and type(data.file) == "string" then
        local l = type(data.login) == "table" and data.login or nil
        local old = ST.login_prof
        local list = {}
        for _, d in ipairs(type(data.logins) == "table" and data.logins or {}) do
          if type(d) == "table" and type(d.dev) == "string" and (tonumber(d.id) or tonumber(d.pin)) then list[#list + 1] = d end
        end
        local has = l and type(l.var) == "string" and tonumber(l.code)
        ST.login_prof = (has or #list > 0) and { file = str_lower((str_gsub(data.file, "\\", "/"))), list = list, var = has and l.var or nil, code = has and tostring(l.code) or nil, service = has and l.service or nil } or nil
        if ST.in_bus and (old and old.file) ~= (ST.login_prof and ST.login_prof.file) then
          ST.login_base = detect_ibis_login(ST.bus_file)
          ST.login_info = ST.login_base
          refresh_login()
          render_panel(false)
        end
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
