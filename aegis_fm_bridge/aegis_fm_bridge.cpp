// ============================================================================
// SPDX-License-Identifier: GPL-3.0-or-later
// aegis_fm_bridge.cpp — Zero-Console Native Windows Audio & SMTC/WASAPI Bridge
// Part of AEGIS FM for OpenOMSI 0.3.59 (UDP 127.0.0.1:19860 <-> state.json)
//
// Features:
//  - GUI subsystem (-mwindows): ZERO console window ever flashes
//  - Single-instance mutex + Windows Job Object (auto-kills ffmpeg child)
//  - 4-second UDP heartbeat watchdog + explicit "shutdown" command
//  - Real-time 44.1 kHz stereo 2nd-order Butterworth Biquad LPF + 3D pan +
//    anti-click exponential smoothing for TR Radio streams (HLS / MP3 / AAC)
//  - Live ICY StreamTitle metadata parsing from ffmpeg stderr
//  - Native Windows WinRT SMTC for Spotify & YouTube Music (Chrome PWA / app)
//  - Native Per-App WASAPI ISimpleAudioVolume with 100% original-volume restore
// ============================================================================

#define WIN32_LEAN_AND_MEAN
#define NOMINMAX
#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>
#include <shellapi.h>
#include <mmsystem.h>
#include <mmdeviceapi.h>
#include <audiopolicy.h>
#include <endpointvolume.h>
#include <psapi.h>
#include <roapi.h>
#include <winstring.h>
#include <inspectable.h>

#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <map>
#include <mutex>
#include <sstream>
#include <string>
#include <thread>
#include <vector>
#include <algorithm>

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

// ============================================================================
// STRING / UTF-8 / JSON HELPERS
// ============================================================================
static std::string wstr_to_utf8(const std::wstring& ws) {
    if (ws.empty()) return {};
    int sz = WideCharToMultiByte(CP_UTF8, 0, ws.c_str(), (int)ws.size(), nullptr, 0, nullptr, nullptr);
    if (sz <= 0) return {};
    std::string out(sz, '\0');
    WideCharToMultiByte(CP_UTF8, 0, ws.c_str(), (int)ws.size(), out.data(), sz, nullptr, nullptr);
    return out;
}

static std::wstring utf8_to_wstr(const std::string& s) {
    if (s.empty()) return {};
    int sz = MultiByteToWideChar(CP_UTF8, 0, s.c_str(), (int)s.size(), nullptr, 0);
    if (sz <= 0) return {};
    std::wstring out(sz, L'\0');
    MultiByteToWideChar(CP_UTF8, 0, s.c_str(), (int)s.size(), out.data(), sz);
    return out;
}

static std::string to_lower_ascii(std::string s) {
    for (char& c : s) {
        if (c >= 'A' && c <= 'Z') c = char(c - 'A' + 'a');
    }
    return s;
}

static std::string trim_str(const std::string& s) {
    size_t a = 0;
    while (a < s.size() && (unsigned char)s[a] <= ' ') ++a;
    size_t b = s.size();
    while (b > a && (unsigned char)s[b - 1] <= ' ') --b;
    return s.substr(a, b - a);
}

static std::string json_escape(const std::string& s) {
    std::string out;
    out.reserve(s.size() + 8);
    for (unsigned char c : s) {
        switch (c) {
            case '\"': out += "\\\""; break;
            case '\\': out += "\\\\"; break;
            case '\n': out += "\\n"; break;
            case '\r': out += "\\r"; break;
            case '\t': out += "\\t"; break;
            default:
                if (c < 0x20) {
                    char buf[8];
                    std::snprintf(buf, sizeof(buf), "\\u%04x", c);
                    out += buf;
                } else {
                    out.push_back((char)c);
                }
        }
    }
    return out;
}

// Lightweight flat JSON field extractors (zero external deps)
static bool json_get_string(const std::string& js, const std::string& key, std::string& out) {
    std::string pat = "\"" + key + "\"";
    size_t p = js.find(pat);
    if (p == std::string::npos) return false;
    p = js.find(':', p + pat.size());
    if (p == std::string::npos) return false;
    ++p;
    while (p < js.size() && (unsigned char)js[p] <= ' ') ++p;
    if (p >= js.size() || js[p] != '"') return false;
    ++p;
    std::string val;
    while (p < js.size()) {
        char c = js[p++];
        if (c == '\\' && p < js.size()) {
            char n = js[p++];
            if (n == '"' || n == '\\' || n == '/') val.push_back(n);
            else if (n == 'n') val.push_back('\n');
            else if (n == 'r') val.push_back('\r');
            else if (n == 't') val.push_back('\t');
            else val.push_back(n);
        } else if (c == '"') {
            out = val;
            return true;
        } else {
            val.push_back(c);
        }
    }
    return false;
}

static bool json_get_double(const std::string& js, const std::string& key, double& out) {
    std::string pat = "\"" + key + "\"";
    size_t p = js.find(pat);
    if (p == std::string::npos) return false;
    p = js.find(':', p + pat.size());
    if (p == std::string::npos) return false;
    ++p;
    while (p < js.size() && (unsigned char)js[p] <= ' ') ++p;
    if (p >= js.size()) return false;
    if (js.compare(p, 4, "true") == 0) { out = 1.0; return true; }
    if (js.compare(p, 5, "false") == 0) { out = 0.0; return true; }
    char* endp = nullptr;
    double v = std::strtod(js.c_str() + p, &endp);
    if (endp == js.c_str() + p) return false;
    out = v;
    return true;
}

static uint64_t now_ms() {
    return GetTickCount64();
}

static double clamp_d(double v, double lo, double hi) {
    return v < lo ? lo : (v > hi ? hi : v);
}

// ============================================================================
// STATIONS & CONFIG
// ============================================================================
struct Station {
    std::string id;
    std::string name;
    std::string genre;
    std::string url;
};

struct BridgeConfig {
    int udp_port = 19860;
    uint64_t watchdog_ms = 4000;
    std::string ffmpeg_path;
    std::string vbcable_device; // null / empty => disabled (zero-install default)
    double ext_vol_threshold = 0.35;
    double ext_max_dist_m = 30.0;
    std::string spotify_exe = "spotify.exe";
    std::string ytm_pwa_id = "cinhimbnkkaeohfgghhklpknlkffjgod";
};

static std::vector<Station> load_stations(const std::wstring& path) {
    std::vector<Station> list;
    std::ifstream ifs(wstr_to_utf8(path), std::ios::binary);
    if (!ifs) {
        // Use Win32 wide open for safety with non-ASCII paths
        HANDLE h = CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE, nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
        if (h == INVALID_HANDLE_VALUE) return list;
        DWORD sz = GetFileSize(h, nullptr);
        if (sz == INVALID_FILE_SIZE || sz == 0 || sz > 2 * 1024 * 1024) { CloseHandle(h); return list; }
        std::string txt(sz, '\0');
        DWORD rd = 0;
        ReadFile(h, txt.data(), sz, &rd, nullptr);
        CloseHandle(h);
        // parse objects inside "stations" array
        size_t pos = txt.find("\"stations\"");
        if (pos == std::string::npos) pos = 0;
        while (true) {
            size_t ob = txt.find('{', pos);
            if (ob == std::string::npos) break;
            size_t cb = txt.find('}', ob);
            if (cb == std::string::npos) break;
            std::string obj = txt.substr(ob, cb - ob + 1);
            Station st;
            if (json_get_string(obj, "name", st.name) && json_get_string(obj, "url", st.url)) {
                json_get_string(obj, "id", st.id);
                json_get_string(obj, "genre", st.genre);
                list.push_back(st);
            }
            pos = cb + 1;
        }
        return list;
    }
    std::stringstream ss;
    ss << ifs.rdbuf();
    std::string txt = ss.str();
    size_t pos = txt.find("\"stations\"");
    if (pos == std::string::npos) pos = 0;
    while (true) {
        size_t ob = txt.find('{', pos);
        if (ob == std::string::npos) break;
        size_t cb = txt.find('}', ob);
        if (cb == std::string::npos) break;
        std::string obj = txt.substr(ob, cb - ob + 1);
        Station st;
        if (json_get_string(obj, "name", st.name) && json_get_string(obj, "url", st.url)) {
            json_get_string(obj, "id", st.id);
            json_get_string(obj, "genre", st.genre);
            list.push_back(st);
        }
        pos = cb + 1;
    }
    return list;
}

