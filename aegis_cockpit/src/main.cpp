// AEGIS COCKPIT - overlay + udp record/replay/verify
// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Rasthoth
// aegis_cockpit.exe [data_folder] [udp_port] [--game-exe name] [--seconds n] [--selftest] [--style name] [--diag] [--offscreen]
// --demo           plays the demo on screen without the game, no network (Esc closes, F10 hides)
// --audio-port n   local port of the radio speech state (8090, the real one is read from server.json)
// --lang xx        language of the demo, pictures and recordings (en, tr, de, ...)
// --verify file    checks a recording without a window: <data_folder>/verify.txt, exit 0 = no difference
// --replay file    plays a recording at real speed [--speed x] [--loop], no network
// --ride map --trip name [--from m] [--date yyyymmdd]   virtual drive on a real map and route
// --map map [--date yyyymmdd]   map for recordings that dont contain one (empty = found by the trip)
// --profiles file  writes the profiles of all installed buses (not needed, the current bus is read automatically)
// --shot folder --at 3,10.5,20 [--size 1920x245] [--glass] [--look n] [--swap sn]   pictures (BMP) from demo or recording without a window
#include "adas_brain.h"
#include "audio_watch.h"
#include "demo.h"
#include "lang.h"
#include "net.h"
#include "plugin_keys.h"
#include "update.h"
#include "profile.h"
#include "renderer.h"
#include "text.h"
#include "window.h"
#include <shellapi.h>
#include <timeapi.h>
#include <tlhelp32.h>
#include <algorithm>
#include <cmath>
#include <cstdarg>
#include <cstdio>
#include <cwchar>
#include <vector>

#ifndef CREATE_WAITABLE_TIMER_HIGH_RESOLUTION
#define CREATE_WAITABLE_TIMER_HIGH_RESOLUTION 0x00000002
#endif

Log g_log;

// utf-8 -> utf-16
std::wstring toWide(const std::string& s) {
    int n = MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), nullptr, 0);
    std::wstring w(n, 0);
    MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), w.data(), n);
    return w;
}
// utf-16 -> utf-8
std::string toUtf8(const std::wstring& s) {
    int n = WideCharToMultiByte(CP_UTF8, 0, s.data(), (int)s.size(), nullptr, 0, nullptr, nullptr);
    std::string r(n, 0);
    WideCharToMultiByte(CP_UTF8, 0, s.data(), (int)s.size(), r.data(), n, nullptr, nullptr);
    return r;
}

// open the log, big old one is replaced
void Log::open(const std::wstring& dir) {
    if (dir.empty()) return;
    path = dir + L"\\overlay.log";
    WIN32_FILE_ATTRIBUTE_DATA fa{};
    if (GetFileAttributesExW(path.c_str(), GetFileExInfoStandard, &fa) && fa.nFileSizeLow > 512 * 1024)
        MoveFileExW(path.c_str(), (path + L".old").c_str(), MOVEFILE_REPLACE_EXISTING);
}
// write one log line
void Log::line(const char* f, ...) {
    if (path.empty()) return;
    SYSTEMTIME t;
    GetLocalTime(&t);
    char head[40], body[1024];
    snprintf(head, sizeof head, "%04d-%02d-%02d %02d:%02d:%02d.%03d  ", t.wYear, t.wMonth, t.wDay, t.wHour, t.wMinute, t.wSecond, t.wMilliseconds);
    va_list a;
    va_start(a, f);
    vsnprintf(body, sizeof body, f, a);
    va_end(a);
    const std::string s = std::string(head) + body + "\r\n";
    {
        std::lock_guard<std::mutex> lk(mx_);
        if (bg_) { text_ += s; cv_.notify_one(); return; }
    }
    put(s);
}
// add text to the log file
void Log::put(const std::string& s) {
    std::lock_guard<std::mutex> lk(file_);
    if (FILE* fp = _wfopen(path.c_str(), L"ab")) { fwrite(s.data(), 1, s.size(), fp); fclose(fp); }
}
// only the newest state counts
void Log::state(const std::wstring& file, std::string text) {
    {
        std::lock_guard<std::mutex> lk(mx_);
        if (bg_) { stateFile_ = file; state_ = std::move(text); cv_.notify_one(); return; }
    }
    live_.json(file, text);
}
void Log::background(bool on) {
    if (on == th_.joinable()) return;
    { std::lock_guard<std::mutex> lk(mx_); bg_ = on; }
    if (on) { th_ = std::thread([this] { run(); }); return; }
    cv_.notify_one();
    th_.join();                                    // writes what is left
}
void Log::run() {
    std::unique_lock<std::mutex> lk(mx_);
    for (;;) {
        cv_.wait(lk, [this] { return !bg_ || !text_.empty() || !state_.empty(); });
        const bool last = !bg_;
        std::string a, b;
        a.swap(text_);
        b.swap(state_);
        const std::wstring file = stateFile_;
        lk.unlock();
        if (!a.empty()) put(a);
        if (!b.empty()) live_.json(file, b);
        lk.lock();
        if (last) return;
    }
}

// ms clock
static double nowMs() {
    static LARGE_INTEGER f = [] { LARGE_INTEGER q; QueryPerformanceFrequency(&q); return q; }();
    LARGE_INTEGER q;
    QueryPerformanceCounter(&q);
    return q.QuadPart * 1000.0 / f.QuadPart;
}

// if our parent is the game return its handle, we close when the game closes
static HANDLE openGameParent(const std::wstring& exe) {
    DWORD me = GetCurrentProcessId(), pp = 0;
    HANDLE s = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    if (s == INVALID_HANDLE_VALUE) return nullptr;
    PROCESSENTRY32W e{};
    e.dwSize = sizeof e;
    for (BOOL ok = Process32FirstW(s, &e); ok; ok = Process32NextW(s, &e))
        if (e.th32ProcessID == me) { pp = e.th32ParentProcessID; break; }
    CloseHandle(s);
    if (!pp || _wcsicmp(processName(pp).c_str(), exe.c_str()) != 0) return nullptr;
    return OpenProcess(SYNCHRONIZE, FALSE, pp);
}

static std::string jsonEsc(const std::string& s) {
    std::string r;
    for (char c : s) { if (c == '"' || c == '\\') r += '\\'; if ((unsigned char)c >= 32) r += c; }
    return r;
}

// state.json for the lua side
static void writeState(const std::wstring& dir, const HudView& v, bool visible, unsigned focusChanges, bool alive, bool ready, double silent, const std::string& profile, int port, const omsi::NavState* nav = nullptr) {
    if (dir.empty()) return;
    char b[1200];                                    // the profile is added after it, it can be long
    snprintf(b, sizeof b, "{\"alive\":%s,\"ready\":%s,\"port\":%d,\"lang\":\"%s\",\"radio_silent\":%.0f,\"ts\":%llu,\"fps\":%.1f,\"frame_ms\":%.2f,\"frame_max_ms\":%.2f,\"draw_ms\":%.3f,\"gpu_ms\":%.3f,\"target\":%d,"
               "\"focus\":%s,\"visible\":%s,\"paused\":%s,\"hb_hz\":%.1f,\"hb_lost\":%u,\"focus_changes\":%u,\"lost\":%u,\"bad\":%u,\"checks\":%u,\"diffs\":%u,\"gpu\":\"%s\"",
            alive ? "true" : "false", ready ? "true" : "false", port, langCode(), silent, (unsigned long long)GetTickCount64(), v.fps, v.frameMs, v.frameMaxMs, v.drawMs, v.gpuMs, v.target,
            v.focused ? "true" : "false", visible ? "true" : "false", v.paused ? "true" : "false",
            v.hbHz, v.hbLost, focusChanges, v.lost, v.bad, v.checks, v.diffs, jsonEsc(toUtf8(v.gpu)).c_str());
    // 1 on the route, 2 left it or turned around, 0 not known. motor_hud asks this before it says wrong way
    const int route = !nav || !nav->route ? 0 : nav->onRoute && !nav->uturn ? 1 : 2;
    g_log.state(dir + L"\\state.json", b + sfmt(",\"route\":%d", route) + (profile.empty() ? std::string() : ",\"profile\":" + profile) + "}");
}

