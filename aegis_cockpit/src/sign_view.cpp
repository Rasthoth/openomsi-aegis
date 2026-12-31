// the big warning of an invisible obstacle: a triangle that blinks, faster and redder the closer it gets,
// green and still once the bus gets past. it has a window of its own, so it shows with the cockpit and the navigation on or off
#include "style.h"
#include <algorithm>

void drawSign(Gfx& g, const Telemetry::Sign& s, float now, float fade) {
    static constexpr Col kColor[3] = {rgb(0xFF2A2A), rgb(0xFF7A1A), rgb(0xFFC62E)};
    static constexpr float kHalf[3] = {0.2f, 0.3f, 0.5f};          // s on, then as long off
    static constexpr Icon tri{"M12 4.2 L21 19.8 H3 Z", "M12 4.2 L21 19.8 H3 Z"}, mark{"M12 9.8 V13.6", "M12 15.9 A0.95 0.95 0 1 1 11.99 15.9 Z"}, tick{"M7.6 12.4 L10.8 15.6 L16.6 9.2", nullptr};
    static constexpr Icon left{"M20 12 H5 M11 6 L5 12 L11 18", nullptr}, right{"M4 12 H19 M13 6 L19 12 L13 18", nullptr}, ahead{"M12 20 V5 M6 11 L12 5 L18 11", nullptr};
    static constexpr Icon bearLeft{"M15 20 V13 L7 5 M7 11 V5 H13", nullptr}, bearRight{"M9 20 V13 L17 5 M17 11 V5 H11", nullptr};
    const int k = std::clamp(s.level, 1, 3) - 1;
    const Col c = s.good ? rgb(0x35E07A) : kColor[k];
    // soft edges, else it looks like a broken picture
    const float p = std::fmod(now, 2 * kHalf[k]) / kHalf[k];
    const float lit = s.good ? 1.f : lerp(0.14f, 1.f, smooth(0, 0.18f, p) * (1 - smooth(1, 1.18f, p)));
    const float cx = 88, cy = kSignH / 2;
    g.alpha = fade;
    g.rr(13, 13, kSignW - 13, kSignH - 13, 20, rgb(0x101316, 0.86f));
    g.emit = 0.6f * lit;
    g.rrLine(13, 13, kSignW - 13, kSignH - 13, 20, op(c, 0.25f + 0.75f * lit), 2.6f);
    if (s.good) {
        g.disc(cx, cy, 43, c);
        g.emit = 0;
        g.icon(tick, cx, cy, 104, rgb(0x101316), 8.f);
    } else {
        g.icon(tri, cx, cy - 1, 118, op(c, lit), 5.f);
        g.emit = 0;
        g.icon(mark, cx, cy - 1, 118, rgb(0x101316), 9.f);
    }
    auto fit = [&](const std::string& t, Font f, float w) { f.size *= std::min(1.f, w / std::max(1.f, g.width(t, f))); return f; };
    const float x = 160, w = kSignW - x - 30;
    g.text(s.title, fit(s.title, {24, 700, true}, w), x, 45, rgb(0xFFFFFF));
    g.emit = 0.35f;
    g.text(s.dist, {46, 700, true}, x, 83, c);
    g.emit = 0;
    const Icon& way = s.dir == 0 ? ahead : s.close ? (s.dir < 0 ? left : right) : s.dir < 0 ? bearLeft : bearRight;
    g.icon(way, x + 12, 123, 26, rgb(0xFFFFFF), 2.4f);
    g.text(s.text, fit(s.text, {19, 600, true}, w - 34), x + 34, 123, rgb(0xE4E8EC));
    g.alpha = 1;
}
