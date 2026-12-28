#include "gfx.h"
#include "state.h"
#include <algorithm>
#include <cmath>
#include <cstdlib>
#include <cstring>

#define TRY(x) do { HRESULT hr_ = (x); if (FAILED(hr_)) { g_log.line("ERROR 0x%08lx: %s", (unsigned long)hr_, #x); return hr_; } } while (0)
static D2D1_COLOR_F d2(Col c) { return {c.r, c.g, c.b, c.a}; }

// create brushes and find the font
HRESULT Gfx::init(ID2D1Factory1* f, ID2D1DeviceContext* d, IDWriteFactory* dw) {
    release();
    fac = f; dc = d; dw_ = dw;
    TRY(dc->CreateSolidColorBrush(D2D1::ColorF(1, 1, 1, 1), &br_));
    auto sp = D2D1::StrokeStyleProperties(D2D1_CAP_STYLE_ROUND, D2D1_CAP_STYLE_ROUND, D2D1_CAP_STYLE_ROUND, D2D1_LINE_JOIN_ROUND);
    TRY(((ID2D1Factory*)fac)->CreateStrokeStyle(&sp, nullptr, 0, &round_));
    // Bahnschrift (DIN 1451, road sign font), else Segoe UI
    Com<IDWriteFontCollection> fc;
    TRY(dw_->GetSystemFontCollection(&fc));
    for (const wchar_t* n : {L"Bahnschrift", L"Segoe UI"}) {
        UINT32 i; BOOL ok = FALSE;
        if (FAILED(fc->FindFamilyName(n, &i, &ok)) || !ok) continue;
        family_ = n;
        Com<IDWriteFontFamily> ff; Com<IDWriteFont> ft;
        if (SUCCEEDED(fc->GetFontFamily(i, &ff)) && SUCCEEDED(ff->GetFirstMatchingFont(DWRITE_FONT_WEIGHT_SEMI_BOLD, DWRITE_FONT_STRETCH_NORMAL, DWRITE_FONT_STYLE_NORMAL, &ft))) {
            DWRITE_FONT_METRICS m{};
            ft->GetMetrics(&m);
            if (m.designUnitsPerEm && m.capHeight) capRatio_ = (float)m.capHeight / m.designUnitsPerEm;
        }
        break;
    }
    return S_OK;
}

void Gfx::release() {
    paths_.clear(); texts_.clear(); formats_.clear(); stops_.clear();
    lb_.Reset(); rb_.Reset(); br_.Reset(); round_.Reset(); dw_.Reset();
    dc = nullptr; fac = nullptr;
}

// start a frame
void Gfx::begin(const D2D1_MATRIX_3X2_F& b) {
    base_ = b;
    k_ = std::sqrt(std::fabs(b._11 * b._22 - b._12 * b._21));
    alpha = 1; tone = 1; emit = 0;
    dc->SetTransform(b);
    ++frame_;
    if (texts_.size() > 900)                           // old layouts of numbers that changed
        for (auto i = texts_.begin(); i != texts_.end();) i = frame_ - i->second.used > 240 ? texts_.erase(i) : std::next(i);
    if (stops_.size() > 700) stops_.clear();
}
void Gfx::push(const D2D1_MATRIX_3X2_F& l) { dc->SetTransform(*D2D1::Matrix3x2F::ReinterpretBaseType(&l) * *D2D1::Matrix3x2F::ReinterpretBaseType(&base_)); }
void Gfx::pop() { dc->SetTransform(base_); }

// ---- paths ----
Com<ID2D1PathGeometry> Gfx::build(const std::string& s) {
    Com<ID2D1PathGeometry> g; Com<ID2D1GeometrySink> k;
    if (FAILED(fac->CreatePathGeometry(g.GetAddressOf())) || FAILED(g->Open(&k))) return g;
    const char* p = s.c_str();
    char cmd = 0;
    bool open = false;
    float x = 0, y = 0;
    auto num = [&] { while (*p == ' ' || *p == ',') ++p; char* e; float v = std::strtof(p, &e); if (e == p) ++p; else p = e; return v; };
    for (;;) {
        while (*p == ' ' || *p == ',') ++p;
        if (!*p) break;
        if ((*p >= 'A' && *p <= 'Z') || (*p >= 'a' && *p <= 'z')) cmd = *p++;
        switch (cmd) {
        case 'M':
            if (open) k->EndFigure(D2D1_FIGURE_END_OPEN);
            x = num(); y = num();
            k->BeginFigure({x, y}, D2D1_FIGURE_BEGIN_FILLED);
            open = true; cmd = 'L';
            break;
        case 'L': x = num(); y = num(); k->AddLine({x, y}); break;
        case 'H': x = num(); k->AddLine({x, y}); break;
        case 'V': y = num(); k->AddLine({x, y}); break;
        case 'C': { float a = num(), b = num(), c = num(), d = num(); x = num(); y = num(); k->AddBezier({{a, b}, {c, d}, {x, y}}); break; }
        case 'Q': { float a = num(), b = num(); x = num(); y = num(); k->AddQuadraticBezier({{a, b}, {x, y}}); break; }
        case 'A': {
            float rx = num(), ry = num(), rot = num(); bool big = num() != 0, cw = num() != 0; x = num(); y = num();
            k->AddArc({{x, y}, {rx, ry}, rot, cw ? D2D1_SWEEP_DIRECTION_CLOCKWISE : D2D1_SWEEP_DIRECTION_COUNTER_CLOCKWISE, big ? D2D1_ARC_SIZE_LARGE : D2D1_ARC_SIZE_SMALL});
            break;
        }
        case 'Z': if (open) k->EndFigure(D2D1_FIGURE_END_CLOSED); open = false; cmd = 0; break;
        default: ++p;
        }
    }
    if (open) k->EndFigure(D2D1_FIGURE_END_OPEN);
    k->Close();
    return g;
}
// cached path from svg text
ID2D1Geometry* Gfx::path(const char* svg) {
    auto& g = paths_[svg];
    if (!g) g = build(svg);
    return g.Get();
}

