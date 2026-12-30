# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Rasthoth
"""radio speech for polish, czech, hungarian, french and russian
turkish, german and english live in aegis_audio.py and server.py (they also have the dry humour)

to add a language: one entry in TEXT, VOICES and DRIVERS, and its code in lang/strings.txt
{n} bus number, {ln} line, {stop} stop, {p} passengers, {m} meters, {v} km/h, {s} seconds, {dur} "3 minutes 20 seconds"
a list means: pick one of them"""

import random

# word forms for 1 / 2-4 / 5 and more
UNITS = {
    "pl": (("minuta", "minuty", "minut"), ("sekunda", "sekundy", "sekund")),
    "cs": (("minuta", "minuty", "minut"), ("sekunda", "sekundy", "sekund")),
    "hu": (("perc",) * 3, ("másodperc",) * 3),
    "fr": (("minute", "minutes", "minutes"), ("seconde", "secondes", "secondes")),
    "ru": (("минута", "минуты", "минут"), ("секунда", "секунды", "секунд")),
}


def _form(lang, n, words):
    if lang == "ru":
        if n % 10 == 1 and n % 100 != 11:
            return words[0]
        return words[1] if 2 <= n % 10 <= 4 and not 12 <= n % 100 <= 14 else words[2]
    if n == 1:
        return words[0]
    if lang == "pl":
        return words[1] if 2 <= n % 10 <= 4 and not 12 <= n % 100 <= 14 else words[2]
    return words[1] if 2 <= n <= 4 else words[2]


def duration(lang, sec):
    a = abs(int(round(sec)))
    m, s = divmod(a, 60)
    out = []
    if m:
        out.append(f"{m} {_form(lang, m, UNITS[lang][0])}")
    if not m or (s >= 15 and m < 5):
        out.append(f"{s} {_form(lang, s, UNITS[lang][1])}")
    return " ".join(out)


