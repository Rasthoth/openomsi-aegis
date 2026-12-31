#pragma once
#include "state.h"
#include "navi.h"

// click through window over the bottom of the game, never takes focus. with the cockpit off it moves up and gets small for the warnings
class OverlayWindow {
public:
    bool create(HINSTANCE inst);
    void destroy();
    // moves to the bottom of the game window, true if the size changed
    bool place(HWND game);
    void show(bool on);
    void raise();
    HWND  hwnd()   const { return hwnd_; }
    int   width()  const { return w_; }
    int   height() const { return h_; }
    int   left()   const { return x_; }
    float scale()  const { return scale_; }
    bool  top = false;             // place of the warnings, takes effect with the next place()
    Navi* navi = nullptr;          // set: the place of the navigation, it knows it itself
    float signY = -1;              // 0 or more: this window is the big sign, its upper edge in design units
    float topY = kAlertY;          // its upper edge, part of the screen height
    bool  offscreen = false;       // --offscreen: runs outside the screen for measuring
private:
    HWND  hwnd_ = nullptr;
    int   x_ = 0, y_ = 0, w_ = 0, h_ = 0;
    float scale_ = 1.f;
    bool  shown_ = false;
};

// does the front window belong to the game exe
class FocusTracker {
public:
    explicit FocusTracker(std::wstring exe) : exe_(std::move(exe)) {}
    bool update();                 // true: game is in front
    HWND game() const { return game_; }
private:
    std::wstring exe_;
    HWND lastFg_ = nullptr, game_ = nullptr;
    bool lastRes_ = false;
};

std::wstring processName(DWORD pid);
