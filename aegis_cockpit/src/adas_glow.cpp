// driver assist lights, built into the line. no boxes or icons, the light is where the danger is
// blind spot -> screen edge on that side + outer end of the line (rear part of an articulated bus: lower corner)
// lane -> shoulder of the notch on that side
// collision warning / brake -> the whole notch, red inside
// wheel slip -> light sliding along the line above the rpm bar
#include "icons.h"
#include "style.h"
#include <algorithm>

namespace {
constexpr float W = kDesignW;
// breathing light, never fully off, no hard blinking
float breath(float now, float hz, float low) { return low + (1 - low) * (0.5f - 0.5f * std::cos(now * 6.2832f * hz)); }

// line + wide faint second line, soft look together with the blur pass
void guide(Gfx& g, ID2D1Geometry* p, float x0, float y0, float x1, float y1, std::initializer_list<Stop> st, float w, float glow) {
    g.emit = glow;
    if (g.light) g.stroke(p, g.lin(x0, y0, x1, y1, st), w * 2.1f);
    else g.stroke(p, g.lin(x0, y0, x1, y1, st), w);
    g.emit = 0;
}
}  // namespace

// blind spot light of one side
static void side(Gfx& g, const CockpitFrame& f, int i, float base, float in) {
    const float near_ = f.lit.near_[i], risk = f.lit.risk[i], tail = f.lit.tail[i];
    if (std::max(near_, risk) < 0.01f) return;
    static const char* corner[2] = {"M 4 -30 V 82 Q 4 102 24 102 H 300", "M 1532 -30 V 82 Q 1532 102 1512 102 H 1236"};
    ID2D1Geometry* p = g.path(corner[i]);
    const float a = std::max(0.62f * near_ * (1 - risk), risk * breath(f.now, 1.7f, 0.58f)) * in;
    const Col c = mix(pal::amber, pal::red, sat(risk * 1.4f));
    const float e = i ? W : 0, d = i ? -1.f : 1.f, up = lerp(1, 0.30f, tail);
    // edge and line meet with the same brightness in the corner
    g.dc->PushAxisAlignedClip({0, -kDesignTop, W, base - 19}, D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);
    guide(g, p, 0, -30, 0, base - 19, {{0, op(c, 0)}, {0.30f, op(c, 0.80f * a * up)}, {0.75f, op(c, a * up)}, {1, op(c, a * lerp(1, 0.9f, tail))}}, 1.5f + 1.3f * risk, 0.85f);
    g.dc->PopAxisAlignedClip();
    g.dc->PushAxisAlignedClip({0, base - 19, W, kDesignH}, D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);
    guide(g, p, e, 0, e + d * 300, 0, {{0, op(c, a)}, {0.35f + 0.2f * tail, op(c, 0.78f * a)}, {1, op(c, 0)}}, 1.5f + 1.3f * risk, 0.85f);
    g.dc->PopAxisAlignedClip();
}