TEXT = {
    "pl": {
        "bus": "Autobus {n}", "control": "Centrala", "call": "Centrala do autobusu.", "call_line": "Centrala do linii {ln}.",
        "stop_empty": "Następny przystanek {stop}. Nikt nie czeka.",
        "stop_crowd": "Centrala do autobusu. Następny przystanek {stop}, duży tłok, liczba oczekujących: {p}.",
        "stop_pax": "Następny przystanek {stop}, liczba oczekujących: {p}.",
        "stop_dist": "Następny przystanek {stop}, za około {m} metrów.",
        "stop": "Następny przystanek {stop}.",
        "jam_stand": "Centrala do autobusu. Uwaga, za około {m} metrów ruch stoi.",
        "jam": "Centrala do autobusu. Uwaga, korek za około {m} metrów, średnia prędkość {v} kilometrów na godzinę.",
        "conn_here": "Przesiadka. Linia {ln} jest na przystanku {stop}. Proszę chwilę poczekać.",
        "conn_eta": "Przesiadka. Linia {ln} będzie na przystanku {stop} za około {s} sekund.",
        "behind": "Autobus z tyłu zbliżył się na {m} metrów. Proszę utrzymać tempo.",
        "ahead": "Uwaga, autobusy jadą stadem. Poprzedni autobus jest {m} metrów z przodu. Proszę trochę zwolnić.",
        "early": "Uwaga, jesteś przed czasem: {dur}. Proszę poczekać na następnym przystanku.",
        "late": "Opóźnienie: {dur}.",
        "late_crit": "Duże opóźnienie: {dur}. Proszę skrócić postoje na przystankach.",
        "crash": "Centrala do autobusu. Zarejestrowano silne uderzenie. Proszę natychmiast sprawdzić pojazd.",
        "slip": "Uwaga, ślisko na tym odcinku. Koła kilka razy straciły przyczepność, proszę jechać ostrożnie.",
        "air": "Uwaga, niskie ciśnienie w hamulcach: {x} bara. Proszę poczekać na sprężarkę.",
        "hot": "Uwaga, temperatura silnika: {x} stopni. Proszę zmniejszyć obciążenie i sprawdzić chłodzenie.",
        "speed_lim": "Centrala do autobusu. Uwaga, prędkość {v} przy ograniczeniu do {lim}. Proszę zwolnić.",
        "speed": "Centrala do autobusu. Uwaga, prędkość {v} kilometrów na godzinę. Proszę zwolnić.",
        "red": "Centrala do autobusu. Zarejestrowano przejazd na czerwonym świetle. Proszę uważać na sygnalizację.",
        "pass_jam": ["Cześć kolego, tu {n}. Na skrzyżowaniu przed tobą robi się korek, uważaj.",
                     "Hej, tu {n}. Z przodu ruch zwalnia, trzymaj odstęp."],
        "pass_clear": ["Cześć kolego, tu {n}. Droga przed tobą wolna.",
                       "Spokojnej zmiany, tu {n}, z przodu wszystko płynnie."],
        "stuck": [("Centrala, tu {n}. Stoję w korku od minuty, okolice {stop}.", "Przyjąłem {n}, zapisane. Jedź dalej, gdy się ruszy."),
                  ("Tu {n} do centrali. Ruch całkiem stoi, okolice {stop}, stracę parę minut.", "Zrozumiałem {n}, dzięki za informację.")],
        "bunch": [("Centrala do {n}, linia {ln}. Jedziesz tuż za poprzednikiem, zrób trochę odstępu.", "Przyjąłem, {n} zwalnia."),
                  ("Autobus {n}, linia {ln}, poczekaj chwilę na następnym przystanku.", "Zrozumiałem centrala, chwilę postoję.")],
        "dwell": [("Centrala, tu {n}. Duży tłok, przystanek {stop}, wsiadanie potrwa dłużej.", "Przyjąłem {n}, spokojnie, bezpieczeństwo najważniejsze.")],
        "quiet": [("Tu {n}, linia {ln}. Dziś spokojnie, prawie bez ruchu.", "Miło słyszeć {n}, spokojnej drogi."),
                  ("Centrala, tu {n}. Klimatyzacja z tyłu znowu ma wolne, proszę zapisać dla warsztatu.", "Zapisane {n}, warsztat się tym zajmie."),
                  ("Tu {n}, jeszcze dwa kółka do przerwy. Mam nadzieję, że kawa na pętli jest ciepła.", "Bez obaw {n}, ekspres działa.")],
    },
    "cs": {
        "bus": "Autobus {n}", "control": "Dispečink", "call": "Dispečink pro autobus.", "call_line": "Dispečink pro linku {ln}.",
        "stop_empty": "Příští zastávka {stop}. Nikdo nečeká.",
        "stop_crowd": "Dispečink pro autobus. Příští zastávka {stop}, hodně lidí, počet čekajících: {p}.",
        "stop_pax": "Příští zastávka {stop}, počet čekajících: {p}.",
        "stop_dist": "Příští zastávka {stop}, asi za {m} metrů.",
        "stop": "Příští zastávka {stop}.",
        "jam_stand": "Dispečink pro autobus. Pozor, asi za {m} metrů doprava stojí.",
        "jam": "Dispečink pro autobus. Pozor, kolona asi za {m} metrů, průměrná rychlost {v} kilometrů za hodinu.",
        "conn_here": "Přestup. Linka {ln} je na zastávce {stop}. Prosím chvíli počkejte.",
        "conn_eta": "Přestup. Linka {ln} bude na zastávce {stop} asi za {s} sekund.",
        "behind": "Autobus za vámi se přiblížil na {m} metrů. Udržujte tempo.",
        "ahead": "Pozor, autobusy jedou těsně za sebou. Autobus před vámi je vzdálen {m} metrů. Trochu zpomalte.",
        "early": "Pozor, jedete napřed: {dur}. Počkejte prosím na příští zastávce.",
        "late": "Zpoždění: {dur}.",
        "late_crit": "Velké zpoždění: {dur}. Zkraťte prosím pobyt v zastávkách.",
        "crash": "Dispečink pro autobus. Zaznamenán silný náraz. Ihned zkontrolujte vozidlo.",
        "slip": "Pozor, v tomto úseku to klouže. Kola opakovaně ztratila přilnavost, jeďte opatrně.",
        "air": "Pozor, nízký tlak vzduchu v brzdách: {x} baru. Počkejte na kompresor.",
        "hot": "Pozor, teplota motoru: {x} stupňů. Snižte zátěž a zkontrolujte chlazení.",
        "speed_lim": "Dispečink pro autobus. Pozor, rychlost {v} při omezení na {lim}. Zpomalte prosím.",
        "speed": "Dispečink pro autobus. Pozor, rychlost {v} kilometrů za hodinu. Zpomalte prosím.",
        "red": "Dispečink pro autobus. Zaznamenána jízda na červenou. Sledujte prosím semafory.",
        "pass_jam": ["Ahoj kolego, tady {n}. Křižovatka před tebou se ucpává, dej pozor.",
                     "Zdravím, tady {n}. Vpředu doprava vázne, drž si odstup."],
        "pass_clear": ["Ahoj kolego, tady {n}. Před tebou je volno.",
                       "Klidnou směnu, tady {n}, vpředu to jede hladce."],
        "stuck": [("Dispečink, tady {n}. Už minutu stojím v koloně, poblíž {stop}.", "Rozumím {n}, zapsáno. Jakmile se to pohne, pokračuj."),
                  ("Tady {n} pro dispečink. Doprava úplně stojí, poblíž {stop}, pár minut ztratím.", "Beru na vědomí {n}, díky za zprávu.")],
        "bunch": [("Dispečink pro {n}, linka {ln}. Jedeš těsně za kolegou, udělej si trochu odstup.", "Rozumím, {n} zpomaluje."),
                  ("Autobus {n}, linka {ln}, počkej chvilku na příští zastávce.", "Rozumím dispečinku, chvíli postojím.")],
        "dwell": [("Dispečink, tady {n}. Hodně lidí, zastávka {stop}, nástup trvá déle.", "Rozumím {n}, v klidu, bezpečnost je na prvním místě.")],
        "quiet": [("Tady {n}, linka {ln}. Dnes je klid, skoro žádný provoz.", "To rád slyším {n}, klidnou jízdu."),
                  ("Dispečink, tady {n}. Klimatizace vzadu má zase dovolenou, zapište to pro dílnu.", "Zapsáno {n}, dílna se na to podívá."),
                  ("Tady {n}, ještě dvě kola do přestávky. Snad je na konečné teplá káva.", "Neboj {n}, kávovar jede.")],
    },
    "hu": {
        "bus": "{n}-es busz", "control": "Diszpécser", "call": "Diszpécser a busznak.", "call_line": "Diszpécser, {ln} vonal.",
        "stop_empty": "Következő megálló: {stop}. Senki sem vár.",
        "stop_crowd": "Diszpécser a busznak. Következő megálló: {stop}, nagy a tömeg, {p} utas vár.",
        "stop_pax": "Következő megálló: {stop}, {p} utas vár.",
        "stop_dist": "Következő megálló: {stop}, körülbelül {m} méter.",
        "stop": "Következő megálló: {stop}.",
        "jam_stand": "Diszpécser a busznak. Figyelem, körülbelül {m} méterre áll a forgalom.",
        "jam": "Diszpécser a busznak. Figyelem, torlódás körülbelül {m} méterre, az átlagsebesség {v} kilométer per óra.",
        "conn_here": "Átszállás. A {ln} vonal megérkezett, megálló: {stop}. Kérem, várjon egy kicsit.",
        "conn_eta": "Átszállás. A {ln} vonal körülbelül {s} másodperc múlva érkezik, megálló: {stop}.",
        "behind": "A mögötted haladó busz {m} méterre megközelített. Tartsd a tempót.",
        "ahead": "Figyelem, a buszok összetorlódtak. Az előtted haladó busz {m} méterre van. Kérem, lassíts egy kicsit.",
        "early": "Figyelem, a menetrendhez képest sietsz: {dur}. Kérem, várj a következő megállóban.",
        "late": "Késés: {dur}.",
        "late_crit": "Nagy késés: {dur}. Kérem, állj rövidebb ideig a megállókban.",
        "crash": "Diszpécser a busznak. Erős ütközést észleltünk. Azonnal ellenőrizd a járművet.",
        "slip": "Figyelem, csúszós az út ezen a szakaszon. A kerekek többször kipörögtek, vezess óvatosan.",
        "air": "Figyelem, alacsony a féklevegő nyomása: {x} bar. Várd meg, amíg a kompresszor feltölt.",
        "hot": "Figyelem, a motor hőmérséklete {x} fok. Csökkentsd a terhelést, és ellenőrizd a hűtést.",
        "speed_lim": "Diszpécser a busznak. Figyelem, a sebességed {v}, a megengedett {lim}. Kérem, lassíts.",
        "speed": "Diszpécser a busznak. Figyelem, a sebességed {v} kilométer per óra. Kérem, lassíts.",
        "red": "Diszpécser a busznak. Áthaladás a piros lámpán, rögzítettük. Kérem, figyelj a jelzőlámpákra.",
        "pass_jam": ["Szia kolléga, itt a {n}. Az előtted lévő kereszteződés kezd bedugulni, figyelj.",
                     "Üdv, itt a {n}. Elöl lassul a forgalom, tarts távolságot."],
        "pass_clear": ["Szia kolléga, itt a {n}. Előtted szabad az út.",
                       "Nyugodt műszakot, itt a {n}, elöl minden simán megy."],
        "stuck": [("Diszpécser, itt a {n}. Egy perce állok a dugóban, a közelben: {stop}.", "Értettem {n}, feljegyeztem. Ha elindul, menj tovább."),
                  ("Itt a {n}. Teljesen áll a forgalom, a közelben: {stop}, pár percet késni fogok.", "Rendben {n}, köszönöm a jelzést.")],
        "bunch": [("Diszpécser, {n}, {ln} vonal. Szorosan a kolléga mögött haladsz, tarts egy kis távolságot.", "Értettem, a {n} lassít."),
                  ("{n}, {ln} vonal, várj egy kicsit a következő megállóban.", "Értettem diszpécser, várok egy kicsit.")],
        "dwell": [("Diszpécser, itt a {n}. Sok az utas, megálló: {stop}, tovább tart a felszállás.", "Értettem {n}, nyugodtan, a biztonság az első.")],
        "quiet": [("Itt a {n}, {ln} vonal. Ma nyugalom van, alig van forgalom.", "Jó hallani {n}, nyugodt utat."),
                  ("Diszpécser, itt a {n}. A hátsó klíma megint szabadságon van, kérem, írják fel a műhelynek.", "Felírtam {n}, a műhely megnézi."),
                  ("Itt a {n}, még két kör a szünetig. Remélem, meleg a kávé a végállomáson.", "Ne aggódj {n}, megy a kávéfőző.")],
    },
    "fr": {
        "bus": "Bus {n}", "control": "Régulation", "call": "Régulation au bus.", "call_line": "Régulation à la ligne {ln}.",
        "stop_empty": "Prochain arrêt {stop}. Personne n'attend.",
        "stop_crowd": "Régulation au bus. Prochain arrêt {stop}, forte affluence, voyageurs en attente : {p}.",
        "stop_pax": "Prochain arrêt {stop}, voyageurs en attente : {p}.",
        "stop_dist": "Prochain arrêt {stop} dans environ {m} mètres.",
        "stop": "Prochain arrêt {stop}.",
        "jam_stand": "Régulation au bus. Attention, circulation à l'arrêt dans environ {m} mètres.",
        "jam": "Régulation au bus. Attention, bouchon dans environ {m} mètres, vitesse moyenne {v} kilomètres heure.",
        "conn_here": "Correspondance. La ligne {ln} est à l'arrêt {stop}. Merci d'attendre un instant.",
        "conn_eta": "Correspondance. La ligne {ln} sera à l'arrêt {stop} dans environ {s} secondes.",
        "behind": "Le bus derrière vous s'est rapproché à {m} mètres. Gardez votre rythme.",
        "ahead": "Attention, les bus se suivent de trop près. Le bus devant est à {m} mètres. Ralentissez un peu.",
        "early": "Attention, vous êtes en avance : {dur}. Merci d'attendre au prochain arrêt.",
        "late": "Retard : {dur}.",
        "late_crit": "Retard important : {dur}. Merci de raccourcir les arrêts.",
        "crash": "Régulation au bus. Choc violent enregistré. Contrôlez immédiatement le véhicule.",
        "slip": "Attention, chaussée glissante sur ce tronçon. Pertes d'adhérence répétées, roulez prudemment.",
        "air": "Attention, pression d'air des freins basse : {x} bar. Attendez le compresseur.",
        "hot": "Attention, température du moteur : {x} degrés. Réduisez la charge et contrôlez le refroidissement.",
        "speed_lim": "Régulation au bus. Attention, vitesse {v}, limite {lim}. Merci de ralentir.",
        "speed": "Régulation au bus. Attention, vitesse {v} kilomètres heure. Merci de ralentir.",
        "red": "Régulation au bus. Passage au feu rouge enregistré. Respectez la signalisation.",
        "pass_jam": ["Salut collègue, ici le {n}. Ça commence à bloquer au carrefour devant toi, fais attention.",
                     "Bonjour, ici le {n}. Ça ralentit devant, garde tes distances."],
        "pass_clear": ["Salut collègue, ici le {n}. La voie est libre devant toi.",
                       "Bon service, ici le {n}, devant ça roule bien."],
        "stuck": [("Régulation, ici le {n}. Bloqué dans un bouchon depuis une minute, vers {stop}.", "Bien reçu {n}, c'est noté. Repars dès que ça avance."),
                  ("Ici le {n}. Circulation à l'arrêt, vers {stop}, je vais perdre quelques minutes.", "Compris {n}, merci pour l'info.")],
        "bunch": [("Régulation au {n}, ligne {ln}. Tu colles le collègue devant, laisse un peu d'espace.", "Bien reçu, le {n} ralentit."),
                  ("Bus {n}, ligne {ln}, attends un peu au prochain arrêt.", "Compris régulation, j'attends un instant.")],
        "dwell": [("Régulation, ici le {n}. Beaucoup de monde, arrêt {stop}, la montée prend plus de temps.", "Bien reçu {n}, tranquille, la sécurité d'abord.")],
        "quiet": [("Ici le {n}, ligne {ln}. Tout est calme aujourd'hui, presque pas de circulation.", "Ça fait plaisir {n}, bonne route."),
                  ("Régulation, ici le {n}. La clim à l'arrière est encore en vacances, à noter pour l'atelier.", "C'est noté {n}, l'atelier regardera."),
                  ("Ici le {n}, encore deux tours avant la pause. J'espère que le café est chaud au terminus.", "T'inquiète {n}, la machine tourne.")],
    },
    "ru": {
        "bus": "Автобус {n}", "control": "Диспетчер", "call": "Диспетчер автобусу.", "call_line": "Диспетчер, маршрут {ln}.",
        "stop_empty": "Следующая остановка {stop}. Никто не ждёт.",
        "stop_crowd": "Диспетчер автобусу. Следующая остановка {stop}, много людей, ожидают пассажиров: {p}.",
        "stop_pax": "Следующая остановка {stop}, ожидают пассажиров: {p}.",
        "stop_dist": "Следующая остановка {stop}, примерно через {m} метров.",
        "stop": "Следующая остановка {stop}.",
        "jam_stand": "Диспетчер автобусу. Внимание, примерно через {m} метров движение стоит.",
        "jam": "Диспетчер автобусу. Внимание, затор примерно через {m} метров, средняя скорость {v} километров в час.",
        "conn_here": "Пересадка. Маршрут {ln} прибыл на остановку {stop}. Подождите немного, пожалуйста.",
        "conn_eta": "Пересадка. Маршрут {ln} будет на остановке {stop} примерно через {s} секунд.",
        "behind": "Автобус сзади приблизился на {m} метров. Держите темп.",
        "ahead": "Внимание, автобусы идут слишком близко. До автобуса впереди {m} метров. Немного сбавьте скорость.",
        "early": "Внимание, вы идёте раньше графика: {dur}. Подождите на следующей остановке.",
        "late": "Опоздание: {dur}.",
        "late_crit": "Большое опоздание: {dur}. Сократите стоянки на остановках.",
        "crash": "Диспетчер автобусу. Зафиксирован сильный удар. Немедленно проверьте машину.",
        "slip": "Внимание, на этом участке скользко. Колёса несколько раз теряли сцепление, ведите осторожно.",
        "air": "Внимание, низкое давление воздуха в тормозах: {x} бар. Дождитесь компрессора.",
        "hot": "Внимание, температура двигателя: {x} градусов. Снизьте нагрузку и проверьте охлаждение.",
        "speed_lim": "Диспетчер автобусу. Внимание, скорость {v}, ограничение {lim}. Сбавьте скорость.",
        "speed": "Диспетчер автобусу. Внимание, скорость {v} километров в час. Сбавьте скорость.",
        "red": "Диспетчер автобусу. Зафиксирован проезд на красный свет. Следите за светофорами.",
        "pass_jam": ["Привет, коллега, это {n}. Перекрёсток впереди забивается, будь внимателен.",
                     "Здорово, это {n}. Впереди движение встаёт, держи дистанцию."],
        "pass_clear": ["Привет, коллега, это {n}. Впереди дорога свободна.",
                       "Спокойной смены, это {n}, впереди всё чисто."],
        "stuck": [("Диспетчер, это {n}. Минуту стою в пробке, район: {stop}.", "Принял, {n}, записал. Как поедет, продолжай."),
                  ("Это {n}. Движение встало, район: {stop}, потеряю пару минут.", "Понял, {n}, спасибо за сообщение.")],
        "bunch": [("Диспетчер, {n}, маршрут {ln}. Идёшь вплотную за коллегой, сделай дистанцию.", "Принял, {n} сбавляет."),
                  ("{n}, маршрут {ln}, постой немного на следующей остановке.", "Понял, диспетчер, немного постою.")],
        "dwell": [("Диспетчер, это {n}. Много людей, остановка {stop}, посадка займёт больше времени.", "Принял, {n}, не спеши, безопасность важнее.")],
        "quiet": [("Это {n}, маршрут {ln}. Сегодня спокойно, машин почти нет.", "Рад слышать, {n}, спокойной дороги."),
                  ("Диспетчер, это {n}. Кондиционер сзади опять в отпуске, запишите для мастерской.", "Записал, {n}, мастерская посмотрит."),
                  ("Это {n}, ещё два круга до перерыва. Надеюсь, на конечной есть горячий чай.", "Не волнуйся, {n}, чайник уже кипит.")],
    },
}

