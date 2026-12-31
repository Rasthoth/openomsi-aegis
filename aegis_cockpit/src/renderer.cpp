#include "renderer.h"
#include <d2d1effects.h>
#include <algorithm>
#include <cstring>

#define TRY(x) do { HRESULT hr_ = (x); if (FAILED(hr_)) { \
    g_log.line("ERROR 0x%08lx: %s", (unsigned long)hr_, #x); return hr_; } } while (0)

// create device, swapchain and layers
HRESULT Renderer::init(HWND hwnd, int w, int h) {
    release();
    w_ = w; h_ = h;
    // the default adapter drives the screen, so the game gpu gets no extra load
    TRY(D3D11CreateDevice(nullptr, D3D_DRIVER_TYPE_HARDWARE, nullptr, D3D11_CREATE_DEVICE_BGRA_SUPPORT,
                          nullptr, 0, D3D11_SDK_VERSION, &d3d_, nullptr, &ctx_));
    Com<IDXGIDevice1> xd;
    Com<IDXGIAdapter> ad;
    Com<IDXGIFactory2> xf;
    TRY(d3d_.As(&xd));
    xd->SetMaximumFrameLatency(1);
    TRY(xd->GetAdapter(&ad));
    TRY(ad->GetParent(IID_PPV_ARGS(&xf)));
    DXGI_ADAPTER_DESC de{};
    ad->GetDesc(&de);
    gpu_ = de.Description;

    DXGI_SWAP_CHAIN_DESC1 s{};
    s.Width = w; s.Height = h;
    s.Format = DXGI_FORMAT_B8G8R8A8_UNORM;
    s.SampleDesc.Count = 1;
    s.BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT;
    s.BufferCount = 2;
    s.SwapEffect = DXGI_SWAP_EFFECT_FLIP_SEQUENTIAL;
    s.AlphaMode = DXGI_ALPHA_MODE_PREMULTIPLIED;
    TRY(xf->CreateSwapChainForComposition(d3d_.Get(), &s, nullptr, &sc_));

    D2D1_FACTORY_OPTIONS o{};
    TRY(D2D1CreateFactory(D2D1_FACTORY_TYPE_SINGLE_THREADED, __uuidof(ID2D1Factory1), &o, (void**)d2f_.GetAddressOf()));
    TRY(d2f_->CreateDevice(xd.Get(), &d2d_));
    TRY(d2d_->CreateDeviceContext(D2D1_DEVICE_CONTEXT_OPTIONS_NONE, &dc_));
    dc_->SetUnitMode(D2D1_UNIT_MODE_PIXELS);
    // ClearType gives color fringes on transparent
    dc_->SetTextAntialiasMode(D2D1_TEXT_ANTIALIAS_MODE_GRAYSCALE);
    TRY(DWriteCreateFactory(DWRITE_FACTORY_TYPE_SHARED, __uuidof(IDWriteFactory), (IUnknown**)dw_.GetAddressOf()));
    TRY(gfx_.init(d2f_.Get(), dc_.Get(), dw_.Get()));
    for (auto& q : q_) {                             // gpu time queries, skipped if not supported
        const D3D11_QUERY_DESC d{D3D11_QUERY_TIMESTAMP_DISJOINT, 0}, t{D3D11_QUERY_TIMESTAMP, 0};
        if (FAILED(d3d_->CreateQuery(&d, &q.dis)) || FAILED(d3d_->CreateQuery(&t, &q.a)) || FAILED(d3d_->CreateQuery(&t, &q.b))) q.dis.Reset();
        q.busy = false;
    }
    TRY(makeTarget());

    TRY(DCompositionCreateDevice(xd.Get(), IID_PPV_ARGS(&cd_)));
    TRY(cd_->CreateTargetForHwnd(hwnd, TRUE, &ct_));
    TRY(cd_->CreateVisual(&cv_));
    TRY(cv_->SetContent(sc_.Get()));
    TRY(ct_->SetRoot(cv_.Get()));
    TRY(cd_->Commit());
    return S_OK;
}

void Renderer::release() {
    if (dc_) dc_->SetTarget(nullptr);
    if (style_) style_->release();
    gfx_.release();
    for (auto& q : q_) q = {};
    cv_.Reset(); ct_.Reset(); cd_.Reset();
    near_.Reset(); far_.Reset(); bloom_.Reset(); ink_.Reset(); light_.Reset();
    dw_.Reset(); target_.Reset(); dc_.Reset(); d2d_.Reset(); d2f_.Reset();
    sc_.Reset(); ctx_.Reset(); d3d_.Reset();
}

// target for the back buffer
HRESULT Renderer::makeTarget() {
    Com<IDXGISurface> sf;
    TRY(sc_->GetBuffer(0, IID_PPV_ARGS(&sf)));
    auto bp = D2D1::BitmapProperties1(D2D1_BITMAP_OPTIONS_TARGET | D2D1_BITMAP_OPTIONS_CANNOT_DRAW,
                                      D2D1::PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED));
    TRY(dc_->CreateBitmapFromDxgiSurface(sf.Get(), &bp, &target_));
    dc_->SetTarget(target_.Get());
    return makeLayers();
}

