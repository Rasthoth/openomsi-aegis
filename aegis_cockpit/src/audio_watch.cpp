#include "audio_watch.h"

// json answer of the server -> AudioState
AudioState AudioWatch::parse(const std::string& body) {
    AudioState a;
    a.known = true;
    Json j;
    if (!Json::parse(body, j) || j.type != Json::Obj || !j.has("playing")) return a;
    a.ok = true;
    a.playing = j.b("playing"); a.tts = j.b("tts_active"); a.queue = j.i("queue_len");
    const auto& feed = j.a("radio_feed");            // newest first, the entry is added right before the sound plays
    if (!feed.empty()) a.shared = feed[0].s("channel") == "shared";
    for (auto& e : feed) if (e.s("channel") != "shared") { a.feedTs = e.n("ts"); break; }
    return a;
}

// small http GET to the local server
bool AudioWatch::fetch(unsigned short port, std::string& body) {
    SOCKET s = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
    if (s == INVALID_SOCKET) return false;
    u_long nb = 1;
    ioctlsocket(s, FIONBIO, &nb);
    sockaddr_in a{};
    a.sin_family = AF_INET; a.sin_port = htons(port); a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    const ULONGLONG end = GetTickCount64() + 900;    // max time for the whole request
    auto ready = [&](bool wr) {
        const ULONGLONG n = GetTickCount64();
        if (n >= end) return false;
        fd_set fs, ex; FD_ZERO(&fs); FD_ZERO(&ex); FD_SET(s, &fs); FD_SET(s, &ex);
        const long ms = (long)(end - n); timeval tv{ms / 1000, ms % 1000 * 1000};
        return select(0, wr ? nullptr : &fs, wr ? &fs : nullptr, &ex, &tv) > 0 && FD_ISSET(s, &fs);
    };
    bool ok = false;
    std::string r;
    static const char q[] = "GET /api/audio/state HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n";
    if ((connect(s, (sockaddr*)&a, sizeof a) == 0 || WSAGetLastError() == WSAEWOULDBLOCK) && ready(true) && send(s, q, sizeof q - 1, 0) == (int)sizeof q - 1) {
        char b[8192];
        while (r.size() < 1u << 20 && ready(false)) {
            const int n = recv(s, b, sizeof b, 0);
            if (n <= 0) { ok = n == 0; break; }
            r.append(b, n);
        }
    }
    closesocket(s);
    const size_t h = r.find("\r\n\r\n");
    if (!ok || h == std::string::npos || r.compare(0, 5, "HTTP/") != 0 || r.find(" 200 ") > 12) return false;
    body = r.substr(h + 4);
    return true;
}

// port the server really uses
static unsigned short serverPort(const std::wstring& file) {
    std::string s;
    if (FILE* f = file.empty() ? nullptr : _wfopen(file.c_str(), L"rb")) { char b[2048]; s.assign(b, fread(b, 1, sizeof b, f)); fclose(f); }
    Json j;
    const int p = Json::parse(s, j) && j.type == Json::Obj ? j.i("http") : 0;
    return p > 0 && p < 65536 ? (unsigned short)p : 0;
}

void AudioWatch::start(unsigned short port, const std::wstring& serverFile, Shared* sh) {
    port_ = port; file_ = serverFile; sh_ = sh;
    th_ = std::thread([this] { run(); });
}
// start or stop asking
void AudioWatch::want(bool on) {
    std::lock_guard<std::mutex> lk(mx_);
    if (on == want_) return;
    want_ = on;
    if (on) { std::lock_guard<std::mutex> l2(sh_->mx); sh_->audio = {}; }   // dont apply an old answer to a new card
    cv_.notify_all();
}
void AudioWatch::stop() {
    { std::lock_guard<std::mutex> lk(mx_); quit_ = true; }
    cv_.notify_all();
    if (th_.joinable()) th_.join();
}
// worker thread
void AudioWatch::run() {
    bool was = false, first = true;
    for (;;) {
        {
            std::unique_lock<std::mutex> lk(mx_);
            cv_.wait(lk, [&] { return quit_ || want_; });
            if (quit_) return;
        }
        std::string b;
        AudioState a;
        a.known = true;
        if (!was) if (const unsigned short p = serverPort(file_)) port_ = p;
        if (fetch(port_, b)) a = parse(b);
        { std::lock_guard<std::mutex> lk(sh_->mx); sh_->audio = a; }
        if (first || a.ok != was) g_log.line("radio speech: %s", a.ok ? "server answers" : "no server, using the card time");
        first = false; was = a.ok;
        std::unique_lock<std::mutex> lk(mx_);
        cv_.wait_for(lk, std::chrono::milliseconds(a.ok ? 250 : 1000), [&] { return quit_; });
    }
}
