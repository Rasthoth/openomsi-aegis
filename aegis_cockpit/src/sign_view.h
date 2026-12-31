// the big warning of an invisible obstacle, told by aegis_road.lua. no box: a triangle of light over a small runway,
// made like the navigation and in the colours the player picked for it. has a window of its own
#pragma once
#include "navi_colors.h"
#include "style.h"

constexpr float kSignW = 600, kSignH = 212;           // design units

class SignView {
public:
    // want: what the plugin says. on: may be shown now. nav: hues of the navigation. dark: 0 day .. 1 night
    void step(const Telemetry::Sign& want, bool on, const Telemetry::Navi& nav, float dark, float dt);
    bool visible() const { return show_ > 0.002f; }
    void draw(Gfx& g) const;                          // called for both passes
    const Telemetry::Sign& say() const { return s_; }
private:
    void led(Gfx& g, float x, float y, float r, Col c, float a, float gl) const;
    Telemetry::Sign s_;
    float show_ = 0, now_ = 0, beat_ = 0, heat_ = 0, good_ = 0, left_ = 0, right_ = 0, near_ = 0, dark_ = -1;
    NaviPal pal_;
    int day_ = -1, night_ = -1;
    float palAt_ = -1;
};
