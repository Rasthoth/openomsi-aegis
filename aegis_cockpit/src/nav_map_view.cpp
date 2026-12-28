#include "nav_map_view.h"
#include <algorithm>

namespace {
constexpr float PI = 3.14159265f;
struct V { float x, y; };                            // relative to the bus: right, forward (m)
// world -> bus: subtract the origin in double first, then float
struct Frame {
    double ex, ey; float s, c;
    explicit Frame(const CockpitFrame& f) : ex(f.ex), ey(f.ey), s(std::sin(f.hdg * PI / 180)), c(std::cos(f.hdg * PI / 180)) {}
    V operator()(double x, double y) const { const float dx = (float)(x - ex), dy = (float)(y - ey); return {dx * c - dy * s, dx * s + dy * c}; }
};
// clip a line to [yn, yf]
bool clip(V& a, V& b, float yn, float yf) {
    if ((a.y < yn && b.y < yn) || (a.y > yf && b.y > yf)) return false;
    auto cut = [](V& p, const V& q, float y) { const float t = (y - p.y) / (q.y - p.y); p = {p.x + (q.x - p.x) * t, y}; };
    if (a.y < yn) cut(a, b, yn); else if (a.y > yf) cut(a, b, yf);
    if (b.y < yn) cut(b, a, yn); else if (b.y > yf) cut(b, a, yf);
    return true;
}
// brush that fades to the edges and the horizon, no extra layer
ID2D1Brush* veil(Gfx& g, const NavLayout& l, Col c) {
    return g.rad(l.cam.cx, l.cam.ey, l.fadeX, l.fadeY, {{0, c}, {0.42f, op(c, 0.94f)}, {0.68f, op(c, 0.62f)}, {0.86f, op(c, 0.22f)}, {1, op(c, 0)}});
}
}

// route line as a ribbon
void NavMapView::ribbon(Gfx& g, const CockpitFrame& f, const NavLayout& l, bool lead, double from, double to, float reach, Col c, float glow) {
    const omsi::Route& r = *f.nav.route;
    from = std::max(0.0, from); to = std::min(to, r.length());
    if ((to - from < 1 && !lead) || r.p.size() < 2) return;
    const Frame rel(f);
    const NavCamera& k = l.cam;
    const float yn = (k.ey - k.hor) * k.dist / (l.y1 + 6 - k.hor) - k.dist;
    std::vector<V> v;
    auto flush = [&] {
        if (v.size() > 1) {
            Com<ID2D1PathGeometry> path; Com<ID2D1GeometrySink> s;
            if (SUCCEEDED(g.fac->CreatePathGeometry(&path)) && SUCCEEDED(path->Open(&s))) {
                s->SetFillMode(D2D1_FILL_MODE_WINDING);
                std::vector<D2D1_POINT_2F> L, R;
                for (size_t i = 0; i < v.size(); ++i) {
                    const V a = v[i ? i - 1 : 0], b = v[i + 1 < v.size() ? i + 1 : i];
                    const float dx = b.x - a.x, dy = b.y - a.y, n = std::max(std::hypot(dx, dy), 1e-3f);
                    const float w = std::max(l.routeW / 2, 0.8f / k.per(v[i].y));   // at least 1.6 units wide far away
                    const float ox = dy / n * w, oy = -dx / n * w;
                    L.push_back(k.at(v[i].x - ox, std::max(v[i].y - oy, yn))); R.push_back(k.at(v[i].x + ox, std::max(v[i].y + oy, yn)));
                }
                s->BeginFigure(L[0], D2D1_FIGURE_BEGIN_FILLED);
                s->AddLines(L.data() + 1, (UINT32)L.size() - 1);
                std::reverse(R.begin(), R.end());
                s->AddLines(R.data(), (UINT32)R.size());
                s->EndFigure(D2D1_FIGURE_END_CLOSED);
                if (SUCCEEDED(s->Close())) {
                    g.emit = glow;
                    ID2D1Brush* b = veil(g, l, c);
                    g.fill(path.Get(), b);
                    if (!g.light) g.stroke(path.Get(), b, 0.7f);   // so far parts going sideways dont vanish
                    g.emit = 0;
                }
            }
        }
        v.clear();
    };
    auto add = [&](V q) { if (v.empty() || std::hypot(q.x - v.back().x, q.y - v.back().y) > 0.25f) v.push_back(q); };
    // add a point, skip what is out of view, stop when reach is used up
    V prev{};
    float run = 0;
    bool have = false;
    auto step = [&](omsi::Pt w, bool gap) {
        V cur = rel(w.x, w.y);
        if (!have) { prev = cur; have = true; return true; }
        const float len = std::hypot(cur.x - prev.x, cur.y - prev.y);
        const bool end = run + len >= reach;
        if (end && len > 1e-4f) { const float t = (reach - run) / len; cur = {prev.x + (cur.x - prev.x) * t, prev.y + (cur.y - prev.y) * t}; }
        run += len;
        V p = prev, q = cur;
        if (gap || !clip(p, q, yn, l.reach)) flush();
        else {
            if (v.empty() || std::hypot(p.x - v.back().x, p.y - v.back().y) > 0.5f) { flush(); add(p); }
            add(q);
        }
        prev = cur;
        return !end;
    };
    bool more = true;
    if (lead) for (auto& q : f.nav.lead) if (more) more = step(q, false);
    if (more && to - from >= 1) step(r.pos(from), false);
    for (size_t i = r.at(from) + 1; more && to - from >= 1 && i < r.p.size(); ++i) {
        const bool last = r.p[i].s >= to;
        more = step(last ? r.pos(to) : omsi::Pt{r.p[i].x, r.p[i].y}, r.p[i].brk);
        if (last) break;
    }
    flush();
}

