// AEGIS setup: copies the plugins into OpenOMSI, updates and removes them again
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Rasthoth
// - finds the game by itself, needs no admin rights, sends nothing anywhere
// - remembers a checksum of every file it installed. a file the player changed is never lost, it goes to aegis_backup
// - settings live in files the setup does not install, so updates keep them
// options: /S no windows, /D=folder game folder, /uninstall, /settings also delete the settings (with /S /uninstall)
#include <windows.h>
#include <commctrl.h>
#include <shellapi.h>
#include <shobjidl.h>
#include <tlhelp32.h>
#include <cstdint>
#include <atomic>
#include <cstdio>
#include <functional>
#include <map>
#include <string>
#include <vector>

using str = std::wstring;

// ---- texts: english, turkish, german, polish, czech, hungarian, french, russian ----
enum Txt { INSTALL_TO, INSTALL, UPDATE, OTHER_FOLDER, UNINSTALL, DOWNLOAD, NOT_FOUND, BAD_FOLDER, RUNNING, DONE, DONE_INFO, FAILED, REMOVE_Q, REMOVE_INFO, DEL_SETTINGS, REMOVED, KEPT, SOURCE, WORKING, FROZEN };
static const wchar_t* const TEXTS[][8] = {
    {L"Folder of the game:\n%s", L"Oyunun klasörü:\n%s", L"Ordner des Spiels:\n%s", L"Folder gry:\n%s", L"Složka hry:\n%s", L"A játék mappája:\n%s", L"Dossier du jeu :\n%s", L"Папка игры:\n%s"},
    {L"Install", L"Kur", L"Installieren", L"Zainstaluj", L"Nainstalovat", L"Telepítés", L"Installer", L"Установить"},
    {L"Update", L"Güncelle", L"Aktualisieren", L"Zaktualizuj", L"Aktualizovat", L"Frissítés", L"Mettre à jour", L"Обновить"},
    {L"Choose another folder", L"Başka klasör seç", L"Anderen Ordner wählen", L"Wybierz inny folder", L"Vybrat jinou složku", L"Másik mappa választása", L"Choisir un autre dossier", L"Выбрать другую папку"},
    {L"Uninstall", L"Kaldır", L"Deinstallieren", L"Odinstaluj", L"Odinstalovat", L"Eltávolítás", L"Désinstaller", L"Удалить"},
    {L"Also download what is missing: %s", L"Eksik olanları da indir: %s", L"Fehlendes auch herunterladen: %s", L"Pobierz też brakujące: %s", L"Stáhnout i to, co chybí: %s", L"A hiányzók letöltése is: %s", L"Télécharger aussi ce qui manque : %s", L"Скачать недостающее: %s"},
    {L"OpenOMSI was not found. Choose the folder with openomsi.exe.", L"OpenOMSI bulunamadı. openomsi.exe dosyasının olduğu klasörü seç.", L"OpenOMSI wurde nicht gefunden. Wähle den Ordner mit openomsi.exe.", L"Nie znaleziono OpenOMSI. Wybierz folder z openomsi.exe.", L"OpenOMSI nebylo nalezeno. Vyberte složku s openomsi.exe.", L"Az OpenOMSI nem található. Válaszd ki az openomsi.exe mappáját.", L"OpenOMSI est introuvable. Choisissez le dossier contenant openomsi.exe.", L"OpenOMSI не найден. Выберите папку с openomsi.exe."},
    {L"There is no openomsi.exe in this folder.", L"Bu klasörde openomsi.exe yok.", L"In diesem Ordner gibt es keine openomsi.exe.", L"W tym folderze nie ma openomsi.exe.", L"V této složce není openomsi.exe.", L"Ebben a mappában nincs openomsi.exe.", L"Il n'y a pas d'openomsi.exe dans ce dossier.", L"В этой папке нет openomsi.exe."},
    {L"Close the game first, then try again.", L"Önce oyunu kapat, sonra tekrar dene.", L"Schließe zuerst das Spiel und versuche es dann erneut.", L"Najpierw zamknij grę, potem spróbuj ponownie.", L"Nejprve zavřete hru a pak to zkuste znovu.", L"Előbb zárd be a játékot, aztán próbáld újra.", L"Fermez d'abord le jeu, puis réessayez.", L"Сначала закройте игру, затем повторите."},
    {L"AEGIS is installed.", L"AEGIS kuruldu.", L"AEGIS ist installiert.", L"AEGIS zainstalowano.", L"AEGIS je nainstalován.", L"Az AEGIS telepítve.", L"AEGIS est installé.", L"AEGIS установлен."},
    {L"Start the game and allow the two helper programs when it asks. Alt+L opens the menu for the language and the keys.", L"Oyunu aç, sorduğunda iki yardımcı programa izin ver. Dil ve tuş menüsü Alt+L ile açılır.", L"Starte das Spiel und erlaube die zwei Hilfsprogramme, wenn es fragt. Alt+L öffnet das Menü für Sprache und Tasten.", L"Uruchom grę i zezwól na dwa programy pomocnicze, gdy zapyta. Alt+L otwiera menu języka i klawiszy.", L"Spusťte hru a povolte dva pomocné programy, až se zeptá. Alt+L otevře nabídku jazyka a kláves.", L"Indítsd el a játékot, és engedélyezd a két segédprogramot, amikor kéri. Az Alt+L nyitja a nyelv és a billentyűk menüjét.", L"Lancez le jeu et autorisez les deux programmes auxiliaires quand il le demande. Alt+L ouvre le menu de la langue et des touches.", L"Запустите игру и разрешите две вспомогательные программы, когда она спросит. Alt+L открывает меню языка и клавиш."},
    {L"This file could not be written:\n%s", L"Bu dosya yazılamadı:\n%s", L"Diese Datei konnte nicht geschrieben werden:\n%s", L"Nie można zapisać pliku:\n%s", L"Tento soubor nelze zapsat:\n%s", L"Ez a fájl nem írható:\n%s", L"Impossible d'écrire ce fichier :\n%s", L"Не удалось записать файл:\n%s"},
    {L"Remove AEGIS from OpenOMSI?", L"AEGIS, OpenOMSI'den kaldırılsın mı?", L"AEGIS aus OpenOMSI entfernen?", L"Usunąć AEGIS z OpenOMSI?", L"Odebrat AEGIS z OpenOMSI?", L"Eltávolítod az AEGIS-t az OpenOMSI-ből?", L"Retirer AEGIS d'OpenOMSI ?", L"Удалить AEGIS из OpenOMSI?"},
    {L"Other plugins are not touched.", L"Diğer eklentilere dokunulmaz.", L"Andere Plugins bleiben unberührt.", L"Inne wtyczki pozostaną nietknięte.", L"Ostatní pluginy zůstanou beze změny.", L"A többi bővítmény érintetlen marad.", L"Les autres plugins ne sont pas touchés.", L"Другие плагины не затрагиваются."},
    {L"Also delete my settings and keys", L"Ayarlarımı ve tuşlarımı da sil", L"Auch meine Einstellungen und Tasten löschen", L"Usuń też moje ustawienia i klawisze", L"Smazat i moje nastavení a klávesy", L"A beállításaim és billentyűim törlése is", L"Supprimer aussi mes réglages et touches", L"Удалить также мои настройки и клавиши"},
    {L"AEGIS was removed.", L"AEGIS kaldırıldı.", L"AEGIS wurde entfernt.", L"AEGIS usunięto.", L"AEGIS byl odebrán.", L"Az AEGIS eltávolítva.", L"AEGIS a été retiré.", L"AEGIS удалён."},
    {L"Files you had changed were kept here:\n%s", L"Değiştirdiğin dosyalar burada saklandı:\n%s", L"Von dir geänderte Dateien liegen jetzt hier:\n%s", L"Zmienione przez ciebie pliki zachowano tutaj:\n%s", L"Vámi změněné soubory jsou uloženy zde:\n%s", L"Az általad módosított fájlok itt vannak:\n%s", L"Les fichiers que vous aviez modifiés sont ici :\n%s", L"Изменённые вами файлы сохранены здесь:\n%s"},
    {L"Free software under the GPL-3.0. Source code: %s", L"GPL-3.0 lisanslı özgür yazılım. Kaynak kodu: %s", L"Freie Software unter der GPL-3.0. Quellcode: %s", L"Wolne oprogramowanie na licencji GPL-3.0. Kod źródłowy: %s", L"Svobodný software pod GPL-3.0. Zdrojový kód: %s", L"Szabad szoftver, GPL-3.0. Forráskód: %s", L"Logiciel libre sous GPL-3.0. Code source : %s", L"Свободное ПО, GPL-3.0. Исходный код: %s"},
    {L"Working...", L"Çalışıyor...", L"Bitte warten...", L"Proszę czekać...", L"Čekejte prosím...", L"Kérlek, várj...", L"Veuillez patienter...", L"Подождите..."},
    {L"This takes a few seconds. If this window freezes, your antivirus has stopped the setup and wants your decision.", L"Birkaç saniye sürer. Bu pencere donarsa antivirüsün setup'ı durdurmuş ve senin kararını bekliyor demektir.", L"Das dauert ein paar Sekunden. Wenn dieses Fenster einfriert, hat dein Virenschutz das Setup angehalten und wartet auf deine Entscheidung.", L"To potrwa kilka sekund. Jeśli to okno się zawiesi, antywirus zatrzymał instalator i czeka na twoją decyzję.", L"Trvá to několik sekund. Pokud toto okno zamrzne, antivirus instalaci zastavil a čeká na vaše rozhodnutí.", L"Ez néhány másodperc. Ha ez az ablak lefagy, a vírusirtó megállította a telepítőt, és a döntésedre vár.", L"Cela prend quelques secondes. Si cette fenêtre se fige, votre antivirus a arrêté l'installation et attend votre décision.", L"Это займёт несколько секунд. Если окно зависло, антивирус остановил установку и ждёт вашего решения."},
};
static int g_lang = 0;
static bool g_silent = false;
static str T(Txt t, const str& a = L"") {
    str s = TEXTS[t][g_lang];
    const size_t k = s.find(L"%s");
    return k == str::npos ? s : s.replace(k, 2, a);
}
static void pickLanguage() {
    static const int ids[] = {LANG_ENGLISH, LANG_TURKISH, LANG_GERMAN, LANG_POLISH, LANG_CZECH, LANG_HUNGARIAN, LANG_FRENCH, LANG_RUSSIAN};
    for (int i = 0; i < 8; ++i) if (PRIMARYLANGID(GetUserDefaultUILanguage()) == ids[i]) g_lang = i;
}

