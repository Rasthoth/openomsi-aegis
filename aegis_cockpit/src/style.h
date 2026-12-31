// plug in styles. new style: implement ICockpitStyle and add it to makeStyle
#pragma once
#include "choreo.h"
#include "telemetry.h"
#include "gfx.h"
#include <functional>
#include <memory>

// words of the assistants, the same in both styles
const char* warnThing(int kind);                       // 1 vehicle, 2 person, 3 solid thing, 4 parking place
std::string assistLine(const Telemetry::Adas& a);     // "Emergency brake · Mixed · Medium"
void assistText(Gfx& g, const Telemetry::Adas& a, Font f, float x, float y, float up, float w, Col c);    // the same around x. wider than w: two rows, the first one this much above y

class ICockpitStyle {
public:
    virtual ~ICockpitStyle() = default;
    virtual const char* name() const = 0;
    // device lost: drop cached gpu resources
    virtual void release() {}
    // g works in design units: width kDesignW, bottom kDesignH, top -kDesignTop
    // ambient: soft shadow at the very back
    // draw: content, called twice (content + light pass, see Gfx::emit). text shadow is made by Renderer
    virtual void ambient(Gfx& g, const CockpitFrame& f, const Scene& s) = 0;
    virtual void draw(Gfx& g, const CockpitFrame& f, const Scene& s) = 0;
};
// warning while the cockpit is off, own small picture (alert_view.cpp)
constexpr float kSignW = 460, kSignH = 168;       // the big warning of an invisible obstacle (sign_view.cpp)
constexpr float kAlertW = 520, kAlertH = 116, kAlertY = 0.09f;       // design units, kAlertY: upper edge as part of the screen height, if the plugin does not say
float alertLevel(const CockpitFrame& f);                             // 0 = nothing to show
void drawSign(Gfx& g, const Telemetry::Sign& s, float now, float fade);
void drawAlert(Gfx& g, const CockpitFrame& f, int kind);             // 1 arc, 2 pill
constexpr float kDesignW = 1536, kDesignH = 160, kDesignTop = 36;   // kDesignTop: room above the notch for radio and blind spot (y < 0)

std::unique_ptr<ICockpitStyle> makeStyle(const std::string& name);   // unknown name: kubbe
std::unique_ptr<ICockpitStyle> makeKubbe();
std::unique_ptr<ICockpitStyle> makeYarimAy();
constexpr const char* kStyles[] = {"kubbe", "yarim_ay"};    // Ctrl+Alt+F10 goes through this order, "style" in the heartbeat is the index
constexpr int kStyleCount = 2;
// shape of the main line, assist lights and radio band follow it
struct LineShape { ID2D1Geometry* path; float cx, base, top, foot, head; };   // base: line height, top: notch height, foot/head: shoulder ends from the center
void drawAdasSpill(Gfx& g, const CockpitFrame& f, const Scene& s, const LineShape& l);   // in the ambient pass
void drawAdasGlow(Gfx& g, const CockpitFrame& f, const Scene& s, const LineShape& l);
void drawRadioBand(Gfx& g, const CockpitFrame& f, const Scene& s, float topY);
using LineAt = std::function<float(float)>;                 // line height at x
void drawIbisView(Gfx& g, const CockpitFrame& f, const Scene& s, const LineAt& lineAt, bool trace = true, float inset = 0);   // shared welcome and briefing. trace: light passes when a field settles, inset: extra distance from the middle while driving
