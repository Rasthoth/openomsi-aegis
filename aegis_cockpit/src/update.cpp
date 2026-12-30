#include "update.h"
#include "json.h"
#include "version.h"
#include "map/omsi_files.h"
#include <windows.h>
#include <winhttp.h>
#include <algorithm>
#include <cstdio>
#include <memory>
#include <thread>

namespace {
const wchar_t* const kUrl = L"https://api.github.com/repos/Rasthoth/openomsi-aegis/releases/latest";

struct CloseNet { void operator()(void* h) const { WinHttpCloseHandle(h); } };
using NetHandle = std::unique_ptr<void, CloseNet>;

// http status, 0 = no connection
int fetch(const std::wstring& url, std::string& out) {
    wchar_t host[256] = L"", path[1024] = L"";
    URL_COMPONENTS u{};
    u.dwStructSize = sizeof u;
    u.lpszHostName = host; u.dwHostNameLength = 256;
    u.lpszUrlPath = path;  u.dwUrlPathLength = 1024;
    if (!WinHttpCrackUrl(url.c_str(), 0, 0, &u)) return 0;
    NetHandle s(WinHttpOpen(L"AEGIS", WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY, nullptr, nullptr, 0));
    if (!s) return 0;
    WinHttpSetTimeouts(s.get(), 5000, 5000, 5000, 8000);
    NetHandle c(WinHttpConnect(s.get(), host, u.nPort, 0));
    if (!c) return 0;
    NetHandle r(WinHttpOpenRequest(c.get(), L"GET", path, nullptr, nullptr, nullptr, u.nScheme == INTERNET_SCHEME_HTTPS ? WINHTTP_FLAG_SECURE : 0));
    if (!r || !WinHttpSendRequest(r.get(), nullptr, 0, nullptr, 0, 0, 0) || !WinHttpReceiveResponse(r.get(), nullptr)) return 0;
    DWORD code = 0, n = sizeof code;
    WinHttpQueryHeaders(r.get(), WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER, nullptr, &code, &n, nullptr);
    char b[8192];
    while (out.size() < (1u << 20)) {
        if (!WinHttpReadData(r.get(), b, sizeof b, &n)) return 0;
        if (!n) break;
        out.append(b, n);
    }
    return (int)code;
}

// "v0.10.1" -> 0, 10, 1, 0   the fourth number is for small fixes: 0.9.6.1
bool numbers(const std::string& t, int (&v)[4]) {
    v[0] = v[1] = v[2] = v[3] = 0;
    return sscanf(t.c_str() + (t[0] == 'v' || t[0] == 'V'), "%6d.%6d.%6d.%6d", &v[0], &v[1], &v[2], &v[3]) >= 2;
}

// first line of the release notes that is not a heading, without the markdown signs
std::string firstLine(const std::string& t) {
    for (size_t i = 0; i < t.size();) {
        size_t e = t.find('\n', i);
        if (e == std::string::npos) e = t.size();
        std::string l;
        const bool head = t[i] == '#';
        for (; i < e; ++i) if ((unsigned char)t[i] >= ' ' && t[i] != '*' && t[i] != '`' && t[i] != '_') l += t[i];
        i = e + 1;
        const size_t a = l.find_first_not_of(" -");
        if (head || a == std::string::npos) continue;
        l.erase(0, a);
        if (l.size() > 200) {
            size_t k = 197;
            while (k > 0 && ((unsigned char)l[k] & 0xC0) == 0x80) --k;      // never cut inside a letter
            l = l.substr(0, k) + "...";
        }
        return l;
    }
    return "";
}

std::string quoted(const std::string& s) { std::string o = "\""; for (char c : s) { if (c == '"' || c == '\\') o += '\\'; o += c; } return o + "\""; }
}

bool checkUpdate(const std::wstring& dir, const std::wstring& url) {
    std::string body, tag, text;
    int have[4], got[4];
    const int code = fetch(url, body);
    Json j;
    const bool ok = code == 200 && Json::parse(body, j) && j.type == Json::Obj && numbers(j.s("tag_name"), got) && numbers(AEGIS_VERSION, have);
    if (ok && std::lexicographical_compare(have, have + 4, got, got + 4)) {
        tag = std::to_string(got[0]) + "." + std::to_string(got[1]) + "." + std::to_string(got[2]);
        if (got[3]) tag += "." + std::to_string(got[3]);
        text = firstLine(j.s("body"));
    }
    omsi::writeAll(dir + L"\\update.json", "{\"have\":\"" AEGIS_VERSION "\",\"http\":" + std::to_string(code) + ",\"ok\":" + (ok ? "true" : "false") +
                   ",\"new\":" + quoted(tag) + ",\"text\":" + quoted(text) + "}");
    return ok;
}

void startUpdateCheck(const std::wstring& dir) {
    DeleteFileW((dir + L"\\update.json").c_str());       // answer of the last start
    if (GetFileAttributesW((dir + L"\\no_update_check.txt").c_str()) != INVALID_FILE_ATTRIBUTES) return;
    std::thread([dir] { checkUpdate(dir, kUrl); }).detach();
}
