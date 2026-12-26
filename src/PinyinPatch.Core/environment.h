#pragma once

#include "result.h"
#include <msctf.h>

namespace pp {
bool interactiveDesktop();
bool classIs(HWND window, const wchar_t* expected);
bool controlsHeld();
DWORD windowProcess(HWND window);

struct Shell {
    HWND desktop{};
    DWORD pid{};

    bool valid() const;
    bool viewInForeground() const;
    static Shell current();
};

class Environment {
public:
    Shell shell;
    Code readiness();
    bool pinyin(DWORD targetThread = 0);

private:
    ComPtr<ITfInputProcessorProfileMgr> profiles_;
};
} // namespace pp
