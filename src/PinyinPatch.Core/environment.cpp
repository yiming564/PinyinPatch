#include "environment.h"
#include "compatibility.h"

#include <wtsapi32.h>

namespace pp {
namespace {
bool named(HANDLE object, const wchar_t* expected) {
    wchar_t name[64]{};
    DWORD size = 0;
    return object && GetUserObjectInformationW(object, UOI_NAME, name, sizeof(name), &size) &&
           _wcsicmp(name, expected) == 0;
}

bool supportedWindows() {
    OSVERSIONINFOEXW version{sizeof(version)};
    version.dwBuildNumber = 22000;
    return VerifyVersionInfoW(&version, VER_BUILDNUMBER,
                              VerSetConditionMask(0, VER_BUILDNUMBER, VER_GREATER_EQUAL)) != FALSE;
}

bool sessionUnlocked() {
    LPWSTR data = nullptr;
    DWORD bytes = 0;
    if (!WTSQuerySessionInformationW(WTS_CURRENT_SERVER_HANDLE, WTS_CURRENT_SESSION, WTSSessionInfoEx,
                                    &data, &bytes)) return false;
    const auto info = reinterpret_cast<const WTSINFOEXW*>(data);
    const auto& session = info->Data.WTSInfoExLevel1;
    const bool unlocked = bytes >= sizeof(*info) && info->Level == 1 &&
                          session.SessionState == WTSActive && session.SessionFlags == WTS_SESSIONSTATE_UNLOCK;
    WTSFreeMemory(data);
    return unlocked;
}

bool explorerProcess(DWORD pid) {
    const Handle process(OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid));
    wchar_t actual[MAX_PATH]{}, expected[MAX_PATH]{};
    DWORD count = static_cast<DWORD>(std::size(actual));
    const UINT length = GetWindowsDirectoryW(expected, MAX_PATH);
    if (length == 0 || length > MAX_PATH - std::size(compat::explorer)) return false;
    return process && wcscat_s(expected, compat::explorer) == 0 &&
           QueryFullProcessImageNameW(process.get(), 0, actual, &count) &&
           _wcsicmp(actual, expected) == 0;
}
} // namespace

bool classIs(HWND window, const wchar_t* expected) {
    wchar_t name[128]{};
    return GetClassNameW(window, name, static_cast<int>(std::size(name))) && wcscmp(name, expected) == 0;
}

bool interactiveDesktop() {
    if (!named(GetProcessWindowStation(), L"WinSta0") ||
        !named(GetThreadDesktop(GetCurrentThreadId()), L"Default") || !sessionUnlocked()) return false;
    const HDESK input = OpenInputDesktop(0, FALSE, DESKTOP_READOBJECTS);
    if (!input) return false;
    const bool normal = named(input, L"Default");
    CloseDesktop(input);
    return normal;
}

bool controlsHeld() {
    constexpr int keys[]{VK_SHIFT, VK_MENU, VK_CONTROL, VK_LWIN, VK_RWIN, VK_LBUTTON,
                         VK_MBUTTON, VK_RBUTTON, VK_XBUTTON1, VK_XBUTTON2};
    for (int key : keys) if ((GetAsyncKeyState(key) & 0x8000) != 0) return true;
    return false;
}

DWORD windowProcess(HWND window) {
    DWORD pid = 0;
    if (window) GetWindowThreadProcessId(window, &pid);
    return pid;
}

bool Shell::valid() const {
    return desktop && pid && GetShellWindow() == desktop && windowProcess(desktop) == pid &&
           windowProcess(FindWindowW(compat::taskbarClass, nullptr)) == pid;
}

bool Shell::viewInForeground() const {
    const auto current = GetForegroundWindow();
    return windowProcess(current) == pid && classIs(current, compat::taskViewClass);
}

Shell Shell::current() {
    const auto desktop = GetShellWindow();
    const Shell candidate{desktop, windowProcess(desktop)};
    const auto bar = FindWindowW(compat::taskbarClass, nullptr);
    return candidate.valid() && explorerProcess(candidate.pid) && windowProcess(bar) == candidate.pid &&
           SendMessageTimeoutW(bar, WM_NULL, 0, 0, SMTO_ABORTIFHUNG | SMTO_BLOCK, 100, nullptr)
           ? candidate : Shell{};
}

bool Environment::pinyin(DWORD targetThread) {
    if (!profiles_ && FAILED(CoCreateInstance(CLSID_TF_InputProcessorProfiles, nullptr,
            CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&profiles_)))) return false;
    TF_INPUTPROCESSORPROFILE profile{};
    const auto hr = profiles_->GetActiveProfile(GUID_TFCAT_TIP_KEYBOARD, &profile);
    if (hr != S_OK || profile.dwProfileType != TF_PROFILETYPE_INPUTPROCESSOR ||
        profile.langid != compat::language || profile.clsid != compat::pinyinTip ||
        profile.guidProfile != compat::pinyinProfile ||
        (profile.dwFlags & (TF_IPP_FLAG_ACTIVE | TF_IPP_FLAG_ENABLED)) !=
        (TF_IPP_FLAG_ACTIVE | TF_IPP_FLAG_ENABLED)) return false;
    if (!targetThread) return true;
    const auto layout = GetKeyboardLayout(targetThread);
    const auto expected = profile.hklSubstitute ? profile.hklSubstitute : GetKeyboardLayout(0);
    if (!layout || layout != expected || LOWORD(reinterpret_cast<ULONG_PTR>(layout)) != compat::language)
        return false;

    // TSF reports the caller's profile. A second enabled TIP can share the target's HKL.
    // Refuse the ambiguous case rather than writing to a different IME.
    ComPtr<IEnumTfInputProcessorProfiles> profiles;
    if (FAILED(profiles_->EnumProfiles(compat::language, &profiles)) || !profiles) return false;
    TF_INPUTPROCESSORPROFILE candidate{};
    ULONG fetched = 0;
    HRESULT status;
    while ((status = profiles->Next(1, &candidate, &fetched)) == S_OK && fetched == 1) {
        if (candidate.dwProfileType == TF_PROFILETYPE_INPUTPROCESSOR &&
            candidate.catid == GUID_TFCAT_TIP_KEYBOARD && (candidate.dwFlags & TF_IPP_FLAG_ENABLED) &&
            (candidate.clsid != compat::pinyinTip || candidate.guidProfile != compat::pinyinProfile) &&
            (!candidate.hklSubstitute || candidate.hklSubstitute == layout)) return false;
    }
    return status == S_FALSE;
}

Code Environment::readiness() {
    if (!supportedWindows()) return Code::unsupportedWindows;
    if (!interactiveDesktop()) return Code::desktopUnavailable;
    if (controlsHeld()) return Code::controlsHeld;
    shell = Shell::current();
    if (!shell.pid) return Code::shellUnavailable;
    if (shell.viewInForeground()) return Code::taskViewActive;
    if (!pinyin()) return Code::pinyinUnavailable;
    return Code::ok;
}
} // namespace pp
