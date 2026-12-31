#include "window.h"
#include "sign_view.h"
#include <algorithm>
#include <cwchar>

static const wchar_t* kClass = L"AegisCockpitOverlay";

// lets every click through and never takes focus
static LRESULT CALLBACK wndProc(HWND h, UINT m, WPARAM w, LPARAM l) {
    switch (m) {
    case WM_NCHITTEST:     return HTTRANSPARENT;
    case WM_MOUSEACTIVATE: return MA_NOACTIVATE;
    case WM_ERASEBKGND:    return 1;
    case WM_CLOSE:         return 0;
    }
    return DefWindowProcW(h, m, w, l);
}

// create the overlay window
bool OverlayWindow::create(HINSTANCE inst) {
    WNDCLASSW wc{};
    wc.lpfnWndProc = wndProc;
    wc.hInstance = inst;
    wc.lpszClassName = kClass;
    RegisterClassW(&wc);
    // TOOLWINDOW: not in Alt+Tab. NOREDIRECTIONBITMAP: picture only comes from DirectComposition
    hwnd_ = CreateWindowExW(
        WS_EX_TOPMOST | WS_EX_TRANSPARENT | WS_EX_NOACTIVATE | WS_EX_LAYERED |
        WS_EX_TOOLWINDOW | WS_EX_NOREDIRECTIONBITMAP,
        kClass, L"AEGIS Cockpit", WS_POPUP, 0, 0, 640, 200, nullptr, nullptr, inst, nullptr);
    if (!hwnd_) return false;
    SetLayeredWindowAttributes(hwnd_, 0, 255, LWA_ALPHA);
    return true;
}

void OverlayWindow::destroy() {
    if (hwnd_) { DestroyWindow(hwnd_); hwnd_ = nullptr; }
}

// follow the game window
bool OverlayWindow::place(HWND game) {
    RECT rc{};
    bool ok = false;
    if (game && IsWindow(game) && !IsIconic(game) && GetClientRect(game, &rc)) {
        POINT p{0, 0};
        ClientToScreen(game, &p);
        OffsetRect(&rc, p.x, p.y);
        ok = rc.right - rc.left >= 320 && rc.bottom - rc.top >= 240;
    }
    if (!ok) {
        if (w_ > 0) return false;        // game minimized or closed: keep the last place
        MONITORINFO mi{};
        mi.cbSize = sizeof mi;
        if (!GetMonitorInfoW(MonitorFromPoint(POINT{0, 0}, MONITOR_DEFAULTTOPRIMARY), &mi)) return false;
        rc = mi.rcMonitor;
    }
    int gw = rc.right - rc.left, gh = rc.bottom - rc.top;
    // scale by screen size (1920x1080 -> 1.25), looks the same everywhere
    scale_ = std::min(gw / 1536.f, gh / 864.f);
    int h = (int)((kDesignH + kDesignTop) * scale_ + 0.5f);             // never full screen
    int x = rc.left, y = rc.bottom - h;
    if (top && !navi) {
        const int w = std::min(gw, (int)(kAlertW * scale_ + 0.5f));
        h = (int)(kAlertH * scale_ + 0.5f);
        x += (gw - w) / 2;
        y = rc.top + (int)(gh * topY + 0.5f);
        gw = w;
    }
    if (signY >= 0) {
        const int w = std::min(gw, (int)(kSignW * scale_ + 0.5f));
        h = (int)(kSignH * scale_ + 0.5f);
        x = rc.left + (gw - w) / 2;
        y = rc.top + (int)(signY * scale_ + 0.5f);
        gw = w;
    }
    if (navi) {
        const float k = scale_ * navi->size();                          // the screen gets more units when the picture gets smaller, so it keeps its corner
        navi->place(gw / k, gh / k);
        const NaviBox b = navi->box();
        x = rc.left + (int)std::floor(b.x * k + 0.5f); y = rc.top + (int)std::floor(b.y * k + 0.5f);
        h = (int)(b.h * k + 0.5f);
        gw = (int)(b.w * k + 0.5f);
    }
    if (offscreen) y += 20000;
    bool resized = gw != w_ || h != h_;
    if (resized || x != x_ || y != y_) {
        x_ = x; y_ = y; w_ = gw; h_ = h;
        SetWindowPos(hwnd_, HWND_TOPMOST, x_, y_, w_, h_, SWP_NOACTIVATE);
    }
    return resized;
}

void OverlayWindow::show(bool on) {
    if (on == shown_) return;
    shown_ = on;
    ShowWindow(hwnd_, on ? SW_SHOWNOACTIVATE : SW_HIDE);
    if (on) raise();
}

// back on top
void OverlayWindow::raise() {
    SetWindowPos(hwnd_, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
}

// exe name of a process
std::wstring processName(DWORD pid) {
    std::wstring r;
    HANDLE h = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
    if (!h) return r;
    wchar_t buf[1024];
    DWORD n = 1024;
    if (QueryFullProcessImageNameW(h, 0, buf, &n)) {
        const wchar_t* b = wcsrchr(buf, L'\\');
        r = b ? b + 1 : buf;
    }
    CloseHandle(h);
    return r;
}

// is the game in front
bool FocusTracker::update() {
    HWND fg = GetForegroundWindow();
    if (fg == lastFg_) return lastRes_;
    lastFg_ = fg;
    DWORD pid = 0;
    if (fg) GetWindowThreadProcessId(fg, &pid);
    lastRes_ = pid && _wcsicmp(processName(pid).c_str(), exe_.c_str()) == 0;
    if (lastRes_) game_ = fg;
    return lastRes_;
}
