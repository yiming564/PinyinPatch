#include "result.h"

#include <shlobj.h>

namespace pp {
namespace {
bool save(std::string_view json) {
    PWSTR base = nullptr;
    if (FAILED(SHGetKnownFolderPath(FOLDERID_LocalAppData, 0, nullptr, &base))) return false;
    std::unique_ptr<wchar_t, decltype(&CoTaskMemFree)> path(base, CoTaskMemFree);
    const auto folder = std::wstring(base) + L"\\PinyinPatch";
    if (!CreateDirectoryW(folder.c_str(), nullptr) && GetLastError() != ERROR_ALREADY_EXISTS) return false;

    const auto file = folder + L"\\last-run.json";
    const auto temp = file + L"." + std::to_wstring(GetCurrentProcessId()) + L"." +
                      std::to_wstring(GetTickCount64()) + L".tmp";
    HANDLE h = CreateFileW(temp.c_str(), GENERIC_WRITE, 0, nullptr, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (h == INVALID_HANDLE_VALUE) return false;
    DWORD count = 0;
    const bool ok = WriteFile(h, json.data(), static_cast<DWORD>(json.size()), &count, nullptr) &&
                    count == json.size();
    CloseHandle(h);
    if (ok && MoveFileExW(temp.c_str(), file.c_str(), MOVEFILE_REPLACE_EXISTING)) return true;
    DeleteFileW(temp.c_str());
    return false;
}

const char* boolean(bool b) { return b ? "true" : "false"; }
} // namespace

int Result::finish(bool persist) const noexcept {
    SYSTEMTIME t{};
    GetSystemTime(&t);
    const auto duration = elapsed(started).count();
    const auto origin = source == Source::check ? "check" : source == Source::logon ? "logon" : "manual";
    char data[768]{};
    const auto encode = [&](bool saved) {
        // Only program constants and numeric fields enter this fixed, ASCII-only schema.
        sprintf_s(data,
            "{\"schemaVersion\":1,\"source\":\"%s\",\"code\":%d,\"stage\":\"%s\","
            "\"finishedUtc\":\"%04u-%02u-%02uT%02u:%02u:%02u.%03uZ\","
            "\"durationMs\":%lld,\"activeMs\":%lld,\"modeBefore\":%d,\"modeAfter\":%d,"
            "\"nameVerified\":%s,\"viewClosed\":%s,\"saved\":%s}\n",
            origin, static_cast<int>(code), stage, t.wYear, t.wMonth, t.wDay, t.wHour, t.wMinute,
            t.wSecond, t.wMilliseconds, duration, activeMs, before, after,
            boolean(nameVerified), boolean(viewClosed), boolean(saved));
    };
    encode(persist);
    if (persist) {
        try {
            if (!save(data)) encode(false);
        } catch (...) { encode(false); }
    }
    const auto out = GetStdHandle(STD_OUTPUT_HANDLE);
    if (out && (GetFileType(out) == FILE_TYPE_PIPE || GetFileType(out) == FILE_TYPE_DISK)) {
        DWORD written;
        WriteFile(out, data, static_cast<DWORD>(strlen(data)), &written, nullptr);
    }
    return static_cast<int>(code);
}
} // namespace pp