// content goes to its own layer first, text shadow and glow are made from blurred copies
HRESULT Renderer::makeLayers() {
    const auto pf = D2D1::PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED);
    const auto bp = D2D1::BitmapProperties1(D2D1_BITMAP_OPTIONS_TARGET, pf);
    ink_.Reset(); light_.Reset();
    TRY(dc_->CreateBitmap({(UINT32)w_, (UINT32)h_}, nullptr, 0, bp, &ink_));
    TRY(dc_->CreateBitmap({(UINT32)(w_ + 1) / 2, (UINT32)(h_ + 1) / 2}, nullptr, 0, bp, &light_));
    if (!near_) {
        TRY(dc_->CreateEffect(CLSID_D2D1Shadow, &near_));
        TRY(dc_->CreateEffect(CLSID_D2D1Shadow, &far_));
        TRY(dc_->CreateEffect(CLSID_D2D1GaussianBlur, &bloom_));
    }
    near_->SetInput(0, ink_.Get()); far_->SetInput(0, ink_.Get()); bloom_->SetInput(0, light_.Get());
    return S_OK;
}

// new window size
HRESULT Renderer::resize(int w, int h) {
    if (!sc_) return E_FAIL;
    w_ = w; h_ = h;
    dc_->SetTarget(nullptr);
    target_.Reset();
    near_->SetInput(0, nullptr); far_->SetInput(0, nullptr); bloom_->SetInput(0, nullptr);
    TRY(sc_->ResizeBuffers(0, w, h, DXGI_FORMAT_UNKNOWN, 0));
    return makeTarget();
}

// start a style change
void Renderer::setStyle(const std::string& name) {
    if (name == (next_.empty() ? style_->name() : next_)) return;
    next_ = name;
    if (swap_ >= 1) swap_ = 0; else if (swap_ > 0.35f) swap_ = 0.35f * (1 - sat((swap_ - 0.35f) / 0.65f));
}
// move the scene
void Renderer::step(const CockpitFrame& f) {
    choreo_.step(f);
    const float dt = last_ < 0 ? 0 : std::clamp(f.now - last_, 0.f, 0.1f);
    last_ = f.now;
    if (swap_ < 1) swap_ = std::min(1.f, swap_ + dt / 1.5f);
    if (!next_.empty() && (swap_ >= 0.35f || !visible())) {
        style_->release();
        style_ = makeStyle(next_);
        next_.clear();
        if (!visible()) swap_ = 1;
    }
}