VOICES = {
    "pl": ("Polski", ("pl-PL-ZofiaNeural", "Zofia ♀"), ("pl-PL-MarekNeural", "Marek ♂")),
    "cs": ("Čeština", ("cs-CZ-VlastaNeural", "Vlasta ♀"), ("cs-CZ-AntoninNeural", "Antonín ♂")),
    "hu": ("Magyar", ("hu-HU-NoemiNeural", "Noémi ♀"), ("hu-HU-TamasNeural", "Tamás ♂")),
    "fr": ("Français", ("fr-FR-YvetteNeural", "Yvette ♀"), ("fr-FR-YvesNeural", "Yves ♂")),
    "ru": ("Русский", ("ru-RU-SvetlanaNeural", "Светлана ♀"), ("ru-RU-DmitryNeural", "Дмитрий ♂")),
}

# rate and pitch of the 6 drivers, m = man, f = woman
DRIVERS = (("m", "-2%", "-10Hz"), ("f", "+6%", "+4Hz"), ("m", "+12%", "+5Hz"),
           ("m", "-6%", "-5Hz"), ("f", "-3%", "-6Hz"), ("m", "+8%", "+10Hz"))
LANGS = tuple(TEXT)


def catalog(lang):
    """entry for VOICE_CATALOG"""
    name, *voices = VOICES[lang]
    return {"label": name, "short": lang.upper(), "default_voice": voices[0][0],
            "voices": [{"id": v, "label": t} for v, t in voices]}


