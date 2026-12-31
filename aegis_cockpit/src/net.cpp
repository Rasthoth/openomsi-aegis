#include "net.h"
#include "adas_brain.h"
#include "lang.h"
#include <algorithm>

// open the udp socket
bool Net::start(unsigned short port, Shared* sh, const std::wstring& dir) {
    sh_ = sh;
    dir_ = dir;
    WSADATA wd;
    if (WSAStartup(MAKEWORD(2, 2), &wd) != 0) return false;
    wsa_ = true;
    sock_ = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
    if (sock_ == INVALID_SOCKET) return false;
    int rb = 512 * 1024;                         // the game can send many packets in one frame
    setsockopt(sock_, SOL_SOCKET, SO_RCVBUF, (const char*)&rb, sizeof rb);
    BOOL excl = TRUE;
    setsockopt(sock_, SOL_SOCKET, SO_EXCLUSIVEADDRUSE, (const char*)&excl, sizeof excl);
    sockaddr_in a{};
    a.sin_family = AF_INET;
    a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    for (unsigned p = port; p <= port + 20u && p < 65536 && !port_; ++p) {
        a.sin_port = htons((u_short)p);
        if (bind(sock_, (sockaddr*)&a, sizeof a) == 0) port_ = (unsigned short)p;
        else g_log.line("UDP %u is taken, error %d", p, WSAGetLastError());
    }
    if (!port_) {
        closesocket(sock_);
        sock_ = INVALID_SOCKET;
        return false;
    }
    th_ = std::thread([this] { run(); });
    return true;
}

void Net::stop() {
    quit_ = true;
    if (sock_ != INVALID_SOCKET) { closesocket(sock_); sock_ = INVALID_SOCKET; }
    if (th_.joinable()) th_.join();
    if (wsa_) { WSACleanup(); wsa_ = false; }
}

// receive thread
void Net::run() {
    SOCKET s = sock_;
    char buf[9000];
    bool wasRec = false;
    for (;;) {
        int n = recv(s, buf, sizeof buf, 0);
        if (n == SOCKET_ERROR) {
            int e = WSAGetLastError();
            if (e == WSAEMSGSIZE || e == WSAECONNRESET) continue;
            return;                              // socket was closed
        }
        std::string m(buf, buf + n);
        handle(m, sh_);
        bool rec;
        { std::lock_guard<std::mutex> lk(sh_->mx); rec = sh_->link.record; }
        if (rec != wasRec) { wasRec = rec; if (rec) cap_.start(dir_); else cap_.stop(); }
        if (cap_.on()) cap_.write(m);
        std::lock_guard<std::mutex> lk(sh_->mx);
        sh_->link.recBytes = cap_.on() ? cap_.bytes() : 0;
    }
}

// play a recording as if it came from the network
void Net::replay(const std::wstring& file, double speed, bool loop, Shared* sh) {
    sh_ = sh;
    th_ = std::thread([this, file, speed, loop] {
        do {
            const ULONGLONG t0 = GetTickCount64();
            long n = replayFile(file, [&](double ms, const std::string& m) {
                while (!quit_) {
                    double left = ms / speed - (double)(GetTickCount64() - t0);
                    if (left <= 0) break;
                    Sleep((DWORD)std::min(left, 50.0) + (left < 1));
                }
                if (!quit_ && m.find("\"t\":\"shutdown\"") == std::string::npos) handle(m, sh_);
                return !quit_.load();
            });
            g_log.line("replay: %ld packets", n);
            if (n <= 0) break;
            // seq goes back on a new round, counters treat it like a reloaded plugin
        } while (loop && !quit_);
        done_ = true;
    });
}

// sort one packet into the shared state
void Net::handle(const std::string& m, Shared* sh) {
    Json j;
    const bool ok = Json::parse(m, j) && j.type == Json::Obj;
    if (ok && j.s("src") == "fs") { RoadSnap s; if (AdasBrain* const g = g_brain; g && RoadSnap::read(j, s)) g->tell(std::move(s)); return; }   // driver assist
    const ULONGLONG now = GetTickCount64();
    std::vector<std::string> news;
    {
        std::lock_guard<std::mutex> lk(sh->mx);
        if (!ok) { ++sh->tel.bad; return; }
        if (j.s("src") == "nav") {                    // aegis_navi.lua
            auto& n = sh->tel.navi;
            n.on = j.i("on") != 0; n.style = std::clamp(j.i("style", 1), 0, 1); n.pos = std::clamp(j.i("pos", 4), 0, 5);
            n.size = std::clamp(j.n("size", 1), 0.5, 1.5); n.day = j.i("day"); n.night = j.i("night", 6); n.hide = j.i("hide", 0); n.sun = j.n("sun", NAN); n.ms = now;
            return;
        }
        if (j.s("src") == "sign") { sh->tel.readSign(j, now); return; }      // aegis_road.lua
        const int src = sh->tel.apply(j, now);
        // the check compares with the turkish texts of the old panels
        if (langIs("tr") && now - sh->link.langMs > 3000) sh->ver.onPacket(sh->tel, src, j, news);
        if (src == SRC_CTL) {
            LinkState& L = sh->link;
            L.hbLost = sh->tel.link[SRC_CTL].lost;
            const std::string t = j.s("t");
            if (t == "hb") {
                L.everHb = true;
                if (L.paused) sh->tel.navi.ms = sh->tel.sign.ms = now;     // its next packet may come a second after ours
                L.paused = false;                    // no heartbeat while the game is paused
                L.lastHbMs = now;
                ++L.hbCount;
                L.gameFps = j.n("gfps", L.gameFps);
                L.userShow = j.n("show", 1) != 0;
                L.glass = j.b("glass");
                L.look = j.i("look");
                L.style = j.i("style", -1);
                L.alert = std::clamp(j.i("alert"), 0, 2);
                L.alertY = j.n("alert_y", -1);
                L.record = j.b("rec");
                L.vehicle = j.s("veh");
                const std::string lang = j.s("lang");
                if (!lang.empty() && lang != langCode() && setLang(lang)) L.langMs = now;
            } else if (t == "pause")  { L.paused = true; }
            else if (t == "resume")   { L.paused = false; L.lastHbMs = sh->tel.navi.ms = sh->tel.sign.ms = now; }
            else if (t == "shutdown") { L.shutdown = true; }
        }
    }
    for (auto& s : news) g_log.line("%s", s.c_str());
}
