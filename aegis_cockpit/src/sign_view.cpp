#include "sign_view.h"
#include <algorithm>

namespace {
constexpr float CX = kSignW / 2, FLOOR = 112;         // where the triangle stands
constexpr int N = 12;                                 // lamps on a side
float soft(float t) { t = 1 - sat(t); return 1 - t * t * t; }
float hill(float v) { return std::exp(-v * v); }
float frac(float v) { return v - std::floor(v); }
}

void SignView::step(const Telemetry::Sign& want, bool on, const Telemetry::Navi& nav, float dark, float dt) {
    on = on && want.on;
    const bool fresh = show_ <= 0;
    if (want.on) s_ = want;                           // the last words stay while it fades out
    show_ = std::clamp(show_ + (on ? dt / 0.6f : -dt / 0.35f), 0.f, 1.f);
    now_ = std::fmod(now_ + dt, 3600.f);
    const float level = (float)(3 - s_.level), q = 1 - sat((float)s_.metres / 100);
    auto to = [&](float& v, float goal, float sec) { v = fresh ? goal : v + (goal - v) * (1 - std::exp(-dt / sec)); };
    to(heat_, level, 0.12f); to(near_, q, 0.18f);
    to(good_, s_.good ? 1.f : 0.f, 0.14f);
    to(left_, s_.dir < 0 && !s_.good ? 1.f : 0.f, 0.14f); to(right_, s_.dir > 0 && !s_.good ? 1.f : 0.f, 0.14f);
    static constexpr float kPeriod[3] = {1.0f, 0.6f, 0.38f};      // s from flash to flash: yellow, orange, red
    beat_ = fresh ? 0 : frac(beat_ + dt / (s_.good ? 1.6f : kPeriod[std::clamp(3 - s_.level, 0, 2)]));
    dark_ = dark_ < 0 ? dark : dark_ + std::clamp(dark - dark_, -dt / 2, dt / 2);
    if (nav.day != day_ || nav.night != night_ || std::fabs(dark_ - palAt_) > 0.02f) { day_ = nav.day; night_ = nav.night; palAt_ = dark_; pal_ = naviPal(day_, night_, dark_); }
}

void SignView::led(Gfx& g, float x, float y, float r, Col c, float a, float gl) const {
    if (a < 0.02f) return;
    g.emit = std::min(1.f, 0.25f + 0.55f * gl);
    g.disc(x, y, g.light ? r * (1 + 0.5f * std::min(gl, 1.6f)) : r, op(c, sat(a)));
    g.emit = 0;
    if (gl > 0.3f && !g.light) g.disc(x, y, r * 0.46f, rgb(0xFFFFFF, sat(a) * std::min(0.85f, 0.6f * gl)));
}