def drivers(lang, mics):
    """6 driver voices made from the two voices of the language"""
    _name, woman, man = VOICES[lang]
    return [{"id": f"{lang}_drv_{i}", "name": (man if g == "m" else woman)[1], "voice": (man if g == "m" else woman)[0],
             "rate": rate, "pitch": pitch, "mic": mics[i]} for i, (g, rate, pitch) in enumerate(DRIVERS)]


def control(lang):
    return TEXT[lang]["control"]


def bus_label(lang, num):
    return TEXT[lang]["bus"].format(n=num)


def speech(lang, meta, title="", level="INFO"):
    """announcement for the player"""
    t = TEXT[lang]
    cat = str(meta.get("category") or "").lower()
    sub = str(meta.get("subtype") or "").lower()
    line = str(meta.get("line") or "").strip()
    call = t["call_line"].format(ln=line) if line else t["call"]

    def val(key, default):
        v = meta.get(key)
        return default if v is None else v

    if cat == "stop_brief":
        stop, pax, dist = meta.get("stop_name") or "", meta.get("passengers"), meta.get("dist_m")
        if pax is not None and int(pax) <= 0 or sub == "empty":
            return t["stop_empty"].format(stop=stop)
        if pax is not None:
            return t["stop_crowd" if sub == "crowded" else "stop_pax"].format(stop=stop, p=int(pax))
        return t["stop_dist"].format(stop=stop, m=int(dist)) if dist is not None else t["stop"].format(stop=stop)
    if cat == "traffic":
        v = int(val("avg_kmh", 6))
        return t["jam_stand" if v <= 1 else "jam"].format(m=int(val("dist_m", 250)), v=v)
    if cat == "transfer":
        return t["conn_here" if sub == "arrived" else "conn_eta"].format(
            ln=meta.get("target_line") or "", stop=meta.get("stop_name") or "", s=int(val("eta_s", 45)))
    if cat == "bunching":
        back = sub == "behind" or meta.get("heading_rel") == "behind"
        return f"{call} " + t["behind" if back else "ahead"].format(m=int(val("dist_m", 180)))
    if cat == "schedule":
        if sub == "early":
            return t["early"].format(dur=duration(lang, val("delay_s", 120)))
        crit = sub == "late_crit" or level == "CRIT"
        return f"{call} " + t["late_crit" if crit else "late"].format(dur=duration(lang, val("delay_s", 180)))
    if cat == "health" and sub in ("crash", "slip"):
        return t[sub]
    if cat == "health" and sub == "air_low":
        return t["air"].format(x=f"{float(val('air_bar', 5.8)):.1f}".replace(".", ","))
    if cat == "health" and sub == "eng_hot":
        return t["hot"].format(x=int(round(float(val("eng_temp", 99)))))
    if cat == "violation" and sub == "speeding":
        lim = meta.get("spd_lim")
        return t["speed_lim" if lim else "speed"].format(v=int(round(float(val("spd_kmh", 70)))), lim=int(lim or 0))
    if cat == "violation" and sub == "red_light":
        return t["red"]
    return f"{call} {title}".strip()


_last = {}


def talk(lang, kind, num="", line="", stop=""):
    """radio talk between buses: one text for pass_*, else (question, answer). not the same twice"""
    pool = TEXT[lang][kind]
    if not line and kind == "quiet":
        pool = pool[1:]         # the first one names the line
    idx = [i for i in range(len(pool)) if i != _last.get((lang, kind))] or [0]
    i = random.choice(idx)
    _last[(lang, kind)] = i
    # without a stop name the part that names it goes away
    out = []
    for text in (pool[i] if isinstance(pool[i], tuple) else (pool[i],)):
        if not stop and "{stop}" in text:
            head, _, tail = text.partition("{stop}")
            text = head.rsplit(",", 1)[0] + tail
        out.append(text.format(n=num, ln=line, stop=stop))
    return tuple(out) if isinstance(pool[i], tuple) else out[0]