// ---- files ----
static const wchar_t* const APP = L"AEGIS for OpenOMSI";
static const wchar_t* const REG = L"Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\AEGIS-OpenOMSI";
static const wchar_t* const HOME = L"\\aegis_uninstall";     // our own folder: list of files, uninstaller, license

static bool exists(const str& p) { return GetFileAttributesW(p.c_str()) != INVALID_FILE_ATTRIBUTES; }
static str parent(const str& p) { const size_t k = p.find_last_of(L'\\'); return k == str::npos ? L"" : p.substr(0, k); }
static void makeDirs(const str& d) { if (d.size() < 4 || exists(d)) return; makeDirs(parent(d)); CreateDirectoryW(d.c_str(), nullptr); }
static str wide(const std::string& s) { str o(MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), nullptr, 0), 0); MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), &o[0], (int)o.size()); return o; }
static std::string utf8(const str& s) { std::string o(WideCharToMultiByte(CP_UTF8, 0, s.data(), (int)s.size(), nullptr, 0, nullptr, nullptr), 0); WideCharToMultiByte(CP_UTF8, 0, s.data(), (int)s.size(), &o[0], (int)o.size(), nullptr, nullptr); return o; }

static bool readAll(const str& p, std::string& o) {
    HANDLE h = CreateFileW(p.c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, nullptr, OPEN_EXISTING, 0, nullptr);
    if (h == INVALID_HANDLE_VALUE) return false;
    DWORD n = 0; o.resize(GetFileSize(h, nullptr));
    const bool ok = ReadFile(h, &o[0], (DWORD)o.size(), &n, nullptr) && n == o.size();
    CloseHandle(h);
    return ok;
}
// writes next to the target first, so a full disk never leaves half a file
static bool writeAll(const str& p, const char* d, size_t n) {
    makeDirs(parent(p));
    const str tmp = p + L".aegisnew";
    HANDLE h = CreateFileW(tmp.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, 0, nullptr);
    if (h == INVALID_HANDLE_VALUE) return false;
    DWORD w = 0;
    const bool ok = WriteFile(h, d, (DWORD)n, &w, nullptr) && w == n;
    CloseHandle(h);
    if (ok && MoveFileExW(tmp.c_str(), p.c_str(), MOVEFILE_REPLACE_EXISTING)) return true;
    DeleteFileW(tmp.c_str());
    return false;
}
static uint64_t sum(const char* d, size_t n) { uint64_t h = 1469598103934665603ull; for (size_t i = 0; i < n; ++i) h = (h ^ (unsigned char)d[i]) * 1099511628211ull; return h; }

