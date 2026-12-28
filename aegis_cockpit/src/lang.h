// texts of the cockpit in all languages. source: lang/strings.txt, tables: lang_data.h (made by tools/build_lang.py)
#pragma once
#include <string>

bool        setLang(const std::string& code);   // "de", "en" ... false if unknown. any thread
const char* langCode();
bool        langIs(const char* code);
char        decimalSign();
const char* say(const char* english);           // text in the current language, the english one if missing
