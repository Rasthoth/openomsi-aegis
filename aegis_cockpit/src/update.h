// asks github once per start if there is a newer AEGIS, the plugin then shows a message. nothing gets installed
#pragma once
#include <string>

// result goes to update.json in the data folder: {"new":"0.9.4","text":"what changed"}, "new" is empty if we are up to date
bool checkUpdate(const std::wstring& dataDir, const std::wstring& url);
// the same in the background. a file no_update_check.txt in the data folder switches it off
void startUpdateCheck(const std::wstring& dataDir);