// check a recording against the texts of the old hud
static int verifyFile(const std::wstring& file, const std::wstring& dir) {
    Telemetry t;
    Verify v;
    std::vector<std::string> news;
    double last = 0;
    long n = replayFile(file, [&](double ms, const std::string& m) {
        Json j;
        last = ms;
        if (!Json::parse(m, j) || j.type != Json::Obj) { ++t.bad; return true; }
        v.onPacket(t, t.apply(j, (unsigned long long)ms), j, news);
        return true;
    });
    std::string o = sfmt("AEGIS COCKPIT recording check: %ld packets, %.1f s, bad %u\r\n", n, last / 1000, t.bad);
    for (int i = 0; i < SRC_COUNT; ++i)
        o += sfmt("  %-5s %6u packets  %5.1f/s  lost %u\r\n", kSrcName[i], t.link[i].count, last > 0 ? t.link[i].count * 1000 / last : 0, t.link[i].lost);
    o += sfmt("HUD comparison: %u checks, %u differences, %u skipped (lost packets)\r\n", v.checks, v.diffs, v.skipped);
    for (auto& f : v.fields) o += sfmt("  %-18s %6u checks  %u differences\r\n", f.first.c_str(), f.second.first, f.second.second);
    for (auto& s : news) o += s + "\r\n";
    // a source is missing: dont say "no difference" without comparing
    const bool all = t.link[SRC_MH].count && t.link[SRC_ADAS].count && t.link[SRC_IBIS].count && t.link[SRC_DISP].count;
    const bool ok = n > 0 && !t.bad && !v.diffs && all;
    o += n < 0 ? "RESULT: CANNOT OPEN THE FILE\r\n" : ok ? (v.checks ? "RESULT: OK\r\n" : "RESULT: OK (old hud was hidden, nothing to compare)\r\n") : !all ? "RESULT: INCOMPLETE (no packets from at least one source)\r\n" : "RESULT: DIFFERENT\r\n";
    if (FILE* f = _wfopen((dir + L"\\verify.txt").c_str(), L"wb")) { fwrite(o.data(), 1, o.size(), f); fclose(f); }
    return ok ? 0 : 1;
}

// ---- helpers that run without a window ----
static bool writeBmp(const std::wstring& path, const std::vector<uint32_t>& px, int w, int h) {
    BITMAPFILEHEADER fh{}; BITMAPINFOHEADER ih{};
    ih.biSize = sizeof ih; ih.biWidth = w; ih.biHeight = -h; ih.biPlanes = 1; ih.biBitCount = 32;
    fh.bfType = 0x4D42; fh.bfOffBits = sizeof fh + sizeof ih; fh.bfSize = fh.bfOffBits + (DWORD)(px.size() * 4);
    FILE* f = _wfopen(path.c_str(), L"wb");
    if (!f) return false;
    const bool ok = fwrite(&fh, sizeof fh, 1, f) == 1 && fwrite(&ih, sizeof ih, 1, f) == 1 && fwrite(px.data(), 4, px.size(), f) == px.size();
    fclose(f);
    return ok;
}

// passes map and trip from the telemetry to the map engine
struct MapArgs { std::string map, trip, ride; int date = 0; double from = 0, wrong = 0; };   // wrong: turn into a wrong road after this many meters
static void feedMap(omsi::MapService& ms, const Telemetry& t, const MapArgs& a) {
    if (!std::isnan(t.ego.x)) ms.pos(t.ego.x, t.ego.y);
    ms.world(!a.map.empty() ? a.map : t.world.map, a.date ? a.date : t.world.date, t.world.tile);
    omsi::TripRequest q;
    if (t.slow.duty || t.ibis.duty) {
        q.trip = !a.trip.empty() ? a.trip : !t.trip.name.empty() ? t.trip.name : t.ibis.trip;
        if (a.trip.empty() && !t.trip.name.empty()) {
            q.track = t.trip.track; q.reverse = t.trip.reverse;
            for (auto& s : t.trip.stops) q.stops.push_back({s.id, "", s.x, s.y});
        }
    }
    ms.trip(q);
}

struct ShotArgs { bool sign = false; float dark = 0; int alert = 0; bool navi = false; Telemetry::Navi nav; MapArgs map; std::wstring dir, at, replay; int w = 1920, h = 245, look = 0; bool glass = false; double swap = -1; };
// runs demo or recording in 1/60 s steps of virtual time and saves pictures at the given times
static int shots(Renderer& ren, const ShotArgs& a, omsi::MapService& maps) {
    std::vector<double> at;
    for (size_t i = 0; i < a.at.size();) { size_t e = a.at.find(L',', i); if (e == std::wstring::npos) e = a.at.size(); at.push_back(_wtof(a.at.substr(i, e - i).c_str())); i = e + 1; }
    std::sort(at.begin(), at.end());
    std::vector<std::pair<double, std::string>> rec;
    if (!a.replay.empty() && replayFile(a.replay, [&](double ms, const std::string& m) { rec.push_back({ms, m}); return true; }) <= 0) return 2;
    Shared sh;
    Demo demo;
    std::unique_ptr<Ride> ride;
    if (!a.map.ride.empty()) { ride = std::make_unique<Ride>(maps.get(), a.map.from, a.map.wrong); }
    CockpitModel mo;
    HudView v;
    v.alpha = 1;
    size_t ri = 0, n = 0;
    std::vector<uint32_t> px;
    ren.setNavi(a.navi);
    SignView big;
    if (a.sign) ren.setSign(&big);
    if (a.navi) { ren.navi.look(a.nav.style, a.nav.pos, (float)a.nav.size); ren.navi.place(a.w / (float)a.nav.size / (std::min(a.w / 1536.f, a.h / 864.f)), a.h / (float)a.nav.size / std::min(a.w / 1536.f, a.h / 864.f)); ren.navi.whole = true; }
    for (double t = 0; n < at.size(); t += 1 / 60.0) {
        const unsigned long long ms = 100000 + (unsigned long long)(t * 1000);
        if (ride) ride->step(t, ms, sh.tel, sh.link, sh.audio);
        else if (rec.empty()) demo.step(t, ms, sh.tel, sh.link, sh.audio);
        else for (; ri < rec.size() && rec[ri].first <= t * 1000; ++ri) {
            Json j;
            if (!Json::parse(rec[ri].second, j)) continue;
            if (j.s("src") == "sign") sh.tel.readSign(j, ms); else sh.tel.apply(j, ms);
        }
        // virtual time runs faster than real time, wait for the map
        const bool map = ride || !rec.empty();
        if (map) { feedMap(maps, sh.tel, a.map); maps.settle(20000); }
        const omsi::NavWorld nw = map ? maps.get() : omsi::NavWorld();
        ModelInput in{1 / 60.0, ms, false, a.glass || sh.link.glass, a.look, rec.empty() ? &sh.audio : nullptr, &nw};
        mo.step(sh.tel, in);
        if (map) maps.reroute(mo.reroute());
        if (a.swap >= 0 && t >= a.swap) ren.setStyle("yarim_ay");
        ren.step(mo.frame());
        if (a.navi) ren.navi.step(mo.frame(), a.nav, true);
        if (a.sign) big.step(sh.tel.sign, true, a.navi ? a.nav : sh.tel.navi, a.dark, 1 / 60.f);
        ren.setAlert(a.alert);
        while (n < at.size() && t >= at[n]) {
            if (FAILED(ren.snapshot(mo.frame(), v, px))) return 1;
            wchar_t b[64];
            swprintf(b, 64, L"\\frame_%08.3f.bmp", at[n]);
            if (!writeBmp(a.dir + b, px, a.w, a.h)) return 3;
            ++n;
        }
    }
    return 0;
}

