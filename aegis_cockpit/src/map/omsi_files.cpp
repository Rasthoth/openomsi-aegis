#include "omsi_files.h"
#include <tuple>
#include "../json.h"
#include "../state.h"
#include <algorithm>
#include <charconv>

namespace omsi {
// is this valid utf-8
static bool validUtf8(const std::string& s) {
    for (size_t i = 0; i < s.size();) {
        const unsigned char c = s[i];
        const int n = c < 0x80 ? 0 : (c >> 5) == 6 ? 1 : (c >> 4) == 14 ? 2 : (c >> 3) == 30 ? 3 : -1;
        if (n < 0 || i + n >= s.size() + (n == 0)) return false;
        for (int k = 1; k <= n; ++k) if (((unsigned char)s[i + k] >> 6) != 2) return false;
        i += n + 1;
    }
    return true;
}
// utf-16 to utf-8
static std::string narrow(const wchar_t* w, int n) {
    std::string o((size_t)WideCharToMultiByte(CP_UTF8, 0, w, n, nullptr, 0, nullptr, nullptr), 0);
    WideCharToMultiByte(CP_UTF8, 0, w, n, o.data(), (int)o.size(), nullptr, nullptr);
    return o;
}
// read a whole file
bool readAll(const std::wstring& path, std::string& out) {
    HANDLE h = CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, nullptr, OPEN_EXISTING, FILE_FLAG_SEQUENTIAL_SCAN, nullptr);
    if (h == INVALID_HANDLE_VALUE) return false;
    LARGE_INTEGER sz{};
    bool ok = GetFileSizeEx(h, &sz) && sz.QuadPart < 512ll << 20;
    DWORD got = 0;
    if (ok) { out.resize((size_t)sz.QuadPart); ok = out.empty() || (ReadFile(h, out.data(), (DWORD)out.size(), &got, nullptr) && got == out.size()); }
    CloseHandle(h);
    return ok;
}
// write to .tmp, then swap
bool writeAll(const std::wstring& path, const std::string& data) {
    const std::wstring tmp = path + L".tmp";
    HANDLE h = CreateFileW(tmp.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_ALWAYS, 0, nullptr);
    if (h == INVALID_HANDLE_VALUE) return false;
    DWORD n = 0;
    const bool ok = WriteFile(h, data.data(), (DWORD)data.size(), &n, nullptr) && n == data.size();
    CloseHandle(h);
    if (ok && MoveFileExW(tmp.c_str(), path.c_str(), MOVEFILE_REPLACE_EXISTING)) return true;
    DeleteFileW(tmp.c_str());
    return false;
}
// size and time of a file
Stamp stamp(const std::wstring& path) {
    WIN32_FILE_ATTRIBUTE_DATA a{};
    if (path.empty() || !GetFileAttributesExW(path.c_str(), GetFileExInfoStandard, &a) || (a.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY)) return {};
    return {(uint64_t)a.nFileSizeHigh << 32 | a.nFileSizeLow, (uint64_t)a.ftLastWriteTime.dwHighDateTime << 32 | a.ftLastWriteTime.dwLowDateTime};
}
// FNV-1a hash
uint64_t hash(const void* p, size_t n, uint64_t h) {
    for (auto* b = (const unsigned char*)p; n--; ++b) h = (h ^ *b) * 1099511628211ull;
    return h;
}
// folder content
std::vector<Entry> list(const std::wstring& dir) {
    std::vector<Entry> o;
    WIN32_FIND_DATAW f;
    HANDLE h = FindFirstFileExW((dir + L"\\*").c_str(), FindExInfoBasic, &f, FindExSearchNameMatch, nullptr, FIND_FIRST_EX_LARGE_FETCH);
    if (h == INVALID_HANDLE_VALUE) return o;
    do if (wcscmp(f.cFileName, L".") && wcscmp(f.cFileName, L".."))
        o.push_back({f.cFileName, {(uint64_t)f.nFileSizeHigh << 32 | f.nFileSizeLow, (uint64_t)f.ftLastWriteTime.dwHighDateTime << 32 | f.ftLastWriteTime.dwLowDateTime}, (f.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0});
    while (FindNextFileW(h, &f));
    FindClose(h);
    std::sort(o.begin(), o.end(), [](const Entry& a, const Entry& b) { return _wcsicmp(a.name.c_str(), b.name.c_str()) < 0; });
    return o;
}
std::wstring parent(const std::wstring& p) { const size_t k = p.find_last_of(L"\\/"); return k == std::wstring::npos ? std::wstring() : p.substr(0, k); }
// join and clean a path
std::wstring join(const std::wstring& a, const std::string& rel) {
    std::wstring r = toWide(rel);
    const std::wstring p = r.size() > 1 && r[1] == L':' ? r : a + L"\\" + r;
    std::vector<std::wstring> k;
    for (size_t i = 0; i <= p.size();) {
        const size_t e = std::min(p.find_first_of(L"\\/", i), p.size());
        const std::wstring s = p.substr(i, e - i);
        if (s == L"..") { if (k.size() > 1) k.pop_back(); } else if (!s.empty() && s != L".") k.push_back(s);
        i = e + 1;
    }
    std::wstring o;
    for (auto& s : k) o += (o.empty() ? L"" : L"\\") + s;
    return o;
}
std::string lower(std::string_view s) { std::string o(s); for (char& c : o) if (c >= 'A' && c <= 'Z') c += 32; return o; }
// strict number, also with decimal comma
bool toNum(std::string_view s, double& v) {
    if (s.empty() || s.size() > 60) return false;
    char b[64]; size_t n = 0;
    for (char c : s) b[n++] = c == ',' ? '.' : c;
    const char* p = b + (b[0] == '+');
    const auto r = std::from_chars(p, b + n, v);
    return r.ec == std::errc() && r.ptr == b + n && v == v && v < 1e300 && v > -1e300;
}

// any encoding to utf-8, then split into lines
void Text::parse(std::string b) {
    if (b.size() > 1 && (((unsigned char)b[0] == 0xFF && (unsigned char)b[1] == 0xFE) || ((unsigned char)b[0] == 0xFE && (unsigned char)b[1] == 0xFF))) {
        if ((unsigned char)b[0] == 0xFE) for (size_t i = 0; i + 1 < b.size(); i += 2) std::swap(b[i], b[i + 1]);
        buf_ = narrow((const wchar_t*)(b.data() + 2), (int)(b.size() / 2 - 1));
    } else if (b.size() > 2 && b.compare(0, 3, "\xEF\xBB\xBF") == 0) buf_ = b.substr(3);
    else if (validUtf8(b)) buf_ = std::move(b);
    else {
        std::wstring w((size_t)MultiByteToWideChar(1252, 0, b.data(), (int)b.size(), nullptr, 0), 0);
        MultiByteToWideChar(1252, 0, b.data(), (int)b.size(), w.data(), (int)w.size());
        buf_ = narrow(w.data(), (int)w.size());
    }
    v_.clear();
    v_.reserve(buf_.size() / 12 + 1);
    const char* p = buf_.data(); const char* e = p + buf_.size();
    while (p < e) {
        const char* q = p;
        while (q < e && *q != '\n' && *q != '\r') ++q;
        const char *a = p, *z = q;
        while (a < z && (unsigned char)*a <= ' ') ++a;
        while (z > a && (unsigned char)z[-1] <= ' ') --z;
        v_.emplace_back(a, (size_t)(z - a));
        p = q < e ? q + (*q == '\r' && q + 1 < e && q[1] == '\n' ? 2 : 1) : e;
    }
}
bool Text::load(const std::wstring& path) { std::string b; if (!readAll(path, b)) { v_.clear(); return false; } parse(std::move(b)); return true; }
bool Text::is(size_t i, const char* t) const {
    const std::string_view s = (*this)[i];
    size_t k = 0;
    for (; k < s.size() && t[k]; ++k) { char c = s[k]; if (c >= 'A' && c <= 'Z') c += 32; if (c != t[k]) return false; }
    return k == s.size() && !t[k];
}
bool Text::num(size_t i, double& v) const { return toNum((*this)[i], v); }

// find the content folders
Roots Roots::find(const std::wstring& dataDir) {
    Roots r;
    auto add = [&](std::wstring d) {
        while (!d.empty() && (d.back() == L'\\' || d.back() == L'/')) d.pop_back();
        for (auto& c : d) if (c == L'/') c = L'\\';
        const DWORD a = d.empty() ? INVALID_FILE_ATTRIBUTES : GetFileAttributesW(d.c_str());
        if (a == INVALID_FILE_ATTRIBUTES || !(a & FILE_ATTRIBUTE_DIRECTORY)) return;
        for (auto& k : r.dirs) if (!_wcsicmp(k.c_str(), d.c_str())) return;
        r.dirs.push_back(d);
    };
    wchar_t full[MAX_PATH] = {}, prof[MAX_PATH] = {};
    GetFullPathNameW(dataDir.c_str(), MAX_PATH, full, nullptr);
    // .../openOMSI/Plugins/aegis_cockpit.data -> openOMSI, in the dev folder try the exe path
    for (std::wstring d : {parent(parent(full)), [] { wchar_t m[MAX_PATH] = {}; GetModuleFileNameW(nullptr, m, MAX_PATH); return parent(parent(parent(m))); }()})
        if (stamp(d + L"\\openomsi.exe").ok()) add(d);
    GetEnvironmentVariableW(L"USERPROFILE", prof, MAX_PATH);
    r.home = std::wstring(prof) + L"\\.openomsi";
    std::string t; Json j;
    if (readAll(r.home + L"\\launcher.json", t) && Json::parse(t, j)) add(toWide(j.s("root")));
    // OMSI 2 in every steam library of this pc
    std::vector<std::wstring> libs;
    for (auto [hive, key, name] : {std::tuple{HKEY_CURRENT_USER, L"Software\\Valve\\Steam", L"SteamPath"},
                                   std::tuple{HKEY_LOCAL_MACHINE, L"SOFTWARE\\WOW6432Node\\Valve\\Steam", L"InstallPath"}}) {
        wchar_t v[MAX_PATH] = {};
        DWORD n = sizeof v - 2;
        if (RegGetValueW(hive, key, name, RRF_RT_REG_SZ, nullptr, v, &n) == ERROR_SUCCESS && v[0]) libs.push_back(v);
    }
    for (size_t i = 0, k = libs.size(); i < k; ++i) {
        std::string vdf;
        if (!readAll(libs[i] + L"\\steamapps\\libraryfolders.vdf", vdf)) continue;
        for (size_t p = 0; (p = vdf.find("\"path\"", p)) != std::string::npos;) {
            const size_t b = vdf.find('"', p + 6), e = b == std::string::npos ? b : vdf.find('"', b + 1);
            if (e == std::string::npos) break;
            std::string path;
            for (size_t c = b + 1; c < e; ++c) { path += vdf[c]; if (vdf[c] == '\\' && vdf[c + 1] == '\\') ++c; }
            libs.push_back(toWide(path));
            p = e;
        }
    }
    for (auto& l : libs) add(l + L"\\steamapps\\common\\OMSI 2");
    return r;
}
// full path of a content file
std::wstring Roots::resolve(const std::string& rel) const {
    if (rel.empty()) return {};
    if (rel.size() > 1 && rel[1] == ':') { const std::wstring p = join(L"", rel); return stamp(p).ok() ? p : std::wstring(); }
    for (auto& d : dirs) { std::wstring p = join(d, rel); if (stamp(p).ok()) return p; }
    return {};
}
}
