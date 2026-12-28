// raw udp recording and replay. line: <ms since start> TAB <packet>
#pragma once
#include "state.h"
#include <cstdio>
#include <functional>

class Capture {
public:
    ~Capture() { stop(); }
    bool start(const std::wstring& dir);
    void stop();
    void write(const std::string& msg);
    bool on() const { return f_ != nullptr; }
    unsigned long long bytes() const { return bytes_; }
private:
    static constexpr unsigned long long kMax = 128ull << 20;   // max file size (~50 min)
    FILE* f_ = nullptr;
    unsigned long long bytes_ = 0;
    ULONGLONG t0_ = 0, flushed_ = 0;
    unsigned n_ = 0;
};

// reads a recording and calls fn(ms, packet) for each, stops when fn returns false. returns packet count, -1 if it cant open
long replayFile(const std::wstring& path, const std::function<bool(double, const std::string&)>& fn);