// paint one frame
HRESULT Renderer::paint(const CockpitFrame& f, const HudView& v, ID2D1Bitmap1* out) {
    // scale that fits the screen, compact shrinks to the bottom center
    const bool top = (alert_ > 0 && !naviOn_) || sign_;
    const float aw = sign_ ? kSignW : kAlertW, ah = sign_ ? kSignH : kAlertH;
    const bool nav = naviOn_;
    const NaviBox nb = navi.box();
    const float k = nav ? w_ / nb.w : top ? std::min(w_ / aw, h_ / ah) : std::min(w_ / kDesignW, h_ / (kDesignH + kDesignTop)) * lerp(1, 0.82f, f.compact);
    const float ox = nav ? -nb.x * k : std::floor((w_ - (top ? aw : kDesignW) * k) / 2 + 0.5f), oy = nav ? -nb.y * k : top ? 0.f : std::floor(h_ - kDesignH * k + 0.5f);
    const auto base = D2D1::Matrix3x2F::Scale(k, k) * D2D1::Matrix3x2F::Translation(ox, oy);
    const D2D1_COLOR_F none = D2D1::ColorF(0, 0, 0, 0);
    const Scene& s = choreo_.scene();
    CockpitFrame c = f;
    c.fade = v.alpha * (next_.empty() ? smooth(0.35f, 1, swap_) : 1 - smooth(0, 0.35f, swap_));
    c.enter = next_.empty() ? smooth(0.35f, 1, swap_) : 1;
    if (top || nav) { c.fade = v.alpha; c.enter = 1; }
    auto content = [&] { if (sign_) drawSign(gfx_, *sign_, c.now, c.fade); else if (nav) navi.draw(gfx_, c); else if (top) drawAlert(gfx_, c, alert_); else style_->draw(gfx_, c, s); };
    dc_->BeginDraw();
    dc_->SetTarget(ink_.Get());
    dc_->Clear(none);
    gfx_.begin(base);
    gfx_.light = false;
    content();
    dc_->SetTarget(light_.Get());
    dc_->SetTransform(D2D1::Matrix3x2F::Identity());
    dc_->Clear(none);
    gfx_.begin(base * D2D1::Matrix3x2F::Scale(0.5f, 0.5f));
    gfx_.light = true;
    content();
    gfx_.light = false;

    dc_->SetTarget(out);
    dc_->SetTransform(D2D1::Matrix3x2F::Identity());
    dc_->Clear(none);
    gfx_.begin(base);
    if (!top && !nav) style_->ambient(gfx_, c, s);
    dc_->SetTransform(D2D1::Matrix3x2F::Identity());
    // after the start only the middle of the window is used, the rest costs nothing then
    const NaviBox np = navi.part();
    if (nav) dc_->PushAxisAlignedClip(D2D1::RectF(std::floor(np.x * k + ox), std::floor(np.y * k + oy), std::ceil((np.x + np.w) * k + ox), std::ceil((np.y + np.h) * k + oy)), D2D1_ANTIALIAS_MODE_ALIASED);
    // clear glass: less ambient shadow, stronger text shadow
    far_->SetValue(D2D1_SHADOW_PROP_BLUR_STANDARD_DEVIATION, 4.6f * k);
    far_->SetValue(D2D1_SHADOW_PROP_COLOR, D2D1::Vector4F(0, 0, 0, 1));
    near_->SetValue(D2D1_SHADOW_PROP_BLUR_STANDARD_DEVIATION, 1.05f * k);
    near_->SetValue(D2D1_SHADOW_PROP_COLOR, D2D1::Vector4F(0, 0, 0, nav ? 0.9f : lerp(0.72f, 0.95f, f.glass)));
    dc_->DrawImage(far_.Get());
    dc_->DrawImage(far_.Get());
    dc_->DrawImage(near_.Get(), D2D1::Point2F(0, std::floor(k * 0.5f + 0.5f)));
    if (nav) dc_->DrawImage(near_.Get());                    // it has no glass behind it, thin lines need more in front of a bright sky
    bloom_->SetValue(D2D1_GAUSSIANBLUR_PROP_STANDARD_DEVIATION, 2.7f * k);
    bloom_->SetValue(D2D1_GAUSSIANBLUR_PROP_BORDER_MODE, D2D1_BORDER_MODE_SOFT);
    dc_->SetTransform(D2D1::Matrix3x2F::Scale(2, 2));
    dc_->DrawImage(bloom_.Get(), D2D1_INTERPOLATION_MODE_LINEAR);
    dc_->DrawImage(bloom_.Get(), D2D1_INTERPOLATION_MODE_LINEAR);
    dc_->SetTransform(D2D1::Matrix3x2F::Identity());
    dc_->DrawImage(ink_.Get());
    if (nav) dc_->PopAxisAlignedClip();
    gfx_.begin(base);
    if (v.diag && !top && !nav) {
        gfx_.alpha = 1;
        std::string s = sfmt("%.0f / %d FPS   \u00b7   CPU %.2f ms   \u00b7   GPU %.2f ms   \u00b7   frame max %.0f ms", v.fps, v.target, v.drawMs, v.gpuMs, v.frameMaxMs);
        if (v.checks) s += sfmt("   \u00b7   HUD diff %u / %u", v.diffs, v.checks);
        const Font fn{10, 400, true};
        const float w = gfx_.width(s, fn);
        gfx_.rr(18, -kDesignTop + 4, 38 + w, -kDesignTop + 20, 4, rgb(0x0C0E10, 0.72f));
        gfx_.text(s, fn, 28, -kDesignTop + 12, rgb(0xC9CFD4));
    }
    dc_->SetTransform(D2D1::Matrix3x2F::Identity());
    return dc_->EndDraw();
}

