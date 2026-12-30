// shared state and helpers
#pragma once
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include "live_file.h"
#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>
#include <condition_variable>
#include <mutex>
#include <string>
#include <thread>
#include "radio_band.h"

// last state from lua (network thread writes, drawing reads)
struct LinkState {
    bool      everHb   = false;
    bool      paused   = false;
    bool      userShow = true;   // F10
    bool      glass    = false;  // Ctrl+F10: clear glass
    int       look     = 0;      // Shift+F10: 0 normal, 1 night, 2 compact
    int       style    = -1;     // Ctrl+Alt+F10: index in kStyles, -1 = not told yet
    int       alert    = 0;      // warning while the cockpit is off: 0 none, 1 arc, 2 pill
    double    alertY   = -1;     // its upper edge, part of the screen height, -1 = not told
    bool      shutdown = false;
    ULONGLONG lastHbMs = 0;
    bool      record   = false;  // Ctrl+Shift+F10
    unsigned long long recBytes = 0;
    unsigned  hbCount  = 0;
    unsigned  hbLost   = 0;      // gaps in seq
    double    gameFps  = 0;
    std::string vehicle;
    ULONGLONG langMs   = 0;      // when the language changed
};

// shared between the threads
struct Shared {
    std::mutex mx;
    LinkState  link;
    Telemetry  tel;
    Verify     ver;
    AudioState audio;
};

// snapshot for the drawing
struct HudView {
    double fps = 0, frameMs = 0, frameMaxMs = 0, drawMs = 0, gpuMs = -1;   // gpuMs -1: not measured
    int    target = 60;             // current target fps
    bool   diag = false;            // --diag: line with measurements
    bool   focused = false;
    bool   everHb = false, paused = false, hbStale = false;
    double hbAgeMs = 0, hbHz = 0;
    unsigned hbLost = 0;
    double gameFps = 0;
    double rate[SRC_COUNT] = {};    // packets/s
    unsigned lost = 0, bad = 0, checks = 0, diffs = 0;
    double recMb = -1;              // -1: not recording
    bool   replay = false;
    std::wstring gpu;
    float  alpha = 0;            // 0..1 visibility
};

std::wstring toWide(const std::string& s);
std::string  toUtf8(const std::wstring& s);

// simple log file
struct Log {
    std::wstring path;
    void open(const std::wstring& dir);
    void line(const char* fmt, ...) __attribute__((format(printf, 2, 3)));
    void background(bool on);                      // a thread writes the files, a slow disk must not stop the picture
    void state(const std::wstring& file, std::string text);
private:
    void put(const std::string& s);
    void run();
    std::mutex mx_, file_;
    std::condition_variable cv_;
    std::thread th_;
    std::string text_, state_;
    std::wstring stateFile_;
    LiveFile live_;
    bool bg_ = false;
};
extern Log g_log;
