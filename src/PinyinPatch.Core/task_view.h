#pragma once

#include "environment.h"
#include "input_guard.h"

#include <uiautomation.h>

namespace pp {
using Element = ComPtr<IUIAutomationElement>;

class TaskView {
public:
    TaskView(Environment& env, const InputGuard& guard) : env_(env), guard_(guard) {}
    bool prepare();
    Code open();
    Code select();
    Code beginRename();
    Code toggle(Result& result);
    Code cancel();
    bool close();
    bool ownsView() const { return view_ != nullptr; }
    bool renameRequested() const { return requested_; }

private:
    bool contextValid() const;
    HWND focusWindow() const;
    bool postKey(UINT key, HWND target) const;
    bool same(IUIAutomationElement* a, IUIAutomationElement* b) const;
    bool trusted(IUIAutomationElement* element) const;
    bool itemFocused() const;
    bool editorFocused() const;
    Element selected() const;
    Element focus() const;

    template<class Predicate>
    bool until(std::chrono::milliseconds budget, Predicate test) const {
        const auto deadline = Clock::now() + budget;
        while (guard_.active() && Clock::now() < deadline) {
            if (!contextValid()) return false;
            if (test()) return true;
            Sleep(5);
        }
        return false;
    }

    Environment& env_;
    const InputGuard& guard_;
    ComPtr<IUIAutomation2> automation_;
    ComPtr<IUIAutomationCondition> listCondition_;
    HWND taskbar_ = nullptr;
    Element button_;
    ComPtr<IUIAutomationTogglePattern> toggle_;
    HWND view_ = nullptr;
    DWORD thread_ = 0;
    Element list_;
    Element item_;
    std::wstring original_;
    bool requested_ = false;
};
} // namespace pp