static BridgeConfig load_config(const std::wstring& path) {
    BridgeConfig cfg;
    HANDLE h = CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE, nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (h != INVALID_HANDLE_VALUE) {
        DWORD sz = GetFileSize(h, nullptr);
        if (sz != INVALID_FILE_SIZE && sz > 0 && sz < 256 * 1024) {
            std::string txt(sz, '\0');
            DWORD rd = 0;
            ReadFile(h, txt.data(), sz, &rd, nullptr);
            double dv = 0;
            if (json_get_double(txt, "udp_port", dv) && dv >= 1024 && dv <= 65535) cfg.udp_port = (int)dv;
            if (json_get_double(txt, "watchdog_ms", dv) && dv >= 1000 && dv <= 60000) cfg.watchdog_ms = (uint64_t)dv;
            if (json_get_double(txt, "exterior_volume_threshold", dv)) cfg.ext_vol_threshold = clamp_d(dv, 0.0, 0.9);
            if (json_get_double(txt, "exterior_max_distance_m", dv)) cfg.ext_max_dist_m = clamp_d(dv, 5.0, 100.0);
            json_get_string(txt, "ffmpeg_path", cfg.ffmpeg_path);
            json_get_string(txt, "vbcable_device", cfg.vbcable_device);
            json_get_string(txt, "spotify_exe", cfg.spotify_exe);
            json_get_string(txt, "ytmusic_pwa_id", cfg.ytm_pwa_id);
        }
        CloseHandle(h);
    }
    return cfg;
}

static std::wstring find_ffmpeg_exe(const BridgeConfig& cfg) {
    if (!cfg.ffmpeg_path.empty()) {
        std::wstring wp = utf8_to_wstr(cfg.ffmpeg_path);
        if (GetFileAttributesW(wp.c_str()) != INVALID_FILE_ATTRIBUTES) return wp;
    }
    wchar_t localApp[MAX_PATH] = {};
    if (GetEnvironmentVariableW(L"LOCALAPPDATA", localApp, MAX_PATH) > 0) {
        std::wstring winget = std::wstring(localApp) + L"\\Microsoft\\WinGet\\Links\\ffmpeg.exe";
        if (GetFileAttributesW(winget.c_str()) != INVALID_FILE_ATTRIBUTES) return winget;
    }
    wchar_t found[MAX_PATH] = {};
    if (SearchPathW(nullptr, L"ffmpeg.exe", nullptr, MAX_PATH, found, nullptr) > 0) {
        return std::wstring(found);
    }
    return L"";
}

// ============================================================================
// ACOUSTIC PHYSICS ENGINE (SHARED BY TR RADIO DSP & PER-APP WASAPI)
// ============================================================================
struct AcousticInput {
    bool elec_ok = false;
    bool in_cab = true;
    std::string view = "driver";
    double dist_m = 0.0;
    double pan = 0.0;       // -1.0 (left) .. +1.0 (right)
    double openness = 0.0;  // 0.0 (sealed) .. 1.0 (doors/windows open)
    double user_vol = 0.55; // 0.0 .. 1.0
    double game_vol = 1.0;  // omsi.audio.volume()
    std::string source = "radio"; // "radio" | "spotify" | "ytmusic"
    bool user_playing = false;
    int station_idx = 1;    // 1-based
};

struct AcousticResult {
    double gain = 0.0;          // 0.0 .. 1.0 (radio output gain / wasapi target)
    double cutoff_hz = 20000.0; // Biquad LPF cutoff (Hz)
    bool lpf_enabled = false;
    double pan = 0.0;
    std::string state = "NO_POWER"; // "NO_POWER" | "PAUSED" | "CABIN" | "OUT_LEAK" | "OUT_SILENT"
};

static AcousticResult compute_acoustics(const AcousticInput& in, const BridgeConfig& cfg) {
    AcousticResult r;
    if (!in.elec_ok) {
        r.gain = 0.0;
        r.cutoff_hz = 20000.0;
        r.lpf_enabled = false;
        r.pan = 0.0;
        r.state = "NO_POWER";
        return r;
    }
    if (!in.user_playing) {
        r.gain = 0.0;
        r.cutoff_hz = 20000.0;
        r.lpf_enabled = false;
        r.pan = 0.0;
        r.state = "PAUSED";
        return r;
    }

    double uvol = clamp_d(in.user_vol, 0.0, 1.0);
    double gvol = clamp_d(in.game_vol, 0.0, 1.0);
    double open = clamp_d(in.openness, 0.0, 1.0);
    double dist = clamp_d(in.dist_m, 0.0, 120.0);
    double thresh = cfg.ext_vol_threshold; // default 0.35
    double d_max = cfg.ext_max_dist_m;     // default 30.0

    if (in.in_cab) {
        r.gain = uvol * gvol;
        r.cutoff_hz = 20000.0;
        r.lpf_enabled = false;
        r.pan = 0.0;
        r.state = "CABIN";
        return r;
    }

    // Outside camera (F3 / F4 / foot)
    // Strict silence rule: sealed cabin (openness < 0.05) + user_vol <= 0.35 => exact 0.0!
    if (open < 0.05 && uvol <= thresh) {
        r.gain = 0.0;
        r.cutoff_hz = 280.0;
        r.lpf_enabled = true;
        r.pan = clamp_d(in.pan, -1.0, 1.0);
        r.state = "OUT_SILENT";
        return r;
    }

    // Distance rolloff (exact 0.0 beyond d_max)
    double dist_atten = 0.0;
    if (dist < d_max) {
        const double d_ref = 3.5;
        double inv = d_ref / std::max(d_ref, dist);
        double taper = clamp_d(1.0 - std::max(0.0, dist - d_ref) / std::max(1.0, d_max - d_ref), 0.0, 1.0);
        dist_atten = inv * taper;
    }
    if (dist_atten <= 0.001) {
        r.gain = 0.0;
        r.cutoff_hz = 260.0;
        r.lpf_enabled = true;
        r.pan = clamp_d(in.pan, -1.0, 1.0);
        r.state = "OUT_SILENT";
        return r;
    }

    // Closed-body muffled bass leakage (only above 0.35 threshold)
    double body_leak = 0.0;
    if (uvol > thresh) {
        double over = (uvol - thresh) / std::max(0.05, 1.0 - thresh);
        body_leak = clamp_d(over, 0.0, 1.0) * 0.44;
    }

    // Open door / driver window / passenger window direct aperture leakage
    double eff_open = (open < 0.05) ? 0.0 : clamp_d((open - 0.03) / 0.97, 0.0, 1.0);
    double open_leak = uvol * eff_open * 0.86;

    double ext_near = clamp_d(std::max(body_leak, open_leak) + 0.14 * std::min(body_leak, open_leak), 0.0, 0.92);
    r.gain = ext_near * dist_atten * gvol;

    // Low-pass cutoff: 260-400 Hz when sealed; rises smoothly up to 6800 Hz as doors/windows open
    double over_norm = (uvol > thresh) ? clamp_d((uvol - thresh) / std::max(0.05, 1.0 - thresh), 0.0, 1.0) : 0.0;
    double sealed_hz = 260.0 + 140.0 * over_norm; // 260..400 Hz
    double target_hz = sealed_hz * std::pow(6800.0 / sealed_hz, eff_open);
    // Air absorption with distance
    target_hz *= (0.68 + 0.32 * dist_atten);
    r.cutoff_hz = clamp_d(target_hz, 240.0, 14000.0);
    r.lpf_enabled = true;
    r.pan = clamp_d(in.pan, -1.0, 1.0);
    r.state = (r.gain > 0.002) ? "OUT_LEAK" : "OUT_SILENT";
    return r;
}

// ============================================================================
// 2ND-ORDER BUTTERWORTH BIQUAD LOW-PASS FILTER (STEREO)
// ============================================================================
struct StereoBiquadLPF {
    double b0 = 1.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0;
    double z1_l = 0.0, z2_l = 0.0;
    double z1_r = 0.0, z2_r = 0.0;

    void set_cutoff(double fc, double fs = 44100.0) {
        fc = clamp_d(fc, 120.0, fs * 0.45);
        const double w0 = 2.0 * M_PI * fc / fs;
        const double cos_w = std::cos(w0);
        const double sin_w = std::sin(w0);
        const double Q = 0.7071067811865475; // Butterworth Q = 1/sqrt(2)
        const double alpha = sin_w / (2.0 * Q);
        const double a0 = 1.0 + alpha;
        b0 = ((1.0 - cos_w) * 0.5) / a0;
        b1 = (1.0 - cos_w) / a0;
        b2 = ((1.0 - cos_w) * 0.5) / a0;
        a1 = (-2.0 * cos_w) / a0;
        a2 = (1.0 - alpha) / a0;
    }