// draw the whole map view
bool NavMapView::draw(Gfx& g, const CockpitFrame& f, const NavLayout& l) {
    if (!f.hasEgo) return false;
    const omsi::NavState& n = f.nav;
    const NavCamera& k = l.cam;
    const Frame rel(f);
    const float yn = (k.ey - k.hor) * k.dist / (l.y1 + 6 - k.hor) - k.dist, slope = 1 / (k.scale * k.dist) * l.fadeX;
    g.dc->PushAxisAlignedClip({l.x0, l.y0, l.x1, l.y1}, D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);
    if (l.mask) g.dc->PushLayer(D2D1::LayerParameters(D2D1::InfiniteRect(), l.mask), nullptr);
    auto wide = [&](float y) { return k.depth(y) * slope; };       // visible half width at this distance (m)

    if (n.ready() && !g.light) {
        lines = culled = 0;
        // two widths, far roads step back
        Com<ID2D1PathGeometry> path[2]; Com<ID2D1GeometrySink> s[2];
        bool ok = true;
        for (int i = 0; i < 2; ++i) ok = ok && SUCCEEDED(g.fac->CreatePathGeometry(&path[i])) && SUCCEEDED(path[i]->Open(&s[i]));
        for (auto& t : *n.w.roads) {
            if (!ok) break;
            const double ox = t->ox, oy = t->oy;
            for (auto& q : t->lines) {
                const V m = rel(ox + q.x, oy + q.y);
                if (m.y + q.r < yn || m.y - q.r > l.reach || std::fabs(m.x) - q.r > wide(m.y + q.r)) { ++culled; continue; }
                ++lines;
                V a = rel(ox + t->pts[q.first].x, oy + t->pts[q.first].y);
                D2D1_POINT_2F pen{-1e9f, 0};
                int fig = -1;
                for (uint32_t i = 1; i < q.count; ++i) {
                    const V b = rel(ox + t->pts[q.first + i].x, oy + t->pts[q.first + i].y);
                    V u = a, w = b;
                    a = b;
                    if (!clip(u, w, yn, l.reach)) continue;
                    const int z = std::min(u.y, w.y) > 70;
                    const D2D1_POINT_2F p = k.at(u.x, u.y), r = k.at(w.x, w.y);
                    if (fig != z || std::fabs(p.x - pen.x) + std::fabs(p.y - pen.y) > 0.05f) { if (fig >= 0) s[fig]->EndFigure(D2D1_FIGURE_END_OPEN); s[z]->BeginFigure(p, D2D1_FIGURE_BEGIN_HOLLOW); fig = z; }
                    s[z]->AddLine(r);
                    pen = r;
                }
                if (fig >= 0) s[fig]->EndFigure(D2D1_FIGURE_END_OPEN);
            }
        }
        for (int i = 0; i < 2; ++i) if (s[i] && SUCCEEDED(s[i]->Close())) g.stroke(path[i].Get(), veil(g, l, op(l.col.road, i ? 0.62f : 1)), i ? 0.7f : 1.05f);
    }
    // the lane line we crossed lights up next to the bus
    for (int i = 0; i < 2; ++i) if (f.lit.lane[i] > 0.02f) {
        const float x = i ? 1.75f : -1.75f;
        const auto a = k.at(x, 0), b = k.at(x, 48);
        g.emit = 0.7f * f.lit.lane[i];
        g.line(a.x, a.y, b.x, b.y, g.lin(a.x, a.y, b.x, b.y, {{0, op(rgb(0xFFB340), f.lit.lane[i])}, {1, rgb(0xFFB340, 0)}}), 1.7f);
        g.emit = 0;
    }
    if (n.route) {
        const omsi::Route& r = *n.route;
        // line always starts at the bus and is redrawn forward when the route changes
        const float grow = 1 - std::pow(1 - sat(n.fresh / 1.6f), 3.f), reach = l.reach * 1.5f * std::max(grow, 0.02f);
        if (n.onRoute) ribbon(g, f, l, true, n.leadTo, n.leadTo + l.reach * 1.5, reach, l.col.route, 0.60f);
        else if (n.guess) ribbon(g, f, l, true, n.leadTo, n.leadTo + l.reach * 1.5, reach, l.col.routeOff, 0.25f);
        else {
            // new path is being calculated: show nearby route parts dimmed
            double a = -1, b = 0;
            for (size_t i = 0; i < r.p.size(); ++i) {
                const V q = rel(r.p[i].x, r.p[i].y);
                const bool in = q.y > yn - 60 && q.y < l.reach && std::fabs(q.x) < wide(std::max(q.y, 0.f)) + 60;
                if (in) { if (a < 0) a = r.p[i ? i - 1 : 0].s; b = r.p[i].s; }
                if ((!in || i + 1 == r.p.size()) && a >= 0) { ribbon(g, f, l, false, a, b, 1e9f, l.col.routeOff, 0.25f); a = -1; }
            }
        }
        // stops: next one clear, others small
        bool first = true;
        for (auto& p : r.stops) {
            if (n.onRoute && p.s < n.s - 4) continue;
            if (n.onRoute && p.s > n.s + l.reach * 1.5) break;
            const V q = rel(p.x, p.y);
            const bool next = n.onRoute && first;
            first = false;
            if (q.y < yn || q.y > l.reach) continue;
            const auto c = k.at(q.x, q.y);
            const float u = std::hypot((c.x - k.cx) / l.fadeX, (c.y - k.ey) / l.fadeY), a = 1 - smooth(0.62f, 0.95f, u);
            if (a < 0.02f) continue;
            const float w = std::clamp(k.per(q.y) * 1.15f, 1.5f, 4.6f) * (next ? 1.f : 0.72f), flat = std::clamp((k.ey - k.hor) * k.dist / (k.depth(q.y) * k.depth(q.y)) / k.per(q.y) * 1.6f, 0.45f, 0.85f);
            g.emit = next ? 0.45f * a : 0;
            g.oval(c.x, c.y, w, w * flat, op(l.col.stop, a * (next ? 1 : 0.8f)));
            g.emit = 0;
            if (w > 2.2f) g.oval(c.x, c.y, w * 0.46f, w * flat * 0.46f, op(l.col.route, a));
        }
    }
    // traffic at real positions
    for (auto& v : f.cars) {
        if (v.ry < yn - v.l || v.ry > 230 || std::fabs(v.rx) > wide(v.ry) + 6) continue;
        const float so = std::sin(v.rh), co = std::cos(v.rh), H = v.l / 2, W = v.w / 2;
        const float px[4] = {-W, W, W, -W}, py[4] = {H, H, -H, -H};
        D2D1_POINT_2F q[4];
        for (int i = 0; i < 4; ++i) q[i] = k.at(v.rx + px[i] * co + py[i] * so, v.ry - px[i] * so + py[i] * co);
        const float mx = (q[0].x + q[2].x) / 2, my = (q[0].y + q[2].y) / 2, u = std::hypot((mx - k.cx) / l.fadeX, (std::min(my, k.ey) - k.ey) / l.fadeY);
        const float a = v.a * (1 - smooth(0.60f, 0.92f, u)) * (1 - smooth(l.y1 - 14, l.y1, my));
        if (a < 0.02f) continue;
        g.poly(q, 4, op(v.bus ? l.col.bus : l.col.car, a));
        if (v.brake) { g.emit = 0.9f; g.line(q[2].x, q[2].y, q[3].x, q[3].y, op(l.col.brake, a), 1.3f); g.emit = 0; }
    }
    if (l.mask) g.dc->PopLayer();
    g.dc->PopAxisAlignedClip();
    // our arrow
    const float yaw = std::clamp(f.yawRate * 0.010f, -0.38f, 0.38f), sn = std::sin(yaw), co = std::cos(yaw);
    auto A = [&](float px, float py) { return D2D1_POINT_2F{k.cx + px * co - py * sn, k.ey + px * sn + py * co}; };
    const D2D1_POINT_2F a[4] = {A(0, -10.5f), A(7.2f, 7.5f), A(0, 3.6f), A(-7.2f, 7.5f)}, h[3] = {a[0], a[1], a[2]};
    g.emit = 0.35f;
    g.poly(a, 4, l.col.self);
    g.emit = 0;
    g.poly(h, 3, l.col.selfShade);
    return n.ready();
}