// state machine test: timing and order, without drawing
static bool modelTest() {
    struct Sim {
        CockpitModel m; Telemetry t; unsigned long long ms = 1000;
        void run(double sec, bool feed = true) {
            for (double k = 0; k < sec; k += 1 / 60.0) {
                ms += 17;
                if (feed) { t.link[SRC_MH].lastMs = ms; ++t.fastRev; t.link[SRC_MH].count++; }
                m.step(t, {1 / 60.0, ms, false, false, 0, nullptr, nullptr});
            }
        }
    } s;
    int bad = 0;
    auto ck = [&](const char* n, bool ok) { if (!ok) { ++bad; g_log.line("model ERROR: %s", n); } };
    const auto& f = s.m.frame();
    s.t.slow.veh = s.t.slow.hud = true; s.t.fast.gear = "N";
    s.t.fast.elec = 0; s.t.fast.engOn = 0; s.run(1);
    ck("ignition off: hidden", !f.visible() && f.stage == Stage::Off);
    s.t.fast.elec = 1; s.run(1.2);
    ck("ignition: IBIS", f.ibis > 0.99f && f.dome < 0.01f);
    s.t.fast.engOn = 1; s.t.fast.rpm = 600; s.run(0.8);
    ck("start: dome first", f.ibis < 0.05f && f.dome > 0.05f && f.wings < 0.05f);
    float peak = 0; bool swept = false;
    for (int i = 0; i < 260; ++i) { s.run(0.016); peak = std::max(peak, f.rpmBar); swept |= f.sweep >= 0; }
    ck("wings are open", f.wings > 0.99f && f.dome > 0.99f);
    ck("greeting: full rpm and lights", peak > 0.97f && swept && f.sweep < 0 && std::fabs(f.rpmBar - 600 / f.maxRpm) < 0.02f);
    s.t.fast.engOn = 0; s.t.fast.rpm = 0; s.run(2.3);
    ck("2.3 s stop: cockpit stays", f.stage == Stage::Drive && f.wings > 0.99f);
    s.t.fast.engOn = 1; s.t.fast.rpm = 600; s.run(0.5);
    ck("start again: no animation", f.wings > 0.99f && f.sweep < 0);
    s.t.fast.gear = "D"; s.t.fast.engOn = 0; s.t.fast.rpm = 0; s.run(20);
    ck("start-stop in gear: cockpit stays", f.stage == Stage::Drive && f.wings > 0.99f);
    s.t.fast.gear = "N"; s.run(2.9 + 2);
    ck("stop in N: IBIS", f.stage == Stage::Ibis && f.ibis > 0.95f && f.dome < 0.01f);
    s.t.fast.engOn = 1; s.run(5); s.t.ibis.vis = "manual"; s.run(2);
    ck("I: briefing", f.brief && f.ibis > 0.95f && f.dome < 0.01f);
    s.t.ibis.vis = "hidden"; s.run(2.2);
    ck("I: back", !f.brief && f.ibis < 0.01f && f.wings > 0.99f && f.sweep < 0);
    s.run(5, false);
    ck("no data: freezes, stays open", f.stale && f.wings > 0.99f);
    s.run(0.2); ck("data is back", !f.stale && f.wings > 0.99f);
    s.t.fast.elec = 0; s.t.fast.engOn = 0; s.run(2.5);
    ck("ignition off again: hidden", !f.visible());
    s.t.fast.elec = 1; s.t.fast.engOn = -1; s.t.fast.rpm = 90; s.run(1.5);
    ck("old recording: 90 rpm is no start", f.stage == Stage::Ibis);
    s.t.fast.rpm = 140; s.run(0.1); ck("old recording: >100 engine runs", f.stage == Stage::Drive);
    s.t.fast.engOn = 0; s.t.fast.evReady = 1; s.t.fast.rpm = 0; s.run(5);
    ck("EV ready: cockpit", f.stage == Stage::Drive && f.wings > 0.99f);
    s.t.slow.veh = false; s.run(2.5); ck("left the bus: hidden", !f.visible());
    return bad == 0;
}

// radio test: stays open until the speech ends, uses an estimate without the server, does not freeze with the game
static bool radioTest() {
    int bad = 0;
    auto ck = [&](const char* n, bool ok) { if (!ok) { ++bad; g_log.line("telsiz ERROR: %s", n); } };
    struct Sim {
        RadioLogic r; RadioView v; Telemetry::Radio p; AudioState a; unsigned rev = 0;
        Sim() { p.tts = true; a.known = a.ok = a.tts = true; }
        void card(double id, const char* lv, double ts, double rem = 7) { Card c; c.id = id; c.level = lv; c.title = "T"; c.msg = std::to_string((int)id); c.ts = ts; c.ttl = c.rem = rem; p.cards.insert(p.cards.begin(), c); if (p.cards.size() > 2) p.cards.pop_back(); ++rev; }
        void run(double s) { for (double t = 0; t < s; t += 0.02) r.step(p, rev, a, 0.02, v); }
    };
    { Sim s; s.run(1); ck("no card: closed, no request", !s.v.open && !s.r.wantAudio());
      s.card(1, "INFO", 10); s.run(2); ck("waiting for speech: open", s.v.open && !s.v.speaking && s.r.wantAudio());
      s.a.playing = true; s.a.feedTs = 12; s.run(20); ck("20 s speech: stays open", s.v.open && s.v.speaking);
      s.p.cards.clear(); ++s.rev; s.run(2); ck("lua removed the card, speech goes on: open", s.v.open);
      s.a.playing = false; s.run(0.5); ck("short silence: open", s.v.open); s.run(0.6); ck("speech done: closed", !s.v.open && !s.r.wantAudio());
      ck("no chime wanted", s.r.silentId() < 0); }
    { Sim s; s.card(1, "INFO", 10); s.a.playing = true; s.a.feedTs = 10.5; s.run(3); s.card(2, "WARN", 14); s.run(3);
      ck("second card waits", s.v.cur.id == 1); s.a.playing = false; s.run(0.3); s.a.playing = true; s.a.feedTs = 17; s.run(1);
      ck("card changes with the second speech", s.v.cur.id == 2 && s.v.open && s.v.swap == 1); s.a.playing = false; s.run(4); ck("queue is empty", !s.v.open); }
    { Sim s; s.card(1, "INFO", 10); s.card(2, "CRIT", 11); s.run(0.1); ck("critical first", s.v.cur.id == 2); }
    { Sim s; s.card(1, "INFO", 10); s.a.playing = s.a.shared = true; s.run(9); ck("shared channel: card waits", s.v.open && !s.v.speaking && s.r.silentId() < 0); }
    { Sim s; s.card(3, "INFO", 10, 4); s.run(7); ck("no speech made: closes, asks for the chime", !s.v.open && s.r.silentId() == 3); }
    { Sim s; s.a = {}; s.a.known = true; s.card(4, "INFO", 10, 7); s.run(6.5); ck("no server: guessed time", s.v.open && s.r.silentId() == 4); s.run(1); ck("no server: time is up", !s.v.open); }
    { Sim s; s.card(1, "INFO", 10); s.run(1); s.p.muted = true; s.p.cards.clear(); ++s.rev; s.run(0.1); ck("End: closes at once", !s.v.open); }
    { Sim s; s.card(1, "INFO", 10); s.a.playing = true; s.a.feedTs = 11; s.run(5); s.run(60); ck("stuck sound: upper limit", !s.v.open); }
    {   // game paused: the model keeps the radio running
        CockpitModel m; Telemetry t; AudioState a; a.known = a.ok = a.tts = a.playing = true; a.feedTs = 11;
        t.link[SRC_MH].count = 1; t.fastRev = 1; t.radio.tts = true; Card c; c.id = 1; c.ts = 10; c.ttl = c.rem = 5; c.title = "T"; t.radio.cards = {c}; t.radioRev = 1;
        for (int i = 0; i < 600; ++i) m.step(t, {1 / 60.0, 99999, true, false, 0, &a, nullptr});
        ck("pause: open while speaking", m.frame().radio.open);
        a.playing = false; for (int i = 0; i < 90; ++i) m.step(t, {1 / 60.0, 99999, true, false, 0, &a, nullptr});
        ck("pause: closes after the speech", !m.frame().radio.open);
    }
    const AudioState p = AudioWatch::parse("{\"playing\":true,\"tts_active\":true,\"queue_len\":1,\"radio_feed\":[{\"id\":3,\"ts\":9.5,\"channel\":\"shared\"},{\"id\":2,\"ts\":7.25,\"channel\":\"dispatch\"}]}");
    ck("server answer", p.ok && p.playing && p.shared && p.tts && p.queue == 1 && p.feedTs == 7.25);
    ck("broken answer", !AudioWatch::parse("<html>").ok);
    return bad == 0;
}

