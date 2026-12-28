// own thin line icons (24x24), light symbols follow the ISO 2575 shapes
#pragma once
#include "gfx.h"

namespace ic {
inline constexpr Icon left   {"M2.5 12 L10.5 4.6 V8.6 H21 V15.4 H10.5 V19.4 Z", nullptr};
inline constexpr Icon right  {"M21.5 12 L13.5 4.6 V8.6 H3 V15.4 H13.5 V19.4 Z", nullptr};
inline constexpr Icon park   {"M10 7.4 V18.6 C5.6 18.6 3.8 16 3.8 13 C3.8 10 5.6 7.4 10 7.4 Z M14 7.4 V18.6 C18.4 18.6 20.2 16 20.2 13 C20.2 10 18.4 7.4 14 7.4 Z M3.4 6.8 L1.4 4.2 M7 5 L6 2.4 M20.6 6.8 L22.6 4.2 M17 5 L18 2.4", nullptr};
inline constexpr Icon low    {"M13.5 5.5 C19 5.5 21.5 8.6 21.5 12 C21.5 15.4 19 18.5 13.5 18.5 C12.4 16.6 12 14.3 12 12 C12 9.7 12.4 7.4 13.5 5.5 Z M9.2 6.6 L2.6 8.6 M8.6 10.2 L2 12.2 M8.6 13.8 L2 15.8 M9.2 17.4 L2.6 19.4", nullptr};
inline constexpr Icon high   {"M13.5 5.5 C19 5.5 21.5 8.6 21.5 12 C21.5 15.4 19 18.5 13.5 18.5 C12.4 16.6 12 14.3 12 12 C12 9.7 12.4 7.4 13.5 5.5 Z M9.2 6.8 H2.6 M8.6 10.3 H2 M8.6 13.7 H2 M9.2 17.2 H2.6", nullptr};
inline constexpr Icon fog    {"M13.5 5.5 C19 5.5 21.5 8.6 21.5 12 C21.5 15.4 19 18.5 13.5 18.5 C12.4 16.6 12 14.3 12 12 C12 9.7 12.4 7.4 13.5 5.5 Z M9.4 7.2 L2.4 8.8 M8.8 12 L1.8 13.6 M9.4 16.6 L2.4 18.2 M5.6 4.6 C4 6.6 7.4 8.4 5.6 10.6 C4 12.6 7.4 14.6 5.6 16.8 C4.6 18.2 5.4 19.6 6.2 20.4", nullptr};
inline constexpr Icon bulb   {"M9 17.6 C9 15.4 5.8 14 5.8 9.8 C5.8 6.2 8.6 3.4 12 3.4 C15.4 3.4 18.2 6.2 18.2 9.8 C18.2 14 15 15.4 15 17.6 Z M9.6 20.8 H14.4", nullptr};
inline constexpr Icon thermo {"M8 13.6 V5.4 C8 2.6 12.4 2.6 12.4 5.4 V13.6 C14.8 15.4 13.6 20.4 10.2 20.4 C6.8 20.4 5.6 15.4 8 13.6 Z M10.2 9 V16.4 M16 5.6 H19.4 M16 9 H18.4 M16 12.4 H19.4", nullptr};
inline constexpr Icon air    {"M12 3.6 A8.4 8.4 0 1 1 11.99 3.6 Z M12 12 L15.8 8.2", "M12 10.6 A1.4 1.4 0 1 1 11.99 10.6 Z"};
inline constexpr Icon cabin  {"M9 3.4 C7.4 3.4 6.8 4.8 7.2 6.2 L9.4 14 H17.4 C19.6 14 19.6 17 17.4 17 H9.8 C8 17 7.2 16.2 6.8 14.8 L4.8 7.4 M10.4 17 V20.6 M16.6 17 V20.6 M8.2 20.6 H19 M11.4 9.8 H16", nullptr};
inline constexpr Icon snow   {"M12 3 V21 M4.2 7.5 L19.8 16.5 M19.8 7.5 L4.2 16.5 M9.8 4.4 L12 6.4 L14.2 4.4 M9.8 19.6 L12 17.6 L14.2 19.6", nullptr};
inline constexpr Icon heat   {"M7 20 C4.6 16.6 9.4 14.4 7 10.6 C5.4 8 7 6 7.8 4.4 M12.4 20 C10 16.6 14.8 14.4 12.4 10.6 C10.8 8 12.4 6 13.2 4.4 M17.8 20 C15.4 16.6 20.2 14.4 17.8 10.6 C16.2 8 17.8 6 18.6 4.4", nullptr};
inline constexpr Icon fuel   {"M4.5 20.5 V5.5 C4.5 4.4 5.2 3.6 6.4 3.6 H12 C13.2 3.6 13.9 4.4 13.9 5.5 V20.5 M3 20.5 H15.4 M6.9 6.6 H11.5 V10.4 H6.9 Z M13.9 12.6 H15.6 C16.8 12.6 17.2 13.4 17.2 14.4 V17 C17.2 19 20.4 19 20.4 17 V8.8 L17 5.4", nullptr};
inline constexpr Icon batt   {"M3 8.6 C3 7.6 3.6 7 4.6 7 H18 C19 7 19.6 7.6 19.6 8.6 V15.4 C19.6 16.4 19 17 18 17 H4.6 C3.6 17 3 16.4 3 15.4 Z M21.6 10.4 V13.6 M12.2 8.8 L9.2 12.4 H13.4 L10.6 15.4", nullptr};
}

// shared colors: white + one orange, green and red only for real states
namespace pal {
inline constexpr Col white = rgb(0xFFFFFF), amber = rgb(0xFFB04A), orange = rgb(0xF5892E), red = rgb(0xFF5B4D), green = rgb(0x4FD08C), blue = rgb(0x8FC1EC), high = rgb(0x79A6FF);
}