// half files of a setup that was stopped
static void dropHalf(const str& p) { DeleteFileW((p + L".aegisnew").c_str()); }

struct Item { str path; const char* data; size_t size; };
// payload made by build.py: "path\n size\n" + bytes, one after the other
static std::vector<Item> payload() {
    std::vector<Item> o;
    HRSRC r = FindResourceW(nullptr, L"PAYLOAD", RT_RCDATA);
    if (!r) return o;
    const char* p = (const char*)LockResource(LoadResource(nullptr, r));
    const char* e = p + SizeofResource(nullptr, r);
    while (p < e) {
        const char* a = (const char*)memchr(p, '\n', e - p);
        const char* b = a ? (const char*)memchr(a + 1, '\n', e - a - 1) : nullptr;
        if (!b) return {};
        const size_t n = strtoull(a + 1, nullptr, 10);
        if (n > (size_t)(e - b - 1)) return {};
        o.push_back({wide(std::string(p, a)), b + 1, n});
        p = b + 1 + n;
    }
    return o;
}

using Sums = std::map<str, uint64_t>;
static Sums installed(const str& dir) {
    Sums o; std::string t;
    if (!readAll(dir + HOME + L"\\files.txt", t)) return o;
    for (size_t i = 0; i < t.size();) {
        size_t e = t.find('\n', i); if (e == std::string::npos) e = t.size();
        const std::string l = t.substr(i, e - i); i = e + 1;
        if (l.size() < 18 || l[16] != ' ') continue;
        const str p = wide(l.substr(17));
        if (p.find(L"..") == str::npos && p.find(L':') == str::npos && p[0] != L'\\') o[p] = strtoull(l.substr(0, 16).c_str(), nullptr, 16);
    }
    return o;
}

