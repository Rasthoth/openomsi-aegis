// vehicle profile, read from the .bus, model, script and const files (read only)
// the current bus is scanned in the background, result goes to profiles.json and by state.json to the plugins
#pragma once
#include "map/omsi_files.h"
#include <atomic>
#include <condition_variable>
#include <map>
#include <mutex>
#include <set>
#include <thread>

// reads one bus
class ProfileScanner {
public:
    explicit ProfileScanner(omsi::Roots r) : roots_(std::move(r)) {}
    // rel: "Vehicles\X\y.bus". empty if it is not a bus we can use, else a json object
    std::string scan(const std::string& rel);
    const omsi::Roots& roots() const { return roots_; }
    unsigned files = 0;                              // files read
private:
    struct Script { std::map<int, std::set<int>> exits; std::map<std::string, int> prefix; bool electric = false; std::set<std::string> stop, on, off, consts; std::map<std::string, std::string> asked; std::map<std::string, std::string> login; std::string service; std::map<std::string, std::set<char>> moved; };
    struct Section { bool box = false; double front = 0, rear = 0; std::vector<double> axles; std::map<double, std::pair<double, double>> tyres; std::set<char> leaves; std::set<std::string> moves; std::wstring next; int seats = 0, stands = 0; };
    const omsi::Text& text(const std::wstring& p);
    std::wstring at(const std::wstring& base, std::string_view name) const;
    std::vector<std::wstring> listed(const omsi::Text& t, const char* tag, const std::wstring& base) const;
    const Script& script(const std::wstring& p);
    const Section& section(const std::wstring& p);
    std::vector<std::set<std::string>> doorways(const omsi::Text& bus, const std::wstring& dir);
    omsi::Roots roots_;
    std::map<std::wstring, omsi::Text> texts_;
    std::map<std::wstring, Script> scripts_;
    std::map<std::wstring, Section> sections_;
};

// background worker
class ProfileService {
public:
    void start(const std::wstring& dataDir);
    void stop();
    ~ProfileService() { stop(); }
    void want(const std::string& busFile);           // got into a new bus (same name = nothing to do)
    std::string state();                             // state.json field: {"file":..,"gen":n,...} or empty
    static int buildAll(const std::wstring& out, const omsi::Roots& roots);   // all buses, for tests
private:
    void run();
    std::wstring dir_;
    std::thread th_;
    std::mutex mx_;
    std::condition_variable cv_;
    std::string want_, done_, state_;
    unsigned gen_ = 0;
    bool quit_ = false;
};