// text test: all caps becomes a sentence, short forms and names stay
static bool textTest() {
    int bad = 0;
    auto ck = [&](const std::string& got, const char* want) { if (got != want) { ++bad; g_log.line("yazi ERROR: '%s' beklenen '%s'", got.c_str(), want); } };
    ck(tidyTitle("KIRMIZI I\u015eIK \u0130HLAL\u0130"), "K\u0131rm\u0131z\u0131 \u0131\u015f\u0131k ihlali");
    ck(tidyTitle("DURAK \u00d6N BR\u0130F\u0130NG\u0130"), "Durak \u00f6n brifingi");
    ck(tidyTitle("HAT 10A YI\u011eILMA"), "Hat 10A y\u0131\u011f\u0131lma");
    ck(tidyTitle("LEITSTELLE"), "Leitstelle");
    ck(tidyTitle("IBIS G\u0130R\u0130\u015e\u0130"), "IBIS giri\u015fi");
    ck(tidyTitle("Tempo ko\u00e7u"), "Tempo ko\u00e7u");
    ck(tidyMessage("ilk durakta 5.2 bar"), "\u0130lk durakta 5,2 bar");
    ck(tidyMessage("Fren hava bas\u0131nc\u0131 5.2 bar \u00b7 S\u00fcr\u00fcm 1.2.3 bar"), "Fren hava bas\u0131nc\u0131 5,2 bar \u00b7 S\u00fcr\u00fcm 1.2.3 bar");
    ck(tidyMessage("H\u0131z 49 km/h (Limit 30 km/h)"), "H\u0131z 49 km/h (Limit 30 km/h)");
    ck(tidyPlace("HAUPTBAHNHOF ZOB", false), "Hauptbahnhof ZOB");
    ck(tidyPlace("KADIK\u00d6Y \u0130SKELE", true), "Kad\u0131k\u00f6y \u0130skele");
    ck(tidyPlace("S+U Rathaus Spandau", false), "S+U Rathaus Spandau");
    ck(tidyPlace("BETRIEBSHOF INVG", false), "Betriebshof INVG");
    setLang("en");
    ck(tidyTitle("RED LIGHT VIOLATION"), "Red light violation");
    ck(tidyMessage("impact 5.2 kJ"), "Impact 5.2 kJ");
    setLang("de");
    ck(tidyMessage("innen 5.2 bar"), "Innen 5,2 bar");
    setLang("tr");
    return bad == 0;
}

// overlap test: assist lights and radio band must not share pixels
static bool layerTest(Renderer& ren, int w, int h, CockpitFrame f) {
    HudView v;
    v.alpha = 1;
    f.spd = 0; f.lit = {}; f.radio = {}; f.pulse = 1; f.brief = false; f.alert.ww = 0;
    f.radio.cur.level = "CRIT"; f.radio.cur.title = "ARA\u00c7 HASAR TELS\u0130Z\u0130"; f.radio.cur.msg = "\u0130leride trafik s\u0131k\u0131\u015f\u0131k \u00b7 ~1320 m \u00f6nde ort. 12 km/h (17 ara\u00e7) g\u011fj";
    auto settle = [&](bool open) { f.radio.open = open; for (int i = 0; i < 400; ++i) { f.now += 1 / 60.f; ren.step(f); } };
    std::vector<uint32_t> none, adas, band;
    CockpitFrame on = f;
    on.lit.risk[0] = on.lit.risk[1] = on.lit.lane[0] = on.lit.lane[1] = on.lit.brake = on.lit.asr = 1; on.warn = 3; on.ttc = 1.2f;
    settle(false);
    on.now = f.now;
    if (FAILED(ren.snapshot(f, v, none)) || FAILED(ren.snapshot(on, v, adas))) return false;
    settle(true);
    if (FAILED(ren.snapshot(f, v, band))) return false;
    int both = 0, nBand = 0, nAdas = 0, top = h;
    auto diff = [](uint32_t a, uint32_t b) { int m = 0; for (int s = 0; s < 24; s += 8) m = std::max(m, std::abs((int)(a >> s & 255) - (int)(b >> s & 255))); return m; };
    for (size_t i = 0; i < none.size(); ++i) {
        const bool a = diff(adas[i], none[i]) > 40, b = diff(band[i], none[i]) > 40;
        both += a && b; nBand += b; nAdas += a;
        if (b) top = std::min(top, (int)(i / w));
    }
    g_log.line("layer test %dx%d: ADAS %d, radio %d, shared %d pixels, top gap %d", w, h, nAdas, nBand, both, top);
    return !both && nBand > 500 && nAdas > 2000 && top > 4;
}

// map test: small fake map (spline -> left turn -> mirrored spline) and position tracking
static bool mapTest() {
    using namespace omsi;
    int bad = 0;
    auto ck = [&](const char* n, bool ok) { if (!ok) { ++bad; g_log.line("map ERROR: %s", n); } };
    ck("tile size", tileSize(false, 0) == 300 && std::fabs(tileSize(true, 10197) - 403.00705) < 1e-4 && std::fabs(tileSize(true, 11279) - 371.934) < 1e-3);
    Text tx; double v = 0;
    tx.parse(std::string("\xFF\xFE[\0p\0]\0\r\0\n\0001\0,\0005\0", 18));
    ck("UTF-16 and decimal comma", tx.is(0, "[p]") && tx.num(1, v) && v == 1.5);
    auto m = std::make_shared<MapData>();
    m->size = 300;
    m->tiles = {{100, 200, 0, 4}};
    m->paths = {{1.5f, 0, 0, 0, 0, 3, 0, 0, 0, 0}, {-1.5f, 0, 0, 0, 0, 3, 0, 1, 0, 0},                      // 0-1 spline: there and back
                {1.5f, -10, 0, -11.5f, 18.0642f, 3, 0, 0, 2, 0}, {1.5f, -10, 0, 0, 20, 3, 0, 0, 1, 0}};     // 2-3 junction: 90 deg left, straight
    m->assets = {{0, 2, -3, 3, 4, 1, 1, {}}, {2, 2, 0, 0, 30, 0, 1, {}}};
    // west arm is laid from west to east and mirrored: a bus turning left drives it backwards
    m->elems = {{1, 0, 100, 0, 0, 90, 0, 0}, {2, 1, 100, 100, 0, 0, 0, 0}, {3, 0, 100, 110, 0, 90, 0, 0}, {4, 0, 0, 100, 90, 90, 0, 1}};
    m->index();
    MapData::Lane a, b, c;
    const bool got = m->lane(0, m->elems[0], 0, a) && m->lane(0, m->elems[1], 0, b) && m->lane(0, m->elems[3], 0, c);
    auto d = [](Pt p, Pt q) { return std::hypot(p.x - q.x, p.y - q.y); };
    ck("spline -> junction joins", got && d(a.p.back(), b.p.front()) < 0.01);
    ck("mirrored spline: shift and heading", got && c.dir == 1 && d(b.p.back(), c.p.front()) < 0.02);
    ck("origin as double", got && std::fabs(a.p[0].x - 30101.5) < 1e-6);
    auto r = std::make_shared<Route>();
    for (auto* l : {&a, &b, &c}) for (auto& p : l->p) { const double s = r->p.empty() ? 0 : r->p.back().s + std::hypot(p.x - r->p.back().x, p.y - r->p.back().y); if (r->p.empty() || s > r->p.back().s + 0.01) r->p.push_back({p.x, p.y, s, false}); }
    r->turns = {{90, 108, -90, Turn::Turn}};
    NavWorld w; w.map = m; w.route = r;
    Navigator n;
    n.step(w, true, 30101.0, 60040, 2, -1, 0.1);
    ck("follow: position and distance to the turn", n.state().onRoute && std::fabs(n.state().s - 40) < 0.5 && std::fabs(n.state().toTurn - 50) < 0.5 && n.state().angle < 0);
    ck("line starts at the bus", !n.state().lead.empty() && d(n.state().lead.front(), {30101.0, 60040}) < 0.05 && n.state().leadTo > n.state().s);
    for (int i = 0; i < 30; ++i) n.step(w, true, 30101.0, 60040, 182, -1, 0.1);
    ck("wrong direction: asks for a new way", !n.state().onRoute && n.want().seq == 1 && std::fabs(n.want().x - 30101) < 0.01);
    w.detourSeq = 1; n.step(w, true, 30101.0, 60040, 182, -1, 0.1);
    ck("no way: direction line", n.state().guess && !std::isnan(n.state().back) && !n.state().lead.empty());

    // road graph: route turns left, bus went straight, it has to turn around ahead and come back
    auto m2 = std::make_shared<MapData>(*m);
    m2->elems.push_back({5, 0, 100, 120, 0, 0, 0, 0});         // 100 m of road straight after the junction
    m2->tiles[0].count = 5;
    auto r2 = buildRoute(*m2, {});
    r2 = rejoin(*m2, *r2, {{0, 1, 0}, {0, 2, 0}, {0, 4, 0}}, 0);
    ck("route from the entries", r2 && std::fabs(r2->length() - 198) < 2 && r2->breaks == 0 && r2->turns.size() == 1);
    const RoadGraph g(m2);
    const auto dt = r2 ? g.detour(*r2, 30101.5, 60170, 0, -1) : nullptr;
    ck("detour: network and way back", g.size() >= 8 && (!dt || dt->base == r2.get()));
    const auto on = r2 ? g.detour(*r2, 30101.5, 60050, 0, -1) : nullptr;
    ck("bus on the route: way is the route", on && on->joinAt < 1 && std::fabs(on->startS - 50) < 1);
    const RoadTile t = buildRoads(*m, 0);
    ck("road outline", t.lines.size() >= 4 && t.pts.size() < 200);
    return bad == 0;
}