// moves a file the player changed out of the way
static str g_backup;
static bool backup(const str& dir, const str& rel) {
    if (g_backup.empty()) {
        SYSTEMTIME t; GetLocalTime(&t); wchar_t b[64];
        swprintf(b, 64, L"\\aegis_backup\\%04d-%02d-%02d %02d-%02d-%02d", t.wYear, t.wMonth, t.wDay, t.wHour, t.wMinute, t.wSecond);
        g_backup = dir + b;
        for (int i = 2; exists(g_backup); ++i) g_backup = dir + b + L" (" + std::to_wstring(i) + L")";
    }
    const str to = g_backup + L"\\" + rel;
    makeDirs(parent(to));
    return CopyFileW((dir + L"\\" + rel).c_str(), to.c_str(), TRUE);
}

// the game or a helper of it still runs from this folder
static bool running(const str& dir) {
    bool hit = false;
    HANDLE s = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    PROCESSENTRY32W e{}; e.dwSize = sizeof e;
    for (BOOL ok = Process32FirstW(s, &e); ok && !hit; ok = Process32NextW(s, &e)) {
        if (_wcsicmp(e.szExeFile, L"openomsi.exe") && _wcsicmp(e.szExeFile, L"aegis_cockpit.exe") && _wcsicmp(e.szExeFile, L"aegis_fm_bridge.exe")) continue;
        HANDLE p = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, e.th32ProcessID);
        wchar_t n[1024]; DWORD c = 1024;
        if (p && QueryFullProcessImageNameW(p, 0, n, &c) && !_wcsnicmp(n, (dir + L"\\").c_str(), dir.size() + 1)) hit = true;
        if (p) CloseHandle(p);
    }
    CloseHandle(s);
    return hit;
}