void SignView::draw(Gfx& g) const {
    const float in = soft(show_), day = 1 - std::max(dark_, 0.f);
    const Col hot = mix(mix(pal_.warn, rgb(0xFF7A1A), sat(heat_)), pal_.red, sat(heat_ - 1)), c = mix(hot, pal_.go, good_);
    // a flash that dies away, green only breathes
    const float flash = lerp(std::exp(-3.4f * beat_), 0.55f + 0.2f * std::sin(beat_ * 6.2832f), good_), bright = lerp(0.82f, 1.f, day);
    g.alpha = in * bright;

    // a breath of shade behind it, else the light is lost in front of a bright sky. no edge anywhere
    if (!g.light) for (int i = 0; i < 2; ++i) g.glow(CX, i ? 160.f : 72.f, i ? 210.f : 170.f, i ? 54.f : 78.f, rgb(0x05070B, lerp(0.26f, 0.36f, day)));

    // sonar rings on the road
    for (int i = 0; i < 3; ++i) {
        const float k = frac((beat_ + i) / 3), r = 34 + 236 * soft(k) * in, a = (1 - k) * (1 - k) * lerp(0.85f, 0.45f, good_);
        g.push(D2D1::Matrix3x2F::Scale(1, 0.13f, {CX, FLOOR}));
        g.emit = 0.55f;
        g.ring(CX, FLOOR, r, op(c, a), 1.6f + 5.f * (1 - k));
        g.emit = 0;
        g.pop();
    }

    // the lamps: come on from the outside the closer it gets. on the free side green arrows run away
    for (int s = 0; s < 2; ++s) {
        const float dir = s ? 1.f : -1.f, free = s ? right_ : left_;
        for (int i = 0; i < N; ++i) {
            const float t = (float)i / (N - 1), come = smooth(0, 0.25f, show_ * 1.25f - 0.25f - t * 0.6f);
            if (come < 0.02f) continue;
            const float x = CX + dir * (70 + 206 * std::pow(t, 0.94f)), y = FLOOR + 1 + 13 * t * t, size = lerp(1.25f, 0.85f, t), edge = 1 - 0.55f * smooth(0.6f, 1, t);
            const float full = std::max(good_, smooth(0, 1, near_ * (N + 1) - (N - 1 - i))), run = hill((frac(now_ * lerp(0.75f, 1.5f, sat(heat_ / 2))) * (N + 5) - 2 - (N - 1 - i)) / 1.5f);
            const float busy = come * edge * (1 - free);
            led(g, x, y, 3.f * size, mix(mix(pal_.edge, c, 0.35f), c, full), busy * lerp(0.42f, 0.95f, std::max(full, run)), lerp(0.1f, 0.55f, full) + run * 0.9f + full * flash * 0.5f);
            if (free > 0.02f && i % 2 == 0) {
                const float w = hill((frac(now_ * 1.15f) * (N + 5) - 2 - i) / 2.1f), h = (6.4f + 1.8f * w) * size, a = come * edge * free * lerp(0.42f, 1, w);
                g.emit = 0.3f + 0.6f * w;
                g.line(x - dir * h * 0.42f, y - h, x + dir * h * 0.42f, y, op(pal_.go, a), 3.4f * size);
                g.line(x + dir * h * 0.42f, y, x - dir * h * 0.42f, y + h, op(pal_.go, a), 3.4f * size);
                g.emit = 0;
            }
        }
    }

    // the triangle
    static constexpr float X[3] = {CX, CX + 50, CX - 50}, Y[3] = {17, 104, 104};
    static constexpr const char* kTri = "M 300 17 L 350 104 L 250 104 Z";
    const float grow = lerp(0.6f, 1, in) * (1 + 0.035f * flash * sat(heat_) * (1 - good_)), warn = 1 - good_;
    g.push(D2D1::Matrix3x2F::Scale(grow, grow, {CX, FLOOR}));
    g.emit = 1;
    if (g.light) g.glow(CX, 72, 118, 92, op(c, lerp(0.16f, 0.62f, flash)));
    g.emit = 0;
    if (warn > 0.01f) {
        const float keep = g.alpha;
        g.alpha = keep * warn;
        if (!g.light) g.fill(g.path(kTri), g.lin(0, 17, 0, 104, {{0, op(c, 0.06f + 0.30f * flash)}, {1, op(c, 0.16f + 0.50f * flash)}}));
        g.emit = 0.45f + 0.55f * flash;
        g.stroke(g.path(kTri), op(c, 0.74f + 0.26f * flash), g.light ? 6.5f : 5.f);
        g.emit = 0;
        if (!g.light) g.stroke(g.path(kTri), rgb(0xFFFFFF, 0.18f + 0.55f * flash), 1.4f);
        for (int i = 0; i < 2; ++i) {                 // two lights run round it
            const float p = frac(now_ * 0.42f + i * 0.5f) * 3;
            const int a = (int)p % 3, b = (a + 1) % 3;
            const float x = lerp(X[a], X[b], p - a), y = lerp(Y[a], Y[b], p - a);
            g.emit = 1;
            if (g.light) g.glow(x, y, 17, 17, op(c, 0.8f));
            g.disc(x, y, 2.7f, rgb(0xFFFFFF));
            g.emit = 0;
        }
        const Col ink = mix(c, rgb(0xFFFFFF), 0.72f + 0.28f * flash);
        g.emit = 0.35f + 0.5f * flash;
        g.line(CX, 50, CX, 73, ink, 7.6f);
        g.disc(CX, 88, 4.7f, ink);
        g.emit = 0;
        g.alpha = keep;
    }
    if (good_ > 0.01f) {
        const float keep = g.alpha;
        g.alpha = keep * good_;
        if (!g.light) g.disc(CX, 64, 39, op(c, 0.20f));
        g.emit = 0.8f;
        g.ring(CX, 64, 39, c, 5);
        g.stroke(g.path("M 282 65 L 295 78 L 319 51"), rgb(0xFFFFFF), 7);
        g.emit = 0;
        g.alpha = keep;
    }
    g.pop();

    // words
    g.alpha = bright * smooth(0.45f, 1, show_);
    auto fit = [&](const std::string& t, Font f, float w) { f.size *= std::min(1.f, w / std::max(1.f, g.width(t, f))); return f; };
    g.emit = 0.18f + 0.3f * flash;
    g.text(s_.dist, {40, 700, true}, CX, 142, mix(c, rgb(0xFFFFFF), 0.18f), CENTER);
    g.emit = 0;
    static constexpr Icon left{"M20 12 H5 M11 6 L5 12 L11 18", nullptr}, right{"M4 12 H19 M13 6 L19 12 L13 18", nullptr};
    static constexpr Icon bearLeft{"M15 20 V13 L7 5 M7 11 V5 H13", nullptr}, bearRight{"M9 20 V13 L17 5 M17 11 V5 H11", nullptr};
    const Font big = fit(s_.text, {21, 700, true}, kSignW - 100);
    const float w = g.width(s_.text, big), ic = s_.dir ? 30.f : 0.f, x = CX - (w + ic) / 2;
    if (s_.dir) { g.emit = 0.4f; g.icon(s_.close ? (s_.dir < 0 ? left : right) : s_.dir < 0 ? bearLeft : bearRight, x + 11, 175, 24, pal_.go, 2.8f); g.emit = 0; }
    g.text(s_.text, big, x + ic, 175, rgb(0xFFFFFF));
    g.text(s_.title, fit(s_.title, {14.5f, 600, true}, kSignW - 100), CX, 197, rgb(0xD2D8E0), CENTER);
    g.alpha = 1;
}
