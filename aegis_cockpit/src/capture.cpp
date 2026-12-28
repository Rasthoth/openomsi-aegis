#include "capture.h"
#include <cstdlib>

// start a new recording file
bool Capture::start(const std::wstring& dir) {
    if (f_) return true;
    SYSTEMTIME t;
    GetLocalTime(&t);
    wchar_t n[64];
    swprintf(n, 64, L"\\record_%04d%02d%02d_%02d%02d%02d.jsonl", t.wYear, t.wMonth, t.wDay, t.wHour, t.wMinute, t.wSecond);
    f_ = _wfopen((dir + n).c_str(), L"wb");
    if (!f_) { g_log.line("cannot open recording: %s", toUtf8(dir + n).c_str()); return false; }
    setvbuf(f_, nullptr, _IOFBF, 64 * 1024);
    bytes_ = 0; n_ = 0;
    t0_ = flushed_ = GetTickCount64();
    g_log.line("recording started: %s", toUtf8(n + 1).c_str());
    return true;
}

void Capture::stop() {
    if (!f_) return;
    fclose(f_);
    f_ = nullptr;
    g_log.line("recording done: %u packets, %.1f MB", n_, bytes_ / 1048576.0);
}

// write one packet with its time
void Capture::write(const std::string& m) {
    if (!f_ || m.find('\n') != std::string::npos) return;
    ULONGLONG t = GetTickCount64();
    int k = fprintf(f_, "%llu\t", (unsigned long long)(t - t0_));
    if (k < 0 || fwrite(m.data(), 1, m.size(), f_) != m.size() || fputc('\n', f_) == EOF) {
        g_log.line("cannot write the recording (disk full?)");
        stop();
        return;
    }
    bytes_ += (unsigned)k + m.size() + 1;
    ++n_;
    if (t - flushed_ > 1000) { fflush(f_); flushed_ = t; }     // so we keep everything up to the last second if the game crashes
    if (bytes_ > kMax) { g_log.line("recording size limit reached"); stop(); }
}

// read a recording back
long replayFile(const std::wstring& path, const std::function<bool(double, const std::string&)>& fn) {
    FILE* f = _wfopen(path.c_str(), L"rb");
    if (!f) return -1;
    std::string line;
    char buf[16384];
    long n = 0;
    bool go = true;
    while (go && fgets(buf, sizeof buf, f)) {
        line += buf;
        if (line.back() != '\n') continue;                    // line too long or cut off at the end
        line.pop_back();
        if (!line.empty() && line.back() == '\r') line.pop_back();
        size_t p = line.find('\t');
        if (p != std::string::npos && p > 0) { ++n; go = fn(std::strtod(line.c_str(), nullptr), line.substr(p + 1)); }
        line.clear();
    }
    fclose(f);
    return n;
}
