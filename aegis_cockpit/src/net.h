#pragma once
#include "capture.h"
#include "state.h"
#include <atomic>
#include <thread>

// udp receiver on 127.0.0.1:<port>, local only. if the port is taken it tries the next ones
class Net {
public:
    bool start(unsigned short port, Shared* sh, const std::wstring& dir);
    // plays a recording at real speed (times speed), no network
    void replay(const std::wstring& file, double speed, bool loop, Shared* sh);
    bool replayDone() const { return done_; }
    unsigned short port() const { return port_; }    // the one we really got
    void stop();
    ~Net() { stop(); }
    static void handle(const std::string& msg, Shared* sh);
private:
    void run();
    SOCKET      sock_ = INVALID_SOCKET;
    Shared*     sh_   = nullptr;
    std::wstring dir_;
    Capture     cap_;
    std::thread th_;
    std::atomic<bool> quit_{false}, done_{false};
    bool        wsa_  = false;
    unsigned short port_ = 0;
};
