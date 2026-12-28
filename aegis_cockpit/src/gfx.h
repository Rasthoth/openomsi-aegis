// direct2d helpers: design units, cached brushes/paths/text, vector icons
#pragma once
#include "state.h"
#include <d2d1_1.h>
#include <dwrite.h>
#include <wrl/client.h>
#include <cmath>
#include <cstdint>
#include <initializer_list>
#include <string>
#include <unordered_map>
#include <vector>

template <class T> using Com = Microsoft::WRL::ComPtr<T>;

struct Col { float r = 1, g = 1, b = 1, a = 1; };
constexpr Col rgb(uint32_t v, float a = 1) { return {((v >> 16) & 255) / 255.f, ((v >> 8) & 255) / 255.f, (v & 255) / 255.f, a}; }
constexpr Col mix(Col a, Col b, float t) { return {a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, a.a + (b.a - a.a) * t}; }
constexpr Col op(Col c, float a) { return {c.r, c.g, c.b, c.a * a}; }
inline float sat(float v) { return v < 0 ? 0 : v > 1 ? 1 : v; }
inline float smooth(float a, float b, float v) { v = sat((v - a) / (b - a)); return v * v * (3 - 2 * v); }
inline float lerp(float a, float b, float t) { return a + (b - a) * t; }

struct Stop { float p; Col c; };
struct Font { float size; int weight; bool narrow = false; };
enum Align { LEFT, CENTER, RIGHT };

// icon in a 24x24 box: line path + fill path (svg syntax: M L H V C Q A Z)
struct Icon { const char* line; const char* fill; };

// drawing context
class Gfx {
public:
    HRESULT init(ID2D1Factory1* f, ID2D1DeviceContext* dc, IDWriteFactory* dw);
    void release();
    void begin(const D2D1_MATRIX_3X2_F& base);         // design -> pixels
    void push(const D2D1_MATRIX_3X2_F& local);         // local transform (does not stack)
    void pop();
    float px() const { return 1 / k_; }                // 1 screen pixel in design units
    float snap(float v) const { return std::floor(v * k_ + 0.5f) / k_; }

    float alpha = 1;                                   // multiplied into everything
    float tone = 1;                                    // night: colors get darker, not transparent
    float emit = 0;                                    // brightness of this shape in the light pass, 0 = emits no light
    bool  light = false;                               // true: light pass, only things with emit > 0 are drawn

    ID2D1Geometry* path(const char* svg);              // cached by pointer, use constant text only
    Com<ID2D1PathGeometry> build(const std::string& svg);

    void fill(ID2D1Geometry* g, Col c);
    void fill(ID2D1Geometry* g, ID2D1Brush* b);
    void stroke(ID2D1Geometry* g, Col c, float w);
    void stroke(ID2D1Geometry* g, ID2D1Brush* b, float w);
    void rect(float x0, float y0, float x1, float y1, Col c);
    void rr(float x0, float y0, float x1, float y1, float r, Col c);
    void rr(float x0, float y0, float x1, float y1, float r, ID2D1Brush* b);
    void rrLine(float x0, float y0, float x1, float y1, float r, Col c, float w);
    void line(float x0, float y0, float x1, float y1, Col c, float w);
    void line(float x0, float y0, float x1, float y1, ID2D1Brush* b, float w);
    void disc(float x, float y, float r, Col c);
    void oval(float x, float y, float rx, float ry, Col c);
    void ring(float x, float y, float r, Col c, float w);
    void poly(const D2D1_POINT_2F* p, int n, Col c);
    void glow(float x, float y, float rx, float ry, Col c);    // light that fades from the center
    void icon(const Icon& i, float cx, float cy, float size, Col c, float w = 1.7f);

    // the brush is valid until the next lin/rad call, alpha is already in it
    ID2D1Brush* lin(float x0, float y0, float x1, float y1, std::initializer_list<Stop> s);
    ID2D1Brush* rad(float x, float y, float rx, float ry, std::initializer_list<Stop> s);

    // text: cy is the middle of the capital letters so it lines up with icons. returns the width
    float text(const std::string& s, Font f, float x, float cy, Col c, Align al = LEFT, float maxW = 0);
    float width(const std::string& s, Font f, float maxW = 0);

    ID2D1DeviceContext* dc = nullptr;
    ID2D1Factory1* fac = nullptr;
    size_t cached() const { return texts_.size(); }
private:
    struct Txt { Com<IDWriteTextLayout> l; float w = 0, cap = 0; unsigned used = 0; };
    bool off() const { return light && emit <= 0.004f; }
    float lum() const { return light ? alpha * emit : alpha; }
    Col toned(Col c) const { return {c.r * tone, c.g * tone, c.b * tone, c.a}; }
    Txt* layout(const std::string& s, Font f, float maxW);
    ID2D1SolidColorBrush* solid(Col c);
    ID2D1GradientStopCollection* stops(std::initializer_list<Stop> s);
    Com<IDWriteFactory> dw_;
    Com<ID2D1SolidColorBrush> br_;
    Com<ID2D1StrokeStyle> round_;
    std::unordered_map<const char*, Com<ID2D1Geometry>> paths_;
    std::unordered_map<std::string, Txt> texts_;
    std::unordered_map<int, Com<IDWriteTextFormat>> formats_;
    std::unordered_map<std::string, Com<ID2D1GradientStopCollection>> stops_;
    Com<ID2D1LinearGradientBrush> lb_;
    Com<ID2D1RadialGradientBrush> rb_;
    std::wstring family_;
    float capRatio_ = 0.7f, ascRatio_ = 1;
    D2D1_MATRIX_3X2_F base_{};
    float k_ = 1;
    unsigned frame_ = 0;
};