// ---- where is the game ----
static str regText(HKEY root, const wchar_t* key, const wchar_t* name) {
    wchar_t b[1024]; DWORD n = sizeof b;
    return RegGetValueW(root, key, name, RRF_RT_REG_SZ, nullptr, b, &n) == ERROR_SUCCESS ? str(b) : L"";
}
static bool isGame(const str& d) { return !d.empty() && exists(d + L"\\openomsi.exe"); }
static str trim(str d) { while (d.size() > 3 && (d.back() == L'\\' || d.back() == L'"')) d.pop_back(); return d; }
static str findGame() {
    const wchar_t* k = L"Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\openOMSI";
    wchar_t self[1024]; GetModuleFileNameW(nullptr, self, 1024);
    wchar_t local[1024] = L""; GetEnvironmentVariableW(L"LOCALAPPDATA", local, 1024);
    for (const str& d : {trim(regText(HKEY_CURRENT_USER, REG, L"InstallLocation")), trim(regText(HKEY_CURRENT_USER, k, L"InstallLocation")),
                         trim(regText(HKEY_LOCAL_MACHINE, k, L"InstallLocation")), str(local) + L"\\Programs\\openOMSI", parent(self)})
        if (isGame(d)) return d;
    return L"";
}
static str askFolder() {
    str o; IFileOpenDialog* d = nullptr;
    if (FAILED(CoCreateInstance(CLSID_FileOpenDialog, nullptr, CLSCTX_ALL, IID_PPV_ARGS(&d)))) return o;
    DWORD f = 0; d->GetOptions(&f); d->SetOptions(f | FOS_PICKFOLDERS | FOS_FORCEFILESYSTEM);
    d->SetTitle(T(NOT_FOUND).c_str());
    IShellItem* i = nullptr; PWSTR p = nullptr;
    if (SUCCEEDED(d->Show(nullptr)) && SUCCEEDED(d->GetResult(&i))) { if (SUCCEEDED(i->GetDisplayName(SIGDN_FILESYSPATH, &p))) { o = trim(p); CoTaskMemFree(p); } i->Release(); }
    d->Release();
    return o;
}

// ---- windows ----
static void say(const str& head, const str& text, bool error = false) {
    if (g_silent) { fwprintf(stderr, L"%ls\n%ls\n", head.c_str(), text.c_str()); return; }
    TaskDialog(nullptr, nullptr, APP, head.c_str(), text.c_str(), TDCBF_OK_BUTTON, error ? TD_WARNING_ICON : TD_INFORMATION_ICON, nullptr);
}
static int ask(const str& head, const str& text, const std::vector<std::pair<int, str>>& buttons, const str& check, bool* checked, const str& foot) {
    std::vector<TASKDIALOG_BUTTON> b; for (auto& x : buttons) b.push_back({x.first, x.second.c_str()});
    TASKDIALOGCONFIG c{}; c.cbSize = sizeof c;
    c.dwFlags = TDF_USE_COMMAND_LINKS | TDF_ALLOW_DIALOG_CANCELLATION | (checked && *checked ? TDF_VERIFICATION_FLAG_CHECKED : 0);
    c.dwCommonButtons = TDCBF_CANCEL_BUTTON;
    c.pszWindowTitle = APP; c.pszMainInstruction = head.c_str(); c.pszContent = text.c_str();
    c.pButtons = b.data(); c.cButtons = (UINT)b.size(); c.nDefaultButton = buttons[0].first;
    if (!check.empty()) c.pszVerificationText = check.c_str();
    if (!foot.empty()) c.pszFooter = foot.c_str();
    int r = IDCANCEL; BOOL v = FALSE;
    if (FAILED(TaskDialogIndirect(&c, &r, nullptr, &v))) return IDCANCEL;
    if (checked) *checked = v;
    return r;
}

// does the work in the background and shows a bar meanwhile
static std::atomic<int> g_percent{0};
struct Job { std::function<void()> fn; std::atomic<bool> done{false}; };
static DWORD WINAPI jobThread(LPVOID p) { auto* j = (Job*)p; j->fn(); j->done = true; return 0; }
static HRESULT CALLBACK jobWindow(HWND h, UINT m, WPARAM, LPARAM, LONG_PTR ref) {
    auto* j = (Job*)ref;
    if (m == TDN_CREATED) {
        SendMessageW(h, TDM_ENABLE_BUTTON, IDCLOSE, FALSE);
        HANDLE t = CreateThread(nullptr, 0, jobThread, j, 0, nullptr);
        if (t) CloseHandle(t); else jobThread(j);
    }
    if (m == TDN_TIMER) {
        SendMessageW(h, TDM_SET_PROGRESS_BAR_POS, g_percent, 0);
        if (j->done) { SendMessageW(h, TDM_ENABLE_BUTTON, IDCLOSE, TRUE); SendMessageW(h, TDM_CLICK_BUTTON, IDCLOSE, 0); }
    }
    return m == TDN_BUTTON_CLICKED && !j->done ? S_FALSE : S_OK;
}
static void work(std::function<void()> fn) {
    Job j; j.fn = fn;
    if (!g_silent) {
        const str a = T(WORKING), b = T(FROZEN);
        TASKDIALOGCONFIG c{}; c.cbSize = sizeof c; c.dwFlags = TDF_SHOW_PROGRESS_BAR | TDF_CALLBACK_TIMER; c.dwCommonButtons = TDCBF_CLOSE_BUTTON;
        c.pszWindowTitle = APP; c.pszMainInstruction = a.c_str(); c.pszContent = b.c_str(); c.pfCallback = jobWindow; c.lpCallbackData = (LONG_PTR)&j;
        TaskDialogIndirect(&c, nullptr, nullptr, nullptr);
    }
    if (!j.done) fn();      // silent, or no window possible
}

