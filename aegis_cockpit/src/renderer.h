#pragma once
#include "navi.h"
#include "sign_view.h"
#include <d3d11.h>
#include <dcomp.h>
#include <dxgi1_3.h>

// D3D11 -> DXGI (premultiplied alpha) -> Direct2D -> DirectComposition. the style decides what to draw
class Renderer {
public:
    explicit Renderer(const std::string& style = "kubbe") : style_(makeStyle(style)) {}
    HRESULT init(HWND hwnd, int w, int h);
    void    release();
    HRESULT resize(int w, int h);
    // draws and presents. drawMs: cpu time without waiting for vsync
    HRESULT draw(const CockpitFrame& f, const HudView& v, double& drawMs);
    // draws without presenting, returns 32 bit BGRA (premultiplied) pixels
    HRESULT snapshot(const CockpitFrame& f, const HudView& v, std::vector<uint32_t>& px);
    // > 0: draw only this warning (style.h drawAlert) instead of the cockpit
    void    setAlert(int kind) { alert_ = kind; }
    // set: this renderer only draws the big sign, in a window of its own that never waits for the screen
    void    setSign(const SignView* s) { sign_ = s; }
    // true: the navigation (navi.h) is drawn instead of the cockpit
    void    setNavi(bool on) { naviOn_ = on; }
    Navi    navi;
    // moves the scene, called every round even when hidden
    void    step(const CockpitFrame& f);
    // old style fades out, new one comes in. at once if the cockpit is not visible
    void    setStyle(const std::string& name);
    const char* style() const { return style_->name(); }
    bool    visible() const { return choreo_.visible(); }
    bool    busy() const { return naviOn_ ? navi.busy() : choreo_.busy() || swap_ < 1; }
    double  gpuMs() const { return gpuMs_; }           // last gpu time, -1 = none
    const std::wstring& gpu() const { return gpu_; }
private:
    HRESULT makeTarget();
    HRESULT makeLayers();
    HRESULT paint(const CockpitFrame& f, const HudView& v, ID2D1Bitmap1* out);
    void    collectGpu();
    std::unique_ptr<ICockpitStyle> style_;
    Choreo choreo_;
    std::string next_;                                 // style waiting for the change
    int   alert_ = 0;
    const SignView* sign_ = nullptr;
    bool  naviOn_ = false;
    float swap_ = 1, last_ = -1;                       // 0..1 style change: old one fades until 0.35, then the new one appears
    Gfx gfx_;
    Com<ID3D11Device> d3d_;
    Com<ID3D11DeviceContext> ctx_;
    Com<IDXGISwapChain1> sc_;
    Com<ID2D1Factory1> d2f_;
    Com<ID2D1Device> d2d_;
    Com<ID2D1DeviceContext> dc_;
    Com<ID2D1Bitmap1> target_, ink_, light_;           // ink: content, light: glowing parts (half resolution)
    Com<ID2D1Effect> near_, far_, bloom_;
    Com<IDWriteFactory> dw_;
    Com<IDCompositionDevice> cd_;
    Com<IDCompositionTarget> ct_;
    Com<IDCompositionVisual> cv_;
    struct Timer { Com<ID3D11Query> dis, a, b; bool busy = false; } q_[5];
    int qi_ = 0;
    double gpuMs_ = -1;
    std::wstring gpu_;
    int w_ = 0, h_ = 0;
};