    inline void process(float& l, float& r) {
        double xl = l;
        double yl = b0 * xl + z1_l;
        z1_l = b1 * xl - a1 * yl + z2_l;
        z2_l = b2 * xl - a2 * yl;
        l = (float)yl;

        double xr = r;
        double yr = b0 * xr + z1_r;
        z1_r = b1 * xr - a1 * yr + z2_r;
        z2_r = b2 * xr - a2 * yr;
        r = (float)yr;
    }

    void reset() { z1_l = z2_l = z1_r = z2_r = 0.0; }
};

// ============================================================================
// WINRT SMTC COM ABI DEFINITIONS (VERIFIED AGAINST WINDOWS SDK 10.0.26100.0)
// ============================================================================
enum AsyncStatusWinRT {
    AS_Started = 0,
    AS_Completed = 1,
    AS_Canceled = 2,
    AS_Error = 3
};

// Explicit official WinRT IIDs (zero reliance on MSVC __declspec(uuid))
// IAsyncInfo: 00000036-0000-0000-C000-000000000046
static constexpr IID IID_IAsyncInfoWinRT =
    { 0x00000036, 0x0000, 0x0000, { 0xC0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x46 } };
// IGlobalSystemMediaTransportControlsSessionManagerStatics: 2050c4ee-11a0-57de-aed7-c97c70338245
static constexpr IID IID_ISmtcSessionManagerStatics =
    { 0x2050c4ee, 0x11a0, 0x57de, { 0xae, 0xd7, 0xc9, 0x7c, 0x70, 0x33, 0x82, 0x45 } };
// Standard WASAPI CLSID/IIDs (explicit so MinGW headers never miss them)
static constexpr CLSID CLSID_MMDevEnum =
    { 0xBCDE0395, 0xE52F, 0x467C, { 0x8E, 0x3D, 0xC4, 0x57, 0x92, 0x91, 0x69, 0x2E } };
static constexpr IID IID_IMMDevEnum =
    { 0xA95664D2, 0x9614, 0x4F35, { 0xA7, 0x46, 0xDE, 0x8D, 0xB6, 0x36, 0x17, 0xE6 } };
static constexpr IID IID_IAudioSessMgr2 =
    { 0x77AA99A0, 0x1BD6, 0x484F, { 0x8B, 0xC7, 0x2C, 0x65, 0x4C, 0x9A, 0x9B, 0x6F } };
static constexpr IID IID_IAudioSessCtrl2 =
    { 0xBFB7FF88, 0x7239, 0x4FC9, { 0x8F, 0xA2, 0x07, 0xC9, 0x50, 0xBE, 0x9C, 0x6D } };
static constexpr IID IID_ISimpleAudVol =
    { 0x87CE5498, 0x68D6, 0x44E5, { 0x92, 0x15, 0x6D, 0xA4, 0x7E, 0xF8, 0x83, 0xD8 } };

struct IAsyncInfoWinRT : public IInspectable {
    virtual HRESULT STDMETHODCALLTYPE get_Id(uint32_t* id) = 0;
    virtual HRESULT STDMETHODCALLTYPE get_Status(AsyncStatusWinRT* status) = 0;
    virtual HRESULT STDMETHODCALLTYPE get_ErrorCode(HRESULT* errorCode) = 0;
    virtual HRESULT STDMETHODCALLTYPE Cancel() = 0;
    virtual HRESULT STDMETHODCALLTYPE Close() = 0;
};

template<typename T>
struct IAsyncOperationWinRT : public IInspectable {
    virtual HRESULT STDMETHODCALLTYPE put_Completed(void* handler) = 0;
    virtual HRESULT STDMETHODCALLTYPE get_Completed(void** handler) = 0;
    virtual HRESULT STDMETHODCALLTYPE GetResults(T* results) = 0;
};

template<typename T>
struct IVectorViewWinRT : public IInspectable {
    virtual HRESULT STDMETHODCALLTYPE GetAt(uint32_t index, T* item) = 0;
    virtual HRESULT STDMETHODCALLTYPE get_Size(uint32_t* size) = 0;
    virtual HRESULT STDMETHODCALLTYPE IndexOf(T value, uint32_t* index, boolean* found) = 0;
    virtual HRESULT STDMETHODCALLTYPE GetMany(uint32_t startIndex, uint32_t capacity, T* value, uint32_t* actual) = 0;
};

struct ISmtcMediaProperties : public IInspectable {
    virtual HRESULT STDMETHODCALLTYPE get_Title(HSTRING* value) = 0;
    virtual HRESULT STDMETHODCALLTYPE get_Subtitle(HSTRING* value) = 0;
    virtual HRESULT STDMETHODCALLTYPE get_AlbumArtist(HSTRING* value) = 0;
    virtual HRESULT STDMETHODCALLTYPE get_Artist(HSTRING* value) = 0;
    virtual HRESULT STDMETHODCALLTYPE get_AlbumTitle(HSTRING* value) = 0;
};

struct ISmtcPlaybackInfo : public IInspectable {
    virtual HRESULT STDMETHODCALLTYPE get_Controls(void** value) = 0;
    virtual HRESULT STDMETHODCALLTYPE get_PlaybackStatus(int32_t* value) = 0;
};

struct ISmtcSession : public IInspectable {
    virtual HRESULT STDMETHODCALLTYPE get_SourceAppUserModelId(HSTRING* value) = 0;
    virtual HRESULT STDMETHODCALLTYPE TryGetMediaPropertiesAsync(IAsyncOperationWinRT<ISmtcMediaProperties*>** op) = 0;
    virtual HRESULT STDMETHODCALLTYPE GetTimelineProperties(void** value) = 0;
    virtual HRESULT STDMETHODCALLTYPE GetPlaybackInfo(ISmtcPlaybackInfo** value) = 0;
    virtual HRESULT STDMETHODCALLTYPE TryPlayAsync(IAsyncOperationWinRT<boolean>** op) = 0;
    virtual HRESULT STDMETHODCALLTYPE TryPauseAsync(IAsyncOperationWinRT<boolean>** op) = 0;
    virtual HRESULT STDMETHODCALLTYPE TryStopAsync(IAsyncOperationWinRT<boolean>** op) = 0;
    virtual HRESULT STDMETHODCALLTYPE TryRecordAsync(IAsyncOperationWinRT<boolean>** op) = 0;
    virtual HRESULT STDMETHODCALLTYPE TryFastForwardAsync(IAsyncOperationWinRT<boolean>** op) = 0;
    virtual HRESULT STDMETHODCALLTYPE TryRewindAsync(IAsyncOperationWinRT<boolean>** op) = 0;
    virtual HRESULT STDMETHODCALLTYPE TrySkipNextAsync(IAsyncOperationWinRT<boolean>** op) = 0;
    virtual HRESULT STDMETHODCALLTYPE TrySkipPreviousAsync(IAsyncOperationWinRT<boolean>** op) = 0;
    virtual HRESULT STDMETHODCALLTYPE TryChangeChannelUpAsync(IAsyncOperationWinRT<boolean>** op) = 0;
    virtual HRESULT STDMETHODCALLTYPE TryChangeChannelDownAsync(IAsyncOperationWinRT<boolean>** op) = 0;
    virtual HRESULT STDMETHODCALLTYPE TryTogglePlayPauseAsync(IAsyncOperationWinRT<boolean>** op) = 0;
};

struct ISmtcSessionManager : public IInspectable {
    virtual HRESULT STDMETHODCALLTYPE GetCurrentSession(ISmtcSession** result) = 0;
    virtual HRESULT STDMETHODCALLTYPE GetSessions(IVectorViewWinRT<ISmtcSession*>** result) = 0;
};

struct ISmtcSessionManagerStatics : public IInspectable {
    virtual HRESULT STDMETHODCALLTYPE RequestAsync(IAsyncOperationWinRT<ISmtcSessionManager*>** op) = 0;
};

static std::string hstr_to_utf8(HSTRING hs) {
    if (!hs) return {};
    UINT32 len = 0;
    const wchar_t* raw = WindowsGetStringRawBuffer(hs, &len);
    if (!raw || len == 0) return {};
    return wstr_to_utf8(std::wstring(raw, len));
}

static bool wait_async_op(IInspectable* op, uint32_t timeout_ms = 1200) {
    if (!op) return false;
    IAsyncInfoWinRT* info = nullptr;
    if (FAILED(op->QueryInterface(IID_IAsyncInfoWinRT, (void**)&info)) || !info) return false;
    uint64_t start = now_ms();
    AsyncStatusWinRT st = AS_Started;
    while (now_ms() - start < timeout_ms) {
        if (FAILED(info->get_Status(&st))) break;
        if (st != AS_Started) break;
        Sleep(4);
    }
    info->Release();
    return st == AS_Completed;
}

struct SmtcSnapshot {
    bool found = false;
    bool playing = false;
    std::string aumid;
    std::string title;
    std::string artist;
};

