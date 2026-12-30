// welcome and trip briefing: one line under the main line, no background. letters and fields appear one by one
#include "lang.h"
#include "icons.h"
#include "navi.h"
#include <algorithm>

static bool blank(const std::string& s) { return s.empty() || s == "-" || s == "--" || s == "?" || s == "---"; }
static std::string trim(std::string s) {
    while (!s.empty() && s.back() == ' ') s.pop_back();
    size_t i = s.find_first_not_of(' ');
    return i == std::string::npos ? "" : s.substr(i);
}
constexpr float CX = kDesignW / 2;

// small wide letters, appear one by one, then one light passes over them
static void hello(Gfx& g, const Scene& s, float lineY) {
    if (s.hello < 0.004f || s.helloT < 0) return;
    constexpr int M = 28;
    std::string ch[M];
    int N = 0;
    for (const char* p = say("Welcome"); *p && N < M; ++N) {      // utf-8 letters
        do ch[N] += *p++; while ((*p & 0xC0) == 0x80);
    }
    const Font f{18.5f, 400, false};
    const float out = 1 - s.hello, gap = 2.6f + 2.4f * out, keep = g.alpha;
    float w[M], W = -gap;
    for (int i = 0; i < N; ++i) { w[i] = ch[i] == " " ? 5 : g.width(ch[i], f); W += w[i] + gap; }
    const float sh = lerp(-0.2f, 1.2f, smooth(0, 1, (s.helloT - 2.1f) / 1.9f)), y = lineY + 28 - 7 * out;
    float x = CX - W / 2;
    for (int i = 0; i < N; ++i) {
        const float q = sat((s.helloT - 0.95f - 0.055f * i) / 1.25f), in = 1 - (1 - q) * (1 - q) * (1 - q);
        const float d = ((x + w[i] / 2) - (CX - W / 2)) / W - sh, hot = std::exp(-d * d * 70);
        g.alpha = keep * in * s.hello * s.hello;
        g.emit = 0.10f + 0.80f * hot + 0.5f * in * (1 - in);
        if (ch[i] != " ") g.text(ch[i], f, x, y + 5 * (1 - in), mix(rgb(0xDAD7D2), rgb(0xFFFDF8), hot));
        x += w[i] + gap;
    }
    g.alpha = keep; g.emit = 0;
}

// what the ibis knows, in the order of the briefing. half: while driving the left side goes up to there
std::vector<IbisCell> ibisCells(const CockpitFrame& f, size_t& half) {
    const auto& b = f.ibisData;
    std::vector<IbisCell> cells;
    auto add = [&](char kind, const char* l, const std::string& v, float cap = 150) { if (!blank(v)) cells.push_back({l, v, cap, kind == 'L', kind}); };
    if (!b.duty && !b.search) add('N', say("Trip"), say("No active trip"));
    const bool known = b.duty && !b.search && !b.q.empty();       // the plugin is done looking
    add('L', say("Line"), blank(b.hat) && !known ? b.line : b.hat, 90);
    add('R', say("Route"), known && blank(b.rota) ? say("none") : b.rota);
    add('D', say("Destination"), b.ziel);
    add('B', say("Block (Umlauf)"), blank(b.umlauf) ? b.tour : b.umlauf);
    half = cells.size();                      // while driving the left side goes up to here
    if (blank(b.hint) && !blank(b.from) && !blank(b.to)) add('W', say("Direction"), b.from + "  \u2192  " + b.to, 300);
    add('H', say("Hint"), b.hint, 400);                           // no clear route in the depot file: what to enter, needs the room of the direction
    // "Şoför No: 21052 | PIN: 15067" -> separate fields, any other format stays as it is
    const std::string& p = b.primary;
    for (size_t i = 0; i <= p.size();) {
        size_t e = p.find('|', i);
        if (e == std::string::npos) e = p.size();
        const std::string t = trim(p.substr(i, e - i));
        const size_t c = t.find(": ");
        if (!t.empty()) {
            if (c != std::string::npos && c < 20 && t.find('(') == std::string::npos) {
                const std::string k = trim(t.substr(0, c));
                auto has = [&](const char* w) { return k.find(w) != std::string::npos; };
                add('I', k == "PIN" ? "PIN" : k == say("Service no.") ? say("Service no.") : has("PIN") || has("ID") || has("Pers") || has("Dienst") ? say("IBIS login") : say("Driver no."), trim(t.substr(c + 2)));
            } else add('I', say("IBIS login"), t, 240);
        }
        i = e + 1;
    }
    if (half == cells.size()) half = (half + 1) / 2;
    add('V', say("Device"), b.device);
    if (f.slow.clock.size() >= 5) add('T', say("Time"), f.slow.clock.substr(0, 5));
    if (cells.size() > (size_t)Scene::kFields) cells.resize(Scene::kFields);
    half = std::min(half, cells.size());
    return cells;
}

