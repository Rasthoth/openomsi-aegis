// watches the speech state of server.py, only asks while a radio card is open (4 times a second)
#pragma once
#include "state.h"
#include <condition_variable>
#include <thread>

class AudioWatch {
public:
    // serverFile: server.json of server.py, it has the real port
    void start(unsigned short port, const std::wstring& serverFile, Shared* sh);
    void want(bool on);
    void stop();
    ~AudioWatch() { stop(); }
    static bool fetch(unsigned short port, std::string& body);   // GET /api/audio/state
    static AudioState parse(const std::string& body);
private:
    void run();
    Shared* sh_ = nullptr;
    unsigned short port_ = 8090;
    std::wstring file_;
    std::thread th_;
    std::mutex mx_;
    std::condition_variable cv_;
    bool want_ = false, quit_ = false;
};