// ---- programs the radio and the dispatcher need ----
static bool onPath(const wchar_t* exe) { wchar_t b[1024]; return SearchPathW(nullptr, exe, nullptr, 1024, b, nullptr) > 0; }
// windows has a fake python.exe that only opens the store, so ask it for its version
static bool havePython() {
    for (const wchar_t* c : {L"python.exe --version", L"py.exe --version"}) {
        str cmd = c; STARTUPINFOW s{}; s.cb = sizeof s; PROCESS_INFORMATION p{}; DWORD code = 1;
        if (!CreateProcessW(nullptr, &cmd[0], nullptr, nullptr, FALSE, CREATE_NO_WINDOW, nullptr, nullptr, &s, &p)) continue;
        if (WaitForSingleObject(p.hProcess, 5000) == WAIT_OBJECT_0) GetExitCodeProcess(p.hProcess, &code);
        CloseHandle(p.hThread); CloseHandle(p.hProcess);
        if (code == 0) return true;
    }
    return false;
}
// winget runs in its own window, the player sees and confirms everything there
static void download(const wchar_t* id) {
    str cmd = str(L"winget.exe install --exact --id ") + id;
    STARTUPINFOW s{}; s.cb = sizeof s; PROCESS_INFORMATION p{};
    if (!CreateProcessW(nullptr, &cmd[0], nullptr, nullptr, FALSE, CREATE_NEW_CONSOLE, nullptr, nullptr, &s, &p)) return;
    WaitForSingleObject(p.hProcess, INFINITE); CloseHandle(p.hThread); CloseHandle(p.hProcess);
}

// ---- install ----
static bool install(const str& dir, str& bad) {
    const auto items = payload();
    if (items.empty()) { bad = L"PAYLOAD"; return false; }
    const Sums old = installed(dir);
    std::string list;
    size_t count = 0;
    for (auto& it : items) {
        g_percent = int(count++ * 100 / items.size());
        const str to = dir + L"\\" + it.path;
        const uint64_t now = sum(it.data, it.size);
        dropHalf(to);
        std::string have;
        bool keep = false;
        const bool there = readAll(to, have);
        if (there && have.size() == it.size && !memcmp(have.data(), it.data, it.size)) keep = true;     // already the same, nothing to write
        else if (there) {
            auto k = old.find(it.path);
            const bool changed = k == old.end() || k->second != sum(have.data(), have.size());
            // own radio stations stay in use, everything else is replaced and kept as a copy
            keep = changed && k != old.end() && it.path == L"Plugins\\aegis_fm.data\\stations.json";
            if (changed && !keep && !backup(dir, it.path)) { bad = to; return false; }
        }
        if (!keep && !writeAll(to, it.data, it.size)) { bad = to; return false; }
        char b[32]; snprintf(b, 32, "%016llx ", (unsigned long long)now);
        list += b + utf8(it.path) + "\n";
    }
    // files of an older version that are gone now
    for (auto& o : old) {
        bool still = false; for (auto& it : items) still |= it.path == o.first;
        std::string have; const str p = dir + L"\\" + o.first;
        if (still || !readAll(p, have)) continue;
        if (sum(have.data(), have.size()) == o.second || backup(dir, o.first)) DeleteFileW(p.c_str());
    }
    wchar_t self[1024]; GetModuleFileNameW(nullptr, self, 1024);
    const str home = dir + HOME, un = home + L"\\aegis_uninstall.exe";
    if (!writeAll(home + L"\\files.txt", list.data(), list.size())) { bad = home; return false; }
    if (_wcsicmp(self, un.c_str())) CopyFileW(self, un.c_str(), FALSE);
    HKEY k;
    if (RegCreateKeyExW(HKEY_CURRENT_USER, REG, 0, nullptr, 0, KEY_WRITE, nullptr, &k, nullptr) == ERROR_SUCCESS) {
        auto set = [&](const wchar_t* n, const str& v) { RegSetValueExW(k, n, 0, REG_SZ, (const BYTE*)v.c_str(), (DWORD)((v.size() + 1) * 2)); };
        set(L"DisplayName", APP); set(L"DisplayVersion", L"" VERSION); set(L"Publisher", L"Rasthoth"); set(L"InstallLocation", dir);
        set(L"DisplayIcon", un); set(L"URLInfoAbout", L"" SOURCE_URL); set(L"UninstallString", L"\"" + un + L"\" /uninstall \"/D=" + dir + L"\"");
        DWORD one = 1; RegSetValueExW(k, L"NoModify", 0, REG_DWORD, (const BYTE*)&one, 4); RegSetValueExW(k, L"NoRepair", 0, REG_DWORD, (const BYTE*)&one, 4);
        RegCloseKey(k);
    }
    return true;
}

