#include "choreo.h"
#include "gfx.h"
#include <algorithm>

// move the whole scene one frame
void Choreo::step(const CockpitFrame& f) {
    const float dt = last_ < 0 ? 0 : std::clamp(f.now - last_, 0.f, 0.1f);
    last_ = f.now;
    busy_ = false;
    auto go = [&](Spring& s, bool on, float w) {
        const float g = on ? 1.f : 0.f;
        s.to(g, w, dt);
        busy_ |= s.x != g;
    };
    auto run = [&](float& t, float dur) { if (t >= 0) { t += dt / dur; busy_ = true; if (t >= 1) t = -1; } };

    if (f.stage != stage_) {
        if (f.stage == Stage::Ibis && stage_ == Stage::Off) s_.helloT = 0;
        if (f.stage == Stage::Drive) {
            if (first_ && std::fabs(f.spd) > 3) {    // cockpit started while driving: scene is ready at once
                line_.set(0.6f); notch_.set(1); for (auto& w : wing_) w.set(1);
                tWing_ = 9; boot_ = false;
            } else { boot_ = true; greet_ = -1; }
            if (stage_ == Stage::Ibis) s_.wipe = 0;
        }
        stage_ = f.stage;
    }
    if (f.visible()) first_ = false;
    const bool drive = stage_ == Stage::Drive, off = stage_ == Stage::Off;
    float wingMax = 0, fieldMax = 0;
    for (auto& w : wing_) wingMax = std::max(wingMax, w.x);
    for (auto& x : field_) fieldMax = std::max(fieldMax, x.x);

    // welcome: line, text, one breath, then make room for the briefing
    if (s_.helloT >= 0) { s_.helloT += dt; busy_ = true; if (s_.helloT > kHello + 3) s_.helloT = -1; }
    const bool helloOn = stage_ == Stage::Ibis && s_.helloT >= 0 && s_.helloT < kHello;
    if (!helloOn && s_.helloT >= 0 && s_.helloT < kHello) s_.helloT = kHello;
    if (helloOn) { hello_.x = 1; hello_.v = 0; }     // letters have their own timing (ibis_view)
    else go(hello_, false, 4.2f);

    // briefing: fields settle one by one, on close they fade as the light passes
    const bool helloGone = s_.helloT < 0 || (s_.helloT >= kHello && hello_.x < 0.30f);
    const bool fieldsOn = (stage_ == Stage::Ibis && helloGone && !helloOn && notch_.x < 0.25f) || (drive && f.brief && wingMax < 0.25f);
    if (fieldsOn && fieldMax < 0.02f) s_.split = drive;
    const bool stay = fieldsOn && s_.split == drive;
    if (stay != (tField_ > 0)) tField_ = stay ? 1e-4f : -1e-4f;
    tField_ += tField_ > 0 ? dt : -dt;
    for (int i = 0; i < Scene::kFields; ++i) {
        const bool on = tField_ > 0 ? tField_ > 0.19f * i : -tField_ < 0.075f * i;
        go(field_[i], on && (tField_ > 0 || !off), tField_ > 0 ? 3.6f : 5.2f);
    }

    // notch and wings
    const bool clear = fieldMax < 0.22f && hello_.x < 0.22f;
    go(notch_, drive ? clear || notch_.x > 0.5f || (f.brief && s_.split) : wingMax > 0.35f, drive ? 3.1f : 3.4f);
    const bool wingsOn = drive && !f.brief && notch_.x > 0.66f && clear;
    if (wingsOn != (tWing_ > 0)) tWing_ = wingsOn ? 1e-4f : -1e-4f;
    tWing_ += tWing_ > 0 ? dt : -dt;
    for (int i = 0; i < Scene::kGroups; ++i)         // open from the inside, close from the outside
        go(wing_[i], tWing_ > 0 ? tWing_ > 0.24f * i : -tWing_ < 0.09f * (Scene::kGroups - 1 - i), tWing_ > 0 ? 3.3f : 4.8f);

    go(line_, !off || std::max({wingMax, fieldMax, notch_.x, hello_.x}) > 0.35f, off ? 2.6f : 2.3f);

    // radio band: rises slowly, sinks even slower
    go(band_, f.radio.open && !off && line_.x > 0.5f, f.radio.open ? 3.6f : 2.9f);

    // light effects
    if (boot_ && s_.sweep < 0 && greet_ < 0 && notch_.x > 0.55f) { s_.sweep = 0; greet_ = 0; }
    run(s_.sweep, 2.8f);
    run(s_.wipe, 1.5f);
    if (s_.glint < 0 && drive && s_.sweep < 0 && (std::fabs(f.glass - lastGlass_) > 0.02f || std::fabs(f.bright - lastBright_) > 0.012f)) s_.glint = 0;
    lastGlass_ = f.glass; lastBright_ = f.bright;
    run(s_.glint, 1.3f);

    // rpm bar greeting: calm up, long down
    const float bar = sat(f.rpm / std::max(1.f, f.maxRpm));
    s_.rpmBar = bar;
    if (boot_) {
        busy_ = true;
        s_.rpmBar = 0;
        if (greet_ >= 0 && wing_[1].x > 0.62f) {
            greet_ += dt;
            if (greet_ < 1.3f) s_.rpmBar = smooth(0, 1, greet_ / 1.3f);
            else if (greet_ < 3.1f) { const float q = 1 - (greet_ - 1.3f) / 1.8f; s_.rpmBar = lerp(bar, 1, q * q * q * (q * (6 * q - 15) + 10)); }
            else { s_.rpmBar = bar; boot_ = false; }
        }
        if (!drive) boot_ = false;
    }
    s_.odo = std::fmod(s_.odo + f.spd / 3.6f * dt, 9000.f);
    s_.line = line_.x; s_.notch = notch_.x; s_.hello = hello_.x; s_.band = band_.x;
    for (int i = 0; i < Scene::kGroups; ++i) s_.wing[i] = wing_[i].x;
    for (int i = 0; i < Scene::kFields; ++i) s_.field[i] = field_[i].x;
}
