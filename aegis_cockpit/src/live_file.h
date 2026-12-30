#pragma once
// a small file that changes all the time and is read by the game plugins
// it stays open and is changed in memory. a file that is replaced many times a second makes every reader wait
// for the virus scanner, and in a plugin the whole game waits (up to seconds)
// a counter is at the start and at the end. they differ when somebody reads while we write, the reader then skips it
#include <windows.h>
#include <atomic>
#include <cstdio>
#include <cstring>
#include <string>

class LiveFile {
public:
    explicit LiveFile(size_t minSize = 8192) : min_(minSize) {}
    ~LiveFile() { close(); }
    LiveFile(const LiveFile&) = delete;
    LiveFile& operator=(const LiveFile&) = delete;

    // {"a":1}  ->  {"sq":"0000000007","a":1,     "sq2":"0000000007"}
    bool json(const std::wstring& path, const std::string& s) {
        if (s.size() < 3 || s.front() != '{' || s.back() != '}') return false;
        return put(path, "{\"sq\":\"", "\",", s.data() + 1, s.size() - 2, ",", "\"sq2\":\"", "\"}");
    }
    // lines  ->  S 0000000007 / lines / E 0000000007
    bool text(const std::wstring& path, const std::string& s) { return put(path, "S ", "\n", s.data(), s.size(), "", "\nE ", "\n"); }

    void close() {
        if (p_) UnmapViewOfFile(p_);
        if (m_) CloseHandle(m_);
        if (f_ != INVALID_HANDLE_VALUE) CloseHandle(f_);
        p_ = nullptr; m_ = nullptr; f_ = INVALID_HANDLE_VALUE; size_ = 0;
    }

private:
    bool open(const std::wstring& path, size_t need) {
        size_t n = min_;
        while (n < need) n *= 2;
        if (p_ && path == path_ && n <= size_) return true;
        if (path == path_ && n < size_) n = size_;
        close();
        path_ = path;
        f_ = CreateFileW(path.c_str(), GENERIC_READ | GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, nullptr, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
        if (f_ == INVALID_HANDLE_VALUE) return false;
        LARGE_INTEGER e;
        e.QuadPart = (LONGLONG)n;
        if (SetFilePointerEx(f_, e, nullptr, FILE_BEGIN) && SetEndOfFile(f_)) m_ = CreateFileMappingW(f_, nullptr, PAGE_READWRITE, 0, (DWORD)n, nullptr);
        if (m_) p_ = (char*)MapViewOfFile(m_, FILE_MAP_WRITE, 0, 0, n);
        if (!p_) { close(); return false; }
        size_ = n;
        return true;
    }
    // end counter first, then the text, then the start counter. a reader goes from the start to the end
    bool put(const std::wstring& path, const char* a, const char* b, const char* s, size_t n, const char* glue, const char* c, const char* d) {
        const size_t la = strlen(a), lb = strlen(b), lg = strlen(glue), lc = strlen(c), ld = strlen(d), head = la + 10 + lb, tail = lc + 10 + ld;
        if (!open(path, head + n + lg + tail)) return false;
        char num[16];
        snprintf(num, sizeof num, "%010u", ++seq_ % 1000000000u);
        char* t = p_ + size_ - tail;
        memcpy(t, c, lc); memcpy(t + lc, num, 10); memcpy(t + lc + 10, d, ld);
        std::atomic_thread_fence(std::memory_order_seq_cst);
        memcpy(p_ + head, s, n);
        memcpy(p_ + head + n, glue, lg);
        memset(p_ + head + n + lg, ' ', (size_t)(t - (p_ + head + n + lg)));
        std::atomic_thread_fence(std::memory_order_seq_cst);
        memcpy(p_, a, la); memcpy(p_ + la, num, 10); memcpy(p_ + la + 10, b, lb);
        return true;
    }
    size_t min_, size_ = 0;
    std::wstring path_;
    HANDLE f_ = INVALID_HANDLE_VALUE, m_ = nullptr;
    char* p_ = nullptr;
    unsigned seq_ = GetTickCount() / 100;            // a new start goes on with other numbers
};