// ---- uninstall ----
static void removeTree(const str& d) {
    const DWORD at = GetFileAttributesW(d.c_str());
    if (at == INVALID_FILE_ATTRIBUTES || (at & FILE_ATTRIBUTE_REPARSE_POINT)) return;     // never follow links out of the folder
    WIN32_FIND_DATAW f; HANDLE h = FindFirstFileW((d + L"\\*").c_str(), &f);
    if (h == INVALID_HANDLE_VALUE) return;
    do {
        if (!wcscmp(f.cFileName, L".") || !wcscmp(f.cFileName, L"..")) continue;
        const str p = d + L"\\" + f.cFileName;
        if (f.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) continue;
        if (f.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) removeTree(p); else DeleteFileW(p.c_str());
    } while (FindNextFileW(h, &f));
    FindClose(h);
    RemoveDirectoryW(d.c_str());
}
static void uninstall(const str& dir, bool settings) {
    const Sums list = installed(dir);
    for (auto& o : list) {
        const str p = dir + L"\\" + o.first; std::string have;
        dropHalf(p);
        if (!readAll(p, have)) continue;
        if (sum(have.data(), have.size()) == o.second || backup(dir, o.first)) DeleteFileW(p.c_str());
    }
    if (!list.empty()) {
        // only made by us while playing
        removeTree(dir + L"\\aegis_dispatch\\cache"); removeTree(dir + L"\\aegis_dispatch\\__pycache__"); removeTree(dir + L"\\Plugins\\aegis_cockpit.data\\map_cache"); removeTree(dir + L"\\Plugins\\aegis_ibis.data\\hof");
        if (settings) {
            for (const wchar_t* n : {L"adas", L"adas1", L"adas2", L"cockpit", L"dispatch", L"fm", L"ibis", L"kerb", L"navi", L"road", L"settings"}) removeTree(dir + L"\\Plugins\\aegis_" + n + L".data");
            DeleteFileW((dir + L"\\aegis_dispatch\\audio_prefs.json").c_str());
        }
    }
    // folders that are empty now
    for (auto& o : list) for (str d = parent(o.first); !d.empty() && _wcsicmp(d.c_str(), L"Plugins"); d = parent(d)) RemoveDirectoryW((dir + L"\\" + d).c_str());
    DeleteFileW((dir + HOME + L"\\files.txt").c_str()); DeleteFileW((dir + HOME + L"\\aegis_uninstall.exe").c_str());
    RemoveDirectoryW((dir + HOME).c_str());
    RegDeleteKeyW(HKEY_CURRENT_USER, REG);
}