// ---- brushes ----
ID2D1SolidColorBrush* Gfx::solid(Col c) { br_->SetColor(d2(op(toned(c), lum()))); return br_.Get(); }
// cached gradient
ID2D1GradientStopCollection* Gfx::stops(std::initializer_list<Stop> s) {
    // colors rounded to 1/255 so slow fades dont blow up the cache
    std::string key;
    D2D1_GRADIENT_STOP g[12]; UINT32 n = 0;
    for (auto& i : s) {
        if (n == 12) break;
        const Col k = toned(i.c);
        const float v[5] = {i.p, k.r, k.g, k.b, k.a};
        float q[5];
        for (int j = 0; j < 5; ++j) { int z = (int)std::lround(sat(v[j]) * 255); key += (char)z; q[j] = z / 255.f; }
        g[n++] = {i.p, {q[1], q[2], q[3], q[4]}};
    }
    auto& c = stops_[key];
    if (!c) ((ID2D1RenderTarget*)dc)->CreateGradientStopCollection(g, n, D2D1_GAMMA_2_2, D2D1_EXTEND_MODE_CLAMP, &c);
    return c.Get();
}
// linear gradient
ID2D1Brush* Gfx::lin(float x0, float y0, float x1, float y1, std::initializer_list<Stop> s) {
    lb_.Reset();
    dc->CreateLinearGradientBrush(D2D1::LinearGradientBrushProperties({x0, y0}, {x1, y1}), D2D1::BrushProperties(lum()), stops(s), &lb_);
    return lb_.Get();
}
// radial gradient
ID2D1Brush* Gfx::rad(float x, float y, float rx, float ry, std::initializer_list<Stop> s) {
    rb_.Reset();
    dc->CreateRadialGradientBrush(D2D1::RadialGradientBrushProperties({x, y}, {0, 0}, rx, ry), D2D1::BrushProperties(lum()), stops(s), &rb_);
    return rb_.Get();
}

// ---- shapes ----
void Gfx::fill(ID2D1Geometry* g, Col c) { if (g && !off()) dc->FillGeometry(g, solid(c)); }
void Gfx::fill(ID2D1Geometry* g, ID2D1Brush* b) { if (g && b && !off()) dc->FillGeometry(g, b); }
void Gfx::stroke(ID2D1Geometry* g, Col c, float w) { if (g && !off()) dc->DrawGeometry(g, solid(c), w, round_.Get()); }
void Gfx::stroke(ID2D1Geometry* g, ID2D1Brush* b, float w) { if (g && b && !off()) dc->DrawGeometry(g, b, w, round_.Get()); }
void Gfx::rect(float a, float b, float c, float d, Col q) { if (!off()) dc->FillRectangle({a, b, c, d}, solid(q)); }
void Gfx::rr(float a, float b, float c, float d, float r, Col q) { if (!off()) dc->FillRoundedRectangle({{a, b, c, d}, r, r}, solid(q)); }
void Gfx::rr(float a, float b, float c, float d, float r, ID2D1Brush* q) { if (q && !off()) dc->FillRoundedRectangle({{a, b, c, d}, r, r}, q); }
void Gfx::rrLine(float a, float b, float c, float d, float r, Col q, float w) { if (!off()) dc->DrawRoundedRectangle({{a, b, c, d}, r, r}, solid(q), w); }
void Gfx::line(float a, float b, float c, float d, Col q, float w) { if (!off()) dc->DrawLine({a, b}, {c, d}, solid(q), w, round_.Get()); }
void Gfx::line(float a, float b, float c, float d, ID2D1Brush* q, float w) { if (q && !off()) dc->DrawLine({a, b}, {c, d}, q, w, round_.Get()); }
void Gfx::disc(float x, float y, float r, Col c) { if (!off()) dc->FillEllipse({{x, y}, r, r}, solid(c)); }
void Gfx::oval(float x, float y, float rx, float ry, Col c) { if (!off()) dc->FillEllipse({{x, y}, rx, ry}, solid(c)); }
void Gfx::ring(float x, float y, float r, Col c, float w) { if (!off()) dc->DrawEllipse({{x, y}, r, r}, solid(c), w); }
// filled polygon
void Gfx::poly(const D2D1_POINT_2F* p, int n, Col c) {
    Com<ID2D1PathGeometry> g; Com<ID2D1GeometrySink> s;
    if (off() || n < 3 || FAILED(fac->CreatePathGeometry(g.GetAddressOf())) || FAILED(g->Open(&s))) return;
    s->BeginFigure(p[0], D2D1_FIGURE_BEGIN_FILLED);
    s->AddLines(p + 1, n - 1);
    s->EndFigure(D2D1_FIGURE_END_CLOSED);
    if (SUCCEEDED(s->Close())) dc->FillGeometry(g.Get(), solid(c));
}
// soft round light
void Gfx::glow(float x, float y, float rx, float ry, Col c) {
    if (off() || c.a * alpha < 0.004f) return;
    if (auto* b = rad(x, y, rx, ry, {{0, c}, {0.35f, op(c, 0.52f)}, {0.7f, op(c, 0.13f)}, {1, op(c, 0)}}))
        dc->FillEllipse({{x, y}, rx, ry}, b);
}
// draw an icon
void Gfx::icon(const Icon& i, float cx, float cy, float size, Col c, float w) {
    if (off()) return;
    const float s = size / 24;
    D2D1_MATRIX_3X2_F old;
    dc->GetTransform(&old);
    auto m = D2D1::Matrix3x2F::ReinterpretBaseType(&old);
    auto pass = [&](Col q) {
        dc->SetTransform(D2D1::Matrix3x2F(s, 0, 0, s, cx - 12 * s, cy - 12 * s) * *m);
        if (i.fill) fill(path(i.fill), q);
        if (i.line) stroke(path(i.line), q, w / s * (size < 17 ? 0.88f : 1));
    };
    pass(c);
    dc->SetTransform(old);
}

