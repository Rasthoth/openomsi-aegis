// rules for text on screen: only the first letter big, turkish I/i in turkish, decimal comma where the language has one, short forms stay
// the source data is never changed, only the copy we draw
#pragma once
#include <string>

std::string tidyTitle(const std::string& s);     // "KIRMIZI ISIK IHLALI" -> "Kirmizi isik ihlali" (with turkish letters)
std::string tidyMessage(const std::string& s);   // first letter, all caps sentences, "5.2 bar" -> "5,2 bar"
// place name: only touched if it is all caps. turkish: I -> dotless i
std::string tidyPlace(const std::string& s, bool turkish);
bool        looksTurkish(const std::string& s);
