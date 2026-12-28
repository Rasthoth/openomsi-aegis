#include "lang.h"
#include "radio_band.h"
#include "icons.h"
#include "style.h"
#include "text.h"
#include <algorithm>

// importance of a card
static int rank(const Card& c) { return c.level == "CRIT" ? 3 : c.level == "WARN" ? 2 : 1; }

// like the server: importance first, then order. an old card nobody spoke in time is skipped
bool RadioLogic::next(RadioView& v) {
    std::erase_if(wait_, [](const Item& i) { return i.age > 22; });
    if (wait_.empty()) return false;
    auto it = std::max_element(wait_.begin(), wait_.end(), [](const Item& a, const Item& b) { return rank(a.c) < rank(b.c); });
    v.old = cur_.c;
    cur_ = *it;
    wait_.erase(it);
    v.cur = cur_.c;
    v.swap = on_ ? 0.f : 1.f;
    on_ = true;
    heard_ = false;
    shown_ = quiet_ = mute_ = 0;
    return true;
}

// one step of the radio logic
void RadioLogic::step(const Telemetry::Radio& r, unsigned rev, const AudioState& a, double dt, RadioView& v) {
    if (rev != rev_) {                               // a card that was not in the last packet is new (newest first)
        rev_ = rev;
        std::vector<std::string> keys;
        for (auto& c : r.cards) keys.push_back(sfmt("%.0f|", c.id) + c.title + "|" + c.msg);
        for (size_t i = r.cards.size(); i-- > 0;)
            if (std::find(prev_.begin(), prev_.end(), keys[i]) == prev_.end())
                { Card c = r.cards[i]; c.title = tidyTitle(c.title); c.msg = tidyMessage(c.msg);
                wait_.push_back({std::move(c), std::clamp(r.cards[i].rem > 0 ? r.cards[i].rem : r.cards[i].ttl, 3.0, 25.0), 0}); }
        prev_ = std::move(keys);
    }
    for (auto& i : wait_) { i.age += dt; i.left -= dt; }
    if (r.muted) { wait_.clear(); on_ = false; }     // End key: close at once
    if (v.swap < 1) v.swap = std::min(1.f, v.swap + (float)dt / 0.7f);
    if (!on_ && !next(v)) { v.open = v.speaking = false; return; }

    shown_ += dt; cur_.left -= dt;
    const bool live = a.known && a.ok && a.tts, talk = live && a.playing && !a.shared;
    bool done = false;
    if (live) {
        if (!heard_ && a.feedTs != feed_ && (cur_.c.ts > 0 ? a.feedTs >= cur_.c.ts - 0.3 : talk)) { heard_ = true; feed_ = a.feedTs; }
        if (heard_ && a.feedTs != feed_) {           // next speech has started
            feed_ = a.feedTs;
            if (next(v)) heard_ = true;
        }
        if (talk) quiet_ = mute_ = 0;
        else { quiet_ += dt; mute_ = a.playing || a.queue > 0 ? 0 : mute_ + dt; }
        if (heard_) done = quiet_ > kGone && shown_ > kMin;
        else { if (mute_ > kSilent) silent_ = cur_.c.id; done = mute_ > kSilent && cur_.left <= 0; }
    } else if (a.known || shown_ > 2) {
        if (r.tts && a.known && !a.ok && shown_ > 0.8) silent_ = cur_.c.id;   // lua waits for speech but the server is not there
        done = cur_.left <= 0 && shown_ > kMin;
    }
    if (done || shown_ > kCap) { if (!next(v)) on_ = false; }
    v.open = on_;
    v.speaking = on_ && talk;
}

// ---- drawing: two lines rising from behind the notch, no background (shadow is in Kubbe::ambient) ----
void drawRadioBand(Gfx& g, const CockpitFrame& f, const Scene& s, float topY) {
    const float q = s.band;
    if (q < 0.01f) return;
    const float keep = g.alpha, cx = kDesignW / 2, edge = topY - 5.5f;
    g.push(D2D1::Matrix3x2F::Identity());
    g.dc->PushAxisAlignedClip({cx - 380, -kDesignTop, cx + 380, edge}, D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);
    g.pop();
    g.push(D2D1::Matrix3x2F::Translation(0, (1 - q) * 34));
    // steps back during a collision warning
    const float base = keep * smooth(0.25f, 0.95f, q) * lerp(1, 0.32f, f.lit.brake);
    auto card = [&](const Card& c, float a, float dy, bool now) {
        if (a < 0.01f) return;
        g.alpha = base * a;
        const Col k = c.level == "CRIT" ? pal::red : c.level == "WARN" ? pal::amber : pal::white;
        const Font tf{10.6f, 600, true}, lf{10.2f, 400, true}, mf{15, 500, true};
        const float gap = 7, bars = 18.4f, lw = g.width(say("Dispatch radio"), lf), tw = g.width(c.title, tf, 300), y1 = topY - 40 + dy, y2 = topY - 20.5f + dy;
        float x = cx - (bars + gap + lw + gap + tw) / 2;
        for (int i = 0; i < 5; ++i) {                // sound bars, only move while someone talks
            const float p = f.now * (5.1f + 1.3f * (i % 3)) + i * 1.9f, w = now ? f.lit.talk : 0;
            const float h = 1.1f + w * (1.4f + 2.6f * (0.5f + 0.5f * std::sin(p)) * (0.65f + 0.35f * std::sin(p * 0.37f)));
            g.emit = 0.45f * w;
            g.rr(x + i * 4.1f, y1 - h, x + i * 4.1f + 2, y1 + h, 1, mix(rgb(0xC2BFBA), k, w));
            g.emit = 0;
        }
        x += bars + gap;
        x += g.text(say("Dispatch radio"), lf, x, y1, mix(rgb(0xC2BFBA), rgb(0xE6E4E0), f.glass)) + gap;
        g.emit = c.level == "INFO" ? 0 : 0.22f;
        g.text(c.title, tf, x, y1, k, LEFT, 300);
        g.emit = 0;
        const float mw = g.width(c.msg, mf, 700);
        g.text(c.msg, mf, cx - mw / 2, y2, pal::white, LEFT, 700);
    };
    const float t = smooth(0, 1, f.radio.swap);
    card(f.radio.old, sat(1 - 2 * t) * (f.radio.swap < 1), -6 * t, false);
    card(f.radio.cur, sat(2 * t - 1), 6 * (1 - t), true);
    g.dc->PopAxisAlignedClip();
    g.pop();
    g.alpha = keep;
}