class SmtcController {
public:
    bool init() {
        HSTRING cls = nullptr;
        const wchar_t* name = L"Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager";
        if (FAILED(WindowsCreateString(name, (UINT32)wcslen(name), &cls))) return false;
        ISmtcSessionManagerStatics* statics = nullptr;
        HRESULT hr = RoGetActivationFactory(cls, IID_ISmtcSessionManagerStatics, (void**)&statics);
        WindowsDeleteString(cls);
        if (FAILED(hr) || !statics) return false;

        IAsyncOperationWinRT<ISmtcSessionManager*>* op = nullptr;
        hr = statics->RequestAsync(&op);
        statics->Release();
        if (FAILED(hr) || !op) return false;

        if (wait_async_op(op, 1500)) {
            op->GetResults(&mgr_);
        }
        op->Release();
        return mgr_ != nullptr;
    }

    ~SmtcController() {
        if (mgr_) { mgr_->Release(); mgr_ = nullptr; }
    }

    static bool is_spotify_aumid(const std::string& low) {
        return low.find("spotify") != std::string::npos;
    }

    static bool is_ytm_aumid(const std::string& low, const std::string& pwa_id) {
        if (low.find("spotify") != std::string::npos) return false;
        if (!pwa_id.empty() && low.find(to_lower_ascii(pwa_id)) != std::string::npos) return true;
        if (low.find("youtube") != std::string::npos || low.find("ytmusic") != std::string::npos ||
            low.find("ytm") != std::string::npos || low.find("pear") != std::string::npos) return true;
        if (low.find("chrome") != std::string::npos || low.find("msedge") != std::string::npos ||
            low.find("edge") != std::string::npos) return true;
        return false;
    }

    ISmtcSession* find_session(const std::string& target, const std::string& pwa_id) {
        if (!mgr_) return nullptr;
        IVectorViewWinRT<ISmtcSession*>* vec = nullptr;
        if (FAILED(mgr_->GetSessions(&vec)) || !vec) return nullptr;
        uint32_t cnt = 0;
        vec->get_Size(&cnt);
        ISmtcSession* best = nullptr;
        int best_pri = -1;
        for (uint32_t i = 0; i < cnt; ++i) {
            ISmtcSession* sess = nullptr;
            if (FAILED(vec->GetAt(i, &sess)) || !sess) continue;
            HSTRING hs = nullptr;
            std::string aumid;
            if (SUCCEEDED(sess->get_SourceAppUserModelId(&hs)) && hs) {
                aumid = hstr_to_utf8(hs);
                WindowsDeleteString(hs);
            }
            std::string low = to_lower_ascii(aumid);
            int pri = -1;
            if (target == "spotify" && is_spotify_aumid(low)) {
                pri = 10;
            } else if (target == "ytmusic" && is_ytm_aumid(low, pwa_id)) {
                if (low.find("youtube") != std::string::npos || (!pwa_id.empty() && low.find(to_lower_ascii(pwa_id)) != std::string::npos))
                    pri = 10;
                else
                    pri = 5; // Chrome / Edge hosting YouTube Music PWA
            }
            if (pri > best_pri) {
                if (best) best->Release();
                best = sess;
                best_pri = pri;
            } else {
                sess->Release();
            }
        }
        vec->Release();
        return best;
    }

    SmtcSnapshot query(const std::string& target, const std::string& pwa_id) {
        SmtcSnapshot snap;
        ISmtcSession* sess = find_session(target, pwa_id);
        if (!sess) return snap;
        snap.found = true;
        HSTRING hs = nullptr;
        if (SUCCEEDED(sess->get_SourceAppUserModelId(&hs)) && hs) {
            snap.aumid = hstr_to_utf8(hs);
            WindowsDeleteString(hs);
        }
        ISmtcPlaybackInfo* pinfo = nullptr;
        if (SUCCEEDED(sess->GetPlaybackInfo(&pinfo)) && pinfo) {
            int32_t pstat = 0;
            if (SUCCEEDED(pinfo->get_PlaybackStatus(&pstat))) {
                snap.playing = (pstat == 4); // Playing
            }
            pinfo->Release();
        }
        IAsyncOperationWinRT<ISmtcMediaProperties*>* op = nullptr;
        if (SUCCEEDED(sess->TryGetMediaPropertiesAsync(&op)) && op) {
            if (wait_async_op(op, 600)) {
                ISmtcMediaProperties* mp = nullptr;
                if (SUCCEEDED(op->GetResults(&mp)) && mp) {
                    HSTRING ht = nullptr, ha = nullptr;
                    if (SUCCEEDED(mp->get_Title(&ht)) && ht) { snap.title = hstr_to_utf8(ht); WindowsDeleteString(ht); }
                    if (SUCCEEDED(mp->get_Artist(&ha)) && ha) { snap.artist = hstr_to_utf8(ha); WindowsDeleteString(ha); }
                    mp->Release();
                }
            }
            op->Release();
        }
        sess->Release();
        return snap;
    }

    bool send_command(const std::string& target, const std::string& pwa_id, const std::string& cmd) {
        ISmtcSession* sess = find_session(target, pwa_id);
        if (!sess) return false;
        IAsyncOperationWinRT<boolean>* op = nullptr;
        HRESULT hr = E_FAIL;
        if (cmd == "play") hr = sess->TryPlayAsync(&op);
        else if (cmd == "pause") hr = sess->TryPauseAsync(&op);
        else if (cmd == "toggle") hr = sess->TryTogglePlayPauseAsync(&op);
        else if (cmd == "next") hr = sess->TrySkipNextAsync(&op);
        else if (cmd == "prev") hr = sess->TrySkipPreviousAsync(&op);
        boolean res = 0;
        if (SUCCEEDED(hr) && op) {
            if (wait_async_op(op, 700)) op->GetResults(&res);
            op->Release();
        }
        sess->Release();
        return res != 0;
    }

private:
    ISmtcSessionManager* mgr_ = nullptr;
};

// ============================================================================
// PER-APP WASAPI VOLUME CONTROLLER WITH 100% ORIGINAL-VOLUME RESTORATION
// ============================================================================
class WasapiAppMixer {
public:
    ~WasapiAppMixer() {
        restore_all();
    }

    static std::string get_exe_basename_lower(DWORD pid) {
        if (pid == 0) return {};
        HANDLE hp = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
        if (!hp) return {};
        wchar_t buf[MAX_PATH] = {};
        DWORD sz = MAX_PATH;
        std::string res;
        if (QueryFullProcessImageNameW(hp, 0, buf, &sz)) {
            std::wstring full(buf, sz);
            size_t sl = full.find_last_of(L"\\/");
            std::wstring base = (sl == std::wstring::npos) ? full : full.substr(sl + 1);
            res = to_lower_ascii(wstr_to_utf8(base));
        }
        CloseHandle(hp);
        return res;
    }

    static bool is_protected_process(const std::string& exe_low) {
        return exe_low.empty() ||
               exe_low == "openomsi.exe" ||
               exe_low == "omsi.exe" ||
               exe_low == "discord.exe" ||
               exe_low == "aegis_fm_bridge.exe" ||
               exe_low == "ffmpeg.exe" ||
               exe_low == "svchost.exe" ||
               exe_low == "explorer.exe";
    }

    static bool matches_target(const std::string& exe_low, const std::string& target, const std::string& spotify_exe) {
        if (is_protected_process(exe_low)) return false;
        if (target == "spotify") {
            return exe_low == to_lower_ascii(spotify_exe) || exe_low.find("spotify") != std::string::npos;
        }
        if (target == "ytmusic") {
            return exe_low == "youtube music.exe" ||
                   exe_low == "ytmusic.exe" ||
                   exe_low == "pear.exe" ||
                   exe_low == "chrome.exe" ||
                   exe_low == "msedge.exe";
        }
        return false;
    }

