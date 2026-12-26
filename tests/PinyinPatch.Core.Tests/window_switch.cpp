#include "compatibility.h"
#include "environment.h"

#include <imm.h>

using namespace pp;

namespace {
HWND createEditor(int offset, const wchar_t* title) {
    const auto editor = CreateWindowExW(0, L"EDIT", title, WS_OVERLAPPEDWINDOW | ES_MULTILINE,
        GetSystemMetrics(SM_CXSCREEN) / 2 + offset, GetSystemMetrics(SM_CYSCREEN) / 2 - 60,
        320, 120, nullptr, nullptr, GetModuleHandleW(nullptr), nullptr);
    if (editor) ShowWindow(editor, SW_SHOWNOACTIVATE);
    return editor;
}

void dispatch() {
    MSG msg;
    while (PeekMessageW(&msg, nullptr, 0, 0, PM_REMOVE)) {
        TranslateMessage(&msg);
        DispatchMessageW(&msg);
    }
}

struct Window {
    HWND window{};
    DWORD pid{};

    bool valid() const {
        return window && windowProcess(window) == pid && classIs(window, L"Edit");
    }

    bool focused() const {
        GUITHREADINFO info{sizeof(info)};
        return valid() && window == GetForegroundWindow() &&
               GetGUIThreadInfo(GetWindowThreadProcessId(window, nullptr), &info) && info.hwndFocus == window;
    }

    int ime(WPARAM command, LPARAM value = 0) const {
        if (!focused() || !interactiveDesktop()) return -1;
        const auto target = ImmGetDefaultIMEWnd(window);
        DWORD_PTR reply = 0;
        if (!target || windowProcess(target) != pid ||
            GetWindowThreadProcessId(target, nullptr) != GetWindowThreadProcessId(window, nullptr) ||
            !SendMessageTimeoutW(target, WM_IME_CONTROL, command, value,
                                 SMTO_BLOCK | SMTO_ABORTIFHUNG, 250, &reply)) return -1;
        return static_cast<int>(reply);
    }

    bool activate() const {
        if (!valid() || !interactiveDesktop()) return false;
        SetForegroundWindow(window);
        const auto start = Clock::now();
        do {
            dispatch();
            if (focused() && ime(compat::getOpen) == 1) return true;
            Sleep(5);
        } while (elapsed(start) < 1500ms);
        printf("Activation: foreground=%d focused=%d open=%d\n", window == GetForegroundWindow(),
               focused(), ime(compat::getOpen));
        return false;
    }
};

class Peer {
public:
    Window editor;

    bool start() {
        wchar_t path[MAX_PATH]{};
        if (!GetModuleFileNameW(nullptr, path, MAX_PATH)) return false;
        STARTUPINFOW startup{sizeof(startup)};
        PROCESS_INFORMATION process{};
        auto command = L"PinyinPatch.Core.Tests.exe --peer " + std::to_wstring(GetCurrentProcessId());
        if (!CreateProcessW(path, command.data(), nullptr, nullptr, FALSE, CREATE_NO_WINDOW,
                            nullptr, nullptr, &startup, &process)) return false;
        process_.reset(process.hProcess);
        CloseHandle(process.hThread);
        editor.pid = process.dwProcessId;
        const auto start = Clock::now();
        do {
            EnumThreadWindows(process.dwThreadId, [](HWND h, LPARAM data) -> BOOL {
                auto& candidate = *reinterpret_cast<Window*>(data);
                if (windowProcess(h) == candidate.pid && classIs(h, L"Edit") && IsWindowVisible(h)) {
                    candidate.window = h;
                    return FALSE;
                }
                return TRUE;
            }, reinterpret_cast<LPARAM>(&editor));
            if (editor.valid()) return true;
            Sleep(5);
        } while (elapsed(start) < 3000ms);
        return false;
    }

    ~Peer() {
        if (editor.valid()) PostMessageW(editor.window, WM_CLOSE, 0, 0);
        if (process_) WaitForSingleObject(process_.get(), 1000);
    }
private:
    Handle process_;
};
} // namespace

int editorPeer(DWORD parent) {
    Handle owner(OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION | SYNCHRONIZE, FALSE, parent));
    wchar_t self[MAX_PATH]{}, other[MAX_PATH]{};
    DWORD length = MAX_PATH;
    if (!owner || !GetModuleFileNameW(nullptr, self, MAX_PATH) ||
        !QueryFullProcessImageNameW(owner.get(), 0, other, &length) || _wcsicmp(self, other)) return 2;
    const auto window = createEditor(10, L"PinyinPatch test B");
    const auto start = Clock::now();
    const auto process = owner.get();
    while (IsWindow(window) && elapsed(start) < 20s) {
        if (MsgWaitForMultipleObjectsEx(1, &process, 100, QS_ALLINPUT, MWMO_INPUTAVAILABLE) == WAIT_OBJECT_0) break;
        dispatch();
        if (window == GetForegroundWindow()) AllowSetForegroundWindow(parent);
    }
    return 0;
}

int windowSwitchTest() {
    const Apartment com;
    Environment env;
    if (FAILED(com.result) || env.readiness() != Code::ok) {
        puts("INCONCLUSIVE: requires an interactive Windows 11 desktop and Microsoft Pinyin.");
        return 2;
    }
    Peer peer;
    if (!peer.start()) return 2;
    const auto& right = peer.editor;
    const Window left{createEditor(-330, L"PinyinPatch test A"), GetCurrentProcessId()};
    if (!right.activate() || right.ime(compat::setConversion, compat::chinese) != 0 ||
        right.ime(compat::getConversion) != compat::chinese) {
        puts("INCONCLUSIVE: could not initialize B in Chinese.");
        return 2;
    }
    if (!left.activate() || left.ime(compat::setConversion, 0) != 0 || left.ime(compat::getConversion) != 0) {
        puts("INCONCLUSIVE: could not initialize A in English.");
        return 2;
    }
    struct Samples { int immediate, settled; };
    const auto observe = [](const Window& target) -> Samples {
        if (!target.activate()) return {-1, -1};
        const int first = target.ime(compat::getConversion);
        // WM_SETFOCUS can precede TSF synchronization. Sample again after two frames
        // regardless of the first value. Never write a mode during the measurements.
        const auto start = Clock::now();
        do {
            dispatch();
            Sleep(1);
        } while (elapsed(start) < 34ms);
        return {first, target.ime(compat::getConversion)};
    };
    int transients = 0;
    int failures = 0;
    for (int i = 1; i <= 10; ++i) {
        const auto b = observe(right);
        const auto a = observe(left);
        printf("Round %2d: B=%d -> %d, A=%d -> %d\n", i, b.immediate, b.settled, a.immediate, a.settled);
        if (a.immediate < 0 || b.immediate < 0 || a.settled < 0 || b.settled < 0) return 2;
        if (b.settled != compat::chinese || a.settled != 0) ++failures;
        else if (b.immediate != compat::chinese || a.immediate != 0) ++transients;
    }
    printf("10 round-trips: %d transient differences, %d persistent differences.\n", transients, failures);
    if (failures > 0) return 1;
    puts("PASS: both apps retained the assigned modes after focus settled.");
    return 0;
}
