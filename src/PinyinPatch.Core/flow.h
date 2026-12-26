#pragma once

#include "compatibility.h"
#include "result.h"

#include <optional>

namespace pp {
constexpr std::optional<int> oppositeMode(int mode) {
    if (mode != 0 && mode != compat::chinese) return std::nullopt;
    return mode ^ compat::chinese;
}

// A locked or busy desktop must not consume the Explorer/IME startup budget.
constexpr bool waitWithoutLimit(Code code) {
    return code == Code::desktopUnavailable || code == Code::controlsHeld;
}

constexpr bool retryStartup(Code code) {
    return code == Code::shellUnavailable || code == Code::pinyinUnavailable || code == Code::taskViewActive;
}

// Once F2 is posted, try to cancel even if entering the editor or the IME request failed.
// The target revalidates ownership before every action, including cleanup.
template<class Target>
Code applyPatch(Target& target, Result& result) {
    result.stage = "open";
    Code code = target.open();
    if (code == Code::ok) {
        result.stage = "select";
        code = target.select();
    }
    if (code == Code::ok) {
        result.stage = "rename";
        code = target.beginRename();
    }
    if (code == Code::ok) {
        result.stage = "ime";
        code = target.toggle(result);
    }
    if (code == Code::ok && (!target.renameRequested() || !target.ownsView() ||
                             oppositeMode(result.before) != result.after)) {
        code = Code::verificationFailed;
    }
    if (target.renameRequested()) {
        const auto cleanup = target.cancel();
        result.nameVerified = cleanup == Code::ok;
        if (cleanup != Code::ok) {
            result.stage = "cancel";
            code = cleanup;
        }
    }
    if (target.ownsView()) {
        result.viewClosed = target.close();
        if (!result.viewClosed && code == Code::ok) {
            result.stage = "close";
            code = Code::closeFailed;
        }
    }
    if (code == Code::ok) {
        result.stage = "complete";
    }
    return code;
}
} // namespace pp