// scene test: order, no jumps, interruptions
static bool sceneTest() {
    int bad = 0;
    auto ck = [&](const char* n, bool ok) { if (!ok) { ++bad; g_log.line("sahne ERROR: %s", n); } };
    struct Run {
        Choreo c; CockpitFrame f; float jump = 0;
        void go(float sec) {
            f.ibis = f.stage == Stage::Off ? 0.f : 1.f;
            for (float t = 0; t < sec; t += 1 / 60.f) {
                const Scene a = c.scene();
                f.now += 1 / 60.f; c.step(f);
                const Scene& b = c.scene();
                jump = std::max({jump, std::fabs(b.line - a.line), std::fabs(b.notch - a.notch)});
                for (int i = 0; i < Scene::kGroups; ++i) jump = std::max(jump, std::fabs(b.wing[i] - a.wing[i]));
                for (int i = 0; i < Scene::kFields; ++i) jump = std::max(jump, std::fabs(b.field[i] - a.field[i]));
            }
        }
    };
    {
        Run r; const Scene& s = r.c.scene();
        r.f.maxRpm = 2400; r.f.rpm = 600;
        r.go(1); ck("closed: hidden", !r.c.visible() && !r.c.busy());
        r.f.stage = Stage::Ibis; r.go(3); ck("welcome first", s.helloT > 2.5f && s.hello == 1 && s.field[0] < 0.01f && s.line > 0.9f);
        r.go(2.6f); ck("briefing in order", s.field[0] > s.field[3] && s.field[3] > s.field[7] && s.field[0] > 0.2f);
        r.go(4); ck("briefing in place, calm", s.field[Scene::kFields - 1] > 0.99f && s.hello < 0.01f && !r.c.busy());
        r.f.stage = Stage::Drive; r.go(1.6f); ck("notch first", s.notch > 0.1f && s.wing[0] < 0.05f);
        r.go(1.6f); ck("wings from the inside out", s.wing[0] > s.wing[2] && s.wing[2] > s.wing[3]);
        float top = 0; for (int i = 0; i < 90; ++i) { r.go(0.05f); top = std::max(top, s.rpmBar); }
        ck("rpm greeting and idle", top > 0.97f && std::fabs(s.rpmBar - 0.25f) < 0.01f);
        r.go(2); ck("driving is calm", !r.c.busy() && s.wing[3] == 1 && s.notch == 1);
        r.f.brief = true; r.go(4); ck("briefing while driving: notch stays", s.split && s.notch > 0.99f && s.field[0] > 0.95f && s.wing[0] < 0.05f);
        r.f.brief = false; r.go(5); ck("back from the briefing", s.wing[3] > 0.97f && s.field[0] < 0.01f);
        r.f.stage = Stage::Ibis; r.go(6); ck("stop: briefing, no welcome", s.field[0] > 0.97f && s.helloT < 0 && !s.split && s.notch < 0.02f);
        r.f.stage = Stage::Off; r.go(5); ck("ignition off", !r.c.visible());
        r.f.stage = Stage::Ibis; r.go(1.6f); r.f.stage = Stage::Drive; r.go(9); ck("welcome interrupted: cockpit opens", s.wing[3] > 0.99f && s.helloT < 0);
        r.f.stage = Stage::Off; r.go(0.4f); r.f.stage = Stage::Drive; r.go(6); ck("fast off/on", s.wing[3] > 0.99f && s.notch > 0.99f);
        ck("no jump", r.jump < 0.06f);
    }
    { Run r; r.f.stage = Stage::Drive; r.f.spd = 40; r.go(0.05f); ck("opened while driving: ready", r.c.scene().wing[3] == 1 && r.c.scene().notch == 1); }
    return bad == 0;
}