// light spill on the glass, under the content so text gets no shadow from it
void drawAdasSpill(Gfx& g, const CockpitFrame& f, const Scene& s, const LineShape& l) {
    const auto& q = f.lit;
    const float in = smooth(0.55f, 1, s.notch) * f.fade;
    if (q.any() < 0.01f || in < 0.01f) return;
    auto soft = [&](float x, float y, float rx, float ry, Col c, float a) {
        if (a > 0.004f) g.dc->FillEllipse({{x, y}, rx, ry}, g.rad(x, y, rx, ry, {{0, op(c, a)}, {0.35f, op(c, 0.62f * a)}, {0.68f, op(c, 0.20f * a)}, {1, op(c, 0)}}));
    };
    for (int i = 0; i < 2; ++i) {
        const float a = std::max(0.62f * q.near_[i] * (1 - q.risk[i]), q.risk[i] * breath(f.now, 1.7f, 0.58f)) * in;
        soft(i ? W : 0, lerp(38, 72, q.tail[i]), 104, 74, mix(pal::amber, pal::red, sat(q.risk[i] * 1.4f)), 0.50f * a);
        const float n = q.lane[i] * breath(f.now, 1.5f, 0.55f) * in * (1 - 0.8f * std::max(q.brake, q.fcw));
        soft(l.cx + (i ? 1.f : -1.f) * (l.foot + l.head) / 2, (l.base + l.top) / 2 + 6, 74, 48, pal::amber, 0.34f * n);
    }
    // front warning spills into the notch, not above it (thats for the radio)
    const float r = sat(q.brake * 1.3f), a = std::max(q.fcw, q.brake) * lerp(0.86f, breath(f.now, 2.1f, 0.66f), r) * in;
    g.dc->PushAxisAlignedClip({0, l.top, W, kDesignH}, D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);
    soft(l.cx, l.top, l.head + 40, 66, mix(pal::amber, pal::red, r), lerp(0.26f, 0.66f, r) * a);
    g.dc->PopAxisAlignedClip();
}

// the lights themselves
void drawAdasGlow(Gfx& g, const CockpitFrame& f, const Scene& s, const LineShape& l) {
    const auto& q = f.lit;
    const float in = smooth(0.55f, 1, s.notch), keep = g.alpha;
    if (q.any() < 0.01f || in < 0.01f || !l.path) return;
    side(g, f, 0, l.base, in);
    side(g, f, 1, l.base, in);

    // wheel slip: two peaks sliding on the line
    if (q.asr > 0.01f) {
        const float x0 = 296, x1 = 524, a = q.asr * in;
        guide(g, l.path, x0, 0, x1, 0, {{0, op(pal::amber, 0)}, {0.18f, op(pal::amber, 0.60f * a)}, {0.82f, op(pal::amber, 0.60f * a)}, {1, op(pal::amber, 0)}}, 1.6f, 0.6f);
        for (int i = 0; i < 2; ++i) {
            const float t = std::fmod(f.now * 0.85f + 0.5f * i, 1.f), x = lerp(x1 - 26, x0 + 26, t), k = a * std::sin(t * 3.14159f);
            guide(g, l.path, x - 46, 0, x + 46, 0, {{0, op(pal::amber, 0)}, {0.5f, op(pal::amber, k)}, {1, op(pal::amber, 0)}}, 2.8f, 1);
        }
    }
    // lane: shoulder lights up
    for (int i = 0; i < 2; ++i) if (q.lane[i] > 0.01f) {
        const float d = i ? 1.f : -1.f, a = q.lane[i] * breath(f.now, 1.5f, 0.55f) * in * (1 - 0.8f * std::max(q.brake, q.fcw));
        const float x0 = l.cx + d * (l.foot + 46), x1 = l.cx + d * (l.head - 34);
        guide(g, l.path, x0, 0, x1, 0, {{0, op(pal::amber, 0)}, {0.30f, op(pal::amber, a)}, {0.72f, op(pal::amber, a)}, {1, op(pal::amber, 0)}}, 2.7f, 0.95f);
    }
    // front: whole notch, warning is calm amber, brake is wide red
    const float w = std::max(q.fcw, q.brake);
    if (w > 0.01f) {
        const float r = sat(q.brake * 1.3f), a = w * lerp(0.86f, breath(f.now, 2.1f, 0.66f), r) * in;
        const Col c = mix(pal::amber, pal::red, r);
        const float h = (l.foot + 60) * lerp(0.80f, 1, r);
        guide(g, l.path, l.cx - h, 0, l.cx + h, 0, {{0, op(c, 0)}, {0.22f, op(c, 0.85f * a)}, {0.5f, op(c, a)}, {0.78f, op(c, 0.85f * a)}, {1, op(c, 0)}}, lerp(1.9f, 3.1f, r), 0.95f);
    }
    g.alpha = keep;
}