    int apply_target_volume(const std::string& target, float vol_01, const std::string& spotify_exe) {
        // only touch the active outside player, never while the radio plays
        if (target != "spotify" && target != "ytmusic") {
            if (!saved_orig_.empty() || !saved_exes_.empty()) restore_all();
            return 0;
        }
        vol_01 = (float)clamp_d(vol_01, 0.0, 1.0);
        // source changed: give all sessions of the old one their volume back first
        if (!active_target_.empty() && active_target_ != target) {
            restore_all();
        }
        active_target_ = target;

        IMMDeviceEnumerator* pEnum = nullptr;
        IMMDevice* pDev = nullptr;
        IAudioSessionManager2* pMgr = nullptr;
        IAudioSessionEnumerator* pSessEnum = nullptr;
        int touched = 0;

        if (FAILED(CoCreateInstance(CLSID_MMDevEnum, nullptr, CLSCTX_ALL, IID_IMMDevEnum, (void**)&pEnum)) || !pEnum)
            return 0;
        if (SUCCEEDED(pEnum->GetDefaultAudioEndpoint(eRender, eMultimedia, &pDev)) && pDev) {
            if (SUCCEEDED(pDev->Activate(IID_IAudioSessMgr2, CLSCTX_ALL, nullptr, (void**)&pMgr)) && pMgr) {
                if (SUCCEEDED(pMgr->GetSessionEnumerator(&pSessEnum)) && pSessEnum) {
                    int count = 0;
                    pSessEnum->GetCount(&count);
                    for (int i = 0; i < count; ++i) {
                        IAudioSessionControl* pCtrl = nullptr;
                        if (FAILED(pSessEnum->GetSession(i, &pCtrl)) || !pCtrl) continue;
                        IAudioSessionControl2* pCtrl2 = nullptr;
                        if (SUCCEEDED(pCtrl->QueryInterface(IID_IAudioSessCtrl2, (void**)&pCtrl2)) && pCtrl2) {
                            DWORD pid = 0;
                            if (SUCCEEDED(pCtrl2->GetProcessId(&pid)) && pid != 0) {
                                std::string exe_low = get_exe_basename_lower(pid);
                                if (matches_target(exe_low, target, spotify_exe)) {
                                    LPWSTR sid_w = nullptr;
                                    std::string sid;
                                    if (SUCCEEDED(pCtrl2->GetSessionInstanceIdentifier(&sid_w)) && sid_w) {
                                        sid = wstr_to_utf8(sid_w);
                                        CoTaskMemFree(sid_w);
                                    } else {
                                        sid = exe_low + ":" + std::to_string(pid);
                                    }
                                    ISimpleAudioVolume* pVol = nullptr;
                                    if (SUCCEEDED(pCtrl->QueryInterface(IID_ISimpleAudVol, (void**)&pVol)) && pVol) {
                                        // dont remember a muted or zero volume
                                        // keep the real value if it is over 0.05 and not muted, else 1.0
                                        if (saved_orig_.find(sid) == saved_orig_.end()) {
                                            float orig = 1.0f;
                                            BOOL muted = FALSE;
                                            bool ok_v = SUCCEEDED(pVol->GetMasterVolume(&orig));
                                            bool ok_m = SUCCEEDED(pVol->GetMute(&muted));
                                            if (!ok_v || (ok_m && muted) || orig <= 0.05f) {
                                                orig = 1.0f;
                                            }
                                            saved_orig_[sid] = orig;
                                            if (saved_exes_.find(exe_low) == saved_exes_.end()) {
                                                saved_exes_[exe_low] = orig;
                                            }
                                        }
                                        if (vol_01 > 0.001f) {
                                            pVol->SetMute(FALSE, nullptr);
                                        }
                                        pVol->SetMasterVolume(vol_01, nullptr);
                                        pVol->Release();
                                        ++touched;
                                    }
                                }
                            }
                            pCtrl2->Release();
                        }
                        pCtrl->Release();
                    }
                    pSessEnum->Release();
                }
                pMgr->Release();
            }
            pDev->Release();
        }
        pEnum->Release();
        return touched;
    }

    int restore_all() {
        if (saved_orig_.empty() && saved_exes_.empty()) {
            active_target_.clear();
            return 0;
        }
        int restored = 0;
        IMMDeviceEnumerator* pEnum = nullptr;
        if (SUCCEEDED(CoCreateInstance(CLSID_MMDevEnum, nullptr, CLSCTX_ALL, IID_IMMDevEnum, (void**)&pEnum)) && pEnum) {
            IMMDeviceCollection* pColl = nullptr;
            if (SUCCEEDED(pEnum->EnumAudioEndpoints(eRender, DEVICE_STATE_ACTIVE, &pColl)) && pColl) {
                UINT devCount = 0;
                pColl->GetCount(&devCount);
                for (UINT d = 0; d < devCount; ++d) {
                    IMMDevice* pDev = nullptr;
                    if (FAILED(pColl->Item(d, &pDev)) || !pDev) continue;
                    IAudioSessionManager2* pMgr = nullptr;
                    if (SUCCEEDED(pDev->Activate(IID_IAudioSessMgr2, CLSCTX_ALL, nullptr, (void**)&pMgr)) && pMgr) {
                        IAudioSessionEnumerator* pSessEnum = nullptr;
                        if (SUCCEEDED(pMgr->GetSessionEnumerator(&pSessEnum)) && pSessEnum) {
                            int count = 0;
                            pSessEnum->GetCount(&count);
                            for (int i = 0; i < count; ++i) {
                                IAudioSessionControl* pCtrl = nullptr;
                                if (FAILED(pSessEnum->GetSession(i, &pCtrl)) || !pCtrl) continue;
                                IAudioSessionControl2* pCtrl2 = nullptr;
                                if (SUCCEEDED(pCtrl->QueryInterface(IID_IAudioSessCtrl2, (void**)&pCtrl2)) && pCtrl2) {
                                    LPWSTR sid_w = nullptr;
                                    std::string sid;
                                    if (SUCCEEDED(pCtrl2->GetSessionInstanceIdentifier(&sid_w)) && sid_w) {
                                        sid = wstr_to_utf8(sid_w);
                                        CoTaskMemFree(sid_w);
                                    }
                                    DWORD pid = 0;
                                    std::string exe_low;
                                    if (SUCCEEDED(pCtrl2->GetProcessId(&pid)) && pid != 0) {
                                        exe_low = get_exe_basename_lower(pid);
                                    }

                                    // restore the session and all other sessions of the same exe, on every audio device
                                    float restore_vol = -1.0f;
                                    auto it = saved_orig_.find(sid);
                                    if (it != saved_orig_.end()) {
                                        restore_vol = it->second;
                                    } else if (!exe_low.empty()) {
                                        auto eit = saved_exes_.find(exe_low);
                                        if (eit != saved_exes_.end()) {
                                            restore_vol = eit->second;
                                        }
                                    }

                                    if (restore_vol >= 0.0f) {
                                        if (restore_vol <= 0.05f) restore_vol = 1.0f;
                                        ISimpleAudioVolume* pVol = nullptr;
                                        if (SUCCEEDED(pCtrl->QueryInterface(IID_ISimpleAudVol, (void**)&pVol)) && pVol) {
                                            pVol->SetMute(FALSE, nullptr);
                                            pVol->SetMasterVolume(restore_vol, nullptr);
                                            pVol->Release();
                                            ++restored;
                                        }
                                    }
                                    pCtrl2->Release();
                                }
                                pCtrl->Release();
                            }
                            pSessEnum->Release();
                        }
                        pMgr->Release();
                    }
                    pDev->Release();
                }
                pColl->Release();
            }
            pEnum->Release();
        }
        saved_orig_.clear();
        saved_exes_.clear();
        active_target_.clear();
        return restored;
    }

    size_t saved_count() const { return saved_orig_.size(); }

private:
    std::map<std::string, float> saved_orig_;
    std::map<std::string, float> saved_exes_;
    std::string active_target_;
};

// ============================================================================
// TR RADIO STREAMER (HIDDEN FFMPEG + REAL-TIME BIQUAD DSP + WAVEOUT)
// ============================================================================
class RadioDspPlayer {
public:
    RadioDspPlayer() {
        job_ = CreateJobObjectW(nullptr, nullptr);
        if (job_) {
            JOBOBJECT_EXTENDED_LIMIT_INFORMATION jeli = {};
            jeli.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
            SetInformationJobObject(job_, JobObjectExtendedLimitInformation, &jeli, sizeof(jeli));
        }
    }

    ~RadioDspPlayer() {
        stop_stream();
        if (job_) { CloseHandle(job_); job_ = nullptr; }
    }

    void set_ffmpeg(const std::wstring& path) { ffmpeg_path_ = path; }

    void update_dsp_targets(double gain, double cutoff_hz, bool lpf_on, double pan) {
        tgt_gain_.store((float)clamp_d(gain, 0.0, 1.0));
        tgt_cutoff_.store((float)clamp_d(cutoff_hz, 220.0, 20000.0));
        tgt_lpf_.store(lpf_on);
        tgt_pan_.store((float)clamp_d(pan, -1.0, 1.0));
    }

    void ensure_playing(const std::string& url) {
        if (url.empty()) { stop_stream(); return; }
        if (running_.load() && current_url_ == url) return;
        stop_stream();
        current_url_ = url;
        {
            std::lock_guard<std::mutex> lk(meta_mtx_);
            icy_title_.clear();
        }
        stream_ok_.store(false);
        running_.store(true);
        worker_ = std::thread(&RadioDspPlayer::stream_loop, this, url);
    }