int WINAPI wWinMain(HINSTANCE, HINSTANCE, PWSTR, int) {
    SetDllDirectoryW(L"");
    CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    pickLanguage();
    int n = 0; PWSTR* a = CommandLineToArgvW(GetCommandLineW(), &n);
    bool un = false, settings = false; str dir;
    for (int i = 1; i < n; ++i) {
        const str s = a[i];
        if (!_wcsicmp(s.c_str(), L"/S")) g_silent = true;
        else if (!_wcsicmp(s.c_str(), L"/uninstall")) un = true;
        else if (!_wcsicmp(s.c_str(), L"/settings")) settings = true;
        else if (!_wcsnicmp(s.c_str(), L"/lang=", 6)) g_lang = _wtoi(s.c_str() + 6) & 7;
        else if (!_wcsnicmp(s.c_str(), L"/D=", 3)) dir = trim(s.substr(3));
    }
    wchar_t self[1024]; GetModuleFileNameW(nullptr, self, 1024);
    if (dir.empty()) dir = findGame();

    // a running exe cannot delete itself, so the uninstaller goes on from the temp folder
    if (un && !_wcsicmp(self, (dir + HOME + L"\\aegis_uninstall.exe").c_str())) {
        wchar_t tmp[1024]; GetTempPathW(1024, tmp);
        const str to = str(tmp) + L"aegis_uninstall.exe";
        str cmd = L"\"" + to + L"\" /uninstall \"/D=" + dir + L"\"" + (g_silent ? L" /S" : L"") + (settings ? L" /settings" : L"");
        STARTUPINFOW s{}; s.cb = sizeof s; PROCESS_INFORMATION p{};
        if (CopyFileW(self, to.c_str(), FALSE) && CreateProcessW(to.c_str(), &cmd[0], nullptr, nullptr, FALSE, 0, nullptr, tmp, &s, &p)) return 0;
    }

    // copy left by the last uninstall
    if (!un) { wchar_t t[1024]; GetTempPathW(1024, t); DeleteFileW((str(t) + L"aegis_uninstall.exe").c_str()); }

    if (g_silent && !isGame(dir)) return 2;
    str need;
    const bool winget = !g_silent && !un && onPath(L"winget.exe"), ff = winget && !onPath(L"ffmpeg.exe"), py = winget && !havePython();
    if (ff) need = L"ffmpeg";
    if (py) need += need.empty() ? L"Python" : L" + Python";
    bool fetch = !need.empty();

    if (!un && !g_silent) for (;;) {
        if (!isGame(dir)) {
            if (!dir.empty()) say(T(BAD_FOLDER), dir, true);
            if (ask(APP, T(NOT_FOUND), {{101, T(OTHER_FOLDER)}}, L"", nullptr, T(SOURCE, L"" SOURCE_URL)) != 101) return 1;
            dir = askFolder(); continue;
        }
        const bool there = !installed(dir).empty();
        std::vector<std::pair<int, str>> b = {{100, T(there ? UPDATE : INSTALL)}, {101, T(OTHER_FOLDER)}};
        if (there) b.push_back({102, T(UNINSTALL)});
        const int r = ask(str(APP) + L" " VERSION, T(INSTALL_TO, dir), b, need.empty() ? L"" : T(DOWNLOAD, need), &fetch, T(SOURCE, L"" SOURCE_URL));
        if (r == 100) break;
        if (r == 102) { un = true; break; }
        if (r != 101) return 1;
        const str d = askFolder(); if (!d.empty()) dir = d;
    }
    if (!isGame(dir)) { say(T(BAD_FOLDER), dir, true); return 2; }
    if (un && !g_silent && ask(T(REMOVE_Q), T(REMOVE_INFO), {{100, T(UNINSTALL)}}, T(DEL_SETTINGS), &settings, L"") != 100) return 1;

    while (running(dir)) {
        if (g_silent) return 3;
        int r = 0; TaskDialog(nullptr, nullptr, APP, T(RUNNING).c_str(), nullptr, TDCBF_RETRY_BUTTON | TDCBF_CANCEL_BUTTON, TD_WARNING_ICON, &r);
        if (r != IDRETRY) return 3;
    }
    if (un) { work([&] { uninstall(dir, settings); }); say(T(REMOVED), g_backup.empty() ? L"" : T(KEPT, g_backup)); return 0; }
    str bad;
    bool ok = false;
    work([&] { ok = install(dir, bad); });
    if (!ok) { say(T(FAILED, bad), L"", true); return 4; }
    if (fetch && !g_silent) { if (ff) download(L"Gyan.FFmpeg"); if (py) download(L"Python.Python.3.13"); }
    say(T(DONE), T(DONE_INFO) + (g_backup.empty() ? L"" : L"\n\n" + T(KEPT, g_backup)));
    return 0;
}
