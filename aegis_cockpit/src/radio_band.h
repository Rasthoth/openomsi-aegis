// radio band: keeps the card open until the speech ends (no drawing) + the drawing itself
// speech state comes from server.py (audio_watch), without the server the card time is used
#pragma once
#include "telemetry.h"
#include <deque>

// short form of http://127.0.0.1:8090/api/audio/state
struct AudioState {
    bool   known = false, ok = false;                // known: request finished, ok: server answered
    bool   playing = false, shared = false;          // shared: other buses are talking, no card for that
    bool   tts = false;
    int    queue = 0;
    double feedTs = 0;                               // when the last dispatch speech started (server clock)
};

// what gets drawn
struct RadioView {
    bool  open = false, speaking = false;
    float swap = 1;                                  // 0..1 change from the old to the new card
    Card  cur, old;
};

// queue and timing
class RadioLogic {
public:
    // dt is real time, works while the game is paused
    void step(const Telemetry::Radio& r, unsigned rev, const AudioState& a, double dt, RadioView& v);
    bool wantAudio() const { return on_ || !wait_.empty(); }
    double silentId() const { return silent_; }      // last card without speech, lua plays the chime
    static constexpr double kGone = 0.9, kMin = 3.2, kSilent = 5.5, kCap = 45;   // s
private:
    struct Item { Card c; double left = 0, age = 0; };
    bool next(RadioView& v);
    std::deque<Item> wait_;
    std::vector<std::string> prev_;
    Item cur_;
    unsigned rev_ = 0;
    bool on_ = false, heard_ = false;
    double shown_ = 0, quiet_ = 0, mute_ = 0, feed_ = 0, silent_ = -1;
};