    void stop_stream() {
        running_.store(false);
        kill_child();
        if (worker_.joinable()) worker_.join();
        current_url_.clear();
        stream_ok_.store(false);
    }

    std::string get_icy_title() {
        std::lock_guard<std::mutex> lk(meta_mtx_);
        return icy_title_;
    }

    bool is_streaming() const { return running_.load() && stream_ok_.load(); }
    bool is_running() const { return running_.load(); }

private:
    void kill_child() {
        std::lock_guard<std::mutex> lk(proc_mtx_);
        if (child_proc_) {
            TerminateProcess(child_proc_, 0);
            CloseHandle(child_proc_);
            child_proc_ = nullptr;
        }
        if (stdout_rd_) { CloseHandle(stdout_rd_); stdout_rd_ = nullptr; }
        if (stderr_rd_) { CloseHandle(stderr_rd_); stderr_rd_ = nullptr; }
    }

    void parse_stderr_loop(HANDLE hErr) {
        char buf[1024];
        std::string line;
        DWORD rd = 0;
        while (running_.load() && ReadFile(hErr, buf, sizeof(buf) - 1, &rd, nullptr) && rd > 0) {
            for (DWORD i = 0; i < rd; ++i) {
                char c = buf[i];
                if (c == '\r' || c == '\n') {
                    if (!line.empty()) {
                        size_t p = line.find("StreamTitle");
                        if (p != std::string::npos) {
                            size_t col = line.find(':', p);
                            if (col != std::string::npos) {
                                std::string t = trim_str(line.substr(col + 1));
                                if (!t.empty() && t != "-" && t != " - ") {
                                    std::lock_guard<std::mutex> lk(meta_mtx_);
                                    icy_title_ = t;
                                }
                            }
                        }
                        line.clear();
                    }
                } else if (line.size() < 512) {
                    line.push_back(c);
                }
            }
        }
    }

    void stream_loop(std::string url) {
        if (ffmpeg_path_.empty()) { running_.store(false); return; }

        // Open waveOut (44100 Hz, 16-bit Stereo PCM)
        WAVEFORMATEX wfx = {};
        wfx.wFormatTag = WAVE_FORMAT_PCM;
        wfx.nChannels = 2;
        wfx.nSamplesPerSec = 44100;
        wfx.wBitsPerSample = 16;
        wfx.nBlockAlign = 4;
        wfx.nAvgBytesPerSec = 44100 * 4;

        HWAVEOUT hwo = nullptr;
        HANDLE hEvent = CreateEventW(nullptr, FALSE, FALSE, nullptr);
        if (waveOutOpen(&hwo, WAVE_MAPPER, &wfx, (DWORD_PTR)hEvent, 0, CALLBACK_EVENT) != MMSYSERR_NOERROR) {
            if (hEvent) CloseHandle(hEvent);
            running_.store(false);
            return;
        }

        constexpr int NUM_BUFS = 6;
        constexpr int FRAMES = 1024; // ~23.2 ms per buffer
        std::vector<int16_t> pcm_bufs[NUM_BUFS];
        WAVEHDR hdrs[NUM_BUFS] = {};
        for (int i = 0; i < NUM_BUFS; ++i) {
            pcm_bufs[i].assign(FRAMES * 2, 0);
            hdrs[i].lpData = (LPSTR)pcm_bufs[i].data();
            hdrs[i].dwBufferLength = FRAMES * 4;
            waveOutPrepareHeader(hwo, &hdrs[i], sizeof(WAVEHDR));
            hdrs[i].dwFlags |= WHDR_DONE;
        }

        // Launch hidden ffmpeg.exe child process
        SECURITY_ATTRIBUTES sa = { sizeof(sa), nullptr, TRUE };
        HANDLE outRd = nullptr, outWr = nullptr, errRd = nullptr, errWr = nullptr;
        CreatePipe(&outRd, &outWr, &sa, 131072);
        CreatePipe(&errRd, &errWr, &sa, 16384);
        SetHandleInformation(outRd, HANDLE_FLAG_INHERIT, 0);
        SetHandleInformation(errRd, HANDLE_FLAG_INHERIT, 0);
        HANDLE nulIn = CreateFileW(L"NUL", GENERIC_READ, FILE_SHARE_READ | FILE_SHARE_WRITE, &sa, OPEN_EXISTING, 0, nullptr);

        std::wstring cmd = L"\"" + ffmpeg_path_ +
            L"\" -hide_banner -loglevel info -reconnect 1 -reconnect_streamed 1 -reconnect_delay_max 4 -icy 1 -i \"" +
            utf8_to_wstr(url) + L"\" -vn -f f32le -ac 2 -ar 44100 pipe:1";

        STARTUPINFOW si = {};
        si.cb = sizeof(si);
        si.dwFlags = STARTF_USESTDHANDLES | STARTF_USESHOWWINDOW;
        si.wShowWindow = SW_HIDE;
        si.hStdInput = nulIn;
        si.hStdOutput = outWr;
        si.hStdError = errWr;

        PROCESS_INFORMATION pi = {};
        std::vector<wchar_t> cmdBuf(cmd.begin(), cmd.end());
        cmdBuf.push_back(L'\0');

        BOOL ok = CreateProcessW(nullptr, cmdBuf.data(), nullptr, nullptr, TRUE,
                                 CREATE_NO_WINDOW | BELOW_NORMAL_PRIORITY_CLASS,
                                 nullptr, nullptr, &si, &pi);

        CloseHandle(outWr);
        CloseHandle(errWr);
        if (nulIn != INVALID_HANDLE_VALUE) CloseHandle(nulIn);

        if (!ok) {
            CloseHandle(outRd);
            CloseHandle(errRd);
            for (int i = 0; i < NUM_BUFS; ++i) waveOutUnprepareHeader(hwo, &hdrs[i], sizeof(WAVEHDR));
            waveOutClose(hwo);
            CloseHandle(hEvent);
            running_.store(false);
            return;
        }

        if (job_) AssignProcessToJobObject(job_, pi.hProcess);
        CloseHandle(pi.hThread);
        {
            std::lock_guard<std::mutex> lk(proc_mtx_);
            child_proc_ = pi.hProcess;
            stdout_rd_ = outRd;
            stderr_rd_ = errRd;
        }

        std::thread meta_thr(&RadioDspPlayer::parse_stderr_loop, this, errRd);

        // DSP state (smooth anti-click transitions)
        StereoBiquadLPF lpf;
        lpf.set_cutoff(20000.0);
        float cur_gain = 0.0f;
        float cur_cutoff = 20000.0f;
        float cur_pan = 0.0f;
        float cur_lpf_mix = 0.0f;

        std::vector<float> f32_in(FRAMES * 2);
        const DWORD bytes_per_blk = FRAMES * 2 * sizeof(float);
        int buf_idx = 0;

        while (running_.load()) {
            // Read exactly one 1024-frame stereo float32 block
            DWORD got = 0;
            bool eof = false;
            while (got < bytes_per_blk && running_.load()) {
                DWORD rd = 0;
                if (!ReadFile(outRd, ((char*)f32_in.data()) + got, bytes_per_blk - got, &rd, nullptr) || rd == 0) {
                    eof = true;
                    break;
                }
                got += rd;
            }
            if (eof || !running_.load()) break;
            stream_ok_.store(true);

            // Wait for next free waveOut buffer
            while (running_.load() && !(hdrs[buf_idx].dwFlags & WHDR_DONE)) {
                WaitForSingleObject(hEvent, 25);
            }
            if (!running_.load()) break;

            const float tg = tgt_gain_.load();
            const float tc = tgt_cutoff_.load();
            const float tp = tgt_pan_.load();
            const float tmix = tgt_lpf_.load() ? 1.0f : 0.0f;

            int16_t* dst = pcm_bufs[buf_idx].data();
            // Process in 128-frame sub-blocks (~2.9 ms) for zipper-free cutoff updates
            constexpr int SUB = 128;
            for (int base = 0; base < FRAMES; base += SUB) {
                cur_cutoff += (tc - cur_cutoff) * 0.14f;
                cur_lpf_mix += (tmix - cur_lpf_mix) * 0.14f;
                if (cur_lpf_mix > 0.005f) {
                    lpf.set_cutoff(cur_cutoff, 44100.0);
                }
                for (int k = 0; k < SUB; ++k) {
                    int f = base + k;
                    // Per-sample smooth gain & pan (tau ~25 ms -> 0 clicks!)
                    cur_gain += (tg - cur_gain) * 0.0012f;
                    cur_pan += (tp - cur_pan) * 0.0012f;

                    float l = f32_in[f * 2];
                    float r = f32_in[f * 2 + 1];

                    if (cur_lpf_mix > 0.005f) {
                        float fl = l, fr = r;
                        lpf.process(fl, fr);
                        l = l * (1.0f - cur_lpf_mix) + fl * cur_lpf_mix;
                        r = r * (1.0f - cur_lpf_mix) + fr * cur_lpf_mix;
                    }

                    // Gentle 3D stereo panning (±65% strength so bus sound stays natural)
                    float p = cur_pan * 0.65f;
                    float ang = (p + 1.0f) * (float)(M_PI * 0.25);
                    float pl = std::cos(ang) * 1.41421356f;
                    float pr = std::sin(ang) * 1.41421356f;

                    float ol = l * cur_gain * pl;
                    float or_ = r * cur_gain * pr;

                    // Soft clip & 16-bit quantize
                    if (ol > 0.99f) ol = 0.99f; else if (ol < -0.99f) ol = -0.99f;
                    if (or_ > 0.99f) or_ = 0.99f; else if (or_ < -0.99f) or_ = -0.99f;

                    dst[f * 2]     = (int16_t)(ol * 32767.0f);
                    dst[f * 2 + 1] = (int16_t)(or_ * 32767.0f);
                }
            }

            waveOutWrite(hwo, &hdrs[buf_idx], sizeof(WAVEHDR));
            buf_idx = (buf_idx + 1) % NUM_BUFS;
        }

        // Clean shutdown
        kill_child();
        if (meta_thr.joinable()) meta_thr.join();
        waveOutReset(hwo);
        for (int i = 0; i < NUM_BUFS; ++i) waveOutUnprepareHeader(hwo, &hdrs[i], sizeof(WAVEHDR));
        waveOutClose(hwo);
        CloseHandle(hEvent);
        stream_ok_.store(false);
        running_.store(false);
    }

