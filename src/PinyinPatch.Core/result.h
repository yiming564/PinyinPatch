#pragma once

#include "win32.h"

namespace pp {
enum class Source { manual, logon, check };

// Numeric values are part of the Core protocol. Keep in sync with the panel.
enum class Code : int {
    ok = 0, invalidArguments = 2, alreadyRunning = 3, unsupportedWindows = 4,
    desktopUnavailable = 5, shellUnavailable = 6, pinyinUnavailable = 7,
    controlsHeld = 8, taskViewActive = 9, automationUnavailable = 10,
    guardFailed = 11, timedOut = 12, contextChanged = 13, openFailed = 14,
    selectionMissing = 15, focusFailed = 16, renameFailed = 17,
    imeUnavailable = 18, unsupportedMode = 19, writeFailed = 20,
    verificationFailed = 21, cancelFailed = 22, nameChanged = 23,
    closeFailed = 24, internalError = 25, imeClosed = 26
};

struct Result {
    const Clock::time_point started = Clock::now();
    Source source = Source::manual;
    Code code = Code::internalError;
    const char* stage = "start";
    long long activeMs = 0;
    int before = -1;
    int after = -1;
    bool nameVerified = false;
    bool viewClosed = false;

    int finish(bool persist) const noexcept;
};
} // namespace pp
