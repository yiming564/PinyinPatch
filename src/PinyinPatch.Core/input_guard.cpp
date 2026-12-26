#include "input_guard.h"
#include "environment.h"

namespace pp {
thread_local InputGuard* InputGuard::owner_ = nullptr;

bool InputGuard::active() const noexcept {
    return armed_.load() && Clock::now() < until_;
}

LRESULT CALLBACK InputGuard::filter(int n, WPARAM w, LPARAM l) noexcept {
    if (n == HC_ACTION && owner_ && owner_->active()) return 1;
    return CallNextHookEx(nullptr, n, w, l);
}

void InputGuard::pump(Result initial) noexcept {
    MSG message{};
    PeekMessageW(&message, nullptr, 0, 0, PM_NOREMOVE);
    // Never make a potentially blocking WTS call while hooks are installed.
    if (!interactiveDesktop()) {
        status_ = Code::desktopUnavailable;
        SetEvent(ready_.get());
        return;
    }
    if (WaitForSingleObject(stop_.get(), 0) != WAIT_TIMEOUT) return;
    owner_ = this;
    const auto module = GetModuleHandleW(nullptr);
    const auto keyboard = SetWindowsHookExW(WH_KEYBOARD_LL, filter, module, 0);
    const auto mouse = keyboard ? SetWindowsHookExW(WH_MOUSE_LL, filter, module, 0) : nullptr;
    if (mouse) {
        if (controlsHeld()) status_ = Code::controlsHeld;
        else {
            until_ = Clock::now() + limit;
            armed_ = true;
            status_ = Code::ok;
        }
    }
    SetEvent(ready_.get());
    const auto stop = stop_.get();
    while (active()) {
        const auto left = std::chrono::ceil<std::chrono::milliseconds>(until_ - Clock::now()).count();
        if (left <= 0 || MsgWaitForMultipleObjectsEx(1, &stop, static_cast<DWORD>(left), QS_ALLINPUT,
                                                     MWMO_INPUTAVAILABLE) != WAIT_OBJECT_0 + 1) break;
        while (active() && PeekMessageW(&message, nullptr, 0, 0, PM_REMOVE)) {
            TranslateMessage(&message);
            DispatchMessageW(&message);
        }
    }

    armed_ = false;
    if (status_ == Code::ok) {
        const auto duration = elapsed(until_ - limit);
        activeTime_ = duration < limit ? duration : limit;
    }
    if (mouse) UnhookWindowsHookEx(mouse);
    if (keyboard) UnhookWindowsHookEx(keyboard);
    owner_ = nullptr;

    // A hung out-of-process provider may outlive UIA's own timeout. Fail open first.
    if (status_ == Code::ok && WaitForSingleObject(stop, 1000) == WAIT_TIMEOUT) {
        initial.code = Code::timedOut;
        initial.stage = "watchdog";
        initial.activeMs = limit.count();
        const int exitCode = initial.finish(true);
        TerminateProcess(GetCurrentProcess(), static_cast<UINT>(exitCode));
    }
}

Code InputGuard::start(const Result& initial) {
    if (!ready_ || !stop_) return Code::guardFailed;
    thread_ = std::thread(&InputGuard::pump, this, initial);
    return WaitForSingleObject(ready_.get(), 1000) == WAIT_OBJECT_0 ? status_ : Code::guardFailed;
}

void InputGuard::stop() noexcept {
    if (thread_.joinable()) {
        armed_ = false;
        SetEvent(stop_.get());
        thread_.join();
    }
}
} // namespace pp