std::string naviDest(const CockpitFrame& f) {
    if (!f.slow.dest.empty()) return f.slow.dest;
    std::string s = blank(f.ibisData.to) || !f.ibisData.duty ? "" : trim(f.ibisData.to);
    size_t i = 0;
    for (int n = 0; i < s.size() && n < 24; ++n) do ++i; while (i < s.size() && (s[i] & 0xC0) == 0x80);   // 24 letters are enough for the sign
    return trim(s.substr(0, i));
}

// draw welcome + briefing
void drawIbisView(Gfx& g, const CockpitFrame& f, const Scene& s, const LineAt& lineAt, bool trace, float inset) {
    hello(g, s, lineAt(CX));
    float any = 0;
    for (float x : s.field) any = std::max(any, x);
    if (any < 0.004f) return;
    size_t half = 0;
    std::vector<IbisCell> cells = ibisCells(f, half);
    const Font val{17, 600, true}, lab{10.2f, 400, true};
    const Col soft = mix(rgb(0xC2BFBA), rgb(0xE6E4E0), f.glass);
    const float keep = g.alpha;
    auto width = [&](const IbisCell& c) { return std::max(g.width(c.l, lab), g.width(c.v, val, c.cap)); };
    auto row = [&](size_t a, size_t e, float x0, float x1) {
        if (a >= e) return;
        const float gaps = (float)(e - a) - 1;
        float need = 0;
        for (size_t i = a; i < e; ++i) need += width(cells[i]);
        for (size_t i = a; i < e && need + gaps * 16 > x1 - x0; ++i) if (cells[i].cap > 200) {   // does not fit: shorten the long field
            const float was = width(cells[i]); cells[i].cap = std::floor(std::max(90.f, was - (need + gaps * 16 - (x1 - x0)))); need += width(cells[i]) - was;
        }
        const float gap = gaps > 0 ? std::clamp((x1 - x0 - need) / gaps, 12.f, 58.f) : 0;
        float x = (x0 + x1) / 2 - (need + gap * gaps) / 2;
        for (size_t i = a; i < e; ++i) {
            const float q = s.field[i], w = width(cells[i]), wave = 4 * q * (1 - q);
            if (q > 0.004f) {
                const float ly = lineAt(x + w / 2), yv = ly + 22, yl = ly + 40.5f;
                // short light on the line while a field settles
                g.alpha = keep; g.emit = 0.8f;
                const Col c = rgb(0xFFF1E0, 0.8f * wave);
                if (trace) g.line(x - 16, lineAt(x - 16), x + w + 16, lineAt(x + w + 16), g.lin(x - 16, 0, x + w + 16, 0, {{0, op(c, 0)}, {0.5f, c}, {1, op(c, 0)}}), g.px());
                g.alpha = keep * smooth(0.05f, 0.95f, q);
                g.emit = 0.6f * wave + (cells[i].hot ? 0.35f : 0);
                g.text(cells[i].v, val, x, yv + 9 * (1 - q), cells[i].hot ? pal::orange : pal::white, LEFT, cells[i].cap);
                g.emit = 0;
                g.text(cells[i].l, lab, x, yl + 5 * (1 - q), soft);
            }
            x += w + gap;
        }
    };
    if (s.split) { row(0, half, 40, 590 - inset); row(half, cells.size(), 972 + inset, 1496); }
    else row(0, cells.size(), 60, kDesignW - 60);
    g.alpha = keep; g.emit = 0;
}
