#include "navi_colors.h"
#include <algorithm>

const char* const kNaviHueName[kNaviHues] = {"amber", "coral", "rose", "pink", "purple", "indigo", "blue", "turquoise", "mint", "green", "gold", "silver"};

namespace {
struct Lch { float L, C, H; };                        // H in degrees
// yellow only looks like yellow when it is light, blue only when it is darker: so the lightness follows the hue
constexpr Lch kHue[kNaviHues] = {
    {0.735f, 0.158f, 56}, {0.735f, 0.135f, 34}, {0.725f, 0.140f, 6}, {0.725f, 0.150f, 340}, {0.690f, 0.155f, 303}, {0.660f, 0.150f, 280},
    {0.670f, 0.165f, 257}, {0.765f, 0.110f, 212}, {0.800f, 0.115f, 176}, {0.790f, 0.150f, 148}, {0.830f, 0.148f, 90}, {0.820f, 0.012f, 250}};

float gamma(float v) { return v <= 0.0031308f ? 12.92f * v : 1.055f * std::pow(v, 1 / 2.4f) - 0.055f; }
bool toRgb(Lch c, Col& o) {
    const float h = c.H * 3.14159265f / 180, a = c.C * std::cos(h), b = c.C * std::sin(h);
    const float l0 = c.L + 0.3963377774f * a + 0.2158037573f * b, m0 = c.L - 0.1055613458f * a - 0.0638541728f * b, s0 = c.L - 0.0894841775f * a - 1.2914855480f * b;
    const float l = l0 * l0 * l0, m = m0 * m0 * m0, s = s0 * s0 * s0;
    const float r = 4.0767416621f * l - 3.3077115913f * m + 0.2309699292f * s, g = -1.2684380046f * l + 2.6097574011f * m - 0.3413193965f * s, q = -0.0041960863f * l - 0.7034186147f * m + 1.7076147010f * s;
    const bool in = std::min({r, g, q}) > -0.001f && std::max({r, g, q}) < 1.001f;
    o = {gamma(sat(r)), gamma(sat(g)), gamma(sat(q)), 1};
    return in;
}
// less colour until the screen can show it
Col rgbOf(float L, float C, float H) {
    Col c;
    for (int i = 0; i < 24 && !toRgb({L, C, H}, c); ++i) C *= 0.95f;
    return c;
}
float gap(float a, float b) { const float d = std::fmod(std::fabs(a - b), 360.f); return d > 180 ? 360 - d : d; }
}

Col naviSwatch(int i) { const Lch& c = kHue[std::clamp(i, 0, kNaviHues - 1)]; return rgbOf(c.L, c.C, c.H); }

NaviPal naviPal(int day, int night, float u) {
    Lch a = kHue[std::clamp(day, 0, kNaviHues - 1)], b = kHue[std::clamp(night, 0, kNaviHues - 1)];
    u = sat(u);
    if (a.C < 0.03f) a.H = b.H; else if (b.C < 0.03f) b.H = a.H;       // silver has no hue of its own
    float d = std::fmod(b.H - a.H + 540, 360.f) - 180;
    // orange to blue goes through rose and violet like the sky, never through green
    if (d > 150 && a.H < 110) d -= 360; else if (d < -150 && b.H < 110) d += 360;
    const float L = lerp(a.L, b.L, u), C = lerp(a.C, b.C, u), H = std::fmod(a.H + d * u + 720, 360.f), k = std::min(1.f, C / 0.12f);
    NaviPal p;
    p.main  = rgbOf(L, C, H);
    p.hi    = rgbOf(0.875f, C * 0.52f, H);
    p.core  = rgbOf(L - 0.20f, C * 1.02f, H);
    p.dim   = rgbOf(0.50f, C * 0.36f, H);
    p.edge  = rgbOf(0.74f, 0.062f * k, H);
    p.white = rgbOf(0.972f, 0.022f * k, k > 0.5f && gap(H, 70) > 90 ? 85 : H);     // cold colours get warm lamps on the route, like headlights
    // warning is amber. close to the route it turns to yellow, next to gold to orange
    const float near70 = k * (1 - smooth(22, 48, gap(H, 74)));
    p.warn  = H > 74 && H < 130 ? rgbOf(lerp(0.815f, 0.755f, near70), 0.17f, lerp(74, 52, near70)) : rgbOf(lerp(0.815f, 0.875f, near70), lerp(0.165f, 0.155f, near70), lerp(74, 97, near70));
    // red stays red, next to coral and rose it gets deeper so nobody mixes them up
    const float nearRed = k * (1 - smooth(18, 46, gap(H, 27)));
    p.red   = rgbOf(lerp(0.665f, 0.620f, nearRed), 0.235f, lerp(26, 25, nearRed));
    const float nearGo = k * (1 - smooth(20, 46, gap(H, 152)));
    p.go    = rgbOf(lerp(0.810f, 0.885f, nearGo), 0.185f, lerp(152, 138, nearGo));
    return p;
}
