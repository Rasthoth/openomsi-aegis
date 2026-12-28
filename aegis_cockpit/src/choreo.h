// scene director: turns the model stage (Off / Ibis / Drive + briefing) into smooth transitions
// everything is a critically damped spring, so it can be interrupted without jumping
#pragma once
#include "model.h"

// damped spring
struct Spring {
    float x = 0, v = 0;
    void to(float goal, float w, float dt) {         // w: 1/s, settles in about 5/w
        const float d = x - goal, e = std::exp(-w * dt), t = (v + w * d) * dt;
        v = (v - w * t) * e; x = goal + (d + t) * e;
        if (std::fabs(x - goal) < 0.0008f && std::fabs(v) < 0.004f) { x = goal; v = 0; }
    }
    void set(float g) { x = g; v = 0; }
};

// all values the styles need for the current moment
struct Scene {
    static constexpr int kFields = 11, kGroups = 4;
    float line = 0;                                  // line opening from the center to both sides
    float notch = 0;                                 // navigation notch, 0 flat .. 1 in place
    float wing[kGroups] = {};                        // data groups, 0 is next to the notch
    float field[kFields] = {};                       // briefing fields in order
    float band = 0;                                  // radio band
    float hello = 0, helloT = -1;                    // welcome text visibility and clock (s)
    float sweep = -1, wipe = -1, glint = -1;         // light sweeps 0..1: outline, briefing close, glass/brightness change
    float rpmBar = 0, odo = 0;                       // rpm bar with greeting, distance in m for the lane marks
    bool  split = false;                             // opened while driving: notch stays, fields go to both sides
};

// runs the scene
class Choreo {
public:
    void step(const CockpitFrame& f);
    const Scene& scene() const { return s_; }
    bool visible() const { return s_.line > 0.004f; }
    bool busy() const { return busy_; }              // something moves and wants 60 fps
    static constexpr float kHello = 4.5f;            // s: line + welcome + breath
private:
    Scene s_;
    Spring line_, notch_, hello_, band_, wing_[Scene::kGroups], field_[Scene::kFields];
    Stage stage_ = Stage::Off;
    float last_ = -1, tWing_ = -9, tField_ = -9, greet_ = -1, lastGlass_ = 0, lastBright_ = 1;
    bool  boot_ = false, first_ = true, busy_ = false;
};