    HANDLE job_ = nullptr;
    std::wstring ffmpeg_path_;
    std::string current_url_;
    std::atomic<bool> running_{false};
    std::atomic<bool> stream_ok_{false};
    std::thread worker_;

    std::mutex proc_mtx_;
    HANDLE child_proc_ = nullptr;
    HANDLE stdout_rd_ = nullptr;
    HANDLE stderr_rd_ = nullptr;

    std::mutex meta_mtx_;
    std::string icy_title_;

    std::atomic<float> tgt_gain_{0.0f};
    std::atomic<float> tgt_cutoff_{20000.0f};
    std::atomic<bool>  tgt_lpf_{false};
    std::atomic<float> tgt_pan_{0.0f};
};

// ============================================================================
// ATOMIC STATE.JSON WRITER
// ============================================================================
static void write_state_atomic(const std::wstring& dir, const std::string& json_body) {
    std::wstring tmp = dir + L"\\state.json.tmp";
    std::wstring dst = dir + L"\\state.json";
    HANDLE h = CreateFileW(tmp.c_str(), GENERIC_WRITE, FILE_SHARE_READ, nullptr, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (h != INVALID_HANDLE_VALUE) {
        DWORD wr = 0;
        WriteFile(h, json_body.data(), (DWORD)json_body.size(), &wr, nullptr);
        CloseHandle(h);
        MoveFileExW(tmp.c_str(), dst.c_str(), MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH);
    }
}

// ============================================================================
// GLOBAL SHUTDOWN HOOK FOR WASAPI SAFETY
// ============================================================================
static WasapiAppMixer* g_mixer_ptr = nullptr;
static void emergency_restore_atexit() {
    if (g_mixer_ptr) g_mixer_ptr->restore_all();
}

// ============================================================================
// MAIN ENTRYPOINT (GUI SUBSYSTEM -> ZERO CONSOLE WINDOW!)
// ============================================================================
int WINAPI WinMain(HINSTANCE, HINSTANCE, LPSTR, int) {
    // Resolve data directory (arg1 or exe directory)
    int argc = 0;
    LPWSTR* argv = CommandLineToArgvW(GetCommandLineW(), &argc);

    wchar_t exePath[MAX_PATH] = {};
    GetModuleFileNameW(nullptr, exePath, MAX_PATH);
    std::wstring exeDir(exePath);
    size_t sl = exeDir.find_last_of(L"\\/");
    if (sl != std::wstring::npos) exeDir = exeDir.substr(0, sl);

    std::wstring dataDir = exeDir;
    int portOverride = 0;
    if (argc >= 2 && argv && argv[1][0] != L'\0') {
        std::wstring a1(argv[1]);
        while (!a1.empty() && (a1.back() == L'\\' || a1.back() == L'/')) a1.pop_back();
        if (GetFileAttributesW(a1.c_str()) != INVALID_FILE_ATTRIBUTES) dataDir = a1;
    }
    if (argc >= 3 && argv) {
        portOverride = _wtoi(argv[2]);
    }
    if (argv) LocalFree(argv);

    BridgeConfig cfg = load_config(dataDir + L"\\config.json");
    if (portOverride >= 1024 && portOverride <= 65535) cfg.udp_port = portOverride;

    // Single-instance mutex per UDP port
    std::wstring mtxName = L"Local\\AEGIS_FM_BRIDGE_" + std::to_wstring(cfg.udp_port);
    HANDLE hMutex = CreateMutexW(nullptr, TRUE, mtxName.c_str());
    if (!hMutex || GetLastError() == ERROR_ALREADY_EXISTS) {
        if (hMutex) CloseHandle(hMutex);
        return 0;
    }

    // Initialize WinRT + COM (MTA)
    HRESULT hrRo = RoInitialize(RO_INIT_MULTITHREADED);
    bool comFallback = false;
    if (FAILED(hrRo)) {
        CoInitializeEx(nullptr, COINIT_MULTITHREADED);
        comFallback = true;
    }

    // Winsock UDP bind on 127.0.0.1:19860
    WSADATA wsa = {};
    if (WSAStartup(MAKEWORD(2, 2), &wsa) != 0) {
        CloseHandle(hMutex);
        return 1;
    }

    SOCKET sock = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
    if (sock == INVALID_SOCKET) {
        WSACleanup();
        CloseHandle(hMutex);
        return 1;
    }

    u_long nonblock = 1;
    ioctlsocket(sock, FIONBIO, &nonblock);

    sockaddr_in addr = {};
    addr.sin_family = AF_INET;
    addr.sin_port = htons((u_short)cfg.udp_port);
    inet_pton(AF_INET, "127.0.0.1", &addr.sin_addr);

    if (bind(sock, (sockaddr*)&addr, sizeof(addr)) != 0) {
        closesocket(sock);
        WSACleanup();
        CloseHandle(hMutex);
        return 0; // Another instance bound already
    }

    std::vector<Station> stations = load_stations(dataDir + L"\\stations.json");
    std::wstring ffmpegExe = find_ffmpeg_exe(cfg);

    RadioDspPlayer radio;
    radio.set_ffmpeg(ffmpegExe);

    SmtcController smtc;
    smtc.init();

    WasapiAppMixer mixer;
    g_mixer_ptr = &mixer;
    std::atexit(emergency_restore_atexit);

    AcousticInput cur;
    AcousticResult last_ac;
    SmtcSnapshot last_smtc;

    bool prev_elec = false;
    bool paused_by_elec = false;
    bool dry_run = false;
    int last_cmd_seq = -1;
    std::string prev_source = "radio";

    uint64_t start_t = now_ms();
    uint64_t last_udp_t = start_t;
    bool got_any_udp = false;
    uint64_t last_smtc_poll_t = 0;
    uint64_t last_wasapi_t = 0;
    uint64_t last_state_write_t = 0;
    bool state_dirty = true;
    bool running = true;

    // Startup grace: allow up to 10s for first UDP packet, then strict 4s watchdog
    const uint64_t STARTUP_GRACE_MS = 10000;

    char pkt[8192];
    while (running) {
        uint64_t now = now_ms();

        // 1. Drain all queued UDP packets (always keep freshest telemetry + execute commands)
        for (int n = 0; n < 32; ++n) {
            sockaddr_in from = {};
            int flen = sizeof(from);
            int len = recvfrom(sock, pkt, sizeof(pkt) - 1, 0, (sockaddr*)&from, &flen);
            if (len <= 0) break;
            pkt[len] = '\0';
            std::string js(pkt, len);

            got_any_udp = true;
            last_udp_t = now;

            double dv = 0.0;
            std::string sv;
            if (json_get_double(js, "elec", dv))     cur.elec_ok = (dv > 0.5);
            if (json_get_double(js, "in_cab", dv))   cur.in_cab = (dv > 0.5);
            if (json_get_string(js, "view", sv))     cur.view = sv;
            if (json_get_double(js, "dist", dv))     cur.dist_m = dv;
            if (json_get_double(js, "pan", dv))      cur.pan = dv;
            if (json_get_double(js, "open", dv))     cur.openness = dv;
            if (json_get_double(js, "vol", dv))      cur.user_vol = clamp_d(dv, 0.0, 1.0);
            if (json_get_double(js, "game_vol", dv)) cur.game_vol = clamp_d(dv, 0.0, 1.0);
            if (json_get_double(js, "play", dv))     cur.user_playing = (dv > 0.5);
            if (json_get_double(js, "dry_run", dv))  dry_run = (dv > 0.5);
            if (json_get_double(js, "st", dv)) {
                int idx = (int)dv;
                if (!stations.empty()) {
                    if (idx < 1) idx = 1;
                    if (idx > (int)stations.size()) idx = (int)stations.size();
                    cur.station_idx = idx;
                }
            }
            if (json_get_string(js, "src", sv)) {
                if (sv == "radio" || sv == "spotify" || sv == "ytmusic") cur.source = sv;
            }

            // Monotonic command execution
            std::string cmd;
            double cseq_d = -1;
            if (json_get_string(js, "cmd", cmd) && !cmd.empty()) {
                int cseq = json_get_double(js, "cmd_seq", cseq_d) ? (int)cseq_d : (last_cmd_seq + 1);
                if (cseq != last_cmd_seq) {
                    last_cmd_seq = cseq;
                    state_dirty = true;
                    if (cmd == "shutdown") {
                        running = false;
                        break;
                    } else if (cmd == "reload") {
                        stations = load_stations(dataDir + L"\\stations.json");
                    } else if (cur.source == "spotify" || cur.source == "ytmusic") {
                        if (cmd == "play" || cmd == "pause" || cmd == "toggle" || cmd == "next" || cmd == "prev") {
                            if (cmd == "pause") paused_by_elec = false;
                            if (cur.elec_ok || cmd == "pause") {
                                smtc.send_command(cur.source, cfg.ytm_pwa_id, cmd);
                            }
                        }
                    }
                }
            }
        }
        if (!running) break;

        // 2. Watchdog check: exit cleanly if OMSI closed/crashed (4s timeout)
        uint64_t timeout_lim = got_any_udp ? cfg.watchdog_ms : STARTUP_GRACE_MS;
        if (now - last_udp_t >= timeout_lim) {
            running = false;
            break;
        }

        // 3. Handle source transitions cleanly
        if (cur.source != prev_source) {
            if (prev_source == "radio") {
                radio.stop_stream();
            } else {
                // Switching away from Spotify / YT Music: 100% restore Windows volume!
                if (cur.user_playing) {
                    smtc.send_command(prev_source, cfg.ytm_pwa_id, "pause");
                }
                mixer.restore_all();
            }
            paused_by_elec = false;
            prev_source = cur.source;
            state_dirty = true;
        }

        // 4. Compute exact acoustics
        AcousticResult ac = compute_acoustics(cur, cfg);
        last_ac = ac;

        // 5. Ignition drop / return auto-pause & auto-resume for Spotify / YT Music
        if (cur.source == "spotify" || cur.source == "ytmusic") {
            if (prev_elec && !cur.elec_ok) {
                if (cur.user_playing || last_smtc.playing) {
                    smtc.send_command(cur.source, cfg.ytm_pwa_id, "pause");
                    paused_by_elec = true;
                    state_dirty = true;
                }
            } else if (!prev_elec && cur.elec_ok) {
                if (paused_by_elec && cur.user_playing) {
                    smtc.send_command(cur.source, cfg.ytm_pwa_id, "play");
                    paused_by_elec = false;
                    state_dirty = true;
                }
            }
        } else {
            paused_by_elec = false;
        }
        prev_elec = cur.elec_ok;

        // 6. Drive active audio path
        if (cur.source == "radio") {
            if (mixer.saved_count() > 0) mixer.restore_all();
            radio.update_dsp_targets(ac.gain, ac.cutoff_hz, ac.lpf_enabled, ac.pan);
            if (!dry_run && cur.elec_ok && cur.user_playing && !stations.empty()) {
                int sidx = std::max(1, std::min((int)stations.size(), cur.station_idx));
                radio.ensure_playing(stations[sidx - 1].url);
            } else {
                if (radio.is_running()) radio.stop_stream();
            }
        } else {
            if (radio.is_running()) radio.stop_stream();

            // Poll SMTC every 350 ms
            if (now - last_smtc_poll_t >= 350 || state_dirty) {
                last_smtc_poll_t = now;
                last_smtc = smtc.query(cur.source, cfg.ytm_pwa_id);
            }

            // nothing was started by the player yet (user_playing == false):
            // never turn down another program,
            // give the volume back at once if we did
            if (now - last_wasapi_t >= 60) {
                last_wasapi_t = now;
                if (cur.user_playing) {
                    bool allow_wasapi = (cur.source == "spotify") || last_smtc.found;
                    if (allow_wasapi) {
                        mixer.apply_target_volume(cur.source, (float)ac.gain, cfg.spotify_exe);
                    }
                } else {
                    if (mixer.saved_count() > 0) mixer.restore_all();
                }
            }
        }

        // 7. Write state.json every 150 ms (or immediately when dirty)
        if (state_dirty || (now - last_state_write_t >= 150)) {
            state_dirty = false;
            last_state_write_t = now;

            std::string st_name, st_genre, now_title, now_artist;
            bool is_playing_now = false;
            if (cur.source == "radio") {
                if (!stations.empty()) {
                    int sidx = std::max(1, std::min((int)stations.size(), cur.station_idx));
                    st_name = stations[sidx - 1].name;
                    st_genre = stations[sidx - 1].genre;
                }
                now_title = radio.get_icy_title();
                if (now_title.empty()) now_title = st_genre;
                is_playing_now = cur.elec_ok && cur.user_playing && radio.is_running();
            } else {
                st_name = (cur.source == "spotify") ? "Spotify" : "YouTube Music";
                now_title = last_smtc.title;
                now_artist = last_smtc.artist;
                is_playing_now = cur.elec_ok && cur.user_playing && last_smtc.playing;
            }

            std::ostringstream oss;
            oss.setf(std::ios::fixed);
            oss.precision(4);
            oss << "{";
            oss << "\"alive\":true,";
            oss << "\"ts\":" << now << ",";
            oss << "\"src\":\"" << json_escape(cur.source) << "\",";
            oss << "\"playing\":" << (is_playing_now ? "true" : "false") << ",";
            oss << "\"station_idx\":" << cur.station_idx << ",";
            oss << "\"station_count\":" << stations.size() << ",";
            oss << "\"station_name\":\"" << json_escape(st_name) << "\",";
            oss << "\"title\":\"" << json_escape(now_title) << "\",";
            oss << "\"artist\":\"" << json_escape(now_artist) << "\",";
            oss << "\"acoustic_state\":\"" << json_escape(ac.state) << "\",";
            oss << "\"dsp_gain\":" << ac.gain << ",";
            oss << "\"dsp_cutoff_hz\":" << ac.cutoff_hz << ",";
            oss << "\"dsp_lpf\":" << (ac.lpf_enabled ? "true" : "false") << ",";
            oss << "\"dsp_pan\":" << ac.pan << ",";
            oss << "\"smtc_found\":" << (last_smtc.found ? "true" : "false") << ",";
            oss << "\"smtc_aumid\":\"" << json_escape(last_smtc.aumid) << "\",";
            oss << "\"wasapi_saved\":" << mixer.saved_count() << ",";
            oss << "\"ffmpeg_ok\":" << (!ffmpegExe.empty() ? "true" : "false") << ",";
            oss << "\"stations\":[";
            for (size_t i = 0; i < stations.size(); ++i) {
                if (i) oss << ",";
                oss << "\"" << json_escape(stations[i].name) << "\"";
            }
            oss << "]}";
            write_state_atomic(dataDir, oss.str());
        }

        Sleep(16);
    }

    // 100% CLEAN SHUTDOWN & WASAPI VOLUME RESTORE
    radio.stop_stream();
    int restored = mixer.restore_all();
    g_mixer_ptr = nullptr;

    {
        std::ostringstream oss;
        oss << "{\"alive\":false,\"restored_sessions\":" << restored << ",\"ts\":" << now_ms() << "}";
        write_state_atomic(dataDir, oss.str());
    }

    closesocket(sock);
    WSACleanup();
    if (comFallback) CoUninitialize();
    else RoUninitialize();
    CloseHandle(hMutex);
    return 0;
}