// program start: arguments, tests, window, main loop
int WINAPI wWinMain(HINSTANCE inst, HINSTANCE, PWSTR, int) {
    std::wstring dir, gameExe = L"openomsi.exe", verFile, repFile, profOut, updUrl;
    int port = 19870, audioPort = 8090;
    double seconds = 0, speed = 1;
    bool selftest = false, loop = false, demo = false, diag = false;
    std::string style = kStyles[0], lang = "en";
    ShotArgs shot;
    MapArgs ma;
    OverlayWindow win;
    int argc = 0, pos = 0;
    LPWSTR* argv = CommandLineToArgvW(GetCommandLineW(), &argc);
    for (int i = 1; i < argc; ++i) {
        std::wstring a = argv[i];
        if (a == L"--selftest") selftest = true;
        else if (a == L"--game-exe" && i + 1 < argc) gameExe = argv[++i];
        else if (a == L"--seconds" && i + 1 < argc) seconds = _wtof(argv[++i]);
        else if (a == L"--verify" && i + 1 < argc) verFile = argv[++i];
        else if (a == L"--replay" && i + 1 < argc) repFile = argv[++i];
        else if (a == L"--speed" && i + 1 < argc) speed = std::clamp(_wtof(argv[++i]), 0.1, 100.0);
        else if (a == L"--audio-port" && i + 1 < argc) audioPort = _wtoi(argv[++i]);
        else if (a == L"--lang" && i + 1 < argc) lang = toUtf8(argv[++i]);
        else if (a == L"--loop") loop = true;
        else if (a == L"--demo") demo = true;
        else if (a == L"--diag") diag = true;
        else if (a == L"--offscreen") win.offscreen = true;
        else if (a == L"--style" && i + 1 < argc) style = toUtf8(argv[++i]);
        else if (a == L"--shot" && i + 1 < argc) shot.dir = argv[++i];
        else if (a == L"--at" && i + 1 < argc) shot.at = argv[++i];
        else if (a == L"--size" && i + 1 < argc) { int w = 0, h = 0; if (swscanf(argv[++i], L"%dx%d", &w, &h) == 2 && w >= 320 && w <= 7680 && h >= 60 && h <= 4320) { shot.w = w; shot.h = h; } }
        else if (a == L"--map" && i + 1 < argc) ma.map = toUtf8(argv[++i]);
        else if (a == L"--ride" && i + 1 < argc) ma.ride = toUtf8(argv[++i]);
        else if (a == L"--trip" && i + 1 < argc) ma.trip = toUtf8(argv[++i]);
        else if (a == L"--from" && i + 1 < argc) ma.from = _wtof(argv[++i]);
        else if (a == L"--wrong" && i + 1 < argc) ma.wrong = _wtof(argv[++i]);
        else if (a == L"--date" && i + 1 < argc) ma.date = _wtoi(argv[++i]);
        else if (a == L"--profiles" && i + 1 < argc) profOut = argv[++i];
        else if (a == L"--update-check" && i + 1 < argc) updUrl = argv[++i];   // only asks this address, for tests
        else if (a == L"--glass") shot.glass = true;
        else if (a == L"--alert" && i + 1 < argc) shot.alert = std::clamp(_wtoi(argv[++i]), 0, 2);   // 1 arc, 2 pill, use --size 650x145
        else if (a == L"--navi" && i + 1 < argc) {                       // style,pos,size,day,night,sun,hide: the navigation, with --shot the size is the whole screen
            double q[7] = {1, 4, 1, 0, 6, 30, 0};
            swscanf(argv[++i], L"%lf,%lf,%lf,%lf,%lf,%lf,%lf", q, q + 1, q + 2, q + 3, q + 4, q + 5, q + 6);
            shot.navi = true;
            shot.nav = {true, std::clamp((int)q[0], 0, 1), std::clamp((int)q[1], 0, 5), (int)q[3], (int)q[4], (int)q[6], std::clamp(q[2], 0.5, 1.5), q[5], 0};
        }
        else if (a == L"--sign" && i + 1 < argc) { shot.sign = true; shot.dark = (float)_wtof(argv[++i]); }      // 0 day .. 1 night: the big sign, its packets come from --replay, use --size 1200x424
        else if (a == L"--swap" && i + 1 < argc) shot.swap = _wtof(argv[++i]);
        else if (a == L"--look" && i + 1 < argc) shot.look = _wtoi(argv[++i]);
        else if (pos == 0) { dir = a; ++pos; }
        else if (pos == 1) { port = _wtoi(a.c_str()); ++pos; }
    }
    LocalFree(argv);
    while (!dir.empty() && (dir.back() == L'\\' || dir.back() == L'/')) dir.pop_back();
    if (port < 1024 || port > 65535) return 2;
    setLang(selftest ? "tr" : lang);
    if (!verFile.empty()) return verifyFile(verFile, dir.empty() ? L"." : dir);
    if (!updUrl.empty()) return checkUpdate(dir.empty() ? L"." : dir, updUrl) ? 0 : 1;
    g_log.open(dir);
    if (!profOut.empty()) return ProfileService::buildAll(profOut, omsi::Roots::find(dir));
    SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);

    // map engine, its thread sleeps until data comes
    omsi::MapService maps;
    if (!selftest) maps.start(dir);
    if (!ma.ride.empty()) {
        ma.map = ma.ride;
        maps.world(ma.map, ma.date, 0);
        maps.trip({ma.trip, "", false, {}});
        maps.settle(30000);
        if (!maps.get().route) { g_log.line("drive: map or trip not found"); return 7; }
    }
    shot.map = ma;

    Renderer ren(style);
    if (!shot.dir.empty()) {
        if (!win.create(inst) || FAILED(ren.init(win.hwnd(), shot.w, shot.h))) return 1;
        shot.replay = repFile;
        const int rc = shots(ren, shot, maps);
        ren.release();
        win.destroy();
        return rc;
    }
    if (selftest) {                                  // window is never shown, no network
        double d = 0;
        bool ok = modelTest();
        ok = sceneTest() && ok;
        ok = radioTest() && ok;
        ok = mapTest() && ok;
        ok = textTest() && ok;
        ok = win.create(inst) && ok;
        if (ok) { win.place(nullptr); ok = SUCCEEDED(ren.init(win.hwnd(), win.width(), win.height())); }
        Telemetry tel; LinkState ls; AudioState as; Demo de; CockpitModel mo;
        HudView v;
        v.alpha = 1;
        int n = 0;
        for (double t = 0; ok && t < Demo::kLength + 20; t += 1 / 30.0, ++n) {   // whole scene, 1 draw per second
            const unsigned long long ms = 1000 + (unsigned long long)(t * 1000);
            de.step(t, ms, tel, ls, as);
            mo.step(tel, {1 / 30.0, ms, false, ls.glass, n / 900 % 3, &as, nullptr});
            ren.step(mo.frame());
            if (n % 30 == 0) ok = SUCCEEDED(ren.draw(mo.frame(), v, d));
            if (ok && n == (int)(32 * 30)) ok = layerTest(ren, win.width(), win.height(), mo.frame());
        }
        if (ok) ok = SUCCEEDED(ren.resize(win.width(), win.height() / 2)) && SUCCEEDED(ren.draw(mo.frame(), v, d));
        for (int i = 0; ok && i < 6; ++i) {
            SignView s;
            for (int q = 0; q < 40; ++q) s.step({true, i == 5, i == 4, i % 3 + 1, i % 3 - 1, i * 20.0, NAN, "Obstacle", "45 m", "Follow the green lines", 0}, true, tel.navi, i / 5.f, 1 / 30.f);
            ren.setSign(&s);
            ok = SUCCEEDED(ren.draw(mo.frame(), v, d));
            ren.setSign(nullptr);
        }
        g_log.line("selftest %s, GPU %s", ok ? "OK" : "FAILED", toUtf8(ren.gpu()).c_str());
        ren.release();
        win.destroy();
        return ok ? 0 : 1;
    }

    // single instance. give the old process a moment to close when the plugin is reloaded
    const bool replay = !repFile.empty();            // no network, so it never clashes with a running cockpit
    HANDLE mtx = CreateMutexW(nullptr, FALSE, (L"Local\\AegisCockpit_" + (demo || !ma.ride.empty() ? L"demo" : replay ? L"oynatma" : std::to_wstring(port))).c_str());
    DWORD mw = mtx ? WaitForSingleObject(mtx, 3000) : WAIT_FAILED;
    if (mw != WAIT_OBJECT_0 && mw != WAIT_ABANDONED) { g_log.line("another copy is running, leaving"); return 3; }

    Shared sh;
    Net net;
    AudioWatch audio;
    std::unique_ptr<Ride> ride;
    if (!ma.ride.empty()) { ride = std::make_unique<Ride>(maps.get(), ma.from, ma.wrong); demo = true; }
    if (demo) sh.link.lastHbMs = GetTickCount64();
    else if (replay) net.replay(repFile, speed, loop, &sh);
    else if (!net.start((unsigned short)port, &sh, dir)) return 4;
    if (!win.create(inst)) { g_log.line("no window, error %lu", GetLastError()); return 5; }
    ProfileService prof;                             // only in the game
    AdasBrain brain;
    if (!demo && !replay && !dir.empty()) { startUpdateCheck(dir); prof.start(dir); writeOtherKeys(dir); brain.start(dir, &maps, &sh); }
    const bool audioOn = !demo && !replay && audioPort > 0;
    if (audioOn) audio.start((unsigned short)audioPort, dir.empty() ? L"" : dir + L"\\..\\aegis_dispatch.data\\server.json", &sh);
    FocusTracker focus(gameExe);
    focus.update();
    win.place(focus.game());
    if (FAILED(ren.init(win.hwnd(), win.width(), win.height()))) return 6;

    HANDLE parent = openGameParent(gameExe);
    HANDLE timer = CreateWaitableTimerExW(nullptr, nullptr, CREATE_WAITABLE_TIMER_HIGH_RESOLUTION, TIMER_ALL_ACCESS);
    if (!timer) timer = CreateWaitableTimerW(nullptr, FALSE, nullptr);
    LONG ex = (LONG)GetWindowLongPtrW(win.hwnd(), GWL_EXSTYLE);
    g_log.line("started: pid %lu, port %d, GPU %s, band %dx%d, scale %.2f, exstyle 0x%08lx, parent is the game: %s",
               GetCurrentProcessId(), net.port(), toUtf8(ren.gpu()).c_str(), win.width(), win.height(), win.scale(),
               (unsigned long)ex, parent ? "yes" : "no");

    NaviBox navBox{};
    float navSize = 1;
    HudView v;
    v.gpu = ren.gpu();
    v.diag = diag;
    CockpitModel model;
    Demo scene;
    Telemetry tel;
    double calmAt = 0, sum60 = 0, sumGpu = 0;
    bool slowGame = false, keyGlass = false, keyLook = false, keyShow = false, flipGlass = false, flipShow = false;
    AudioState as;
    int lookAdd = 0, styleAdd = 0;
    const int style0 = ren.style() == std::string(kStyles[1]);
    bool keyStyle = false;
    const double t0 = nowMs();
    double next = t0, prevFrame = 0, lastIter = t0;
    double focusLostAt = -1e9, staleSince = 0, tState = 0, tPlace = 0, tStat = t0, tHz = t0, tSum = t0, retryAt = 0;
    unsigned hzBase = 0, focusChanges = 0, lastLost = 0;
    bool wasFocus = false, wasPaused = false, wasStale = false, wasShow = true, visible = false, devLost = false;
    std::string veh;
    unsigned rateBase[SRC_COUNT] = {};
    v.replay = replay || demo;
    std::vector<double> ivals;                       // frame times of the last 0.5 s
    double sumFrames = 0, sumMs = 0, sumMax = 0, sumDraw = 0, maxHold = 0, maxHoldAt = 0;
    const char* why = "unknown";
    // the big sign of aegis_road.lua, a window of its own that is only made when it is needed
    struct { OverlayWindow win; std::unique_ptr<Renderer> ren; SignView s; HudView v; double at = 0, place = 0, retry = 0; bool shown = false, dead = false; } big;
    big.v.alpha = 1;
    big.win.offscreen = win.offscreen;
    MSG msg;
    double tk[5] = {};                               // when each part of the last round was done
    g_log.background(true);

    for (;;) {
        // -- events --
        while (PeekMessageW(&msg, nullptr, 0, 0, PM_REMOVE)) DispatchMessageW(&msg);
        double t = nowMs();
        if (visible && !v.paused && t - lastIter > 400 && tk[4] > lastIter)
            g_log.line("stopped for %.0f ms: data %.0f, model %.0f, draw %.0f, present %.0f, rest %.0f, wait %.0f", t - lastIter,
                       tk[0] - lastIter, tk[1] - tk[0], tk[2] - tk[1], tk[3] - tk[2], tk[4] - tk[3], t - tk[4]);
        double dt = std::min(t - lastIter, 250.0);
        lastIter = t;
        LinkState L;
        unsigned cnt[SRC_COUNT];
        {
            std::lock_guard<std::mutex> lk(sh.mx);
            if (ride) ride->step((t - t0) / 1000, GetTickCount64(), sh.tel, sh.link, sh.audio);
            else if (demo) scene.step((t - t0) / 1000, GetTickCount64(), sh.tel, sh.link, sh.audio);
            as = sh.audio;
            L = sh.link;
            tel = sh.tel;
            v.lost = 0;
            for (int i = 0; i < SRC_COUNT; ++i) { cnt[i] = sh.tel.link[i].count; v.lost += i == SRC_CTL ? 0 : sh.tel.link[i].lost; }
            v.bad = sh.tel.bad; v.checks = sh.ver.checks; v.diffs = sh.ver.diffs;
        }
        tk[0] = nowMs();
        if (v.replay) {                              // no game: read the hotkeys here
            const bool ctl = GetAsyncKeyState(VK_CONTROL) & 0x8000, sft = GetAsyncKeyState(VK_SHIFT) & 0x8000;
            bool k10 = GetAsyncKeyState(VK_F10) & 0x8000;
            if (GetAsyncKeyState(VK_ESCAPE) & 0x8000) { why = "Esc"; break; }
            const bool alt = GetAsyncKeyState(VK_MENU) & 0x8000;
            if (k10 && ctl && alt && !keyStyle) ++styleAdd;
            keyStyle = k10 && ctl && alt;
            if (alt) k10 = false;
            if (k10 && ctl && !sft && !keyGlass) flipGlass = !flipGlass;
            if (k10 && sft && !ctl && !keyLook) lookAdd = (lookAdd + 1) % 3;
            if (k10 && !ctl && !sft && !keyShow) flipShow = !flipShow;
            keyGlass = k10 && ctl; keyLook = k10 && sft; keyShow = k10 && !ctl && !sft;
            L.userShow ^= flipShow;
            L.glass ^= flipGlass;
            L.look = (L.look + lookAdd) % 3;
            L.style = (style0 + styleAdd) % kStyleCount;       // style chosen by --style instead of the recorded one
        }
        if (L.style >= 0) ren.setStyle(kStyles[L.style % kStyleCount]);
        v.recMb = L.recBytes ? L.recBytes / 1048576.0 : -1;
        if (replay && net.replayDone()) { why = "replay done"; break; }
        if (L.shutdown) { why = "shutdown command"; break; }
        if (parent && WaitForSingleObject(parent, 0) == WAIT_OBJECT_0) { why = "game closed"; break; }
        if (seconds > 0 && t - t0 > seconds * 1000) { why = "time is up"; break; }

        bool f = focus.update() || v.replay;           // replay does not look for the game window
        if (f != wasFocus) {
            ++focusChanges;
            if (!f) focusLostAt = t;
            g_log.line("focus: %s", f ? "front" : "back");
            wasFocus = f;
            tPlace = 0;
        }
        v.focused = f;
        v.everHb = L.everHb;
        v.paused = L.paused;
        v.hbAgeMs = L.everHb ? (double)(GetTickCount64() - L.lastHbMs) : 0;
        v.hbStale = L.everHb && !L.paused && v.hbAgeMs > 2000;
        v.hbLost = L.hbLost;
        v.gameFps = L.gameFps;
        if (!parent && !seconds && !v.replay && !L.paused && (L.everHb ? v.hbAgeMs : t - t0) > 60000) { why = "no heartbeat for 60 s"; break; }

        if (v.paused != wasPaused) { g_log.line("pause: %s", v.paused ? "yes" : "no"); wasPaused = v.paused; }
        if (v.hbStale != wasStale) {
            g_log.line("heartbeat: %s", v.hbStale ? "LOST (2 s)" : "is back");
            wasStale = v.hbStale;
            staleSince = t;
        }
        if (v.hbLost != lastLost) { g_log.line("heartbeats lost: %u", v.hbLost); lastLost = v.hbLost; }
        if (L.userShow != wasShow) { g_log.line("user: %s", L.userShow ? "show" : "hide"); wasShow = L.userShow; }
        if (L.vehicle != veh) { veh = L.vehicle; g_log.line("bus: %s", veh.c_str()); }

        // -- visibility --
        prof.want(tel.world.bus);
        const bool haveMap = ride || !demo;          // --demo plays in a made up place
        if (haveMap) feedMap(maps, tel, ma);
        const omsi::NavWorld nav = haveMap ? maps.get() : omsi::NavWorld();
        model.step(tel, {dt / 1000, GetTickCount64(), L.paused, L.glass, L.look, replay ? nullptr : &as, &nav});
        if (haveMap) maps.reroute(model.reroute());
        if (audioOn) audio.want(model.radio().wantAudio());
        const CockpitFrame& fr = model.frame();
        if (!fr.stale) ren.step(fr);
        // the navigation takes the place of the cockpit. when it is switched off it goes out of the picture first
        if (shot.navi) tel.navi = shot.nav;
        const bool navOn = tel.navi.on && L.userShow && (shot.navi || L.paused || GetTickCount64() - tel.navi.ms < 6000);
        if (!fr.stale) ren.navi.step(fr, tel.navi, navOn && win.navi);
        const bool navGoal = navOn || (win.navi && ren.navi.visible() && visible);
        const NaviBox nb = ren.navi.box();
        if (win.navi && (nb.x != navBox.x || nb.y != navBox.y || nb.w != navBox.w || ren.navi.size() != navSize)) { tPlace = 0; navSize = ren.navi.size(); }
        navBox = nb;
        // fades out when the game is in the background or data stops. the process stays and comes back where it was
        // cockpit switched off: when it is gone the window goes up for the warnings, and back down when it is on again
        const int  alert = L.userShow ? 0 : L.alert;
        const bool up = alert > 0 && !navGoal;
        win.topY = L.alertY >= 0 && L.alertY <= 0.6 ? (float)L.alertY : kAlertY;
        if (up == win.top && navGoal == !!win.navi) { if (up) ren.setAlert(alert); }
        else if (v.alpha <= 0 || ((win.top || win.navi) && !visible)) {
            v.alpha = 0;
            if (visible) { visible = false; win.show(false); }
            win.top = up;
            win.navi = navGoal ? &ren.navi : nullptr;
            ren.setNavi(navGoal);
            ren.setAlert(up ? alert : 0);
            tPlace = 0;
            g_log.line("window: %s", navGoal ? "navigation" : up ? "up, warnings only" : "down, cockpit");
        }
        bool want = navGoal == !!win.navi && (win.navi || ((L.userShow != win.top) && (L.userShow || up))) && (f || t - focusLostAt < 300) && !(v.hbStale && t - staleSince > 1000) && !fr.stale;
        if (focus.game() && (!IsWindow(focus.game()) || IsIconic(focus.game()))) want = false;
        float goal = !want ? 0.f : v.paused ? 0.55f : 1.f;
        v.alpha += (goal - v.alpha) * (float)(1 - std::exp(-dt / 110.0));
        if (std::fabs(goal - v.alpha) < 0.01f || (win.top && goal > 0)) v.alpha = goal;       // the warning has its own soft start
        bool show = v.alpha > 0.f && (win.navi ? ren.navi.visible() : win.top ? alertLevel(fr) > 0.01f : ren.visible());
        if (t - tPlace > 500) {
            tPlace = t;
            if (win.place(focus.game()) && !devLost && FAILED(ren.resize(win.width(), win.height()))) devLost = true;
            if (show && f) win.raise();
        }
        if (show != visible) {
            visible = show;
            prevFrame = 0;
            win.show(show);
            if (win.top) {
                const bool ahead = fr.lit.fcw + fr.lit.brake > 0.02f;      // else the numbers are from the last warning
                if (show && ahead) g_log.line("warning shows: front %d kind %d %.1f s, %.0f deg, blind %d %d, %s", fr.warn, fr.warnKind, fr.ttc, fr.warnDir, tel.adas.bl, tel.adas.br, alert == 1 ? "arc" : "pill");
                else if (show) g_log.line("warning shows: blind %d %d, lane %d, %s", tel.adas.bl, tel.adas.br, tel.adas.ldw, alert == 1 ? "arc" : "pill");
                else g_log.line("warning gone");
            }
        }

        // -- the big sign --
        const bool signOn = tel.sign.on && f && (L.paused || GetTickCount64() - tel.sign.ms < 1000) && !(focus.game() && IsIconic(focus.game()));
        const float hour = fr.slow.clock.size() >= 2 ? (float)std::atoi(fr.slow.clock.c_str()) : 12;
        big.s.step(tel.sign, signOn, tel.navi, std::isnan(tel.sign.sun) ? (hour < 6 || hour >= 20) : 1 - smooth(-4, 6, (float)tel.sign.sun), (float)(dt / 1000));
        if (big.s.visible() && t >= big.retry) {
            // top middle. the navigation is there: bottom middle, that is free then because it takes the place of the cockpit
            float y = 26;
            if (navOn && tel.navi.pos == 1) y = 864 - kSignH - 22;
            else if (L.alert > 0 && !L.userShow) y = std::max(y, win.topY * 864 + kAlertH - 14);     // under the small warnings
            bool ok = true;
            if (!big.win.hwnd()) ok = big.win.create(inst);
            if (ok && (t - big.place > 500 || y != big.win.signY)) {
                big.place = t;
                big.win.signY = y;
                const bool sized = big.win.place(focus.game());
                if (!big.ren || big.dead) {
                    if (!big.ren) big.ren = std::make_unique<Renderer>();
                    big.ren->setSign(&big.s);
                    ok = SUCCEEDED(big.ren->init(big.win.hwnd(), big.win.width(), big.win.height()));
                    big.dead = !ok;
                } else if (sized) ok = SUCCEEDED(big.ren->resize(big.win.width(), big.win.height()));
                if (ok && big.shown) big.win.raise();
            }
            if (ok && t - big.at > (slowGame ? 30 : 14)) { double d = 0; big.at = t; ok = SUCCEEDED(big.ren->draw(fr, big.v, d)); }
            if (!ok) { big.dead = true; big.retry = t + 2000; g_log.line("big sign: cannot draw"); }
            else if (!big.shown) { big.shown = true; big.win.show(true); g_log.line("big sign shows: %s, level %d, %dx%d, %.0f from the top", big.s.say().dist.c_str(), big.s.say().level, big.win.width(), big.win.height(), y); }
        } else if (big.shown) { big.shown = false; big.win.show(false); g_log.line("big sign gone"); }

        // -- drawing --
        if (devLost && t >= retryAt) {
            devLost = FAILED(ren.init(win.hwnd(), win.width(), win.height()));
            retryAt = t + 2000;
            if (!devLost) { v.gpu = ren.gpu(); g_log.line("GPU device renewed: %s", toUtf8(v.gpu).c_str()); }
        }
        tk[1] = tk[2] = tk[3] = nowMs();
        if (visible && !devLost) {
            double d = 0;
            HRESULT hr = ren.draw(fr, v, d);
            if (FAILED(hr)) {
                g_log.line("draw error 0x%08lx", (unsigned long)hr);
                devLost = true;
                retryAt = t + 500;
            } else {
                double n = nowMs();
                tk[2] = tk[1] + d;
                tk[3] = n;
                v.drawMs += (d - v.drawMs) * 0.1;
                if (ren.gpuMs() >= 0) v.gpuMs = v.gpuMs < 0 ? ren.gpuMs() : v.gpuMs + (ren.gpuMs() - v.gpuMs) * 0.1;
                if (prevFrame > 0 && !v.paused) {
                    double iv = n - prevFrame;
                    ivals.push_back(iv);
                    ++sumFrames; sumMs += iv; sumMax = std::max(sumMax, iv); sumDraw += d; sumGpu += std::max(0.0, ren.gpuMs()); sum60 += v.target == 60;
                    if (iv >= maxHold || n - maxHoldAt > 2000) { maxHold = iv; maxHoldAt = n; }
                }
                prevFrame = n;
            }
        }

        // -- measuring --
        if (v.paused) { ivals.clear(); tStat = t; prevFrame = 0; }   // last values stay on screen
        if (t - tStat >= 500) {
            double s = 0;
            for (double i : ivals) s += i;
            v.fps = s > 0 ? ivals.size() * 1000.0 / s : 0;
            v.frameMs = ivals.empty() ? 0 : s / ivals.size();
            v.frameMaxMs = maxHold;
            ivals.clear();
            tStat = t;
        }
        if (t - tHz >= 2000) { v.hbHz = (L.hbCount - hzBase) * 1000.0 / (t - tHz); hzBase = L.hbCount;
            for (int i = 0; i < SRC_COUNT; ++i) { v.rate[i] = (cnt[i] - rateBase[i]) * 1000.0 / (t - tHz); rateBase[i] = cnt[i]; }
            tHz = t;
        }
        // lua hides the old ui only while we say "ready"
        if (t - tState >= 500 && !v.replay) { writeState(dir, v, visible, focusChanges, true, v.everHb && !v.hbStale && !devLost, model.radio().silentId(), prof.state(), net.port(), &fr.nav); tState = t; }
        if (t - tSum >= 10000) {
            if (sumFrames > 30)
                g_log.line("last 10 s: overlay %.1f FPS, frame avg %.2f / max %.2f ms, draw CPU %.2f / GPU %.2f ms, share of 60 FPS %.0f%%, HB %.1f Hz, game %.0f FPS",
                           sumFrames * 1000 / sumMs, sumMs / sumFrames, sumMax, sumDraw / sumFrames, sumGpu / sumFrames, 100 * sum60 / sumFrames, v.hbHz, v.gameFps);
            if (cnt[SRC_MH] + cnt[SRC_ADAS] + cnt[SRC_IBIS] + cnt[SRC_DISP])
                g_log.line("data: mh %.0f, adas %.0f, ibis %.0f, disp %.0f packets/s, lost %u, bad %u | HUD checks %u, differences %u",
                           v.rate[SRC_MH], v.rate[SRC_ADAS], v.rate[SRC_IBIS], v.rate[SRC_DISP], v.lost, v.bad, v.checks, v.diffs);
            sumFrames = sumMs = sumMax = sumDraw = sumGpu = sum60 = 0;
            tSum = t;
        }

        // -- pace: 60 while something moves, 30 calm, 15 paused, 10 hidden --
        // stays at 30 if the game drops under 40 fps or drawing is heavy (back above 48)
        if (fr.lively || ren.busy() || std::fabs(goal - v.alpha) > 0.01f) calmAt = t + 700;
        if (v.gameFps > 0) slowGame = v.gameFps < (slowGame ? 48 : 40);
        v.target = t < calmAt && !slowGame && v.gpuMs < 11 ? 60 : 30;
        double step = !visible ? ((win.top || win.navi) && f ? 33.0 : 100.0) : v.paused ? 1000.0 / (ren.busy() || fr.radio.speaking ? 60 : 15) : 1000.0 / v.target;
        if (big.s.visible()) step = std::min(step, slowGame ? 1000.0 / 30 : 1000.0 / 60);
        next += step;
        double n = nowMs();
        if (next < n || next > n + step) next = std::max(n, std::min(next, n + step));
        tk[4] = n;
        LARGE_INTEGER due;
        due.QuadPart = -(LONGLONG)((next - n) * 10000.0) - 1;
        SetWaitableTimer(timer, &due, 0, nullptr, nullptr, FALSE);
        HANDLE hs[2] = {timer, parent};
        MsgWaitForMultipleObjectsEx(parent ? 2 : 1, hs, 1000, QS_ALLINPUT, MWMO_INPUTAVAILABLE);
    }

    g_log.line("closed: %s, focus changes %u, HB lost %u", why, focusChanges, v.hbLost);
    win.show(false);
    if (!v.replay) writeState(dir, v, false, focusChanges, false, false, -1, "", net.port());
    g_log.background(false);
    if (big.ren) big.ren->release();
    big.win.destroy();
    ren.release();
    win.destroy();
    audio.stop();
    net.stop();
    brain.stop();
    maps.stop();
    prof.stop();
    ReleaseMutex(mtx);
    return 0;
}
