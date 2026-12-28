// looks which shortcuts other lua plugins use, so the settings menu can warn about clashes
#pragma once
#include <string>

// reads the plugins of openOMSI and OMSI 2 (read only) and writes other_keys.json into the data folder
void writeOtherKeys(const std::wstring& dataDir);
