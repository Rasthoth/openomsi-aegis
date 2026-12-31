-- aegis_settings.lua - one menu for all AEGIS plugins: language, keys, connections, web map address
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Copyright (C) 2026 Rasthoth
-- key: Alt+L opens/closes it, there is also a line in the pause menu
-- every plugin gets the language as an "aegis_lang" message, on change and every 2 s
-- they answer with "aegis_state" so the menu can show what is running
-- the keys go out as "aegis_hotkeys", the plugins answer with their list of actions, so nothing is listed here
-- a new key is checked against the other AEGIS keys, the keys of the game and the bus, the fixed keys of openOMSI
-- and the other plugins (aegis_cockpit.exe looks into their files)
-- permissions: ui, storage

-- lang:begin (made by tools/build_lang.py, edit lang/strings.txt instead)
local I18N = { cur = "en", list = { "en", "tr", "de", "pl", "cs", "hu", "fr", "ru" }, name = { en = "English", tr = "Türkçe", de = "Deutsch", pl = "Polski", cs = "Čeština", hu = "Magyar", fr = "Français", ru = "Русский" },
  dec = { en = ".", tr = ",", de = ",", pl = ",", cs = ",", hu = ",", fr = ",", ru = "," },
  game = { ENG = "en", TUR = "tr", DEU = "de", GER = "de", POL = "pl", CZE = "cs", CES = "cs", HUN = "hu", FRA = "fr", FRE = "fr", RUS = "ru" },
  t = {
    tr = { ["AEGIS language and settings"] = "AEGIS dil ve ayarlar", ["Game / bus"] = "Oyun / otobüs", ["Plugin"] = "Eklenti", ["1 AEGIS key is also used elsewhere. Menu: %s"] = "1 AEGIS tuşu başka yerde de kullanılıyor. Menü: %s", ["%d AEGIS keys are also used elsewhere. Menu: %s"] = "%d AEGIS tuşu başka yerde de kullanılıyor. Menü: %s", ["Keys"] = "Tuşlar", ["Running"] = "Çalışıyor", ["Not running"] = "Çalışmıyor", ["Settings"] = "Ayarlar", ["Language"] = "Dil", ["Same as the game"] = "Oyunla aynı", ["Applies to all AEGIS plugins at once"] = "Bütün AEGIS eklentilerinde hemen değişir", ["Driver assistants"] = "Sürüş asistanları", ["Warning sounds"] = "Uyarı sesleri", ["1 key is used twice"] = "1 tuş çakışıyor", ["%d keys are used twice"] = "%d tuş çakışıyor", ["All shortcuts: %s"] = "Bütün kısayollar: %s", ["All warning sounds are off"] = "Bütün uyarı sesleri kapalı", ["Connections"] = "Bağlantılar", ["Cockpit"] = "Kokpit", ["Music"] = "Müzik", ["Web map"] = "Web haritası", ["Start start_dispatch.bat for the web map and the voice"] = "Web haritası ve sesli telsiz için start_dispatch.bat'ı çalıştır", ["%s is already used"] = "%s zaten kullanılıyor", ["Both would react to this key."] = "Bu tuşa ikisi birden tepki verir.", ["Other key"] = "Başka tuş", ["Use it anyway"] = "Yine de kullan", ["Cancel"] = "Vazgeç", ["Press the new key, Esc cancels"] = "Yeni tuşa bas, Esc vazgeçer", ["Hold Ctrl, Shift or Alt for a combination. The game hears the key too."] = "Birleşik tuş için Ctrl, Shift ya da Alt'ı basılı tut. Tuşu oyun da duyar.", ["Default: %s"] = "Varsayılan: %s", ["No key"] = "Tuş yok", ["Back"] = "Geri", ["These plugins are not running"] = "Bu eklentiler çalışmıyor", ["Yellow keys are used twice. Click one to see where."] = "Sarı tuşlar çakışıyor. Nerede olduğunu görmek için tıkla.", ["Click a key to change it."] = "Değiştirmek için bir tuşa tıkla.", ["The game does not tell its keys, only the others are checked."] = "Oyun kendi tuşlarını vermedi, yalnızca diğerleri denetleniyor.", ["Other plugins are not checked, the cockpit is not running."] = "Diğer eklentiler denetlenmedi, kokpit çalışmıyor.", ["Reset all keys"] = "Bütün tuşları sıfırla", ["Silent: the picture stays, only the sound is off."] = "Sessiz: Görüntü kalır, yalnızca ses kapanır.", ["Without cockpit: a warning over the road while the cockpit is switched off."] = "Kokpit kapalıyken: Uyarı yolun üstünde çıkar.", ["Keys for these"] = "Bunların tuşları", ["On"] = "Açık", ["Off"] = "Kapalı", ["All warning sounds"] = "Bütün uyarı sesleri", ["Only the sound goes, the picture of the warning stays. Click a key to change it."] = "Yalnızca ses kapanır, uyarının görüntüsü kalır. Değiştirmek için tuşa tıkla.", ["The sounds of the assistants are on their own page."] = "Asistanların sesleri kendi sayfasında.", ["Cockpit and dispatch radio"] = "Kokpit ve telsiz", ["Climate control"] = "İklimlendirme", ["Radio and music"] = "Radyo ve müzik", ["Game menu"] = "Oyun menüsü", ["Fullscreen on / off"] = "Tam ekran aç / kapat", ["Closes the game"] = "Oyunu kapatır", ["Switches the window"] = "Pencere değiştirir", ["Quick save"] = "Hızlı kayıt", ["Save the situation"] = "Durumu kaydet", ["Pause"] = "Duraklat", ["Hide the interface"] = "Arayüzü gizle", ["Start the bus"] = "Otobüsü çalıştır", ["Navigator"] = "Navigasyon", ["City map"] = "Şehir haritası", ["Information bar"] = "Bilgi çubuğu", ["Timetable"] = "Sefer tarifesi", ["Mirror panels"] = "Ayna panelleri", ["Mouse steering"] = "Fareyle direksiyon", ["Get up / leave the bus"] = "Kalk / otobüsten in", ["Sit down"] = "Otur", ["Flashlight"] = "El feneri", ["Voice chat"] = "Sesli sohbet", ["Chat"] = "Sohbet", ["Developer tools"] = "Geliştirici araçları", ["Driving with W A S D"] = "W A S D ile sürüş", ["Language and settings menu"] = "Dil ve ayar menüsü" },
    de = { ["AEGIS language and settings"] = "AEGIS Sprache und Einstellungen", ["Game / bus"] = "Spiel / Bus", ["1 AEGIS key is also used elsewhere. Menu: %s"] = "1 AEGIS-Taste ist auch anderswo belegt. Menü: %s", ["%d AEGIS keys are also used elsewhere. Menu: %s"] = "%d AEGIS-Tasten sind auch anderswo belegt. Menü: %s", ["Keys"] = "Tasten", ["Running"] = "Läuft", ["Not running"] = "Läuft nicht", ["Settings"] = "Einstellungen", ["Language"] = "Sprache", ["Same as the game"] = "Wie im Spiel", ["Applies to all AEGIS plugins at once"] = "Gilt sofort für alle AEGIS-Plugins", ["Driver assistants"] = "Fahrassistenten", ["Warning sounds"] = "Warntöne", ["1 key is used twice"] = "1 Taste ist doppelt belegt", ["%d keys are used twice"] = "%d Tasten sind doppelt belegt", ["All shortcuts: %s"] = "Alle Tastenkürzel: %s", ["All warning sounds are off"] = "Alle Warntöne sind aus", ["Connections"] = "Verbindungen", ["Music"] = "Musik", ["Web map"] = "Web-Karte", ["Start start_dispatch.bat for the web map and the voice"] = "Für Web-Karte und Sprache start_dispatch.bat starten", ["%s is already used"] = "%s ist schon belegt", ["Both would react to this key."] = "Beide würden auf diese Taste reagieren.", ["Other key"] = "Andere Taste", ["Use it anyway"] = "Trotzdem", ["Cancel"] = "Abbrechen", ["Press the new key, Esc cancels"] = "Neue Taste drücken, Esc bricht ab", ["Hold Ctrl, Shift or Alt for a combination. The game hears the key too."] = "Für Kombinationen Strg, Umschalt oder Alt halten. Das Spiel hört die Taste auch.", ["Default: %s"] = "Standard: %s", ["No key"] = "Keine Taste", ["Back"] = "Zurück", ["These plugins are not running"] = "Diese Plugins laufen nicht", ["Yellow keys are used twice. Click one to see where."] = "Gelbe Tasten sind doppelt belegt. Klicken zeigt wo.", ["Click a key to change it."] = "Zum Ändern eine Taste anklicken.", ["The game does not tell its keys, only the others are checked."] = "Das Spiel nennt seine Tasten nicht, nur die anderen werden geprüft.", ["Other plugins are not checked, the cockpit is not running."] = "Andere Plugins werden nicht geprüft, das Cockpit läuft nicht.", ["Reset all keys"] = "Alle Tasten zurücksetzen", ["Silent: the picture stays, only the sound is off."] = "Stumm: Das Bild bleibt, nur der Ton ist aus.", ["Without cockpit: a warning over the road while the cockpit is switched off."] = "Ohne Cockpit: Warnung über der Straße, solange das Cockpit aus ist.", ["Keys for these"] = "Tasten dafür", ["On"] = "An", ["Off"] = "Aus", ["All warning sounds"] = "Alle Warntöne", ["Only the sound goes, the picture of the warning stays. Click a key to change it."] = "Nur der Ton geht aus, das Bild der Warnung bleibt. Zum Ändern auf eine Taste klicken.", ["The sounds of the assistants are on their own page."] = "Die Töne der Assistenten sind auf ihrer eigenen Seite.", ["Cockpit and dispatch radio"] = "Cockpit und Funk", ["Climate control"] = "Klimatisierung", ["Radio and music"] = "Radio und Musik", ["Game menu"] = "Spielmenü", ["Fullscreen on / off"] = "Vollbild ein / aus", ["Closes the game"] = "Schließt das Spiel", ["Switches the window"] = "Wechselt das Fenster", ["Quick save"] = "Schnellspeichern", ["Save the situation"] = "Situation speichern", ["Hide the interface"] = "Oberfläche ausblenden", ["Start the bus"] = "Bus starten", ["City map"] = "Stadtplan", ["Information bar"] = "Infoleiste", ["Timetable"] = "Fahrplan", ["Mirror panels"] = "Spiegelfenster", ["Mouse steering"] = "Maussteuerung", ["Get up / leave the bus"] = "Aufstehen / aussteigen", ["Sit down"] = "Hinsetzen", ["Flashlight"] = "Taschenlampe", ["Voice chat"] = "Sprachchat", ["Developer tools"] = "Entwicklerwerkzeuge", ["Driving with W A S D"] = "Fahren mit W A S D", ["Language and settings menu"] = "Sprache und Einstellungen" },
    pl = { ["AEGIS language and settings"] = "AEGIS język i ustawienia", ["Game / bus"] = "Gra / autobus", ["Plugin"] = "Wtyczka", ["1 AEGIS key is also used elsewhere. Menu: %s"] = "1 klawisz AEGIS jest użyty też gdzie indziej. Menu: %s", ["%d AEGIS keys are also used elsewhere. Menu: %s"] = "Klawisze AEGIS użyte też gdzie indziej: %d. Menu: %s", ["Keys"] = "Klawisze", ["Running"] = "Działa", ["Not running"] = "Nie działa", ["Settings"] = "Ustawienia", ["Language"] = "Język", ["Same as the game"] = "Jak w grze", ["Applies to all AEGIS plugins at once"] = "Działa od razu we wszystkich wtyczkach AEGIS", ["Driver assistants"] = "Asystenci jazdy", ["Warning sounds"] = "Dźwięki ostrzeżeń", ["1 key is used twice"] = "1 klawisz użyty podwójnie", ["%d keys are used twice"] = "Klawisze użyte podwójnie: %d", ["All shortcuts: %s"] = "Wszystkie skróty: %s", ["All warning sounds are off"] = "Wszystkie dźwięki ostrzeżeń są wyłączone", ["Connections"] = "Połączenia", ["Cockpit"] = "Kokpit", ["Music"] = "Muzyka", ["Web map"] = "Mapa w przeglądarce", ["Start start_dispatch.bat for the web map and the voice"] = "Mapa i głos: uruchom start_dispatch.bat", ["%s is already used"] = "%s jest już zajęty", ["Both would react to this key."] = "Oba zareagują na ten klawisz.", ["Other key"] = "Inny klawisz", ["Use it anyway"] = "Użyj mimo to", ["Cancel"] = "Anuluj", ["Press the new key, Esc cancels"] = "Naciśnij nowy klawisz, Esc anuluje", ["Hold Ctrl, Shift or Alt for a combination. The game hears the key too."] = "Przytrzymaj Ctrl, Shift lub Alt. Gra też słyszy ten klawisz.", ["Default: %s"] = "Domyślny: %s", ["No key"] = "Brak", ["Back"] = "Wstecz", ["These plugins are not running"] = "Te wtyczki nie działają", ["Yellow keys are used twice. Click one to see where."] = "Żółte klawisze są zajęte podwójnie. Kliknij, aby zobaczyć gdzie.", ["Click a key to change it."] = "Kliknij klawisz, aby go zmienić.", ["The game does not tell its keys, only the others are checked."] = "Gra nie podaje swoich klawiszy, sprawdzane są tylko inne.", ["Other plugins are not checked, the cockpit is not running."] = "Inne wtyczki nie są sprawdzane, kokpit nie działa.", ["Reset all keys"] = "Resetuj wszystkie klawisze", ["Silent: the picture stays, only the sound is off."] = "Bez dźwięku: obraz zostaje, wyłączony jest tylko dźwięk.", ["Without cockpit: a warning over the road while the cockpit is switched off."] = "Bez kokpitu: ostrzeżenie nad drogą, gdy kokpit jest wyłączony.", ["Keys for these"] = "Klawisze do nich", ["On"] = "Wł.", ["Off"] = "Wył.", ["All warning sounds"] = "Wszystkie dźwięki ostrzeżeń", ["Only the sound goes, the picture of the warning stays. Click a key to change it."] = "Wyłącza się tylko dźwięk, obraz ostrzeżenia zostaje. Kliknij klawisz, aby go zmienić.", ["The sounds of the assistants are on their own page."] = "Dźwięki asystentów są na ich własnej stronie.", ["Cockpit and dispatch radio"] = "Kokpit i radiotelefon", ["Climate control"] = "Klimatyzacja", ["Radio and music"] = "Radio i muzyka", ["Game menu"] = "Menu gry", ["Fullscreen on / off"] = "Pełny ekran wł. / wył.", ["Closes the game"] = "Zamyka grę", ["Switches the window"] = "Przełącza okno", ["Quick save"] = "Szybki zapis", ["Save the situation"] = "Zapisz sytuację", ["Pause"] = "Pauza", ["Hide the interface"] = "Ukryj interfejs", ["Start the bus"] = "Uruchom autobus", ["Navigator"] = "Nawigator", ["City map"] = "Mapa miasta", ["Information bar"] = "Pasek informacji", ["Timetable"] = "Rozkład jazdy", ["Mirror panels"] = "Panele lusterek", ["Mouse steering"] = "Sterowanie myszą", ["Get up / leave the bus"] = "Wstań / wysiądź", ["Sit down"] = "Usiądź", ["Flashlight"] = "Latarka", ["Voice chat"] = "Czat głosowy", ["Chat"] = "Czat", ["Developer tools"] = "Narzędzia deweloperskie", ["Driving with W A S D"] = "Jazda klawiszami W A S D", ["Language and settings menu"] = "Język i ustawienia" },
    cs = { ["AEGIS language and settings"] = "AEGIS jazyk a nastavení", ["Game / bus"] = "Hra / autobus", ["1 AEGIS key is also used elsewhere. Menu: %s"] = "1 klávesa AEGIS je použitá i jinde. Menu: %s", ["%d AEGIS keys are also used elsewhere. Menu: %s"] = "Klávesy AEGIS použité i jinde: %d. Menu: %s", ["Keys"] = "Klávesy", ["Running"] = "Běží", ["Not running"] = "Neběží", ["Settings"] = "Nastavení", ["Language"] = "Jazyk", ["Same as the game"] = "Jako ve hře", ["Applies to all AEGIS plugins at once"] = "Platí ihned pro všechny pluginy AEGIS", ["Driver assistants"] = "Asistenti řízení", ["Warning sounds"] = "Varovné zvuky", ["1 key is used twice"] = "1 klávesa použitá dvakrát", ["%d keys are used twice"] = "Klávesy použité dvakrát: %d", ["All shortcuts: %s"] = "Všechny zkratky: %s", ["All warning sounds are off"] = "Všechny varovné zvuky jsou vypnuté", ["Connections"] = "Připojení", ["Cockpit"] = "Kokpit", ["Music"] = "Hudba", ["Web map"] = "Webová mapa", ["Start start_dispatch.bat for the web map and the voice"] = "Mapa a hlas: spusťte start_dispatch.bat", ["%s is already used"] = "%s je již použito", ["Both would react to this key."] = "Na tuto klávesu by reagovalo obojí.", ["Other key"] = "Jiná klávesa", ["Use it anyway"] = "Přesto použít", ["Cancel"] = "Zrušit", ["Press the new key, Esc cancels"] = "Stiskněte novou klávesu, Esc zruší", ["Hold Ctrl, Shift or Alt for a combination. The game hears the key too."] = "Pro kombinaci držte Ctrl, Shift nebo Alt. Hra klávesu také slyší.", ["Default: %s"] = "Výchozí: %s", ["No key"] = "Žádná", ["Back"] = "Zpět", ["These plugins are not running"] = "Tyto pluginy neběží", ["Yellow keys are used twice. Click one to see where."] = "Žluté klávesy jsou použité dvakrát. Kliknutím zjistíte kde.", ["Click a key to change it."] = "Kliknutím klávesu změníte.", ["The game does not tell its keys, only the others are checked."] = "Hra své klávesy nesdělila, kontrolují se jen ostatní.", ["Other plugins are not checked, the cockpit is not running."] = "Ostatní pluginy se nekontrolují, kokpit neběží.", ["Reset all keys"] = "Obnovit všechny klávesy", ["Silent: the picture stays, only the sound is off."] = "Bez zvuku: obraz zůstává, vypnutý je jen zvuk.", ["Without cockpit: a warning over the road while the cockpit is switched off."] = "Bez kokpitu: varování nad silnicí, když je kokpit vypnutý.", ["Keys for these"] = "Klávesy pro ně", ["On"] = "Zapnuto", ["Off"] = "Vypnuto", ["All warning sounds"] = "Všechny varovné zvuky", ["Only the sound goes, the picture of the warning stays. Click a key to change it."] = "Vypne se jen zvuk, obraz varování zůstane. Klávesu změníte kliknutím.", ["The sounds of the assistants are on their own page."] = "Zvuky asistentů jsou na jejich vlastní stránce.", ["Cockpit and dispatch radio"] = "Kokpit a vysílačka", ["Climate control"] = "Klimatizace", ["Radio and music"] = "Rádio a hudba", ["Game menu"] = "Menu hry", ["Fullscreen on / off"] = "Celá obrazovka zap. / vyp.", ["Closes the game"] = "Zavře hru", ["Switches the window"] = "Přepíná okna", ["Quick save"] = "Rychlé uložení", ["Save the situation"] = "Uložit situaci", ["Pause"] = "Pauza", ["Hide the interface"] = "Skrýt rozhraní", ["Start the bus"] = "Nastartovat autobus", ["Navigator"] = "Navigátor", ["City map"] = "Mapa města", ["Information bar"] = "Informační lišta", ["Timetable"] = "Jízdní řád", ["Mirror panels"] = "Panely zrcátek", ["Mouse steering"] = "Řízení myší", ["Get up / leave the bus"] = "Vstát / vystoupit", ["Sit down"] = "Sednout", ["Flashlight"] = "Svítilna", ["Voice chat"] = "Hlasový chat", ["Developer tools"] = "Vývojářské nástroje", ["Driving with W A S D"] = "Jízda s W A S D", ["Language and settings menu"] = "Jazyk a nastavení" },
    hu = { ["AEGIS language and settings"] = "AEGIS nyelv és beállítások", ["Game / bus"] = "Játék / busz", ["Plugin"] = "Bővítmény", ["1 AEGIS key is also used elsewhere. Menu: %s"] = "1 AEGIS billentyű máshol is használatban van. Menü: %s", ["%d AEGIS keys are also used elsewhere. Menu: %s"] = "%d AEGIS billentyű máshol is használatban van. Menü: %s", ["Keys"] = "Billentyűk", ["Running"] = "Fut", ["Not running"] = "Nem fut", ["Settings"] = "Beállítások", ["Language"] = "Nyelv", ["Same as the game"] = "Mint a játékban", ["Applies to all AEGIS plugins at once"] = "Azonnal érvényes minden AEGIS bővítményre", ["Driver assistants"] = "Vezetéstámogatók", ["Warning sounds"] = "Figyelmeztető hangok", ["1 key is used twice"] = "1 billentyű kétszer van használva", ["%d keys are used twice"] = "%d billentyű kétszer van használva", ["All shortcuts: %s"] = "Minden gyorsbillentyű: %s", ["All warning sounds are off"] = "Minden figyelmeztető hang ki van kapcsolva", ["Connections"] = "Kapcsolatok", ["Cockpit"] = "Műszerfal", ["Music"] = "Zene", ["Web map"] = "Webes térkép", ["Start start_dispatch.bat for the web map and the voice"] = "Térkép és hang: indítsd a start_dispatch.bat fájlt", ["%s is already used"] = "%s már foglalt", ["Both would react to this key."] = "Mindkettő reagálna erre a billentyűre.", ["Other key"] = "Másik billentyű", ["Use it anyway"] = "Mégis ezt", ["Cancel"] = "Mégse", ["Press the new key, Esc cancels"] = "Nyomd meg az új billentyűt, Esc: mégse", ["Hold Ctrl, Shift or Alt for a combination. The game hears the key too."] = "Kombinációhoz tartsd a Ctrl, Shift vagy Alt gombot. A játék is érzékeli.", ["Default: %s"] = "Alap: %s", ["No key"] = "Nincs", ["Back"] = "Vissza", ["These plugins are not running"] = "Ezek a bővítmények nem futnak", ["Yellow keys are used twice. Click one to see where."] = "A sárga billentyűk kétszer foglaltak. Kattints a részletekért.", ["Click a key to change it."] = "Kattints egy billentyűre a módosításhoz.", ["The game does not tell its keys, only the others are checked."] = "A játék nem adja meg a billentyűit, csak a többit ellenőrizzük.", ["Other plugins are not checked, the cockpit is not running."] = "A többi bővítményt nem ellenőrizzük, a műszerfal nem fut.", ["Reset all keys"] = "Minden billentyű alaphelyzetbe", ["Silent: the picture stays, only the sound is off."] = "Néma: a kép marad, csak a hang némul el.", ["Without cockpit: a warning over the road while the cockpit is switched off."] = "Kokpit nélkül: jelzés az út fölött, ha a kokpit ki van kapcsolva.", ["Keys for these"] = "Billentyűk ezekhez", ["On"] = "Be", ["Off"] = "Ki", ["All warning sounds"] = "Minden figyelmeztető hang", ["Only the sound goes, the picture of the warning stays. Click a key to change it."] = "Csak a hang marad el, a kép megmarad. Kattints egy billentyűre a módosításhoz.", ["The sounds of the assistants are on their own page."] = "A segédek hangjai a saját oldalukon vannak.", ["Cockpit and dispatch radio"] = "Műszerfal és rádió", ["Climate control"] = "Klímavezérlés", ["Radio and music"] = "Rádió és zene", ["Game menu"] = "Játékmenü", ["Fullscreen on / off"] = "Teljes képernyő be / ki", ["Closes the game"] = "Bezárja a játékot", ["Switches the window"] = "Ablakváltás", ["Quick save"] = "Gyorsmentés", ["Save the situation"] = "Helyzet mentése", ["Pause"] = "Szünet", ["Hide the interface"] = "Felület elrejtése", ["Start the bus"] = "Busz indítása", ["Navigator"] = "Navigátor", ["City map"] = "Várostérkép", ["Information bar"] = "Információs sáv", ["Timetable"] = "Menetrend", ["Mirror panels"] = "Tükörpanelek", ["Mouse steering"] = "Egeres kormányzás", ["Get up / leave the bus"] = "Felállás / leszállás", ["Sit down"] = "Leülés", ["Flashlight"] = "Zseblámpa", ["Voice chat"] = "Hangcsevegés", ["Chat"] = "Csevegés", ["Developer tools"] = "Fejlesztői eszközök", ["Driving with W A S D"] = "Vezetés W A S D gombokkal", ["Language and settings menu"] = "Nyelv és beállítások" },
    fr = { ["AEGIS language and settings"] = "AEGIS langue et réglages", ["Game / bus"] = "Jeu / bus", ["1 AEGIS key is also used elsewhere. Menu: %s"] = "1 touche AEGIS est aussi utilisée ailleurs. Menu : %s", ["%d AEGIS keys are also used elsewhere. Menu: %s"] = "Touches AEGIS aussi utilisées ailleurs : %d. Menu : %s", ["Keys"] = "Touches", ["Running"] = "Actif", ["Not running"] = "Inactif", ["Settings"] = "Réglages", ["Language"] = "Langue", ["Same as the game"] = "Comme le jeu", ["Applies to all AEGIS plugins at once"] = "S'applique aussitôt à tous les plugins AEGIS", ["Driver assistants"] = "Aides à la conduite", ["Warning sounds"] = "Sons d'alerte", ["1 key is used twice"] = "1 touche utilisée deux fois", ["%d keys are used twice"] = "Touches utilisées deux fois : %d", ["All shortcuts: %s"] = "Tous les raccourcis : %s", ["All warning sounds are off"] = "Tous les sons d'alerte sont coupés", ["Connections"] = "Connexions", ["Music"] = "Musique", ["Web map"] = "Carte web", ["Start start_dispatch.bat for the web map and the voice"] = "Carte et voix : lancer start_dispatch.bat", ["%s is already used"] = "%s est déjà utilisé", ["Both would react to this key."] = "Les deux réagiraient à cette touche.", ["Other key"] = "Autre touche", ["Use it anyway"] = "Garder", ["Cancel"] = "Annuler", ["Press the new key, Esc cancels"] = "Appuyez sur la nouvelle touche, Échap annule", ["Hold Ctrl, Shift or Alt for a combination. The game hears the key too."] = "Maintenez Ctrl, Maj ou Alt pour combiner. Le jeu reçoit aussi la touche.", ["Default: %s"] = "Défaut : %s", ["No key"] = "Aucune", ["Back"] = "Retour", ["These plugins are not running"] = "Ces plugins sont inactifs", ["Yellow keys are used twice. Click one to see where."] = "Les touches jaunes servent deux fois. Cliquez pour voir où.", ["Click a key to change it."] = "Cliquez sur une touche pour la changer.", ["The game does not tell its keys, only the others are checked."] = "Le jeu ne donne pas ses touches, seules les autres sont vérifiées.", ["Other plugins are not checked, the cockpit is not running."] = "Les autres plugins ne sont pas vérifiés, le cockpit est inactif.", ["Reset all keys"] = "Réinitialiser les touches", ["Silent: the picture stays, only the sound is off."] = "Muet : l'image reste, seul le son est coupé.", ["Without cockpit: a warning over the road while the cockpit is switched off."] = "Sans cockpit : alerte au-dessus de la route quand le cockpit est coupé.", ["Keys for these"] = "Touches associées", ["On"] = "Allumé", ["Off"] = "Éteint", ["All warning sounds"] = "Tous les sons d'alerte", ["Only the sound goes, the picture of the warning stays. Click a key to change it."] = "Seul le son est coupé, l'image de l'alerte reste. Cliquez sur une touche pour la changer.", ["The sounds of the assistants are on their own page."] = "Les sons des aides sont sur leur propre page.", ["Cockpit and dispatch radio"] = "Cockpit et radio", ["Climate control"] = "Climatisation", ["Radio and music"] = "Radio et musique", ["Game menu"] = "Menu du jeu", ["Fullscreen on / off"] = "Plein écran oui / non", ["Closes the game"] = "Ferme le jeu", ["Switches the window"] = "Change de fenêtre", ["Quick save"] = "Sauvegarde rapide", ["Save the situation"] = "Enregistrer la situation", ["Hide the interface"] = "Masquer l'interface", ["Start the bus"] = "Démarrer le bus", ["Navigator"] = "Navigateur", ["City map"] = "Plan de la ville", ["Information bar"] = "Barre d'informations", ["Timetable"] = "Horaire", ["Mirror panels"] = "Panneaux de rétroviseurs", ["Mouse steering"] = "Conduite à la souris", ["Get up / leave the bus"] = "Se lever / descendre", ["Sit down"] = "S'asseoir", ["Flashlight"] = "Lampe torche", ["Voice chat"] = "Chat vocal", ["Developer tools"] = "Outils de développement", ["Driving with W A S D"] = "Conduite avec W A S D", ["Language and settings menu"] = "Langue et réglages" },
    ru = { ["AEGIS language and settings"] = "AEGIS язык и настройки", ["Game / bus"] = "Игра / автобус", ["Plugin"] = "Плагин", ["1 AEGIS key is also used elsewhere. Menu: %s"] = "1 клавиша AEGIS занята и в другом месте. Меню: %s", ["%d AEGIS keys are also used elsewhere. Menu: %s"] = "Клавиши AEGIS заняты ещё где-то: %d. Меню: %s", ["Keys"] = "Клавиши", ["Running"] = "Работает", ["Not running"] = "Не работает", ["Settings"] = "Настройки", ["Language"] = "Язык", ["Same as the game"] = "Как в игре", ["Applies to all AEGIS plugins at once"] = "Сразу действует во всех плагинах AEGIS", ["Driver assistants"] = "Помощники водителя", ["Warning sounds"] = "Звуки предупреждений", ["1 key is used twice"] = "1 клавиша с двойным назначением", ["%d keys are used twice"] = "Клавиш с двойным назначением: %d", ["All shortcuts: %s"] = "Все клавиши: %s", ["All warning sounds are off"] = "Все звуки предупреждений выключены", ["Connections"] = "Соединения", ["Cockpit"] = "Кокпит", ["Music"] = "Музыка", ["Web map"] = "Веб-карта", ["Start start_dispatch.bat for the web map and the voice"] = "Карта и голос: запустите start_dispatch.bat", ["%s is already used"] = "%s уже занято", ["Both would react to this key."] = "На эту клавишу сработают оба.", ["Other key"] = "Другая", ["Use it anyway"] = "Всё равно", ["Cancel"] = "Отмена", ["Press the new key, Esc cancels"] = "Нажмите новую клавишу, Esc отменяет", ["Hold Ctrl, Shift or Alt for a combination. The game hears the key too."] = "Для сочетания держите Ctrl, Shift или Alt. Игра тоже получит клавишу.", ["Default: %s"] = "Исходная: %s", ["No key"] = "Нет", ["Back"] = "Назад", ["These plugins are not running"] = "Эти плагины не запущены", ["Yellow keys are used twice. Click one to see where."] = "Жёлтые клавиши заняты дважды. Нажмите, чтобы увидеть где.", ["Click a key to change it."] = "Нажмите на клавишу, чтобы изменить её.", ["The game does not tell its keys, only the others are checked."] = "Игра не сообщает свои клавиши, проверяются только остальные.", ["Other plugins are not checked, the cockpit is not running."] = "Другие плагины не проверяются, кокпит не запущен.", ["Reset all keys"] = "Сбросить все клавиши", ["Silent: the picture stays, only the sound is off."] = "Без звука: картинка остаётся, выключен только звук.", ["Without cockpit: a warning over the road while the cockpit is switched off."] = "Без кокпита: сигнал над дорогой, пока кокпит выключен.", ["Keys for these"] = "Клавиши для них", ["On"] = "Вкл.", ["Off"] = "Выкл.", ["All warning sounds"] = "Все звуки предупреждений", ["Only the sound goes, the picture of the warning stays. Click a key to change it."] = "Отключается только звук, картинка остаётся. Нажмите на клавишу, чтобы изменить.", ["The sounds of the assistants are on their own page."] = "Звуки помощников — на их странице.", ["Cockpit and dispatch radio"] = "Кокпит и рация", ["Climate control"] = "Климат-контроль", ["Radio and music"] = "Радио и музыка", ["Game menu"] = "Меню игры", ["Fullscreen on / off"] = "Полный экран вкл. / выкл.", ["Closes the game"] = "Закрывает игру", ["Switches the window"] = "Переключает окно", ["Quick save"] = "Быстрое сохранение", ["Save the situation"] = "Сохранить ситуацию", ["Pause"] = "Пауза", ["Hide the interface"] = "Скрыть интерфейс", ["Start the bus"] = "Запустить автобус", ["Navigator"] = "Навигатор", ["City map"] = "Карта города", ["Information bar"] = "Панель информации", ["Timetable"] = "Расписание", ["Mirror panels"] = "Панели зеркал", ["Mouse steering"] = "Руль мышью", ["Get up / leave the bus"] = "Встать / выйти", ["Sit down"] = "Сесть", ["Flashlight"] = "Фонарик", ["Voice chat"] = "Голосовой чат", ["Chat"] = "Чат", ["Developer tools"] = "Инструменты разработчика", ["Driving with W A S D"] = "Управление W A S D", ["Language and settings menu"] = "Язык и настройки" },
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
  PANEL_ID = "aegis_settings",
  KEY      = "Alt+KeyL",
  FILE     = "lang.txt",     -- "auto" or a language code, kept between sessions
  KEYS     = "keys.txt",     -- changed keys, one "action=key" per line, no key = switched off
  SEEN     = "clash.txt",    -- clashes the player already knows about
  MUTE      = "sounds.txt",         -- "off" when all warning sounds are switched off at once
  DT       = 2.0,

  COL_BG    = "#101418C8",
  COL_DIV   = "#FFFFFF1A",
  COL_TEXT  = "#FFFFFF",
  COL_LABEL = "#B8C0C8",
  COL_ON    = "#8FE3FF",
  COL_OK    = "#7DF0B0",
  COL_WARN  = "#FFC46B",
  COL_IDLE  = "#FFFFFF16",
}

local GROUPS = {
  --[[T]] "Cockpit and dispatch radio", --[[T]] "Driver assistants", --[[T]] "Climate control", --[[T]] "Radio and music",
}

-- keys that are built into openOMSI (or windows) and are not in its list of bindings
local FIXED = {
  ["Escape"]             = --[[T]] "Game menu",
  ["Alt+Enter"]          = --[[T]] "Fullscreen on / off",
  ["Alt+F4"]             = --[[T]] "Closes the game",
  ["Alt+Tab"]            = --[[T]] "Switches the window",
  ["Ctrl+KeyS"]          = --[[T]] "Quick save",
  ["Alt+KeyS"]           = --[[T]] "Save the situation",
  ["KeyP"]               = --[[T]] "Pause",
  ["Alt+KeyU"]           = --[[T]] "Hide the interface",
  ["Shift+KeyU"]         = --[[T]] "Start the bus",
  ["Shift+KeyN"]         = --[[T]] "Navigator",
  ["Shift+KeyM"]         = --[[T]] "City map",
  ["Shift+KeyY"]         = --[[T]] "Information bar",
  ["Insert"]             = --[[T]] "Timetable",
  ["Ctrl+KeyM"]          = --[[T]] "Mirror panels",
  ["Ctrl+Shift+KeyM"]    = --[[T]] "Mirror panels",
  ["Ctrl+Alt+ArrowUp"]   = --[[T]] "Mirror panels",
  ["Ctrl+Alt+ArrowDown"] = --[[T]] "Mirror panels",
  ["Ctrl+Alt+ArrowLeft"] = --[[T]] "Mirror panels",
  ["Ctrl+Alt+ArrowRight"] = --[[T]] "Mirror panels",
  ["KeyO"]               = --[[T]] "Mouse steering",
  ["Ctrl+Shift+KeyG"]    = --[[T]] "Get up / leave the bus",
  ["KeyG"]               = --[[T]] "Sit down",
  ["Alt+KeyF"]           = --[[T]] "Flashlight",
  ["KeyV"]               = --[[T]] "Voice chat",
  ["KeyB"]               = --[[T]] "Voice chat",
  ["Ctrl+KeyT"]          = --[[T]] "Chat",
  ["Ctrl+Shift+KeyD"]    = --[[T]] "Developer tools",
  ["KeyW"]               = --[[T]] "Driving with W A S D",
  ["KeyA"]               = --[[T]] "Driving with W A S D",
  ["KeyS"]               = --[[T]] "Driving with W A S D",
  ["KeyD"]               = --[[T]] "Driving with W A S D",
}

local ST = {
  choice = "auto",       -- what the player picked
  open   = false,
  focus  = false,
  guard  = 0,            -- ignore the focus event right after opening
  sig    = nil,
  peers  = {},           -- name -> { ok, url, t }
  warned = false,

  page    = "main",      -- main | keys | assist | sounds | page_<plugin>
  sounds  = {},          -- plugin -> { t, list }, the warning sounds
  mute    = false,       -- all warning sounds off at once, their own switches stay as they are
  pages = {},            -- plugin -> { t, title, rows, notes }, a page of its own in this menu
  switches = {},         -- plugin -> { t, list }, what can be switched on the assist page
  group   = 1,
  set     = {},          -- action -> key, only the changed ones
  actions = {},          -- plugin -> { t, list }
  other   = nil,         -- keys of other plugins { {key, plugin}, ... }
  game    = nil,         -- key -> names of game / bus actions, false if the game does not tell
  pick    = nil,         -- the action that gets a new key: { id, stage = wait | release | warn, key, held, t }
  seen    = {},
}

-- safe call of omsi.a.b, nil if missing or it fails
local function call(path, ...)
  local f = omsi
  for part in string.gmatch(path, "[^%.]+") do
    if type(f) ~= "table" then return nil end
    f = f[part]
  end
  if type(f) ~= "function" then return nil end
  local ok, a, b = pcall(f, ...)
  if ok then return a, b end
  return nil
end

local function now() return call("util.now") or 0 end

-- tell every plugin the language and the keys
local function tell()
  call("plugin.broadcast", "aegis_lang", { lang = I18N.cur })
  call("plugin.broadcast", "aegis_hotkeys", { set = ST.set, pause = ST.pick ~= nil, mute = ST.mute })
end

-- line in the pause menu
local function menu_line()
  call("ui.set_menu_item", "aegis_settings", T("AEGIS language and settings"), "language")
end

-- is a plugin / program running, by its last answer
local function alive(name)
  local p = ST.peers[name]
  return p ~= nil and p.ok and now() - p.t < 6.0, p and p.url
end

-- ---- keys ----

-- names the game uses for keys -> names the plugins use
local NAMES = {
  esc = "Escape", ["return"] = "Enter", ["num enter"] = "NumpadEnter", ins = "Insert", del = "Delete", pgup = "PageUp", pgdn = "PageDown",
  ["page up"] = "PageUp", ["page down"] = "PageDown", up = "ArrowUp", down = "ArrowDown", left = "ArrowLeft", right = "ArrowRight",
  ["-"] = "Minus", ["="] = "Equal", ["("] = "BracketLeft", ["["] = "BracketLeft", [")"] = "BracketRight", ["]"] = "BracketRight",
  [";"] = "Semicolon", ["'"] = "Quote", apostrophe = "Quote", ["`"] = "Backquote", grave = "Backquote", ["\\"] = "Backslash",
  [","] = "Comma", ["."] = "Period", ["/"] = "Slash", ["<"] = "IntlBackslash", ["num +"] = "NumpadAdd", ["num -"] = "NumpadSubtract",
  ["num *"] = "NumpadMultiply", ["num /"] = "NumpadDivide", ["num ."] = "NumpadDecimal", capital = "CapsLock", appmenu = "ContextMenu",
  ["num lock"] = "NumLock", ["scroll lock"] = "ScrollLock", tab = "Tab",
}
local MODS = { ctrl = "Ctrl", strg = "Ctrl", control = "Ctrl", shift = "Shift", umschalt = "Shift", alt = "Alt" }

-- one spelling for all keys: Ctrl+Shift+Alt+name, "Ctrl+D" and "Ctrl+KeyD" become the same
local function canon(key)
  if type(key) ~= "string" then return nil end
  local m, rest = {}, string.match(key, "^%s*(.-)%s*$")
  while true do
    local word, tail = string.match(rest, "^(%a+)%s*%+%s*(.+)$")
    local mod = word and MODS[string.lower(word)]
    if not mod then break end
    m[mod], rest = true, tail
  end
  if rest == "" then return nil end
  local low = string.lower(rest)
  local name = NAMES[low]
  if name == nil then
    if string.match(low, "^%l$") then name = "Key" .. string.upper(low)
    elseif string.match(low, "^%d$") then name = "Digit" .. low
    elseif string.match(low, "^f%d+$") then name = string.upper(low)
    elseif string.match(low, "^num %d$") then name = "Numpad" .. string.sub(low, 5)
    else name = rest end
  end
  return (m.Ctrl and "Ctrl+" or "") .. (m.Shift and "Shift+" or "") .. (m.Alt and "Alt+" or "") .. name
end

-- all actions of the plugins that are running, every action once, sorted
local function all_actions()
  local names, out, seen = {}, {}, {}
  ST.actions.aegis_settings = { t = now(), list = HK.rows() }
  for name, a in pairs(ST.actions) do
    if now() - a.t < 6.0 then names[#names + 1] = name end
  end
  table.sort(names)
  for _, name in ipairs(names) do
    for _, a in ipairs(ST.actions[name].list) do
      if type(a) == "table" and type(a.id) == "string" and type(a.key) == "string" and not seen[a.id] then
        seen[a.id] = true
        out[#out + 1] = a
      end
    end
  end
  return out
end

-- read the keys of the game and of the bus
local function read_game()
  local got, any = {}, false
  for _, bus in ipairs({ false, true }) do
    local list = call("input.bindings", bus or nil)
    if type(list) == "table" then
      for _, b in ipairs(list) do
        local key = type(b) == "table" and canon(b.key or b[2])
        local name = type(b) == "table" and (b.action or b[1])
        if key and name then
          any = true
          local names = got[key] or {}
          got[key] = names
          name = string.gsub(tostring(name), "_", " ")
          if names[#names] ~= name then names[#names + 1] = name end
        end
      end
    end
  end
  ST.game = any and got or false
end

-- who else uses a key: list of { who, what }
local function clashes(key, id, actions)
  local out = {}
  key = canon(key)
  if key == nil then return out end
  for _, a in ipairs(actions or all_actions()) do
    if a.id ~= id and canon(a.key) == key then out[#out + 1] = { "AEGIS", a.text } end
  end
  if FIXED[key] then out[#out + 1] = { "OpenOMSI", T(FIXED[key]) } end
  if ST.game == nil then read_game() end
  for _, name in ipairs(ST.game and ST.game[key] or {}) do out[#out + 1] = { T("Game / bus"), name } end
  local on = call("plugin.list")
  for _, o in ipairs(ST.other or {}) do
    if type(o) == "table" and canon(o[1]) == key then
      -- only plugins that are really loaded, if the game tells us
      local ok = type(on) ~= "table"
      for _, n in ipairs(ok and {} or on) do ok = ok or n == o[2] end
      if ok then out[#out + 1] = { T("Plugin"), tostring(o[2]) } end
    end
  end
  return out
end

-- all clashes there are now, as "action=key"
local function clash_list()
  local actions, out = all_actions(), {}
  for _, a in ipairs(actions) do
    if a.key ~= "" and #clashes(a.key, a.id, actions) > 0 then out[#out + 1] = a.id .. "=" .. a.key end
  end
  return out
end

-- remember these clashes, returns how many are new
local function clash_known()
  local n = 0
  for _, c in ipairs(clash_list()) do
    if not ST.seen[c] then
      ST.seen[c], n = true, n + 1
    end
  end
  if n > 0 then
    local out = {}
    for c in pairs(ST.seen) do out[#out + 1] = c end
    table.sort(out)
    call("files.write", CFG.SEEN, table.concat(out, "\n") .. "\n")
  end
  return n
end

-- message when a key is used twice, only once for every clash
local function clash_check()
  if ST.open then return end
  ST.game = nil
  local n = clash_known()
  if n > 0 then
    call("ui.toast", n == 1 and T("1 AEGIS key is also used elsewhere. Menu: %s", HK.of("settings_menu")) or T("%d AEGIS keys are also used elsewhere. Menu: %s", n, HK.of("settings_menu")), { title = T("Keys"), seconds = 8 })
  end
end

local function load_keys()
  local text = call("files.read", CFG.KEYS)
  for id, key in string.gmatch(type(text) == "string" and text or "", "([%w_]+)=([^\r\n]*)") do
    ST.set[id] = key == "" and "" or canon(key)
  end
  HK.apply(ST.set)
end

local function save_keys()
  local out = {}
  for id, key in pairs(ST.set) do out[#out + 1] = id .. "=" .. key end
  table.sort(out)
  call("files.write", CFG.KEYS, table.concat(out, "\n") .. "\n")
end

-- ---- menu ----

-- a button
local function btn(id, text, on, grow, color)
  return { type = "button", id = id, text = text, grow = grow ~= false, color = color or (on and CFG.COL_ON .. "6B" or CFG.COL_IDLE) }
end

-- a label with a value
local function line(label, value, color)
  return { type = "row", align = "between", gap = 6, children = {
    { type = "text", text = label, size = 12, weight = "medium", color = CFG.COL_LABEL },
    { type = "text", text = value, size = 12, weight = "bold", color = color or CFG.COL_TEXT },
  } }
end

local function small(text, color)
  return { type = "text", text = text, size = 10, weight = "medium", color = color or CFG.COL_LABEL }
end

local function title(text)
  return { type = "text", text = text, size = 11, weight = "bold", color = CFG.COL_ON }
end

-- first page: language and connections
local function main_page(add)
  local web, url = alive("web")
  local function state(ok)
    return ok and T("Running") or T("Not running"), ok and CFG.COL_OK or CFG.COL_LABEL
  end

  add({ type = "row", align = "between", gap = 6, children = {
    { type = "text", text = "AEGIS · " .. T("Settings"), size = 14, weight = "bold", color = CFG.COL_TEXT },
    { type = "button", id = "close", text = "×", color = CFG.COL_IDLE },
  } })
  add({ type = "divider", color = CFG.COL_DIV })

  add(title(T("Language")))
  add({ type = "row", align = "between", gap = 5, children = { btn("lang_auto", T("Same as the game"), ST.choice == "auto") } })
  for i = 1, #I18N.list, 2 do
    local row = {}
    for k = i, math.min(i + 1, #I18N.list) do
      local c = I18N.list[k]
      row[#row + 1] = btn("lang_" .. c, I18N.name[c], ST.choice == c)
    end
    add({ type = "row", align = "between", gap = 5, children = row })
  end
  add(small(T("Applies to all AEGIS plugins at once")))
  add({ type = "divider", color = CFG.COL_DIV })

  -- the other pages
  local tabs = { { "keys", T("Keys") }, { "assist", T("Driver assistants") }, { "sounds", T("Warning sounds") } }
  for name, p in pairs(ST.pages) do
    if now() - p.t < 6.0 then tabs[#tabs + 1] = { "page_" .. name, p.title } end
  end
  for i = 1, #tabs, 2 do
    local row = {}
    for k = i, math.min(i + 1, #tabs) do row[#row + 1] = btn(tabs[k][1], tabs[k][2]) end
    add({ type = "row", align = "between", gap = 5, children = row })
  end
  local n = #clash_list()
  if n > 0 then
    add(small(n == 1 and T("1 key is used twice") or T("%d keys are used twice", n), CFG.COL_WARN))
  else
    add(small(T("All shortcuts: %s", HK.label(ST.card_key or "Alt+KeyH"))))
  end
  if ST.mute then add(small(T("All warning sounds are off"), CFG.COL_WARN)) end
  add({ type = "divider", color = CFG.COL_DIV })

  add(title(T("Connections")))
  add(line(T("Cockpit"), state((alive("cockpit")))))
  add(line(T("Music"), state((alive("radio")))))
  if web and url then
    add(line(T("Web map"), url, CFG.COL_OK))
  else
    add(line(T("Web map"), state(web)))
  end
  if not web then add(small(T("Start start_dispatch.bat for the web map and the voice"))) end
  return 330
end

-- lines "who: what" of a clash, a few are enough
local function clash_lines(add, list)
  for i = 1, math.min(#list, 4) do add(small(list[i][1] .. ": " .. list[i][2], CFG.COL_WARN)) end
  if #list > 4 then add(small("+" .. (#list - 4), CFG.COL_WARN)) end
end

-- lower part of a page while a new key is picked, false when nothing is picked
local function pick_box(add, actions, picked)
  local p = ST.pick
  if p and p.stage == "warn" then
    add(title(T("%s is already used", HK.label(p.key))))
    clash_lines(add, clashes(p.key, p.id, actions))
    add(small(T("Both would react to this key.")))
    add({ type = "row", align = "between", gap = 5, children = {
      btn("again", T("Other key"), true), btn("anyway", T("Use it anyway")), btn("cancel", T("Cancel")) } })
  elseif p then
    add(title(T("Press the new key, Esc cancels")))
    add(small(T("Hold Ctrl, Shift or Alt for a combination. The game hears the key too.")))
    if picked then clash_lines(add, clashes(picked.key, p.id, actions)) end
    add({ type = "row", align = "between", gap = 5, children = {
      btn("default", T("Default: %s", HK.label(picked and picked.def or ""))) } })
    add({ type = "row", align = "between", gap = 5, children = { btn("none", T("No key")), btn("cancel", T("Cancel")) } })
  end
  return p ~= nil
end

-- second page: the keys
local function keys_page(add)
  add({ type = "row", align = "between", gap = 6, children = {
    { type = "text", text = "AEGIS · " .. T("Keys"), size = 14, weight = "bold", color = CFG.COL_TEXT },
    { type = "row", gap = 5, children = {
      { type = "button", id = "back", text = T("Back"), color = CFG.COL_IDLE },
      { type = "button", id = "close", text = "×", color = CFG.COL_IDLE },
    } },
  } })
  add({ type = "divider", color = CFG.COL_DIV })
  for i = 1, #GROUPS, 2 do
    add({ type = "row", align = "between", gap = 5, children = {
      btn("group_" .. i, T(GROUPS[i]), ST.group == i), btn("group_" .. (i + 1), T(GROUPS[i + 1]), ST.group == i + 1) } })
  end
  add({ type = "divider", color = CFG.COL_DIV })

  local actions, picked, bad, rows = all_actions(), nil, false, 0
  for _, a in ipairs(actions) do
    local mine = ST.pick ~= nil and ST.pick.id == a.id
    if mine then picked = a end
    if a.group == ST.group then
      rows = rows + 1
      local twice = #clashes(a.key, a.id, actions) > 0
      bad = bad or twice
      add({ type = "row", align = "between", gap = 8, children = {
        { type = "text", text = tostring(a.text), size = 11, weight = "medium", color = mine and CFG.COL_ON or CFG.COL_TEXT },
        btn("key_" .. a.id, mine and "..." or (twice and "! " or "") .. HK.label(a.key), mine, false,
          (twice and not mine) and CFG.COL_WARN .. "6B" or nil),
      } })
    end
  end
  if rows == 0 then add(small(T("These plugins are not running"))) end
  add({ type = "divider", color = CFG.COL_DIV })

  if not pick_box(add, actions, picked) then
    add(small(bad and T("Yellow keys are used twice. Click one to see where.") or T("Click a key to change it."), bad and CFG.COL_WARN or nil))
    if ST.game == false then add(small(T("The game does not tell its keys, only the others are checked."))) end
    if ST.other == nil then add(small(T("Other plugins are not checked, the cockpit is not running."))) end
    add({ type = "row", align = "between", gap = 5, children = { btn("reset", T("Reset all keys")) } })
  end
  return 470
end

local render

-- third page: every assistant on its own. the plugins send the rows ("aegis_switches"), a click goes back as "aegis_switch"
local function assist_page(add)
  add({ type = "row", align = "between", gap = 6, children = {
    { type = "text", text = "AEGIS · " .. T("Driver assistants"), size = 14, weight = "bold", color = CFG.COL_TEXT },
    { type = "row", gap = 5, children = {
      { type = "button", id = "back", text = T("Back"), color = CFG.COL_IDLE },
      { type = "button", id = "close", text = "×", color = CFG.COL_IDLE },
    } },
  } })
  add({ type = "divider", color = CFG.COL_DIV })
  local names = {}
  for name, p in pairs(ST.switches) do
    if now() - p.t < 6.0 then names[#names + 1] = name end
  end
  table.sort(names)
  for _, name in ipairs(names) do
    for _, s in ipairs(ST.switches[name].list) do
      local row = {}
      for v, text in ipairs(s.names) do row[v] = btn("sw_" .. s.id .. "_" .. v, tostring(text), s.v == v, false) end
      add({ type = "row", align = "between", gap = 8, children = {
        { type = "text", text = tostring(s.text), size = 12, weight = "medium", color = CFG.COL_TEXT },
        { type = "row", gap = 4, children = row },
      } })
    end
  end
  if #names == 0 then add(small(T("These plugins are not running"))) end
  add({ type = "divider", color = CFG.COL_DIV })
  if ST.mute then add(small(T("All warning sounds are off"), CFG.COL_WARN)) end
  add(small(T("Silent: the picture stays, only the sound is off.")))
  add(small(T("Without cockpit: a warning over the road while the cockpit is switched off.")))
  add({ type = "row", align = "between", gap = 5, children = { btn("group_2", T("Keys for these")) } })
  return 520
end

-- fourth page: every warning sound on its own, with its key. the plugins send the rows ("aegis_sounds"), a click goes back as "aegis_sound"
local function sounds_page(add)
  add({ type = "row", align = "between", gap = 6, children = {
    { type = "text", text = "AEGIS · " .. T("Warning sounds"), size = 14, weight = "bold", color = CFG.COL_TEXT },
    { type = "row", gap = 5, children = {
      { type = "button", id = "back", text = T("Back"), color = CFG.COL_IDLE },
      { type = "button", id = "close", text = "×", color = CFG.COL_IDLE },
    } },
  } })
  add({ type = "divider", color = CFG.COL_DIV })
  local actions, by, picked = all_actions(), {}, nil
  for _, a in ipairs(actions) do by[a.id] = a end
  local function row(id, text, on, wav, dim)
    local a, ch = by[id], {}
    if wav then ch[1] = btn("play_" .. id, "▶", false, false) end
    ch[#ch + 1] = btn("snd_" .. id, on and T("On") or T("Off"), on, false)
    if a then
      local mine = ST.pick ~= nil and ST.pick.id == a.id
      if mine then picked = a end
      local twice = #clashes(a.key, a.id, actions) > 0
      ch[#ch + 1] = btn("key_" .. a.id, mine and "..." or (twice and "! " or "") .. (a.key == "" and T("No key") or HK.label(a.key)), mine, false,
        (twice and not mine) and CFG.COL_WARN .. "6B" or nil)
    end
    add({ type = "row", align = "between", gap = 8, children = {
      { type = "text", text = text, size = 12, weight = "medium", color = dim and CFG.COL_LABEL or CFG.COL_TEXT },
      { type = "row", gap = 4, children = ch },
    } })
  end
  row("sounds_all", T("All warning sounds"), not ST.mute)
  local rows = {}
  for _, p in pairs(ST.sounds) do
    if now() - p.t < 6.0 then
      for i, s in ipairs(p.list) do rows[#rows + 1] = { part = s.part, i = i, s = s } end
    end
  end
  table.sort(rows, function(a, b)
    if a.part ~= b.part then return a.part < b.part end
    return a.i ~= b.i and a.i < b.i or a.i == b.i and a.s.id < b.s.id
  end)
  local part
  for _, r in ipairs(rows) do
    if r.part ~= part then
      part = r.part
      add({ type = "divider", color = CFG.COL_DIV })
    end
    row("snd_" .. r.s.id, tostring(r.s.text), r.s.on == true, r.s.wav == true, ST.mute)
  end
  add({ type = "divider", color = CFG.COL_DIV })
  if #rows == 0 then add(small(T("These plugins are not running"))) end
  if not pick_box(add, actions, picked) then
    if ST.mute then add(small(T("All warning sounds are off"), CFG.COL_WARN)) end
    add(small(T("Only the sound goes, the picture of the warning stays. Click a key to change it.")))
    add(small(T("The sounds of the assistants are on their own page.")))
    add({ type = "row", align = "between", gap = 5, children = { btn("assist", T("Driver assistants")) } })
  end
  return 520
end

-- all warning sounds off or on again
local function mute(on)
  ST.mute = on
  call("files.write", CFG.MUTE, on and "off" or "on")
  tell()
end

-- a click on the sounds page
local function sound(id, play)
  for name, p in pairs(ST.sounds) do
    for _, s in ipairs(p.list) do
      if s.id == id then
        if not play then s.on = not s.on end             -- show it at once, the plugin answers with the real state
        call("plugin.send", name, "aegis_sound", { id = id, on = s.on == true, play = play or nil })
        return render()
      end
    end
  end
end

-- a page that another plugin sends ("aegis_page"), a click goes back as "aegis_page_set"
-- a row has names (buttons) or colors (small coloured buttons), "per" of them side by side
-- v: the picked one. "on" instead: a list of true / false, every button is a switch of its own
local function own_page(add)
  local p = ST.pages[string.sub(ST.page, 6)]
  add({ type = "row", align = "between", gap = 6, children = {
    { type = "text", text = "AEGIS · " .. (p and p.title or ""), size = 14, weight = "bold", color = CFG.COL_TEXT },
    { type = "row", gap = 5, children = {
      { type = "button", id = "back", text = T("Back"), color = CFG.COL_IDLE },
      { type = "button", id = "close", text = "×", color = CFG.COL_IDLE },
    } },
  } })
  add({ type = "divider", color = CFG.COL_DIV })
  if p == nil or now() - p.t > 6.0 then
    add(small(T("These plugins are not running")))
    return 420
  end
  for _, r in ipairs(p.rows) do
    if r.text then add(title(tostring(r.text))) end
    local all, per = r.colors or r.names, math.max(1, tonumber(r.per) or 3)
    for i = 1, #all, per do
      local row = {}
      for v = i, math.min(i + per - 1, #all) do
        local id = "set_" .. r.id .. "_" .. v
        row[#row + 1] = r.colors and btn(id, r.v == v and "✓" or " ", false, true, all[v] .. (r.v == v and "FF" or "8C")) or btn(id, tostring(all[v]), type(r.on) == "table" and r.on[v] == true or r.v == v)
      end
      add({ type = "row", align = "between", gap = 5, children = row })
    end
  end
  add({ type = "divider", color = CFG.COL_DIV })
  for _, n in ipairs(p.notes) do add(small(tostring(n))) end
  add({ type = "row", align = "between", gap = 5, children = { btn("group_1", T("Keys for these")) } })
  return 420
end

-- a click there
local function page_set(id, v)
  local name = string.sub(ST.page, 6)
  for _, r in ipairs(ST.pages[name] and ST.pages[name].rows or {}) do
    if r.id == id then
      if type(r.on) == "table" then r.on[v] = not r.on[v] else r.v = v end        -- show it at once, the plugin answers with the real state
      call("plugin.send", name, "aegis_page_set", { id = id, v = v })
      return render()
    end
  end
end

-- a click on the assist page
local function switch(id, v)
  for name, p in pairs(ST.switches) do
    for _, s in ipairs(p.list) do
      if s.id == id and s.names[v] then
        s.v = v                                          -- show it at once, the plugin answers with the real state
        call("plugin.send", name, "aegis_switch", { id = id, v = v })
        return render()
      end
    end
  end
end

-- draw the menu. the game skips it when nothing changed
render = function()
  if not ST.open then return end
  local ch = {}
  local function add(n) ch[#ch + 1] = n end
  local width = (ST.page == "keys" and keys_page or ST.page == "assist" and assist_page or ST.page == "sounds" and sounds_page or string.match(ST.page, "^page_") and own_page or main_page)(add)
  local ok, why = call("ui.set", CFG.PANEL_ID, {
    anchor = "center", x = 0, y = 0, width = width, background = CFG.COL_BG,
    padding = 12, radius = 12, gap = 6, draggable = true, children = ch,
  })
  if ok == false and not ST.warned then
    ST.warned = true
    call("warn", "[aegis_settings] ui.set refused the panel: " .. tostring(why))
  end
end

-- stop waiting for a key, the shortcuts work again
local function pick_end()
  if ST.pick == nil then return end
  ST.pick, HK.hold = nil, -1
  tell()
end

-- close the menu
local function close(keep_focus)
  pick_end()
  ST.open, ST.page = false, "main"
  call("ui.remove", CFG.PANEL_ID)
  if ST.focus and not keep_focus then call("ui.focus", false) end
  ST.focus = false
end

-- open the menu
local function open()
  ST.open, ST.guard, ST.game = true, now() + 0.3, nil
  render()
  ST.focus = call("ui.focus", true) ~= false
end

local function toggle()
  if call("ui.typing") == true then return end
  if ST.open then close() else open() end
end

-- keys held right now as a set
local function held()
  local out, list = {}, call("input.keys_down")
  if type(list) == "table" then
    for k, v in pairs(list) do
      if type(v) == "string" then out[v] = true elseif type(k) == "string" and v then out[k] = true end
    end
  end
  return out
end

local MOD_KEYS = { ControlLeft = 1, ControlRight = 1, ShiftLeft = 1, ShiftRight = 1, AltLeft = 1, AltRight = 1, SuperLeft = 1, SuperRight = 1 }

-- give an action a new key ("" = none, nil = default)
local function assign(id, key)
  local def
  for _, a in ipairs(all_actions()) do
    if a.id == id then def = a.def end
  end
  if key == def then key = nil end
  ST.set[id] = key
  save_keys()
  HK.apply(ST.set)
  pick_end()
  -- show it at once, the answers of the plugins come a moment later
  for _, p in pairs(ST.actions) do
    for _, a in ipairs(p.list) do
      if a.id == id then a.key = key or a.def end
    end
  end
  clash_known()
  render()
end

-- wait for a new key
local function pick_start(id)
  ST.pick = { id = id, stage = "wait", held = held(), t = now() }
  HK.hold = now() + 3.0
  tell()
  render()
end

-- a key was pressed while the menu waits for one
local function pick_key(name, down)
  local p = ST.pick
  if p == nil or p.stage ~= "wait" or MOD_KEYS[name] then return end
  if name == "Escape" then
    pick_end()
    return render()
  end
  local function on(a) return down[a .. "Left"] or down[a .. "Right"] end
  p.key = canon((on("Control") and "Ctrl+" or "") .. (on("Shift") and "Shift+" or "") .. (on("Alt") and "Alt+" or "") .. name)
  p.name, p.stage, p.t = name, "release", now()
end

-- watch the keyboard, only while the menu waits for a key
local function pick_tick()
  local p = ST.pick
  if p == nil then return end
  HK.hold = now() + 3.0
  if p.stage == "wait" then
    local down = held()
    for name in pairs(down) do
      if not p.held[name] and not MOD_KEYS[name] then return pick_key(name, down) end
    end
    for name in pairs(p.held) do
      if not down[name] then p.held[name] = nil end
    end
    if now() - p.t > 15.0 then
      pick_end()
      render()
    end
  elseif p.stage == "release" and (not held()[p.name] or now() - p.t > 2.0) then
    -- the key is up again, so it cannot fire its own new action
    if #clashes(p.key, p.id) > 0 then
      p.stage = "warn"
      render()
    else
      assign(p.id, p.key)
    end
  end
end

-- language picked in the menu
local function pick_lang(choice)
  ST.choice = choice
  I18N.set(choice == "auto" and I18N.of_game() or choice)
  call("files.write", CFG.FILE, choice)
  tell()
  menu_line()
  render()
end

local function on_click(id)
  local p = ST.pick
  local lang, group, key = string.match(id, "^lang_(%a+)$"), string.match(id, "^group_(%d)$"), string.match(id, "^key_([%w_]+)$")
  if id == "close" then
    close()
  elseif lang then
    pick_lang(lang)
  elseif id == "snd_sounds_all" then
    mute(not ST.mute)
    render()
  elseif string.match(id, "^snd_snd_") or string.match(id, "^play_snd_") then
    sound(string.match(id, "^%a+_snd_([%w_]+)$"), string.sub(id, 1, 5) == "play_")
  elseif string.match(id, "^sw_") then
    local what, v = string.match(id, "^sw_(%a+)_(%d)$")
    if what then switch(what, tonumber(v)) end
  elseif string.match(id, "^set_") then
    local what, v = string.match(id, "^set_(%a+)_(%d+)$")
    if what then page_set(what, tonumber(v)) end
  elseif id == "keys" or id == "assist" or id == "sounds" or id == "back" or string.match(id, "^page_") then
    pick_end()
    ST.page = id == "back" and "main" or id
    if id == "assist" or id == "sounds" then tell() end                    -- fresh rows
    clash_known()
    render()
  elseif group then
    pick_end()
    ST.page, ST.group = "keys", tonumber(group)
    render()
  elseif key then
    pick_start(key)
  elseif id == "reset" then
    ST.set = {}
    save_keys()
    HK.apply(ST.set)
    tell()
    render()
  elseif p == nil then
    return
  elseif id == "cancel" then
    pick_end()
    render()
  elseif id == "again" then
    pick_start(p.id)
  elseif id == "anyway" and p.key then
    assign(p.id, p.key)
  elseif id == "none" then
    assign(p.id, "")
  elseif id == "default" then
    assign(p.id, nil)
  end
end

-- register everything
local function init()
  local saved = call("files.read", CFG.FILE)
  saved = type(saved) == "string" and string.match(saved, "%a+") or "auto"
  if I18N.name[saved] then
    ST.choice = saved
    I18N.set(saved)
  end
  local seen = call("files.read", CFG.SEEN)
  for c in string.gmatch(type(seen) == "string" and seen or "", "[^\r\n]+") do ST.seen[c] = true end

  call("on", "ui_click", function(panel, id)
    if panel == CFG.PANEL_ID and type(id) == "string" then on_click(id) end
  end)
  call("on", "ui_focus", function(on)
    if on ~= false or not ST.open or now() < ST.guard then return end
    if ST.pick then
      -- Esc while waiting for a key only stops the waiting
      pick_end()
      ST.guard = now() + 0.3
      call("ui.focus", true)
      render()
    else
      close(true)
    end
  end)
  call("on", "key", function(name, down)
    if ST.pick and type(name) == "string" and down ~= false then pick_key(name, held()) end
  end)
  call("on", "vehicle", function() ST.game = nil end)
  call("on", "menu_item", function(id)
    if id == "aegis_settings" and not ST.open then open() end
  end)
  call("on", "message", function(from, topic, data)
    if type(data) ~= "table" then return end
    if topic == "aegis_state" and type(data.name) == "string" then
      ST.peers[data.name] = { ok = data.ok == true, url = type(data.url) == "string" and data.url or nil, t = now() }
    elseif topic == "aegis_actions" and type(data.list) == "table" then
      ST.actions[from] = { t = now(), list = data.list }
      for _, a in ipairs(data.list) do
        if a.id == "keys_card" then ST.card_key = a.key end
      end
    elseif topic == "aegis_switches" and type(data.list) == "table" then
      local list = {}
      for _, s in ipairs(data.list) do
        if type(s) == "table" and type(s.id) == "string" and type(s.names) == "table" then list[#list + 1] = s end
      end
      ST.switches[from] = { t = now(), list = list }
    elseif topic == "aegis_sounds" and type(data.list) == "table" then
      local list = {}
      for _, s in ipairs(data.list) do
        if type(s) == "table" and type(s.id) == "string" and type(s.part) == "number" then list[#list + 1] = s end
      end
      ST.sounds[from] = { t = now(), list = list }
    elseif topic == "aegis_page" and type(data.rows) == "table" then
      local rows = {}
      for _, r in ipairs(data.rows) do
        if type(r) == "table" and type(r.id) == "string" and type(r.colors or r.names) == "table" then rows[#rows + 1] = r end
      end
      ST.pages[from] = { t = now(), title = tostring(data.title), rows = rows, notes = type(data.notes) == "table" and data.notes or {} }
      if ST.page == "page_" .. from then render() end
    elseif topic == "aegis_other_keys" and type(data.list) == "table" then
      ST.other = data.list
    end
  end)
  call("on", "stop", function() close() end)

  HK.add("settings_menu", 1, CFG.KEY, --[[T]] "Language and settings menu", toggle)
  HK.add("sounds_all", 5, "", --[[T]] "All warning sounds", function()
    if call("ui.typing") == true then return end
    mute(not ST.mute)
    call("ui.toast", ST.mute and T("Off") or T("On"), { title = T("Warning sounds"), seconds = 2 })
    render()
  end)
  HK.listen()
  load_keys()
  ST.mute = call("files.read", CFG.MUTE) == "off"

  menu_line()
  tell()
  call("every", CFG.DT, function()
    -- the game language can change too
    if ST.choice == "auto" and I18N.set(I18N.of_game()) then menu_line() end
    tell()
  end)
  call("every", 0.05, pick_tick)
  call("every", 0.5, render)
  call("every", 10.0, clash_check)
  call("log", "[aegis_settings] settings menu loaded")
end

init()
