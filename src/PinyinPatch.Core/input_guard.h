#pragma once

#include "result.h"

#include <atomic>
#include <thread>

namespace pp {
// This thread never calls UIA or waits for Explorer. The callback does not inspect input data.
class InputGuard {
public:
    Code start(const Result& initial);
    void stop() noexcept;
    ~InputGuard() { stop(); }
    bool active() const noexcept;
    // Read only after stop() has joined the message thread.
    std::chrono::milliseconds activeTime() const noexcept { return activeTime_; }

private:
    static constexpr auto limit = 2000ms;
    static LRESULT CALLBACK filter(int n, WPARAM w, LPARAM l) noexcept;
    static thread_local InputGuard* owner_;
    void pump(Result initial) noexcept;

    Handle ready_{CreateEventW(nullptr, TRUE, FALSE, nullptr)};
    Handle stop_{CreateEventW(nullptr, TRUE, FALSE, nullptr)};
    std::thread thread_;
    Code status_ = Code::guardFailed;
    std::atomic<bool> armed_{false};
    Clock::time_point until_{};
    std::chrono::milliseconds activeTime_{};
};
} // namespace pp