// read finished gpu timers
void Renderer::collectGpu() {
    for (auto& q : q_) {
        if (!q.busy) continue;
        D3D11_QUERY_DATA_TIMESTAMP_DISJOINT d{};
        UINT64 a = 0, b = 0;
        if (ctx_->GetData(q.dis.Get(), &d, sizeof d, D3D11_ASYNC_GETDATA_DONOTFLUSH) != S_OK) continue;
        if (ctx_->GetData(q.a.Get(), &a, sizeof a, 0) != S_OK || ctx_->GetData(q.b.Get(), &b, sizeof b, 0) != S_OK) continue;
        q.busy = false;
        if (!d.Disjoint && d.Frequency && b >= a) gpuMs_ = (b - a) * 1000.0 / d.Frequency;
    }
}

// paint and present
HRESULT Renderer::draw(const CockpitFrame& f, const HudView& v, double& drawMs) {
    LARGE_INTEGER q0, q1, qf;
    QueryPerformanceFrequency(&qf);
    collectGpu();
    QueryPerformanceCounter(&q0);
    Timer& q = q_[qi_];
    qi_ = (qi_ + 1) % 5;
    const bool time = q.dis && !q.busy;
    if (time) { ctx_->Begin(q.dis.Get()); ctx_->End(q.a.Get()); }
    HRESULT hr = paint(f, v, target_.Get());
    if (time) { ctx_->End(q.b.Get()); ctx_->End(q.dis.Get()); q.busy = true; }
    QueryPerformanceCounter(&q1);
    drawMs = (q1.QuadPart - q0.QuadPart) * 1000.0 / qf.QuadPart;
    if (FAILED(hr)) return hr;
    return sc_->Present(sign_ ? 0 : 1, 0);
}

// paint into a picture
HRESULT Renderer::snapshot(const CockpitFrame& f, const HudView& v, std::vector<uint32_t>& px) {
    const auto pf = D2D1::PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED);
    const D2D1_SIZE_U sz{(UINT32)w_, (UINT32)h_};
    Com<ID2D1Bitmap1> t, c;
    TRY(dc_->CreateBitmap(sz, nullptr, 0, D2D1::BitmapProperties1(D2D1_BITMAP_OPTIONS_TARGET, pf), &t));
    TRY(dc_->CreateBitmap(sz, nullptr, 0, D2D1::BitmapProperties1(D2D1_BITMAP_OPTIONS_CPU_READ | D2D1_BITMAP_OPTIONS_CANNOT_DRAW, pf), &c));
    HRESULT hr = paint(f, v, t.Get());
    dc_->SetTarget(target_.Get());
    TRY(hr);
    TRY(c->CopyFromBitmap(nullptr, t.Get(), nullptr));
    D2D1_MAPPED_RECT m{};
    TRY(c->Map(D2D1_MAP_OPTIONS_READ, &m));
    px.resize((size_t)w_ * h_);
    for (int y = 0; y < h_; ++y) std::memcpy(&px[(size_t)y * w_], m.bits + (size_t)y * m.pitch, (size_t)w_ * 4);
    return c->Unmap();
}