// arrow in a 24x24 box: comes from below, bends, open head
void NavMapView::arrow(Gfx& g, const omsi::NavState& n, float x, float y, float size, Col c) {
    const float k = size / 24, w = std::max(1.6f, size * 0.085f);
    auto P = [&](float a, float b) { return D2D1_POINT_2F{x + a * k, y + b * k}; };
    Com<ID2D1PathGeometry> path; Com<ID2D1GeometrySink> s;
    if (FAILED(g.fac->CreatePathGeometry(&path)) || FAILED(path->Open(&s))) return;
    auto head = [&](float a, float b, float dir) {   // dir: radians, 0 up, + right
        const float sn = std::sin(dir), co = std::cos(dir);
        auto T = [&](float u, float v) { return P(a + u * co - v * sn, b + u * sn + v * co); };
        s->BeginFigure(T(-4.9f, 5.1f), D2D1_FIGURE_BEGIN_HOLLOW); s->AddLine(P(a, b)); s->AddLine(T(4.9f, 5.1f)); s->EndFigure(D2D1_FIGURE_END_OPEN);
    };
    const float side = n.angle < 0 ? -1.f : 1.f;
    if (!n.onRoute) {                                // direction back to the route
        const float sn = std::sin(n.backDir), co = std::cos(n.backDir);
        s->BeginFigure(P(-9 * sn, 9 * co), D2D1_FIGURE_BEGIN_HOLLOW); s->AddLine(P(9.5f * sn, -9.5f * co)); s->EndFigure(D2D1_FIGURE_END_OPEN);
        head(9.5f * sn, -9.5f * co, n.backDir);
    } else if (n.kind == omsi::Turn::Round) {
        const bool lht = n.w.map && n.w.map->lht;
        const float R = 5.4f, a = std::clamp(n.angle, -170.f, 170.f) * PI / 180, sn = std::sin(a), co = std::cos(a);
        g.ring(x, y - 1.5f * k, R * k, op(c, 0.38f), w * 0.8f);
        // from below, around the ring (counter clockwise), arrow at the exit
        s->BeginFigure(P(0, 11), D2D1_FIGURE_BEGIN_HOLLOW); s->AddLine(P(0, R - 1.5f));
        const float sweep = lht ? a + PI : PI - a;
        s->AddArc({P(R * sn, -1.5f - R * co), {R * k, R * k}, 0, lht ? D2D1_SWEEP_DIRECTION_CLOCKWISE : D2D1_SWEEP_DIRECTION_COUNTER_CLOCKWISE, sweep > PI ? D2D1_ARC_SIZE_LARGE : D2D1_ARC_SIZE_SMALL});
        s->AddLine(P((R + 6) * sn, -1.5f - (R + 6) * co)); s->EndFigure(D2D1_FIGURE_END_OPEN);
        head((R + 6) * sn, -1.5f - (R + 6) * co, a);
    } else if (n.kind == omsi::Turn::Back) {
        s->BeginFigure(P(-5 * side, 11), D2D1_FIGURE_BEGIN_HOLLOW); s->AddLine(P(-5 * side, -4));
        s->AddArc({P(5 * side, -4), {5 * k, 5 * k}, 0, side > 0 ? D2D1_SWEEP_DIRECTION_CLOCKWISE : D2D1_SWEEP_DIRECTION_COUNTER_CLOCKWISE, D2D1_ARC_SIZE_SMALL});
        s->AddLine(P(5 * side, 6)); s->EndFigure(D2D1_FIGURE_END_OPEN);
        head(5 * side, 6, PI);
    } else if (n.kind == omsi::Turn::Turn) {
        const float a = std::clamp(n.angle, -140.f, 140.f) * PI / 180, sn = std::sin(a), co = std::cos(a), bx = -4.5f * std::sin(std::fabs(a)) * side;   // stem moves to the other side of the turn
        const float jy = 0.5f - 2 * co, tx = bx + 12 * sn, ty = jy - 11 * co;
        y -= (11 + ty - 4.9f * std::fabs(sn)) / 2 * k;           // optical center
        s->BeginFigure(P(bx, 11), D2D1_FIGURE_BEGIN_HOLLOW); s->AddLine(P(bx, jy + 4.5f));
        s->AddQuadraticBezier({P(bx, jy), P(bx + 4.5f * sn, jy - 4.5f * co)});
        s->AddLine(P(tx, ty)); s->EndFigure(D2D1_FIGURE_END_OPEN);
        head(tx, ty, a);
    } else {
        s->BeginFigure(P(0, 11), D2D1_FIGURE_BEGIN_HOLLOW); s->AddLine(P(0, -10)); s->EndFigure(D2D1_FIGURE_END_OPEN);
        head(0, -10, 0);
    }
    if (SUCCEEDED(s->Close())) g.stroke(path.Get(), c, w);
}