// ---- text ----
Gfx::Txt* Gfx::layout(const std::string& s, Font f, float maxW) {
    const int fk = (int)std::lround(f.size * 4) * 10000 + f.weight * 2 + f.narrow;
    std::string key((const char*)&fk, sizeof fk);
    const int mw = (int)std::lround(maxW);
    key.append((const char*)&mw, sizeof mw);
    key += s;
    auto it = texts_.find(key);
    if (it != texts_.end()) { it->second.used = frame_; return &it->second; }
    auto& tf = formats_[fk];
    if (!tf) {
        if (FAILED(dw_->CreateTextFormat(family_.c_str(), nullptr, (DWRITE_FONT_WEIGHT)f.weight, DWRITE_FONT_STYLE_NORMAL,
                                         f.narrow ? DWRITE_FONT_STRETCH_SEMI_CONDENSED : DWRITE_FONT_STRETCH_NORMAL, f.size, L"tr-TR", &tf))) return nullptr;
        tf->SetWordWrapping(DWRITE_WORD_WRAPPING_NO_WRAP);
    }
    const std::wstring w = toWide(s);
    Txt t;
    if (FAILED(dw_->CreateTextLayout(w.c_str(), (UINT32)w.size(), tf.Get(), maxW > 0 ? maxW : 4000, 400, &t.l))) return nullptr;
    // equal width digits so changing numbers dont jump
    Com<IDWriteTypography> ty;
    if (SUCCEEDED(dw_->CreateTypography(&ty))) {
        ty->AddFontFeature({DWRITE_FONT_FEATURE_TAG_TABULAR_FIGURES, 1});
        ty->AddFontFeature({DWRITE_FONT_FEATURE_TAG_KERNING, 1});
        t.l->SetTypography(ty.Get(), {0, (UINT32)w.size()});
    }
    if (maxW > 0) {
        Com<IDWriteInlineObject> el;
        DWRITE_TRIMMING tr{DWRITE_TRIMMING_GRANULARITY_CHARACTER, 0, 0};
        if (SUCCEEDED(dw_->CreateEllipsisTrimmingSign(tf.Get(), &el))) t.l->SetTrimming(&tr, el.Get());
    }
    DWRITE_TEXT_METRICS m{};
    t.l->GetMetrics(&m);
    DWRITE_LINE_METRICS lm{}; UINT32 n = 0;
    t.l->GetLineMetrics(&lm, 1, &n);
    t.w = m.widthIncludingTrailingWhitespace;
    if (maxW > 0 && t.w > maxW) t.w = maxW;
    t.cap = lm.baseline - capRatio_ * f.size * 0.5f;   // layout top to the middle of the capital letters
    t.used = frame_;
    return &(texts_[key] = std::move(t));
}
float Gfx::width(const std::string& s, Font f, float maxW) { auto* t = layout(s, f, maxW); return t ? t->w : 0; }
float Gfx::text(const std::string& s, Font f, float x, float cy, Col c, Align al, float maxW) {
    if (s.empty()) return 0;
    auto* t = layout(s, f, maxW);
    if (!t) return 0;
    if (off() || c.a * lum() < 0.004f) return t->w;
    const float x0 = al == LEFT ? x : al == RIGHT ? x - t->w : x - t->w * 0.5f, y0 = cy - t->cap;
    dc->DrawTextLayout({x0, y0}, t->l.Get(), solid(c));
    return t->w;
}
