#include "flow.h"
#include "task_view.h"

#include <shellapi.h>
#include <wtsapi32.h>

namespace pp {
namespace {
constexpr wchar_t mutexName[] = L"Local\\PinyinPatch.Core";

bool parse(Source& source) {
    int count = 0;
    auto args = CommandLineToArgvW(GetCommandLineW(), &count);
    if (!args) return false;
    const std::wstring_view mode = count == 2 ? args[1] : L"";
    const bool valid = count == 1 || (count == 2 &&
                       (mode == L"--run" || mode == L"--logon" || mode == L"--check"));
    if (mode == L"--logon") source = Source::logon;
    if (mode == L"--check") source = Source::check;
    LocalFree(args);
    return valid;
}

class SessionWait {
public:
    static Clock::time_point now() { return Clock::now(); }

    void wait(DWORD ms) {
        if (!window_) {
            window_ = CreateWindowExW(0, L"STATIC", nullptr, 0, 0, 0, 0, 0, HWND_MESSAGE, nullptr, nullptr, nullptr);
            if (window_) WTSRegisterSessionNotification(window_, NOTIFY_FOR_THIS_SESSION);
        }
        MsgWaitForMultipleObjectsEx(0, nullptr, ms, QS_ALLINPUT, MWMO_INPUTAVAILABLE);
        MSG message;
        while (PeekMessageW(&message, nullptr, 0, 0, PM_REMOVE)) DispatchMessageW(&message);
    }
    ~SessionWait() {
        if (window_) {
            WTSUnRegisterSessionNotification(window_);
            DestroyWindow(window_);
        }
    }
private:
    HWND window_ = nullptr;
};

Code run(Result& result) {
    Environment env;
    SessionWait waiter;
    auto remaining = startupBudget(result.source);
    for (;;) {
        result.stage = "readiness";
        if (result.source == Source::check) return env.readiness();
        const auto ready = awaitReady(env, waiter, remaining);
        if (ready != Code::ok) return ready;

        result.stage = "prepare";
        InputGuard guard;
        TaskView view(env, guard);
        if (!view.prepare()) return Code::automationUnavailable;
        result.stage = "guard";
        const auto status = guard.start(result);
        if (waitWithoutLimit(status)) continue;
        if (status != Code::ok) return status;
        const auto code = applyPatch(view, result);
        const bool expired = !guard.active();
        guard.stop();
        result.activeMs = guard.activeTime().count();
        if (!interactiveDesktop() && result.before < 0 && !view.renameRequested()) continue;
        return expired ? Code::timedOut : code;
    }
}
} // namespace
} // namespace pp

int WINAPI wWinMain(_In_ HINSTANCE, _In_opt_ HINSTANCE, _In_ PWSTR, _In_ int) {
    using namespace pp;
    Result result;
    Handle instance;
    bool persist = false;
    try {
        if (!parse(result.source)) result.code = Code::invalidArguments;
        else {
            const bool check = result.source == Source::check;
            if (!check) {
                const auto lock = CreateMutexW(nullptr, FALSE, mutexName);
                const bool busy = GetLastError() == ERROR_ALREADY_EXISTS;
                instance.reset(lock);
                if (!instance || busy) {
                    result.code = Code::alreadyRunning;
                    return result.finish(false);
                }
            }
            persist = !check;
            const Apartment com;
            result.code = FAILED(com.result) ? Code::automationUnavailable : run(result);
        }
    } catch (...) { result.code = Code::internalError; }
    return result.finish(persist);
}
